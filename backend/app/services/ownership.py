from typing import Optional
from sqlalchemy.orm import Session

from app.models.category import Category
from app.models.recurrence import RecurrenceRule
from app.models.task import Task

CATEGORY_NOT_FOUND = "Category not found"


class CategoryNotAllowed(Exception):
    """A task points at a category that is not one of the user's live categories."""

    def __init__(self, message: str = CATEGORY_NOT_FOUND):
        super().__init__(message)


def check_task_category(
    db: Session,
    user_id: str,
    category_id: Optional[str],
    current_category_id: Optional[str] = None,
) -> None:
    """
    Allow a task's category_id only when it is null, unchanged from the stored
    task ([current_category_id]), or one of [user_id]'s non-deleted categories.
    Raises CategoryNotAllowed otherwise. Used by the REST task routes, and by
    sync through category_for_pushed_task.
    """
    if category_id is None:
        return
    if current_category_id is not None and category_id == current_category_id:
        return
    owned = db.query(Category.id).filter(
        Category.id == category_id,
        Category.user_id == user_id,
        Category.deleted_at.is_(None),
    ).first()
    if owned is None:
        raise CategoryNotAllowed()


def category_for_pushed_task(
    db: Session,
    user_id: str,
    category_id: Optional[str],
    current_category_id: Optional[str] = None,
) -> Optional[str]:
    """
    The category_id to store for a task a sync push carries: [category_id] where
    check_task_category allows it, and null where it is one of [user_id]'s own
    deleted categories. Raises CategoryNotAllowed otherwise.
    """
    try:
        check_task_category(db, user_id, category_id, current_category_id)
    except CategoryNotAllowed:
        deleted = db.query(Category.id).filter(
            Category.id == category_id,
            Category.user_id == user_id,
            Category.deleted_at.is_not(None),
        ).first()
        if deleted is None:
            raise
        return None
    return category_id


RECURRENCE_RULE_NOT_FOUND = "Recurrence rule not found"


class RecurrenceRuleNotAllowed(Exception):
    """A task points at a recurrence rule that is not one of the user's own."""

    def __init__(self, message: str = RECURRENCE_RULE_NOT_FOUND):
        super().__init__(message)


def check_task_recurrence(
    db: Session,
    user_id: str,
    recurrence_id: Optional[str],
    current_recurrence_id: Optional[str] = None,
) -> None:
    """
    Allow a task's recurrence_id only when it is null, unchanged from the stored
    task ([current_recurrence_id]), or one of [user_id]'s own rules.
    Raises RecurrenceRuleNotAllowed otherwise.
    """
    if recurrence_id is None:
        return
    if current_recurrence_id is not None and recurrence_id == current_recurrence_id:
        return
    owned = db.query(RecurrenceRule.id).filter(
        RecurrenceRule.id == recurrence_id,
        RecurrenceRule.user_id == user_id,
    ).first()
    if owned is None:
        raise RecurrenceRuleNotAllowed()


def find_task_for_user(db: Session, user_id: str, task_id: Optional[str]) -> tuple[Optional[Task], bool]:
    """
    [user_id]'s task with id [task_id], soft-deleted ones included, and whether
    it is deleted: (task, False) for a live task, (task, True) for a deleted
    one, (None, False) when the user has no such task.
    """
    if not task_id:
        return None, False
    task = db.query(Task).filter(
        Task.id == task_id,
        Task.user_id == user_id,
    ).first()
    if task is None:
        return None, False
    return task, task.deleted_at is not None
