// Ridgeline: overlapping sampled Gaussian KDE distributions with staggered reveal, hover lift, keyboard cursor stepping, and floating inspector.
// Source-to-source pure-K translation of upstream `registry/src/components/ridgeline.rs`
// and `apps/story/src/extra_story/charts.rs`.

namespace kui_ridgeline;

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

const GRID: i64 = 96;
const ROW_H: f32 = 30.0;
const OVERLAP: f32 = 2.4;
const LIFT: f32 = 6.0;
const AXIS_H: f32 = 28.0;
const TAU_F: f32 = 6.283185307179586;

struct RidgeSeries {
    id: const u8[:],
    label: const u8[:],
    color: kgpui::Hsla,
    samples: f32[..64] = [],
}

fn series_new(id: const u8[:], label: const u8[:], color: kgpui::Hsla, vals: const f32[:]) -> RidgeSeries {
    var out: f32[..64] = [];
    var i: i64 = 0;
    while i < vals.len && i < 64 {
        if is_finite(vals[i]) { out.push(vals[i]); }
        i += 1;
    }
    RidgeSeries { id: id, label: label, color: color, samples: out }
}

struct RidgeInspect {
    id: const u8[:] = "",
    count: i64 = 0,
    min_v: f32 = 0.0,
    q1: f32 = 0.0,
    median: f32 = 0.0,
    q3: f32 = 0.0,
    max_v: f32 = 0.0,
}

struct Ridgeline {
    id: const u8[:],
    title: const u8[:],
    active: i64,     // -1 = none
    city: i64,       // legacy demo slot
    has_cursor: bool = false,
    cursor_val: f32 = 0.0,
    key_cursor: bool = false,
    visible: bool = true,
    has_inspect: bool = false,
    last_inspect: RidgeInspect = RidgeInspect {},
}

fn new(id: const u8[:], title: const u8[:]) -> Ridgeline {
    Ridgeline {
        id: id,
        title: title,
        active: -1,
        city: 0,
        has_cursor: false,
        cursor_val: 0.0,
        key_cursor: false,
        visible: true,
        has_inspect: false,
        last_inspect: RidgeInspect {},
    }
}

fn set_visible(rl: Ridgeline&, v: bool) { rl.visible = v; }

fn sort_f32(arr: f32[>..]&) {
    let n = arr.len;
    var i: i64 = 1;
    while i < n {
        let key = arr[i];
        var j = i - 1;
        while j >= 0 && arr[j] > key {
            arr[j + 1] = arr[j];
            j -= 1;
        }
        arr[j + 1] = key;
        i += 1;
    }
}

fn quantile(sorted: const f32[:], p: f32) -> f32 {
    if sorted.len == 0 { return 0.0; }
    let at = p * ((sorted.len - 1));
    let i = max(0, min(sorted.len - 1, floor(at) as i64));
    let j = min(sorted.len - 1, i + 1);
    sorted[i] + (sorted[j] - sorted[i]) * (at - (i))
}

fn nice_step(span: f32, count: i64) -> f32 {
    let raw = span / (max(1, count));
    if !is_finite(raw) || raw <= 0.0 { return 1.0; }
    let exp_v: f32 = floor(log10(raw));
    let ten: f32 = 10.0;
    let power = pow(ten, exp_v);
    let unit = raw / power;
    let m: f32 = if unit >= 5.0 { 5.0 } else if unit >= 2.0 { 2.0 } else { 1.0 };
    m * power
}

fn silverman(sorted: const f32[:]) -> f32 {
    let n = sorted.len;
    if n < 2 { return 1.0; }
    var sum: f64 = 0.0;
    var i: i64 = 0;
    while i < n {
        sum += sorted[i];
        i += 1;
    }
    let mean = sum / (n);
    var var_sum: f64 = 0.0;
    i = 0;
    while i < n {
        let d = (sorted[i]) - mean;
        var_sum += d * d;
        i += 1;
    }
    let sd = sqrt(var_sum / (max(1, n - 1))) as f32;
    let iqr = (quantile(sorted, 0.75) - quantile(sorted, 0.25)) / 1.34;
    let spread = if iqr > 0.0 { min(sd, iqr) } else { sd };
    let base_s = if spread > 0.0 { spread } else { 1.0 };
    let nf: f32 = n;
    let neg_fifth: f32 = -0.2;
    max(0.000001, 0.9 * base_s * pow(nf, neg_fifth))
}

// Consistent ASCII "-" sign for both integer and non-integer negatives (matching Rust `fmt()`).
fn fmt_val(v: f32) -> u8[>..] {
    let safe_v: f32 = if is_finite(v) { v } else { 0.0 };
    let rounded = round(safe_v * 10.0) / 10.0;
    let r_int = round(rounded);
    if abs(rounded - r_int) < 0.05 {
        return str(r_int as i64);
    }
    let scaled = round(rounded * 10.0) as i64;
    let sign = if scaled < 0 { "-" } else { "" };
    let mag = abs(scaled);
    str(sign, mag / 10, ".", mag % 10)
}

