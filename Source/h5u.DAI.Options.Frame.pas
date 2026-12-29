unit h5u.DAI.Options.Frame;

interface

uses
  System.Classes,
  System.JSON,
  System.Types,
  Vcl.Buttons,
  Vcl.Controls,
  Vcl.ExtCtrls,
  Vcl.Forms,
  Vcl.StdCtrls,
  Winapi.Messages,
  h5u.DAI.Permissions.Workspace,
  h5u.DAI.Types;

const
  WM_DAI_OPTIONS_WHEEL = WM_APP + $444;

type
  TDAIOptionsFrame = class(TFrame)
  private
    FServerEnabledCheckBox: TCheckBox;
    FAllowIDEStartStopCheckBox: TCheckBox;
    FLoadedAllowIDEStartStop: Boolean;
    FServerStatusMemo: TMemo;
    FDAIActivationStatusPanel: TPanel;
    FStartServerButton: TButton;
    FStopServerButton: TButton;
    FLoggingCheckBox: TCheckBox;
    FUsageLogLink: TLinkLabel;
    FUseSharedConnectionSettingsCheckBox: TCheckBox;
    FHTTPEnabledCheckBox: TCheckBox;
    FLoadingConnectionSettings: Boolean;
    FDisplayedSharedConnectionSettings: Boolean;
    FConnectionDraftAvailable: array[Boolean] of Boolean;
    FConnectionHTTPDraft: array[Boolean] of Boolean;
    FConnectionPortDraft: array[Boolean] of string;
    FConnectionTokenDraft: array[Boolean] of string;
    FManualRegistrationLoaded: array[Boolean] of Boolean;
    FManualRegistrationDraft: array[Boolean] of Boolean;
    FManualClientsLoaded: array[Boolean] of string;
    FManualClientsDraft: array[Boolean] of string;
    FPortEdit: TEdit;
    FPortSearchButton: TButton;
    FPortRangeAvailable: Boolean;
    FPortRangeStart: Integer;
    FPortRangeEnd: Integer;
    FPortReservationBaseStatus: string;
    FPortReservationPath: string;
    FPortSearchMessage: string;
    FPortSetupSuggested: Boolean;
    FPortReservationStatusMemo: TMemo;
    FPortReservationSetupButton: TButton;
    FPortReservationReserveButton: TButton;
    FPortReservationReleaseButton: TButton;
    FTokenEdit: TEdit;
    FGenerateTokenButton: TButton;
    FDirectoriesMemo: TMemo;
    FDirectoriesAlwaysAllowedCheckBox: TCheckBox;
    FDirectoryHintLabel: TLabel;
    FProjectLabel: TLabel;
    FPermissionScopeLabel: TLabel;
    FWorkspaceScopeLabel: TLabel;
    FFollowDirectoryLinks: TCheckBox;
    FWorkspaceDefault: TCheckBox;
    FWorkspaceParents: TComboBox;
    FWorkspaceRoot: array[TDAIPermissionScope] of TEdit;
    FWorkspaceDirectories: array[TDAIPermissionScope] of TMemo;
    FWorkspaceAdd: array[TDAIPermissionScope] of TButton;
    FLoadedWorkspace: array[TDAIPermissionScope] of TDAIWorkspaceRule;
    FPermissionProjectKey: string;
    FLoadingPermissions: Boolean;
    FPermissionComboBoxes: array[TDAIPermissionScope, TDAIPermissionCategory] of TComboBox;
    FPermissionButtons: array[TDAIPermissionCategory] of TBitBtn;
    FPermissionModified: array[TDAIPermissionScope, TDAIPermissionCategory] of Boolean;
    FClientComboBox: TComboBox;
    FClientStatusMemo: TMemo;
    FClientStatusPanels: array[0..9] of TPanel;
    FCodexStatusMemo: TMemo;
    FSkillStatusMemo: TMemo;
    FRegisterButton: TButton;
    FUnregisterButton: TButton;
    FFindRegistrationsButton: TButton;
    FManualRegistrationButton: TButton;
    FManualClientRegistrationCheckBox: TCheckBox;
    FManualEigentCheckBox: TCheckBox;
    FManualGeminiDesktopCheckBox: TCheckBox;
    FShowToolsButton: TButton;
    FWheelHookRegistered: Boolean;
    FWheelRemainder: Integer;
    function NewStatusMemo(const AName: string; const ATop, AWidth, AHeight: Integer): TMemo;
    procedure StatusMemoKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure BuildControls;
    procedure RefreshServerStatus;
    procedure UpdateServerStatusTimer;
    procedure StopServerStatusTimer;
    procedure DisplayClientStatus(const AStatus: TJSONObject; const AResetPanels: Boolean = False);
    procedure BuildClientStatusPanels(var ATop: Integer);
    procedure UpdateClientStatusPanels(const AStatus: TJSONObject; const AReset: Boolean);
    procedure UpdateManualClientStatusPanels;
    procedure ClientStatusClicked(Sender: TObject);
    procedure ClientStatusKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure ManualRegistrationChanged(Sender: TObject);
    procedure LoadManualClientsDraft(const AClients: string);
    function SelectedManualClients: string;
    procedure AddPermissionRow(const AParent: TWinControl; const ACategory: TDAIPermissionCategory; var ATop: Integer);
    procedure PopulatePermissionCombo(const AComboBox: TComboBox);
    procedure PermissionChanged(Sender: TObject);
    procedure ResetProjectPermissionDraft(const ACategory: TDAIPermissionCategory);
    procedure PermissionDialogClicked(Sender: TObject);
    procedure RefreshInheritedPermissionHints;
    procedure UpdateProjectPermissionState;
    procedure LoadPermissionSettings;
    procedure CreateWorkspaceControls(var ATop: Integer);
    procedure WorkspaceBaseChanged(Sender: TObject);
    procedure AddWorkspaceDirectory(Sender: TObject);
    function WorkspaceRule(const AScope: TDAIPermissionScope): TDAIWorkspaceRule;
    function WorkspaceChanged(const AScope: TDAIPermissionScope): Boolean;
    procedure ValidateWorkspace;
    procedure LoadConnectionSettings;
    procedure StoreSettings(const ARefreshRegistrationHealth: Boolean);
    procedure ConnectionSettingsScopeClicked(Sender: TObject);
    procedure HTTPEnabledClicked(Sender: TObject);
    procedure StartServerClicked(Sender: TObject);
    procedure StopServerClicked(Sender: TObject);
    procedure GenerateTokenClicked(Sender: TObject);
    function PortReservationKey: string;
    procedure SuggestPortManagement(const APort: Integer);
    procedure RefreshPortReservationStatus;
    procedure UpdatePortReservationText;
    procedure PortEditChanged(Sender: TObject);
    procedure PortSearchClicked(Sender: TObject);
    procedure PortReservationSetupClicked(Sender: TObject);
    procedure PortReservationReserveClicked(Sender: TObject);
    procedure PortReservationReleaseClicked(Sender: TObject);
    procedure UsageLogLinkClicked(Sender: TObject; const Link: string; LinkType: TSysLinkType);
    procedure ClientChanged(Sender: TObject);
    function SelectedClient: string;
    procedure RegisterClicked(Sender: TObject);
    procedure UnregisterClicked(Sender: TObject);
    procedure FindRegistrationsClicked(Sender: TObject);
    procedure ShowToolsClicked(Sender: TObject);
    procedure ManualRegistrationClicked(Sender: TObject);
    function PermissionLevelFromCombo(const AComboBox: TComboBox): TDAIPermissionLevel;
    procedure SetPermissionComboLevel(const AComboBox: TComboBox; const ALevel: TDAIPermissionLevel);
    function PermissionContext(const AScope: TDAIPermissionScope): TDAIRequestContext;
    procedure DetachWheelHook;
    procedure WMNCDestroy(var Message: TWMNCDestroy); message WM_NCDESTROY;
    procedure WMServerStatusTimer(var Message: TWMTimer); message WM_TIMER;
    procedure CMShowingChanged(var Message: TMessage); message CM_SHOWINGCHANGED;
    function WheelScrollHost: TScrollingWinControl;
    procedure ScrollWheel(AWheelDelta: Integer);
    procedure WMOptionsWheel(var Message: TWMMouseWheel); message WM_DAI_OPTIONS_WHEEL;
    procedure WMMouseWheel(var Message: TWMMouseWheel); message WM_MOUSEWHEEL;
  protected
    procedure CreateWnd; override;
    procedure DestroyWnd; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    class procedure Shutdown; static;
{$IFDEF DAI_OPTIONS_TEST}
    class function TestWheelHook: NativeUInt; static;
{$ENDIF}
    procedure LoadFromSettings;
    procedure StoreToSettings;
    function ValidateContents: Boolean;
    function ValidateContentsForSave: Boolean;
    procedure RefreshRegistrationStatus;
  end;

procedure ShutdownDAIOptionsWheelRouting;

implementation

{$R *.dfm}

uses
  System.Generics.Collections,
  System.IOUtils,
  System.StrUtils,
  System.SysUtils,
  System.UITypes,
  Winapi.Windows,
  Vcl.Dialogs,
  Vcl.Clipbrd,
  Vcl.ComCtrls,
  Vcl.Graphics,
  h5u.DAI.Clients.Registration,
  h5u.DAI.Codex.Registration,
  h5u.DAI.Consts,
  h5u.DAI.IDE.Toolbar,
  h5u.DAI.Localization,
  h5u.DAI.MCP.Tools,
  h5u.DAI.OTA.Helpers,
  h5u.DAI.OTA.Permissions,
  h5u.DAI.Permissions.Store,
  h5u.DAI.Permissions.Dialog,
  h5u.DAI.Permissions.Manager,
  h5u.DAI.PortReservations,
  h5u.DAI.Runtime,
  h5u.DAI.Registry.Editor,
  h5u.DAI.Settings;

type
  TDAIRegistrationPanelState = (rpsNotDetected, rpsInactive, rpsError, rpsWarning, rpsCurrent, rpsManual);

  TDAIRegistrationPanel = class(TPanel)
  protected
    procedure Paint; override;
    procedure DoEnter; override;
    procedure DoExit; override;
  public
    property OnKeyDown;
  end;

const
  CServerStatusTimerID = $4441;
  CServerStatusIntervalMs = 750;
  CRegistrationClients: array[0..9] of string = ('codex', 'claude-code', 'claude-desktop', 'eigent', 'gemini',
    'gemini-desktop', 'hermes', 'lm-studio', 'openclaw', 'manual');
  CRegistrationShortNames: array[0..9] of string = ('Co', 'CC', 'CD', 'Ei', 'GC', 'GD', 'He', 'LM', 'OC', 'M');
  CRegistrationLabels: array[0..9] of string = ('Codex', 'Claude Code (CLI / VS Code)', 'Claude Desktop', 'Eigent',
    'Gemini CLI / Code Assist', 'Gemini Desktop', 'Hermes', 'LM Studio', 'OpenClaw', '');

