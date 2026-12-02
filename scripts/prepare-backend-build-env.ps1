param(
    [string]$PythonExe = "",
    [string]$OutputDir = ""
)

$ErrorActionPreference = "Stop"

$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
$LegacySitePackages = Join-Path $RepoRoot "backend\.venv\Lib\site-packages"
if (-not $OutputDir) {
    $OutputDir = Join-Path $RepoRoot ".tmp\backend-build-env"
}
if (-not $PythonExe) {
    $PythonExe = Join-Path $env:USERPROFILE ".cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe"
}

if (-not (Test-Path $PythonExe)) {
    throw "A working Python 3.12 build runtime was not found. Provide -PythonExe explicitly."
}
if (-not (Test-Path $LegacySitePackages)) {
    throw "Existing backend site-packages are missing: $LegacySitePackages"
}

$PythonExe = (Resolve-Path $PythonExe).Path
$OutputDir = [System.IO.Path]::GetFullPath($OutputDir)
New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null

$SiteCustomizePath = Join-Path $OutputDir "sitecustomize.py"
$NormalizedLegacyPath = $LegacySitePackages -replace "\\", "\\\\"
@"
import sys

legacy_site_packages = r"$NormalizedLegacyPath"
if legacy_site_packages not in sys.path:
    sys.path.append(legacy_site_packages)
"@ | Set-Content -Path $SiteCustomizePath -Encoding UTF8

$PreviousPythonPath = $env:PYTHONPATH
$env:PYTHONPATH = $OutputDir
try {
    & $PythonExe -c "import fastapi, sqlalchemy, alembic, uvicorn, pydantic, pydantic_settings, PIL, pypdf, pypdfium2, pytesseract, PyInstaller; print('backend-build-env-ok')"
    if ($LASTEXITCODE -ne 0) {
        throw "The prepared backend build environment failed its import check."
    }
} finally {
    $env:PYTHONPATH = $PreviousPythonPath
}

[pscustomobject]@{
    PythonExe = $PythonExe
    PythonPath = $OutputDir
}
