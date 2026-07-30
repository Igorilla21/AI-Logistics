param(
    [string]$DataRoot = ""
)

$ErrorActionPreference = "Stop"

if (-not $DataRoot) {
    $DataRoot = Join-Path $env:APPDATA "DynnoCustoms\desktop"
}

$DataRoot = [System.IO.Path]::GetFullPath($DataRoot)
$StatePath = Join-Path $DataRoot "launcher\desktop-state.json"

if (-not (Test-Path $StatePath)) {
    Write-Host "No desktop state found at $StatePath"
    exit 0
}

$State = Get-Content -Path $StatePath -Raw | ConvertFrom-Json
$Process = Get-Process -Id $State.backend_pid -ErrorAction SilentlyContinue
if ($Process) {
    Stop-Process -Id $State.backend_pid -Force
    Write-Host "Stopped process $($State.backend_pid)"
}

Remove-Item -Path $StatePath -Force
Write-Host "Dynno Customs desktop app stopped."
