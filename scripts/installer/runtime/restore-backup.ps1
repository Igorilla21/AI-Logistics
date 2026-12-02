param(
    [string]$BackupPath = "",
    [string]$DataRoot = "",
    [string]$BackupRoot = "",
    [switch]$NoPrompt
)

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.IO.Compression.FileSystem
Add-Type -AssemblyName System.Windows.Forms
if (-not $DataRoot) { $DataRoot = Join-Path $env:APPDATA "DynnoCustoms\desktop" }
if (-not $BackupRoot) { $BackupRoot = Join-Path $env:APPDATA "DynnoCustoms\backups" }
$DataRoot = [System.IO.Path]::GetFullPath($DataRoot)
$BackupRoot = [System.IO.Path]::GetFullPath($BackupRoot)

try {
    if (-not $BackupPath -and -not $NoPrompt) {
        $Dialog = New-Object System.Windows.Forms.OpenFileDialog
        $Dialog.Title = "Select a Dynno Customs backup"
        $Dialog.Filter = "Dynno Customs backup (*.zip)|*.zip"
        $Dialog.InitialDirectory = $BackupRoot
        if ($Dialog.ShowDialog() -ne "OK") { exit 0 }
        $BackupPath = $Dialog.FileName
    }
    if (-not $BackupPath) {
        $Latest = Get-ChildItem -LiteralPath $BackupRoot -Filter "dynno-data-*.zip" -File | Sort-Object LastWriteTime -Descending | Select-Object -First 1
        if (-not $Latest) { throw "No Dynno Customs backups were found in $BackupRoot" }
        $BackupPath = $Latest.FullName
    }
    $BackupPath = (Resolve-Path -LiteralPath $BackupPath).Path
    $RestoreStage = Join-Path $BackupRoot (".restore-" + [Guid]::NewGuid().ToString("N"))
    try {
        New-Item -ItemType Directory -Path $RestoreStage -Force | Out-Null
        [System.IO.Compression.ZipFile]::ExtractToDirectory($BackupPath, $RestoreStage)
        $ManifestPath = Join-Path $RestoreStage "backup-manifest.json"
        if (-not (Test-Path -LiteralPath $ManifestPath)) { throw "Selected file is not a valid Dynno Customs backup." }
        $Manifest = Get-Content -LiteralPath $ManifestPath -Raw | ConvertFrom-Json
        if ([int]$Manifest.format_version -ne 1) { throw "Unsupported backup format version." }
        if (@($Manifest.files).Count -eq 0) { throw 'Backup has no files; refusing to replace data.' }
        if ('data/dynno.sqlite' -notin @($Manifest.files.path)) { throw 'Backup does not contain the application database.' }
        $ListedPaths = @{}
        foreach ($Entry in $Manifest.files) {
            if ([string]$Entry.path -notmatch '^(data|uploads|ocr-output|reports)/' -or [string]$Entry.path -match '(^|[/\\])\.\.([/\\]|$)') { throw 'Invalid backup entry path.' }
            $CandidatePath = Join-Path $RestoreStage ([string]$Entry.path -replace "/", "\")
            $ResolvedCandidate = (Resolve-Path -LiteralPath $CandidatePath).Path
            if (-not $ResolvedCandidate.StartsWith($RestoreStage.TrimEnd('\') + '\', [System.StringComparison]::OrdinalIgnoreCase)) { throw "Unsafe path in backup manifest." }
            $Hash = (Get-FileHash -LiteralPath $ResolvedCandidate -Algorithm SHA256).Hash.ToLowerInvariant()
            if ($Hash -ne [string]$Entry.sha256) { throw "Backup integrity check failed for $($Entry.path)" }
            if ($ListedPaths.ContainsKey($ResolvedCandidate)) { throw 'Duplicate backup manifest entry.' }
            $ListedPaths[$ResolvedCandidate] = $true
        }
        foreach ($File in (Get-ChildItem -LiteralPath $RestoreStage -File -Recurse)) {
            if ($File.FullName -ne $ManifestPath -and -not $ListedPaths.ContainsKey($File.FullName)) { throw "Unlisted file in backup: $($File.Name)" }
        }

        & (Join-Path $PSScriptRoot "stop-installed.ps1") -DataRoot $DataRoot
        if (Test-Path -LiteralPath (Join-Path $DataRoot "data\dynno.sqlite")) {
            & (Join-Path $PSScriptRoot "backup-data.ps1") -DataRoot $DataRoot -BackupRoot $BackupRoot -Reason "before-restore" | Out-Null
        }
        foreach ($DirectoryName in @("data", "uploads", "ocr-output", "reports")) {
            $TargetDirectory = Join-Path $DataRoot $DirectoryName
            if (Test-Path -LiteralPath $TargetDirectory) { Remove-Item -LiteralPath $TargetDirectory -Recurse -Force }
            $SourceDirectory = Join-Path $RestoreStage $DirectoryName
            if (Test-Path -LiteralPath $SourceDirectory) { Copy-Item -LiteralPath $SourceDirectory -Destination $TargetDirectory -Recurse -Force }
        }
        foreach ($Entry in $Manifest.files) {
            $RestoredPath = Join-Path $DataRoot ([string]$Entry.path -replace "/", "\")
            $Hash = (Get-FileHash -LiteralPath $RestoredPath -Algorithm SHA256).Hash.ToLowerInvariant()
            if ($Hash -ne [string]$Entry.sha256) { throw "Restored data verification failed for $($Entry.path)" }
        }
    } finally {
        if ($RestoreStage -and (Test-Path -LiteralPath $RestoreStage)) { Remove-Item -LiteralPath $RestoreStage -Recurse -Force }
    }
    if (-not $NoPrompt) { [System.Windows.Forms.MessageBox]::Show("Backup restored and verified.`r`n`r`n$BackupPath", "Dynno Customs", "OK", "Information") | Out-Null }
    Write-Output $BackupPath
} catch {
    if (-not $NoPrompt) { [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, "Dynno Customs restore failed", "OK", "Error") | Out-Null }
    throw
}
