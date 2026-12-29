program TestProjectGroups;

{$APPTYPE CONSOLE}

uses
  System.Classes,
  System.Generics.Collections,
  System.Hash,
  System.IOUtils,
  System.Win.Registry,
  Winapi.Windows,
  System.JSON,
  System.SysUtils,
  ToolsAPI,
  h5u.DAI.OTA.Helpers,
  h5u.DAI.OTA.Projects,
  h5u.DAI.OTA.Permissions,
  h5u.DAI.Permissions.Dialog,
  h5u.DAI.Permissions.Store,
  h5u.DAI.Permissions.Workspace,
  h5u.DAI.Settings,
  h5u.DAI.Types;

type
  TTestEditor = class(TInterfacedObject, IOTAEditor)
    FileName: string;
    Modified: Boolean;
    function GetFileName: string;
    function GetModified: Boolean;
    procedure Show; virtual;
  end;
  TTestSourceEditor = class(TTestEditor, IOTASourceEditor, IOTAEditBuffer)
    ShowCount: Integer;
    procedure Show; override;
    function GetLinesInBuffer: LongInt;
  end;
  TTestEditView = class(TInterfacedObject, IOTAEditView)
  private
    FBuffer: IOTAEditBuffer;
    FCursorPos: TOTAEditPos;
  public
    ScrollCount: Integer;
    constructor Create(const ABuffer: IOTAEditBuffer);
    function GetBuffer: IOTAEditBuffer;
    function GetCursorPos: TOTAEditPos;
    procedure SetCursorPos(const AValue: TOTAEditPos);
    procedure MoveViewToCursor;
    function SameView(const AView: IOTAEditView): Boolean;
  end;
  TTestModule = class(TInterfacedObject, IOTAModule)
  private
    FFileName: string;
  public
    SaveCount, ShowCount: Integer;
    LastShownFile: string;
    ShowCreatesSourceEditor, RaiseShowAbort: Boolean;
    Editors: TArray<IOTAEditor>;
    constructor Create(const AFileName: string);
    function GetFileName: string;
    function GetModuleFileCount: Integer;
    function GetModuleFileEditor(AIndex: Integer): IOTAEditor;
    function Save(AForceSave, AForceSaveAs: Boolean): Boolean;
    function CloseModule(AForceClosed: Boolean): Boolean;
    procedure ShowFileName(const AFileName: string);
  end;
  TTestProject = class(TTestModule, IOTAProject)
    procedure RemoveFile(const AFileName: string);
  end;
  TTestGroup = class(TTestModule, IOTAProjectGroup)
    procedure RemoveProject(const AProject: IOTAProject);
    function GetProjectCount: Integer;
    function GetProject(AIndex: Integer): IOTAProject;
    function GetActiveProject: IOTAProject;
    procedure SetActiveProject(const AProject: IOTAProject);
  end;
  TTestHost = class(TInterfacedObject, IOTAModuleServices, IOTAActionServices, IOTAEditorServices)
  public
    Events: TList<string>;
    CloseCount, OpenCount, OpenFileCount, CreateCount: Integer;
    CloseResult, OpenResult, RegisterOpenedTarget, RaiseCloseAbort, LeaveOpenAfterClose: Boolean;
    EmptyGroupAfterClose, ChangeGroupOnAppend: Boolean;
    LastNewGroup, LastUnnamed: Boolean;
    LastFile: string;
    AllowFileOpen, KeepTopViewOnShow: Boolean;
    TopView: IOTAEditView;
    TestView: TTestEditView;
    LastOwner: IOTAModule;
    LastCreated: TTestProject;
    LastCreatedInterface: IOTAProject;
    constructor Create;
    destructor Destroy; override;
    procedure Reset;
    function GetMainProjectGroup: IOTAProjectGroup;
    function GetActiveProject: IOTAProject;
    function CreateModule(const ACreator: IOTACreator): IOTAModule;
    function CloseAll: Boolean;
    function GetModuleCount: Integer;
    function GetModule(AIndex: Integer): IOTAModule;
    function OpenFile(const AFileName: string): Boolean;
    function GetTopView: IOTAEditView;
    function OpenProject(const AFileName: string; ANewProjectGroup: Boolean): Boolean;
  end;

var
  CheckCount: Integer;
  FixtureRoot: string;
  Host: TTestHost;
  HostInterface: IInterface;

procedure Check(const ACondition: Boolean; const ADescription: string);
begin
  Inc(CheckCount);
  if not ACondition then
    raise Exception.Create('FAIL: ' + ADescription);
end;

function JsonBoolean(const AObject: TJSONObject; const AName: string): Boolean;
var LValue: TJSONValue;
begin
  LValue := AObject.GetValue(AName);
  if not (LValue is TJSONBool) then
    raise Exception.Create('Missing Boolean result: ' + AName);
  Result := TJSONBool(LValue).AsBoolean;
end;

procedure AddProject(const AProject: IOTAProject);
begin
  TDAIOTA.TestProjects := TDAIOTA.TestProjects + [AProject];
  TDAIOTA.TestModules := TDAIOTA.TestModules + [AProject as IOTAModule];
  TDAIOTA.TestActiveProject := AProject;
end;

constructor TTestModule.Create(const AFileName: string);
begin inherited Create; FFileName := AFileName; end;
function TTestEditor.GetFileName: string;
begin Result := FileName; end;
function TTestEditor.GetModified: Boolean;
begin Result := Modified; end;
procedure TTestEditor.Show;
begin
  raise Exception.Create('Unexpected native display of a non-source editor');
end;
procedure TTestSourceEditor.Show;
begin
  Check(TDAIOTA.DispatchDepth > 0, 'Source display stays on IDE thread');
  Inc(ShowCount);
  if Host.KeepTopViewOnShow then
    Exit;
  if Assigned(Host.TopView) and (Host.TopView.Buffer = (Self as IOTAEditBuffer)) then
    Exit;
  Host.TestView := TTestEditView.Create(Self as IOTAEditBuffer);
  Host.TopView := Host.TestView;
end;
function TTestSourceEditor.GetLinesInBuffer: LongInt;
begin
  Check(TDAIOTA.DispatchDepth > 0, 'Source line lookup stays on IDE thread');
  Result := 3;
end;
constructor TTestEditView.Create(const ABuffer: IOTAEditBuffer);
begin
  inherited Create;
  FBuffer := ABuffer;
  FCursorPos.Line := 1;
  FCursorPos.Col := 1;
end;
function TTestEditView.GetBuffer: IOTAEditBuffer;
begin Result := FBuffer; end;
function TTestEditView.GetCursorPos: TOTAEditPos;
begin Result := FCursorPos; end;
procedure TTestEditView.SetCursorPos(const AValue: TOTAEditPos);
begin
  Check(TDAIOTA.DispatchDepth > 0, 'Caret movement stays on IDE thread');
  FCursorPos := AValue;
end;
procedure TTestEditView.MoveViewToCursor;
begin
  Check(TDAIOTA.DispatchDepth > 0, 'Caret scrolling stays on IDE thread');
  Inc(ScrollCount);
end;
function TTestEditView.SameView(const AView: IOTAEditView): Boolean;
begin
  Result := AView = (Self as IOTAEditView);
end;
function TTestModule.GetFileName: string;
begin Result := FFileName; end;
function TTestModule.GetModuleFileCount: Integer;
begin Result := Length(Editors); end;
function TTestModule.GetModuleFileEditor(AIndex: Integer): IOTAEditor;
begin Result := Editors[AIndex]; end;
function TTestModule.Save(AForceSave, AForceSaveAs: Boolean): Boolean;
begin
  Check(TDAIOTA.DispatchDepth > 0, 'Save stays on IDE thread');
  Inc(SaveCount);
  Host.Events.Add('save');
  Result := True;
end;
function TTestModule.CloseModule(AForceClosed: Boolean): Boolean;
begin raise Exception.Create('Unexpected individual module close'); end;
procedure TTestModule.ShowFileName(const AFileName: string);
var
  LEditor: TTestSourceEditor;
