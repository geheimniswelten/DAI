unit h5u.DAI.Broker.IDE;

interface

uses
  System.Classes;

type
  TDAIBrokerIDE = class sealed
  strict private
    FWorker: TThread;
    FDeactivating: Boolean;
    FLastError: string;
    function GetPort: Integer;
  public
    class function ValidateConfiguration(const APort: Integer; const AToken: string; out AError: string): Boolean; static;
    function Active: Boolean;
    function Connected: Boolean;
    function HTTPRequested: Boolean;
    function ApplySettings: Boolean;
    function Start: Boolean; overload;
    function Start(const APort: Integer; const AToken: string; const AHTTPEnabled: Boolean): Boolean; overload;
    function Stop: Boolean;
    function LastMCPAccessTick: UInt64;
    property LastError: string read FLastError;
    property Port: Integer read GetPort;
  end;

implementation

uses
  System.IOUtils,
  System.JSON,
  System.SyncObjs,
  System.SysUtils,
  Winapi.Windows,
  h5u.DAI.Broker.Pipe,
  h5u.DAI.Codex.Registration,
  h5u.DAI.Consts,
  h5u.DAI.IDE.Control,
  h5u.DAI.Log,
  h5u.DAI.MCP.Protocol,
  h5u.DAI.MCP.Tools,
  h5u.DAI.Settings,
  h5u.DAI.Usage;

const
  CPollIntervalMs = 250;
  CReconnectIntervalMs = 1000;
  CRequestTimeoutMs = 1500;
  CStopTimeoutMs = 6000;

type
  TDAIBrokerWorker = class(TThread)
  strict private
    FBridge: string;
    FBDSPath: string;
    FRegistryKey: string;
    FIDEProfile: string;
    FInstanceId: string;
    FConfigurationLock: TObject;
    FHTTPConfigured: Integer;
    FConnected: Integer;
    FHTTPRequested: Integer;
    FHTTPShared: Boolean;
    FHTTPStopPending: array[Boolean] of Boolean;
    FPort: Integer;
    FToken: string;
    FStopEvent: TEvent;
    function NewHTTPRequest(const AOperation: string; const AShared: Boolean): TJSONObject;
    function RequestHTTP(const ARequest: TJSONObject; const ADefaultError: string; out AError: string): Boolean;
    function SetHTTP(const APort: Integer; const AToken: string; const AShared: Boolean; out AError: string; const AOnlyIfMissing: Boolean = False): Boolean;
    function StopHTTP(const AShared: Boolean; out AError: string): Boolean;
    procedure RestoreHTTP;
    procedure Detach;
    function Poll: Boolean;
    function CompleteJob(const AJobId: string; var AReply: TJSONObject; const AHTTPStatus: Integer; const ACloseAfterReply: Boolean): Boolean;
    function ProcessJob(const AJob: TJSONObject; const AJobId: string): Boolean;
  protected
    procedure Execute; override;
  public
    constructor Create(const APort: Integer; const AToken: string; const AShared: Boolean);
    destructor Destroy; override;
    function Attach(out AError: string): Boolean;
    function ConfigureHTTP(const APort: Integer; const AToken: string; const AShared, AEnabled: Boolean; out AError: string): Boolean;
    function MatchesHTTP(const APort: Integer; const AToken: string; const AEnabled: Boolean): Boolean;
    function Connected: Boolean;
    function HTTPRequested: Boolean;
    function Port: Integer;
    procedure RequestStop;
  end;

function ReplyOK(const AReply: TJSONObject): Boolean;
begin
  if not Assigned(AReply) then
    Exit(False);
  Result := AReply.GetValue<Boolean>('ok', False);
end;

function ReplyError(const AReply: TJSONObject; const ADefault: string): string;
begin
  Result := ADefault;
  if Assigned(AReply) then
  begin
    Result := AReply.GetValue<string>('message', ADefault);
    if AReply.GetValue('error') is TJSONString then
      Result := AReply.GetValue<string>('error', Result);
  end;
end;

function SuccessfulToolResponse(const AReply: TJSONObject; const AHTTPStatus: Integer): Boolean;
var
  LResult: TJSONObject;
begin
  Result := False;
  if (AHTTPStatus <> 200) or not Assigned(AReply) then
    Exit;
  if Assigned(AReply.GetValue('error')) then
    Exit;
  LResult := AReply.GetValue<TJSONObject>('result', nil);
  if Assigned(LResult) then
    Result := not LResult.GetValue<Boolean>('isError', False);
