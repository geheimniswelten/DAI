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
$sourcePath = Join-Path $sourceDirectory 'h5u.DAI.MCP.Tools.pas'
$catalogPath = Join-Path $sourceDirectory 'h5u.DAI.MCP.Catalog.pas'
$sourceText = [IO.File]::ReadAllText($sourcePath)
$sourceHash = (Get-FileHash -LiteralPath $sourcePath -Algorithm SHA256).Hash
$catalogHash = (Get-FileHash -LiteralPath $catalogPath -Algorithm SHA256).Hash
$fixtureDirectory = Join-Path $PSScriptRoot 'PermissionRoutingTests'
$generatedDirectory = Join-Path $projectRoot 'Build\Tests-PermissionRouting-ProductionBranch'
$utf8Bom = [Text.UTF8Encoding]::new($true)
$crlf = "`r`n"

function Extract-One([string]$pattern, [string]$description) {
    $found = [regex]::Matches($sourceText, $pattern, [Text.RegularExpressions.RegexOptions]::Singleline)
    if ($found.Count -ne 1) {
        throw "Expected exactly one production $description; found $($found.Count)."
    }
    return $found[0].Groups['body'].Value
}

# Compile original source regions verbatim. Only permission storage and the
# final file/project services are doubles. No IDE or real files are touched.
$validator = Extract-One '(?<body>procedure ValidateToolArguments\(.*?\r\nend;\r\n)(?=\r\nprocedure RequirePermission\()' 'argument validator'
$dispatchContext = Extract-One '(?<body>  if NeedsProjectContext\(AName, AArguments\) then.*?)(?=  TDAILog.Access)' 'production context dispatch'
$needsProject = Extract-One '(?<body>class function TDAIMCPTools.NeedsProjectContext\(.*?\r\nend;\r\n)(?=\r\nclass function TDAIMCPTools.CallTool)' 'project context policy'
$resolver = Extract-One '(?<body>function ContextForArguments\(.*?\r\nend;\r\n)(?=\r\nfunction CursorFileContext\()' 'permission context resolver'
$cursorContext = Extract-One '(?<body>function CursorFileContext\(.*?\r\nend;\r\n)(?=\r\nfunction EditorContextArguments\()' 'active file resolver'
$editorOptions = Extract-One '(?<body>function EditorContextArguments\(.*?\r\nend;\r\n)(?=\r\nfunction EvaluationArguments\()' 'editor arguments'
$strictInteger = Extract-One '(?<body>function StrictArgumentInteger\(.*?\r\nend;\r\n)(?=\r\nfunction ArgumentBoolean\()' 'StrictArgumentInteger'
$editorBranch = Extract-One "(?<body>  if SameText\(AName, 'editor_context'\) then\r\n.*?)(?=  if SameText\(AName, 'projects_list'\) then)" 'editor context branch'
$argumentString = Extract-One '(?<body>function ArgumentString\(.*?\r\nend;\r\n)(?=\r\nfunction StrictArgumentString\()' 'ArgumentString'
$strictArgumentString = Extract-One '(?<body>function StrictArgumentString\(.*?\r\nend;\r\n)(?=\r\nfunction RequiredArgumentString\()' 'StrictArgumentString'
$requiredArgumentString = Extract-One '(?<body>function RequiredArgumentString\(.*?\r\nend;\r\n)(?=\r\nfunction StrictArgumentStringArray\()' 'RequiredArgumentString'
$strictArgumentBoolean = Extract-One '(?<body>function StrictArgumentBoolean\(.*?\r\nend;\r\n)(?=\r\nprocedure ValidateDesignerNumber\()' 'StrictArgumentBoolean'
$argumentBoolean = Extract-One '(?<body>function ArgumentBoolean\(.*?\r\nend;\r\n)(?=\r\nfunction StrictArgumentBoolean\()' 'ArgumentBoolean'
$requirePermission = Extract-One '(?<body>procedure RequirePermission\(.*?\r\nend;\r\n)(?=\r\nprocedure RequireFileReadPermission\()' 'RequirePermission'
$readPermission = Extract-One '(?<body>procedure RequireFileReadPermission\(.*?\r\nend;\r\n)(?=\r\nprocedure EnsureDebuggerIdle;)' 'read permission classifier'
$argumentInteger = Extract-One '(?<body>function ArgumentInteger\(.*?\r\nend;\r\n)(?=\r\nfunction DirectoryFilesResult\()' 'ArgumentInteger'
$fileRead = Extract-One "(?<body>  if SameText\(AName, 'file_read'\) or SameText\(AName, 'reference_file_read'\) then\r\n.*?)(?=  if SameText\(AName, 'code_insight_status'\) then)" 'file_read branch'
$fileWrite = Extract-One "(?<body>  if SameText\(AName, 'file_write'\) then\r\n.*?)(?=  if SameText\(AName, 'file_edit'\) then)" 'file_write branch'
$fileEdit = Extract-One "(?<body>  if SameText\(AName, 'file_edit'\) then\r\n.*?)(?=  if SameText\(AName, 'project_create'\) then)" 'file_edit branch'
$fileOpen = Extract-One "(?<body>  if SameText\(AName, 'file_open'\) or SameText\(AName, 'file_activate'\) then\r\n.*?)(?=  if SameText\(AName, 'editor_tab_close'\) then)" 'file_open and file_activate branch'
$projectCreate = Extract-One "(?<body>  if SameText\(AName, 'project_create'\) then\r\n.*?)(?=  if SameText\(AName, 'project_open'\) then)" 'project_create branch'
$projectOpen = Extract-One "(?<body>  if SameText\(AName, 'project_open'\) then\r\n.*?)(?=  if SameText\(AName, 'project_save'\) then)" 'project_open branch'
$header = @'
unit DAI.PermissionRouting.ProductionBranch;

