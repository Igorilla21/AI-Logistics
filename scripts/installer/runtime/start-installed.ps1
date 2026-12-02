param(
    [int]$Port = 8100,
    [string]$DataRoot = "",
    [switch]$NoOpen,
    [switch]$NoDialog,
    [int]$TimeoutSeconds = 60
)

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Windows.Forms
$AppRoot = Split-Path $PSScriptRoot -Parent
$BackendExe = Join-Path $AppRoot "backend\dynno-backend.exe"
$FrontendDist = Join-Path $AppRoot "frontend"
$TesseractExe = Join-Path $AppRoot "tesseract\tesseract.exe"
$TessdataDir = Join-Path $AppRoot "tesseract\tessdata"
$Version = (Get-Content -LiteralPath (Join-Path $AppRoot "version.txt") -Raw).Trim()
if (-not $DataRoot) { $DataRoot = Join-Path $env:APPDATA "DynnoCustoms\desktop" }
$DataRoot = [System.IO.Path]::GetFullPath($DataRoot)
$BackupRoot = [System.IO.Path]::GetFullPath((Join-Path $env:APPDATA "DynnoCustoms\backups"))
$LauncherDir = Join-Path $DataRoot "launcher"
$LogDir = Join-Path $DataRoot "logs"
$StatePath = Join-Path $LauncherDir "desktop-state.json"
$SuccessMarker = Join-Path $LauncherDir "last-successful-version.txt"
$AppUrl = "http://127.0.0.1:$Port"

function Wait-ForHttp([string]$Url, [int]$Seconds) {
    $Deadline = (Get-Date).AddSeconds($Seconds)
    while ((Get-Date) -lt $Deadline) {
        try { Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec 3 | Out-Null; return }
        catch { Start-Sleep -Milliseconds 750 }
    }
    throw "Timed out waiting for $Url"
}

function Get-ListenerPid([int]$ListenPort) {
    $Connection = Get-NetTCPConnection -LocalAddress "127.0.0.1" -LocalPort $ListenPort -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($Connection) { return [int]$Connection.OwningProcess }
    return $null
}