end;

constructor TDAIBrokerWorker.Create(const APort: Integer; const AToken: string; const AShared: Boolean);
begin
  inherited Create(True);
  FConfigurationLock := TObject.Create;
  FStopEvent := TEvent.Create(nil, True, False, '');
  FPort := APort;
  FToken := AToken;
  FHTTPShared := AShared;
  FBridge := TDAICodexRegistration.BridgeFileName;
  FBDSPath := TDAICodexRegistration.HostIDEExecutable;
  FRegistryKey := TPath.GetDirectoryName(TDAISettings.Instance.RegistryRoot);
  FIDEProfile := TDAICodexRegistration.IDEProfileFromCommandLine(GetCommandLine);
end;

destructor TDAIBrokerWorker.Destroy;
begin
  inherited Destroy;
  // If startup failed after register but before the thread ran, retire that registration here.
  if Assigned(FConfigurationLock) then
    Detach;
  FStopEvent.Free;
  FConfigurationLock.Free;
end;

function TDAIBrokerWorker.Attach(out AError: string): Boolean;
var
  LRequest: TJSONObject;
  LReply: TJSONObject;
begin
  AError := '';
  if not EnsureDAIBroker(FBridge, CRequestTimeoutMs) then
  begin
    AError := 'Der lokale DAI-Broker ist nicht erreichbar. DAI.McpBridge.exe neben dem DAI-Package prüfen.';
    Exit(False);
  end;
  if Terminated then
    Exit(False);

  LRequest := TJSONObject.Create;
  try
    LRequest.AddPair('op', 'register');
    LRequest.AddPair('bds_path', FBDSPath);
    LRequest.AddPair('registry_key', FRegistryKey);
    LRequest.AddPair('ide_profile', FIDEProfile);
    LRequest.AddPair('architecture', CDAIIDEArchitecture);
    LRequest.AddPair('version', CDAIVersion);
    LRequest.AddPair('tools', TDAIMCPTools.ListTools);
    LReply := DAIBrokerPipeRequest(LRequest, CRequestTimeoutMs);
    try
      System.TMonitor.Enter(FConfigurationLock);
      try
        if ReplyOK(LReply) then
          FInstanceId := LReply.GetValue<string>('instance_id', '');
        Result := FInstanceId <> '';
        TInterlocked.Exchange(FConnected, Ord(Result));
      finally
        System.TMonitor.Exit(FConfigurationLock);
      end;
      if not Result then
        AError := ReplyError(LReply, 'Die IDE konnte sich nicht beim lokalen DAI-Broker anmelden.');
    finally
      LReply.Free;
    end;
  finally
    LRequest.Free;
  end;
end;

procedure TDAIBrokerWorker.Detach;
var
  LRequest: TJSONObject;
  LReply: TJSONObject;
  LInstanceId: string;
begin
  System.TMonitor.Enter(FConfigurationLock);
  try
    TInterlocked.Exchange(FConnected, 0);
    TInterlocked.Exchange(FHTTPConfigured, 0);
    LInstanceId := FInstanceId;
    FInstanceId := '';
  finally
    System.TMonitor.Exit(FConfigurationLock);
  end;
  if LInstanceId = '' then
    Exit;
  LRequest := TJSONObject.Create;
  try
    LRequest.AddPair('op', 'detach');
    LRequest.AddPair('instance_id', LInstanceId);
    try
      LReply := DAIBrokerPipeRequest(LRequest, CPollIntervalMs);
      LReply.Free;
    except
      // The broker expires an attachment if the connection is unavailable.
    end;
  finally
    LRequest.Free;
  end;
end;

function TDAIBrokerWorker.NewHTTPRequest(const AOperation: string; const AShared: Boolean): TJSONObject;
var
  LSelector: TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('op', AOperation);
  Result.AddPair('instance_id', FInstanceId);
  if not AShared then
  begin
    LSelector := TJSONObject.Create;
    Result.AddPair('ide', LSelector);
    LSelector.AddPair('bds_path', FBDSPath);
    LSelector.AddPair('registry_key', FRegistryKey);
  end;
end;

function TDAIBrokerWorker.RequestHTTP(const ARequest: TJSONObject; const ADefaultError: string; out AError: string): Boolean;
var
  LReply: TJSONObject;
