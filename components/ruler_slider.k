// RulerSlider — A precise measurement control with a fixed needle, edge-faded moving ruler,
// horizontal-only wheel scrolling, drag momentum with cancel rollback, and rolling DigitReadout columns.
// Source-to-source pure-K port of KUI `registry/src/components/ruler_slider.rs` & `extra_story/inputs.rs`.

namespace kui_ruler_slider;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.draw;
import engine.path;
import engine.text;
import engine.state;
import engine.element;
import foundation.init;
import foundation.theme;
import primitives.control;
import primitives.family;

struct RulerChanged {
    changed: bool = false,
    committed: bool = false,
    value: f64 = 0.0,
}

struct RulerCommitted {
    committed: bool = false,
    value: f64 = 0.0,
}

struct RulerSample {
    age: f32 = 0.0,
    raw: f64 = 0.0,
}

struct DigitColumn {
    ch: u8 = '0',
    position: kui_ui::Slide = kui_ui::Slide {},
    presence: kui_ui::Slide = kui_ui::Slide {},
}

struct RulerSlider {
    id_str: const u8[:],
    label: const u8[:],
    unit: const u8[:] = "",
    min_val: f64 = 0.0,
    max_val: f64 = 100.0,
    step: f64 = 1.0,
    val: f64 = 50.0,
    precision: i32 = 0,
    major_every: i64 = 10,
    spacing: f64 = 10.0,
    disabled: bool = false,
    width: f32 = 390.0,
    // Internal drag, momentum, wheel, and rolling digit readout state
    dragging: bool = false,
    drag_start_x: f32 = 0.0,
    drag_start_val: f64 = 50.0,
    original_val: f64 = 50.0,
    drag_raw: f64 = 50.0,
    drag_moved: bool = false,
    wheel_value: f64 = 50.0,
    has_wheel_val: bool = false,
    since_grab: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    samples: RulerSample[..6] = [],
    readout_init: bool = false,
    last_readout: u8[..24] = [],
    columns: DigitColumn[..24] = [],
}

fn decimal_places(v: f64) -> i32 {
    if !is_finite(v) { return 0; }
    var scaled = abs(v);
    var p: i32 = 0;
    while p < 6 {
        if abs(scaled - round(scaled)) < 0.000001 { return p; }
        scaled *= 10.0;
        p += 1;
    }
    p
}

fn snap_ruler(min_val: f64, max_val: f64, step: f64, raw: f64) -> f64 {
    let clamped = min(max_val, max(min_val, raw));
    let s = min_val + round((clamped - min_val) / step) * step;
    min(max_val, max(min_val, s))
}

fn new(id: const u8[:], label: const u8[:], min_val: f64, max_val: f64, step: f64, val: f64) -> RulerSlider {
    let valid_b = is_finite(min_val) && is_finite(max_val) && is_finite(max_val - min_val) && min_val < max_val;
    let mn = if valid_b { min_val } else { 0.0 };
    let mx = if valid_b { max_val } else { 100.0 };
    let safe_step = if is_finite(step) && step > 0.0 { step } else { 1.0 };
    let raw_v = if is_finite(val) { val } else { mn };
    let snapped = snap_ruler(mn, mx, safe_step, raw_v);
    let prec = max(decimal_places(mn), decimal_places(safe_step));
    RulerSlider {
        id_str: id,
        label: label,
        unit: "",
        min_val: mn,
        max_val: mx,
        step: safe_step,
        val: snapped,
        precision: prec,
        major_every: 10,
        spacing: 10.0,
        disabled: false,
        width: 390.0,
        dragging: false,
        drag_start_x: 0.0,
        drag_start_val: snapped,
        original_val: snapped,
        drag_raw: snapped,
        drag_moved: false,
        wheel_value: snapped,
        has_wheel_val: false,
        since_grab: kui_ui::phase_clock_new(),
        samples: [],
        readout_init: false,
        last_readout: [],
        columns: [],
    }
}

