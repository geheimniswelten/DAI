unit h5u.DAI.Broker.HTTP;

interface

uses
  System.Classes,
  System.Generics.Collections,
  System.JSON,
  IdContext,
  IdCustomHTTPServer,
  IdHTTPServer,
  IdSocketHandle,
  h5u.DAI.Broker.MCP,
  h5u.DAI.MCP.Sessions;

type
  TDAIBrokerHTTPDispatch = reference to function(const ARequest: TJSONObject; APeerPID: Cardinal): TJSONObject;

  TDAIBrokerHTTPRestoreCheck = reference to function: Boolean;

  TDAIBrokerHTTP = class sealed
  strict private type
    TListener = class sealed(TIdHTTPServer)
    private
      FConfigurationLock: TObject;
      FDefaultIDE: string;
      FDispatch: TDAIBrokerHTTPDispatch;
      FGeneration: UInt64;
      FOwnerKey: string;
      FRetired: Boolean;
      FSessions: TDAIMCPSessions;
      FToken: string;
      function Authorize(ARequestInfo: TIdHTTPRequestInfo; out ADefaultIDE: string; out AGeneration: UInt64): Boolean;
      function CreateSession(const AId: string; const ASession: TDAIMCPSession; AGeneration: UInt64): Boolean;
      procedure HandleCommand(AContext: TIdContext; ARequestInfo: TIdHTTPRequestInfo; AResponseInfo: TIdHTTPResponseInfo);
      procedure HandleDeleteSession(ARequestInfo: TIdHTTPRequestInfo; AResponseInfo: TIdHTTPResponseInfo);
      procedure HandleParseAuthentication(AContext: TIdContext; const AAuthType, AAuthData: string; var VUsername, VPassword: string; var VHandled: Boolean);
    protected
      procedure DoBeforeBind(AHandle: TIdSocketHandle); override;
      procedure DoConnect(AContext: TIdContext); override;
    public
      constructor Create(const ADispatch: TDAIBrokerHTTPDispatch; APort: Word; const AToken, ADefaultIDE, AOwner: string); reintroduce;
      destructor Destroy; override;
      procedure Configure(const AToken, ADefaultIDE: string);
      procedure Invalidate;
      function Idle: Boolean;
      function Matches(const AToken, ADefaultIDE: string): Boolean;
      property OwnerKey: string read FOwnerKey;
    end;
  strict private
    FDispatch: TDAIBrokerHTTPDispatch;
    FDraining: TObjectList<TListener>;
    FListeners: TObjectDictionary<Integer, TListener>;
    FLock: TObject;
    procedure Retire(AListener: TListener);
  public
    constructor Create(ADispatch: TDAIBrokerHTTPDispatch);
    destructor Destroy; override;
    function Start(const ABind: string; APort: Integer; const AToken: string; AIfMissing: Boolean; out AError: string; const ADefaultIDE: TJSONObject = nil;
      const AOwner: string = ''; const ACanRestore: TDAIBrokerHTTPRestoreCheck = nil): Boolean;
    function Stop(const AOwner: string; out AError: string): Boolean;
  end;

implementation

uses
  System.RegularExpressions,
  System.SysUtils,
  IdGlobal,
  Winapi.Windows,
  Winapi.WinSock2,
  h5u.DAI.Broker.Pipe,
  h5u.DAI.Consts,
  h5u.DAI.WinAPI.TCP;

const
  CExclusiveAddressUse = -5;

procedure MakeSocketNonInheritable(ABinding: TIdSocketHandle);
begin
  if not SetHandleInformation(THandle(ABinding.Handle), HANDLE_FLAG_INHERIT, 0) then
    RaiseLastOSError;
end;

function ValidateConfiguration(const ABind: string; APort: Integer; const AToken: string; out AError: string): Boolean;
var
  LCharacter: Char;
begin
  AError := '';
  if ABind <> CDAIDefaultBindAddress then
    AError := 'DAI akzeptiert ausschließlich die Bind-Adresse ' + CDAIDefaultBindAddress + '.'
  else if (APort < 1024) or (APort > 65535) then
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

function SameToken(const AProvided, AExpected: string): Boolean;
var
  I: Integer;
  LDifference: Word;
