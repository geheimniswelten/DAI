unit h5u.DAI.Windows.Interaction;

interface

uses
  System.JSON,
  Winapi.Windows;

type
  TDAIWindowsInteraction = class sealed
  public
    class function InspectWindow(const AWindowHandle: string; const AMaximumControls: Integer = 200; const ATimeoutMs: Integer = 1000): TJSONObject; static;
    class function SendKeys(const ATarget, ASnapshotToken: string; const AKeys: TArray<string>): TJSONObject; static;
    class function ClickControl(const ASnapshotToken, AControlHandle: string): TJSONObject; static;
  end;

{$IFDEF DAI_WINDOWS_INTERACTION_TEST}
type
  TDAITestSendInput = function(const ACount: UINT; var AInputs: TInput; const ASize: Integer): UINT;
  TDAITestKeyState = function(const AKey: Integer): SmallInt;
  TDAITestForeground = function: HWND;
  TDAITestFocus = function(var AInfo: TGUIThreadInfo): BOOL;
  TDAITestActivate = procedure(const AWindow: HWND);
var
  DAITestSendInput: TDAITestSendInput;
  DAITestKeyState: TDAITestKeyState;
  DAITestForeground: TDAITestForeground;
  DAITestFocus: TDAITestFocus;
  DAITestActivate: TDAITestActivate;
  DAITestSnapshotLifetime: Cardinal;
{$ENDIF}

implementation

uses
  System.Classes,
  System.Generics.Collections,
  System.SysUtils,
  Winapi.CommCtrl,
  Winapi.Messages,
  h5u.DAI.Windows.Inspection;

const
  CMaximumControls = 500;
  CMinimumTimeoutMs = 50;
  CMaximumTimeoutMs = 2000;
  CMessageTimeoutMs = 50;
  CMaximumSnapshots = 32;
  CSnapshotLifetimeMs = 30000;
  CMaximumTitle = 1024;
  CButtonTypeMask = $F;
  CProcessQueryLimitedInformation = $1000;

type
  TWindowIdentity = record
    Handle: HWND;
    Parent: HWND;
    Owner: HWND;
    ProcessId: DWORD;
    ThreadId: DWORD;
    ControlId: Integer;
    ClassName: string;
    NativeClass: string;
    Title: string;
    TextStatus: string;
    Visible: Boolean;
    Enabled: Boolean;
    PushButton: Boolean;
    function Matches(const AOther: TWindowIdentity): Boolean;
    function ToJson: TJSONObject;
  end;

  TWindowInteractionSnapshot = class;

  IWindowInteractionSnapshot = interface
    ['{83C25E3A-4DC0-4CFB-988F-55792A7BEEFB}']
    function GetSnapshot: TWindowInteractionSnapshot;
  end;

  TWindowInteractionSnapshot = class(TInterfacedObject, IWindowInteractionSnapshot)
  private
    FProcess: THandle;
    FProcessId: DWORD;
    FCreatedAt: UInt64;
    FExecutable: string;
    FRoot: TWindowIdentity;
    FControls: TList<TWindowIdentity>;
    FToken: string;
    FExpiresAt: UInt64;
    FDeadline: UInt64;
    FMaximumControls: Integer;
    FTruncated: Boolean;
    function GetSnapshot: TWindowInteractionSnapshot;
    function IncludeChild(const AHandle: HWND): Boolean;
  public
    constructor Create(const ARootHandle: HWND; const AMaximumControls, ATimeoutMs: Integer);
    destructor Destroy; override;
    procedure Capture;
    procedure ValidateRoot;
    function RequireControl(const AHandle: HWND): TWindowIdentity;
    function ToJson: TJSONObject;
  end;

  TKeyChord = record
    Codes: TArray<Word>;
    Names: TArray<string>;
  end;

var
  GSnapshotLock: TObject;
  GInputLock: TObject;
  GSnapshots: TList<IWindowInteractionSnapshot>;

function QueryProcessImage(AProcess: THandle; AFlags: DWORD; AImage: PWideChar; var ALength: DWORD): BOOL; stdcall;
  external kernel32 name 'QueryFullProcessImageNameW';

function HandleText(const AHandle: HWND): string;
begin
  Result := '0x' + IntToHex(NativeUInt(AHandle), SizeOf(HWND) * 2);
end;

function RequireHandle(const AValue, AParameterName: string): HWND;
var
  LIndex: Integer;
  LValue: UInt64;
begin
  if not AValue.StartsWith('0x', True) or not (Length(AValue) in [3..18]) then
    raise EArgumentException.CreateFmt('%s muss ein hexadezimaler Fensterhandle sein.', [AParameterName]);
  for LIndex := 3 to Length(AValue) do
    if not CharInSet(AValue[LIndex], ['0'..'9', 'A'..'F', 'a'..'f']) then
      raise EArgumentException.CreateFmt('%s muss ein hexadezimaler Fensterhandle sein.', [AParameterName]);
  if not TryStrToUInt64('$' + Copy(AValue, 3, MaxInt), LValue) or (LValue = 0) then
    raise EArgumentException.CreateFmt('%s ist ungültig.', [AParameterName]);
{$IFDEF CPUX86}
  if LValue > High(NativeUInt) then
    raise EArgumentException.CreateFmt('%s ist ungültig.', [AParameterName]);
{$ENDIF}
  Result := HWND(NativeUInt(LValue));
