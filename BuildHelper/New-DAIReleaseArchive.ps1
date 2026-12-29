[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?$')]
    [string]$Version,

    [Parameter(Mandatory)]
    [ValidateSet('11-Win32', '12-Win32', '12-Win64', '13-Win32', '13-Win64')]
    [string[]]$Target,

    [string]$BuildRoot = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Build'),
    [string]$OutputPath,
    [switch]$Force
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Build.Registration.ps1')
. (Join-Path $PSScriptRoot 'Build.Release.ps1')
$projectRoot = Split-Path -Parent $PSScriptRoot

if (-not $OutputPath) { $OutputPath = Join-Path $projectRoot "dist\DAI-$Version.zip" }
$archivePath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath)
$files = [ordered]@{
    'Register-DAI.cmd' = Join-Path $projectRoot 'Register-DAI.cmd'
    'Installation.md' = Join-Path $projectRoot 'docs\Release-Installation.md'
    'LICENSE.md' = Join-Path $projectRoot 'LICENSE.md'
    'DelphiRegisterHelper.exe' = Join-Path $PSScriptRoot 'DelphiRegisterHelper.exe'
    'DelphiCompileHelper-ReadMe.md' = Join-Path $PSScriptRoot 'DelphiCompileHelper-ReadMe.md'
}
Assert-TargetBinary -Path $files['DelphiRegisterHelper.exe'] -TargetPlatform Win32 -IsPackage $false
foreach ($item in $Target) {
    $delphiVersion, $platform = $item -split '-', 2
    $platform = if ($platform -ieq 'Win64') { 'Win64' } else { 'Win32' }
    $platformDirectory = Join-Path $BuildRoot "_$platform"
    $packageName = "DAI$($packageSuffix[$delphiVersion]).bpl"
    $package = Join-Path $platformDirectory $packageName
    Assert-TargetBinary -Path $package -TargetPlatform $platform -IsPackage $true
    $files["$platform/$packageName"] = $package

    $bridgeEntry = "$platform/DAI.McpBridge.exe"
    if (-not $files.Contains($bridgeEntry)) {
        $bridge = Join-Path $platformDirectory 'DAI.McpBridge.exe'
        Assert-TargetBinary -Path $bridge -TargetPlatform $platform -IsPackage $false
        $files[$bridgeEntry] = $bridge
    }
}

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$archiveDirectory = [IO.Path]::GetDirectoryName($archivePath)
[void][IO.Directory]::CreateDirectory($archiveDirectory)
$temporaryPath = Join-Path $archiveDirectory ('.dai-release-' + [Guid]::NewGuid().ToString('N') + '.tmp')
$stream = [IO.File]::Open($temporaryPath, 'CreateNew', 'ReadWrite', 'None')
try {
    try {
        $archive = [IO.Compression.ZipArchive]::new($stream, 'Create', $true)
        try {
            foreach ($entry in $files.GetEnumerator()) {
                [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
                    $archive, $entry.Value, $entry.Key, 'Optimal'
                )
            }
        }
        finally { $archive.Dispose() }
    }
    finally { $stream.Dispose() }
    # Keep an earlier ZIP intact until the replacement is complete.
    if ($Force -and [IO.File]::Exists($archivePath)) {
        [IO.File]::Replace($temporaryPath, $archivePath, [NullString]::Value)
    }
    else { [IO.File]::Move($temporaryPath, $archivePath) }
}
finally {
    if ([IO.File]::Exists($temporaryPath)) { [IO.File]::Delete($temporaryPath) }
}

Write-Output $archivePath