fn with_unit(rs: RulerSlider, unit: const u8[:]) -> RulerSlider {
    RulerSlider { unit: unit, ..rs }
}

fn with_major_every(rs: RulerSlider, count: i64) -> RulerSlider {
    RulerSlider { major_every: max(1, count), ..rs }
}

fn with_spacing(rs: RulerSlider, spacing: f64) -> RulerSlider {
    RulerSlider { spacing: if is_finite(spacing) && spacing >= 2.0 { spacing } else { 2.0 }, ..rs }
}

fn with_disabled(rs: RulerSlider, disabled: bool) -> RulerSlider {
    RulerSlider { disabled: disabled, ..rs }
}

fn value(rs: const RulerSlider&) -> f64 {
    rs.val
}

fn set_value(rs: RulerSlider&, v: f64) {
    if !is_finite(v) { return; }
    rs.val = snap_ruler(rs.min_val, rs.max_val, rs.step, v);
    rs.has_wheel_val = false;
}

// Accurate arbitrary-precision formatter that handles negative fractional values (e.g. -0.5 -> "-0.5").
fn format_ruler_value(v: f64, precision: i32) -> u8[>..] {
    var out: u8[>..] = [];
    let p = clamp(precision, 0, 6);
    var scale: f64 = 1.0;
    var k: i32 = 0;
    while k < p { scale *= 10.0; k += 1; }
    let scaled = round(v * scale) as i64;
    if scaled < 0 { out.push('-'); }
    let mag = abs(scaled);
    if p == 0 {
        format(out, mag);
        return out;
    }
    let iscale = scale as i64;
    let ip = mag / iscale;
    let fp = mag % iscale;
    format(out, ip);
    out.push('.');
    var digits: u8[8] = ['0'; 8];
    var rem = fp;
    var d: i32 = p - 1;
    while d >= 0 {
        digits[d] = ('0' + (rem % 10)) as u8;
        rem /= 10;
        d -= 1;
    }
    var j: i32 = 0;
    while j < p {
        out.push(digits[j]);
        j += 1;
    }
    out
}

fn format_tick_label(v: f64, precision: i32) -> u8[>..] {
    var out = format_ruler_value(v, precision);
    if precision <= 0 { return out; }
    var end = out.len;
    while end > 0 && out[end - 1] == '0' { end -= 1; }
    if end > 0 && out[end - 1] == '.' { end -= 1; }
    out.resize(end);
    out
}

fn push_ruler_sample(rs: RulerSlider&, age: f32, raw: f64) {
    if rs.samples.len >= 6 {
        var k: i64 = 0;
        while k + 1 < rs.samples.len {
            rs.samples[k] = rs.samples[k + 1];
            k += 1;
        }
        rs.samples[rs.samples.len - 1] = RulerSample { age: age, raw: raw };
    } else {
        rs.samples.push(RulerSample { age: age, raw: raw });
    }
}

