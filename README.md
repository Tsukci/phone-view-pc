# phone-view-pc

在 iPhone 上用 RustDesk **纯局域网** 查看 / 控制这台 Windows 电脑的一整套配置与脚本（开源分享，可复用到你自己的电脑）。

> 公开仓库：连接密码、热点名称、本机用户名等个人信息已从最新代码与文档中移除，使用前请填入你自己的 RustDesk 固定密码 / 热点名。

## 为什么不是直接连 Wi-Fi

- 校园网有 **客户端隔离**，同一 WiFi 下手机连不到电脑；
- 所以改为：电脑开 **Windows 移动热点**（网关固定 `192.168.137.1`），iPhone 连这个热点，再用 RustDesk 的 **IP 直连**（端口 `21118`）连接，完全不经过 RustDesk 官方服务器。

## 整体方案

| 组件 | 作用 |
|---|---|
| `rustdesk/start-phone-view.ps1` + `.cmd` | 一键自检/拉起：移动热点 → RustDesk 服务端（`--server`）→ 看门狗 → 防火墙规则（缺则弹 UAC 修复）→ 打印结果与连接信息 |
| `rustdesk/watchdog.ps1` | 计划任务 `RustDesk-LAN-Watchdog`（登录触发）循环守护：21118 未监听就重启服务端；热点被关就打开、`192.168.137.1` 丢失就重启热点 |
| `rustdesk/fix-firewall.ps1` + `fix-firewall-run-as-admin.cmd` | 自提权修复防火墙：`rustdesk.exe` 入站规则覆盖全部配置文件 + 显式放行 TCP/UDP 21118 |
| `rustdesk/phone-view-toggle.ps1` | 快捷设置开关磁贴的开关实现：`-Action on` 复用一键脚本（`-NoPause` 静默），`-Action off` 停看门狗 + 结束 rustdesk 进程（保留热点）；命名互斥量串行化防并发 |
| `wincontrolbar/apply-phone-tile.ps1` | 在 `%LOCALAPPDATA%\WinControlBar\config.json` 里写入开关磁贴「手机看电脑」（id=`phone_view`，`builtin` 有状态动作、显示器图标 `\uE7F4`、`tileOrder` 置顶），并设置 HKCU Run 自启 |
| `wincontrolbar/phone-view-stateful.patch` + `BUILD-patch.md` | **本地补丁**：给开源 WinControlBar 的 Hook 增加有状态动作 `phone_view`，让磁贴像 WLAN 一样开=蓝/关=灰（官方版自定义磁贴不能变色） |
| `wincontrolbar/keepalive.py` | 磁贴自动恢复守护（由 **pythonw.exe** 运行，完全无窗口）：每 2 分钟检查 `WinControlBar` 是否还在，退出就拉起；注册计划任务 `WinControlBar-KeepAlive`（执行程序 = `pythonw.exe`，不要用 `powershell.exe`） |
| `docs/RustDesk纯局域网-使用说明.md` | 完整使用说明 + 排错记录（含踩过的坑） |

## 部署步骤（新机器 / 重装）

1. 下载 RustDesk 便携版 `1.5.4`（1.5.5 的 CM 有兼容问题）放到 `D:\Tools\RustDesk\rustdesk-1.5.4-x86_64.exe`
2. 配置 `%APPDATA%\RustDesk\config\RustDesk2.toml` 的 `[options]`：
   ```toml
   direct-server = 'Y'
   direct-access-port = '21118'
   custom-rendezvous-server = '10.255.255.1'   # 不可达私网地址，防止连官方服务器
   whitelist = '192.168.0.0/16,10.0.0.0/8,172.16.0.0/12,127.0.0.1'
   approve-mode = 'password'
   ```
   并在电脑上设置固定密码（写入 `RustDesk.toml` 的加密 `password` 字段）；`rustdesk/start-phone-view.ps1` 顶部的 `$password` 可填成你自己的固定密码，仅用于窗口提示。
