unit h5u.DAI.Broker.MCP;

interface

uses
  System.JSON;

type
  TDAIBrokerRequest = reference to function(const ARequest: TJSONObject): TJSONObject;

  TDAIBrokerMCP = class sealed
  public
    class function HandleMessage(const AMessage: TJSONObject; const ASessionId, AClientName: string;
      const ADispatch: TDAIBrokerRequest; out AHTTPStatus: Integer): TJSONObject; static;
  end;

function DAIBrokerSessionId: string;
function DAIBrokerJsonObject(const AObject: TJSONObject; const AName: string): TJSONObject;
function DAIBrokerJsonString(const AObject: TJSONObject; const AName: string): string;
function DAIBrokerJsonError(const AId: TJSONValue; const ACode: Integer; const AMessage: string): TJSONObject;

implementation

uses
  System.Classes,
  System.SysUtils,
  h5u.DAI.Consts,
  h5u.DAI.MCP.Catalog;

const
  CIdeSelector = '{"type":"object","properties":{' +
    '"instance_id":{"type":"string"},"bds_path":{"type":"string"},"registry_key":{"type":"string"},' +
    '"architecture":{"type":"string","enum":["Win32","Win64"]},"pid":{"type":"integer","minimum":1}},"additionalProperties":false}';

const
  CLaunchSelector = '{"type":"object","properties":{"bds_path":{"type":"string"},"registry_key":{"type":"string"}},' +
    '"required":["bds_path","registry_key"],"additionalProperties":false}';

function DAIBrokerSessionId: string;
var
  LId: TGUID;
begin
  if CreateGUID(LId) <> 0 then
    raise EInvalidOperation.Create('Die DAI-Sitzungskennung konnte nicht erzeugt werden.');
  Result := GUIDToString(LId).ToLower;
end;

function DAIBrokerJsonObject(const AObject: TJSONObject; const AName: string): TJSONObject;
begin
  Result := nil;
  if Assigned(AObject) and (AObject.GetValue(AName) is TJSONObject) then
    Result := TJSONObject(AObject.GetValue(AName));
end;

function DAIBrokerJsonString(const AObject: TJSONObject; const AName: string): string;
begin
  Result := '';
  if Assigned(AObject) and (AObject.GetValue(AName) is TJSONString) then
    Result := AObject.GetValue(AName).Value;
end;

function CloneJsonValue(const AValue: TJSONValue): TJSONValue;
begin
  if not Assigned(AValue) then
    Exit(TJSONNull.Create);
  Result := TJSONObject.ParseJSONValue(AValue.ToJSON);
end;

function JsonRpcResponse(const AId: TJSONValue; const AResult: TJSONValue): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('jsonrpc', '2.0');
  Result.AddPair('id', CloneJsonValue(AId));
  Result.AddPair('result', AResult);
end;

function DAIBrokerJsonError(const AId: TJSONValue; const ACode: Integer; const AMessage: string): TJSONObject;
var
  LError: TJSONObject;
begin
  LError := TJSONObject.Create.AddPair('code', TJSONNumber.Create(ACode)).AddPair('message', AMessage);
  Result := TJSONObject.Create.AddPair('jsonrpc', '2.0');
  if Assigned(AId) then
    Result.AddPair('id', CloneJsonValue(AId))
  else
    Result.AddPair('id', TJSONNull.Create);
  Result.AddPair('error', LError);
end;

function BuildServerMeta: TJSONObject;
var
  LServerInfo: TJSONObject;
begin
  LServerInfo := TJSONObject.Create;
  LServerInfo.AddPair('name', CDAIName);
  LServerInfo.AddPair('version', CDAIVersion);

  Result := TJSONObject.Create;
  Result.AddPair('io.modelcontextprotocol/serverInfo', LServerInfo);
end;

function BuildTextContent(const AText: string): TJSONArray;
var
  LTextItem: TJSONObject;
begin
  LTextItem := TJSONObject.Create;
  LTextItem.AddPair('type', 'text');
  LTextItem.AddPair('text', AText);

  Result := TJSONArray.Create;
  Result.AddElement(LTextItem);
end;

