# Windows pilot installer

## Current candidate — 2026-12-02

`dist/installer/DynnoCustoms-Setup-0.1.0-pilot.20261202.1.exe` is the
unsigned local candidate for manual operator testing. The desktop uses local
SQLite, bundled OCR and a browser on loopback. AI is disabled; the optional
explanation UI does not edit fields. The coverage panel distinguishes missing
data from mismatches and skipped checks. See the [five-pack source comparison](pilot-validation-2026-12-02.md).

For a manual check, start this version and upload Paini 07 **as a new run**;
opening a saved historical report does not re-extract its documents. Expect
17 passed, four missing-data outcomes and six skipped checks. Inspect the
invoice contract ID and delivery clause independently. The detailed gross
formula must not pass using inferred drum/pallet weights.

Installer: 77,640,704 bytes; SHA-256
`380901a16cf2232810e1ac6725c0b4b85871e086d714658c5cdb2b20663d2cc1`.

Packaged smoke passed on the development PC, using the payload extracted from
this exact EXE: HTTP root, JS/CSS and schemas; first admin registration and
login; image/PDF OCR; a distinct technical error for a corrupt PDF; AI disabled.
Paini matched the source report on selected critical fields for every document
and on all 27 rule statuses and reason kinds. A separate tianrun run covered
edit, blocked premature confirmation, revalidation, confirmation with
exceptions and persisted history. Repeat launch, reinstall, verified backup
and restore passed in isolated program/data directories. No user database,
OS shortcuts or uninstall registry entries were used in this test. This is
not clean-PC certification. Generated binaries and private test outputs
remain outside Git.

## Previous candidate — 2026-11-30

`dist/installer/DynnoCustoms-Setup-0.1.0-pilot.20261130.1.exe`

SHA-256: `51ded6efed8057c4c3985d7fda899bd6cbb4f9aea0362d0f1ac451bc05acb240`.

Built from the current `codex/validation-run-workflow` working tree (including
existing uncommitted changes), not from the October executable. Both backend
and frontend were rebuilt. Frontend asset: `index-BIm_Z1j1.js`. The bundled
schema includes the optional `reason_kind` presentation field. No database
migration was needed for coverage; existing JSON payloads without the field
remain readable and acquire the specific reason on revalidation.

Fresh source tests: **126 passed**, TypeScript/Vite build passed, coverage UI
rendering and optional-payment regression checks passed. The application stays
on localhost, AI remains disabled, and no model was downloaded. The earlier
`20261130` candidate is superseded by `.1`.

The first November packaged smoke (`20261130`) verified registration, bundled
image/PDF OCR, tianrun 57 upload, a temporary invoice-number edit and restoration
to the source value, required revalidation, confirmation with exceptions, and
retained correction/review/history after a real process restart and reinstall.
Browser inspection of that candidate verified the coverage panel, 24/27 passed,
three explicit skips and confirmation with exceptions. The `.1` frontend also
fixes an optional-payment UI edge case: when R018 passes without a payment file,
absence of that optional file is not described as blocking the workflow.

Final `.1` packaged smoke **passed**, including the operator workflow above,
image and PDF OCR, `technical_error` for a deliberately broken PDF, AI `disabled`,
reinstall with a verified backup and successful backup restoration. HTTP root,
health and schemas returned success. The test stopped its server on exit.
Evidence: [smoke-result.json](../.tmp/installer-e2e-a1a69df469864f0e989c3fe0b527cade/smoke-result.json).
The installed program path contains spaces and the full working path contains
Cyrillic characters. This is a local test on the development PC, not an external
or clean-Windows certification. Final `.1` browser inspection also verified
24/27 with three skips, retained confirmation, optional payment excluded from
the missing-required count, and a distinct technical-error banner for
`broken-smoke.pdf`. The browser-check server on port 18100 was stopped afterward.
Neither smoke
creates OS shortcuts/uninstall registry entries: those integrations and a clean
external Windows machine still need acceptance. This is **not client-pilot
approval**: the fresh Denkim regression and other extraction issues in
[production-readiness.md](production-readiness.md) remain blockers for quality
acceptance. No source-document error has been established from model/rule
output alone.

The Windows pilot installer is a per-user, offline-first delivery package. It does not require Python, Node.js, Docker, PostgreSQL, or administrator rights on the target PC.

## Build

```powershell
.\scripts\build-windows-installer.ps1
```

The build compiles the frontend and backend, bundles Tesseract OCR with `eng`, `rus`, and `osd` language data, records payload hashes, and writes a single installer executable under `dist\installer`.

