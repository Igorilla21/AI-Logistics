"""Local OCR retry for the bilingual, ruled 11-column sea freight manifest."""
import re
from itertools import groupby

import pytesseract
from PIL import Image, ImageOps

from dynno_customs_api.models.domain import BoundingBoxRecord, OcrPageResultRecord, OcrTextLineRecord


def _bands(indices):
    return [(v[0], v[-1]) for _, group in groupby(enumerate(indices), lambda p: p[1] - p[0])
            if (v := [i for _, i in group])]


def retry_manifest_cells(image: Image.Image, page: OcrPageResultRecord) -> None:
    headers = re.sub(r"\s+", "", page.text.upper())
    if not re.search(r"CONTAINERNUMBER.*?CONTAINERTYPE.*?SEALNUMBER.*?CARGODESCRIPTION.*?"
                     r"NO\.?OFPACKAGES.*?TYPEOFPACKAGES?.*?GROSSWEIGHT,KGS.*?TAREWEIGHT", headers):
        return
    cargo = [line for line in page.lines if line.bounding_box and
             re.search(r"\b\d+\s+(?:DRUM|BAG|BOX|PALLET)\(S\)", line.text, re.I)]
    if len(cargo) != 1:
        return
    box = cargo[0].bounding_box
    gray = image.convert("L")
    w, h = gray.size
    center = round(box.y + box.height / 2)
    radius = max(6, round(box.height))
    rules = _bands(y for y in range(max(0, center-radius), min(h, center+radius+1))
                   if sum(gray.crop((0, y, w, y+1)).histogram()[:150]) > w * .65)
    above = [end for _, end in rules if end < center]
    below = [start for start, _ in rules if start > center]
    if not above or not below:
        return
    top, bottom = above[-1]+2, below[0]-1
    if bottom - top < 6:
        return
    pixels = gray.load()
    edges = _bands(x for x in range(w) if sum(pixels[x, y] < 145 for y in range(top, bottom))
                   >= .92 * (bottom-top))
    if len(edges) != 12:
        return
    for column, label, pattern in [(1, "Container number", r"[A-Z]{4}\s*\d{7}"),
                                   (8, "Gross weight, KGS", r"\d+(?:[.]\d+)?")]:
        left, right = edges[column][1]+2, edges[column+1][0]-2
        if right <= left:
            continue
        crop = gray.crop((left, top, right, bottom))
        enlarged = ImageOps.expand(crop.resize((crop.width*3, crop.height*3)), border=8, fill=255)
        value = pytesseract.image_to_string(enlarged, lang="eng", config="--psm 7").strip()
        if not re.fullmatch(pattern, value):
            continue
        text = f"{label}: {''.join(value.split())}"
        page.lines.append(OcrTextLineRecord(page_no=page.page_no, text=text,
                          bounding_box=BoundingBoxRecord(x=left, y=top, width=right-left, height=bottom-top)))
        page.text += "\n" + text
