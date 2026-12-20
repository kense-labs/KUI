// RangeHistogramSlider — A two-thumb numeric range paired with a histogram of the available values.
// Source-to-source pure-K port of KUI `registry/src/components/range_histogram_slider.rs`,
// `histogram_range_track.rs`, and `extra_story/inputs.rs`.

namespace kui_range_histogram_slider;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.init;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.form_chrome;

struct HistogramRangeChanged {
    changed: bool = false,
    low: f64 = 0.0,
    high: f64 = 0.0,
}

fn histogram(data: const f64[:], min_val: f64, max_val: f64, bins: i64) -> i64[>..] {
    var counts: i64[>..] = [];
    if !is_finite(min_val) || !is_finite(max_val) || !is_finite(max_val - min_val) { return counts; }
    if min_val >= max_val || bins <= 0 || bins > 4096 { return counts; }
    counts.resize(bins, 0);
    let span = max_val - min_val;
    var i: i64 = 0;
    while i < data.len {
        let v = data[i];
        if is_finite(v) && v >= min_val && v <= max_val {
            var idx = floor(((v - min_val) / span) * bins) as i64;
            if idx < 0 { idx = 0; }
            if idx >= bins { idx = bins - 1; }
            counts[idx] += 1;
        }
        i += 1;
    }
    counts
}

struct DragSample {
    t: f32 = 0.0,
    pos: f32 = 0.0,
}

struct RangeHistogramSlider {
    id_str: const u8[:],
    label: const u8[:],
    min_val: f64 = 0.0,
    max_val: f64 = 500.0,
    step: f64 = 5.0,
    low: f64 = 80.0,
    high: f64 = 260.0,
    bin_count: i64 = 32,
    prefix: const u8[:] = "$",
    suffix: const u8[:] = "",
    width: f32 = 390.0,
    // Internal interactive physics & tally state
    drag_thumb: i64 = -1,
    grab_offset: f64 = 0.0,
    pointer_val: f64 = 0.0,
    drag_start_low: f64 = 0.0,
    drag_start_high: f64 = 0.0,
    since_grab: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    since_move: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    linger: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    bubble: kui_ui::Slide = kui_ui::Slide {},
    samples: DragSample[..6] = [],
    tally: kui::RollingValue = kui::RollingValue {},
    prev_in_range: i64 = -1,
}

fn snap_step(min_val: f64, max_val: f64, step: f64, n: f64) -> f64 {
    let raw = min_val + round((n - min_val) / step) * step;
    min(max_val, max(min_val, raw))
}

fn new(id: const u8[:], label: const u8[:], min_val: f64, max_val: f64, step: f64, low: f64, high: f64, bins: i64 = 32) -> RangeHistogramSlider {
    let valid_bounds = is_finite(min_val) && is_finite(max_val) && is_finite(max_val - min_val) && min_val < max_val;
    let mn = if valid_bounds { min_val } else { 0.0 };
    let mx = if valid_bounds { max_val } else { 1.0 };
    let st = if is_finite(step) && step > 0.0 { step } else { 1.0 };
    let raw_lo = if is_finite(low) { low } else { mn };
    let raw_hi = if is_finite(high) { high } else { mx };
    let lo = snap_step(mn, mx, st, raw_lo);
    let hi = max(lo, snap_step(mn, mx, st, raw_hi));
    let safe_bins = clamp(bins, 0, 4096);
    RangeHistogramSlider {
        id_str: id,
        label: label,
        min_val: mn,
        max_val: mx,
        step: st,
        low: lo,
        high: hi,
        bin_count: safe_bins,
        prefix: "$",
        suffix: "",
        width: 390.0,
        drag_thumb: -1,
        grab_offset: 0.0,
        pointer_val: 0.0,
        drag_start_low: lo,
        drag_start_high: hi,
        since_grab: kui_ui::phase_clock_new(),
        since_move: kui_ui::phase_clock_new(),
        linger: kui_ui::phase_clock_new(),
        bubble: kui_ui::slide_new(0.0),
        samples: [],
        tally: kui::rolling_value_new(),
        prev_in_range: -1,
    }
}

