unit h5u.DAI.OTA.Projects;

{$IF CompilerVersion >= 36.0}  // Delphi 12+
{$TEXTBLOCK CRLF}
{$IFEND}

interface

uses
  System.JSON,
  h5u.DAI.Types;

type
  TDAIProjectOpenProgress = reference to procedure(const APhase: string);

  TDAIProjectService = class sealed
  public
    class function CreateProject(const AName: string; const ADirectory: string; const AKind: string; const ASave: Boolean = True;
      const ACloseOthers: Boolean = False): TJSONObject; static;
    class function ResolveOpenProjectFile(const AFileName: string): string; static;
    class function OpenProject(const AFileName: string; const ACloseOthers: Boolean = False; const AProgress: TDAIProjectOpenProgress = nil): TJSONObject; static;
    class function SaveProject(const AProjectNameOrPath: string): TJSONObject; static;
    class function RemoveProject(const AProjectNameOrPath: string): TJSONObject; static;
    class function CreateUnit(const AProjectNameOrPath: string; const AFileName: string; const ASource: string): TJSONObject; static;
    class function CreateFormUnit(const AProjectNameOrPath: string; const AFileName: string; const AFormName: string; const AAncestorName: string): TJSONObject; static;
    class function OpenFile(const AFileName: string; const ALine: Integer = 0; const AColumn: Integer = 0): TJSONObject; static;
    class function ActivateFile(const AFileName: string; const ALine: Integer = 0; const AColumn: Integer = 0): TJSONObject; static;
    class function CloseFile(const AFileName: string; const AContext: TDAIRequestContext): TJSONObject; static;
    class function RemoveFileFromProject(const AProjectNameOrPath: string; const AFileName: string): TJSONObject; static;
    class function ShowFormAsText(const AFileName: string): TJSONObject; static;
  end;

implementation

uses
  System.Classes,
  System.IOUtils,
  System.SysUtils,
  System.UITypes,
  Vcl.Dialogs,
  ToolsAPI,
  h5u.DAI.Localization,
  h5u.DAI.OTA.Creators,
  h5u.DAI.OTA.Helpers,
  h5u.DAI.OTA.ProjectSummary,
  h5u.DAI.OTA.Permissions,
  h5u.DAI.Permissions.FileGuard,
  h5u.DAI.Permissions.Manager,
  h5u.DAI.Settings;

procedure RequireWritablePath(const AFileName: string);
var
  LExtension, LProjectSidecar: string;
begin
  TDAIOTA.RequireNoReparseWritePath(AFileName);
  if (Trim(AFileName) <> '') and TDAIOTA.IsReadOnlyReferenceFile(AFileName) then
    raise EDAIAccessDenied.CreateFmt('Referenzverzeichnisse sind schreibgeschützt. Die Projektoperation darf diese Datei nicht ändern: %s', [AFileName]);
  LExtension := TPath.GetExtension(AFileName);
  if SameText(LExtension, '.dpr') or SameText(LExtension, '.dpk') then
    LProjectSidecar := ChangeFileExt(AFileName, '.dproj')
  else if SameText(LExtension, '.dproj') then
    LProjectSidecar := AFileName
  else
    Exit;
  // A project save can write these files even when they have no ModuleFileEditor.
  TDAIOTA.RequireNoReparseWritePath(LProjectSidecar);
  TDAIOTA.RequireNoReparseWritePath(LProjectSidecar + '.local');
end;

procedure RequireWritableModuleOnMainThread(const AModule: IOTAModule; const AModifiedOnly: Boolean = False);
var
  LEditor: IOTAEditor;
  LIndex: Integer;
begin
  if not Assigned(AModule) then
    Exit;
  if not AModifiedOnly then
    RequireWritablePath(AModule.FileName);
  for LIndex := 0 to AModule.ModuleFileCount - 1 do
  begin
    LEditor := AModule.ModuleFileEditors[LIndex];
    if Assigned(LEditor) then
      if not AModifiedOnly or LEditor.Modified then
        RequireWritablePath(LEditor.FileName);
  end;
end;

procedure RequireWritableModule(const AModule: IOTAModule);
begin
  TDAIOTA.RunOnMainThread(
    procedure
    begin
      RequireWritableModuleOnMainThread(AModule);
    end);
end;

function ConfirmWorkspaceChangeOnMainThread(const ATitle: string; const AText: string): Boolean;
var
  LButton: TTaskDialogButtonItem;
  LDialog: TTaskDialog;
begin
  LDialog := TTaskDialog.Create(nil);
  try
    LDialog.Caption := 'DAI';
    LDialog.Title := ATitle;
    LDialog.Text := AText;
    LDialog.MainIcon := tdiWarning;
    LDialog.CommonButtons := [];
    LDialog.Flags := [tfAllowDialogCancellation, tfUseCommandLinks];

    LButton := TTaskDialogButtonItem(LDialog.Buttons.Add);
    LButton.Caption := DAIText(
      'Fortfahren',
      'Continue',
      'Continuer',
      '続行');
    LButton.CommandLinkHint := DAIText(
      'Die angeforderte Projektoperation jetzt ausführen.',
      'Perform the requested project operation now.',
      'Exécuter maintenant l’opération demandée sur le projet.',
      '要求されたプロジェクト操作を実行します。');
    LButton.ModalResult := mrYes;

    LButton := TTaskDialogButtonItem(LDialog.Buttons.Add);
    LButton.Caption := DAIText(
      'Abbrechen',
      'Cancel',
      'Annuler',
      'キャンセル');
    LButton.CommandLinkHint := DAIText(
      'Geöffnete Projekte und die Projektgruppe unverändert lassen.',
      'Leave open projects and the project group unchanged.',
      'Conserver les projets ouverts et le groupe de projets inchangés.',
      '開いているプロジェクトとプロジェクトグループを変更しません。');
    LButton.ModalResult := mrCancel;
    LButton.Default := True;

    Result := LDialog.Execute and (LDialog.ModalResult = mrYes);
  finally
    LDialog.Free;
  end;
