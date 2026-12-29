# Loading this file does not touch the output directory.
Set-StrictMode -Version Latest

function Get-BuildOutputStamp {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    $file = Get-Item -LiteralPath $Path -Force
    if ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw "Ausgabedatei ist eine Verknüpfung: $Path"
    }
    return "$($file.LastWriteTimeUtc.Ticks):$($file.Length)"
}
