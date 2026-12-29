unit h5u.DAI.Permissions.FileGuard;

{$WARN SYMBOL_PLATFORM OFF}

interface

// Callers pass an expanded path. The permission store itself may use only the
// physical path check. Generic tool operations also have to pass the name check.
procedure DAIRequireToolFileName(const AFileName: string);
procedure DAIRequireToolFile(const AFileName: string);
procedure DAIRequireSafePath(const AFileName: string);

// Applies only to the project and source tools. Policy files stay strict.
procedure DAISetFollowDirectoryLinks(const AEnabled: Boolean);
function DAIFollowDirectoryLinks: Boolean;
procedure DAIRequireWorkspacePath(const APath: string; const AFollowLinks: Boolean);
function DAIDirectoryKey(const APath: string): string;
function DAIResolvedWorkspacePath(const APath: string): string;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  Winapi.Windows,
  h5u.DAI.Types;

var
  GFollowDirectoryLinks: Integer;

procedure DAISetFollowDirectoryLinks(const AEnabled: Boolean);
begin
  InterlockedExchange(GFollowDirectoryLinks, Ord(AEnabled));
end;

function DAIFollowDirectoryLinks: Boolean;
begin
  Result := InterlockedCompareExchange(GFollowDirectoryLinks, 0, 0) <> 0;
end;

function ConfigOverride(const AFileName, AVariable, ARelative: string): Boolean;
var
  LPath: string;
begin
  LPath := Trim(System.SysUtils.GetEnvironmentVariable(AVariable));
  if LPath = '' then
    Exit(False);
  if ARelative <> '' then
    LPath := TPath.Combine(LPath, ARelative);
  Result := SameText(AFileName, TPath.GetFullPath(LPath));
end;

function ProtectedConfig(const AFileName: string): Boolean;
var
  LName, LPath: string;
