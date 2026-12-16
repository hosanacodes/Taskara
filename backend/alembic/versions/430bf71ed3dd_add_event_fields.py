"""add event fields to tasks

Revision ID: 430bf71ed3dd
Revises: 9f1c6b2e4a87
Create Date: 2026-12-16 12:00:00.000000

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = '430bf71ed3dd'
down_revision: Union[str, Sequence[str], None] = '9f1c6b2e4a87'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Tasks gain what an event needs. Every existing row becomes a plain task."""
    op.add_column('tasks', sa.Column('kind', sa.String(), server_default='task', nullable=False))
    op.add_column('tasks', sa.Column('end_at', sa.DateTime(timezone=True), nullable=True))
    op.add_column('tasks', sa.Column('is_all_day', sa.Boolean(), server_default=sa.false(), nullable=False))
    op.add_column('tasks', sa.Column('location', sa.String(), nullable=True))


def downgrade() -> None:
    """Downgrade schema. Stored event details are lost."""
    op.drop_column('tasks', 'location')
    op.drop_column('tasks', 'is_all_day')
    op.drop_column('tasks', 'end_at')
    op.drop_column('tasks', 'kind')