function BuildToolResult(const AResult: TJSONObject; const AModern: Boolean): TJSONObject;
begin
  Result := TJSONObject.Create;
  if AModern then
  begin
    Result.AddPair('resultType', 'complete');
    Result.AddPair('_meta', BuildServerMeta);
  end;
  Result.AddPair('content', BuildTextContent(AResult.ToJSON));
  Result.AddPair('structuredContent', CloneJsonValue(AResult));
  Result.AddPair('isError', TJSONBool.Create(False));
end;

function BuildToolErrorResult(const AMessage: string; const AModern: Boolean): TJSONObject;
begin
  Result := TJSONObject.Create;
  if AModern then
  begin
    Result.AddPair('resultType', 'complete');
    Result.AddPair('_meta', BuildServerMeta);
  end;
  Result.AddPair('content', BuildTextContent(AMessage));
  Result.AddPair('isError', TJSONBool.Create(True));
end;

function IsModernRequest(const AMessage: TJSONObject): Boolean;
var
  LMeta: TJSONObject;
  LParams: TJSONObject;
begin
  Result := False;
  LParams := AMessage.GetValue<TJSONObject>('params', nil);
  if not Assigned(LParams) then
    Exit;
  LMeta := LParams.GetValue<TJSONObject>('_meta', nil);
  if Assigned(LMeta) then
    Result := (LMeta.GetValue('io.modelcontextprotocol/protocolVersion') is TJSONString) and
      (LMeta.GetValue('io.modelcontextprotocol/protocolVersion').Value = '2026-07-28');
end;

function BuildInitializationResult(const ARequestedVersion: string): TJSONObject;
var
  LCapabilities: TJSONObject;
  LProtocolVersion: string;
  LServerInfo: TJSONObject;
  LTools: TJSONObject;
begin
  if SameText(ARequestedVersion, '2025-06-18') then
    LProtocolVersion := '2025-06-18'
  else
    LProtocolVersion := '2025-11-25';

  LTools := TJSONObject.Create;
  LTools.AddPair('listChanged', TJSONBool.Create(False));
  LCapabilities := TJSONObject.Create;
  LCapabilities.AddPair('tools', LTools);
  LServerInfo := TJSONObject.Create;
  LServerInfo.AddPair('name', CDAIName);
  LServerInfo.AddPair('version', CDAIVersion);

  Result := TJSONObject.Create;
  Result.AddPair('protocolVersion', LProtocolVersion);
  Result.AddPair('capabilities', LCapabilities);
  Result.AddPair('serverInfo', LServerInfo);
  Result.AddPair('instructions', TDAIMCPCatalog.ServerInstructions + ' DAI-Broker: Mit dai_instances_list verfügbare IDEs ermitteln. ' +
    'Bei mehreren Instanzen das Werkzeugargument ide ausdrücklich setzen. Für zustandsgebundene Folgeaufrufe dieselbe instance_id verwenden.');
end;

function BuildDiscoveryResult: TJSONObject;
var
  LCapabilities: TJSONObject;
  LTools: TJSONObject;
  LVersions: TJSONArray;
begin
  LTools := TJSONObject.Create;
  LTools.AddPair('listChanged', TJSONBool.Create(False));
  LCapabilities := TJSONObject.Create;
  LCapabilities.AddPair('tools', LTools);

  LVersions := TJSONArray.Create;
  LVersions.Add('2026-07-28');
  LVersions.Add('2025-11-25');
  LVersions.Add('2025-06-18');

  Result := TJSONObject.Create;
  Result.AddPair('resultType', 'complete');
  Result.AddPair('_meta', BuildServerMeta);
  Result.AddPair('supportedVersions', LVersions);
  Result.AddPair('ttlMs', TJSONNumber.Create(0));
  Result.AddPair('cacheScope', 'private');
  Result.AddPair('capabilities', LCapabilities);
  Result.AddPair('instructions', TDAIMCPCatalog.ServerInstructions + ' DAI-Broker: Mit dai_instances_list verfügbare IDEs ermitteln. ' +
    'Bei mehreren Instanzen das Werkzeugargument ide ausdrücklich setzen. Für zustandsgebundene Folgeaufrufe dieselbe instance_id verwenden.');
end;

procedure AddBrokerTool(const ATools: TJSONArray; const AName, ADescription: string; const ASelector: Boolean);
var
  LTool: TJSONObject;
  LSchema: TJSONValue;
