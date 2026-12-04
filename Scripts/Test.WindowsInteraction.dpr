program TestWindowsInteraction;

{$APPTYPE CONSOLE}

uses
  System.Classes,
  System.JSON,
  System.SysUtils,
  Vcl.Forms,
  Vcl.StdCtrls,
  Winapi.Messages,
  Winapi.Windows,
  h5u.DAI.Windows.Inspection,
  h5u.DAI.Windows.Interaction;

const
  CFixturePrefix = 'Local\DAI.InteractionTests.';
  CChangeCaption = WM_APP + 1;
  CDisableButton = WM_APP + 2;
  CDestroyButton = WM_APP + 3;
  CNativeButtonId = 101;

type
  TReloadSurface = class(TButton);

  TFixtureForm = class(TForm)
  public
    ReloadButton: TReloadSurface;
    Clicked: THandle;
    ReleaseClick: THandle;
    procedure Reload(Sender: TObject);
  protected
    procedure WndProc(var AMessage: TMessage); override;
  end;

  TInputBuffer = array[0..9] of TInput;
  PInputBuffer = ^TInputBuffer;

var
  CheckCount: Integer;
  InputCalls: Integer;
  InputCounts: array[0..2] of UINT;
  CapturedInput: array[0..2] of TInputBuffer;
  InputLimit: Integer = -1;
  CleanupLimit: Integer = -1;
  CleanupRetryLimit: Integer = -1;
  PressedKey: Integer = -1;
  FakeForeground: HWND;
  FakeFocus: HWND;
  ActivationAttempts: Integer;

procedure Check(const ACondition: Boolean; const ADescription: string);
begin
  Inc(CheckCount);
  if not ACondition then
    raise Exception.Create('FAIL: ' + ADescription);
end;

procedure CheckRejected(const ADescription: string; const AAction: TProc);
begin
  try
    AAction();
  except
    on E: EArgumentException do
    begin
      Check(True, ADescription);
      Exit;
    end;
    on E: EInvalidOperation do
    begin
      Check(True, ADescription);
      Exit;
    end;
  end;
  Check(False, ADescription);
end;

function AsHandle(const AHandle: HWND): string;
begin
  Result := '0x' + IntToHex(NativeUInt(AHandle), SizeOf(HWND) * 2);
end;

function JsonString(const AObject: TJSONObject; const AName: string): string;
begin
  Result := AObject.GetValue(AName).Value;
end;

function JsonInteger(const AObject: TJSONObject; const AName: string): Integer;
begin
  Result := StrToInt(JsonString(AObject, AName));
end;

function FindControl(const ASnapshot: TJSONObject; const AClassName: string): TJSONObject;
var
  LItem: TJSONValue;
begin
  for LItem in ASnapshot.GetValue('controls') as TJSONArray do
    if SameText(JsonString(TJSONObject(LItem), 'class_name'), AClassName) then
      Exit(TJSONObject(LItem));
  raise Exception.Create('Fixture control missing: ' + AClassName);
end;

function MockSendInput(const ACount: UINT; var AInputs: TInput; const ASize: Integer): UINT;
var
  LIndex: Integer;
  LLimit: Integer;
begin
  Check(InputCalls < Length(InputCounts), 'SendInput cleanup attempts stay bounded');
  Check(ASize = SizeOf(TInput), 'SendInput receives platform-sized structures');
  InputCounts[InputCalls] := ACount;
  for LIndex := 0 to Integer(ACount) - 1 do
    CapturedInput[InputCalls][LIndex] := PInputBuffer(@AInputs)^[LIndex];
  case InputCalls of
    0: LLimit := InputLimit;
    1: LLimit := CleanupLimit;
  else
    LLimit := CleanupRetryLimit;
  end;
  Inc(InputCalls);
  if LLimit < 0 then
    Exit(ACount);
  SetLastError(ERROR_ACCESS_DENIED);
  Result := UINT(LLimit);
end;

