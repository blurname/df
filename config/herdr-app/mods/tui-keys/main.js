import { View, div } from "gpui-kit";
import { focused, nextCommand, panes, run } from "herdr";
import { ToolWindows } from "./tools.js";

export default class TuiKeys extends View {
  init(_props, cx) {
    this.current = null;
    this.previous = null;
    this.tools = new ToolWindows();
    cx.spawn(async (cx) => {
      for (;;) {
        const command = await nextCommand();
        if (command === "git" || command === "caress") await this.tools.toggle(command);
        else this.move(command);
        cx.notify();
      }
    });
  }

  move(command) {
    const active = focused();
    if (!active?.tab) return;
    const visible = panes().filter((pane) => pane.tab === active.tab);
    if (visible.length < 2) return;
    const current = visible.findIndex((pane) => pane.pane === active.pane);
    if (command === "last") {
      const previous = visible.find((pane) => pane.pane === this.previous);
      if (previous) run("pane.focus", { pane: previous.pane });
      return;
    }
    const step = command === "previous" ? -1 : 1;
    const index = current < 0 ? 0 : (current + step + visible.length) % visible.length;
    run("pane.focus", { pane: visible[index].pane });
  }

  render() {
    const current = focused()?.pane;
    if (current && current !== this.current) {
      this.previous = this.current;
      this.current = current;
    }
    return div().size_full();
  }
}
