// Drawer — Keyboard-contained side sheet with fixed right edge (viewport overlay or contained stage),
// dimmed scrim, spring slide + reduced-motion Fade crossfade, drag-to-dismiss header,
// Tab focus trap, and Escape/scrim/Close dismissal with focus return to launch trigger.
// Exact 1:1 pure-K port of KUI registry/src/components/drawer.rs
// and apps/story/src/family_story/navigation.rs.

namespace kui_drawer;

import std;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;

enum DrawerEvent {
    None,
    Opened,
    Closed,
}

struct Drawer {
    id_str: const u8[:],
    trigger: const u8[:],
    title: const u8[:],
    open: bool = false,
    is_contained: bool = false,
    slide: kui_ui::Slide = kui_ui::Slide {},
    slide_init: bool = false,
    fade_from: f32 = 0.0,
    fade_to: f32 = 0.0,
    fade_start: f64 = -1.0,
    fade_secs: f32 = 0.16,
    dragging: bool = false,
    drag_start_x: f32 = 0.0,
    drag_last_x: f32 = 0.0,
    drag_last_t: f64 = 0.0,
    drag_vel: f32 = 0.0,
}

fn new(
    id: const u8[:] = "drawer",
    trigger: const u8[:] = "Open details",
    title: const u8[:] = "Project details",
) -> Drawer {
    Drawer {
        id_str: id,
        trigger: trigger,
        title: title,
        open: false,
        is_contained: false,
        slide: kui_ui::slide_new(0.0),
        slide_init: true,
        ..
    }
}

fn contained(dr: Drawer) -> Drawer {
    var out = dr;
    out.is_contained = true;
    out
}

fn fade_sample(dr: const Drawer&, now: f64) -> f32, bool {
    if dr.fade_start < 0.0 {
        return dr.fade_to, false;
    }
    let dt = max(0.0, (now - dr.fade_start) as f32);
    let t = min(1.0, dt / max(0.001, dr.fade_secs));
    let v = dr.fade_from + (dr.fade_to - dr.fade_from) * t;
    return kui_ui::clamp01(v), t < 1.0;
}

fn fade_set(dr: Drawer&, visible: bool, seconds: f32, now: f64) {
    let to: f32 = if visible { 1.0 } else { 0.0 };
    if to == dr.fade_to && dr.fade_start >= 0.0 {
        return;
    }
    let cur, _ = fade_sample(dr, now);
    if cur == to {
        dr.fade_from = to;
        dr.fade_to = to;
        dr.fade_start = -1.0;
        return;
    }
    dr.fade_from = cur;
    dr.fade_to = to;
    dr.fade_start = now;
    dr.fade_secs = max(0.001, seconds);
}

fn set_open(dr: Drawer&, ui: kui_ui::Ui&, open: bool, keyboard_focus: bool = false) -> DrawerEvent {
    if dr.open == open {
        return DrawerEvent.None;
    }
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();
    let base = kui_ui::eid_hash(dr.id_str);
    let launch_id = kui_ui::eid_child(base, "launch");
    let close_id = kui_ui::eid_child(base, "close");

    dr.open = open;
    dr.dragging = false;
    fade_set(dr, open, if open { 0.16 } else { 0.10 }, now);
    if !dr.slide_init {
        dr.slide_init = true;
        dr.slide.reset(if open { 0.0 } else { 1.0 });
    }
    dr.slide.duration(if open { 1.0 } else { 0.0 }, if open { 0.32 } else { 0.22 }, rm);
    if open {
        ui.set_focus(close_id, keyboard_focus);
    } else {
        ui.set_focus(launch_id, keyboard_focus);
    }
    ui.request_animation_frame();
    if open { DrawerEvent.Opened } else { DrawerEvent.Closed }
}

recursive fn collect_tab_stops(ui: const kui_ui::Ui&, idx: i32, out: u64[..64]&) {
    if idx < 0 || idx >= (ui.nodes.len as i32) || out.len >= 64 { return; }
    let node = ui.nodes[idx];
    if node.style.display == kui_ui::Display.None { return; }
    if node.eid != 0 && node.style.tab_index >= 0 && !node.style.disabled {
        out.push(node.eid);
    }
    var c = node.first_child;
    while c >= 0 {
        collect_tab_stops(ui, c, out);
        c = ui.nodes[c].next_sibling;
    }
}

