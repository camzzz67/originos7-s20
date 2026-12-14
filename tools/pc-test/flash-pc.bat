@echo off
rem flash-pc.bat - flash the ROM zip from Windows, through adb, in TWRP.
rem Starts flash-pc.ps1. The phone must be in TWRP, visible by adb.
rem
rem   flash-pc.bat
rem   flash-pc.bat --check-only
rem   flash-pc.bat -Zip D:\OriginOS7-S20.zip
rem
rem Nothing is copied or installed without a typed "oui".

setlocal
set "HERE=%~dp0"

adb version >nul 2>&1
if errorlevel 1 goto no_adb

where powershell >nul 2>&1
if errorlevel 1 goto no_powershell

powershell -NoProfile -ExecutionPolicy Bypass -File "%HERE%flash-pc.ps1" %*
exit /b %ERRORLEVEL%

:no_adb
echo ERREUR : adb est introuvable.
echo Installe les Platform-Tools Android, puis ouvre un nouveau terminal.
echo https://developer.android.com/tools/releases/platform-tools
exit /b 2

:no_powershell
echo ERREUR : PowerShell est introuvable. Windows 10 ou 11 est necessaire.
exit /b 2
