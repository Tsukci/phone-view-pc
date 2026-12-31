# RustDesk 纯局域网 使用说明（iPhone 看/控电脑）

创建：2026-12-29 · 更新：2026-12-31 16:00（端口/防火墙查询提速，开启 15~25s→约 10~13s；修“热点正在开启中”被误报成未开启的问题）· 公开版：已移除个人连接密码、热点名与校园网 IP

## 连接信息

| 项目 | 值 |
|---|---|
| 连接地址 | **`192.168.137.1`**（电脑开移动热点后的热点网卡地址；手机连上电脑热点后用这个） |
| 端口 | 21118（IP 直连，App 会自动带上） |
| 密码 | 你自行设置的 RustDesk 固定密码（`<你的密码>`） |
| 备用地址 | 校园网 WLAN 地址（因校园网客户端隔离手机连不上，略） |

## iPhone 怎么连

1. App Store 安装 **RustDesk**（官方，开发者 Purslane Limited，免费，iOS 端只能当控制端，不会被别人远控）
2. **手机先连电脑的移动热点**（电脑：设置 → 网络和 Internet → 移动热点 → 开；名称/密码在热点页里看）
3. 打开 RustDesk，顶部输入框直接填 **`192.168.137.1`**，点连接
4. 输入你设置的 RustDesk 固定密码
5. 连上后可触控操作；建议**不要勾选记住密码**

前提：电脑开着并已登录桌面；手机与电脑在同一热点网络内。

## 这台电脑做了什么设置

- 程序位置：`D:\Tools\RustDesk\rustdesk-1.5.4-x86_64.exe`（便携版，未装进 C 盘；1.5.5 的连接管理器在本机有兼容问题，已降到 1.5.4）
- 纯局域网模式：`%APPDATA%\RustDesk\config\RustDesk2.toml` 的 `[options]`
  - `direct-server = 'Y'`、`direct-access-port = '21118'`（开启 IP 直连）
  - `custom-rendezvous-server = '10.255.255.1'`（ID 服务器指向不可达私网地址 → 不连 RustDesk 官方服务器）
  - `whitelist = '192.168.0.0/16,10.0.0.0/8,172.16.0.0/12,127.0.0.1'`（只允许私有网段 IP 连入）
  - `approve-mode = 'password'`（凭密码接受，无需在电脑上点同意）
- 固定密码：`%APPDATA%\RustDesk\config\RustDesk.toml`（加密存储，非明文）
- 防火墙：Windows 防火墙入站放行已改为**全部网络类型（域/专用/公用）**：`rustdesk.exe` 程序规则（TCP/UDP）+ 显式端口规则 `RustDesk-LAN-21118-TCP` / `-UDP`（TCP/UDP 21118）。⚠ 2026-12-30 凌晨的坑：原来只对“公用”放行，手机热点网卡被系统当成未识别/非公用网络时包全被丢，手机与电脑在同一热点下也连不上（电脑 ping 手机通、Safari 打不开、服务端日志连 SYN 都看不到）。修复脚本：`D:\Tools\RustDesk\fix-firewall-run-as-admin.cmd`（双击→UAC 点是，记录写 `firewall-fix-cmd.log`）
- **进程模型（关键）**：
  - 常驻进程只有 `rustdesk-1.5.4-x86_64.exe --server`（监听 21118 的被控端），由计划任务看门狗保证它在跑
  - `rustdesk-1.5.4-x86_64.exe --cm`（连接管理器）**不需要常驻**：手机每次发起连接时，server 会自动拉起它；无会话时它十几秒就自己退出（正常）
  - 之前的坑：在沙箱环境里手动启动的 server，其 IPC 管道被多写了一条权限，导致连接管理器校验“不可信”而退出 → 连上 7 秒必被断。现已让 server 由计划任务（不受沙箱影响）启动，管道权限正常
- 登录自启：**计划任务** `RustDesk-LAN-Watchdog`（登录触发，运行 `powershell -File D:\Tools\RustDesk\watchdog.ps1`，循环检查 21118 监听，掉线就重拉 server；并顺带保活 Windows 移动热点：热点被关会重新打开，热点在但 192.168.137.1 丢失会重启热点）
- 原来的 Run 键自启（RustDeskLANSrv / RustDeskLANCm）已删除，避免和看门狗抢启动
- 电源：接通电源时从不睡眠（原本已是此设置）