begin
  // The caller holds FConfigurationLock across the request and its state update.
  AError := '';
  if FInstanceId = '' then
  begin
    AError := 'Die IDE ist beim lokalen DAI-Broker nicht angemeldet.';
    Exit(False);
  end;
  try
    LReply := DAIBrokerPipeRequest(ARequest, CRequestTimeoutMs);
    try
      Result := ReplyOK(LReply);
      if not Result then
        AError := ReplyError(LReply, ADefaultError);
    finally
      LReply.Free;
    end;
  except
    on E: Exception do
    begin
      AError := ADefaultError;
      Result := False;
    end;
  end;
  if not Result then
  begin
    AError := AError + ' DAI bleibt über lokale STDIO-Verbindungen erreichbar.';
    TDAILog.Error(AError);
  end;
end;

function TDAIBrokerWorker.SetHTTP(const APort: Integer; const AToken: string; const AShared: Boolean; out AError: string; const AOnlyIfMissing: Boolean): Boolean;
var
  LRequest: TJSONObject;
begin
  LRequest := NewHTTPRequest('http_start', AShared);
  try
    LRequest.AddPair('bind', CDAIDefaultBindAddress);
    LRequest.AddPair('port', TJSONNumber.Create(APort));
    LRequest.AddPair('token', AToken);
    if AOnlyIfMissing then
      LRequest.AddPair('if_missing', TJSONBool.Create(True));
    Result := RequestHTTP(LRequest, Format('Der HTTP-Endpunkt auf Port %d konnte nicht gestartet werden.', [APort]), AError);
  finally
    LRequest.Free;
  end;
end;

function TDAIBrokerWorker.StopHTTP(const AShared: Boolean; out AError: string): Boolean;
var
  LRequest: TJSONObject;
begin
  LRequest := NewHTTPRequest('http_stop', AShared);
  try
    Result := RequestHTTP(LRequest, 'Der HTTP-Endpunkt konnte nicht gestoppt werden.', AError);
    FHTTPStopPending[AShared] := not Result;
  finally
    LRequest.Free;
  end;
end;

function TDAIBrokerWorker.ConfigureHTTP(const APort: Integer; const AToken: string; const AShared, AEnabled: Boolean; out AError: string): Boolean;
begin
  System.TMonitor.Enter(FConfigurationLock);
  try
    AError := '';
    if not AEnabled then
    begin
      // Publish the opt-out before making the request. Reconnect cannot restart this endpoint.
      TInterlocked.Exchange(FHTTPRequested, 0);
      if FHTTPShared <> AShared then
        TInterlocked.Exchange(FHTTPConfigured, 0);
      FHTTPShared := AShared;
      Result := StopHTTP(AShared, AError);
      if Result then
        TInterlocked.Exchange(FHTTPConfigured, 0);
      Exit;
    end;

    FHTTPStopPending[AShared] := False;
    if not HTTPRequested or (FHTTPShared <> AShared) then
    begin
      TInterlocked.Exchange(FHTTPConfigured, 0);
      TInterlocked.Exchange(FPort, APort);
      FToken := AToken;
    end;
    TInterlocked.Exchange(FHTTPRequested, 1);
    FHTTPShared := AShared;
    if (FHTTPConfigured <> 0) and (FPort = APort) and SameStr(FToken, AToken) then
      Exit(True);
    Result := SetHTTP(APort, AToken, AShared, AError);
    if Result then
    begin
      TInterlocked.Exchange(FPort, APort);
      FToken := AToken;
      TInterlocked.Exchange(FHTTPConfigured, 1);
    end;
  finally
    System.TMonitor.Exit(FConfigurationLock);
  end;
end;

function TDAIBrokerWorker.MatchesHTTP(const APort: Integer; const AToken: string; const AEnabled: Boolean): Boolean;
begin
  System.TMonitor.Enter(FConfigurationLock);
  try
    Result := HTTPRequested = AEnabled;
    if Result and AEnabled then
      Result := (FPort = APort) and SameStr(FToken, AToken);
  finally
    System.TMonitor.Exit(FConfigurationLock);
  end;
end;

function TDAIBrokerWorker.Connected: Boolean;
begin
  Result := not Terminated and (TInterlocked.CompareExchange(FConnected, 0, 0) <> 0);
end;

function TDAIBrokerWorker.HTTPRequested: Boolean;
begin
  Result := TInterlocked.CompareExchange(FHTTPRequested, 0, 0) <> 0;
