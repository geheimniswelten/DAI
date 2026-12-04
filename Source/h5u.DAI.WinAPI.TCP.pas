unit h5u.DAI.WinAPI.TCP;

interface

type
  TDAITCPListenerOwner = record
    ProcessId: Cardinal;
    ProcessName: string;
    IsCurrentProcess: Boolean;
  end;

  TDAITCPListener = class sealed
  public
    class function TryFindIPv4Owner(const APort: Word; out AOwner: TDAITCPListenerOwner): Boolean; static;
    class function DescribeIPv4Owner(const APort: Word): string; static;
  end;

  TDAITCPPortProbe = class sealed
  private
    FStarted: Boolean;
  public
    constructor Create;
    destructor Destroy; override;
    function CanBindLoopback(const APort: Word): Boolean;
  end;

function TryFindIPv4PeerProcess(const ASocket: NativeUInt; out AProcessId: Cardinal): Boolean;

implementation

uses
  System.SysUtils,
  Winapi.Windows,
  Winapi.WinSock2;

const
  CAddressFamilyInet = 2;
  CErrorInsufficientBuffer = 122;
  CExclusiveAddressUse = -5;
  CIPv4Any = 0;
  CIPv4LoopbackNetworkOrder = $0100007F;
  CIPv4LoopbackHostOrder = $7F000001;
  CMaxProcessPathChars = 32768;
  CLoadLibrarySearchSystem32 = $00000800;
  CProcessQueryLimitedInformation = $1000;
  CTcpTableOwnerPidListener = 3;
  CTcpTableOwnerPidConnections = 4;
  CTcpStateEstablished = 5;
  CTcpStateLastAck = 10;

type
  TMibTcpRowOwnerPid = record
    State: DWORD;
    LocalAddress: DWORD;
    LocalPort: DWORD;
    RemoteAddress: DWORD;
    RemotePort: DWORD;
    OwningProcessId: DWORD;
  end;

  PMibTcpRowOwnerPid = ^TMibTcpRowOwnerPid;

  TGetExtendedTcpTable = function(ATcpTable: Pointer; var ASize: DWORD; AOrder: BOOL; AAddressFamily: Cardinal; ATableClass: Integer;
    AReserved: Cardinal): DWORD; stdcall;

  TQueryFullProcessImageNameW = function(AProcess: THandle; AFlags: DWORD; AFileName: PWideChar; var ASize: DWORD): BOOL; stdcall;

constructor TDAITCPPortProbe.Create;
var
  LData: Winapi.WinSock2.TWSAData;
  LError: Integer;
begin
  inherited Create;
  LError := Winapi.WinSock2.WSAStartup($0202, LData);
  if LError <> 0 then
    raise EOSError.CreateFmt('Winsock konnte nicht initialisiert werden (Fehler %d).', [LError]);
  FStarted := True;
end;

destructor TDAITCPPortProbe.Destroy;
begin
  if FStarted then
    Winapi.WinSock2.WSACleanup;
  inherited;
end;

function TDAITCPPortProbe.CanBindLoopback(const APort: Word): Boolean;
var
  LSocket: Winapi.WinSock2.TSocket;
  LAddress: Winapi.WinSock2.TSockAddrIn;
  LExclusive, LError: Integer;
begin
  LSocket := Winapi.WinSock2.socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
  if LSocket = INVALID_SOCKET then
    raise EOSError.CreateFmt('Der TCP-Prüfsocket konnte nicht erstellt werden (Winsock-Fehler %d).', [WSAGetLastError]);
  try
    LExclusive := 1;
    if setsockopt(LSocket, SOL_SOCKET, CExclusiveAddressUse, PAnsiChar(@LExclusive), SizeOf(LExclusive)) <> 0 then
      raise EOSError.CreateFmt('Der TCP-Prüfsocket konnte nicht geschützt werden (Winsock-Fehler %d).', [WSAGetLastError]);
    FillChar(LAddress, SizeOf(LAddress), 0);
    LAddress.sin_family := AF_INET;
    LAddress.sin_port := htons(APort);
    LAddress.sin_addr.S_addr := htonl($7F000001);
    Result := Winapi.WinSock2.bind(LSocket, Winapi.WinSock2.PSockAddr(@LAddress)^, SizeOf(LAddress)) = 0;
    if not Result then
    begin
      LError := WSAGetLastError;
      if (LError <> WSAEADDRINUSE) and (LError <> WSAEACCES) then
        raise EOSError.CreateFmt('Der TCP-Port %d konnte nicht geprüft werden (Winsock-Fehler %d).', [APort, LError]);
    end;
  finally
    closesocket(LSocket);
  end;
