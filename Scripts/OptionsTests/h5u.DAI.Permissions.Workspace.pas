unit h5u.DAI.Permissions.Workspace;

interface

type
  TDAIWorkspaceRule = record
    ParentLevels: Integer;
    Directories: string;
    IncludeDefault: Boolean;
    function BaseDirectory(const AOwner: string): string;
  end;

  // No registry access in the VCL tests.
  TDAIWorkspace = class sealed
    class var Global, Scoped: TDAIWorkspaceRule;
    class var SaveCount: Integer;
    class var LastOwner: string;
    class function Load(const AOwner: string): TDAIWorkspaceRule; static;
    class procedure Validate(const AOwner: string; const ARule: TDAIWorkspaceRule; const AFollowLinks: Boolean); static;
    class procedure Save(const AOwner: string; const ARule: TDAIWorkspaceRule); static;
  end;

implementation

uses System.IOUtils, System.SysUtils, h5u.DAI.Settings;

function TDAIWorkspaceRule.BaseDirectory(const AOwner: string): string;
var
  I: Integer;
begin
  if AOwner = '' then
  begin
    if IncludeDefault then
      Exit(TDAISettings.Instance.LocalizedProjectsDirectoryHint);
    Exit('');
  end;
  Result := TPath.GetDirectoryName(AOwner);
  for I := 1 to ParentLevels do
    Result := TPath.GetDirectoryName(Result);
end;

class function TDAIWorkspace.Load(const AOwner: string): TDAIWorkspaceRule;
begin
  if AOwner = '' then
    Exit(Global);
  Result := Scoped;
end;

class procedure TDAIWorkspace.Validate(const AOwner: string; const ARule: TDAIWorkspaceRule; const AFollowLinks: Boolean);
begin
  if (AOwner = '') and ARule.Directories.StartsWith('..') then
    raise EArgumentException.Create('A global root must be absolute.');
end;

class procedure TDAIWorkspace.Save(const AOwner: string; const ARule: TDAIWorkspaceRule);
begin
  Validate(AOwner, ARule, TDAISettings.Instance.FollowDirectoryLinks);
  Inc(SaveCount);
  LastOwner := AOwner;
  if AOwner = '' then
    Global := ARule
  else
    Scoped := ARule;
end;

initialization
  TDAIWorkspace.Global.IncludeDefault := True;
end.
