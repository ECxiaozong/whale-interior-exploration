@echo off
chcp 65001 >nul
setlocal EnableExtensions DisableDelayedExpansion
set "PYTHONUTF8=1"
for %%I in ("%~dp0..") do set "root=%%~fI"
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

set "status=0"
set "verify=%root%\02_权威美术与音频资产\verify_art_delivery.py"
if not "%~1"=="" goto dropped
set "target="
set /p "target=请拖入一个 PNG 或文件夹后按回车（直接回车检查美术资产目录）："
if not defined target set "target=%root%\02_权威美术与音频资产"
set "target=%target:"=%"
%python% "%verify%" -- "%target%"
set "status=%errorlevel%"
goto finish

:dropped
%python% "%verify%" -- "%~1"
if errorlevel 1 set "status=%errorlevel%"
shift
if not "%~1"=="" goto dropped

:finish
pause
exit /b %status%
