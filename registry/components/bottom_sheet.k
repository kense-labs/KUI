// BottomSheet — A bottom-anchored sheet with variable snap detents, rubber-band drag,
// velocity projection/dismiss, veil scrim, Escape, focus restore, and Tab focus trap.
// Source-to-source pure-K port of KUI registry/src/components/bottom_sheet.rs
// and apps/story/src/extra_story/media.rs.

namespace kui_bottom_sheet;

import std;
import math;
import kgpui;
import engine.color;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;

enum BottomSheetEventKind {
    None,
    Opened,
    Closed,
    Snapped,
}

struct BottomSheetEvent {
    kind: BottomSheetEventKind = BottomSheetEventKind.None,
    snap_fraction: f32 = 0.0,
}

fn is_finite_f32(v: f32) -> bool {
    v == v && abs(v) < 1e30
}

// Upward travel past the tallest detent approaches 120px and never reaches it.
fn rubber(dist_in: f32) -> f32 {
    let d = max(0.0, dist_in);
    (1.0 - 1.0 / (d * 0.55 / 120.0 + 1.0)) * 120.0
}

// Full dim at the tallest detent, 0.78 at the lowest, and none when closed.
fn veil(current: f32, low: f32, top: f32) -> f32 {
    if current >= low {
        let span = max(0.0001, top - low);
        let t = kui_ui::clamp01((top - current) / span);
        return 1.0 - 0.22 * t;
    }
    if low <= 0.0 { return 0.0; }
    0.78 * kui_ui::clamp01(current / low)
}

struct BottomSheet {
    id_str: const u8[:] = "bottom-sheet",
    trigger: const u8[:] = "Open",
    title: const u8[:] = "Sheet",
    open: bool = false,
    snap: i64 = 0,
    is_contained: bool = true,
    height: kui_ui::Slide = kui_ui::Slide {},
    fade: kui_ui::Slide = kui_ui::Slide {},
    dragging: bool = false,
    drag_start_y: f32 = 0.0,
    drag_origin: f32 = 0.0,
    drag_last_y: f32 = 0.0,
    drag_last_time: f64 = 0.0,
    drag_speed: f32 = 0.0,
    drag_moved: bool = false,
    detents: f32[>..] = [],
}

fn new(
    id: const u8[:] = "bottom-sheet",
    trigger: const u8[:] = "View trip details",
    title: const u8[:] = "Lisbon, 3 nights",
) -> BottomSheet {
    var bs = BottomSheet {
        id_str: id,
        trigger: trigger,
        title: title,
        open: false,
        snap: 0,
        is_contained: true,
        height: kui_ui::slide_new(0.0),
        fade: kui_ui::slide_new(0.0),
        ..
    };
    bs.detents.push(0.45);
    bs.detents.push(0.92);
    bs
}

fn contained(bs: BottomSheet&, on: bool = true) {
    bs.is_contained = on;
}

fn with_detents(bs: BottomSheet&, vals: const f32[:]) {
    var clean: f32[>..] = [];
    var i: i64 = 0;
    while i < vals.len {
        let v = vals[i];
        if is_finite_f32(v) && v > 0.0 && v <= 1.0 {
            clean.push(v);
        }
        i += 1;
    }
    // Insertion sort ascending
    var si: i64 = 1;
    while si < clean.len {
        let key = clean[si];
        var sj = si - 1;
        while sj >= 0 && clean[sj] > key {
            clean[sj + 1] = clean[sj];
            sj -= 1;
        }
        clean[sj + 1] = key;
        si += 1;
    }
    // Deduplicate
    bs.detents.resize(0);
    var di: i64 = 0;
    while di < clean.len {
        if bs.detents.len == 0 || abs(clean[di] - bs.detents[bs.detents.len - 1]) > 0.0001 {
            bs.detents.push(clean[di]);
        }
        di += 1;
    }
    if bs.detents.len == 0 {
        bs.detents.push(0.6);
    }
    bs.snap = clamp(bs.snap, 0, bs.detents.len - 1);
}

fn current_detent(bs: const BottomSheet&) -> f32 {
    if bs.detents.len == 0 { return 0.6; }
    bs.detents[clamp(bs.snap, 0, bs.detents.len - 1)]
}

