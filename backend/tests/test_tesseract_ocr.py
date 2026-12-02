from datetime import UTC, datetime
from uuid import uuid4

from PIL import Image

from dynno_customs_api.config import ROOT_DIR, settings
from dynno_customs_api.models.domain import DocumentFileRecord
from dynno_customs_api.services import tesseract_ocr
from dynno_customs_api.services.tesseract_ocr import TesseractOcrProvider, resolve_document_path, run_tesseract_ocr


def _test_dir():
    path = settings.temp_dir / "tests" / "ocr"
    path.mkdir(parents=True, exist_ok=True)
    return path


def _document(stored_path: str, content_type: str = "image/png") -> DocumentFileRecord:
    return DocumentFileRecord(
        document_id=uuid4(),
        file_name="ocr-test.png",
        stored_path=stored_path,
        content_type=content_type,
        size_bytes=100,
        uploaded_at=datetime.now(UTC),
        sha256="a" * 64,
    )


def _write_text_pdf(path, text: str) -> None:
    escaped_text = text.replace("\\", "\\\\").replace("(", "\\(").replace(")", "\\)")
    stream = f"BT /F1 12 Tf 72 720 Td ({escaped_text}) Tj ET".encode("ascii")
    objects = [
        b"<< /Type /Catalog /Pages 2 0 R >>",
        b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
        b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] "
        b"/Resources << /Font << /F1 5 0 R >> >> /Contents 4 0 R >>",
        b"<< /Length " + str(len(stream)).encode("ascii") + b" >>\nstream\n" + stream + b"\nendstream",
        b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>",
    ]

    pdf = bytearray(b"%PDF-1.4\n")
    offsets = [0]
    for object_number, object_body in enumerate(objects, start=1):
        offsets.append(len(pdf))
        pdf.extend(f"{object_number} 0 obj\n".encode("ascii"))
        pdf.extend(object_body)
        pdf.extend(b"\nendobj\n")

    xref_offset = len(pdf)
    pdf.extend(f"xref\n0 {len(objects) + 1}\n".encode("ascii"))
    pdf.extend(b"0000000000 65535 f \n")
    for offset in offsets[1:]:
        pdf.extend(f"{offset:010d} 00000 n \n".encode("ascii"))
    pdf.extend(
        (
            f"trailer\n<< /Size {len(objects) + 1} /Root 1 0 R >>\n"
            f"startxref\n{xref_offset}\n%%EOF\n"
        ).encode("ascii")
    )
    path.write_bytes(pdf)


def fake_image_to_data(image, lang, output_type):
    assert lang == settings.ocr_langs
    assert output_type == tesseract_ocr.pytesseract.Output.DICT
    return {
        "text": ["", "Invoice", "INV-001"],
        "conf": ["-1", "95", "85"],
        "block_num": [0, 1, 1],
        "par_num": [0, 1, 1],
        "line_num": [0, 1, 2],
    }


def fake_rotated_image_to_data(image, lang, output_type):
    assert lang == settings.ocr_langs
    assert output_type == tesseract_ocr.pytesseract.Output.DICT
    if image.height > image.width:
        return {
            "text": ["", "MATERIAL", "CERTIFICATE", "OF", "ANALYSIS", "Lot", "No", "1752/2018"],
            "conf": ["-1", "94", "93", "92", "93", "91", "90", "90"],
            "block_num": [0, 1, 1, 1, 1, 2, 2, 2],
            "par_num": [0, 1, 1, 1, 1, 1, 1, 1],
            "line_num": [0, 1, 1, 1, 1, 2, 2, 2],
        }
    return {
        "text": ["", "ocr", "noise", "text", "without", "document", "signals", "bad"],
        "conf": ["-1", "30", "32", "31", "29", "33", "30", "28"],
        "block_num": [0, 1, 1, 1, 1, 1, 1, 1],
        "par_num": [0, 1, 1, 1, 1, 1, 1, 1],
        "line_num": [0, 1, 1, 1, 1, 1, 1, 1],
    }


