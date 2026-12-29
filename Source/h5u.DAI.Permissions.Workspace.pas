unit h5u.DAI.Permissions.Workspace;

interface

type
  // Empty owner = global rule for this Windows user. All other owners are absolute project/group
  // filenames, never a project caption or an implicit IDE group name.
  TDAIWorkspaceRule = record
    ParentLevels: Integer;
    Directories: string;
    IncludeDefault: Boolean;
    function BaseDirectory(const AOwner: string): string;
    function Roots(const AOwner: string): TArray<string>;
  end;

  TDAIWorkspace = class sealed
  public
    class function OwnerPath(const AOwner: string): string; static;
    class function ProjectRoot(const AProject: string): string; static;
    class function IsAbsolute(const APath: string): Boolean; static;
    class function Load(const AOwner: string): TDAIWorkspaceRule; static;
    class procedure Validate(const AOwner: string; const ARule: TDAIWorkspaceRule; const AFollowLinks: Boolean); static;
    class procedure Save(const AOwner: string; const ARule: TDAIWorkspaceRule); static;
    class function Roots(const AOwner: string): TArray<string>; static;
    class function InRoots(const ARoots: TArray<string>; const AFileName: string): Boolean; static;
    class function Contains(const AOwner, AFileName: string): Boolean; static;
    class function FirstGroup(const AProject: string): string; static;
    class procedure RememberGroup(const AProject, AGroup: string; const AReplace: Boolean = False); static;
    class function HasOverride(const AProject: string): Boolean; static;
  end;

implementation

uses
  System.Classes,
  System.Hash,
  System.IOUtils,
  System.JSON,
  System.SysUtils,
  System.Win.Registry,
  Winapi.Windows,
  h5u.DAI.Localization,
  h5u.DAI.Permissions.FileGuard,
  h5u.DAI.Permissions.Store,
  h5u.DAI.Settings,
  h5u.DAI.Types;

class function TDAIWorkspace.IsAbsolute(const APath: string): Boolean;
var
  LSeparator: Integer;