end;

function TDAIBrokerWorker.Port: Integer;
begin
  // Nobody waiting on a pipe round-trip should delay the toolbar or a status response.
  if TInterlocked.CompareExchange(FHTTPConfigured, 0, 0) = 0 then
    Exit(0);
  Result := TInterlocked.CompareExchange(FPort, 0, 0);
end;

procedure TDAIBrokerWorker.RestoreHTTP;
var
  LError: string;
  LShared: Boolean;
begin
  System.TMonitor.Enter(FConfigurationLock);
  try
    if Terminated then
      Exit;
    if HTTPRequested then
      if not TDAISettings.Instance.ReadHTTPEnabled(FHTTPShared) then
      begin
        TInterlocked.Exchange(FHTTPRequested, 0);
        FHTTPStopPending[FHTTPShared] := True;
      end;
    for LShared := Low(Boolean) to High(Boolean) do
      if FHTTPStopPending[LShared] then
      begin
        if TDAISettings.Instance.ReadHTTPEnabled(LShared) then
          // Another IDE has opted this scope back in.
          FHTTPStopPending[LShared] := False
        else
          StopHTTP(LShared, LError);
      end;
    if HTTPRequested then
      TInterlocked.Exchange(FHTTPConfigured, Ord(SetHTTP(FPort, FToken, FHTTPShared, LError, True)));
  finally
    System.TMonitor.Exit(FConfigurationLock);
  end;
end;

procedure TDAIBrokerWorker.RequestStop;
begin
  Terminate;
  FStopEvent.SetEvent;
end;

function TDAIBrokerWorker.CompleteJob(const AJobId: string; var AReply: TJSONObject; const AHTTPStatus: Integer; const ACloseAfterReply: Boolean): Boolean;
var
  LAttempt: Integer;
  LRequest: TJSONObject;
  LReply: TJSONObject;
begin
  LRequest := TJSONObject.Create;
  try
    LRequest.AddPair('op', 'complete');
    LRequest.AddPair('instance_id', FInstanceId);
    LRequest.AddPair('job_id', AJobId);
    LRequest.AddPair('http_status', TJSONNumber.Create(AHTTPStatus));
    if Assigned(AReply) then
    begin
      LRequest.AddPair('reply', AReply);
      AReply := nil;
    end;
    if ACloseAfterReply then
      LRequest.AddPair('close_after_reply', TJSONBool.Create(True));

    // A lost completion acknowledgement must never replay the tool call.
    for LAttempt := 1 to 2 do
    begin
      try
        LReply := DAIBrokerPipeRequest(LRequest, CRequestTimeoutMs);
        try
          if Assigned(LReply) then
            Exit(ReplyOK(LReply));
        finally
          LReply.Free;
        end;
      except
        // The broker accepts a retry of the same completion ID.
      end;
      if FStopEvent.WaitFor(CPollIntervalMs) = wrSignaled then
        Break;
    end;
    Result := False;
  finally
    LRequest.Free;
  end;
end;

function TDAIBrokerWorker.ProcessJob(const AJob: TJSONObject; const AJobId: string): Boolean;
var
  LMessage: TJSONObject;
  LResponse: TJSONObject;
  LID: TJSONValue;
  LError: TJSONObject;
  LStatus: Integer;
  LClose: Boolean;
begin
  LMessage := AJob.GetValue<TJSONObject>('message', nil);
  if not Assigned(LMessage) then
    Exit(False);
  TDAIIDEControl.ResetDeferredClose;
  LResponse := nil;
  try
    try
      LResponse := TDAIMCPProtocol.HandleMessage(LMessage, AJob.GetValue<string>('session_id', ''),
        LStatus, AJob.GetValue<string>('client_name', ''));
    except
      on E: Exception do
      begin
        TDAILog.Error('Broker-MCP: ' + E.ClassName + ': ' + E.Message);
        LStatus := 500;
        LResponse := TJSONObject.Create;
        LResponse.AddPair('jsonrpc', '2.0');
        LID := LMessage.GetValue('id');
        if Assigned(LID) then
          LResponse.AddPair('id', LID.Clone as TJSONValue)
        else
          LResponse.AddPair('id', TJSONNull.Create);
        LError := TJSONObject.Create;
        LResponse.AddPair('error', LError);
        LError.AddPair('code', TJSONNumber.Create(-32603));
        LError.AddPair('message', 'Die IDE konnte die MCP-Anfrage nicht abschließen.');
      end;
    end;

    LClose := TDAIIDEControl.HasDeferredClose and SuccessfulToolResponse(LResponse, LStatus);
    Result := CompleteJob(AJobId, LResponse, LStatus, LClose);
    // The local broker has accepted the response before the IDE can begin shutdown.
    if Result and LClose and not Terminated then
      TDAIIDEControl.CompleteDeferredClose;
  finally
    TDAIIDEControl.ResetDeferredClose;
    LResponse.Free;
  end;
