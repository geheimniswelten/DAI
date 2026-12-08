[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

# All installation files and registry keys below are fixtures. This test never
# writes to the real Delphi registry and does not invoke a Delphi compiler.
$repositoryDirectory = Split-Path -Parent $PSScriptRoot
$buildHelperDirectory = Join-Path $repositoryDirectory 'BuildHelper'
$projectSourceDirectory = Join-Path $repositoryDirectory 'Projects'
. (Join-Path $buildHelperDirectory 'Build.Registration.ps1')

class BuildRegistrationTestKey {
    [string] $SubKey
    [hashtable] $Values
    [System.Collections.Generic.List[object]] $Changes
    [bool] $Disposed

    BuildRegistrationTestKey([string] $subKey, [hashtable] $values,
                             [System.Collections.Generic.List[object]] $changes) {
        $this.SubKey = $subKey
        $this.Values = $values
        $this.Changes = $changes
    }

    [string[]] GetValueNames() {
        return [string[]] @($this.Values.Keys)
    }

    [object] GetValue([string] $name) {
        return $this.Values[$name]
    }

    [object] GetValue([string] $name, [object] $defaultValue) {
        if ($this.Values.ContainsKey($name)) { return $this.Values[$name] }
        return $defaultValue
    }

    [object] GetValue([string] $name, [object] $defaultValue,
                      [Microsoft.Win32.RegistryValueOptions] $options) {
        if ($this.Values.ContainsKey($name)) { return $this.Values[$name] }
        return $defaultValue
    }

    [Microsoft.Win32.RegistryValueKind] GetValueKind([string] $name) {
        return [Microsoft.Win32.RegistryValueKind]::String
    }

    [void] SetValue([string] $name, [object] $value,
                    [Microsoft.Win32.RegistryValueKind] $kind) {
        $this.Values[$name] = $value
        $this.Changes.Add([pscustomobject] @{ Operation = 'Set'; SubKey = $this.SubKey;
                Name = $name; Value = $value; Kind = $kind })
    }

    [void] DeleteValue([string] $name) {
        $this.DeleteValue($name, $true)
    }

    [void] DeleteValue([string] $name, [bool] $throwOnMissingValue) {
        if (-not $this.Values.ContainsKey($name)) {
            if ($throwOnMissingValue) { throw "Fixture value not found: $name" }
            return
        }
        $this.Values.Remove($name)
        $this.Changes.Add([pscustomobject] @{ Operation = 'Delete'; SubKey = $this.SubKey;
                Name = $name })
    }

    [void] Dispose() { $this.Disposed = $true }
    [void] Close() { $this.Disposed = $true }
}

$script:CheckCount = 0
function Assert-Test {
    param([bool] $Condition, [string] $Message)
    if (-not $Condition) { throw "Test failed: $Message" }
    $script:CheckCount++
}

function New-TestBinary {
    param([string] $Path, [string] $Platform = 'Win32', [switch] $Package)
    [System.IO.Directory]::CreateDirectory((Split-Path -Parent $Path)) | Out-Null
    $bytes = New-Object byte[] 512
    [BitConverter]::GetBytes([uint16] 0x5A4D).CopyTo($bytes, 0)
    [BitConverter]::GetBytes([uint32] 128).CopyTo($bytes, 60)
    [BitConverter]::GetBytes([uint32] 0x00004550).CopyTo($bytes, 128)
    $machine = if ($Platform -eq 'Win64') { 0x8664 } else { 0x014C }
    [BitConverter]::GetBytes([uint16] $machine).CopyTo($bytes, 132)
    $characteristics = if ($Package) { 0x2000 } else { 0 }
    [BitConverter]::GetBytes([uint16] $characteristics).CopyTo($bytes, 150)
    $magic = if ($Platform -eq 'Win64') { 0x020B } else { 0x010B }
    [BitConverter]::GetBytes([uint16] $magic).CopyTo($bytes, 152)
    [System.IO.File]::WriteAllBytes($Path, $bytes)
}

function New-TestInstallation {
    param([string] $Name, [switch] $Win64)
    $root = Join-Path $script:FixtureRoot $Name
    $app = Join-Path $root 'bin\bds.exe'
    $appX64 = Join-Path $root 'bin64\bds.exe'
    New-TestBinary -Path $app
    New-TestBinary -Path (Join-Path $root 'bin\dcc32.exe')
    New-TestBinary -Path (Join-Path $root 'bin\dcc64.exe') -Platform Win64
    [System.IO.File]::WriteAllText((Join-Path $root 'bin\rsvars.bat'), '@exit /b 0')
    if ($Win64) { New-TestBinary -Path $appX64 -Platform Win64 }
    return [pscustomobject] @{ RootDir = $root; App = $app; AppX64 = $appX64 }
}

function Read-FixtureRegistrationArguments {
    param([object[]] $Arguments)
    if ($Arguments.Count -ne 8 -or $Arguments[0] -ne '-Register' -or
        $Arguments[1] -ne '-Versions' -or $Arguments[2] -notin @('11','12','13') -or
        $Arguments[3] -ne '-Profiles' -or $Arguments[4] -ne 'BDS' -or
        $Arguments[5] -ne '-P' -or $Arguments[6] -notin @('Win32','Win64') -or
        -not [IO.Path]::IsPathRooted($Arguments[7])) {
        throw 'Expected an explicit helper registration for a package, Delphi version, profile and architecture.'
    }
    [pscustomobject] @{ Path=$Arguments[7]; Platform=$Arguments[6]; BdsVersion=(Get-BdsVersion $Arguments[2]) }
}

function Invoke-BuildRegistrationFixtureRegistry {
    param([object[]] $Arguments)
    $registration = Read-FixtureRegistrationArguments $Arguments
    $suffix = if ($registration.Platform -eq 'Win64') { ' x64' } else { '' }
    $profileKey = "Software\Embarcadero\BDS\$($registration.BdsVersion)"
    $known = Open-BdsUserRegistryKey -SubKey "$profileKey\Known Packages$suffix" -Writable
    try {
        $baseName = Split-Path -Leaf $registration.Path
        if (@($known.GetValueNames() | Where-Object {
            $_ -ine $registration.Path -and (Split-Path -Leaf $_) -ieq $baseName
        }).Count -gt 0) {
            $global:LASTEXITCODE = 2
            return
        }
        $known.SetValue($registration.Path, 'DelphiAI (DAI)', [Microsoft.Win32.RegistryValueKind]::String)
    }
    finally { $known.Dispose() }
    $disabled = Open-BdsUserRegistryKey -SubKey "$profileKey\Disabled Packages$suffix"
    if ($null -ne $disabled) {
        try { $disabled.DeleteValue($registration.Path, $false) }
        finally { $disabled.Dispose() }
    }
    $global:LASTEXITCODE = 0
}

function Get-ProjectBuildProperty {
    param([xml] $Project, [string] $Name)
    $node = $Project.SelectSingleNode(
        "/*[local-name()='Project']/*[local-name()='PropertyGroup']/*[local-name()='$Name']")
    if ($null -eq $node) { throw "Missing $Name project property." }
    return $node.InnerText
}

function Invoke-BuildRegistrationFixtureCompiler {
    param([object[]] $Arguments)
    $state = $global:DAIBuildRegistrationFixture
    $global:LASTEXITCODE = 0
    if ($Arguments[0] -eq '-Register') {
        $registration = Read-FixtureRegistrationArguments $Arguments
        if ($state.Commands.Count -lt $state.ExpectedBuildCommands) {
            throw 'The package must only register after all builds have finished.'
        }
        if ($state.Mode -eq 'registration-failure') { $global:LASTEXITCODE = 44; return }
        $state.Registrations.Add($registration)
        return
    }

    if ($Arguments.Count -ne 9 -or $Arguments[0] -ne '-Build' -or
        $Arguments[1] -ne $state.Version -or $Arguments[2] -ne '-NoSyncEnvFiles' -or
        $Arguments[3] -ne '-P' -or $Arguments[4] -notin @('Win32','Win64') -or
        $Arguments[5] -ne '-C' -or $Arguments[6] -ne $state.Configuration -or
        $Arguments[8] -ne '/verbosity:minimal') {
        throw 'Expected a full helper build with the selected Delphi version, platform and configuration and no DCC overrides.'
    }
    $platform = $Arguments[4]
    $project = Split-Path -Leaf $Arguments[7]
    [xml] $projectSettings = Get-Content -LiteralPath $Arguments[7] -Raw
    $outputProperty = if ($project -eq 'DAI.dproj') { 'DCC_BplOutput' } else { 'DCC_ExeOutput' }
    $relativeOutput = (Get-ProjectBuildProperty -Project $projectSettings -Name $outputProperty).
        Replace('$(Platform)', $platform).Replace('$(Config)', $state.Configuration)
    $projectDirectory = Split-Path -Parent $Arguments[7]
    $output = [IO.Path]::GetFullPath((Join-Path $projectDirectory $relativeOutput))
    $state.Commands.Add([pscustomobject]@{ Project=$project; Arguments=$Arguments })
    if ($project -eq 'DAI.dproj') {
        $state.PackageAttempts++
        if ($state.Mode -eq 'syntax-failure-with-lock') {
            Write-Output '[dcc32 Error] E2003 Undeclared identifier: Broken'
            $global:LASTEXITCODE = 41
            return
        }
        if ($state.Mode -in @('locked-output-retry', 'rename-blocked', 'retry-failure')) {
            if ($state.PackageAttempts -eq 1) {
                $packagePath = Join-Path $relativeOutput "DAI$($state.PackageSuffix).bpl"
                Write-Output "[dcc32 Fatal Error] F2039 Could not create output file '$packagePath'"
                $global:LASTEXITCODE = 41
                return
            }
            if ($state.Mode -eq 'retry-failure') {
                Write-Output '[dcc32 Error] E2003 Undeclared identifier: BrokenAfterRename'
                $global:LASTEXITCODE = 43
                return
            }
        }
        if ($state.Mode -eq 'package-failure') { $global:LASTEXITCODE = 41; return }
        if ($state.Mode -eq 'stale-package') { return }
        $binaryPlatform = if ($state.Mode -eq 'wrong-package-architecture') { 'Win64' } else { $platform }
        New-TestBinary -Path (Join-Path $output "DAI$($state.PackageSuffix).bpl") -Platform $binaryPlatform -Package
    }
    elseif ($project -eq 'DAI.McpBridge.dproj') {
        if ($state.Mode -eq 'bridge-failure' -or
            ($state.Mode -eq 'second-bridge-failure' -and $platform -eq 'Win64')) {
            $global:LASTEXITCODE = 42
            return
        }
        $binaryPlatform = if ($state.Mode -eq 'wrong-bridge-architecture') { 'Win64' } else { $platform }
        New-TestBinary -Path (Join-Path $output 'DAI.McpBridge.exe') -Platform $binaryPlatform
    }
    else { throw 'Unexpected build project in fixture.' }
}

function Test-BuildPipeline {
    param([string] $Mode, [string] $Version = '13', [string] $Platform = 'IDE',
          [bool] $Register = $true, [bool] $ExpectFailure = $false,
          [string] $Configuration = 'Release',
          [int] $ExpectedRegistrations = 0, [int] $ExpectedCommands = 0,
          [switch] $SkipMissing, [string] $BdsRoot = '')

    $fixtureProject = Join-Path $script:FixtureRoot ('Pipeline with spaces-' + $Mode)
    $fixtureBuildHelper = Join-Path $fixtureProject 'BuildHelper'
    [System.IO.Directory]::CreateDirectory($fixtureBuildHelper) | Out-Null
    $fixtureProjects = Join-Path $fixtureProject 'Projects'
    [System.IO.Directory]::CreateDirectory($fixtureProjects) | Out-Null
    Copy-Item -LiteralPath (Join-Path $buildHelperDirectory 'Build.ps1') -Destination (Join-Path $fixtureBuildHelper 'Build.ps1')
    Copy-Item -LiteralPath (Join-Path $buildHelperDirectory 'Build.Output.ps1') -Destination (Join-Path $fixtureBuildHelper 'Build.Output.ps1')
    $fixtureHelper = Join-Path $fixtureBuildHelper 'DelphiCompileHelper.exe'
    New-TestBinary -Path $fixtureHelper
    New-Item -Path Function: -Name $fixtureHelper -Value { Invoke-BuildRegistrationFixtureCompiler -Arguments $args } | Out-Null
    Copy-Item -LiteralPath (Join-Path $projectSourceDirectory 'DAI.dproj') -Destination $fixtureProjects
    if ($Mode -ne 'missing-bridge-project') {
        Copy-Item -LiteralPath (Join-Path $projectSourceDirectory 'DAI.McpBridge.dproj') -Destination $fixtureProjects
    }
    $helperPath = (Join-Path $buildHelperDirectory 'Build.Registration.ps1').Replace("'", "''")
    $mockHelpers = @'
. '__HELPER_PATH__'
function Get-BdsRegistryValues {
    param([string] $BdsVersion)
    if ($global:DAIBuildRegistrationFixture.RegistryRows.ContainsKey($BdsVersion)) {
        return $global:DAIBuildRegistrationFixture.RegistryRows[$BdsVersion]
    }
}
function Open-BdsUserRegistryKey {
    param([string] $SubKey, [switch] $Writable)
    if ($Writable) { throw 'Real registry access is forbidden in this fixture.' }
    return $null
}
'@
    [System.IO.File]::WriteAllText((Join-Path $fixtureBuildHelper 'Build.Registration.ps1'),
                                  $mockHelpers.Replace('__HELPER_PATH__', $helperPath))
    $suffix = if ($Version -eq '11') { '280' } elseif ($Version -eq '12') { '290' } else { '370' }
    $global:DAIBuildRegistrationFixture = [pscustomobject] @{
        Mode = $Mode; Configuration = $Configuration;
        Version = $Version;
        ExpectedBuildCommands = $ExpectedCommands;
        PackageSuffix = $suffix; PackageAttempts = 0;
        RegistryRows = $script:RegistryRows;
        Commands = [System.Collections.Generic.List[object]]::new();
        Registrations = [System.Collections.Generic.List[object]]::new()
    }
    if ($Mode -eq 'stale-package') {
        New-TestBinary -Path (Join-Path $fixtureProject "Build\_Win32\DAI$suffix.bpl") -Package
    }
    $lockedPackagePath = Join-Path $fixtureProject "Build\_Win32\DAI$suffix.bpl"
    $packageLock = $null
    if ($Mode -in @('locked-output-retry', 'syntax-failure-with-lock', 'rename-blocked', 'retry-failure')) {
        New-TestBinary -Path $lockedPackagePath -Package
        $shareMode = if ($Mode -eq 'rename-blocked') { [System.IO.FileShare]::Read }
            else { [System.IO.FileShare]::Read -bor [System.IO.FileShare]::Delete }
        $packageLock = [System.IO.File]::Open($lockedPackagePath, [System.IO.FileMode]::Open,
            [System.IO.FileAccess]::Read, $shareMode)
    }
    $arguments = @{ DelphiVersion = $Version; Platform = $Platform; Configuration = $Configuration;
        Register = $Register; SkipMissing = $SkipMissing.IsPresent }
    if ($BdsRoot) { $arguments.BdsRoot = $BdsRoot }
    $failed = $false
    try {
        try { & (Join-Path $fixtureBuildHelper 'Build.ps1') @arguments | Out-Null }
        catch { $failed = $true }
    }
    finally { if ($null -ne $packageLock) { $packageLock.Dispose() } }
    Assert-Test ($failed -eq $ExpectFailure) "Pipeline '$Mode' has the expected success/failure status."
    Assert-Test ($global:DAIBuildRegistrationFixture.Commands.Count -eq $ExpectedCommands) "Pipeline '$Mode' invokes only the expected build commands."
    Assert-Test ($global:DAIBuildRegistrationFixture.Registrations.Count -eq $ExpectedRegistrations) "Pipeline '$Mode' performs only the expected registration writes."
    for ($commandIndex = 0; $commandIndex -lt $global:DAIBuildRegistrationFixture.Commands.Count; $commandIndex++) {
        $buildCommand = $global:DAIBuildRegistrationFixture.Commands[$commandIndex]
        Assert-Test (($buildCommand.Arguments -join ' ') -notmatch '\btaskkill\b') "Pipeline '$Mode' delegates bridge stopping to its project event."
        if ($buildCommand.Project -eq 'DAI.McpBridge.dproj') {
            Assert-Test ($commandIndex -gt 0 -and
                $global:DAIBuildRegistrationFixture.Commands[$commandIndex - 1].Project -eq 'DAI.dproj') "Pipeline '$Mode' builds the package before starting the bridge build."
        }
    }
    foreach ($registration in $global:DAIBuildRegistrationFixture.Registrations) {
        Assert-Test ($registration.BdsVersion -eq (Get-BdsVersion $Version)) "Pipeline '$Mode' registers the correct IDE version."
        $expectedOutput = Join-Path $fixtureProject "Build\_$($registration.Platform)\DAI$suffix.bpl"
        Assert-Test ($registration.Path -eq $expectedOutput) "Pipeline '$Mode' registers the shared platform output."
    }
    if ($Mode -in @('locked-output-retry', 'retry-failure')) {
        Assert-Test (Test-Path -LiteralPath "$lockedPackagePath.deleted") "Pipeline '$Mode' preserves the renamed old package."
        Assert-Test ($global:DAIBuildRegistrationFixture.PackageAttempts -eq 2) "Pipeline '$Mode' retries the package build exactly once."
        Assert-Test ((Test-Path -LiteralPath $lockedPackagePath) -eq ($Mode -eq 'locked-output-retry')) "Pipeline '$Mode' has only the expected replacement output."
    }
    if ($Mode -in @('syntax-failure-with-lock', 'rename-blocked')) {
        Assert-Test (Test-Path -LiteralPath $lockedPackagePath) "Pipeline '$Mode' keeps the original package."
        Assert-Test (-not (Test-Path -LiteralPath "$lockedPackagePath.deleted")) "Pipeline '$Mode' does not create a renamed backup."
        Assert-Test ($global:DAIBuildRegistrationFixture.PackageAttempts -eq 1) "Pipeline '$Mode' does not retry the compiler."
    }
}

$originalRegistryReader = ${function:Get-BdsRegistryValues}
$originalRegistryOpener = ${function:Open-BdsUserRegistryKey}
$originalBdsEnvironment = $env:BDS
$originalLastExitCode = Get-Variable -Name LASTEXITCODE -Scope Global -ErrorAction SilentlyContinue
$originalFixtureVariable = Get-Variable -Name DAIBuildRegistrationFixture -Scope Global -ErrorAction SilentlyContinue
$script:FixtureRoot = Join-Path ([System.IO.Path]::GetTempPath()) (
    'DAI-BuildRegistration-' + [guid]::NewGuid().ToString('N'))
$script:RegistryRows = @{}
$script:RegistryKeys = @{}
$script:OpenedKeys = [System.Collections.Generic.List[object]]::new()
$script:RegistryChanges = [System.Collections.Generic.List[object]]::new()

function Get-BdsRegistryValues {
    param([string] $BdsVersion)
    if ($script:RegistryRows.ContainsKey($BdsVersion)) {
        return $script:RegistryRows[$BdsVersion]
    }
    return @()
}

function Open-BdsUserRegistryKey {
    param([string] $SubKey, [switch] $Writable)
    if (-not $script:RegistryKeys.ContainsKey($SubKey)) {
        if (-not $Writable) { return $null }
        $script:RegistryKeys[$SubKey] = @{}
    }
    $key = [BuildRegistrationTestKey]::new($SubKey, $script:RegistryKeys[$SubKey],
                                          $script:RegistryChanges)
    $script:OpenedKeys.Add($key)
    return $key
}

try {
    [System.IO.Directory]::CreateDirectory($script:FixtureRoot) | Out-Null
    Assert-Test ((Get-BdsVersion -DelphiVersion 11) -eq '22.0') 'Delphi 11 uses IDE 22.0.'
    Assert-Test ((Get-BdsVersion -DelphiVersion 12) -eq '23.0') 'Delphi 12 uses IDE 23.0.'
    Assert-Test ((Get-BdsVersion -DelphiVersion 13) -eq '37.0') 'Delphi 13 uses IDE 37.0.'

    $delphi11 = New-TestInstallation -Name 'Delphi11'
    $delphi13 = New-TestInstallation -Name 'Delphi13' -Win64
    $script:RegistryRows['22.0'] = @($delphi11)
    $script:RegistryRows['37.0'] = @($delphi13)
    $env:BDS = $delphi13.RootDir

    $installation11 = Get-DelphiInstallation -DelphiVersion 11
    Assert-Test ($installation11.RootDir -eq $delphi11.RootDir) 'Requested Delphi version overrides inherited BDS.'
    Assert-Test ($installation11.BdsVersion -eq '22.0') 'Installation carries the IDE registry version.'
    Assert-Test ((Get-DelphiInstallation -DelphiVersion 12) -eq $null) 'Unavailable Delphi 12 has no installation.'
    $installation13 = Get-DelphiInstallation -DelphiVersion 13
    Assert-Test ($installation13.RootDir -eq $delphi13.RootDir) 'Delphi 13 resolves its own installation.'
    Assert-Test ((@(Get-IDEPlatforms -Installation $installation11) -join ',') -eq 'Win32') 'Delphi 11 has only a Win32 IDE.'
    Assert-Test ((@(Get-IDEPlatforms -Installation $installation13) -join ',') -eq 'Win32,Win64') 'Delphi 13 has both IDE architectures.'
    $withoutWin32 = [pscustomobject] @{ RootDir = $delphi13.RootDir;
        App = (Join-Path $script:FixtureRoot 'missing-bds.exe'); AppX64 = $delphi13.AppX64 }
    Assert-Test ((@(Get-IDEPlatforms -Installation $withoutWin32) -join ',') -eq 'Win64') 'IDE architecture detection checks actual executable files.'

    $explicit = Get-DelphiInstallation -DelphiVersion 11 -BdsRoot ($delphi11.RootDir + '\')
    Assert-Test ($explicit.BdsVersion -eq '22.0') 'Explicit root tolerates a trailing separator.'
    Assert-Test ((Get-DelphiInstallation -DelphiVersion 11 -BdsRoot $delphi13.RootDir) -eq $null) 'An explicit root for a different requested version is rejected.'
    New-TestBinary -Path $delphi11.AppX64 -Platform Win64
    $script:RegistryRows['22.0'] = @([pscustomobject] @{ RootDir = $delphi11.RootDir;
        App = $delphi11.App; AppX64 = '' })
    $installation11 = Get-DelphiInstallation -DelphiVersion 11
    Assert-Test ((@(Get-IDEPlatforms -Installation $installation11) -join ',') -eq 'Win32') 'dcc64 and a bin64 executable do not identify an installed x64 IDE without App x64.'
    $staleInstallationRoot = Join-Path $script:FixtureRoot 'StaleDelphi13'
    [System.IO.Directory]::CreateDirectory($staleInstallationRoot) | Out-Null
    $staleInstallation = [pscustomobject] @{ RootDir = $staleInstallationRoot; App = ''; AppX64 = '' }
    $script:RegistryRows['37.0'] = @($staleInstallation, $delphi13)
    Assert-Test ((Get-DelphiInstallation -DelphiVersion 13).RootDir -eq $delphi13.RootDir) 'A stale earlier registry record does not hide a working installation.'
    Assert-Test ((Get-DelphiInstallation -DelphiVersion 13 -BdsRoot $staleInstallationRoot) -eq $null) 'A stale existing installation directory without an IDE is unavailable.'

    $project = Join-Path $script:FixtureRoot 'Project with spaces'
    $package32 = Join-Path $project 'Build\_Win32\DAI370.bpl'
    $previousShared32 = Join-Path $project 'Build\Win32\DAI370.bpl'
    $legacyNewOutput32 = Join-Path $project 'Build\_Win32\DAI.bpl'
    $package64 = Join-Path $project 'Build\_Win64\DAI370.bpl'
    $previousShared64 = Join-Path $project 'Build\Win64\DAI370.bpl'
    $stale32 = Join-Path $project 'Build\Win32\Debug\Bpl\DAI370.bpl'
    $staleRelease32 = Join-Path $project 'Build\Win32\Release\Bpl\DAI370.bpl'
    $staleDebug64 = Join-Path $project 'Build\Win64\Debug\Bpl\DAI370.bpl'
    $staleRelease64 = Join-Path $project 'Build\Win64\Release\Bpl\DAI370.bpl'
    $legacyOutput32 = Join-Path $project 'Build\Win32\DAI.bpl'
    $nested32 = Join-Path $project 'Build\Win32\Other\UnrelatedNested370.bpl'
    $legacy32 = Join-Path $project 'Build\Win32\Release\Bpl\DAI.bpl'
    $otherVersion = Join-Path $project 'Build\Win32\Release\Bpl\DAI280.bpl'
    $external = Join-Path $script:FixtureRoot 'OtherProject\Build\Win32\Release\Bpl\OtherDesign370.bpl'
    $otherPackage = Join-Path $project 'Build\Win32\Release\Bpl\Unrelated370.bpl'
    New-TestBinary -Path $package32 -Package
    New-TestBinary -Path $package64 -Platform Win64 -Package

    $known32Path = 'Software\Embarcadero\BDS\37.0\Known Packages'
    $known64Path = 'Software\Embarcadero\BDS\37.0\Known Packages x64'
    $disabled32Path = 'Software\Embarcadero\BDS\37.0\Disabled Packages'
    $disabled64Path = 'Software\Embarcadero\BDS\37.0\Disabled Packages x64'
    $script:RegistryKeys[$known32Path] = @{
        $stale32 = 'previous Debug'; $staleRelease32 = 'previous Release';
        $legacy32 = 'old package'; $legacyOutput32 = 'old shared package';
        $previousShared32 = 'previous shared versioned package'; $legacyNewOutput32 = 'unsuffixed package in new output'
        $nested32 = 'unrelated subdirectory'; $otherVersion = 'Delphi 11';
        $external = 'another project'; $otherPackage = 'unrelated'
    }
    $script:RegistryKeys[$disabled32Path] = @{
        $package32 = 'disabled'; $stale32 = 'disabled'; $staleRelease32 = 'disabled';
        $legacy32 = 'disabled'; $legacyOutput32 = 'disabled'; $nested32 = 'disabled';
        $previousShared32 = 'disabled'; $legacyNewOutput32 = 'disabled'
        $external = 'disabled'; $otherPackage = 'disabled'
    }
    $script:RegistryKeys[$known64Path] = @{
        $external = 'another project'; $staleDebug64 = 'previous Debug'; $staleRelease64 = 'previous Release';
        $previousShared64 = 'previous shared x64 package'
    }
    $script:RegistryKeys[$disabled64Path] = @{
        $package64 = 'disabled'; $external = 'disabled'; $staleDebug64 = 'disabled'; $staleRelease64 = 'disabled';
        $previousShared64 = 'disabled'
    }

    $registryHelper = Join-Path $script:FixtureRoot 'BuildHelper\DelphiCompileHelper.exe'
    New-TestBinary -Path $registryHelper
    New-Item -Path Function: -Name $registryHelper -Value { Invoke-BuildRegistrationFixtureRegistry -Arguments $args } | Out-Null

    Register-DAIPackage -PackageFile $package32 -TargetPlatform Win32 -DelphiVersion 13 -ProjectRoot $project -CompileHelper $registryHelper | Out-Null
    $known32 = $script:RegistryKeys[$known32Path]
    $disabled32 = $script:RegistryKeys[$disabled32Path]
    Assert-Test ($known32.ContainsKey($package32)) 'Win32 registration uses the absolute built package path.'
    Assert-Test ($known32[$package32] -eq 'DelphiAI (DAI)') 'Package registration has its description.'
    Assert-Test (-not $known32.ContainsKey($stale32)) 'Previous Debug registration is removed.'
    Assert-Test (-not $known32.ContainsKey($staleRelease32)) 'Previous Release registration is removed.'
    Assert-Test (-not $known32.ContainsKey($legacyOutput32)) 'Legacy unsuffixed shared-output registration is removed.'
    Assert-Test (-not $known32.ContainsKey($previousShared32) -and -not $disabled32.ContainsKey($previousShared32)) 'Previous Win32 output registration and its disabled state are removed.'
    Assert-Test (-not $known32.ContainsKey($legacyNewOutput32) -and -not $disabled32.ContainsKey($legacyNewOutput32)) 'The current binary directory also owns a legacy unsuffixed package.'
    Assert-Test ($known32.ContainsKey($nested32)) 'An unrelated subdirectory package is preserved.'
    Assert-Test (-not $known32.ContainsKey($legacy32)) 'Legacy unsuffixed registration is removed.'
    Assert-Test ($known32.ContainsKey($otherVersion)) 'Different compiler package is preserved.'
    Assert-Test ($known32.ContainsKey($external)) 'A package from another project is preserved.'
    Assert-Test ($script:RegistryKeys[$known64Path].ContainsKey($staleDebug64)) 'Win32 migration leaves the x64 registration intact.'
    Assert-Test ($known32.ContainsKey($otherPackage)) 'An unrelated package is preserved.'
    Assert-Test (-not $disabled32.ContainsKey($package32)) 'The new package is enabled.'
    Assert-Test (-not $disabled32.ContainsKey($stale32)) 'Stale disabled Debug registration is removed.'
    Assert-Test (-not $disabled32.ContainsKey($staleRelease32)) 'Stale disabled Release registration is removed.'
    Assert-Test (-not $disabled32.ContainsKey($legacyOutput32)) 'Legacy disabled shared-output registration is removed.'
    Assert-Test ($disabled32.ContainsKey($nested32)) 'An unrelated disabled subdirectory entry is preserved.'
    Assert-Test (-not $disabled32.ContainsKey($legacy32)) 'Legacy disabled registration is removed.'
    Assert-Test ($disabled32.ContainsKey($external) -and $disabled32.ContainsKey($otherPackage)) 'Unrelated disabled entries are preserved.'
    Assert-Test (-not $script:RegistryKeys[$known64Path].ContainsKey($package64)) 'Win32 registration does not write the x64 package key.'

    Register-DAIPackage -PackageFile $package64 -TargetPlatform Win64 -DelphiVersion 13 -ProjectRoot $project -CompileHelper $registryHelper | Out-Null
    Assert-Test ($script:RegistryKeys[$known64Path].ContainsKey($package64)) 'Win64 registration uses Known Packages x64.'
    Assert-Test (-not $script:RegistryKeys[$known64Path].ContainsKey($previousShared64) -and -not $script:RegistryKeys[$disabled64Path].ContainsKey($previousShared64)) 'Previous Win64 output registration and its disabled state are removed.'
    Assert-Test (-not $script:RegistryKeys[$disabled64Path].ContainsKey($package64)) 'Win64 registration enables its package.'
    Assert-Test (-not $script:RegistryKeys[$known64Path].ContainsKey($staleDebug64)) 'Win64 migration removes the old Debug registration.'
    Assert-Test (-not $script:RegistryKeys[$known64Path].ContainsKey($staleRelease64)) 'Win64 migration removes the old Release registration.'
    Assert-Test (-not $script:RegistryKeys[$disabled64Path].ContainsKey($staleDebug64)) 'Win64 migration removes the old disabled Debug registration.'
    Assert-Test (-not $script:RegistryKeys[$disabled64Path].ContainsKey($staleRelease64)) 'Win64 migration removes the old disabled Release registration.'
    Assert-Test ($script:RegistryKeys[$known64Path].ContainsKey($external)) 'Unrelated Win64 registrations are preserved.'
    $writes = @($script:RegistryChanges | Where-Object { $_.Operation -eq 'Set' })
    Assert-Test ($writes.Count -eq 2) 'Only the two requested packages are written.'
    Assert-Test (@($writes | Where-Object { $_.Kind -ne [Microsoft.Win32.RegistryValueKind]::String }).Count -eq 0) 'Package descriptions are REG_SZ values.'
    Assert-Test (@($script:OpenedKeys | Where-Object { -not $_.Disposed }).Count -eq 0) 'Registry keys are disposed.'

    $foreignConflict = Join-Path $script:FixtureRoot 'OtherProject\DAI370.bpl'
    $known32[$foreignConflict] = 'foreign registration'
    $known32[$previousShared32] = 'owned registration to preserve on failure'
    $disabled32[$previousShared32] = 'owned disabled state to preserve on failure'
    $conflictRejected = $false
    try {
        Register-DAIPackage -PackageFile $package32 -TargetPlatform Win32 -DelphiVersion 13 -ProjectRoot $project -CompileHelper $registryHelper | Out-Null
    }
    catch {
        if ($_.Exception.Message -notmatch 'Exitcode 2') { throw }
        $conflictRejected = $true
    }
    Assert-Test $conflictRejected 'The helper rejects a different directory with the same package name.'
    Assert-Test ($known32[$foreignConflict] -eq 'foreign registration') 'The foreign registration is not changed.'
    Assert-Test ($known32[$previousShared32] -eq 'owned registration to preserve on failure') 'A failed helper call restores the previous owned path.'
    Assert-Test ($disabled32[$previousShared32] -eq 'owned disabled state to preserve on failure') 'A failed helper call restores the previous disabled state.'

    Test-BuildPipeline -Mode success -ExpectedRegistrations 2 -ExpectedCommands 4
    Test-BuildPipeline -Mode debug-shared-output -Configuration Debug -ExpectedRegistrations 2 -ExpectedCommands 4
    Test-BuildPipeline -Mode no-registration -Register $false -ExpectedCommands 4
    Test-BuildPipeline -Mode missing-version -Version 12 -SkipMissing
    Test-BuildPipeline -Mode explicit-mismatched-root -Version 11 -BdsRoot $delphi13.RootDir -SkipMissing -ExpectFailure $true
    Test-BuildPipeline -Mode missing-bridge-project -ExpectFailure $true
    Test-BuildPipeline -Mode package-failure -ExpectFailure $true -ExpectedCommands 1
    Test-BuildPipeline -Mode bridge-failure -ExpectFailure $true -ExpectedCommands 2
    Test-BuildPipeline -Mode wrong-package-architecture -ExpectFailure $true -ExpectedCommands 1
    Test-BuildPipeline -Mode wrong-bridge-architecture -ExpectFailure $true -ExpectedCommands 2
    Test-BuildPipeline -Mode stale-package -ExpectFailure $true -ExpectedCommands 1
    Test-BuildPipeline -Mode second-bridge-failure -ExpectFailure $true -ExpectedCommands 4
    Test-BuildPipeline -Mode registration-failure -ExpectFailure $true -ExpectedCommands 4
    Test-BuildPipeline -Mode win32-only-ide -Version 11 -ExpectedRegistrations 1 -ExpectedCommands 2
    Test-BuildPipeline -Mode missing-x64-ide -Version 11 -Platform Both -ExpectFailure $true
    Test-BuildPipeline -Mode locked-output-retry -Platform Win32 -ExpectedRegistrations 1 -ExpectedCommands 3
    Test-BuildPipeline -Mode syntax-failure-with-lock -Platform Win32 -ExpectFailure $true -ExpectedCommands 1
    Test-BuildPipeline -Mode rename-blocked -Platform Win32 -ExpectFailure $true -ExpectedCommands 1
    Test-BuildPipeline -Mode retry-failure -Platform Win32 -ExpectFailure $true -ExpectedCommands 2

    [xml] $packageProject = Get-Content -LiteralPath (Join-Path $projectSourceDirectory 'DAI.dproj') -Raw
    [xml] $bridgeProject = Get-Content -LiteralPath (Join-Path $projectSourceDirectory 'DAI.McpBridge.dproj') -Raw
    foreach ($projectSettings in @($packageProject, $bridgeProject)) {
        Assert-Test ((Get-ProjectBuildProperty -Project $projectSettings -Name 'DCC_UnitSearchPath') -eq
            '$(BDS)\lib\$(Platform)\release;$(DCC_UnitSearchPath)') 'The project prepends the selected SDK library directory.'
        Assert-Test ((Get-ProjectBuildProperty -Project $projectSettings -Name 'DCC_DcpOutput') -eq
            '..\Build\$(Platform)') 'The project keeps DCPs in the platform directory.'
    }
    Assert-Test ((Get-ProjectBuildProperty -Project $packageProject -Name 'DCC_BplOutput') -eq
        '..\Build\_$(Platform)') 'The package project directs BPLs to the binary directory.'
    Assert-Test ((Get-ProjectBuildProperty -Project $bridgeProject -Name 'DCC_ExeOutput') -eq
        '..\Build\_$(Platform)') 'The bridge project directs executables to the binary directory.'
    Assert-Test ((Get-ProjectBuildProperty -Project $packageProject -Name 'DCC_DcuOutput') -eq
        '..\Build\$(Platform)-$(Config)-Dcu') 'The package project keeps its own DCUs.'
    Assert-Test ((Get-ProjectBuildProperty -Project $bridgeProject -Name 'DCC_DcuOutput') -eq
        '..\Build\$(Platform)-$(Config)-BridgeDcu') 'The bridge project keeps its own DCUs.'
    $baseCondition = "'" + '$(Base)' + "'!=''"
    $baseBridgeEvents = @($bridgeProject.SelectNodes("//*[local-name()='PreBuildEvent']") |
        Where-Object { $_.ParentNode.GetAttribute('Condition') -eq $baseCondition })
    Assert-Test ($baseBridgeEvents.Count -eq 1) 'The bridge has a native PreBuildEvent in its Base configuration.'
    $bridgeEvent = $baseBridgeEvents[0].InnerText
    Assert-Test ($bridgeEvent.Contains('$(MSBuildProjectDirectory)\..\BuildHelper\Build.StopBridge.ps1') -and
        $bridgeEvent.Contains('$(DCC_ExeOutput)')) 'The IDE event runs the cleanup helper for the actual native compiler output.'

    # Parse the executable scripts with the same Windows PowerShell grammar used
    # by BUILD+REGISTER.cmd; helper tests above exercise their mutable behavior.
    foreach ($scriptPath in @((Join-Path $buildHelperDirectory 'Build.Registration.ps1'),
                              (Join-Path $buildHelperDirectory 'Build.Output.ps1'),
                              (Join-Path $buildHelperDirectory 'Build.StopBridge.ps1'),
                              (Join-Path $buildHelperDirectory 'Build.ps1'))) {
        $tokens = $null
        $parseErrors = $null
        [System.Management.Automation.Language.Parser]::ParseFile($scriptPath, [ref] $tokens,
                                                                  [ref] $parseErrors) | Out-Null
        Assert-Test ($parseErrors.Count -eq 0) "PowerShell syntax is valid: $scriptPath"
    }
    Write-Host "Build registration tests passed: $script:CheckCount checks. No Delphi registry keys were changed."
}
finally {
    Set-Item -Path Function:Get-BdsRegistryValues -Value $originalRegistryReader
    Set-Item -Path Function:Open-BdsUserRegistryKey -Value $originalRegistryOpener
    $env:BDS = $originalBdsEnvironment
    if ($null -ne $originalLastExitCode) {
        Set-Variable -Name LASTEXITCODE -Scope Global -Value $originalLastExitCode.Value
    }
    else { Remove-Variable -Name LASTEXITCODE -Scope Global -ErrorAction SilentlyContinue }
    if ($null -ne $originalFixtureVariable) {
        Set-Variable -Name DAIBuildRegistrationFixture -Scope Global -Value $originalFixtureVariable.Value
    }
    else { Remove-Variable -Name DAIBuildRegistrationFixture -Scope Global -ErrorAction SilentlyContinue }
    $resolvedFixture = [System.IO.Path]::GetFullPath($script:FixtureRoot)
    $resolvedTemp = [System.IO.Path]::GetFullPath([System.IO.Path]::GetTempPath()).TrimEnd('\') + '\'
    if ($resolvedFixture.StartsWith($resolvedTemp, [System.StringComparison]::OrdinalIgnoreCase) -and
        (Split-Path -Leaf $resolvedFixture) -like 'DAI-BuildRegistration-*' -and
        (Test-Path -LiteralPath $resolvedFixture)) {
        Remove-Item -LiteralPath $resolvedFixture -Recurse -Force
    }
}
