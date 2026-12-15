// SheetStack — A stack of navigable sheets using stacked bottom sheets or centered
// dialogs (Auto / Sheets / Dialogs) with depth scaling, drag-to-dismiss, Back pop, Close all, and Reset.
// Source-to-source pure-K port of KUI registry/src/components/sheet_stack.rs
// and apps/story/src/extra_story/media.rs.

namespace kui_sheet_stack;

import std;
import math;
import engine.color;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;
import primitives.portraits;

enum SheetStackPresentation {
    Auto,
    Sheet,
    Dialog,
}

struct SheetLink {
    target_idx: i64 = -1,
    id: const u8[:] = "",
    label: const u8[:] = "",
}

struct SheetPage {
    id: const u8[:] = "",
    title: const u8[:] = "",
    description: const u8[:] = "",
    links: SheetLink[..16] = [],
}

struct SheetStackChanged {
    depth: i64 = 0,
    changed: bool = false,
}

struct Drag {
    active: bool = false,
    start_y: f32 = 0.0,
    origin: f32 = 0.0,
    last_y: f32 = 0.0,
    last_time: f64 = 0.0,
    speed: f32 = 0.0,
}

struct SheetStack {
    id_str: const u8[:] = "sheet-stack",
    trigger: const u8[:] = "Open settings",
    back_label: const u8[:] = "Back",
    close_label: const u8[:] = "Close all",
    presentation: SheetStackPresentation = SheetStackPresentation.Auto,
    depth: i64 = 0,
    sub_page: i64 = 1,
    pages: SheetPage[..16] = [],
    stack: i64[..16] = [],
    show_launcher_context: bool = false,
    launcher_name: const u8[:] = "",
    launcher_role: const u8[:] = "",
    launcher_portrait: i64 = 0,
    pending_anim: i64 = 0,        // 0=none, 1=push, 2=pop, 3=close, 4=pres_reset
    pending_focus_eid: u64 = 0,
}

fn pres_to_i64(pr: SheetStackPresentation) -> i64 {
    match pr {
        Auto => 0,
        Sheet => 1,
        Dialog => 2,
    }
}

fn pres_from_i64(v: i64) -> SheetStackPresentation {
    if v == 1 { return SheetStackPresentation.Sheet; }
    if v == 2 { return SheetStackPresentation.Dialog; }
    SheetStackPresentation.Auto
}

fn is_dialog_mode(pr: SheetStackPresentation, stage_w: f32) -> bool {
    pr == SheetStackPresentation.Dialog || (pr == SheetStackPresentation.Auto && stage_w >= 640.0)
}

// Exact port of Rust sheet_frame(width, height, depth, dialog)
fn sheet_frame(width: f32, height: f32, depth: i64, dialog: bool) -> f32, f32, f32, f32, bool {
    let d: f32 = depth;
    if dialog {
        let panel_w = kui_ui::clampf(width - 32.0, 1.0, 440.0);
        let panel_h = max(160.0, height - 80.0 - 14.0 * d);
        let left = (width - panel_w) * 0.5;
        let top = (height - panel_h) * 0.5 - 14.0 * d;
        return left, top, panel_w, panel_h, true;
    }
    let panel_w = kui_ui::clampf(width, 1.0, 560.0);
    let panel_h = max(160.0, height - 20.0 - 10.0 * d);
    let left = (width - panel_w) * 0.5;
    let top = height - panel_h - 10.0 * d;
    return left, top, panel_w, panel_h, false;
}

fn link_new(id: const u8[:], label: const u8[:]) -> SheetLink {
    SheetLink { target_idx: -1, id: id, label: label }
}

fn page_new(id: const u8[:], title: const u8[:], description: const u8[:]) -> SheetPage {
    SheetPage { id: id, title: title, description: description, links: [] }
}

fn with_link(pg: SheetPage, id: const u8[:], label: const u8[:]) -> SheetPage {
    var out = pg;
    out.links.push(link_new(id, label));
    out
}

