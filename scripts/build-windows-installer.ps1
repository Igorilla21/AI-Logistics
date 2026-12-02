param(
    [ValidatePattern('^[0-9][0-9A-Za-z.-]*$')][string]$Version = "0.1.0-pilot.20261202.1",
    [string]$NodeExe = "",
    [string]$PythonExe = "",
    [string]$TesseractRoot = "C:\Program Files\Tesseract-OCR",
    [switch]$SkipBuild
)

$ErrorActionPreference = "Stop"
$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$DistRoot = Join-Path $RepoRoot "dist\installer"
$StageRoot = Join-Path $DistRoot "staging"
$PackageRoot = Join-Path $DistRoot "package"
$BackendExe = Join-Path $RepoRoot "dist\desktop\dynno-backend.exe"
$FrontendDist = Join-Path $RepoRoot "frontend\dist"
$OutputExe = Join-Path $DistRoot "DynnoCustoms-Setup-$Version.exe"
$IExpress = Join-Path $env:WINDIR "System32\iexpress.exe"

if (-not $PythonExe) { $PythonExe = Join-Path $env:USERPROFILE ".cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe" }
if (-not $NodeExe) {
    $NodeCommand = Get-Command node -ErrorAction SilentlyContinue
    if ($NodeCommand) { $NodeExe = $NodeCommand.Source }
    else { $NodeExe = Join-Path $env:USERPROFILE ".cache\codex-runtimes\codex-primary-runtime\dependencies\node\node.exe" }
}

foreach ($Directory in @($StageRoot, $PackageRoot)) {
    if (Test-Path -LiteralPath $Directory) { Remove-Item -LiteralPath $Directory -Recurse -Force }
    New-Item -ItemType Directory -Path $Directory -Force | Out-Null
}
if (Test-Path -LiteralPath $OutputExe) { Remove-Item -LiteralPath $OutputExe -Force }

if (-not $SkipBuild) {
    & (Join-Path $PSScriptRoot "build-desktop-frontend.ps1") -NodeExe $NodeExe
    if ($LASTEXITCODE -ne 0) { throw "Frontend build failed." }
    $BuildEnvironment = & (Join-Path $PSScriptRoot "prepare-backend-build-env.ps1") -PythonExe $PythonExe
    & (Join-Path $PSScriptRoot "build-backend-exe.ps1") -Clean -PythonExe $BuildEnvironment.PythonExe -AdditionalPythonPath $BuildEnvironment.PythonPath
    if ($LASTEXITCODE -ne 0) { throw "Backend executable build failed." }
}

foreach ($RequiredPath in @($BackendExe, (Join-Path $FrontendDist "index.html"), (Join-Path $TesseractRoot "tesseract.exe"), $IExpress)) {
    if (-not (Test-Path -LiteralPath $RequiredPath)) { throw "Required installer input is missing: $RequiredPath" }
}

New-Item -ItemType Directory -Path (Join-Path $StageRoot "backend") -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $StageRoot "frontend") -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $StageRoot "runtime") -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $StageRoot "tesseract\tessdata") -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $StageRoot "licenses") -Force | Out-Null
Copy-Item -LiteralPath $BackendExe -Destination (Join-Path $StageRoot "backend\dynno-backend.exe")
Get-ChildItem -LiteralPath $FrontendDist -Force | Copy-Item -Destination (Join-Path $StageRoot "frontend") -Recurse -Force
Get-ChildItem -LiteralPath (Join-Path $PSScriptRoot "installer\runtime") -Force | Copy-Item -Destination (Join-Path $StageRoot "runtime") -Recurse -Force
Set-Content -LiteralPath (Join-Path $StageRoot "version.txt") -Value $Version -Encoding ASCII

Get-ChildItem -LiteralPath $TesseractRoot -File | Where-Object { $_.Extension -eq ".dll" -or $_.Name -in @("tesseract.exe", "tesseract.exe.manifest") } | ForEach-Object {
    Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $StageRoot "tesseract") -Force
}
foreach ($Language in @("eng", "rus", "osd")) {
    $LanguagePath = Join-Path $TesseractRoot "tessdata\$Language.traineddata"
    if (-not (Test-Path -LiteralPath $LanguagePath)) { throw "Required Tesseract language is missing: $LanguagePath" }
    Copy-Item -LiteralPath $LanguagePath -Destination (Join-Path $StageRoot "tesseract\tessdata")
}
foreach ($TessdataDirectory in @("configs", "tessconfigs")) {
    $Source = Join-Path $TesseractRoot "tessdata\$TessdataDirectory"
    if (Test-Path -LiteralPath $Source) { Copy-Item -LiteralPath $Source -Destination (Join-Path $StageRoot "tesseract\tessdata") -Recurse -Force }
}
foreach ($DocName in @("LICENSE", "AUTHORS", "README.md")) {
    $Source = Join-Path $TesseractRoot "doc\$DocName"
    if (Test-Path -LiteralPath $Source) { Copy-Item -LiteralPath $Source -Destination (Join-Path $StageRoot "licenses\Tesseract-$DocName") }
}

