unit h5u.DAI.Broker.Pipe;

interface

uses
  System.JSON;

type
  TDAIBrokerPipeHandler = reference to function(const ARequest: TJSONObject; APeerPid: Cardinal): TJSONObject;

procedure RunDAIBrokerPipe(const AHandler: TDAIBrokerPipeHandler);
function DAIBrokerPipeRequest(const ARequest: TJSONObject; const ATimeoutMs: Cardinal = 5000): TJSONObject;
function EnsureDAIBroker(const AExecutable: string; const ATimeoutMs: Cardinal = 5000): Boolean;
function DAIProcessSharesBrokerLogon(const AProcessId: Cardinal): Boolean;

implementation

uses
  System.Classes,
  System.SysUtils,
  Winapi.Windows;

const
  CBrokerExecutable = 'DAI.McpBridge.exe';
  CBrokerPipePrefix = '\\.\pipe\DAI.Broker.';
  CPipeInstanceCount = 24;
  CPipeBufferSize = 64 * 1024;
  CMaxFrameBytes = 32 * 1024 * 1024;
  CServerIOTimeoutMs = 10000;
  CReplyDrainTimeoutMs = 5000;
  CStartupPollMs = 25;
  CCreateOnlyFirstInstance = $00080000;
  CCreateBreakawayFromJob = $01000000;
  CRejectRemoteClients = $00000008;
  CClientAccess = $00100003; // SYNCHRONIZE, FILE_READ_DATA and FILE_WRITE_DATA.
  CServerAccess = $0012019F; // FILE_GENERIC_READ and FILE_GENERIC_WRITE, including FILE_CREATE_PIPE_INSTANCE.
  CProcessQueryLimitedInformation = $1000;
  CSecurityIdentification = $00010000;
  CSecuritySQOSPresent = $00100000;

type
  TLogonIdentity = record
    SessionId: DWORD;
    LogonSid: string;
    function PipeName: string;
  end;

  EDAIBrokerPipe = class(Exception);

  TDAIBrokerPipeWorker = class(TThread)
  private
    FPipe: THandle;
    FStopEvent: THandle;
    FIOEvent: THandle;
    FIdentity: TLogonIdentity;
    FHandler: TDAIBrokerPipeHandler;
    function ConnectClient: Boolean;
    procedure ServeClient;
  protected
    procedure Execute; override;
  public
    constructor Create(APipe, AStopEvent: THandle; const AIdentity: TLogonIdentity; const AHandler: TDAIBrokerPipeHandler);
    destructor Destroy; override;
  end;

function ConvertStringSecurityDescriptorToSecurityDescriptorW(AString: LPCWSTR; ARevision: DWORD; out ADescriptor: Pointer; ASize: PDWORD): BOOL; stdcall;
  external 'advapi32.dll';
function QueryFullProcessImageNameW(AProcess: THandle; AFlags: DWORD; APath: LPWSTR; var ASize: DWORD): BOOL; stdcall;
  external 'kernel32.dll';

function TLogonIdentity.PipeName: string;
begin
  Result := CBrokerPipePrefix + UIntToStr(SessionId) + '.' + LogonSid;
end;

function ProcessIdentity(AProcess: THandle; out AIdentity: TLogonIdentity): Boolean;
var
  LBuffer: TBytes;
  LLength: DWORD;
  LSessionId: DWORD;
  LSid: LPWSTR;
  LToken: THandle;
  LGroups: PTokenGroups;
begin
  Result := False;
  if not OpenProcessToken(AProcess, TOKEN_QUERY, LToken) then
    Exit;
  try
    if not GetTokenInformation(LToken, TokenSessionId, @LSessionId, SizeOf(LSessionId), LLength) then
      Exit;
    LLength := 0;
    if GetTokenInformation(LToken, TokenLogonSid, nil, 0, LLength) then
      Exit;
    if GetLastError <> ERROR_INSUFFICIENT_BUFFER then
      Exit;
    if LLength < SizeOf(TTokenGroups) then
      Exit;
    SetLength(LBuffer, LLength);
    LGroups := PTokenGroups(@LBuffer[0]);
    if not GetTokenInformation(LToken, TokenLogonSid, LGroups, LLength, LLength) then
      Exit;
    if LGroups.GroupCount <> 1 then
      Exit;
    if not ConvertSidToStringSid(LGroups.Groups[0].Sid, LSid) then
      Exit;
    try
      AIdentity.SessionId := LSessionId;
      AIdentity.LogonSid := LSid;
      Result := True;
    finally
      LocalFree(HLOCAL(LSid));
    end;
  finally
    CloseHandle(LToken);
  end;
