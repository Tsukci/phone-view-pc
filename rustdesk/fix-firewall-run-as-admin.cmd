@echo off
setlocal
set LOG=D:\Tools\RustDesk\firewall-fix-cmd.log
net session >nul 2>nul
if errorlevel 1 (
  echo [%date% %time%] not elevated, requesting UAC >> "%LOG%"
  powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
  exit /b
)
echo [%date% %time%] elevated OK >> "%LOG%"
netsh advfirewall firewall set rule name="rustdesk.exe" new profile=any enable=yes action=allow >> "%LOG%" 2>&1
netsh advfirewall firewall add rule name="RustDesk-LAN-21118-TCP" dir=in action=allow protocol=TCP localport=21118 profile=any >> "%LOG%" 2>&1
netsh advfirewall firewall add rule name="RustDesk-LAN-21118-UDP" dir=in action=allow protocol=UDP localport=21118 profile=any >> "%LOG%" 2>&1
netsh advfirewall firewall show rule name="rustdesk.exe" >> "%LOG%" 2>&1
netsh advfirewall firewall show rule name="RustDesk-LAN-21118-TCP" >> "%LOG%" 2>&1
netsh advfirewall firewall show rule name="RustDesk-LAN-21118-UDP" >> "%LOG%" 2>&1
echo [%date% %time%] DONE >> "%LOG%"
exit /b
