[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$buildHelperDirectory = Join-Path (Split-Path -Parent $PSScriptRoot) 'BuildHelper'
. (Join-Path $buildHelperDirectory 'Build.Output.ps1')

# These files and locks are isolated fixtures; no loaded IDE package is touched.
$fixtureRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('DAI-BuildOutput-' + [guid]::NewGuid().ToString('N'))
$checkCount = 0
function Assert-Test {
    param([bool]$Condition, [string]$Message)
    if (-not $Condition) { throw "Test failed: $Message" }
    $script:checkCount++
}
function New-FixtureFile {
    param([string]$Path, [string]$Content)
    [System.IO.Directory]::CreateDirectory((Split-Path -Parent $Path)) | Out-Null
    [System.IO.File]::WriteAllText($Path, $Content)
}
try {
    $projectRoot = Join-Path $fixtureRoot 'Project with spaces'
    $projectDirectory = Join-Path $projectRoot 'Projects'
    $outputDirectory = Join-Path $projectRoot 'Build\_Win32'
    $bridge = Join-Path $outputDirectory 'DAI.McpBridge.exe'
    $packagePath = Join-Path $outputDirectory 'DAI370.bpl'
    New-FixtureFile $packagePath 'package'
    Assert-Test ($null -eq (Get-BuildOutputStamp -Path $bridge)) 'No stale output before the first compile.'
    $packageStamp = Get-BuildOutputStamp -Path $packagePath
    $event = Join-Path $buildHelperDirectory 'Build.StopBridge.ps1'
    $eventArgs = @{ ProjectDirectory=$projectDirectory; OutputDirectory=$outputDirectory }
    New-FixtureFile $bridge 'running'
    & $event @eventArgs
    Assert-Test (Test-Path -LiteralPath $bridge) 'A writable bridge is left alone.'
    $oldStamp = Get-BuildOutputStamp -Path $bridge
    Assert-Test ($oldStamp -eq (Get-BuildOutputStamp -Path $bridge)) 'Unmodified bridge output is detected.'
    New-FixtureFile $bridge 'updated bridge'
    Assert-Test ($oldStamp -ne (Get-BuildOutputStamp -Path $bridge)) 'A new bridge changes the output stamp.'
    $flag = $env:DAI_HELPER_BUILD
    $locks = @()
    try {
        $env:DAI_HELPER_BUILD = '1'
        $locks += [IO.File]::Open($bridge, 'Open', 'Read', ([IO.FileShare]::Read -bor [IO.FileShare]::Delete))
        & $event @eventArgs
        Assert-Test (Test-Path -LiteralPath $bridge) 'CompileHelper keeps full control of an in-use EXE.'
        $env:DAI_HELPER_BUILD = $null
        foreach ($suffix in '.deleted','.deleted2','.deleted3') {
            if ($suffix -ne '.deleted') {
                New-FixtureFile $bridge "running $suffix"
                $locks += [IO.File]::Open($bridge, 'Open', 'Read', ([IO.FileShare]::Read -bor [IO.FileShare]::Delete))
            }
            & $event @eventArgs
            Assert-Test (Test-Path -LiteralPath "$bridge$suffix") "IDE event uses $suffix."
            Assert-Test (-not (Test-Path -LiteralPath $bridge)) 'The original filename is ready for compilation.'
            $locks += [IO.File]::Open("$bridge$suffix", 'Open', 'Read', [IO.FileShare]::Read)
        }
    }
    finally {
        foreach ($lock in $locks) { $lock.Dispose() }
        $env:DAI_HELPER_BUILD = $flag
    }

    Assert-Test ($packageStamp -eq (Get-BuildOutputStamp -Path $packagePath)) 'The IDE event affects only the bridge.'
    foreach ($scriptPath in @((Join-Path $buildHelperDirectory 'Build.Output.ps1'), $PSCommandPath)) {
        $tokens = $null
        $parseErrors = $null
        [System.Management.Automation.Language.Parser]::ParseFile($scriptPath, [ref]$tokens, [ref]$parseErrors) | Out-Null
        Assert-Test ($parseErrors.Count -eq 0) "PowerShell syntax is valid: $scriptPath"
    }
    Write-Host "Build output tests passed: $checkCount checks. No IDE packages were changed."
}
finally {
    $resolvedFixture = [System.IO.Path]::GetFullPath($fixtureRoot)
    $resolvedTemp = [System.IO.Path]::GetFullPath([System.IO.Path]::GetTempPath()).TrimEnd('\') + '\'
    if ($resolvedFixture.StartsWith($resolvedTemp, [StringComparison]::OrdinalIgnoreCase) -and
        (Split-Path -Leaf $resolvedFixture) -like 'DAI-BuildOutput-*' -and
        (Test-Path -LiteralPath $resolvedFixture)) {
        Remove-Item -LiteralPath $resolvedFixture -Recurse -Force
    }
}
