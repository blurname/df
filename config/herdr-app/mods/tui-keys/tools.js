import { closeOverlay, exec, focused, hc, home, notify, openOverlay, spaces, terminals } from "herdr";

const tools = { git: "Lazygit", caress: "Caress" };

export class ToolWindows {
  constructor() {
    this.open = null;
    this.sessions = new Map();
  }

  async toggle(tool) {
    const active = focused();
    const old = this.open;
    this.open = null;
    if (old) {
      closeOverlay(old.overlay);
      if (old.tool === tool && terminals().some(t => t.address === old.address && t.state === "live")) return;
    }
    try {
      if (!active?.cwd) throw new Error("当前分栏没有工作目录");
      if (spaces().find(s => s.id === active.space)?.machine) throw new Error("这个快捷键只在本机 Space 可用");
      let cwd = active.cwd;
      if (tool === "git") {
        const result = await exec("git", ["rev-parse", "--show-toplevel"], { cwd });
        if (result.code !== 0) throw new Error("当前分栏不在 Git 仓库里");
        cwd = result.stdout.trim();
      }
      const key = JSON.stringify([tool, cwd]);
      let address = this.sessions.get(key);
      if (!terminals().some(t => t.address === address && t.state === "live")) {
        const result = await hc(["run", "--bg", "--rm", "--no-parent", "--json", "--cwd", cwd, "--",
          `${home()}/.local/bin/adx`, tool]);
        if (result.code !== 0) throw new Error(result.stderr.trim());
        address = JSON.parse(result.stdout).address;
        this.sessions.set(key, address);
      }
      const overlay = openOverlay({
        kind: "dialog", modal: true, width: 0.9, height: 0.88,
        layout: { id: "tool-terminal", type: "block", content: { terminal: address } },
      });
      this.open = { tool, overlay, address };
    } catch (error) {
      notify({ title: tools[tool], body: error.message, level: "warning" });
    }
  }
}
