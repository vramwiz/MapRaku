@echo off
setlocal
set "TARGET=%~dp0..\Lib\Skia\Win64\sk4d.dll"
if exist "%TARGET%" exit /b 0

set "RADROOT=%~1"
if not defined RADROOT set "RADROOT=%BDS%"
if not defined RADROOT set "RADROOT=%ProgramFiles(x86)%\Embarcadero\Studio\37.0"
set "SOURCE=%RADROOT%\bin64\sk4d.dll"
if not exist "%SOURCE%" (
    echo Skia runtime not found: "%SOURCE%" 1>&2
    exit /b 1
)
if not exist "%~dp0..\Lib\Skia\Win64" mkdir "%~dp0..\Lib\Skia\Win64" || exit /b 1
copy /Y "%SOURCE%" "%TARGET%" >nul || exit /b 1
exit /b 0
