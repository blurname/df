---
name: codex-sol-supervisor
description: >-
  用当前 Antigravity 会话作为监督者，委派本机 Codex CLI（gpt-6.2-sol, medium）执行多步骤代码开发、重构或跨仓迁移。
  适用于中大型改动、多文件重构、跨仓库迁移或规范检查重的任务；单步小改、纯问答、只读排查或用户要求亲自执行时不启用。
---

# Codex 6.2 Sol Supervisor

## 分工与边界

- **主控（Antigravity）**：负责澄清目标、轻量摸底、划定改动边界与验收标准、审查实际 diff、在沙箱外独立复跑门禁检查，并向用户汇报结论。
- **执行器（Codex CLI）**：默认使用 `gpt-6.2-sol` + `model_reasoning_effort="medium"` 在独立进程完成阅读源码、编码、重构与自检。
- **安全与权限边界**：
  - 使用 `--dangerously-bypass-approvals-and-sandbox` 无沙箱运行，避免限制执行器访问网络、Docker、本机 CLI/GUI 工具或服务端口；不修改 `~/.codex/config.toml` 默认配置。
  - 执行器不得递归委派、不得跨过约定范围随意改文件；未经用户明确授权不得 `git commit`、`git push`、正式发布或做破坏性清理。
  - 不把凭据拼进命令行、不打印密钥、不写入交接文件。

## 准备交接

1. 主控先用最少读取确认目标仓库的目录结构、规范入口（如 `AGENTS.md`、打包/检查脚本）和已有脏改动，避免过度读取浪费上下文。
2. 在当前会话的 scratch 目录（或 `/tmp/codex-sol-<任务名>/`）准备输出文件路径 `result.md`。
3. 编写清晰的执行指令，必须写明：
   - **目标与交付物**：具体要新增/修改哪些模块与公开 API。
   - **目录边界**：可写目录（`-C <目标仓库>`）与只读参考目录（`--add-dir <参考仓库>`，并在 prompt 中声明只读）。
   - **仓库规范**：要求执行器先遵守目标仓库的 `AGENTS.md`（编码风格、类型约束、架构边界、是否允许跑测试）。
   - **明确不做**：排除不需要迁入或修改的内容，以及禁止 commit/push。
   - **自检要求**：说明执行器需要跑哪些检查，并在最终回复中列出改动文件与结果。

## 启动与续接

### 首次启动

```bash
codex exec \
  -m gpt-6.2-sol \
  -c 'model_reasoning_effort="medium"' \
  --dangerously-bypass-approvals-and-sandbox \
  -C <目标仓库绝对路径> \
  --add-dir <附加目录，可选> \
  -o <交接目录>/result.md \
  - <<'EOF'
<任务说明>
EOF
```

- 不加 `--ephemeral`，保留会话以便后续返工续接；从输出头部的 `session id:` 记录本次会话 ID。
- 命令在后台运行时无需循环轮询，等待完成通知即可。

### 审查返工 / 追加任务

验收发现问题或需要继续下一阶段时，复用同一 `session id` 续接，不重开新会话：

```bash
codex exec resume <session-id> \
  -m gpt-6.2-sol \
  -c 'model_reasoning_effort="medium"' \
  --dangerously-bypass-approvals-and-sandbox \
  -o <交接目录>/result-r2.md \
  - <<'EOF'
<精确的修改意见或下一步任务>
EOF
```

## 监督验收（必做）

不把执行器自报“已通过”当作最终验收。执行器退出后，主控必须完成：

1. **读产出**：查看 `result.md` 与目标仓库 `git status --short` / `git diff --stat`，确认未触碰范围外文件、未破坏已有改动。
2. **抽查关键代码**：重点检查公开 API 签名、类型约束、边界配置与打包脚本改动。
3. **独立复跑门禁**：在主控环境复核关键检查命令或状态，确认无漏检；是否运行测试严格遵从目标仓库约定与用户授权。
4. **收尾汇报**：验收通过后向用户简明汇报实际改动、验证结果与下一步选项；若未通过则用 `codex exec resume` 精准返工。
