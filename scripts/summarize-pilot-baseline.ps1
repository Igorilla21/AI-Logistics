param(
    [Parameter(Mandatory = $true)][string[]]$WorkDirectories,
    [Parameter(Mandatory = $true)][string]$OutputPath,
    [datetime]$EvaluationDate = (Get-Date)
)
$ErrorActionPreference = 'Stop'
$CriticalFields = @('seller_name','shipper_name','manufacturer_name','buyer_name','consignee_name','invoice_no','invoice_date','contract_no','contract_date','container_no','bl_no','bl_date','gross_weight_kg','net_weight_kg','packages_quantity','batch_no','manufacture_date','expiry_date','currency','total_amount','incoterms')
$Packs = foreach ($WorkDirectory in $WorkDirectories) {
    $Directory = (Resolve-Path -LiteralPath $WorkDirectory).Path
    $Baseline = Get-Content -LiteralPath (Join-Path $Directory 'baseline.json') -Raw | ConvertFrom-Json
    $Report = Get-Content -LiteralPath (Join-Path $Directory 'report.json') -Raw | ConvertFrom-Json
    [ordered]@{
        pack = $Baseline.pack
        seconds = $Baseline.seconds
        summary = $Report.summary
        status = $Report.status
        accuracy = 'not_established_no_ground_truth'
        source_report = $Baseline.report
        source_ocr = $Baseline.ocr
        rules_not_passed = @($Report.report.results | Where-Object status -ne 'passed' | Select-Object rule_code,status,severity,message,observed_values)
        documents = @($Report.documents | ForEach-Object {
            $Document = $_
            $Fields = [ordered]@{}
            foreach ($Key in $CriticalFields) {
                $Property = $Document.fields.PSObject.Properties[$Key]
                if ($Property) { $Fields[$Key] = $Property.Value }
            }
            [ordered]@{ file = $Document.source_file_name; type = $Document.document_type; pages = $Document.pages; extracted_critical_fields = $Fields; line_items = $Document.line_items }
        })
        processing_issues = $Report.coverage.processing_issues
    }
}
$AbsoluteOutput = [IO.Path]::GetFullPath($OutputPath)
New-Item -ItemType Directory -Path (Split-Path $AbsoluteOutput -Parent) -Force | Out-Null
[ordered]@{ evaluation_date = $EvaluationDate.ToString('yyyy-MM-dd'); notes = 'Local real OCR; times include orchestration and app-context restart, not isolated benchmarks. No expert ground truth. These are extracted values, not verified document facts.'; packs = @($Packs) } |
    ConvertTo-Json -Depth 30 | Set-Content -LiteralPath $AbsoluteOutput -Encoding UTF8
Write-Output $AbsoluteOutput
