@echo off
setlocal enabledelayedexpansion

REM Build speech.cpp (Irodori-TTS v5 on the desktop) with the Vulkan backend as
REM speech_cpp.dll and copy it next to the Flutter runner executable.
REM (openspec change irodori-v5-speech-cpp, design D3; spec
REM speech-cpp-desktop-build)
REM
REM The options follow upstream's release workflow for Windows: the MSVC
REM runtime is linked in and OpenMP is off, so the DLL needs nothing but
REM Windows' own DLLs and the Vulkan loader the GPU driver installs.
REM GGML_NATIVE=OFF keeps it from being tuned to this PC's CPU. ggml is linked
REM statically and only the C API is exported, so it does not clash with the
REM ggml of audio.cpp and qwen3-tts.cpp in the same process.
REM
REM The build directory is build\speech-windows\, outside the submodule, so its
REM working tree stays clean. Any failed step stops the script with a non-zero
REM exit, and the DLL is copied only once everything has passed.

set SCRIPT_DIR=%~dp0
set PROJECT_ROOT=%SCRIPT_DIR%..
set SPEECH_DIR=%PROJECT_ROOT%\third_party\speech.cpp
set BUILD_DIR=%PROJECT_ROOT%\build\speech-windows
set RUNNER_DIR=%PROJECT_ROOT%\build\windows\x64\runner\Release

if not exist "%SPEECH_DIR%\CMakeLists.txt" goto :missing_submodule
if not exist "%SPEECH_DIR%\ggml\CMakeLists.txt" goto :missing_submodule

if not defined VULKAN_SDK (
    echo VULKAN_SDK is not set. Install the Vulkan SDK from https://vulkan.lunarg.com/ and open a new terminal.
    exit /b 1
)

echo === Setting up MSVC environment ===
REM Only for dumpbin below; the Visual Studio generator finds the compiler on
REM its own. Located the same way as build_irodori_windows.bat.
set "VSWHERE=%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe"
set "VCVARS="
if exist "%VSWHERE%" (
    for /f "usebackq delims=" %%i in (`"%VSWHERE%" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath`) do set "VS_INSTALL=%%i"
    if defined VS_INSTALL set "VCVARS=!VS_INSTALL!\VC\Auxiliary\Build\vcvars64.bat"
)
if not defined VCVARS set "VCVARS=C:\Program Files\Microsoft Visual Studio\2022\Enterprise\VC\Auxiliary\Build\vcvars64.bat"
if not exist "%VCVARS%" set "VCVARS=C:\Program Files\Microsoft Visual Studio\2022\Professional\VC\Auxiliary\Build\vcvars64.bat"
if not exist "%VCVARS%" set "VCVARS=C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat"
if not exist "%VCVARS%" set "VCVARS=C:\Program Files\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat"
if not exist "%VCVARS%" (
    echo Could not find vcvars64.bat. Install Visual Studio 2022 with the C++ workload.
    exit /b 1
)
call "%VCVARS%" >nul
if errorlevel 1 (
    echo Failed to initialize MSVC environment
    exit /b 1
)

echo === Configuring speech.cpp (Vulkan) ===
cmake -S "%SPEECH_DIR%" -B "%BUILD_DIR%" -A x64 ^
    -DCMAKE_MSVC_RUNTIME_LIBRARY=MultiThreaded ^
    -DGGML_VULKAN=ON ^
    -DGGML_NATIVE=OFF ^
    -DGGML_OPENMP=OFF ^
    -DBUILD_SHARED_LIBS=OFF
if errorlevel 1 exit /b 1

echo === Building speech.dll ===
cmake --build "%BUILD_DIR%" --config Release --target speech
if errorlevel 1 exit /b 1

set DLL_SRC=%BUILD_DIR%\Release\speech.dll
if not exist "%DLL_SRC%" (
    echo The build did not produce %DLL_SRC%
    exit /b 1
)

echo === Checking the DLL's dependencies ===
REM Allowed: Windows' own DLLs and vulkan-1.dll. The MSVC runtime and OpenMP
REM DLLs are not installed everywhere, so finding one is a failure.
dumpbin /nologo /dependents "%DLL_SRC%" > "%BUILD_DIR%\dependents.txt"
if errorlevel 1 exit /b 1
type "%BUILD_DIR%\dependents.txt"
findstr /i /r "vcruntime msvcp vcomp ucrtbase api-ms-win-crt" "%BUILD_DIR%\dependents.txt" >nul
if not errorlevel 1 (
    echo speech.dll depends on the MSVC runtime or OpenMP; see the list above.
    exit /b 1
)

echo === Copying to the runner as speech_cpp.dll ===
if not exist "%RUNNER_DIR%" mkdir "%RUNNER_DIR%"
copy /Y "%DLL_SRC%" "%RUNNER_DIR%\speech_cpp.dll"
if errorlevel 1 exit /b 1

echo === Done ===
echo DLL copied to: %RUNNER_DIR%\speech_cpp.dll
exit /b 0

:missing_submodule
echo speech.cpp or its ggml submodule is missing.
echo Run: git submodule update --init --recursive third_party/speech.cpp
exit /b 1
