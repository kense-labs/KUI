// BrushChart: a time-series overview with animated reveal/window/axis transitions, draggable brush & handles, presets, downsampling, and event markers.
// Source-to-source pure-K translation of upstream `registry/src/components/brush_chart.rs`
// and `apps/story/src/extra_story/charts.rs`.

namespace kui_brush_chart;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.text;
import engine.draw;
import engine.path;
import engine.state;
import engine.element;
import foundation.theme;
import foundation.init;
import primitives.control;
import primitives.family;

const MIN_SPAN: i64 = 7;

struct BrushPoint {
    label: const u8[:] = "",
    day: i64 = 0,
    value: f32 = 0.0,
    event: const u8[:] = "",
}

fn point_new(label: const u8[:], value: f32, event: const u8[:] = "") -> BrushPoint {
    BrushPoint { label: label, day: 0, value: value, event: event }
}

fn point_safe(pt: const BrushPoint&) -> f32 {
    if is_finite(pt.value) { pt.value } else { 0.0 }
}

fn point_label(pt: const BrushPoint&) -> u8[>..] {
    if pt.label.len > 0 { return str(pt.label); }
    str(pt.day)
}

struct BrushPreset {
    label: const u8[:],
    points: i64, // <= 0 means All
}

struct BrushChange {
    start: i64 = 0,
    end: i64 = 0,
}

struct BrushInspect {
    index: i64 = -1,
    label: const u8[:] = "",
    value: f32 = 0.0,
    event: const u8[:] = "",
}

struct BrushChart {
    id: const u8[:],
    title: const u8[:],
    start: i64,
    end: i64,
    selected: i64,   // -1 = none
    drag_mode: i64,  // 0 = none, 1 = start, 2 = end, 3 = window, 4 = new
    grab_t: f32,
    orig_start: i64,
    orig_end: i64,
    visible: bool = true,
    animate_window: bool = true,
    changed: bool = false,
    last_change: BrushChange = BrushChange {},
    has_inspect: bool = false,
    last_inspect: BrushInspect = BrushInspect {},
}

fn new(id: const u8[:], title: const u8[:], count: i64) -> BrushChart {
    let last = max(0, count - 1);
    let st = max(0, last - 14);
    BrushChart {
        id: id,
        title: title,
        start: st,
        end: last,
        selected: -1,
        drag_mode: 0,
        grab_t: 0.0,
        orig_start: st,
        orig_end: last,
        visible: true,
        animate_window: true,
        changed: false,
        last_change: BrushChange { start: st, end: last },
        has_inspect: false,
        last_inspect: BrushInspect {},
    }
}

fn set_visible(bc: BrushChart&, v: bool) { bc.visible = v; }

fn clamp_window(start_in: i64, end_in: i64, count: i64) -> i64, i64 {
    let last = max(0, count - 1);
    var e_i = min(max(0, end_in), last);
    var s_i = min(max(0, start_in), e_i);
    if last >= MIN_SPAN - 1 && e_i - s_i < MIN_SPAN - 1 {
        let floor_span = MIN_SPAN - 1;
        s_i = max(0, (s_i + e_i) / 2 - floor_span / 2);
        e_i = min(last, s_i + floor_span);
        s_i = max(0, e_i - floor_span);
    }
    return s_i, e_i;
}

fn set_window(bc: BrushChart&, start_in: i64, end_in: i64, count: i64, animate: bool = true) {
    let ns, ne = clamp_window(start_in, end_in, count);
    if ns != bc.start || ne != bc.end {
        bc.start = ns;
        bc.end = ne;
        bc.changed = true;
        bc.last_change = BrushChange { start: ns, end: ne };
    }
    bc.animate_window = animate;
    if bc.selected < bc.start || bc.selected > bc.end { bc.selected = -1; }
}

fn format_one_dec(v: f32) -> u8[>..] {
    let safe_v: f32 = if is_finite(v) { v } else { 0.0 };
    let scaled = round(safe_v * 10.0) as i64;
    let whole = scaled / 10;
    let frac = abs(scaled % 10);
    str(whole, ".", frac)
}

// Keep each pixel column's min & max extreme samples in chronological order (exact Rust `sample_indices`).
fn sample_indices(values: const f32[:], start: i64, end: i64, columns: i64) -> i64[>..] {
    var out: i64[>..] = [];
    if values.len == 0 || start > end || start < 0 || end >= values.len { return out; }
    let count = end - start + 1;
    let cols = max(1, columns);
    let bucket = (count + cols - 1) / cols;
    if bucket <= 1 {
        var i = start;
        while i <= end { out.push(i); i += 1; }
        return out;
    }
    out.push(start);
    var from = start;
    while from <= end {
        let to = min(end + 1, from + bucket);
        var min_i = from;
        var max_i = from;
        var i = from;
        while i < to {
            let vi = if is_finite(values[i]) { values[i] } else { 0.0 };
            let vmin = if is_finite(values[min_i]) { values[min_i] } else { 0.0 };
            let vmax = if is_finite(values[max_i]) { values[max_i] } else { 0.0 };
            if vi < vmin { min_i = i; }
            if vi > vmax { max_i = i; }
            i += 1;
        }
        let first_e = min(min_i, max_i);
        let second_e = max(min_i, max_i);
        if out.len == 0 || out[out.len - 1] != first_e { out.push(first_e); }
        if out.len == 0 || out[out.len - 1] != second_e { out.push(second_e); }
        from = to;
    }
    if out.len == 0 || out[out.len - 1] != end { out.push(end); }
    out
}

