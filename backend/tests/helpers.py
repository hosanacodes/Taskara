"""What the tests share. conftest.py has already pointed the app at its database."""
import uuid
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone

from fastapi.testclient import TestClient
from sqlalchemy import func, select, text

from app.core.security import create_access_token
from app.main import app
from app.models import Category, RecurrenceRule, Subtask, Tag, Task, User
from app.services.database import SessionLocal, engine

# Never used as a context manager, so the app's lifespan does not run and the
# account purge stays off.
client = TestClient(app)

START = datetime(2026, 6, 1, 12, 0, tzinfo=timezone.utc)


def at(minutes: float = 0, **more) -> datetime:
    """A time on a device: [minutes] after START."""
    return START + timedelta(minutes=minutes, **more)


def new_id() -> str:
    return str(uuid.uuid4())


def parse(value: str) -> datetime:
    return datetime.fromisoformat(value)


def ids(records: list) -> set:
    return {record["id"] for record in records}


# ── Accounts and rows ─────────────────────────────────────────────────────────

@dataclass(frozen=True)
class Account:
    id: str

    @property
    def headers(self) -> dict:
        return {"Authorization": f"Bearer {create_access_token(self.id)}"}


def seed(*rows) -> None:
    """Stores [rows] directly, in one transaction."""
    with SessionLocal(expire_on_commit=False) as db:
        db.add_all(rows)
        db.commit()


def make_account(**columns) -> Account:
    """A user of this test's own."""
    user_id = new_id()
    # A domain the response schemas accept: .test is refused as reserved.
    seed(User(id=user_id, email=f"{user_id}@example.com", **columns))
    return Account(user_id)


def a_task(account: Account, **columns) -> Task:
    return Task(**{
        "id": new_id(), "user_id": account.id, "title": "Mine",
        "created_at": at(), "updated_at": at(), **columns,
    })


def a_category(account: Account, **columns) -> Category:
    return Category(**{
        "id": new_id(), "user_id": account.id, "name": "Mine",
        "colour": "#112233", "created_at": at(), "updated_at": at(), **columns,
    })


def a_subtask(task: Task, **columns) -> Subtask:
    return Subtask(**{
        "id": new_id(), "task_id": task.id, "title": "Mine",
        "created_at": at(), "updated_at": at(), **columns,
    })


def a_rule(account: Account, **columns) -> RecurrenceRule:
    return RecurrenceRule(**{
        "id": new_id(), "user_id": account.id, "frequency": "daily", **columns,
    })


def a_tag(account: Account, name: str = "mine") -> Tag:
    return Tag(id=new_id(), user_id=account.id, name=name)


def stored(model, entity_id: str):
    """The row as the database has it now, or None."""
    with SessionLocal() as db:
        return db.get(model, entity_id)


def database_time() -> datetime:
    with engine.connect() as connection:
        return connection.execute(select(func.clock_timestamp())).scalar_one()


def set_stored_at(when: datetime, *rows) -> None:
    """Gives [rows] an older server stamp, rather than waiting for one to age."""
    with engine.begin() as connection:
        for row in rows:
            connection.execute(
                text(f"UPDATE {row.__tablename__} "
                     "SET server_updated_at = :when WHERE id = :id"),
                {"when": when, "id": row.id},
            )


# ── The API ───────────────────────────────────────────────────────────────────

def change(entity_type: str, operation: str, entity_id: str, **payload) -> dict:
    return {
        "entity_type": entity_type,
        "operation": operation,
        "entity_id": entity_id,
        "payload": {"id": entity_id, **payload},
    }


def task_change(operation, entity_id, updated=None, **fields) -> dict:
    return change("task", operation, entity_id, **{
        "title": "Phone", "updated_at": (updated or at(1)).isoformat(), **fields,
    })


def category_change(operation, entity_id, updated=None, **fields) -> dict:
    return change("category", operation, entity_id, **{
        "name": "Phone", "colour": "#445566",
        "updated_at": (updated or at(1)).isoformat(), **fields,
    })


def subtask_change(operation, entity_id, task_id, updated=None, **fields) -> dict:
    return change("subtask", operation, entity_id, **{
        "task_id": task_id, "title": "Phone",
        "updated_at": (updated or at(1)).isoformat(), **fields,
    })


def rule_change(operation, entity_id, **fields) -> dict:
    return change("recurrence_rule", operation, entity_id,
                  **{"frequency": "daily", **fields})


def push(account: Account, *changes) -> list:
    """The results of one push, one for each change and in its order."""
    response = client.post(
        "/api/v1/sync", json={"changes": list(changes)}, headers=account.headers)
    assert response.status_code == 200, response.text
    results = response.json()["results"]
    assert [r["entity_id"] for r in results] == [c["entity_id"] for c in changes]
    return results


def pull(account: Account, since: datetime) -> dict:
    response = client.get(
        "/api/v1/sync/delta",
        params={"since": since.isoformat()},
        headers=account.headers,
    )
    assert response.status_code == 200, response.text
    return response.json()