end;

function CurrentIdentity: TLogonIdentity;
begin
  if not ProcessIdentity(GetCurrentProcess, Result) then
    raise EDAIBrokerPipe.Create('Cannot determine the Windows logon identity for the DAI broker pipe.');
end;

function IsRunningBrokerImage(const AName: string): Boolean;
const
  CBackup = CBrokerExecutable + '.deleted';
var
  LNumber: string;
  LValue: Integer;
begin
  // QueryFullProcessImageName reports the new name after an in-use EXE
  // was moved. Only the exact backup names of this build are valid peers.
  if SameText(AName, CBrokerExecutable) or SameText(AName, CBackup) then
    Exit(True);
  if not AName.StartsWith(CBackup, True) then
    Exit(False);
  LNumber := Copy(AName, Length(CBackup) + 1, MaxInt);
  Result := TryStrToInt(LNumber, LValue) and (LValue >= 2) and (IntToStr(LValue) = LNumber);
end;

function IsBrokerProcess(AProcess: THandle): Boolean;
var
  LPath: string;
  LLength: DWORD;
begin
  LLength := 32768;
  SetLength(LPath, LLength);
  if not QueryFullProcessImageNameW(AProcess, 0, PWideChar(LPath), LLength) then
    Exit(False);
  SetLength(LPath, LLength);
  Result := IsRunningBrokerImage(ExtractFileName(LPath));
end;

function VerifiedProcess(AProcessId: DWORD; const AIdentity: TLogonIdentity; ARequireBrokerImage: Boolean): Boolean;
var
  LPeer: TLogonIdentity;
  LProcess: THandle;
begin
  Result := False;
  if AProcessId = 0 then
    Exit;
  LProcess := OpenProcess(CProcessQueryLimitedInformation, False, AProcessId);
  if LProcess = 0 then
    Exit;
  try
    if not ProcessIdentity(LProcess, LPeer) then
      Exit;
    Result := (LPeer.SessionId = AIdentity.SessionId) and (LPeer.LogonSid = AIdentity.LogonSid);
    if Result and ARequireBrokerImage then
      Result := IsBrokerProcess(LProcess);
  finally
    CloseHandle(LProcess);
  end;
end;

function DAIProcessSharesBrokerLogon(const AProcessId: Cardinal): Boolean;
var
  LIdentity: TLogonIdentity;
begin
  if not ProcessIdentity(GetCurrentProcess, LIdentity) then
    Exit(False);
  Result := VerifiedProcess(AProcessId, LIdentity, False);
end;

function VerifiedPeer(APipe: THandle; const AIdentity: TLogonIdentity; AIsServer: Boolean; out APeerPid: DWORD): Boolean;
var
  LPipeSessionId: DWORD;
begin
  Result := False;
  if AIsServer then
  begin
    if not GetNamedPipeClientProcessId(APipe, APeerPid) or not GetNamedPipeClientSessionId(APipe, LPipeSessionId) then
      Exit;
  end
  else if not GetNamedPipeServerProcessId(APipe, APeerPid) or not GetNamedPipeServerSessionId(APipe, LPipeSessionId) then
    Exit;
  Result := (LPipeSessionId = AIdentity.SessionId) and VerifiedProcess(APeerPid, AIdentity, not AIsServer);
end;

function RemainingMs(ADeadline: UInt64): DWORD;
var
  LNow: UInt64;
begin
  LNow := GetTickCount64;
  if ADeadline <= LNow then
    Exit(0);
  if ADeadline - LNow >= INFINITE then
    Exit(INFINITE - 1);
  Result := DWORD(ADeadline - LNow);
end;

procedure CancelAndDrain(APipe: THandle; var AOverlapped: TOverlapped);
var
  LTransferred: DWORD;
begin
  CancelIoEx(APipe, @AOverlapped);
  // The driver must release both the buffer and the OVERLAPPED before the caller can return.
  GetOverlappedResult(APipe, AOverlapped, LTransferred, True);
end;

