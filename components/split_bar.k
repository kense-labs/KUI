// SplitBar — Part-to-whole segmented bar with OkLab washes, hover expansion, multi-row leader callouts, animated counters, and toggleable legend.
// Source-to-source pure-K port of KUI registry/src/components/split_bar.rs & extra_story/charts.rs.

namespace kui_split_bar;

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
import primitives.color_motion;
import components.animated_counter;

struct SplitSegment {
    id: const u8[:],
    label: const u8[:],
    value: f64,
    color: kgpui::Hsla,
}

fn segment_new(id: const u8[:], label: const u8[:], value: f64, color: kgpui::Hsla) -> SplitSegment {
    SplitSegment {
        id: id,
        label: label,
        value: if is_finite(value) && value > 0.0 { value } else { 0.0 },
        color: color,
    }
}

struct SplitInspect {
    id: const u8[:] = "",
    value: f64 = 0.0,
    share: f64 = 0.0,
}

struct SplitBar {
    id_str: const u8[:],
    title: const u8[:],
    description: const u8[:] = "",
    unit: const u8[:] = "",
    total_label: const u8[:] = "",
    period: i64 = 0,
    hidden_mask: i64 = 0,
    hidden_hashes: u64[..32] = [],
    pinned: i64 = -1,
    active: i64 = -1,
    key_cursor: bool = false,
    visible: bool = true,
    has_inspect: bool = false,
    last_inspect: SplitInspect = SplitInspect {},
}

fn new(id: const u8[:], title: const u8[:], desc: const u8[:] = "", unit: const u8[:] = "") -> SplitBar {
    SplitBar {
        id_str: id,
        title: title,
        description: desc,
        unit: unit,
        total_label: "",
        period: 0,
        hidden_mask: 0,
        hidden_hashes: [],
        pinned: -1,
        active: -1,
        key_cursor: false,
        visible: true,
        has_inspect: false,
        last_inspect: SplitInspect {},
    }
}

fn with_description(sb: SplitBar, desc: const u8[:]) -> SplitBar { SplitBar { description: desc, ..sb } }
fn with_unit(sb: SplitBar, unit: const u8[:]) -> SplitBar { SplitBar { unit: unit, ..sb } }
fn with_total_label(sb: SplitBar, lbl: const u8[:]) -> SplitBar { SplitBar { total_label: lbl, ..sb } }
fn set_visible(sb: SplitBar&, visible: bool) { sb.visible = visible; }

fn is_hidden_hash(sb: const SplitBar&, h: u64) -> bool {
    var i: i64 = 0;
    while i < sb.hidden_hashes.len {
        if sb.hidden_hashes[i] == h { return true; }
        i += 1;
    }
    false
}

fn is_hidden(sb: const SplitBar&, seg_id: const u8[:], idx: i64 = -1) -> bool {
    if is_hidden_hash(sb, kui_ui::eid_hash(seg_id)) { return true; }
    if idx >= 0 && idx < 62 && (sb.hidden_mask & (1 << idx)) != 0 { return true; }
    false
}

fn toggle_hidden_idx(sb: SplitBar&, segments: const SplitSegment[:], idx: i64) {
    if idx < 0 || idx >= segments.len { return; }
    let h = kui_ui::eid_hash(segments[idx].id);
    var found: i64 = -1;
    var i: i64 = 0;
    while i < sb.hidden_hashes.len {
        if sb.hidden_hashes[i] == h { found = i; break; }
        i += 1;
    }
    let off = found >= 0 || (idx < 62 && (sb.hidden_mask & (1 << idx)) != 0);
    if off {
        if found >= 0 {
            var next: u64[..32] = [];
            var j: i64 = 0;
            while j < sb.hidden_hashes.len {
                if j != found { next.push(sb.hidden_hashes[j]); }
                j += 1;
            }
            sb.hidden_hashes = next;
        }
        if idx < 62 { sb.hidden_mask = sb.hidden_mask & (~(1 << idx)); }
        sb.active = -1;
        sb.pinned = -1;
    } else {
        var vis_cnt: i64 = 0;
        var j: i64 = 0;
        while j < segments.len {
            if !is_hidden(sb, segments[j].id, j) { vis_cnt += 1; }
            j += 1;
        }
        if vis_cnt > 1 {
            if sb.hidden_hashes.len < 32 { sb.hidden_hashes.push(h); }
            if idx < 62 { sb.hidden_mask = sb.hidden_mask | (1 << idx); }
            if sb.pinned == idx { sb.pinned = -1; }
            sb.active = -1;
        }
    }
}

// Max-normalized shares (safe for f64::MAX without overflow).
fn normalized_shares(values: const f64[:]) -> f64[>..] {
    var out: f64[>..] = [];
    var scale: f64 = 0.0;
    var i: i64 = 0;
    while i < values.len {
        if is_finite(values[i]) && values[i] > scale { scale = values[i]; }
        i += 1;
    }
    if scale <= 0.0 {
        var z: i64 = 0;
        while z < values.len {
            out.push(0.0);
            z += 1;
        }
        return out;
    }
    var total: f64 = 0.0;
    var ti: i64 = 0;
    while ti < values.len {
        let v: f64 = if is_finite(values[ti]) && values[ti] > 0.0 { values[ti] } else { 0.0 };
        total += v / scale;
        ti += 1;
    }
    var oi: i64 = 0;
    while oi < values.len {
        let v: f64 = if is_finite(values[oi]) && values[oi] > 0.0 { values[oi] } else { 0.0 };
        out.push(if total > 0.0 { (v / scale) / total } else { 0.0 });
        oi += 1;
    }
    out
}