fn height_at(kde_flat: const f32[:], row_idx: i64, t: f32) -> f32 {
    if t <= 0.0 || t >= 1.0 { return 0.0; }
    let x = t * ((GRID - 1));
    let i = max(0, min(GRID - 1, floor(x) as i64));
    let j = min(GRID - 1, i + 1);
    let base = row_idx * GRID;
    kde_flat[base + i] + (kde_flat[base + j] - kde_flat[base + i]) * (x - (i))
}

// Compute nice shared domain extending past extremes (matches Rust `shared_domain`).
fn shared_domain(sorted_flat: const f32[:], offsets: const i64[:], counts: const i64[:], bws: const f32[:]) -> f32, f32 {
    var dom_lo: f32 = 1e30;
    var dom_hi: f32 = -1e30;
    var si: i64 = 0;
    while si < counts.len {
        let cnt = counts[si];
        if cnt > 0 {
            let off = offsets[si];
            let room = 2.5 * bws[si];
            if sorted_flat[off] - room < dom_lo { dom_lo = sorted_flat[off] - room; }
            if sorted_flat[off + cnt - 1] + room > dom_hi { dom_hi = sorted_flat[off + cnt - 1] + room; }
        }
        si += 1;
    }
    if dom_lo >= dom_hi {
        return 0.0, 1.0;
    }
    let step_d = nice_step(dom_hi - dom_lo, 5);
    return floor(dom_lo / step_d) * step_d, ceil(dom_hi / step_d) * step_d;
}

// Compute globally-normalized KDE curves across all series (tallest peaks at 1.0).
fn compute_kde(sorted_flat: const f32[:], offsets: const i64[:], counts: const i64[:], bws: const f32[:], dom_lo: f32, dom_hi: f32) -> f32[>..] {
    let n_series = counts.len;
    let dom_span = max(0.001, dom_hi - dom_lo);
    var kde: f32[>..] = [];
    var peak: f32 = 0.000001;
    let sqrt_tau = sqrt(TAU_F);
    var si: i64 = 0;
    while si < n_series {
        let cnt = counts[si];
        let bw = bws[si];
        let row_off = offsets[si];
        if cnt <= 0 {
            var g: i64 = 0;
            while g < GRID { kde.push(0.0); g += 1; }
        } else {
            let norm = 1.0 / ((cnt) * bw * sqrt_tau);
            var g: i64 = 0;
            while g < GRID {
                let x = dom_lo + dom_span * (g) / ((GRID - 1));
                var acc: f32 = 0.0;
                var k: i64 = 0;
                while k < cnt {
                    let u = (x - sorted_flat[row_off + k]) / bw;
                    if u > -5.0 && u < 5.0 {
                        acc += exp(-0.5 * u * u);
                    }
                    k += 1;
                }
                let val = acc * norm;
                if val > peak { peak = val; }
                kde.push(val);
                g += 1;
            }
        }
        si += 1;
    }
    var ki: i64 = 0;
    while ki < kde.len {
        kde[ki] = kde[ki] / peak;
        ki += 1;
    }
    kde
}

fn intersects_viewport(b: kui_ui::Bounds, vp_w: f32, vp_h: f32) -> bool {
    b.size.width > 0.0
        && b.size.height > 0.0
        && b.origin.x < vp_w
        && b.origin.y < vp_h
        && b.origin.x + b.size.width > 0.0
        && b.origin.y + b.size.height > 0.0
}

