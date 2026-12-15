// AnimatedCounter — Formatted proportional numeric counter with place-keyed rolling digit wheels.
// Source-to-source pure-K port of KUI registry/src/components/animated_counter.rs & extra_story/charts.rs.

namespace kui_animated_counter;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.text;
import engine.state;
import engine.element;
import foundation.theme;
import foundation.init;
import primitives.control;
import primitives.family;

struct DigitWheel {
    target: i32 = 0,
    position: kui_ui::Slide = kui_ui::Slide {},
    width: kui_ui::Slide = kui_ui::Slide {},
}

struct AnimatedCounter {
    id_str: const u8[:],
    value: f64 = 0.0,
    label: const u8[:] = "",
    prefix: const u8[:] = "",
    suffix: const u8[:] = "",
    decimals: i64 = 0,
    size: f32 = 30.0,
    line_height: f32 = 1.0,
    wheel_seconds: f32 = 0.40,
    feather: f32 = 0.16,
    font_weight: kui_ui::FontWeight = kui_ui::FontWeight.Medium,
    accessible: bool = true,
    animate_on_view: bool = false,
    revealed: bool = false,
    visible: bool = true,
    started: bool = false,
}

fn new(id: const u8[:], value: f64) -> AnimatedCounter {
    AnimatedCounter {
        id_str: id,
        value: if is_finite(value) { value } else { 0.0 },
        label: "",
        prefix: "",
        suffix: "",
        decimals: 0,
        size: 30.0,
        line_height: 1.0,
        wheel_seconds: 0.40,
        feather: 0.16,
        font_weight: kui_ui::FontWeight.Medium,
        accessible: true,
        animate_on_view: false,
        revealed: false,
        visible: true,
        started: false,
    }
}

fn with_label(c: AnimatedCounter, label: const u8[:]) -> AnimatedCounter {
    AnimatedCounter { label: label, ..c }
}

fn with_prefix(c: AnimatedCounter, prefix: const u8[:]) -> AnimatedCounter {
    AnimatedCounter { prefix: prefix, ..c }
}

fn with_suffix(c: AnimatedCounter, suffix: const u8[:]) -> AnimatedCounter {
    AnimatedCounter { suffix: suffix, ..c }
}

fn with_decimals(c: AnimatedCounter, decimals: i64) -> AnimatedCounter {
    AnimatedCounter { decimals: max(0, min(6, decimals)), ..c }
}

fn with_size(c: AnimatedCounter, sz: f32) -> AnimatedCounter {
    if !is_finite(sz) { return c; }
    AnimatedCounter { size: max(10.0, min(96.0, sz)), ..c }
}

fn with_wheel_duration(c: AnimatedCounter, seconds: f32) -> AnimatedCounter {
    AnimatedCounter { wheel_seconds: seconds, ..c }
}

fn set_wheel_size(c: AnimatedCounter&, sz: f32) {
    if is_finite(sz) {
        c.size = max(10.0, min(96.0, sz));
    }
}

fn with_wheel_style(
    c: AnimatedCounter,
    line_height: f32,
    feather: f32,
    font_weight: kui_ui::FontWeight,
) -> AnimatedCounter {
    AnimatedCounter {
        line_height: line_height,
        feather: feather,
        font_weight: font_weight,
        ..c
    }
}

fn with_accessibility(c: AnimatedCounter, accessible: bool) -> AnimatedCounter {
    AnimatedCounter { accessible: accessible, ..c }
}

fn with_animate_on_view(c: AnimatedCounter, animate: bool) -> AnimatedCounter {
    AnimatedCounter { animate_on_view: animate, ..c }
}

fn set_visible(c: AnimatedCounter&, visible: bool) {
    c.visible = visible;
}

fn value(c: AnimatedCounter) -> f64 {
    c.value
}

fn set_value(c: AnimatedCounter&, val: f64) {
    if !is_finite(val) || val == c.value { return; }
    c.value = val;
}

fn wheel_target(prev: i32, digit: i32, upward: bool) -> i32 {
    let rem_prev = ((prev % 10) + 10) % 10;
    let delta = digit - rem_prev;
    if upward {
        return prev + (((delta % 10) + 10) % 10);
    }
    prev - (((-delta % 10) + 10) % 10)
}

