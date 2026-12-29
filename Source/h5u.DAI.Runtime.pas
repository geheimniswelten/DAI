unit h5u.DAI.Runtime;

interface

type
  TDAIRuntime = class sealed
  strict private
    class var FServer: TObject;
    class var FLastServerError: string;
    class var FStopping: Boolean;
  public
    class procedure Start; static;
    class function ApplySettings: Boolean; static;
    class procedure Stop; static;
    class function ValidateServerConfiguration(const APort: Integer; const AToken: string; out AError: string): Boolean; static;
    class function StartServer: Boolean; overload; static;
    class function StartServer(const APort: Integer; const AToken: string): Boolean; overload; static;
    class function StartServer(const APort: Integer; const AToken: string; const AHTTPEnabled: Boolean): Boolean; overload; static;
    class function ServerPort: Integer; static;
    class function StopServer: Boolean; static;
    class function ServerActive: Boolean; static;
    class function ServerConnected: Boolean; static;
    class function ServerHTTPRequested: Boolean; static;
    class function LastServerError: string; static;
    class function TryGetMCPAccessAgeMs(out AAgeMs: UInt64): Boolean; static;
  end;

implementation

uses
  System.Classes,
  System.SysUtils,
  h5u.DAI.Log,
  h5u.DAI.Broker.IDE,
  h5u.DAI.OTA.Build,
  h5u.DAI.OTA.CodeInsight,
  h5u.DAI.OTA.Evaluation,
  h5u.DAI.OTA.ExpressionUI,
  h5u.DAI.OTA.ProjectOpen,
  h5u.DAI.Options.Navigation,
  h5u.DAI.Permissions.Manager,
  h5u.DAI.Settings,
  h5u.DAI.Symbols.Dialog,
  h5u.DAI.Symbols.Service,
  h5u.DAI.UI;

class function TDAIRuntime.ApplySettings: Boolean;
begin
  FLastServerError := '';
  try
    if not Assigned(FServer) then
      FServer := TDAIBrokerIDE.Create;

    Result := TDAIBrokerIDE(FServer).ApplySettings;
    FLastServerError := TDAIBrokerIDE(FServer).LastError;
    if not Result and (FLastServerError = '') then
      FLastServerError := 'Der MCP-Server konnte nicht gestartet beziehungsweise gestoppt werden.';
  except
    on E: Exception do
    begin
      FLastServerError := Format('Die MCP-Servereinstellungen konnten nicht angewendet werden: %s: %s', [E.ClassName, E.Message]);
      TDAILog.Error(FLastServerError);
      Result := False;
    end;
  end;
end;

class function TDAIRuntime.ValidateServerConfiguration(const APort: Integer; const AToken: string; out AError: string): Boolean;
begin
  Result := TDAIBrokerIDE.ValidateConfiguration(APort, AToken, AError);
end;

class function TDAIRuntime.StartServer: Boolean;
begin
  FLastServerError := '';
  try
    if not Assigned(FServer) then
      FServer := TDAIBrokerIDE.Create;
    if not TDAIBrokerIDE(FServer).Active then
      TDAISettings.Instance.RefreshConnectionSettings;
    // The backend checks shutdown before idempotence and preserves an active
    // temporary configuration instead of applying the persisted settings.
    Result := TDAIBrokerIDE(FServer).Start;
    FLastServerError := TDAIBrokerIDE(FServer).LastError;
  except
    on E: Exception do
    begin
      FLastServerError := 'Der MCP-Server konnte nicht gestartet werden: ' + E.Message;
      TDAILog.Error(FLastServerError);
      Result := False;
    end;
  end;
end;

class function TDAIRuntime.StartServer(const APort: Integer; const AToken: string): Boolean;
begin
  Result := StartServer(APort, AToken, TDAISettings.Instance.HTTPEnabled);
end;

class function TDAIRuntime.StartServer(const APort: Integer; const AToken: string; const AHTTPEnabled: Boolean): Boolean;
begin
  FLastServerError := '';
  if AHTTPEnabled then
    if not ValidateServerConfiguration(APort, AToken, FLastServerError) then
      Exit(False);
  try
    if not Assigned(FServer) then
      FServer := TDAIBrokerIDE.Create;
    Result := TDAIBrokerIDE(FServer).Start(APort, AToken, AHTTPEnabled);
    FLastServerError := TDAIBrokerIDE(FServer).LastError;
  except
    on E: Exception do
    begin
      FLastServerError := 'Der MCP-Server konnte nicht gestartet werden: ' + E.Message;
      TDAILog.Error(FLastServerError);
      Result := False;
    end;
  end;