try {
    foreach ($RequiredPath in @($BackendExe, (Join-Path $FrontendDist "index.html"), $TesseractExe, (Join-Path $TessdataDir "eng.traineddata"), (Join-Path $TessdataDir "rus.traineddata"))) {
        if (-not (Test-Path -LiteralPath $RequiredPath)) { throw "Installed component is missing: $RequiredPath" }
    }
    . (Join-Path $PSScriptRoot 'paths.ps1')
    $TesseractCommandPath = Get-OcrCompatiblePath $TesseractExe
    $TessdataRuntimePath = Get-OcrCompatiblePath $TessdataDir
    foreach ($Path in @($LauncherDir, $LogDir, $BackupRoot, (Join-Path $DataRoot "data"), (Join-Path $DataRoot "uploads"), (Join-Path $DataRoot "temp"), (Join-Path $DataRoot "ocr-temp"), (Join-Path $DataRoot "ocr-output"), (Join-Path $DataRoot "reports"))) {
        New-Item -ItemType Directory -Path $Path -Force | Out-Null
    }

    $ExistingPid = Get-ListenerPid $Port
    if ($ExistingPid) {
        $RecordedState = if (Test-Path -LiteralPath $StatePath) { Get-Content -LiteralPath $StatePath -Raw | ConvertFrom-Json } else { $null }
        $ExistingProcess = Get-Process -Id $ExistingPid -ErrorAction SilentlyContinue
        $IsInstalledBackend = $ExistingProcess -and $ExistingProcess.Path -and ([System.IO.Path]::GetFullPath($ExistingProcess.Path) -eq [System.IO.Path]::GetFullPath($BackendExe))
        if ($RecordedState -and [int]$RecordedState.port -eq $Port -and ($IsInstalledBackend -or ([int]$RecordedState.backend_pid -eq $ExistingPid) -or ([int]$RecordedState.backend_launcher_pid -eq $ExistingPid))) {
            Wait-ForHttp "$AppUrl/api/health" 5
            if (-not $NoOpen) { Start-Process $AppUrl }
            exit 0
        }
        throw "Port $Port is already used by another process (PID $ExistingPid). Run Dynno Customs diagnostics for details."
    }

    $DatabasePath = Join-Path $DataRoot "data\dynno.sqlite"
    $PreviousSuccessfulVersion = if (Test-Path -LiteralPath $SuccessMarker) { (Get-Content -LiteralPath $SuccessMarker -Raw).Trim() } else { "" }
    if ((Test-Path -LiteralPath $DatabasePath) -and $PreviousSuccessfulVersion -ne $Version) {
        & (Join-Path $PSScriptRoot "backup-data.ps1") -DataRoot $DataRoot -BackupRoot $BackupRoot -Reason "before-migration-$Version" | Out-Null
    }

    $env:DYNNO_APP_ENV = "desktop"
    $env:DYNNO_APP_VERSION = $Version
    $env:DYNNO_API_PREFIX = "/api"
    $env:DYNNO_FRONTEND_STATIC_DIR = $FrontendDist
    $env:DYNNO_DATABASE_URL = "sqlite+pysqlite:///$(($DatabasePath -replace '\\', '/'))"
    $env:DYNNO_DATABASE_ECHO = "false"
    $env:DYNNO_ALLOWED_ORIGINS = "[`"$AppUrl`",`"http://localhost:$Port`"]"
    $env:DYNNO_AUTH_OPEN_REGISTRATION = "true"
    $env:DYNNO_AUTH_TOKEN_TTL_HOURS = "168"
    $env:DYNNO_TEMP_DIR = Join-Path $DataRoot "temp"
    $env:DYNNO_UPLOADS_DIR = Join-Path $DataRoot "uploads"
    $env:DYNNO_OCR_TEMP_DIR = Join-Path $DataRoot "ocr-temp"
    $env:DYNNO_OCR_OUTPUT_DIR = Join-Path $DataRoot "ocr-output"
    $env:DYNNO_OCR_PROVIDER = "tesseract"
    $env:DYNNO_OCR_LANGS = "eng+rus"
    $env:DYNNO_TESSERACT_CMD = $TesseractCommandPath
    $env:TESSDATA_PREFIX = $TessdataRuntimePath
    $env:DYNNO_AI_MODE = "disabled"

    $BackendOut = Join-Path $LogDir "backend.out.log"
    $BackendErr = Join-Path $LogDir "backend.err.log"
    $BackendProcess = Start-Process -FilePath $BackendExe -ArgumentList @("--host", "127.0.0.1", "--port", [string]$Port) -WorkingDirectory $AppRoot -RedirectStandardOutput $BackendOut -RedirectStandardError $BackendErr -WindowStyle Hidden -PassThru
    try {
        Wait-ForHttp "$AppUrl/api/health" $TimeoutSeconds
        Wait-ForHttp $AppUrl $TimeoutSeconds
    } catch {
        Stop-Process -Id $BackendProcess.Id -Force -ErrorAction SilentlyContinue
        throw
    }
    $ServerPid = Get-ListenerPid $Port
    if (-not $ServerPid) { $ServerPid = $BackendProcess.Id }
    [ordered]@{
        started_at = (Get-Date).ToUniversalTime().ToString("o")
        version = $Version
        app_root = $AppRoot
        data_root = $DataRoot
        backup_root = $BackupRoot
        port = $Port
        app_url = $AppUrl
        backend_pid = $ServerPid
        backend_launcher_pid = $BackendProcess.Id
        logs = @{ backend_out = $BackendOut; backend_err = $BackendErr }
    } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $StatePath -Encoding UTF8
    Set-Content -LiteralPath $SuccessMarker -Value $Version -Encoding UTF8
    if (-not $NoOpen) { Start-Process $AppUrl }
} catch {
    $Message = "Dynno Customs could not start.`r`n`r`n$($_.Exception.Message)`r`n`r`nData and logs: $DataRoot"
    if (-not $NoDialog) { [System.Windows.Forms.MessageBox]::Show($Message, "Dynno Customs", "OK", "Error") | Out-Null }
    Write-Error $Message
    exit 1
}
