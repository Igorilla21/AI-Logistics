"""Coverage is not a business verdict, confidence estimate, or document accuracy score."""
from dynno_customs_api.models.api import ProcessingIssueResponse, ReportCoverageResponse
from dynno_customs_api.models.domain import DocumentPackRecord, ValidationReportRecord


def report_coverage(pack: DocumentPackRecord, report: ValidationReportRecord) -> ReportCoverageResponse:
    ocr_by_id = {item.document_id: item for item in pack.ocr_results}
    normalized_by_id = {item.document_id: item for item in pack.normalized_documents}
    issues = []
    for file in pack.files:
        ocr = ocr_by_id.get(file.document_id)
        document = normalized_by_id.get(file.document_id)
        if ocr is None or ocr.status != "completed":
            kind, message = "technical_error", "OCR не завершён: содержимое документа не проверено."
        elif not (ocr.raw_text.strip() or any(page.text.strip() for page in ocr.pages)):
            kind, message = "unreadable", "OCR не вернул текст. Требуется просмотр исходника."
        elif document is None:
            kind, message = "technical_error", "Нет результата извлечения полей."
        elif document.document_type == "unknown":
            kind, message = "unclassified", "Тип документа не определён; покрытие правилами не установлено."
        else:
            continue
        issues.append(ProcessingIssueResponse(document_id=file.document_id, file_name=file.file_name, kind=kind, message=message))
    results = report.results
    return ReportCoverageResponse(
        fully_checked=bool(results) and bool(pack.files) and not issues and all(r.status == "passed" for r in results),
        passed=sum(r.status == "passed" for r in results),
        rule_failures=sum(r.status == "failed" and r.reason_kind != "missing_data" for r in results),
        missing_data=sum(r.status == "failed" and r.reason_kind == "missing_data" for r in results),
        needs_review=sum(r.status == "needs_review" for r in results),
        skipped=sum(r.status == "skipped" for r in results),
        processing_issues=issues,
    )