fn expanded_shares(base: const f64[:], active: i64, minimum: f32) -> f64[>..] {
    var out: f64[>..] = [];
    var i: i64 = 0;
    while i < base.len {
        out.push(base[i]);
        i += 1;
    }
    if active < 0 || active >= base.len { return out; }
    let b = base[active];
    if b <= 0.0 || b >= 1.0 { return out; }
    let min_f: f64 = if is_finite(minimum) { minimum } else { 0.0 };
    var target = max(b + 0.045, min_f);
    if target > 0.98 { target = 0.98; }
    if target < b { target = b; }
    let scale = (1.0 - target) / (1.0 - b);
    var k: i64 = 0;
    while k < base.len {
        if k == active { out[k] = target; } else { out[k] = base[k] * scale; }
        k += 1;
    }
    out
}

// Multi-row callout packer matching Rust `split_bar.rs::pack_labels` (LTR + RTL clamping passes).
fn pack_labels(centers: const f32[:], widths: const f32[:], width_in: f32, gap: f32) -> f32[>..], f32[>..] {
    let n = centers.len;
    let width = max(1.0, width_in);
    var out_x: f32[>..] = [];
    var out_y: f32[>..] = [];
    out_x.resize(n, 0.0);
    out_y.resize(n, 0.0);

    var start: i64 = 0;
    var row: i64 = 0;
    while start < n {
        var end = start;
        var used: f32 = 0.0;
        while end < n {
            let nxt = min(widths[end], width);
            if end > start && used + gap + nxt > width { break; }
            used += nxt + (if end > start { gap } else { 0.0 });
            end += 1;
        }
        var prev_end = -gap;
        var i = start;
        while i < end {
            let lw = min(widths[i], width);
            let x = max(prev_end + gap, centers[i] - lw * 0.5);
            out_x[i] = x;
            out_y[i] = (row) * 24.0;
            prev_end = x + lw;
            i += 1;
        }
        var next_start = width + gap;
        var ri = end - 1;
        while ri >= start {
            let lw = min(widths[ri], width);
            out_x[ri] = max(0.0, min(next_start - gap - lw, out_x[ri]));
            next_start = out_x[ri];
            ri -= 1;
        }
        start = end;
        row += 1;
    }
    return out_x, out_y;
}

fn add_var_rounded_rect(pb: kui_ui::PathBuilder&, x: f32, y: f32, w: f32, h: f32, tl_in: f32, tr_in: f32, br_in: f32, bl_in: f32) {
    let max_r = min(w * 0.5, h * 0.5);
    let tl = min(max_r, max(0.0, tl_in));
    let tr = min(max_r, max(0.0, tr_in));
    let br = min(max_r, max(0.0, br_in));
    let bl = min(max_r, max(0.0, bl_in));
    let k: f32 = 0.55228475;
    pb.move_to(kui_ui::point(x + tl, y));
    pb.line_to(kui_ui::point(x + w - tr, y));
    if tr > 0.01 {
        pb.cubic_to(
            kui_ui::point(x + w - tr * (1.0 - k), y),
            kui_ui::point(x + w, y + tr * (1.0 - k)),
            kui_ui::point(x + w, y + tr),
        );
    }
    pb.line_to(kui_ui::point(x + w, y + h - br));
    if br > 0.01 {
        pb.cubic_to(
            kui_ui::point(x + w, y + h - br * (1.0 - k)),
            kui_ui::point(x + w - br * (1.0 - k), y + h),
            kui_ui::point(x + w - br, y + h),
        );
    }
    pb.line_to(kui_ui::point(x + bl, y + h));
    if bl > 0.01 {
        pb.cubic_to(
            kui_ui::point(x + bl * (1.0 - k), y + h),
            kui_ui::point(x, y + h - bl * (1.0 - k)),
            kui_ui::point(x, y + h - bl),
        );
    }
    pb.line_to(kui_ui::point(x, y + tl));
    if tl > 0.01 {
        pb.cubic_to(
            kui_ui::point(x, y + tl * (1.0 - k)),
            kui_ui::point(x + tl * (1.0 - k), y),
            kui_ui::point(x + tl, y),
        );
    }
    pb.close();
}

fn format_thousands(v: f64) -> u8[>..] {
    var out: u8[>..] = [];
    let rounded = round(max(0.0, if is_finite(v) { v } else { 0.0 })) as i64;
    let digits = str(rounded);
    var i: i64 = 0;
    while i < digits.len {
        if i > 0 && ((digits.len - i) % 3) == 0 { out.push(','); }
        out.push(digits[i]);
        i += 1;
    }
    out
}

fn format_pct1(share: f64) -> u8[>..] {
    let d10 = round(max(0.0, share) * 1000.0) as i64;
    str(d10 / 10, ".", d10 % 10, "%")
}

fn intersects_viewport(b: kui_ui::Bounds, vp_w: f32, vp_h: f32) -> bool {
    b.size.width > 0.0
        && b.size.height > 0.0
        && b.origin.x < vp_w
        && b.origin.y < vp_h
        && b.origin.x + b.size.width > 0.0
        && b.origin.y + b.size.height > 0.0
}