$LegacySitePackages = Join-Path $RepoRoot "backend\.venv\Lib\site-packages"
$RuntimeSitePackages = Join-Path (Split-Path $PythonExe -Parent) "Lib\site-packages"
$LicensePatterns = @("LICENSE*", "LICENCE*", "COPYING*", "NOTICE*")
$DistributionNames = @("fastapi", "starlette", "uvicorn", "sqlalchemy", "alembic", "pydantic", "pydantic_core", "pydantic_settings", "pillow", "pypdf", "pypdfium2", "pytesseract", "python_multipart", "anyio", "h11", "click", "mako", "markupsafe", "pyinstaller")
foreach ($DistributionName in $DistributionNames) {
    $Candidates = @()
    foreach ($SiteRoot in @($RuntimeSitePackages, $LegacySitePackages)) {
        if (Test-Path -LiteralPath $SiteRoot) {
            $Candidates += Get-ChildItem -LiteralPath $SiteRoot -Directory -Filter "$DistributionName-*.dist-info" -ErrorAction SilentlyContinue
        }
    }
    $MetadataDirectory = $Candidates | Sort-Object FullName | Select-Object -First 1
    if (-not $MetadataDirectory) { continue }
    foreach ($Pattern in $LicensePatterns) {
        Get-ChildItem -LiteralPath $MetadataDirectory.FullName -File -Recurse -Filter $Pattern -ErrorAction SilentlyContinue | ForEach-Object {
            $SafeName = "$DistributionName-$($_.Name)"
            Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $StageRoot "licenses\$SafeName") -Force
        }
    }
    $NestedLicenses = Join-Path $MetadataDirectory.FullName "licenses"
    if (Test-Path -LiteralPath $NestedLicenses) {
        Get-ChildItem -LiteralPath $NestedLicenses -File -Recurse | ForEach-Object {
            Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $StageRoot "licenses\$DistributionName-$($_.Name)") -Force
        }
    }
}
foreach ($FrontendPackage in @("react", "react-dom", "scheduler")) {
    $LicensePath = Join-Path $RepoRoot "frontend\node_modules\$FrontendPackage\LICENSE"
    if (Test-Path -LiteralPath $LicensePath) { Copy-Item -LiteralPath $LicensePath -Destination (Join-Path $StageRoot "licenses\$FrontendPackage-LICENSE.txt") }
}

$Components = @(
    [ordered]@{ name = "Tesseract OCR"; version = "5.5.0.20241111"; license = "Apache-2.0" },
    [ordered]@{ name = "eng/rus/osd traineddata"; version = "bundled with Tesseract distribution"; license = "Apache-2.0" },
    [ordered]@{ name = "React / React DOM"; version = "19.x"; license = "MIT" },
    [ordered]@{ name = "FastAPI / Starlette / Uvicorn"; version = "packaged build environment"; license = "MIT / BSD-3-Clause" },
    [ordered]@{ name = "SQLAlchemy / Alembic"; version = "packaged build environment"; license = "MIT" },
    [ordered]@{ name = "Pydantic"; version = "packaged build environment"; license = "MIT" },
    [ordered]@{ name = "Pillow"; version = "packaged build environment"; license = "MIT-CMU" },
    [ordered]@{ name = "pypdf"; version = "6.x"; license = "BSD-3-Clause" },
    [ordered]@{ name = "pypdfium2 / PDFium"; version = "5.x"; license = "BSD-3-Clause / Apache-2.0 and dependency licenses" },
    [ordered]@{ name = "pytesseract"; version = "0.3.x"; license = "Apache-2.0" },
    [ordered]@{ name = "PyInstaller bootloader"; version = "6.x"; license = "GPL-2.0-or-later with bootloader exception" }
)
[ordered]@{ product = "Dynno Customs"; version = $Version; components = $Components } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $StageRoot "component-manifest.json") -Encoding UTF8
@"
Dynno Customs third-party notices

This pilot installer contains Tesseract OCR with English, Russian, and orientation data,
React, the Python web/application stack, Pillow, pypdf, pypdfium2/PDFium, pytesseract,
and a PyInstaller bootloader. Corresponding license texts are in the licenses directory.

PyMuPDF is intentionally not included in this installer build.
The application runs fully locally; optional AI integration is disabled by default and no
cloud AI component or model is bundled.
"@ | Set-Content -LiteralPath (Join-Path $StageRoot "THIRD-PARTY-NOTICES.txt") -Encoding UTF8
@"
DYNNO CUSTOMS - FIRST RUN

1. Start Dynno Customs from the desktop or Start menu shortcut.
2. Your browser opens at http://127.0.0.1:8100.
3. On a new installation, create the first local account and sign in.
4. Upload and validate a document set through the web interface.

Program files: %LOCALAPPDATA%\Programs\Dynno Customs
User data:     %APPDATA%\DynnoCustoms\desktop
Backups:       %APPDATA%\DynnoCustoms\backups

