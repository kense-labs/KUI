// LineChart — Smooth monotone cubic Hermite line chart with comparison toggle, dual-curve morphing, right Y-axis, and keyboard inspection.
// Source-to-source pure-K port of KUI registry/src/components/line_chart.rs, primitives/plot.rs, & family_story/insights.rs.

namespace kui_line_chart;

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
import primitives.form_dates;

let LINE_CURVE_POINTS: i64 = 241;

// Exact upstream SIGNUPS (current, comparison) datasets from chart_data.rs.
let SIGNUPS_7_CUR: f32[7] = [268.0, 262.0, 260.0, 268.0, 154.0, 176.0, 248.0];
let SIGNUPS_7_CMP: f32[7] = [211.0, 230.0, 226.0, 232.0, 143.0, 147.0, 183.0];

let SIGNUPS_30_CUR: f32[30] = [
    128.0, 198.0, 192.0, 211.0, 206.0, 199.0, 130.0, 159.0, 254.0, 262.0,
    247.0, 260.0, 253.0, 169.0, 158.0, 231.0, 239.0, 437.0, 338.0, 240.0,
    139.0, 134.0, 250.0, 268.0, 262.0, 260.0, 268.0, 154.0, 176.0, 248.0,
];
let SIGNUPS_30_CMP: f32[30] = [
    121.0, 202.0, 198.0, 190.0, 182.0, 172.0, 121.0, 134.0, 218.0, 217.0,
    226.0, 223.0, 231.0, 146.0, 121.0, 184.0, 203.0, 200.0, 181.0, 187.0,
    118.0, 148.0, 235.0, 211.0, 230.0, 226.0, 232.0, 143.0, 147.0, 183.0,
];

let SIGNUPS_90_CUR: f32[90] = [
    184.0, 170.0, 168.0, 107.0, 105.0, 162.0, 168.0, 163.0, 205.0, 215.0,
    120.0, 123.0, 216.0, 200.0, 214.0, 171.0, 166.0, 106.0, 113.0, 179.0,
    178.0, 181.0, 177.0, 221.0, 127.0, 128.0, 204.0, 231.0, 208.0, 212.0,
    179.0, 114.0, 113.0, 191.0, 205.0, 190.0, 196.0, 205.0, 134.0, 138.0,
    218.0, 219.0, 233.0, 226.0, 244.0, 128.0, 118.0, 199.0, 217.0, 206.0,
    213.0, 203.0, 158.0, 160.0, 244.0, 231.0, 240.0, 236.0, 252.0, 163.0,
    128.0, 198.0, 192.0, 211.0, 206.0, 199.0, 130.0, 159.0, 254.0, 262.0,
    247.0, 260.0, 253.0, 169.0, 158.0, 231.0, 239.0, 437.0, 338.0, 240.0,
    139.0, 134.0, 250.0, 268.0, 262.0, 260.0, 268.0, 154.0, 176.0, 248.0,
];
let SIGNUPS_90_CMP: f32[90] = [
    179.0, 166.0, 161.0, 109.0, 109.0, 180.0, 168.0, 184.0, 207.0, 205.0,
    123.0, 119.0, 205.0, 202.0, 212.0, 171.0, 180.0, 113.0, 112.0, 179.0,
    178.0, 171.0, 189.0, 216.0, 123.0, 135.0, 209.0, 205.0, 220.0, 170.0,
    165.0, 107.0, 111.0, 169.0, 177.0, 183.0, 184.0, 217.0, 131.0, 134.0,
    197.0, 209.0, 219.0, 222.0, 196.0, 117.0, 119.0, 167.0, 195.0, 174.0,
    189.0, 190.0, 136.0, 135.0, 201.0, 224.0, 208.0, 204.0, 203.0, 121.0,
    121.0, 202.0, 198.0, 190.0, 182.0, 172.0, 121.0, 134.0, 218.0, 217.0,
    226.0, 223.0, 231.0, 146.0, 121.0, 184.0, 203.0, 200.0, 181.0, 187.0,
    118.0, 148.0, 235.0, 211.0, 230.0, 226.0, 232.0, 143.0, 147.0, 183.0,
];

