param(
    [Parameter(Mandatory = $true)]
    [string]$ExtractedInstallerRoot,
    [string]$WorkingRoot = "",
    [string]$OperatorPackPath = "",
    [string]$ReferencePackPath = "",
    [string]$ReferenceReport = ""
)

$ErrorActionPreference = "Stop"
if ([bool]$ReferenceReport -ne [bool]$ReferencePackPath) { throw 'Supply both reference pack and reference report.' }
if ($ReferenceReport -and -not $OperatorPackPath) { throw 'Supply an eligible operator pack separately for the review flow.' }
if (-not $WorkingRoot) {
    $RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $WorkingRoot = Join-Path $RepoRoot (".tmp\installer-e2e-" + [Guid]::NewGuid().ToString("N"))
}
$WorkingRoot = [System.IO.Path]::GetFullPath($WorkingRoot)
$ExtractedInstallerRoot = (Resolve-Path -LiteralPath $ExtractedInstallerRoot).Path
$InstallRoot = Join-Path $WorkingRoot "Dynno Customs"
$IsolatedAppData = Join-Path $WorkingRoot "appdata"
$IsolatedLocalAppData = Join-Path $WorkingRoot "localappdata"
$DataRoot = Join-Path $IsolatedAppData "DynnoCustoms\desktop"
$BackupRoot = Join-Path $IsolatedAppData "DynnoCustoms\backups"
$PowerShellExe = Join-Path $env:WINDIR "System32\WindowsPowerShell\v1.0\powershell.exe"
$OldAppData = $env:APPDATA
$OldLocalAppData = $env:LOCALAPPDATA
$LauncherProcesses = @()

function Wait-ForHealth([int]$TimeoutSeconds = 90, $LauncherProcess = $null, [string]$LauncherErrorPath = "") {
    $Deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    while ((Get-Date) -lt $Deadline) {
        try { return Invoke-RestMethod -Uri "http://127.0.0.1:8100/api/health" -TimeoutSec 3 }
        catch {
            if ($LauncherProcess -and $LauncherProcess.HasExited) {
                $LauncherError = if ($LauncherErrorPath -and (Test-Path -LiteralPath $LauncherErrorPath)) { Get-Content -LiteralPath $LauncherErrorPath -Raw } else { "no launcher error output" }
                throw "Installed launcher exited before health check (code $($LauncherProcess.ExitCode)): $LauncherError"
            }
            Start-Sleep -Milliseconds 750
        }
    }
    throw "Installed backend did not become healthy within $TimeoutSeconds seconds."
}

function Start-TestApp {
    $StartScript = Join-Path $InstallRoot "runtime\start-installed.ps1"
    $EscapedStartScript = $StartScript.Replace("'", "''")
    $EscapedDataRoot = $DataRoot.Replace("'", "''")
    $Command = "& '$EscapedStartScript' -DataRoot '$EscapedDataRoot' -NoOpen -NoDialog -TimeoutSeconds 90"
    $EncodedCommand = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($Command))
    $LauncherOut = Join-Path $WorkingRoot ("launcher-$([Guid]::NewGuid().ToString('N')).out.log")
    $LauncherError = Join-Path $WorkingRoot ("launcher-$([Guid]::NewGuid().ToString('N')).err.log")
    $Process = Start-Process -FilePath $PowerShellExe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -EncodedCommand $EncodedCommand" -RedirectStandardOutput $LauncherOut -RedirectStandardError $LauncherError -WindowStyle Hidden -PassThru
    $script:LauncherProcesses += $Process
    $HealthResult = Wait-ForHealth -LauncherProcess $Process -LauncherErrorPath $LauncherError
    if (-not $Process.WaitForExit(100000)) { throw "Launcher did not finish initialization." }
    if ($Process.ExitCode -ne 0) { throw "Launcher failed: $(Get-Content -LiteralPath $LauncherError -Raw)" }
    return $HealthResult
}

function Stop-TestApp {
    & (Join-Path $InstallRoot "runtime\stop-installed.ps1") -DataRoot $DataRoot
    foreach ($Process in $script:LauncherProcesses) {
        if (-not $Process.HasExited) { $Process.WaitForExit(15000) | Out-Null }
    }
}