procedure TransferBytes(APipe, AEvent: THandle; ABuffer: Pointer; ASize: DWORD; ADeadline: UInt64; AWrite: Boolean);
var
  LOverlapped: TOverlapped;
  LPosition: PByte;
  LSize, LTransferred: DWORD;
  LWaitResult: DWORD;
  LComplete: BOOL;
begin
  LPosition := ABuffer;
  LSize := ASize;
  while LSize > 0 do
  begin
    if RemainingMs(ADeadline) = 0 then
      raise EDAIBrokerPipe.Create('DAI broker pipe I/O timed out.');

    LOverlapped := Default(TOverlapped);
    LOverlapped.hEvent := AEvent;
    ResetEvent(AEvent);
    LTransferred := 0;
    if AWrite then
      LComplete := WriteFile(APipe, LPosition^, LSize, LTransferred, @LOverlapped)
    else
      LComplete := ReadFile(APipe, LPosition^, LSize, LTransferred, @LOverlapped);

    if not LComplete then
    begin
      if GetLastError <> ERROR_IO_PENDING then
        RaiseLastOSError;
      LWaitResult := WaitForSingleObject(AEvent, RemainingMs(ADeadline));
      if LWaitResult <> WAIT_OBJECT_0 then
      begin
        CancelAndDrain(APipe, LOverlapped);
        raise EDAIBrokerPipe.Create('DAI broker pipe I/O did not complete before its deadline.');
      end;
      if not GetOverlappedResult(APipe, LOverlapped, LTransferred, False) then
        RaiseLastOSError;
    end;

    if LTransferred = 0 then
      raise EDAIBrokerPipe.Create('The DAI broker pipe closed during a frame.');
    Inc(LPosition, LTransferred);
    Dec(LSize, LTransferred);
  end;
end;

function ReadFrame(APipe, AEvent: THandle; ADeadline: UInt64): TJSONObject;
var
  LSize: DWORD;
  LBytes: TBytes;
  LJson: TJSONValue;
begin
  // DWORD is little-endian on Windows x86 and x64.
  TransferBytes(APipe, AEvent, @LSize, SizeOf(LSize), ADeadline, False);
  if (LSize = 0) or (LSize > CMaxFrameBytes) then
    raise EDAIBrokerPipe.Create('Invalid DAI broker frame length.');

  SetLength(LBytes, LSize);
  TransferBytes(APipe, AEvent, @LBytes[0], LSize, ADeadline, False);
  if MultiByteToWideChar(CP_UTF8, Winapi.Windows.MB_ERR_INVALID_CHARS, PAnsiChar(@LBytes[0]), LSize, nil, 0) = 0 then
    raise EDAIBrokerPipe.Create('Invalid UTF-8 in the DAI broker pipe frame.');
  LJson := TJSONObject.ParseJSONValue(LBytes, 0, [TJSONValue.TJSONParseOption.IsUTF8, TJSONValue.TJSONParseOption.UseBool]);
  if not (LJson is TJSONObject) then
  begin
    LJson.Free;
    raise EDAIBrokerPipe.Create('The DAI broker frame must contain a JSON object.');
  end;
  Result := TJSONObject(LJson);
end;

procedure WriteFrame(APipe, AEvent: THandle; ADeadline: UInt64; const AValue: TJSONObject);
var
  LSize: DWORD;
  LBytes: TBytes;
  LText: string;
begin
  if not Assigned(AValue) then
    raise EDAIBrokerPipe.Create('The DAI broker frame must contain a JSON object.');
  LText := AValue.ToJSON;
  if TEncoding.UTF8.GetByteCount(LText) > CMaxFrameBytes then
    raise EDAIBrokerPipe.Create('The DAI broker frame exceeds the size limit.');
  LBytes := TEncoding.UTF8.GetBytes(LText);
  LSize := Length(LBytes);
  TransferBytes(APipe, AEvent, @LSize, SizeOf(LSize), ADeadline, True);
  TransferBytes(APipe, AEvent, @LBytes[0], LSize, ADeadline, True);
end;

constructor TDAIBrokerPipeWorker.Create(APipe, AStopEvent: THandle; const AIdentity: TLogonIdentity; const AHandler: TDAIBrokerPipeHandler);
begin
  inherited Create(True);
  FPipe := APipe;
  FStopEvent := AStopEvent;
  FIdentity := AIdentity;
  FHandler := AHandler;
  FIOEvent := CreateEvent(nil, True, False, nil);
  if FIOEvent = 0 then
    RaiseLastOSError;
