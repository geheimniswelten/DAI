unit h5u.DAI.Settings;

interface

uses
  System.Classes;

type
  TDAISettings = class sealed
  strict private
    class var FInstance: TDAISettings;
  private
    FEnabled: Boolean;
    FAllowIDEStartStop: Boolean;
    FLifecycleChangePending: Boolean;
    FManualClientRegistration: Boolean;
    FManualClientRegistrations: string;
    FManualRegistrationsChangePending: Boolean;
    FManualRegistrationsChangeShared: Boolean;
    FManualRegistrationChangePending: Boolean;
    FManualRegistrationChangeShared: Boolean;
    FLogAccessPoints: Boolean;
    FHTTPEnabled: Boolean;
    FPort: Integer;
    FToken: string;
    FUseSharedConnectionSettings: Boolean;
    FConnectionBaselineKnown: array[Boolean] of Boolean;
    FConnectionBaselineHTTPEnabled: array[Boolean] of Boolean;
    FConnectionBaselinePort: array[Boolean] of Integer;
    FConnectionBaselineToken: array[Boolean] of string;
    FLoadedConnectionShared: Boolean;
    FLoadedHTTPEnabled: Boolean;
    FLoadedConnectionPort: Integer;
    FLoadedConnectionToken: string;
    FCustomReadDirectories: TStringList;
    FStoredDirectoryPolicy: string;
    FLoadedDirectoryPolicy: string;
    FFollowDirectoryLinks: Boolean;
    FCustomReadDirectoriesAlwaysAllowed: Boolean;
    FRegistryRoot: string;
    procedure LoadDirectoryPolicy(const ACanAsk: Boolean);
    function GetAllowIDEStartStop: Boolean;
    function GetManualClientRegistrations: string;
    procedure SetManualClientRegistrations(const ARegistrations: string);
    function GetManualClientRegistration: Boolean;
    procedure SetManualClientRegistration(const ARegistered: Boolean);
    procedure SetAllowIDEStartStop(const AAllowed: Boolean);
    function ReadRootDirectory: string;
    function StudioVersion: string;
  public
    constructor Create;
    destructor Destroy; override;
    class destructor Finalize;
    class function Instance: TDAISettings; static;
    function GenerateToken: string;
    procedure Load;
    procedure ReviewDirectoryPolicy;
    procedure Save;
    function ReadConnectionSettings(const AShared: Boolean; out APort: Integer; out AToken: string): Boolean; overload;
    function ReadConnectionSettings(const AShared: Boolean; out APort: Integer; out AToken: string; out AHTTPEnabled: Boolean): Boolean; overload;
    function ReadHTTPEnabled(const AShared: Boolean): Boolean;
    procedure RefreshConnectionSettings;
    procedure DiscardLifecycleChange;
    procedure DiscardManualRegistrationChange;
    function ReadManualClientRegistration(const AShared: Boolean): Boolean;
    function ReadManualClientRegistrations(const AShared: Boolean): string;
    function ExpandPath(const APath: string): string;
    function LocalizedProjectsDirectoryHint: string;
    function DelphiSourceDirectory: string;
    function ToolsAPIDirectory: string;
    function CatalogRepositoryDirectory: string;
    function CatalogRepositoryAllUsersDirectory: string;
    function SamplesDirectory: string;
    function ReadOnlyRootDirectories: TArray<string>;
    property Enabled: Boolean read FEnabled write FEnabled;
    property AllowIDEStartStop: Boolean read GetAllowIDEStartStop write SetAllowIDEStartStop;
    property ManualClientRegistrations: string read GetManualClientRegistrations write SetManualClientRegistrations;
    property ManualClientRegistration: Boolean read GetManualClientRegistration write SetManualClientRegistration;
    property LogAccessPoints: Boolean read FLogAccessPoints write FLogAccessPoints;
    property HTTPEnabled: Boolean read FHTTPEnabled write FHTTPEnabled;
    property Port: Integer read FPort write FPort;
    property Token: string read FToken write FToken;
    property UseSharedConnectionSettings: Boolean read FUseSharedConnectionSettings write FUseSharedConnectionSettings;
    property FollowDirectoryLinks: Boolean read FFollowDirectoryLinks write FFollowDirectoryLinks;
    property CustomReadDirectories: TStringList read FCustomReadDirectories;
    property CustomReadDirectoriesAlwaysAllowed: Boolean read FCustomReadDirectoriesAlwaysAllowed write FCustomReadDirectoriesAlwaysAllowed;
    property RegistryRoot: string read FRegistryRoot;
  end;

implementation

uses
  System.IOUtils,
  System.Math,
  System.StrUtils,
  System.SysUtils,
  System.Win.Registry,
  Winapi.Windows,
  ToolsAPI,
  h5u.DAI.Consts,
  h5u.DAI.Localization,
  h5u.DAI.Lifecycle.Policy,
  h5u.DAI.Permissions.FileGuard,
  h5u.DAI.Types,
  h5u.DAI.Permissions.Store;

const
  CSharedConnectionRegistryRoot = 'Software\DelphiAI\DAI\Connection';
  CHTTPEnabledValue = 'HTTPEnabled';
  CDirectoryScope = 'DAI / Directory access';
  CDirectoryKey = '\PermissionsV2\Directories';
  CCustomDirectories = 'CustomReadDirectories';
  CAlwaysAllowed = 'CustomReadDirectoriesAlwaysAllowed';
  CFollowLinks = 'FollowDirectoryLinks';

function AcquireConnectionSettingsMutex: THandle;
var
  LToken: THandle;
  LTokenUser: TBytes;
  LRequired: DWORD;
  LStringSid: PChar;
  LName: string;
  LWaitResult: DWORD;
  LError: DWORD;
