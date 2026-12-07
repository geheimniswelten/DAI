# Helpers for Build.ps1. Loading this file does not build or change the registry.
Set-StrictMode -Version Latest

function Assert-TargetBinary {
    param([string]$Path, [string]$TargetPlatform, [bool]$IsPackage)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "Build-Ausgabe fehlt: $Path"
    }
    $stream = [System.IO.File]::Open($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read,
                                   [System.IO.FileShare]::Read)
    $reader = [System.IO.BinaryReader]::new($stream)
    try {
        if ($stream.Length -lt 64 -or $reader.ReadUInt16() -ne 0x5A4D) {
            throw "Kein gültiges Windows-Binary: $Path"
        }
        $stream.Position = 0x3C
        $peOffset = [long]$reader.ReadUInt32()
        if ($peOffset -lt 64 -or $peOffset + 26 -gt $stream.Length) {
            throw "Ungültiger PE-Header: $Path"
        }
        $stream.Position = $peOffset
        if ($reader.ReadUInt32() -ne 0x00004550) {
            throw "Ungültige PE-Signatur: $Path"
        }
        $machine = $reader.ReadUInt16()
        $expectedMachine = if ($TargetPlatform -eq 'Win64') { 0x8664 } else { 0x014C }
        $stream.Position = $peOffset + 22
        $characteristics = $reader.ReadUInt16()
        $magic = $reader.ReadUInt16()
        $expectedMagic = if ($TargetPlatform -eq 'Win64') { 0x020B } else { 0x010B }
        if ($machine -ne $expectedMachine -or $magic -ne $expectedMagic) {
            throw "Build-Ausgabe hat die falsche Architektur für ${TargetPlatform}: $Path"
        }
        if (($IsPackage -and ($characteristics -band 0x2000) -eq 0) -or
            (-not $IsPackage -and ($characteristics -band 0x2000) -ne 0)) {
            throw "Build-Ausgabe hat den falschen DLL-/EXE-Typ: $Path"
        }
    }
    finally {
        $reader.Dispose()
        $stream.Dispose()
    }
}

function Get-BdsVersion {
    param([ValidateSet('11', '12', '13')][string]$DelphiVersion)
    return @{ '11' = '22.0'; '12' = '23.0'; '13' = '37.0' }[$DelphiVersion]
}

