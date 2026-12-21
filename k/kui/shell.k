namespace kui;
import kgpui;
import shell_data;
import shell_menu;
import pro;
import theme;
import math;
import std;

enum AppShellLayout { Inset, Flat }
enum AppShellEvent {
    Navigate { index: i64 }, Back, OpenTool { index: i64 }, SidebarCollapsed { collapsed: bool }, PanelOpen { open: bool },
}
struct ShellBinding<T> {
    host: kgpui::Entity<T>, observation: i64, subscription: i64,
}
fn unbind<T>(b: ShellBinding<T>&, events: kgpui::Emitter<T, AppShellEvent>&, hosts: kgpui::Store<T>&) {
    if b.observation != 0 { let removed = hosts.detach(b.observation); }
    if b.subscription != 0 { let removed = events.unsubscribe(b.subscription); }
    b.host = kgpui::Entity<T> { .. };
    b.observation = 0;
    b.subscription = 0;
}
fn bind_page<T>(b: ShellBinding<T>&, events: kgpui::Emitter<T, AppShellEvent>&, hosts: kgpui::Store<T>&, host: kgpui::Entity<T>, view: i64) -> bool {
    if !hosts.alive(host) || view <= 0 { return false; }
    b.unbind(events, hosts);
    b.host = host;
    b.observation = hosts.observe(host, view);
    b.subscription = events.subscribe(hosts, host);
    true
}
// Resolve host content before mutating the shell. No outstanding borrow of
// the store or the shell survives the host callback.
fn resolve_page<T, F>(b: ShellBinding<T>&, hosts: kgpui::Store<T>&) -> bool {
    let host = b.host;
    let value = hosts.read(host);
    guard value else { return false; }
    F(value);
    hosts.alive(host) && b.host.slot == host.slot && b.host.generation == host.generation
}

// The inspector may belong to a separate host. Its observation is independent
// of navigation events, even when the host also provides the main page.
struct PanelBinding<T> { host: kgpui::Entity<T>, observation: i64 }
fn unbind_panel<T>(b: PanelBinding<T>&, hosts: kgpui::Store<T>&) {
    if b.observation != 0 { let removed = hosts.detach(b.observation); }
    b = PanelBinding<T> { .. };
}
fn bind_panel<T>(b: PanelBinding<T>&, hosts: kgpui::Store<T>&, host: kgpui::Entity<T>, view: i64) -> bool {
    if !hosts.alive(host) || view <= 0 { return false; }
    b.unbind_panel(hosts);
    b.host = host;
    b.observation = hosts.observe(host, view);
    true
}
fn resolve_panel<T, F>(b: PanelBinding<T>&, hosts: kgpui::Store<T>&) -> bool {
    let host = b.host;
    let value = hosts.read(host);
    guard value else { return false; }
    let show = F(value);
    show && hosts.alive(host) && b.host.slot == host.slot && b.host.generation == host.generation
}

