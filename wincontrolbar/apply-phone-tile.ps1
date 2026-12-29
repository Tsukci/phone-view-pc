$ErrorActionPreference = 'Stop'
$cfgPath = Join-Path $env:LOCALAPPDATA 'WinControlBar\config.json'
if (-not (Test-Path $cfgPath)) { throw "config not found: $cfgPath" }

$json = Get-Content $cfgPath -Raw -Encoding UTF8
$cfg = $json | ConvertFrom-Json

# 移除同名旧项（避免重复）
$cfg.customActions = @($cfg.customActions | Where-Object { $_.id -ne 'phone_view' })

$item = [ordered]@{
    id               = 'phone_view'
    title            = '手机看电脑'
    glyph            = [string][char]0xE717
    iconDarkPath     = ''
    iconLightPath    = ''
    actionType       = 'exe'
    target           = 'D:\Tools\RustDesk\start-phone-view.cmd'
    placement        = 'tile'
    folderId         = ''
    folderActionType = ''
    folderActionTitle= ''
    webhookMethod    = 'POST'
    webhookHeaders   = ''
    webhookBody      = ''
    monitorSpeed     = 'medium'
    closeBeforeExecute = $true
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

# 登录自启动
$runKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
Set-ItemProperty -Path $runKey -Name 'WinControlBar' -Value '"C:\Program Files\WinControlBar\WinControlBar.exe" --background'

# 校验
$check = Get-Content $cfgPath -Raw -Encoding UTF8 | ConvertFrom-Json
"customActions count = $($check.customActions.Count)"
$hit = $check.customActions | Where-Object { $_.id -eq 'phone_view' }
"phone_view = $($hit.title) | $($hit.actionType) | $($hit.target) | placement=$($hit.placement) | enabled=$($hit.enabled)"
"tileOrder = $($check.tileOrder -join ',')"
"autostart = $((Get-ItemProperty $runKey).WinControlBar)"