type
  TDAIManualRegistrationDialog = class(TForm)
  private
    FInfoMemo: TMemo;
    procedure CopyClicked(Sender: TObject);
  public
    constructor CreateWithInfo(const AInfo: string);
  end;

  TDAIRegistrationCleanupDialog = class(TForm)
  private
    FClient: string;
    FCandidates: TJSONObject;
    FList: TListView;
    FDetails: TMemo;
    FStatus: TLabel;
    FRemove: TButton;
    FRefreshing: Boolean;
    function SelectedCandidate: TJSONObject;
    procedure SelectionChanged(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure SearchClicked(Sender: TObject);
    procedure RemoveClicked(Sender: TObject);
    procedure Reload;
  public
    constructor CreateForClient(const AClient: string);
    destructor Destroy; override;
  end;

constructor TDAIManualRegistrationDialog.CreateWithInfo(const AInfo: string);
var
  LCopyButton, LCloseButton: TButton;
begin
  inherited CreateNew(nil);
  Name := 'DAIManualRegistrationDialog';
  Caption := DAIText('DAI – Manuelle Client-Registrierung', 'DAI – Manual client registration', 'DAI – Inscription manuelle du client', 'DAI – クライアントの手動登録');
  Position := poScreenCenter;
  BorderStyle := bsSizeable;
  ClientWidth := 920;
  ClientHeight := 610;
  Constraints.MinWidth := 600;
  Constraints.MinHeight := 360;
  Font.Name := 'Segoe UI';
  Font.Size := 9;
  FInfoMemo := TMemo.Create(Self);
  FInfoMemo.Name := 'DAIManualRegistrationMemo';
  FInfoMemo.Parent := Self;
  FInfoMemo.SetBounds(16, 16, ClientWidth - 32, ClientHeight - 74);
  FInfoMemo.Anchors := [akLeft, akTop, akRight, akBottom];
  FInfoMemo.ReadOnly := True;
  FInfoMemo.ScrollBars := ssBoth;
  FInfoMemo.WordWrap := False;
  FInfoMemo.Font.Name := 'Consolas';
  FInfoMemo.Font.Size := 10;
  FInfoMemo.Text := AInfo;
  FInfoMemo.SelStart := 0;
  LCopyButton := TButton.Create(Self);
  LCopyButton.Name := 'DAIManualRegistrationCopyButton';
  LCopyButton.Parent := Self;
  LCopyButton.SetBounds(16, ClientHeight - 44, 200, 28);
  LCopyButton.Anchors := [akLeft, akBottom];
  LCopyButton.Caption := DAIText('Angaben kopieren', 'Copy details', 'Copier les informations', '詳細をコピー');
  LCopyButton.OnClick := CopyClicked;
  LCloseButton := TButton.Create(Self);
  LCloseButton.Parent := Self;
  LCloseButton.SetBounds(ClientWidth - 128, ClientHeight - 44, 112, 28);
  LCloseButton.Anchors := [akRight, akBottom];
  LCloseButton.Caption := DAIText('Schließen', 'Close', 'Fermer', '閉じる');
  LCloseButton.Default := True;
  LCloseButton.Cancel := True;
  LCloseButton.ModalResult := mrClose;
end;

procedure TDAIManualRegistrationDialog.CopyClicked(Sender: TObject);
begin
  Clipboard.AsText := FInfoMemo.Text;
end;

constructor TDAIRegistrationCleanupDialog.CreateForClient(const AClient: string);
var
  LButton: TButton;
begin
  inherited CreateNew(nil);
  Name := 'DAIRegistrationCleanupDialog';
  Caption := DAIText('DAI – Registrierungen suchen und entfernen', 'DAI – Find and remove registrations', 'DAI – Rechercher et supprimer des inscriptions', 'DAI – 登録の検索と削除');
  Position := poScreenCenter;
  ClientWidth := 960;
  ClientHeight := 560;
  Constraints.MinWidth := 760;
  Constraints.MinHeight := 440;
  FClient := AClient;
  FStatus := TLabel.Create(Self);
  FStatus.Parent := Self;
  FStatus.SetBounds(16, 16, 928, 24);
  FStatus.AutoSize := False;
  FStatus.Anchors := [akLeft, akTop, akRight];
  FList := TListView.Create(Self);
  FList.Name := 'DAIRegistrationsList';
  FList.Parent := Self;
  FList.SetBounds(16, 48, 928, 300);
  FList.Anchors := [akLeft, akTop, akRight, akBottom];
  FList.ViewStyle := vsReport;
  FList.ReadOnly := True;
  FList.RowSelect := True;
  FList.HideSelection := False;
  FList.Columns.Add.Caption := DAIText('KI-Client', 'AI client', 'Client IA', 'AIクライアント');
  FList.Columns[0].Width := 180;
  FList.Columns.Add.Caption := DAIText('MCP-Server / Starthelfer', 'MCP server / launcher', 'Serveur MCP / lanceur', 'MCPサーバー / ランチャー');
  FList.Columns[1].Width := 310;
  FList.Columns.Add.Caption := DAIText('Bereich', 'Scope', 'Portée', '範囲');
  FList.Columns[2].Width := 160;
  FList.Columns.Add.Caption := DAIText('Status', 'Status', 'État', '状態');
  FList.Columns[3].Width := 240;
  FList.OnSelectItem := SelectionChanged;
  FDetails := TMemo.Create(Self);
  FDetails.Name := 'DAIRegistrationDetails';
  FDetails.Parent := Self;
  FDetails.SetBounds(16, 360, 928, 128);
  FDetails.Anchors := [akLeft, akRight, akBottom];
  FDetails.ReadOnly := True;
  FDetails.ScrollBars := ssVertical;
  FDetails.WordWrap := True;
  LButton := TButton.Create(Self);
  LButton.Parent := Self;
  LButton.SetBounds(16, 510, 160, 30);
  LButton.Anchors := [akLeft, akBottom];
  LButton.Caption := DAIText('Erneut suchen', 'Search again', 'Relancer la recherche', '再検索');
  LButton.OnClick := SearchClicked;
  FRemove := TButton.Create(Self);
  FRemove.Name := 'DAIRemoveRegistrationButton';
  FRemove.Parent := Self;
  FRemove.SetBounds(188, 510, 230, 30);
  FRemove.Anchors := [akLeft, akBottom];
  FRemove.Caption := DAIText('Ausgewählte entfernen', 'Remove selected', 'Supprimer la sélection', '選択した登録を削除');
  FRemove.Enabled := False;
  FRemove.OnClick := RemoveClicked;
  LButton := TButton.Create(Self);
  LButton.Parent := Self;
  LButton.SetBounds(784, 510, 160, 30);
  LButton.Anchors := [akRight, akBottom];
  LButton.Caption := DAIText('Schließen', 'Close', 'Fermer', '閉じる');
  LButton.Cancel := True;
  LButton.ModalResult := mrClose;
  Reload;
end;

destructor TDAIRegistrationCleanupDialog.Destroy;
begin
  if Assigned(FList) then
    FList.OnSelectItem := nil;
  FCandidates.Free;
  inherited Destroy;
end;

function TDAIRegistrationCleanupDialog.SelectedCandidate: TJSONObject;
var
  LArray: TJSONArray;
  LIndex: NativeInt;
begin
  Result := nil;
  if FRefreshing or not Assigned(FCandidates) or not Assigned(FList.Selected) then
    Exit;
  LArray := FCandidates.GetValue<TJSONArray>('registrations', nil);
  LIndex := NativeInt(FList.Selected.Data) - 1;
  if not Assigned(LArray) then
    Exit;
  if (LIndex < 0) or (LIndex >= LArray.Count) then
    Exit;
  if LArray.Items[LIndex] is TJSONObject then
    Result := TJSONObject(LArray.Items[LIndex]);
end;

procedure TDAIRegistrationCleanupDialog.SelectionChanged(Sender: TObject; Item: TListItem; Selected: Boolean);
var
  LCandidate: TJSONObject;
begin
  if FRefreshing then
    Exit;
  LCandidate := SelectedCandidate;
  FRemove.Enabled := False;
  FDetails.Clear;
  if not Assigned(LCandidate) then
    Exit;
  FRemove.Enabled := LCandidate.GetValue<Boolean>('removable', False);
  FDetails.Lines.Add(DAIText('Konfigurationsdatei: ', 'Configuration file: ', 'Fichier de configuration : ', '設定ファイル: ') + LCandidate.GetValue<string>('path', ''));
  FDetails.Lines.Add(DAIText('MCP-Server: ', 'MCP server: ', 'Serveur MCP : ', 'MCPサーバー: ') + LCandidate.GetValue<string>('server_name', ''));
  FDetails.Lines.Add(DAIText('Starthelfer: ', 'Launcher: ', 'Lanceur : ', 'ランチャー: ') + LCandidate.GetValue<string>('launcher_server', ''));
  if LCandidate.GetValue<string>('registry_root', '') <> '' then
    FDetails.Lines.Add(DAIText('Einstellungsprofil: ', 'Settings profile: ', 'Profil de paramètres : ', '設定プロファイル: ') + LCandidate.GetValue<string>('registry_root'));
  FDetails.Lines.Add(LCandidate.GetValue<string>('message', ''));
end;

procedure TDAIRegistrationCleanupDialog.Reload;
var
  LArray: TJSONArray;
  LCandidate: TJSONObject;
  LItem: TListItem;
  LIndex: Integer;
begin
  FRefreshing := True;
  FList.Items.BeginUpdate;
  try
    FList.Items.Clear;
    FRemove.Enabled := False;
    FDetails.Clear;
    FreeAndNil(FCandidates);
    try
      FCandidates := TDAIClientRegistration.FindRegistrations(FClient);
      LArray := FCandidates.GetValue<TJSONArray>('registrations', nil);
      if Assigned(LArray) then
        for LIndex := 0 to LArray.Count - 1 do
          if LArray.Items[LIndex] is TJSONObject then
          begin
            LCandidate := TJSONObject(LArray.Items[LIndex]);
            LItem := FList.Items.Add;
            LItem.Data := Pointer(NativeInt(LIndex + 1));
            LItem.Caption := LCandidate.GetValue<string>('label', LCandidate.GetValue<string>('client', ''));
            LItem.SubItems.Add(LCandidate.GetValue<string>('server_name', '') + ' / ' + LCandidate.GetValue<string>('launcher_server', ''));
            if LCandidate.GetValue<Boolean>('current_scope', False) then
              LItem.SubItems.Add(DAIText('Aktueller Bereich', 'Current scope', 'Portée actuelle', '現在の範囲'))
            else
              LItem.SubItems.Add(DAIText('Anderer Bereich', 'Other scope', 'Autre portée', '別の範囲'));
            if LCandidate.GetValue<Boolean>('removable', False) then
              LItem.SubItems.Add(DAIText('Entfernbar', 'Removable', 'Suppression possible', '削除可能'))
            else
              LItem.SubItems.Add(DAIText('Prüfen: ', 'Review: ', 'À vérifier : ', '確認: ') + LCandidate.GetValue<string>('message', DAIText('nicht verwaltet',
                'unmanaged', 'non géré', '管理対象外')));
          end;
      FStatus.Caption := Format(DAIText(
        '%d DAI-Registrierungen gefunden. Zum Entfernen einen Eintrag auswählen.',
        '%d DAI registrations found. Select an entry to remove.',
        '%d inscriptions DAI trouvées. Sélectionnez une entrée à supprimer.',
        'DAIの登録が%d件見つかりました。削除する項目を選択してください。'), [FList.Items.Count]);
    except
      FStatus.Caption := DAIText(
        'Die Registrierungen konnten nicht gelesen werden. Konfigurationspfade und Zugriffsrechte prüfen.',
        'Could not read registrations. Check configuration paths and access permissions.',
        'Impossible de lire les inscriptions. Vérifiez les chemins de configuration et les droits d’accès.',
        '登録を読み取れませんでした。設定ファイルのパスとアクセス権を確認してください。');
    end;
  finally
    FList.Items.EndUpdate;
    FRefreshing := False;
  end;
end;

procedure TDAIRegistrationCleanupDialog.SearchClicked(Sender: TObject);
begin
  Reload;
end;

procedure TDAIRegistrationCleanupDialog.RemoveClicked(Sender: TObject);
var
  LCandidate, LResult: TJSONObject;
  LMessage: string;
begin
  LCandidate := SelectedCandidate;
  if not Assigned(LCandidate) then
    Exit;
  if not LCandidate.GetValue<Boolean>('removable', False) then
    Exit;
  FRemove.Enabled := False;
  try
    LResult := TDAIClientRegistration.RemoveFoundRegistration(LCandidate);
    try
      LMessage := LResult.GetValue<string>('message', DAIText('Die Registrierung wurde geprüft.', 'The registration was checked.', 'L’inscription a été vérifiée.', '登録を確認しました。'));
    finally
      LResult.Free;
    end;
    Reload;
    FStatus.Caption := LMessage;
  except
    Reload;
    FStatus.Caption := DAIText(
      'Die Registrierung konnte nicht entfernt werden. Erneut suchen und den aktuellen Zustand prüfen.',
      'Could not remove the registration. Search again and review its current state.',
      'Impossible de supprimer l’inscription. Relancez la recherche et vérifiez son état actuel.',
      '登録を削除できませんでした。再検索して現在の状態を確認してください。');
  end;
end;

procedure AddIndentedLines(const ALines: TStrings; const AText: string);
var
  LLine: string;
  LParts: TStringList;
begin
  LParts := TStringList.Create;
  try
    LParts.Text := AText;
    for LLine in LParts do
      if Trim(LLine) <> '' then
        ALines.Add('    ' + Trim(LLine));
  finally
    LParts.Free;
  end;
end;

function NewLabel(const AParent: TWinControl; const ACaption: string; const ALeft: Integer; const ATop: Integer): TLabel;
begin
  Result := TLabel.Create(AParent);
  Result.Parent := AParent;
  Result.Caption := ACaption;
  Result.Left := ALeft;
  Result.Top := ATop;
  Result.AutoSize := True;
end;

function NewWrappedLabel(const AParent: TWinControl; const ACaption: string; const ALeft, ATop, AWidth, AHeight: Integer): TLabel;
begin
  Result := NewLabel(AParent, ACaption, ALeft, ATop);
  Result.AutoSize := False;
  Result.WordWrap := True;
  Result.SetBounds(ALeft, ATop, AWidth, AHeight);
end;

function PermissionCategoryCaption(const ACategory: TDAIPermissionCategory): string;
begin
  case ACategory of
    pcReferenceRead:
      Result := DAIText('Delphi-/GetIt-Sourcen und IDE-Optionen lesen', 'Read Delphi/GetIt sources and IDE settings',
        'Lire les sources Delphi/GetIt et les paramètres IDE', 'Delphi/GetItソースとIDE設定の読み取り');
    pcIDEOptions:
      Result := DAIText('IDE-Optionen ändern', 'Change IDE settings', 'Modifier les paramètres IDE', 'IDE設定の変更');
    pcProjectRead:
      Result := DAIText('Projekt und Projektdateien lesen', 'Read project and project files',
        'Lire le projet et ses fichiers', 'プロジェクトとプロジェクトファイルの読み取り');
    pcProjectWrite:
      Result := DAIText('Projekt und Projektdateien ändern', 'Change project and project files',
        'Modifier le projet et ses fichiers', 'プロジェクトとプロジェクトファイルの変更');
    pcCompile:
      Result := DAIText('Kompilieren', 'Compile', 'Compiler', 'コンパイル');
    pcExecute:
      Result := DAIText('Projekt ausführen und debuggen', 'Run and debug project',
        'Exécuter et déboguer le projet', 'プロジェクトの実行とデバッグ');
  else
    Result := DAIText('Unbekannte Funktionalität', 'Unknown functionality', 'Fonctionnalité inconnue', '不明な機能');
  end;
end;

var
  GOptionsWheelHook: HHOOK;
  GOptionsWheelWindows: Integer;
  GOptionsWheelShuttingDown: Boolean;

procedure RemoveOptionsWheelHook;
begin
  if GOptionsWheelHook = 0 then
    Exit;
  if UnhookWindowsHookEx(GOptionsWheelHook) or (GetLastError = ERROR_INVALID_HOOK_HANDLE) then
    GOptionsWheelHook := 0;
end;

procedure ShutdownDAIOptionsWheelRouting;
begin
  // Block HWND recreation before teardown waits pump messages or synchronized work.
  GOptionsWheelShuttingDown := True;
  RemoveOptionsWheelHook;
  GOptionsWheelWindows := 0;
end;

function FindVisibleOptionsFrame(const AParent: TWinControl): TDAIOptionsFrame;
var
  LIndex: Integer;
begin
  if not AParent.Visible then
    Exit(nil);
  if AParent is TDAIOptionsFrame then
    Exit(TDAIOptionsFrame(AParent));
  for LIndex := 0 to AParent.ControlCount - 1 do
    if AParent.Controls[LIndex] is TWinControl then
    begin
      Result := FindVisibleOptionsFrame(TWinControl(AParent.Controls[LIndex]));
      if Assigned(Result) then
        Exit;
    end;
  Result := nil;
end;

procedure RouteOptionsWheel(var AMessage: TMsg);
var
  LRoot: HWND;
  LTarget, LControl: TWinControl;
  LViewport: TScrollBox;
  LFrame: TDAIOptionsFrame;
  LPoint: TSmallPoint;
begin
  if (AMessage.message <> WM_MOUSEWHEEL) or (LoWord(AMessage.wParam) <> 0) or (GetCapture <> 0) then
    Exit;
  LPoint := TSmallPoint(Longint(AMessage.lParam));
  LTarget := FindVCLWindow(Point(LPoint.X, LPoint.Y));
  if not Assigned(LTarget) then
    Exit;
  LRoot := GetAncestor(AMessage.hwnd, GA_ROOT);
  // The IDE can leave keyboard focus in the tree. Route only within that same dialog.
  if (LRoot = 0) or (LRoot <> GetAncestor(LTarget.Handle, GA_ROOT)) or not IsWindowEnabled(LRoot) then
    Exit;

  LViewport := nil;
  LControl := LTarget;
  while Assigned(LControl) and not (LControl is TDAIOptionsFrame) do
  begin
    if (LControl is TScrollBox) and not Assigned(LViewport) then
      LViewport := TScrollBox(LControl);
    LControl := LControl.Parent;
  end;
  LFrame := TDAIOptionsFrame(LControl);
  // In the IDE the gutter can belong to the containing options viewport.
  if not Assigned(LFrame) and Assigned(LViewport) then
    LFrame := FindVisibleOptionsFrame(LViewport);
  if not Assigned(LFrame) then
    Exit;
  if not LFrame.Showing then
    Exit;

  LControl := FindControl(GetFocus);
  if LControl is TCustomComboBox then
    if TCustomComboBox(LControl).DroppedDown then
      Exit;
  if LTarget is TCustomComboBox then
    if TCustomComboBox(LTarget).DroppedDown then
      Exit;
  if (LTarget is TCustomComboBox) or (LTarget is TCustomMemo) then
    AMessage.hwnd := LTarget.Handle
  else
  begin
    // Bypass VCL mouse redispatch to graphics controls and the focused control.
    AMessage.hwnd := LFrame.Handle;
    AMessage.message := WM_DAI_OPTIONS_WHEEL;
  end;
end;

function OptionsWheelHook(ACode: Integer; AWParam: WPARAM; ALParam: LPARAM): LRESULT; stdcall;
begin
  if not GOptionsWheelShuttingDown and (ACode = HC_ACTION) and (AWParam = PM_REMOVE) and (ALParam <> 0) then
    try
      RouteOptionsWheel(PMsg(ALParam)^);
    except
      // Keep dispatching the original message if a control cannot be inspected.
    end;
  Result := CallNextHookEx(0, ACode, AWParam, ALParam);
end;

procedure TDAIOptionsFrame.CreateWnd;
begin
  inherited;
  UpdateServerStatusTimer;
  if GOptionsWheelShuttingDown or FWheelHookRegistered or (csDesigning in ComponentState) or (GetCurrentThreadId <> MainThreadID) then
    Exit;
  if GOptionsWheelHook = 0 then
    GOptionsWheelHook := SetWindowsHookEx(WH_GETMESSAGE, @OptionsWheelHook, 0, MainThreadID);
  FWheelHookRegistered := GOptionsWheelHook <> 0;
  if FWheelHookRegistered then
    Inc(GOptionsWheelWindows);
end;

procedure TDAIOptionsFrame.CMShowingChanged(var Message: TMessage);
begin
  inherited;
  UpdateServerStatusTimer;
end;

procedure TDAIOptionsFrame.UpdateServerStatusTimer;
begin
  if GOptionsWheelShuttingDown or (csDesigning in ComponentState) or (csDestroying in ComponentState) or
    not Showing or not Assigned(FServerStatusMemo) or not HandleAllocated then
  begin
    StopServerStatusTimer;
    Exit;
  end;
  RefreshServerStatus;
  SetTimer(Handle, CServerStatusTimerID, CServerStatusIntervalMs, nil);
end;

procedure TDAIOptionsFrame.StopServerStatusTimer;
begin
  if HandleAllocated then
    KillTimer(Handle, CServerStatusTimerID);
end;

procedure TDAIOptionsFrame.WMServerStatusTimer(var Message: TWMTimer);
begin
  if Message.TimerID <> CServerStatusTimerID then
  begin
    inherited;
    Exit;
  end;
  if GOptionsWheelShuttingDown or (csDestroying in ComponentState) or not Showing then
    StopServerStatusTimer
  else
    RefreshServerStatus;
  Message.Result := 0;
end;

procedure TDAIOptionsFrame.DetachWheelHook;
begin
  FWheelRemainder := 0;
  if not FWheelHookRegistered then
    Exit;
  FWheelHookRegistered := False;
  if GOptionsWheelWindows > 0 then
    Dec(GOptionsWheelWindows);
  if GOptionsWheelWindows = 0 then
    RemoveOptionsWheelHook;
end;

procedure TDAIOptionsFrame.DestroyWnd;
begin
  StopServerStatusTimer;
  DetachWheelHook;
  inherited;
end;

procedure TDAIOptionsFrame.WMNCDestroy(var Message: TWMNCDestroy);
begin
  // Parent HWND destruction and TWinControl.Destroy can bypass DestroyWnd.
  StopServerStatusTimer;
  DetachWheelHook;
  inherited;
end;

destructor TDAIOptionsFrame.Destroy;
begin
  StopServerStatusTimer;
  DetachWheelHook;
  inherited;
end;

class procedure TDAIOptionsFrame.Shutdown;
begin
  ShutdownDAIOptionsWheelRouting;
end;

{$IFDEF DAI_OPTIONS_TEST}
class function TDAIOptionsFrame.TestWheelHook: NativeUInt;
begin
  Result := GOptionsWheelHook;
end;
{$ENDIF}

function TDAIOptionsFrame.WheelScrollHost: TScrollingWinControl;
var
  LControl: TWinControl;
begin
  LControl := Self;
  while Assigned(LControl) do
  begin
    if (LControl = Self) or (LControl is TScrollBox) then
    begin
      Result := TScrollingWinControl(LControl);
      if Result.VertScrollBar.Visible and (Result.VertScrollBar.Range > Result.ClientHeight) then
        Exit;
    end;
    LControl := LControl.Parent;
  end;
  Result := nil;
end;

procedure TDAIOptionsFrame.ScrollWheel(AWheelDelta: Integer);
var
  LHost: TScrollingWinControl;
  LLines: DWORD;
  LDetents, LStep, LPrevious: Integer;
  LPosition: Int64;
begin
  LHost := WheelScrollHost;
  if not Assigned(LHost) then
    Exit;
  Inc(FWheelRemainder, AWheelDelta);
  LDetents := FWheelRemainder div WHEEL_DELTA;
  FWheelRemainder := FWheelRemainder mod WHEEL_DELTA;
  if LDetents = 0 then
    Exit;
  if not SystemParametersInfo(SPI_GETWHEELSCROLLLINES, 0, @LLines, 0) then
    LLines := 3;
  if LLines = WHEEL_PAGESCROLL then
    LStep := LHost.ClientHeight
  else
  begin
    LPosition := Int64(LLines) * MulDiv(16, LHost.CurrentPPI, 96);
    if LPosition > LHost.ClientHeight then
      LPosition := LHost.ClientHeight;
    LStep := Integer(LPosition);
  end;
  LPrevious := LHost.VertScrollBar.Position;
  LPosition := Int64(LPrevious) - Int64(LDetents) * LStep;
  if LPosition < 0 then
    LPosition := 0
  else if LPosition > LHost.VertScrollBar.Range then
    LPosition := LHost.VertScrollBar.Range;
  LHost.VertScrollBar.Position := Integer(LPosition);
  if LHost.VertScrollBar.Position <> LPrevious then
    // Refresh the themed scrollbar after updating the VCL position.
    LHost.Perform(WM_VSCROLL, SB_ENDSCROLL, 0);
end;

procedure TDAIOptionsFrame.WMOptionsWheel(var Message: TWMMouseWheel);
begin
  if not GOptionsWheelShuttingDown and Showing then
    ScrollWheel(Message.WheelDelta);
  Message.Result := 1;
end;

procedure TDAIOptionsFrame.WMMouseWheel(var Message: TWMMouseWheel);
begin
  if Message.Keys = 0 then
  begin
    ScrollWheel(Message.WheelDelta);
    Message.Result := 1;
  end
  else
    inherited;
end;

constructor TDAIOptionsFrame.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  AutoScroll := True;
  FLoadedAllowIDEStartStop := True;
  BuildControls;
end;

procedure DrawPermissionGlyph(const ABitmap: TBitmap);
begin
  ABitmap.PixelFormat := pf24bit;
  ABitmap.SetSize(16, 16);
  with ABitmap.Canvas do
  begin
    Brush.Color := clBtnFace;
    FillRect(Rect(0, 0, 16, 16));
    Pen.Style := psClear;
    Brush.Color := $0048C8F0;
    Polygon([Point(2, 2), Point(13, 2), Point(13, 9), Point(8, 14), Point(2, 9)]);
    Brush.Color := $00D09040;
    Polygon([Point(2, 2), Point(8, 2), Point(8, 14), Point(2, 9)]);
    Pen.Style := psSolid;
    Pen.Color := clGrayText;
    Brush.Style := bsClear;
    Polygon([Point(2, 2), Point(13, 2), Point(13, 9), Point(8, 14), Point(2, 9)]);
    Brush.Style := bsSolid;
  end;
end;

procedure TDAIOptionsFrame.AddPermissionRow(const AParent: TWinControl; const ACategory: TDAIPermissionCategory; var ATop: Integer);
var
  LButton: TBitBtn;
  LComboBox: TComboBox;
  LLeft: Integer;
  LName: string;
  LScope: TDAIPermissionScope;
begin
  NewWrappedLabel(AParent, PermissionCategoryCaption(ACategory), 24, ATop + 2, 284, 44);
  for LScope := Low(TDAIPermissionScope) to High(TDAIPermissionScope) do
  begin
    if LScope = psGlobal then
      LLeft := 320
    else
      LLeft := 548;
    LName := 'DAIPermission' + IfThen(LScope = psGlobal, 'Global', 'Project') + IntToStr(Ord(ACategory));
    LComboBox := TComboBox.Create(AParent);
    LComboBox.Parent := AParent;
    LComboBox.Name := LName + 'ComboBox';
    LComboBox.SetBounds(LLeft, ATop, 190, 24);
    LComboBox.Style := csDropDownList;
    PopulatePermissionCombo(LComboBox);
    if LScope = psProject then
      LComboBox.Items.Add(IfThen(DAIPermissionCategoryIsGlobal(ACategory), DAIText('Nur global', 'Global only', 'Globale uniquement', 'グローバルのみ'), DAIText('Default',
        'Default', 'Par défaut', '既定')))
    else
      LComboBox.Items[4] := DAIText('Für diese IDE-Sitzung', 'For this IDE session', 'Pour cette session IDE', 'このIDEセッション中');
    LComboBox.Tag := Ord(LScope) * (Ord(High(TDAIPermissionCategory)) + 1) + Ord(ACategory);
    LComboBox.ShowHint := True;
    LComboBox.OnChange := PermissionChanged;
    FPermissionComboBoxes[LScope, ACategory] := LComboBox;
  end;
  LButton := TBitBtn.Create(AParent);
  LButton.Parent := AParent;
  LButton.Name := 'DAIPermission' + IntToStr(Ord(ACategory)) + 'DialogButton';
  LButton.Caption := ''; // SetName supplies a caption; keep only the shield glyph.
  LButton.SetBounds(744, ATop - 1, 24, 24);
  LButton.Tag := Ord(ACategory);
  LButton.Hint := PermissionCategoryCaption(ACategory) + DAIText(' – Berechtigung auswählen', ' – Select permission', ' – Choisir une autorisation', ' – 権限を選択');
  LButton.ShowHint := True;
  DrawPermissionGlyph(LButton.Glyph);
  LButton.OnClick := PermissionDialogClicked;
  FPermissionButtons[ACategory] := LButton;
  Inc(ATop, 50);
end;

function TDAIOptionsFrame.NewStatusMemo(const AName: string; const ATop, AWidth, AHeight: Integer): TMemo;
begin
  Result := TMemo.Create(Self);
  Result.Name := AName;
  Result.Parent := Self;
  Result.SetBounds(24, ATop, AWidth, AHeight);
  Result.BorderStyle := bsSingle;
  Result.ParentColor := True;
  Result.ReadOnly := True;
  Result.TabStop := True;
  Result.HideSelection := False;
  Result.ScrollBars := ssVertical;
  Result.WordWrap := True;
  Result.WantReturns := False;
  Result.WantTabs := False;
  Result.OnKeyDown := StatusMemoKeyDown;
  Result.Hint := DAIText(
    'Text markieren und mit Strg+C kopieren; Strg+A markiert den gesamten Statustext.',
    'Select text and press Ctrl+C to copy; Ctrl+A selects the complete status text.',
    'Sélectionnez le texte et appuyez sur Ctrl+C pour le copier ; Ctrl+A sélectionne tout le texte d’état.',
    'テキストを選択してCtrl+Cでコピーします。Ctrl+Aで状態テキスト全体を選択できます。');
  Result.ShowHint := True;
end;

procedure TDAIOptionsFrame.StatusMemoKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Sender is TMemo) and (Key = Ord('A')) and (Shift = [ssCtrl]) then
  begin
    TMemo(Sender).SelectAll;
    Key := 0;
  end;
