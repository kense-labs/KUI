// Slider — Single and two-ended sliders with independent, non-crossing keyboard stops,
// detent normalization, Shift 10x step, numeric ARIA, direct-touch velocity momentum,
// grab-offset inversion, RollingValue readouts, and elastic overscroll.
// Exact 1:1 port of KUI `registry/src/components/slider.rs` & `family_story/forms.rs`.

namespace kui_slider;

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
import primitives.direct_touch;
import primitives.form_chrome;

struct SlideValue {
    low: f64,
    high: f64 = 0.0,
    has_high: bool = false,
}

struct Slider {
    id_str: const u8[:],
    label: const u8[:],
    min_val: f64 = 0.0,
    max_val: f64 = 100.0,
    step: f64 = 1.0,
    value: SlideValue = SlideValue { low: 50.0, high: 50.0, has_high: false },
    prefix: const u8[:] = "",
    suffix: const u8[:] = "",
    width: f32 = 420.0,
    rolling_readout: kui::RollingValue = kui::RollingValue {},
    rolling_b0: kui::RollingValue = kui::RollingValue {},
    rolling_b1: kui::RollingValue = kui::RollingValue {},
    prev_low: f64 = 50.0,
    prev_high: f64 = 50.0,
    vel: kui::VelocityTracker = kui::VelocityTracker {},
    detents: f64[..64] = [],
}

fn snap_to_step(min_v: f64, max_v: f64, step: f64, raw: f64) -> f64 {
    let steps = round((raw - min_v) / step);
    let snapped = clamp(min_v + steps * step, min_v, max_v);
    var clean = round(snapped * 100000000.0) / 100000000.0;
    if abs(clean) < 0.000000005 { clean = 0.0; }
    clean
}

fn snap_step(s: const Slider&, raw: f64) -> f64 {
    snap_to_step(s.min_val, s.max_val, s.step, raw)
}

fn normalize_detents(min_v: f64, max_v: f64, step: f64, raw: const f64[:]) -> f64[..64] {
    var out: f64[..64] = [];
    var i: i64 = 0;
    while i < raw.len {
        let v = raw[i];
        if is_finite(v) && v >= min_v && v <= max_v {
            let sv = snap_to_step(min_v, max_v, step, v);
            var dup = false;
            var j: i64 = 0;
            while j < out.len {
                if abs(out[j] - sv) < 0.000001 { dup = true; break; }
                j += 1;
            }
            if !dup && out.len < 64 { out.push(sv); }
        }
        i += 1;
    }
    // Simple insertion sort so detents are in ascending order
    var a: i64 = 1;
    while a < out.len {
        let key = out[a];
        var b = a - 1;
        while b >= 0 && out[b] > key {
            out[b + 1] = out[b];
            b -= 1;
        }
        out[b + 1] = key;
        a += 1;
    }
    out
}

fn new(id: const u8[:], label: const u8[:], min_val: f64, max_val: f64, step: f64, val: SlideValue) -> Slider {
    let clean_min = if is_finite(min_val) { min_val } else { 0.0 };
    let clean_max = if is_finite(max_val) && max_val > clean_min { max_val } else { clean_min + 100.0 };
    let clean_step = if is_finite(step) && step > 0.0 { step } else { 1.0 };
    let raw_lo = if is_finite(val.low) { val.low } else { clean_min };
    let lo = snap_to_step(clean_min, clean_max, clean_step, raw_lo);
    let raw_hi = if val.has_high && is_finite(val.high) { val.high } else { lo };
    let hi = if val.has_high { max(lo, snap_to_step(clean_min, clean_max, clean_step, raw_hi)) } else { lo };
    Slider {
        id_str: id,
        label: label,
        min_val: clean_min,
        max_val: clean_max,
        step: clean_step,
        value: SlideValue { low: lo, high: hi, has_high: val.has_high },
        prefix: "",
        suffix: "",
        width: 420.0,
        rolling_readout: kui::rolling_value_new(),
        rolling_b0: kui::rolling_value_new(),
        rolling_b1: kui::rolling_value_new(),
        prev_low: lo,
        prev_high: hi,
        vel: kui::VelocityTracker {},
        detents: [],
    }
}

fn with_prefix(s: Slider, prefix: const u8[:]) -> Slider {
    Slider { prefix: prefix, ..s }
}

