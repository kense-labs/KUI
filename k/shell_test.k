import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kui from "./kui";
fn main() {
    var hosts = kgpui::Store<i64> { .. };
    var binding = kui::ShellBinding<i64> { .. };
    var events = kgpui::Emitter<i64, kui::AppShellEvent> { .. };
    let host = hosts.create(1);
    assert(binding.bind_page(events, hosts, host, 99));
    var shell = kui::AppShell { .. };
    let f = shell.shell_frame(kgpui::Rect { 0, 0, 1100, 640 }, true, 0, false);
    assert(f.left && f.right);
    let config = kui::AppShellPreset.Agent.preset();
    shell.activate_shell(events, f, 12, config.items.len);
    let n = events.deliver(hosts) { model, event =>
        match event { Navigate item => { model = item.index; }, _ => { assert(false); }, }
    };
    assert(n == 1);
    let ok = binding.resolve_page(hosts) { model => assert(model == 2); };
    assert(ok);
    var panel = kui::PanelBinding<i64> { .. };
    assert(panel.bind_panel(hosts, host, 99));
    let shown = panel.resolve_panel(hosts) { value => value == 2 };
    assert(shown);
    var views: i64[>..<] = [];
    hosts.flush(views);
    assert(views.len == 1 && views[0] == 99);
    let changed = hosts.change(host) { value => value = 4; };
    assert(changed);
    hosts.flush(views);
    assert(views.len == 1 && views[0] == 99);
    let hidden = panel.resolve_panel(hosts) { value => value == 2 };
    assert(!hidden);
    let old = host;
    events.emit(kui::AppShellEvent.Back);
    let next = hosts.create(3);
    assert(binding.bind_page(events, hosts, next, 99));
    let dropped = events.deliver(hosts) { value, event => assert(false); };
    assert(dropped == 0);
    assert(hosts.destroy(old));
    let replacement = hosts.create(2);
    let stale = panel.resolve_panel(hosts) { value => assert(false); false };
    assert(!stale && replacement.slot == old.slot);
    panel.unbind_panel(hosts);
    binding.unbind(events, hosts);
    for width in [679, 680, 859, 860, 1200] {
        let g = shell.shell_frame(kgpui::Rect { 0, 0, width, 640 }, true, 0, true);
        assert(g.left == (width >= 680) && g.right == (width >= 860) && g.page.w >= 0);
        assert(shell.start_resize(g, 1, 272) == g.left);
        shell.drag_shell(500);
        if g.left { assert(shell.side == 380 && shell.start_resize(g, 1, 0, true)); }
        assert(shell.start_resize(g, 2, width - 360) == g.right);
        shell.drag_shell(0);
        if g.right { assert(shell.panel == 520 && shell.start_resize(g, 2, 0, true)); }
    }
    let v = kgpui::Rect { 0, 0, 1000, 640 };
    let a = shell.shell_frame(v, true, 100, true);
    assert(a.panel.w == 360);
    shell.panel_open = false;
    let closing = shell.shell_frame(v, true, 101, false);
    let moving = shell.shell_frame(v, true, 180, false);
    shell.panel_open = true;
    let reversed = shell.shell_frame(v, true, 180, false);
    assert(closing.animating && moving.panel.w < 360 && reversed.panel.w == moving.panel.w);
    assert(shell.shell_frame(v, true, 181, true).panel.w == 360);
    assert(config.shell_results("").count == 7);
    assert(config.shell_results("PErM").rows[0] == 7);
    assert(config.shell_results("定时", true).rows[0] == 4);
    assert(config.shell_results("定时", false).count == 0);
    shell.menu.open = kui::command_menu;
    let none = config.shell_results("not a command");
    shell.menu.menu_move(none, true);
    assert(shell.menu.menu_option(none) == 0);
    let results = config.shell_results("");
    shell.menu.menu_move(results, true);
    assert(shell.menu.menu_option(results) == 16);
    shell.menu.menu_move(results, false);
    assert(shell.menu.menu_option(results) == 10);
    shell.menu.open = 0;
    var area = kui::WorkArea { .. };
    area.ensure_tab();
    for i in 1..8 {
        area.work_action(shell, events, kui::open_tool + i);
        assert(area.tabs.len == i && area.active == i - 1);
    }
    area.work_action(shell, events, kui::open_tool + 2);
    assert(area.tabs.len == 7 && area.active == 1);
    area.work_action(shell, events, kui::new_work_tab);
    assert(area.tabs.len == 8 && area.active == 7);
    area.work_action(shell, events, kui::next_tab);
    assert(area.active == 0);
    area.work_action(shell, events, kui::previous_tab);
    assert(area.active == 7);
    for i in 8 { area.work_action(shell, events, kui::select_tab + 1); }
    assert(area.tabs.len == 1 && area.tabs[0] == 0 && area.active == 0 && !shell.panel_open);
    shell.layout = kui::AppShellLayout.Flat;
    let flat = shell.shell_frame(v, true, 200, true);
    assert(flat.side.y == 48 && flat.page.y == 48 && flat.page.h == v.h - 48);
    var guide = kui::Guide { .. };
    assert(kui::guide_percent(guide.checks) == 13);
    for i in 1..4 {
        guide.guide_action(kui::guide_step + i);
        assert(kui::guide_percent(guide.checks) == (i + 1) * 25);
    }
    for i in 4 { guide.guide_action(kui::guide_step + i); }
    assert(kui::guide_percent(guide.checks) == 0);
    for i in 3 { guide.guide_action(kui::dismiss_news); }
    assert(guide.news == 0);
    shell.menu.open = kui::command_menu;
    let begin = shell.shell_frame(v, true, 500, false);
    let mid = shell.shell_frame(v, true, 560, false);
    assert(begin.animating && mid.presence > 0 && mid.presence < 1);
    shell.menu.open = 0;
    let end = shell.shell_frame(v, true, 2500, true);
    assert(end.presence == 0 && !end.animating && shell.overlay_id == 0);
    print("AppShell binding, rebind, stale host, geometry and retargeting passed");
}