fn moving_average_values(values: const f32[:], i: i64, start: i64, end: i64) -> f32 {
    let first = max(start, i - 3);
    let last = min(end, i + 3);
    var sum: f32 = 0.0;
    var cnt: i64 = 0;
    var k = first;
    while k <= last {
        let v = if k >= 0 && k < values.len && is_finite(values[k]) { values[k] } else { 0.0 };
        sum += v;
        cnt += 1;
        k += 1;
    }
    if cnt > 0 { sum / (cnt) } else { 0.0 }
}

fn moving_average(points: const BrushPoint[:], i: i64, start: i64, end: i64) -> f32 {
    let first = max(start, i - 3);
    let last = min(end, i + 3);
    var sum: f32 = 0.0;
    var cnt: i64 = 0;
    var k = first;
    while k <= last {
        sum += point_safe(points[k]);
        cnt += 1;
        k += 1;
    }
    if cnt > 0 { sum / (cnt) } else { 0.0 }
}

fn has_shift_key(ui: const kui_ui::Ui&) -> bool {
    var i: i64 = 0;
    while i < ui.events.len {
        if ui.events[i].kind == kui_ui::UiEventKind.KeyDown && ui.events[i].shift { return true; }
        i += 1;
    }
    false
}

fn intersects_viewport(b: kui_ui::Bounds, vp_w: f32, vp_h: f32) -> bool {
    b.size.width > 0.0
        && b.size.height > 0.0
        && b.origin.x < vp_w
        && b.origin.y < vp_h
        && b.origin.x + b.size.width > 0.0
        && b.origin.y + b.size.height > 0.0
}

