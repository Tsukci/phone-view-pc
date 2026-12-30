$ErrorActionPreference = 'Stop'
# 注意：此脚本配合「打了 phone_view 有状态补丁」的 WinControlBar.Hook.dll（见 patch-phone-view-stateful.md）使用。
# 磁贴是真正的开关：开=蓝色（RustDesk 服务端在监听 21118），关=灰色；点击走 D:\Tools\RustDesk\phone-view-toggle.ps1。
$cfgPath = Join-Path $env:LOCALAPPDATA 'WinControlBar\config.json'
if (-not (Test-Path $cfgPath)) { throw "config not found: $cfgPath" }

$json = Get-Content $cfgPath -Raw -Encoding UTF8
$cfg = $json | ConvertFrom-Json

# 移除同名旧项（避免重复）
$cfg.customActions = @($cfg.customActions | Where-Object { $_.id -ne 'phone_view' })

$item = [ordered]@{
    id               = 'phone_view'
    title            = '手机看电脑'
    glyph            = [string][char]0xE7F4
    iconDarkPath     = ''
    iconLightPath    = ''
    actionType       = 'builtin'
    target           = 'phone_view'
    placement        = 'tile'
    folderId         = ''
    folderActionType = ''
    folderActionTitle= ''
    webhookMethod    = 'POST'
    webhookHeaders   = ''
    webhookBody      = ''
    monitorSpeed     = 'medium'
    closeBeforeExecute = $false
    runAsAdmin       = $false
    enabled          = $true
}

$list = New-Object System.Collections.ArrayList
foreach ($a in $cfg.customActions) { [void]$list.Add($a) }
[void]$list.Add([pscustomobject]$item)
$cfg.customActions = @($list.ToArray())

# 把自定义磁贴排到最前面（custom:<id> 语法）
$cfg.tileOrder = @('custom:phone_view')
if ($cfg.maxVisibleRows -lt 3) { $cfg.maxVisibleRows = 3 }

$out = $cfg | ConvertTo-Json -Depth 12
$tmp = $cfgPath + '.tmp'
[System.IO.File]::WriteAllText($tmp, $out, (New-Object System.Text.UTF8Encoding($false)))
Move-Item -Path $tmp -Destination $cfgPath -Force

# 登录自启动（D 盘副本，里面是打过补丁的 Hook DLL）
$runKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$appExe = 'D:\Tools\WinControlBar\app\WinControlBar.exe'
if (-not (Test-Path $appExe)) { $appExe = 'C:\Program Files\WinControlBar\WinControlBar.exe' }
Set-ItemProperty -Path $runKey -Name 'WinControlBar' -Value ('"' + $appExe + '" --background')

# 校验
$check = Get-Content $cfgPath -Raw -Encoding UTF8 | ConvertFrom-Json
"customActions count = $($check.customActions.Count)"
$hit = $check.customActions | Where-Object { $_.id -eq 'phone_view' }
"phone_view = $($hit.title) | $($hit.actionType) | $($hit.target) | placement=$($hit.placement) | enabled=$($hit.enabled)"
"tileOrder = $($check.tileOrder -join ',')"
"autostart = $((Get-ItemProperty $runKey).WinControlBar)"
