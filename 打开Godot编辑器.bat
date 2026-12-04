@echo off
chcp 65001 >nul
setlocal
set "GODOT_EXE=E:\Godot\4.7.2\Godot_v4.7.2-stable_win64.exe"
if not exist "%GODOT_EXE%" (
    if exist "%USERPROFILE%\Downloads\Godot_v4.7.2-stable_win64\Godot_v4.7.2-stable_win64.exe" (
        set "GODOT_EXE=%USERPROFILE%\Downloads\Godot_v4.7.2-stable_win64\Godot_v4.7.2-stable_win64.exe"
    ) else if exist "%USERPROFILE%\Downloads\Godot_v4.7.2-stable_win64.exe" (
        set "GODOT_EXE=%USERPROFILE%\Downloads\Godot_v4.7.2-stable_win64.exe"
    )
)
if not exist "%GODOT_EXE%" (
    echo [错误] 未找到 Godot 4.7.2 可执行文件，请检查 E:\Godot\4.7.2\ 目录。
    pause
    exit /b 1
)
start "" "%GODOT_EXE%" -e --path "%~dp0godot"
endlocal
