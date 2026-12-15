// Treemap — Squarified zoomable multi-level treemap with affine zoom transitions, spatial keyboard hop, metric/shade switching, and floating tooltip.
// Source-to-source pure-K port of KUI registry/src/components/treemap.rs & extra_story/charts.rs.

namespace kui_treemap;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.text;
import engine.state;
import engine.element;
import foundation.theme;
import foundation.init;
import primitives.control;
import primitives.family;

let BRANCH_HEX: u32[4] = [0x55adff, 0x9c37be, 0xe66e00, 0x00a861];
let GAP: f32 = 2.0;
let PAD: f32 = 3.0;
let HEADER: f32 = 22.0;
let TIP: f32 = 14.0;
let STEPS: i64 = 5;

struct Rect {
    x: f32 = 0.0,
    y: f32 = 0.0,
    w: f32 = 0.0,
    h: f32 = 0.0,
}

fn rect_inset(r: Rect, top: f32, side: f32) -> Rect {
    Rect {
        x: r.x + side,
        y: r.y + top,
        w: max(0.0, r.w - side * 2.0),
        h: max(0.0, r.h - top - side),
    }
}

fn rect_gapped(r: Rect) -> Rect {
    rect_inset(r, GAP * 0.5, GAP * 0.5)
}

fn rect_center(r: Rect) -> f32, f32 {
    return r.x + r.w * 0.5, r.y + r.h * 0.5;
}

// Exact affine map carrying rect `from` onto rect `to`, applied to `r`.
fn carry(r: Rect, from: Rect, to: Rect) -> Rect {
    let sx = to.w / max(1.0, from.w);
    let sy = to.h / max(1.0, from.h);
    Rect {
        x: to.x + (r.x - from.x) * sx,
        y: to.y + (r.y - from.y) * sy,
        w: r.w * sx,
        h: r.h * sy,
    }
}

fn mix_rect(a: Rect, b: Rect, t: f32) -> Rect {
    Rect {
        x: a.x + (b.x - a.x) * t,
        y: a.y + (b.y - a.y) * t,
        w: a.w + (b.w - a.w) * t,
        h: a.h + (b.h - a.h) * t,
    }
}

struct TreemapColorScale {
    min_v: f32 = 0.0,
    max_v: f32 = 100.0,
    low_label: const u8[:] = "",
    high_label: const u8[:] = "",
    suffix: const u8[:] = "",
    branch_hues: bool = true,
}

struct TreeNode {
    id: const u8[:] = "",
    label: const u8[:] = "",
    parent: i64 = -1, // -1 = child of synthetic root
    metrics: f64[..4] = [],
    shade_values: f32[..4] = [],
    has_shade: bool[..4] = [],
}

fn node_branch(id: const u8[:], label: const u8[:], parent: i64 = -1) -> TreeNode {
    TreeNode { id: id, label: label, parent: parent, metrics: [], shade_values: [], has_shade: [] }
}

fn node_leaf(
    id: const u8[:],
    label: const u8[:],
    parent: i64,
    metrics: const f64[:],
    shades: const f32[:],
) -> TreeNode {
    var m: f64[..4] = [];
    var i: i64 = 0;
    while i < metrics.len && i < 4 {
        m.push(if is_finite(metrics[i]) && metrics[i] > 0.0 { metrics[i] } else { 0.0 });
        i += 1;
    }
    var sh: f32[..4] = [];
    var hs: bool[..4] = [];
    var j: i64 = 0;
    while j < shades.len && j < 4 {
        let finite = is_finite(shades[j]);
        sh.push(if finite { shades[j] } else { 0.0 });
        hs.push(finite);
        j += 1;
    }
    TreeNode { id: id, label: label, parent: parent, metrics: m, shade_values: sh, has_shade: hs }
}

// Legacy 2-level leaf struct preserved for API compatibility
struct TreeLeaf {
    region_idx: i64,
    sub_idx: i64,
    label: const u8[:],
    revenue: f32,
    customers: f32,
    growth: f32,
    retention: f32,
}

struct FlatNode {
    id: const u8[:] = "",
    label: const u8[:] = "",
    value: f64 = 0.0,
    has_color: bool = false,
    color_val: f32 = 0.0,
    depth: i64 = 0,
    parent: i64 = -1, // flat index, -1 for root (0)
    branch: i64 = -1, // top-level branch index 0..
    is_leaf: bool = true,
}

struct TreemapInspect {
    id: u8[..64] = [],
    value: f64 = 0.0,
    share: f64 = 0.0,
}

fn copy_id64(s: const u8[:]) -> u8[..64] {
    var out: u8[..64] = [];
    var i: i64 = 0;
    while i < s.len && i < 64 {
        out.push(s[i]);
        i += 1;
    }
    out
}

struct Treemap {
    id_str: const u8[:],
    title: const u8[:],
    center_node: i64 = 0, // flat index (0 = root)
    center_region: i64 = -1, // synced for legacy compat (-1 = root, 0.. = region)
    metric: i64 = 0,
    shade: i64 = 0,
    active_node: i64 = -1, // flat index
    active_leaf: i64 = -1, // synced for legacy compat
    key_cursor: bool = false,
    visible: bool = true,
    has_inspect: bool = false,
    last_inspect: TreemapInspect = TreemapInspect {},
}

fn new(id: const u8[:], title: const u8[:]) -> Treemap {
    Treemap {
        id_str: id,
        title: title,
        center_node: 0,
        center_region: -1,
        metric: 0,
        shade: 0,
        active_node: -1,
        active_leaf: -1,
        key_cursor: false,
        visible: true,
        has_inspect: false,
        last_inspect: TreemapInspect {},
    }
}

fn set_metric(tm: Treemap&, m: i64) { tm.metric = max(0, m); }
fn set_shade(tm: Treemap&, s: i64) { tm.shade = max(0, s); }
fn set_visible(tm: Treemap&, v: bool) { tm.visible = v; }