begin
  Check(TDAIOTA.DispatchDepth > 0, 'ShowFilename stays on IDE thread');
  Inc(ShowCount);
  LastShownFile := AFileName;
  Host.Events.Add('show');
  if RaiseShowAbort then
    raise EAbort.Create('Synthetic native source display cancellation');
  if ShowCreatesSourceEditor then
  begin
    LEditor := TTestSourceEditor.Create;
    LEditor.FileName := AFileName;
    Editors := Editors + [LEditor as IOTAEditor];
  end;
end;
procedure TTestProject.RemoveFile(const AFileName: string);
begin raise Exception.Create('Unexpected project file removal'); end;
procedure TTestGroup.RemoveProject(const AProject: IOTAProject);
begin raise Exception.Create('Unexpected project removal'); end;
function TTestGroup.GetProjectCount: Integer;
begin Result := Length(TDAIOTA.TestProjects); end;
function TTestGroup.GetProject(AIndex: Integer): IOTAProject;
begin Result := TDAIOTA.TestProjects[AIndex]; end;
function TTestGroup.GetActiveProject: IOTAProject;
begin Result := TDAIOTA.TestActiveProject; end;
procedure TTestGroup.SetActiveProject(const AProject: IOTAProject);
begin TDAIOTA.TestActiveProject := AProject; end;

constructor TTestHost.Create;
begin
  inherited Create;
  Events := TList<string>.Create;
  Reset;
end;
destructor TTestHost.Destroy;
begin Events.Free; inherited; end;
procedure TTestHost.Reset;
begin
  LastCreatedInterface := nil;
  LastCreated := nil;
  LastOwner := nil;
  TDAIOTA.TestActiveProject := nil;
  TDAIOTA.TestGroup := nil;
  TDAIOTA.TestProjects := nil;
  TDAIOTA.TestModules := nil;
  TDAIOTA.TestReadOnlyFile := '';
  CloseCount := 0;
  OpenCount := 0;
  OpenFileCount := 0;
  CreateCount := 0;
  LastFile := '';
  LastNewGroup := False;
  LastUnnamed := False;
  CloseResult := True;
  OpenResult := True;
  RegisterOpenedTarget := True;
  RaiseCloseAbort := False;
  LeaveOpenAfterClose := False;
  EmptyGroupAfterClose := False;
  ChangeGroupOnAppend := False;
  AllowFileOpen := False;
  KeepTopViewOnShow := False;
  TopView := nil;
  TestView := nil;
  Events.Clear;
end;
function TTestHost.GetMainProjectGroup: IOTAProjectGroup;
begin Result := TDAIOTA.TestGroup; end;
function TTestHost.GetActiveProject: IOTAProject;
begin Result := TDAIOTA.TestActiveProject; end;
function TTestHost.GetModuleCount: Integer;
begin Result := Length(TDAIOTA.TestModules); end;
function TTestHost.GetModule(AIndex: Integer): IOTAModule;
begin Result := TDAIOTA.TestModules[AIndex]; end;
function TTestHost.CloseAll: Boolean;
begin
  Check(TDAIOTA.DispatchDepth > 0, 'CloseAll stays on IDE thread');
  Inc(CloseCount);
  Events.Add('close');
  if RaiseCloseAbort then
    raise EAbort.Create('Synthetic native save cancellation');
  Result := CloseResult;
  if Result and not LeaveOpenAfterClose then
  begin
    TDAIOTA.TestModules := nil;
    TDAIOTA.TestProjects := nil;
    TDAIOTA.TestGroup := nil;
    TDAIOTA.TestActiveProject := nil;
    if EmptyGroupAfterClose then
    begin
      TDAIOTA.TestGroup := TTestGroup.Create(TPath.Combine(FixtureRoot, 'FreshEmpty.groupproj'));
      TDAIOTA.TestModules := [TDAIOTA.TestGroup as IOTAModule];
    end;
  end;
end;
function TTestHost.OpenFile(const AFileName: string): Boolean;
var
  LEditor: TTestSourceEditor;
  LModule: TTestModule;
begin
  Check(TDAIOTA.DispatchDepth > 0, 'OpenFile stays on IDE thread');
  Inc(OpenFileCount);
  if not AllowFileOpen then
    raise Exception.Create('Project opening must never use OpenFile');
  LModule := TTestModule.Create(AFileName);
  LEditor := TTestSourceEditor.Create;
  LEditor.FileName := AFileName;
  LModule.Editors := [LEditor as IOTAEditor];
  TDAIOTA.TestModules := TDAIOTA.TestModules + [LModule as IOTAModule];
  Result := True;
end;
function TTestHost.GetTopView: IOTAEditView;
begin
  Check(TDAIOTA.DispatchDepth > 0, 'Top view lookup stays on IDE thread');
  Result := TopView;
end;
function TTestHost.OpenProject(const AFileName: string; ANewProjectGroup: Boolean): Boolean;
var LExtension: string;
begin
  Check(TDAIOTA.DispatchDepth > 0, 'OpenProject stays on IDE thread');
  Inc(OpenCount);
  Events.Add('open');
  LastFile := AFileName;
  LastNewGroup := ANewProjectGroup;
  Result := OpenResult;
  if not Result or not RegisterOpenedTarget then Exit;
  LExtension := LowerCase(TPath.GetExtension(AFileName));
  if (LExtension = '.groupproj') or (LExtension = '.bdsgroup') or (LExtension = '.bpg') then
  begin
    TDAIOTA.TestGroup := TTestGroup.Create(AFileName);
    TDAIOTA.TestModules := [TDAIOTA.TestGroup as IOTAModule];
  end
  else
  begin
    if ChangeGroupOnAppend and not ANewProjectGroup then
      TDAIOTA.TestGroup := TTestGroup.Create(TPath.Combine(FixtureRoot, 'Unexpected.groupproj'));
    AddProject(TTestProject.Create(AFileName));
  end;
end;
function TTestHost.CreateModule(const ACreator: IOTACreator): IOTAModule;
begin
  Check(TDAIOTA.DispatchDepth > 0, 'CreateModule stays on IDE thread');
  Inc(CreateCount);
  Events.Add('create');
  LastOwner := ACreator.GetOwner;
  LastUnnamed := ACreator.GetUnnamed;
  LastFile := ACreator.GetFileName;
  LastCreated := TTestProject.Create(LastFile);
  LastCreatedInterface := LastCreated;
  AddProject(LastCreatedInterface);
  Result := LastCreatedInterface;
end;

procedure ExistingWorkspace(const AWithGroup: Boolean = True);
begin
  Host.Reset;
  if AWithGroup then
  begin
    TDAIOTA.TestGroup := TTestGroup.Create(TPath.Combine(FixtureRoot, 'Existing.groupproj'));
    TDAIOTA.TestModules := [TDAIOTA.TestGroup as IOTAModule];
  end;
  AddProject(TTestProject.Create(TPath.Combine(FixtureRoot, 'Existing.dpr')));
end;

procedure OpenProjects;
var
  LExtension: string;
  LResult: TJSONObject;
  LOriginalGroup: IOTAProjectGroup;