end;

function WindowClassName(const AHandle: HWND; const AReal: Boolean): string;
var
  LBuffer: array[0..255] of Char;
  LLength: Integer;
begin
  if AReal then
    LLength := Integer(RealGetWindowClassW(AHandle, LBuffer, Length(LBuffer)))
  else
    LLength := GetClassNameW(AHandle, LBuffer, Length(LBuffer));
  SetString(Result, PChar(@LBuffer[0]), LLength);
end;

function WindowIsProtected(const AHandle: HWND): Boolean;
var
  LOwner: HWND;
  LProcessId: DWORD;
  LTitle: array[0..3] of Char;
begin
  if TDAIWindowService.IsProtectedPermissionWindow(AHandle) then
    Exit(True);
  LOwner := GetAncestor(AHandle, GA_ROOT);
  while LOwner <> 0 do
  begin
    if TDAIWindowService.IsProtectedPermissionWindow(LOwner) then
      Exit(True);
    // Other IDE processes do not share this package's permission-window registry.
    LProcessId := 0;
    if (GetWindowThreadProcessId(LOwner, @LProcessId) <> 0) and (LProcessId <> GetCurrentProcessId) and
      (WindowClassName(LOwner, False) = '#32770') and (GetWindowTextLengthW(LOwner) = 3) and
      (GetWindowTextW(LOwner, LTitle, Length(LTitle)) = 3) and (string(LTitle) = 'DAI') then
      Exit(True);
    LOwner := GetWindow(LOwner, GW_OWNER);
  end;
  Result := False;
end;

function BoundedMessageTimeout(const ADeadline: UInt64): DWORD;
var
  LNow: UInt64;
begin
  LNow := GetTickCount64;
  if LNow >= ADeadline then
    Exit(0);
  if ADeadline - LNow > CMessageTimeoutMs then
    Exit(CMessageTimeoutMs);
  Result := DWORD(ADeadline - LNow);
end;

function IsPushButton(const AHandle: HWND; const AThreadId: DWORD; const ANativeClass: string; const ADeadline: UInt64): Boolean;
var
  LStyle: NativeInt;
  LTimeout: DWORD;
  LDialogCode: DWORD_PTR;
  LNativeClass: string;
begin
  LNativeClass := LowerCase(ANativeClass);
  if (LNativeClass = 'static') or LNativeClass.Contains('edit') or LNativeClass.Contains('combo') or LNativeClass.Contains('memo') or
    LNativeClass.Contains('rich') then
    Exit(False);
  LStyle := GetWindowLongPtr(AHandle, GWL_STYLE);
  if not ((LStyle and CButtonTypeMask) in [BS_PUSHBUTTON, BS_DEFPUSHBUTTON, BS_OWNERDRAW, BS_SPLITBUTTON, BS_DEFSPLITBUTTON,
    BS_COMMANDLINK, BS_DEFCOMMANDLINK]) then
    Exit(False);
  if SameText(ANativeClass, 'Button') then
    Exit(True);
  // Frameworks can superclass BUTTON under their own registered name.
  // DLGC_BUTTON advertises the button behavior independently of that name.
  LTimeout := BoundedMessageTimeout(ADeadline);
  if (AThreadId = GetCurrentThreadId) or (LTimeout = 0) then
    Exit(False);
  LDialogCode := 0;
  Result := (SendMessageTimeoutW(AHandle, WM_GETDLGCODE, 0, 0,
    SMTO_ABORTIFHUNG or SMTO_BLOCK or SMTO_ERRORONEXIT, LTimeout, @LDialogCode) <> 0) and
    ((LDialogCode and DLGC_BUTTON) <> 0) and ((LDialogCode and (DLGC_RADIOBUTTON or DLGC_STATIC or DLGC_HASSETSEL)) = 0);
end;

procedure ReadCaption(var AWindow: TWindowIdentity; const AIsRoot: Boolean; const ADeadline: UInt64);
var
  LText: array[0..CMaximumTitle] of Char;
  LTimeout: DWORD;
  LMessageResult: DWORD_PTR;