begin
  if Length(AProvided) <> Length(AExpected) then
    Exit(False);
  LDifference := 0;
  for I := 1 to Length(AExpected) do
    LDifference := LDifference or (Ord(AProvided[I]) xor Ord(AExpected[I]));
  Result := LDifference = 0;
end;

function IsLoopbackAddress(const AAddress: string): Boolean;
begin
  Result := SameText(AAddress, '127.0.0.1') or SameText(AAddress, '::1') or SameText(AAddress, 'localhost');
end;

function IsAllowedOrigin(const AOrigin: string): Boolean;
begin
  Result := (AOrigin = '') or TRegEx.IsMatch(AOrigin,
    '^https?://(?:127\.0\.0\.1|localhost|\[::1\])(?::[0-9]{1,5})?$', [roIgnoreCase]);
end;

function ReadRequestBody(const ARequestInfo: TIdHTTPRequestInfo): string;
var
  LReader: TStreamReader;
begin
  Result := '';
  if not Assigned(ARequestInfo.PostStream) then
    Exit;
  if ARequestInfo.PostStream.Size > CDAIMaxRequestBytes then
    raise EInvalidOperation.CreateFmt('Die MCP-Anfrage überschreitet das Limit von %d MiB.', [CDAIMaxRequestBytes div 1024 div 1024]);

  ARequestInfo.PostStream.Position := 0;
  LReader := TStreamReader.Create(ARequestInfo.PostStream, TEncoding.UTF8, True, 4096);
  try
    Result := LReader.ReadToEnd;
  finally
    LReader.Free;
  end;
end;

function ErrorJson(const AMessage: string; const ACode: Integer = -32603; const AId: TJSONValue = nil): string;
var
  LError: TJSONObject;
begin
  LError := DAIBrokerJsonError(AId, ACode, AMessage);
  try
    Result := LError.ToJSON;
  finally
    LError.Free;
  end;
end;

function UnsupportedVersionJson(const AId: TJSONValue; const ARequested: string): string;
var
  LRoot: TJSONObject;
  LData: TJSONObject;
begin
  LRoot := TJSONObject.ParseJSONValue(ErrorJson('Nicht unterstützte MCP-Protokollversion.', -32022, AId)) as TJSONObject;
  try
    LData := TJSONObject.Create;
    LData.AddPair('supported', TJSONArray.Create.Add('2026-07-28').Add('2025-11-25').Add('2025-06-18'));
    LData.AddPair('requested', ARequested);
    (LRoot.GetValue('error') as TJSONObject).AddPair('data', LData);
    Result := LRoot.ToJSON;
  finally
    LRoot.Free;
  end;
end;

constructor TDAIBrokerHTTP.TListener.Create(const ADispatch: TDAIBrokerHTTPDispatch; APort: Word; const AToken, ADefaultIDE, AOwner: string);
var
  LBinding: TIdSocketHandle;
begin
  inherited Create(nil);
  FConfigurationLock := TObject.Create;
  FSessions := TDAIMCPSessions.Create;
  FDispatch := ADispatch;
  FOwnerKey := AOwner;
  FToken := AToken;
  FDefaultIDE := ADefaultIDE;
  ServerSoftware := CDAIDisplayName + '/' + CDAIVersion;
  ReuseSocket := rsFalse;
  OnCommandGet := HandleCommand;
  OnCommandOther := HandleCommand;
  OnParseAuthentication := HandleParseAuthentication;
  LBinding := Bindings.Add;
  LBinding.IP := CDAIDefaultBindAddress;
  LBinding.Port := APort;
end;

destructor TDAIBrokerHTTP.TListener.Destroy;
begin
  try
    inherited;
  finally
    FSessions.Free;
    FConfigurationLock.Free;
  end;
end;

procedure TDAIBrokerHTTP.TListener.DoBeforeBind(AHandle: TIdSocketHandle);
var
  LExclusive: Integer;
begin
  MakeSocketNonInheritable(AHandle);
  LExclusive := 1;
  if setsockopt(TSocket(AHandle.Handle), SOL_SOCKET, CExclusiveAddressUse, PAnsiChar(@LExclusive), SizeOf(LExclusive)) <> 0 then
    raise EInvalidOperation.CreateFmt('Der exklusive TCP-Socket konnte nicht eingerichtet werden (Winsock=%d).', [WSAGetLastError]);
  inherited;
end;

