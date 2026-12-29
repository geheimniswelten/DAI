program Test.EditorContext;
{$APPTYPE CONSOLE}
uses
  System.SysUtils, System.JSON, ToolsAPI,
  h5u.DAI.Types, h5u.DAI.OTA.SourceBuffer,
  h5u.DAI.OTA.Helpers, h5u.DAI.OTA.EditorContext, DAI.CursorExpression.Fixture;

type
  TProjectStub = class(TInterfacedObject, IOTAEditor, IOTAProject, IOTAProjectGroup)
  private
    FFileName: string;
  public
    constructor Create(const AFileName: string);
    function GetFileName: string;
    function GetModified: Boolean;
  end;

var
  Checks: Integer;
  Source: TSourceStub;
  View: TViewStub;
  Module: TModuleStub;
  IDE: TIDEStub;
  Block: TBlockStub;
  Options: TDAIEditorContextOptions;

constructor TProjectStub.Create(const AFileName: string);
begin
  inherited Create;
  FFileName := AFileName;
end;

function TProjectStub.GetModified: Boolean;
begin
  Result := False;
end;

function TProjectStub.GetFileName: string;
begin
  Result := FFileName;
end;

procedure Check(const ACondition: Boolean; const AMessage: string);
begin
  Inc(Checks);
  if not ACondition then raise Exception.Create(AMessage);
end;

procedure Setup(const AText: string; const ACursor: Integer);
begin
  BorlandIDEServices := nil;
  IDE := TIDEStub.Create;
  BorlandIDEServices := IDE;
  Module := TModuleStub.Create;
  IDE.Module := Module;
  Source := TSourceStub.Create;
  Module.Editor := Source;
  Source.Name := 'C:\workspace\Unit1.pas';
  Source.SetText(AText);
  View := TViewStub.Create(Source);
  SetLength(Source.Views, 1);
  Source.Views[0] := View;
  IDE.View := View;
  View.SetCursorIndex(ACursor);
  Block := TBlockStub.Create;
  View.Selection := Block;
  WorkspaceAllowed := True;
  ReferenceAllowed := False;
  FixtureLoadedFileNames := nil;
  Options := Default(TDAIEditorContextOptions);
  Options.MaximumCharacters := 4096;
end;

function Obj(const AParent: TJSONObject; const AName: string): TJSONObject;
begin
  Check(AParent.GetValue(AName) is TJSONObject, 'missing object ' + AName + ': ' + AParent.ToJSON);
  Result := TJSONObject(AParent.GetValue(AName));
end;

procedure CheckSnapshotMetadata;
var
  LResult: TJSONObject;
  LFiles: TJSONArray;
begin
  Setup('unit Sample;', 0);
  IDE.Project := TProjectStub.Create('C:\workspace\Example.dproj');
  IDE.Group := TProjectStub.Create('C:\workspace\Group.groupproj');
  FixtureLoadedFileNames := [Source.Name, 'C:\workspace\Other.dfm'];
  LResult := TDAIEditorContextService.Read('', Options);
  try
    Check(LResult.GetValue<Boolean>('available'), 'metadata captures the active editor with no expected text path');
    Check(LResult.GetValue('open_files') = nil, 'file inventory is optional');
    Check(LResult.GetValue<string>('active_project') = 'C:\workspace\Example.dproj', 'active project path');
    Check(LResult.GetValue<string>('project_group') = 'C:\workspace\Group.groupproj', 'project-group path');
  finally
    LResult.Free;
  end;
  Module.Editor := nil;
  Options.IncludeOpenFiles := True;
  LResult := TDAIEditorContextService.Read('', Options);
  try
    Check(not LResult.GetValue<Boolean>('available'), 'no active source editor');
    Check(LResult.GetValue('position') is TJSONNull, 'no stale cursor outside the source editor');
    Check(LResult.GetValue<string>('active_project') = 'C:\workspace\Example.dproj', 'project remains available without an editor');
    LFiles := LResult.GetValue<TJSONArray>('open_files');
    Check(LFiles.Count = 2, 'loaded file inventory remains available without an editor');
  finally
    LResult.Free;
  end;
end;

procedure CheckPascalBlocks;
const
  CText = 'unit Sample; interface implementation' + #13#10 +
    'procedure Previous; begin end;' + #13#10 +
    'procedure Current;' + #13#10 +
    'begin' + #13#10 +
    '  DoSomething;' + #13#10 +
    'end;' + #13#10 +
    'procedure Following; begin end;' + #13#10 + 'end.';