## 一键按钮（推荐日常用法）

- 桌面 → **「手机看电脑」**（`D:\Desktop\手机看电脑.lnk`），双击即可。它调用 `D:\Tools\RustDesk\start-phone-view.cmd` → `start-phone-view.ps1`
- 每次运行只补齐缺失项（**不会打断正在进行的连接**，可反复按）：① 移动热点没开就打开、等 192.168.137.1 出现 ② RustDesk 服务端没监听 21118 就拉起 ③ 后台守护（watchdog.ps1）没跑就拉起 ④ 防火墙规则不全就弹 UAC 自动修复 ⑤ 打印检查结果（热点名/SSID、在线设备数、服务端 PID、守护状态、防火墙）+ iPhone 操作步骤与密码
- 窗口里的检查结果六项全「正常」= 手机连你电脑的热点 Wi-Fi（名称见热点页）后，App 里填 `192.168.137.1` + 你设置的密码即可连接；按回车关闭窗口不影响后台
- 依赖已存在：热点配置、`RustDesk.*.toml` 配置、计划任务 `RustDesk-LAN-Watchdog`、防火墙规则（前两者在 2026-12-29/30 已配好）

## 快捷设置里的开关（2026-12-30 改版）
- 位置：Win11 快捷设置面板（任务栏右下角 Wi-Fi/音量处点开，或按 Win+A）第一格 **「手机看电脑」**，图标是显示器简笔画（Segoe Fluent `\uE7F4`），风格与旁边 WLAN/蓝牙一致
- **它是一个真正的开关**：
  - **蓝色** = 已开启：RustDesk 服务端正在监听 21118（手机上能连）
  - **深灰** = 已关闭：服务端与看门狗都已停止（手机连不上）
  - **点一下**：开着→关（停看门狗 + 结束所有 rustdesk.exe，**保留移动热点**，手机上网不受影响，约 2~3 秒完成）；关着→开（等效一键脚本：热点 + 服务端 + 看门狗 + 防火墙自检，静默执行，约 10~13 秒就绪）
  - **点击反馈**：点完快捷设置面板**保持打开**，磁贴颜色立刻切换（不用再点开面板看）；开=蓝是“预期状态”，后台脚本通常 5 秒左右把 21118 真正拉起来，之后蓝色保持；若脚本失败/超时（约 40 秒仍没到预期），会自动回到真实状态并允许重试
  - **连续快速点击**：上一次切换还没落到端口状态上时（比如刚点“关”后 1~2 秒内又点一下），第二次点击会被**忽略**，磁贴保持当前切换方向，不会反着执行；等它稳定后再点即可。脚本侧另有命名互斥量串行化，避免 on/off 两个脚本互相打架
