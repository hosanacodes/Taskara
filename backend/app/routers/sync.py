import logging
import uuid
from datetime import datetime, timedelta, timezone
from typing import Optional
from fastapi import APIRouter, Depends, Query
from pydantic import ValidationError
from sqlalchemy import func, select
from sqlalchemy.orm import Session, selectinload

from app.services.database import get_db
from app.services.ownership import (
    CategoryNotAllowed,
    RecurrenceRuleNotAllowed,
    category_for_pushed_task,
    check_task_recurrence,
    find_task_for_user,
)
from app.core.dependencies import get_current_user
from app.models.user import User
from app.models.task import Task
from app.models.category import Category
from app.models.tag import Tag
from app.models.recurrence import RecurrenceRule
from app.models.subtask import Subtask
from app.schemas.task import TASK_KINDS, TaskResponse, reminder_mins_or_none
from app.schemas.category import ICON_MAX_LENGTH, CategoryResponse
from app.schemas.tag import TagResponse
from app.schemas.recurrence import RecurrenceRuleResponse, RecurrenceRuleSyncIn
from app.schemas.subtask import SubtaskResponse, SubtaskSyncIn

router = APIRouter(prefix="/sync", tags=["sync"])

logger = logging.getLogger(__name__)

# Returned for unexpected failures, so database details never reach the client.
GENERIC_SYNC_ERROR = "Could not apply change"

# A longer tag name sent with a task is dropped.
TAG_NAME_MAX_LENGTH = 50

# The pull also returns what was stored this long before "since". A row is
# stamped when it is written but seen only once its push commits, which can be
# after another device's pull has read the clock.
PULL_LOOK_BACK = timedelta(seconds=120)


class SyncItemError(Exception):
    """A change that cannot be applied. Its message is safe to return to the client."""


def _task_out(task: Task) -> dict:
    """Serialise a task the same way for every sync response (datetimes carry a zone)."""
    return TaskResponse.model_validate(task).model_dump(mode="json")


def _category_out(category: Category) -> dict:
    """Serialise a category the same way for every sync response (datetimes carry a zone)."""
    return CategoryResponse.model_validate(category).model_dump(mode="json")


def _rule_out(rule: RecurrenceRule) -> dict:
    """Serialise a recurrence rule the same way for every sync response (datetimes carry a zone)."""
    return RecurrenceRuleResponse.model_validate(rule).model_dump(mode="json")


def _subtask_out(subtask: Subtask) -> dict:
    """Serialise a sub-task the same way for every sync response (datetimes carry a zone)."""
    return SubtaskResponse.model_validate(subtask).model_dump(mode="json")


# ── Delta Sync ────────────────────────────────────────────────────────────────