begin
  if not OpenProcessToken(GetCurrentProcess, TOKEN_QUERY, LToken) then
    RaiseLastOSError;
  try
    LRequired := 0;
    GetTokenInformation(LToken, TokenUser, nil, 0, LRequired);
    if LRequired = 0 then
      RaiseLastOSError;
    SetLength(LTokenUser, LRequired);
    if not GetTokenInformation(LToken, TokenUser, @LTokenUser[0], LRequired,
      LRequired) then
      RaiseLastOSError;
    LStringSid := nil;
    if not ConvertSidToStringSid(PTokenUser(@LTokenUser[0])^.User.Sid,
      LStringSid) then
      RaiseLastOSError;
    try
      LName := 'Global\DelphiAI.DAI.Connection.' + string(LStringSid);
    finally
      LocalFree(HLOCAL(LStringSid));
    end;
  finally
    CloseHandle(LToken);
  end;

  Result := CreateMutex(nil, False, PChar(LName));
  if Result = 0 then
    RaiseLastOSError;
  LWaitResult := WaitForSingleObject(Result, 5000);
  if (LWaitResult = WAIT_OBJECT_0) or (LWaitResult = WAIT_ABANDONED) then
    Exit;
  LError := GetLastError;
  CloseHandle(Result);
  if LWaitResult = WAIT_TIMEOUT then
    raise EOSError.Create('Die DAI-Verbindungseinstellungen werden gerade von einer anderen IDE gespeichert.');
  RaiseLastOSError(LError);
end;

procedure ReleaseConnectionSettingsMutex(const AMutex: THandle);
begin
  ReleaseMutex(AMutex);
  CloseHandle(AMutex);
end;

function IsValidConnectionToken(const AToken: string): Boolean;
var
  LCharacter: Char;
begin
  Result := Trim(AToken) <> '';
  if not Result then
    Exit;
  for LCharacter in AToken do
    if (Ord(LCharacter) < 32) or (Ord(LCharacter) = 127) then
      Exit(False);
end;

function ReadStoredConnectionMode(const ARegistryRoot: string): Boolean;
var
  LRegistry: TRegistry;
begin
  Result := True;
  LRegistry := TRegistry.Create(KEY_READ);
  try
    LRegistry.RootKey := HKEY_CURRENT_USER;
    if LRegistry.OpenKeyReadOnly(ARegistryRoot) and
      LRegistry.ValueExists('UseSharedConnectionSettings') then
      Result := LRegistry.ReadBool('UseSharedConnectionSettings');
  finally
    LRegistry.Free;
  end;
end;

function TryReadStoredConnectionSettings(const ARegistryRoot: string; const AShared: Boolean; out APort: Integer; out AToken: string): Boolean;
var
  LRegistry: TRegistry;
  LAccess: Cardinal;
begin
  Result := False;
  APort := 0;
  AToken := '';
  LAccess := KEY_READ;
  if AShared then
    LAccess := LAccess or KEY_WOW64_64KEY;
  LRegistry := TRegistry.Create(LAccess);
  try
    LRegistry.RootKey := HKEY_CURRENT_USER;
    if not LRegistry.OpenKeyReadOnly(ARegistryRoot) then
      Exit;
    if not LRegistry.ValueExists('Port') or not LRegistry.ValueExists('Token') then
      Exit;
    if LRegistry.GetDataType('Port') <> rdInteger then
      Exit;
    if not (LRegistry.GetDataType('Token') in [rdString, rdExpandString]) then
      Exit;
    APort := LRegistry.ReadInteger('Port');
    AToken := Trim(LRegistry.ReadString('Token'));
    Result := InRange(APort, 1024, 65535) and IsValidConnectionToken(AToken);
  finally
    LRegistry.Free;
  end;
end;

function ReadStoredHTTPEnabled(const ARegistryRoot: string; const AShared: Boolean): Boolean;
var
  LRegistry: TRegistry;
  LAccess: Cardinal;
begin
  Result := False;
  LAccess := KEY_READ;
  if AShared then
    LAccess := LAccess or KEY_WOW64_64KEY;
  LRegistry := TRegistry.Create(LAccess);
  try
    LRegistry.RootKey := HKEY_CURRENT_USER;
    if not LRegistry.OpenKeyReadOnly(ARegistryRoot) then
      Exit;
    if LRegistry.GetDataType(CHTTPEnabledValue) = rdInteger then
      Result := LRegistry.ReadBool(CHTTPEnabledValue);
  finally
    LRegistry.Free;
  end;
end;

procedure WriteStoredHTTPEnabled(const ARegistryRoot: string; const AShared, AEnabled: Boolean);
var
  LRegistry: TRegistry;
  LAccess: Cardinal;
begin
  LAccess := KEY_READ or KEY_WRITE;
  if AShared then
    LAccess := LAccess or KEY_WOW64_64KEY;
  LRegistry := TRegistry.Create(LAccess);
  try
    LRegistry.RootKey := HKEY_CURRENT_USER;
    if not LRegistry.OpenKey(ARegistryRoot, True) then
      RaiseLastOSError;
    LRegistry.WriteBool(CHTTPEnabledValue, AEnabled);
  finally
    LRegistry.Free;
  end;
end;

procedure WriteStoredConnectionSettings(const ARegistryRoot: string; const AShared: Boolean; const APort: Integer; const AToken: string);
var
  LRegistry: TRegistry;
  LAccess: Cardinal;
begin
  LAccess := KEY_READ or KEY_WRITE;
  if AShared then
    LAccess := LAccess or KEY_WOW64_64KEY;
  LRegistry := TRegistry.Create(LAccess);
  try
    LRegistry.RootKey := HKEY_CURRENT_USER;
    if not LRegistry.OpenKey(ARegistryRoot, True) then
      RaiseLastOSError;
    LRegistry.WriteInteger('Port', APort);
    LRegistry.WriteString('Token', AToken);
  finally
    LRegistry.Free;
  end;
