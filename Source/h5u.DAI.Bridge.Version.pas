unit h5u.DAI.Bridge.Version;

{$WARN SYMBOL_PLATFORM OFF}

interface

uses
  h5u.DAI.Consts;

const
  CDAIBridgeMarkerPrefix = 'h5u.DAI.McpBridge/stdio-broker/1/';
  CDAIBridgeRegistrationMarker = CDAIBridgeMarkerPrefix + CDAIVersion;

function DAIBridgeVersionMatches(const AFileName: string): Boolean; overload;
function DAIBridgeVersionMatches(const AFileName: string; out ADetectedVersion: string): Boolean; overload;

implementation

uses
  System.SysUtils,
  Winapi.Windows;

const
  CBridgeFileName = 'DAI.McpBridge.exe';
  CMaximumBridgeSize = 64 * 1024 * 1024;
  CLoadAsImageResource = $20;
  CLoadAsDataFileExclusive = $40;

type
  PBridgeMarker = ^TBridgeMarker;
  TBridgeMarker = record
    Matched: Boolean;
    Version: array[0..31] of WideChar;
  end;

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
    on E: EArgumentException do
      Exit;
    on E: EOSError do
      Exit;
  end;
  if not SameText(ExtractFileName(LPath), CBridgeFileName) then
    Exit;
  // Check parent directories from the drive root before accessing child paths.
  for LIndex := 4 to Length(LPath) do
    if LPath[LIndex] = '\' then begin
      LAttributes := GetFileAttributesW(PWideChar(Copy(LPath, 1, LIndex - 1)));
      if (LAttributes = INVALID_FILE_ATTRIBUTES) or ((LAttributes and FILE_ATTRIBUTE_DIRECTORY) = 0) or ((LAttributes and FILE_ATTRIBUTE_REPARSE_POINT) <> 0) then
        Exit;
    end;
  Result := LPath;
end;

// Only expose numeric version components from the expected STDIO resource.
// This diagnostic never makes a non-matching marker acceptable.
procedure RememberVersion(const AChars: PWideChar; const ALength: DWORD; const AInfo: PBridgeMarker);
var
  I, LDots, LSize: Integer;
  LVersion: PWideChar;
begin
  if (ALength < Length(CDAIBridgeMarkerPrefix) + 5) or (ALength >= Length(CDAIBridgeMarkerPrefix) + Length(AInfo.Version)) then
    Exit;
  if not CompareMem(AChars, PWideChar(CDAIBridgeMarkerPrefix), Length(CDAIBridgeMarkerPrefix) * SizeOf(WideChar)) then
    Exit;
  LVersion := AChars + Length(CDAIBridgeMarkerPrefix);
  LSize := Integer(ALength) - Length(CDAIBridgeMarkerPrefix);
  LDots := 0;
  for I := 0 to LSize - 1 do
    if LVersion[I] = '.' then
    begin
      if (I = 0) or (I = LSize - 1) then
        Exit;
      if LVersion[I - 1] = '.' then
        Exit;
      Inc(LDots);
    end else if (LVersion[I] < '0') or (LVersion[I] > '9') then
      Exit;
  if LDots <> 2 then
    Exit;
  Move(LVersion^, AInfo.Version[0], LSize * SizeOf(WideChar));
  AInfo.Version[LSize] := #0;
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
  for LIndex := 1 to 16 do begin
    if LRemaining = 0 then
      Exit;
    LLength := PWord(LChars)^;
    Inc(LChars);
    Dec(LRemaining);
    if LLength > LRemaining then
      Exit;
    if LLength = DWORD(Length(CDAIBridgeRegistrationMarker)) then
      if CompareMem(LChars, PWideChar(CDAIBridgeRegistrationMarker), LLength * SizeOf(WideChar)) then begin
        PBridgeMarker(AContext).Matched := True;
        Exit(False);
      end;
    RememberVersion(LChars, LLength, PBridgeMarker(AContext));
    Inc(LChars, LLength);
    Dec(LRemaining, LLength);
  end;
end;

function DAIBridgeVersionMatches(const AFileName: string): Boolean;
var
  LDetected: string;
begin
  Result := DAIBridgeVersionMatches(AFileName, LDetected);
end;

function DAIBridgeVersionMatches(const AFileName: string; out ADetectedVersion: string): Boolean;
var
  LPath: string;
  LFile: THandle;
  LInfo: TByHandleFileInformation;
  LModule: HMODULE;
  LMarker: TBridgeMarker;
begin
  Result := False;
  ADetectedVersion := '';
  LPath := LocalBridgePath(AFileName);
  if LPath = '' then
    Exit;
  LFile := CreateFileW(PWideChar(LPath), GENERIC_READ, FILE_SHARE_READ, nil, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, 0);
  if LFile = INVALID_HANDLE_VALUE then
    Exit;
  try
    if not GetFileInformationByHandle(LFile, LInfo) then
      Exit;
    if ((LInfo.dwFileAttributes and (FILE_ATTRIBUTE_DIRECTORY or FILE_ATTRIBUTE_REPARSE_POINT)) <> 0)
      or (LInfo.nFileSizeHigh <> 0) or (LInfo.nFileSizeLow > CMaximumBridgeSize)
    then
      Exit;
    // Resource-only mapping neither resolves imports nor executes the executable.
    LModule := LoadLibraryExW(PWideChar(LPath), 0, CLoadAsImageResource or CLoadAsDataFileExclusive);
    if LModule = 0 then
      Exit;
    try
      LMarker := Default(TBridgeMarker);
      EnumResourceNamesW(LModule, RT_STRING, ENUMRESNAMEPROC(@InspectStringBlock), IntPtr(@LMarker));
      Result := LMarker.Matched;
      if Result then
        ADetectedVersion := CDAIVersion
      else
        ADetectedVersion := PWideChar(@LMarker.Version[0]);
    finally
      FreeLibrary(LModule);
    end;
  finally
    CloseHandle(LFile);
  end;
end;

end.
