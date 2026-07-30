# Pilot Deployment

This is the first reproducible deployment target for the closed validation-only pilot.

## Recommended Target

Use the web deployment path for the August pilot:

- React frontend served by Nginx;
- FastAPI backend behind the same origin at `/api`;
- PostgreSQL for persisted history;
- Docker volumes for uploads and OCR output;
- Tesseract OCR installed inside the backend image.

A desktop application is possible later, but it should wrap this same web stack after the pilot workflow is stable. A true desktop build would add packaging, local service startup, updates, backup, and document-retention concerns.

## Local Pilot Run

From the repository root:

```powershell
$env:DYNNO_POSTGRES_PASSWORD = "replace-with-a-real-password"
docker compose -f docker-compose.pilot.yml up --build -d
```

Open:

```text
http://localhost:8080
```

The first registration creates the bootstrap admin user. After the first user exists, open registration is disabled by default when `DYNNO_AUTH_OPEN_REGISTRATION=false`.

## Windows Workstation Shortcut

For a desktop-like local pilot on a Windows workstation, use Docker Desktop plus the launcher script:

```powershell
.\scripts\start-pilot.ps1
```

The script starts the web stack and opens `http://localhost:8080`. This is not a native desktop app; it is the recommended workstation deployment until the pilot workflow is stable enough to justify Electron/Tauri packaging.

To stop the local stack:

```powershell
.\scripts\stop-pilot.ps1
```

## Useful Commands

```powershell
docker compose -f docker-compose.pilot.yml ps
docker compose -f docker-compose.pilot.yml logs -f backend
docker compose -f docker-compose.pilot.yml logs -f frontend
docker compose -f docker-compose.pilot.yml down
```

To remove all pilot data, including PostgreSQL and uploaded/OCR files:

```powershell
docker compose -f docker-compose.pilot.yml down -v
```

## Production-Like Settings

For a remote pilot host, set at minimum:

```powershell
$env:DYNNO_POSTGRES_PASSWORD = "strong-password"
$env:DYNNO_ALLOWED_ORIGINS = '["https://your-pilot-domain.example"]'
$env:DYNNO_FRONTEND_PORT = "80"
```

If TLS is terminated by a reverse proxy, point the proxy to the frontend container and keep backend traffic internal through the `/api` proxy.

## Persistent Data

The compose file uses named Docker volumes:

- `dynno_postgres_data` for PostgreSQL;
- `dynno_uploads` for uploaded source documents;
- `dynno_ocr_temp` for OCR temp files;
- `dynno_ocr_output` for persisted OCR text.

Retention and backup policy still need to be defined before real client data is stored.