function New-SmokePdf([string]$Path) {
    # ASCII fixture with a real cross-reference table; no Python or PDF tools needed.
    $Stream = 'BT /F1 22 Tf 40 700 Td (COMMERCIAL INVOICE INV-002) Tj ET'
    $Objects = @(
        '<< /Type /Catalog /Pages 2 0 R >>',
        '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
        '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 5 0 R >> >> /Contents 4 0 R >>',
        "<< /Length $($Stream.Length) >>`nstream`n$Stream`nendstream",
        '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>'
    )
    $Pdf = "%PDF-1.4`n"
    $Offsets = @()
    for ($Index = 0; $Index -lt $Objects.Count; $Index++) {
        $Offsets += $Pdf.Length
        $Pdf += "$($Index + 1) 0 obj`n$($Objects[$Index])`nendobj`n"
    }
    $Xref = $Pdf.Length
    $Pdf += "xref`n0 6`n0000000000 65535 f `n"
    foreach ($Offset in $Offsets) { $Pdf += $Offset.ToString('D10') + " 00000 n `n" }
    $Pdf += "trailer`n<< /Size 6 /Root 1 0 R >>`nstartxref`n$Xref`n%%EOF`n"
    [IO.File]::WriteAllBytes($Path, [Text.Encoding]::ASCII.GetBytes($Pdf))
}

