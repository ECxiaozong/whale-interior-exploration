@echo off
chcp 65001 >nul
setlocal EnableExtensions DisableDelayedExpansion
for %%I in ("%~dp0.") do set "project=%%~fI"
for %%I in ("%~dp0..\Tiled_鲸魂曲大世界关卡工程\正式关卡\正式大世界.world") do set "world=%%~fI"
if not exist "%world%" (
  echo 找不到正式大世界："%world%"
  goto fail
)

set "godot="
if defined GODOT_BIN (
  call :check_version "%GODOT_BIN%"
) else (
  for %%I in (Godot_v4.4.1-stable_win64.exe godot.exe godot4.exe) do (
    if not defined godot if exist "%~dp0%%I" call :check_version "%~dp0%%I"
    if not defined godot if not "%%~$PATH:I"=="" call :check_version "%%~$PATH:I"
  )
)
if not defined godot (
  echo 请将 GODOT_BIN 设为 Godot 4.4.1 可执行文件的完整路径。
  goto fail
)
if not exist "%project%\.godot\imported\" (
  "%godot%" --headless --path "%project%" --import
  if errorlevel 1 goto fail
)

rem 试玩使用独立的临时用户目录，退出后清理本局存档。
if not defined TEMP goto fail
set "session=%TEMP%\whale-requiem-%RANDOM%-%RANDOM%"
mkdir "%session%" || goto fail
set "APPDATA=%session%"
"%godot%" --path "%project%" %* -- "--world-path=%world:\=/%"
set "status=%errorlevel%"
rmdir /s /q "%session%"
if not "%status%"=="0" pause
exit /b %status%

:check_version
if not exist "%~1" exit /b
"%~1" --version | findstr /b /l /c:"4.4.1." >nul
if not errorlevel 1 set "godot=%~1"
exit /b

:fail
pause
exit /b 1