end;

function ConfirmWorkspaceChange(const ATitle: string; const AText: string): Boolean;
var
  LConfirmed: Boolean;
begin
  LConfirmed := False;
  TDAIOTA.RunOnMainThread(
    procedure
    begin
      LConfirmed := ConfirmWorkspaceChangeOnMainThread(ATitle, AText);
    end);
  Result := LConfirmed;
end;

function TryCloseWorkspaceOnMainThread(const AModuleServices: IOTAModuleServices): Boolean;
var
  LIndex: Integer;
  LGroup: IOTAProjectGroup;
begin
  // Closing may offer to save modified editors. Preserve reference-path guards
  // before invoking any close, and let the IDE handle save/discard/cancel.
  for LIndex := 0 to AModuleServices.ModuleCount - 1 do
    RequireWritableModuleOnMainThread(AModuleServices.Modules[LIndex], True);
  if not AModuleServices.CloseAll then
    Exit(False);
  LGroup := AModuleServices.MainProjectGroup;
  if Assigned(AModuleServices.GetActiveProject) or (Assigned(LGroup) and (LGroup.ProjectCount <> 0)) then
    raise EInvalidOperation.Create('Die bisherige Projektgruppe konnte nicht vollständig geschlossen werden.');
  Result := True;
end;

procedure CloseWorkspaceOnMainThread(const AModuleServices: IOTAModuleServices);
begin
  if not TryCloseWorkspaceOnMainThread(AModuleServices) then
    raise EAbort.Create('Das Schließen der bisherigen Projekte wurde abgebrochen. Die angeforderte Projektoperation wird nicht ausgeführt.');
end;

function ResolveUnitFileName(const AProject: IOTAProject; const AFileName: string): string;
var
  LProjectFileName: string;
begin
  LProjectFileName := TDAIOTA.ProjectFileName(AProject);
  if TPath.IsPathRooted(AFileName) then
    Result := TDAISettings.Instance.ExpandPath(AFileName)
  else
    Result := TPath.GetFullPath(TPath.Combine(TPath.GetDirectoryName(LProjectFileName), AFileName));
  if TPath.GetExtension(Result) = '' then
    Result := Result + '.pas';
  if not SameText(TPath.GetExtension(Result), '.pas') then
    raise EArgumentException.Create('Neue Delphi-Units müssen die Dateiendung .pas verwenden.');
end;

procedure RequireOpenableFile(const AFileName: string);
begin
  DAIRequireToolFileName(AFileName);
  // Check membership before the first OTA open. An open requested by a tool
  // must never turn an arbitrary external file into a writable IDE buffer.
  if not TDAIOTA.IsWorkspaceFile(AFileName) and not TDAIOTA.IsReadOnlyReferenceFile(AFileName) then
    raise EDAIAccessDenied.Create('Die Datei gehört weder zum aktuellen Arbeitsbereich noch zu den freigegebenen Referenzen.');
  DAIRequireToolFile(AFileName);
end;

function OpenSourcePosition(const AFileName: string; const ALine, AColumn: Integer; const AActivate: Boolean): TJSONObject;
var
  LFileName, LExtension: string;
  LProjectSource: Boolean;
  LRequested, LActual: TOTAEditPos;
begin
  if ALine < 1 then
    raise EArgumentOutOfRangeException.Create('Die Zeilennummer muss mindestens 1 sein.');
  if (AColumn < 0) or (AColumn > High(SmallInt)) then
    raise EArgumentOutOfRangeException.CreateFmt('Die Spalte muss zwischen 1 und %d liegen.', [High(SmallInt)]);
  LRequested.Line := ALine;
  if AColumn = 0 then
    LRequested.Col := 1
  else
    LRequested.Col := AColumn;

  LFileName := TDAISettings.Instance.ExpandPath(AFileName);
  RequireOpenableFile(LFileName);
  LExtension := TPath.GetExtension(LFileName);
  LProjectSource := SameText(LExtension, '.dpr') or SameText(LExtension, '.dpk');
  if DAIIsProjectFile(LFileName) and not LProjectSource then
    raise EArgumentException.Create('Projektdateien müssen mit project_open geöffnet werden.');

  TDAIOTA.RunOnMainThread(
    procedure
    var
      LSourceEditor: IOTASourceEditor;
      LEditorServices: IOTAEditorServices;
      LView, LTopView: IOTAEditView;
      LBuffer: IOTAEditBuffer;
      LPrevious: TOTAEditPos;
      LOpenResult: TJSONObject;
    begin
      if not Supports(BorlandIDEServices, IOTAEditorServices, LEditorServices) then
        raise EInvalidOperation.Create('IOTAEditorServices ist nicht verfügbar.');
      LSourceEditor := TDAIOTA.FindSourceEditor(LFileName);
      if not Assigned(LSourceEditor) then
      begin
        if SameText(LExtension, '.dfm') or SameText(LExtension, '.fmx') then
          raise EInvalidOperation.Create('Der Formulartext ist nicht im Editor geöffnet. Verwenden Sie zuerst form_show_as_text.');
        LOpenResult := TDAIProjectService.OpenFile(LFileName);
        LOpenResult.Free;
        LSourceEditor := TDAIOTA.FindSourceEditor(LFileName);
      end;
      if not Assigned(LSourceEditor) then
        raise EInvalidOperation.CreateFmt('Kein Quelleditor für die Datei verfügbar: %s', [LFileName]);
      if ALine > LSourceEditor.GetLinesInBuffer then
        raise EArgumentOutOfRangeException.CreateFmt('Zeile %d liegt außerhalb des aktuellen Editorpuffers.', [ALine]);

      LSourceEditor.Show;
      LView := LEditorServices.TopView;
      if Assigned(LView) then
        LBuffer := LView.Buffer;
      if not Assigned(LBuffer) or not TDAIOTA.SameFile(LBuffer.FileName, LFileName) then
        raise EInvalidOperation.CreateFmt('Der Quelleditor konnte nicht aktiviert werden: %s', [LFileName]);

      LPrevious := LView.CursorPos;
      LView.CursorPos := LRequested;
      LView.MoveViewToCursor;
      LActual := LView.CursorPos;
      if (LActual.Line <> LRequested.Line) or (LActual.Col <> LRequested.Col) then
      begin
        LView.CursorPos := LPrevious;
        LView.MoveViewToCursor;
        raise EInvalidOperation.CreateFmt('Zeile %d, Spalte %d konnte im Quelleditor nicht gesetzt werden.', [ALine, LRequested.Col]);
      end;
      LTopView := LEditorServices.TopView;
      if not Assigned(LTopView) or not LView.SameView(LTopView) then
        raise EInvalidOperation.CreateFmt('Der Quelleditor hat den Fokus gewechselt: %s', [LFileName]);
    end);

  Result := TJSONObject.Create;
  Result.AddPair('file', LFileName);
  if AActivate then
    Result.AddPair('activated', TJSONBool.Create(True))
  else
  begin
    Result.AddPair('opened', TJSONBool.Create(True));
    if LProjectSource then
      Result.AddPair('source_editor_available', TJSONBool.Create(True));
  end;
  Result.AddPair('line', TJSONNumber.Create(LActual.Line));
  Result.AddPair('column', TJSONNumber.Create(LActual.Col));
