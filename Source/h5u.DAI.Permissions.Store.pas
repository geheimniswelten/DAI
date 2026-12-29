unit h5u.DAI.Permissions.Store;

interface

uses
  h5u.DAI.Types;

type
  TDAIPermissionStore = class sealed
  public
    class function GetLevel(const ACategory: TDAIPermissionCategory; const AProjectFileName: string): TDAIPermissionLevel; static;
    class procedure SetLevel(const ACategory: TDAIPermissionCategory; const AProjectFileName: string; const ALevel: TDAIPermissionLevel); static;
    class function TryGetProjectLevel(const ACategory: TDAIPermissionCategory; const AProjectFileName: string; out ALevel: TDAIPermissionLevel): Boolean; static;
    class procedure RemoveProjectLevel(const ACategory: TDAIPermissionCategory; const AProjectFileName: string); static;
    class function OwnPolicy(const AProject: string; out AGroupReference: string): Boolean; static;
    class function IgnoresGroup(const AProject, AGroup: string): Boolean; static;
    class procedure SetGroupDecision(const AProject, AGroup: string; const ADecision: TDAIGroupDecision; const APrevious: string = ''); static;
    class function ProjectSettingsFileName(const AProjectFileName: string): string; static;
  end;

implementation

uses
  System.Classes,
  System.JSON,
  System.IOUtils,
  System.SysUtils,
  System.Win.Registry,
  Winapi.Windows,
  h5u.DAI.Permissions.FileGuard,
  h5u.DAI.Settings;

function ReadJsonObject(const AFileName: string): TJSONObject;
var
  LJson: TJSONValue;
begin
  Result := nil;
  if not TFile.Exists(AFileName) then
    Exit;

  try
    DAIRequireSafePath(AFileName);
    LJson := TJSONObject.ParseJSONValue(TFile.ReadAllText(AFileName, TEncoding.UTF8));
    if LJson is TJSONObject then
      Result := TJSONObject(LJson)
    else
      LJson.Free;
  except
    Result := nil;
  end;
end;

function PolicyVersion(const ARoot: TJSONObject): Integer;
var
  LValue: TJSONValue;
begin
  Result := -1;
  LValue := ARoot.GetValue('version');
  if LValue is TJSONNumber then
    if not TryStrToInt(LValue.Value, Result) then
      Result := -1;
end;

function ReadProjectLevel(const ACategory: TDAIPermissionCategory; const AProjectFileName: string; out AFound: Boolean): TDAIPermissionLevel;
var
  LFileName: string;
  LJsonValue: TJSONValue;
  LPermissions: TJSONObject;
  LRoot: TJSONObject;
  LValue: string;
begin
  Result := plAsk;
  AFound := False;
  LFileName := TDAIPermissionStore.ProjectSettingsFileName(AProjectFileName);
  if (LFileName = '') or not TFile.Exists(LFileName) then
    Exit;
  // An unreadable project policy must not inherit a global "always" permission.
  AFound := True;
  LRoot := ReadJsonObject(LFileName);
  try
    if not Assigned(LRoot) then
      Exit;
    if PolicyVersion(LRoot) = 1 then
    begin
      AFound := False;
      Exit;
    end;
    if PolicyVersion(LRoot) <> 2 then
      Exit;
    LJsonValue := LRoot.GetValue('permissions');
    if not (LJsonValue is TJSONObject) then
      Exit;
    LPermissions := TJSONObject(LJsonValue);
    LJsonValue := LPermissions.GetValue(DAIPermissionCategoryKey(ACategory));
    AFound := Assigned(LJsonValue);
    if not (LJsonValue is TJSONString) then
      Exit;
    LValue := TJSONString(LJsonValue).Value;
    Result := DAIPermissionLevelFromKey(LValue);
    if not (Result in [plNever, plAsk, plAlways]) then
      Result := plAsk;
  finally
    LRoot.Free;
  end;
end;

function ReadGlobalLevel(const ACategory: TDAIPermissionCategory): TDAIPermissionLevel;
var
  LKey: string;
  LRegistry: TRegistry;