function Get-NormalizedBuildPath {
    param([string]$Path)
    return [System.IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($Path)).TrimEnd('\', '/')
}

function Get-BdsRegistryValues {
    param([string]$BdsVersion)

    foreach ($hive in @([Microsoft.Win32.RegistryHive]::CurrentUser, [Microsoft.Win32.RegistryHive]::LocalMachine)) {
        foreach ($view in @([Microsoft.Win32.RegistryView]::Registry32, [Microsoft.Win32.RegistryView]::Registry64)) {
            $baseKey = [Microsoft.Win32.RegistryKey]::OpenBaseKey($hive, $view)
            $key = $null
            try {
                $key = $baseKey.OpenSubKey("Software\Embarcadero\BDS\$BdsVersion")
                if ($null -ne $key) {
                    [pscustomobject]@{
                        RootDir = [string]$key.GetValue('RootDir', '')
                        App = [string]$key.GetValue('App', '')
                        AppX64 = [string]$key.GetValue('App x64', '')
                    }
                }
            }
            finally {
                if ($null -ne $key) { $key.Dispose() }
                $baseKey.Dispose()
            }
        }
    }
}

function Get-DelphiInstallation {
    param([string]$DelphiVersion = '', [string]$BdsRoot = '')

    $requestedRoot = if ([string]::IsNullOrWhiteSpace($BdsRoot)) { '' } else { Get-NormalizedBuildPath $BdsRoot }
    $versions = if ($DelphiVersion) { @($DelphiVersion) } else { @('11', '12', '13') }
    foreach ($version in $versions) {
        $bdsVersion = Get-BdsVersion -DelphiVersion $version
        $records = @(Get-BdsRegistryValues -BdsVersion $bdsVersion)
        foreach ($record in $records) {
            $root = $record.RootDir
            if ([string]::IsNullOrWhiteSpace($root) -and -not [string]::IsNullOrWhiteSpace($record.App)) {
                $root = Split-Path -Parent (Split-Path -Parent $record.App)
            }
            if ([string]::IsNullOrWhiteSpace($root)) { continue }
            $root = Get-NormalizedBuildPath $root
            if (($requestedRoot -and $root -ine $requestedRoot) -or
                -not (Test-Path -LiteralPath $root -PathType Container)) { continue }

            $app = ''
            $appX64 = ''
            foreach ($candidate in $records) {
                $candidateRoot = $candidate.RootDir
                if ([string]::IsNullOrWhiteSpace($candidateRoot) -and $candidate.App) {
                    $candidateRoot = Split-Path -Parent (Split-Path -Parent $candidate.App)
                }
                if (-not $candidateRoot -or (Get-NormalizedBuildPath $candidateRoot) -ine $root) { continue }
                if ($candidate.App -and (Test-Path -LiteralPath $candidate.App -PathType Leaf)) {
                    $app = Get-NormalizedBuildPath $candidate.App
                }
                # App x64, not the presence of dcc64.exe, identifies the 64-bit IDE.
                if ($candidate.AppX64 -and (Test-Path -LiteralPath $candidate.AppX64 -PathType Leaf)) {
                    $appX64 = Get-NormalizedBuildPath $candidate.AppX64
                }
            }
            if (-not $app) {
                $defaultApp = Join-Path $root 'bin\bds.exe'
                if (Test-Path -LiteralPath $defaultApp -PathType Leaf) { $app = $defaultApp }
            }
            # A leftover directory/key must not hide a working installation in another hive.
            if (-not $app -and -not $appX64) { continue }
            return [pscustomobject]@{
                DelphiVersion = $version
                BdsVersion = $bdsVersion
                RootDir = $root
                App = $app
                AppX64 = $appX64
            }
        }
    }
    return $null
}

function Get-IDEPlatforms {
    param([object]$Installation)
    if ($Installation.App -and (Test-Path -LiteralPath $Installation.App -PathType Leaf)) { 'Win32' }
    if ($Installation.AppX64 -and (Test-Path -LiteralPath $Installation.AppX64 -PathType Leaf)) { 'Win64' }
}

function Open-BdsUserRegistryKey {
    param([string]$SubKey, [switch]$Writable)
    # HKCU\Software\Embarcadero is shared between registry views. x64 is a key suffix.
    $baseKey = [Microsoft.Win32.RegistryKey]::OpenBaseKey(
        [Microsoft.Win32.RegistryHive]::CurrentUser, [Microsoft.Win32.RegistryView]::Registry32)
    try {
        if ($Writable) { return $baseKey.CreateSubKey($SubKey) }
        return $baseKey.OpenSubKey($SubKey)
    }
    finally { $baseKey.Dispose() }
}

function Test-OwnedDAIPackage {
    param([string]$Path, [string]$PackageFile, [string]$TargetPlatform, [string]$ProjectRoot)
    try {
        $pathName = Get-NormalizedBuildPath $Path
        $fileName = [System.IO.Path]::GetFileName($pathName)
        if ($fileName -ine [System.IO.Path]::GetFileName($PackageFile) -and $fileName -ine 'DAI.bpl') { return $false }
        $buildRoot = (Get-NormalizedBuildPath (Join-Path $ProjectRoot 'Build')) + '\'
        if (-not $pathName.StartsWith($buildRoot, [StringComparison]::OrdinalIgnoreCase)) { return $false }
        $relativePath = $pathName.Substring($buildRoot.Length)
        $platformDirectory = [regex]::Escape($TargetPlatform)
        return $relativePath -match "^(?:$platformDirectory\\(?:(?:Debug|Release)\\Bpl\\)?|_$platformDirectory\\)DAI(?:[0-9]+)?\.bpl$"
    }
    catch { return $false }
}

function Register-DAIPackage {
    param([string]$PackageFile, [string]$TargetPlatform, [string]$DelphiVersion,
          [string]$ProjectRoot, [string]$CompileHelper)

    $packagePath = Get-NormalizedBuildPath $PackageFile
    if (-not (Test-Path -LiteralPath $packagePath -PathType Leaf)) { throw "BPL fehlt: $packagePath" }
    $suffix = if ($TargetPlatform -eq 'Win64') { ' x64' } else { '' }
    $profileKey = "Software\Embarcadero\BDS\$(Get-BdsVersion $DelphiVersion)"
    $ownership = @{ PackageFile=$packagePath; TargetPlatform=$TargetPlatform; ProjectRoot=$ProjectRoot }

    # These are legacy locations inside this checkout. The generic helper
    # intentionally rejects a same-name BPL from a different directory.
    $removed = [System.Collections.Generic.List[object]]::new()
    $unexpanded = [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames
    try {
        foreach ($kind in 'Known Packages', 'Known IDE Packages', 'Disabled Packages', 'Disabled IDE Packages') {
            $keyPath = "$profileKey\$kind$suffix"
            $key = Open-BdsUserRegistryKey -SubKey $keyPath
            if ($null -eq $key) { continue }
            try {
                $oldEntries = @($key.GetValueNames() | Where-Object {
                    $_ -ine $packagePath -and (Test-OwnedDAIPackage -Path $_ @ownership)
                })
            }
            finally { $key.Dispose() }
            if ($oldEntries.Count -eq 0) { continue }

            $key = Open-BdsUserRegistryKey -SubKey $keyPath -Writable
            try {
                foreach ($name in $oldEntries) {
                    $value = $key.GetValue($name, $null, $unexpanded)
                    if ($null -eq $value) { continue }
                    $valueKind = $key.GetValueKind($name)
                    $key.DeleteValue($name)
                    $removed.Add([pscustomobject]@{
                        Key = $keyPath; Name = $name; Value = $value; Kind = $valueKind
                    })
                }
            }
            finally { $key.Dispose() }
        }

        & $CompileHelper -Register -Versions $DelphiVersion -Profiles BDS -P $TargetPlatform $packagePath
        if ($LASTEXITCODE -ne 0) {
            throw "DelphiCompileHelper konnte $packagePath für Delphi $DelphiVersion ($TargetPlatform) nicht registrieren (Exitcode $LASTEXITCODE)."
        }
    }
    catch {
        foreach ($entry in $removed) {
            $key = Open-BdsUserRegistryKey -SubKey $entry.Key -Writable
            try {
                if ($null -eq $key.GetValue($entry.Name, $null, $unexpanded)) {
                    $key.SetValue($entry.Name, $entry.Value, $entry.Kind)
                }
            }
            finally { $key.Dispose() }
        }
        throw
    }
    foreach ($name in ($removed | ForEach-Object Name | Select-Object -Unique)) {
        Write-Host "Alten DAI-Eintrag ersetzt: $name"
    }
}
