@echo off
rem test-boot.bat - test one boot from Windows with adb. Starts pc-test.ps1.
rem
rem   test-boot.bat
rem   test-boot.bat -Wait 180
rem   test-boot.bat -Serial R58M1234
rem
rem Needs adb on PATH, and PowerShell (included in Windows 10 and 11).
rem Nothing is flashed, formatted or rebooted.

setlocal
set "HERE=%~dp0"

adb version >nul 2>&1
if errorlevel 1 goto no_adb

where powershell >nul 2>&1
if errorlevel 1 goto no_powershell

powershell -NoProfile -ExecutionPolicy Bypass -File "%HERE%pc-test.ps1" %*
exit /b %ERRORLEVEL%

:no_adb
echo ERREUR : adb est introuvable.
echo Installe les Platform-Tools Android, puis ouvre un nouveau terminal.
echo https://developer.android.com/tools/releases/platform-tools
exit /b 2

:no_powershell
echo ERREUR : PowerShell est introuvable. Windows 10 ou 11 est necessaire.
exit /b 2