fn with_suffix(s: Slider, suffix: const u8[:]) -> Slider {
    Slider { suffix: suffix, ..s }
}

fn value(s: const Slider&) -> SlideValue {
    s.value
}

fn set_low(s: Slider&, v: f64) -> bool {
    if !is_finite(v) { return false; }
    let hi_lim = if s.value.has_high { s.value.high } else { s.max_val };
    let next = min(hi_lim, max(s.min_val, snap_step(s, v)));
    if abs(next - s.value.low) > 0.000001 {
        s.prev_low = s.value.low;
        s.value.low = next;
        if !s.value.has_high { s.value.high = next; }
        return true;
    }
    false
}

fn set_high(s: Slider&, v: f64) -> bool {
    if !s.value.has_high || !is_finite(v) { return false; }
    let next = min(s.max_val, max(s.value.low, snap_step(s, v)));
    if abs(next - s.value.high) > 0.000001 {
        s.prev_high = s.value.high;
        s.value.high = next;
        return true;
    }
    false
}

fn set_detents(s: Slider&, raw_detents: const f64[:]) {
    s.detents = normalize_detents(s.min_val, s.max_val, s.step, raw_detents);
}

fn with_detents(s: Slider, raw_detents: const f64[:]) -> Slider {
    var out = s;
    out.set_detents(raw_detents);
    out
}

// Preserves '-' for negative fractions (-1 < v < 0, e.g. -0.5 -> "-0.5").
fn format_slider_val(prefix: const u8[:], suffix: const u8[:], v: f64) -> u8[>..] {
    var out: u8[>..] = [];
    let clean = if is_finite(v) { v } else { 0.0 };
    let v100 = round(clean * 100.0) as i64;
    let neg = v100 < 0;
    let mag100 = if neg { -v100 } else { v100 };
    let whole = mag100 / 100;
    let frac = mag100 % 100;

    if neg { out.push('-'); }
    out.append(prefix);
    let digits = str(whole);
    if prefix == "$" {
        var i: i64 = 0;
        while i < digits.len {
            if i > 0 && ((digits.len - i) % 3) == 0 { out.push(','); }
            out.push(digits[i]);
            i += 1;
        }
    } else {
        out.append(digits);
    }
    if frac != 0 {
        if frac % 10 == 0 {
            format(out, ".", frac / 10);
        } else if frac < 10 {
            format(out, ".0", frac);
        } else {
            format(out, ".", frac);
        }
    }
    out.append(suffix);
    out
}

fn slider_elastic(outside: f64, rm: bool) -> f64 {
    if rm { return 0.0; }
    outside * 0.55 / (1.0 + abs(outside) * 0.55 / 9.0)
}

fn slider_invert_elastic(res: f64) -> f64 {
    let clamped = clamp(res, -8.5, 8.5);
    let denom = 0.55 * (1.0 - abs(clamped) / 9.0);
    if denom <= 0.001 { return clamped / 0.55; }
    clamped / denom
}

