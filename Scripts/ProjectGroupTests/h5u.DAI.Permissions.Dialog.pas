unit h5u.DAI.Permissions.Dialog;

interface

uses h5u.DAI.Types;

type
  TDAIPermissionDialog = class sealed
    class var AllowOnce, ChangeFileDuringPrompt: Boolean;
    class var ExternalRequests, GroupRequests: Integer;
    class var LastAction: TDAIExternalAction;
    class var NextGroupDecision: TDAIGroupDecision;
    class var LastFile, LastDetails, LastPrevious: string;
    class function ConfirmExternal(const AAction: TDAIExternalAction; const AFileName, AOtherFiles: string): Boolean; static;
    class function ReviewGroup(const AProject, AGroup, APrevious: string): TDAIGroupDecision; static;
  end;

implementation

uses System.IOUtils;

class function TDAIPermissionDialog.ConfirmExternal(const AAction: TDAIExternalAction; const AFileName, AOtherFiles: string): Boolean;
begin
  Inc(ExternalRequests);
  LastFile := AFileName;
  LastDetails := AOtherFiles;
  LastAction := AAction;
  if ChangeFileDuringPrompt then
  begin
    ChangeFileDuringPrompt := False;
    TFile.WriteAllText(AFileName, 'unknown');
  end;
  Result := AllowOnce;
  AllowOnce := False;
end;

class function TDAIPermissionDialog.ReviewGroup(const AProject, AGroup, APrevious: string): TDAIGroupDecision;
begin
  Inc(GroupRequests);
  LastPrevious := APrevious;
  Result := NextGroupDecision;
  NextGroupDecision := gdKeep;
end;

end.
