[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string]$ProjectDirectory,
    [Parameter(Mandatory)] [AllowEmptyString()] [string]$OutputDirectory
)

$ErrorActionPreference = 'Stop'
# The build event appends \., so a trailing slash cannot escape its closing quote.
if ($OutputDirectory -eq '\.') { $OutputDirectory = '.' }
$directory = [IO.Path]::GetFullPath([IO.Path]::Combine($ProjectDirectory, $OutputDirectory))
$bridge = Join-Path $directory 'DAI.McpBridge.exe'
if (-not (Test-Path -LiteralPath $bridge -PathType Leaf)) { return }

# Build.ps1 uses DelphiCompileHelper, which handles locks and can restore
# the previous output itself. A direct IDE build has no such helper.
if ($env:DAI_HELPER_BUILD -eq '1') { return }
$file = Get-Item -LiteralPath $bridge -Force
if ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) {
    throw "Bridge-Ausgabe ist eine Verknüpfung: $bridge"
}

# Probe without truncating or changing the existing file. If exclusive write
# access works, renaming cannot fix the compiler's output creation failure.
$stream = $null
try {
    $stream = [System.IO.File]::Open($bridge, [System.IO.FileMode]::Open,
        [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
    return
}
catch [System.IO.IOException] { }
catch [System.UnauthorizedAccessException] { }
finally { if ($null -ne $stream) { $stream.Dispose() } }

# Match DelphiCompileHelper's scheme. Never replace a locked backup.
for ($number = 1; $number -le 9999; $number++) {
    $backupName = 'DAI.McpBridge.exe.deleted'
    if ($number -gt 1) { $backupName += $number }
    $backup = Join-Path $directory $backupName
    if (Test-Path -LiteralPath $backup) {
        $existing = Get-Item -LiteralPath $backup -Force
        if ($existing.PSIsContainer -or
            ($existing.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
            continue
        }
        try { Remove-Item -LiteralPath $backup -Force -ErrorAction Stop }
        catch {
            # A previous IDE process may still hold this backup too.
            continue
        }
    }
    Rename-Item -LiteralPath $bridge -NewName $backupName -ErrorAction Stop
    Write-Host "Blockierte Ausgabe umbenannt: $backup"
    return
}
throw "Kein freier Sicherungsname für $bridge."