fn render_digit_readout(rs: RulerSlider&, ui: kui_ui::Ui&, base: u64, next: const u8[:], ink: kgpui::Hsla, rm: bool) -> kui_ui::El {
    let changed_text = !rs.readout_init || rs.last_readout[0..rs.last_readout.len] != next;
    if changed_text {
        let first = !rs.readout_init;
        rs.readout_init = true;
        let n = min(next.len, 24);
        rs.last_readout.resize(0);
        if n > 0 { rs.last_readout.append(next[0..n]); }

        // Columns keep right-anchored identity (index 0 = rightmost char)
        while rs.columns.len < n {
            let ch = next[n - 1 - rs.columns.len];
            let d_val: f32 = if ch >= '0' && ch <= '9' { ch - '0' } else { 0.0 };
            rs.columns.push(DigitColumn {
                ch: ch,
                position: kui_ui::slide_new(d_val),
                presence: kui_ui::slide_new(if first { 1.0 } else { 0.0 }),
            });
        }
        var idx: i64 = 0;
        while idx < rs.columns.len {
            if idx >= n {
                rs.columns[idx].presence.duration(0.0, 0.40, rm);
            } else {
                let ch = next[n - 1 - idx];
                rs.columns[idx].ch = ch;
                rs.columns[idx].presence.duration(1.0, 0.40, rm);
                if ch >= '0' && ch <= '9' {
                    rs.columns[idx].position.duration(ch - '0', 0.24, rm);
                }
            }
            idx += 1;
        }
    }

    let digit_w = kui_ui::measure_text_width("0", 28.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Medium);
    var row = kui_ui::div(ui)
        .id_u64(kui_ui::eid_child(base, "ruler-digits"))
        .flex_row()
        .items_end()
        .h(34.0);

    var rev: i64 = rs.columns.len - 1;
    while rev >= 0 {
        let pv, pact = rs.columns[rev].presence.value(rm);
        if pact && !rm { ui.request_animation_frame(); }
        let present = kui_ui::clamp01(pv);
        if present >= 0.0001 {
            let ch = rs.columns[rev].ch;
            let is_dig = ch >= '0' && ch <= '9';
            var ch_buf: u8[..4] = [];
            ch_buf.push(ch);
            let cw = if is_dig {
                digit_w
            } else {
                kui_ui::measure_text_width(ch_buf, 28.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Medium)
            };
            var cell = kui_ui::div(ui)
                .id_u64(kui_ui::eid_index(kui_ui::eid_child(base, "ruler-digit"), rev))
                .relative()
                .w(cw * present)
                .h(34.0)
                .flex_none()
                .overflow_hidden()
                .opacity(present)
                .child(
                    kui_ui::text_el(ui, "0")
                        .text_size(28.0).line_height(34.0).font_medium()
                        .opacity(0.0)
                );
            if is_dig {
                let pos_v, pos_act = rs.columns[rev].position.value(rm);
                if pos_act && !rm { ui.request_animation_frame(); }
                let pos = kui_ui::clampf(pos_v, 0.0, 9.0);
                let first_d = floor(pos) as i64;
                let end_d = min(9, first_d + 1);
                var dv = first_d;
                while dv <= end_d {
                    var dbuf: u8[..4] = [];
                    dbuf.push(('0' + dv) as u8);
                    cell = cell.child(
                        kui_ui::text_el(ui, dbuf)
                            .absolute()
                            .top((dv - pos) * 34.0)
                            .left(0.0)
                            .w(cw)
                            .text_center()
                            .text_size(28.0).line_height(34.0).font_medium().text_color(ink)
                    );
                    dv += 1;
                }
            } else {
                cell = cell.child(
                    kui_ui::text_el(ui, ch_buf)
                        .absolute()
                        .top(0.0)
                        .left(0.0)
                        .text_size(28.0).line_height(34.0).font_medium().text_color(ink)
                );
            }
            row = row.child(cell);
        }
        rev -= 1;
    }
    row
}

