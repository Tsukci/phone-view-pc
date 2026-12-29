@echo off
set RUST_LOG=error
timeout /t 3 /nobreak >nul
start "" /min "D:\Tools\RustDesk\rustdesk-1.5.4-x86_64.exe" --cm