// Grouped thousands with at most one fraction digit, preserving minus sign (`-1,234.5`).
fn format_grouped(v: f64) -> u8[>..] {
    var out: u8[>..] = [];
    if !is_finite(v) { return str("0"); }
    let d10 = round(abs(v) * 10.0) as i64;
    if v < 0.0 && d10 > 0 { out.push('-'); }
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

fn format_pct(v: f64) -> u8[>..] {
    let d10 = round(max(0.0, v) * 1000.0) as i64;
    if d10 % 10 == 0 { return str(d10 / 10, "%"); }
    str(d10 / 10, ".", d10 % 10, "%")
}

fn hue_of(branch_idx: i64, ink: kgpui::Hsla) -> kgpui::Hsla {
    if branch_idx < 0 { return kui_ui::rgb(BRANCH_HEX[0]); }
    if branch_idx < 4 { return kui_ui::rgb(BRANCH_HEX[branch_idx]); }
    ink
}

// Quantized 5-step opacity percentage in 14..=58, returning 34 when uncolored or None.
fn shade_percent(colored: bool, has_val: bool, value: f32, lo: f32, hi: f32) -> f32 {
    if !colored || !has_val || !is_finite(value) { return 34.0; }
    let width = if hi - lo == 0.0 { 1.0 } else { hi - lo };
    let t = kui_ui::clamp01((value - lo) / width);
    14.0 + (round(t * ((STEPS - 1))) / ((STEPS - 1))) * 44.0
}

fn reveal_delay(r: Rect, view: Rect) -> f32 {
    let share = (r.w * r.h) / max(1.0, view.w * view.h);
    min(0.30, kui_ui::clamp01(1.0 - share) * 0.30)
}

// Spatial arrow-key hop: along > 1.0, minimizing along + 1.5 * across.
fn hop(cx: const f32[:], cy: const f32[:], current: i64, dx: f32, dy: f32) -> i64 {
    if current < 0 || current >= cx.len { return -1; }
    let ox = cx[current];
    let oy = cy[current];
    var best: i64 = -1;
    var best_score: f32 = 1e30;
    var j: i64 = 0;
    while j < cx.len {
        if j != current {
            let vx = cx[j] - ox;
            let vy = cy[j] - oy;
            let along = vx * dx + vy * dy;
            if along > 1.0 {
                let across = abs(vx * dy - vy * dx);
                let score = along + across * 1.5;
                if score < best_score {
                    best_score = score;
                    best = j;
                }
            }
        }
        j += 1;
    }
    best
}

// Greedy Bruls-Huizing-van Wijk squarification in f64 (handles f32::MAX*2 without overflow!).
fn squarify_f64(values: const f64[:], bounds: Rect) -> Rect[>..] {
    let n = values.len;
    var out: Rect[>..] = [];
    out.resize(n, Rect {});

    var order: i64[>..] = [];
    var max_v: f64 = 0.0;
    var i: i64 = 0;
    while i < n {
        if is_finite(values[i]) && values[i] > 0.0 {
            order.push(i);
            if values[i] > max_v { max_v = values[i]; }
        }
        i += 1;
    }
    if order.len == 0 || max_v <= 0.0 || bounds.w <= 0.0 || bounds.h <= 0.0 { return out; }

    var norm_total: f64 = 0.0;
    var ti: i64 = 0;
    while ti < order.len {
        norm_total += values[order[ti]] / max_v;
        ti += 1;
    }
    if norm_total <= 0.0 || !is_finite(norm_total) { return out; }

    // Sort descending
    var sa: i64 = 0;
    while sa < order.len {
        var sb = sa + 1;
        while sb < order.len {
            if values[order[sb]] > values[order[sa]] {
                let tmp = order[sa];
                order[sa] = order[sb];
                order[sb] = tmp;
            }
            sb += 1;
        }
        sa += 1;
    }

    let area_scale = ((bounds.w as f64) * (bounds.h)) / norm_total;
    var rx = bounds.x;
    var ry = bounds.y;
    var rw = bounds.w;
    var rh = bounds.h;
    var idx: i64 = 0;

    while idx < order.len {
        let side = max(0.001, min(rw, rh)) as f64;
        let side2 = side * side;
        let a0 = (values[order[idx]] / max_v) * area_scale;
        var row_sum: f64 = a0;
        var row_max: f64 = a0;
        var row_min: f64 = a0;
        var best_w = max((side2 * row_max) / max(1e-12, row_sum * row_sum), (row_sum * row_sum) / max(1e-12, side2 * row_min));
        var j = idx + 1;
        while j < order.len {
            let nxt = (values[order[j]] / max_v) * area_scale;
            let ns = row_sum + nxt;
            let nmax = max(row_max, nxt);
            let nmin = min(row_min, nxt);
            let nw = max((side2 * nmax) / max(1e-12, ns * ns), (ns * ns) / max(1e-12, side2 * nmin));
            if nw > best_w { break; }
            row_sum = ns;
            row_max = nmax;
            row_min = nmin;
            best_w = nw;
            j += 1;
        }

        if rw >= rh {
            let cw = (row_sum / (max(0.001, rh))) as f32;
            var cy = ry;
            var k = idx;
            while k < j {
                let area = (values[order[k]] / max_v) * area_scale;
                let th = (area / (max(0.001, cw))) as f32;
                out[order[k]] = Rect { x: rx, y: cy, w: cw, h: th };
                cy += th;
                k += 1;
            }
            rx += cw;
            rw = max(0.0, rw - cw);
        } else {
            let rh_strip = (row_sum / (max(0.001, rw))) as f32;
            var cx = rx;
            var k = idx;
            while k < j {
                let area = (values[order[k]] / max_v) * area_scale;
                let tw = (area / (max(0.001, rh_strip))) as f32;
                out[order[k]] = Rect { x: cx, y: ry, w: tw, h: rh_strip };
                cx += tw;
                k += 1;
            }
            ry += rh_strip;
            rh = max(0.0, rh - rh_strip);
        }
        idx = j;
    }
    out
}

// Backward-compatible f32 squarify wrapper
fn squarify(values: const f32[:], bounds: Rect) -> Rect[>..] {
    var v64: f64[>..] = [];
    var i: i64 = 0;
    while i < values.len {
        v64.push(values[i]);
        i += 1;
    }
    squarify_f64(v64, bounds)
}

// Flatten arbitrary hierarchy into FlatNode array (index 0 = root), computing sums & weighted-mean parent shade.
fn flatten_tree(nodes: const TreeNode[:], root_label: const u8[:], metric: i64, shade: i64) -> FlatNode[>..] {
    let n = nodes.len;
    var flat: FlatNode[>..] = [];
    flat.resize(n + 1, FlatNode {});
    flat[0] = FlatNode {
        id: "__root__",
        label: root_label,
        value: 0.0,
        has_color: false,
        color_val: 0.0,
        depth: 0,
        parent: -1,
        branch: -1,
        is_leaf: n == 0,
    };

    // Determine parent flat index & leaf status
    var has_kids: bool[>..] = [];
    has_kids.resize(n + 1, false);
    var i: i64 = 0;
    while i < n {
        let p_flat: i64 = if nodes[i].parent >= 0 && nodes[i].parent < n { nodes[i].parent + 1 } else { 0 };
        has_kids[p_flat] = true;
        flat[i + 1] = FlatNode {
            id: nodes[i].id,
            label: nodes[i].label,
            value: 0.0,
            has_color: false,
            color_val: 0.0,
            depth: 1,
            parent: p_flat,
            branch: -1,
            is_leaf: true,
        };
        i += 1;
    }
    var fi: i64 = 0;
    while fi <= n {
        flat[fi].is_leaf = !has_kids[fi];
        fi += 1;
    }

    // Assign top-level branch indices & depths
    var top_branch: i64 = 0;
    var bi: i64 = 1;
    while bi <= n {
        if flat[bi].parent == 0 {
            flat[bi].branch = top_branch;
            flat[bi].depth = 1;
            top_branch += 1;
        }
        bi += 1;
    }
    var pass: i64 = 0;
    while pass < 8 {
        var k: i64 = 1;
        while k <= n {
            let par = flat[k].parent;
            if par > 0 {
                flat[k].depth = flat[par].depth + 1;
                flat[k].branch = flat[par].branch;
            }
            k += 1;
        }
        pass += 1;
    }

    // Populate leaf values & weighted color accumulators bottom-up
    var w_sum: f64[>..] = [];
    var c_sum: f64[>..] = [];
    w_sum.resize(n + 1, 0.0);
    c_sum.resize(n + 1, 0.0);

    var li: i64 = 0;
    while li < n {
        let f_idx = li + 1;
        if flat[f_idx].is_leaf {
            let mv: f64 = if metric >= 0 && metric < nodes[li].metrics.len {
                nodes[li].metrics[metric]
            } else if nodes[li].metrics.len > 0 {
                nodes[li].metrics[0]
            } else {
                0.0
            };
            let v: f64 = if is_finite(mv) && mv > 0.0 { mv } else { 0.0 };
            flat[f_idx].value = v;
            if shade >= 0 && shade < nodes[li].has_shade.len && nodes[li].has_shade[shade] && v > 0.0 {
                let sv = nodes[li].shade_values[shade];
                flat[f_idx].has_color = true;
                flat[f_idx].color_val = sv;
                w_sum[f_idx] = (sv) * v;
                c_sum[f_idx] = v;
            }
        }
        li += 1;
    }

    // Aggregate from deepest depth up to 0
    var max_d: i64 = 0;
    var di: i64 = 1;
    while di <= n {
        if flat[di].depth > max_d { max_d = flat[di].depth; }
        di += 1;
    }
    var cur_d = max_d;
    while cur_d >= 1 {
        var k: i64 = 1;
        while k <= n {
            if flat[k].depth == cur_d {
                let par = flat[k].parent;
                if par >= 0 {
                    flat[par].value += flat[k].value;
                    w_sum[par] += w_sum[k];
                    c_sum[par] += c_sum[k];
                }
            }
            k += 1;
        }
        cur_d -= 1;
    }
    var ci: i64 = 0;
    while ci <= n {
        if !flat[ci].is_leaf && c_sum[ci] > 0.0 {
            flat[ci].has_color = true;
            flat[ci].color_val = (w_sum[ci] / c_sum[ci]) as f32;
        }
        ci += 1;
    }
    flat
}

// Compute descendant layout rectangles when `center` fills `view` (exact port of `layout_from`).
fn layout_from(flat: const FlatNode[:], center: i64, view: Rect) -> Rect[>..], bool[>..] {
    let n = flat.len;
    var rects: Rect[>..] = [];
    var visible: bool[>..] = [];
    rects.resize(n, Rect {});
    visible.resize(n, false);
    if center < 0 || center >= n { return rects, visible; }

    var queue_id: i64[>..] = [];
    var queue_rect: Rect[>..] = [];
    var queue_top: bool[>..] = [];
    queue_id.push(center);
    queue_rect.push(view);
    queue_top.push(true);

    var head: i64 = 0;
    while head < queue_id.len {
        let cur_id = queue_id[head];
        let cur_rect = queue_rect[head];
        let is_top = queue_top[head];
        head += 1;

        var kids: i64[>..] = [];
        var vals: f64[>..] = [];
        var k: i64 = 1;
        while k < n {
            if flat[k].parent == cur_id {
                kids.push(k);
                vals.push(flat[k].value);
            }
            k += 1;
        }
        if kids.len == 0 { continue; }
        let room = if is_top {
            cur_rect
        } else {
            rect_inset(cur_rect, if cur_rect.h > 48.0 && cur_rect.w > 64.0 { HEADER } else { PAD }, PAD)
        };
        let sub_r = squarify_f64(vals, room);
        var ki: i64 = 0;
        while ki < kids.len {
            let cid = kids[ki];
            let gapped = rect_gapped(sub_r[ki]);
            rects[cid] = gapped;
            visible[cid] = true;
            if !flat[cid].is_leaf {
                queue_id.push(cid);
                queue_rect.push(gapped);
                queue_top.push(false);
            }
            ki += 1;
        }
    }
    return rects, visible;
}

fn build_trail(flat: const FlatNode[:], center_node: i64) -> i64[>..] {
    var rev_trail: i64[>..] = [];
    var cur_t = center_node;
    var iter_t: i64 = 0;
    while cur_t >= 0 && cur_t < flat.len && iter_t < 16 {
        rev_trail.push(cur_t);
        cur_t = flat[cur_t].parent;
        iter_t += 1;
    }
    var trail: i64[>..] = [];
    var rti = rev_trail.len - 1;
    while rti >= 0 {
        trail.push(rev_trail[rti]);
        rti -= 1;
    }
    trail
}

fn is_ancestor_or_same(flat: const FlatNode[:], anc: i64, node: i64) -> bool {
    var cur = node;
    var iter_count: i64 = 0;
    while cur >= 0 && iter_count < 16 {
        if cur == anc { return true; }
        cur = flat[cur].parent;
        iter_count += 1;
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

fn render_treemap_tree(
    tm: Treemap&,
    ui: kui_ui::Ui&,
    nodes: const TreeNode[:],
    metric_labels: const (const u8[:])[:],
    shade_labels: const (const u8[:])[:],
    scales: const TreemapColorScale[:],
) -> kui_ui::El {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let base = kui_ui::eid_hash(tm.id_str);
    let stage_id = kui_ui::eid_child(base, "stage");
    let anim_id = kui_ui::eid_child(base, "anim");
    let tip_id = kui_ui::eid_child(base, "tip");
    let tot_id = kui_ui::eid_child(base, "tot");
    let tile_anim_base = kui_ui::eid_child(base, "ta");

    // Metric & shade buttons (click + Return/Space)
    var mi_btn: i64 = 0;
    while mi_btn < metric_labels.len {
        let mid = kui_ui::eid_index(kui_ui::eid_child(base, "met"), mi_btn);
        let key_act = ui.is_focused(mid) && !ui.was_clicked_keyboard(mid)
            && (ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space") || ui.key_pressed_named(" "));
        if ui.was_clicked(mid) || key_act { tm.metric = mi_btn; }
        mi_btn += 1;
    }
    var si_btn: i64 = 0;
    while si_btn < shade_labels.len {
        let sid = kui_ui::eid_index(kui_ui::eid_child(base, "shd"), si_btn);
        let key_act = ui.is_focused(sid) && !ui.was_clicked_keyboard(sid)
            && (ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space") || ui.key_pressed_named(" "));
        if ui.was_clicked(sid) || key_act { tm.shade = si_btn; }
        si_btn += 1;
    }

    let flat = flatten_tree(nodes, tm.title, tm.metric, tm.shade);
    let n_flat = flat.len;
    let empty = n_flat <= 1 || flat[0].value <= 0.0;
    if tm.center_node < 0 || tm.center_node >= n_flat || flat[tm.center_node].is_leaf {
        tm.center_node = 0;
    }

    // Build initial breadcrumb trail for click detection on existing breadcrumb buttons
    let prev_trail = build_trail(flat, tm.center_node);

    // Breadcrumb clicks (zoom back out to any ancestor!)
    var cr_i: i64 = 0;
    while cr_i < prev_trail.len - 1 {
        let cid = if cr_i == 0 { kui_ui::eid_child(base, "crumb-root") } else { kui_ui::eid_index(kui_ui::eid_child(base, "crumb"), prev_trail[cr_i]) };
        let key_act = ui.is_focused(cid) && !ui.was_clicked_keyboard(cid)
            && (ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space") || ui.key_pressed_named(" "));
        if ui.was_clicked(cid) || key_act {
            tm.center_node = prev_trail[cr_i];
            tm.active_node = -1;
            tm.key_cursor = false;
        }
        cr_i += 1;
    }

    // Responsive stage sizing (560px card, 420px stage, zero overflow on 320px/390px)
    let sb = ui.bounds_of(stage_id);
    let has_bounds = sb.size.width > 10.0 && sb.size.height > 10.0;
    let fallback_w = min(560.0 - 32.0, max(160.0, ui.viewport_w - 34.0));
    let stage_w: f32 = if has_bounds { min(fallback_w, sb.size.width) } else { fallback_w };
    let stage_h: f32 = 420.0;
    let view = Rect { x: 0.0, y: 0.0, w: stage_w, h: stage_h };

    let cur_rects, cur_vis = layout_from(flat, tm.center_node, view);

    // Collect direct children of tm.center_node for spatial keyboard navigation
    var top_kids: i64[>..] = [];
    var top_cx: f32[>..] = [];
    var top_cy: f32[>..] = [];
    var tk: i64 = 1;
    while tk < n_flat {
        if flat[tk].parent == tm.center_node && cur_vis[tk] && cur_rects[tk].w > 0.5 && cur_rects[tk].h > 0.5 {
            let cx, cy = rect_center(cur_rects[tk]);
            top_kids.push(tk);
            top_cx.push(cx);
            top_cy.push(cy);
        }
        tk += 1;
    }

    // Keyboard navigation on `treemap-stage` (Right/Left/Down/Up hop, Home/End, Return/Space zoom in, Escape/Backspace zoom out)
    if !empty && ui.is_focused(stage_id) && top_kids.len > 0 {
        var cur_pos: i64 = -1;
        var pk: i64 = 0;
        while pk < top_kids.len {
            if top_kids[pk] == tm.active_node { cur_pos = pk; break; }
            pk += 1;
        }
        if ui.key_pressed_named("Right") || ui.key_pressed_named("ArrowRight") {
            let nxt = if cur_pos < 0 { 0 } else { hop(top_cx, top_cy, cur_pos, 1.0, 0.0) };
            if nxt >= 0 { tm.active_node = top_kids[nxt]; tm.key_cursor = true; }
        } else if ui.key_pressed_named("Left") || ui.key_pressed_named("ArrowLeft") {
            let nxt = if cur_pos < 0 { 0 } else { hop(top_cx, top_cy, cur_pos, -1.0, 0.0) };
            if nxt >= 0 { tm.active_node = top_kids[nxt]; tm.key_cursor = true; }
        } else if ui.key_pressed_named("Down") || ui.key_pressed_named("ArrowDown") {
            let nxt = if cur_pos < 0 { 0 } else { hop(top_cx, top_cy, cur_pos, 0.0, 1.0) };
            if nxt >= 0 { tm.active_node = top_kids[nxt]; tm.key_cursor = true; }
        } else if ui.key_pressed_named("Up") || ui.key_pressed_named("ArrowUp") {
            let nxt = if cur_pos < 0 { 0 } else { hop(top_cx, top_cy, cur_pos, 0.0, -1.0) };
            if nxt >= 0 { tm.active_node = top_kids[nxt]; tm.key_cursor = true; }
        } else if ui.key_pressed_named("Home") {
            tm.active_node = top_kids[0];
            tm.key_cursor = true;
        } else if ui.key_pressed_named("End") {
            tm.active_node = top_kids[top_kids.len - 1];
            tm.key_cursor = true;
        } else if ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space") || ui.key_pressed_named(" ") {
            if tm.active_node > 0 && tm.active_node < n_flat && !flat[tm.active_node].is_leaf {
                let target = tm.active_node;
                tm.center_node = target;
                // Select first child of newly zoomed branch
                var first_c: i64 = -1;
                var fk: i64 = 1;
                while fk < n_flat { if flat[fk].parent == target { first_c = fk; break; } fk += 1; }
                tm.active_node = first_c;
                tm.key_cursor = true;
            }
        } else if ui.key_pressed_named("Escape") || ui.key_pressed_named("Backspace") {
            if tm.center_node > 0 {
                let old_center = tm.center_node;
                tm.center_node = max(0, flat[old_center].parent);
                tm.active_node = old_center;
                tm.key_cursor = true;
            } else {
                tm.active_node = -1;
                tm.key_cursor = false;
            }
        }
    }

    // Tile hover & click drilldown (deepest hovered tile wins!)
    var hover_node: i64 = -1;
    var hover_depth: i64 = -1;
    var ni: i64 = 1;
    while ni < n_flat {
        if cur_vis[ni] {
            let tid = kui_ui::eid_index(kui_ui::eid_child(base, "tile"), ni);
            if ui.is_hovered(tid) && flat[ni].depth >= hover_depth {
                hover_node = ni;
                hover_depth = flat[ni].depth;
                if ui.has_mouse_move() { tm.key_cursor = false; }
            }
            if ui.was_clicked(tid) {
                if !flat[ni].is_leaf {
                    tm.center_node = ni;
                    tm.active_node = -1;
                    tm.key_cursor = false;
                } else if flat[ni].parent != tm.center_node && flat[ni].parent > 0 {
                    // Clicking a nested leaf zooms into its parent branch!
                    tm.center_node = flat[ni].parent;
                    tm.active_node = -1;
                    tm.key_cursor = false;
                } else {
                    tm.active_node = if tm.active_node == ni { -1 } else { ni };
                    tm.key_cursor = false;
                }
            }
        }
        ni += 1;
    }

    // Recompute layout and breadcrumb trail after all clicks/keys so this frame reflects zoom immediately!
    let trail = build_trail(flat, tm.center_node);
    let rects, vis = layout_from(flat, tm.center_node, view);

    // Sync legacy center_region / active_leaf fields
    tm.center_region = if tm.center_node == 0 { -1 } else { flat[tm.center_node].branch };
    let inspect_node = if hover_node > 0 && hover_node < n_flat && vis[hover_node] {
        hover_node
    } else if tm.active_node > 0 && tm.active_node < n_flat && vis[tm.active_node] {
        tm.active_node
    } else {
        -1
    };
    tm.active_leaf = if inspect_node > 0 && flat[inspect_node].is_leaf { inspect_node } else { -1 };

    if inspect_node > 0 && inspect_node < n_flat {
        let par_id = max(0, flat[inspect_node].parent);
        let par_v = max(0.000001, flat[par_id].value);
        tm.has_inspect = true;
        tm.last_inspect = TreemapInspect {
            id: copy_id64(flat[inspect_node].id),
            value: flat[inspect_node].value,
            share: flat[inspect_node].value / par_v,
        };
    }

    // Viewport reveal (0.9s), tile morph (0.62s), & total vertical slide-swap (0.24s)
    let on_screen = tm.visible && (!has_bounds || intersects_viewport(sb, ui.viewport_w, ui.viewport_h));
    var moving = false;
    var reveal_t: f32 = 1.0;
    var stage_resized = false;
    {
        let ast .= ui.state_of(anim_id);
        if !ast.initialized {
            ast.initialized = true;
            ast.primary_slide.reset(0.0);
            ast.bool_val = false;
            ast.float_val = stage_w;
        } else if abs(ast.float_val - stage_w) > 1.0 {
            stage_resized = true;
            ast.float_val = stage_w;
        }
        if on_screen && !ast.bool_val {
            ast.bool_val = true;
            ast.primary_slide.duration(1.0, 0.90, rm);
        }
        let rv, rmv = ast.primary_slide.value(rm);
        reveal_t = if rm { 1.0 } else { kui_ui::clamp01(rv) };
        if rmv { moving = true; }
    }

    let view_total = flat[tm.center_node].value;
    var tot_off: f32 = 0.0;
    var tot_op: f32 = 1.0;
    {
        let tst .= ui.state_of(tot_id);
        if !tst.initialized {
            tst.initialized = true;
            tst.float_val = view_total as f32;
            tst.primary_slide.reset(1.0);
        } else if abs(tst.float_val - (view_total as f32)) > 0.01 {
            tst.float_val2 = if (view_total as f32) >= tst.float_val { 1.0 } else { -1.0 };
            tst.float_val = view_total as f32;
            tst.primary_slide.reset(0.0);
            tst.primary_slide.duration(1.0, 0.24, rm);
        }
        let tv, tmv = tst.primary_slide.value(rm);
        let p_t = kui_ui::clamp01(tv);
        tot_off = (1.0 - p_t) * 6.0 * tst.float_val2;
        tot_op = p_t;
        if tmv { moving = true; }
    }

    // Resolve color scale for active shade
    let has_scale = scales.len > 0;
    let sc_idx = if has_scale { max(0, min(scales.len - 1, tm.shade)) } else { 0 };
    let scale = if has_scale { scales[sc_idx] } else { TreemapColorScale { min_v: 0.0, max_v: 100.0, branch_hues: true, .. } };
    let colored = has_scale || shade_labels.len > 0;

    // Determine focused top-level branch for branch dimming (0.50)
    let focus_branch: i64 = if inspect_node > 0 { flat[inspect_node].branch } else { -1 };

    let stage_aria: u8[>..] = if is_zh {
        str(tm.title, "。使用方向键选择区块，按 Enter 下钻，按 Escape 返回上级")
    } else {
        str(tm.title, ". Use arrow keys to move between tiles, Enter to zoom in, Escape to zoom out")
    };

    var stage = kui_ui::div(ui)
        .id_u64(stage_id)
        .role(kgpui::Role.Group)
        .aria_label(stage_aria)
        .tab_index(if empty { -1 } else { 0 })
        .focus_ring(p.focus)
        .relative()
        .w_full()
        .h(stage_h)
        .rounded(12.0)
        .overflow_hidden()
        .bg(p.panel);

    if empty {
        stage = stage
            .flex_row()
            .items_center()
            .justify_center()
            .child(
                kui_ui::text_el(ui, kui::tr(ui, "No data yet", "暂无数据"))
                    .text_size(14.0)
                    .text_color(p.faint),
            );
    } else {
        // Render visible tiles sorted by ascending depth (branches underneath leaves)
        var max_d: i64 = 1;
        var mdi: i64 = 1;
        while mdi < n_flat { if vis[mdi] && flat[mdi].depth > max_d { max_d = flat[mdi].depth; } mdi += 1; }

        var d_cur: i64 = 1;
        while d_cur <= max_d {
            var k: i64 = 1;
            while k < n_flat {
                if vis[k] && flat[k].depth == d_cur {
                    let target_r = rects[k];
                    // Smooth morph per tile (0.62s) + first reveal wave from tile center
                    let ta_eid = kui_ui::eid_index(tile_anim_base, k);
                    var r = target_r;
                    {
                        let tst .= ui.state_of(ta_eid);
                        if !tst.initialized || stage_resized {
                            tst.initialized = true;
                            tst.primary_slide.reset(target_r.x);
                            tst.secondary_slide.reset(target_r.y);
                            tst.hover_slide.reset(target_r.w);
                            tst.press_slide.reset(target_r.h);
                        } else {
                            tst.primary_slide.duration(target_r.x, 0.62, rm);
                            tst.secondary_slide.duration(target_r.y, 0.62, rm);
                            tst.hover_slide.duration(target_r.w, 0.62, rm);
                            tst.press_slide.duration(target_r.h, 0.62, rm);
                        }
                        let rx, rxm = tst.primary_slide.value(rm);
                        let ry, rym = tst.secondary_slide.value(rm);
                        let rw, rwm = tst.hover_slide.value(rm);
                        let rh, rhm = tst.press_slide.value(rm);
                        r = Rect { x: rx, y: ry, w: max(0.0, rw), h: max(0.0, rh) };
                        if rxm || rym || rwm || rhm { moving = true; }
                    }
                    if reveal_t < 0.999 {
                        let delay = reveal_delay(target_r, view);
                        let local_t = kui_ui::clamp01((reveal_t - delay) / 0.70);
                        let cx, cy = rect_center(r);
                        r = mix_rect(Rect { x: cx, y: cy, w: 0.0, h: 0.0 }, r, local_t);
                    }
                    if r.w >= 2.0 && r.h >= 2.0 {
                        let hue = if scale.branch_hues { hue_of(flat[k].branch, p.ink) } else { p.ink };
                        let sh_pct = shade_percent(colored, flat[k].has_color, flat[k].color_val, scale.min_v, scale.max_v);
                        let fill_op: f32 = if !flat[k].is_leaf { 0.12 } else { sh_pct / 100.0 };
                        let fill_c = p.panel.blend(hue.opacity(fill_op));
                        let is_act = inspect_node == k;
                        let in_lineage = inspect_node > 0 && !is_act && is_ancestor_or_same(flat, k, inspect_node);
                        let dim = focus_branch >= 0 && flat[k].branch != focus_branch;

                        let tid = kui_ui::eid_index(kui_ui::eid_child(base, "tile"), k);
                        let rel_depth = flat[k].depth - flat[tm.center_node].depth;
                        let pad_x: f32 = if !flat[k].is_leaf { 8.0 } else if rel_depth >= 2 { 7.0 } else { 8.0 };
                        let pad_y: f32 = if !flat[k].is_leaf { 3.0 } else if rel_depth >= 2 { 5.0 } else { 6.0 };

                        var tile = kui_ui::div(ui)
                            .id_u64(tid)
                            .role(kgpui::Role.Button)
                            .aria_label(str(flat[k].label, ": ", format_grouped(flat[k].value)))
                            .absolute()
                            .left(r.x)
                            .top(r.y)
                            .w(r.w)
                            .h(r.h)
                            .rounded(6.0)
                            .bg(fill_c)
                            .opacity(if dim { 0.50 } else { 1.0 })
                            .overflow_hidden()
                            .px_pad(pad_x)
                            .py_pad(pad_y)
                            .cursor_pointer();
                        if is_act {
                            tile = tile.border(2.0).border_color(p.ink);
                        } else if in_lineage {
                            tile = tile.border(1.0).border_color(hue.opacity(0.70));
                        }

                        if !flat[k].is_leaf {
                            if r.w > 64.0 && r.h > 48.0 {
                                tile = tile
                                    .flex_row()
                                    .items_start()
                                    .justify_between()
                                    .gap(4.0)
                                    .child(kui_ui::text_el(ui, flat[k].label).flex_1().min_w(0.0).text_size(12.0).line_height(16.0).font_medium().text_color(p.ink).truncate())
                                    .child(kui_ui::text_el(ui, format_grouped(flat[k].value)).flex_none().text_size(12.0).line_height(16.0).text_color(p.ink.opacity(0.60)).whitespace_nowrap());
                            }
                        } else {
                            let room: i64 = if r.w > 64.0 && r.h > 54.0 { 2 } else if r.w > 64.0 && r.h > 38.0 { 1 } else { 0 };
                            tile = tile.flex_col().gap(1.0);
                            if room >= 1 {
                                tile = tile.child(kui_ui::text_el(ui, flat[k].label).w_full().min_w(0.0).text_size(12.0).line_height(16.0).font_medium().text_color(p.ink).truncate());
                            }
                            if room >= 2 {
                                tile = tile.child(kui_ui::text_el(ui, format_grouped(flat[k].value)).w_full().min_w(0.0).text_size(12.0).line_height(16.0).text_color(p.ink.opacity(0.72)).truncate());
                            }
                        }
                        stage = stage.child(tile);
                    }
                }
                k += 1;
            }
            d_cur += 1;
        }

        // Gliding pointer/keyboard-following tooltip (`TIP = 14`, dynamic width 160..=240, fade 0.16s)
        var tip_x: f32 = 12.0;
        var tip_y: f32 = 12.0;
        var tip_op: f32 = 0.0;
        var tip_node: i64 = inspect_node;
        {
            let tst .= ui.state_of(tip_id);
            if !tst.initialized {
                tst.initialized = true;
                tst.int_val = -1;
                tst.hover_slide.reset(0.0);
            }
            if inspect_node > 0 && inspect_node < n_flat && vis[inspect_node] {
                let tw_est: f32 = 192.0;
                let th_est: f32 = 92.0;
                var ax: f32 = 0.0;
                var ay: f32 = 0.0;
                if !tm.key_cursor && has_bounds && hover_node > 0 {
                    ax = ui.mouse_pos.x - sb.origin.x;
                    ay = ui.mouse_pos.y - sb.origin.y;
                } else {
                    let cx, cy = rect_center(rects[inspect_node]);
                    ax = cx;
                    ay = cy;
                }
                var tx = ax + TIP;
                if tx + tw_est > stage_w - 8.0 { tx = ax - TIP - tw_est; }
                tx = max(8.0, min(max(8.0, stage_w - tw_est - 8.0), tx));
                var ty = ay + TIP;
                if ty + th_est > stage_h - 8.0 { ty = ay - TIP - th_est; }
                ty = max(8.0, min(max(8.0, stage_h - th_est - 8.0), ty));
                if tst.int_val < 0 {
                    tst.primary_slide.reset(tx);
                    tst.secondary_slide.reset(ty);
                } else {
                    tst.primary_slide.duration(tx, 0.26, rm);
                    tst.secondary_slide.duration(ty, 0.26, rm);
                }
                tst.int_val = inspect_node;
                tst.hover_slide.duration(1.0, 0.16, rm);
            } else {
                tst.hover_slide.duration(0.0, 0.16, rm);
            }
            let gx, gxm = tst.primary_slide.value(rm);
            let gy, gym = tst.secondary_slide.value(rm);
            let opv, opm = tst.hover_slide.value(rm);
            tip_x = gx;
            tip_y = gy;
            tip_op = kui_ui::clamp01(opv);
            tip_node = tst.int_val;
            if gxm || gym || opm { moving = true; }
        }

        if tip_op > 0.01 && tip_node > 0 && tip_node < n_flat {
            let fn_t = flat[tip_node];
            let par_id = max(0, fn_t.parent);
            let par_v = max(0.000001, flat[par_id].value);
            let shade_lbl = if shade_labels.len > 0 && tm.shade < shade_labels.len { shade_labels[tm.shade] } else { "" };
            var tip = kui_ui::div(ui)
                .absolute()
                .left(tip_x)
                .top(tip_y)
                .min_w(160.0)
                .max_w(240.0)
                .px_pad(12.0)
                .py_pad(10.0)
                .rounded(14.0)
                .bg(p.tray)
                .border_1()
                .border_color(p.line)
                .shadow_lg()
                .opacity(tip_op)
                .flex_col()
                .gap(2.0);
            if par_id > 0 {
                tip = tip.child(kui_ui::text_el(ui, flat[par_id].label).text_size(12.0).text_color(p.faint).whitespace_nowrap());
            }
            tip = tip
                .child(
                    kui_ui::div(ui).w_full().flex_row().items_center().justify_between().gap(10.0)
                        .child(kui_ui::text_el(ui, fn_t.label).text_size(14.0).text_color(p.ink).truncate())
                        .child(kui_ui::text_el(ui, format_grouped(fn_t.value)).flex_none().text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap()),
                )
                .child(kui_ui::text_el(ui, str(format_pct(fn_t.value / par_v), " ", kui::tr(ui, "of ", "占 "), flat[par_id].label)).text_size(12.0).text_color(p.faint).whitespace_nowrap());
            if fn_t.has_color && shade_lbl.len > 0 {
                tip = tip.child(kui_ui::text_el(ui, str(shade_lbl, " ", format_grouped(fn_t.color_val), scale.suffix)).text_size(12.0).text_color(p.faint).whitespace_nowrap());
            }
            stage = stage.child(tip);
        }

        // Hidden screen-reader table (`treemap-readings`)
        var sr_table = kui_ui::div(ui)
            .id_u64(kui_ui::eid_child(base, "treemap-readings"))
            .role(kgpui::Role.Table)
            .aria_label(tm.title)
            .absolute()
            .left(0.0)
            .top(0.0)
            .w(1.0)
            .h(1.0)
            .overflow_hidden()
            .opacity(0.0);
        var sri: i64 = 1;
        while sri < n_flat {
            if vis[sri] {
                sr_table = sr_table.child(
                    kui_ui::div(ui)
                        .role(kgpui::Role.Row)
                        .aria_label(str(flat[sri].label, ": ", format_grouped(flat[sri].value))),
                );
            }
            sri += 1;
        }
        stage = stage.child(sr_table);
    }

    if moving && on_screen {
        ui.request_animation_frame();
    }

    // Header: title + optional metric & shade pills (hidden when labels empty!)
    var ctrl_row = kui_ui::div(ui).flex_row().flex_wrap().gap(6.0);
    if metric_labels.len > 0 {
        var met_bar = kui_ui::div(ui).flex_none().p(3.0).rounded(rad).bg(p.stage).flex_row().items_center().gap(2.0);
        var m_i: i64 = 0;
        while m_i < metric_labels.len {
            let mid = kui_ui::eid_index(kui_ui::eid_child(base, "met"), m_i);
            let sel = tm.metric == m_i;
            met_bar = met_bar.child(
                kui_ui::div(ui)
                    .id_u64(mid)
                    .role(kgpui::Role.Button)
                    .aria_label(metric_labels[m_i])
                    .aria_toggled(if sel { kgpui::Toggled.True } else { kgpui::Toggled.False })
                    .tab_index(0)
                    .focus_ring(p.focus)
                    .h(28.0)
                    .px_pad(10.0)
                    .rounded(max(4.0, rad - 2.0))
                    .bg(if sel { p.hover } else { kgpui::transparent_black() })
                    .hover_bg(p.hover)
                    .flex_row()
                    .items_center()
                    .cursor_pointer()
                    .child(kui_ui::text_el(ui, metric_labels[m_i]).text_size(14.0).font_medium().text_color(if sel { p.ink } else { p.secondary }).whitespace_nowrap()),
            );
            m_i += 1;
        }
        ctrl_row = ctrl_row.child(met_bar);
    }
    if shade_labels.len > 0 {
        var shd_bar = kui_ui::div(ui).flex_none().p(3.0).rounded(rad).bg(p.stage).flex_row().items_center().gap(2.0);
        var s_i: i64 = 0;
        while s_i < shade_labels.len {
            let sid = kui_ui::eid_index(kui_ui::eid_child(base, "shd"), s_i);
            let sel = tm.shade == s_i;
            shd_bar = shd_bar.child(
                kui_ui::div(ui)
                    .id_u64(sid)
                    .role(kgpui::Role.Button)
                    .aria_label(shade_labels[s_i])
                    .aria_toggled(if sel { kgpui::Toggled.True } else { kgpui::Toggled.False })
                    .tab_index(0)
                    .focus_ring(p.focus)
                    .h(28.0)
                    .px_pad(10.0)
                    .rounded(max(4.0, rad - 2.0))
                    .bg(if sel { p.hover } else { kgpui::transparent_black() })
                    .hover_bg(p.hover)
                    .flex_row()
                    .items_center()
                    .cursor_pointer()
                    .child(kui_ui::text_el(ui, shade_labels[s_i]).text_size(14.0).font_medium().text_color(if sel { p.ink } else { p.secondary }).whitespace_nowrap()),
            );
            s_i += 1;
        }
        ctrl_row = ctrl_row.child(shd_bar);
    }

    // Multi-level breadcrumbs (`min_h 32, px 6, r 10, 14px`) + sliding total (`w 90, h 20, 14px MEDIUM`)
    let slash_col = p.panel.blend(p.ink.opacity(0.32));
    var crumbs = kui_ui::div(ui).flex_row().flex_wrap().items_center().gap(2.0);
    var ti_c: i64 = 0;
    while ti_c < trail.len {
        let fid = trail[ti_c];
        let is_last = ti_c == trail.len - 1;
        if ti_c > 0 {
            crumbs = crumbs.child(kui_ui::text_el(ui, "/").text_size(14.0).text_color(slash_col).whitespace_nowrap());
        }
        if is_last {
            crumbs = crumbs.child(
                kui_ui::div(ui).min_h(32.0).px_pad(6.0).flex_row().items_center()
                    .child(kui_ui::text_el(ui, flat[fid].label).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap()),
            );
        } else {
            let cid = if ti_c == 0 { kui_ui::eid_child(base, "crumb-root") } else { kui_ui::eid_index(kui_ui::eid_child(base, "crumb"), fid) };
            crumbs = crumbs.child(
                kui_ui::div(ui)
                    .id_u64(cid)
                    .role(kgpui::Role.Button)
                    .aria_label(flat[fid].label)
                    .tab_index(0)
                    .focus_ring(p.focus)
                    .min_h(32.0)
                    .px_pad(6.0)
                    .rounded(10.0)
                    .hover_bg(p.ink.opacity(0.05))
                    .flex_row()
                    .items_center()
                    .cursor_pointer()
                    .child(kui_ui::text_el(ui, flat[fid].label).text_size(14.0).text_color(p.secondary).whitespace_nowrap()),
            );
        }
        ti_c += 1;
    }

    let total_el = kui_ui::div(ui)
        .w(90.0)
        .h(20.0)
        .relative()
        .overflow_hidden()
        .flex_row()
        .items_center()
        .justify_end()
        .child(
            kui_ui::text_el(ui, format_grouped(view_total))
                .top(tot_off)
                .opacity(tot_op)
                .text_size(14.0)
                .font_medium()
                .text_color(p.ink)
                .whitespace_nowrap(),
        );

    var card = kui_ui::div(ui)
        .w_full()
        .max_w(560.0)
        .p(16.0)
        .rounded(rad)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(12.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .flex_wrap()
                .items_center()
                .justify_between()
                .gap(8.0)
                .child(kui_ui::text_el(ui, tm.title).text_size(15.0).line_height(20.0).font_semibold().text_color(p.ink).truncate())
                .child(ctrl_row),
        )
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .justify_between()
                .gap(8.0)
                .child(crumbs)
                .child(total_el),
        )
        .child(stage);

    // 5-step color scale footer when shading is configured
    if has_scale || shade_labels.len > 0 {
        let step_hue = if tm.center_node > 0 && scale.branch_hues {
            hue_of(flat[tm.center_node].branch, p.ink)
        } else {
            p.ink
        };
        let sh_name = if shade_labels.len > 0 && tm.shade < shade_labels.len { shade_labels[tm.shade] } else { "" };
        let lo_txt: u8[>..] = if scale.low_label.len > 0 { str(scale.low_label) } else { str(format_grouped(scale.min_v), scale.suffix) };
        let hi_txt: u8[>..] = if scale.high_label.len > 0 { str(scale.high_label) } else { str(format_grouped(scale.max_v), scale.suffix) };
        var scale_bar = kui_ui::div(ui).flex_row().items_center().gap(2.0);
        var st_i: i64 = 0;
        while st_i < STEPS {
            let op = (14.0 + ((st_i as f32) / ((STEPS - 1))) * 44.0) / 100.0;
            scale_bar = scale_bar.child(kui_ui::div(ui).w(18.0).h(10.0).rounded(3.0).bg(p.panel.blend(step_hue.opacity(op))).flex_none());
            st_i += 1;
        }
        card = card.child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .flex_wrap()
                .items_center()
                .gap(8.0)
                .when(sh_name.len > 0) { it.child(kui_ui::text_el(ui, sh_name).text_size(12.0).text_color(p.secondary).whitespace_nowrap()) }
                .child(kui_ui::text_el(ui, lo_txt).text_size(12.0).text_color(p.faint).whitespace_nowrap())
                .child(scale_bar)
                .child(kui_ui::text_el(ui, hi_txt).text_size(12.0).text_color(p.faint).whitespace_nowrap()),
        );
    }

    card
}

// Backward-compatible wrapper converting legacy `region_labels` + `TreeLeaf[:]` into generic `TreeNode` hierarchy.
fn render_treemap(
    tm: Treemap&,
    ui: kui_ui::Ui&,
    region_labels: const (const u8[:])[:],
    leaves: const TreeLeaf[:],
) -> kui_ui::El {
    var nodes: TreeNode[>..] = [];
    var r: i64 = 0;
    while r < region_labels.len {
        nodes.push(node_branch(region_labels[r], region_labels[r], -1));
        r += 1;
    }
    var li: i64 = 0;
    while li < leaves.len {
        let lf = leaves[li];
        let mets: f64[2] = [lf.revenue, lf.customers];
        let shds: f32[2] = [lf.growth, lf.retention];
        nodes.push(node_leaf(lf.label, lf.label, lf.region_idx, mets, shds));
        li += 1;
    }
    let m_labels: (const u8[:])[2] = [kui::tr(ui, "Revenue", "收入"), kui::tr(ui, "Customers", "客户数")];
    let s_labels: (const u8[:])[2] = [kui::tr(ui, "Growth", "增长"), kui::tr(ui, "Retention", "留存")];
    let scales: TreemapColorScale[2] = [
        TreemapColorScale { min_v: 0.0, max_v: 20.0, suffix: "%", branch_hues: true, .. },
        TreemapColorScale { min_v: 70.0, max_v: 100.0, suffix: "%", branch_hues: true, .. },
    ];
    if tm.center_region >= 0 && tm.center_region < region_labels.len && tm.center_node == 0 {
        tm.center_node = tm.center_region + 1;
    }
    render_treemap_tree(tm, ui, nodes, m_labels, s_labels, scales)
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("demo:treemap");
    var tm = new("treemap-demo", kui::tr(ui, "Business by region", "各地区业务"));
    {
        let r .= ui.state_of(sid);
        if r.initialized {
            tm.center_node = r.int_val & 31;
            tm.metric = (r.int_val >> 5) & 1;
            tm.shade = (r.int_val >> 6) & 1;
            tm.active_node = ((r.int_val >> 7) & 63) - 1;
            tm.key_cursor = r.bool_val;
        }
    }

    let regions: (const u8[:])[4] = [
        kui::tr(ui, "North", "北区"),
        kui::tr(ui, "South", "南区"),
        kui::tr(ui, "West", "西区"),
        kui::tr(ui, "East", "东区"),
    ];
    let sub_labels: (const u8[:])[3] = [
        kui::tr(ui, "Basic", "基础"),
        kui::tr(ui, "Team", "团队"),
        kui::tr(ui, "Enterprise", "企业"),
    ];
    let parts: f64[3] = [0.40, 0.35, 0.25];
    let ret_base: f32[4] = [70.0, 74.0, 89.0, 96.5];

    var nodes: TreeNode[>..] = [];
    var r: i64 = 0;
    while r < 4 {
        nodes.push(node_branch(regions[r], regions[r], -1));
        r += 1;
    }
    var reg_i: i64 = 0;
    while reg_i < 4 {
        var s_i: i64 = 0;
        while s_i < 3 {
            let rev = (400.0 - (reg_i) * 55.0) * parts[s_i];
            let cust = rev * (1.2 + (reg_i) * 0.3);
            let growth: f32 = 4.0 + (reg_i) * 3.0 + (parts[s_i] as f32) * 6.0;
            let ret: f32 = ret_base[reg_i] + (parts[s_i] as f32) * 2.0;
            let mets: f64[2] = [rev, cust];
            let shds: f32[2] = [growth, ret];
            nodes.push(node_leaf(sub_labels[s_i], sub_labels[s_i], reg_i, mets, shds));
            s_i += 1;
        }
        reg_i += 1;
    }
    let m_labels: (const u8[:])[2] = [kui::tr(ui, "Revenue", "收入"), kui::tr(ui, "Customers", "客户数")];
    let s_labels: (const u8[:])[2] = [kui::tr(ui, "Growth", "增长"), kui::tr(ui, "Retention", "留存")];
    let scales: TreemapColorScale[2] = [
        TreemapColorScale { min_v: 0.0, max_v: 20.0, suffix: "%", branch_hues: true, .. },
        TreemapColorScale { min_v: 70.0, max_v: 100.0, suffix: "%", branch_hues: true, .. },
    ];

    let el = render_treemap_tree(tm, ui, nodes, m_labels, s_labels, scales);
    {
        let r .= ui.state_of(sid);
        r.initialized = true;
        r.bool_val = tm.key_cursor;
        r.int_val = (tm.center_node & 31)
            | ((tm.metric & 1) << 5)
            | ((tm.shade & 1) << 6)
            | (((tm.active_node + 1) & 63) << 7);
    }
    el
}