begin
  for LExtension in ['.dpr', '.dpk', '.dproj'] do
  begin
    ExistingWorkspace;
    LOriginalGroup := TDAIOTA.TestGroup;
    LResult := TDAIProjectService.OpenProject(TPath.Combine(FixtureRoot, 'Target' + LExtension));
    try
      Check(JsonBoolean(LResult, 'opened'), LExtension + ' is reported opened');
      Check(not JsonBoolean(LResult, 'already_open'), LExtension + ' target was new');
      Check((Host.OpenCount = 1) and (Host.OpenFileCount = 0), LExtension + ' uses native project action');
      Check(not Host.LastNewGroup, LExtension + ' defaults to append');
      Check(Host.CloseCount = 0, LExtension + ' does not close workspace by default');
      Check(TDAIOTA.TestGroup = LOriginalGroup, LExtension + ' retains original group');
      Check(Length(TDAIOTA.TestProjects) = 2, LExtension + ' retains existing project');
    finally LResult.Free; end;
  end;

  ExistingWorkspace;
  LResult := TDAIProjectService.OpenProject(TPath.Combine(FixtureRoot, 'Existing.dpr'));
  try
    Check(JsonBoolean(LResult, 'already_open'), 'default already-open request is idempotent');
    Check((Host.OpenCount = 0) and (Host.CloseCount = 0), 'already-open default does not change workspace');
  finally LResult.Free; end;

  ExistingWorkspace;
  LResult := TDAIProjectService.OpenProject(TPath.Combine(FixtureRoot, 'Target.dpr'), True);
  try
    Check(JsonBoolean(LResult, 'opened'), 'explicit replacement opens target');
    Check((Host.CloseCount = 1) and (Host.OpenCount = 1), 'replacement closes before opening');
    Check(Host.LastNewGroup, 'explicit replacement requests a new group');
    Check((Host.Events[0] = 'close') and (Host.Events[1] = 'open'), 'close precedes native open');
    Check(Length(TDAIOTA.TestProjects) = 1, 'replacement does not retain old project');
  finally LResult.Free; end;

  ExistingWorkspace;
  LResult := TDAIProjectService.OpenProject(TPath.Combine(FixtureRoot, 'Existing.dpr'), True);
  try
    Check(JsonBoolean(LResult, 'opened'), 'already-open replacement reopens target');
    Check((Host.CloseCount = 1) and (Host.OpenCount = 1), 'close_others is honored for an already-open target');
    Check(Length(TDAIOTA.TestProjects) = 1, 'already-open replacement clears other projects');
  finally LResult.Free; end;

  for LExtension in ['.groupproj', '.bdsgroup', '.bpg'] do
  begin
    ExistingWorkspace;
    LResult := TDAIProjectService.OpenProject(TPath.Combine(FixtureRoot, 'Target' + LExtension));
    try
      Check(JsonBoolean(LResult, 'opened'), LExtension + ' group is reported opened');
      Check((Host.CloseCount = 1) and (Host.OpenCount = 1), LExtension + ' inherently replaces workspace');
      Check(Host.LastNewGroup, LExtension + ' uses new group flag');
      Check(TDAIOTA.SameFile(TDAIOTA.TestGroup.FileName, Host.LastFile), LExtension + ' verifies target group');
    finally LResult.Free; end;
  end;
end;

procedure CancelAndValidateOpen;
var
  LCancelled, LFailed: Boolean;
  LResult: TJSONObject;
  LExtension: string;
begin
  for LExtension in ['.dpr', '.groupproj'] do
  begin
    ExistingWorkspace;
    Host.CloseResult := False;
    LCancelled := False;
    try
      LResult := TDAIProjectService.OpenProject(TPath.Combine(FixtureRoot, 'Target' + LExtension), True);
      LResult.Free;
    except on E: EAbort do LCancelled := True; end;
    Check(LCancelled, LExtension + ' false CloseAll is cancellation');
    Check((Host.OpenCount = 0) and (Host.CreateCount = 0), LExtension + ' cancelled close never opens target');
    Check(Length(TDAIOTA.TestProjects) = 1, LExtension + ' cancellation preserves fixture workspace');
  end;

  ExistingWorkspace;
  Host.RaiseCloseAbort := True;
  LCancelled := False;
  try
    LResult := TDAIProjectService.OpenProject(TPath.Combine(FixtureRoot, 'Target.dpr'), True);
    LResult.Free;
  except on E: EAbort do LCancelled := True; end;
  Check(LCancelled and (Host.OpenCount = 0), 'native EAbort propagates before opening');

  ExistingWorkspace;
  Host.LeaveOpenAfterClose := True;
  LFailed := False;
  try
    LResult := TDAIProjectService.OpenProject(TPath.Combine(FixtureRoot, 'Target.dpr'), True);
    LResult.Free;
  except on E: EInvalidOperation do LFailed := True; end;
  Check(LFailed and (Host.OpenCount = 0), 'reported close success with remaining workspace stops replacement');

  for LExtension in ['.txt', '.pas', '.missing'] do
  begin
    ExistingWorkspace;
    LFailed := False;
    try
      LResult := TDAIProjectService.OpenProject(TPath.Combine(FixtureRoot, 'Target' + LExtension), True);
      LResult.Free;
    except on E: Exception do LFailed := (E is EArgumentException) or (E is EDAIFileNotFound); end;
    Check(LFailed, LExtension + ' rejects unsupported or missing target');
    Check((Host.CloseCount = 0) and (Host.OpenCount = 0), LExtension + ' validates before closing workspace');
  end;

  ExistingWorkspace(False);
  LFailed := False;
  try
    LResult := TDAIProjectService.OpenProject(TPath.Combine(FixtureRoot, 'Target.dpr'));
    LResult.Free;
  except on E: EInvalidOperation do LFailed := True; end;
  Check(LFailed and (Host.CloseCount = 0) and (Host.OpenCount = 0), 'true unbound project is protected during append');

  ExistingWorkspace;
  Host.OpenResult := False;
  LResult := TDAIProjectService.OpenProject(TPath.Combine(FixtureRoot, 'Target.dpr'));
  try Check(not JsonBoolean(LResult, 'opened'), 'native open false is not reported as success'); finally LResult.Free; end;

  ExistingWorkspace;
  Host.RegisterOpenedTarget := False;
  LResult := TDAIProjectService.OpenProject(TPath.Combine(FixtureRoot, 'Target.dpr'));
  try Check(not JsonBoolean(LResult, 'opened'), 'native true without loaded target is not reported as success'); finally LResult.Free; end;

  ExistingWorkspace;
  Host.ChangeGroupOnAppend := True;
  LFailed := False;
  try
    LResult := TDAIProjectService.OpenProject(TPath.Combine(FixtureRoot, 'Target.dpr'));
    LResult.Free;
  except on E: EInvalidOperation do LFailed := True; end;
  Check(LFailed, 'unexpected group switch during append is reported');
end;

procedure CreateProjects;
var
  LDirectory: string;
  LResult: TJSONObject;
  LOriginalGroup: IOTAProjectGroup;
  LFailed: Boolean;
  LModule: TTestModule;
  LEditor: TTestEditor;
