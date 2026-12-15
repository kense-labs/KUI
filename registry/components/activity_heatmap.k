// DailyActivity — Annual contribution calendar heatmap with weekday alignment, directional wave transitions, and keyboard inspection.
// Source-to-source pure-K port of KUI registry/src/components/activity_heatmap.rs, primitives/plot.rs, & family_story/insights.rs.

namespace kui_activity_heatmap;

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

// Exact upstream daily contribution counts for 2025, 2024, and 2023 (chart_data.rs ACTIVITY).
let ACTIVITY_2025: u8[365] = [
    0, 8, 8, 2, 0, 3, 3, 6, 0, 4, 0, 0, 3, 3, 4, 7, 2, 0, 0, 4, 4, 5, 5, 7, 2, 0, 4, 0, 0, 0,
    5, 0, 0, 2, 3, 8, 7, 5, 0, 0, 4, 9, 7, 4, 4, 0, 0, 4, 3, 9, 5, 4, 2, 0, 0, 5, 4, 7, 2, 0,
    0, 3, 7, 10, 13, 8, 5, 0, 15, 9, 16, 3, 3, 3, 4, 9, 8, 5, 2, 0, 0, 0, 5, 8, 7, 7, 2, 0, 0,
    5, 7, 9, 2, 2, 0, 0, 6, 4, 3, 5, 0, 3, 0, 0, 4, 3, 3, 2, 0, 0, 8, 5, 4, 2, 6, 7, 0, 7, 4,
    6, 2, 7, 0, 0, 3, 0, 0, 4, 2, 0, 5, 7, 8, 0, 3, 5, 0, 0, 2, 3, 8, 2, 2, 0, 0, 8, 4, 4, 2,
    2, 0, 0, 3, 0, 0, 0, 8, 0, 0, 0, 5, 4, 4, 7, 3, 0, 13, 15, 9, 8, 4, 0, 0, 11, 7, 0, 2, 2,
    0, 0, 0, 3, 4, 8, 6, 0, 0, 4, 5, 7, 6, 3, 0, 0, 0, 0, 8, 0, 2, 0, 0, 0, 3, 4, 4, 2, 0, 2,
    2, 5, 3, 2, 7, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 5, 3, 3, 0, 3, 0, 4, 8, 3,
    8, 2, 2, 0, 0, 5, 0, 3, 0, 4, 0, 0, 2, 0, 7, 2, 2, 0, 0, 2, 8, 6, 0, 3, 0, 0, 4, 8, 13, 6,
    10, 6, 13, 4, 10, 9, 3, 6, 10, 3, 4, 5, 13, 2, 5, 0, 0, 3, 3, 4, 6, 7, 0, 0, 3, 8, 8, 2, 4,
    0, 5, 6, 4, 3, 0, 4, 0, 0, 3, 3, 3, 2, 6, 6, 0, 3, 3, 3, 3, 7, 2, 4, 5, 0, 3, 3, 0, 0, 0,
    3, 0, 3, 2, 6, 0, 0, 8, 7, 3, 5, 6, 0, 0, 8, 7, 7, 6, 4, 0, 0, 0, 3, 8, 4, 6, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0,
];

