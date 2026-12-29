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

    [switch]$SkipMissing,

    [switch]$Menu,

    [ValidateSet('B', 'A', 'N', 'R')]
    [string]$Action,

    [Alias('no-pause', '-no-pause')]
    [switch]$NoPause
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$projectRoot = Split-Path -Parent $PSScriptRoot
$projectDirectory = Join-Path $projectRoot 'Projects'
$compileHelper = Join-Path $PSScriptRoot 'DelphiCompileHelper.exe'
$projectFile = Join-Path $projectDirectory 'DAI.dproj'
$bridgeProjectFile = Join-Path $projectDirectory 'DAI.McpBridge.dproj'
. (Join-Path $PSScriptRoot 'Build.Registration.ps1')
. (Join-Path $PSScriptRoot 'Build.Output.ps1')
. (Join-Path $PSScriptRoot 'Build.Release.ps1')

function Assert-BuildInputs {
    if (-not (Test-Path -LiteralPath $projectFile)) {
        throw "DAI.dproj wurde nicht gefunden: $projectFile"
    }
    if (-not (Test-Path -LiteralPath $bridgeProjectFile -PathType Leaf)) {
        throw "DAI.McpBridge.dproj wurde nicht gefunden: $bridgeProjectFile"
    }
    if (-not (Test-Path -LiteralPath $compileHelper -PathType Leaf)) {
        throw "DelphiCompileHelper.exe wurde nicht gefunden: $compileHelper"
    }
}

$releaseTargets = [System.Collections.Generic.List[string]]::new()

function Complete-DAIRelease {
    if ($Configuration -ne 'Release' -or $releaseTargets.Count -eq 0) { return }
    $archive = & (Join-Path $PSScriptRoot 'New-DAIReleaseArchive.ps1') -Version (Get-DAIReleaseVersion) -Target $releaseTargets.ToArray() -Force
    Write-Host "Release-ZIP erstellt: $archive ($($releaseTargets -join ', '))"
}

function Get-InstalledIDEPlatforms {
    param([string]$Version)

    # A compiler alone does not mean that the matching IDE can load a package.
    foreach ($arch in 'x86','x64') {
        $selector = "$($Version):$arch"
        & $compileHelper -IsInstalled $selector -Profile BDS | Out-Host
        switch ($LASTEXITCODE) {
            0 { if ($arch -eq 'x64') { 'Win64' } else { 'Win32' } }
            4 { continue }
            default { throw "DelphiCompileHelper -IsInstalled $selector (BDS): Exitcode $LASTEXITCODE." }
        }
    }
}

function Show-DAIRegistration {
    $registerHelper = Join-Path $PSScriptRoot 'DelphiRegisterHelper.exe'
    if (-not (Test-Path -LiteralPath $registerHelper -PathType Leaf)) {
        throw "DelphiRegisterHelper.exe wurde nicht gefunden: $registerHelper"
    }
    # Include existing packages even for IDEs with only a custom registry profile.
    $files = @(
        foreach ($target in 'Win32','Win64') {
            foreach ($suffix in $packageSuffix.Values) {
                $path = Join-Path $projectRoot "Build\_$target\DAI$suffix.bpl"
                if (Test-Path -LiteralPath $path -PathType Leaf) { '"{0}"' -f $path }
            }
        }
    )
    if ($files.Count -eq 0) { throw 'Keine DAI-Packages gefunden. Bitte zuerst mit B bauen.' }
    Start-Process -FilePath $registerHelper -WorkingDirectory $projectRoot -ArgumentList (@('--') + $files)
}

function Invoke-DAICompiler {
    param([string[]]$CompilerArguments, [string]$OutputFile)

    # DelphiCompileHelper owns locked outputs and rollback. Never retry a
    # failed compiler invocation or rename a file after the helper restored it.
    $previous = Get-BuildOutputStamp -Path $OutputFile
    & $compileHelper @CompilerArguments
    $code = $LASTEXITCODE
    if ($code -ne 0) { throw "Build fehlgeschlagen für $OutputFile (Exitcode $code)." }
    $current = Get-BuildOutputStamp -Path $OutputFile
    if (-not $current -or $current -eq $previous) {
        throw "Der Build hat die erwartete Datei nicht neu erzeugt: $OutputFile"
    }
}

