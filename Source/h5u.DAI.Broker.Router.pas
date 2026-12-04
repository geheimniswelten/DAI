unit h5u.DAI.Broker.Router;

interface

{$WARN SYMBOL_PLATFORM OFF}

uses
  System.Generics.Collections,
  System.JSON,
  System.SyncObjs,
  Winapi.Windows;

type
  TDAIBrokerRouter = class sealed
  strict private type
    TSelector = record
      InstanceID: string;
      BDSPath: string;
      RegistryKey: string;
      Architecture: string;
      PID: Cardinal;
    end;

    TJob = class
    public
      ID: string;
      InstanceID: string;
      Message: TJSONObject;
      SessionID: string;
      ClientName: string;
      PeerHandle: THandle;
      QueuedAt: UInt64;
      DispatchedAt: UInt64;
      Finished: TEvent;
      Response: TJSONObject;
      constructor Create;
      destructor Destroy; override;
    end;

    TIDEEndpoint = class
    public
      ID: string;
      BDSPath: string;
      RegistryKey: string;
      Architecture: string;
      Version: string;
      PID: Cardinal;
      ProcessHandle: THandle;
      CreationTime: string;
      LastSeen: UInt64;
      ActiveSince: UInt64;
      Tools: TJSONArray;
      Pending: TList<TJob>;
      ActiveJobID: string;
      ActiveJob: TJob;
      CompletedJobID: string;
      constructor Create;
      destructor Destroy; override;
    end;

  strict private
    // Endpoint membership, job ownership and response hand-off are protected by this lock.
    FLock: TCriticalSection;
    FEndpoints: TObjectList<TIDEEndpoint>;
    FConcurrentCalls: Integer;
    function Find(const AInstanceID: string): TIDEEndpoint;
    function SelectEndpoint(const ASelector: TSelector; out AError: TJSONObject): TIDEEndpoint;
    function ParseSelector(const ARequest: TJSONObject; out ASelector: TSelector): Boolean;
    procedure RemoveEndpoint(AEndpoint: TIDEEndpoint);
    procedure PruneEndpoints;
    function RegisterEndpoint(const ARequest: TJSONObject; APeerPID: Cardinal): TJSONObject;
    function ServeEndpoint(const AOperation: string; const ARequest: TJSONObject; APeerPID: Cardinal): TJSONObject;
    function ListEndpoints: TJSONObject;
    function Catalog(const ARequest: TJSONObject): TJSONObject;
    function LaunchTarget(const ARequest: TJSONObject): TJSONObject;
    function CallEndpoint(const ARequest: TJSONObject; APeerPID: Cardinal): TJSONObject;
  public
    constructor Create;
    destructor Destroy; override;
    function Handle(const ARequest: TJSONObject; APeerPID: Cardinal): TJSONObject;
  end;

implementation

uses
  System.Hash,
  System.SysUtils;

const
  CMaxPathCharacters = 4096;
  CMaxEndpoints = 32;
  CMaxWaitingCalls = 8;
  CMaxPendingPerIDE = 4;
  CIdleTTL = 15000;
  CAbandonedJobTTL = 15 * 60 * 1000;
  CQueueTimeout = 10000;
  CExecutionTimeout = 315000;
  CMaxCatalogProfiles = 64;
  CMaxCatalogTools = 256;
  CMaxCatalogChars = 512 * 1024;
  CProcessQueryLimited = $1000;
  CCatalogRoot = 'Software\DelphiAI\DAI\Broker\Catalogs';
  CCatalogValue = 'catalog';
  CRegistryView = KEY_WOW64_64KEY;

type
  TIsWow64Process2 = function(AProcess: THandle; AProcessMachine, ANativeMachine: PWord): BOOL; stdcall;

function QueryProcessImage(AProcess: THandle; AFlags: DWORD; AFileName: PWideChar; var ASize: DWORD): BOOL; stdcall;
  external kernel32 name 'QueryFullProcessImageNameW';

function Success: TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('ok', TJSONBool.Create(True));
end;

function Failure(const ACode, AMessage: string): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('ok', TJSONBool.Create(False));
  Result.AddPair('code', ACode);
  Result.AddPair('error', AMessage);
end;

function ErrorForSelection(const ACode: string): TJSONObject;
begin
  if ACode = 'ambiguous_target' then
    Exit(Failure(ACode, 'Mehrere Delphi-Instanzen entsprechen der Auswahl. Wähle eine Instanz mit dai_instances_list.'));
  if ACode = 'instance_unavailable' then
    Exit(Failure(ACode, 'Die gewählte Delphi-Instanz ist nicht verfügbar.'));
  Result := Failure(ACode, 'Für die Auswahl ist keine Delphi-Instanz mit DAI verbunden.');
end;

function NewID: string;
var
  LID: TGUID;
begin
  if CreateGUID(LID) <> 0 then
    raise Exception.Create('DAI konnte keine Broker-ID erzeugen.');
  Result := GUIDToString(LID);
end;

function JsonText(const AObject: TJSONObject; const AName: string): string;
var
  LValue: TJSONValue;
begin
  Result := '';
  LValue := AObject.GetValue(AName);
  if LValue is TJSONString then
    Result := LValue.Value;
end;

function HasThreadIdentity(const AMessage: TJSONObject): Boolean;
var
  LParams, LArguments, LMeta: TJSONValue;
  LThread: string;
begin
  Result := False;
  LParams := AMessage.GetValue('params');
  if not (LParams is TJSONObject) then
    Exit;
  LMeta := TJSONObject(LParams).GetValue('_meta');
  if not Assigned(LMeta) then
  begin
    LArguments := TJSONObject(LParams).GetValue('arguments');
    if LArguments is TJSONObject then
      LMeta := TJSONObject(LArguments).GetValue('_meta');
  end;
  if LMeta is TJSONObject then
  begin
    LThread := Trim(JsonText(TJSONObject(LMeta), 'threadId'));
    Result := (LThread <> '') and (LThread <> '*');
  end;
end;