function MockKeyState(const AKey: Integer): SmallInt;
begin
  if PressedKey = AKey then
    Exit(Low(SmallInt));
  Result := 0;
end;

function MockForeground: HWND;
begin
  Result := FakeForeground;
end;

function MockFocus(var AInfo: TGUIThreadInfo): BOOL;
begin
  AInfo.hwndActive := FakeForeground;
  AInfo.hwndFocus := FakeFocus;
  Result := True;
end;

procedure MockActivate(const AWindow: HWND);
begin
  Check(AWindow <> 0, 'activation is bound to the named root');
  Inc(ActivationAttempts);
end;

procedure ResetInput;
begin
  InputCalls := 0;
  InputLimit := -1;
  CleanupLimit := -1;
  CleanupRetryLimit := -1;
  PressedKey := -1;
end;

procedure CheckKey(const ACall, AIndex, ACode: Integer; const AUp: Boolean);
begin
  Check(ACall < InputCalls, 'requested input batch was submitted');
  Check(UINT(AIndex) < InputCounts[ACall], 'requested event is in input batch');
  Check(CapturedInput[ACall][AIndex].Itype = INPUT_KEYBOARD, 'event is keyboard input');
  Check(CapturedInput[ACall][AIndex].ki.wVk = ACode, 'event carries the expected key');
  Check(((CapturedInput[ACall][AIndex].ki.dwFlags and KEYEVENTF_KEYUP) <> 0) = AUp, 'event carries the expected up/down state');
end;

procedure TestKeys;
var
  LResult: TJSONObject;
begin
  ResetInput;
  LResult := TDAIWindowsInteraction.SendKeys('system', '', ['ctrl', 'shift', 'alt', 'l']);
  try
    Check(JsonInteger(LResult, 'input_events_inserted') = 8, 'the entire chord was accepted');
    Check(LResult.GetValue('handled') is TJSONNull, 'system input acknowledgement does not assert app handling');
    CheckKey(0, 0, VK_LCONTROL, False);
    CheckKey(0, 1, VK_LSHIFT, False);
    CheckKey(0, 2, VK_LMENU, False);
    CheckKey(0, 3, Ord('L'), False);
    CheckKey(0, 4, Ord('L'), True);
    CheckKey(0, 5, VK_LMENU, True);
    CheckKey(0, 6, VK_LSHIFT, True);
    CheckKey(0, 7, VK_LCONTROL, True);
  finally
    LResult.Free;
  end;

  ResetInput;
  InputLimit := 4;
  CleanupLimit := 1;
  CleanupRetryLimit := 0;
  LResult := TDAIWindowsInteraction.SendKeys('system', '', ['CTRL', 'ALT', 'L']);
  try
    Check(JsonString(LResult, 'inserted') = 'false', 'a partial chord is distinguishable from success');
    Check(JsonInteger(LResult, 'input_events_inserted') = 4, 'partial input count is preserved');
    Check(JsonInteger(LResult, 'cleanup_events_requested') = 2, 'only keys left down are released');
    Check(JsonInteger(LResult, 'cleanup_events_inserted') = 1, 'incomplete cleanup is observable');
    Check(JsonInteger(LResult, 'cleanup_win32_error') = ERROR_ACCESS_DENIED, 'cleanup failure retains the native Windows error');
    CheckKey(1, 0, VK_LMENU, True);
    CheckKey(1, 1, VK_LCONTROL, True);
    CheckKey(2, 0, VK_LCONTROL, True);
    Check(InputCounts[2] = 1, 'cleanup retry only submits the missing key-up');
  finally
    LResult.Free;
  end;

  ResetInput;
  InputLimit := 0;
  LResult := TDAIWindowsInteraction.SendKeys('system', '', ['F5']);
  try
    Check(JsonInteger(LResult, 'input_events_inserted') = 0, 'blocked input is reported');
    Check((InputCalls = 1) and (JsonInteger(LResult, 'cleanup_events_requested') = 0), 'no cleanup for uninserted events');
  finally
    LResult.Free;
  end;

  ResetInput;
  PressedKey := VK_RSHIFT;
  CheckRejected('physically held modifier blocks the chord',
    procedure begin TDAIWindowsInteraction.SendKeys('system', '', ['F5']).Free end);
  PressedKey := VK_RETURN;
  CheckRejected('physically held final key blocks the chord',
    procedure begin TDAIWindowsInteraction.SendKeys('system', '', ['ENTER']).Free end);
  PressedKey := -1;
  CheckRejected('any system snapshot is forbidden',
    procedure begin TDAIWindowsInteraction.SendKeys('system', 'unused', ['F5']).Free end);
  CheckRejected('a window snapshot is required',
    procedure begin TDAIWindowsInteraction.SendKeys('window', '', ['F5']).Free end);
  CheckRejected('duplicate modifier is rejected',
    procedure begin TDAIWindowsInteraction.SendKeys('system', '', ['CTRL', 'CTRL', 'L']).Free end);
  CheckRejected('two ordinary keys are rejected',
    procedure begin TDAIWindowsInteraction.SendKeys('system', '', ['X', 'Y']).Free end);
  CheckRejected('a lone modifier is rejected',
    procedure begin TDAIWindowsInteraction.SendKeys('system', '', ['SHIFT']).Free end);
  CheckRejected('unsupported key is rejected',
    procedure begin TDAIWindowsInteraction.SendKeys('system', '', ['F25']).Free end);
  Check(InputCalls = 0, 'invalid requests never generate input');
