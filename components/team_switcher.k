// WorkspacePicker — Find and activate a team without leaving the current workspace,
// plus Create workspace and Join with invite inline views with frame stability,
// Fold animation, route transitions, and full keyboard navigation.
// Exact 1:1 pure-K port of KUI registry/src/components/team_switcher.rs
// and apps/story/src/family_story/operations.rs.

namespace kui_team_switcher;

import std;
import math;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.editor;
import primitives.family;
import primitives.glyph;
import primitives.brand_mark;
import primitives.ops_surface;

const ROW_HEIGHT: f32 = 48.0;
const VISIBLE_ROWS: i64 = 6;

struct Workspace {
    id: u8[..48] = [],
    name: u8[..64] = [],
    plan: u8[..32] = [],
    members: i64 = 1,
    role_en: const u8[:] = "",
    role_zh: const u8[:] = "",
}

enum WorkspaceEventKind {
    None,
    Switch,
    Create,
    Join,
}

struct WorkspaceEvent {
    kind: WorkspaceEventKind = WorkspaceEventKind.None,
    value: u8[..64] = [],
}

enum Mode {
    Search,
    Create,
    Join,
}

struct WorkspacePicker {
    id_str: const u8[:] = "team-switcher",
    teams: Workspace[..32] = [],
    current: i64 = 0,
    open: bool = true,
    mode: Mode = Mode.Search,
    cursor: i64 = 0,
    scroll_top: i64 = 0,
    list_height: f32 = 0.0,
    search: kui::Editor = kui::Editor { id: 0 },
    name_ed: kui::Editor = kui::Editor { id: 0 },
    invite_ed: kui::Editor = kui::Editor { id: 0 },
    editors_init: bool = false,
    route: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    last_event: WorkspaceEvent = WorkspaceEvent {},
}

fn copy32(s: const u8[:]) -> u8[..32] {
    var out: u8[..32] = [];
    var n = min(s.len, 32);
    while n > 0 && n < s.len && (s[n] & 0xc0) == 0x80 { n -= 1; }
    if n > 0 { out.append(s[0..n]); }
    out
}

fn copy48(s: const u8[:]) -> u8[..48] {
    var out: u8[..48] = [];
    var n = min(s.len, 48);
    while n > 0 && n < s.len && (s[n] & 0xc0) == 0x80 { n -= 1; }
    if n > 0 { out.append(s[0..n]); }
    out
}

fn copy64(s: const u8[:]) -> u8[..64] {
    var out: u8[..64] = [];
    var n = min(s.len, 64);
    while n > 0 && n < s.len && (s[n] & 0xc0) == 0x80 { n -= 1; }
    if n > 0 { out.append(s[0..n]); }
    out
}

fn to_lower_ascii(c: u8) -> u8 {
    if c >= 'A' && c <= 'Z' { return c + 32; }
    c
}

fn contains_ci(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    if hay.len < needle.len { return false; }
    var i: i64 = 0;
    while i <= hay.len - needle.len {
        var ok = true;
        var j: i64 = 0;
        while j < needle.len {
            if to_lower_ascii(hay[i + j]) != to_lower_ascii(needle[j]) {
                ok = false;
                break;
            }
            j += 1;
        }
        if ok { return true; }
        i += 1;
    }
    false
}

fn trim_slice(s: const u8[:]) -> const u8[:] {
    var lo: i64 = 0;
    var hi: i64 = s.len;
    while lo < hi && (s[lo] == ' ' || s[lo] == '\t' || s[lo] == '\n' || s[lo] == '\r') { lo += 1; }
    while hi > lo && (s[hi - 1] == ' ' || s[hi - 1] == '\t' || s[hi - 1] == '\n' || s[hi - 1] == '\r') { hi -= 1; }
    s[lo..hi]
}

fn ws_new(
    name: const u8[:],
    plan: const u8[:],
    members: i64,
    role_en: const u8[:],
    role_zh: const u8[:],
) -> Workspace {
    Workspace {
        id: copy48(name),
        name: copy64(name),
        plan: copy32(plan),
        members: members,
        role_en: role_en,
        role_zh: role_zh,
    }
}

fn new(id: const u8[:] = "team-switcher") -> WorkspacePicker {
    WorkspacePicker {
        id_str: id,
        teams: [],
        current: 0,
        open: true,
        mode: Mode.Search,
        cursor: 0,
        scroll_top: 0,
        list_height: 0.0,
        search: kui::editor_new(str(id, "-search"), kui::InputMode.Combobox, "Find a workspace"),
        name_ed: kui::editor_new(str(id, "-name"), kui::InputMode.Single, "e.g. Northwind Labs"),
        invite_ed: kui::editor_new(str(id, "-invite"), kui::InputMode.Single, "Paste a code or invite link"),
        editors_init: true,
        route: kui_ui::phase_clock_new(),
        last_event: WorkspaceEvent {},
    }
}

