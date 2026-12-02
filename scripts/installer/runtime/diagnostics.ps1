param([string]$DataRoot = "", [switch]$NoOpen)

$ErrorActionPreference = "Continue"
$AppRoot = Split-Path $PSScriptRoot -Parent
if (-not $DataRoot) { $DataRoot = Join-Path $env:APPDATA "DynnoCustoms\desktop" }
$DataRoot = [System.IO.Path]::GetFullPath($DataRoot)
$BackupRoot = [System.IO.Path]::GetFullPath((Join-Path $env:APPDATA "DynnoCustoms\backups"))
$DiagnosticsRoot = Join-Path $DataRoot "diagnostics"
New-Item -ItemType Directory -Path $DiagnosticsRoot -Force | Out-Null
$ReportPath = Join-Path $DiagnosticsRoot ("diagnostics-" + (Get-Date -Format "yyyyMMdd-HHmmss") + ".txt")
$Version = if (Test-Path -LiteralPath (Join-Path $AppRoot "version.txt")) { (Get-Content -LiteralPath (Join-Path $AppRoot "version.txt") -Raw).Trim() } else { "unknown" }
$StatePath = Join-Path $DataRoot "launcher\desktop-state.json"
$State = if (Test-Path -LiteralPath $StatePath) { Get-Content -LiteralPath $StatePath -Raw | ConvertFrom-Json } else { $null }
$Port = if ($State -and $State.port) { [int]$State.port } else { 8100 }
$Listener = Get-NetTCPConnection -LocalAddress "127.0.0.1" -LocalPort $Port -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
$Health = try { (Invoke-WebRequest -Uri "http://127.0.0.1:$Port/api/health" -UseBasicParsing -TimeoutSec 3).Content } catch { "unavailable: $($_.Exception.Message)" }
$TesseractExe = Join-Path $AppRoot "tesseract\tesseract.exe"
$TesseractVersion = "missing"
$TesseractLanguages = "missing"
if (Test-Path -LiteralPath $TesseractExe) {
    . (Join-Path $PSScriptRoot 'paths.ps1')
    $TesseractCommandPath = Get-OcrCompatiblePath $TesseractExe
    $TessdataRuntimePath = Get-OcrCompatiblePath (Join-Path $AppRoot 'tesseract\tessdata')
    $PreviousTessdataPrefix = $env:TESSDATA_PREFIX
    $env:TESSDATA_PREFIX = $TessdataRuntimePath
    try {
        $TesseractVersion = (& $TesseractCommandPath --version 2>&1 | Select-Object -First 3) -join "`r`n"
        $TesseractLanguages = (& $TesseractCommandPath --list-langs 2>&1) -join ", "
    } finally {
        $env:TESSDATA_PREFIX = $PreviousTessdataPrefix
    }
}
$RecentBackups = if (Test-Path -LiteralPath $BackupRoot) { (Get-ChildItem -LiteralPath $BackupRoot -Filter "dynno-data-*.zip" -File | Sort-Object LastWriteTime -Descending | Select-Object -First 5 | ForEach-Object { "$($_.Name)  $($_.Length) bytes  $($_.LastWriteTime)" }) -join "`r`n" } else { "none" }
$ErrorLog = Join-Path $DataRoot "logs\backend.err.log"
$ErrorTail = if (Test-Path -LiteralPath $ErrorLog) { (Get-Content -LiteralPath $ErrorLog -Tail 80) -join "`r`n" } else { "none" }

@"
Dynno Customs diagnostics
Generated: $((Get-Date).ToString("o"))
Version: $Version
OS: $([System.Environment]::OSVersion.VersionString)
App root: $AppRoot
Data root: $DataRoot
Backup root: $BackupRoot
Port: $Port
Listener PID: $(if ($Listener) { $Listener.OwningProcess } else { "none" })
Health: $Health

Tesseract:
$TesseractVersion
Languages: $TesseractLanguages

Recent verified backups:
$RecentBackups

Backend error log tail:
$ErrorTail
"@ | Set-Content -LiteralPath $ReportPath -Encoding UTF8

if (-not $NoOpen) { Start-Process notepad.exe -ArgumentList $ReportPath }
Write-Output $ReportPath
