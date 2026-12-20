// FunnelChart — Conversion funnel with quintic-eased vector ribbon, arbitrary segments, vertical mobile layout, animated flow particles, and stage inspection.
// Source-to-source pure-K port of KUI registry/src/components/funnel_chart.rs & extra_story/charts.rs.

namespace kui_funnel_chart;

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

let SERIES_HEX: u32[4] = [0x55adff, 0x9c37be, 0xe66e00, 0x00a861];

enum FunnelView {
    Total,
    Split,
    Mobile,
    Desktop,
    Segment,
}

struct FunnelSegment {
    id: const u8[:],
    label: const u8[:],
}

fn segment_new(id: const u8[:], label: const u8[:]) -> FunnelSegment {
    FunnelSegment { id: id, label: label }
}

struct FunnelStage {
    id: const u8[:],
    label: const u8[:],
    mobile: f32 = 0.0,
    desktop: f32 = 0.0,
    values: f32[..8] = [],
}

fn stage_new(id: const u8[:], label: const u8[:], vals: const f32[:]) -> FunnelStage {
    var out: f32[..8] = [];
    var i: i64 = 0;
    while i < vals.len && i < 8 {
        let v = vals[i];
        out.push(if is_finite(v) && v >= 0.0 { v } else { 0.0 });
        i += 1;
    }
    let m: f32 = if out.len > 0 { out[0] } else { 0.0 };
    let d: f32 = if out.len > 1 { out[1] } else { 0.0 };
    FunnelStage { id: id, label: label, mobile: m, desktop: d, values: out }
}

fn stage_seg_count(st: const FunnelStage&) -> i64 {
    if st.values.len > 0 { return st.values.len; }
    2
}

fn stage_seg_val(st: const FunnelStage&, idx: i64) -> f64 {
    if st.values.len > 0 {
        if idx < 0 || idx >= st.values.len { return 0.0; }
        let v = st.values[idx];
        return if is_finite(v) && v > 0.0 { v } else { 0.0 };
    }
    if idx == 0 { return if is_finite(st.mobile) && st.mobile > 0.0 { st.mobile } else { 0.0 }; }
    if idx == 1 { return if is_finite(st.desktop) && st.desktop > 0.0 { st.desktop } else { 0.0 }; }
    0.0
}

// Sums finite segment values in f64 to prevent [f32::MAX, f32::MAX] overflow.
fn stage_value_f64(st: const FunnelStage&, seg_filter: i64 = -1) -> f64 {
    if seg_filter >= 0 {
        return stage_seg_val(st, seg_filter);
    }
    let n = stage_seg_count(st);
    var sum: f64 = 0.0;
    var i: i64 = 0;
    while i < n {
        sum += stage_seg_val(st, i);
        i += 1;
    }
    sum
}

struct FunnelInspect {
    id: const u8[:] = "",
    value: f64 = 0.0,
    from_start: f64 = 0.0,
    from_previous: f64 = 0.0,
}

struct FunnelChart {
    id_str: const u8[:],
    title: const u8[:],
    period: const u8[:] = "",
    unit: const u8[:] = "",
    view: FunnelView = FunnelView.Total,
    view_segment: i64 = 0,
    flow: bool = true,
    active: i64 = -1,
    key_cursor: bool = false,
    visible: bool = true,
    flow_phase: f32 = 0.0,
    last_time: f64 = -1.0,
    has_inspect: bool = false,
    last_inspect: FunnelInspect = FunnelInspect {},
}

fn new(id: const u8[:], title: const u8[:], period: const u8[:] = "", unit: const u8[:] = "") -> FunnelChart {
    FunnelChart {
        id_str: id,
        title: title,
        period: period,
        unit: unit,
        view: FunnelView.Total,
        view_segment: 0,
        flow: true,
        active: -1,
        key_cursor: false,
        visible: true,
        flow_phase: 0.0,
        last_time: -1.0,
        has_inspect: false,
        last_inspect: FunnelInspect {},
    }
}

fn with_period(fc: FunnelChart, period: const u8[:]) -> FunnelChart { FunnelChart { period: period, ..fc } }
fn with_unit(fc: FunnelChart, unit: const u8[:]) -> FunnelChart { FunnelChart { unit: unit, ..fc } }
fn with_flow(fc: FunnelChart, flow: bool) -> FunnelChart { FunnelChart { flow: flow, ..fc } }
fn with_view(fc: FunnelChart, v: FunnelView, seg: i64 = 0) -> FunnelChart { FunnelChart { view: v, view_segment: seg, ..fc } }
fn set_flow(fc: FunnelChart&, flow: bool) { fc.flow = flow; }
fn set_visible(fc: FunnelChart&, vis: bool) { fc.visible = vis; }
fn set_active(fc: FunnelChart&, idx: i64) { fc.active = idx; }
fn set_view(fc: FunnelChart&, v: FunnelView, seg: i64 = 0) { fc.view = v; fc.view_segment = seg; }

fn view_to_i64(v: FunnelView) -> i64 {
    match v {
        Total => 0,
        Split => 1,
        Mobile => 2,
        Desktop => 3,
        Segment => 4,
    }
}

fn view_from_i64(v: i64) -> FunnelView {
    if v == 1 { FunnelView.Split }
    else if v == 2 { FunnelView.Mobile }
    else if v == 3 { FunnelView.Desktop }
    else if v == 4 { FunnelView.Segment }
    else { FunnelView.Total }
}

fn active_seg_filter(fc: const FunnelChart&) -> i64 {
    match fc.view {
        Mobile => 0,
        Desktop => 1,
        Segment => fc.view_segment,
        _ => -1,
    }
}

fn stage_view_val(st: FunnelStage, v: FunnelView) -> f32 {
    let filt: i64 = match v {
        Mobile => 0,
        Desktop => 1,
        _ => -1,
    };
    stage_value_f64(st, filt) as f32
}

