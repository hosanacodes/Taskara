import uuid
from datetime import datetime, timezone
from typing import Optional
from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.orm import Session

from app.services.database import get_db
from app.services.ownership import CategoryNotAllowed, check_task_category
from app.core.dependencies import get_current_user
from app.models.user import User
from app.models.task import Task
from app.models.subtask import Subtask
from app.models.tag import Tag
from app.models.recurrence import RecurrenceRule
from app.schemas.task import TASK_KINDS, TaskCreate, TaskUpdate, TaskResponse
from app.schemas.subtask import SubtaskCreate, SubtaskUpdate, SubtaskResponse

router = APIRouter(prefix="/tasks", tags=["tasks"])


# ── Helpers ───────────────────────────────────────────────────────────────────

def _get_task_or_404(task_id: str, user_id: str, db: Session) -> Task:
    """Fetch a task by ID for the current user or raise 404."""
    task = db.query(Task).filter(
        Task.id == task_id,
        Task.user_id == user_id,
        Task.deleted_at.is_(None),
    ).first()
    if not task:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Task not found")
    return task


def _check_category_or_400(
    category_id: Optional[str],
    user_id: str,
    db: Session,
    current_category_id: Optional[str] = None,
) -> None:
    """Reject a category_id that is not one of the current user's live categories."""
    try:
        check_task_category(db, user_id, category_id, current_category_id)
    except CategoryNotAllowed as e:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(e))


def _resolve_tags(tag_names: list[str], user_id: str, db: Session) -> list[Tag]:
    """Find or create tags by name for the current user."""
    tags = []
    for name in tag_names:
        tag = db.query(Tag).filter(Tag.name == name, Tag.user_id == user_id).first()
        if not tag:
            tag = Tag(id=str(uuid.uuid4()), name=name, user_id=user_id)
            db.add(tag)
        tags.append(tag)
    return tags


# ── Task CRUD ─────────────────────────────────────────────────────────────────

