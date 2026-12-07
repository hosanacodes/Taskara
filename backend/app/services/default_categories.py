from datetime import datetime, timezone
import uuid

from sqlalchemy.orm import Session

from app.models.category import Category

# The categories every account starts with: (name, colour, icon).
# The migration that added categories.icon reads this list too.
DEFAULT_CATEGORIES = [
    ("Work",     "#4F52E8", "checklist"),
    ("Health",   "#34C27A", "ring"),
    ("Personal", "#F59E0B", "cards"),
    ("Finance",  "#14B8A6", "columns"),
    ("Home",     "#A855F7", "grid"),
]


def add_default_categories(db: Session, user_id: str) -> None:
    """Add the default categories for a new user. The caller commits."""
    now = datetime.now(timezone.utc)
    for name, colour, icon in DEFAULT_CATEGORIES:
        db.add(Category(
            id=str(uuid.uuid4()),
            user_id=user_id,
            name=name,
            colour=colour,
            icon=icon,
            created_at=now,
            updated_at=now,
        ))