fn render(s: Slider&, ui: kui_ui::Ui&, detents_in: const f64[:] = []) -> kui_ui::El, bool {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash(s.id_str);
    let track_id = kui_ui::eid_child(base, "track");
    let thumb0_id = kui_ui::eid_child(base, "thumb0");
    let thumb1_id = kui_ui::eid_child(base, "thumb1");
    let drag_id = kui_ui::eid_child(base, "drag");
    let grab_id = kui_ui::eid_child(base, "grab");
    let pos0_id = kui_ui::eid_child(base, "pos0");
    let pos1_id = kui_ui::eid_child(base, "pos1");

    let active_detents: f64[..64] = if detents_in.len > 0 {
        normalize_detents(s.min_val, s.max_val, s.step, detents_in)
    } else {
        normalize_detents(s.min_val, s.max_val, s.step, s.detents)
    };

    let span = max(0.0001, s.max_val - s.min_val);
    let tb = ui.bounds_of(track_id);
    let rail_w: f32 = if tb.size.width > 24.0 { tb.size.width - 22.0 } else { max(80.0, s.width - 22.0) };
    let rail_left: f32 = tb.origin.x + 11.0;

    // Load drag state: int_val = -1 (none), 0 (low), 1 (high); float_val = last_thumb
    var drag_thumb: i64 = -1;
    var last_thumb: i64 = 0;
    var grab_offset: f32 = 0.0;
    var last_ptr_f: f32 = 0.0;
    var last_vel_f: f32 = 0.0;
    {
        let ds .= ui.state_of(drag_id);
        if !ds.initialized {
            ds.initialized = true;
            ds.int_val = -1;
            ds.float_val = 0.0;
        }
        drag_thumb = ds.int_val;
        last_thumb = round(ds.float_val) as i64;
    }
    {
        let gs .= ui.state_of(grab_id);
        grab_offset = gs.float_val;
        last_ptr_f = gs.float_val2;
        last_vel_f = gs.scroll_x;
    }

    var changed = false;
    var active_stretch_frac: f32 = -999.0;
    var released_thumb: i64 = -1;
    var release_vel: f32 = 0.0;
    let prev_low_snapshot = s.value.low;
    let prev_high_snapshot = s.value.high;

    let pressing_slider = ui.mouse_down_left && (ui.dragging_eid == track_id || ui.dragging_eid == thumb0_id || ui.dragging_eid == thumb1_id);
    let clicked_slider = ui.was_clicked(track_id) || ui.was_clicked(thumb0_id) || ui.was_clicked(thumb1_id);

    if (pressing_slider || clicked_slider) && tb.size.width > 24.0 {
        let raw_f = ((ui.mouse_pos.x - rail_left) / max(1.0, rail_w)) as f64;
        let raw_v_initial = s.min_val + raw_f * span;

        if drag_thumb < 0 {
            if ui.dragging_eid == thumb1_id && s.value.has_high {
                drag_thumb = 1;
            } else if ui.dragging_eid == thumb0_id {
                drag_thumb = 0;
            } else if s.value.has_high && abs(s.value.high - raw_v_initial) < abs(s.value.low - raw_v_initial) {
                drag_thumb = 1;
            } else {
                drag_thumb = 0;
            }
            last_thumb = drag_thumb;

            // Focus active thumb on pointer capture (matches Rust slider.rs:216)
            ui.set_focus(if drag_thumb == 1 { thumb1_id } else { thumb0_id }, false);

            // Compute grab-offset inversion so re-grabbing mid-return from overscroll never jumps!
            let pid = if drag_thumb == 1 { pos1_id } else { pos0_id };
            var cur_disp_f: f32 = raw_f as f32;
            {
                let ps .= ui.state_of(pid);
                if ps.initialized {
                    let pv, _ = ps.primary_slide.value(rm);
                    cur_disp_f = pv;
                }
            }
            let is_thumb_hit = (drag_thumb == 0 && ui.dragging_eid == thumb0_id)
                || (drag_thumb == 1 && ui.dragging_eid == thumb1_id);
            if is_thumb_hit {
                let is_hi = drag_thumb == 1 && s.value.has_high;
                let lo_f = (((if is_hi { s.value.low } else { s.min_val }) - s.min_val) / span) as f32;
                let hi_f = (((if is_hi { s.max_val } else if s.value.has_high { s.value.high } else { s.max_val }) - s.min_val) / span) as f32;
                let clamped_disp = clamp(cur_disp_f, lo_f, hi_f);
                let overscroll_px = (cur_disp_f - clamped_disp) * rail_w;
                let eff_f = if abs(overscroll_px) > 0.01 {
                    clamped_disp + slider_invert_elastic(overscroll_px) / max(1.0, rail_w)
                } else {
                    cur_disp_f
                };
                grab_offset = (eff_f - raw_f) as f32;
            } else {
                grab_offset = 0.0;
            }
            s.vel.begin_drag(raw_f as f32);
            last_ptr_f = raw_f as f32;
            last_vel_f = 0.0;
        } else {
            s.vel.update_drag(raw_f as f32);
            let dt_vel = (raw_f as f32) - last_ptr_f;
            last_ptr_f = raw_f as f32;
            last_vel_f = if abs(s.vel.velocity) > 0.001 { s.vel.velocity } else { dt_vel * 60.0 };
        }

        let eff_f = raw_f + grab_offset;
        let raw_v = s.min_val + eff_f * span;

        // Only snap to detents when pointer is INSIDE [min_val, max_val] (matches Rust slider.rs!)
        var target_v = raw_v;
        if active_detents.len > 0 && raw_v >= s.min_val && raw_v <= s.max_val {
            let tol = span * 8.0 / max(1.0, rail_w);
            var best_d = tol + 1.0;
            var di: i64 = 0;
            while di < active_detents.len {
                let dv = active_detents[di];
                let d = abs(dv - raw_v);
                if d <= tol && d < best_d {
                    best_d = d;
                    target_v = dv;
                }
                di += 1;
            }
        }

        let is_high = drag_thumb == 1 && s.value.has_high;
        let stop_lo = if is_high { s.value.low } else { s.min_val };
        let stop_hi = if is_high { s.max_val } else if s.value.has_high { s.value.high } else { s.max_val };
        let clamped_stop = min(stop_hi, max(stop_lo, target_v));

        // Elastic overscroll past stop (disabled under reduced motion)
        let outside = (target_v - clamped_stop) / span * rail_w;
        let resistance = slider_elastic(outside, rm);
        active_stretch_frac = (((clamped_stop - s.min_val) / span) + resistance / max(1.0, rail_w)) as f32;

        let snapped = min(stop_hi, max(stop_lo, snap_step(s, target_v)));
        if is_high {
            if abs(snapped - s.value.high) > 0.000001 {
                s.value.high = snapped;
                changed = true;
            }
        } else {
            if abs(snapped - s.value.low) > 0.000001 {
                s.value.low = snapped;
                if !s.value.has_high { s.value.high = snapped; }
                changed = true;
            }
        }

        if !pressing_slider {
            released_thumb = drag_thumb;
            release_vel = s.vel.end_drag();
            if abs(release_vel) < 0.001 { release_vel = last_vel_f; }
            drag_thumb = -1;
            grab_offset = 0.0;
            let ds .= ui.state_of(drag_id);
            ds.clock.restart(rm);
        }
    } else if !ui.mouse_down_left && drag_thumb >= 0 {
        released_thumb = drag_thumb;
        release_vel = s.vel.end_drag();
        if abs(release_vel) < 0.001 { release_vel = last_vel_f; }
        // Coarse-step flick projection on release
        if !rm && abs(release_vel) > 0.8 && (s.step / span) >= 0.02 {
            let is_high = released_thumb == 1 && s.value.has_high;
            let cur_v = if is_high { s.value.high } else { s.value.low };
            let stop_lo = if is_high { s.value.low } else { s.min_val };
            let stop_hi = if is_high { s.max_val } else if s.value.has_high { s.value.high } else { s.max_val };
            let proj = min(stop_hi, max(stop_lo, snap_step(s, cur_v + release_vel * 0.09 * span)));
            if is_high {
                if abs(proj - s.value.high) > 0.000001 { s.value.high = proj; changed = true; }
            } else {
                if abs(proj - s.value.low) > 0.000001 {
                    s.value.low = proj;
                    if !s.value.has_high { s.value.high = proj; }
                    changed = true;
                }
            }
        }
        drag_thumb = -1;
        grab_offset = 0.0;
        let ds .= ui.state_of(drag_id);
        ds.clock.restart(rm);
    }

    // Keyboard support on focused thumbs (including Shift = 10x step!)
    let f0 = ui.is_focused(thumb0_id);
    let f1 = s.value.has_high && ui.is_focused(thumb1_id);
    if f0 || f1 {
        let is_high = f1;
        var ei: i64 = 0;
        while ei < ui.events.len {
            let ev = ui.events[ei];
            if ev.kind == kui_ui::UiEventKind.KeyDown {
                let k = ui.event_key_name(ev);
                let mult: f64 = if ev.shift { 10.0 } else { 1.0 };
                let cur = if is_high { s.value.high } else { s.value.low };
                let stop_lo = if is_high { s.value.low } else { s.min_val };
                let stop_hi = if is_high { s.max_val } else if s.value.has_high { s.value.high } else { s.max_val };
                var next = cur;
                var key_hit = false;
                if k == "Left" || k == "Down" {
                    next = cur - s.step * mult;
                    key_hit = true;
                } else if k == "Right" || k == "Up" {
                    next = cur + s.step * mult;
                    key_hit = true;
                } else if k == "Home" {
                    next = stop_lo;
                    key_hit = true;
                } else if k == "End" {
                    next = stop_hi;
                    key_hit = true;
                }
                if key_hit {
                    let snapped = min(stop_hi, max(stop_lo, snap_step(s, next)));
                    if is_high {
                        if abs(snapped - s.value.high) > 0.000001 { s.value.high = snapped; changed = true; }
                    } else {
                        if abs(snapped - s.value.low) > 0.000001 {
                            s.value.low = snapped;
                            if !s.value.has_high { s.value.high = snapped; }
                            changed = true;
                        }
                    }
                    last_thumb = if is_high { 1 } else { 0 };
                    let ds .= ui.state_of(drag_id);
                    ds.clock.restart(rm);
                }
            }
            ei += 1;
        }
    }

    var linger = false;
    var need_anim = false;
    {
        let ds .= ui.state_of(drag_id);
        ds.int_val = drag_thumb;
        ds.float_val = last_thumb;
        let lt, la = ds.clock.time(0.70, rm);
        linger = lt < 0.70 && la;
        if la { need_anim = true; }
    }
    {
        let gs .= ui.state_of(grab_id);
        gs.float_val = grab_offset;
        gs.float_val2 = last_ptr_f;
        gs.scroll_x = last_vel_f;
    }

    let target_f0 = ((s.value.low - s.min_val) / span) as f32;
    let target_f1 = if s.value.has_high { ((s.value.high - s.min_val) / span) as f32 } else { target_f0 };

    var frac0 = target_f0;
    var bubble0: f32 = 0.0;
    {
        let p0 .= ui.state_of(pos0_id);
        if !p0.initialized {
            p0.initialized = true;
            p0.primary_slide = kui_ui::slide_snappy(target_f0);
            p0.secondary_slide = kui_ui::slide_snappy(0.0);
        }
        if drag_thumb == 0 && active_stretch_frac > -100.0 {
            p0.primary_slide.reset(active_stretch_frac);
        } else if released_thumb == 0 {
            p0.primary_slide.release(target_f0, release_vel, 0.26, rm);
        } else {
            p0.primary_slide.duration(target_f0, 0.26, rm);
        }
        let show0 = drag_thumb == 0 || (last_thumb == 0 && linger) || ui.is_focus_visible(thumb0_id);
        p0.secondary_slide.duration(if show0 { 1.0 } else { 0.0 }, if show0 { 0.26 } else { 0.16 }, rm);
        let fv, fa = p0.primary_slide.value(rm);
        let bv, ba = p0.secondary_slide.value(rm);
        frac0 = fv;
        bubble0 = kui_ui::clamp01(bv);
        if fa || ba { need_anim = true; }
    }

    var frac1 = target_f1;
    var bubble1: f32 = 0.0;
    if s.value.has_high {
        let p1 .= ui.state_of(pos1_id);
        if !p1.initialized {
            p1.initialized = true;
            p1.primary_slide = kui_ui::slide_snappy(target_f1);
            p1.secondary_slide = kui_ui::slide_snappy(0.0);
        }
        if drag_thumb == 1 && active_stretch_frac > -100.0 {
            p1.primary_slide.reset(active_stretch_frac);
        } else if released_thumb == 1 {
            p1.primary_slide.release(target_f1, release_vel, 0.26, rm);
        } else {
            p1.primary_slide.duration(target_f1, 0.26, rm);
        }
        let show1 = drag_thumb == 1 || (last_thumb == 1 && linger) || ui.is_focus_visible(thumb1_id);
        p1.secondary_slide.duration(if show1 { 1.0 } else { 0.0 }, if show1 { 0.26 } else { 0.16 }, rm);
        let fv, fa = p1.primary_slide.value(rm);
        let bv, ba = p1.secondary_slide.value(rm);
        frac1 = fv;
        bubble1 = kui_ui::clamp01(bv);
        if fa || ba { need_anim = true; }
    }

    if need_anim { ui.request_animation_frame(); }

    let origin_f = if s.value.has_high { kui_ui::clamp01(frac0) } else { 0.0 };
    let end_f = kui_ui::clampf(if s.value.has_high { frac1 } else { frac0 }, origin_f, 1.0);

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
                .bg(p.hover)
        )
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(origin_f * rail_w)
                .top(14.0)
                .w(max(0.0, (end_f - origin_f) * rail_w))
                .h(5.0)
                .rounded_full()
                .bg(p.bright)
        );

    // Normalized detent ticks
    var dti: i64 = 0;
    while dti < active_detents.len {
        let df = kui_ui::clamp01(((active_detents[dti] - s.min_val) / span) as f32);
        rail = rail.child(
            kui_ui::div(ui)
                .absolute()
                .left(df * rail_w - 1.0)
                .top(12.0)
                .w(2.0)
                .h(9.0)
                .bg(p.faint)
        );
        dti += 1;
    }

    let dir0: f32 = if s.value.low < prev_low_snapshot || s.value.low < s.prev_low { -1.0 } else { 1.0 };
    let dir1: f32 = if s.value.high < prev_high_snapshot || s.value.high < s.prev_high { -1.0 } else { 1.0 };
    let dir_readout: f32 = if s.value.low < prev_low_snapshot || s.value.high < prev_high_snapshot { -1.0 } else { 1.0 };
    if changed {
        s.prev_low = prev_low_snapshot;
        s.prev_high = prev_high_snapshot;
    }

    // Thumbs + measured floating value bubbles with RollingValue & full numeric ARIA
    let thumb_count: i64 = if s.value.has_high { 2 } else { 1 };
    var ti: i64 = 0;
    while ti < thumb_count {
        let is_high = ti == 1;
        let anchor = if is_high { frac1 } else { frac0 };
        let lift = if is_high { bubble1 } else { bubble0 };
        let active = drag_thumb == ti;
        let val = if is_high { s.value.high } else { s.value.low };
        let stop_lo = if is_high { s.value.low } else { s.min_val };
        let stop_hi = if is_high { s.max_val } else if s.value.has_high { s.value.high } else { s.max_val };
        let grow_f: f32 = if active { 0.16 * lift } else { 0.0 };
        let side: f32 = 22.0 * (1.0 + grow_f);
        let tid = if is_high { thumb1_id } else { thumb0_id };
        let val_str = format_slider_val(s.prefix, s.suffix, val);

        if lift > 0.0 {
            let bw: f32 = max(36.0, ceil(kui::label_advance(val_str, 14.0)) + 16.0);
            let cx = kui_ui::clampf(anchor * rail_w, bw * 0.5, max(bw * 0.5, rail_w - bw * 0.5));
            let b_lbl = if is_high {
                kui::rolling_value_label(s.rolling_b1, ui, val_str, dir1)
            } else {
                kui::rolling_value_label(s.rolling_b0, ui, val_str, dir0)
            };
            rail = rail.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(cx - bw * 0.5)
                    .top(-31.0 + (1.0 - lift) * 5.0)
                    .h(26.0)
                    .w(bw)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .rounded(r)
                    .bg(p.bright)
                    .opacity(lift)
                    .text_size(14.0)
                    .text_color(p.inverse)
                    .child(b_lbl)
            );
        }

        let thumb = kui_ui::div(ui)
            .id_u64(tid)
            .role(kgpui::Role.Slider)
            .aria_label(s.label)
            .aria_value(val_str)
            .aria_numeric_value(val)
            .aria_min_numeric_value(stop_lo)
            .aria_max_numeric_value(stop_hi)
            .aria_numeric_value_step(s.step)
            .tab_index(0)
            .absolute()
            .top(16.0 - side * 0.5)
            .left(anchor * rail_w - side * 0.5)
            .size(side)
            .rounded_full()
            .bg(p.panel)
            .border_1()
            .border_color(p.faint)
            .shadow_sm()
            .cursor_pointer()
            .focus_ring(p.focus);
        rail = rail.child(thumb);
        ti += 1;
    }

    var readout: u8[>..] = [];
    if s.value.has_high {
        let lo_s = format_slider_val(s.prefix, s.suffix, s.value.low);
        let hi_s = format_slider_val(s.prefix, s.suffix, s.value.high);
        readout.append(lo_s);
        readout.append(" – ");
        readout.append(hi_s);
    } else {
        readout = format_slider_val(s.prefix, s.suffix, s.value.low);
    }

    let header = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .items_center()
        .justify_between()
        .gap(12.0)
        .child(kui_ui::text_el(ui, s.label).text_size(14.0).text_color(p.ink))
        .child(
            kui_ui::div(ui)
                .flex_none()
                .text_size(14.0)
                .text_color(p.ink)
                .child(kui::rolling_value_label(s.rolling_readout, ui, readout, dir_readout))
        );

    let track_wrap = kui_ui::div(ui)
        .id_u64(track_id)
        .relative()
        .w_full()
        .h(34.0)
        .px_pad(11.0)
        .cursor_pointer()
        .child(rail);

    let el = kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .max_w(s.width)
        .flex_col()
        .gap(4.0)
        .child(header)
        .child(track_wrap);

    return el, changed;
}