fn fit_w(vw: f32, ideal: f32) -> f32 {
    max(1.0, min(vw - 24.0, ideal))
}

fn render(dr: Drawer&, ui: kui_ui::Ui&, stage_w: f32, stage_h: f32, body: kui_ui::El) -> kui_ui::El, DrawerEvent {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();

    let base = kui_ui::eid_hash(dr.id_str);
    let launch_id = kui_ui::eid_child(base, "launch");
    let scrim_id = kui_ui::eid_child(base, "backdrop");
    let sheet_id = kui_ui::eid_child(base, "sheet");
    let face_id = kui_ui::eid_child(base, "sheet-face");
    let handle_id = kui_ui::eid_child(base, "drag-handle");
    let close_id = kui_ui::eid_child(base, "close");
    let origin_id = kui_ui::eid_child(base, "origin");

    if !dr.slide_init {
        dr.slide_init = true;
        let init_v: f32 = if dr.open { 1.0 } else { 0.0 };
        dr.slide.reset(init_v);
        dr.fade_from = init_v;
        dr.fade_to = init_v;
        dr.fade_start = -1.0;
    }

    let eff_w = if dr.is_contained { max(1.0, stage_w) } else { max(1.0, ui.viewport_w) };
    let eff_h = if dr.is_contained { max(1.0, stage_h) } else { max(1.0, ui.viewport_h) };
    let sheet_w = if dr.is_contained {
        min(352.0, max(1.0, eff_w - 12.0))
    } else {
        fit_w(ui.viewport_w, 384.0)
    };

    var ev = DrawerEvent.None;
    let kb_act = ui.click_from_keyboard;

    // 1. Drag-to-dismiss on header (disabled under reduced motion)
    if dr.open && !rm {
        let handle_b = ui.bounds_of(handle_id);
        let close_b = ui.bounds_of(close_id);
        var ei: i64 = 0;
        while ei < ui.events.len {
            let item = ui.events[ei];
            if item.kind == kui_ui::UiEventKind.MouseDown && item.button == 1 {
                let pt = kui_ui::point(item.x, item.y);
                if handle_b.size.width > 1.0 && handle_b.contains(pt) && !close_b.contains(pt) {
                    dr.dragging = true;
                    dr.drag_start_x = item.x;
                    dr.drag_last_x = item.x;
                    dr.drag_last_t = now;
                    dr.drag_vel = 0.0;
                }
            } else if item.kind == kui_ui::UiEventKind.MouseMove && dr.dragging && ui.mouse_down_left {
                let dt = max(0.001, (now - dr.drag_last_t) as f32);
                let delta = item.x - dr.drag_start_x;
                let shift = if delta < 0.0 { delta * 0.12 } else { delta };
                dr.slide.reset(kui_ui::clampf(1.0 - shift / max(1.0, sheet_w), 0.0, 1.08));
                dr.drag_vel = (item.x - dr.drag_last_x) / dt;
                dr.drag_last_x = item.x;
                dr.drag_last_t = now;
                ui.request_animation_frame();
            } else if item.kind == kui_ui::UiEventKind.MouseUp && item.button == 1 && dr.dragging {
                let distance = item.x - dr.drag_start_x;
                let flick = (now - dr.drag_last_t) < 0.10 && dr.drag_vel > 800.0;
                dr.dragging = false;
                if distance > sheet_w / 3.0 || (distance > 18.0 && flick) {
                    ev = set_open(dr, ui, false, false);
                } else {
                    dr.slide.duration(1.0, 0.25, rm);
                    ui.request_animation_frame();
                }
            }
            ei += 1;
        }
    }

    // 2. Open / Close actions & Escape dismissal
    if ev == DrawerEvent.None {
        if !dr.open && ui.was_clicked(launch_id) {
            ev = set_open(dr, ui, true, kb_act);
        } else if dr.open && ui.key_pressed_named("Escape") {
            ev = set_open(dr, ui, false, true);
        } else if dr.open && ui.was_clicked(close_id) {
            ev = set_open(dr, ui, false, kb_act);
        } else if dr.open && ui.was_clicked(scrim_id) {
            ev = set_open(dr, ui, false, false);
        }
    }

    // 3. Tab / Shift+Tab focus trap inside drawer sheet
    if dr.open && ui.key_pressed_named("Tab") && ui.events_dispatched {
        var trap: u64[..64] = [];
        trap.push(close_id);
        collect_tab_stops(ui, body.idx, trap);

        var shift = false;
        var ti: i64 = 0;
        while ti < ui.events.len {
            let item = ui.events[ti];
            if item.kind == kui_ui::UiEventKind.KeyDown && ui.event_key_name(item) == "Tab" {
                shift = item.shift;
            }
            ti += 1;
        }

        var in_trap = false;
        var fi: i64 = 0;
        while fi < trap.len {
            if ui.focused_eid == trap[fi] {
                in_trap = true;
                break;
            }
            fi += 1;
        }
        if !in_trap && trap.len > 0 {
            let dest = if shift { trap[trap.len - 1] } else { trap[0] };
            ui.set_focus(dest, true);
        }
    }

    // 4. Sample Slide (clamped 0..1.08 for over-drag rubber-band) & Fade (runs under rm!)
    let s_raw, slide_active = dr.slide.value(rm);
    let a = kui_ui::clampf(s_raw, 0.0, 1.08);
    let fade_op, fade_active = fade_sample(dr, now);
    if (!rm && slide_active) || fade_active { ui.request_animation_frame(); }

    // 5. Launch trigger (nav::button style: h(34) px(10) 13px regular; stays mounted under scrim)
    let launch_btn = kui_ui::div(ui)
        .id_u64(launch_id)
        .role(kgpui::Role.Button)
        .aria_label(dr.trigger)
        .expanded(dr.open)
        .tab_index(if dr.open { -1 } else { 0 })
        .h(34.0)
        .px_pad(10.0)
        .flex_none()
        .rounded(r)
        .bg(p.panel)
        .hover_bg(p.hover)
        .active_bg(p.line)
        .border_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .justify_center()
        .gap(6.0)
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(kui_ui::text_el(ui, dr.trigger).text_size(13.0).text_color(p.ink).whitespace_nowrap());

    var root = if dr.is_contained {
        kui_ui::div(ui)
            .id_u64(base)
            .relative()
            .w(eff_w)
            .h(eff_h)
            .rounded(r)
            .overflow_hidden()
            .flex_col()
            .items_center()
            .justify_center()
            .child(launch_btn)
    } else {
        kui_ui::div(ui)
            .id_u64(base)
            .relative()
            .flex_row()
            .child(launch_btn)
    };

    if !dr.open && a < 0.001 && fade_op < 0.001 {
        return root, ev;
    }

    let right_off: f32 = if rm { 0.0 } else { -sheet_w * (1.0 - a) };
    let close_lbl = kui::tr(ui, "Close", "关闭");

    let header = kui_ui::div(ui)
        .id_u64(handle_id)
        .w_full()
        .flex_row()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(kui_ui::text_el(ui, dr.title).text_size(18.0).line_height(25.56).text_color(p.ink))
        .child(
            kui_ui::div(ui)
                .id_u64(close_id)
                .role(kgpui::Role.Button)
                .aria_label(close_lbl)
                .tab_index(if dr.open { 0 } else { -1 })
                .size(32.0)
                .p(0.0)
                .flex_none()
                .rounded(r)
                .hover_bg(p.hover)
                .active_bg(p.line)
                .flex_row()
                .items_center()
                .justify_center()
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui::glyph_icon(ui, kui::Glyph.Close, 16.0, p.secondary))
        );

    var sheet = kui_ui::div(ui)
        .id_u64(sheet_id)
        .role(kgpui::Role.Dialog)
        .aria_label(dr.title)
        .tab_index(-1)
        .absolute()
        .top(0.0)
        .bottom(0.0)
        .right(right_off)
        .w(sheet_w)
        .p(20.0)
        .overflow_y_scroll()
        .opacity(if rm { fade_op } else { 1.0 })
        .flex_col()
        .gap(16.0)
        .child(header)
        .child(body);

    if dr.is_contained {
        sheet = sheet
            .rounded_tl(r).rounded_bl(r)
            .bg(kgpui::transparent_black());
    } else {
        sheet = sheet
            .rounded_tl(r).rounded_bl(r)
            .bg(p.panel)
            .border_1()
            .border_color(p.line);
    }
    ui.nodes[sheet.idx].style.stop_propagation = true;

    let scrim_strength = if rm { fade_op } else { min(1.0, a) };
    var shade = kui_ui::div(ui)
        .id_u64(scrim_id)
        .w(eff_w)
        .h(eff_h)
        .bg(kgpui::black().opacity(0.16 * scrim_strength))
        .overflow_hidden();

    if dr.is_contained {
        // Independent face quad with all 4 corners rounded(r) + border_1() matching Rust drawer-sheet-face!
        let face_right = max(0.0, right_off);
        let face_w = max(0.0, sheet_w + min(0.0, right_off));
        let face_el = kui_ui::div(ui)
            .id_u64(face_id)
            .absolute()
            .top(0.0)
            .bottom(0.0)
            .right(face_right)
            .w(face_w)
            .rounded(r)
            .bg(p.panel)
            .border_1()
            .border_color(p.line)
            .opacity(if rm { fade_op } else { 1.0 });
        shade = shade
            .absolute()
            .inset_0()
            .rounded(r)
            .child(face_el)
            .child(sheet);
        root = root.child(shade);
    } else {
        var ox: f32 = 0.0;
        var oy: f32 = 0.0;
        let ost = ui.states.get(origin_id);
        if ost != null {
            ox = ost.bounds.origin.x;
            oy = ost.bounds.origin.y;
        } else {
            let lb = ui.bounds_of(launch_id);
            if lb.size.width > 0.0 || lb.size.height > 0.0 {
                ox = lb.origin.x;
                oy = lb.origin.y;
            }
        }
        shade = shade
            .overlay()
            .absolute()
            .left(-ox)
            .top(-oy)
            .child(sheet);
        let origin_wrap = kui_ui::div(ui)
            .id_u64(origin_id)
            .absolute()
            .left(0.0)
            .top(0.0)
            .size(0.0)
            .child(shade);
        root = root.child(origin_wrap);
    }

    return root, ev;
}

