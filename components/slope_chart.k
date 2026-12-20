// SlopeChart — Paired two-period slope comparison with anti-collision label spreading, animated reveal/morph, rank moves, and gliding tooltip.
// Source-to-source pure-K port of KUI registry/src/components/slope_chart.rs & extra_story/charts.rs.

namespace kui_slope_chart;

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
import primitives.glyph;

let HIGHLIGHT_HEX: u32 = 0x55adff;
let HEAD: f32 = 28.0;
let PAD: f32 = 14.0;
let LABEL_GAP: f32 = 20.0;
let NEAR: f32 = 22.0;
let MORPH_SECONDS: f32 = 0.46;
let TIP_SECONDS: f32 = 0.26;
let TIP_FADE: f32 = 0.16;
let TIP_W: f32 = 180.0;
let TIP_H: f32 = 104.0;

struct SlopeSeries {
    id: const u8[:],
    label: const u8[:],
    before: f32,
    after: f32,
}

fn series_new(id: const u8[:], label: const u8[:], before: f32, after: f32) -> SlopeSeries {
    SlopeSeries {
        id: id,
        label: label,
        before: if is_finite(before) { before } else { 0.0 },
        after: if is_finite(after) { after } else { 0.0 },
    }
}

struct SlopeInspect {
    id: const u8[:] = "",
    before: f32 = 0.0,
    after: f32 = 0.0,
}

struct SlopeChart {
    id_str: const u8[:],
    label: const u8[:],
    meta: const u8[:] = "",
    start_label: const u8[:] = "Before",
    end_label: const u8[:] = "After",
    highlight_id: const u8[:] = "",
    ranks: bool = true,
    value_prefix: const u8[:] = "",
    value_suffix: const u8[:] = "",
    row_height: f32 = 44.0,
    empty_label: const u8[:] = "No data",
    active: i64 = -1,
    key_cursor: bool = false,
    visible: bool = true,
    has_inspect: bool = false,
    last_inspect: SlopeInspect = SlopeInspect {},
}

fn new(id: const u8[:], label: const u8[:]) -> SlopeChart {
    SlopeChart {
        id_str: id,
        label: label,
        meta: "",
        start_label: "Before",
        end_label: "After",
        highlight_id: "",
        ranks: true,
        value_prefix: "",
        value_suffix: "",
        row_height: 44.0,
        empty_label: "No data",
        active: -1,
        key_cursor: false,
        visible: true,
        has_inspect: false,
        last_inspect: SlopeInspect {},
    }
}

fn with_meta(sc: SlopeChart, meta: const u8[:]) -> SlopeChart { SlopeChart { meta: meta, ..sc } }
fn with_start_label(sc: SlopeChart, label: const u8[:]) -> SlopeChart { SlopeChart { start_label: label, ..sc } }
fn with_end_label(sc: SlopeChart, label: const u8[:]) -> SlopeChart { SlopeChart { end_label: label, ..sc } }
fn with_highlight(sc: SlopeChart, id: const u8[:]) -> SlopeChart { SlopeChart { highlight_id: id, ..sc } }
fn with_ranks(sc: SlopeChart, ranks: bool) -> SlopeChart { SlopeChart { ranks: ranks, ..sc } }
fn with_value_prefix(sc: SlopeChart, prefix: const u8[:]) -> SlopeChart { SlopeChart { value_prefix: prefix, ..sc } }
fn with_value_suffix(sc: SlopeChart, suffix: const u8[:]) -> SlopeChart { SlopeChart { value_suffix: suffix, ..sc } }
fn with_row_height(sc: SlopeChart, row_height: f32) -> SlopeChart {
    let h = if is_finite(row_height) { max(20.0, row_height) } else { 44.0 };
    SlopeChart { row_height: h, ..sc }
}
fn with_empty_label(sc: SlopeChart, label: const u8[:]) -> SlopeChart { SlopeChart { empty_label: label, ..sc } }
fn set_visible(sc: SlopeChart&, visible: bool) { sc.visible = visible; }

// 14-step cubic-bezier(0.65, 0.0, 0.35, 1.0) matching Rust `presentation::in_out`.
fn slope_in_out(x_in: f32) -> f32 {
    let x = kui_ui::clamp01(x_in);
    var lo: f32 = 0.0;
    var hi: f32 = 1.0;
    var step: i64 = 0;
    while step < 14 {
        let t = (lo + hi) * 0.5;
        let inv = 1.0 - t;
        let bx = 3.0 * inv * inv * t * 0.65 + 3.0 * inv * t * t * 0.35 + t * t * t;
        if bx < x { lo = t; } else { hi = t; }
        step += 1;
    }
    let t = (lo + hi) * 0.5;
    let inv = 1.0 - t;
    3.0 * inv * t * t + t * t * t
}

fn rank_of_before(series: const SlopeSeries[:], idx: i64) -> i64 {
    let own = series[idx].before;
    var r: i64 = 1;
    var i: i64 = 0;
    while i < series.len {
        if series[i].before > own { r += 1; }
        i += 1;
    }
    r
}

