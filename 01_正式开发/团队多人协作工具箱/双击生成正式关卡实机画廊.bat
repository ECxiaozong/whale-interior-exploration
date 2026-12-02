@echo off
chcp 65001 >nul
setlocal EnableExtensions DisableDelayedExpansion
set "PYTHONUTF8=1"
for %%I in ("%~dp0..\..") do set "root=%%~fI"
set "python=py -3"
%python% -c "import sys; sys.exit(sys.version_info < (3, 9))" >nul 2>&1
if not errorlevel 1 goto ready
set "python=python"
%python% -c "import sys; sys.exit(sys.version_info < (3, 9))" >nul 2>&1
if not errorlevel 1 goto ready
echo 请先安装 Python 3.9 或更新版本，再双击此文件。
set "status=1"
goto finish

:ready

%python% -c "import PIL" >nul 2>&1
if errorlevel 1 (
  echo 缺少 Pillow，请在终端运行 %python% -m pip install Pillow 后重试。
  set "status=1"
  goto finish
)

set "output=%root%\04_策划文档与会议纪要\最新实机画廊"
set "font=%WINDIR%\Fonts\msyh.ttc"
if not exist "%font%" set "font=%root%\99_历史归档与废弃原型\Godot4_30房全图灰盒工程\assets\fonts\LXGWWenKaiLite-Medium.ttf"
pushd "%~dp0" || (set "status=1" & goto finish)
%python% -B -c "import sys, doctor_all as d; from pathlib import Path; d.FONT=sys.argv[2]; d.create_gallery(d.find_godot(None), Path(sys.argv[1]))" "%output%" "%font%"
set "status=%errorlevel%"
popd
if not "%status%"=="0" goto finish
start "" "%output%\正式关卡实机画廊总览.png"
set "status=%errorlevel%"

:finish
pause
exit /b %status%
