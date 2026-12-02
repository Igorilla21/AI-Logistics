param(
    [string]$InstallRoot = "",
    [string]$DataRoot = "",
    [switch]$Silent,
    [switch]$NoLaunch,
    [switch]$NoShortcuts,
    [switch]$NoRegistry
)

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.IO.Compression.FileSystem
Add-Type -AssemblyName System.Windows.Forms
if (-not $InstallRoot) { $InstallRoot = Join-Path $env:LOCALAPPDATA "Programs\Dynno Customs" }
if (-not $DataRoot) { $DataRoot = Join-Path $env:APPDATA "DynnoCustoms\desktop" }
$InstallRoot = [System.IO.Path]::GetFullPath($InstallRoot)
$DataRoot = [System.IO.Path]::GetFullPath($DataRoot)
$BackupRoot = [System.IO.Path]::GetFullPath((Join-Path $env:APPDATA "DynnoCustoms\backups"))
$PayloadPath = Join-Path $PSScriptRoot "payload.zip"
$StageRoot = Join-Path $env:TEMP ("dynno-install-" + [Guid]::NewGuid().ToString("N"))
$ProgramBackupRoot = Join-Path $env:LOCALAPPDATA "DynnoCustoms\program-backups"
$PreviousProgramPath = $null
if ($InstallRoot -eq [IO.Path]::GetPathRoot($InstallRoot) -or $InstallRoot -eq $env:USERPROFILE) { throw 'Unsafe installation directory.' }
if ($DataRoot.StartsWith($InstallRoot.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase) -or $DataRoot -eq $InstallRoot) { throw 'Data must be outside the installation directory.' }
if ((Test-Path -LiteralPath $InstallRoot) -and -not (Test-Path -LiteralPath (Join-Path $InstallRoot 'payload-manifest.json'))) { throw 'Destination already exists and is not a recognized Dynno Customs installation.' }

function New-Shortcut([string]$Path, [string]$TargetPath, [string]$Arguments, [string]$WorkingDirectory, [string]$Description) {
    $Shell = New-Object -ComObject WScript.Shell
    $Shortcut = $Shell.CreateShortcut($Path)
    $Shortcut.TargetPath = $TargetPath
    $Shortcut.Arguments = $Arguments
    $Shortcut.WorkingDirectory = $WorkingDirectory
    $Shortcut.Description = $Description
    $Shortcut.Save()
}

