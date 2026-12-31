param([switch]$NoPause)
# 手机看电脑 - 一键连接（可反复运行，只补齐缺失项，不会打断正在进行的连接）
$ErrorActionPreference = 'SilentlyContinue'
try { $Host.UI.RawUI.WindowTitle = '手机看电脑 - 一键连接' } catch {}

$exe      = 'D:\Tools\RustDesk\rustdesk-1.5.4-x86_64.exe'
$port     = 21118
$phoneIp  = '192.168.137.1'
$password = '<在此填写你的 RustDesk 固定密码>'  # 仅用于窗口提示，请换成自己的密码
$watchdog = 'D:\Tools\RustDesk\watchdog.ps1'
$fixCmd   = 'D:\Tools\RustDesk\fix-firewall-run-as-admin.cmd'

function Line($text, $color = 'Gray') { Write-Host $text -ForegroundColor $color }

Write-Host ''
Line '================================================' 'Cyan'
Line '        手机看电脑  -  一键连接' 'Cyan'
Line '================================================' 'Cyan'
Write-Host ''

# ============ 1. Windows 移动热点 ============
Line '[1/5] 检查并确保移动热点开启...' 'Yellow'
$hotspotOn = $false
$hsIp      = $false
$clients   = -1
$ssid      = ''
try {
    $null = [Windows.Networking.NetworkOperators.NetworkOperatorTetheringManager, Windows.Networking.NetworkOperators, ContentType=WindowsRuntime]
    $null = [Windows.Networking.Connectivity.NetworkInformation, Windows.Networking.Connectivity, ContentType=WindowsRuntime]
    $prof = [Windows.Networking.Connectivity.NetworkInformation]::GetInternetConnectionProfile()
    if ($null -eq $prof) {
        foreach ($p in [Windows.Networking.Connectivity.NetworkInformation]::GetConnectionProfiles()) { if ($null -ne $p) { $prof = $p; break } }
    }
    if ($null -ne $prof) {
        $mgr = [Windows.Networking.NetworkOperators.NetworkOperatorTetheringManager]::CreateFromConnectionProfile($prof)
        $state = "$($mgr.TetheringOperationalState)"
        if ($state -ne 'On') {
            Line '      > 热点当前未开启，正在打开（约 5~10 秒）...' 'Gray'
            $op = $mgr.StartTetheringAsync()
            $n = 0
            while ("$($op.Status)" -eq 'Started' -and $n -lt 40) { Start-Sleep -Milliseconds 300; $n++ }
        }
        for ($i = 0; $i -lt 24; $i++) {
            if (Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -eq '192.168.137.1' }) { $hsIp = $true; break }
            Start-Sleep -Milliseconds 400
        }
        # 状态字符串在启动过程中可能是过渡态（InTransition/BetweenStates）：等它落定再读一次，避免误报“热点没开成”
        for ($i = 0; $i -lt 15; $i++) {
            $state = "$($mgr.TetheringOperationalState)"
            if ($state -eq 'On') { break }
            Start-Sleep -Milliseconds 400
        }
        $hotspotOn = ($state -eq 'On') -or ($hsIp -and $state -ne 'Off')
        $clients = [int]$mgr.ClientCount
        # 读取热点名称
        try {
            $cfg = $mgr.GetCurrentAccessPointConfiguration()
            if ($cfg) { $ssid = "$($cfg.Ssid)" }
        } catch {}
    }
} catch { }

