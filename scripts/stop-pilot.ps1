$ErrorActionPreference = "Stop"
$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot "..")

docker compose -f (Join-Path $RepoRoot "docker-compose.pilot.yml") down
