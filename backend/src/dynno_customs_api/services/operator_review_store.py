from __future__ import annotations

from uuid import UUID

from sqlalchemy import delete, insert, select, update

from dynno_customs_api.models.domain import FieldOverrideRecord, ReviewDecisionRecord
from dynno_customs_api.services.database import field_overrides_table, get_engine, review_decisions_table


class SqlOperatorReviewStore:
    def save_override(self, item: FieldOverrideRecord) -> FieldOverrideRecord:
        values = {
            "override_id": str(item.override_id),
            "pack_id": str(item.pack_id),
            "document_id": str(item.document_id),
            "field_key": item.field_key,
            "updated_by_user_id": str(item.updated_by_user_id),
            "created_at": item.created_at,
            "updated_at": item.updated_at,
            "payload": item.model_dump(mode="json"),
        }

        with get_engine().begin() as connection:
            existing = connection.execute(
                select(field_overrides_table.c.override_id).where(
                    field_overrides_table.c.pack_id == str(item.pack_id),
                    field_overrides_table.c.document_id == str(item.document_id),
                    field_overrides_table.c.field_key == item.field_key,
                )
            ).scalar_one_or_none()
            if existing is None:
                connection.execute(insert(field_overrides_table).values(**values))
            else:
                connection.execute(
                    update(field_overrides_table)
                    .where(field_overrides_table.c.override_id == existing)
                    .values(**values)
                )
        return item

    def get_override(self, pack_id: UUID, document_id: UUID, field_key: str) -> FieldOverrideRecord | None:
        with get_engine().begin() as connection:
            row = connection.execute(
                select(field_overrides_table.c.payload).where(
                    field_overrides_table.c.pack_id == str(pack_id),
                    field_overrides_table.c.document_id == str(document_id),
                    field_overrides_table.c.field_key == field_key,
                )
            ).one_or_none()
        return FieldOverrideRecord.model_validate(row.payload) if row is not None else None

    def list_overrides(self, pack_id: UUID) -> list[FieldOverrideRecord]:
        with get_engine().begin() as connection:
            rows = connection.execute(
                select(field_overrides_table.c.payload)
                .where(field_overrides_table.c.pack_id == str(pack_id))
                .order_by(field_overrides_table.c.created_at, field_overrides_table.c.field_key)
            ).all()
        return [FieldOverrideRecord.model_validate(row.payload) for row in rows]

    def delete_override(self, pack_id: UUID, document_id: UUID, field_key: str) -> bool:
        with get_engine().begin() as connection:
            result = connection.execute(
                delete(field_overrides_table).where(
                    field_overrides_table.c.pack_id == str(pack_id),
                    field_overrides_table.c.document_id == str(document_id),
                    field_overrides_table.c.field_key == field_key,
                )
            )
        return bool(result.rowcount)

    def save_review_decision(self, item: ReviewDecisionRecord) -> ReviewDecisionRecord:
        values = {
            "decision_id": str(item.decision_id),
            "pack_id": str(item.pack_id),
            "report_id": str(item.report_id),
            "status": item.status,
            "confirmed_by_user_id": str(item.confirmed_by_user_id),
            "confirmed_at": item.confirmed_at,
            "payload": item.model_dump(mode="json"),
        }
        with get_engine().begin() as connection:
            existing = connection.execute(
                select(review_decisions_table.c.decision_id).where(review_decisions_table.c.pack_id == str(item.pack_id))
            ).scalar_one_or_none()
            if existing is None:
                connection.execute(insert(review_decisions_table).values(**values))
            else:
                connection.execute(
                    update(review_decisions_table)
                    .where(review_decisions_table.c.decision_id == existing)
                    .values(**values)
                )
        return item

    def get_review_decision(self, pack_id: UUID) -> ReviewDecisionRecord | None:
        with get_engine().begin() as connection:
            row = connection.execute(
                select(review_decisions_table.c.payload).where(review_decisions_table.c.pack_id == str(pack_id))
            ).one_or_none()
        return ReviewDecisionRecord.model_validate(row.payload) if row is not None else None

    def clear_review_decision(self, pack_id: UUID) -> None:
        with get_engine().begin() as connection:
            connection.execute(delete(review_decisions_table).where(review_decisions_table.c.pack_id == str(pack_id)))

    def clear(self) -> None:
        with get_engine().begin() as connection:
            connection.execute(delete(review_decisions_table))
            connection.execute(delete(field_overrides_table))


operator_review_store = SqlOperatorReviewStore()
