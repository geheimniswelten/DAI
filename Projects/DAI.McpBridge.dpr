program DAI.McpBridge;

{$APPTYPE CONSOLE}

uses
  System.Classes,
  System.Hash,
  System.JSON,
  System.Net.HttpClient,
  System.Net.URLClient,
  System.StrUtils,
  System.SyncObjs,
  System.SysUtils,
  System.Win.Registry,
  Winapi.Windows,
  h5u.DAI.Bridge.Version in '..\Source\h5u.DAI.Bridge.Version.pas',
  h5u.DAI.Broker.Pipe in '..\Source\h5u.DAI.Broker.Pipe.pas',
  h5u.DAI.MCP.Catalog in '..\Source\h5u.DAI.MCP.Catalog.pas',
  h5u.DAI.Broker.MCP in '..\Source\h5u.DAI.Broker.MCP.pas',
  h5u.DAI.Broker.Router in '..\Source\h5u.DAI.Broker.Router.pas',
  h5u.DAI.Broker.HTTP in '..\Source\h5u.DAI.Broker.HTTP.pas',
  h5u.DAI.MCP.Sessions in '..\Source\h5u.DAI.MCP.Sessions.pas',
  h5u.DAI.Consts in '..\Source\h5u.DAI.Consts.pas',
  h5u.DAI.Usage in '..\Source\h5u.DAI.Usage.pas',
  h5u.DAI.Lifecycle.Policy in '..\Source\h5u.DAI.Lifecycle.Policy.pas',
  h5u.DAI.WinAPI.TCP in '..\Source\h5u.DAI.WinAPI.TCP.pas',
  h5u.DAI.Launcher.Processes in '..\Source\h5u.DAI.Launcher.Processes.pas',
  h5u.DAI.Launcher in '..\Source\h5u.DAI.Launcher.pas',
  h5u.DAI.Launcher.Protocol in '..\Source\h5u.DAI.Launcher.Protocol.pas';

resourcestring
  SDAIBridgeRegistrationMarker = CDAIBridgeRegistrationMarker;

const
  CConnectionKey = 'Software\DelphiAI\DAI\Connection';

procedure RunLauncher;
var
  LInput: string;
  LProtocol: TDAILauncherProtocol;
  LRequest: TJSONValue;
  LResponse: TJSONObject;
begin
  LProtocol := TDAILauncherProtocol.Create;
  try
    while not Eof(Input) do
    begin
      Readln(Input, LInput);
      if LInput.Trim = '' then
        Continue;
      LRequest := nil;
      try
        try
          LRequest := TJSONObject.ParseJSONValue(LInput);
        except
          on E: EJSONException do
            LRequest := nil;
        end;
        LResponse := LProtocol.Handle(LRequest);
        try
          if Assigned(LResponse) then
          begin
            Writeln(Output, LResponse.ToJSON);
            Flush(Output);
          end;
        finally
          LResponse.Free;
        end;
      finally
        LRequest.Free;
      end;
    end;
  finally
    LProtocol.Free;
  end;
end;

function FailureResponse(const ARequest: TJSONObject; const AMessage: string): string;
var
  LError: TJSONObject;
  LId: TJSONValue;
  LResponse: TJSONObject;
begin
  Result := '';
  LId := ARequest.GetValue('id');
  if not Assigned(LId) then
    Exit;
  LResponse := TJSONObject.Create;
  try
    LResponse.AddPair('jsonrpc', '2.0');
    LResponse.AddPair('id', LId.Clone as TJSONValue);
    LError := TJSONObject.Create;
    LError.AddPair('code', TJSONNumber.Create(-32000));
    LError.AddPair('message', AMessage);
    LResponse.AddPair('error', LError);
    Result := LResponse.ToJSON;
  finally
    LResponse.Free;
  end;
end;

function Endpoint: string;
var
  LPort: Integer;
  LPortText: string;
begin
  if (ParamCount <> 2) or (ParamStr(1) <> '--url') then
    raise EArgumentException.Create('Aufruf: DAI.McpBridge.exe --url http://127.0.0.1:<Port>/mcp');
  Result := ParamStr(2);
  if not Result.StartsWith('http://127.0.0.1:') or not Result.EndsWith('/mcp') then
    raise EArgumentException.Create('Die Brücke unterstützt ausschließlich den lokalen DAI-Endpunkt.');
  LPortText := Copy(Result, Length('http://127.0.0.1:') + 1, Length(Result) - Length('http://127.0.0.1:') - Length('/mcp'));
  if not TryStrToInt(LPortText, LPort) or (LPort < 1024) or (LPort > 65535) then
    raise EArgumentException.Create('Ungültiger DAI-Port.');
