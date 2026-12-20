// DonutChart — Multi-series proportional donut ring with label-keyed segment morphing, ChangingText center readout, and stacked legend.
// Source-to-source pure-K port of KUI registry/src/components/donut_chart.rs, primitives/plot.rs, primitives/presentation.rs, & family_story/insights.rs.

namespace kui_donut_chart;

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

let DONUT_SERIES: u32[6] = [0x578ce2, 0x47ab8b, 0xe3aa54, 0x9983d3, 0xdc8076, 0x8c98a8];

let VISITS_WEEK: f32[6] = [4042.0, 1949.0, 1262.0, 1543.0, 698.0, 252.0];
let VISITS_MONTH: f32[6] = [16840.0, 8364.0, 5578.0, 7009.0, 3258.0, 1206.0];
let VISITS_YEAR: f32[6] = [171768.0, 87793.0, 60280.0, 77867.0, 37213.0, 14045.0];

struct DonutChart {
    id_str: const u8[:],
    title: const u8[:],
    hidden_mask: i64 = 0,
    width: f32 = 496.0,
    height: f32 = 176.0,
}

struct DonutSegment {
    key: u8[..48] = [],
    sweep: kui_ui::Slide = kui_ui::Slide {},
}

struct DonutPrevText {
    text: u8[..48] = [],
    opacity: f32 = 0.0,
    offset: f32 = 0.0,
}

struct DonutChangingText {
    current: u8[..48] = [],
    prev: DonutPrevText[4] = [DonutPrevText {}; 4],
    prev_count: i64 = 0,
    clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    direction: f32 = 1.0,
}

struct DonutAnimState {
    initialized: bool = false,
    entrance: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    active: i64 = -1,
    pinned: i64 = -1,
    last_sig: u64 = 0,
    segments: DonutSegment[32] = [DonutSegment {}; 32],
    seg_count: i64 = 0,
    emphasis: kui_ui::Slide[32] = [kui_ui::Slide {}; 32],
    hidden_keys: (u8[..48])[32] = [[]; 32],
    hidden_count: i64 = 0,
    readout: DonutChangingText = DonutChangingText {},
}

var g_donut_anim: dictionary<u64, DonutAnimState> = dictionary<u64, DonutAnimState> {};

fn new(id: const u8[:], title: const u8[:]) -> DonutChart {
    DonutChart { id_str: id, title: title, hidden_mask: 0, width: 496.0, height: 176.0 }
}

fn donut_series_color(index: i64) -> kgpui::Hsla {
    let idx = ((index % 6) + 6) % 6;
    kui_ui::rgb(DONUT_SERIES[idx])
}