begin
  if ASelector then
    LSchema := TJSONObject.ParseJSONValue('{"type":"object","properties":{"ide":' + CIdeSelector + '},"additionalProperties":false}')
  else
    LSchema := TJSONObject.ParseJSONValue('{"type":"object","properties":{},"additionalProperties":false}');
  LTool := TJSONObject.Create.AddPair('name', AName).AddPair('description', ADescription).AddPair('inputSchema', LSchema);
  LTool.AddPair('annotations', TJSONObject.Create.AddPair('readOnlyHint', TJSONBool.Create(True)));
  ATools.AddElement(LTool);
end;

function ReadTargetCatalog(const ADispatch: TDAIBrokerRequest): TJSONArray;
var
  LRequest, LResponse: TJSONObject;
  LTools: TJSONValue;
begin
  Result := nil;
  LRequest := TJSONObject.Create.AddPair('op', 'catalog');
  LResponse := nil;
  try
    try
      LResponse := ADispatch(LRequest);
      if not Assigned(LResponse) then
        Exit;
      LTools := LResponse.GetValue('tools');
      if LTools is TJSONArray then
        Result := LTools.Clone as TJSONArray;
    except
      // The bundled catalog keeps tools/list usable without an IDE or broker.
    end;
  finally
    LResponse.Free;
    LRequest.Free;
  end;
end;

function BrokerTools(const ADispatch: TDAIBrokerRequest): TJSONArray;
var
  LItem: TJSONValue;
  LProperties, LLaunch: TJSONObject;
  LLaunchSchema: TJSONValue;
begin
  Result := ReadTargetCatalog(ADispatch);
  if not Assigned(Result) then
    Result := TDAIMCPCatalog.ListTools;
  try
    for LItem in Result do
    begin
      LProperties := DAIBrokerJsonObject(DAIBrokerJsonObject(LItem as TJSONObject, 'inputSchema'), 'properties');
      if not Assigned(LProperties) then
      begin
        LProperties := TJSONObject.Create;
        DAIBrokerJsonObject(LItem as TJSONObject, 'inputSchema').AddPair('properties', LProperties);
      end;
      LProperties.AddPair('ide', TJSONObject.ParseJSONValue(CIdeSelector));
    end;
    AddBrokerTool(Result, 'dai_instances_list', 'Listet die mit dem DAI-Broker verbundenen Delphi-Instanzen dieser Windows-Anmeldung.', False);
    AddBrokerTool(Result, 'dai_target_tools', 'Liest die letzte bestätigte Werkzeugliste für eine IDE-Installation und ihr Registry-Profil.', True);
    LLaunchSchema := TJSONObject.ParseJSONValue('{"type":"object","properties":{"ide":' + CLaunchSelector +
      ',"timeout_ms":{"type":"integer","minimum":0,"maximum":30000,"default":20000}},"additionalProperties":false}');
    LLaunch := TJSONObject.Create.AddPair('name', 'dai_ide_start').AddPair('inputSchema', LLaunchSchema);
    LLaunch.AddPair('description', 'Startet ein bereits beim Broker bestätigtes Delphi mit exakt passendem BDS-Pfad und Registry-Profil. ' +
      'Nur auf ausdrücklichen Auftrag und mit aktivierter Start-/Beendigungserlaubnis.');
    LLaunch.AddPair('annotations', TJSONObject.Create.AddPair('readOnlyHint', TJSONBool.Create(False)));
    Result.AddElement(LLaunch);
  except
    Result.Free;
    raise;
  end;
end;

function DispatchTool(const AMessage, AParams: TJSONObject; const AId: TJSONValue; const ASessionId, AClientName: string; AModern: Boolean;
  const ADispatch: TDAIBrokerRequest; out AHTTPStatus: Integer): TJSONObject;
var
  LArguments, LIde, LEnvelope, LForward, LReply, LResponse: TJSONObject;
  LName, LError: string;
  LValue: TJSONValue;
  LStatus: Integer;