function Invoke-DAIBuild {
    param([string]$Version, [string[]]$IDEPlatforms, [string]$Platform, [bool]$WithRegistration)

    Write-Host "=== Delphi $Version (BDS) ==="
    $helperVersion = if ($idePlatforms -contains 'Win32') { $Version } else { "$($Version):x64" }
    [string[]]$platforms = @(if ($Platform -eq 'IDE') { $idePlatforms } elseif ($Platform -eq 'Both') { 'Win32'; 'Win64' } else { $Platform })
    if ($platforms.Count -eq 0) { throw "Keine IDE in der Delphi-Installation '$BdsRoot' gefunden." }
    if ($Platform -eq 'IDE' -and $idePlatforms -notcontains 'Win64') {
        Write-Host 'Keine 64-Bit-IDE installiert; Win64-Build und Known Packages x64 werden übersprungen.'
    }
    if ($WithRegistration) {
        foreach ($target in $platforms) {
            if ($idePlatforms -notcontains $target) {
                throw "Für $target ist keine passende IDE installiert. Verwende -Platform IDE für die vorhandenen IDE-Architekturen."
            }
        }
    }
    $packagesToRegister = @()

    foreach ($currentPlatform in $platforms) {
        Write-Host "Baue DAI: Configuration=$Configuration Platform=$currentPlatform"
        $binaryOutput = Join-Path $projectRoot "Build\_$currentPlatform"
        $expectedPackage = Join-Path $binaryOutput "DAI$($packageSuffix[$Version]).bpl"

        $buildArguments = @('-Build', $helperVersion, '-NoSyncEnvFiles', '-P', $currentPlatform,
            '-C', $Configuration, '-Profile', 'BDS')
        $packageArguments = $buildArguments + @($projectFile, '/verbosity:minimal')

        Invoke-DAICompiler -CompilerArguments $packageArguments -OutputFile $expectedPackage

        Assert-TargetBinary -Path $expectedPackage -TargetPlatform $currentPlatform -IsPackage $true

        $bridgeFile = Join-Path $binaryOutput 'DAI.McpBridge.exe'
        $bridgeArguments = $buildArguments + @($bridgeProjectFile, '/verbosity:minimal')
        # Native IDE builds use the project event. The helper manages locked
        # binaries and rollback itself, so the event must leave its output alone.
        $previousFlag = $env:DAI_HELPER_BUILD
        try {
            $env:DAI_HELPER_BUILD = '1'
            Invoke-DAICompiler -CompilerArguments $bridgeArguments -OutputFile $bridgeFile
        }
        finally { $env:DAI_HELPER_BUILD = $previousFlag }
        Assert-TargetBinary -Path $bridgeFile -TargetPlatform $currentPlatform -IsPackage $false
        Write-Host "Package $([System.IO.Path]::GetFileName($expectedPackage)) und Bridge als $currentPlatform geprüft."
        # A Win64 cross-build is possible with Delphi 11, but there is no 64-bit IDE for it.
        if ($Version -eq '11' -and $currentPlatform -eq 'Win64') {
            if ($Configuration -eq 'Release') { Write-Warning 'Delphi 11 Win64 ist kein IDE-Ziel und entfällt in der ZIP.' }
        }
        else { $releaseTargets.Add("$Version-$currentPlatform") }
        $packagesToRegister += [pscustomobject]@{ Path = $expectedPackage; Platform = $currentPlatform }
    }

    if ($WithRegistration) {
        # Register only after every requested architecture of this version passed validation.
        foreach ($package in $packagesToRegister) {
            Register-DAIPackage -PackageFile $package.Path -TargetPlatform $package.Platform `
                -DelphiVersion $Version -ProjectRoot $projectRoot -CompileHelper $compileHelper
        }
        Write-Host 'DAI wurde für den aktuellen Benutzer registriert. Die jeweilige IDE zum Laden des Packages neu starten.'
    }

    Write-Host 'DAI wurde erfolgreich gebaut.'
}

function Invoke-DAIMenuAction {
    param([string]$Selection)

    if ($Selection -eq 'R') {
        Show-DAIRegistration
        return
    }
    Assert-BuildInputs
    $failed = @()
    $found = $false
    # Ascending for All: the unversioned bridge is built last by the newest IDE.
    $versions = @($packageSuffix.Keys)
    if ($Selection -eq 'N') { [array]::Reverse($versions) }
    foreach ($version in $versions) {
        try {
            $targets = @(Get-InstalledIDEPlatforms $version)
            if ($targets.Count -eq 0) {
                Write-Host "Delphi $version ist im Profil BDS nicht installiert und wird übersprungen."
                continue
            }
            $found = $true
            Invoke-DAIBuild -Version $version -IDEPlatforms $targets -Platform IDE -WithRegistration ($Selection -ne 'B')
        }
        catch {
            if ($Selection -eq 'N') { throw }
            $failed += $version
            Write-Warning "Delphi $($version): $($_.Exception.Message)"
        }
        if ($Selection -eq 'N') { break }
    }
    if ($failed.Count) { throw "Fehler bei Delphi $($failed -join ', ')." }
    if (-not $found) { throw 'Keine passende Delphi-IDE im Profil BDS gefunden.' }
    Complete-DAIRelease
}

function Read-DAIAction {
    Write-Host ''
    if ($Configuration -eq 'Release') { Write-Host 'B, A und N erstellen die ZIP mit den Packages dieses Durchlaufs.' }
    Write-Host 'B) Build All'
    Write-Host 'A) Build All and Register (BDS)'
    Write-Host 'N) Build Newest and Register (BDS)'
    Write-Host 'R) Register (DelphiRegisterHelper, alle Profile)'
    $choices = 'BANR'
    & "$env:SystemRoot\System32\choice.exe" /C $choices /N /M 'Auswahl [B/A/N/R]?' | Out-Host
    $code = $LASTEXITCODE
    if ($code -lt 1 -or $code -gt $choices.Length) { throw 'Auswahl abgebrochen.' }
    return $choices.Substring($code - 1, 1)
}

if ($Menu -or $Action) {
    foreach ($key in 'Platform','BdsRoot','DelphiVersion','Register','SkipMissing') {
        if ($PSBoundParameters.ContainsKey($key)) { throw "-$key ist nur für Einzelbuilds vorgesehen." }
    }
    # Preserve the old unattended invocation of Build+Register.cmd.
    if (-not $Action -and $NoPause) { $Action = 'A' }
    try {
        if (-not $Action) { $Action = Read-DAIAction }
        Invoke-DAIMenuAction $Action
    }
    finally {
        if ($Menu -and -not $NoPause -and $Action -ne 'R') { pause }
    }
    return
}

Assert-BuildInputs
# Keep explicit root selection for existing PowerShell callers.
$explicitRoot = $PSBoundParameters.ContainsKey('BdsRoot') -or -not $DelphiVersion
if (-not $DelphiVersion) {
    if ([string]::IsNullOrWhiteSpace($BdsRoot)) {
        $BdsRoot = 'C:\Program Files (x86)\Embarcadero\Studio\37.0'
    }
    $installation = Get-DelphiInstallation -BdsRoot $BdsRoot
    if ($null -eq $installation) {
        throw "Für BdsRoot '$BdsRoot' wurde keine registrierte Delphi-11/12/13-Installation gefunden. Verwende -DelphiVersion."
    }
    $DelphiVersion = $installation.DelphiVersion
}
if ($explicitRoot) {
    $defaultInstallation = Get-DelphiInstallation -DelphiVersion $DelphiVersion
    if (-not $defaultInstallation -or $defaultInstallation.RootDir -ine (Get-NormalizedBuildPath $BdsRoot)) {
        throw "BdsRoot '$BdsRoot' passt nicht zur Standardinstallation von Delphi $DelphiVersion."
    }
}
$idePlatforms = @(Get-InstalledIDEPlatforms $DelphiVersion)
if (-not $idePlatforms.Count) {
    if ($SkipMissing -and -not $explicitRoot) {
        Write-Host "Delphi $DelphiVersion ist im Profil BDS nicht installiert und wird übersprungen."
        return
    }
    throw "Delphi $DelphiVersion ist im Profil BDS nicht installiert."
}
Invoke-DAIBuild -Version $DelphiVersion -IDEPlatforms $idePlatforms -Platform $Platform -WithRegistration $Register.IsPresent
Complete-DAIRelease