end;

procedure CloseSession(AClient: THTTPClient; const AUrl, AToken, ASession, AProtocolVersion: string);
var
  LHeaders: TNetHeaders;
begin
  if ASession = '' then
    Exit;
  try
    AClient.ConnectionTimeout := 1000;
    AClient.ResponseTimeout := 1000;
    SetLength(LHeaders, 3);
    LHeaders[0] := TNameValuePair.Create('Authorization', 'Bearer ' + AToken);
    LHeaders[1] := TNameValuePair.Create('Mcp-Session-Id', ASession);
    LHeaders[2] := TNameValuePair.Create('MCP-Protocol-Version', AProtocolVersion);
    AClient.Delete(AUrl, nil, LHeaders);
  except
    // Closing stdin must also work when the IDE has already stopped.
  end;
end;

procedure Run;
var
  LClient: THTTPClient;
  LHeaders: TNetHeaders;
  LInput: string;
  LOutput: string;
  LParams: TJSONObject;
  LProtocolVersion: string;
  LRequest: TJSONValue;
  LResponse: IHTTPResponse;
  LResponseValue: TJSONValue;
  LSession: string;
  LStream: TStringStream;
  LToken: string;
  LUrl: string;
begin
  LUrl := Endpoint;
  LToken := GetEnvironmentVariable('DAI_MCP_TOKEN');
  if LToken.Trim = '' then
    raise EArgumentException.Create('DAI_MCP_TOKEN fehlt. Bitte den Client erneut über DAI registrieren.');
  if (Pos(#13, LToken) > 0) or (Pos(#10, LToken) > 0) then
    raise EArgumentException.Create('DAI_MCP_TOKEN enthält einen ungültigen Headerwert.');

  LClient := THTTPClient.Create;
  try
    LClient.ConnectionTimeout := 5000;
    LClient.ResponseTimeout := 180000;
    LClient.HandleRedirects := False;
    LClient.ProxySettings := TProxySettings.Create('', 0);
    LSession := '';
    LProtocolVersion := '';
    while not Eof(Input) do
    begin
      Readln(Input, LInput);
      if LInput.Trim = '' then
        Continue;
      LRequest := TJSONObject.ParseJSONValue(LInput);
      try
        if not (LRequest is TJSONObject) then
          raise EConvertError.Create('Eine JSON-RPC-Nachricht pro Zeile wird erwartet.');
        SetLength(LHeaders, 4);
        LHeaders[0] := TNameValuePair.Create('Authorization', 'Bearer ' + LToken);
        LHeaders[1] := TNameValuePair.Create('Content-Type', 'application/json');
        LHeaders[2] := TNameValuePair.Create('Accept', 'application/json, text/event-stream');
        LHeaders[3] := TNameValuePair.Create('Mcp-Method', TJSONObject(LRequest).GetValue<string>('method', ''));
        LParams := TJSONObject(LRequest).GetValue<TJSONObject>('params', nil);
        if TJSONObject(LRequest).GetValue<string>('method', '') = 'initialize' then
          if Assigned(LParams) then
            LProtocolVersion := LParams.GetValue<string>('protocolVersion', '2025-06-18');
        if Assigned(LParams) and (LParams.GetValue<string>('name', '') <> '') then
        begin
          SetLength(LHeaders, Length(LHeaders) + 1);
          LHeaders[High(LHeaders)] := TNameValuePair.Create('Mcp-Name', LParams.GetValue<string>('name', ''));
        end;
        if LProtocolVersion <> '' then
        begin
          SetLength(LHeaders, Length(LHeaders) + 1);
          LHeaders[High(LHeaders)] := TNameValuePair.Create('MCP-Protocol-Version', LProtocolVersion);
        end;
        if LSession <> '' then
        begin
          SetLength(LHeaders, Length(LHeaders) + 1);
          LHeaders[High(LHeaders)] := TNameValuePair.Create('Mcp-Session-Id', LSession);
        end;
        LOutput := '';
        LStream := TStringStream.Create(LInput, TEncoding.UTF8);
        try
          try
            LResponse := LClient.Post(LUrl, LStream, nil, LHeaders);
            if (LResponse.StatusCode < 200) or (LResponse.StatusCode >= 300) then
              LOutput := FailureResponse(TJSONObject(LRequest), Format('DAI meldet HTTP %d. IDE und Registrierung prüfen.', [LResponse.StatusCode]))
            else
            begin
              if LResponse.HeaderValue['Mcp-Session-Id'] <> '' then
                LSession := LResponse.HeaderValue['Mcp-Session-Id'];
              LOutput := LResponse.ContentAsString(TEncoding.UTF8).Trim;
              if LOutput <> '' then
              begin
                LResponseValue := TJSONObject.ParseJSONValue(LOutput);
                try
                  if not (LResponseValue is TJSONObject) then
                    raise EConvertError.Create('DAI hat keine JSON-RPC-Antwort geliefert.');
                  LOutput := LResponseValue.ToJSON;
                  if TJSONObject(LRequest).GetValue<string>('method', '') = 'initialize' then
                  begin
                    LParams := TJSONObject(LResponseValue).GetValue<TJSONObject>('result', nil);
                    if Assigned(LParams) then
                      LProtocolVersion := LParams.GetValue<string>('protocolVersion', LProtocolVersion);
                  end;
                finally
                  LResponseValue.Free;
                end;
              end;
            end;
          except
            on E: Exception do
              LOutput := FailureResponse(TJSONObject(LRequest), 'Die DAI-IDE-Verbindung ist nicht erreichbar oder hat das Zeitlimit überschritten.');
          end;
        finally
          LStream.Free;
        end;
        if LOutput <> '' then
        begin
          Writeln(Output, LOutput);
          Flush(Output);
        end;
      finally
        LRequest.Free;
      end;
    end;
  finally
    CloseSession(LClient, LUrl, LToken, LSession, LProtocolVersion);
    LClient.Free;
  end;
end;

function ArgumentValue(const AName: string): string;
var
  LIndex: Integer;
begin
  Result := '';
  LIndex := 2;
  while LIndex < ParamCount do
  begin
    if ParamStr(LIndex) = AName then
      Exit(ParamStr(LIndex + 1));
    Inc(LIndex, 2);
  end;
end;

procedure CheckOptions(const AOptions: array of string);
var
  LIndex: Integer;
  LOption: string;
  LSeen: TStringList;
begin
  if Odd(ParamCount - 1) then
    raise EArgumentException.Create('Für jede Option ist ein Wert erforderlich.');
  if (Length(AOptions) = 0) and (ParamCount > 1) then
    raise EArgumentException.Create('Dieser Startmodus erwartet keine weiteren Parameter.');
  LSeen := TStringList.Create;
  try
    LIndex := 2;
    while LIndex < ParamCount do
    begin
      LOption := ParamStr(LIndex);
      if not MatchStr(LOption, AOptions) or (LSeen.IndexOf(LOption) >= 0) or
        (Trim(ParamStr(LIndex + 1)) = '') then
        raise EArgumentException.Create('Ungültige oder doppelte Bridge-Option.');
      LSeen.Add(LOption);
      Inc(LIndex, 2);
    end;
  finally
    LSeen.Free;
  end;
end;

function SendToBroker(const ARequest: TJSONObject): TJSONObject;
var
  LTimeout: Cardinal;
begin
  LTimeout := 2000;
  if DAIBrokerJsonString(ARequest, 'op') = 'call' then
    LTimeout := 330000
  else if DAIBrokerJsonString(ARequest, 'op') = 'launch' then
    LTimeout := 35000;
  Result := DAIBrokerPipeRequest(ARequest, LTimeout);
  // A nil reply means no connection was opened. An interrupted dispatch raises instead.
  if not Assigned(Result) and EnsureDAIBroker(ParamStr(0)) then
    Result := DAIBrokerPipeRequest(ARequest, LTimeout);
end;

function BrokerOK(const AResponse: TJSONObject): Boolean;
var
  LValue: TJSONValue;
begin
  Result := False;
  if not Assigned(AResponse) then
    Exit;
  LValue := AResponse.GetValue('ok');
  Result := (LValue is TJSONBool) and TJSONBool(LValue).AsBoolean;
end;

procedure RunPipeStdio;
var
  LClientName, LInput, LSession: string;
  LClient, LDefaultIDE, LParams, LResponse: TJSONObject;
  LDispatch: TDAIBrokerRequest;
  LRequest: TJSONValue;
  LStatus: Integer;
begin
  if ParamCount <> 0 then
    CheckOptions(['--ide', '--registry-key']);
  LSession := DAIBrokerSessionId;
  LDefaultIDE := TJSONObject.Create;
  try
    if ArgumentValue('--ide') <> '' then
      LDefaultIDE.AddPair('bds_path', ArgumentValue('--ide'));
    if ArgumentValue('--registry-key') <> '' then
      LDefaultIDE.AddPair('registry_key', ArgumentValue('--registry-key'));
    LDispatch :=
      function(const ARequest: TJSONObject): TJSONObject
      var
        LOperation: string;
      begin
        LOperation := DAIBrokerJsonString(ARequest, 'op');
        if (LDefaultIDE.Count > 0) and not Assigned(ARequest.GetValue('ide')) and MatchStr(LOperation, ['catalog', 'call', 'launch']) then
          ARequest.AddPair('ide', LDefaultIDE.Clone as TJSONObject);
        Result := SendToBroker(ARequest);
      end;
    EnsureDAIBroker(ParamStr(0), 1500);
    while not Eof(Input) do
    begin
      Readln(Input, LInput);
      if LInput.Trim = '' then
        Continue;
      LRequest := nil;
      LResponse := nil;
      try
        try
          if TEncoding.UTF8.GetByteCount(LInput) <= CDAIMaxRequestBytes then
            LRequest := TJSONObject.ParseJSONValue(LInput);
          if LRequest is TJSONObject then
          begin
            if DAIBrokerJsonString(TJSONObject(LRequest), 'method') = 'initialize' then
            begin
              LParams := DAIBrokerJsonObject(TJSONObject(LRequest), 'params');
              LClient := DAIBrokerJsonObject(LParams, 'clientInfo');
              LClientName := Copy(DAIBrokerJsonString(LClient, 'name'), 1, 128);
            end;
            LResponse := TDAIBrokerMCP.HandleMessage(TJSONObject(LRequest), LSession, LClientName, LDispatch, LStatus);
          end
          else
            LResponse := DAIBrokerJsonError(nil, -32700, 'Eine JSON-RPC-Nachricht pro Zeile wird erwartet.');
        except
          if (LRequest is TJSONObject) and Assigned(TJSONObject(LRequest).GetValue('id')) then
            LResponse := DAIBrokerJsonError(TJSONObject(LRequest).GetValue('id'), -32603, 'DAI konnte die Anfrage nicht verarbeiten.')
          else if not (LRequest is TJSONObject) then
            LResponse := DAIBrokerJsonError(nil, -32700, 'Ungültige JSON-Nachricht.');
        end;
        if Assigned(LResponse) then
        begin
          Writeln(Output, LResponse.ToJSON);
          Flush(Output);
        end;
      finally
        LResponse.Free;
        LRequest.Free;
      end;
    end;
  finally
    LDispatch := nil;
    LDefaultIDE.Free;
  end;
end;

procedure RunHTTP;
var
  LBind, LError, LPortText, LToken: string;
  LPort: Integer;
  LRegistry: TRegistry;
  LRequest, LResponse: TJSONObject;
begin
  CheckOptions(['--bind', '--port']);
  LBind := ArgumentValue('--bind');
  if LBind = '' then
    LBind := '127.0.0.1';
  LPort := CDAIDefaultPort;
  LToken := GetEnvironmentVariable('DAI_MCP_TOKEN');
  LRegistry := TRegistry.Create(KEY_READ or KEY_WOW64_64KEY);
  try
    if LRegistry.OpenKeyReadOnly(CConnectionKey) then
    begin
      if LRegistry.GetDataType('Port') = rdInteger then
        LPort := LRegistry.ReadInteger('Port');
      if (LToken = '') and (LRegistry.GetDataType('Token') in [rdString, rdExpandString]) then
        LToken := LRegistry.ReadString('Token');
    end;
  finally
    LRegistry.Free;
  end;
  LPortText := ArgumentValue('--port');
  if (LPortText <> '') and not TryStrToInt(LPortText, LPort) then
    raise EArgumentException.Create('Ungültiger DAI-Port.');
  if (LPort < 1024) or (LPort > 65535) then
    raise EArgumentException.Create('Der DAI-Port muss zwischen 1024 und 65535 liegen.');
  if Trim(LToken) = '' then
    raise EArgumentException.Create('DAI_MCP_TOKEN fehlt. Alternativ kann DAI gemeinsame Verbindungseinstellungen speichern.');
  LRequest := TJSONObject.Create;
  LResponse := nil;
  try
    LRequest.AddPair('op', 'http_start');
    LRequest.AddPair('bind', LBind);
    LRequest.AddPair('port', TJSONNumber.Create(LPort));
    LRequest.AddPair('token', LToken);
    LResponse := SendToBroker(LRequest);
    if not BrokerOK(LResponse) then
    begin
      LError := DAIBrokerJsonString(LResponse, 'error');
      if LError = '' then
        LError := 'Der DAI-Broker ist nicht erreichbar.';
      raise EInvalidOperation.Create(LError);
    end;
  finally
    LResponse.Free;
    LRequest.Free;
  end;
  Writeln(Format('DAI-Broker: http://%s:%d/mcp', [LBind, LPort]));
end;

function LaunchRegisteredIDE(const ARouter: TDAIBrokerRouter; const ARequest: TJSONObject; APeerPID: Cardinal;
  var AStartInProgress: Integer): TJSONObject;
var
  LSelected, LOptions, LLookup, LTarget, LResult: TJSONObject;
  LTimeout: TJSONValue;
  LLauncher: TDAILauncher;
begin
  LSelected := DAIBrokerJsonObject(ARequest, 'ide');
  if not Assigned(LSelected) then
    Exit(TJSONObject.Create.AddPair('ok', TJSONBool.Create(False)).AddPair('error', 'BDS-Pfad und Registry-Profil sind für den Delphi-Start erforderlich.'));
  if TInterlocked.CompareExchange(AStartInProgress, 1, 0) <> 0 then
    Exit(TJSONObject.Create.AddPair('ok', TJSONBool.Create(False)).AddPair('error', 'Ein anderer Delphi-Start läuft bereits.'));
  LLookup := TJSONObject.Create;
  LTarget := nil;
  LOptions := nil;
  LLauncher := nil;
  try
    LLookup.AddPair('op', 'launch_target');
    LLookup.AddPair('ide', LSelected.Clone as TJSONObject);
    LTarget := ARouter.Handle(LLookup, APeerPID);
    if not BrokerOK(LTarget) then
      Exit(LTarget.Clone as TJSONObject);
    LOptions := TJSONObject.Create;
    LTimeout := ARequest.GetValue('timeout_ms');
    if Assigned(LTimeout) then
      LOptions.AddPair('timeout_ms', LTimeout.Clone as TJSONValue);
    try
      LLauncher := TDAILauncher.CreateForBroker(DAIBrokerJsonString(LTarget, 'bds_path'), DAIBrokerJsonString(LTarget, 'ide_profile'),
        DAIBrokerJsonString(LTarget, 'registry_key'), DAIBrokerJsonString(LTarget, 'version'));
      LResult := LLauncher.Call('delphi_start', LOptions);
      Result := TJSONObject.Create.AddPair('ok', TJSONBool.Create(True)).AddPair('launch', LResult);
    except
      on E: Exception do
        Result := TJSONObject.Create.AddPair('ok', TJSONBool.Create(False)).AddPair('error', E.Message);
    end;
  finally
    LLauncher.Free;
    LOptions.Free;
    LTarget.Free;
    LLookup.Free;
    TInterlocked.Exchange(AStartInProgress, 0);
  end;
end;

function BrokerControlError(const AError: string): TJSONObject;
begin
  Result := TJSONObject.Create.AddPair('ok', TJSONBool.Create(False)).AddPair('error', AError);
end;

function FindHTTPAttachment(const ARouter: TDAIBrokerRouter; const AInstanceID: string; APeerPID: Cardinal): TJSONObject;
var
  LRequest, LResponse, LItem: TJSONObject;
  LEntry: TJSONValue;
  LInstances: TJSONArray;
begin
  Result := nil;
  LRequest := TJSONObject.Create.AddPair('op', 'list');
  LResponse := nil;
  try
    LResponse := ARouter.Handle(LRequest, APeerPID);
    LInstances := LResponse.GetValue<TJSONArray>('instances', nil);
    if not Assigned(LInstances) then
      Exit;
    for LEntry in LInstances do
    begin
      LItem := LEntry as TJSONObject;
      if (LItem.GetValue<Int64>('pid', 0) = APeerPID) and (DAIBrokerJsonString(LItem, 'instance_id') = AInstanceID) then
        Exit(LItem.Clone as TJSONObject);
    end;
  finally
    LResponse.Free;
    LRequest.Free;
  end;
end;

function ReadBrokerHTTPEnabled(const ARegistryKey: string; AShared: Boolean): Boolean;
var
  LRegistry: TRegistry;
  LAccess: LongWord;
  LKey: string;
begin
  LAccess := KEY_READ;
  LKey := ARegistryKey + '\' + CDAIRegistrySubKey;
  if AShared then
  begin
    LAccess := LAccess or KEY_WOW64_64KEY;
    LKey := CConnectionKey;
  end;
  LRegistry := TRegistry.Create(LAccess);
  try
    try
      Result := False;
      if not LRegistry.OpenKeyReadOnly(LKey) then
        Exit;
      if LRegistry.GetDataType('HTTPEnabled') = rdInteger then
        Result := LRegistry.ReadBool('HTTPEnabled');
    except
      on E: ERegistryException do
        Result := False;
    end;
  finally
    LRegistry.Free;
  end;
end;

function ConfigureBrokerHTTP(const AHTTP: TDAIBrokerHTTP; const ARouter: TDAIBrokerRouter; const ARequest: TJSONObject;
  APeerPID: Cardinal; AStop: Boolean): TJSONObject;
var
  LAttachment, LDefaultIDE: TJSONObject;
  LBDSPath, LError, LInstanceID, LOwner, LRegistryKey: string;
  LIfMissingValue, LPortValue: TJSONValue;
  LPort: Integer;
  LConfigured, LIfMissing: Boolean;
  LCanRestore: TDAIBrokerHTTPRestoreCheck;
begin
  if not AStop then
  begin
    LPortValue := ARequest.GetValue('port');
    if not (LPortValue is TJSONNumber) or not TryStrToInt(LPortValue.Value, LPort) or (LPort < 1024) or (LPort > 65535) then
      Exit(BrokerControlError('Ungültiger DAI-Port.'));
  end;
  LAttachment := nil;
  LDefaultIDE := nil;
  try
    LInstanceID := DAIBrokerJsonString(ARequest, 'instance_id');
    if LInstanceID <> '' then
    begin
      LAttachment := FindHTTPAttachment(ARouter, LInstanceID, APeerPID);
      if not Assigned(LAttachment) then
        Exit(BrokerControlError('Die IDE ist über diese Prozessverbindung nicht registriert.'));
      LOwner := 'shared';
      if Assigned(ARequest.GetValue('ide')) then
      begin
        LBDSPath := DAIBrokerJsonString(LAttachment, 'bds_path');
        LRegistryKey := DAIBrokerJsonString(LAttachment, 'registry_key');
        if not AStop then
          LDefaultIDE := TJSONObject.Create.AddPair('bds_path', LBDSPath).AddPair('registry_key', LRegistryKey);
        LOwner := 'ide:' + THashSHA2.GetHashString(LBDSPath.ToLower + #0 + LRegistryKey.ToLower);
      end;
    end
    else if AStop or Assigned(ARequest.GetValue('ide')) or Assigned(ARequest.GetValue('instance_id')) then
      Exit(BrokerControlError('Für diese HTTP-Konfiguration ist eine registrierte IDE erforderlich.'));
    if AStop then
      LConfigured := AHTTP.Stop(LOwner, LError)
    else
    begin
      LIfMissingValue := ARequest.GetValue('if_missing');
      LIfMissing := False;
      if LIfMissingValue is TJSONBool then
        LIfMissing := TJSONBool(LIfMissingValue).AsBoolean;
      if LIfMissing then
      begin
        if not Assigned(LAttachment) then
          Exit(BrokerControlError('Für die automatische HTTP-Wiederherstellung ist eine registrierte IDE erforderlich.'));
        LCanRestore :=
          function: Boolean
          begin
            Result := ReadBrokerHTTPEnabled(LRegistryKey, LOwner = 'shared');
          end;
      end;
      LConfigured := AHTTP.Start(DAIBrokerJsonString(ARequest, 'bind'), LPort, DAIBrokerJsonString(ARequest, 'token'),
        LIfMissing, LError, LDefaultIDE, LOwner, LCanRestore);
    end;
    if LConfigured then
      Result := TJSONObject.Create.AddPair('ok', TJSONBool.Create(True))
    else
      Result := BrokerControlError(LError);
  finally
    LDefaultIDE.Free;
    LAttachment.Free;
  end;
end;

procedure RunBroker;
var
  LHTTP: TDAIBrokerHTTP;
  LRouter: TDAIBrokerRouter;
  LStartInProgress: Integer;
begin
  CheckOptions([]);
  LStartInProgress := 0;
  LRouter := TDAIBrokerRouter.Create;
  try
    LHTTP := TDAIBrokerHTTP.Create(
      function(const ARequest: TJSONObject; APeerPID: Cardinal): TJSONObject
      begin
        if DAIBrokerJsonString(ARequest, 'op') = 'launch' then
          Exit(LaunchRegisteredIDE(LRouter, ARequest, APeerPID, LStartInProgress));
        Result := LRouter.Handle(ARequest, APeerPID);
      end);
    try
      RunDAIBrokerPipe(
        function(const ARequest: TJSONObject; APeerPID: Cardinal): TJSONObject
        var
          LOperation: string;
        begin
          LOperation := DAIBrokerJsonString(ARequest, 'op');
          if LOperation = 'launch' then
            Exit(LaunchRegisteredIDE(LRouter, ARequest, APeerPID, LStartInProgress));
          if (LOperation = 'http_start') or (LOperation = 'http_stop') then
            Exit(ConfigureBrokerHTTP(LHTTP, LRouter, ARequest, APeerPID, LOperation = 'http_stop'));
          Result := LRouter.Handle(ARequest, APeerPID);
        end);
    finally
      LHTTP.Free;
    end;
  finally
    LRouter.Free;
  end;
end;

procedure WriteHelp(var ADestination: Text);
begin
  Writeln(ADestination, 'DAI.McpBridge ', CDAIVersion);
  Writeln(ADestination);
  Writeln(ADestination, '  -?, -h, -help, --help   Diese Hilfe anzeigen.');
  Writeln(ADestination, '  --version                  DAI-Version ausgeben.');
  Writeln(ADestination, '  --stdio [--ide <BDS-Pfad>] [--registry-key <Key>]');
  Writeln(ADestination, '                             MCP über STDIO. Ohne Argumente gilt ebenfalls STDIO.');
  Writeln(ADestination, '  --http [--bind 127.0.0.1] [--port <Port>]');
  Writeln(ADestination, '                             HTTP-Endpunkt für die aktuelle Windows-Anmeldung starten.');
  Writeln(ADestination, '                             Standard ', CDAIDefaultBindAddress, ':', CDAIDefaultPort, CDAIMcpPath,
    '. Gemeinsame Einstellungen können den Port vorgeben.');
  Writeln(ADestination, '                             Bearer-Token aus DAI_MCP_TOKEN oder den gemeinsamen DAI-Einstellungen.');
  Writeln(ADestination, '  --launcher                 Starthelfer dai_start mit den bei der Registrierung erzeugten Argumenten.');
end;

begin
  SetTextCodePage(Input, 65001);
  SetTextCodePage(Output, 65001);
  SetTextCodePage(ErrOutput, 65001);
  try
    if LoadResString(@SDAIBridgeRegistrationMarker) <> CDAIBridgeRegistrationMarker then
      raise EInvalidOperation.Create('Ungültige DAI.McpBridge-Ressourcen.');
    if MatchText(ParamStr(1), ['-?', '-h', '-help', '--help']) then
    begin
      CheckOptions([]);
      WriteHelp(Output);
    end
    else if SameText(ParamStr(1), '--version') then
    begin
      CheckOptions([]);
      Writeln(CDAIVersion);
    end
    else if ParamStr(1) = '--launcher' then
      RunLauncher
    else if ParamStr(1) = '--broker' then
      RunBroker
    else if ParamStr(1) = '--http' then
      RunHTTP
    else if (ParamStr(1) = '--stdio') or (ParamCount = 0) then
      RunPipeStdio
    else if ParamStr(1) = '--url' then
      Run
    else
      raise EArgumentException.Create('Unbekannter Startmodus.');
  except
    on E: EArgumentException do
    begin
      Writeln(ErrOutput, E.Message);
      WriteHelp(ErrOutput);
      ExitCode := 1;
    end;
    on E: Exception do
    begin
      Writeln(ErrOutput, E.Message);
      ExitCode := 1;
    end;
  end;
end.
