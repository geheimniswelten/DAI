program TestProtocol;

{$APPTYPE CONSOLE}

// Compile with the isolated test stubs first on the unit search path.
// The real MCP.Server/MCP.Protocol units are exercised against loopback HTTP.

uses
  System.Classes,
  System.JSON,
  System.Net.HttpClient,
  System.Net.URLClient,
  System.SyncObjs,
  System.SysUtils,
  Winapi.Windows,
  IdHTTPServer,
  h5u.DAI.IDE.Control,
  h5u.DAI.MCP.Server,
  h5u.DAI.MCP.Sessions,
  h5u.DAI.MCP.Tools,
  h5u.DAI.Settings,
  h5u.DAI.Usage,
  h5u.DAI.OTA.Helpers;

const
  CModernMeta = '"_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28",' +
    '"io.modelcontextprotocol/clientCapabilities":{}}';

var
  Client: THTTPClient;
  Server: TDAIMCPServer;
  CheckCount: Integer;
  ClockTick: UInt64;
  SessionId: string;
  InstanceName: string;
  InstanceGuid: TGUID;
  Response: IHTTPResponse;

procedure Check(ACondition: Boolean; const ADescription: string);
begin
  Inc(CheckCount);
  if not ACondition then
    raise Exception.Create('FAIL: ' + ADescription);
end;

function Post(const ABody: string; const ASession: string = ''; const AVersion: string = ''; const AMethod: string = '';
  const AName: string = ''; const AOrigin: string = ''; const AAuthenticate: Boolean = True;
  AOverridePort: Integer = 0; const AOverrideToken: string = ''): IHTTPResponse;
var
  Body: TStringStream;
  Headers: TNetHeaders;
  Count: Integer;
  LPort: Integer;
  LToken: string;

  procedure AddHeader(const AKey, AValue: string);
  begin
    SetLength(Headers, Count + 1);
    Headers[Count] := TNameValuePair.Create(AKey, AValue);
    Inc(Count);
  end;

begin
  Count := 0;
  LPort := AOverridePort;
  if LPort = 0 then
    LPort := TDAISettings.Instance.Port;
  LToken := AOverrideToken;
  if LToken = '' then
    LToken := 'isolated-test-token';
  if AAuthenticate then
    AddHeader('Authorization', 'Bearer ' + LToken);
  AddHeader('Content-Type', 'application/json');
  AddHeader('Accept', 'application/json, text/event-stream');
  if ASession <> '' then
    AddHeader('Mcp-Session-Id', ASession);
  if AVersion <> '' then
    AddHeader('MCP-Protocol-Version', AVersion);
  if AMethod <> '' then
    AddHeader('Mcp-Method', AMethod);
  if AName <> '' then
    AddHeader('Mcp-Name', AName);
  if AOrigin <> '' then
    AddHeader('Origin', AOrigin);
  Body := TStringStream.Create(ABody, TEncoding.UTF8);
  try
    Result := Client.Post('http://127.0.0.1:' + IntToStr(LPort) + '/mcp', Body, nil, Headers);
  finally
    Body.Free;
  end;
end;

function DeleteSession(const ASession: string; const AVersion: string = ''; const AAuthenticate: Boolean = True;
  const AOrigin: string = ''): IHTTPResponse;
var
  Headers: TNetHeaders;
begin
  SetLength(Headers, 0);
  if ASession <> '' then
  begin
    SetLength(Headers, 1);
    Headers[0] := TNameValuePair.Create('Mcp-Session-Id', ASession);
  end;
  if AVersion <> '' then
  begin
    SetLength(Headers, Length(Headers) + 1);
    Headers[High(Headers)] := TNameValuePair.Create('MCP-Protocol-Version', AVersion);
  end;
  if AAuthenticate then
  begin
    SetLength(Headers, Length(Headers) + 1);
    Headers[High(Headers)] := TNameValuePair.Create('Authorization', 'Bearer isolated-test-token');
  end;
  if AOrigin <> '' then
  begin
    SetLength(Headers, Length(Headers) + 1);
    Headers[High(Headers)] := TNameValuePair.Create('Origin', AOrigin);
  end;
  Result := Client.Delete('http://127.0.0.1:' + IntToStr(TDAISettings.Instance.Port) + '/mcp', nil, Headers);
end;

function InitializeSession: IHTTPResponse;
begin
  Result := Post('{"jsonrpc":"2.0","id":"capacity","method":"initialize","params":' +
    '{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"CapacityTest","version":"1"}}}');
end;

procedure RunDeferredCloseChecks;
var
  LContent: string;
  LJson: TJSONValue;
  LUntil: UInt64;
begin
  TDAIIDEControl.Completed := 0;
  Response := Post('{"jsonrpc":"2.0","id":301,"method":"tools/call","params":{"name":"ide_window_control","arguments":{},' +
    CModernMeta + '}}', '', '2026-07-28', 'tools/call', 'ide_window_control');
  LContent := Response.ContentAsString;
  LJson := TJSONObject.ParseJSONValue(LContent);
  try
    Check((Response.StatusCode = 200) and (LJson is TJSONObject), 'deferred close receives one complete JSON response');
    Check(LJson.GetValue<Integer>('id') = 301, 'deferred close acknowledgement matches request');
    Check(Pos('ide_window_control', LContent) > 0, 'deferred close response contains tool result');
    Check(Response.HeaderValue['Content-Length'] = IntToStr(TEncoding.UTF8.GetByteCount(LContent)),
      'deferred close response is not duplicated or truncated');
  finally
    LJson.Free;
  end;
  LUntil := GetTickCount64 + 1000;
  while (TDAIIDEControl.Completed = 0) and (GetTickCount64 < LUntil) do
    Sleep(1);
  Check(TDAIIDEControl.Completed = 1, 'server completes deferred close exactly once after acknowledgement');
  Response := Post('{"jsonrpc":"2.0","id":302,"method":"tools/call","params":{"name":"file_write","arguments":{},' +
    CModernMeta + '}}', '', '2026-07-28', 'tools/call', 'file_write');
  Check(Pos('"isError":true', Response.ContentAsString) > 0, 'failed tool returns error result');
  Check(TDAIIDEControl.Completed = 1, 'failed tool does not complete prepared close');
  Response := Post('{"jsonrpc":"2.0","id":303,"method":"ping","params":{' + CModernMeta + '}}',
    '', '2026-07-28', 'ping');
  Check((Response.StatusCode = 200) and (TDAIIDEControl.Completed = 1), 'next request cannot inherit failed close');
