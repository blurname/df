# df
my linux configuration file

## 0-arch archived
Arch related

## 0-nixos
NixOS related

I am using it now

## config

software configurations
folders are mapped to ~/

- Herdr 日常使用 [桌面 App](https://herdr.dev/) 和 `herdr-core`（`hc`）；需要手机接续的终端或 Agent 从 App 中启动。自定义浅色布局在 [config/herdr-app/](config/herdr-app/)，链接到 `~/.config/herdr-app/` 后用 `herdr-app do layout.switch --name tui-light` 切换。旧 Herdr TUI 的 `config/herdr/` 保留，不共用会话。
  - App 键位在 [keys.json](config/herdr-app/keys.json)。启用 [winmac-keys](tools/winmac-keys/) 后，内置键盘的左 Command／外接键盘的左 Alt 加反引号只在 Herdr App 中转换成 F12；也可以直接用 F12 作前缀。
  - 前缀后 `j` / `k` 循环分栏、反引号返回上一分栏、`e` 搜索终端历史；其余常用 Tab、Space、分屏和 Agent 键位沿用旧 TUI。
  - TUI Light 前缀后 `g` 切换当前仓库的 Lazygit 浮层，`i` 切换当前目录的 Caress 浮层；收起不退出工具。`a` 搜索 Agent，方向键选择，回车跳转。
  - 前缀后 `r` 重命名当前 Space；单独按 `F2` 仍然重命名 Tab。
  - 顶部显示 Space 而不是 Tab；前缀后 `1`–`9` 按从左到右的顺序切换 Space。
- [Rex 配置与使用约定](docs/rex.md)：官方文档、单 Session / 多 Tab 工作流、快捷键，以及配置与 CLI 优先的操作要求。
- [winmac-keys](tools/winmac-keys/)：自研 macOS Windows 键位守护进程（`hidutil` + Swift `CGEventTap`），提供 Ctrl/Alt/Win 层映射及 **Windows key + 1–9**（按 Dock 固定 App 顺序直切应用，不计 Finder 和最近使用的 App；外接键盘用左 Win，内置键盘用左 Option）。
- [DSH（DeepSeek Harness）配置同步](docs/dsh.md)：profile 补丁与 TUI 偏好的双向同步，凭据不进仓库。

## script

misc scripts
