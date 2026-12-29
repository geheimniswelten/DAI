# Shared by Build.ps1, the standalone packager and RELEASE.cmd.
# Package suffixes follow the compiler version, not the IDE registry version.
$packageSuffix = [ordered]@{ '11' = '280'; '12' = '290'; '13' = '370' }

function Get-DAIReleaseVersion {
    $source = Join-Path (Split-Path -Parent $PSScriptRoot) 'Source\h5u.DAI.Consts.pas'
    $text = [IO.File]::ReadAllText($source)
    if ($text -notmatch "(?m)^\s*CDAIVersion\s*=\s*'(\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?)'\s*;") {
        throw "CDAIVersion wurde in $source nicht gefunden."
    }
    return $Matches[1]
}

function Get-DAIReleaseComment {
    param([string]$ArchivePath)

    # Read the selected ZIP, even when a different build has since replaced the loose binaries.
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = [IO.Compression.ZipFile]::OpenRead((Get-Item -LiteralPath $ArchivePath).FullName)
    try {
        $names = @($archive.Entries | ForEach-Object { $_.FullName })
    }
    finally { $archive.Dispose() }

    foreach ($required in 'Register-DAI.cmd','DelphiRegisterHelper.exe') {
        if ($names -notcontains $required) { throw "$required fehlt in $ArchivePath." }
    }
    $count = 0
    $versions = foreach ($version in $packageSuffix.Keys) {
        $platforms = foreach ($platform in 'Win32','Win64') {
            if ($version -eq '11' -and $platform -eq 'Win64') { continue }
            if ($names -contains "$platform/DAI$($packageSuffix[$version]).bpl") {
                if ($names -notcontains "$platform/DAI.McpBridge.exe") {
                    throw "$platform/DAI.McpBridge.exe fehlt in $ArchivePath."
                }
                $count++
                $platform
            }
        }
        if ($platforms) { "Delphi $version ($($platforms -join ', '))" }
    }
    if ($count -eq 0 -or $count -ne @($names -like '*.bpl').Count) {
        throw "Fehlende, doppelte oder unbekannte Packages in $ArchivePath."
    }
    return "Packages für $($versions -join ', ')."
}

function Write-DAIReleaseNotes {
    param([string]$ArchivePath, [string]$OutputPath, [string]$Text, [string]$TemplateFile)

    $comment = Get-DAIReleaseComment -ArchivePath $ArchivePath
    if ($TemplateFile) { $Text = [IO.File]::ReadAllText((Get-Item -LiteralPath $TemplateFile).FullName) }
    $notes = if ($Text) { $Text.TrimEnd([char[]]"`r`n") + "`r`n`r`n" + $comment } else { $comment }
    [IO.File]::WriteAllText($OutputPath, $notes, [Text.UTF8Encoding]::new($false))
    Write-Host $notes
}
