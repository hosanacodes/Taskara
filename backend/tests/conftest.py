"""
Points the app at a database made for this run, before anything imports it.

Run from backend/:  venv\\Scripts\\python.exe -m pytest tests
"""
import os
import secrets
import sys

import pytest
from sqlalchemy import text

from testdb import BACKEND_DIR, ThrowawayDatabase

sys.path.insert(0, str(BACKEND_DIR))

database = ThrowawayDatabase()
os.environ["DATABASE_URL"] = database.url
# A secret of the run's own, so that no real one signs anything here.
os.environ["JWT_SECRET_KEY"] = secrets.token_hex(32)

try:
    from app.services.database import engine
except Exception as exc:
    # A settings error can quote the values it was given, the URL included.
    raise pytest.UsageError(f"could not load the app: {type(exc).__name__}") from None

if engine.url.database != database.name:
    raise pytest.UsageError("the app is not pointed at the test database")

# What happened to the database, for the end of the run's output.
_events = []


@pytest.fixture(scope="session", autouse=True)
def throwaway_database():
    """One database and schema for the whole run, built by the migrations."""
    try:
        database.create()
    except Exception as exc:
        pytest.exit(
            f"could not create the test database: {type(exc).__name__}",
            returncode=2,
        )
    _events.append(f"created {database.name}")
    try:
        database.migrate()
        _events.append("alembic upgrade head")
        # The last check before any test writes.
        with engine.connect() as connection:
            connected = connection.execute(text("select current_database()"))
            assert connected.scalar_one() == database.name
        yield database
    finally:
        engine.dispose()
        database.drop()
        _events.append(f"dropped {database.name}")


@pytest.hookimpl(wrapper=True)
def pytest_runtest_makereport(item, call):
    """A failure's traceback and captured logs can name the database server."""
    report = yield
    if report.failed and report.longrepr is not None:
        report.longrepr = database.redact(str(report.longrepr))
    report.sections = [
        (name, database.redact(content)) for name, content in report.sections
    ]
    return report


def pytest_terminal_summary(terminalreporter):
    terminalreporter.write_line("test database: " + ", ".join(_events or ["not made"]))