begin
  ExistingWorkspace;
  LOriginalGroup := TDAIOTA.TestGroup;
  LDirectory := TPath.Combine(FixtureRoot, 'Unsaved');
  LResult := TDAIProjectService.CreateProject('NewUnsaved', LDirectory, 'console', False);
  try
    Check(JsonBoolean(LResult, 'created') and not JsonBoolean(LResult, 'saved'), 'save=false creates an unsaved IDE project');
    Check((Host.LastOwner as IOTAProjectGroup) = LOriginalGroup, 'new project is owned by current group');
    Check(Host.LastUnnamed and (Host.LastCreated.SaveCount = 0), 'save=false retains unnamed creator and never saves');
    Check((Host.CloseCount = 0) and (Host.CreateCount = 1), 'create defaults to append');
    Check(Length(TDAIOTA.TestProjects) = 2, 'create preserves original project');
    Check(not TDirectory.Exists(LDirectory), 'save=false does not create target directory');
  finally LResult.Free; end;

  ExistingWorkspace;
  LDirectory := TPath.Combine(FixtureRoot, 'Saved');
  LResult := TDAIProjectService.CreateProject('NewSaved', LDirectory, 'console');
  try
    Check(JsonBoolean(LResult, 'saved'), 'default save remains true');
    Check(not Host.LastUnnamed and (Host.LastCreated.SaveCount = 1), 'saved creator keeps native save behavior');
    Check(TDirectory.Exists(LDirectory), 'save=true creates target directory');
    Check(Host.CloseCount = 0, 'default saved creation keeps current workspace');
  finally LResult.Free; end;

  ExistingWorkspace;
  LResult := TDAIProjectService.CreateProject('NewReplacement', TPath.Combine(FixtureRoot, 'Replacement'), 'console', False, True);
  try
    Check(JsonBoolean(LResult, 'created'), 'close_others creation succeeds');
    Check((Host.CloseCount = 1) and (Host.CreateCount = 1), 'close_others creation closes workspace first');
    Check(Host.LastOwner = nil, 'creator does not retain closed group as owner');
    Check((Host.Events[0] = 'close') and (Host.Events[1] = 'create'), 'close precedes module creation');
    Check(Length(TDAIOTA.TestProjects) = 1, 'replacement creation leaves only new project');
  finally LResult.Free; end;

  ExistingWorkspace;
  Host.CloseResult := False;
  LDirectory := TPath.Combine(FixtureRoot, 'Cancelled');
  LFailed := False;
  try
    LResult := TDAIProjectService.CreateProject('NewCancelled', LDirectory, 'console', True, True);
    LResult.Free;
  except on E: EAbort do LFailed := True; end;
  Check(LFailed and (Host.CreateCount = 0), 'cancelled close never creates project');
  Check(not TDirectory.Exists(LDirectory), 'cancelled close creates no target directory');

  ExistingWorkspace;
  Host.RaiseCloseAbort := True;
  LFailed := False;
  try
    LResult := TDAIProjectService.CreateProject('NativeAbort', FixtureRoot, 'console', False, True);
    LResult.Free;
  except on E: EAbort do LFailed := True; end;
  Check(LFailed and (Host.CreateCount = 0), 'native close EAbort prevents creation');

  ExistingWorkspace;
  Host.LeaveOpenAfterClose := True;
  LFailed := False;
  try
    LResult := TDAIProjectService.CreateProject('NotClosed', FixtureRoot, 'console', False, True);
    LResult.Free;
  except on E: EInvalidOperation do LFailed := True; end;
  Check(LFailed and (Host.CreateCount = 0), 'remaining projects after CloseAll prevent creation');

  ExistingWorkspace;
  Host.EmptyGroupAfterClose := True;
  LOriginalGroup := TDAIOTA.TestGroup;
  LResult := TDAIProjectService.CreateProject('FreshOwner', FixtureRoot, 'console', False, True);
  try
    Check(JsonBoolean(LResult, 'created'), 'empty implicit group after closing allows creation');
    Check((Host.LastOwner as IOTAProjectGroup) = TDAIOTA.TestGroup, 'creator uses newly fetched empty group');
    Check((Host.LastOwner as IOTAProjectGroup) <> LOriginalGroup, 'creator does not reuse old closed group');
  finally LResult.Free; end;

  ExistingWorkspace;
  LFailed := False;
  try
    LResult := TDAIProjectService.CreateProject('Existing', FixtureRoot, 'console', True, True);
    LResult.Free;
  except on E: EDAIFileAlreadyExists do LFailed := True; end;
  Check(LFailed and (Host.CloseCount = 0), 'existing project file is rejected before closing');

  ExistingWorkspace;
  AddProject(TTestProject.Create(TPath.Combine(FixtureRoot, 'LoadedOnly.dpr')));
  LFailed := False;
  try
    LResult := TDAIProjectService.CreateProject('LoadedOnly', FixtureRoot, 'console', True, True);
    LResult.Free;
  except on E: EDAIFileAlreadyExists do LFailed := True; end;
  Check(LFailed and (Host.CloseCount = 0), 'existing IDE-only project is rejected before closing');

  ExistingWorkspace;
  LFailed := False;
  try
    LResult := TDAIProjectService.CreateProject('InvalidKind', FixtureRoot, 'unknown', True, True);
    LResult.Free;
  except on E: EArgumentException do LFailed := True; end;
  Check(LFailed and (Host.CloseCount = 0), 'invalid project kind is rejected before closing');

  ExistingWorkspace;
  LFailed := False;
  try
    LResult := TDAIProjectService.CreateProject('Invalid name', FixtureRoot, 'console', True, True);
    LResult.Free;
  except on E: EArgumentException do LFailed := True; end;
  Check(LFailed and (Host.CloseCount = 0), 'invalid project name is rejected before closing');

  ExistingWorkspace(False);
  LFailed := False;
  try
    LResult := TDAIProjectService.CreateProject('UnboundAppend', FixtureRoot, 'console', False);
    LResult.Free;
  except on E: EInvalidOperation do LFailed := True; end;
  Check(LFailed and (Host.CloseCount = 0) and (Host.CreateCount = 0), 'true unbound project is protected during creation');

  ExistingWorkspace;
  TDAIOTA.TestReadOnlyFile := TPath.Combine(FixtureRoot, 'ReadOnlyReference.pas');
  LEditor := TTestEditor.Create;
  LEditor.FileName := TDAIOTA.TestReadOnlyFile;
  LEditor.Modified := True;
  LModule := TTestModule.Create(LEditor.FileName);
  LModule.Editors := [LEditor];
  TDAIOTA.TestModules := TDAIOTA.TestModules + [LModule as IOTAModule];
  LFailed := False;
  try
    LResult := TDAIProjectService.CreateProject('ReadOnlyGuard', FixtureRoot, 'console', False, True);
    LResult.Free;
  except on E: EDAIAccessDenied do LFailed := True; end;
  Check(LFailed and (Host.CloseCount = 0) and (Host.CreateCount = 0), 'modified reference editor blocks CloseAll before save could occur');

  LEditor.Modified := False;
  LResult := TDAIProjectService.CreateProject('UnmodifiedGuard', FixtureRoot, 'console', False, True);
  try
    Check(JsonBoolean(LResult, 'created') and (Host.CloseCount = 1), 'unmodified reference editor does not block workspace close');
  finally LResult.Free; end;
end;

procedure ImplicitGroupProjects;
var
  LResult: TJSONObject;
  LImplicitGroup: IOTAProjectGroup;
begin
  // A normal single project still belongs to the IDE's implicit, unsaved group.
  // This differs from a genuinely unbound package (nil MainProjectGroup).
  ExistingWorkspace;
  TDAIOTA.TestGroup := TTestGroup.Create('');
  TDAIOTA.TestModules[0] := TDAIOTA.TestGroup as IOTAModule;
  LImplicitGroup := TDAIOTA.TestGroup;
  LResult := TDAIProjectService.OpenProject(TPath.Combine(FixtureRoot, 'Target.dpr'));
  try
    Check(JsonBoolean(LResult, 'opened'), 'normal single project accepts another project in its implicit group');
    Check((Host.CloseCount = 0) and not Host.LastNewGroup, 'implicit group append avoids replacement');
    Check((TDAIOTA.TestGroup = LImplicitGroup) and (Length(TDAIOTA.TestProjects) = 2), 'implicit group and original project remain loaded');
  finally LResult.Free; end;
  LResult := TDAIProjectService.CreateProject('ImplicitOwner', FixtureRoot, 'console', False);
  try
    Check(JsonBoolean(LResult, 'created'), 'new project can be created in implicit group');
    Check((Host.LastOwner as IOTAProjectGroup) = LImplicitGroup, 'creator uses implicit group as owner');
    Check((Host.CloseCount = 0) and (Length(TDAIOTA.TestProjects) = 3), 'implicit creation retains all previous projects');
  finally LResult.Free; end;
end;

procedure OpenLoadedProjectSources;
var
  LEditor: TTestEditor;
  LExtension, LFileName: string;
  LFailed: Boolean;
  LOriginalGroup: IOTAProjectGroup;
  LModule: TTestModule;
  LProject: TTestProject;
  LResult: TJSONObject;