fn render_ridgeline_core(
    rl: Ridgeline&,
    ui: kui_ui::Ui&,
    series: const RidgeSeries[:],
    raw_flat: const f32[:],
    raw_offsets: const i64[:],
    raw_counts: const i64[:],
) -> kui_ui::El {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let base = kui_ui::eid_hash(rl.id);
    let graph_id = kui_ui::eid_child(base, "graph");
    let anim_id = kui_ui::eid_child(base, "anim");
    let tip_id = kui_ui::eid_child(base, "tip");
    let lift_base = kui_ui::eid_child(base, "lift");

    let n_series = series.len;
    var sorted_flat: f32[>..] = [];
    var offsets: i64[>..] = [];
    var counts: i64[>..] = [];
    var q1s: f32[>..] = [];
    var meds: f32[>..] = [];
    var q3s: f32[>..] = [];
    var mins: f32[>..] = [];
    var maxs: f32[>..] = [];
    var bws: f32[>..] = [];
    var total_finite: i64 = 0;

    var si: i64 = 0;
    while si < n_series {
        var row_s: f32[>..] = [];
        let roff = raw_offsets[si];
        let rcnt = raw_counts[si];
        var k: i64 = 0;
        while k < rcnt {
            let v = raw_flat[roff + k];
            if is_finite(v) { row_s.push(v); }
            k += 1;
        }
        sort_f32(row_s);
        let bw = silverman(row_s);
        bws.push(bw);
        offsets.push(sorted_flat.len);
        counts.push(row_s.len);
        total_finite += row_s.len;
        if row_s.len > 0 {
            mins.push(row_s[0]);
            maxs.push(row_s[row_s.len - 1]);
            q1s.push(quantile(row_s, 0.25));
            meds.push(quantile(row_s, 0.50));
            q3s.push(quantile(row_s, 0.75));
        } else {
            mins.push(0.0); maxs.push(0.0); q1s.push(0.0); meds.push(0.0); q3s.push(0.0);
        }
        k = 0;
        while k < row_s.len {
            sorted_flat.push(row_s[k]);
            k += 1;
        }
        si += 1;
    }

    let empty = n_series == 0 || total_finite == 0;
    let tgt_lo, tgt_hi = shared_domain(sorted_flat, offsets, counts, bws);
    let kde = compute_kde(sorted_flat, offsets, counts, bws, tgt_lo, tgt_hi);

    // Responsive sizing (gutter 36px narrow < 420 vs 52px wide, zero overflow on 320px/390px)
    let grect = ui.bounds_of(graph_id);
    let has_bounds = grect.size.width > 10.0 && grect.size.height > 10.0;
    let max_gw = min(528.0, max(160.0, ui.viewport_w - 34.0));
    let gw: f32 = if has_bounds { min(max_gw, grect.size.width) } else { max_gw };
    let gutter: f32 = if gw < 420.0 { 36.0 } else { 52.0 };
    let plot_w: f32 = max(40.0, gw - gutter - 4.0);
    let top_pad: f32 = ceil((OVERLAP - 1.0) * ROW_H) + LIFT + 8.0;
    let total_h: f32 = top_pad + (max(1, n_series)) * ROW_H + AXIS_H;

    // Viewport reveal (1.0s) & domain morph (0.7s)
    let on_screen = rl.visible && (!has_bounds || intersects_viewport(grect, ui.viewport_w, ui.viewport_h));
    var moving = false;
    var reveal_v: f32 = 1.0;
    var dom_lo = tgt_lo;
    var dom_hi = tgt_hi;
    {
        let ast .= ui.state_of(anim_id);
        if !ast.initialized {
            ast.initialized = true;
            ast.primary_slide.reset(0.0);
            ast.secondary_slide.reset(tgt_lo);
            ast.hover_slide.reset(tgt_hi);
            ast.bool_val = false;
        }
        if on_screen && !ast.bool_val {
            ast.bool_val = true;
            ast.primary_slide.duration(1.0, 1.0, rm);
        }
        ast.secondary_slide.duration(tgt_lo, 0.70, rm);
        ast.hover_slide.duration(tgt_hi, 0.70, rm);
        let rv, rmv = ast.primary_slide.value(rm);
        let lv, lmv = ast.secondary_slide.value(rm);
        let hv, hmv = ast.hover_slide.value(rm);
        reveal_v = if rm { 1.0 } else { kui_ui::clamp01(rv) };
        dom_lo = lv;
        dom_hi = max(lv + 0.001, hv);
        if rmv || lmv || hmv { moving = true; }
    }
    let dom_span = max(0.001, dom_hi - dom_lo);
    let step_x = nice_step(dom_span, max(2, floor(plot_w / 72.0) as i64));

    // Keyboard navigation on `ridgeline`: Down/Up, Home/End, Left/Right cursor step, Escape
    if !empty && ui.is_focused(graph_id) {
        if ui.key_pressed_named("Down") || ui.key_pressed_named("ArrowDown") {
            rl.active = if rl.active < 0 { 0 } else { min(n_series - 1, rl.active + 1) };
            rl.cursor_val = meds[rl.active];
            rl.has_cursor = true;
            rl.key_cursor = true;
        } else if ui.key_pressed_named("Up") || ui.key_pressed_named("ArrowUp") {
            rl.active = if rl.active < 0 { n_series - 1 } else { max(0, rl.active - 1) };
            rl.cursor_val = meds[rl.active];
            rl.has_cursor = true;
            rl.key_cursor = true;
        } else if ui.key_pressed_named("Home") {
            rl.active = 0;
            rl.cursor_val = meds[0];
            rl.has_cursor = true;
            rl.key_cursor = true;
        } else if ui.key_pressed_named("End") {
            rl.active = n_series - 1;
            rl.cursor_val = meds[n_series - 1];
            rl.has_cursor = true;
            rl.key_cursor = true;
        } else if ui.key_pressed_named("Left") || ui.key_pressed_named("ArrowLeft") {
            if rl.active < 0 { rl.active = 0; rl.cursor_val = meds[0]; }
            else { rl.cursor_val = max(dom_lo, rl.cursor_val - step_x); }
            rl.has_cursor = true;
            rl.key_cursor = true;
        } else if ui.key_pressed_named("Right") || ui.key_pressed_named("ArrowRight") {
            if rl.active < 0 { rl.active = 0; rl.cursor_val = meds[0]; }
            else { rl.cursor_val = min(dom_hi, rl.cursor_val + step_x); }
            rl.has_cursor = true;
            rl.key_cursor = true;
        } else if ui.key_pressed_named("Escape") {
            rl.active = -1;
            rl.has_cursor = false;
            rl.key_cursor = false;
        }
    }

    // Pointer hover/click pick_row (tolerance: y <= base + 2 && y >= curve_top - 4, highest i wins)
    var ptr_x: f32 = -1.0;
    var ptr_y: f32 = -1.0;
    var has_ptr = false;
    if !empty && has_bounds && (ui.is_hovered(graph_id) || ui.was_clicked(graph_id)) {
        ptr_x = ui.mouse_pos.x - grect.origin.x;
        ptr_y = ui.mouse_pos.y - grect.origin.y;
        has_ptr = true;
        var best: i64 = -1;
        let t_x = kui_ui::clamp01((ptr_x - gutter) / plot_w);
        si = 0;
        while si < n_series {
            let base_y = top_pad + ((si + 1)) * ROW_H;
            let curve_top = base_y - height_at(kde, si, t_x) * ROW_H * OVERLAP;
            if ptr_y <= base_y + 2.0 && ptr_y >= curve_top - 4.0 {
                best = si;
            }
            si += 1;
        }
        if best < 0 {
            let band = floor((ptr_y - top_pad) / ROW_H) as i64;
            if band >= 0 && band < n_series { best = band; }
        }
        rl.active = best;
        rl.has_cursor = true;
        rl.cursor_val = dom_lo + t_x * dom_span;
        rl.key_cursor = false;
    } else if !ui.is_hovered(graph_id) && !rl.key_cursor {
        rl.active = -1;
        rl.has_cursor = false;
    }

    if rl.active >= n_series { rl.active = -1; }
    if rl.active >= 0 && rl.active < n_series && counts[rl.active] > 0 {
        let ai = rl.active;
        rl.has_inspect = true;
        rl.last_inspect = RidgeInspect {
            id: series[ai].id,
            count: counts[ai],
            min_v: mins[ai],
            q1: q1s[ai],
            median: meds[ai],
            q3: q3s[ai],
            max_v: maxs[ai],
        };
    }

    // Per-ridge hover lift spring (0.24s up 6px)
    var lift_vals: f32[>..] = [];
    var li_l: i64 = 0;
    while li_l < n_series {
        let tgt: f32 = if rl.active == li_l { 1.0 } else { 0.0 };
        var lv = tgt;
        {
            let lst .= ui.state_of(kui_ui::eid_index(lift_base, li_l));
            if !lst.initialized {
                lst.initialized = true;
                lst.primary_slide.reset(tgt);
            } else {
                lst.primary_slide.duration(tgt, 0.24, rm);
            }
            let v, mv = lst.primary_slide.value(rm);
            lv = kui_ui::clamp01(v);
            if mv { moving = true; }
        }
        lift_vals.push(lv);
        li_l += 1;
    }

    // Tooltip glide (0.26s) & fade-out hold (0.24s)
    var tip_x: f32 = 8.0;
    var tip_y: f32 = 8.0;
    var tip_op: f32 = 0.0;
    var tip_hold: i64 = rl.active;
    var read_v: f32 = if rl.has_cursor { rl.cursor_val } else if rl.active >= 0 { meds[rl.active] } else { dom_lo };
    {
        let tst .= ui.state_of(tip_id);
        if !tst.initialized {
            tst.initialized = true;
            tst.int_val = -1;
            tst.hover_slide.reset(0.0);
        }
        if rl.active >= 0 && rl.active < n_series {
            let ai = rl.active;
            let ax = if has_ptr && !rl.key_cursor {
                ptr_x
            } else {
                gutter + kui_ui::clamp01((read_v - dom_lo) / dom_span) * plot_w
            };
            let ay = if has_ptr && !rl.key_cursor {
                ptr_y
            } else {
                let base_y = top_pad + ((ai + 1)) * ROW_H - lift_vals[ai] * LIFT;
                let t_med = kui_ui::clamp01((meds[ai] - dom_lo) / dom_span);
                base_y - height_at(kde, ai, t_med) * ROW_H * OVERLAP
            };
            let tw_flip: f32 = 170.0;
            let th_flip: f32 = 96.0;
            let tx = if ax + 14.0 + tw_flip > gw { max(0.0, ax - 14.0 - tw_flip) } else { ax + 14.0 };
            let ty = if ay < 14.0 + th_flip { min(max(0.0, total_h - th_flip), ay + 14.0) } else { max(0.0, ay - 14.0 - th_flip) };
            if tst.int_val < 0 {
                tst.primary_slide.reset(tx);
                tst.secondary_slide.reset(ty);
            } else {
                tst.primary_slide.duration(tx, 0.26, rm);
                tst.secondary_slide.duration(ty, 0.26, rm);
            }
            tst.int_val = ai;
            tst.float_val = read_v;
            tst.hover_slide.duration(1.0, 0.24, rm);
        } else {
            tst.hover_slide.duration(0.0, 0.24, rm);
        }
        let gx, gxm = tst.primary_slide.value(rm);
        let gy, gym = tst.secondary_slide.value(rm);
        let opv, opm = tst.hover_slide.value(rm);
        tip_x = gx;
        tip_y = gy;
        tip_op = kui_ui::clamp01(opv);
        tip_hold = tst.int_val;
        if rl.active < 0 { read_v = tst.float_val; }
        if gxm || gym || opm { moving = true; }
    }

    if moving && on_screen {
        ui.request_animation_frame();
    }

    let hue = if n_series > 0 { series[0].color } else { p.bright };
    var tones: kgpui::Hsla[>..] = [];
    si = 0;
    while si < n_series {
        let t = kui_ui::clamp01((meds[si] - dom_lo) / dom_span);
        tones.push(p.panel.blend(hue.opacity(0.38 + t * 0.62)));
        si += 1;
    }

    let first_k = ceil(dom_lo / step_x) as i64;
    let last_k = floor(dom_hi / step_x) as i64;
    let lift_h = ROW_H * OVERLAP;
    let denom = max(0.01, 1.0 - min(0.50, (n_series as f32) * 0.025));

    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };

    if !empty {
        // Vertical gridlines extending to total_h - AXIS_H + 22.0
        var tk = first_k;
        while tk <= last_k {
            let tv = (tk) * step_x;
            let tx = gutter + ((tv - dom_lo) / dom_span) * plot_w;
            pb.reset();
            pb.move_to(kgpui::Point { x: tx, y: top_pad - ROW_H * 0.5 });
            pb.line_to(kgpui::Point { x: tx, y: min(total_h - 14.0, total_h - AXIS_H + 22.0) });
            pb.stroke_into(dl, 1.0, p.line, false);
            tk += 1;
        }

        // Draw non-active ridges top-to-bottom, then active ridge on top
        var pass: i64 = 0;
        while pass < 2 {
            var idx: i64 = 0;
            while idx < n_series {
                let is_act = rl.active == idx;
                if (pass == 0 && !is_act) || (pass == 1 && is_act) {
                    let stagger = if rm { 1.0 } else { kui_ui::clamp01((reveal_v - (idx) * 0.025) / denom) };
                    let h_scale = lift_h * stagger;
                    let base_y = top_pad + ((idx + 1)) * ROW_H - lift_vals[idx] * LIFT;
                    let fade: f32 = if rl.active >= 0 && !is_act { 0.38 } else { 1.0 };
                    let tone = tones[idx];
                    let fill_str: f32 = if is_act { 0.18 } else { 0.34 };
                    let row_off = idx * GRID;

                    pb.reset();
                    pb.move_to(kgpui::Point { x: gutter, y: base_y });
                    var g: i64 = 0;
                    while g < GRID {
                        let gx = gutter + plot_w * (g) / ((GRID - 1));
                        let gy = base_y - kde[row_off + g] * h_scale;
                        pb.line_to(kgpui::Point { x: gx, y: gy });
                        g += 1;
                    }
                    pb.line_to(kgpui::Point { x: gutter + plot_w, y: base_y });
                    pb.close();
                    pb.fill_into(dl, p.panel.blend(tone.opacity(fill_str)).opacity(fade));

                    let qa = max(0, min(GRID - 1, round(((q1s[idx] - dom_lo) / dom_span) * ((GRID - 1))) as i64));
                    let qz = max(0, min(GRID - 1, round(((q3s[idx] - dom_lo) / dom_span) * ((GRID - 1))) as i64));
                    let qm = max(0, min(GRID - 1, round(((meds[idx] - dom_lo) / dom_span) * ((GRID - 1))) as i64));
                    if is_act && qz > qa {
                        pb.reset();
                        let ax0 = gutter + plot_w * (qa) / ((GRID - 1));
                        pb.move_to(kgpui::Point { x: ax0, y: base_y });
                        var j = qa;
                        while j <= qz {
                            let jx = gutter + plot_w * (j) / ((GRID - 1));
                            let jy = base_y - kde[row_off + j] * h_scale;
                            pb.line_to(kgpui::Point { x: jx, y: jy });
                            j += 1;
                        }
                        let ax1 = gutter + plot_w * (qz) / ((GRID - 1));
                        pb.line_to(kgpui::Point { x: ax1, y: base_y });
                        pb.close();
                        pb.fill_into(dl, tone.opacity(0.48));
                    }

                    let mx = gutter + plot_w * (qm) / ((GRID - 1));
                    let my = base_y - kde[row_off + qm] * h_scale;
                    pb.reset();
                    pb.move_to(kgpui::Point { x: mx, y: base_y });
                    pb.line_to(kgpui::Point { x: mx, y: my });
                    let mcol = if is_act { p.ink } else { p.panel.blend(tone.opacity(0.55)) };
                    pb.stroke_into(dl, if is_act { 1.5 } else { 1.0 }, mcol.opacity(fade), false);

                    pb.reset();
                    g = 0;
                    while g < GRID {
                        let gx = gutter + plot_w * (g) / ((GRID - 1));
                        let gy = base_y - kde[row_off + g] * h_scale;
                        if g == 0 { pb.move_to(kgpui::Point { x: gx, y: gy }); } else { pb.line_to(kgpui::Point { x: gx, y: gy }); }
                        g += 1;
                    }
                    pb.stroke_into(dl, if is_act { 2.25 } else { 1.5 }, tone.opacity(fade), true);
                }
                idx += 1;
            }
            pass += 1;
        }

        // Crosshair at hovered pointer OR keyboard cursor
        if rl.active >= 0 && rl.has_cursor {
            let cx = gutter + kui_ui::clamp01((read_v - dom_lo) / dom_span) * plot_w;
            pb.reset();
            pb.move_to(kgpui::Point { x: cx, y: top_pad - ROW_H * 0.5 });
            pb.line_to(kgpui::Point { x: cx, y: total_h - AXIS_H });
            pb.stroke_into(dl, 1.0, p.ink.opacity(0.35), false);
        }
    }

    let aria_str: u8[>..] = if is_zh {
        str(rl.title, "。使用上下键切换分布，左右键移动读数游标")
    } else {
        str(rl.title, ". Use Up and Down to inspect distributions, Left and Right to move cursor")
    };

    var graph = kui_ui::div(ui)
        .id_u64(graph_id)
        .role(kgpui::Role.Figure)
        .aria_label(aria_str)
        .tab_index(if empty { -1 } else { 0 })
        .focus_ring(p.focus)
        .relative()
        .w_full()
        .h(if empty { 160.0 } else { total_h })
        .overflow_hidden();

    if empty {
        graph = graph
            .flex_row()
            .items_center()
            .justify_center()
            .child(kui_ui::text_el(ui, kui::tr(ui, "No data yet", "暂无数据")).text_size(14.0).text_color(p.faint));
    } else {
        graph = graph.child(kui_ui::canvas_el(ui, gw, total_h, dl.vertices).absolute().left(0.0).top(0.0));

        // Left gutter row labels (hides if measured width >= gutter - 12, positioned at base_y - 9.0)
        si = 0;
        while si < n_series {
            let tw = kui_ui::measure_text_width(series[si].label, 12.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Regular);
            if tw < gutter - 8.0 || gw >= 420.0 {
                let is_act = rl.active == si;
                let base_y = top_pad + ((si + 1)) * ROW_H - lift_vals[si] * LIFT;
                var lbl = kui_ui::text_el(ui, series[si].label)
                    .text_size(12.0)
                    .text_color(if is_act { p.ink } else { p.secondary })
                    .whitespace_nowrap();
                if is_act { lbl = lbl.font_medium(); }
                graph = graph.child(
                    kui_ui::div(ui)
                        .absolute()
                        .left(0.0)
                        .top(max(0.0, base_y - 12.0))
                        .w(max(12.0, gutter - 6.0))
                        .overflow_hidden()
                        .child(lbl),
                );
            }
            si += 1;
        }

        // Bottom X-axis tick labels (12px centered)
        var tk_l = first_k;
        while tk_l <= last_k {
            let tv = (tk_l) * step_x;
            let txt = fmt_val(tv);
            let tw = kui_ui::measure_text_width(txt, 12.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Regular);
            let tx = gutter + ((tv - dom_lo) / dom_span) * plot_w;
            graph = graph.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(max(gutter - 4.0, min(max(gutter, gw - tw), tx - tw * 0.5)))
                    .top(total_h - 16.0)
                    .child(kui_ui::text_el(ui, txt).text_size(12.0).text_color(p.secondary).whitespace_nowrap()),
            );
            tk_l += 1;
        }

        // Gliding tooltip with fade-out hold
        if tip_op > 0.01 && tip_hold >= 0 && tip_hold < n_series && counts[tip_hold] > 0 {
            let ai = tip_hold;
            var below_cnt: i64 = 0;
            var k: i64 = 0;
            while k < counts[ai] {
                if sorted_flat[offsets[ai] + k] <= read_v { below_cnt += 1; }
                k += 1;
            }
            let pct_below = round(((below_cnt as f32) * 100.0) / (max(1, counts[ai]))) as i64;
            let to_lbl = kui::tr(ui, " to ", " 至 ");

            graph = graph.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(tip_x)
                    .top(tip_y)
                    .min_w(170.0)
                    .max_w(240.0)
                    .px_pad(12.0)
                    .py_pad(10.0)
                    .flex_col()
                    .gap(2.0)
                    .rounded(rad)
                    .bg(p.panel)
                    .border_1()
                    .border_color(p.line)
                    .shadow_lg()
                    .opacity(tip_op)
                    .child(kui_ui::text_el(ui, series[ai].label).text_size(12.0).text_color(p.secondary).whitespace_nowrap())
                    .child(
                        kui_ui::div(ui).w_full().flex_row().items_end().justify_between().gap(12.0)
                            .child(kui_ui::text_el(ui, fmt_val(meds[ai])).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap())
                            .child(kui_ui::text_el(ui, kui::tr(ui, "Median", "中位数")).text_size(12.0).text_color(p.faint).whitespace_nowrap()),
                    )
                    .child(
                        kui_ui::div(ui).w_full().flex_row().items_end().justify_between().gap(12.0)
                            .child(kui_ui::text_el(ui, str(fmt_val(q1s[ai]), to_lbl, fmt_val(q3s[ai]))).text_size(12.0).text_color(p.ink).whitespace_nowrap())
                            .child(kui_ui::text_el(ui, kui::tr(ui, "Middle half", "中间一半")).text_size(12.0).text_color(p.faint).whitespace_nowrap()),
                    )
                    .child(
                        kui_ui::div(ui).w_full().flex_row().items_end().justify_between().gap(12.0)
                            .child(kui_ui::text_el(ui, str(fmt_val(mins[ai]), to_lbl, fmt_val(maxs[ai]))).text_size(12.0).text_color(p.ink).whitespace_nowrap())
                            .child(kui_ui::text_el(ui, kui::tr(ui, "Range", "范围")).text_size(12.0).text_color(p.faint).whitespace_nowrap()),
                    )
                    .child(
                        kui_ui::text_el(ui, str(pct_below, "% ", kui::tr(ui, "at or below", "及以下"), " ", fmt_val(read_v)))
                            .mt(4.0)
                            .text_size(12.0)
                            .line_height(18.0)
                            .text_color(p.faint)
                            .whitespace_nowrap(),
                    ),
            );
        }

        // Hidden screen-reader table (`ridgeline-readings`)
        var sr_table = kui_ui::div(ui)
            .id_u64(kui_ui::eid_child(base, "ridgeline-readings"))
            .role(kgpui::Role.Table)
            .aria_label(rl.title)
            .absolute()
            .left(0.0)
            .top(0.0)
            .w(1.0)
            .h(1.0)
            .overflow_hidden()
            .opacity(0.0);
        var sri: i64 = 0;
        while sri < n_series {
            sr_table = sr_table.child(
                kui_ui::div(ui)
                    .role(kgpui::Role.Row)
                    .aria_label(str(series[sri].label, ": median ", fmt_val(meds[sri]), ", range ", fmt_val(mins[sri]), " to ", fmt_val(maxs[sri]))),
            );
            sri += 1;
        }
        graph = graph.child(sr_table);
    }

    var card = kui_ui::div(ui)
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
        .child(kui_ui::text_el(ui, rl.title).text_size(15.0).line_height(20.0).font_semibold().text_color(p.ink).truncate())
        .child(graph);

    if !empty {
        var swatches = kui_ui::div(ui).flex_row().items_center().gap(2.0);
        var sw_i: i64 = 0;
        while sw_i < 5 {
            let t = (sw_i as f32) * 0.25;
            swatches = swatches.child(
                kui_ui::div(ui).w(18.0).h(10.0).rounded(3.0).bg(p.panel.blend(hue.opacity(0.38 + t * 0.62))),
            );
            sw_i += 1;
        }
        let scale_row = kui_ui::div(ui)
            .mt(2.0)
            .w_full()
            .flex_row()
            .items_center()
            .justify_end()
            .gap(8.0)
            .child(kui_ui::text_el(ui, kui::tr(ui, "Median", "中位数")).text_size(12.0).text_color(p.secondary).whitespace_nowrap())
            .child(kui_ui::text_el(ui, fmt_val(dom_lo)).text_size(12.0).text_color(p.secondary).whitespace_nowrap())
            .child(swatches)
            .child(kui_ui::text_el(ui, fmt_val(dom_hi)).text_size(12.0).text_color(p.secondary).whitespace_nowrap());

        let detail: u8[>..] = if rl.active >= 0 && rl.active < n_series {
            let ai = rl.active;
            str(
                series[ai].label,
                "  ·  ",
                kui::tr(ui, "Median", "中位数"),
                " ",
                fmt_val(meds[ai]),
                "  ·  ",
                kui::tr(ui, "Middle half", "中间一半"),
                " ",
                fmt_val(q1s[ai]),
                " / ",
                fmt_val(q3s[ai]),
                "  ·  n=",
                counts[ai],
            )
        } else {
            str(kui::tr(ui, "Select a distribution", "选择分布查看"))
        };
        card = card
            .child(scale_row)
            .child(kui_ui::text_el(ui, detail).text_size(12.0).text_color(p.secondary).truncate());
    }

    card
}

