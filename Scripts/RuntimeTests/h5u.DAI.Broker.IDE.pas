unit h5u.DAI.Broker.IDE;

interface

uses
  System.Classes,
  System.SysUtils;

type
  TDAIBrokerIDE = class
  private
    FActive: Boolean;
    FHTTPEnabled: Boolean;
    FPort: Integer;
    FLastError: string;
    FDrainSucceeded: Boolean;
    FDeactivating: Boolean;
    FToken: string;
    function GetPort: Integer;
    procedure UpdateHTTP(const APort: Integer; const AToken: string; const AHTTPEnabled: Boolean);
  public
    class var CreatedCount, DestroyedCount, UnsafeDestroyedCount, StopCount: Integer;
    class var FailureMode: Integer;
    class var DefaultStartCount, ExplicitStartCount: Integer;
    class var LastAppliedPort: Integer;
    class var LastAppliedToken: string;
    class var LastAppliedHTTPEnabled: Boolean;
    class var RaiseDefaultStart: Boolean;
    class var AccessTick: UInt64;
    class var OnStop, OnDestroy: TProc;
    constructor Create;
    destructor Destroy; override;
    class function ValidateConfiguration(const APort: Integer; const AToken: string; out AError: string): Boolean; static;
    function Start: Boolean; overload;
    function Start(const APort: Integer; const AToken: string; const AHTTPEnabled: Boolean): Boolean; overload;
    function Stop: Boolean;
    function Active: Boolean;
    function Connected: Boolean;
    function HTTPRequested: Boolean;
    function ApplySettings: Boolean;
    function LastMCPAccessTick: UInt64;
    property LastError: string read FLastError;
    property Port: Integer read GetPort;
  end;

implementation

uses
  DAI.Runtime.TestState,
  h5u.DAI.Settings;

constructor TDAIBrokerIDE.Create;
begin
  inherited;
  Inc(CreatedCount);
end;

destructor TDAIBrokerIDE.Destroy;
begin
  if not FDrainSucceeded then
    Inc(UnsafeDestroyedCount);
  if Assigned(OnDestroy) then
    OnDestroy();
  Inc(DestroyedCount);
  Events.Add('server-destroy');
  inherited;
end;

class function TDAIBrokerIDE.ValidateConfiguration(const APort: Integer; const AToken: string; out AError: string): Boolean;
begin
  AError := '';
  Result := (APort >= 1024) and (APort <= 65535) and (AToken <> '');
end;

function TDAIBrokerIDE.Active: Boolean;
begin
  Result := FActive;
end;

function TDAIBrokerIDE.Connected: Boolean;
begin
  Result := FActive;
end;

function TDAIBrokerIDE.HTTPRequested: Boolean;
begin
  Result := FHTTPEnabled;
end;

function TDAIBrokerIDE.LastMCPAccessTick: UInt64;
begin
  Result := AccessTick;
end;

function TDAIBrokerIDE.GetPort: Integer;
begin
  if FHTTPEnabled then
    Exit(FPort);
  Result := 0;
end;

procedure TDAIBrokerIDE.UpdateHTTP(const APort: Integer; const AToken: string; const AHTTPEnabled: Boolean);
begin
  FHTTPEnabled := AHTTPEnabled;
  FPort := APort;
  FToken := AToken;
  LastAppliedPort := APort;
  LastAppliedToken := AToken;
  LastAppliedHTTPEnabled := AHTTPEnabled;
end;

function TDAIBrokerIDE.ApplySettings: Boolean;
begin
  if FActive then
    UpdateHTTP(TDAISettings.Instance.Port, TDAISettings.Instance.Token, TDAISettings.Instance.HTTPEnabled);
  Result := True;
end;

function TDAIBrokerIDE.Start: Boolean;
begin
  Inc(DefaultStartCount);
  if RaiseDefaultStart then
    raise EInvalidOperation.Create('isolated default start exception');
  if FDeactivating then
  begin
    FLastError := 'Der MCP-Server wird gerade gestoppt.';
    Exit(False);
  end;
  if FActive then
  begin
    FLastError := '';
    Exit(True);
  end;
  Result := Start(TDAISettings.Instance.Port, TDAISettings.Instance.Token, TDAISettings.Instance.HTTPEnabled);
end;

function TDAIBrokerIDE.Start(const APort: Integer; const AToken: string; const AHTTPEnabled: Boolean): Boolean;
begin
  Inc(ExplicitStartCount);
  if FDeactivating then
  begin
    FLastError := 'Der MCP-Server wird gerade gestoppt.';
    Exit(False);
  end;
  if FActive then
  begin
    Result := (FHTTPEnabled = AHTTPEnabled) and (not AHTTPEnabled or ((FPort = APort) and (FToken = AToken)));
    if Result then
      FLastError := ''
    else
      FLastError := 'Already active with a different configuration.';
    Exit;
  end;
  FActive := True;
  AccessTick := 0;
  FDrainSucceeded := False;
  UpdateHTTP(APort, AToken, AHTTPEnabled);
  FLastError := '';
  Result := True;
end;

function TDAIBrokerIDE.Stop: Boolean;
begin
  Inc(StopCount);
  Events.Add('server-stop');
  FDeactivating := True;
  try
    if Assigned(OnStop) then
      OnStop();
    case FailureMode of
      1: begin FLastError := 'isolated drain failure'; Exit(False); end;
      2: raise EInvalidOperation.Create('isolated drain exception');
      3: begin FLastError := ''; Exit(False); end;
    end;
    FDrainSucceeded := True;
    FActive := False;
    FHTTPEnabled := False;
    FPort := 0;
    FToken := '';
    FLastError := '';
    Result := True;
  finally
    FDeactivating := False;
  end;
end;

end.
