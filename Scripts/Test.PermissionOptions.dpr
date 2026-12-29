program TestPermissionOptions;

{$APPTYPE CONSOLE}

uses
  System.Classes,
  System.Hash,
  System.IOUtils,
  System.JSON,
  System.SysUtils,
  System.Win.Registry,
  Winapi.Windows,
  h5u.DAI.Settings,
  h5u.DAI.OTA.Permissions,
  h5u.DAI.Types,
  h5u.DAI.Permissions.Dialog,
  h5u.DAI.Permissions.Manager,
  h5u.DAI.Permissions.Store,
  h5u.DAI.Permissions.Workspace;

var
  CheckCount: Integer;
  FixtureDirectory: string;

procedure Check(const ACondition: Boolean; const ADescription: string);
begin
  Inc(CheckCount);
  if not ACondition then
    raise Exception.Create('FAIL: ' + ADescription);
end;

function Context(const AProject: string): TDAIRequestContext;
begin
  Result := Default(TDAIRequestContext);
  Result.ClientName := 'permission-options-fixture';
  Result.ThreadId := '*';
  Result.ProjectKey := AProject;
end;

procedure CheckOptions(const AContext: TDAIRequestContext; const ALevel: TDAIPermissionLevel; const AInherited: Boolean;
  const ADescription: string);
var
  LInherited: Boolean;
  LLevel: TDAIPermissionLevel;
begin
  LLevel := TDAIPermissionManager.Instance.GetLevelForOptions(pcProjectRead, AContext, LInherited);
  Check((LLevel = ALevel) and (LInherited = AInherited), ADescription);
end;

procedure ExpectResetFailure(const AContext: TDAIRequestContext; const ADescription: string);
var
  LFailed: Boolean;
begin
  LFailed := False;
  try
    TDAIPermissionManager.Instance.UseGlobalLevelFromOptions(pcProjectRead, AContext);
  except
    on E: Exception do
      LFailed := True;
  end;
  Check(LFailed, ADescription);
end;

procedure TestInheritanceAndRuntime;
var
  LGlobal: TDAIRequestContext;
  LOtherProject: TDAIRequestContext;
  LPolicy: string;
  LProject: TDAIRequestContext;
  LReadLevel: TDAIPermissionLevel;
  LSession: TDAIRequestContext;
  LOtherSession: TDAIRequestContext;
begin
  LGlobal := Context('');
  LProject := Context(TPath.Combine(FixtureDirectory, 'Project with spaces.dproj'));
  LOtherProject := Context(TPath.Combine(FixtureDirectory, 'Other.dproj'));
  LPolicy := TDAIPermissionStore.ProjectSettingsFileName(LProject.ProjectKey);
  TDAIPermissionManager.Instance.ClearAllSessions;
  TDAIPermissionStore.SetLevel(pcProjectRead, '', plAlways);

  CheckOptions(LGlobal, plAlways, False, 'global options are never marked inherited');
  CheckOptions(LProject, plAlways, True, 'missing project file inherits global');
  Check(not TDAIPermissionStore.TryGetProjectLevel(pcProjectRead, LProject.ProjectKey, LReadLevel), 'missing project policy has no explicit value');
  TDAIPermissionManager.Instance.UseGlobalLevelFromOptions(pcProjectRead, LProject);
  Check(not TFile.Exists(LPolicy), 'reset does not create a missing project policy');
  TDAIPermissionStore.SetLevel(pcProjectRead, LProject.ProjectKey, plAlways);
  CheckOptions(LProject, plAlways, False, 'explicit project value equal to global remains explicit');
  TDAIPermissionManager.Instance.UseGlobalLevelFromOptions(pcProjectRead, LProject);
  CheckOptions(LProject, plAlways, True, 'reset removes the project override');

  TDAIPermissionStore.SetLevel(pcProjectRead, '', plAsk);
  TDAIPermissionManager.Instance.SetLevelFromOptions(pcProjectRead, plSession, LGlobal);
  CheckOptions(LProject, plSession, True, 'global runtime permission remains inherited');
  TDAIPermissionStore.SetLevel(pcProjectRead, LProject.ProjectKey, plAsk);
  CheckOptions(LProject, plAsk, False, 'global runtime grant does not disguise an explicit project option');
  Check(TDAIPermissionManager.Instance.GetEffectiveLevel(pcProjectRead, LProject) = plAsk, 'explicit project Ask overrides a global session grant');
  TDAIPermissionManager.Instance.ClearAllSessions;
  TDAIPermissionManager.Instance.UseGlobalLevelFromOptions(pcProjectRead, LProject);

  TDAIPermissionManager.Instance.SetLevelFromOptions(pcProjectRead, plOnce, LProject);
  CheckOptions(LProject, plOnce, False, 'own project one-shot permission is not inherited');
  TDAIPermissionManager.Instance.SetLevelFromOptions(pcProjectRead, plSession, LOtherProject);
  TDAIPermissionManager.Instance.UseGlobalLevelFromOptions(pcProjectRead, LProject);
  CheckOptions(LProject, plAsk, True, 'reset clears own project runtime grants');
  CheckOptions(LOtherProject, plSession, False, 'reset preserves runtime grants for another project');

  TDAIPermissionManager.Instance.SetLevelFromOptions(pcProjectRead, plDeny, LProject);
  CheckOptions(LProject, plDeny, False, 'own project one-shot denial is not inherited');
  TDAIPermissionManager.Instance.UseGlobalLevelFromOptions(pcProjectRead, LProject);
  CheckOptions(LProject, plAsk, True, 'reset clears own project runtime denials');
  TDAIPermissionManager.Instance.SetLevelFromOptions(pcProjectRead, plSession, LGlobal);
  ExpectResetFailure(LGlobal, 'reset without project cannot modify global policy');
  CheckOptions(LGlobal, plSession, False, 'rejected global reset preserves global runtime permission');
  Check(TDAIPermissionStore.GetLevel(pcProjectRead, '') = plAsk, 'rejected global reset preserves persisted global permission');
  TDAIPermissionManager.Instance.ClearAllSessions;

  LSession := LProject;
  LSession.ThreadId := 'project-chat';
  LSession.TransportSessionId := 'transport-one';
  LOtherSession := LSession;
  LOtherSession.ThreadId := 'other-chat';
  TDAIPermissionManager.Instance.SetLevelFromOptions(pcProjectRead, plSession, LSession);
  CheckOptions(LSession, plSession, False, 'own project chat permission is not inherited');
  CheckOptions(LOtherSession, plAsk, True, 'another project chat does not claim a local permission');
  LOtherSession := LSession;
  LOtherSession.TransportSessionId := 'transport-two';
  CheckOptions(LOtherSession, plAsk, True, 'another transport session does not claim a local permission');
  TDAIPermissionManager.Instance.SetLevelFromOptions(pcProjectRead, plOnce, LProject);
  CheckOptions(LOtherSession, plOnce, False, 'project wildcard permission applies across project chats');
  TDAIPermissionManager.Instance.UseGlobalLevelFromOptions(pcProjectRead, LProject);
  CheckOptions(LSession, plAsk, True, 'reset clears both chat-specific and wildcard project permissions');