struct LineChart {
    id_str: const u8[:],
    title: const u8[:],
    comparison_note: const u8[:] = "",
    show_comparison: bool = true,
    width: f32 = 496.0,
    height: f32 = 158.0,
}

struct LineAnimState {
    initialized: bool = false,
    entrance: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    cursor: kui_ui::Slide = kui_ui::Slide {},
    cursor_alpha: kui_ui::Slide = kui_ui::Slide {},
    comparison_alpha: kui_ui::Slide = kui_ui::Slide {},
    total: kui_ui::Slide = kui_ui::Slide {},
    active: i64 = -1,
    last_sig: u64 = 0,
    curve_len: i64 = 0,
    has_cmp_curve: bool = false,
    curve_main: kui_ui::Slide[241] = [kui_ui::Slide {}; 241],
    curve_cmp: kui_ui::Slide[241] = [kui_ui::Slide {}; 241],
}

var g_line_anim: dictionary<u64, LineAnimState> = dictionary<u64, LineAnimState> {};

fn new(id: const u8[:], title: const u8[:]) -> LineChart {
    LineChart { id_str: id, title: title, comparison_note: "", show_comparison: true, width: 496.0, height: 158.0 }
}

fn with_comparison_note(c: LineChart, note: const u8[:]) -> LineChart {
    LineChart { comparison_note: note, ..c }
}

fn set_comparison_note(c: LineChart&, note: const u8[:]) {
    c.comparison_note = note;
}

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

fn date_sub_days(d_in: kui::CivilDate, days_back: i32) -> kui::CivilDate {
    var d = d_in;
    var rem = days_back;
    while rem > 0 {
        if d.day > 1 {
            d.day -= 1;
        } else if d.month > 1 {
            d.month -= 1;
            d.day = kui::days_in_month(d.year, d.month);
        } else {
            d.year -= 1;
            d.month = 12;
            d.day = 31;
        }
        rem -= 1;
    }
    d
}

fn month_abbr(m: i32) -> const u8[:] {
    match m {
        1 => "Jan", 2 => "Feb", 3 => "Mar", 4 => "Apr",
        5 => "May", 6 => "Jun", 7 => "Jul", 8 => "Aug",
        9 => "Sep", 10 => "Oct", 11 => "Nov", _ => "Dec",
    }
}

fn format_date_label(ui: const kui_ui::Ui&, d: kui::CivilDate) -> u8[>..] {
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    if zh {
        return str(d.month, "月", d.day, "日");
    }
    str(month_abbr(d.month), " ", d.day)
}

fn format_grouped(v: f32) -> u8[>..] {
    var out: u8[>..] = [];
    let rounded: i64 = if is_finite(v) { round(v) as i64 } else { 0 };
    if rounded < 0 { out.push('-'); }
    let mag: i64 = if rounded < 0 { -rounded } else { rounded };
    let digits = str(mag);
    var i: i64 = 0;
    while i < digits.len {
        if i > 0 && ((digits.len - i) % 3) == 0 { out.push(','); }
        out.push(digits[i]);
        i += 1;
    }
    out
}

fn format_pct_delta(pct: f32) -> u8[>..] {
    let d10 = round(abs(pct) * 10.0) as i64;
    var out: u8[>..] = [];
    if pct >= 0.0 { out.push('+'); } else { out.push('-'); }
    format(out, d10 / 10, ".", d10 % 10, "%");
    out
}

fn samples_sig(samples: const kui::Sample[:]) -> u64 {
    var h: u64 = 14695981039346656037;
    h ^= samples.len as u64;
    h *= 1099511628211;
    var i: i64 = 0;
    while i < samples.len {
        let q = round(samples[i].value * 100.0) as i64;
        h ^= q as u64;
        h *= 1099511628211;
        if samples[i].has_comparison {
            let qc = round(samples[i].comparison * 100.0) as i64;
            h ^= (qc as u64) ^ 0x9e3779b97f4a7c15;
            h *= 1099511628211;
        }
        i += 1;
    }
    h
}