fn with_teams(wp: WorkspacePicker, list: const Workspace[:]) -> WorkspacePicker {
    var out = wp;
    let n = min(32, list.len);
    out.teams.resize(n, Workspace {});
    var i: i64 = 0;
    while i < n {
        out.teams[i] = list[i];
        i += 1;
    }
    out
}

fn append_team(wp: WorkspacePicker&, team: Workspace) {
    if wp.teams.len >= 32 { return; }
    let n = wp.teams.len;
    wp.teams.resize(n + 1, Workspace {});
    wp.teams[n] = team;
}

fn lookup_ws_brand(name: const u8[:]) -> kui::BrandMark, bool {
    if contains_ci(name, "linear") { return kui::BrandMark.Linear, true; }
    if contains_ci(name, "vercel") { return kui::BrandMark.Vercel, true; }
    if contains_ci(name, "stripe") { return kui::BrandMark.Stripe, true; }
    if contains_ci(name, "figma") { return kui::BrandMark.Figma, true; }
    if contains_ci(name, "supabase") { return kui::BrandMark.Supabase, true; }
    if contains_ci(name, "raycast") { return kui::BrandMark.Raycast, true; }
    if contains_ci(name, "github") { return kui::BrandMark.GitHub, true; }
    if contains_ci(name, "slack") { return kui::BrandMark.Slack, true; }
    if contains_ci(name, "notion") { return kui::BrandMark.Notion, true; }
    if contains_ci(name, "jira") { return kui::BrandMark.Jira, true; }
    return kui::BrandMark.Linear, false;
}

fn utf8_initials(name: const u8[:]) -> u8[..16] {
    var out: u8[..16] = [];
    var words: i64 = 0;
    var in_word = false;
    var off: i64 = 0;
    while off < name.len && words < 2 {
        let cp, nxt = kui_ui::utf8_next(name, off);
        let is_sp = cp == 32 || cp == 9 || cp == 10 || cp == 13;
        if is_sp {
            in_word = false;
        } else if !in_word {
            in_word = true;
            words += 1;
            let span = nxt - off;
            if out.len + span <= 16 {
                out.append(name[off..nxt]);
            }
        }
        if nxt <= off { off += 1; } else { off = nxt; }
    }
    if out.len == 0 { out.append("W"); }
    out
}

fn ops_avatar_el(ui: kui_ui::Ui&, name: const u8[:], idx: i64, size_px: f32, r: f32) -> kui_ui::El {
    let p = kui::paint_get();
    let hues: u32[5] = [0x8a65ac, 0x327982, 0xab6b49, 0x5f71a1, 0x997536];
    kui_ui::div(ui)
        .size(size_px)
        .flex_none()
        .rounded(r)
        .bg(kui_ui::rgb(hues[max(0, idx) % 5]).opacity(0.18))
        .flex_row()
        .items_center()
        .justify_center()
        .child(kui_ui::text_el(ui, utf8_initials(name)).text_size(10.0).text_color(p.ink).whitespace_nowrap())
}

fn workspace_mark(ui: kui_ui::Ui&, name: const u8[:], idx: i64, r: f32, p: kui::Paint) -> kui_ui::El {
    let bm, has_bm = lookup_ws_brand(name);
    if has_bm {
        return kui_ui::div(ui)
            .size(28.0)
            .flex_none()
            .rounded(r)
            .bg(p.stage)
            .flex_row()
            .items_center()
            .justify_center()
            .child(kui::brand_mark_el(ui, bm, 16.0, p.ink));
    }
    ops_avatar_el(ui, name, idx, 28.0, r)
}

fn ops_badge_el(ui: kui_ui::Ui&, text: const u8[:], r: f32) -> kui_ui::El {
    let p = kui::paint_get();
    kui_ui::div(ui)
        .flex_none()
        .px_pad(6.0)
        .py_pad(2.0)
        .rounded(r)
        .bg(p.stage)
        .flex_row()
        .items_center()
        .justify_center()
        .child(kui_ui::text_el(ui, text).text_size(11.0).text_color(p.ink).whitespace_nowrap())
}

fn left_arrow_icon(ui: kui_ui::Ui&, size_px: f32, color: kgpui::Hsla) -> kui_ui::El {
    // Exact PI-radian rotation of Glyph::Arrow ("M5 12 L19 12 M13 6 L19 12 L13 18")
    let svg = "<path d=\"M19 12 L5 12 M11 6 L5 12 L11 18\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>";
    kui_ui::svg_el(ui, svg, size_px, 24.0, color)
}

fn compute_matches(wp: const WorkspacePicker&, chinese: bool, out: i64[32]&) -> i64 {
    let q = trim_slice(wp.search.text_value());
    var n: i64 = 0;
    var i: i64 = 0;
    while i < wp.teams.len && n < 32 {
        let t = wp.teams[i];
        let role = if chinese { t.role_zh } else { t.role_en };
        if q.len == 0 || contains_ci(t.name, q) || contains_ci(t.plan, q) || contains_ci(role, q) {
            out[n] = i;
            n += 1;
        }
        i += 1;
    }
    n
}

