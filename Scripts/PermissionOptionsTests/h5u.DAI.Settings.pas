unit h5u.DAI.Settings;

interface

const
  CDAIPolicyTestPrefix = 'Software\DelphiAI\DAI-PermissionOptionsTests-';

type
  TDAISettings = class sealed
  private
    class var FInstance: TDAISettings;
  public
    RegistryRoot: string;
    IsolatedHive: Boolean;
    LocalizedProjectsDirectoryHint: string;
    class constructor Initialize;
    class destructor Finalize;
    class function Instance: TDAISettings; static;
  end;

implementation

uses
  System.Classes,
  System.SysUtils;

class constructor TDAISettings.Initialize;
var
  LGuid: TGUID;
begin
  FInstance := TDAISettings.Create;
  CreateGUID(LGuid);
  FInstance.RegistryRoot := CDAIPolicyTestPrefix + GUIDToString(LGuid);
end;

class destructor TDAISettings.Finalize;
begin
  FInstance.Free;
end;

class function TDAISettings.Instance: TDAISettings;
begin
  if not FInstance.IsolatedHive and not FInstance.RegistryRoot.StartsWith(CDAIPolicyTestPrefix + '{') then
    raise EInvalidOperation.Create('The isolated permission test registry root has not been initialized.');
  Result := FInstance;
end;

end.
