// Streamgraph — Layered organic stream ribbons on Byron-Wattenberg Wiggle baseline with reveal/morph animations, direct labels, keyboard & drag scrubbing.
// Source-to-source pure-K port of KUI registry/src/components/streamgraph.rs & extra_story/charts.rs.

namespace kui_streamgraph;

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

let GRID: i64 = 161;
let PAD_Y: f32 = 10.0;
let PLOT_H: f32 = 260.0;
let AXIS_H: f32 = 26.0;

enum StreamOffset {
    Wiggle,
    Silhouette,
    Zero,
}

struct StreamLayer {
    id: const u8[:],
    label: const u8[:],
    color: kgpui::Hsla,
}

fn layer_new(id: const u8[:], label: const u8[:], color: kgpui::Hsla) -> StreamLayer {
    StreamLayer { id: id, label: label, color: color }
}

struct StreamPoint {
    label: const u8[:] = "",
    axis_label: const u8[:] = "",
    values: f32[..12] = [],
}

fn point_new(label: const u8[:], axis_label: const u8[:], vals: const f32[:]) -> StreamPoint {
    var out: f32[..12] = [];
    var i: i64 = 0;
    while i < vals.len && i < 12 {
        let v = vals[i];
        out.push(if is_finite(v) && v >= 0.0 { v } else { 0.0 });
        i += 1;
    }
    StreamPoint { label: label, axis_label: axis_label, values: out }
}

fn point_value(pt: const StreamPoint&, layer_idx: i64) -> f32 {
    if layer_idx < 0 || layer_idx >= pt.values.len { return 0.0; }
    let v = pt.values[layer_idx];
    if !is_finite(v) || v < 0.0 { return 0.0; }
    v
}

struct StreamInspect {
    index: i64 = -1,
    label: u8[..64] = [],
    total: f32 = 0.0,
}

fn copy_label64(s: const u8[:]) -> u8[..64] {
    var out: u8[..64] = [];
    var i: i64 = 0;
    while i < s.len && i < 64 {
        out.push(s[i]);
        i += 1;
    }
    out
}

struct Streamgraph {
    id_str: const u8[:],
    title: const u8[:],
    unit: const u8[:] = "",
    offset: StreamOffset = StreamOffset.Wiggle,
    direct_labels: bool = true,
    hidden_mask: i64 = 0,
    hidden_hashes: u64[..16] = [],
    pinned_pt: i64 = -1,
    pinned_layer: i64 = -1,
    key_cursor: bool = false,
    visible: bool = true,
    has_inspect: bool = false,
    last_inspect: StreamInspect = StreamInspect {},
}

fn new(id: const u8[:], title: const u8[:], unit: const u8[:] = "") -> Streamgraph {
    Streamgraph {
        id_str: id,
        title: title,
        unit: unit,
        offset: StreamOffset.Wiggle,
        direct_labels: true,
        hidden_mask: 0,
        hidden_hashes: [],
        pinned_pt: -1,
        pinned_layer: -1,
        key_cursor: false,
        visible: true,
        has_inspect: false,
        last_inspect: StreamInspect {},
    }
}

fn with_unit(sg: Streamgraph, unit: const u8[:]) -> Streamgraph { Streamgraph { unit: unit, ..sg } }
fn with_offset(sg: Streamgraph, off: StreamOffset) -> Streamgraph { Streamgraph { offset: off, ..sg } }
fn with_direct_labels(sg: Streamgraph, enabled: bool) -> Streamgraph { Streamgraph { direct_labels: enabled, ..sg } }
fn set_visible(sg: Streamgraph&, vis: bool) { sg.visible = vis; }

fn is_hidden(sg: const Streamgraph&, layer_id: const u8[:], idx: i64 = -1) -> bool {
    let h = kui_ui::eid_hash(layer_id);
    var i: i64 = 0;
    while i < sg.hidden_hashes.len {
        if sg.hidden_hashes[i] == h { return true; }
        i += 1;
    }
    if idx >= 0 && idx < 62 && (sg.hidden_mask & (1 << idx)) != 0 { return true; }
    false
}

fn toggle_layer(sg: Streamgraph&, layers: const StreamLayer[:], idx: i64) {
    if idx < 0 || idx >= layers.len { return; }
    let h = kui_ui::eid_hash(layers[idx].id);
    var found: i64 = -1;
    var i: i64 = 0;
    while i < sg.hidden_hashes.len {
        if sg.hidden_hashes[i] == h { found = i; break; }
        i += 1;
    }
    let off = found >= 0 || (idx < 62 && (sg.hidden_mask & (1 << idx)) != 0);
    if off {
        if found >= 0 {
            var nxt: u64[..16] = [];
            var j: i64 = 0;
            while j < sg.hidden_hashes.len {
                if j != found { nxt.push(sg.hidden_hashes[j]); }
                j += 1;
            }
            sg.hidden_hashes = nxt;
        }
        if idx < 62 { sg.hidden_mask = sg.hidden_mask & (~(1 << idx)); }
    } else {
        var vis: i64 = 0;
        var j: i64 = 0;
        while j < layers.len {
            if !is_hidden(sg, layers[j].id, j) { vis += 1; }
            j += 1;
        }
        if vis > 1 {
            if sg.hidden_hashes.len < 16 { sg.hidden_hashes.push(h); }
            if idx < 62 { sg.hidden_mask = sg.hidden_mask | (1 << idx); }
            if sg.pinned_layer == idx { sg.pinned_layer = -1; }
        }
    }
}