end;

destructor TDAIBrokerPipeWorker.Destroy;
begin
  inherited;
  if FIOEvent <> 0 then
    CloseHandle(FIOEvent);
end;

function TDAIBrokerPipeWorker.ConnectClient: Boolean;
var
  LOverlapped: TOverlapped;
  LHandles: array[0..1] of THandle;
  LTransferred: DWORD;
  LError: DWORD;
  LWaitResult: DWORD;
begin
  LOverlapped := Default(TOverlapped);
  LOverlapped.hEvent := FIOEvent;
  ResetEvent(FIOEvent);
  if ConnectNamedPipe(FPipe, @LOverlapped) then
    Exit(True);

  LError := GetLastError;
  if LError = ERROR_PIPE_CONNECTED then
    Exit(True);
  if LError = ERROR_NO_DATA then
    Exit(False);
  if LError <> ERROR_IO_PENDING then
    RaiseLastOSError(LError);

  LHandles[0] := FStopEvent;
  LHandles[1] := FIOEvent;
  LWaitResult := WaitForMultipleObjects(Length(LHandles), @LHandles[0], False, INFINITE);
  if LWaitResult <> WAIT_OBJECT_0 + 1 then
  begin
    CancelAndDrain(FPipe, LOverlapped);
    if LWaitResult <> WAIT_OBJECT_0 then
      raise EDAIBrokerPipe.Create('The DAI broker listener wait failed.');
    Exit(False);
  end;
  Result := GetOverlappedResult(FPipe, LOverlapped, LTransferred, False);
end;

procedure TDAIBrokerPipeWorker.ServeClient;
var
  LPeerPid: DWORD;
  LRequest: TJSONObject;
  LReply: TJSONObject;
  LUnused: Byte;
begin
  if not VerifiedPeer(FPipe, FIdentity, True, LPeerPid) then
    Exit;
  LRequest := ReadFrame(FPipe, FIOEvent, GetTickCount64 + CServerIOTimeoutMs);
  try
    LReply := FHandler(LRequest, LPeerPid);
    try
      WriteFrame(FPipe, FIOEvent, GetTickCount64 + CServerIOTimeoutMs, LReply);
      // The client closes its end after reading the response. Waiting here avoids discarding unread bytes
      // with DisconnectNamedPipe, while a client that stalls still has a bounded drain deadline.
      TransferBytes(FPipe, FIOEvent, @LUnused, SizeOf(LUnused), GetTickCount64 + CReplyDrainTimeoutMs, False);
    finally
      if LReply <> LRequest then
        LReply.Free;
    end;
  finally
    LRequest.Free;
  end;
end;

procedure TDAIBrokerPipeWorker.Execute;
begin
  try
    while not Terminated and (WaitForSingleObject(FStopEvent, 0) = WAIT_TIMEOUT) do
    begin
      try
        if ConnectClient then
        begin
          try
            ServeClient;
          except
            // A malformed frame, failing handler, or disconnected client affects only this connection.
            on E: Exception do
              ;
          end;
        end;
      finally
        DisconnectNamedPipe(FPipe);
      end;
    end;
  except
    SetEvent(FStopEvent);
  end;
end;

procedure RunDAIBrokerPipe(const AHandler: TDAIBrokerPipeHandler);
var
  LIdentity: TLogonIdentity;
  LSecurity: TSecurityAttributes;
  LDescriptor: Pointer;
  LPipes: array[0..CPipeInstanceCount - 1] of THandle;
  LWorkers: array[0..CPipeInstanceCount - 1] of TDAIBrokerPipeWorker;
  LPipeName, LSecurityText: string;
  LOpenMode, LError: DWORD;
  LStopEvent: THandle;
  I: Integer;
