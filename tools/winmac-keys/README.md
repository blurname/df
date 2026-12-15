# winmac-keys

极简自研 macOS Windows 键位映射守护进程（`hidutil` + Swift `CGEventTap`），零外部依赖。

## 架构
- **硬件层（`hidutil`）**：
  - Mac 内置键盘：`Option ↔ Command` + `CapsLock ↔ Escape`
  - 外接键盘：`CapsLock ↔ Escape`
  - 监听 `IOHIDManager` 热插拔与系统唤醒事件，外接键盘插入或唤醒后自动补齐映射。
- **逻辑层（Swift `CGEventTap` + `NSWorkspace`）**：
  - **Ctrl 层（非终端）**：`Left Ctrl → Cmd`、`Ctrl+Y → Cmd+Shift+Z`、`Ctrl+←/→/BS/Del → Opt+...`、`Ctrl+Home/End → Cmd+↑/↓`、`Ctrl+F4 → Cmd+W`、`Ctrl+Tab` 保留。
  - **终端层（Ghostty / Rex / Herdr）**：保留所有原生 `Ctrl` 信号，`Ctrl+Shift+C/V → Cmd+C/V`；Herdr 内 `Alt+\` → F12`。
  - **Alt 层（`Option`）**：原生 `Alt+Tab` / `Alt+Shift+Tab` 切窗、`Alt+F4 → Cmd+W`、`Alt+Shift+F4 → Cmd+Q`、浏览器 `Alt+←/→ → Cmd+[/]`。
  - **Win 层（`Command`）**：单按 Spotlight、`Win+1–9` 原生 `NSWorkspace` 切 Dock 固定应用（<5ms）、`Win+E/I/L/D/R/S/Space/./Tab/Shift+S/方向键`。

## 安装与管理

```bash
cd ~/df/tools/winmac-keys
make start      # 编译、安装至 ~/.local/bin/winmac-keys 与 LaunchAgents 并启动
make status     # 查看运行状态与日志
make restart    # 修改 main.swift 后重新编译并重启
make stop       # 停止服务
make reset-hid  # 重置 hidutil 硬件层映射
make uninstall  # 停止服务、重置 hidutil 并删除安装文件
```

首次启动时 macOS 会自动弹出辅助功能权限提示，在 **System Settings → Privacy & Security → Accessibility** 中打开 `winmac-keys` 开关后执行 `make restart` 即可。
