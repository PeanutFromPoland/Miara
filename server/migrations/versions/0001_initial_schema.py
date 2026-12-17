"""Create initial Miara API schema.

Revision ID: 0001_initial_schema
Revises:
"""
from alembic import op

from app.db import Base
from app import models  # noqa: F401: register mapped tables on Base.metadata

revision = "0001_initial_schema"
down_revision = None
branch_labels = None
depends_on = None

INITIAL_TABLES = (
    "accounts", "external_identities", "sessions", "nutrition_profiles",
    "recipe_sources", "recipe_versions", "search_requests", "daily_plan_entries",
    "diary_entries", "operation_receipts",
)


def upgrade():
    Base.metadata.create_all(bind=op.get_bind(), tables=[Base.metadata.tables[name] for name in INITIAL_TABLES])


def downgrade():
    Base.metadata.drop_all(bind=op.get_bind(), tables=[Base.metadata.tables[name] for name in INITIAL_TABLES])