function HasControlCharacters(const AText: string): Boolean;
var
  LCharacter: Char;
begin
  for LCharacter in AText do
    if (Ord(LCharacter) < 32) or (Ord(LCharacter) = 127) then
      Exit(True);
  Result := False;
end;

function NormalizeRegistryKey(const AKey: string): string;
begin
  Result := '';
  if (Length(AKey) > 1024) or HasControlCharacters(AKey) then
    Exit;
  Result := StringReplace(AKey, '/', '\', [rfReplaceAll]).Trim(['\']);
  while Result.Contains('\\') do
    Result := StringReplace(Result, '\\', '\', [rfReplaceAll]);
  if not Result.StartsWith('Software\', True) then
    Result := '';
end;

function RemoveExtendedPathPrefix(const APath: string): string;
begin
  if APath.StartsWith('\\?\UNC\', True) then
    Result := '\\' + Copy(APath, 9, MaxInt)
  else if APath.StartsWith('\\?\') then
    Result := Copy(APath, 5, MaxInt)
  else
    Result := APath;
end;

function ExpandLocalShortPath(const APath: string): string;
var
  LFullPath: string;
  LLength: DWORD;
begin
  Result := APath;
  if APath.StartsWith('\\') or not APath.Contains('~') or
    (GetDriveType(PChar(ExtractFileDrive(APath) + '\')) <> DRIVE_FIXED) then
    Exit;
  SetLength(LFullPath, CMaxPathCharacters + 1);
  LLength := GetLongPathName(PChar(APath), PChar(LFullPath), Length(LFullPath));
  if (LLength > 0) and (LLength < DWORD(Length(LFullPath))) then
  begin
    SetLength(LFullPath, LLength);
    Result := LFullPath;
  end;
end;

function NormalizeBDSPath(const APath: string): string;
var
  LPath, LName: string;
begin
  Result := '';
  if (Length(APath) > CMaxPathCharacters) or HasControlCharacters(APath) then
    Exit;
  LPath := RemoveExtendedPathPrefix(StringReplace(APath, '/', '\', [rfReplaceAll]));
  if not ((LPath.StartsWith('\\') and not LPath.StartsWith('\\.\')) or
    ((Length(LPath) >= 3) and CharInSet(LPath[1], ['a'..'z', 'A'..'Z']) and
      (LPath[2] = ':') and (LPath[3] = '\'))) then
    Exit;
  LPath := ExpandFileName(LPath);
  LName := ExtractFileName(LPath);
  if (Length(LPath) <= CMaxPathCharacters) and (SameText(LName, 'bds.exe') or SameText(LName, 'bds64.exe')) then
    Result := ExpandLocalShortPath(LPath);
end;

function ResolveProcessPath(const APath: string): string;
var
  LResolved: string;
  LFile: THandle;
  LLength: DWORD;
begin
  Result := APath;
  if APath = '' then
    Exit;
  // Only resolve the filesystem path of a verified peer, never a path sent as a selector.
  LFile := CreateFile(PChar(APath), FILE_READ_ATTRIBUTES, FILE_SHARE_READ or FILE_SHARE_WRITE or FILE_SHARE_DELETE,
    nil, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, 0);
  if LFile = INVALID_HANDLE_VALUE then
    Exit;
  try
    SetLength(LResolved, CMaxPathCharacters + 8);
    LLength := GetFinalPathNameByHandle(LFile, PChar(LResolved), Length(LResolved), 0);
    if (LLength > 0) and (LLength < DWORD(Length(LResolved))) then
    begin
      SetLength(LResolved, LLength);
      LResolved := NormalizeBDSPath(LResolved);
      if LResolved <> '' then
        Result := LResolved;
    end;
  finally
    CloseHandle(LFile);
  end;
end;

function NormalizeArchitecture(const AArchitecture: string): string;
begin
  Result := '';
  if SameText(AArchitecture, 'Win32') then
    Result := 'Win32'
  else if SameText(AArchitecture, 'Win64') then
    Result := 'Win64';
end;

function ProcessArchitecture(AProcess: THandle): string;
var
  LInspect: TIsWow64Process2;
  LProcessMachine, LNativeMachine: Word;
  LWow64: BOOL;
  LSystem: TSystemInfo;
begin
  Result := '';
  LInspect := TIsWow64Process2(GetProcAddress(GetModuleHandle('kernel32.dll'), 'IsWow64Process2'));
  if Assigned(LInspect) and LInspect(AProcess, @LProcessMachine, @LNativeMachine) then
  begin
    if LProcessMachine = IMAGE_FILE_MACHINE_UNKNOWN then
      LProcessMachine := LNativeMachine;
    if LProcessMachine = IMAGE_FILE_MACHINE_I386 then
      Exit('Win32');
    if LProcessMachine = IMAGE_FILE_MACHINE_AMD64 then
      Exit('Win64');
    Exit;
  end;
  if IsWow64Process(AProcess, LWow64) then
  begin
    GetNativeSystemInfo(LSystem);
    if LWow64 or (LSystem.wProcessorArchitecture = PROCESSOR_ARCHITECTURE_INTEL) then
      Result := 'Win32'
    else if LSystem.wProcessorArchitecture = PROCESSOR_ARCHITECTURE_AMD64 then
      Result := 'Win64';
  end;
end;

function CreationTimeOf(AProcess: THandle): string;
var
  LCreation, LExit, LKernel, LUser: TFileTime;
begin
  Result := '';
  if GetProcessTimes(AProcess, LCreation, LExit, LKernel, LUser) then
    Result := UIntToStr((UInt64(LCreation.dwHighDateTime) shl 32) or LCreation.dwLowDateTime);
end;

function PathOf(AProcess: THandle): string;
var
  LLength: DWORD;
begin
  SetLength(Result, 32768);
  LLength := Length(Result);
  if QueryProcessImage(AProcess, 0, PWideChar(Result), LLength) then
    SetLength(Result, LLength)
  else
    Result := '';
  Result := NormalizeBDSPath(Result);
end;

function ValidVersion(const AVersion: string): Boolean;
var
  LCharacter: Char;
begin
  if (AVersion = '') or (Length(AVersion) > 64) or not CharInSet(AVersion[1], ['0'..'9']) then
    Exit(False);
  for LCharacter in AVersion do
    if not CharInSet(LCharacter, ['a'..'z', 'A'..'Z', '0'..'9', '.', '-', '+']) then
      Exit(False);
  Result := True;
end;

function ValidLaunchProfile(const AProfile: string): Boolean;
var
  LCharacter: Char;
begin
  if (Length(AProfile) > 128) or (AProfile <> Trim(AProfile)) or HasControlCharacters(AProfile) or
    AProfile.StartsWith('-') or (AProfile = '.') or (AProfile = '..') then
    Exit(False);
  for LCharacter in AProfile do
    if CharInSet(LCharacter, ['\', '/', '"', ':', '*', '?', '<', '>', '|']) then
      Exit(False);
  Result := True;
end;

function LaunchProfileMatchesKey(const ARegistryKey, AProfile: string): Boolean;
const
  CBDSRoot = 'Software\Embarcadero\';
var
  LProfile, LVersion: string;
  LDot, LIndex: Integer;
begin
  Result := False;
  if not ValidLaunchProfile(AProfile) then
    Exit;
  LProfile := AProfile;
  if LProfile = '' then
    LProfile := 'BDS';
  if ARegistryKey.StartsWith(CBDSRoot + LProfile + '\', True) then
    LVersion := Copy(ARegistryKey, Length(CBDSRoot + LProfile) + 2, MaxInt)
  else if (AProfile <> '') and ARegistryKey.StartsWith(CBDSRoot + 'BDS\', True) then
  begin
    LVersion := Copy(ARegistryKey, Length(CBDSRoot + 'BDS\') + 1, MaxInt);
    LIndex := Length(LVersion) - Length(AProfile);
    if (LIndex < 2) or not CharInSet(LVersion[LIndex], ['_', '-']) or
      not SameText(Copy(LVersion, LIndex + 1, MaxInt), AProfile) then
      Exit;
    SetLength(LVersion, LIndex - 1);
  end
  else
    Exit;
  LDot := Pos('.', LVersion);
  if (LDot < 2) or (LDot >= Length(LVersion)) then
    Exit;
  for LIndex := 1 to Length(LVersion) do
    if (LIndex <> LDot) and not CharInSet(LVersion[LIndex], ['0'..'9']) then
      Exit;
  Result := True;
end;

function ValidToolName(const AName: string): Boolean;
var
  LCharacter: Char;
begin
  if (AName = '') or (Length(AName) > 128) then
    Exit(False);
  for LCharacter in AName do
    if not CharInSet(LCharacter, ['a'..'z', 'A'..'Z', '0'..'9', '_', '-', '.']) then
      Exit(False);
  Result := True;
end;

function CopyCatalog(const AValue: TJSONValue): TJSONArray;
var
  LInput, LOutput: TJSONArray;
  LTool, LCopy: TJSONObject;
  LItem, LSchema, LDescription, LAnnotations, LReadOnly: TJSONValue;
  LNames: TDictionary<string, Byte>;
  LName: string;
begin
  Result := nil;
  if not (AValue is TJSONArray) then
    Exit;
  LInput := TJSONArray(AValue);
  if (LInput.Count > CMaxCatalogTools) or (Length(LInput.ToJSON) > CMaxCatalogChars) then
    Exit;
  LNames := TDictionary<string, Byte>.Create;
  LOutput := TJSONArray.Create;
  try
    for LItem in LInput do
    begin
      if not (LItem is TJSONObject) then
        Exit;
      LTool := TJSONObject(LItem);
      LName := JsonText(LTool, 'name');
      LSchema := LTool.GetValue('inputSchema');
      LDescription := LTool.GetValue('description');
      if not ValidToolName(LName) or LNames.ContainsKey(LowerCase(LName)) or
        not (LSchema is TJSONObject) or (JsonText(TJSONObject(LSchema), 'type') <> 'object') or
        (Assigned(LDescription) and not (LDescription is TJSONString)) then
        Exit;
      LNames.Add(LowerCase(LName), 0);
      LCopy := TJSONObject.Create;
      LOutput.AddElement(LCopy);
      LCopy.AddPair('name', LName);
      LCopy.AddPair('inputSchema', LSchema.Clone as TJSONObject);
      if Assigned(LDescription) then
        LCopy.AddPair('description', LDescription.Clone as TJSONString);
      LAnnotations := LTool.GetValue('annotations');
      if LAnnotations is TJSONObject then
      begin
        LReadOnly := TJSONObject(LAnnotations).GetValue('readOnlyHint');
        if LReadOnly is TJSONBool then
          LCopy.AddPair('annotations', TJSONObject.Create.AddPair('readOnlyHint', LReadOnly.Clone as TJSONBool));
      end;
    end;
    Result := LOutput;
    LOutput := nil;
  finally
    LOutput.Free;
    LNames.Free;
  end;
end;

function CatalogKey(const ABDSPath, ARegistryKey: string): string;
begin
  Result := THashSHA2.GetHashString(LowerCase(ABDSPath) + #0 + LowerCase(ARegistryKey));
end;

function MakeCatalogRoom(AParent: HKEY): Boolean;
var
  LCount, LIndex, LLength: DWORD;
  LName: array[0..64] of Char;
  LOldestName: string;
  LLastWrite, LOldestTime: TFileTime;
begin
  Result := False;
  if RegQueryInfoKey(AParent, nil, nil, nil, @LCount, nil, nil, nil, nil, nil, nil, nil) <> ERROR_SUCCESS then
    Exit;
  if LCount < CMaxCatalogProfiles then
    Exit(True);
  LOldestName := '';
  LOldestTime := Default(TFileTime);
  for LIndex := 0 to CMaxCatalogProfiles - 1 do
  begin
    LLength := Length(LName);
    if (RegEnumKeyEx(AParent, LIndex, @LName[0], LLength, nil, nil, nil, @LLastWrite) = ERROR_SUCCESS)
      and (LLength = 64) and ((LOldestName = '') or (CompareFileTime(LLastWrite, LOldestTime) < 0)) then
    begin
      SetString(LOldestName, PChar(@LName[0]), LLength);
      LOldestTime := LLastWrite;
    end;
  end;
  if LOldestName <> '' then
    Result := RegDeleteKey(AParent, PChar(LOldestName)) = ERROR_SUCCESS;
end;

procedure SaveCatalog(const ABDSPath, ARegistryKey, AVersion, AIDEProfile: string; const ATools: TJSONArray);
var
  LParent, LKey: HKEY;
  LName, LText: string;
  LRecord: TJSONObject;
begin
  LRecord := TJSONObject.Create;
  try
    LRecord.AddPair('bds_path', ABDSPath);
    LRecord.AddPair('registry_key', ARegistryKey);
    LRecord.AddPair('version', AVersion);
    if LaunchProfileMatchesKey(ARegistryKey, AIDEProfile) then
      LRecord.AddPair('ide_profile', TJSONString.Create(AIDEProfile));
    LRecord.AddPair('tools', ATools.Clone as TJSONArray);
    LText := LRecord.ToJSON;
  finally
    LRecord.Free;
  end;
  if Length(LText) > CMaxCatalogChars then
    Exit;
  if RegCreateKeyEx(HKEY_CURRENT_USER, PChar(CCatalogRoot), 0, nil, REG_OPTION_NON_VOLATILE,
    KEY_READ or KEY_WRITE or CRegistryView, nil, LParent, nil) <> ERROR_SUCCESS then
    Exit;
  try
    LName := CatalogKey(ABDSPath, ARegistryKey);
    if RegOpenKeyEx(LParent, PChar(LName), 0, KEY_SET_VALUE or CRegistryView, LKey) <> ERROR_SUCCESS then
    begin
      if not MakeCatalogRoom(LParent) or
        (RegCreateKeyEx(LParent, PChar(LName), 0, nil, REG_OPTION_NON_VOLATILE,
          KEY_SET_VALUE or CRegistryView, nil, LKey, nil) <> ERROR_SUCCESS) then
        Exit;
    end;
    try
      RegSetValueEx(LKey, PChar(CCatalogValue), 0, REG_SZ, PByte(PChar(LText)),
        (Length(LText) + 1) * SizeOf(Char));
    finally
      RegCloseKey(LKey);
    end;
  finally
    RegCloseKey(LParent);
  end;
end;

function ReadCatalogRecord(const ABDSPath, ARegistryKey: string): TJSONObject;
var
  LKey: HKEY;
  LSize, LType: DWORD;
  LText: string;
  LValue: TJSONValue;
  LRecord: TJSONObject;
begin
  Result := nil;
  if RegOpenKeyEx(HKEY_CURRENT_USER, PChar(CCatalogRoot + '\' + CatalogKey(ABDSPath, ARegistryKey)), 0,
    KEY_QUERY_VALUE or CRegistryView, LKey) <> ERROR_SUCCESS then
    Exit;
  try
    LSize := 0;
    if (RegQueryValueEx(LKey, PChar(CCatalogValue), nil, @LType, nil, @LSize) <> ERROR_SUCCESS) or
      (LType <> REG_SZ) or (LSize < 2 * SizeOf(Char)) or ((LSize mod SizeOf(Char)) <> 0) or
      (LSize > (CMaxCatalogChars + 1) * SizeOf(Char)) then
      Exit;
    SetLength(LText, LSize div SizeOf(Char));
    if (RegQueryValueEx(LKey, PChar(CCatalogValue), nil, @LType, PByte(PChar(LText)), @LSize) <> ERROR_SUCCESS) or
      (LType <> REG_SZ) or (LSize < 2 * SizeOf(Char)) or ((LSize mod SizeOf(Char)) <> 0) or
      (LText[LSize div SizeOf(Char)] <> #0) then
      Exit;
    SetLength(LText, (LSize div SizeOf(Char)) - 1);
  finally
    RegCloseKey(LKey);
  end;
  LValue := TJSONObject.ParseJSONValue(LText, True);
  try
    if not (LValue is TJSONObject) then
      Exit;
    LRecord := TJSONObject(LValue);
    if not SameText(JsonText(LRecord, 'bds_path'), ABDSPath) or
      not SameText(JsonText(LRecord, 'registry_key'), ARegistryKey) then
      Exit;
    if ValidVersion(JsonText(LRecord, 'version')) then
    begin
      Result := LRecord;
      LValue := nil;
    end;
  finally
    LValue.Free;
  end;
end;

constructor TDAIBrokerRouter.TJob.Create;
begin
  inherited;
  Finished := TEvent.Create(nil, True, False, '');
end;

destructor TDAIBrokerRouter.TJob.Destroy;
begin
  Response.Free;
  Message.Free;
  Finished.Free;
  if PeerHandle <> 0 then
    CloseHandle(PeerHandle);
  inherited;
end;

constructor TDAIBrokerRouter.TIDEEndpoint.Create;
begin
  inherited;
  Pending := TList<TJob>.Create;
end;

destructor TDAIBrokerRouter.TIDEEndpoint.Destroy;
begin
  Pending.Free;
  Tools.Free;
  if ProcessHandle <> 0 then
    CloseHandle(ProcessHandle);
  inherited;
end;

constructor TDAIBrokerRouter.Create;
begin
  inherited;
  FLock := TCriticalSection.Create;
  FEndpoints := TObjectList<TIDEEndpoint>.Create;
end;

destructor TDAIBrokerRouter.Destroy;
begin
  FEndpoints.Free;
  FLock.Free;
  inherited;
end;

function TDAIBrokerRouter.Find(const AInstanceID: string): TIDEEndpoint;
var
  LEndpoint: TIDEEndpoint;
begin
  for LEndpoint in FEndpoints do
    if LEndpoint.ID = AInstanceID then
      Exit(LEndpoint);
  Result := nil;
end;

procedure TDAIBrokerRouter.RemoveEndpoint(AEndpoint: TIDEEndpoint);
var
  LJob: TJob;
begin
  for LJob in AEndpoint.Pending do
  begin
    LJob.Response := Failure('endpoint_lost', 'Die Delphi-Instanz hat die Verbindung vor der Ausführung getrennt.');
    LJob.Finished.SetEvent;
  end;
  if Assigned(AEndpoint.ActiveJob) then
  begin
    AEndpoint.ActiveJob.Response := Failure('endpoint_lost',
      'Die Verbindung zur Delphi-Instanz wurde während des Aufrufs getrennt. Der Ausführungszustand ist unbekannt.');
    AEndpoint.ActiveJob.Finished.SetEvent;
  end;
  FEndpoints.Remove(AEndpoint);
end;

procedure TDAIBrokerRouter.PruneEndpoints;
var
  LIndex: Integer;
  LEndpoint: TIDEEndpoint;
  LNow: UInt64;
begin
  LNow := GetTickCount64;
  for LIndex := FEndpoints.Count - 1 downto 0 do
  begin
    LEndpoint := FEndpoints[LIndex];
    if (WaitForSingleObject(LEndpoint.ProcessHandle, 0) <> WAIT_TIMEOUT) or
      ((LEndpoint.ActiveJobID = '') and (LNow - LEndpoint.LastSeen >= CIdleTTL)) or
      ((LEndpoint.ActiveJobID <> '') and (LNow - LEndpoint.ActiveSince >= CAbandonedJobTTL)) then
      RemoveEndpoint(LEndpoint);
  end;
end;

function TDAIBrokerRouter.ParseSelector(const ARequest: TJSONObject; out ASelector: TSelector): Boolean;
var
  LValue: TJSONValue;
  LObject: TJSONObject;
  LPair: TJSONPair;
  LPID: UInt64;
begin
  ASelector := Default(TSelector);
  LValue := ARequest.GetValue('ide');
  if not Assigned(LValue) then
    Exit(True);
  if not (LValue is TJSONObject) then
    Exit(False);
  LObject := TJSONObject(LValue);
  for LPair in LObject do
  begin
    if LPair.JsonString.Value = 'pid' then
    begin
      if (ASelector.PID <> 0) or not (LPair.JsonValue is TJSONNumber) or
        not TryStrToUInt64(LPair.JsonValue.Value, LPID) or (LPID = 0) or (LPID > High(Cardinal)) then
        Exit(False);
      ASelector.PID := Cardinal(LPID);
      Continue;
    end;
    if not (LPair.JsonValue is TJSONString) or (LPair.JsonValue.Value = '') then
      Exit(False);
    if LPair.JsonString.Value = 'instance_id' then
    begin
      if (ASelector.InstanceID <> '') or (Length(LPair.JsonValue.Value) > 64) or
        HasControlCharacters(LPair.JsonValue.Value) then
        Exit(False);
      ASelector.InstanceID := LPair.JsonValue.Value;
    end
    else if LPair.JsonString.Value = 'bds_path' then
    begin
      if ASelector.BDSPath <> '' then
        Exit(False);
      ASelector.BDSPath := NormalizeBDSPath(LPair.JsonValue.Value);
      if ASelector.BDSPath = '' then
        Exit(False);
    end
    else if LPair.JsonString.Value = 'registry_key' then
    begin
      if ASelector.RegistryKey <> '' then
        Exit(False);
      ASelector.RegistryKey := NormalizeRegistryKey(LPair.JsonValue.Value);
      if ASelector.RegistryKey = '' then
        Exit(False);
    end
    else if LPair.JsonString.Value = 'architecture' then
    begin
      if ASelector.Architecture <> '' then
        Exit(False);
      ASelector.Architecture := NormalizeArchitecture(LPair.JsonValue.Value);
      if ASelector.Architecture = '' then
        Exit(False);
    end
    else
      Exit(False);
  end;
  Result := True;
end;

function TDAIBrokerRouter.SelectEndpoint(const ASelector: TSelector; out AError: TJSONObject): TIDEEndpoint;
var
  LEndpoint, LExact, LLogical: TIDEEndpoint;
  LExactCount, LLogicalCount: Integer;
begin
  Result := nil;
  AError := nil;
  LExact := nil;
  LLogical := nil;
  LExactCount := 0;
  LLogicalCount := 0;
  for LEndpoint in FEndpoints do
  begin
    if ((ASelector.InstanceID <> '') and (ASelector.InstanceID <> LEndpoint.ID)) or
      ((ASelector.BDSPath <> '') and not SameText(ASelector.BDSPath, LEndpoint.BDSPath)) or
      ((ASelector.RegistryKey <> '') and not SameText(ASelector.RegistryKey, LEndpoint.RegistryKey)) then
      Continue;
    LLogical := LEndpoint;
    Inc(LLogicalCount);
    if ((ASelector.PID <> 0) and (ASelector.PID <> LEndpoint.PID)) or
      ((ASelector.Architecture <> '') and (ASelector.Architecture <> LEndpoint.Architecture)) then
      Continue;
    LExact := LEndpoint;
    Inc(LExactCount);
  end;
  if LExactCount = 1 then
    Exit(LExact);
  if LExactCount > 1 then
    AError := ErrorForSelection('ambiguous_target')
  else if ASelector.InstanceID <> '' then
    AError := ErrorForSelection('instance_unavailable')
  else if (ASelector.BDSPath <> '') and (ASelector.RegistryKey <> '') and (LLogicalCount = 1) then
    Result := LLogical
  else if (ASelector.BDSPath <> '') and (ASelector.RegistryKey <> '') and (LLogicalCount > 1) then
    AError := ErrorForSelection('ambiguous_target')
  else
    AError := ErrorForSelection('ide_offline');
end;

function TDAIBrokerRouter.RegisterEndpoint(const ARequest: TJSONObject; APeerPID: Cardinal): TJSONObject;
var
  LEndpoint: TIDEEndpoint;
  LDeclaredPath, LProcessPath, LIDEProfile: string;
  LProfile: TJSONValue;
  LIndex: Integer;
begin
  LEndpoint := TIDEEndpoint.Create;
  try
    LEndpoint.PID := APeerPID;
    LEndpoint.ProcessHandle := OpenProcess(CProcessQueryLimited or SYNCHRONIZE, False, APeerPID);
    if (LEndpoint.ProcessHandle = 0) or (WaitForSingleObject(LEndpoint.ProcessHandle, 0) <> WAIT_TIMEOUT) then
      Exit(Failure('invalid_endpoint', 'Der IDE-Prozess konnte nicht überprüft werden.'));
    LProcessPath := PathOf(LEndpoint.ProcessHandle);
    LEndpoint.BDSPath := ResolveProcessPath(LProcessPath);
    LEndpoint.Architecture := ProcessArchitecture(LEndpoint.ProcessHandle);
    LEndpoint.CreationTime := CreationTimeOf(LEndpoint.ProcessHandle);
    LDeclaredPath := NormalizeBDSPath(JsonText(ARequest, 'bds_path'));
    if (LEndpoint.BDSPath = '') or (LEndpoint.CreationTime = '') or (LEndpoint.Architecture = '') or
      (not SameText(LDeclaredPath, LEndpoint.BDSPath) and not SameText(LDeclaredPath, LProcessPath)) or
      (NormalizeArchitecture(JsonText(ARequest, 'architecture')) <> LEndpoint.Architecture) then
      Exit(Failure('invalid_endpoint', 'Die Registrierung stimmt nicht mit dem verbundenen Delphi-Prozess überein.'));
    LEndpoint.RegistryKey := NormalizeRegistryKey(JsonText(ARequest, 'registry_key'));
    LEndpoint.Version := JsonText(ARequest, 'version');
    if (LEndpoint.RegistryKey = '') or not ValidVersion(LEndpoint.Version) then
      Exit(Failure('invalid_endpoint', 'Das IDE-Registry-Profil oder die DAI-Version ist ungültig.'));
    LProfile := ARequest.GetValue('ide_profile');
    if Assigned(LProfile) then
    begin
      if not (LProfile is TJSONString) or not ValidLaunchProfile(LProfile.Value) then
        Exit(Failure('invalid_endpoint', 'Das IDE-Startprofil ist ungültig.'));
      LIDEProfile := LProfile.Value;
    end;
    LEndpoint.Tools := CopyCatalog(ARequest.GetValue('tools'));
    if not Assigned(LEndpoint.Tools) then
      Exit(Failure('invalid_catalog', 'Der DAI-Werkzeugkatalog ist ungültig oder zu groß.'));
    LEndpoint.ID := NewID;
    FLock.Acquire;
    try
      PruneEndpoints;
      for LIndex := FEndpoints.Count - 1 downto 0 do
        if FEndpoints[LIndex].PID = APeerPID then
          RemoveEndpoint(FEndpoints[LIndex]);
      if FEndpoints.Count >= CMaxEndpoints then
        Exit(Failure('busy', 'Der Broker verwaltet bereits die maximale Zahl an Delphi-Instanzen.'));
      SaveCatalog(LEndpoint.BDSPath, LEndpoint.RegistryKey, LEndpoint.Version, LIDEProfile, LEndpoint.Tools);
      LEndpoint.LastSeen := GetTickCount64;
      Result := Success;
      Result.AddPair('instance_id', LEndpoint.ID);
      FEndpoints.Add(LEndpoint);
      LEndpoint := nil;
    finally
      FLock.Release;
    end;
  finally
    LEndpoint.Free;
  end;
end;

function TDAIBrokerRouter.ServeEndpoint(const AOperation: string; const ARequest: TJSONObject; APeerPID: Cardinal): TJSONObject;
var
  LEndpoint: TIDEEndpoint;
  LJob: TJob;
  LJobID: string;
  LReply, LStatus: TJSONValue;
  LHTTPStatus: Integer;
begin
  FLock.Acquire;
  try
    PruneEndpoints;
    LEndpoint := Find(JsonText(ARequest, 'instance_id'));
    if not Assigned(LEndpoint) or (LEndpoint.PID <> APeerPID) then
      Exit(Failure('unknown_instance', 'Diese Delphi-Instanz ist beim Broker nicht registriert.'));
    LEndpoint.LastSeen := GetTickCount64;
    if AOperation = 'detach' then
    begin
      RemoveEndpoint(LEndpoint);
      Exit(Success);
    end;
    if AOperation = 'poll' then
    begin
      Result := Success;
      if LEndpoint.ActiveJobID <> '' then
        Exit;
      while LEndpoint.Pending.Count > 0 do
      begin
        LJob := LEndpoint.Pending[0];
        LEndpoint.Pending.Delete(0);
        if WaitForSingleObject(LJob.PeerHandle, 0) <> WAIT_TIMEOUT then
          LJob.Response := Failure('endpoint_lost', 'Der aufrufende MCP-Client ist nicht mehr verbunden.')
        else if LEndpoint.LastSeen - LJob.QueuedAt >= CQueueTimeout then
          LJob.Response := Failure('busy', 'Die Delphi-Instanz konnte den Aufruf nicht rechtzeitig übernehmen.');
        if Assigned(LJob.Response) then
        begin
          LJob.Finished.SetEvent;
          Continue;
        end;
        Result.AddPair('job_id', LJob.ID);
        Result.AddPair('message', LJob.Message.Clone as TJSONObject);
        Result.AddPair('session_id', LJob.SessionID);
        if LJob.ClientName <> '' then
          Result.AddPair('client_name', LJob.ClientName);
        LJob.DispatchedAt := LEndpoint.LastSeen;
        LEndpoint.ActiveSince := LJob.DispatchedAt;
        LEndpoint.ActiveJobID := LJob.ID;
        LEndpoint.ActiveJob := LJob;
        LJob.Finished.SetEvent;
        Break;
      end;
      Exit;
    end;
    LJobID := JsonText(ARequest, 'job_id');
    if (LJobID <> '') and (LJobID = LEndpoint.CompletedJobID) then
      Exit(Success);
    if (LJobID = '') or (LJobID <> LEndpoint.ActiveJobID) then
      Exit(Failure('unknown_job', 'Der Auftrag gehört nicht mehr zu dieser Delphi-Instanz.'));
    LJob := LEndpoint.ActiveJob;
    if Assigned(LJob) then
    begin
      LReply := ARequest.GetValue('reply');
      if not (LReply is TJSONObject) and
        (Assigned(LJob.Message.GetValue('id')) or (Assigned(LReply) and not (LReply is TJSONNull))) then
        Exit(Failure('invalid_reply', 'Die Delphi-Instanz hat keine gültige MCP-Antwort geliefert.'));
      LHTTPStatus := 200;
      LStatus := ARequest.GetValue('http_status');
      if Assigned(LStatus) and (not (LStatus is TJSONNumber) or
        not TryStrToInt(LStatus.Value, LHTTPStatus) or (LHTTPStatus < 100) or (LHTTPStatus > 599)) then
        Exit(Failure('invalid_reply', 'Der Status der MCP-Antwort ist ungültig.'));
      LJob.Response := Success;
      LJob.Response.AddPair('instance_id', LEndpoint.ID);
      LJob.Response.AddPair('http_status', TJSONNumber.Create(LHTTPStatus));
      if LReply is TJSONObject then
        LJob.Response.AddPair('reply', LReply.Clone as TJSONObject);
      LJob.Finished.SetEvent;
    end;
    LEndpoint.CompletedJobID := LJobID;
    LEndpoint.ActiveJob := nil;
    LEndpoint.ActiveJobID := '';
    Result := Success;
  finally
    FLock.Release;
  end;
end;

function TDAIBrokerRouter.ListEndpoints: TJSONObject;
var
  LInstances: TJSONArray;
  LEndpoint: TIDEEndpoint;
  LItem: TJSONObject;
begin
  FLock.Acquire;
  try
    PruneEndpoints;
    Result := Success;
    LInstances := TJSONArray.Create;
    Result.AddPair('instances', LInstances);
    for LEndpoint in FEndpoints do
    begin
      LItem := TJSONObject.Create;
      LInstances.AddElement(LItem);
      LItem.AddPair('instance_id', LEndpoint.ID);
      LItem.AddPair('bds_path', LEndpoint.BDSPath);
      LItem.AddPair('registry_key', LEndpoint.RegistryKey);
      LItem.AddPair('architecture', LEndpoint.Architecture);
      LItem.AddPair('version', LEndpoint.Version);
      LItem.AddPair('pid', TJSONNumber.Create(Int64(LEndpoint.PID)));
      LItem.AddPair('creation_time', LEndpoint.CreationTime);
    end;
  finally
    FLock.Release;
  end;
end;

function TDAIBrokerRouter.Catalog(const ARequest: TJSONObject): TJSONObject;
var
  LSelector: TSelector;
  LEndpoint: TIDEEndpoint;
  LError: TJSONObject;
  LTools: TJSONArray;
  LRecord: TJSONObject;
begin
  if not ParseSelector(ARequest, LSelector) then
    Exit(Failure('invalid_selector', 'Die Delphi-Auswahl enthält ungültige Angaben.'));
  FLock.Acquire;
  try
    PruneEndpoints;
    LEndpoint := SelectEndpoint(LSelector, LError);
    if Assigned(LEndpoint) then
    begin
      Result := Success;
      Result.AddPair('cached', TJSONBool.Create(False));
      Result.AddPair('instance_id', LEndpoint.ID);
      Result.AddPair('version', LEndpoint.Version);
      Result.AddPair('tools', LEndpoint.Tools.Clone as TJSONArray);
      Exit;
    end;
    if (LSelector.InstanceID <> '') or (LSelector.BDSPath = '') or (LSelector.RegistryKey = '') or
      (JsonText(LError, 'code') <> 'ide_offline') then
      Exit(LError);
    LError.Free;
  finally
    FLock.Release;
  end;
  LRecord := ReadCatalogRecord(LSelector.BDSPath, LSelector.RegistryKey);
  if not Assigned(LRecord) then
    Exit(ErrorForSelection('ide_offline'));
  try
    LTools := CopyCatalog(LRecord.GetValue('tools'));
    if not Assigned(LTools) then
      Exit(ErrorForSelection('ide_offline'));
    Result := Success;
    Result.AddPair('cached', TJSONBool.Create(True));
    Result.AddPair('version', JsonText(LRecord, 'version'));
    Result.AddPair('tools', LTools);
  finally
    LRecord.Free;
  end;
end;

function TDAIBrokerRouter.LaunchTarget(const ARequest: TJSONObject): TJSONObject;
var
  LSelector: TSelector;
  LRecord: TJSONObject;
  LProfile: TJSONValue;
begin
  if not ParseSelector(ARequest, LSelector) or (LSelector.BDSPath = '') or (LSelector.RegistryKey = '') or
    (LSelector.InstanceID <> '') or (LSelector.PID <> 0) or (LSelector.Architecture <> '') then
    Exit(Failure('invalid_selector', 'Zum Starten sind der genaue IDE-Programmpfad und das Basis-Registry-Profil erforderlich.'));
  LRecord := ReadCatalogRecord(LSelector.BDSPath, LSelector.RegistryKey);
  if not Assigned(LRecord) then
    Exit(Failure('ide_offline', 'Für dieses IDE-Profil wurde noch kein Startziel bestätigt.'));
  try
    LProfile := LRecord.GetValue('ide_profile');
    if not (LProfile is TJSONString) or not LaunchProfileMatchesKey(JsonText(LRecord, 'registry_key'), LProfile.Value) then
      Exit(Failure('ide_offline', 'Für dieses IDE-Profil wurde noch kein Startziel bestätigt.'));
    Result := Success;
    Result.AddPair('bds_path', JsonText(LRecord, 'bds_path'));
    Result.AddPair('registry_key', JsonText(LRecord, 'registry_key'));
    Result.AddPair('ide_profile', LProfile.Clone as TJSONString);
    Result.AddPair('version', JsonText(LRecord, 'version'));
  finally
    LRecord.Free;
  end;
end;

function TDAIBrokerRouter.CallEndpoint(const ARequest: TJSONObject; APeerPID: Cardinal): TJSONObject;
var
  LSelector: TSelector;
  LMessage: TJSONValue;
  LError: TJSONObject;
  LEndpoint: TIDEEndpoint;
  LJob: TJob;
  LSession, LClientName, LPeerTime: string;
begin
  if not ParseSelector(ARequest, LSelector) then
    Exit(Failure('invalid_selector', 'Die Delphi-Auswahl enthält ungültige Angaben.'));
  LMessage := ARequest.GetValue('message');
  LSession := JsonText(ARequest, 'session_id');
  LClientName := JsonText(ARequest, 'client_name');
  if not (LMessage is TJSONObject) or (JsonText(TJSONObject(LMessage), 'jsonrpc') <> '2.0') or
    (JsonText(TJSONObject(LMessage), 'method') = '') or (Length(LSession) > 256) or
    HasControlCharacters(LSession) or (Length(LClientName) > 256) or HasControlCharacters(LClientName) then
    Exit(Failure('invalid_request', 'Der weiterzuleitende MCP-Aufruf ist ungültig.'));
  LJob := TJob.Create;
  try
    LJob.PeerHandle := OpenProcess(CProcessQueryLimited or SYNCHRONIZE, False, APeerPID);
    LPeerTime := CreationTimeOf(LJob.PeerHandle);
    if LPeerTime = '' then
      Exit(Failure('invalid_request', 'Der aufrufende MCP-Prozess konnte nicht überprüft werden.'));
    LJob.ID := NewID;
    LJob.Message := LMessage.Clone as TJSONObject;
    LJob.ClientName := LClientName;
    FLock.Acquire;
    try
      PruneEndpoints;
      LEndpoint := SelectEndpoint(LSelector, LError);
      if not Assigned(LEndpoint) then
        Exit(LError);
      if (FConcurrentCalls >= CMaxWaitingCalls) or (LEndpoint.Pending.Count >= CMaxPendingPerIDE) then
        Exit(Failure('busy', 'Die Warteschlange des DAI-Brokers ist ausgelastet.'));
      LJob.InstanceID := LEndpoint.ID;
      if (LSession <> '') or HasThreadIdentity(LJob.Message) then
        LJob.SessionID := THashSHA2.GetHashString(LEndpoint.ID + ':' + UIntToStr(APeerPID) + ':' + LPeerTime + ':' + LSession);
      LJob.QueuedAt := GetTickCount64;
      LEndpoint.Pending.Add(LJob);
      Inc(FConcurrentCalls);
    finally
      FLock.Release;
    end;
    try
      while True do
      begin
        LJob.Finished.WaitFor(200);
        FLock.Acquire;
        try
          PruneEndpoints;
          if Assigned(LJob.Response) then
          begin
            Result := LJob.Response;
            LJob.Response := nil;
            Exit;
          end;
          LJob.Finished.ResetEvent;
          if WaitForSingleObject(LJob.PeerHandle, 0) <> WAIT_TIMEOUT then
            Exit(Failure('endpoint_lost', 'Der aufrufende MCP-Client ist nicht mehr verbunden.'));
          if (LJob.DispatchedAt = 0) and (GetTickCount64 - LJob.QueuedAt >= CQueueTimeout) then
            Exit(Failure('busy', 'Die Delphi-Instanz konnte den Aufruf nicht rechtzeitig übernehmen.'));
          if (LJob.DispatchedAt <> 0) and (GetTickCount64 - LJob.DispatchedAt >= CExecutionTimeout) then
            Exit(Failure('timeout',
              'Die Delphi-Instanz hat die Ausführung nicht rechtzeitig bestätigt. Der Ausführungszustand ist unbekannt.'));
        finally
          FLock.Release;
        end;
      end;
    finally
      FLock.Acquire;
      try
        LEndpoint := Find(LJob.InstanceID);
        if Assigned(LEndpoint) then
        begin
          LEndpoint.Pending.Remove(LJob);
          // Keep the active ID after a caller timeout. A late completion may clear it,
          // but never supply a reply to another request or dispatch the same job again.
          if LEndpoint.ActiveJob = LJob then
            LEndpoint.ActiveJob := nil;
        end;
        Dec(FConcurrentCalls);
      finally
        FLock.Release;
      end;
    end;
  finally
    LJob.Free;
  end;
end;

function TDAIBrokerRouter.Handle(const ARequest: TJSONObject; APeerPID: Cardinal): TJSONObject;
var
  LOperation: string;
begin
  if not Assigned(ARequest) then
    Exit(Failure('invalid_request', 'Ein JSON-Objekt ist erforderlich.'));
  LOperation := JsonText(ARequest, 'op');
  if LOperation = 'ping' then
    Exit(Success);
  if LOperation = 'list' then
    Exit(ListEndpoints);
  if LOperation = 'catalog' then
    Exit(Catalog(ARequest));
  if LOperation = 'launch_target' then
    Exit(LaunchTarget(ARequest));
  if LOperation = 'call' then
    Exit(CallEndpoint(ARequest, APeerPID));
  if LOperation = 'register' then
    Exit(RegisterEndpoint(ARequest, APeerPID));
  if (LOperation = 'poll') or (LOperation = 'complete') or (LOperation = 'detach') then
    Exit(ServeEndpoint(LOperation, ARequest, APeerPID));
  Result := Failure('invalid_request', 'Unbekannter DAI-Broker-Aufruf.');
end;

end.
