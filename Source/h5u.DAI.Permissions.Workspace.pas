unit h5u.DAI.Permissions.Workspace;

interface

type
  // Empty owner = IDE profile. All other owners are absolute project/group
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

// Keep path grants local to the Windows user and Delphi profile. Until project
// files are authenticated, a checkout must not be able to supply additional roots.
function WorkspaceKey: string;
begin
  Result := TDAISettings.Instance.RegistryRoot + '\PermissionsV2\Workspace';
end;

function ValueName(const AOwner: string): string;
begin
  if AOwner = '' then
    Exit('Global');
  Result := 'Scope_' + THashSHA2.GetHashString(TDAIWorkspace.OwnerPath(AOwner).ToUpperInvariant);
end;

class function TDAIWorkspace.Load(const AOwner: string): TDAIWorkspaceRule;
var
  LRegistry: TRegistry;
  LName: string;
  LValue: TJSONValue;
  LRule: TDAIWorkspaceRule;
begin
  Result := Default(TDAIWorkspaceRule);
  LName := ValueName(AOwner);
  LRegistry := TRegistry.Create(KEY_READ);
  try
    LRegistry.RootKey := HKEY_CURRENT_USER;
    if not LRegistry.OpenKeyReadOnly(WorkspaceKey) or not LRegistry.ValueExists(LName) then
    begin
      Result.IncludeDefault := AOwner = '';
      Exit;
    end;
    LValue := TJSONObject.ParseJSONValue(LRegistry.ReadString(LName));
    try
      if not (LValue is TJSONObject) then
        Exit;
      if not SameText(LValue.GetValue<string>('owner', '#invalid'), OwnerPath(AOwner)) then
        Exit;
      LRule := Default(TDAIWorkspaceRule);
      LRule.ParentLevels := LValue.GetValue<Integer>('parents', -1);
      if (LRule.ParentLevels < 0) or (LRule.ParentLevels > 2) or ((AOwner = '') and (LRule.ParentLevels <> 0)) then
        Exit;
      LRule.Directories := LValue.GetValue<string>('directories', '');
      LRule.IncludeDefault := (AOwner = '') and LValue.GetValue<Boolean>('default', False);
      Result := LRule;
    finally
      LValue.Free;
    end;
  finally
    LRegistry.Free;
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
  LName: string;
begin
  Validate(AOwner, ARule, DAIFollowDirectoryLinks);
  LName := ValueName(AOwner);
  LRegistry := TRegistry.Create(KEY_READ or KEY_WRITE);
  try
    LRegistry.RootKey := HKEY_CURRENT_USER;
    if not LRegistry.OpenKey(WorkspaceKey, True) then
      RaiseLastOSError;
    if (ARule.ParentLevels = 0) and (Trim(ARule.Directories) = '') and ((AOwner <> '') or ARule.IncludeDefault) then
    begin
      if LRegistry.ValueExists(LName) and not LRegistry.DeleteValue(LName) then
        RaiseLastOSError;
      Exit;
    end;
    LObject := TJSONObject.Create;
    try
      LObject.AddPair('owner', OwnerPath(AOwner));
      LObject.AddPair('parents', TJSONNumber.Create(ARule.ParentLevels));
      LObject.AddPair('directories', ARule.Directories);
      LObject.AddPair('default', TJSONBool.Create((AOwner = '') and ARule.IncludeDefault));
      LRegistry.WriteString(LName, LObject.ToJSON);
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

class function TDAIWorkspace.FirstGroup(const AProject: string): string;
var
  LRegistry: TRegistry;
  LName: string;
begin
  Result := '';
  if not IsAbsolute(AProject) or DAIIsGroupFile(AProject) then
    Exit;
  LRegistry := TRegistry.Create(KEY_READ);
  try
    LRegistry.RootKey := HKEY_CURRENT_USER;
    LName := 'Group_' + ValueName(AProject);
    if LRegistry.OpenKeyReadOnly(WorkspaceKey) and LRegistry.ValueExists(LName) then
      Result := LRegistry.ReadString(LName);
  finally
    LRegistry.Free;
  end;
end;

class procedure TDAIWorkspace.RememberGroup(const AProject, AGroup: string; const AReplace: Boolean);
var
  LRegistry: TRegistry;
  LName: string;
begin
  if not IsAbsolute(AProject) or DAIIsGroupFile(AProject) or not IsAbsolute(AGroup) or not DAIIsGroupFile(AGroup) then
    raise DirectoryError(AProject);
  LName := 'Group_' + ValueName(AProject);
  LRegistry := TRegistry.Create(KEY_READ or KEY_WRITE);
  try
    LRegistry.RootKey := HKEY_CURRENT_USER;
    if not LRegistry.OpenKey(WorkspaceKey, True) then
      RaiseLastOSError;
    // Only an explicit user decision can replace the first recorded membership.
    if AReplace or not LRegistry.ValueExists(LName) then
      LRegistry.WriteString(LName, OwnerPath(AGroup));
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