end;

function PortFromNetworkOrder(const APort: DWORD): Word;
var
  LPort: Word;
begin
  LPort := Word(APort and $FFFF);
  Result := Word(((LPort and $00FF) shl 8) or ((LPort and $FF00) shr 8));
end;

function IsRelevantLocalAddress(const AAddress: DWORD): Boolean;
begin
  Result := (AAddress = CIPv4Any) or (AAddress = CIPv4LoopbackNetworkOrder) or (AAddress = CIPv4LoopbackHostOrder);
end;

function TryGetProcessPath(const AProcessId: Cardinal; out AProcessPath: string): Boolean;
var
  LKernelModule: HMODULE;
  LProcess: THandle;
  LQueryFullProcessImageNameW: TQueryFullProcessImageNameW;
  LSize: DWORD;
begin
  Result := False;
  AProcessPath := '';
  LKernelModule := GetModuleHandle('kernel32.dll');
  if LKernelModule = 0 then
    Exit;

  LQueryFullProcessImageNameW := TQueryFullProcessImageNameW(GetProcAddress(LKernelModule, 'QueryFullProcessImageNameW'));
  if not Assigned(LQueryFullProcessImageNameW) then
    Exit;

  LProcess := OpenProcess(CProcessQueryLimitedInformation, False, AProcessId);
  if LProcess = 0 then
    Exit;
  try
    SetLength(AProcessPath, CMaxProcessPathChars);
    UniqueString(AProcessPath);
    LSize := Length(AProcessPath);
    if not LQueryFullProcessImageNameW(LProcess, 0, PWideChar(AProcessPath), LSize) then
    begin
      AProcessPath := '';
      Exit;
    end;

    SetLength(AProcessPath, LSize);
    Result := AProcessPath <> '';
  finally
    CloseHandle(LProcess);
  end;
end;

class function TDAITCPListener.DescribeIPv4Owner(const APort: Word): string;
var
  LOwner: TDAITCPListenerOwner;
begin
  try
    if not TryFindIPv4Owner(APort, LOwner) then
      Exit('Der belegende Prozess konnte über die Windows-TCP-Tabelle nicht ermittelt werden.');

    if LOwner.ProcessName <> '' then
      Result := Format('Listener: PID %d, Prozess %s.', [LOwner.ProcessId, LOwner.ProcessName])
    else
      Result := Format('Listener: PID %d; der Prozessname konnte nicht gelesen werden.', [LOwner.ProcessId]);

    if LOwner.IsCurrentProcess then
      Result := Result + ' Die PID gehört zur aktuellen Delphi-IDE-Instanz; das verantwortliche Package oder Plugin ist über die TCP-Tabelle nicht ermittelbar.';
  except
    on E: Exception do
      Result := Format('Der belegende Prozess konnte nicht ermittelt werden: %s: %s', [E.ClassName, E.Message]);
  end;
end;

function ReadIPv4Table(ATableClass: Integer; out ABuffer: TBytes; out ACount: DWORD): Boolean;
var
  LAttempt: Integer;
  LError: DWORD;
  LGetExtendedTcpTable: TGetExtendedTcpTable;
  LModule: HMODULE;
  LRequiredSize: UInt64;
  LSize: DWORD;
