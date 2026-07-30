# Desktop Offline Architecture

Last updated: 2026-07-30

## Decision

The first real client pilot should target an **offline desktop/workstation application**.

The product promise is:

- documents stay on the user's machine;
- OCR runs locally;
- normalization and validation run locally;
- reports are generated locally;
- the core workflow works without internet access.

The existing React/FastAPI application should remain the foundation. The desktop product should wrap the current UI and backend rather than rewrite the workflow from scratch.

## Recommended Shape

```text
Dynno Customs Desktop
  - Desktop shell: Tauri preferred, Electron acceptable fallback
  - UI: existing React production build
  - Local API: FastAPI sidecar process
  - Local database: SQLite for first desktop pilot
  - OCR: bundled/local Tesseract first, replaceable offline OCR adapter later
  - Storage: explicit local app data directory
  - Reports: local export files
```

## Why Desktop First

Desktop is justified for this product because:

- customs and commercial documents are sensitive;
- clients may reject any workflow that suggests external upload;
- offline operation is a clear trust signal;
- first pilot usage is likely one workstation or a small operator group;
- validation-only workflow does not require central multi-tenant infrastructure yet.

## What Stays From The Web Stack

Keep:

- React/Vite frontend;
- FastAPI route structure;
- document pack model;
- OCR service abstraction;
- normalization pipeline;
- deterministic validation engine;
- report UI and report data structures;
- regression packs and validation fixtures.

Change:

- runtime packaging;
- process startup/shutdown;
- database default for desktop;
- local file locations;
- retention/delete controls;
- offline/no-network operating mode.

## Local Data Layout

The desktop app should use one explicit application data root, for example:

```text
%APPDATA%\DynnoCustoms\
  data\
    dynno.sqlite
  uploads\
  ocr-temp\
  ocr-output\
  reports\
  logs\
```

The exact path should be shown in the app's security/about screen and included in pilot handoff notes.

## Runtime Model

Startup:

1. User launches desktop app.
2. Desktop shell starts the local FastAPI sidecar.
3. Backend binds to `127.0.0.1` only.
4. Frontend loads inside the desktop WebView.
5. App runs migrations against the local SQLite database.
6. UI checks `/api/health` before enabling upload.

Shutdown:

1. Desktop shell closes the UI.
2. Shell stops the FastAPI sidecar.
3. In-flight OCR/validation should either finish cleanly or mark the run as interrupted.

## Current Launcher Bridge

The current repository includes a development desktop launcher:

- `scripts/build-desktop-frontend.ps1`
- `scripts/start-desktop.ps1`
- `scripts/stop-desktop.ps1`
- `scripts/start-desktop-dev.ps1`
- `scripts/stop-desktop-dev.ps1`
- `scripts/DynnoDesktopLauncher.cmd`
- `scripts/DynnoDesktopStop.cmd`

The default launcher serves the built React frontend from the local FastAPI process on `127.0.0.1:8100`, stores runtime data under `%APPDATA%\DynnoCustoms\desktop`, and keeps Docker/Vite out of the local desktop runtime. The `desktop-dev` scripts remain available for UI development.

See `docs/desktop-launcher.md` for usage and limits.

## Offline Security Requirements

The desktop pilot must:

- bind the local API to `127.0.0.1`, not `0.0.0.0`;
- avoid external OCR by default;
- avoid telemetry by default;
- avoid automatic network update checks during validation;
- store raw uploads and OCR outputs locally;
- provide a manual data deletion path;
- prevent accidental logging of full OCR text or raw document contents;
- document where local data is stored.

## Installer Requirements

Pilot installer should include:

- desktop shell executable;
- React build assets;
- Python/FastAPI sidecar or bundled executable;
- local OCR dependency or installer check for OCR dependency;
- migration scripts/schema files;
- default local config;
- uninstall behavior that does not silently delete client documents unless the user explicitly chooses data removal.

## Architecture Spike Tasks

### 1. Desktop shell spike

- Create a minimal desktop shell.
- Load existing React build.
- Start/stop local FastAPI sidecar.
- Verify API is reachable only on localhost.

### 2. SQLite desktop runtime

- Add explicit desktop database URL mode.
- Run migrations locally.
- Confirm current document pack and validation history work on SQLite.

### 3. Local storage mode

- Move uploads, OCR temp, OCR output, reports, and logs under the desktop app data root.
- Add cleanup/delete procedure for one shipment.

### 4. OCR packaging

- Validate bundled or local Tesseract on a clean Windows machine.
- Record OCR language/data requirements.
- Keep OCR provider replaceable for a stronger offline engine later.

### 5. No-network verification

- Run the full workflow with network disabled.
- Confirm no external calls are needed for upload, OCR, normalization, validation, or report generation.

### 6. Installer handoff

- Produce a Windows installer or packaged directory build.
- Add a one-page pilot handoff note.
- Include support/reset instructions.

## Risks

| Risk | Impact | Mitigation |
|---|---|---|
| Packaging Python sidecar is slower than expected | Installer slips | Start with packaged directory build, then installer |
| Tesseract quality is not enough | OCR false negatives | Keep Hugestone/Denkim/Aierfuke/Paini as OCR regression packs; evaluate stronger offline OCR |
| Local files are hard to manage | Client data retention risk | Add explicit app data root and delete case workflow |
| SQLite limits multi-user use | Not suitable for team workflows | Accept for first workstation pilot; use on-prem web/PostgreSQL for team mode |
| Desktop updates lag behind rules | Harder to patch | Version validation rules and plan signed installer updates |

## Recommendation

Use this as the August delivery line:

1. Keep Docker web stack for internal validation and emergency local workstation fallback.
2. Build desktop shell around the current React/FastAPI workflow.
3. Ship offline validation-only pilot before expanding to cloud, multi-user, or external OCR modes.