fn sync_line_curve(st: LineAnimState&, samples: const kui::Sample[:], first: bool, rm: bool) {
    if samples.len == 0 {
        st.curve_len = 0;
        st.has_cmp_curve = false;
        return;
    }
    var vals: f32[>..] = [];
    var cmps: f32[>..] = [];
    var all_cmp = true;
    var si: i64 = 0;
    while si < samples.len {
        vals.push(samples[si].value);
        if samples[si].has_comparison {
            cmps.push(samples[si].comparison);
        } else {
            all_cmp = false;
        }
        si += 1;
    }
    var i: i64 = 0;
    while i < LINE_CURVE_POINTS {
        let at = (i as f32) / (LINE_CURVE_POINTS - 1);
        let target = kui::smooth_at(vals, at);
        if first || st.curve_len == 0 {
            st.curve_main[i] = kui_ui::slide_new(target);
        } else {
            st.curve_main[i].duration(target, 0.40, rm);
        }
        if all_cmp {
            let ctarget = kui::smooth_at(cmps, at);
            if first || !st.has_cmp_curve || st.curve_len == 0 {
                st.curve_cmp[i] = kui_ui::slide_new(ctarget);
            } else {
                st.curve_cmp[i].duration(ctarget, 0.40, rm);
            }
        }
        i += 1;
    }
    st.curve_len = LINE_CURVE_POINTS;
    st.has_cmp_curve = all_cmp;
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

fn build_range_bar(
    ui: kui_ui::Ui&,
    base: u64,
    range_labels: const (const u8[:])[:],
    selected_range: i64,
    rm: bool,
    handle_input: bool = true,
) -> kui_ui::El, i64 {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rcount = range_labels.len;
    let next_range = if handle_input {
        resolve_range_input(ui, base, rcount, selected_range)
    } else if rcount > 0 {
        max(0, min(rcount - 1, selected_range))
    } else {
        0
    };
    var ri: i64 = 0;

    var widths: f32[>..] = [];
    var target_x: f32 = 0.0;
    ri = 0;
    while ri < rcount {
        let w_i = max(34.0, ceil(kui::label_advance(range_labels[ri], 12.0) + 20.0));
        if ri < next_range { target_x += w_i; }
        widths.push(w_i);
        ri += 1;
    }
    let target_w: f32 = if next_range >= 0 && next_range < widths.len { widths[next_range] } else { 34.0 };

    let bar_id = kui_ui::eid_child(base, "range-filter");
    var slide_x = target_x;
    var slide_w = target_w;
    var bar_anim = false;
    {
        let bs .= ui.state_of(bar_id);
        if !bs.initialized {
            bs.initialized = true;
            bs.primary_slide = kui_ui::slide_new(target_x);
            bs.secondary_slide = kui_ui::slide_new(target_w);
        }
        bs.primary_slide.duration(target_x, 0.26, rm);
        bs.secondary_slide.duration(target_w, 0.26, rm);
        let xv, xa = bs.primary_slide.value(rm);
        let wv, wa = bs.secondary_slide.value(rm);
        slide_x = xv;
        slide_w = max(0.0, wv);
        bar_anim = xa || wa;
    }
    if bar_anim { ui.request_animation_frame(); }

    var bar = kui_ui::div(ui)
        .id_u64(bar_id)
        .role(kgpui::Role.RadioGroup)
        .flex_none()
        .relative()
        .rounded(r)
        .p(3.0)
        .bg(p.tray)
        .flex_row()
        .items_center()
        .child(
            kui_ui::div(ui)
                .absolute()
                .top(3.0)
                .left(3.0 + slide_x)
                .w(slide_w)
                .h(28.0)
                .rounded(r)
                .bg(p.panel),
        );

    ri = 0;
    while ri < rcount {
        let rid = kui_ui::eid_index(kui_ui::eid_child(base, "rng"), ri);
        let act = ri == next_range;
        bar = bar.child(
            kui_ui::div(ui)
                .id_u64(rid)
                .role(kgpui::Role.RadioButton)
                .aria_label(range_labels[ri])
                .checked(act)
                .tab_index(if act { 0 } else { -1 })
                .flex_none()
                .w(widths[ri])
                .h(28.0)
                .rounded(5.0)
                .flex_row()
                .items_center()
                .justify_center()
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(
                    kui_ui::text_el(ui, range_labels[ri])
                        .text_size(12.0)
                        .font_medium()
                        .text_color(p.ink)
                        .whitespace_nowrap(),
                ),
        );
        ri += 1;
    }
    return bar, next_range;
}

fn render_samples(
    c: LineChart&,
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
    let cmp_toggle_id = kui_ui::eid_child(base, "chart-comparison");
    let anim_key = kui_ui::eid_index(base, ui.kg_session_id);

    var next_range = selected_range;
    var has_bar = false;
    var range_bar = kui_ui::div(ui);
    if range_labels.len > 0 {
        let rb, nr = build_range_bar(ui, base, range_labels, selected_range, rm, handle_range_input);
        range_bar = rb;
        next_range = nr;
        has_bar = true;
    }

    if ui.was_clicked(cmp_toggle_id) {
        c.show_comparison = !c.show_comparison;
    }

    let n = samples.len;
    var sum_cur: f32 = 0.0;
    var sum_cmp: f32 = 0.0;
    var any_cmp = false;
    var si: i64 = 0;
    while si < n {
        sum_cur += samples[si].value;
        if samples[si].has_comparison {
            any_cmp = true;
            sum_cmp += samples[si].comparison;
        }
        si += 1;
    }

    let sig = samples_sig(samples);
    let st .= g_line_anim.get_or_insert(anim_key, LineAnimState { .. });
    if !st.initialized {
        st.initialized = true;
        st.entrance = kui_ui::phase_clock_new();
        st.entrance.restart(rm);
        st.cursor = kui_ui::slide_snappy(0.0);
        st.cursor_alpha = kui_ui::slide_snappy(0.0);
        st.comparison_alpha = kui_ui::slide_new(if c.show_comparison { 1.0 } else { 0.0 });
        st.total = kui_ui::slide_new(sum_cur);
        st.active = -1;
        st.last_sig = sig;
        sync_line_curve(st, samples, true, rm);
    } else if st.last_sig != sig {
        st.last_sig = sig;
        st.total.duration(sum_cur, 0.40, rm);
        sync_line_curve(st, samples, false, rm);
        st.active = -1;
        st.cursor_alpha.duration(0.0, 0.16, rm);
    }
    st.comparison_alpha.duration(if c.show_comparison { 1.0 } else { 0.0 }, 0.24, rm);

    var next_active = st.active;
    let cb = ui.bounds_of(canvas_id);
    let plot_hovered = ui.is_hovered(canvas_id);
    let plot_clicked = ui.was_clicked_pointer(canvas_id);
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

    if next_active != st.active {
        if next_active >= 0 {
            if st.active < 0 {
                st.cursor.reset(next_active);
            } else {
                st.cursor.duration(next_active, 0.26, rm);
            }
        }
        st.cursor_alpha.duration(if next_active >= 0 { 1.0 } else { 0.0 }, 0.16, rm);
        st.active = next_active;
    }

    let ent_t, ent_act = st.entrance.time(0.84, rm);
    let cursor_v, cur_act = st.cursor.value(rm);
    let alpha_v, alp_act = st.cursor_alpha.value(rm);
    let cmp_alpha_v, cmp_act = st.comparison_alpha.value(rm);
    let total_v, tot_act = st.total.value(rm);
    let cursor_alpha = kui_ui::clamp01(alpha_v);
    let cmp_alpha = kui_ui::clamp01(cmp_alpha_v);
    var need_anim = ent_act || cur_act || alp_act || cmp_act || tot_act;

    var main_pts: f32[>..] = [];
    var cmp_pts: f32[>..] = [];
    let draw_cmp_series = cmp_alpha > 0.001 && any_cmp;
    if n >= 2 && st.curve_len == LINE_CURVE_POINTS {
        var ci: i64 = 0;
        while ci < LINE_CURVE_POINTS {
            let mv, ma = st.curve_main[ci].value(rm);
            if ma { need_anim = true; }
            main_pts.push(mv);
            if st.has_cmp_curve {
                let cv, ca = st.curve_cmp[ci].value(rm);
                if ca { need_anim = true; }
                cmp_pts.push(cv);
            }
            ci += 1;
        }
    } else if n > 0 {
        si = 0;
        while si < n {
            main_pts.push(samples[si].value);
            if samples[si].has_comparison { cmp_pts.push(samples[si].comparison); }
            si += 1;
        }
    }
    if need_anim { ui.request_animation_frame(); }

    // Axis max excludes comparison when toggled off (exact plot.rs:790-800)
    var axis_max: f32 = 1.0;
    si = 0;
    while si < n {
        if samples[si].value > axis_max { axis_max = samples[si].value; }
        if c.show_comparison && samples[si].has_comparison && samples[si].comparison > axis_max {
            axis_max = samples[si].comparison;
        }
        si += 1;
    }

    var draw_max: f32 = 1.0;
    var mi: i64 = 0;
    while mi < main_pts.len {
        if main_pts[mi] > draw_max { draw_max = main_pts[mi]; }
        if draw_cmp_series && mi < cmp_pts.len && cmp_pts[mi] > draw_max {
            draw_max = cmp_pts[mi];
        }
        mi += 1;
    }

    let card_w = min(c.width, max(240.0, ui.viewport_w - 32.0));
    let est_canvas_w = max(140.0, card_w - 68.0);
    let draw_w = if cb.size.width > 10.0 { cb.size.width } else { est_canvas_w };
    let draw_h = c.height;

    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let sn = main_pts.len;
    if sn > 0 {
        let top_pad: f32 = 5.0;
        let extent = max(1.0, draw_h - 2.0 * top_pad);
        var g: i64 = 0;
        while g < 4 {
            let gy = top_pad + g * extent / 3.0;
            pb.reset();
            pb.add_rect(0.0, gy, draw_w, 1.0);
            pb.fill_into(dl, p.line.opacity(0.65));
            g += 1;
        }

        if sn == 1 {
            pb.reset();
            pb.add_rounded_rect(draw_w * 0.5 - 2.0, draw_h * 0.5 - 2.0, 4.0, 4.0, 2.0, 2.0);
            pb.fill_into(dl, p.ink);
        } else {
            let reveal_t = if rm { 1.0 } else { kui_ui::clamp01(ent_t / 0.84) };
            let clip_x = draw_w * in_out(reveal_t);

            if clip_x > 2.0 {
                // Primary area fill (p.ink.opacity(0.09))
                pb.reset();
                let x0: f32 = 2.0;
                let y0 = draw_h - top_pad - (main_pts[0] / draw_max) * extent;
                pb.move_to(kui_ui::point(x0, draw_h));
                pb.line_to(kui_ui::point(x0, y0));
                var last_x = x0;
                var prev_x = x0;
                var prev_y = y0;
                var idx: i64 = 1;
                while idx < sn {
                    let px = 2.0 + (draw_w - 4.0) * idx / (sn - 1);
                    let py = draw_h - top_pad - (main_pts[idx] / draw_max) * extent;
                    if px <= clip_x {
                        pb.line_to(kui_ui::point(px, py));
                        last_x = px;
                    } else {
                        if prev_x < clip_x && px > prev_x {
                            let frac = (clip_x - prev_x) / (px - prev_x);
                            pb.line_to(kui_ui::point(clip_x, prev_y + (py - prev_y) * frac));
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
                pb.fill_into(dl, p.ink.opacity(0.09));

                // Comparison stroke (1.5px p.faint.opacity(cmp_alpha))
                if draw_cmp_series && cmp_pts.len == sn {
                    pb.reset();
                    let cy0 = draw_h - top_pad - (cmp_pts[0] / draw_max) * extent;
                    pb.move_to(kui_ui::point(x0, cy0));
                    prev_x = x0;
                    prev_y = cy0;
                    idx = 1;
                    while idx < sn {
                        let px = 2.0 + (draw_w - 4.0) * idx / (sn - 1);
                        let py = draw_h - top_pad - (cmp_pts[idx] / draw_max) * extent;
                        if px <= clip_x {
                            pb.line_to(kui_ui::point(px, py));
                        } else {
                            if prev_x < clip_x && px > prev_x {
                                let frac = (clip_x - prev_x) / (px - prev_x);
                                pb.line_to(kui_ui::point(clip_x, prev_y + (py - prev_y) * frac));
                            }
                            break;
                        }
                        prev_x = px;
                        prev_y = py;
                        idx += 1;
                    }
                    pb.stroke_into(dl, 1.5, p.faint.opacity(cmp_alpha), true);
                }

                // Primary stroke (2.0px p.ink)
                pb.reset();
                pb.move_to(kui_ui::point(x0, y0));
                prev_x = x0;
                prev_y = y0;
                idx = 1;
                while idx < sn {
                    let px = 2.0 + (draw_w - 4.0) * idx / (sn - 1);
                    let py = draw_h - top_pad - (main_pts[idx] / draw_max) * extent;
                    if px <= clip_x {
                        pb.line_to(kui_ui::point(px, py));
                    } else {
                        if prev_x < clip_x && px > prev_x {
                            let frac = (clip_x - prev_x) / (px - prev_x);
                            pb.line_to(kui_ui::point(clip_x, prev_y + (py - prev_y) * frac));
                        }
                        break;
                    }
                    prev_x = px;
                    prev_y = py;
                    idx += 1;
                }
                pb.stroke_into(dl, 2.0, p.ink, true);
            }

            // Crosshair (1px p.secondary.opacity(0.45*alpha) + 6x6 rounded(3) p.ink dot)
            if cursor_alpha > 0.001 {
                let norm_c = kui_ui::clamp01(cursor_v / max(1, n - 1));
                let pos = norm_c * (sn - 1);
                let pi = min(sn - 1, max(0, floor(pos) as i64));
                let pi1 = min(sn - 1, pi + 1);
                let frac = pos - pi;
                let sv = main_pts[pi] + (main_pts[pi1] - main_pts[pi]) * frac;
                let fx = 2.0 + (draw_w - 4.0) * norm_c;
                let fy = draw_h - top_pad - (sv / draw_max) * extent;
                pb.reset();
                pb.add_rect(fx - 0.5, 0.0, 1.0, draw_h);
                pb.fill_into(dl, p.secondary.opacity(0.45 * cursor_alpha));
                pb.reset();
                pb.add_rounded_rect(fx - 3.0, fy - 3.0, 6.0, 6.0, 3.0, 3.0);
                pb.fill_into(dl, p.ink.opacity(cursor_alpha));
            }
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

    // Right Y-axis (exact plot.rs:807-811)
    var y_col = kui_ui::div(ui)
        .flex_none()
        .h(draw_h)
        .flex_col()
        .justify_between();
    var yi: i64 = 3;
    while yi >= 0 {
        y_col = y_col.child(
            kui_ui::text_el(ui, format_grouped(axis_max * yi / 3.0))
                .text_size(10.0)
                .line_height(14.0)
                .text_color(p.secondary)
                .whitespace_nowrap(),
        );
        yi -= 1;
    }

    var header = kui_ui::div(ui)
        .w_full()
        .min_w_0()
        .flex_row()
        .items_center()
        .justify_between()
        .flex_wrap()
        .gap(8.0)
        .child(
            kui_ui::text_el(ui, c.title)
                .text_size(15.0)
                .line_height(20.0)
                .font_semibold()
                .text_color(p.ink),
        );
    if has_bar {
        header = header.child(range_bar);
    }

    // KPI block: "Total" / "合计" + 27px medium number + delta pill + comparison_note (exact plot.rs:675-710)
    var kpi_row = kui_ui::div(ui)
        .w_full()
        .min_w_0()
        .flex_row()
        .flex_wrap()
        .gap(8.0)
        .child(
            kui_ui::text_el(ui, format_grouped(total_v))
                .text_size(27.0)
                .line_height(34.0)
                .font_medium()
                .text_color(p.ink)
                .whitespace_nowrap(),
        );
    ui.nodes[kpi_row.idx].style.align_items = kui_ui::Align.Baseline;
    if sum_cmp > 0.0 {
        let pct = ((sum_cur - sum_cmp) / sum_cmp) * 100.0;
        let tone = if pct >= 0.0 { p.success } else { p.danger };
        var delta_group = kui_ui::div(ui)
            .flex_row()
            .items_center()
            .gap(6.0)
            .child(
                kui_ui::div(ui)
                    .flex_none()
                    .px_pad(7.0)
                    .py_pad(2.0)
                    .rounded_full()
                    .bg(tone.opacity(0.12))
                    .child(
                        kui_ui::text_el(ui, format_pct_delta(pct))
                            .text_size(12.0)
                            .line_height(16.0)
                            .font_medium()
                            .text_color(tone)
                            .whitespace_nowrap(),
                    ),
            );
        if c.comparison_note.len > 0 {
            delta_group = delta_group.child(
                kui_ui::text_el(ui, c.comparison_note)
                    .text_size(12.0)
                    .line_height(17.0)
                    .text_color(p.secondary)
                    .whitespace_nowrap(),
            );
        }
        kpi_row = kpi_row.child(delta_group);
    }

    let kpi = kui_ui::div(ui)
        .w_full()
        .min_w_0()
        .flex_col()
        .gap(2.0)
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "Total", "合计"))
                .text_size(12.0)
                .line_height(17.0)
                .text_color(p.secondary),
        )
        .child(kpi_row);

    var card = kui_ui::div(ui)
        .w(card_w)
        .max_w(c.width)
        .min_w_0()
        .p(16.0)
        .rounded(r)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(12.0)
        .child(header)
        .child(kpi);

    // Separate comparison toggle row above chart (exact plot.rs:733-757)
    if any_cmp {
        let prev_lbl = kui::tr(ui, "Previous period", "上期");
        card = card.child(
            kui_ui::div(ui)
                .w_full()
                .min_w_0()
                .flex_row()
                .items_center()
                .gap(8.0)
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "This period", "本期"))
                        .text_size(12.0)
                        .line_height(17.0)
                        .text_color(p.secondary)
                        .whitespace_nowrap(),
                )
                .child(
                    kui_ui::div(ui)
                        .id_u64(cmp_toggle_id)
                        .role(kgpui::Role.Button)
                        .aria_label(prev_lbl)
                        .tab_index(0)
                        .flex_none()
                        .h(34.0)
                        .px_pad(12.0)
                        .rounded(r)
                        .bg(p.panel)
                        .hover_bg(p.hover)
                        .border_1()
                        .border_color(p.line)
                        .opacity(if c.show_comparison { 1.0 } else { 0.48 })
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .cursor_pointer()
                        .focus_ring(p.focus)
                        .child(
                            kui_ui::text_el(ui, prev_lbl)
                                .text_size(14.0)
                                .line_height(19.6)
                                .font_medium()
                                .text_color(p.ink)
                                .whitespace_nowrap(),
                        ),
                ),
        );
    }

    card = card.child(
        kui_ui::div(ui)
            .w_full()
            .min_w_0()
            .flex_row()
            .items_center()
            .gap(4.0)
            .child(kui_ui::div(ui).flex_1().min_w_0().child(plot_area))
            .child(y_col),
    );

    // X-axis first & last labels (exact plot.rs:870-877)
    if n > 0 {
        card = card.child(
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

    // Bottom plot-status row (exact plot.rs:878-912)
    if next_active >= 0 && next_active < n {
        let sp = samples[next_active];
        let status_txt: u8[>..] = if sp.has_comparison && c.show_comparison {
            str(sp.label, "   ", format_grouped(sp.value), "  /  ", format_grouped(sp.comparison))
        } else {
            str(sp.label, "   ", format_grouped(sp.value))
        };
        card = card.child(
            kui_ui::div(ui)
                .id_u64(kui_ui::eid_child(base, "plot-status"))
                .role(kgpui::Role.Status)
                .child(
                    kui_ui::text_el(ui, status_txt)
                        .text_size(12.0)
                        .line_height(17.0)
                        .text_color(p.secondary),
                ),
        );
    } else if n == 0 {
        card = card.child(
            kui_ui::text_el(ui, kui::tr(ui, "No data", "暂无数据"))
                .text_size(12.0)
                .line_height(17.0)
                .text_color(p.secondary),
        );
    } else {
        card = card.child(
            kui_ui::text_el(ui, " ")
                .text_size(12.0)
                .line_height(17.0)
                .text_color(p.secondary),
        );
    }

    return card, next_range;
}

fn render_comparison_line(
    c: LineChart&,
    ui: kui_ui::Ui&,
    cur_vals: const f32[:],
    cmp_vals: const f32[:],
    range_labels: const (const u8[:])[:],
    selected_range: i64,
) -> kui_ui::El, i64 {
    var label_arena: u8[>..] = [];
    var starts: i64[>..] = [];
    var ends: i64[>..] = [];
    var i: i64 = 0;
    while i < cur_vals.len {
        let s_off = label_arena.len;
        let lbl = str("#", i + 1);
        label_arena.append(lbl);
        starts.push(s_off);
        ends.push(label_arena.len);
        i += 1;
    }
    var samples: kui::Sample[>..] = [];
    i = 0;
    while i < cur_vals.len {
        var sp = kui::sample_new(label_arena[starts[i]..ends[i]], cur_vals[i]);
        if i < cmp_vals.len {
            sp = kui::with_compare(sp, cmp_vals[i]);
        }
        samples.push(sp);
        i += 1;
    }
    render_samples(c, ui, samples, range_labels, selected_range)
}

fn render(c: LineChart, ui: kui_ui::Ui&, samples: const kui::Sample[:]) -> kui_ui::El {
    var lc = c;
    let empty: (const u8[:])[0] = [];
    let el, _ = render_samples(lc, ui, samples, empty, 0);
    el
}

fn inspected_index(c: const LineChart&, ui: const kui_ui::Ui&) -> i64 {
    let base = kui_ui::eid_hash(c.id_str);
    let anim_key = kui_ui::eid_index(base, ui.kg_session_id);
    let st = g_line_anim.get(anim_key);
    if st != null { return st.active; }
    -1
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("demo:line-chart");
    var period: i64 = 1;
    var show_cmp: bool = true;
    {
        let sr .= ui.state_of(sid);
        if sr.initialized {
            period = max(0, min(2, sr.int_val));
            show_cmp = !sr.bool_val;
        }
    }
    period = resolve_range_input(ui, kui_ui::eid_hash("line-chart-demo"), 3, period);
    let labels: (const u8[:])[3] = [
        kui::tr(ui, "7 days", "7 天"),
        kui::tr(ui, "30 days", "30 天"),
        kui::tr(ui, "90 days", "90 天"),
    ];
    let notes: (const u8[:])[3] = [
        kui::tr(ui, "vs previous 7 days", "较前 7 天"),
        kui::tr(ui, "vs previous 30 days", "较前 30 天"),
        kui::tr(ui, "vs previous 90 days", "较前 90 天"),
    ];
    var lc = new("line-chart-demo", kui::tr(ui, "Trial signups", "试用注册"))
        .with_comparison_note(notes[period]);
    lc.show_comparison = show_cmp;

    // Build demo-only dated samples (exact insights.rs:413-431)
    let last_date = kui::CivilDate { year: 2026, month: 9, day: 21 };
    let n: i64 = if period == 0 { 7 } else if period == 1 { 30 } else { 90 };
    var label_arena: u8[>..] = [];
    var starts: i64[>..] = [];
    var ends: i64[>..] = [];
    var i: i64 = 0;
    while i < n {
        let dt = date_sub_days(last_date, ((n - 1) - i) as i32);
        let lbl = format_date_label(ui, dt);
        let s_off = label_arena.len;
        label_arena.append(lbl);
        starts.push(s_off);
        ends.push(label_arena.len);
        i += 1;
    }
    var samples: kui::Sample[>..] = [];
    i = 0;
    while i < n {
        let cv = if period == 0 { SIGNUPS_7_CUR[i] } else if period == 1 { SIGNUPS_30_CUR[i] } else { SIGNUPS_90_CUR[i] };
        let pv = if period == 0 { SIGNUPS_7_CMP[i] } else if period == 1 { SIGNUPS_30_CMP[i] } else { SIGNUPS_90_CMP[i] };
        samples.push(kui::with_compare(kui::sample_new(label_arena[starts[i]..ends[i]], cv), pv));
        i += 1;
    }

    let el, next_p = render_samples(lc, ui, samples, labels, period, false);
    {
        let sr .= ui.state_of(sid);
        sr.initialized = true;
        sr.int_val = next_p;
        sr.bool_val = !lc.show_comparison;
    }
    el
}
