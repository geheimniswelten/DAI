unit h5u.DAI.EditorContext.Blocks;

interface

type
  TDAIEditorBlock = record
    StartOffset, EndOffset: Integer;
    Kind, Name: string;
  end;

function FindEnclosingEditorBlock(const AText: string; AOffset: Integer; out ABlock: TDAIEditorBlock): Boolean;
procedure FindAdjacentEditorBlocks(const AText: string; AStartOffset, AEndOffset, ABefore, AAfter: Integer; out APrevious, ANext: TArray<TDAIEditorBlock>);

implementation

{$BOOLEVAL OFF}

uses
  System.SysUtils, System.Math, System.Generics.Collections;

type
  TToken = record
    Text, Original: string;
    StartPos, EndPos: Integer;
  end;
  TBlockInfo = record
    Block: TDAIEditorBlock;
    Parent: Integer;
  end;
  TParser = class
  private
    FTokens: TArray<TToken>;
    FBlocks: TList<TBlockInfo>;
    FIsUnit: Boolean;
    function IsAt(I: Integer; const S: string): Boolean;
    function ParseRoutine(var I: Integer; Parent: Integer): Boolean;
    procedure ParseType(var I: Integer; Parent: Integer);
    procedure ParseSimpleType(var I: Integer; Parent: Integer);
    procedure AddBlock(StartIndex, EndIndex, Parent: Integer; const Kind, Name: string);
  public
    constructor Create(const Text: string);
    destructor Destroy; override;
    procedure Parse;
  end;

function IsIdent(C: Char): Boolean;
begin
  Result := CharInSet(C, ['A'..'Z', 'a'..'z', '0'..'9', '_', '&']) or (Ord(C) > 127);
end;

constructor TParser.Create(const Text: string);
var
  L: TList<TToken>;
  T: TToken;
  I, Start, N, Q, Run, ConditionalDepth, DirectiveStart: Integer;
  Directive: string;
  Close: Char;
  Closed: Boolean;
