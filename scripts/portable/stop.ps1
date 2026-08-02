param([string]$DataRoot = "")

$ErrorActionPreference = "Stop"

if (-not $DataRoot) {
    $DataRoot = Join-Path $env:APPDATA "DynnoCustoms\desktop"
}
$StatePath = Join-Path ([System.IO.Path]::GetFullPath($DataRoot)) "launcher\desktop-state.json"

if (-not (Test-Path $StatePath)) {
    Write-Host "Dynno Customs is not running (state file not found)."
    exit 0
}

function Get-ListeningProcessId {
    param([int]$Port)
    $Connection = Get-NetTCPConnection -LocalAddress "127.0.0.1" -LocalPort $Port -State Listen -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if ($Connection) {
        return [int]$Connection.OwningProcess
    }
    return $null
}

$State = Get-Content -Path $StatePath -Raw | ConvertFrom-Json
$ListenerPid = if ($State.port) { Get-ListeningProcessId -Port ([int]$State.port) } else { $null }
$ProcessIds = @($State.backend_pid, $State.backend_launcher_pid, $ListenerPid) | Where-Object { $_ } | Select-Object -Unique

foreach ($ProcessId in $ProcessIds) {
    $ProcessInfo = Get-CimInstance Win32_Process -Filter "ProcessId = $ProcessId" -ErrorAction SilentlyContinue
    if ($ProcessInfo -and [string]$ProcessInfo.ExecutablePath -like "*dynno-backend.exe") {
        Stop-Process -Id $ProcessId -Force
        Write-Host "Stopped process $ProcessId"
    }
}

Remove-Item -Path $StatePath -Force
Write-Host "Dynno Customs stopped."