end;

class function TDAIProjectService.ActivateFile(const AFileName: string; const ALine, AColumn: Integer): TJSONObject;
var
  LFileName: string;
  LModule: IOTAModule;
begin
  if (ALine <> 0) or (AColumn <> 0) then
    Exit(OpenSourcePosition(AFileName, ALine, AColumn, True));
  LFileName := TDAISettings.Instance.ExpandPath(AFileName);
  RequireOpenableFile(LFileName);
  LModule := TDAIOTA.FindModuleByFileName(LFileName);
  if not Assigned(LModule) then
  begin
    if DAIIsProjectFile(LFileName) then
      raise EArgumentException.Create('Projektdateien müssen mit project_open geöffnet werden.');
    Exit(OpenFile(LFileName));
  end;

  TDAIOTA.RunOnMainThread(
    procedure
    begin
      LModule.ShowFileName(LFileName);
    end);

  Result := TJSONObject.Create;
  Result.AddPair('file', LFileName);
  Result.AddPair('activated', TJSONBool.Create(True));
end;

function ModuleForClose(const AModuleServices: IOTAModuleServices; const AFileName: string): IOTAModule;
var
  LGroup: IOTAProjectGroup;
  LProject: IOTAProject;
begin
  // A project file may also have an open source editor. Prefer its project module.
  if DAIIsGroupFile(AFileName) then
  begin
    LGroup := AModuleServices.MainProjectGroup;
    if Assigned(LGroup) and TDAIOTA.SameFile(LGroup.FileName, AFileName) then
      Exit(LGroup);
  end
  else if DAIIsProjectFile(AFileName) then
  begin
    LProject := TDAIOTA.ProjectByNameOrPath(AFileName);
    if Assigned(LProject) then
      Exit(LProject);
  end;
  Result := TDAIOTA.FindModuleByFileName(AFileName);
end;

function GroupOfProject(const AModuleServices: IOTAModuleServices; const AProject: IOTAProject): IOTAProjectGroup;
var
  LGroup: IOTAProjectGroup;
  LIndex: Integer;
begin
  Result := nil;
  LGroup := AModuleServices.MainProjectGroup;
  if Assigned(LGroup) then
    for LIndex := 0 to LGroup.ProjectCount - 1 do
      if LGroup.Projects[LIndex] = AProject then
        Exit(LGroup);
end;

function ProjectRequiresGroupClose(const AGroup: IOTAProjectGroup; const AProjectFile: string): Boolean;
begin
  Result := Assigned(AGroup) and (SavedProjectGroupMembership(AGroup.FileName, AProjectFile) in [sgmMember, sgmUnknown]);
end;

class function TDAIProjectService.CloseFile(const AFileName: string; const AContext: TDAIRequestContext): TJSONObject;
var
  LClosed, LRemoved: Boolean;
  LFileName, LScope: string;