begin
  Result := plAsk;
  LKey := TDAISettings.Instance.RegistryRoot + '\PermissionsV2';
  LRegistry := TRegistry.Create(KEY_READ);
  try
    LRegistry.RootKey := HKEY_CURRENT_USER;
    if not LRegistry.OpenKeyReadOnly(LKey) then
      Exit;
    if LRegistry.ValueExists(DAIPermissionCategoryKey(ACategory)) then
      Result := DAIPermissionLevelFromKey(LRegistry.ReadString(DAIPermissionCategoryKey(ACategory)));
    if not (Result in [plNever, plAsk, plAlways]) then
      Result := plAsk;
  finally
    LRegistry.Free;
  end;
end;

procedure WriteGlobalLevel(const ACategory: TDAIPermissionCategory; const ALevel: TDAIPermissionLevel);
var
  LKey: string;
  LRegistry: TRegistry;
begin
  LKey := TDAISettings.Instance.RegistryRoot + '\PermissionsV2';
  LRegistry := TRegistry.Create(KEY_READ or KEY_WRITE);
  try
    LRegistry.RootKey := HKEY_CURRENT_USER;
    if not LRegistry.OpenKey(LKey, True) then
      RaiseLastOSError;
    LRegistry.WriteString(DAIPermissionCategoryKey(ACategory), DAIPermissionLevelKey(ALevel));
  finally
    LRegistry.Free;
  end;
end;

procedure SaveProjectPolicy(const AFileName: string; const ARoot: TJSONObject);
begin
  // Only the permission UI may update the sidecar. A redirected path must
  // never turn that decision into a write to an unrelated file.
  DAIRequireSafePath(AFileName);
  TFile.WriteAllText(AFileName, ARoot.Format(2), TEncoding.UTF8);
end;

procedure WriteProjectLevel(const ACategory: TDAIPermissionCategory; const AProjectFileName: string; const ALevel: TDAIPermissionLevel);
var
  LFileName: string;
  LJsonValue: TJSONValue;
  LPermissions: TJSONObject;
  LRoot: TJSONObject;
begin
  LFileName := TDAIPermissionStore.ProjectSettingsFileName(AProjectFileName);
  if LFileName = '' then
    Exit;

  DAIRequireSafePath(LFileName);
  LRoot := ReadJsonObject(LFileName);
  if not Assigned(LRoot) then
  begin
    if TFile.Exists(LFileName) then
      raise EInvalidOperation.Create('Die vorhandene Projekt-Berechtigungsdatei ist ungültig und wird nicht überschrieben.');
    LRoot := TJSONObject.Create;
    LRoot.AddPair('version', TJSONNumber.Create(2));
  end;
  try
    if not (PolicyVersion(LRoot) in [1, 2]) then
      raise EInvalidOperation.Create('Die Version der Projekt-Berechtigungsdatei wird nicht unterstützt.');
    if PolicyVersion(LRoot) = 1 then
      LRoot.RemovePair('permissions').Free;
    LRoot.RemovePair('version').Free;
    LRoot.AddPair('version', TJSONNumber.Create(2));

    LJsonValue := LRoot.GetValue('permissions');
    if Assigned(LJsonValue) and not (LJsonValue is TJSONObject) then
      raise EInvalidOperation.Create('Die vorhandenen Projekt-Berechtigungen sind ungültig und werden nicht überschrieben.');
    if LJsonValue is TJSONObject then
      LPermissions := TJSONObject(LJsonValue)
    else
    begin
      LRoot.RemovePair('permissions').Free;
      LPermissions := TJSONObject.Create;
      LRoot.AddPair('permissions', LPermissions);
    end;

    LRoot.RemovePair('permission_group').Free;
    LPermissions.RemovePair(DAIPermissionCategoryKey(ACategory)).Free;
    LPermissions.AddPair(DAIPermissionCategoryKey(ACategory), DAIPermissionLevelKey(ALevel));

    ForceDirectories(TPath.GetDirectoryName(LFileName));
    SaveProjectPolicy(LFileName, LRoot);
  finally
    LRoot.Free;
  end;
end;

