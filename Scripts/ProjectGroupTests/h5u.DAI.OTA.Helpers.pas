unit h5u.DAI.OTA.Helpers;

interface

uses System.Classes, ToolsAPI;

type
  TDAIOTA = class sealed
  public
    class var TestGroup: IOTAProjectGroup;
    class var TestActiveProject: IOTAProject;
    class var TestProjects: TArray<IOTAProject>;
    class var TestModules: TArray<IOTAModule>;
    class var TestReadOnlyFile: string;
    class var DispatchDepth: Integer;
    class procedure RunOnMainThread(const AAction: TThreadProcedure); static;
    class function MainProjectGroup: IOTAProjectGroup; static;
    class function ActiveProject: IOTAProject; static;
    class function ActiveProjectFileName: string; static;
    class function IsFileLoadedInIDE(const AName: string): Boolean; static;
    class function NormalizeFileName(const AName: string): string; static;
    class function Projects: TArray<IOTAProject>; static;
    class function ProjectByNameOrPath(const AName: string): IOTAProject; static;
    class function ProjectFileName(const AProject: IOTAProject): string; static;
    class function FindModuleByFileName(const AFileName: string): IOTAModule; static;
    class function FindSourceEditor(const AFileName: string): IOTASourceEditor; static;
    class function SameFile(const ALeft, ARight: string): Boolean; static;
    class function IsPathWithin(const AFileName, ARoot: string): Boolean; static;
    class function IsFileOpenInEditor(const AFileName: string): Boolean; static;
    class function IsFormLoadedForFile(const AFileName: string): Boolean; static;
    class function IsWorkspaceFile(const AFileName: string): Boolean; static;
    class function IsReadOnlyReferenceFile(const AFileName: string): Boolean; static;
    class procedure RequireNoReparseWritePath(const AFileName: string); static;
    class function ProjectContainsFile(const AProject: IOTAProject; const AFileName: string): Boolean; static;
    class function FormFileName(const AFileName: string): string; static;
    class function EnsureFormTextEditor(const AFileName: string): IOTASourceEditor; static;
  end;

implementation

uses System.IOUtils, System.SysUtils;

class procedure TDAIOTA.RunOnMainThread(const AAction: TThreadProcedure);
begin
  Inc(DispatchDepth);
  try
    AAction();
  finally
    Dec(DispatchDepth);
  end;
end;

class function TDAIOTA.MainProjectGroup: IOTAProjectGroup;
begin Result := TestGroup; end;
class function TDAIOTA.ActiveProjectFileName: string;
begin Result := ProjectFileName(TestActiveProject); end;
class function TDAIOTA.IsFileLoadedInIDE(const AName: string): Boolean;
begin Result := Assigned(FindModuleByFileName(AName)); end;
class function TDAIOTA.NormalizeFileName(const AName: string): string;
begin Result := TPath.GetFullPath(AName); end;
class function TDAIOTA.ActiveProject: IOTAProject;
begin Result := TestActiveProject; end;
class function TDAIOTA.Projects: TArray<IOTAProject>;
begin Result := TestProjects; end;
class function TDAIOTA.ProjectFileName(const AProject: IOTAProject): string;
begin
  if AProject = nil then Result := '' else Result := AProject.FileName;
end;
class function TDAIOTA.SameFile(const ALeft, ARight: string): Boolean;
begin
  if (Trim(ALeft) = '') or (Trim(ARight) = '') then
    Exit(SameText(Trim(ALeft), Trim(ARight)));
  Result := SameText(TPath.GetFullPath(ALeft), TPath.GetFullPath(ARight));
end;
class function TDAIOTA.ProjectByNameOrPath(const AName: string): IOTAProject;
var LProject: IOTAProject;
begin
  Result := nil;
  for LProject in TestProjects do
    if SameFile(LProject.FileName, AName) then Exit(LProject);
end;
class function TDAIOTA.FindModuleByFileName(const AFileName: string): IOTAModule;
var
  LEditor: IOTAEditor;
  LIndex: Integer;
  LModule: IOTAModule;
begin
  Result := nil;
  for LModule in TestModules do
  begin
    if SameFile(LModule.FileName, AFileName) then Exit(LModule);
    for LIndex := 0 to LModule.ModuleFileCount - 1 do
    begin
      LEditor := LModule.ModuleFileEditors[LIndex];
      if Assigned(LEditor) and SameFile(LEditor.FileName, AFileName) then Exit(LModule);
    end;
  end;
end;
class function TDAIOTA.FindSourceEditor(const AFileName: string): IOTASourceEditor;
var
  LIndex: Integer;
  LModule: IOTAModule;
  LSource: IOTASourceEditor;
begin
  Result := nil;
  for LModule in TestModules do
    for LIndex := 0 to LModule.ModuleFileCount - 1 do
      if Supports(LModule.ModuleFileEditors[LIndex], IOTASourceEditor, LSource) then
        if SameFile(LSource.FileName, AFileName) then
          Exit(LSource);
end;
class function TDAIOTA.IsPathWithin(const AFileName, ARoot: string): Boolean;
begin Result := SameText(ExcludeTrailingPathDelimiter(TPath.GetFullPath(ARoot)),
  TPath.GetDirectoryName(TPath.GetFullPath(AFileName))); end;
class function TDAIOTA.IsFileOpenInEditor(const AFileName: string): Boolean;
begin Result := FindModuleByFileName(AFileName) <> nil; end;
class function TDAIOTA.IsFormLoadedForFile(const AFileName: string): Boolean;
begin Result := False; end;
class function TDAIOTA.IsWorkspaceFile(const AFileName: string): Boolean;
begin
  Result := Assigned(FindModuleByFileName(AFileName));
  if not Result and Assigned(TestActiveProject) then
    Result := TPath.GetFullPath(AFileName).StartsWith(IncludeTrailingPathDelimiter(ExtractFileDir(TestActiveProject.FileName)), True);
end;
class function TDAIOTA.IsReadOnlyReferenceFile(const AFileName: string): Boolean;
begin Result := (TestReadOnlyFile <> '') and SameFile(TestReadOnlyFile, AFileName); end;
class procedure TDAIOTA.RequireNoReparseWritePath(const AFileName: string);
begin end;
class function TDAIOTA.ProjectContainsFile(const AProject: IOTAProject; const AFileName: string): Boolean;
begin Result := False; end;
class function TDAIOTA.FormFileName(const AFileName: string): string;
begin Result := ChangeFileExt(AFileName, '.dfm'); end;
class function TDAIOTA.EnsureFormTextEditor(const AFileName: string): IOTASourceEditor;
begin Result := nil; end;

end.