struct AppShell {
    layout:     AppShellLayout = AppShellLayout.Inset, active: i64, collapsed: bool, mobile: bool,
    work:       bool           = true, panel_open: bool = true, side: f32 = 272, panel: f32 = 360,
    menu:       ShellMenu      = ShellMenu { .. },
    guide:      Guide          = Guide { .. }, chat: bool,
    drag:       i64, origin: f32, initial: f32,
    sidebar:    kgpui::AnimatedValue               = kgpui::AnimatedValue { .. },
    inspector:  kgpui::AnimatedValue               = kgpui::AnimatedValue { .. },
    overlay_id: i64, overlay: kgpui::AnimatedValue = kgpui::AnimatedValue { .. },
    drawer:     kgpui::AnimatedValue               = kgpui::AnimatedValue { .. },
}
struct ShellFrame {
    viewport:  kgpui::Rect, side: kgpui::Rect, page: kgpui::Rect, panel: kgpui::Rect,
    available: bool, compact: bool, rail: bool, left: bool, right: bool, animating: bool, shade: f32, presence: f32,
}
fn inline_panel(width: f32, enabled: bool, available: bool, opened: bool) -> bool {
    width >= 860 && enabled && available && opened
}
fn inline_sidebar(width: f32, collapsed: bool) -> bool {
    width >= 680 && !collapsed
}
fn shell_frame(s: AppShell&, v: kgpui::Rect, has_panel: bool, now: i64, reduced: bool) -> ShellFrame {
    let compact = v.w < 680;
    let wide = v.w >= 860;
    let left = inline_sidebar(v.w, s.collapsed);
    let right = inline_panel(v.w, s.work, has_panel, s.panel_open);
    if !compact { s.mobile = false; }
    if (s.drag == 1 && !left) || (s.drag == 2 && !right) { s.drag = 0; }
    let a = s.sidebar.follow(if left { s.side } else { 48 }, 0.25, now, reduced || s.drag == 1);
    let b = s.inspector.follow(if right { s.panel } else { 0 }, 0.26, now, reduced || s.drag == 2);
    let d = s.drawer.follow(if s.mobile { 1 } else { 0 }, if s.mobile { 0.24 } else { 0.16 }, now, reduced || !compact);
    if s.menu.open != 0 { s.overlay_id = s.menu.open; }
    let opening = s.menu.open != 0;
    let pop = s.overlay.follow(if opening { 1 } else { 0 }, if opening { 0.22 } else { 0.14 }, now, reduced);
    if !opening && !pop.active { s.overlay_id = 0; }
    let shade = clamp(d.value, 0.0, 1.0);
    let rail = !compact && a.value <= 62;
    let sw:     f32 = if compact { 0 } else if rail { 48 } else { a.value };
    let pw:     f32 = if wide && b.value > 1 && has_panel { b.value } else { 0 };
    let header: f32 = if s.layout == AppShellLayout.Flat { 48 } else { 0 };
    let side = if compact { kgpui::Rect { v.x - s.side * (1 - shade), v.y, s.side, v.h } } else { kgpui::Rect { v.x, v.y + header, sw, max(0.0, v.h - header) } };
    let panel = kgpui::Rect { v.x + v.w - pw, v.y + header, pw, max(0.0, v.h - header) };
    let inset = s.layout == AppShellLayout.Inset;
    let top:   f32 = if inset { 8 } else { 0 };
    let start: f32 = if compact { top } else { 0 };
    let end:   f32 = if right { top / 2 } else { top };
    let page = kgpui::Rect { v.x + sw + start, v.y + top + header, max(0.0, v.w - sw - pw - start - end), max(0.0, v.h - 2 * top - header) };
    ShellFrame { v, side, page, panel, has_panel, compact, rail, left, right, a.active || b.active || d.active || pop.active, shade, clamp(pop.value, 0.0, 1.0) }
}
fn start_resize(s: AppShell&, f: ShellFrame, edge: i64, x: f32, twice: bool = false) -> bool {
    if !is_finite(x) || !((edge == 1 && f.left) || (edge == 2 && f.right)) { return false; }
    if twice {
        if edge == 1 { s.side = 272; } else { s.panel = 360; }
        s.drag = 0;
    } else {
        s.drag = edge; s.origin = x; s.initial = if edge == 1 { s.side } else { s.panel };
    }
    true
}
fn drag_shell(s: AppShell&, x: f32) {
    if !is_finite(x) { return; }
    let dx = x - s.origin;
    if s.drag == 1 { s.side = clamp(s.initial + dx, 220.0, 380.0); }
    if s.drag == 2 { s.panel = clamp(s.initial - dx, 280.0, 520.0); }
}
fn activate_shell<T>(s: AppShell&, events: kgpui::Emitter<T, AppShellEvent>&, f: ShellFrame, id: i64, count: i64) {
    if id >= workspace_menu && id <= command_menu {
        s.menu.open = if s.menu.open == id { 0 } else { id };
        s.menu.selected = 0;
        s.drag = 0;
        return;
    }
    if id == dismiss_menu { s.menu.open = 0; return; }
    if s.menu.open == workspace_menu {
        if id >= workspace_option && id < workspace_option + workspaces.len {
            s.menu.workspace = id - workspace_option;
            s.menu.open = 0;
        }
        return;
    }
    if s.menu.open == user_menu {
        if id >= account_option && id < account_option + accounts.len {
            s.menu.open = 0;
            s.mobile = false;
            events.emit(AppShellEvent.Navigate { count + (id - account_option) });
        }
        return;
    }
    if s.menu.open == command_menu && (id < 10 || id - 10 >= count) { return; }
    if id >= dismiss_news && id < changelog { s.guide.guide_action(id); return; }
    if id == 1 {
        if f.compact { s.mobile = !s.mobile; }
        else { s.collapsed = !s.collapsed; events.emit(AppShellEvent.SidebarCollapsed { s.collapsed }); }
    } else if id == 2 && s.work && f.available {
        s.panel_open = !s.panel_open;
        events.emit(AppShellEvent.PanelOpen { s.panel_open });
    } else if id == 3 {
        s.mobile = false; events.emit(AppShellEvent.Back);
    } else if id == 4 { s.mobile = false; }
    else if id >= 10 && id - 10 < count {
        s.menu.open = 0;
        s.active = id - 10;
        s.mobile = false;
        events.emit(AppShellEvent.Navigate { s.active });
    }
}

