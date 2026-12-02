from PIL import Image, ImageDraw
import pytest

from dynno_customs_api.models.domain import OcrPageResultRecord, OcrTextLineRecord
from dynno_customs_api.services import bl_grid
from dynno_customs_api.services.text_extractor import extract_fields


@pytest.mark.parametrize("edges,expected", [(12, True), (11, False)])
def test_manifest_retry_requires_recognizable_columns(monkeypatch, edges, expected):
    image = Image.new("L", (240, 80), 255)
    draw = ImageDraw.Draw(image)
    for i in range(edges):
        x = 5 + 20*i
        draw.line((x, 30, x, 55), fill=0)
    for y in [30, 55]:
        draw.line((5, y, 225, y), fill=0)
    cargo = OcrTextLineRecord(page_no=1, text="CARGO 12 DRUM(S)",
                              bounding_box=dict(x=105, y=29, width=65, height=28))
    page = OcrPageResultRecord(page_no=1, lines=[cargo], text=(
        "ContainerNumber ContainerType Seal Number Cargo Description No. of Packages "
        "Type of Packages Gross Weight, KGS Tare Weight\n" + cargo.text
    ))
    values = iter(["EXAU 1234567", "987.000"])
    monkeypatch.setattr(bl_grid.pytesseract, "image_to_string", lambda *a, **k: next(values))
    bl_grid.retry_manifest_cells(image, page)
    fields, _ = extract_fields("mbl", page.text)
    assert fields.packages_quantity.value == 12
    if expected:
        assert fields.container_no.value == "EXAU1234567"
        assert fields.gross_weight_kg.value == 987
        assert page.lines[-1].bounding_box.x > page.lines[-2].bounding_box.x
    else:
        assert fields.container_no is None and fields.gross_weight_kg is None
