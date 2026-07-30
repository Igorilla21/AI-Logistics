param(
    [string]$DataRoot = ""
)

$ErrorActionPreference = "Stop"

if (-not $DataRoot) {
    $DataRoot = Join-Path $env:APPDATA "DynnoCustoms\desktop-dev"
}

$DataRoot = [System.IO.Path]::GetFullPath($DataRoot)
$StatePath = Join-Path $DataRoot "launcher\desktop-state.json"

if (-not (Test-Path $StatePath)) {
    Write-Host "No desktop launcher state found at $StatePath"
    exit 0
}

$State = Get-Content -Path $StatePath -Raw | ConvertFrom-Json
$ProcessIds = @($State.frontend_pid, $State.backend_pid) | Where-Object { $_ }

foreach ($ProcessId in $ProcessIds) {
    $Process = Get-Process -Id $ProcessId -ErrorAction SilentlyContinue
    if ($Process) {
        Stop-Process -Id $ProcessId -Force
        Write-Host "Stopped process $ProcessId"
    }
}

Remove-Item -Path $StatePath -Force
Write-Host "Dynno Customs desktop launcher stopped."
