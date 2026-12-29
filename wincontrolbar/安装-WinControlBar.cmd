@echo off
title Install WinControlBar
echo Installing WinControlBar (click YES on UAC prompt)...
"D:\Tools\WinControlBar\WinControlBar-Setup-x64.exe" /VERYSILENT /SUPPRESSMSGBOXES /NORESTART
echo Installer finished, exit code %errorlevel%
timeout /t 3 >nul
