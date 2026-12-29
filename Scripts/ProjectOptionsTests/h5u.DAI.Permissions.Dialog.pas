unit h5u.DAI.Permissions.Dialog;

interface

uses
  System.SysUtils;

type
  TDAIPermissionDialog = class sealed
    class var Allow: Boolean;
    class var Calls: Integer;
    class var Details: string;
    class var DuringPrompt: TProc;
    class function ConfirmBuild(const ATitle, ADetails: string): Boolean; static;
    class procedure Reset; static;
  end;

implementation

class function TDAIPermissionDialog.ConfirmBuild(const ATitle, ADetails: string): Boolean;
begin
  Inc(Calls);
  Details := ADetails;
  if Assigned(DuringPrompt) then
    DuringPrompt();
  Result := Allow;
end;

class procedure TDAIPermissionDialog.Reset;
begin
  Calls := 0;
  Details := '';
  Allow := False;
  DuringPrompt := nil;
end;

end.