try {
    if (Get-NetTCPConnection -LocalPort 8100 -State Listen -ErrorAction SilentlyContinue) {
        throw "Port 8100 is already in use. Stop the existing app before running the isolated test."
    }
    $env:APPDATA = $IsolatedAppData
    $env:LOCALAPPDATA = $IsolatedLocalAppData
    New-Item -ItemType Directory -Path $WorkingRoot, $IsolatedAppData, $IsolatedLocalAppData -Force | Out-Null

    & (Join-Path $ExtractedInstallerRoot "install.ps1") -InstallRoot $InstallRoot -DataRoot $DataRoot -Silent -NoLaunch -NoShortcuts -NoRegistry | Out-Null
    $Health = Start-TestApp
    $WebRoot = Invoke-WebRequest -Uri "http://127.0.0.1:8100/" -UseBasicParsing -TimeoutSec 10
    $RootStatus = $WebRoot.StatusCode
    $assetMatches = [regex]::Matches([string]$WebRoot.Content, '(?:src|href)="(/assets/[A-Za-z0-9._-]+\.(?:js|css))"')
    if ($assetMatches.Count -lt 2) { throw 'Installed HTML is missing desktop frontend assets.' }
    foreach ($asset in $assetMatches) {
        $assetResponse = Invoke-WebRequest -Uri ("http://127.0.0.1:8100" + $asset.Groups[1].Value) -UseBasicParsing -TimeoutSec 10
        if ($assetResponse.StatusCode -ne 200 -or $assetResponse.Headers['Content-Type'] -match 'text/html') {
            throw 'Frontend asset did not resolve from the installed backend.'
        }
    }
    $SchemaStatus = (Invoke-WebRequest -Uri "http://127.0.0.1:8100/api/schemas" -UseBasicParsing -TimeoutSec 10).StatusCode

    $Credentials = @{ email = "installer-smoke@example.invalid"; password = [guid]::NewGuid().ToString("N") }
    $Registration = Invoke-RestMethod -Uri "http://127.0.0.1:8100/api/auth/register" -Method Post -ContentType "application/json" -Body (@{ email = $Credentials.email; password = $Credentials.password; full_name = "Installer Smoke" } | ConvertTo-Json)
    $Login = Invoke-RestMethod -Uri "http://127.0.0.1:8100/api/auth/login" -Method Post -ContentType "application/json" -Body ($Credentials | ConvertTo-Json)
    $Headers = @{ Authorization = "Bearer $($Login.access_token)" }

    Add-Type -AssemblyName System.Drawing
    $ImagePath = Join-Path $WorkingRoot "invoice-smoke.png"
    $Bitmap = New-Object System.Drawing.Bitmap 1000, 240
    $Graphics = [System.Drawing.Graphics]::FromImage($Bitmap)
    try {
        $Graphics.Clear([System.Drawing.Color]::White)
        $Font = New-Object System.Drawing.Font("Arial", 34)
        try { $Graphics.DrawString("COMMERCIAL INVOICE INV-001", $Font, [System.Drawing.Brushes]::Black, 35, 70) }
        finally { $Font.Dispose() }
        $Bitmap.Save($ImagePath, [System.Drawing.Imaging.ImageFormat]::Png)
    } finally {
        $Graphics.Dispose()
        $Bitmap.Dispose()
    }
    $Validation = Invoke-RestMethod -Uri "http://127.0.0.1:8100/api/validation-runs" -Method Post -Headers $Headers -Form @{ files = Get-Item -LiteralPath $ImagePath }
    if ($Validation.summary.total_rules -ne 27) { throw "Unexpected validation rule count: $($Validation.summary.total_rules)" }
    $Ocr = Invoke-RestMethod -Uri "http://127.0.0.1:8100/api/document-packs/$($Validation.pack_id)/ocr-results" -Headers $Headers
    if ($Ocr.items.Count -ne 1 -or $Ocr.items[0].status -ne "completed" -or $Ocr.items[0].raw_text -notmatch "COMMERCIAL INVOICE INV-001") {
        throw "Bundled OCR did not recognize the test invoice: $($Ocr | ConvertTo-Json -Depth 8)"
    }
    $PdfPath = Join-Path $WorkingRoot 'invoice-smoke.pdf'
    New-SmokePdf $PdfPath
    $PdfValidation = Invoke-RestMethod -Uri 'http://127.0.0.1:8100/api/validation-runs' -Method Post -Headers $Headers -Form @{ files = Get-Item -LiteralPath $PdfPath }
    $PdfOcr = Invoke-RestMethod -Uri "http://127.0.0.1:8100/api/document-packs/$($PdfValidation.pack_id)/ocr-results" -Headers $Headers
    if ($PdfOcr.items.Count -ne 1 -or $PdfOcr.items[0].status -ne 'completed' -or ($PdfOcr.items[0].pages.text -join ' ') -notmatch 'COMMERCIAL INVOICE INV-002') {
        throw "Bundled PDF rendering and OCR failed: $($PdfOcr | ConvertTo-Json -Depth 8)"
    }

    if ($Validation.coverage.fully_checked -or $Validation.coverage.skipped -lt 1) { throw 'Incomplete invoice was shown as fully checked.' }
    $AiStatus = Invoke-RestMethod -Uri "http://127.0.0.1:8100/api/validation-runs/$($Validation.pack_id)/rules/R002/explanation" -Method Post -Headers $Headers -ContentType 'application/json' -Body (@{ report_id = $Validation.report.report_id } | ConvertTo-Json)
    if ($AiStatus.status -ne 'disabled') { throw 'AI must remain disabled in the pilot.' }
    $BrokenPath = Join-Path $WorkingRoot 'broken-smoke.pdf'
    [IO.File]::WriteAllText($BrokenPath, '%PDF-1.4 invalid smoke fixture')
    $BrokenRun = Invoke-RestMethod -Uri 'http://127.0.0.1:8100/api/validation-runs' -Method Post -Headers $Headers -Form @{ files = Get-Item -LiteralPath $BrokenPath }
    if ($BrokenRun.coverage.fully_checked -or 'technical_error' -notin $BrokenRun.coverage.processing_issues.kind) { throw 'Broken PDF did not expose a distinct processing failure.' }
    $OperatorRun = $null
    if ($OperatorPackPath) {
        $OperatorFiles = @(Get-ChildItem -LiteralPath $OperatorPackPath -File | Where-Object { $_.Extension -in @('.pdf', '.png', '.jpg', '.jpeg') })
        $OperatorRun = Invoke-RestMethod -Uri 'http://127.0.0.1:8100/api/validation-runs' -Method Post -Headers $Headers -Form @{ files = $OperatorFiles }
        if ($ReferenceReport) {
            # The regression pack may have blocking errors; do not confirm it.
            $files = @(Get-ChildItem -LiteralPath $ReferencePackPath -File | Where-Object Extension -in @('.pdf','.png','.jpg','.jpeg'))
            $sample = Invoke-RestMethod -Uri 'http://127.0.0.1:8100/api/validation-runs' -Method Post -Headers $Headers -Form @{files=$files}
            $reference = Get-Content -LiteralPath $ReferenceReport -Raw | ConvertFrom-Json
            if ($sample.documents.Count -ne $reference.documents.Count) { throw 'Packaged document count differs from source run.' }
            foreach ($doc in $reference.documents) {
                $actual = @($sample.documents | Where-Object source_file_name -eq $doc.source_file_name)
                if ($actual.Count -ne 1 -or $actual[0].document_type -ne $doc.document_type) { throw 'Packaged document identification differs.' }
                foreach ($key in @('contract_no','incoterms','container_no','gross_weight_kg','packages_quantity','empty_package_weight_kg','pallet_weight_kg','manufacture_date','expiry_date')) {
                    if ($actual[0].fields.$key.value -ne $doc.fields.$key.value) { throw "Packaged field differs from source run: $key" }
                }
            }
            if ($sample.report.results.Count -ne $reference.report.results.Count) { throw 'Packaged rule count differs.' }
            foreach ($rule in $reference.report.results) {
                $actual = @($sample.report.results | Where-Object rule_code -eq $rule.rule_code)
                if ($actual.Count -ne 1 -or $actual[0].status -ne $rule.status -or $actual[0].reason_kind -ne $rule.reason_kind) {
                    throw "Packaged result differs from source run: $($rule.rule_code)"
                }
            }
        }
        $Invoice = $OperatorRun.documents | Where-Object { $_.document_type -eq 'invoice' -and $_.fields.invoice_no } | Select-Object -First 1
        if (-not $Invoice) { throw 'Operator fixture has no extracted invoice number.' }
        $OriginalInvoiceNo = $Invoice.fields.invoice_no.value
        $OverrideUri = "http://127.0.0.1:8100/api/validation-runs/$($OperatorRun.pack_id)/documents/$($Invoice.document_id)/fields/invoice_no/override"
        $Edited = Invoke-RestMethod -Uri $OverrideUri -Method Put -Headers $Headers -ContentType 'application/json' -Body (@{ value = 'SMOKE-TEMPORARY-EDIT'; reason = 'Isolated operator workflow test' } | ConvertTo-Json)
        if (-not $Edited.has_pending_changes) { throw 'Field edit did not require revalidation.' }
        $ConfirmUri = "http://127.0.0.1:8100/api/validation-runs/$($OperatorRun.pack_id)/confirm"
        try {
            Invoke-RestMethod -Uri $ConfirmUri -Method Post -Headers $Headers -ContentType 'application/json' -Body '{"status":"confirmed_with_exceptions","comment":"Should be blocked before revalidation"}' | Out-Null
            throw 'Pending changes were incorrectly confirmed.'
        } catch {
            if ([int]$_.Exception.Response.StatusCode -ne 409) { throw }
        }
        Invoke-RestMethod -Uri $OverrideUri -Method Put -Headers $Headers -ContentType 'application/json' -Body (@{ value = $OriginalInvoiceNo; reason = 'Restored original source value after temporary smoke edit' } | ConvertTo-Json) | Out-Null
        $OperatorRun = Invoke-RestMethod -Uri "http://127.0.0.1:8100/api/validation-runs/$($OperatorRun.pack_id)/revalidate" -Method Post -Headers $Headers
        if ($OperatorRun.has_pending_changes) { throw 'Revalidation did not clear pending state.' }
        $OperatorRun = Invoke-RestMethod -Uri $ConfirmUri -Method Post -Headers $Headers -ContentType 'application/json' -Body '{"status":"confirmed_with_exceptions","comment":"Smoke test only: known skipped rules retained; no claim of complete validation"}'
        if ($OperatorRun.review_status -ne 'confirmed_with_exceptions') { throw 'Operator confirmation failed.' }
        if ($OperatorRun.coverage.fully_checked) { throw 'Confirmation hid skipped checks.' }
    }

    $StateBeforeRepeat = Get-Content -LiteralPath (Join-Path $DataRoot "launcher\desktop-state.json") -Raw | ConvertFrom-Json
    $SecondLauncher = Start-TestApp
    $StateAfterRepeat = Get-Content -LiteralPath (Join-Path $DataRoot "launcher\desktop-state.json") -Raw | ConvertFrom-Json
    if ($StateBeforeRepeat.backend_pid -ne $StateAfterRepeat.backend_pid) { throw "Repeated launch replaced the running backend." }
    Stop-TestApp

    & (Join-Path $ExtractedInstallerRoot "install.ps1") -InstallRoot $InstallRoot -DataRoot $DataRoot -Silent -NoLaunch -NoShortcuts -NoRegistry | Out-Null
    $BackupFiles = @(Get-ChildItem -LiteralPath $BackupRoot -Filter "dynno-data-*.zip" -File -ErrorAction SilentlyContinue)
    if ($BackupFiles.Count -lt 1) { throw "Upgrade did not create a verified data backup." }
    $HealthAfterUpgrade = Start-TestApp
    $LoginAfterUpgrade = Invoke-RestMethod -Uri "http://127.0.0.1:8100/api/auth/login" -Method Post -ContentType "application/json" -Body ($Credentials | ConvertTo-Json)
    $RestoredRun = Invoke-RestMethod -Uri "http://127.0.0.1:8100/api/validation-runs/$($Validation.pack_id)" -Headers @{ Authorization = "Bearer $($LoginAfterUpgrade.access_token)" }
    if ($RestoredRun.run_id -ne $Validation.run_id) { throw "Validation run was not preserved across upgrade." }
    if ($OperatorRun) {
        $PersistedOperatorRun = Invoke-RestMethod -Uri "http://127.0.0.1:8100/api/validation-runs/$($OperatorRun.pack_id)" -Headers @{ Authorization = "Bearer $($LoginAfterUpgrade.access_token)" }
        $History = Invoke-RestMethod -Uri 'http://127.0.0.1:8100/api/validation-runs' -Headers @{ Authorization = "Bearer $($LoginAfterUpgrade.access_token)" }
        if ($PersistedOperatorRun.review_status -ne 'confirmed_with_exceptions' -or $PersistedOperatorRun.field_overrides.Count -ne 1 -or $OperatorRun.run_id -notin $History.items.run_id) { throw 'Operator review/history was not preserved after restart.' }
    }
    $DiagnosticsPath = & (Join-Path $InstallRoot "runtime\diagnostics.ps1") -DataRoot $DataRoot -NoOpen
    Stop-TestApp

    & (Join-Path $InstallRoot 'runtime\restore-backup.ps1') -BackupPath $BackupFiles[0].FullName -DataRoot $DataRoot -BackupRoot $BackupRoot -NoPrompt | Out-Null
    $HealthAfterRestore = Start-TestApp
    $LoginAfterRestore = Invoke-RestMethod -Uri "http://127.0.0.1:8100/api/auth/login" -Method Post -ContentType "application/json" -Body ($Credentials | ConvertTo-Json)
    $RunAfterRestore = Invoke-RestMethod -Uri "http://127.0.0.1:8100/api/validation-runs/$($Validation.pack_id)" -Headers @{ Authorization = "Bearer $($LoginAfterRestore.access_token)" }
    if ($RunAfterRestore.run_id -ne $Validation.run_id) { throw 'Validation run was not preserved after backup restore.' }
    Stop-TestApp

    . (Join-Path $InstallRoot 'runtime\paths.ps1')
    $TesseractCommandPath = Get-OcrCompatiblePath (Join-Path $InstallRoot 'tesseract\tesseract.exe')
    $TessdataRuntimePath = Get-OcrCompatiblePath (Join-Path $InstallRoot 'tesseract\tessdata')
    $PreviousTessdataPrefix = $env:TESSDATA_PREFIX
    $env:TESSDATA_PREFIX = $TessdataRuntimePath
    try { $TesseractLanguages = (& $TesseractCommandPath --list-langs 2>&1) -join " | " }
    finally { $env:TESSDATA_PREFIX = $PreviousTessdataPrefix }
    [ordered]@{
        version = (Get-Content -LiteralPath (Join-Path $InstallRoot "version.txt") -Raw).Trim()
        initial_health = $Health.status
        post_upgrade_health = $HealthAfterUpgrade.status
        post_restore_health = $HealthAfterRestore.status
        operator_review = if ($OperatorRun) { $PersistedOperatorRun.review_status } else { 'not_tested' }
        source_report_comparison = if ($sample -and $ReferenceReport) { 'passed' } else { 'not_tested' }
        ai_status = $AiStatus.status
        broken_pdf_status = $BrokenRun.coverage.processing_issues[0].kind
        frontend_status = $RootStatus
        schemas_status = $SchemaStatus
        account_role = $Registration.user.role
        login_email = $LoginAfterUpgrade.user.email
        validation_status = $Validation.status
        validation_rules = $Validation.summary.total_rules
        ocr_text = $Ocr.items[0].raw_text
        pdf_ocr_text = $PdfOcr.items[0].pages.text -join ' '
        persisted_run_id = $RestoredRun.run_id
        backups = $BackupFiles.Count
        diagnostics = [string]$DiagnosticsPath
        tesseract_languages = $TesseractLanguages
        sqlite_exists = Test-Path -LiteralPath (Join-Path $DataRoot "data\dynno.sqlite")
        working_root = $WorkingRoot
    } | ConvertTo-Json -Depth 5 | Tee-Object -FilePath (Join-Path $WorkingRoot 'smoke-result.json')
} finally {
    try {
        if (Test-Path -LiteralPath (Join-Path $InstallRoot "runtime\stop-installed.ps1")) { Stop-TestApp }
    } catch {}
    $env:APPDATA = $OldAppData
    $env:LOCALAPPDATA = $OldLocalAppData
}
