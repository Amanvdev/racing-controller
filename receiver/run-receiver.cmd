@echo off
rem Starts the receiver. The .NET 8 runtime was installed per user in %USERPROFILE%\.dotnet,
rem so the exe cannot find it unless DOTNET_ROOT points there.
set "DOTNET_ROOT=%USERPROFILE%\.dotnet"
start "" "%~dp0src\RacingReceiver\bin\Release\net8.0-windows\RacingReceiver.exe"
