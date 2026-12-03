"""add name to users

Revision ID: 64f34a975e62
Revises: ebe9e4704941
Create Date: 2026-12-02 13:29:00.929038

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = '64f34a975e62'
down_revision: Union[str, Sequence[str], None] = 'ebe9e4704941'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Upgrade schema."""
    op.add_column('users', sa.Column('name', sa.String(), nullable=True))


def downgrade() -> None:
    """Downgrade schema."""
    op.drop_column('users', 'name')
