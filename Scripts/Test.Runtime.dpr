program TestRuntime;

{$APPTYPE CONSOLE}

uses
  System.Classes,
  System.SysUtils,
  DAI.Runtime.TestState,
  h5u.DAI.Log,
  h5u.DAI.Broker.IDE,
  h5u.DAI.OTA.Build,
  h5u.DAI.OTA.CodeInsight,
  h5u.DAI.OTA.Evaluation,
  h5u.DAI.OTA.ExpressionUI,
  h5u.DAI.OTA.ProjectOpen,
  h5u.DAI.Options.Navigation,
  h5u.DAI.Permissions.Manager,
  h5u.DAI.Runtime,
  h5u.DAI.Settings,
  h5u.DAI.UI;

var
  CheckCount: Integer;

procedure Check(const ACondition: Boolean; const ADescription: string);
begin
  Inc(CheckCount);
  if not ACondition then
    raise Exception.Create('FAIL: ' + ADescription);
end;

procedure FalseAndReentrantChecks;
var
  LDefaultCalls: Integer;
  LExplicitCalls: Integer;
  LAgeMs: UInt64;
  LPreviousAgeMs: UInt64;
begin
  LAgeMs := 123;
  Check(not TDAIRuntime.TryGetMCPAccessAgeMs(LAgeMs) and (LAgeMs = 0), 'absent runtime has no MCP access age');
  Check(TDAIRuntime.StartServer(7777, 'isolated-test-token'), 'isolated endpoint starts');
  Check(TDAIBrokerIDE.CreatedCount = 1, 'one runtime owner created');
  Check(not TDAIRuntime.TryGetMCPAccessAgeMs(LAgeMs), 'fresh server has no MCP access age');
  TDAIBrokerIDE.AccessTick := TThread.GetTickCount64 - 2000;
  Check(TDAIRuntime.TryGetMCPAccessAgeMs(LAgeMs) and (LAgeMs >= 2000), 'runtime reports elapsed monotone access age');
  LPreviousAgeMs := LAgeMs;
  TDAISettings.Instance.Port := 7999;
  TDAISettings.Instance.Token := 'different-persisted-test-token';
  LDefaultCalls := TDAIBrokerIDE.DefaultStartCount;
  LExplicitCalls := TDAIBrokerIDE.ExplicitStartCount;
  Check(TDAIRuntime.StartServer, 'parameterless start is idempotent for active temporary endpoint');
  Check(TDAIBrokerIDE.DefaultStartCount = LDefaultCalls + 1, 'active start reaches the server state guard');
  Check(TDAIBrokerIDE.ExplicitStartCount = LExplicitCalls, 'active start never reapplies explicit persisted values');
  Check(TDAIRuntime.TryGetMCPAccessAgeMs(LAgeMs) and (LAgeMs >= LPreviousAgeMs), 'idempotent start preserves increasing access age');
  Check(TDAIRuntime.ServerPort = 7777, 'active temporary port remains unchanged');
  Check(TDAIBrokerIDE.LastAppliedToken = 'isolated-test-token', 'active temporary token remains unchanged');
  Check(TDAISettings.Instance.Port = 7999, 'persisted port remains distinct from runtime');
  Check(TDAISettings.Instance.Token = 'different-persisted-test-token', 'persisted token is not overwritten');
  TDAIBrokerIDE.FailureMode := 1;
  TDAIBrokerIDE.OnStop :=
    procedure
    begin
      Check(TDAIRuntime.ServerActive, 'server still reports active while its stop callback drains');
      Check(TDAIRuntime.TryGetMCPAccessAgeMs(LAgeMs), 'access age is available during reentrant shutdown');
      Check(not TDAIRuntime.StartServer, 'parameterless start during drain is rejected');
      Check(TDAIRuntime.LastServerError.Contains('gestoppt'), 'drain refusal exposes the server reason');
      Check(TDAIRuntime.ServerPort = 7777, 'rejected drain start preserves active port until stop finishes');
      TDAIRuntime.Stop;
    end;
  TDAIBrokerIDE.OnDestroy := procedure begin TDAIRuntime.Stop; end;
  Events.Clear;
  TDAIRuntime.Stop;
  Check(Events.Count = 7, 'failed drain preserves dependent services');
  Check(Events[0] = 'log-shutdown', 'logging admission closes first');
  Check(Events[1] = 'evaluation-shutdown', 'debugger receivers close before HTTP drain');
  Check(Events[2] = 'expression-ui-shutdown', 'debugger editor callbacks close before modal HTTP drain');
  Check(Events[3] = 'project-open-shutdown', 'project changes stop before HTTP drain');
  Check(Events[4] = 'options-navigation-shutdown', 'navigation callbacks close before modal HTTP drain');
  Check(Events[5] = 'insight-shutdown', 'insight admission closes before HTTP drain');
  Check(Events[6] = 'server-stop', 'server drain follows admission closure');
  Check(LoggerStopped and InsightStopped, 'both admissions remain closed after failed drain');
  Check(TDAIBrokerIDE.StopCount = 1, 'nested permanent Stop does not reenter server drain');
  Check(TDAILog.ShutdownCount = 1, 'nested Stop does not reenter logging shutdown');
  Check(TDAIEvaluationService.ShutdownCount = 1, 'nested Stop does not reenter debugger receiver shutdown');
  Check(TDAIExpressionUIService.ShutdownCount = 1, 'nested Stop does not reenter debugger editor shutdown');
  Check(TDAIOptionsNavigationService.ShutdownCount = 1, 'nested Stop does not reenter navigation shutdown');
  Check(TDAICodeInsightService.ShutdownCount = 1, 'nested Stop does not reenter insight shutdown');
  Check(TDAIBrokerIDE.DestroyedCount = 0, 'failed drain never destroys server');
  Check(TDAIRuntime.ServerActive and (TDAIRuntime.ServerPort = 7777), 'failed server object remains valid');
  Check(TDAIRuntime.LastServerError = 'isolated drain failure', 'failed drain error preserved');
  Check(TDAIPermissionManager.ClearCount = 0, 'permissions remain alive on failed drain');
  Check(TDAIBuildService.ShutdownCount = 0, 'build state remains alive on failed drain');
  Check(TDAIUIService.ShutdownCount = 0, 'UI state remains alive on failed drain');

  TDAIBrokerIDE.FailureMode := 0;
  Events.Clear;
  TDAIRuntime.Stop;
  Check(TDAIBrokerIDE.StopCount = 2, 'successful retry drains the same retained server');
  Check(Events.IndexOf('options-navigation-shutdown') < Events.IndexOf('server-stop'), 'retry cancels navigation before draining');
  Check(Events.IndexOf('evaluation-shutdown') < Events.IndexOf('server-stop'), 'retry cancels debugger receivers before draining');
  Check(Events.IndexOf('expression-ui-shutdown') < Events.IndexOf('server-stop'), 'retry cancels debugger editor callbacks before draining');
  Check(TDAIBrokerIDE.DestroyedCount = 1, 'successful retry destroys server once');
  Check(TDAIBrokerIDE.UnsafeDestroyedCount = 0, 'no server is destroyed before a successful drain');
  Check(not TDAIRuntime.ServerActive and (TDAIRuntime.ServerPort = 0), 'successful retry clears runtime owner');
  LAgeMs := 123;
  Check(not TDAIRuntime.TryGetMCPAccessAgeMs(LAgeMs) and (LAgeMs = 0), 'destroyed server clears runtime access age');
  Check(TDAIRuntime.LastServerError = '', 'successful retry clears previous error');
  Check(TDAIPermissionManager.ClearCount = 1, 'successful retry clears permissions once');
  Check(TDAIBuildService.ShutdownCount = 1, 'successful retry closes build state once');
  Check(TDAIUIService.ShutdownCount = 1, 'successful retry closes UI state once');
  Check(Events.IndexOf('server-destroy') < Events.IndexOf('permissions-clear'), 'dependent state closes after destruction');
  TDAIRuntime.Stop;
  Check(TDAIBrokerIDE.DestroyedCount = 1, 'repeated permanent Stop is idempotent for ownership');
  Check(TDAIBrokerIDE.StopCount = 2, 'repeated Stop does not call a freed server');