let ACTIVITY_2024: u8[366] = [
    0, 6, 0, 6, 2, 0, 0, 3, 4, 4, 8, 8, 0, 0, 3, 8, 3, 0, 5, 0, 0, 6, 5, 7, 0, 0, 0, 0, 8, 0,
    0, 2, 2, 0, 0, 0, 6, 6, 0, 2, 8, 0, 0, 0, 3, 4, 2, 0, 0, 2, 5, 4, 2, 3, 4, 0, 5, 0, 7, 2,
    6, 0, 3, 5, 6, 10, 5, 6, 0, 6, 3, 0, 9, 4, 9, 6, 0, 13, 4, 8, 0, 3, 0, 0, 5, 0, 5, 5, 3, 0,
    0, 2, 5, 4, 0, 5, 0, 0, 2, 3, 3, 2, 3, 0, 0, 2, 0, 5, 8, 2, 0, 0, 4, 0, 0, 8, 7, 0, 0, 2,
    3, 0, 6, 3, 0, 0, 3, 8, 4, 0, 0, 0, 0, 2, 0, 5, 0, 5, 0, 0, 5, 7, 5, 2, 3, 0, 0, 0, 7, 3,
    2, 2, 0, 0, 6, 3, 7, 6, 5, 0, 0, 14, 12, 5, 4, 7, 0, 9, 12, 17, 4, 15, 4, 4, 12, 9, 5, 3,
    3, 4, 3, 0, 3, 0, 6, 6, 2, 0, 0, 3, 6, 5, 4, 6, 0, 0, 7, 0, 3, 3, 6, 2, 0, 5, 6, 3, 5, 2,
    0, 2, 3, 3, 7, 4, 0, 0, 4, 2, 3, 4, 5, 3, 0, 0, 0, 0, 0, 0, 0, 0, 2, 0, 0, 0, 3, 0, 0, 0,
    2, 0, 4, 2, 2, 0, 0, 2, 3, 0, 7, 8, 0, 6, 7, 0, 5, 6, 2, 0, 0, 0, 5, 8, 2, 0, 0, 0, 4, 0,
    3, 5, 9, 13, 5, 6, 6, 15, 7, 12, 0, 5, 14, 4, 7, 3, 10, 0, 0, 5, 3, 0, 3, 2, 0, 0, 2, 3, 5,
    2, 0, 0, 0, 3, 8, 5, 5, 7, 0, 0, 0, 3, 8, 3, 3, 0, 0, 4, 6, 5, 4, 8, 2, 0, 2, 6, 7, 0, 3,
    0, 0, 2, 6, 9, 7, 4, 0, 0, 0, 0, 4, 3, 2, 0, 0, 2, 8, 4, 6, 3, 0, 0, 6, 3, 3, 5, 2, 5, 0,
    0, 0, 0, 0, 0, 2, 0, 0, 0,
];

let ACTIVITY_2023: u8[365] = [
    0, 8, 5, 3, 5, 4, 2, 0, 4, 4, 5, 0, 2, 2, 0, 2, 7, 4, 8, 3, 0, 0, 0, 3, 6, 3, 5, 0, 0, 6,
    8, 0, 7, 0, 0, 4, 6, 3, 3, 3, 5, 0, 3, 4, 8, 5, 4, 6, 3, 6, 0, 4, 3, 3, 5, 0, 0, 2, 8, 3,
    4, 3, 7, 9, 12, 15, 11, 3, 13, 3, 0, 7, 15, 5, 15, 14, 0, 9, 2, 0, 3, 4, 6, 0, 0, 3, 3, 0,
    4, 0, 0, 0, 3, 3, 6, 7, 3, 0, 0, 7, 3, 6, 5, 2, 0, 0, 4, 3, 6, 0, 6, 6, 0, 3, 3, 4, 2, 4,
    0, 0, 7, 6, 6, 6, 0, 0, 4, 2, 3, 3, 2, 5, 0, 0, 3, 3, 5, 2, 4, 0, 0, 8, 8, 0, 7, 2, 0, 0,
    4, 8, 3, 7, 7, 0, 0, 6, 5, 15, 5, 13, 0, 3, 10, 5, 5, 8, 10, 15, 0, 3, 6, 12, 5, 6, 0, 0,
    2, 5, 4, 6, 0, 0, 0, 0, 8, 3, 0, 8, 0, 0, 8, 4, 3, 2, 6, 0, 0, 2, 3, 3, 7, 7, 0, 4, 7, 0,
    0, 2, 8, 0, 0, 8, 3, 0, 4, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 9, 4, 2,
    2, 2, 0, 6, 3, 6, 2, 2, 0, 0, 6, 7, 3, 6, 6, 0, 0, 2, 0, 5, 5, 2, 0, 0, 2, 3, 4, 6, 2, 0,
    0, 6, 7, 16, 4, 10, 0, 4, 11, 7, 11, 3, 14, 10, 0, 3, 14, 4, 7, 2, 0, 0, 5, 3, 7, 2, 4, 2,
    0, 3, 3, 3, 2, 2, 4, 0, 0, 3, 5, 4, 0, 0, 0, 2, 4, 7, 2, 7, 0, 7, 2, 6, 8, 2, 0, 5, 0, 6,
    3, 3, 4, 7, 0, 3, 4, 8, 6, 4, 2, 0, 0, 6, 5, 6, 4, 7, 2, 0, 2, 0, 3, 6, 3, 0, 3, 7, 3, 0,
    3, 7, 0, 4, 2, 0, 0, 0, 0, 0, 0,
];

