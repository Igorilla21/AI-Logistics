function Get-OcrCompatiblePath([string]$Path) {
    if (-not ('DynnoShortPath' -as [type])) {
        Add-Type @'
using System;
using System.Text;
using System.Runtime.InteropServices;
public static class DynnoShortPath {
    [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
    public static extern uint GetShortPathName(string path, StringBuilder buffer, uint size);
}
'@
    }
    $Buffer = New-Object System.Text.StringBuilder 32768
    $Length = [DynnoShortPath]::GetShortPathName($Path, $Buffer, 32768)
    $Result = if ($Length -gt 0 -and $Length -lt 32768) { $Buffer.ToString() } else { $Path }
    if ($Result -match '[^\x00-\x7F]') { throw "Tesseract requires an ASCII-accessible path. Windows short names are unavailable for: $Path" }
    return $Result
}
