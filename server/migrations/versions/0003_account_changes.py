"""Add the account change and operation journal.

Revision ID: 0003_account_changes
Revises: 0002_nutrition_goals
"""
import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects.postgresql import JSONB

revision = "0003_account_changes"
down_revision = "0002_nutrition_goals"
branch_labels = None
depends_on = None


def upgrade():
    op.add_column("nutrition_goals", sa.Column("version", sa.Integer(), server_default="1", nullable=False))
    op.create_table(
        "account_changes",
        sa.Column("sequence", sa.Integer(), primary_key=True),
        sa.Column("account_id", sa.String(36), sa.ForeignKey("accounts.id", ondelete="CASCADE"), nullable=False),
        sa.Column("operation_id", sa.String(36), nullable=False),
        sa.Column("resource_type", sa.String(24), nullable=False),
        sa.Column("resource_id", sa.String(36), nullable=False),
        sa.Column("action", sa.String(12), nullable=False),
        sa.Column("version", sa.Integer()),
        sa.Column("resource", sa.JSON().with_variant(JSONB(), "postgresql")),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_account_changes_sequence", "account_changes", ["account_id", "sequence"])
    op.create_index("ix_account_changes_operation", "account_changes", ["account_id", "operation_id"])
    op.create_index("ix_account_changes_resource", "account_changes", ["account_id", "resource_type", "resource_id"])


def downgrade():
    op.drop_table("account_changes")
    op.drop_column("nutrition_goals", "version")
