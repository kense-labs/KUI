// ElasticSlider — A single-value slider with elastic overscroll, grab-offset inversion, release momentum,
// independent normalized detents, absolutely positioned marks, RollingValue readouts, and Shift 10x keyboard steps.
// Source-to-source pure-K port of KUI `registry/src/components/elastic_slider.rs`, `slider.rs`, & `extra_story/inputs.rs`.

namespace kui_elastic_slider;

import std;
import math;
import dictionary;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import engine.text;
import foundation.init;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;

struct ElasticChanged {
    changed: bool = false,
    value: f64 = 0.0,
}

struct ElasticMark {
    value: f64,
    label: const u8[:],
}

struct ElasticSlider {
    id_str: const u8[:],
    label: const u8[:],
    min_val: f64 = 0.0,
    max_val: f64 = 100.0,
    step: f64 = 1.0,
    value: f64 = 50.0,
    suffix: const u8[:] = "",
    has_icons: bool = false,
    start_icon: kui::Glyph = kui::Glyph.Minus,
    end_icon: kui::Glyph = kui::Glyph.Plus,
    width: f32 = 440.0,
    detents: f64[..16] = [],
    has_explicit_detents: bool = false,
}

struct RollingTextState {
    initialized: bool = false,
    current: u8[..48] = [],
    previous: u8[..48] = [],
    dir: f32 = 1.0,
    clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
}

struct ElasticAnimState {
    initialized: bool = false,
    pos: kui_ui::Slide = kui_ui::Slide {},
    bubble: kui_ui::Slide = kui_ui::Slide {},
    linger: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    dragging: bool = false,
    grab_offset: f64 = 0.0,
    pointer: f64 = 0.0,
    direction: f32 = 1.0,
    since_grab: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    since_move: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    sample_t: f32[6] = [0.0; 6],
    sample_p: f32[6] = [0.0; 6],
    sample_count: i64 = 0,
    rolling_hdr: RollingTextState = RollingTextState {},
    rolling_bub: RollingTextState = RollingTextState {},
}

var g_es_anim: dictionary<u64, ElasticAnimState> = dictionary<u64, ElasticAnimState> {};

fn snap_to_grid(min_v: f64, max_v: f64, step: f64, v: f64) -> f64 {
    let st = max(0.0001, step);
    let snapped = min_v + round((v - min_v) / st) * st;
    min(max_v, max(min_v, snapped))
}

fn new(id: const u8[:], label: const u8[:], min_val: f64, max_val: f64, step: f64, val: f64, suffix: const u8[:]) -> ElasticSlider {
    let lo = min(min_val, max_val);
    let hi = max(min_val, max_val);
    let st = max(0.0001, step);
    ElasticSlider {
        id_str: id,
        label: label,
        min_val: lo,
        max_val: hi,
        step: st,
        value: min(hi, max(lo, val)),
        suffix: suffix,
        has_icons: false,
        start_icon: kui::Glyph.Minus,
        end_icon: kui::Glyph.Plus,
        width: 440.0,
        detents: [],
        has_explicit_detents: false,
    }
}

fn with_icons(s: ElasticSlider, start_g: kui::Glyph, end_g: kui::Glyph) -> ElasticSlider {
    ElasticSlider { has_icons: true, start_icon: start_g, end_icon: end_g, ..s }
}

fn value(s: const ElasticSlider&) -> f64 {
    s.value
}

fn set_value(s: ElasticSlider&, v: f64) {
    if !is_finite(v) { return; }
    s.value = snap_to_grid(s.min_val, s.max_val, s.step, v);
}

// Normalize, filter (finite & in range), sort ascending, and dedup detents (exact slider.rs:133-145).
fn set_detents(s: ElasticSlider&, values: const f64[:]) {
    s.detents.resize(0);
    s.has_explicit_detents = true;
    var tmp: f64[..16] = [];
    var i: i64 = 0;
    while i < values.len {
        let v = values[i];
        if is_finite(v) && v >= s.min_val && v <= s.max_val && tmp.len < 16 {
            tmp.push(snap_to_grid(s.min_val, s.max_val, s.step, v));
        }
        i += 1;
    }
    // Insertion sort ascending
    var a: i64 = 1;
    while a < tmp.len {
        let key = tmp[a];
        var b = a - 1;
        while b >= 0 && tmp[b] > key {
            tmp[b + 1] = tmp[b];
            b -= 1;
        }
        tmp[b + 1] = key;
        a += 1;
    }
    // Dedup
    i = 0;
    while i < tmp.len {
        if s.detents.len == 0 || abs(tmp[i] - s.detents[s.detents.len - 1]) > 0.000001 {
            s.detents.push(tmp[i]);
        }
        i += 1;
    }
}

