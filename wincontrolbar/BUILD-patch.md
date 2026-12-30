# WinControlBar 本地补丁：有状态开关磁贴 `phone_view`

上游：`frostpeak-studio/WinControlBar`，24H2 v11.26300.2612.2809（2026-12-27）。

## 为什么打补丁

官方自定义磁贴（`customActions`）外观是静态的：只有内置的 `keep_awake / mute_mic / system_proxy` 会随开关变蓝。需求是「手机看电脑」磁贴像 WLAN/蓝牙那样 **开=蓝色、关=深灰**，因此做了最小补丁。

## 改动（全部在 `24H2/src/WinControlBar.Hook/hook_tap.cpp`，见 `phone-view-stateful.patch`）

- 新增第 4 个内置有状态动作 `phone_view`：
  - `IsStatefulBuiltinKey` / `QueryStatefulBuiltinActive` / `ToggleStatefulBuiltin` / `GetStatefulBuiltinGlyph` / `GetStatefulBuiltinLabel` 五个分支
  - 状态 = 本机 TCP 21118 是否有 LISTEN（`GetExtendedTcpTable(TCP_TABLE_BASIC_LISTENER, AF_INET)`；RustDesk 服务端实际同时监听 `0.0.0.0:21118` 与 `[::]:21118`，v4 表即可判断）
  - 点击 = `CreateProcessW` 隐藏启动：`powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File "D:\Tools\RustDesk\phone-view-toggle.ps1" -Action on|off`
  - 图标 = `\uE7F4`（显示器简笔画，与 Segoe Fluent 其他图标同风格）；磁贴文字固定「手机看电脑」
- 脚本是异步的（开约 15~25 秒、关约 2~3 秒），所以：
  - 点击后 `QueryStatefulBuiltinActive` 在 30 秒内返回“预期状态”（`g_phonePending`，避免点击后立刻 `RefreshAllStatefulVisuals` 又按旧状态把颜色刷回去）
  - **进行中防连点**：若 pending 未超时且真实端口还没变成预期值，再次点击直接忽略并返回当前预期状态（修复“刚点关又点一下 → 按实际端口仍为开而再次执行关”的反向问题）
  - 后台线程每 0.5s 轮询真实端口状态，匹配后用构建界面时保存的 `CoreDispatcher`（`g_refreshStatefulUi`）回到 UI 线程执行 `RefreshAllStatefulVisuals()`；若 40 秒仍未达到预期则清掉 pending 并刷新，回到真实状态并允许重试
  - 配置 `phone_view` 的 `closeBeforeExecute` 建议设为 `false`：点磁贴后面板保持打开、颜色就地切换（否则面板立刻收起，用户看不到反馈，容易以为没点动）
  - `phone-view-toggle.ps1` 用命名互斥量 `Local\PhoneViewToggle` 串行化：快速连点时后一个脚本等前一个跑完再执行，避免 on/off 并发打架
- `ExecuteCustomAction` 的 `builtin` 分支也加了 `phone_view`（兜底）

## 编译（本机已验证）

环境：VS 2022 Build Tools（MSVC 14.44.35207）+ Windows SDK 10.0.26100.0（含 `cppwinrt` 头）+ Python 无关。

```bat
set "VC=C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Tools\MSVC\14.44.35207"
set "SDK=C:\Program Files (x86)\Windows Kits\10"
set "SDKV=10.0.26100.0"
set "INCLUDE=%VC%\include;%SDK%\Include\%SDKV%\ucrt;%SDK%\Include\%SDKV%\um;%SDK%\Include\%SDKV%\shared;%SDK%\Include\%SDKV%\winrt;%SDK%\Include\%SDKV%\cppwinrt"
set "LIB=%VC%\lib\x64;%SDK%\Lib\%SDKV%\ucrt\x64;%SDK%\Lib\%SDKV%\um\x64"
set "PATH=%VC%\bin\Hostx64\x64;%PATH%"
cl /nologo /std:c++20 /utf-8 /EHsc /O2 /LD /MD /DUNICODE /D_UNICODE ^
   config.cpp hook_tap.cpp /link /DEF:WinControlBar.Hook.def /OUT:WinControlBar.Hook.dll
```

（没有走 `VsDevCmd.bat`，因为它会调用本机沙箱禁止的 reg.exe；直接设置 INCLUDE/LIB 即可。产物导出 `DllCanUnloadNow` / `DllGetClassObject`，与官方 DLL 一致。）

## 部署（不改 Program Files，复制一份应用运行）

1. 把 `C:\Program Files\WinControlBar` 整个复制到 `D:\Tools\WinControlBar\app`
2. 用编译出的 `WinControlBar.Hook.dll` 覆盖 `app\WinControlBar.Hook.dll`（Hook DLL 从应用目录 `AppContext.BaseDirectory` 加载）
3. 结束旧 `WinControlBar.exe`；若提示 DLL 被占用，结束 `ShellHost.exe`（会自动重启）
4. `HKCU\...\Run\WinControlBar` 改为 `"D:\Tools\WinControlBar\app\WinControlBar.exe" --background`
5. 改 `%LOCALAPPDATA%\WinControlBar\config.json`：`phone_view` → `actionType=builtin`、`target=phone_view`、`glyph=\uE7F4`（可用 `apply-phone-tile.ps1`）
6. 启动 app，按 `Win+A` 验证：开=蓝、关=灰，点击可切换

日志：`%LOCALAPPDATA%\WinControlBar\hook.log`（`phone_view toggle requested / current active / launched`）。
官方卸载 `C:\Program Files\WinControlBar\unins000.exe` 不影响 D 盘副本；不想要时退出/删除副本并清理 Run 键即可。