interface

uses System.JSON, h5u.DAI.Types;

type
  TDAIMCPTools = class
    class function ListTools: TJSONArray; static;
    class function NeedsProjectContext(const AName: string; const AArguments: TJSONObject): Boolean; static;
  end;

function ResolveValidatedArguments(const AName: string; const AArguments: TJSONObject; const AContext: TDAIRequestContext): TDAIRequestContext;
function DispatchProjectMutation(const AName: string; const AArguments: TJSONObject; const AContext: TDAIRequestContext): TJSONObject;

implementation

uses System.IOUtils, System.SysUtils, ToolsAPI, h5u.DAI.OTA.Files, h5u.DAI.OTA.Helpers, h5u.DAI.OTA.Projects, h5u.DAI.OTA.ProjectOpen,
  h5u.DAI.MCP.Catalog, h5u.DAI.OTA.EditorContext, h5u.DAI.Permissions.FileGuard, h5u.DAI.Permissions.Manager, h5u.DAI.Settings;

class function TDAIMCPTools.ListTools: TJSONArray;
begin
  Result := TDAIMCPCatalog.ListTools;
end;
'@
$wrapper = @'
function ResolveValidatedArguments(const AName: string; const AArguments: TJSONObject; const AContext: TDAIRequestContext): TDAIRequestContext;
begin
  ValidateToolArguments(AName, AArguments);
  if TDAIMCPTools.NeedsProjectContext(AName, AArguments) then Result := ContextForArguments(AArguments, AContext)
  else begin Result := AContext; Result.ProjectKey := ''; end;
end;

function DispatchProjectMutation(const AName: string; const AArguments: TJSONObject; const AContext: TDAIRequestContext): TJSONObject;
var
  LContext: TDAIRequestContext;
  LFileName: string;
  LLine, LColumn: Integer;
  LUsedEditorBuffer: Boolean;
  LEditorOptions: TDAIEditorContextOptions;
  LEditorAccessCheck: TDAIEditorContextCheck;
  LEditorReadCategory: TDAIPermissionCategory;
  LEditorProjectKey: string;
  LRequestId: string;
begin
  ValidateToolArguments(AName, AArguments);
'@
$wrapper += $crlf + $dispatchContext
$footer = @'
  raise EArgumentException.Create('This isolated fixture only exposes editor_context, file_read, file_write, file_edit, file_open, file_activate, project_create and project_open.');
end;