fn set_open(bs: BottomSheet&, open: bool, ui: kui_ui::Ui&, rm: bool) -> BottomSheetEvent {
    if bs.open == open { return BottomSheetEvent {}; }
    let base = kui_ui::eid_hash(bs.id_str);
    let launch_id = kui_ui::eid_child(base, "sheet-launch");
    let close_id = kui_ui::eid_child(base, "sheet-close");
    bs.open = open;
    bs.dragging = false;
    bs.fade.duration(if open { 1.0 } else { 0.0 }, 0.16, rm);
    bs.height.duration(if open { current_detent(bs) } else { 0.0 }, if open { 0.40 } else { 0.30 }, rm);
    if open {
        ui.set_focus(close_id, false);
        return BottomSheetEvent { kind: BottomSheetEventKind.Opened, snap_fraction: current_detent(bs) };
    }
    ui.set_focus(launch_id, false);
    BottomSheetEvent { kind: BottomSheetEventKind.Closed, snap_fraction: 0.0 }
}

fn set_snap(bs: BottomSheet&, idx: i64, rm: bool) -> BottomSheetEvent {
    if bs.detents.len == 0 { return BottomSheetEvent {}; }
    let clamped = clamp(idx, 0, bs.detents.len - 1);
    let frac = bs.detents[clamped];
    bs.height.duration(frac, 0.40, rm);
    if bs.snap != clamped {
        bs.snap = clamped;
        return BottomSheetEvent { kind: BottomSheetEventKind.Snapped, snap_fraction: frac };
    }
    BottomSheetEvent {}
}

