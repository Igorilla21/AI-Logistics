param([string]$DataRoot = "")

$ErrorActionPreference = "Stop"
if (-not $DataRoot) { $DataRoot = Join-Path $env:APPDATA "DynnoCustoms\desktop" }
$DataRoot = [System.IO.Path]::GetFullPath($DataRoot)
$StatePath = Join-Path $DataRoot "launcher\desktop-state.json"
if (-not (Test-Path -LiteralPath $StatePath)) { return }

$State = Get-Content -LiteralPath $StatePath -Raw | ConvertFrom-Json
$ProcessIds = @($State.backend_pid, $State.backend_launcher_pid) | Where-Object { $_ } | Select-Object -Unique
$ExpectedBackendExe = if ($State.app_root) { Join-Path ([string]$State.app_root) "backend\dynno-backend.exe" } else { $null }
if ($State.port) {
    $Listener = Get-NetTCPConnection -LocalAddress "127.0.0.1" -LocalPort ([int]$State.port) -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($Listener) { $ProcessIds += [int]$Listener.OwningProcess }
}
if ($ExpectedBackendExe) {
    $InstalledBackendProcessIds = @(Get-Process -Name "dynno-backend" -ErrorAction SilentlyContinue |
        Where-Object { $_.Path -and ([System.IO.Path]::GetFullPath($_.Path) -eq [System.IO.Path]::GetFullPath($ExpectedBackendExe)) } |
        ForEach-Object { $_.Id })
    $ProcessIds = @($ProcessIds) + $InstalledBackendProcessIds
}

foreach ($ProcessId in ($ProcessIds | Select-Object -Unique)) {
    $Process = Get-Process -Id $ProcessId -ErrorAction SilentlyContinue
    if (-not $Process) { continue }
    if ($ExpectedBackendExe -and $Process.Path -and ([IO.Path]::GetFullPath($Process.Path) -eq [IO.Path]::GetFullPath($ExpectedBackendExe))) {
        Stop-Process -Id $ProcessId -Force -ErrorAction SilentlyContinue
    }
}
Start-Sleep -Milliseconds 500
if ($ExpectedBackendExe) {
    Get-Process -Name "dynno-backend" -ErrorAction SilentlyContinue |
        Where-Object { $_.Path -and ([System.IO.Path]::GetFullPath($_.Path) -eq [System.IO.Path]::GetFullPath($ExpectedBackendExe)) } |
        Stop-Process -Force -ErrorAction SilentlyContinue
}
Remove-Item -LiteralPath $StatePath -Force -ErrorAction SilentlyContinue