struct ShellTarget { id: i64, rect: kgpui::Rect }
fn shell_hit(targets: const ShellTarget[:], x: f32, y: f32) -> i64 {
    for i in targets.len {
        let target = targets[targets.len - i - 1];
        if kgpui::inside(target.rect, x, y) { return target.id; }
    }
    0
}
fn shell_button(scene: kgpui::Scene&, targets: ShellTarget[>..<]&, id: i64, r: kgpui::Rect, name: const u8[:], checked: i64 = -1, enabled: bool = true) {
    if r.w <= 0 || r.h <= 0 { return; }
    targets.push(ShellTarget { id, r });
    scene.describe_button(kgpui::Node { id: id, bounds: r, mask: r, active: true, focusable: enabled, enabled: enabled, .. }, name, false, checked);
}
fn shell_icon(scene: kgpui::Scene&, clip: kgpui::Rect, r: kgpui::Rect, icon: ProIcon, ink: kgpui::Color, key: i64) {
    var raster = ProRaster { .. };
    let box = kgpui::Rect { r.x + (r.w - 18) / 2, r.y + (r.h - 18) / 2, 18, 18 };
    assert(raster.paint_cached(icon, scene, clip, box, ink, key));
}
fn shell_label(scene: kgpui::Scene&, clip: kgpui::Rect, r: kgpui::Rect, ink: kgpui::Color, text: const u8[:], size: f32 = 14, ellipsis: bool = false) {
    scene.label(kgpui::intersection(clip, r), r, ink, text, size, true, ellipsis);
}
fn shell_background(s: AppShell, f: ShellFrame, scene: kgpui::Scene&, t: Theme) {
    let flat = s.layout == AppShellLayout.Flat;
    scene.draw(f.viewport, f.viewport, if flat { t.surface } else { t.muted }, kgpui::Paint.Fill { 0 });
    scene.draw(f.viewport, f.page, t.surface, kgpui::Paint.Fill { if flat { 0 } else { 12 } });
    if !flat { scene.draw(f.viewport, f.page, t.border, kgpui::Paint.Stroke { 12, 1 }); }
}
fn shell_chrome(s: AppShell, f: ShellFrame, config: ShellPreset, scene: kgpui::Scene&, targets: ShellTarget[>..<]&, t: Theme, zh: bool = false, back: bool = false, query: const u8[:] = "", user: const u8[:] = "Alex Morgan", email: const u8[:] = "alex@acme.ai", append: bool = false, inbox_count: i64 = -1) {
    if !append { targets.clear(); }
    let v = f.viewport;
    let modal = f.compact && s.mobile;
    let side = f.side;
    let clip = kgpui::intersection(v, side);
    let flat = s.layout == AppShellLayout.Flat;
    if flat {
        let start = if f.compact { 48.0 } else { side.w };
        scene.draw(v, kgpui::Rect { v.x, v.y + 47, v.w, 1 }, t.border, kgpui::Paint.Fill { 0 });
        scene.draw(v, kgpui::Rect { v.x + start - 1, v.y, 1, v.h }, t.border, kgpui::Paint.Fill { 0 });
        scene.shell_label(v, kgpui::Rect { v.x + start + 16, v.y, v.w - start - f.panel.w - 64, 48 }, t.foreground, config.shell_route(s.active, zh), 13);
        if f.panel.w > 0 {
            scene.draw(v, kgpui::Rect { f.panel.x, v.y, 1, v.h }, t.border, kgpui::Paint.Fill { 0 });
        }
    }
    if !modal {
        if f.left { targets.push(ShellTarget { 5, kgpui::Rect { side.x + side.w - 3, v.y, 6, v.h } }); }
        if f.right { targets.push(ShellTarget { 6, kgpui::Rect { f.panel.x - 3, v.y, 6, v.h } }); }
        if f.compact {
            let menu = kgpui::Rect { f.page.x + 10, if flat { v.y + 10 } else { f.page.y + 10 }, 28, 28 };
            scene.shell_button(targets, 1, menu, if zh { "打开菜单" } else { "Open menu" });
            scene.shell_icon(v, menu, ProIcon.SidebarLeft, t.foreground, 701);
        }
        if s.work && f.available {
            let r = kgpui::Rect { v.x + v.w - 46, if flat { v.y + 10 } else { v.y + 12 }, 28, 28 };
            scene.shell_button(targets, 2, r, if zh { "切换工作区" } else { "Toggle panel" }, if s.panel_open { 1 } else { 0 });
            scene.shell_icon(v, r, ProIcon.SidebarRight, t.foreground, 702);
        }
    } else {
        scene.shell_button(targets, 4, v, if zh { "关闭菜单" } else { "Dismiss menu" });
    }
    if f.compact && f.shade <= 0 {
        if s.overlay_id != 0 { s.paint_menu(f, config, scene, targets, t, zh, query, user, email); }
        return;
    }
    if f.compact {
        let alpha = round(f.shade * 0.45 * 255) as u8;
        let shade: u8[4] = [0, 0, 0, alpha]; assert(scene.image_rgba(v, v, 703, alpha, 1, 1, shade));
        scene.draw(v, side, t.surface, kgpui::Paint.Fill { 0 });
        if modal { targets.push(ShellTarget { 0, clip }); }
    }
    let head = if flat && !f.compact { kgpui::Rect { side.x, v.y, side.w, 48 } } else { clip };
    let toggle = kgpui::Rect { side.x + side.w - 38, if flat && !f.compact { v.y + 10 } else { side.y + 18 }, 28, 28 };
    if !f.compact || modal { scene.shell_button(targets, 1, kgpui::intersection(head, toggle), if zh { "切换侧栏" } else { "Toggle sidebar" }); }
    scene.shell_icon(head, toggle, ProIcon.SidebarLeft, t.foreground, 701);
    if !f.rail {
        let title = kgpui::Rect { side.x + 20, toggle.y, side.w - 66, 28 };
        if back { scene.shell_button(targets, 3, kgpui::intersection(head, title), if zh { "返回" } else { "Back" }); }
        else if !f.compact || modal { scene.shell_button(targets, workspace_menu, kgpui::intersection(head, title), if zh { "切换工作区名称" } else { "Switch workspace" }); }
        scene.shell_label(head, title, t.foreground, s.menu.workspace_label(config), 16);
        if !back { scene.shell_icon(head, kgpui::Rect { title.x + title.w - 24, title.y, 24, 28 }, ProIcon.ChevronDown, t.secondary, 704); }
    }
    var y = if flat && !f.compact { side.y + 16 } else { side.y + 64 };
    let nav = kgpui::intersection(clip, kgpui::Rect { side.x, y, side.w, side.y + side.h - 94 - y });
    y -= clamp(s.guide.scroll, 0.0, s.scroll_limit(f, config));
    for i in config.items.len {
        let item = config.items[i];
        if item.heading.len > 0 {
            if !f.rail { scene.shell_label(nav, kgpui::Rect { side.x + 20, y + 4, side.w - 40, 24 }, t.secondary, if zh { item.heading_zh } else { item.heading }, 12); }
            y += 32;
        }
        let r = kgpui::Rect { side.x + 8, y, side.w - 16, 36 };
        let label = if zh { item.zh } else { item.label };
        let region = kgpui::intersection(nav, r);
        if !f.compact || modal { scene.shell_button(targets, 10 + i, region, label, if s.active == i { 1 } else { 0 }); }
        if s.active == i { scene.draw(nav, r, t.border, kgpui::Paint.Fill { 8 }); }
        scene.shell_icon(nav, kgpui::Rect { r.x, y, 32, 36 }, item.icon, t.foreground, 720 + item.icon.pro_range().start);
        if !f.rail {
            scene.shell_label(nav, kgpui::Rect { r.x + 38, y, r.w - 76, 36 }, t.foreground, label);
            let count = if inbox_count >= 0 && item.id == "inbox" { inbox_count } else { item.count };
            if count > 0 { scene.label(nav, kgpui::Rect { r.x + r.w - 34, y, 28, 36 }, t.secondary, str(count), 12); }
        }
        if item.unread { scene.draw(nav, kgpui::Rect { r.x + 25, y + 5, 6, 6 }, t.foreground, kgpui::Paint.Ellipse); }
        y += 37;
    }

    if config.cards && !f.rail && (!f.compact || modal) { s.paint_cards(scene, targets, nav, side, y, t, zh); }
    if !f.compact || modal {
        let account = kgpui::Rect { side.x + 8, side.y + side.h - 50, side.w - 16, 38 };
        let search = kgpui::Rect { side.x + 8, account.y - 40, account.w, 36 };
        scene.shell_button(targets, command_menu, kgpui::intersection(clip, search), if zh { "搜索命令" } else { "Search commands" });
        scene.shell_button(targets, user_menu, kgpui::intersection(clip, account), if zh { "用户菜单" } else { "User menu" });
        scene.shell_icon(clip, kgpui::Rect { search.x, search.y, 32, 36 }, ProIcon.Search, t.secondary, 705);
        scene.shell_icon(clip, kgpui::Rect { account.x, account.y, 32, 38 }, ProIcon.User, t.foreground, 706);
        if !f.rail {
            scene.shell_label(clip, kgpui::Rect { search.x + 38, search.y, search.w - 42, 36 }, t.secondary, if zh { "搜索命令" } else { "Search commands" }, 13);
            scene.shell_label(clip, kgpui::Rect { account.x + 38, account.y, account.w - 42, 38 }, t.foreground, user);
        }
    }
    if s.overlay_id != 0 { s.paint_menu(f, config, scene, targets, t, zh, query, user, email); }
}

