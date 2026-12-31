$ErrorActionPreference = 'SilentlyContinue'
$exe = 'D:\Tools\RustDesk\rustdesk-1.5.4-x86_64.exe'
$env:RUST_LOG = 'info'

function Test-Listener {
    try { return (@([System.Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners() | Where-Object { $_.Port -eq 21118 }).Count -gt 0) } catch { return $false }
}

function Test-QueryPipe {
    try { return ([System.IO.Directory]::GetFiles('\\.\pipe\') -contains '\\.\pipe\RustDesk\query') } catch { return $false }
}

function Wait-Op($op, $ms) {
    $n = 0
    while ($op -and "$($op.Status)" -eq 'Started' -and $n -lt ($ms / 300)) { Start-Sleep -Milliseconds 300; $n++ }
}

$ipMissingCount = 0
$hotspotFailCount = 0

function Ensure-Hotspot {
    # Keep Windows mobile hotspot (192.168.137.1) enabled and healthy
    try {
        $null = [Windows.Networking.NetworkOperators.NetworkOperatorTetheringManager, Windows.Networking.NetworkOperators, ContentType=WindowsRuntime]
        $null = [Windows.Networking.Connectivity.NetworkInformation, Windows.Networking.Connectivity, ContentType=WindowsRuntime]
        $prof = [Windows.Networking.Connectivity.NetworkInformation]::GetInternetConnectionProfile()
        if ($null -eq $prof) { return }
        $mgr = [Windows.Networking.NetworkOperators.NetworkOperatorTetheringManager]::CreateFromConnectionProfile($prof)
        $state = "$($mgr.TetheringOperationalState)"
        if ($state -ne 'On') {
            # 只在明确 Off 时才去拉热点；InTransition/BetweenStates 等过渡态一律不干预，避免打断正在切换的热点
            if ($state -ne 'Off') { return }
            $op = $mgr.StartTetheringAsync()
            Wait-Op $op 10000
            return
        }
        # 频段固定 2.4GHz：校园网常在 5GHz DFS 信道(52-64/100-140)，Auto 会跟随过去导致 iPhone“无法加入”
        try {
            $cfg = $mgr.GetCurrentAccessPointConfiguration()
            $bandType = $cfg.Band.GetType()
            $wantBand = [Enum]::Parse($bandType, 'TwoPointFourGigahertz')
            if ($cfg.Band -ne $wantBand) {
                $cfg.Band = $wantBand
                $null = $mgr.ConfigureAccessPointAsync($cfg)
            }
        } catch {}
        $ip = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -eq '192.168.137.1' }
        if (-not $ip) {
            $script:ipMissingCount++
            if ($script:ipMissingCount -ge 2) {
                $script:ipMissingCount = 0
                $null = $mgr.StopTetheringAsync()
                Start-Sleep -Seconds 3
                $op = $mgr.StartTetheringAsync()
                Wait-Op $op 10000
            }
        } else {
            $script:ipMissingCount = 0
        }
    } catch {}
}

while ($true) {
    try {
        $listening = Test-Listener
        if (-not $listening) {
            # Server missing: clean restart. CM is started on demand by the server when a peer connects.
            Get-Process -Name 'rustdesk' -ErrorAction SilentlyContinue | ForEach-Object { try { $_.Kill() } catch {} }
            Start-Sleep -Seconds 2
            Start-Process -FilePath $exe -ArgumentList '--server' -WindowStyle Hidden
            for ($i = 0; $i -lt 15; $i++) {
                Start-Sleep -Milliseconds 800
                if ((Test-Listener) -and (Test-QueryPipe)) { break }
            }
        }
    } catch {}
    try { Ensure-Hotspot } catch {}
    Start-Sleep -Seconds 4
}