try {
    if (-not (Test-Path -LiteralPath $PayloadPath)) { throw "Installer payload is missing." }
    New-Item -ItemType Directory -Path $StageRoot -Force | Out-Null
    [System.IO.Compression.ZipFile]::ExtractToDirectory($PayloadPath, $StageRoot)
    $ManifestPath = Join-Path $StageRoot "payload-manifest.json"
    if (-not (Test-Path -LiteralPath $ManifestPath)) { throw "Installer payload manifest is missing." }
    $Manifest = Get-Content -LiteralPath $ManifestPath -Raw | ConvertFrom-Json
    foreach ($Entry in $Manifest.files) {
        $FilePath = Join-Path $StageRoot ([string]$Entry.path -replace "/", "\")
        $ResolvedFile = (Resolve-Path -LiteralPath $FilePath).Path
        if (-not $ResolvedFile.StartsWith($StageRoot, [System.StringComparison]::OrdinalIgnoreCase)) { throw "Unsafe path in installer payload." }
        $Hash = (Get-FileHash -LiteralPath $ResolvedFile -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($Hash -ne [string]$Entry.sha256) { throw "Installer integrity check failed for $($Entry.path)" }
    }
    $Version = [string]$Manifest.version

    if (Test-Path -LiteralPath (Join-Path $InstallRoot "runtime\stop-installed.ps1")) {
        & (Join-Path $InstallRoot "runtime\stop-installed.ps1") -DataRoot $DataRoot
    }
    if (Test-Path -LiteralPath (Join-Path $DataRoot "data\dynno.sqlite")) {
        & (Join-Path $StageRoot "runtime\backup-data.ps1") -DataRoot $DataRoot -BackupRoot $BackupRoot -Reason "before-upgrade-$Version" | Out-Null
    }

    if (Test-Path -LiteralPath $InstallRoot) {
        New-Item -ItemType Directory -Path $ProgramBackupRoot -Force | Out-Null
        $OldVersion = if (Test-Path -LiteralPath (Join-Path $InstallRoot "version.txt")) { (Get-Content -LiteralPath (Join-Path $InstallRoot "version.txt") -Raw).Trim() } else { "unknown" }
        $SafeOldVersion = $OldVersion -replace "[^A-Za-z0-9._-]", "-"
        $PreviousProgramPath = Join-Path $ProgramBackupRoot ((Get-Date -Format "yyyyMMdd-HHmmss") + "-" + $SafeOldVersion)
        Move-Item -LiteralPath $InstallRoot -Destination $PreviousProgramPath
    }
    New-Item -ItemType Directory -Path (Split-Path $InstallRoot -Parent) -Force | Out-Null
    Move-Item -LiteralPath $StageRoot -Destination $InstallRoot

    if (-not $NoShortcuts) {
        $Wscript = Join-Path $env:WINDIR "System32\wscript.exe"
        $RuntimeDir = Join-Path $InstallRoot "runtime"
        $DesktopShortcut = Join-Path ([Environment]::GetFolderPath("Desktop")) "Dynno Customs.lnk"
        $StartMenuDir = Join-Path ([Environment]::GetFolderPath("Programs")) "Dynno Customs"
        New-Item -ItemType Directory -Path $StartMenuDir -Force | Out-Null
        New-Shortcut $DesktopShortcut $Wscript "`"$(Join-Path $RuntimeDir 'launch.vbs')`"" $InstallRoot "Start Dynno Customs"
        New-Shortcut (Join-Path $StartMenuDir "Dynno Customs.lnk") $Wscript "`"$(Join-Path $RuntimeDir 'launch.vbs')`"" $InstallRoot "Start Dynno Customs"
        New-Shortcut (Join-Path $StartMenuDir "Diagnostics.lnk") $Wscript "`"$(Join-Path $RuntimeDir 'diagnostics.vbs')`"" $InstallRoot "Create a diagnostic report"
        New-Shortcut (Join-Path $StartMenuDir "Restore backup.lnk") $Wscript "`"$(Join-Path $RuntimeDir 'restore.vbs')`"" $InstallRoot "Restore a verified data backup"
        New-Shortcut (Join-Path $StartMenuDir "Uninstall.lnk") $Wscript "`"$(Join-Path $RuntimeDir 'uninstall.vbs')`"" $InstallRoot "Uninstall Dynno Customs"
    }

    if (-not $NoRegistry) {
        $UninstallKey = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\DynnoCustoms"
        New-Item -Path $UninstallKey -Force | Out-Null
        New-ItemProperty -Path $UninstallKey -Name DisplayName -Value "Dynno Customs" -PropertyType String -Force | Out-Null
        New-ItemProperty -Path $UninstallKey -Name DisplayVersion -Value $Version -PropertyType String -Force | Out-Null
        New-ItemProperty -Path $UninstallKey -Name Publisher -Value "Dynno Customs" -PropertyType String -Force | Out-Null
        New-ItemProperty -Path $UninstallKey -Name InstallLocation -Value $InstallRoot -PropertyType String -Force | Out-Null
        New-ItemProperty -Path $UninstallKey -Name NoModify -Value 1 -PropertyType DWord -Force | Out-Null
        New-ItemProperty -Path $UninstallKey -Name NoRepair -Value 1 -PropertyType DWord -Force | Out-Null
        New-ItemProperty -Path $UninstallKey -Name UninstallString -Value "`"$env:WINDIR\System32\wscript.exe`" `"$InstallRoot\runtime\uninstall.vbs`"" -PropertyType String -Force | Out-Null
    }

    if (-not $NoLaunch) {
        Start-Process -FilePath (Join-Path $env:WINDIR "System32\wscript.exe") -ArgumentList "`"$InstallRoot\runtime\launch.vbs`""
    }
    if (-not $Silent) {
        [System.Windows.Forms.MessageBox]::Show("Dynno Customs $Version was installed for the current Windows user.`r`n`r`nProgram: $InstallRoot`r`nData: $DataRoot`r`nBackups: $BackupRoot", "Dynno Customs", "OK", "Information") | Out-Null
    }
    Write-Output $InstallRoot
} catch {
    if (-not (Test-Path -LiteralPath $InstallRoot) -and $PreviousProgramPath -and (Test-Path -LiteralPath $PreviousProgramPath)) {
        Move-Item -LiteralPath $PreviousProgramPath -Destination $InstallRoot -ErrorAction SilentlyContinue
    }
    if (-not $Silent) { [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, "Dynno Customs installation failed", "OK", "Error") | Out-Null }
    throw
} finally {
    if (Test-Path -LiteralPath $StageRoot) { Remove-Item -LiteralPath $StageRoot -Recurse -Force }
}
