@echo off
chcp 65001 >nul
setlocal EnableExtensions DisableDelayedExpansion
set "PYTHONUTF8=1"
for %%I in ("%~dp0..\..") do set "root=%%~fI"
set "python=py -3"
%python% -c "import sys; sys.exit(sys.version_info < (3, 10))" >nul 2>&1
if not errorlevel 1 goto ready
set "python=python"
%python% -c "import sys; sys.exit(sys.version_info < (3, 10))" >nul 2>&1
if not errorlevel 1 goto ready
echo 请先安装 Python 3.10 或更新版本，再双击此文件。
set "status=1"
goto finish

:ready

%python% "%root%\01_正式开发\Tiled_鲸魂曲大世界关卡工程\validate_room_design.py" --strict
set "status=%errorlevel%"

:finish
pause
exit /b %status%
