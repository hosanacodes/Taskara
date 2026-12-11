"""The guards on the test database, and how its schema was built."""
import pytest
from alembic.config import Config
from alembic.script import ScriptDirectory
from sqlalchemy import text

from app.services.database import engine
from testdb import BACKEND_DIR, UnsafeTarget, require_test_name


@pytest.mark.parametrize("name", [
    "", "railway", "taskara", "taskara_test_copy", "Taskara_Test",
    'x"; DROP DATABASE y; --_test',
])
def test_a_target_not_ending_in_test_is_refused(name):
    with pytest.raises(UnsafeTarget):
        require_test_name(name, "railway")


def test_the_database_in_the_env_file_is_refused_whatever_its_name():
    with pytest.raises(UnsafeTarget):
        require_test_name("taskara_test", "taskara_test")


def test_the_app_is_on_the_runs_own_database(throwaway_database):
    with engine.connect() as connection:
        name = connection.execute(text("select current_database()")).scalar_one()

    assert name == throwaway_database.name
    assert name.endswith("_test")
    assert name != throwaway_database.dev_name


def test_the_migrations_built_the_schema_up_to_the_head():
    scripts = ScriptDirectory.from_config(Config(str(BACKEND_DIR / "alembic.ini")))
    with engine.connect() as connection:
        versions = connection.execute(
            text("select version_num from alembic_version")).scalars().all()

    assert versions == [scripts.get_current_head()]