begin
  AHTTPStatus := 200;
  LName := DAIBrokerJsonString(AParams, 'name');
  if LName = '' then
    Exit(DAIBrokerJsonError(AId, -32602, 'name muss ein nichtleerer String sein.'));
  LArguments := DAIBrokerJsonObject(AParams, 'arguments');
  if Assigned(AParams.GetValue('arguments')) and not Assigned(LArguments) then
    Exit(DAIBrokerJsonError(AId, -32602, 'arguments muss ein Objekt sein.'));
  LIde := DAIBrokerJsonObject(LArguments, 'ide');
  if Assigned(LArguments) and Assigned(LArguments.GetValue('ide')) and not Assigned(LIde) then
    Exit(DAIBrokerJsonError(AId, -32602, 'ide muss ein Objekt sein.'));
  LEnvelope := TJSONObject.Create;
  LResponse := nil;
  try
    if LName = 'dai_instances_list' then
      LEnvelope.AddPair('op', 'list')
    else if LName = 'dai_target_tools' then
      LEnvelope.AddPair('op', 'catalog')
    else if LName = 'dai_ide_start' then
    begin
      LEnvelope.AddPair('op', 'launch');
      if Assigned(LArguments) and Assigned(LArguments.GetValue('timeout_ms')) then
        LEnvelope.AddPair('timeout_ms', LArguments.GetValue('timeout_ms').Clone as TJSONValue);
    end
    else
    begin
      LEnvelope.AddPair('op', 'call');
      LForward := AMessage.Clone as TJSONObject;
      LEnvelope.AddPair('message', LForward);
      LArguments := DAIBrokerJsonObject(DAIBrokerJsonObject(LForward, 'params'), 'arguments');
      if Assigned(LArguments) then
        LArguments.RemovePair('ide').Free;
      LEnvelope.AddPair('session_id', ASessionId);
      LEnvelope.AddPair('client_name', AClientName);
    end;
    if Assigned(LIde) then
      LEnvelope.AddPair('ide', LIde.Clone as TJSONObject);
    try
      LResponse := ADispatch(LEnvelope);
      if not Assigned(LResponse) then
        Exit(JsonRpcResponse(AId, BuildToolErrorResult('Der DAI-Broker ist nicht erreichbar.', AModern)));
      LValue := LResponse.GetValue('ok');
      if not ((LValue is TJSONBool) and TJSONBool(LValue).AsBoolean) then
      begin
        LError := DAIBrokerJsonString(LResponse, 'error');
        if LError = '' then
          LError := 'Der DAI-Broker hat den Aufruf abgewiesen.';
        Exit(JsonRpcResponse(AId, BuildToolErrorResult(LError, AModern)));
      end;
      if (LName = 'dai_instances_list') or (LName = 'dai_target_tools') or (LName = 'dai_ide_start') then
        Exit(JsonRpcResponse(AId, BuildToolResult(LResponse, AModern)));
      LReply := DAIBrokerJsonObject(LResponse, 'reply');
      if not Assigned(LReply) or not Assigned(LReply.GetValue('id')) or (LReply.GetValue('id').ToJSON <> AId.ToJSON) then
        Exit(JsonRpcResponse(AId, BuildToolErrorResult('Die IDE hat keine passende Antwort geliefert. Ausführung vor Wiederholung prüfen.', AModern)));
      LValue := LResponse.GetValue('http_status');
      if (LValue is TJSONNumber) and TryStrToInt(LValue.Value, LStatus) and (LStatus >= 200) and (LStatus <= 599) then
        AHTTPStatus := LStatus;
      Result := LReply.Clone as TJSONObject;
    except
      on E: Exception do
        Result := JsonRpcResponse(AId, BuildToolErrorResult('Die Verbindung wurde unterbrochen. Den Zustand vor einer Wiederholung prüfen.', AModern));
    end;
  finally
    LResponse.Free;
    LEnvelope.Free;
  end;
end;

class function TDAIBrokerMCP.HandleMessage(const AMessage: TJSONObject; const ASessionId, AClientName: string;
  const ADispatch: TDAIBrokerRequest; out AHTTPStatus: Integer): TJSONObject;
var
  LCreatedParams, LModern: Boolean;
  LId, LValue: TJSONValue;
  LMeta, LParams, LResult: TJSONObject;
  LMethod, LVersion: string;
  LNumericId: Int64;