begin
  LPath := StringReplace(AFileName, '/', '\', [rfReplaceAll]).TrimRight([' ', '.']).ToLowerInvariant;
  LName := Copy(LPath, LastDelimiter('\', LPath) + 1, MaxInt);
  // Match every project's policy, including inactive projects and other profiles.
  if LName.EndsWith('.dai.permissions.json') or (LName = 'dai.permissions.json') or
    (LName.EndsWith('-registration.json') and LName.Contains('.dai')) or
    ((LName.EndsWith('.bak') or LName.EndsWith('.tmp')) and LName.Contains('.dai-')) then
    Exit(True);

  // The client may load settings from another profile or the project itself.
  // Never rely on whether DAI is registered or owns the entry.
  if (LName = '.claude.json') or (LName = 'claude_desktop_config.json') or (LName = 'openclaw.json') or
    (LName = 'mcp.json') or (LName = '.mcp.json') or (LName = 'mcp_config.json') or
    LPath.Contains('\.codex\') or LPath.Contains('\.claude\') or LPath.Contains('\.gemini\') or
    LPath.Contains('\.hermes\') or LPath.Contains('\.lmstudio\') or LPath.Contains('\.openclaw\') or
    LPath.Contains('\.agents\skills\') or LPath.Contains('\.cursor\') or LPath.Contains('\.windsurf\') or
    LPath.Contains('\h5uportreservation\') or LPath.EndsWith('\hermes\config.yaml') or
    LPath.EndsWith('\.vscode\settings.json') or LPath.EndsWith('\.vscode\tasks.json') then
    Exit(True);

  Result := ConfigOverride(AFileName, 'CODEX_HOME', 'config.toml') or ConfigOverride(AFileName, 'CODEX_HOME', 'hooks.json') or
    ConfigOverride(AFileName, 'CLAUDE_CONFIG_DIR', 'settings.json') or ConfigOverride(AFileName, 'CLAUDE_CONFIG_DIR', 'settings.local.json') or
    ConfigOverride(AFileName, 'DAI_CLAUDE_DESKTOP_CONFIG', '') or ConfigOverride(AFileName, 'HERMES_HOME', 'config.yaml') or
    ConfigOverride(AFileName, 'DAI_LM_STUDIO_CONFIG', '') or ConfigOverride(AFileName, 'OPENCLAW_CONFIG_PATH', '');
end;

procedure RequireRegularName(const AFileName: string);
begin
  if (Pos(#0, AFileName) <> 0) or AFileName.StartsWith('\\?\') or AFileName.StartsWith('\\.\') or
     (Pos(':', AFileName, 3) <> 0) then
    raise EDAIAccessDenied.Create('Gerätepfade und alternative Datenströme sind nicht zulässig.');
end;

procedure DAIRequireToolFileName(const AFileName: string);
begin
  RequireRegularName(AFileName);
  if ProtectedConfig(AFileName) then
    raise EDAIAccessDenied.Create('DAI-Berechtigungen und KI-Clientkonfigurationen sind für das Öffnen und Ändern über Dateiwerkzeuge gesperrt.');
end;

function ResolvedName(const APath: string; const ADirectory, AFollowLinks: Boolean): string;
var
  LFile: THandle;
  LFlags, LLength: DWORD;
  LInfo: TByHandleFileInformation;
begin
  LFlags := 0;
  if not (ADirectory and AFollowLinks) then
    LFlags := FILE_FLAG_OPEN_REPARSE_POINT;
  if ADirectory then
    LFlags := LFlags or FILE_FLAG_BACKUP_SEMANTICS;
  LFile := CreateFileW(PWideChar(APath), FILE_READ_ATTRIBUTES, FILE_SHARE_READ or FILE_SHARE_WRITE or FILE_SHARE_DELETE, nil, OPEN_EXISTING, LFlags, 0);
  if LFile = INVALID_HANDLE_VALUE then
    raise EDAIAccessDenied.CreateFmt('Der Dateipfad konnte nicht sicher geöffnet werden (Windows-Fehler %d).', [GetLastError]);
  try
    if not GetFileInformationByHandle(LFile, LInfo) then
      raise EDAIAccessDenied.Create('Der Dateipfad konnte nicht sicher geprüft werden.');
    if (LInfo.dwFileAttributes and FILE_ATTRIBUTE_REPARSE_POINT) <> 0 then
      raise EDAIAccessDenied.Create('Verknüpfungen und Reparse-Punkte sind nicht zulässig.');
    if not ADirectory and (LInfo.nNumberOfLinks <> 1) then
      raise EDAIAccessDenied.Create('Dateien mit mehreren Hardlinks sind nicht zulässig.');
    SetLength(Result, MAX_PATH);
    LLength := GetFinalPathNameByHandle(LFile, PChar(Result), Length(Result), 0);
    if LLength >= DWORD(Length(Result)) then
    begin
      SetLength(Result, LLength + 1);
      LLength := GetFinalPathNameByHandle(LFile, PChar(Result), Length(Result), 0);
    end;
    if (LLength = 0) or (LLength >= DWORD(Length(Result))) then
      raise EDAIAccessDenied.Create('Der endgültige Dateipfad konnte nicht sicher ermittelt werden.');
    SetLength(Result, LLength);
    if Result.StartsWith('\\?\UNC\', True) then
      Result := '\\' + Copy(Result, 9, MaxInt)
    else if Result.StartsWith('\\?\') then
      Delete(Result, 1, 4);
  finally
    CloseHandle(LFile);
  end;
end;

function IsDirectoryLink(const APath: string; const AAttributes: DWORD): Boolean;
const
  CMountPoint = $A0000003;
  CSymbolicLink = $A000000C;
var
  LData: TWin32FindDataW;
  LHandle: THandle;
begin
  if (AAttributes and FILE_ATTRIBUTE_DIRECTORY) = 0 then
    Exit(False);
  LHandle := Winapi.Windows.FindFirstFileW(PWideChar(APath), LData);
  if LHandle = INVALID_HANDLE_VALUE then
    Exit(False);
  try
    Result := (LData.dwReserved0 = CMountPoint) or (LData.dwReserved0 = CSymbolicLink);
  finally
    Winapi.Windows.FindClose(LHandle);
  end;
end;

function CheckPath(const AFileName: string; const ATool, AFollowLinks: Boolean): string;
var
  LAttributes, LError: DWORD;
  LCurrent, LParent, LSuffix, LResolved, LShare: string;
  LCheckedName: Boolean;

  procedure SetResolvedPath;
  begin
    Result := ExcludeTrailingPathDelimiter(LResolved) + LSuffix;
    if ATool then
      DAIRequireToolFileName(Result);
  end;

begin
  Result := '';
  if Trim(AFileName) = '' then
    Exit;
  RequireRegularName(AFileName);
  LCurrent := TPath.GetFullPath(AFileName);
  if ATool then
    DAIRequireToolFileName(LCurrent);
  LShare := '';
  if LCurrent.StartsWith('\\') then
    LShare := TPath.GetPathRoot(LCurrent);
  LCheckedName := False;
  LSuffix := '';
  while LCurrent <> '' do
  begin
    // GetFileAttributes cannot query a bare UNC share. Its children have
    // already been checked. Resolve the share itself only for new children.
    if SameText(LCurrent, LShare) then
    begin
      if not LCheckedName then
      begin
        LResolved := ResolvedName(LCurrent, True, AFollowLinks);
        SetResolvedPath;
      end;
      Exit;
    end;
    LAttributes := GetFileAttributesW(PWideChar(LCurrent));
    if LAttributes <> INVALID_FILE_ATTRIBUTES then
    begin
      if ((LAttributes and FILE_ATTRIBUTE_REPARSE_POINT) <> 0) and not (AFollowLinks and IsDirectoryLink(LCurrent, LAttributes)) then
        raise EDAIAccessDenied.CreateFmt('Verknüpfungen und Reparse-Punkte sind nicht zulässig: %s', [LCurrent]);
      if not LCheckedName then
      begin
        // Also resolve 8.3 names and the nearest existing parent of a new file.
        LResolved := ResolvedName(LCurrent, (LAttributes and FILE_ATTRIBUTE_DIRECTORY) <> 0, AFollowLinks);
        SetResolvedPath;
        LCheckedName := True;
      end;
    end
    else
    begin
      LError := GetLastError;
      if (LError <> ERROR_FILE_NOT_FOUND) and (LError <> ERROR_PATH_NOT_FOUND) then
        raise EDAIAccessDenied.CreateFmt('Der Dateipfad konnte nicht sicher geprüft werden (Windows-Fehler %d): %s', [LError, LCurrent]);
      LSuffix := '\' + TPath.GetFileName(LCurrent) + LSuffix;
    end;
    LParent := TPath.GetDirectoryName(LCurrent);
    if SameText(LParent, LCurrent) then
      Break;
    LCurrent := LParent;
  end;
  if not LCheckedName then
    raise EDAIAccessDenied.Create('Kein überprüfbarer Dateipfad gefunden.');
end;

procedure DAIRequireToolFile(const AFileName: string);
begin
  CheckPath(AFileName, True, DAIFollowDirectoryLinks);
end;

procedure DAIRequireSafePath(const AFileName: string);
begin
  CheckPath(AFileName, False, False);
end;

procedure DAIRequireWorkspacePath(const APath: string; const AFollowLinks: Boolean);
begin
  CheckPath(APath, False, AFollowLinks);
end;

function DAIResolvedWorkspacePath(const APath: string): string;
begin
  if not DAIFollowDirectoryLinks then
    Exit(APath);
  Result := CheckPath(APath, False, True);
end;

function DAIDirectoryKey(const APath: string): string;
begin
  // Use the physical directory as the visited key to stop cycles through aliases.
  if DAIFollowDirectoryLinks then
    Exit(ResolvedName(APath, True, True));
  Result := APath;
end;

end.