procedure TDAIBrokerHTTP.TListener.DoConnect(AContext: TIdContext);
begin
  MakeSocketNonInheritable(AContext.Binding);
  inherited;
end;

procedure TDAIBrokerHTTP.TListener.Configure(const AToken, ADefaultIDE: string);
begin
  System.TMonitor.Enter(FConfigurationLock);
  try
    if SameStr(FToken, AToken) and SameStr(FDefaultIDE, ADefaultIDE) then
      Exit;
    FSessions.Clear;
    FToken := AToken;
    FDefaultIDE := ADefaultIDE;
    Inc(FGeneration);
  finally
    System.TMonitor.Exit(FConfigurationLock);
  end;
end;

function TDAIBrokerHTTP.TListener.Idle: Boolean;
var
  LContexts: TIdContextList;
begin
  LContexts := Contexts.LockList;
  try
    Result := LContexts.Count = 0;
  finally
    Contexts.UnlockList;
  end;
end;

function TDAIBrokerHTTP.TListener.Matches(const AToken, ADefaultIDE: string): Boolean;
begin
  System.TMonitor.Enter(FConfigurationLock);
  try
    Result := not FRetired and SameToken(FToken, AToken) and SameStr(FDefaultIDE, ADefaultIDE);
  finally
    System.TMonitor.Exit(FConfigurationLock);
  end;
end;

procedure TDAIBrokerHTTP.TListener.Invalidate;
begin
  System.TMonitor.Enter(FConfigurationLock);
  try
    FRetired := True;
    FToken := '';
    FDefaultIDE := '';
    Inc(FGeneration);
    FSessions.Clear;
  finally
    System.TMonitor.Exit(FConfigurationLock);
  end;
end;

function TDAIBrokerHTTP.TListener.Authorize(ARequestInfo: TIdHTTPRequestInfo; out ADefaultIDE: string; out AGeneration: UInt64): Boolean;
begin
  System.TMonitor.Enter(FConfigurationLock);
  try
    Result := not FRetired and ARequestInfo.AuthExists and SameText(ARequestInfo.AuthType, 'Bearer') and
      SameToken(ARequestInfo.AuthPassword, FToken);
    if Result then
    begin
      ADefaultIDE := FDefaultIDE;
      AGeneration := FGeneration;
    end;
  finally
    System.TMonitor.Exit(FConfigurationLock);
  end;
end;

function TDAIBrokerHTTP.TListener.CreateSession(const AId: string; const ASession: TDAIMCPSession; AGeneration: UInt64): Boolean;
begin
  System.TMonitor.Enter(FConfigurationLock);
  try
    // An initialize admitted with earlier credentials cannot recreate a retired session.
    Result := not FRetired and (AGeneration = FGeneration) and FSessions.TryCreate(AId, ASession);
  finally
    System.TMonitor.Exit(FConfigurationLock);
  end;
end;

procedure TDAIBrokerHTTP.TListener.HandleParseAuthentication(AContext: TIdContext; const AAuthType, AAuthData: string; var VUsername, VPassword: string; var VHandled: Boolean);
begin
  if not SameText(AAuthType, 'Bearer') then
    Exit;

  VUsername := '';
  VPassword := Trim(AAuthData);
  VHandled := True;
end;

procedure TDAIBrokerHTTP.TListener.HandleDeleteSession(ARequestInfo: TIdHTTPRequestInfo; AResponseInfo: TIdHTTPResponseInfo);
var
  LProtocolHeader: string;
  LSession: TDAIMCPSession;
  LSessionId: string;
