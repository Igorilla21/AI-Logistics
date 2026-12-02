param(
    [string]$DataRoot = ""
)

$ErrorActionPreference = "Stop"

if (-not $DataRoot) {
    $DataRoot = Join-Path $env:APPDATA "DynnoCustoms\desktop"
}

$DataRoot = [System.IO.Path]::GetFullPath($DataRoot)
$StatePath = Join-Path $DataRoot "launcher\desktop-state.json"

function Get-ListeningProcessId {
    param([int]$Port)

    $Connection = Get-NetTCPConnection -LocalAddress "127.0.0.1" -LocalPort $Port -State Listen -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if ($Connection) {
        return [int]$Connection.OwningProcess
    }

    return $null
}

function Test-DynnoDesktopProcess {
    param(
        [int]$ProcessId,
        [string]$RepoRoot
    )

    $ProcessInfo = Get-CimInstance Win32_Process -Filter "ProcessId = $ProcessId" -ErrorAction SilentlyContinue
    if (-not $ProcessInfo) {
        return $false
    }

    $CommandLine = [string]$ProcessInfo.CommandLine
    $ExecutablePath = [string]$ProcessInfo.ExecutablePath
    return (
        $ExecutablePath -like "*dynno-backend.exe" -or
        $CommandLine -like "*dynno_customs_api.main:app*" -or
        $CommandLine -like "*dynno_customs_api.desktop_server*" -or
        ($RepoRoot -and $CommandLine -like "*$RepoRoot*")
    )
}

if (-not (Test-Path $StatePath)) {
    Write-Host "No desktop state found at $StatePath"
    exit 0
}

$State = Get-Content -Path $StatePath -Raw | ConvertFrom-Json
$ListenerPid = if ($State.port) { Get-ListeningProcessId -Port ([int]$State.port) } else { $null }
$ProcessIds = @($State.backend_pid, $State.backend_launcher_pid, $ListenerPid) | Where-Object { $_ } | Select-Object -Unique

foreach ($ProcessId in $ProcessIds) {
    $Process = Get-Process -Id $ProcessId -ErrorAction SilentlyContinue
    if ($Process -and (Test-DynnoDesktopProcess -ProcessId $ProcessId -RepoRoot ([string]$State.repo_root))) {
        Stop-Process -Id $ProcessId -Force
        Write-Host "Stopped process $ProcessId"
    }
}

Remove-Item -Path $StatePath -Force
Write-Host "Dynno Customs desktop app stopped."