fn visible_portion(bounds: kui_ui::Bounds, vp_w: f32, vp_h: f32) -> f32 {
    let bw = bounds.size.width;
    let bh = bounds.size.height;
    if bw <= 0.0 || bh <= 0.0 { return 0.0; }
    let x0 = max(0.0, bounds.origin.x);
    let y0 = max(0.0, bounds.origin.y);
    let x1 = min(vp_w, bounds.origin.x + bw);
    let y1 = min(vp_h, bounds.origin.y + bh);
    let vw = max(0.0, x1 - x0);
    let vh = max(0.0, y1 - y0);
    kui_ui::clamp01((vw * vh) / (bw * bh))
}

// Precision-safe raw unsigned decimal string (no i64 overflow on trillion+ values with decimals).
fn raw_unsigned(val: f64, decimals: i64) -> u8[>..] {
    var out: u8[>..] = [];
    let dec = max(0, min(6, decimals));
    let mag = if is_finite(val) { abs(val) } else { 0.0 };
    var scale: f64 = 1.0;
    var k: i64 = 0;
    while k < dec {
        scale *= 10.0;
        k += 1;
    }
    let whole_f = floor(mag);
    let rem = mag - whole_f;
    var frac_i: i64 = round(rem * scale) as i64;
    let div_i: i64 = scale as i64;
    var carry: f64 = 0.0;
    if dec == 0 {
        if rem >= 0.5 { carry = 1.0; }
        frac_i = 0;
    } else if frac_i >= div_i {
        frac_i -= div_i;
        carry = 1.0;
    }
    let whole_val = whole_f + carry;
    if whole_val < 9007199254740992.0 {
        let whole_i = whole_val as i64;
        out.append(str(whole_i));
    } else {
        // Fallback digit extraction for very large finite floats
        var tmp = whole_val;
        var rev: u8[>..] = [];
        var iter_count: i64 = 0;
        while tmp >= 1.0 && iter_count < 32 {
            let q = floor(tmp / 10.0);
            var d = round(tmp - q * 10.0) as i64;
            if d < 0 { d = 0; }
            if d > 9 { d = 9; }
            rev.push((48 + d) as u8);
            tmp = q;
            iter_count += 1;
        }
        if rev.len == 0 { rev.push('0'); }
        var ri = rev.len - 1;
        while ri >= 0 {
            out.push(rev[ri]);
            ri -= 1;
        }
    }
    if dec > 0 {
        out.push('.');
        let f_digits = str(frac_i);
        var zeros = dec - f_digits.len;
        while zeros > 0 {
            out.push('0');
            zeros -= 1;
        }
        out.append(f_digits);
    }
    out
}

fn format_number(val: f64, decimals: i64, prefix: const u8[:], suffix: const u8[:]) -> u8[>..] {
    var out: u8[>..] = [];
    out.append(prefix);
    if is_finite(val) && val < 0.0 {
        // True minus sign (U+2212) matching upstream
        out.append("−");
    }
    let raw = raw_unsigned(val, decimals);
    var dot_pos: i64 = raw.len;
    var idx: i64 = 0;
    while idx < raw.len {
        if raw[idx] == '.' {
            dot_pos = idx;
            break;
        }
        idx += 1;
    }
    var wi: i64 = 0;
    while wi < dot_pos {
        if wi > 0 && ((dot_pos - wi) % 3) == 0 {
            out.push(',');
        }
        out.push(raw[wi]);
        wi += 1;
    }
    if dot_pos < raw.len {
        var fi: i64 = dot_pos;
        while fi < raw.len {
            out.push(raw[fi]);
            fi += 1;
        }
    }
    out.append(suffix);
    out
}

fn formatted(c: AnimatedCounter) -> u8[>..] {
    format_number(c.value, c.decimals, c.prefix, c.suffix)
}

