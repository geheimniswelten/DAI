@echo off
setlocal EnableExtensions DisableDelayedExpansion
set "GH_CLI_EXIT_CODE=0"
set "GH_CLI_NO_PAUSE="

if /i "%~1"=="--no-pause" set "GH_CLI_NO_PAUSE=1"
if not "%~2"=="" goto usage
if not "%~1"=="" if not defined GH_CLI_NO_PAUSE goto usage

call :find_gh
if not errorlevel 1 (
    echo GitHub CLI ist bereits installiert.
    goto finish
)

call :find_chocolatey
if defined GH_CLI_CHOCO goto install_chocolatey

where.exe winget.exe >nul 2>&1
if errorlevel 1 (
    echo Chocolatey und WinGet fehlen. Bitte einen der Paketmanager installieren.
    set "GH_CLI_EXIT_CODE=1"
    goto finish
)

set "GH_CLI_INSTALLER=WinGet"
winget.exe install --id GitHub.cli --exact --source winget --accept-package-agreements --accept-source-agreements
set "GH_CLI_EXIT_CODE=%ERRORLEVEL%"
goto check_install

:install_chocolatey
set "GH_CLI_INSTALLER=Chocolatey"
"%GH_CLI_CHOCO%" install gh -y
set "GH_CLI_EXIT_CODE=%ERRORLEVEL%"

:check_install
if "%GH_CLI_EXIT_CODE%"=="1641" goto restart
if "%GH_CLI_EXIT_CODE%"=="3010" goto restart
if not "%GH_CLI_EXIT_CODE%"=="0" (
    echo GitHub CLI konnte nicht installiert werden. %GH_CLI_INSTALLER%-Exitcode: %GH_CLI_EXIT_CODE%
    goto finish
)

call :find_gh
if errorlevel 1 (
    echo Installation abgeschlossen. Bitte ein neues Terminal oeffnen, damit der neue PATH wirksam wird.
) else (
    echo GitHub CLI ist installiert.
)
goto finish

:restart
echo Installation abgeschlossen. Windows-Neustart erforderlich.
goto finish

:usage
echo Aufruf: "%~nx0" [--no-pause]
endlocal & exit /b 2

:finish
if not defined GH_CLI_NO_PAUSE pause
endlocal & exit /b %GH_CLI_EXIT_CODE%

:find_chocolatey
set "GH_CLI_CHOCO="
where.exe choco.exe >nul 2>&1
if not errorlevel 1 set "GH_CLI_CHOCO=choco.exe"
if not defined GH_CLI_CHOCO if defined ChocolateyInstall if exist "%ChocolateyInstall%\bin\choco.exe" set "GH_CLI_CHOCO=%ChocolateyInstall%\bin\choco.exe"
if not defined GH_CLI_CHOCO if exist "%ProgramData%\chocolatey\bin\choco.exe" set "GH_CLI_CHOCO=%ProgramData%\chocolatey\bin\choco.exe"
exit /b 0

:find_gh
where.exe gh.exe >nul 2>&1
if not errorlevel 1 exit /b 0
if exist "%ProgramFiles%\GitHub CLI\gh.exe" exit /b 0
if defined ProgramW6432 if exist "%ProgramW6432%\GitHub CLI\gh.exe" exit /b 0
exit /b 1