- 实现方式（改了开源工具 WinControlBar 的 Hook，属于本地补丁）：
  - 官方版 WinControlBar 只给 `keep_awake / mute_mic / system_proxy` 三个内置动作做“开启变蓝”的状态，自定义磁贴只能是静态图标。这里基于官方 24H2 源码（v11.26300.2612.2809）给 Hook 加了第四个有状态动作 **`phone_view`**：状态 = 本机 TCP 21118 是否有监听；点击 → 调 `D:\Tools\RustDesk\phone-view-toggle.ps1 -Action on|off`
  - 补丁后的应用副本在 **`D:\Tools\WinControlBar\app\`**（原 `C:\Program Files\WinControlBar` 保持官方原样未动；钩子 DLL 从程序目录加载，所以副本里换成了自己编译的 `WinControlBar.Hook.dll`）；HKCU Run 已指向 `"D:\Tools\WinControlBar\app\WinControlBar.exe" --background`
  - 补丁源码与编译方法：`D:\Tools\WinControlBar\src\`（`hook_tap.cpp` 已改，`build_orig.bat` 直接调 cl 编译，不需要 VsDevCmd）；应用更新的官方版本时，只需把新版 `WinControlBar.exe` 等拷到 app 目录并保留自编译的 Hook DLL，或按补丁重新编译
  - 配置：`%LOCALAPPDATA%\WinControlBar\config.json` 里 `id=phone_view`：`actionType=builtin`、`target=phone_view`、`glyph=\uE7F4`，`tileOrder=["custom:phone_view"]` 置顶；改配置脚本 `D:\Tools\WinControlBar\apply-phone-tile.ps1`（备份在 `D:\Tools\WinControlBar\backup\`）
  - 开关日志：`D:\Tools\RustDesk\phone-view-toggle.log`；Hook 日志：`%LOCALAPPDATA%\WinControlBar\hook.log`（含 `phone_view toggle requested/launched`、`ignored (in flight)`）
- 关闭/卸载：托盘退出 WinControlBar 即恢复系统原装快捷设置；不需要时用官方卸载 `C:\Program Files\WinControlBar\unins000.exe`（副本目录 `D:\Tools\WinControlBar\app` 可整体删除，并把 HKCU Run 的 WinControlBar 项删掉或改回）
- 注意：桌面 `手机看电脑.lnk` 仍是“只补齐不打断”的一键脚本（开了再按也无害）；只有快捷设置里的磁贴是开关（点它就切换开/关）

- **PowerShell 黑框一直弹（2026-12-31 修复）**：守护与看门狗计划任务原来直接以 `powershell.exe` 运行，计划任务每 2 分钟触发一次就会闪一次控制台黑框（`-WindowStyle Hidden` 只负责事后隐藏），用户关掉黑框还会把看门狗杀掉（退出码 `0xC000013A`）。现已把两个任务的执行程序改为 **`D:\miniconda\pythonw.exe`**（GUI 子系统，永不分配控制台窗口）：`WinControlBar-KeepAlive` → `keepalive.py`（无窗口检查并拉起 WinControlBar）；`RustDesk-LAN-Watchdog` → `watchdog_runner.py`（无窗口拉起 `watchdog.ps1`，Job Object 绑定生命周期保证停任务即停看门狗 + 互斥量防重复实例）。已用窗口监视器实测连续触发全程 0 弹窗

## 开关 / 维护

- 临时关闭：任务管理器结束所有 `rustdesk.exe` 进程即可（看门狗会在 ~20 秒内自动重新拉起 server；要彻底停用先禁用计划任务）
- 永久关闭：管理员 PowerShell 执行 `Disable-ScheduledTask -TaskName 'RustDesk-LAN-Watchdog'`，再结束全部 `rustdesk.exe` 进程
- 手动启动（模拟登录自启）：`Start-ScheduledTask -TaskName 'RustDesk-LAN-Watchdog'`
- 日志：`%APPDATA%\RustDesk\log\server\` 与 `...\log\cm\`（已用 RUST_LOG=error 压低）
- 连接期间桌面上会出现一个标题为 `<数字ID> - RustDesk` 的窗口（本次会话的连接管理器）；不用管它，关掉也只是断当前会话——下次手机重连时 server 会自动再拉起一个新的，不会像以前那样“一直转圈”

## 常见问题

- **连不上 / 一直转圈**：先双击桌面「手机看电脑」看六项检查哪里不对。另注意 iPhone 端老三样：① 手机连的必须是电脑热点 Wi-Fi（断过就重连）② RustDesk App 从后台**彻底划掉重开** ③ iOS「设置 → 隐私与安全性 → 本地网络」里 RustDesk 开关必须是开的（Safari 不需要该权限，App 需要；权限被关时点连接会秒报错、服务端日志毫无记录）
- **手机点连接秒报错「请稍后再试」**：看服务端日志 `%APPDATA%\RustDesk\log\server\rustdesk_rCURRENT.log` 有没有 `direct access from [::ffff:192.168.137.x]`；没有 = 包没到电脑（先按按钮查防火墙/热点），有 = 到了之后握手失败（重启 App 再试）
- **仍不行**：管理员 PowerShell 里 `Start-ScheduledTask -TaskName 'RustDesk-LAN-Watchdog'`，等 15 秒再连
- **校园网 CAU 2 下直连不通**：校园网启用了客户端隔离，同 WiFi 设备互访被拦，不是 RustDesk 问题 → 用电脑移动热点方案
- 电脑睡眠/合盖/重启未登录 → 都连不上；重新登录桌面即恢复
