"""add subtask sync columns

Revision ID: c4d8f2a61b93
Revises: a7c3e19d5b42
Create Date: 2026-12-07 16:00:00.000000

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = 'c4d8f2a61b93'
down_revision: Union[str, Sequence[str], None] = 'a7c3e19d5b42'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Sub-tasks gain a soft delete, and indexes for the sync queries."""
    op.add_column('subtasks', sa.Column('deleted_at', sa.DateTime(timezone=True), nullable=True))
    op.create_index('ix_subtasks_task_id', 'subtasks', ['task_id'])
    op.create_index('ix_subtasks_updated_at', 'subtasks', ['updated_at'])


def downgrade() -> None:
    """Downgrade schema. Soft-deleted sub-tasks become live rows again."""
    op.drop_index('ix_subtasks_updated_at', table_name='subtasks')
    op.drop_index('ix_subtasks_task_id', table_name='subtasks')
    op.drop_column('subtasks', 'deleted_at')
