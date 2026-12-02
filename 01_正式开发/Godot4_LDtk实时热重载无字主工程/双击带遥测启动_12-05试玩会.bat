@echo off
chcp 65001 >nul
setlocal EnableExtensions DisableDelayedExpansion
for %%I in ("%~dp0.") do set "project=%%~fI"
for %%I in ("%~dp0..\Tiled_鲸魂曲大世界关卡工程\正式关卡\正式大世界.world") do set "world=%%~fI"
if not exist "%world%" (
  echo 找不到正式大世界："%world%"
  goto fail
)

for %%I in ("%~dp0..\团队多人协作工具箱\summarize_playtest.py") do set "summary=%%~fI"
if not exist "%summary%" goto fail
set "python=py -3"
py -3 --version >nul 2>&1
if errorlevel 1 (
  python -c "import sys; sys.exit(sys.version_info.major != 3)" >nul 2>&1
  if errorlevel 1 (
    echo 请先安装 Python 3 以生成试玩复盘。
    goto fail
  )
  set "python=python"
)
set "PYTHONIOENCODING=utf-8"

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

for %%I in ("%~dp0..\..\04_策划文档与会议纪要\试玩遥测记录") do set "logs=%%~fI"
if not exist "%logs%\" mkdir "%logs%" || goto fail
if not defined TEMP goto fail
set "stamp="
for /f %%T in ('powershell -NoProfile -Command "Get-Date -Format yyyyMMdd_HHmmss_ffffff"') do set "stamp=%%T"
if not defined stamp goto fail
set "base=%logs%\playtest_%stamp%"
if exist "%base%.jsonl" goto fail
if exist "%base%.md" goto fail
set "session=%TEMP%\whale-requiem-%stamp%"
mkdir "%session%" || goto fail
set "WR_PLAYTEST_SAVE=%session%\save.json"
"%godot%" --path "%project%" %* -- "--world-path=%world:\=/%" --playtest-log "%base%.jsonl"
set "status=%errorlevel%"
%python% "%summary%" "%base%.jsonl" > "%session%\report.md"
if errorlevel 1 goto report_failed
move /y "%session%\report.md" "%base%.md" >nul || goto report_failed
type "%base%.md"
echo 复盘已保存到 "%base%.md"
goto cleanup

:report_failed
echo 生成复盘失败，请检查终端错误和 "%base%.jsonl"。
set "status=1"
:cleanup
if exist "%WR_PLAYTEST_SAVE%" del /q "%WR_PLAYTEST_SAVE%"
if exist "%session%\report.md" del /q "%session%\report.md"
rmdir "%session%"
pause
exit /b %status%

:check_version
if not exist "%~1" exit /b
"%~1" --version | findstr /b /l /c:"4.4.1." >nul
if not errorlevel 1 set "godot=%~1"
exit /b

:fail
pause
exit /b 1
