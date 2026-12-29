const
  CProtectUIForbidden = $00000001;
  // Bound untrusted registry data before decoding it. The plaintext is always a SHA-256 digest.
  CMaximumProofChars = 8192;

function CryptProtectData(AInput: PDATA_BLOB; ADescription: PWideChar; AEntropy: PDATA_BLOB; AReserved, APrompt: Pointer; AFlags: DWORD; AOutput: PDATA_BLOB): BOOL; stdcall;
  external 'crypt32.dll';
function CryptUnprotectData(AInput: PDATA_BLOB; ADescription: PPWideChar; AEntropy: PDATA_BLOB; AReserved, APrompt: Pointer; AFlags: DWORD; AOutput: PDATA_BLOB): BOOL; stdcall;
  external 'crypt32.dll';

function PolicyDigest(const AScope, AContent: string): TBytes;
var
  LHash: THashSHA2;

  procedure AddField(const AValue: string);
  var
    LSize: Cardinal;
  begin
    // Length-prefixed UTF-16LE preserves embedded NULs and exact code units on Win32 and Win64.
    LSize := Length(AValue) * SizeOf(Char);
    LHash.Update(LSize, SizeOf(LSize));
    if LSize <> 0 then
      LHash.Update(AValue[1], LSize);
  end;

begin
  LHash := THashSHA2.Create;
  AddField('DAI/Permissions/DPAPI/v1');
  AddField(AScope);
  AddField(AContent);
  Result := LHash.HashAsBytes;
end;

function DAICreatePolicyProof(const AScope, AContent: string): string;
var
  LDigest: TBytes;
  LInput, LOutput: DATA_BLOB;
begin
  LDigest := PolicyDigest(AScope, AContent);
  LInput.cbData := Length(LDigest);
  LInput.pbData := @LDigest[0];
  LOutput := Default(DATA_BLOB);
  // DPAPI uses the current user's profile. Never use CRYPTPROTECT_LOCAL_MACHINE.
  if not CryptProtectData(@LInput, nil, nil, nil, nil, CProtectUIForbidden, @LOutput) then
    RaiseLastOSError;
  try
    if (LOutput.cbData = 0) or (LOutput.cbData > CMaximumProofChars div 2) then
      raise EInvalidOperation.Create('Ungültige Länge der Windows-Berechtigungsbestätigung.');
    SetLength(Result, LOutput.cbData * 2);
    BinToHex(Pointer(LOutput.pbData), PWideChar(Result), LOutput.cbData);
  finally
    LocalFree(HLOCAL(LOutput.pbData));
  end;
end;

function DAIVerifyPolicyProof(const AScope, AContent, AProof: string): Boolean;
var
  LProtected, LDigest: TBytes;
  LInput, LOutput: DATA_BLOB;
begin
  Result := False;
  if (AProof = '') or Odd(Length(AProof)) or (Length(AProof) > CMaximumProofChars) then
    Exit;
  SetLength(LProtected, Length(AProof) div 2);
  if HexToBin(PWideChar(AProof), Pointer(LProtected), Length(LProtected)) <> Length(LProtected) then
    Exit;
  LInput.cbData := Length(LProtected);
  LInput.pbData := @LProtected[0];
  LOutput := Default(DATA_BLOB);
  if not CryptUnprotectData(@LInput, nil, nil, nil, nil, CProtectUIForbidden, @LOutput) then
    Exit;
  try
    LDigest := PolicyDigest(AScope, AContent);
    if LOutput.cbData = DWORD(Length(LDigest)) then
      Result := CompareMem(LOutput.pbData, @LDigest[0], Length(LDigest));
  finally
    LocalFree(HLOCAL(LOutput.pbData));
  end;
end;

var
  GDeclined: TDictionary<string, string>;
  GReviewing: Boolean;

// Usage dates are advisory. A missing, malformed or read-only value must
// never grant access or invalidate an otherwise verified proof.
procedure RecordPolicyUse(const AKey: HKEY; const AId: string);
var
  LName, LToday: string;
  LStored: array[0..10] of Char;
  LSize, LType: DWORD;
  LWriter: HKEY;
