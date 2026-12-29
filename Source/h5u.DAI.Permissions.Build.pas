unit h5u.DAI.Permissions.Build;

interface

uses
  System.SysUtils,
  ToolsAPI;

type
  // Local to a single tool call. Never persist an approval in project or session settings.
  TDAIBuildApproval = record
  private
    FApproved: TArray<string>;
  public
    procedure CheckProject(const AProject: IOTAProject; const AConfig: IOTABuildConfiguration; const ACanAsk: Boolean);
    class procedure CheckOption(const AProject: IOTAProject; const AConfig: IOTABuildConfiguration; const AName, AValue, AMode: string; const ARemove: Boolean); static;
    class function CheckCompiler(const AExecutable, ADirectory: string; const AArguments: TArray<string>): string; static;
  end;

implementation

uses
  System.IOUtils,
  h5u.DAI.Localization,
  h5u.DAI.OTA.Helpers,
  h5u.DAI.Permissions.Dialog,
  h5u.DAI.Types;

const
  CReviewOptions: array[0..6] of string = (
    'DCC_AdditionalSwitches', 'BCC_AdditionalOptions', 'ILINK_AdditionalOptions', 'TASM_AdditionalSwitches',
    'PreBuildEvent', 'PreLinkEvent', 'PostBuildEvent');
  CMaximumReviewLength = 12000;

function DisplayValue(const AValue: string): string;
var
  LChar: Char;
  LText: TStringBuilder;