var budget_demos: Slider[24] = [Slider { id_str: "kui-slider-budget", label: "Budget", .. }; 24];
var volume_demos: Slider[24] = [Slider { id_str: "kui-slider-volume", label: "Volume", .. }; 24];
var prior_vols: f64[24] = [60.0; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let slot = max(0, min(23, ui.preview_slot));
    let budget .= budget_demos[slot];
    let volume .= volume_demos[slot];

    let mute_id = kui_ui::eid_hash("demo:slider:mute");
    let w_px: f32 = min(420.0, max(1.0, ui.viewport_w - 16.0));

    if ui.begin_demo("demo:slider:session") {
        budget = new("kui-slider-budget", "Budget", 0.0, 10000.0, 250.0, SlideValue { low: 2000.0, high: 8000.0, has_high: true })
            .with_prefix("$");
        volume = new("kui-slider-volume", "Volume", 0.0, 100.0, 1.0, SlideValue { low: 60.0, high: 60.0, has_high: false })
            .with_suffix("%");
        prior_vols[slot] = 60.0;
    }

    budget.label = kui::tr(ui, "Budget", "预算");
    budget.width = w_px;
    volume.label = kui::tr(ui, "Volume", "音量");
    volume.width = w_px;

    if ui.was_clicked(mute_id) {
        if volume.value.low > 0.0 {
            prior_vols[slot] = volume.value.low;
            let _ = volume.set_low(0.0);
        } else {
            let _ = volume.set_low(max(1.0, prior_vols[slot]));
        }
    }

    let empty_detents: f64[0] = [];
    let bud_el, _ = budget.render(ui, empty_detents);
    let vol_el, _ = volume.render(ui, empty_detents);
    if volume.value.low > 0.0 { prior_vols[slot] = volume.value.low; }

    // Exact 32 shortlisted studio prices from upstream family_story/forms.rs
    let prices: i64[32] = [
        300, 700, 1200, 1500, 1900, 2000, 2150, 2300, 2450, 2600, 2850, 3100, 3300,
        3700, 3900, 4100, 4300, 4500, 4900, 5000, 5400, 5700, 6200, 6500, 7100,
        7500, 7900, 8000, 8200, 8700, 9300, 10000,
    ];
    var matching: i64 = 0;
    var pi: i64 = 0;
    while pi < 32 {
        let pf = prices[pi] as f64;
        if pf >= budget.value.low && pf <= budget.value.high { matching += 1; }
        pi += 1;
    }
    let studio_note = if zh {
        str("32 家候选工作室中有 ", matching, " 家报价在此范围内")
    } else {
        str(matching, " of 32 shortlisted studios quote in this range")
    };

    let marks: (const u8[:])[5] = ["0%", "25%", "50%", "75%", "100%"];
    var mark_row = kui_ui::div(ui).w_full().flex_row().items_center().justify_between();
    var mi: i64 = 0;
    while mi < 5 {
        mark_row = mark_row.child(kui_ui::text_el(ui, marks[mi]).text_size(12.0).text_color(p.faint));
        mi += 1;
    }

    let mute_btn = kui::form_button(ui, mute_id, kui::tr(ui, "Mute / unmute", "静音／恢复"));

    kui::form_section(ui, w_px)
        .gap(16.0)
        .child(
            kui::form_col(ui, 4.0)
                .w_full()
                .child(bud_el)
                .child(kui::form_hint(ui, studio_note))
        )
        .child(
            kui::form_col(ui, 2.0)
                .w_full()
                .child(vol_el)
                .child(mark_row)
        )
        .child(
            kui::form_row(ui, 0.0)
                .child(mute_btn)
        )
}