class function TDAIPermissionStore.GetLevel(const ACategory: TDAIPermissionCategory; const AProjectFileName: string): TDAIPermissionLevel;
var
  LFound: Boolean;
begin
  if ACategory = pcReferenceRead then
    Exit(plAlways);
  if not DAIPermissionCategoryIsGlobal(ACategory) and (Trim(AProjectFileName) <> '') then
  begin
    Result := ReadProjectLevel(ACategory, AProjectFileName, LFound);
    if LFound then
      Exit;
  end;
  Result := ReadGlobalLevel(ACategory);
end;

class function TDAIPermissionStore.ProjectSettingsFileName(const AProjectFileName: string): string;
begin
  if Trim(AProjectFileName) = '' then
    Exit('');
  // Foo.dproj and Foo.groupproj can live side by side.
  Result := TPath.GetFullPath(AProjectFileName);
  if DAIIsGroupFile(Result) then
    Result := Result + '.dai.permissions.json'
  else
    Result := ChangeFileExt(Result, '.dai.permissions.json');
end;

class function TDAIPermissionStore.OwnPolicy(const AProject: string; out AGroupReference: string): Boolean;
var
  LFile: string;
  LObject: TJSONObject;
  LReference, LPermissions: TJSONValue;
begin
  AGroupReference := '';
  LFile := ProjectSettingsFileName(AProject);
  Result := (LFile <> '') and TFile.Exists(LFile);
  if not Result then
    Exit;
  // A malformed or unreadable local policy never falls through to a group.
  LObject := ReadJsonObject(LFile);
  try
    if not Assigned(LObject) then
      Exit;
    LReference := LObject.GetValue('permission_group');
    LPermissions := LObject.GetValue('permissions');
    if (PolicyVersion(LObject) <> 2) or not (LReference is TJSONString) or not (LPermissions is TJSONObject) then
      Exit;
    if (TJSONObject(LPermissions).Count <> 0) or (Trim(LReference.Value) = '') then
      Exit;
    AGroupReference := LReference.Value;
    Result := False;
  finally
    LObject.Free;
  end;
end;

function IncludesGroup(const AList: TJSONArray; const AGroup: string): Boolean;
var
  LValue: TJSONValue;
begin
  for LValue in AList do
    if (LValue is TJSONString) and SameText(LValue.Value, AGroup) then
      Exit(True);
  Result := False;
end;

class function TDAIPermissionStore.IgnoresGroup(const AProject, AGroup: string): Boolean;
var
  LObject: TJSONObject;
  LList: TJSONValue;
begin
  Result := False;
  LObject := ReadJsonObject(ProjectSettingsFileName(AProject));
  try
    if not Assigned(LObject) then
      Exit;
    LList := LObject.GetValue('ignored_group_checks');
    if LList is TJSONArray then
      Result := IncludesGroup(TJSONArray(LList), AGroup);
  finally
    LObject.Free;
  end;
end;

class procedure TDAIPermissionStore.SetGroupDecision(const AProject, AGroup: string; const ADecision: TDAIGroupDecision; const APrevious: string);
var
  LFile: string;
  LObject: TJSONObject;
  LValue: TJSONValue;
  LList: TJSONArray;
