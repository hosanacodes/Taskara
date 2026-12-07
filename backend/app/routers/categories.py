import uuid
from datetime import datetime, timezone
from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session

from app.services.database import get_db
from app.core.dependencies import get_current_user
from app.models.user import User
from app.models.category import Category
from app.schemas.category import CategoryCreate, CategoryUpdate, CategoryResponse

router = APIRouter(prefix="/categories", tags=["categories"])


# ── Helper ────────────────────────────────────────────────────────────────────

def _get_category_or_404(category_id: str, user_id: str, db: Session) -> Category:
    category = db.query(Category).filter(
        Category.id == category_id,
        Category.user_id == user_id,
        Category.deleted_at.is_(None),
    ).first()
    if not category:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Category not found")
    return category


# ── Routes ────────────────────────────────────────────────────────────────────

@router.get("", response_model=list[CategoryResponse])
def list_categories(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """List all categories for the current user."""
    return db.query(Category).filter(
        Category.user_id == current_user.id,
        Category.deleted_at.is_(None),
    ).order_by(Category.name).all()


@router.post("", response_model=CategoryResponse, status_code=status.HTTP_201_CREATED)
def create_category(
    category_in: CategoryCreate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Create a new category."""
    now = datetime.now(timezone.utc)
    category = Category(
        id=str(uuid.uuid4()),
        user_id=current_user.id,
        name=category_in.name,
        colour=category_in.colour,
        icon=category_in.icon,
        created_at=now,
        updated_at=now,
    )
    db.add(category)
    db.commit()
    db.refresh(category)
    return category


@router.patch("/{category_id}", response_model=CategoryResponse)
def update_category(
    category_id: str,
    category_in: CategoryUpdate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Update a category's name, colour or icon."""
    category = _get_category_or_404(category_id, current_user.id, db)

    for key, value in category_in.model_dump(exclude_unset=True).items():
        setattr(category, key, value)

    category.updated_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(category)
    return category


@router.delete("/{category_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_category(
    category_id: str,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Soft-delete a category."""
    category = _get_category_or_404(category_id, current_user.id, db)
    category.deleted_at = datetime.now(timezone.utc)
    category.updated_at = datetime.now(timezone.utc)
    db.commit()