fn series_tone(p: kui::Paint, index: i64) -> kgpui::Hsla {
    if index >= 0 && index < 4 { return kui_ui::rgb(SERIES_HEX[index]); }
    p.panel.blend(p.ink.opacity(0.45))
}

fn format_compact(v_in: f64) -> u8[>..] {
    if !is_finite(v_in) || v_in < 0.0 { return str("0"); }
    if v_in >= 1000000000.0 {
        let b10 = round(v_in / 100000000.0) as i64;
        return if b10 >= 1000 || (b10 % 10) == 0 { str(b10 / 10, "B") } else { str(b10 / 10, ".", b10 % 10, "B") };
    }
    if v_in >= 1000000.0 {
        let m10 = round(v_in / 100000.0) as i64;
        return if m10 >= 1000 || (m10 % 10) == 0 { str(m10 / 10, "M") } else { str(m10 / 10, ".", m10 % 10, "M") };
    }
    if v_in >= 1000.0 {
        let k10 = round(v_in / 100.0) as i64;
        return if k10 >= 1000 || (k10 % 10) == 0 { str(k10 / 10, "K") } else { str(k10 / 10, ".", k10 % 10, "K") };
    }
    str(round(v_in) as i64)
}

fn format_rate(ratio: f64) -> u8[>..] {
    let pct = kui_ui::clampf((ratio * 100.0) as f32, 0.0, 1000.0);
    if pct >= 9.95 {
        return str(round(pct) as i64, "%");
    }
    let d10 = round(pct * 10.0) as i64;
    str(d10 / 10, ".", d10 % 10, "%")
}

fn format_thousands(v_in: f64) -> u8[>..] {
    var out: u8[>..] = [];
    let rounded = round(max(0.0, if is_finite(v_in) { v_in } else { 0.0 })) as i64;
    let digits = str(rounded);
    var i: i64 = 0;
    while i < digits.len {
        if i > 0 && ((digits.len - i) % 3) == 0 { out.push(','); }
        out.push(digits[i]);
        i += 1;
    }
    out
}

// Quintic smoothstep between flat stage plateaus (exact port of `funnel_sample`).
fn funnel_sample(vals: const f32[:], x: f32, length: f32) -> f32 {
    let count = vals.len;
    if count == 0 || length <= 0.0 { return 0.0; }
    let n = x / (length / (count)) - 0.5;
    if n <= 0.0 { return vals[0]; }
    let last = count - 1;
    if n >= (last) { return vals[last]; }
    let idx = floor(n) as i64;
    let frac = n - (idx);
    var t: f32 = 0.0;
    if frac <= 0.275 {
        t = 0.0;
    } else if frac >= 0.725 {
        t = 1.0;
    } else {
        let r = (frac - 0.275) / 0.45;
        t = r * r * r * (r * (r * 6.0 - 15.0) + 10.0);
    }
    vals[idx] + (vals[idx + 1] - vals[idx]) * t
}

fn emit_ribbon_band(
    dl: kui_ui::DrawList&,
    pb: kui_ui::PathBuilder&,
    top_vals: const f32[:],
    bot_vals: const f32[:],
    main_len: f32,
    center_cross: f32,
    vertical: bool,
    reveal: f32,
    steps: i64,
    col: kgpui::Hsla,
    clip_lo: f32,
    clip_hi: f32,
) {
    pb.reset();
    var started = false;
    var s_first: i64 = 0;
    var s_last: i64 = steps;
    var s: i64 = 0;
    while s <= steps {
        let u = (s as f32) / (steps);
        let m = u * main_len;
        if m >= clip_lo && m <= clip_hi {
            let off = funnel_sample(top_vals, m, main_len) * reveal;
            let px = if vertical { center_cross + off } else { m };
            let py = if vertical { m } else { center_cross + off };
            if !started {
                pb.move_to(kui_ui::point(px, py));
                started = true;
                s_first = s;
            } else {
                pb.line_to(kui_ui::point(px, py));
            }
            s_last = s;
        }
        s += 1;
    }
    if !started { return; }
    var r = s_last;
    while r >= s_first {
        let u = (r as f32) / (steps);
        let m = u * main_len;
        let off = funnel_sample(bot_vals, m, main_len) * reveal;
        let px = if vertical { center_cross + off } else { m };
        let py = if vertical { m } else { center_cross + off };
        pb.line_to(kui_ui::point(px, py));
        r -= 1;
    }
    pb.close();
    pb.fill_into(dl, col);
}

fn drop_arrow_canvas(ui: kui_ui::Ui&, color: kgpui::Hsla) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    pb.move_to(kui_ui::point(4.0, 1.0));
    pb.line_to(kui_ui::point(4.0, 7.0));
    pb.stroke_into(dl, 1.3, color, true);
    pb.reset();
    pb.move_to(kui_ui::point(1.5, 4.5));
    pb.line_to(kui_ui::point(4.0, 7.0));
    pb.line_to(kui_ui::point(6.5, 4.5));
    pb.stroke_into(dl, 1.3, color, true);
    kui_ui::canvas_el(ui, 8.0, 9.0, dl.vertices)
}

fn intersects_viewport(b: kui_ui::Bounds, vp_w: f32, vp_h: f32) -> bool {
    b.size.width > 0.0
        && b.size.height > 0.0
        && b.origin.x < vp_w
        && b.origin.y < vp_h
        && b.origin.x + b.size.width > 0.0
        && b.origin.y + b.size.height > 0.0
}

