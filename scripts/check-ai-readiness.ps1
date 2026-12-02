param([string]$AiPackDir = "")

$ErrorActionPreference = "Stop"
if (-not $AiPackDir) {
    $AiPackDir = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'DynnoCustoms\ai'
}
$AiPackDir = [IO.Path]::GetFullPath($AiPackDir)
$DiskProbe = $AiPackDir
while (-not (Test-Path -LiteralPath $DiskProbe)) {
    $Parent = Split-Path -Parent $DiskProbe
    if (-not $Parent -or $Parent -eq $DiskProbe) { throw 'Cannot resolve installation drive.' }
    $DiskProbe = $Parent
}
$Drive = Get-PSDrive -Name (Get-Item -LiteralPath $DiskProbe).PSDrive.Name
$OsInfo = Get-CimInstance Win32_OperatingSystem
$CpuInfo = @(Get-CimInstance Win32_Processor)
$RuntimePath = Join-Path $AiPackDir 'runtime\llama-server.exe'
$ModelDir = Join-Path $AiPackDir 'models'
$ModelFiles = @()
if (Test-Path -LiteralPath $ModelDir) {
    $ModelFiles = @(Get-ChildItem -LiteralPath $ModelDir -Filter '*.gguf' -File |
        Select-Object Name, Length)
}
[ordered]@{
    ai_pack_dir = $AiPackDir
    total_ram_gib = [Math]::Round($OsInfo.TotalVisibleMemorySize / 1MB, 2)
    available_ram_gib = [Math]::Round($OsInfo.FreePhysicalMemory / 1MB, 2)
    free_disk_gib = [Math]::Round($Drive.Free / 1GB, 2)
    cpu = @($CpuInfo | Select-Object Name, NumberOfCores, NumberOfLogicalProcessors)
    runtime_file_present = [bool](Test-Path -LiteralPath $RuntimePath -PathType Leaf)
    model_files = $ModelFiles
    compatibility = 'not_benchmarked'
    note = 'Inventory only. No files downloaded, created or executed. File presence does not verify compatibility or integrity. RAM is a current snapshot.'
} | ConvertTo-Json -Depth 5
