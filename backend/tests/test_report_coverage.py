from datetime import UTC, datetime
from uuid import uuid4
import json
from pathlib import Path

from dynno_customs_api.models.domain import DocumentFileRecord, OcrDocumentResultRecord
from dynno_customs_api.services.report_coverage import report_coverage
from dynno_customs_api.services.rule_engine_runner import run_rule_engine
from test_rule_engine_runner import _document, _pack, _string, _result_by_code
from dynno_customs_api.models.domain import NormalizedDocumentFieldsRecord


def test_missing_required_value_is_not_reported_as_comparison_failure():
    pack = _pack([_document("packing_list")])
    report = run_rule_engine(pack)
    result = _result_by_code(report, "R011")
    assert result.status == "failed"
    assert result.reason_kind == "missing_data"
    coverage = report_coverage(pack, report)
    assert coverage.missing_data > 0
    assert not coverage.fully_checked
    assert sum((coverage.passed, coverage.rule_failures, coverage.missing_data, coverage.needs_review, coverage.skipped)) == 27


def test_uncertain_values_are_separate_from_mismatches_and_skips():
    pack = _pack([
        _document("invoice", NormalizedDocumentFieldsRecord(invoice_no=_string("INV-1", 0.1))),
        _document("packing_list", NormalizedDocumentFieldsRecord(invoice_no=_string("INV-2"))),
    ])
    report = run_rule_engine(pack)
    assert _result_by_code(report, "R007").status == "needs_review"
    assert report_coverage(pack, report).needs_review > 0


def test_optional_skips_remain_skipped_and_never_count_as_passed():
    pack = _pack([_document("invoice")])
    report = run_rule_engine(pack)
    for code in ("R002", "R003", "R005"):
        assert _result_by_code(report, code).status == "skipped"
    coverage = report_coverage(pack, report)
    assert coverage.skipped == report.summary.skipped
    assert coverage.passed == report.summary.passed
    assert not coverage.fully_checked


def test_optional_payment_stays_warning_but_is_identified_as_missing_evidence():
    pack = _pack([_document("addendum", NormalizedDocumentFieldsRecord(payment_terms=_string("prepayment 100%")))])
    report = run_rule_engine(pack)
    payment = _result_by_code(report, "R018")
    assert payment.status == "failed" and payment.severity == "warning"
    assert payment.reason_kind == "missing_data"
    schema = json.loads((Path(__file__).resolve().parents[2] / "schemas/validation-result.schema.json").read_text())
    assert payment.reason_kind in schema["properties"]["reason_kind"]["enum"]
    assert None in schema["properties"]["reason_kind"]["enum"]


def test_ocr_failure_remains_visible_even_if_all_rule_results_pass():
    document = _document("invoice")
    pack = _pack([document])
    pack.files = [DocumentFileRecord(document_id=document.document_id, file_name="broken.pdf", stored_path="broken.pdf", content_type="application/pdf", size_bytes=1, sha256="a" * 64, uploaded_at=datetime.now(UTC))]
    pack.ocr_results = [OcrDocumentResultRecord(document_id=document.document_id, source_file_name="broken.pdf", source_file_path="broken.pdf", provider="tesseract", languages="eng", status="failed", error_message="process failure", created_at=datetime.now(UTC))]
    report = run_rule_engine(pack)
    report.results = [r.model_copy(update={"status": "passed"}) for r in report.results]
    coverage = report_coverage(pack, report)
    assert not coverage.fully_checked
    assert coverage.processing_issues[0].kind == "technical_error"
    assert coverage.processing_issues[0].file_name == "broken.pdf"
    pack.ocr_results[0].status = "completed"
    assert report_coverage(pack, report).processing_issues[0].kind == "unreadable"
    pack.ocr_results[0].raw_text = "Invoice"
    assert report_coverage(pack, report).fully_checked
    document.document_type = "unknown"
    assert report_coverage(pack, report).processing_issues[0].kind == "unclassified"