begin
  LFileName := TDAISettings.Instance.ExpandPath(AFileName);
  LClosed := False;
  LRemoved := False;
  LScope := 'module';
  TDAIOTA.RunOnMainThread(
    procedure
    var
      LModuleServices: IOTAModuleServices;
      LModule: IOTAModule;
      LGroup, LGroupModule: IOTAProjectGroup;
      LProject: IOTAProject;
      LCloseWorkspace: Boolean;
      LProjectFile, LOperation: string;
      LContext: TDAIRequestContext;
    begin
      if not Supports(BorlandIDEServices, IOTAModuleServices, LModuleServices) then
        raise EInvalidOperation.Create('Die IDE stellt keine Moduldienste bereit.');
      LModule := ModuleForClose(LModuleServices, LFileName);
      if not Assigned(LModule) then
        raise EArgumentException.Create('Die Datei ist nicht in der IDE geöffnet.');

      LContext := AContext;
      LOperation := 'Datei in der IDE schließen';
      LCloseWorkspace := Supports(LModule, IOTAProjectGroup, LGroupModule);
      if Supports(LModule, IOTAProject, LProject) then
      begin
        LScope := 'project';
        LProjectFile := TDAIOTA.ProjectFileName(LProject);
        LContext.ProjectKey := LProjectFile;
        LOperation := 'Projekt in der IDE schließen';
        LGroup := GroupOfProject(LModuleServices, LProject);
        LCloseWorkspace := ProjectRequiresGroupClose(LGroup, LProjectFile);
      end;
      if LCloseWorkspace then
      begin
        LScope := 'project_group';
        LContext.ProjectKey := '';
        LOperation := 'Projektgruppe in der IDE schließen';
      end;
      if not TDAIPermissionManager.Instance.Authorize(pcProjectWrite, LOperation, LFileName, LContext) then
        raise EAbort.Create('Die Operation wurde durch die DAI-Berechtigungsrichtlinie verweigert.');

      // The IDE can process other actions while the authorization dialog is open.
      if ModuleForClose(LModuleServices, LFileName) <> LModule then
        raise EInvalidOperation.Create('Das zu schließende Modul hat sich während der Anfrage geändert.');
      if Assigned(LProject) and ((GroupOfProject(LModuleServices, LProject) <> LGroup) or
        (ProjectRequiresGroupClose(LGroup, LProjectFile) <> LCloseWorkspace)) then
        raise EInvalidOperation.Create('Die Zugehörigkeit zur Projektgruppe hat sich während der Anfrage geändert.');

      if LCloseWorkspace then
      begin
        if Assigned(LGroupModule) then
          LGroup := LGroupModule;
        if LModuleServices.MainProjectGroup <> LGroup then
          raise EInvalidOperation.Create('Die angegebene Projektgruppe ist nicht die aktuelle Projektgruppe.');
        LClosed := TryCloseWorkspaceOnMainThread(LModuleServices);
      end
      else if Assigned(LGroup) then
      begin
        RequireWritableModuleOnMainThread(LGroup);
        RequireWritableModuleOnMainThread(LProject);
        LGroup.RemoveProject(LProject);
        LRemoved := GroupOfProject(LModuleServices, LProject) <> LGroup;
        LClosed := LRemoved and not Assigned(TDAIOTA.FindModuleByFileName(LFileName));
      end
      else
      begin
        RequireWritableModuleOnMainThread(LModule, True);
        LClosed := LModule.CloseModule(False);
      end;
      if LClosed and Assigned(LProject) then
        TDAIPermissionManager.Instance.ClearProjectSession(LProjectFile);
    end);

  Result := TJSONObject.Create;
  Result.AddPair('file', LFileName);
  Result.AddPair('closed', TJSONBool.Create(LClosed));
  Result.AddPair('closed_entire_module', TJSONBool.Create(LClosed));
  Result.AddPair('scope', LScope);
  Result.AddPair('project_removed_from_group', TJSONBool.Create(LRemoved));
end;

class function TDAIProjectService.CreateFormUnit(const AProjectNameOrPath: string; const AFileName: string; const AFormName: string; const AAncestorName: string): TJSONObject;
var
  LCreatedModule: IOTAModule;
  LFileName: string;
  LModuleServices: IOTAModuleServices;
  LProject: IOTAProject;
  LAncestorName: string;
begin
  LProject := TDAIOTA.ProjectByNameOrPath(AProjectNameOrPath);
  if not Assigned(LProject) then
    raise EArgumentException.Create('Das angegebene Projekt ist nicht geöffnet.');

  RequireWritableModule(LProject);
  LFileName := ResolveUnitFileName(LProject, AFileName);
  RequireWritablePath(LFileName);
  RequireWritablePath(ChangeFileExt(LFileName, '.dfm'));
  if TFile.Exists(LFileName) or TDAIOTA.IsFileOpenInEditor(LFileName) then
    raise EDAIFileAlreadyExists.CreateFmt('Die Datei existiert bereits: %s', [LFileName]);
  if TFile.Exists(ChangeFileExt(LFileName, '.dfm')) or TDAIOTA.IsFormLoadedForFile(LFileName) then
    raise EDAIFileAlreadyExists.CreateFmt('Die Formulardatei existiert bereits: %s', [ChangeFileExt(LFileName, '.dfm')]);
  TDAIOTAPermissions.RequireUnitLocation(TDAIOTA.ProjectFileName(LProject), LFileName, True);

  LAncestorName := Trim(AAncestorName);
  if LAncestorName = '' then
    LAncestorName := 'TForm';

  LCreatedModule := nil;
  TDAIOTA.RunOnMainThread(
    procedure
    begin
      if not Supports(BorlandIDEServices, IOTAModuleServices, LModuleServices) then
        raise EInvalidOperation.Create('IOTAModuleServices ist nicht verfügbar.');
      RequireWritableModuleOnMainThread(LProject);
      RequireWritablePath(LFileName);
      RequireWritablePath(ChangeFileExt(LFileName, '.dfm'));
      LCreatedModule := LModuleServices.CreateModule(
        TDAIModuleCreator.CreateForm(LProject, LFileName, AFormName, LAncestorName, False)
      );
      if Assigned(LCreatedModule) then
      begin
        RequireWritableModuleOnMainThread(LCreatedModule);
        if not LCreatedModule.Save(False, True) then
          raise EInvalidOperation.Create('Die neue Form-Unit konnte nicht gespeichert werden.');
      end;
    end);

  Result := TJSONObject.Create;
  Result.AddPair('file', LFileName);
  Result.AddPair('created', TJSONBool.Create(Assigned(LCreatedModule)));
  Result.AddPair('form_name', AFormName);
  Result.AddPair('ancestor', LAncestorName);
end;

class function TDAIProjectService.CreateProject(const AName: string; const ADirectory: string; const AKind: string; const ASave: Boolean; const ACloseOthers: Boolean): TJSONObject;
var
  LActiveProject: IOTAProject;
  LCreator: TDAIProjectCreator;
  LCreatorInterface: IOTACreator;
  LCreatedModule: IOTAModule;
  LCreatedProject: IOTAProject;
  LDirectory: string;
  LFileName: string;
  LGroup: IOTAProjectGroup;
  LKind: TDAIProjectKind;
  LMainFormFileName: string;
  LMainFormName: string;
  LMainUnitFileName: string;
  LModuleServices: IOTAModuleServices;
  LName: string;
  LGroupFileName: string;
  LProjectFileName: string;
