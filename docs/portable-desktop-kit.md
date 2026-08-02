# Portable Desktop Kit

Last updated: 2026-07-30

## Purpose

The portable kit is the first manually transferable Windows desktop package for
internal and client pilots. It is a folder-based delivery, not an installer.

## Build

From the repository root:

```powershell
.\scripts\build-portable-desktop-kit.ps1
```

This rebuilds the backend executable and frontend, then creates:

```text
dist\portable\DynnoCustomsDesktop\
```

For a packaging-only pass using existing build outputs:

```powershell
.\scripts\build-portable-desktop-kit.ps1 -SkipBackendBuild -SkipFrontendBuild
```

## Package Layout

```text
DynnoCustomsDesktop\
  dynno-backend.exe
  frontend\
  start.cmd
  start.ps1
  stop.cmd
  stop.ps1
  health-check.cmd
  health-check.ps1
  README-FIRST-RUN.txt
```

All paths used at runtime are resolved relative to the portable package.
Repository paths, Python, Node.js, and frontend source files are not required on
the client machine.

## Runtime Data

Runtime data remains outside the portable folder:

```text
%APPDATA%\DynnoCustoms\desktop
```

This includes SQLite, uploads, OCR working files, reports, logs, and launcher
state. Replacing or moving the portable package does not move or erase client
data.

## Pilot Limits

- Tesseract OCR is not bundled.
- The executable and scripts are not signed.
- There is no installer, uninstaller, automatic update, or desktop shortcut.
- This package is intended for controlled Windows pilot handoff.
