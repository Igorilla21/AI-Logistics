param(
    [int]$BackendPort = 8100,
    [int]$FrontendPort = 5174,
    [string]$DataRoot = "",
    [string]$NodeExe = "",
    [switch]$NoOpen,
    [int]$TimeoutSeconds = 45
)

$ErrorActionPreference = "Stop"

$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
$BackendPython = Join-Path $RepoRoot "backend\.venv\Scripts\python.exe"
$ViteCli = Join-Path $RepoRoot "frontend\node_modules\vite\bin\vite.js"

if (-not (Test-Path $BackendPython)) {
    throw "Backend virtualenv is missing. Expected: $BackendPython"
}

if (-not (Test-Path $ViteCli)) {
    throw "Frontend dependencies are missing. Run npm install in frontend first. Expected: $ViteCli"
}

function Resolve-NodeExe {
    param([string]$ExplicitNodeExe)

    if ($ExplicitNodeExe) {
        if (-not (Test-Path $ExplicitNodeExe)) {
            throw "Node executable was provided but does not exist: $ExplicitNodeExe"
        }
        return (Resolve-Path $ExplicitNodeExe).Path
    }

    if ($env:DYNNO_NODE_EXE) {
        if (-not (Test-Path $env:DYNNO_NODE_EXE)) {
            throw "DYNNO_NODE_EXE points to a missing file: $env:DYNNO_NODE_EXE"
        }
        return (Resolve-Path $env:DYNNO_NODE_EXE).Path
    }

    $NodeCommand = Get-Command node -ErrorAction SilentlyContinue
    if ($NodeCommand) {
        return $NodeCommand.Source
    }

    throw "Node.js was not found. Install Node.js or set DYNNO_NODE_EXE to node.exe."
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

if (-not $DataRoot) {
    $DataRoot = Join-Path $env:APPDATA "DynnoCustoms\desktop-dev"
}

$NodeExe = Resolve-NodeExe $NodeExe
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

if (Test-PortOpen "127.0.0.1" $BackendPort) {
    throw "Backend port $BackendPort is already in use."
}

if (Test-PortOpen "127.0.0.1" $FrontendPort) {
    throw "Frontend port $FrontendPort is already in use."
}

$BackendUrl = "http://127.0.0.1:$BackendPort"
$FrontendUrl = "http://127.0.0.1:$FrontendPort"
$AllowedOrigins = "[`"$FrontendUrl`",`"http://localhost:$FrontendPort`"]"

$env:DYNNO_APP_ENV = "desktop"
$env:DYNNO_API_PREFIX = "/api"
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
$env:VITE_DYNNO_API_BASE = "$BackendUrl/api"

$BackendOut = Join-Path $LogDir "backend.out.log"
$BackendErr = Join-Path $LogDir "backend.err.log"
$FrontendOut = Join-Path $LogDir "frontend.out.log"
$FrontendErr = Join-Path $LogDir "frontend.err.log"

$BackendArgs = @(
    "-m",
    "uvicorn",
    "dynno_customs_api.main:app",
    "--app-dir",
    (Join-Path $RepoRoot "backend\src"),
    "--host",
    "127.0.0.1",
    "--port",
    [string]$BackendPort
)

$FrontendArgs = @(
    $ViteCli,
    "--host",
    "127.0.0.1",
    "--port",
    [string]$FrontendPort,
    "--strictPort"
)

$BackendProcess = Start-Process `
    -FilePath $BackendPython `
    -ArgumentList $BackendArgs `
    -WorkingDirectory $RepoRoot `
    -RedirectStandardOutput $BackendOut `
    -RedirectStandardError $BackendErr `
    -WindowStyle Hidden `
    -PassThru

try {
    Wait-ForHttp "$BackendUrl/api/health" $TimeoutSeconds

    $FrontendProcess = Start-Process `
        -FilePath $NodeExe `
        -ArgumentList $FrontendArgs `
        -WorkingDirectory (Join-Path $RepoRoot "frontend") `
        -RedirectStandardOutput $FrontendOut `
        -RedirectStandardError $FrontendErr `
        -WindowStyle Hidden `
        -PassThru

    Wait-ForHttp $FrontendUrl $TimeoutSeconds
} catch {
    if ($BackendProcess -and -not $BackendProcess.HasExited) {
        Stop-Process -Id $BackendProcess.Id -Force
    }
    if ($FrontendProcess -and -not $FrontendProcess.HasExited) {
        Stop-Process -Id $FrontendProcess.Id -Force
    }
    throw
}

$State = [ordered]@{
    started_at = (Get-Date).ToString("o")
    repo_root = [string]$RepoRoot
    data_root = $DataRoot
    backend_port = $BackendPort
    frontend_port = $FrontendPort
    backend_url = $BackendUrl
    frontend_url = $FrontendUrl
    backend_pid = $BackendProcess.Id
    frontend_pid = $FrontendProcess.Id
    logs = @{
        backend_out = $BackendOut
        backend_err = $BackendErr
        frontend_out = $FrontendOut
        frontend_err = $FrontendErr
    }
}

$State | ConvertTo-Json -Depth 4 | Set-Content -Path $StatePath -Encoding UTF8

Write-Host "Dynno Customs desktop launcher is running."
Write-Host "Frontend: $FrontendUrl"
Write-Host "Backend:  $BackendUrl/api"
Write-Host "Data:     $DataRoot"
Write-Host "State:    $StatePath"

if (-not $NoOpen) {
    Start-Process $FrontendUrl
}
