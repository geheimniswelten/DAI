unit h5u.DAI.OTA.Permissions;

interface

uses
  h5u.DAI.Types;

type
  TDAIProjectLocation = record
  private
    FFileName, FGroupHash: string;
    FMembers: TArray<string>;
  public
    procedure Recheck;
  end;

  TDAIOTAPermissions = class sealed
  public
    class function OpenGroup: string; static;
    class function Owner(const AProject: string): string; static;
    class function CurrentOwner: string; static;
    class procedure ObserveGroup; static;
    class procedure InvalidateGroup; static;
    class procedure ReviewChanges(const AOwner: string); static;
    class procedure RequireExternal(const AAction: TDAIExternalAction; const AFileName: string; const AOtherFiles: string = ''); static;
    class function RequireProjectLocation(const AAction: TDAIExternalAction; const AFileName: string): TDAIProjectLocation; static;
    class procedure RequireUnitLocation(const AProject, AFileName: string; const AForm: Boolean); static;
  end;

implementation

uses
  System.Classes,
  System.Hash,
  System.IOUtils,
  System.SysUtils,
  ToolsAPI,
  h5u.DAI.Localization,
  h5u.DAI.OTA.Helpers,
  h5u.DAI.OTA.ProjectSummary,
  h5u.DAI.Permissions.Dialog,
  h5u.DAI.Permissions.FileGuard,
  h5u.DAI.Permissions.Store,
  h5u.DAI.Permissions.Workspace;

var
  GObservedGroup: string;
  GObservedCount: Integer = -1;
  GObservedTime: TDateTime;
  GReviewing: Boolean;

class function TDAIOTAPermissions.OpenGroup: string;
var
  LFile: string;
begin
  LFile := '';
  TDAIOTA.RunOnMainThread(
    procedure
    var
      LGroup: IOTAProjectGroup;
    begin
      LGroup := TDAIOTA.MainProjectGroup;
      if Assigned(LGroup) then
        LFile := LGroup.FileName;
    end);
  // Delphi also creates an implicit, unsaved group for a standalone project.
  if TDAIWorkspace.IsAbsolute(LFile) and DAIIsGroupFile(LFile) and TFile.Exists(LFile) then
    Exit(TDAIOTA.NormalizeFileName(LFile));
  Result := '';
end;

function Membership(const AGroup, AProject: string): TDAISavedGroupMembership;
begin
  Result := sgmUnknown;
  if not TDAIWorkspace.IsAbsolute(AGroup) or not DAIIsGroupFile(AGroup) then
    Exit;
  try
    DAIRequireWorkspacePath(AGroup, DAIFollowDirectoryLinks);
    Result := SavedProjectGroupMembership(AGroup, AProject);
  except
    // An inaccessible link never establishes a group permission.
    Result := sgmUnknown;
  end;
end;

class function TDAIOTAPermissions.Owner(const AProject: string): string;
var
  LProject, LOwner: string;
begin
  if (AProject = '') or DAIIsGroupFile(AProject) then
    Exit(AProject);
  LProject := AProject;
  TDAIOTA.RunOnMainThread(
    procedure
    var
      LFirst, LReference: string;
    begin
      LOwner := OpenGroup;
      if LOwner <> '' then
        Exit;
      LOwner := LProject;
      if not TDAIWorkspace.IsAbsolute(LProject) or TDAIPermissionStore.OwnPolicy(LProject, LReference) or
        TDAIWorkspace.HasOverride(LProject) then
        Exit;
      // The untrusted sidecar can never point DAI at an arbitrary group file.
      LFirst := TDAIWorkspace.FirstGroup(LProject);
      if (LFirst = '') or ((LReference <> '') and not SameText(LReference, LFirst)) then
        Exit;
      if Membership(LFirst, LProject) = sgmMember then
        LOwner := LFirst;
    end);
  Result := LOwner;
end;

class function TDAIOTAPermissions.CurrentOwner: string;
var
  LOwner: string;
begin
  TDAIOTA.RunOnMainThread(
    procedure
    var
      LProject: IOTAProject;
    begin
      LOwner := OpenGroup;
      if LOwner <> '' then
        Exit;
      LProject := TDAIOTA.ActiveProject;
      if Assigned(LProject) and TDAIWorkspace.IsAbsolute(LProject.FileName) then
        LOwner := Owner(TDAIOTA.NormalizeFileName(LProject.FileName));
    end);
  Result := LOwner;
end;

function ReviewCandidate(const AProject, AGroup: string; const AChanged: Boolean; out APrevious: string): Boolean;
var
  LReference: string;