// --- Session-Isolated Preview Demo (previews[16] + begin_demo) ---

var demo_previews: Drawer[16] = [
    Drawer { id_str: "project-drawer", trigger: "", title: "", is_contained: true };
    16
];

let DEMO_KEYS: (const u8[:])[16] = [
    "demo:drawer:0", "demo:drawer:1", "demo:drawer:2", "demo:drawer:3",
    "demo:drawer:4", "demo:drawer:5", "demo:drawer:6", "demo:drawer:7",
    "demo:drawer:8", "demo:drawer:9", "demo:drawer:10", "demo:drawer:11",
    "demo:drawer:12", "demo:drawer:13", "demo:drawer:14", "demo:drawer:15",
];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let dr .= demo_previews[slot];
    if ui.begin_demo(DEMO_KEYS[slot]) {
        dr = new(
            "project-drawer",
            kui::tr(ui, "Open details", "查看详情"),
            kui::tr(ui, "Project details", "项目详情"),
        ).contained();
    }
    dr.trigger = kui::tr(ui, "Open details", "查看详情");
    dr.title = kui::tr(ui, "Project details", "项目详情");

    let detail_rows: const u8[:][3] = [
        kui::tr(ui, "Owner · Maya Chen", "负责人 · 陈玛雅"),
        kui::tr(ui, "Stage · In review", "阶段 · 审核中"),
        kui::tr(ui, "Next review · October 4", "下次评审 · 10 月 4 日"),
    ];

    var body = kui_ui::div(ui)
        .w_full()
        .flex_col()
        .gap(12.0)
        .child(kui_ui::text_el(ui, kui::tr(ui, "Launch workspace", "发布工作区")).text_size(16.0).line_height(22.72).text_color(p.ink))
        .child(
            kui_ui::text_el(
                ui,
                kui::tr(
                    ui,
                    "Review the owner, release stage, and next review from one place.",
                    "在这里查看负责人、发布阶段和下一次评审。"
                )
            ).text_size(14.0).line_height(19.88).text_color(p.secondary)
        );
    var ri: i64 = 0;
    while ri < 3 {
        body = body.child(
            kui_ui::div(ui).w_full().py_pad(8.0).border_b_1().border_color(p.line)
                .child(kui_ui::text_el(ui, detail_rows[ri]).text_size(13.0).line_height(18.46).text_color(p.ink))
        );
        ri += 1;
    }

    let stage_w = fit_w(ui.viewport_w, 536.0);
    let drawer_el, _ = dr.render(ui, stage_w, 360.0, body);

    kui_ui::div(ui)
        .id("drawer-stage")
        .w(stage_w)
        .h(360.0)
        .rounded(r)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .overflow_hidden()
        .flex_col()
        .items_center()
        .justify_center()
        .child(drawer_el)
}
