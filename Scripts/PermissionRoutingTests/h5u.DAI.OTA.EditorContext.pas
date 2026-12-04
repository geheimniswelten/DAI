unit h5u.DAI.OTA.EditorContext;

interface

uses
  System.JSON,
  System.SysUtils;

type
  TDAIEditorContextMode = (ecPosition, ecLines, ecEnclosing, ecAdjacentBlocks);

  TDAIEditorContextOptions = record
    Mode: TDAIEditorContextMode;
    IncludeOpenFiles, IncludeSelection: Boolean;
    LinesBefore, LinesAfter, BlocksBefore, BlocksAfter, MaximumCharacters: Integer;
  end;

  TDAIEditorContextCheck = reference to function(const AFileName: string): Boolean;

  TDAIEditorContextService = class sealed
  public
    class var ActiveFile: string;
    class var ExpectedFile: string;
    class var ReadCalls: Integer;
    class var PermissionCountAtRead: Integer;
    class var BeforeAccessCheck: TProc;
    class function CurrentFileName: string; static;
    class function Read(const AExpectedFile: string; const AOptions: TDAIEditorContextOptions;
      const ACheckAccess: TDAIEditorContextCheck = nil): TJSONObject; static;
  end;

implementation

uses
  h5u.DAI.Permissions.Manager;

class function TDAIEditorContextService.CurrentFileName: string;
begin
  Result := ActiveFile;
end;

class function TDAIEditorContextService.Read(const AExpectedFile: string; const AOptions: TDAIEditorContextOptions;
  const ACheckAccess: TDAIEditorContextCheck): TJSONObject;
begin
  ExpectedFile := AExpectedFile;
  PermissionCountAtRead := Length(TDAIPermissionManager.Instance.Requests);
  if Assigned(BeforeAccessCheck) then
    BeforeAccessCheck();
  if Assigned(ACheckAccess) then
    if not ACheckAccess(AExpectedFile) then
      raise EAbort.Create('Permission check no longer matches the source.');
  Inc(ReadCalls);
  Result := TJSONObject.Create;
end;

end.