end;

procedure TDAIRegistrationPanel.Paint;
var LRect: TRect;
begin
  inherited;
  if Focused then
  begin
    LRect := ClientRect;
    InflateRect(LRect, -3, -3);
    DrawFocusRect(Canvas.Handle, LRect);
  end;
end;

procedure TDAIRegistrationPanel.DoEnter;
begin
  inherited;
  Invalidate;
end;

procedure TDAIRegistrationPanel.DoExit;
begin
  inherited;
  Invalidate;
end;

function ClientRegistrationStatusText(const AStatus: string): string;
begin
  Result := AStatus;
  if Result = 'registered' then Result := DAIText('registriert', 'registered', 'inscrit', '登録済み')
  else if Result = 'unregistered' then Result := DAIText('deregistriert', 'unregistered', 'désinscrit', '登録解除済み')
  else if Result = 'not_registered' then Result := DAIText('nicht registriert', 'not registered', 'non inscrit', '未登録')
  else if Result = 'needs_update' then Result := DAIText('Registrierung muss aktualisiert werden', 'registration needs updating', 'inscription à mettre à jour', '登録の更新が必要')
  else if Result = 'not_detected' then Result := DAIText('nicht erkannt', 'not detected', 'non détecté', '未検出')
  else if Result = 'unsupported' then Result := DAIText('manuelle Einrichtung erforderlich', 'manual setup required', 'configuration manuelle requise', '手動設定が必要')
  else if Result = 'manual_configuration' then Result := DAIText('manuelle Einrichtung erforderlich', 'manual setup required', 'configuration manuelle requise', '手動設定が必要')
  else if Result = 'configured' then Result := DAIText('registriert', 'registered', 'inscrit', '登録済み')
  else if Result = 'configured_pending' then Result := DAIText('registriert; Verwaltungsabschluss offen', 'registered; management finalization pending',
    'inscrit ; finalisation de la gestion en attente', '登録済み。管理処理の完了待ち')
  else if Result = 'removed' then Result := DAIText('deregistriert', 'unregistered', 'désinscrit', '登録解除済み')
  else if Result = 'unchanged' then Result := DAIText('unverändert', 'unchanged', 'inchangé', '変更なし')
  else if Result = 'conflict' then Result := DAIText('Konflikt', 'conflict', 'conflit', '競合')
  else if Result = 'missing_bridge' then Result := DAIText('Delphi-Brücke fehlt', 'Delphi bridge missing', 'passerelle Delphi absente', 'Delphiブリッジがありません')
  else if Result = 'error' then Result := DAIText('Fehler', 'error', 'erreur', 'エラー');
end;

procedure SetRegistrationPanel(const APanel: TPanel; const AState: TDAIRegistrationPanelState; const AHint: string);
begin
  APanel.Font.Color := clBlack;
  case AState of
    rpsNotDetected: begin APanel.Color := clGray; APanel.Font.Color := clWhite; end;
    rpsInactive: APanel.Color := clSilver;
    rpsError: APanel.Color := RGB(235, 110, 110);
    rpsWarning: APanel.Color := RGB(255, 220, 100);
    rpsCurrent: APanel.Color := RGB(130, 210, 140);
    rpsManual: APanel.Color := RGB(110, 180, 240);
  end;
  APanel.Hint := AHint;
end;

procedure TDAIOptionsFrame.BuildClientStatusPanels(var ATop: Integer);
var LIndex: Integer; LPanel: TDAIRegistrationPanel;
begin
  for LIndex := Low(FClientStatusPanels) to High(FClientStatusPanels) do
  begin
    LPanel := TDAIRegistrationPanel.Create(Self);
    LPanel.Name := 'DAIClientStatusPanel' + IntToStr(LIndex);
    LPanel.Parent := Self;
    LPanel.SetBounds(24 + LIndex * 56, ATop, 50, 28);
    LPanel.Caption := CRegistrationShortNames[LIndex];
    LPanel.Font.Style := [fsBold];
    LPanel.ParentBackground := False;
    LPanel.StyleElements := [];
    LPanel.BevelOuter := bvRaised;
    LPanel.TabStop := True;
    LPanel.Tag := LIndex;
    LPanel.Cursor := crHandPoint;
    LPanel.ShowHint := True;
    LPanel.OnClick := ClientStatusClicked;
    LPanel.OnKeyDown := ClientStatusKeyDown;
    FClientStatusPanels[LIndex] := LPanel;
    SetRegistrationPanel(LPanel, rpsInactive, '');
  end;
  FDAIActivationStatusPanel := TPanel.Create(Self);
  FDAIActivationStatusPanel.Name := 'DAIActivationStatusPanel';
  FDAIActivationStatusPanel.Parent := Self;
  FDAIActivationStatusPanel.SetBounds(24 + Length(FClientStatusPanels) * 56 + 12, ATop, 60, 28);
  FDAIActivationStatusPanel.Caption := CDAIName;
  FDAIActivationStatusPanel.Font.Style := [fsBold];
  FDAIActivationStatusPanel.ParentBackground := False;
  FDAIActivationStatusPanel.StyleElements := [];
  FDAIActivationStatusPanel.BevelOuter := bvRaised;
  FDAIActivationStatusPanel.ShowHint := True;
  SetRegistrationPanel(FDAIActivationStatusPanel, rpsInactive, '');
  Inc(ATop, 36);
end;

procedure TDAIOptionsFrame.UpdateClientStatusPanels(const AStatus: TJSONObject; const AReset: Boolean);
var
  LValue: TJSONValue;
  LClients: TJSONArray;
  LClient, LCodex: TJSONObject;
  LIndex: Integer;
  LState: TDAIRegistrationPanelState;
  LId, LStatus, LHint, LWarning: string;
  LRegistered, LLegacy: Boolean;
begin
  if AReset then
    for LIndex := 0 to 8 do
      SetRegistrationPanel(FClientStatusPanels[LIndex], rpsNotDetected,
        CRegistrationLabels[LIndex] + sLineBreak + ClientRegistrationStatusText('not_detected'));
  LClients := AStatus.GetValue<TJSONArray>('clients', nil);
  if Assigned(LClients) then
    for LValue in LClients do
    begin
      if not (LValue is TJSONObject) then Continue;
      LClient := TJSONObject(LValue);
      LId := LClient.GetValue<string>('id', '');
      LIndex := IndexText(LId, CRegistrationClients);
      if (LIndex < 0) or (LIndex > 8) then Continue;
      LStatus := LClient.GetValue<string>('status', '');
      LRegistered := LClient.GetValue<Boolean>('registered', (LStatus = 'registered') or (LStatus = 'configured'));
      LState := rpsWarning;
      LWarning := '';
      if MatchText(LStatus, ['needs_update', 'conflict', 'missing_bridge', 'error']) then LState := rpsError
      else if LStatus = 'not_detected' then LState := rpsNotDetected
      else if MatchText(LStatus, ['manual_configuration', 'unsupported']) then LState := rpsInactive
      else if LStatus = 'configured_pending' then LState := rpsWarning
      else if MatchText(LStatus, ['registered', 'configured', 'unchanged']) then
      begin
        if LRegistered then LState := rpsCurrent else LState := rpsInactive;
      end
      else if MatchText(LStatus, ['not_registered', 'unregistered', 'removed']) then LState := rpsInactive;
      if LClient.TryGetValue<TJSONObject>('codex', LCodex) then
      begin
        LLegacy := LCodex.GetValue<Boolean>('legacy_codex_entry_registered', False);
        if LRegistered or LLegacy then
        begin
          if not LCodex.GetValue<Boolean>('bridge_exists', False) then
          begin
            LState := rpsError;
            LWarning := ClientRegistrationStatusText('missing_bridge');
          end;
          if not LCodex.GetValue<Boolean>('skill_current', False) or LLegacy or
            LCodex.GetValue<Boolean>('legacy_skill_registered', False) or
            (LCodex.GetValue<Boolean>('skill_file_exists', False) and not LCodex.GetValue<Boolean>('skill_managed', False)) then
          begin
            if LWarning <> '' then LWarning := LWarning + sLineBreak;
            LWarning := LWarning + DAIText('Delphi-Skill oder alte Registrierung prüfen; Neuregistrierung empfohlen.',
              'Check the Delphi skill or legacy registration; registering again is recommended.',
              'Vérifiez le skill Delphi ou l’ancienne inscription ; une réinscription est recommandée.',
              'Delphiスキルまたは古い登録を確認してください。再登録をお勧めします。');
          end;
        end;
        if (LCodex.GetValue<string>('codex_registration_error', '') <> '') or LCodex.GetValue<Boolean>('unmanaged_entry_present', False) then
        begin
          if LWarning <> '' then LWarning := LWarning + sLineBreak;
          LWarning := LWarning + DAIText('Vorhandene Codex-Registrierung prüfen.', 'Check the existing Codex registration.',
            'Vérifiez l’inscription Codex existante.', '既存のCodex登録を確認してください。');
        end;
        if (LWarning <> '') and (LState <> rpsError) then LState := rpsWarning;
      end;
      LHint := CRegistrationLabels[LIndex] + sLineBreak + ClientRegistrationStatusText(LStatus);
      if LWarning <> '' then LHint := LHint + sLineBreak + LWarning;
      if LClient.GetValue<string>('message', '') <> '' then LHint := LHint + sLineBreak + LClient.GetValue<string>('message');
      SetRegistrationPanel(FClientStatusPanels[LIndex], LState, LHint);
    end;
  UpdateManualClientStatusPanels;
end;

procedure TDAIOptionsFrame.UpdateManualClientStatusPanels;

  procedure ShowManual(const AIndex: Integer; const AActive: Boolean; const ALabel: string);
  var LState: TDAIRegistrationPanelState; LHint: string;
  begin
    LState := rpsInactive;
    if AActive then
    begin
      LState := rpsManual;
      LHint := DAIText('Manuell eingerichtet (Bestätigung). DAI kann die Registrierung nicht automatisch prüfen.',
        'Manually configured (acknowledged). DAI cannot verify the registration automatically.',
        'Configuré manuellement (confirmé). DAI ne peut pas vérifier automatiquement l’inscription.',
        '手動設定済み（確認済み）。DAIは登録を自動検証できません。');
    end
    else LHint := ClientRegistrationStatusText('not_registered');
    SetRegistrationPanel(FClientStatusPanels[AIndex], LState, ALabel + sLineBreak + LHint);
  end;

begin
  if not Assigned(FManualClientRegistrationCheckBox) then Exit;
  ShowManual(3, FManualEigentCheckBox.Checked, 'Eigent');
  ShowManual(5, FManualGeminiDesktopCheckBox.Checked, 'Gemini Desktop');
  ShowManual(9, FManualClientRegistrationCheckBox.Checked, DAIText('Manuell', 'Manual', 'Manuel', '手動'));
end;

procedure TDAIOptionsFrame.ClientStatusClicked(Sender: TObject);
var LIndex: Integer;
begin
  LIndex := TPanel(Sender).Tag;
  if LIndex = 9 then
  begin
    if FManualClientRegistrationCheckBox.CanFocus then FManualClientRegistrationCheckBox.SetFocus;
    Exit;
  end;
  FClientComboBox.ItemIndex := LIndex + 1;
  ClientChanged(FClientComboBox);
end;

procedure TDAIOptionsFrame.ClientStatusKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key = VK_RETURN) or (Key = VK_SPACE) then
  begin
    ClientStatusClicked(Sender);
    Key := 0;
  end;
end;

function TDAIOptionsFrame.SelectedManualClients: string;
begin
  Result := '';
  if FManualEigentCheckBox.Checked then Result := 'eigent';
  if FManualGeminiDesktopCheckBox.Checked then
  begin
    if Result <> '' then Result := Result + ';';
    Result := Result + 'gemini-desktop';
  end;
end;

procedure TDAIOptionsFrame.LoadManualClientsDraft(const AClients: string);
begin
  FManualEigentCheckBox.Checked := Pos(';eigent;', ';' + AClients + ';') > 0;
  FManualGeminiDesktopCheckBox.Checked := Pos(';gemini-desktop;', ';' + AClients + ';') > 0;
end;

procedure TDAIOptionsFrame.ManualRegistrationChanged(Sender: TObject);
begin
  if FLoadingConnectionSettings then Exit;
  FManualRegistrationDraft[FDisplayedSharedConnectionSettings] := FManualClientRegistrationCheckBox.Checked;
  FManualClientsDraft[FDisplayedSharedConnectionSettings] := SelectedManualClients;
  UpdateManualClientStatusPanels;
end;

procedure TDAIOptionsFrame.BuildControls;
var
  LCategory: TDAIPermissionCategory;
  LInfoLabel: TLabel;
  LTop: Integer;
