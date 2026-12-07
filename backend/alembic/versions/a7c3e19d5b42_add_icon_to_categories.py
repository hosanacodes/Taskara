"""add icon to categories

Revision ID: a7c3e19d5b42
Revises: 64f34a975e62
Create Date: 2026-12-07 12:00:00.000000

"""
from datetime import datetime, timezone
from typing import Sequence, Union
import uuid

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = 'a7c3e19d5b42'
down_revision: Union[str, Sequence[str], None] = '64f34a975e62'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None

# The default categories as they were when this migration was written:
# (name, colour, icon). A copy, so that later changes to the app's own list
# cannot change what this migration does.
DEFAULT_CATEGORIES = [
    ("Work",     "#4F52E8", "checklist"),
    ("Health",   "#34C27A", "ring"),
    ("Personal", "#F59E0B", "cards"),
    ("Finance",  "#14B8A6", "columns"),
    ("Home",     "#A855F7", "grid"),
]


def upgrade() -> None:
    """Upgrade schema, and give every live account the default categories."""
    op.add_column('categories', sa.Column('icon', sa.String(), nullable=True))

    bind = op.get_bind()
    # One time for every row written here, so devices receive it on their next pull.
    now = datetime.now(timezone.utc)

    # Each user's live categories by name, trimmed and without case.
    live: dict[str, dict[str, list]] = {}
    rows = bind.execute(sa.text(
        "SELECT id, user_id, name, icon FROM categories WHERE deleted_at IS NULL"
    ))
    for row in rows:
        by_name = live.setdefault(row.user_id, {})
        by_name.setdefault(row.name.strip().lower(), []).append(row)

    insert = sa.text(
        "INSERT INTO categories (id, user_id, name, colour, icon, created_at, updated_at) "
        "VALUES (:id, :user_id, :name, :colour, :icon, :now, :now)"
    )
    set_icon = sa.text(
        "UPDATE categories SET icon = :icon, updated_at = :now WHERE id = :id"
    )

    # A soft-deleted account gets nothing, and its categories are left alone.
    user_ids = bind.execute(
        sa.text("SELECT id FROM users WHERE deleted_at IS NULL")
    ).scalars().all()
    for user_id in user_ids:
        have = live.get(user_id, {})
        for name, colour, icon in DEFAULT_CATEGORIES:
            existing = have.get(name.lower())
            if existing is None:
                bind.execute(insert, {
                    "id": str(uuid.uuid4()),
                    "user_id": user_id,
                    "name": name,
                    "colour": colour,
                    "icon": icon,
                    "now": now,
                })
                continue
            # The user's own category keeps its name and colour.
            for row in existing:
                if row.icon is None:
                    bind.execute(set_icon, {"icon": icon, "now": now, "id": row.id})


def downgrade() -> None:
    """Downgrade schema. The categories added by the upgrade stay."""
    op.drop_column('categories', 'icon')
