"""Run real local OCR in an isolated workspace; never touches the user's database."""
from __future__ import annotations

import argparse
from contextlib import ExitStack
import json
import os
from pathlib import Path
import secrets
import sys
import tempfile
import time


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pack", type=Path)
    args = parser.parse_args()
    pack = args.pack.resolve()
    files = sorted(p for p in pack.iterdir() if p.suffix.lower() in {".pdf", ".png", ".jpg", ".jpeg"})
    if not files:
        parser.error("No supported documents found")
    root = Path(__file__).resolve().parents[1]
    (root / ".tmp").mkdir(exist_ok=True)
    work = Path(tempfile.mkdtemp(prefix="real-pack-", dir=root / ".tmp"))
    os.environ["DYNNO_DATABASE_URL"] = f"sqlite+pysqlite:///{(work / 'check.sqlite').as_posix()}"
    for name, folder in [("TEMP_DIR", "temp"), ("UPLOADS_DIR", "uploads"), ("OCR_TEMP_DIR", "ocr-temp"), ("OCR_OUTPUT_DIR", "ocr-output")]:
        os.environ[f"DYNNO_{name}"] = str(work / folder)
    os.environ["DYNNO_AUTH_OPEN_REGISTRATION"] = "false"
    os.environ["DYNNO_OCR_PROVIDER"] = "tesseract"
    os.environ["DYNNO_AI_MODE"] = "disabled"
    sys.path.insert(0, str(root / "backend" / "src"))
    from fastapi.testclient import TestClient
    from dynno_customs_api.main import create_app

    password = secrets.token_urlsafe(24)
    credentials = {"email": "smoke@example.invalid", "password": password}
    started = time.monotonic()
    with TestClient(create_app()) as client:
        registration = client.post("/api/auth/register", json={**credentials, "full_name": "Isolated smoke check"})
        registration.raise_for_status()
        headers = {"Authorization": "Bearer " + registration.json()["access_token"]}
        with ExitStack() as stack:
            upload = [("files", (p.name, stack.enter_context(p.open("rb")), "application/pdf" if p.suffix.lower() == ".pdf" else "image/jpeg" if p.suffix.lower() in {".jpg", ".jpeg"} else "image/png")) for p in files]
            response = client.post("/api/validation-runs", files=upload, headers=headers)
        response.raise_for_status()
        result = response.json()
        ocr = client.get(f"/api/document-packs/{result['pack_id']}/ocr-results", headers=headers)
        ocr.raise_for_status()
        (work / "ocr.json").write_text(json.dumps(ocr.json(), ensure_ascii=False, indent=2), encoding="utf-8")
        assert result["summary"]["total_rules"] == 27
        assert len(result["documents"]) == len(files)
        (work / "report.json").write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding="utf-8")
    with TestClient(create_app()) as client:
        login = client.post("/api/auth/login", json=credentials)
        login.raise_for_status()
        restored = client.get(f"/api/validation-runs/{result['pack_id']}", headers={"Authorization": "Bearer " + login.json()["access_token"]})
        restored.raise_for_status()
        assert restored.json()["run_id"] == result["run_id"]
        assert restored.json()["summary"] == result["summary"]
    baseline = {"pack": pack.name, "documents": len(files), "status": result["status"], "summary": result["summary"], "coverage": result["coverage"], "seconds": round(time.monotonic() - started, 1), "app_restart_restore": "passed", "accuracy": "not_established_no_ground_truth", "report": str(work / "report.json"), "ocr": str(work / "ocr.json")}
    (work / "baseline.json").write_text(json.dumps(baseline, ensure_ascii=False, indent=2), encoding="utf-8")
    print(json.dumps(baseline, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