fn render_brush(
    bc: BrushChart&,
    ui: kui_ui::Ui&,
    points: const BrushPoint[:],
    presets: const BrushPreset[:],
) -> kui_ui::El {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let base = kui_ui::eid_hash(bc.id);
    let plot_id = kui_ui::eid_child(base, "plot");
    let strip_id = kui_ui::eid_child(base, "strip");
    let left_h_id = kui_ui::eid_child(base, "hl");
    let right_h_id = kui_ui::eid_child(base, "hr");
    let anim_id = kui_ui::eid_child(base, "anim");
    let axis_anim_id = kui_ui::eid_child(base, "axis");

    bc.changed = false;
    let n = points.len;
    let last = max(0, n - 1);

    // Preset clicks & Return/Space activation
    var pi: i64 = 0;
    while pi < presets.len {
        let pid = kui_ui::eid_index(kui_ui::eid_child(base, "preset"), pi);
        let key_act = ui.is_focused(pid) && !ui.was_clicked_keyboard(pid)
            && (ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space") || ui.key_pressed_named(" "));
        if ui.was_clicked(pid) || key_act {
            let ps = if presets[pi].points <= 0 {
                0
            } else {
                max(0, last - max(0, presets[pi].points - 1))
            };
            set_window(bc, ps, last, n, true);
        }
        pi += 1;
    }

    // Double-click on overview strip or handles resets window to full range 0..=last
    if n >= 2 && (ui.double_clicked_eid == strip_id || ui.double_clicked_eid == left_h_id || ui.double_clicked_eid == right_h_id) {
        set_window(bc, 0, last, n, true);
        bc.drag_mode = 0;
    }

    // Keyboard on ALL 3 focusable targets
    let shift = has_shift_key(ui);
    if n >= 2 {
        // 1. Focus plot keyboard: Left/Right, Home, End, Escape
        if ui.is_focused(plot_id) {
            if ui.key_pressed_named("Left") || ui.key_pressed_named("ArrowLeft") {
                bc.selected = if bc.selected < bc.start || bc.selected > bc.end { bc.end } else { max(bc.start, bc.selected - 1) };
            } else if ui.key_pressed_named("Right") || ui.key_pressed_named("ArrowRight") {
                bc.selected = if bc.selected < bc.start || bc.selected > bc.end { bc.start } else { min(bc.end, bc.selected + 1) };
            } else if ui.key_pressed_named("Home") {
                bc.selected = bc.start;
            } else if ui.key_pressed_named("End") {
                bc.selected = bc.end;
            } else if ui.key_pressed_named("Escape") {
                bc.selected = -1;
            }
        }
        // 2. Overview strip (`brush-window`) keyboard: Left/Right, PageUp/PageDown, Home/End, Escape/0, +/=, -
        if ui.is_focused(strip_id) {
            let span_w = max(1, bc.end - bc.start);
            let step_sm = if shift { max(1, span_w / 2) } else { max(1, span_w / 10) };
            let step_pg = max(1, span_w / 2);
            if ui.key_pressed_named("Left") || ui.key_pressed_named("ArrowLeft") {
                let ns = max(0, bc.start - step_sm);
                set_window(bc, ns, ns + span_w, n, true);
            } else if ui.key_pressed_named("Right") || ui.key_pressed_named("ArrowRight") {
                let ns = min(max(0, last - span_w), bc.start + step_sm);
                set_window(bc, ns, ns + span_w, n, true);
            } else if ui.key_pressed_named("PageUp") {
                let ns = max(0, bc.start - step_pg);
                set_window(bc, ns, ns + span_w, n, true);
            } else if ui.key_pressed_named("PageDown") {
                let ns = min(max(0, last - span_w), bc.start + step_pg);
                set_window(bc, ns, ns + span_w, n, true);
            } else if ui.key_pressed_named("Home") {
                set_window(bc, 0, span_w, n, true);
            } else if ui.key_pressed_named("End") {
                set_window(bc, max(0, last - span_w), last, n, true);
            } else if ui.key_pressed_named("Escape") || ui.key_pressed_named("0") {
                set_window(bc, 0, last, n, true);
            } else if ui.key_pressed_named("+") || ui.key_pressed_named("=") {
                let shrink = max(1, span_w / 4);
                let ns = min(bc.end - (MIN_SPAN - 1), bc.start + shrink);
                let ne = max(ns + (MIN_SPAN - 1), bc.end - shrink);
                set_window(bc, ns, ne, n, true);
            } else if ui.key_pressed_named("-") {
                let grow = max(1, span_w / 4);
                set_window(bc, max(0, bc.start - grow), min(last, bc.end + grow), n, true);
            }
        }
        // 3. Left handle keyboard
        if ui.is_focused(left_h_id) {
            let delta: i64 = if shift { 10 } else { 1 };
            if ui.key_pressed_named("Left") || ui.key_pressed_named("ArrowLeft") || ui.key_pressed_named("Down") || ui.key_pressed_named("ArrowDown") {
                set_window(bc, max(0, bc.start - delta), bc.end, n, true);
            } else if ui.key_pressed_named("Right") || ui.key_pressed_named("ArrowRight") || ui.key_pressed_named("Up") || ui.key_pressed_named("ArrowUp") {
                let cap = max(0, bc.end - (MIN_SPAN - 1));
                set_window(bc, min(cap, bc.start + delta), bc.end, n, true);
            } else if ui.key_pressed_named("Home") {
                set_window(bc, 0, bc.end, n, true);
            } else if ui.key_pressed_named("End") {
                set_window(bc, max(0, bc.end - (MIN_SPAN - 1)), bc.end, n, true);
            }
        }
        // 4. Right handle keyboard
        if ui.is_focused(right_h_id) {
            let delta: i64 = if shift { 10 } else { 1 };
            if ui.key_pressed_named("Left") || ui.key_pressed_named("ArrowLeft") || ui.key_pressed_named("Down") || ui.key_pressed_named("ArrowDown") {
                let fl = min(last, bc.start + (MIN_SPAN - 1));
                set_window(bc, bc.start, max(fl, bc.end - delta), n, true);
            } else if ui.key_pressed_named("Right") || ui.key_pressed_named("ArrowRight") || ui.key_pressed_named("Up") || ui.key_pressed_named("ArrowUp") {
                set_window(bc, bc.start, min(last, bc.end + delta), n, true);
            } else if ui.key_pressed_named("Home") {
                set_window(bc, bc.start, min(last, bc.start + (MIN_SPAN - 1)), n, true);
            } else if ui.key_pressed_named("End") {
                set_window(bc, bc.start, last, n, true);
            }
        }
    }

    // Overview strip + handle pointer drag (handles pressing on left_h_id, right_h_id, OR strip_id!)
    let srect = ui.bounds_of(strip_id);
    let sw = max(1.0, srect.size.width);
    if n >= 2 && srect.size.width > 1.0 {
        let t_now = kui_ui::clamp01((ui.mouse_pos.x - srect.origin.x) / sw);
        let pressed_any = ui.is_pressed(strip_id) || ui.is_pressed(left_h_id) || ui.is_pressed(right_h_id);
        if pressed_any && bc.drag_mode == 0 {
            if ui.is_pressed(left_h_id) {
                bc.drag_mode = 1;
            } else if ui.is_pressed(right_h_id) {
                bc.drag_mode = 2;
            } else {
                let l_frac = (bc.start as f32) / (last);
                let r_frac = (bc.end as f32) / (last);
                let hit = 14.0 / sw;
                if abs(t_now - l_frac) <= hit {
                    bc.drag_mode = 1;
                } else if abs(t_now - r_frac) <= hit {
                    bc.drag_mode = 2;
                } else if t_now >= l_frac && t_now <= r_frac {
                    bc.drag_mode = 3;
                } else {
                    bc.drag_mode = 4;
                    let idx = round(t_now * (last)) as i64;
                    set_window(bc, idx, idx, n, false);
                }
            }
            bc.grab_t = t_now;
            bc.orig_start = bc.start;
            bc.orig_end = bc.end;
        }
        if !ui.mouse_down_left {
            bc.drag_mode = 0;
        } else if bc.drag_mode != 0 {
            let idx = round(t_now * (last)) as i64;
            if bc.drag_mode == 1 {
                let cap = max(0, bc.end - (MIN_SPAN - 1));
                set_window(bc, min(idx, cap), bc.end, n, false);
            } else if bc.drag_mode == 2 {
                let fl = min(last, bc.start + (MIN_SPAN - 1));
                set_window(bc, bc.start, max(idx, fl), n, false);
            } else if bc.drag_mode == 3 {
                let span_w = bc.orig_end - bc.orig_start;
                let delta = round((t_now - bc.grab_t) * (last)) as i64;
                let ns = min(max(0, bc.orig_start + delta), max(0, last - span_w));
                set_window(bc, ns, ns + span_w, n, false);
            } else if bc.drag_mode == 4 {
                let anchor = round(bc.grab_t * (last)) as i64;
                var a = min(anchor, idx);
                var b = max(anchor, idx);
                if last >= MIN_SPAN - 1 && b - a < MIN_SPAN - 1 {
                    if idx >= anchor {
                        b = min(last, a + (MIN_SPAN - 1));
                        a = max(0, b - (MIN_SPAN - 1));
                    } else {
                        a = max(0, b - (MIN_SPAN - 1));
                        b = min(last, a + (MIN_SPAN - 1));
                    }
                }
                set_window(bc, a, b, n, false);
            }
        }
    }

    let c_start, c_end = clamp_window(bc.start, bc.end, n);
    bc.start = c_start;
    bc.end = c_end;
    let start = bc.start;
    let end = bc.end;

    // Responsive plot width (fits 320px/390px cleanly with zero overflow!)
    let prect = ui.bounds_of(plot_id);
    let has_bounds = prect.size.width > 10.0 && prect.size.height > 10.0;
    let max_plot_w = min(526.0, max(160.0, ui.viewport_w - 34.0));
    let plot_w: f32 = if has_bounds { min(max_plot_w, prect.size.width) } else { max_plot_w };

    // Focus plot hover / click inspection
    if n >= 2 && (ui.is_hovered(plot_id) || ui.was_clicked(plot_id)) && has_bounds {
        let frac = kui_ui::clamp01((ui.mouse_pos.x - prect.origin.x) / max(1.0, prect.size.width));
        let hit_i = start + (round(frac * ((end - start))) as i64);
        bc.selected = min(end, max(start, hit_i));
    }

    if bc.selected >= start && bc.selected <= end && bc.selected < n {
        bc.has_inspect = true;
        bc.last_inspect = BrushInspect {
            index: bc.selected,
            label: points[bc.selected].label,
            value: point_safe(points[bc.selected]),
            event: points[bc.selected].event,
        };
    }

    // Safe values array for downsampling & Y range
    var safe_vals: f32[>..] = [];
    var si_v: i64 = 0;
    while si_v < n {
        safe_vals.push(point_safe(points[si_v]));
        si_v += 1;
    }

    // Animated viewport reveal (0.9s), animated window left/right (0.42s, instant on drag), smooth Y-axis (0.45s)
    let on_screen = bc.visible && (!has_bounds || intersects_viewport(prect, ui.viewport_w, ui.viewport_h));
    var moving = false;
    var reveal_v: f32 = 1.0;
    var anim_left: f32 = start;
    var anim_right: f32 = end;
    {
        let ast .= ui.state_of(anim_id);
        if !ast.initialized {
            ast.initialized = true;
            ast.primary_slide.reset(0.0);
            ast.secondary_slide.reset(start);
            ast.hover_slide.reset(end);
            ast.bool_val = false;
        }
        if on_screen && !ast.bool_val {
            ast.bool_val = true;
            ast.primary_slide.duration(1.0, 0.90, rm);
        }
        if !bc.animate_window || bc.drag_mode != 0 {
            ast.secondary_slide.reset(start);
            ast.hover_slide.reset(end);
        } else {
            ast.secondary_slide.duration(start, 0.42, rm);
            ast.hover_slide.duration(end, 0.42, rm);
        }
        let rv, rmv = ast.primary_slide.value(rm);
        let lv, lmv = ast.secondary_slide.value(rm);
        let rtv, rtmv = ast.hover_slide.value(rm);
        reveal_v = if rm { 1.0 } else { kui_ui::clamp01(rv) };
        anim_left = lv;
        anim_right = max(lv + 1.0, rtv);
        if rmv || lmv || rtmv { moving = true; }
    }
    bc.animate_window = true;

    // Target Y range across visible window
    var tgt_low: f32 = 0.0;
    var tgt_high: f32 = 1.0;
    if n > 0 {
        var k = start;
        while k <= end {
            let v = safe_vals[k];
            if v < tgt_low { tgt_low = v; }
            if v > tgt_high { tgt_high = v; }
            k += 1;
        }
    }
    var low = tgt_low;
    var high = tgt_high;
    {
        let ax .= ui.state_of(axis_anim_id);
        if !ax.initialized {
            ax.initialized = true;
            ax.primary_slide.reset(tgt_low);
            ax.secondary_slide.reset(tgt_high);
        } else {
            ax.primary_slide.duration(tgt_low, 0.45, rm);
            ax.secondary_slide.duration(tgt_high, 0.45, rm);
        }
        let lv, lmv = ax.primary_slide.value(rm);
        let hv, hmv = ax.secondary_slide.value(rm);
        low = lv;
        high = hv;
        if lmv || hmv { moving = true; }
    }
    let span = max(1.0, high - low);

    if moving && on_screen {
        ui.request_animation_frame();
    }

    let plot_h: f32 = 240.0;
    let y_top: f32 = 28.0;
    let y_bot: f32 = plot_h;
    let y_h = max(1.0, y_bot - y_top);

    // Build focus plot vector geometry with downsampling & reveal progress
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let vis_count = end - start + 1;

    if n >= 2 && vis_count >= 2 {
        var g: i64 = 0;
        while g <= 3 {
            let gy = y_top + (1.0 - (g) / 3.0) * y_h;
            pb.reset();
            pb.move_to(kgpui::Point { x: 0.0, y: gy });
            pb.line_to(kgpui::Point { x: plot_w, y: gy });
            pb.stroke_into(dl, 1.0, p.line, false);
            g += 1;
        }

        let cols = max(16, ceil(plot_w) as i64);
        let sampled = sample_indices(safe_vals, start, end, cols);
        let reached_x = plot_w * reveal_v;
        let mix_w = kui_ui::clamp01(((vis_count) / max(1.0, plot_w)) - 1.0);

        // Area fill clipped up to reveal_v
        pb.reset();
        var last_ax: f32 = 0.0;
        var has_area = false;
        var sj: i64 = 0;
        while sj < sampled.len {
            let idx = sampled[sj];
            let px_x = plot_w * ((idx - start)) / (max(1, end - start));
            if px_x <= reached_x + 1.0 {
                let dv = safe_vals[idx] * (1.0 - mix_w) + moving_average_values(safe_vals, idx, start, end) * mix_w;
                let px_y = y_top + (1.0 - (dv - low) / span) * y_h;
                if !has_area {
                    pb.move_to(kgpui::Point { x: px_x, y: y_bot });
                    has_area = true;
                }
                pb.line_to(kgpui::Point { x: px_x, y: px_y });
                last_ax = px_x;
            }
            sj += 1;
        }
        if has_area {
            pb.line_to(kgpui::Point { x: last_ax, y: y_bot });
            pb.close();
            pb.fill_into(dl, p.bright.opacity(0.10));
        }

        // Raw series stroke
        pb.reset();
        var started_raw = false;
        sj = 0;
        while sj < sampled.len {
            let idx = sampled[sj];
            let px_x = plot_w * ((idx - start)) / (max(1, end - start));
            if px_x <= reached_x + 1.0 {
                let px_y = y_top + (1.0 - (safe_vals[idx] - low) / span) * y_h;
                if !started_raw { pb.move_to(kgpui::Point { x: px_x, y: px_y }); started_raw = true; }
                else { pb.line_to(kgpui::Point { x: px_x, y: px_y }); }
            }
            sj += 1;
        }
        pb.stroke_into(dl, 1.5, p.bright.opacity(1.0 - mix_w * 0.7), true);

        if mix_w > 0.01 {
            pb.reset();
            var started_sm = false;
            sj = 0;
            while sj < sampled.len {
                let idx = sampled[sj];
                let px_x = plot_w * ((idx - start)) / (max(1, end - start));
                if px_x <= reached_x + 1.0 {
                    let sm = moving_average_values(safe_vals, idx, start, end);
                    let px_y = y_top + (1.0 - (sm - low) / span) * y_h;
                    if !started_sm { pb.move_to(kgpui::Point { x: px_x, y: px_y }); started_sm = true; }
                    else { pb.line_to(kgpui::Point { x: px_x, y: px_y }); }
                }
                sj += 1;
            }
            pb.stroke_into(dl, 2.0, p.bright.opacity(mix_w), true);
        }

        // Event marker dots (progressive with reveal)
        var ei_d = start;
        while ei_d <= end {
            if points[ei_d].event.len > 0 {
                let px_x = plot_w * ((ei_d - start)) / (max(1, end - start));
                if px_x <= reached_x + 1.0 {
                    let px_y = y_top + (1.0 - (safe_vals[ei_d] - low) / span) * y_h;
                    pb.reset();
                    pb.add_circle(px_x, px_y, 3.2, 12);
                    pb.fill_into(dl, p.secondary);
                }
            }
            ei_d += 1;
        }

        // Active crosshair (0..plot_h) & ringed marker
        if bc.selected >= start && bc.selected <= end {
            let ai = bc.selected - start;
            let ax = plot_w * (ai) / (max(1, end - start));
            let ay = y_top + (1.0 - (safe_vals[bc.selected] - low) / span) * y_h;
            pb.reset();
            pb.move_to(kgpui::Point { x: ax, y: 0.0 });
            pb.line_to(kgpui::Point { x: ax, y: plot_h });
            pb.stroke_into(dl, 1.0, p.ink.opacity(0.45), false);

            pb.reset();
            pb.add_circle(ax, ay, 5.0, 16);
            pb.fill_into(dl, p.panel);
            pb.reset();
            pb.add_circle(ax, ay, 3.2, 14);
            pb.fill_into(dl, p.bright);
        }
    }

    var plot = kui_ui::div(ui)
        .id_u64(plot_id)
        .role(kgpui::Role.Figure)
        .aria_label(str(bc.title, ". ", kui::tr(ui, "Use arrow keys to inspect values", "使用方向键查看数据")))
        .tab_index(0)
        .focus_ring(p.focus)
        .relative()
        .w_full()
        .h(plot_h)
        .child(kui_ui::canvas_el(ui, plot_w, plot_h, dl.vertices).absolute().left(0.0).top(0.0));

    if n >= 2 {
        var g: i64 = 0;
        while g <= 3 {
            let val = low + span * (g) / 3.0;
            let gy = max(0.0, y_top + (1.0 - (g) / 3.0) * y_h - 12.0);
            plot = plot.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(8.0)
                    .top(gy)
                    .child(kui_ui::text_el(ui, str(round(val) as i64)).text_size(10.0).text_color(p.secondary).whitespace_nowrap()),
            );
            g += 1;
        }

        // Event labels at y = 0 using measured text width
        var last_lbl_r: f32 = -12.0;
        var ei = start;
        while ei <= end {
            if points[ei].event.len > 0 {
                let ex = if end > start { plot_w * ((ei - start)) / ((end - start)) } else { 0.0 };
                let mw = kui_ui::measure_text_width(points[ei].event, 11.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Medium);
                let lx = max(0.0, min(max(0.0, plot_w - mw), ex - mw * 0.5));
                if lx >= last_lbl_r + 8.0 {
                    plot = plot.child(
                        kui_ui::div(ui)
                            .absolute()
                            .left(lx)
                            .top(0.0)
                            .child(
                                kui_ui::text_el(ui, points[ei].event)
                                    .text_size(11.0)
                                    .font_medium()
                                    .text_color(p.secondary)
                                    .whitespace_nowrap(),
                            ),
                    );
                    last_lbl_r = lx + mw;
                }
            }
            ei += 1;
        }

        // X-axis tick labels at plot_h - 16 using measured text width and caller point.label
        let ticks: i64 = if plot_w < 360.0 { 2 } else { 4 };
        var ti: i64 = 0;
        while ti <= ticks {
            let idx = start + (end - start) * ti / ticks;
            let lbl = point_label(points[idx]);
            let mw = kui_ui::measure_text_width(lbl, 10.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Regular);
            let tx = plot_w * (ti) / (ticks);
            let left_x = max(0.0, min(max(0.0, plot_w - mw), tx - mw * 0.5));
            plot = plot.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(left_x)
                    .top(plot_h - 16.0)
                    .child(kui_ui::text_el(ui, lbl).text_size(10.0).text_color(p.secondary).whitespace_nowrap()),
            );
            ti += 1;
        }

        // Hidden screen-reader table (`brush-readings`)
        var sr_table = kui_ui::div(ui)
            .id_u64(kui_ui::eid_child(base, "brush-readings"))
            .role(kgpui::Role.Table)
            .aria_label(bc.title)
            .absolute()
            .left(0.0)
            .top(0.0)
            .w(1.0)
            .h(1.0)
            .overflow_hidden()
            .opacity(0.0);
        let sr_step = max(1, (end - start + 1) / 16);
        var sri = start;
        while sri <= end {
            sr_table = sr_table.child(
                kui_ui::div(ui)
                    .role(kgpui::Role.Row)
                    .aria_label(str(point_label(points[sri]), ": ", format_one_dec(safe_vals[sri]))),
            );
            sri += sr_step;
        }
        plot = plot.child(sr_table);
    } else {
        plot = plot.child(
            kui_ui::div(ui)
                .absolute()
                .inset_0()
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui_ui::text_el(ui, kui::tr(ui, "No data yet", "暂无数据")).text_size(13.0).text_color(p.faint)),
        );
    }

    // Floating inspection tooltip (`min_w 132, max_w 220, py 10, top clamp 0..160`, `p.secondary` event dot)
    if bc.selected >= start && bc.selected <= end && n >= 2 {
        let sp = points[bc.selected];
        let ax = if end > start { plot_w * ((bc.selected - start)) / ((end - start)) } else { 0.0 };
        let ay = y_top + (1.0 - (safe_vals[bc.selected] - low) / span) * y_h;
        let tip_w: f32 = 148.0;
        let tip_l = if ax + 14.0 + tip_w > plot_w { max(0.0, ax - 14.0 - tip_w) } else { ax + 14.0 };
        let tip_t = max(0.0, min(160.0, ay + 14.0));
        var tip = kui_ui::div(ui)
            .absolute()
            .left(tip_l)
            .top(tip_t)
            .min_w(132.0)
            .max_w(220.0)
            .px_pad(12.0)
            .py_pad(10.0)
            .flex_col()
            .gap(2.0)
            .rounded(rad)
            .bg(p.panel)
            .border_1()
            .border_color(p.line)
            .shadow_lg()
            .child(kui_ui::text_el(ui, point_label(sp)).text_size(12.0).text_color(p.secondary).whitespace_nowrap())
            .child(kui_ui::text_el(ui, str(round(safe_vals[bc.selected]) as i64)).text_size(16.0).font_medium().text_color(p.ink).whitespace_nowrap());
        if sp.event.len > 0 {
            tip = tip.child(
                kui_ui::div(ui)
                    .mt(3.0)
                    .flex_row()
                    .items_center()
                    .gap(6.0)
                    .child(kui_ui::div(ui).size(7.0).rounded_full().bg(p.secondary).flex_none())
                    .child(kui_ui::text_el(ui, sp.event).text_size(12.0).text_color(p.ink).whitespace_nowrap()),
            );
        }
        plot = plot.child(tip);
    }

    // Context overview strip (52px tall, mt 8, line 1.0px spanning 4..52, handles 28x44 with shadow_sm & cursor_ew_resize)
    let strip_h: f32 = 52.0;
    let strip_w: f32 = plot_w;
    var all_low: f32 = 1e30;
    var all_high: f32 = -1e30;
    var ai: i64 = 0;
    while ai < n {
        let v = safe_vals[ai];
        if v < all_low { all_low = v; }
        if v > all_high { all_high = v; }
        ai += 1;
    }
    if n == 0 || all_low > all_high { all_low = 0.0; all_high = 1.0; }
    let all_span = max(1.0, all_high - all_low);
    let l_frac = if last > 0 { kui_ui::clamp01(anim_left / (last)) } else { 0.0 };
    let r_frac = if last > 0 { kui_ui::clamp01(anim_right / (last)) } else { 1.0 };
    let left_x = l_frac * strip_w;
    let right_x = r_frac * strip_w;

    var sdl = kui_ui::DrawList { .. };
    if n >= 2 {
        pb.reset();
        var i: i64 = 0;
        while i < n {
            let x = strip_w * (i) / (max(1, n - 1));
            let y = 4.0 + (1.0 - (safe_vals[i] - all_low) / all_span) * (strip_h - 4.0);
            if i == 0 { pb.move_to(kgpui::Point { x: x, y: y }); } else { pb.line_to(kgpui::Point { x: x, y: y }); }
            i += 1;
        }
        pb.stroke_into(sdl, 1.0, p.secondary, true);

        i = 0;
        while i < n {
            if points[i].event.len > 0 {
                let x = strip_w * (i) / (max(1, n - 1));
                pb.reset();
                pb.add_rect(x - 1.0, 3.0, 2.0, 7.0);
                pb.fill_into(sdl, p.secondary);
            }
            i += 1;
        }

        if left_x > 0.5 {
            pb.reset();
            pb.add_rect(0.0, 0.0, left_x, strip_h);
            pb.fill_into(sdl, p.panel.opacity(0.65));
        }
        if strip_w - right_x > 0.5 {
            pb.reset();
            pb.add_rect(right_x, 0.0, strip_w - right_x, strip_h);
            pb.fill_into(sdl, p.panel.opacity(0.65));
        }
    }

    let lh_hov = ui.is_hovered(left_h_id) || bc.drag_mode == 1;
    let rh_hov = ui.is_hovered(right_h_id) || bc.drag_mode == 2;
    let start_val_lbl: u8[>..] = if n > 0 { point_label(points[start]) } else { str("") };
    let end_val_lbl: u8[>..] = if n > 0 { point_label(points[end]) } else { str("") };
    let range_lbl: u8[>..] = if n > 0 { str(start_val_lbl, " – ", end_val_lbl) } else { str("") };

    let strip = kui_ui::div(ui)
        .id_u64(strip_id)
        .role(kgpui::Role.Slider)
        .aria_label(kui::tr(ui, "Selected range", "所选范围"))
        .aria_value(range_lbl)
        .tab_index(0)
        .focus_ring(p.focus)
        .relative()
        .mt(8.0)
        .w_full()
        .h(strip_h)
        .rounded(rad)
        .overflow_hidden()
        .bg(p.ink.opacity(0.025))
        .cursor(kgpui::CursorStyle.Crosshair)
        .child(kui_ui::canvas_el(ui, strip_w, strip_h, sdl.vertices).absolute().left(0.0).top(0.0))
        .child(
            kui_ui::div(ui)
                .absolute()
                .top(0.0)
                .bottom(0.0)
                .left(left_x)
                .w(max(2.0, right_x - left_x))
                .border_1()
                .border_color(p.bright.opacity(0.45))
                .rounded(rad),
        )
        .child(
            kui_ui::div(ui)
                .id_u64(left_h_id)
                .role(kgpui::Role.Slider)
                .aria_label(kui::tr(ui, "Start", "起点"))
                .aria_value(start_val_lbl)
                .tab_index(0)
                .focus_ring(p.focus)
                .absolute()
                .top(6.0)
                .left(max(0.0, min(max(0.0, strip_w - 28.0), left_x - 14.0)))
                .w(28.0)
                .h(44.0)
                .rounded(8.0)
                .flex_row()
                .items_center()
                .justify_center()
                .cursor_ew_resize()
                .child(
                    kui_ui::div(ui)
                        .w(6.0)
                        .h(if lh_hov { 24.6 } else { 22.0 })
                        .rounded(3.0)
                        .bg(p.panel)
                        .border_1()
                        .border_color(p.ink.opacity(0.26))
                        .shadow_sm(),
                ),
        )
        .child(
            kui_ui::div(ui)
                .id_u64(right_h_id)
                .role(kgpui::Role.Slider)
                .aria_label(kui::tr(ui, "End", "终点"))
                .aria_value(end_val_lbl)
                .tab_index(0)
                .focus_ring(p.focus)
                .absolute()
                .top(6.0)
                .left(max(0.0, min(max(0.0, strip_w - 28.0), right_x - 14.0)))
                .w(28.0)
                .h(44.0)
                .rounded(8.0)
                .flex_row()
                .items_center()
                .justify_center()
                .cursor_ew_resize()
                .child(
                    kui_ui::div(ui)
                        .w(6.0)
                        .h(if rh_hov { 24.6 } else { 22.0 })
                        .rounded(3.0)
                        .bg(p.panel)
                        .border_1()
                        .border_color(p.ink.opacity(0.26))
                        .shadow_sm(),
                ),
        );

    // Header row: title (15px SEMIBOLD) + preset bar (14px with aria_toggled)
    var preset_bar = kui_ui::div(ui)
        .flex_none()
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(3.0)
        .p(3.0)
        .rounded(rad)
        .bg(p.stage);
    var p_idx: i64 = 0;
    while p_idx < presets.len {
        let pid = kui_ui::eid_index(kui_ui::eid_child(base, "preset"), p_idx);
        let p_start = if presets[p_idx].points <= 0 {
            0
        } else {
            max(0, last - max(0, presets[p_idx].points - 1))
        };
        let sel = start == p_start && end == last;
        var pill = kui_ui::div(ui)
            .id_u64(pid)
            .role(kgpui::Role.Button)
            .aria_label(presets[p_idx].label)
            .aria_toggled(if sel { kgpui::Toggled.True } else { kgpui::Toggled.False })
            .tab_index(0)
            .focus_ring(p.focus)
            .h(28.0)
            .px_pad(10.0)
            .rounded(rad)
            .flex_row()
            .items_center()
            .justify_center()
            .cursor_pointer();
        if sel { pill = pill.bg(p.hover); } else { pill = pill.hover_bg(p.hover.opacity(0.6)); }
        pill = pill.child(
            kui_ui::text_el(ui, presets[p_idx].label)
                .text_size(14.0)
                .font_medium()
                .text_color(if sel { p.ink } else { p.secondary })
                .whitespace_nowrap(),
        );
        preset_bar = preset_bar.child(pill);
        p_idx += 1;
    }

    var header = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(kui_ui::text_el(ui, bc.title).text_size(15.0).line_height(20.0).font_semibold().text_color(p.ink).truncate());
    if presets.len > 0 {
        header = header.child(preset_bar);
    }

    let read_lbl: u8[>..] = if bc.selected >= 0 && bc.selected < n {
        let sp = points[bc.selected];
        if sp.event.len > 0 {
            str(point_label(sp), "  ", format_one_dec(safe_vals[bc.selected]), " · ", sp.event)
        } else {
            str(point_label(sp), "  ", format_one_dec(safe_vals[bc.selected]))
        }
    } else {
        str(kui::tr(ui, "Select a point", "选择一个数据点"))
    };

    kui_ui::div(ui)
        .relative()
        .w_full()
        .max_w(560.0)
        .p(16.0)
        .rounded(rad)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(12.0)
        .child(header)
        .child(kui_ui::text_el(ui, range_lbl).text_size(12.0).text_color(p.secondary).truncate())
        .child(plot)
        .child(kui_ui::text_el(ui, read_lbl).text_size(12.0).text_color(p.secondary).truncate())
        .child(strip)
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("demo:brush-chart");
    let sid_drag = kui_ui::eid_child(sid, "drag");
    let total_pts: i64 = 90;

    var bc = new("brush-chart-demo", kui::tr(ui, "Daily activity", "每日活动"), total_pts);
    {
        let r .= ui.state_of(sid);
        if r.initialized {
            let v = r.int_val;
            bc.start = v & 127;
            bc.end = (v >> 7) & 127;
            bc.selected = ((v >> 14) & 127) - 1;
            bc.drag_mode = (v >> 21) & 7;
        }
    }
    {
        let r2 .= ui.state_of(sid_drag);
        if r2.initialized {
            bc.grab_t = r2.float_val;
            bc.orig_start = r2.int_val & 127;
            bc.orig_end = (r2.int_val >> 7) & 127;
        }
    }

    // Exact 90-day upstream story dataset: day in 0..90, sin(day * 0.19), events on indices 61/72/83 ("Day 62/73/84")
    let day_prefix = kui::tr(ui, "Day ", "日期 ");
    let ev_release = kui::tr(ui, "Release", "发布");
    let ev_campaign = kui::tr(ui, "Campaign", "推广");
    let ev_upgrade = kui::tr(ui, "Upgrade", "升级");

    var lbl_bufs: u8[..24][>..] = [];
    var li: i64 = 0;
    while li < total_pts {
        var b: u8[..24] = [];
        format(b, day_prefix, li + 1);
        lbl_bufs.push(b);
        li += 1;
    }

    var points: BrushPoint[>..] = [];
    var i: i64 = 0;
    while i < total_pts {
        let df: f32 = i;
        let val: f32 = 80.0 + df * 0.8 + sin(df * 0.19) * 15.0 + sin(df * 0.57) * 4.0;
        let ev: const u8[:] = if i == 61 {
            ev_release
        } else if i == 72 {
            ev_campaign
        } else if i == 83 {
            ev_upgrade
        } else {
            ""
        };
        points.push(BrushPoint {
            label: lbl_bufs[i],
            day: i + 1,
            value: val,
            event: ev,
        });
        i += 1;
    }

    let presets: BrushPreset[3] = [
        BrushPreset { label: kui::tr(ui, "30 days", "30天"), points: 30 },
        BrushPreset { label: kui::tr(ui, "60 days", "60天"), points: 60 },
        BrushPreset { label: kui::tr(ui, "All", "全部"), points: 0 },
    ];

    let el = render_brush(bc, ui, points, presets);
    {
        let r .= ui.state_of(sid);
        r.initialized = true;
        r.int_val = (bc.start & 127)
            | ((bc.end & 127) << 7)
            | (((bc.selected + 1) & 127) << 14)
            | ((bc.drag_mode & 7) << 21);
    }
    {
        let r2 .= ui.state_of(sid_drag);
        r2.initialized = true;
        r2.float_val = bc.grab_t;
        r2.int_val = (bc.orig_start & 127) | ((bc.orig_end & 127) << 7);
    }
    el
}