end;

procedure WaitForNextAccessTick;
var
  LTick: UInt64;
begin
  LTick := TThread.GetTickCount64;
  while TThread.GetTickCount64 <= LTick do
    Sleep(1);
end;

procedure RunNoUIContextChecks;
var LBody: string; LCount: Integer; LTool: string;
begin
  TDAIOTA.FailOnProjectQuery := True;
  LCount := TDAIOTA.ProjectQueries;
  try
    for LTool in ['ide_windows_list', 'ide_dialog_inspect', 'ide_dialog_click', 'ide_dialog_close', 'ide_window_control', 'project_open'] do
    begin
      Response := Post('{"jsonrpc":"2.0","id":884,"method":"tools/call","params":{"name":"' + LTool + '","arguments":{},' +
        CModernMeta + '}}', '', '2026-07-28', 'tools/call', LTool);
      LBody := Response.ContentAsString(TEncoding.UTF8);
      Check(Response.StatusCode = 200, 'diagnostic/status request reaches the HTTP endpoint without the IDE context');
      Check(Pos('"isError":false', LBody) > 0, 'the tool remains reachable while a project-context lookup would fail: ' + LTool);
    end;
    Check(TDAIOTA.ProjectQueries = LCount, 'no project-independent request queried the IDE project');
    Response := Post('{"jsonrpc":"2.0","id":885,"method":"tools/call","params":{"name":"file_read","arguments":{},' +
      CModernMeta + '}}', '', '2026-07-28', 'tools/call', 'file_read');
    Check(Pos('Unexpected synchronous IDE project query', Response.ContentAsString(TEncoding.UTF8)) > 0,
      'project-scoped operations still require their live IDE context');
  finally TDAIOTA.FailOnProjectQuery := False; end;
end;

procedure RunAccessTrackingChecks;
var
  LTick: UInt64;
  LSession: string;
  LHeaders: TNetHeaders;
  LCalls: Integer;

  procedure CallTool(const AName: string; const AArguments: string = '{}');
  begin
    Response := Post('{"jsonrpc":"2.0","id":"access","method":"tools/call","params":{"name":"' + AName +
      '","arguments":' + AArguments + ',' + CModernMeta + '}}', '', '2026-07-28', 'tools/call', AName);
  end;