end;

procedure TFixtureForm.Reload(Sender: TObject);
begin
  SetEvent(Clicked);
  WaitForSingleObject(ReleaseClick, 2500);
end;

procedure TFixtureForm.WndProc(var AMessage: TMessage);
begin
  case AMessage.Msg of
    CChangeCaption: ReloadButton.Caption := 'Changed caption';
    CDisableButton: ReloadButton.Enabled := False;
    CDestroyButton: FreeAndNil(ReloadButton);
    WM_COMMAND:
      if (LoWord(AMessage.WParam) = CNativeButtonId) and (HiWord(AMessage.WParam) = BN_CLICKED) then
        Reload(Self)
      else
        inherited;
  else
    inherited;
  end;
end;

function RequireEvent(const AName: string; const ACreate: Boolean): THandle;
begin
  if ACreate then
    Result := CreateEvent(nil, True, False, PChar(AName))
  else
    Result := OpenEvent(SYNCHRONIZE or EVENT_MODIFY_STATE, False, PChar(AName));
  if Result = 0 then
    RaiseLastOSError;
end;

procedure RunFixture(const AName: string);
var
  LReady, LStop: THandle;
  LForm: TFixtureForm;
  LText: TEdit;
  LBox: TCheckBox;
  LNativeButton: HWND;
  LMessage: TMsg;
  LStatus: DWORD;
