from __future__ import annotations

from datetime import date
from typing import Any
from uuid import UUID, uuid4

from dynno_customs_api.models.domain import (
    BooleanFieldRecord,
    DateFieldRecord,
    DecimalFieldRecord,
    DocumentPackRecord,
    FieldOverrideRecord,
    IntegerFieldRecord,
    NormalizedDocumentRecord,
    ReviewDecisionRecord,
    ReviewDecisionStatus,
    StringFieldRecord,
    UserRecord,
    ValidationReportRecord,
)
from dynno_customs_api.services.auth_security import utc_now
from dynno_customs_api.services.document_pack_store import document_pack_store
from dynno_customs_api.services.operator_review_store import operator_review_store


STRING_FIELDS = {
    "shipper_name", "buyer_name", "seller_name", "consignee_name", "manufacturer_name",
    "contract_no", "addendum_no", "invoice_no", "payment_terms", "incoterms", "currency",
    "container_no", "package_type", "bl_no", "batch_no", "cargo_description", "origin_country",
}
DATE_FIELDS = {"contract_date", "addendum_date", "invoice_date", "bl_date", "manufacture_date", "expiry_date"}
DECIMAL_FIELDS = {
    "gross_weight_kg", "net_weight_kg", "package_weight_kg", "empty_package_weight_kg",
    "pallet_weight_kg", "total_amount",
}
INTEGER_FIELDS = {"pallet_quantity", "items_quantity", "packages_quantity"}
BOOLEAN_FIELDS = {"has_pallets", "document_presence"}
SUPPORTED_FIELD_KEYS = STRING_FIELDS | DATE_FIELDS | DECIMAL_FIELDS | INTEGER_FIELDS | BOOLEAN_FIELDS


def _coerce_value(field_key: str, value: Any) -> str | date | float | int | bool:
    if field_key in STRING_FIELDS:
        if not isinstance(value, str) or not value.strip():
            raise ValueError("Override value must be a non-empty string.")
        return value.strip()
    if field_key in DATE_FIELDS:
        if not isinstance(value, str):
            raise ValueError("Date overrides must use YYYY-MM-DD format.")
        try:
            return date.fromisoformat(value.strip())
        except ValueError as exc:
            raise ValueError("Date overrides must use YYYY-MM-DD format.") from exc
    if field_key in DECIMAL_FIELDS:
        if isinstance(value, bool):
            raise ValueError("Numeric override value is invalid.")
        try:
            return float(value)
        except (TypeError, ValueError) as exc:
            raise ValueError("Numeric override value is invalid.") from exc
    if field_key in INTEGER_FIELDS:
        if isinstance(value, bool):
            raise ValueError("Integer override value is invalid.")
        try:
            converted = int(value)
        except (TypeError, ValueError) as exc:
            raise ValueError("Integer override value is invalid.") from exc
        if str(converted) != str(value).strip() and not isinstance(value, int):
            raise ValueError("Integer override value is invalid.")
        return converted
    if field_key in BOOLEAN_FIELDS:
        if isinstance(value, bool):
            return value
        if isinstance(value, str) and value.strip().lower() in {"true", "false"}:
            return value.strip().lower() == "true"
        raise ValueError("Boolean override value must be true or false.")
    raise ValueError(f"Unsupported top-level field: {field_key}")


def _field_record(field_key: str, value: Any, existing: Any) -> Any:
    common = {
        "value": value,
        "normalized_value": value,
        "confidence": None,
        "derived": True,
    }
    if existing is not None and not isinstance(existing, list):
        return existing.model_copy(update=common)
    if field_key in STRING_FIELDS:
        return StringFieldRecord(**common)
    if field_key in DATE_FIELDS:
        return DateFieldRecord(**common)
    if field_key in DECIMAL_FIELDS:
        return DecimalFieldRecord(**common)
    if field_key in INTEGER_FIELDS:
        return IntegerFieldRecord(**common)
    if field_key in BOOLEAN_FIELDS:
        return BooleanFieldRecord(**common)
    raise ValueError(f"Unsupported top-level field: {field_key}")