fn copy_key48(dst: u8[..48]&, src: const u8[:]) {
    var tmp: u8[..48] = [];
    let n = min(src.len, 48);
    if n > 0 { tmp.append(src[0..n]); }
    dst = tmp;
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

fn is_hidden_label(st: const DonutAnimState&, lbl: const u8[:]) -> bool {
    var i: i64 = 0;
    while i < st.hidden_count {
        if st.hidden_keys[i] == lbl { return true; }
        i += 1;
    }
    false
}

fn set_hidden_label(st: DonutAnimState&, lbl: const u8[:], hide: bool) {
    var found: i64 = -1;
    var i: i64 = 0;
    while i < st.hidden_count {
        if st.hidden_keys[i] == lbl { found = i; break; }
        i += 1;
    }
    if hide {
        if found < 0 && st.hidden_count < 32 {
            copy_key48(st.hidden_keys[st.hidden_count], lbl);
            st.hidden_count += 1;
        }
    } else if found >= 0 {
        var j = found;
        while j + 1 < st.hidden_count {
            st.hidden_keys[j] = st.hidden_keys[j + 1];
            j += 1;
        }
        st.hidden_count -= 1;
    }
}

fn changing_text_set(ct: DonutChangingText&, target: const u8[:], dir: f32, rm: bool) {
    if ct.current == target { return; }
    if ct.current.len == 0 {
        copy_key48(ct.current, target);
        ct.prev_count = 0;
        ct.direction = if dir < 0.0 { -1.0 } else { 1.0 };
        ct.clock = kui_ui::phase_clock_new();
        return;
    }
    let age = ct.clock.age(rm);
    let enter = kui_ui::ease(age / 0.24);
    let exit = kui_ui::standard_ease(age / 0.16);
    var keep: i64 = 0;
    var i: i64 = 0;
    while i < ct.prev_count {
        let next_op = ct.prev[i].opacity * (1.0 - exit);
        let next_off = ct.prev[i].offset - 0.3 * ct.direction * exit;
        if next_op > 0.01 {
            ct.prev[keep] = ct.prev[i];
            ct.prev[keep].opacity = next_op;
            ct.prev[keep].offset = next_off;
            keep += 1;
        }
        i += 1;
    }
    ct.prev_count = keep;
    if !rm && enter > 0.01 {
        if ct.prev_count >= 4 {
            var j: i64 = 0;
            while j < 3 {
                ct.prev[j] = ct.prev[j + 1];
                j += 1;
            }
            ct.prev_count = 3;
        }
        var item = DonutPrevText {
            opacity: enter,
            offset: 0.3 * ct.direction * (1.0 - enter),
            ..
        };
        copy_key48(item.text, ct.current);
        ct.prev[ct.prev_count] = item;
        ct.prev_count += 1;
    }
    copy_key48(ct.current, target);
    ct.direction = if dir < 0.0 { -1.0 } else { 1.0 };
    ct.clock.restart(rm);
}

fn render_changing_text(ct: DonutChangingText&, ui: kui_ui::Ui&, em: f32, ink: kgpui::Hsla, rm: bool) -> kui_ui::El, bool {
    let age, anim = ct.clock.time(0.24, rm);
    let enter = if rm { 1.0 } else { kui_ui::ease(age / 0.24) };
    let exit = if rm { 1.0 } else { kui_ui::standard_ease(age / 0.16) };
    var box = kui_ui::div(ui)
        .relative()
        .flex_row()
        .items_center()
        .justify_center()
        .child(
            kui_ui::text_el(ui, ct.current)
                .relative()
                .top(em * 0.3 * ct.direction * (1.0 - enter))
                .opacity(enter)
                .text_size(em)
                .line_height(17.0)
                .text_color(ink)
                .whitespace_nowrap(),
        );
    if exit < 1.0 && ct.prev_count > 0 {
        var i: i64 = 0;
        while i < ct.prev_count {
            let op = ct.prev[i].opacity * (1.0 - exit);
            if op > 0.005 {
                let off_y = em * (ct.prev[i].offset - 0.3 * ct.direction * exit);
                box = box.child(
                    kui_ui::text_el(ui, ct.prev[i].text)
                        .absolute()
                        .left(0.0)
                        .top(off_y)
                        .opacity(op)
                        .text_size(em)
                        .line_height(17.0)
                        .text_color(ink)
                        .whitespace_nowrap(),
                );
            }
            i += 1;
        }
    }
    return box, anim;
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

fn sync_segments(st: DonutAnimState&, samples: const kui::Sample[:], first: bool, rm: bool) {
    let old_count = st.seg_count;
    var old_segs: DonutSegment[32] = [DonutSegment {}; 32];
    var oi: i64 = 0;
    while oi < old_count {
        old_segs[oi] = st.segments[oi];
        oi += 1;
    }
    let count = min(samples.len, 32);
    st.seg_count = count;
    var i: i64 = 0;
    while i < count {
        let lbl = samples[i].label;
        let amount: f32 = if is_hidden_label(st, lbl) { 0.0 } else { samples[i].value };
        var found: i64 = -1;
        var j: i64 = 0;
        while j < old_count {
            if old_segs[j].key == lbl { found = j; break; }
            j += 1;
        }
        var sw = if found >= 0 {
            old_segs[found].sweep
        } else {
            kui_ui::slide_new(if first { amount } else { 0.0 })
        };
        sw.duration(amount, 0.50, rm);
        st.segments[i].sweep = sw;
        copy_key48(st.segments[i].key, lbl);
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

fn render_donut(
    c: DonutChart&,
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

    let n = min(samples.len, 32);
    let sig = samples_sig(samples);
    let st .= g_donut_anim.get_or_insert(anim_key, DonutAnimState { .. });

    if !st.initialized {
        st.initialized = true;
        st.entrance = kui_ui::phase_clock_new();
        st.entrance.restart(rm);
        st.active = -1;
        st.pinned = -1;
        st.last_sig = sig;
        st.hidden_count = 0;
        var hi: i64 = 0;
        while hi < n {
            if (c.hidden_mask & (1 << hi)) != 0 {
                set_hidden_label(st, samples[hi].label, true);
            }
            st.emphasis[hi] = kui_ui::slide_new(0.0);
            hi += 1;
        }
        sync_segments(st, samples, true, rm);
    } else if st.last_sig != sig {
        st.last_sig = sig;
        st.pinned = -1;
        st.active = -1;
        var ei: i64 = 0;
        while ei < 32 {
            st.emphasis[ei].duration(0.0, 0.26, rm);
            ei += 1;
        }
        sync_segments(st, samples, false, rm);
    }

    // Legend row clicks & hovers (exact plot.rs:308-331, 845-853)
    var legend_hovered: i64 = -1;
    var li: i64 = 0;
    while li < n {
        let lid = kui_ui::eid_index(kui_ui::eid_child(base, "leg"), li);
        let lbl = samples[li].label;
        let is_hid = is_hidden_label(st, lbl);
        if ui.is_hovered(lid) && !is_hid {
            legend_hovered = li;
        }
        if ui.was_clicked(lid) {
            if is_hid {
                set_hidden_label(st, lbl, false);
                sync_segments(st, samples, false, rm);
            } else {
                var vis_cnt: i64 = 0;
                var vi: i64 = 0;
                while vi < n {
                    if !is_hidden_label(st, samples[vi].label) { vis_cnt += 1; }
                    vi += 1;
                }
                // Ignore click on last remaining visible segment (exact plot.rs:312-322)
                if vis_cnt > 1 {
                    set_hidden_label(st, lbl, true);
                    if st.active == li {
                        st.active = -1;
                        st.emphasis[li].duration(0.0, 0.26, rm);
                    }
                    if st.pinned == li {
                        st.pinned = -1;
                    }
                    sync_segments(st, samples, false, rm);
                }
            }
        }
        li += 1;
    }

    // Mirror label-keyed hidden state back onto c.hidden_mask
    var mask: i64 = 0;
    var sum_raw_vis: f32 = 0.0;
    var si: i64 = 0;
    while si < n {
        if is_hidden_label(st, samples[si].label) {
            mask = mask | (1 << si);
        } else {
            sum_raw_vis += samples[si].value;
        }
        si += 1;
    }
    c.hidden_mask = mask;

    // Ring pointer hit testing (exact plot.rs:402-431, annulus 0.31..=0.49)
    var ring_hovered: i64 = -1;
    let cb = ui.bounds_of(canvas_id);
    let plot_hovered = ui.is_hovered(canvas_id);
    let plot_clicked = ui.was_clicked_pointer(canvas_id);
    if n > 0 && sum_raw_vis > 0.0 && cb.size.width > 10.0 && cb.size.height > 10.0 {
        let lx = ui.mouse_pos.x - cb.origin.x;
        let ly = ui.mouse_pos.y - cb.origin.y;
        let inside = lx >= 0.0 && lx <= cb.size.width && ly >= 0.0 && ly <= cb.size.height;
        if inside && (plot_hovered || plot_clicked) {
            let dx = lx - cb.size.width * 0.5;
            let dy = ly - cb.size.height * 0.5;
            let min_dim = min(cb.size.width, cb.size.height);
            let rr = sqrt(dx * dx + dy * dy) / max(1.0, min_dim);
            if rr >= 0.31 && rr <= 0.49 {
                var ang = atan2(dy, dx) + (PI as f32) * 0.5;
                if ang < 0.0 { ang += TAU; }
                let frac = ang / TAU;
                var consumed: f32 = 0.0;
                var hit: i64 = -1;
                var hi: i64 = 0;
                while hi < n {
                    if !is_hidden_label(st, samples[hi].label) {
                        consumed += samples[hi].value;
                        if consumed > frac * sum_raw_vis {
                            hit = hi;
                            break;
                        }
                    }
                    hi += 1;
                }
                if hit < 0 {
                    // Fallback to last visible segment
                    var bi: i64 = n - 1;
                    while bi >= 0 {
                        if !is_hidden_label(st, samples[bi].label) { hit = bi; break; }
                        bi -= 1;
                    }
                }
                if plot_clicked {
                    if hit >= 0 {
                        st.pinned = if st.pinned == hit { -1 } else { hit };
                    } else {
                        st.pinned = -1;
                    }
                }
                ring_hovered = hit;
            } else if plot_clicked {
                st.pinned = -1;
            }
        }
    }

    if st.pinned >= n || (st.pinned >= 0 && is_hidden_label(st, samples[st.pinned].label)) {
        st.pinned = -1;
    }

    var next_active = st.active;
    if legend_hovered >= 0 {
        next_active = legend_hovered;
    } else if ring_hovered >= 0 {
        next_active = ring_hovered;
    } else if !plot_hovered && !ui.is_focused(canvas_id) {
        next_active = st.pinned;
    } else if plot_hovered && ring_hovered < 0 && !ui.is_focused(canvas_id) {
        next_active = st.pinned;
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
            st.pinned = -1;
            next_active = -1;
        }
    }
    if next_active >= n { next_active = -1; }

    // Independent per-slice emphasis transitions (exact plot.rs:510-516)
    if next_active != st.active {
        if st.active >= 0 && st.active < 32 {
            st.emphasis[st.active].duration(0.0, 0.26, rm);
        }
        if next_active >= 0 && next_active < 32 {
            st.emphasis[next_active].duration(1.0, 0.26, rm);
        }
        st.active = next_active;
    }

    let ent_t, ent_act = st.entrance.time(2.45, rm);
    var need_anim = ent_act;

    var seg_vals: f32[32] = [0.0; 32];
    var emp_vals: f32[32] = [0.0; 32];
    var sum_anim: f32 = 0.0;
    si = 0;
    while si < n {
        let sv, sa = st.segments[si].sweep.value(rm);
        let ev, ea = st.emphasis[si].value(rm);
        if sa || ea { need_anim = true; }
        seg_vals[si] = max(0.0, sv);
        emp_vals[si] = kui_ui::clamp01(ev);
        sum_anim += seg_vals[si];
        si += 1;
    }

    let card_w = min(c.width, max(240.0, ui.viewport_w - 32.0));
    let est_canvas_w = max(160.0, card_w - 32.0);
    let draw_w = if cb.size.width > 10.0 { cb.size.width } else { est_canvas_w };
    let draw_h = c.height;
    let ent_val: f32 = if rm { 999.0 } else { ent_t };

    // Draw filled annular polygon wedges (exact plot.rs:981-1035)
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    if sum_anim > 0.0 {
        let ring_dim = min(draw_w, draw_h);
        let cx = draw_w * 0.5;
        let cy = draw_h * 0.5;
        let half_pi = (PI as f32) * 0.5;
        var start_ang: f32 = -half_pi;
        si = 0;
        while si < n {
            let val = seg_vals[si];
            if val <= 0.0 {
                si += 1;
                continue;
            }
            let span = (val / sum_anim) * TAU;
            let gap = min(span * 0.12, 0.016);
            let sf_a = if rm { 1.0 } else { kui_ui::spring_fraction(ent_val, 0.72) };
            let sf_z = if rm { 1.0 } else { kui_ui::spring_fraction(ent_val - 0.04 - si * 0.035, 0.72) };
            let a = -half_pi + (start_ang + half_pi) * sf_a + gap;
            let z = -half_pi + (start_ang + span + half_pi) * sf_z - gap;
            if z > a {
                let weight = emp_vals[si];
                let mid = (a + z) * 0.5;
                let ox = cos(mid) * 3.0 * weight;
                let oy = sin(mid) * 3.0 * weight;
                let steps = max(2, ceil((z - a) * ring_dim / 4.0) as i64);
                let rr_out = (0.47 + 0.02 * weight) * ring_dim;
                let rr_in = 0.31 * ring_dim;
                pb.reset();
                var k: i64 = 0;
                while k <= steps {
                    let ang = a + (z - a) * k / steps;
                    let pt = kui_ui::point(cx + ox + rr_out * cos(ang), cy + oy + rr_out * sin(ang));
                    if k == 0 { pb.move_to(pt); } else { pb.line_to(pt); }
                    k += 1;
                }
                k = steps;
                while k >= 0 {
                    let ang = a + (z - a) * k / steps;
                    pb.line_to(kui_ui::point(cx + ox + rr_in * cos(ang), cy + oy + rr_in * sin(ang)));
                    k -= 1;
                }
                pb.close();
                pb.fill_into(dl, donut_series_color(si));
            }
            start_ang += span;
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

    // Center readout: ChangingText label above, title(grouped) below (exact plot.rs:758-788)
    let center_label: const u8[:] = if next_active >= 0 && next_active < n {
        samples[next_active].label
    } else {
        kui::tr(ui, "Total", "合计")
    };
    changing_text_set(st.readout, center_label, 1.0, rm);
    let readout_el, readout_anim = render_changing_text(st.readout, ui, 12.0, p.secondary, rm);
    if readout_anim { need_anim = true; }
    if need_anim { ui.request_animation_frame(); }

    let center_num: f32 = if next_active >= 0 && next_active < n {
        seg_vals[next_active]
    } else {
        sum_anim
    };

    let ring_box = kui_ui::div(ui)
        .relative()
        .w_full()
        .h(draw_h)
        .child(plot_area)
        .child(
            kui_ui::div(ui)
                .absolute()
                .top(draw_h * 0.5 - 19.0)
                .left(0.0)
                .right(0.0)
                .flex_col()
                .items_center()
                .child(readout_el)
                .child(
                    kui_ui::text_el(ui, format_grouped(center_num))
                        .text_size(15.0)
                        .line_height(20.0)
                        .font_semibold()
                        .text_color(p.ink)
                        .whitespace_nowrap(),
                ),
        );

    // Full-width stacked legend (exact plot.rs:816-861)
    var legend = kui_ui::div(ui).w_full().min_w_0().flex_col().gap(0.0);
    si = 0;
    while si < n {
        let lid = kui_ui::eid_index(kui_ui::eid_child(base, "leg"), si);
        let is_hid = is_hidden_label(st, samples[si].label);
        let pct_i: i64 = if sum_anim > 0.0001 {
            round((100.0 * seg_vals[si]) / sum_anim) as i64
        } else {
            0
        };
        let grouped = format_grouped(samples[si].value);
        let pct_str = str(pct_i, "%");
        let aria_txt = str(samples[si].label, "  ", grouped, "  ", pct_str);
        legend = legend.child(
            kui_ui::div(ui)
                .id_u64(lid)
                .role(kgpui::Role.Button)
                .aria_label(aria_txt)
                .tab_index(0)
                .w_full()
                .h(30.0)
                .rounded(r)
                .hover_bg(p.hover)
                .flex_row()
                .items_center()
                .gap(8.0)
                .opacity(if is_hid { 0.5 } else { 1.0 })
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(
                    kui_ui::div(ui)
                        .size(6.0)
                        .rounded_full()
                        .bg(donut_series_color(si))
                        .flex_none(),
                )
                .child(
                    kui_ui::text_el(ui, samples[si].label)
                        .flex_1()
                        .min_w_0()
                        .text_size(12.0)
                        .line_height(17.0)
                        .text_color(p.ink)
                        .whitespace_nowrap(),
                )
                .child(
                    kui_ui::text_el(ui, grouped)
                        .text_size(12.0)
                        .line_height(17.0)
                        .text_color(p.secondary)
                        .whitespace_nowrap(),
                )
                .child(
                    kui_ui::text_el(ui, pct_str)
                        .w(33.0)
                        .text_right()
                        .text_size(12.0)
                        .line_height(17.0)
                        .text_color(p.secondary)
                        .whitespace_nowrap(),
                ),
        );
        si += 1;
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
        .child(ring_box)
        .child(legend);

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

fn render(c: DonutChart, ui: kui_ui::Ui&, samples: const kui::Sample[:]) -> kui_ui::El {
    var dc = c;
    let empty: (const u8[:])[0] = [];
    let el, _ = render_donut(dc, ui, samples, empty, 0);
    el
}

fn inspected_index(c: const DonutChart&, ui: const kui_ui::Ui&) -> i64 {
    let base = kui_ui::eid_hash(c.id_str);
    let anim_key = kui_ui::eid_index(base, ui.kg_session_id);
    let st = g_donut_anim.get(anim_key);
    if st != null { return st.active; }
    -1
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("demo:donut-chart");
    var period: i64 = 1;
    var hidden_mask: i64 = 0;
    {
        let sr .= ui.state_of(sid);
        if sr.initialized {
            period = max(0, min(2, sr.int_val & 3));
            hidden_mask = (sr.int_val >> 2) & 63;
        }
    }

    period = resolve_range_input(ui, kui_ui::eid_hash("donut-chart-demo"), 3, period);

    let names: (const u8[:])[6] = [
        kui::tr(ui, "Search", "搜索"),
        kui::tr(ui, "Direct", "直接访问"),
        kui::tr(ui, "Newsletter", "通讯订阅"),
        kui::tr(ui, "Referrals", "引荐"),
        kui::tr(ui, "Social", "社交"),
        kui::tr(ui, "Other", "其他"),
    ];
    var samples: kui::Sample[>..] = [];
    var i: i64 = 0;
    while i < 6 {
        let v = if period == 0 { VISITS_WEEK[i] } else if period == 1 { VISITS_MONTH[i] } else { VISITS_YEAR[i] };
        samples.push(kui::sample_new(names[i], v));
        i += 1;
    }

    let range_labels: (const u8[:])[3] = [
        kui::tr(ui, "Week", "周"),
        kui::tr(ui, "Month", "月"),
        kui::tr(ui, "Year", "年"),
    ];
    var dc = new("donut-chart-demo", kui::tr(ui, "Visits by source", "各来源访问量"));
    dc.hidden_mask = hidden_mask;
    let el, next_p = render_donut(dc, ui, samples, range_labels, period, false);
    {
        let sr .= ui.state_of(sid);
        sr.initialized = true;
        sr.int_val = (next_p & 3) | ((dc.hidden_mask & 63) << 2);
    }
    el
}
