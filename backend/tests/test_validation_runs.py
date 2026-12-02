from io import BytesIO
from uuid import UUID, uuid4

from fastapi.testclient import TestClient
from PIL import Image

from dynno_customs_api.main import app
from dynno_customs_api.services import tesseract_ocr
from dynno_customs_api.services.document_pack_store import document_pack_store
from dynno_customs_api.services.validation_report_store import validation_report_store
from dynno_customs_api.models.domain import ValidationReportRecord, ValidationResultRecord, ValidationSummaryRecord
from dynno_customs_api.services.auth_security import utc_now


def _png_bytes() -> bytes:
    buffer = BytesIO()
    Image.new("RGB", (120, 60), "white").save(buffer, format="PNG")
    return buffer.getvalue()


def _fake_invoice_ocr_data(image, lang, output_type):
    text = (
        "QINGDAO RAITTE TECHNOLOGIES CO.,LTD. COMMERCIAL INVOICE "
        "TO:000 SOYUZOPTHIM LTD DATE: APR.13,2026 INV.NO.: 26RT0004 "
        "ADD 68 // Contract Ne QRT-SOH dated 01.09.2025 "
        "POLYACRYLAMIDE StabVisco FNL1 18000.00KG CNY9.1000/MT CNY 163800.00 "
        "PACKING: IN NET 25KG BAG CNY 163800.00 For"
    )
    words = text.split()
    return {
        "text": words,
        "conf": ["95"] * len(words),
    }


def test_validation_run_endpoint_orchestrates_full_pipeline(monkeypatch, auth_headers: dict[str, str]) -> None:
    monkeypatch.setattr(tesseract_ocr.pytesseract, "image_to_data", _fake_invoice_ocr_data)
    client = TestClient(app)

    response = client.post(
        "/api/validation-runs",
        files=[("files", ("invoice.png", _png_bytes(), "image/png"))],
        headers=auth_headers,
    )

    assert response.status_code == 200
    body = response.json()
    assert body["run_id"] == body["report"]["report_id"]
    assert body["pack_id"] == body["report"]["pack_id"]
    assert body["summary"]["total_rules"] == 27
    assert body["documents"][0]["document_type"] == "invoice"
    assert body["documents"][0]["fields"]["invoice_no"]["value"] == "26RT0004"
    assert body["grouped_results"]["failed"]
    assert document_pack_store.get(UUID(body["pack_id"])).status == body["status"]

    latest_response = client.get(f"/api/validation-runs/{body['pack_id']}", headers=auth_headers)

    assert latest_response.status_code == 200
    assert latest_response.json()["run_id"] == body["run_id"]

    history_response = client.get("/api/validation-runs", headers=auth_headers)

    assert history_response.status_code == 200
    history_body = history_response.json()
    assert history_body["items"][0]["run_id"] == body["run_id"]
    assert history_body["items"][0]["pack_id"] == body["pack_id"]
    assert history_body["items"][0]["file_names"] == ["invoice.png"]


def test_validation_run_latest_endpoint_returns_404_for_missing_pack(auth_headers: dict[str, str]) -> None:
    client = TestClient(app)

    response = client.get("/api/validation-runs/00000000-0000-0000-0000-000000000000", headers=auth_headers)

    assert response.status_code == 404


def test_validation_report_endpoint_uses_shared_workflow(monkeypatch, auth_headers: dict[str, str]) -> None:
    monkeypatch.setattr(tesseract_ocr.pytesseract, "image_to_data", _fake_invoice_ocr_data)
    client = TestClient(app)

    pack_response = client.post(
        "/api/document-packs",
        files=[("files", ("invoice.png", _png_bytes(), "image/png"))],
        headers=auth_headers,
    )

    assert pack_response.status_code == 200
    pack_id = pack_response.json()["pack_id"]

    response = client.post(f"/api/validation/reports/{pack_id}", headers=auth_headers)

    assert response.status_code == 200
    body = response.json()
    assert body["pack_id"] == pack_id
    assert body["summary"]["total_rules"] == 27
    assert validation_report_store.get_latest(UUID(pack_id)) is not None
    assert document_pack_store.get(UUID(pack_id)).status in {"failed", "validated", "needs_review"}


def test_validation_run_routes_require_auth() -> None:
    client = TestClient(app)

    response = client.get("/api/validation-runs")

    assert response.status_code == 401