begin
  LProtocolHeader := ARequestInfo.RawHeaders.Values['MCP-Protocol-Version'];
  if LProtocolHeader = '2026-07-28' then
  begin
    AResponseInfo.ResponseNo := 405;
    AResponseInfo.CustomHeaders.Values['Allow'] := 'POST';
    AResponseInfo.ContentText := ErrorJson('Moderne MCP-Anfragen verwenden keine Transport-Sitzung.');
    Exit;
  end;
  if (LProtocolHeader <> '') and (LProtocolHeader <> '2025-11-25') and (LProtocolHeader <> '2025-06-18') then
  begin
    AResponseInfo.ResponseNo := 400;
    AResponseInfo.ContentText := UnsupportedVersionJson(nil, LProtocolHeader);
    Exit;
  end;
  LSessionId := Trim(ARequestInfo.RawHeaders.Values['Mcp-Session-Id']);
  if not FSessions.TryAcquire(LSessionId, LSession) then
  begin
    if LSessionId = '' then
      AResponseInfo.ResponseNo := 400
    else
      AResponseInfo.ResponseNo := 404;
    AResponseInfo.ContentText := ErrorJson('MCP-Sitzung fehlt oder ist abgelaufen.', -32600);
    Exit;
  end;
  try
    if (LProtocolHeader <> '') and (LProtocolHeader <> LSession.ProtocolVersion) then
    begin
      AResponseInfo.ResponseNo := 400;
      AResponseInfo.ContentText := ErrorJson('MCP-Protocol-Version stimmt nicht mit der Sitzung überein.', -32600);
      Exit;
    end;
    FSessions.Remove(LSessionId);
    AResponseInfo.ResponseNo := 204;
    AResponseInfo.ContentText := '';
    AResponseInfo.ContentLength := 0;
  finally
    FSessions.Release(LSessionId);
  end;
end;

procedure TDAIBrokerHTTP.TListener.HandleCommand(AContext: TIdContext; ARequestInfo: TIdHTTPRequestInfo; AResponseInfo: TIdHTTPResponseInfo);
var
  LHTTPStatus: Integer;
  LPeerPid: Cardinal;
  LDefaultIDE: string;
  LGeneration: UInt64;
  LDispatch: TDAIBrokerRequest;
  LHealth: TJSONObject;
  LMessage: TJSONObject;
  LMeta: TJSONObject;
  LMethod: string;
  LModern: Boolean;
  LParams: TJSONObject;
  LProtocolHeader: string;
  LProtocolVersion: string;
  LOrigin: string;
  LResponseJson: TJSONObject;
  LSessionId: string;
  LSession: TDAIMCPSession;
  LSessionFound: Boolean;
  LText: string;
  LValue: TJSONValue;