// Grouped thousands with at most one fraction digit (`18,400`, `345.6`).
fn grouped(v: f64) -> u8[>..] {
    var out: u8[>..] = [];
    let safe_v: f64 = if is_finite(v) { v } else { 0.0 };
    if safe_v < 0.0 { out.push('-'); }
    let d10 = round(abs(safe_v) * 10.0) as i64;
    let whole = d10 / 10;
    let frac = d10 % 10;
    let digits = str(whole);
    var i: i64 = 0;
    while i < digits.len {
        if i > 0 && ((digits.len - i) % 3) == 0 { out.push(','); }
        out.push(digits[i]);
        i += 1;
    }
    if frac > 0 { format(out, ".", frac); }
    out
}

fn format_one_dec(v: f32) -> u8[>..] {
    grouped(v)
}

// Exact center-out alternating stack order matching Rust `stack_order`.
// Zero(4) -> [0,1,2,3], Wiggle(4) -> [2,0,1,3], Wiggle(5) -> [4,2,0,1,3].
fn stack_order(count: i64, mode: StreamOffset) -> i64[>..] {
    var out: i64[>..] = [];
    if mode == StreamOffset.Zero {
        var i: i64 = 0;
        while i < count { out.push(i); i += 1; }
        return out;
    }
    var front: i64[>..] = [];
    var back: i64[>..] = [];
    var i: i64 = 0;
    while i < count {
        if i == 0 || (i % 2) == 1 { back.push(i); } else { front.push(i); }
        i += 1;
    }
    var fi = front.len - 1;
    while fi >= 0 { out.push(front[fi]); fi -= 1; }
    var bi: i64 = 0;
    while bi < back.len { out.push(back[bi]); bi += 1; }
    out
}

// Fritsch-Carlson monotone cubic resample onto GRID=161 samples in f64.
fn resample_layer(raw: const f32[:]) -> f32[>..] {
    var out: f32[>..] = [];
    if raw.len == 0 {
        var z: i64 = 0;
        while z < GRID { out.push(0.0); z += 1; }
        return out;
    }
    if raw.len == 1 {
        let v = if is_finite(raw[0]) && raw[0] >= 0.0 { raw[0] } else { 0.0 };
        var z: i64 = 0;
        while z < GRID { out.push(v); z += 1; }
        return out;
    }
    let last = raw.len - 1;
    var slopes: f64[>..] = [];
    var i: i64 = 0;
    while i < last {
        slopes.push((raw[i + 1] as f64) - (raw[i]));
        i += 1;
    }
    var tangents: f64[>..] = [];
    tangents.resize(raw.len, 0.0);
    var ti: i64 = 1;
    while ti < last {
        let s0 = slopes[ti - 1];
        let s1 = slopes[ti];
        let sign0: f64 = if s0 > 0.0 { 1.0 } else if s0 < 0.0 { -1.0 } else { 0.0 };
        let sign1: f64 = if s1 > 0.0 { 1.0 } else if s1 < 0.0 { -1.0 } else { 0.0 };
        let combo = sign0 + sign1;
        if combo != 0.0 {
            tangents[ti] = combo * min(abs(s0 + s1) * 0.25, min(abs(s0), abs(s1)));
        }
        ti += 1;
    }
    if last > 1 {
        tangents[0] = (3.0 * slopes[0] - tangents[1]) * 0.5;
        tangents[last] = (3.0 * slopes[last - 1] - tangents[last - 1]) * 0.5;
    } else {
        tangents[0] = slopes[0];
        tangents[1] = slopes[0];
    }

    var k: i64 = 0;
    while k < GRID {
        let at = ((k as f64) / ((GRID - 1))) * (last);
        let seg = min(last - 1, floor(at) as i64);
        let t = at - (seg);
        let t2 = t * t;
        let t3 = t2 * t;
        let a = raw[seg] as f64;
        let b = raw[seg + 1] as f64;
        let val = (2.0 * t3 - 3.0 * t2 + 1.0) * a
            + (t3 - 2.0 * t2 + t) * tangents[seg]
            + (-2.0 * t3 + 3.0 * t2) * b
            + (t3 - t2) * tangents[seg + 1];
        let lo_v = min(a, b);
        let hi_v = max(a, b);
        out.push(max(lo_v, min(hi_v, val)) as f32);
        k += 1;
    }
    out
}

// Byron-Wattenberg Wiggle baseline in f64 iterating layers in original `0..nl` order, with least-squares drift removal.
fn compute_baseline(resampled: const f32[:], nl: i64, mode: StreamOffset) -> f32[>..] {
    var out: f32[>..] = [];
    out.resize(GRID, 0.0);
    if nl == 0 || mode == StreamOffset.Zero { return out; }

    var totals: f64[>..] = [];
    var j: i64 = 0;
    while j < GRID {
        var s: f64 = 0.0;
        var li: i64 = 0;
        while li < nl {
            s += resampled[li * GRID + j];
            li += 1;
        }
        totals.push(s);
        j += 1;
    }
    if mode == StreamOffset.Silhouette {
        var sj: i64 = 0;
        while sj < GRID {
            out[sj] = (-totals[sj] * 0.5) as f32;
            sj += 1;
        }
        return out;
    }

    var g: f64[>..] = [];
    g.resize(GRID, 0.0);
    var gj: i64 = 1;
    while gj < GRID {
        var s1: f64 = 0.0;
        var s2: f64 = 0.0;
        var below: f64 = 0.0;
        var li: i64 = 0;
        while li < nl {
            let cur = resampled[li * GRID + gj] as f64;
            let prev = resampled[li * GRID + (gj - 1)] as f64;
            let change = cur - prev;
            s1 += cur;
            s2 += (below + change * 0.5) * cur;
            below += change;
            li += 1;
        }
        g[gj] = g[gj - 1] - (if s1 != 0.0 { s2 / s1 } else { 0.0 });
        gj += 1;
    }

    let mx: f64 = ((GRID - 1)) * 0.5;
    var my: f64 = 0.0;
    var cj: i64 = 0;
    while cj < GRID {
        my += g[cj] + totals[cj] * 0.5;
        cj += 1;
    }
    my /= GRID;
    var num: f64 = 0.0;
    var den: f64 = 0.0;
    var rj: i64 = 0;
    while rj < GRID {
        let c = g[rj] + totals[rj] * 0.5;
        let dx = (rj) - mx;
        num += dx * (c - my);
        den += dx * dx;
        rj += 1;
    }
    let slope = if den != 0.0 { num / den } else { 0.0 };
    var oj: i64 = 0;
    while oj < GRID {
        out[oj] = (g[oj] - (my + slope * ((oj) - mx))) as f32;
        oj += 1;
    }
    out
}