fn highlight(wp: WorkspacePicker&, cursor: i64, rows: i64, vis_rows: i64) {
    wp.cursor = cursor;
    if rows > 0 {
        let clamped = max(0, min(rows - 1, cursor));
        if clamped < wp.scroll_top {
            wp.scroll_top = clamped;
        } else if clamped >= wp.scroll_top + vis_rows {
            wp.scroll_top = max(0, clamped - vis_rows + 1);
        }
    }
}

fn close_picker(wp: WorkspacePicker&, ui: kui_ui::Ui&, trigger_id: u64, kb_focus: bool) {
    wp.open = false;
    wp.mode = Mode.Search;
    wp.cursor = 0;
    wp.scroll_top = 0;
    wp.search.set_text("");
    wp.name_ed.set_text("");
    wp.invite_ed.set_text("");
    wp.route.stop();
    ui.set_focus(trigger_id, kb_focus);
}

fn enter_form(wp: WorkspacePicker&, ui: kui_ui::Ui&, m: Mode, rm: bool) {
    if wp.mode == Mode.Create {
        wp.name_ed.set_text("");
    } else if wp.mode == Mode.Join {
        wp.invite_ed.set_text("");
    }
    wp.mode = m;
    wp.route.restart(rm);
    match m {
        Search => { ui.set_focus(wp.search.id, true); },
        Create => { ui.set_focus(wp.name_ed.id, true); },
        Join => { ui.set_focus(wp.invite_ed.id, true); },
    }
    ui.request_animation_frame();
}

fn escape_picker(wp: WorkspacePicker&, ui: kui_ui::Ui&, trigger_id: u64, rm: bool) {
    if wp.mode != Mode.Search {
        enter_form(wp, ui, Mode.Search, rm);
    } else if wp.search.text_value().len > 0 {
        wp.search.set_text("");
        wp.cursor = 0;
        wp.scroll_top = 0;
        ui.set_focus(wp.search.id, true);
    } else {
        close_picker(wp, ui, trigger_id, true);
    }
}

fn pick_team(wp: WorkspacePicker&, ui: kui_ui::Ui&, trigger_id: u64, idx: i64, kb: bool) {
    if idx < 0 || idx >= wp.teams.len { return; }
    wp.current = idx;
    wp.last_event = WorkspaceEvent {
        kind: WorkspaceEventKind.Switch,
        value: copy64(wp.teams[idx].id),
    };
    close_picker(wp, ui, trigger_id, kb);
}

fn submit_form(wp: WorkspacePicker&, ui: kui_ui::Ui&, trigger_id: u64, matches: const i64[32]&, match_n: i64, rm: bool) {
    if !wp.open { return; }
    match wp.mode {
        Create => {
            let v = trim_slice(wp.name_ed.text_value());
            if v.len == 0 { return; }
            wp.last_event = WorkspaceEvent {
                kind: WorkspaceEventKind.Create,
                value: copy64(v),
            };
            close_picker(wp, ui, trigger_id, ui.click_from_keyboard);
        },
        Join => {
            let v = trim_slice(wp.invite_ed.text_value());
            if v.len == 0 { return; }
            wp.last_event = WorkspaceEvent {
                kind: WorkspaceEventKind.Join,
                value: copy64(v),
            };
            close_picker(wp, ui, trigger_id, ui.click_from_keyboard);
        },
        Search => {
            if wp.cursor >= 0 && wp.cursor < match_n {
                pick_team(wp, ui, trigger_id, matches[wp.cursor], true);
            } else if wp.cursor == match_n {
                let q = trim_slice(wp.search.text_value());
                enter_form(wp, ui, Mode.Create, rm);
                if match_n == 0 && q.len > 0 { wp.name_ed.set_text(q); }
            } else {
                enter_form(wp, ui, Mode.Join, rm);
            }
        },
    }
}