def test_operator_can_override_revalidate_confirm_and_restore_machine_value(
    monkeypatch,
    auth_headers: dict[str, str],
) -> None:
    monkeypatch.setattr(tesseract_ocr.pytesseract, "image_to_data", _fake_invoice_ocr_data)
    client = TestClient(app)
    run_response = client.post(
        "/api/validation-runs",
        files=[("files", ("invoice.png", _png_bytes(), "image/png"))],
        headers=auth_headers,
    )
    assert run_response.status_code == 200
    initial = run_response.json()
    pack_id = initial["pack_id"]
    document_id = initial["documents"][0]["document_id"]
    initial_report_id = initial["report"]["report_id"]

    override_response = client.put(
        f"/api/validation-runs/{pack_id}/documents/{document_id}/fields/invoice_no/override",
        json={"value": "OPERATOR-2026", "reason": "Verified against the signed invoice."},
        headers=auth_headers,
    )
    assert override_response.status_code == 200
    overridden = override_response.json()
    assert overridden["review_status"] == "changes_pending"
    assert overridden["has_pending_changes"] is True
    assert overridden["documents"][0]["fields"]["invoice_no"]["value"] == "OPERATOR-2026"
    assert overridden["documents"][0]["fields"]["invoice_no"]["machine_value"] == "26RT0004"
    assert overridden["documents"][0]["fields"]["invoice_no"]["operator_override"]["reason"].startswith("Verified")

    stored_pack = document_pack_store.get(UUID(pack_id))
    assert stored_pack is not None
    assert stored_pack.normalized_documents[0].fields.invoice_no is not None
    assert stored_pack.normalized_documents[0].fields.invoice_no.value == "26RT0004"

    revalidate_response = client.post(f"/api/validation-runs/{pack_id}/revalidate", headers=auth_headers)
    assert revalidate_response.status_code == 200
    revalidated = revalidate_response.json()
    assert revalidated["report"]["report_id"] != initial_report_id
    assert revalidated["review_status"] == "pending_review"
    assert revalidated["has_pending_changes"] is False
    assert revalidated["documents"][0]["fields"]["invoice_no"]["value"] == "OPERATOR-2026"

    blocked_confirmation = client.post(
        f"/api/validation-runs/{pack_id}/confirm",
        json={"status": "confirmed_with_exceptions", "comment": "Attempt with blocking errors."},
        headers=auth_headers,
    )
    assert blocked_confirmation.status_code == 409
    assert "Blocking validation issues" in blocked_confirmation.json()["detail"]

    now = utc_now()
    safe_report = ValidationReportRecord(
        report_id=uuid4(),
        pack_id=UUID(pack_id),
        generated_at=now,
        summary=ValidationSummaryRecord(
            total_rules=1,
            passed=1,
            failed=0,
            warnings=0,
            needs_review=0,
            skipped=0,
        ),
        results=[
            ValidationResultRecord(
                rule_code="R999",
                severity="info",
                status="passed",
                message="Operator-corrected values passed the review fixture.",
                documents=["invoice"],
                fields=["invoice.invoice_no"],
                created_at=now,
            )
        ],
    )
    validation_report_store.save(safe_report)

    confirm_response = client.post(
        f"/api/validation-runs/{pack_id}/confirm",
        json={"status": "confirmed", "comment": "Reviewed against source."},
        headers=auth_headers,
    )
    assert confirm_response.status_code == 200
    confirmed = confirm_response.json()
    assert confirmed["review_status"] == "confirmed"
    assert confirmed["review_decision"]["report_id"] == str(safe_report.report_id)
    assert confirmed["review_decision"]["confirmed_by_name"] == "Admin User"

    restored_response = client.get(f"/api/validation-runs/{pack_id}", headers=auth_headers)
    assert restored_response.status_code == 200
    assert restored_response.json()["review_status"] == "confirmed"

    delete_response = client.delete(
        f"/api/validation-runs/{pack_id}/documents/{document_id}/fields/invoice_no/override",
        headers=auth_headers,
    )
    assert delete_response.status_code == 200
    deleted = delete_response.json()
    assert deleted["review_status"] == "pending_review"
    assert deleted["review_decision"] is None
    assert deleted["documents"][0]["fields"]["invoice_no"]["value"] == "26RT0004"
