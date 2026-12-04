unit h5u.DAI.OTA.SourceBuffer;

interface

uses
  System.SysUtils,
  ToolsAPI;

function ActiveSource(out ASource: IOTASourceEditor; out AView: IOTAEditView; out AReason: string): Boolean;
function ReadSource(const ASource: IOTASourceEditor; out ABytes: TBytes; out AText, AReason: string): Boolean;

implementation

uses
  System.Classes,
  h5u.DAI.OTA.Helpers,
  h5u.DAI.Source.Expression;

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
