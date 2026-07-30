# Dynno Customs

Offline-first application foundation for customs document validation workflows.

## Repository Layout

- `backend` - FastAPI application
- `frontend` - React/Vite web client
- `schemas` - JSON Schema contracts for extraction and validation
- `docs` - product, validation, and architecture documents

## Architecture Direction

- Desktop/offline-first client pilot for sensitive document handling
- React interface for operators and reviewers
- FastAPI backend for upload, OCR orchestration, validation, and reporting
- Local OCR by default for the pilot workflow
- Self-hosted web stack retained as an internal/workstation deployment bridge

## Local Development

### Backend

1. Create a project-local virtual environment:
   `py -m venv backend/.venv`
2. Activate it:
   `backend\\.venv\\Scripts\\Activate.ps1`
3. Install dependencies:
   `python -m pip install -e backend[dev]`
4. Run the API:
   `uvicorn dynno_customs_api.main:app --app-dir backend/src --reload`

### Frontend

The frontend scaffold is prepared manually because `node/npm` were not usable in the current environment at scaffold time.

When Node.js is available:

1. `cd frontend`
2. `npm install`
3. `npm run dev`

## Pilot Deployment

The first reproducible pilot deployment is Docker-based:

```powershell
docker compose -f docker-compose.pilot.yml up --build -d
```

See `docs/pilot-deployment.md` for the workstation web bridge, required environment variables, and persistent volumes.
See `docs/security-dependency-pass.md` and `docs/desktop-offline-architecture.md` for the current August pilot security direction.

## Desktop Launcher

The first desktop-style local launcher runs the existing React/FastAPI workflow on `127.0.0.1` and stores runtime data under `%APPDATA%\DynnoCustoms\desktop`:

```powershell
.\scripts\build-desktop-frontend.ps1
.\scripts\build-backend-exe.ps1 -Clean
.\scripts\start-desktop.ps1
```

See `docs/desktop-launcher.md` for requirements, stop commands, ports, and data layout.
See `docs/backend-executable.md` for backend sidecar packaging.

## Current Status

- Product roadmap documented
- Validation specification documented
- Field catalog documented
- JSON Schemas defined
- Initial backend/frontend scaffold created
- Backend rule engine runner implemented for validation rules `R001`-`R027`
