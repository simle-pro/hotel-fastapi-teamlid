import sqlalchemy as sa
from alembic import op

revision = "002_owners_reviews"
down_revision = "001_catalog"


def upgrade():
    op.add_column("hotels", sa.Column("owner_id", sa.Integer, nullable=True))
    op.add_column(
        "hotels",
        sa.Column("reviews_count", sa.Integer, nullable=False, server_default="0"),
    )
    op.create_index("ix_hotels_owner_id", "hotels", ["owner_id"])
    # Рейтинг теперь — средняя оценка гостей; до первых отзывов он равен 0.
    op.execute("UPDATE hotels SET rating = 0")
    op.add_column("room_stays", sa.Column("user_id", sa.Integer, nullable=True))
    op.create_index("ix_room_stays_user_id", "room_stays", ["user_id"])
    op.create_table(
        "reviews",
        sa.Column("id", sa.Integer, primary_key=True),
        sa.Column(
            "hotel_id",
            sa.Integer,
            sa.ForeignKey("hotels.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column("user_id", sa.Integer, nullable=False),
        sa.Column("author", sa.String(100), nullable=False),
        sa.Column("rating", sa.Integer, nullable=False),
        sa.Column("comment", sa.String(2000), nullable=False),
        sa.Column(
            "created_at", sa.DateTime, nullable=False, server_default=sa.func.now()
        ),
        sa.Column(
            "updated_at", sa.DateTime, nullable=False, server_default=sa.func.now()
        ),
        sa.UniqueConstraint("hotel_id", "user_id", name="uq_reviews_hotel_user"),
        sa.CheckConstraint("rating BETWEEN 1 AND 5", name="ck_reviews_rating"),
    )
    op.create_index("ix_reviews_hotel_id", "reviews", ["hotel_id"])


def downgrade():
    # ALTER TABLE ... DROP COLUMN (SQLite 3.35+ и PostgreSQL) — без пересоздания таблиц,
    # чтобы не потерять CHECK-ограничения и индекс lower(city).
    op.drop_table("reviews")
    op.drop_index("ix_room_stays_user_id", table_name="room_stays")
    op.execute("ALTER TABLE room_stays DROP COLUMN user_id")
    op.drop_index("ix_hotels_owner_id", table_name="hotels")
    op.execute("ALTER TABLE hotels DROP COLUMN reviews_count")
    op.execute("ALTER TABLE hotels DROP COLUMN owner_id")
