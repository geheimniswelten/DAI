unit h5u.DAI.MCP.Tools;

{$IF CompilerVersion >= 36.0}  // Delphi 12+
{$TEXTBLOCK CRLF JSON}
{$IFEND}

interface

uses
  System.JSON,
  h5u.DAI.Types;

type
  TDAIMCPTools = class sealed
  public
    class function ListTools: TJSONArray; static;
    class function NeedsProjectContext(const AName: string; const AArguments: TJSONObject): Boolean; static;
    class function CallTool(const AName: string; const AArguments: TJSONObject; const AContext: TDAIRequestContext): TJSONObject; static;
  end;

implementation

uses
  System.Classes,
  System.IOUtils,
  System.Math,
  System.SysUtils,
  ToolsAPI,
  Winapi.Windows,
  h5u.DAI.Consts,
  h5u.DAI.MCP.Catalog,
  h5u.DAI.IDE.Control,
  h5u.DAI.Lifecycle.Policy,
  h5u.DAI.Runtime,
  h5u.DAI.Clients.Registration,
  h5u.DAI.Codex.Registration,
  h5u.DAI.Log,
  h5u.DAI.Options.Navigation,
  h5u.DAI.Options.Search,
  h5u.DAI.OTA.Build,
  h5u.DAI.OTA.CodeInsight,
  h5u.DAI.OTA.CursorExpression,
  h5u.DAI.OTA.Debugger,
  h5u.DAI.OTA.Designer,
  h5u.DAI.OTA.EditorContext,
  h5u.DAI.OTA.Evaluation,
  h5u.DAI.OTA.ExpressionUI,
  h5u.DAI.OTA.Files,
  h5u.DAI.OTA.Helpers,
  h5u.DAI.OTA.Messages,
  h5u.DAI.OTA.Packages,
  h5u.DAI.OTA.Palette,
  h5u.DAI.OTA.Projects,
  h5u.DAI.OTA.ProjectOpen,
  h5u.DAI.OTA.ProjectOptions,
  h5u.DAI.OTA.ProjectResources,
  h5u.DAI.OTA.Search,
  h5u.DAI.OTA.SourceBuffer,
  h5u.DAI.OTA.Stack,
  h5u.DAI.OTA.Threads,
  h5u.DAI.Permissions.FileGuard,
  h5u.DAI.Permissions.Manager,
  h5u.DAI.ProjectTools,
  h5u.DAI.Settings,
  h5u.DAI.Symbols.Service,
  h5u.DAI.Source.Search,
  h5u.DAI.Windows.Inspection,
  h5u.DAI.Windows.Interaction,
  h5u.DAI.UI;

function ArgumentString(const AArguments: TJSONObject; const AName: string; const ADefault: string = ''): string;
var
  LValue: TJSONValue;
begin
  Result := ADefault;
  if not Assigned(AArguments) then
    Exit;
  LValue := AArguments.GetValue(AName);
  if LValue is TJSONString then
    Result := TJSONString(LValue).Value;
end;

function StrictArgumentString(const AArguments: TJSONObject; const AName: string; const ADefault: string = ''): string;
var
  LValue: TJSONValue;
begin
  Result := ADefault;
  if not Assigned(AArguments) then
    Exit;
  LValue := AArguments.GetValue(AName);
  if not Assigned(LValue) then
    Exit;
  if not (LValue is TJSONString) or (LValue is TJSONNumber) then
    raise EArgumentException.Create(AName + ' muss als JSON-String angegeben werden.');
  Result := LValue.Value;
end;

function RequiredArgumentString(const AArguments: TJSONObject; const AName: string; const AAllowEmpty: Boolean = False): string;
begin
  if not Assigned(AArguments) then
    raise EArgumentException.Create(AName + ' muss ausdrücklich angegeben werden.');
  if not Assigned(AArguments.GetValue(AName)) then
    raise EArgumentException.Create(AName + ' muss ausdrücklich angegeben werden.');
  Result := StrictArgumentString(AArguments, AName);
  if not AAllowEmpty and (Trim(Result) = '') then
    raise EArgumentException.Create(AName + ' darf nicht leer sein.');
end;

function StrictArgumentStringArray(const AArguments: TJSONObject; const AName: string): TArray<string>;
var
  LArray: TJSONArray;
  LIndex: Integer;
  LValue: TJSONValue;
begin
  Result := [];
  if not Assigned(AArguments) then
    Exit;
  LValue := AArguments.GetValue(AName);
  if not Assigned(LValue) then
    Exit;
  if not (LValue is TJSONArray) then
    raise EArgumentException.Create(AName + ' muss ein JSON-Array aus Strings sein.');
  LArray := TJSONArray(LValue);
  if LArray.Count > 1000 then
    raise EArgumentException.Create(AName + ' darf höchstens 1000 Einträge enthalten.');
  SetLength(Result, LArray.Count);
  for LIndex := 0 to LArray.Count - 1 do
  begin
    if not (LArray.Items[LIndex] is TJSONString) then
      raise EArgumentException.Create(AName + ' darf nur JSON-Strings enthalten.');
    Result[LIndex] := LArray.Items[LIndex].Value;
  end;
end;

// Use a known operation name for both the permission prompt and dispatch.
function CheckedAction(const AArguments: TJSONObject; const AAllowed: array of string): string;
var
  LInput, LAction: string;