end.
'@
$generated = ($header -replace '\r?\n', $crlf) + $crlf + $crlf +
    $argumentString + $crlf + $strictArgumentString + $crlf + $requiredArgumentString + $crlf + $strictArgumentBoolean + $crlf + $argumentBoolean + $crlf + $argumentInteger + $crlf + $validator + $crlf +
    $requirePermission + $crlf + $readPermission + $crlf + $resolver + $crlf + $needsProject + $crlf +
    $cursorContext + $crlf + $strictInteger + $crlf + $editorOptions + $crlf +
    'function NeedsProjectContext(const AName: string; const AArguments: TJSONObject): Boolean;' + $crlf +
    'begin Result := TDAIMCPTools.NeedsProjectContext(AName, AArguments); end;' + $crlf + ($wrapper -replace '\r?\n', $crlf) + $crlf +
    $editorBranch + $fileRead + $fileWrite + $fileEdit + $fileOpen + $projectCreate + $projectOpen + ($footer -replace '\r?\n', $crlf) + $crlf
foreach ($region in @($argumentString, $strictArgumentString, $requiredArgumentString, $strictArgumentBoolean, $argumentBoolean, $validator, $requirePermission, $resolver,
        $cursorContext, $strictInteger, $editorOptions, $editorBranch, $readPermission, $argumentInteger, $fileRead, $fileWrite, $fileEdit, $fileOpen, $projectCreate, $projectOpen)) {
    if (-not $generated.Contains($region)) {
        throw 'Extracted production logic must remain byte-for-byte unchanged.'
    }
}
New-Item -ItemType Directory -Force -Path $generatedDirectory | Out-Null
[IO.File]::WriteAllText((Join-Path $generatedDirectory 'DAI.PermissionRouting.ProductionBranch.pas'), $generated, $utf8Bom)
$manifest = '<assembly xmlns="urn:schemas-microsoft-com:asm.v1" manifestVersion="1.0"><trustInfo xmlns="urn:schemas-microsoft-com:asm.v3"><security><requestedPrivileges><requestedExecutionLevel level="asInvoker" uiAccess="false"/></requestedPrivileges></security></trustInfo></assembly>'
[IO.File]::WriteAllText((Join-Path $generatedDirectory 'dai-test-as-invoker.manifest'), $manifest, [Text.Encoding]::ASCII)
$resourceScript = Join-Path $generatedDirectory 'dai-test-as-invoker.rc'
[IO.File]::WriteAllText($resourceScript, '1 24 "dai-test-as-invoker.manifest"', [Text.Encoding]::ASCII)
Push-Location -LiteralPath $generatedDirectory
try {
    & (Join-Path $BdsRoot 'bin\brcc32.exe') '-fodai-test-as-invoker.res' $resourceScript
    if ($LASTEXITCODE -ne 0) {
        throw 'The isolated test manifest failed to compile.'
    }
}
finally {
    Pop-Location
}
$platforms = if ($Platform -eq 'Both') { @('Win32', 'Win64') } else { @($Platform) }
foreach ($currentPlatform in $platforms) {
    $outputDirectory = Join-Path $projectRoot "Build\Tests-PermissionRouting-$currentPlatform"
    $dcuDirectory = $outputDirectory + '-Dcu'
    New-Item -ItemType Directory -Force -Path $outputDirectory, $dcuDirectory | Out-Null
    $compilerName = if ($currentPlatform -eq 'Win64') { 'dcc64.exe' } else { 'dcc32.exe' }
    $compiler = Join-Path $BdsRoot "bin\$compilerName"
    $libraryDirectory = Join-Path $BdsRoot "lib\$currentPlatform\release"
    & $compiler '-B' '-Q' '-$B+' '-$Q+' '-$R+' "-E$outputDirectory" "-N0$dcuDirectory" "-R$generatedDirectory" `
        "-U$generatedDirectory;$fixtureDirectory;$sourceDirectory;$libraryDirectory" (Join-Path $PSScriptRoot 'Test.PermissionRouting.dpr')
    if ($LASTEXITCODE -ne 0) {
        throw "Permission routing test $currentPlatform failed to compile: $LASTEXITCODE"
    }
    & (Join-Path $outputDirectory 'Test.PermissionRouting.exe')
    if ($LASTEXITCODE -ne 0) {
        throw "Permission routing test $currentPlatform failed: $LASTEXITCODE"
    }
}
if ((Get-FileHash -LiteralPath $sourcePath -Algorithm SHA256).Hash -ne $sourceHash -or
        (Get-FileHash -LiteralPath $catalogPath -Algorithm SHA256).Hash -ne $catalogHash) {
    throw 'Production source changed during testing; rerun the production-branch tests.'
}