begin
  AResponseInfo.ContentType := 'application/json';
  AResponseInfo.CharSet := 'utf-8';
  AResponseInfo.CustomHeaders.Values['Cache-Control'] := 'no-store';

  if not IsLoopbackAddress(AContext.Binding.PeerIP) then
  begin
    AResponseInfo.ResponseNo := 403;
    AResponseInfo.ContentText := ErrorJson('DAI akzeptiert ausschließlich lokale Verbindungen.');
    Exit;
  end;

  if not TryFindIPv4PeerProcess(NativeUInt(AContext.Binding.Handle), LPeerPid) or not DAIProcessSharesBrokerLogon(LPeerPid) then
  begin
    AResponseInfo.ResponseNo := 403;
    AResponseInfo.ContentText := ErrorJson('Die HTTP-Verbindung gehört nicht zur Windows-Anmeldung des DAI-Brokers.');
    Exit;
  end;

  LOrigin := ARequestInfo.RawHeaders.Values['Origin'];
  if not IsAllowedOrigin(LOrigin) then
  begin
    AResponseInfo.ResponseNo := 403;
    AResponseInfo.ContentText := ErrorJson('Der HTTP-Origin ist nicht zugelassen.');
    Exit;
  end;

  if SameText(ARequestInfo.Document, '/health') and SameText(ARequestInfo.Command, 'GET') then
  begin
    LHealth := TJSONObject.Create;
    try
      LHealth.AddPair('name', CDAIName);
      LHealth.AddPair('version', CDAIVersion);
      LHealth.AddPair('active', TJSONBool.Create(Active));
      AResponseInfo.ResponseNo := 200;
      AResponseInfo.ContentText := LHealth.ToJSON;
    finally
      LHealth.Free;
    end;
    Exit;
  end;

  if not SameText(ARequestInfo.Document, CDAIMcpPath) then
  begin
    AResponseInfo.ResponseNo := 404;
    AResponseInfo.ContentText := ErrorJson('Unbekannter Endpunkt.');
    Exit;
  end;

  if not Authorize(ARequestInfo, LDefaultIDE, LGeneration) then
  begin
    AResponseInfo.ResponseNo := 401;
    AResponseInfo.CustomHeaders.Values['WWW-Authenticate'] := 'Bearer realm="DAI"';
    AResponseInfo.ContentText := ErrorJson('Ungültige oder fehlende Autorisierung.');
    Exit;
  end;

  if SameText(ARequestInfo.Command, 'DELETE') then
  begin
    HandleDeleteSession(ARequestInfo, AResponseInfo);
    Exit;
  end;

  if not SameText(ARequestInfo.Command, 'POST') then
  begin
    AResponseInfo.ResponseNo := 405;
    AResponseInfo.CustomHeaders.Values['Allow'] := 'POST, DELETE';
    AResponseInfo.ContentText := ErrorJson('Für den MCP-Endpunkt sind POST und klassisches Session-DELETE erlaubt.');
    Exit;
  end;

  LSessionFound := False;
  try
    LText := ReadRequestBody(ARequestInfo);
    LValue := TJSONObject.ParseJSONValue(LText);
    try
      if not (LValue is TJSONObject) then
      begin
        AResponseInfo.ResponseNo := 400;
        AResponseInfo.ContentText := ErrorJson('Der Request-Body muss ein JSON-Objekt sein.', -32700);
        Exit;
      end;

      LMessage := TJSONObject(LValue);
      LMethod := DAIBrokerJsonString(LMessage, 'method');
      LParams := DAIBrokerJsonObject(LMessage, 'params');
      LMeta := DAIBrokerJsonObject(LParams, '_meta');
      LProtocolVersion := DAIBrokerJsonString(LMeta, 'io.modelcontextprotocol/protocolVersion');
      LProtocolHeader := ARequestInfo.RawHeaders.Values['MCP-Protocol-Version'];
      if ((LProtocolVersion <> '') and (LProtocolVersion <> '2026-07-28') and (LProtocolVersion <> '2025-11-25') and
          (LProtocolVersion <> '2025-06-18')) or
         ((LProtocolHeader <> '') and (LProtocolHeader <> '2026-07-28') and (LProtocolHeader <> '2025-11-25') and
          (LProtocolHeader <> '2025-06-18')) then
      begin
        AResponseInfo.ResponseNo := 400;
        if LProtocolVersion = '' then
          LProtocolVersion := LProtocolHeader;
        AResponseInfo.ContentText := UnsupportedVersionJson(LMessage.GetValue('id'), LProtocolVersion);
        Exit;
      end;
      LModern := (LProtocolVersion = '2026-07-28') or (LProtocolHeader = '2026-07-28') or (LMethod = 'server/discover');
      LSessionId := '';
      LSession := Default(TDAIMCPSession);
      if LModern then
      begin
        if (LProtocolHeader <> '2026-07-28') or (LProtocolVersion <> LProtocolHeader) or
           (ARequestInfo.RawHeaders.Values['Mcp-Method'] <> LMethod) or
           ((LMethod = 'tools/call') and (ARequestInfo.RawHeaders.Values['Mcp-Name'] <> DAIBrokerJsonString(LParams, 'name'))) then
        begin
          AResponseInfo.ResponseNo := 400;
          AResponseInfo.ContentText := ErrorJson('Fehlende oder abweichende moderne MCP-HTTP-Header.', -32020, LMessage.GetValue('id'));
          Exit;
        end;
        // Modern requests are stateless: do not accept or emit transport session IDs.
      end
      else
      begin
        LSessionId := Trim(ARequestInfo.RawHeaders.Values['Mcp-Session-Id']);
        if LMethod = 'initialize' then
        begin
          if LSessionId <> '' then
          begin
            AResponseInfo.ResponseNo := 400;
            AResponseInfo.ContentText := ErrorJson('initialize muss ohne Mcp-Session-Id gesendet werden.', -32600, LMessage.GetValue('id'));
            Exit;
          end;
          LSessionId := Copy(DAIBrokerSessionId, 2, 36);
          LSession.ClientName := DAIBrokerJsonString(DAIBrokerJsonObject(LParams, 'clientInfo'), 'name');
        end
        else
        begin
          LSessionFound := FSessions.TryAcquire(LSessionId, LSession);
          if not LSessionFound then
          begin
            if LSessionId = '' then
              AResponseInfo.ResponseNo := 400
            else
              AResponseInfo.ResponseNo := 404;
            AResponseInfo.ContentText := ErrorJson('MCP-Sitzung fehlt oder ist abgelaufen. initialize erneut senden.', -32600, LMessage.GetValue('id'));
            Exit;
          end;
          if (LProtocolHeader <> '') and (LProtocolHeader <> LSession.ProtocolVersion) then
          begin
            AResponseInfo.ResponseNo := 400;
            AResponseInfo.ContentText := ErrorJson('MCP-Protocol-Version stimmt nicht mit der initialisierten Sitzung überein.', -32600,
              LMessage.GetValue('id'));
            Exit;
          end;
        end;
      end;
      LDispatch :=
        function(const AEnvelope: TJSONObject): TJSONObject
        var
          LOperation: string;
        begin
          LOperation := DAIBrokerJsonString(AEnvelope, 'op');
          if (LDefaultIDE <> '') and ((LOperation = 'call') or (LOperation = 'catalog') or (LOperation = 'launch')) and
            not Assigned(AEnvelope.GetValue('ide')) then
            AEnvelope.AddPair('ide', TJSONObject.ParseJSONValue(LDefaultIDE));
          Result := FDispatch(AEnvelope, LPeerPid);
        end;
      LResponseJson := TDAIBrokerMCP.HandleMessage(LMessage, LSessionId, LSession.ClientName, LDispatch, LHTTPStatus);
      try
        if not LModern then
        begin
          if (LMethod = 'initialize') and Assigned(LResponseJson) and Assigned(LResponseJson.GetValue('result')) then
          begin
            LSession.ProtocolVersion := DAIBrokerJsonString(DAIBrokerJsonObject(LResponseJson, 'result'), 'protocolVersion');
            if not CreateSession(LSessionId, LSession, LGeneration) then
            begin
              AResponseInfo.ResponseNo := 503;
              AResponseInfo.CustomHeaders.Values['Retry-After'] := '60';
              AResponseInfo.ContentText := ErrorJson('Das Limit aktiver MCP-Sitzungen ist erreicht. Später erneut initialisieren.', -32000,
                LMessage.GetValue('id'));
              Exit;
            end;
          end;
          if (LMethod <> 'initialize') or (LSession.ProtocolVersion <> '') then
            AResponseInfo.CustomHeaders.Values['Mcp-Session-Id'] := LSessionId;
        end;
        AResponseInfo.ResponseNo := LHTTPStatus;
        if Assigned(LResponseJson) then
          AResponseInfo.ContentText := LResponseJson.ToJSON
        else
        begin
          AResponseInfo.ContentText := '';
          // Indy otherwise replaces an empty 202 response with an HTML status page.
          AResponseInfo.ContentLength := 0;
        end;
      finally
        LResponseJson.Free;
      end;
    finally
      if LSessionFound then
        FSessions.Release(LSessionId);
      LValue.Free;
    end;
  except
    on E: Exception do
    begin
      AResponseInfo.ResponseNo := 500;
      AResponseInfo.ContentText := ErrorJson('Die MCP-HTTP-Anfrage konnte nicht verarbeitet werden.');
    end;
  end;
