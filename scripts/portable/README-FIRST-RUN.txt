Dynno Customs Desktop - first run
=================================

1. Extract the entire DynnoCustomsDesktop folder to a local writable folder.
2. Install Tesseract OCR if document OCR is required. It must be available on
   PATH, in the default Windows installation folder, or through the
   DYNNO_TESSERACT_CMD environment variable.
3. Double-click start.cmd.
4. The app opens at http://127.0.0.1:8100.
5. Double-click stop.cmd before moving or deleting the package.

Runtime data is NOT stored in this package. The database, uploaded documents,
temporary OCR files, reports, logs, and launcher state are stored under:

  %APPDATA%\DynnoCustoms\desktop

Diagnostics:

  - Run health-check.cmd while the app is running.
  - Logs are under %APPDATA%\DynnoCustoms\desktop\logs.
  - If port 8100 is already in use, run stop.cmd or start PowerShell with:
      .\start.ps1 -Port 8101

Current delivery limits:

  - Windows x64 pilot package; no installer or automatic updates.
  - Executables and scripts are not code-signed.
  - Tesseract OCR is not bundled.
  - Windows may show a SmartScreen warning for the unsigned executable.