// Apply detent snapping ONLY inside [min, max] so elastic edge overscroll is never fought (exact slider.rs:146-158).
fn apply_detent(s: const ElasticSlider&, raw_v: f64, rail_w: f32, marks: const ElasticMark[:]) -> f64 {
    if rail_w <= 0.0 || raw_v < s.min_val || raw_v > s.max_val {
        return raw_v;
    }
    let span = max(0.0001, s.max_val - s.min_val);
    let tol = span * 8.0 / rail_w;
    var best_d = tol + 1.0;
    var chosen = raw_v;
    if s.has_explicit_detents {
        var i: i64 = 0;
        while i < s.detents.len {
            let dv = s.detents[i];
            let d = abs(dv - raw_v);
            if d <= tol && d < best_d {
                best_d = d;
                chosen = dv;
            }
            i += 1;
        }
        return chosen;
    }
    if marks.len > 0 {
        var i: i64 = 0;
        while i < marks.len {
            let mv = marks[i].value;
            if is_finite(mv) && mv >= s.min_val && mv <= s.max_val {
                let d = abs(mv - raw_v);
                if d <= tol && d < best_d {
                    best_d = d;
                    chosen = mv;
                }
            }
            i += 1;
        }
    }
    chosen
}

fn format_elastic(v: f64, suffix: const u8[:]) -> u8[>..] {
    var out: u8[>..] = [];
    let r0 = round(v) as i64;
    if abs(v - r0) < 0.001 {
        format(out, r0, suffix);
    } else {
        let v100 = round(v * 100.0) as i64;
        let whole = v100 / 100;
        let frac = abs(v100 % 100);
        if frac % 10 == 0 {
            format(out, whole, ".", frac / 10, suffix);
        } else if frac < 10 {
            format(out, whole, ".0", frac, suffix);
        } else {
            format(out, whole, ".", frac, suffix);
        }
    }
    out
}

fn copy_buf48(dst: u8[..48]&, src: const u8[:]) {
    var tmp: u8[..48] = [];
    let n = min(src.len, 48);
    if n > 0 { tmp.append(src[0..n]); }
    dst = tmp;
}

// Per-character vertical rolling text (0.24s ease in / 0.14s standard_ease out, +-6px).
fn render_rolling_value(
    rt: RollingTextState&,
    ui: kui_ui::Ui&,
    text: const u8[:],
    dir: f32,
    size: f32,
    weight: kui_ui::FontWeight,
    ink: kgpui::Hsla,
    rm: bool,
) -> kui_ui::El, bool {
    if !rt.initialized {
        rt.initialized = true;
        copy_buf48(rt.current, text);
        copy_buf48(rt.previous, text);
        rt.dir = dir;
        rt.clock = kui_ui::phase_clock_new();
    } else if rt.current != text {
        copy_buf48(rt.previous, rt.current);
        copy_buf48(rt.current, text);
        rt.dir = dir;
        rt.clock.restart(rm);
    }
    let age, active = rt.clock.time(0.24, rm);
    let enter = if rm { 1.0 } else { kui_ui::ease(kui_ui::clamp01(age / 0.24)) };
    let exit = if rm { 1.0 } else { kui_ui::standard_ease(kui_ui::clamp01(age / 0.14)) };
    let line_h = size * 1.4;

    if !active || rt.previous == rt.current {
        return kui_ui::text_el(ui, rt.current)
            .text_size(size)
            .line_height(line_h)
            .font_weight(weight)
            .text_color(ink)
            .whitespace_nowrap(), false;
    }

    let w_cur = kui_ui::measure_text_width(rt.current, size, kui_ui::FontFamily.Sans, weight);
    let w_prev = kui_ui::measure_text_width(rt.previous, size, kui_ui::FontFamily.Sans, weight);
    let w_box = ceil(max(w_cur, w_prev) + 2.0);
    var box = kui_ui::div(ui)
        .relative()
        .w(w_box)
        .h(line_h)
        .overflow_hidden()
        .child(
            kui_ui::text_el(ui, rt.current)
                .relative()
                .top((1.0 - enter) * 6.0 * rt.dir)
                .opacity(enter)
                .text_size(size)
                .line_height(line_h)
                .font_weight(weight)
                .text_color(ink)
                .whitespace_nowrap(),
        );
    if exit < 1.0 {
        box = box.child(
            kui_ui::text_el(ui, rt.previous)
                .absolute()
                .left(0.0)
                .top(-exit * 6.0 * rt.dir)
                .opacity(1.0 - exit)
                .text_size(size)
                .line_height(line_h)
                .font_weight(weight)
                .text_color(ink)
                .whitespace_nowrap(),
        );
    }
    return box, true;
}