fn render_counter_inner(c: AnimatedCounter, ui: kui_ui::Ui&, eid: u64) -> kui_ui::El {
    let p = kui::paint_get();
    let rm = kui::disabled_motion() || ui.reduced_motion;

    // Extract incoming ASCII digits in reverse order (index 0 = least significant digit).
    let raw = raw_unsigned(c.value, c.decimals);
    var incoming: i32[..32] = [];
    var ri: i64 = raw.len - 1;
    while ri >= 0 && incoming.len < 32 {
        let b = raw[ri];
        if b >= '0' && b <= '9' {
            incoming.push((b - '0'));
        }
        ri -= 1;
    }
    let in_len = incoming.len;

    // Persistent counter metadata stored in ui.state_of(meta_eid).
    // int_val: max_digits_seen | (revealed_flag << 16)
    // float_val: previous f32 value approximation, text_states: previous raw string for exact f64 comparison.
    let meta_eid = kui_ui::eid_child(eid, "meta");
    let val_key = kui_ui::eid_child(eid, "val-str");
    let bounds = ui.bounds_of(eid);
    let has_bounds = bounds.size.width > 0.0 && bounds.size.height > 0.0;
    let portion = visible_portion(bounds, ui.viewport_w, ui.viewport_h);
    let visible = c.visible && (!has_bounds || portion > 0.0);

    var first = false;
    var revealed = c.revealed;
    var digit_count: i64 = in_len;
    var val_changed = false;
    var upward = true;
    let cur_key = format_number(c.value, c.decimals, "", "");

    {
        let meta .= ui.state_of(meta_eid);
        if !meta.initialized {
            meta.initialized = true;
            first = true;
            revealed = c.revealed || !c.animate_on_view || rm;
            digit_count = in_len;
            meta.int_val = digit_count | (if revealed { 1 << 16 } else { 0 });
            meta.float_val = c.value as f32;
            meta.float_val2 = bounds.size.width;
            ui.write_text_state(val_key, cur_key);
        } else {
            let prev_digits = meta.int_val & 0xFFFF;
            revealed = ((meta.int_val >> 16) & 1) != 0 || !c.animate_on_view || rm;
            digit_count = max(prev_digits, in_len);
            let prev_str = ui.read_text_state(val_key, "");
            if prev_str != cur_key {
                val_changed = true;
                upward = (c.value as f32) >= meta.float_val;
                meta.float_val = c.value as f32;
                ui.write_text_state(val_key, cur_key);
            }
            if abs(meta.float_val2 - bounds.size.width) > 0.5 {
                meta.float_val2 = bounds.size.width;
                if c.visible { ui.request_animation_frame(); }
            }
            meta.int_val = digit_count | (if revealed { 1 << 16 } else { 0 });
        }
    }

    // Update per-place digit wheels.
    let wheel_base = kui_ui::eid_child(eid, "dig");
    if first || val_changed {
        var di: i64 = 0;
        while di < digit_count {
            let deid = kui_ui::eid_index(wheel_base, di);
            let ds .= ui.state_of(deid);
            let active_f: f32 = if di < in_len { 1.0 } else { 0.0 };
            if !ds.initialized {
                ds.initialized = true;
                ds.secondary_slide.reset(if first { active_f } else { 0.0 });
                ds.secondary_slide.duration(active_f, 0.42, rm);
                if di < in_len {
                    let next_d = incoming[di];
                    ds.int_val = next_d;
                    let start_pos: f32 = if first && c.animate_on_view && !revealed { 0.0 } else { next_d };
                    ds.primary_slide.reset(start_pos);
                } else {
                    ds.int_val = 0;
                    ds.primary_slide.reset(0.0);
                }
            } else {
                ds.secondary_slide.duration(active_f, 0.42, rm);
                if di < in_len {
                    let next_d = incoming[di];
                    if c.animate_on_view && !revealed {
                        ds.int_val = next_d;
                        ds.primary_slide.reset(0.0);
                    } else {
                        var cur_t = ds.int_val as i32;
                        if abs(cur_t) > 10000 {
                            let shift = (cur_t / 10) * 10;
                            cur_t -= shift;
                            ds.primary_slide.translate(-(shift as f32));
                        }
                        let new_t = wheel_target(cur_t, next_d, upward);
                        ds.int_val = new_t;
                        ds.primary_slide.duration(new_t, c.wheel_seconds, rm);
                    }
                }
            }
            di += 1;
        }
    }

    // Animate-on-view reveal once >= 60% of bounds are inside viewport.
    if c.animate_on_view && !revealed {
        if !has_bounds && c.visible {
            ui.request_animation_frame();
        } else if visible && portion >= 0.6 {
            revealed = true;
            {
                let meta .= ui.state_of(meta_eid);
                meta.int_val = digit_count | (1 << 16);
            }
            var di: i64 = 0;
            while di < digit_count {
                let deid = kui_ui::eid_index(wheel_base, di);
                let ds .= ui.state_of(deid);
                let delay = min(0.25, ((digit_count - 1 - di) as f32) * 0.035);
                ds.primary_slide.delayed(ds.int_val, 0.48, delay, rm);
                di += 1;
            }
        }
    }

    let em = c.size;
    let h = em * c.line_height;
    let feather = em * c.feather;
    let digit_w = kui_ui::measure_text_width("0", em, kui_ui::FontFamily.Sans, c.font_weight);
    let dot_w = kui_ui::measure_text_width(".", em, kui_ui::FontFamily.Sans, c.font_weight);
    let comma_w = kui_ui::measure_text_width(",", em, kui_ui::FontFamily.Sans, c.font_weight);

    var moving = false;
    var content = kui_ui::div(ui)
        .flex_row()
        .items_center()
        .text_size(em)
        .line_height(h)
        .font_weight(c.font_weight)
        .text_color(p.ink);

    if c.prefix.len > 0 {
        content = content.child(
            kui_ui::text_el(ui, c.prefix)
                .text_size(em)
                .line_height(h)
                .font_weight(c.font_weight)
                .text_color(p.ink)
                .whitespace_nowrap(),
        );
    }
    if c.value < 0.0 {
        content = content.child(
            kui_ui::text_el(ui, "−")
                .text_size(em)
                .line_height(h)
                .font_weight(c.font_weight)
                .text_color(p.ink)
                .whitespace_nowrap(),
        );
    }

    var idx_rev: i64 = digit_count - 1;
    while idx_rev >= 0 {
        let deid = kui_ui::eid_index(wheel_base, idx_rev);
        var wv: f32 = 1.0;
        var w_act = false;
        var pos: f32 = 0.0;
        var p_act = false;
        {
            let ds .= ui.state_of(deid);
            let a_v, a_m = ds.secondary_slide.value(rm);
            wv = a_v;
            w_act = a_m;
            let p_v, p_m = ds.primary_slide.value(rm);
            pos = p_v;
            p_act = p_m;
        }
        if w_act { moving = true; }
        let alpha = kui_ui::clamp01(wv);
        if alpha >= 0.001 {
            if p_act { moving = true; }
            let first_d = floor(pos) as i32;
            let frac = pos - (first_d);
            let d0 = ((first_d % 10) + 10) % 10;
            let d1 = (((first_d + 1) % 10) + 10) % 10;
            let op0 = kui_ui::clamp01(1.0 - abs(-frac));
            let op1 = kui_ui::clamp01(1.0 - abs(1.0 - frac));
            var s0: u8[..4] = [];
            s0.push((48 + d0) as u8);
            var s1: u8[..4] = [];
            s1.push((48 + d1) as u8);

            var wheel_col = kui_ui::div(ui)
                .relative()
                .flex_none()
                .h(h + feather * 2.0)
                .mt(-feather)
                .mb(-feather)
                .w(digit_w * alpha)
                .overflow_hidden()
                .opacity(alpha);
            if op0 >= 0.001 {
                wheel_col = wheel_col.child(
                    kui_ui::text_el(ui, s0)
                        .absolute()
                        .left(0.0)
                        .top(feather + (-frac) * h)
                        .text_size(em)
                        .line_height(h)
                        .font_weight(c.font_weight)
                        .text_color(p.ink.opacity(op0))
                        .whitespace_nowrap(),
                );
            }
            if op1 >= 0.001 {
                wheel_col = wheel_col.child(
                    kui_ui::text_el(ui, s1)
                        .absolute()
                        .left(0.0)
                        .top(feather + (1.0 - frac) * h)
                        .text_size(em)
                        .line_height(h)
                        .font_weight(c.font_weight)
                        .text_color(p.ink.opacity(op1))
                        .whitespace_nowrap(),
                );
            }
            content = content.child(wheel_col);

            if idx_rev == c.decimals && c.decimals > 0 {
                content = content.child(
                    kui_ui::div(ui)
                        .flex_none()
                        .w(dot_w * alpha)
                        .opacity(alpha)
                        .overflow_hidden()
                        .child(
                            kui_ui::text_el(ui, ".")
                                .text_size(em)
                                .line_height(h)
                                .font_weight(c.font_weight)
                                .text_color(p.ink)
                                .whitespace_nowrap(),
                        ),
                );
            } else if idx_rev > c.decimals && ((idx_rev - c.decimals) % 3) == 0 {
                content = content.child(
                    kui_ui::div(ui)
                        .flex_none()
                        .w(comma_w * alpha)
                        .opacity(alpha)
                        .overflow_hidden()
                        .child(
                            kui_ui::text_el(ui, ",")
                                .text_size(em)
                                .line_height(h)
                                .font_weight(c.font_weight)
                                .text_color(p.ink)
                                .whitespace_nowrap(),
                        ),
                );
            }
        }
        idx_rev -= 1;
    }

    if c.suffix.len > 0 {
        content = content.child(
            kui_ui::text_el(ui, c.suffix)
                .text_size(em)
                .line_height(h)
                .font_weight(c.font_weight)
                .text_color(p.ink)
                .whitespace_nowrap(),
        );
    }

    if moving && visible {
        ui.request_animation_frame();
    }

    let fmt_str = format_number(c.value, c.decimals, c.prefix, c.suffix);
    let aria: u8[>..] = if c.label.len > 0 {
        str(c.label, ": ", fmt_str)
    } else {
        str(fmt_str)
    };

    var col = kui_ui::div(ui)
        .id_u64(eid)
        .relative()
        .flex_none()
        .flex_col()
        .items_start();
    if c.accessible {
        col = col.role(kgpui::Role.Label).aria_label(aria);
    }
    if c.label.len > 0 {
        col = col.child(
            kui_ui::div(ui)
                .mb(8.0)
                .child(
                    kui_ui::text_el(ui, c.label)
                        .text_size(12.0)
                        .line_height(16.8)
                        .text_color(p.faint)
                        .whitespace_nowrap(),
                ),
        );
    }
    col = col.child(content);
    col
}

