param(
    [string]$NodeExe = ""
)

$ErrorActionPreference = "Stop"

$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
$FrontendRoot = Join-Path $RepoRoot "frontend"
$TscCli = Join-Path $FrontendRoot "node_modules\typescript\bin\tsc"
$ViteCli = Join-Path $FrontendRoot "node_modules\vite\bin\vite.js"

function Resolve-NodeExe {
    param([string]$ExplicitNodeExe)

    if ($ExplicitNodeExe) {
        if (-not (Test-Path $ExplicitNodeExe)) {
            throw "Node executable was provided but does not exist: $ExplicitNodeExe"
        }
        return (Resolve-Path $ExplicitNodeExe).Path
    }

    if ($env:DYNNO_NODE_EXE) {
        if (-not (Test-Path $env:DYNNO_NODE_EXE)) {
            throw "DYNNO_NODE_EXE points to a missing file: $env:DYNNO_NODE_EXE"
        }
        return (Resolve-Path $env:DYNNO_NODE_EXE).Path
    }

    $NodeCommand = Get-Command node -ErrorAction SilentlyContinue
    if ($NodeCommand) {
        return $NodeCommand.Source
    }

    throw "Node.js was not found. Install Node.js or set DYNNO_NODE_EXE to node.exe."
}

if (-not (Test-Path $TscCli)) {
    throw "TypeScript CLI is missing. Run npm install in frontend first. Expected: $TscCli"
}

if (-not (Test-Path $ViteCli)) {
    throw "Vite CLI is missing. Run npm install in frontend first. Expected: $ViteCli"
}

$NodeExe = Resolve-NodeExe $NodeExe
$env:VITE_DYNNO_API_BASE = "/api"

Push-Location $FrontendRoot
try {
    & $NodeExe $TscCli "-b"
    if ($LASTEXITCODE -ne 0) {
        throw "TypeScript build failed with exit code $LASTEXITCODE."
    }
    & $NodeExe $ViteCli "build"
    if ($LASTEXITCODE -ne 0) {
        throw "Vite build failed with exit code $LASTEXITCODE."
    }
} finally {
    Pop-Location
}

Write-Host "Desktop frontend build written to $(Join-Path $FrontendRoot 'dist')"
