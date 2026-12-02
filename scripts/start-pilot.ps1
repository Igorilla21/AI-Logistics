param(
    [int]$Port = 8080
)

$ErrorActionPreference = "Stop"
$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot "..")

if (-not $env:DYNNO_POSTGRES_PASSWORD) {
    Write-Warning "DYNNO_POSTGRES_PASSWORD is not set. Using the local pilot default password."
    $env:DYNNO_POSTGRES_PASSWORD = "dynno_customs_local_change_me"
}

$env:DYNNO_FRONTEND_PORT = [string]$Port

docker compose -f (Join-Path $RepoRoot "docker-compose.pilot.yml") up --build -d

$Url = "http://localhost:$Port"
Write-Host "Dynno Customs pilot is starting at $Url"
Start-Process $Url
