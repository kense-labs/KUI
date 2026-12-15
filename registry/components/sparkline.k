// Sparkline — Compact smooth trend sparkline with summary value, delta badge, pointer/keyboard inspection, and range selector.
// Source-to-source pure-K port of KUI registry/src/components/sparkline.rs, primitives/plot.rs, & family_story/insights.rs.

namespace kui_sparkline;

import std;
import math;
import dictionary;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.draw;
import engine.path;
import engine.state;
import engine.element;
import foundation.theme;
import foundation.init;
import primitives.control;
import primitives.family;
import primitives.presentation;
import primitives.plot;

let SPARK_CURVE_POINTS: i64 = 241;

struct Sparkline {
    id_str: const u8[:],
    title: const u8[:] = "",
    delta: f32 = 0.0,
    has_delta: bool = false,
    has_header: bool = false,
    width: f32 = 360.0,
    height: f32 = 102.0,
    last_inspected: i64 = -1,
}

struct SparkAnimState {
    initialized: bool = false,
    entrance: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    cursor: kui_ui::Slide = kui_ui::Slide {},
    cursor_alpha: kui_ui::Slide = kui_ui::Slide {},
    active: i64 = -1,
    last_sig: u64 = 0,
    curve: kui_ui::Slide[241] = [kui_ui::Slide {}; 241],
    curve_len: i64 = 0,
}

var g_spark_anim: dictionary<u64, SparkAnimState> = dictionary<u64, SparkAnimState> {};

fn new(id: const u8[:], title: const u8[:] = "") -> Sparkline {
    Sparkline {
        id_str: id,
        title: title,
        delta: 0.0,
        has_delta: false,
        has_header: false,
        width: 360.0,
        height: 102.0,
        last_inspected: -1,
    }
}

fn with_delta(c: Sparkline, pct: f32) -> Sparkline {
    if is_finite(pct) {
        return Sparkline { delta: pct, has_delta: true, ..c };
    }
    c
}

fn set_delta(c: Sparkline&, has_delta: bool, pct: f32 = 0.0) {
    if has_delta && is_finite(pct) {
        c.has_delta = true;
        c.delta = pct;
    } else {
        c.has_delta = false;
        c.delta = 0.0;
    }
}

fn with_header(c: Sparkline, has_header: bool = true) -> Sparkline {
    Sparkline { has_header: has_header, ..c }
}

// Symmetric acceleration and deceleration (exact match with presentation.rs::in_out).
fn in_out(x: f32) -> f32 {
    if x <= 0.0 { return 0.0; }
    if x >= 1.0 { return 1.0; }
    var a: f32 = 0.0;
    var b: f32 = 1.0;
    var step: i64 = 0;
    while step < 14 {
        let t = (a + b) * 0.5;
        let s = 1.0 - t;
        if 3.0 * s * s * t * 0.65 + 3.0 * s * t * t * 0.35 + t * t * t < x {
            a = t;
        } else {
            b = t;
        }
        step += 1;
    }
    let t = (a + b) * 0.5;
    t * t * (3.0 - 2.0 * t)
}

fn format_grouped(v: f32) -> u8[>..] {
    var out: u8[>..] = [];
    let rounded: i64 = if is_finite(v) { round(v) as i64 } else { 0 };
    if rounded < 0 { out.push('-'); }
    let mag: i64 = if rounded < 0 { -rounded } else { rounded };
    let digits = str(mag);
    var i: i64 = 0;
    while i < digits.len {
        if i > 0 && ((digits.len - i) % 3) == 0 {
            out.push(',');
        }
        out.push(digits[i]);
        i += 1;
    }
    out
}

fn format_delta(pct: f32) -> u8[>..] {
    var out: u8[>..] = [];
    let d10 = round(abs(pct) * 10.0) as i64;
    if pct >= 0.0 { out.push('+'); } else { out.push('-'); }
    format(out, d10 / 10, ".", d10 % 10, "%");
    out
}

