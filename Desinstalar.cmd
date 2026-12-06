@echo off
setlocal DisableDelayedExpansion
set "PSModulePath=%SystemRoot%\System32\WindowsPowerShell\v1.0\Modules"
if not "%~1"=="" goto consola
start "" /b "%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File "%~dp0installer\Ventana.ps1" -Accion Desinstalar
exit /b %ERRORLEVEL%

:consola
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%~dp0installer\Distribucion.ps1" -Accion Desinstalar %*
exit /b %ERRORLEVEL%