begin
  Result := False;
  APrevious := '';
  if TDAIPermissionStore.IgnoresGroup(AProject, AGroup) then
    Exit;
  if TDAIPermissionStore.OwnPolicy(AProject, LReference) or TDAIWorkspace.HasOverride(AProject) then
    Exit(AChanged);
  APrevious := TDAIWorkspace.FirstGroup(AProject);
  if APrevious = '' then
  begin
    if (LReference = '') or SameText(LReference, AGroup) then
      TDAIWorkspace.RememberGroup(AProject, AGroup);
    Exit;
  end;
  if SameText(APrevious, AGroup) then
    Exit;
  // Do not change valid links when the same project occurs in another group.
  // An offline share or an unreadable format is not evidence that the link is stale.
  Result := Membership(APrevious, AProject) in [sgmUnsaved, sgmAbsent];
end;

procedure CheckGroupMembers(const AGroup: string; const AChanged: Boolean);
var
  LFiles: TArray<string>;
  LProject, LPrevious, LRechecked: string;
  LChoice: TDAIGroupDecision;
  LLoaded: TStringList;
  LMember: IOTAProject;
begin
  if GReviewing or not DAIIsGroupFile(AGroup) then
    Exit;
  LLoaded := TStringList.Create;
  GReviewing := True;
  try
    DAIRequireWorkspacePath(AGroup, DAIFollowDirectoryLinks);
    SavedGroupProjects(AGroup, LFiles);
    // Auto-link only actual IDE projects that are also in the saved group.
    // A deliberate review of the group's settings covers all saved members.
    if not AChanged then
    begin
      LLoaded.Sorted := True;
      LLoaded.Duplicates := dupIgnore;
      LLoaded.CaseSensitive := False;
      for LMember in TDAIOTA.Projects do
        if TDAIWorkspace.IsAbsolute(LMember.FileName) then
          LLoaded.Add(TDAIWorkspace.OwnerPath(LMember.FileName));
    end;
    for LProject in LFiles do
    begin
      if not AChanged and (LLoaded.IndexOf(LProject) < 0) then
        Continue;
      if not TFile.Exists(LProject) or not ReviewCandidate(LProject, AGroup, AChanged, LPrevious) then
        Continue;
      LChoice := TDAIPermissionDialog.ReviewGroup(LProject, AGroup, LPrevious);
      if LChoice = gdKeep then
        Continue;
      if not SameText(TDAIOTAPermissions.CurrentOwner, AGroup) or (Membership(AGroup, LProject) <> sgmMember) or
        not ReviewCandidate(LProject, AGroup, AChanged, LRechecked) or not SameText(LPrevious, LRechecked) then
        raise EInvalidOperation.Create('Projektgruppe oder Zuordnung hat sich während der Rückfrage geändert.');
      if TDAIOTA.IsFileLoadedInIDE(TDAIPermissionStore.ProjectSettingsFileName(LProject)) then
        raise EInvalidOperation.Create('Bitte die geöffnete Berechtigungsdatei vor einer Änderung schließen.');
      TDAIPermissionStore.SetGroupDecision(LProject, AGroup, LChoice, LPrevious);
      if LChoice = gdFollow then
      begin
        TDAIWorkspace.Save(LProject, Default(TDAIWorkspaceRule));
        TDAIWorkspace.RememberGroup(LProject, AGroup, True);
      end;
    end;
  finally
    GReviewing := False;
    LLoaded.Free;
  end;
end;

class procedure TDAIOTAPermissions.InvalidateGroup;
begin
  GObservedGroup := '';
  GObservedCount := -1;
  GObservedTime := 0;
end;

class procedure TDAIOTAPermissions.ObserveGroup;
var
  LGroup: string;
  LCount: Integer;
  LTime: TDateTime;
  LCurrent: IOTAProjectGroup;
begin
  // Called on the IDE thread. Avoid XML/registry work during ordinary toolbar ticks.
  if GReviewing then
    Exit;
  LGroup := OpenGroup;
  if LGroup = '' then
  begin
    InvalidateGroup;
    Exit;
  end;
  LCurrent := TDAIOTA.MainProjectGroup;
  if not Assigned(LCurrent) or not FileAge(LGroup, LTime) then
    Exit;
  LCount := LCurrent.ProjectCount;
  LCurrent := nil;
  if SameText(GObservedGroup, LGroup) and (GObservedCount = LCount) and (GObservedTime = LTime) then
    Exit;
  GObservedGroup := LGroup;
  GObservedCount := LCount;
  GObservedTime := LTime;
  CheckGroupMembers(LGroup, False);
end;

