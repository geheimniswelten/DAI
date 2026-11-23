unit DAI.Options.PackageProbe;
interface
procedure CreateFrame(AParent: Pointer); stdcall;
procedure FreeFrame; stdcall;
procedure RecreateFrame; stdcall;
procedure StopRouting; stdcall;
function HookHandle: NativeUInt; stdcall;
function WheelReset: LongBool; stdcall;
implementation
uses System.SysUtils, Vcl.Controls, Winapi.Messages, h5u.DAI.Options.Frame;
var Frames: array[0..1] of TDAIOptionsFrame; Count: Integer;
procedure CreateFrame(AParent: Pointer);
begin
  if Count = Length(Frames) then raise Exception.Create('Too many fixture frames');
  Frames[Count] := TDAIOptionsFrame.Create(nil);
  Frames[Count].Parent := TWinControl(AParent);
  Frames[Count].HandleNeeded;
  Inc(Count);
end;
procedure FreeFrame;
begin
  if Count = 0 then Exit;
  Dec(Count);
  FreeAndNil(Frames[Count]);
end;
procedure RecreateFrame;
begin
  Frames[Count - 1].Perform(CM_RECREATEWND, 0, 0);
  Frames[Count - 1].HandleNeeded;
end;
procedure StopRouting;
begin TDAIOptionsFrame.Shutdown; end;
function HookHandle: NativeUInt;
begin Result := TDAIOptionsFrame.TestWheelHook; end;
function WheelReset: LongBool;
var LFrame: TDAIOptionsFrame; LPosition: Integer;
begin
  LFrame := Frames[Count - 1];
  LFrame.VertScrollBar.Position := 200;
  LFrame.Perform(WM_MOUSEWHEEL, NativeUInt($FFC4) shl 16, 0);
  LPosition := LFrame.VertScrollBar.Position;
  RecreateFrame;
  LFrame.Perform(WM_MOUSEWHEEL, NativeUInt($FFC4) shl 16, 0);
  Result := LFrame.VertScrollBar.Position = LPosition;
end;
end.
