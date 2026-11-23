program TestOptionsPackage;
{$APPTYPE CONSOLE}
uses System.Classes, System.SysUtils, Vcl.Forms, Winapi.Messages, Winapi.Windows;
type
  TCreateFrame = procedure(AParent: Pointer); stdcall;
  TAction = procedure; stdcall;
  THookHandle = function: NativeUInt; stdcall;
  TWheelReset = function: LongBool; stdcall;
var Checks: Integer;
procedure Check(const AValue: Boolean; const AText: string);
begin
  Inc(Checks);
  if not AValue then raise Exception.Create('FAIL: ' + AText);
end;
procedure RunCase(const AMode: Integer);
var
  LModule: HMODULE;
  LHost: TForm;
  LApplicationHandle: HWND;
  LCreate: TCreateFrame;
  LFree, LRecreate, LStop: TAction;
  LHook: THookHandle;
  LWheelReset: TWheelReset;
  LOldHook: HHOOK;
  LMessage: TMsg;
  I: Integer;
begin
  LHost := TForm.CreateNew(nil);
  LModule := 0;
  LFree := nil;
  LApplicationHandle := Application.Handle;
  try
    Application.Handle := LHost.Handle;
    LModule := LoadPackage(ExpandFileName(ParamStr(1)));
    Check(LModule <> 0, 'real options package loads');
    {$IFDEF WIN64}
    LCreate := TCreateFrame(GetProcAddress(LModule, '_ZN3Dai7Options12Packageprobe11CreateFrameEPv'));
    LFree := TAction(GetProcAddress(LModule, '_ZN3Dai7Options12Packageprobe9FreeFrameEv'));
    LRecreate := TAction(GetProcAddress(LModule, '_ZN3Dai7Options12Packageprobe13RecreateFrameEv'));
    LStop := TAction(GetProcAddress(LModule, '_ZN3Dai7Options12Packageprobe11StopRoutingEv'));
    LHook := THookHandle(GetProcAddress(LModule, '_ZN3Dai7Options12Packageprobe10HookHandleEv'));
    LWheelReset := TWheelReset(GetProcAddress(LModule, '_ZN3Dai7Options12Packageprobe10WheelResetEv'));
    {$ELSE}
    LCreate := TCreateFrame(GetProcAddress(LModule, '@Dai@Options@Packageprobe@CreateFrame$qqspv'));
    LFree := TAction(GetProcAddress(LModule, '@Dai@Options@Packageprobe@FreeFrame$qqsv'));
    LRecreate := TAction(GetProcAddress(LModule, '@Dai@Options@Packageprobe@RecreateFrame$qqsv'));
    LStop := TAction(GetProcAddress(LModule, '@Dai@Options@Packageprobe@StopRouting$qqsv'));
    LHook := THookHandle(GetProcAddress(LModule, '@Dai@Options@Packageprobe@HookHandle$qqsv'));
    LWheelReset := TWheelReset(GetProcAddress(LModule, '@Dai@Options@Packageprobe@WheelReset$qqsv'));
    {$ENDIF}
    Check(Assigned(LCreate) and Assigned(LFree) and Assigned(LRecreate) and Assigned(LStop) and Assigned(LHook) and Assigned(LWheelReset), 'fixture exports are available');
    LCreate(LHost);
    Check(LHook() <> 0, 'creating an actual frame HWND installs the native message hook');
    case AMode of
      1:
        begin
          Check(DestroyWindow(LHost.Handle), 'Windows destroys the parent HWND and its child HWNDs');
          Check(LHook() = 0, 'WM_NCDESTROY removes the hook while the frame object is still alive');
        end;
      2:
        for I := 1 to 3 do
        begin
          LRecreate;
          Check(LHook() <> 0, 'recreating a frame HWND reattaches exactly one live routing hook');
        end;
      3:
        begin
          LOldHook := LHook();
          LCreate(LHost);
          Check(LHook() = LOldHook, 'two frames share one native hook');
          LFree;
          Check(LHook() = LOldHook, 'freeing the first frame preserves the second frame routing');
        end;
      4:
        begin
          LOldHook := LHook();
          LStop;
          LStop;
          Check(LHook() = 0, 'shutdown is idempotent with a live cached HWND');
          Check(not UnhookWindowsHookEx(LOldHook), 'shutdown actually released the Windows hook');
          LRecreate;
          Check(LHook() = 0, 'a cached HWND cannot reinstall a hook during teardown');
          Check(LWheelReset(), 'handle recreation resets partial wheel deltas even without an installed routing hook');
        end;
    end;
    LOldHook := LHook();
    LFree;
    Check(LHook() = 0, 'normal frame destruction leaves no active hook');
    if LOldHook <> 0 then Check(not UnhookWindowsHookEx(LOldHook), 'the hook handle is also invalid in Windows after destruction');
    UnloadPackage(LModule);
    LModule := 0;
    Check(GetModuleHandle(PChar(ExtractFileName(ParamStr(1)))) = 0, 'the test BPL is actually unmapped, without a permanent pin');
    Check(PostThreadMessage(GetCurrentThreadId, WM_NULL, 0, 0), 'a real message is queued after module unload');
    Check(PeekMessage(LMessage, HWND(-1), WM_NULL, WM_NULL, PM_REMOVE), 'message retrieval after unload cannot call a stale BPL hook');
  finally
    if LModule <> 0 then
    begin
      if Assigned(LFree) then begin LFree; LFree; end;
      UnloadPackage(LModule);
    end;
    Application.Handle := LApplicationHandle;
    LHost.Free;
  end;
end;
var Mode: Integer;
begin
  SetErrorMode(SEM_FAILCRITICALERRORS or SEM_NOGPFAULTERRORBOX);
  try
    Check(ParamCount = 1, 'test-owned package path supplied');
    Application.Initialize;
    Application.ShowMainForm := False;
    for Mode := 0 to 4 do RunCase(Mode);
    Writeln('PASS: ', Checks, ' real options-BPL unload checks');
  except on E: Exception do begin Writeln(E.ClassName, ': ', E.Message); Halt(1); end; end;
end.
