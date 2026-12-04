unit h5u.DAI.OTA.EditorContext;

interface

uses
  System.JSON;

type
  TDAIEditorContextMode = (ecPosition, ecLines, ecEnclosing, ecAdjacentBlocks);

  TDAIEditorContextOptions = record
    Mode: TDAIEditorContextMode;
    IncludeOpenFiles, IncludeSelection: Boolean;
    LinesBefore, LinesAfter, BlocksBefore, BlocksAfter, MaximumCharacters: Integer;
  end;

  TDAIEditorContextCheck = reference to function(const AFileName: string): Boolean;

  TDAIEditorContextService = class sealed
  public
    class function CurrentFileName: string; static;
    class function Read(const AExpectedFile: string; const AOptions: TDAIEditorContextOptions; const ACheckAccess: TDAIEditorContextCheck = nil): TJSONObject; static;
  end;

implementation

{$B-}

uses
  System.Math,
  System.SysUtils,
  ToolsAPI,
  h5u.DAI.EditorContext.Blocks,
  h5u.DAI.OTA.Helpers,
  h5u.DAI.OTA.SourceBuffer;

type
  TEditorSelection = record
    Visible, Contiguous: Boolean;
    FirstByte, AfterByte: Integer;
    Text: string;
  end;

  TEditorSnapshot = record
    FileName, ProjectGroup, ActiveProject, Text, Reason, SelectionReason: string;
    OpenFiles: TArray<string>;
    Position: TOTAEditPos;
    HasPosition, HasSelection: Boolean;
    CursorOffset, SelectionStart, SelectionEnd: Integer;
  end;

function HasText(const AOptions: TDAIEditorContextOptions): Boolean;
begin
  Result := (AOptions.Mode <> ecPosition) or AOptions.IncludeSelection;
end;

function TextIndex(const ABytes: TBytes; const AOffset: Integer; out AIndex: Integer): Boolean;
begin
  Result := (AOffset >= 0) and (AOffset <= Length(ABytes));
  if not Result then
    Exit;
  if (AOffset < Length(ABytes)) and ((ABytes[AOffset] and $C0) = $80) then
    Exit(False);
  AIndex := TEncoding.UTF8.GetCharCount(ABytes, 0, AOffset);
end;

function CursorByteOffset(const AView: IOTAEditView; const ACursor: TOTAEditPos): Integer;
var
  LPosition: TOTAEditPos;
  LCharPosition: TOTACharPos;
begin
  LPosition := ACursor;
  LCharPosition := Default(TOTACharPos);
  AView.ConvertPos(True, LPosition, LCharPosition);
  Result := AView.CharPosToPos(LCharPosition);
  AView.ConvertPos(False, LPosition, LCharPosition);
  if (LPosition.Line <> ACursor.Line) or (LPosition.Col <> ACursor.Col) then
    Result := -1;
end;

function ReadSelection(const ASource: IOTASourceEditor; const AView: IOTAEditView): TEditorSelection;
var
  LBlock: IOTAEditBlock;
begin
  Result := Default(TEditorSelection);
  LBlock := AView.Block;
  Result.Visible := Assigned(LBlock) and LBlock.Visible and LBlock.IsValid and (LBlock.Size > 0);
  if not Result.Visible then
    Exit;
  Result.Contiguous := not (LBlock.Style in [btColumn, btUnknown]);
  if not Result.Contiguous then
    Exit;
  Result.FirstByte := AView.CharPosToPos(ASource.BlockStart);
  Result.AfterByte := AView.CharPosToPos(ASource.BlockAfter);
  Result.Text := LBlock.Text;
end;

function SameSelection(const ALeft, ARight: TEditorSelection): Boolean;
begin
  Result := (ALeft.Visible = ARight.Visible) and (ALeft.Contiguous = ARight.Contiguous) and
    (ALeft.FirstByte = ARight.FirstByte) and (ALeft.AfterByte = ARight.AfterByte) and (ALeft.Text = ARight.Text);
end;

function CaptureEditor(const AExpectedFile: string; const AOptions: TDAIEditorContextOptions; const ACheckAccess: TDAIEditorContextCheck): TEditorSnapshot;
var
  LModules: IOTAModuleServices;
  LProject: IOTAProject;
  LGroup: IOTAProjectGroup;
  LSource, LAfterSource: IOTASourceEditor;
  LView, LAfterView: IOTAEditView;
  LAfterPosition: TOTAEditPos;
  LSelection: TEditorSelection;
  LBytes: TBytes;
  LFileName, LReason: string;
  LCursorByte: Integer;
  LReadSelection: Boolean;
