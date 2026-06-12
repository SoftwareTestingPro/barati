@echo off
setlocal enabledelayedexpansion

echo ==========================================
echo   Barati Android Launch Script
echo ==========================================
echo.

:: Configuration
set "AVD_NAME=Phone"
set "PACKAGE_NAME=com.intellicast.barati"
set "EMULATOR_EXE=%LOCALAPPDATA%\Android\Sdk\emulator\emulator.exe"
set "ADB_EXE=adb"

:: Find ADB
where adb >nul 2>nul
if %errorlevel% neq 0 (
    if exist "%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe" (
        set "ADB_EXE=%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe"
    )
)

echo [1/4] Checking for running devices...
:: Check if any android device is already connected/running
call flutter.bat devices | findstr /i "android" > nul
if %errorlevel% equ 0 (
    echo -> Active Android device/emulator already detected.
) else (
    echo -> No active device found. 
    echo -> Launching emulator: %AVD_NAME%...
    echo -> TIP: If the emulator crashes or is black, ensure 'Graphics' is set to 'Software' in AVD settings.
    
    if exist "!EMULATOR_EXE!" (
        echo -> Starting with Cold Boot and No Audio for maximum stability...
        start "" "!EMULATOR_EXE!" -avd %AVD_NAME% -no-snapshot-load -no-audio
    ) else (
        call flutter.bat emulators --launch %AVD_NAME%
    )
)

echo.
echo [2/4] Ensuring device is ready...
:wait_loop
timeout /t 3 /nobreak > nul
call flutter.bat devices | findstr /i "android" > nul
if %errorlevel% neq 0 (
    echo -> Still waiting for device to come online...
    goto wait_loop
)

echo -> Device online, waiting for system boot (this may take a minute)...
:wait_boot
%ADB_EXE% shell getprop sys.boot_completed 2>nul | findstr "1" > nul
if %errorlevel% neq 0 (
    timeout /t 5 /nobreak > nul
    goto wait_boot
)
echo -> Device is ready!

echo.
echo [3/4] Removing existing app for a clean install...
%ADB_EXE% uninstall %PACKAGE_NAME%
echo.

echo [4/4] Installing and Launching App...
pushd source
call flutter.bat run
popd

echo.
echo Done!
pause