begin
  if not AName.StartsWith(CFixturePrefix) then
    raise EArgumentException.Create('Only isolated test event names are permitted.');
  LReady := RequireEvent(AName + '.ready', False);
  LStop := RequireEvent(AName + '.stop', False);
  LForm := TFixtureForm.CreateNew(nil);
  try
    LForm.Caption := AName;
    LForm.Clicked := RequireEvent(AName + '.clicked', False);
    LForm.ReleaseClick := RequireEvent(AName + '.release', False);
    LForm.ReloadButton := TReloadSurface.Create(LForm);
    LForm.ReloadButton.Parent := LForm;
    LForm.ReloadButton.Caption := 'Reload fixture';
    LForm.ReloadButton.OnClick := LForm.Reload;
    LText := TEdit.Create(LForm);
    LText.Parent := LForm;
    LText.Top := 40;
    LText.Text := 'private fixture input';
    LBox := TCheckBox.Create(LForm);
    LBox.Parent := LForm;
    LBox.Top := 80;
    LBox.Caption := 'Check box';
    LForm.ReloadButton.HandleNeeded;
    LText.HandleNeeded;
    LBox.HandleNeeded;
    SetWindowLongPtr(LForm.Handle, GWL_EXSTYLE, GetWindowLongPtr(LForm.Handle, GWL_EXSTYLE) or WS_EX_NOACTIVATE or WS_EX_TOOLWINDOW);
    if not SetWindowPos(LForm.Handle, 0, -30000, -30000, 200, 150, SWP_NOACTIVATE or SWP_NOZORDER or SWP_SHOWWINDOW) then
      RaiseLastOSError;
    ShowWindow(LForm.ReloadButton.Handle, SW_SHOWNA);
    ShowWindow(LText.Handle, SW_SHOWNA);
    ShowWindow(LBox.Handle, SW_SHOWNA);
    LNativeButton := CreateWindowExW(0, 'Button', 'Native fixture button', WS_CHILD or WS_VISIBLE or BS_PUSHBUTTON,
      110, 0, 85, 25, LForm.Handle, HMENU(CNativeButtonId), HInstance, nil);
    if LNativeButton = 0 then
      RaiseLastOSError;
    SetEvent(LReady);
    repeat
      LStatus := MsgWaitForMultipleObjects(1, LStop, False, 10000, QS_ALLINPUT);
      while PeekMessage(LMessage, 0, 0, 0, PM_REMOVE) do
      begin
        TranslateMessage(LMessage);
        DispatchMessage(LMessage);
      end;
    until LStatus <> WAIT_OBJECT_0 + 1;
  finally
    CloseHandle(LForm.Clicked);
    CloseHandle(LForm.ReleaseClick);
    LForm.Free;
    CloseHandle(LReady);
    CloseHandle(LStop);
  end;
end;

procedure TestFixture(const AWindow: HWND; const AProcessId: DWORD; const AClicked, ARelease: THandle);
var
  LSnapshot, LControl, LResult: TJSONObject;
  LToken, LButtonText, LEditText, LCheckText, LNativeText: string;
  LButton: HWND;
