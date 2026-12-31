# WinControlBar 守护：确保打过 phone_view 补丁的 WinControlBar 副本在运行（不在就拉起）
# 说明：如果手动托盘退出 WinControlBar，最多 2 分钟会被本守护重新拉起；
#       想彻底关掉按钮，先执行 Disable-ScheduledTask -TaskName 'WinControlBar-KeepAlive' 再退出 WinControlBar。
$app = 'D:\Tools\WinControlBar\app\WinControlBar.exe'
$log = 'D:\Tools\WinControlBar\keepalive.log'
try {
    $p = Get-Process -Name 'WinControlBar' -ErrorAction SilentlyContinue
    if (-not $p -and (Test-Path $app)) {
        Start-Process -FilePath $app -ArgumentList '--background'
        $ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
        Add-Content -Path $log -Value "$ts restarted WinControlBar (--background)" -Encoding utf8
    }
} catch {}
