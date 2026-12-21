import sqlalchemy as sa
from alembic import op

revision = "003_amenities_photos_favorites"
down_revision = "002_owners_reviews"


def upgrade():
    op.add_column(
        "hotels",
        sa.Column("amenities", sa.String(500), nullable=False, server_default=""),
    )
    op.add_column(
        "hotels",
        sa.Column("photos", sa.String(5000), nullable=False, server_default=""),
    )
    op.add_column("reviews", sa.Column("reply", sa.String(2000), nullable=True))
    op.add_column("reviews", sa.Column("reply_at", sa.DateTime, nullable=True))
    op.create_table(
        "favorites",
        sa.Column("user_id", sa.Integer, primary_key=True),
        sa.Column(
            "hotel_id",
            sa.Integer,
            sa.ForeignKey("hotels.id", ondelete="CASCADE"),
            primary_key=True,
        ),
        sa.Column(
            "created_at", sa.DateTime, nullable=False, server_default=sa.func.now()
        ),
    )
    op.create_index("ix_favorites_hotel_id", "favorites", ["hotel_id"])


def downgrade():
    # Как в 002: DROP COLUMN без пересоздания таблиц, чтобы сохранить CHECK и индексы.
    op.drop_index("ix_favorites_hotel_id", table_name="favorites")
    op.drop_table("favorites")
    op.execute("ALTER TABLE reviews DROP COLUMN reply_at")
    op.execute("ALTER TABLE reviews DROP COLUMN reply")
    op.execute("ALTER TABLE hotels DROP COLUMN photos")
    op.execute("ALTER TABLE hotels DROP COLUMN amenities")