var
  LResult, LContext, LEnclosing: TJSONObject;
  LBlocks: TJSONArray;
  LOffset: Integer;
begin
  LOffset := Pos('DoSomething', CText) - 1;
  Setup(CText, LOffset);
  Options.Mode := ecEnclosing;
  LResult := TDAIEditorContextService.Read(Source.Name, Options);
  try
    LEnclosing := Obj(Obj(LResult, 'context'), 'block');
    Check(LEnclosing.GetValue<string>('name') = 'Current', 'enclosing procedure name');
    Check(LEnclosing.GetValue<Integer>('start_line') = 3, 'absolute declaration line');
    Check(LEnclosing.GetValue<Integer>('cursor_line') = 3, 'cursor line relative to procedure');
    Check(LEnclosing.GetValue<Integer>('cursor_column') = 3, 'cursor column relative to procedure');
  finally
    LResult.Free;
  end;

  Options.Mode := ecAdjacentBlocks;
  Options.IncludeSelection := True;
  Options.BlocksBefore := 1;
  Options.BlocksAfter := 1;
  Block.IsVisible := True;
  Block.IsValid := True;
  Block.StartRow := 5;
  Block.EndRow := 5;
  Block.BlockText := 'DoSomething';
  Source.SelectionStart := LOffset;
  Source.SelectionAfter := LOffset + Length(Block.BlockText);
  LResult := TDAIEditorContextService.Read(Source.Name, Options);
  try
    Check(Obj(LResult, 'selection').GetValue<string>('text') = 'DoSomething', 'selection is independent of adjacent blocks');
    LContext := Obj(LResult, 'context');
    LBlocks := LContext.GetValue<TJSONArray>('previous');
    Check((LBlocks.Count = 1) and (TJSONObject(LBlocks.Items[0]).GetValue<string>('name') = 'Previous'), 'previous complete sibling');
    LBlocks := LContext.GetValue<TJSONArray>('next');
    Check((LBlocks.Count = 1) and (TJSONObject(LBlocks.Items[0]).GetValue<string>('name') = 'Following'), 'next complete sibling');
  finally
    LResult.Free;
  end;
end;

procedure Tests;
var R, C, L, S: TJSONObject;
  Text: string;