fn paint_menu(s: AppShell, f: ShellFrame, config: ShellPreset, scene: kgpui::Scene&, targets: ShellTarget[>..<]&, t: Theme, zh: bool, query: const u8[:], user: const u8[:], email: const u8[:]) {
    let menu = s.menu;
    let v = f.viewport;
    let interactive = menu.open != 0;
    if interactive {
        targets.clear();
        scene.buttons.clear();
        scene.shell_button(targets, dismiss_menu, v, if zh { "关闭" } else { "Dismiss" });
    }
    let command = s.overlay_id == command_menu;
    let account = s.overlay_id == user_menu;
    let results = config.shell_results(query, zh);
    let count = if command { results.count } else { 3 };
    let width:  f32 = max(0.0, min(v.w - 32, if command { 520.0 } else { 248.0 }));
    let top:    f32 = if command { 46 } else if account { 56 } else { 6 };
    let height: f32 = top + count * 32 + 6;
    let x = if command { v.x + (v.w - width) / 2 } else { v.x + 12 };
    let offset: f32 = if command { 72 } else if account { v.h - height - 56 } else { 52 };
    let y = v.y + max(0.0, min(offset + 8 * (1 - f.presence), v.h - height));
    let r = kgpui::Rect { x, y, width, height };
    if command {
        let alpha = round(f.presence * (if t.surface.r == 0 { 115 } else { 41 })) as u8; let shade: u8[4] = [0, 0, 0, alpha];
        assert(scene.image_rgba(v, v, 707, shade[3], 1, 1, shade));
    }
    if interactive { targets.push(ShellTarget { 0, r }); }
    let start = scene.commands.len;
    scene.draw(v, r, t.surface, kgpui::Paint.Fill { 12 });
    scene.draw(v, r, t.border, kgpui::Paint.Stroke { 12, 1 });
    if command {
        scene.shell_icon(v, kgpui::Rect { x + 6, y, 32, 42 }, ProIcon.Search, t.secondary, 705);
        scene.label(v, kgpui::Rect { x + width - 48, y, 44, 42 }, t.secondary, "ESC", 11);
        if interactive { targets.push(ShellTarget { command_input, kgpui::Rect { x + 38, y + 4, max(0.0, width - 88), 34 } }); }
        scene.draw(v, kgpui::Rect { x, y + 42, width, 1 }, t.border, kgpui::Paint.Fill { 0 });
    } else if account {
        scene.shell_label(v, kgpui::Rect { x + 14, y + 6, width - 28, 22 }, t.foreground, user, 13);
        scene.shell_label(v, kgpui::Rect { x + 14, y + 26, width - 28, 20 }, t.secondary, email, 12);
    }
    for i in count {
        let row = kgpui::Rect { x + 6, y + top + 32 * i, width - 12, 30 };
        let index = if command { results.rows[i] } else { i };
        let id = if command { 10 + index } else if account { account_option + i } else { workspace_option + i };
        let label = if command { config.shell_route(index, zh) } else if account { config.shell_route(config.items.len + i, zh) } else { workspaces[i] };
        let selected = !command && !account && label == menu.workspace_label(config);
        if interactive { scene.shell_button(targets, id, kgpui::intersection(v, row), label, if command || account { -1 } else if selected { 1 } else { 0 }); }
        if i == menu.selected { scene.draw(v, row, t.muted, kgpui::Paint.Fill { 7 }); }
        let margin: f32 = if command || account { 36 } else { 10 };
        scene.shell_label(v, kgpui::Rect { row.x + margin, row.y, row.w - margin - 12, 30 }, t.foreground, label, 13);
        if command || account {
            let icons = [ProIcon.Sliders, ProIcon.Grid, ProIcon.Settings];
            let icon = if command { config.items[index].icon } else { icons[i] };
            scene.shell_icon(v, kgpui::Rect { row.x, row.y, 32, 30 }, icon, t.foreground, 720 + icon.pro_range().start);
        }
        if selected { scene.shell_icon(v, kgpui::Rect { row.x + row.w - 32, row.y, 32, 30 }, ProIcon.Check, t.foreground, 708); }
    }
    let reveal = if command { top + (height - top) * f.presence } else { height * f.presence };
    let mask = kgpui::Rect { x, if account { y + height - reveal } else { y }, width, reveal };
    for i in start..scene.commands.len {
        scene.commands[i].clip = kgpui::intersection(scene.commands[i].clip, mask);
    }
}

