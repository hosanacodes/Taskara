import logging
from datetime import datetime, timezone
from typing import Optional
from fastapi import APIRouter, Depends, Query
from sqlalchemy.orm import Session

from app.services.database import get_db
from app.services.ownership import CategoryNotAllowed, check_task_category
from app.core.dependencies import get_current_user
from app.models.user import User
from app.models.task import Task
from app.models.category import Category
from app.models.tag import Tag
from app.schemas.task import TaskResponse
from app.schemas.category import CategoryResponse
from app.schemas.tag import TagResponse

router = APIRouter(prefix="/sync", tags=["sync"])

logger = logging.getLogger(__name__)

# Returned for unexpected failures, so database details never reach the client.
GENERIC_SYNC_ERROR = "Could not apply change"


class SyncItemError(Exception):
    """A change that cannot be applied. Its message is safe to return to the client."""


def _task_out(task: Task) -> dict:
    """Serialise a task the same way for every sync response (datetimes carry a zone)."""
    return TaskResponse.model_validate(task).model_dump(mode="json")


def _category_out(category: Category) -> dict:
    """Serialise a category the same way for every sync response (datetimes carry a zone)."""
    return CategoryResponse.model_validate(category).model_dump(mode="json")


# ── Delta Sync ────────────────────────────────────────────────────────────────

@router.get("/delta")
def delta_sync(
    since: datetime = Query(..., description="Pull all changes after this timestamp"),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """
    Pull all changes made since a given timestamp.
    Called by Flutter on app launch to catch up on changes
    made on other devices while offline.
    """
    since = _as_utc(since)

    # Tasks updated or deleted since last sync (soft-deleted tasks carry deleted_at)
    tasks = db.query(Task).filter(
        Task.user_id == current_user.id,
        Task.updated_at > since,
    ).all()

    # Categories updated or deleted since last sync (soft-deleted ones carry deleted_at)
    categories = db.query(Category).filter(
        Category.user_id == current_user.id,
        Category.updated_at > since,
    ).all()

    # Tags created since last sync
    tags = db.query(Tag).filter(
        Tag.user_id == current_user.id,
    ).all()

    return {
        "server_time": datetime.now(timezone.utc).isoformat(),
        "tasks": [_task_out(t) for t in tasks],
        "categories": [_category_out(c) for c in categories],
        "tags": [TagResponse.model_validate(t) for t in tags],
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
        entity_type = change.get("entity_type")   # 'task' | 'category' | 'tag'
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

        except (SyncItemError, CategoryNotAllowed) as e:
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
    """Apply a single task change using last-write-wins."""
    entity_id = _require_id(entity_id)
    existing = db.query(Task).filter(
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
        check_task_category(db, user_id, data.get("category_id"))
        task = Task(
            id=entity_id,
            user_id=user_id,
            title=data.get("title", ""),
            description=data.get("description"),
            status=data.get("status", "pending"),
            priority=data.get("priority", "medium"),
            start_at=_parse_datetime(data.get("start_at")),
            due_at=_parse_datetime(data.get("due_at")),
            duration_mins=data.get("duration_mins"),
            category_id=data.get("category_id"),
            is_recurring=data.get("is_recurring", False),
            completed_at=_parse_datetime(data.get("completed_at")),
            created_at=_parse_datetime(data.get("created_at")) or datetime.now(timezone.utc),
            updated_at=incoming_updated_at or datetime.now(timezone.utc),
        )
        db.add(task)
        db.flush()
        return _task_out(task), False

    # Update, or a repeated create for a task the server already has.
    # Last-write-wins — only update if incoming is newer.
    if incoming_updated_at and existing.updated_at and incoming_updated_at <= existing.updated_at:
        # Server is newer — keep and return the server copy.
        return _task_out(existing), True

    if "category_id" in data:
        check_task_category(db, user_id, data["category_id"], existing.category_id)

    fields = ["title", "description", "status", "priority", "duration_mins",
              "category_id", "is_recurring"]
    for field in fields:
        if field in data:
            setattr(existing, field, data[field])

    for dt_field in ["start_at", "due_at", "completed_at"]:
        if dt_field in data:
            setattr(existing, dt_field, _parse_datetime(data[dt_field]))

    existing.updated_at = incoming_updated_at or datetime.now(timezone.utc)
    db.flush()
    return _task_out(existing), False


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

    existing.updated_at = incoming_updated_at or datetime.now(timezone.utc)
    db.flush()
    return _category_out(existing), False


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
