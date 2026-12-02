param([switch]$Silent)

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Windows.Forms
$AppRoot = Split-Path $PSScriptRoot -Parent
$ExpectedRoot = [IO.Path]::GetFullPath((Join-Path $env:LOCALAPPDATA 'Programs\Dynno Customs'))
if ([IO.Path]::GetFullPath($AppRoot) -ne $ExpectedRoot) { throw 'Uninstall is supported only from the standard per-user installation directory.' }
if (-not (Test-Path -LiteralPath (Join-Path $AppRoot 'payload-manifest.json'))) { throw 'Installation manifest is missing; refusing removal.' }
& (Join-Path $PSScriptRoot "stop-installed.ps1")
$DesktopShortcut = Join-Path ([Environment]::GetFolderPath("Desktop")) "Dynno Customs.lnk"
$StartMenuDir = Join-Path ([Environment]::GetFolderPath("Programs")) "Dynno Customs"
if (Test-Path -LiteralPath $DesktopShortcut) { Remove-Item -LiteralPath $DesktopShortcut -Force }
if (Test-Path -LiteralPath $StartMenuDir) { Remove-Item -LiteralPath $StartMenuDir -Recurse -Force }
Remove-Item -LiteralPath "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\DynnoCustoms" -Recurse -Force -ErrorAction SilentlyContinue
Set-Location -LiteralPath $env:TEMP
Remove-Item -LiteralPath $ExpectedRoot -Recurse -Force
if (-not $Silent) { [System.Windows.Forms.MessageBox]::Show("Dynno Customs was removed. User data and verified backups were kept in AppData.", "Dynno Customs", "OK", "Information") | Out-Null }
