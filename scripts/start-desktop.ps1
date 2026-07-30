param(
    [int]$Port = 8100,
    [string]$DataRoot = "",
    [string]$BackendExe = "",
    [switch]$NoOpen,
    [int]$TimeoutSeconds = 45
)

$ErrorActionPreference = "Stop"

$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
$BackendPython = Join-Path $RepoRoot "backend\.venv\Scripts\python.exe"
$DefaultBackendExe = Join-Path $RepoRoot "dist\desktop\dynno-backend.exe"
$FrontendDist = Join-Path $RepoRoot "frontend\dist"

if (-not $BackendExe -and (Test-Path $DefaultBackendExe)) {
    $BackendExe = $DefaultBackendExe
}

if ($BackendExe) {
    if (-not (Test-Path $BackendExe)) {
        throw "Backend executable was provided but does not exist: $BackendExe"
    }
    $BackendExe = (Resolve-Path $BackendExe).Path
} elseif (-not (Test-Path $BackendPython)) {
    throw "Backend virtualenv is missing and no backend executable was found. Expected: $BackendPython or $DefaultBackendExe"
}

if (-not (Test-Path (Join-Path $FrontendDist "index.html"))) {
    throw "Desktop frontend build is missing. Run .\scripts\build-desktop-frontend.ps1 first."
}

function ConvertTo-SqlitePath {
    param([string]$Path)
    return ($Path -replace "\\", "/")
}

function Test-PortOpen {
    param(
        [string]$HostName,
        [int]$Port
    )

    $Client = [System.Net.Sockets.TcpClient]::new()
    try {
        $ConnectTask = $Client.ConnectAsync($HostName, $Port)
        if (-not $ConnectTask.Wait(250)) {
            return $false
        }
        return $Client.Connected
    } catch {
        return $false
    } finally {
        $Client.Dispose()
    }
}

function Wait-ForHttp {
    param(
        [string]$Url,
        [int]$TimeoutSeconds
    )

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

function Get-ListeningProcessId {
    param([int]$Port)

    $Connection = Get-NetTCPConnection -LocalAddress "127.0.0.1" -LocalPort $Port -State Listen -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if ($Connection) {
        return [int]$Connection.OwningProcess
    }

    return $null
}

if (-not $DataRoot) {
    $DataRoot = Join-Path $env:APPDATA "DynnoCustoms\desktop"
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

if (Test-PortOpen "127.0.0.1" $Port) {
    throw "Desktop port $Port is already in use."
}

$AppUrl = "http://127.0.0.1:$Port"
$AllowedOrigins = "[`"$AppUrl`",`"http://localhost:$Port`"]"

$env:DYNNO_APP_ENV = "desktop"
$env:DYNNO_API_PREFIX = "/api"
$env:DYNNO_FRONTEND_STATIC_DIR = $FrontendDist
$env:DYNNO_DATABASE_URL = "sqlite+pysqlite:///$(ConvertTo-SqlitePath $DatabasePath)"
$env:DYNNO_DATABASE_ECHO = "false"
$env:DYNNO_ALLOWED_ORIGINS = $AllowedOrigins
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

if ($BackendExe) {
    $BackendFilePath = $BackendExe
    $BackendArgs = @(
        "--host",
        "127.0.0.1",
        "--port",
        [string]$Port,
        "--frontend-static-dir",
        $FrontendDist
    )
} else {
    $BackendFilePath = $BackendPython
    $BackendArgs = @(
        "-m",
        "uvicorn",
        "dynno_customs_api.main:app",
        "--app-dir",
        (Join-Path $RepoRoot "backend\src"),
        "--host",
        "127.0.0.1",
        "--port",
        [string]$Port
    )
}

$BackendProcess = Start-Process `
    -FilePath $BackendFilePath `
    -ArgumentList $BackendArgs `
    -WorkingDirectory $RepoRoot `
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

$State = [ordered]@{
    started_at = (Get-Date).ToString("o")
    repo_root = [string]$RepoRoot
    data_root = $DataRoot
    port = $Port
    app_url = $AppUrl
    backend_pid = $BackendServerPid
    backend_launcher_pid = $BackendProcess.Id
    backend_exe = $BackendExe
    frontend_static_dir = $FrontendDist
    logs = @{
        backend_out = $BackendOut
        backend_err = $BackendErr
    }
}

$State | ConvertTo-Json -Depth 4 | Set-Content -Path $StatePath -Encoding UTF8

Write-Host "Dynno Customs desktop app is running."
Write-Host "App:   $AppUrl"
Write-Host "API:   $AppUrl/api"
Write-Host "Data:  $DataRoot"
Write-Host "State: $StatePath"

if (-not $NoOpen) {
    Start-Process $AppUrl
}