begin
  for LExtension in ['.dpr', '.dpk'] do
  begin
    ExistingWorkspace;
    LOriginalGroup := TDAIOTA.TestGroup;
    LFileName := TPath.Combine(FixtureRoot, 'Target' + LExtension);
    LProject := TTestProject.Create(LFileName);
    AddProject(LProject);
    LProject.ShowCreatesSourceEditor := True;
    LResult := TDAIProjectService.OpenFile(LFileName);
    try
      Check(JsonBoolean(LResult, 'opened'), LExtension + ' loaded source uses native module display');
      Check(JsonBoolean(LResult, 'source_editor_available'), LExtension + ' verifies editor availability after native display');
      Check((LProject.ShowCount = 1) and (LProject.LastShownFile = LFileName), LExtension + ' displays the exact loaded source');
      Check((Host.OpenCount = 0) and (Host.OpenFileCount = 0) and (Host.CloseCount = 0) and (Host.CreateCount = 0),
        LExtension + ' source display never opens or replaces a project');
      Check((TDAIOTA.TestGroup = LOriginalGroup) and (Length(TDAIOTA.TestProjects) = 2), LExtension + ' source display preserves the workspace');
      Check(LProject.SaveCount = 0, LExtension + ' source display never saves the project');
    finally LResult.Free; end;
  end;

  ExistingWorkspace;
  LFileName := TPath.Combine(FixtureRoot, 'NotSavedYet.dpr');
  LProject := TTestProject.Create(LFileName);
  AddProject(LProject);
  Check(not TFile.Exists(LFileName), 'unsaved source fixture has no disk file');
  LResult := TDAIProjectService.OpenFile(LFileName);
  try
    Check(JsonBoolean(LResult, 'opened'), 'unsaved loaded source can request native display without disk existence');
    Check(not JsonBoolean(LResult, 'source_editor_available'), 'native show request does not invent a verified text editor');
    Check((LProject.ShowCount = 1) and (LProject.SaveCount = 0), 'unsaved source uses native display without saving');
    Check(not TFile.Exists(LFileName), 'unsaved source display creates no disk file');
  finally LResult.Free; end;

  ExistingWorkspace;
  LFileName := TPath.Combine(FixtureRoot, 'Target.dpk');
  LProject := TTestProject.Create(TPath.Combine(FixtureRoot, 'Target.dproj'));
  LEditor := TTestSourceEditor.Create;
  LEditor.FileName := LFileName;
  LEditor.Modified := True;
  LProject.Editors := [LEditor as IOTAEditor];
  AddProject(LProject);
  LResult := TDAIProjectService.OpenFile(LFileName);
  try
    Check(JsonBoolean(LResult, 'opened') and JsonBoolean(LResult, 'source_editor_available'), 'actual source editor of metadata-named project is accepted');
    Check((LProject.ShowCount = 1) and (LProject.SaveCount = 0) and LEditor.Modified, 'existing modified source editor remains unsaved');
    Check(LProject.Editors[0] = (LEditor as IOTAEditor), 'existing source editor is retained');
  finally LResult.Free; end;

  ExistingWorkspace;
  LProject := TTestProject.Create(TPath.Combine(FixtureRoot, 'Target.dproj'));
  LEditor := TTestEditor.Create;
  LEditor.FileName := TPath.Combine(FixtureRoot, 'Target.dpr');
  LProject.Editors := [LEditor as IOTAEditor];
  AddProject(LProject);
  LFailed := False;
  try
    LResult := TDAIProjectService.OpenFile(LEditor.FileName);
    LResult.Free;
  except on E: EArgumentException do LFailed := True; end;
  Check(LFailed and (LProject.ShowCount = 0), 'matching project metadata and a non-source editor do not invent a DPR');

  ExistingWorkspace;
  LFileName := TPath.Combine(FixtureRoot, 'Target.dpr');
  TDAIOTA.TestModules := TDAIOTA.TestModules + [TTestModule.Create(LFileName) as IOTAModule];
  LFailed := False;
  try
    LResult := TDAIProjectService.OpenFile(LFileName);
    LResult.Free;
  except on E: EArgumentException do LFailed := True; end;
  Check(LFailed and (Host.OpenCount = 0), 'ordinary text module is not treated as a loaded project');

  for LExtension in ['.dpr', '.dpk', '.dproj', '.groupproj', '.bdsgroup', '.bpg'] do
  begin
    ExistingWorkspace;
    LFailed := False;
    try
      LResult := TDAIProjectService.OpenFile(TPath.Combine(FixtureRoot, 'Target' + LExtension));
      LResult.Free;
    except on E: EArgumentException do LFailed := True; end;
    Check(LFailed, LExtension + ' unloaded project or metadata requires project_open');
    Check((Host.OpenCount = 0) and (Host.OpenFileCount = 0) and (Host.CloseCount = 0), LExtension + ' refusal preserves workspace');
  end;

  for LExtension in ['.dproj', '.groupproj', '.bdsgroup', '.bpg'] do
  begin
    ExistingWorkspace;
    LFileName := TPath.Combine(FixtureRoot, 'Target' + LExtension);
    if LExtension = '.dproj' then
    begin
      LProject := TTestProject.Create(LFileName);
      LModule := LProject;
      AddProject(LProject);
    end
    else
    begin
      LModule := TTestGroup.Create(LFileName);
      TDAIOTA.TestModules := TDAIOTA.TestModules + [LModule as IOTAModule];
    end;
    LFailed := False;
    try
      LResult := TDAIProjectService.OpenFile(LFileName);
      LResult.Free;
    except on E: EArgumentException do LFailed := True; end;
    Check(LFailed and (LModule.ShowCount = 0), LExtension + ' loaded metadata cannot be shown as project source');
    Check((Host.OpenCount = 0) and (Host.OpenFileCount = 0) and (LModule.SaveCount = 0), LExtension + ' metadata refusal has no fallback or save');
  end;

  ExistingWorkspace;
  LProject := TTestProject.Create(TPath.Combine(FixtureRoot, 'Target.dpk'));
  LProject.RaiseShowAbort := True;
  AddProject(LProject);
  LFailed := False;
  try
    LResult := TDAIProjectService.OpenFile(LProject.GetFileName);
    LResult.Free;
  except on E: EAbort do LFailed := True; end;
  Check(LFailed and (LProject.ShowCount = 1), 'native source display cancellation propagates');
  Check((Host.OpenCount = 0) and (Host.OpenFileCount = 0) and (LProject.SaveCount = 0), 'native display failure never falls back to project open or save');
end;

procedure GuardEditorAccess;
var
  LName, LPath, LExternal, LWorkspace: string;
  LActivate, LLoaded, LDenied: Boolean;
  LLine: Integer;
  LModule: TTestModule;
  LSource: TTestSourceEditor;
  LResult: TJSONObject;

  procedure PrepareWorkspace;
  begin
    Host.Reset;
    AddProject(TTestProject.Create(TPath.Combine(LWorkspace, 'Existing.dpr')));
    Host.AllowFileOpen := True;
  end;

begin
  LWorkspace := TPath.Combine(FixtureRoot, 'Source');
  TDirectory.CreateDirectory(LWorkspace);
  LExternal := TPath.Combine(FixtureRoot, 'Target.pas');
  for LName in ['Existing.dai.permissions.json', 'Other.DAI.PERMISSIONS.JSON', '.claude.json',
    '.codex\config.toml', '.claude\settings.json', 'mcp.json', '..\Target.pas'] do
  begin
    LPath := TPath.GetFullPath(TPath.Combine(LWorkspace, LName));
    if not SameText(LPath, LExternal) then
    begin
      ForceDirectories(ExtractFileDir(LPath));
      TFile.WriteAllText(LPath, 'synthetic settings');
    end;
    for LLoaded := False to True do
    begin
      PrepareWorkspace;
      LSource := nil;
      LModule := nil;
      if LLoaded then
      begin
        LModule := TTestModule.Create(LPath);
        LSource := TTestSourceEditor.Create;
        LSource.FileName := LPath;
        LModule.Editors := [LSource as IOTAEditor];
        TDAIOTA.TestModules := TDAIOTA.TestModules + [LModule as IOTAModule];
      end;
      for LActivate := False to True do
        for LLine := 0 to 1 do
        begin
          LDenied := False;
          try
            if LActivate then
              LResult := TDAIProjectService.ActivateFile(LPath, LLine)
            else
              LResult := TDAIProjectService.OpenFile(LPath, LLine);
            LResult.Free;
          except
            on E: EDAIAccessDenied do LDenied := True;
          end;
          if LLoaded and SameText(LPath, LExternal) then
            Check(not LDenied, 'a previously loaded external source remains available')
          else
          begin
            Check(LDenied and (Host.OpenFileCount = 0), 'protected and external paths are denied before opening a file');
            if LLoaded then
              Check((LSource.ShowCount = 0) and (LModule.ShowCount = 0), 'an existing config tab is never shown or activated');
          end;
        end;
    end;
  end;
  PrepareWorkspace;
  TDAIOTA.TestReadOnlyFile := LExternal;
  LResult := TDAIProjectService.ActivateFile(LExternal);
  try
    Check(JsonBoolean(LResult, 'opened') and (Host.OpenFileCount = 1), 'read-only references still open from outside the workspace');
  finally
    LResult.Free;
  end;
end;

procedure NavigateSourcePositions;
var
  LEditor, LOtherEditor: TTestSourceEditor;
  LModule: TTestModule;
  LFileName: string;
  LResult: TJSONObject;
  LOriginalText: string;
  LFailed: Boolean;