begin
  Check(Server.Stop and Server.Start, 'access checks begin with a fresh listener');
  LCalls := TDAIUsage.CallCount;
  Check(Server.LastMCPAccessTick = 0, 'a fresh listener has no content access');
  Response := Client.Get(Format('http://127.0.0.1:%d/health', [Server.Port]));
  Check((Response.StatusCode = 200) and (Server.LastMCPAccessTick = 0), 'health polling is quiet');
  LHeaders := [TNameValuePair.Create('Authorization', 'Bearer isolated-test-token')];
  Response := Client.Get(Format('http://127.0.0.1:%d/mcp', [Server.Port]), nil, LHeaders);
  Check((Response.StatusCode = 405) and (Server.LastMCPAccessTick = 0), 'unsupported MCP GET is quiet');
  Response := Post('{"jsonrpc":"2.0","id":"access","method":"ping","params":{' + CModernMeta + '}}',
    '', '2026-07-28', 'ping', '', '', False);
  Check((Response.StatusCode = 401) and (Server.LastMCPAccessTick = 0), 'unauthenticated POST is quiet');
  Response := Post('{"jsonrpc":"2.0","id":"access","method":"ping","params":{' + CModernMeta + '}}',
    '', '2026-07-28', 'ping', '', 'http://evil.example');
  Check((Response.StatusCode = 403) and (Server.LastMCPAccessTick = 0), 'rejected origin is quiet');
  Response := Post('not JSON');
  Check((Response.StatusCode = 400) and (Server.LastMCPAccessTick = 0), 'malformed JSON is quiet');
  Response := Post('{"jsonrpc":"2.0","id":"access","method":"ping"}', 'unknown-session');
  Check((Response.StatusCode = 404) and (Server.LastMCPAccessTick = 0), 'unknown session is quiet');
  Response := Post('{"jsonrpc":"2.0","id":"access","method":"ping","params":{' + CModernMeta + '}}',
    '', '2026-07-28', 'tools/list');
  Check((Response.StatusCode = 400) and (Server.LastMCPAccessTick = 0), 'mismatched transport header is quiet');
  Response := Post('{"jsonrpc":"2.0","id":"access","method":"tools/list","params":{' + CModernMeta + '}}',
    '', '2026-07-28', 'tools/list');
  Check((Response.StatusCode = 200) and (Server.LastMCPAccessTick = 0), 'tools/list does not show activity');
  Response := Post('{"jsonrpc":"2.0","method":"notifications/initialized","params":{' + CModernMeta + '}}',
    '', '2026-07-28', 'notifications/initialized');
  Check((Response.StatusCode = 202) and (Server.LastMCPAccessTick = 0), 'notifications do not show activity');
  Response := Post('{"jsonrpc":"2.0","id":"access","method":"ping","params":{' + CModernMeta + '}}',
    '', '2026-07-28', 'ping');
  Check((Response.StatusCode = 200) and (Server.LastMCPAccessTick = 0), 'ping does not show activity');
  Response := Post('{"jsonrpc":"2.0","id":"access","method":"server/discover","params":{' + CModernMeta + '}}',
    '', '2026-07-28', 'server/discover');
  Check((Response.StatusCode = 200) and (Server.LastMCPAccessTick = 0), 'discovery does not show activity');
  Check(TDAIUsage.CallCount = LCalls, 'housekeeping never increases tool counters');
  CallTool('unknown_tool');
  Check((Pos('"isError":true', Response.ContentAsString) > 0) and (TDAIUsage.CallCount = LCalls),
    'unknown tools do not create usage entries');
  Response := Post('{"jsonrpc":"2.0","id":"access","method":"tools/call","params":{"name":"file_read",' +
    '"arguments":[],' + CModernMeta + '}}', '', '2026-07-28', 'tools/call', 'file_read');
  Check((TDAIUsage.CallCount = LCalls) and (Server.LastMCPAccessTick = 0), 'invalid argument container is not counted');
  CallTool('ide_status');
  CallTool('projects_list');
  CallTool('open_files_list');
  CallTool('project_files_list');
  CallTool('directory_files_list');
  CallTool('project_context', '{"include_compiler_options":false}');
  Check((Response.StatusCode = 200) and (Server.LastMCPAccessTick = 0), 'orientation tools are quiet');
  Check(TDAIUsage.CallCount = LCalls + 6, 'orientation tools are each counted once');
  LCalls := TDAIUsage.CallCount;
  CallTool('FILE_READ');
  LTick := Server.LastMCPAccessTick;
  Check((Response.StatusCode = 200) and (LTick <> 0), 'file contents show activity');
  Check((TDAIUsage.CallCount = LCalls + 1) and (TDAIUsage.LastToolName = 'file_read'),
    'tool is counted once using the canonical name');
  Check(Server.Start and Server.Start(Server.Port, 'isolated-test-token'), 'active starts are idempotent');
  Check(Server.LastMCPAccessTick = LTick, 'idempotent start preserves activity');
  WaitForNextAccessTick;
  CallTool('ide_status');
  Check(Server.LastMCPAccessTick = LTick, 'status cannot extend earlier content activity');
  CallTool('directory_files_list', '{"content_query":"hello"}');
  Check(Server.LastMCPAccessTick > LTick, 'content-filtered file lists show activity');
  LTick := Server.LastMCPAccessTick;
  WaitForNextAccessTick;
  CallTool('project_context');
  Check(Server.LastMCPAccessTick > LTick, 'compiler option context shows activity');
  LTick := Server.LastMCPAccessTick;
  LCalls := TDAIUsage.CallCount;
  WaitForNextAccessTick;
  CallTool('file_write');
  Check((Response.StatusCode = 200) and (Pos('"isError":true', Response.ContentAsString) > 0) and
    (Server.LastMCPAccessTick > LTick) and (TDAIUsage.CallCount = LCalls + 1),
    'known failed tool attempt still counts once and shows activity');
  LTick := Server.LastMCPAccessTick;
  LCalls := TDAIUsage.CallCount;
  WaitForNextAccessTick;
  Response := DeleteSession('unknown-session');
  Check((Response.StatusCode = 404) and (Server.LastMCPAccessTick = LTick), 'rejected DELETE preserves activity');
  Response := InitializeSession;
  LSession := Response.HeaderValue['Mcp-Session-Id'];
  Check((Response.StatusCode = 200) and (LSession <> '') and (Server.LastMCPAccessTick = LTick), 'initialize is quiet');
  Response := DeleteSession(LSession);
  Check((Response.StatusCode = 204) and (Server.LastMCPAccessTick = LTick), 'successful DELETE is quiet');
  Check(TDAIUsage.CallCount = LCalls, 'initialize and DELETE do not increase tool counters');
  Check(Server.Stop and Server.Start, 'access listener restarts');
  Check(Server.LastMCPAccessTick = 0, 'a restarted listener clears previous activity');
end;

function CheckFileSafetyInstructions(const ABody, ASource: string): string;
var
  LJson: TJSONValue;
begin
  LJson := TJSONObject.ParseJSONValue(ABody);
  try
    Check(LJson is TJSONObject, ASource + ' returns a JSON object');
    Result := LJson.GetValue<string>('result.instructions', '');
    Check(Pos('ide_status, open_files_list und projects_list abgleichen', Result) > 0, ASource + ' requires complete IDE/project inventory');
    Check(Pos('Kein sichtbarer Editor-Tab bedeutet nicht ungeladen', Result) > 0, ASource + ' separates loaded files from visible tabs');
    Check(Pos('GROUPPROJ/BDSGROUP/BPG', Result) > 0, ASource + ' includes loaded project groups');
    Check(Pos('ihre DPROJ sowie DPR/DPK, auch ohne Editor-Tab', Result) > 0, ASource + ' includes loaded project metadata and sources');
    Check(Pos('PAS und DFM/FMX gemeinsam, in beide Richtungen', Result) > 0, ASource + ' protects paired form modules symmetrically');
    Check(Pos('nicht allein wegen ihrer Projektzugehörigkeit geladen', Result) > 0, ASource + ' does not mark every project member loaded');
    Check(Pos('DPR/DPK bei Bedarf mit file_open', Result) > 0, ASource + ' opens loaded project sources in the IDE');
    Check(Pos('ausschließlich über project_option_set/project_option_remove ändern, nicht per DPROJ-XML', Result) > 0,
      ASource + ' requires ToolsAPI project option changes');
    Check(Pos('Geladene Dateien niemals zusätzlich direkt auf dem Datenträger ändern', Result) > 0,
      ASource + ' prohibits a second external write to loaded files');
    Check(Pos('Fehlender Textpuffer, fehlende OTA-Operation oder unerreichbares DAI erlauben keinen Datenträger-Ausweichweg', Result) > 0,
      ASource + ' has no missing-operation or offline disk fallback');
    Check(Pos('nur bei nachweislich geschlossener Datei oder beendeten betroffenen IDEs', Result) > 0,
      ASource + ' requires evidence before an external write');
    Check(Pos('Bei unbekanntem Ladezustand erst klären und keine externe Schreibänderung ausführen', Result) > 0,
      ASource + ' protects unknown loaded state');
    Check(Pos('DAI offline bedeutet nicht IDE beendet', Result) > 0, ASource + ' distinguishes DAI reachability and IDE lifetime');
    Check(Pos('Benutzeränderungen nicht ungefragt speichern, verwerfen', Result) > 0, ASource + ' protects existing user buffers');
    Check(Pos('Ausweichweg bei unerreichbarem DAI', Result) = 0, ASource + ' removes the previous unsafe fallback advice');
  finally
    LJson.Free;
  end;
