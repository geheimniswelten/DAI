unit h5u.DAI.OTA.Files;

{$WARN SYMBOL_PLATFORM OFF}

interface

uses
  System.JSON;

type
  TDAIIndexFileText = record
    FileName, Content, Sha256, Source, ErrorText: string;
  end;

  TDAIFileService = class sealed
  public
    class function OpenFiles: TJSONArray; static;
    class function Projects: TJSONArray; static;
    class function ProjectFiles(const AProjectNameOrPath: string): TJSONArray; static;
    class function DirectoryFiles(const ADirectory: string; const ASearchPattern: string; const ARecursive: Boolean; const AMaximumCount: Integer;
      const AFilenameRegex: string = ''; const AContentQuery: string = ''; const AContentUseRegex: Boolean = False;
      const ACaseSensitive: Boolean = False; const AWholeWord: Boolean = False): TJSONArray; static;
    class function ReferenceRoots: TJSONArray; static;
    class function CreatesProjectFile(const APath: string): Boolean; static;
    class function ReadFile(const AFileName: string; const AMaximumCharacters: Integer; const AInterfacesOnly: Boolean = True;
      const AAllowPrompt: Boolean = False): TJSONObject; static;
    class function ReadIndexFiles(const AFileNames: TArray<string>; const AMaximumBytes: Integer): TArray<TDAIIndexFileText>; static;
    class function EditFile(const AFileName, AExpectedSha256: string; const AEdits: TJSONValue; const ASave: Boolean; out AUsedEditorBuffer: Boolean): TJSONObject; static;
    class function WriteFile(const AFileName: string; const AContent: string; const AExpectedSha256: string; const ASave: Boolean; out AUsedEditorBuffer: Boolean):
      TJSONObject; static;
  end;

implementation

uses
  System.Character,
  System.Classes,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Hash,
  System.IOUtils,
  System.Math,
  System.StrUtils,
  System.SysUtils,
  Winapi.Windows,
  ToolsAPI,
  h5u.DAI.Consts,
  h5u.DAI.OTA.Helpers,
  h5u.DAI.OTA.ProjectSummary,
  h5u.DAI.Permissions.FileGuard,
  h5u.DAI.Settings,
  h5u.DAI.Source.Regex,
  h5u.DAI.Source.View,
  h5u.DAI.Text.Encoding,
  h5u.DAI.Types;

function PreparePascalIndentation(const AFileName, AText: string; const ASourceEditor: IOTASourceEditor): string;
var
  LBuffer: IOTAEditBuffer;
  LBufferOptions: IOTABufferOptions;
  LEditOptions: IOTAEditOptions;
  LEditorServices: IOTAEditorServices;
  LExtension, LTabStops: string;