begin
  Result := Default(TEditorSnapshot);
  Result.CursorOffset := -1;
  if Supports(BorlandIDEServices, IOTAModuleServices, LModules) then
  begin
    LGroup := LModules.MainProjectGroup;
    if Assigned(LGroup) then
      Result.ProjectGroup := LGroup.FileName;
    LProject := LModules.GetActiveProject;
    if Assigned(LProject) then
      Result.ActiveProject := LProject.FileName;
  end;
  if AOptions.IncludeOpenFiles then
    Result.OpenFiles := TDAIOTA.LoadedFileNames;
  if not ActiveSource(LSource, LView, Result.Reason) then
  begin
    if HasText(AOptions) and (AExpectedFile <> '') then
      Result.Reason := 'editor_changed';
    Exit;
  end;
  Result.Reason := '';
  LFileName := LSource.FileName;
  if HasText(AOptions) and ((AExpectedFile = '') or not TDAIOTA.SameFile(LFileName, AExpectedFile)) then
  begin
    Result.Reason := 'editor_changed';
    Exit;
  end;
  Result.FileName := LFileName;
  Result.Position := LView.CursorPos;
  Result.HasPosition := (Result.Position.Line >= 1) and (Result.Position.Col >= 1);
  if not Result.HasPosition then
  begin
    Result.Reason := 'invalid_cursor';
    Exit;
  end;
  if not HasText(AOptions) then
    Exit;
  if not (TDAIOTA.IsWorkspaceFile(LFileName) or TDAIOTA.IsReadOnlyReferenceFile(LFileName)) then
  begin
    Result.Reason := 'access_denied';
    Exit;
  end;
  if Assigned(ACheckAccess) and not ACheckAccess(LFileName) then
  begin
    Result.Reason := 'access_context_changed';
    Exit;
  end;

  // Selection is needed as an anchor in lines/adjacent mode even if its text is omitted.
  LReadSelection := AOptions.IncludeSelection or (AOptions.Mode in [ecLines, ecAdjacentBlocks]);
  LSelection := Default(TEditorSelection);
  if LReadSelection then
    LSelection := ReadSelection(LSource, LView);
  LCursorByte := -1;
  if (AOptions.Mode = ecEnclosing) or ((AOptions.Mode = ecAdjacentBlocks) and not LSelection.Visible) then
    LCursorByte := CursorByteOffset(LView, Result.Position);
  if not ReadSource(LSource, LBytes, Result.Text, Result.Reason) then
    Exit;

  if not ActiveSource(LAfterSource, LAfterView, LReason) or
     not TDAIOTA.SameFile(LAfterSource.FileName, LFileName) or not LAfterView.SameView(LView) then
  begin
    Result.Reason := 'editor_changed';
    Exit;
  end;
  LAfterPosition := LAfterView.CursorPos;
  if (LAfterPosition.Line <> Result.Position.Line) or (LAfterPosition.Col <> Result.Position.Col) or
     (LReadSelection and not SameSelection(LSelection, ReadSelection(LAfterSource, LAfterView))) then
  begin
    Result.Reason := 'editor_changed';
    Exit;
  end;
  if LCursorByte >= 0 then
    if not TextIndex(LBytes, LCursorByte, Result.CursorOffset) then
      Result.CursorOffset := -1;

  if LSelection.Visible then
  begin
    Result.HasSelection := LSelection.Contiguous and
      TextIndex(LBytes, LSelection.FirstByte, Result.SelectionStart) and
      TextIndex(LBytes, LSelection.AfterByte, Result.SelectionEnd) and
      (Result.SelectionEnd > Result.SelectionStart) and
      (Copy(Result.Text, Result.SelectionStart + 1, Result.SelectionEnd - Result.SelectionStart) = LSelection.Text);
    if not Result.HasSelection then
      Result.SelectionReason := 'unsupported_selection';
  end;
end;

procedure OffsetPosition(const AText: string; const AOffset: Integer; out ALine, AColumn: Integer);
var
  LIndex: Integer;