begin
  if not Assigned(AHandler) then
    raise EArgumentNilException.Create('AHandler');
  LIdentity := CurrentIdentity;
  LPipeName := LIdentity.PipeName;
  LSecurityText := Format('D:P(A;;0x%.8x;;;%s)', [CServerAccess, LIdentity.LogonSid]);
  if not ConvertStringSecurityDescriptorToSecurityDescriptorW(PWideChar(LSecurityText), 1, LDescriptor, nil) then
    RaiseLastOSError;
  LSecurity := Default(TSecurityAttributes);
  LSecurity.nLength := SizeOf(LSecurity);
  LSecurity.lpSecurityDescriptor := LDescriptor;

  LStopEvent := 0;
  for I := Low(LPipes) to High(LPipes) do
  begin
    LPipes[I] := INVALID_HANDLE_VALUE;
    LWorkers[I] := nil;
  end;
  try
    LStopEvent := CreateEvent(nil, True, False, nil);
    if LStopEvent = 0 then
      RaiseLastOSError;

    for I := Low(LPipes) to High(LPipes) do
    begin
      LOpenMode := PIPE_ACCESS_DUPLEX or FILE_FLAG_OVERLAPPED;
      if I = Low(LPipes) then
        LOpenMode := LOpenMode or CCreateOnlyFirstInstance;
      LPipes[I] := CreateNamedPipe(PWideChar(LPipeName), LOpenMode, CRejectRemoteClients or PIPE_TYPE_BYTE or PIPE_READMODE_BYTE or PIPE_WAIT,
        CPipeInstanceCount, CPipeBufferSize, CPipeBufferSize, CServerIOTimeoutMs, @LSecurity);
      if LPipes[I] = INVALID_HANDLE_VALUE then
      begin
        LError := GetLastError;
        if (I = Low(LPipes)) and (LError = ERROR_ACCESS_DENIED) then
          Exit;
        RaiseLastOSError(LError);
      end;
      LWorkers[I] := TDAIBrokerPipeWorker.Create(LPipes[I], LStopEvent, LIdentity, AHandler);
    end;

    for I := Low(LWorkers) to High(LWorkers) do
      LWorkers[I].Start;
    if WaitForSingleObject(LStopEvent, INFINITE) <> WAIT_OBJECT_0 then
      RaiseLastOSError;
  finally
    if LStopEvent <> 0 then
      SetEvent(LStopEvent);
    for I := Low(LWorkers) to High(LWorkers) do
    begin
      LWorkers[I].Free;
      if LPipes[I] <> INVALID_HANDLE_VALUE then
        CloseHandle(LPipes[I]);
    end;
    if LStopEvent <> 0 then
      CloseHandle(LStopEvent);
    LocalFree(HLOCAL(LDescriptor));
  end;
end;

function OpenBrokerPipe(const AIdentity: TLogonIdentity; const APipeName: string; out AError: DWORD): THandle;
var
  LPeerPid: DWORD;
begin
  Result := CreateFile(PWideChar(APipeName), CClientAccess, 0, nil, OPEN_EXISTING,
    FILE_FLAG_OVERLAPPED or CSecuritySQOSPresent or CSecurityIdentification, 0);
  if Result = INVALID_HANDLE_VALUE then
  begin
    AError := GetLastError;
    Exit;
  end;
  if not VerifiedPeer(Result, AIdentity, False, LPeerPid) then
  begin
    CloseHandle(Result);
    AError := ERROR_ACCESS_DENIED;
    Exit(INVALID_HANDLE_VALUE);
  end;
  AError := ERROR_SUCCESS;
end;

function ExchangeFrame(APipe: THandle; const ARequest: TJSONObject; ADeadline: UInt64): TJSONObject;
var
  LEvent: THandle;
begin
  LEvent := CreateEvent(nil, True, False, nil);
  if LEvent = 0 then
    RaiseLastOSError;
  try
    WriteFrame(APipe, LEvent, ADeadline, ARequest);
    Result := ReadFrame(APipe, LEvent, ADeadline);
  finally
    CloseHandle(LEvent);
  end;
end;

function DAIBrokerPipeRequest(const ARequest: TJSONObject; const ATimeoutMs: Cardinal): TJSONObject;
var
  LIdentity: TLogonIdentity;
  LPipe: THandle;
  LPipeName: string;
  LError, LRemaining: DWORD;
  LDeadline: UInt64;