begin
  Result := AText;
  if Pos(#9, AText) = 0 then
    Exit;
  LExtension := ExtractFileExt(AFileName);
  if not SameText(LExtension, '.pas') and not SameText(LExtension, '.dpr') and
    not SameText(LExtension, '.dpk') and not SameText(LExtension, '.inc') then
    Exit;
  try
    // A loaded buffer can override its language settings. Never use the active editor's options.
    if Supports(ASourceEditor, IOTAEditBuffer, LBuffer) then
      LBufferOptions := LBuffer.BufferOptions;
    if not Assigned(LBufferOptions) and Supports(BorlandIDEServices, IOTAEditorServices, LEditorServices) then
    begin
      LEditOptions := LEditorServices.GetEditOptionsForFile(AFileName);
      if Assigned(LEditOptions) then
        LBufferOptions := LEditOptions.BufferOptions;
    end;
    if not Assigned(LBufferOptions) then
      Exit;
    if LBufferOptions.UseTabCharacter then
      Exit;
    LTabStops := LBufferOptions.TabStops;
  except
    // Unavailable settings do not authorize guessing a tab width or reformatting source.
    Exit;
  end;
  Result := TDAITextEncoding.ExpandPascalIndentationTabs(AFileName, AText, LTabStops);
end;

function PrepareFormEditorText(const AFileName, AText: string): string;
var
  LBinary: TMemoryStream;
  LCharacter: Char;
  LIndex: Integer;
  LInString: Boolean;
  LInput, LOutput: TStringStream;
  LPrepared: TStringBuilder;
  LPreparedText: string;
  LUnicode: Boolean;
begin
  Result := AText;
  if not (SameText(TPath.GetExtension(AFileName), '.dfm') or SameText(TPath.GetExtension(AFileName), '.fmx')) then
    Exit;
  LUnicode := False;
  for LCharacter in AText do
    if Ord(LCharacter) > 127 then
    begin
      LUnicode := True;
      Break;
    end;
  if not LUnicode then
    Exit;
  // TParser's wide-token branch treats raw UTF-8 bytes as separate characters
  // when a quoted string is adjacent to #nnnn. Escape only literal characters
  // first; doubled quotes, existing escapes and Unicode identifiers stay intact.
  LPrepared := TStringBuilder.Create;
  try
    LInString := False;
    LIndex := 1;
    while LIndex <= Length(AText) do
    begin
      LCharacter := AText[LIndex];
      if LCharacter = '''' then
      begin
        LPrepared.Append(LCharacter);
        if LInString and (LIndex < Length(AText)) then
          if AText[LIndex + 1] = '''' then
          begin
            LPrepared.Append('''');
            Inc(LIndex, 2);
            Continue;
          end;
        LInString := not LInString;
      end
      else if LInString and (Ord(LCharacter) > 127) then
        LPrepared.Append('''#').Append(Ord(LCharacter)).Append('''')
      else
        LPrepared.Append(LCharacter);
      Inc(LIndex);
    end;
    LPreparedText := LPrepared.ToString;
  finally
    LPrepared.Free;
  end;
  // OTA accepts UTF-8, but the native form parser assumes ANSI without a BOM.
  // Let the RTL serialize Unicode string values as unambiguous #nnnn escapes.
  // Unicode identifiers retain the UTF-8 BOM emitted by ObjectBinaryToText.
  if LPreparedText.StartsWith(#$FEFF) then
    LInput := TStringStream.Create(LPreparedText, TEncoding.UTF8)
  else
    LInput := TStringStream.Create(#$FEFF + LPreparedText, TEncoding.UTF8);
  LBinary := TMemoryStream.Create;
  LOutput := TStringStream.Create('', TEncoding.UTF8);
  try
    ObjectTextToBinary(LInput, LBinary);
    LBinary.Position := 0;
    ObjectBinaryToText(LBinary, LOutput);
    // TStringStream.DataString strips the preamble; retain it for identifiers.
    Result := TEncoding.UTF8.GetString(LOutput.Bytes, 0, LOutput.Size);
  finally
    LOutput.Free;
    LBinary.Free;
    LInput.Free;
  end;
end;

procedure AddUniqueFile(const AFiles: TDictionary<string, Boolean>; const AFileName: string);
var
  LFileName: string;
begin
  if Trim(AFileName) = '' then
    Exit;
  try
    LFileName := TDAIOTA.NormalizeFileName(AFileName);
  except
    Exit;
  end;
  AFiles.AddOrSetValue(LFileName, True);
end;

function FileAllowedForRead(const AFileName: string): Boolean;
begin
  Result := TDAIOTA.IsWorkspaceFile(AFileName) or TDAIOTA.IsReadOnlyReferenceFile(AFileName);
end;

function DirectoryAllowedForRead(const ADirectory: string): Boolean;
var
  LRoot: string;
begin
  Result := False;
  for LRoot in TDAIOTA.WorkspaceRoots do
    if TDAIOTA.IsPathWithin(ADirectory, LRoot) or TDAIOTA.SameFile(ADirectory, LRoot) then
      Exit(True);
  for LRoot in TDAISettings.Instance.ReadOnlyRootDirectories do
    if TDAIOTA.IsPathWithin(ADirectory, LRoot) or TDAIOTA.SameFile(ADirectory, LRoot) then
      Exit(True);
end;

procedure RaiseLoadedFileTextUnavailable(const AFileName: string);
var
  LExtension: string;
begin
  LExtension := TPath.GetExtension(AFileName);
  if SameText(LExtension, '.dproj') or SameText(LExtension, '.groupproj') or SameText(LExtension, '.bdsgroup') or SameText(LExtension, '.bpg') then
    raise EInvalidOperation.Create('Die Projektdatei ist in der IDE geladen, besitzt aber keinen lesbaren IDE-Textpuffer. ' +
      'Lesen und ändern Sie Projekt- und Gruppeninformationen über die Projekt-Tools der Open Tools API.');
  if SameText(LExtension, '.dfm') or SameText(LExtension, '.fmx') then
    raise EInvalidOperation.Create('Die Formulardatei ist in der IDE geladen, aber der aktuelle Editor- oder Designerpuffer ist nicht lesbar. ' +
      'Verwenden Sie file_open oder form_show_as_text und lesen Sie den IDE-Puffer erneut.');
  raise EInvalidOperation.Create('Die Datei ist in der IDE geladen, besitzt aber keinen lesbaren IDE-Textpuffer. ' +
    'Öffnen Sie sie mit file_open im Codeeditor und lesen Sie den aktuellen IDE-Puffer erneut.');
end;

procedure RequireNoLoadedProjectModelWrite(const AFileName: string);
var
  LExtension: string;
begin
  LExtension := TPath.GetExtension(AFileName);
  if SameText(LExtension, '.dproj') or SameText(LExtension, '.groupproj') or SameText(LExtension, '.bdsgroup') or SameText(LExtension, '.bpg') then
    if TDAIOTA.IsFileLoadedInIDE(AFileName) then
      raise EInvalidOperation.Create('Die Projektdatei ist in der IDE geladen. Ändern Sie Projektoptionen und Projektgruppen ' +
        'über die Projekt-Tools der Open Tools API; file_write darf das geladene Projektmodell nicht überschreiben.');
end;

function ReadCompleteText(const AFileName: string; out AFromEditor: Boolean; out AFormat: TDAITextFileFormat; out AFromDesigner: Boolean): string;
var
  LFormat: TDAITextFileFormat;
  LFromDesigner, LFromEditor: Boolean;
  LResult: string;
begin
  LFromEditor := False;
  LFromDesigner := False;
  // Lookup, buffer access and the decision to read disk form one IDE-thread snapshot.
  TDAIOTA.RunOnMainThread(
    procedure
    var
      LSourceEditor: IOTASourceEditor;
    begin
      LSourceEditor := TDAIOTA.FindSourceEditor(AFileName);
      if Assigned(LSourceEditor) then
      begin
        if not Assigned(LSourceEditor.CreateReader) then
          raise EInvalidOperation.Create('Der aktuelle Editorpuffer ist nicht lesbar.');
        LResult := TDAIOTA.ReadEditorText(LSourceEditor);
        LFromEditor := True;
      end
      else if (SameText(TPath.GetExtension(AFileName), '.dfm') or SameText(TPath.GetExtension(AFileName), '.fmx')) and
        TDAIOTA.ReadFormText(AFileName, CDAIMaxTextFileBytes, LResult) then
      begin
        LFromEditor := True;
        LFromDesigner := True;
      end;
      if LFromEditor then
      begin
        LFormat.EncodingKind := tekIDEBuffer;
        LFormat.LineEndingKind := TDAITextEncoding.DetectLineEnding(LResult);
        Exit;
      end;
      if TDAIOTA.IsFileLoadedInIDE(AFileName) or TDAIOTA.IsFormLoadedForFile(AFileName) then
        RaiseLoadedFileTextUnavailable(AFileName);
      if not TFile.Exists(AFileName) then
        raise EDAIFileNotFound.CreateFmt('Datei nicht gefunden: %s', [AFileName]);
      if TFile.GetSize(AFileName) > CDAIMaxTextFileBytes then
        raise EInvalidOperation.CreateFmt('Die Datei überschreitet das Limit von %d MiB.', [CDAIMaxTextFileBytes div 1024 div 1024]);
      LResult := TDAITextEncoding.ReadFile(AFileName, LFormat);
    end);
  AFromEditor := LFromEditor;
  AFromDesigner := LFromDesigner;
  AFormat := LFormat;
  Result := LResult;
end;

procedure RequireReadablePath(const APath: string);
begin
  // Existing targets and the nearest parent of unsaved editor buffers are checked.
  DAIRequireWorkspacePath(APath, DAIFollowDirectoryLinks);
end;

function DirectoryFilterWordCharacter(const AContent: string; APosition: Integer): Boolean;
var
  LCategory: TUnicodeCategory;
begin
  if (APosition < 1) or (APosition > Length(AContent)) then
    Exit(False);
  if (APosition > 1) and AContent[APosition].IsLowSurrogate then
    if AContent[APosition - 1].IsHighSurrogate then
      Dec(APosition);
  LCategory := Char.GetUnicodeCategory(AContent, APosition - 1);
  Result := (AContent[APosition] = '_') or Char.IsLetterOrDigit(AContent, APosition - 1) or
    (LCategory in [TUnicodeCategory.ucCombiningMark, TUnicodeCategory.ucEnclosingMark, TUnicodeCategory.ucNonSpacingMark]);
end;

function DirectoryFilterMatches(const AContent, AQuery: string; const ACaseSensitive, AWholeWord: Boolean; const ARegex: TDAIRegex): Boolean;
var
  LMatch: TDAIRegexMatch;
  LPosition: Integer;
begin
  if Assigned(ARegex) then
  begin
    if not AWholeWord then
      Exit(ARegex.IsMatch(AContent));
    LPosition := 1;
    while LPosition <= Length(AContent) + 1 do
    begin
      LMatch := ARegex.Match(AContent, LPosition);
      if not LMatch.Success then
        Exit(False);
      if not DirectoryFilterWordCharacter(AContent, LMatch.Index - 1) and
        not DirectoryFilterWordCharacter(AContent, LMatch.Index + LMatch.Length) then
        Exit(True);
      // A boundary-rejected match may cover a later valid alternative. Resume
      // after its start, like source_search, including zero-length matches.
      LPosition := LMatch.Index + 1;
      if LPosition <= Length(AContent) then
        if AContent[LPosition].IsLowSurrogate then
          Inc(LPosition);
    end;
    Exit(False);
  end;
  for LPosition := 1 to Length(AContent) - Length(AQuery) + 1 do
    if CompareStringOrdinal(PChar(AContent) + LPosition - 1, Length(AQuery), PChar(AQuery), Length(AQuery),
      {$IF CompilerVersion >= 37}DWORD{$ELSE}BOOL{$IFEND}(Ord(not ACaseSensitive))) = CSTR_EQUAL then
      if not AWholeWord or (not DirectoryFilterWordCharacter(AContent, LPosition - 1) and
        not DirectoryFilterWordCharacter(AContent, LPosition + Length(AQuery))) then
        Exit(True);
  Result := False;
end;

function SafeDirectoryFiles(const ADirectory, APattern: string; const ARecursive: Boolean; const AFilenameRegex: TDAIRegex): TArray<string>;
var
  LDirectory, LFileName, LKey: string;
  LVisited: TDictionary<string, Byte>;
  LFiles: TList<string>;
  LFindResult: Integer;
  LSearch: TSearchRec;
  LStack: TStack<string>;
begin
  LFiles := TList<string>.Create;
  LStack := TStack<string>.Create;
  LVisited := TDictionary<string, Byte>.Create(TIStringComparer.Ordinal);
  try
    LStack.Push(ADirectory);
    while LStack.Count > 0 do
    begin
      LDirectory := LStack.Pop;
      RequireReadablePath(LDirectory);
      LKey := DAIDirectoryKey(LDirectory);
      if LVisited.ContainsKey(LKey) then
        Continue;
      LVisited.Add(LKey, 0);
      LFindResult := FindFirst(IncludeTrailingPathDelimiter(LDirectory) + '*', faAnyFile, LSearch);
      if LFindResult <> 0 then
      begin
        if (LFindResult <> ERROR_FILE_NOT_FOUND) and (LFindResult <> ERROR_NO_MORE_FILES) then
          raise EInvalidOperation.CreateFmt('Das Verzeichnis konnte nicht durchsucht werden: %s (%s).', [LDirectory, SysErrorMessage(LFindResult)]);
        Continue;
      end;
      try
        repeat
          if (LSearch.Name <> '.') and (LSearch.Name <> '..') then
          begin
            LFileName := TDAIOTA.NormalizeFileName(TPath.Combine(LDirectory, LSearch.Name));
            if not TDAIOTA.IsPathWithin(LFileName, ADirectory) then
              raise EDAIAccessDenied.CreateFmt('Der Suchpfad liegt außerhalb des angegebenen Verzeichnisses: %s', [LFileName]);
            if (LSearch.Attr and faDirectory) <> 0 then
            begin
              if ARecursive then
                LStack.Push(LFileName);
            end
            else if TPath.MatchesPattern(LSearch.Name, APattern, False) then
            begin
              if Assigned(AFilenameRegex) then
              begin
                if AFilenameRegex.IsMatch(LSearch.Name) then
                  LFiles.Add(LFileName);
              end
              else
                LFiles.Add(LFileName);
            end;
          end;
          LFindResult := System.SysUtils.FindNext(LSearch);
        until LFindResult <> 0;
        if LFindResult <> ERROR_NO_MORE_FILES then
          raise EInvalidOperation.CreateFmt('Das Verzeichnis konnte nicht vollständig durchsucht werden: %s (%s).', [LDirectory, SysErrorMessage(LFindResult)]);
      finally
        System.SysUtils.FindClose(LSearch);
      end;
    end;
    Result := LFiles.ToArray;
  finally
    LVisited.Free;
    LStack.Free;
    LFiles.Free;
  end;
end;

function ReadDirectoryFilterText(const AFileName: string): string;
var
  LFormat: TDAITextFileFormat;
  LFromDesigner, LFromEditor, LHasBuffer: Boolean;
  LInformation: TByHandleFileInformation;
  LReadGuard: THandle;
  LSourceEditor: IOTASourceEditor;
begin
  if not FileAllowedForRead(AFileName) then
    raise EDAIAccessDenied.CreateFmt('Lesezugriff außerhalb des Workspace und freigegebener Referenzpfade: %s', [AFileName]);
  RequireReadablePath(AFileName);
  LSourceEditor := TDAIOTA.FindSourceEditor(AFileName);
  LHasBuffer := Assigned(LSourceEditor) or TDAIOTA.IsFileLoadedInIDE(AFileName) or TDAIOTA.IsFormLoadedForFile(AFileName);
  if LHasBuffer then
  begin
    Result := ReadCompleteText(AFileName, LFromEditor, LFormat, LFromDesigner);
    if not LFromEditor then
      raise EInvalidOperation.Create('Der aktuelle Editor- oder Designerpuffer ist nicht lesbar.');
  end
  else
  begin
    // Keep disk changes out while the existing encoding-aware reader reads the file.
    LReadGuard := CreateFileW(PWideChar(AFileName), GENERIC_READ, FILE_SHARE_READ, nil, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, 0);
    if LReadGuard = INVALID_HANDLE_VALUE then
      RaiseLastOSError;
    try
      if not GetFileInformationByHandle(LReadGuard, LInformation) then
        RaiseLastOSError;
      if (LInformation.dwFileAttributes and (FILE_ATTRIBUTE_REPARSE_POINT or FILE_ATTRIBUTE_DIRECTORY)) <> 0 then
        raise EDAIAccessDenied.Create('Der Inhaltsfilter kann keine Verknüpfung oder Verzeichnisressource lesen.');
      if ((UInt64(LInformation.nFileSizeHigh) shl 32) or LInformation.nFileSizeLow) > CDAIMaxTextFileBytes then
        raise EInvalidOperation.CreateFmt('Die Datei überschreitet das Limit von %d MiB.', [CDAIMaxTextFileBytes div 1024 div 1024]);
      Result := ReadCompleteText(AFileName, LFromEditor, LFormat, LFromDesigner);
    finally
      CloseHandle(LReadGuard);
    end;
  end;
  if Length(Result) > CDAIMaxTextFileBytes then
    raise EInvalidOperation.CreateFmt('Der Text überschreitet das Limit von %d MiB.', [CDAIMaxTextFileBytes div 1024 div 1024]);
  if Pos(#0, Result) <> 0 then
    raise EInvalidOperation.Create('Binärinhalt mit NUL-Zeichen kann nicht als Text gefiltert werden.');
end;

class function TDAIFileService.DirectoryFiles(const ADirectory: string; const ASearchPattern: string; const ARecursive: Boolean; const AMaximumCount: Integer;
  const AFilenameRegex, AContentQuery: string; const AContentUseRegex, ACaseSensitive, AWholeWord: Boolean): TJSONArray;
var
  LContent: string;
  LContentRegex, LFilenameRegex: TDAIRegex;
  LCount: Integer;
  LDirectory: string;
  LFileName: string;
  LFiles: TArray<string>;
  LLimit: Integer;
  LPattern: string;
begin
  LPattern := Trim(ASearchPattern);
  if LPattern = '' then
    LPattern := '*';
  if LPattern.Contains('\') or LPattern.Contains('/') or LPattern.Contains('..') then
    raise EArgumentException.Create('Das Suchmuster darf keinen Verzeichnispfad enthalten.');
  if not TPath.HasValidFileNameChars(LPattern, True) then
    raise EArgumentException.Create('Das Suchmuster enthält ungültige Dateinamenzeichen.');
  if (Length(AContentQuery) > 256) or (Pos(#0, AContentQuery) <> 0) or (Pos(#10, AContentQuery) <> 0) or (Pos(#13, AContentQuery) <> 0) then
    raise EArgumentException.Create('content_query darf höchstens 256 Zeichen ohne NUL oder Zeilenumbrüche enthalten.');
  if AContentUseRegex and (AContentQuery = '') then
    raise EArgumentException.Create('content_use_regex=true erfordert eine nicht leere content_query.');

  LLimit := AMaximumCount;
  if LLimit <= 0 then
    LLimit := 5000;
  LLimit := EnsureRange(LLimit, 1, 50000);

  LFilenameRegex := nil;
  LContentRegex := nil;
  try
    if AFilenameRegex <> '' then
      LFilenameRegex := TDAIRegex.Create(AFilenameRegex, ACaseSensitive);
    if AContentUseRegex then
      LContentRegex := TDAIRegex.Create(AContentQuery, ACaseSensitive);
    LDirectory := TDAISettings.Instance.ExpandPath(ADirectory);
    if not TDirectory.Exists(LDirectory) then
      raise EDirectoryNotFoundException.CreateFmt('Verzeichnis nicht gefunden: %s', [LDirectory]);
    if not DirectoryAllowedForRead(LDirectory) then
      raise EDAIAccessDenied.Create('Das Verzeichnis gehört weder zum Workspace noch zu einem freigegebenen Referenzpfad.');
    LFiles := SafeDirectoryFiles(LDirectory, LPattern, ARecursive, LFilenameRegex);
    TArray.Sort<string>(LFiles);
    Result := TJSONArray.Create;
    try
      LCount := 0;
      for LFileName in LFiles do
      begin
        if AContentQuery <> '' then
        begin
          try
            LContent := ReadDirectoryFilterText(LFileName);
            if not DirectoryFilterMatches(LContent, AContentQuery, ACaseSensitive, AWholeWord, LContentRegex) then
              Continue;
          except
            on E: Exception do
              raise EInvalidOperation.CreateFmt('Der Inhaltsfilter konnte die Datei nicht prüfen: %s (%s).', [LFileName, E.Message]);
          end;
        end;
        Result.Add(TDAIOTA.NormalizeFileName(LFileName));
        Inc(LCount);
        if LCount >= LLimit then
          Break;
      end;
    except
      Result.Free;
      raise;
    end;
  finally
    LContentRegex.Free;
    LFilenameRegex.Free;
  end;
end;

class function TDAIFileService.OpenFiles: TJSONArray;
var
  LFileName: string;
begin
  Result := TJSONArray.Create;
  try
    for LFileName in TDAIOTA.LoadedFileNames do
      Result.Add(LFileName);
  except
    Result.Free;
    raise;
  end;
end;

class function TDAIFileService.ProjectFiles(const AProjectNameOrPath: string): TJSONArray;
var
  LFiles: TDictionary<string, Boolean>;
  LFileName: string;
  LProject: IOTAProject;
begin
  LProject := TDAIOTA.ProjectByNameOrPath(AProjectNameOrPath);
  if not Assigned(LProject) then
    raise EArgumentException.Create('Das angegebene Projekt ist nicht geöffnet.');
  Result := TJSONArray.Create;
  LFiles := TDictionary<string, Boolean>.Create;
  try
    TDAIOTA.RunOnMainThread(
      procedure
      var
        LAdditionalFiles: TStringList;
        LFileName: string;
        LIndex: Integer;
        LModuleInfo: IOTAModuleInfo;
      begin
        AddUniqueFile(LFiles, TDAIOTA.ProjectFileName(LProject));
        for LIndex := 0 to LProject.GetModuleCount - 1 do
        begin
          LModuleInfo := LProject.GetModule(LIndex);
          if not Assigned(LModuleInfo) then
            Continue;
          AddUniqueFile(LFiles, LModuleInfo.FileName);

          LAdditionalFiles := TStringList.Create;
          try
            LModuleInfo.GetAdditionalFiles(LAdditionalFiles);
            for LFileName in LAdditionalFiles do
              AddUniqueFile(LFiles, LFileName);
          finally
            LAdditionalFiles.Free;
          end;
        end;
      end);

    for LFileName in LFiles.Keys do
      Result.Add(LFileName);
  finally
    LFiles.Free;
  end;
end;

class function TDAIFileService.Projects: TJSONArray;
begin
  Result := TDAIProjectSummaryService.Projects;
end;

function ReadScopedFile(const AFileName: string; const AMaximumCharacters: Integer; const AInterfacesOnly, AAllowPrompt: Boolean; const AApprovedPath: string): TJSONObject;
var
  LContent: string;
  LFileName: string;
  LFormat: TDAITextFileFormat;
  LFromDesigner: Boolean;
  LFromEditor: Boolean;
  LHash: string;
  LOriginalLength: Integer;
  LImplementationOmitted: Boolean;
  LTruncated: Boolean;
  LViewLength: Integer;
begin
  LFileName := AFileName;
  if not FileAllowedForRead(LFileName) and not TDAIOTA.SameFile(LFileName, AApprovedPath) then
  begin
    if not AAllowPrompt then
      raise EDAIAccessDenied.Create('Lesezugriff ist nur auf Workspace- und freigegebene Referenzdateien erlaubt.');
    TDAIOTA.RequireExternalFile(LFileName, False);
  end;
  RequireReadablePath(LFileName);

  LContent := ReadCompleteText(LFileName, LFromEditor, LFormat, LFromDesigner);
  LOriginalLength := Length(LContent);
  LHash := THashSHA2.GetHashString(LContent);
  LImplementationOmitted := False;
  if AInterfacesOnly then
    LContent := TDAISourceView.InterfaceText(LFileName, LContent, LImplementationOmitted);
  LViewLength := Length(LContent);
  LTruncated := (AMaximumCharacters > 0) and (Length(LContent) > AMaximumCharacters);
  if LTruncated then
    SetLength(LContent, AMaximumCharacters);

  Result := TJSONObject.Create;
  Result.AddPair('file', LFileName);
  Result.AddPair('content', LContent);
  if LFromDesigner then
    Result.AddPair('source', 'designer_buffer')
  else
    Result.AddPair('source', IfThen(LFromEditor, 'editor_buffer', 'disk'));
  Result.AddPair('encoding', TDAITextEncoding.EncodingName(LFormat.EncodingKind));
  Result.AddPair('line_ending', TDAITextEncoding.LineEndingName(LFormat.LineEndingKind));
  Result.AddPair('sha256', LHash);
  Result.AddPair('sha256_scope', 'complete_content');
  Result.AddPair('interfaces_only', TJSONBool.Create(AInterfacesOnly));
  Result.AddPair('implementation_omitted', TJSONBool.Create(LImplementationOmitted));
  Result.AddPair('view_characters', TJSONNumber.Create(LViewLength));
  Result.AddPair('content_complete', TJSONBool.Create(not LImplementationOmitted and not LTruncated));
  Result.AddPair('original_characters', TJSONNumber.Create(LOriginalLength));
  Result.AddPair('truncated', TJSONBool.Create(LTruncated));
  Result.AddPair('read_only_reference', TJSONBool.Create(TDAIOTA.IsReadOnlyReferenceFile(LFileName)));
end;

function ReadIndexEditorBytes(const AEditor: IOTASourceEditor; const AMaximumCharacters: Integer): TBytes;
var
  LReader: IOTAEditReader;
  LStream: TMemoryStream;
  LChunk: array[0..8191] of AnsiChar;
  LRead: Integer;
  LMaximumBytes: Integer;
begin
  LReader := AEditor.CreateReader;
  if not Assigned(LReader) then
    raise EInvalidOperation.Create('Der aktuelle Editorpuffer ist nicht lesbar.');
  // UTF-8 needs at most three bytes per UTF-16 code unit, plus a possible terminal NUL.
  LMaximumBytes := AMaximumCharacters * 3 + 1;
  LStream := TMemoryStream.Create;
  try
    repeat
      LRead := LReader.GetText(LStream.Size, @LChunk[0], Length(LChunk));
      if (LRead < 0) or (LRead > Length(LChunk)) then
        raise EReadError.Create('Der Editor lieferte eine ungültige Textlänge.');
      if LStream.Size + LRead > LMaximumBytes then
        raise EInvalidOperation.CreateFmt('Der Editorpuffer überschreitet das Textlimit von %d Zeichen.', [AMaximumCharacters]);
      if LRead > 0 then
        LStream.WriteBuffer(LChunk[0], LRead);
    until LRead < Length(LChunk);
    SetLength(Result, LStream.Size);
    if Length(Result) > 0 then
      Move(LStream.Memory^, Result[0], Length(Result));
  finally
    LStream.Free;
  end;
end;

class function TDAIFileService.ReadFile(const AFileName: string; const AMaximumCharacters: Integer; const AInterfacesOnly, AAllowPrompt: Boolean): TJSONObject;
begin
  Result := ReadScopedFile(TDAISettings.Instance.ExpandPath(AFileName), AMaximumCharacters, AInterfacesOnly, AAllowPrompt, '');
end;

class function TDAIFileService.ReadIndexFiles(const AFileNames: TArray<string>; const AMaximumBytes: Integer): TArray<TDAIIndexFileText>;
const
  CEditorSnapshotBudget = 2 * 1024 * 1024;
var
  LFiles: TArray<TDAIIndexFileText>;
  LEditorBytes: TArray<TBytes>;
  LFormat: TDAITextFileFormat;
  LIndex, LCaptured, LDecodedCharacters: Integer;
begin
  if (AMaximumBytes <= 0) or (AMaximumBytes > CDAIMaxTextFileBytes) then
    raise EArgumentOutOfRangeException.Create('Ungültiges Dateigrößenlimit für den Index.');
  if Length(AFileNames) > 32 then
    raise EArgumentOutOfRangeException.Create('Ein Index-Lesebatch darf höchstens 32 Dateien enthalten.');
  SetLength(LFiles, Length(AFileNames));
  SetLength(LEditorBytes, Length(AFileNames));
  LCaptured := 0;
  if Length(LFiles) = 0 then
    Exit(LFiles);
  // Return a prefix if unsaved buffers exhaust the batch budget; the caller resumes at its returned length.
  TDAIOTA.RunOnMainThread(
    procedure
    var
      LFileIndex, LSnapshotBytes: Integer;
      LEditor: IOTASourceEditor;
      LLoadedFileName: string;
      LLoadedFiles: TDictionary<string, Boolean>;
    begin
      LLoadedFiles := TDictionary<string, Boolean>.Create(TIStringComparer.Ordinal);
      try
        // One loaded-file snapshot covers this atomic IDE-thread batch.
        for LLoadedFileName in TDAIOTA.LoadedFileNames do
          LLoadedFiles.AddOrSetValue(TDAIOTA.NormalizeFileName(LLoadedFileName), True);
        LSnapshotBytes := 0;
        for LFileIndex := 0 to High(LFiles) do
        begin
          LFiles[LFileIndex].FileName := AFileNames[LFileIndex];
          try
            LFiles[LFileIndex].FileName := TDAISettings.Instance.ExpandPath(AFileNames[LFileIndex]);
            if not FileAllowedForRead(LFiles[LFileIndex].FileName) then
              raise EDAIAccessDenied.Create('Lesezugriff ist nur auf Workspace- und freigegebene Referenzdateien erlaubt.');
            LEditor := TDAIOTA.FindSourceEditor(LFiles[LFileIndex].FileName);
            if Assigned(LEditor) then
            begin
              LEditorBytes[LFileIndex] := ReadIndexEditorBytes(LEditor, AMaximumBytes);
              Inc(LSnapshotBytes, Length(LEditorBytes[LFileIndex]));
              LFiles[LFileIndex].Source := 'editor_buffer';
            end
            else
            begin
              if LLoadedFiles.ContainsKey(LFiles[LFileIndex].FileName) then
                RaiseLoadedFileTextUnavailable(LFiles[LFileIndex].FileName);
              LFiles[LFileIndex].Source := 'disk';
            end;
          except
            on E: Exception do
              LFiles[LFileIndex].ErrorText := E.Message;
          end;
          LEditor := nil;
          Inc(LCaptured);
          if LSnapshotBytes >= CEditorSnapshotBudget then
            Break;
        end;
      finally
        LLoadedFiles.Free;
      end;
    end);
  SetLength(LFiles, LCaptured);
  // Only the worker decodes and hashes the copied UTF-8 buffer or reads from disk.
  LDecodedCharacters := 0;
  for LIndex := 0 to High(LFiles) do
  begin
    if LFiles[LIndex].ErrorText = '' then
      try
        if LFiles[LIndex].Source = 'disk' then
        begin
          RequireReadablePath(LFiles[LIndex].FileName);
          LFiles[LIndex].Content := TDAITextEncoding.ReadFile(LFiles[LIndex].FileName, LFormat, AMaximumBytes);
        end
        else
        begin
          LFiles[LIndex].Content := TEncoding.UTF8.GetString(LEditorBytes[LIndex]);
          LEditorBytes[LIndex] := nil;
          if LFiles[LIndex].Content.EndsWith(#0) then
            Delete(LFiles[LIndex].Content, Length(LFiles[LIndex].Content), 1);
        end;
        if Length(LFiles[LIndex].Content) > AMaximumBytes then
          raise EInvalidOperation.CreateFmt('Der Quelltext überschreitet das Textlimit von %d Zeichen.', [AMaximumBytes]);
        LFiles[LIndex].Sha256 := THashSHA2.GetHashString(LFiles[LIndex].Content);
      except
        on E: Exception do
        begin
          LFiles[LIndex].ErrorText := E.Message;
          LFiles[LIndex].Content := '';
          LFiles[LIndex].Sha256 := '';
          LEditorBytes[LIndex] := nil;
        end;
      end;
    Inc(LDecodedCharacters, Length(LFiles[LIndex].Content));
    if LDecodedCharacters >= CEditorSnapshotBudget then
    begin
      SetLength(LFiles, LIndex + 1);
      Break;
    end;
  end;
  Result := LFiles;
end;

class function TDAIFileService.ReferenceRoots: TJSONArray;
var
  LAlias: string;
  LDirectory: string;
begin
  Result := TJSONArray.Create;
  for LDirectory in TDAISettings.Instance.ReadOnlyRootDirectories do
  begin
    LAlias := '';
    if TDAIOTA.SameFile(LDirectory, TDAISettings.Instance.DelphiSourceDirectory) then
      LAlias := '%BDS%\source'
    else if TDAIOTA.SameFile(LDirectory, TDAISettings.Instance.ToolsAPIDirectory) then
      LAlias := '%BDS%\source\ToolsAPI'
    else if TDAIOTA.SameFile(LDirectory, TDAISettings.Instance.SamplesDirectory) then
      LAlias := '%BDS%\Samples'
    else if TDAIOTA.SameFile(LDirectory, TDAISettings.Instance.CatalogRepositoryAllUsersDirectory) then
      LAlias := '%BDSCatalogRepositoryAllUsers%'
    else if TDAIOTA.SameFile(LDirectory, TDAISettings.Instance.CatalogRepositoryDirectory) then
      LAlias := '%BDSCatalogRepository%';
    Result.AddElement(
      TJSONObject.Create
        .AddPair('directory', LDirectory)
        .AddPair('alias', LAlias)
        .AddPair('exists', TJSONBool.Create(TDirectory.Exists(LDirectory)))
        .AddPair('read_only', TJSONBool.Create(True))
    );
  end;
end;

procedure RequireWellFormedEditText(const AText, AName: string; const AEditIndex: Integer);
var
  LPosition: Integer;
begin
  LPosition := 1;
  while LPosition <= Length(AText) do
  begin
    if AText[LPosition].IsHighSurrogate then
    begin
      if LPosition < Length(AText) then
        if AText[LPosition + 1].IsLowSurrogate then
        begin
          Inc(LPosition, 2);
          Continue;
        end;
      raise EArgumentException.CreateFmt('edits[%d].%s enthält ein ungepaartes UTF-16-Surrogat.', [AEditIndex, AName]);
    end;
    if AText[LPosition].IsLowSurrogate then
      raise EArgumentException.CreateFmt('edits[%d].%s enthält ein ungepaartes UTF-16-Surrogat.', [AEditIndex, AName]);
    Inc(LPosition);
  end;
end;

class function TDAIFileService.CreatesProjectFile(const APath: string): Boolean;
begin
  Result := DAIIsProjectFile(APath) and not TFile.Exists(APath) and not TDAIOTA.IsFileLoadedInIDE(APath);
end;

function ApproveWriteTarget(const AFileName: string; const ASave: Boolean): string;
begin
  Result := '';
  DAIRequireToolFile(AFileName);
  if TDAIOTA.IsReadOnlyReferenceFile(AFileName) then
    raise EDAIAccessDenied.Create('Delphi-Sourcen, Demos, GetIt-Pakete und zusätzliche Referenzverzeichnisse sind schreibgeschützt.');
  // A new project or group file is governed by the global creation rules
  // even when a member's directory extension would otherwise include it.
  if ASave and TDAIFileService.CreatesProjectFile(AFileName) then
  begin
    TDAIOTA.RequireNewProjectFile(AFileName);
    Exit(AFileName);
  end;
  if TDAIOTA.IsWorkspaceFile(AFileName) then
    Exit;
  if not ASave then
    raise EDAIAccessDenied.Create('Außerhalb des Arbeitsbereichs ist kein zulässiger IDE-Puffer geöffnet.');
  TDAIOTA.RequireExternalFile(AFileName, True);
  Result := AFileName;
end;

function WriteScopedFile(const AFileName, AContent, AExpectedSha256: string; const ASave: Boolean; out AUsedEditorBuffer: Boolean;
  const AApprovedPath: string): TJSONObject; forward;

class function TDAIFileService.EditFile(const AFileName, AExpectedSha256: string; const AEdits: TJSONValue; const ASave: Boolean; out AUsedEditorBuffer: Boolean): TJSONObject;
type
  TTextEdit = record
    StartPosition, EndPosition: Integer;
    NewText: string;
  end;
var
  LArray: TJSONArray;
  LBuilder: TStringBuilder;
  LContent, LFileName, LHash, LOldText, LApprovedPath: string;
  LEdit: TTextEdit;
  LEdits: TArray<TTextEdit>;
  LIndex, LNextPosition: Integer;
  LObject, LSnapshot: TJSONObject;
  LTargetCharacters: Int64;
  LPair: TJSONPair;
  LValue: TJSONValue;
begin
  AUsedEditorBuffer := False;
  if Trim(AFileName) = '' then
    raise EArgumentException.Create('file darf nicht leer sein.');
  if Trim(AExpectedSha256) = '' then
    raise EArgumentException.Create('file_edit erfordert expected_sha256 aus dem aktuellen vollständigen file_read.');
  if not (AEdits is TJSONArray) then
    raise EArgumentException.Create('edits muss ein JSON-Array sein.');
  LArray := TJSONArray(AEdits);
  if (LArray.Count = 0) or (LArray.Count > 1000) then
    raise EArgumentException.Create('edits muss zwischen 1 und 1000 Einträge enthalten.');
  // Check before reading the snapshot, including unsaved editor buffers.
  LFileName := TDAISettings.Instance.ExpandPath(AFileName);
  LApprovedPath := ApproveWriteTarget(LFileName, ASave);
  // Every match refers to this one complete snapshot, never to a previous replacement.
  LSnapshot := ReadScopedFile(LFileName, 0, False, False, LApprovedPath);
  try
    LContent := LSnapshot.GetValue<string>('content');
    LFileName := LSnapshot.GetValue<string>('file');
    LHash := LSnapshot.GetValue<string>('sha256');
  finally
    LSnapshot.Free;
  end;
  if not SameText(LHash, Trim(AExpectedSha256)) then
    raise EInvalidOperation.CreateFmt('Die Datei wurde zwischenzeitlich geändert. Erwartet: %s; aktuell: %s.', [AExpectedSha256, LHash]);
  SetLength(LEdits, LArray.Count);
  LTargetCharacters := Length(LContent);
  for LIndex := 0 to LArray.Count - 1 do
  begin
    if not (LArray.Items[LIndex] is TJSONObject) then
      raise EArgumentException.CreateFmt('edits[%d] muss ein JSON-Objekt sein.', [LIndex]);
    LObject := TJSONObject(LArray.Items[LIndex]);
    for LPair in LObject do
      if (LPair.JsonString.Value <> 'old_text') and (LPair.JsonString.Value <> 'new_text') then
        raise EArgumentException.CreateFmt('Unbekanntes Argument in edits[%d]: %s.', [LIndex, LPair.JsonString.Value]);
    LValue := LObject.GetValue('old_text');
    if not (LValue is TJSONString) or (LValue is TJSONNumber) then
      raise EArgumentException.CreateFmt('edits[%d].old_text muss ausdrücklich als JSON-String angegeben werden.', [LIndex]);
    LOldText := LValue.Value;
    if LOldText = '' then
      raise EArgumentException.CreateFmt('edits[%d].old_text darf nicht leer sein; für Einfügungen eindeutigen Kontext mit angeben.', [LIndex]);
    LValue := LObject.GetValue('new_text');
    if not (LValue is TJSONString) or (LValue is TJSONNumber) then
      raise EArgumentException.CreateFmt('edits[%d].new_text muss ausdrücklich als JSON-String angegeben werden.', [LIndex]);
    LEdits[LIndex].NewText := LValue.Value;
    RequireWellFormedEditText(LOldText, 'old_text', LIndex);
    RequireWellFormedEditText(LEdits[LIndex].NewText, 'new_text', LIndex);
    LEdits[LIndex].StartPosition := Pos(LOldText, LContent);
    if LEdits[LIndex].StartPosition = 0 then
      raise EInvalidOperation.CreateFmt('edits[%d].old_text wurde im ursprünglichen Inhalt nicht gefunden.', [LIndex]);
    if PosEx(LOldText, LContent, LEdits[LIndex].StartPosition + 1) > 0 then
      raise EInvalidOperation.CreateFmt('edits[%d].old_text ist nicht eindeutig; mehr unveränderten Kontext angeben.', [LIndex]);
    LEdits[LIndex].EndPosition := LEdits[LIndex].StartPosition + Length(LOldText);
    Inc(LTargetCharacters, Int64(Length(LEdits[LIndex].NewText)) - Length(LOldText));
  end;
  TArray.Sort<TTextEdit>(LEdits, TComparer<TTextEdit>.Construct(
    function(const ALeft, ARight: TTextEdit): Integer
    begin
      Result := CompareValue(ALeft.StartPosition, ARight.StartPosition);
    end));
  for LIndex := 1 to High(LEdits) do
    if LEdits[LIndex].StartPosition < LEdits[LIndex - 1].EndPosition then
      raise EArgumentException.Create('Die Änderungen in edits überschneiden sich im ursprünglichen Inhalt.');
  if LTargetCharacters > CDAIMaxTextFileBytes then
    raise EInvalidOperation.CreateFmt('Der neue Inhalt überschreitet das Limit von %d MiB.', [CDAIMaxTextFileBytes div 1024 div 1024]);
  LBuilder := TStringBuilder.Create;
  try
    LNextPosition := 1;
    for LEdit in LEdits do
    begin
      LBuilder.Append(Copy(LContent, LNextPosition, LEdit.StartPosition - LNextPosition));
      LBuilder.Append(LEdit.NewText);
      LNextPosition := LEdit.EndPosition;
    end;
    LBuilder.Append(Copy(LContent, LNextPosition, MaxInt));
    // WriteFile repeats the conflict check and retains all editor, designer, format and workspace guards.
    Result := WriteScopedFile(LFileName, LBuilder.ToString, LHash, ASave, AUsedEditorBuffer, LApprovedPath);
  finally
    LBuilder.Free;
  end;
  Result.AddPair('edit_count', TJSONNumber.Create(Length(LEdits)));
end;

class function TDAIFileService.WriteFile(const AFileName: string; const AContent: string; const AExpectedSha256: string; const ASave: Boolean; out AUsedEditorBuffer: Boolean):
  TJSONObject;
var
  LFileName, LApprovedPath: string;
begin
  AUsedEditorBuffer := False;
  LFileName := TDAISettings.Instance.ExpandPath(AFileName);
  LApprovedPath := ApproveWriteTarget(LFileName, ASave);
  Result := WriteScopedFile(LFileName, AContent, AExpectedSha256, ASave, AUsedEditorBuffer, LApprovedPath);
end;

function WriteScopedFile(const AFileName, AContent, AExpectedSha256: string; const ASave: Boolean; out AUsedEditorBuffer: Boolean; const AApprovedPath: string): TJSONObject;
var
  LActionServices: IOTAActionServices;
  LActualContent: string;
  LBytes: TBytes;
  LCurrentContent: string;
  LCurrentFormat: TDAITextFileFormat;
  LCurrentHash: string;
  LFileName: string;
  LFromDesigner: Boolean;
  LHasCurrentContent: Boolean;
  LIndentationNormalized: Boolean;
  LUsedEditorBuffer: Boolean;
  LOriginalEncoding: string;
  LOriginalLineEnding: string;
  LPreparedContent: string;
  LProjectSidecar: string;
  LFormat: TDAITextFileFormat;
  LSourceEditor: IOTASourceEditor;
  LWrittenContent: string;
begin
  AUsedEditorBuffer := False;
  LUsedEditorBuffer := False;
  LFromDesigner := False;
  LHasCurrentContent := False;
  LIndentationNormalized := False;
  LOriginalEncoding := '';
  LOriginalLineEnding := '';
  LFileName := AFileName;
  DAIRequireToolFile(LFileName);
  if SameText(TPath.GetExtension(LFileName), '.dpr') or SameText(TPath.GetExtension(LFileName), '.dpk') then
    LProjectSidecar := ChangeFileExt(LFileName, '.dproj')
  else if SameText(TPath.GetExtension(LFileName), '.dproj') then
    LProjectSidecar := LFileName
  else
    LProjectSidecar := '';
  if LProjectSidecar <> '' then
  begin
    TDAIOTA.RequireNoReparseWritePath(LProjectSidecar);
    TDAIOTA.RequireNoReparseWritePath(LProjectSidecar + '.local');
  end;

  if TDAIOTA.IsReadOnlyReferenceFile(LFileName) then
    raise EDAIAccessDenied.Create('Delphi-Sourcen, Demos, GetIt-Pakete und zusätzliche Referenzverzeichnisse sind schreibgeschützt.');
  if not TDAIOTA.IsWorkspaceFile(LFileName) and not TDAIOTA.SameFile(LFileName, AApprovedPath) then
    raise EDAIAccessDenied.Create('Schreibzugriff ist nur innerhalb geöffneter Workspaces erlaubt.');

  RequireNoLoadedProjectModelWrite(LFileName);
  if TFile.Exists(LFileName) or TDAIOTA.IsFileLoadedInIDE(LFileName) or TDAIOTA.IsFormLoadedForFile(LFileName) then
  begin
    LCurrentContent := ReadCompleteText(LFileName, LUsedEditorBuffer, LCurrentFormat, LFromDesigner);
    LHasCurrentContent := True;
    LCurrentHash := THashSHA2.GetHashString(LCurrentContent);
    LOriginalEncoding := TDAITextEncoding.EncodingName(LCurrentFormat.EncodingKind);
    LOriginalLineEnding := TDAITextEncoding.LineEndingName(LCurrentFormat.LineEndingKind);
    if (Trim(AExpectedSha256) <> '') and not SameText(LCurrentHash, Trim(AExpectedSha256)) then
      raise EInvalidOperation.CreateFmt('Die Datei wurde zwischenzeitlich geändert. Erwartet: %s; aktuell: %s.', [AExpectedSha256, LCurrentHash]);
  end
  else if Trim(AExpectedSha256) <> '' then
    raise EInvalidOperation.Create('Die Datei existiert nicht mehr; expected_sha256 kann nicht erfüllt werden.');

  TDAISourceView.RequireCompleteUnit(LFileName, AContent);
  // Native designer-to-text requests may need their existing worker-side wait.
  // Afterwards resolve the editor again inside the final IDE-thread write action.
  LSourceEditor := TDAIOTA.EnsureFormTextEditor(LFileName);
  TDAIOTA.RunOnMainThread(
    procedure
    begin
      TDAIOTA.RequireNoReparseWritePath(LFileName);
      if TDAIOTA.IsReadOnlyReferenceFile(LFileName) or
        (not TDAIOTA.SameFile(LFileName, AApprovedPath) and not TDAIOTA.IsWorkspaceFile(LFileName)) then
        raise EDAIAccessDenied.Create('Der Schreibbereich hat sich seit der Prüfung geändert.');
      RequireNoLoadedProjectModelWrite(LFileName);
      LSourceEditor := TDAIOTA.FindSourceEditor(LFileName);
      LPreparedContent := PreparePascalIndentation(LFileName, AContent, LSourceEditor);
      LIndentationNormalized := LPreparedContent <> AContent;
      if Assigned(LSourceEditor) then
      begin
        if LHasCurrentContent then
          LWrittenContent := TDAITextEncoding.PrepareText(LFileName, LPreparedContent, LCurrentFormat.LineEndingKind)
        else
          LWrittenContent := TDAITextEncoding.PrepareText(LFileName, LPreparedContent, lekNone);
        LWrittenContent := PrepareFormEditorText(LFileName, LWrittenContent);
        if TEncoding.UTF8.GetByteCount(LWrittenContent) > CDAIMaxTextFileBytes then
          raise EInvalidOperation.CreateFmt('Der neue Inhalt überschreitet das Limit von %d MiB.', [CDAIMaxTextFileBytes div 1024 div 1024]);

        if not LHasCurrentContent then
          raise EInvalidOperation.Create('Die Datei wurde während der Schreibanforderung in der IDE geöffnet. Lesen Sie den aktuellen IDE-Puffer erneut.');
        if not Assigned(LSourceEditor.CreateReader) then
          raise EInvalidOperation.Create('Der aktuelle Editorpuffer ist nicht lesbar.');
        LUsedEditorBuffer := True;
        LFormat.EncodingKind := tekIDEBuffer;
        if LHasCurrentContent and (TDAIOTA.ReadEditorText(LSourceEditor) <> LCurrentContent) then
        begin
          if LFromDesigner then
            raise EInvalidOperation.Create('Der Formulartext wurde in einen Textpuffer übertragen. Lesen Sie den aktuellen IDE-Textpuffer erneut.');
          raise EInvalidOperation.Create('Der Editorpuffer wurde während der Schreibanforderung geändert. Lesen Sie die Datei erneut.');
        end;
        if not TDAIOTA.ReplaceEditorText(LSourceEditor, LWrittenContent, LActualContent) then
          raise EInvalidOperation.Create('Der Editorpuffer konnte nicht ersetzt werden.');
        LWrittenContent := LActualContent;
        if ASave then
        begin
          if not Supports(BorlandIDEServices, IOTAActionServices, LActionServices) then
            raise EInvalidOperation.Create('Der Editorpuffer wurde geändert; IOTAActionServices zum Speichern ist nicht verfügbar.');
          if not LActionServices.SaveFile(LFileName) then
            raise EInvalidOperation.Create('Der Editorpuffer wurde geändert, konnte aber nicht gespeichert werden.');
          LWrittenContent := TDAIOTA.ReadEditorText(LSourceEditor);
        end;
        LFormat.LineEndingKind := TDAITextEncoding.DetectLineEnding(LWrittenContent);
      end
      else
      begin
        if SameText(TPath.GetExtension(LFileName), '.dfm') or SameText(TPath.GetExtension(LFileName), '.fmx') then
          raise EInvalidOperation.Create('Der native IDE-Textmodus für dieses Formular ist nicht verfügbar. ' +
            'Formulardateien werden ausschließlich über einen verfügbaren IDE-Textpuffer geändert.');
        if TDAIOTA.IsFileLoadedInIDE(LFileName) then
          RaiseLoadedFileTextUnavailable(LFileName);
        if LUsedEditorBuffer then
          raise EInvalidOperation.Create('Der zuvor gelesene IDE-Puffer wurde zwischenzeitlich geschlossen. Lesen Sie die Datei erneut.');
        if not ASave then
          raise EInvalidOperation.Create('save=false erfordert einen geöffneten IDE-Textpuffer. Öffnen Sie die Datei zuerst mit file_open.');
        if TDAIOTA.IsFormLoadedForFile(LFileName) then
          raise EInvalidOperation.Create('Das Formular ist im Designer geladen. Wechseln Sie zuerst mit form_show_as_text in den Textmodus.');

        if TFile.Exists(LFileName) then
        begin
          if not LHasCurrentContent or (TDAITextEncoding.ReadFile(LFileName, LFormat) <> LCurrentContent) then
            raise EInvalidOperation.Create('Die Datei wurde während der Schreibanforderung geändert. Lesen Sie die Datei erneut.');
        end
        else if LHasCurrentContent then
          raise EInvalidOperation.Create('Die Datei wurde während der Schreibanforderung entfernt. Lesen Sie die Datei erneut.');
        LBytes := TDAITextEncoding.PrepareWrite(LFileName, LPreparedContent, LWrittenContent, LFormat);
        if Length(LBytes) > CDAIMaxTextFileBytes then
          raise EInvalidOperation.CreateFmt('Der neue Inhalt überschreitet das Limit von %d MiB.', [CDAIMaxTextFileBytes div 1024 div 1024]);
        // Do not yield between the last loaded-module check and the physical write.
        if TDAIOTA.IsFileLoadedInIDE(LFileName) then
          RaiseLoadedFileTextUnavailable(LFileName);
        TDAIOTA.RequireNoReparseWritePath(LFileName);
        ForceDirectories(TPath.GetDirectoryName(LFileName));
        TFile.WriteAllBytes(LFileName, LBytes);
      end;
    end);
  AUsedEditorBuffer := LUsedEditorBuffer;

  Result := TJSONObject.Create;
  Result.AddPair('file', LFileName);
  Result.AddPair('target', IfThen(AUsedEditorBuffer, 'editor_buffer', 'disk'));
  Result.AddPair('saved', TJSONBool.Create((not AUsedEditorBuffer) or ASave));
  Result.AddPair('indentation_normalized', TJSONBool.Create(LIndentationNormalized));
  Result.AddPair('encoding', TDAITextEncoding.EncodingName(LFormat.EncodingKind));
  Result.AddPair('original_encoding', LOriginalEncoding);
  Result.AddPair('line_ending', TDAITextEncoding.LineEndingName(LFormat.LineEndingKind));
  Result.AddPair('original_line_ending', LOriginalLineEnding);
  Result.AddPair('sha256', THashSHA2.GetHashString(LWrittenContent));
end;

end.
