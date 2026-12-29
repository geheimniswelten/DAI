program Test.ToolDispatch;

{$APPTYPE CONSOLE}
{$R 'dai-test-as-invoker.res'}

uses
  System.Classes,
  System.JSON,
  System.SysUtils,
  DAI.ToolDispatch.ProductionBranch,
  h5u.DAI.IDE.Control,
  h5u.DAI.Permissions.Manager,
  h5u.DAI.Types;

var
  GChecks: Integer;
  GContext: TDAIRequestContext;

procedure Check(const ACondition: Boolean; const ADescription: string);
begin
  Inc(GChecks);
  if not ACondition then
    raise Exception.Create('Pruefung fehlgeschlagen: ' + ADescription);
end;

procedure CheckRequest(const AIndex: Integer; const ACategory: TDAIPermissionCategory; const AOperation: string);
var
  LRequest: TPermissionRequest;
begin
  Check(AIndex < Length(TDAIPermissionManager.Instance.Requests), 'Berechtigungsanfrage vorhanden');
  LRequest := TDAIPermissionManager.Instance.Requests[AIndex];
  Check(LRequest.Category = ACategory, 'Berechtigungsreihenfolge');
  Check(LRequest.Operation = AOperation, 'kanonischer Operationsname');
  Check(LRequest.Resource = '', 'Fensteraktion ohne fremde Ressource');
  Check(LRequest.Context.ThreadId = GContext.ThreadId, 'Thread-Kontext bleibt erhalten');
  Check(LRequest.Context.TransportSessionId = GContext.TransportSessionId, 'Transport-Kontext bleibt erhalten');
  Check(LRequest.Context.ProjectKey = GContext.ProjectKey, 'Projekt-Kontext bleibt erhalten');
  Check(LRequest.Context.ClientName = GContext.ClientName, 'Client-Kontext bleibt erhalten');
end;

procedure TestAction(const AInput: string; const ACanonical: string; const AEditAllowed: Boolean; const AExecuteAllowed: Boolean);
var
  LArguments: TJSONObject;
  LDenied: Boolean;
  LExpectedAllowed: Boolean;
  LResult: TJSONObject;
begin
  TDAIPermissionManager.Instance.Reset(AEditAllowed, AExecuteAllowed);
  TDAIIDEControl.Reset;
  LArguments := TJSONObject.Create;
  LResult := nil;
  LDenied := False;
  LExpectedAllowed := AEditAllowed and ((ACanonical <> 'close') or AExecuteAllowed);
  try
    LArguments.AddPair('action', AInput);
    try
      LResult := DispatchWindowControl('IDE_WINDOW_CONTROL', LArguments, GContext);
    except
      on E: EAbort do
        LDenied := True;
    end;
    Check(LDenied = not LExpectedAllowed, 'Freigabe entspricht den beiden Kategorien: ' + AInput);
    Check(Assigned(LResult) = LExpectedAllowed, 'kein Erfolgsobjekt bei Verweigerung');
    CheckRequest(0, pcIDEOptions, 'Delphi-IDE-Fenster steuern: ' + ACanonical);
    if AEditAllowed and (ACanonical = 'close') then
    begin
      Check(Length(TDAIPermissionManager.Instance.Requests) = 2, 'close fordert zusaetzlich execute an');
      CheckRequest(1, pcExecute, 'Delphi-IDE normal schließen');
    end
    else
      Check(Length(TDAIPermissionManager.Instance.Requests) = 1, 'kein unnoetiger Execute-Zugriff');
    if LExpectedAllowed then
    begin
      Check(TDAIIDEControl.ControlCalls = 1, 'genau ein Control-Aufruf nach Freigabe');
      Check(TDAIIDEControl.LastAction = ACanonical, 'Control erhaelt exakt die kanonische Aktion');
      Check(LResult.GetValue<string>('action') = ACanonical, 'Antwort der ausgefuehrten Aktion');
      Check(TDAIIDEControl.DeferredCloseCalls = Ord(ACanonical = 'close'), 'Close nur nach beiden Freigaben');
    end
    else
    begin
      Check(TDAIIDEControl.ControlCalls = 0, 'kein Control-Aufruf nach Verweigerung');
      Check(TDAIIDEControl.DeferredCloseCalls = 0, 'keine ausstehende Schliessaktion nach Verweigerung');
      Check(TDAIIDEControl.LastAction = '', 'keine uebergebene Aktion nach Verweigerung');
    end;
  finally
    LResult.Free;
    LArguments.Free;
  end;