begin
  AWindow.TextStatus := 'omitted';
  if not AIsRoot and not AWindow.PushButton then
  begin
    if not SameText(AWindow.NativeClass, 'Static') or
      ((GetWindowLongPtr(AWindow.Handle, GWL_STYLE) and SS_TYPEMASK) in [SS_ICON, SS_BITMAP, SS_ENHMETAFILE]) then
      Exit;
  end;
  // Read cached top-level titles externally. For child captions use WM_GETTEXT
  // only across processes, where USER marshals the buffer.
  if AWindow.ProcessId = GetCurrentProcessId then
    Exit;
  FillChar(LText, SizeOf(LText), 0);
  if AIsRoot then
    GetWindowTextW(AWindow.Handle, LText, Length(LText))
  else
  begin
    LTimeout := BoundedMessageTimeout(ADeadline);
    if LTimeout = 0 then
    begin
      AWindow.TextStatus := 'deadline_exceeded';
      Exit;
    end;
    LMessageResult := 0;
    if SendMessageTimeoutW(AWindow.Handle, WM_GETTEXT, Length(LText), LPARAM(@LText[0]),
      SMTO_ABORTIFHUNG or SMTO_BLOCK or SMTO_ERRORONEXIT, LTimeout, @LMessageResult) = 0 then
    begin
      AWindow.TextStatus := 'unavailable';
      Exit;
    end;
  end;
  AWindow.Title := string(LText);
  if Length(AWindow.Title) = CMaximumTitle then
    AWindow.TextStatus := 'truncated'
  else
    AWindow.TextStatus := 'available';
end;

function ReadWindowIdentity(const AHandle, ARoot: HWND; const AProcessId: DWORD; const ADeadline: UInt64; out AWindow: TWindowIdentity): Boolean;
var
  LActualProcessId: DWORD;
begin
  AWindow := Default(TWindowIdentity);
  AWindow.ThreadId := GetWindowThreadProcessId(AHandle, @AWindow.ProcessId);
  if (AWindow.ThreadId = 0) or (AWindow.ProcessId <> AProcessId) or
    (GetAncestor(AHandle, GA_ROOT) <> ARoot) or WindowIsProtected(AHandle) then
    Exit(False);
  AWindow.Handle := AHandle;
  AWindow.Parent := GetAncestor(AHandle, GA_PARENT);
  AWindow.Owner := GetWindow(AHandle, GW_OWNER);
  AWindow.ControlId := GetDlgCtrlID(AHandle);
  AWindow.ClassName := WindowClassName(AHandle, False);
  if AWindow.ClassName = '' then
    Exit(False);
  AWindow.NativeClass := WindowClassName(AHandle, True);
  AWindow.Visible := IsWindowVisible(AHandle);
  AWindow.Enabled := IsWindowEnabled(AHandle);
  AWindow.PushButton := (AHandle <> ARoot) and IsPushButton(AHandle, AWindow.ThreadId, AWindow.NativeClass, ADeadline);
  ReadCaption(AWindow, AHandle = ARoot, ADeadline);
  LActualProcessId := 0;
  Result := (GetWindowThreadProcessId(AHandle, @LActualProcessId) = AWindow.ThreadId) and (LActualProcessId = AProcessId) and
    (GetAncestor(AHandle, GA_ROOT) = ARoot) and (GetAncestor(AHandle, GA_PARENT) = AWindow.Parent) and
    (GetWindow(AHandle, GW_OWNER) = AWindow.Owner) and (WindowClassName(AHandle, False) = AWindow.ClassName) and
    not WindowIsProtected(AHandle);
end;

function TWindowIdentity.Matches(const AOther: TWindowIdentity): Boolean;
begin
  Result := (Handle = AOther.Handle) and (Parent = AOther.Parent) and (Owner = AOther.Owner) and
    (ProcessId = AOther.ProcessId) and (ThreadId = AOther.ThreadId) and (ControlId = AOther.ControlId) and
    (ClassName = AOther.ClassName) and (NativeClass = AOther.NativeClass) and (PushButton = AOther.PushButton) and
    (TextStatus = AOther.TextStatus) and (Title = AOther.Title);
end;

function TWindowIdentity.ToJson: TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('handle', HandleText(Handle));
  Result.AddPair('parent_handle', HandleText(Parent));
  Result.AddPair('owner_handle', HandleText(Owner));
  Result.AddPair('process_id', TJSONNumber.Create(Int64(ProcessId)));
  Result.AddPair('thread_id', TJSONNumber.Create(Int64(ThreadId)));
  Result.AddPair('class_name', ClassName);
  Result.AddPair('native_class', NativeClass);
  Result.AddPair('title', Title);
  Result.AddPair('text_status', TextStatus);
  Result.AddPair('visible', TJSONBool.Create(Visible));
  Result.AddPair('enabled', TJSONBool.Create(Enabled));
  Result.AddPair('button', TJSONBool.Create(PushButton));
end;

constructor TWindowInteractionSnapshot.Create(const ARootHandle: HWND; const AMaximumControls, ATimeoutMs: Integer);
var
  LCreationTime, LExitTime, LKernelTime, LUserTime: TFileTime;
  LPath: array[0..32767] of Char;
  LLength: DWORD;
