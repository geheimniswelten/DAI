[CmdletBinding()]
param(
    [ValidateSet('Debug', 'Release')]
    [string]$Configuration = 'Release',

    [ValidateSet('Win32', 'Win64', 'Both', 'IDE')]
    [string]$Platform = 'Win32',

    [string]$BdsRoot = $env:BDS,

    [ValidateSet('11', '12', '13')]
    [string]$DelphiVersion,

    [switch]$Register,

    [switch]$SkipMissing
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Get-PackageSnapshot {
    param([string]$Directory)

    $snapshot = @{}
    if (Test-Path -LiteralPath $Directory -PathType Container) {
        foreach ($file in Get-ChildItem -LiteralPath $Directory -File) {
            if ($file.Name -match '^DAI[0-9]+\.bpl$') {
                $snapshot[$file.FullName] = "$($file.LastWriteTimeUtc.Ticks):$($file.Length)"
            }
        }
    }
    return $snapshot
}

$projectRoot = Split-Path -Parent $PSScriptRoot
$projectDirectory = Join-Path $projectRoot 'Projects'
$compileHelper = Join-Path $PSScriptRoot 'DelphiCompileHelper.exe'
$projectFile = Join-Path $projectDirectory 'DAI.dproj'
$bridgeProjectFile = Join-Path $projectDirectory 'DAI.McpBridge.dproj'
. (Join-Path $PSScriptRoot 'Build.Registration.ps1')
. (Join-Path $PSScriptRoot 'Build.Output.ps1')

if (-not (Test-Path -LiteralPath $projectFile)) {
    throw "DAI.dproj wurde nicht gefunden: $projectFile"
}
if (-not (Test-Path -LiteralPath $bridgeProjectFile -PathType Leaf)) {
    throw "DAI.McpBridge.dproj wurde nicht gefunden: $bridgeProjectFile"
}

$installation = $null
if ($DelphiVersion) {
    # A selected version must never inherit another compiler's BDS environment.
    $requestedRoot = if ($PSBoundParameters.ContainsKey('BdsRoot')) { $BdsRoot } else { '' }
    $installation = Get-DelphiInstallation -DelphiVersion $DelphiVersion -BdsRoot $requestedRoot
    if ($null -eq $installation) {
        $message = "Delphi $DelphiVersion (BDS $(Get-BdsVersion $DelphiVersion)) ist nicht installiert"
        if ($requestedRoot) { $message += " oder passt nicht zum BdsRoot '$requestedRoot'" }
        if ($SkipMissing -and -not $requestedRoot) {
            Write-Host "$message; Build und Registrierung werden übersprungen."
            return
        }
        throw "$message."
    }
    $BdsRoot = $installation.RootDir
}
else {
    if ([string]::IsNullOrWhiteSpace($BdsRoot)) {
        $BdsRoot = 'C:\Program Files (x86)\Embarcadero\Studio\37.0'
    }
    $installation = Get-DelphiInstallation -BdsRoot $BdsRoot
    if ($null -eq $installation) {
        throw "Für BdsRoot '$BdsRoot' wurde keine registrierte Delphi-11/12/13-Installation gefunden. Verwende -DelphiVersion."
    }
    $BdsRoot = $installation.RootDir
}

# The helper selects the default installation for the requested Delphi version.
$defaultInstallation = Get-DelphiInstallation -DelphiVersion $installation.DelphiVersion
if ($defaultInstallation.RootDir -ine $BdsRoot) {
    throw "DelphiCompileHelper kann für Delphi $($installation.DelphiVersion) nur die Standardinstallation auswählen: $($defaultInstallation.RootDir)"
}
$helperVersion = $installation.DelphiVersion
if (-not $installation.App) { $helperVersion += ':x64' }
if (-not (Test-Path -LiteralPath $compileHelper -PathType Leaf)) {
    throw "DelphiCompileHelper.exe wurde nicht gefunden: $compileHelper"
}

[string[]]$idePlatforms = @(if ($null -ne $installation) { Get-IDEPlatforms -Installation $installation })
[string[]]$platforms = @(if ($Platform -eq 'IDE') { $idePlatforms } elseif ($Platform -eq 'Both') { 'Win32'; 'Win64' } else { $Platform })
if ($platforms.Count -eq 0) { throw "Keine IDE in der Delphi-Installation '$BdsRoot' gefunden." }
if ($Platform -eq 'IDE' -and $idePlatforms -notcontains 'Win64') {
    Write-Host 'Keine 64-Bit-IDE installiert; Win64-Build und Known Packages x64 werden übersprungen.'
}
if ($Register) {
    foreach ($target in $platforms) {
        if ($idePlatforms -notcontains $target) {
            throw "Für $target ist keine passende IDE installiert. Verwende -Platform IDE für die vorhandenen IDE-Architekturen."
        }
    }
}
# Check all tools before starting any build or registration.
foreach ($target in $platforms) {
    $compilerName = if ($target -eq 'Win64') { 'dcc64.exe' } else { 'dcc32.exe' }
    $compiler = Join-Path $BdsRoot "bin\$compilerName"
    if (-not (Test-Path -LiteralPath $compiler -PathType Leaf)) { throw "Compiler fehlt: $compiler" }
}
$packagesToRegister = @()

foreach ($currentPlatform in $platforms) {
    Write-Host "Baue DAI: Configuration=$Configuration Platform=$currentPlatform"
    $binaryOutput = Join-Path $projectRoot "Build\_$currentPlatform"
    $previousPackages = Get-PackageSnapshot -Directory $binaryOutput

    $buildArguments = @('-Build', $helperVersion, '-NoSyncEnvFiles', '-P', $currentPlatform,
        '-C', $Configuration)
    $sdkLibrary = Join-Path $BdsRoot "lib\$currentPlatform\release"
    $packageArguments = $buildArguments + @($projectFile, "/p:DCC_UnitSearchPath=$sdkLibrary", '/verbosity:minimal')

    $buildLines = [System.Collections.Generic.List[string]]::new()
    & $compileHelper @packageArguments | ForEach-Object {
        $line = $_.ToString()
        $buildLines.Add($line)
        Write-Host $line
    }
    $buildExitCode = $LASTEXITCODE
    if ($buildExitCode -ne 0) {
        $failedOutput = Get-PackageOutputFailurePath -OutputLines $buildLines.ToArray() `
            -ProjectDirectory $projectDirectory -OutputDirectory $binaryOutput
        $renamedPackage = $null
        if ($failedOutput) {
            try {
                $renamedPackage = Move-BlockedPackageOutput -Path $failedOutput -OutputDirectory $binaryOutput
            }
            catch { Write-Warning "Blockierte BPL konnte nicht umbenannt werden: $($_.Exception.Message)" }
        }
        if ($renamedPackage) {
            # The moved package must not count as a successful fresh build.
            $previousPackages = Get-PackageSnapshot -Directory $binaryOutput
            Write-Host "Wiederhole den DAI-Build für $currentPlatform einmal."
            & $compileHelper @packageArguments
            $buildExitCode = $LASTEXITCODE
        }
        if ($buildExitCode -ne 0) {
            $backupMessage = if ($renamedPackage) { " Die bisherige BPL liegt unter '$renamedPackage'." } else { '' }
            throw "Der DAI-Build für $currentPlatform ist mit Exitcode $buildExitCode fehlgeschlagen.$backupMessage"
        }
    }

    # LIBSUFFIX AUTO is resolved by the compiler. Accept only its current output,
    # never an older unsuffixed BPL or an unchanged build from another compiler.
    $currentPackages = Get-PackageSnapshot -Directory $binaryOutput
    $builtPackages = @($currentPackages.Keys | Where-Object {
        -not $previousPackages.ContainsKey($_) -or $previousPackages[$_] -ne $currentPackages[$_]
    })
    if ($builtPackages.Count -ne 1) {
        throw "Der Build muss genau eine versionierte DAI-BPL neu schreiben; gefunden: $($builtPackages.Count)."
    }
    $packageFile = $builtPackages[0]
    Assert-TargetBinary -Path $packageFile -TargetPlatform $currentPlatform -IsPackage $true

    $bridgeDcu = Join-Path $projectRoot "Build\$currentPlatform-$Configuration-BridgeDcu"
    New-Item -ItemType Directory -Path $binaryOutput, $bridgeDcu -Force | Out-Null
    # The helper runs in the project directory. Relative paths also avoid comma
    # separators in MSBuild property values for checkouts such as this one.
    $bridgeArguments = $buildArguments + @($bridgeProjectFile, "/p:DCC_ExeOutput=..\Build\_$currentPlatform",
        "/p:DCC_DcuOutput=..\Build\$currentPlatform-$Configuration-BridgeDcu",
        "/p:DCC_UnitSearchPath=$sdkLibrary", '/verbosity:minimal')
    & $compileHelper @bridgeArguments
    if ($LASTEXITCODE -ne 0) {
        throw "Der Delphi-MCP-Bridge-Build für $currentPlatform ist mit Exitcode $LASTEXITCODE fehlgeschlagen."
    }

    Assert-TargetBinary -Path (Join-Path $binaryOutput 'DAI.McpBridge.exe') -TargetPlatform $currentPlatform -IsPackage $false
    Write-Host "Package $([System.IO.Path]::GetFileName($packageFile)) und Bridge als $currentPlatform geprüft."
    $packagesToRegister += [pscustomobject]@{ Path = $packageFile; Platform = $currentPlatform }
}

if ($Register) {
    # No registry writes until all requested packages and bridges passed validation.
    foreach ($package in $packagesToRegister) {
        Register-DAIPackage -PackageFile $package.Path -TargetPlatform $package.Platform `
            -DelphiVersion $installation.DelphiVersion -ProjectRoot $projectRoot -CompileHelper $compileHelper
    }
    Write-Host 'DAI wurde für den aktuellen Benutzer registriert. Die jeweilige IDE zum Laden des Packages neu starten.'
}

Write-Host 'DAI wurde erfolgreich gebaut.'