fn render(rs: RulerSlider&, ui: kui_ui::Ui&) -> kui_ui::El, RulerChanged {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash(rs.id_str);
    let tape_id = kui_ui::eid_child(base, "tape");
    let anim_id = kui_ui::eid_child(base, "anim");

    let span = max(0.0001, rs.max_val - rs.min_val);
    let tb = ui.bounds_of(tape_id);
    let eff_max_w = min(rs.width, max(220.0, ui.viewport_w - 32.0));
    let tape_w: f32 = if tb.size.width > 40.0 { tb.size.width } else { eff_max_w };

    var changed = false;
    var committed = false;
    var released_now = false;
    var release_vel_norm: f32 = 0.0;

    var current_val = rs.val;
    {
        let st .= ui.state_of(anim_id);
        if !st.initialized {
            st.initialized = true;
            st.primary_slide = kui_ui::slide_snappy(((rs.val - rs.min_val) / span) as f32);
        }
        let pos_f, _ = st.primary_slide.value(rm);
        current_val = rs.min_val + pos_f * span;
    }

    if !rs.disabled {
        var ei: i64 = 0;
        while ei < ui.events.len {
            let uev = ui.events[ei];
            if uev.kind == kui_ui::UiEventKind.MouseDown && uev.button == 1 {
                if tb.size.width > 40.0 && tb.contains(kui_ui::point(uev.x, uev.y)) {
                    rs.dragging = true;
                    rs.drag_start_x = uev.x;
                    rs.drag_start_val = current_val;
                    rs.original_val = rs.val;
                    rs.drag_raw = current_val;
                    rs.drag_moved = false;
                    rs.has_wheel_val = false;
                    rs.since_grab.restart(false);
                    rs.samples.resize(0);
                    rs.push_ruler_sample(0.0, current_val);
                    ui.set_focus(tape_id, false);
                }
            } else if uev.kind == kui_ui::UiEventKind.MouseMove && rs.dragging {
                let dx = (uev.x - rs.drag_start_x) as f64;
                if abs(dx) >= 4.0 { rs.drag_moved = true; }
                let raw = min(rs.max_val, max(rs.min_val, rs.drag_start_val - dx / rs.spacing * rs.step));
                rs.drag_raw = raw;
                rs.push_ruler_sample(rs.since_grab.age(false), raw);
                let snapped = snap_ruler(rs.min_val, rs.max_val, rs.step, raw);
                if abs(snapped - rs.val) > 0.000001 {
                    rs.val = snapped;
                    changed = true;
                }
                {
                    let st .= ui.state_of(anim_id);
                    st.primary_slide.reset(((raw - rs.min_val) / span) as f32);
                }
            } else if ((uev.kind == kui_ui::UiEventKind.MouseUp && uev.button == 1) || uev.cancelled) && rs.dragging {
                rs.dragging = false;
                if uev.cancelled {
                    rs.val = rs.original_val;
                    released_now = true;
                    release_vel_norm = 0.0;
                } else if !rs.drag_moved && tb.size.width > 40.0 {
                    let center_x = tb.origin.x + tb.size.width * 0.5;
                    let click_raw = rs.drag_start_val + (uev.x - center_x) / rs.spacing * rs.step;
                    let snapped = snap_ruler(rs.min_val, rs.max_val, rs.step, click_raw);
                    if abs(snapped - rs.val) > 0.000001 {
                        rs.val = snapped;
                        changed = true;
                    }
                    committed = true;
                    released_now = true;
                    release_vel_norm = 0.0;
                } else {
                    var vel: f64 = 0.0;
                    let now_age = rs.since_grab.age(false);
                    if rs.samples.len >= 2 {
                        let s0 = rs.samples[0];
                        let s1 = rs.samples[rs.samples.len - 1];
                        if s1.age - s0.age > 0.008 && now_age - s1.age < 0.08 {
                            vel = (s1.raw - s0.raw) / (s1.age - s0.age);
                        }
                    }
                    let momentum: f64 = if rm { 0.0 } else { clamp(vel * 0.1, -rs.step * 10.0, rs.step * 10.0) };
                    let target = snap_ruler(rs.min_val, rs.max_val, rs.step, rs.drag_raw + momentum);
                    if abs(target - rs.val) > 0.000001 {
                        rs.val = target;
                        changed = true;
                    }
                    committed = true;
                    released_now = true;
                    release_vel_norm = if rm { 0.0 } else { (vel / span) as f32 };
                }
            } else if uev.kind == kui_ui::UiEventKind.MouseWheel && tb.contains(kui_ui::point(uev.x, uev.y)) {
                // ONLY horizontal wheel scrolling (never hijack vertical page scroll!)
                if abs(uev.dx) > abs(uev.dy) && abs(uev.dx) >= 0.01 {
                    let cur_w = if rs.has_wheel_val { rs.wheel_value } else { rs.val };
                    let next_w = min(rs.max_val, max(rs.min_val, cur_w - uev.dx / rs.spacing * rs.step));
                    rs.wheel_value = next_w;
                    rs.has_wheel_val = true;
                    let snapped = snap_ruler(rs.min_val, rs.max_val, rs.step, next_w);
                    if abs(snapped - rs.val) > 0.000001 {
                        rs.val = snapped;
                        changed = true;
                        committed = true;
                    }
                }
            } else if uev.kind == kui_ui::UiEventKind.KeyDown && ui.is_focused(tape_id) {
                let k = ui.event_key_name(uev);
                let mult: f64 = if uev.shift { rs.major_every } else { 1.0 };
                var next = rs.val;
                var hit = false;
                if k == "Left" || k == "Down" { next = rs.val - rs.step * mult; hit = true; }
                else if k == "Right" || k == "Up" { next = rs.val + rs.step * mult; hit = true; }
                else if k == "PageDown" { next = rs.val - rs.step * rs.major_every; hit = true; }
                else if k == "PageUp" { next = rs.val + rs.step * rs.major_every; hit = true; }
                else if k == "Home" { next = rs.min_val; hit = true; }
                else if k == "End" { next = rs.max_val; hit = true; }
                if hit {
                    rs.has_wheel_val = false;
                    let snapped = snap_ruler(rs.min_val, rs.max_val, rs.step, next);
                    if abs(snapped - rs.val) > 0.000001 {
                        rs.val = snapped;
                        changed = true;
                        committed = true;
                    }
                }
            }
            ei += 1;
        }
    }

    let norm_target = ((rs.val - rs.min_val) / span) as f32;
    var disp_val = rs.val;
    var need_anim = false;
    {
        let st .= ui.state_of(anim_id);
        if released_now {
            st.primary_slide.release(norm_target, release_vel_norm, 0.50, rm);
        } else if !rs.dragging && abs(st.primary_slide.to - norm_target) > 0.0001 {
            st.primary_slide.duration(norm_target, 0.26, rm);
        }
        let fv, fa = st.primary_slide.value(rm);
        disp_val = rs.min_val + fv * span;
        if fa { need_anim = true; }
    }
    if need_anim && !rm { ui.request_animation_frame(); }

    // Render crisp vector ruler ticks (max 2048, 1.0px stroke) + filled center needle (2x36px bottom rounded)
    let tape_h: f32 = 72.0;
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let fade_zone: f32 = max(16.0, tape_w * 0.22);
    let half_steps = ((tape_w as f64) * 0.5 / rs.spacing + 2.0) * rs.step;
    let left_v = max(rs.min_val, disp_val - half_steps);
    let right_v = min(rs.max_val, disp_val + half_steps);
    let start_i = max(0, ceil((left_v - rs.min_val) / rs.step) as i64);
    let end_i = min(start_i + 2048, max(0, floor((right_v - rs.min_val) / rs.step) as i64));
    let half_major = max(1, rs.major_every / 2);

    var label_layer = kui_ui::div(ui).absolute().inset_0();
    var ti: i64 = start_i;
    while ti <= end_i {
        let val = rs.min_val + ti * rs.step;
        let x: f32 = tape_w * 0.5 + (((val - disp_val) / rs.step * rs.spacing) as f32);
        let edge_alpha = kui_ui::clamp01(min(x / fade_zone, (tape_w - x) / fade_zone));
        if edge_alpha > 0.01 {
            let is_major = (ti % rs.major_every) == 0;
            let is_mid = (ti % half_major) == 0;
            let tick_h: f32 = if is_major { 28.0 } else if is_mid { 20.0 } else { 12.0 };
            let base_a: f32 = if is_major { 0.48 } else { 0.20 };
            pb.reset();
            pb.move_to(kgpui::Point { x: x, y: 0.0 });
            pb.line_to(kgpui::Point { x: x, y: tick_h });
            pb.stroke_into(dl, 1.0, p.ink.opacity(base_a * edge_alpha), false);

            if is_major {
                let lbl = format_tick_label(val, rs.precision);
                let lw = kui_ui::measure_text_width(lbl, 11.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Regular) + 6.0;
                label_layer = label_layer.child(
                    kui_ui::div(ui)
                        .absolute()
                        .left(x - lw * 0.5)
                        .top(36.0)
                        .w(lw)
                        .flex_row()
                        .justify_center()
                        .child(
                            kui_ui::text_el(ui, lbl)
                                .text_size(11.0)
                                .text_color(p.faint.opacity(edge_alpha))
                                .whitespace_nowrap()
                        )
                );
            }
        }
        ti += 1;
    }

    // Center fixed needle: filled 2x36px rect with bottom-rounded cap (0, 0, 2, 2)
    let nx = tape_w * 0.5 - 1.0;
    pb.reset();
    pb.add_rect(nx, 0.0, 2.0, 34.0);
    pb.fill_into(dl, p.bright);
    pb.reset();
    pb.add_circle(tape_w * 0.5, 34.0, 1.0, 8);
    pb.fill_into(dl, p.bright);

    let val_str = format_ruler_value(rs.val, rs.precision);
    var aria_val: u8[>..] = [];
    aria_val.append(val_str);
    if rs.unit.len > 0 {
        aria_val.push(' ');
        aria_val.append(rs.unit);
    }

    let tape = kui_ui::div(ui)
        .id_u64(tape_id)
        .role(kgpui::Role.Slider)
        .aria_label(rs.label)
        .aria_value(aria_val)
        .aria_numeric_value(rs.val)
        .aria_min_numeric_value(rs.min_val)
        .aria_max_numeric_value(rs.max_val)
        .aria_numeric_value_step(rs.step)
        .tab_index(if rs.disabled { -1 } else { 0 })
        .disabled(rs.disabled)
        .relative()
        .w_full()
        .h(tape_h)
        .rounded(r)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .overflow_hidden()
        .cursor_ew_resize()
        .focus_ring(p.focus)
        .child(kui_ui::canvas_el(ui, tape_w, tape_h, dl.vertices))
        .child(label_layer);

    let digits_el = rs.render_digit_readout(ui, base, val_str, p.ink, rm);
    var readout = kui_ui::div(ui)
        .id_u64(kui_ui::eid_child(base, "ruler-readout"))
        .mb(12.0)
        .flex_row()
        .items_end()
        .gap(8.4)
        .child(digits_el);
    if rs.unit.len > 0 {
        readout = readout.child(
            kui_ui::text_el(ui, rs.unit)
                .id_u64(kui_ui::eid_child(base, "ruler-unit"))
                .text_size(16.0).text_color(p.secondary).whitespace_nowrap()
        );
    }

    var root = kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .max_w(eff_max_w)
        .flex_col()
        .items_center()
        .gap(4.0)
        .child(kui_ui::text_el(ui, rs.label).text_size(14.0).text_color(p.secondary))
        .child(readout)
        .child(tape);

    if rs.disabled { root = root.opacity(0.5); }

    return root, RulerChanged { changed: changed, committed: committed, value: rs.val };
}

var g_ruler_h: RulerSlider = RulerSlider { id_str: "ruler-height", label: "Height", .. };
var g_ruler_w: RulerSlider = RulerSlider { id_str: "ruler-weight", label: "Weight", .. };

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let w_px: f32 = min(390.0, max(260.0, ui.viewport_w - 32.0));
    if ui.begin_demo("demo:ruler-slider", false) {
        g_ruler_h = new("ruler-height", "Height", 120.0, 220.0, 1.0, 172.0).with_unit("cm");
        g_ruler_w = new("ruler-weight", "Weight", 35.0, 140.0, 0.5, 68.5).with_unit("kg");
    }
    g_ruler_h.label = kui::tr(ui, "Height", "身高");
    g_ruler_h.width = w_px;
    g_ruler_w.label = kui::tr(ui, "Weight", "体重");
    g_ruler_w.width = w_px;

    let h_el, _ = g_ruler_h.render(ui);
    let w_el, _ = g_ruler_w.render(ui);

    kui_ui::div(ui)
        .w_full()
        .max_w(390.0)
        .flex_col()
        .items_center()
        .gap(28.0)
        .child(h_el)
        .child(w_el)
}
