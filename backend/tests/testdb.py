"""
The database the backend tests run in: made for one run on the server that
backend/.env points at, and dropped after it.

The database named in backend/.env is connected to only to create and drop that
one: none of its tables is read or written. No URL is ever printed.
"""
import os
import re
import secrets
import subprocess
import sys
import time
from pathlib import Path

from dotenv import dotenv_values
from sqlalchemy import create_engine, text
from sqlalchemy.engine import make_url
from sqlalchemy.pool import NullPool

BACKEND_DIR = Path(__file__).resolve().parents[1]

# Run in a process of its own, so the check and the migration see the same
# settings.
_MIGRATE = """
import sys
from sqlalchemy.engine import make_url
from app.core.config import settings

if make_url(settings.DATABASE_URL).database != sys.argv[1]:
    sys.exit("refusing to migrate: the app is not pointed at the test database")

from alembic.config import main
main(argv=["upgrade", "head"])
"""


class UnsafeTarget(Exception):
    """What was about to be used is not a throwaway test database."""


def require_test_name(name: str, dev_name: str) -> str:
    """[name], when it is safe to create, migrate and drop."""
    if not re.fullmatch(r"[a-z0-9_]+_test", name or ""):
        raise UnsafeTarget("the target database name must end in _test")
    if name == dev_name:
        raise UnsafeTarget("the target is the database named in backend/.env")
    return name


class ThrowawayDatabase:
    def __init__(self):
        # Only the file is read: a DATABASE_URL set in the shell, which could
        # be production's, is never used.
        value = dotenv_values(BACKEND_DIR / ".env").get("DATABASE_URL")
        if not value:
            raise UnsafeTarget("backend/.env has no DATABASE_URL")
        self._dev = make_url(value)
        self.name = require_test_name(
            f"taskara_{secrets.token_hex(4)}_test", self._dev.database)
        self.url = self._dev.set(database=self.name).render_as_string(
            hide_password=False)

    @property
    def dev_name(self) -> str:
        return self._dev.database

    def create(self) -> None:
        self._admin("CREATE DATABASE", "")

    def drop(self) -> None:
        # Tried again if the network drops, so no database is left behind.
        for attempt in range(8):
            try:
                self._admin("DROP DATABASE IF EXISTS", " WITH (FORCE)")
                return
            except Exception:
                if attempt == 7:
                    raise
                time.sleep(8)

    def _admin(self, command: str, suffix: str) -> None:
        name = require_test_name(self.name, self._dev.database)
        engine = create_engine(
            self._dev,
            isolation_level="AUTOCOMMIT",
            poolclass=NullPool,
            connect_args={"connect_timeout": 30},
        )
        try:
            with engine.connect() as connection:
                connection.execute(text(f'{command} "{name}"{suffix}'))
        finally:
            engine.dispose()

    def migrate(self) -> None:
        """alembic upgrade head, on the test database."""
        done = subprocess.run(
            [sys.executable, "-c", _MIGRATE, self.name],
            cwd=BACKEND_DIR,
            env={**os.environ, "DATABASE_URL": self.url},
            capture_output=True,
            text=True,
            timeout=600,
        )
        if done.returncode != 0:
            raise RuntimeError(
                "alembic upgrade head failed:\n" + self.redact(done.stderr[-3000:]))

    def redact(self, message: str) -> str:
        """[message] without anything of the server's address or password."""
        message = re.sub(
            r"postgres(?:ql)?(?:\+\w+)?://[^\s'\"]+", "<database url>", message)
        for secret in (self._dev.password, self._dev.host):
            if secret:
                message = message.replace(str(secret), "<redacted>")
        message = re.sub(
            r"\([0-9a-fA-F.:]{3,}\), port \d+", "(<ip>), port <port>", message)
        return re.sub(r"port \d{4,5}", "port <port>", message)