fn samples_signature(samples: const kui::Sample[:]) -> u64 {
    var h: u64 = 14695981039346656037;
    h ^= samples.len as u64;
    h *= 1099511628211;
    var i: i64 = 0;
    while i < samples.len {
        let q = round(samples[i].value * 100.0) as i64;
        h ^= q as u64;
        h *= 1099511628211;
        var j: i64 = 0;
        let lbl = samples[i].label;
        while j < lbl.len {
            h ^= lbl[j];
            h *= 1099511628211;
            j += 1;
        }
        i += 1;
    }
    h
}

fn sync_spark_curve(st: SparkAnimState&, samples: const kui::Sample[:], first: bool, rm: bool) {
    if samples.len == 0 {
        st.curve_len = 0;
        return;
    }
    var vals: f32[>..] = [];
    var si: i64 = 0;
    while si < samples.len {
        vals.push(samples[si].value);
        si += 1;
    }
    var i: i64 = 0;
    while i < SPARK_CURVE_POINTS {
        let at = (i as f32) / (SPARK_CURVE_POINTS - 1);
        let target = kui::smooth_at(vals, at);
        if first || st.curve_len == 0 {
            st.curve[i] = kui_ui::slide_new(target);
        } else {
            st.curve[i].duration(target, 0.40, rm);
        }
        i += 1;
    }
    st.curve_len = SPARK_CURVE_POINTS;
}

fn resolve_range_input(ui: kui_ui::Ui&, base: u64, rcount: i64, selected_range: i64) -> i64 {
    if rcount <= 0 { return 0; }
    var next_range = max(0, min(rcount - 1, selected_range));
    var handled_key = false;
    var ri: i64 = 0;
    while ri < rcount {
        let rid = kui_ui::eid_index(kui_ui::eid_child(base, "rng"), ri);
        if ui.was_clicked(rid) {
            next_range = ri;
        }
        if !handled_key && ui.is_focused(rid) && rcount > 1 {
            if ui.key_pressed_named("Left") {
                next_range = (ri + rcount - 1) % rcount;
                ui.set_focus(kui_ui::eid_index(kui_ui::eid_child(base, "rng"), next_range), true);
                handled_key = true;
            } else if ui.key_pressed_named("Right") {
                next_range = (ri + 1) % rcount;
                ui.set_focus(kui_ui::eid_index(kui_ui::eid_child(base, "rng"), next_range), true);
                handled_key = true;
            } else if ui.key_pressed_named("Home") {
                next_range = 0;
                ui.set_focus(kui_ui::eid_index(kui_ui::eid_child(base, "rng"), 0), true);
                handled_key = true;
            } else if ui.key_pressed_named("End") {
                next_range = rcount - 1;
                ui.set_focus(kui_ui::eid_index(kui_ui::eid_child(base, "rng"), next_range), true);
                handled_key = true;
            }
        }
        ri += 1;
    }
    next_range
}

