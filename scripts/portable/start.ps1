param(
    [int]$Port = 8100,
    [string]$DataRoot = "",
    [switch]$NoOpen,
    [int]$TimeoutSeconds = 45
)

$ErrorActionPreference = "Stop"

$KitRoot = $PSScriptRoot
$BackendExe = Join-Path $KitRoot "dynno-backend.exe"
$FrontendDist = Join-Path $KitRoot "frontend"

if (-not (Test-Path $BackendExe)) {
    throw "Portable backend executable is missing: $BackendExe"
}
if (-not (Test-Path (Join-Path $FrontendDist "index.html"))) {
    throw "Portable frontend build is missing: $FrontendDist"
}
if (-not $DataRoot) {
    $DataRoot = Join-Path $env:APPDATA "DynnoCustoms\desktop"
}

function ConvertTo-SqlitePath {
    param([string]$Path)
    return ($Path -replace "\\", "/")
}

function Get-ListeningProcessId {
    param([int]$Port)

    $Connection = Get-NetTCPConnection -LocalAddress "127.0.0.1" -LocalPort $Port -State Listen -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if ($Connection) {
        return [int]$Connection.OwningProcess
    }
    return $null
}

function Wait-ForHttp {
    param([string]$Url, [int]$TimeoutSeconds)

    $Deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    while ((Get-Date) -lt $Deadline) {
        try {
            Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec 3 | Out-Null
            return
        } catch {
            Start-Sleep -Milliseconds 750
        }
    }
    throw "Timed out waiting for $Url"
}

$DataRoot = [System.IO.Path]::GetFullPath($DataRoot)
$LauncherDir = Join-Path $DataRoot "launcher"
$LogDir = Join-Path $DataRoot "logs"
$DatabasePath = Join-Path $DataRoot "data\dynno.sqlite"
$UploadsDir = Join-Path $DataRoot "uploads"
$TempDir = Join-Path $DataRoot "temp"
$OcrTempDir = Join-Path $DataRoot "ocr-temp"
$OcrOutputDir = Join-Path $DataRoot "ocr-output"
$ReportsDir = Join-Path $DataRoot "reports"
$StatePath = Join-Path $LauncherDir "desktop-state.json"

foreach ($Path in @($LauncherDir, $LogDir, (Split-Path $DatabasePath), $UploadsDir, $TempDir, $OcrTempDir, $OcrOutputDir, $ReportsDir)) {
    New-Item -ItemType Directory -Path $Path -Force | Out-Null
}

if (Get-ListeningProcessId -Port $Port) {
    throw "Desktop port $Port is already in use."
}

$AppUrl = "http://127.0.0.1:$Port"
$env:DYNNO_APP_ENV = "desktop"
$env:DYNNO_API_PREFIX = "/api"
$env:DYNNO_FRONTEND_STATIC_DIR = $FrontendDist
$env:DYNNO_DATABASE_URL = "sqlite+pysqlite:///$(ConvertTo-SqlitePath $DatabasePath)"
$env:DYNNO_DATABASE_ECHO = "false"
$env:DYNNO_ALLOWED_ORIGINS = "[`"$AppUrl`",`"http://localhost:$Port`"]"
$env:DYNNO_AUTH_OPEN_REGISTRATION = "false"
$env:DYNNO_AUTH_TOKEN_TTL_HOURS = "168"
$env:DYNNO_TEMP_DIR = $TempDir
$env:DYNNO_UPLOADS_DIR = $UploadsDir
$env:DYNNO_OCR_TEMP_DIR = $OcrTempDir
$env:DYNNO_OCR_OUTPUT_DIR = $OcrOutputDir
$env:DYNNO_OCR_PROVIDER = "tesseract"
$env:DYNNO_OCR_LANGS = "eng+rus"

$BackendOut = Join-Path $LogDir "backend.out.log"
$BackendErr = Join-Path $LogDir "backend.err.log"
$BackendArgs = @("--host", "127.0.0.1", "--port", [string]$Port, "--frontend-static-dir", $FrontendDist)
$BackendProcess = Start-Process `
    -FilePath $BackendExe `
    -ArgumentList $BackendArgs `
    -WorkingDirectory $KitRoot `
    -RedirectStandardOutput $BackendOut `
    -RedirectStandardError $BackendErr `
    -WindowStyle Hidden `
    -PassThru

try {
    Wait-ForHttp "$AppUrl/api/health" $TimeoutSeconds
    Wait-ForHttp $AppUrl $TimeoutSeconds
} catch {
    $ProcessIds = @((Get-ListeningProcessId -Port $Port), $BackendProcess.Id) | Where-Object { $_ } | Select-Object -Unique
    foreach ($ProcessId in $ProcessIds) {
        Stop-Process -Id $ProcessId -Force -ErrorAction SilentlyContinue
    }
    throw
}

$BackendServerPid = Get-ListeningProcessId -Port $Port
if (-not $BackendServerPid) {
    $BackendServerPid = $BackendProcess.Id
}

[ordered]@{
    started_at = (Get-Date).ToString("o")
    kit_root = $KitRoot
    data_root = $DataRoot
    port = $Port
    app_url = $AppUrl
    backend_pid = $BackendServerPid
    backend_launcher_pid = $BackendProcess.Id
    backend_exe = $BackendExe
    frontend_static_dir = $FrontendDist
    logs = @{ backend_out = $BackendOut; backend_err = $BackendErr }
} | ConvertTo-Json -Depth 4 | Set-Content -Path $StatePath -Encoding UTF8

Write-Host "Dynno Customs is running at $AppUrl"
Write-Host "Runtime data: $DataRoot"
if (-not $NoOpen) {
    Start-Process $AppUrl
}