begin
  AHTTPStatus := 200;
  LId := AMessage.GetValue('id');
  LValue := AMessage.GetValue('method');
  if not (AMessage.GetValue('jsonrpc') is TJSONString) or not (LValue is TJSONString) then
  begin
    AHTTPStatus := 400;
    Exit(DAIBrokerJsonError(nil, -32600, 'Ungültige JSON-RPC-2.0-Anfrage.'));
  end;
  LMethod := AMessage.GetValue<string>('method', '');
  LValue := AMessage.GetValue('params');
  if Assigned(LValue) and not (LValue is TJSONObject) then
  begin
    AHTTPStatus := 400;
    Exit(DAIBrokerJsonError(LId, -32602, 'params muss ein Objekt sein.'));
  end;
  LParams := AMessage.GetValue<TJSONObject>('params', nil);

  if (AMessage.GetValue<string>('jsonrpc', '') <> '2.0') or (LMethod = '') or
     (Assigned(LId) and not ((LId is TJSONString) or (LId is TJSONNumber))) or
     ((LId is TJSONNumber) and not TryStrToInt64(LId.Value, LNumericId)) then
  begin
    AHTTPStatus := 400;
    Exit(DAIBrokerJsonError(LId, -32600, 'Ungültige JSON-RPC-2.0-Anfrage.'));
  end;

  // Notifications must never execute an RPC or return a JSON-RPC response.
  if not Assigned(LId) then
  begin
    AHTTPStatus := 202;
    Exit(nil);
  end;
  LMeta := nil;
  if Assigned(LParams) then
  begin
    LValue := LParams.GetValue('_meta');
    if Assigned(LValue) and not (LValue is TJSONObject) then
    begin
      AHTTPStatus := 400;
      Exit(DAIBrokerJsonError(LId, -32602, '_meta muss ein Objekt sein.'));
    end;
    LMeta := LParams.GetValue<TJSONObject>('_meta', nil);
  end;
  LModern := IsModernRequest(AMessage);
  if LModern then
  begin
    if not (LMeta.GetValue('io.modelcontextprotocol/clientCapabilities') is TJSONObject) then
    begin
      AHTTPStatus := 400;
      Exit(DAIBrokerJsonError(LId, -32602, 'Moderne MCP-Anfragen benötigen clientCapabilities in _meta.'));
    end;
  end;

  LVersion := DAIBrokerJsonString(LMeta, 'io.modelcontextprotocol/protocolVersion');
  if (LVersion <> '') and (LVersion <> '2026-07-28') and (LVersion <> '2025-11-25') and (LVersion <> '2025-06-18') then
  begin
    AHTTPStatus := 400;
    Exit(DAIBrokerJsonError(LId, -32022, 'Nicht unterstützte MCP-Protokollversion.'));
  end;

  if (LMethod = 'initialize') then
  begin
    if LModern then
    begin
      AHTTPStatus := 404;
      Exit(DAIBrokerJsonError(LId, -32601, 'initialize gehört zu den MCP-Versionen vor 2026-07-28.'));
    end;
    LCreatedParams := not Assigned(LParams);
    if LCreatedParams then
      LParams := TJSONObject.Create;
    try
      if Assigned(LParams.GetValue('protocolVersion')) and not (LParams.GetValue('protocolVersion') is TJSONString) then
      begin
        AHTTPStatus := 400;
        Exit(DAIBrokerJsonError(LId, -32602, 'protocolVersion muss ein String sein.'));
      end;
      Exit(JsonRpcResponse(LId, BuildInitializationResult(LParams.GetValue<string>('protocolVersion', '2025-06-18'))));
    finally
      if LCreatedParams then
        LParams.Free;
    end;
  end;

  if (LMethod = 'server/discover') then
    Exit(JsonRpcResponse(LId, BuildDiscoveryResult));

  if (LMethod = 'ping') then
  begin
    LResult := TJSONObject.Create;
    if LModern then
    begin
      LResult.AddPair('resultType', 'complete');
      LResult.AddPair('_meta', BuildServerMeta);
    end;
    Exit(JsonRpcResponse(LId, LResult));
  end;

  if LMethod = 'tools/list' then
  begin
    LResult := TJSONObject.Create;
    if LModern then
    begin
      LResult.AddPair('resultType', 'complete');
      LResult.AddPair('_meta', BuildServerMeta);
      LResult.AddPair('ttlMs', TJSONNumber.Create(0));
      LResult.AddPair('cacheScope', 'private');
    end;
    LResult.AddPair('tools', BrokerTools(ADispatch));
    Exit(JsonRpcResponse(LId, LResult));
  end;

  if LMethod = 'tools/call' then
    Exit(DispatchTool(AMessage, LParams, LId, ASessionId, AClientName, LModern, ADispatch, AHTTPStatus));

  AHTTPStatus := 404;
  Result := DAIBrokerJsonError(LId, -32601, 'Unbekannte MCP-Methode.');
end;

end.