end;

procedure TestPolicyPreservation;
var
  LJson: TJSONObject;
  LPermissions: TJSONObject;
  LPolicy: string;
  LProject: TDAIRequestContext;
  LText: string;
begin
  LProject := Context(TPath.Combine(FixtureDirectory, 'Preserve.dproj'));
  LPolicy := TDAIPermissionStore.ProjectSettingsFileName(LProject.ProjectKey);
  TFile.WriteAllText(LPolicy, '{"version":2,"custom":{"keep":true},"permissions":{"project_read":"never","compile":"always","unknown":"keep"}}', TEncoding.UTF8);
  CheckOptions(LProject, plNever, False, 'explicit project never remains explicit');
  TDAIPermissionManager.Instance.UseGlobalLevelFromOptions(pcProjectRead, LProject);
  LJson := TJSONObject.ParseJSONValue(TFile.ReadAllText(LPolicy, TEncoding.UTF8)) as TJSONObject;
  try
    LPermissions := LJson.GetValue('permissions') as TJSONObject;
    Check(not Assigned(LPermissions.GetValue('project_read')), 'reset removes only requested category');
    Check(LPermissions.GetValue<string>('compile') = 'always', 'reset preserves other permission categories');
    Check(LPermissions.GetValue<string>('unknown') = 'keep', 'reset preserves unknown permission keys');
    Check(LJson.GetValue<Integer>('version') = 2, 'reset preserves existing file version');
    Check(Assigned(LJson.GetValue('custom')), 'reset preserves unrelated root data');
  finally
    LJson.Free;
  end;
  CheckOptions(LProject, plAsk, True, 'missing category in valid policy inherits global');
  LText := TFile.ReadAllText(LPolicy, TEncoding.UTF8);
  TDAIPermissionManager.Instance.UseGlobalLevelFromOptions(pcProjectRead, LProject);
  Check(TFile.ReadAllText(LPolicy, TEncoding.UTF8) = LText, 'repeated reset does not rewrite an unchanged policy');
end;

procedure TestMalformedAndWriteFailure;
var
  LLock: TFileStream;
  LMalformed: string;
  LPolicy: string;
  LProject: TDAIRequestContext;
  LFailed: Boolean;
begin
  LProject := Context(TPath.Combine(FixtureDirectory, 'Protected.dproj'));
  LPolicy := TDAIPermissionStore.ProjectSettingsFileName(LProject.ProjectKey);
  TDAIPermissionStore.SetLevel(pcProjectRead, '', plAlways);
  for LMalformed in TArray<string>.Create('invalid-json', '{"permissions":[]}', '{}', '{"version":2,"permissions":[]}',
    '{"version":2.5,"permissions":{"project_read":"always"}}') do
  begin
    TFile.WriteAllText(LPolicy, LMalformed, TEncoding.UTF8);
    CheckOptions(LProject, plAsk, False, 'malformed project policy cannot inherit global always');
    ExpectResetFailure(LProject, 'reset refuses malformed project policy');
    Check(TFile.ReadAllText(LPolicy, TEncoding.UTF8) = LMalformed, 'reset preserves malformed file for repair');
    LFailed := False;
    try
      TDAIPermissionStore.SetLevel(pcProjectRead, LProject.ProjectKey, plAlways);
    except
      on E: Exception do
        LFailed := True;
    end;
    Check(LFailed, 'set refuses malformed project policy');
    Check(TFile.ReadAllText(LPolicy, TEncoding.UTF8) = LMalformed, 'set preserves malformed file for repair');
  end;

  TFile.WriteAllText(LPolicy, '{"version":2,"permissions":{"project_read":"ask"}}', TEncoding.UTF8);
  TDAIPermissionManager.Instance.SetLevelFromOptions(pcProjectRead, plSession, LProject);
  LLock := TFileStream.Create(LPolicy, fmOpenRead or fmShareDenyWrite);
  try
    ExpectResetFailure(LProject, 'reset reports a policy write failure');
    LFailed := False;
    try
      TDAIPermissionManager.Instance.SetLevelFromOptions(pcProjectRead, plNever, LProject);
    except
      on E: Exception do
        LFailed := True;
    end;
    Check(LFailed, 'persistent selection reports policy write failure');
  finally
    LLock.Free;
  end;
  CheckOptions(LProject, plSession, False, 'failed policy write preserves own runtime grants');
  TDAIPermissionManager.Instance.UseGlobalLevelFromOptions(pcProjectRead, LProject);
  CheckOptions(LProject, plAlways, True, 'successful retry removes persisted and runtime overrides');
end;

procedure TestModelAndScope;
var
  LGlobal: TDAIRequestContext;
  LProject: TDAIRequestContext;
  LOtherProject: TDAIRequestContext;
  LSession: TDAIRequestContext;
  LOtherSession: TDAIRequestContext;
  LInherited: Boolean;
  LLevel: TDAIPermissionLevel;
  LPolicy: string;
  LVersion: Integer;
  LRegistry: TRegistry;
  LJson: TJSONObject;
