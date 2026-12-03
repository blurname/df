import { View, div } from "gpui-kit";
import { Input, InputState, ScrollHandle, h_flex, v_flex } from "gpui-base";
import { agents, closeOverlay, panes, props, run, theme } from "herdr";

const status = {
  blocked: [0, "等你"],
  done: [1, "完成"],
  working: [2, "运行中"],
  idle: [3, "空闲"],
};

export default class AgentSearch extends View {
  init(_props, cx) {
    this.index = 0;
    this.scroll = ScrollHandle.new();
    this.focus = cx.focus_handle();
    this.input = InputState.new({ placeholder: "搜索 Agent、Space 或分支…" });
    this.input.on("change", (_event, cx) => {
      this.index = 0;
      if (this.rows().length) this.scroll.scroll_to_item(0);
      cx.notify();
    });
    this.input.on("submit", () => this.jump(this.rows()[this.index]));
    this.input.focus();
    cx.timer.after(600, () => this.input.focus());
  }

  rows() {
    const branches = new Map(panes().map(p => [p.pane, p.branch]));
    const query = this.input.value().trim().toLowerCase().split(/\s+/);
    return agents().filter(a => {
      const text = [a.title, a.tab_name, a.space_name, a.program.name, branches.get(a.pane)].join(" ").toLowerCase();
      return query.every(word => text.includes(word));
    }).sort((a, b) => status[a.status][0] - status[b.status][0] || b.seq - a.seq);
  }

  close() {
    closeOverlay(props().overlay);
  }

  jump(agent) {
    if (!agent) return;
    this.close();
    run("agent.focus", { terminal: agent.address });
  }

  render() {
    const t = theme();
    const rows = this.rows();
    this.index = Math.max(0, Math.min(this.index, rows.length - 1));
    return v_flex().id("agent-search").track_focus(this.focus).w_full().p(14).gap(8)
      .bg(t.popover).text_color(t.foreground).text_size(13)
      .on_key_down((event, cx) => {
        if (event.key === "escape") {
          cx.stop_propagation();
          return this.close();
        }
        const step = event.key === "down" ? 1 : event.key === "up" ? -1 : 0;
        if (!step || !rows.length) return;
        this.index = (this.index + step + rows.length) % rows.length;
        this.scroll.scroll_to_item(this.index);
        cx.stop_propagation();
        cx.notify();
      })
      .child(Input.new(this.input).h(34).flex_none().text_color(t.foreground))
      .child(rows.length
        ? v_flex().id("agent-search-results").h(Math.min(rows.length * 34, 272)).flex_none()
          .overflow_y_scrollbar().track_scroll(this.scroll)
          .children(rows.map((a, i) => h_flex().id(`agent-search-${a.address}`).h(34).flex_none()
            .px(8).gap(10).items_center().rounded(5).cursor_pointer()
            .when(i === this.index, el => el.bg(t.selected))
            .hover(el => el.bg(t.hover)).on_click(() => this.jump(a))
            .child(div().flex_1().min_w(0).truncate().child(a.title || a.tab_name || a.program.name))
            .child(div().max_w(125).truncate().text_color(t.muted).child(a.space_name))
            .child(div().w(52).flex_none().text_color(t[a.status] ?? t.dim).child(status[a.status][1]))))
        : div().px(8).py(10).text_color(t.dim).child("没有匹配的 Agent"))
      .child(div().px(8).text_size(11).text_color(t.dim).child("↑ ↓ 选择 · ↵ 跳转 · Esc 关闭"));
  }
}