## Installed layout

- Program files: `%LOCALAPPDATA%\Programs\Dynno Customs`
- Runtime data and SQLite database: `%APPDATA%\DynnoCustoms\desktop`
- Verified backups: `%APPDATA%\DynnoCustoms\backups`
- Retained program rollback copies: `%LOCALAPPDATA%\DynnoCustoms\program-backups`

The app binds only to `127.0.0.1:8100`. AI is disabled and is not needed for the core workflow. The first local account can be created in the web interface.

Accounts, sessions, and document results are stored in **local SQLite**, not PostgreSQL. The desktop package does not synchronize accounts with a server or other PCs. The first registered user is the local administrator.

The installer is built from the current working tree. The build machine needs frontend dependencies, a working Python build environment, and Tesseract installed at the build script's `-TesseractRoot`. `prepare-backend-build-env.ps1` supports this workstation's existing dependencies; it is not a locked, clean-room dependency bootstrap. `-SkipBuild` repackages existing frontend/backend outputs and must only be used after rebuilding changed application code.

## Upgrade and restore

Installing a newer build stops the local backend, creates and verifies a data backup, replaces only program files, and keeps the data directory. A second backup is created before the first database migration performed by a new application version.

The Start menu contains shortcuts for diagnostics, verified backup restore, and uninstall. Restore validates every SHA-256 value from the backup manifest and creates a safety backup before replacing current data. Uninstall removes program files and shortcuts but keeps data and backups.

## Pilot limitations

- The installer is not code-signed, so Windows SmartScreen can warn on another PC.
- This is a pilot-grade per-user installer, not an enterprise MSI with managed deployment policies.
- A final clean-PC acceptance run must still be performed on a separate supported Windows 10/11 machine.
- Bundled Tesseract requires an ASCII-accessible installation path. For Cyrillic Windows profiles, the launcher uses Windows short paths; it reports an error if those names are unavailable. Volumes with short-name creation disabled are not yet supported for non-ASCII paths.
- The included third-party notices are not a completed redistribution/license audit of every bundled DLL and Python dependency.
- Backups are not encrypted. Keep them private. Diagnostic logs may contain local paths and document-related details; review them before sharing.
- Reinstall/restore testing does not establish compatibility with every historical database version. There is no automatic application/database downgrade.

## Reproducible acceptance check

Run `scripts/test-windows-installer.ps1 -ExtractedInstallerRoot <directory>` in PowerShell 7 after extracting the generated installer with IExpress `/Q /C /T:<absolute-ASCII-directory>`. This tests the payload extracted from the EXE, not a repository launcher. The harness requires port 8100 to be free and creates isolated program/data directories beneath `.tmp/installer-e2e-<id>`.

For the full operator test use `-OperatorPackPath '<absolute path to тianrun 57>'`
(the actual repository folder is `тестовые доки/tianrun 57`). The fixture must
have no blocking rule failures; the harness does not bypass confirmation guards.
It also uploads a deliberately broken PDF to verify a distinct technical error,
checks that AI stays disabled and that confirmation does not hide skipped rules.
`smoke-result.json` is written inside the isolated working directory.

The harness checks fresh installation, frontend/health/schema endpoints, registration and login, real bundled image/PDF OCR, validation, repeated launch without a new server PID, reinstall with a verified backup, retained account/run, diagnostics, and backup restoration. It stops its test backend on exit. It deliberately skips desktop/Start menu shortcuts and Windows uninstall registry registration, so those integrations still require a separate acceptance check.

The fixture is only one synthetic invoice, not a complete customs document set. Its validation status is expected to be `failed` with 27 evaluated rules; this is **not** a claim that a real complete set passes validation. Manual end-to-end work through the browser remains a separate check.

## Verification record — 2026-10-11

- Backend test suite: 107 passed.
- Packaged fresh-database startup logged real Alembic upgrades through `20260802_0003`; no `create_all`/stamp-only shortcut is used.
- Extracted installer smoke: frontend and schema endpoints returned 200, first account role was admin, image OCR recognized `COMMERCIAL INVOICE INV-001`, reinstall and backup restore preserved login and the validation run.
- PDF rendering plus page OCR in the frozen backend recognized `COMMERCIAL INVOICE INV-002` (checked the OCR page text, not just embedded PDF text).
- Bundled OCR languages: `eng`, `rus`, `osd`.
- Installer SHA-256: `e986cffb0a018d81a672484d76f889b342fb2a7cfbced1f4ef36aa9b6ef488ab`.

This is a locally checked **pilot candidate**, not a signed or clean-PC-certified release.