end;

procedure RunChecks;
var
  LInitializationInstructions: string;
begin
  Response := Post('{"jsonrpc":"2.0","id":1,"method":"initialize","params":' +
    '{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"IsolatedTest","version":"1"}}}');
  Check(Response.StatusCode = 200, 'legacy initialize');
  SessionId := Response.HeaderValue['Mcp-Session-Id'];
  Check(SessionId <> '', 'server-issued legacy session');
  Check(Pos('2025-06-18', Response.ContentAsString) > 0, 'legacy negotiated version');
  LInitializationInstructions := CheckFileSafetyInstructions(Response.ContentAsString, 'legacy initialize');

  Response := Post('{"jsonrpc":"2.0","method":"notifications/initialized","params":{}}', SessionId);
  Check((Response.StatusCode = 202) and (Response.ContentAsString = ''),
    'notification returns empty 202; status=' + IntToStr(Response.StatusCode) + '; body=' + Response.ContentAsString);
  Response := Post('{"jsonrpc":"2.0","id":101,"method":"tools/list"}', SessionId);
  Check((Response.StatusCode = 200) and (Pos('"tools"', Response.ContentAsString) > 0), 'legacy tools/list');
  Check((Pos('"ttlMs"', Response.ContentAsString) = 0) and (Pos('"cacheScope"', Response.ContentAsString) = 0),
    'legacy tools/list omits cache metadata');
  Response := Post('{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"file_read","arguments":{}}}', SessionId);
  Check((Response.StatusCode = 200) and (TDAIMCPTools.CallCount = 1), 'legacy tool executes once');
  Response := Post('{"jsonrpc":"2.0","method":"tools/call","params":{"name":"file_read","arguments":{}}}', SessionId);
  Check((Response.StatusCode = 202) and (TDAIMCPTools.CallCount = 1), 'tool notification cannot execute');
  Response := Post('{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"file_read","arguments":{},"_meta":{"threadId":"*"}}}', SessionId);
  Check((Response.StatusCode = 200) and (Pos('"thread":""', Response.ContentAsString) > 0), 'remote wildcard is not a chat identity');

  Response := Post('{"jsonrpc":"2.0","id":3,"method":"ping"}', 'not-issued-by-server');
  Check(Response.StatusCode = 404, 'reject unknown session');
  Response := Post('{"jsonrpc":"2.0","id":3,"method":"ping"}');
  Check(Response.StatusCode = 400, 'reject absent legacy session');
  Response := Post('{"jsonrpc":"2.0","id":null,"method":"ping"}', SessionId);
  Check(Response.StatusCode = 400, 'reject null id');
  Response := Post('{"jsonrpc":"2.0","id":1.5,"method":"ping"}', SessionId);
  Check(Response.StatusCode = 400, 'reject fractional id');
  Response := Post('{"jsonrpc":"2.0","id":3,"method":"ping","params":[]}', SessionId);
  Check(Response.StatusCode = 400, 'reject nonobject params');
  Response := Post('this is not JSON', SessionId);
  Check((Response.StatusCode = 400) and (Pos('-32700', Response.ContentAsString) > 0), 'parse error');

  Response := Post('{"jsonrpc":"2.0","id":4,"method":"ping","params":{' + CModernMeta + '}}', '', '2026-07-28', 'ping');
  Check(Response.StatusCode = 200, 'modern stateless ping');
  Check(Response.HeaderValue['Mcp-Session-Id'] = '', 'modern response has no session');
  Check(Pos('"resultType":"complete"', Response.ContentAsString) > 0, 'modern result type');
  Check((Pos('"ttlMs"', Response.ContentAsString) = 0) and (Pos('"cacheScope"', Response.ContentAsString) = 0),
    'modern ping omits cache metadata');
  Response := Post('{"jsonrpc":"2.0","id":5,"method":"server/discover","params":{' + CModernMeta + '}}', '', '2026-07-28', 'server/discover');
  Check((Response.StatusCode = 200) and (Pos('supportedVersions', Response.ContentAsString) > 0), 'modern discovery');
  Check((Pos('"ttlMs":0', Response.ContentAsString) > 0) and (Pos('"cacheScope":"private"', Response.ContentAsString) > 0),
    'modern discovery is private and not cached');
  Check(CheckFileSafetyInstructions(Response.ContentAsString, 'modern discovery') = LInitializationInstructions,
    'legacy initialize and modern discovery distribute the same complete file safety rules');
  Response := Post('{"jsonrpc":"2.0","id":102,"method":"tools/list","params":{' + CModernMeta + '}}', '', '2026-07-28', 'tools/list');
  Check((Response.StatusCode = 200) and (Pos('"tools"', Response.ContentAsString) > 0), 'modern tools/list');
  Check((Pos('"ttlMs":0', Response.ContentAsString) > 0) and (Pos('"cacheScope":"private"', Response.ContentAsString) > 0),
    'modern tools/list is private and not cached');
  Response := Post('{"jsonrpc":"2.0","id":6,"method":"tools/call","params":{"name":"file_read","arguments":{},' +
    CModernMeta + '}}', '', '2026-07-28', 'tools/call', 'file_read');
  Check((Response.StatusCode = 200) and (TDAIMCPTools.CallCount = 3), 'modern tool executes once');
  Check((Pos('"ttlMs"', Response.ContentAsString) = 0) and (Pos('"cacheScope"', Response.ContentAsString) = 0),
    'modern tool call omits cache metadata');
  Response := Post('{"jsonrpc":"2.0","id":7,"method":"ping","params":{' + CModernMeta + '}}', '', '2026-07-28', 'tools/list');
  Check((Response.StatusCode = 400) and (Pos('-32020', Response.ContentAsString) > 0), 'reject mismatched method header');
  Response := Post('{"jsonrpc":"2.0","id":7,"method":"ping","params":{' +
    '"_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28"}}}', '', '2026-07-28', 'ping');
  Check((Response.StatusCode = 400) and (Pos('-32602', Response.ContentAsString) > 0), 'require modern capabilities');
  Response := Post('{"jsonrpc":"2.0","id":8,"method":"ping"}', SessionId, '1900-01-01');
  Check((Response.StatusCode = 400) and (Pos('-32022', Response.ContentAsString) > 0), 'unsupported version');

  Response := Post('{"jsonrpc":"2.0","id":9,"method":"ping"}', SessionId, '', '', '', 'http://localhost.evil.example');
  Check(Response.StatusCode = 403, 'reject hostname prefix attack');
  Response := Post('{"jsonrpc":"2.0","id":9,"method":"ping"}', SessionId, '', '', '', 'http://127.0.0.1.evil.example');
  Check(Response.StatusCode = 403, 'reject IP prefix attack');
  Response := Post('{"jsonrpc":"2.0","id":9,"method":"ping"}', SessionId, '', '', '', 'http://localhost:1234');
  Check(Response.StatusCode = 200, 'allow exact loopback origin');
  Response := Post('{"jsonrpc":"2.0","id":9,"method":"ping"}', SessionId, '', '', '', '', False);
  Check(Response.StatusCode = 401, 'require bearer authentication');

  Response := DeleteSession(SessionId, '1900-01-01');
  Check(Response.StatusCode = 400, 'DELETE rejects unsupported protocol');
  Response := DeleteSession(SessionId, '2025-11-25');
  Check(Response.StatusCode = 400, 'DELETE rejects wrong negotiated protocol');
  Response := DeleteSession(SessionId, '2026-07-28');
  Check(Response.StatusCode = 405, 'modern stateless DELETE is unsupported');
  Response := DeleteSession(SessionId, '', False);
  Check(Response.StatusCode = 401, 'DELETE requires bearer');
  Response := DeleteSession(SessionId, '', True, 'http://evil.example');
  Check(Response.StatusCode = 403, 'DELETE validates Origin');
  Response := Post('{"jsonrpc":"2.0","id":10,"method":"ping"}', SessionId);
  Check(Response.StatusCode = 200, 'rejected DELETE preserves session');
  Response := DeleteSession('unknown-session');
  Check(Response.StatusCode = 404, 'DELETE rejects unknown session');
  Response := DeleteSession('');
  Check(Response.StatusCode = 400, 'DELETE rejects absent session');

  Response := InitializeSession;
  Check(Response.StatusCode = 200, 'second session');
  Response := InitializeSession;
  Check(Response.StatusCode = 200, 'third session');
  Response := InitializeSession;
  Check((Response.StatusCode = 503) and (Response.HeaderValue['Mcp-Session-Id'] = ''), 'capacity rejects new session');
  Check(Pos('"id":"capacity"', Response.ContentAsString) > 0, 'capacity error retains request id');
  Response := Post('{"jsonrpc":"2.0","id":11,"method":"ping"}', SessionId);
  Check(Response.StatusCode = 200, 'capacity preserves established session');
  Response := DeleteSession(SessionId, '2025-06-18');
  Check((Response.StatusCode = 204) and (Response.ContentAsString = ''), 'DELETE terminates with empty 204');
  Response := Post('{"jsonrpc":"2.0","id":12,"method":"ping"}', SessionId);
  Check(Response.StatusCode = 404, 'deleted session cannot execute');
  Response := InitializeSession;
  Check(Response.StatusCode = 200, 'DELETE frees capacity');
  SessionId := Response.HeaderValue['Mcp-Session-Id'];

  ClockTick := CDAIMCPSessionIdleTimeoutMs div 2;
  Response := Post('{"jsonrpc":"2.0","id":13,"method":"ping"}', SessionId);
  Check(Response.StatusCode = 200, 'session activity refreshes timeout');
  ClockTick := CDAIMCPSessionIdleTimeoutMs;
  Response := InitializeSession;
  Check(Response.StatusCode = 200, 'initialization reclaims other expired sessions');
  Response := Post('{"jsonrpc":"2.0","id":14,"method":"ping"}', SessionId);
  Check(Response.StatusCode = 200, 'recently active session survives other expirations');
  ClockTick := 2 * CDAIMCPSessionIdleTimeoutMs;
  Response := Post('{"jsonrpc":"2.0","id":15,"method":"ping"}', SessionId);
  Check(Response.StatusCode = 404, 'idle timeout rejects expired session');
  Response := Post('{"jsonrpc":"2.0","id":16,"method":"ping","params":{' + CModernMeta + '}}', '', '2026-07-28', 'ping');
  Check(Response.StatusCode = 200, 'idle cleanup leaves modern stateless requests working');