def apply_field_overrides(pack: DocumentPackRecord, overrides: list[FieldOverrideRecord]) -> DocumentPackRecord:
    by_document: dict[UUID, list[FieldOverrideRecord]] = {}
    for item in overrides:
        by_document.setdefault(item.document_id, []).append(item)

    documents: list[NormalizedDocumentRecord] = []
    for document in pack.normalized_documents:
        update: dict[str, Any] = {}
        for item in by_document.get(document.document_id, []):
            existing = getattr(document.fields, item.field_key, None)
            update[item.field_key] = _field_record(item.field_key, _coerce_value(item.field_key, item.value), existing)
        documents.append(document.model_copy(update={"fields": document.fields.model_copy(update=update)}) if update else document)
    return pack.model_copy(update={"normalized_documents": documents})


def save_field_override(
    pack_id: UUID,
    document_id: UUID,
    field_key: str,
    value: Any,
    reason: str,
    user: UserRecord,
) -> FieldOverrideRecord:
    pack = document_pack_store.get(pack_id)
    if pack is None:
        raise LookupError("Document pack not found.")
    document = next((item for item in pack.normalized_documents if item.document_id == document_id), None)
    if document is None:
        raise LookupError("Normalized document not found in this pack.")
    if field_key not in SUPPORTED_FIELD_KEYS:
        raise ValueError(f"Unsupported top-level field: {field_key}")
    if len(reason.strip()) < 2:
        raise ValueError("Override reason must contain at least 2 non-space characters.")

    converted = _coerce_value(field_key, value)
    existing_field = getattr(document.fields, field_key, None)
    original_value = None
    if existing_field is not None:
        if isinstance(existing_field, list):
            original_value = [item.value for item in existing_field]
        else:
            original_value = existing_field.value

    now = utc_now()
    previous = operator_review_store.get_override(pack_id, document_id, field_key)
    item = FieldOverrideRecord(
        override_id=previous.override_id if previous else uuid4(),
        pack_id=pack_id,
        document_id=document_id,
        field_key=field_key,
        original_value=original_value,
        value=converted,
        reason=reason.strip(),
        updated_by_user_id=user.user_id,
        updated_by_name=user.full_name,
        created_at=previous.created_at if previous else now,
        updated_at=now,
    )
    operator_review_store.save_override(item)
    operator_review_store.clear_review_decision(pack_id)
    return item


def delete_field_override(pack_id: UUID, document_id: UUID, field_key: str) -> bool:
    deleted = operator_review_store.delete_override(pack_id, document_id, field_key)
    if deleted:
        operator_review_store.clear_review_decision(pack_id)
    return deleted


def confirm_review(
    pack: DocumentPackRecord,
    report: ValidationReportRecord,
    status: ReviewDecisionStatus,
    comment: str | None,
    user: UserRecord,
) -> ReviewDecisionRecord:
    overrides = operator_review_store.list_overrides(pack.pack_id)
    if any(item.updated_at > report.generated_at for item in overrides):
        raise ValueError("Field changes are pending. Rerun validation before confirming the review.")

    blocking = [item for item in report.results if item.status in {"failed", "needs_review"} and item.severity == "error"]
    exceptions = [item for item in report.results if item.status != "passed"]
    if blocking:
        raise ValueError("Blocking validation issues must be resolved before confirmation.")
    if status == "confirmed" and exceptions:
        raise ValueError("Use confirmed_with_exceptions while warnings or skipped checks remain.")

    now = utc_now()
    previous = operator_review_store.get_review_decision(pack.pack_id)
    decision = ReviewDecisionRecord(
        decision_id=previous.decision_id if previous else uuid4(),
        pack_id=pack.pack_id,
        report_id=report.report_id,
        status=status,
        comment=comment.strip() if comment and comment.strip() else None,
        confirmed_by_user_id=user.user_id,
        confirmed_by_name=user.full_name,
        confirmed_at=now,
    )
    return operator_review_store.save_review_decision(decision)