Use Start menu > Dynno Customs > Diagnostics if startup fails.
Use Restore backup to select and verify a backup before restoring it.
Uninstall keeps user data and backups.
"@ | Set-Content -LiteralPath (Join-Path $StageRoot "README-FIRST-RUN.txt") -Encoding UTF8

$PayloadFiles = @()
Get-ChildItem -LiteralPath $StageRoot -File -Recurse | Where-Object { $_.Name -ne "payload-manifest.json" } | ForEach-Object {
    $RelativePath = $_.FullName.Substring($StageRoot.Length).TrimStart("\") -replace "\\", "/"
    $PayloadFiles += [ordered]@{ path = $RelativePath; length = $_.Length; sha256 = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant() }
}
[ordered]@{ format_version = 1; product = "Dynno Customs"; version = $Version; created_at = (Get-Date).ToUniversalTime().ToString("o"); files = $PayloadFiles } | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $StageRoot "payload-manifest.json") -Encoding UTF8

$PayloadZip = Join-Path $PackageRoot "payload.zip"
[System.IO.Compression.ZipFile]::CreateFromDirectory($StageRoot, $PayloadZip, [System.IO.Compression.CompressionLevel]::Optimal, $false)
Copy-Item -LiteralPath (Join-Path $PSScriptRoot "installer\install.ps1") -Destination (Join-Path $PackageRoot "install.ps1")

$IExpressWorkRoot = Join-Path $env:TEMP ("dynno-iexpress-" + [Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $IExpressWorkRoot -Force | Out-Null
Copy-Item -LiteralPath $PayloadZip -Destination (Join-Path $IExpressWorkRoot "payload.zip")
Copy-Item -LiteralPath (Join-Path $PackageRoot "install.ps1") -Destination (Join-Path $IExpressWorkRoot "install.ps1")
. (Join-Path $PSScriptRoot 'installer\runtime\paths.ps1')
$IExpressShortRoot = Get-OcrCompatiblePath $IExpressWorkRoot
$IExpressOutputExe = Join-Path $IExpressShortRoot "DynnoCustoms-Setup.exe"
$IExpressSedPath = Join-Path $IExpressShortRoot "installer.sed"
$PackageSource = $IExpressShortRoot.TrimEnd("\") + "\"
$SedContent = @"
[Version]
Class=IEXPRESS
SEDVersion=3
[Options]
PackagePurpose=InstallApp
ShowInstallProgramWindow=0
HideExtractAnimation=1
UseLongFileName=1
InsideCompressed=0
CAB_FixedSize=0
CAB_ResvCodeSigning=0
RebootMode=N
InstallPrompt=
DisplayLicense=
FinishMessage=
TargetName=$IExpressOutputExe
FriendlyName=Dynno Customs $Version
AppLaunched=powershell.exe -NoProfile -ExecutionPolicy Bypass -File install.ps1
PostInstallCmd=<None>
AdminQuietInstCmd=powershell.exe -NoProfile -ExecutionPolicy Bypass -File install.ps1 -Silent
UserQuietInstCmd=powershell.exe -NoProfile -ExecutionPolicy Bypass -File install.ps1 -Silent
SourceFiles=SourceFiles
[Strings]
FILE0=payload.zip
FILE1=install.ps1
[SourceFiles]
SourceFiles0=$PackageSource
[SourceFiles0]
%FILE0%=
%FILE1%=
"@
$SedContent | Set-Content -LiteralPath (Join-Path $IExpressWorkRoot "installer.sed") -Encoding Unicode

try {
    $IExpressProcess = Start-Process -FilePath $IExpress -ArgumentList @("/N", "/Q", $IExpressSedPath) -Wait -PassThru -WindowStyle Hidden
    if ($IExpressProcess.ExitCode -ne 0) { throw "IExpress failed with exit code $($IExpressProcess.ExitCode)" }
    $TemporaryOutputExe = Join-Path $IExpressWorkRoot "DynnoCustoms-Setup.exe"
    if (-not (Test-Path -LiteralPath $TemporaryOutputExe)) { throw "IExpress did not create its temporary installer output." }
    Copy-Item -LiteralPath $TemporaryOutputExe -Destination $OutputExe -Force
} finally {
    if (Test-Path -LiteralPath $IExpressWorkRoot) { Remove-Item -LiteralPath $IExpressWorkRoot -Recurse -Force }
}
if (-not (Test-Path -LiteralPath $OutputExe)) { throw "IExpress did not create $OutputExe" }
$InstallerHash = (Get-FileHash -LiteralPath $OutputExe -Algorithm SHA256).Hash.ToLowerInvariant()
Write-Host "Installer: $OutputExe"
Write-Host "Version:   $Version"
Write-Host "SHA256:    $InstallerHash"
[pscustomobject]@{ InstallerPath = $OutputExe; Version = $Version; Sha256 = $InstallerHash; PayloadZip = $PayloadZip }