fn render_funnel_segments(
    fc: FunnelChart&,
    ui: kui_ui::Ui&,
    stages: const FunnelStage[:],
    segments: const FunnelSegment[:],
) -> kui_ui::El {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let base = kui_ui::eid_hash(fc.id_str);
    let graph_id = kui_ui::eid_child(base, "graph");
    let split_id = kui_ui::eid_child(base, "split");
    let flow_id = kui_ui::eid_child(base, "flow");
    let anim_id = kui_ui::eid_child(base, "anim");
    let tip_anim_id = kui_ui::eid_child(base, "tip-anim");
    let stg_anim_base = kui_ui::eid_child(base, "stg-a");

    let n_segs = segments.len;
    let has_multi_seg = n_segs > 1;

    // Handle device/segment button clicks & keyboard activation
    let dev_all = kui_ui::eid_index(kui_ui::eid_child(base, "dev"), 0);
    let act_all = ui.was_clicked(dev_all)
        || (ui.is_focused(dev_all) && !ui.was_clicked_keyboard(dev_all)
            && (ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space") || ui.key_pressed_named(" ")));
    if act_all { fc.view = FunnelView.Total; }
    var dsi: i64 = 0;
    while dsi < n_segs {
        let did = kui_ui::eid_index(kui_ui::eid_child(base, "dev"), dsi + 1);
        let act_d = ui.was_clicked(did)
            || (ui.is_focused(did) && !ui.was_clicked_keyboard(did)
                && (ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space") || ui.key_pressed_named(" ")));
        if act_d {
            if dsi == 0 { fc.view = FunnelView.Mobile; fc.view_segment = 0; }
            else if dsi == 1 { fc.view = FunnelView.Desktop; fc.view_segment = 1; }
            else { fc.view = FunnelView.Segment; fc.view_segment = dsi; }
        }
        dsi += 1;
    }

    let act_split = ui.was_clicked(split_id)
        || (ui.is_focused(split_id) && !ui.was_clicked_keyboard(split_id)
            && (ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space") || ui.key_pressed_named(" ")));
    if has_multi_seg && act_split {
        fc.view = if fc.view == FunnelView.Split { FunnelView.Total } else { FunnelView.Split };
    }
    let act_flow = ui.was_clicked(flow_id)
        || (ui.is_focused(flow_id) && !ui.was_clicked_keyboard(flow_id)
            && (ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space") || ui.key_pressed_named(" ")));
    if act_flow {
        fc.flow = !fc.flow;
    }

    let n = stages.len;
    let seg_filt = active_seg_filter(fc);
    let is_split = fc.view == FunnelView.Split && has_multi_seg;

    var view_vals: f64[>..] = [];
    var max_v: f64 = 0.0;
    var si: i64 = 0;
    while si < n {
        let v = stage_value_f64(stages[si], seg_filt);
        view_vals.push(v);
        if v > max_v { max_v = v; }
        si += 1;
    }
    let first_total: f64 = if n > 0 { view_vals[0] } else { 0.0 };
    let empty = n == 0 || first_total <= 0.0 || max_v <= 0.0;

    // Responsive measurement: vertical funnel when width < 420px!
    let gb = ui.bounds_of(graph_id);
    let has_bounds = gb.size.width > 10.0 && gb.size.height > 10.0;
    let narrow_vp = ui.viewport_w < 460.0;
    let card_pad_est: f32 = if narrow_vp { 16.0 } else { 24.0 };
    let fallback_w = min(720.0 - card_pad_est * 2.0, max(160.0, ui.viewport_w - card_pad_est * 2.0 - 2.0));
    let plot_w: f32 = if has_bounds { min(fallback_w, gb.size.width) } else { fallback_w };
    let vertical = plot_w < 420.0;
    let card_pad: f32 = if vertical { 16.0 } else { 24.0 };
    let plot_h: f32 = if vertical { 84.0 * (max(1, n)) } else { 200.0 };

    // Keyboard navigation on `funnel-chart`
    if !empty && ui.is_focused(graph_id) {
        if ui.key_pressed_named("Right") || ui.key_pressed_named("ArrowRight") || ui.key_pressed_named("Down") || ui.key_pressed_named("ArrowDown") {
            fc.active = if fc.active < 0 { 0 } else { min(n - 1, fc.active + 1) };
            fc.key_cursor = true;
        } else if ui.key_pressed_named("Left") || ui.key_pressed_named("ArrowLeft") || ui.key_pressed_named("Up") || ui.key_pressed_named("ArrowUp") {
            fc.active = if fc.active < 0 { 0 } else { max(0, fc.active - 1) };
            fc.key_cursor = true;
        } else if ui.key_pressed_named("Home") {
            fc.active = 0;
            fc.key_cursor = true;
        } else if ui.key_pressed_named("End") {
            fc.active = n - 1;
            fc.key_cursor = true;
        } else if ui.key_pressed_named("Escape") {
            fc.active = -1;
            fc.key_cursor = false;
        } else if fc.active < 0 {
            fc.active = 0;
            fc.key_cursor = true;
        }
    }

    // Hover/click inspection on headers & graph
    var hover_stage: i64 = -1;
    var hi: i64 = 0;
    while hi < n {
        let hid = kui_ui::eid_index(kui_ui::eid_child(base, "hdr"), hi);
        if ui.is_hovered(hid) { hover_stage = hi; fc.key_cursor = false; }
        if ui.was_clicked(hid) { fc.active = if fc.active == hi { -1 } else { hi }; fc.key_cursor = false; }
        hi += 1;
    }
    if !empty && has_bounds && (ui.is_hovered(graph_id) || ui.was_clicked(graph_id)) {
        let along = if vertical {
            kui_ui::clamp01((ui.mouse_pos.y - gb.origin.y) / max(1.0, gb.size.height))
        } else {
            kui_ui::clamp01((ui.mouse_pos.x - gb.origin.x) / max(1.0, gb.size.width))
        };
        let hit = min(n - 1, max(0, floor(along * (n)) as i64));
        if ui.was_clicked(graph_id) {
            fc.active = if fc.active == hit { -1 } else { hit };
            fc.key_cursor = false;
        } else if hover_stage < 0 {
            hover_stage = hit;
            if ui.has_mouse_move() { fc.key_cursor = false; }
        }
    }
    if fc.active >= n { fc.active = -1; }
    let inspect_idx = if hover_stage >= 0 { hover_stage } else { fc.active };

    if inspect_idx >= 0 && inspect_idx < n && !empty {
        let cur_v = view_vals[inspect_idx];
        let prev_v = if inspect_idx == 0 { cur_v } else { view_vals[inspect_idx - 1] };
        fc.has_inspect = true;
        fc.last_inspect = FunnelInspect {
            id: stages[inspect_idx].id,
            value: cur_v,
            from_start: if first_total > 0.0 { cur_v / first_total } else { 0.0 },
            from_previous: if prev_v > 0.0 { cur_v / prev_v } else { 0.0 },
        };
    }

    // Viewport reveal, gap, glow, split_thumb, flow_thumb springs
    let on_screen = fc.visible && (!has_bounds || intersects_viewport(gb, ui.viewport_w, ui.viewport_h));
    var moving = false;
    var reveal_v: f32 = 1.0;
    var gap_v: f32 = if is_split { 1.0 } else { 0.0 };
    var glow_v: f32 = if inspect_idx >= 0 { 1.0 } else { 0.0 };
    var split_thumb: f32 = if is_split { 1.0 } else { 0.0 };
    var flow_thumb: f32 = if fc.flow { 1.0 } else { 0.0 };
    {
        let ast .= ui.state_of(anim_id);
        if !ast.initialized {
            ast.initialized = true;
            ast.primary_slide.reset(0.0);
            ast.secondary_slide.reset(if is_split { 1.0 } else { 0.0 });
            ast.hover_slide.reset(0.0);
            ast.press_slide.reset(if is_split { 1.0 } else { 0.0 });
            ast.bg_hover_slide.reset(if fc.flow { 1.0 } else { 0.0 });
            ast.bool_val = false;
        }
        if on_screen && !ast.bool_val {
            ast.bool_val = true;
            ast.primary_slide.duration(1.0, 0.90, rm);
        }
        ast.secondary_slide.duration(if is_split { 1.0 } else { 0.0 }, 0.42, rm);
        ast.hover_slide.duration(if inspect_idx >= 0 { 1.0 } else { 0.0 }, 0.16, rm);
        ast.press_slide.duration(if is_split { 1.0 } else { 0.0 }, 0.24, rm);
        ast.bg_hover_slide.duration(if fc.flow { 1.0 } else { 0.0 }, 0.24, rm);

        let rv, rmv = ast.primary_slide.value(rm);
        let gv, gmv = ast.secondary_slide.value(rm);
        let glv, glmv = ast.hover_slide.value(rm);
        let stv, stmv = ast.press_slide.value(rm);
        let ftv, ftmv = ast.bg_hover_slide.value(rm);
        reveal_v = if rm { 1.0 } else { kui_ui::clamp01(rv) };
        gap_v = kui_ui::clamp01(gv);
        glow_v = kui_ui::clamp01(glv);
        split_thumb = kui_ui::clamp01(stv);
        flow_thumb = kui_ui::clamp01(ftv);
        if rmv || gmv || glmv || stmv || ftmv { moving = true; }
    }

    // Per-stage height & rolling count springs (0.42s / 0.40s)
    var anim_heights: f32[>..] = [];
    var anim_rolls: f64[>..] = [];
    var si_a: i64 = 0;
    while si_a < n {
        let th: f32 = if max_v > 0.0 { (view_vals[si_a] / max_v) as f32 } else { 0.0 };
        let tr: f32 = view_vals[si_a] as f32;
        let seid = kui_ui::eid_index(stg_anim_base, si_a);
        var hv = th;
        var rv = tr;
        {
            let sst .= ui.state_of(seid);
            if !sst.initialized {
                sst.initialized = true;
                sst.primary_slide.reset(th);
                sst.secondary_slide.reset(tr);
            } else {
                sst.primary_slide.duration(th, 0.42, rm);
                sst.secondary_slide.duration(tr, 0.40, rm);
            }
            let h_val, h_m = sst.primary_slide.value(rm);
            let r_val, r_m = sst.secondary_slide.value(rm);
            hv = max(0.0, h_val);
            rv = max(0.0, r_val);
            if h_m || r_m { moving = true; }
        }
        anim_heights.push(hv);
        anim_rolls.push(rv);
        si_a += 1;
    }

    // Advance live flow particles clock (CRITICAL: schedules animation frame!)
    let now_s = kui_ui::now_secs();
    if fc.last_time < 0.0 { fc.last_time = now_s; }
    let dt = kui_ui::clampf((now_s - fc.last_time) as f32, 0.0, 0.10);
    fc.last_time = now_s;
    let flowing = fc.flow && !rm && !empty && n >= 2 && reveal_v > 0.75;
    if flowing && on_screen {
        fc.flow_phase = (fc.flow_phase + dt / 4.0) % 1.0;
        moving = true;
    }

    // Focus column + tooltip follower springs
    let slot_main: f32 = if vertical { 84.0 } else { plot_w / (max(1, n)) };
    var col_pos: f32 = 0.0;
    var tip_x: f32 = 8.0;
    var tip_y: f32 = 8.0;
    var tip_show: f32 = 0.0;
    var tip_idx: i64 = inspect_idx;
    {
        let tst .= ui.state_of(tip_anim_id);
        if !tst.initialized {
            tst.initialized = true;
            tst.int_val = -1;
            tst.hover_slide.reset(0.0);
        }
        if inspect_idx >= 0 && inspect_idx < n {
            let t_col = (inspect_idx) * slot_main;
            let t_tx: f32 = if vertical {
                8.0
            } else {
                max(8.0, min(max(8.0, plot_w - 196.0 - 8.0), t_col + 8.0))
            };
            let t_ty: f32 = if vertical {
                min(max(8.0, plot_h - 96.0), t_col + 16.0)
            } else {
                kui_ui::clampf(100.0 + 92.0 * anim_heights[inspect_idx], 96.0, 108.0) + 8.0
            };
            if tst.int_val < 0 {
                tst.primary_slide.reset(t_tx);
                tst.secondary_slide.reset(t_ty);
                tst.press_slide.reset(t_col);
            } else {
                tst.primary_slide.duration(t_tx, 0.26, rm);
                tst.secondary_slide.duration(t_ty, 0.26, rm);
                tst.press_slide.duration(t_col, 0.26, rm);
            }
            tst.int_val = inspect_idx;
            tst.hover_slide.duration(1.0, 0.16, rm);
        } else {
            tst.hover_slide.duration(0.0, 0.16, rm);
        }
        let tx, txm = tst.primary_slide.value(rm);
        let ty, tym = tst.secondary_slide.value(rm);
        let cp, cpm = tst.press_slide.value(rm);
        let ts, tsm = tst.hover_slide.value(rm);
        tip_x = tx;
        tip_y = ty;
        col_pos = cp;
        tip_show = kui_ui::clamp01(ts);
        tip_idx = tst.int_val;
        if txm || tym || cpm || tsm { moving = true; }
    }

    if moving && on_screen {
        ui.request_animation_frame();
    }

    // Build GPU vector funnel geometry (horizontal OR vertical)
    let main_len: f32 = if vertical { plot_h } else { plot_w };
    let cross_span: f32 = if vertical { max(120.0, min(220.0, plot_w * 0.44)) } else { 200.0 - 16.0 };
    let half_h: f32 = cross_span * 0.5;
    let center_cross: f32 = if vertical { min(plot_w * 0.36, max(half_h + 12.0, plot_w * 0.35)) } else { plot_h * 0.5 };
    let steps: i64 = max(12, ceil(main_len / 3.0) as i64);

    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    var top_all: f32[>..] = [];
    var bot_all: f32[>..] = [];
    if !empty && n >= 2 {
        var i_a: i64 = 0;
        while i_a < n {
            let thick = half_h * anim_heights[i_a];
            top_all.push(-thick);
            bot_all.push(thick);
            i_a += 1;
        }
        let base_mix = 0.24 + 0.18 * gap_v;
        if is_split || gap_v > 0.02 {
            let layers = max(1, n_segs);
            var k_l: i64 = 0;
            while k_l < layers {
                let tone = series_tone(p, k_l);
                let shift = if layers > 1 { (k_l - (layers - 1) * 0.5) * 2.0 * (2.0 * gap_v) } else { 0.0 };
                var top_k: f32[>..] = [];
                var bot_k: f32[>..] = [];
                var j_s: i64 = 0;
                while j_s < n {
                    let thick = half_h * anim_heights[j_s];
                    let tot_j = max(0.000001, stage_value_f64(stages[j_s], -1));
                    var cum0: f64 = 0.0;
                    var ck: i64 = 0;
                    while ck < k_l { cum0 += stage_seg_val(stages[j_s], ck) / tot_j; ck += 1; }
                    let cum1 = cum0 + stage_seg_val(stages[j_s], k_l) / tot_j;
                    top_k.push(-thick + 2.0 * thick * (cum0 as f32) + shift);
                    bot_k.push(-thick + 2.0 * thick * (cum1 as f32) + shift);
                    j_s += 1;
                }
                let wash = p.panel.blend(tone.opacity(base_mix));
                emit_ribbon_band(dl, pb, top_k, bot_k, main_len, center_cross, vertical, reveal_v, steps, wash, -1.0, main_len + 1.0);
                if glow_v > 0.01 && tip_idx >= 0 && tip_idx < n {
                    let lo = col_pos;
                    let hi = col_pos + slot_main;
                    emit_ribbon_band(dl, pb, top_k, bot_k, main_len, center_cross, vertical, reveal_v, steps, tone.opacity(glow_v), lo, hi);
                }
                k_l += 1;
            }
        } else {
            let tone = if seg_filt >= 0 { series_tone(p, seg_filt) } else { series_tone(p, 0) };
            let wash = p.panel.blend(tone.opacity(base_mix));
            emit_ribbon_band(dl, pb, top_all, bot_all, main_len, center_cross, vertical, reveal_v, steps, wash, -1.0, main_len + 1.0);
            if glow_v > 0.01 && tip_idx >= 0 && tip_idx < n {
                let lo = col_pos;
                let hi = col_pos + slot_main;
                emit_ribbon_band(dl, pb, top_all, bot_all, main_len, center_cross, vertical, reveal_v, steps, tone.opacity(glow_v), lo, hi);
            }
        }

        // 40 animated flow particles with conversion drop-off (`cutoff`/`exit`)
        if flowing {
            let final_rate: f32 = if first_total > 0.0 { (view_vals[n - 1] / first_total) as f32 } else { 0.0 };
            var dot: i64 = 0;
            while dot < 40 {
                let u = (fc.flow_phase + (dot) / 40.0) % 1.0;
                let seed = (((dot * 37 + 13) % 97) as f32) / 97.0;
                let lane = 0.12 + (((dot * 53 + 7) % 83) as f32) / 108.0;
                let m = u * main_len;
                let tv = funnel_sample(top_all, m, main_len) * reveal_v;
                let bv = funnel_sample(bot_all, m, main_len) * reveal_v;
                // Deterministic dropout threshold proportional to funnel narrowing
                let cutoff = min(1.0, max(0.15, final_rate + (1.0 - final_rate) * seed));
                if u <= cutoff {
                    let cross = center_cross + tv + (bv - tv) * lane;
                    let px = if vertical { cross } else { m };
                    let py = if vertical { m } else { cross };
                    pb.reset();
                    pb.add_circle(px, py, 1.5, 8);
                    pb.fill_into(dl, p.ink.opacity(0.55));
                } else {
                    let exit_t = kui_ui::clamp01((u - cutoff) / 0.12);
                    if exit_t < 1.0 {
                        let drop_off = bv + exit_t * 20.0;
                        let px = if vertical { center_cross + drop_off } else { m };
                        let py = if vertical { m } else { center_cross + drop_off };
                        pb.reset();
                        pb.add_circle(px, py, 1.5, 8);
                        pb.fill_into(dl, p.ink.opacity(0.55 * (1.0 - exit_t)));
                    }
                }
                dot += 1;
            }
        }
    }

    let graph_aria: u8[>..] = if is_zh {
        str(fc.title, "。使用方向键检查各漏斗阶段")
    } else {
        str(fc.title, ". Use arrow keys to inspect funnel stages")
    };

    var graph_box = kui_ui::div(ui)
        .id_u64(graph_id)
        .role(kgpui::Role.Group)
        .aria_label(graph_aria)
        .tab_index(if empty { -1 } else { 0 })
        .focus_ring(p.focus)
        .relative()
        .w_full()
        .h(plot_h)
        .cursor_pointer();

    if empty {
        graph_box = graph_box
            .flex_row()
            .items_center()
            .justify_center()
            .child(
                kui_ui::text_el(ui, kui::tr(ui, "No data", "暂无数据"))
                    .text_size(13.0)
                    .line_height(18.0)
                    .text_color(p.faint),
            );
    } else {
        graph_box = graph_box.child(kui_ui::canvas_el(ui, plot_w, plot_h, dl.vertices).absolute().left(0.0).top(0.0));

        // Vertical narrow mode side rows on the right
        if vertical {
            var si_v: i64 = 0;
            while si_v < n {
                let on = inspect_idx < 0 || inspect_idx == si_v;
                graph_box = graph_box.child(
                    kui_ui::div(ui)
                        .absolute()
                        .left(plot_w * 0.72)
                        .right(0.0)
                        .top((si_v) * 84.0 + 18.0)
                        .opacity(if on { 1.0 } else { 0.48 })
                        .flex_col()
                        .gap(2.0)
                        .child(kui_ui::text_el(ui, stages[si_v].label).text_size(12.0).text_color(p.secondary).truncate())
                        .child(kui_ui::text_el(ui, format_compact(anim_rolls[si_v])).text_size(18.0).line_height(23.4).font_medium().text_color(p.ink).whitespace_nowrap()),
                );
                si_v += 1;
            }
        }

        // Gliding highlight column
        if glow_v > 0.01 && tip_idx >= 0 && tip_idx < n {
            if vertical {
                graph_box = graph_box.child(
                    kui_ui::div(ui)
                        .absolute()
                        .left(plot_w * 0.72)
                        .right(0.0)
                        .top(col_pos)
                        .h(84.0)
                        .rounded(14.0)
                        .bg(p.ink.opacity(0.035 * glow_v)),
                );
            } else {
                graph_box = graph_box.child(
                    kui_ui::div(ui)
                        .absolute()
                        .top(0.0)
                        .bottom(0.0)
                        .left(col_pos)
                        .w(slot_main)
                        .rounded(14.0)
                        .bg(p.ink.opacity(0.035 * glow_v)),
                );
            }
        }

        // Gliding tooltip near bottom of band
        if tip_show > 0.01 && tip_idx >= 0 && tip_idx < n {
            let st = stages[tip_idx];
            let val = view_vals[tip_idx];
            let prev_val = if tip_idx == 0 { val } else { view_vals[tip_idx - 1] };
            let kept_ratio = if prev_val > 0.0 { val / prev_val } else { 0.0 };

            var tip = kui_ui::div(ui)
                .absolute()
                .left(max(8.0, tip_x))
                .top(tip_y)
                .min_w(168.0)
                .max_w(240.0)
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
                .child(kui_ui::text_el(ui, st.label).text_size(12.0).text_color(p.secondary).whitespace_nowrap());

            if is_split {
                var sk: i64 = 0;
                while sk < n_segs {
                    let sv = stage_seg_val(st, sk);
                    tip = tip.child(
                        kui_ui::div(ui).w_full().flex_row().items_center().gap(8.0)
                            .child(kui_ui::div(ui).w(10.0).h(2.5).rounded(2.0).bg(series_tone(p, sk)).flex_none())
                            .child(kui_ui::text_el(ui, segments[sk].label).flex_1().min_w(0.0).text_size(14.0).line_height(18.2).text_color(p.secondary).truncate())
                            .child(kui_ui::text_el(ui, format_thousands(sv)).flex_none().text_size(14.0).line_height(18.2).font_medium().text_color(p.ink).whitespace_nowrap()),
                    );
                    sk += 1;
                }
            } else {
                let val_txt: u8[>..] = if fc.unit.len > 0 { str(format_thousands(val), " ", fc.unit) } else { format_thousands(val) };
                tip = tip.child(
                    kui_ui::div(ui).w_full().flex_row().items_center().justify_between().gap(8.0)
                        .child(kui_ui::text_el(ui, kui::tr(ui, "Total", "全部")).text_size(14.0).line_height(18.2).text_color(p.secondary).whitespace_nowrap())
                        .child(kui_ui::text_el(ui, val_txt).text_size(14.0).line_height(18.2).font_medium().text_color(p.ink).whitespace_nowrap()),
                );
            }
            if tip_idx > 0 {
                tip = tip.child(
                    kui_ui::text_el(ui, str(format_rate(kept_ratio), " ", kui::tr(ui, "kept from ", "留存自 "), stages[tip_idx - 1].label))
                        .text_size(12.0)
                        .text_color(p.faint)
                        .whitespace_nowrap(),
                );
            }
            graph_box = graph_box.child(tip);
        }

        // Hidden screen-reader table (`funnel-readings`)
        var sr_table = kui_ui::div(ui)
            .id_u64(kui_ui::eid_child(base, "funnel-readings"))
            .role(kgpui::Role.Table)
            .aria_label(fc.title)
            .absolute()
            .left(0.0)
            .top(0.0)
            .w(1.0)
            .h(1.0)
            .overflow_hidden()
            .opacity(0.0);
        var sri: i64 = 0;
        while sri < n {
            sr_table = sr_table.child(
                kui_ui::div(ui)
                    .role(kgpui::Role.Row)
                    .aria_label(str(stages[sri].label, ": ", format_thousands(view_vals[sri]), " (", format_rate(if first_total > 0.0 { view_vals[sri] / first_total } else { 0.0 }), ")")),
            );
            sri += 1;
        }
        graph_box = graph_box.child(sr_table);
    }

    // Controls: segment buttons + Split (hidden if <= 1 segment) + Flow switches
    let sel_dev: i64 = match fc.view {
        Mobile => 1,
        Desktop => 2,
        Segment => fc.view_segment + 1,
        _ => 0,
    };
    var controls_row = kui_ui::div(ui).flex_row().flex_wrap().items_center().gap(12.0);
    if has_multi_seg {
        var dev_bar = kui_ui::div(ui)
            .role(kgpui::Role.RadioGroup)
            .flex_none()
            .p(3.0)
            .rounded(8.0)
            .bg(p.hover)
            .border_1()
            .border_color(p.line)
            .flex_row()
            .flex_wrap()
            .items_center()
            .gap(2.0);
        var di: i64 = 0;
        while di <= n_segs {
            let did = kui_ui::eid_index(kui_ui::eid_child(base, "dev"), di);
            let on = di == sel_dev;
            let lbl = if di == 0 { kui::tr(ui, "All", "全部") } else { segments[di - 1].label };
            var btn = kui_ui::div(ui)
                .id_u64(did)
                .role(kgpui::Role.RadioButton)
                .aria_label(lbl)
                .checked(on)
                .tab_index(0)
                .focus_ring(p.focus)
                .flex_none()
                .h(28.0)
                .px_pad(10.0)
                .rounded(6.0)
                .bg(if on { p.panel } else { kgpui::transparent_black() })
                .hover_bg(if on { p.panel } else { p.stage })
                .flex_row()
                .items_center()
                .justify_center()
                .cursor_pointer()
                .child(kui_ui::text_el(ui, lbl).text_size(13.0).font_medium().text_color(if on { p.ink } else { p.secondary }).whitespace_nowrap());
            if on { btn = btn.border_1().border_color(p.line).shadow_sm(); }
            dev_bar = dev_bar.child(btn);
            di += 1;
        }
        controls_row = controls_row.child(dev_bar);

        let thumb_col = kui::paint_for_mode(kui::ThemeMode.Light).panel;
        let split_lbl = kui::tr(ui, "Split", "拆分");
        controls_row = controls_row.child(
            kui_ui::div(ui)
                .id_u64(split_id)
                .role(kgpui::Role.Switch)
                .aria_label(split_lbl)
                .aria_toggled(if is_split { kgpui::Toggled.True } else { kgpui::Toggled.False })
                .tab_index(0)
                .focus_ring(p.focus)
                .flex_none()
                .flex_row()
                .items_center()
                .gap(12.0)
                .cursor_pointer()
                .child(
                    kui_ui::div(ui)
                        .relative()
                        .w(42.0)
                        .h(24.0)
                        .rounded_full()
                        .bg(if is_split { p.hover.blend(p.bright.opacity(0.55)) } else { p.hover })
                        .flex_none()
                        .child(
                            kui_ui::div(ui)
                                .absolute()
                                .top(3.0)
                                .left(3.0 + split_thumb * 18.0)
                                .size(18.0)
                                .rounded_full()
                                .bg(thumb_col)
                                .shadow_sm(),
                        ),
                )
                .child(kui_ui::text_el(ui, split_lbl).text_size(13.0).text_color(p.ink).whitespace_nowrap()),
        );
    }

    let thumb_col = kui::paint_for_mode(kui::ThemeMode.Light).panel;
    let flow_lbl = kui::tr(ui, "Flow", "流动");
    controls_row = controls_row.child(
        kui_ui::div(ui)
            .id_u64(flow_id)
            .role(kgpui::Role.Switch)
            .aria_label(flow_lbl)
            .aria_toggled(if fc.flow { kgpui::Toggled.True } else { kgpui::Toggled.False })
            .tab_index(0)
            .focus_ring(p.focus)
            .flex_none()
            .flex_row()
            .items_center()
            .gap(12.0)
            .cursor_pointer()
            .child(
                kui_ui::div(ui)
                    .relative()
                    .w(42.0)
                    .h(24.0)
                    .rounded_full()
                    .bg(if fc.flow { p.hover.blend(p.bright.opacity(0.55)) } else { p.hover })
                    .flex_none()
                    .child(
                        kui_ui::div(ui)
                            .absolute()
                            .top(3.0)
                            .left(3.0 + flow_thumb * 18.0)
                            .size(18.0)
                            .rounded_full()
                            .bg(thumb_col)
                            .shadow_sm(),
                    ),
            )
            .child(kui_ui::text_el(ui, flow_lbl).text_size(13.0).text_color(p.ink).whitespace_nowrap()),
    );

    let conv_ratio: f64 = if !empty && first_total > 0.0 { view_vals[n - 1] / first_total } else { 0.0 };
    let meta_str: u8[>..] = if empty {
        str(fc.period)
    } else if fc.period.len > 0 {
        str(fc.period, ", ", format_rate(conv_ratio), " ", kui::tr(ui, "convert", "转化"))
    } else {
        str(format_rate(conv_ratio), " ", kui::tr(ui, "convert", "转化"))
    };

    var body_col = kui_ui::div(ui).w_full().flex_col().gap(6.0);
    if !empty && !vertical {
        var stage_hdr = kui_ui::div(ui).w_full().flex_row().items_end();
        var sh_i: i64 = 0;
        while sh_i < n {
            let hid = kui_ui::eid_index(kui_ui::eid_child(base, "hdr"), sh_i);
            let on = inspect_idx < 0 || inspect_idx == sh_i;
            let rate_lbl: u8[>..] = if sh_i == 0 {
                str(kui::tr(ui, "Start", "起点"))
            } else {
                str(format_rate(view_vals[sh_i] / first_total), " ", kui::tr(ui, "of start", "占起始"))
            };
            stage_hdr = stage_hdr.child(
                kui_ui::div(ui)
                    .id_u64(hid)
                    .flex_1()
                    .min_w(0.0)
                    .pr(8.0)
                    .opacity(if on { 1.0 } else { 0.48 })
                    .flex_col()
                    .gap(2.0)
                    .cursor_pointer()
                    .child(kui_ui::text_el(ui, stages[sh_i].label).text_size(12.0).text_color(p.secondary).truncate())
                    .child(kui_ui::text_el(ui, format_compact(anim_rolls[sh_i])).text_size(18.0).line_height(23.4).font_medium().text_color(p.ink).whitespace_nowrap())
                    .child(kui_ui::text_el(ui, rate_lbl).text_size(12.0).text_color(p.faint).truncate()),
            );
            sh_i += 1;
        }
        body_col = body_col.child(stage_hdr);
    }

    body_col = body_col.child(graph_box);

    // Vector drop-off arrows (26px row, non-mono 12px)
    if !empty && !vertical && n >= 2 {
        var drops_row = kui_ui::div(ui).w_full().h(26.0).relative();
        let slot = plot_w / (n);
        var k: i64 = 1;
        while k < n {
            let prev = view_vals[k - 1];
            let cur = view_vals[k];
            let drop_pct = if prev > 0.0 { round((1.0 - cur / prev) * 100.0) as i64 } else { 0 };
            let cx = (k) * slot;
            drops_row = drops_row.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(max(0.0, cx - 28.0))
                    .top(4.0)
                    .w(56.0)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .gap(3.0)
                    .child(drop_arrow_canvas(ui, p.faint))
                    .child(kui_ui::text_el(ui, str(drop_pct, "%")).text_size(12.0).text_color(p.faint).whitespace_nowrap()),
            );
            k += 1;
        }
        body_col = body_col.child(drops_row);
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
        .gap(24.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .flex_wrap()
                .items_start()
                .justify_between()
                .gap(12.0)
                .child(
                    kui_ui::div(ui)
                        .flex_col()
                        .gap(2.0)
                        .child(kui_ui::text_el(ui, fc.title).text_size(16.0).font_medium().text_color(p.ink).truncate())
                        .when(meta_str.len > 0) {
                            it.child(kui_ui::text_el(ui, meta_str).text_size(13.0).text_color(p.faint).truncate())
                        },
                )
                .child(controls_row),
        )
        .child(body_col)
}

// Backward-compatible wrapper using default 2 segments if caller passes legacy FunnelStage(mobile, desktop)
fn render_funnel(fc: FunnelChart&, ui: kui_ui::Ui&, stages: const FunnelStage[:]) -> kui_ui::El {
    let segs: FunnelSegment[2] = [
        segment_new("mobile", kui::tr(ui, "Mobile", "移动端")),
        segment_new("desktop", kui::tr(ui, "Desktop", "桌面端")),
    ];
    render_funnel_segments(fc, ui, stages, segs)
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("demo:funnel-chart");
    var fc = new(
        "funnel-chart-demo",
        kui::tr(ui, "Checkout funnel", "结账转化"),
        kui::tr(ui, "Last 30 days", "近 30 天"),
        kui::tr(ui, "sessions", "次会话"),
    );
    {
        let r .= ui.state_of(sid);
        if r.initialized {
            fc.view = view_from_i64(r.int_val & 7);
            fc.active = ((r.int_val >> 3) & 15) - 1;
            fc.key_cursor = ((r.int_val >> 7) & 1) != 0;
            fc.flow = !r.bool_val;
            fc.flow_phase = r.float_val;
            fc.last_time = r.clock.start_secs;
        }
    }

    let segs: FunnelSegment[2] = [
        segment_new("mobile", kui::tr(ui, "Mobile", "移动端")),
        segment_new("desktop", kui::tr(ui, "Desktop", "桌面端")),
    ];
    let v0: f32[2] = [68420.0, 31580.0];
    let v1: f32[2] = [39710.0, 21460.0];
    let v2: f32[2] = [9140.0, 7280.0];
    let v3: f32[2] = [4310.0, 4090.0];
    let v4: f32[2] = [1540.0, 2050.0];
    let stages: FunnelStage[5] = [
        stage_new("visit", kui::tr(ui, "Visit", "访问"), v0),
        stage_new("product", kui::tr(ui, "Product", "商品"), v1),
        stage_new("cart", kui::tr(ui, "Cart", "购物车"), v2),
        stage_new("checkout", kui::tr(ui, "Checkout", "结账"), v3),
        stage_new("purchase", kui::tr(ui, "Purchase", "购买"), v4),
    ];

    let el = render_funnel_segments(fc, ui, stages, segs);
    {
        let r .= ui.state_of(sid);
        r.initialized = true;
        r.int_val = (view_to_i64(fc.view) & 7)
            | (((fc.active + 1) & 15) << 3)
            | (if fc.key_cursor { 1 << 7 } else { 0 });
        r.bool_val = !fc.flow;
        r.float_val = fc.flow_phase;
        r.clock.start_secs = fc.last_time;
    }
    el
}