begin
  LName := Trim(AName);
  if LName = '' then
    raise EArgumentException.Create('Ein Projektname ist erforderlich.');
  if (TPath.GetFileName(LName) <> LName) or not IsValidIdent(LName) then
    raise EArgumentException.Create('Der Projektname muss ein gültiger Delphi-Bezeichner ohne Pfadangabe sein.');

  LDirectory := TDAISettings.Instance.ExpandPath(ADirectory);
  if LDirectory = '' then
    raise EArgumentException.Create('Ein Projektverzeichnis ist erforderlich.');

  LFileName := TPath.Combine(LDirectory, LName + '.dpr');
  // The target is protected even for an unsaved creator, before any confirmation or IDE mutation.
  RequireWritablePath(LFileName);
  LGroup := TDAIOTA.MainProjectGroup;
  if not ACloseOthers then
    RequireWritableModule(LGroup);
  LActiveProject := TDAIOTA.ActiveProject;
  if not ACloseOthers and Assigned(LActiveProject) and not Assigned(LGroup) then
    raise EInvalidOperation.Create(
      'Ein ungebundenes Projekt ohne Projektgruppe ist geöffnet. Die IDE kann es nicht sicher in eine Gruppe übernehmen. ' +
      'Das Projekt bleibt geöffnet; zum bewussten Wechsel close_others=true verwenden.'
    );

  if TFile.Exists(LFileName) or TFile.Exists(ChangeFileExt(LFileName, '.dproj')) or
    TDirectory.Exists(LFileName) or TDirectory.Exists(ChangeFileExt(LFileName, '.dproj')) then
    raise EDAIFileAlreadyExists.CreateFmt('Das Projekt existiert bereits: %s', [LFileName]);

  if SameText(AKind, 'vcl') then
    LKind := pkVCL
  else if SameText(AKind, 'console') or (Trim(AKind) = '') then
    LKind := pkConsole
  else
    raise EArgumentException.Create('project_kind muss "console" oder "vcl" sein.');

  TDAIOTAPermissions.RequireProjectLocation(eaNewProject, LFileName);
  LCreatedModule := nil;
  LProjectFileName := '';
  LMainUnitFileName := '';
  LMainFormFileName := '';
  LMainFormName := '';
  LGroupFileName := '';
  TDAIOTA.RunOnMainThread(
    procedure
    begin
      if not Supports(BorlandIDEServices, IOTAModuleServices, LModuleServices) then
        raise EInvalidOperation.Create('IOTAModuleServices ist nicht verfügbar.');
      if LModuleServices.MainProjectGroup <> LGroup then
        raise EInvalidOperation.Create('Die Projektgruppe wurde während der Erstellungsanfrage geändert. Wiederholen Sie die Anfrage.');
      if not ACloseOthers and not Assigned(LGroup) and Assigned(LModuleServices.GetActiveProject) then
        raise EInvalidOperation.Create('Inzwischen wurde ein ungebundenes Projekt geöffnet. Die Projekterstellung wird zu dessen Schutz abgebrochen.');
      if Assigned(TDAIOTA.FindModuleByFileName(LFileName)) or Assigned(TDAIOTA.FindModuleByFileName(ChangeFileExt(LFileName, '.dproj'))) then
        raise EDAIFileAlreadyExists.CreateFmt('Das Projekt ist bereits als IDE-Modul geöffnet: %s', [LFileName]);
      RequireWritablePath(LFileName);
      if ACloseOthers then
      begin
        CloseWorkspaceOnMainThread(LModuleServices);
        LGroup := nil;
        LActiveProject := nil;
        LGroup := LModuleServices.MainProjectGroup;
      end
      else
        RequireWritableModuleOnMainThread(LGroup);
      RequireWritablePath(LFileName);
      if ASave and not ForceDirectories(LDirectory) then
        raise EInvalidOperation.Create('Das neue Projektverzeichnis konnte nicht erstellt werden.');
      LCreator := TDAIProjectCreator.Create(LGroup, LFileName, LKind, not ASave);
      LCreatorInterface := LCreator;
      RequireWritablePath(LCreator.MainUnitFileName);
      if LCreator.MainUnitFileName <> '' then
        RequireWritablePath(ChangeFileExt(LCreator.MainUnitFileName, '.dfm'));
      LCreatedModule := LModuleServices.CreateModule(LCreatorInterface);
      if not Supports(LCreatedModule, IOTAProject, LCreatedProject) then
        raise EInvalidOperation.Create('Das neue Projekt konnte nicht als IDE-Projekt erstellt werden.');
      RequireWritableModuleOnMainThread(LCreatedModule);
      // The current IDE invokes the IOTAProjectCreator50 callback. The guarded
      // call also handles a creator host that does not invoke it automatically.
      LCreator.NewDefaultProjectModule(LCreatedProject);
      if Assigned(LCreator.MainFormModule) then
      begin
        LMainUnitFileName := LCreator.MainFormModule.FileName;
        LMainFormFileName := ChangeFileExt(LMainUnitFileName, '.dfm');
        LMainFormName := LCreator.MainFormName;
        RequireWritableModuleOnMainThread(LCreator.MainFormModule);
        if ASave and not LCreator.MainFormModule.Save(False, True) then
          raise EInvalidOperation.Create('Die neue VCL-Hauptform konnte nicht gespeichert werden.');
      end;
      if ASave then
      begin
        RequireWritableModuleOnMainThread(LCreatedModule);
        if not LCreatedModule.Save(False, True) then
          raise EInvalidOperation.Create('Das neue Projekt konnte nicht gespeichert werden.');
      end;
      LProjectFileName := LCreatedModule.FileName;
      if Assigned(LModuleServices.MainProjectGroup) then
        LGroupFileName := LModuleServices.MainProjectGroup.FileName;
    end);

  Result := TJSONObject.Create;
  Result.AddPair('requested_file', LFileName);
  Result.AddPair('project_file', LProjectFileName);
  Result.AddPair('created', TJSONBool.Create(Assigned(LCreatedModule)));
  Result.AddPair('saved', TJSONBool.Create(ASave));
  Result.AddPair('close_others', TJSONBool.Create(ACloseOthers));
  Result.AddPair('project_group_file', LGroupFileName);
  Result.AddPair('unnamed', TJSONBool.Create(not ASave));
  if LMainUnitFileName <> '' then
  begin
    Result.AddPair('main_unit_file', LMainUnitFileName);
    Result.AddPair('main_form_file', LMainFormFileName);
    Result.AddPair('main_form_name', LMainFormName);
  end;
