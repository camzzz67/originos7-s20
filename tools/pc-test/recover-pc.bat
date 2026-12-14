@echo off
rem recover-pc.bat - put the phone back into a configuration that boots, from Windows.
rem Starts recover-pc.ps1. The phone must be in TWRP, visible by adb.
rem
rem   recover-pc.bat -RestoreZip D:\restore-x1s.zip -Sha256 <hex>
rem   recover-pc.bat -RomZip D:\EvolutionX.zip -Images D:\images -RomSha256 <hex>
rem   recover-pc.bat -Backup D:\TWRP\BACKUPS\R58M1234\2026-12-01--10-00-00
rem
rem Nothing is copied or written without a typed "oui".

setlocal
set "HERE=%~dp0"

adb version >nul 2>&1
if errorlevel 1 goto no_adb

where powershell >nul 2>&1
if errorlevel 1 goto no_powershell

powershell -NoProfile -ExecutionPolicy Bypass -File "%HERE%recover-pc.ps1" %*
exit /b %ERRORLEVEL%

:no_adb
echo ERREUR : adb est introuvable.
echo Installe les Platform-Tools Android, puis ouvre un nouveau terminal.
echo https://developer.android.com/tools/releases/platform-tools
exit /b 2

:no_powershell
echo ERREUR : PowerShell est introuvable. Windows 10 ou 11 est necessaire.
exit /b 2