fn render(wp: WorkspacePicker&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let base = kui_ui::eid_hash(wp.id_str);
    wp.last_event = WorkspaceEvent {};

    if !wp.editors_init || wp.search.id == 0 {
        wp.search = kui::editor_new(str(wp.id_str, "-search"), kui::InputMode.Combobox, "Find a workspace");
        wp.name_ed = kui::editor_new(str(wp.id_str, "-name"), kui::InputMode.Single, "e.g. Northwind Labs");
        wp.invite_ed = kui::editor_new(str(wp.id_str, "-invite"), kui::InputMode.Single, "Paste a code or invite link");
        wp.editors_init = true;
    }

    let trigger_id = kui_ui::eid_child(base, "workspace");
    let menu_id = kui_ui::eid_child(base, "teams");
    let create_btn_id = kui_ui::eid_child(base, "create");
    let join_btn_id = kui_ui::eid_child(base, "join");
    let back_id = kui_ui::eid_child(base, "back");
    let cancel_id = kui_ui::eid_child(base, "cancel");
    let submit_id = kui_ui::eid_child(base, "submit");
    let list_id = kui_ui::eid_child(base, "teams-list");
    let team_ns = kui_ui::eid_child(base, "team");
    let layer_fold_id = kui_ui::eid_child(base, "workspace-layer");
    let layer_body_id = kui_ui::eid_child(base, "workspace-layer-body");

    // Frame stability calculations matching Rust team_switcher.rs:314-328
    let padding: f32 = 8.0;
    let gap: f32 = 12.0;
    let chrome_height: f32 = 36.0 + 1.0 + 32.0 + gap * 3.0 + (padding + 1.0) * 2.0;
    let wrapped_footer: f32 = if ui.viewport_w < 300.0 { 40.0 } else { 0.0 };
    let list_viewport = kui_ui::clampf(
        ui.viewport_h - chrome_height - 64.0 - wrapped_footer,
        ROW_HEIGHT,
        ROW_HEIGHT * VISIBLE_ROWS,
    );
    let vis_rows = max(1, (list_viewport / ROW_HEIGHT) as i64);

    let trig_b = ui.bounds_of(trigger_id);
    let menu_b = ui.bounds_of(menu_id);
    if wp.open && wp.mode == Mode.Search && menu_b.size.height > 1.0 {
        wp.list_height = menu_b.size.height;
    }

    // 1. Trigger click & outside-click dismissal
    var just_opened = false;
    if ui.was_clicked(trigger_id) {
        if wp.open {
            close_picker(wp, ui, trigger_id, ui.click_from_keyboard);
        } else {
            wp.open = true;
            wp.mode = Mode.Search;
            just_opened = true;
            ui.set_focus(wp.search.id, ui.click_from_keyboard);
            ui.request_animation_frame();
        }
    } else if wp.open && trig_b.size.width > 0.0 && menu_b.size.width > 0.0 && ui.mouse_down_outside2(trig_b, menu_b) {
        close_picker(wp, ui, trigger_id, false);
    }

    wp.search.placeholder = kui::tr(ui, "Find a workspace", "搜索工作区");
    wp.name_ed.placeholder = kui::tr(ui, "e.g. Northwind Labs", "例如，松林工作室");
    wp.invite_ed.placeholder = kui::tr(ui, "Paste a code or invite link", "粘贴邀请码或链接");

    // 2. Active mode input & keyboard handling (skip same-frame keystroke that just opened the menu)
    var handled_escape = false;
    if wp.open && !just_opened {
        match wp.mode {
            Search => {
                // Capture Home/End when search is focused & empty before editor consumes them
                var handled_home_end = false;
                if ui.is_focused(wp.search.id) && wp.search.text_value().len == 0 {
                    var tmp_m: i64[32] = [0; 32];
                    let mn = compute_matches(wp, zh, tmp_m);
                    if ui.key_pressed_named("Home") {
                        highlight(wp, 0, mn, vis_rows);
                        handled_home_end = true;
                    } else if ui.key_pressed_named("End") {
                        highlight(wp, mn + 1, mn, vis_rows);
                        handled_home_end = true;
                    }
                }

                // Ctrl/Cmd + 1..9 quick switch
                var quick_idx: i64 = -1;
                var ei: i64 = 0;
                while ei < ui.events.len {
                    let item = ui.events[ei];
                    if item.kind == kui_ui::UiEventKind.KeyDown && (item.ctrl || item.meta) {
                        let kn = ui.event_key_name(item);
                        if kn.len == 1 && kn[0] >= '1' && kn[0] <= '9' {
                            quick_idx = kn[0] - '1';
                        }
                    }
                    ei += 1;
                }
                if quick_idx >= 0 && quick_idx < wp.teams.len {
                    pick_team(wp, ui, trigger_id, quick_idx, true);
                }

                if wp.open && !handled_home_end {
                    let ev = wp.search.handle_input(ui);
                    var m_after: i64[32] = [0; 32];
                    let mn_after = compute_matches(wp, zh, m_after);
                    match ev {
                        Changed => {
                            wp.cursor = 0;
                            wp.scroll_top = 0;
                        },
                        NavigateDown => {
                            let total_nav = mn_after + 2;
                            if total_nav > 0 {
                                highlight(wp, (wp.cursor + 1) % total_nav, mn_after, vis_rows);
                            }
                        },
                        NavigateUp => {
                            let total_nav = mn_after + 2;
                            if total_nav > 0 {
                                highlight(wp, (wp.cursor + total_nav - 1) % total_nav, mn_after, vis_rows);
                            }
                        },
                        Submitted => submit_form(wp, ui, trigger_id, m_after, mn_after, rm),
                        Cancelled => {
                            escape_picker(wp, ui, trigger_id, rm);
                            handled_escape = true;
                        },
                        _ => {},
                    }
                }

                if wp.open && ui.was_clicked(create_btn_id) {
                    enter_form(wp, ui, Mode.Create, rm);
                } else if wp.open && ui.was_clicked(join_btn_id) {
                    enter_form(wp, ui, Mode.Join, rm);
                }
            },
            Create => {
                let ev = wp.name_ed.handle_input(ui);
                var empty_m: i64[32] = [0; 32];
                match ev {
                    Submitted => submit_form(wp, ui, trigger_id, empty_m, 0, rm),
                    Cancelled => {
                        escape_picker(wp, ui, trigger_id, rm);
                        handled_escape = true;
                    },
                    _ => {},
                }
                if wp.open && (ui.was_clicked(back_id) || ui.was_clicked(cancel_id)) {
                    enter_form(wp, ui, Mode.Search, rm);
                } else if wp.open && ui.was_clicked(submit_id) {
                    submit_form(wp, ui, trigger_id, empty_m, 0, rm);
                }
            },
            Join => {
                let ev = wp.invite_ed.handle_input(ui);
                var empty_m: i64[32] = [0; 32];
                match ev {
                    Submitted => submit_form(wp, ui, trigger_id, empty_m, 0, rm),
                    Cancelled => {
                        escape_picker(wp, ui, trigger_id, rm);
                        handled_escape = true;
                    },
                    _ => {},
                }
                if wp.open && (ui.was_clicked(back_id) || ui.was_clicked(cancel_id)) {
                    enter_form(wp, ui, Mode.Search, rm);
                } else if wp.open && ui.was_clicked(submit_id) {
                    submit_form(wp, ui, trigger_id, empty_m, 0, rm);
                }
            },
        }

        // Menu-level Escape fallback even when focus is on a row or footer button
        if wp.open && !handled_escape && ui.key_pressed_named("Escape") {
            escape_picker(wp, ui, trigger_id, rm);
        }
    }

    // 3. Team row clicks & wheel scrolling anywhere over list_b in Search mode
    if wp.open && wp.mode == Mode.Search {
        var matches: i64[32] = [0; 32];
        let match_n = compute_matches(wp, zh, matches);
        let max_scroll = max(0, match_n - vis_rows);
        let list_b = ui.bounds_of(list_id);
        let over_list = ui.is_hovered(list_id) || (list_b.size.width > 1.0 && list_b.contains(ui.mouse_pos));
        let wy = ui.wheel_delta_y();
        if over_list && abs(wy) > 0.05 && max_scroll > 0 {
            let step: i64 = if wy < 0.0 { max(1, round(-wy / 40.0) as i64) } else { -max(1, round(wy / 40.0) as i64) };
            wp.scroll_top = clamp(wp.scroll_top + step, 0, max_scroll);
        }
        wp.scroll_top = clamp(wp.scroll_top, 0, max_scroll);

        // Non-editor Up/Down fallback when menu is open and focus is on a row
        if !ui.is_focused(wp.search.id) && (match_n + 2) > 0 {
            let total_nav = match_n + 2;
            if ui.key_pressed_named("Down") {
                highlight(wp, (wp.cursor + 1) % total_nav, match_n, vis_rows);
            } else if ui.key_pressed_named("Up") {
                highlight(wp, (wp.cursor + total_nav - 1) % total_nav, match_n, vis_rows);
            }
        }

        let s_end = min(match_n, wp.scroll_top + vis_rows);
        var mi = wp.scroll_top;
        while mi < s_end {
            let tidx = matches[mi];
            let tid = kui_ui::eid_index(team_ns, tidx);
            if ui.was_clicked(tid) {
                pick_team(wp, ui, trigger_id, tidx, ui.click_from_keyboard);
                break;
            }
            mi += 1;
        }
    }

    // 4. Trigger button (ops_surface::item + workspace-name swap_label + aria_expanded)
    let has_teams = wp.teams.len > 0;
    let cur_idx = if has_teams { clamp(wp.current, 0, wp.teams.len - 1) } else { 0 };
    let cur_name: const u8[:] = if has_teams { wp.teams[cur_idx].name } else { kui::tr(ui, "Workspaces", "工作区") };
    var cur_sub: u8[..64] = [];
    if has_teams {
        cur_sub.append(wp.teams[cur_idx].plan);
        cur_sub.append(" · ");
        var mbuf: u8[..24] = [];
        format(mbuf, wp.teams[cur_idx].members);
        cur_sub.append(mbuf);
        cur_sub.append(" ");
        cur_sub.append(kui::tr(ui, "members", "名成员"));
    }

    var trig_copy = kui_ui::div(ui)
        .flex_1()
        .min_w(0.0)
        .flex_col()
        .gap(0.0)
        .child(kui::ops_swap_label(ui, kui_ui::eid_child(base, "workspace-name"), cur_name, 14.0, p.ink, 20.0, true));
    if has_teams {
        trig_copy = trig_copy.child(kui::ops_note(ui, cur_sub).truncate());
    }

    let trigger = kui_ui::div(ui)
        .id_u64(trigger_id)
        .role(kgpui::Role.Button)
        .aria_label(cur_name)
        .expanded(wp.open)
        .tab_index(0)
        .w_full()
        .px_pad(8.0)
        .py_pad(6.0)
        .rounded(r)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .hover_bg(p.hover)
        .flex_row()
        .items_center()
        .gap(8.0)
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(workspace_mark(ui, cur_name, cur_idx, r, p))
        .child(trig_copy)
        .child(kui::glyph_icon(ui, kui::Glyph.Down, 14.0, p.secondary));

    var root = kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .max_w(360.0)
        .flex_col()
        .gap(8.0)
        .child(trigger);

    // 5. Measured-height Fold on "workspace-layer" (0.18s, estimate 360, wrap(8))
    var anim_active = false;
    var fold_a: f32 = if wp.open { 1.0 } else { 0.0 };
    var saved_h: f32 = 360.0;
    let lb = ui.bounds_of(layer_body_id);
    {
        let fs .= ui.state_of(layer_fold_id);
        if !fs.initialized {
            fs.initialized = true;
            fs.primary_slide.reset(fold_a);
            fs.float_val = 360.0;
        }
        if lb.size.height > 1.0 { fs.float_val = lb.size.height; }
        saved_h = max(1.0, fs.float_val);
        fs.primary_slide.duration(if wp.open { 1.0 } else { 0.0 }, 0.18, rm);
        let fv, fa = fs.primary_slide.value(rm);
        fold_a = kui_ui::clamp01(fv);
        if fa { anim_active = true; }
    }

    if !wp.open && fold_a <= 0.001 {
        if anim_active { ui.request_animation_frame(); }
        return root;
    }

    // 6. Route transition animation (0.16s standard_ease, +-6px offset unless rm)
    let age = wp.route.age(rm);
    let progress = if rm || age >= 0.16 { 1.0 } else { kui_ui::standard_ease(kui_ui::clamp01(age / 0.16)) };
    if !rm && age < 0.16 { anim_active = true; }
    let dir: f32 = if wp.mode == Mode.Search { -1.0 } else { 1.0 };
    let slide_x: f32 = if rm { 0.0 } else { dir * 6.0 * (1.0 - progress) };

    var body = kui_ui::div(ui)
        .w_full()
        .min_w(0.0)
        .flex_1()
        .flex_col()
        .gap(gap)
        .relative()
        .left(slide_x)
        .opacity(progress);

    match wp.mode {
        Search => {
            var matches: i64[32] = [0; 32];
            let match_n = compute_matches(wp, zh, matches);
            let max_scroll = max(0, match_n - vis_rows);
            wp.scroll_top = clamp(wp.scroll_top, 0, max_scroll);
            let s_end = min(match_n, wp.scroll_top + vis_rows);

            let search_bar = kui_ui::div(ui)
                .w_full()
                .h(36.0)
                .flex_none()
                .px_pad(8.0)
                .border_b_1()
                .border_color(if ui.is_focus_visible(wp.search.id) { p.ink } else { p.line })
                .flex_row()
                .items_center()
                .gap(8.0)
                .cursor_text()
                .child(kui::glyph_icon(ui, kui::Glyph.Search, 16.0, p.secondary))
                .child(kui::input_line(ui, wp.search, wp.search.placeholder, 13.0, 20.0, p.ink, p.faint, p.bright.opacity(0.18)));

            var list = kui_ui::div(ui)
                .id_u64(list_id)
                .role(kgpui::Role.ListBox)
                .aria_label(kui::tr(ui, "Workspaces", "工作区"))
                .w_full()
                .h(list_viewport)
                .flex_none()
                .overflow_y_scroll()
                .flex_col()
                .gap(0.0)
                .focus_ring(p.focus);

            var mi = wp.scroll_top;
            while mi < s_end {
                let tidx = matches[mi];
                let t = wp.teams[tidx];
                let tid = kui_ui::eid_index(team_ns, tidx);
                let is_cur = tidx == wp.current;
                let is_hi = mi == wp.cursor;

                var row_el = kui_ui::div(ui)
                    .id_u64(tid)
                    .role(kgpui::Role.ListBoxOption)
                    .aria_label(t.name)
                    .selected(is_cur)
                    .tab_index(0)
                    .w_full()
                    .h(ROW_HEIGHT)
                    .flex_none()
                    .px_pad(8.0)
                    .rounded(r)
                    .bg(if is_hi { p.stage } else { kgpui::transparent_black() })
                    .hover_bg(p.hover)
                    .flex_row()
                    .items_center()
                    .gap(8.0)
                    .cursor_pointer()
                    .focus_ring(p.focus)
                    .child(workspace_mark(ui, t.name, tidx, r, p))
                    .child(
                        kui_ui::div(ui)
                            .flex_1()
                            .min_w(0.0)
                            .flex_col()
                            .gap(0.0)
                            .child(kui::ops_title(ui, t.name).truncate())
                            .child(kui::ops_note(ui, t.plan).truncate())
                    )
                    .child(ops_badge_el(ui, kui::tr(ui, t.role_en, t.role_zh), r));
                if is_cur {
                    row_el = row_el.child(kui::glyph_icon(ui, kui::Glyph.Check, 14.0, p.ink));
                }
                list = list.child(row_el);
                mi += 1;
            }

            let create_lbl = kui::tr(ui, "Create workspace", "创建工作区");
            let join_lbl = kui::tr(ui, "Join with invite", "使用邀请加入");
            let footer = kui_ui::div(ui)
                .w_full()
                .flex_row()
                .flex_wrap()
                .items_center()
                .gap(8.0)
                .child(
                    kui::ops_text_action(ui, create_btn_id, create_lbl, false)
                        .when(wp.cursor == match_n) { it.bg(p.stage) }
                )
                .child(
                    kui::ops_text_action(ui, join_btn_id, join_lbl, false)
                        .when(wp.cursor == match_n + 1) { it.bg(p.stage) }
                );

            body = body
                .child(search_bar)
                .child(list)
                .child(kui::ops_divider(ui))
                .child(footer);
        },
        Create => {
            let draft = trim_slice(wp.name_ed.text_value());
            let ready = draft.len > 0;
            let preview_name = if ready { draft } else { kui::tr(ui, "Untitled workspace", "未命名工作区") };
            let submit_lbl = kui::tr(ui, "Create workspace", "创建工作区");

            var submit_btn = kui::ops_text_action(ui, submit_id, submit_lbl, true);
            if !ready {
                submit_btn = submit_btn.opacity(0.45).cursor(kgpui::CursorStyle.Arrow).tab_index(-1);
            }

            body = body
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .flex_row()
                        .items_center()
                        .gap(8.0)
                        .child(
                            kui::ops_action(ui, back_id, kui::tr(ui, "Back to workspaces", "返回工作区列表"), false)
                                .size(30.0)
                                .child(left_arrow_icon(ui, 15.0, p.secondary))
                        )
                        .child(kui::ops_title(ui, submit_lbl))
                )
                .child(kui::ops_divider(ui))
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .flex_row()
                        .items_center()
                        .gap(8.0)
                        .child(ops_avatar_el(ui, preview_name, wp.teams.len, 36.0, r))
                        .child(
                            kui_ui::div(ui)
                                .flex_1()
                                .min_w(0.0)
                                .flex_col()
                                .gap(0.0)
                                .child(kui_ui::text_el(ui, preview_name).text_size(14.0).text_color(p.ink).truncate())
                                .child(kui::ops_note(ui, kui::tr(ui, "Team plan · You are the owner", "Team 方案 · 你是所有者")))
                        )
                )
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .flex_col()
                        .gap(6.0)
                        .child(kui::ops_title(ui, kui::tr(ui, "Workspace name", "工作区名称")))
                        .child(
                            kui_ui::div(ui)
                                .w_full()
                                .h(36.0)
                                .px_pad(8.0)
                                .rounded(r)
                                .bg(p.panel)
                                .border_1()
                                .border_color(if ui.is_focus_visible(wp.name_ed.id) { p.ink } else { p.line })
                                .flex_row()
                                .items_center()
                                .cursor_text()
                                .child(kui::input_line(ui, wp.name_ed, wp.name_ed.placeholder, 13.0, 20.0, p.ink, p.faint, p.bright.opacity(0.18)))
                        )
                )
                .child(kui_ui::div(ui).flex_1())
                .child(kui::ops_divider(ui))
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .flex_row()
                        .flex_wrap()
                        .justify_end()
                        .gap(8.0)
                        .child(kui::ops_text_action(ui, cancel_id, kui::tr(ui, "Cancel", "取消"), false))
                        .child(submit_btn)
                );
        },
        Join => {
            let ready = trim_slice(wp.invite_ed.text_value()).len > 0;
            let submit_lbl = kui::tr(ui, "Join workspace", "加入工作区");

            var submit_btn = kui::ops_text_action(ui, submit_id, submit_lbl, true);
            if !ready {
                submit_btn = submit_btn.opacity(0.45).cursor(kgpui::CursorStyle.Arrow).tab_index(-1);
            }

            body = body
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .flex_row()
                        .items_center()
                        .gap(8.0)
                        .child(
                            kui::ops_action(ui, back_id, kui::tr(ui, "Back to workspaces", "返回工作区列表"), false)
                                .size(30.0)
                                .child(left_arrow_icon(ui, 15.0, p.secondary))
                        )
                        .child(kui::ops_title(ui, submit_lbl))
                )
                .child(kui::ops_divider(ui))
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .flex_col()
                        .gap(6.0)
                        .child(kui::ops_title(ui, kui::tr(ui, "Invite code or link", "邀请码或邀请链接")))
                        .child(
                            kui_ui::div(ui)
                                .w_full()
                                .h(36.0)
                                .px_pad(8.0)
                                .rounded(r)
                                .bg(p.panel)
                                .border_1()
                                .border_color(if ui.is_focus_visible(wp.invite_ed.id) { p.ink } else { p.line })
                                .flex_row()
                                .items_center()
                                .cursor_text()
                                .child(kui::input_line(ui, wp.invite_ed, wp.invite_ed.placeholder, 13.0, 20.0, p.ink, p.faint, p.bright.opacity(0.18)))
                        )
                )
                .child(
                    kui::ops_note(
                        ui,
                        kui::tr(
                            ui,
                            "Use the code or link from your workspace invitation.",
                            "粘贴工作区邀请中提供的邀请码或链接。"
                        )
                    )
                )
                .child(kui_ui::div(ui).flex_1())
                .child(kui::ops_divider(ui))
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .flex_row()
                        .flex_wrap()
                        .justify_end()
                        .gap(8.0)
                        .child(kui::ops_text_action(ui, cancel_id, kui::tr(ui, "Cancel", "取消"), false))
                        .child(submit_btn)
                );
        },
    }

    let eff_min_h = if wp.mode == Mode.Search {
        chrome_height + list_viewport
    } else {
        max(chrome_height + list_viewport, wp.list_height)
    };

    let menu = kui_ui::div(ui)
        .id_u64(menu_id)
        .w_full()
        .min_h(eff_min_h)
        .p(padding)
        .rounded(r)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(gap)
        .child(body);

    let layer_inner = kui_ui::div(ui)
        .id_u64(layer_body_id)
        .w_full()
        .flex_none()
        .child(menu);

    var layer_shell = kui_ui::div(ui)
        .w_full()
        .flex_none()
        .mt(-8.0 * (1.0 - fold_a))
        .opacity(fold_a)
        .child(layer_inner);
    if fold_a < 0.999 {
        layer_shell = layer_shell.h(saved_h * fold_a).overflow_hidden();
    }

    if anim_active { ui.request_animation_frame(); }
    root.child(layer_shell)
}