// Axis labels that fit: at most one per 72px counted back from latest.
fn axis_picks(points: const StreamPoint[:], width: f32) -> i64[>..] {
    var labeled: i64[>..] = [];
    var i: i64 = 0;
    while i < points.len {
        if points[i].axis_label.len > 0 { labeled.push(i); }
        i += 1;
    }
    var out: i64[>..] = [];
    if width <= 0.0 || labeled.len == 0 { return out; }
    if labeled.len == 1 { out.push(labeled[0]); return out; }
    let slots = max(2.0, floor(width / 72.0));
    let stride = max(1, ceil((labeled.len) / slots) as i64);
    var rev: i64[>..] = [];
    var rank: i64 = 0;
    var ri = labeled.len - 1;
    while ri >= 0 {
        if (rank % stride) == 0 { rev.push(labeled[ri]); }
        rank += 1;
        ri -= 1;
    }
    var oi = rev.len - 1;
    while oi >= 0 {
        out.push(rev[oi]);
        oi -= 1;
    }
    out
}

fn intersects_viewport(b: kui_ui::Bounds, vp_w: f32, vp_h: f32) -> bool {
    b.size.width > 0.0
        && b.size.height > 0.0
        && b.origin.x < vp_w
        && b.origin.y < vp_h
        && b.origin.x + b.size.width > 0.0
        && b.origin.y + b.size.height > 0.0
}

