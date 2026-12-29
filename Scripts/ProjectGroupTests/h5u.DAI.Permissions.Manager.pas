unit h5u.DAI.Permissions.Manager;

interface

uses h5u.DAI.Types;

type
  TDAIPermissionManager = class
  private
    class var FInstance: TDAIPermissionManager;
  public
    class function Instance: TDAIPermissionManager; static;
    class destructor Finalize;
    function Authorize(const ACategory: TDAIPermissionCategory; const AOperation, AResource: string; const AContext: TDAIRequestContext): Boolean;
    procedure ClearProjectSession(const AProject: string);
  end;

implementation

class destructor TDAIPermissionManager.Finalize;
begin
  FInstance.Free;
end;

class function TDAIPermissionManager.Instance: TDAIPermissionManager;
begin
  if FInstance = nil then
    FInstance := TDAIPermissionManager.Create;
  Result := FInstance;
end;

function TDAIPermissionManager.Authorize(const ACategory: TDAIPermissionCategory; const AOperation, AResource: string; const AContext: TDAIRequestContext): Boolean;
begin
  Result := False;
end;

procedure TDAIPermissionManager.ClearProjectSession(const AProject: string);
begin
end;

end.