fn render(
    bs: BottomSheet&,
    ui: kui_ui::Ui&,
    stage_w: f32,
    stage_h: f32,
    body: kui_ui::El,
) -> kui_ui::El, BottomSheetEvent {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();
    let base = kui_ui::eid_hash(bs.id_str);
    let launch_id = kui_ui::eid_child(base, "sheet-launch");
    let scrim_id = kui_ui::eid_child(base, "sheet-backdrop");
    let sheet_id = kui_ui::eid_child(base, "bottom-sheet");
    let handle_id = kui_ui::eid_child(base, "sheet-drag");
    let close_id = kui_ui::eid_child(base, "sheet-close");

    if bs.detents.len == 0 {
        bs.detents.push(0.45);
        bs.detents.push(0.92);
    }
    let span_px = max(1.0, stage_h);
    let low_detent = bs.detents[0];
    let top_detent = bs.detents[bs.detents.len - 1];

    var ev = BottomSheetEvent {};

    // Drag gesture on handle (with rubber-band overdrag and 60ms velocity projection/flick)
    if bs.open {
        let hb = ui.bounds_of(handle_id);
        var ei: i64 = 0;
        while ei < ui.events.len {
            let uev = ui.events[ei];
            if uev.kind == kui_ui::UiEventKind.MouseDown && uev.button == 1 && hb.size.width > 1.0 {
                if hb.contains(kui_ui::point(uev.x, uev.y)) {
                    let cur_h, _ = bs.height.value(rm);
                    bs.dragging = true;
                    bs.drag_start_y = uev.y;
                    bs.drag_origin = cur_h;
                    bs.drag_last_y = uev.y;
                    bs.drag_last_time = now;
                    bs.drag_speed = 0.0;
                    bs.drag_moved = false;
                }
            } else if uev.kind == kui_ui::UiEventKind.MouseMove && bs.dragging {
                let elapsed = max(0.001, (now - bs.drag_last_time) as f32);
                bs.drag_speed = (uev.y - bs.drag_last_y) / elapsed;
                bs.drag_last_y = uev.y;
                bs.drag_last_time = now;
                if abs(uev.y - bs.drag_start_y) > 4.0 { bs.drag_moved = true; }
                let val = bs.drag_origin - (uev.y - bs.drag_start_y) / span_px;
                let resisted = if val > top_detent {
                    top_detent + rubber((val - top_detent) * span_px) / span_px
                } else {
                    val
                };
                bs.height.reset(kui_ui::clampf(resisted, 0.0, top_detent + 120.0 / span_px));
            } else if (uev.kind == kui_ui::UiEventKind.MouseUp && uev.button == 1) || uev.cancelled {
                if bs.dragging {
                    bs.dragging = false;
                    if bs.drag_moved || uev.cancelled {
                        let cur_h, _ = bs.height.value(rm);
                        let speed: f32 = if ((now - bs.drag_last_time) as f32) < 0.060 { bs.drag_speed } else { 0.0 };
                        let projected = cur_h - speed * 0.2 / span_px;
                        let closed_stop = -40.0 / span_px;
                        var best = abs(projected - closed_stop);
                        var closing = true;
                        var best_idx: i64 = 0;
                        var di: i64 = 0;
                        while di < bs.detents.len {
                            let d = abs(projected - bs.detents[di]);
                            if d < best {
                                best = d;
                                closing = false;
                                best_idx = di;
                            }
                            di += 1;
                        }
                        if !uev.cancelled && abs(speed) > 320.0 && !closing && best_idx == bs.snap {
                            if speed < 0.0 {
                                best_idx = min(bs.snap + 1, bs.detents.len - 1);
                            } else if bs.snap == 0 {
                                closing = true;
                            } else {
                                best_idx = bs.snap - 1;
                            }
                        }
                        if uev.cancelled {
                            ev = bs.set_snap(bs.snap, rm);
                        } else if closing {
                            ev = bs.set_open(false, ui, rm);
                        } else {
                            ev = bs.set_snap(best_idx, rm);
                        }
                    }
                }
            }
            ei += 1;
        }
        if !ui.mouse_down_left && bs.dragging {
            bs.dragging = false;
            ev = bs.set_snap(bs.snap, rm);
        }
    }

    // Open, Close, Scrim (excluding sheet interior!), Handle click/keyboard, Escape & Tab trap
    if !bs.open && ui.was_clicked(launch_id) {
        bs.snap = 0;
        ev = bs.set_open(true, ui, rm);
    } else if bs.open && ev.kind == BottomSheetEventKind.None {
        let sheet_b = ui.bounds_of(sheet_id);
        let scrim_clicked = ui.was_clicked(scrim_id) && !(sheet_b.size.width > 0.0 && sheet_b.contains(ui.mouse_pos));
        if ui.was_clicked(close_id) || scrim_clicked || ui.key_pressed_named("Escape") {
            ev = bs.set_open(false, ui, rm);
        } else if !bs.drag_moved && ui.was_clicked_pointer(handle_id) {
            let next_i: i64 = if bs.snap == 0 { bs.detents.len - 1 } else { 0 };
            ev = bs.set_snap(next_i, rm);
        } else {
            let handle_focused = ui.is_focused(handle_id);
            var kei: i64 = 0;
            while kei < ui.events.len {
                let uev = ui.events[kei];
                if uev.kind == kui_ui::UiEventKind.KeyDown && !uev.ctrl && !uev.alt && !uev.meta {
                    let kname = ui.event_key_name(uev);
                    if kname == "Tab" {
                        // Focus trap inside sheet (handle <-> close)
                        if ui.focused_eid != handle_id && ui.focused_eid != close_id {
                            ui.set_focus(close_id, true);
                        }
                    } else if handle_focused {
                        if kname == "Up" || kname == "Right" {
                            ev = bs.set_snap(bs.snap + 1, rm);
                        } else if kname == "Down" || kname == "Left" {
                            ev = bs.set_snap(bs.snap - 1, rm);
                        } else if kname == "Home" {
                            ev = bs.set_snap(bs.detents.len - 1, rm);
                        } else if kname == "End" {
                            ev = bs.set_snap(0, rm);
                        } else if kname == "Return" || kname == "Enter" || kname == "Space" || kname == " " {
                            let next_i: i64 = if bs.snap == 0 { bs.detents.len - 1 } else { 0 };
                            ev = bs.set_snap(next_i, rm);
                        }
                    }
                }
                kei += 1;
            }
        }
    }
    if !bs.dragging { bs.drag_moved = false; }

    let cur_raw, h_anim = bs.height.value(rm);
    let fade_raw, f_anim = bs.fade.value(rm);
    if h_anim || f_anim { ui.request_animation_frame(); }
    let cur_frac = max(0.0, cur_raw);
    let fade_t = kui_ui::clamp01(fade_raw);

    let launch_btn = kui::face(ui, "sheet-launch-face", bs.trigger, 34.0, r, kui::Tone.Surface)
        .id_u64(launch_id)
        .expanded(bs.open)
        .px_pad(14.0)
        .bg(p.panel).hover_bg(p.hover)
        .border_1().border_color(p.line)
        .child(kui_ui::text_el(ui, bs.trigger).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap());

    var root = kui_ui::div(ui)
        .id_u64(base)
        .relative();
    if bs.is_contained {
        root = root
            .w(stage_w)
            .h(stage_h)
            .flex_row()
            .items_center()
            .justify_center()
            .overflow_hidden()
            .rounded(r);
    }
    root = root.child(launch_btn);

    if !bs.open && cur_frac < 0.001 && fade_t < 0.001 {
        return root, ev;
    }

    let eff_w = if bs.is_contained { stage_w } else { ui.viewport_w };
    let eff_h = if bs.is_contained { stage_h } else { ui.viewport_h };
    let sheet_h = eff_h * cur_frac;
    let sheet_w = min(eff_w, 576.0);
    let sheet_left = (eff_w - sheet_w) * 0.5;
    let handle_hov = ui.is_hovered(handle_id);
    let close_hov = ui.is_hovered(close_id);
    let snap_lbl = kui::tr(ui, "Adjust sheet height", "调整面板高度");
    let snap_pct = round(current_detent(bs) * 100.0) as i64;
    var snap_val_txt: u8[..16] = [];
    format(snap_val_txt, snap_pct, "%");

    let handle = kui_ui::div(ui)
        .id_u64(handle_id)
        .role(kgpui::Role.Slider)
        .aria_label(snap_lbl)
        .aria_value(snap_val_txt)
        .aria_min_numeric_value(low_detent * 100.0)
        .aria_max_numeric_value(top_detent * 100.0)
        .aria_numeric_value(snap_pct)
        .tab_index(0)
        .w_full().h(20.0).mb(4.0).flex_none()
        .flex_row().items_center().justify_center()
        .cursor_pointer().focus_ring(p.focus)
        .child(
            kui_ui::div(ui).w(36.0).h(5.0).rounded_full()
                .bg(if handle_hov { p.secondary } else { p.faint })
        );

    let close_btn = kui_ui::div(ui)
        .id_u64(close_id)
        .role(kgpui::Role.Button)
        .aria_label(kui::tr(ui, "Close", "关闭"))
        .tab_index(0)
        .size(32.0).flex_none().mt(-2.0).rounded_full()
        .border_1().border_color(if close_hov { p.faint } else { p.line })
        .bg(p.tray)
        .flex_row().items_center().justify_center()
        .cursor_pointer().focus_ring(p.focus)
        .child(kui::glyph_icon(ui, kui::Glyph.Close, 16.0, if close_hov { p.ink } else { p.secondary }));

    let sheet = kui_ui::div(ui)
        .id_u64(sheet_id)
        .role(kgpui::Role.Dialog)
        .aria_label(bs.title)
        .absolute().left(sheet_left).bottom(0.0)
        .w(sheet_w).h(sheet_h)
        .rounded_tl(r).rounded_tr(r)
        .bg(p.panel).border_1().border_color(p.line).shadow_lg()
        .overflow_y_scroll()
        .flex_col()
        .child(
            kui_ui::div(ui).w_full().pt(8.0).px_pad(24.0).pb(16.0).flex_col()
                .child(handle)
                .child(
                    kui_ui::div(ui).w_full().flex_row().items_start().justify_between().gap(16.0)
                        .child(
                            kui_ui::text_el(ui, bs.title)
                                .text_size(18.0).line_height(25.0).font_medium().text_color(p.ink)
                        )
                        .child(close_btn)
                )
        )
        .child(kui_ui::div(ui).w_full().px_pad(24.0).pt(4.0).pb(24.0).child(body));

    let full_scrim: f32 = if ui.dark_mode || kui::theme_global().mode == kui::ThemeMode.Dark { 0.52 } else { 0.34 };
    let dim: f32 = if rm { fade_t } else { veil(cur_frac, low_detent, top_detent) };
    let shade = kui_ui::div(ui)
        .id_u64(scrim_id)
        .overlay()
        .absolute().inset_0()
        .rounded(r)
        .bg(kgpui::black().opacity(full_scrim * dim))
        .overflow_hidden()
        .child(sheet);

    root = root.child(shade);
    return root, ev;
}

