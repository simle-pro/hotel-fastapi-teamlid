"""promo code: one active booking per guest

Revision ID: 0005
Revises: 0004
Create Date: 2026-12-22

"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision: str = "0005"
down_revision: str | None = "0004"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None

WHERE = "promo_code IS NOT NULL AND status != 'cancelled'"


def upgrade() -> None:
    # До этой версии один гость мог применить код несколько раз. У таких повторов
    # (кроме самой ранней брони) убираем отметку о коде, чтобы создать уникальный индекс.
    # Цена и процент скидки у этих броней не меняются.
    op.execute(sa.text(f"""
            UPDATE bookings SET promo_code = NULL
            WHERE {WHERE} AND id NOT IN (
                SELECT MIN(id) FROM bookings WHERE {WHERE} GROUP BY user_id, promo_code
            )
            """))
    op.create_index(
        "uq_bookings_user_promo_active",
        "bookings",
        ["user_id", "promo_code"],
        unique=True,
        sqlite_where=sa.text(WHERE),
        postgresql_where=sa.text(WHERE),
    )


def downgrade() -> None:
    op.drop_index("uq_bookings_user_promo_active", table_name="bookings")