end;

constructor TDAIBrokerHTTP.Create(ADispatch: TDAIBrokerHTTPDispatch);
begin
  inherited Create;
  if not Assigned(ADispatch) then
    raise EArgumentNilException.Create('ADispatch');
  FDispatch := ADispatch;
  FLock := TObject.Create;
  FListeners := TObjectDictionary<Integer, TListener>.Create([doOwnsValues]);
  FDraining := TObjectList<TListener>.Create;
end;

destructor TDAIBrokerHTTP.Destroy;
begin
  FListeners.Free;
  FDraining.Free;
  FLock.Free;
  inherited;
end;

procedure TDAIBrokerHTTP.Retire(AListener: TListener);
var
  I: Integer;
  LInactive: TObjectList<TListener>;
begin
  try
    // Close the listening socket while established requests can finish with their admitted credentials.
    AListener.StopListening;
  finally
    LInactive := TObjectList<TListener>.Create;
    try
      System.TMonitor.Enter(FLock);
      try
        FDraining.Add(AListener);
        for I := FDraining.Count - 1 downto 0 do
          if FDraining[I].Idle then
            LInactive.Add(FDraining.Extract(FDraining[I]));
      finally
        System.TMonitor.Exit(FLock);
      end;
    finally
      LInactive.Free;
    end;
  end;
end;

function TDAIBrokerHTTP.Start(const ABind: string; APort: Integer; const AToken: string; AIfMissing: Boolean; out AError: string;
  const ADefaultIDE: TJSONObject; const AOwner: string; const ACanRestore: TDAIBrokerHTTPRestoreCheck): Boolean;
