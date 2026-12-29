[CmdletBinding()]
param(
    [ValidateSet('Win32', 'Win64', 'Both')]
    [string]$Platform = 'Both',
    [string]$BdsRoot = $env:BDS
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
if ([string]::IsNullOrWhiteSpace($BdsRoot)) {
    $BdsRoot = 'C:\Program Files (x86)\Embarcadero\Studio\37.0'
}
$projectRoot = Split-Path -Parent $PSScriptRoot
$sourceDirectory = Join-Path $projectRoot 'Source'
$stubDirectory = Join-Path $PSScriptRoot 'EditorContextTests'
# Share the path-only settings double. Do not query real IDE settings when testing tab guards.
$settingsDirectory = Join-Path $PSScriptRoot 'DirectorySearchTests'
$platforms = if ($Platform -eq 'Both') { @('Win32', 'Win64') } else { @($Platform) }
foreach ($currentPlatform in $platforms) {
    $outputDirectory = Join-Path $projectRoot "Build\Tests-EditorContext-$currentPlatform"
    $dcuDirectory = ($outputDirectory + '-Dcu')
    $compilerName = if ($currentPlatform -eq 'Win64') { 'dcc64.exe' } else { 'dcc32.exe' }
    $compiler = Join-Path $BdsRoot "bin\$compilerName"
    $libraryDirectory = Join-Path $BdsRoot "lib\$currentPlatform\release"
    New-Item -ItemType Directory -Force -Path $outputDirectory, $dcuDirectory | Out-Null
    # Production parser/service with read-only synthetic SDK readers/views; no IDE or debuggee changes.
    $compilerArguments = @(
        '-B', '-Q', '-$B+', '-$Q+', '-$R+'
        "-E$outputDirectory"
        "-N0$dcuDirectory"
        "-U$stubDirectory;$settingsDirectory;$sourceDirectory;$libraryDirectory"
    )
    foreach ($testName in @('Test.EditorContext', 'Test.EditorContextBlocks')) {
        & $compiler @compilerArguments (Join-Path $PSScriptRoot "$testName.dpr")
        if ($LASTEXITCODE -ne 0) {
            throw "$testName compilation failed for $currentPlatform ($LASTEXITCODE)."
        }
        & (Join-Path $outputDirectory "$testName.exe")
        if ($LASTEXITCODE -ne 0) {
            throw "$testName failed for $currentPlatform ($LASTEXITCODE)."
        }
    }
}


