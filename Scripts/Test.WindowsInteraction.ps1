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
$executables = @{}

foreach ($currentPlatform in @('Win32', 'Win64')) {
    $outputDirectory = Join-Path $projectRoot "Build\Tests-WindowsInteraction-$currentPlatform"
    $dcuDirectory = $outputDirectory + '-Dcu'
    $compilerName = if ($currentPlatform -eq 'Win64') { 'dcc64.exe' } else { 'dcc32.exe' }
    $compiler = Join-Path $BdsRoot "bin\$compilerName"
    $libraryDirectory = Join-Path $BdsRoot "lib\$currentPlatform\release"
    if (-not (Test-Path -LiteralPath $compiler -PathType Leaf)) {
        throw "Delphi compiler not found: $compiler"
    }
    New-Item -ItemType Directory -Force -Path $outputDirectory, $dcuDirectory | Out-Null
    $compilerArguments = @(
        '-B'
        '-Q'
        '-DDAI_WINDOW_TEST;DAI_WINDOWS_INTERACTION_TEST'
        '-$Q+'
        '-$R+'
        "-E$outputDirectory"
        "-N0$dcuDirectory"
        "-U$sourceDirectory;$libraryDirectory"
        (Join-Path $PSScriptRoot 'Test.WindowsInteraction.dpr')
    )
    & $compiler @compilerArguments
    if ($LASTEXITCODE -ne 0) {
        throw "Windows interaction tests for $currentPlatform did not compile (exit code $LASTEXITCODE)."
    }
    $executables[$currentPlatform] = Join-Path $outputDirectory 'Test.WindowsInteraction.exe'
}
$platforms = if ($Platform -eq 'Both') { @('Win32', 'Win64') } else { @($Platform) }
foreach ($currentPlatform in $platforms) {
    $peerPlatform = if ($currentPlatform -eq 'Win32') { 'Win64' } else { 'Win32' }
    & $executables[$currentPlatform] --peer $executables[$peerPlatform]
    if ($LASTEXITCODE -ne 0) {
        throw "Windows interaction tests for $currentPlatform failed (exit code $LASTEXITCODE)."
    }
}
