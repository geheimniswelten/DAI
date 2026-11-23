[CmdletBinding()]
param([ValidateSet('Win32','Win64','Both')][string]$Platform='Both', [string]$BdsRoot=$env:BDS)
$ErrorActionPreference='Stop'
if ([string]::IsNullOrWhiteSpace($BdsRoot)) { $BdsRoot='C:\Program Files (x86)\Embarcadero\Studio\37.0' }
$projectRoot=Split-Path -Parent $PSScriptRoot
$fixture=Join-Path $PSScriptRoot 'OptionsTests'
$source=Join-Path $projectRoot 'Source'
$platforms=if($Platform -eq 'Both'){@('Win32','Win64')}else{@($Platform)}
foreach($arch in $platforms){
 $out=Join-Path $projectRoot "Build\Tests-OptionsPackage-$arch"
 $dcu=$out+'-Dcu'
 $hostDcu=$out+'-HostDcu'
 New-Item -ItemType Directory -Force -Path $out,$dcu,$hostDcu | Out-Null
 $compiler=Join-Path $BdsRoot $(if($arch -eq 'Win64'){'bin\dcc64.exe'}else{'bin\dcc32.exe'})
 $lib=Join-Path $BdsRoot "lib\$arch\release"
 & $compiler '-B' '-Q' '-DDAI_OPTIONS_TEST' '-$B+' '-$Q+' '-$R+' "-LE$out" "-LN$out" "-N0$dcu" "-U$fixture;$source;$lib" (Join-Path $fixture 'DAI.Options.UnloadProbe.dpk')
 if($LASTEXITCODE -ne 0){throw 'Options probe BPL compilation failed'}
 & $compiler '-B' '-Q' '-LUrtl;vcl' '-$B+' '-$Q+' '-$R+' "-E$out" "-N0$hostDcu" "-U$lib" (Join-Path $PSScriptRoot 'Test.OptionsPackage.dpr')
 if($LASTEXITCODE -ne 0){throw 'Options probe host compilation failed'}
 $previousPath=$env:PATH
 try{
  $env:PATH=(Join-Path $BdsRoot $(if($arch -eq 'Win64'){'bin64'}else{'bin'}))+';'+$previousPath
  & (Join-Path $out 'Test.OptionsPackage.exe') (Join-Path $out 'DAI.Options.UnloadProbe.bpl')
  if($LASTEXITCODE -ne 0){throw 'Options BPL unload regression failed'}
 }finally{$env:PATH=$previousPath}
}