fn render_sparkline(
    c: Sparkline,
    ui: kui_ui::Ui&,
    samples: const kui::Sample[:],
    range_labels: const (const u8[:])[:],
    selected_range: i64,
    handle_range_input: bool = true,
) -> kui_ui::El, i64 {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash(c.id_str);
    let canvas_id = kui_ui::eid_child(base, "plot-area");
    let anim_key = kui_ui::eid_index(base, ui.kg_session_id);

    let rcount = range_labels.len;
    let next_range = if handle_range_input {
        resolve_range_input(ui, base, rcount, selected_range)
    } else if rcount > 0 {
        max(0, min(rcount - 1, selected_range))
    } else {
        0
    };

    let n = samples.len;
    let sig = samples_signature(samples);
    let st .= g_spark_anim.get_or_insert(anim_key, SparkAnimState { .. });
    if !st.initialized {
        st.initialized = true;
        st.entrance = kui_ui::phase_clock_new();
        st.entrance.restart(rm);
        st.cursor = kui_ui::slide_snappy(0.0);
        st.cursor_alpha = kui_ui::slide_snappy(0.0);
        st.active = -1;
        st.last_sig = sig;
        sync_spark_curve(st, samples, true, rm);
    } else if st.last_sig != sig {
        st.last_sig = sig;
        sync_spark_curve(st, samples, false, rm);
        st.active = -1;
        st.cursor_alpha.duration(0.0, 0.16, rm);
    }

    var next_active = st.active;
    let plot_hovered = ui.is_hovered(canvas_id);
    let plot_clicked = ui.was_clicked_pointer(canvas_id);
    let cb = ui.bounds_of(canvas_id);
    if n > 0 && cb.size.width > 10.0 && cb.size.height > 10.0 {
        let lx = ui.mouse_pos.x - cb.origin.x;
        let ly = ui.mouse_pos.y - cb.origin.y;
        let inside = lx >= 0.0 && lx <= cb.size.width && ly >= 0.0 && ly <= cb.size.height;
        if inside && (plot_hovered || plot_clicked) {
            let x_frac = kui_ui::clamp01(lx / max(1.0, cb.size.width));
            next_active = min(n - 1, max(0, round(x_frac * (n - 1)) as i64));
        } else if !plot_hovered && !ui.is_focused(canvas_id) {
            next_active = -1;
        }
    } else if !plot_hovered && !ui.is_focused(canvas_id) {
        next_active = -1;
    }

    // Keyboard navigation on Role.Figure plot area (exact plot.rs:575-610)
    if n > 0 && ui.is_focused(canvas_id) {
        let cur_i = if next_active >= 0 { next_active } else { 0 };
        if ui.key_pressed_named("Right") || ui.key_pressed_named("Down") {
            next_active = min(n - 1, cur_i + 1);
        } else if ui.key_pressed_named("Left") || ui.key_pressed_named("Up") {
            next_active = max(0, cur_i - 1);
        } else if ui.key_pressed_named("Home") {
            next_active = 0;
        } else if ui.key_pressed_named("End") {
            next_active = n - 1;
        } else if ui.key_pressed_named("Escape") {
            next_active = -1;
        }
    }
    if next_active >= n { next_active = -1; }

    // Apply inspect transition matching plot.rs:509-527
    if next_active != st.active {
        if next_active >= 0 {
            if st.active < 0 {
                st.cursor.reset(next_active);
            } else {
                st.cursor.duration(next_active, 0.26, rm);
            }
        } else if n > 0 {
            st.cursor.duration(n - 1, 0.26, rm);
        }
        st.cursor_alpha.duration(if next_active >= 0 { 1.0 } else { 0.0 }, 0.16, rm);
        st.active = next_active;
    }

    let ent_t, ent_act = st.entrance.time(0.84, rm);
    let cursor_v, cur_act = st.cursor.value(rm);
    let alpha_v, alp_act = st.cursor_alpha.value(rm);
    let cursor_alpha = kui_ui::clamp01(alpha_v);
    var need_anim = ent_act || cur_act || alp_act;

    var series: f32[>..] = [];
    if n >= 2 && st.curve_len == SPARK_CURVE_POINTS {
        var ci: i64 = 0;
        while ci < SPARK_CURVE_POINTS {
            let cv, ca = st.curve[ci].value(rm);
            if ca { need_anim = true; }
            series.push(cv);
            ci += 1;
        }
    } else if n > 0 {
        var si: i64 = 0;
        while si < n {
            series.push(samples[si].value);
            si += 1;
        }
    }
    if need_anim { ui.request_animation_frame(); }

    let outer_w = min(c.width, max(200.0, ui.viewport_w - 32.0));
    let draw_w = if cb.size.width > 10.0 { cb.size.width } else { outer_w };
    let draw_h = c.height;

    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let sn = series.len;
    if sn == 1 {
        pb.reset();
        pb.add_rounded_rect(draw_w * 0.5 - 2.0, draw_h * 0.5 - 2.0, 4.0, 4.0, 2.0, 2.0);
        pb.fill_into(dl, p.ink);
    } else if sn >= 2 {
        var low_v: f32 = series[0];
        var max_v: f32 = 1.0;
        var si: i64 = 0;
        while si < sn {
            if series[si] < low_v { low_v = series[si]; }
            if series[si] > max_v { max_v = series[si]; }
            si += 1;
        }
        let top_pad: f32 = 5.0;
        let extent = max(1.0, draw_h - 2.0 * top_pad);
        let flat = abs(max_v - low_v) < 0.001;
        let reveal_t = if rm { 1.0 } else { kui_ui::clamp01(ent_t / 0.84) };
        let reveal_frac = in_out(reveal_t);
        let clip_x = draw_w * reveal_frac;

        // Area wash beneath revealed segment
        if clip_x > 2.0 {
            pb.reset();
            let x0: f32 = 2.0;
            let y0: f32 = if flat { draw_h * 0.5 } else { draw_h - top_pad - ((series[0] - low_v) / (max_v - low_v)) * extent };
            pb.move_to(kui_ui::point(x0, draw_h));
            pb.line_to(kui_ui::point(x0, y0));
            var last_x = x0;
            var prev_x = x0;
            var prev_y = y0;
            var idx: i64 = 1;
            while idx < sn {
                let px = 2.0 + (draw_w - 4.0) * idx / (sn - 1);
                let py = if flat { draw_h * 0.5 } else { draw_h - top_pad - ((series[idx] - low_v) / (max_v - low_v)) * extent };
                if px <= clip_x {
                    pb.line_to(kui_ui::point(px, py));
                    last_x = px;
                } else {
                    if prev_x < clip_x && px > prev_x {
                        let frac = (clip_x - prev_x) / (px - prev_x);
                        let cy = prev_y + (py - prev_y) * frac;
                        pb.line_to(kui_ui::point(clip_x, cy));
                        last_x = clip_x;
                    }
                    break;
                }
                prev_x = px;
                prev_y = py;
                idx += 1;
            }
            pb.line_to(kui_ui::point(last_x, draw_h));
            pb.close();
            pb.fill_into(dl, p.success.opacity(0.08));

            // 2px p.success stroke across revealed segment
            pb.reset();
            pb.move_to(kui_ui::point(x0, y0));
            prev_x = x0;
            prev_y = y0;
            idx = 1;
            while idx < sn {
                let px = 2.0 + (draw_w - 4.0) * idx / (sn - 1);
                let py = if flat { draw_h * 0.5 } else { draw_h - top_pad - ((series[idx] - low_v) / (max_v - low_v)) * extent };
                if px <= clip_x {
                    pb.line_to(kui_ui::point(px, py));
                } else {
                    if prev_x < clip_x && px > prev_x {
                        let frac = (clip_x - prev_x) / (px - prev_x);
                        let cy = prev_y + (py - prev_y) * frac;
                        pb.line_to(kui_ui::point(clip_x, cy));
                    }
                    break;
                }
                prev_x = px;
                prev_y = py;
                idx += 1;
            }
            pb.stroke_into(dl, 2.0, p.success, true);
        }

        // Crosshair (1px p.secondary 0.45*alpha full height + 6x6 rounded(3) p.ink dot)
        if cursor_alpha > 0.001 {
            let norm_c = kui_ui::clamp01(cursor_v / max(1, n - 1));
            let pos = norm_c * (sn - 1);
            let pi = min(sn - 1, max(0, floor(pos) as i64));
            let pi1 = min(sn - 1, pi + 1);
            let frac = pos - pi;
            let sv = series[pi] + (series[pi1] - series[pi]) * frac;
            let fx = 2.0 + (draw_w - 4.0) * norm_c;
            let fy = if flat { draw_h * 0.5 } else { draw_h - top_pad - ((sv - low_v) / (max_v - low_v)) * extent };
            pb.reset();
            pb.add_rect(fx - 0.5, 0.0, 1.0, draw_h);
            pb.fill_into(dl, p.secondary.opacity(0.45 * cursor_alpha));
            pb.reset();
            pb.add_rounded_rect(fx - 3.0, fy - 3.0, 6.0, 6.0, 3.0, 3.0);
            pb.fill_into(dl, p.ink.opacity(cursor_alpha));
        }
    }

    let plot_area = kui_ui::div(ui)
        .id_u64(canvas_id)
        .role(kgpui::Role.Figure)
        .aria_label(c.title)
        .tab_index(0)
        .relative()
        .w_full()
        .h(draw_h)
        .overflow_hidden()
        .cursor_pointer()
        .focus_ring(p.secondary)
        .child(
            kui_ui::canvas_el(ui, draw_w, draw_h, dl.vertices)
                .absolute()
                .top(0.0)
                .left(0.0),
        );

    let summary_str: u8[>..] = if n > 0 { format_grouped(samples[n - 1].value) } else { str("") };

    var header_row = kui_ui::div(ui)
        .w_full()
        .min_w_0()
        .flex_row()
        .items_center()
        .justify_between()
        .flex_wrap()
        .gap(8.0)
        .child(
            kui_ui::div(ui)
                .min_w_0()
                .flex_col()
                .child(
                    kui_ui::text_el(ui, c.title)
                        .text_size(15.0)
                        .line_height(20.0)
                        .font_semibold()
                        .text_color(p.ink),
                )
                .when(c.has_header && summary_str.len > 0) {
                    it.child(
                        kui_ui::text_el(ui, summary_str)
                            .text_size(12.0)
                            .line_height(17.0)
                            .text_color(p.secondary),
                    )
                },
        );

    if !c.has_header && summary_str.len > 0 {
        var right_summary = kui_ui::div(ui)
            .flex_row()
            .items_center()
            .gap(8.0)
            .child(
                kui_ui::text_el(ui, summary_str)
                    .text_size(15.0)
                    .line_height(20.0)
                    .font_semibold()
                    .text_color(p.ink)
                    .whitespace_nowrap(),
            );
        if c.has_delta {
            let tone = if c.delta >= 0.0 { p.success } else { p.danger };
            right_summary = right_summary.child(
                kui_ui::div(ui)
                    .flex_none()
                    .px_pad(7.0)
                    .py_pad(2.0)
                    .rounded_full()
                    .bg(tone.opacity(0.12))
                    .child(
                        kui_ui::text_el(ui, format_delta(c.delta))
                            .text_size(12.0)
                            .line_height(16.0)
                            .font_medium()
                            .text_color(tone)
                            .whitespace_nowrap(),
                    ),
            );
        }
        header_row = header_row.child(right_summary);
    }

    // Plot column WITHOUT bordered card (exact plot.rs:624-626)
    var plot_col = kui_ui::div(ui)
        .w(outer_w)
        .max_w(c.width)
        .min_w_0()
        .flex_col()
        .gap(8.0)
        .child(header_row)
        .child(plot_area);

    // First & last sample labels footer
    if n > 0 {
        plot_col = plot_col.child(
            kui_ui::div(ui)
                .w_full()
                .min_w_0()
                .flex_row()
                .items_center()
                .justify_between()
                .child(
                    kui_ui::text_el(ui, samples[0].label)
                        .text_size(12.0)
                        .line_height(17.0)
                        .text_color(p.secondary)
                        .whitespace_nowrap(),
                )
                .child(
                    kui_ui::text_el(ui, samples[n - 1].label)
                        .text_size(12.0)
                        .line_height(17.0)
                        .text_color(p.secondary)
                        .whitespace_nowrap(),
                ),
        );
    }

    // plot-status row (Role.Status)
    if next_active >= 0 && next_active < n {
        let sp = samples[next_active];
        plot_col = plot_col.child(
            kui_ui::div(ui)
                .id_u64(kui_ui::eid_child(base, "plot-status"))
                .role(kgpui::Role.Status)
                .child(
                    kui_ui::text_el(ui, str(sp.label, "   ", format_grouped(sp.value)))
                        .text_size(12.0)
                        .line_height(17.0)
                        .text_color(p.secondary),
                ),
        );
    } else if n == 0 {
        plot_col = plot_col.child(
            kui_ui::text_el(ui, kui::tr(ui, "No data", "暂无数据"))
                .text_size(12.0)
                .line_height(17.0)
                .text_color(p.secondary),
        );
    } else {
        plot_col = plot_col.child(
            kui_ui::text_el(ui, " ")
                .text_size(12.0)
                .line_height(17.0)
                .text_color(p.secondary),
        );
    }

    if range_labels.len == 0 {
        return plot_col, next_range;
    }

    // Demo toolbar below sparkline (exact insights.rs:264-320)
    var bar = kui_ui::div(ui)
        .role(kgpui::Role.RadioGroup)
        .flex_none()
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_center()
        .gap(4.0)
        .p(3.0)
        .rounded(r)
        .bg(p.tray);
    var bi: i64 = 0;
    while bi < range_labels.len {
        let rid = kui_ui::eid_index(kui_ui::eid_child(base, "rng"), bi);
        let act = bi == next_range;
        bar = bar.child(
            kui_ui::div(ui)
                .id_u64(rid)
                .role(kgpui::Role.RadioButton)
                .aria_label(range_labels[bi])
                .checked(act)
                .tab_index(if act { 0 } else { -1 })
                .flex_none()
                .h(34.0)
                .px_pad(12.0)
                .rounded(r)
                .bg(if act { p.panel } else { kgpui::transparent_black() })
                .hover_bg(if act { p.panel } else { p.hover })
                .flex_row()
                .items_center()
                .justify_center()
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(
                    kui_ui::text_el(ui, range_labels[bi])
                        .text_size(13.0)
                        .line_height(18.2)
                        .font_medium()
                        .text_color(p.ink)
                        .whitespace_nowrap(),
                ),
        );
        bi += 1;
    }

    let root = kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .gap(12.0)
        .child(plot_col)
        .child(bar);

    return root, next_range;
}