end;

procedure TestInvalidArgument(const AArguments: TJSONObject);
var
  LTool: string;
  LRejected: Boolean;
  LResult: TJSONObject;
begin
  for LTool in ['ide_window_control', 'debugger_control'] do
  begin
    TDAIPermissionManager.Instance.Reset(True, True);
    TDAIIDEControl.Reset;
    TDAIDebuggerService.ControlCalls := 0;
    LRejected := False;
    LResult := nil;
    try
      try
        LResult := DispatchWindowControl(LTool, AArguments, GContext);
      except
        on E: EArgumentException do
          LRejected := True;
      end;
      Check(LRejected and not Assigned(LResult), 'Ungueltige Aktion wird vor der Freigabe abgewiesen');
      Check(Length(TDAIPermissionManager.Instance.Requests) = 0, 'Kein Dialog fuer ungueltige Aktionen');
      Check((TDAIIDEControl.ControlCalls = 0) and (TDAIDebuggerService.ControlCalls = 0), 'Keine Steuerung bei ungueltiger Aktion');
      Check(TDAIIDEControl.DeferredCloseCalls = 0, 'Ungueltige Aktion stellt kein Close bereit');
    finally
      LResult.Free;
    end;
  end;
end;

procedure TestDebuggerAction(const AAction: string; const AAllowed: Boolean);
var
  LArguments, LResult: TJSONObject;
  LDenied: Boolean;
