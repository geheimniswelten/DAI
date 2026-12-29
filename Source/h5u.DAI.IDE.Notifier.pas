unit h5u.DAI.IDE.Notifier;

interface

uses
  ToolsAPI;

type
  TDAIIDENotifier = class(TNotifierObject, IOTAIDENotifier)
  public
    procedure FileNotification(NotifyCode: TOTAFileNotification; const FileName: string; var Cancel: Boolean);
    procedure BeforeCompile(const Project: IOTAProject; var Cancel: Boolean);
    procedure AfterCompile(Succeeded: Boolean);
  end;

implementation

uses
  h5u.DAI.OTA.Build,
  h5u.DAI.OTA.Helpers,
  h5u.DAI.OTA.Permissions,
  h5u.DAI.Permissions.Manager,
  h5u.DAI.Types;

procedure TDAIIDENotifier.AfterCompile(Succeeded: Boolean);
begin
end;

procedure TDAIIDENotifier.BeforeCompile(const Project: IOTAProject; var Cancel: Boolean);
begin
end;

procedure TDAIIDENotifier.FileNotification(NotifyCode: TOTAFileNotification; const FileName: string; var Cancel: Boolean);
begin
  if DAIIsGroupFile(FileName) then
    TDAIOTAPermissions.InvalidateGroup;
  if NotifyCode <> ofnFileClosing then
    Exit;

  if DAIIsGroupFile(FileName) then begin
    TDAIPermissionManager.Instance.ClearAllSessions;
    Exit;
  end;

  if DAIIsProjectFile(FileName) then begin
    TDAIPermissionManager.Instance.ClearProjectSession(FileName);
    TDAIBuildService.ClearProjectProcess(FileName);
  end;
end;

end.