fn rank_of_after(series: const SlopeSeries[:], idx: i64) -> i64 {
    let own = series[idx].after;
    var r: i64 = 1;
    var i: i64 = 0;
    while i < series.len {
        if series[i].after > own { r += 1; }
        i += 1;
    }
    r
}

fn rank_move_idx(series: const SlopeSeries[:], idx: i64) -> i64 {
    rank_of_before(series, idx) - rank_of_after(series, idx)
}

fn end_order(series: const SlopeSeries[:]) -> i64[>..] {
    let n = series.len;
    var order: i64[>..] = [];
    var i: i64 = 0;
    while i < n {
        order.push(i);
        i += 1;
    }
    var a: i64 = 0;
    while a < n {
        var b = a + 1;
        while b < n {
            if series[order[b]].after > series[order[a]].after {
                let tmp = order[a];
                order[a] = order[b];
                order[b] = tmp;
            }
            b += 1;
        }
        a += 1;
    }
    order
}

// One decimal at most, trailing ".0" dropped, preserving minus sign.
fn grouped1(v: f32) -> u8[>..] {
    var out: u8[>..] = [];
    let safe_v: f32 = if is_finite(v) { v } else { 0.0 };
    let d10 = round(abs(safe_v) * 10.0) as i64;
    if safe_v < 0.0 && d10 > 0 {
        out.push('-');
    }
    if d10 % 10 == 0 {
        format(out, d10 / 10);
    } else {
        format(out, d10 / 10, ".", d10 % 10);
    }
    out
}

fn format_one_dec(v: f32) -> u8[>..] {
    grouped1(v)
}

fn value_text(v: f32, prefix: const u8[:], suffix: const u8[:]) -> u8[>..] {
    str(prefix, grouped1(v), suffix)
}

fn change_text(diff: f32, prefix: const u8[:], suffix: const u8[:]) -> u8[>..] {
    let sign = if diff >= 0.0 { "+" } else { "−" };
    str(sign, prefix, grouped1(abs(diff)), suffix)
}

fn gutters(width: f32, ranks: bool) -> f32, f32 {
    let narrow = width < 440.0;
    let left: f32 = if !narrow {
        168.0
    } else if width < 300.0 {
        116.0
    } else {
        132.0
    };
    let right: f32 = if ranks {
        if narrow { 76.0 } else { 96.0 }
    } else if narrow {
        52.0
    } else {
        64.0
    };
    return left, right;
}

fn axes(width: f32, ranks: bool) -> f32, f32 {
    let left, right = gutters(width, ranks);
    return left, max(left + 40.0, width - right);
}

fn tip_anchor(mid: f32, plot_height: f32, width: f32, x0: f32, x1: f32) -> f32, f32 {
    let above = mid - TIP_H - 16.0 >= 0.0;
    let left = max(0.0, min(max(0.0, width - TIP_W), (x0 + x1) * 0.5 - TIP_W * 0.5));
    let raw_top = HEAD + (if above { mid - TIP_H - 16.0 } else { mid + 16.0 });
    let top = max(0.0, min(max(0.0, HEAD + plot_height - TIP_H), raw_top));
    return left, top;
}

// Exact cluster-merging spread_labels matching Rust `slope_chart.rs`:
// touching labels merge into one group centered on their members' desired positions, clamped to [8, height - 8].
fn spread_labels(wanted: const f32[:], height: f32) -> f32[>..] {
    let n = wanted.len;
    var out: f32[>..] = [];
    if n == 0 { return out; }
    out.resize(n, 0.0);

    var order: i64[>..] = [];
    var i: i64 = 0;
    while i < n {
        order.push(i);
        i += 1;
    }
    var a: i64 = 0;
    while a < n {
        var b = a + 1;
        while b < n {
            if wanted[order[b]] < wanted[order[a]] {
                let tmp = order[a];
                order[a] = order[b];
                order[b] = tmp;
            }
            b += 1;
        }
        a += 1;
    }

    let low: f32 = 8.0;
    let high: f32 = max(low, height - 8.0);
    // Groups represented as contiguous slices of `order`: [g_start[g] .. g_start[g] + g_len[g]] with top y = g_top[g].
    var g_start: i64[>..] = [];
    var g_len: i64[>..] = [];
    var g_top: f32[>..] = [];
    var k: i64 = 0;
    while k < n {
        g_start.push(k);
        g_len.push(1);
        g_top.push(wanted[order[k]]);
        k += 1;
    }

    var changed = true;
    var iter_count: i64 = 0;
    while changed && iter_count < 64 {
        iter_count += 1;
        changed = false;
        var n_start: i64[>..] = [];
        var n_len: i64[>..] = [];
        var n_top: f32[>..] = [];
        var gi: i64 = 0;
        while gi < g_start.len {
            if n_start.len > 0 {
                let last = n_start.len - 1;
                if n_top[last] + (n_len[last]) * LABEL_GAP > g_top[gi] {
                    let new_len = n_len[last] + g_len[gi];
                    let st = n_start[last];
                    var sum_y: f32 = 0.0;
                    var m: i64 = 0;
                    while m < new_len {
                        sum_y += wanted[order[st + m]] - (m) * LABEL_GAP;
                        m += 1;
                    }
                    n_len[last] = new_len;
                    n_top[last] = sum_y / (new_len);
                    changed = true;
                    gi += 1;
                    continue;
                }
            }
            n_start.push(g_start[gi]);
            n_len.push(g_len[gi]);
            n_top.push(g_top[gi]);
            gi += 1;
        }
        var ci: i64 = 0;
        while ci < n_top.len {
            let max_top = max(low, high - ((n_len[ci] - 1)) * LABEL_GAP);
            n_top[ci] = max(low, min(max_top, n_top[ci]));
            ci += 1;
        }
        g_start = copy(n_start);
        g_len = copy(n_len);
        g_top = copy(n_top);
    }

    var gi: i64 = 0;
    while gi < g_start.len {
        let st = g_start[gi];
        let ln = g_len[gi];
        let top_y = g_top[gi];
        var m: i64 = 0;
        while m < ln {
            out[order[st + m]] = top_y + (m) * LABEL_GAP;
            m += 1;
        }
        gi += 1;
    }
    out
}

