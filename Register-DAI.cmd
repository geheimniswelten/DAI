@echo off
setlocal EnableExtensions DisableDelayedExpansion

set "DAI_REGISTER_HELPER=%~dp0DelphiRegisterHelper.exe"
set "DAI_PACKAGE_PREFIX=.\"
if not exist "%DAI_REGISTER_HELPER%" (
    set "DAI_REGISTER_HELPER=%~dp0BuildHelper\DelphiRegisterHelper.exe"
    set "DAI_PACKAGE_PREFIX=Build\_"
)
if not exist "%DAI_REGISTER_HELPER%" (
    echo DelphiRegisterHelper.exe fehlt.
    pause
    exit /b 1
)

pushd "%~dp0" || exit /b 1
set "DAI_PACKAGE_ARGS="
for %%P in (Win32\DAI280.bpl Win32\DAI290.bpl Win32\DAI370.bpl Win64\DAI290.bpl Win64\DAI370.bpl) do (
    if exist "%DAI_PACKAGE_PREFIX%%%P" call :include_package "%DAI_PACKAGE_PREFIX%%%P"
)
start "" "%DAI_REGISTER_HELPER%" %DAI_PACKAGE_ARGS%
set "DAI_EXIT_CODE=%ERRORLEVEL%"
popd
if not "%DAI_EXIT_CODE%"=="0" pause
endlocal & exit /b %DAI_EXIT_CODE%

:include_package
set "DAI_PACKAGE_ARGS=%DAI_PACKAGE_ARGS% %~1"
exit /b 0
