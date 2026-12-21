"""reschedule and reminders

Revision ID: 0003
Revises: 0002
Create Date: 2026-12-21

"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision: str = "0003"
down_revision: str | None = "0002"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column("bookings", sa.Column("room_key", sa.String(length=36), nullable=True))
    op.add_column(
        "bookings", sa.Column("rescheduled_at", sa.DateTime(timezone=True), nullable=True)
    )
    op.add_column(
        "bookings", sa.Column("reminder_sent_at", sa.DateTime(timezone=True), nullable=True)
    )


def downgrade() -> None:
    with op.batch_alter_table("bookings") as batch:
        batch.drop_column("reminder_sent_at")
        batch.drop_column("rescheduled_at")
        batch.drop_column("room_key")