fn nearest_series(
    b: kui_ui::Bounds,
    px: f32,
    py: f32,
    y_before: const f32[:],
    y_after: const f32[:],
    l0: const f32[:],
    l1: const f32[:],
    x0: f32,
    x1: f32,
) -> i64 {
    let width = max(1.0, b.size.width);
    let height = max(1.0, b.size.height);
    let x = px - b.origin.x;
    let y = py - b.origin.y;
    if x < 0.0 || x > width || y < -4.0 || y > height + 4.0 { return -1; }
    let t = kui_ui::clamp01((x - x0) / max(1.0, x1 - x0));
    var best_i: i64 = -1;
    var best_d: f32 = NEAR + 0.001;
    var i: i64 = 0;
    while i < y_before.len {
        let on_line = abs(y_before[i] + (y_after[i] - y_before[i]) * t - y);
        let on_lbl: f32 = if x < x0 {
            abs(l0[i] - y)
        } else if x > x1 {
            abs(l1[i] - y)
        } else {
            1e9
        };
        let d = min(on_line, on_lbl);
        if d <= NEAR && d < best_d {
            best_d = d;
            best_i = i;
        }
        i += 1;
    }
    best_i
}

fn arrow_down_svg() -> const u8[:] {
    "<path d=\"M12 5 L12 19 M5 12 L12 19 L19 12\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>"
}

fn intersects_viewport(b: kui_ui::Bounds, vp_w: f32, vp_h: f32) -> bool {
    b.size.width > 0.0
        && b.size.height > 0.0
        && b.origin.x < vp_w
        && b.origin.y < vp_h
        && b.origin.x + b.size.width > 0.0
        && b.origin.y + b.size.height > 0.0
}

