"""Add operator field overrides and review decisions.

Revision ID: 20260802_0003
Revises: 20260618_0002
Create Date: 2026-08-02 00:00:00
"""

from __future__ import annotations

from alembic import op
import sqlalchemy as sa


revision = "20260802_0003"
down_revision = "20260618_0002"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "field_overrides",
        sa.Column("override_id", sa.String(length=36), nullable=False),
        sa.Column("pack_id", sa.String(length=36), nullable=False),
        sa.Column("document_id", sa.String(length=36), nullable=False),
        sa.Column("field_key", sa.String(length=128), nullable=False),
        sa.Column("updated_by_user_id", sa.String(length=36), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("payload", sa.JSON(), nullable=False),
        sa.ForeignKeyConstraint(["pack_id"], ["document_packs.pack_id"], ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["updated_by_user_id"], ["users.user_id"], ondelete="RESTRICT"),
        sa.PrimaryKeyConstraint("override_id"),
        sa.UniqueConstraint("pack_id", "document_id", "field_key", name="uq_field_overrides_target"),
    )
    op.create_index("ix_field_overrides_pack_id", "field_overrides", ["pack_id"], unique=False)
    op.create_index("ix_field_overrides_document_id", "field_overrides", ["document_id"], unique=False)
    op.create_index("ix_field_overrides_field_key", "field_overrides", ["field_key"], unique=False)
    op.create_index("ix_field_overrides_updated_by_user_id", "field_overrides", ["updated_by_user_id"], unique=False)
    op.create_index("ix_field_overrides_created_at", "field_overrides", ["created_at"], unique=False)
    op.create_index("ix_field_overrides_updated_at", "field_overrides", ["updated_at"], unique=False)

    op.create_table(
        "review_decisions",
        sa.Column("decision_id", sa.String(length=36), nullable=False),
        sa.Column("pack_id", sa.String(length=36), nullable=False),
        sa.Column("report_id", sa.String(length=36), nullable=False),
        sa.Column("status", sa.String(length=64), nullable=False),
        sa.Column("confirmed_by_user_id", sa.String(length=36), nullable=False),
        sa.Column("confirmed_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("payload", sa.JSON(), nullable=False),
        sa.ForeignKeyConstraint(["pack_id"], ["document_packs.pack_id"], ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["report_id"], ["validation_reports.report_id"], ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["confirmed_by_user_id"], ["users.user_id"], ondelete="RESTRICT"),
        sa.PrimaryKeyConstraint("decision_id"),
    )
    op.create_index("ix_review_decisions_pack_id", "review_decisions", ["pack_id"], unique=True)
    op.create_index("ix_review_decisions_report_id", "review_decisions", ["report_id"], unique=False)
    op.create_index("ix_review_decisions_status", "review_decisions", ["status"], unique=False)
    op.create_index("ix_review_decisions_confirmed_by_user_id", "review_decisions", ["confirmed_by_user_id"], unique=False)
    op.create_index("ix_review_decisions_confirmed_at", "review_decisions", ["confirmed_at"], unique=False)


def downgrade() -> None:
    op.drop_index("ix_review_decisions_confirmed_at", table_name="review_decisions")
    op.drop_index("ix_review_decisions_confirmed_by_user_id", table_name="review_decisions")
    op.drop_index("ix_review_decisions_status", table_name="review_decisions")
    op.drop_index("ix_review_decisions_report_id", table_name="review_decisions")
    op.drop_index("ix_review_decisions_pack_id", table_name="review_decisions")
    op.drop_table("review_decisions")

    op.drop_index("ix_field_overrides_updated_at", table_name="field_overrides")
    op.drop_index("ix_field_overrides_created_at", table_name="field_overrides")
    op.drop_index("ix_field_overrides_updated_by_user_id", table_name="field_overrides")
    op.drop_index("ix_field_overrides_field_key", table_name="field_overrides")
    op.drop_index("ix_field_overrides_document_id", table_name="field_overrides")
    op.drop_index("ix_field_overrides_pack_id", table_name="field_overrides")
    op.drop_table("field_overrides")