end;

class function TDAIProjectService.CreateUnit(const AProjectNameOrPath: string; const AFileName: string; const ASource: string): TJSONObject;
var
  LCreatedModule: IOTAModule;
  LFileName: string;
  LModuleServices: IOTAModuleServices;
  LProject: IOTAProject;
begin
  LProject := TDAIOTA.ProjectByNameOrPath(AProjectNameOrPath);
  if not Assigned(LProject) then
    raise EArgumentException.Create('Das angegebene Projekt ist nicht geöffnet.');

  RequireWritableModule(LProject);
  LFileName := ResolveUnitFileName(LProject, AFileName);
  RequireWritablePath(LFileName);
  if TFile.Exists(LFileName) or TDAIOTA.IsFileOpenInEditor(LFileName) then
    raise EDAIFileAlreadyExists.CreateFmt('Die Datei existiert bereits: %s', [LFileName]);
  TDAIOTAPermissions.RequireUnitLocation(TDAIOTA.ProjectFileName(LProject), LFileName, False);

  LCreatedModule := nil;
  TDAIOTA.RunOnMainThread(
    procedure
    begin
      if not Supports(BorlandIDEServices, IOTAModuleServices, LModuleServices) then
        raise EInvalidOperation.Create('IOTAModuleServices ist nicht verfügbar.');
      RequireWritableModuleOnMainThread(LProject);
      RequireWritablePath(LFileName);
      LCreatedModule := LModuleServices.CreateModule(TDAIModuleCreator.CreateUnit(LProject, LFileName, ASource));
      if Assigned(LCreatedModule) then
      begin
        RequireWritableModuleOnMainThread(LCreatedModule);
        if not LCreatedModule.Save(False, True) then
          raise EInvalidOperation.Create('Die neue Unit konnte nicht gespeichert werden.');
      end;
    end);

  Result := TJSONObject.Create;
  Result.AddPair('file', LFileName);
  Result.AddPair('created', TJSONBool.Create(Assigned(LCreatedModule)));
end;

function HasProjectSourceEditor(const AModule: IOTAModule; const AFileName: string): Boolean;
var
  LEditor: IOTASourceEditor;
  LIndex: Integer;
begin
  for LIndex := 0 to AModule.ModuleFileCount - 1 do
    if Supports(AModule.ModuleFileEditors[LIndex], IOTASourceEditor, LEditor) and TDAIOTA.SameFile(LEditor.FileName, AFileName) then
      Exit(True);
  Result := False;
end;

class function TDAIProjectService.OpenFile(const AFileName: string; const ALine, AColumn: Integer): TJSONObject;
var
  LActionServices: IOTAActionServices;
  LFileName: string;
  LModule: IOTAModule;
  LOpened: Boolean;
  LProject: IOTAProject;
  LProjectSource: Boolean;
  LSourceEditorAvailable: Boolean;
begin
  if (ALine <> 0) or (AColumn <> 0) then
    Exit(OpenSourcePosition(AFileName, ALine, AColumn, False));
  LFileName := TDAISettings.Instance.ExpandPath(AFileName);
  RequireOpenableFile(LFileName);
  LProjectSource := SameText(TPath.GetExtension(LFileName), '.dpr') or SameText(TPath.GetExtension(LFileName), '.dpk');
  if DAIIsProjectFile(LFileName) and not LProjectSource then
    raise EArgumentException.Create('Projektdateien müssen mit project_open geöffnet werden.');
  if not LProjectSource and not TFile.Exists(LFileName) then
    raise EDAIFileNotFound.CreateFmt('Datei nicht gefunden: %s', [LFileName]);

  LOpened := False;
  LSourceEditorAvailable := False;
  TDAIOTA.RunOnMainThread(
    procedure
    begin
      if LProjectSource then
      begin
        LModule := TDAIOTA.FindModuleByFileName(LFileName);
        if not Supports(LModule, IOTAProject, LProject) then
          raise EArgumentException.Create('Nicht geladene Projektdateien müssen mit project_open geöffnet werden.');
        // Accept only the actual project source or an existing source editor of
        // this project module. A matching DPROJ basename is not sufficient.
        if not TDAIOTA.SameFile(LProject.FileName, LFileName) and not HasProjectSourceEditor(LModule, LFileName) then
          raise EArgumentException.Create('Die Datei ist kein geladener Projektquelltext. Verwenden Sie project_open zum Öffnen eines Projekts.');
        LModule.ShowFileName(LFileName);
        LOpened := True;
        LSourceEditorAvailable := HasProjectSourceEditor(LModule, LFileName);
        Exit;
      end;
      if not Supports(BorlandIDEServices, IOTAActionServices, LActionServices) then
        raise EInvalidOperation.Create('IOTAActionServices ist nicht verfügbar.');
      LOpened := LActionServices.OpenFile(LFileName);
    end);

  Result := TJSONObject.Create;
  Result.AddPair('file', LFileName);
  Result.AddPair('opened', TJSONBool.Create(LOpened));
  // ShowFilename has no success return value. Report editor availability
  // separately, rather than claiming that its text buffer was verified.
  if LProjectSource then
    Result.AddPair('source_editor_available', TJSONBool.Create(LSourceEditorAvailable));