struct DailyActivity {
    id_str: const u8[:],
    title: const u8[:],
    first_weekday: i64 = 0,
    width: f32 = 520.0,
    height: f32 = 84.0,
}

struct HeatmapAnimState {
    initialized: bool = false,
    entrance: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    wave: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    forward: bool = true,
    active: i64 = -1,
    last_sig: u64 = 0,
    last_first_label: u8[..32] = [],
    total: kui_ui::Slide = kui_ui::Slide {},
    prev_vals: f32[400] = [0.0; 400],
    prev_len: i64 = 0,
    cur_vals: f32[400] = [0.0; 400],
    cur_len: i64 = 0,
}

var g_heat_anim: dictionary<u64, HeatmapAnimState> = dictionary<u64, HeatmapAnimState> {};

fn new(id: const u8[:], title: const u8[:]) -> DailyActivity {
    DailyActivity { id_str: id, title: title, first_weekday: 0, width: 520.0, height: 84.0 }
}

fn set_first_weekday(c: DailyActivity&, weekday: i64) {
    c.first_weekday = ((weekday % 7) + 7) % 7;
}

fn day_of_year_date(year: i32, day_idx: i64) -> kui::CivilDate {
    var m: i32 = 1;
    var rem: i32 = day_idx as i32;
    while m < 12 {
        let dim = kui::days_in_month(year, m);
        if rem < dim { break; }
        rem -= dim;
        m += 1;
    }
    kui::CivilDate { year: year, month: m, day: rem + 1 }
}

