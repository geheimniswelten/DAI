## DelphiCompileHelper and DelphiRegisterHelper

Source/Update see [Releases @ github.com/geheimniswelten/DelphiCompileHelper](https://github.com/geheimniswelten/DelphiCompileHelper/releases)

DelphiCompileHelper builds Delphi projects, edits file and product versions, checks and formats DFM/FMX forms, and manages design-time packages.
DelphiRegisterHelper provides a graphical interface for managing design-time packages.
Copy either EXE and this reference to your project or tools directory. Run each EXE with `-Version` to show its file version.
Builds require a matching Delphi installation and the project dependencies. Both tools detect newer IDE versions through the Registry.

```text
# Program Version and Help
DelphiCompileHelper [-Help|-?]
DelphiCompileHelper -Version
DelphiRegisterHelper -Version

# File and Product Versions
DelphiCompileHelper -GetVersion {VersionSource} [{VersionFields}]
DelphiCompileHelper -SetVersion -Date {EditableSource} [{VersionFields}]
DelphiCompileHelper -SetVersion {VersionText} [{VersionText}] {EditableSource} [{VersionFields}]
DelphiCompileHelper -IncVersion [{VersionMask} [{VersionMask}]] {EditableSource} [{VersionFields}]

# Projects and Forms
DelphiCompileHelper -List [{Profiles}] [-CSV [{Separator}]]
DelphiCompileHelper (-DetailList|-FullList) [{Profiles}]
DelphiCompileHelper (-Configs|-Platforms|-ActiveConfig) project.dproj
DelphiCompileHelper (-Build|-Compile|-Make|-Clean) [{IDE}] [{{BuildOptions}}] {ProjectFile} [{Argument}...]
DelphiCompileHelper -SyncEnvFiles [{IDE}]
DelphiCompileHelper (-CheckDFM|-FormatDFM) {FormFile} [-Encoding (ANSI|UTF8)]
DelphiCompileHelper -IsInstalled [{IDE}]
DelphiCompileHelper -StartIDE [{IDE}] [{Argument}...]

# Packages
DelphiCompileHelper -Register [{IDEList}] [{{PackageOptions}}] [-IDEPackage] [-Force] [-DryRun] {Package} [{Package}...]
DelphiCompileHelper (-Unregister|-Enable|-Disable) [{IDEList}] [{{PackageOptions}}] [-DryRun] {Package} [{Package}...]
DelphiCompileHelper (-IsRegistered|-IsEnabled) [{IDEList}] [{{PackageOptions}}] {Package} [{Package}...]
DelphiRegisterHelper [{IDEListUI}] [--] [{PackageFile}...]
```

Square brackets mark optional arguments. Choose one alternative in parentheses. Replace names in braces with values. Double braces refer to groups of options in the tables below. Quote paths containing spaces.
Named values accept a space, `=` or `:` between the option and its value.

### Definitions

|                      |      |
| :---                 | :--- |
| `{IDE}`              | Version and/or `{Profiles}`. Use `13`, `13-Test`, `13:x64` or `Newest`. For one MSBuild project, `Project` selects the closest installed Delphi version using `ProjectVersion`. |
| `{IDEList}`          | A comma-separated list such as `11,13`, or `Newest` or `All`, with optional `{Profiles}`. |
| `{IDEListUI}`        | A version or comma-separated list for DelphiRegisterHelper, given first or with `-Version` / `-Versions`. Accepts `All`, `Newest`, and architecture suffixes such as `13:x64`. Profiles appear in the UI. |
| `{Profiles}`         | `-Profile` or `-Profiles` followed by a name, a list such as `BDS,Test`, or `All`. Applies to versions without a profile suffix. See [IDE lists](#ide-lists). |
|                      | |
| `{EditableSource}`   | `.dproj`, `.dpr`, `.dpk`, `.rc`, `.res`, or `.dres`. A `.dpr` or `.dpk` resolves to project settings or an associated resource. |
| `{VersionSource}`    | Any editable source, plus `.exe`, `.dll`, or `.bpl` for reading. |
| `{VersionText}`      | A four-part version or template. The second value sets the product version. See [Version values](#version-values). |
| `{VersionMask}`      | A four-part increment. The second mask increments the product version. See [Version values](#version-values). |
| `{VersionFields}`    | `-File`, `-Product`, or `-Both`. `-File -Product` is equivalent to `-Both`. Aliases for the individual fields are `-FileVersion` and `-ProductVersion`. |
|                      | |
| `{{BuildOptions}}`   | See [Build options](#build-options). |
| `{ProjectFile}`      | One `.dproj`, `.dpr`, or `.dpk`. Builds also accept `.groupproj`. A sibling `.dproj` takes precedence. Without one, `.dpr` and `.dpk` can use direct DCC for Win32 or Win64. `-Clean` requires an MSBuild project. |
| `{FormFile}`         | One `.dfm`, `.fmx`, or `.pas`. A unit uses the form from its resource directive or the matching `.dfm` or `.fmx` beside it, in that order. `-CheckDFM` validates it. `-FormatDFM` writes Delphi-formatted text and preserves component and property order. |
| `{Argument}`         | An additional argument passed to MSBuild or DCC after the project, or to the IDE after the optional StartIDE selection. |
|                      | |
| `{{PackageOptions}}` | See [Package options](#package-options). |
| `{PackageFile}`      | A `.bpl` path or filename mask using `*` or `?`. |
| `{Package}`          | A BPL path, filename, mask, or project (`.dproj`, `.dpr`, `.dpk`). A project input resolves to existing BPLs in the evaluated output directory. |
|                      | |
| `{Platform}`         | A project target such as Win32 or Win64. Package filters also accept x86 and x64. |
| `{Configuration}`    | A project configuration such as Debug or Release. |
| `{Bool}`             | `True`, `False`, `1`, or `0`. |
| `{Separator}`        | Optional delimiter for `-CSV`. The default is a comma. Use `-CSV " "` to separate names with spaces. |

- Builds default to `Newest` in the standard profile `BDS`. `13-Test` selects the same profile as `13 -Profile Test`.
  Each build uses one IDE.
  Pick a name from `-List` to select a specific installation.
- Standalone `-Register` selects compatible IDEs for each BPL by compiler version and architecture.
  Other CLI package commands default to `Newest`. All CLI package commands default to the `BDS` profile.
- A bare IDE version follows the command directly, as in `-Build 13` or `-Register 13`.
  Named options accept `-Version 13`, `-Version=13`, and `-Version:13`.
- `-StartIDE` and `-SyncEnvFiles` default to `Newest` in the selected profile.
  Use `-Profile Test` by itself to select the newest installation with that profile.
  For `-StartIDE`, put a separate profile option before an explicit selector, as in `-StartIDE -Profile Test 13`.
  `-StartIDE` passes all remaining arguments to the IDE and returns immediately. Relative project paths start in the caller’s working directory.
- DelphiRegisterHelper opens the UI with all versions selected by default.
  Click a registration button to apply changes.
  Use `--` to end option parsing.
  A standalone `-Version` writes to standard output.
  Startup errors go to standard error when available.

### IDE availability

`-IsInstalled` checks for a registered IDE with an existing executable. It uses the same selection as `-StartIDE`.
The default is `Newest` in `BDS`. Use `-Profile Test` for that profile or `-Profiles All` to search every profile.
With a list such as `-Profiles BDS,Test`, a match in either profile is enough.

`:x64` and `:x86` select the architecture of the IDE. `Newest:x64` selects the newest available 64-bit IDE in the selected profiles.
The check runs silently and returns `0` for a match, `4` for no match, or `1` for invalid arguments.

```bat
DelphiCompileHelper -IsInstalled 13
if not errorlevel 1 DelphiCompileHelper -Build 13 "App.dproj"

DelphiCompileHelper -IsInstalled Newest:x64 -Profile Test
if not errorlevel 1 DelphiCompileHelper -Build Newest:x64 -Profile Test "App.dproj"
```

### IDE lists

All three lists include all profiles by default. Each variant appears once. Use `-Profile` or `-Profile ""` for `BDS` only.
`-List` prints one available IDE variant per line. `-CSV` joins them with commas, e.g. `13.x,13.x:x64`. An empty selection prints nothing.
`-DetailList` prints a tab-separated catalog. The `Available` column indicates whether you can select the IDE.
`-FullList` adds `BDSExe`, `FrameworkDir` and `MSBuildExe` to the catalog.

`-Configs` and `-Platforms` list configurations and platforms in a single `.dproj`.
`-ActiveConfig` prints the saved platform and configuration, e.g. `Win32 Release`.

### Build options

Put these options before the project file. Arguments after it go to MSBuild or DCC.
`-Build` requests a full build. `-Compile` and `-Make` request an incremental build.
`-Clean` removes build outputs through MSBuild.
Single projects use the saved platform and configuration by default. Direct DCC builds default to Win32 and Release.

|                                                             |      |
| :---                                                        | :--- |
| <nobr><code>(-Platform&#124;-P) {Platform}</code></nobr>    | Choose the target platform. See `-Platforms`. |
| <nobr><code>(-Config&#124;-C) {Configuration}</code></nobr> | Choose the configuration. See `-Configs`. |
| <nobr><code>-Quiet&#124;-Minimal&#124;-Detailed&#124;-Diagnostic</code></nobr> | Set MSBuild verbosity. `-Quiet` suppresses compiler hints and warnings, `-Minimal` suppresses hints, and `-Detailed` and `-Diagnostic` show the Helper version. IDE builds use the saved compiler settings. |
| <nobr><code>-Register [-IDEPackage] [-Force] [-DryRun]</code></nobr>           | Register one design-time package after a successful MSBuild or DCC build. `-DryRun` builds the package and previews registration. See [Package options](#package-options). |
| `-IDE`                                                      | Use the saved IDE settings for a project or group. Community Edition and restricted Starter installations use this automatically. |
| <nobr>`-SyncEnvFiles {Bool}`, `-NoSyncEnvFiles`</nobr>      | Control MSBuild environment-file synchronization. Enabled by default for Delphi XE and later. |
| `-KeepCFG`                                                  | Keep the generated CFG after a direct DCC build, even on failure. The helper prints its path. |

For IDE builds, use the saved platform and configuration. Omit additional MSBuild arguments and register the BPL separately.
Build-time registration uses the build version and profile and selects the installed IDE matching the BPL architecture.

For a direct DCC build, use `-E` for EXE/DLL, `-LE` for BPL, `-LN` for DCP and `-NU` for DCU output. Place the output switches after the source file.
By default, BPLs use the executable output directory and DCPs go beside their BPL.
Binaries go to `Build\<Platform>` and DCUs to `Build\<Platform>_<Config>`.

Before compilation, the helper tries to remove old backups of each output. On a sharing violation it renames a locked EXE, DLL or BPL to the first free name in the sequence `<file>.deleted`, `<file>.deleted2`, `<file>.deleted3` and so on.
If the build leaves the original path empty, the helper restores the file renamed during this build, even if the compiler failed to start.
If Windows blocks the rename back, the helper reports both paths and the Windows error on stderr and preserves the build exit code.
If a replacement exists, the helper keeps it and retries deletion of the backup used for this build.

### Package Options

|                                                             |      |
| :---                                                        | :--- |
| <nobr><code>(-Platform&#124;-P) {Platform}</code></nobr>    | Limit the evaluated project target and matching IDE architecture. Also filters IDE architecture for BPL paths, names, and masks. A selector such as `13:x64` selects the x64 IDE directly. |
| <nobr><code>(-Config&#124;-C) {Configuration}</code></nobr> | Select the project configuration whose BPL output is evaluated. Applies to project inputs. |

`-Register` adds new entries to `Known Packages` or `Known Packages x64` and clears matching disabled markers.
`-IDEPackage` selects `Known IDE Packages` or `Known IDE Packages x64`.
`-Force` replaces an entry for the same BPL filename at another path within the same category, IDE profile, and architecture.
`-DryRun` previews removing the old Registry entry and registering the new one.
An entry with the same filename in the other category is an error even with `-Force`.
Re-registering the same BPL in the same category is allowed.

`-Unregister`, `-Disable`, and `-Enable` work with both categories and accept BPL filenames and masks.
`-Disable` adds a marker for a known package, and `-Enable` removes it.
`-DryRun` previews changes for `-Register`, `-Unregister`, `-Enable`, and `-Disable`.
You can unregister, enable or disable a known package by filename even if its BPL has moved or been deleted.

`-IsRegistered` succeeds for known packages, including disabled ones.
`-IsEnabled` requires an enabled registration.
The TSV columns are `IDE`, `Status`, `Type`, and `Package`. `Type` is `IDE` or `User` when a Registry entry matches and empty otherwise.
Use a bare filename to search the Registry. A path such as `.\Design370.bpl` also checks the file, registered path, compiler and architecture.
Registry changes take effect at the next IDE start. Keep registered BPLs and their dependencies at the registered location.

### Version Values

`-GetVersion` defaults to `FileVersion`.
Set and increment also default to `FileVersion`, with both fields updated when their saved values are equal.
Two values or masks explicitly select file and product version, in that order.
Each component must be between `0` and `65535`. The date fields use local time.

`-Date` means `yyyy.mm.dd.build`.
`-SetVersion` accepts `*` to preserve a component and date fields `yyyy`, `yy`, `mm`, `dd`, `hh`, `nn`, `ss`, `zzz` and their short forms `y`, `m`, `d`, `h`, `n`, `s`, `z`.
In the fourth component, `build` (`b`) increments the previous build. `count` (`c`) increments it when the first three components match and otherwise starts at `0`.

`-IncVersion` defaults to `0.1.0.0` and adds each component independently. For example, `1.2.3.4` plus `0.1.0.2` gives `1.3.3.6`.

When editing a `.dproj`, the helper reads local version settings for the saved platform and configuration. It falls back to the project resource when version information is disabled. Save pending IDE edits before updating the project or formatting a form.

### Forms

`-CheckDFM` reads the form without changing it. `-FormatDFM` writes the result back to the same file, converting binary forms to text.
A BOM determines the input encoding. For files without a BOM, the helper uses UTF-8 if valid and Windows ANSI otherwise.
Use `-Encoding` to resolve ambiguous input. The Delphi form writer controls indentation, line breaks and output encoding.

### Exit Codes

|     |      |
| --- | :--- |
| `0` | Success. For a status query, every input has at least one match in the requested state. |
| `1` | Error, such as invalid arguments, missing version information, an invalid BPL, a registration conflict, or a read or write failure. This also covers a missing or unreadable `rsvars.bat` for the selected installation. |
| `2` | At least one Registry name or mask has no matching entry, or the input or evaluated project output contains no BPL compatible with the selected IDE. |
| `3` | An explicit input file or required matching `.dproj` is missing, or a file mask matches no files. Supported DCC and resource fallbacks still apply. |
| `4` | No installation matches the requested Delphi version, IDE architecture, or profile. This includes systems without Delphi when the command requires an IDE. |
| `5` | Reserved for future use by the helper. |

Standalone `-Help` and `-Version` return `0` on normal output and require no Delphi installation. `-List` also returns `0` for an empty list.

For package commands, a Registry name or mask with no match returns `2`. A missing BPL during registration or a path-based status query returns `3`. `-IsRegistered` counts disabled registrations, and `-IsEnabled` counts enabled ones.

If the MSBuild, DCC, or BDS process started by the helper returns `2` through `5`, the helper returns `1` and reports the original code in the error message.
All other codes pass through unchanged.
Diagnostic codes such as `F1026` and `MSB1009` appear in the build log.
Registration after a successful build can return a helper error code, for example `2` when the expected output BPL is missing.

DelphiRegisterHelper uses the same codes for startup failures. The UI shows the status of each package.

### Examples

The last example runs in a CMD batch file. It builds once per IDE variant across all profiles.
Use `-List -Profile` in the loop to restrict the builds to `BDS`.

```bat
DelphiCompileHelper -List -Profiles BDS,Test -CSV " "
DelphiCompileHelper -GetVersion "App.exe" -Both
DelphiCompileHelper -SetVersion -Date "App.dproj"
DelphiCompileHelper -CheckDFM "MainForm.pas"
DelphiCompileHelper -FormatDFM "MainForm.fmx"
DelphiCompileHelper -SetVersion 1.2.*.build "App.dproj"
DelphiCompileHelper -IncVersion "App.dproj"
DelphiCompileHelper -Build 13 -Minimal "App.dproj" /p:DCC_ExeOutput=.\Out
DelphiCompileHelper -Build 13 -Profile Test -Register "DesignPackage.dproj"
DelphiCompileHelper -Register -DryRun ".\Build\*.bpl"
DelphiCompileHelper -Register 13-Test -IDEPackage -DryRun ".\Build\*.bpl"
DelphiCompileHelper -Register 13-Test -Force -DryRun ".\NewPackages\Design370.bpl"
DelphiCompileHelper -Disable 13-Test -DryRun "Design370.bpl"
DelphiCompileHelper -IsEnabled 13-Test "Design370.bpl"
DelphiRegisterHelper -Version 13 ".\Build\*.bpl"

for /f "delims=" %%V in ('DelphiCompileHelper -List') do (
    DelphiCompileHelper -Build "%%V" "Projekt.dproj" )

DelphiCompileHelper -IsInstalled Newest:x64
if not errorlevel 1 DelphiCompileHelper -StartIDE Newest:x64
```
