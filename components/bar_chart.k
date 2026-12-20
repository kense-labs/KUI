// BarChart — Interactive vertical bar chart with animated RangeBar, keyed bar morphing, right Y-axis, and keyboard inspection.
// Source-to-source pure-K port of KUI registry/src/components/bar_chart.rs, primitives/plot.rs, & family_story/insights.rs.

namespace kui_bar_chart;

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

let MINUTES_WEEK: f32[7] = [46.0, 58.0, 24.0, 41.0, 86.0, 67.0, 18.0];
let MINUTES_MONTH: f32[30] = [
    42.0, 38.0, 30.0, 22.0, 38.0, 33.0, 52.0, 34.0, 29.0, 34.0,
    31.0, 12.0, 36.0, 118.0, 44.0, 48.0, 44.0, 38.0, 36.0, 27.0,
    64.0, 49.0, 31.0, 46.0, 58.0, 24.0, 41.0, 86.0, 67.0, 18.0,
];

struct BarChart {
    id_str: const u8[:],
    title: const u8[:],
    width: f32 = 496.0,
    height: f32 = 158.0,
}

struct BarSlot {
    key: u8[..48] = [],
    center: kui_ui::Slide = kui_ui::Slide {},
    width: kui_ui::Slide = kui_ui::Slide {},
    value: kui_ui::Slide = kui_ui::Slide {},
}

struct BarAnimState {
    initialized: bool = false,
    active: i64 = -1,
    last_sig: u64 = 0,
    mean: kui_ui::Slide = kui_ui::Slide {},
    slots: BarSlot[96] = [BarSlot {}; 96],
    slot_count: i64 = 0,
}

var g_bar_anim: dictionary<u64, BarAnimState> = dictionary<u64, BarAnimState> {};

fn new(id: const u8[:], title: const u8[:]) -> BarChart {
    BarChart { id_str: id, title: title, width: 496.0, height: 158.0 }
}