fn with_prefix(rhs: RangeHistogramSlider, s: const u8[:]) -> RangeHistogramSlider {
    RangeHistogramSlider { prefix: s, ..rhs }
}

fn with_suffix(rhs: RangeHistogramSlider, s: const u8[:]) -> RangeHistogramSlider {
    RangeHistogramSlider { suffix: s, ..rhs }
}

fn value(rhs: const RangeHistogramSlider&) -> f64, f64 {
    return rhs.low, rhs.high;
}

fn set_low(rhs: RangeHistogramSlider&, v: f64) {
    if !is_finite(v) { return; }
    let snapped = snap_step(rhs.min_val, rhs.max_val, rhs.step, v);
    rhs.low = min(rhs.high, snapped);
}

fn set_high(rhs: RangeHistogramSlider&, v: f64) {
    if !is_finite(v) { return; }
    let snapped = snap_step(rhs.min_val, rhs.max_val, rhs.step, v);
    rhs.high = max(rhs.low, snapped);
}

fn format_number_clean(v: f64) -> u8[>..] {
    var out: u8[>..] = [];
    if !is_finite(v) {
        out.append("0");
        return out;
    }
    let clean = if abs(v) < 0.000000001 { 0.0 } else { v };
    let r = round(clean);
    if abs(clean - r) < 0.000001 {
        format(out, r as i64);
        return out;
    }
    if clean < 0.0 { out.push('-'); }
    let a = abs(clean);
    let ip = floor(a) as i64;
    format(out, ip);
    let frac = round((a - ip) * 10000.0) as i64;
    if frac > 0 {
        out.push('.');
        var digits: u8[4] = ['0', '0', '0', '0'];
        var rem = frac;
        var k: i64 = 3;
        while k >= 0 {
            digits[k] = ('0' + (rem % 10)) as u8;
            rem /= 10;
            k -= 1;
        }
        var last: i64 = 3;
        while last > 0 && digits[last] == '0' { last -= 1; }
        var j: i64 = 0;
        while j <= last {
            out.push(digits[j]);
            j += 1;
        }
    }
    out
}

fn display_value(prefix: const u8[:], suffix: const u8[:], v: f64) -> u8[>..] {
    var out: u8[>..] = [];
    out.append(prefix);
    let r = round(v);
    if prefix == "$" && abs(v - r) < 0.000001 {
        let iv = r as i64;
        if iv < 0 { out.push('-'); }
        let digits = str(abs(iv));
        var i: i64 = 0;
        while i < digits.len {
            if i > 0 && ((digits.len - i) % 3) == 0 { out.push(','); }
            out.push(digits[i]);
            i += 1;
        }
    } else {
        out.append(format_number_clean(v));
    }
    out.append(suffix);
    out
}

fn format_price(prefix: const u8[:], v: f64) -> u8[>..] {
    display_value(prefix, "", v)
}

fn count_in_range(data: const f64[:], low: f64, high: f64) -> i64 {
    var n: i64 = 0;
    var i: i64 = 0;
    while i < data.len {
        let v = data[i];
        if is_finite(v) && v >= low && v <= high { n += 1; }
        i += 1;
    }
    n
}

fn count_in_range(rhs: const RangeHistogramSlider&, data: const f64[:]) -> i64 {
    count_in_range(data, rhs.low, rhs.high)
}

fn snap_to_bin(rhs: const RangeHistogramSlider&, value: f64) -> f64 {
    if rhs.bin_count <= 0 { return value; }
    let span = rhs.max_val - rhs.min_val;
    if span <= 0.0 { return value; }
    let bin_w = span / rhs.bin_count;
    rhs.min_val + round((value - rhs.min_val) / bin_w) * bin_w
}

fn stop_for(rhs: const RangeHistogramSlider&, n: f64, is_hi: bool) -> f64 {
    let lo_b = if is_hi { rhs.low } else { rhs.min_val };
    let hi_b = if is_hi { rhs.max_val } else { rhs.high };
    min(hi_b, max(lo_b, n))
}

