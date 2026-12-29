unit h5u.DAI.Settings;

interface

type
  TDAISettings = class
  private
    class var FInstance: TDAISettings;
  public
    RegistryRoot: string;
    LocalizedProjectsDirectoryHint: string;
    class function Instance: TDAISettings; static;
    class destructor Finalize;
    function ExpandPath(const APath: string): string;
  end;

implementation

uses System.IOUtils, System.SysUtils, System.Win.Registry, Winapi.Windows;

const
  CTestKey = 'Software\DAI\ProjectGroupTests\';

class destructor TDAISettings.Finalize;
var
  LRegistry: TRegistry;
begin
  if Assigned(FInstance) then
    if FInstance.RegistryRoot.StartsWith(CTestKey + '{') then
    begin
      LRegistry := TRegistry.Create(KEY_READ or KEY_WRITE);
      try
        LRegistry.RootKey := HKEY_CURRENT_USER;
        LRegistry.DeleteKey(FInstance.RegistryRoot);
      finally
        LRegistry.Free;
      end;
    end;
  FInstance.Free;
end;

class function TDAISettings.Instance: TDAISettings;
var
  LGuid: TGUID;
begin
  if FInstance = nil then
  begin
    CreateGUID(LGuid);
    FInstance := TDAISettings.Create;
    FInstance.RegistryRoot := CTestKey + GUIDToString(LGuid);
  end;
  Result := FInstance;
end;

function TDAISettings.ExpandPath(const APath: string): string;
begin
  if Trim(APath) = '' then
    Exit('');
  Result := TPath.GetFullPath(APath);
end;

end.
