# Desktop Launcher

Last updated: 2026-07-30

## Purpose

The desktop launcher is the first practical bridge between the current web stack and the offline desktop product.

It does not package a native installer yet. It starts the existing React/FastAPI workflow as local workstation processes and stores runtime data under the user's application data directory.

## Start

From the repository root:

```powershell
.\scripts\start-desktop-dev.ps1
```

For double-click usage:

```text
scripts\DynnoDesktopLauncher.cmd
```

The launcher opens:

```text
http://127.0.0.1:5174
```

The backend binds only to:

```text
http://127.0.0.1:8100/api
```

## Stop

```powershell
.\scripts\stop-desktop-dev.ps1
```

For double-click usage:

```text
scripts\DynnoDesktopStop.cmd
```

## Runtime Data

Default data root:

```text
%APPDATA%\DynnoCustoms\desktop-dev
```

Layout:

```text
%APPDATA%\DynnoCustoms\desktop-dev\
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

- `backend\.venv` must exist and include the editable backend install.
- `frontend\node_modules` must exist.
- Node.js must be available on `PATH`, or `DYNNO_NODE_EXE` must point to `node.exe`.
- Tesseract must be available through `DYNNO_TESSERACT_CMD`, the default Windows install path, or `PATH`.

## Useful Options

```powershell
.\scripts\start-desktop-dev.ps1 -BackendPort 8100 -FrontendPort 5174 -NoOpen
```

Use a custom data root:

```powershell
.\scripts\start-desktop-dev.ps1 -DataRoot "$env:LOCALAPPDATA\DynnoCustoms\desktop-test"
.\scripts\stop-desktop-dev.ps1 -DataRoot "$env:LOCALAPPDATA\DynnoCustoms\desktop-test"
```

Use a specific Node executable:

```powershell
.\scripts\start-desktop-dev.ps1 -NodeExe "C:\Program Files\nodejs\node.exe"
```

## Security Posture

The launcher:

- binds backend and frontend to `127.0.0.1`;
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
