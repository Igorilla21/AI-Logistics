param(
    [string]$DataRoot = "",
    [string]$BackupRoot = "",
    [string]$Reason = "manual"
)

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.IO.Compression.FileSystem

if (-not $DataRoot) { $DataRoot = Join-Path $env:APPDATA "DynnoCustoms\desktop" }
if (-not $BackupRoot) { $BackupRoot = Join-Path $env:APPDATA "DynnoCustoms\backups" }
$DataRoot = [System.IO.Path]::GetFullPath($DataRoot)
$BackupRoot = [System.IO.Path]::GetFullPath($BackupRoot)
New-Item -ItemType Directory -Path $BackupRoot -Force | Out-Null

$StatePath = Join-Path $DataRoot 'launcher\desktop-state.json'
if (Test-Path -LiteralPath $StatePath) {
    $State = Get-Content -LiteralPath $StatePath -Raw | ConvertFrom-Json
    $ExpectedExe = Join-Path $State.app_root 'backend\dynno-backend.exe'
    if (Get-Process -Name 'dynno-backend' -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $ExpectedExe }) {
        throw 'Stop Dynno Customs before creating a file backup.'
    }
}
$Timestamp = (Get-Date -Format "yyyyMMdd-HHmmss-fff") + '-' + [Guid]::NewGuid().ToString('N').Substring(0, 8)
$SafeReason = ($Reason -replace "[^A-Za-z0-9._-]", "-").Trim("-")
if (-not $SafeReason) { $SafeReason = "backup" }
$BackupPath = Join-Path $BackupRoot "dynno-data-$Timestamp-$SafeReason.zip"
$StageRoot = Join-Path $BackupRoot (".staging-" + [Guid]::NewGuid().ToString("N"))
$VerifyRoot = Join-Path $BackupRoot (".verify-" + [Guid]::NewGuid().ToString("N"))
$IncludedDirectories = @("data", "uploads", "ocr-output", "reports")

try {
    New-Item -ItemType Directory -Path $StageRoot -Force | Out-Null
    $Files = @()
    foreach ($DirectoryName in $IncludedDirectories) {
        $SourceDirectory = Join-Path $DataRoot $DirectoryName
        if (-not (Test-Path -LiteralPath $SourceDirectory)) { continue }
        $DestinationDirectory = Join-Path $StageRoot $DirectoryName
        New-Item -ItemType Directory -Path $DestinationDirectory -Force | Out-Null
        Get-ChildItem -LiteralPath $SourceDirectory -Force | Copy-Item -Destination $DestinationDirectory -Recurse -Force
    }

    Get-ChildItem -LiteralPath $StageRoot -File -Recurse | ForEach-Object {
        $RelativePath = $_.FullName.Substring($StageRoot.Length).TrimStart("\") -replace "\\", "/"
        $Files += [ordered]@{
            path = $RelativePath
            length = $_.Length
            sha256 = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
        }
    }
    $Manifest = [ordered]@{
        format_version = 1
        created_at = (Get-Date).ToUniversalTime().ToString("o")
        reason = $Reason
        source_data_root = $DataRoot
        included_directories = $IncludedDirectories
        files = $Files
    }
    $Manifest | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $StageRoot "backup-manifest.json") -Encoding UTF8

    [System.IO.Compression.ZipFile]::CreateFromDirectory($StageRoot, $BackupPath, [System.IO.Compression.CompressionLevel]::Optimal, $false)
    New-Item -ItemType Directory -Path $VerifyRoot -Force | Out-Null
    [System.IO.Compression.ZipFile]::ExtractToDirectory($BackupPath, $VerifyRoot)
    $VerifiedManifest = Get-Content -LiteralPath (Join-Path $VerifyRoot "backup-manifest.json") -Raw | ConvertFrom-Json
    foreach ($Entry in $VerifiedManifest.files) {
        $VerifiedPath = Join-Path $VerifyRoot ([string]$Entry.path -replace "/", "\")
        if (-not (Test-Path -LiteralPath $VerifiedPath)) { throw "Backup verification failed: missing $($Entry.path)" }
        $VerifiedHash = (Get-FileHash -LiteralPath $VerifiedPath -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($VerifiedHash -ne [string]$Entry.sha256) { throw "Backup verification failed: hash mismatch for $($Entry.path)" }
    }
    Write-Output $BackupPath
} catch {
    if (Test-Path -LiteralPath $BackupPath) { Remove-Item -LiteralPath $BackupPath -Force }
    throw
} finally {
    if (Test-Path -LiteralPath $StageRoot) { Remove-Item -LiteralPath $StageRoot -Recurse -Force }
    if (Test-Path -LiteralPath $VerifyRoot) { Remove-Item -LiteralPath $VerifyRoot -Recurse -Force }
}