def test_run_tesseract_ocr_for_image(monkeypatch) -> None:
    image_path = _test_dir() / "ocr-test.png"
    Image.new("RGB", (120, 60), "white").save(image_path)

    monkeypatch.setattr(tesseract_ocr.pytesseract, "image_to_data", fake_image_to_data)

    result = run_tesseract_ocr(_document(str(image_path.relative_to(ROOT_DIR))))

    assert result.status == "completed"
    assert result.provider == "tesseract"
    assert result.raw_text == "Invoice\nINV-001"
    assert len(result.pages) == 1
    assert result.pages[0].confidence == 0.9
    assert result.pages[0].text == "Invoice\nINV-001"
    assert result.pages[0].image_width == 120
    assert result.pages[0].image_height == 60
    assert len(result.pages[0].lines) == 2
    assert result.pages[0].lines[0].text == "Invoice"
    assert result.pages[0].lines[0].line_no == 1
    assert result.pages[0].provider_metadata["word_count"] == 2
    assert result.provider_metadata["page_count"] == 1
    assert result.provider_metadata["embedded_text_appended"] is False


def test_ocr_image_retries_rotations_when_initial_quality_is_low(monkeypatch) -> None:
    monkeypatch.setattr(tesseract_ocr.pytesseract, "image_to_data", fake_rotated_image_to_data)

    result = tesseract_ocr._ocr_image(page_no=1, image=Image.new("RGB", (160, 80), "white"))

    assert result.confidence == 0.9186
    assert result.text == "MATERIAL CERTIFICATE OF ANALYSIS\nLot No 1752/2018"
    assert result.provider_metadata["rotation_degrees"] in {90, 270}
    assert result.provider_metadata["signal_word_count"] == 3


def test_assemble_structured_text_keeps_line_breaks() -> None:
    text = tesseract_ocr._assemble_structured_text(
        {
            "text": ["COMMERCIAL", "INVOICE", "INV-001", "DATE", "APR.13,2026"],
            "block_num": [1, 1, 1, 1, 1],
            "par_num": [1, 1, 1, 1, 1],
            "line_num": [1, 1, 2, 3, 3],
        }
    )

    assert text == "COMMERCIAL INVOICE\nINV-001\nDATE APR.13,2026"


def test_run_tesseract_ocr_fails_for_unsupported_file() -> None:
    text_path = _test_dir() / "unsupported.txt"
    text_path.write_text("not an image", encoding="utf-8")

    result = run_tesseract_ocr(_document(str(text_path.relative_to(ROOT_DIR)), "text/plain"))

    assert result.status == "failed"
    assert "Unsupported OCR content type" in result.error_message


def test_resolve_document_path_uses_repo_root_for_relative_paths() -> None:
    assert resolve_document_path("uploads/sample/invoice.pdf") == ROOT_DIR / "uploads" / "sample" / "invoice.pdf"


def test_resolve_document_path_uses_configured_uploads_root_for_desktop_mode(monkeypatch, tmp_path) -> None:
    uploads_root = tmp_path / "desktop-data" / "uploads"
    invoice_path = uploads_root / "sample" / "invoice.pdf"
    invoice_path.parent.mkdir(parents=True, exist_ok=True)
    invoice_path.write_text("invoice", encoding="utf-8")

    monkeypatch.setattr(settings, "uploads_dir", uploads_root)

    assert resolve_document_path("uploads/sample/invoice.pdf") == invoice_path


def test_run_tesseract_ocr_appends_embedded_pdf_text(monkeypatch) -> None:
    pdf_path = _test_dir() / "ocr-embedded.pdf"
    _write_text_pdf(pdf_path, "GROSS WEIGHT KGS 22088")

    monkeypatch.setattr(tesseract_ocr.pytesseract, "image_to_data", fake_image_to_data)

    result = run_tesseract_ocr(_document(str(pdf_path.relative_to(ROOT_DIR)), "application/pdf"))

    assert result.status == "completed"
    assert "Invoice\nINV-001" in result.raw_text
    assert "GROSS WEIGHT KGS 22088" in result.raw_text
    assert result.provider_metadata["embedded_text_appended"] is True


def test_tesseract_provider_calls_run_function(monkeypatch) -> None:
    image_path = _test_dir() / "provider-test.png"
    Image.new("RGB", (100, 40), "white").save(image_path)

    monkeypatch.setattr(tesseract_ocr.pytesseract, "image_to_data", fake_image_to_data)

    provider = TesseractOcrProvider()
    result = provider.process_document(_document(str(image_path.relative_to(ROOT_DIR))))

    assert provider.name == "tesseract"
    assert result.status == "completed"