begin
  Result := False;
  LModule := LoadLibraryEx('iphlpapi.dll', 0, CLoadLibrarySearchSystem32);
  if LModule = 0 then
    Exit;
  try
    LGetExtendedTcpTable := TGetExtendedTcpTable(GetProcAddress(LModule, 'GetExtendedTcpTable'));
    if not Assigned(LGetExtendedTcpTable) then
      Exit;

    LSize := 0;
    LError := LGetExtendedTcpTable(nil, LSize, False, CAddressFamilyInet, ATableClass, 0);
    if (LError <> ERROR_SUCCESS) and (LError <> CErrorInsufficientBuffer) then
      Exit;
    for LAttempt := 1 to 3 do
    begin
      if (LSize < SizeOf(DWORD)) or (LSize > DWORD(MaxInt)) then
        Exit;
      SetLength(ABuffer, LSize);
      LError := LGetExtendedTcpTable(@ABuffer[0], LSize, False, CAddressFamilyInet, ATableClass, 0);
      if LError <> CErrorInsufficientBuffer then
        Break;
    end;
    if LError <> ERROR_SUCCESS then
      Exit;
    ACount := PDWORD(@ABuffer[0])^;
    LRequiredSize := UInt64(SizeOf(DWORD)) + UInt64(ACount) * UInt64(SizeOf(TMibTcpRowOwnerPid));
    Result := (LRequiredSize <= UInt64(LSize)) and (LRequiredSize <= UInt64(Length(ABuffer)));
  finally
    FreeLibrary(LModule);
  end;
end;

function TcpRow(const ABuffer: TBytes; AIndex: DWORD): PMibTcpRowOwnerPid;
begin
  Result := PMibTcpRowOwnerPid(NativeUInt(@ABuffer[0]) + SizeOf(DWORD) + NativeUInt(AIndex) * SizeOf(TMibTcpRowOwnerPid));
end;

class function TDAITCPListener.TryFindIPv4Owner(const APort: Word; out AOwner: TDAITCPListenerOwner): Boolean;
var
  LBuffer: TBytes;
  LCount, LIndex: DWORD;
  LProcessPath: string;
  LRow: PMibTcpRowOwnerPid;
begin
  Result := False;
  AOwner := Default(TDAITCPListenerOwner);
  if not ReadIPv4Table(CTcpTableOwnerPidListener, LBuffer, LCount) then
    Exit;
  for LIndex := 1 to LCount do
  begin
    LRow := TcpRow(LBuffer, LIndex - 1);
    if (PortFromNetworkOrder(LRow.LocalPort) = APort) and IsRelevantLocalAddress(LRow.LocalAddress) then
    begin
      AOwner.ProcessId := LRow.OwningProcessId;
      AOwner.IsCurrentProcess := AOwner.ProcessId = GetCurrentProcessId;
      if TryGetProcessPath(AOwner.ProcessId, LProcessPath) then
        AOwner.ProcessName := ExtractFileName(LProcessPath)
      else if AOwner.IsCurrentProcess then
        AOwner.ProcessName := ExtractFileName(ParamStr(0));
      Exit(True);
    end;
  end;
end;

function TryFindIPv4PeerProcess(const ASocket: NativeUInt; out AProcessId: Cardinal): Boolean;
var
  LLocal, LRemote: TSockAddrIn;
  LSize: Integer;
  LBuffer: TBytes;
  LCount, LIndex: DWORD;
  LRow: PMibTcpRowOwnerPid;
begin
  Result := False;
  AProcessId := 0;
  LSize := SizeOf(LLocal);
  if (getsockname(TSocket(ASocket), TSockAddr(LLocal), LSize) <> 0) or (LSize <> SizeOf(LLocal)) or (LLocal.sin_family <> AF_INET) then
    Exit;
  LSize := SizeOf(LRemote);
  if (getpeername(TSocket(ASocket), TSockAddr(LRemote), LSize) <> 0) or (LSize <> SizeOf(LRemote)) or (LRemote.sin_family <> AF_INET) then
    Exit;
  if not ReadIPv4Table(CTcpTableOwnerPidConnections, LBuffer, LCount) then
    Exit;

  // The accepted server and client each have a row. Match the client's reversed four-tuple.
  for LIndex := 1 to LCount do
  begin
    LRow := TcpRow(LBuffer, LIndex - 1);
    if (LRow.State >= CTcpStateEstablished) and (LRow.State <= CTcpStateLastAck) and
      (LRow.LocalAddress = LRemote.sin_addr.S_addr) and (Word(LRow.LocalPort) = LRemote.sin_port) and
      (LRow.RemoteAddress = LLocal.sin_addr.S_addr) and (Word(LRow.RemotePort) = LLocal.sin_port) then
    begin
      if (LRow.OwningProcessId = 0) or ((AProcessId <> 0) and (AProcessId <> LRow.OwningProcessId)) then
        Exit(False);
      AProcessId := LRow.OwningProcessId;
    end;
  end;
  Result := AProcessId <> 0;
end;

end.