begin
  LTop := 18;
  NewLabel(Self, DAIText('Version', 'Version', 'Version', 'バージョン') + ' ' + CDAIVersion, 16, LTop);
  Inc(LTop, 26);

  with NewLabel(Self, DAIText('KI-Client- und Skill-Registrierung', 'AI client and skill registration', 'Inscription des clients IA et du skill', 'AIクライアントとスキルの登録'), 16, LTop) do
  begin
    Name := 'DAIRegistrationHeading';
    Font.Style := [fsBold];
  end;
  Inc(LTop, 30);

  FClientComboBox := TComboBox.Create(Self);
  FClientComboBox.Parent := Self;
  FClientComboBox.Name := 'DAIClientComboBox';
  FClientComboBox.Left := 24;
  FClientComboBox.Top := LTop;
  FClientComboBox.Width := 330;
  FClientComboBox.Style := csDropDownList;
  FClientComboBox.Items.Add(DAIText('Alle erkannten Clients', 'All detected clients', 'Tous les clients détectés', '検出されたすべてのクライアント'));
  FClientComboBox.Items.Add('Codex');
  FClientComboBox.Items.Add('Claude Code (CLI / VS Code)');
  FClientComboBox.Items.Add('Claude Desktop');
  FClientComboBox.Items.Add('Eigent');
  FClientComboBox.Items.Add('Gemini CLI / Code Assist');
  FClientComboBox.Items.Add('Gemini Desktop');
  FClientComboBox.Items.Add('Hermes');
  FClientComboBox.Items.Add('LM Studio');
  FClientComboBox.Items.Add('OpenClaw');
  FClientComboBox.ItemIndex := 0;
  FClientComboBox.OnChange := ClientChanged;
  Inc(LTop, 34);

  FRegisterButton := TButton.Create(Self);
  FRegisterButton.Parent := Self;
  FRegisterButton.Name := 'DAIRegisterButton';
  FRegisterButton.Left := 24;
  FRegisterButton.Top := LTop;
  FRegisterButton.Width := 160;
  FRegisterButton.Caption := DAIText('Registrieren', 'Register', 'Inscrire', '登録');
  FRegisterButton.OnClick := RegisterClicked;

  FUnregisterButton := TButton.Create(Self);
  FUnregisterButton.Parent := Self;
  FUnregisterButton.Left := 196;
  FUnregisterButton.Top := LTop;
  FUnregisterButton.Width := 160;
  FUnregisterButton.Caption := DAIText('Deregistrieren', 'Unregister', 'Désinscrire', '登録解除');
  FUnregisterButton.OnClick := UnregisterClicked;

  FShowToolsButton := TButton.Create(Self);
  FShowToolsButton.Parent := Self;
  FShowToolsButton.Name := 'DAIFunctionsButton';
  FShowToolsButton.SetBounds(368, LTop, 280, 28);
  FShowToolsButton.Caption := DAIText('Skill und MCP-Werkzeuge', 'Skill and MCP tools', 'Skill et outils MCP', 'スキルとMCPツール');
  FShowToolsButton.OnClick := ShowToolsClicked;
  Inc(LTop, 36);

  FFindRegistrationsButton := TButton.Create(Self);
  FFindRegistrationsButton.Name := 'DAIFindRegistrationsButton';
  FFindRegistrationsButton.Parent := Self;
  FFindRegistrationsButton.SetBounds(24, LTop, 332, 28);
  FFindRegistrationsButton.Caption := DAIText('Registrierungen suchen und entfernen', 'Find and remove registrations', 'Rechercher et supprimer les inscriptions', '登録の検索と削除');
  FFindRegistrationsButton.Hint := DAIText(
    'Sucht auch DAI-Registrierungen anderer Delphi-Versionen und Profile beim ausgewählten KI-Client.',
    'Also finds DAI registrations for other Delphi versions and profiles in the selected AI client.',
    'Recherche aussi les inscriptions DAI d’autres versions et profils Delphi dans le client IA sélectionné.',
    '選択したAIクライアントで、他のDelphiバージョンとプロファイルのDAI登録も検索します。');
  FFindRegistrationsButton.ShowHint := True;
  FFindRegistrationsButton.OnClick := FindRegistrationsClicked;

  FManualRegistrationButton := TButton.Create(Self);
  FManualRegistrationButton.Name := 'DAIManualRegistrationButton';
  FManualRegistrationButton.Parent := Self;
  FManualRegistrationButton.SetBounds(368, LTop, 280, 28);
  FManualRegistrationButton.Caption := DAIText('Manuell registrieren…', 'Register manually…', 'Inscription manuelle…', '手動で登録…');
  FManualRegistrationButton.Hint := DAIText(
    'Zeigt Verbindungsdaten und Konfigurationsbeispiele für die manuelle Registrierung beim ausgewählten KI-Client.',
    'Shows connection details and configuration examples for manual registration in the selected AI client.',
    'Affiche les données de connexion et des exemples de configuration pour l’inscription manuelle dans le client IA sélectionné.',
    '選択したAIクライアントで手動登録するための接続情報と設定例を表示します。');
  FManualRegistrationButton.ShowHint := True;
  FManualRegistrationButton.OnClick := ManualRegistrationClicked;
  Inc(LTop, 36);

  BuildClientStatusPanels(LTop);
  FClientStatusMemo := NewStatusMemo('DAIClientStatusMemo', LTop, 736, 154);
  Inc(LTop, 164);

  FCodexStatusMemo := NewStatusMemo('DAICodexStatusMemo', LTop, 736, 36);
  Inc(LTop, 40);
  FSkillStatusMemo := NewStatusMemo('DAISkillStatusMemo', LTop, 736, 36);
  Inc(LTop, 44);

  FManualClientRegistrationCheckBox := TCheckBox.Create(Self);
  FManualClientRegistrationCheckBox.Name := 'DAIManualClientRegistrationCheckBox';
  FManualClientRegistrationCheckBox.Parent := Self;
  FManualClientRegistrationCheckBox.SetBounds(24, LTop, 736, 24);
  FManualClientRegistrationCheckBox.Caption := DAIText('Manuell registriert', 'Manually registered', 'Inscrit manuellement', '手動登録済み');
  FManualClientRegistrationCheckBox.Hint := DAIText(
    'Für die ausgewählte Verbindung: Der DAI-Button ignoriert „Nicht registriert“. Hinweise auf veraltete oder fehlerhafte automatisch ' +
      'erkannte Registrierungen bleiben sichtbar. Wird beim Speichern oder Registrieren übernommen.',
    'For the selected connection, the DAI button ignores “Not registered”. Warnings about outdated or faulty automatically detected ' +
      'registrations remain visible. Applied when saving or registering.',
    'Pour la connexion sélectionnée, le bouton DAI ignore « Non inscrit ». Les avertissements concernant les inscriptions détectées ' +
      'automatiquement qui sont obsolètes ou incorrectes restent visibles. Prend effet lors de l’enregistrement ou de l’inscription.',
    '選択した接続では、DAIボタンは「未登録」を無視します。自動検出された登録が古い場合や不正な場合の警告は引き続き表示されます。保存時または登録時に反映されます。');
  FManualClientRegistrationCheckBox.ShowHint := True;
  Inc(LTop, 28);

  FManualEigentCheckBox := TCheckBox.Create(Self);
  FManualEigentCheckBox.Name := 'DAIManualEigentCheckBox';
  FManualEigentCheckBox.Parent := Self;
  FManualEigentCheckBox.SetBounds(24, LTop, 736, 24);
  FManualEigentCheckBox.Caption := DAIText('Eigent manuell eingerichtet', 'Eigent configured manually',
    'Eigent configuré manuellement', 'Eigentを手動設定済み');
  Inc(LTop, 26);
  FManualGeminiDesktopCheckBox := TCheckBox.Create(Self);
  FManualGeminiDesktopCheckBox.Name := 'DAIManualGeminiDesktopCheckBox';
  FManualGeminiDesktopCheckBox.Parent := Self;
  FManualGeminiDesktopCheckBox.SetBounds(24, LTop, 736, 24);
  FManualGeminiDesktopCheckBox.Caption := DAIText('Gemini Desktop manuell eingerichtet', 'Gemini Desktop configured manually',
    'Gemini Desktop configuré manuellement', 'Gemini Desktopを手動設定済み');
  FManualEigentCheckBox.Hint := DAIText('Eigene Bestätigung für die ausgewählte Verbindung; keine automatische Erkennung. Wird beim Speichern oder Registrieren übernommen.',
    'Your acknowledgement for the selected connection; not detected automatically. Applied when saving or registering.',
    'Votre confirmation pour la connexion sélectionnée ; aucune détection automatique. Appliquée lors de l’enregistrement ou de l’inscription.',
    '選択した接続に対する手動確認です。自動検出ではありません。保存時または登録時に反映されます。');
  FManualGeminiDesktopCheckBox.Hint := FManualEigentCheckBox.Hint;
  FManualEigentCheckBox.ShowHint := True;
  FManualGeminiDesktopCheckBox.ShowHint := True;
  FManualClientRegistrationCheckBox.OnClick := ManualRegistrationChanged;
  FManualEigentCheckBox.OnClick := ManualRegistrationChanged;
  FManualGeminiDesktopCheckBox.OnClick := ManualRegistrationChanged;
  Inc(LTop, 42);

  LInfoLabel := NewLabel(
    Self,
    DAIText(
      'Betroffene KI-Clients müssen ihre MCP-Verbindung neu laden oder neu gestartet werden. Hinweis: Nach dem Ändern von Port oder ' +
        'Bearer-Token sowie nach dem Registrieren oder Deregistrieren muss die Codex-App neu gestartet werden.',
      'Affected AI clients must reload their MCP connection or restart. Note: restart the Codex app after changing the port or bearer ' +
        'token, or after registering or unregistering.',
      'Les clients IA concernés doivent recharger leur connexion MCP ou redémarrer. Remarque : redémarrez l’application Codex après ' +
        'toute modification du port ou du jeton Bearer, ou après une inscription ou une désinscription.',
      '対象のAIクライアントでMCP接続を再読み込みするか、クライアントを再起動してください。ポートやBearerトークンの変更、登録、登録解除の後は、Codexアプリを再起動してください。'),
    24,
    LTop
  );
  LInfoLabel.Name := 'DAIRegistrationRestartNotice';
  LInfoLabel.AutoSize := False;
  LInfoLabel.WordWrap := True;
  LInfoLabel.Width := 760;
  LInfoLabel.Height := 60;
  LInfoLabel.Font.Style := [fsBold];
  LInfoLabel.Font.Color := clGrayText;
  Inc(LTop, 76);

  with NewLabel(Self, DAIText('Berechtigungen', 'Permissions', 'Autorisations', '権限'), 16, LTop) do
  begin
    Name := 'DAIPermissionsHeading';
    Font.Style := [fsBold];
  end;
  Inc(LTop, 30);

  FProjectLabel := NewLabel(Self, '', 24, LTop);
  FProjectLabel.Width := 744;
  FProjectLabel.AutoSize := False;
  FProjectLabel.WordWrap := True;
  FProjectLabel.Height := 64;
  Inc(LTop, 72);

  NewLabel(Self, DAIText('Global', 'Global', 'Globales', 'グローバル'), 320, LTop + 4);
  FPermissionScopeLabel := NewLabel(Self, '', 548, LTop + 4);
  Inc(LTop, 34);

  for LCategory := Low(TDAIPermissionCategory) to High(TDAIPermissionCategory) do
    AddPermissionRow(Self, LCategory, LTop);

  LInfoLabel := NewLabel(
    Self,
    DAIText(
      'Globale Änderungen setzen die Auswahl für Projekt oder Gruppe auf „Default“. Delphi-Sourcen, GetIt und ' +
        'IDE-Lesezugriffe sind immer erlaubt.',
      'Global changes reset the matching project or group choice to “Default”. Reading Delphi sources, GetIt and IDE settings is ' +
        'always allowed.',
      'Les modifications globales rétablissent le choix correspondant du projet ou groupe sur « Par défaut ». La lecture des sources ' +
        'Delphi, de GetIt et des paramètres IDE est toujours autorisée.',
      'グローバル設定を変更すると、プロジェクトまたはグループの対応する選択は「既定」に戻ります。Delphiソース、GetIt、IDE設定の読み取りは常に許可されます。'),
    24,
    LTop
  );
  LInfoLabel.AutoSize := False;
  LInfoLabel.WordWrap := True;
  LInfoLabel.Width := 760;
  LInfoLabel.Height := 60;
  Inc(LTop, 68);
  CreateWorkspaceControls(LTop);

  with NewLabel(Self, DAIText('MCP-Server', 'MCP server', 'Serveur MCP', 'MCPサーバー'), 16, LTop) do
  begin
    Name := 'DAIServerHeading';
    Font.Style := [fsBold];
  end;
  Inc(LTop, 30);

  FServerEnabledCheckBox := TCheckBox.Create(Self);
  FServerEnabledCheckBox.Parent := Self;
  FServerEnabledCheckBox.Left := 24;
  FServerEnabledCheckBox.Top := LTop;
  FServerEnabledCheckBox.Caption := DAIText(
    'MCP-Server beim IDE-Start automatisch starten',
    'Start the MCP server automatically when the IDE starts',
    'Démarrer automatiquement le serveur MCP au lancement de l’IDE',
    'IDEの起動時にMCPサーバーを自動的に開始する');
  FServerEnabledCheckBox.Width := 736;
  FServerEnabledCheckBox.Height := 36;
  FServerEnabledCheckBox.WordWrap := True;
  Inc(LTop, 44);

  FAllowIDEStartStopCheckBox := TCheckBox.Create(Self);
  FAllowIDEStartStopCheckBox.Parent := Self;
  FAllowIDEStartStopCheckBox.Name := 'DAIAllowIDEStartStopCheckBox';
  FAllowIDEStartStopCheckBox.SetBounds(24, LTop, 736, 36);
  FAllowIDEStartStopCheckBox.WordWrap := True;
  FAllowIDEStartStopCheckBox.Caption := DAIText(
    'KI darf die Delphi-IDE starten und beenden',
    'Allow AI to start and close the Delphi IDE',
    'Autoriser l’IA à démarrer et à fermer l’IDE Delphi',
    'AIによるDelphi IDEの起動と終了を許可する');
  FAllowIDEStartStopCheckBox.Checked := True;
  FAllowIDEStartStopCheckBox.Hint := DAIText(
    'Gilt für alle Delphi-Versionen und Profile dieses Windows-Benutzers. Wird beim Speichern oder Registrieren wirksam. dai_start ' +
      'bleibt für Statusabfragen registriert.',
    'Applies to all Delphi versions and profiles for this Windows user. Takes effect when saving or registering. dai_start remains ' +
      'registered for status queries.',
    'S’applique à toutes les versions et à tous les profils Delphi de cet utilisateur Windows. Prend effet lors de l’enregistrement ou ' +
      'de l’inscription. dai_start reste inscrit pour consulter l’état.',
    'このWindowsユーザーのすべてのDelphiバージョンとプロファイルに適用されます。保存時または登録時に反映されます。状態の照会用にdai_startの登録は維持されます。');
  FAllowIDEStartStopCheckBox.ShowHint := True;
  Inc(LTop, 44);

  FUseSharedConnectionSettingsCheckBox := TCheckBox.Create(Self);
  FUseSharedConnectionSettingsCheckBox.Parent := Self;
  FUseSharedConnectionSettingsCheckBox.Name := 'DAIUseSharedConnectionSettingsCheckBox';
  FUseSharedConnectionSettingsCheckBox.SetBounds(24, LTop, 736, 36);
  FUseSharedConnectionSettingsCheckBox.WordWrap := True;
  FUseSharedConnectionSettingsCheckBox.Caption := DAIText(
    'Verbindungseinstellungen für alle Delphi-Versionen und Profile gemeinsam verwenden',
    'Share connection settings across all Delphi versions and profiles',
    'Partager les paramètres de connexion entre toutes les versions et tous les profils Delphi',
    'すべてのDelphiバージョンとプロファイルで接続設定を共有する');
  FUseSharedConnectionSettingsCheckBox.Checked := True;
  FUseSharedConnectionSettingsCheckBox.Hint := DAIText(
    'Standard: gemeinsame Verbindungseinstellungen für diesen Windows-Benutzer. Ohne Häkchen gelten HTTP-Aktivierung, Port und ' +
      'Bearer-Token für diese Delphi-Version und dieses IDE-Profil. Speichern oder Registrieren übernimmt die Auswahl.',
    'By default, this Windows user shares connection settings. Clear this option to set HTTP activation, port and bearer token ' +
      'for this Delphi version and IDE profile. Save or register to apply the selected settings.',
    'Par défaut, cet utilisateur Windows partage les paramètres de connexion. Décochez cette option pour régler l’activation HTTP, ' +
      'le port et le jeton Bearer pour cette version de Delphi et ce profil IDE. Enregistrez ou inscrivez pour appliquer les paramètres.',
    '既定では、このWindowsユーザーの接続設定を共有します。オフの場合、HTTPの有効化、ポート、BearerトークンはこのDelphiバージョンとIDEプロファイルに適用されます。保存または登録で設定を反映します。');
  FUseSharedConnectionSettingsCheckBox.ShowHint := True;
  FUseSharedConnectionSettingsCheckBox.OnClick := ConnectionSettingsScopeClicked;
  Inc(LTop, 44);

  FHTTPEnabledCheckBox := TCheckBox.Create(Self);
  FHTTPEnabledCheckBox.Parent := Self;
  FHTTPEnabledCheckBox.Name := 'DAIHTTPEnabledCheckBox';
  FHTTPEnabledCheckBox.SetBounds(24, LTop, 736, 36);
  FHTTPEnabledCheckBox.WordWrap := True;
  FHTTPEnabledCheckBox.Caption := DAIText('HTTP-Endpunkt aktivieren', 'Enable HTTP endpoint', 'Activer le point d’accès HTTP', 'HTTPエンドポイントを有効にする');
  FHTTPEnabledCheckBox.Hint := DAIText(
    'Aktiviert für diesen Verbindungsbereich einen HTTP-Endpunkt auf dem lokalen Rechner. Lokale STDIO-Clients verbinden sich über den DAI-Broker.',
    'Enables an HTTP endpoint on this computer for this connection scope. Local STDIO clients connect through the DAI broker.',
    'Active un point d’accès HTTP sur cet ordinateur pour cette connexion. Les clients STDIO locaux se connectent via le broker DAI.',
    'この接続範囲のHTTPエンドポイントをローカルコンピューターで有効にします。ローカルSTDIOクライアントはDAIブローカーを介して接続します。');
  FHTTPEnabledCheckBox.ShowHint := True;
  FHTTPEnabledCheckBox.OnClick := HTTPEnabledClicked;
  Inc(LTop, 44);

  NewLabel(Self, DAIText('Port', 'Port', 'Port', 'ポート'), 24, LTop + 4);
  FPortEdit := TEdit.Create(Self);
  FPortEdit.Parent := Self;
  FPortEdit.Name := 'DAIPortEdit';
  FPortEdit.Left := 160;
  FPortEdit.Top := LTop;
  FPortEdit.Width := 100;
  FPortEdit.NumbersOnly := True;
  with NewLabel(Self, Format(DAIText('Standard: %d', 'Default: %d', 'Par défaut : %d', '既定: %d'), [CDAIDefaultPort]), FPortEdit.Left + FPortEdit.Width + 12, LTop + 4) do
    Font.Color := clGrayText;
  FPortSearchButton := TButton.Create(Self);
  FPortSearchButton.Parent := Self;
  FPortSearchButton.Name := 'DAIPortSearchButton';
  FPortSearchButton.SetBounds(380, LTop - 2, 220, 28);
  FPortSearchButton.Caption := DAIText('Freien Port suchen', 'Find available port', 'Rechercher un port libre', '空きポートを検索');
  FPortSearchButton.Hint := DAIText(
    'Sucht anhand gemeinsamer Reservierungen und einer Windows-TCP-Prüfung. Das Ergebnis ist ein Vorschlag und noch nicht reserviert.',
    'Searches shared reservations and checks Windows TCP. The result is a suggestion and is not yet reserved.',
    'Vérifie les réservations partagées et le port TCP Windows. Le résultat est une proposition non réservée.',
    '共有予約とWindowsのTCPポートを確認します。結果は候補であり、まだ予約されていません。');
  FPortSearchButton.ShowHint := True;
  FPortSearchButton.OnClick := PortSearchClicked;
  FPortEdit.OnChange := PortEditChanged;
  Inc(LTop, 32);

  FPortReservationStatusMemo := NewStatusMemo('DAIPortReservationStatusMemo', LTop, 760, 64);
  Inc(LTop, 68);
  FPortReservationSetupButton := TButton.Create(Self);
  FPortReservationSetupButton.Parent := Self;
  FPortReservationSetupButton.Name := 'DAIPortReservationSetupButton';
  FPortReservationSetupButton.SetBounds(24, LTop, 210, 28);
  FPortReservationSetupButton.Caption := DAIText('Portverwaltung einrichten', 'Set up port management',
    'Configurer la gestion des ports', 'ポート管理を設定');
  FPortReservationSetupButton.OnClick := PortReservationSetupClicked;
  FPortReservationReserveButton := TButton.Create(Self);
  FPortReservationReserveButton.Parent := Self;
  FPortReservationReserveButton.Name := 'DAIPortReservationReserveButton';
  FPortReservationReserveButton.SetBounds(242, LTop, 210, 28);
  FPortReservationReserveButton.Caption := DAIText('Port reservieren', 'Reserve port', 'Réserver un port', 'ポートを予約');
  FPortReservationReserveButton.Hint := DAIText(
    'Reserviert sofort dauerhaft einen Port für diesen Bereich. Den angezeigten Port anschließend speichern und Clients neu registrieren.',
    'Immediately reserves a port for this scope. Save the displayed port and register clients again afterwards.',
    'Réserve immédiatement un port pour cette portée. Enregistrez ensuite le port et réinscrivez les clients.',
    'この範囲のポートを直ちに予約します。その後、表示されたポートを保存し、クライアントを再登録してください。');
  FPortReservationReserveButton.ShowHint := True;
  FPortReservationReserveButton.OnClick := PortReservationReserveClicked;
  FPortReservationReleaseButton := TButton.Create(Self);
  FPortReservationReleaseButton.Parent := Self;
  FPortReservationReleaseButton.Name := 'DAIPortReservationReleaseButton';
  FPortReservationReleaseButton.SetBounds(460, LTop, 210, 28);
  FPortReservationReleaseButton.Caption := DAIText('Port freigeben', 'Release port', 'Libérer le port', 'ポートを解放');
  FPortReservationReleaseButton.OnClick := PortReservationReleaseClicked;
  Inc(LTop, 36);

  NewLabel(Self, DAIText('Bearer-Token', 'Bearer token', 'Jeton Bearer', 'Bearerトークン'), 24, LTop + 4);
  FTokenEdit := TEdit.Create(Self);
  FTokenEdit.Parent := Self;
  FTokenEdit.Left := 160;
  FTokenEdit.Top := LTop;
  FTokenEdit.Width := 330;

  FGenerateTokenButton := TButton.Create(Self);
  FGenerateTokenButton.Parent := Self;
  FGenerateTokenButton.Left := FTokenEdit.Left + FTokenEdit.Width + 12;
  FGenerateTokenButton.Top := LTop;
  FGenerateTokenButton.Width := 158;
  FGenerateTokenButton.Caption := DAIText('Token erzeugen', 'Generate token', 'Générer un jeton', 'トークンを生成');
  FGenerateTokenButton.Hint := DAIText(
    'Erzeugt eine neue GUID. Danach „Registrieren“ und den KI-Client neu starten, damit die neue Verbindung verwendet wird.',
    'Generates a new GUID. Then register and restart the AI client to use the new connection.',
    'Génère un nouvel identifiant GUID. Inscrivez ensuite le client IA et redémarrez-le pour utiliser la nouvelle connexion.',
    '新しいGUIDを生成します。その後、登録を行い、AIクライアントを再起動して新しい接続を使用してください。');
  FGenerateTokenButton.ShowHint := True;
  FGenerateTokenButton.OnClick := GenerateTokenClicked;
  Inc(LTop, 32);

  FServerStatusMemo := NewStatusMemo('DAIServerStatusMemo', LTop, 760, 72);
  Inc(LTop, 76);

  FStartServerButton := TButton.Create(Self);
  FStartServerButton.Parent := Self;
  FStartServerButton.SetBounds(24, LTop, 160, 28);
  FStartServerButton.Caption := DAIText('Server starten', 'Start server', 'Démarrer le serveur', 'サーバーを開始');
  FStartServerButton.Hint := DAIText(
    'Verbindet diese IDE mit dem Broker. Bei aktiviertem HTTP verwendet der Endpunkt den eingetragenen Port und Bearer-Token.',
    'Connects this IDE to the broker. When HTTP is enabled, the endpoint uses the entered port and bearer token.',
    'Connecte cet EDI au broker. Lorsque HTTP est activé, le point d’accès utilise le port et le jeton Bearer saisis.',
    'このIDEをブローカーに接続します。HTTPが有効な場合、入力したポートとBearerトークンを使用します。');
  FStartServerButton.ShowHint := True;
  FStartServerButton.OnClick := StartServerClicked;

  FStopServerButton := TButton.Create(Self);
  FStopServerButton.Parent := Self;
  FStopServerButton.SetBounds(196, LTop, 160, 28);
  FStopServerButton.Caption := DAIText('Server stoppen', 'Stop server', 'Arrêter le serveur', 'サーバーを停止');
  FStopServerButton.Hint := DAIText(
    'Stoppt den Server dieser IDE. Danach kann eine andere IDE ihn manuell starten.',
    'Stops this IDE’s server. Another IDE can then start it manually.',
    'Arrête le serveur de cet IDE. Un autre IDE peut ensuite le démarrer manuellement.',
    'このIDEのサーバーを停止します。その後、別のIDEで手動起動できます。');
  FStopServerButton.ShowHint := True;
  FStopServerButton.OnClick := StopServerClicked;
  Inc(LTop, 36);
  with NewWrappedLabel(Self, DAIText(
    'Starten und Stoppen wirken sofort. „Speichern“ oder „Registrieren“ übernimmt die Verbindungseinstellungen dauerhaft.',
    'Starting or stopping takes effect immediately. Saving or registering stores the connection settings.',
    'Le démarrage et l’arrêt sont immédiats. L’enregistrement ou l’inscription conserve les paramètres de connexion.',
    '開始と停止は即座に反映されます。保存または登録すると接続設定が保存されます。'), 24, LTop, 760, 40) do
    Font.Color := clGrayText;
  Inc(LTop, 48);

  FLoggingCheckBox := TCheckBox.Create(Self);
  FLoggingCheckBox.Parent := Self;
  FLoggingCheckBox.Left := 24;
  FLoggingCheckBox.Top := LTop;
  FLoggingCheckBox.Caption := DAIText(
    'Alle Zugriffspunkte mit IOTAMessageServices.AddTitleMessage protokollieren',
    'Log all access points with IOTAMessageServices.AddTitleMessage',
    'Journaliser tous les points d’accès avec IOTAMessageServices.AddTitleMessage',
    'IOTAMessageServices.AddTitleMessageですべてのアクセスポイントを記録する');
  FLoggingCheckBox.Width := 736;
  FLoggingCheckBox.Height := 36;
  FLoggingCheckBox.WordWrap := True;
  Inc(LTop, 44);

  FUsageLogLink := TLinkLabel.Create(Self);
  FUsageLogLink.Parent := Self;
  FUsageLogLink.Name := 'DAIUsageLogLink';
  FUsageLogLink.SetBounds(24, LTop, 736, 24);
  FUsageLogLink.Caption := DAIText(
    '<a id="usage">Nutzungszähler in der Registry öffnen</a>',
    '<a id="usage">Open usage counters in the registry</a>',
    '<a id="usage">Ouvrir les compteurs d’utilisation dans le Registre</a>',
    '<a id="usage">レジストリで使用回数を表示</a>');
  FUsageLogLink.TabStop := True;
  FUsageLogLink.Hint := DAIText(
    'Lokale Monatszähler für Toolaufrufe aller Delphi-Versionen, einschließlich Status- und Listenabfragen. Es werden keine Inhalte ' +
      'gespeichert oder Daten hochgeladen. Öffnet HKCU\Software\DelphiAI\DAI\UsageLog.',
    'Local monthly tool-call counters for all Delphi versions, including status and list queries. No content is saved and no data is ' +
      'uploaded. Opens HKCU\Software\DelphiAI\DAI\UsageLog.',
    'Compteurs mensuels locaux des appels d’outils de toutes les versions Delphi, y compris les consultations d’état et de listes. ' +
      'Aucun contenu n’est enregistré et aucune donnée n’est envoyée. Ouvre HKCU\Software\DelphiAI\DAI\UsageLog.',
    '状態や一覧の照会を含む、すべてのDelphiバージョンのツール呼び出し回数を月別にローカルで記録します。内容の保存やデータの送信は行いません。HKCU\Software\DelphiAI\DAI\UsageLogを開きます。');
  FUsageLogLink.ShowHint := True;
  FUsageLogLink.OnLinkClick := UsageLogLinkClicked;
  Inc(LTop, 26);
  with NewWrappedLabel(Self, DAIText(
    'Toolaufrufe werden lokal je Monat gezählt, unabhängig vom Zugriffsprotokoll. Keine Inhalte, kein Upload.',
    'Tool calls are counted locally each month, independently of access logging. No content, no upload.',
    'Les appels d’outils sont comptés localement par mois, indépendamment du journal d’accès. Aucun contenu ni envoi.',
    'ツール呼び出し回数はアクセスログとは別に月ごとにローカルで記録されます。内容の保存や送信はありません。'), 24, LTop, 760, 40) do
    Font.Color := clGrayText;
  Inc(LTop, 48);

  with NewLabel(Self, DAIText('Zusätzliche schreibgeschützte Verzeichnisse', 'Additional read-only directories', 'Répertoires supplémentaires en lecture seule',
    '追加の読み取り専用ディレクトリ'), 16, LTop) do
  begin
    Name := 'DAIDirectoriesHeading';
    Font.Style := [fsBold];
  end;
  Inc(LTop, 28);

  FDirectoryHintLabel := NewWrappedLabel(Self, '', 24, LTop, 736, 40);
  Inc(LTop, 48);

  FDirectoriesMemo := TMemo.Create(Self);
  FDirectoriesMemo.Parent := Self;
  FDirectoriesMemo.Name := 'DAIDirectoriesMemo';
  FDirectoriesMemo.Left := 24;
  FDirectoriesMemo.Top := LTop;
  FDirectoriesMemo.Width := 636;
  FDirectoriesMemo.Height := 100;
  FDirectoriesMemo.ScrollBars := ssVertical;
  FDirectoriesMemo.WordWrap := False;
  Inc(LTop, 108);

  FDirectoriesAlwaysAllowedCheckBox := TCheckBox.Create(Self);
  FDirectoriesAlwaysAllowedCheckBox.Parent := Self;
  FDirectoriesAlwaysAllowedCheckBox.Name := 'DAICustomReadDirectoriesAlwaysAllowedCheckBox';
  FDirectoriesAlwaysAllowedCheckBox.SetBounds(24, LTop, 736, 24);
  FDirectoriesAlwaysAllowedCheckBox.Caption := DAIText('Lesen immer erlaubt', 'Always allow reading', 'Toujours autoriser la lecture', '読み取りを常に許可');
  FDirectoriesAlwaysAllowedCheckBox.Hint := DAIText(
    'Globales Setting für die zusätzlichen Verzeichnisse. Ohne Häkchen gilt die Leseberechtigung des aktuellen Projekts, ohne aktives ' +
      'Projekt die globale Leseberechtigung. Schreibzugriffe bleiben gesperrt.',
    'Global setting for additional directories. When unchecked, the current project’s read permission applies, or the global read ' +
      'permission if no project is active. Write access remains blocked.',
    'Paramètre global des répertoires supplémentaires. Sans cette option, l’autorisation de lecture du projet actuel s’applique, ou ' +
      'l’autorisation globale si aucun projet n’est actif. L’écriture reste interdite.',
    '追加ディレクトリのグローバル設定です。オフの場合、現在のプロジェクトの読み取り権限を使用し、プロジェクトがない場合はグローバルの読み取り権限を使用します。書き込みは禁止されたままです。');
  FDirectoriesAlwaysAllowedCheckBox.ShowHint := True;
  Inc(LTop, 38);

  Align := alClient;
  Height := LTop;