begin
  inherited Create;
  FDeadline := GetTickCount64 + UInt64(ATimeoutMs);
  FMaximumControls := AMaximumControls;
  FRoot.Handle := ARootHandle;
  FControls := TList<TWindowIdentity>.Create;
  if (GetWindowThreadProcessId(ARootHandle, @FProcessId) = 0) or WindowIsProtected(ARootHandle) then
    raise EInvalidOperation.Create('Das lokale Fenster ist nicht verfügbar.');
  FProcess := OpenProcess(CProcessQueryLimitedInformation or SYNCHRONIZE, False, FProcessId);
  if FProcess = 0 then
    RaiseLastOSError;
  if not GetProcessTimes(FProcess, LCreationTime, LExitTime, LKernelTime, LUserTime) then
    RaiseLastOSError;
  FCreatedAt := (UInt64(LCreationTime.dwHighDateTime) shl 32) or UInt64(LCreationTime.dwLowDateTime);
  LLength := Length(LPath);
  if not QueryProcessImage(FProcess, 0, LPath, LLength) then
    RaiseLastOSError;
  SetString(FExecutable, PChar(@LPath[0]), LLength);
end;

destructor TWindowInteractionSnapshot.Destroy;
begin
  if FProcess <> 0 then
    CloseHandle(FProcess);
  FControls.Free;
  inherited;
end;

function TWindowInteractionSnapshot.GetSnapshot: TWindowInteractionSnapshot;
begin
  Result := Self;
end;

function TWindowInteractionSnapshot.IncludeChild(const AHandle: HWND): Boolean;
var
  LChild: TWindowIdentity;
begin
  if (FControls.Count >= FMaximumControls) or (GetTickCount64 >= FDeadline) then
  begin
    FTruncated := True;
    Exit(False);
  end;
  if ReadWindowIdentity(AHandle, FRoot.Handle, FProcessId, FDeadline, LChild) then
    FControls.Add(LChild);
  Result := True;
end;

function EnumInteractionChildren(const AHandle: HWND; const AParameter: LPARAM): BOOL; stdcall;
var
  LSnapshot: TWindowInteractionSnapshot;
begin
  LSnapshot := TWindowInteractionSnapshot(Pointer(AParameter));
  try
    Result := LSnapshot.IncludeChild(AHandle);
  except
    LSnapshot.FTruncated := True;
    Result := False;
  end;
end;

procedure TWindowInteractionSnapshot.Capture;
var
  LRootHandle: HWND;
  LGuid: TGUID;
  LLifetime: Cardinal;
begin
  LRootHandle := FRoot.Handle;
  if not ReadWindowIdentity(LRootHandle, LRootHandle, FProcessId, FDeadline, FRoot) then
    raise EInvalidOperation.Create('Das lokale Fenster konnte nicht mit seiner Prozessidentität gelesen werden.');
  if FMaximumControls > 0 then
    EnumChildWindows(FRoot.Handle, @EnumInteractionChildren, LPARAM(Pointer(Self)));
  if GetTickCount64 >= FDeadline then
    FTruncated := True;
  ValidateRoot;
  if CreateGUID(LGuid) <> S_OK then
    raise EInvalidOperation.Create('Die Fenster-Momentaufnahme konnte nicht erstellt werden.');
  FToken := GUIDToString(LGuid);
  LLifetime := CSnapshotLifetimeMs;
{$IFDEF DAI_WINDOWS_INTERACTION_TEST}
  if DAITestSnapshotLifetime <> 0 then
    LLifetime := DAITestSnapshotLifetime;
{$ENDIF}
  FExpiresAt := GetTickCount64 + LLifetime;
end;

procedure TWindowInteractionSnapshot.ValidateRoot;
var
  LCurrent: TWindowIdentity;
begin
  if (FExpiresAt <> 0) and (GetTickCount64 >= FExpiresAt) then
    raise EInvalidOperation.Create('Der Fenster-Snapshot ist abgelaufen. Verwenden Sie ui_window_inspect erneut.');
  if (WaitForSingleObject(FProcess, 0) <> WAIT_TIMEOUT) or
    not ReadWindowIdentity(FRoot.Handle, FRoot.Handle, FProcessId, GetTickCount64 + CMessageTimeoutMs, LCurrent) or
    not FRoot.Matches(LCurrent) then
    raise EInvalidOperation.Create('Das Fenster oder sein lokaler Prozess hat sich seit der Momentaufnahme geändert.');
end;

function TWindowInteractionSnapshot.RequireControl(const AHandle: HWND): TWindowIdentity;
var
  LControl, LCurrent: TWindowIdentity;
  LParent: HWND;
