from fastapi.testclient import TestClient

from dynno_customs_api.main import create_app
from dynno_customs_api.config import settings


def test_static_frontend_mount_serves_index_without_breaking_api(monkeypatch, tmp_path) -> None:
    static_dir = tmp_path / "frontend-dist"
    assets_dir = static_dir / "assets"
    assets_dir.mkdir(parents=True)
    (static_dir / "index.html").write_text("<html><body>Dynno Desktop</body></html>", encoding="utf-8")
    (assets_dir / "app.js").write_text("console.log('dynno');", encoding="utf-8")

    monkeypatch.setattr(settings, "frontend_static_dir", static_dir)

    client = TestClient(create_app())

    index_response = client.get("/")
    asset_response = client.get("/assets/app.js")
    api_response = client.get("/api/health")

    assert index_response.status_code == 200
    assert "Dynno Desktop" in index_response.text
    assert asset_response.status_code == 200
    assert "dynno" in asset_response.text
    assert api_response.status_code == 200
    assert api_response.json()["status"] == "ok"
