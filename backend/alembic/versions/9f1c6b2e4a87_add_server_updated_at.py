"""add server_updated_at for the pull

Revision ID: 9f1c6b2e4a87
Revises: 2d4fcc40c9b9
Create Date: 2026-12-11 12:00:00.000000

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = '9f1c6b2e4a87'
down_revision: Union[str, Sequence[str], None] = '2d4fcc40c9b9'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None

TABLES = ('tasks', 'categories', 'subtasks')


def upgrade() -> None:
    """
    Rows gain the time the database stored them, which the pull filters on.
    Existing rows get the time of this migration, so each device receives them
    all once more.
    """
    for table in TABLES:
        op.add_column(table, sa.Column('server_updated_at', sa.DateTime(timezone=True), nullable=True))
        op.execute(f'UPDATE {table} SET server_updated_at = clock_timestamp()')
        op.alter_column(
            table,
            'server_updated_at',
            nullable=False,
            server_default=sa.text('clock_timestamp()'),
        )
        op.create_index(f'ix_{table}_server_updated_at', table, ['server_updated_at'])


def downgrade() -> None:
    """Downgrade schema. The stored times are lost."""
    for table in TABLES:
        op.drop_index(f'ix_{table}_server_updated_at', table_name=table)
        op.drop_column(table, 'server_updated_at')