end;

procedure TDAIOptionsFrame.ManualRegistrationClicked(Sender: TObject);
var
  LDialog: TDAIManualRegistrationDialog;
  LInfo: string;
begin
  if not ValidateContents then
    Exit;
  LInfo := TDAIClientRegistration.ManualRegistrationInfo(SelectedClient, StrToInt(Trim(FPortEdit.Text)),
    Trim(FTokenEdit.Text), FUseSharedConnectionSettingsCheckBox.Checked);
  LDialog := TDAIManualRegistrationDialog.CreateWithInfo(LInfo);
  try
    LDialog.ShowModal;
  finally
    LDialog.Free;
  end;
end;

procedure TDAIOptionsFrame.ShowToolsClicked(Sender: TObject);
var
  LDialog: TForm;
  LMemo: TMemo;
  LOKButton: TButton;
  LTool: TJSONValue;
  LTools: TJSONArray;
  LObject: TJSONObject;
begin
  LTools := TDAIMCPTools.ListTools;
  try
    LDialog := TForm.CreateNew(nil);
    try
      LDialog.Name := 'DAIToolCatalogDialog';
      LDialog.Caption := DAIText('DAI – Skill und MCP-Werkzeuge', 'DAI – Skill and MCP tools', 'DAI – Skill et outils MCP', 'DAI – スキルとMCPツール');
      LDialog.Position := poScreenCenter;
      LDialog.BorderStyle := bsSizeable;
      LDialog.ClientWidth := 820;
      LDialog.ClientHeight := 560;
      LDialog.Constraints.MinWidth := 520;
      LDialog.Constraints.MinHeight := 320;
      LDialog.Font.Name := 'Segoe UI';
      LDialog.Font.Size := 9;

      LMemo := TMemo.Create(LDialog);
      LMemo.Name := 'DAIToolCatalogMemo';
      LMemo.Parent := LDialog;
      LMemo.SetBounds(16, 16, LDialog.ClientWidth - 32, LDialog.ClientHeight - 72);
      LMemo.Anchors := [akLeft, akTop, akRight, akBottom];
      LMemo.ReadOnly := True;
      LMemo.ScrollBars := ssBoth;
      LMemo.WordWrap := False;
      LMemo.Font.Name := 'Consolas';
      LMemo.Font.Size := 10;
      LMemo.Clear;
      LMemo.Lines.Add(DAIText('Skill: ', 'Skill: ', 'Skill : ', 'スキル: ') + CDAISkillDirectoryName);
      LMemo.Lines.Add(DAIText('MCP-Werkzeuge: ', 'MCP tools: ', 'Outils MCP : ', 'MCPツール: ') + IntToStr(LTools.Count));
      for LTool in LTools do
        if LTool is TJSONObject then
        begin
          LObject := TJSONObject(LTool);
          LMemo.Lines.Add(LObject.GetValue<string>('name', ''));
          AddIndentedLines(LMemo.Lines, LObject.GetValue<string>('description', ''));
        end;

      LOKButton := TButton.Create(LDialog);
      LOKButton.Parent := LDialog;
      LOKButton.SetBounds(LDialog.ClientWidth - 112, LDialog.ClientHeight - 44, 96, 28);
      LOKButton.Anchors := [akRight, akBottom];
      LOKButton.Caption := DAIText('OK', 'OK', 'OK', 'OK');
      LOKButton.Default := True;
      LOKButton.Cancel := True;
      LOKButton.ModalResult := mrOK;
      LDialog.ActiveControl := LOKButton;
      LDialog.ShowModal;
    finally
      LDialog.Free;
    end;
  finally
    LTools.Free;
  end;
end;

procedure TDAIOptionsFrame.StartServerClicked(Sender: TObject);
var
  LManager: TDAIPortReservations;
begin
  if not ValidateContents then
    Exit;
  if FHTTPEnabledCheckBox.Checked then
  begin
    try
      LManager := TDAIPortReservations.Create;
      try
        if LManager.Exists then
          if LManager.ReservedByOther(PortReservationKey, StrToIntDef(Trim(FPortEdit.Text), 0)) then
            raise EInvalidOperation.Create(DAIText(
              'Dieser Port ist für einen anderen Benutzer oder Verbindungsbereich reserviert.',
              'This port is reserved for another user or connection scope.',
              'Ce port est réservé pour un autre utilisateur ou une autre connexion.',
              'このポートは別のユーザーまたは接続範囲に予約されています。'));
      finally
        LManager.Free;
      end;
    except
      on E: Exception do
      begin
        TaskMessageDlg('DAI', E.Message, mtError, [mbOK], 0);
        Exit;
      end;
    end;
  end;
  if not TDAIRuntime.StartServer(StrToIntDef(Trim(FPortEdit.Text), 0), Trim(FTokenEdit.Text), FHTTPEnabledCheckBox.Checked) then
    TaskMessageDlg('DAI', TDAIRuntime.LastServerError, mtInformation, [mbOK], 0);
  RefreshServerStatus;
  TDAIIDEToolbar.CheckRegistrations;
end;

procedure TDAIOptionsFrame.StopServerClicked(Sender: TObject);
begin
  if not TDAIRuntime.StopServer then
    TaskMessageDlg('DAI', TDAIRuntime.LastServerError, mtWarning, [mbOK], 0);
  RefreshServerStatus;
  TDAIIDEToolbar.CheckRegistrations;
end;

procedure TDAIOptionsFrame.GenerateTokenClicked(Sender: TObject);
begin
  if not FHTTPEnabledCheckBox.Checked then
    Exit;
  FTokenEdit.Text := TDAISettings.Instance.GenerateToken;
  FTokenEdit.SetFocus;
  FTokenEdit.SelectAll;
end;

function TDAIOptionsFrame.PortReservationKey: string;
begin
  Result := 'DAI:' + DAIRegistrationServerName(FUseSharedConnectionSettingsCheckBox.Checked, TDAISettings.Instance.RegistryRoot);
end;

procedure TDAIOptionsFrame.SuggestPortManagement(const APort: Integer);
var
  LManager: TDAIPortReservations;
  LActivePort, LChoice: Integer;
begin
  if not FHTTPEnabledCheckBox.Checked then
    Exit;
  if FPortSetupSuggested or not TDAIPortReservations.IsWindowsServer then
    Exit;
  LManager := TDAIPortReservations.Create;
  try
    if LManager.Exists then
      if LManager.OwnPorts(PortReservationKey) <> '' then
        Exit;
    FPortSetupSuggested := True;
    LChoice := TaskMessageDlg('DAI', Format(DAIText(
      'Auf Windows Server können mehrere Benutzer dieselben Ports benötigen. Die gemeinsame Portverwaltung einrichten und Port %d sofort reservieren? ' +
        'Die Reservierung bleibt auch bei Abbruch bestehen; Port und Clientregistrierungen werden nicht automatisch geändert.',
      'On Windows Server, multiple users may need the same ports. Set up shared port management and reserve port %d now? ' +
        'The reservation remains if you cancel; the port and client registrations are not changed automatically.',
      'Sur Windows Server, plusieurs utilisateurs peuvent avoir besoin des mêmes ports. Configurer la gestion partagée et réserver le port %d ? ' +
        'La réservation persiste en cas d’annulation ; le port et les inscriptions ne changent pas automatiquement.',
      'Windows Serverでは複数のユーザーが同じポートを必要とする場合があります。共有ポート管理を設定してポート%dを直ちに予約しますか？ ' +
        '予約はキャンセル後も残ります。ポートとクライアント登録は自動的には変更されません。'), [APort]), mtConfirmation, [mbYes, mbNo, mbCancel], 0, mbNo);
    if (LChoice <> mrYes) and (LChoice <> mrNo) then
    begin
      FPortSetupSuggested := False;
      Abort;
    end;
    if LChoice = mrYes then
      try
        try
          LManager.Initialize;
          LActivePort := 0;
          if TDAIRuntime.ServerActive then
            LActivePort := TDAIRuntime.ServerPort;
          LManager.Reserve(PortReservationKey, APort, LActivePort, False);
        except
          FPortSetupSuggested := False;
          raise;
        end;
      finally
        RefreshPortReservationStatus;
      end;
  finally
    LManager.Free;
  end;
end;

procedure TDAIOptionsFrame.RefreshPortReservationStatus;
var
  LManager: TDAIPortReservations;
  LPorts, LMessage: string;
  LAvailable, LAppAvailable, LWritable, LHTTPEnabled: Boolean;