begin
  LGlobal := Context('');
  LProject := Context(TPath.Combine(FixtureDirectory, 'Scope.dproj'));
  LOtherProject := Context(TPath.Combine(FixtureDirectory, 'ScopeOther.dproj'));
  LPolicy := TDAIPermissionStore.ProjectSettingsFileName(LProject.ProjectKey);
  TDAIPermissionManager.Instance.ClearAllSessions;

  TDAIPermissionStore.SetLevel(pcReferenceRead, '', plNever);
  Check(TDAIPermissionStore.GetLevel(pcReferenceRead, '') = plAlways, 'reference reads cannot be disabled');
  TDAIPermissionStore.SetLevel(pcReferenceRead, LProject.ProjectKey, plNever);
  Check(TDAIPermissionManager.Instance.Authorize(pcReferenceRead, 'read SDK', '', LProject), 'reference reads never prompt');
  Check(not TFile.Exists(LPolicy), 'global-only reference category does not create project policy');
  Check(not TDAIPermissionStore.TryGetProjectLevel(pcReferenceRead, LProject.ProjectKey, LLevel), 'reference reads have no project override');

  TDAIPermissionStore.SetLevel(pcIDEOptions, LProject.ProjectKey, plNever);
  Check(TDAIPermissionStore.GetLevel(pcIDEOptions, '') = plNever, 'IDE option writes are always global');
  Check(not TFile.Exists(LPolicy), 'IDE options cannot create project policy');
  LLevel := TDAIPermissionManager.Instance.GetLevelForOptions(pcIDEOptions, LProject, LInherited);
  Check((LLevel = plNever) and not LInherited, 'global-only options are not presented as project inheritance');
  TDAIPermissionStore.SetLevel(pcIDEOptions, '', plAsk);
  TDAIPermissionManager.Instance.SetLevelFromOptions(pcIDEOptions, plSession, LProject);
  Check(TDAIPermissionManager.Instance.GetEffectiveLevel(pcIDEOptions, LOtherProject) = plSession, 'IDE runtime grants ignore project identity');
  TDAIPermissionManager.Instance.ClearAllSessions;

  TDAIPermissionStore.SetLevel(pcProjectRead, '', plAsk);
  TDAIPermissionStore.SetLevel(pcProjectWrite, '', plAsk);
  LSession := LProject;
  LSession.ThreadId := 'scope-chat';
  LSession.TransportSessionId := 'scope-transport';
  TDAIPermissionDialog.QueueDecision(plSession, True);
  Check(TDAIPermissionManager.Instance.Authorize(pcProjectRead, 'read project', '', LSession), 'global session selection allows current request');
  LOtherSession := LSession;
  LOtherSession.ProjectKey := LOtherProject.ProjectKey;
  Check(TDAIPermissionManager.Instance.GetEffectiveLevel(pcProjectRead, LOtherSession) = plSession, 'global chat grant applies to another project');
  LOtherSession.ThreadId := 'another-chat';
  Check(TDAIPermissionManager.Instance.GetEffectiveLevel(pcProjectRead, LOtherSession) = plAsk, 'global chat grant does not authorize another chat');
  LOtherSession := LSession;
  LOtherSession.TransportSessionId := 'another-transport';
  Check(TDAIPermissionManager.Instance.GetEffectiveLevel(pcProjectRead, LOtherSession) = plAsk, 'global chat grant does not authorize another transport');
  Check(TDAIPermissionManager.Instance.GetEffectiveLevel(pcProjectWrite, LSession) = plAsk, 'granting reads never elevates writes');
  TDAIPermissionManager.Instance.ClearAllSessions;

  TDAIPermissionStore.SetLevel(pcProjectRead, LProject.ProjectKey, plAsk);
  TDAIPermissionStore.SetLevel(pcProjectRead, LOtherProject.ProjectKey, plNever);
  TDAIPermissionStore.SetLevel(pcProjectWrite, LProject.ProjectKey, plNever);
  LVersion := TDAIPermissionManager.ChangeVersion;
  TDAIPermissionDialog.QueueDecision(plAlways, True);
  Check(TDAIPermissionManager.Instance.Authorize(pcProjectRead, 'read project', '', LSession), 'global always selection allows current request');
  Check(TDAIPermissionManager.ChangeVersion <> LVersion, 'permission changes invalidate toolbar summaries');
  Check(TDAIPermissionStore.GetLevel(pcProjectRead, '') = plAlways, 'global selection persists global permission');
  Check(not TDAIPermissionStore.TryGetProjectLevel(pcProjectRead, LProject.ProjectKey, LLevel), 'global selection resets current project override');
  Check(TDAIPermissionStore.GetLevel(pcProjectRead, LOtherProject.ProjectKey) = plNever, 'global selection preserves another project override');
  Check(TDAIPermissionStore.GetLevel(pcProjectWrite, LProject.ProjectKey) = plNever, 'global selection never promotes other categories');

  TDAIPermissionStore.SetLevel(pcProjectRead, LProject.ProjectKey, plNever);
  TDAIPermissionManager.Instance.SetLevelFromOptions(pcProjectRead, plAlways, LGlobal, LProject.ProjectKey);
  CheckOptions(LProject, plAlways, True, 'global option setter resets explicitly supplied current project');
  TDAIPermissionStore.SetLevel(pcProjectRead, LProject.ProjectKey, plAsk);
  TDAIPermissionManager.Instance.SetLevelFromOptions(pcProjectRead, plOnce, LGlobal);
  Check(TDAIPermissionManager.Instance.GetEffectiveLevel(pcProjectRead, LProject) = plAsk, 'explicit project Ask overrides global one-shot grant');
  TDAIPermissionManager.Instance.UseGlobalLevelFromOptions(pcProjectRead, LProject);
  Check(TDAIPermissionManager.Instance.GetEffectiveLevel(pcProjectRead, LProject) = plOnce, 'inherited global one-shot remains available');
  TDAIPermissionManager.Instance.ClearAllSessions;
  TDAIPermissionManager.Instance.SetLevelFromOptions(pcProjectRead, plSession, LProject);
  TDAIPermissionManager.Instance.SetLevelFromOptions(pcProjectRead, plAsk, LGlobal, LProject.ProjectKey);
  CheckOptions(LProject, plAsk, True, 'global setting reset clears stale project runtime grants');
  TDAIPermissionStore.SetLevel(pcProjectRead, LProject.ProjectKey, plAsk);
  TDAIPermissionManager.Instance.SetLevelFromOptions(pcProjectRead, plOnce, LProject);
  TDAIPermissionManager.Instance.SetLevelFromOptions(pcProjectRead, plOnce, LProject);
  Check(TDAIPermissionManager.Instance.Authorize(pcProjectRead, 'first', '', LProject), 'first one-shot grant is consumed once');
  Check(TDAIPermissionManager.Instance.GetEffectiveLevel(pcProjectRead, LProject) = plOnce, 'duplicate wildcard lookup preserves second pending grant');
  Check(TDAIPermissionManager.Instance.Authorize(pcProjectRead, 'second', '', LProject), 'second one-shot grant remains available');
  Check(TDAIPermissionManager.Instance.GetEffectiveLevel(pcProjectRead, LProject) = plAsk, 'both one-shot grants are exhausted');
  TDAIPermissionManager.Instance.SetLevelFromOptions(pcProjectRead, plSession, LProject);
  TDAIPermissionManager.Instance.SetLevelFromOptions(pcProjectRead, plDeny, LProject);
  Check(TDAIPermissionManager.Instance.GetEffectiveLevel(pcProjectRead, LProject) = plDeny, 'one-shot denial precedes a session grant');
  Check(not TDAIPermissionManager.Instance.Authorize(pcProjectRead, 'denied once', '', LProject), 'one-shot denial is applied');
  Check(TDAIPermissionManager.Instance.Authorize(pcProjectRead, 'session resumes', '', LProject), 'session grant resumes after denial consumed');
  TDAIPermissionManager.Instance.ClearAllSessions;

  LRegistry := TRegistry.Create(KEY_READ or KEY_WRITE);
  try
    LRegistry.RootKey := HKEY_CURRENT_USER;
    Check(LRegistry.OpenKey(TDAISettings.Instance.RegistryRoot + '\Permissions', True), 'legacy registry fixture created');
    LRegistry.WriteString('execute', 'always');
  finally
    LRegistry.Free;
  end;
  Check(TDAIPermissionStore.GetLevel(pcExecute, '') = plAsk, 'old global permissions are not migrated');
  TFile.WriteAllText(LPolicy, '{"version":1,"permissions":{"read":"always","compile":"always"},"permission_group":"other","ignored_group_checks":["x"]}', TEncoding.UTF8);
  TDAIPermissionStore.SetLevel(pcCompile, '', plAlways);
  Check(TDAIPermissionStore.TryGetProjectLevel(pcCompile, LProject.ProjectKey, LLevel) and (LLevel = plAsk), 'legacy files mask global grants');
  Check(TDAIPermissionStore.GetLevel(pcCompile, LProject.ProjectKey) = plAsk, 'legacy replacement cannot reactivate global always');
  TDAIPermissionStore.SetLevel(pcCompile, '', plAsk);
  TDAIPermissionStore.SetLevel(pcProjectWrite, LProject.ProjectKey, plAsk);
  LJson := TJSONObject.ParseJSONValue(TFile.ReadAllText(LPolicy, TEncoding.UTF8)) as TJSONObject;
  try
    Check(LJson.GetValue<Integer>('version') = 2, 'new project permissions use schema two');
    Check(not Assigned(LJson.GetValue('permission_group')) and not Assigned(LJson.GetValue('ignored_group_checks')), 'migration discards legacy group data');
    Check(not Assigned((LJson.GetValue('permissions') as TJSONObject).GetValue('compile')), 'old project compile permission is not migrated');
  finally
    LJson.Free;
  end;
  TFile.WriteAllText(LPolicy, '{"version":2,"permissions":{"project_read":true}}', TEncoding.UTF8);
  CheckOptions(LProject, plAsk, False, 'non-string permission fails closed without raising');
  TFile.WriteAllText(LPolicy, '{"version":99,"permissions":{"project_read":"always"}}', TEncoding.UTF8);
  CheckOptions(LProject, plAsk, False, 'future project policy fails closed');
  ExpectResetFailure(LProject, 'future project policy is protected from changes');