begin
  Setup('first' + #13#10 + 'second' + #13#10 + 'third' + #13#10 + 'fourth', 9);
  Check(TDAIEditorContextService.CurrentFileName = Source.Name, 'current file metadata');
  Check(Source.ReadersCreated = 0, 'file metadata does not read source');
  Options.Mode := ecPosition;
  R := TDAIEditorContextService.Read(Source.Name, Options);
  try
    Check(R.GetValue<Boolean>('available'), 'position available: ' + R.ToJSON);
    Check(Source.ReadersCreated = 0, 'position mode does not create reader');
    L := Obj(R, 'position');
    Check(L.GetValue<Integer>('line') = 2, 'position line');
  finally R.Free; end;
  Options.Mode := ecLines;
  R := TDAIEditorContextService.Read('C:\workspace\Other.pas', Options);
  try
    Check(not R.GetValue<Boolean>('available'), 'stale file rejected');
    Check(R.GetValue<string>('reason_code') = 'editor_changed', 'stale file reason: ' + R.ToJSON);
    Check(Source.ReadersCreated = 0, 'stale file rejected before source read');
  finally R.Free; end;
  R := TDAIEditorContextService.Read(Source.Name, Options,
    function(const AFileName: string): Boolean
    begin
      Result := False;
    end);
  try
    Check(R.GetValue<string>('reason_code') = 'access_context_changed', 'source authority is rechecked');
    Check(Source.ReadersCreated = 0, 'changed permission scope cannot read source');
  finally
    R.Free;
  end;
  Options.LinesBefore := 1;
  Options.LinesAfter := 1;
  R := TDAIEditorContextService.Read(Source.Name, Options);
  try
    Check(R.GetValue<Boolean>('available'), 'lines available: ' + R.ToJSON);
    C := Obj(R, 'context');
    Check(C.GetValue<Boolean>('available'), 'line context available: ' + R.ToJSON);
    L := C;
    Check(L.GetValue<Integer>('start_line') = 1, 'line window start');
    Check(L.GetValue<Integer>('end_line') = 3, 'line window end');
    Text := L.GetValue<string>('text');
    Check((Pos('first', Text) > 0) and (Pos('second', Text) > 0) and
      (Pos('third', Text) > 0) and (Pos('fourth', Text) = 0), 'line window text: ' + Text);
    Check(Source.ReadersCreated = 1, 'line window reads snapshot');
  finally R.Free; end;
  Setup('first' + #13#10 + 'second' + #13#10 + 'third' + #13#10 + 'fourth', 9);
  Block.IsVisible := True;
  Block.IsValid := True;
  Block.StartRow := 2;
  Block.EndRow := 3;
  Block.BlockText := 'second' + #13#10 + 'third';
  Source.SelectionStart := 7;
  Source.SelectionAfter := 20;
  Options.Mode := ecPosition;
  Options.IncludeSelection := True;
  R := TDAIEditorContextService.Read(Source.Name, Options);
  try
    Check(R.GetValue<Boolean>('available'), 'selection available: ' + R.ToJSON);
    S := Obj(R, 'selection');
    Check(S.GetValue<string>('text') = Block.BlockText, 'multiline selection text');
    Check((S.GetValue<Integer>('start_line') = 2) and (S.GetValue<Integer>('end_line') = 3),
      'multiline selection range');
  finally R.Free; end;
  Options.Mode := ecLines;
  Options.LinesBefore := 1;
  Options.LinesAfter := 1;
  R := TDAIEditorContextService.Read(Source.Name, Options);
  try
    C := Obj(R, 'context');
    L := C;
    Check((L.GetValue<Integer>('start_line') = 1) and (L.GetValue<Integer>('end_line') = 4),
      'line window covers whole selection and margins: ' + R.ToJSON);
  finally R.Free; end;
  Options.IncludeSelection := False;
  R := TDAIEditorContextService.Read(Source.Name, Options);
  try
    Check(R.GetValue('selection') is TJSONNull, 'selection text remains optional');
    C := Obj(R, 'context');
    Check((C.GetValue<Integer>('start_line') = 1) and (C.GetValue<Integer>('end_line') = 4),
      'line window uses selection even without returning its text');
  finally R.Free; end;
  Setup('first' + #13#10 + 'second' + #13#10 + 'third', 9);
  Options.Mode := ecLines;
  Source.ReaderMutation := procedure begin View.SetCursorIndex(0); end;
  R := TDAIEditorContextService.Read(Source.Name, Options);
  try
    Check(not R.GetValue<Boolean>('available'), 'cursor change during read rejected');
    Check(R.GetValue<string>('reason_code') = 'editor_changed', 'cursor race reason');
  finally R.Free; end;
  Setup('first' + #13#10 + 'second' + #13#10 + 'third', 9);
  Options.Mode := ecLines;
  Options.LinesBefore := 1;
  Options.LinesAfter := 1;
  Options.MaximumCharacters := 5;
  R := TDAIEditorContextService.Read(Source.Name, Options);
  try
    C := Obj(R, 'context');
    Check(C.GetValue<Boolean>('truncated'), 'line budget reported: ' + R.ToJSON);
    L := C;
    Check(Length(L.GetValue<string>('text')) <= 5, 'line text respects budget');
  finally R.Free; end;
  Text := 'procedure Example; begin Writeln(''long body''); end;';
  Setup(Text, Pos('Writeln', Text) - 1);
  Options.Mode := ecEnclosing;
  Options.MaximumCharacters := 5;
  R := TDAIEditorContextService.Read(Source.Name, Options);
  try
    C := Obj(R, 'context');
    Check(not C.GetValue<Boolean>('available'), 'oversized block unavailable: ' + R.ToJSON);
    Check(C.GetValue<string>('reason_code') = 'budget_exceeded', 'block budget reason: ' + R.ToJSON);
    Check((C.GetValue('block') = nil) or (C.GetValue('block') is TJSONNull),
      'partial block never presented as complete');
  finally R.Free; end;
  BorlandIDEServices := nil;
end;

procedure CheckProtectedTab;
begin
  Setup('unchanged', 0);
  Source.Name := 'C:\workspace\Other.dai.permissions.json';
  try
    CloseEditorTab(Source.Name).Free;
    Check(False, 'protected policy tab must not be activated for closing');
  except
    on E: EDAIAccessDenied do
      Check(Source.ReadersCreated = 0, 'protected policy rejected before editor access');
  end;
  BorlandIDEServices := nil;
end;

begin
  try
    Tests;
    CheckProtectedTab;
    CheckSnapshotMetadata;
    CheckPascalBlocks;
    BorlandIDEServices := nil;
    Writeln('PASS: ', Checks, ' editor context checks');
  except
    on E: Exception do
    begin
      Writeln('FAIL after ', Checks, ' checks: ', E.Message);
      Halt(1);
    end;
  end;
end.
