$desk = [Environment]::GetFolderPath('Desktop')
$lnkPath = Join-Path $desk '手机看电脑.lnk'
$ws = New-Object -ComObject WScript.Shell
$s = $ws.CreateShortcut($lnkPath)
$s.TargetPath = 'D:\Tools\RustDesk\start-phone-view.cmd'
$s.WorkingDirectory = 'D:\Tools\RustDesk'
$s.IconLocation = (Join-Path $env:LOCALAPPDATA 'RustDesk\rustdesk.exe') + ',0'
$s.Description = '一键开启手机看电脑（热点+RustDesk+防火墙自检）'
$s.WindowStyle = 1
$s.Save()
"lnk exists: " + (Test-Path $lnkPath) | Out-File 'D:\Tools\RustDesk\shortcut.log' -Encoding utf8
Get-ChildItem $desk -Filter '*.lnk' | Select-Object -ExpandProperty Name | Out-File 'D:\Tools\RustDesk\shortcut.log' -Append -Encoding utf8