fn push_drag_sample(st: ElasticAnimState&, t: f32, pos: f32) {
    if st.sample_count >= 6 {
        var i: i64 = 0;
        while i < 5 {
            st.sample_t[i] = st.sample_t[i + 1];
            st.sample_p[i] = st.sample_p[i + 1];
            i += 1;
        }
        st.sample_count = 5;
    }
    st.sample_t[st.sample_count] = t;
    st.sample_p[st.sample_count] = pos;
    st.sample_count += 1;
}

fn elastic_stretch_frac(s: const ElasticSlider&, n: f64, rail_w: f32, rm: bool) -> f32 {
    let span = max(0.0001, s.max_val - s.min_val);
    let clamped = min(s.max_val, max(s.min_val, n));
    let outside = (n - clamped) / span * rail_w;
    let resistance = if rm { 0.0 } else { outside * 0.55 / (1.0 + abs(outside) * 0.55 / 9.0) };
    (((clamped - s.min_val) / span) + resistance / max(1.0, rail_w)) as f32
}

fn render(s: ElasticSlider&, ui: kui_ui::Ui&, marks: const ElasticMark[:]) -> kui_ui::El, ElasticChanged {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash(s.id_str);
    let track_id = kui_ui::eid_child(base, "track");
    let thumb_id = kui_ui::eid_child(base, "thumb");
    let anim_key = kui_ui::eid_index(base, ui.kg_session_id);

    let span = max(0.0001, s.max_val - s.min_val);
    let tb = ui.bounds_of(track_id);
    let est_w = min(s.width, max(160.0, ui.viewport_w - 64.0));
    let rail_w: f32 = if tb.size.width > 24.0 { tb.size.width - 22.0 } else { max(120.0, est_w - 22.0) };
    let rail_left: f32 = tb.origin.x + 11.0;

    let st .= g_es_anim.get_or_insert(anim_key, ElasticAnimState { .. });
    let init_f = ((s.value - s.min_val) / span) as f32;
    if !st.initialized {
        st.initialized = true;
        st.pos = kui_ui::slide_snappy(init_f);
        st.bubble = kui_ui::slide_snappy(0.0);
        st.linger = kui_ui::phase_clock_new();
        st.since_grab = kui_ui::phase_clock_new();
        st.since_move = kui_ui::phase_clock_new();
        st.pointer = s.value;
    }

    var changed = false;

    // Clickable marks
    var mi: i64 = 0;
    while mi < marks.len {
        let mid = kui_ui::eid_index(kui_ui::eid_child(base, "mark"), mi);
        if ui.was_clicked(mid) {
            let mv = snap_to_grid(s.min_val, s.max_val, s.step, marks[mi].value);
            if abs(mv - s.value) > 0.0001 {
                st.direction = if mv >= s.value { 1.0 } else { -1.0 };
                s.value = mv;
                changed = true;
            }
            st.linger.restart(rm);
        }
        mi += 1;
    }

    // Pointer begin / drag / release with grab-offset inversion & release velocity (exact slider.rs:188-272)
    var saw_down = false;
    var saw_up = false;
    var saw_cancel = false;
    var ev_x = ui.mouse_pos.x;
    var ei: i64 = 0;
    while ei < ui.events.len {
        let ev = ui.events[ei];
        if ev.kind == kui_ui::UiEventKind.MouseDown && tb.size.width > 24.0 && tb.contains(kui_ui::point(ev.x, ev.y)) {
            saw_down = true;
            ev_x = ev.x;
        } else if ev.kind == kui_ui::UiEventKind.MouseUp {
            saw_up = true;
            saw_cancel = ev.cancelled;
            ev_x = ev.x;
        }
        ei += 1;
    }

    if saw_down && tb.size.width > 24.0 {
        let raw_n = s.min_val + ((ev_x - rail_left) / max(1.0, rail_w)) * span;
        st.dragging = true;
        st.since_grab.restart(false);
        st.since_move.restart(false);
        st.sample_count = 0;

        let vis_frac, _ = st.pos.value(rm);
        let visible = s.min_val + vis_frac * span;
        let dist_px = (raw_n - visible) / span * rail_w;
        if abs(dist_px) <= 11.0 {
            let edge = min(s.max_val, max(s.min_val, visible));
            let stretch = max(-8.99, min(8.99, (visible - edge) / span * rail_w));
            let uncomp = stretch / (0.55 * (1.0 - abs(stretch) / 9.0));
            st.grab_offset = raw_n - edge - uncomp / max(1.0, rail_w) * span;
        } else {
            st.grab_offset = 0.0;
        }
        st.pointer = apply_detent(s, raw_n - st.grab_offset, rail_w, marks);
        let sf = elastic_stretch_frac(s, st.pointer, rail_w, rm);
        st.pos.reset(sf);
        push_drag_sample(st, 0.0, sf);
        ui.set_focus(thumb_id, false);

        let snapped = snap_to_grid(s.min_val, s.max_val, s.step, st.pointer);
        if abs(snapped - s.value) > 0.0001 {
            st.direction = if snapped >= s.value { 1.0 } else { -1.0 };
            s.value = snapped;
            changed = true;
        }
    } else if st.dragging && ui.mouse_down_left && tb.size.width > 24.0 {
        let raw_n = s.min_val + ((ui.mouse_pos.x - rail_left) / max(1.0, rail_w)) * span;
        let next_ptr = apply_detent(s, raw_n - st.grab_offset, rail_w, marks);
        let sf = elastic_stretch_frac(s, next_ptr, rail_w, rm);
        st.pos.reset(sf);
        if abs(next_ptr - st.pointer) > 0.00001 {
            push_drag_sample(st, st.since_grab.age(false), sf);
            st.pointer = next_ptr;
            st.since_move.restart(false);
        }
        let snapped = snap_to_grid(s.min_val, s.max_val, s.step, next_ptr);
        if abs(snapped - s.value) > 0.0001 {
            st.direction = if snapped >= s.value { 1.0 } else { -1.0 };
            s.value = snapped;
            changed = true;
        }
    }

    if st.dragging && (saw_up || !ui.mouse_down_left) {
        st.dragging = false;
        let coarse = rail_w * s.step / span >= 12.0;
        var vel: f32 = 0.0;
        if st.sample_count >= 2 && st.since_move.age(false) < 0.060 {
            let dt = st.sample_t[st.sample_count - 1] - st.sample_t[0];
            if dt > 0.008 {
                vel = (st.sample_p[st.sample_count - 1] - st.sample_p[0]) / dt;
            }
        }
        if !saw_cancel && coarse && abs(vel) > 0.001 {
            let proj_raw = st.pointer + max(-s.step, min(s.step, 0.099 * vel * span));
            let projected = apply_detent(s, proj_raw, rail_w, marks);
            let snapped = snap_to_grid(s.min_val, s.max_val, s.step, projected);
            if abs(snapped - s.value) > 0.0001 {
                st.direction = if snapped >= s.value { 1.0 } else { -1.0 };
                s.value = snapped;
                changed = true;
            }
        }
        let target_f = ((s.value - s.min_val) / span) as f32;
        st.pos.release(target_f, vel, 0.26, rm);
        st.linger.restart(rm);
    } else if !st.dragging && (ui.was_clicked_pointer(track_id) || ui.was_clicked_pointer(thumb_id)) && tb.size.width > 24.0 {
        let raw_n = s.min_val + ((ui.mouse_pos.x - rail_left) / max(1.0, rail_w)) * span;
        let det = apply_detent(s, raw_n, rail_w, marks);
        let snapped = snap_to_grid(s.min_val, s.max_val, s.step, det);
        if abs(snapped - s.value) > 0.0001 {
            st.direction = if snapped >= s.value { 1.0 } else { -1.0 };
            s.value = snapped;
            changed = true;
        }
        st.linger.restart(rm);
    }

    // Keyboard control on thumb with Shift 10x step (exact slider.rs:426)
    if ui.is_focused(thumb_id) {
        var shift_held = false;
        ei = 0;
        while ei < ui.events.len {
            if ui.events[ei].kind == kui_ui::UiEventKind.KeyDown && ui.events[ei].shift {
                shift_held = true;
            }
            ei += 1;
        }
        let mult: f64 = if shift_held { 10.0 } else { 1.0 };
        var next = s.value;
        var hit = false;
        if ui.key_pressed_named("Left") || ui.key_pressed_named("Down") {
            next = s.value - s.step * mult;
            hit = true;
        } else if ui.key_pressed_named("Right") || ui.key_pressed_named("Up") {
            next = s.value + s.step * mult;
            hit = true;
        } else if ui.key_pressed_named("Home") {
            next = s.min_val;
            hit = true;
        } else if ui.key_pressed_named("End") {
            next = s.max_val;
            hit = true;
        }
        if hit {
            let snapped = snap_to_grid(s.min_val, s.max_val, s.step, next);
            if abs(snapped - s.value) > 0.0001 {
                st.direction = if snapped >= s.value { 1.0 } else { -1.0 };
                s.value = snapped;
                changed = true;
            }
            st.linger.restart(rm);
        }
    }

    let target_f = ((s.value - s.min_val) / span) as f32;
    if !st.dragging {
        st.pos.duration(target_f, 0.26, rm);
    }
    let lt, la = st.linger.time(0.70, rm);
    let show_bubble = st.dragging || (lt < 0.70 && la) || ui.is_focus_visible(thumb_id);
    st.bubble.duration(if show_bubble { 1.0 } else { 0.0 }, if show_bubble { 0.26 } else { 0.16 }, rm);

    let disp_f, pos_act = st.pos.value(rm);
    let bv, bub_act = st.bubble.value(rm);
    let bubble_lift = kui_ui::clamp01(bv);
    var need_anim = pos_act || bub_act || la;

    let val_str = format_elastic(s.value, s.suffix);
    let end_f = kui_ui::clamp01(disp_f);

    var rail = kui_ui::div(ui)
        .relative()
        .w_full()
        .h(34.0)
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(0.0)
                .top(14.0)
                .w_full()
                .h(5.0)
                .rounded_full()
                .bg(p.hover),
        )
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(0.0)
                .top(14.0)
                .w(end_f * rail_w)
                .h(5.0)
                .rounded_full()
                .bg(p.bright),
        );

    // Rail ticks (detents if explicitly configured, else marks)
    if s.has_explicit_detents {
        var di: i64 = 0;
        while di < s.detents.len {
            let df = kui_ui::clamp01(((s.detents[di] - s.min_val) / span) as f32);
            rail = rail.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(df * rail_w - 1.0)
                    .top(12.0)
                    .w(2.0)
                    .h(9.0)
                    .bg(p.faint),
            );
            di += 1;
        }
    } else {
        mi = 0;
        while mi < marks.len {
            let mf = kui_ui::clamp01(((marks[mi].value - s.min_val) / span) as f32);
            rail = rail.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(mf * rail_w - 1.0)
                    .top(12.0)
                    .w(2.0)
                    .h(9.0)
                    .bg(p.faint),
            );
            mi += 1;
        }
    }

    let grow_f: f32 = if st.dragging { 0.16 * bubble_lift } else { 0.0 };
    let side: f32 = 22.0 * (1.0 + grow_f);
    if bubble_lift > 0.02 {
        // UTF-8 safe bubble measurement at 14px (exact slider.rs:373)
        let text_w = kui_ui::measure_text_width(val_str, 14.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Medium);
        let bw: f32 = max(44.0, ceil(text_w + 16.0));
        let cx = kui_ui::clampf(disp_f * rail_w, bw * 0.5, max(bw * 0.5, rail_w - bw * 0.5));
        let bub_val_el, bub_roll_act = render_rolling_value(
            st.rolling_bub,
            ui,
            val_str,
            st.direction,
            14.0,
            kui_ui::FontWeight.Medium,
            p.inverse,
            rm,
        );
        if bub_roll_act { need_anim = true; }
        rail = rail.child(
            kui_ui::div(ui)
                .absolute()
                .left(cx - bw * 0.5)
                .top(-31.0 + (1.0 - bubble_lift) * 5.0)
                .h(26.0)
                .w(bw)
                .flex_row()
                .items_center()
                .justify_center()
                .rounded(r)
                .bg(p.bright)
                .opacity(bubble_lift)
                .child(bub_val_el),
        );
    }

    let focus_vis = ui.is_focus_visible(thumb_id);
    var thumb = kui_ui::div(ui)
        .id_u64(thumb_id)
        .role(kgpui::Role.Slider)
        .aria_label(s.label)
        .aria_value(val_str)
        .aria_numeric_value(s.value)
        .aria_min_numeric_value(s.min_val)
        .aria_max_numeric_value(s.max_val)
        .aria_numeric_value_step(s.step)
        .tab_index(0)
        .absolute()
        .top(16.0 - side * 0.5)
        .left(disp_f * rail_w - side * 0.5)
        .size(side)
        .rounded_full()
        .bg(p.panel)
        .border(if focus_vis { 2.0 } else { 1.0 })
        .border_color(if focus_vis { p.focus } else { p.faint })
        .shadow_sm()
        .cursor_pointer()
        .focus_ring(p.focus);
    rail = rail.child(thumb);

    let hdr_val_el, hdr_roll_act = render_rolling_value(
        st.rolling_hdr,
        ui,
        val_str,
        st.direction,
        14.0,
        kui_ui::FontWeight.Regular,
        p.secondary,
        rm,
    );
    if hdr_roll_act { need_anim = true; }
    if need_anim { ui.request_animation_frame(); }

    let slider_col = kui_ui::div(ui)
        .flex_1()
        .min_w_0()
        .flex_col()
        .gap(4.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .justify_between()
                .gap(8.0)
                .child(kui_ui::text_el(ui, s.label).text_size(14.0).font_medium().text_color(p.ink))
                .child(hdr_val_el),
        )
        .child(
            kui_ui::div(ui)
                .id_u64(track_id)
                .relative()
                .w_full()
                .h(34.0)
                .px_pad(11.0)
                .cursor_pointer()
                .child(rail),
        );

    var top_row = kui_ui::div(ui).w_full().flex_row().items_center().gap(12.0);
    if s.has_icons {
        top_row = top_row.child(
            kui_ui::div(ui).pt(22.0).flex_none().child(kui::glyph_icon(ui, s.start_icon, 18.0, p.secondary)),
        );
    }
    top_row = top_row.child(slider_col);
    if s.has_icons {
        top_row = top_row.child(
            kui_ui::div(ui).pt(22.0).flex_none().child(kui::glyph_icon(ui, s.end_icon, 18.0, p.secondary)),
        );
    }

    var root = kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .flex_col()
        .gap(2.0)
        .child(top_row);

    // Absolutely positioned marks aligned to exact (val - min)/span rail positions (exact elastic_slider.rs:124-156)
    if marks.len > 0 {
        let pad_x: f32 = if s.has_icons { 42.0 } else { 12.0 };
        var inner_marks = kui_ui::div(ui).relative().w_full().h(20.0);
        mi = 0;
        while mi < marks.len {
            let mk = marks[mi];
            let mid = kui_ui::eid_index(kui_ui::eid_child(base, "mark"), mi);
            let frac = kui_ui::clamp01(((mk.value - s.min_val) / span) as f32);
            let active = abs(s.value - mk.value) < 0.02;
            let hov = ui.is_hovered(mid);
            let left_px = frac * rail_w - 18.0;
            inner_marks = inner_marks.child(
                kui_ui::div(ui)
                    .id_u64(mid)
                    .role(kgpui::Role.Button)
                    .aria_label(mk.label)
                    .tab_index(0)
                    .absolute()
                    .left(left_px)
                    .top(0.0)
                    .h(22.0)
                    .px_pad(6.0)
                    .rounded(r)
                    .flex_none()
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .cursor_pointer()
                    .focus_ring(p.focus)
                    .child(
                        kui_ui::text_el(ui, mk.label)
                            .text_size(12.0)
                            .font_medium()
                            .text_color(if active || hov { p.ink } else { p.faint })
                            .whitespace_nowrap(),
                    ),
            );
            mi += 1;
        }
        root = root.child(
            kui_ui::div(ui)
                .relative()
                .w_full()
                .h(20.0)
                .pl(pad_x)
                .pr(pad_x)
                .child(inner_marks),
        );
    }

    return root, ElasticChanged { changed: changed, value: s.value };
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let card_w: f32 = min(480.0, max(260.0, ui.viewport_w - 32.0));

    let st_id = kui_ui::eid_hash("demo:elastic-slider:state");
    var vol_v: f64 = 68.0;
    var rate_v: f64 = 1.0;
    {
        let st .= ui.state_of(st_id);
        if !st.initialized {
            st.initialized = true;
            st.float_val = 68.0;
            st.float_val2 = 1.0;
        }
        vol_v = st.float_val;
        rate_v = max(0.25, st.float_val2 as f64);
    }

    let no_marks: ElasticMark[0] = [];
    let speed_marks: ElasticMark[4] = [
        ElasticMark { value: 0.5, label: "0.5×" },
        ElasticMark { value: 1.0, label: "1×" },
        ElasticMark { value: 1.5, label: "1.5×" },
        ElasticMark { value: 2.0, label: "2×" },
    ];

    var vol = new("elastic-volume", kui::tr(ui, "Volume", "音量"), 0.0, 100.0, 1.0, vol_v, "%");
    vol.width = card_w - 40.0;
    let vol_el, _ = vol.render(ui, no_marks);

    var speed = new("elastic-speed", kui::tr(ui, "Playback speed", "播放倍速"), 0.5, 2.0, 0.25, rate_v, "×");
    speed.width = card_w - 40.0;
    let speed_el, _ = speed.render(ui, speed_marks);

    {
        let st .= ui.state_of(st_id);
        st.float_val = vol.value as f32;
        st.float_val2 = speed.value as f32;
    }

    let minutes = round(42.0 / max(0.25, speed.value)) as i64;
    let helper = if zh {
        str("按当前倍速，第 118 期将在 ", minutes, " 分钟内播完")
    } else {
        str("Episode 118 plays in ", minutes, " min at this speed")
    };

    let episode_header = kui_ui::div(ui)
        .w_full()
        .pb(14.0)
        .border_b_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .gap(12.0)
        .child(
            kui_ui::div(ui)
                .size(38.0)
                .rounded(r)
                .bg(p.ink.opacity(0.08))
                .flex_none()
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui::glyph_icon(ui, kui::Glyph.Play, 16.0, p.ink)),
        )
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .flex_col()
                .gap(1.0)
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Episode 118 · Calm tools", "第 118 期 · 宁静的工具"))
                        .text_size(14.5)
                        .font_medium()
                        .text_color(p.ink),
                )
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Design notes podcast", "设计笔记播客"))
                        .text_size(12.0)
                        .text_color(p.secondary),
                ),
        );

    kui_ui::div(ui)
        .w_full()
        .max_w(480.0)
        .p(20.0)
        .rounded(r)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .flex_col()
        .gap(18.0)
        .child(episode_header)
        .child(vol_el)
        .child(speed_el)
        .child(
            kui_ui::div(ui)
                .w_full()
                .pt(2.0)
                .child(
                    kui_ui::text_el(ui, helper)
                        .text_size(12.5)
                        .text_color(p.secondary),
                ),
        )
}