fn place_drag_pos(rhs: const RangeHistogramSlider&, n: f64, is_hi: bool, rail_w: f32, rm: bool) -> f32 {
    let stop = rhs.stop_for(n, is_hi);
    let span = max(0.0001, rhs.max_val - rhs.min_val);
    let w = max(1.0, rail_w as f64);
    let outside = (n - stop) / span * w;
    let resist: f64 = if rm {
        0.0
    } else {
        outside * 0.55 / (1.0 + abs(outside) * 0.55 / 9.0)
    };
    (((stop - rhs.min_val) / span) + resist / w) as f32
}

fn apply_thumb_value(rhs: RangeHistogramSlider&, n: f64, is_hi: bool) -> bool {
    let stepped = snap_step(rhs.min_val, rhs.max_val, rhs.step, n);
    if is_hi {
        let nv = min(rhs.max_val, max(rhs.low, stepped));
        if abs(nv - rhs.high) > 0.000001 {
            rhs.high = nv;
            return true;
        }
    } else {
        let nv = min(rhs.high, max(rhs.min_val, stepped));
        if abs(nv - rhs.low) > 0.000001 {
            rhs.low = nv;
            return true;
        }
    }
    false
}

fn push_sample(rhs: RangeHistogramSlider&, t: f32, pos: f32) {
    if rhs.samples.len >= 6 {
        var k: i64 = 0;
        while k + 1 < rhs.samples.len {
            rhs.samples[k] = rhs.samples[k + 1];
            k += 1;
        }
        rhs.samples[rhs.samples.len - 1] = DragSample { t: t, pos: pos };
    } else {
        rhs.samples.push(DragSample { t: t, pos: pos });
    }
}