fn render(c: AnimatedCounter, ui: kui_ui::Ui&) -> kui_ui::El {
    render_counter_inner(c, ui, kui_ui::eid_hash(c.id_str))
}

fn render_u64(c: AnimatedCounter, ui: kui_ui::Ui&, eid: u64) -> kui_ui::El {
    render_counter_inner(c, ui, eid)
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("demo:animated-counter");
    let btn_id = kui_ui::eid_child(sid, "change-values");
    var step: i64 = 0;
    {
        let r .= ui.state_of(sid);
        if r.initialized {
            step = r.int_val % 3;
        }
    }
    let key_act = ui.is_focused(btn_id)
        && (ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space") || ui.key_pressed_named(" "));
    if ui.was_clicked(btn_id) || (key_act && !ui.was_clicked_keyboard(btn_id)) {
        step = (step + 1) % 3;
    }

    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let reqs: f64[3] = [12480.0, 18216.0, 9845.0];
    let resp: f64[3] = [97.5, 99.2, 94.7];
    let rev: f64[3] = [12540.25, 18375.50, 9760.80];

    let c0 = new("ac-requests", reqs[step])
        .with_label(kui::tr(ui, "Total requests", "请求总数"))
        .with_decimals(0)
        .with_animate_on_view(true);
    let c1 = new("ac-response", resp[step])
        .with_label(kui::tr(ui, "Response rate", "响应率"))
        .with_suffix("%")
        .with_decimals(1)
        .with_animate_on_view(true);
    let c2 = new("ac-revenue", rev[step])
        .with_label(kui::tr(ui, "Revenue", "收入"))
        .with_prefix("$")
        .with_decimals(2)
        .with_animate_on_view(true);

    let row = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_center()
        .gap(28.0)
        .child(render(c0, ui))
        .child(render(c1, ui))
        .child(render(c2, ui));

    let btn_lbl = kui::tr(ui, "Change values", "切换数值");
    let btn = kui_ui::div(ui)
        .id_u64(btn_id)
        .role(kgpui::Role.Button)
        .aria_label(btn_lbl)
        .tab_index(0)
        .flex_none()
        .h(36.0)
        .px_pad(12.0)
        .rounded(rad)
        .bg(p.panel)
        .hover_bg(p.hover)
        .border_1()
        .border_color(p.line)
        .focus_ring(p.focus)
        .flex_row()
        .items_center()
        .justify_center()
        .cursor_pointer()
        .child(
            kui_ui::text_el(ui, btn_lbl)
                .text_size(14.0)
                .font_medium()
                .text_color(p.ink)
                .whitespace_nowrap(),
        );

    {
        let r .= ui.state_of(sid);
        r.initialized = true;
        r.int_val = step;
    }

    kui_ui::div(ui)
        .w_full()
        .p(20.0)
        .flex_col()
        .items_center()
        .justify_center()
        .gap(34.0)
        .child(row)
        .child(btn)
}
