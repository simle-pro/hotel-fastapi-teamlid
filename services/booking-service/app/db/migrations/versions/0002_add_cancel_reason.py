"""add cancel_reason to bookings

Revision ID: 0002
Revises: 0001
Create Date: 2026-12-21

"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision: str = "0002"
down_revision: str | None = "0001"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    # Новая nullable-колонка: SQLite умеет ADD COLUMN без пересоздания таблицы.
    op.add_column("bookings", sa.Column("cancel_reason", sa.String(length=255), nullable=True))


def downgrade() -> None:
    with op.batch_alter_table("bookings") as batch:
        batch.drop_column("cancel_reason")
