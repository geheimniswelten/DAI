program DAIPreviousBridge;

{$APPTYPE CONSOLE}

// Synthetic Windows string-table resource. The version check must not run this program.
resourcestring
  SMarker = 'h5u.DAI.McpBridge/stdio-broker/1/0.0.1';

begin
  Writeln(SMarker);
  Halt(1);
end.