end;

procedure ExceptionAndFallbackChecks;
begin
  TDAIBrokerIDE.OnStop := nil;
  TDAIBrokerIDE.OnDestroy := nil;
  Check(TDAIRuntime.StartServer(7778, 'isolated-test-token'), 'second disposable endpoint starts');
  TDAIBrokerIDE.FailureMode := 2;
  TDAIRuntime.Stop;
  Check(TDAIBrokerIDE.DestroyedCount = 1, 'drain exception preserves the second server');
  Check(TDAIRuntime.LastServerError.Contains('isolated drain exception'), 'drain exception is retained as status');
  TDAIBrokerIDE.FailureMode := 3;
  TDAIRuntime.Stop;
  Check(TDAIBrokerIDE.DestroyedCount = 1, 'empty-error failure also preserves server');
  Check(TDAIRuntime.LastServerError <> '', 'empty failure gets an actionable status');
  TDAIBrokerIDE.FailureMode := 0;
  TDAIRuntime.Stop;
  Check(TDAIBrokerIDE.DestroyedCount = 2, 'second endpoint released after final retry');
  Check(TDAIBrokerIDE.UnsafeDestroyedCount = 0, 'all destructors follow successful drain');
end;

procedure DefaultStartExceptionChecks;
begin
  Check(TDAIRuntime.StartServer, 'inactive parameterless start uses current stored configuration');
  Check(TDAIRuntime.ServerPort = 7999, 'cold parameterless start applies persisted port');
  Check(TDAIBrokerIDE.LastAppliedToken = 'different-persisted-test-token', 'cold parameterless start applies persisted token');
  TDAIBrokerIDE.RaiseDefaultStart := True;
  try
    Check(not TDAIRuntime.StartServer, 'default-start producer exception is contained');
    Check(TDAIRuntime.LastServerError.Contains('isolated default start exception'), 'default-start exception appears in status');
    Check(Events[Events.Count - 1].Contains('isolated default start exception'), 'default-start exception is logged');
    Check(TDAIRuntime.ServerActive and (TDAIRuntime.ServerPort = 7999), 'contained exception does not overwrite active configuration');
  finally
    TDAIBrokerIDE.RaiseDefaultStart := False;
  end;
  Check(TDAIRuntime.StartServer, 'idempotent start recovers after producer exception');
  Check(TDAIRuntime.LastServerError = '', 'successful start clears the prior error');
  TDAIRuntime.Stop;
  Check(not TDAIRuntime.ServerActive, 'additional default-start endpoint is cleaned up');
  Check(TDAIBrokerIDE.UnsafeDestroyedCount = 0, 'default-start tests never destroy an undrained server');
