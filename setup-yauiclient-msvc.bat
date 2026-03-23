@echo off
setlocal EnableDelayedExpansion
:: ============================================================================
:: setup-yauiclient-msvc.bat
::
:: Sets up the yauiclient build environment for MSVC (Visual Studio).
::
:: What this script does:
::   1. Installs vcpkg dependencies (everything except libmpv)
::   2. Unpacks the libmpv SDK tar.gz into deps\
::   3. Copies libmpv runtime DLLs into bin\Debug and bin\Release
::   4. Copies all vcpkg runtime DLLs into bin\Debug and bin\Release
::
:: Prerequisites:
::   - Visual Studio 2022 with C++ workload installed
::   - vcpkg installed and VCPKG_ROOT environment variable set
::     (or pass it as: setup-yauiclient-msvc.bat C:\path\to\vcpkg)
::   - libmpv SDK tar.gz placed in the same directory as this script:
::       libmpv-sdk-vX.XX.X.tar.gz    (from build-libmpv-mingw64.sh or wiki)
::   - libmpv runtime tar.gz placed in the same directory as this script:
::       libmpv-runtime-vX.XX.X.tar.gz
::   - 7-Zip available (7z.exe in PATH or at C:\Program Files\7-Zip\7z.exe)
::
:: Usage:
::   setup-yauiclient-msvc.bat [vcpkg_root]
::
:: Example:
::   setup-yauiclient-msvc.bat C:\tools\vcpkg
:: ============================================================================

:: ---------------------------------------------------------------------------
:: Locate vcpkg
:: ---------------------------------------------------------------------------
if not "%~1"=="" set VCPKG_ROOT=%~1

if "%VCPKG_ROOT%"=="" (
    echo ERROR: VCPKG_ROOT is not set.
    echo   Set it as an environment variable or pass it as the first argument.
    echo   Example: setup-yauiclient-msvc.bat C:\tools\vcpkg
    exit /b 1
)

if not exist "%VCPKG_ROOT%\vcpkg.exe" (
    echo ERROR: vcpkg.exe not found at %VCPKG_ROOT%\vcpkg.exe
    exit /b 1
)

:: Locate 7-Zip
set SEVENZIP=
if exist "C:\Program Files\7-Zip\7z.exe" set SEVENZIP=C:\Program Files\7-Zip\7z.exe
for %%p in (7z.exe) do if "!SEVENZIP!"=="" set SEVENZIP=%%~$PATH:p
if "!SEVENZIP!"=="" (
    echo ERROR: 7z.exe not found. Install 7-Zip from https://7-zip.org
    exit /b 1
)

set VCPKG=%VCPKG_ROOT%\vcpkg.exe
set SCRIPT_DIR=%~dp0
if "%SCRIPT_DIR:~-1%"=="\" set SCRIPT_DIR=%SCRIPT_DIR:~0,-1%

echo.
echo === yauiclient MSVC setup ===
echo VCPKG_ROOT : %VCPKG_ROOT%
echo Project dir: %SCRIPT_DIR%
echo.

:: ---------------------------------------------------------------------------
:: Install vcpkg dependencies (x64-windows)
:: ---------------------------------------------------------------------------
echo [1/4] Installing vcpkg dependencies for x64-windows...
echo       (this may take a while on first run)
echo.

%VCPKG% install ^
    cpr:x64-windows ^
    curl:x64-windows ^
    glew:x64-windows ^
    glfw3:x64-windows ^
    nlohmann-json:x64-windows ^
    fmt:x64-windows ^
    zlib:x64-windows

if errorlevel 1 (
    echo ERROR: vcpkg install failed.
    exit /b 1
)
echo [1/4] vcpkg dependencies installed OK.

:: ---------------------------------------------------------------------------
:: Integrate vcpkg with MSBuild
:: ---------------------------------------------------------------------------
echo.
echo [2/4] Integrating vcpkg with MSBuild...
%VCPKG% integrate install
if errorlevel 1 (
    echo WARNING: vcpkg integrate install failed - continuing anyway.
)

:: ---------------------------------------------------------------------------
:: Locate and unpack libmpv SDK tar.gz -> deps\
:: ---------------------------------------------------------------------------
echo.
echo [3/4] Installing libmpv SDK into deps\...

set MPV_SDK_TGZ=
for %%f in ("%SCRIPT_DIR%\libmpv-sdk-v*.tar.gz") do set MPV_SDK_TGZ=%%f

if "%MPV_SDK_TGZ%"=="" (
    echo ERROR: No libmpv-sdk-vX.X.X.tar.gz found in %SCRIPT_DIR%
    echo        Download from https://github.com/emveepee/libmpv-mingw64-builder/wiki
    exit /b 1
)
echo   Found SDK: %MPV_SDK_TGZ%

set MPV_RT_TGZ=
for %%f in ("%SCRIPT_DIR%\libmpv-runtime-v*.tar.gz") do set MPV_RT_TGZ=%%f

if "%MPV_RT_TGZ%"=="" (
    echo ERROR: No libmpv-runtime-vX.X.X.tar.gz found in %SCRIPT_DIR%
    echo        Download from https://github.com/emveepee/libmpv-mingw64-builder/wiki
    exit /b 1
)
echo   Found runtime: %MPV_RT_TGZ%

if not exist "%SCRIPT_DIR%\deps\include\mpv" mkdir "%SCRIPT_DIR%\deps\include\mpv"
if not exist "%SCRIPT_DIR%\deps\lib\x64"     mkdir "%SCRIPT_DIR%\deps\lib\x64"