fn render(c: Sparkline, ui: kui_ui::Ui&, samples: const kui::Sample[:]) -> kui_ui::El {
    let empty: (const u8[:])[0] = [];
    let el, _ = render_sparkline(c, ui, samples, empty, 0);
    el
}

fn inspected_index(c: const Sparkline&, ui: const kui_ui::Ui&) -> i64 {
    let base = kui_ui::eid_hash(c.id_str);
    let anim_key = kui_ui::eid_index(base, ui.kg_session_id);
    let st = g_spark_anim.get(anim_key);
    if st != null { return st.active; }
    -1
}

let DAY_LABELS_EN: (const u8[:])[90] = [
    "Day 1", "Day 2", "Day 3", "Day 4", "Day 5", "Day 6", "Day 7", "Day 8", "Day 9", "Day 10",
    "Day 11", "Day 12", "Day 13", "Day 14", "Day 15", "Day 16", "Day 17", "Day 18", "Day 19", "Day 20",
    "Day 21", "Day 22", "Day 23", "Day 24", "Day 25", "Day 26", "Day 27", "Day 28", "Day 29", "Day 30",
    "Day 31", "Day 32", "Day 33", "Day 34", "Day 35", "Day 36", "Day 37", "Day 38", "Day 39", "Day 40",
    "Day 41", "Day 42", "Day 43", "Day 44", "Day 45", "Day 46", "Day 47", "Day 48", "Day 49", "Day 50",
    "Day 51", "Day 52", "Day 53", "Day 54", "Day 55", "Day 56", "Day 57", "Day 58", "Day 59", "Day 60",
    "Day 61", "Day 62", "Day 63", "Day 64", "Day 65", "Day 66", "Day 67", "Day 68", "Day 69", "Day 70",
    "Day 71", "Day 72", "Day 73", "Day 74", "Day 75", "Day 76", "Day 77", "Day 78", "Day 79", "Day 80",
    "Day 81", "Day 82", "Day 83", "Day 84", "Day 85", "Day 86", "Day 87", "Day 88", "Day 89", "Day 90",
];