end;

function ExpandEnvironmentStringsToString(const AValue: string): string;
var
  LRequired: Cardinal;
begin
  LRequired := ExpandEnvironmentStrings(PChar(AValue), nil, 0);
  if LRequired = 0 then
    Exit(AValue);
  SetLength(Result, LRequired);
  ExpandEnvironmentStrings(PChar(AValue), PChar(Result), LRequired);
  SetLength(Result, LRequired - 1);
end;

constructor TDAISettings.Create;
begin
  inherited Create;
  FCustomReadDirectories := TStringList.Create;
  FCustomReadDirectories.LineBreak := sLineBreak;
  FCustomReadDirectoriesAlwaysAllowed := False;
  FEnabled := True;
  FAllowIDEStartStop := True;
  FLifecycleChangePending := False;
  FManualRegistrationChangePending := False;
  FLogAccessPoints := False;
  FHTTPEnabled := False;
  FPort := CDAIDefaultPort;
  FToken := GenerateToken;
  FUseSharedConnectionSettings := True;
  FRegistryRoot := 'Software\Embarcadero\BDS\37.0\' + CDAIRegistrySubKey;

  if Supports(BorlandIDEServices, IOTAServices) then
    FRegistryRoot := (BorlandIDEServices as IOTAServices).GetBaseRegistryKey + '\' + CDAIRegistrySubKey;

  Load;
end;

destructor TDAISettings.Destroy;
begin
  FCustomReadDirectories.Free;
  inherited Destroy;
end;

class destructor TDAISettings.Finalize;
begin
  FInstance.Free;
  FInstance := nil;
end;

