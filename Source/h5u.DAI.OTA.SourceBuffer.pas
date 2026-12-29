unit h5u.DAI.OTA.SourceBuffer;

interface

uses
  System.JSON,
  System.SysUtils,
  ToolsAPI;

function ActiveSource(out ASource: IOTASourceEditor; out AView: IOTAEditView; out AReason: string): Boolean;
function ReadSource(const ASource: IOTASourceEditor; out ABytes: TBytes; out AText, AReason: string): Boolean;
function CloseEditorTab(const AFileName: string): TJSONObject;

implementation

uses
  System.Classes,
  h5u.DAI.OTA.Helpers,
  h5u.DAI.Permissions.FileGuard,
  h5u.DAI.Settings,
  h5u.DAI.Source.Expression,
  h5u.DAI.Types;

const
  CMaximumSourceBytes = 16 * 1024 * 1024;

function ActiveSource(out ASource: IOTASourceEditor; out AView: IOTAEditView; out AReason: string): Boolean;
var
  LModules: IOTAModuleServices;
  LEditors: IOTAEditorServices;
  LModule: IOTAModule;
  LBuffer: IOTAEditBuffer;
  LCandidate: IOTAEditView;
  LIndex, LCount: Integer;
begin
  Result := False;
  ASource := nil;
  AView := nil;
  AReason := 'editor_unavailable';
  if not Supports(BorlandIDEServices, IOTAModuleServices, LModules) then
    Exit;
  if not Supports(BorlandIDEServices, IOTAEditorServices, LEditors) then
    Exit;
  LModule := LModules.CurrentModule;
  if not Assigned(LModule) then
    Exit;
  if not Supports(LModule.CurrentEditor, IOTASourceEditor, ASource) then
  begin
    AReason := 'source_editor_not_active';
    Exit;
  end;
  AView := LEditors.TopView;
  if not Assigned(AView) then
    Exit;
  LBuffer := AView.Buffer;
  if not Assigned(LBuffer) then
    Exit;
  if not TDAIOTA.SameFile(ASource.FileName, LBuffer.FileName) then
    Exit;
  LCount := ASource.EditViewCount;
  if (LCount < 1) or (LCount > 4096) then
    Exit;
  for LIndex := 0 to LCount - 1 do
  begin
    LCandidate := ASource.EditViews[LIndex];
    if not Assigned(LCandidate) then
      Continue;
    if LCandidate.SameView(AView) then
      Exit(True);
  end;
end;

procedure RequireWritableEditedFile(const AEditor: IOTAEditor);
var
  LFileName, LExtension, LProjectFileName: string;
begin
  if not Assigned(AEditor) or not AEditor.Modified then
    Exit;
  LFileName := AEditor.FileName;
  TDAIOTA.RequireNoReparseWritePath(LFileName);
  if TDAIOTA.IsReadOnlyReferenceFile(LFileName) then
    raise EDAIAccessDenied.CreateFmt('Referenzverzeichnisse sind schreibgeschützt. Die IDE kann diese Datei beim Schließen speichern: %s', [LFileName]);
  LExtension := ExtractFileExt(LFileName);
  if SameText(LExtension, '.dpr') or SameText(LExtension, '.dpk') or SameText(LExtension, '.dproj') then
  begin
    LProjectFileName := ChangeFileExt(LFileName, '.dproj');
    TDAIOTA.RequireNoReparseWritePath(LProjectFileName);
    TDAIOTA.RequireNoReparseWritePath(LProjectFileName + '.local');
  end;
end;

function CloseEditorTab(const AFileName: string): TJSONObject;
var
  LFileName: string;
  LClosed: Boolean;
begin
  if Trim(AFileName) = '' then
    raise EArgumentException.Create('file muss einen Dateinamen enthalten.');
  LFileName := TDAISettings.Instance.ExpandPath(AFileName);
  DAIRequireToolFile(LFileName);
  LClosed := False;
  TDAIOTA.RunOnMainThread(
    procedure
    var
      LEditorViews: IOTAEditorViewServices;
      LSource, LActiveSource: IOTASourceEditor;
      LExpectedView, LActiveView: IOTAEditView;
      LModule: IOTAModule;
      LReason: string;
      LEditorIndex: Integer;
    begin
      if not Supports(BorlandIDEServices, IOTAEditorViewServices, LEditorViews) then
        raise EInvalidOperation.Create('Die IDE stellt keine Dienste für Editoransichten bereit.');
      LSource := TDAIOTA.FindSourceEditor(LFileName);
      if not Assigned(LSource) or (LSource.EditViewCount = 0) then
        raise EArgumentException.CreateFmt('Für diese Datei ist kein Quelltext-Tab geöffnet: %s', [LFileName]);
      if LSource.EditViewCount <> 1 then
        raise EInvalidOperation.CreateFmt('Für diese Datei sind mehrere Quelltextansichten geöffnet: %s', [LFileName]);
      LExpectedView := LSource.EditViews[0];
      if not Assigned(LExpectedView) then
        raise EInvalidOperation.CreateFmt('Die Editoransicht ist nicht verfügbar: %s', [LFileName]);

      LSource.Show;
      if not ActiveSource(LActiveSource, LActiveView, LReason) or
        not TDAIOTA.SameFile(LActiveSource.FileName, LFileName) or not LExpectedView.SameView(LActiveView) then
        raise EInvalidOperation.CreateFmt('Der geöffnete Quelltext-Tab konnte nicht eindeutig aktiviert werden: %s', [LFileName]);
      RequireWritableEditedFile(LActiveSource);
      LModule := TDAIOTA.FindModuleByFileName(LFileName);
      if Assigned(LModule) then
        for LEditorIndex := 0 to LModule.ModuleFileCount - 1 do
          RequireWritableEditedFile(LModule.ModuleFileEditors[LEditorIndex]);

      // A native close may invalidate the view and buffer interfaces.
      LModule := nil;
      LSource := nil;
      LExpectedView := nil;
      LActiveView := nil;
      LActiveSource := nil;
      LEditorViews.CloseActiveEditorView;
      LSource := TDAIOTA.FindSourceEditor(LFileName);
      LClosed := not Assigned(LSource) or (LSource.EditViewCount = 0);
    end);
  Result := TJSONObject.Create;
  Result.AddPair('file', LFileName);
  Result.AddPair('closed', TJSONBool.Create(LClosed));