begin
  LInput := RequiredArgumentString(AArguments, 'action');
  if (Length(LInput) <= 64) and (Pos(#0, LInput) = 0) then
  begin
    LInput := LowerCase(Trim(LInput));
    for LAction in AAllowed do
      if LInput = LAction then
        Exit(LAction);
  end;
  raise EArgumentException.Create('Ungültige Aktion. Zulässig sind ' + string.Join(', ', AAllowed) + '.');
end;

function StrictArgumentInteger(const AArguments: TJSONObject; const AName: string; const ADefault, AMinimum, AMaximum: Integer): Integer;
var
  LValue: TJSONValue;
begin
  Result := ADefault;
  if Assigned(AArguments) then
  begin
    LValue := AArguments.GetValue(AName);
    if Assigned(LValue) then
      if not (LValue is TJSONNumber) or not TryStrToInt(LValue.Value, Result) then
        raise EArgumentException.Create(AName + ' muss eine JSON-Ganzzahl sein.');
  end;
  if (Result < AMinimum) or (Result > AMaximum) then
    raise EArgumentOutOfRangeException.CreateFmt('%s muss zwischen %d und %d liegen.', [AName, AMinimum, AMaximum]);
end;

function ArgumentBoolean(const AArguments: TJSONObject; const AName: string; const ADefault: Boolean): Boolean;
var
  LValue: TJSONValue;
begin
  Result := ADefault;
  if not Assigned(AArguments) then
    Exit;
  LValue := AArguments.GetValue(AName);
  if not Assigned(LValue) then
    Exit;
  if SameText(LValue.Value, 'true') then
    Result := True
  else if SameText(LValue.Value, 'false') then
    Result := False;
end;

function StrictArgumentBoolean(const AArguments: TJSONObject; const AName: string; const ADefault: Boolean): Boolean;
var
  LValue: TJSONValue;
begin
  Result := ADefault;
  if not Assigned(AArguments) then
    Exit;
  LValue := AArguments.GetValue(AName);
  if not Assigned(LValue) then
    Exit;
  if not (LValue is TJSONBool) then
    raise EArgumentException.Create(AName + ' muss als JSON-Boolean angegeben werden.');
  Result := SameText(LValue.Value, 'true');
end;

procedure ValidateDesignerNumber(const AArguments: TJSONObject; const AName: string; const ANonNegative: Boolean = False);
var
  LNumber: Double;
  LValue: TJSONValue;
begin
  if not Assigned(AArguments) then
    Exit;
  LValue := AArguments.GetValue(AName);
  if not Assigned(LValue) then
    Exit;
  if not (LValue is TJSONNumber) or
     not TryStrToFloat(LValue.Value, LNumber, TFormatSettings.Invariant) then
    raise EArgumentException.Create(AName + ' muss eine JSON-Zahl sein.');
  if IsNan(LNumber) or IsInfinite(LNumber) then
    raise EArgumentException.Create(AName + ' muss eine endliche JSON-Zahl sein.');
  if ANonNegative and (LNumber < 0) then
    raise EArgumentOutOfRangeException.Create(AName + ' darf nicht negativ sein.');
end;

procedure ValidateDesignerArguments(const AName: string; const AArguments: TJSONObject);
var
  LNames: TArray<string>;
  LName, LParentMode: string;
  LValue: TJSONValue;
begin
  // Validate argument types before a permission dialog can alter IDE selection.
  if SameText(AName, 'form_palette_list') then
  begin
    StrictArgumentString(AArguments, 'query');
    StrictArgumentString(AArguments, 'category');
    StrictArgumentBoolean(AArguments, 'include_unavailable', False);
    StrictArgumentInteger(AArguments, 'maximum_results', 500, 1, 4096);
    Exit;
  end;
  RequiredArgumentString(AArguments, 'file');
  if SameText(AName, 'form_components_search') then
  begin
    StrictArgumentString(AArguments, 'query');
    StrictArgumentString(AArguments, 'class_name');
    StrictArgumentString(AArguments, 'parent');
    StrictArgumentBoolean(AArguments, 'use_regex', False);
    StrictArgumentBoolean(AArguments, 'case_sensitive', False);
    StrictArgumentInteger(AArguments, 'maximum_results', 100, 1, 4096);
    Exit;
  end;
  if SameText(AName, 'form_components_select') then
  begin
    if not Assigned(AArguments.GetValue('components')) then
      raise EArgumentException.Create('components muss ausdrücklich angegeben werden.');
    LNames := StrictArgumentStringArray(AArguments, 'components');
    if Length(LNames) = 0 then
      raise EArgumentException.Create('components darf nicht leer sein.');
    for LName in LNames do
      if Trim(LName) = '' then
        raise EArgumentException.Create('components darf keine leeren Namen enthalten.');
    StrictArgumentBoolean(AArguments, 'add_to_selection', False);
    StrictArgumentBoolean(AArguments, 'focus', True);
    Exit;
  end;
  if not SameText(AName, 'form_component_create') then
    RequiredArgumentString(AArguments, 'component');
  if SameText(AName, 'form_component_delete') then
    Exit;
  if SameText(AName, 'form_component_properties') then
  begin
    LNames := StrictArgumentStringArray(AArguments, 'properties');
    for LName in LNames do
      if Trim(LName) = '' then
        raise EArgumentException.Create('properties darf keine leeren Namen enthalten.');
    Exit;
  end;
  if SameText(AName, 'form_component_set_property') then
  begin
    RequiredArgumentString(AArguments, 'property');
    LValue := AArguments.GetValue('value');
    if not Assigned(LValue) then
      raise EArgumentException.Create('value muss ausdrücklich angegeben werden.');
    if not ((LValue is TJSONString) or (LValue is TJSONNumber) or
            (LValue is TJSONBool) or (LValue is TJSONNull)) then
      raise EArgumentException.Create('value muss ein JSON-String, eine Zahl, ein Boolean oder null sein.');
    if LValue is TJSONNumber then
      ValidateDesignerNumber(AArguments, 'value');
    Exit;
  end;
  StrictArgumentString(AArguments, 'parent');
  LParentMode := StrictArgumentString(AArguments, 'parent_mode', 'explicit');
  if not SameText(LParentMode, 'explicit') and not SameText(LParentMode, 'selected') and
     not SameText(LParentMode, 'selected_parent') and not SameText(LParentMode, 'root') then
    raise EArgumentException.Create('parent_mode muss explicit, selected, selected_parent oder root sein.');
  if SameText(AName, 'form_component_create') then
  begin
    RequiredArgumentString(AArguments, 'class_name');
    StrictArgumentString(AArguments, 'name');
    StrictArgumentInteger(AArguments, 'x', -1, -1, MaxInt);
    StrictArgumentInteger(AArguments, 'y', -1, -1, MaxInt);
    StrictArgumentInteger(AArguments, 'width', -1, -1, MaxInt);
    StrictArgumentInteger(AArguments, 'height', -1, -1, MaxInt);
    StrictArgumentBoolean(AArguments, 'select', True);
  end
  else
  begin
    ValidateDesignerNumber(AArguments, 'x');
    ValidateDesignerNumber(AArguments, 'y');
    ValidateDesignerNumber(AArguments, 'width', True);
    ValidateDesignerNumber(AArguments, 'height', True);
  end;
end;

function ArgumentInteger(const AArguments: TJSONObject; const AName: string; const ADefault: Integer): Integer;
var
  LNumber: Double;
  LValue: TJSONValue;
begin
  Result := ADefault;
  if not Assigned(AArguments) then
    Exit;
  LValue := AArguments.GetValue(AName);
  if Assigned(LValue) then
    if TryStrToFloat(LValue.Value, LNumber, TFormatSettings.Invariant) then
      Result := Trunc(LNumber);
end;

function DirectoryFilesResult(const AArguments: TJSONObject; const ADirectory: string): TJSONObject;
var
  LFiles: TJSONArray;
begin
  LFiles := TDAIFileService.DirectoryFiles(ADirectory,
    ArgumentString(AArguments, 'search_pattern', '*'),
    ArgumentBoolean(AArguments, 'recursive', True),
    ArgumentInteger(AArguments, 'maximum_count', 5000),
    StrictArgumentString(AArguments, 'filename_regex'),
    StrictArgumentString(AArguments, 'content_query'),
    StrictArgumentBoolean(AArguments, 'content_use_regex', False),
    StrictArgumentBoolean(AArguments, 'case_sensitive', False),
    StrictArgumentBoolean(AArguments, 'whole_word', False));
  try
    Result := TJSONObject.Create;
  except
    LFiles.Free;
    raise;
  end;
  Result.AddPair('files', LFiles);
end;

function ArgumentUInt32(const AArguments: TJSONObject; const AName: string; const ADefault: Cardinal = 0): Cardinal;
var
  LNumber: UInt64;
  LValue: TJSONValue;
begin
  Result := ADefault;
  if not Assigned(AArguments) then
    Exit;
  LValue := AArguments.GetValue(AName);
  if not Assigned(LValue) then
    Exit;
  if not (LValue is TJSONNumber) then
    raise EArgumentException.Create(AName + ' muss eine vorzeichenlose 32-Bit-Ganzzahl sein.');
  if not TryStrToUInt64(LValue.Value, LNumber) then
    raise EArgumentException.Create(AName + ' muss eine vorzeichenlose 32-Bit-Ganzzahl sein.');
  if LNumber > High(Cardinal) then
    raise EArgumentOutOfRangeException.Create(AName + ' überschreitet eine 32-Bit-ID.');
  Result := Cardinal(LNumber);
end;

function ArgumentStringArray(const AArguments: TJSONObject; const AName: string): TArray<string>;
var
  LArray: TJSONArray;
  LIndex: Integer;
begin
  Result := [];
  if not Assigned(AArguments) then
    Exit;
  if not Assigned(AArguments.GetValue(AName)) then
    Exit;
  LArray := AArguments.GetValue<TJSONArray>(AName);
  if not Assigned(LArray) then
    Exit;

  SetLength(Result, LArray.Count);
  for LIndex := 0 to LArray.Count - 1 do
    Result[LIndex] := LArray.Items[LIndex].Value;
end;

procedure ValidateToolArguments(const AName: string; const AArguments: TJSONObject);
var
  LProperties, LSchema, LTool: TJSONObject;
  LPair: TJSONPair;
  LTools: TJSONArray;
  LToolValue: TJSONValue;
begin
  LTools := TDAIMCPTools.ListTools;
  try
    for LToolValue in LTools do
      if LToolValue is TJSONObject then
      begin
        LTool := TJSONObject(LToolValue);
        if not SameText(LTool.GetValue<string>('name', ''), AName) then
          Continue;
        if not Assigned(AArguments) then
          Exit;
        LSchema := LTool.GetValue<TJSONObject>('inputSchema', nil);
        if not Assigned(LSchema) then
          raise EConvertError.Create('Das MCP-Werkzeug besitzt kein gültiges Eingabeschema.');
        LProperties := LSchema.GetValue<TJSONObject>('properties', nil);
        for LPair in AArguments do
        begin
          if Assigned(LProperties) then
            if Assigned(LProperties.GetValue(LPair.JsonString.Value)) then
              Continue;
          raise EArgumentException.CreateFmt('Unbekanntes Argument für %s: %s', [AName, LPair.JsonString.Value]);
        end;
        Exit;
      end;
    raise EArgumentException.CreateFmt('Unbekanntes MCP-Werkzeug: %s', [AName]);
  finally
    LTools.Free;
  end;
end;

procedure RequirePermission(const ACategory: TDAIPermissionCategory; const AOperation: string; const AResource: string; const AContext: TDAIRequestContext);
begin
  if not TDAIPermissionManager.Instance.Authorize(ACategory, AOperation, AResource, AContext) then
    raise EAbort.Create('Die Operation wurde durch die DAI-Berechtigungsrichtlinie verweigert.');
end;

procedure RequireFileReadPermission(const AOperation, AResource: string; const AContext: TDAIRequestContext);
begin
  if TDAIOTA.IsAlwaysReadableReference(TDAISettings.Instance.ExpandPath(AResource)) then
    RequirePermission(pcReferenceRead, AOperation, AResource, AContext)
  else
    RequirePermission(pcProjectRead, AOperation, AResource, AContext);
end;

procedure EnsureDebuggerIdle;
var
  LDebugger: IOTADebuggerServices;
begin
  TDAIOTA.RunOnMainThread(
    procedure
    begin
      if Supports(BorlandIDEServices, IOTADebuggerServices, LDebugger) and Assigned(LDebugger.CurrentProcess) and
         not (LDebugger.CurrentProcess.ProcessState in [psNothing, psTerminated, psNoProcess]) then
        raise EInvalidOperation.Create('Ein Debuggerprozess ist bereits aktiv. Verwenden Sie debugger_control oder project_stop.');
    end);
end;

procedure AddIndexContext(const AResult: TJSONObject);
var
  LSummary: TJSONValue;
begin
  try
    LSummary := TDAISymbolService.ContextSummary;
  except
    // Optional discovery metadata must not break the IDE's basic status response.
    LSummary := TJSONNull.Create;
  end;
  AResult.AddPair('indexes', LSummary);
end;

procedure AddProjectIndexSummaries(const AProjects: TJSONArray);
var
  LValue, LFileValue, LSummary: TJSONValue;
  LProject: TJSONObject;
  LFileName: string;
begin
  if AProjects = nil then
    Exit;
  for LValue in AProjects do
  begin
    if not (LValue is TJSONObject) then
      Continue;
    LProject := TJSONObject(LValue);
    LFileValue := LProject.GetValue('file');
    LFileName := '';
    if LFileValue is TJSONString then
      LFileName := LFileValue.Value;
    LSummary := nil;
    if Trim(LFileName) <> '' then
      try
        LSummary := TDAISymbolService.IndexSummary('project', LFileName);
      except
        // Preserve all project metadata even when its optional index cannot be inspected.
        LSummary := nil;
      end;
    if LSummary = nil then
      LSummary := TJSONNull.Create;
    LProject.AddPair('index', LSummary);
  end;
end;

function ToolStatus(const AContext: TDAIRequestContext): TJSONObject;
var
  LPermissions, LLifecycle: TJSONObject;
  LCategory: TDAIPermissionCategory;
  LAllowed: Boolean;
  LReason: string;
begin
  LPermissions := TJSONObject.Create;
  for LCategory := Low(TDAIPermissionCategory) to High(TDAIPermissionCategory) do
    LPermissions.AddPair(
      DAIPermissionCategoryKey(LCategory),
      DAIPermissionLevelKey(TDAIPermissionManager.Instance.GetEffectiveLevel(LCategory, AContext))
    );

  Result := TJSONObject.Create;
  Result.AddPair('name', 'DAI');
  Result.AddPair('display_name', 'Delphi AI');
  Result.AddPair('enabled', TJSONBool.Create(TDAISettings.Instance.Enabled));
  Result.AddPair('active', TJSONBool.Create(TDAIRuntime.ServerActive));
  Result.AddPair('ide_architecture', CDAIIDEArchitecture);
  Result.AddPair('ide_process_id', TJSONNumber.Create(Int64(GetCurrentProcessId)));
  Result.AddPair('ide_executable', GetModuleName(0));
  Result.AddPair('package_file', GetModuleName(FindHInstance(@ToolStatus)));
  Result.AddPair('package_registry_key', 'HKEY_CURRENT_USER\' + TPath.GetDirectoryName(TDAISettings.Instance.RegistryRoot).TrimLeft(['\']) + '\' +
    CDAIKnownPackagesKey);
  if TDAIRuntime.ServerActive then
    Result.AddPair('port', TJSONNumber.Create(TDAIRuntime.ServerPort))
  else
    Result.AddPair('port', TJSONNumber.Create(TDAISettings.Instance.Port));
  Result.AddPair('configured_port', TJSONNumber.Create(TDAISettings.Instance.Port));
  Result.AddPair('server_name', DAIRegistrationServerName(TDAISettings.Instance.UseSharedConnectionSettings, TDAISettings.Instance.RegistryRoot));
  Result.AddPair('launcher_server', DAIRegistrationLauncherName(TDAISettings.Instance.UseSharedConnectionSettings, TDAISettings.Instance.RegistryRoot));
  if TDAISettings.Instance.UseSharedConnectionSettings then
    Result.AddPair('connection_scope', 'shared')
  else
    Result.AddPair('connection_scope', 'ide_profile');
  Result.AddPair('active_project', TDAIOTA.ActiveProjectFileName);
  Result.AddPair('thread_id', AContext.ThreadId);
  Result.AddPair('transport_session_id', AContext.TransportSessionId);
  Result.AddPair('permissions', LPermissions);
  LAllowed := TDAILifecyclePolicy.ReadAllowed(LReason);
  LLifecycle := TJSONObject.Create;
  Result.AddPair('lifecycle_control', LLifecycle);
  LLifecycle.AddPair('allowed', TJSONBool.Create(LAllowed));
  LLifecycle.AddPair('reason', LReason);
  LLifecycle.AddPair('scope', 'windows_user');
  AddIndexContext(Result);
end;

function ContextForArguments(const AArguments: TJSONObject; const AContext: TDAIRequestContext): TDAIRequestContext;
var
  LFileName: string;
  LProject: IOTAProject;
  LProjectName: string;
  LRoot: string;
  LBestLength: Integer;
begin
  Result := AContext;
  LProjectName := ArgumentString(AArguments, 'project');
  if LProjectName <> '' then
  begin
    LProject := TDAIOTA.ProjectByNameOrPath(LProjectName);
    if Assigned(LProject) then
      Result.ProjectKey := TDAIOTA.ProjectFileName(LProject);
    Exit;
  end;
  LFileName := ArgumentString(AArguments, 'file');
  if LFileName = '' then
    LFileName := ArgumentString(AArguments, 'directory');
  if LFileName = '' then
    Exit;
  LFileName := TDAISettings.Instance.ExpandPath(LFileName);
  LProject := TDAIOTA.ProjectByNameOrPath('');
  if Assigned(LProject) and TDAIOTA.ProjectContainsFile(LProject, LFileName) then
  begin
    Result.ProjectKey := TDAIOTA.ProjectFileName(LProject);
    Exit;
  end;
  LBestLength := 0;
  for LProject in TDAIOTA.Projects do
  begin
    if TDAIOTA.ProjectContainsFile(LProject, LFileName) then
    begin
      Result.ProjectKey := TDAIOTA.ProjectFileName(LProject);
      Exit;
    end;
    LRoot := TPath.GetDirectoryName(TDAIOTA.ProjectFileName(LProject));
    if (Length(LRoot) > LBestLength) and (TDAIOTA.IsPathWithin(LFileName, LRoot) or TDAIOTA.SameFile(LFileName, LRoot)) then
    begin
      LBestLength := Length(LRoot);
      Result.ProjectKey := TDAIOTA.ProjectFileName(LProject);
    end;
  end;
end;

function CursorFileContext(const AFileName: string; const AContext: TDAIRequestContext): TDAIRequestContext;
var
  LArguments: TJSONObject;
begin
  LArguments := TJSONObject.Create;
  try
    LArguments.AddPair('file', AFileName);
    Result := ContextForArguments(LArguments, AContext);
  finally
    LArguments.Free;
  end;
end;

function EditorContextArguments(const AArguments: TJSONObject): TDAIEditorContextOptions;
var
  LMode: string;
begin
  LMode := StrictArgumentString(AArguments, 'mode', 'position');
  if SameText(LMode, 'position') then
    Result.Mode := ecPosition
  else if SameText(LMode, 'lines') then
    Result.Mode := ecLines
  else if SameText(LMode, 'enclosing') then
    Result.Mode := ecEnclosing
  else if SameText(LMode, 'adjacent_blocks') then
    Result.Mode := ecAdjacentBlocks
  else
    raise EArgumentException.Create('mode muss position, lines, enclosing oder adjacent_blocks sein.');
  Result.IncludeOpenFiles := StrictArgumentBoolean(AArguments, 'include_open_files', False);
  Result.IncludeSelection := StrictArgumentBoolean(AArguments, 'include_selection', False);
  Result.LinesBefore := StrictArgumentInteger(AArguments, 'lines_before', 5, 0, 200);
  Result.LinesAfter := StrictArgumentInteger(AArguments, 'lines_after', 5, 0, 200);
  Result.BlocksBefore := StrictArgumentInteger(AArguments, 'blocks_before', 1, 0, 10);
  Result.BlocksAfter := StrictArgumentInteger(AArguments, 'blocks_after', 1, 0, 10);
  Result.MaximumCharacters := StrictArgumentInteger(AArguments, 'maximum_characters', 16000, 1, 65536);
end;

function EvaluationArguments(const AArguments: TJSONObject; out AUseCursor: Boolean): TDAIEvaluationRequest;
var
  LHasExpression, LHasFile, LHasLine: Boolean;
begin
  Result := Default(TDAIEvaluationRequest);
  AUseCursor := StrictArgumentBoolean(AArguments, 'use_cursor', False);
  LHasExpression := False;
  LHasFile := False;
  LHasLine := False;
  if Assigned(AArguments) then
  begin
    LHasExpression := Assigned(AArguments.GetValue('expression'));
    LHasFile := Assigned(AArguments.GetValue('source_file'));
    LHasLine := Assigned(AArguments.GetValue('line'));
  end;
  if AUseCursor then
  begin
    if LHasExpression or LHasFile or LHasLine then
      raise EArgumentException.Create('use_cursor darf nicht mit expression, source_file oder line kombiniert werden.');
  end
  else
    Result.Expression := RequiredArgumentString(AArguments, 'expression');
  if LHasFile <> LHasLine then
    raise EArgumentException.Create('source_file und line müssen gemeinsam angegeben werden.');
  if LHasFile then
  begin
    Result.SourceFile := RequiredArgumentString(AArguments, 'source_file');
    Result.Line := StrictArgumentInteger(AArguments, 'line', 0, 1, MaxInt);
  end;
  Result.ProcessId := ArgumentUInt32(AArguments, 'process_id');
  Result.ThreadId := ArgumentUInt32(AArguments, 'thread_id');
  Result.SideEffects := LowerCase(Trim(StrictArgumentString(AArguments, 'side_effects', 'none')));
  if (Result.SideEffects <> 'none') and (Result.SideEffects <> 'properties') and (Result.SideEffects <> 'all') then
    raise EArgumentException.Create('side_effects muss none, properties oder all sein.');
  Result.FormatSpecifiers := StrictArgumentString(AArguments, 'format_specifiers');
  Result.MaximumCharacters := StrictArgumentInteger(AArguments, 'maximum_characters', 4096, 1, 65536);
  Result.TimeoutMs := StrictArgumentInteger(AArguments, 'timeout_ms', 5000, 100, 30000);
end;

function RequireIndexAccess(const AScope: string; const AWrite: Boolean; const AContext: TDAIRequestContext): string;
var
  LSnapshot: TJSONObject;
  LProjects: TJSONArray;
  LContext: TDAIRequestContext;
  LProject: TJSONValue;

  procedure RequireCurrent;
  begin
    if LProjects.Count = 0 then
    begin
      RequirePermission(pcReferenceRead, 'Delphi-/GetIt-Deklarationsindex lesen', '', LContext);
      if AWrite then
        RequirePermission(pcIDEOptions, 'Gemeinsamen DAI-Deklarationsindex erstellen, aktualisieren oder löschen', '', LContext);
    end
    else
    begin
      RequirePermission(pcProjectRead, 'Deklarationsindex und seine Projektquellen lesen', '', LContext);
      if AWrite then
        RequirePermission(pcProjectWrite, 'Projekt-Deklarationsindex erstellen, aktualisieren oder löschen', '', LContext);
    end;
  end;

begin
  LSnapshot := TDAISymbolService.PermissionSnapshot(AScope);
  try
    Result := LSnapshot.GetValue<string>('identity', '');
    LProjects := LSnapshot.GetValue<TJSONArray>('projects');
    LContext := AContext;
    if LProjects.Count = 0 then
      LContext.ProjectKey := ''
    else
      LContext.ProjectKey := TDAIPermissionManager.OpenGroupKey;
    // Keep the entire membership snapshot for validation, while asking
    // only once per category when the group supplies a single policy.
    if (LProjects.Count = 0) or (LContext.ProjectKey <> '') then
      RequireCurrent
    else
      for LProject in LProjects do
      begin
        LContext.ProjectKey := LProject.Value;
        RequireCurrent;
      end;
  finally
    LSnapshot.Free;
  end;
end;

class function TDAIMCPTools.NeedsProjectContext(const AName: string; const AArguments: TJSONObject): Boolean;
begin
  Result := not (SameText(AName, 'ide_windows_list') or SameText(AName, 'ide_dialog_inspect') or
    SameText(AName, 'ide_dialog_click') or SameText(AName, 'ide_dialog_close') or
    SameText(AName, 'ide_window_control') or SameText(AName, 'project_open') or
    SameText(AName, 'ui_window_inspect') or SameText(AName, 'ui_send_keys') or SameText(AName, 'ui_control_click'));
end;

class function TDAIMCPTools.CallTool(const AName: string; const AArguments: TJSONObject; const AContext: TDAIRequestContext): TJSONObject;
var
  LAction, LImageSource: string;
  LIndexScope, LIndexIdentity: string;
  LIndexParameters: TJSONObject;
  LBuildFirst: Boolean;
  LClient: string;
  LCursorResult: TJSONObject;
  LContext: TDAIRequestContext;
  LDebuggerContext: TDAIRequestContext;
  LEditorOptions: TDAIEditorContextOptions;
  LEditorAccessCheck: TDAIEditorContextCheck;
  LEditorReadCategory: TDAIPermissionCategory;
  LEditorProjectKey: string;
  LEvaluationRequest: TDAIEvaluationRequest;
  LExpressionUIRequest: TDAIExpressionUIRequest;
  LFileName: string;
  LLine, LColumn: Integer;
  LSearchRoot: string;
  LInitiallyAuthorizedProjectKey: string;
  LSearchWorkspace: Boolean;
  LProjectObject: IOTAProject;
  LResourceChange: TDAIProjectResourceChange;
  LProject: string;
  LExtensionId, LExtensionTool: string;
  LExtensionArguments: TJSONValue;
  LPackageTarget: TDAIPackageTarget;
  LOptionConfiguration, LOptionPlatform, LOptionName, LOptionValue, LMergeMode: string;
  LOptionNames: TArray<string>;
  LMaximumOptions: Integer;
  LNavigationRequest: TDAIOptionsNavigationRequest;
  LOptionsQuery, LOptionsScope, LRequestId: string;
  LSearchOptions: TDAISourceSearchOptions;
  LSearchPlan: TDAISourceSearchPlan;
  LSearchProjectKey: string;
  LUsedEditorBuffer: Boolean;
  LUseCursor: Boolean;
  LNewValue: string;
  LWithDebugger: Boolean;
begin
  // Reject undeclared selectors before they can influence permission ownership.
  ValidateToolArguments(AName, AArguments);
  if NeedsProjectContext(AName, AArguments) then
    LContext := ContextForArguments(AArguments, AContext)
  else
  begin
    LContext := AContext;
    LContext.ProjectKey := '';
  end;
  TDAILog.Access('MCP tools/call: ' + AName);

  if SameText(AName, 'project_tools_list') or SameText(AName, 'project_tool_call') then
  begin
    LProjectObject := TDAIOTA.ProjectByNameOrPath(StrictArgumentString(AArguments, 'project'));
    if not Assigned(LProjectObject) then
      raise EArgumentException.Create('Das ausgewählte Projekt ist nicht in dieser IDE geladen.');
    LProject := TDAIOTA.ProjectFileName(LProjectObject);
    LProjectObject := nil;
    LContext.ProjectKey := LProject;
    LExtensionArguments := nil;
    if SameText(AName, 'project_tool_call') then
    begin
      LExtensionId := RequiredArgumentString(AArguments, 'extension');
      LExtensionTool := RequiredArgumentString(AArguments, 'tool');
      LExtensionArguments := AArguments.GetValue('arguments');
      if not (LExtensionArguments is TJSONObject) then
        raise EArgumentException.Create('arguments muss ausdrücklich als JSON-Objekt angegeben werden.');
      if Length(LExtensionArguments.ToJSON) > 65536 then
        raise EArgumentException.Create('Die Argumente der Projekt-Erweiterung sind zu groß.');
    end;
    RequirePermission(pcProjectRead, 'Werkzeuge einer Projekterweiterung lesen und verwenden', LProject, LContext);
    if SameText(AName, 'project_tools_list') then
      Exit(TDAIProjectTools.ListTools(LProject));
    Exit(TDAIProjectTools.CallTool(LProject, LExtensionId, LExtensionTool, TJSONObject(LExtensionArguments),
      procedure
      begin
        RequirePermission(pcProjectWrite, 'Projektwerkzeug ausführen: ' + LExtensionId + '/' + LExtensionTool, LProject, LContext);
      end));
  end;

  if SameText(AName, 'ide_status') then
  begin
    RequirePermission(pcReferenceRead, 'Status der Delphi-IDE lesen', '', LContext);
    Exit(ToolStatus(LContext));
  end;

  if SameText(AName, 'ide_ai_status') then
  begin
    RequirePermission(pcReferenceRead, 'Verfügbare OTA-KI-Provider lesen', '', LContext);
    Exit(TDAISymbolService.AIStatus);
  end;

  if SameText(AName, 'project_index_status') then
  begin
    RequirePermission(pcReferenceRead, 'Status der Deklarationsindizes lesen', '', LContext);
    LRequestId := StrictArgumentString(AArguments, 'request_id');
    if LRequestId <> '' then
    begin
      Result := TDAISymbolService.JobStatus(LRequestId);
      // Public project status is metadata only; project error texts may contain source details.
      if not SameText(Result.GetValue<string>('scope', ''), 'delphi') and not SameText(Result.GetValue<string>('scope', ''), 'getit') then
      begin
        Result.RemovePair('errors').Free;
        Result.RemovePair('error').Free;
        Result.AddPair('error_details_omitted', TJSONBool.Create(True));
      end;
      Exit;
    end;
    Exit(TDAISymbolService.ListIndexes);
  end;

  if SameText(AName, 'project_index_build') or SameText(AName, 'project_index_delete') or
    SameText(AName, 'symbols_search') or SameText(AName, 'symbols_query') then
  begin
    LIndexScope := StrictArgumentString(AArguments, 'scope', 'group');
    LIndexIdentity := RequireIndexAccess(LIndexScope,
      SameText(AName, 'project_index_build') or SameText(AName, 'project_index_delete'), LContext);
    if SameText(AName, 'project_index_build') then
      Exit(TDAISymbolService.Build(LIndexScope, LIndexIdentity));
    if SameText(AName, 'project_index_delete') then
      Exit(TDAISymbolService.Delete(LIndexScope, LIndexIdentity));
    if SameText(AName, 'symbols_search') then
      Exit(TDAISymbolService.Search(LIndexScope, RequiredArgumentString(AArguments, 'query'),
        StrictArgumentString(AArguments, 'visibility', 'all'), ArgumentInteger(AArguments, 'maximum_results', 100), LIndexIdentity));
    LIndexParameters := AArguments.GetValue<TJSONObject>('parameters', nil);
    if Assigned(AArguments.GetValue('parameters')) and not Assigned(LIndexParameters) then
      raise EArgumentException.Create('parameters muss ein JSON-Objekt sein.');
    Exit(TDAISymbolService.Query(LIndexScope, RequiredArgumentString(AArguments, 'sql'), LIndexParameters,
      ArgumentInteger(AArguments, 'maximum_rows', 100), LIndexIdentity));
  end;

  if SameText(AName, 'ide_window_control') then
  begin
    LAction := CheckedAction(AArguments, ['minimize', 'restore', 'foreground', 'background', 'close']);
    if LAction = 'close' then
      TDAIIDEControl.RequireClosePermission;
    RequirePermission(pcIDEOptions, 'Delphi-IDE-Fenster steuern: ' + LAction, '', LContext);
    if LAction = 'close' then
      RequirePermission(pcExecute, 'Delphi-IDE normal schließen', '', LContext);
    Exit(TDAIIDEControl.Control(LAction));
  end;

  if SameText(AName, 'ide_logs_read') then
  begin
    LContext.ProjectKey := '';
    RequirePermission(pcProjectRead, 'IDE-Compiler- oder Debuggerlog lesen', '', LContext);
    Exit(TDAIMessageService.Read(ArgumentString(AArguments, 'source', 'build'), ArgumentInteger(AArguments, 'last_count', 50),
      ArgumentInteger(AArguments, 'index', -1), ArgumentInteger(AArguments, 'maximum_characters', 20000)));
  end;

  if SameText(AName, 'ide_windows_list') or SameText(AName, 'debugger_windows_list') then
  begin
    if SameText(AName, 'debugger_windows_list') then
    begin
      LContext.ProjectKey := '';
      RequirePermission(pcExecute, 'Fenster des Debuggerprozesses lesen', '', LContext);
    end
    else
      RequirePermission(pcReferenceRead, 'Fenster und Controls der IDE lesen', '', LContext);
    if SameText(AName, 'ide_windows_list') then
      Exit(TDAIWindowService.IDEWindows(ArgumentBoolean(AArguments, 'include_children', True),
        ArgumentInteger(AArguments, 'maximum_windows', 100), ArgumentInteger(AArguments, 'maximum_controls', 500),
        ArgumentInteger(AArguments, 'timeout_ms', 2000)));
    Exit(TDAIWindowService.DebuggerWindows(ArgumentBoolean(AArguments, 'include_children', True),
      ArgumentInteger(AArguments, 'maximum_windows', 100), ArgumentInteger(AArguments, 'maximum_controls', 500),
      ArgumentInteger(AArguments, 'timeout_ms', 2000)));
  end;

  if SameText(AName, 'source_search') then
  begin
    LSearchOptions := Default(TDAISourceSearchOptions);
    LSearchOptions.FilePatterns := ArgumentStringArray(AArguments, 'file_patterns');
    LSearchOptions.UseRegex := StrictArgumentBoolean(AArguments, 'use_regex', False);
    LSearchOptions.FilenameRegex := StrictArgumentString(AArguments, 'filename_regex');
    LSearchOptions.CaseSensitive := ArgumentBoolean(AArguments, 'case_sensitive', False);
    LSearchOptions.WholeWord := ArgumentBoolean(AArguments, 'whole_word', False);
    LSearchOptions.InterfacesOnly := ArgumentBoolean(AArguments, 'interfaces_only', True);
    LSearchOptions.MaximumResults := ArgumentInteger(AArguments, 'maximum_results', 200);
    LSearchOptions.MaximumFiles := ArgumentInteger(AArguments, 'maximum_files', 10000);
    LSearchOptions.TimeoutMs := ArgumentInteger(AArguments, 'timeout_ms', 5000);
    LSearchPlan := TDAISourceSearchService.Prepare(ArgumentString(AArguments, 'scope', 'all'), ArgumentString(AArguments, 'project'),
      ArgumentString(AArguments, 'directory'), LSearchOptions.TimeoutMs);
    LSearchWorkspace := False;
    for LSearchRoot in LSearchPlan.Roots do
      if TDAIOTA.IsReadOnlyReferenceFile(IncludeTrailingPathDelimiter(LSearchRoot)) or
         TDAIOTA.IsAlwaysReadableReference(LSearchRoot) then
        RequireFileReadPermission('Referenzquelltexte durchsuchen', LSearchRoot, LContext)
      else
        LSearchWorkspace := True;
    if LSearchWorkspace then
    begin
      LSearchProjectKey := TDAIPermissionManager.OpenGroupKey;
      if LSearchProjectKey <> '' then
      begin
        LContext.ProjectKey := LSearchProjectKey;
        RequirePermission(pcProjectRead, 'Projektquelltexte durchsuchen', LSearchProjectKey, LContext);
      end
      else if Length(LSearchPlan.ProjectKeys) = 0 then
        RequirePermission(pcProjectRead, 'Projektgruppenverzeichnis durchsuchen', LSearchPlan.Directory, LContext)
      else
        for LSearchProjectKey in LSearchPlan.ProjectKeys do
        begin
          LContext.ProjectKey := LSearchProjectKey;
          if not TDAIOTA.IsAlwaysReadableReference(LSearchProjectKey) then
            RequirePermission(pcProjectRead, 'Projektquelltexte durchsuchen', LContext.ProjectKey, LContext);
        end;
    end;
    Exit(TDAISourceSearchService.SearchPrepared(ArgumentString(AArguments, 'query'), LSearchPlan, LSearchOptions));
  end;

  if SameText(AName, 'open_files_list') then
  begin
    RequirePermission(pcReferenceRead, 'Liste der aktuell geöffneten Dateien lesen', '', LContext);
    Result := TJSONObject.Create;
    Result.AddPair('files', TDAIFileService.OpenFiles);
    Exit;
  end;

  if SameText(AName, 'editor_context') then
  begin
    LEditorOptions := EditorContextArguments(AArguments);
    LFileName := '';
    if (LEditorOptions.Mode <> ecPosition) or LEditorOptions.IncludeSelection then
    begin
      LFileName := TDAIEditorContextService.CurrentFileName;
      if LFileName <> '' then
      begin
        LContext.ProjectKey := TDAIOTA.ActiveProjectFileName;
        LContext := CursorFileContext(LFileName, LContext);
        LEditorProjectKey := LContext.ProjectKey;
        LEditorReadCategory := pcProjectRead;
        if TDAIOTA.IsAlwaysReadableReference(LFileName) then
          LEditorReadCategory := pcReferenceRead;
        RequirePermission(LEditorReadCategory, 'Kontext im aktiven Editor lesen', LFileName, LContext);
        LEditorAccessCheck :=
          function(const AFileName: string): Boolean
          var
            LCaptureContext: TDAIRequestContext;
          begin
            // A permission prompt can outlive the active project or a change of reference roots.
            if TDAIOTA.IsAlwaysReadableReference(AFileName) then
              Exit(LEditorReadCategory = pcReferenceRead);
            if LEditorReadCategory <> pcProjectRead then
              Exit(False);
            LCaptureContext := AContext;
            LCaptureContext.ProjectKey := TDAIOTA.ActiveProjectFileName;
            LCaptureContext := CursorFileContext(AFileName, LCaptureContext);
            Result := SameText(LCaptureContext.ProjectKey, LEditorProjectKey);
          end;
      end;
    end;
    Exit(TDAIEditorContextService.Read(LFileName, LEditorOptions, LEditorAccessCheck));
  end;

  if SameText(AName, 'projects_list') then
  begin
    RequirePermission(pcReferenceRead, 'Projekte und Projektpfade der aktuellen Projektgruppe lesen', '', LContext);
    Result := TJSONObject.Create;
    Result.AddPair('projects', TDAIFileService.Projects);
    AddIndexContext(Result);
    AddProjectIndexSummaries(Result.GetValue<TJSONArray>('projects'));
    Exit;
  end;

  if SameText(AName, 'project_files_list') then
  begin
    LProject := ArgumentString(AArguments, 'project');
    RequirePermission(pcProjectRead, 'Dateien eines Projekts lesen', LProject, LContext);
    Result := TJSONObject.Create;
    Result.AddPair('files', TDAIFileService.ProjectFiles(LProject));
    Exit;
  end;

  if SameText(AName, 'project_directory_files_list') then
  begin
    LProject := ArgumentString(AArguments, 'project');
    RequirePermission(pcProjectRead, 'Dateien im Projektverzeichnis auflisten', LProject, LContext);
    LProjectObject := TDAIOTA.ProjectByNameOrPath(LProject);
    if not Assigned(LProjectObject) then
      raise EArgumentException.Create('Das angegebene Projekt ist nicht geöffnet.');
    LFileName := LProjectObject.FileName;
    Exit(DirectoryFilesResult(AArguments, TPath.GetDirectoryName(LFileName)));
  end;

  if SameText(AName, 'directory_files_list') then
  begin
    LFileName := ArgumentString(AArguments, 'directory');
    RequireFileReadPermission('Freigegebenes Verzeichnis auflisten', LFileName, LContext);
    Exit(DirectoryFilesResult(AArguments, LFileName));
  end;

  if SameText(AName, 'reference_roots_list') then
  begin
    RequirePermission(pcReferenceRead, 'Delphi-, Demo-, GetIt- und zusätzliche Referenzpfade lesen', '', LContext);
    Result := TJSONObject.Create;
    Result.AddPair('roots', TDAIFileService.ReferenceRoots);
    Exit;
  end;

  if SameText(AName, 'reference_files_list') then
  begin
    LFileName := ArgumentString(AArguments, 'directory');
    RequireFileReadPermission('Dateien eines schreibgeschützten Referenzpfads auflisten', LFileName, LContext);
    Exit(DirectoryFilesResult(AArguments, LFileName));
  end;

  if SameText(AName, 'file_read') or SameText(AName, 'reference_file_read') then
  begin
    LFileName := ArgumentString(AArguments, 'file');
    RequireFileReadPermission('Dateiinhalt lesen', LFileName, LContext);
    Exit(TDAIFileService.ReadFile(LFileName, ArgumentInteger(AArguments, 'maximum_characters', 0),
      ArgumentBoolean(AArguments, 'interfaces_only', True), SameText(AName, 'file_read')));
  end;

  if SameText(AName, 'code_insight_status') then
  begin
    LFileName := ArgumentString(AArguments, 'file');
    RequirePermission(pcReferenceRead, 'Status der IDE-Code-Insight-Provider lesen', LFileName, LContext);
    Exit(TDAICodeInsightService.Status(LFileName));
  end;

  if SameText(AName, 'code_definition') then
  begin
    LFileName := ArgumentString(AArguments, 'file');
    RequireFileReadPermission('Semantische Definition über IDE Code Insight ermitteln', LFileName, LContext);
    Exit(
      TDAICodeInsightService.Definition(
        LFileName,
        ArgumentInteger(AArguments, 'line', 0),
        ArgumentInteger(AArguments, 'character', -1),
        ArgumentInteger(AArguments, 'timeout_ms', 10000)
      )
    );
  end;

  if SameText(AName, 'code_hover') then
  begin
    LFileName := ArgumentString(AArguments, 'file');
    RequireFileReadPermission('Help Insight für eine Quelltextposition lesen', LFileName, LContext);
    Exit(
      TDAICodeInsightService.Hover(
        LFileName,
        ArgumentInteger(AArguments, 'line', 0),
        ArgumentInteger(AArguments, 'column', 0),
        ArgumentInteger(AArguments, 'timeout_ms', 10000)
      )
    );
  end;

  if SameText(AName, 'file_diagnostics') then
  begin
    LFileName := ArgumentString(AArguments, 'file');
    RequireFileReadPermission('Error-Insight-Diagnosen einer IDE-Datei lesen', LFileName, LContext);
    Exit(TDAICodeInsightService.Diagnostics(LFileName));
  end;

  if SameText(AName, 'project_context') then
  begin
    LProject := ArgumentString(AArguments, 'project');
    RequirePermission(pcProjectRead, 'Aktiven Projekt- und Compilerkontext lesen', LProject, LContext);
    Exit(
      TDAICodeInsightService.ProjectContext(
        LProject,
        ArgumentBoolean(AArguments, 'include_files', True),
        ArgumentInteger(AArguments, 'maximum_files', 5000),
        ArgumentBoolean(AArguments, 'include_compiler_options', True)
      )
    );
  end;

  if SameText(AName, 'project_activate') then
  begin
    LProject := RequiredArgumentString(AArguments, 'project');
    RequirePermission(pcProjectWrite, 'Geöffnetes Gruppenprojekt aktivieren', LProject, LContext);
    Exit(TDAIProjectOptionsService.ActivateProject(LProject));
  end;

  if SameText(AName, 'project_resources_list') or SameText(AName, 'project_resource_add') or
    SameText(AName, 'project_resource_update') or SameText(AName, 'project_resource_remove') then
  begin
    LProjectObject := TDAIOTA.ProjectByNameOrPath(StrictArgumentString(AArguments, 'project'));
    LProject := TDAIOTA.ProjectFileName(LProjectObject);
    LProjectObject := nil;
    if LProject = '' then
      raise EArgumentException.Create('Das gewählte Projekt ist in dieser IDE nicht geladen.');
    LContext.ProjectKey := LProject;
    RequirePermission(pcProjectRead, 'Projektressourcen lesen', LProject, LContext);
    if SameText(AName, 'project_resources_list') then
      Exit(TDAIProjectResourcesService.ListResources(LProject));

    LResourceChange := Default(TDAIProjectResourceChange);
    LResourceChange.ResourceType := Trim(RequiredArgumentString(AArguments, 'resource_type'));
    LResourceChange.ResourceId := Trim(RequiredArgumentString(AArguments, 'resource_id'));
    if SameText(AName, 'project_resource_add') then
    begin
      LResourceChange.Action := praAdd;
      LResourceChange.FileName := RequiredArgumentString(AArguments, 'file');
      LAction := 'Projektressource hinzufügen';
    end
    else if SameText(AName, 'project_resource_update') then
    begin
      LResourceChange.Action := praUpdate;
      if Assigned(AArguments.GetValue('new_file')) then
        LResourceChange.FileName := RequiredArgumentString(AArguments, 'new_file');
      if Assigned(AArguments.GetValue('new_resource_type')) then
        LResourceChange.NewResourceType := Trim(RequiredArgumentString(AArguments, 'new_resource_type'));
      if Assigned(AArguments.GetValue('new_resource_id')) then
        LResourceChange.NewResourceId := Trim(RequiredArgumentString(AArguments, 'new_resource_id'));
      if (LResourceChange.FileName = '') and (LResourceChange.NewResourceType = '') and (LResourceChange.NewResourceId = '') then
        raise EArgumentException.Create('Zum Ändern mindestens new_file, new_resource_type oder new_resource_id angeben.');
      LAction := 'Projektressource ändern';
    end
    else
    begin
      LResourceChange.Action := praRemove;
      LAction := 'Projektressource aus dem Projekt entfernen';
    end;
    RequirePermission(pcProjectWrite, LAction, LProject, LContext);
    Exit(TDAIProjectResourcesService.ChangeResource(LProject, LResourceChange));
  end;

  if SameText(AName, 'project_options_configurations') or SameText(AName, 'project_options_read') or
     SameText(AName, 'project_option_set') or SameText(AName, 'project_option_remove') then
  begin
    LProject := StrictArgumentString(AArguments, 'project');
    if Trim(LProject) = '' then
      LProject := LContext.ProjectKey;
    if SameText(AName, 'project_options_configurations') then
    begin
      RequirePermission(pcProjectRead, 'Konfigurationen des aktiven Projekts lesen', LProject, LContext);
      Exit(TDAIProjectOptionsService.Configurations(LProject));
    end;
    if SameText(AName, 'project_options_read') then
    begin
      LOptionConfiguration := StrictArgumentString(AArguments, 'configuration', 'active');
      LOptionPlatform := StrictArgumentString(AArguments, 'platform', 'active');
      LOptionNames := StrictArgumentStringArray(AArguments, 'names');
      LMaximumOptions := StrictArgumentInteger(AArguments, 'maximum_options', 200, 1, 1000);
      RequirePermission(pcProjectRead, 'Optionen und Vererbung des aktiven Projekts lesen', LProject, LContext);
      Exit(TDAIProjectOptionsService.ReadOptions(LProject, LOptionConfiguration, LOptionPlatform, LOptionNames, LMaximumOptions));
    end;
    LOptionConfiguration := RequiredArgumentString(AArguments, 'configuration');
    LOptionPlatform := RequiredArgumentString(AArguments, 'platform', True);
    LOptionName := RequiredArgumentString(AArguments, 'name');
    if SameText(AName, 'project_option_set') then
    begin
      LOptionValue := RequiredArgumentString(AArguments, 'value', True);
      LMergeMode := StrictArgumentString(AArguments, 'merge_mode', 'preserve');
      RequirePermission(pcProjectWrite, 'Lokale Projektoption setzen', LProject, LContext);
      Exit(TDAIProjectOptionsService.SetOption(LProject, LOptionConfiguration, LOptionPlatform, LOptionName, LOptionValue, LMergeMode));
    end;
    RequirePermission(pcProjectWrite, 'Lokale Projektoption entfernen und Vererbung wiederherstellen', LProject, LContext);
    Exit(TDAIProjectOptionsService.RemoveOption(LProject, LOptionConfiguration, LOptionPlatform, LOptionName));
  end;

  if SameText(AName, 'file_write') then
  begin
    LFileName := ArgumentString(AArguments, 'file');
    DAIRequireToolFileName(TDAISettings.Instance.ExpandPath(LFileName));
    if ArgumentBoolean(AArguments, 'save', False) and
      TDAIFileService.CreatesProjectFile(TDAISettings.Instance.ExpandPath(LFileName)) then
      LContext.ProjectKey := '';
    RequirePermission(pcProjectWrite, 'Projektdatei bearbeiten', LFileName, LContext);

    Exit(
      TDAIFileService.WriteFile(
        LFileName,
        ArgumentString(AArguments, 'content'),
        ArgumentString(AArguments, 'expected_sha256'),
        ArgumentBoolean(AArguments, 'save', False),
        LUsedEditorBuffer
      )
    );
  end;

  if SameText(AName, 'file_edit') then
  begin
    LFileName := RequiredArgumentString(AArguments, 'file');
    DAIRequireToolFileName(TDAISettings.Instance.ExpandPath(LFileName));
    RequirePermission(pcProjectWrite, 'Projektdatei gezielt bearbeiten', LFileName, LContext);
    Exit(TDAIFileService.EditFile(LFileName, RequiredArgumentString(AArguments, 'expected_sha256'),
      AArguments.GetValue('edits'), StrictArgumentBoolean(AArguments, 'save', False), LUsedEditorBuffer));
  end;

  if SameText(AName, 'project_create') then
  begin
    LContext.ProjectKey := '';
    RequirePermission(pcProjectWrite, 'Projekt in der aktuellen Projektgruppe erstellen', ArgumentString(AArguments, 'directory'), LContext);
    Exit(
      TDAIProjectService.CreateProject(
        ArgumentString(AArguments, 'name'),
        ArgumentString(AArguments, 'directory'),
        ArgumentString(AArguments, 'project_kind', 'console'),
        ArgumentBoolean(AArguments, 'save', True),
        ArgumentBoolean(AArguments, 'close_others', False)
      )
    );
  end;

  if SameText(AName, 'project_open') then
  begin
    LContext.ProjectKey := '';
    LRequestId := StrictArgumentString(AArguments, 'request_id');
    if Assigned(AArguments.GetValue('request_id')) then
    begin
      if AArguments.Count <> 1 then
        raise EArgumentException.Create('Eine Statusabfrage akzeptiert ausschließlich request_id.');
      RequirePermission(pcReferenceRead, 'Status eines Projektwechsels lesen', '', LContext);
      Exit(TDAIProjectOpenService.Status(LRequestId, LContext));
    end;
    LFileName := RequiredArgumentString(AArguments, 'file');
    RequirePermission(pcProjectWrite, 'Projekt öffnen', LFileName, LContext);
    Exit(TDAIProjectOpenService.Open(LFileName, StrictArgumentBoolean(AArguments, 'close_others', False), LContext));
  end;

  if SameText(AName, 'project_save') then
  begin
    LProject := ArgumentString(AArguments, 'project');
    RequirePermission(pcProjectWrite, 'Projekt speichern', LProject, LContext);
    Exit(TDAIProjectService.SaveProject(LProject));
  end;

  if SameText(AName, 'project_remove') then
  begin
    LProject := ArgumentString(AArguments, 'project');
    RequirePermission(pcProjectWrite, 'Projekt aus der aktuellen Projektgruppe entfernen', LProject, LContext);
    Exit(TDAIProjectService.RemoveProject(LProject));
  end;

  if SameText(AName, 'unit_create') then
  begin
    LProject := ArgumentString(AArguments, 'project');
    RequirePermission(pcProjectWrite, 'Unit erstellen und zum Projekt hinzufügen', ArgumentString(AArguments, 'file'), LContext);
    Exit(
      TDAIProjectService.CreateUnit(
        LProject,
        ArgumentString(AArguments, 'file'),
        ArgumentString(AArguments, 'source')
      )
    );
  end;

  if SameText(AName, 'form_unit_create') then
  begin
    LProject := ArgumentString(AArguments, 'project');
    RequirePermission(pcProjectWrite, 'Form-Unit erstellen und zum Projekt hinzufügen', ArgumentString(AArguments, 'file'), LContext);
    Exit(
      TDAIProjectService.CreateFormUnit(
        LProject,
        ArgumentString(AArguments, 'file'),
        ArgumentString(AArguments, 'form_name', 'Form1'),
        ArgumentString(AArguments, 'ancestor_name', 'TForm')
      )
    );
  end;

  if SameText(AName, 'file_open') or SameText(AName, 'file_activate') then
  begin
    LFileName := RequiredArgumentString(AArguments, 'file');
    DAIRequireToolFileName(TDAISettings.Instance.ExpandPath(LFileName));
    LLine := 0;
    LColumn := 0;
    if Assigned(AArguments.GetValue('line')) then
      LLine := StrictArgumentInteger(AArguments, 'line', 1, 1, MaxInt);
    if Assigned(AArguments.GetValue('column')) then
    begin
      if LLine = 0 then
        raise EArgumentException.Create('column erfordert line.');
      LColumn := StrictArgumentInteger(AArguments, 'column', 1, 1, High(SmallInt));
    end;
    if SameText(AName, 'file_open') then
    begin
      RequireFileReadPermission('Datei in der IDE öffnen', LFileName, LContext);
      Exit(TDAIProjectService.OpenFile(LFileName, LLine, LColumn));
    end;
    RequireFileReadPermission('Datei in der IDE aktivieren', LFileName, LContext);
    Exit(TDAIProjectService.ActivateFile(LFileName, LLine, LColumn));
  end;

  if SameText(AName, 'editor_tab_close') then
  begin
    LFileName := RequiredArgumentString(AArguments, 'file');
    RequirePermission(pcProjectWrite, 'Editor-Tab schließen', LFileName, LContext);
    Exit(CloseEditorTab(LFileName));
  end;

  if SameText(AName, 'file_close') then
    Exit(TDAIProjectService.CloseFile(RequiredArgumentString(AArguments, 'file'), LContext));

  if SameText(AName, 'project_file_remove') then
  begin
    LFileName := ArgumentString(AArguments, 'file');
    RequirePermission(pcProjectWrite, 'Datei aus dem Projekt entfernen', LFileName, LContext);
    Exit(TDAIProjectService.RemoveFileFromProject(ArgumentString(AArguments, 'project'), LFileName));
  end;

  if SameText(AName, 'form_show_as_text') then
  begin
    LFileName := ArgumentString(AArguments, 'file');
    RequirePermission(pcProjectWrite, 'Formular in den DFM-Textmodus umschalten', LFileName, LContext);
    Exit(TDAIProjectService.ShowFormAsText(LFileName));
  end;

  if SameText(AName, 'form_designer_inspect') then
  begin
    LFileName := ArgumentString(AArguments, 'file');
    RequireFileReadPermission('Formdesigner und veröffentlichte Eigenschaften lesen', LFileName, LContext);
    Exit(TDAIDesignerService.InspectForm(LFileName));
  end;

  if SameText(AName, 'form_show_designer') then
  begin
    LFileName := ArgumentString(AArguments, 'file');
    RequireFileReadPermission('Formdesigner in der IDE anzeigen', LFileName, LContext);
    Exit(TDAIDesignerService.ShowDesigner(LFileName));
  end;

  if SameText(AName, 'form_palette_list') then
  begin
    ValidateDesignerArguments(AName, AArguments);
    RequirePermission(pcReferenceRead, 'Komponenten und Kategorien der IDE-Palette lesen', '', LContext);
    Exit(TDAIPaletteService.ListComponents(AArguments));
  end;

  if SameText(AName, 'ide_images_list') then
  begin
    LImageSource := RequiredArgumentString(AArguments, 'source');
    if (LImageSource <> 'palette') and (LImageSource <> 'actions') then
      raise EArgumentException.Create('source muss palette oder actions sein.');
    StrictArgumentString(AArguments, 'query');
    StrictArgumentInteger(AArguments, 'maximum_results', 10, 1, 32);
    RequirePermission(pcReferenceRead, 'Bilder der IDE-Palette oder IDE-Aktionen lesen', '', LContext);
    Exit(TDAIPaletteService.ListImages(AArguments));
  end;

  if SameText(AName, 'form_components_search') or SameText(AName, 'form_components_select') or
     SameText(AName, 'form_component_properties') or SameText(AName, 'form_component_set_property') or
     SameText(AName, 'form_component_move') or SameText(AName, 'form_component_create') or
     SameText(AName, 'form_component_delete') then
  begin
    ValidateDesignerArguments(AName, AArguments);
    LFileName := RequiredArgumentString(AArguments, 'file');
    RequireFileReadPermission('Komponenten und Eigenschaften des Formdesigners lesen', LFileName, LContext);
    if SameText(AName, 'form_components_search') then
      Exit(TDAIDesignerService.SearchComponents(LFileName, AArguments));
    if SameText(AName, 'form_component_properties') then
      Exit(TDAIDesignerService.ReadProperties(LFileName, AArguments));
    RequirePermission(pcProjectWrite, 'Komponenten im Formdesigner bearbeiten oder auswählen', LFileName, LContext);
    if SameText(AName, 'form_components_select') then
      Exit(TDAIDesignerService.SelectComponents(LFileName, AArguments));
    if SameText(AName, 'form_component_set_property') then
      Exit(TDAIDesignerService.SetProperty(LFileName, AArguments));
    if SameText(AName, 'form_component_move') then
      Exit(TDAIDesignerService.MoveComponent(LFileName, AArguments));
    if SameText(AName, 'form_component_delete') then
      Exit(TDAIDesignerService.DeleteComponent(LFileName, AArguments));
    Exit(TDAIDesignerService.CreateComponent(LFileName, AArguments));
  end;

  if SameText(AName, 'debugger_processes_list') then
  begin
    LContext.ProjectKey := '';
    RequirePermission(pcExecute, 'Verfügbare Debuggerprozesse auflisten', ArgumentString(AArguments, 'remote_host'), LContext);
    Exit(TDAIDebuggerService.Processes(StrictArgumentString(AArguments, 'remote_host'),
      StrictArgumentInteger(AArguments, 'maximum_processes', 200, 1, 1000)));
  end;

  if SameText(AName, 'debugger_process_load') then
  begin
    LContext.ProjectKey := '';
    RequirePermission(pcExecute, 'Externen Prozess im Debugger laden', RequiredArgumentString(AArguments, 'executable'), LContext);
    Exit(TDAIDebuggerService.LoadProcess(RequiredArgumentString(AArguments, 'executable'),
      StrictArgumentString(AArguments, 'arguments'), StrictArgumentString(AArguments, 'remote_host')));
  end;

  if SameText(AName, 'debugger_process_attach') then
  begin
    LContext.ProjectKey := '';
    RequirePermission(pcExecute, 'Debugger mit laufendem Prozess verbinden', ArgumentString(AArguments, 'remote_host'), LContext);
    Exit(TDAIDebuggerService.AttachProcess(StrictArgumentInteger(AArguments, 'process_id', 0, 1, MaxInt),
      StrictArgumentBoolean(AArguments, 'pause_after_attach', True), StrictArgumentBoolean(AArguments, 'detach_on_reset', True),
      StrictArgumentString(AArguments, 'remote_host')));
  end;

  if SameText(AName, 'debugger_status') then
  begin
    LContext.ProjectKey := '';
    RequirePermission(pcExecute, 'Debugger-, Prozess- und Threadstatus lesen', '', LContext);
    Exit(TDAIDebuggerService.Status);
  end;

  if SameText(AName, 'debugger_cursor_expression') then
  begin
    LFileName := TDAICursorExpressionService.CurrentFileName;
    if LFileName = '' then
    begin
      Result := TJSONObject.Create;
      Result.AddPair('available', TJSONBool.Create(False));
      Result.AddPair('reason_code', 'no_active_source_editor');
      Result.AddPair('reason', 'Ein aktiver Quelleditor ist erforderlich.');
      Exit;
    end;
    LContext := CursorFileContext(LFileName, LContext);
    RequireFileReadPermission('Ausdruck im aktiven Quelleditor lesen', LFileName, LContext);
    Exit(TDAICursorExpressionService.Read(LFileName));
  end;

  if SameText(AName, 'debugger_evaluate') or SameText(AName, 'debugger_modify') then
  begin
    LEvaluationRequest := EvaluationArguments(AArguments, LUseCursor);
    LNewValue := '';
    if SameText(AName, 'debugger_modify') then
    begin
      LNewValue := RequiredArgumentString(AArguments, 'value');
      if LEvaluationRequest.SideEffects <> 'none' then
        raise EArgumentException.Create('debugger_modify erlaubt für die vorgeschaltete Auswertung nur side_effects: none.');
    end;
    // Resolve default OS process/thread IDs before any permission dialog changes the IDE context.
    LEvaluationRequest := TDAIEvaluationService.Prepare(LEvaluationRequest);
    // A lexical source file or active project cannot identify the owning debuggee.
    // Debugger values and execution use the explicit global permission scope.
    LDebuggerContext := AContext;
    LDebuggerContext.ProjectKey := '';
    LFileName := LEvaluationRequest.SourceFile;
    if LUseCursor then
    begin
      LFileName := TDAICursorExpressionService.CurrentFileName;
      if LFileName = '' then
        raise EInvalidOperation.Create('use_cursor erfordert einen aktiven Quelleditor.');
    end;
    RequirePermission(pcExecute, 'Debuggerausdruck und seinen Wert lesen',
      Format('Prozess %u / Thread %u', [LEvaluationRequest.ProcessId, LEvaluationRequest.ThreadId]), LDebuggerContext);
    LCursorResult := nil;
    try
      if LUseCursor then
      begin
        LContext := CursorFileContext(LFileName, LContext);
        RequireFileReadPermission('Ausdruck im aktiven Quelleditor lesen', LFileName, LContext);
        LCursorResult := TDAICursorExpressionService.Read(LFileName);
        if not SameText(LCursorResult.GetValue('available').Value, 'true') then
        begin
          Result := LCursorResult;
          LCursorResult := nil;
          Exit;
        end;
        LEvaluationRequest.Expression := LCursorResult.GetValue('expression').Value;
        LEvaluationRequest.SourceFile := LCursorResult.GetValue('file').Value;
        LEvaluationRequest.Line := StrToInt(LCursorResult.GetValue('line').Value);
      end;
      if SameText(AName, 'debugger_modify') then
      begin
        Result := TDAIEvaluationService.Modify(LEvaluationRequest, LNewValue);
      end
      else
      begin
        Result := TDAIEvaluationService.Evaluate(LEvaluationRequest);
      end;
      if Assigned(LCursorResult) then
      begin
        Result.AddPair('cursor', LCursorResult);
        LCursorResult := nil;
      end;
    finally
      LCursorResult.Free;
    end;
    Exit;
  end;

  if SameText(AName, 'debugger_evaluation_status') then
  begin
    LRequestId := RequiredArgumentString(AArguments, 'request_id');
    if AArguments.Count <> 1 then
      raise EArgumentException.Create('request_id muss ohne weitere Argumente angegeben werden.');
    LContext.ProjectKey := '';
    RequirePermission(pcExecute, 'Status und Ergebnis einer Debuggerauswertung lesen', LRequestId, LContext);
    Exit(TDAIEvaluationService.Status(LRequestId));
  end;

  if SameText(AName, 'debugger_expression_ui') then
  begin
    if Assigned(AArguments) then
      if Assigned(AArguments.GetValue('request_id')) then
      begin
        LRequestId := RequiredArgumentString(AArguments, 'request_id');
        if AArguments.Count <> 1 then
          raise EArgumentException.Create('request_id muss ohne weitere Argumente angegeben werden.');
        LContext.ProjectKey := '';
        RequirePermission(pcExecute, 'Status der nativen Debuggeraktion lesen', LRequestId, LContext);
        Exit(TDAIExpressionUIService.Status(LRequestId));
      end;
    LAction := CheckedAction(AArguments, ['add_watch', 'watch_at_cursor', 'evaluate_modify', 'inspect_at_cursor']);
    LFileName := TDAIExpressionUIService.CurrentFileName;
    if LFileName = '' then
      raise EInvalidOperation.Create('Die Debugger-Editoraktion erfordert einen aktiven Quelleditor.');
    LContext := CursorFileContext(LFileName, LContext);
    RequireFileReadPermission('Ziel der nativen Debuggeraktion lesen', LFileName, LContext);
    LExpressionUIRequest := TDAIExpressionUIService.Prepare(LAction, LFileName);
    LDebuggerContext := AContext;
    LDebuggerContext.ProjectKey := '';
    // Adding a native watch can trigger immediate or later automatic evaluation.
    RequirePermission(pcExecute, 'Native Debuggeraktion ausführen: ' + LAction, LFileName, LDebuggerContext);
    Exit(TDAIExpressionUIService.Invoke(LExpressionUIRequest));
  end;

  if SameText(AName, 'debugger_stacktrace') then
  begin
    LContext.ProjectKey := '';
    RequirePermission(pcExecute, 'Stacktrace eines angehaltenen Debuggerthreads lesen', '', LContext);
    Exit(TDAIStackService.Read(ArgumentUInt32(AArguments, 'process_id'), ArgumentUInt32(AArguments, 'thread_id'),
      ArgumentInteger(AArguments, 'maximum_frames', 50),
      ArgumentInteger(AArguments, 'maximum_characters', 20000)));
  end;

  if SameText(AName, 'debugger_threads_list') then
  begin
    LContext.ProjectKey := '';
    RequirePermission(pcExecute, 'Threads der ausgewählten Debuggerprozesse lesen', '', LContext);
    Exit(TDAIThreadService.List(ArgumentUInt32(AArguments, 'process_id'), ArgumentBoolean(AArguments, 'all_processes', False),
      ArgumentInteger(AArguments, 'maximum_threads', 200)));
  end;

  if SameText(AName, 'breakpoints_list') then
  begin
    LContext.ProjectKey := '';
    RequirePermission(pcExecute, 'Quellhaltepunkte lesen', '', LContext);
    Result := TJSONObject.Create;
    Result.AddPair('breakpoints', TDAIDebuggerService.Breakpoints);
    Exit;
  end;

  if SameText(AName, 'breakpoint_set') then
  begin
    LFileName := ArgumentString(AArguments, 'file');
    RequirePermission(pcExecute, 'Quellhaltepunkt erstellen oder ändern', LFileName, LContext);
    Exit(TDAIDebuggerService.SetBreakpoint(LFileName, ArgumentInteger(AArguments, 'line', 0),
      ArgumentBoolean(AArguments, 'enabled', True), ArgumentString(AArguments, 'condition'), ArgumentInteger(AArguments, 'pass_count', 0)));
  end;

  if SameText(AName, 'breakpoint_remove') then
  begin
    LFileName := ArgumentString(AArguments, 'file');
    RequirePermission(pcExecute, 'Quellhaltepunkt entfernen', LFileName, LContext);
    Exit(TDAIDebuggerService.RemoveBreakpoint(LFileName, ArgumentInteger(AArguments, 'line', 0)));
  end;

  if SameText(AName, 'debugger_control') then
  begin
    LContext.ProjectKey := '';
    LAction := CheckedAction(AArguments, ['pause', 'continue', 'step_into', 'step_over', 'step_out', 'detach']);
    RequirePermission(pcExecute, 'Debugger steuern: ' + LAction, '', LContext);
    Exit(TDAIDebuggerService.Control(LAction));
  end;

  if SameText(AName, 'clients_registration_status') then
  begin
    RequirePermission(pcReferenceRead, 'MCP-Registrierung der KI-Clients prüfen', '', LContext);
    Exit(TDAIClientRegistration.Status(ArgumentString(AArguments, 'client')));
  end;

  if SameText(AName, 'clients_register') then
  begin
    LClient := TDAIClientRegistration.CheckedClient(StrictArgumentString(AArguments, 'client', 'all'));
    RequirePermission(pcIDEOptions, 'DAI beim KI-Client registrieren: ' + LClient, TDAICodexRegistration.UserProfileDirectory, LContext);
    Exit(TDAIClientRegistration.RegisterFiles(LClient));
  end;

  if SameText(AName, 'clients_unregister') then
  begin
    LClient := TDAIClientRegistration.CheckedClient(StrictArgumentString(AArguments, 'client', 'all'));
    RequirePermission(pcIDEOptions, 'DAI beim KI-Client deregistrieren: ' + LClient, TDAICodexRegistration.UserProfileDirectory, LContext);
    Exit(TDAIClientRegistration.UnregisterFiles(LClient));
  end;

  if SameText(AName, 'options_search') then
  begin
    LOptionsQuery := RequiredArgumentString(AArguments, 'query');
    LOptionsScope := StrictArgumentString(AArguments, 'scope', 'all');
    LProject := StrictArgumentString(AArguments, 'project');
    LMaximumOptions := StrictArgumentInteger(AArguments, 'maximum_results', 100, 1, 500);
    RequirePermission(pcReferenceRead, 'Optionsnamen und IDE-Insight-Metadaten durchsuchen', LProject, LContext);
    Exit(TDAIOptionsSearchService.Search(LOptionsQuery, LOptionsScope, LProject, LMaximumOptions));
  end;

  if SameText(AName, 'options_open') then
  begin
    if Assigned(AArguments) then
      if Assigned(AArguments.GetValue('request_id')) then
      begin
        LRequestId := RequiredArgumentString(AArguments, 'request_id');
        if AArguments.Count <> 1 then
          raise EArgumentException.Create('request_id muss ohne weitere Argumente angegeben werden.');
        RequirePermission(pcReferenceRead, 'Status der Optionsnavigation lesen', LRequestId, LContext);
        Exit(TDAIOptionsNavigationService.Status(LRequestId));
      end;
    LNavigationRequest := Default(TDAIOptionsNavigationRequest);
    LNavigationRequest.Scope := StrictArgumentString(AArguments, 'scope', 'project');
    LNavigationRequest.Project := StrictArgumentString(AArguments, 'project');
    LNavigationRequest.Area := StrictArgumentString(AArguments, 'area');
    LNavigationRequest.Page := StrictArgumentString(AArguments, 'page');
    LNavigationRequest.Option := StrictArgumentString(AArguments, 'option');
    LNavigationRequest.Control := StrictArgumentString(AArguments, 'control');
    LNavigationRequest.Query := StrictArgumentString(AArguments, 'query');
    LNavigationRequest.Configuration := StrictArgumentString(AArguments, 'configuration');
    LNavigationRequest.Platform := StrictArgumentString(AArguments, 'platform');
    if ((Trim(LNavigationRequest.Scope) = '') or SameText(Trim(LNavigationRequest.Scope), 'project')) and
       (Trim(LNavigationRequest.Project) = '') then
    begin
      if Trim(LContext.ProjectKey) = '' then
        raise EArgumentException.Create('Für Projektoptionen muss bereits ein Projekt aktiv sein.');
      // Bind the default target before permission dialogs can change the active project.
      LNavigationRequest.Project := LContext.ProjectKey;
    end;
    if SameText(Trim(LNavigationRequest.Scope), 'ide') or SameText(Trim(LNavigationRequest.Scope), 'insight') then
      RequirePermission(pcIDEOptions, 'IDE-Optionsdialog öffnen und Option auswählen', '', LContext)
    else
      RequirePermission(pcProjectWrite, 'Projektoptionsdialog öffnen und Option auswählen', LNavigationRequest.Project, LContext);
    Exit(TDAIOptionsNavigationService.Open(LNavigationRequest));
  end;

  if SameText(AName, 'package_install') or SameText(AName, 'package_uninstall') or SameText(AName, 'package_is_installed') then
  begin
    LProject := StrictArgumentString(AArguments, 'project');
    LFileName := StrictArgumentString(AArguments, 'file');
    if (Trim(LProject) <> '') and (Trim(LFileName) <> '') then
      raise EArgumentException.Create('project und file dürfen nicht gleichzeitig angegeben werden.');
    RequirePermission(pcReferenceRead, 'Package-Ziel und Installationsstatus lesen', LFileName, LContext);
    LPackageTarget := TDAIPackageService.Prepare(LProject, LFileName);
    LInitiallyAuthorizedProjectKey := LContext.ProjectKey;
    if LPackageTarget.ProjectFile <> '' then
      LContext.ProjectKey := LPackageTarget.ProjectFile
    else
      LContext.ProjectKey := LPackageTarget.FileName;
    if not SameText(LInitiallyAuthorizedProjectKey, LContext.ProjectKey) then
      RequirePermission(pcReferenceRead, 'Package-Ziel und Installationsstatus lesen', LPackageTarget.FileName, LContext);
    if SameText(AName, 'package_is_installed') then
      Exit(TDAIPackageService.Status(LPackageTarget));
    if SameText(AName, 'package_install') then
    begin
      RequirePermission(pcIDEOptions, 'Package in dieser IDE installieren', LPackageTarget.FileName, LContext);
      RequirePermission(pcExecute, 'Package-Code in dieser IDE laden', LPackageTarget.FileName, LContext);
      Exit(TDAIPackageService.Install(LPackageTarget));
    end;
    RequirePermission(pcIDEOptions, 'Package aus dieser IDE deinstallieren', LPackageTarget.FileName, LContext);
    RequirePermission(pcExecute, 'Package-Code in dieser IDE entladen', LPackageTarget.FileName, LContext);
    Exit(TDAIPackageService.Uninstall(LPackageTarget));
  end;

  if SameText(AName, 'project_compile') then
  begin
    LProject := ArgumentString(AArguments, 'project');
    RequirePermission(pcCompile, 'Projekt kompilieren', LProject, LContext);
    Exit(
      TDAIBuildService.CompileProject(
        LProject,
        ArgumentBoolean(AArguments, 'full_build', False),
        ArgumentBoolean(AArguments, 'clear_messages', True)
      )
    );
  end;

  if SameText(AName, 'project_group_compile') then
  begin
    LContext.ProjectKey := TDAIPermissionManager.OpenGroupKey;
    if LContext.ProjectKey <> '' then
      RequirePermission(pcCompile, 'Projektgruppe kompilieren', LContext.ProjectKey, LContext)
    else
      for LProjectObject in TDAIOTA.Projects do
      begin
        LContext.ProjectKey := TDAIOTA.ProjectFileName(LProjectObject);
        RequirePermission(pcCompile, 'Projekt der Projektgruppe kompilieren', LContext.ProjectKey, LContext);
      end;
    Exit(
      TDAIBuildService.CompileProjectGroup(
        ArgumentBoolean(AArguments, 'full_build', False),
        ArgumentBoolean(AArguments, 'clear_messages', True)
      )
    );
  end;

  if SameText(AName, 'project_run') then
  begin
    LProject := ArgumentString(AArguments, 'project');
    LBuildFirst := ArgumentBoolean(AArguments, 'build_first', True);
    LWithDebugger := ArgumentBoolean(AArguments, 'debugger', True);
    RequirePermission(pcExecute, 'Projekt starten', LProject, LContext);
    if LWithDebugger or LBuildFirst then
    begin
      EnsureDebuggerIdle;
      RequirePermission(pcCompile, 'Projekt vor dem Start oder beim Debuggerstart kompilieren', LProject, LContext);
    end;
    Exit(TDAIBuildService.RunProject(LProject, LWithDebugger, LBuildFirst));
  end;

  if SameText(AName, 'project_stop') then
  begin
    LContext.ProjectKey := '';
    LWithDebugger := ArgumentBoolean(AArguments, 'debugger', True);
    RequirePermission(pcExecute, 'Laufendes Projekt stoppen', '', LContext);
    Exit(TDAIBuildService.StopProject(ArgumentString(AArguments, 'project'), LWithDebugger));
  end;

  if SameText(AName, 'ide_dialog_inspect') then
  begin
    RequirePermission(pcReferenceRead, 'Aktiven modalen VCL-Dialog lesen', '', LContext);
    Exit(TDAIUIService.InspectActiveDialog);
  end;

  if SameText(AName, 'ide_dialog_click') then
  begin
    RequirePermission(pcIDEOptions, 'Button im erkannten VCL-Dialog betätigen', ArgumentString(AArguments, 'button_name'), LContext);
    RequirePermission(pcExecute, 'VCL-Dialogaktion ausführen', '', LContext);
    Exit(TDAIUIService.ClickDialogButton(ArgumentString(AArguments, 'snapshot_token'), ArgumentString(AArguments, 'button_name')));
  end;

  if SameText(AName, 'ide_dialog_close') then
  begin
    RequirePermission(pcIDEOptions, 'Erkannten VCL-Dialog über ModalResult schließen', '', LContext);
    RequirePermission(pcExecute, 'VCL-Dialogabschluss ausführen', '', LContext);
    Exit(TDAIUIService.CloseDialog(ArgumentString(AArguments, 'snapshot_token'), ArgumentInteger(AArguments, 'modal_result', 0)));
  end;

  if SameText(AName, 'ui_window_inspect') then
  begin
    LContext.ProjectKey := '';
    RequirePermission(pcExecute, 'Lokales Windows-Fenster und Controls erfassen', RequiredArgumentString(AArguments, 'window_handle'), LContext);
    Exit(TDAIWindowsInteraction.InspectWindow(RequiredArgumentString(AArguments, 'window_handle'),
      StrictArgumentInteger(AArguments, 'maximum_controls', 200, 0, 500), StrictArgumentInteger(AArguments, 'timeout_ms', 1000, 50, 2000)));
  end;

  if SameText(AName, 'ui_send_keys') then
  begin
    LContext.ProjectKey := '';
    RequirePermission(pcExecute, 'Tasten an ein lokales Fenster oder die globale Eingabe senden',
      RequiredArgumentString(AArguments, 'target'), LContext);
    Exit(TDAIWindowsInteraction.SendKeys(RequiredArgumentString(AArguments, 'target'),
      StrictArgumentString(AArguments, 'snapshot_token'), StrictArgumentStringArray(AArguments, 'keys')));
  end;

  if SameText(AName, 'ui_control_click') then
  begin
    LContext.ProjectKey := '';
    RequirePermission(pcExecute, 'Erfassten Button eines lokalen Windows-Fensters auslösen',
      RequiredArgumentString(AArguments, 'control_handle'), LContext);
    Exit(TDAIWindowsInteraction.ClickControl(RequiredArgumentString(AArguments, 'snapshot_token'),
      RequiredArgumentString(AArguments, 'control_handle')));
  end;

  if SameText(AName, 'ui_message_box') then
  begin
    RequirePermission(pcIDEOptions, 'MessageBox in der Delphi-IDE anzeigen', ArgumentString(AArguments, 'title', 'DAI'), LContext);
    Exit(
      TDAIUIService.ShowMessage(
        ArgumentString(AArguments, 'title', 'DAI'),
        ArgumentString(AArguments, 'message'),
        ArgumentString(AArguments, 'kind', 'information')
      )
    );
  end;

  if SameText(AName, 'ui_input_box') then
  begin
    RequirePermission(pcIDEOptions, 'InputBox in der Delphi-IDE anzeigen', ArgumentString(AArguments, 'title', 'DAI'), LContext);
    Exit(
      TDAIUIService.AskInput(
        ArgumentString(AArguments, 'title', 'DAI'),
        ArgumentString(AArguments, 'prompt'),
        ArgumentString(AArguments, 'default_value')
      )
    );
  end;

  if SameText(AName, 'ui_balloon_hint') then
  begin
    RequirePermission(pcIDEOptions, 'BalloonHint in der Delphi-IDE anzeigen', ArgumentString(AArguments, 'title', 'DAI'), LContext);
    Exit(
      TDAIUIService.ShowBalloon(
        ArgumentString(AArguments, 'title', 'DAI'),
        ArgumentString(AArguments, 'message'),
        ArgumentInteger(AArguments, 'timeout_ms', 5000)
      )
    );
  end;

  if SameText(AName, 'codex_registration_status') then
  begin
    RequirePermission(pcReferenceRead, 'Status der Codex- und Skill-Registrierung lesen', '', LContext);
    Exit(TDAICodexRegistration.Status);
  end;

  if SameText(AName, 'codex_register') then
  begin
    RequirePermission(pcIDEOptions, 'DAI in .codex und .agents registrieren', TDAICodexRegistration.UserProfileDirectory, LContext);
    TDAICodexRegistration.RegisterFiles;
    Exit(TDAICodexRegistration.Status);
  end;

  if SameText(AName, 'codex_unregister') then
  begin
    RequirePermission(pcIDEOptions, 'DAI aus .codex und .agents deregistrieren', TDAICodexRegistration.UserProfileDirectory, LContext);
    TDAICodexRegistration.UnregisterFiles;
    Exit(TDAICodexRegistration.Status);
  end;

  if SameText(AName, 'msbuild_execute') then
  begin
    LContext.ProjectKey := '';
    RequirePermission(pcCompile, 'MSBuild.exe direkt ausführen', ArgumentString(AArguments, 'working_directory'), LContext);
    Exit(
      TDAIBuildService.ExecuteMSBuild(
        ArgumentString(AArguments, 'executable'),
        ArgumentStringArray(AArguments, 'arguments'),
        ArgumentString(AArguments, 'working_directory'),
        Cardinal(EnsureRange(ArgumentInteger(AArguments, 'timeout_ms', 300000), 1000, 1800000)),
        ArgumentUInt32(AArguments, 'output_codepage')
      )
    );
  end;

  if SameText(AName, 'dcc32_execute') then
  begin
    LContext.ProjectKey := '';
    RequirePermission(pcCompile, 'DCC32.exe direkt ausführen', ArgumentString(AArguments, 'working_directory'), LContext);
    Exit(
      TDAIBuildService.ExecuteDCC32(
        ArgumentStringArray(AArguments, 'arguments'),
        ArgumentString(AArguments, 'working_directory'),
        Cardinal(EnsureRange(ArgumentInteger(AArguments, 'timeout_ms', 300000), 1000, 1800000)),
        ArgumentUInt32(AArguments, 'output_codepage')
      )
    );
  end;

  raise EArgumentException.CreateFmt('Unbekanntes MCP-Werkzeug: %s', [AName]);
end;

class function TDAIMCPTools.ListTools: TJSONArray;
begin
  Result := TDAIMCPCatalog.ListTools;
end;

end.