function TDAISettings.CatalogRepositoryAllUsersDirectory: string;
begin
  Result := ExpandPath(GetEnvironmentVariable('BDSCatalogRepositoryAllUsers'));
  if Result = '' then
    Result := ExpandPath('%PUBLIC%\Documents\Embarcadero\Studio\' + StudioVersion + '\CatalogRepository');
end;

function TDAISettings.CatalogRepositoryDirectory: string;
begin
  Result := ExpandPath(GetEnvironmentVariable('BDSCatalogRepository'));
  if Result = '' then
    Result := ExpandPath('%USERPROFILE%\Documents\Embarcadero\Studio\' + StudioVersion + '\CatalogRepository');
end;

function TDAISettings.DelphiSourceDirectory: string;
begin
  Result := TPath.Combine(ReadRootDirectory, 'source');
end;

function TDAISettings.ExpandPath(const APath: string): string;
var
  LCatalog: string;
  LCatalogAllUsers: string;
  LSamples: string;
  LValue: string;
begin
  LValue := Trim(APath);
  if LValue = '' then
    Exit('');

  LValue := StringReplace(LValue, '/', '\', [rfReplaceAll]);
  LSamples := '%PUBLIC%\Documents\Embarcadero\Studio\' + StudioVersion + '\Samples';
  if SameText(LValue, '%BDS%\Samples') or StartsText('%BDS%\Samples\', LValue) then
    LValue := LSamples + Copy(LValue, Length('%BDS%\Samples') + 1, MaxInt);
  LCatalog := GetEnvironmentVariable('BDSCatalogRepository');
  if LCatalog = '' then
    LCatalog := '%USERPROFILE%\Documents\Embarcadero\Studio\' + StudioVersion + '\CatalogRepository';
  LCatalogAllUsers := GetEnvironmentVariable('BDSCatalogRepositoryAllUsers');
  if LCatalogAllUsers = '' then
    LCatalogAllUsers := '%PUBLIC%\Documents\Embarcadero\Studio\' + StudioVersion + '\CatalogRepository';
  LValue := StringReplace(LValue, '%BDSCatalogRepositoryAllUsers%', LCatalogAllUsers, [rfReplaceAll, rfIgnoreCase]);
  LValue := StringReplace(LValue, '%BDSCatalogRepository%', LCatalog, [rfReplaceAll, rfIgnoreCase]);
  LValue := StringReplace(LValue, '%BDS%', ReadRootDirectory, [rfReplaceAll, rfIgnoreCase]);
  Result := TPath.GetFullPath(ExpandEnvironmentStringsToString(LValue));
  if not SameText(Result, TPath.GetPathRoot(Result)) then
    Result := ExcludeTrailingPathDelimiter(Result);
end;

function TDAISettings.GenerateToken: string;
var
  LGuid: TGUID;
begin
  CreateGUID(LGuid);
  Result := LowerCase(StringReplace(StringReplace(GUIDToString(LGuid), '{', '', []), '}', '', []));
end;

class function TDAISettings.Instance: TDAISettings;
begin
  if FInstance = nil then
    FInstance := TDAISettings.Create;
  Result := FInstance;
end;

procedure TDAISettings.DiscardLifecycleChange;
begin
  FLifecycleChangePending := False;
end;

procedure TDAISettings.DiscardManualRegistrationChange;
begin
  FManualRegistrationChangePending := False;
  FManualRegistrationsChangePending := False;
end;

function TDAISettings.ReadManualClientRegistration(const AShared: Boolean): Boolean;
var
  LRegistry: TRegistry;
  LRegistryRoot: string;
  LAccess: Cardinal;
begin
  Result := False;
  LAccess := KEY_READ;
  if AShared then
  begin
    LRegistryRoot := CSharedConnectionRegistryRoot;
    LAccess := LAccess or KEY_WOW64_64KEY;
  end
  else
    LRegistryRoot := FRegistryRoot;
  LRegistry := TRegistry.Create(LAccess);
  try
    LRegistry.RootKey := HKEY_CURRENT_USER;
    if LRegistry.OpenKeyReadOnly(LRegistryRoot) and LRegistry.ValueExists('ManualClientRegistration') and
      (LRegistry.GetDataType('ManualClientRegistration') = rdInteger) then
      Result := LRegistry.ReadBool('ManualClientRegistration');
  finally
    LRegistry.Free;
  end;
end;

function CanonicalManualClientRegistrations(const AValue: string): string;
var
  LItem: string;
  LEigent, LGeminiDesktop: Boolean;
begin
  LEigent := False;
  LGeminiDesktop := False;
  for LItem in AValue.Split([';']) do
  begin
    if SameText(Trim(LItem), 'eigent') then
      LEigent := True
    else if SameText(Trim(LItem), 'gemini-desktop') then
      LGeminiDesktop := True;
  end;
  Result := '';
  if LEigent then
    Result := 'eigent';
  if LGeminiDesktop then
  begin
    if Result <> '' then
      Result := Result + ';';
    Result := Result + 'gemini-desktop';
  end;
end;

function TDAISettings.ReadManualClientRegistrations(const AShared: Boolean): string;
var
  LRegistry: TRegistry;
  LRegistryRoot: string;
  LAccess: Cardinal;
begin
  Result := '';
  LAccess := KEY_READ;
  if AShared then
  begin
    LRegistryRoot := CSharedConnectionRegistryRoot;
    LAccess := LAccess or KEY_WOW64_64KEY;
  end
  else
    LRegistryRoot := FRegistryRoot;
  LRegistry := TRegistry.Create(LAccess);
  try
    LRegistry.RootKey := HKEY_CURRENT_USER;
    if LRegistry.OpenKeyReadOnly(LRegistryRoot) and LRegistry.ValueExists('ManualClientRegistrations') and
      (LRegistry.GetDataType('ManualClientRegistrations') = rdString) then
      Result := CanonicalManualClientRegistrations(LRegistry.ReadString('ManualClientRegistrations'));
  finally
    LRegistry.Free;
  end;
end;

function TDAISettings.GetManualClientRegistrations: string;
begin
  if FManualRegistrationsChangePending and (FManualRegistrationsChangeShared = FUseSharedConnectionSettings) then
    Exit(FManualClientRegistrations);
  Result := ReadManualClientRegistrations(FUseSharedConnectionSettings);
end;

procedure TDAISettings.SetManualClientRegistrations(const ARegistrations: string);
begin
  FManualClientRegistrations := CanonicalManualClientRegistrations(ARegistrations);
  FManualRegistrationsChangeShared := FUseSharedConnectionSettings;
  FManualRegistrationsChangePending := True;
end;

function TDAISettings.GetManualClientRegistration: Boolean;
begin
  if FManualRegistrationChangePending and (FManualRegistrationChangeShared = FUseSharedConnectionSettings) then
    Exit(FManualClientRegistration);
  // Read the current destination so another IDE's confirmation is observed.
  Result := ReadManualClientRegistration(FUseSharedConnectionSettings);
end;

procedure TDAISettings.SetManualClientRegistration(const ARegistered: Boolean);
begin
  FManualClientRegistration := ARegistered;
  FManualRegistrationChangeShared := FUseSharedConnectionSettings;
  FManualRegistrationChangePending := True;
end;

function TDAISettings.GetAllowIDEStartStop: Boolean;
var
  LReason: string;
begin
  if FLifecycleChangePending then
    Exit(FAllowIDEStartStop);
  Result := TDAILifecyclePolicy.ReadAllowed(LReason);
end;

procedure TDAISettings.SetAllowIDEStartStop(const AAllowed: Boolean);
begin
  FAllowIDEStartStop := AAllowed;
  FLifecycleChangePending := True;
end;

function DirectoryPolicyContent(const ADirectories: string; const AAlways, AFollow: Boolean): string;
begin
  // Two fixed-width flags followed by the exact directory list.
  Result := IntToStr(Ord(AAlways)) + IntToStr(Ord(AFollow)) + ADirectories;
end;

function ReadDirectoryPolicy(const ARegistry: TRegistry; out ADirectories: string; out AAlways, AFollow: Boolean): string;

  function ReadFlag(const AName: string): Boolean;
  var
    LValue: Integer;
  begin
    if not ARegistry.ValueExists(AName) then
      Exit(False);
    LValue := ARegistry.ReadInteger(AName);
    if not (LValue in [0, 1]) then
      raise EInvalidOperation.Create('Ungültiger Wert für ' + AName);
    Result := LValue = 1;
  end;

begin
  ADirectories := '';
  AAlways := False;
  AFollow := False;
  if not (ARegistry.ValueExists(CCustomDirectories) or ARegistry.ValueExists(CAlwaysAllowed) or ARegistry.ValueExists(CFollowLinks)) then
    Exit('');
  if ARegistry.ValueExists(CCustomDirectories) then
  begin
    if (ARegistry.GetDataType(CCustomDirectories) <> rdString) or (ARegistry.GetDataSize(CCustomDirectories) > 131074) then
      raise EInvalidOperation.Create('Ungültige Liste der Leseverzeichnisse.');
    ADirectories := ARegistry.ReadString(CCustomDirectories);
    if ARegistry.GetDataSize(CCustomDirectories) <> (Length(ADirectories) + 1) * SizeOf(Char) then
      raise EInvalidOperation.Create('Ungültige Länge der Leseverzeichnisse.');
  end;
  AAlways := ReadFlag(CAlwaysAllowed);
  AFollow := ReadFlag(CFollowLinks);
  Result := DirectoryPolicyContent(ADirectories, AAlways, AFollow);
end;

function StoredDirectoryPolicy(const AProfile: string; out ADirectories: string; out AAlways, AFollow: Boolean): string;
var
  LRegistry: TRegistry;
begin
  Result := '';
  LRegistry := TRegistry.Create(KEY_READ);
  try
    LRegistry.RootKey := HKEY_CURRENT_USER;
    if LRegistry.OpenKeyReadOnly(AProfile) then
      Result := ReadDirectoryPolicy(LRegistry, ADirectories, AAlways, AFollow);
  finally
    LRegistry.Free;
  end;
end;

// The caller acquires the settings mutex only for the final compare and write.
procedure StoreDirectoryPolicy(const ARoot, ABaseline, ADirectories: string; const AAlways, AFollow: Boolean);
var
  LRegistry: TRegistry;
  LDirectories: string;
  LAlways, LFollow: Boolean;
begin
  LRegistry := TRegistry.Create(KEY_READ or KEY_WRITE);
  try
    LRegistry.RootKey := HKEY_CURRENT_USER;
    if not LRegistry.OpenKey(ARoot + CDirectoryKey, True) then
      RaiseLastOSError;
    if ABaseline <> ReadDirectoryPolicy(LRegistry, LDirectories, LAlways, LFollow) then
      raise EInvalidOperation.Create('Die Verzeichnisfreigaben wurden zwischenzeitlich geändert. Bitte die DAI-Optionen erneut öffnen.');
    LRegistry.WriteString(CCustomDirectories, ADirectories);
    LRegistry.WriteBool(CAlwaysAllowed, AAlways);
    LRegistry.WriteBool(CFollowLinks, AFollow);
    DAISealPolicy(ARoot, CDirectoryScope, DirectoryPolicyContent(ADirectories, AAlways, AFollow));
  finally
    LRegistry.Free;
  end;
end;

procedure TDAISettings.LoadDirectoryPolicy(const ACanAsk: Boolean);
var
  LRoot, LSource, LScope, LDirectories, LDetails, LSnapshot: string;
  LMutex: THandle;
  LAlways, LFollow: Boolean;

  function FlagText(const AValue: Boolean): string;
  begin
    if AValue then
      Result := DAIText('Ja', 'Yes', 'Oui', 'はい')
    else
      Result := DAIText('Nein', 'No', 'Non', 'いいえ');
  end;

begin
  // Keep the stored snapshot separate from the safe defaults shown after a refusal.
  FCustomReadDirectories.Clear;
  FCustomReadDirectoriesAlwaysAllowed := False;
  FFollowDirectoryLinks := False;
  DAISetFollowDirectoryLinks(False);
  FLoadedDirectoryPolicy := DirectoryPolicyContent('', False, False);
  FStoredDirectoryPolicy := '';
  try
    LRoot := DAIPolicyRoot(FRegistryRoot);
    LSource := LRoot + CDirectoryKey;
    LScope := CDirectoryScope;
    FStoredDirectoryPolicy := StoredDirectoryPolicy(LSource, LDirectories, LAlways, LFollow);
    LSnapshot := FStoredDirectoryPolicy;
    if LSnapshot = '' then
    begin
      if not ACanAsk then
        Exit;
      // A legacy IDE-specific grant becomes global only after its own explicit review.
      LSource := FRegistryRoot;
      LScope := CDirectoryScope + ' / ' + FRegistryRoot;
      LSnapshot := StoredDirectoryPolicy(LSource, LDirectories, LAlways, LFollow);
      if LSnapshot = '' then
        Exit;
    end;
    LDetails := DAIText('Lesen immer erlauben', 'Always allow reading', 'Toujours autoriser la lecture', '常に読み取りを許可') + ' = ' + FlagText(LAlways) +
      sLineBreak + DAIText('Verzeichnisverknüpfungen folgen', 'Follow directory links', 'Suivre les liens de dossiers', 'ディレクトリリンクをたどる') + ' = ' + FlagText(LFollow) +
      sLineBreak + DAIText('Zusätzliche Leseverzeichnisse', 'Additional read directories', 'Dossiers de lecture supplémentaires', '追加の読み取りディレクトリ') + sLineBreak + LDirectories;
    LDetails := DAIText('Gilt für alle Delphi-Profile dieses Benutzers', 'Applies to all Delphi profiles of this user',
      'Pour tous les profils Delphi de cet utilisateur', 'このユーザーのすべての Delphi プロファイルに適用') + sLineBreak + LDetails;
    if not DAIPolicyTrusted(LRoot, LScope, LSnapshot, LDetails, ACanAsk) then
      Exit;
    if LSnapshot <> StoredDirectoryPolicy(LSource, LDirectories, LAlways, LFollow) then
      Exit;
    if FStoredDirectoryPolicy = '' then
    begin
      LMutex := AcquireConnectionSettingsMutex;
      try
        StoreDirectoryPolicy(LRoot, '', LDirectories, LAlways, LFollow);
        FStoredDirectoryPolicy := LSnapshot;
      finally
        ReleaseConnectionSettingsMutex(LMutex);
      end;
    end;
    FCustomReadDirectories.Text := LDirectories;
    FCustomReadDirectoriesAlwaysAllowed := LAlways;
    FFollowDirectoryLinks := LFollow;
    FLoadedDirectoryPolicy := DirectoryPolicyContent(FCustomReadDirectories.Text, LAlways, LFollow);
    DAISetFollowDirectoryLinks(LFollow);
  except
    on E: ERegistryException do
      Exit;
    on E: EInvalidOperation do
      Exit;
  end;
end;

procedure TDAISettings.ReviewDirectoryPolicy;
begin
  if Self = FInstance then
    TDAIPermissionStore.GetLevel(pcIDEOptions, '');
  LoadDirectoryPolicy(True);
end;

procedure TDAISettings.Load;
var
  LRegistry: TRegistry;
  LMutex: THandle;
  LFallbackPort: Integer;
  LFallbackToken: string;
  LLegacyPort: Integer;
  LLegacyToken: string;
  LHasLegacyPair: Boolean;
begin
  DiscardLifecycleChange;
  DiscardManualRegistrationChange;
  FUseSharedConnectionSettings := True;
  FConnectionBaselineKnown[False] := False;
  FConnectionBaselineKnown[True] := False;
  LFallbackPort := FPort;
  if not InRange(LFallbackPort, 1024, 65535) then
    LFallbackPort := CDAIDefaultPort;
  LFallbackToken := Trim(FToken);
  if not IsValidConnectionToken(LFallbackToken) then
    LFallbackToken := GenerateToken;
  LLegacyPort := LFallbackPort;
  LLegacyToken := LFallbackToken;
  LMutex := AcquireConnectionSettingsMutex;
  try
    FUseSharedConnectionSettings := ReadStoredConnectionMode(FRegistryRoot);
    LHasLegacyPair := TryReadStoredConnectionSettings(FRegistryRoot, False,
      LLegacyPort, LLegacyToken);
    if not LHasLegacyPair then
    begin
      LLegacyPort := LFallbackPort;
      LLegacyToken := LFallbackToken;
    end;
    LRegistry := TRegistry.Create(KEY_READ);
    try
      LRegistry.RootKey := HKEY_CURRENT_USER;
      if LRegistry.OpenKeyReadOnly(FRegistryRoot) then
      begin
        if LRegistry.ValueExists('Enabled') then
          FEnabled := LRegistry.ReadBool('Enabled');
        if LRegistry.ValueExists('LogAccessPoints') then
          FLogAccessPoints := LRegistry.ReadBool('LogAccessPoints');
        if not FUseSharedConnectionSettings then
        begin
          if LRegistry.ValueExists('Port') then
            LLegacyPort := LRegistry.ReadInteger('Port');
          if LRegistry.ValueExists('Token') then
            LLegacyToken := Trim(LRegistry.ReadString('Token'));
        end;
      end;
    finally
      LRegistry.Free;
    end;

    if FUseSharedConnectionSettings then
    begin
      // First load publishes the pair immediately, so another IDE uses it even
      // when this IDE has never opened or saved its options.
      if not TryReadStoredConnectionSettings(CSharedConnectionRegistryRoot, True,
        FPort, FToken) then
      begin
        if LHasLegacyPair then
        begin
          FPort := LLegacyPort;
          FToken := LLegacyToken;
        end
        else
        begin
          FPort := LFallbackPort;
          FToken := LFallbackToken;
        end;
        WriteStoredConnectionSettings(CSharedConnectionRegistryRoot, True,
          FPort, FToken);
      end;
    end
    else
    begin
      FPort := LLegacyPort;
      FToken := LLegacyToken;
      if not InRange(FPort, 1024, 65535) then
        FPort := CDAIDefaultPort;
      if FToken = '' then
        FToken := GenerateToken;
    end;
    if FUseSharedConnectionSettings then
      FHTTPEnabled := ReadStoredHTTPEnabled(CSharedConnectionRegistryRoot, True)
    else
      FHTTPEnabled := ReadStoredHTTPEnabled(FRegistryRoot, False);
    FConnectionBaselineKnown[FUseSharedConnectionSettings] := True;
    FConnectionBaselineHTTPEnabled[FUseSharedConnectionSettings] := FHTTPEnabled;
    FConnectionBaselinePort[FUseSharedConnectionSettings] := FPort;
    FConnectionBaselineToken[FUseSharedConnectionSettings] := FToken;
    FLoadedConnectionShared := FUseSharedConnectionSettings;
    FLoadedHTTPEnabled := FHTTPEnabled;
    FLoadedConnectionPort := FPort;
    FLoadedConnectionToken := FToken;
  finally
    ReleaseConnectionSettingsMutex(LMutex);
  end;
  // During construction only already-approved settings can be used. The runtime
  // and options page may request a review after the instance is fully initialized.
  LoadDirectoryPolicy(False);
end;

function TDAISettings.ReadConnectionSettings(const AShared: Boolean; out APort: Integer; out AToken: string): Boolean;
var
  LHTTPEnabled: Boolean;
begin
  Result := ReadConnectionSettings(AShared, APort, AToken, LHTTPEnabled);
end;

function TDAISettings.ReadConnectionSettings(const AShared: Boolean; out APort: Integer; out AToken: string; out AHTTPEnabled: Boolean): Boolean;
var
  LRegistryRoot: string;
  LMutex: THandle;
begin
  if AShared then
    LRegistryRoot := CSharedConnectionRegistryRoot
  else
    LRegistryRoot := FRegistryRoot;
  LMutex := AcquireConnectionSettingsMutex;
  try
    Result := TryReadStoredConnectionSettings(LRegistryRoot, AShared, APort, AToken);
    if not Result then
    begin
      APort := FPort;
      AToken := FToken;
    end;
    // A preview is also the edit baseline for that destination. Active values
    // and the registry remain unchanged until the options are applied.
    FConnectionBaselineKnown[AShared] := True;
    AHTTPEnabled := ReadStoredHTTPEnabled(LRegistryRoot, AShared);
    FConnectionBaselineHTTPEnabled[AShared] := AHTTPEnabled;
    FConnectionBaselinePort[AShared] := APort;
    FConnectionBaselineToken[AShared] := AToken;
  finally
    ReleaseConnectionSettingsMutex(LMutex);
  end;
end;

function TDAISettings.ReadHTTPEnabled(const AShared: Boolean): Boolean;
var
  LRegistryRoot: string;
  LMutex: THandle;
begin
  if AShared then
    LRegistryRoot := CSharedConnectionRegistryRoot
  else
    LRegistryRoot := FRegistryRoot;
  LMutex := AcquireConnectionSettingsMutex;
  try
    Result := ReadStoredHTTPEnabled(LRegistryRoot, AShared);
  finally
    ReleaseConnectionSettingsMutex(LMutex);
  end;
end;

procedure TDAISettings.RefreshConnectionSettings;
var
  LRegistryRoot: string;
  LPort: Integer;
  LToken: string;
  LMutex: THandle;
  LShared: Boolean;
begin
  if (FUseSharedConnectionSettings <> FLoadedConnectionShared) or
    (FPort <> FLoadedConnectionPort) or (FToken <> FLoadedConnectionToken) or (FHTTPEnabled <> FLoadedHTTPEnabled) then
    Exit;
  LMutex := AcquireConnectionSettingsMutex;
  try
    LShared := ReadStoredConnectionMode(FRegistryRoot);
    if LShared then
      LRegistryRoot := CSharedConnectionRegistryRoot
    else
      LRegistryRoot := FRegistryRoot;
    if TryReadStoredConnectionSettings(LRegistryRoot, LShared, LPort, LToken) then
    begin
      FPort := LPort;
      FToken := LToken;
    end;
    FUseSharedConnectionSettings := LShared;
    FHTTPEnabled := ReadStoredHTTPEnabled(LRegistryRoot, LShared);
    FConnectionBaselineKnown[FUseSharedConnectionSettings] := True;
    FConnectionBaselineHTTPEnabled[FUseSharedConnectionSettings] := FHTTPEnabled;
    FConnectionBaselinePort[FUseSharedConnectionSettings] := FPort;
    FConnectionBaselineToken[FUseSharedConnectionSettings] := FToken;
    FLoadedConnectionShared := FUseSharedConnectionSettings;
    FLoadedHTTPEnabled := FHTTPEnabled;
    FLoadedConnectionPort := FPort;
    FLoadedConnectionToken := FToken;
  finally
    ReleaseConnectionSettingsMutex(LMutex);
  end;
end;

function TDAISettings.LocalizedProjectsDirectoryHint: string;
var
  LDirectory: string;
begin
  // Prefer the running IDE's directory (including overrides). Neither the
  // Studio version nor the Windows UI language determines this folder.
  LDirectory := Trim(GetEnvironmentVariable('BDSPROJECTSDIR'));
  if LDirectory <> '' then
  begin
    LDirectory := ExpandEnvironmentStringsToString(LDirectory);
    if not LDirectory.Contains('%') and not LDirectory.Contains('$(') and
      (LDirectory.StartsWith('\\') or ((Length(LDirectory) >= 3) and (Copy(LDirectory, 2, 2) = ':\'))) then
      Exit(ExpandPath(LDirectory));
  end;
  Result := ExpandPath('%USERPROFILE%\Documents\Embarcadero\Studio\' +
    DAIText('Projekte', 'Projects', 'Projets', 'プロジェクト'));
end;

function TDAISettings.ReadOnlyRootDirectories: TArray<string>;
var
  LDirectory: string;
  LItems: TArray<string>;
begin
  LItems := [
    DelphiSourceDirectory,
    ToolsAPIDirectory,
    CatalogRepositoryDirectory,
    CatalogRepositoryAllUsersDirectory,
    SamplesDirectory
  ];

  for LDirectory in FCustomReadDirectories do
    if Trim(LDirectory) <> '' then
      LItems := LItems + [ExpandPath(LDirectory)];

  Result := LItems;
end;

function TDAISettings.ReadRootDirectory: string;
begin
  Result := '';
  if Supports(BorlandIDEServices, IOTAServices) then
    Result := ExcludeTrailingPathDelimiter((BorlandIDEServices as IOTAServices).GetRootDirectory);
  if Result = '' then
    Result := ExcludeTrailingPathDelimiter(GetEnvironmentVariable('BDS'));
end;

function TDAISettings.SamplesDirectory: string;
begin
  Result := ExpandPath('%PUBLIC%\Documents\Embarcadero\Studio\' + StudioVersion + '\Samples');
end;

function TDAISettings.ToolsAPIDirectory: string;
begin
  Result := TPath.Combine(DelphiSourceDirectory, 'ToolsAPI');
end;


function TDAISettings.StudioVersion: string;
var
  LBaseRegistryKey: string;
begin
  Result := '37.0';
  if not Supports(BorlandIDEServices, IOTAServices) then
    Exit;

  LBaseRegistryKey := ExcludeTrailingPathDelimiter((BorlandIDEServices as IOTAServices).GetBaseRegistryKey);
  if LastDelimiter('\/', LBaseRegistryKey) > 0 then
    LBaseRegistryKey := Copy(LBaseRegistryKey, LastDelimiter('\/', LBaseRegistryKey) + 1, MaxInt);
  if Trim(LBaseRegistryKey) <> '' then
    Result := LBaseRegistryKey;
end;

procedure TDAISettings.Save;
var
  LRegistry: TRegistry;
  LRegistryRoot: string;
  LMutex: THandle;
  LStoredPort: Integer;
  LStoredToken: string;
  LConnectionChanged: Boolean;
  LConnectionClean: Boolean;
  LHTTPChanged: Boolean;
  LManualAccess: Cardinal;
  LContent: string;
begin
  if not InRange(FPort, 1024, 65535) then
    raise EArgumentOutOfRangeException.Create('Der Port muss zwischen 1024 und 65535 liegen.');
  if Trim(FToken) = '' then
    FToken := GenerateToken;
  if not IsValidConnectionToken(FToken) then
    raise EArgumentException.Create('Der Bearer-Token darf keine Steuerzeichen enthalten.');

  LMutex := AcquireConnectionSettingsMutex;
  try
    LConnectionClean := (FUseSharedConnectionSettings = FLoadedConnectionShared) and
      (FPort = FLoadedConnectionPort) and (FToken = FLoadedConnectionToken);
    if LConnectionClean and (FHTTPEnabled = FLoadedHTTPEnabled) then
    begin
      FUseSharedConnectionSettings := ReadStoredConnectionMode(FRegistryRoot);
      LHTTPChanged := False;
    end
    else if FConnectionBaselineKnown[FUseSharedConnectionSettings] then
      LHTTPChanged := FHTTPEnabled <> FConnectionBaselineHTTPEnabled[FUseSharedConnectionSettings]
    else
      LHTTPChanged := FHTTPEnabled <> FLoadedHTTPEnabled;
    LConnectionChanged := not FConnectionBaselineKnown[FUseSharedConnectionSettings] or
      (FPort <> FConnectionBaselinePort[FUseSharedConnectionSettings]) or
      (FToken <> FConnectionBaselineToken[FUseSharedConnectionSettings]);
    if LConnectionClean then
      LConnectionChanged := False;
    if not FConnectionBaselineKnown[FUseSharedConnectionSettings] and
      (FPort = FLoadedConnectionPort) and (FToken = FLoadedConnectionToken) then
      LConnectionChanged := False;

    if FUseSharedConnectionSettings then
      LRegistryRoot := CSharedConnectionRegistryRoot
    else
      LRegistryRoot := FRegistryRoot;
    // An unrelated options save must not replay credentials that another IDE
    // changed after this settings object or destination preview was loaded.
    if not LConnectionChanged and TryReadStoredConnectionSettings(LRegistryRoot,
      FUseSharedConnectionSettings, LStoredPort, LStoredToken) then
    begin
      FPort := LStoredPort;
      FToken := LStoredToken;
    end
    else
      WriteStoredConnectionSettings(LRegistryRoot, FUseSharedConnectionSettings,
        FPort, FToken);

    if LHTTPChanged then
      WriteStoredHTTPEnabled(LRegistryRoot, FUseSharedConnectionSettings, FHTTPEnabled)
    else
      FHTTPEnabled := ReadStoredHTTPEnabled(LRegistryRoot, FUseSharedConnectionSettings);

    LRegistry := TRegistry.Create(KEY_READ or KEY_WRITE);
    try
      LRegistry.RootKey := HKEY_CURRENT_USER;
      if not LRegistry.OpenKey(FRegistryRoot, True) then
        RaiseLastOSError;
      LRegistry.WriteBool('UseSharedConnectionSettings', FUseSharedConnectionSettings);
      LRegistry.WriteBool('Enabled', FEnabled);
      LRegistry.WriteBool('LogAccessPoints', FLogAccessPoints);
    finally
      LRegistry.Free;
    end;
    // A connection or logging change must never sign a rejected directory policy.
    LContent := DirectoryPolicyContent(FCustomReadDirectories.Text, FCustomReadDirectoriesAlwaysAllowed, FFollowDirectoryLinks);
    if LContent <> FLoadedDirectoryPolicy then
    begin
      StoreDirectoryPolicy(DAIPolicyRoot(FRegistryRoot), FStoredDirectoryPolicy, FCustomReadDirectories.Text, FCustomReadDirectoriesAlwaysAllowed, FFollowDirectoryLinks);
      FStoredDirectoryPolicy := LContent;
      FLoadedDirectoryPolicy := LContent;
    end;
    if FManualRegistrationChangePending then
    begin
      LManualAccess := KEY_READ or KEY_WRITE;
      if FManualRegistrationChangeShared then
      begin
        LRegistryRoot := CSharedConnectionRegistryRoot;
        LManualAccess := LManualAccess or KEY_WOW64_64KEY;
      end
      else
        LRegistryRoot := FRegistryRoot;
      LRegistry := TRegistry.Create(LManualAccess);
      try
        LRegistry.RootKey := HKEY_CURRENT_USER;
        if not LRegistry.OpenKey(LRegistryRoot, True) then
          RaiseLastOSError;
        LRegistry.WriteBool('ManualClientRegistration', FManualClientRegistration);
        FManualRegistrationChangePending := False;
      finally
        LRegistry.Free;
      end;
    end;
    if FManualRegistrationsChangePending then
    begin
      LManualAccess := KEY_READ or KEY_WRITE;
      if FManualRegistrationsChangeShared then
      begin
        LRegistryRoot := CSharedConnectionRegistryRoot;
        LManualAccess := LManualAccess or KEY_WOW64_64KEY;
      end
      else
        LRegistryRoot := FRegistryRoot;
      LRegistry := TRegistry.Create(LManualAccess);
      try
        LRegistry.RootKey := HKEY_CURRENT_USER;
        if not LRegistry.OpenKey(LRegistryRoot, True) then
          RaiseLastOSError;
        LRegistry.WriteString('ManualClientRegistrations', FManualClientRegistrations);
        FManualRegistrationsChangePending := False;
      finally
        LRegistry.Free;
      end;
    end;
    FConnectionBaselineKnown[FUseSharedConnectionSettings] := True;
    FConnectionBaselineHTTPEnabled[FUseSharedConnectionSettings] := FHTTPEnabled;
    FConnectionBaselinePort[FUseSharedConnectionSettings] := FPort;
    FConnectionBaselineToken[FUseSharedConnectionSettings] := FToken;
    FLoadedConnectionShared := FUseSharedConnectionSettings;
    FLoadedHTTPEnabled := FHTTPEnabled;
    FLoadedConnectionPort := FPort;
    FLoadedConnectionToken := FToken;
  finally
    ReleaseConnectionSettingsMutex(LMutex);
  end;
  if FLifecycleChangePending then
  begin
    TDAILifecyclePolicy.WriteAllowed(FAllowIDEStartStop);
    FLifecycleChangePending := False;
  end;
  DAISetFollowDirectoryLinks(FFollowDirectoryLinks);
end;

end.
