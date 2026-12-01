from typing import Optional
from sqlalchemy.orm import Session

from app.models.category import Category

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
    Raises CategoryNotAllowed otherwise. Used by both sync and the REST task routes.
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
