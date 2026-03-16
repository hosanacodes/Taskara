from datetime import datetime, timezone
from typing import Optional
from fastapi import APIRouter, Depends, Query
from sqlalchemy.orm import Session

from app.services.database import get_db
from app.core.dependencies import get_current_user
from app.models.user import User
from app.models.task import Task
from app.models.category import Category
from app.models.tag import Tag
from app.schemas.task import TaskResponse
from app.schemas.category import CategoryResponse
from app.schemas.tag import TagResponse

router = APIRouter(prefix="/sync", tags=["sync"])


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

    # Tasks updated or deleted since last sync
    tasks = db.query(Task).filter(
        Task.user_id == current_user.id,
        Task.updated_at > since,
    ).all()

    # Categories updated or deleted since last sync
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
        "tasks": [TaskResponse.model_validate(t) for t in tasks],
        "categories": [CategoryResponse.model_validate(c) for c in categories],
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
    Server applies each change using last-write-wins conflict resolution.
    Returns the canonical server state for each changed entity.
    """
    changes = payload.get("changes", [])
    results = []

    for change in changes:
        entity_type = change.get("entity_type")   # 'task' | 'category' | 'tag'
        operation   = change.get("operation")     # 'create' | 'update' | 'delete'
        data        = change.get("payload", {})
        entity_id   = change.get("entity_id")

        try:
            if entity_type == "task":
                result = _sync_task(operation, entity_id, data, current_user.id, db)
            elif entity_type == "category":
                result = _sync_category(operation, entity_id, data, current_user.id, db)
            elif entity_type == "tag":
                result = _sync_tag(operation, entity_id, data, current_user.id, db)
            else:
                result = {"error": f"Unknown entity type: {entity_type}"}

            results.append({
                "entity_type": entity_type,
                "entity_id": entity_id,
                "status": "ok",
                "data": result,
            })

        except Exception as e:
            db.rollback()
            results.append({
                "entity_type": entity_type,
                "entity_id": entity_id,
                "status": "error",
                "error": str(e),
            })

    db.commit()

    return {
        "server_time": datetime.now(timezone.utc).isoformat(),
        "results": results,
    }


# ── Sync Helpers ──────────────────────────────────────────────────────────────

def _sync_task(operation: str, entity_id: str, data: dict, user_id: str, db: Session):
    """Apply a single task change using last-write-wins."""
    existing = db.query(Task).filter(
        Task.id == entity_id,
        Task.user_id == user_id,
    ).first()

    if operation == "delete":
        if existing:
            existing.deleted_at = datetime.now(timezone.utc)
            existing.updated_at = datetime.now(timezone.utc)
        return {"id": entity_id, "deleted": True}

    incoming_updated_at = _parse_datetime(data.get("updated_at"))

    if operation == "create" and not existing:
        # New task from client — create it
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
        return TaskResponse.model_validate(task).model_dump()

    if operation == "update" and existing:
        # Last-write-wins — only update if incoming is newer
        if incoming_updated_at and existing.updated_at and incoming_updated_at <= existing.updated_at:
            # Server is newer — return server version, client will overwrite local
            return TaskResponse.model_validate(existing).model_dump()

        # Incoming is newer — apply the update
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
        return TaskResponse.model_validate(existing).model_dump()

    return {"id": entity_id, "skipped": True}


def _sync_category(operation: str, entity_id: str, data: dict, user_id: str, db: Session):
    """Apply a single category change using last-write-wins."""
    existing = db.query(Category).filter(
        Category.id == entity_id,
        Category.user_id == user_id,
    ).first()

    if operation == "delete":
        if existing:
            existing.deleted_at = datetime.now(timezone.utc)
            existing.updated_at = datetime.now(timezone.utc)
        return {"id": entity_id, "deleted": True}

    incoming_updated_at = _parse_datetime(data.get("updated_at"))

    if operation == "create" and not existing:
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
        return CategoryResponse.model_validate(category).model_dump()

    if operation == "update" and existing:
        if incoming_updated_at and existing.updated_at and incoming_updated_at <= existing.updated_at:
            return CategoryResponse.model_validate(existing).model_dump()

        if "name" in data:
            existing.name = data["name"]
        if "colour" in data:
            existing.colour = data["colour"]

        existing.updated_at = incoming_updated_at or datetime.now(timezone.utc)
        db.flush()
        return CategoryResponse.model_validate(existing).model_dump()

    return {"id": entity_id, "skipped": True}


def _sync_tag(operation: str, entity_id: str, data: dict, user_id: str, db: Session):
    """Apply a single tag change."""
    existing = db.query(Tag).filter(
        Tag.id == entity_id,
        Tag.user_id == user_id,
    ).first()

    if operation == "delete":
        if existing:
            db.delete(existing)
        return {"id": entity_id, "deleted": True}

    if operation == "create" and not existing:
        tag = Tag(
            id=entity_id,
            user_id=user_id,
            name=data.get("name", ""),
        )
        db.add(tag)
        db.flush()
        return TagResponse.model_validate(tag).model_dump()

    return {"id": entity_id, "skipped": True}


def _parse_datetime(value) -> Optional[datetime]:
    """Safely parse a datetime string or return None."""
    if not value:
        return None
    if isinstance(value, datetime):
        return value
    try:
        return datetime.fromisoformat(str(value))
    except (ValueError, TypeError):
        return None