fn render_split_bar_body(
    sb: SplitBar&,
    ui: kui_ui::Ui&,
    segments: const SplitSegment[:],
    pad_est: f32,
) -> kui_ui::El {
    let p = kui::paint_get();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let base = kui_ui::eid_hash(sb.id_str);
    let bar_id = kui_ui::eid_child(base, "bar");
    let lane_id = kui_ui::eid_child(base, "lane");
    let edge_base = kui_ui::eid_child(base, "edge");
    let edge2_base = kui_ui::eid_child(base, "edge2");
    let cnt_in_base = kui_ui::eid_child(base, "cnt-in");
    let cnt_out_base = kui_ui::eid_child(base, "cnt-out");
    let cnt_leg_base = kui_ui::eid_child(base, "cnt-leg");

    let n = segments.len;
    var li_t: i64 = 0;
    while li_t < n {
        let lid = kui_ui::eid_index(kui_ui::eid_child(base, "seg"), li_t);
        let key_act = ui.is_focused(lid)
            && (ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space") || ui.key_pressed_named(" "));
        if ui.was_clicked(lid) || (key_act && !ui.was_clicked_keyboard(lid)) {
            toggle_hidden_idx(sb, segments, li_t);
        }
        li_t += 1;
    }

    // Visible values, total, and max-normalized shares
    var vis_vals: f64[>..] = [];
    var total: f64 = 0.0;
    var vis_indices: i64[>..] = [];
    var vi: i64 = 0;
    while vi < n {
        if !is_hidden(sb, segments[vi].id, vi) {
            let v: f64 = if is_finite(segments[vi].value) && segments[vi].value > 0.0 { segments[vi].value } else { 0.0 };
            vis_vals.push(v);
            total += v;
            if v > 0.0 { vis_indices.push(vi); }
        } else {
            vis_vals.push(0.0);
        }
        vi += 1;
    }
    let shares = normalized_shares(vis_vals);

    // Responsive bar width (fills container, zero overflow on 320px/390px)
    let bb = ui.bounds_of(bar_id);
    let has_bounds = bb.size.width > 10.0;
    let fallback_w = min(720.0 - pad_est * 2.0, max(160.0, ui.viewport_w - pad_est * 2.0 - 2.0));
    let bar_w: f32 = if has_bounds { min(fallback_w, bb.size.width) } else { fallback_w };
    let bar_h: f32 = 44.0;

    // Bar keyboard navigation (Right/Down, Left/Up, Home, End, Escape, Return/Space toggles active off)
    if ui.is_focused(bar_id) && vis_indices.len > 0 {
        var cur_pos: i64 = -1;
        var vp_i: i64 = 0;
        while vp_i < vis_indices.len {
            if vis_indices[vp_i] == sb.active { cur_pos = vp_i; break; }
            vp_i += 1;
        }
        if ui.key_pressed_named("Right") || ui.key_pressed_named("ArrowRight") || ui.key_pressed_named("Down") || ui.key_pressed_named("ArrowDown") {
            let nxt = if cur_pos < 0 { 0 } else { (cur_pos + 1) % vis_indices.len };
            sb.active = vis_indices[nxt];
            sb.key_cursor = true;
        } else if ui.key_pressed_named("Left") || ui.key_pressed_named("ArrowLeft") || ui.key_pressed_named("Up") || ui.key_pressed_named("ArrowUp") {
            let nxt = if cur_pos < 0 { vis_indices.len - 1 } else { (cur_pos + vis_indices.len - 1) % vis_indices.len };
            sb.active = vis_indices[nxt];
            sb.key_cursor = true;
        } else if ui.key_pressed_named("Home") {
            sb.active = vis_indices[0];
            sb.key_cursor = true;
        } else if ui.key_pressed_named("End") {
            sb.active = vis_indices[vis_indices.len - 1];
            sb.key_cursor = true;
        } else if ui.key_pressed_named("Escape") {
            sb.active = -1;
            sb.pinned = -1;
            sb.key_cursor = false;
        } else if ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space") || ui.key_pressed_named(" ") {
            if sb.active >= 0 && sb.active < n {
                toggle_hidden_idx(sb, segments, sb.active);
                sb.key_cursor = false;
            }
        }
    }

    // Hover/click hit test on the 44px bar
    var hover_bar: i64 = -1;
    if has_bounds && (ui.is_hovered(bar_id) || ui.was_clicked(bar_id)) {
        let lx = ui.mouse_pos.x - bb.origin.x;
        let ly = ui.mouse_pos.y - bb.origin.y;
        if lx >= 0.0 && lx <= bb.size.width && ly >= 0.0 && ly <= bar_h {
            let frac = kui_ui::clamp01(lx / bb.size.width) as f64;
            var acc: f64 = 0.0;
            var hi: i64 = 0;
            while hi < n {
                if shares[hi] > 0.0 {
                    let nxt = acc + shares[hi];
                    if frac >= acc && frac <= nxt {
                        hover_bar = hi;
                        if ui.was_clicked(bar_id) {
                            sb.active = hi;
                            sb.pinned = hi;
                            sb.key_cursor = false;
                        } else if ui.has_mouse_move() {
                            sb.key_cursor = false;
                        }
                        break;
                    }
                    acc = nxt;
                }
                hi += 1;
            }
        }
    } else if !ui.is_hovered(bar_id) && !sb.key_cursor && sb.pinned < 0 {
        sb.active = -1;
    }

    if sb.pinned >= n || (sb.pinned >= 0 && shares[sb.pinned] <= 0.0) { sb.pinned = -1; }
    if sb.active >= n || (sb.active >= 0 && shares[sb.active] <= 0.0) { sb.active = -1; }
    let active_idx = if hover_bar >= 0 { hover_bar } else if sb.active >= 0 { sb.active } else { sb.pinned };

    if active_idx >= 0 && active_idx < n {
        sb.has_inspect = true;
        sb.last_inspect = SplitInspect {
            id: segments[active_idx].id,
            value: segments[active_idx].value,
            share: shares[active_idx],
        };
    }

    // Dynamic hover expansion minimum share: (measure(label,12) + measure(pct,12) + 59) / width
    var hover_min: f32 = 0.0;
    if active_idx >= 0 && active_idx < n {
        let pct_str = format_pct1(shares[active_idx]);
        let lw = kui_ui::measure_text_width(segments[active_idx].label, 12.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Regular);
        let pw = kui_ui::measure_text_width(pct_str, 12.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Medium);
        hover_min = (lw + pw + 59.0) / max(1.0, bar_w);
    }
    let targets = expanded_shares(shares, active_idx, hover_min);

    // Check first_layout for snapping slides cleanly
    var first_layout = false;
    var moving = false;
    {
        let lst .= ui.state_of(lane_id);
        if !lst.initialized {
            lst.initialized = true;
            first_layout = true;
            lst.primary_slide.reset(0.0);
        } else if !lst.bool_val && has_bounds {
            lst.bool_val = true;
            first_layout = true;
        }
    }

    // Animate segment left/right slides (0.4s)
    var lefts: f32[>..] = [];
    var rights: f32[>..] = [];
    var cur_l: f32 = 0.0;
    var first_vis: i64 = -1;
    var last_vis: i64 = -1;
    var ei: i64 = 0;
    while ei < n {
        let r_end = min(1.0, cur_l + (targets[ei] as f32));
        let key_h = kui_ui::eid_hash(segments[ei].id);
        let eid_e = kui_ui::eid_index(edge_base, key_h as i64);
        var sl_l = cur_l;
        var sl_r = r_end;
        {
            let est .= ui.state_of(eid_e);
            if !est.initialized {
                est.initialized = true;
                est.primary_slide.reset(cur_l);
                est.secondary_slide.reset(r_end);
            } else if first_layout {
                est.primary_slide.reset(cur_l);
                est.secondary_slide.reset(r_end);
            } else {
                est.primary_slide.duration(cur_l, 0.40, rm);
                est.secondary_slide.duration(r_end, 0.40, rm);
            }
            let lv, lm = est.primary_slide.value(rm);
            let rv, rmv = est.secondary_slide.value(rm);
            sl_l = kui_ui::clamp01(lv);
            sl_r = max(sl_l, kui_ui::clamp01(rv));
            if lm || rmv { moving = true; }
        }
        lefts.push(sl_l);
        rights.push(sl_r);
        if sl_r > sl_l + 0.0001 {
            if first_vis < 0 { first_vis = ei; }
            last_vis = ei;
        }
        cur_l = r_end;
        ei += 1;
    }

    // Identify narrow segments needing outside leader callouts using measured text widths
    var name_ws: f32[>..] = [];
    var pct_ws: f32[>..] = [];
    var out_indices: i64[>..] = [];
    var out_centers: f32[>..] = [];
    var sum_named: f32 = 0.0;
    var mi: i64 = 0;
    while mi < n {
        let nw = kui_ui::measure_text_width(segments[mi].label, 12.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Regular);
        let pw = kui_ui::measure_text_width(format_pct1(shares[mi]), 12.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Medium);
        name_ws.push(nw);
        pct_ws.push(pw);
        let avail = (rights[mi] - lefts[mi]) * bar_w - 2.0;
        if avail < pw + 24.0 && shares[mi] > 0.0 {
            out_indices.push(mi);
            out_centers.push((lefts[mi] + rights[mi]) * 0.5 * bar_w);
            sum_named += nw + pw + 4.0;
        }
        mi += 1;
    }
    let names_fit = (sum_named + (max(0, out_indices.len - 1)) * 12.0) <= bar_w;
    var out_widths: f32[>..] = [];
    var ow_i: i64 = 0;
    while ow_i < out_indices.len {
        let idx = out_indices[ow_i];
        out_widths.push(if names_fit { name_ws[idx] + 4.0 + pct_ws[idx] } else { pct_ws[idx] });
        ow_i += 1;
    }
    let packed_x, packed_y = pack_labels(out_centers, out_widths, bar_w, 12.0);

    var max_row_y: f32 = 0.0;
    var py_i: i64 = 0;
    while py_i < packed_y.len {
        if packed_y[py_i] > max_row_y { max_row_y = packed_y[py_i]; }
        py_i += 1;
    }
    let target_lane_h: f32 = if out_indices.len > 0 { 40.0 + max_row_y } else { 0.0 };
    var lane_h: f32 = target_lane_h;
    {
        let lst .= ui.state_of(lane_id);
        if first_layout { lst.primary_slide.reset(target_lane_h); }
        else { lst.primary_slide.duration(target_lane_h, 0.40, rm); }
        let lv, lm = lst.primary_slide.value(rm);
        lane_h = max(0.0, lv);
        if lm { moving = true; }
    }
    let total_h = bar_h + lane_h;

    // Animate per-segment outside / label_x / label_y / name / outside_name slides
    var seg_out_p: f32[>..] = [];
    var seg_lx: f32[>..] = [];
    var seg_ly: f32[>..] = [];
    var seg_name_p: f32[>..] = [];
    var seg_out_name_p: f32[>..] = [];
    var si_a: i64 = 0;
    while si_a < n {
        let avail = (rights[si_a] - lefts[si_a]) * bar_w - 2.0;
        let is_out = avail < pct_ws[si_a] + 24.0 && shares[si_a] > 0.0;
        let show_in_name = avail >= name_ws[si_a] + pct_ws[si_a] + 30.0;
        var tx: f32 = 0.0;
        var ty: f32 = 0.0;
        var oi: i64 = 0;
        while oi < out_indices.len {
            if out_indices[oi] == si_a {
                tx = packed_x[oi];
                ty = packed_y[oi];
                break;
            }
            oi += 1;
        }
        let key_h = kui_ui::eid_hash(segments[si_a].id);
        let eid2 = kui_ui::eid_index(edge2_base, key_h as i64);
        var op_v: f32 = if is_out { 1.0 } else { 0.0 };
        var lx_v: f32 = tx;
        var ly_v: f32 = ty;
        var nm_v: f32 = if show_in_name { 1.0 } else { 0.0 };
        var on_v: f32 = if names_fit { 1.0 } else { 0.0 };
        {
            let st2 .= ui.state_of(eid2);
            if !st2.initialized || first_layout {
                st2.initialized = true;
                st2.primary_slide.reset(tx);
                st2.secondary_slide.reset(ty);
                st2.hover_slide.reset(op_v);
                st2.press_slide.reset(nm_v);
                st2.bg_hover_slide.reset(on_v);
            } else {
                st2.primary_slide.duration(tx, 0.40, rm);
                st2.secondary_slide.duration(ty, 0.40, rm);
                st2.hover_slide.duration(op_v, 0.40, rm);
                st2.press_slide.duration(nm_v, 0.40, rm);
                st2.bg_hover_slide.duration(on_v, 0.40, rm);
            }
            let x1, xm = st2.primary_slide.value(rm);
            let y1, ym = st2.secondary_slide.value(rm);
            let o1, om = st2.hover_slide.value(rm);
            let n1, nm = st2.press_slide.value(rm);
            let on1, onm = st2.bg_hover_slide.value(rm);
            lx_v = x1;
            ly_v = y1;
            op_v = kui_ui::clamp01(o1);
            nm_v = kui_ui::clamp01(n1);
            on_v = kui_ui::clamp01(on1);
            if xm || ym || om || nm || onm { moving = true; }
        }
        seg_out_p.push(op_v);
        seg_lx.push(lx_v);
        seg_ly.push(ly_v);
        seg_name_p.push(nm_v);
        seg_out_name_p.push(on_v);
        si_a += 1;
    }

    let on_screen = sb.visible && (!has_bounds || intersects_viewport(bb, ui.viewport_w, ui.viewport_h));
    if moving && on_screen {
        ui.request_animation_frame();
    }

    // Paint GPU vector bar with OkLab washes, exact outer=12 / inner=4 corner radii, 3px color caps, and cubic S-curve leaders
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let leader_col = p.ink.opacity(0.19);

    pb.reset();
    pb.add_rounded_rect(0.0, 0.0, bar_w, bar_h, 12.0, 12.0);
    pb.fill_into(dl, p.stage);

    var pi_d: i64 = 0;
    while pi_d < n {
        let pw = max(0.0, (rights[pi_d] - lefts[pi_d]) * bar_w - 2.0);
        if pw >= 0.5 {
            let x0 = lefts[pi_d] * bar_w;
            let dim: f32 = if active_idx < 0 || active_idx == pi_d { 1.0 } else { 0.50 };
            let mix_t: f64 = if active_idx == pi_d { 0.62 } else { 0.42 };
            let fill_c = kui::oklab_mix(p.panel, segments[pi_d].color, mix_t).opacity(dim);
            let r_l: f32 = if pi_d == first_vis { 12.0 } else { 4.0 };
            let r_r: f32 = if pi_d == last_vis { 12.0 } else { 4.0 };
            pb.reset();
            add_var_rounded_rect(pb, x0, 0.0, pw, bar_h, r_l, r_r, r_r, r_l);
            pb.fill_into(dl, fill_c);

            // 3px vibrant edge cap on right boundary
            if pi_d != last_vis && pw > 4.0 {
                pb.reset();
                add_var_rounded_rect(pb, x0 + pw - 3.0, 0.0, 3.0, bar_h, 0.0, r_r, r_r, 0.0);
                pb.fill_into(dl, segments[pi_d].color.opacity(dim));
            }
        }
        pi_d += 1;
    }

    // Exact cubic S-curve leaders: (center, 44) -> (center, 54+ly) (end, 50+ly) -> (end, 59+ly)
    var li_o: i64 = 0;
    while li_o < n {
        let op_v = seg_out_p[li_o];
        if op_v > 0.02 && shares[li_o] > 0.0 {
            let ctr = (lefts[li_o] + rights[li_o]) * 0.5 * bar_w;
            let lbl_w = (name_ws[li_o] + 4.0) * seg_out_name_p[li_o] + pct_ws[li_o];
            let end_x = seg_lx[li_o] + lbl_w * 0.5;
            let ly = seg_ly[li_o];
            let dim: f32 = if active_idx < 0 || active_idx == li_o { 1.0 } else { 0.40 };
            pb.reset();
            pb.move_to(kui_ui::point(ctr, bar_h));
            pb.cubic_to(
                kui_ui::point(ctr, 54.0 + ly),
                kui_ui::point(end_x, 50.0 + ly),
                kui_ui::point(end_x, 59.0 + ly),
            );
            pb.stroke_into(dl, 1.0, leader_col.opacity(dim * op_v), false);
        }
        li_o += 1;
    }

    let bar_aria: u8[>..] = if is_zh {
        str(sb.title, "。使用方向键检查分段，按 Enter 隐藏当前分段")
    } else {
        str(sb.title, ". Use arrow keys to inspect segments, Enter to hide active segment")
    };

    var graph = kui_ui::div(ui)
        .id_u64(bar_id)
        .role(kgpui::Role.Group)
        .aria_label(bar_aria)
        .tab_index(0)
        .focus_ring(p.focus)
        .relative()
        .w_full()
        .h(total_h)
        .cursor_pointer()
        .child(kui_ui::canvas_el(ui, bar_w, total_h, dl.vertices).absolute().left(0.0).top(0.0));

    // Inside labels with embedded AnimatedCounter
    var ii: i64 = 0;
    while ii < n {
        let pw = max(0.0, (rights[ii] - lefts[ii]) * bar_w - 2.0);
        let inside_a = 1.0 - seg_out_p[ii];
        if inside_a > 0.02 && pw >= 20.0 && shares[ii] > 0.0 {
            let x0 = lefts[ii] * bar_w;
            let dim: f32 = if active_idx < 0 || active_idx == ii { 1.0 } else { 0.50 };
            var in_cnt = kui_animated_counter::new("sb-in", shares[ii] * 100.0)
                .with_decimals(1)
                .with_suffix("%")
                .with_size(12.0)
                .with_wheel_style(1.2, 0.16, kui_ui::FontWeight.Medium)
                .with_accessibility(false);
            in_cnt.set_visible(sb.visible);
            let in_cnt_el = kui_animated_counter::render_u64(in_cnt, ui, kui_ui::eid_index(cnt_in_base, ii));

            var inner = kui_ui::div(ui)
                .absolute()
                .left(x0 + 8.0)
                .top(0.0)
                .w(max(12.0, pw - 16.0))
                .h(bar_h)
                .opacity(dim * inside_a)
                .overflow_hidden()
                .flex_row()
                .items_center()
                .gap(5.0);
            if seg_name_p[ii] > 0.05 {
                inner = inner.child(
                    kui_ui::text_el(ui, segments[ii].label)
                        .opacity(seg_name_p[ii])
                        .text_size(12.0)
                        .text_color(p.ink)
                        .whitespace_nowrap(),
                );
            }
            inner = inner.child(in_cnt_el);
            graph = graph.child(inner);
        }
        ii += 1;
    }

    // Outside callout labels below narrow segments with embedded AnimatedCounter
    var oi_d: i64 = 0;
    while oi_d < n {
        let op_v = seg_out_p[oi_d];
        if op_v > 0.02 && shares[oi_d] > 0.0 {
            let dim: f32 = if active_idx < 0 || active_idx == oi_d { 1.0 } else { 0.50 };
            let lbl_w = (name_ws[oi_d] + 4.0) * seg_out_name_p[oi_d] + pct_ws[oi_d];
            var out_cnt = kui_animated_counter::new("sb-out", shares[oi_d] * 100.0)
                .with_decimals(1)
                .with_suffix("%")
                .with_size(12.0)
                .with_wheel_style(1.2, 0.16, kui_ui::FontWeight.Medium)
                .with_accessibility(false);
            out_cnt.set_visible(sb.visible);
            let out_cnt_el = kui_animated_counter::render_u64(out_cnt, ui, kui_ui::eid_index(cnt_out_base, oi_d));

            var callout = kui_ui::div(ui)
                .absolute()
                .left(max(0.0, min(max(0.0, bar_w - lbl_w), seg_lx[oi_d])))
                .top(62.0 + seg_ly[oi_d])
                .opacity(dim * op_v)
                .flex_row()
                .items_center()
                .gap(4.0);
            if seg_out_name_p[oi_d] > 0.05 {
                callout = callout.child(
                    kui_ui::text_el(ui, segments[oi_d].label)
                        .opacity(seg_out_name_p[oi_d])
                        .text_size(12.0)
                        .text_color(p.secondary)
                        .whitespace_nowrap(),
                );
            }
            callout = callout.child(out_cnt_el);
            graph = graph.child(callout);
        }
        oi_d += 1;
    }

    // Readout on header right with embedded AnimatedCounters (18px Medium / 14px Regular, non-mono)
    var readout = kui_ui::div(ui).flex_none().flex_row().flex_wrap().items_end().gap(7.0);
    if active_idx >= 0 && active_idx < n {
        let seg = segments[active_idx];
        var pct_c = kui_animated_counter::new("sb-ro-pct", shares[active_idx] * 100.0)
            .with_decimals(1)
            .with_suffix("%")
            .with_size(18.0)
            .with_wheel_style(1.15, 0.16, kui_ui::FontWeight.Medium)
            .with_accessibility(false);
        pct_c.set_visible(sb.visible);
        var val_c = kui_animated_counter::new("sb-ro-val", seg.value)
            .with_decimals(0)
            .with_size(14.0)
            .with_wheel_style(1.2, 0.16, kui_ui::FontWeight.Regular)
            .with_accessibility(false);
        val_c.set_visible(sb.visible);
        readout = readout
            .child(kui_ui::div(ui).size(8.0).mb(4.0).rounded(2.0).bg(seg.color).flex_none())
            .child(kui_ui::text_el(ui, seg.label).text_size(14.0).text_color(p.secondary).whitespace_nowrap())
            .child(kui_animated_counter::render_u64(pct_c, ui, kui_ui::eid_child(base, "ro-pct")))
            .child(kui_animated_counter::render_u64(val_c, ui, kui_ui::eid_child(base, "ro-val")))
            .child(kui_ui::text_el(ui, sb.unit).text_size(14.0).text_color(p.faint).whitespace_nowrap());
    } else {
        let tot_lbl = if sb.total_label.len > 0 { sb.total_label } else { kui::tr(ui, "Total", "总计") };
        var tot_c = kui_animated_counter::new("sb-ro-tot", total)
            .with_decimals(0)
            .with_size(18.0)
            .with_wheel_style(1.15, 0.16, kui_ui::FontWeight.Medium)
            .with_accessibility(false);
        tot_c.set_visible(sb.visible);
        readout = readout
            .child(kui_ui::text_el(ui, tot_lbl).text_size(14.0).text_color(p.faint).whitespace_nowrap())
            .child(kui_animated_counter::render_u64(tot_c, ui, kui_ui::eid_child(base, "ro-tot")))
            .child(kui_ui::text_el(ui, sb.unit).text_size(14.0).text_color(p.faint).whitespace_nowrap());
    }

    // Interactive toggleable legend row
    var legend = kui_ui::div(ui).w_full().flex_row().flex_wrap().gap_x(4.0).gap_y(2.0);
    var leg_i: i64 = 0;
    while leg_i < n {
        let lid = kui_ui::eid_index(kui_ui::eid_child(base, "seg"), leg_i);
        let off = is_hidden(sb, segments[leg_i].id, leg_i);
        let is_hi = active_idx == leg_i;
        let sw_col = kui::oklab_mix(p.panel, segments[leg_i].color, 0.42);
        var sw = kui_ui::div(ui).relative().size(12.0).rounded(3.0).flex_none();
        if off {
            sw = sw.border(1.5).border_color(leader_col);
        } else {
            sw = sw.bg(sw_col).overflow_hidden().child(
                kui_ui::div(ui).absolute().right(0.0).top(0.0).bottom(0.0).w(3.0).bg(segments[leg_i].color),
            );
        }
        let leg_aria: u8[>..] = if off {
            str(segments[leg_i].label, ", ", kui::tr(ui, "hidden", "已隐藏"))
        } else {
            str(segments[leg_i].label, ", ", format_pct1(shares[leg_i]))
        };

        var leg_btn = kui_ui::div(ui)
            .id_u64(lid)
            .role(kgpui::Role.Button)
            .aria_label(leg_aria)
            .aria_toggled(if !off { kgpui::Toggled.True } else { kgpui::Toggled.False })
            .tab_index(0)
            .focus_ring(p.focus)
            .flex_none()
            .h(32.0)
            .pl(8.0)
            .pr(10.0)
            .rounded(10.0)
            .bg(if is_hi { p.stage } else { kgpui::transparent_black() })
            .hover_bg(p.stage)
            .flex_row()
            .items_center()
            .gap(8.0)
            .cursor_pointer()
            .child(sw)
            .child(
                kui_ui::text_el(ui, segments[leg_i].label)
                    .text_size(14.0)
                    .line_height(20.0)
                    .text_color(if off { p.faint } else { p.secondary })
                    .whitespace_nowrap(),
            );
        if off {
            leg_btn = leg_btn.child(
                kui_ui::text_el(ui, kui::tr(ui, "Off", "已隐藏"))
                    .text_size(14.0)
                    .line_height(20.0)
                    .text_color(p.faint)
                    .whitespace_nowrap(),
            );
        } else {
            var leg_cnt = kui_animated_counter::new("sb-leg", shares[leg_i] * 100.0)
                .with_decimals(1)
                .with_suffix("%")
                .with_size(14.0)
                .with_wheel_style(1.4, 0.16, kui_ui::FontWeight.Regular)
                .with_accessibility(false);
            leg_cnt.set_visible(sb.visible);
            leg_btn = leg_btn.child(kui_animated_counter::render_u64(leg_cnt, ui, kui_ui::eid_index(cnt_leg_base, leg_i)));
        }
        legend = legend.child(leg_btn);
        leg_i += 1;
    }

    var heading = kui_ui::div(ui)
        .flex_1()
        .min_w(0.0)
        .flex_col()
        .gap(2.0)
        .child(
            kui_ui::text_el(ui, sb.title)
                .text_size(15.0)
                .line_height(20.0)
                .font_semibold()
                .text_color(p.ink)
                .truncate(),
        );
    if sb.description.len > 0 {
        heading = heading.child(
            kui_ui::text_el(ui, sb.description)
                .text_size(14.0)
                .line_height(19.6)
                .text_color(p.secondary)
                .truncate(),
        );
    }

    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .gap(12.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .flex_wrap()
                .items_end()
                .justify_between()
                .gap(12.0)
                .child(heading)
                .child(readout),
        )
        .child(graph)
        .child(legend)
}