end;

class function TDAIProjectService.ResolveOpenProjectFile(const AFileName: string): string;
begin
  Result := TDAISettings.Instance.ExpandPath(AFileName);
  if not DAIIsProjectFile(Result) then
    raise EArgumentException.Create('Eine Projektdatei oder Projektgruppe ist erforderlich (DPR, DPK, DPROJ, GROUPPROJ oder BDSGROUP).');
  DAIRequireToolFile(Result);
  if not TFile.Exists(Result) then
    raise EDAIFileNotFound.CreateFmt('Projektdatei nicht gefunden: %s', [Result]);
end;

class function TDAIProjectService.OpenProject(const AFileName: string; const ACloseOthers: Boolean; const AProgress: TDAIProjectOpenProgress): TJSONObject;
var
  LActionServices: IOTAActionServices;
  LFileName: string;
  LGroup: IOTAProjectGroup;
  LGroupFileName: string;
  LIsGroup: Boolean;
  LLocation: TDAIProjectLocation;
  LModuleServices: IOTAModuleServices;
  LOpened: Boolean;
  LAlreadyOpen: Boolean;
  LReplaceWorkspace: Boolean;
begin
  if Assigned(AProgress) then AProgress('starting');
  LFileName := ResolveOpenProjectFile(AFileName);

  LIsGroup := DAIIsGroupFile(LFileName);
  LReplaceWorkspace := ACloseOthers or LIsGroup;
  LOpened := False;
  LAlreadyOpen := False;
  LGroupFileName := '';
  LGroup := TDAIOTA.MainProjectGroup;
  TDAIOTA.RunOnMainThread(
    procedure
    begin
      if not Supports(BorlandIDEServices, IOTAActionServices, LActionServices) then
        raise EInvalidOperation.Create('IOTAActionServices ist nicht verfügbar.');
      if not Supports(BorlandIDEServices, IOTAModuleServices, LModuleServices) then
        raise EInvalidOperation.Create('IOTAModuleServices ist nicht verfügbar.');
      if LModuleServices.MainProjectGroup <> LGroup then
        raise EInvalidOperation.Create('Die Projektgruppe wurde während der Öffnungsanfrage geändert. Wiederholen Sie die Anfrage.');
      if LIsGroup then
        LAlreadyOpen := Assigned(LGroup) and TDAIOTA.SameFile(LGroup.FileName, LFileName)
      else
        LAlreadyOpen := Assigned(TDAIOTA.ProjectByNameOrPath(LFileName));
      if LAlreadyOpen and not ACloseOthers then
      begin
        LOpened := True;
        LReplaceWorkspace := False;
      end
      else
      begin
        if not LReplaceWorkspace and Assigned(LModuleServices.GetActiveProject) and not Assigned(LGroup) then
          raise EInvalidOperation.Create(
            'Ein ungebundenes Projekt ohne Projektgruppe ist geöffnet. Es bleibt geschützt; zum bewussten Wechsel close_others=true verwenden.');
        if Assigned(AProgress) then AProgress('checking_directories');
        if LIsGroup then
          LLocation := TDAIOTAPermissions.RequireProjectLocation(eaOpenGroup, LFileName)
        else
          LLocation := TDAIOTAPermissions.RequireProjectLocation(eaOpenProject, LFileName);
        if LModuleServices.MainProjectGroup <> LGroup then
          raise EInvalidOperation.Create('Die Projektgruppe wurde während der Berechtigungsabfrage geändert.');
        if LReplaceWorkspace then
        begin
          if Assigned(AProgress) then AProgress('closing');
          CloseWorkspaceOnMainThread(LModuleServices);
          LGroup := nil;
          LLocation.Recheck;
        end
        else
          RequireWritableModuleOnMainThread(LGroup);
        // False explicitly adds to the existing (possibly implicit) project
        // group; generic OpenFile does not select this OTA behavior.
        if Assigned(AProgress) then AProgress('opening');
        LOpened := LActionServices.OpenProject(LFileName, LReplaceWorkspace);
        if Assigned(AProgress) then AProgress('verifying');
        if LOpened and not LReplaceWorkspace and Assigned(LGroup) and (LModuleServices.MainProjectGroup <> LGroup) then
          raise EInvalidOperation.Create('Die IDE hat die Projektgruppe beim Anhängen unerwartet gewechselt.');
        if LOpened then
          if LIsGroup then
          begin
            LGroup := LModuleServices.MainProjectGroup;
            LOpened := Assigned(LGroup) and TDAIOTA.SameFile(LGroup.FileName, LFileName);
          end
          else
            LOpened := Assigned(TDAIOTA.ProjectByNameOrPath(LFileName));
      end;
      if Assigned(LModuleServices.MainProjectGroup) then
        LGroupFileName := LModuleServices.MainProjectGroup.FileName;
    end);

  Result := TJSONObject.Create;
  Result.AddPair('file', LFileName);
  Result.AddPair('opened', TJSONBool.Create(LOpened));
  Result.AddPair('already_open', TJSONBool.Create(LAlreadyOpen and not ACloseOthers));
  Result.AddPair('close_others', TJSONBool.Create(ACloseOthers));
  Result.AddPair('replaced_group', TJSONBool.Create(LOpened and LReplaceWorkspace));
  Result.AddPair('project_group_file', LGroupFileName);
end;