begin
  for LControl in FControls do
    if LControl.Handle = AHandle then
    begin
      if not LControl.PushButton or (LControl.TextStatus <> 'available') then
        raise EInvalidOperation.Create('Die Momentaufnahme enthält keinen identifizierbaren nativen Druckknopf für diesen Handle.');
      ValidateRoot;
      if not ReadWindowIdentity(AHandle, FRoot.Handle, FProcessId, GetTickCount64 + CMessageTimeoutMs, LCurrent) or
        not LControl.Matches(LCurrent) then
        raise EInvalidOperation.Create('Der Button hat sich seit der Momentaufnahme geändert.');
      if not LCurrent.Visible or not LCurrent.Enabled then
        raise EInvalidOperation.Create('Der Button ist ausgeblendet oder deaktiviert.');
      LParent := LCurrent.Parent;
      while LParent <> 0 do
      begin
        if not IsWindowEnabled(LParent) or WindowIsProtected(LParent) then
          raise EInvalidOperation.Create('Ein übergeordnetes Fenster des Buttons ist deaktiviert oder geschützt.');
        if LParent = FRoot.Handle then
          Exit(LCurrent);
        LParent := GetAncestor(LParent, GA_PARENT);
      end;
      raise EInvalidOperation.Create('Der Button gehört nicht mehr zum Fenster aus der Momentaufnahme.');
    end;
  raise EInvalidOperation.Create('Dieser Buttonhandle wurde in der Fenster-Momentaufnahme nicht erfasst.');
end;

function TWindowInteractionSnapshot.ToJson: TJSONObject;
var
  LChildren: TJSONArray;
  LChild: TWindowIdentity;
  LRemaining: Int64;
  LNow: UInt64;
begin
  LNow := GetTickCount64;
  LRemaining := 0;
  if FExpiresAt > LNow then
    LRemaining := Int64(FExpiresAt - LNow);
  Result := TJSONObject.Create;
  Result.AddPair('scope', 'local');
  Result.AddPair('snapshot_token', FToken);
  Result.AddPair('expires_in_ms', TJSONNumber.Create(LRemaining));
  Result.AddPair('process_id', TJSONNumber.Create(Int64(FProcessId)));
  Result.AddPair('process_created_at_filetime', UIntToStr(FCreatedAt));
  Result.AddPair('executable', FExecutable);
  Result.AddPair('window', FRoot.ToJson);
  LChildren := TJSONArray.Create;
  Result.AddPair('controls', LChildren);
  for LChild in FControls do
    LChildren.AddElement(LChild.ToJson);
  Result.AddPair('truncated', TJSONBool.Create(FTruncated));
end;

procedure PruneSnapshots;
var
  LIndex: Integer;
  LSnapshot: TWindowInteractionSnapshot;
  LNow: UInt64;
begin
  LNow := GetTickCount64;
  for LIndex := GSnapshots.Count - 1 downto 0 do
  begin
    LSnapshot := GSnapshots[LIndex].GetSnapshot;
    if LSnapshot.FExpiresAt <= LNow then
      GSnapshots.Delete(LIndex);
  end;
end;

function RequireSnapshot(const AToken: string): IWindowInteractionSnapshot;
var
  LEntry: IWindowInteractionSnapshot;
begin
  System.TMonitor.Enter(GSnapshotLock);
  try
    PruneSnapshots;
    for LEntry in GSnapshots do
      if LEntry.GetSnapshot.FToken = AToken then
        Exit(LEntry);
  finally
    System.TMonitor.Exit(GSnapshotLock);
  end;
  raise EInvalidOperation.Create('Der Fenster-Snapshot ist ungültig oder abgelaufen. Verwenden Sie ui_window_inspect erneut.');
end;

class function TDAIWindowsInteraction.InspectWindow(const AWindowHandle: string; const AMaximumControls, ATimeoutMs: Integer): TJSONObject;
var
  LHandle, LRoot: HWND;
  LProcessId, LRootProcessId: DWORD;
  LSnapshot: TWindowInteractionSnapshot;
  LLifetime: IWindowInteractionSnapshot;
begin
  if (AMaximumControls < 0) or (AMaximumControls > CMaximumControls) or (ATimeoutMs < CMinimumTimeoutMs) or (ATimeoutMs > CMaximumTimeoutMs) then
    raise EArgumentException.Create('maximum_controls muss zwischen 0 und 500 und timeout_ms zwischen 50 und 2000 liegen.');
  LHandle := RequireHandle(AWindowHandle, 'window_handle');
  LRoot := GetAncestor(LHandle, GA_ROOT);
  if (LRoot = 0) or WindowIsProtected(LHandle) or
    (GetWindowThreadProcessId(LHandle, @LProcessId) = 0) or
    (GetWindowThreadProcessId(LRoot, @LRootProcessId) = 0) or (LProcessId <> LRootProcessId) then
    raise EInvalidOperation.Create('Der Handle bezeichnet kein zugängliches lokales Fenster.');
  LSnapshot := TWindowInteractionSnapshot.Create(LRoot, AMaximumControls, ATimeoutMs);
  LLifetime := LSnapshot;
  LSnapshot.Capture;
  Result := LSnapshot.ToJson;
  try
    System.TMonitor.Enter(GSnapshotLock);
    try
      PruneSnapshots;
      if GSnapshots.Count >= CMaximumSnapshots then
        GSnapshots.Delete(0);
      GSnapshots.Add(LLifetime);
    finally
      System.TMonitor.Exit(GSnapshotLock);
    end;
  except
    Result.Free;
    raise;
  end;