begin
  ALine := 1;
  AColumn := 1;
  LIndex := 1;
  while LIndex <= AOffset do
  begin
    if CharInSet(AText[LIndex], [#13, #10]) then
    begin
      Inc(ALine);
      AColumn := 1;
      if (AText[LIndex] = #13) and (LIndex < AOffset) and (AText[LIndex + 1] = #10) then
        Inc(LIndex);
    end
    else
      Inc(AColumn);
    Inc(LIndex);
  end;
end;

function LineStart(const AText: string; const ALine: Integer): Integer;
var
  LIndex, LLine: Integer;
begin
  LIndex := 1;
  LLine := 1;
  while (LIndex <= Length(AText)) and (LLine < ALine) do
  begin
    if CharInSet(AText[LIndex], [#13, #10]) then
    begin
      Inc(LLine);
      if (AText[LIndex] = #13) and (LIndex < Length(AText)) and (AText[LIndex + 1] = #10) then
        Inc(LIndex);
    end;
    Inc(LIndex);
  end;
  Result := LIndex - 1;
end;

procedure AddPosition(const AObject: TJSONObject; const AText: string; const AOffset: Integer; const APrefix: string);
var
  LLine, LColumn: Integer;
begin
  OffsetPosition(AText, AOffset, LLine, LColumn);
  AObject.AddPair(APrefix + 'line', TJSONNumber.Create(LLine));
  AObject.AddPair(APrefix + 'column', TJSONNumber.Create(LColumn));
end;

function NullableString(const AValue: string): TJSONValue;
begin
  if AValue = '' then
    Result := TJSONNull.Create
  else
    Result := TJSONString.Create(AValue);
end;

function SelectionJSON(const ASnapshot: TEditorSnapshot; const AInclude: Boolean; var ABudget: Integer): TJSONValue;
var
  LSelection: TJSONObject;
  LLength: Integer;
begin
  if not AInclude or not ASnapshot.HasSelection then
    Exit(TJSONNull.Create);
  LSelection := TJSONObject.Create;
  AddPosition(LSelection, ASnapshot.Text, ASnapshot.SelectionStart, 'start_');
  AddPosition(LSelection, ASnapshot.Text, ASnapshot.SelectionEnd, 'end_');
  LLength := ASnapshot.SelectionEnd - ASnapshot.SelectionStart;
  if LLength <= ABudget then
  begin
    LSelection.AddPair('text', Copy(ASnapshot.Text, ASnapshot.SelectionStart + 1, LLength));
    Dec(ABudget, LLength);
  end
  else
  begin
    LSelection.AddPair('text', TJSONNull.Create);
    LSelection.AddPair('reason_code', 'budget_exceeded');
  end;
  Result := LSelection;
end;

function BlockJSON(const AText: string; const ABlock: TDAIEditorBlock; const ACursor: Integer): TJSONObject;
var
  LText: string;
begin
  Result := TJSONObject.Create;
  Result.AddPair('kind', ABlock.Kind);
  Result.AddPair('name', ABlock.Name);
  AddPosition(Result, AText, ABlock.StartOffset, 'start_');
  AddPosition(Result, AText, ABlock.EndOffset, 'end_');
  LText := Copy(AText, ABlock.StartOffset + 1, ABlock.EndOffset - ABlock.StartOffset);
  Result.AddPair('text', LText);
  if (ACursor >= ABlock.StartOffset) and (ACursor < ABlock.EndOffset) then
    AddPosition(Result, LText, ACursor - ABlock.StartOffset, 'cursor_');
end;

procedure AddLines(const AContext: TJSONObject; const ASnapshot: TEditorSnapshot; const AOptions: TDAIEditorContextOptions; const ABudget: Integer);
var
  LFirstLine, LLastLine, LTotalLines, LColumn, LStart, LLength: Integer;
  LText: string;
  LTruncated: Boolean;
begin
  LFirstLine := ASnapshot.Position.Line;
  LLastLine := LFirstLine;
  if ASnapshot.HasSelection then
  begin
    OffsetPosition(ASnapshot.Text, ASnapshot.SelectionStart, LFirstLine, LColumn);
    OffsetPosition(ASnapshot.Text, ASnapshot.SelectionEnd, LLastLine, LColumn);
    if LColumn = 1 then
      Dec(LLastLine);
  end;
  OffsetPosition(ASnapshot.Text, Length(ASnapshot.Text), LTotalLines, LColumn);
  LFirstLine := Max(1, Min(LTotalLines, LFirstLine) - AOptions.LinesBefore);
  LLastLine := Min(LTotalLines, LLastLine + AOptions.LinesAfter);
  LStart := LineStart(ASnapshot.Text, LFirstLine);
  LLength := LineStart(ASnapshot.Text, LLastLine + 1) - LStart;
  LTruncated := LLength > ABudget;
  AContext.AddPair('requested_end_line', TJSONNumber.Create(LLastLine));
  LText := Copy(ASnapshot.Text, LStart + 1, Min(LLength, ABudget));
  if (LText <> '') and CharInSet(LText[Length(LText)], [#13]) and LTruncated then
    if ASnapshot.Text[LStart + Length(LText) + 1] = #10 then
      SetLength(LText, Length(LText) - 1);
  if (LText <> '') and (Ord(LText[Length(LText)]) >= $D800) and (Ord(LText[Length(LText)]) <= $DBFF) then
    SetLength(LText, Length(LText) - 1);
  if LTruncated then
  begin
    OffsetPosition(ASnapshot.Text, LStart + Length(LText), LLastLine, LColumn);
    if (LText <> '') and (LColumn = 1) then
      Dec(LLastLine);
    LLastLine := Max(LFirstLine, LLastLine);
  end;
  AContext.AddPair('start_line', TJSONNumber.Create(LFirstLine));
  AContext.AddPair('end_line', TJSONNumber.Create(LLastLine));
  AContext.AddPair('truncated', TJSONBool.Create(LTruncated));
  AContext.AddPair('text', LText);
end;

function BlockLanguage(const AFileName: string): Boolean;
var
  LExtension: string;
begin
  LExtension := ExtractFileExt(AFileName);
  Result := SameText(LExtension, '.pas') or SameText(LExtension, '.inc') or SameText(LExtension, '.dpr') or SameText(LExtension, '.dpk');
end;

function AddBlockContext(const AContext: TJSONObject; const ASnapshot: TEditorSnapshot; const AOptions: TDAIEditorContextOptions; ABudget: Integer): string;
var
  LBlock: TDAIEditorBlock;
  LBefore, LAfter: TArray<TDAIEditorBlock>;
  LPrevious, LNext: TJSONArray;
  LFirst, LAfterAnchor, LOmitted: Integer;

  procedure Append(const AList: TJSONArray; const ABlocks: TArray<TDAIEditorBlock>);
  var
    LItem: TDAIEditorBlock;
    LLength: Integer;
  begin
    for LItem in ABlocks do
    begin
      LLength := LItem.EndOffset - LItem.StartOffset;
      if LLength <= ABudget then
      begin
        AList.AddElement(BlockJSON(ASnapshot.Text, LItem, -1));
        Dec(ABudget, LLength);
      end
      else
        Inc(LOmitted);
    end;
  end;

begin
  if not BlockLanguage(ASnapshot.FileName) then
    Exit('unsupported_language');
  if AOptions.Mode = ecEnclosing then
  begin
    if ASnapshot.CursorOffset < 0 then
      Exit('virtual_cursor');
    if not FindEnclosingEditorBlock(ASnapshot.Text, ASnapshot.CursorOffset, LBlock) then
      Exit('block_not_found');
    if LBlock.EndOffset - LBlock.StartOffset > ABudget then
      Exit('budget_exceeded');
    AContext.AddPair('block', BlockJSON(ASnapshot.Text, LBlock, ASnapshot.CursorOffset));
    Exit('');
  end;

  if ASnapshot.SelectionReason <> '' then
    Exit(ASnapshot.SelectionReason);
  LFirst := ASnapshot.CursorOffset;
  LAfterAnchor := LFirst;
  if ASnapshot.HasSelection then
  begin
    LFirst := ASnapshot.SelectionStart;
    LAfterAnchor := ASnapshot.SelectionEnd;
  end;
  if LFirst < 0 then
    Exit('virtual_cursor');
  FindAdjacentEditorBlocks(ASnapshot.Text, LFirst, LAfterAnchor, AOptions.BlocksBefore, AOptions.BlocksAfter, LBefore, LAfter);
  LPrevious := TJSONArray.Create;
  AContext.AddPair('previous', LPrevious);
  LNext := TJSONArray.Create;
  AContext.AddPair('next', LNext);
  LOmitted := 0;
  Append(LPrevious, LBefore);
  Append(LNext, LAfter);
  AContext.AddPair('omitted', TJSONNumber.Create(LOmitted));
  if (Length(LBefore) + Length(LAfter) = 0) and (AOptions.BlocksBefore + AOptions.BlocksAfter > 0) then
    Exit('block_not_found');
  if (LOmitted > 0) and (LPrevious.Count + LNext.Count = 0) then
    Exit('budget_exceeded');
  Result := '';
end;

function SnapshotJSON(const ASnapshot: TEditorSnapshot; const AOptions: TDAIEditorContextOptions): TJSONObject;
const
  CModeNames: array[TDAIEditorContextMode] of string = ('position', 'lines', 'enclosing', 'adjacent_blocks');
var
  LPosition, LContext: TJSONObject;
  LFiles: TJSONArray;
  LFile, LContextReason: string;
  LBudget: Integer;
begin
  Result := TJSONObject.Create;
  try
    Result.AddPair('available', TJSONBool.Create(ASnapshot.Reason = ''));
    Result.AddPair('reason_code', NullableString(ASnapshot.Reason));
    Result.AddPair('mode', CModeNames[AOptions.Mode]);
    Result.AddPair('file', NullableString(ASnapshot.FileName));
    Result.AddPair('project_group', NullableString(ASnapshot.ProjectGroup));
    Result.AddPair('active_project', NullableString(ASnapshot.ActiveProject));
    if AOptions.IncludeOpenFiles then
    begin
      LFiles := TJSONArray.Create;
      Result.AddPair('open_files', LFiles);
      for LFile in ASnapshot.OpenFiles do
        LFiles.Add(LFile);
    end;
    if ASnapshot.HasPosition then
    begin
      LPosition := TJSONObject.Create;
      Result.AddPair('position', LPosition);
      LPosition.AddPair('line', TJSONNumber.Create(ASnapshot.Position.Line));
      LPosition.AddPair('column', TJSONNumber.Create(ASnapshot.Position.Col));
    end
    else
      Result.AddPair('position', TJSONNull.Create);
    Result.AddPair('position_column_unit', 'visual');
    Result.AddPair('selection_column_unit', 'utf16');
    Result.AddPair('block_column_unit', 'utf16');
    LBudget := AOptions.MaximumCharacters;
    if ASnapshot.Reason = '' then
      Result.AddPair('selection', SelectionJSON(ASnapshot, AOptions.IncludeSelection, LBudget))
    else
      Result.AddPair('selection', TJSONNull.Create);
    if AOptions.IncludeSelection then
      Result.AddPair('selection_reason_code', NullableString(ASnapshot.SelectionReason));

    LContext := TJSONObject.Create;
    Result.AddPair('context', LContext);
    LContextReason := ASnapshot.Reason;
    if LContextReason = '' then
      case AOptions.Mode of
        ecLines:
          if ASnapshot.SelectionReason <> '' then
            LContextReason := ASnapshot.SelectionReason
          else
            AddLines(LContext, ASnapshot, AOptions, LBudget);
        ecEnclosing, ecAdjacentBlocks:
          LContextReason := AddBlockContext(LContext, ASnapshot, AOptions, LBudget);
      end;
    LContext.AddPair('available', TJSONBool.Create(LContextReason = ''));
    LContext.AddPair('reason_code', NullableString(LContextReason));
  except
    Result.Free;
    raise;
  end;
end;

class function TDAIEditorContextService.CurrentFileName: string;
var
  LName: string;
begin
  LName := '';
  TDAIOTA.RunOnMainThread(
    procedure
    var
      LSource: IOTASourceEditor;
      LView: IOTAEditView;
      LReason: string;
    begin
      if ActiveSource(LSource, LView, LReason) then
        LName := LSource.FileName;
    end);
  Result := LName;
end;

class function TDAIEditorContextService.Read(const AExpectedFile: string; const AOptions: TDAIEditorContextOptions; const ACheckAccess: TDAIEditorContextCheck): TJSONObject;
var
  LSnapshot: TEditorSnapshot;
begin
  LSnapshot := Default(TEditorSnapshot);
  TDAIOTA.RunOnMainThread(
    procedure
    begin
      try
        LSnapshot := CaptureEditor(AExpectedFile, AOptions, ACheckAccess);
      except
        LSnapshot := Default(TEditorSnapshot);
        LSnapshot.Reason := 'editor_read_failed';
      end;
    end);
  Result := SnapshotJSON(LSnapshot, AOptions);
end;

end.
