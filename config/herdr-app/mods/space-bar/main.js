import { View, div, svg } from "gpui-kit";
import { ScrollHandle, h_flex } from "gpui-base";
import { agents, layout, openOverlay, run, settings, spaces, theme, window } from "herdr";

const stop = (_event, cx) => cx.stop_propagation();
const statuses = { blocked: "等你", done: "完成", working: "运行中", idle: "空闲" };

function agentCountsBySpace() {
  const bySpace = new Map();
  for (const agent of agents()) {
    if (!bySpace.has(agent.space)) bySpace.set(agent.space, {});
    const counts = bySpace.get(agent.space);
    counts[agent.status] = (counts[agent.status] ?? 0) + 1;
  }
  return bySpace;
}

export default class SpaceBar extends View {
  init() {
    this.scroll = ScrollHandle.new();
  }

  render() {
    const list = spaces();
    const active = list.findIndex(space => space.active);
    if (active !== this.active) {
      this.active = active;
      this.revealActive();
    }
    const t = theme();
    const root = layout();
    const w = window();
    const padding = w?.platform === "macos" && !w.fullscreen && root?.traffic_lights
      ? Math.max(8, (root.traffic_lights[0] + 64) / settings().zoom)
      : 8;
    const counts = agentCountsBySpace();

    return h_flex().size_full().min_w(0).pl(padding).pr(8).gap(8).items_center()
      .bg(t.chrome).border_b(1).border_color(t.border)
      .child(h_flex().id("space-bar-scroll").h_full().min_w(0).flex_auto()
        .gap(3).items_center().overflow_x_scrollbar().track_scroll(this.scroll)
        .on_size_change(() => this.revealActive())
        .on_mouse_up("left", (_event, cx) => this.endDrag(cx))
        .children(list.map((space, index) => this.item(space, index, t, counts.get(space.id) ?? {}))))
      .child(this.button("new", "新建 Space", "+", "space.new", t))
      .child(this.button("settings", "设置", svg("mods/workspace-chrome/settings.svg").size(14), "app.settings", t));
  }

  button(id, label, icon, command, t) {
    return h_flex().id(`space-bar-${id}`).size(26).flex_none().items_center().justify_center()
      .rounded(5).text_color(t.muted).cursor_pointer().tooltip(label)
      .hover(el => el.bg(t.hover)).on_mouse_down("left", stop)
      .on_click(() => run(command)).child(icon);
  }

  revealActive() {
    if (this.active >= 0) this.scroll.scroll_to_item(this.active);
  }

  endDrag(cx) {
    if (!this.drag) return;
    this.drag = null;
    cx.notify();
  }

  item(space, index, t, counts) {
    const signals = Object.entries(statuses).filter(([state]) => counts[state]);
    const summary = signals.map(([state, label]) => `${counts[state]} ${label}`).join("、");
    const tooltip = [space.name, space.machine, space.branch, summary].filter(Boolean).join(" · ");
    const target = this.drag?.over === space.id && this.drag.source.id !== space.id;
    return h_flex().id(`space-bar-${space.id}`).h(27).px(8).gap(6).flex_none().items_center()
      .relative().rounded(5).cursor_pointer().tooltip(tooltip)
      .text_size(12).text_color(space.active ? t.foreground : t.muted)
      .when(space.active, el => el.bg(t.selected).font_semibold())
      .when(!space.active, el => el.hover(style => style.bg(t.hover)))
      .when(target, el => el.child(div().absolute().top(3).bottom(3).w(2).bg(t.accent)
        .when(this.drag.index < index, line => line.right(0))
        .when(this.drag.index > index, line => line.left(0))))
      .on_mouse_down("left", (_event, cx) => {
        stop(_event, cx);
        this.drag = { source: space, index, over: space.id };
      })
      .on_mouse_move((_event, cx) => {
        if (!this.drag) return;
        const over = this.drag.source.machine === space.machine ? space.id : null;
        if (over === this.drag.over) return;
        this.drag.over = over;
        cx.notify();
      })
      .on_mouse_up("left", (_event, cx) => {
        if (!this.drag) return;
        const { source } = this.drag;
        this.endDrag(cx);
        if (source.id === space.id) run("space.select", { id: space.id });
        else if (source.machine === space.machine) run("space.move", { id: source.id, index: index + 1 });
      })
      .on_mouse_down("right", (_event, cx) => {
        cx.stop_propagation();
        openOverlay({ mod: "menu", kind: "popup", width: 200, height: 260, props: { tab: "space", target: { id: space.id } } });
      })
      .when(index < 9, el => el.child(div().text_size(10).text_color(t.dim).child(String(index + 1))))
      .child(div().max_w(150).truncate().child(space.name))
      .when(signals.length > 0, el => el.child(h_flex().gap(5).items_center().children(
        signals.map(([state]) => {
          const color = t[state] ?? t.dim;
          return h_flex().gap(2).items_center().text_color(color)
            .child(div().size(6).rounded_full()
              .when(state === "idle", dot => dot.border_1().border_color(color))
              .when(state !== "idle", dot => dot.bg(color)))
            .when(counts[state] > 1, badge => badge.child(div().text_size(10).child(String(counts[state]))));
        }))));
  }
}
