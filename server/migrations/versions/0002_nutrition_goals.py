"""Store the daily nutrition target timeline.

Revision ID: 0002_nutrition_goals
Revises: 0001_initial_schema
"""
import sqlalchemy as sa
from alembic import op

revision = "0002_nutrition_goals"
down_revision = "0001_initial_schema"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        "nutrition_goals",
        sa.Column("account_id", sa.String(36), sa.ForeignKey("accounts.id", ondelete="CASCADE"), primary_key=True),
        sa.Column("effective_from", sa.Date(), primary_key=True),
        sa.Column("daily_kcal_target", sa.Integer()),
        sa.Column("protein_g_target", sa.Float()),
        sa.Column("carbohydrate_g_target", sa.Float()),
        sa.Column("fat_g_target", sa.Float()),
    )
    if op.get_bind().dialect.name == "postgresql":
        local_day = "CAST(p.updated_at AT TIME ZONE COALESCE(tz.name, 'UTC') AS date)"
        time_zones = "LEFT JOIN pg_timezone_names AS tz ON tz.name = a.time_zone"
    else:
        local_day = "date(p.updated_at)"
        time_zones = ""
    op.execute(sa.text(f"""
        INSERT INTO nutrition_goals (
            account_id, effective_from, daily_kcal_target,
            protein_g_target, carbohydrate_g_target, fat_g_target
        )
        SELECT p.account_id, {local_day}, p.daily_kcal_target,
               p.protein_g_target, p.carbohydrate_g_target, p.fat_g_target
        FROM nutrition_profiles AS p
        JOIN accounts AS a ON a.id = p.account_id
        {time_zones}
    """))


def downgrade():
    op.drop_table("nutrition_goals")