class procedure TDAIOTAPermissions.ReviewChanges(const AOwner: string);
begin
  if not DAIIsGroupFile(AOwner) then
    Exit;
  TDAIOTA.RunOnMainThread(
    procedure
    begin
      if SameText(CurrentOwner, AOwner) then
        CheckGroupMembers(AOwner, True);
    end);
end;

class procedure TDAIOTAPermissions.RequireExternal(const AAction: TDAIExternalAction; const AFileName, AOtherFiles: string);
var
  LGranted: Boolean;
begin
  DAIRequireToolFile(AFileName);
  LGranted := False;
  TDAIOTA.RunOnMainThread(
    procedure
    begin
      if Assigned(BorlandIDEServices) then
        LGranted := TDAIPermissionDialog.ConfirmExternal(AAction, AFileName, AOtherFiles);
    end);
  if not LGranted then
    raise EDAIAccessDenied.Create(DAIText('Zugriff außerhalb der freigegebenen Verzeichnisse abgelehnt.',
      'Access outside allowed directories denied.', 'Accès en dehors des répertoires autorisés refusé.', '許可されたフォルダー以外へのアクセスが拒否されました。'));
  DAIRequireToolFile(AFileName);
end;

procedure CheckProjectTarget(const APath: string);
var
  LRule: TDAIWorkspaceRule;
begin
  DAIRequireToolFile(APath);
  if TDAIOTA.IsReadOnlyReferenceFile(APath) then
    raise EDAIAccessDenied.CreateFmt(DAIText('Projektpfad ist schreibgeschützt: %s', 'Project path is read-only: %s',
      'Chemin de projet en lecture seule : %s', 'プロジェクトパスは読み取り専用です: %s'), [APath]);
  LRule := Default(TDAIWorkspaceRule);
  try
    LRule.BaseDirectory(APath);
  except
    on E: EArgumentException do
      raise EDAIAccessDenied.Create(E.Message);
  end;
end;

procedure TDAIProjectLocation.Recheck;
var
  LMember: string;
begin
  // Native save prompts and our own approval dialog both pump messages.
  // Never reuse a decision for a changed group or a redirected directory.
  CheckProjectTarget(FFileName);
  if FGroupHash = '' then
    Exit;
  if THashSHA2.GetHashStringFromFile(FFileName) <> FGroupHash then
    raise EDAIAccessDenied.Create(DAIText(
      'Die Projektgruppe wurde während der Prüfung geändert. Bitte erneut öffnen.',
      'The project group changed during the check. Open it again.',
      'Le groupe de projets a changé pendant la vérification. Rouvrez-le.',
      '確認中にプロジェクトグループが変更されました。もう一度開いてください。'));
  for LMember in FMembers do
    CheckProjectTarget(LMember);
end;

class function TDAIOTAPermissions.RequireProjectLocation(const AAction: TDAIExternalAction; const AFileName: string): TDAIProjectLocation;
var
  LRoots: TArray<string>;
  LMember, LOutside: string;
begin
  CheckProjectTarget(AFileName);
  Result := Default(TDAIProjectLocation);
  Result.FFileName := AFileName;
  LRoots := TDAIWorkspace.Roots('');
  LOutside := '';
  if AAction = eaOpenGroup then
  begin
    Result.FGroupHash := THashSHA2.GetHashStringFromFile(AFileName);
    if not SavedGroupProjects(AFileName, Result.FMembers) then
      LOutside := DAIText('Die Projektliste konnte nicht vollständig geprüft werden.', 'The project list could not be fully verified.',
        'Impossible de vérifier toute la liste des projets.', 'プロジェクト一覧を完全に確認できませんでした。');
    for LMember in Result.FMembers do
    begin
      CheckProjectTarget(LMember);
      if not TDAIWorkspace.InRoots(LRoots, LMember) then
        LOutside := LOutside + sLineBreak + LMember;
    end;
  end;
  // A local allowance of the current project must not bootstrap another one.
  if (LOutside <> '') or not TDAIWorkspace.InRoots(LRoots, AFileName) then
    RequireExternal(AAction, AFileName, Trim(LOutside));
  Result.Recheck;
end;

class procedure TDAIOTAPermissions.RequireUnitLocation(const AProject, AFileName: string; const AForm: Boolean);
var
  LOwner: string;
begin
  LOwner := Owner(AProject);
  if TDAIOTA.IsPathWithin(AFileName, TDAIWorkspace.ProjectRoot(AProject)) or
    TDAIWorkspace.Contains(LOwner, AFileName) or TDAIWorkspace.Contains('', AFileName) then
    Exit;
  if AForm then
    RequireExternal(eaForm, AFileName, ChangeFileExt(AFileName, '.dfm'))
  else
    RequireExternal(eaUnit, AFileName);
end;

end.
