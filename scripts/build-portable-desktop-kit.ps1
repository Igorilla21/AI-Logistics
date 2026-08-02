param(
    [switch]$SkipBackendBuild,
    [switch]$SkipFrontendBuild,
    [switch]$Clean
)

$ErrorActionPreference = "Stop"

$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
$BackendExe = Join-Path $RepoRoot "dist\desktop\dynno-backend.exe"
$FrontendDist = Join-Path $RepoRoot "frontend\dist"
$PortableSource = Join-Path $PSScriptRoot "portable"
$PortableRoot = Join-Path $RepoRoot "dist\portable\DynnoCustomsDesktop"

if (-not $SkipBackendBuild) {
    & (Join-Path $PSScriptRoot "build-backend-exe.ps1") -Clean:$Clean
}
if (-not $SkipFrontendBuild) {
    & (Join-Path $PSScriptRoot "build-desktop-frontend.ps1")
}

if (-not (Test-Path $BackendExe)) {
    throw "Backend executable is missing. Build it first or omit -SkipBackendBuild: $BackendExe"
}
if (-not (Test-Path (Join-Path $FrontendDist "index.html"))) {
    throw "Frontend build is missing. Build it first or omit -SkipFrontendBuild: $FrontendDist"
}

if (Test-Path $PortableRoot) {
    Remove-Item -LiteralPath $PortableRoot -Recurse -Force
}
New-Item -ItemType Directory -Path $PortableRoot -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $PortableRoot "frontend") -Force | Out-Null

Copy-Item -LiteralPath $BackendExe -Destination (Join-Path $PortableRoot "dynno-backend.exe")
Copy-Item -Path (Join-Path $FrontendDist "*") -Destination (Join-Path $PortableRoot "frontend") -Recurse -Force
Copy-Item -Path (Join-Path $PortableSource "*") -Destination $PortableRoot -Force

$RequiredFiles = @(
    "dynno-backend.exe",
    "frontend\index.html",
    "start.cmd",
    "start.ps1",
    "stop.cmd",
    "stop.ps1",
    "health-check.cmd",
    "health-check.ps1",
    "README-FIRST-RUN.txt"
)
foreach ($RelativePath in $RequiredFiles) {
    if (-not (Test-Path (Join-Path $PortableRoot $RelativePath))) {
        throw "Portable kit is incomplete. Missing: $RelativePath"
    }
}

Write-Host "Portable desktop kit written to $PortableRoot"