begin
  LSnapshot := TDAIWindowsInteraction.InspectWindow(AsHandle(AWindow));
  try
    LToken := JsonString(LSnapshot, 'snapshot_token');
    Check(JsonString(LSnapshot, 'scope') = 'local', 'window snapshot declares local OS scope');
    Check(DWORD(JsonInteger(LSnapshot, 'process_id')) = AProcessId, 'snapshot confirms the fixture process ID');
    Check(ExtractFileExt(JsonString(LSnapshot, 'executable')) = '.exe', 'snapshot confirms an OS executable');
    Check(JsonString(LSnapshot, 'process_created_at_filetime') <> '', 'snapshot identifies the actual process incarnation');
    LControl := FindControl(LSnapshot, 'TReloadSurface');
    LButtonText := JsonString(LControl, 'handle');
    LButton := HWND(NativeUInt(StrToUInt64('$' + Copy(LButtonText, 3, MaxInt))));
    Check(JsonString(LControl, 'title') = 'Reload fixture', 'native button caption is read across processes');
    Check(JsonString(LControl, 'button') = 'true', 'arbitrary VCL subclass recognized as a native button');
    LControl := FindControl(LSnapshot, 'TEdit');
    LEditText := JsonString(LControl, 'handle');
    Check(JsonString(LControl, 'text_status') = 'omitted', 'text input contents are omitted');
    Check(not LSnapshot.ToJSON.Contains('private fixture input'), 'input text never appears in snapshot');
    LCheckText := JsonString(FindControl(LSnapshot, 'TCheckBox'), 'handle');
    LControl := FindControl(LSnapshot, 'Button');
    Check(JsonString(LControl, 'button') = 'true', 'native BUTTON class is recognized');
    LNativeText := JsonString(LControl, 'handle');
  finally
    LSnapshot.Free;
  end;

  LResult := TDAIWindowsInteraction.InspectWindow(LButtonText, 0);
  try
    Check(JsonString(LResult.GetValue('window') as TJSONObject, 'handle') = AsHandle(AWindow), 'child HWND resolves to the true local root');
    CheckRejected('control must have been enumerated',
      procedure begin TDAIWindowsInteraction.ClickControl(JsonString(LResult, 'snapshot_token'), LButtonText).Free end);
  finally
    LResult.Free;
  end;

  CheckRejected('editable control cannot be clicked',
    procedure begin TDAIWindowsInteraction.ClickControl(LToken, LEditText).Free end);
  CheckRejected('checkbox is not a push button',
    procedure begin TDAIWindowsInteraction.ClickControl(LToken, LCheckText).Free end);

  FakeForeground := AWindow;
  FakeFocus := LButton;
  ResetInput;
  LResult := TDAIWindowsInteraction.SendKeys('window', LToken, ['CTRL', 'L']);
  try
    Check(JsonInteger(LResult, 'input_events_inserted') = 4, 'verified foreground and focus allow the requested chord');
    Check(JsonString(LResult, 'window_handle') = AsHandle(AWindow), 'input result identifies the verified root');
  finally
    LResult.Free;
  end;
  ResetInput;
  FakeForeground := 0;
  CheckRejected('Windows foreground refusal prevents key insertion',
    procedure begin TDAIWindowsInteraction.SendKeys('window', LToken, ['CTRL', 'L']).Free end);
  Check(ActivationAttempts = 1, 'foreground activation is attempted once');
  FakeForeground := AWindow;
  FakeFocus := 0;
  CheckRejected('foreground without verified input focus prevents key insertion',
    procedure begin TDAIWindowsInteraction.SendKeys('window', LToken, ['F5']).Free end);
  Check(InputCalls = 0, 'invalid focus emitted no keyboard events');

  FakeFocus := LButton;
  TDAIWindowService.RegisterPermissionWindow(AWindow);
  try
    CheckRejected('registered protected window is omitted from inspection',
      procedure begin TDAIWindowsInteraction.InspectWindow(AsHandle(AWindow)).Free end);
    CheckRejected('a pre-existing snapshot cannot click a protected window',
      procedure begin TDAIWindowsInteraction.ClickControl(LToken, LButtonText).Free end);
    CheckRejected('the global keyboard target cannot drive the protected foreground',
      procedure begin TDAIWindowsInteraction.SendKeys('system', '', ['ENTER']).Free end);
    Check(InputCalls = 0, 'protected foreground emitted no keyboard events');
  finally
    TDAIWindowService.UnregisterPermissionWindow(AWindow);
    FakeForeground := 0;
    FakeFocus := 0;
  end;

  LResult := TDAIWindowsInteraction.ClickControl(LToken, LButtonText);
  try
    Check(JsonString(LResult, 'queued') = 'true', 'click was queued by PostMessage');
    Check(LResult.GetValue('handled') is TJSONNull, 'queued click does not claim handler completion');
    Check(WaitForSingleObject(AClicked, 2000) = WAIT_OBJECT_0, 'isolated VCL subclass executes its real OnClick');
    Check(WaitForSingleObject(ARelease, 0) = WAIT_TIMEOUT, 'caller returned before the fixture handler was unblocked');
  finally
    SetEvent(ARelease);
    LResult.Free;
  end;

  ResetEvent(AClicked);
  LResult := TDAIWindowsInteraction.ClickControl(LToken, LNativeText);
  try
    Check(JsonString(LResult, 'queued') = 'true', 'standard Windows button click is queued');
    Check(WaitForSingleObject(AClicked, 2000) = WAIT_OBJECT_0, 'standard BUTTON posts the actual BN_CLICKED notification');
  finally
    LResult.Free;
  end;

  SendMessage(AWindow, CChangeCaption, 0, 0);
  CheckRejected('changed caption invalidates the button snapshot',
    procedure begin TDAIWindowsInteraction.ClickControl(LToken, LButtonText).Free end);
  LSnapshot := TDAIWindowsInteraction.InspectWindow(AsHandle(AWindow));
  try
    LToken := JsonString(LSnapshot, 'snapshot_token');
  finally
    LSnapshot.Free;
  end;
  SendMessage(AWindow, CDisableButton, 0, 0);
  CheckRejected('a button disabled after inspection is rejected',
    procedure begin TDAIWindowsInteraction.ClickControl(LToken, LButtonText).Free end);
  SendMessage(AWindow, CDestroyButton, 0, 0);
  CheckRejected('a destroyed HWND from a snapshot is rejected',
    procedure begin TDAIWindowsInteraction.ClickControl(LToken, LButtonText).Free end);

  DAITestSnapshotLifetime := 15;
  LSnapshot := TDAIWindowsInteraction.InspectWindow(AsHandle(AWindow), 0);
  try
    Sleep(30);
    CheckRejected('short-lived snapshot cannot be reused after its deadline',
      procedure begin TDAIWindowsInteraction.SendKeys('window', JsonString(LSnapshot, 'snapshot_token'), ['ENTER']).Free end);
  finally
    LSnapshot.Free;
    DAITestSnapshotLifetime := 0;
  end;