fn format_grouped_f32(v: f32) -> u8[>..] {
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

fn format_grouped_i64(v: i64) -> u8[>..] {
    format_grouped_f32(v)
}

fn cmp_str_ge(a: const u8[:], b: const u8[:]) -> bool {
    let n = min(a.len, b.len);
    var i: i64 = 0;
    while i < n {
        if a[i] != b[i] { return a[i] > b[i]; }
        i += 1;
    }
    a.len >= b.len
}

fn samples_sig(samples: const kui::Sample[:], first_wd: i64) -> u64 {
    var h: u64 = 14695981039346656037;
    h ^= samples.len as u64;
    h *= 1099511628211;
    h ^= first_wd as u64;
    h *= 1099511628211;
    var i: i64 = 0;
    while i < samples.len {
        let q = round(samples[i].value * 10.0) as i64;
        h ^= q as u64;
        h *= 1099511628211;
        i += 1;
    }
    if samples.len > 0 {
        let lbl = samples[0].label;
        var j: i64 = 0;
        while j < lbl.len {
            h ^= lbl[j];
            h *= 1099511628211;
            j += 1;
        }
    }
    h
}

fn calendar_wave_progress(age: f32, index: i64, length: i64, first_wd: i64, forward: bool) -> f32 {
    let slot = index + first_wd;
    let last = ((length + first_wd + 6) / 7) + 5;
    let rank = min(last, slot / 7 + slot % 7);
    let phase = if forward { rank } else { last - rank };
    let delay: f32 = (phase * min(0.42 / max(1, last), 0.012)) as f32;
    kui_ui::standard_ease((age - delay) / 0.32)
}

fn resolve_year_input(ui: kui_ui::Ui&, base: u64, rcount: i64, selected_year: i64) -> i64 {
    if rcount <= 0 { return 0; }
    var next_year = max(0, min(rcount - 1, selected_year));
    var handled_key = false;
    var ri: i64 = 0;
    while ri < rcount {
        let yid = kui_ui::eid_index(kui_ui::eid_child(base, "yr"), ri);
        if ui.was_clicked(yid) {
            next_year = ri;
        }
        if !handled_key && ui.is_focused(yid) && rcount > 1 {
            if ui.key_pressed_named("Left") {
                next_year = (ri + rcount - 1) % rcount;
                ui.set_focus(kui_ui::eid_index(kui_ui::eid_child(base, "yr"), next_year), true);
                handled_key = true;
            } else if ui.key_pressed_named("Right") {
                next_year = (ri + 1) % rcount;
                ui.set_focus(kui_ui::eid_index(kui_ui::eid_child(base, "yr"), next_year), true);
                handled_key = true;
            } else if ui.key_pressed_named("Home") {
                next_year = 0;
                ui.set_focus(kui_ui::eid_index(kui_ui::eid_child(base, "yr"), 0), true);
                handled_key = true;
            } else if ui.key_pressed_named("End") {
                next_year = rcount - 1;
                ui.set_focus(kui_ui::eid_index(kui_ui::eid_child(base, "yr"), next_year), true);
                handled_key = true;
            }
        }
        ri += 1;
    }
    next_year
}

fn build_range_bar(
    ui: kui_ui::Ui&,
    base: u64,
    year_labels: const (const u8[:])[:],
    selected_year: i64,
    rm: bool,
    handle_input: bool = true,
) -> kui_ui::El, i64 {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rcount = year_labels.len;
    let next_year = if handle_input {
        resolve_year_input(ui, base, rcount, selected_year)
    } else if rcount > 0 {
        max(0, min(rcount - 1, selected_year))
    } else {
        0
    };
    var ri: i64 = 0;

    var widths: f32[>..] = [];
    var target_x: f32 = 0.0;
    ri = 0;
    while ri < rcount {
        let w_i = max(34.0, ceil(kui::label_advance(year_labels[ri], 12.0) + 20.0));
        if ri < next_year { target_x += w_i; }
        widths.push(w_i);
        ri += 1;
    }
    let target_w: f32 = if next_year >= 0 && next_year < widths.len { widths[next_year] } else { 34.0 };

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
        let yid = kui_ui::eid_index(kui_ui::eid_child(base, "yr"), ri);
        let act = ri == next_year;
        bar = bar.child(
            kui_ui::div(ui)
                .id_u64(yid)
                .role(kgpui::Role.RadioButton)
                .aria_label(year_labels[ri])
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
                    kui_ui::text_el(ui, year_labels[ri])
                        .text_size(12.0)
                        .font_medium()
                        .text_color(p.ink)
                        .whitespace_nowrap(),
                ),
        );
        ri += 1;
    }
    return bar, next_year;
}