3. 把 `rustdesk/*` 放到 `D:\Tools\RustDesk\`
4. 管理员 PowerShell 注册登录计划任务（登录触发）：
   ```powershell
   schtasks /Create /TN "RustDesk-LAN-Watchdog" /SC ONLOGON /RL HIGHEST /TR "\"D:\miniconda\pythonw.exe\" \"D:\Tools\RustDesk\watchdog_runner.py\""
   ```
5. 双击 `rustdesk/fix-firewall-run-as-admin.cmd` → UAC 点是（修复防火墙规则）
6. 双击 `rustdesk/start-phone-view.cmd`（或运行 `make-shortcut.ps1` 在桌面建「手机看电脑」快捷方式）
7. （可选，Win11 快捷设置面板开关，2026-12-30 改版）：
   - 运行 `wincontrolbar/安装-WinControlBar.cmd` 安装 [WinControlBar](https://github.com/frostpeak-studio/WinControlBar)（开源，XAML Diagnostics 接管快捷设置）
   - 运行一次 `WinControlBar.exe --background`，让它生成 `%LOCALAPPDATA%\WinControlBar\config.json`
   - **打补丁**：按 `wincontrolbar/BUILD-patch.md` 应用 `phone-view-stateful.patch`、编译 `WinControlBar.Hook.dll`，复制一份应用到 `D:\Tools\WinControlBar\app` 并覆盖 DLL（Program Files 原样保留）
   - 运行 `wincontrolbar/apply-phone-tile.ps1`（需 UTF-8 BOM）写入配置，重启 WinControlBar
   - （推荐）挂自动恢复守护，防止 `WinControlBar` 退出后磁贴“消失”（把 `wincontrolbar/keepalive.py` 放到 `D:\Tools\WinControlBar\`，**必须用 `pythonw.exe` 而不是 `powershell.exe`**，否则每 2 分钟闪一次黑框），管理员终端执行一次 `schtasks /Create /TN "WinControlBar-KeepAlive" /SC MINUTE /MO 2 /RL LIMITED /F /TR "\"D:\miniconda\pythonw.exe\" \"D:\Tools\WinControlBar\keepalive.py\""`
   - 按 `Win+A` 打开快捷设置，第一格「手机看电脑」：**开=蓝色 / 关=深灰**，点一下就地切换（面板保持打开，`closeBeforeExecute=false`；开约 10~13 秒后台就绪（已优化端口与防火墙查询），切换进行中的重复点击会被忽略；参考 `config.example.json`）

## iPhone 端连接步骤

1. App Store 装 RustDesk（iOS 端只能当控制端）
2. 手机连电脑的移动热点（名称见一键脚本输出）
3. 地址填 `192.168.137.1` → 输入你的 RustDesk 固定密码 → 连接
4. 连不上时老三样：① 手机重连热点 ② App 从后台彻底划掉重开 ③ iOS「设置 → 隐私与安全性 → 本地网络」里 RustDesk 开关打开

## 踩过的坑（详见 docs）

- **防火墙只对「公用网络」放行**，热点网卡被识别成非公用网络 → 包被静默丢弃；手机 ping 通、Safari 打不开、服务端日志看不到 SYN。修复：规则改成对「域/专用/公用」全部生效（`fix-firewall.ps1`）。
- **连接管理器（`--cm`）被沙箱 ACL 污染** → 连上几秒必断；改为由计划任务（非沙箱环境）启动服务端，CM 由 server 按需异步拉起（无需常驻）。
- **RustDesk 1.5.5 的 CM 问题** → 回退 1.5.4。
- **iOS 本地网络权限被关** → App 点连接秒报错，服务端日志毫无记录；Safari 访问 `http://192.168.137.1:21118` 却被记录，可用于判断网络层是否通。
- **热点半夜被系统关闭** → 看门狗里加 WinRT `NetworkOperatorTetheringManager` 保活 + 缺失 192.168.137.1 时重启热点。
- **WinControlBar 自定义磁贴排序**：`tileOrder` 中 `custom:<id>` 前缀可把自定义磁贴插到原生磁贴之前。
- **WinControlBar 自定义磁贴不能变色**：官方只给 3 个内置动作做“开启变蓝”。本地补丁加了 `phone_view` 有状态动作（状态 = 21118 是否监听），并用“待定状态覆盖 + 后台轮询 + CoreDispatcher 回 UI 线程刷新”解决脚本异步导致的颜色回弹/不刷新。
- **磁贴“点了没反应”的两个坑**：① `closeBeforeExecute=true` 会让面板点完立刻收起、看不到颜色变化，改成 `false` 让面板保持打开、颜色就地切换；② 切换脚本异步执行，端口状态 2~5 秒后才变，期间若按“实际端口状态”判断方向，快速连点会被反着执行（想开却又执行了一次关）→ 补丁改为进行中忽略重复点击，并让 `phone-view-toggle.ps1` 用命名互斥量串行化。
- **计划任务直接跑 `powershell.exe` 会每周期闪一次黑框**（即使加了 `-WindowStyle Hidden`，因为控制台窗口先创建再隐藏），用户顺手关掉黑框还会把脚本杀掉（退出码 `0xC000013A`）。彻底解决：任务执行程序改为 **GUI 子系统的 `pythonw.exe`**，由 Python 脚本用 `CREATE_NO_WINDOW` 拉起 PowerShell 并用 Job Object（`KILL_ON_JOB_CLOSE`）绑定生命周期。本项目的 `keepalive.py` / `watchdog_runner.py` 就是这个模式，已实测触发 6 次全程 0 控制台窗口。
- **ShellHost 会缓存已加载的 Hook DLL**：替换 DLL 前必须结束 `ShellHost.exe`（会自动重启），否则文件被占用且可能同时加载新旧两份 Hook。
- **磁贴“突然没了”**：自定义磁贴是由 `WinControlBar.exe` 注入到 `ShellHost` 的；`WinControlBar.exe` 退出（或睡眠/唤醒后被关掉）后，`ShellHost` 一旦重启，注入就失效，快捷设置回到系统原版，按钮自然不见。HKCU Run 自启只在登录时启动一次，管不了中途退出。用 `keepalive.ps1` + 计划任务 `WinControlBar-KeepAlive`（每 2 分钟检查）自动拉回即可。

## 备注

- 脚本路径默认 `D:\Tools\RustDesk`、`D:\Tools\WinControlBar\app`（打过补丁的 WinControlBar 副本）；官方原版在 `C:\Program Files\WinControlBar`；换路径需对应修改。
- 安装包/大文件（RustDesk exe、WinControlBar Setup）未入库，按上面链接自行下载。
- 仓库内 `wincontrolbar/config.example.json` 仅供格式参考（本机磁贴配置快照，不含任何密码）。
