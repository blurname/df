#!/usr/bin/env bun

import { existsSync, lstatSync, readdirSync, rmSync, symlinkSync, mkdirSync } from "fs";
import { dirname, join } from "path";
import { homedir, platform } from "os";

const HOME = homedir();
const DF = join(HOME, "df/config");

// 根据操作系统设置 lazygit 配置路径
const lazygitConfigPath =
  platform() === "darwin"
    ? join(HOME, "Library/Application Support/lazygit")
    : join(HOME, ".config/lazygit");

type LinkDef = [linkRel: string, targetRel: string];
type AbsoluteLinkDef = [linkPath: string, targetPath: string];

// 定义链接列表: [链接位置(相对HOME), 目标路径(相对DF)]
const links: LinkDef[] = [
  [".config/alacritty", "alacritty"],
  [".config/.Xmodmap", ".Xmodmap"],
  [".config/.pam_environment", ".pam_environment"],
  [".config/waybar", "waybar"],
  [".config/fcitx5", "fcitx5"],
  [".config/kitty", "kitty"],
  [".config/elvish", "elvish"],
  [".config/zellij", "zellij"],
  [".config/herdr/config.toml", "herdr/config.toml"],
  [".config/herdr-app/keys.json", "herdr-app/keys.json"],
  [".config/herdr-app/layouts/tui-light.json", "herdr-app/layouts/tui-light.json"],
  [".config/herdr-app/mods/agent-search", "herdr-app/mods/agent-search"],
  [".config/herdr-app/mods/space-bar", "herdr-app/mods/space-bar"],
  [".config/herdr-app/mods/spaces-text", "herdr-app/mods/spaces-text"],
  [".config/herdr-app/mods/tui-keys", "herdr-app/mods/tui-keys"],
  [".config/herdr-app/themes/tui-light.json", "herdr-app/themes/tui-light.json"],
  [".config/rex/init.lua", "rex/init.lua"],
  [".config/rex/git-tabs.lua", "rex/git-tabs.lua"],
  [".config/bottom", "bottom"],
  [".config/btop", "btop"],
  [".config/hypr", "hypr"],
  [".xinitrc", ".xinitrc"],
  [".config/carapace", "carapace"],
  [".config/starship.toml", "starship.toml"],
  [".config/ghostty/config", "ghostty/config"],
  [".config/karabiner/dock-slot.py", "karabiner/dock-slot.py"],
  [
    ".config/karabiner/assets/complex_modifications/windows-dock-slots.json",
    "karabiner/assets/complex_modifications/windows-dock-slots.json",
  ],
  [
    ".config/karabiner/assets/complex_modifications/windows-like-macos.json",
    "karabiner/assets/complex_modifications/windows-like-macos.json",
  ],
  [
    ".config/karabiner/assets/complex_modifications/herdr-app-prefix.json",
    "karabiner/assets/complex_modifications/herdr-app-prefix.json",
  ],
  [".tmux.conf", "tmux/.tmux.conf"],
  [".bashrc", ".bashrc"],
  [".zshrc", ".zshrc"],
  [".bash_profile", ".bash_profile"],
  [".claude/settings.json", "claude/settings.json"],
  [".claude/CLAUDE.md", "claude/CLAUDE.md"],
  [".codex/AGENTS.md", "claude/CLAUDE.md"],
  [".codex/no-default-instructions.md", "codex/no-default-instructions.md"],
  [".codex/executor.config.toml", "codex/executor.config.toml"],
  [".gitconfig", "git/config"],
  [".config/i3", "i3"],
];

// claude 和 codex 读各自的 skills 目录，但共用 df 里的同一份
const skillLinks: LinkDef[] = readdirSync(join(DF, "claude/skills")).flatMap(
  (name): LinkDef[] => [
    [`.claude/skills/${name}`, `claude/skills/${name}`],
    [`.codex/skills/${name}`, `claude/skills/${name}`],
  ],
);

// gemini / antigravity 专用全局 skills
const geminiSkillLinks: LinkDef[] = existsSync(join(DF, "gemini/skills"))
  ? readdirSync(join(DF, "gemini/skills")).map((name): LinkDef => [
      `.gemini/config/skills/${name}`,
      `gemini/skills/${name}`,
    ])
  : [];

// gemini / antigravity 专用全局 plugins
const geminiPluginLinks: LinkDef[] = existsSync(join(DF, "gemini/plugins"))
  ? readdirSync(join(DF, "gemini/plugins")).map((name): LinkDef => [
      `.gemini/config/plugins/${name}`,
      `gemini/plugins/${name}`,
    ])
  : [];

// 特殊路径链接（使用绝对路径）
const specialLinks: AbsoluteLinkDef[] = [
  [lazygitConfigPath, join(DF, "lazygit")],
];

function createLink(linkPath: string, targetPath: string): void {
  // 确保父目录存在
  const parentDir = dirname(linkPath);
  if (!existsSync(parentDir)) {
    console.log(`📁 Creating directory: ${parentDir}`);
    mkdirSync(parentDir, { recursive: true });
  }

  // 删除已存在的链接或文件
  try {
    const stat = lstatSync(linkPath);
    if (stat) {
      console.log(`🗑️  Deleting existing: ${linkPath}`);
      rmSync(linkPath, { recursive: true, force: true });
    }
  } catch {
    // 文件不存在，忽略
  }

  // 创建软链接
  console.log(`🔗 Creating symlink: ${linkPath} -> ${targetPath}`);
  symlinkSync(targetPath, linkPath);
}

// 处理常规链接
for (const [linkRel, targetRel] of [
  ...links,
  ...skillLinks,
  ...geminiSkillLinks,
  ...geminiPluginLinks,
]) {
  const linkPath = join(HOME, linkRel);
  const targetPath = join(DF, targetRel);
  createLink(linkPath, targetPath);
}

// 处理特殊链接
for (const [linkPath, targetPath] of specialLinks) {
  createLink(linkPath, targetPath);
}

console.log("\n✅ All symlinks created successfully!");