end;

function ModifierCode(const AName: string): Word;
begin
  if AName = 'CTRL' then
    Exit(VK_LCONTROL);
  if AName = 'SHIFT' then
    Exit(VK_LSHIFT);
  if AName = 'ALT' then
    Exit(VK_LMENU);
  if AName = 'WIN' then
    Exit(VK_LWIN);
  Result := 0;
end;

function OrdinaryKeyCode(const AName: string): Word;
const
  CNames: array[0..16] of string = ('ENTER', 'ESC', 'TAB', 'SPACE', 'BACKSPACE', 'DELETE', 'INSERT', 'HOME', 'END',
    'PAGEUP', 'PAGEDOWN', 'LEFT', 'RIGHT', 'UP', 'DOWN', 'CAPSLOCK', 'PRINTSCREEN');
  CCodes: array[0..16] of Word = (VK_RETURN, VK_ESCAPE, VK_TAB, VK_SPACE, VK_BACK, VK_DELETE, VK_INSERT, VK_HOME, VK_END,
    VK_PRIOR, VK_NEXT, VK_LEFT, VK_RIGHT, VK_UP, VK_DOWN, VK_CAPITAL, VK_SNAPSHOT);
var
  LIndex: Integer;
begin
  if (Length(AName) = 1) and CharInSet(AName[1], ['A'..'Z', '0'..'9']) then
    Exit(Ord(AName[1]));
  if (Length(AName) in [2, 3]) and (AName[1] = 'F') and TryStrToInt(Copy(AName, 2, MaxInt), LIndex) and
    (LIndex in [1..24]) and (AName = 'F' + IntToStr(LIndex)) then
    Exit(VK_F1 + LIndex - 1);
  for LIndex := Low(CNames) to High(CNames) do
    if AName = CNames[LIndex] then
      Exit(CCodes[LIndex]);
  Result := 0;
end;

function ParseChord(const AKeys: TArray<string>): TKeyChord;
var
  LIndex, LPrevious: Integer;
  LKey: Word;
  LName: string;
begin
  if not (Length(AKeys) in [1..5]) then
    raise EArgumentException.Create('keys erwartet bis zu vier Modifikatoren und genau eine abschließende Taste.');
  SetLength(Result.Codes, Length(AKeys));
  SetLength(Result.Names, Length(AKeys));
  for LIndex := 0 to High(AKeys) do
  begin
    if Length(AKeys[LIndex]) > 24 then
      raise EArgumentException.Create('Ein Tastenname darf höchstens 24 Zeichen umfassen.');
    LName := UpperCase(Trim(AKeys[LIndex]));
    if LIndex = High(AKeys) then
    begin
      LKey := OrdinaryKeyCode(LName);
      if LKey = 0 then
        raise EArgumentException.Create('Die letzte Taste muss A–Z, 0–9, F1–F24 oder eine unterstützte Sondertaste sein.');
    end
    else
    begin
      LKey := ModifierCode(LName);
      if LKey = 0 then
        raise EArgumentException.Create('Vor der letzten Taste sind nur CTRL, SHIFT, ALT und WIN erlaubt.');
      for LPrevious := 0 to LIndex - 1 do
        if Result.Codes[LPrevious] = LKey then
          raise EArgumentException.Create('Ein Modifikator darf nur einmal vorkommen.');
    end;
    Result.Names[LIndex] := LName;
    Result.Codes[LIndex] := LKey;
  end;
end;

function KeyEvent(const AKey: Word; const AUp: Boolean): TInput;
begin
  Result := Default(TInput);
  Result.Itype := INPUT_KEYBOARD;
  Result.ki.wVk := AKey;
  if (MapVirtualKeyW(AKey, MAPVK_VK_TO_VSC_EX) shr 8) = $E0 then
    Result.ki.dwFlags := KEYEVENTF_EXTENDEDKEY;
  if AUp then
    Result.ki.dwFlags := Result.ki.dwFlags or KEYEVENTF_KEYUP;
end;

function InputSend(const ACount: UINT; var AInputs: TInput): UINT;
begin
{$IFDEF DAI_WINDOWS_INTERACTION_TEST}
  if Assigned(DAITestSendInput) then
    Exit(DAITestSendInput(ACount, AInputs, SizeOf(TInput)));
{$ENDIF}
  Result := SendInput(ACount, AInputs, SizeOf(TInput));
end;

function KeyIsDown(const AVirtualKey: Integer): Boolean;
begin
{$IFDEF DAI_WINDOWS_INTERACTION_TEST}
  if Assigned(DAITestKeyState) then
    Exit(DAITestKeyState(AVirtualKey) < 0);
{$ENDIF}
  Result := GetAsyncKeyState(AVirtualKey) < 0;
end;

procedure RequireUnpressedKeys(const AFinalKey: Word);
const
  CModifiers: array[0..7] of Integer = (VK_LCONTROL, VK_RCONTROL, VK_LSHIFT, VK_RSHIFT, VK_LMENU, VK_RMENU, VK_LWIN, VK_RWIN);
