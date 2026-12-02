from uuid import UUID

from fastapi import APIRouter, File, HTTPException, UploadFile
from dynno_customs_api.config import settings
from dynno_customs_api.models.ai_explanation import ExplanationRequest, ExplanationResponse
from dynno_customs_api.services.ai_explanation import explain_discrepancy

from dynno_customs_api.api.dependencies import CurrentAuthSession
from dynno_customs_api.api.serializers import (
    to_validation_run_response,
    to_validation_run_summary_response,
)
from dynno_customs_api.models.api import (
    FieldOverrideRequest,
    ReviewDecisionRequest,
    ValidationRunListResponse,
    ValidationRunResponse,
    ValidationRunSummaryResponse,
)
from dynno_customs_api.services.operator_review_service import confirm_review, delete_field_override, save_field_override
from dynno_customs_api.services.validation_workflow import (
    create_validation_run as create_validation_run_workflow,
    get_latest_validation_run as get_latest_validation_run_workflow,
    list_validation_runs as list_validation_run_workflows,
    create_validation_report,
)


router = APIRouter()


@router.post("/{pack_id}/rules/{rule_code}/explanation")
def explain_validation_rule(pack_id: UUID, rule_code: str,
                            payload: ExplanationRequest, _auth_session: CurrentAuthSession) -> ExplanationResponse:
    result = get_latest_validation_run_workflow(pack_id)
    if result is None:
        raise HTTPException(status_code=404, detail="Validation run not found.")
    if result.report.report_id != payload.report_id or to_validation_run_response(result).has_pending_changes:
        raise HTTPException(status_code=409, detail="Отчёт изменился или есть непроверенные правки. Обновите проверку.")
    rule = next((item for item in result.report.results if item.rule_code == rule_code), None)
    if rule is None:
        raise HTTPException(status_code=404, detail="Rule not found in this report.")
    if rule.status == "passed":
        raise HTTPException(status_code=400, detail="This rule has no discrepancy to explain.")
    response = explain_discrepancy(result.report, rule, settings)
    refreshed = get_latest_validation_run_workflow(pack_id)
    if refreshed is None or refreshed.report.report_id != payload.report_id or to_validation_run_response(refreshed).has_pending_changes:
        raise HTTPException(status_code=409, detail="Проверка изменилась во время объяснения. Запросите новое пояснение.")
    return response


@router.post("", response_model=ValidationRunResponse)
async def create_validation_run(
    _auth_session: CurrentAuthSession,
    files: list[UploadFile] | None = File(default=None),
) -> ValidationRunResponse:
    result = await create_validation_run_workflow(files or [])
    return to_validation_run_response(result)


@router.get("", response_model=ValidationRunListResponse)
async def list_validation_runs(_auth_session: CurrentAuthSession) -> ValidationRunListResponse:
    items: list[ValidationRunSummaryResponse] = [
        to_validation_run_summary_response(item) for item in list_validation_run_workflows()
    ]
    return ValidationRunListResponse(items=items)


@router.get("/{pack_id}", response_model=ValidationRunResponse)
async def get_latest_validation_run(pack_id: UUID, _auth_session: CurrentAuthSession) -> ValidationRunResponse:
    result = get_latest_validation_run_workflow(pack_id)
    if result is None:
        raise HTTPException(status_code=404, detail="Document pack not found.")

    return to_validation_run_response(result)


@router.put("/{pack_id}/documents/{document_id}/fields/{field_key}/override", response_model=ValidationRunResponse)
async def put_field_override(
    pack_id: UUID,
    document_id: UUID,
    field_key: str,
    payload: FieldOverrideRequest,
    auth_session: CurrentAuthSession,
) -> ValidationRunResponse:
    try:
        save_field_override(pack_id, document_id, field_key, payload.value, payload.reason, auth_session.user)
    except LookupError as exc:
        raise HTTPException(status_code=404, detail=str(exc)) from exc
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc

    result = get_latest_validation_run_workflow(pack_id)
    if result is None:
        raise HTTPException(status_code=404, detail="Validation run not found.")
    return to_validation_run_response(result)


@router.delete("/{pack_id}/documents/{document_id}/fields/{field_key}/override", response_model=ValidationRunResponse)
async def remove_field_override(
    pack_id: UUID,
    document_id: UUID,
    field_key: str,
    _auth_session: CurrentAuthSession,
) -> ValidationRunResponse:
    if not delete_field_override(pack_id, document_id, field_key):
        raise HTTPException(status_code=404, detail="Field override not found.")
    result = get_latest_validation_run_workflow(pack_id)
    if result is None:
        raise HTTPException(status_code=404, detail="Validation run not found.")
    return to_validation_run_response(result)


@router.post("/{pack_id}/revalidate", response_model=ValidationRunResponse)
async def revalidate_run(pack_id: UUID, _auth_session: CurrentAuthSession) -> ValidationRunResponse:
    result = create_validation_report(pack_id, normalize_if_needed=False)
    if result is None:
        raise HTTPException(status_code=404, detail="Validation run not found.")
    return to_validation_run_response(result)


@router.post("/{pack_id}/confirm", response_model=ValidationRunResponse)
async def confirm_validation_run(
    pack_id: UUID,
    payload: ReviewDecisionRequest,
    auth_session: CurrentAuthSession,
) -> ValidationRunResponse:
    result = get_latest_validation_run_workflow(pack_id)
    if result is None:
        raise HTTPException(status_code=404, detail="Validation run not found.")
    try:
        confirm_review(result.pack, result.report, payload.status, payload.comment, auth_session.user)
    except ValueError as exc:
        raise HTTPException(status_code=409, detail=str(exc)) from exc
    refreshed = get_latest_validation_run_workflow(pack_id)
    if refreshed is None:
        raise HTTPException(status_code=404, detail="Validation run not found.")
    return to_validation_run_response(refreshed)