begin
  ExistingWorkspace;
  Host.AllowFileOpen := True;
  LFileName := TPath.Combine(FixtureRoot, 'Target.pas');
  LOriginalText := TFile.ReadAllText(LFileName);
  LResult := TDAIProjectService.OpenFile(LFileName, 2, 5);
  try
    Check(JsonBoolean(LResult, 'opened'), 'source navigation opens a closed unit');
    Check((Host.OpenFileCount = 1) and (Host.OpenCount = 0), 'closed unit uses the native file action');
    Check((LResult.GetValue<Integer>('line') = 2) and (LResult.GetValue<Integer>('column') = 5), 'returns actual positioned coordinates');
    Check(TDAIOTA.SameFile(Host.TopView.Buffer.FileName, LFileName), 'newly opened unit owns the top editor view');
    Check((Host.TopView.CursorPos.Line = 2) and (Host.TopView.CursorPos.Col = 5) and (Host.TestView.ScrollCount = 1),
      'newly opened unit moves the caret and scrolls to it');
  finally
    LResult.Free;
  end;

  ExistingWorkspace;
  LModule := TTestModule.Create(LFileName);
  LEditor := TTestSourceEditor.Create;
  LEditor.FileName := LFileName;
  LEditor.Modified := True;
  LModule.Editors := [LEditor as IOTAEditor];
  TDAIOTA.TestModules := TDAIOTA.TestModules + [LModule as IOTAModule];
  LResult := TDAIProjectService.ActivateFile(LFileName, 3);
  try
    Check(JsonBoolean(LResult, 'activated'), 'positioned activation reports the loaded unit');
    Check((LResult.GetValue<Integer>('line') = 3) and (LResult.GetValue<Integer>('column') = 1), 'omitted column selects the line start');
    Check((LEditor.ShowCount = 1) and (Host.OpenFileCount = 0), 'already loaded unit uses its existing editor');
    Check((Host.TopView.CursorPos.Line = 3) and (Host.TopView.CursorPos.Col = 1), 'existing buffer moves to the requested line start');
    Check(LEditor.Modified and (LModule.SaveCount = 0), 'activation preserves the dirty buffer');
  finally
    LResult.Free;
  end;

  LFailed := False;
  try
    LResult := TDAIProjectService.ActivateFile(LFileName, 4);
    LResult.Free;
  except
    on E: EArgumentOutOfRangeException do
      LFailed := True;
  end;
  Check(LFailed and (LEditor.ShowCount = 1) and (Host.TopView.CursorPos.Line = 3), 'invalid line preserves the current editor and caret');

  LOtherEditor := TTestSourceEditor.Create;
  LOtherEditor.FileName := TPath.Combine(FixtureRoot, 'Existing.dpr');
  Host.TestView := TTestEditView.Create(LOtherEditor as IOTAEditBuffer);
  Host.TopView := Host.TestView;
  Host.KeepTopViewOnShow := True;
  LFailed := False;
  try
    LResult := TDAIProjectService.ActivateFile(LFileName, 2, 4);
    LResult.Free;
  except
    on E: EInvalidOperation do
      LFailed := True;
  end;
  Check(LFailed, 'navigation rejects an unrelated active view');
  Check((Host.TopView.CursorPos.Line = 1) and (Host.TopView.CursorPos.Col = 1) and (Host.TestView.ScrollCount = 0),
    'navigation does not move the cursor in another unit');
  Check(TFile.ReadAllText(LFileName) = LOriginalText, 'positioned navigation leaves the source file unchanged');
end;

procedure CheckGroupPolicies;
var
  LGroup, LOther, LProject, LPolicy, LBefore, LReference, LSecond: string;
  LRule: TDAIWorkspaceRule;
  LCount: Integer;

  procedure SelectGroup(const AFileName: string);
  begin
    Host.Reset;
    if AFileName <> '' then
    begin
      TDAIOTA.TestGroup := TTestGroup.Create(AFileName);
      TDAIOTA.TestModules := [TDAIOTA.TestGroup as IOTAModule];
    end;
    AddProject(TTestProject.Create(LProject));
    TDAIOTAPermissions.ObserveGroup;
  end;

begin
  LGroup := TPath.Combine(FixtureRoot, 'Example.groupproj');
  LOther := TPath.Combine(FixtureRoot, 'Alternate.groupproj');
  LProject := TPath.Combine(FixtureRoot, 'Example.dproj');
  LSecond := TPath.Combine(FixtureRoot, 'Second.dproj');
  LPolicy := TDAIPermissionStore.ProjectSettingsFileName(LProject);
  Check(not SameText(LPolicy, TDAIPermissionStore.ProjectSettingsFileName(LGroup)), 'group and project with the same basename use separate policies');
  TFile.WriteAllText(LProject, 'test');
  TFile.WriteAllText(LSecond, 'test');
  TFile.WriteAllText(LGroup, LProject);
  TFile.WriteAllText(LOther, LProject);
  TDAIPermissionDialog.GroupRequests := 0;
  TDAIPermissionStore.SetLevel(pcCompile, LGroup, plNever);
  TDAIPermissionStore.SetLevel(pcCompile, LOther, plAlways);
  SelectGroup(LGroup);
  Check(SameText(TDAIOTAPermissions.CurrentOwner, LGroup), 'saved group owns the active permissions');
  Check(not TFile.Exists(LPolicy), 'observing a group does not scatter extra policy files');
  Check(SameText(TDAIWorkspace.FirstGroup(ChangeFileExt(LProject, '.dpr')), LGroup), 'DPR and DPROJ use the same local group reference');
  Check(SameText(TDAIWorkspace.FirstGroup(LProject), LGroup), 'first saved group recorded for a member without a policy');
  AddProject(TTestProject.Create(LSecond));
  TDAIOTAPermissions.ObserveGroup;
  Check(SameText(TDAIOTAPermissions.CurrentOwner, LGroup), 'changing the active project leaves the group scope intact');
  Check(TDAIWorkspace.FirstGroup(LSecond) = '', 'a temporary member is not linked permanently');
  SelectGroup(LOther);
  Check(SameText(TDAIOTAPermissions.CurrentOwner, LOther), 'an open second group temporarily wins');
  Check(SameText(TDAIWorkspace.FirstGroup(LProject), LGroup), 'the second group did not replace the first');
  SelectGroup('');
  Check(SameText(TDAIOTAPermissions.CurrentOwner, LGroup), 'a standalone member follows its first group');
  Check(TDAIPermissionStore.GetLevel(pcCompile, TDAIOTAPermissions.CurrentOwner) = plNever, 'the first group supplied its own actual permissions');
  SelectGroup('ProjectGroup1.groupproj');
  Check(SameText(TDAIOTAPermissions.CurrentOwner, LGroup), 'the implicit IDE group does not supersede a remembered membership');
  Check(TDAIPermissionDialog.GroupRequests = 0, 'there was no conflict during a normal group switch');
  TDAIPermissionStore.SetLevel(pcCompile, LProject, plAlways);
  SelectGroup('');
  Check(SameText(TDAIOTAPermissions.CurrentOwner, LProject), 'standalone project with an own policy takes precedence');
  LBefore := TFile.ReadAllText(LPolicy);
  SelectGroup(LGroup);
  Check(SameText(TDAIOTAPermissions.CurrentOwner, LGroup), 'an open group wins even over an own policy');
  Check(TDAIPermissionDialog.GroupRequests = 0, 'own policy alone does not prompt on opening a group');
  TDAIPermissionDialog.NextGroupDecision := gdKeep;
  TDAIOTAPermissions.ReviewChanges(LGroup);
  Check((TDAIPermissionDialog.GroupRequests = 1) and (TFile.ReadAllText(LPolicy) = LBefore), 'keep leaves all settings unchanged');
  TDAIPermissionDialog.NextGroupDecision := gdIgnore;
  TDAIOTAPermissions.ReviewChanges(LGroup);
  Check(TDAIPermissionDialog.GroupRequests = 2, 'keeping prompted again on the next change');
  Check(TDAIPermissionStore.IgnoresGroup(LProject, LGroup) and not TDAIPermissionStore.IgnoresGroup(LProject, LOther),
    'ignore is persisted per project and group');
  TDAIOTAPermissions.ReviewChanges(LGroup);
  Check((TDAIPermissionDialog.GroupRequests = 2) and (TDAIPermissionStore.GetLevel(pcCompile, LProject) = plAlways),
    'ignore leaves own permissions intact and suppresses repeated checks');
  LRule := TDAIWorkspace.Load(LProject);
  LRule.Directories := '..\Shared';
  TDAIWorkspace.Save(LProject, LRule);
  SelectGroup(LOther);
  TDAIPermissionDialog.NextGroupDecision := gdFollow;
  TDAIOTAPermissions.ReviewChanges(LOther);
  Check(TDAIPermissionDialog.GroupRequests = 3, 'a different group still requires a decision for an own policy');
  Check(not TDAIPermissionStore.OwnPolicy(LProject, LReference) and SameText(LReference, LOther),
    'following replaces the old settings with a group reference');
  Check(not TDAIWorkspace.HasOverride(LProject), 'following removes old project-specific path grants');
  SelectGroup('');
  Check(SameText(TDAIOTAPermissions.CurrentOwner, LOther), 'confirmed group now supplies standalone rights');
  TFile.WriteAllText(LOther, 'unknown');
  Check(SameText(TDAIOTAPermissions.CurrentOwner, LProject), 'unverifiable membership cannot supply group permissions');
  TFile.WriteAllText(LOther, LProject);
  Check(SameText(TDAIOTAPermissions.CurrentOwner, LOther), 'a recovered group can supply rights again');

  // Use a project with no local sidecar for the stale-link choices.
  LProject := LSecond;
  TFile.WriteAllText(LGroup, LSecond);
  TFile.WriteAllText(LOther, LSecond);
  SelectGroup(LGroup);
  SelectGroup('');
  TFile.Delete(LGroup);
  Check(SameText(TDAIOTAPermissions.CurrentOwner, LProject), 'a missing group never grants its rights');
  LCount := TDAIPermissionDialog.GroupRequests;
  TDAIPermissionDialog.NextGroupDecision := gdKeep;
  SelectGroup(LOther);
  TDAIOTAPermissions.ObserveGroup;
  Check((TDAIPermissionDialog.GroupRequests = LCount + 1) and SameText(TDAIPermissionDialog.LastPrevious, LGroup),
    'missing first group is confirmed once, including its previous path');
  Check(SameText(TDAIWorkspace.FirstGroup(LProject), LGroup), 'missing first group was not silently replaced');
  TDAIPermissionDialog.NextGroupDecision := gdIgnore;
  TDAIOTAPermissions.ReviewChanges(LOther);
  TDAIOTAPermissions.ReviewChanges(LOther);
  Check(TDAIPermissionDialog.GroupRequests = LCount + 2, 'ignore also works when the linked group disappeared');
  TFile.WriteAllText(LGroup, LSecond);
  SelectGroup('');
  Check(SameText(TDAIOTAPermissions.CurrentOwner, LGroup), 'ignoring a conflict preserves the original reference if it becomes available again');
  TFile.WriteAllText(LGroup, 'unknown');
  LOther := TPath.Combine(FixtureRoot, 'Third.groupproj');
  TFile.WriteAllText(LOther, LSecond);
  SelectGroup(LOther);
  Check(TDAIPermissionDialog.GroupRequests = LCount + 2, 'an unreadable or offline group is not assumed to be deleted');
  SelectGroup('');
  TFile.WriteAllText(LGroup, 'no members');
  TDAIPermissionDialog.NextGroupDecision := gdFollow;
  SelectGroup(LOther);
  Check(SameText(TDAIWorkspace.FirstGroup(LProject), LOther), 'a confirmed replacement updates the obsolete first group');
  SelectGroup('');
  Check(SameText(TDAIOTAPermissions.CurrentOwner, LOther), 'new linked group also applies when opening individually');