end;

procedure RunInstanceChecks;
var
  Other: TDAIMCPServer;
  Blocker: TIdHTTPServer;
  OriginalPort: Integer;
begin
  OriginalPort := TDAISettings.Instance.Port;
  Other := TDAIMCPServer.Create(CDAIMCPSessionIdleTimeoutMs, 3, nil, InstanceName);
  Blocker := TIdHTTPServer.Create(nil);
  try
    TDAISettings.Instance.Port := OriginalPort + 20;
    Check(not Other.Start and not Other.Active, 'another instance cannot start even on another port');
    Check(Other.LastError <> '', 'waiting instance explains ownership');
    Check(Other.Stop, 'stopping waiting instance is harmless');
    TDAISettings.Instance.Port := OriginalPort;
    Response := Post('{"jsonrpc":"2.0","id":17,"method":"ping","params":{' + CModernMeta + '}}', '', '2026-07-28', 'ping');
    Check(Response.StatusCode = 200, 'waiting instance does not stop current owner');
    Check(Server.Stop, 'owner stops and releases lease');
    TDAISettings.Instance.Port := OriginalPort + 20;
    Check(Other.Start, 'manual takeover after owner stops');
    TDAISettings.Instance.Port := OriginalPort;
    Check(not Server.Start, 'previous owner cannot start while new owner serves another port');
    Check(Other.Stop, 'new owner can release ownership');
    Check(Server.Start, 'previous owner can reacquire');
    Check(Server.Start, 'repeated start stays idempotent');
    TDAISettings.Instance.Enabled := False;
    Check(Server.ApplySettings and Server.Active, 'disabling autostart preserves manually running server');
    TDAISettings.Instance.Port := OriginalPort + 40;
    Check(Server.ApplySettings and Server.Active, 'owner rebinds after port change');
    Response := Post('{"jsonrpc":"2.0","id":18,"method":"ping","params":{' + CModernMeta + '}}', '', '2026-07-28', 'ping');
    Check(Response.StatusCode = 200, 'rebound endpoint responds');
    TDAISettings.Instance.Port := OriginalPort + 20;
    Check(not Other.Start, 'reconfigure retains ownership');
    TDAISettings.Instance.Port := OriginalPort;
    Check(Server.ApplySettings and Server.Active, 'owner rebinds to original port');

    Check(Server.Stop, 'stop before failed-bind test');
    TDAISettings.Instance.Enabled := True;
    Check(Server.ApplySettings and not Server.Active, 'apply with autostart enabled preserves manual stop');
    Blocker.Bindings.Add.IP := '127.0.0.1';
    Blocker.Bindings[0].Port := OriginalPort;
    Blocker.Active := True;
    Check(not Server.Start, 'occupied port rejects startup');
    Check(Pos('Winsock=10048', Server.LastError) > 0, 'occupied-port error preserves the actual inner Winsock address-in-use code');
    TDAISettings.Instance.Port := OriginalPort + 20;
    Check(Other.Start, 'failed bind releases ownership after cleanup');
    Check(Other.Stop, 'stop takeover after failed bind');
    Blocker.Active := False;
    TDAISettings.Instance.Port := OriginalPort;
    Check(Server.Start, 'successful restart after bind failure');
  finally
    Other.Free;
    Blocker.Free;
    TDAISettings.Instance.Port := OriginalPort;
  end;
