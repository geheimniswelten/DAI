unit h5u.DAI.OTA.Permissions;

interface

type
  TDAIOTAPermissions = class sealed
    class var TestOwner: string;
    class var Reviews: Integer;
    class function OpenGroup: string; static;
    class function Owner(const AProject: string): string; static;
    class function CurrentOwner: string; static;
    class procedure ReviewChanges(const AOwner: string); static;
    class procedure ObserveGroup; static;
  end;

implementation

uses h5u.DAI.OTA.Helpers, h5u.DAI.Types;

class function TDAIOTAPermissions.OpenGroup: string;
begin
  Result := TestOwner;
end;

class function TDAIOTAPermissions.Owner(const AProject: string): string;
begin
  Result := AProject;
  if TestOwner <> '' then
    Result := TestOwner;
end;

class function TDAIOTAPermissions.CurrentOwner: string;
begin
  Result := Owner(TDAIOTA.ActiveProjectFileName);
end;

class procedure TDAIOTAPermissions.ReviewChanges(const AOwner: string);
begin
  if DAIIsGroupFile(AOwner) then
    Inc(Reviews);
end;

class procedure TDAIOTAPermissions.ObserveGroup;
begin
end;

end.