end;

function ValidUTF8(const ABytes: TBytes): Boolean;
var
  LIndex, LRemaining, LStep: Integer;
  LCode, LMinimum: Cardinal;
  LByte: Byte;
begin
  Result := False;
  LIndex := 0;
  while LIndex < Length(ABytes) do
  begin
    LByte := ABytes[LIndex];
    if LByte = 0 then
      Exit;
    if LByte < $80 then
    begin
      Inc(LIndex);
      Continue;
    end;
    if (LByte >= $C2) and (LByte <= $DF) then
    begin
      LRemaining := 1;
      LCode := LByte and $1F;
      LMinimum := $80;
    end
    else if (LByte >= $E0) and (LByte <= $EF) then
    begin
      LRemaining := 2;
      LCode := LByte and $0F;
      LMinimum := $800;
    end
    else if (LByte >= $F0) and (LByte <= $F4) then
    begin
      LRemaining := 3;
      LCode := LByte and $07;
      LMinimum := $10000;
    end
    else
      Exit;
    if LIndex + LRemaining >= Length(ABytes) then
      Exit;
    for LStep := 1 to LRemaining do
    begin
      LByte := ABytes[LIndex + LStep];
      if (LByte and $C0) <> $80 then
        Exit;
      LCode := (LCode shl 6) or (LByte and $3F);
    end;
    if (LCode < LMinimum) or (LCode > $10FFFF) or ((LCode >= $D800) and (LCode <= $DFFF)) then
      Exit;
    Inc(LIndex, LRemaining + 1);
  end;
  Result := True;
end;

function ReadSource(const ASource: IOTASourceEditor; out ABytes: TBytes; out AText, AReason: string): Boolean;
var
  LReader: IOTAEditReader;
  LChunk: TBytes;
  LRead, LSize, LRequest, LCapacity: Integer;
begin
  Result := False;
  ABytes := nil;
  AText := '';
  AReason := 'reader_unavailable';
  LReader := ASource.CreateReader;
  if not Assigned(LReader) then
    Exit;
  SetLength(LChunk, 16384);
  LSize := 0;
  LCapacity := 0;
  repeat
    LRequest := Length(LChunk);
    if LSize + LRequest > CMaximumSourceBytes + 1 then
      LRequest := CMaximumSourceBytes + 1 - LSize;
    if LRequest < 1 then
    begin
      AReason := 'source_too_large';
      Exit;
    end;
    LRead := LReader.GetText(LSize, PAnsiChar(@LChunk[0]), LRequest);
    if (LRead < 0) or (LRead > LRequest) then
    begin
      AReason := 'reader_invalid_result';
      Exit;
    end;
    if LRead > 0 then
    begin
      if LSize + LRead > LCapacity then
      begin
        LCapacity := LCapacity * 2;
        if LCapacity < LSize + LRead then
          LCapacity := LSize + LRead;
        if LCapacity > CMaximumSourceBytes + 1 then
          LCapacity := CMaximumSourceBytes + 1;
        SetLength(ABytes, LCapacity);
      end;
      Move(LChunk[0], ABytes[LSize], LRead);
      Inc(LSize, LRead);
    end;
    if LSize > CMaximumSourceBytes then
    begin
      AReason := 'source_too_large';
      Exit;
    end;
  until LRead < LRequest;
  LReader := nil;
  SetLength(ABytes, LSize);
  // ToolsAPI readers may include a final terminator; embedded NULs are rejected.
  if LSize > 0 then
    if ABytes[LSize - 1] = 0 then
      SetLength(ABytes, LSize - 1);
  if not ValidUTF8(ABytes) then
  begin
    AReason := 'invalid_utf8';
    Exit;
  end;
  AText := TEncoding.UTF8.GetString(ABytes);
  if not TDAISourceExpression.ValidUnicode(AText) then
  begin
    AReason := 'invalid_unicode';
    Exit;
  end;
  AReason := '';
  Result := True;
end;

end.
