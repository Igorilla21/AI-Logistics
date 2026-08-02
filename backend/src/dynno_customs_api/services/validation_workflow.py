from __future__ import annotations

from dataclasses import dataclass
from uuid import UUID

from fastapi import UploadFile

from dynno_customs_api.models.domain import DocumentPackRecord, FieldOverrideRecord, ReviewDecisionRecord, ValidationReportRecord
from dynno_customs_api.services.document_intake import create_document_pack as create_document_pack_record
from dynno_customs_api.services.document_pack_store import document_pack_store
from dynno_customs_api.services.normalization_service import normalize_document_pack
from dynno_customs_api.services.ocr_service import run_ocr_for_document_pack
from dynno_customs_api.services.operator_review_service import apply_field_overrides
from dynno_customs_api.services.operator_review_store import operator_review_store
from dynno_customs_api.services.rule_engine_runner import derive_pack_status, run_rule_engine
from dynno_customs_api.services.validation_report_store import validation_report_store


@dataclass(slots=True, frozen=True)
class ValidationWorkflowResult:
    pack: DocumentPackRecord
    report: ValidationReportRecord
    field_overrides: tuple[FieldOverrideRecord, ...] = ()
    review_decision: ReviewDecisionRecord | None = None


async def create_validation_run(files: list[UploadFile]) -> ValidationWorkflowResult:
    pack = await create_document_pack_record(files)
    return run_validation_pipeline(pack.pack_id)


def run_validation_pipeline(pack_id: UUID) -> ValidationWorkflowResult | None:
    pack = run_ocr_for_document_pack(pack_id)
    if pack is None:
        return None

    return create_validation_report(pack_id, normalize_if_needed=True)


def create_validation_report(pack_id: UUID, *, normalize_if_needed: bool = True) -> ValidationWorkflowResult | None:
    stored_pack = document_pack_store.get(pack_id)
    if stored_pack is None:
        return None

    if normalize_if_needed and not stored_pack.normalized_documents:
        stored_pack = normalize_document_pack(pack_id)
        if stored_pack is None:
            return None

    overrides = operator_review_store.list_overrides(pack_id)
    effective_pack = apply_field_overrides(stored_pack, overrides)
    report = run_rule_engine(effective_pack)
    persisted_pack = stored_pack.model_copy(
        update={
            "status": derive_pack_status(report),
            "updated_at": report.generated_at,
        }
    )
    document_pack_store.save(persisted_pack)
    validation_report_store.save(report)
    operator_review_store.clear_review_decision(pack_id)
    response_pack = effective_pack.model_copy(
        update={
            "status": persisted_pack.status,
            "updated_at": persisted_pack.updated_at,
        }
    )
    return ValidationWorkflowResult(pack=response_pack, report=report, field_overrides=tuple(overrides))


def get_latest_validation_run(pack_id: UUID) -> ValidationWorkflowResult | None:
    stored_pack = document_pack_store.get(pack_id)
    if stored_pack is None:
        return None

    report = validation_report_store.get_latest(pack_id)
    if report is None:
        return None

    overrides = operator_review_store.list_overrides(pack_id)
    return ValidationWorkflowResult(
        pack=apply_field_overrides(stored_pack, overrides),
        report=report,
        field_overrides=tuple(overrides),
        review_decision=operator_review_store.get_review_decision(pack_id),
    )


def list_validation_runs() -> list[ValidationWorkflowResult]:
    items: list[ValidationWorkflowResult] = []
    for stored_pack in document_pack_store.list():
        report = validation_report_store.get_latest(stored_pack.pack_id)
        if report is not None:
            overrides = operator_review_store.list_overrides(stored_pack.pack_id)
            items.append(
                ValidationWorkflowResult(
                    pack=apply_field_overrides(stored_pack, overrides),
                    report=report,
                    field_overrides=tuple(overrides),
                    review_decision=operator_review_store.get_review_decision(stored_pack.pack_id),
                )
            )

    items.sort(key=lambda item: item.report.generated_at, reverse=True)
    return items