end;

procedure ConnectionRefreshChecks;
var
  LRefreshCount: Integer;
begin
  TDAISettings.RefreshedPort := 7998;
  TDAISettings.RefreshedToken := 'new-common-fixture';
  TDAISettings.RefreshPending := True;
  LRefreshCount := TDAISettings.RefreshCount;
  Check(TDAIRuntime.StartServer, 'inactive toolbar start accepts refreshed shared credentials');
  Check(TDAISettings.RefreshCount = LRefreshCount + 1, 'inactive toolbar start refreshes settings');
  Check(TDAIRuntime.ServerPort = 7998, 'toolbar start applies newly persisted common port');
  Check(TDAIBrokerIDE.LastAppliedToken = 'new-common-fixture', 'toolbar start applies newly persisted common token');
  TDAISettings.RefreshedPort := 7997;
  TDAISettings.RefreshedToken := 'later-common-fixture';
  TDAISettings.RefreshPending := True;
  LRefreshCount := TDAISettings.RefreshCount;
  Check(TDAIRuntime.StartServer, 'active toolbar start stays idempotent after external common change');
  Check(TDAISettings.RefreshCount = LRefreshCount, 'active start does not reload credentials beneath running server');
  Check(TDAIRuntime.ServerPort = 7998, 'active server preserves its effective port');
  Check(TDAIBrokerIDE.LastAppliedToken = 'new-common-fixture', 'active server preserves its effective token');
  Check(TDAIRuntime.StopServer, 'shared fixture server stops normally');
  Check(TDAIRuntime.StartServer(7996, 'temporary-fixture'), 'explicit options draft can start an inactive server');
  Check(TDAISettings.RefreshCount = LRefreshCount, 'explicit draft start never substitutes persisted shared credentials');
  Check(TDAIRuntime.ServerPort = 7996, 'explicit temporary port is retained');
  Check(TDAIBrokerIDE.LastAppliedToken = 'temporary-fixture', 'explicit temporary token is retained');
  Check(TDAIRuntime.StopServer, 'temporary fixture server stops normally');
  Check(TDAIRuntime.StartServer, 'subsequent toolbar start observes pending external common update');
  Check(TDAIRuntime.ServerPort = 7997, 'subsequent toolbar start refreshes latest persisted port');
  Check(TDAIBrokerIDE.LastAppliedToken = 'later-common-fixture', 'subsequent toolbar start refreshes latest persisted token');
  TDAIRuntime.Stop;
  Check(not TDAIRuntime.ServerActive, 'connection refresh fixtures leave no active server');
