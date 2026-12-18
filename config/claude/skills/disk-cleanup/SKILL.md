---
name: disk-cleanup
description: >-
  安全审计并分级清理 macOS 开发机的磁盘空间，涵盖 Git worktree（自动区分活跃/干净/脏改动）、Docker/OrbStack 镜像与构建缓存、Go/npm/pnpm/Homebrew/工具缓存及重复克隆仓库。
  当用户说磁盘空间不够、清理 worktree、清理本机缓存、排查硬盘占用大头时启用。
---

# macOS 开发机磁盘审计与分级清理

先只读审计、按风险分层汇报、再按用户授权执行清理。**绝不盲删含未提交改动的目录，绝不对 FUSE/虚拟机挂载目录直接全盘 `du`。**

## 第一步：运行只读审计脚本

先执行本 skill 自带的只读审计脚本（默认扫描 `~/git`、Docker/OrbStack、主流开发缓存与 APFS 快照，耗时数秒）：

```bash
python3 "$(dirname "<SKILL_PATH>")/scripts/audit.py"
```

（若直接知道绝对路径，直接运行 `python3 ~/.claude/skills/disk-cleanup/scripts/audit.py` 或 `python3 ~/df/config/claude/skills/disk-cleanup/scripts/audit.py`。）

### 扫描硬规则

- **禁止对 `~/OrbStack` 执行 `du`**（FUSE 挂载 Linux 根文件系统会导致卡死）；容器占用一律用 `docker system df` 读取。
- 扫描本机目录一律使用 `du -shx`（不跨文件系统）。
- 识别真实 Git worktree 以 `<dir>/.git` 为**文件**（`gitdir: ...`）为准，按物理路径去重，避免把多个克隆副本里残留的 `.git/worktrees` 重复计数。

## 第二步：按四级安全梯队汇报

向用户汇报当前 `df -h /` 可用空间，并把可清理项按以下梯队分组展示（标明占用大小）：

### 梯队 0：失效索引（完全无损）
- `git worktree prune` 清理 `~/git/*` 下所有 `[PRUNABLE/MISSING]` 的过期 worktree 元数据。

### 梯队 1：纯开发缓存（零代码/零业务数据风险，可一键回收）
- **Docker / OrbStack**：`docker container prune -f && docker builder prune -a -f && docker image prune -a -f`
  - **容器内 Go 编译缓存卷（`*_go-build-cache`）**：对审计列出的挂载该卷的运行中容器直接执行 `docker exec <container> go clean -cache`（不停容器、不动业务数据卷，零风险）。
  - **红线**：默认**不动运行中容器**，**不执行 `docker volume prune`**（除非用户明确授权清理未挂载数据卷）。
- **Go 编译缓存**：`go clean -cache`（清理 `~/Library/Caches/go-build`）
- **npm 缓存**：`npm cache clean --force && rm -rf ~/.npm/_cacache`
- **pnpm 无引用包**：`pnpm store prune`
- **Homebrew 与零碎工具缓存**：
  - `brew cleanup --prune=all`
  - `rm -rf ~/Library/Caches/com.microsoft.VSCode.ShipIt ~/Library/Caches/pnpm ~/Library/Caches/pip ~/.cache/uv ~/Library/Caches/ms-playwright`

### 梯队 2：Git Worktree（严格按活跃度与 `dirty` 区分）
- **近期活跃 worktree（最近 3 天内有提交）**：默认**全部保留**，不主动列入删除名单。
- **干净的旧 worktree（`dirty=0` 且 >3 天无提交）**：
  - 从 `<wt>/.git` 读取 `gitdir:` 反推出真实所属主仓 `<owner>`，执行 `git -C <owner> worktree remove <wt>`。
  - 只删工作目录，**不删本地分支和 commit**（零代码丢失）。
- **带未提交改动的旧 worktree（`dirty > 0`）**：
  - **严禁未经用户明确确认直接 `--force` 强删**；必须列出路径、大小、`dirty` 文件数与最后提交日期，确认后再用 `git -C <owner> worktree remove --force <wt>`。

### 梯队 3：大体积业务/个人目录（只报不删，逐项确认）
- `~/git` 下同 `origin` 的多份完整克隆副本（如 `cluby-2`、`seed-1`、`seed-design` 等），提醒用户哪些可删。
- `~/.cache/cluby-game-assets`、`~/.gradle`、`~/Downloads`、`~/.codex`、`~/.gemini`。
- 聊天/办公软件（飞书 `LarkShell`、微信、企业微信受 TCC 保护容器）：建议在对应 App 内置设置里清理缓存，不直接 `rm`。

## 第三步：执行与验证收尾

1. 只执行用户明确授权的梯队或具体目录。
2. 删除 worktree 后统一对 `~/git/*` 下全部主仓跑一遍 `git worktree prune`，并列出剩余 worktree 确认近期活跃目录完好。
3. 清理完成后执行 `df -h /`（涉及 Docker 时加 `docker system df`），向用户汇报**清理前 vs 清理后可用空间**及每项实际回收量。
