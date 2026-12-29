unit h5u.DAI.OTA.Helpers;
interface
uses System.Classes, ToolsAPI;
type
  TDAIOTA = class sealed
  public
    class function FindModuleByFileName(const AFileName: string): IOTAModule; static;
    class function FindSourceEditor(const AFileName: string): IOTASourceEditor; static;
    class procedure RequireNoReparseWritePath(const AFileName: string); static;
    class function LoadedFileNames: TArray<string>; static;
    class procedure RunOnMainThread(const AAction: TThreadProcedure); static;
    class function SameFile(const ALeft, ARight: string): Boolean; static;
    class function IsWorkspaceFile(const AFileName: string): Boolean; static;
    class function IsReadOnlyReferenceFile(const AFileName: string): Boolean; static;
  end;
var
  WorkspaceAllowed: Boolean = True;
  ReferenceAllowed: Boolean = False;
  FixtureLoadedFileNames: TArray<string>;
implementation
uses System.SysUtils, h5u.DAI.Permissions.FileGuard;
class function TDAIOTA.FindModuleByFileName(const AFileName: string): IOTAModule;
begin
  raise EInvalidOperation.Create('Unexpected module lookup');
end;
class function TDAIOTA.FindSourceEditor(const AFileName: string): IOTASourceEditor;
begin
  raise EInvalidOperation.Create('Unexpected editor lookup');
end;
class procedure TDAIOTA.RequireNoReparseWritePath(const AFileName: string);
begin
  DAIRequireToolFile(AFileName);
end;
class function TDAIOTA.LoadedFileNames: TArray<string>; begin Result := FixtureLoadedFileNames; end;
class procedure TDAIOTA.RunOnMainThread(const AAction: TThreadProcedure);
begin
  AAction();
end;
class function TDAIOTA.SameFile(const ALeft, ARight: string): Boolean;
begin
  Result := SameText(ALeft, ARight) and (ALeft <> '');
end;
class function TDAIOTA.IsWorkspaceFile(const AFileName: string): Boolean;
begin
  Result := WorkspaceAllowed;
end;
class function TDAIOTA.IsReadOnlyReferenceFile(const AFileName: string): Boolean;
begin
  Result := ReferenceAllowed;
end;
end.