@router.get("", response_model=list[TaskResponse])
def list_tasks(
    status: Optional[str] = Query(None),
    priority: Optional[str] = Query(None),
    category_id: Optional[str] = Query(None),
    tag: Optional[str] = Query(None),
    due_before: Optional[datetime] = Query(None),
    due_after: Optional[datetime] = Query(None),
    search: Optional[str] = Query(None),
    limit: int = Query(50, le=200),
    offset: int = Query(0),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """List all tasks for the current user with optional filters."""
    query = db.query(Task).filter(
        Task.user_id == current_user.id,
        Task.deleted_at.is_(None),
    )

    if status:
        query = query.filter(Task.status == status)
    if priority:
        query = query.filter(Task.priority == priority)
    if category_id:
        query = query.filter(Task.category_id == category_id)
    if due_before:
        query = query.filter(Task.due_at <= due_before)
    if due_after:
        query = query.filter(Task.due_at >= due_after)
    if search:
        query = query.filter(Task.title.ilike(f"%{search}%"))
    if tag:
        query = query.filter(Task.tags.any(Tag.name == tag))

    return query.order_by(Task.created_at.desc()).offset(offset).limit(limit).all()


@router.post("", response_model=TaskResponse, status_code=status.HTTP_201_CREATED)
def create_task(
    task_in: TaskCreate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Create a new task for the current user."""
    _check_category_or_400(task_in.category_id, current_user.id, db)
    now = datetime.now(timezone.utc)

    # Handle recurrence rule if provided
    recurrence_id = None
    if task_in.is_recurring and task_in.recurrence:
        rule = RecurrenceRule(
            id=str(uuid.uuid4()),
            user_id=current_user.id,
            **task_in.recurrence,
        )
        db.add(rule)
        db.flush()      # flush to get the id before committing
        recurrence_id = rule.id

    task = Task(
        id=str(uuid.uuid4()),
        user_id=current_user.id,
        title=task_in.title,
        description=task_in.description,
        status=task_in.status,
        priority=task_in.priority,
        kind=task_in.kind if task_in.kind in TASK_KINDS else "task",
        start_at=task_in.start_at,
        due_at=task_in.due_at,
        end_at=task_in.end_at,
        is_all_day=task_in.is_all_day,
        location=task_in.location,
        duration_mins=task_in.duration_mins,
        reminder_mins=task_in.reminder_mins,
        category_id=task_in.category_id,
        is_recurring=task_in.is_recurring,
        recurrence_id=recurrence_id,
        created_at=now,
        updated_at=now,
    )

    # Resolve and attach tags
    if task_in.tags:
        task.tags = _resolve_tags(task_in.tags, current_user.id, db)

    db.add(task)
    db.commit()
    db.refresh(task)
    return task


@router.get("/{task_id}", response_model=TaskResponse)
def get_task(
    task_id: str,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Get a single task by ID."""
    return _get_task_or_404(task_id, current_user.id, db)


@router.patch("/{task_id}", response_model=TaskResponse)
def update_task(
    task_id: str,
    task_in: TaskUpdate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Partially update a task. Only provided fields are changed."""
    task = _get_task_or_404(task_id, current_user.id, db)

    # Update only fields that were actually sent
    update_data = task_in.model_dump(exclude_unset=True)

    if "category_id" in update_data:
        _check_category_or_400(update_data["category_id"], current_user.id, db, task.category_id)

    # An invalid kind leaves the stored one alone
    if update_data.get("kind") not in TASK_KINDS:
        update_data.pop("kind", None)

    # Handle tags separately
    if "tags" in update_data:
        tag_names = update_data.pop("tags")
        task.tags = _resolve_tags(tag_names, current_user.id, db)

    # Handle recurrence separately
    if "recurrence" in update_data:
        recurrence_data = update_data.pop("recurrence")
        if recurrence_data and task.recurrence_id:
            # Update existing rule
            for key, value in recurrence_data.items():
                setattr(task.recurrence, key, value)
        elif recurrence_data and not task.recurrence_id:
            # Create new rule
            rule = RecurrenceRule(
                id=str(uuid.uuid4()),
                user_id=current_user.id,
                **recurrence_data,
            )
            db.add(rule)
            db.flush()
            task.recurrence_id = rule.id

    # Handle status transition side effects
    if "status" in update_data:
        new_status = update_data["status"]
        if new_status == "ongoing" and not task.start_at:
            task.start_at = datetime.now(timezone.utc)
        elif new_status == "done":
            task.completed_at = datetime.now(timezone.utc)
        elif new_status == "pending":
            task.completed_at = None       # re-opening a done task

    for key, value in update_data.items():
        setattr(task, key, value)

    task.updated_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(task)
    return task


@router.delete("/{task_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_task(
    task_id: str,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Soft-delete a task by setting deleted_at."""
    task = _get_task_or_404(task_id, current_user.id, db)
    task.deleted_at = datetime.now(timezone.utc)
    task.updated_at = datetime.now(timezone.utc)
    db.commit()


# ── Subtask CRUD ──────────────────────────────────────────────────────────────

@router.get("/{task_id}/subtasks", response_model=list[SubtaskResponse])
def list_subtasks(
    task_id: str,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """List all subtasks for a task ordered by position."""
    task = _get_task_or_404(task_id, current_user.id, db)
    return task.subtasks


@router.post("/{task_id}/subtasks", response_model=SubtaskResponse, status_code=status.HTTP_201_CREATED)
def create_subtask(
    task_id: str,
    subtask_in: SubtaskCreate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Add a subtask to a task."""
    task = _get_task_or_404(task_id, current_user.id, db)
    now = datetime.now(timezone.utc)

    subtask = Subtask(
        id=str(uuid.uuid4()),
        task_id=task.id,
        title=subtask_in.title,
        is_done=subtask_in.is_done,
        position=subtask_in.position,
        created_at=now,
        updated_at=now,
    )
    db.add(subtask)

    # Update parent task's updated_at for sync purposes
    task.updated_at = now
    db.commit()
    db.refresh(subtask)
    return subtask


@router.patch("/{task_id}/subtasks/{subtask_id}", response_model=SubtaskResponse)
def update_subtask(
    task_id: str,
    subtask_id: str,
    subtask_in: SubtaskUpdate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Update a subtask."""
    _get_task_or_404(task_id, current_user.id, db)

    subtask = db.query(Subtask).filter(
        Subtask.id == subtask_id,
        Subtask.task_id == task_id,
    ).first()
    if not subtask:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Subtask not found")

    for key, value in subtask_in.model_dump(exclude_unset=True).items():
        setattr(subtask, key, value)

    subtask.updated_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(subtask)
    return subtask


@router.delete("/{task_id}/subtasks/{subtask_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_subtask(
    task_id: str,
    subtask_id: str,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Delete a subtask."""
    _get_task_or_404(task_id, current_user.id, db)

    subtask = db.query(Subtask).filter(
        Subtask.id == subtask_id,
        Subtask.task_id == task_id,
    ).first()
    if not subtask:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Subtask not found")

    db.delete(subtask)
    db.commit()