end;

procedure TestRedirectedPolicy;
var
  LOther, LPolicy, LOriginal: string;
  LProject: TDAIRequestContext;
  LDenied: Boolean;
begin
  LProject := Context(TPath.Combine(FixtureDirectory, 'Linked.dproj'));
  LPolicy := TDAIPermissionStore.ProjectSettingsFileName(LProject.ProjectKey);
  LOther := TPath.Combine(FixtureDirectory, 'Original.json');
  LOriginal := '{"version":2,"permissions":{"project_read":"always"}}';
  TFile.WriteAllText(LOther, LOriginal, TEncoding.UTF8);
  if not CreateHardLink(PChar(LPolicy), PChar(LOther), nil) then
  begin
    Writeln('SKIP: the temporary volume does not support hard links.');
    Exit;
  end;
  LDenied := False;
  try
    TDAIPermissionStore.SetLevel(pcProjectRead, LProject.ProjectKey, plNever);
  except
    on E: EDAIAccessDenied do LDenied := True;
  end;
  Check(LDenied, 'a permissions dialog cannot overwrite an unrelated file linked to the policy');
  Check(TDAIPermissionStore.GetLevel(pcProjectRead, LProject.ProjectKey) = plAsk, 'redirected policies cannot supply elevated permissions');
  ExpectResetFailure(LProject, 'reset also rejects a linked policy');
  Check(TFile.ReadAllText(LOther, TEncoding.UTF8) = LOriginal, 'link target remains unchanged');
end;

procedure TestWorkspace;
var
  LProject, LOther, LGroup, LGroupB, LDefault, LRoot, LFile: string;
  LRule: TDAIWorkspaceRule;
  LRoots: TArray<string>;

  procedure Refuse(const AOwner, ALine: string; const AParents: Integer);
  var
    LBadRule: TDAIWorkspaceRule;
    LRejected: Boolean;
  begin
    LRejected := False;
    LBadRule := Default(TDAIWorkspaceRule);
    LBadRule.Directories := ALine;
    LBadRule.ParentLevels := AParents;
    try
      LBadRule.Roots(AOwner);
    except
      on E: EArgumentException do LRejected := True;
    end;
    Check(LRejected, 'invalid workspace root: ' + ALine);
  end;