end;

procedure TestForeignProcess(const AExecutable: string);
var
  LName, LCommand: string;
  LGuid: TGUID;
  LReady, LStop, LClicked, LRelease: THandle;
  LStartup: TStartupInfo;
  LProcess: TProcessInformation;
  LWindow: HWND;
begin
  CreateGUID(LGuid);
  LName := CFixturePrefix + GUIDToString(LGuid);
  LReady := RequireEvent(LName + '.ready', True);
  LStop := RequireEvent(LName + '.stop', True);
  LClicked := RequireEvent(LName + '.clicked', True);
  LRelease := RequireEvent(LName + '.release', True);
  try
    LStartup := Default(TStartupInfo);
    LStartup.cb := SizeOf(LStartup);
    LCommand := '"' + AExecutable + '" --fixture "' + LName + '"';
    UniqueString(LCommand);
    if not CreateProcess(nil, PChar(LCommand), nil, nil, False, CREATE_NO_WINDOW, nil, nil, LStartup, LProcess) then
      RaiseLastOSError;
    try
      Check(WaitForSingleObject(LReady, 5000) = WAIT_OBJECT_0, 'isolated fixture started');
      LWindow := FindWindow(nil, PChar(LName));
      Check(LWindow <> 0, 'isolated fixture exposes its own window handle');
      TestFixture(LWindow, LProcess.dwProcessId, LClicked, LRelease);
    finally
      SetEvent(LRelease);
      SetEvent(LStop);
      Check(WaitForSingleObject(LProcess.hProcess, 6000) = WAIT_OBJECT_0, 'isolated fixture stops cleanly');
      CloseHandle(LProcess.hThread);
      CloseHandle(LProcess.hProcess);
    end;
  finally
    CloseHandle(LRelease);
    CloseHandle(LClicked);
    CloseHandle(LStop);
    CloseHandle(LReady);
  end;
end;

begin
  try
    if (ParamCount = 2) and (ParamStr(1) = '--fixture') then
      RunFixture(ParamStr(2))
    else
    begin
      DAITestSendInput := MockSendInput;
      DAITestKeyState := MockKeyState;
      DAITestForeground := MockForeground;
      DAITestFocus := MockFocus;
      DAITestActivate := MockActivate;
      TestKeys;
      if (ParamCount = 2) and (ParamStr(1) = '--peer') then
        TestForeignProcess(ParamStr(2))
      else
        TestForeignProcess(ParamStr(0));
      Writeln('OK: ', CheckCount, ' isolated Windows interaction checks (', SizeOf(Pointer) * 8, '-bit)');
    end;
  except
    on E: Exception do
    begin
      Writeln(E.ClassName, ': ', E.Message);
      Halt(1);
    end;
  end;
end.