begin
  inherited Create;
  FBlocks := TList<TBlockInfo>.Create;
  L := TList<TToken>.Create;
  try
    I := 1; N := Length(Text); ConditionalDepth := 0;
    while I <= N do
    begin
      if (Text[I] <= ' ') or (Text[I] = #$FEFF) then begin Inc(I); Continue end;
      if (Text[I] = '/') and (I < N) and (Text[I+1] = '/') then
      begin
        while (I <= N) and not CharInSet(Text[I], [#10, #13]) do Inc(I);
        Continue;
      end;
      if (Text[I] = '{') or ((Text[I] = '(') and (I < N) and (Text[I+1] = '*')) then
      begin
        // Conditional groups are opaque, but unrelated declarations remain usable.
        if ((Text[I] = '{') and (I < N) and (Text[I+1] = '$')) or
          ((Text[I] = '(') and (I+2 <= N) and (Text[I+2] = '$')) then
        begin
          Start := I;
          if Text[I] = '{' then begin Close := '}'; Inc(I, 2) end
          else begin Close := ')'; Inc(I, 3) end;
          DirectiveStart := I;
          while (I <= N) and CharInSet(Text[I], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do Inc(I);
          Directive := UpperCase(Copy(Text, DirectiveStart, I-DirectiveStart));
          while I <= N do
          begin
            if (Close = '}') and (Text[I] = '}') then Break;
            if (Close = ')') and (Text[I] = '*') and (I < N) and (Text[I+1] = ')') then Break;
            Inc(I);
          end;
          if I > N then begin L.Clear; Break end;
          if Close = ')' then Inc(I, 2) else Inc(I);
          if (Directive = 'IF') or (Directive = 'IFDEF') or (Directive = 'IFNDEF') or
            (Directive = 'IFOPT') then Inc(ConditionalDepth)
          else if (Directive = 'ENDIF') or (Directive = 'IFEND') then
          begin
            if ConditionalDepth = 0 then begin L.Clear; Break end;
            Dec(ConditionalDepth);
          end;
          if (Directive = 'IF') or (Directive = 'IFDEF') or (Directive = 'IFNDEF') or
            (Directive = 'IFOPT') or (Directive = 'ELSE') or (Directive = 'ELSEIF') or
            (Directive = 'ENDIF') or (Directive = 'IFEND') or
            (Directive = 'INCLUDE') or (Directive = 'I') then
          begin
            T.Text := '#barrier'; T.Original := ''; T.StartPos := Start-1; T.EndPos := I-1;
            L.Add(T);
          end;
          Continue;
        end;
        if Text[I] = '{' then begin Close := '}'; Inc(I) end
        else begin Close := ')'; Inc(I, 2) end;
        Closed := False;
        while I <= N do
        begin
          if (Close = '}') and (Text[I] = '}') then
          begin Inc(I); Closed := True; Break end;
          if (Close = ')') and (Text[I] = '*') and (I < N) and (Text[I+1] = ')') then
          begin Inc(I, 2); Closed := True; Break end;
          // Mixed nested comments are ambiguous; discard the parse.
          if ((Close = '}') and (Text[I] = '(') and (I < N) and (Text[I+1] = '*')) or
            ((Close = ')') and (Text[I] = '{')) then begin I := N+1; Break end;
          Inc(I);
        end;
        if not Closed then begin L.Clear; Break end;
        Continue;
      end;
      Start := I;
      if Text[I] = '''' then
      begin
        Q := 0;
        while (I+Q <= N) and (Text[I+Q] = '''') do Inc(Q);
        Closed := False;
        if (Q >= 3) and (I+Q <= N) and CharInSet(Text[I+Q], [#10,#13]) then
        begin
          Inc(I, Q);
          while I <= N do
          begin
            if Text[I] = '''' then
            begin
              Run := 0;
              while (I+Run <= N) and (Text[I+Run] = '''') do Inc(Run);
              Inc(I, Run);
              if Run >= Q then begin Closed := True; Break end;
            end else Inc(I);
          end;
        end
        else
        begin
          Inc(I);
          while I <= N do
            if Text[I] = '''' then
            begin
              Inc(I);
              if (I <= N) and (Text[I] = '''') then Inc(I)
              else begin Closed := True; Break end;
            end else Inc(I);
        end;
        if not Closed then begin L.Clear; Break end;
        T.Text := '#literal';
      end
      else if IsIdent(Text[I]) then
      begin
        Inc(I);
        while (I <= N) and IsIdent(Text[I]) do Inc(I);
        T.Text := LowerCase(Copy(Text, Start, I-Start));
      end
      else begin T.Text := Text[I]; Inc(I) end;
      T.Original := Copy(Text, Start, I-Start);
      T.StartPos := Start-1; T.EndPos := I-1;
      if ConditionalDepth = 0 then L.Add(T);
    end;
    if ConditionalDepth <> 0 then L.Clear;
    FTokens := L.ToArray;
    I := 0;
    while (I < Length(FTokens)) and IsAt(I, '#barrier') do Inc(I);
    FIsUnit := IsAt(I, 'unit');
  finally L.Free end;
end;

destructor TParser.Destroy;
begin
  FBlocks.Free;
  inherited;
end;

function TParser.IsAt(I: Integer; const S: string): Boolean;
begin
  Result := (I >= 0) and (I < Length(FTokens)) and (FTokens[I].Text = S);
end;

procedure TParser.AddBlock(StartIndex, EndIndex, Parent: Integer; const Kind, Name: string);
var B: TBlockInfo;
begin
  B.Block.StartOffset := FTokens[StartIndex].StartPos;
  B.Block.EndOffset := FTokens[EndIndex].EndPos;
  B.Block.Kind := Kind; B.Block.Name := Name; B.Parent := Parent;
  FBlocks.Add(B);
end;

function TParser.ParseRoutine(var I: Integer; Parent: Integer): Boolean;
var
  Start, J, Depth, HeaderDepth, ChildStart, BlockIndex, K, TypeDepth: Integer;
  Kind, Name: string;
  B: TBlockInfo;
begin
  Result := False; Start := I; J := I;
  if IsAt(J, 'class') then Inc(J);
  if not (IsAt(J, 'procedure') or IsAt(J, 'function') or IsAt(J, 'constructor') or
    IsAt(J, 'destructor') or IsAt(J, 'operator')) then Exit;
  Kind := FTokens[J].Text; Inc(J);
  if (J >= Length(FTokens)) or not IsIdent(FTokens[J].Text[1]) then Exit;
  Name := FTokens[J].Original; Inc(J);
  while IsAt(J, '.') and (J+1 < Length(FTokens)) and IsIdent(FTokens[J+1].Text[1]) do
  begin Name := Name + '.' + FTokens[J+1].Original; Inc(J, 2) end;
  HeaderDepth := 0;
  while J < Length(FTokens) do
  begin
    if IsAt(J, '#barrier') then Exit;
    if IsAt(J, '(') or IsAt(J, '[') then Inc(HeaderDepth)
    else if IsAt(J, ')') or IsAt(J, ']') then Dec(HeaderDepth)
    else if IsAt(J, ';') and (HeaderDepth = 0) then Break;
    if HeaderDepth < 0 then Exit;
    Inc(J);
  end;
  if J >= Length(FTokens) then Exit;
  Inc(J);
  // Reserve the parent slot; discard it and all children if the body is incomplete.
  BlockIndex := FBlocks.Count;
  B.Parent := Parent; FBlocks.Add(B);
  while J < Length(FTokens) do
  begin
    if IsAt(J, '#barrier') then Break;
    if IsAt(J, 'forward') or IsAt(J, 'external') then
    begin
      while (J < Length(FTokens)) and not IsAt(J, ';') and not IsAt(J, '#barrier') do Inc(J);
      if IsAt(J, ';') then
      begin
        for K := FBlocks.Count-1 downto BlockIndex do FBlocks.Delete(K);
        I := J+1; Exit(True);
      end;
      Break;
    end;
    if IsAt(J, 'abstract') or IsAt(J, 'implementation') or IsAt(J, 'initialization') or IsAt(J, 'finalization') or
      IsAt(J, 'end') then Break;
    if IsAt(J, 'begin') or IsAt(J, 'asm') then
    begin
      if IsAt(J, 'asm') then Break; // assembler syntax is not Pascal statement syntax
      Depth := 1; Inc(J);
      while (J < Length(FTokens)) and (Depth > 0) do
      begin
        if IsAt(J, 'begin') or IsAt(J, 'case') or IsAt(J, 'try') then Inc(Depth)
        else if IsAt(J, 'end') then Dec(Depth)
        else if IsAt(J, '#barrier') or IsAt(J, 'asm') or
          ((IsAt(J, 'procedure') or IsAt(J, 'function')) and
            not (IsAt(J+1, '(') or IsAt(J+1, ':') or IsAt(J+1, 'begin') or IsAt(J+1, 'var'))) then Break;
        Inc(J);
      end;
      if (Depth = 0) and IsAt(J, ';') then
      begin
        B.Block.StartOffset := FTokens[Start].StartPos;
        B.Block.EndOffset := FTokens[J].EndPos;
        B.Block.Kind := Kind; B.Block.Name := Name; B.Parent := Parent;
        FBlocks[BlockIndex] := B; I := J+1; Exit(True);
      end;
      Break;
    end;
    if IsAt(J, 'record') or ((IsAt(J, 'class') or IsAt(J, 'object') or
      IsAt(J, 'interface') or IsAt(J, 'dispinterface')) and IsAt(J-1, '=') and
      not IsAt(J+1, ';') and not IsAt(J+1, 'of')) then
    begin
      TypeDepth := 1; Inc(J);
      while (J < Length(FTokens)) and (TypeDepth > 0) do
      begin
        if IsAt(J, '#barrier') or IsAt(J, 'begin') then Break;
        if IsAt(J, 'record') or ((IsAt(J, 'class') or IsAt(J, 'object') or
          IsAt(J, 'interface') or IsAt(J, 'dispinterface')) and IsAt(J-1, '=') and
          not IsAt(J+1, ';') and not IsAt(J+1, 'of')) then Inc(TypeDepth)
        else if IsAt(J, 'end') then Dec(TypeDepth);
        Inc(J);
      end;
      if TypeDepth <> 0 then Break;
      Continue;
    end;
    if (IsAt(J, 'procedure') or IsAt(J, 'function') or IsAt(J, 'constructor') or
      IsAt(J, 'destructor')) and not (IsAt(J-1, '=') or IsAt(J-1, 'to') or
      IsAt(J-1, ':') or IsAt(J-1, '(') or IsAt(J-1, 'of')) then
    begin
      ChildStart := J;
      if not ParseRoutine(J, BlockIndex) then begin J := ChildStart; Break end;
      Continue;
    end;
    Inc(J);
  end;
  for K := FBlocks.Count-1 downto BlockIndex do FBlocks.Delete(K);
end;

procedure TParser.ParseType(var I: Integer; Parent: Integer);
var Start, J, Depth, GenericDepth: Integer; Kind, Name: string;
begin
  Start := I;
  J := I+1;
  if IsAt(J, '<') then
  begin
    GenericDepth := 1; Inc(J);
    while (J < Length(FTokens)) and (GenericDepth > 0) do
    begin
      if IsAt(J, '<') then Inc(GenericDepth)
      else if IsAt(J, '>') then Dec(GenericDepth)
      else if IsAt(J, '#barrier') or IsAt(J, ';') then Exit;
      Inc(J);
    end;
    if GenericDepth <> 0 then Exit;
  end;
  if not IsAt(J, '=') then Exit;
  Inc(J);
  if IsAt(J, 'packed') then Inc(J);
  if not (IsAt(J, 'class') or IsAt(J, 'record') or IsAt(J, 'object') or
    IsAt(J, 'interface') or IsAt(J, 'dispinterface')) then Exit;
  Kind := FTokens[J].Text; Name := FTokens[I].Original;
  if IsAt(J+1, ';') or IsAt(J+1, 'of') then Exit;
  Depth := 1; Inc(J);
  while J < Length(FTokens) do
  begin
    if IsAt(J, '#barrier') then Exit
    else if IsAt(J, 'record') or
      ((IsAt(J, 'class') or IsAt(J, 'object') or IsAt(J, 'interface') or IsAt(J, 'dispinterface')) and
       IsAt(J-1, '=') and not IsAt(J+1, ';') and not IsAt(J+1, 'of')) then Inc(Depth)
    else if IsAt(J, 'end') then
    begin
      Dec(Depth);
      if Depth = 0 then
      begin
        if IsAt(J+1, ';') then begin AddBlock(Start, J+1, Parent, Kind, Name); I := J+2 end;
        Exit;
      end;
    end
    else if IsAt(J, 'implementation') or IsAt(J, 'begin') or IsAt(J, 'asm') then Exit;
    Inc(J);
  end;
end;

procedure TParser.ParseSimpleType(var I: Integer; Parent: Integer);
var
  Start, J, ParenDepth, BracketDepth, GenericDepth: Integer;
  IsProcedural: Boolean;
begin
  Start := I;
  if (I >= Length(FTokens)) or (FTokens[I].Text = '') or
    not (CharInSet(FTokens[I].Text[1], ['a'..'z', '_', '&']) or
      (Ord(FTokens[I].Text[1]) > 127)) then Exit;
  J := I+1;
  if IsAt(J, '<') then
  begin
    GenericDepth := 1; Inc(J);
    while (J < Length(FTokens)) and (GenericDepth > 0) do
    begin
      if IsAt(J, '<') then Inc(GenericDepth)
      else if IsAt(J, '>') then Dec(GenericDepth)
      else if IsAt(J, '#barrier') or IsAt(J, ';') then Exit;
      Inc(J);
    end;
    if GenericDepth <> 0 then Exit;
  end;
  if not IsAt(J, '=') then Exit;
  Inc(J);
  if (J >= Length(FTokens)) or IsAt(J, ';') then Exit;
  ParenDepth := 0; BracketDepth := 0; GenericDepth := 0; IsProcedural := False;
  while J < Length(FTokens) do
  begin
    if IsAt(J, '#barrier') or IsAt(J, 'record') or IsAt(J, 'class') or
      (IsAt(J, 'object') and not IsAt(J-1, 'of')) or IsAt(J, 'interface') or
      IsAt(J, 'dispinterface') or IsAt(J, 'end') or IsAt(J, 'begin') or
      IsAt(J, 'implementation') or IsAt(J, 'const') or IsAt(J, 'var') or
      IsAt(J, 'threadvar') or IsAt(J, 'resourcestring') or
      (IsAt(J, '=') and (ParenDepth = 0) and (BracketDepth = 0)) then Exit;
    if IsAt(J, 'procedure') or IsAt(J, 'function') then IsProcedural := True;
    if IsAt(J, '(') then Inc(ParenDepth)
    else if IsAt(J, ')') then Dec(ParenDepth)
    else if IsAt(J, '[') then Inc(BracketDepth)
    else if IsAt(J, ']') then Dec(BracketDepth)
    else if IsAt(J, '<') then Inc(GenericDepth)
    else if IsAt(J, '>') then Dec(GenericDepth)
    else if IsAt(J, ';') and (ParenDepth = 0) and (BracketDepth = 0) and
      (GenericDepth = 0) then Break;
    if (ParenDepth < 0) or (BracketDepth < 0) or (GenericDepth < 0) then Exit;
    Inc(J);
  end;
  if J >= Length(FTokens) then Exit;
  // Calling conventions and similar procedural-type directives belong to the type.
  if IsProcedural then
    while IsAt(J+1, 'cdecl') or IsAt(J+1, 'stdcall') or IsAt(J+1, 'safecall') or
      IsAt(J+1, 'register') or IsAt(J+1, 'pascal') or IsAt(J+1, 'winapi') do
    begin
      if not IsAt(J+2, ';') then Exit;
      Inc(J, 2);
    end;
  AddBlock(Start, J, Parent, 'type', FTokens[Start].Original);
  I := J+1;
end;

procedure TParser.Parse;
var
  I, J, ImplementationIndex, TypeParent: Integer;
  InTypeSection: Boolean;
begin
  InTypeSection := False;
  ImplementationIndex := -1;
  if FIsUnit then
    for J := 0 to High(FTokens) do if IsAt(J, 'implementation') then begin ImplementationIndex := J; Break end;
  I := 0;
  while I < Length(FTokens) do
  begin
    J := I;
    if IsAt(I, 'type') then
    begin
      InTypeSection := True;
      Inc(I);
      Continue;
    end;
    if IsAt(I, 'const') or IsAt(I, 'var') or IsAt(I, 'threadvar') or
      IsAt(I, 'resourcestring') or IsAt(I, 'implementation') or IsAt(I, 'interface') or
      IsAt(I, 'initialization') or IsAt(I, 'finalization') or IsAt(I, 'begin') then
      InTypeSection := False;
    if (I+1 < Length(FTokens)) and (IsAt(I+1, '=') or IsAt(I+1, '<')) then
      if (ImplementationIndex >= 0) and (I < ImplementationIndex) then ParseType(I, -2)
      else ParseType(I, -1);
    if I <> J then Continue;
    if InTypeSection then
    begin
      if (ImplementationIndex >= 0) and (I < ImplementationIndex) then TypeParent := -2
      else TypeParent := -1;
      ParseSimpleType(I, TypeParent);
      if I <> J then Continue;
    end;
    if ((ImplementationIndex >= 0) and (I > ImplementationIndex)) or not FIsUnit then
      if (IsAt(I-1, ';') or IsAt(I-1, 'implementation') or IsAt(I-1, '#barrier') or (I = 0)) and
        (IsAt(I, 'procedure') or IsAt(I, 'function') or IsAt(I, 'constructor') or
        IsAt(I, 'destructor') or (IsAt(I, 'class') and
          (IsAt(I+1, 'procedure') or IsAt(I+1, 'function') or IsAt(I+1, 'operator')))) then
      begin
        InTypeSection := False;
        if ParseRoutine(I, -1) then Continue;
        // A failed routine can contain otherwise complete nested declarations.
        // Their scope is unknown, so do not promote them to top-level siblings.
        Break;
      end;
    Inc(I);
  end;
end;

function FindEnclosingEditorBlock(const AText: string; AOffset: Integer; out ABlock: TDAIEditorBlock): Boolean;
var P: TParser; B: TBlockInfo; Size: Integer;
begin
  ABlock := Default(TDAIEditorBlock); Result := False; Size := MaxInt;
  if (AOffset < 0) or (AOffset > Length(AText)) then Exit;
  P := TParser.Create(AText);
  try
    P.Parse;
    for B in P.FBlocks do
      if (AOffset >= B.Block.StartOffset) and (AOffset < B.Block.EndOffset) and
        (B.Block.EndOffset-B.Block.StartOffset < Size) then
      begin ABlock := B.Block; Size := B.Block.EndOffset-B.Block.StartOffset; Result := True end;
  finally P.Free end;
end;

procedure FindAdjacentEditorBlocks(const AText: string; AStartOffset, AEndOffset, ABefore, AAfter: Integer; out APrevious, ANext: TArray<TDAIEditorBlock>);
var P: TParser; Prev, Next: TList<TDAIEditorBlock>; B: TBlockInfo; Parent, I, Size: Integer;
begin
  APrevious := nil; ANext := nil;
  if (AStartOffset < 0) or (AEndOffset < AStartOffset) or (AEndOffset > Length(AText)) then Exit;
  P := TParser.Create(AText); Prev := TList<TDAIEditorBlock>.Create; Next := TList<TDAIEditorBlock>.Create;
  try
    P.Parse; Parent := -1; Size := MaxInt;
    if P.FIsUnit then
      for I := 0 to High(P.FTokens) do
        if P.IsAt(I, 'implementation') then
        begin
          if AStartOffset < P.FTokens[I].StartPos then Parent := -2;
          Break;
        end;
    for I := 0 to P.FBlocks.Count-1 do
    begin
      B := P.FBlocks[I];
      if (B.Block.StartOffset <= AStartOffset) and (B.Block.EndOffset >= AEndOffset) and
        (B.Block.EndOffset-B.Block.StartOffset < Size) then
      begin Parent := B.Parent; Size := B.Block.EndOffset-B.Block.StartOffset end;
    end;
    for B in P.FBlocks do
      if B.Parent = Parent then
      begin
        if B.Block.EndOffset <= AStartOffset then Prev.Add(B.Block)
        else if B.Block.StartOffset >= AEndOffset then Next.Add(B.Block);
      end;
    while Prev.Count > Max(0, ABefore) do Prev.Delete(0);
    while Next.Count > Max(0, AAfter) do Next.Delete(Next.Count-1);
    APrevious := Prev.ToArray; ANext := Next.ToArray;
  finally Next.Free; Prev.Free; P.Free end;
end;

end.