var
  LListener, LRetired: TListener;
  LDefaultIDE, LToken, LPortOwner: string;
  LOwner: TDAITCPListenerOwner;
  LEntry: TPair<Integer, TListener>;
  LPreviousPort: Integer;
begin
  Result := False;
  if not ValidateConfiguration(ABind, APort, AToken, AError) then
    Exit;
  LToken := Trim(AToken);
  if Assigned(ADefaultIDE) then
    LDefaultIDE := ADefaultIDE.ToJSON;
  LRetired := nil;
  System.TMonitor.Enter(FLock);
  try
    // Recheck the persisted opt-in under the same lock used to remove a listener.
    if AIfMissing and Assigned(ACanRestore) then
      if not ACanRestore() then
      begin
        AError := 'Der HTTP-Endpunkt ist in den DAI-Einstellungen deaktiviert.';
        Exit(False);
      end;
    if FListeners.TryGetValue(APort, LListener) then
    begin
      if SameStr(LListener.OwnerKey, AOwner) then
      begin
        if AIfMissing then
        begin
          if LListener.Matches(LToken, LDefaultIDE) then
            Exit(True);
          AError := Format('Für den DAI-HTTP-Port %d ist bereits eine andere Konfiguration aktiv.', [APort]);
          Exit(False);
        end;
        LListener.Configure(LToken, LDefaultIDE);
        Exit(True);
      end;
      if LListener.Matches(LToken, LDefaultIDE) then
        Exit(True);
      AError := Format('Der HTTP-Port %d ist bereits für einen anderen DAI-Zugriff konfiguriert.', [APort]);
      Exit(False);
    end;

    LPreviousPort := 0;
    if AOwner <> '' then
      for LEntry in FListeners do
        if SameStr(LEntry.Value.OwnerKey, AOwner) then
        begin
          if AIfMissing then
          begin
            AError := Format('Für diesen DAI-Zugriff ist bereits der HTTP-Port %d konfiguriert.', [LEntry.Key]);
            Exit(False);
          end;
          LPreviousPort := LEntry.Key;
          Break;
        end;

    LListener := nil;
    try
      LListener := TListener.Create(FDispatch, APort, LToken, LDefaultIDE, AOwner);
      LListener.Active := True;
      FListeners.Add(APort, LListener);
      LListener := nil;
      Result := True;
    except
      on E: Exception do
      begin
        LPortOwner := '';
        if TDAITCPListener.TryFindIPv4Owner(APort, LOwner) then
          LPortOwner := ' ' + TDAITCPListener.DescribeIPv4Owner(APort);
        AError := Format('Der DAI-Broker konnte HTTP auf %s:%d nicht starten. %s%s', [ABind, APort, E.Message, LPortOwner]);
      end;
    end;
    LListener.Free;

    if Result and (LPreviousPort <> 0) then
    begin
      LRetired := FListeners.ExtractPair(LPreviousPort).Value;
      LRetired.Invalidate;
    end;
  finally
    System.TMonitor.Exit(FLock);
    if Assigned(LRetired) then
      Retire(LRetired);
  end;
end;

function TDAIBrokerHTTP.Stop(const AOwner: string; out AError: string): Boolean;
var
  LEntry: TPair<Integer, TListener>;
  LPort: Integer;
  LRetired: TListener;
begin
  AError := '';
  if AOwner = '' then
  begin
    AError := 'Nur registrierte DAI-HTTP-Endpunkte können so beendet werden.';
    Exit(False);
  end;

  LPort := 0;
  LRetired := nil;
  System.TMonitor.Enter(FLock);
  try
    for LEntry in FListeners do
      if SameStr(LEntry.Value.OwnerKey, AOwner) then
      begin
        LPort := LEntry.Key;
        Break;
      end;
    if LPort <> 0 then
    begin
      LRetired := FListeners.ExtractPair(LPort).Value;
      LRetired.Invalidate;
    end;
  finally
    System.TMonitor.Exit(FLock);
  end;

  if Assigned(LRetired) then
    try
      Retire(LRetired);
    except
      on E: Exception do
      begin
        AError := Format('Der DAI-HTTP-Port %d konnte nicht vollständig beendet werden.', [LPort]);
        Exit(False);
      end;
    end;
  Result := True;
end;

end.
