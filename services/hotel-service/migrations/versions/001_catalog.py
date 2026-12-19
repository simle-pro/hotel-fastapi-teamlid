import sqlalchemy as sa
from alembic import op

revision = "001_catalog"
down_revision = None


def upgrade():
    op.create_table(
        "hotels",
        sa.Column("id", sa.Integer, primary_key=True),
        *[
            sa.Column(name, sa.String, nullable=False)
            for name in ("name", "city", "country", "address", "description")
        ],
        sa.Column("rating", sa.Numeric(2, 1), nullable=False),
        sa.CheckConstraint("rating BETWEEN 0 AND 5")
    )
    op.create_index("ix_hotels_city_lower", "hotels", [sa.text("lower(city)")])
    op.create_table(
        "rooms",
        sa.Column("id", sa.Integer, primary_key=True),
        sa.Column(
            "hotel_id",
            sa.Integer,
            sa.ForeignKey("hotels.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column("room_type", sa.String, nullable=False),
        sa.Column("price_per_night", sa.Numeric(10, 2), nullable=False),
        sa.Column("currency", sa.String(3), nullable=False),
        sa.Column("total_rooms", sa.Integer, nullable=False),
        sa.Column("available_rooms", sa.Integer, nullable=False),
        sa.CheckConstraint("available_rooms BETWEEN 0 AND total_rooms"),
        sa.CheckConstraint("price_per_night >= 0"),
    )
    op.create_index("ix_rooms_hotel_id", "rooms", ["hotel_id"])
    op.create_index("ix_rooms_price_per_night", "rooms", ["price_per_night"])
    op.create_table(
        "room_occupancy",
        sa.Column(
            "room_id",
            sa.Integer,
            sa.ForeignKey("rooms.id", ondelete="CASCADE"),
            primary_key=True,
        ),
        sa.Column("night", sa.Date, primary_key=True),
        sa.Column("occupied", sa.Integer, nullable=False),
        sa.CheckConstraint("occupied >= 0"),
    )

    op.create_table(
        "room_stays",
        sa.Column(
            "room_id",
            sa.Integer,
            sa.ForeignKey("rooms.id", ondelete="CASCADE"),
            primary_key=True,
        ),
        sa.Column("reference", sa.String(36), primary_key=True),
        sa.Column("check_in", sa.Date, nullable=False),
        sa.Column("check_out", sa.Date, nullable=False),
        sa.Column("cancelled", sa.Boolean, nullable=False),
    )


def downgrade():
    for table in ("room_stays", "room_occupancy", "rooms", "hotels"):
        op.drop_table(table)