end;

class function TDAIRuntime.ServerPort: Integer;
begin
  if Assigned(FServer) then
    Result := TDAIBrokerIDE(FServer).Port
  else
    Result := 0;
end;

class function TDAIRuntime.StopServer: Boolean;
begin
  FLastServerError := '';
  try
    if Assigned(FServer) then
      Result := TDAIBrokerIDE(FServer).Stop
    else
      Result := True;
    if Assigned(FServer) then
      FLastServerError := TDAIBrokerIDE(FServer).LastError;
    if Result then
      TDAIPermissionManager.Instance.ClearAllSessions;
  except
    on E: Exception do
    begin
      FLastServerError := 'Der MCP-Server konnte nicht gestoppt werden: ' + E.Message;
      TDAILog.Error(FLastServerError);
      Result := False;
    end;
  end;
end;

class function TDAIRuntime.LastServerError: string;
begin
  Result := FLastServerError;
end;

class function TDAIRuntime.ServerActive: Boolean;
begin
  if Assigned(FServer) then
    Result := TDAIBrokerIDE(FServer).Active
  else
    Result := False;
end;

class function TDAIRuntime.ServerConnected: Boolean;
begin
  if Assigned(FServer) then
    Exit(TDAIBrokerIDE(FServer).Connected);
  Result := False;
end;

class function TDAIRuntime.ServerHTTPRequested: Boolean;
begin
  if Assigned(FServer) then
    Exit(TDAIBrokerIDE(FServer).HTTPRequested);
  Result := False;
end;

class function TDAIRuntime.TryGetMCPAccessAgeMs(out AAgeMs: UInt64): Boolean;
var
  LLastAccess: UInt64;
  LNow: UInt64;
begin
  AAgeMs := 0;
  if not Assigned(FServer) then
    Exit(False);
  LLastAccess := TDAIBrokerIDE(FServer).LastMCPAccessTick;
  if LLastAccess = 0 then
    Exit(False);
  LNow := TThread.GetTickCount64;
  if LNow >= LLastAccess then
    AAgeMs := LNow - LLastAccess;
  Result := True;
end;

class procedure TDAIRuntime.Start;
begin
  FLastServerError := '';
  try
    TDAISettings.Instance.Load;
    TDAISettings.Instance.ReviewDirectoryPolicy;
    if TDAISettings.Instance.Enabled then
      StartServer;
  except
    on E: Exception do
    begin
      FLastServerError := Format('Die DAI-Laufzeit konnte nicht vollständig gestartet werden: %s: %s', [E.ClassName, E.Message]);
      TDAILog.Error(FLastServerError);
    end;
  end;
end;

class procedure TDAIRuntime.Stop;
begin
  if FStopping then
    Exit;
  FStopping := True;
  try
    // Close debugger and navigation callbacks before draining workers and modal UI loops.
    TDAISymbolIndexDialog.Shutdown;
    TDAISymbolService.Shutdown;
    TDAILog.Shutdown;
    TDAIEvaluationService.Shutdown;
    TDAIExpressionUIService.Shutdown;
    TDAIProjectOpenService.Shutdown;
    TDAIOptionsNavigationService.Shutdown;
    TDAICodeInsightService.Shutdown;
    try
      if Assigned(FServer) then
      begin
        if not TDAIBrokerIDE(FServer).Stop then
        begin
          FLastServerError := TDAIBrokerIDE(FServer).LastError;
          if FLastServerError = '' then
            FLastServerError := 'Der MCP-Server konnte nicht vollständig beendet werden; die Laufzeit bleibt bis zum erfolgreichen Stop erhalten.';
          Exit;
        end;
        FLastServerError := TDAIBrokerIDE(FServer).LastError;
      end;
      FreeAndNil(FServer);
    except
      on E: Exception do
      begin
        FLastServerError := Format('Die DAI-Laufzeit konnte den MCP-Server nicht vollständig freigeben: %s: %s', [E.ClassName, E.Message]);
        TDAILog.Error(FLastServerError);
        Exit;
      end;
    end;

    TDAIPermissionManager.Instance.ClearAllSessions;
    TDAIBuildService.Shutdown;
    TDAIUIService.Shutdown;
  finally
    FStopping := False;
  end;
end;

initialization

finalization
  TDAIRuntime.Stop;

end.
