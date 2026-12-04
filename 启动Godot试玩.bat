@echo off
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
    echo [ERROR] Godot 4.7.2 executable not found at E:\Godot\4.7.2\
    pause
    exit /b 1
)
pushd "%~dp0godot"
if errorlevel 1 (
    echo [ERROR] Project directory not found: "%~dp0godot"
    pause
    exit /b 1
)
if /i "%~1"=="--check" (
    echo BAT_OK GODOT_EXE=%GODOT_EXE% CWD=%CD%
    popd
    endlocal
    exit /b 0
)
start "" "%GODOT_EXE%" --path .
popd
endlocal