begin
  // Preserve argument boundaries and make line breaks and bidi controls visible.
  if Length(AValue) > CMaximumReviewLength then
    raise EDAIAccessDenied.Create('Die Build-Parameter sind für eine vollständige Bestätigung zu lang.');
  LText := TStringBuilder.Create;
  try
    LText.Append('"');
    for LChar in AValue do
      case Ord(LChar) of
        0: raise EArgumentException.Create('NUL ist in Build-Parametern nicht erlaubt.');
        1..31, 127..159, $061C, $200B..$200F, $2028..$202E, $2066..$2069, $FEFF:
          LText.Append('\u' + IntToHex(Ord(LChar), 4));
        34, 92: LText.Append('\').Append(LChar);
      else
        LText.Append(LChar);
      end;
    Result := LText.Append('"').ToString;
  finally
    LText.Free;
  end;
end;

function AllowlistedSwitches(const AValue: string): Boolean;
var
  LSwitch: string;
begin
  // Only short, self-contained flags. Paths, response files, macros, quotes
  // and switches with operands always need a human decision.
  for LSwitch in AValue.Split([' ', #9], TStringSplitOptions.ExcludeEmpty) do
    if (LSwitch <> '-B') and (LSwitch <> '-Q') and (LSwitch <> '-H+') and (LSwitch <> '-H-') and
      (LSwitch <> '-W+') and (LSwitch <> '-W-') then
      Exit(False);
  Result := True;
end;

procedure RequireOnce(const ATitle, ADetails: string);
begin
  if Length(ADetails) > CMaximumReviewLength then
    raise EDAIAccessDenied.Create('Die Build-Parameter sind für eine vollständige Bestätigung zu lang.');
  if not TDAIPermissionDialog.ConfirmBuild(ATitle, ADetails) then
    raise EDAIAccessDenied.Create(DAIText('Build-Freigabe abgelehnt.', 'Build approval denied.',
      'Autorisation de compilation refusée.', 'ビルドの承認が拒否されました。'));
end;

function DescribeBuild(const AProject: IOTAProject; const AConfig: IOTABuildConfiguration): string;
var
  LName, LValue, LDetails: string;
begin
  LDetails := '';
  for LName in CReviewOptions do
  begin
    // Include inherited and merged values, even if they originate outside DAI.
    LValue := AConfig.GetValue(LName, True);
    if (LValue = '') or (SameText(LName, 'DCC_AdditionalSwitches') and AllowlistedSwitches(LValue)) then
      Continue;
    LDetails := LDetails + sLineBreak + LName + ' = ' + DisplayValue(LValue);
  end;
  if LDetails = '' then
    Exit('');
  Result := DisplayValue(AProject.FileName) + sLineBreak + DisplayValue(AProject.CurrentConfiguration) + ' / ' +
    DisplayValue(AConfig.Platform) + ' [' + DisplayValue(AConfig.Key) + ']' + LDetails;
end;

procedure TDAIBuildApproval.CheckProject(const AProject: IOTAProject; const AConfig: IOTABuildConfiguration; const ACanAsk: Boolean);
var
  LDetails, LPrevious: string;
begin
  LDetails := DescribeBuild(AProject, AConfig);
  if LDetails = '' then
    Exit;
  for LPrevious in FApproved do
    if LPrevious = LDetails then
      Exit;
  if not ACanAsk then
    raise EDAIAccessDenied.Create('Die Build-Optionen haben sich nach der Prüfung geändert. Bitte den Auftrag erneut starten.');
  RequireOnce(DAIText('Build mit zusätzlichen Parametern oder Ereignissen erlauben?', 'Allow build with additional arguments or events?',
    'Autoriser la compilation avec des paramètres ou événements supplémentaires ?', '追加パラメーターまたはイベントを使ったビルドを許可しますか？'), LDetails);
  FApproved := FApproved + [LDetails];
end;

class procedure TDAIBuildApproval.CheckOption(const AProject: IOTAProject; const AConfig: IOTABuildConfiguration; const AName, AValue, AMode: string; const ARemove: Boolean);
var
  LName, LDetails, LTitle, LPrevious, LInherited: string;
begin
  for LName in CReviewOptions do
    if SameText(LName, AName) then
    begin
      LPrevious := AConfig.GetValue(AName, True);
      LDetails := DisplayValue(AProject.FileName) + sLineBreak + DisplayValue(AConfig.Name) + ' / ' + DisplayValue(AConfig.Platform) +
        ' [' + DisplayValue(AConfig.Key) + ']' + sLineBreak + LName + ' = ' + DisplayValue(LPrevious);
      LInherited := AConfig.InheritedValue(AName);
      if ARemove then
      begin
        LDetails := LDetails + sLineBreak + '→ ' + DisplayValue(LInherited);
        LTitle := DAIText('Build-Option entfernen und Vererbung aktivieren?', 'Remove build option and restore inheritance?',
          'Supprimer cette option et rétablir l’héritage ?', 'ビルドオプションを削除して継承に戻しますか？');
      end
      else
      begin
        LTitle := DAIText('Build-Option ändern?', 'Change build option?', 'Modifier l’option de compilation ?', 'ビルドオプションを変更しますか？');
        LDetails := LDetails + sLineBreak + '→ ' + DisplayValue(AValue) + ' (' + AMode + ')';
      end;
      RequireOnce(LTitle, LDetails);
      if (AConfig.GetValue(AName, True) <> LPrevious) or (AConfig.InheritedValue(AName) <> LInherited) then
        raise EDAIAccessDenied.Create('Die Build-Option hat sich während der Freigabe geändert.');
      Exit;
    end;
end;

class function TDAIBuildApproval.CheckCompiler(const AExecutable, ADirectory: string; const AArguments: TArray<string>): string;
var
  LDetails, LArgument: string;
  LIndex: Integer;
begin
  if Trim(ADirectory) = '' then
    Result := TPath.GetDirectoryName(AExecutable)
  else
    Result := TPath.GetFullPath(ADirectory);
  LDetails := 'EXE = ' + DisplayValue(AExecutable) + sLineBreak + 'CWD = ' + DisplayValue(Result);
  for LIndex := 0 to High(AArguments) do
  begin
    LArgument := AArguments[LIndex];
    LDetails := LDetails + sLineBreak + 'argv[' + IntToStr(LIndex + 1) + '] = ' + DisplayValue(LArgument);
    if Length(LDetails) > CMaximumReviewLength then
      raise EDAIAccessDenied.Create('Die Compilerargumente sind für eine vollständige Bestätigung zu lang.');
  end;
  TDAIOTA.RunOnMainThread(
    procedure
    begin
      RequireOnce(DAIText('Compiler direkt starten?', 'Run compiler directly?', 'Lancer le compilateur directement ?', 'コンパイラを直接起動しますか？'), LDetails);
    end);
end;

end.