// Pure reusable card-less SplitBar matching Rust `SplitBar`.
fn render_split_bar_pure(sb: SplitBar&, ui: kui_ui::Ui&, segments: const SplitSegment[:]) -> kui_ui::El {
    render_split_bar_body(sb, ui, segments, 0.0)
}

// Backward-compatible wrapper (renders card-less if `period_labels` is empty).
fn render_split_bar(
    sb: SplitBar&,
    ui: kui_ui::Ui&,
    segments: const SplitSegment[:],
    period_labels: const (const u8[:])[:],
) -> kui_ui::El {
    if period_labels.len == 0 {
        return render_split_bar_body(sb, ui, segments, 0.0);
    }
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let base = kui_ui::eid_hash(sb.id_str);
    var pi: i64 = 0;
    while pi < period_labels.len {
        let pid = kui_ui::eid_index(kui_ui::eid_child(base, "per"), pi);
        let key_act = ui.is_focused(pid)
            && (ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space") || ui.key_pressed_named(" "));
        if ui.was_clicked(pid) || (key_act && !ui.was_clicked_keyboard(pid)) {
            sb.period = pi;
            sb.pinned = -1;
            sb.active = -1;
        }
        pi += 1;
    }

    let card_pad: f32 = if ui.viewport_w < 420.0 { 16.0 } else { 24.0 };
    var per_bar = kui_ui::div(ui)
        .role(kgpui::Role.RadioGroup)
        .flex_none()
        .p(3.0)
        .rounded(rad)
        .bg(p.tray)
        .border_1()
        .border_color(p.line)
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(2.0);
    var p_i: i64 = 0;
    while p_i < period_labels.len {
        let pid = kui_ui::eid_index(kui_ui::eid_child(base, "per"), p_i);
        let sel = sb.period == p_i;
        per_bar = per_bar.child(
            kui_ui::div(ui)
                .id_u64(pid)
                .role(kgpui::Role.RadioButton)
                .aria_label(period_labels[p_i])
                .checked(sel)
                .tab_index(0)
                .focus_ring(p.focus)
                .flex_none()
                .h(26.0)
                .px_pad(10.0)
                .rounded(max(4.0, rad - 2.0))
                .bg(if sel { p.panel } else { kgpui::transparent_black() })
                .hover_bg(if sel { p.panel } else { p.hover })
                .flex_row()
                .items_center()
                .justify_center()
                .cursor_pointer()
                .child(
                    kui_ui::text_el(ui, period_labels[p_i])
                        .text_size(12.5)
                        .font_medium()
                        .text_color(if sel { p.ink } else { p.secondary })
                        .whitespace_nowrap(),
                ),
        );
        p_i += 1;
    }

    let body = render_split_bar_body(sb, ui, segments, card_pad);
    kui_ui::div(ui)
        .w_full()
        .max_w(720.0)
        .p(card_pad)
        .rounded(rad)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(24.0)
        .child(per_bar)
        .child(body)
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("demo:split-bar");
    let base = kui_ui::eid_hash("split-bar-demo");
    var period: i64 = 0;
    var hidden_mask: i64 = 0;
    var pinned: i64 = -1;
    var active: i64 = -1;
    var key_cur = false;
    {
        let r .= ui.state_of(sid);
        if r.initialized {
            period = max(0, min(2, r.int_val & 3));
            hidden_mask = (r.int_val >> 2) & 63;
            pinned = ((r.int_val >> 8) & 15) - 1;
            active = ((r.int_val >> 12) & 15) - 1;
            key_cur = r.bool_val;
        }
    }

    // Handle period clicks BEFORE constructing segments (fixes 1-frame stale render bug).
    var pi: i64 = 0;
    while pi < 3 {
        let pid = kui_ui::eid_index(kui_ui::eid_child(base, "per"), pi);
        let key_act = ui.is_focused(pid)
            && (ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space") || ui.key_pressed_named(" "));
        if ui.was_clicked(pid) || (key_act && !ui.was_clicked_keyboard(pid)) {
            if period != pi {
                period = pi;
                pinned = -1;
                active = -1;
                key_cur = false;
            }
        }
        pi += 1;
    }

    let v0: f64[6] = [41300.0, 24600.0, 19000.0, 9800.0, 3100.0, 1500.0];
    let v1: f64[6] = [168400.0, 88900.0, 97300.0, 51200.0, 9700.0, 5600.0];
    let v2: f64[6] = [462900.0, 301400.0, 234800.0, 93700.0, 38200.0, 13130.0];
    let ids: (const u8[:])[6] = ["organic", "direct", "paid", "social", "referral", "other"];
    let labels: (const u8[:])[6] = [
        kui::tr(ui, "Organic search", "自然搜索"),
        kui::tr(ui, "Direct", "直接访问"),
        kui::tr(ui, "Paid search", "付费搜索"),
        kui::tr(ui, "Social", "社交"),
        kui::tr(ui, "Referral", "引荐"),
        kui::tr(ui, "Other", "其他"),
    ];
    let hexes: u32[6] = [0x55adff, 0x9c37be, 0xe66e00, 0x00a861, 0x8c8c8c, 0x484848];

    var segs: SplitSegment[>..] = [];
    var i: i64 = 0;
    while i < 6 {
        let val = if period == 1 { v1[i] } else if period == 2 { v2[i] } else { v0[i] };
        segs.push(segment_new(ids[i], labels[i], val, kui_ui::rgb(hexes[i])));
        i += 1;
    }

    let periods: (const u8[:])[3] = [
        kui::tr(ui, "7 days", "7 天"),
        kui::tr(ui, "30 days", "30 天"),
        kui::tr(ui, "90 days", "90 天"),
    ];
    var sb = new(
        "split-bar-demo",
        kui::tr(ui, "Traffic by source", "流量来源"),
        kui::tr(ui, "Sessions on northwind.shop", "northwind.shop 的访问会话"),
        kui::tr(ui, "sessions", "次会话"),
    );
    sb.period = period;
    sb.hidden_mask = hidden_mask;
    sb.pinned = pinned;
    sb.active = active;
    sb.key_cursor = key_cur;

    let el = render_split_bar(sb, ui, segs, periods);
    {
        let r .= ui.state_of(sid);
        r.initialized = true;
        r.bool_val = sb.key_cursor;
        r.int_val = (sb.period & 3) | ((sb.hidden_mask & 63) << 2) | (((sb.pinned + 1) & 15) << 8) | (((sb.active + 1) & 15) << 12);
    }
    el
}
