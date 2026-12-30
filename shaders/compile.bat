@echo off
setlocal

set "SCRIPT_DIR=%~dp0"
set "GLSLC="

if defined VULKAN_SDK (
    if exist "%VULKAN_SDK%\Bin\glslc.exe" (
        set "GLSLC=%VULKAN_SDK%\Bin\glslc.exe"
    )
)

if not defined GLSLC (
    for /f "delims=" %%I in ('where glslc 2^>nul') do (
        if not defined GLSLC set "GLSLC=%%I"
    )
)

if not defined GLSLC (
    echo [ERROR] glslc.exe not found. Please install the Vulkan SDK and set VULKAN_SDK, or add glslc to PATH.
    exit /b 1
)

echo Compiling vertex shader...
"%GLSLC%" "%SCRIPT_DIR%shader.vert\shader.vert" -o "%SCRIPT_DIR%vert.spv"
if errorlevel 1 (
    echo [ERROR] Failed to compile vertex shader.
    exit /b 1
)

echo Compiling fragment shader...
"%GLSLC%" "%SCRIPT_DIR%shader.frag\shader.frag" -o "%SCRIPT_DIR%frag.spv"
if errorlevel 1 (
    echo [ERROR] Failed to compile fragment shader.
    exit /b 1
)

echo Shader compilation succeeded: vert.spv, frag.spv
endlocal