var g_sheet: BottomSheet = BottomSheet {};
var g_sheet_session: i64 = -1;

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let fresh = ui.begin_demo("demo:bottom-sheet:session", false) || g_sheet_session != ui.kg_session_id;
    if fresh {
        g_sheet = new(
            "lisbon-sheet",
            kui::tr(ui, "View trip details", "查看行程详情"),
            kui::tr(ui, "Lisbon, 3 nights", "里斯本，3 晚"),
        );
        g_sheet.contained(true);
        g_sheet_session = ui.kg_session_id;
    }
    g_sheet.trigger = kui::tr(ui, "View trip details", "查看行程详情");
    g_sheet.title = kui::tr(ui, "Lisbon, 3 nights", "里斯本，3 晚");

    let keys: const u8[:][3] = [
        kui::tr(ui, "Flight", "航班"),
        kui::tr(ui, "Hotel", "酒店"),
        kui::tr(ui, "Workshop", "工坊"),
    ];
    let vals: const u8[:][3] = [
        kui::tr(ui, "Berlin → Lisbon · 09:15", "柏林 → 里斯本 · 09:15"),
        kui::tr(ui, "Santa Clara 1728 · Check-in 15:00", "Santa Clara 1728 · 15:00 入住"),
        kui::tr(ui, "Riverside Studio · 18 seats", "河畔工作室 · 18 个席位"),
    ];

    var body = kui_ui::div(ui).w_full().flex_col().gap(8.0);
    var i: i64 = 0;
    while i < 3 {
        var row_el = kui_ui::div(ui)
            .w_full().py_pad(8.0)
            .flex_row().items_center().justify_between().gap(12.0)
            .child(kui_ui::text_el(ui, keys[i]).text_size(13.0).text_color(p.secondary).flex_none())
            .child(kui_ui::text_el(ui, vals[i]).text_size(13.0).font_medium().text_color(p.ink).flex_1().min_w(0.0).text_right());
        if i > 0 { row_el = row_el.border_t_1().border_color(p.line); }
        body = body.child(row_el);
        i += 1;
    }

    let stage_w = min(522.0, max(240.0, ui.viewport_w - 40.0));
    let stage_h: f32 = 460.0;
    let sheet_el, _ = g_sheet.render(ui, stage_w, stage_h, body);

    // Contained Lisbon trip browser stage matching extra_story/media.rs:1640-1730
    let top_bar = kui_ui::div(ui)
        .w_full().h(36.0).px_pad(14.0).flex_none()
        .bg(p.panel).border_b_1().border_color(p.line)
        .flex_row().items_center().justify_between()
        .child(
            kui_ui::div(ui).flex_row().items_center().gap(6.0)
                .child(kui_ui::div(ui).size(7.0).rounded_full().bg(p.line))
                .child(kui_ui::div(ui).size(7.0).rounded_full().bg(p.line))
                .child(kui_ui::div(ui).size(7.0).rounded_full().bg(p.line))
        )
        .child(
            kui_ui::div(ui).px_pad(10.0).py_pad(2.0).rounded_full().bg(p.stage.opacity(0.75))
                .child(kui_ui::text_el(ui, "trips.kense.dev/lisbon").text_size(11.0).text_color(p.faint).whitespace_nowrap())
        )
        .child(kui_ui::div(ui).w(33.0));

    let hero = kui_ui::div(ui)
        .w_full().p(20.0)
        .flex_col().gap(6.0)
        .child(kui_ui::text_el(ui, kui::tr(ui, "TEAM OFFSITE · OCT 14–17", "团队出行 · 10 月 14–17 日")).text_size(11.5).text_color(p.faint))
        .child(kui_ui::text_el(ui, kui::tr(ui, "Lisbon autumn studio", "里斯本秋季工坊")).text_size(18.0).font_semibold().text_color(p.ink))
        .child(kui_ui::text_el(ui, kui::tr(ui, "18 confirmed · Alfama & riverside loft", "18 人已确认 · 阿尔法玛与河畔阁楼")).text_size(13.0).text_color(p.secondary));

    var placeholders = kui_ui::div(ui).w_full().p(20.0).flex_row().gap(10.0);
    var pi: i64 = 0;
    while pi < 3 {
        placeholders = placeholders.child(
            kui_ui::div(ui)
                .flex_1().h(48.0).rounded(r)
                .border_1().border_color(p.line.opacity(0.7))
                .bg(p.panel.opacity(0.65))
        );
        pi += 1;
    }

    let browser_bg = kui_ui::div(ui)
        .w_full().h_full()
        .flex_col().justify_between()
        .child(kui_ui::div(ui).w_full().flex_col().child(top_bar).child(hero))
        .child(placeholders);

    let stage_frame = kui_ui::div(ui)
        .relative()
        .w(stage_w).h(stage_h)
        .rounded(r).border_1().border_color(p.line)
        .bg(p.panel.blend(p.stage.opacity(0.35)))
        .overflow_hidden()
        .child(browser_bg)
        .child(kui_ui::div(ui).absolute().inset_0().child(sheet_el));

    kui_ui::div(ui)
        .w_full()
        .min_h(520.0)
        .p(20.0)
        .bg(p.stage)
        .flex_col()
        .items_center()
        .justify_center()
        .child(stage_frame)
}