begin
  LName := 'PolicyLastUsed_' + AId;
  LToday := FormatDateTime('yyyy-mm-dd', Date);
  LSize := SizeOf(LStored);
  if RegQueryValueEx(AKey, PChar(LName), nil, @LType, @LStored[0], @LSize) = ERROR_SUCCESS then
    if (LType = REG_SZ) and (LSize = SizeOf(LStored)) then
      if CompareMem(@LStored[0], PChar(LToday), SizeOf(LStored)) then
        Exit;

  // Request write access only when a date is missing or out of date.
  if RegOpenKeyEx(AKey, nil, 0, KEY_SET_VALUE, LWriter) <> ERROR_SUCCESS then
    Exit;
  try
    RegSetValueEx(LWriter, PChar(LName), 0, REG_SZ, PByte(PChar(LToday)),
      (Length(LToday) + 1) * SizeOf(Char));
  finally
    RegCloseKey(LWriter);
  end;
end;

function BoundScope(const AProfile, AScope: string): string;
begin
  Result := 'DAI/1/' + IntToStr(Length(AProfile)) + '/' + AProfile + '/' + AScope;
end;

procedure DAISealPolicy(const AProfile, AScope, AContent: string);
var
  LRegistry: TRegistry;
  LId, LProof: string;
begin
  LId := THashSHA2.GetHashString(AScope);
  LProof := DAICreatePolicyProof(BoundScope(AProfile, AScope), AContent);
  LRegistry := TRegistry.Create(KEY_READ or KEY_WRITE);
  try
    LRegistry.RootKey := HKEY_CURRENT_USER;
    if not LRegistry.OpenKey(AProfile, True) then
      RaiseLastOSError;
    LRegistry.WriteString('PolicyProof_' + LId, LProof);
    RecordPolicyUse(LRegistry.CurrentKey, LId);
  finally
    LRegistry.Free;
  end;
end;

function DAIPolicyTrusted(const AProfile, AScope, AContent, ADetails: string; const ACanAsk: Boolean): Boolean;
var
  LRegistry: TRegistry;
  LId, LName, LProof, LDeclined: string;
begin
  Result := False;
  if (AContent = '') or (Trim(AScope) = '') or (Trim(ADetails) = '') then
    Exit;
  LId := THashSHA2.GetHashString(AScope);
  LName := 'PolicyProof_' + LId;
  LRegistry := TRegistry.Create(KEY_READ);
  try
    LRegistry.RootKey := HKEY_CURRENT_USER;
    if LRegistry.OpenKeyReadOnly(AProfile) and LRegistry.ValueExists(LName) and
      (LRegistry.GetDataType(LName) = rdString) and (LRegistry.GetDataSize(LName) <= 16386) then
    begin
      LProof := LRegistry.ReadString(LName);
      if DAIVerifyPolicyProof(BoundScope(AProfile, AScope), AContent, LProof) then begin
        RecordPolicyUse(LRegistry.CurrentKey, LId);
        Exit(True);
      end;
    end;
  finally
    LRegistry.Free;
  end;

  // Never wait on the UI while a worker holds a permissions or settings lock.
  if not ACanAsk or (GetCurrentThreadID <> MainThreadID) or not Assigned(DAIConfirmPolicy) or GReviewing or
    (Length(AScope) + Length(ADetails) > 6000) then
    Exit;
  if GDeclined.TryGetValue(LName, LDeclined) and (LDeclined = AContent) then
    Exit;
  GReviewing := True;
  try
    // Bind approval to the same immutable snapshot used for the decision.
    // A replacement on disk will require a new confirmation on its next read.
    if not DAIConfirmPolicy(AScope, ADetails) then
    begin
      GDeclined.AddOrSetValue(LName, AContent);
      Exit;
    end;
    DAISealPolicy(AProfile, AScope, AContent);
    GDeclined.Remove(LName);
    Result := True;
  finally
    GReviewing := False;
  end;
end;

procedure DAIRetryPolicyReview;
begin
  if GetCurrentThreadID = MainThreadID then
    GDeclined.Clear;
end;

