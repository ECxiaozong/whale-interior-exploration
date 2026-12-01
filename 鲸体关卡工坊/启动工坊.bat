@echo off
chcp 65001 >nul
set "DIR=%~dp0"
start "" /b wscript.exe "%DIR%鲸体关卡工坊（Windows双击）.vbs"
exit /b 0