begin
  LRoot := TPath.Combine(FixtureDirectory, 'Repo');
  LProject := TPath.Combine(LRoot, 'Apps\One\Test.dproj');
  LOther := TPath.Combine(LRoot, 'Apps\Two\Test.dproj');
  LGroup := TPath.Combine(LRoot, 'Groups\One\Test.groupproj');
  LGroupB := TPath.Combine(LRoot, 'Groups\Two\Test.groupproj');
  LDefault := TPath.Combine(FixtureDirectory, 'Projekte');
  TDAISettings.Instance.LocalizedProjectsDirectoryHint := LDefault;
  LFile := TPath.Combine(LRoot, 'Shared\Unit.pas');
  Check(TDAIWorkspace.Contains('', LDefault + '\New\App.dproj'), 'default directory includes future descendants');
  Check(not TDAIWorkspace.Contains('', LDefault + 'Other\App.dproj'), 'sibling prefix not accepted');
  Check(not TDAIWorkspace.Contains('', LDefault + '\..\Elsewhere\App.dproj'), 'parent traversal resolved first');
  Check(not TDAIWorkspace.Contains('', LFile), 'project root not implicitly global');
  Check(TDAIWorkspace.Contains(LProject, LProject), 'own project lies inside its root');
  Check(not TDAIWorkspace.Contains(LProject, LOther), 'no parent access by default');
  LRule := TDAIWorkspace.Load(LProject);
  LRule.ParentLevels := 1;
  TDAIWorkspace.Save(LProject, LRule);
  Check(TDAIWorkspace.Contains(LProject, LOther), 'one level up covers sibling project');
  Check(TDAIWorkspace.Contains(ChangeFileExt(LProject, '.dpk'), LOther), 'package source and project file share the same scoped grants');
  Check(not TDAIWorkspace.Contains(LProject, LFile), 'one level up does not mean two');
  Check(not TDAIWorkspace.Contains(LOther, LProject), 'same filename in another directory is isolated');
  LRule.ParentLevels := 2;
  LRule.Directories := '..\..\..\External' + sLineBreak + '..\..\..\EXTERNAL\' + sLineBreak + 'Local';
  TDAIWorkspace.Save(LProject, LRule);
  LRoots := TDAIWorkspace.Roots(LProject.ToUpperInvariant);
  Check(Length(LRoots) = 3, 'case insensitive duplicate discarded');
  Check(SameText(LRoots[0], LRoot), 'two levels up relative to project');
  Check(SameText(LRoots[1], TPath.Combine(FixtureDirectory, 'External')), 'relative additional directory resolved');
  Check(SameText(LRoots[2], TPath.Combine(ExtractFileDir(LProject), 'Local')), 'relative path independent of selected parent depth');
  Check(TDAIWorkspace.Contains(LProject, LFile), 'two levels up covers common sources');
  Check(not TDAIWorkspace.Contains('', LFile), 'project permission cannot open a new project globally');
  LRule.ParentLevels := 1;
  LRule.Directories := '..\..\Shared';
  TDAIWorkspace.Save(LGroup, LRule);
  Check(TDAIWorkspace.Contains(LGroup, LFile), 'group has its own paths');
  Check(not TDAIWorkspace.Contains(LGroupB, LFile), 'different group with same name is isolated');
  TDAIWorkspace.Save(LProject, Default(TDAIWorkspaceRule));
  Check(not TDAIWorkspace.Contains(LProject, LFile), 'standalone does not inherit group grants');
  Check(TDAIWorkspace.Contains(LGroup, LFile), 'reset of project leaves group intact');
  LRule := Default(TDAIWorkspaceRule);
  LRule.Directories := TPath.Combine(LRoot, 'Shared');
  TDAIWorkspace.Save('', LRule);
  Check(TDAIWorkspace.Contains('', LFile), 'global explicit path');
  Check(not TDAIWorkspace.Contains('', LDefault + '\New\App.dproj'), 'IDE default can be disabled');
  TDAIWorkspace.Save('', Default(TDAIWorkspaceRule));
  LRoots := TDAIWorkspace.Roots('');
  Check(Length(LRoots) = 0, 'empty global list stays empty');
  LRule.Directories := '';
  LRule.IncludeDefault := True;
  TDAIWorkspace.Save('', LRule);
  Check(TDAIWorkspace.Contains('', LDefault + '\New\App.dproj'), 'global default restored');
  Check(TDAIWorkspace.ProjectRoot('Untitled.dproj') = '', 'implicit project cannot grant the IDE working directory');
  Check(TDAIWorkspace.ProjectRoot('C:\Untitled.dproj') = '', 'drive root never becomes a project directory grant');
  Check(TDAIWorkspace.ProjectRoot(TPath.Combine(System.SysUtils.GetEnvironmentVariable('USERPROFILE'), 'Test.dproj')) = '',
    'no implicit member grant for the entire user profile');
  Refuse('', 'relative', 0);
  Refuse('', 'C:\', 0);
  Refuse(LProject, 'C:relative', 0);
  Refuse(LProject, '\rootrelative', 0);
  Refuse(LProject, '\\server\share', 0);
  Refuse(LProject, '\\?\C:\Repo', 0);
  Refuse(LProject, 'C:\repo\dir:stream', 0);
  Refuse(LProject, '%DAI_MISSING_VARIABLE_TEST_6229%\sub', 0);
  Refuse(LProject, 'C:\path\*', 0);
  Refuse(LProject, '%USERPROFILE%', 0);
  Refuse('C:\Repo\Test.dproj', '', 1);
  Refuse(LProject, '', 3);
  Refuse('', '', 1);
  Refuse('Group1.groupproj', '', 0);
end;

procedure TestGroupManager;
var
  LGroup, LProject, LOther: TDAIRequestContext;
  LManager: TDAIPermissionManager;
begin
  LGroup := Context(TPath.Combine(FixtureDirectory, 'Group.groupproj'));
  LProject := Context(TPath.Combine(FixtureDirectory, 'Group.dproj'));
  LOther := Context(TPath.Combine(FixtureDirectory, 'OtherGroupMember.dproj'));
  LManager := TDAIPermissionManager.Instance;
  LManager.ClearAllSessions;
  TDAIPermissionStore.SetLevel(pcProjectRead, LProject.ProjectKey, plAlways);
  TDAIPermissionStore.SetLevel(pcProjectRead, LGroup.ProjectKey, plNever);
  TDAIPermissionStore.SetLevel(pcCompile, LGroup.ProjectKey, plAsk);
  TDAIPermissionStore.SetLevel(pcExecute, LGroup.ProjectKey, plAsk);
  TDAIPermissionStore.SetLevel(pcProjectWrite, LGroup.ProjectKey, plAsk);
  TDAIOTAPermissions.TestOwner := LGroup.ProjectKey;
  TDAIOTAPermissions.Reviews := 0;
  try
    Check(LManager.GetEffectiveLevel(pcProjectRead, LProject) = plNever, 'group denial overrides the member own permission');
    Check(not LManager.Authorize(pcProjectRead, 'read', '', LProject), 'the enforcement path uses group denial');
    TDAIPermissionDialog.QueueDecision(plSession, False);
    Check(LManager.Authorize(pcCompile, 'compile', '', LProject), 'grant compile for the group session');
    Check(LManager.Authorize(pcCompile, 'compile', '', LOther), 'same group session remains effective after switching active member');
    Check(TDAIOTAPermissions.Reviews = 0, 'transient rights do not trigger member reviews');
    TDAIPermissionDialog.QueueDecision(plAlways, False);
    Check(LManager.Authorize(pcProjectWrite, 'write', '', LOther), 'persistent change affects group');
    Check((TDAIPermissionStore.GetLevel(pcProjectWrite, LGroup.ProjectKey) = plAlways) and (TDAIOTAPermissions.Reviews = 1),
      'one persistent decision reviews the group once');
    Check(LManager.Authorize(pcProjectWrite, 'write', '', LProject), 'group grant wins regardless of active project');
    TDAIWorkspace.RememberGroup(LProject.ProjectKey, LGroup.ProjectKey);
    LManager.ClearProjectSession(LProject.ProjectKey);
    Check(LManager.GetEffectiveLevel(pcCompile, LOther) = plSession, 'closing one member preserves the open group session');
    TDAIOTAPermissions.TestOwner := '';
    LManager.ClearProjectSession(ChangeFileExt(LProject.ProjectKey, '.dpr'));
    Check(LManager.GetEffectiveLevel(pcCompile, LGroup) = plAsk, 'closing standalone DPR releases inherited group session');
    TDAIOTAPermissions.TestOwner := LGroup.ProjectKey;
    TDAIPermissionDialog.QueueDecision(plSession, False);
    Check(LManager.Authorize(pcCompile, 'compile', '', LOther), 'reopened group gets a fresh session');
    LManager.ClearProjectSession(LGroup.ProjectKey);
    Check(LManager.GetEffectiveLevel(pcCompile, LOther) = plAsk, 'ending the group session releases temporary decisions');
  finally
    TDAIOTAPermissions.TestOwner := '';
  end;
  Check(LManager.GetEffectiveLevel(pcProjectRead, LProject) = plAlways, 'standalone member has kept its own settings');
end;

procedure TestAccessSummary;
var
  LGlobal: TDAIRequestContext;
  LProject: TDAIRequestContext;
begin
  LGlobal := Context('');
  LProject := Context(TPath.Combine(FixtureDirectory, 'Summary.dproj'));
  TDAIPermissionManager.Instance.ClearAllSessions;
  TDAIPermissionStore.SetLevel(pcIDEOptions, '', plAsk);
  TDAIPermissionStore.SetLevel(pcCompile, '', plAsk);
  TDAIPermissionStore.SetLevel(pcExecute, '', plAsk);
  TDAIPermissionStore.SetLevel(pcProjectRead, '', plAsk);
  TDAIPermissionStore.SetLevel(pcProjectWrite, '', plAsk);
  Check(TDAIPermissionManager.Instance.GetAccessSummary('', True) = 'lesen', 'IDE reference reading is always available');
  Check(TDAIPermissionManager.Instance.GetAccessSummary('', False) = 'kein Projekt', 'missing project is represented honestly');
  Check(TDAIPermissionManager.Instance.GetAccessSummary(LProject.ProjectKey, False) = 'nachfragen', 'ungranted project access is not shown as allowed');
  TDAIPermissionStore.SetLevel(pcProjectRead, LProject.ProjectKey, plNever);
  Check(TDAIPermissionManager.Instance.GetAccessSummary(LProject.ProjectKey, False) = 'gesperrt', 'blocked project is shown as blocked');
  TDAIPermissionStore.SetLevel(pcProjectRead, LProject.ProjectKey, plAlways);
  Check(TDAIPermissionManager.Instance.GetAccessSummary(LProject.ProjectKey, False) = 'lesen', 'project reads summary');
  TDAIPermissionStore.SetLevel(pcProjectWrite, LProject.ProjectKey, plAlways);
  Check(TDAIPermissionManager.Instance.GetAccessSummary(LProject.ProjectKey, False) = 'schreiben', 'project writes summary');
  TDAIPermissionStore.SetLevel(pcCompile, LProject.ProjectKey, plAlways);
  TDAIPermissionStore.SetLevel(pcExecute, LProject.ProjectKey, plAlways);
  Check(TDAIPermissionManager.Instance.GetAccessSummary(LProject.ProjectKey, False) = 'Vollzugriff', 'all project categories yield full access');
  TDAIPermissionManager.Instance.SetLevelFromOptions(pcIDEOptions, plSession, LGlobal);
  Check(TDAIPermissionManager.Instance.GetAccessSummary('', True) = 'schreiben', 'IDE session grant shown without claiming compile/execute');
  TDAIPermissionManager.Instance.SetLevelFromOptions(pcCompile, plSession, LGlobal);
  TDAIPermissionManager.Instance.SetLevelFromOptions(pcExecute, plSession, LGlobal);
  Check(TDAIPermissionManager.Instance.GetAccessSummary('', True) = 'Vollzugriff', 'global session grants produce full IDE access');
  TDAIPermissionManager.Instance.ClearAllSessions;
end;

var
  PolicyPrompts: Integer;
  AcceptPolicy: Boolean;
  ReplaceDuringReview: string;

function ReviewPolicy(const AScope, ADetails: string): Boolean;
begin
  Inc(PolicyPrompts);
  Check((AScope <> '') and (ADetails <> ''), 'Review identifies scope and content: ' + AScope + ' / ' + ADetails);
  if ReplaceDuringReview <> '' then
    TFile.WriteAllText(ReplaceDuringReview, '{"version":2,"permissions":{"execute":"always"}}', TEncoding.UTF8);
  Result := AcceptPolicy;
end;

procedure TestPolicyTrust;
const
  CUnsigned = '{"version":2,"permissions":{"compile":"always","execute":"never"}}';
var
  LProject, LPolicy, LCopy, LContent: string;
  LRegistry: TRegistry;
  LCount: Integer;
  LBlocked: Boolean;
begin
  LProject := TPath.Combine(FixtureDirectory, 'Imported.dproj');
  LPolicy := TDAIPermissionStore.ProjectSettingsFileName(LProject);
  LCopy := TPath.Combine(FixtureDirectory, 'Copied.dproj');
  TFile.WriteAllText(LPolicy, CUnsigned, TEncoding.UTF8);
  AcceptPolicy := False;
  LCount := PolicyPrompts;
  Check(TDAIPermissionStore.GetLevel(pcCompile, LProject) = plAsk, 'Unsigned always requires approval');
  Check(TDAIPermissionStore.GetLevel(pcExecute, LProject) = plAsk, 'Unsigned never also awaits approval');
  Check(PolicyPrompts = LCount + 1, 'One review per rejected snapshot');
  LBlocked := False;
  try
    TDAIPermissionStore.SetLevel(pcProjectRead, LProject, plAlways);
  except
    on E: EInvalidOperation do
      LBlocked := True;
  end;
  Check(LBlocked, 'Saving one category cannot sign another rejected grant');
  DAIRetryPolicyReview;
  AcceptPolicy := True;
  Check(TDAIPermissionStore.GetLevel(pcCompile, LProject) = plAlways, 'Explicit review approves the content');
  Check(TFile.ReadAllText(LPolicy, TEncoding.UTF8) = CUnsigned, 'Approval preserves the shared policy file');
  AcceptPolicy := False;
  Check(TDAIPermissionStore.GetLevel(pcExecute, LProject) = plNever, 'Approved deny persists');
  TFile.Copy(LPolicy, TDAIPermissionStore.ProjectSettingsFileName(LCopy));
  Check(TDAIPermissionStore.GetLevel(pcCompile, LCopy) = plAsk, 'Copying a signed project cannot copy its grant');
  LContent := '{"version":2,"permissions":{"compile":"always","execute":"always"}}';
  TFile.WriteAllText(LPolicy, LContent, TEncoding.UTF8);
  Check(TDAIPermissionStore.GetLevel(pcExecute, LProject) = plAsk, 'Changed contents invalidate previous consent');
  DAIRetryPolicyReview;
  AcceptPolicy := True;
  ReplaceDuringReview := LPolicy;
  try
    Check(TDAIPermissionStore.GetLevel(pcCompile, LProject) = plAsk, 'Snapshot changed during review is not applied');
  finally
    ReplaceDuringReview := '';
  end;
  AcceptPolicy := False;
  Check(TDAIPermissionStore.GetLevel(pcExecute, LProject) = plAsk, 'Replacement does not inherit approval');
  TFile.WriteAllText(LPolicy, '{"version":2,"permissions":{"compile":"never","compile":"always"}}', TEncoding.UTF8);
  AcceptPolicy := True;
  Check(TDAIPermissionStore.GetLevel(pcCompile, LProject) = plAsk, 'Duplicate permission keys fail closed');
  TDAIPermissionStore.SetLevel(pcCompile, '', plNever);
  LRegistry := TRegistry.Create(KEY_READ or KEY_WRITE);
  try
    LRegistry.RootKey := HKEY_CURRENT_USER;
    Check(LRegistry.OpenKey(TDAISettings.Instance.RegistryRoot + '\PermissionsV2', False), 'Global fixture exists');
    LRegistry.WriteString('compile', 'always');
    AcceptPolicy := False;
    Check(TDAIPermissionStore.GetLevel(pcCompile, '') = plAsk, 'Tampered registry does not grant compile access');
    DAIRetryPolicyReview;
    AcceptPolicy := True;
    Check(TDAIPermissionStore.GetLevel(pcCompile, '') = plAlways, 'Explicit global confirmation activates reviewed values');
    TDAIPermissionStore.SetLevel(pcCompile, '', plAsk);
  finally
    LRegistry.Free;
  end;
end;

procedure TestWindowsProof;
var
  LRegistry, LLegacy: TRegistry;
  LBefore, LAfter: TRegKeyInfo;
  LScope, LKey, LProject, LRoot, LOriginal, LDateKey, LProof, LToday: string;
begin
  LRoot := TDAISettings.Instance.RegistryRoot;
  LScope := 'Fixture ' + LRoot;
  DAISealPolicy(LRoot, LScope, 'ab' + #0 + 'c');
  Check(DAIPolicyTrusted(LRoot, LScope, 'ab' + #0 + 'c', 'test', False), 'DPAPI roundtrip with embedded NUL');
  Check(not DAIPolicyTrusted(LRoot, LScope, 'ab', 'test', False), 'Embedded NUL cannot shorten the protected content');
  Check(not DAIPolicyTrusted(LRoot, LScope + 'other', 'ab' + #0 + 'c', 'test', False), 'A different scope requires its own approval');
  LRegistry := TRegistry.Create(KEY_READ or KEY_WRITE);
  LKey := 'PolicyProof_' + THashSHA2.GetHashString(LScope);
  LDateKey := 'PolicyLastUsed_' + THashSHA2.GetHashString(LScope);
  LToday := FormatDateTime('yyyy-mm-dd', Date);
  try
    LRegistry.RootKey := HKEY_CURRENT_USER;
    Check(LRegistry.OpenKey(LRoot, False), 'open temporary trust root');
    LProof := LRegistry.ReadString(LKey);
    Check(LRegistry.ReadString(LDateKey) = LToday, 'Proof has a local ISO date');
    Check(LRegistry.DeleteValue(LDateKey), 'Simulate an older proof without a usage date');
    Check(DAIPolicyTrusted(LRoot, LScope, 'ab' + #0 + 'c', 'test', False), 'Existing proof stays valid');
    Check(LRegistry.ReadString(LDateKey) = LToday, 'Successful verification fills missing date');
    LRegistry.WriteString(LDateKey, '2000-01-01');
    Check(not DAIPolicyTrusted(LRoot, LScope, 'other', 'test', False), 'Modified content cannot refresh usage');
    Check(LRegistry.ReadString(LDateKey) = '2000-01-01', 'Rejected content preserves date');
    Check(DAIPolicyTrusted(LRoot, LScope, 'ab' + #0 + 'c', 'test', False), 'Old date does not expire proof');
    Check(LRegistry.ReadString(LDateKey) = LToday, 'First use of the day advances date');
    Check(LRegistry.ReadString(LKey) = LProof, 'Date update preserves proof bytes');
    Check(LRegistry.GetKeyInfo(LBefore), 'Read key timestamp before repeat verification');
    Sleep(30);
    Check(DAIPolicyTrusted(LRoot, LScope, 'ab' + #0 + 'c', 'test', False), 'Repeat verification succeeds');
    Check(LRegistry.GetKeyInfo(LAfter), 'Read key timestamp after repeat verification');
    Check(CompareFileTime(LBefore.FileTime, LAfter.FileTime) = 0, 'No registry write for same-day use');
    LRegistry.WriteInteger(LDateKey, 123);
    Check(DAIPolicyTrusted(LRoot, LScope, 'ab' + #0 + 'c', 'test', False), 'Malformed metadata cannot revoke trust');
    Check(LRegistry.ReadString(LDateKey) = LToday, 'Invalid date type repaired');
    LRegistry.WriteString(LDateKey, '2000-01-01');
    LRegistry.WriteString(LKey, 'invalid');
    Check(not DAIPolicyTrusted(LRoot, LScope, 'ab' + #0 + 'c', 'test', False), 'Broken DPAPI data cannot be trusted');
    Check(LRegistry.ReadString(LDateKey) = '2000-01-01', 'Broken proof cannot refresh usage');
    Check(LRegistry.DeleteValue(LKey), 'Remove proof only');
    LRegistry.WriteString(LDateKey, LToday);
    Check(not DAIPolicyTrusted(LRoot, LScope, 'ab' + #0 + 'c', 'test', False), 'A date alone grants nothing');
  finally
    LRegistry.Free;
  end;

  // Map both Delphi versions and their shared DAI root into one throwaway registry hive.
  LRegistry := TRegistry.Create(KEY_ALL_ACCESS);
  try
    LRegistry.RootKey := HKEY_CURRENT_USER;
    Check(LRegistry.OpenKey(LRoot + '\Sandbox', True), 'create isolated profile');
    Check(RegOverridePredefKey(HKEY_CURRENT_USER, LRegistry.CurrentKey) = ERROR_SUCCESS, 'redirect HKCU in the test process');
    try
      TDAISettings.Instance.IsolatedHive := True;
      LOriginal := 'Software\Embarcadero\BDS\22.0\DAI';
      TDAISettings.Instance.RegistryRoot := LOriginal;
      LLegacy := TRegistry.Create(KEY_WRITE);
      try
        LLegacy.RootKey := HKEY_CURRENT_USER;
        Check(LLegacy.OpenKey(LOriginal + '\PermissionsV2', True), 'create old profile');
        LLegacy.WriteString('compile', 'always');
      finally
        LLegacy.Free;
      end;
      AcceptPolicy := False;
      Check(TDAIPermissionStore.GetLevel(pcCompile, '') = plAsk, 'Legacy BDS profile requires confirmation');
      AcceptPolicy := True;
      DAIRetryPolicyReview;
      Check(TDAIPermissionStore.GetLevel(pcCompile, '') = plAlways, 'Approved old profile becomes global');
      AcceptPolicy := False;
      TDAISettings.Instance.RegistryRoot := 'Software\Embarcadero\OtherBDS\37.0\DAI';
      Check(TDAIPermissionStore.GetLevel(pcCompile, '') = plAlways, 'Other IDE version and profile share global approval');
      LProject := TPath.Combine(FixtureDirectory, 'CrossProfile.dproj');
      TDAIPermissionStore.SetLevel(pcExecute, LProject, plAlways);
      TDAISettings.Instance.RegistryRoot := LOriginal;
      Check(TDAIPermissionStore.GetLevel(pcExecute, LProject) = plAlways, 'Project trust survives IDE switch');
    finally
      TDAISettings.Instance.RegistryRoot := LRoot;
      TDAISettings.Instance.IsolatedHive := False;
      Check(RegOverridePredefKey(HKEY_CURRENT_USER, 0) = ERROR_SUCCESS, 'restore original registry mapping');
    end;
  finally
    LRegistry.Free;
  end;
end;

procedure CleanupRegistry;
var
  LRegistry: TRegistry;
  LRoot: string;
begin
  LRoot := TDAISettings.Instance.RegistryRoot;
  if not LRoot.StartsWith(CDAIPolicyTestPrefix + '{') then
    raise EInvalidOperation.Create('Unexpected fixture registry path.');
  LRegistry := TRegistry.Create(KEY_READ or KEY_WRITE);
  try
    LRegistry.RootKey := HKEY_CURRENT_USER;
    if LRegistry.KeyExists(LRoot) and not LRegistry.DeleteKey(LRoot) then
      raise EInvalidOperation.Create('Could not remove permission test registry key.');
  finally
    LRegistry.Free;
  end;
end;

var
  LGuid: TGUID;
begin
  try
    CreateGUID(LGuid);
    FixtureDirectory := TPath.Combine(TPath.GetTempPath, 'DAI-PermissionOptions-' + GUIDToString(LGuid));
    TDirectory.CreateDirectory(FixtureDirectory);
    try
      DAIConfirmPolicy := ReviewPolicy;
      AcceptPolicy := True;
      TestInheritanceAndRuntime;
      TestPolicyPreservation;
      TestMalformedAndWriteFailure;
      TestModelAndScope;
      TestRedirectedPolicy;
      TestAccessSummary;
      TestWorkspace;
      TestGroupManager;
      TestPolicyTrust;
      TestWindowsProof;
      Writeln('OK: ', CheckCount, ' permission option checks');
    finally
      CleanupRegistry;
      if TPath.GetFileName(FixtureDirectory).StartsWith('DAI-PermissionOptions-{') then
        TDirectory.Delete(FixtureDirectory, True);
    end;
  except
    on E: Exception do
    begin
      Writeln(E.ClassName, ': ', E.Message);
      ExitCode := 1;
    end;
  end;
end.