// --- Session-Isolated Preview Demo (previews[16] + begin_demo) ---

struct TeamDemoState {
    wp: WorkspacePicker = WorkspacePicker {},
    has_info: bool = false,
    info_prefix_en: const u8[:] = "",
    info_prefix_zh: const u8[:] = "",
    info_name: u8[..64] = [],
}

var demo_previews: TeamDemoState[16] = [TeamDemoState {}; 16];

let DEMO_KEYS: (const u8[:])[16] = [
    "demo:team-switcher:0", "demo:team-switcher:1", "demo:team-switcher:2", "demo:team-switcher:3",
    "demo:team-switcher:4", "demo:team-switcher:5", "demo:team-switcher:6", "demo:team-switcher:7",
    "demo:team-switcher:8", "demo:team-switcher:9", "demo:team-switcher:10", "demo:team-switcher:11",
    "demo:team-switcher:12", "demo:team-switcher:13", "demo:team-switcher:14", "demo:team-switcher:15",
];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let ds .= demo_previews[slot];
    if ui.begin_demo(DEMO_KEYS[slot]) {
        let defaults: Workspace[8] = [
            ws_new("Linear", "Enterprise", 214, "Admin", "管理员"),
            ws_new("Vercel", "Pro", 38, "Owner", "所有者"),
            ws_new("Stripe", "Enterprise", 1240, "Member", "成员"),
            ws_new("Figma", "Organization", 96, "Member", "成员"),
            ws_new("Supabase", "Team", 52, "Billing", "账务"),
            ws_new("Raycast", "Pro", 24, "Guest", "访客"),
            ws_new("Design systems", "Team", 18, "Member", "成员"),
            ws_new("Platform", "Team", 32, "Admin", "管理员"),
        ];
        ds.wp = new("team-switcher");
        ds.wp.teams.resize(8, Workspace {});
        var ti: i64 = 0;
        while ti < 8 {
            ds.wp.teams[ti] = defaults[ti];
            ti += 1;
        }
        ds.has_info = false;
        ds.info_prefix_en = "";
        ds.info_prefix_zh = "";
        ds.info_name.resize(0);
    }

    let picker_el = ds.wp.render(ui);

    match ds.wp.last_event.kind {
        Switch => {
            var disp = ds.wp.last_event.value;
            var i: i64 = 0;
            while i < ds.wp.teams.len {
                if ds.wp.teams[i].id == ds.wp.last_event.value {
                    disp = ds.wp.teams[i].name;
                    break;
                }
                i += 1;
            }
            ds.has_info = true;
            ds.info_prefix_en = "Workspace";
            ds.info_prefix_zh = "工作区";
            ds.info_name = disp;
        },
        Create => {
            let nm = ds.wp.last_event.value;
            append_team(ds.wp, ws_new(nm, "Team", 1, "Owner", "所有者"));
            ds.wp.current = ds.wp.teams.len - 1;
            ds.has_info = true;
            ds.info_prefix_en = "Created workspace";
            ds.info_prefix_zh = "已创建工作区";
            ds.info_name = nm;
        },
        Join => {
            let nm = kui::tr(ui, "Invited workspace", "受邀工作区");
            append_team(ds.wp, ws_new(nm, "Team", 1, "Member", "成员"));
            ds.wp.current = ds.wp.teams.len - 1;
            ds.has_info = true;
            ds.info_prefix_en = "Joined demo workspace";
            ds.info_prefix_zh = "已加入示例工作区";
            ds.info_name = copy64(nm);
        },
        _ => {},
    }

    var wrap = kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .gap(8.0)
        .child(picker_el);
    if ds.has_info {
        wrap = wrap.child(
            kui::ops_note(ui, str(kui::tr(ui, ds.info_prefix_en, ds.info_prefix_zh), " · ", ds.info_name))
        );
    }
    wrap
}