fn render_stream_points(
    sg: Streamgraph&,
    ui: kui_ui::Ui&,
    layers: const StreamLayer[:],
    points: const StreamPoint[:],
) -> kui_ui::El {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let base = kui_ui::eid_hash(sg.id_str);
    let plot_id = kui_ui::eid_child(base, "plot");
    let anim_id = kui_ui::eid_child(base, "anim");
    let tip_id = kui_ui::eid_child(base, "tip");
    let layer_anim_base = kui_ui::eid_child(base, "la");

    let nl = layers.len;
    let n_pts = points.len;
    let empty = nl == 0 || n_pts == 0;

    // Legend hover & click/keyboard toggle
    var legend_hover: i64 = -1;
    var li_l: i64 = 0;
    while li_l < nl {
        let lid = kui_ui::eid_index(kui_ui::eid_child(base, "leg"), li_l);
        if ui.is_hovered(lid) && !is_hidden(sg, layers[li_l].id, li_l) {
            legend_hover = li_l;
        }
        let key_act = ui.is_focused(lid)
            && (ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space") || ui.key_pressed_named(" "));
        if ui.was_clicked(lid) || (key_act && !ui.was_clicked_keyboard(lid)) {
            toggle_layer(sg, layers, li_l);
        }
        li_l += 1;
    }

    var vis_layers: i64[>..] = [];
    var vl_i: i64 = 0;
    while vl_i < nl {
        if !is_hidden(sg, layers[vl_i].id, vl_i) { vis_layers.push(vl_i); }
        vl_i += 1;
    }

    // Responsive plot width (zero overflow on 320px/390px)
    let pb_bounds = ui.bounds_of(plot_id);
    let has_bounds = pb_bounds.size.width > 10.0 && pb_bounds.size.height > 10.0;
    let card_pad: f32 = 16.0;
    let fallback_w = min(560.0 - card_pad * 2.0, max(160.0, ui.viewport_w - card_pad * 2.0 - 2.0));
    let plot_w: f32 = if has_bounds { min(fallback_w, pb_bounds.size.width) } else { fallback_w };

    // Viewport reveal & per-layer visibility weight morph (0.4s)
    let on_screen = sg.visible && (!has_bounds || intersects_viewport(pb_bounds, ui.viewport_w, ui.viewport_h));
    var moving = false;
    var reveal_v: f32 = 1.0;
    {
        let ast .= ui.state_of(anim_id);
        if !ast.initialized {
            ast.initialized = true;
            ast.primary_slide.reset(0.0);
            ast.bool_val = false;
        }
        if on_screen && !ast.bool_val {
            ast.bool_val = true;
            ast.primary_slide.duration(1.0, 0.90, rm);
        }
        let rv, rmv = ast.primary_slide.value(rm);
        reveal_v = if rm { 1.0 } else { kui_ui::clamp01(rv) };
        if rmv { moving = true; }
    }

    var layer_weight: f32[>..] = [];
    var lwi: i64 = 0;
    while lwi < nl {
        let tgt: f32 = if is_hidden(sg, layers[lwi].id, lwi) { 0.0 } else { 1.0 };
        let leid = kui_ui::eid_index(layer_anim_base, lwi);
        var wv = tgt;
        {
            let lst .= ui.state_of(leid);
            if !lst.initialized {
                lst.initialized = true;
                lst.primary_slide.reset(tgt);
            } else {
                lst.primary_slide.duration(tgt, 0.40, rm);
            }
            let v, act = lst.primary_slide.value(rm);
            wv = kui_ui::clamp01(v);
            if act { moving = true; }
        }
        layer_weight.push(wv);
        lwi += 1;
    }

    let stack = stack_order(nl, sg.offset);

    // Resample each layer onto GRID=161 scaled by animated layer_weight
    var resampled: f32[>..] = [];
    var rli: i64 = 0;
    while rli < nl {
        var raw: f32[>..] = [];
        var pt: i64 = 0;
        while pt < n_pts {
            raw.push(point_value(points[pt], rli));
            pt += 1;
        }
        let curve = resample_layer(raw);
        let wt = layer_weight[rli];
        var j: i64 = 0;
        while j < GRID {
            resampled.push(curve[j] * wt);
            j += 1;
        }
        rli += 1;
    }

    let g = compute_baseline(resampled, nl, sg.offset);

    // Envelopes with viewport reveal expanding from center
    var lower: f32[>..] = [];
    var upper: f32[>..] = [];
    lower.resize(nl * GRID, 0.0);
    upper.resize(nl * GRID, 0.0);
    var running: f32[>..] = [];
    var rj_i: i64 = 0;
    while rj_i < GRID { running.push(g[rj_i]); rj_i += 1; }
    var si_s: i64 = 0;
    while si_s < stack.len {
        let li = stack[si_s];
        var j: i64 = 0;
        while j < GRID {
            lower[li * GRID + j] = running[j];
            running[j] += resampled[li * GRID + j];
            upper[li * GRID + j] = running[j];
            j += 1;
        }
        si_s += 1;
    }

    var lo: f32 = 1e30;
    var hi: f32 = -1e30;
    var bj: i64 = 0;
    while bj < GRID {
        if g[bj] < lo { lo = g[bj]; }
        if running[bj] > hi { hi = running[bj]; }
        bj += 1;
    }
    if empty || hi - lo < 0.001 { lo = -1.0; hi = 1.0; }
    let span = hi - lo;

    // Keyboard navigation on plot (`on_focus` selects latest n-1, Left/Right, PageUp/PageDown, Home/End, Up/Down, Escape)
    if !empty && ui.is_focused(plot_id) {
        let step_pg = max(1, round((n_pts as f32) / 6.0) as i64);
        if ui.key_pressed_named("Left") || ui.key_pressed_named("ArrowLeft") {
            let cur = if sg.pinned_pt < 0 { n_pts - 1 } else { sg.pinned_pt };
            sg.pinned_pt = max(0, cur - 1);
            sg.key_cursor = true;
        } else if ui.key_pressed_named("Right") || ui.key_pressed_named("ArrowRight") {
            let cur = if sg.pinned_pt < 0 { n_pts - 1 } else { sg.pinned_pt };
            sg.pinned_pt = min(n_pts - 1, cur + 1);
            sg.key_cursor = true;
        } else if ui.key_pressed_named("PageUp") {
            let cur = if sg.pinned_pt < 0 { n_pts - 1 } else { sg.pinned_pt };
            sg.pinned_pt = max(0, cur - step_pg);
            sg.key_cursor = true;
        } else if ui.key_pressed_named("PageDown") {
            let cur = if sg.pinned_pt < 0 { n_pts - 1 } else { sg.pinned_pt };
            sg.pinned_pt = min(n_pts - 1, cur + step_pg);
            sg.key_cursor = true;
        } else if ui.key_pressed_named("Home") {
            sg.pinned_pt = 0;
            sg.key_cursor = true;
        } else if ui.key_pressed_named("End") {
            sg.pinned_pt = n_pts - 1;
            sg.key_cursor = true;
        } else if ui.key_pressed_named("Up") || ui.key_pressed_named("ArrowUp") {
            if vis_layers.len > 0 {
                var pos: i64 = -1;
                var k: i64 = 0;
                while k < vis_layers.len { if vis_layers[k] == sg.pinned_layer { pos = k; break; } k += 1; }
                sg.pinned_layer = if pos < 0 { vis_layers[0] } else { vis_layers[(pos + vis_layers.len - 1) % vis_layers.len] };
                if sg.pinned_pt < 0 { sg.pinned_pt = n_pts - 1; }
                sg.key_cursor = true;
            }
        } else if ui.key_pressed_named("Down") || ui.key_pressed_named("ArrowDown") {
            if vis_layers.len > 0 {
                var pos: i64 = -1;
                var k: i64 = 0;
                while k < vis_layers.len { if vis_layers[k] == sg.pinned_layer { pos = k; break; } k += 1; }
                sg.pinned_layer = if pos < 0 { vis_layers[0] } else { vis_layers[(pos + 1) % vis_layers.len] };
                if sg.pinned_pt < 0 { sg.pinned_pt = n_pts - 1; }
                sg.key_cursor = true;
            }
        } else if ui.key_pressed_named("Escape") {
            sg.pinned_pt = -1;
            sg.pinned_layer = -1;
            sg.key_cursor = false;
        } else if sg.pinned_pt < 0 {
            sg.pinned_pt = n_pts - 1;
            sg.key_cursor = true;
        }
    }

    // Pointer hover, click, & mouse-drag scrubbing
    var hover_pt: i64 = -1;
    var hover_layer: i64 = -1;
    let dragging_plot = ui.is_pressed(plot_id) && ui.mouse_down_left;
    if !empty && has_bounds && (ui.is_hovered(plot_id) || ui.was_clicked(plot_id) || dragging_plot) {
        let lx = ui.mouse_pos.x - pb_bounds.origin.x;
        let ly = ui.mouse_pos.y - pb_bounds.origin.y;
        if (lx >= 0.0 && lx <= plot_w && ly >= 0.0 && ly <= PLOT_H) || dragging_plot {
            let share = kui_ui::clamp01(lx / max(1.0, plot_w));
            let gj = min(GRID - 1, max(0, round(share * ((GRID - 1))) as i64));
            let pt_i = min(n_pts - 1, max(0, round(share * (max(1, n_pts - 1))) as i64));
            var li_h: i64 = 0;
            while li_h < nl {
                if !is_hidden(sg, layers[li_h].id, li_h) {
                    let top_y = PAD_Y + (1.0 - (upper[li_h * GRID + gj] - lo) / span) * (PLOT_H - PAD_Y * 2.0);
                    let bot_y = PAD_Y + (1.0 - (lower[li_h * GRID + gj] - lo) / span) * (PLOT_H - PAD_Y * 2.0);
                    if ly >= top_y - 1.5 && ly <= bot_y + 1.5 { hover_layer = li_h; }
                }
                li_h += 1;
            }
            if ui.was_clicked(plot_id) || dragging_plot {
                sg.pinned_pt = pt_i;
                sg.pinned_layer = hover_layer;
                sg.key_cursor = false;
            } else {
                hover_pt = pt_i;
                if ui.has_mouse_move() { sg.key_cursor = false; }
            }
        }
    }

    if sg.pinned_pt >= n_pts { sg.pinned_pt = -1; }
    let reading_pt = if hover_pt >= 0 { hover_pt } else { sg.pinned_pt };
    let display_layer = if hover_layer >= 0 { hover_layer } else if legend_hover >= 0 { legend_hover } else { sg.pinned_layer };

    if reading_pt >= 0 && reading_pt < n_pts {
        var tot_r: f32 = 0.0;
        var ri_t: i64 = 0;
        while ri_t < nl {
            if !is_hidden(sg, layers[ri_t].id, ri_t) { tot_r += point_value(points[reading_pt], ri_t); }
            ri_t += 1;
        }
        sg.has_inspect = true;
        sg.last_inspect = StreamInspect { index: reading_pt, label: copy_label64(points[reading_pt].label), total: tot_r };
    }

    // Gliding crosshair cursor + tooltip position & fade
    var cur_x: f32 = 0.0;
    var tip_x: f32 = 8.0;
    var tip_y: f32 = 16.0;
    var tip_show: f32 = 0.0;
    var tip_pt: i64 = reading_pt;
    let tip_w: f32 = 188.0;
    let tip_h: f32 = 40.0 + (max(1, vis_layers.len)) * 22.0;
    {
        let tst .= ui.state_of(tip_id);
        if !tst.initialized {
            tst.initialized = true;
            tst.int_val = -1;
            tst.hover_slide.reset(0.0);
        }
        if reading_pt >= 0 && reading_pt < n_pts {
            let share: f32 = if n_pts > 1 { (reading_pt as f32) / ((n_pts - 1)) } else { 0.5 };
            let cx = share * plot_w;
            let gj = min(GRID - 1, max(0, round(share * ((GRID - 1))) as i64));
            var focus_y = PLOT_H * 0.5;
            if display_layer >= 0 && display_layer < nl {
                let mid_v = (upper[display_layer * GRID + gj] + lower[display_layer * GRID + gj]) * 0.5;
                focus_y = PAD_Y + (1.0 - (mid_v - lo) / span) * (PLOT_H - PAD_Y * 2.0);
            }
            let tx = if cx + 14.0 + tip_w <= plot_w { cx + 14.0 } else { max(4.0, cx - 14.0 - tip_w) };
            let ty = max(6.0, min(max(6.0, PLOT_H - tip_h - 6.0), focus_y - tip_h * 0.5));
            if tst.int_val < 0 {
                tst.primary_slide.reset(tx);
                tst.secondary_slide.reset(ty);
                tst.press_slide.reset(cx);
            } else {
                tst.primary_slide.duration(tx, 0.26, rm);
                tst.secondary_slide.duration(ty, 0.26, rm);
                tst.press_slide.duration(cx, 0.26, rm);
            }
            tst.int_val = reading_pt;
            tst.hover_slide.duration(1.0, 0.16, rm);
        } else {
            tst.hover_slide.duration(0.0, 0.16, rm);
        }
        let gx, gxm = tst.primary_slide.value(rm);
        let gy, gym = tst.secondary_slide.value(rm);
        let cxv, cxm = tst.press_slide.value(rm);
        let tsv, tsm = tst.hover_slide.value(rm);
        tip_x = gx;
        tip_y = gy;
        cur_x = cxv;
        tip_show = kui_ui::clamp01(tsv);
        tip_pt = tst.int_val;
        if gxm || gym || cxm || tsm { moving = true; }
    }

    if moving && on_screen {
        ui.request_animation_frame();
    }

    // Paint vector ribbons + FULL closed-polygon 2px separation strokes + crosshair
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    if !empty {
        var si_p: i64 = 0;
        while si_p < stack.len {
            let li = stack[si_p];
            if layer_weight[li] > 0.005 {
                let dim = display_layer >= 0 && display_layer != li;
                let alpha: f32 = if display_layer == li { 1.0 } else if dim { 0.2788 } else { 0.82 };

                pb.reset();
                var j: i64 = 0;
                while j < GRID {
                    let x = ((j as f32) / ((GRID - 1))) * plot_w;
                    let ctr = (g[j] + running[j]) * 0.5;
                    let uv = ctr + (upper[li * GRID + j] - ctr) * reveal_v;
                    let y = PAD_Y + (1.0 - (uv - lo) / span) * (PLOT_H - PAD_Y * 2.0);
                    if j == 0 { pb.move_to(kui_ui::point(x, y)); } else { pb.line_to(kui_ui::point(x, y)); }
                    j += 1;
                }
                var rj = GRID - 1;
                while rj >= 0 {
                    let x = ((rj as f32) / ((GRID - 1))) * plot_w;
                    let ctr = (g[rj] + running[rj]) * 0.5;
                    let lv = ctr + (lower[li * GRID + rj] - ctr) * reveal_v;
                    let y = PAD_Y + (1.0 - (lv - lo) / span) * (PLOT_H - PAD_Y * 2.0);
                    pb.line_to(kui_ui::point(x, y));
                    rj -= 1;
                }
                pb.close();
                pb.fill_into(dl, layers[li].color.opacity(alpha));
                // Full closed-polygon 2.0px panel separation stroke (both upper and lower edges!)
                pb.stroke_into(dl, 2.0, p.panel, false);
            }
            si_p += 1;
        }

        if tip_show > 0.01 && tip_pt >= 0 && tip_pt < n_pts {
            pb.reset();
            pb.move_to(kui_ui::point(cur_x, 0.0));
            pb.line_to(kui_ui::point(cur_x, PLOT_H));
            pb.stroke_into(dl, 1.0, p.ink.opacity(0.50 * tip_show), false);
        }
    }

    let plot_aria: u8[>..] = if is_zh {
        str(sg.title, "。使用左右键移动时间点，上下键切换层级")
    } else {
        str(sg.title, ". Use Left and Right to move through points, Up and Down to cycle layers")
    };

    var graph = kui_ui::div(ui)
        .id_u64(plot_id)
        .role(kgpui::Role.Figure)
        .aria_label(plot_aria)
        .tab_index(if empty { -1 } else { 0 })
        .focus_ring(p.focus)
        .relative()
        .w_full()
        .h(PLOT_H)
        .cursor_pointer();

    if empty {
        graph = graph
            .flex_row()
            .items_center()
            .justify_center()
            .child(
                kui_ui::text_el(ui, kui::tr(ui, "No data for this range", "该范围暂无数据"))
                    .text_size(14.0)
                    .text_color(p.faint),
            );
    } else {
        graph = graph.child(kui_ui::canvas_el(ui, plot_w, PLOT_H, dl.vertices).absolute().left(0.0).top(0.0));

        // Direct 8-tap panel-outlined labels (NO pill box!) with spot hysteresis (1.25x)
        if sg.direct_labels {
            let ox_taps: f32[8] = [-1.0, 1.0, 0.0, 0.0, -0.7, 0.7, -0.7, 0.7];
            let oy_taps: f32[8] = [0.0, 0.0, -1.0, 1.0, -0.7, -0.7, 0.7, 0.7];
            let spot_base = kui_ui::eid_child(base, "spot");
            var li_d: i64 = 0;
            while li_d < nl {
                if !is_hidden(sg, layers[li_d].id, li_d) {
                    var best_j: i64 = 4;
                    var best_w: f32 = -1.0;
                    var j: i64 = 4;
                    while j < GRID - 4 {
                        let w_j = upper[li_d * GRID + j] - lower[li_d * GRID + j];
                        if w_j > best_w { best_w = w_j; best_j = j; }
                        j += 1;
                    }
                    // Spot hysteresis: retain previous spot unless best_w > 1.25 * prev_w
                    let sp_st .= ui.state_of(kui_ui::eid_index(spot_base, li_d));
                    if sp_st.initialized && sp_st.int_val >= 4 && sp_st.int_val < GRID - 4 {
                        let pj = sp_st.int_val;
                        let prev_w = upper[li_d * GRID + pj] - lower[li_d * GRID + pj];
                        if best_w <= prev_w * 1.25 {
                            best_j = pj;
                            best_w = prev_w;
                        } else {
                            sp_st.int_val = best_j;
                        }
                    } else {
                        sp_st.initialized = true;
                        sp_st.int_val = best_j;
                    }

                    let thick_px = (best_w / span) * (PLOT_H - PAD_Y * 2.0) * reveal_v;
                    let text_w = kui_ui::measure_text_width(layers[li_d].label, 12.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Medium);
                    if thick_px >= 19.0 && text_w + 16.0 < plot_w {
                        let lx = max(6.0, min(max(6.0, plot_w - text_w - 6.0), ((best_j as f32) / ((GRID - 1))) * plot_w - text_w * 0.5));
                        let mid_v = (upper[li_d * GRID + best_j] + lower[li_d * GRID + best_j]) * 0.5;
                        let ly = max(4.0, min(PLOT_H - 18.0, PAD_Y + (1.0 - (mid_v - lo) / span) * (PLOT_H - PAD_Y * 2.0) - 8.0));
                        let dim = display_layer >= 0 && display_layer != li_d;
                        let op: f32 = if dim { 0.35 } else { 1.0 };
                        var lbl_wrap = kui_ui::div(ui).absolute().left(lx).top(ly).opacity(op);
                        var tap: i64 = 0;
                        while tap < 8 {
                            lbl_wrap = lbl_wrap.child(
                                kui_ui::text_el(ui, layers[li_d].label)
                                    .absolute()
                                    .left(ox_taps[tap])
                                    .top(oy_taps[tap])
                                    .text_size(12.0)
                                    .font_medium()
                                    .text_color(p.panel)
                                    .whitespace_nowrap(),
                            );
                            tap += 1;
                        }
                        lbl_wrap = lbl_wrap.child(
                            kui_ui::text_el(ui, layers[li_d].label)
                                .text_size(12.0)
                                .font_medium()
                                .text_color(p.ink)
                                .whitespace_nowrap(),
                        );
                        graph = graph.child(lbl_wrap);
                    }
                }
                li_d += 1;
            }
        }

        // Gliding multi-layer tooltip using caller point.label (NO hardcoded "Week N"!)
        if tip_show > 0.01 && tip_pt >= 0 && tip_pt < n_pts {
            var tip = kui_ui::div(ui)
                .absolute()
                .left(tip_x)
                .top(tip_y)
                .min_w(156.0)
                .max_w(256.0)
                .px_pad(12.0)
                .py_pad(10.0)
                .rounded(14.0)
                .bg(p.tray)
                .border_1()
                .border_color(p.line)
                .shadow_lg()
                .opacity(tip_show)
                .flex_col()
                .gap(4.0)
                .child(kui_ui::text_el(ui, points[tip_pt].label).text_size(12.0).text_color(p.secondary).whitespace_nowrap());

            var ri = stack.len - 1;
            while ri >= 0 {
                let li = stack[ri];
                if !is_hidden(sg, layers[li].id, li) {
                    let v = point_value(points[tip_pt], li);
                    let dim = display_layer >= 0 && display_layer != li;
                    let val_txt: u8[>..] = if sg.unit.len > 0 { str(grouped(v), " ", sg.unit) } else { grouped(v) };
                    tip = tip.child(
                        kui_ui::div(ui)
                            .w_full()
                            .opacity(if dim { 0.50 } else { 1.0 })
                            .flex_row()
                            .items_center()
                            .gap(8.0)
                            .child(kui_ui::div(ui).w(10.0).h(2.5).rounded(2.0).bg(layers[li].color).flex_none())
                            .child(kui_ui::text_el(ui, layers[li].label).flex_1().min_w(0.0).text_size(14.0).line_height(20.0).text_color(if display_layer == li { p.ink } else { p.secondary }).truncate())
                            .child(kui_ui::text_el(ui, val_txt).flex_none().text_size(14.0).line_height(20.0).font_medium().text_color(p.ink).whitespace_nowrap()),
                    );
                }
                ri -= 1;
            }
            graph = graph.child(tip);
        }

        // Hidden screen-reader table (`stream-readings`)
        var sr_table = kui_ui::div(ui)
            .id_u64(kui_ui::eid_child(base, "stream-readings"))
            .role(kgpui::Role.Table)
            .aria_label(sg.title)
            .absolute()
            .left(0.0)
            .top(0.0)
            .w(1.0)
            .h(1.0)
            .overflow_hidden()
            .opacity(0.0);
        var sri: i64 = 0;
        while sri < n_pts {
            var row_tot: f64 = 0.0;
            var rl: i64 = 0;
            while rl < nl { if !is_hidden(sg, layers[rl].id, rl) { row_tot += point_value(points[sri], rl); } rl += 1; }
            sr_table = sr_table.child(
                kui_ui::div(ui)
                    .role(kgpui::Role.Row)
                    .aria_label(str(points[sri].label, ": ", grouped(row_tot))),
            );
            sri += 1;
        }
        graph = graph.child(sr_table);
    }

    // Dynamic `axis_picks` X-axis (<= 1 per 72px counted back from latest)
    var axis_row = kui_ui::div(ui).relative().w_full().h(AXIS_H);
    let picks = axis_picks(points, plot_w);
    var pk_i: i64 = 0;
    while pk_i < picks.len {
        let p_idx = picks[pk_i];
        let lbl = points[p_idx].axis_label;
        let tw = kui_ui::measure_text_width(lbl, 12.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Regular);
        let share: f32 = if n_pts > 1 { (p_idx as f32) / ((n_pts - 1)) } else { 0.5 };
        let lx = max(0.0, min(max(0.0, plot_w - tw), plot_w * share - tw * 0.5));
        axis_row = axis_row.child(
            kui_ui::text_el(ui, lbl)
                .absolute()
                .left(lx)
                .top(6.0)
                .text_size(12.0)
                .text_color(p.faint)
                .whitespace_nowrap(),
        );
        pk_i += 1;
    }

    // Legend pills (no hover_bg, 10x10 swatch container centering 6x6 hidden swatch, aria_toggled)
    var legend = kui_ui::div(ui).w_full().flex_row().flex_wrap().gap(4.0);
    var leg_i: i64 = 0;
    while leg_i < nl {
        let lid = kui_ui::eid_index(kui_ui::eid_child(base, "leg"), leg_i);
        let is_off = is_hidden(sg, layers[leg_i].id, leg_i);
        let focused = display_layer == leg_i;
        let hov = ui.is_hovered(lid);
        let dim = display_layer >= 0 && !focused;
        legend = legend.child(
            kui_ui::div(ui)
                .id_u64(lid)
                .role(kgpui::Role.Button)
                .aria_label(layers[leg_i].label)
                .aria_toggled(if !is_off { kgpui::Toggled.True } else { kgpui::Toggled.False })
                .tab_index(0)
                .focus_ring(p.focus)
                .flex_none()
                .h(32.0)
                .pl(8.0)
                .pr(10.0)
                .rounded(rad)
                .bg(if focused { p.ink.opacity(0.05) } else { kgpui::transparent_black() })
                .opacity(if dim { 0.56 } else if is_off { 0.50 } else { 1.0 })
                .flex_row()
                .items_center()
                .gap(8.0)
                .cursor_pointer()
                .child(
                    kui_ui::div(ui)
                        .size(10.0)
                        .flex_none()
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .child(
                            kui_ui::div(ui)
                                .size(if is_off { 6.0 } else { 10.0 })
                                .rounded(3.0)
                                .bg(layers[leg_i].color.opacity(if is_off { 0.35 } else { 1.0 })),
                        ),
                )
                .child(
                    kui_ui::text_el(ui, layers[leg_i].label)
                        .text_size(14.0)
                        .line_height(20.0)
                        .text_color(if is_off { p.faint } else if focused || hov { p.ink } else { p.secondary })
                        .whitespace_nowrap(),
                ),
        );
        leg_i += 1;
    }

    // Bottom detail hint listing EVERY visible layer at the inspected point
    var hint_str: u8[>..] = [];
    if reading_pt >= 0 && reading_pt < n_pts {
        hint_str.append(points[reading_pt].label);
        hint_str.append("  ");
        var first_l = true;
        var hl: i64 = 0;
        while hl < nl {
            if !is_hidden(sg, layers[hl].id, hl) {
                if !first_l { hint_str.append(" · "); }
                first_l = false;
                hint_str.append(layers[hl].label);
                hint_str.push(' ');
                hint_str.append(grouped(point_value(points[reading_pt], hl)));
            }
            hl += 1;
        }
    } else {
        hint_str.append(kui::tr(ui, "Select a point to inspect", "选择数据点查看"));
    }

    kui_ui::div(ui)
        .w_full()
        .max_w(560.0)
        .p(card_pad)
        .rounded(rad)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(16.0)
        .child(kui_ui::text_el(ui, sg.title).text_size(15.0).line_height(20.0).font_semibold().text_color(p.ink).truncate())
        .child(legend)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_col()
                .child(graph)
                .child(axis_row),
        )
        .child(kui_ui::text_el(ui, hint_str).text_size(12.0).line_height(17.0).text_color(p.secondary).truncate())
}