begin
  if not Assigned(FPortReservationStatusMemo) or FLoadingConnectionSettings then
    Exit;
  LHTTPEnabled := FHTTPEnabledCheckBox.Checked;
  FPortEdit.Enabled := LHTTPEnabled;
  FTokenEdit.Enabled := LHTTPEnabled;
  FPortSearchButton.Enabled := LHTTPEnabled;
  FGenerateTokenButton.Enabled := LHTTPEnabled;
  FPortRangeAvailable := False;
  FPortReservationPath := '';
  if not LHTTPEnabled then
  begin
    FPortReservationSetupButton.Enabled := False;
    FPortReservationReserveButton.Enabled := False;
    FPortReservationReleaseButton.Enabled := False;
    FPortReservationBaseStatus := DAIText('Der HTTP-Endpunkt ist deaktiviert.', 'The HTTP endpoint is disabled.',
      'Le point d’accès HTTP est désactivé.', 'HTTPエンドポイントは無効です。');
    UpdatePortReservationText;
    Exit;
  end;
  LAppAvailable := False;
  LWritable := False;
  LManager := nil;
  try
    LManager := TDAIPortReservations.Create;
    FPortReservationPath := LManager.Directory;
    LAvailable := LManager.Exists;
    if not LAvailable then
    begin
      if TDAIPortReservations.IsWindowsServer then
        LMessage := DAIText('Windows Server: gemeinsame Portverwaltung kann eingerichtet werden.',
          'Windows Server: shared port management can be set up.',
          'Windows Server : la gestion partagée des ports peut être configurée.',
          'Windows Server: 共有ポート管理を設定できます。')
      else
        LMessage := DAIText('Gemeinsame Portverwaltung ist nicht eingerichtet.', 'Shared port management is not set up.',
          'La gestion partagée des ports n’est pas configurée.', '共有ポート管理は設定されていません。');
    end
    else
    begin
      LAppAvailable := LManager.AppExists;
      if LAppAvailable then
        FPortRangeAvailable := LManager.ConfiguredRange(FPortRangeStart, FPortRangeEnd);
      LWritable := LManager.CanWrite;
      if not LWritable then
        LMessage := DAIText('Gemeinsame Portverwaltung ist für diesen Benutzer nur lesbar.',
          'Shared port management is read-only for this user.', 'La gestion partagée des ports est en lecture seule pour cet utilisateur.',
          'このユーザーは共有ポート管理を読み取ることのみできます。')
      else if not LAppAvailable then
        LMessage := DAIText('Gemeinsame Portverwaltung vorhanden; DAI kann eingerichtet werden.',
          'Shared port management exists; DAI can be set up.', 'La gestion partagée existe ; DAI peut être configuré.',
          '共有ポート管理があります。DAIを設定できます。')
      else
      begin
        LPorts := LManager.OwnPorts(PortReservationKey);
        if LPorts = '' then
          LMessage := DAIText('Für diesen Verbindungsbereich ist kein Port reserviert.',
            'No port is reserved for this connection scope.', 'Aucun port n’est réservé pour cette connexion.',
            'この接続範囲のポートは予約されていません。')
        else
          LMessage := DAIText('Reservierte Ports dieses Verbindungsbereichs: ', 'Reserved ports for this connection scope: ',
            'Ports réservés pour cette connexion : ', 'この接続範囲の予約ポート: ') + LPorts;
      end;
    end;
    FPortReservationBaseStatus := LMessage;
  except
    on E: Exception do
    begin
      LAvailable := False;
      LAppAvailable := False;
      LWritable := False;
      FPortRangeAvailable := False;
      FPortReservationBaseStatus := DAIText('Portverwaltung nicht verfügbar: ', 'Port management unavailable: ',
        'Gestion des ports indisponible : ', 'ポート管理を利用できません: ') + E.Message;
    end;
  end;
  LManager.Free;
  UpdatePortReservationText;
  FPortReservationSetupButton.Enabled := not LAvailable or LWritable;
  FPortReservationReserveButton.Enabled := LAvailable and LAppAvailable and LWritable;
  FPortReservationReleaseButton.Enabled := LAvailable and LWritable;
end;

procedure TDAIOptionsFrame.UpdatePortReservationText;
var
  LText, LRange: string;
  LPort: Integer;
begin
  if not Assigned(FPortReservationStatusMemo) then
    Exit;
  LText := FPortReservationBaseStatus;
  if FPortRangeAvailable then
  begin
    LPort := StrToIntDef(Trim(FPortEdit.Text), 0);
    if (LPort >= 1024) and (LPort <= 65535) and ((LPort < FPortRangeStart) or (LPort > FPortRangeEnd)) then
      LRange := Format(DAIText('Gemeinsamer DAI-Portbereich: %d–%d. Der eingetragene Port liegt außerhalb und bleibt zulässig.',
        'Shared DAI port range: %d–%d. The entered port is outside the range and remains allowed.',
        'Plage DAI partagée : %d–%d. Le port saisi est hors plage et reste autorisé.',
        '共有DAIポート範囲: %d–%d。入力したポートは範囲外ですが、使用できます。'), [FPortRangeStart, FPortRangeEnd])
    else
      LRange := Format(DAIText('Gemeinsamer DAI-Portbereich: %d–%d.', 'Shared DAI port range: %d–%d.',
        'Plage DAI partagée : %d–%d.', '共有DAIポート範囲: %d–%d。'), [FPortRangeStart, FPortRangeEnd]);
    LText := LText + sLineBreak + LRange;
  end;
  if FPortSearchMessage <> '' then
    LText := LText + sLineBreak + FPortSearchMessage;
  if FPortReservationPath <> '' then
    LText := LText + sLineBreak + FPortReservationPath;
  FPortReservationStatusMemo.Text := LText;
end;

procedure TDAIOptionsFrame.HTTPEnabledClicked(Sender: TObject);
begin
  if FLoadingConnectionSettings then
    Exit;
  FPortSearchMessage := '';
  RefreshPortReservationStatus;
end;

procedure TDAIOptionsFrame.PortEditChanged(Sender: TObject);
begin
  FPortSearchMessage := '';
  UpdatePortReservationText;
end;

procedure TDAIOptionsFrame.PortSearchClicked(Sender: TObject);
var
  LManager: TDAIPortReservations;
  LPort, LStart, LEnd: Integer;
  LSharedRange: Boolean;
  LCursor: TCursor;
begin
  if not FHTTPEnabledCheckBox.Checked then
    Exit;
  LManager := nil;
  try
    LManager := TDAIPortReservations.Create;
    LCursor := Screen.Cursor;
    Screen.Cursor := crHourGlass;
    try
      LPort := LManager.FindAvailablePort(StrToIntDef(Trim(FPortEdit.Text), 0), LStart, LEnd, LSharedRange);
    finally
      Screen.Cursor := LCursor;
    end;
    FPortEdit.Text := IntToStr(LPort);
    FPortSearchMessage := DAIText('Vorschlag: noch nicht reserviert oder gespeichert.',
      'Suggestion: not yet reserved or saved.', 'Proposition : pas encore réservée ni enregistrée.',
      '候補: まだ予約または保存されていません。');
    UpdatePortReservationText;
  except
    on E: Exception do
      TaskMessageDlg('DAI', E.Message, mtError, [mbOK], 0);
  end;
  LManager.Free;
end;

procedure TDAIOptionsFrame.PortReservationSetupClicked(Sender: TObject);
var
  LManager: TDAIPortReservations;
begin
  if not FHTTPEnabledCheckBox.Checked then
    Exit;
  LManager := nil;
  try
    LManager := TDAIPortReservations.Create;
    LManager.Initialize;
  except
    on E: Exception do
      TaskMessageDlg('DAI', E.Message, mtError, [mbOK], 0);
  end;
  LManager.Free;
  RefreshPortReservationStatus;
end;

procedure TDAIOptionsFrame.PortReservationReserveClicked(Sender: TObject);
var
  LManager: TDAIPortReservations;
  LPort, LActivePort: Integer;
begin
  if not FHTTPEnabledCheckBox.Checked then
    Exit;
  LManager := nil;
  try
    LManager := TDAIPortReservations.Create;
    LActivePort := 0;
    if TDAIRuntime.ServerActive then
      LActivePort := TDAIRuntime.ServerPort;
    LPort := StrToIntDef(Trim(FPortEdit.Text), 0);
    if (LPort < 1024) or (LPort > 65535) then
      raise EArgumentException.Create(DAIText('Der Port muss zwischen 1024 und 65535 liegen.',
        'The port must be between 1024 and 65535.', 'Le port doit être compris entre 1024 et 65535.',
        'ポートは1024～65535の範囲で指定してください。'));
    LPort := LManager.Reserve(PortReservationKey, LPort, LActivePort, False);
    FPortSearchMessage := '';
    RefreshPortReservationStatus;
    TaskMessageDlg('DAI', Format(DAIText(
      'Port %d wurde dauerhaft reserviert, auch wenn der Dialog abgebrochen wird. Den Port speichern und die KI-Clients neu registrieren.',
      'Port %d is reserved permanently, even if this dialog is cancelled. Save the port and register AI clients again.',
      'Le port %d reste réservé même si la boîte de dialogue est annulée. Enregistrez le port et réinscrivez les clients IA.',
      'ポート%dはダイアログをキャンセルしても予約されたままです。ポートを保存し、AIクライアントを再登録してください。'), [LPort]), mtInformation, [mbOK], 0);
  except
    on E: Exception do
      TaskMessageDlg('DAI', E.Message, mtError, [mbOK], 0);
  end;
  LManager.Free;
end;

procedure TDAIOptionsFrame.PortReservationReleaseClicked(Sender: TObject);
var
  LManager: TDAIPortReservations;
  LPort: Integer;