end;

procedure CheckDirectoryConsent;
var
  LProject, LGroup, LDirectory, LMember: string;
  LRule: TDAIWorkspaceRule;
  LBlocked: Boolean;
  LCount: Integer;
begin
  ExistingWorkspace;
  LProject := TPath.Combine(FixtureRoot, 'Target.dproj');
  LDirectory := TPath.Combine(FixtureRoot, 'Unapproved');
  LGroup := TPath.Combine(FixtureRoot, 'Allowed\Test.groupproj');
  TDirectory.CreateDirectory(ExtractFileDir(LGroup));
  LMember := TPath.Combine(FixtureRoot, 'Outside\Subproject.dproj');
  TFile.WriteAllText(LGroup, LMember);
  LRule := Default(TDAIWorkspaceRule);
  LRule.Directories := ExtractFileDir(LGroup);
  TDAIWorkspace.Save('', LRule);
  TDAIPermissionDialog.ExternalRequests := 0;
  TDAIPermissionDialog.AllowOnce := False;
  LBlocked := False;
  try
    TDAIProjectService.OpenProject(LProject, True).Free;
  except
    on EDAIAccessDenied do LBlocked := True;
  end;
  Check(LBlocked and (Host.CloseCount = 0) and (Host.OpenCount = 0), 'declining an external open preserves the whole workspace');
  Check((TDAIPermissionDialog.LastAction = eaOpenProject) and SameText(TDAIPermissionDialog.LastFile, LProject), 'one-time decision uses the actual target');
  TDAIPermissionDialog.AllowOnce := True;
  TDAIProjectService.OpenProject(LProject).Free;
  Check((Host.OpenCount = 1) and not TDAIWorkspace.Contains('', LProject), 'a single approved project open did not change global roots');
  ExistingWorkspace;
  LBlocked := False;
  try
    TDAIProjectService.CreateProject('Outside', LDirectory, 'console', True, True).Free;
  except
    on EDAIAccessDenied do LBlocked := True;
  end;
  Check(LBlocked and (TDAIPermissionDialog.LastAction = eaNewProject) and (Host.CloseCount = 0) and (Host.CreateCount = 0) and
    not TDirectory.Exists(LDirectory), 'declining project creation precedes every modification and workspace close');
  TDAIPermissionDialog.AllowOnce := True;
  TDAIProjectService.CreateProject('Outside', LDirectory, 'console', False).Free;
  Check((Host.CreateCount = 1) and not TDirectory.Exists(LDirectory), 'explicit consent covers the unsaved creator once');
  ExistingWorkspace;
  LBlocked := False;
  try
    TDAIProjectService.OpenProject(LGroup, True).Free;
  except
    on EDAIAccessDenied do LBlocked := True;
  end;
  Check(LBlocked and (TDAIPermissionDialog.LastAction = eaOpenGroup) and TDAIPermissionDialog.LastDetails.Contains(LMember) and
    (Host.CloseCount = 0) and (Host.OpenCount = 0), 'a group in an allowed location cannot silently add an external project');
  TDAIPermissionDialog.ChangeFileDuringPrompt := True;
  TDAIPermissionDialog.AllowOnce := True;
  LBlocked := False;
  try
    TDAIProjectService.OpenProject(LGroup, True).Free;
  except
    on EDAIAccessDenied do LBlocked := True;
  end;
  Check(LBlocked and (Host.CloseCount = 0) and (Host.OpenCount = 0), 'a changed group cannot reuse consent obtained for its original project list');
  LCount := TDAIPermissionDialog.ExternalRequests;
  TDAIOTA.TestReadOnlyFile := LProject;
  LBlocked := False;
  try
    TDAIProjectService.OpenProject(LProject, True).Free;
  except
    on EDAIAccessDenied do LBlocked := True;
  end;
  Check(LBlocked and (LCount = TDAIPermissionDialog.ExternalRequests), 'read-only roots cannot be overridden by one-time consent');
  TDAIOTA.TestReadOnlyFile := '';
  TDAIPermissionDialog.AllowOnce := True;
  ExistingWorkspace(False);
  TDAIOTA.TestActiveProject := TTestProject.Create(TPath.Combine(ExtractFileDir(LGroup), 'Narrow.dproj'));
  LMember := ChangeFileExt(LMember, '.pas');
  TDAIOTAPermissions.RequireUnitLocation(TDAIOTA.ActiveProjectFileName, LMember, True);
  Check((TDAIPermissionDialog.LastAction = eaForm) and TDAIPermissionDialog.LastDetails.Contains(ChangeFileExt(LMember, '.dfm')),
    'form consent includes both Pascal and form file');
  LRule.IncludeDefault := True;
  LRule.Directories := '';
  TDAIWorkspace.Save('', LRule);
