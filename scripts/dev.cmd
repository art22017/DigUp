@echo off
set "PATH=%SystemRoot%\system32;%SystemRoot%;%ProgramFiles%\Git\cmd"
call "%ProgramFiles%\Microsoft Visual Studio\2022\Community\Common7\Tools\VsDevCmd.bat" -arch=x64 -host_arch=x64 >nul
set "SWIFTROOT=%LOCALAPPDATA%\Programs\Swift"
set "SDKROOT=%SWIFTROOT%\Platforms\6.4.4\Windows.platform\Developer\SDKs\Windows.sdk"
set "PATH=%SWIFTROOT%\Toolchains\6.4.4+Asserts\usr\bin;%SWIFTROOT%\Runtimes\6.4.4\usr\bin;%CD%\shell\src-tauri\helper;%PATH%"
%*
