@echo off
chcp 65001 >nul
setlocal EnableExtensions DisableDelayedExpansion
for %%I in ("%~dp0..") do set "root=%%~fI"
set "studio=%root%\01_正式开发\团队多人协作工具箱\美术贴图实机预览器\art_preview_studio.ps1"
if not exist "%studio%" (
  echo 找不到美术贴图预览器脚本："%studio%"
  pause
  exit /b 1
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "%studio%"
if errorlevel 1 (
  echo 预览器启动失败，请确认使用的是 Windows 10/11 且系统自带 PowerShell 正常。
  pause
  exit /b 1
)
exit /b 0