@router.get("/delta")
def delta_sync(
    since: datetime = Query(..., description="Pull all changes after this timestamp"),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """
    Pull all changes the server has stored since a given timestamp, the
    server_time of the caller's last pull.
    Called by Flutter on app launch to catch up on changes
    made on other devices while offline.
    """
    # The database's clock, which also stamps server_updated_at. Read before the
    # queries, so what is stored while they run is picked up by the next pull.
    server_time = _as_utc(db.execute(select(func.clock_timestamp())).scalar_one())
    stored_after = _as_utc(since) - PULL_LOOK_BACK

    # Tasks stored or deleted since last sync (soft-deleted tasks carry deleted_at).
    # Their tags are loaded together, not with one query for each task.
    tasks = db.query(Task).options(selectinload(Task.tags)).filter(
        Task.user_id == current_user.id,
        Task.server_updated_at > stored_after,
    ).all()

    # Categories stored or deleted since last sync (soft-deleted ones carry deleted_at)
    categories = db.query(Category).filter(
        Category.user_id == current_user.id,
        Category.server_updated_at > stored_after,
    ).all()

    # Every tag of the user, on every call: tags have no time to filter by.
    tags = db.query(Tag).filter(
        Tag.user_id == current_user.id,
    ).all()

    # Every rule of the user, on every call: rules have no updated_at to filter by.
    rules = db.query(RecurrenceRule).filter(
        RecurrenceRule.user_id == current_user.id,
    ).all()

    # Sub-tasks stored or deleted since last sync (soft-deleted ones carry
    # deleted_at). They have no owner of their own: the task's owner counts,
    # whether or not the task is deleted.
    subtasks = db.query(Subtask).join(Task, Subtask.task_id == Task.id).filter(
        Task.user_id == current_user.id,
        Subtask.server_updated_at > stored_after,
    ).all()

    return {
        "server_time": server_time.isoformat(),
        "tasks": [_task_out(t) for t in tasks],
        "categories": [_category_out(c) for c in categories],
        "tags": [TagResponse.model_validate(t) for t in tags],
        "recurrence_rules": [_rule_out(r) for r in rules],
        "subtasks": [_subtask_out(s) for s in subtasks],
    }


# ── Batch Sync ────────────────────────────────────────────────────────────────

@router.post("")
def batch_sync(
    payload: dict,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """
    Batch sync — Flutter sends an array of queued changes.
    Each change runs in its own savepoint, so a failing change rolls back
    only itself. Server applies changes using last-write-wins conflict resolution.
    Returns the canonical server state for each changed entity.
    """
    changes = payload.get("changes", [])
    results = []

    for change in changes:
        entity_type = change.get("entity_type")   # 'task' | 'category' | 'tag' | 'recurrence_rule' | 'subtask'
        operation   = change.get("operation")     # 'create' | 'update' | 'delete'
        data        = change.get("payload") or {}
        entity_id   = change.get("entity_id")

        try:
            with db.begin_nested():
                if entity_type == "task":
                    result, server_newer = _sync_task(operation, entity_id, data, current_user.id, db)
                elif entity_type == "category":
                    result, server_newer = _sync_category(operation, entity_id, data, current_user.id, db)
                elif entity_type == "tag":
                    result, server_newer = _sync_tag(operation, entity_id, data, current_user.id, db)
                elif entity_type == "recurrence_rule":
                    result, server_newer = _sync_recurrence_rule(operation, entity_id, data, current_user.id, db)
                elif entity_type == "subtask":
                    result, server_newer = _sync_subtask(operation, entity_id, data, current_user.id, db)
                else:
                    raise SyncItemError(f"Unknown entity type: {entity_type}")

            item = {
                "entity_type": entity_type,
                "entity_id": entity_id,
                "status": "ok",
                "data": result,
            }
            if server_newer:
                item["server_newer"] = True
            results.append(item)

        except (SyncItemError, CategoryNotAllowed, RecurrenceRuleNotAllowed) as e:
            results.append({
                "entity_type": entity_type,
                "entity_id": entity_id,
                "status": "error",
                "error": str(e),
            })
        except Exception:
            logger.exception("Sync change failed: %s %s %s", entity_type, operation, entity_id)
            results.append({
                "entity_type": entity_type,
                "entity_id": entity_id,
                "status": "error",
                "error": GENERIC_SYNC_ERROR,
            })

    db.commit()

    return {
        "server_time": datetime.now(timezone.utc).isoformat(),
        "results": results,
    }


# ── Sync Helpers ──────────────────────────────────────────────────────────────
# Each helper returns (data, server_newer) or raises. Lookups are always
# filtered by the current user, so another user's rows are never read or changed.

def _require_id(entity_id) -> str:
    if not entity_id:
        raise SyncItemError("Missing entity_id")
    return str(entity_id)


def _sync_task(operation: str, entity_id: str, data: dict, user_id: str, db: Session):
    """
    Apply a single task change using last-write-wins. A change that is stored
    also sets the task's tags when the payload names them: see _set_task_tags.
    """
    entity_id = _require_id(entity_id)
    # With its tags, which every returned copy of the task carries.
    existing = db.query(Task).options(selectinload(Task.tags)).filter(
        Task.id == entity_id,
        Task.user_id == user_id,
    ).first()

    if operation == "delete":
        # A task that is already absent or deleted counts as deleted.
        if existing and existing.deleted_at is None:
            now = datetime.now(timezone.utc)
            existing.deleted_at = now
            existing.updated_at = now
            db.flush()
        return {"id": entity_id, "deleted": True}, False

    if operation not in ("create", "update"):
        raise SyncItemError(f"Unknown operation: {operation}")

    incoming_updated_at = _parse_datetime(data.get("updated_at"))

    if existing is None:
        # Create, or an update for a task the server does not have yet.
        category_id = category_for_pushed_task(db, user_id, data.get("category_id"))
        check_task_recurrence(db, user_id, data.get("recurrence_id"))
        task = Task(
            id=entity_id,
            user_id=user_id,
            title=data.get("title", ""),
            description=data.get("description"),
            status=data.get("status", "pending"),
            priority=data.get("priority", "medium"),
            kind=data["kind"] if data.get("kind") in TASK_KINDS else "task",
            start_at=_parse_datetime(data.get("start_at")),
            due_at=_parse_datetime(data.get("due_at")),
            end_at=_parse_datetime(data.get("end_at")),
            is_all_day=data.get("is_all_day") is True,
            location=_location_in(data),
            duration_mins=data.get("duration_mins"),
            reminder_mins=reminder_mins_or_none(data.get("reminder_mins")),
            category_id=category_id,
            recurrence_id=data.get("recurrence_id"),
            is_recurring=data.get("is_recurring", False),
            completed_at=_parse_datetime(data.get("completed_at")),
            created_at=_parse_datetime(data.get("created_at")) or datetime.now(timezone.utc),
            updated_at=incoming_updated_at or datetime.now(timezone.utc),
        )
        db.add(task)
        _set_task_tags(task, data, user_id, db)
        db.flush()
        return _task_out(task), False

    # Update, or a repeated create for a task the server already has.
    # Last-write-wins — only update if incoming is newer.
    if incoming_updated_at and existing.updated_at and incoming_updated_at <= existing.updated_at:
        # Server is newer — keep and return the server copy.
        return _task_out(existing), True

    if "category_id" in data:
        data = {**data, "category_id": category_for_pushed_task(
            db, user_id, data["category_id"], existing.category_id)}
    if "recurrence_id" in data:
        check_task_recurrence(db, user_id, data["recurrence_id"], existing.recurrence_id)

    fields = ["title", "description", "status", "priority", "duration_mins",
              "category_id", "recurrence_id", "is_recurring"]
    for field in fields:
        if field in data:
            setattr(existing, field, data[field])

    for dt_field in ["start_at", "due_at", "end_at", "completed_at"]:
        if dt_field in data:
            setattr(existing, dt_field, _parse_datetime(data[dt_field]))

    # A null or invalid value clears it; a payload without the key leaves it alone.
    if "reminder_mins" in data:
        existing.reminder_mins = reminder_mins_or_none(data["reminder_mins"])

    # An invalid kind leaves the stored one alone.
    if data.get("kind") in TASK_KINDS:
        existing.kind = data["kind"]
    if "is_all_day" in data:
        existing.is_all_day = data["is_all_day"] is True
    if "location" in data:
        existing.location = _location_in(data)

    existing.updated_at = incoming_updated_at or datetime.now(timezone.utc)
    _set_task_tags(existing, data, user_id, db)
    db.flush()
    return _task_out(existing), False


def _location_in(data: dict) -> Optional[str]:
    """The payload's location, or None when it is not a string."""
    location = data.get("location")
    return location if isinstance(location, str) else None


def _set_task_tags(task: Task, data: dict, user_id: str, db: Session) -> None:
    """
    Link the task to exactly the tags the payload's "tag_names" names. Without
    a list of strings under that key its links stay as they are. A name means
    the user's tag of that exact name, the one with the smallest id when several
    share it, or else a new tag.
    """
    names = _tag_names_in(data)
    if names is None:
        return

    found = {}
    if names:
        for tag in db.query(Tag).filter(
            Tag.user_id == user_id,
            Tag.name.in_(names),
        ).order_by(Tag.id):
            found.setdefault(tag.name, tag)

    task.tags = [
        found.get(name) or Tag(id=str(uuid.uuid4()), user_id=user_id, name=name)
        for name in names
    ]


def _tag_names_in(data: dict) -> Optional[list[str]]:
    """
    The payload's "tag_names", cleaned and without repeats, or None when the key
    is absent or its value is not a list of strings.
    """
    value = data.get("tag_names")
    if not isinstance(value, list) or not all(isinstance(name, str) for name in value):
        return None
    # As the app cleans them: no spaces round the name, no leading "#", lower case.
    cleaned = (name.strip().lstrip("#").strip().lower() for name in value)
    # A dict keeps the first of each name, in order.
    return list(dict.fromkeys(
        name for name in cleaned if 0 < len(name) <= TAG_NAME_MAX_LENGTH
    ))


def _sync_category(operation: str, entity_id: str, data: dict, user_id: str, db: Session):
    """Apply a single category change using last-write-wins."""
    entity_id = _require_id(entity_id)
    existing = db.query(Category).filter(
        Category.id == entity_id,
        Category.user_id == user_id,
    ).first()

    if operation == "delete":
        # A category that is already absent or deleted counts as deleted.
        if existing and existing.deleted_at is None:
            now = datetime.now(timezone.utc)
            existing.deleted_at = now
            existing.updated_at = now
            db.flush()
        return {"id": entity_id, "deleted": True}, False

    if operation not in ("create", "update"):
        raise SyncItemError(f"Unknown operation: {operation}")

    incoming_updated_at = _parse_datetime(data.get("updated_at"))

    if existing is None:
        # Create, or an update for a category the server does not have yet.
        category = Category(
            id=entity_id,
            user_id=user_id,
            name=data.get("name", ""),
            colour=data.get("colour", "#000000"),
            icon=_icon_in(data),
            created_at=_parse_datetime(data.get("created_at")) or datetime.now(timezone.utc),
            updated_at=incoming_updated_at or datetime.now(timezone.utc),
        )
        db.add(category)
        db.flush()
        return _category_out(category), False

    # Update, or a repeated create for a category the server already has.
    if incoming_updated_at and existing.updated_at and incoming_updated_at <= existing.updated_at:
        return _category_out(existing), True

    if "name" in data:
        existing.name = data["name"]
    if "colour" in data:
        existing.colour = data["colour"]
    # A null icon clears it; a payload without the key leaves it alone.
    if "icon" in data:
        existing.icon = _icon_in(data)

    existing.updated_at = incoming_updated_at or datetime.now(timezone.utc)
    db.flush()
    return _category_out(existing), False


def _icon_in(data: dict) -> Optional[str]:
    """The payload's icon: null, or free text of at most ICON_MAX_LENGTH characters."""
    icon = data.get("icon")
    if icon is None:
        return None
    if not isinstance(icon, str) or len(icon) > ICON_MAX_LENGTH:
        raise SyncItemError(f"Invalid icon: at most {ICON_MAX_LENGTH} characters")
    return icon


def _sync_tag(operation: str, entity_id: str, data: dict, user_id: str, db: Session):
    """Apply a single tag change."""
    entity_id = _require_id(entity_id)
    existing = db.query(Tag).filter(
        Tag.id == entity_id,
        Tag.user_id == user_id,
    ).first()

    if operation == "delete":
        # A tag that is already absent counts as deleted.
        if existing:
            db.delete(existing)
            db.flush()
        return {"id": entity_id, "deleted": True}, False

    if operation == "create":
        # A tag the server already has is already created.
        if existing:
            return TagResponse.model_validate(existing).model_dump(), False
        tag = Tag(
            id=entity_id,
            user_id=user_id,
            name=data.get("name", ""),
        )
        db.add(tag)
        db.flush()
        return TagResponse.model_validate(tag).model_dump(), False

    raise SyncItemError(f"Unsupported operation for tag: {operation}")


def _sync_recurrence_rule(operation: str, entity_id: str, data: dict, user_id: str, db: Session):
    """
    Store a recurrence rule for the caller. Create and update both write the
    whole rule: rules carry no updated_at, so the latest change received wins.
    """
    entity_id = _require_id(entity_id)
    if operation not in ("create", "update"):
        raise SyncItemError(f"Unsupported operation for recurrence rule: {operation}")

    try:
        rule_in = RecurrenceRuleSyncIn.model_validate(data)
    except ValidationError as e:
        first = e.errors()[0]
        field = ".".join(str(part) for part in first["loc"]) or "rule"
        raise SyncItemError(f"Invalid recurrence rule: {field}: {first['msg']}")

    existing = db.query(RecurrenceRule).filter(RecurrenceRule.id == entity_id).first()
    if existing is not None and existing.user_id != user_id:
        # Same answer as for a rule that does not exist: nothing about it leaks.
        raise SyncItemError("Recurrence rule not found")

    values = {
        "frequency": rule_in.frequency,
        "interval": rule_in.interval,
        "days_of_week": rule_in.days_of_week,
        "day_of_month": rule_in.day_of_month,
        "week_of_month": rule_in.week_of_month,
        "end_date": _parse_datetime(rule_in.end_date),
        "max_count": rule_in.max_count,
    }

    if existing is None:
        rule = RecurrenceRule(
            id=entity_id,
            user_id=user_id,
            created_at=_parse_datetime(rule_in.created_at) or datetime.now(timezone.utc),
            **values,
        )
        db.add(rule)
    else:
        rule = existing
        for key, value in values.items():
            setattr(rule, key, value)

    db.flush()
    return _rule_out(rule), False


def _sync_subtask(operation: str, entity_id: str, data: dict, user_id: str, db: Session):
    """
    Apply a single sub-task change using last-write-wins. A sub-task has no
    owner of its own: its task's owner counts. The task's updated_at is never
    changed here.
    """
    entity_id = _require_id(entity_id)
    # Looked up without the user, so an id already used elsewhere is seen.
    existing = db.query(Subtask).filter(Subtask.id == entity_id).first()
    owned = existing is not None and db.query(Task.id).filter(
        Task.id == existing.task_id,
        Task.user_id == user_id,
    ).first() is not None

    if operation == "delete":
        # A sub-task that is absent, already deleted or not the caller's
        # counts as deleted; nothing is written.
        if owned and existing.deleted_at is None:
            now = datetime.now(timezone.utc)
            existing.deleted_at = now
            existing.updated_at = now
            db.flush()
        return {"id": entity_id, "deleted": True}, False

    if operation not in ("create", "update"):
        raise SyncItemError(f"Unknown operation: {operation}")

    try:
        subtask_in = SubtaskSyncIn.model_validate(data)
    except ValidationError as e:
        first = e.errors()[0]
        field = ".".join(str(part) for part in first["loc"]) or "subtask"
        raise SyncItemError(f"Invalid subtask: {field}: {first['msg']}")
    if subtask_in.id is not None and subtask_in.id != entity_id:
        raise SyncItemError("Invalid subtask: id does not match entity_id")

    task, task_deleted = find_task_for_user(db, user_id, subtask_in.task_id)
    if task is None:
        # The app retries once the task itself has reached the server.
        raise SyncItemError("Task not found")
    if task_deleted:
        # Nothing is stored under a deleted task; the change is done with.
        return {"id": entity_id, "task_id": task.id, "task_deleted": True}, False

    if existing is not None and (not owned or existing.task_id != task.id):
        # Same answer for another user's sub-task and for one of the caller's
        # other tasks: nothing about it leaks, and it never moves.
        raise SyncItemError("Subtask belongs to another task")

    incoming_updated_at = _parse_datetime(subtask_in.updated_at)

    if existing is None:
        subtask = Subtask(
            id=entity_id,
            task_id=task.id,
            title=subtask_in.title,
            is_done=subtask_in.is_done,
            position=subtask_in.position,
            created_at=_parse_datetime(subtask_in.created_at) or datetime.now(timezone.utc),
            updated_at=incoming_updated_at or datetime.now(timezone.utc),
        )
        db.add(subtask)
        db.flush()
        return _subtask_out(subtask), False

    # Last-write-wins — only update if incoming is newer.
    if incoming_updated_at and existing.updated_at and incoming_updated_at <= existing.updated_at:
        return _subtask_out(existing), True

    # A deleted sub-task takes the change and stays deleted.
    existing.title = subtask_in.title
    existing.is_done = subtask_in.is_done
    existing.position = subtask_in.position
    existing.updated_at = incoming_updated_at or datetime.now(timezone.utc)
    db.flush()
    return _subtask_out(existing), False


def _as_utc(value: datetime) -> datetime:
    """Treat a datetime with no time zone as UTC and return it in UTC."""
    if value.tzinfo is None:
        return value.replace(tzinfo=timezone.utc)
    return value.astimezone(timezone.utc)


def _parse_datetime(value) -> Optional[datetime]:
    """Safely parse a datetime string or return None. Always time zone aware (UTC)."""
    if not value:
        return None
    if isinstance(value, datetime):
        return _as_utc(value)
    try:
        return _as_utc(datetime.fromisoformat(str(value)))
    except (ValueError, TypeError):
        return None