let DAY_LABELS_ZH: (const u8[:])[90] = [
    "日 1", "日 2", "日 3", "日 4", "日 5", "日 6", "日 7", "日 8", "日 9", "日 10",
    "日 11", "日 12", "日 13", "日 14", "日 15", "日 16", "日 17", "日 18", "日 19", "日 20",
    "日 21", "日 22", "日 23", "日 24", "日 25", "日 26", "日 27", "日 28", "日 29", "日 30",
    "日 31", "日 32", "日 33", "日 34", "日 35", "日 36", "日 37", "日 38", "日 39", "日 40",
    "日 41", "日 42", "日 43", "日 44", "日 45", "日 46", "日 47", "日 48", "日 49", "日 50",
    "日 51", "日 52", "日 53", "日 54", "日 55", "日 56", "日 57", "日 58", "日 59", "日 60",
    "日 61", "日 62", "日 63", "日 64", "日 65", "日 66", "日 67", "日 68", "日 69", "日 70",
    "日 71", "日 72", "日 73", "日 74", "日 75", "日 76", "日 77", "日 78", "日 79", "日 80",
    "日 81", "日 82", "日 83", "日 84", "日 85", "日 86", "日 87", "日 88", "日 89", "日 90",
];

fn build_demo_samples(ui: const kui_ui::Ui&, period: i64) -> kui::Sample[>..], u8[>..] {
    var out: kui::Sample[>..] = [];
    var label_buf: u8[>..] = [];
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    if period == 0 {
        let vals: f32[7] = [1841.0, 2138.0, 2095.0, 2320.0, 2267.0, 2161.0, 2486.0];
        var i: i64 = 0;
        while i < 7 {
            let lbl = if zh { DAY_LABELS_ZH[i] } else { DAY_LABELS_EN[i] };
            out.push(kui::sample_new(lbl, vals[i]));
            i += 1;
        }
        return out, label_buf;
    }
    let count: i64 = if period == 1 { 30 } else { 90 };
    let base: f32 = if period == 1 { 2140.0 } else { 2060.0 };
    let step: f32 = if period == 1 { 18.5 } else { 11.2 };
    let swing: f32 = 135.0;
    var i: i64 = 0;
    while i < count {
        let value = base + (i % 7) * 22.0 + sin((i as f32) * 1.83) * swing + i * step;
        let lbl = if zh { DAY_LABELS_ZH[i] } else { DAY_LABELS_EN[i] };
        out.push(kui::sample_new(lbl, value));
        i += 1;
    }
    return out, label_buf;
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("demo:sparkline");
    var period: i64 = 0;
    {
        let sr .= ui.state_of(sid);
        if sr.initialized {
            period = max(0, min(2, sr.int_val));
        }
    }
    period = resolve_range_input(ui, kui_ui::eid_hash("sparkline-demo"), 3, period);
    let deltas: f32[3] = [7.2, 14.8, 26.4];
    let labels: (const u8[:])[3] = ["1W", "1M", "1Y"];
    let samples, _ = build_demo_samples(ui, period);
    let sp = new("sparkline-demo", kui::tr(ui, "Daily active users", "每日活跃用户"))
        .with_delta(deltas[period]);
    let el, next_p = render_sparkline(sp, ui, samples, labels, period, false);
    {
        let sr .= ui.state_of(sid);
        sr.initialized = true;
        sr.int_val = next_p;
    }
    el
}
