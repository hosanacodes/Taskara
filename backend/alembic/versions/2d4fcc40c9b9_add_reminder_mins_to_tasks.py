"""add reminder_mins to tasks

Revision ID: 2d4fcc40c9b9
Revises: c4d8f2a61b93
Create Date: 2026-12-08 12:00:00.000000

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = '2d4fcc40c9b9'
down_revision: Union[str, Sequence[str], None] = 'c4d8f2a61b93'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Tasks gain an optional reminder, in minutes before due_at."""
    op.add_column('tasks', sa.Column('reminder_mins', sa.Integer(), nullable=True))


def downgrade() -> None:
    """Downgrade schema. Stored reminders are lost."""
    op.drop_column('tasks', 'reminder_mins')