begin
  if ADecision = gdKeep then
    Exit;
  if (AProject = '') or (AGroup = '') or SameText(AProject, AGroup) then
    raise EArgumentException.Create('Projekt und Projektgruppe müssen eindeutig angegeben sein.');
  LFile := ProjectSettingsFileName(AProject);
  DAIRequireSafePath(LFile);
  LObject := ReadJsonObject(LFile);
  if not Assigned(LObject) then
  begin
    if TFile.Exists(LFile) then
      raise EInvalidOperation.Create('Ungültige Projektberechtigungen werden nicht überschrieben.');
    LObject := TJSONObject.Create;
    LObject.AddPair('version', TJSONNumber.Create(2));
    LObject.AddPair('permissions', TJSONObject.Create);
    if (ADecision = gdIgnore) and (APrevious <> '') then
      LObject.AddPair('permission_group', APrevious);
  end;
  try
    if (PolicyVersion(LObject) <> 2) or not (LObject.GetValue('permissions') is TJSONObject) then
      raise EInvalidOperation.Create('Ungültige Projektberechtigungen werden nicht überschrieben.');
    if ADecision = gdFollow then
    begin
      LObject.RemovePair('permission_group').Free;
      LObject.AddPair('permission_group', AGroup);
      LObject.RemovePair('permissions').Free;
      LObject.AddPair('permissions', TJSONObject.Create);
    end
    else
    begin
      LValue := LObject.GetValue('ignored_group_checks');
      if Assigned(LValue) and not (LValue is TJSONArray) then
        raise EInvalidOperation.Create('Die vorhandene Liste der Projektgruppen ist ungültig.');
      if LValue is TJSONArray then
        LList := TJSONArray(LValue)
      else
      begin
        LList := TJSONArray.Create;
        LObject.AddPair('ignored_group_checks', LList);
      end;
      if IncludesGroup(LList, AGroup) then
        Exit;
      LList.Add(AGroup);
    end;
    SaveProjectPolicy(LFile, LObject);
  finally
    LObject.Free;
  end;
end;

class function TDAIPermissionStore.TryGetProjectLevel(const ACategory: TDAIPermissionCategory; const AProjectFileName: string; out ALevel: TDAIPermissionLevel): Boolean;
begin
  ALevel := plAsk;
  if DAIPermissionCategoryIsGlobal(ACategory) then
    Exit(False);
  ALevel := ReadProjectLevel(ACategory, AProjectFileName, Result);
end;

class procedure TDAIPermissionStore.RemoveProjectLevel(const ACategory: TDAIPermissionCategory; const AProjectFileName: string);
var
  LFileName: string;
  LJsonValue: TJSONValue;
  LPermissions: TJSONObject;
  LRoot: TJSONObject;
begin
  if DAIPermissionCategoryIsGlobal(ACategory) then
    Exit;
  if Trim(AProjectFileName) = '' then
    raise EInvalidOperation.Create('Ohne aktives Projekt kann keine Projekt-Berechtigung zurückgesetzt werden.');
  LFileName := ProjectSettingsFileName(AProjectFileName);
  if not TFile.Exists(LFileName) then
    Exit;

  DAIRequireSafePath(LFileName);
  LRoot := ReadJsonObject(LFileName);
  try
    if not Assigned(LRoot) then
      raise EInvalidOperation.Create('Die vorhandene Projekt-Berechtigungsdatei ist ungültig und wird nicht überschrieben.');
    if PolicyVersion(LRoot) = 1 then
      Exit;
    if PolicyVersion(LRoot) <> 2 then
      raise EInvalidOperation.Create('Die Version der Projekt-Berechtigungsdatei wird nicht unterstützt.');
    LJsonValue := LRoot.GetValue('permissions');
    if not (LJsonValue is TJSONObject) then
      raise EInvalidOperation.Create('Die vorhandenen Projekt-Berechtigungen sind ungültig und werden nicht überschrieben.');
    LPermissions := TJSONObject(LJsonValue);
    if not Assigned(LPermissions.GetValue(DAIPermissionCategoryKey(ACategory))) then
      Exit;

    LPermissions.RemovePair(DAIPermissionCategoryKey(ACategory)).Free;
    SaveProjectPolicy(LFileName, LRoot);
  finally
    LRoot.Free;
  end;
end;

class procedure TDAIPermissionStore.SetLevel(const ACategory: TDAIPermissionCategory; const AProjectFileName: string; const ALevel: TDAIPermissionLevel);
var
  LPersistedLevel: TDAIPermissionLevel;
begin
  if ACategory = pcReferenceRead then
    Exit;
  LPersistedLevel := ALevel;
  if not (LPersistedLevel in [plNever, plAsk, plAlways]) then
    LPersistedLevel := plAsk;

  if DAIPermissionCategoryIsGlobal(ACategory) or (Trim(AProjectFileName) = '') then
    WriteGlobalLevel(ACategory, LPersistedLevel)
  else
    WriteProjectLevel(ACategory, AProjectFileName, LPersistedLevel);
end;

end.