// Backward-compatible wrapper converting flat matrix + month labels into StreamPoints.
fn render_stream(
    sg: Streamgraph&,
    ui: kui_ui::Ui&,
    layers: const StreamLayer[:],
    vals_flat: const f32[:],
    n_pts: i64,
    month_labels: const (const u8[:])[:],
) -> kui_ui::El {
    let nl = layers.len;
    var pts: StreamPoint[>..] = [];
    var pt_labels: u8[..24][>..] = [];
    var i: i64 = 0;
    while i < n_pts {
        var lb: u8[..24] = [];
        format(lb, i + 1);
        pt_labels.push(lb);
        i += 1;
    }
    var pi: i64 = 0;
    while pi < n_pts {
        var row_v: f32[>..] = [];
        var li: i64 = 0;
        while li < nl {
            let idx = pi * nl + li;
            row_v.push(if idx < vals_flat.len { vals_flat[idx] } else { 0.0 });
            li += 1;
        }
        var ax_l: const u8[:] = "";
        if month_labels.len > 0 && n_pts > 1 {
            var mi: i64 = 0;
            while mi < month_labels.len {
                let target_p = round(((mi as f32) / (max(1, month_labels.len - 1))) * ((n_pts - 1))) as i64;
                if target_p == pi { ax_l = month_labels[mi]; break; }
                mi += 1;
            }
        }
        pts.push(point_new(pt_labels[pi], ax_l, row_v));
        pi += 1;
    }
    render_stream_points(sg, ui, layers, pts)
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("demo:streamgraph");
    var sg = new(
        "streamgraph-demo",
        kui::tr(ui, "Support tickets by topic", "各主题工单量"),
        kui::tr(ui, "tickets", "单"),
    );
    {
        let r .= ui.state_of(sid);
        if r.initialized {
            sg.hidden_mask = r.int_val & 15;
            sg.pinned_pt = ((r.int_val >> 4) & 31) - 1;
            sg.pinned_layer = ((r.int_val >> 9) & 7) - 1;
            sg.key_cursor = r.bool_val;
        }
    }

    let layers: StreamLayer[4] = [
        layer_new("bugs", kui::tr(ui, "Bugs", "缺陷"), kui_ui::rgb(0x55adff)),
        layer_new("billing", kui::tr(ui, "Billing", "账单"), kui_ui::rgb(0x9c37be)),
        layer_new("onboarding", kui::tr(ui, "Onboarding", "新手引导"), kui_ui::rgb(0xe66e00)),
        layer_new("account", kui::tr(ui, "Account", "账户"), kui_ui::rgb(0x00a861)),
    ];
    let pt_names_en: (const u8[:])[12] = [
        "Week 1", "Week 2", "Week 3", "Week 4", "Week 5", "Week 6",
        "Week 7", "Week 8", "Week 9", "Week 10", "Week 11", "Week 12",
    ];
    let pt_names_zh: (const u8[:])[12] = [
        "第 1 周", "第 2 周", "第 3 周", "第 4 周", "第 5 周", "第 6 周",
        "第 7 周", "第 8 周", "第 9 周", "第 10 周", "第 11 周", "第 12 周",
    ];
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let months: (const u8[:])[4] = [
        kui::tr(ui, "Mar", "3月"),
        kui::tr(ui, "Apr", "4月"),
        kui::tr(ui, "May", "5月"),
        kui::tr(ui, "Jun", "6月"),
    ];

    var pts: StreamPoint[>..] = [];
    var week: i64 = 0;
    while week < 12 {
        var rv: f32[4] = [0.0, 0.0, 0.0, 0.0];
        var layer: i64 = 0;
        while layer < 4 {
            let ang = sin(((week as f32) * 0.55 + (layer) * 1.2));
            rv[layer] = 14.0 + (layer) * 3.0 + ang * 7.0 + (week as f32) * ((layer + 1)) * 0.25;
            layer += 1;
        }
        let ax: const u8[:] = if week == 0 { months[0] } else if week == 3 { months[1] } else if week == 7 { months[2] } else if week == 11 { months[3] } else { "" };
        let plbl = if is_zh { pt_names_zh[week] } else { pt_names_en[week] };
        pts.push(point_new(plbl, ax, rv));
        week += 1;
    }

    let el = render_stream_points(sg, ui, layers, pts);
    {
        let r .= ui.state_of(sid);
        r.initialized = true;
        r.bool_val = sg.key_cursor;
        r.int_val = (sg.hidden_mask & 15) | (((sg.pinned_pt + 1) & 31) << 4) | (((sg.pinned_layer + 1) & 7) << 9);
    }
    el
}
