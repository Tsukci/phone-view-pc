$ErrorActionPreference = 'Continue'
$out = 'D:\Tools\RustDesk\firewall-fix.log'
"=== $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') ===" | Out-File $out -Encoding utf8

# 1) make existing rustdesk.exe allow rules apply to all profiles
Get-NetFirewallRule -DisplayName 'rustdesk.exe' -ErrorAction SilentlyContinue | ForEach-Object {
    try {
        Set-NetFirewallRule -Name $_.Name -Profile Any -Enabled True -Action Allow -ErrorAction Stop
        "updated $($_.Name) ($($_.Direction)) -> Profile Any" | Out-File $out -Append -Encoding utf8
    } catch { "ERR update $($_.Name): $_" | Out-File $out -Append -Encoding utf8 }
}

# 2) explicit port rules for 21118 on all profiles
$rules = @(
    @{ n = 'RustDesk-LAN-21118-TCP'; p = 'TCP' },
    @{ n = 'RustDesk-LAN-21118-UDP'; p = 'UDP' }
)
foreach ($r in $rules) {
    try {
        $ex = Get-NetFirewallRule -DisplayName $r.n -ErrorAction SilentlyContinue
        if ($ex) {
            Set-NetFirewallRule -Name $ex.Name -Enabled True -Action Allow -Profile Any -ErrorAction Stop | Out-Null
            "re-enabled $($r.n)" | Out-File $out -Append -Encoding utf8
        } else {
            New-NetFirewallRule -DisplayName $r.n -Direction Inbound -Action Allow -Protocol $r.p -LocalPort 21118 -Profile Any -ErrorAction Stop | Out-Null
            "created $($r.n)" | Out-File $out -Append -Encoding utf8
        }
    } catch { "ERR $($r.n): $_" | Out-File $out -Append -Encoding utf8 }
}

# 3) diagnostics: current profile of hotspot adapter + firewall state
try {
    Get-NetConnectionProfile -ErrorAction SilentlyContinue | ForEach-Object {
        "connprofile: alias='$($_.InterfaceAlias)' name='$($_.Name)' category=$($_.NetworkCategory)" | Out-File $out -Append -Encoding utf8
    }
} catch { "ERR connprofile: $_" | Out-File $out -Append -Encoding utf8 }
try {
    $hc = Get-NetAdapter -InterfaceIndex 11 -ErrorAction Stop | Get-NetConnectionProfile -ErrorAction Stop
    "hotspot(if11) category: $($hc.NetworkCategory) / $($hc.Name)" | Out-File $out -Append -Encoding utf8
} catch { "ERR hotspot category: $_" | Out-File $out -Append -Encoding utf8 }

netsh advfirewall show allprofiles | Out-File $out -Append -Encoding utf8
"RULE-SUMMARY:" | Out-File $out -Append -Encoding utf8
Get-NetFirewallRule -DisplayName '*rustdesk*','RustDesk-LAN-21118*' -ErrorAction SilentlyContinue | ForEach-Object {
    "$($_.DisplayName) | dir=$($_.Direction) | action=$($_.Action) | enabled=$($_.Enabled) | profile=$($_.Profile)" | Out-File $out -Append -Encoding utf8
}
"DONE" | Out-File $out -Append -Encoding utf8
