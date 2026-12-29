unit h5u.DAI.OTA.ProjectSummary;

interface

type
  TDAISavedGroupMembership = (sgmUnsaved, sgmMember, sgmAbsent, sgmUnknown);

function SavedProjectGroupMembership(const AGroupFileName, AProjectFileName: string): TDAISavedGroupMembership;

function SavedGroupProjects(const AGroupFileName: string; out AFiles: TArray<string>): Boolean;

implementation

uses System.IOUtils, System.SysUtils;

// The real .groupproj XML reader is exercised in Test.ProjectSummary.
// This fixture uses one member per line, so the OTA simulation needs no MSXML.
function SavedGroupProjects(const AGroupFileName: string; out AFiles: TArray<string>): Boolean;
var
  LLine: string;
begin
  AFiles := [];
  Result := TFile.Exists(AGroupFileName);
  if not Result then
    Exit;
  for LLine in TFile.ReadAllLines(AGroupFileName) do
    if LLine = 'unknown' then
      Result := False
    else if LLine.EndsWith('.dproj', True) then
      AFiles := AFiles + [LLine];
end;

function SavedProjectGroupMembership(const AGroupFileName, AProjectFileName: string): TDAISavedGroupMembership;
var
  LFiles: TArray<string>;
  LMember: string;
begin
  if not TFile.Exists(AGroupFileName) then
    Exit(sgmUnsaved);
  if not SavedGroupProjects(AGroupFileName, LFiles) then
    Exit(sgmUnknown);
  for LMember in LFiles do
    if SameText(LMember, AProjectFileName) then
      Exit(sgmMember);
  Result := sgmAbsent;
end;

end.