class function TDAIProjectService.RemoveFileFromProject(const AProjectNameOrPath: string; const AFileName: string): TJSONObject;
var
  LFileName: string;
  LProject: IOTAProject;
  LRemoved: Boolean;
begin
  LProject := TDAIOTA.ProjectByNameOrPath(AProjectNameOrPath);
  if not Assigned(LProject) then
    raise EArgumentException.Create('Das angegebene Projekt ist nicht geöffnet.');

  RequireWritableModule(LProject);
  LFileName := TDAISettings.Instance.ExpandPath(AFileName);
  if not TDAIOTA.ProjectContainsFile(LProject, LFileName) then
    raise EArgumentException.Create('Die Datei gehört nicht zum angegebenen Projekt.');

  LRemoved := False;
  TDAIOTA.RunOnMainThread(
    procedure
    begin
      RequireWritableModuleOnMainThread(LProject);
      LProject.RemoveFile(LFileName);
      LRemoved := not TDAIOTA.ProjectContainsFile(LProject, LFileName);
    end);

  Result := TJSONObject.Create;
  Result.AddPair('project', TDAIOTA.ProjectFileName(LProject));
  Result.AddPair('file', LFileName);
  Result.AddPair('removed', TJSONBool.Create(LRemoved));
end;

class function TDAIProjectService.RemoveProject(const AProjectNameOrPath: string): TJSONObject;
var
  LGroup: IOTAProjectGroup;
  LProject: IOTAProject;
  LProjectFileName: string;
  LRemoved: Boolean;
begin
  LProject := TDAIOTA.ProjectByNameOrPath(AProjectNameOrPath);
  if not Assigned(LProject) then
    raise EArgumentException.Create('Das angegebene Projekt ist nicht geöffnet.');
  LProjectFileName := TDAIOTA.ProjectFileName(LProject);

  LGroup := TDAIOTA.MainProjectGroup;
  if not Assigned(LGroup) then
    raise EInvalidOperation.Create('Ein einzelnes Projekt ohne Projektgruppe kann nicht aus einer Projektgruppe entfernt werden.');
  RequireWritableModule(LGroup);
  RequireWritableModule(LProject);

  if not ConfirmWorkspaceChange(
    DAIText(
      'Projekt aus Projektgruppe entfernen',
      'Remove project from project group',
      'Retirer le projet du groupe de projets',
      'プロジェクトグループからプロジェクトを削除'),
    Format(DAIText(
      'Projekt:' + sLineBreak + '%s' + sLineBreak + sLineBreak +
        'Das Projekt wird nur aus der aktuellen Projektgruppe entfernt. Dateien auf dem Datenträger werden nicht gelöscht.',
      'Project:' + sLineBreak + '%s' + sLineBreak + sLineBreak +
        'The project is removed only from the current project group. Files on disk are not deleted.',
      'Projet :' + sLineBreak + '%s' + sLineBreak + sLineBreak +
        'Le projet est retiré uniquement du groupe de projets actuel. Les fichiers sur disque ne sont pas supprimés.',
      'プロジェクト:' + sLineBreak + '%s' + sLineBreak + sLineBreak +
        '現在のプロジェクトグループからのみ削除します。ディスク上のファイルは削除されません。'), [LProjectFileName])
  ) then
    raise EAbort.Create('Das Entfernen des Projekts wurde durch den Benutzer abgebrochen.');

  LRemoved := False;
  TDAIOTA.RunOnMainThread(
    procedure
    begin
      RequireWritableModuleOnMainThread(LGroup);
      RequireWritableModuleOnMainThread(LProject);
      LGroup.RemoveProject(LProject);
      LRemoved := not Assigned(TDAIOTA.ProjectByNameOrPath(LProjectFileName));
      if LRemoved then
        TDAIPermissionManager.Instance.ClearProjectSession(LProjectFileName);
    end);

  Result := TJSONObject.Create;
  Result.AddPair('project', LProjectFileName);
  Result.AddPair('removed', TJSONBool.Create(LRemoved));
end;

class function TDAIProjectService.SaveProject(const AProjectNameOrPath: string): TJSONObject;
var
  LProject: IOTAProject;
  LSaved: Boolean;
begin
  LProject := TDAIOTA.ProjectByNameOrPath(AProjectNameOrPath);
  if not Assigned(LProject) then
    raise EArgumentException.Create('Das angegebene Projekt ist nicht geöffnet.');

  LSaved := False;
  TDAIOTA.RunOnMainThread(
    procedure
    begin
      RequireWritableModuleOnMainThread(LProject);
      LSaved := LProject.Save(False, True);
    end);

  Result := TJSONObject.Create;
  Result.AddPair('project', TDAIOTA.ProjectFileName(LProject));
  Result.AddPair('saved', TJSONBool.Create(LSaved));
end;

class function TDAIProjectService.ShowFormAsText(const AFileName: string): TJSONObject;
var
  LFormFileName: string;
  LFileName: string;
  LSourceEditor: IOTASourceEditor;
begin
  LFileName := TDAISettings.Instance.ExpandPath(AFileName);
  LFormFileName := TDAIOTA.FormFileName(LFileName);
  if LFormFileName = '' then
    raise EDAIFileNotFound.CreateFmt('Formulardatei nicht gefunden: %s', [LFileName]);
  RequireOpenableFile(LFormFileName);
  LSourceEditor := TDAIOTA.EnsureFormTextEditor(LFormFileName);
  if not Assigned(LSourceEditor) then
    raise EInvalidOperation.CreateFmt('Der native IDE-Textmodus für dieses Formular ist nicht verfügbar: %s', [LFormFileName]);

  Result := TJSONObject.Create;
  Result.AddPair('file', LFormFileName);
  Result.AddPair('text_mode_requested', TJSONBool.Create(True));
  Result.AddPair('source_editor_available', TJSONBool.Create(True));
end;

end.