var
  LModifier: Integer;
begin
  for LModifier in CModifiers do
    if KeyIsDown(LModifier) then
      raise EInvalidOperation.Create('Eine Modifikatortaste ist bereits gedrückt. Die Eingabe wurde nicht gestartet.');
  if KeyIsDown(AFinalKey) then
    raise EInvalidOperation.Create('Die angeforderte Taste ist bereits gedrückt. Die Eingabe wurde nicht gestartet.');
end;

function ForegroundWindow: HWND;
begin
{$IFDEF DAI_WINDOWS_INTERACTION_TEST}
  if Assigned(DAITestForeground) then
    Exit(DAITestForeground);
{$ENDIF}
  Result := GetForegroundWindow;
end;

function ReadForegroundFocus(var AInfo: TGUIThreadInfo): Boolean;
begin
  AInfo := Default(TGUIThreadInfo);
  AInfo.cbSize := SizeOf(AInfo);
{$IFDEF DAI_WINDOWS_INTERACTION_TEST}
  if Assigned(DAITestFocus) then
    Exit(DAITestFocus(AInfo));
{$ENDIF}
  Result := GetGUIThreadInfo(0, AInfo);
end;

procedure RequireSafeForeground(const AExpectedWindow: HWND);
var
  LForeground: HWND;
  LGui: TGUIThreadInfo;
  LHasFocusInfo: Boolean;
  LFocusProcessId, LExpectedProcessId: DWORD;
begin
  LForeground := ForegroundWindow;
  LHasFocusInfo := ReadForegroundFocus(LGui);
  if WindowIsProtected(LForeground) or
    (LHasFocusInfo and (WindowIsProtected(LGui.hwndFocus) or WindowIsProtected(LGui.hwndActive))) then
    raise EInvalidOperation.Create('Der Vordergrund gehört zu einem geschützten DAI-Berechtigungsdialog.');
  if AExpectedWindow = 0 then
    Exit;
  if (LForeground <> AExpectedWindow) or not LHasFocusInfo or (LGui.hwndActive <> AExpectedWindow) or
    (GetAncestor(LGui.hwndFocus, GA_ROOT) <> AExpectedWindow) or
    (GetWindowThreadProcessId(LGui.hwndFocus, @LFocusProcessId) = 0) or
    (GetWindowThreadProcessId(AExpectedWindow, @LExpectedProcessId) = 0) or
    (LFocusProcessId <> LExpectedProcessId) or (ForegroundWindow <> AExpectedWindow) then
    raise EInvalidOperation.Create('Windows hat den Eingabefokus nicht bestätigt. Bringen Sie das ausgewählte Fenster in den Vordergrund und versuchen Sie es erneut.');
end;

procedure ActivateWindow(const AWindow: HWND);
begin
  if ForegroundWindow = AWindow then
    Exit;
{$IFDEF DAI_WINDOWS_INTERACTION_TEST}
  if Assigned(DAITestActivate) then
  begin
    DAITestActivate(AWindow);
    Exit;
  end;
{$ENDIF}
  if IsIconic(AWindow) then
    ShowWindowAsync(AWindow, SW_RESTORE);
  SetForegroundWindow(AWindow);
end;

function InsertChord(const ATarget: string; const AChord: TKeyChord; const AExpectedWindow: HWND): TJSONObject;
var
  LInput: array[0..9] of TInput;
  LCleanup: array[0..4] of TInput;
  LRequested, LInserted, LCleanupRequested, LCleanupInserted, LCleanupBatch, LError, LCleanupError: UINT;
  LIndex, LUnreleased, LKeyCount: Integer;
  LNames: TJSONArray;
  LName: string;
