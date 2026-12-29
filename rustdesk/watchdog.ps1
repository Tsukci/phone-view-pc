$ErrorActionPreference = 'SilentlyContinue'
$exe = 'D:\Tools\RustDesk\rustdesk-1.5.4-x86_64.exe'
$env:RUST_LOG = 'info'

function Get-ListenerPid {
    $c = Get-NetTCPConnection -LocalPort 21118 -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($c) { return [int]$c.OwningProcess }
    return 0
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
            $op = $mgr.StartTetheringAsync()
            Wait-Op $op 10000
            return
        }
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
        $srvPid = Get-ListenerPid
        if ($srvPid -eq 0) {
            # Server missing: clean restart. CM is started on demand by the server when a peer connects.
            Get-Process -Name 'rustdesk' -ErrorAction SilentlyContinue | ForEach-Object { try { $_.Kill() } catch {} }
            Start-Sleep -Seconds 2
            Start-Process -FilePath $exe -ArgumentList '--server' -WindowStyle Hidden
            for ($i = 0; $i -lt 15; $i++) {
                Start-Sleep -Milliseconds 800
                if ((Get-ListenerPid) -ne 0 -and (Test-QueryPipe)) { break }
            }
        }
    } catch {}
    try { Ensure-Hotspot } catch {}
    Start-Sleep -Seconds 4
}
