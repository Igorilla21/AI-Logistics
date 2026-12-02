param([int]$Port = 8100)

$ErrorActionPreference = "Stop"
$BaseUrl = "http://127.0.0.1:$Port"

$Health = Invoke-RestMethod -Uri "$BaseUrl/api/health" -TimeoutSec 5
Invoke-WebRequest -Uri $BaseUrl -UseBasicParsing -TimeoutSec 5 | Out-Null
Invoke-RestMethod -Uri "$BaseUrl/api/schemas" -TimeoutSec 5 | Out-Null

Write-Host "Dynno Customs health check passed."
Write-Host "App: $BaseUrl"
Write-Host "API status: $($Health.status)"
