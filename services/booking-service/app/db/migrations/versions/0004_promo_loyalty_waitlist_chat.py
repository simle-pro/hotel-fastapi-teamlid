"""promo codes, loyalty discounts, waitlist, chat

Revision ID: 0004
Revises: 0003
Create Date: 2026-12-22

"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision: str = "0004"
down_revision: str | None = "0003"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column("bookings", sa.Column("base_price", sa.Numeric(10, 2), nullable=True))
    op.add_column(
        "bookings", sa.Column("discount", sa.Numeric(10, 2), nullable=False, server_default="0")
    )
    op.add_column("bookings", sa.Column("promo_code", sa.String(length=20), nullable=True))
    op.add_column(
        "bookings", sa.Column("promo_percent", sa.Integer(), nullable=False, server_default="0")
    )
    op.add_column(
        "bookings", sa.Column("loyalty_percent", sa.Integer(), nullable=False, server_default="0")
    )

    op.create_table(
        "promo_codes",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("code", sa.String(length=20), nullable=False),
        sa.Column("percent", sa.Integer(), nullable=False),
        sa.Column("description", sa.String(length=255), nullable=True),
        sa.Column("is_public", sa.Boolean(), nullable=False, server_default=sa.text("0")),
        sa.Column("active", sa.Boolean(), nullable=False, server_default=sa.text("1")),
        sa.Column("valid_until", sa.Date(), nullable=True),
        sa.Column("max_uses", sa.Integer(), nullable=True),
        sa.Column("uses", sa.Integer(), nullable=False, server_default="0"),
        sa.Column(
            "created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
        sa.CheckConstraint("percent BETWEEN 1 AND 90", name="ck_promo_percent"),
        sa.CheckConstraint("uses >= 0", name="ck_promo_uses"),
    )
    op.create_index("ix_promo_codes_code", "promo_codes", ["code"], unique=True)

    op.create_table(
        "waitlist",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("user_id", sa.Integer(), nullable=False),
        sa.Column("guest_email", sa.String(length=255), nullable=True),
        sa.Column("room_id", sa.Integer(), nullable=False),
        sa.Column("hotel_id", sa.Integer(), nullable=True),
        sa.Column("hotel_name", sa.String(length=255), nullable=True),
        sa.Column("room_type", sa.String(length=64), nullable=True),
        sa.Column("check_in", sa.Date(), nullable=False),
        sa.Column("check_out", sa.Date(), nullable=False),
        sa.Column("status", sa.String(length=16), nullable=False),
        sa.Column(
            "created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
        sa.Column("notified_at", sa.DateTime(timezone=True), nullable=True),
        sa.CheckConstraint("check_out > check_in", name="ck_waitlist_dates"),
    )
    op.create_index("ix_waitlist_user_id", "waitlist", ["user_id"])
    op.create_index("ix_waitlist_room_id", "waitlist", ["room_id"])
    op.create_index("ix_waitlist_room_status", "waitlist", ["room_id", "status"])

    op.create_table(
        "chat_threads",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("hotel_id", sa.Integer(), nullable=False),
        sa.Column("hotel_name", sa.String(length=255), nullable=False),
        sa.Column("owner_id", sa.Integer(), nullable=True),
        sa.Column("guest_id", sa.Integer(), nullable=False),
        sa.Column("guest_name", sa.String(length=255), nullable=False),
        sa.Column(
            "created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
        sa.Column("last_message_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("last_message", sa.String(length=255), nullable=True),
        sa.Column("guest_unread", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("staff_unread", sa.Integer(), nullable=False, server_default="0"),
        sa.UniqueConstraint("hotel_id", "guest_id", name="uq_chat_hotel_guest"),
    )
    op.create_index("ix_chat_threads_hotel_id", "chat_threads", ["hotel_id"])
    op.create_index("ix_chat_threads_owner_id", "chat_threads", ["owner_id"])
    op.create_index("ix_chat_threads_guest_id", "chat_threads", ["guest_id"])

    op.create_table(
        "chat_messages",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column(
            "thread_id",
            sa.Integer(),
            sa.ForeignKey("chat_threads.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column("sender_id", sa.Integer(), nullable=False),
        sa.Column("sender_role", sa.String(length=8), nullable=False),
        sa.Column("text", sa.Text(), nullable=False),
        sa.Column(
            "created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
    )
    op.create_index("ix_chat_messages_thread_id", "chat_messages", ["thread_id"])


def downgrade() -> None:
    op.drop_table("chat_messages")
    op.drop_table("chat_threads")
    op.drop_table("waitlist")
    op.drop_table("promo_codes")
    with op.batch_alter_table("bookings") as batch:
        for column in ("loyalty_percent", "promo_percent", "promo_code", "discount", "base_price"):
            batch.drop_column(column)
