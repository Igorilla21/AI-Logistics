# Desktop Launcher

Last updated: 2026-07-30

## Purpose

The desktop launcher is the first practical bridge between the current web stack and the offline desktop product.

It does not package a native installer yet. It runs the existing React/FastAPI workflow locally and stores runtime data under the user's application data directory.

There are two launcher modes:

- static desktop launcher: one FastAPI process serves both API and the built React UI;
- development launcher: FastAPI plus Vite dev server for UI iteration.

Use the static launcher by default.

## Build Frontend

Before the static launcher:

```powershell
.\scripts\build-desktop-frontend.ps1
```

The build sets `VITE_DYNNO_API_BASE=/api`, so the frontend calls the local same-origin backend.

## Start

From the repository root:

```powershell
.\scripts\start-desktop.ps1
```

For double-click usage:

```text
scripts\DynnoDesktopLauncher.cmd
```

The launcher opens:

```text
http://127.0.0.1:8100
```

The backend/API binds only to:

```text
http://127.0.0.1:8100/api
```

## Stop

```powershell
.\scripts\stop-desktop.ps1
```

For double-click usage:

```text
scripts\DynnoDesktopStop.cmd
```

## Runtime Data

Default static launcher data root:

```text
%APPDATA%\DynnoCustoms\desktop
```

Development launcher data root:

```text
%APPDATA%\DynnoCustoms\desktop-dev
```

Layout:

```text
%APPDATA%\DynnoCustoms\desktop\
  data\
    dynno.sqlite
  uploads\
  temp\
  ocr-temp\
  ocr-output\
  reports\
  logs\
  launcher\
    desktop-state.json
```

## Requirements

- `backend\.venv` must exist and include the editable backend install, or `dist\desktop\dynno-backend.exe` must exist.
- `frontend\node_modules` must exist to build the frontend.
- Node.js must be available on `PATH`, or `DYNNO_NODE_EXE` must point to `node.exe` for the build script.
- `frontend\dist\index.html` must exist before starting the static launcher.
- Tesseract must be available through `DYNNO_TESSERACT_CMD`, the default Windows install path, or `PATH`.

## Backend Executable

Build the backend sidecar executable:

```powershell
.\scripts\build-backend-exe.ps1 -Clean
```

Default output:

```text
dist\desktop\dynno-backend.exe
```

When this file exists, `start-desktop.ps1` uses it automatically instead of `backend\.venv\Scripts\python.exe`.

## Useful Options

```powershell
.\scripts\start-desktop.ps1 -Port 8100 -NoOpen
```

Use a specific backend executable:

```powershell
.\scripts\start-desktop.ps1 -BackendExe ".\dist\desktop\dynno-backend.exe"
```

Use a custom data root:

```powershell
.\scripts\start-desktop.ps1 -DataRoot "$env:LOCALAPPDATA\DynnoCustoms\desktop-test"
.\scripts\stop-desktop.ps1 -DataRoot "$env:LOCALAPPDATA\DynnoCustoms\desktop-test"
```

Use a specific Node executable:

```powershell
.\scripts\build-desktop-frontend.ps1 -NodeExe "C:\Program Files\nodejs\node.exe"
```

Development mode remains available:

```powershell
.\scripts\start-desktop-dev.ps1
.\scripts\stop-desktop-dev.ps1
```

## Security Posture

The static launcher:

- binds backend and frontend to `127.0.0.1`;
- serves the React build from the local FastAPI process;
- uses local SQLite;
- stores uploads, OCR temp files, OCR output, logs, and database files locally;
- keeps registration closed after the first bootstrap user;
- does not require Docker.

This is still a development launcher, not the final signed desktop installer.

## Next Step

The next packaging pass should wrap this launch model in a desktop shell:

- Tauri shell;
- FastAPI sidecar;
- React production build;
- bundled/local OCR dependency;
- installer or packaged directory handoff.