fn new(
    id: const u8[:] = "sheet-stack",
    trigger: const u8[:] = "Open settings",
    back_label: const u8[:] = "Back",
    close_label: const u8[:] = "Close all",
) -> SheetStack {
    SheetStack {
        id_str: id,
        trigger: trigger,
        back_label: back_label,
        close_label: close_label,
        presentation: SheetStackPresentation.Auto,
        depth: 0,
        sub_page: 1,
        pages: [],
        stack: [],
        show_launcher_context: false,
        launcher_name: "",
        launcher_role: "",
        launcher_portrait: 0,
        pending_anim: 0,
        pending_focus_eid: 0,
    }
}

fn add_page(ss: SheetStack&, pg: SheetPage) {
    let n = ss.pages.len;
    ss.pages.resize(n + 1, SheetPage {});
    ss.pages[n] = pg;
}

fn with_launcher(ss: SheetStack&, name: const u8[:], role_txt: const u8[:], portrait_idx: i64 = 0) {
    ss.show_launcher_context = true;
    ss.launcher_name = name;
    ss.launcher_role = role_txt;
    ss.launcher_portrait = portrait_idx;
}

fn set_presentation(ss: SheetStack&, pr: SheetStackPresentation) {
    if ss.presentation != pr {
        ss.presentation = pr;
        ss.pending_anim = 4;
    }
}

fn find_page(ss: const SheetStack&, id: const u8[:]) -> i64 {
    var i: i64 = 0;
    while i < ss.pages.len {
        if ss.pages[i].id == id { return i; }
        i += 1;
    }
    -1
}

fn sync_legacy_fields(ss: SheetStack&) {
    ss.depth = ss.stack.len;
    if ss.stack.len >= 2 {
        ss.sub_page = ss.stack[ss.stack.len - 1];
    }
}

fn ensure_default_pages(ss: SheetStack&, ui: const kui_ui::Ui&) {
    if ss.pages.len > 0 { return; }
    var p0 = page_new(
        "account",
        kui::tr(ui, "Settings", "设置"),
        kui::tr(ui, "Manage your workspace settings", "管理工作区设置"),
    );
    p0.links.push(link_new("notifications", kui::tr(ui, "Notifications", "通知设置")));
    p0.links.push(link_new("privacy", kui::tr(ui, "Privacy", "隐私设置")));
    let p1 = page_new(
        "notifications",
        kui::tr(ui, "Notifications", "通知设置"),
        kui::tr(ui, "Choose how to receive updates", "选择接收更新的方式"),
    );
    let p2 = page_new(
        "privacy",
        kui::tr(ui, "Privacy", "隐私设置"),
        kui::tr(ui, "Manage account visibility", "管理账户可见性"),
    );
    ss.add_page(p0);
    ss.add_page(p1);
    ss.add_page(p2);
}

fn link_eid(base: u64, page_idx: i64, link_idx: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_index(kui_ui::eid_child(base, "stack-link"), page_idx), link_idx)
}

fn push(ss: SheetStack&, id: const u8[:]) -> bool {
    let idx = ss.find_page(id);
    if idx < 0 { return false; }
    var existing: i64 = -1;
    var i: i64 = 0;
    while i < ss.stack.len {
        if ss.stack[i] == idx { existing = i; break; }
        i += 1;
    }
    if existing >= 0 {
        ss.stack.resize(existing + 1, 0);
    } else {
        ss.stack.push(idx);
    }
    ss.sync_legacy_fields();
    ss.pending_anim = 1;
    let base = kui_ui::eid_hash(ss.id_str);
    ss.pending_focus_eid = kui_ui::eid_child(base, "stack-close");
    true
}

fn pop(ss: SheetStack&) -> bool {
    if ss.stack.len == 0 { return false; }
    let closed = ss.stack[ss.stack.len - 1];
    ss.stack.resize(ss.stack.len - 1, 0);
    ss.sync_legacy_fields();
    let base = kui_ui::eid_hash(ss.id_str);
    if ss.stack.len > 0 {
        ss.pending_anim = 2;
        let parent = ss.stack[ss.stack.len - 1];
        let closed_id = ss.pages[closed].id;
        var found_link: i64 = -1;
        var li: i64 = 0;
        while li < ss.pages[parent].links.len {
            if ss.pages[parent].links[li].id == closed_id {
                found_link = li;
                break;
            }
            li += 1;
        }
        if found_link >= 0 {
            ss.pending_focus_eid = link_eid(base, parent, found_link);
        } else {
            ss.pending_focus_eid = kui_ui::eid_child(base, "stack-close");
        }
    } else {
        ss.pending_anim = 3;
        ss.pending_focus_eid = kui_ui::eid_child(base, "stack-open");
    }
    true
}

