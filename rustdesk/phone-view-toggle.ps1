param([ValidateSet('on','off')][string]$Action = 'on')
# 手机看电脑 - 快捷设置磁贴开关（由 WinControlBar Hook 调用）
# 开(on)：确保热点、RustDesk 服务端、看门狗、防火墙就绪（复用一键脚本，静默）
# 关(off)：停止看门狗与所有 rustdesk 进程（保留热点，手机上网不受影响）
# 命名互斥量把脚本串行化：快速连点时后一个等前一个跑完再执行，避免 on/off 互相打架
$ErrorActionPreference = 'SilentlyContinue'
$log = 'D:\Tools\RustDesk\phone-view-toggle.log'
function Log($m) {
    try { ("{0} [{1}] {2}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Action, $m) | Out-File -FilePath $log -Append -Encoding utf8 } catch {}
}

Log ("requested (pid=" + $PID + ")")
$mutex = New-Object System.Threading.Mutex($false, 'Local\PhoneViewToggle')
$held = $false
try { $held = $mutex.WaitOne(45000) } catch { Log ("mutex error: " + $_.Exception.Message) }
if (-not $held) { Log 'previous toggle still running after 45s, skipped'; exit 0 }
try {
    if ($Action -eq 'on') {
        try { & 'D:\Tools\RustDesk\start-phone-view.ps1' -NoPause } catch { Log ("start error: " + $_.Exception.Message) }
        Log 'ON finished'
    } else {
        # 1) 停看门狗（先停计划任务，再清掉残留的 watchdog.ps1 进程）
        try { Stop-ScheduledTask -TaskName 'RustDesk-LAN-Watchdog' -ErrorAction Stop } catch { Log ("Stop-ScheduledTask: " + $_.Exception.Message) }
        Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like '*watchdog.ps1*' } | ForEach-Object {
            $wpid = $_.ProcessId
            try { Stop-Process -Id $wpid -Force -ErrorAction Stop; Log ("watchdog stopped pid=" + $wpid) } catch { Log ("stop watchdog failed pid=$wpid : " + $_.Exception.Message) }
        }
        Start-Sleep -Milliseconds 300
        # 2) 停 rustdesk 进程（服务端 / 托盘 / 连接管理器）
        for ($i = 0; $i -lt 3; $i++) {
            $procs = @(Get-Process -Name 'rustdesk' -ErrorAction SilentlyContinue)
            if ($procs.Count -eq 0) { break }
            foreach ($p in $procs) {
                try { $p.Kill(); Log ("rustdesk stopped pid=" + $p.Id) } catch {}
            }
            Start-Sleep -Milliseconds 700
        }
        Log 'OFF finished'
    }
} finally {
    try { $mutex.ReleaseMutex() } catch {}
    try { $mutex.Dispose() } catch {}
}
exit 0