fn render(rhs: RangeHistogramSlider&, ui: kui_ui::Ui&, data: const f64[:]) -> kui_ui::El, HistogramRangeChanged {
    let p = kui::paint_get();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash(rhs.id_str);
    let chart_id = kui_ui::eid_child(base, "chart");
    let track_id = kui_ui::eid_child(base, "track");
    let thumb0_id = kui_ui::eid_child(base, "thumb0");
    let thumb1_id = kui_ui::eid_child(base, "thumb1");
    let readout_id = kui_ui::eid_child(base, "histogram-readout");
    let anim_id = kui_ui::eid_child(base, "anim");

    let span = max(0.0001, rhs.max_val - rhs.min_val);
    let tb = ui.bounds_of(track_id);
    let cb = ui.bounds_of(chart_id);
    let eff_w = min(rhs.width, max(200.0, ui.viewport_w - 32.0));
    let rail_w: f32 = if tb.size.width > 24.0 { tb.size.width - 22.0 } else { max(120.0, eff_w - 22.0) };
    let rail_left: f32 = tb.origin.x + 11.0;

    var changed = false;
    var released_thumb: i64 = -1;
    var release_vel: f32 = 0.0;

    // Ensure slides initialized before event processing so grab-offset reads exact visual thumb position
    {
        let st .= ui.state_of(anim_id);
        if !st.initialized {
            st.initialized = true;
            st.primary_slide = kui_ui::slide_snappy(((rhs.low - rhs.min_val) / span) as f32);
            st.secondary_slide = kui_ui::slide_snappy(((rhs.high - rhs.min_val) / span) as f32);
        }
    }

    // Process pointer events directly for chart MouseDown, track/thumb drag, momentum release, and cancel
    var ei: i64 = 0;
    while ei < ui.events.len {
        let uev = ui.events[ei];
        if uev.kind == kui_ui::UiEventKind.MouseDown && uev.button == 1 {
            let pt = kui_ui::point(uev.x, uev.y);
            let in_track = tb.size.width > 24.0 && tb.contains(pt);
            let in_chart = cb.size.width > 24.0 && cb.contains(pt);
            if in_track {
                let raw_f = ((uev.x - rail_left) / max(1.0, rail_w)) as f64;
                let n = rhs.min_val + raw_f * span;
                let t0b = ui.bounds_of(thumb0_id);
                let t1b = ui.bounds_of(thumb1_id);
                var is_hi = abs(rhs.high - n) < abs(rhs.low - n);
                if t1b.contains(pt) { is_hi = true; }
                else if t0b.contains(pt) { is_hi = false; }
                rhs.drag_thumb = if is_hi { 1 } else { 0 };
                rhs.drag_start_low = rhs.low;
                rhs.drag_start_high = rhs.high;
                rhs.since_grab.restart(false);
                rhs.since_move.restart(false);
                rhs.samples.resize(0);

                var vis_norm: f32 = if is_hi { ((rhs.high - rhs.min_val) / span) as f32 } else { ((rhs.low - rhs.min_val) / span) as f32 };
                {
                    let st .= ui.state_of(anim_id);
                    if is_hi { let v, _ = st.secondary_slide.value(rm); vis_norm = v; }
                    else { let v, _ = st.primary_slide.value(rm); vis_norm = v; }
                }
                let visible = rhs.min_val + vis_norm * span;
                let dist_px = (n - visible) / span * max(1.0, rail_w as f64);
                if abs(dist_px) <= 11.0 {
                    let edge = rhs.stop_for(visible, is_hi);
                    let stretch = clamp((visible - edge) / span * max(1.0, rail_w as f64), -8.99, 8.99);
                    let uncomp = stretch / (0.55 * (1.0 - abs(stretch) / 9.0));
                    rhs.grab_offset = n - edge - uncomp / max(1.0, rail_w as f64) * span;
                } else {
                    rhs.grab_offset = 0.0;
                }
                rhs.pointer_val = n - rhs.grab_offset;
                let drag_p = rhs.place_drag_pos(rhs.pointer_val, is_hi, rail_w, rm);
                {
                    let st .= ui.state_of(anim_id);
                    if is_hi { st.secondary_slide.reset(drag_p); }
                    else { st.primary_slide.reset(drag_p); }
                }
                rhs.push_sample(0.0, drag_p);
                ui.set_focus(if is_hi { thumb1_id } else { thumb0_id }, false);
                if rhs.apply_thumb_value(rhs.pointer_val, is_hi) { changed = true; }
            } else if in_chart {
                let cw = cb.size.width - 22.0;
                let frac = kui_ui::clamp01((uev.x - (cb.origin.x + 11.0)) / max(1.0, cw)) as f64;
                let raw_v = rhs.min_val + frac * span;
                let snapped_bin = rhs.snap_to_bin(raw_v);
                let is_hi = abs(rhs.high - raw_v) < abs(rhs.low - raw_v);
                ui.set_focus(if is_hi { thumb1_id } else { thumb0_id }, false);
                if rhs.apply_thumb_value(snapped_bin, is_hi) { changed = true; }
            }
        } else if uev.kind == kui_ui::UiEventKind.MouseMove && rhs.drag_thumb >= 0 && tb.size.width > 24.0 {
            let is_hi = rhs.drag_thumb == 1;
            let raw_f = ((uev.x - rail_left) / max(1.0, rail_w)) as f64;
            let n = rhs.min_val + raw_f * span - rhs.grab_offset;
            rhs.pointer_val = n;
            let drag_p = rhs.place_drag_pos(n, is_hi, rail_w, rm);
            {
                let st .= ui.state_of(anim_id);
                if is_hi { st.secondary_slide.reset(drag_p); }
                else { st.primary_slide.reset(drag_p); }
            }
            rhs.push_sample(rhs.since_grab.age(false), drag_p);
            rhs.since_move.restart(false);
            if rhs.apply_thumb_value(n, is_hi) { changed = true; }
        } else if ((uev.kind == kui_ui::UiEventKind.MouseUp && uev.button == 1) || uev.cancelled) && rhs.drag_thumb >= 0 {
            let is_hi = rhs.drag_thumb == 1;
            let cancelled = uev.cancelled;
            var vel: f32 = 0.0;
            if rhs.samples.len >= 2 {
                let s0 = rhs.samples[0];
                let s1 = rhs.samples[rhs.samples.len - 1];
                if s1.t - s0.t > 0.008 && rhs.since_move.age(false) < 0.060 {
                    vel = (s1.pos - s0.pos) / (s1.t - s0.t);
                }
            }
            if cancelled {
                rhs.low = rhs.drag_start_low;
                rhs.high = rhs.drag_start_high;
            } else {
                let coarse = rail_w * rhs.step / span >= 12.0;
                if coarse && !rm {
                    let proj = clamp(0.099 * (vel as f64) * span, -rhs.step, rhs.step);
                    if rhs.apply_thumb_value(rhs.pointer_val + proj, is_hi) { changed = true; }
                }
                let cur_v = if is_hi { rhs.high } else { rhs.low };
                if rhs.apply_thumb_value(rhs.snap_to_bin(cur_v), is_hi) { changed = true; }
            }
            released_thumb = rhs.drag_thumb;
            release_vel = if cancelled || rm { 0.0 } else { vel };
            rhs.drag_thumb = -1;
            rhs.linger.restart(rm);
        }
        ei += 1;
    }

    // Keyboard navigation on focused thumbs (including Shift 10x step)
    let f0 = ui.is_focused(thumb0_id);
    let f1 = ui.is_focused(thumb1_id);
    if f0 || f1 {
        let is_hi = f1;
        var ki: i64 = 0;
        while ki < ui.events.len {
            let kev = ui.events[ki];
            if kev.kind == kui_ui::UiEventKind.KeyDown {
                let k = ui.event_key_name(kev);
                let mult: f64 = if kev.shift { 10.0 } else { 1.0 };
                let cur = if is_hi { rhs.high } else { rhs.low };
                var next = cur;
                var hit = false;
                if k == "Left" || k == "Down" { next = cur - rhs.step * mult; hit = true; }
                else if k == "Right" || k == "Up" { next = cur + rhs.step * mult; hit = true; }
                else if k == "Home" { next = rhs.min_val; hit = true; }
                else if k == "End" { next = rhs.max_val; hit = true; }
                if hit {
                    if rhs.apply_thumb_value(next, is_hi) { changed = true; }
                }
            }
            ki += 1;
        }
    }

    let tf0 = ((rhs.low - rhs.min_val) / span) as f32;
    let tf1 = ((rhs.high - rhs.min_val) / span) as f32;
    var f_lo = tf0;
    var f_hi = tf1;
    var need_anim = false;
    {
        let st .= ui.state_of(anim_id);
        if released_thumb == 0 {
            st.primary_slide.release(tf0, release_vel, 0.26, rm);
        } else if rhs.drag_thumb != 0 {
            st.primary_slide.duration(tf0, 0.26, rm);
        }
        if released_thumb == 1 {
            st.secondary_slide.release(tf1, release_vel, 0.26, rm);
        } else if rhs.drag_thumb != 1 {
            st.secondary_slide.duration(tf1, 0.26, rm);
        }
        let v0, a0 = st.primary_slide.value(rm);
        let v1, a1 = st.secondary_slide.value(rm);
        f_lo = v0;
        f_hi = v1;
        if a0 || a1 { need_anim = true; }
    }

    let _, linger_act = rhs.linger.time(0.70, rm);
    let want_bubble = rhs.drag_thumb >= 0;
    rhs.bubble.duration(if want_bubble { 1.0 } else { 0.0 }, if want_bubble { 0.26 } else { 0.16 }, rm);
    let lift_val, bub_act = rhs.bubble.value(rm);
    let lift = kui_ui::clamp01(lift_val);
    if (need_anim || linger_act || bub_act) && !rm { ui.request_animation_frame(); }

    let cl_lo = kui_ui::clamp01(f_lo);
    let cl_hi = kui_ui::clampf(f_hi, cl_lo, 1.0);

    // Header
    let lo_disp = display_value(rhs.prefix, rhs.suffix, rhs.low);
    let hi_disp = display_value(rhs.prefix, rhs.suffix, rhs.high);
    var range_str: u8[>..] = [];
    range_str.append(lo_disp);
    range_str.append(" – ");
    range_str.append(hi_disp);

    let header = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .items_end()
        .justify_between()
        .gap(16.0)
        .child(kui_ui::text_el(ui, rhs.label).text_size(14.0).line_height(20.0).font_medium().text_color(p.ink))
        .child(
            kui_ui::text_el(ui, range_str)
                .id_u64(readout_id)
                .text_size(14.0).line_height(20.0).text_color(p.secondary)
                .whitespace_nowrap().flex_none()
        );

    // Histogram bars (per-bin partial selection using exact left spacer + selected fill)
    let bins = histogram(data, rhs.min_val, rhs.max_val, rhs.bin_count);
    var largest: i64 = 0;
    var ci: i64 = 0;
    while ci < bins.len {
        if bins[ci] > largest { largest = bins[ci]; }
        ci += 1;
    }

    var bars = kui_ui::div(ui)
        .id_u64(chart_id)
        .relative()
        .w_full()
        .h(76.0)
        .px_pad(11.0)
        .flex_row()
        .items_end()
        .gap(2.0)
        .cursor_pointer();

    let n_bins = bins.len;
    let bin_w_val = if n_bins > 0 { span / n_bins } else { 1.0 };
    var bi: i64 = 0;
    while bi < n_bins {
        let count_v = bins[bi];
        let b_start = rhs.min_val + bi * bin_w_val;
        let sel_s = kui_ui::clamp01(((rhs.low - b_start) / bin_w_val) as f32);
        let sel_e = kui_ui::clamp01(((rhs.high - b_start) / bin_w_val) as f32);
        let h_px: f32 = if count_v == 0 || largest == 0 {
            0.0
        } else {
            max(76.0 * 0.04, (count_v as f32) / largest * 76.0)
        };
        var bar = kui_ui::div(ui)
            .relative()
            .overflow_hidden()
            .flex_1()
            .min_w(0.0)
            .h(h_px)
            .rounded_tl(3.0)
            .rounded_tr(3.0)
            .rounded_bl(1.0)
            .rounded_br(1.0)
            .bg(p.ink.opacity(0.11))
            .flex_row();
        if sel_e > sel_s {
            if sel_s > 0.0001 {
                bar = bar.child(kui_ui::div(ui).w_pct(sel_s).h_full().flex_none());
            }
            bar = bar.child(
                kui_ui::div(ui)
                    .w_pct(sel_e - sel_s)
                    .h_full()
                    .flex_none()
                    .bg(p.bright)
            );
        }
        bars = bars.child(bar);
        bi += 1;
    }

    // Active vertical drag guide
    if rhs.drag_thumb >= 0 {
        let gf = if rhs.drag_thumb == 1 { f_hi } else { f_lo };
        bars = bars.child(
            kui_ui::div(ui)
                .absolute()
                .top(0.0)
                .bottom(-14.0)
                .left(11.0 + gf * rail_w)
                .w(1.0)
                .bg(p.ink.opacity(0.40))
        );
    }

    // Dual-handle track (h=32px, rail h=4px at top=14px, thumbs scale up 1.14x while dragging)
    let side0: f32 = if rhs.drag_thumb == 0 { 22.0 * (1.0 + 0.14 * lift) } else { 22.0 };
    let side1: f32 = if rhs.drag_thumb == 1 { 22.0 * (1.0 + 0.14 * lift) } else { 22.0 };
    let fv0 = ui.is_focus_visible(thumb0_id);
    let fv1 = ui.is_focus_visible(thumb1_id);

    var thumb0 = kui_ui::div(ui)
        .id_u64(thumb0_id)
        .role(kgpui::Role.Slider)
        .aria_label(rhs.label)
        .aria_value(lo_disp)
        .aria_numeric_value(rhs.low)
        .aria_min_numeric_value(rhs.min_val)
        .aria_max_numeric_value(rhs.high)
        .aria_numeric_value_step(rhs.step)
        .tab_index(0)
        .absolute()
        .top(16.0 - side0 * 0.5)
        .left(f_lo * rail_w - side0 * 0.5)
        .size(side0)
        .rounded_full()
        .bg(p.panel)
        .shadow_sm()
        .cursor_pointer()
        .focus_ring(p.focus);
    if fv0 { thumb0 = thumb0.border_2().border_color(p.focus); }
    else { thumb0 = thumb0.border_1().border_color(p.faint); }

    var thumb1 = kui_ui::div(ui)
        .id_u64(thumb1_id)
        .role(kgpui::Role.Slider)
        .aria_label(rhs.label)
        .aria_value(hi_disp)
        .aria_numeric_value(rhs.high)
        .aria_min_numeric_value(rhs.low)
        .aria_max_numeric_value(rhs.max_val)
        .aria_numeric_value_step(rhs.step)
        .tab_index(0)
        .absolute()
        .top(16.0 - side1 * 0.5)
        .left(f_hi * rail_w - side1 * 0.5)
        .size(side1)
        .rounded_full()
        .bg(p.panel)
        .shadow_sm()
        .cursor_pointer()
        .focus_ring(p.focus);
    if fv1 { thumb1 = thumb1.border_2().border_color(p.focus); }
    else { thumb1 = thumb1.border_1().border_color(p.faint); }

    let rail = kui_ui::div(ui)
        .relative()
        .w_full()
        .h(32.0)
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(0.0)
                .top(14.0)
                .w_full()
                .h(4.0)
                .rounded_full()
                .bg(p.hover)
        )
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(cl_lo * rail_w)
                .top(14.0)
                .w(max(0.0, (cl_hi - cl_lo) * rail_w))
                .h(4.0)
                .rounded_full()
                .bg(p.bright)
        )
        .child(thumb0)
        .child(thumb1);

    let track_wrap = kui_ui::div(ui)
        .id_u64(track_id)
        .relative()
        .mt(-14.0)
        .w_full()
        .h(32.0)
        .px_pad(11.0)
        .cursor_pointer()
        .child(rail);

    let in_range = count_in_range(data, rhs.low, rhs.high);
    let tally_dir: f32 = if rhs.prev_in_range >= 0 && in_range < rhs.prev_in_range { -1.0 } else { 1.0 };
    rhs.prev_in_range = in_range;
    let tally_el = kui::rolling_value_label(rhs.tally, ui, str(in_range), tally_dir)
        .text_size(13.0).font_medium().text_color(p.ink);

    let footer = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "Stays in Lisbon in this range", "里斯本符合该价格区间的房源"))
                .text_size(13.0)
                .text_color(p.secondary)
        )
        .child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(4.0)
                .flex_none()
                .child(tally_el)
                .child(kui_ui::text_el(ui, str(kui::tr(ui, "of", "/"), " ", data.len)).text_size(13.0).text_color(p.secondary).whitespace_nowrap())
        );

    let el = kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .max_w(eff_w)
        .flex_col()
        .gap(12.0)
        .child(header)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_col()
                .child(bars)
                .child(track_wrap)
        )
        .child(footer);

    return el, HistogramRangeChanged { changed: changed, low: rhs.low, high: rhs.high };
}

var g_rhs_demo: RangeHistogramSlider = RangeHistogramSlider { id_str: "kui-range-histogram", label: "Price per night", .. };

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let w_px: f32 = min(390.0, max(260.0, ui.viewport_w - 32.0));
    if ui.begin_demo("demo:range-histogram-slider", false) {
        g_rhs_demo = new("kui-range-histogram", "Price per night", 0.0, 500.0, 5.0, 80.0, 260.0, 32);
    }
    g_rhs_demo.label = kui::tr(ui, "Price per night", "每晚价格");
    g_rhs_demo.width = w_px;

    // Exact upstream deterministic 480-stay Lisbon distribution from extra_story/inputs.rs
    var data: f64[>..] = [];
    for i in 0..480 {
        let a = ((i * 37 % 149) as f64) / 149.0;
        let b = ((i * 83 % 157) as f64) / 157.0;
        data.push(round((a + b) * 210.0));
    }

    let el, _ = g_rhs_demo.render(ui, data);

    kui_ui::div(ui)
        .w_full()
        .max_w(390.0)
        .px_pad(16.0)
        .flex_col()
        .items_center()
        .child(el)
}
