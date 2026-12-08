@echo off
rem Build lagcut C++ reproduction (MSVC + Gurobi C API dynamic loading).
rem Usage: run "cpp\build.bat" from the repository root.

if not exist cpp\build mkdir cpp\build

call "C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat" >nul
if errorlevel 1 (
    echo vcvars64 init failed
    exit /b 1
)

cl /nologo /std:c++17 /utf-8 /O2 /W3 /EHsc /MD /Fe:cpp\build\lagcut_cpp.exe /Fo:cpp\build\ cpp\*.cpp
if errorlevel 1 (
    echo compile failed
    exit /b 1
)

echo built: cpp\build\lagcut_cpp.exe