begin
  Result := nil;
  LDeadline := GetTickCount64 + ATimeoutMs;
  LIdentity := CurrentIdentity;
  LPipeName := LIdentity.PipeName;
  repeat
    LPipe := OpenBrokerPipe(LIdentity, LPipeName, LError);
    if LPipe <> INVALID_HANDLE_VALUE then
    begin
      try
        Exit(ExchangeFrame(LPipe, ARequest, LDeadline));
      finally
        CloseHandle(LPipe);
      end;
    end;
    LRemaining := RemainingMs(LDeadline);
    if (LError <> ERROR_PIPE_BUSY) or (LRemaining = 0) or not WaitNamedPipe(PWideChar(LPipeName), LRemaining) then
      Exit;
  until RemainingMs(LDeadline) = 0;
end;

function StartBroker(const AExecutable: string): Boolean;
var
  LExecutable, LCommandLine, LDirectory: string;
  LStartup: TStartupInfoW;
  LProcess: TProcessInformation;
  LAttributes: DWORD;

  function TryLaunch(AFlags: DWORD): Boolean;
  begin
    LCommandLine := '"' + LExecutable + '" --broker';
    UniqueString(LCommandLine);
    LProcess := Default(TProcessInformation);
    Result := CreateProcessW(PWideChar(LExecutable), PWideChar(LCommandLine), nil, nil, False, CREATE_NO_WINDOW or AFlags,
      nil, PWideChar(LDirectory), LStartup, LProcess);
  end;

begin
  Result := False;
  if (Length(AExecutable) < 4) or (AExecutable[2] <> ':') or (AExecutable[3] <> '\') or
    (Pos('"', AExecutable) > 0) or (Pos(#0, AExecutable) > 0) then
    Exit;
  LExecutable := ExpandFileName(AExecutable);
  if not SameText(ExtractFileName(LExecutable), CBrokerExecutable) then
    Exit;
  LAttributes := GetFileAttributes(PWideChar(LExecutable));
  if (LAttributes = INVALID_FILE_ATTRIBUTES) or ((LAttributes and FILE_ATTRIBUTE_DIRECTORY) <> 0) then
    Exit;

  LDirectory := ExtractFileDir(LExecutable);
  LStartup := Default(TStartupInfoW);
  LStartup.cb := SizeOf(LStartup);
  LStartup.dwFlags := STARTF_USESHOWWINDOW;
  LStartup.wShowWindow := SW_HIDE;
  // An IDE or STDIO host can belong to a job that permits explicitly detached children.
  if not TryLaunch(CCreateBreakawayFromJob) then
    if not TryLaunch(0) then
      Exit;
  CloseHandle(LProcess.hThread);
  CloseHandle(LProcess.hProcess);
  Result := True;
end;

function ProbeBroker(APipe: THandle; ADeadline: UInt64): Boolean;
var
  LPing, LReply: TJSONObject;
begin
  LPing := TJSONObject.Create;
  try
    LPing.AddPair('op', 'ping');
    LReply := ExchangeFrame(APipe, LPing, ADeadline);
    try
      Result := LReply.GetValue<Boolean>('ok', False);
    finally
      LReply.Free;
    end;
  finally
    LPing.Free;
  end;
end;

function EnsureDAIBroker(const AExecutable: string; const ATimeoutMs: Cardinal): Boolean;
var
  LIdentity: TLogonIdentity;
  LPipe: THandle;
  LPipeName: string;
  LError, LRemaining: DWORD;
  LDeadline: UInt64;
  LStarted: Boolean;
begin
  Result := False;
  LDeadline := GetTickCount64 + ATimeoutMs;
  LIdentity := CurrentIdentity;
  LPipeName := LIdentity.PipeName;
  LStarted := False;
  repeat
    LPipe := OpenBrokerPipe(LIdentity, LPipeName, LError);
    if LPipe <> INVALID_HANDLE_VALUE then
    begin
      try
        try
          Exit(ProbeBroker(LPipe, LDeadline));
        except
          on E: Exception do
            Exit(False);
        end;
      finally
        CloseHandle(LPipe);
      end;
    end;
    if (LError <> ERROR_FILE_NOT_FOUND) and (LError <> ERROR_PIPE_BUSY) then
      Exit;
    LRemaining := RemainingMs(LDeadline);
    if LRemaining = 0 then
      Exit;
    if not LStarted and (LError = ERROR_FILE_NOT_FOUND) then
    begin
      if not StartBroker(AExecutable) then
        Exit;
      LStarted := True;
    end;
    if LRemaining > CStartupPollMs then
      LRemaining := CStartupPollMs;
    Sleep(LRemaining);
  until RemainingMs(LDeadline) = 0;
end;

end.