// Pure reusable ridgeline with per-series variable-length samples (no hardcoded city bar!).
fn render_ridgeline_series(rl: Ridgeline&, ui: kui_ui::Ui&, series: const RidgeSeries[:]) -> kui_ui::El {
    var flat: f32[>..] = [];
    var offs: i64[>..] = [];
    var cnts: i64[>..] = [];
    var i: i64 = 0;
    while i < series.len {
        offs.push(flat.len);
        cnts.push(series[i].samples.len);
        var j: i64 = 0;
        while j < series[i].samples.len {
            flat.push(series[i].samples[j]);
            j += 1;
        }
        i += 1;
    }
    render_ridgeline_core(rl, ui, series, flat, offs, cnts)
}

// Backward-compatible wrapper (renders pure component when `city_labels` is empty, or overlays floating pill bar).
fn render_ridgeline(
    rl: Ridgeline&,
    ui: kui_ui::Ui&,
    series: const RidgeSeries[:],
    samples_flat: const f32[:],
    samples_per: i64,
    city_labels: const (const u8[:])[:],
) -> kui_ui::El {
    var offs: i64[>..] = [];
    var cnts: i64[>..] = [];
    var i: i64 = 0;
    while i < series.len {
        offs.push(i * samples_per);
        cnts.push(samples_per);
        i += 1;
    }
    let card = render_ridgeline_core(rl, ui, series, samples_flat, offs, cnts);
    if city_labels.len == 0 { return card; }

    let p = kui::paint_get();
    let base = kui_ui::eid_hash(rl.id);
    var city_bar = kui_ui::div(ui)
        .absolute()
        .top(11.0)
        .right(14.0)
        .flex_none()
        .flex_row()
        .items_center()
        .gap(2.0)
        .p(2.0)
        .rounded_full()
        .bg(p.stage)
        .border_1()
        .border_color(p.line);
    var ci: i64 = 0;
    while ci < city_labels.len {
        let cid = kui_ui::eid_index(kui_ui::eid_child(base, "city"), ci);
        let sel = rl.city == ci;
        var pill = kui_ui::div(ui)
            .id_u64(cid)
            .role(kgpui::Role.Button)
            .aria_label(city_labels[ci])
            .aria_toggled(if sel { kgpui::Toggled.True } else { kgpui::Toggled.False })
            .tab_index(0)
            .focus_ring(p.focus)
            .h(26.0)
            .px_pad(10.0)
            .rounded_full()
            .flex_row()
            .items_center()
            .justify_center()
            .cursor_pointer();
        if sel { pill = pill.bg(p.panel).border_1().border_color(p.line).shadow_sm(); }
        else { pill = pill.hover_bg(p.hover.opacity(0.6)); }
        pill = pill.child(
            kui_ui::text_el(ui, city_labels[ci])
                .text_size(13.0)
                .font_medium()
                .text_color(if sel { p.ink } else { p.secondary })
                .whitespace_nowrap(),
        );
        city_bar = city_bar.child(pill);
        ci += 1;
    }
    card.child(city_bar)
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("demo:ridgeline");
    let base = kui_ui::eid_hash("ridgeline-demo");

    var rl = new("ridgeline-demo", kui::tr(ui, "Daily highs", "每日最高"));
    {
        let r .= ui.state_of(sid);
        if r.initialized {
            rl.city = r.int_val & 3;
            rl.active = ((r.int_val >> 2) & 31) - 1;
            rl.key_cursor = r.bool_val;
            rl.has_cursor = ((r.int_val >> 7) & 1) != 0;
            rl.cursor_val = r.float_val;
        }
    }

    var ci: i64 = 0;
    while ci < 3 {
        let cid = kui_ui::eid_index(kui_ui::eid_child(base, "city"), ci);
        let key_act = ui.is_focused(cid) && !ui.was_clicked_keyboard(cid)
            && (ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space") || ui.key_pressed_named(" "));
        if ui.was_clicked(cid) || key_act {
            rl.city = ci;
        }
        ci += 1;
    }

    let city_labels: (const u8[:])[3] = [
        kui::tr(ui, "Zurich", "苏黎世"),
        kui::tr(ui, "Lisbon", "里斯本"),
        kui::tr(ui, "Denver", "丹佛"),
    ];
    let month_labels: (const u8[:])[12] = [
        kui::tr(ui, "Jan", "一月"),
        kui::tr(ui, "Feb", "二月"),
        kui::tr(ui, "Mar", "三月"),
        kui::tr(ui, "Apr", "四月"),
        kui::tr(ui, "May", "五月"),
        kui::tr(ui, "Jun", "六月"),
        kui::tr(ui, "Jul", "七月"),
        kui::tr(ui, "Aug", "八月"),
        kui::tr(ui, "Sep", "九月"),
        kui::tr(ui, "Oct", "十月"),
        kui::tr(ui, "Nov", "十一月"),
        kui::tr(ui, "Dec", "十二月"),
    ];
    let ids: (const u8[:])[12] = ["m0", "m1", "m2", "m3", "m4", "m5", "m6", "m7", "m8", "m9", "m10", "m11"];
    let hue = kui_ui::rgb(0x609cd8);

    var series: RidgeSeries[>..] = [];
    var samples_flat: f32[>..] = [];
    let per_month: i64 = 32;
    let step = rl.city;

    var mi: i64 = 0;
    while mi < 12 {
        series.push(RidgeSeries { id: ids[mi], label: month_labels[mi], color: hue, samples: [] });
        let season = sin(((mi - 1)) * TAU_F / 12.0);
        let center: f32 = 13.0 + season * 11.0 + (step) * 2.0;
        var n: i64 = 0;
        while n < per_month {
            let v: f32 = center + sin(((n as f32) * 0.81 + (mi) * 0.4)) * 5.0 + cos(((n as f32) * 1.31)) * 2.0;
            samples_flat.push(v);
            n += 1;
        }
        mi += 1;
    }

    let el = render_ridgeline(rl, ui, series, samples_flat, per_month, city_labels);
    {
        let r .= ui.state_of(sid);
        r.initialized = true;
        r.bool_val = rl.key_cursor;
        r.float_val = rl.cursor_val;
        r.int_val = (rl.city & 3)
            | (((rl.active + 1) & 31) << 2)
            | (if rl.has_cursor { 1 << 7 } else { 0 });
    }
    el
}