fn render_slope(sc: SlopeChart&, ui: kui_ui::Ui&, series: const SlopeSeries[:]) -> kui_ui::El {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let base = kui_ui::eid_hash(sc.id_str);
    let stage_id = kui_ui::eid_child(base, "stage");
    let plot_id = kui_ui::eid_child(base, "plot");
    let anim_id = kui_ui::eid_child(base, "anim");
    let tip_id = kui_ui::eid_child(base, "tip");
    let row_anim_base = kui_ui::eid_child(base, "row-anim");

    let n = series.len;
    let empty = n == 0;
    let card_pad: f32 = if ui.viewport_w < 420.0 { 16.0 } else { 24.0 };
    let sb = ui.bounds_of(stage_id);
    let has_bounds = sb.size.width > 10.0 && sb.size.height > 10.0;
    let fallback_w = min(720.0 - card_pad * 2.0, max(160.0, ui.viewport_w - card_pad * 2.0 - 2.0));
    let width: f32 = if has_bounds { min(fallback_w, sb.size.width) } else { fallback_w };
    let narrow = width < 440.0;
    let label_size: f32 = if narrow { 12.0 } else { 14.0 };
    let label_gap: f32 = if narrow { 6.0 } else { 8.0 };

    let x0, x1 = axes(width, sc.ranks);
    let plot_h = max(200.0, (n) * sc.row_height);

    // Value span (exact Rust empty / flat-span handling)
    var lo: f32 = 1e30;
    var hi: f32 = -1e30;
    var si: i64 = 0;
    while si < n {
        if series[si].before < lo { lo = series[si].before; }
        if series[si].after < lo { lo = series[si].after; }
        if series[si].before > hi { hi = series[si].before; }
        if series[si].after > hi { hi = series[si].after; }
        si += 1;
    }
    if empty || lo > hi {
        lo = 0.0;
        hi = 1.0;
    } else if hi - lo < 0.000000001 {
        lo = lo - 1.0;
        hi = hi + 1.0;
    }
    let span = max(0.000000001, hi - lo);

    // Viewport reveal clock
    let on_screen = sc.visible && (!has_bounds || intersects_viewport(sb, ui.viewport_w, ui.viewport_h));
    var revealed = false;
    var age: f32 = 100.0;
    {
        let ast .= ui.state_of(anim_id);
        if !ast.initialized {
            ast.initialized = true;
            ast.bool_val = false;
        }
        if on_screen && !ast.bool_val {
            ast.bool_val = true;
            ast.clock.restart(rm);
        }
        revealed = ast.bool_val;
        age = if rm { 100.0 } else if revealed { ast.clock.age(rm) } else { 0.0 };
    }

    // Per-series key-matched morph slides (before/after) & rank roll clock
    var cur_before: f32[>..] = [];
    var cur_after: f32[>..] = [];
    var roll_p: f32[>..] = [];
    var roll_prev_mv: i64[>..] = [];
    var roll_from_below: bool[>..] = [];
    var moving = false;

    var ri: i64 = 0;
    while ri < n {
        let key_h = kui_ui::eid_hash(series[ri].id);
        let r_eid = kui_ui::eid_index(row_anim_base, key_h as i64);
        let mv = rank_move_idx(series, ri);
        var bv = series[ri].before;
        var av = series[ri].after;
        var rp: f32 = 1.0;
        var pmv: i64 = mv;
        var from_b = true;
        {
            let rst .= ui.state_of(r_eid);
            if !rst.initialized {
                rst.initialized = true;
                rst.primary_slide.reset(series[ri].before);
                rst.secondary_slide.reset(series[ri].after);
                rst.int_val = mv;
                rst.float_val = mv;
                rst.bool_val = mv >= 0;
            } else {
                rst.primary_slide.duration(series[ri].before, MORPH_SECONDS, rm);
                rst.secondary_slide.duration(series[ri].after, MORPH_SECONDS, rm);
                if rst.int_val != mv {
                    rst.float_val = rst.int_val;
                    rst.int_val = mv;
                    rst.bool_val = mv >= 0;
                    rst.clock.restart(rm);
                }
            }
            let b_val, b_act = rst.primary_slide.value(rm);
            let a_val, a_act = rst.secondary_slide.value(rm);
            bv = b_val;
            av = a_val;
            if b_act || a_act { moving = true; }
            let rage = rst.clock.age(rm);
            if rage < 0.30 { moving = true; }
            rp = kui_ui::clamp01(rage / 0.26);
            pmv = rst.float_val as i64;
            from_b = rst.bool_val;
        }
        cur_before.push(bv);
        cur_after.push(av);
        roll_p.push(rp);
        roll_prev_mv.push(pmv);
        roll_from_below.push(from_b);
        ri += 1;
    }

    var y_before: f32[>..] = [];
    var y_after: f32[>..] = [];
    var yi: i64 = 0;
    while yi < n {
        let yb = PAD + (1.0 - (cur_before[yi] - lo) / span) * (plot_h - PAD * 2.0);
        let ya = PAD + (1.0 - (cur_after[yi] - lo) / span) * (plot_h - PAD * 2.0);
        y_before.push(yb);
        y_after.push(ya);
        yi += 1;
    }
    let l0 = spread_labels(y_before, plot_h);
    let l1 = spread_labels(y_after, plot_h);
    let by_end = end_order(series);

    // Keyboard navigation on stage (Down/Right, Up/Left in end_order, Home, End, Escape)
    if !empty && ui.is_focused(stage_id) {
        var cur_pos: i64 = -1;
        var oi: i64 = 0;
        while oi < by_end.len {
            if by_end[oi] == sc.active { cur_pos = oi; break; }
            oi += 1;
        }
        if ui.key_pressed_named("Down") || ui.key_pressed_named("ArrowDown") || ui.key_pressed_named("Right") || ui.key_pressed_named("ArrowRight") {
            let nxt_pos = if cur_pos < 0 { 0 } else { min(by_end.len - 1, cur_pos + 1) };
            sc.active = by_end[nxt_pos];
            sc.key_cursor = true;
        } else if ui.key_pressed_named("Up") || ui.key_pressed_named("ArrowUp") || ui.key_pressed_named("Left") || ui.key_pressed_named("ArrowLeft") {
            let nxt_pos = if cur_pos < 0 { by_end.len - 1 } else { max(0, cur_pos - 1) };
            sc.active = by_end[nxt_pos];
            sc.key_cursor = true;
        } else if ui.key_pressed_named("Home") {
            sc.active = by_end[0];
            sc.key_cursor = true;
        } else if ui.key_pressed_named("End") {
            sc.active = by_end[by_end.len - 1];
            sc.key_cursor = true;
        } else if ui.key_pressed_named("Escape") {
            sc.active = -1;
            sc.key_cursor = false;
        }
    }

    // Pointer hover / click inspection on labels & plot
    var hovered: i64 = -1;
    var hi_i: i64 = 0;
    while hi_i < n {
        let lid_l = kui_ui::eid_index(kui_ui::eid_child(base, "lbl-l"), hi_i);
        let lid_r = kui_ui::eid_index(kui_ui::eid_child(base, "lbl-r"), hi_i);
        if ui.is_hovered(lid_l) || ui.is_hovered(lid_r) {
            hovered = hi_i;
            sc.key_cursor = false;
        }
        if ui.was_clicked(lid_l) || ui.was_clicked(lid_r) {
            sc.active = if sc.active == hi_i { -1 } else { hi_i };
            sc.key_cursor = false;
        }
        hi_i += 1;
    }

    let pb_bounds = ui.bounds_of(plot_id);
    if !empty && pb_bounds.size.width > 10.0 && pb_bounds.size.height > 10.0 {
        if ui.is_hovered(plot_id) || ui.was_clicked(plot_id) {
            let hit = nearest_series(pb_bounds, ui.mouse_pos.x, ui.mouse_pos.y, y_before, y_after, l0, l1, x0, x1);
            if hit >= 0 {
                if ui.was_clicked(plot_id) {
                    sc.active = if sc.active == hit { -1 } else { hit };
                    sc.key_cursor = false;
                } else if hovered < 0 {
                    hovered = hit;
                    if ui.has_mouse_move() { sc.key_cursor = false; }
                }
            }
        }
    }
    if sc.active >= n { sc.active = -1; }
    let inspect_idx = if hovered >= 0 { hovered } else { sc.active };

    if inspect_idx >= 0 && inspect_idx < n {
        sc.has_inspect = true;
        sc.last_inspect = SlopeInspect {
            id: series[inspect_idx].id,
            before: series[inspect_idx].before,
            after: series[inspect_idx].after,
        };
    }

    // Tooltip glide + fade-out keeping last inspected row
    var tip_shown: i64 = -1;
    var tip_opacity: f32 = 1.0;
    var tip_left: f32 = 0.0;
    var tip_top: f32 = 0.0;
    {
        let tst .= ui.state_of(tip_id);
        if !tst.initialized {
            tst.initialized = true;
            tst.int_val = -1;
            tst.bool_val = false;
        }
        if inspect_idx >= 0 && inspect_idx < n {
            let mid = (y_before[inspect_idx] + y_after[inspect_idx]) * 0.5;
            let tl, tt = tip_anchor(mid, plot_h, width, x0, x1);
            if tst.int_val < 0 {
                tst.primary_slide.reset(tl);
                tst.secondary_slide.reset(tt);
            } else {
                tst.primary_slide.duration(tl, TIP_SECONDS, rm);
                tst.secondary_slide.duration(tt, TIP_SECONDS, rm);
            }
            tst.int_val = inspect_idx;
            tst.bool_val = false;
            tip_shown = inspect_idx;
            tip_opacity = 1.0;
        } else if tst.int_val >= 0 && tst.int_val < n {
            if rm {
                tst.int_val = -1;
                tst.bool_val = false;
                tip_shown = -1;
            } else {
                if !tst.bool_val {
                    tst.bool_val = true;
                    tst.clock.restart(rm);
                }
                let fage = tst.clock.age(rm);
                if fage >= TIP_FADE {
                    tst.int_val = -1;
                    tst.bool_val = false;
                    tip_shown = -1;
                } else {
                    tip_shown = tst.int_val;
                    tip_opacity = kui_ui::clamp01(1.0 - fage / TIP_FADE);
                    moving = true;
                }
            }
        }
        let tx, txm = tst.primary_slide.value(rm);
        let ty, tym = tst.secondary_slide.value(rm);
        tip_left = tx;
        tip_top = ty;
        if txm || tym { moving = true; }
    }

    let line_done: f32 = if n > 0 { 0.1 + ((n - 1)) * 0.05 + 0.7 } else { 0.0 };
    if on_screen && (moving || (!rm && revealed && age < line_done + 0.9)) {
        ui.request_animation_frame();
    }

    // Build GPU vector geometry with reveal progress
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let hi_col = kui_ui::rgb(HIGHLIGHT_HEX);

    if !empty {
        pb.reset();
        pb.move_to(kui_ui::point(x0, 0.0));
        pb.line_to(kui_ui::point(x0, plot_h));
        pb.stroke_into(dl, 1.0, p.line, false);

        pb.reset();
        pb.move_to(kui_ui::point(x1, 0.0));
        pb.line_to(kui_ui::point(x1, plot_h));
        pb.stroke_into(dl, 1.0, p.line, false);

        var di: i64 = 0;
        while di < n {
            let is_accent = sc.highlight_id.len > 0 && series[di].id == sc.highlight_id;
            let is_focus = inspect_idx == di;
            let dim = inspect_idx >= 0 && !is_focus;
            let op: f32 = if dim { 0.14 } else { 1.0 };
            let ink = if is_accent { hi_col } else if is_focus { p.ink } else { p.ink.opacity(0.36) };

            let d0 = (di as f32) * 0.05;
            let dot0_s = kui_ui::clamp01((age - d0) / 0.20);
            let line_p = slope_in_out(kui_ui::clamp01((age - (0.1 + d0)) / 0.70));
            let dot1_s = kui_ui::clamp01((age - (0.7 + d0)) / 0.20);

            // Leader hairlines
            if abs(l0[di] - y_before[di]) >= 0.75 && dot0_s > 0.01 {
                pb.reset();
                pb.move_to(kui_ui::point(x0 - 6.0, l0[di]));
                pb.line_to(kui_ui::point(x0 - 1.0, y_before[di]));
                pb.stroke_into(dl, 1.0, p.line.opacity(op * dot0_s), false);
            }
            if abs(l1[di] - y_after[di]) >= 0.75 && dot1_s > 0.01 {
                pb.reset();
                pb.move_to(kui_ui::point(x1 + 1.0, y_after[di]));
                pb.line_to(kui_ui::point(x1 + 6.0, l1[di]));
                pb.stroke_into(dl, 1.0, p.line.opacity(op * dot1_s), false);
            }

            // Animated slope line (always 2.0px stroke matching Rust)
            if line_p > 0.001 {
                let ex = x0 + (x1 - x0) * line_p;
                let ey = y_before[di] + (y_after[di] - y_before[di]) * line_p;
                pb.reset();
                pb.move_to(kui_ui::point(x0, y_before[di]));
                pb.line_to(kui_ui::point(ex, ey));
                pb.stroke_into(dl, 2.0, ink.opacity(op), true);
            }

            // Start & end dots with 2px panel halo
            if dot0_s > 0.01 {
                pb.reset();
                pb.add_circle(x0, y_before[di], 6.0 * dot0_s, 14);
                pb.fill_into(dl, p.panel);
                pb.reset();
                pb.add_circle(x0, y_before[di], 4.0 * dot0_s, 14);
                pb.fill_into(dl, ink.opacity(op));
            }
            if dot1_s > 0.01 {
                pb.reset();
                pb.add_circle(x1, y_after[di], 6.0 * dot1_s, 14);
                pb.fill_into(dl, p.panel);
                pb.reset();
                pb.add_circle(x1, y_after[di], 4.0 * dot1_s, 14);
                pb.fill_into(dl, ink.opacity(op));
            }
            di += 1;
        }
    }

    var plot = kui_ui::div(ui)
        .id_u64(plot_id)
        .relative()
        .w_full()
        .h(plot_h)
        .cursor_pointer()
        .child(kui_ui::canvas_el(ui, width, plot_h, dl.vertices).absolute().left(0.0).top(0.0));

    // Left and right spread labels
    var li: i64 = 0;
    while li < n {
        let is_accent = sc.highlight_id.len > 0 && series[li].id == sc.highlight_id;
        let is_focus = inspect_idx == li;
        let dim = inspect_idx >= 0 && !is_focus;
        let base_op: f32 = if dim { 0.30 } else { 1.0 };
        let d0 = (li as f32) * 0.05;
        let left_fade = kui_ui::clamp01((age - d0) / 0.30);
        let right_fade = kui_ui::clamp01((age - (0.7 + d0)) / 0.30);
        let name_col = if is_focus || is_accent { p.ink } else { p.secondary };

        let lid_l = kui_ui::eid_index(kui_ui::eid_child(base, "lbl-l"), li);
        plot = plot.child(
            kui_ui::div(ui)
                .id_u64(lid_l)
                .absolute()
                .left(0.0)
                .top(max(0.0, l0[li] - 10.0))
                .w(max(20.0, x0 - 10.0))
                .h(20.0)
                .opacity(base_op * left_fade)
                .flex_row()
                .items_center()
                .justify_end()
                .gap(label_gap)
                .cursor_pointer()
                .child(
                    kui_ui::text_el(ui, series[li].label)
                        .flex_shrink(1.0)
                        .min_w(0.0)
                        .text_size(label_size)
                        .text_color(name_col)
                        .truncate(),
                )
                .child(
                    kui_ui::text_el(ui, value_text(cur_before[li], sc.value_prefix, sc.value_suffix))
                        .flex_none()
                        .text_size(label_size)
                        .font_weight(if is_accent { kui_ui::FontWeight.Medium } else { kui_ui::FontWeight.Regular })
                        .text_color(p.ink)
                        .whitespace_nowrap(),
                ),
        );

        let move_places = rank_move_idx(series, li);
        let rank_col = if move_places > 0 { p.secondary } else { p.faint };
        let rp = roll_p[li];
        let roll_off: f32 = if rp < 0.999 {
            let dir: f32 = if roll_from_below[li] { 1.0 } else { -1.0 };
            (1.0 - rp) * 6.0 * dir
        } else {
            0.0
        };

        let lid_r = kui_ui::eid_index(kui_ui::eid_child(base, "lbl-r"), li);
        var right_el = kui_ui::div(ui)
            .id_u64(lid_r)
            .absolute()
            .left(x1 + 10.0)
            .top(max(0.0, l1[li] - 10.0))
            .h(20.0)
            .opacity(base_op * right_fade)
            .flex_row()
            .items_center()
            .gap(label_gap)
            .cursor_pointer()
            .child(
                kui_ui::text_el(ui, value_text(cur_after[li], sc.value_prefix, sc.value_suffix))
                    .flex_none()
                    .text_size(label_size)
                    .font_weight(if is_accent { kui_ui::FontWeight.Medium } else { kui_ui::FontWeight.Regular })
                    .text_color(p.ink)
                    .whitespace_nowrap(),
            );
        if sc.ranks {
            var rank_box = kui_ui::div(ui)
                .min_w(30.0)
                .h(18.0)
                .relative()
                .overflow_hidden()
                .flex_none()
                .flex_row()
                .items_center()
                .gap(2.0);
            if move_places > 0 {
                rank_box = rank_box
                    .child(kui::glyph_icon(ui, kui::Glyph.ArrowUp, 8.0, rank_col))
                    .child(
                        kui_ui::text_el(ui, str(move_places))
                            .top(roll_off)
                            .text_size(12.0)
                            .text_color(rank_col)
                            .whitespace_nowrap(),
                    );
            } else if move_places < 0 {
                rank_box = rank_box
                    .child(kui_ui::svg_el(ui, arrow_down_svg(), 8.0, 24.0, rank_col))
                    .child(
                        kui_ui::text_el(ui, str(-move_places))
                            .top(roll_off)
                            .text_size(12.0)
                            .text_color(rank_col)
                            .whitespace_nowrap(),
                    );
            } else {
                rank_box = rank_box.child(
                    kui_ui::text_el(ui, "=")
                        .top(roll_off)
                        .text_size(12.0)
                        .text_color(rank_col)
                        .whitespace_nowrap(),
                );
            }
            right_el = right_el.child(rank_box);
        }
        plot = plot.child(right_el);
        li += 1;
    }

    // Column heading row aligned over x0 and x1
    let col_hdr = kui_ui::div(ui)
        .relative()
        .w_full()
        .h(HEAD)
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(max(0.0, x0 - 40.0))
                .top(2.0)
                .w(80.0)
                .flex_row()
                .justify_center()
                .child(kui_ui::text_el(ui, sc.start_label).text_size(13.0).text_color(p.faint).whitespace_nowrap()),
        )
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(max(0.0, min(width - 80.0, x1 - 40.0)))
                .top(2.0)
                .w(80.0)
                .flex_row()
                .justify_center()
                .child(kui_ui::text_el(ui, sc.end_label).text_size(13.0).text_color(p.faint).whitespace_nowrap()),
        );

    let stage_aria: u8[>..] = if is_zh {
        str(sc.label, "。", sc.start_label, " 至 ", sc.end_label, "。使用方向键检查各序列")
    } else {
        str(sc.label, ". ", sc.start_label, " to ", sc.end_label, ". Use arrow keys to inspect series")
    };

    var stage = kui_ui::div(ui)
        .id_u64(stage_id)
        .role(kgpui::Role.Group)
        .aria_label(stage_aria)
        .tab_index(if empty { -1 } else { 0 })
        .focus_ring(p.focus)
        .relative()
        .w_full()
        .flex_col();

    if empty {
        let emp_txt = if sc.empty_label.len > 0 { sc.empty_label } else { kui::tr(ui, "No data", "暂无数据") };
        stage = stage.child(
            kui_ui::div(ui)
                .w_full()
                .min_h(160.0)
                .flex_row()
                .items_center()
                .justify_center()
                .child(
                    kui_ui::text_el(ui, emp_txt)
                        .text_size(14.0)
                        .line_height(20.0)
                        .text_color(p.faint),
                ),
        );
    } else {
        stage = stage.child(col_hdr).child(plot);

        // Gliding tooltip mounted on stage (includes HEAD offset!)
        if tip_shown >= 0 && tip_shown < n {
            let s = series[tip_shown];
            let r0 = rank_of_before(series, tip_shown);
            let r1 = rank_of_after(series, tip_shown);
            let r_line: u8[>..] = if r0 == r1 {
                str(kui::tr(ui, "same rank", "排名不变"))
            } else if r1 < r0 {
                str(kui::tr(ui, "up ", "上升 "), r0 - r1, kui::tr(ui, " to rank ", " 位至第 "), r1)
            } else {
                str(kui::tr(ui, "down ", "下降 "), r1 - r0, kui::tr(ui, " to rank ", " 位至第 "), r1)
            };
            stage = stage.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(tip_left)
                    .top(tip_top)
                    .min_w(168.0)
                    .max_w(240.0)
                    .px_pad(12.0)
                    .py_pad(10.0)
                    .rounded(14.0)
                    .bg(p.tray)
                    .border_1()
                    .border_color(p.line)
                    .shadow_lg()
                    .opacity(tip_opacity)
                    .flex_col()
                    .gap(3.0)
                    .child(
                        kui_ui::text_el(ui, s.label)
                            .text_size(14.0)
                            .line_height(20.0)
                            .font_medium()
                            .text_color(p.ink)
                            .whitespace_nowrap(),
                    )
                    .child(
                        kui_ui::div(ui).w_full().flex_row().justify_between().gap(12.0)
                            .child(kui_ui::text_el(ui, sc.start_label).text_size(14.0).line_height(18.0).text_color(p.secondary).whitespace_nowrap())
                            .child(kui_ui::text_el(ui, value_text(s.before, sc.value_prefix, sc.value_suffix)).text_size(14.0).line_height(18.0).font_medium().text_color(p.ink).whitespace_nowrap()),
                    )
                    .child(
                        kui_ui::div(ui).w_full().flex_row().justify_between().gap(12.0)
                            .child(kui_ui::text_el(ui, sc.end_label).text_size(14.0).line_height(18.0).text_color(p.secondary).whitespace_nowrap())
                            .child(kui_ui::text_el(ui, value_text(s.after, sc.value_prefix, sc.value_suffix)).text_size(14.0).line_height(18.0).font_medium().text_color(p.ink).whitespace_nowrap()),
                    )
                    .child(
                        kui_ui::text_el(ui, str(change_text(s.after - s.before, sc.value_prefix, sc.value_suffix), ", ", r_line))
                            .text_size(12.0)
                            .line_height(20.0)
                            .text_color(p.faint)
                            .whitespace_nowrap(),
                    ),
            );
        }

        // Visually-hidden screen-reader table in end_order
        var sr_table = kui_ui::div(ui)
            .id_u64(kui_ui::eid_child(base, "slope-table"))
            .role(kgpui::Role.Table)
            .aria_label(sc.label)
            .absolute()
            .left(0.0)
            .top(0.0)
            .w(1.0)
            .h(1.0)
            .overflow_hidden()
            .opacity(0.0);
        var ti: i64 = 0;
        while ti < by_end.len {
            let idx = by_end[ti];
            let s = series[idx];
            let r0 = rank_of_before(series, idx);
            let r1 = rank_of_after(series, idx);
            let row_txt = str(
                s.label, ": ",
                value_text(s.before, sc.value_prefix, sc.value_suffix), " to ",
                value_text(s.after, sc.value_prefix, sc.value_suffix), ", ",
                change_text(s.after - s.before, sc.value_prefix, sc.value_suffix), ", rank ", r0, " to ", r1,
            );
            sr_table = sr_table.child(
                kui_ui::div(ui)
                    .role(kgpui::Role.Row)
                    .aria_label(row_txt),
            );
            ti += 1;
        }
        stage = stage.child(sr_table);
    }

    var header = kui_ui::div(ui)
        .flex_col()
        .gap(2.0)
        .child(
            kui_ui::text_el(ui, sc.label)
                .text_size(15.0)
                .line_height(20.0)
                .font_semibold()
                .text_color(p.ink)
                .truncate(),
        );
    if sc.meta.len > 0 {
        header = header.child(
            kui_ui::text_el(ui, sc.meta)
                .text_size(13.0)
                .text_color(p.faint)
                .truncate(),
        );
    }

    kui_ui::div(ui)
        .w_full()
        .max_w(720.0)
        .p(card_pad)
        .rounded(rad)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(20.0)
        .child(header)
        .child(stage)
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("demo:slope-chart");
    var active: i64 = -1;
    var key_cur = false;
    {
        let r .= ui.state_of(sid);
        if r.initialized {
            active = r.int_val;
            key_cur = r.bool_val;
        }
    }

    let series: SlopeSeries[4] = [
        series_new("email", kui::tr(ui, "Email", "邮件"), 3.1, 4.6),
        series_new("search", kui::tr(ui, "Organic search", "自然搜索"), 3.4, 3.6),
        series_new("social", kui::tr(ui, "Paid social", "付费社交"), 1.9, 1.3),
        series_new("referral", kui::tr(ui, "Referral", "引荐流量"), 2.2, 3.9),
    ];

    var sc = new("slope-chart-demo", kui::tr(ui, "Conversion by channel", "各渠道转化率"))
        .with_meta(kui::tr(ui, "Q1 to Q2, 2025", "2025 年第一至第二季度"))
        .with_start_label(kui::tr(ui, "Q1", "一季度"))
        .with_end_label(kui::tr(ui, "Q2", "二季度"))
        .with_value_suffix("%")
        .with_highlight("email");
    sc.active = active;
    sc.key_cursor = key_cur;

    let el = render_slope(sc, ui, series);
    {
        let r .= ui.state_of(sid);
        r.initialized = true;
        r.int_val = sc.active;
        r.bool_val = sc.key_cursor;
    }
    el
}