# ============ 2. RustDesk 服务端 ============
Line '[2/5] 检查并确保 RustDesk 服务端运行（监听 21118）...' 'Yellow'
# 端口检测用 IPGlobalProperties.GetActiveTcpListeners()（约 0.06s/次，比 Get-NetTCPConnection 快几十倍）
function Test-PortListen {
    try { return (@([System.Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners() | Where-Object { $_.Port -eq $port }).Count -gt 0) } catch { return $false }
}
function Get-ServerPid {
    $c = Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($c) { return [int]$c.OwningProcess }
    return 0
}
$srvOk = (Test-PortListen)
if (-not $srvOk) {
    Line '      > 服务端未运行，正在启动...' 'Gray'
    $env:RUST_LOG = 'info'
    # 关键：从沙盒/受限环境直接 Start-Process 会让 \\.\pipe\RustDesk\query 带上多余权限（日志报 Rejected untrusted Windows IPC server），
    # 导致连上几秒就断。改为通过计划任务 RustDesk-LAN-Watchdog（非沙盒环境运行）来拉起；看门狗本身会先停再拉起 server。
    $startedByTask = $false
    try { Start-ScheduledTask -TaskName 'RustDesk-LAN-Watchdog' -ErrorAction Stop; $startedByTask = $true } catch {}
    if (-not $startedByTask) { Start-Process -FilePath $exe -ArgumentList '--server' -WindowStyle Hidden }
    for ($i = 0; $i -lt 60; $i++) {
        Start-Sleep -Milliseconds 300
        if (Test-PortListen) { break }
    }
    $srvOk = (Test-PortListen)
}
$srvPid = $(if ($srvOk) { Get-ServerPid } else { 0 })
$pipeOk = $false
try { $pipeOk = ([System.IO.Directory]::GetFiles('\\.\pipe\') -contains '\\.\pipe\RustDesk\query') } catch {}

# ============ 3. 后台守护（看门狗） ============
Line '[3/5] 检查后台守护（断线自恢复 / 热点保活）...' 'Yellow'
function Get-Watchdog {
    Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like '*watchdog.ps1*' } | Select-Object -First 1
}
$wd = Get-Watchdog
if (-not $wd) {
    Line '      > 守护未运行，正在启动...' 'Gray'
    try { Start-ScheduledTask -TaskName 'RustDesk-LAN-Watchdog' -ErrorAction Stop } catch {
        # 兜底也不直接拉起 powershell（会闪黑框）：优先用 pythonw + watchdog_runner.py（无窗口）；都没有才退回隐藏窗口
        $runner = 'D:\Tools\RustDesk\watchdog_runner.py'
        $pyw = 'D:\miniconda\pythonw.exe'
        if ((Test-Path $runner) -and (Test-Path $pyw)) { Start-Process -FilePath $pyw -ArgumentList "`"$runner`"" -WindowStyle Hidden }
        else { Start-Process -FilePath 'powershell.exe' -ArgumentList '-NoProfile', '-WindowStyle', 'Hidden', '-ExecutionPolicy', 'Bypass', '-File', $watchdog -WindowStyle Hidden }
    }
    Start-Sleep -Milliseconds 1200
    $wd = Get-Watchdog
}
$wdOk = ($null -ne $wd)

# ============ 4. 防火墙规则 ============
Line '[4/5] 检查防火墙放行规则（21118 端口 / rustdesk 程序）...' 'Yellow'
function Test-Fw {
    # 一次查询替代三次（每次 Get-NetFirewallRule 约 3 秒），再在内存里分类
    $all = @(Get-NetFirewallRule -DisplayName 'RustDesk*' -ErrorAction SilentlyContinue)
    $a = @($all | Where-Object { $_.DisplayName -eq 'rustdesk.exe' -and $_.Direction -eq 'Inbound' -and $_.Action -eq 'Allow' -and $_.Enabled -eq 'True' -and "$($_.Profile)" -eq 'Any' })
    $t = @($all | Where-Object { $_.DisplayName -eq 'RustDesk-LAN-21118-TCP' -and $_.Action -eq 'Allow' -and $_.Enabled -eq 'True' -and "$($_.Profile)" -eq 'Any' })
    $u = @($all | Where-Object { $_.DisplayName -eq 'RustDesk-LAN-21118-UDP' -and $_.Action -eq 'Allow' -and $_.Enabled -eq 'True' -and "$($_.Profile)" -eq 'Any' })
    return ($a.Count -ge 2 -and $t.Count -ge 1 -and $u.Count -ge 1)
}
$fwOk = Test-Fw
if (-not $fwOk) {
    Line '      > 规则不完整，正在请求管理员权限修复（会弹 UAC 确认框，请点「是」）...' 'Gray'
    try { Start-Process -FilePath 'cmd.exe' -ArgumentList '/c', $fixCmd -Verb RunAs -Wait -WindowStyle Hidden } catch {}
    Start-Sleep -Milliseconds 600
    $fwOk = Test-Fw
}

# ============ 5. 汇总 ============
Write-Host ''
Line '---------------- 检查结果 ----------------' 'Cyan'
function Status($label, $ok, $detail, $warnOnly = $false) {
    if ($ok) { $tag = '[正常]'; $color = 'Green' }
    elseif ($warnOnly) { $tag = '[提示]'; $color = 'Yellow' }
    else { $tag = '[问题]'; $color = 'Red' }
    $s = " $tag  $label"
    if ($detail) { $s += "：$detail" }
    Line $s $color
}
Status 'Windows 移动热点' $hotspotOn $(if ($hotspotOn) { '已开启' + $(if ($ssid) { '，名称：' + $ssid } else { '' }) } else { "未确认开启（当前状态 $state）" })
Status '热点网关地址' $hsIp $(if ($hsIp) { $phoneIp } else { '未获取到 192.168.137.1' })
Status '手机是否已连热点' ($clients -gt 0) $(if ($clients -ge 0) { if ($clients -gt 0) { "$clients 台设备在线" } else { '暂无设备（iPhone 需连接电脑热点）' } } else { '未知' }) $true
Status 'RustDesk 服务端' $srvOk $(if ($srvOk) { "运行中 (PID $srvPid)，监听 $port 端口" } else { '未能在 20 秒内启动' })
Status '后台守护' $wdOk $(if ($wdOk) { '运行中，掉线会自动拉起' } else { '未运行（不影响本次连接，仅失去自动恢复）' }) $true
Status '防火墙放行规则' $fwOk $(if ($fwOk) { '21118 端口对全部网络类型放行' } else { '未就绪，请右键管理员运行 fix-firewall-run-as-admin.cmd' })

$allOk = ($hotspotOn -and $hsIp -and $srvOk -and $fwOk)
Write-Host ''
if ($allOk) {
    Line '================ 一切就绪 ================' 'Green'
    Line '  iPhone 操作步骤：' 'White'
    Line ('  1. 连接 Wi-Fi：' + $(if ($ssid) { $ssid } else { '（电脑的移动热点，即热点设置里显示的名称）' })) 'White'
    Line  '  2. 打开 RustDesk App（连不上就先把 App 从后台划掉重开）' 'White'
    Line  '  3. 地址填：192.168.137.1' 'White'
    Line  '  4. 密码：' 'White'
    Line ('     ' + $password) 'Cyan'
    Line  '  5. 点连接即可' 'White'
    Write-Host ''
    Line ' 小贴士：手机如果连不上，先确认手机连的是上面那个热点 Wi-Fi；' 'DarkGray'
    Line '        本窗口可以关掉，不影响连接；以后每次电脑重启后按一下这个按钮即可。' 'DarkGray'
} else {
    Line '================ 还有问题，未全部就绪 ================' 'Red'
    if (-not $hotspotOn) { Line ' · 热点没开成：确认电脑的 Wi-Fi 已连上校园网，再按一次按钮。' 'Red' }
    if ($hotspotOn -and -not $hsIp) { Line ' · 热点开了但网关地址没出现：等几秒再按一次按钮。' 'Red' }
    if (-not $srvOk) { Line ' · RustDesk 服务端没起来：再按一次按钮；仍不行时关掉残留的 rustdesk 窗口重试。' 'Red' }
    if (-not $fwOk) { Line ' · 防火墙规则不全：右键 fix-firewall-run-as-admin.cmd → 以管理员身份运行，完成后回来再按按钮。' 'Red' }
}
Write-Host ''
if (-not $NoPause) { Read-Host '按回车键关闭此窗口（不影响后台运行）' | Out-Null }