begin
  if not FHTTPEnabledCheckBox.Checked then
    Exit;
  LPort := StrToIntDef(Trim(FPortEdit.Text), 0);
  if (LPort < 1024) or (LPort > 65535) then
    Exit;
  if TaskMessageDlg('DAI', Format(DAIText(
    'Reservierung für Port %d freigeben? Andere Benutzer können ihn danach reservieren; DAI-Einstellungen bleiben unverändert.',
    'Release the reservation for port %d? Other users can reserve it afterwards; DAI settings stay unchanged.',
    'Libérer la réservation du port %d ? Les autres utilisateurs pourront le réserver ; les paramètres DAI ne changent pas.',
    'ポート%dの予約を解放しますか？他のユーザーが予約できるようになります。DAI設定は変わりません。'), [LPort]),
    mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
    Exit;
  LManager := nil;
  try
    LManager := TDAIPortReservations.Create;
    if not LManager.Release(PortReservationKey, LPort) then
      TaskMessageDlg('DAI', DAIText('Für diesen Bereich ist dieser Port nicht reserviert.',
        'This port is not reserved for this scope.', 'Ce port n’est pas réservé pour cette connexion.',
        'この範囲ではこのポートは予約されていません。'), mtInformation, [mbOK], 0);
  except
    on E: Exception do
      TaskMessageDlg('DAI', E.Message, mtError, [mbOK], 0);
  end;
  LManager.Free;
  RefreshPortReservationStatus;
end;

procedure TDAIOptionsFrame.UsageLogLinkClicked(Sender: TObject; const Link: string; LinkType: TSysLinkType);
var
  LError: string;
begin
  if not DAIOpenUsageLogInRegistryEditor(Handle, LError) then
    if LError <> '' then
      TaskMessageDlg('DAI', LError, mtError, [mbOK], 0);
end;

function TDAIOptionsFrame.ValidateContents: Boolean;
var
  LError: string;
begin
  Result := TDAIRuntime.ValidateServerConfiguration(StrToIntDef(Trim(FPortEdit.Text), 0), Trim(FTokenEdit.Text), LError);
  if not Result then
    TaskMessageDlg('DAI', LError, mtError, [mbOK], 0);
end;

function TDAIOptionsFrame.ValidateContentsForSave: Boolean;
begin
  Result := ValidateContents;
  if not Result then
    Exit;
  try
    ValidateWorkspace;
    SuggestPortManagement(StrToIntDef(Trim(FPortEdit.Text), 0));
  except
    on EAbort do
      Result := False;
    on E: Exception do
    begin
      TaskMessageDlg('DAI', E.Message, mtError, [mbOK], 0);
      Result := False;
    end;
  end;
end;

procedure TDAIOptionsFrame.LoadFromSettings;
begin
  DAIRetryPolicyReview;
  TDAISettings.Instance.ReviewDirectoryPolicy;
  TDAISettings.Instance.RefreshConnectionSettings;
  FServerEnabledCheckBox.Checked := TDAISettings.Instance.Enabled;
  FLoadedAllowIDEStartStop := TDAISettings.Instance.AllowIDEStartStop;
  FAllowIDEStartStopCheckBox.Checked := FLoadedAllowIDEStartStop;
  FLoggingCheckBox.Checked := TDAISettings.Instance.LogAccessPoints;
  LoadConnectionSettings;
  FDirectoriesMemo.Lines.Assign(TDAISettings.Instance.CustomReadDirectories);
  FDirectoriesAlwaysAllowedCheckBox.Checked := TDAISettings.Instance.CustomReadDirectoriesAlwaysAllowed;
  FFollowDirectoryLinks.Checked := TDAISettings.Instance.FollowDirectoryLinks;
  FDirectoriesMemo.TextHint := 'D:\Delphi\ReadOnly';
  FDirectoryHintLabel.Caption := DAIText(
    'Je ein Ordner pro Zeile. Der Schreibschutz gilt auch dann, wenn der Ordner oben für Schreibzugriffe freigegeben ist.',
    'One folder per line. Read-only access takes precedence over the write permissions above.',
    'Un dossier par ligne. La lecture seule reste prioritaire sur les droits d’écriture ci-dessus.',
    '1行に1つずつ記入してください。読み取り専用は上記の書き込み許可より優先されます。');
  RefreshServerStatus;
  LoadPermissionSettings;
  RefreshRegistrationStatus;
  TDAIIDEToolbar.CheckRegistrations;
end;

procedure TDAIOptionsFrame.LoadConnectionSettings;
begin
  FPortSearchMessage := '';
  FLoadingConnectionSettings := True;
  try
    FConnectionDraftAvailable[False] := False;
    FConnectionDraftAvailable[True] := False;
    FDisplayedSharedConnectionSettings := TDAISettings.Instance.UseSharedConnectionSettings;
    FUseSharedConnectionSettingsCheckBox.Checked := FDisplayedSharedConnectionSettings;
    FHTTPEnabledCheckBox.Checked := TDAISettings.Instance.HTTPEnabled;
    FPortEdit.Text := IntToStr(TDAISettings.Instance.Port);
    FTokenEdit.Text := TDAISettings.Instance.Token;
    FConnectionHTTPDraft[FDisplayedSharedConnectionSettings] := FHTTPEnabledCheckBox.Checked;
    FConnectionPortDraft[FDisplayedSharedConnectionSettings] := FPortEdit.Text;
    FConnectionTokenDraft[FDisplayedSharedConnectionSettings] := FTokenEdit.Text;
    FConnectionDraftAvailable[FDisplayedSharedConnectionSettings] := True;
    FManualRegistrationLoaded[FDisplayedSharedConnectionSettings] :=
      TDAISettings.Instance.ReadManualClientRegistration(FDisplayedSharedConnectionSettings);
    FManualRegistrationDraft[FDisplayedSharedConnectionSettings] := FManualRegistrationLoaded[FDisplayedSharedConnectionSettings];
    FManualClientRegistrationCheckBox.Checked := FManualRegistrationDraft[FDisplayedSharedConnectionSettings];
    FManualClientsLoaded[FDisplayedSharedConnectionSettings] := TDAISettings.Instance.ReadManualClientRegistrations(FDisplayedSharedConnectionSettings);
    FManualClientsDraft[FDisplayedSharedConnectionSettings] := FManualClientsLoaded[FDisplayedSharedConnectionSettings];
    LoadManualClientsDraft(FManualClientsDraft[FDisplayedSharedConnectionSettings]);
  finally
    FLoadingConnectionSettings := False;
  end;
  UpdateManualClientStatusPanels;
  RefreshPortReservationStatus;
end;

procedure TDAIOptionsFrame.ConnectionSettingsScopeClicked(Sender: TObject);
var
  LShared: Boolean;
  LPort: Integer;
  LToken: string;
begin
  if FLoadingConnectionSettings then
    Exit;
  LShared := FUseSharedConnectionSettingsCheckBox.Checked;
  if LShared = FDisplayedSharedConnectionSettings then
    Exit;
  FPortSearchMessage := '';
  FConnectionHTTPDraft[FDisplayedSharedConnectionSettings] := FHTTPEnabledCheckBox.Checked;
  FConnectionPortDraft[FDisplayedSharedConnectionSettings] := FPortEdit.Text;
  FConnectionTokenDraft[FDisplayedSharedConnectionSettings] := FTokenEdit.Text;
  FManualRegistrationDraft[FDisplayedSharedConnectionSettings] := FManualClientRegistrationCheckBox.Checked;
  FManualClientsDraft[FDisplayedSharedConnectionSettings] := SelectedManualClients;
  FConnectionDraftAvailable[FDisplayedSharedConnectionSettings] := True;
  try
    if not FConnectionDraftAvailable[LShared] then
    begin
      if TDAISettings.Instance.ReadConnectionSettings(LShared, LPort, LToken, FConnectionHTTPDraft[LShared]) then
      begin
        FConnectionPortDraft[LShared] := IntToStr(LPort);
        FConnectionTokenDraft[LShared] := LToken;
      end
      else
      begin
        FConnectionPortDraft[LShared] := FPortEdit.Text;
        FConnectionTokenDraft[LShared] := FTokenEdit.Text;
      end;
      FManualRegistrationLoaded[LShared] := TDAISettings.Instance.ReadManualClientRegistration(LShared);
      FManualRegistrationDraft[LShared] := FManualRegistrationLoaded[LShared];
      FManualClientsLoaded[LShared] := TDAISettings.Instance.ReadManualClientRegistrations(LShared);
      FManualClientsDraft[LShared] := FManualClientsLoaded[LShared];
      FConnectionDraftAvailable[LShared] := True;
    end;
    FLoadingConnectionSettings := True;
    try
      FPortEdit.Text := FConnectionPortDraft[LShared];
      FTokenEdit.Text := FConnectionTokenDraft[LShared];
      FHTTPEnabledCheckBox.Checked := FConnectionHTTPDraft[LShared];
      FManualClientRegistrationCheckBox.Checked := FManualRegistrationDraft[LShared];
      LoadManualClientsDraft(FManualClientsDraft[LShared]);
      FDisplayedSharedConnectionSettings := LShared;
    finally FLoadingConnectionSettings := False; end;
    UpdateManualClientStatusPanels;
    RefreshPortReservationStatus;
  except
    // Keep the scope and its displayed credentials together after a failed preview.
    FLoadingConnectionSettings := True;
    try
      FUseSharedConnectionSettingsCheckBox.Checked := FDisplayedSharedConnectionSettings;
      FHTTPEnabledCheckBox.Checked := FConnectionHTTPDraft[FDisplayedSharedConnectionSettings];
      FPortEdit.Text := FConnectionPortDraft[FDisplayedSharedConnectionSettings];
      FTokenEdit.Text := FConnectionTokenDraft[FDisplayedSharedConnectionSettings];
      FManualClientRegistrationCheckBox.Checked := FManualRegistrationDraft[FDisplayedSharedConnectionSettings];
      LoadManualClientsDraft(FManualClientsDraft[FDisplayedSharedConnectionSettings]);
      UpdateManualClientStatusPanels;
    finally
      FLoadingConnectionSettings := False;
    end;
    RefreshPortReservationStatus;
    raise;
  end;
end;

procedure TDAIOptionsFrame.CreateWorkspaceControls(var ATop: Integer);
var
  LScope: TDAIPermissionScope;
  LLeft: Integer;
  LName: string;
begin
  with NewLabel(Self, DAIText('Verzeichnisse für Lese- und Schreibzugriffe', 'Directories for reading and writing',
    'Répertoires de lecture et d’écriture', '読み書きできるフォルダー'), 24, ATop) do
  begin
    Name := 'DAIWorkspaceHeading';
    Font.Style := [fsBold];
  end;
  Inc(ATop, 24);
  NewWrappedLabel(Self, DAIText(
    'Je ein Ordner pro Zeile, einschließlich Unterordnern. Globale Pfade gelten auch zum Öffnen und Erstellen von Projekten und Gruppen. ' +
      'Die Berechtigungen oben und der Schreibschutz gelten weiterhin. Die Pfade werden im lokalen IDE-Profil gespeichert.',
    'One folder per line, including subfolders. Global paths also apply to opening and creating projects and groups. ' +
      'The permissions above and read-only restrictions still apply. Paths are saved in the local IDE profile.',
    'Un dossier par ligne, sous-dossiers inclus. Les chemins globaux couvrent aussi l’ouverture et la création de projets et de groupes. ' +
      'Les droits ci-dessus et la lecture seule restent en vigueur. Chemins enregistrés dans le profil EDI local.',
    '1行に1つ、サブフォルダーを含みます。グローバルパスはプロジェクトやグループを開く場合と作成する場合にも適用されます。' +
      '上記の権限と書き込み禁止は引き続き有効です。パスはローカルIDEプロファイルに保存されます。'), 24, ATop, 744, 54);
  Inc(ATop, 58);

  NewLabel(Self, DAIText('Global · absolute Pfade', 'Global · absolute paths', 'Global · chemins absolus', 'グローバル · 絶対パス'), 24, ATop);
  FWorkspaceScopeLabel := NewLabel(Self, '', 406, ATop);
  Inc(ATop, 24);
  FWorkspaceDefault := TCheckBox.Create(Self);
  FWorkspaceDefault.Name := 'DAIWorkspaceDefault';
  FWorkspaceDefault.Parent := Self;
  FWorkspaceDefault.SetBounds(24, ATop, 362, 24);
  FWorkspaceDefault.Caption := DAIText('Delphi-Projektordner einschließen', 'Include the Delphi projects folder',
    'Inclure le dossier de projets Delphi', 'Delphiプロジェクトフォルダーを含める');
  FWorkspaceDefault.OnClick := WorkspaceBaseChanged;

  FWorkspaceParents := TComboBox.Create(Self);
  FWorkspaceParents.Name := 'DAIWorkspaceParents';
  FWorkspaceParents.Parent := Self;
  FWorkspaceParents.Style := csDropDownList;
  FWorkspaceParents.SetBounds(406, ATop, 362, 24);
  FWorkspaceParents.Items.Add(DAIText('Ordner der Berechtigungsdatei', 'Permission file folder', 'Dossier du fichier d’autorisations', '権限ファイルのフォルダー'));
  FWorkspaceParents.Items.Add(DAIText('Eine Ebene höher', 'One level up', 'Un niveau au-dessus', '1つ上の階層') + '  (..\)');
  FWorkspaceParents.Items.Add(DAIText('Zwei Ebenen höher', 'Two levels up', 'Deux niveaux au-dessus', '2つ上の階層') + '  (..\..\)');
  FWorkspaceParents.OnChange := WorkspaceBaseChanged;
  Inc(ATop, 30);

  for LScope := Low(TDAIPermissionScope) to High(TDAIPermissionScope) do
  begin
    LLeft := 24 + Ord(LScope) * 382;
    LName := IfThen(LScope = psGlobal, 'DAIGlobal', 'DAIScoped');
    FWorkspaceRoot[LScope] := TEdit.Create(Self);
    with FWorkspaceRoot[LScope] do
    begin
      Name := LName + 'WorkspaceRoot';
      Parent := Self;
      SetBounds(LLeft, ATop, 362, 24);
      ReadOnly := True;
      ParentColor := True;
      ShowHint := True;
    end;
    FWorkspaceDirectories[LScope] := TMemo.Create(Self);
    with FWorkspaceDirectories[LScope] do
    begin
      Name := LName + 'WriteDirectories';
      Parent := Self;
      SetBounds(LLeft, ATop + 29, 362, 94);
      ScrollBars := ssBoth;
      WordWrap := False;
      BorderStyle := bsSingle;
      OnKeyDown := StatusMemoKeyDown;
      TextHint := IfThen(LScope = psGlobal, 'D:\Delphi\Shared', '..\Shared');
    end;
    FWorkspaceAdd[LScope] := TButton.Create(Self);
    with FWorkspaceAdd[LScope] do
    begin
      Name := LName + 'AddDirectory';
      Parent := Self;
      SetBounds(LLeft, ATop + 129, 188, 26);
      Caption := DAIText('Ordner hinzufügen …', 'Add folder…', 'Ajouter un dossier…', 'フォルダーを追加…');
      Tag := Ord(LScope);
      OnClick := AddWorkspaceDirectory;
    end;
  end;
  Inc(ATop, 164);
  FFollowDirectoryLinks := TCheckBox.Create(Self);
  FFollowDirectoryLinks.Name := 'DAIFollowDirectoryLinks';
  FFollowDirectoryLinks.Parent := Self;
  FFollowDirectoryLinks.SetBounds(24, ATop, 744, 24);
  FFollowDirectoryLinks.Caption := DAIText('Verzeichnisverknüpfungen folgen (global)', 'Follow directory links (global)',
    'Suivre les liens de dossiers (global)', 'ディレクトリリンクをたどる（全体）');
  Inc(ATop, 26);
  NewWrappedLabel(Self, DAIText(
    'Auch Ziele außerhalb freigegebener Ordner sind über Junctions und symbolische Ordnerlinks erreichbar. Nur für vertrauenswürdige Ordner aktivieren.',
    'Junctions and directory symlinks can lead outside allowed folders. Enable only for trusted folders.',
    'Les jonctions et liens de dossiers peuvent mener hors des dossiers autorisés. Activez cette option uniquement pour des dossiers de confiance.',
    'ジャンクションやフォルダーのシンボリックリンクから許可範囲外にもアクセスできます。信頼するフォルダーでのみ有効にしてください。'), 24, ATop, 744, 44);
  Inc(ATop, 54);
end;

procedure TDAIOptionsFrame.AddWorkspaceDirectory(Sender: TObject);
var
  LDialog: TFileOpenDialog;
  LMemo: TMemo;
begin
  LMemo := FWorkspaceDirectories[TDAIPermissionScope(TButton(Sender).Tag)];
  if not LMemo.Enabled then
    Exit;
  LDialog := TFileOpenDialog.Create(nil);
  try
    LDialog.Options := [fdoPickFolders, fdoPathMustExist, fdoNoChangeDir];
    if LDialog.Execute(Handle) and (LMemo.Lines.IndexOf(LDialog.FileName) < 0) then
      LMemo.Lines.Add(LDialog.FileName);
  finally
    LDialog.Free;
  end;
end;

function TDAIOptionsFrame.WorkspaceRule(const AScope: TDAIPermissionScope): TDAIWorkspaceRule;
begin
  Result := Default(TDAIWorkspaceRule);
  if AScope = psGlobal then
    Result.IncludeDefault := FWorkspaceDefault.Checked
  else
    Result.ParentLevels := FWorkspaceParents.ItemIndex;
  Result.Directories := Trim(FWorkspaceDirectories[AScope].Text);
end;

procedure TDAIOptionsFrame.WorkspaceBaseChanged(Sender: TObject);
var
  LScope: TDAIPermissionScope;
  LRule: TDAIWorkspaceRule;
  LPath: string;
begin
  if FLoadingPermissions then
    Exit;
  for LScope := Low(TDAIPermissionScope) to High(TDAIPermissionScope) do
  begin
    LRule := WorkspaceRule(LScope);
    LPath := '';
    try
      if (LScope = psGlobal) or (FPermissionProjectKey <> '') then
        LPath := LRule.BaseDirectory(PermissionContext(LScope).ProjectKey);
    except
      on E: EArgumentException do
        LPath := E.Message;
    end;
    FWorkspaceRoot[LScope].Text := LPath;
    FWorkspaceRoot[LScope].Hint := LPath;
  end;
end;

function TDAIOptionsFrame.WorkspaceChanged(const AScope: TDAIPermissionScope): Boolean;
var
  LRule: TDAIWorkspaceRule;
begin
  LRule := WorkspaceRule(AScope);
  Result := (LRule.ParentLevels <> FLoadedWorkspace[AScope].ParentLevels) or
    (LRule.IncludeDefault <> FLoadedWorkspace[AScope].IncludeDefault) or
    (LRule.Directories <> FLoadedWorkspace[AScope].Directories);
end;

procedure TDAIOptionsFrame.ValidateWorkspace;
var
  LCategory: TDAIPermissionCategory;
  LScope: TDAIPermissionScope;
begin
  if (FPermissionProjectKey <> '') and not SameText(FPermissionProjectKey, TDAIOTAPermissions.CurrentOwner) then
    for LCategory := Low(TDAIPermissionCategory) to High(TDAIPermissionCategory) do
      if FPermissionModified[psProject, LCategory] or WorkspaceChanged(psProject) then
        raise EInvalidOperation.Create(DAIText(
          'Projekt oder Gruppe hat gewechselt. Bitte die Optionen erneut öffnen.',
          'The project or group has changed. Reopen the options.',
          'Le projet ou le groupe a changé. Rouvrez les options.',
          'プロジェクトまたはグループが変わりました。オプションを開き直してください。'));
  for LScope := Low(TDAIPermissionScope) to High(TDAIPermissionScope) do
    if WorkspaceChanged(LScope) then
      TDAIWorkspace.Validate(PermissionContext(LScope).ProjectKey, WorkspaceRule(LScope), FFollowDirectoryLinks.Checked);
end;

procedure TDAIOptionsFrame.LoadPermissionSettings;
var
  LCategory: TDAIPermissionCategory;
  LContext: TDAIRequestContext;
  LInheritsGlobal: Boolean;
  LLevel: TDAIPermissionLevel;
  LScope: TDAIPermissionScope;
begin
  FPermissionProjectKey := TDAIOTAPermissions.CurrentOwner;
  FLoadingPermissions := True;
  try
    for LScope := Low(TDAIPermissionScope) to High(TDAIPermissionScope) do
    begin
      LContext := PermissionContext(LScope);
      if (LScope = psGlobal) or (LContext.ProjectKey <> '') then
        FLoadedWorkspace[LScope] := TDAIWorkspace.Load(LContext.ProjectKey)
      else
        FLoadedWorkspace[LScope] := Default(TDAIWorkspaceRule);
      if LScope = psGlobal then
        FWorkspaceDefault.Checked := FLoadedWorkspace[LScope].IncludeDefault
      else
        FWorkspaceParents.ItemIndex := FLoadedWorkspace[LScope].ParentLevels;
      FWorkspaceDirectories[LScope].Text := FLoadedWorkspace[LScope].Directories;
      FLoadedWorkspace[LScope] := WorkspaceRule(LScope);
      for LCategory := Low(TDAIPermissionCategory) to High(TDAIPermissionCategory) do
      begin
        if (LScope = psGlobal) and (LCategory = pcReferenceRead) then
          SetPermissionComboLevel(FPermissionComboBoxes[LScope, LCategory], plAlways)
        else if (LScope = psProject) and ((FPermissionProjectKey = '') or DAIPermissionCategoryIsGlobal(LCategory)) then
          FPermissionComboBoxes[LScope, LCategory].ItemIndex := 6
        else
        begin
          LLevel := TDAIPermissionManager.Instance.GetLevelForOptions(LCategory, LContext, LInheritsGlobal);
          if (LScope = psProject) and LInheritsGlobal then
            FPermissionComboBoxes[LScope, LCategory].ItemIndex := 6
          else
            SetPermissionComboLevel(FPermissionComboBoxes[LScope, LCategory], LLevel);
        end;
        FPermissionModified[LScope, LCategory] := False;
      end;
    end;
  finally
    FLoadingPermissions := False;
  end;
  UpdateProjectPermissionState;
  WorkspaceBaseChanged(nil);
  RefreshInheritedPermissionHints;
end;

procedure TDAIOptionsFrame.UpdateProjectPermissionState;
var
  LAvailable: Boolean;
  LCategory: TDAIPermissionCategory;
begin
  LAvailable := (FPermissionProjectKey <> '') and SameText(FPermissionProjectKey, TDAIOTAPermissions.CurrentOwner);
  if DAIIsGroupFile(FPermissionProjectKey) then
    FPermissionScopeLabel.Caption := DAIText('Projektgruppe', 'Project group', 'Groupe de projets', 'プロジェクトグループ')
  else
    FPermissionScopeLabel.Caption := DAIText('Aktuelles Projekt', 'Current project', 'Projet actuel', '現在のプロジェクト');
  FWorkspaceScopeLabel.Caption := FPermissionScopeLabel.Caption + DAIText(' · auch relative Pfade', ' · relative paths allowed',
    ' · chemins relatifs admis', ' · 相対パスも可');
  FWorkspaceParents.Enabled := LAvailable;
  FWorkspaceRoot[psProject].Enabled := LAvailable;
  FWorkspaceDirectories[psProject].Enabled := LAvailable;
  FWorkspaceAdd[psProject].Enabled := LAvailable;
  for LCategory := Low(TDAIPermissionCategory) to High(TDAIPermissionCategory) do
  begin
    FPermissionComboBoxes[psGlobal, LCategory].Enabled := LCategory <> pcReferenceRead;
    FPermissionComboBoxes[psProject, LCategory].Enabled := LAvailable and not DAIPermissionCategoryIsGlobal(LCategory);
    FPermissionButtons[LCategory].Enabled := LCategory <> pcReferenceRead;
    FPermissionButtons[LCategory].Hint := PermissionCategoryCaption(LCategory) + ' – ' +
      IfThen(LAvailable and not DAIPermissionCategoryIsGlobal(LCategory),
        DAIText(
          'Berechtigung für den angezeigten Bereich oder global auswählen',
          'Select a permission for this scope or globally',
          'Choisir une autorisation pour cette portée ou globalement',
          '表示中の範囲またはグローバルの権限を選択'), DAIText('globale Berechtigung auswählen', 'Select a global permission', 'Choisir une autorisation globale', 'グローバル権限を選択'));
    if LCategory = pcReferenceRead then
      FPermissionComboBoxes[psGlobal, LCategory].Hint := DAIText(
        'Delphi-Sourcen, GetIt-Projekte und IDE-Optionen dürfen immer gelesen werden.',
        'Reading Delphi sources, GetIt projects and IDE settings is always allowed.',
        'La lecture des sources Delphi, des projets GetIt et des paramètres IDE est toujours autorisée.',
        'Delphiソース、GetItプロジェクト、IDE設定の読み取りは常に許可されます。');
  end;
  if LAvailable then
    FProjectLabel.Caption := FPermissionScopeLabel.Caption + ': ' + FPermissionProjectKey + sLineBreak +
      DAIText('Berechtigungsdatei: ', 'Permission file: ', 'Fichier des autorisations : ', '権限ファイル: ') +
      TDAIPermissionStore.ProjectSettingsFileName(FPermissionProjectKey)
  else if TDAIOTA.ActiveProjectFileName = '' then
    FProjectLabel.Caption := DAIText(
      'Kein aktives Projekt. Projektberechtigungen sind deaktiviert.',
      'No active project. Project permissions are disabled.',
      'Aucun projet actif. Les autorisations du projet sont désactivées.',
      'アクティブなプロジェクトがありません。プロジェクトの権限は無効です。')
  else
    FProjectLabel.Caption := DAIText(
      'Das aktive Projekt hat gewechselt. Die Optionen für das neue Projekt erneut öffnen.',
      'The active project has changed. Reopen the options for the new project.',
      'Le projet actif a changé. Rouvrez les options du nouveau projet.',
      'アクティブなプロジェクトが変わりました。新しいプロジェクトのオプションを開き直してください。');
end;

procedure TDAIOptionsFrame.RefreshInheritedPermissionHints;
var
  LCategory: TDAIPermissionCategory;
  LComboBox: TComboBox;
begin
  for LCategory := Low(TDAIPermissionCategory) to High(TDAIPermissionCategory) do
  begin
    LComboBox := FPermissionComboBoxes[psProject, LCategory];
    if DAIPermissionCategoryIsGlobal(LCategory) then
      LComboBox.Hint := DAIText(
        'Diese Berechtigung gilt ausschließlich global.',
        'This permission applies globally only.',
        'Cette autorisation s’applique uniquement globalement.',
        'この権限はグローバルにのみ適用されます。')
    else if not LComboBox.Enabled then
      LComboBox.Hint := DAIText('Kein passendes aktives Projekt.', 'No matching active project.', 'Aucun projet actif correspondant.', '一致するアクティブなプロジェクトがありません。')
    else if LComboBox.ItemIndex = 6 then
      LComboBox.Hint := DAIText('Default: globalen Standard verwenden (', 'Default: use the global setting (', 'Par défaut : utiliser le paramètre global (',
        '既定: グローバル設定を使用（') + FPermissionComboBoxes[psGlobal, LCategory].Text + DAIText('). ', '). ', '). ', '）。') +
        DAIText(
          'Beim Speichern wird eine eigene Projektvorgabe entfernt.',
          'Saving removes the project-specific override.',
          'L’enregistrement supprime la valeur propre au projet.',
          '保存時にプロジェクト固有の設定を削除します。')
    else
      LComboBox.Hint := DAIText(
        'Eigene Projektberechtigung. Mit „Default“ wieder den globalen Standard verwenden.',
        'Project-specific permission. Choose “Default” to use the global setting again.',
        'Autorisation propre au projet. Choisissez « Par défaut » pour utiliser à nouveau le paramètre global.',
        'プロジェクト固有の権限です。「既定」を選択するとグローバル設定に戻ります。');
  end;
end;

function TDAIOptionsFrame.PermissionContext(const AScope: TDAIPermissionScope): TDAIRequestContext;
begin
  Result := Default(TDAIRequestContext);
  Result.ThreadId := '*';
  Result.TransportSessionId := 'options';
  Result.ClientName := 'IDE-Optionen';
  if AScope = psProject then
    Result.ProjectKey := FPermissionProjectKey;
end;

function TDAIOptionsFrame.PermissionLevelFromCombo(const AComboBox: TComboBox): TDAIPermissionLevel;
begin
  case AComboBox.ItemIndex of
    1:
      Result := plNever;
    2:
      Result := plDeny;
    3:
      Result := plOnce;
    4:
      Result := plSession;
    5:
      Result := plAlways;
  else
    Result := plAsk;
  end;
end;

procedure TDAIOptionsFrame.PopulatePermissionCombo(const AComboBox: TComboBox);
begin
  AComboBox.Perform(CB_SETDROPPEDWIDTH, 330, 0);
  AComboBox.Items.BeginUpdate;
  try
    AComboBox.Items.Clear;
    AComboBox.Items.Add(DAIText('Nachfragen', 'Ask', 'Demander', '確認する'));
    AComboBox.Items.Add(DAIText('Nie erlauben', 'Never allow', 'Ne jamais autoriser', '常に拒否'));
    AComboBox.Items.Add(DAIText('Verweigern – nächste Anfrage', 'Deny next request', 'Refuser la prochaine demande', '次の要求を拒否'));
    AComboBox.Items.Add(DAIText('Nur einmal – nächste Anfrage', 'Allow next request once', 'Autoriser la prochaine demande une fois', '次の要求を一度だけ許可'));
    AComboBox.Items.Add(DAIText('Für diese Projektsession', 'For this project session', 'Pour cette session du projet', 'このプロジェクトセッション中'));
    AComboBox.Items.Add(DAIText('Immer erlauben', 'Always allow', 'Toujours autoriser', '常に許可'));
  finally
    AComboBox.Items.EndUpdate;
  end;
end;

procedure TDAIOptionsFrame.RefreshServerStatus;
var
  LActive, LConnected: Boolean;
  LError, LText: string;
  LPort: Integer;
  LState: TDAIRegistrationPanelState;
begin
  LActive := TDAIRuntime.ServerActive;
  LConnected := TDAIRuntime.ServerConnected;
  FStartServerButton.Enabled := not LActive;
  FStopServerButton.Enabled := LActive;
  LError := Trim(TDAIRuntime.LastServerError);
  LState := rpsInactive;
  if LActive then
  begin
    if LConnected then
    begin
      LState := rpsCurrent;
      LText := DAIText('IDE am Broker angemeldet.', 'IDE connected to broker.', 'EDI connecté au broker.', 'IDEはブローカーに接続済みです。');
      LPort := TDAIRuntime.ServerPort;
      if LPort <> 0 then
        LText := LText + sLineBreak + Format('HTTP http://%s:%d%s', [CDAIDefaultBindAddress, LPort, CDAIMcpPath])
      else if TDAIRuntime.ServerHTTPRequested then
      begin
        LState := rpsWarning;
        LText := LText + sLineBreak + DAIText(
          'HTTP-Endpunkt noch nicht bestätigt.', 'HTTP endpoint not yet confirmed.', 'Point d’accès HTTP non confirmé.', 'HTTPエンドポイントは未確認です。');
      end;
    end
    else
    begin
      LState := rpsWarning;
      LText := DAIText('Verbindung zum DAI-Broker wird wiederhergestellt.', 'Reconnecting to the DAI broker.',
        'Reconnexion au broker DAI.', 'DAIブローカーに再接続しています。');
    end;
  end
  else if TDAISettings.Instance.Enabled then
    LText := DAIText(
      'Status: gestoppt; bereit zum Starten in dieser IDE.',
      'Status: stopped; ready to start in this IDE.',
      'État : arrêté ; prêt à démarrer dans cet IDE.',
      '状態: 停止中。このIDEで開始できます。')
  else
    LText := DAIText(
      'Status: gestoppt; automatischer Start deaktiviert.',
      'Status: stopped; automatic startup disabled.',
      'État : arrêté ; démarrage automatique désactivé.',
      '状態: 停止中。自動起動は無効です。');
  if LError <> '' then
  begin
    LState := rpsError;
    LText := LText + sLineBreak + LError;
  end;
  if FServerStatusMemo.Text <> LText then
    FServerStatusMemo.Text := LText;
  SetRegistrationPanel(FDAIActivationStatusPanel, LState,
    DAIText('DAI-Aktivierung', 'DAI activation', 'Activation de DAI', 'DAIの有効化') + sLineBreak + LText);
end;

procedure TDAIOptionsFrame.RefreshRegistrationStatus;
var
  LStatus: TJSONObject;
begin
  LStatus := nil;
  try
    try
      LStatus := TDAICodexRegistration.Status;
      FCodexStatusMemo.Text := 'Codex: ' + LStatus.GetValue<string>('codex_config') + ' – ' +
        IfThen(LStatus.GetValue<Boolean>('codex_entry_registered'), DAIText('registriert', 'registered', 'inscrit', '登録済み'), DAIText('nicht registriert',
          'not registered', 'non inscrit', '未登録'));
      FSkillStatusMemo.Text := DAIText('Skill: ', 'Skill: ', 'Skill : ', 'スキル: ') + LStatus.GetValue<string>('skill_file') + ' – ' +
        IfThen(LStatus.GetValue<Boolean>('skill_registered'), DAIText('registriert', 'registered', 'inscrit', '登録済み'), DAIText('nicht registriert', 'not registered',
          'non inscrit', '未登録'));
    except
      on E: Exception do
      begin
        FCodexStatusMemo.Text := DAIText(
          'Codex-Status nicht lesbar; Details in der Ergebnisliste.',
          'Cannot read Codex status; see the result list for details.',
          'Impossible de lire l’état de Codex ; consultez la liste des résultats.',
          'Codexの状態を読み取れません。結果一覧で詳細を確認してください。');
        FSkillStatusMemo.Text := DAIText('Skill-Status konnte nicht geprüft werden.', 'Could not check skill status.', 'Impossible de vérifier l’état du skill.',
          'スキルの状態を確認できませんでした。');
      end;
    end;
  finally
    LStatus.Free;
  end;
  LStatus := TDAIClientRegistration.Status('all');
  try
    DisplayClientStatus(LStatus, True);
  finally
    LStatus.Free;
  end;
end;

procedure TDAIOptionsFrame.DisplayClientStatus(const AStatus: TJSONObject; const AResetPanels: Boolean);
var
  LClient: TJSONValue;
  LClients: TJSONArray;
  LObject: TJSONObject;
  LText: string;
begin
  UpdateClientStatusPanels(AStatus, AResetPanels);
  FClientStatusMemo.Lines.BeginUpdate;
  try
    FClientStatusMemo.Clear;
    LClients := AStatus.GetValue<TJSONArray>('clients', nil);
    if not Assigned(LClients) then
      Exit;
    for LClient in LClients do
    begin
      if not (LClient is TJSONObject) then
        Continue;
      LObject := TJSONObject(LClient);
      if SelectedClient <> 'all' then
        if LObject.GetValue<string>('id', '') <> SelectedClient then Continue;
      LText := LObject.GetValue<string>('status', '');
      if MatchText(LText, ['manual_configuration', 'unsupported']) and LObject.GetValue<Boolean>('registered', False) then
        LText := DAIText('manuell eingerichtet (bestätigt)', 'manually configured (acknowledged)',
          'configuré manuellement (confirmé)', '手動設定済み（確認済み）')
      else LText := ClientRegistrationStatusText(LText);
      FClientStatusMemo.Lines.Add(LObject.GetValue<string>('label', ''));
      AddIndentedLines(FClientStatusMemo.Lines, DAIText('Status: ', 'Status: ', 'État : ', '状態: ') + LText);
      LText := LObject.GetValue<string>('server_name', '');
      if LText <> '' then AddIndentedLines(FClientStatusMemo.Lines, DAIText('MCP-Server: ', 'MCP server: ', 'Serveur MCP : ', 'MCPサーバー: ') + LText);
      LText := LObject.GetValue<string>('launcher_server', '');
      if LText <> '' then AddIndentedLines(FClientStatusMemo.Lines, DAIText('Starthelfer: ', 'Launcher: ', 'Lanceur : ', 'ランチャー: ') + LText);
      LText := LObject.GetValue<string>('path', '');
      AddIndentedLines(FClientStatusMemo.Lines, LText);
      LText := LObject.GetValue<string>('message', '');
      AddIndentedLines(FClientStatusMemo.Lines, LText);
      LText := LObject.GetValue<string>('backup', '');
      if LText <> '' then AddIndentedLines(FClientStatusMemo.Lines, DAIText('Sicherung: ', 'Backup: ', 'Sauvegarde : ', 'バックアップ: ') + LText);
    end;
  finally
    FClientStatusMemo.Lines.EndUpdate;
  end;
end;

function TDAIOptionsFrame.SelectedClient: string;
const
  CClients: array[0..9] of string = ('all', 'codex', 'claude-code', 'claude-desktop', 'eigent', 'gemini',
    'gemini-desktop', 'hermes', 'lm-studio', 'openclaw');
begin
  if (FClientComboBox.ItemIndex < Low(CClients)) or (FClientComboBox.ItemIndex > High(CClients)) then
    Exit('all');
  Result := CClients[FClientComboBox.ItemIndex];
end;

procedure TDAIOptionsFrame.ClientChanged(Sender: TObject);
begin
  RefreshRegistrationStatus;
end;

procedure TDAIOptionsFrame.RegisterClicked(Sender: TObject);
var
  LResult: TJSONObject;
begin
  try
    StoreSettings(False);
    try
      LResult := TDAIClientRegistration.RegisterFiles(SelectedClient);
      try
        RefreshRegistrationStatus;
        DisplayClientStatus(LResult);
      finally
        LResult.Free;
      end;
    finally
      TDAIIDEToolbar.CheckRegistrations;
    end;
  except
    on EAbort do
      Exit;
    on E: Exception do
      TaskMessageDlg('DAI', E.Message, mtError, [mbOK], 0);
  end;
end;

procedure TDAIOptionsFrame.SetPermissionComboLevel(const AComboBox: TComboBox; const ALevel: TDAIPermissionLevel);
begin
  case ALevel of
    plNever:
      AComboBox.ItemIndex := 1;
    plDeny:
      AComboBox.ItemIndex := 2;
    plOnce:
      AComboBox.ItemIndex := 3;
    plSession:
      AComboBox.ItemIndex := 4;
    plAlways:
      AComboBox.ItemIndex := 5;
  else
    AComboBox.ItemIndex := 0;
  end;
end;

procedure TDAIOptionsFrame.PermissionChanged(Sender: TObject);
var
  LCategory: TDAIPermissionCategory;
  LComboBox: TComboBox;
  LScope: TDAIPermissionScope;
begin
  if FLoadingPermissions or not (Sender is TComboBox) then
    Exit;
  LComboBox := TComboBox(Sender);
  LScope := TDAIPermissionScope(LComboBox.Tag div (Ord(High(TDAIPermissionCategory)) + 1));
  LCategory := TDAIPermissionCategory(LComboBox.Tag mod (Ord(High(TDAIPermissionCategory)) + 1));
  if not LComboBox.Enabled then
    Exit;
  FPermissionModified[LScope, LCategory] := True;
  if LScope = psGlobal then
    ResetProjectPermissionDraft(LCategory);
  RefreshInheritedPermissionHints;
end;

procedure TDAIOptionsFrame.ResetProjectPermissionDraft(const ACategory: TDAIPermissionCategory);
begin
  if (FPermissionProjectKey = '') or DAIPermissionCategoryIsGlobal(ACategory) then
    Exit;
  FPermissionComboBoxes[psProject, ACategory].ItemIndex := 6;
  FPermissionModified[psProject, ACategory] := True;
end;

procedure TDAIOptionsFrame.PermissionDialogClicked(Sender: TObject);
var
  LButton: TBitBtn;
  LCategory: TDAIPermissionCategory;
  LContext: TDAIRequestContext;
  LCurrentLevel: TDAIPermissionLevel;
  LDecision: TDAIPermissionPromptResult;
  LScope: TDAIPermissionScope;
begin
  if not (Sender is TBitBtn) then
    Exit;
  UpdateProjectPermissionState;
  LButton := TBitBtn(Sender);
  if not LButton.Enabled then
    Exit;
  LCategory := TDAIPermissionCategory(LButton.Tag);
  if FPermissionComboBoxes[psProject, LCategory].Enabled then
    LScope := psProject
  else
    LScope := psGlobal;
  LContext := PermissionContext(LScope);
  LCurrentLevel := PermissionLevelFromCombo(FPermissionComboBoxes[LScope, LCategory]);
  if (LScope = psProject) and (FPermissionComboBoxes[LScope, LCategory].ItemIndex = 6) then
    LCurrentLevel := PermissionLevelFromCombo(FPermissionComboBoxes[psGlobal, LCategory]);
  if not TDAIPermissionDialog.SelectForOptions(LCategory, LContext, LCurrentLevel, LDecision) then
    Exit;
  if LDecision.ApplyGlobally or DAIPermissionCategoryIsGlobal(LCategory) then
    LScope := psGlobal;
  SetPermissionComboLevel(FPermissionComboBoxes[LScope, LCategory], LDecision.Level);
  FPermissionModified[LScope, LCategory] := True;
  if LScope = psGlobal then
    ResetProjectPermissionDraft(LCategory);
  RefreshInheritedPermissionHints;
end;

procedure TDAIOptionsFrame.StoreToSettings;
begin
  StoreSettings(True);
end;

procedure TDAIOptionsFrame.StoreSettings(const ARefreshRegistrationHealth: Boolean);
var
  LCategory: TDAIPermissionCategory;
  LContext: TDAIRequestContext;
  LScope: TDAIPermissionScope;
  LPort: Integer;
  LToken: string;
  LError: string;
  LManager: TDAIPortReservations;
  LActivePort: Integer;
  LReview, LPreviousFollow: Boolean;
begin
  UpdateProjectPermissionState;
  ValidateWorkspace;
  LPreviousFollow := TDAISettings.Instance.FollowDirectoryLinks;
  LReview := False;
  LPort := StrToIntDef(Trim(FPortEdit.Text), 0);
  LToken := Trim(FTokenEdit.Text);
  if not TDAIRuntime.ValidateServerConfiguration(LPort, LToken, LError) then
    raise EArgumentException.Create(LError);
  if FHTTPEnabledCheckBox.Checked then
  begin
    SuggestPortManagement(LPort);
    LManager := TDAIPortReservations.Create;
    try
      if LManager.Exists then
        if LManager.OwnPorts(PortReservationKey) <> '' then
        begin
          LActivePort := 0;
          if TDAIRuntime.ServerActive then
            LActivePort := TDAIRuntime.ServerPort;
          LManager.Reserve(PortReservationKey, LPort, LActivePort, False);
        end;
    finally
      LManager.Free;
    end;
  end;
  TDAISettings.Instance.Enabled := FServerEnabledCheckBox.Checked;
  TDAISettings.Instance.LogAccessPoints := FLoggingCheckBox.Checked;
  TDAISettings.Instance.UseSharedConnectionSettings := FUseSharedConnectionSettingsCheckBox.Checked;
  TDAISettings.Instance.HTTPEnabled := FHTTPEnabledCheckBox.Checked;
  TDAISettings.Instance.Port := LPort;
  TDAISettings.Instance.Token := LToken;
  TDAISettings.Instance.CustomReadDirectories.Assign(FDirectoriesMemo.Lines);
  TDAISettings.Instance.CustomReadDirectoriesAlwaysAllowed := FDirectoriesAlwaysAllowedCheckBox.Checked;
  if FAllowIDEStartStopCheckBox.Checked <> FLoadedAllowIDEStartStop then
    TDAISettings.Instance.AllowIDEStartStop := FAllowIDEStartStopCheckBox.Checked;
  if FManualClientRegistrationCheckBox.Checked <> FManualRegistrationLoaded[FUseSharedConnectionSettingsCheckBox.Checked] then
    TDAISettings.Instance.ManualClientRegistration := FManualClientRegistrationCheckBox.Checked;
  if SelectedManualClients <> FManualClientsLoaded[FUseSharedConnectionSettingsCheckBox.Checked] then
    TDAISettings.Instance.ManualClientRegistrations := SelectedManualClients;
  try
    TDAISettings.Instance.FollowDirectoryLinks := FFollowDirectoryLinks.Checked;
    TDAISettings.Instance.Save;
  except
    TDAISettings.Instance.FollowDirectoryLinks := LPreviousFollow;
    TDAISettings.Instance.DiscardLifecycleChange;
    TDAISettings.Instance.DiscardManualRegistrationChange;
    raise;
  end;
  FLoadedAllowIDEStartStop := TDAISettings.Instance.AllowIDEStartStop;
  FAllowIDEStartStopCheckBox.Checked := FLoadedAllowIDEStartStop;
  LoadConnectionSettings;

  for LScope := Low(TDAIPermissionScope) to High(TDAIPermissionScope) do
  begin
    if (LScope = psProject) and (FPermissionProjectKey = '') then
      Continue;
    LContext := PermissionContext(LScope);
    if WorkspaceChanged(LScope) then
    begin
      TDAIWorkspace.Save(LContext.ProjectKey, WorkspaceRule(LScope));
      FLoadedWorkspace[LScope] := WorkspaceRule(LScope);
      if LScope = psProject then
        LReview := True;
    end;
    for LCategory := Low(TDAIPermissionCategory) to High(TDAIPermissionCategory) do
      if FPermissionModified[LScope, LCategory] and (LCategory <> pcReferenceRead) and
        ((LScope = psGlobal) or not DAIPermissionCategoryIsGlobal(LCategory)) then
      begin
        if (LScope = psProject) and (FPermissionComboBoxes[LScope, LCategory].ItemIndex = 6) then
          TDAIPermissionManager.Instance.UseGlobalLevelFromOptions(LCategory, LContext)
        else
          TDAIPermissionManager.Instance.SetLevelFromOptions(
            LCategory,
            PermissionLevelFromCombo(FPermissionComboBoxes[LScope, LCategory]),
            LContext
          );
        if (LScope = psProject) and ((FPermissionComboBoxes[LScope, LCategory].ItemIndex = 6) or
          (PermissionLevelFromCombo(FPermissionComboBoxes[LScope, LCategory]) in [plNever, plAsk, plAlways])) then
          LReview := True;
        FPermissionModified[LScope, LCategory] := False;
      end;
  end;
  if LReview then
    TDAIOTAPermissions.ReviewChanges(FPermissionProjectKey);

  if not TDAIRuntime.ApplySettings then
    TaskMessageDlg('DAI', TDAIRuntime.LastServerError, mtWarning, [mbOK], 0);
  RefreshServerStatus;
  if ARefreshRegistrationHealth then
    TDAIIDEToolbar.CheckRegistrations;
end;

procedure TDAIOptionsFrame.UnregisterClicked(Sender: TObject);
var
  LResult: TJSONObject;
begin
  try
    try
      LResult := TDAIClientRegistration.UnregisterFiles(SelectedClient);
      try
        RefreshRegistrationStatus;
        DisplayClientStatus(LResult);
      finally
        LResult.Free;
      end;
    finally
      TDAIIDEToolbar.CheckRegistrations;
    end;
  except
    on E: Exception do
      TaskMessageDlg('DAI', E.Message, mtError, [mbOK], 0);
  end;
end;

procedure TDAIOptionsFrame.FindRegistrationsClicked(Sender: TObject);
var
  LDialog: TDAIRegistrationCleanupDialog;
begin
  LDialog := TDAIRegistrationCleanupDialog.CreateForClient(SelectedClient);
  try
    LDialog.ShowModal;
  finally
    LDialog.Free;
    TDAIIDEToolbar.CheckRegistrations;
  end;
  RefreshRegistrationStatus;
end;

initialization
  GOptionsWheelShuttingDown := False;

finalization
  TDAIOptionsFrame.Shutdown;

end.
