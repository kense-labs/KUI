namespace kui;
import shell;
import shell_menu;
import shell_data;
import theme;
import kgpui;
import std;
import math;

let address_input = 200003;
let new_work_tab = 200000;
let previous_tab = 200001;
let next_tab = 200002;
let open_tool = 200010;
let select_tab = 200100;
let work_keys = ["new", "terminal", "browser", "notes", "geo", "tokens", "checklist", "budget"];
let work_titles = ["New tab", "Terminal", "Browser", "Notes", "GEO: Generative Engine...", "Design tokens – naming", "Q3 launch checklist", "Q3 launch budget"];
let work_icons = [ProIcon.Globe, ProIcon.Terminal, ProIcon.Globe, ProIcon.Note, ProIcon.PageDoc, ProIcon.PageDoc, ProIcon.ClipboardDoc, ProIcon.ClipboardDoc];
struct WorkArea { active: i64, tabs: i64[>..<] }
fn ensure_tab(area: WorkArea&) {
    if area.tabs.len == 0 { area.tabs.push(0); area.active = 0; }
}
fn tab_title(tool: i64, zh: bool) -> const u8[:] {
    if zh && tool == 0 { return "新标签页"; }
    if zh && tool == 3 { return "笔记"; }
    work_titles[tool]
}
fn after_close(active: i64, remaining: i64) -> i64 {
    if remaining == 0 { return 0; }
    if active >= remaining { return remaining - 1; }
    active
}
fn choose_tool(area: WorkArea&, tool: i64) {
    area.ensure_tab();
    for i in area.tabs.len {
        if area.tabs[i] == tool { area.active = i; return; }
    }
    if area.tabs[area.active] == 0 { area.tabs[area.active] = tool; }
    else { area.active = area.tabs.len; area.tabs.push(tool); }
}
fn work_action<T>(area: WorkArea&, s: AppShell&, events: kgpui::Emitter<T, AppShellEvent>&, id: i64) {
    area.ensure_tab();
    if id == next_tab || id == previous_tab {
        area.active = menu_step(area.active, area.tabs.len, id == previous_tab);
    } else if id == new_work_tab {
        area.active = area.tabs.len;
        area.tabs.push(0);
        s.panel_open = true;
    } else if id > open_tool && id < open_tool + work_keys.len {
        let tool = id - open_tool;
        area.choose_tool(tool);
        s.panel_open = true;
        events.emit(AppShellEvent.OpenTool { tool });
    } else if id >= select_tab {
        let index = (id - select_tab) / 2;
        if index >= area.tabs.len { return; }
        if (id - select_tab) % 2 == 0 { area.active = index; return; }
        for i in index + 1..area.tabs.len { area.tabs[i - 1] = area.tabs[i]; }
        let removed = area.tabs.pop();
        area.active = after_close(area.active, area.tabs.len);
        if area.tabs.len == 0 {
            area.ensure_tab();
            s.panel_open = false;
            events.emit(AppShellEvent.PanelOpen { false });
        }
    }
}
fn work_lines(scene: kgpui::Scene&, clip: kgpui::Rect, t: Theme, lines: const (const u8[:])[:]) {
    var y = clip.y + 98;
    let limit = max(12, ((clip.w - 42) / 7.5) as! i64);
    for line in lines {
        var start = 0;
        while start < line.len {
            var end = min(line.len, start + limit);
            if end < line.len {
                while end > start && line[end] != ' ' { end--; }
                if end == start {
                    end = start + limit;
                    while end > start && (line[end] & 192) == 128 { end--; }
                }
            }
            shell_label(scene, clip, kgpui::Rect { clip.x + 18, y, clip.w - 36, 21 }, t.secondary, line[start..end], 12);
            y += 21;
            start = end;
            if start < line.len && line[start] == ' ' { start++; }
        }
        y += 9;
    }
}
fn paint_work(area: WorkArea&, s: AppShell, f: ShellFrame, scene: kgpui::Scene&, targets: ShellTarget[>..<]&, t: Theme, zh: bool = false) {
    area.ensure_tab();
    let clip = kgpui::intersection(f.panel, f.viewport);
    if clip.w <= 1 || clip.h <= 0 { return; }
    let x = f.panel.x;
    let y = f.panel.y;
    let width = s.panel;
    let active = area.tabs[area.active];
    let overflow = area.tabs.len > max(1, ((width - 96) / 82) as! i64);
    let inset: f32 = if overflow { 48 } else { 0 };
    if overflow {
        for i in 2 {
            let box = kgpui::Rect { x + 6 + 24 * i, y + 10, 24, 30 };
            let name = if i == 0 { if zh { "上一页" } else { "Previous tab" } } else if zh { "下一页" } else { "Next tab" };
            shell_button(scene, targets, previous_tab + i, kgpui::intersection(clip, box), name);
            shell_icon(scene, clip, box, if i == 0 { ProIcon.ArrowLeft } else { ProIcon.ArrowRight }, t.foreground, 712 + i);
        }
    }
    let slots = max(1, ((width - 96 - inset) / 82) as! i64);
    let visible = min(slots, area.tabs.len);
    let first = min(max(0, area.active - (slots - 1) / 2), area.tabs.len - visible);
    let tab_width = min(146.0, (width - 96 - inset) / visible);
    for j in visible {
        let i = first + j;
        let id = select_tab + 2 * i;
        let label = tab_title(area.tabs[i], zh);
        let r = kgpui::Rect { x + 8 + inset + j * tab_width, y + 10, tab_width - 2, 30 };
        let close = kgpui::Rect { r.x + r.w - 24, r.y, 24, 30 };
        if i == area.active { scene.draw(clip, r, t.border, kgpui::Paint.Fill { 7 }); }
        shell_button(scene, targets, id, kgpui::intersection(clip, kgpui::Rect { r.x, r.y, r.w - 24, r.h }), str(if zh { "标签页 " } else { "Tab " }, label), if area.active == i { 1 } else { 0 });
        shell_label(scene, clip, kgpui::Rect { r.x + 6, r.y, r.w - 30, r.h }, t.foreground, label, 12);
        shell_button(scene, targets, id + 1, kgpui::intersection(clip, close), str(if zh { "关闭标签页 " } else { "Close tab " }, label));
        shell_icon(scene, clip, close, ProIcon.Close, t.secondary, 710);
    }
    let add = kgpui::Rect { x + width - 84, y + 10, 28, 30 };
    shell_button(scene, targets, new_work_tab, kgpui::intersection(clip, add), tab_title(0, zh));
    shell_icon(scene, clip, add, ProIcon.Plus, t.foreground, 711);
    scene.draw(clip, kgpui::Rect { x, y + 50, width, 1 }, t.border, kgpui::Paint.Fill { 0 });
    if active == 0 {
        let address = kgpui::Rect { x + 12, y + 62, width - 24, 32 };
        scene.draw(clip, address, t.surface, kgpui::Paint.Fill { 8 });
        scene.draw(clip, address, t.border, kgpui::Paint.Stroke { 8, 1 });
        let inner = kgpui::intersection(clip, address);
        if inner.w >= 80 && inner.h >= 20 {
            targets.push(ShellTarget { address_input, inner });
            shell_label(scene, clip, kgpui::Rect { x + 24, y + 62, width - 48, 32 }, t.secondary, if zh { "搜索或输入网址" } else { "Search or enter URL" }, 13);
        }
        var top = y + 106;
        for i in 1..work_titles.len {
            if i == 1 || i == 4 {
                let heading = if i == 1 { if zh { "工具" } else { "Tools" } } else if zh { "推荐资料" } else { "Suggested" };
                shell_label(scene, clip, kgpui::Rect { x + 18, top, width - 36, 26 }, t.secondary, heading, 12);
                top += 30;
            }
            let row = kgpui::Rect { x + 12, top, width - 24, 36 };
            let label = tab_title(i, zh);
            shell_button(scene, targets, open_tool + i, kgpui::intersection(clip, row), label);
            let icon = work_icons[i];
            shell_icon(scene, clip, kgpui::Rect { row.x, top, 32, 36 }, icon, t.foreground, 720 + icon.pro_range().start);
            shell_label(scene, clip, kgpui::Rect { x + 50, top, width - 64, 36 }, t.foreground, label, 13);
            top += 40;
        }
    } else {
        shell_label(scene, clip, kgpui::Rect { x + 18, y + 58, width - 36, 32 }, t.foreground, tab_title(active, zh), 15);
        if active == 1 { work_lines(scene, clip, t, ["$ cargo test -p kense-kui", "Compiling kense-kui v0.1.0", "test result: ok. 394 passed; 0 failed", "$ kui doctor — ok: gpui =0.3.10"]); }
        if active == 2 { work_lines(scene, clip, t, ["https://arxiv.org/abs/2611.04102", "GEO: Generative Engine Optimization", "Structured citations and direct quantitative claims raise answer inclusion across LLM retrieval pipelines."]); }
        if active == 3 {
            if zh { work_lines(scene, clip, t, ["随手记", "发布备忘", "周五前确认合作方标志", "与财务同步最新 Q3 预算表"]); }
            else { work_lines(scene, clip, t, ["Scratchpad", "Launch notes:", "• Confirm partner logos before Friday", "• Share updated Q3 spend table with finance"]); }
        }
        if active == 4 { work_lines(scene, clip, t, ["arxiv.org", "GEO: Generative Engine Optimization", "Generative engines synthesize cited answers from structured sources rather than ranking ten blue links.", "Adding verifiable statistics, concise schema headings, and primary quotes improved source visibility by 38% across evaluated benchmarks."]); }
        if active == 5 { work_lines(scene, clip, t, ["notion.so", "Design tokens – naming guide", "Semantic surface roles (--panel, --card, --tray, --chip) decouple product screens from light and dark hex values.", "☑ Audit resting border hairlines in dark mode", "☑ Verify 3:1 keyboard focus rings on inset rows", "☐ Freeze ambient loops under reduced motion"]); }
        if active == 6 { work_lines(scene, clip, t, ["linear.app", "Owner: Alex Morgan · Target window: Thursday 09:00 UTC", "☑ Verify webhook idempotency under retry", "☑ Approve customer migration email draft", "☐ Enable EU model routing fallback", "☐ Publish full changelog note"]); }
        if active == 7 {
            let cells = ["Channel", "Planned", "Committed", "Delta", "Product Hunt & launch video", "$18,000", "$17,400", "-$600", "Partner integrations co-marketing", "$24,500", "$24,500", "$0", "Developer docs & benchmarks", "$12,000", "$11,250", "-$750", "Total", "$54,500", "$53,150", "-$1,350"];
            for i in cells.len {
                let w = (width - 24) / 4;
                let r = kgpui::Rect { x + 12 + (i % 4) * w, y + 98 + (i / 4) * 40, w, 40 };
                scene.draw(clip, r, t.border, kgpui::Paint.Stroke { 0, 1 });
                shell_label(scene, clip, kgpui::Rect { r.x + 4, r.y, w - 8, 40 }, t.foreground, cells[i], 11);
            }
        }
    }
}