begin
  LKeyCount := Length(AChord.Codes);
  LRequested := UINT(LKeyCount * 2);
  for LIndex := 0 to LKeyCount - 1 do
  begin
    LInput[LIndex] := KeyEvent(AChord.Codes[LIndex], False);
    LInput[Integer(LRequested) - 1 - LIndex] := KeyEvent(AChord.Codes[LIndex], True);
  end;
  RequireUnpressedKeys(AChord.Codes[High(AChord.Codes)]);
  RequireSafeForeground(AExpectedWindow);
  SetLastError(ERROR_SUCCESS);
  LInserted := InputSend(LRequested, LInput[0]);
  LError := GetLastError;
  LCleanupRequested := 0;
  LCleanupInserted := 0;
  LCleanupError := ERROR_SUCCESS;
  if (LInserted > 0) and (LInserted < LRequested) then
  begin
    LUnreleased := Integer(LInserted);
    if LUnreleased > LKeyCount then
      LUnreleased := Integer(LRequested - LInserted);
    LCleanupRequested := UINT(LUnreleased);
    for LIndex := 0 to LUnreleased - 1 do
      LCleanup[LIndex] := KeyEvent(AChord.Codes[LUnreleased - 1 - LIndex], True);
    repeat
      SetLastError(ERROR_SUCCESS);
      LCleanupBatch := InputSend(LCleanupRequested - LCleanupInserted, LCleanup[LCleanupInserted]);
      LCleanupError := GetLastError;
      Inc(LCleanupInserted, LCleanupBatch);
    until (LCleanupBatch = 0) or (LCleanupInserted = LCleanupRequested);
  end;

  Result := TJSONObject.Create;
  Result.AddPair('target', ATarget);
  if AExpectedWindow <> 0 then
    Result.AddPair('window_handle', HandleText(AExpectedWindow));
  LNames := TJSONArray.Create;
  Result.AddPair('keys', LNames);
  for LName in AChord.Names do
    LNames.Add(LName);
  Result.AddPair('input_events_requested', TJSONNumber.Create(Int64(LRequested)));
  Result.AddPair('input_events_inserted', TJSONNumber.Create(Int64(LInserted)));
  Result.AddPair('cleanup_events_requested', TJSONNumber.Create(Int64(LCleanupRequested)));
  Result.AddPair('cleanup_events_inserted', TJSONNumber.Create(Int64(LCleanupInserted)));
  Result.AddPair('inserted', TJSONBool.Create(LInserted = LRequested));
  Result.AddPair('handled', TJSONNull.Create);
  if (LInserted < LRequested) and (LError <> ERROR_SUCCESS) then
    Result.AddPair('win32_error', TJSONNumber.Create(Int64(LError)));
  if (LCleanupInserted < LCleanupRequested) and (LCleanupError <> ERROR_SUCCESS) then
    Result.AddPair('cleanup_win32_error', TJSONNumber.Create(Int64(LCleanupError)));
end;

class function TDAIWindowsInteraction.SendKeys(const ATarget, ASnapshotToken: string; const AKeys: TArray<string>): TJSONObject;
var
  LChord: TKeyChord;
  LTarget: string;
  LHandle: HWND;
  LLifetime: IWindowInteractionSnapshot;
  LSnapshot: TWindowInteractionSnapshot;
begin
  LTarget := LowerCase(ATarget);
  if (LTarget <> 'window') and (LTarget <> 'system') then
    raise EArgumentException.Create('target muss window oder system sein.');
  if (LTarget = 'system') and (ASnapshotToken <> '') then
    raise EArgumentException.Create('snapshot_token gehört nur zu target=window.');
  LChord := ParseChord(AKeys);
  LHandle := 0;
  System.TMonitor.Enter(GInputLock);
  try
    if LTarget = 'window' then
    begin
      LLifetime := RequireSnapshot(ASnapshotToken);
      LSnapshot := LLifetime.GetSnapshot;
      LSnapshot.ValidateRoot;
      LHandle := LSnapshot.FRoot.Handle;
      if not IsWindowVisible(LHandle) or not IsWindowEnabled(LHandle) then
        raise EInvalidOperation.Create('Das ausgewählte Fenster ist ausgeblendet oder deaktiviert.');
      RequireSafeForeground(0);
      RequireUnpressedKeys(LChord.Codes[High(LChord.Codes)]);
      ActivateWindow(LHandle);
      LSnapshot.ValidateRoot;
    end;
    Result := InsertChord(LTarget, LChord, LHandle);
  finally
    System.TMonitor.Exit(GInputLock);
  end;
end;

class function TDAIWindowsInteraction.ClickControl(const ASnapshotToken, AControlHandle: string): TJSONObject;
var
  LLifetime: IWindowInteractionSnapshot;
  LSnapshot: TWindowInteractionSnapshot;
  LControl: TWindowIdentity;
  LQueued: Boolean;
  LError: DWORD;
begin
  LLifetime := RequireSnapshot(ASnapshotToken);
  LSnapshot := LLifetime.GetSnapshot;
  LControl := LSnapshot.RequireControl(RequireHandle(AControlHandle, 'control_handle'));
  // This can run code in the target and hit a breakpoint. Never wait for it.
  SetLastError(ERROR_SUCCESS);
  LQueued := PostMessageW(LControl.Handle, BM_CLICK, 0, 0);
  LError := GetLastError;
  Result := TJSONObject.Create;
  Result.AddPair('window_handle', HandleText(LSnapshot.FRoot.Handle));
  Result.AddPair('control', LControl.ToJson);
  Result.AddPair('method', 'BM_CLICK');
  Result.AddPair('queued', TJSONBool.Create(LQueued));
  Result.AddPair('handled', TJSONNull.Create);
  if not LQueued and (LError <> ERROR_SUCCESS) then
    Result.AddPair('win32_error', TJSONNumber.Create(Int64(LError)));
end;

initialization
  GSnapshotLock := TObject.Create;
  GInputLock := TObject.Create;
  GSnapshots := TList<IWindowInteractionSnapshot>.Create;

finalization
  GSnapshots.Free;
  GInputLock.Free;
  GSnapshotLock.Free;

end.