end;

procedure HTTPOptInChecks;
var
  LStopCount: Integer;
begin
  TDAISettings.Instance.HTTPEnabled := False;
  Check(TDAIRuntime.StartServer, 'saved HTTP opt-out still starts the IDE backend');
  Check(TDAIRuntime.ServerActive and TDAIRuntime.ServerConnected and not TDAIRuntime.ServerHTTPRequested and
    (TDAIRuntime.ServerPort = 0), 'saved HTTP opt-out leaves the broker connected without a port');
  Check(not TDAIBrokerIDE.LastAppliedHTTPEnabled, 'parameterless start passes the saved opt-out');
  LStopCount := TDAIBrokerIDE.StopCount;

  TDAISettings.Instance.HTTPEnabled := True;
  Check(TDAIRuntime.ApplySettings, 'enabling HTTP applies to an active backend');
  Check(TDAIRuntime.ServerActive and TDAIRuntime.ServerConnected and TDAIRuntime.ServerHTTPRequested and
    (TDAIRuntime.ServerPort = TDAISettings.Instance.Port), 'enabling HTTP exposes the port');
  Check(TDAIBrokerIDE.LastAppliedHTTPEnabled, 'runtime passes the saved opt-in');

  TDAISettings.Instance.HTTPEnabled := False;
  Check(TDAIRuntime.ApplySettings, 'disabling HTTP applies to an active backend');
  Check(TDAIRuntime.ServerActive and TDAIRuntime.ServerConnected and not TDAIRuntime.ServerHTTPRequested and
    (TDAIRuntime.ServerPort = 0), 'disabling HTTP leaves the broker connected');
  Check(TDAIBrokerIDE.StopCount = LStopCount, 'HTTP opt-out does not drain the IDE backend');
  Check(TDAIRuntime.StopServer, 'opted-out endpoint stops normally');

  Check(TDAIRuntime.StartServer(0, ''), 'two-argument start uses saved opt-out and permits empty HTTP credentials');
  Check(TDAIRuntime.ServerActive and (TDAIRuntime.ServerPort = 0), 'two-argument start remains pipe-only with opt-out');
  Check(TDAIRuntime.StopServer, 'pipe-only start stops normally');

  Check(not TDAIRuntime.StartServer(0, '', True), 'explicit HTTP opt-in validates HTTP credentials');
  Check(TDAIRuntime.StartServer(7996, 'temporary-http-fixture', True), 'explicit HTTP opt-in uses the draft values');
  Check(TDAIRuntime.ServerPort = 7996, 'explicit draft HTTP opt-in starts the draft port');
  Check(not TDAISettings.Instance.HTTPEnabled, 'explicit draft HTTP opt-in leaves the saved opt-out unchanged');
  Check(TDAIRuntime.StopServer, 'explicit HTTP opt-in stops normally');

  TDAISettings.Instance.HTTPEnabled := True;
  Check(TDAIRuntime.StartServer(0, '', False), 'explicit draft HTTP opt-out bypasses saved opt-in');
  Check(TDAIRuntime.ServerActive and (TDAIRuntime.ServerPort = 0), 'explicit draft opt-out leaves the broker connected');
  Check(TDAISettings.Instance.HTTPEnabled, 'explicit draft opt-out leaves the saved opt-in unchanged');
  TDAIRuntime.Stop;
end;

begin
  try
    Check(not TDAISettings.Instance.HTTPEnabled, 'HTTP defaults to off');
    TDAISettings.Instance.HTTPEnabled := True;
    FalseAndReentrantChecks;
    ExceptionAndFallbackChecks;
    DefaultStartExceptionChecks;
    ConnectionRefreshChecks;
    HTTPOptInChecks;
    Writeln(Format('PASS: %d runtime start/shutdown checks', [CheckCount]));
  except
    on E: Exception do
    begin
      Writeln(E.ClassName + ': ' + E.Message);
      ExitCode := 1;
    end;
  end;
end.
