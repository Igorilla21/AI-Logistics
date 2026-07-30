param(
    [switch]$OneDir,
    [switch]$Clean
)

$ErrorActionPreference = "Stop"

$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
$BackendRoot = Join-Path $RepoRoot "backend"
$PythonExe = Join-Path $BackendRoot ".venv\Scripts\python.exe"
$EntryPoint = Join-Path $BackendRoot "src\dynno_customs_api\desktop_server.py"
$DistDir = Join-Path $RepoRoot "dist\desktop"
$WorkDir = Join-Path $RepoRoot ".tmp\pyinstaller"
$SpecDir = Join-Path $RepoRoot ".tmp\pyinstaller-spec"

if (-not (Test-Path $PythonExe)) {
    throw "Backend virtualenv is missing. Expected: $PythonExe"
}

if (-not (Test-Path $EntryPoint)) {
    throw "Backend desktop entrypoint is missing. Expected: $EntryPoint"
}

if ($Clean) {
    foreach ($Path in @($WorkDir, $SpecDir, (Join-Path $DistDir "dynno-backend.exe"), (Join-Path $DistDir "dynno-backend"))) {
        if (Test-Path $Path) {
            Remove-Item -Path $Path -Recurse -Force
        }
    }
}

New-Item -ItemType Directory -Path $DistDir -Force | Out-Null
New-Item -ItemType Directory -Path $WorkDir -Force | Out-Null
New-Item -ItemType Directory -Path $SpecDir -Force | Out-Null

$Mode = if ($OneDir) { "--onedir" } else { "--onefile" }
$PyInstallerArgs = @(
    "-m",
    "PyInstaller",
    "--noconfirm",
    "--clean",
    $Mode,
    "--name",
    "dynno-backend",
    "--distpath",
    $DistDir,
    "--workpath",
    $WorkDir,
    "--specpath",
    $SpecDir,
    "--paths",
    (Join-Path $BackendRoot "src"),
    "--collect-submodules",
    "dynno_customs_api",
    "--collect-submodules",
    "uvicorn",
    "--collect-submodules",
    "pydantic_settings",
    "--add-data",
    "$(Join-Path $BackendRoot 'alembic.ini');backend",
    "--add-data",
    "$(Join-Path $BackendRoot 'alembic');backend/alembic",
    "--add-data",
    "$(Join-Path $RepoRoot 'schemas');schemas",
    $EntryPoint
)

& $PythonExe @PyInstallerArgs

$ExePath = if ($OneDir) {
    Join-Path $DistDir "dynno-backend\dynno-backend.exe"
} else {
    Join-Path $DistDir "dynno-backend.exe"
}

if (-not (Test-Path $ExePath)) {
    throw "PyInstaller finished but backend executable was not found at $ExePath"
}

Write-Host "Backend executable written to $ExePath"