fn guide_height(s: AppShell, config: ShellPreset, rail: bool) -> f32 {
    if !config.cards || rail { return 0; }
    75 + (if s.guide.news > 0 { 82 } else { 0 }) + (if s.guide.expanded { 112 } else { 0 })
}
fn scroll_limit(s: AppShell, f: ShellFrame, config: ShellPreset) -> f32 {
    var total: f32 = config.items.len * 37;
    for item in config.items { if item.heading.len > 0 { total += 32; } }
    let start: f32 = if s.layout == AppShellLayout.Flat && !f.compact { 16 } else { 64 };
    max(0.0, total + s.guide_height(config, f.rail) + start + 94 - f.side.h)
}
fn scroll_nav(s: AppShell&, f: ShellFrame, config: ShellPreset, dy: f32) {
    if s.menu.open != 0 { return; }
    let limit = s.scroll_limit(f, config);
    s.guide.scroll = clamp(min(limit, s.guide.scroll) + dy, 0.0, limit);
}
fn paint_cards(s: AppShell, scene: kgpui::Scene&, targets: ShellTarget[>..<]&, clip: kgpui::Rect, side: kgpui::Rect, top: f32, t: Theme, zh: bool) {
    let x = side.x + 10;
    let w = side.w - 20;
    var y = top + 4;
    if s.guide.news > 0 {
        let card = kgpui::Rect { x, y, w, 74 };
        scene.draw(clip, card, t.surface, kgpui::Paint.Fill { 11 });
        scene.draw(clip, card, t.border, kgpui::Paint.Stroke { 11, 1 });
        let dismiss = kgpui::Rect { x + w - 30, y + 4, 26, 26 };
        scene.shell_button(targets, dismiss_news, kgpui::intersection(clip, dismiss), if zh { "关闭更新" } else { "Dismiss update" });
        scene.shell_icon(clip, dismiss, ProIcon.Close, t.secondary, 710);
        let title = if s.guide.news > 1 { if zh { "共享文件夹" } else { "Shared folders" } } else if zh { "并行后台运行" } else { "Parallel background runs" };
        scene.shell_label(clip, kgpui::Rect { x + 12, y + 5, w - 44, 28 }, t.foreground, title, 13);
        let link = kgpui::Rect { x + 12, y + 36, w - 24, 28 };
        let label = if zh { "完整更新日志" } else { "Full changelog" };
        scene.shell_button(targets, changelog, kgpui::intersection(clip, link), label);
        scene.shell_label(clip, link, t.secondary, label, 12);
        y += 82;
    }
    let height: f32 = if s.guide.expanded { 179 } else { 67 };
    let card = kgpui::Rect { x, y, w, height };
    scene.draw(clip, card, t.surface, kgpui::Paint.Fill { 11 });
    scene.draw(clip, card, t.border, kgpui::Paint.Stroke { 11, 1 });
    let progress = guide_percent(s.guide.checks);
    let heading = if zh { "快速上手" } else { "Getting started" };
    let head = kgpui::Rect { x, y, w, 63 };
    scene.shell_button(targets, guide_head, kgpui::intersection(clip, head), str(heading, " ", progress, "%"), if s.guide.expanded { 1 } else { 0 });
    scene.shell_label(clip, kgpui::Rect { x + 12, y + 4, w - 44, 24 }, t.foreground, heading, 13);
    scene.shell_icon(clip, kgpui::Rect { x + w - 32, y + 4, 24, 24 }, if s.guide.expanded { ProIcon.ChevronUp } else { ProIcon.ChevronDown }, t.secondary, if s.guide.expanded { 714 } else { 704 });
    scene.shell_label(clip, kgpui::Rect { x + 12, y + 25, w - 24, 23 }, t.secondary, str(progress, if zh { "% 完成 · 开局顺利！" } else { "% done · Great start!" }), 12);
    scene.draw(clip, kgpui::Rect { x + 12, y + 52, w - 24, 4 }, t.border, kgpui::Paint.Fill { 2 });
    scene.draw(clip, kgpui::Rect { x + 12, y + 52, (w - 24) * (max(0.06, progress / 100.0) as f32), 4 }, t.foreground, kgpui::Paint.Fill { 2 });
    if s.guide.expanded {
        for i in 4 {
            let r = kgpui::Rect { x + 8, y + 62 + 28 * i, w - 16, 28 };
            let checked = (s.guide.checks & (1 << i)) != 0;
            let label = if zh { guide_zh[i] } else { guide_labels[i] };
            scene.shell_button(targets, guide_step + i, kgpui::intersection(clip, r), label, if checked { 1 } else { 0 });
            let box = kgpui::Rect { r.x + 4, r.y + 7, 14, 14 };
            scene.draw(clip, box, t.secondary, kgpui::Paint.Stroke { 4, 1 });
            if checked { scene.shell_icon(clip, box, ProIcon.Check, t.foreground, 708); }
            scene.shell_label(clip, kgpui::Rect { r.x + 26, r.y, r.w - 30, 28 }, t.foreground, label, 12);
        }
    }
}

fn shell_control(scene: kgpui::Scene&, targets: ShellTarget[>..<]&, clip: kgpui::Rect, r: kgpui::Rect, id: i64, label: const u8[:], t: Theme, checked: i64 = -1) {
    let hit = kgpui::intersection(clip, r);
    if hit.w <= 0 || hit.h <= 0 { return; }
    scene.shell_button(targets, id, hit, label, checked);
    if checked != 0 { scene.draw(clip, r, if checked == 1 { t.border } else { t.muted }, kgpui::Paint.Fill { 7 }); }
    scene.shell_label(clip, kgpui::Rect { r.x + 10, r.y, r.w - 18, r.h }, t.foreground, label, 13);
}
