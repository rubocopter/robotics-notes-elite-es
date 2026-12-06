@echo off
setlocal DisableDelayedExpansion
set "PSModulePath=%SystemRoot%\System32\WindowsPowerShell\v1.0\Modules"
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%~dp0installer\Distribucion.ps1" -Accion Desinstalar %*
set "RNE_EXIT=%ERRORLEVEL%"
if "%~1"=="" pause
exit /b %RNE_EXIT%