:: Extract SDK tar.gz via 7-Zip (two passes: .tar.gz -> .tar -> extract)
set TMP_SDK=%TEMP%\mpv_sdk_tmp
if exist "%TMP_SDK%" rmdir /S /Q "%TMP_SDK%"
mkdir "%TMP_SDK%"

"%SEVENZIP%" x "%MPV_SDK_TGZ%" -o"%TMP_SDK%" -y >nul
for %%f in ("%TMP_SDK%\*.tar") do "%SEVENZIP%" x "%%f" -o"%TMP_SDK%\sdk" -y >nul
if not exist "%TMP_SDK%\sdk" "%SEVENZIP%" x "%TMP_SDK%\*.tar" -o"%TMP_SDK%\sdk" -y >nul

:: Copy headers
if exist "%TMP_SDK%\sdk\include\mpv" (
    xcopy /Y /Q "%TMP_SDK%\sdk\include\mpv\*" "%SCRIPT_DIR%\deps\include\mpv\" >nul
    echo   Headers -> deps\include\mpv\
)

:: Copy import libs
for %%f in (libmpv.lib libmpv.def libmpv.dll.a) do (
    if exist "%TMP_SDK%\sdk\lib\%%f" (
        copy /Y "%TMP_SDK%\sdk\lib\%%f" "%SCRIPT_DIR%\deps\lib\x64\%%f" >nul
        if "%%f"=="libmpv.lib" copy /Y "%TMP_SDK%\sdk\lib\%%f" "%SCRIPT_DIR%\deps\lib\x64\mpv.lib" >nul
    )
)

:: pkg-config
if exist "%TMP_SDK%\sdk\lib\pkgconfig\libmpv.pc" (
    if not exist "%SCRIPT_DIR%\deps\lib\pkgconfig" mkdir "%SCRIPT_DIR%\deps\lib\pkgconfig"
    copy /Y "%TMP_SDK%\sdk\lib\pkgconfig\libmpv.pc" "%SCRIPT_DIR%\deps\lib\pkgconfig\" >nul
)

rmdir /S /Q "%TMP_SDK%"
echo   SDK installed to deps\

:: ---------------------------------------------------------------------------
:: Copy runtime DLLs into bin\Debug and bin\Release
:: ---------------------------------------------------------------------------
echo.
echo [4/4] Copying runtime DLLs to bin\Debug and bin\Release...

if not exist "%SCRIPT_DIR%\bin\Debug"   mkdir "%SCRIPT_DIR%\bin\Debug"
if not exist "%SCRIPT_DIR%\bin\Release" mkdir "%SCRIPT_DIR%\bin\Release"

set TMP_RT=%TEMP%\mpv_rt_tmp
if exist "%TMP_RT%" rmdir /S /Q "%TMP_RT%"
mkdir "%TMP_RT%"

"%SEVENZIP%" x "%MPV_RT_TGZ%" -o"%TMP_RT%" -y >nul
for %%f in ("%TMP_RT%\*.tar") do "%SEVENZIP%" x "%%f" -o"%TMP_RT%\rt" -y >nul

for %%f in ("%TMP_RT%\rt\*.dll") do (
    copy /Y "%%f" "%SCRIPT_DIR%\bin\Debug\"   >nul
    copy /Y "%%f" "%SCRIPT_DIR%\bin\Release\" >nul
    echo   + %%~nxf
)
rmdir /S /Q "%TMP_RT%"

:: vcpkg runtime DLLs
set VCPKG_BIN=%VCPKG_ROOT%\installed\x64-windows\bin
set VCPKG_DBG=%VCPKG_ROOT%\installed\x64-windows\debug\bin

if exist "%VCPKG_BIN%" (
    echo.
    echo   Copying vcpkg runtime DLLs...
    for %%p in (cpr libcurl glew32 glfw3 fmt zlib1) do (
        for %%f in ("%VCPKG_BIN%\%%p*.dll") do (
            if exist "%%f" (
                copy /Y "%%f" "%SCRIPT_DIR%\bin\Release\" >nul
                copy /Y "%%f" "%SCRIPT_DIR%\bin\Debug\"   >nul
                echo   + %%~nxf
            )
        )
    )
    if exist "%VCPKG_DBG%" (
        for %%p in (cprd libcurl-d glew32d fmtd zlibd) do (
            for %%f in ("%VCPKG_DBG%\%%p*.dll") do (
                if exist "%%f" (
                    copy /Y "%%f" "%SCRIPT_DIR%\bin\Debug\" >nul
                    echo   + %%~nxf  [debug]
                )
            )
        )
    )
)

:: ---------------------------------------------------------------------------
:: Done
:: ---------------------------------------------------------------------------
echo.
echo ============================================================
echo  Setup complete.
echo.
echo  deps\include\mpv\     - libmpv headers
echo  deps\lib\x64\         - libmpv.lib + libmpv.def (MSVC)
echo                           libmpv.dll.a           (MinGW)
echo  bin\Debug\            - all runtime DLLs (debug + release)
echo  bin\Release\          - all runtime DLLs (release)
echo.
echo  To build with CMake:
echo    cmake -B build ^
echo      -DCMAKE_TOOLCHAIN_FILE=%VCPKG_ROOT%\scripts\buildsystems\vcpkg.cmake ^
echo      -DLIBMPV_SDK_DIR=%SCRIPT_DIR%\deps
echo    cmake --build build --config Release
echo ============================================================
echo.
endlocal
