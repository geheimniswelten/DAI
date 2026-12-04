program TestEditorContextBlocks;
{$APPTYPE CONSOLE}
uses System.SysUtils, h5u.DAI.EditorContext.Blocks;
var S: string; B: TDAIEditorBlock; Prev, Next: TArray<TDAIEditorBlock>; P: Integer;
procedure Check(Value: Boolean; const MessageText: string);
begin if not Value then raise Exception.Create(MessageText) end;
begin
  S := 'unit U; interface type TThing = class procedure X; end; implementation ' +
    'procedure A; begin end; procedure B; procedure Inner; begin case 1 of 1: begin end; end; end; begin Inner; end; ' +
    'procedure C; begin writeln(''end; procedure X;''); try X; finally X; end; end; end.';
  P := Pos('case 1', S)-1;
  Check(FindEnclosingEditorBlock(S, P, B) and (B.Name = 'Inner'), 'nested block');
  Check(Copy(S, B.StartOffset+1, B.EndOffset-B.StartOffset) = 'procedure Inner; begin case 1 of 1: begin end; end; end;', 'nested range');
  P := Pos('begin Inner;', S)+5;
  FindAdjacentEditorBlocks(S, P, P, 2, 2, Prev, Next);
  Check((Length(Prev)=1) and (Prev[0].Name='A') and (Length(Next)=1) and (Next[0].Name='C'), 'siblings');
  Check(FindEnclosingEditorBlock(S, Pos('TThing', S)-1, B) and (B.Kind='class') and
    (Copy(S, B.StartOffset+1, B.EndOffset-B.StartOffset)='TThing = class procedure X; end;'), 'class');
  Check(not FindEnclosingEditorBlock('procedure Broken; begin if X then begin end;', 25, B), 'incomplete');
  Check(not FindEnclosingEditorBlock('{$IFDEF X} procedure X; begin end; {$ENDIF}', 26, B), 'conditional');
  S := 'unit U; interface type TBox<T> = class end; implementation {$IFDEF FOO} garbage {$ENDIF} {$I test.inc} procedure Safe; begin end; end.';
  Check(FindEnclosingEditorBlock(S, Pos('TBox', S)-1, B) and (B.Kind='class'), 'generic type');
  Check(FindEnclosingEditorBlock(S, Pos('Safe', S)-1, B) and (B.Name='Safe'), 'unrelated directives');
  S := '{$IFOPT R+}{$ENDIF} unit U; interface procedure Declared; implementation ' +
    'type TCallback = reference to procedure; procedure Fwd; forward; ' +
    'procedure Ext; external ''lib''; procedure Safe; type TLocal = record V: Integer; end; ' +
    'var R: record X: Integer; end; begin Call(procedure begin if X then begin X; end; end); end; end.';
  Check(not FindEnclosingEditorBlock(S, Pos('Declared', S)-1, B), 'interface prototype');
  Check(not FindEnclosingEditorBlock(S, Pos('Fwd', S)-1, B), 'forward');
  Check(not FindEnclosingEditorBlock(S, Pos('Ext', S)-1, B), 'external');
  Check(FindEnclosingEditorBlock(S, Pos('Call(', S)-1, B) and (B.Name='Safe'), 'anonymous and local record');
  S := 'unit U; interface type TOuter = class type TInner = class end; end; implementation end.';
  Check(FindEnclosingEditorBlock(S, Pos('TOuter', S)-1, B) and
    (Copy(S, B.StartOffset+1, B.EndOffset-B.StartOffset) = 'TOuter = class type TInner = class end; end;'), 'nested class range');
  S := 'unit U; interface implementation (*$IF Defined(X)*) junk (*$ENDIF*) {$I' + #9 + 'x.inc} procedure Good; begin end; end.';
  Check(FindEnclosingEditorBlock(S, Pos('Good', S)-1, B) and (B.Name='Good'), 'directive delimiters and tab include');
  S := 'unit U; interface implementation procedure Bad; begin {$IFDEF X} begin {$ENDIF} end; procedure Other; begin end; end.';
  Check(not FindEnclosingEditorBlock(S, Pos('Bad', S)-1, B), 'conditional in body');
  S := 'unit U; interface type TEnum = (One, Two); TSet = set of TEnum; ' +
    'TArr = array[0..2] of Integer; TAlias = Integer; ' +
    'TProc = procedure(X: Integer) of object; stdcall; ' +
    'const Value = 2; implementation end.';
  Check(FindEnclosingEditorBlock(S, Pos('TEnum', S)-1, B) and (B.Kind='type') and
    (Copy(S, B.StartOffset+1, B.EndOffset-B.StartOffset)='TEnum = (One, Two);'), 'enum');
  Check(FindEnclosingEditorBlock(S, Pos('TSet', S)-1, B) and (B.Name='TSet'), 'set');
  Check(FindEnclosingEditorBlock(S, Pos('TArr', S)-1, B) and (B.Name='TArr'), 'array');
  Check(FindEnclosingEditorBlock(S, Pos('TAlias', S)-1, B) and (B.Name='TAlias'), 'alias');
  Check(FindEnclosingEditorBlock(S, Pos('TProc', S)-1, B) and
    (Copy(S, B.StartOffset+1, B.EndOffset-B.StartOffset)=
      'TProc = procedure(X: Integer) of object; stdcall;'), 'procedural type');
  Check(not FindEnclosingEditorBlock(S, Pos('Value =', S)-1, B), 'constant excluded');
  S := 'unit U; interface type TBroken = Integer const Value = 2; implementation end.';
  Check(not FindEnclosingEditorBlock(S, Pos('TBroken', S)-1, B), 'incomplete simple type');
  Writeln('Editor context block tests passed');
end.