fn render_samples(
    c: DailyActivity,
    ui: kui_ui::Ui&,
    samples: const kui::Sample[:],
    year_labels: const (const u8[:])[:],
    selected_year: i64,
    handle_year_input: bool = true,
) -> kui_ui::El, i64 {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let base = kui_ui::eid_hash(c.id_str);
    let canvas_id = kui_ui::eid_child(base, "plot-area");
    let anim_key = kui_ui::eid_index(base, ui.kg_session_id);

    var next_year = selected_year;
    var has_bar = false;
    var range_bar = kui_ui::div(ui);
    if year_labels.len > 0 {
        let rb, ny = build_range_bar(ui, base, year_labels, selected_year, rm, handle_year_input);
        range_bar = rb;
        next_year = ny;
        has_bar = true;
    }

    let n = samples.len;
    var sum_v: f32 = 0.0;
    var si: i64 = 0;
    while si < n {
        sum_v += samples[si].value;
        si += 1;
    }
    let sig = samples_sig(samples, c.first_weekday);
    let st .= g_heat_anim.get_or_insert(anim_key, HeatmapAnimState { .. });
    if !st.initialized {
        st.initialized = true;
        st.entrance = kui_ui::phase_clock_new();
        st.entrance.restart(rm);
        st.wave = kui_ui::phase_clock_new();
        st.forward = true;
        st.active = -1;
        st.last_sig = sig;
        st.total = kui_ui::slide_new(sum_v);
        st.prev_len = 0;
        st.cur_len = min(n, 400);
        si = 0;
        while si < st.cur_len {
            st.cur_vals[si] = samples[si].value;
            si += 1;
        }
        var fl_buf: u8[..32] = [];
        if n > 0 {
            let fl = samples[0].label;
            let flen = min(fl.len, 32);
            if flen > 0 { fl_buf.append(fl[0..flen]); }
        }
        st.last_first_label = fl_buf;
    } else if st.last_sig != sig {
        let old_age = st.wave.age(rm);
        st.prev_len = st.cur_len;
        si = 0;
        while si < st.cur_len {
            let f = if st.prev_len > 0 && old_age < 1.2 {
                calendar_wave_progress(old_age, si, st.cur_len, c.first_weekday, st.forward)
            } else {
                1.0
            };
            let prev_v: f32 = if si < st.prev_len { st.prev_vals[si] } else { 0.0 };
            st.prev_vals[si] = prev_v + (st.cur_vals[si] - prev_v) * f;
            si += 1;
        }
        if n > 0 && st.last_first_label.len > 0 {
            st.forward = cmp_str_ge(samples[0].label, st.last_first_label);
        } else {
            st.forward = true;
        }
        var fl_buf2: u8[..32] = [];
        if n > 0 {
            let fl = samples[0].label;
            let flen = min(fl.len, 32);
            if flen > 0 { fl_buf2.append(fl[0..flen]); }
        }
        st.last_first_label = fl_buf2;
        st.cur_len = min(n, 400);
        si = 0;
        while si < st.cur_len {
            st.cur_vals[si] = samples[si].value;
            si += 1;
        }
        st.last_sig = sig;
        st.total.duration(sum_v, 0.40, rm);
        st.wave.restart(rm);
        st.active = -1;
    }

    let first_wd = ((c.first_weekday % 7) + 7) % 7;
    let total_slots = n + first_wd;
    let cols = max(1, (total_slots + 6) / 7);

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
            let y_frac = kui_ui::clamp01(ly / max(1.0, cb.size.height));
            let col = min(cols - 1, max(0, floor(x_frac * cols) as i64));
            let row = min(6, max(0, floor(y_frac * 7.0) as i64));
            let slot = col * 7 + row;
            let idx = slot - first_wd;
            if idx >= 0 && idx < n {
                next_active = idx;
            } else {
                next_active = -1;
            }
        } else if !plot_hovered && !ui.is_focused(canvas_id) {
            next_active = -1;
        }
    } else if !plot_hovered && !ui.is_focused(canvas_id) {
        next_active = -1;
    }

    // Keyboard navigation (exact plot.rs:582-604: Left=-7, Right=+7, Up=-1, Down=+1, Home=0, End=n-1, Escape=clear)
    if n > 0 && ui.is_focused(canvas_id) {
        let cur_i = if next_active >= 0 { next_active } else { 0 };
        if ui.key_pressed_named("Right") {
            next_active = min(n - 1, cur_i + 7);
        } else if ui.key_pressed_named("Left") {
            next_active = max(0, cur_i - 7);
        } else if ui.key_pressed_named("Up") {
            next_active = max(0, cur_i - 1);
        } else if ui.key_pressed_named("Down") {
            next_active = min(n - 1, cur_i + 1);
        } else if ui.key_pressed_named("Home") {
            next_active = 0;
        } else if ui.key_pressed_named("End") {
            next_active = n - 1;
        } else if ui.key_pressed_named("Escape") {
            next_active = -1;
        }
    }
    if next_active >= n { next_active = -1; }
    st.active = next_active;

    let ent_t, ent_act = st.entrance.time(1.15, rm);
    let wave_t, wave_act = st.wave.time(1.20, rm);
    let total_v, tot_act = st.total.value(rm);
    if ent_act || wave_act || tot_act { ui.request_animation_frame(); }

    let ent_val: f32 = if rm { 999.0 } else { ent_t };

    var shown_vals: f32[>..] = [];
    var max_v: f32 = 1.0;
    si = 0;
    while si < n {
        var val = samples[si].value;
        if st.prev_len > 0 && wave_act {
            let f = calendar_wave_progress(wave_t, si, n, first_wd, st.forward);
            let old_v: f32 = if si < st.prev_len { st.prev_vals[si] } else { 0.0 };
            val = old_v + (val - old_v) * f;
        }
        if val > max_v { max_v = val; }
        shown_vals.push(val);
        si += 1;
    }

    let card_w = min(c.width, max(240.0, ui.viewport_w - 32.0));
    let est_canvas_w = max(140.0, card_w - 32.0);
    let draw_w = if cb.size.width > 10.0 { cb.size.width } else { est_canvas_w };
    let draw_h = c.height;

    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    if n > 0 {
        let pitch = draw_w / cols;
        let row_h = draw_h / 7.0;
        let cell_w_base = max(1.0, pitch - 1.8);
        let cell_h_base = max(1.0, row_h - 1.8);
        si = 0;
        while si < n {
            let val = shown_vals[si];
            let slot = si + first_wd;
            let col = slot / 7;
            let row = slot % 7;
            let delay: f32 = ((col + row) * min(0.42 / (cols + 5), 0.012)) as f32;
            let appear = if rm { 1.0 } else { kui_ui::ease((ent_val - delay) / 0.36) };
            let scale = 0.5 + 0.5 * appear;
            let base_col = if val <= 0.0001 {
                p.line
            } else {
                p.stage.blend(p.ink.opacity(0.25 + 0.75 * kui_ui::clamp01(val / max_v)))
            };
            let fill_col = (if next_active == si { p.ink } else { base_col }).opacity(appear);
            let cx = (pitch * 0.5) * (1.0 - scale) + col * pitch;
            let cy = (row_h * 0.5) * (1.0 - scale) + row * row_h;
            let cw = cell_w_base * scale;
            let ch = cell_h_base * scale;
            pb.reset();
            pb.add_rounded_rect(cx, cy, cw, ch, 2.0, 2.0);
            pb.fill_into(dl, fill_col);
            si += 1;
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

    let summary_str = format_grouped_f32(total_v);
    var header = kui_ui::div(ui)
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
                .when(has_bar) {
                    it.child(
                        kui_ui::text_el(ui, summary_str)
                            .text_size(12.0)
                            .line_height(17.0)
                            .text_color(p.secondary),
                    )
                },
        );
    if has_bar {
        header = header.child(range_bar);
    } else {
        header = header.child(
            kui_ui::text_el(ui, summary_str)
                .text_size(15.0)
                .line_height(20.0)
                .font_semibold()
                .text_color(p.ink),
        );
    }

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
        .child(header);

    // 12 month headers when n >= 365 (exact plot.rs:712-730)
    if n >= 365 {
        let months_en: (const u8[:])[12] = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
        let months_zh: (const u8[:])[12] = ["1月", "2月", "3月", "4月", "5月", "6月", "7月", "8月", "9月", "10月", "11月", "12月"];
        var month_row = kui_ui::div(ui)
            .w_full()
            .min_w_0()
            .flex_row()
            .items_center()
            .justify_between();
        var m: i64 = 0;
        while m < 12 {
            month_row = month_row.child(
                kui_ui::text_el(ui, if zh { months_zh[m] } else { months_en[m] })
                    .text_size(9.0)
                    .line_height(13.0)
                    .text_color(p.secondary)
                    .whitespace_nowrap(),
            );
            m += 1;
        }
        card = card.child(month_row);
    }

    card = card.child(plot_area);

    // First & last date endpoint labels (exact plot.rs:870-877)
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

    // Bottom status / legend swap (exact plot.rs:878-910)
    if next_active >= 0 && next_active < n {
        let sp = samples[next_active];
        card = card.child(
            kui_ui::div(ui)
                .id_u64(kui_ui::eid_child(base, "plot-status"))
                .role(kgpui::Role.Status)
                .child(
                    kui_ui::text_el(ui, str(sp.label, "   ", format_grouped_f32(sp.value)))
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
        let swatches: f32[5] = [0.12, 0.32, 0.56, 0.79, 1.0];
        var legend = kui_ui::div(ui)
            .w_full()
            .flex_row()
            .items_center()
            .justify_end()
            .gap(4.0)
            .child(
                kui_ui::text_el(ui, kui::tr(ui, "Less", "少"))
                    .text_size(12.0)
                    .line_height(17.0)
                    .text_color(p.secondary)
                    .whitespace_nowrap(),
            );
        var li: i64 = 0;
        while li < 5 {
            legend = legend.child(
                kui_ui::div(ui)
                    .size(8.0)
                    .rounded(2.0)
                    .bg(p.stage.blend(p.ink.opacity(swatches[li])))
                    .flex_none(),
            );
            li += 1;
        }
        legend = legend.child(
            kui_ui::text_el(ui, kui::tr(ui, "More", "多"))
                .text_size(12.0)
                .line_height(17.0)
                .text_color(p.secondary)
                .whitespace_nowrap(),
        );
        card = card.child(legend);
    }

    return card, next_year;
}

fn render_calendar(
    c: DailyActivity,
    ui: kui_ui::Ui&,
    year: i32,
    counts: const u8[:],
    year_labels: const (const u8[:])[:],
    selected_year: i64,
    handle_year_input: bool = true,
) -> kui_ui::El, i64 {
    var label_arena: u8[>..] = [];
    var starts: i64[>..] = [];
    var ends: i64[>..] = [];
    var i: i64 = 0;
    while i < counts.len {
        let dt = day_of_year_date(year, i);
        let iso = kui::format_iso_date(dt);
        let s_off = label_arena.len;
        label_arena.append(iso);
        starts.push(s_off);
        ends.push(label_arena.len);
        i += 1;
    }
    var samples: kui::Sample[>..] = [];
    i = 0;
    while i < counts.len {
        samples.push(kui::sample_new(label_arena[starts[i]..ends[i]], counts[i]));
        i += 1;
    }
    let out_el, out_y = render_samples(c, ui, samples, year_labels, selected_year, handle_year_input);
    return kui_ui::El { idx: out_el.idx, ui: ui }, out_y;
}

fn render(c: DailyActivity, ui: kui_ui::Ui&, samples: const kui::Sample[:]) -> kui_ui::El {
    let empty: (const u8[:])[0] = [];
    let el, _ = render_samples(c, ui, samples, empty, 0);
    el
}

fn inspected_index(c: const DailyActivity&, ui: const kui_ui::Ui&) -> i64 {
    let base = kui_ui::eid_hash(c.id_str);
    let anim_key = kui_ui::eid_index(base, ui.kg_session_id);
    let st = g_heat_anim.get(anim_key);
    if st != null { return st.active; }
    -1
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("demo:activity-heatmap");
    var period: i64 = 0;
    {
        let sr .= ui.state_of(sid);
        if sr.initialized {
            period = max(0, min(2, sr.int_val));
        }
    }
    period = resolve_year_input(ui, kui_ui::eid_hash("activity-heatmap-demo"), 3, period);
    let year: i32 = 2025 - (period as i32);
    let jan1 = kui::CivilDate { year: year, month: 1, day: 1 };
    var act = new("activity-heatmap-demo", kui::tr(ui, "Contributions", "贡献记录"));
    act.set_first_weekday(kui::weekday_sun0(jan1));
    let years: (const u8[:])[3] = ["2025", "2024", "2023"];

    var el = kui_ui::div(ui);
    var next_p = period;
    if period == 0 {
        let out_el, np = render_calendar(act, ui, year, ACTIVITY_2025, years, period, false);
        el = out_el; next_p = np;
    } else if period == 1 {
        let out_el, np = render_calendar(act, ui, year, ACTIVITY_2024, years, period, false);
        el = out_el; next_p = np;
    } else {
        let out_el, np = render_calendar(act, ui, year, ACTIVITY_2023, years, period, false);
        el = out_el; next_p = np;
    }
    {
        let sr .= ui.state_of(sid);
        sr.initialized = true;
        sr.int_val = next_p;
    }
    el
}