fn close(ss: SheetStack&) {
    if ss.stack.len == 0 { return; }
    ss.stack.resize(0, 0);
    ss.sync_legacy_fields();
    ss.pending_anim = 3;
    let base = kui_ui::eid_hash(ss.id_str);
    ss.pending_focus_eid = kui_ui::eid_child(base, "stack-open");
}

fn stack_len(ss: const SheetStack&) -> i64 { ss.stack.len }

fn mouse_down_pos_in(ui: const kui_ui::Ui&, b: kui_ui::Bounds) -> f32, f32, bool {
    var i: i64 = 0;
    while i < ui.events.len {
        let ev = ui.events[i];
        if ev.kind == kui_ui::UiEventKind.MouseDown && b.contains(kui_ui::point(ev.x, ev.y)) {
            return ev.x, ev.y, true;
        }
        i += 1;
    }
    return 0.0, 0.0, false;
}

fn tab_key_state(ui: const kui_ui::Ui&) -> bool, bool {
    var i: i64 = 0;
    while i < ui.events.len {
        let ev = ui.events[i];
        if ev.kind == kui_ui::UiEventKind.KeyDown && ui.event_key_name(ev) == "Tab" {
            return true, ev.shift;
        }
        i += 1;
    }
    return false, false;
}

fn render(ss: SheetStack&, ui: kui_ui::Ui&, stage_w: f32, stage_h: f32) -> kui_ui::El, SheetStackChanged {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    ss.ensure_default_pages(ui);

    // Sync legacy depth/sub_page if caller mutated them directly
    if ss.stack.len == 0 && ss.depth > 0 && ss.pages.len > 0 {
        ss.stack.push(0);
        if ss.depth >= 2 && ss.sub_page >= 0 && ss.sub_page < ss.pages.len {
            ss.stack.push(ss.sub_page);
        }
    } else if ss.stack.len > 0 && ss.depth == 0 {
        ss.stack.resize(0, 0);
    }

    let base = kui_ui::eid_hash(ss.id_str);
    let open_id = kui_ui::eid_child(base, "stack-open");
    let scrim_id = kui_ui::eid_child(base, "sheet-stack-layer");
    let back_id = kui_ui::eid_child(base, "stack-back");
    let close_id = kui_ui::eid_child(base, "stack-close");
    let handle_id = kui_ui::eid_child(base, "stack-handle");
    let anim_id = kui_ui::eid_child(base, "anim");
    let drag_vel_id = kui_ui::eid_child(base, "drag-vel");
    let front_card_id = kui_ui::eid_index(kui_ui::eid_child(base, "stack-sheet"), 0);

    var ev = SheetStackChanged { depth: ss.stack.len, changed: false };
    let as_dialog = is_dialog_mode(ss.presentation, stage_w);

    // Handle interactions
    if ss.stack.len == 0 {
        if ui.was_clicked(open_id) && ss.pages.len > 0 {
            if ss.push(ss.pages[0].id) {
                ev = SheetStackChanged { depth: ss.stack.len, changed: true };
            }
        }
    } else {
        let front_idx = ss.stack[ss.stack.len - 1];
        let front_bounds = ui.bounds_of(front_card_id);
        let handle_bounds = ui.bounds_of(handle_id);

        // Drag-to-dismiss on handle
        var dragging = false;
        var drag_origin: f32 = 0.0;
        var drag_start_y: f32 = 0.0;
        var drag_last_y: f32 = 0.0;
        var drag_last_t: f64 = 0.0;
        var drag_speed: f32 = 0.0;
        {
            let hst .= ui.state_of(handle_id);
            dragging = hst.bool_val;
            drag_start_y = hst.float_val;
            drag_origin = hst.float_val2;
        }
        {
            let vst .= ui.state_of(drag_vel_id);
            drag_last_y = vst.float_val;
            drag_speed = vst.float_val2;
            drag_last_t = vst.clock.start_secs;
        }

        // Check mouse down on handle (using exact MouseDown event coordinates)
        let _, md_y, md_hit = mouse_down_pos_in(ui, handle_bounds);
        if !dragging && md_hit {
            dragging = true;
            drag_start_y = md_y;
            {
                let rs .= ui.state_of(anim_id);
                let cur_off, _ = rs.secondary_slide.value(rm);
                drag_origin = cur_off;
            }
            drag_last_y = md_y;
            drag_last_t = kui_ui::now_secs();
            drag_speed = 0.0;
            {
                let hst .= ui.state_of(handle_id);
                hst.bool_val = true;
                hst.float_val = drag_start_y;
                hst.float_val2 = drag_origin;
            }
            {
                let vst .= ui.state_of(drag_vel_id);
                vst.float_val = drag_last_y;
                vst.float_val2 = 0.0;
                vst.clock.start_secs = drag_last_t;
            }
        }

        if dragging {
            var released = !ui.mouse_down_left;
            var ei: i64 = 0;
            while ei < ui.events.len {
                let uev = ui.events[ei];
                if uev.kind == kui_ui::UiEventKind.MouseMove {
                    let now_t = kui_ui::now_secs();
                    let dt = max(0.001, (now_t - drag_last_t) as f32);
                    drag_speed = (uev.y - drag_last_y) / dt;
                    drag_last_y = uev.y;
                    drag_last_t = now_t;
                    let delta = drag_origin + (uev.y - drag_start_y);
                    let next_off = if delta < 0.0 { delta * 0.12 } else { delta };
                    let rs .= ui.state_of(anim_id);
                    rs.secondary_slide.reset(next_off);
                } else if uev.kind == kui_ui::UiEventKind.MouseUp {
                    released = true;
                }
                ei += 1;
            }
            if released {
                let hst .= ui.state_of(handle_id);
                hst.bool_val = false;
                let fresh = (kui_ui::now_secs() - drag_last_t) < 0.10;
                let _, _, _, fh, _ = sheet_frame(stage_w, stage_h, 0, as_dialog);
                let rs .= ui.state_of(anim_id);
                let cur_off, _ = rs.secondary_slide.value(rm);
                if cur_off > 0.35 * fh || (fresh && drag_speed > 450.0 && cur_off > 16.0) {
                    if ss.pop() {
                        ev = SheetStackChanged { depth: ss.stack.len, changed: true };
                    }
                } else {
                    rs.secondary_slide.duration(0.0, 0.44, rm);
                }
            } else {
                let vst .= ui.state_of(drag_vel_id);
                vst.float_val = drag_last_y;
                vst.float_val2 = drag_speed;
                vst.clock.start_secs = drag_last_t;
            }
        } else {
            // Normal clicks & keyboard inside front sheet
            var handled_click = false;
            if ui.was_clicked(close_id) {
                ss.close();
                ev = SheetStackChanged { depth: 0, changed: true };
                handled_click = true;
            } else if ss.stack.len > 1 && ui.was_clicked(back_id) {
                if ss.pop() {
                    ev = SheetStackChanged { depth: ss.stack.len, changed: true };
                }
                handled_click = true;
            } else if ui.key_pressed_named("Escape") {
                if ss.pop() {
                    ev = SheetStackChanged { depth: ss.stack.len, changed: true };
                }
                handled_click = true;
            } else {
                // Check front page links
                var li: i64 = 0;
                while li < ss.pages[front_idx].links.len {
                    let lid = link_eid(base, front_idx, li);
                    if ui.was_clicked(lid) {
                        if ss.push(ss.pages[front_idx].links[li].id) {
                            ev = SheetStackChanged { depth: ss.stack.len, changed: true };
                        }
                        handled_click = true;
                        break;
                    }
                    li += 1;
                }
            }

            // Scrim click closes stack (only when click is outside front sheet panel)
            if !handled_click && ui.was_clicked(scrim_id) && !ui.mouse_down_in(front_bounds) {
                ss.close();
                ev = SheetStackChanged { depth: 0, changed: true };
                handled_click = true;
            }

            // Tab / Shift+Tab focus trap inside front dialog:
            // engine dispatch_events already stepped focus; if focus escaped front sheet ring, wrap it back in.
            if !handled_click && ss.stack.len > 0 {
                let tab_hit, is_shift = tab_key_state(ui);
                if tab_hit {
                    let cur_front = ss.stack[ss.stack.len - 1];
                    var ring: u64[>..] = [];
                    if ss.stack.len > 1 { ring.push(back_id); }
                    ring.push(close_id);
                    var li2: i64 = 0;
                    while li2 < ss.pages[cur_front].links.len {
                        ring.push(link_eid(base, cur_front, li2));
                        li2 += 1;
                    }
                    if ring.len > 0 {
                        var in_ring = false;
                        var ri: i64 = 0;
                        while ri < ring.len {
                            if ui.is_focused(ring[ri]) { in_ring = true; break; }
                            ri += 1;
                        }
                        if !in_ring {
                            let next_pos: i64 = if is_shift { ring.len - 1 } else { 0 };
                            ui.set_focus(ring[next_pos], true);
                        }
                    }
                }
            }
        }
    }

    // Apply pending focus restoration
    if ss.pending_focus_eid != 0 {
        ui.set_focus(ss.pending_focus_eid, true);
        ss.pending_focus_eid = 0;
    }

    // Two slides matching Rust: transition (primary_slide) & offset (secondary_slide)
    var active_t: f32 = if ss.stack.len > 0 { 1.0 } else { 0.0 };
    var offset_v: f32 = 0.0;
    var anim_active = false;
    if ss.pending_anim == 3 || ss.pending_anim == 4 {
        let hst .= ui.state_of(handle_id);
        hst.bool_val = false;
    }
    {
        let rs .= ui.state_of(anim_id);
        if !rs.initialized {
            rs.initialized = true;
            rs.primary_slide.reset(active_t);
            rs.secondary_slide.reset(0.0);
        }
        if ss.pending_anim == 1 {
            // push
            rs.secondary_slide.reset(if as_dialog { 18.0 } else { stage_h + 24.0 });
            rs.secondary_slide.duration(0.0, 0.44, rm);
            rs.primary_slide.duration(1.0, if as_dialog { 0.20 } else { 0.30 }, rm);
        } else if ss.pending_anim == 2 {
            // pop to parent
            let peek: f32 = if as_dialog { 14.0 } else { 10.0 };
            rs.secondary_slide.reset(-peek);
            rs.secondary_slide.duration(0.0, 0.42, rm);
            rs.primary_slide.duration(1.0, if as_dialog { 0.20 } else { 0.30 }, rm);
        } else if ss.pending_anim == 3 {
            // close to empty
            rs.primary_slide.duration(0.0, 0.24, rm);
        } else if ss.pending_anim == 4 {
            // presentation changed
            rs.secondary_slide.reset(0.0);
        } else {
            // Keep target synced if depth changed externally
            let target_a: f32 = if ss.stack.len > 0 { 1.0 } else { 0.0 };
            let dur_a: f32 = if ss.stack.len > 0 { (if as_dialog { 0.20 } else { 0.30 }) } else { 0.24 };
            rs.primary_slide.duration(target_a, dur_a, rm);
        }
        ss.pending_anim = 0;

        let a_raw, aa = rs.primary_slide.value(rm);
        let o_raw, oa = rs.secondary_slide.value(rm);
        active_t = kui_ui::clamp01(a_raw);
        offset_v = o_raw;
        anim_active = aa || oa;
    }
    if anim_active { ui.request_animation_frame(); }

    let launch_bg = if ss.show_launcher_context { p.bright } else { p.panel };
    let launch_fg = if ss.show_launcher_context { p.inverse } else { p.ink };
    let launch_hover = if ss.show_launcher_context { p.primary_hover(0.14) } else { p.hover };
    let launch_btn = kui_ui::div(ui)
        .id_u64(open_id)
        .role(kgpui::Role.Button)
        .aria_label(ss.trigger)
        .tab_index(0)
        .h(38.0).px_pad(16.0).flex_none()
        .rounded(r).bg(launch_bg).hover_bg(launch_hover)
        .border_1().border_color(p.line)
        .flex_row().items_center().justify_center()
        .cursor_pointer().focus_ring(p.focus)
        .child(kui_ui::text_el(ui, ss.trigger).text_size(14.0).font_medium().text_color(launch_fg).whitespace_nowrap());

    var launcher = kui_ui::div(ui).flex_col().items_center().gap(12.0);
    if ss.show_launcher_context {
        let ctx_box = kui_ui::div(ui)
            .flex_col().items_center().gap(5.0)
            .child(kui::collection_portrait(ui, ss.launcher_portrait, 64.0))
            .child(kui_ui::text_el(ui, ss.launcher_name).text_size(16.0).font_medium().text_color(p.ink))
            .child(kui_ui::text_el(ui, ss.launcher_role).text_size(12.0).text_color(p.secondary));
        launcher = launcher.child(ctx_box);
    }
    launcher = launcher.child(launch_btn);

    var stage = kui_ui::div(ui)
        .id_u64(base)
        .relative()
        .w(stage_w).max_w(522.0).h(stage_h)
        .rounded(r).bg(p.panel).border_1().border_color(p.line)
        .overflow_hidden()
        .flex_col().items_center().justify_center()
        .child(launcher);

    // Keep overlay mounted while stack is non-empty OR close fade-out is still active
    if ss.stack.len > 0 || active_t >= 0.001 {
        let veil: f32 = if ui.dark_mode { 0.56 } else { 0.32 };
        let dim: f32 = if ui.dark_mode { 0.34 } else { 0.16 };

        var layers = kui_ui::div(ui)
            .id_u64(scrim_id)
            .overlay()
            .absolute().inset_0()
            .rounded(r)
            .bg(kgpui::black().opacity(active_t * veil))
            .overflow_hidden();

        // Render deepest layer first up to front layer (depth = 0)
        var pos: i64 = 0;
        while pos < ss.stack.len {
            let depth_from_front = ss.stack.len - 1 - pos;
            let page_idx = ss.stack[pos];
            let page = ss.pages[page_idx];
            let is_front = depth_from_front == 0;
            let d_f: f32 = depth_from_front;

            let f_left, f_top, f_w, f_h, f_dialog = sheet_frame(stage_w, stage_h, depth_from_front, as_dialog);
            let scale: f32 = if rm { 1.0 } else { 1.0 - 0.05 * d_f };
            let px_left = f_left + f_w * (1.0 - scale) * 0.5;
            var py_top = f_top + f_h * (1.0 - scale) * 0.5;
            if is_front {
                py_top += offset_v;
            }
            let pw = max(1.0, f_w * scale);
            let ph = max(1.0, f_h * scale);

            let card_id = kui_ui::eid_index(kui_ui::eid_child(base, "stack-sheet"), depth_from_front);
            var sheet = kui_ui::div(ui)
                .id_u64(card_id)
                .absolute().left(px_left).top(py_top).w(pw).h(ph)
                .bg(p.panel).border_1().border_color(p.line).shadow_lg()
                .flex_col();
            if f_dialog {
                sheet = sheet.rounded(r);
            } else {
                sheet = sheet.rounded_tl(r).rounded_tr(r);
            }

            if is_front {
                sheet = sheet
                    .overflow_y_scroll()
                    .role(kgpui::Role.Dialog)
                    .aria_label(page.title);

                // Interactive drag handle pill (36x5)
                let drag_bar = kui_ui::div(ui)
                    .id_u64(handle_id)
                    .w_full().pt(8.0).pb(2.0).flex_row().items_center().justify_center()
                    .cursor_pointer()
                    .child(kui_ui::div(ui).w(36.0).h(5.0).rounded_full().bg(p.faint));
                sheet = sheet.child(drag_bar);

                var lead = kui_ui::div(ui).flex_row().items_center().min_w(0.0);
                if ss.stack.len > 1 {
                    let parent_idx = ss.stack[ss.stack.len - 2];
                    let parent_title = ss.pages[parent_idx].title;
                    let back_aria = str(ss.back_label, " ", parent_title);
                    lead = lead.child(
                        kui_ui::div(ui)
                            .id_u64(back_id)
                            .role(kgpui::Role.Button)
                            .aria_label(back_aria)
                            .tab_index(0)
                            .h(36.0).pl(4.0).pr(10.0).gap(2.0).flex_none().rounded_full().hover_bg(p.hover)
                            .flex_row().items_center().cursor_pointer().focus_ring(p.focus)
                            .child(
                                kui_ui::text_el(ui, parent_title)
                                    .text_size(14.0).line_height(20.0).text_color(p.secondary).whitespace_nowrap()
                            )
                    );
                }

                let close_btn = kui_ui::div(ui)
                    .id_u64(close_id)
                    .role(kgpui::Role.Button)
                    .aria_label(ss.close_label)
                    .tab_index(0)
                    .size(36.0).flex_none().rounded_full().bg(p.tray).hover_bg(p.hover)
                    .flex_row().items_center().justify_center()
                    .cursor_pointer().focus_ring(p.focus)
                    .child(kui::glyph_icon(ui, kui::Glyph.Close, 16.0, p.secondary));

                let header = kui_ui::div(ui)
                    .relative()
                    .w_full().min_h(52.0).px_pad(10.0).pt(6.0).pb(2.0)
                    .flex_row().items_center().justify_between().gap(8.0)
                    .child(lead)
                    .child(
                        kui_ui::div(ui)
                            .absolute().left(72.0).right(72.0).top(14.0)
                            .flex_row().justify_center()
                            .child(
                                kui_ui::text_el(ui, page.title)
                                    .text_size(16.0).line_height(22.0).font_medium().text_color(p.ink)
                                    .text_center().whitespace_nowrap()
                            )
                    )
                    .child(close_btn);

                sheet = sheet
                    .child(header)
                    .child(
                        kui_ui::div(ui).w_full().px_pad(24.0).pb(4.0).flex_row().justify_center()
                            .child(
                                kui_ui::text_el(ui, page.description)
                                    .text_size(14.0).line_height(20.0).text_color(p.secondary).text_center()
                            )
                    );

                if page.links.len > 0 {
                    var links_col = kui_ui::div(ui)
                        .w_full().px_pad(16.0).py_pad(14.0)
                        .flex_col().gap(12.0);
                    var li: i64 = 0;
                    while li < page.links.len {
                        let lnk = page.links[li];
                        let lid = link_eid(base, page_idx, li);
                        links_col = links_col.child(
                            kui_ui::div(ui)
                                .id_u64(lid).role(kgpui::Role.Button).aria_label(lnk.label).tab_index(0)
                                .w_full().h(44.0).px_pad(12.0).rounded(r).bg(p.panel).hover_bg(p.hover)
                                .border_1().border_color(p.line)
                                .flex_row().items_center().justify_between().gap(12.0)
                                .cursor_pointer().focus_ring(p.focus)
                                .child(
                                    kui_ui::text_el(ui, lnk.label)
                                        .text_size(14.0).line_height(20.0).font_medium().text_color(p.ink)
                                        .flex_1().min_w(0.0).truncate()
                                )
                                .child(
                                    kui_ui::div(ui).size(16.0).flex_none().flex_row().items_center().justify_center()
                                        .child(kui::glyph_icon(ui, kui::Glyph.Arrow, 16.0, p.secondary))
                                )
                        );
                        li += 1;
                    }
                    sheet = sheet.child(links_col);
                }
            } else {
                // Background layer: scrim FIRST, then 18px secondary title
                sheet = sheet
                    .overflow_hidden()
                    .child(
                        kui_ui::div(ui).absolute().inset_0().bg(kgpui::black().opacity(min(2.0, d_f) * 0.5 * dim))
                    )
                    .child(
                        kui_ui::div(ui).w_full().px_pad(16.0).pt(12.0)
                            .child(kui_ui::text_el(ui, page.title).text_size(18.0).font_medium().text_color(p.secondary))
                    );
            }

            layers = layers.child(sheet);
            pos += 1;
        }

        stage = stage.child(layers);
    }

    return stage, ev;
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let sid = kui_ui::eid_hash("demo:sheet-stack");
    let reset_id = kui_ui::eid_child(sid, "sheet-reset");

    var ss = new(
        "settings-stack",
        kui::tr(ui, "Open settings", "打开设置"),
        kui::tr(ui, "Back", "返回"),
        kui::tr(ui, "Close all", "全部关闭"),
    );
    ss.with_launcher(
        "Emma Collins",
        kui::tr(ui, "Product designer · Studio team", "产品设计师 · 工作室团队"),
        0,
    );
    ss.ensure_default_pages(ui);

    {
        let rs .= ui.state_of(sid);
        if rs.initialized {
            let d = rs.int_val & 0x3;
            let sp = (rs.int_val >> 2) & 0x3;
            let pr = (rs.int_val >> 4) & 0x3;
            ss.presentation = pres_from_i64(pr);
            if d >= 1 {
                ss.stack.push(0);
            }
            if d >= 2 {
                let sub = if sp >= 1 && sp <= 2 { sp } else { 1 };
                ss.stack.push(sub);
            }
            ss.sync_legacy_fields();
        } else {
            rs.initialized = true;
        }
    }

    let mode_lbls: (const u8[:])[3] = [
        kui::tr(ui, "Auto", "自动"),
        kui::tr(ui, "Sheets", "面板"),
        kui::tr(ui, "Dialogs", "对话框"),
    ];
    var m: i64 = 0;
    while m < 3 {
        let mid = kui_ui::eid_index(kui_ui::eid_child(sid, "sheet-mode"), m);
        if ui.was_clicked(mid) {
            ss.set_presentation(pres_from_i64(m));
        }
        m += 1;
    }
    if ui.was_clicked(reset_id) {
        ss.close();
        ss.set_presentation(SheetStackPresentation.Auto);
    }

    let pad_x: f32 = if ui.viewport_w < 460.0 { 16.0 } else { 20.0 };
    let pad_y: f32 = if ui.viewport_w < 460.0 { 22.0 } else { 56.0 };
    let stage_w = min(522.0, max(240.0, ui.viewport_w - pad_x * 2.0));
    let stage_el, _ = ss.render(ui, stage_w, 565.0);

    {
        let rs .= ui.state_of(sid);
        let sub = if ss.stack.len >= 2 { ss.stack[1] } else { 1 };
        rs.int_val = (ss.stack.len & 0x3)
            | ((sub & 0x3) << 2)
            | ((pres_to_i64(ss.presentation) & 0x3) << 4);
    }

    var modes = kui_ui::div(ui).w_full().flex_row().flex_wrap().items_center().gap(6.0);
    let cur_m = pres_to_i64(ss.presentation);
    m = 0;
    while m < 3 {
        let mid = kui_ui::eid_index(kui_ui::eid_child(sid, "sheet-mode"), m);
        let sel = m == cur_m;
        modes = modes.child(
            kui_ui::div(ui)
                .id_u64(mid).role(kgpui::Role.Button).aria_label(mode_lbls[m])
                .aria_toggled(if sel { kgpui::Toggled.True } else { kgpui::Toggled.False }).tab_index(0)
                .h(34.0).px_pad(12.0).flex_none().rounded(r)
                .bg(if sel { p.panel } else { p.stage }).hover_bg(p.hover)
                .border_1().border_color(if sel { p.faint } else { p.line })
                .flex_row().items_center().cursor_pointer().focus_ring(p.focus)
                .child(kui_ui::text_el(ui, mode_lbls[m]).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap())
        );
        m += 1;
    }
    let reset_lbl = kui::tr(ui, "Reset", "重置");
    modes = modes.child(
        kui_ui::div(ui)
            .id_u64(reset_id).role(kgpui::Role.Button).aria_label(reset_lbl).tab_index(0)
            .h(34.0).px_pad(12.0).flex_none().rounded(r).bg(p.stage).hover_bg(p.hover)
            .border_1().border_color(p.line)
            .flex_row().items_center().cursor_pointer().focus_ring(p.focus)
            .child(kui_ui::text_el(ui, reset_lbl).text_size(14.0).font_medium().text_color(p.secondary).whitespace_nowrap())
    );

    kui_ui::div(ui)
        .w_full().px_pad(pad_x).py_pad(pad_y).bg(p.stage)
        .flex_row().justify_center()
        .child(
            kui_ui::div(ui)
                .w(stage_w).max_w(522.0)
                .flex_col().gap(12.0)
                .child(stage_el)
                .child(modes)
        )
}
