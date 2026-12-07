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

$sessionId = (Get-Process -Id $PID).SessionId
$running = Get-CimInstance -ClassName Win32_Process -Filter "Name = 'DAI.McpBridge.exe' AND SessionId = $sessionId" |
    Where-Object { [string]::Equals($_.ExecutablePath, $bridge, [StringComparison]::OrdinalIgnoreCase) }
$processes = @(
    foreach ($candidate in $running) {
        $process = Get-Process -Id $candidate.ProcessId -ErrorAction SilentlyContinue
        if ($null -eq $process -or $process.HasExited) { continue }
        try {
            # Keep the handle to the checked process across the rename and stop.
            $null = $process.Handle
            $timeDifference = $process.StartTime.ToUniversalTime() - $candidate.CreationDate.ToUniversalTime()
            if ($process.SessionId -eq $sessionId -and [Math]::Abs($timeDifference.Ticks) -lt 10) {
                $process
            } else {
                $process.Dispose()
            }
        }
        catch {
            if (-not $process.HasExited) { throw }
            $process.Dispose()
        }
    }
)
if ($processes.Count -eq 0) { return }

try {
    $previous = "$bridge.prebuild"
    foreach ($path in @($bridge, $previous)) {
        if (Test-Path -LiteralPath $path) {
            $file = Get-Item -LiteralPath $path -Force
            if ($file.PSIsContainer -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                throw "Ungueltige Bridge-Ausgabedatei: $path"
            }
        }
    }

    # Take the old image out of the way first. The IDE can reconnect while the
    # compiler is running and would otherwise restart the old broker.
    Move-Item -LiteralPath $bridge -Destination $previous -Force
    foreach ($process in $processes) {
        try {
            if (-not $process.HasExited) {
                Stop-Process -InputObject $process -Force
                if (-not $process.WaitForExit(5000)) { throw "Bridge-PID $($process.Id) wurde nicht beendet." }
            }
        }
        catch {
            if (-not $process.HasExited) { throw }
        }
    }
    Write-Host "DAI-Bridge-Ausgabe freigegeben (Windows-Sitzung $sessionId): $bridge"
}
finally {
    foreach ($process in $processes) { $process.Dispose() }
}
