# Backend Executable

Last updated: 2026-07-30

## Purpose

The backend executable is the first packaged sidecar candidate for the offline desktop product.

It packages the FastAPI backend, OCR/extraction/validation code, Alembic migrations, and JSON schemas into a Windows executable so the desktop launcher no longer depends on a visible Python virtual environment.

## Build

From the repository root:

```powershell
.\scripts\build-backend-exe.ps1 -Clean
```

Default output:

```text
dist\desktop\dynno-backend.exe
```

The build uses PyInstaller and includes:

- `backend\alembic.ini`;
- `backend\alembic\`;
- `schemas\`;
- backend Python package imports;
- Uvicorn runtime imports.

## Run With Desktop Launcher

Build the frontend first:

```powershell
.\scripts\build-desktop-frontend.ps1
```

Then start the desktop app:

```powershell
.\scripts\start-desktop.ps1
```

When `dist\desktop\dynno-backend.exe` exists, the launcher uses it automatically. Otherwise it falls back to `backend\.venv\Scripts\python.exe`.

## Direct Run

```powershell
.\dist\desktop\dynno-backend.exe --host 127.0.0.1 --port 8100 --frontend-static-dir .\frontend\dist
```

The launcher is still preferred because it sets the local data directories and SQLite database path under `%APPDATA%\DynnoCustoms\desktop`.

## Known Limits

- Tesseract is not bundled yet; it must be installed locally or available on `PATH`.
- The executable is not signed.
- This is not a final installer.
- The frontend build remains an external directory for now.

## Next Packaging Step

After this executable is verified, the next step is a packaged directory or installer that contains:

- `dynno-backend.exe`;
- `frontend\dist`;
- launcher scripts or a Tauri shell;
- OCR dependency notes or bundled OCR files.