begin
  TDAIPermissionManager.Instance.Reset(True, AAllowed);
  TDAIDebuggerService.ControlCalls := 0;
  LArguments := TJSONObject.Create;
  LResult := nil;
  LDenied := False;
  try
    LArguments.AddPair('action', ' ' + UpperCase(AAction) + #9);
    try
      LResult := DispatchWindowControl('debugger_control', LArguments, GContext);
    except
      on E: EAbort do
        LDenied := True;
    end;
    Check(LDenied = not AAllowed, 'Debuggersteuerung erfordert Ausfuehrungsrecht');
    Check(Length(TDAIPermissionManager.Instance.Requests) = 1, 'Genau eine Ausfuehrungsanfrage');
    Check(TDAIPermissionManager.Instance.Requests[0].Category = pcExecute, 'Debuggeraktion erfordert pcExecute');
    Check(TDAIPermissionManager.Instance.Requests[0].Operation = 'Debugger steuern: ' + AAction, 'Kanonischer Aktionsname im Dialog');
    Check(TDAIPermissionManager.Instance.Requests[0].Context.ProjectKey = '', 'Globale Ausfuehrungsfreigabe');
    Check(TDAIDebuggerService.ControlCalls = Ord(AAllowed), 'Debuggeraufruf erst nach Freigabe');
    if AAllowed then
      Check(LResult.GetValue<string>('action') = AAction, 'Angezeigte Aktion wird ausgefuehrt');
  finally
    LResult.Free;
    LArguments.Free;
  end;
end;

procedure RunTests;
const
  CCloseInputs: array[0..5] of string = ('close', 'CLOSE', 'Close', ' close ', #9' ClOsE '#9, #13#10'cLoSe'#13#10);
  CActions: array[0..3] of string = ('minimize', 'restore', 'foreground', 'background');
var
  LAction: string;
  LArguments: TJSONObject;
  LClose: string;
  LResult: TJSONObject;
  LUnknownRejected: Boolean;
begin
  GContext.ThreadId := 'dispatch-test-thread';
  GContext.TransportSessionId := 'dispatch-test-session';
  GContext.ProjectKey := 'C:\IsolatedDispatchTest\Project.dproj';
  GContext.ClientName := 'dispatch-test-client';
  for LClose in CCloseInputs do
  begin
    TestAction(LClose, 'close', True, False);
    TestAction(LClose, 'close', True, True);
    TestAction(LClose, 'close', False, True);
    TestAction(LClose, 'close', False, False);
  end;
  for LAction in CActions do
  begin
    TestAction(LAction, LAction, True, False);
    TestAction(' ' + UpperCase(LAction) + #9, LAction, True, False);
    TestAction(LAction, LAction, False, False);
  end;
  for LAction in ['pause', 'continue', 'step_into', 'step_over', 'step_out', 'detach'] do
  begin
    TestDebuggerAction(LAction, True);
    TestDebuggerAction(LAction, False);
  end;
  for LAction in ['', 'unknown', 'pause'#13#10'close', 'close'#0, #0'continue', 'pause'#0'other', StringOfChar('x', 1000)] do
  begin
    LArguments := TJSONObject.Create;
    try
      LArguments.AddPair('action', LAction);
      TestInvalidArgument(LArguments);
    finally
      LArguments.Free;
    end;
  end;
  TestInvalidArgument(nil);
  LArguments := TJSONObject.Create;
  try
    TestInvalidArgument(LArguments);
    LArguments.AddPair('action', TJSONNull.Create);
    TestInvalidArgument(LArguments);
  finally
    LArguments.Free;
  end;
  LArguments := TJSONObject.Create;
  try
    LArguments.AddPair('action', TJSONNumber.Create(1));
    TestInvalidArgument(LArguments);
  finally
    LArguments.Free;
  end;
  LArguments := TJSONObject.Create;
  try
    LArguments.AddPair('action', TJSONBool.Create(True));
    TestInvalidArgument(LArguments);
  finally
    LArguments.Free;
  end;
  TDAIPermissionManager.Instance.Reset(True, True);
  TDAIIDEControl.Reset;
  LUnknownRejected := False;
  LResult := nil;
  try
    try
      LResult := DispatchWindowControl('other_tool', nil, GContext);
    except
      on E: EArgumentException do
        LUnknownRejected := True;
    end;
    Check(LUnknownRejected, 'Fixture ist auf den tatsaechlichen Fensterzweig begrenzt');
    Check(Length(TDAIPermissionManager.Instance.Requests) = 0, 'kein Dispatch fuer fremde Tools');
    Check(TDAIIDEControl.ControlCalls = 0, 'kein Control fuer fremde Tools');
    Check(TDAIIDEControl.DeferredCloseCalls = 0, 'kein Close fuer fremde Tools');
  finally
    LResult.Free;
  end;
end;

procedure TestLifecycleDenial;
var
  LArguments, LResult: TJSONObject;
  LDenied: Boolean;
begin
  TDAIPermissionManager.Instance.Reset(True, True);
  TDAIIDEControl.Reset;
  TDAIIDEControl.LifecycleAllowed := False;
  LArguments := TJSONObject.Create;
  LResult := nil;
  LDenied := False;
  try
    LArguments.AddPair('action', ' CLOSE ');
    try
      LResult := DispatchWindowControl('ide_window_control', LArguments, GContext);
    except
      on E: EInvalidOperation do
        LDenied := True;
    end;
    Check(LDenied and not Assigned(LResult), 'Global lifecycle denial takes precedence over permission grants');
    Check(Length(TDAIPermissionManager.Instance.Requests) = 0, 'Disabled lifecycle does not display permission prompts');
    Check((TDAIIDEControl.ControlCalls = 0) and (TDAIIDEControl.DeferredCloseCalls = 0), 'Disabled lifecycle never dispatches close');
  finally
    LResult.Free;
    LArguments.Free;
    TDAIIDEControl.Reset;
  end;
end;

begin
  try
    RunTests;
    TestLifecycleDenial;
    Writeln('PASS ToolDispatch: ', GChecks, ' assertions');
  except
    on E: Exception do
    begin
      Writeln(E.ClassName, ': ', E.Message);
      Halt(1);
    end;
  end;
end.