end;

function TDAIBrokerWorker.Poll: Boolean;
var
  LRequest: TJSONObject;
  LReply: TJSONObject;
  LJobId: string;
begin
  LRequest := TJSONObject.Create;
  try
    LRequest.AddPair('op', 'poll');
    LRequest.AddPair('instance_id', FInstanceId);
    LReply := DAIBrokerPipeRequest(LRequest, CRequestTimeoutMs);
    try
      Result := ReplyOK(LReply);
      if not Result or Terminated then
        Exit;
      LJobId := LReply.GetValue<string>('job_id', '');
      if LJobId <> '' then
        Result := ProcessJob(LReply, LJobId);
    finally
      LReply.Free;
    end;
  finally
    LRequest.Free;
  end;
end;

procedure TDAIBrokerWorker.Execute;
var
  LError: string;
  LLoggedError: string;
begin
  try
    while not Terminated do
    begin
      LError := '';
      try
        if FInstanceId = '' then
          if Attach(LError) then
            RestoreHTTP;
        if not Terminated and (FInstanceId <> '') then
        begin
          if Poll then
          begin
            LLoggedError := '';
            if FStopEvent.WaitFor(CPollIntervalMs) = wrSignaled then
              Break;
            Continue;
          end;
          LError := 'Die Verbindung zum lokalen DAI-Broker wurde unterbrochen.';
        end;
      except
        on E: Exception do
          LError := 'Die Verbindung zum lokalen DAI-Broker wurde unterbrochen: ' + E.Message;
      end;
      Detach;
      if (LError <> '') and (LError <> LLoggedError) and not Terminated then
      begin
        TDAILog.Error(LError);
        LLoggedError := LError;
      end;
      if FStopEvent.WaitFor(CReconnectIntervalMs) = wrSignaled then
        Break;
    end;
  finally
    Detach;
  end;
end;

class function TDAIBrokerIDE.ValidateConfiguration(const APort: Integer; const AToken: string; out AError: string): Boolean;
var
  LCharacter: Char;
begin
  AError := '';
  if (APort < 1024) or (APort > 65535) then
    AError := 'Der Port muss zwischen 1024 und 65535 liegen.'
  else if Trim(AToken) = '' then
    AError := 'Der Bearer-Token darf nicht leer sein.'
  else
    for LCharacter in AToken do
      if (Ord(LCharacter) < 32) or (Ord(LCharacter) = 127) then
      begin
        AError := 'Der Bearer-Token darf keine Steuerzeichen enthalten.';
        Break;
      end;
  Result := AError = '';
end;

function TDAIBrokerIDE.Active: Boolean;
begin
  Result := Assigned(FWorker);
end;

function TDAIBrokerIDE.Connected: Boolean;
begin
  if Assigned(FWorker) then
    Exit(TDAIBrokerWorker(FWorker).Connected);
  Result := False;
end;

function TDAIBrokerIDE.HTTPRequested: Boolean;
begin
  if Assigned(FWorker) then
    Exit(TDAIBrokerWorker(FWorker).HTTPRequested);
  Result := False;
end;

function TDAIBrokerIDE.GetPort: Integer;
begin
  if Assigned(FWorker) then
    Exit(TDAIBrokerWorker(FWorker).Port);
  Result := 0;
end;

function TDAIBrokerIDE.LastMCPAccessTick: UInt64;
begin
  Result := TDAIUsage.LastActivityTick;
end;

function TDAIBrokerIDE.ApplySettings: Boolean;
var
  LPort: Integer;
  LToken: string;
  LHTTPEnabled: Boolean;
