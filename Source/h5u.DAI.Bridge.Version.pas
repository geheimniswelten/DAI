unit h5u.DAI.Bridge.Version;

{$WARN SYMBOL_PLATFORM OFF}

interface

uses
  h5u.DAI.Consts;

const
  CDAIBridgeRegistrationMarker = 'h5u.DAI.McpBridge/stdio-broker/1/' + CDAIVersion;

function DAIBridgeVersionMatches(const AFileName: string): Boolean;

implementation

uses
  System.SysUtils,
  Winapi.Windows;

const
  CBridgeFileName = 'DAI.McpBridge.exe';
  CMaximumBridgeSize = 64 * 1024 * 1024;
  CLoadAsImageResource = $20;
  CLoadAsDataFileExclusive = $40;

function LocalBridgePath(const AFileName: string): string;
var
  LPath: string;
  LIndex: Integer;
  LAttributes: DWORD;
begin
  Result := '';
  LPath := StringReplace(AFileName, '/', '\', [rfReplaceAll]);
  if Length(LPath) < 4 then
    Exit;
  if not CharInSet(LPath[1], ['A'..'Z', 'a'..'z']) or (Copy(LPath, 2, 2) <> ':\') then
    Exit;
  if (Pos(#0, LPath) > 0) or (Pos(':', Copy(LPath, 4, MaxInt)) > 0) then
    Exit;
  if GetDriveTypeW(PWideChar(Copy(LPath, 1, 3))) <> DRIVE_FIXED then
    Exit;
  try
    LPath := ExpandFileName(LPath);
  except
    on E: EArgumentException do Exit;
    on E: EOSError do Exit;
  end;
  if not SameText(ExtractFileName(LPath), CBridgeFileName) then
    Exit;
  // Check parent directories from the drive root before accessing child paths.
  for LIndex := 4 to Length(LPath) do
    if LPath[LIndex] = '\' then
    begin
      LAttributes := GetFileAttributesW(PWideChar(Copy(LPath, 1, LIndex - 1)));
      if (LAttributes = INVALID_FILE_ATTRIBUTES) or ((LAttributes and FILE_ATTRIBUTE_DIRECTORY) = 0) or
        ((LAttributes and FILE_ATTRIBUTE_REPARSE_POINT) <> 0) then
        Exit;
    end;
  Result := LPath;
end;

function InspectStringBlock(AModule: HMODULE; AType, AName: PWideChar; AContext: IntPtr): BOOL; stdcall;
var
  LResource: HRSRC;
  LHandle: HGLOBAL;
  LChars: PWideChar;
  LSize, LRemaining, LLength: DWORD;
  LIndex: Integer;
begin
  Result := True;
  LResource := FindResourceW(AModule, AName, AType);
  if LResource = 0 then
    Exit;
  LSize := SizeofResource(AModule, LResource);
  if (LSize < SizeOf(Word)) or Odd(LSize) then
    Exit;
  LHandle := LoadResource(AModule, LResource);
  if LHandle = 0 then
    Exit;
  LChars := LockResource(LHandle);
  if not Assigned(LChars) then
    Exit;
  LRemaining := LSize div SizeOf(WideChar);
  // An RT_STRING block stores 16 length-prefixed UTF-16 strings.
  for LIndex := 1 to 16 do
  begin
    if LRemaining = 0 then
      Exit;
    LLength := PWord(LChars)^;
    Inc(LChars);
    Dec(LRemaining);
    if LLength > LRemaining then
      Exit;
    if LLength = DWORD(Length(CDAIBridgeRegistrationMarker)) then
      if CompareMem(LChars, PWideChar(CDAIBridgeRegistrationMarker), LLength * SizeOf(WideChar)) then
      begin
        PBoolean(AContext)^ := True;
        Exit(False);
      end;
    Inc(LChars, LLength);
    Dec(LRemaining, LLength);
  end;
end;

function DAIBridgeVersionMatches(const AFileName: string): Boolean;
var
  LPath: string;
  LFile: THandle;
  LInfo: TByHandleFileInformation;
  LModule: HMODULE;
  LFound: Boolean;
begin
  Result := False;
  LPath := LocalBridgePath(AFileName);
  if LPath = '' then
    Exit;
  LFile := CreateFileW(PWideChar(LPath), GENERIC_READ, FILE_SHARE_READ, nil, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, 0);
  if LFile = INVALID_HANDLE_VALUE then
    Exit;
  try
    if not GetFileInformationByHandle(LFile, LInfo) then
      Exit;
    if ((LInfo.dwFileAttributes and (FILE_ATTRIBUTE_DIRECTORY or FILE_ATTRIBUTE_REPARSE_POINT)) <> 0) or
      (LInfo.nFileSizeHigh <> 0) or (LInfo.nFileSizeLow > CMaximumBridgeSize) then
      Exit;
    // Resource-only mapping neither resolves imports nor executes the executable.
    LModule := LoadLibraryExW(PWideChar(LPath), 0, CLoadAsImageResource or CLoadAsDataFileExclusive);
    if LModule = 0 then
      Exit;
    try
      LFound := False;
      EnumResourceNamesW(LModule, RT_STRING, ENUMRESNAMEPROC(@InspectStringBlock), IntPtr(@LFound));
      Result := LFound;
    finally
      FreeLibrary(LModule);
    end;
  finally
    CloseHandle(LFile);
  end;
end;

end.