end;

var
  ReviewCount: Integer;
  ReviewDetails, ChangeDuringReview: string;
  ReviewAccepted: Boolean;

const
  CWorkspaceSuffix = '\PermissionsV2\Workspace';

procedure WriteWorkspaceFixture(const ARoot, AName, AValue: string);
var
  LRegistry: TRegistry;
begin
  LRegistry := TRegistry.Create(KEY_READ or KEY_WRITE);
  try
    LRegistry.RootKey := HKEY_CURRENT_USER;
    Check(LRegistry.OpenKey(ARoot + CWorkspaceSuffix, True), 'open synthetic workspace registry');
    LRegistry.WriteString(AName, AValue);
  finally
    LRegistry.Free;
  end;
end;

function ReviewWorkspace(const AScope, ADetails: string): Boolean;
begin
  Inc(ReviewCount);
  ReviewDetails := ADetails;
  if ChangeDuringReview <> '' then
    WriteWorkspaceFixture(TDAISettings.Instance.RegistryRoot, 'Global', ChangeDuringReview);
  Result := ReviewAccepted;
end;

procedure CheckWorkspaceReview;
var
  LProfile, LGroup, LOther, LProject, LName, LRule: string;
  LRegistry: TRegistry;
  LDenied: Boolean;
begin
  // Isolate both the shared Windows-user key and the synthetic BDS profile in an empty test hive.
  LProfile := TDAISettings.Instance.RegistryRoot;
  Check(LProfile.StartsWith('Software\DAI\ProjectGroupTests\{'), 'temporary test registry location');
  LRegistry := TRegistry.Create(KEY_ALL_ACCESS);
  try
    LRegistry.RootKey := HKEY_CURRENT_USER;
    Check(LRegistry.OpenKey(LProfile + '\Isolated', True), 'create isolated workspace registry');
    Check(RegOverridePredefKey(HKEY_CURRENT_USER, LRegistry.CurrentKey) = ERROR_SUCCESS, 'override HKCU for this process');
    try
      TDAISettings.Instance.RegistryRoot := 'Software\Embarcadero\BDS\22.0\DAI';
      DAIConfirmPolicy := ReviewWorkspace;
      LProject := TPath.Combine(FixtureRoot, 'Approval.dproj');
      LGroup := TPath.Combine(FixtureRoot, 'Approval.groupproj');
      LOther := TPath.Combine(FixtureRoot, 'Replacement.groupproj');
      LName := 'Group_Scope_' + THashSHA2.GetHashString(LProject.ToUpperInvariant);
      WriteWorkspaceFixture(TDAISettings.Instance.RegistryRoot, LName, LGroup);
      Check(TDAIWorkspace.FirstGroup(LProject) = '', 'declined legacy membership is inactive');
      Check((ReviewCount = 1) and ReviewDetails.Contains(LProject) and ReviewDetails.Contains(LGroup), 'group review names both files');
      TDAIWorkspace.RememberGroup(LProject, LOther);
      LDenied := False;
      try
        TDAIWorkspace.RememberGroup(LProject, LOther, True);
      except
        on EInvalidOperation do
          LDenied := True;
      end;
      Check(LDenied, 'declined membership blocks even an explicit replacement until reviewed');
      DAIRetryPolicyReview;
      ReviewAccepted := True;
      Check(TDAIWorkspace.FirstGroup(LProject) = LGroup, 'approval migrates the original group link');
      WriteWorkspaceFixture(TDAISettings.Instance.RegistryRoot, LName, LOther);
      Check((TDAIWorkspace.FirstGroup(LProject) = LGroup) and (ReviewCount = 2), 'shared verified link has priority over legacy changes');
      LRule := '{"owner":"","parents":0,"default":false,"directories":';
      WriteWorkspaceFixture(TDAISettings.Instance.RegistryRoot, 'Global', LRule + '"C:\\"}');
      Check(Length(TDAIWorkspace.Roots('')) = 0, 'drive-wide access is rejected before review');
      Check(ReviewCount = 2, 'invalid root produces no dialog');
      WriteWorkspaceFixture(TDAISettings.Instance.RegistryRoot, 'Global', LRule + '"C:\\Reviewed"}');
      ChangeDuringReview := LRule + '"C:\\Changed"}';
      Check(Length(TDAIWorkspace.Roots('')) = 0, 'replacement during review invalidates migration');
      Check((ReviewCount = 3) and ReviewDetails.Contains('C:\Reviewed') and not ReviewDetails.Contains('C:\Changed'), 'review shows resolved directories');
      ChangeDuringReview := '';
      Check(TDAIWorkspace.Contains('', 'C:\Changed\Example.dproj') and (ReviewCount = 4), 'replaced rule requires its own approval');
      WriteWorkspaceFixture(TDAISettings.Instance.RegistryRoot, 'Global', LRule + '"C:\\Old"}');
      Check(TDAIWorkspace.Contains('', 'C:\Changed\Example.dproj') and (ReviewCount = 4), 'shared workspace has priority after migration');
      WriteWorkspaceFixture(DAIPolicyRoot(TDAISettings.Instance.RegistryRoot), 'Global', LRule + '"C:\\Edited"}');
      ReviewAccepted := False;
      Check(not TDAIWorkspace.Contains('', 'C:\Edited\Example.dproj'), 'shared rule tampering fails closed');
      LDenied := False;
      try
        TDAIWorkspace.Save('', Default(TDAIWorkspaceRule));
      except
        on EInvalidOperation do
          LDenied := True;
      end;
      Check(LDenied, 'saving another rule cannot sign or replace a declined workspace');
    finally
      DAIConfirmPolicy := nil;
      TDAISettings.Instance.RegistryRoot := LProfile;
      Check(RegOverridePredefKey(HKEY_CURRENT_USER, 0) = ERROR_SUCCESS, 'restore original test root');
    end;
  finally
    LRegistry.Free;
  end;
end;

procedure CreateFixtures;
var
  LGuid: TGUID;
  LFile: string;
begin
  CreateGUID(LGuid);
  FixtureRoot := TPath.Combine(TPath.GetTempPath, 'DAI-ProjectGroupTests-' + GUIDToString(LGuid));
  TDirectory.CreateDirectory(FixtureRoot);
  TDAISettings.Instance.LocalizedProjectsDirectoryHint := FixtureRoot;
  for LFile in ['Existing.dpr', 'Existing.groupproj', 'Target.dpr', 'Target.dpk', 'Target.dproj',
    'Target.groupproj', 'Target.bdsgroup', 'Target.bpg', 'Target.txt', 'Target.pas'] do
    TFile.WriteAllText(TPath.Combine(FixtureRoot, LFile), 'isolated fixture');
end;

begin
  try
    Check(BorlandIDEServices = nil, 'test starts without any IDE host');
    Host := TTestHost.Create;
    HostInterface := Host;
    BorlandIDEServices := HostInterface;
    CreateFixtures;
    try
      OpenProjects;
      CancelAndValidateOpen;
      CreateProjects;
      ImplicitGroupProjects;
      OpenLoadedProjectSources;
      Check(Host.OpenFileCount = 0, 'project suite never uses OpenFile');
      GuardEditorAccess;
      NavigateSourcePositions;
      CheckGroupPolicies;
      CheckDirectoryConsent;
      CheckWorkspaceReview;
      Writeln('OK: ', CheckCount, ' isolated native project-group checks (', SizeOf(Pointer) * 8, '-bit)');
    finally
      Host.Reset;
      BorlandIDEServices := nil;
      HostInterface := nil;
      Host := nil;
      if (FixtureRoot <> '') and TDAIOTA.IsPathWithin(FixtureRoot, TPath.GetTempPath) and
        TPath.GetFileName(FixtureRoot).StartsWith('DAI-ProjectGroupTests-') then
        TDirectory.Delete(FixtureRoot, True);
    end;
  except
    on E: Exception do
    begin
      Writeln(E.ClassName, ': ', E.Message);
      Halt(1);
    end;
  end;
end.
