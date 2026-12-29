unit h5u.DAI.Permissions.Store;

interface

uses
  h5u.DAI.Types;

type
  TDAIConfirmPolicy = function(const AScope, ADetails: string): Boolean;

function DAIPolicyRoot(const AProfile: string): string;
function DAIPolicyTrusted(const AProfile, AScope, AContent, ADetails: string; const ACanAsk: Boolean = True): Boolean;
procedure DAISealPolicy(const AProfile, AScope, AContent: string);
procedure DAIRetryPolicyReview;

var
  DAIConfirmPolicy: TDAIConfirmPolicy;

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
  System.Hash,
  System.StrUtils,
  System.Generics.Collections,
  System.IOUtils,
  System.SysUtils,
  System.Win.Registry,
  Winapi.Windows,
  h5u.DAI.Permissions.FileGuard,
  h5u.DAI.Settings;

{$I DAI.Permissions.Trust.inc}

function DAIPolicyRoot(const AProfile: string): string;
begin
  // Keep the entire trust store outside BDS (including alternate IDE registry profiles).
  if AProfile.StartsWith('Software\DAI\PermissionOptionsTests\') or AProfile.StartsWith('Software\DAI\ProjectGroupTests\') then
    Exit(AProfile);
  Result := 'Software\DelphiAI\DAI';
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

function UniqueKeys(const AObject: TJSONObject): Boolean;
var
  LNames: TStringList;
  LPair: TJSONPair;
begin
  LNames := TStringList.Create;
  try
    LNames.Sorted := True;
    for LPair in AObject do
    begin
      if LNames.IndexOf(LPair.JsonString.Value) >= 0 then
        Exit(False);
      LNames.Add(LPair.JsonString.Value);
    end;
    Result := True;
  finally
    LNames.Free;
  end;
end;

function DescribePolicy(const ARoot: TJSONObject; out ADetails: string): Boolean;
var
  LPermissions: TJSONObject;
  LCategory: TDAIPermissionCategory;
  LValue, LItem: TJSONValue;
  LLevel: TDAIPermissionLevel;
begin
  Result := False;
  ADetails := '';
  if not UniqueKeys(ARoot) or (PolicyVersion(ARoot) <> 2) or not (ARoot.GetValue('permissions') is TJSONObject) then
    Exit;
  LPermissions := TJSONObject(ARoot.GetValue('permissions'));
  if not UniqueKeys(LPermissions) then
    Exit;
  for LCategory in [pcProjectRead, pcProjectWrite, pcCompile, pcExecute] do
  begin
    LValue := LPermissions.GetValue(DAIPermissionCategoryKey(LCategory));
    ADetails := ADetails + DAIPermissionCategoryName(LCategory) + ' = ';
    if not Assigned(LValue) then
      ADetails := ADetails + 'global'
    else
    begin
      if not (LValue is TJSONString) or not MatchText(LValue.Value, ['ask', 'never', 'always']) then
        Exit;
      LLevel := DAIPermissionLevelFromKey(LValue.Value);
      ADetails := ADetails + DAIPermissionLevelName(LLevel);
      if LLevel = plAlways then
        ADetails := ADetails + ' (!)';
    end;
    ADetails := ADetails + sLineBreak;
  end;
  LValue := ARoot.GetValue('permission_group');
  if Assigned(LValue) then
  begin
    if not (LValue is TJSONString) then
      Exit;
    ADetails := ADetails + 'permission_group = ' + LValue.ToJSON + sLineBreak;
  end;
  LValue := ARoot.GetValue('ignored_group_checks');
  if Assigned(LValue) then
  begin
    if not (LValue is TJSONArray) then
      Exit;
    for LItem in TJSONArray(LValue) do
      if not (LItem is TJSONString) then
        Exit;
    ADetails := ADetails + 'ignored_group_checks = ' + LValue.ToJSON;
  end;
  Result := True;
end;

function ProjectScope(const AFileName: string): string;
begin
  Result := 'Projekt / Gruppe ' + TPath.GetFullPath(AFileName);
end;

function ReadJsonObject(const AFileName: string): TJSONObject;
var
  LJson: TJSONValue;
  LDetails, LText: string;
begin
  Result := nil;
  if (AFileName = '') or not TFile.Exists(AFileName) then
    Exit;
  LJson := nil;
  try
    try
      DAIRequireSafePath(AFileName);
      LText := TFile.ReadAllText(AFileName, TEncoding.UTF8);
      LJson := TJSONObject.ParseJSONValue(LText);
      if not (LJson is TJSONObject) then
        Exit;
      if not UniqueKeys(TJSONObject(LJson)) then
        Exit;
      // V1 is never applied. Its permissions are discarded on explicit migration.
      if PolicyVersion(TJSONObject(LJson)) <> 1 then
      begin
        if not DescribePolicy(TJSONObject(LJson), LDetails) then
          Exit;
        if not DAIPolicyTrusted(DAIPolicyRoot(TDAISettings.Instance.RegistryRoot), ProjectScope(AFileName), LJson.ToJSON, LDetails) then
          Exit;
        DAIRequireSafePath(AFileName);
        if TFile.ReadAllText(AFileName, TEncoding.UTF8) <> LText then
          Exit;
      end;
      Result := TJSONObject(LJson);
      LJson := nil;
    finally
      LJson.Free;
    end;
  except
    Result := nil;
  end;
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
    // A legacy sidecar also masks global grants until explicit migration.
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

function GlobalScope: string;
begin
  Result := 'HKCU\' + DAIPolicyRoot(TDAISettings.Instance.RegistryRoot) + '\PermissionsV2';
end;

function GlobalSnapshot(const ARegistry: TRegistry; const ACategory: TDAIPermissionCategory; const AReplacement: string; out ALevel: TDAIPermissionLevel; out ADetails: string): string;
var
  LCategory: TDAIPermissionCategory;
  LKey, LValue: string;
  LLevel: TDAIPermissionLevel;
begin
  ALevel := plAsk;
  ADetails := '';
  Result := '';
  for LCategory := pcIDEOptions to pcExecute do
  begin
    LKey := DAIPermissionCategoryKey(LCategory);
    if (ACategory = LCategory) and (AReplacement <> '') then
      LValue := AReplacement
    else if ARegistry.ValueExists(LKey) then
      LValue := ARegistry.ReadString(LKey)
    else
      Continue;
    if not MatchText(LValue, ['never', 'ask', 'always']) then
      raise EInvalidOperation.Create('Ungültige globale DAI-Berechtigung für ' + LKey);
    LLevel := DAIPermissionLevelFromKey(LValue);
    if ACategory = LCategory then
      ALevel := LLevel;
    Result := Result + LKey + '=' + LValue + sLineBreak;
    ADetails := ADetails + DAIPermissionCategoryName(LCategory) + ' = ' + DAIPermissionLevelName(LLevel);
    if LLevel = plAlways then
      ADetails := ADetails + ' (!)';
    ADetails := ADetails + sLineBreak;
  end;
end;

procedure ImportLegacyGlobals;
var
  LRegistry: TRegistry;
  LProfile, LRoot, LSource, LSnapshot, LDetails, LNew: string;
  LLevel: TDAIPermissionLevel;
  LCategory: TDAIPermissionCategory;
  LValues: array[TDAIPermissionCategory] of string;
begin
  LProfile := TDAISettings.Instance.RegistryRoot;
  LRoot := DAIPolicyRoot(LProfile);
  if SameText(LProfile, LRoot) or (GetCurrentThreadID <> MainThreadID) then
    Exit;
  LSource := LProfile + '\PermissionsV2';
  LRegistry := TRegistry.Create(KEY_READ or KEY_WRITE);
  try
    LRegistry.RootKey := HKEY_CURRENT_USER;
    if not LRegistry.OpenKeyReadOnly(LSource) then
      Exit;
    LSnapshot := GlobalSnapshot(LRegistry, pcIDEOptions, '', LLevel, LDetails);
    if LSnapshot = '' then
      Exit;
    if not DAIPolicyTrusted(LRoot, 'HKCU\' + LSource + ' → ' + GlobalScope, LSnapshot, LDetails) then
      Exit;
    for LCategory := pcIDEOptions to pcExecute do
      if LRegistry.ValueExists(DAIPermissionCategoryKey(LCategory)) then
        LValues[LCategory] := LRegistry.ReadString(DAIPermissionCategoryKey(LCategory));
    if GlobalSnapshot(LRegistry, pcIDEOptions, '', LLevel, LDetails) <> LSnapshot then
      Exit;
    LRegistry.CloseKey;
    LRegistry.Access := KEY_READ or KEY_WRITE;
    if not LRegistry.OpenKey(LRoot + '\PermissionsV2', True) then
      RaiseLastOSError;
    if GlobalSnapshot(LRegistry, pcIDEOptions, '', LLevel, LDetails) <> '' then
      Exit;
    for LCategory := pcIDEOptions to pcExecute do
      if LValues[LCategory] <> '' then
        LRegistry.WriteString(DAIPermissionCategoryKey(LCategory), LValues[LCategory]);
    LNew := GlobalSnapshot(LRegistry, pcIDEOptions, '', LLevel, LDetails);
    if LNew = LSnapshot then
      DAISealPolicy(LRoot, GlobalScope, LSnapshot);
  finally
    LRegistry.Free;
  end;
end;

function ReadGlobalLevel(const ACategory: TDAIPermissionCategory): TDAIPermissionLevel;
var
  LRegistry: TRegistry;
  LContent, LDetails, LRechecked: string;
  LLevel: TDAIPermissionLevel;
begin
  Result := plAsk;
  LRegistry := TRegistry.Create(KEY_READ);
  try
    try
      LRegistry.RootKey := HKEY_CURRENT_USER;
      LContent := '';
      if LRegistry.OpenKeyReadOnly(DAIPolicyRoot(TDAISettings.Instance.RegistryRoot) + '\PermissionsV2') then
        LContent := GlobalSnapshot(LRegistry, ACategory, '', LLevel, LDetails);
      if LContent = '' then
      begin
        LRegistry.CloseKey;
        ImportLegacyGlobals;
        if not LRegistry.OpenKeyReadOnly(DAIPolicyRoot(TDAISettings.Instance.RegistryRoot) + '\PermissionsV2') then
          Exit;
        LContent := GlobalSnapshot(LRegistry, ACategory, '', LLevel, LDetails);
      end;
      if LContent = '' then
        Exit;
      if not DAIPolicyTrusted(DAIPolicyRoot(TDAISettings.Instance.RegistryRoot), GlobalScope, LContent, LDetails) then
        Exit;
      LRechecked := GlobalSnapshot(LRegistry, ACategory, '', LLevel, LDetails);
      if LRechecked = LContent then
        Result := LLevel;
    except
      Result := plAsk;
    end;
  finally
    LRegistry.Free;
  end;
end;

procedure WriteGlobalLevel(const ACategory: TDAIPermissionCategory; const ALevel: TDAIPermissionLevel);
var
  LRegistry: TRegistry;
  LContent, LDetails, LNew, LValue: string;
  LLevel: TDAIPermissionLevel;
begin
  LRegistry := TRegistry.Create(KEY_READ or KEY_WRITE);
  try
    LRegistry.RootKey := HKEY_CURRENT_USER;
    if not LRegistry.OpenKey(DAIPolicyRoot(TDAISettings.Instance.RegistryRoot) + '\PermissionsV2', True) then
      RaiseLastOSError;
    LContent := GlobalSnapshot(LRegistry, ACategory, '', LLevel, LDetails);
    if LContent <> '' then
      if not DAIPolicyTrusted(DAIPolicyRoot(TDAISettings.Instance.RegistryRoot), GlobalScope, LContent, LDetails) then
        raise EInvalidOperation.Create('Zuerst die globalen Berechtigungen in den DAI-Optionen prüfen.');
    LValue := DAIPermissionLevelKey(ALevel);
    LNew := GlobalSnapshot(LRegistry, ACategory, LValue, LLevel, LDetails);
    if LContent <> GlobalSnapshot(LRegistry, ACategory, '', LLevel, LDetails) then
      raise EInvalidOperation.Create('Die globalen Berechtigungen wurden zwischenzeitlich geändert.');
    LRegistry.WriteString(DAIPermissionCategoryKey(ACategory), LValue);
    DAISealPolicy(DAIPolicyRoot(TDAISettings.Instance.RegistryRoot), GlobalScope, LNew);
  finally
    LRegistry.Free;
  end;
end;

procedure SaveProjectPolicy(const AFileName: string; const ARoot: TJSONObject);
var
  LDetails: string;
begin
  if not DescribePolicy(ARoot, LDetails) then
    raise EInvalidOperation.Create('Ungültige Berechtigungen können nicht bestätigt werden.');
  // Only the permission UI may update the sidecar. A redirected path must
  // never turn that decision into a write to an unrelated file.
  DAIRequireSafePath(AFileName);
  TFile.WriteAllText(AFileName, ARoot.Format(2), TEncoding.UTF8);
  DAISealPolicy(DAIPolicyRoot(TDAISettings.Instance.RegistryRoot), ProjectScope(AFileName), ARoot.ToJSON);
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
    begin
      LRoot.RemovePair('permissions').Free;
      LRoot.RemovePair('permission_group').Free;
      LRoot.RemovePair('ignored_group_checks').Free;
    end;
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

initialization
  GDeclined := TDictionary<string, string>.Create;

finalization
  GDeclined.Free;

end.