begin
  Result := False;
  if (Length(APath) < 3) or APath.StartsWith('\\?\') or APath.StartsWith('\\.\') then
    Exit;
  if APath.StartsWith('\\') then
  begin
    LSeparator := Pos('\', APath, 3);
    Result := (LSeparator > 3) and (LSeparator < Length(APath)) and (Copy(APath, LSeparator + 1, 1) <> '\');
  end
  else
    Result := CharInSet(APath[1], ['a'..'z', 'A'..'Z']) and (Copy(APath, 2, 2) = ':\');
end;

function DirectoryError(const APath: string): EArgumentException;
begin
  Result := EArgumentException.CreateFmt(DAIText(
    'Ungültige oder zu weit gefasste Verzeichnisfreigabe „%s“. Bitte einen konkreten Unterordner angeben.',
    'Invalid or overly broad directory permission “%s”. Specify a particular subfolder.',
    'Autorisation de répertoire incorrecte ou trop large « %s ». Indiquez un sous-dossier précis.',
    '無効または範囲の広すぎるフォルダー指定「%s」です。サブフォルダーを指定してください。'), [APath]);
end;

function NormalDirectory(const APath: string): string;
var
  LProfile, LPart: string;
begin
  if not TDAIWorkspace.IsAbsolute(APath) or (Pos(':', APath, 3) <> 0) or
    (APath.IndexOfAny([#0, #9, #10, #13, '?', '*', '"', '<', '>', '|']) >= 0) then
    raise DirectoryError(APath);
  for LPart in APath.Split(['\']) do
    if (LPart <> '.') and (LPart <> '..') and (LPart <> LPart.TrimRight([' ', '.'])) then
      raise DirectoryError(APath);
  Result := ExcludeTrailingPathDelimiter(TPath.GetFullPath(APath));
  // Never widen an ancestor selector to a drive, share or a whole user profile.
  if not TDAIWorkspace.IsAbsolute(Result) or SameText(Result, ExcludeTrailingPathDelimiter(TPath.GetPathRoot(APath))) then
    raise DirectoryError(APath);
  LProfile := System.SysUtils.GetEnvironmentVariable('USERPROFILE');
  if (LProfile <> '') and IncludeTrailingPathDelimiter(LProfile).StartsWith(IncludeTrailingPathDelimiter(Result), True) then
    raise DirectoryError(APath);
end;

class function TDAIWorkspace.OwnerPath(const AOwner: string): string;
begin
  if AOwner = '' then
    Exit('');
  if not TDAIWorkspace.IsAbsolute(AOwner) or (TPath.GetFileName(AOwner) = '') then
    raise DirectoryError(AOwner);
  Result := TPath.GetFullPath(AOwner);
  // The OTA can use the main source while GROUPPROJ uses the project file.
  if SameText(ExtractFileExt(Result), '.dpr') or SameText(ExtractFileExt(Result), '.dpk') then
    Result := ChangeFileExt(Result, '.dproj')
  else if SameText(ExtractFileExt(Result), '.bpr') or SameText(ExtractFileExt(Result), '.bpk') then
    Result := ChangeFileExt(Result, '.cbproj');
end;

class function TDAIWorkspace.ProjectRoot(const AProject: string): string;
begin
  Result := '';
  if not IsAbsolute(AProject) then
    Exit;
  try
    Result := NormalDirectory(TPath.GetDirectoryName(OwnerPath(AProject)));
  except
    on EArgumentException do
      Result := '';
  end;
end;

function TDAIWorkspaceRule.BaseDirectory(const AOwner: string): string;
var
  I: Integer;
begin
  if (ParentLevels < 0) or (ParentLevels > 2) or ((AOwner = '') and (ParentLevels <> 0)) then
    raise DirectoryError(AOwner);
  if AOwner = '' then
  begin
    if IncludeDefault then
      Exit(NormalDirectory(TDAISettings.Instance.LocalizedProjectsDirectoryHint));
    Exit('');
  end;
  Result := TPath.GetDirectoryName(TDAIWorkspace.OwnerPath(AOwner));
  for I := 1 to ParentLevels do
    Result := TPath.GetDirectoryName(Result);
  Result := NormalDirectory(Result);
end;

function ResolveAdditionalDirectory(const AOwner, AValue: string): string;
var
  LValue: string;
  LLength: DWORD;
begin
  LValue := StringReplace(Trim(AValue), '/', '\', [rfReplaceAll]);
  if LValue.Contains('%') then
  begin
    LLength := ExpandEnvironmentStrings(PChar(LValue), nil, 0);
    if (LLength = 0) or (LLength > 32768) then
      raise DirectoryError(AValue);
    SetLength(Result, LLength);
    if ExpandEnvironmentStrings(PChar(LValue), PChar(Result), LLength) <> LLength then
      raise DirectoryError(AValue);
    LValue := Copy(Result, 1, LLength - 1);
  end;
  if (LValue = '') or LValue.Contains('%') or LValue.Contains('$(') then
    raise DirectoryError(AValue);
  if not TDAIWorkspace.IsAbsolute(LValue) then
  begin
    if (AOwner = '') or LValue.StartsWith('\') or LValue.Contains(':') then
      raise DirectoryError(AValue);
    // Relative paths always start beside the config, even when ParentLevels changes.
    LValue := TPath.Combine(TPath.GetDirectoryName(TDAIWorkspace.OwnerPath(AOwner)), LValue);
  end;
  Result := NormalDirectory(LValue);
end;

function TDAIWorkspaceRule.Roots(const AOwner: string): TArray<string>;
var
  LRoot, LLine: string;
  LLines, LRoots: TStringList;
begin
  LLines := TStringList.Create;
  try
    LRoots := TStringList.Create;
    try
      LRoots.CaseSensitive := False;
      LRoot := BaseDirectory(AOwner);
      if LRoot <> '' then
        LRoots.Add(LRoot);
      LLines.Text := Directories;
      for LLine in LLines do
        if Trim(LLine) <> '' then
        begin
          LRoot := ResolveAdditionalDirectory(AOwner, LLine);
          if LRoots.IndexOf(LRoot) < 0 then
            LRoots.Add(LRoot);
        end;
      Result := LRoots.ToStringArray;
    finally
      LRoots.Free;
    end;
  finally
    LLines.Free;
  end;
end;

// Keep grants outside a checkout, shared across the user's Delphi installations.
function WorkspaceKey: string;
begin
  Result := DAIPolicyRoot(TDAISettings.Instance.RegistryRoot) + '\PermissionsV2\Workspace';
end;

function LegacyWorkspaceKey: string;
begin
  Result := TDAISettings.Instance.RegistryRoot + '\PermissionsV2\Workspace';
end;

function ValueName(const AOwner: string): string;
begin
  if AOwner = '' then
    Exit('Global');
  Result := 'Scope_' + THashSHA2.GetHashString(TDAIWorkspace.OwnerPath(AOwner).ToUpperInvariant);
end;

function WorkspaceScope(const AOwner: string; const AGroup: Boolean): string;
begin
  if AGroup then
    Result := 'Workspace / Group / '
  else
    Result := 'Workspace / ';
  Result := Result + TDAIWorkspace.OwnerPath(AOwner).ToUpperInvariant;
end;

function ReadWorkspaceValue(const AName: string; out ASnapshot: string; out ALegacy: Boolean): Boolean;
var
  LRegistry: TRegistry;
begin
  ASnapshot := '';
  ALegacy := False;
  LRegistry := TRegistry.Create(KEY_READ);
  try
    LRegistry.RootKey := HKEY_CURRENT_USER;
    if not LRegistry.OpenKeyReadOnly(WorkspaceKey) or not LRegistry.ValueExists(AName) then
    begin
      if SameText(WorkspaceKey, LegacyWorkspaceKey) then
        Exit(False);
      ALegacy := True;
      // TRegistry treats an HKCU path as relative to the currently open key.
      LRegistry.CloseKey;
      if not LRegistry.OpenKeyReadOnly(LegacyWorkspaceKey) or not LRegistry.ValueExists(AName) then
        Exit(False);
    end;
    // A damaged shared value still occupies its slot. Never substitute a legacy grant.
    Result := True;
    if (LRegistry.GetDataType(AName) <> rdString) or (LRegistry.GetDataSize(AName) > 131074) then
      Exit;
    ASnapshot := LRegistry.ReadString(AName);
    if LRegistry.GetDataSize(AName) <> (Length(ASnapshot) + 1) * SizeOf(Char) then
      ASnapshot := '';
  finally
    LRegistry.Free;
  end;
end;

function TrustWorkspaceValue(const AName, AScope, ASnapshot, AContent, ADetails: string; const ALegacy: Boolean): Boolean;
var
  LRegistry: TRegistry;
  LRoot, LSource, LCurrent: string;
  LLegacy: Boolean;
begin
  Result := False;
  LRoot := DAIPolicyRoot(TDAISettings.Instance.RegistryRoot);
  LSource := AScope;
  if ALegacy then
    LSource := AScope + ' / ' + LegacyWorkspaceKey;
  if not DAIPolicyTrusted(LRoot, LSource, AContent, ADetails) then
    Exit;
  if not ReadWorkspaceValue(AName, LCurrent, LLegacy) or (LLegacy <> ALegacy) or (LCurrent <> ASnapshot) then
    Exit;
  if not ALegacy then
    Exit(True);

  // The dialog may have been open while another IDE created a shared rule.
  LRegistry := TRegistry.Create(KEY_READ or KEY_WRITE);
  try
    LRegistry.RootKey := HKEY_CURRENT_USER;
    if not LRegistry.OpenKey(WorkspaceKey, True) or LRegistry.ValueExists(AName) then
      Exit;
    LRegistry.WriteString(AName, ASnapshot);
    DAISealPolicy(LRoot, AScope, AContent);
    Result := LRegistry.ReadString(AName) = ASnapshot;
  finally
    LRegistry.Free;
  end;
end;

function ParseWorkspaceRule(const AOwner, ASnapshot: string; out ARule: TDAIWorkspaceRule): Boolean;
var
  LValue: TJSONValue;
  LObject: TJSONObject;
begin
  Result := False;
  ARule := Default(TDAIWorkspaceRule);
  LValue := TJSONObject.ParseJSONValue(ASnapshot);
  try
    if not (LValue is TJSONObject) then
      Exit;
    LObject := TJSONObject(LValue);
    // Requiring all four distinct, correctly typed keys also excludes duplicates.
    if (LObject.Count <> 4) or not (LObject.GetValue('owner') is TJSONString) or not (LObject.GetValue('parents') is TJSONNumber) or
      not (LObject.GetValue('directories') is TJSONString) or not (LObject.GetValue('default') is TJSONBool) then
      Exit;
    if not SameText(LObject.GetValue('owner').Value, TDAIWorkspace.OwnerPath(AOwner)) then
      Exit;
    if not TryStrToInt(LObject.GetValue('parents').Value, ARule.ParentLevels) then
      Exit;
    ARule.Directories := LObject.GetValue('directories').Value;
    if ARule.Directories.Contains(#0) then
      Exit;
    ARule.IncludeDefault := LObject.GetValue<Boolean>('default');
    Result := (AOwner = '') or not ARule.IncludeDefault;
  finally
    LValue.Free;
  end;
end;

function WorkspaceContent(const AOwner, ASnapshot: string; const ARule: TDAIWorkspaceRule; out ADetails: string): string;
var
  LRoot: string;
begin
  // Bind the resolved directories too. A changed environment variable must not redirect an approved grant.
  Result := IntToStr(Length(ASnapshot)) + ':' + ASnapshot;
  ADetails := DAIText('Verzeichnisfreigaben', 'Directory grants', 'Dossiers autorisés', '許可するディレクトリ') + sLineBreak;
  if AOwner = '' then
    ADetails := ADetails + DAIText('Alle Delphi-Profile dieses Benutzers', 'All Delphi profiles of this user',
      'Tous les profils Delphi de cet utilisateur', 'このユーザーのすべての Delphi プロファイル')
  else
    ADetails := ADetails + TDAIWorkspace.OwnerPath(AOwner);
  for LRoot in ARule.Roots(AOwner) do
  begin
    DAIRequireWorkspacePath(LRoot, DAIFollowDirectoryLinks);
    if TFile.Exists(LRoot) then
      raise DirectoryError(LRoot);
    Result := Result + IntToStr(Length(LRoot)) + ':' + LRoot;
    ADetails := ADetails + sLineBreak + '  ' + LRoot;
  end;
end;

class function TDAIWorkspace.Load(const AOwner: string): TDAIWorkspaceRule;
var
  LName, LSnapshot, LDetails, LContent: string;
  LLegacy: Boolean;
  LRule: TDAIWorkspaceRule;
begin
  Result := Default(TDAIWorkspaceRule);
  LName := ValueName(AOwner);
  try
    if not ReadWorkspaceValue(LName, LSnapshot, LLegacy) then
    begin
      Result.IncludeDefault := AOwner = '';
      Exit;
    end;
    if not ParseWorkspaceRule(AOwner, LSnapshot, LRule) then
      Exit;
    LContent := WorkspaceContent(AOwner, LSnapshot, LRule, LDetails);
    if not TrustWorkspaceValue(LName, WorkspaceScope(AOwner, False), LSnapshot, LContent, LDetails, LLegacy) then
      Exit;
    if LContent = WorkspaceContent(AOwner, LSnapshot, LRule, LDetails) then
      Result := LRule;
  except
    on EArgumentException do
      Exit;
    on EDAIAccessDenied do
      Exit;
    on ERegistryException do
      Exit;
  end;
end;

class procedure TDAIWorkspace.Validate(const AOwner: string; const ARule: TDAIWorkspaceRule; const AFollowLinks: Boolean);
var
  LRoot: string;
begin
  for LRoot in ARule.Roots(AOwner) do
  begin
    DAIRequireWorkspacePath(LRoot, AFollowLinks);
    if TFile.Exists(LRoot) then
      raise DirectoryError(LRoot);
  end;
end;

class procedure TDAIWorkspace.Save(const AOwner: string; const ARule: TDAIWorkspaceRule);
var
  LRegistry: TRegistry;
  LObject: TJSONObject;
  LName, LSnapshot, LCurrent, LContent, LDetails: string;
  LLegacy: Boolean;
  LPrevious: TDAIWorkspaceRule;
begin
  Validate(AOwner, ARule, DAIFollowDirectoryLinks);
  LName := ValueName(AOwner);
  if ReadWorkspaceValue(LName, LSnapshot, LLegacy) then
  begin
    if not ParseWorkspaceRule(AOwner, LSnapshot, LPrevious) then
      raise EInvalidOperation.Create('Ungültige Verzeichnisfreigaben werden nicht überschrieben.');
    LContent := WorkspaceContent(AOwner, LSnapshot, LPrevious, LDetails);
    if not TrustWorkspaceValue(LName, WorkspaceScope(AOwner, False), LSnapshot, LContent, LDetails, LLegacy) then
      raise EInvalidOperation.Create('Zuerst die Verzeichnisfreigaben in den DAI-Optionen prüfen.');
  end;
  LRegistry := TRegistry.Create(KEY_READ or KEY_WRITE);
  try
    LRegistry.RootKey := HKEY_CURRENT_USER;
    if not LRegistry.OpenKey(WorkspaceKey, True) then
      RaiseLastOSError;
    LCurrent := '';
    if LRegistry.ValueExists(LName) then
      LCurrent := LRegistry.ReadString(LName);
    if LCurrent <> LSnapshot then
      raise EInvalidOperation.Create('Die Verzeichnisfreigaben wurden zwischenzeitlich geändert.');
    // Persist an explicit reset as well, so legacy grants cannot return after reopening.
    LObject := TJSONObject.Create;
    try
      LObject.AddPair('owner', OwnerPath(AOwner));
      LObject.AddPair('parents', TJSONNumber.Create(ARule.ParentLevels));
      LObject.AddPair('directories', ARule.Directories);
      LObject.AddPair('default', TJSONBool.Create((AOwner = '') and ARule.IncludeDefault));
      LSnapshot := LObject.ToJSON;
      LContent := WorkspaceContent(AOwner, LSnapshot, ARule, LDetails);
      LRegistry.WriteString(LName, LSnapshot);
      DAISealPolicy(DAIPolicyRoot(TDAISettings.Instance.RegistryRoot), WorkspaceScope(AOwner, False), LContent);
    finally
      LObject.Free;
    end;
  finally
    LRegistry.Free;
  end;
end;

class function TDAIWorkspace.Roots(const AOwner: string): TArray<string>;
var
  LRule: TDAIWorkspaceRule;
begin
  try
    LRule := Load(AOwner);
    Result := LRule.Roots(AOwner);
  except
    // A damaged setting or a disappeared environment variable never grants
    // access. Existing IDE projects still have their ordinary project directory.
    Result := [];
    if (AOwner <> '') and IsAbsolute(AOwner) then
      try
        Result := [NormalDirectory(TPath.GetDirectoryName(OwnerPath(AOwner)))];
      except
        Result := [];
      end;
  end;
end;

function CheckedGroup(const AGroup: string): string;
begin
  if not TDAIWorkspace.IsAbsolute(AGroup) or not DAIIsGroupFile(AGroup) then
    raise DirectoryError(AGroup);
  Result := NormalDirectory(AGroup);
  if not SameText(AGroup, Result) then
    raise DirectoryError(AGroup);
end;

class function TDAIWorkspace.FirstGroup(const AProject: string): string;
var
  LName, LProject, LGroup, LDetails: string;
  LLegacy: Boolean;
begin
  Result := '';
  if not IsAbsolute(AProject) or DAIIsGroupFile(AProject) then
    Exit;
  try
    LProject := OwnerPath(AProject);
    LName := 'Group_' + ValueName(LProject);
    if not ReadWorkspaceValue(LName, LGroup, LLegacy) then
      Exit;
    LGroup := CheckedGroup(LGroup);
    LDetails := DAIText('Projekt', 'Project', 'Projet', 'プロジェクト') + ' = ' + LProject + sLineBreak +
      DAIText('Berechtigungen der Projektgruppe übernehmen', 'Inherit project group permissions', 'Hériter des autorisations du groupe', 'プロジェクトグループの権限を継承') +
      sLineBreak + LGroup;
    if TrustWorkspaceValue(LName, WorkspaceScope(LProject, True), LGroup, LGroup, LDetails, LLegacy) then
      Result := LGroup;
  except
    on EArgumentException do
      Exit;
    on ERegistryException do
      Exit;
  end;
end;

class procedure TDAIWorkspace.RememberGroup(const AProject, AGroup: string; const AReplace: Boolean);
var
  LRegistry: TRegistry;
  LName, LCurrent, LSnapshot, LGroup: string;
  LLegacy: Boolean;
begin
  if not IsAbsolute(AProject) or DAIIsGroupFile(AProject) then
    raise DirectoryError(AProject);
  LGroup := CheckedGroup(OwnerPath(AGroup));
  LName := 'Group_' + ValueName(AProject);
  if ReadWorkspaceValue(LName, LSnapshot, LLegacy) then
  begin
    // A rejected or malformed link still occupies the first membership slot.
    if not AReplace then
      Exit;
    LCurrent := FirstGroup(AProject);
    if (LCurrent = '') or (LCurrent <> LSnapshot) then
      raise EInvalidOperation.Create('Zuerst die vorhandene Projektgruppenzuordnung in den DAI-Optionen prüfen.');
  end;
  LRegistry := TRegistry.Create(KEY_READ or KEY_WRITE);
  try
    LRegistry.RootKey := HKEY_CURRENT_USER;
    if not LRegistry.OpenKey(WorkspaceKey, True) then
      RaiseLastOSError;
    LCurrent := '';
    if LRegistry.ValueExists(LName) then
      LCurrent := LRegistry.ReadString(LName);
    if LCurrent <> LSnapshot then
      raise EInvalidOperation.Create('Die Zuordnung zur Projektgruppe wurde zwischenzeitlich geändert.');
    LRegistry.WriteString(LName, LGroup);
    DAISealPolicy(DAIPolicyRoot(TDAISettings.Instance.RegistryRoot), WorkspaceScope(AProject, True), LGroup);
  finally
    LRegistry.Free;
  end;
end;

class function TDAIWorkspace.HasOverride(const AProject: string): Boolean;
var
  LRule: TDAIWorkspaceRule;
begin
  LRule := Load(AProject);
  Result := (LRule.ParentLevels > 0) or (Trim(LRule.Directories) <> '');
end;

class function TDAIWorkspace.Contains(const AOwner, AFileName: string): Boolean;
begin
  Result := InRoots(Roots(AOwner), AFileName);
end;

class function TDAIWorkspace.InRoots(const ARoots: TArray<string>; const AFileName: string): Boolean;
var
  LPath, LRoot: string;
begin
  Result := False;
  if not IsAbsolute(AFileName) then
    Exit;
  LPath := TPath.GetFullPath(AFileName);
  for LRoot in ARoots do
    if LPath.StartsWith(IncludeTrailingPathDelimiter(LRoot), True) then
      Exit(True);
end;

end.