begin
  FLastError := '';
  if FDeactivating then
  begin
    FLastError := 'Die IDE-Verbindung zum DAI-Broker wird gerade beendet.';
    Exit(False);
  end;
  if not Active then
    Exit(True); // Autostart is evaluated only when the package loads.
  LPort := TDAISettings.Instance.Port;
  LToken := TDAISettings.Instance.Token;
  LHTTPEnabled := TDAISettings.Instance.HTTPEnabled;
  if LHTTPEnabled then
    if not ValidateConfiguration(LPort, LToken, FLastError) then
      Exit(False);
  Result := TDAIBrokerWorker(FWorker).ConfigureHTTP(LPort, Trim(LToken),
    TDAISettings.Instance.UseSharedConnectionSettings, LHTTPEnabled, FLastError);
end;

function TDAIBrokerIDE.Start: Boolean;
begin
  if FDeactivating then
  begin
    FLastError := 'Die IDE-Verbindung zum DAI-Broker wird gerade beendet.';
    Exit(False);
  end;
  if Assigned(FWorker) then
    Exit(True);
  Result := Start(TDAISettings.Instance.Port, TDAISettings.Instance.Token, TDAISettings.Instance.HTTPEnabled);
end;

function TDAIBrokerIDE.Start(const APort: Integer; const AToken: string; const AHTTPEnabled: Boolean): Boolean;
var
  LWorker: TDAIBrokerWorker;
  LShared: Boolean;
  LToken: string;
begin
  if FDeactivating then
  begin
    FLastError := 'Die IDE-Verbindung zum DAI-Broker wird gerade beendet.';
    Exit(False);
  end;
  FLastError := '';
  if AHTTPEnabled then
    if not ValidateConfiguration(APort, AToken, FLastError) then
      Exit(False);
  LToken := Trim(AToken);
  if Assigned(FWorker) then
  begin
    Result := TDAIBrokerWorker(FWorker).MatchesHTTP(APort, LToken, AHTTPEnabled);
    if not Result then
      FLastError := 'DAI ist bereits aktiv. Zum Ändern von Port oder Token die Einstellungen übernehmen oder DAI zuerst stoppen.';
    Exit;
  end;

  LShared := TDAISettings.Instance.UseSharedConnectionSettings;
  LWorker := TDAIBrokerWorker.Create(APort, LToken, LShared);
  try
    if not LWorker.Attach(FLastError) then
      Exit(False);
    // An unsaved opt-out must not stop HTTP for the saved, enabled scope.
    // Saved opt-out also retires a listener retained from an older attachment.
    if AHTTPEnabled then
      LWorker.ConfigureHTTP(APort, LToken, LShared, True, FLastError)
    else if not TDAISettings.Instance.HTTPEnabled then
      if not TDAISettings.Instance.ReadHTTPEnabled(LShared) then
        LWorker.ConfigureHTTP(APort, LToken, LShared, False, FLastError);
    TDAIUsage.ResetActivity;
    FWorker := LWorker;
    try
      LWorker.Start;
    except
      FWorker := nil;
      raise;
    end;
    LWorker := nil;
    TDAILog.Access('Die IDE ist mit dem lokalen DAI-Broker verbunden.');
    Result := True;
  finally
    LWorker.Free;
  end;
end;

function TDAIBrokerIDE.Stop: Boolean;
var
  LDeadline: UInt64;
begin
  if FDeactivating then
  begin
    FLastError := 'Die IDE-Verbindung zum DAI-Broker wird gerade beendet.';
    Exit(False);
  end;
  if not Assigned(FWorker) then
  begin
    FLastError := '';
    Exit(True);
  end;

  FDeactivating := True;
  try
    TDAIBrokerWorker(FWorker).RequestStop;
    LDeadline := TThread.GetTickCount64 + CStopTimeoutMs;
    // Finish IDE callbacks sent by the current tool. Bound the join so a
    // nested main-thread callback can unwind before a later shutdown retry.
    while WaitForSingleObject(FWorker.Handle, 10) <> WAIT_OBJECT_0 do
    begin
      if TThread.GetTickCount64 >= LDeadline then
      begin
        FLastError := 'Eine DAI-Anfrage wird noch in der IDE beendet. Nach Abschluss erneut versuchen.';
        Exit(False);
      end;
      if GetCurrentThreadId = MainThreadID then
        CheckSynchronize;
    end;
    FreeAndNil(FWorker);
    FLastError := '';
    TDAILog.Access('Die IDE wurde vom lokalen DAI-Broker abgemeldet.');
    Result := True;
  finally
    FDeactivating := False;
  end;
end;

end.