end;

function ExplicitPing(APort: Integer; const AToken: string): IHTTPResponse;
begin
  Result := Post('{"jsonrpc":"2.0","id":"explicit","method":"ping","params":{' + CModernMeta + '}}',
    '', '2026-07-28', 'ping', '', '', True, APort, AToken);
end;

function StartOnFreePort(AServer: TDAIMCPServer; AFirstPort: Integer; const AToken: string): Integer;
begin
  for Result := AFirstPort to AFirstPort + 10 do
    if AServer.Start(Result, AToken) then
      Exit;
  raise Exception.Create('No isolated test port available: ' + AServer.LastError);
end;

procedure RunExplicitSettingsChecks;
const
  CTemporaryToken = 'isolated-temporary-token';
  CRotatedToken = 'isolated-rotated-token';
var
  LOriginalPort: Integer;
  LOriginalToken: string;
  LTemporaryPort: Integer;
  LLegacySession: string;
  LOther: TDAIMCPServer;
  LBlocker: TIdHTTPServer;
begin
  LOriginalPort := TDAISettings.Instance.Port;
  LOriginalToken := TDAISettings.Instance.Token;
  LOther := TDAIMCPServer.Create(CDAIMCPSessionIdleTimeoutMs, 3, nil, InstanceName);
  LBlocker := TIdHTTPServer.Create(nil);
  try
    Check(Server.Stop and (Server.Port = 0), 'explicit start test begins with stopped endpoint');
    Check(not Server.Start(1023, CTemporaryToken) and not Server.Active, 'explicit start rejects reserved port');
    Check(not Server.Start(65536, CTemporaryToken) and not Server.Active, 'explicit start rejects overflowing port');
    Check(not Server.Start(LOriginalPort + 60, '') and not Server.Active, 'explicit start rejects empty token');
    Check(not Server.Start(LOriginalPort + 60, 'invalid' + #13#10 + 'token') and not Server.Active, 'explicit start rejects control characters in token');
    LTemporaryPort := StartOnFreePort(Server, LOriginalPort + 60, CTemporaryToken);
    Check(Server.Active and (Server.Port = LTemporaryPort), 'explicit startup exposes actual listener port');
    Check((TDAISettings.Instance.Port = LOriginalPort) and (TDAISettings.Instance.Token = LOriginalToken), 'explicit startup retains stored settings');
    Response := ExplicitPing(LTemporaryPort, CTemporaryToken);
    Check(Response.StatusCode = 200, 'explicit endpoint accepts temporary token');
    Response := ExplicitPing(LTemporaryPort, LOriginalToken);
    Check(Response.StatusCode = 401, 'explicit endpoint rejects stored token');
    Check(Server.Start(LTemporaryPort, CTemporaryToken) and Server.Start and (Server.Port = LTemporaryPort),
      'same explicit settings and parameterless start remain idempotent');
    Check(not Server.Start(LTemporaryPort + 1, CTemporaryToken) and (Server.LastError <> ''), 'different explicit port cannot silently replace active endpoint');
    Check(not Server.Start(LTemporaryPort, CRotatedToken) and (Server.LastError <> ''), 'different explicit token cannot silently replace active endpoint');
    Response := ExplicitPing(LTemporaryPort, CTemporaryToken);
    Check(Response.StatusCode = 200, 'rejected explicit reconfiguration preserves running endpoint');
    Response := Post('{"jsonrpc":"2.0","id":"explicit-session","method":"initialize","params":' +
      '{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"ExplicitTest","version":"1"}}}',
      '', '', '', '', '', True, LTemporaryPort, CTemporaryToken);
    LLegacySession := Response.HeaderValue['Mcp-Session-Id'];
    Check((Response.StatusCode = 200) and (LLegacySession <> ''), 'explicit endpoint creates isolated legacy session');
    TDAISettings.Instance.Port := LTemporaryPort;
    TDAISettings.Instance.Token := CRotatedToken;
    Response := ExplicitPing(LTemporaryPort, CTemporaryToken);
    Check(Response.StatusCode = 200, 'settings mutation cannot change active auth snapshot');
    Response := ExplicitPing(LTemporaryPort, CRotatedToken);
    Check(Response.StatusCode = 401, 'unapplied settings token remains invalid');
    Check(Server.ApplySettings and Server.Active and (Server.Port = LTemporaryPort), 'apply updates token at unchanged port');
    Response := ExplicitPing(LTemporaryPort, CRotatedToken);
    Check(Response.StatusCode = 200, 'applied token accepted');
    Response := ExplicitPing(LTemporaryPort, CTemporaryToken);
    Check(Response.StatusCode = 401, 'old temporary token rejected after apply');
    Response := Post('{"jsonrpc":"2.0","id":"old-session","method":"ping"}', LLegacySession,
      '', '', '', '', True, LTemporaryPort, CRotatedToken);
    Check(Response.StatusCode = 404, 'token restart clears previous legacy sessions');
    TDAISettings.Instance.Port := LOriginalPort;
    TDAISettings.Instance.Token := LOriginalToken;
    Check(Server.Stop and not Server.Active and (Server.Port = 0), 'stop clears explicit active endpoint port');
    LBlocker.Bindings.Add.IP := '127.0.0.1';
    LBlocker.Bindings[0].Port := LTemporaryPort;
    LBlocker.Active := True;
    Check(not Server.Start(LTemporaryPort, CTemporaryToken) and not Server.Active and (Server.Port = 0) and (Server.LastError <> ''),
      'failed explicit bind clears listener state');
    Check((TDAISettings.Instance.Port = LOriginalPort) and (TDAISettings.Instance.Token = LOriginalToken), 'failed explicit bind retains stored settings');
    Check(StartOnFreePort(LOther, LTemporaryPort + 20, CTemporaryToken) > 0, 'failed explicit bind releases instance ownership');
    if not LOther.Stop then
      raise Exception.Create(LOther.LastError);
    LBlocker.Active := False;
    Check(Server.Start(LOriginalPort, LOriginalToken) and (Server.Port = LOriginalPort), 'explicit start recovers after failed bind');
  finally
    TDAISettings.Instance.Port := LOriginalPort;
    TDAISettings.Instance.Token := LOriginalToken;
    LOther.Free;
    LBlocker.Free;
  end;
end;

procedure RunSynchronizedShutdownChecks;
var
  LRequestThread: TThread;
  LWatchdog: TThread;
  LRequestFinished: TEvent;
  LTestFinished: TEvent;
  LOther: TDAIMCPServer;
  LPort: Integer;
  LToken: string;
  LMainThreadId: Cardinal;
  LReentrantStartRejected: Boolean;
  LReentrantStartError: string;
  LReentrantDefaultStartRejected: Boolean;
  LReentrantDefaultStartError: string;
  LReentrantSameStartRejected: Boolean;
  LReentrantSameStartError: string;
  LReentrantApplyRejected: Boolean;
  LReentrantApplyError: string;
begin
  LPort := Server.Port;
  LToken := TDAISettings.Instance.Token;
  LMainThreadId := GetCurrentThreadId;
  LReentrantStartRejected := False;
  LReentrantStartError := '';
  LReentrantDefaultStartRejected := False;
  LReentrantDefaultStartError := '';
  LReentrantSameStartRejected := False;
  LReentrantSameStartError := '';
  LReentrantApplyRejected := False;
  LReentrantApplyError := '';
  Check(TDAISettings.Instance.Port = LPort, 'shutdown fixture uses the same saved and active port');
  LRequestFinished := TEvent.Create(nil, True, False, '');
  LTestFinished := TEvent.Create(nil, True, False, '');
  TDAIMCPTools.SynchronizeEntered := TEvent.Create(nil, True, False, '');
  TDAIMCPTools.SynchronizeCompleted := 0;
  TDAIMCPTools.SynchronizeCallbackThreadId := 0;
  TDAIMCPTools.SynchronizeCallback :=
    procedure
    begin
      Check(Server.LastMCPAccessTick <> 0, 'access getter remains available inside synchronized shutdown');
      LReentrantStartRejected := not Server.Start(LPort + 1, LToken);
      LReentrantStartError := Server.LastError;
      LReentrantDefaultStartRejected := not Server.Start;
      LReentrantDefaultStartError := Server.LastError;
      LReentrantSameStartRejected := not Server.Start(LPort, LToken);
      LReentrantSameStartError := Server.LastError;
      LReentrantApplyRejected := not Server.ApplySettings;
      LReentrantApplyError := Server.LastError;
    end;
  LOther := TDAIMCPServer.Create(CDAIMCPSessionIdleTimeoutMs, 3, nil, InstanceName);
  LRequestThread := TThread.CreateAnonymousThread(
    procedure
    var
      LClient: THTTPClient;
      LBody: TStringStream;
      LHeaders: TNetHeaders;
      LResponse: IHTTPResponse;
    begin
      try
        LClient := THTTPClient.Create;
        LBody := TStringStream.Create('{"jsonrpc":"2.0","id":"sync-stop","method":"tools/call","params":' +
          '{"name":"project_compile","arguments":{},' + CModernMeta + '}}', TEncoding.UTF8);
        try
          LClient.ConnectionTimeout := 2000;
          LClient.ResponseTimeout := 5000;
          LHeaders := [TNameValuePair.Create('Authorization', 'Bearer ' + LToken),
            TNameValuePair.Create('Content-Type', 'application/json'), TNameValuePair.Create('MCP-Protocol-Version', '2026-07-28'),
            TNameValuePair.Create('Mcp-Method', 'tools/call'), TNameValuePair.Create('Mcp-Name', 'project_compile')];
          try
            LResponse := LClient.Post('http://127.0.0.1:' + IntToStr(LPort) + '/mcp', LBody, nil, LHeaders);
          except
            // Deactivation may close the HTTP connection before the synchronized tool sends its response.
          end;
        finally
          LResponse := nil;
          LBody.Free;
          LClient.Free;
        end;
      finally
        LRequestFinished.SetEvent;
      end;
    end);
  LRequestThread.FreeOnTerminate := False;
  LWatchdog := TThread.CreateAnonymousThread(
    procedure
    begin
      if LTestFinished.WaitFor(10000) <> wrSignaled then
      begin
        Writeln('FAIL: synchronized HTTP shutdown exceeded the isolated 10-second watchdog');
        Flush(Output);
        ExitProcess(1);
      end;
    end);
  LWatchdog.FreeOnTerminate := False;
  try
    LWatchdog.Start;
    LRequestThread.Start;
    Check(TDAIMCPTools.SynchronizeEntered.WaitFor(5000) = wrSignaled, 'HTTP worker reaches main-thread synchronization before shutdown');
    Check(Server.Stop and not Server.Active and (Server.Port = 0), 'main-thread shutdown completes with synchronized HTTP worker');
    Check(TDAIMCPTools.SynchronizeCompleted = 1, 'shutdown executes pending synchronized tool before returning');
    Check(TDAIMCPTools.SynchronizeCallbackThreadId = LMainThreadId, 'shutdown executes synchronized tool on owning main thread');
    Check(LReentrantStartRejected and (LReentrantStartError <> ''), 'synchronized callback cannot restart listener during shutdown');
    Check(LReentrantDefaultStartRejected, 'synchronized callback cannot report parameterless Start success during shutdown');
    Check(Pos('gerade gestoppt', LReentrantDefaultStartError) > 0, 'parameterless Start explicitly reports deactivation in progress');
    Check(LReentrantSameStartRejected, 'synchronized callback cannot report identical explicit Start success during shutdown');
    Check(Pos('gerade gestoppt', LReentrantSameStartError) > 0, 'identical explicit Start reports deactivation in progress');
    Check(LReentrantApplyRejected, 'synchronized callback cannot report identical ApplySettings success during shutdown');
    Check(Pos('gerade gestoppt', LReentrantApplyError) > 0, 'identical ApplySettings reports deactivation in progress');
    Check(LRequestFinished.WaitFor(5000) = wrSignaled, 'synchronized request client finishes within bounded wait');
    LRequestThread.WaitFor;
    Check(StartOnFreePort(LOther, LPort + 80, LToken) > 0, 'synchronized shutdown releases instance lease after worker joins');
  finally
    LRequestThread.WaitFor;
    LTestFinished.SetEvent;
    LWatchdog.WaitFor;
    LRequestThread.Free;
    LWatchdog.Free;
    LOther.Free;
    TDAIMCPTools.SynchronizeCallback := nil;
    FreeAndNil(TDAIMCPTools.SynchronizeEntered);
    LRequestFinished.Free;
    LTestFinished.Free;
  end;
end;

begin
  CreateGUID(InstanceGuid);
  InstanceName := 'Local\DAI.ProtocolTests.' + GUIDToString(InstanceGuid);
  Client := THTTPClient.Create;
  ClockTick := 0;
  Server := TDAIMCPServer.Create(CDAIMCPSessionIdleTimeoutMs, 3,
    function: UInt64
    begin
      Result := ClockTick;
    end, InstanceName);
  try
    try
      TDAISettings.Instance.Port := 18751;
      while not Server.Start do
      begin
        Inc(TDAISettings.Instance.Port);
        if TDAISettings.Instance.Port > 18761 then
          raise Exception.Create(Server.LastError);
      end;
      RunChecks;
      RunNoUIContextChecks;
      RunAccessTrackingChecks;
      RunDeferredCloseChecks;
      RunInstanceChecks;
      RunExplicitSettingsChecks;
      RunSynchronizedShutdownChecks;
      Writeln('PASS: ', CheckCount, ' isolated native MCP HTTP checks');
    except
      on E: Exception do
      begin
        Writeln(E.ClassName, ': ', E.Message);
        ExitCode := 1;
      end;
    end;
  finally
    Response := nil;
    Client.Free;
    Server.Free;
  end;
end.