fn date_add_days(d_in: kui::CivilDate, delta: i32) -> kui::CivilDate {
    var d = d_in;
    var rem = delta;
    while rem > 0 {
        let dim = kui::days_in_month(d.year, d.month);
        if d.day < dim {
            d.day += 1;
        } else if d.month < 12 {
            d.month += 1;
            d.day = 1;
        } else {
            d.year += 1;
            d.month = 1;
            d.day = 1;
        }
        rem -= 1;
    }
    while rem < 0 {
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
        rem += 1;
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

fn set_slot_key(dst: u8[..48]&, src: const u8[:]) {
    var tmp: u8[..48] = [];
    let n = min(src.len, 48);
    if n > 0 { tmp.append(src[0..n]); }
    dst = tmp;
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
        let lbl = samples[i].label;
        var j: i64 = 0;
        while j < lbl.len {
            h ^= lbl[j];
            h *= 1099511628211;
            j += 1;
        }
        i += 1;
    }
    h
}

fn sync_bars(st: BarAnimState&, samples: const kui::Sample[:], first: bool, rm: bool) {
    let n = max(1, samples.len);

    // Prune fully collapsed slots no longer in samples
    var keep: i64 = 0;
    var si: i64 = 0;
    while si < st.slot_count {
        let wv, _ = st.slots[si].width.value(rm);
        var in_data = false;
        var di: i64 = 0;
        while di < samples.len {
            if st.slots[si].key == samples[di].label {
                in_data = true;
                break;
            }
            di += 1;
        }
        if wv > 0.0001 || in_data {
            if keep != si {
                st.slots[keep] = st.slots[si];
            }
            keep += 1;
        }
        si += 1;
    }
    st.slot_count = keep;

    // Shrink exiting bars
    si = 0;
    while si < st.slot_count {
        var in_data = false;
        var di: i64 = 0;
        while di < samples.len {
            if st.slots[si].key == samples[di].label {
                in_data = true;
                break;
            }
            di += 1;
        }
        if !in_data {
            st.slots[si].width.duration(0.0, 0.24, rm);
            st.slots[si].value.duration(0.0, 0.24, rm);
        }
        si += 1;
    }

    // Update or add bars for current samples
    var i: i64 = 0;
    while i < samples.len {
        let center = (i + 0.5) / n;
        let bw = 0.64 / n;
        var found: i64 = -1;
        var j: i64 = 0;
        while j < st.slot_count {
            if st.slots[j].key == samples[i].label {
                found = j;
                break;
            }
            j += 1;
        }
        if found < 0 && st.slot_count < 96 {
            found = st.slot_count;
            st.slot_count += 1;
            st.slots[found] = BarSlot {
                center: kui_ui::slide_new(center),
                width: kui_ui::slide_new(if first { bw } else { 0.0 }),
                value: kui_ui::slide_new(0.0),
                ..
            };
            set_slot_key(st.slots[found].key, samples[i].label);
        }
        if found >= 0 {
            st.slots[found].center.duration(center, 0.40, rm);
            st.slots[found].width.duration(bw, 0.40, rm);
            let delay: f32 = if first {
                (i * min(0.32 / n, 0.035)) as f32
            } else {
                0.0
            };
            st.slots[found].value.delayed(samples[i].value, 0.42, delay, rm);
        }
        i += 1;
    }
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
    c: BarChart,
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

    var next_range = selected_range;
    var has_bar = false;
    var range_bar = kui_ui::div(ui);
    if range_labels.len > 0 {
        let rb, nr = build_range_bar(ui, base, range_labels, selected_range, rm, handle_range_input);
        range_bar = rb;
        next_range = nr;
        has_bar = true;
    }

    let n = samples.len;
    var sum_v: f32 = 0.0;
    var axis_max: f32 = 1.0;
    var si: i64 = 0;
    while si < n {
        sum_v += samples[si].value;
        if samples[si].value > axis_max { axis_max = samples[si].value; }
        si += 1;
    }
    let target_mean = sum_v / max(1, n);
    let sig = samples_sig(samples);

    let st .= g_bar_anim.get_or_insert(anim_key, BarAnimState { .. });
    if !st.initialized {
        st.initialized = true;
        st.active = -1;
        st.last_sig = sig;
        st.mean = kui_ui::slide_new(target_mean);
        st.slot_count = 0;
        sync_bars(st, samples, true, rm);
    } else if st.last_sig != sig {
        st.last_sig = sig;
        st.mean.duration(target_mean, 0.40, rm);
        sync_bars(st, samples, false, rm);
        st.active = -1;
    }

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
            next_active = min(n - 1, max(0, floor(x_frac * n) as i64));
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
    st.active = next_active;

    let mean_v, mean_act = st.mean.value(rm);
    var need_anim = mean_act;

    // Sample bar slot motion and compute dynamic max matching plot.rs:939-948
    var draw_centers: f32[96] = [0.0; 96];
    var draw_widths: f32[96] = [0.0; 96];
    var draw_vals: f32[96] = [0.0; 96];
    var bi: i64 = 0;
    while bi < st.slot_count {
        let cv, ca = st.slots[bi].center.value(rm);
        let wv, wa = st.slots[bi].width.value(rm);
        let vv, va = st.slots[bi].value.value(rm);
        if ca || wa || va { need_anim = true; }
        draw_centers[bi] = cv;
        draw_widths[bi] = max(0.0, wv);
        draw_vals[bi] = max(0.0, vv);
        bi += 1;
    }
    if need_anim { ui.request_animation_frame(); }

    let card_w = min(c.width, max(240.0, ui.viewport_w - 32.0));
    let est_canvas_w = max(140.0, card_w - 64.0);
    let draw_w = if cb.size.width > 10.0 { cb.size.width } else { est_canvas_w };
    let draw_h = c.height;

    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    if n > 0 {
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
        bi = 0;
        while bi < st.slot_count {
            let bw = draw_widths[bi];
            let bv = draw_vals[bi];
            if bw > 0.0005 && bv > 0.0005 {
                let ht = (bv / axis_max) * extent;
                let x = (draw_centers[bi] - bw * 0.5) * draw_w;
                let y = draw_h - top_pad - ht;
                let w_px = bw * draw_w;
                let is_sel = next_active >= 0 && abs((next_active + 0.5) / n - draw_centers[bi]) < bw * 0.5;
                pb.reset();
                pb.add_rounded_rect(x, y, max(1.0, w_px), max(1.0, ht), 3.0, 3.0);
                pb.fill_into(dl, if is_sel { p.bright } else { p.secondary });
            }
            bi += 1;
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

    // Daily average KPI block (exact plot.rs:675-710)
    let kpi = kui_ui::div(ui)
        .w_full()
        .min_w_0()
        .flex_col()
        .gap(2.0)
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "Daily average", "日均"))
                .text_size(12.0)
                .line_height(17.0)
                .text_color(p.secondary),
        )
        .child(
            kui_ui::text_el(ui, format_grouped(mean_v))
                .text_size(27.0)
                .line_height(34.0)
                .font_medium()
                .text_color(p.ink),
        );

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
        .child(kpi)
        .child(
            kui_ui::div(ui)
                .w_full()
                .min_w_0()
                .flex_row()
                .items_center()
                .gap(4.0)
                .child(kui_ui::div(ui).flex_1().min_w_0().child(plot_area))
                .child(y_col),
        );

    // X-axis (exact plot.rs:862-877)
    if n > 0 && n <= 8 {
        var x_row = kui_ui::div(ui)
            .w_full()
            .min_w_0()
            .pr(16.0)
            .flex_row()
            .items_center()
            .justify_between();
        var xi: i64 = 0;
        while xi < n {
            x_row = x_row.child(
                kui_ui::text_el(ui, samples[xi].label)
                    .text_size(10.0)
                    .line_height(14.0)
                    .text_color(p.secondary)
                    .whitespace_nowrap(),
            );
            xi += 1;
        }
        card = card.child(x_row);
    } else if n > 8 {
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
        card = card.child(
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

fn render_with_range(
    c: BarChart,
    ui: kui_ui::Ui&,
    values: const f32[:],
    dates: const kui::CivilDate[:],
    range_labels: const (const u8[:])[:],
    selected_range: i64,
    handle_range_input: bool = true,
) -> kui_ui::El, i64 {
    var label_arena: u8[>..] = [];
    var starts: i64[>..] = [];
    var ends: i64[>..] = [];
    var i: i64 = 0;
    while i < values.len {
        let s_off = label_arena.len;
        if i < dates.len {
            let lbl = format_date_label(ui, dates[i]);
            label_arena.append(lbl);
        } else {
            let lbl = str("#", i + 1);
            label_arena.append(lbl);
        }
        starts.push(s_off);
        ends.push(label_arena.len);
        i += 1;
    }
    var samples: kui::Sample[>..] = [];
    i = 0;
    while i < values.len {
        samples.push(kui::sample_new(label_arena[starts[i]..ends[i]], values[i]));
        i += 1;
    }
    let out_el, out_r = render_samples(c, ui, samples, range_labels, selected_range, handle_range_input);
    return kui_ui::El { idx: out_el.idx, ui: ui }, out_r;
}

fn render(c: BarChart, ui: kui_ui::Ui&, samples: const kui::Sample[:]) -> kui_ui::El {
    let empty: (const u8[:])[0] = [];
    let el, _ = render_samples(c, ui, samples, empty, 0);
    el
}

fn inspected_index(c: const BarChart&, ui: const kui_ui::Ui&) -> i64 {
    let base = kui_ui::eid_hash(c.id_str);
    let anim_key = kui_ui::eid_index(base, ui.kg_session_id);
    let st = g_bar_anim.get(anim_key);
    if st != null { return st.active; }
    -1
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("demo:bar-chart");
    var period: i64 = 0;
    {
        let sr .= ui.state_of(sid);
        if sr.initialized {
            period = max(0, min(1, sr.int_val));
        }
    }
    period = resolve_range_input(ui, kui_ui::eid_hash("bar-chart-demo"), 2, period);
    let last = kui::CivilDate { year: 2026, month: 9, day: 21 };
    var vals: f32[>..] = [];
    var dates: kui::CivilDate[>..] = [];
    if period == 0 {
        let n = MINUTES_WEEK.len;
        var i: i64 = 0;
        while i < n {
            vals.push(MINUTES_WEEK[i]);
            dates.push(date_add_days(last, ((i + 1) - n) as i32));
            i += 1;
        }
    } else {
        let n = MINUTES_MONTH.len;
        var i: i64 = 0;
        while i < n {
            vals.push(MINUTES_MONTH[i]);
            dates.push(date_add_days(last, ((i + 1) - n) as i32));
            i += 1;
        }
    }
    let labels: (const u8[:])[2] = [kui::tr(ui, "Week", "周"), kui::tr(ui, "Month", "月")];
    let bc = new("bar-chart-demo", kui::tr(ui, "Active minutes", "活跃分钟数"));
    let el, next_p = render_with_range(bc, ui, vals, dates, labels, period, false);
    {
        let sr .= ui.state_of(sid);
        sr.initialized = true;
        sr.int_val = next_p;
    }
    el
}
