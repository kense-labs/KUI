// DataFlow — Host-driven streaming pipeline diagram with animated Bezier packets, node inspection & live counter.
// Direct pure-K port of upstream KUI `registry/src/components/data_flow.rs`
// and `apps/story/src/extra_story/charts.rs` ("data-flow").

namespace kui_data_flow;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.path;
import engine.draw;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import foundation.init;
import primitives.control;
import primitives.family;
import primitives.glyph;
import primitives.brand_mark;
import components.animated_counter;

const COUNTER_CAP: i64 = 1000000000000;

struct DataFlowNode {
    id: u8[..48] = [],
    label: u8[..64] = [],
    meta: u8[..64] = [],
    detail: u8[..160] = [],
    share: f32 = 1.0,
    has_icon: bool = false,
    icon: kui::Glyph = kui::Glyph.Settings,
    brand_mark: i64 = -1, // -1 = none, 0 = Supabase, 1 = Stripe, 2 = Slack
}

fn sbuf48(s: const u8[:]) -> u8[..48] {
    var b: u8[..48] = [];
    let tk = min(s.len, 48);
    if tk > 0 { b.append(s[0..tk]); }
    b
}

fn sbuf64(s: const u8[:]) -> u8[..64] {
    var b: u8[..64] = [];
    let tk = min(s.len, 64);
    if tk > 0 { b.append(s[0..tk]); }
    b
}

fn sbuf160(s: const u8[:]) -> u8[..160] {
    var b: u8[..160] = [];
    let tk = min(s.len, 160);
    if tk > 0 { b.append(s[0..tk]); }
    b
}

fn node_new(id: const u8[:], label: const u8[:]) -> DataFlowNode {
    DataFlowNode {
        id: sbuf48(id),
        label: sbuf64(label),
        meta: [],
        detail: [],
        share: 1.0,
        has_icon: false,
        icon: kui::Glyph.Settings,
        brand_mark: -1,
    }
}

fn with_meta(n: DataFlowNode, meta: const u8[:]) -> DataFlowNode {
    DataFlowNode { meta: sbuf64(meta), ..n }
}

fn with_detail(n: DataFlowNode, detail: const u8[:]) -> DataFlowNode {
    DataFlowNode { detail: sbuf160(detail), ..n }
}

fn with_share(n: DataFlowNode, share: f32) -> DataFlowNode {
    let clamped: f32 = if is_finite(share) { kui_ui::clamp01(share) } else { 0.0 };
    DataFlowNode { share: clamped, ..n }
}

fn with_icon(n: DataFlowNode, g: kui::Glyph) -> DataFlowNode {
    DataFlowNode { has_icon: true, icon: g, ..n }
}

fn with_brand(n: DataFlowNode, bm: i64) -> DataFlowNode {
    DataFlowNode { brand_mark: bm, ..n }
}

enum DataFlowStatus {
    Running,
    Paused,
    Error,
}

struct DataFlowSnapshot {
    processed: i64 = 0,
    status: DataFlowStatus = DataFlowStatus.Running,
    message: u8[..160] = [],
}

fn snapshot_new(processed: i64, status: DataFlowStatus) -> DataFlowSnapshot {
    DataFlowSnapshot { processed: max(0, processed), status: status, message: [] }
}

fn with_message(s: DataFlowSnapshot, msg: const u8[:]) -> DataFlowSnapshot {
    DataFlowSnapshot { message: sbuf160(msg), ..s }
}

struct DataFlowInspect {
    id: u8[..64] = [],
    emitted: bool = false,
}

struct DataFlowPlaybackChanged {
    paused: bool = false,
    emitted: bool = false,
}

struct DataFlow {
    id_str: const u8[:],
    sources: DataFlowNode[..32] = [],
    core: DataFlowNode = DataFlowNode {},
    destinations: DataFlowNode[..32] = [],
    snapshot: DataFlowSnapshot = DataFlowSnapshot {},
    selected: i64 = -1,
    hovered: i64 = -1,
    paused: bool = false,
    visible: bool = true,
    elapsed: f32 = 0.0,
    last_secs: f64 = -1.0,
    last_inspect: DataFlowInspect = DataFlowInspect {},
    last_playback: DataFlowPlaybackChanged = DataFlowPlaybackChanged {},
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn is_reduced(ui: const kui_ui::Ui&) -> bool {
    kui::disabled_motion() || ui.reduced_motion
}

fn key_activates(ui: const kui_ui::Ui&, eid: u64) -> bool {
    let key_act = ui.is_focused(eid)
        && (ui.key_pressed_named("Return")
            || ui.key_pressed_named("Enter")
            || ui.key_pressed_named("Space")
            || ui.key_pressed_named(" "));
    ui.was_clicked(eid) || (key_act && !ui.was_clicked_keyboard(eid))
}

fn eid_ci(p: u64, name: const u8[:], i: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_child(p, name), i)
}

fn new_flow(
    id_str: const u8[:],
    sources: const DataFlowNode[:],
    core: DataFlowNode,
    destinations: const DataFlowNode[:],
    snapshot: DataFlowSnapshot,
) -> DataFlow {
    var srcs: DataFlowNode[..32] = [];
    var i: i64 = 0;
    while i < sources.len && i < 32 { srcs.push(sources[i]); i += 1; }
    var dsts: DataFlowNode[..32] = [];
    i = 0;
    while i < destinations.len && i < 32 { dsts.push(destinations[i]); i += 1; }
    DataFlow {
        id_str: id_str,
        sources: srcs,
        core: core,
        destinations: dsts,
        snapshot: snapshot,
        selected: -1,
        hovered: -1,
        paused: false,
        visible: true,
        elapsed: 0.0,
        last_secs: -1.0,
        last_inspect: DataFlowInspect {},
        last_playback: DataFlowPlaybackChanged {},
    }
}

fn new(id_str: const u8[:]) -> DataFlow {
    var srcs: DataFlowNode[..32] = [];
    srcs.push(node_new("app", "App"));
    var dsts: DataFlowNode[..32] = [];
    dsts.push(node_new("store", "Warehouse"));
    DataFlow {
        id_str: id_str,
        sources: srcs,
        core: node_new("core", "Transform"),
        destinations: dsts,
        snapshot: snapshot_new(0, DataFlowStatus.Running),
        selected: -1,
        hovered: -1,
        paused: false,
        visible: true,
        elapsed: 0.0,
        last_secs: -1.0,
        last_inspect: DataFlowInspect {},
        last_playback: DataFlowPlaybackChanged {},
    }
}

fn total_nodes(d: const DataFlow&) -> i64 {
    d.sources.len + 1 + d.destinations.len
}

fn node_at(d: const DataFlow&, idx: i64) -> DataFlowNode {
    if idx < d.sources.len {
        return d.sources[idx];
    }
    if idx == d.sources.len {
        return d.core;
    }
    let di = idx - d.sources.len - 1;
    if di >= 0 && di < d.destinations.len {
        return d.destinations[di];
    }
    DataFlowNode {}
}

fn set_snapshot(d: DataFlow&, snap: DataFlowSnapshot) {
    d.snapshot = snap;
}

fn set_nodes(
    d: DataFlow&,
    sources: const DataFlowNode[:],
    core: DataFlowNode,
    destinations: const DataFlowNode[:],
) {
    var sel_id: u8[..64] = [];
    if d.selected >= 0 && d.selected < total_nodes(d) {
        let cur = node_at(d, d.selected);
        let tk = min(cur.id.len, 64);
        if tk > 0 { sel_id.append(cur.id[0..tk]); }
    }
    d.sources.clear();
    var i: i64 = 0;
    while i < sources.len && i < 32 { d.sources.push(sources[i]); i += 1; }
    d.core = core;
    d.destinations.clear();
    i = 0;
    while i < destinations.len && i < 32 { d.destinations.push(destinations[i]); i += 1; }

    d.selected = -1;
    if sel_id.len > 0 {
        let tot = total_nodes(d);
        i = 0;
        while i < tot {
            if node_at(d, i).id == sel_id {
                d.selected = i;
                break;
            }
            i += 1;
        }
    }
    d.hovered = -1;
}

fn set_visible(d: DataFlow&, visible: bool) {
    if d.visible != visible {
        d.visible = visible;
        d.last_secs = -1.0;
    }
}

fn set_paused(d: DataFlow&, paused: bool) {
    if d.paused != paused {
        d.paused = paused;
        d.last_secs = -1.0;
        d.last_playback = DataFlowPlaybackChanged { paused: paused, emitted: true };
    }
}

fn select_node(d: DataFlow&, idx: i64) {
    if d.selected == idx { return; }
    d.selected = idx;
    if idx >= 0 && idx < total_nodes(d) {
        let n = node_at(d, idx);
        var ins = DataFlowInspect { emitted: true, .. };
        let tk = min(n.id.len, 64);
        if tk > 0 { ins.id.append(n.id[0..tk]); }
        d.last_inspect = ins;
    }
}

// Exact Rust chip_rect(width, height, index, count, side) -> (x, y, w, h)
fn chip_rect(width: f32, height: f32, index: i64, count_in: i64, side: i64) -> f32, f32, f32, f32 {
    let count = max(1, count_in);
    let narrow = width > 0.0 && width < 600.0;
    if !narrow {
        let chip_w = kui_ui::clampf(width * 0.21, 148.0, 188.0);
        let core_w = kui_ui::clampf(width * 0.175, 126.0, 152.0);
        let core_h: f32 = 78.0;
        let center_y = height * 0.5 - 14.0;
        if side == 1 {
            return (width - core_w) * 0.5, center_y - core_h * 0.5, core_w, core_h;
        }
        let spread = min(height * 0.29, 112.0);
        let offset: f32 = if count == 1 {
            0.0
        } else {
            ((index as f32) / ((count - 1)) - 0.5) * 2.0 * spread
        };
        let y = center_y + offset - 26.0;
        let x: f32 = if side == 0 { 1.0 } else { width - 1.0 - chip_w };
        return x, y, chip_w, 52.0;
    }
    let core_w = min(120.0, max(88.0, width - 24.0));
    let core_h: f32 = 74.0;
    if side == 1 {
        return (width - core_w) * 0.5, (height - core_h) * 0.5, core_w, core_h;
    }
    let chip_w = max(1.0, width - 2.0 - 8.0 * ((count - 1))) / (count);
    let x = 1.0 + (index) * (chip_w + 8.0);
    let y: f32 = if side == 0 { 1.0 } else { height - 1.0 - 64.0 };
    return x, y, chip_w, 64.0;
}

fn between_pt(ax: f32, ay: f32, bx: f32, by: f32, t: f32, vertical: bool) -> kgpui::Point {
    let k = t * t * (3.0 - 2.0 * t);
    if vertical {
        let y = 1.5 * t * (1.0 - t) + t * t * t;
        return kgpui::Point { x: ax + (bx - ax) * k, y: ay + (by - ay) * y };
    }
    kgpui::Point { x: ax + (bx - ax) * t, y: ay + (by - ay) * k }
}

fn intersects_viewport(b: kui_ui::Bounds, vp_w: f32, vp_h: f32) -> bool {
    b.size.width > 0.0
        && b.size.height > 0.0
        && b.origin.x < vp_w
        && b.origin.y < vp_h
        && b.origin.x + b.size.width > 0.0
        && b.origin.y + b.size.height > 0.0
}

fn render_node_visual(ui: kui_ui::Ui&, node: DataFlowNode, col: kgpui::Hsla) -> kui_ui::El, bool {
    if node.brand_mark == 0 { return kui::brand_mark_el(ui, kui::BrandMark.Supabase, 16.0, col), true; }
    if node.brand_mark == 1 { return kui::brand_mark_el(ui, kui::BrandMark.Stripe, 16.0, col), true; }
    if node.brand_mark == 2 { return kui::brand_mark_el(ui, kui::BrandMark.Slack, 16.0, col), true; }
    if node.has_icon { return kui::glyph_icon(ui, node.icon, 16.0, col), true; }
    return kui_ui::div(ui), false;
}

fn flow_canvas(
    ui: kui_ui::Ui&,
    d: const DataFlow&,
    w: f32,
    h: f32,
    age: f32,
    observed: i64,
    narrow: bool,
    reduced: bool,
    p: kui::Paint,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    let cx0, cy0, cw, ch = chip_rect(w, h, 0, 1, 1);
    let core_mid_x = cx0 + cw * 0.5;
    let core_mid_y = cy0 + ch * 0.5;
    let src_cnt = d.sources.len;
    let dst_cnt = d.destinations.len;

    var side_i: i64 = 0;
    while side_i < 2 {
        let side: i64 = if side_i == 0 { 0 } else { 2 };
        let cnt = if side == 0 { src_cnt } else { dst_cnt };
        var i: i64 = 0;
        while i < cnt {
            let rx, ry, rw, rh = chip_rect(w, h, i, cnt, side);
            let fan: f32 = if cnt <= 1 {
                0.0
            } else {
                ((i as f32) / ((cnt - 1)) - 0.5) * 2.0 * min(14.0, ch * 0.22)
            };

            var ex: f32 = 0.0;
            var ey: f32 = 0.0;
            var kx: f32 = 0.0;
            var ky: f32 = 0.0;
            if narrow {
                ex = rx + rw * 0.5;
                ey = if side == 0 { ry + rh } else { ry };
                kx = core_mid_x + fan;
                ky = if side == 0 { cy0 } else { cy0 + ch };
            } else {
                ex = if side == 0 { rx + rw } else { rx };
                ey = ry + rh * 0.5;
                kx = if side == 0 { cx0 } else { cx0 + cw };
                ky = core_mid_y + fan;
            }
            let ax = if side == 0 { ex } else { kx };
            let ay = if side == 0 { ey } else { ky };
            let zx = if side == 0 { kx } else { ex };
            let zy = if side == 0 { ky } else { ey };

            let node_idx = if side == 0 { i } else { src_cnt + 1 + i };
            let highlighted = observed < 0 || observed == node_idx || observed == src_cnt;
            let alpha: f32 = if highlighted { 0.58 } else { 0.16 };

            var pb = kui_ui::PathBuilder { .. };
            var step: i64 = 0;
            while step <= 30 {
                let pt = between_pt(ax, ay, zx, zy, (step) / 30.0, narrow);
                if step == 0 { pb.move_to(pt); } else { pb.line_to(pt); }
                step += 1;
            }
            pb.stroke_into(dl, 1.25, p.line.blend(p.bright.opacity(alpha)), true);

            // Endpoint socket ring (r=3.3, stroke 1.5, secondary @ 0.38)
            var sock = kui_ui::PathBuilder { .. };
            sock.add_circle(ex, ey, 3.3, 16);
            sock.stroke_into(dl, 1.5, p.secondary.opacity(0.38), true);

            // Flowing packets (static at packet/6 under reduced motion!)
            var pkt: i64 = 0;
            while pkt < 6 {
                let phase: f32 = if reduced {
                    (pkt) / 6.0
                } else {
                    let raw = age / 5.4 + (pkt) / 6.0;
                    raw - floor(raw)
                };
                let serial = (floor(age / 5.4) as i64) * 6 + pkt;
                if side == 0 && phase < 0.5 && src_cnt > 0 && (serial % src_cnt) == i {
                    let local = phase * 2.0;
                    let env = min(1.0, local * 5.0) * min(1.0, (1.0 - local) * 5.0);
                    let pt = between_pt(ax, ay, zx, zy, local, narrow);
                    let col_a = alpha * 0.85 * env;
                    var halo = kui_ui::PathBuilder { .. };
                    halo.add_circle(pt.x, pt.y, 6.5, 14);
                    halo.fill_into(dl, p.bright.opacity(col_a * 0.22));
                    var dot = kui_ui::PathBuilder { .. };
                    dot.add_circle(pt.x, pt.y, 3.2, 12);
                    dot.fill_into(dl, p.bright.opacity(col_a));
                }
                if side == 2 && phase >= 0.5 {
                    let share = kui_ui::clamp01(d.destinations[i].share);
                    let bucket = (((serial * 37 + i * 13) % 100) as f32) / 100.0;
                    if bucket < share {
                        let local = (phase - 0.5) * 2.0;
                        let env = min(1.0, local * 5.0) * min(1.0, (1.0 - local) * 5.0);
                        let pt = between_pt(ax, ay, zx, zy, local, narrow);
                        let col_a = alpha * env;
                        var halo = kui_ui::PathBuilder { .. };
                        halo.add_circle(pt.x, pt.y, 6.5, 14);
                        halo.fill_into(dl, p.bright.opacity(col_a * 0.22));
                        var dot = kui_ui::PathBuilder { .. };
                        dot.add_circle(pt.x, pt.y, 3.2, 12);
                        dot.fill_into(dl, p.bright.opacity(col_a));
                    }
                }
                pkt += 1;
            }
            i += 1;
        }
        side_i += 1;
    }

    kui_ui::canvas_el(ui, w, h, dl.vertices)
}

fn render(d: DataFlow&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let reduced = is_reduced(ui);
    let sid = kui_ui::eid_hash(d.id_str);
    let fig_eid = kui_ui::eid_child(sid, "data-flow-figure");
    let pause_id = kui_ui::eid_child(sid, "data-flow-pause");
    let now = kui_ui::now_secs();

    d.last_inspect.emitted = false;
    d.last_playback.emitted = false;

    let tot = total_nodes(d);

    // Pause button activation (independent of snapshot.status!)
    if key_activates(ui, pause_id) {
        set_paused(d, !d.paused);
    }

    // Keyboard navigation on #data-flow-figure
    if ui.is_focused(fig_eid) && tot > 0 {
        let cur = if d.selected >= 0 && d.selected < tot { d.selected } else { 0 };
        if ui.key_pressed_named("Left") || ui.key_pressed_named("Up") {
            select_node(d, (cur + tot - 1) % tot);
        } else if ui.key_pressed_named("Right") || ui.key_pressed_named("Down") {
            select_node(d, (cur + 1) % tot);
        } else if ui.key_pressed_named("Home") {
            select_node(d, 0);
        } else if ui.key_pressed_named("End") {
            select_node(d, tot - 1);
        } else if ui.key_pressed_named("Escape") {
            select_node(d, -1);
        }
    }

    // Node hovers & clicks
    var next_hov: i64 = -1;
    var ni: i64 = 0;
    while ni < tot {
        let nid = eid_ci(sid, "data-flow-node", ni);
        if ui.is_hovered(nid) { next_hov = ni; }
        if ui.was_clicked(nid) {
            select_node(d, if d.selected == ni { -1 } else { ni });
        }
        ni += 1;
    }
    d.hovered = next_hov;

    let fig_b = ui.bounds_of(fig_eid);
    let on_screen = d.visible && (fig_b.size.width <= 0.0 || intersects_viewport(fig_b, ui.viewport_w, ui.viewport_h));
    let playing = on_screen
        && !d.paused
        && d.snapshot.status == DataFlowStatus.Running
        && (d.sources.len > 0 || d.destinations.len > 0)
        && !reduced;

    if playing {
        if d.last_secs >= 0.0 {
            let dt = kui_ui::clampf((now - d.last_secs) as f32, 0.0, 0.1);
            d.elapsed = d.elapsed + dt;
        }
        d.last_secs = now;
        ui.request_animation_frame();
    } else {
        d.last_secs = now;
    }

    let observed: i64 = if d.hovered >= 0 { d.hovered } else { d.selected };
    let fallback_w = min(888.0, max(200.0, ui.viewport_w - 48.0));
    let stage_w: f32 = if fig_b.size.width > 1.0 { fig_b.size.width } else { fallback_w };
    let narrow = stage_w > 0.0 && stage_w < 600.0;
    let stage_h: f32 = if stage_w <= 0.0 {
        360.0
    } else if narrow {
        kui_ui::clampf(stage_w * 0.97, 400.0, 510.0)
    } else {
        kui_ui::clampf(stage_w * 0.4, 300.0, 400.0)
    };

    let status_lbl: const u8[:] = match d.snapshot.status {
        Running => kui::tr(ui, "Running", "运行中"),
        Paused => kui::tr(ui, "Paused", "已暂停"),
        Error => kui::tr(ui, "Error", "异常"),
    };
    let dot_tone = match d.snapshot.status {
        Running => p.success,
        Paused => p.faint,
        Error => p.danger,
    };

    // Description for #data-flow-figure aria_label
    var desc_buf: u8[>..] = [];
    var si: i64 = 0;
    while si < d.sources.len {
        if si > 0 { desc_buf.append(", "); }
        desc_buf.append(d.sources[si].label);
        si += 1;
    }
    desc_buf.append(" → ");
    desc_buf.append(d.core.label);
    desc_buf.append(" → ");
    var di: i64 = 0;
    while di < d.destinations.len {
        if di > 0 { desc_buf.append(", "); }
        desc_buf.append(d.destinations[di].label);
        di += 1;
    }
    format(desc_buf, ". ", kui::tr(ui, "Status", "状态"), ": ", status_lbl, ". ", kui::tr(ui, "Processed", "已处理"), " ", d.snapshot.processed);

    var stage = kui_ui::div(ui)
        .id_u64(fig_eid)
        .role(kgpui::Role.Group)
        .aria_label(desc_buf)
        .tab_index(0)
        .relative()
        .w_full()
        .h(stage_h)
        .child(flow_canvas(ui, d, stage_w, stage_h, d.elapsed, observed, narrow, reduced, p));

    // Mount all node chips (sources + core + destinations)
    let src_cnt = d.sources.len;
    let dst_cnt = d.destinations.len;
    ni = 0;
    while ni < tot {
        let side: i64 = if ni < src_cnt { 0 } else if ni == src_cnt { 1 } else { 2 };
        let within: i64 = if side == 0 { ni } else if side == 1 { 0 } else { ni - src_cnt - 1 };
        let cnt: i64 = if side == 0 { src_cnt } else if side == 1 { 1 } else { dst_cnt };
        let node = node_at(d, ni);
        let nx, ny, nw, nh = chip_rect(max(1.0, stage_w), stage_h, within, cnt, side);
        let is_core = side == 1;
        let is_sel = d.selected == ni;
        let is_hov = d.hovered == ni;
        let dimmed = observed >= 0 && observed != ni;

        let bdr_c = if is_sel {
            p.line.blend(p.bright.opacity(0.65))
        } else if is_hov {
            p.line.blend(p.bright.opacity(0.45))
        } else if is_core {
            p.line.blend(p.bright.opacity(0.24))
        } else {
            p.line
        };

        let vis_el, has_vis = render_node_visual(ui, node, p.secondary);

        var node_box = kui_ui::div(ui)
            .id_u64(eid_ci(sid, "data-flow-node", ni))
            .role(kgpui::Role.Button)
            .aria_label(str(node.label, " ", node.detail))
            .aria_active_descendant(is_sel)
            .tab_index(-1)
            .absolute()
            .left(nx)
            .top(ny)
            .w(nw)
            .h(nh)
            .rounded(rad)
            .bg(if is_core { p.panel.blend(p.bright.opacity(0.028)) } else { p.panel })
            .border_1()
            .border_color(bdr_c)
            .opacity(if dimmed { 0.5 } else { 1.0 })
            .cursor_pointer()
            .items_center();

        if is_core { node_box = node_box.shadow_sm(); }
        if narrow || is_core {
            node_box = node_box.flex_col().justify_center().gap(5.0).px_pad(if is_core { 12.0 } else { 8.0 });
        } else {
            node_box = node_box.flex_row().gap(10.0).px_pad(14.0);
        }
        if has_vis {
            node_box = node_box.child(kui_ui::div(ui).flex_none().child(vis_el));
        }

        var lbl_el = kui_ui::text_el(ui, node.label)
            .text_size(if narrow && !is_core { 12.0 } else { 14.0 })
            .line_height(if narrow && !is_core { 16.0 } else { 20.0 })
            .font_weight(if is_core { kui_ui::FontWeight.SemiBold } else { kui_ui::FontWeight.Medium })
            .text_color(p.ink)
            .whitespace_nowrap();
        if !is_core {
            lbl_el = lbl_el.min_w(0.0).truncate();
        }
        node_box = node_box.child(lbl_el);

        if !narrow && !is_core && node.meta.len > 0 {
            node_box = node_box.child(
                kui_ui::text_el(ui, node.meta)
                    .flex_none()
                    .text_size(12.0)
                    .line_height(20.0)
                    .text_color(p.faint)
                    .whitespace_nowrap(),
            );
        }
        stage = stage.child(node_box);
        ni += 1;
    }

    // Live processed counter pill backed by AnimatedCounter (13px, wheel_style(1.2, 0.0, SemiBold))
    var counter_pill = kui_ui::div(ui)
        .h(26.0)
        .px_pad(10.0)
        .rounded(rad)
        .bg(p.tray)
        .border_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .gap(6.0)
        .child(kui_ui::div(ui).size(6.0).flex_none().rounded_full().bg(dot_tone));

    if d.snapshot.processed <= COUNTER_CAP {
        let ctr = kui_animated_counter::new("data-flow-counter", d.snapshot.processed)
            .with_size(13.0)
            .with_wheel_style(1.2, 0.0, kui_ui::FontWeight.SemiBold)
            .with_accessibility(false);
        counter_pill = counter_pill.child(
            kui_ui::div(ui)
                .h(16.0)
                .overflow_hidden()
                .flex_row()
                .items_center()
                .child(kui_animated_counter::render_u64(ctr, ui, kui_ui::eid_child(sid, "counter"))),
        );
    } else {
        counter_pill = counter_pill.child(
            kui_ui::text_el(ui, str(d.snapshot.processed))
                .text_size(13.0)
                .font_semibold()
                .text_color(p.ink)
                .whitespace_nowrap(),
        );
    }
    counter_pill = counter_pill.child(
        kui_ui::text_el(ui, kui::tr(ui, "processed", "条已处理"))
            .text_size(12.0)
            .line_height(16.0)
            .text_color(p.secondary)
            .whitespace_nowrap(),
    );

    let cx0, cy0, cw, ch = chip_rect(max(1.0, stage_w), stage_h, 0, 1, 1);
    let pill_in_header = narrow && stage_w < 380.0;
    if !narrow {
        stage = stage.child(
            kui_ui::div(ui)
                .absolute()
                .left(0.0)
                .right(0.0)
                .top(cy0 + ch + 10.0)
                .flex_row()
                .justify_center()
                .child(counter_pill),
        );
    } else if !pill_in_header {
        stage = stage.child(
            kui_ui::div(ui)
                .absolute()
                .left(cx0 + cw + 10.0)
                .top(cy0 + (ch - 26.0) * 0.5)
                .child(counter_pill),
        );
    }

    var details_buf: u8[..160] = [];
    if observed >= 0 && observed < tot {
        let on = node_at(d, observed);
        if on.detail.len > 0 { details_buf.append(on.detail[0..min(on.detail.len, 160)]); }
        else { details_buf.append(on.label[0..min(on.label.len, 160)]); }
    } else {
        let hint = kui::tr(ui, "Select a node to inspect", "选择节点查看说明");
        details_buf.append(hint[0..min(hint.len, 160)]);
    }
    let details_str: const u8[:] = details_buf;

    var header_right = kui_ui::div(ui).flex_row().items_center().gap(8.0);
    if pill_in_header {
        header_right = header_right.child(counter_pill);
    }
    header_right = header_right.child(
        kui_ui::text_el(ui, status_lbl).text_size(12.0).line_height(17.0).text_color(p.secondary).whitespace_nowrap(),
    );

    let pause_lbl = if d.paused {
        kui::tr(ui, "Resume animation", "继续动画")
    } else {
        kui::tr(ui, "Pause animation", "暂停动画")
    };

    var card = kui_ui::div(ui)
        .w_full()
        .max_w(920.0)
        .p(16.0)
        .rounded(rad)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(8.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .flex_wrap()
                .items_center()
                .justify_between()
                .gap(8.0)
                .child(kui_ui::text_el(ui, kui::tr(ui, "Data flow", "数据流")).text_size(15.0).line_height(20.0).font_semibold().text_color(p.ink))
                .child(header_right),
        )
        .child(stage)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .flex_wrap()
                .items_center()
                .justify_between()
                .gap(8.0)
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w(0.0)
                        .child(kui_ui::text_el(ui, details_str).text_size(14.0).line_height(20.0).text_color(p.secondary)),
                )
                .child(
                    kui_ui::div(ui)
                        .id_u64(pause_id)
                        .role(kgpui::Role.Button)
                        .aria_label(pause_lbl)
                        .aria_toggled(if d.paused { kgpui::Toggled.True } else { kgpui::Toggled.False })
                        .tab_index(0)
                        .h(36.0)
                        .px_pad(10.0)
                        .flex_none()
                        .rounded(rad)
                        .border_1()
                        .border_color(p.line)
                        .bg(p.panel)
                        .hover_bg(p.hover)
                        .flex_row()
                        .items_center()
                        .cursor_pointer()
                        .child(kui_ui::text_el(ui, pause_lbl).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap()),
                ),
        );

    if d.snapshot.message.len > 0 {
        card = card.child(
            kui_ui::text_el(ui, d.snapshot.message).text_size(12.0).line_height(17.0).text_color(p.secondary),
        );
    }

    card
}

// --- Story demo wrapper (matching charts.rs Content::DataFlow) ---

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let reduced = is_reduced(ui);
    let sid = kui_ui::eid_hash("data-flow-demo");
    let sim_id = kui_ui::eid_hash("flow-simulate");

    var processed: i64 = 12480;
    var paused = false;
    var sim_error = false;
    var selected: i64 = -1;
    var elapsed: f32 = 0.0;
    var last_secs: f64 = -1.0;

    {
        let st .= ui.state_of(sid);
        if !st.initialized {
            st.initialized = true;
            st.int_val = 12480;
            st.bool_val = false;
            st.float_val = 0.0;
            st.float_val2 = -1.0;
            st.clock.start_secs = -1.0;
        } else {
            processed = st.int_val;
            paused = st.bool_val;
            elapsed = st.float_val;
            let raw = st.float_val2 as i64;
            sim_error = raw >= 100;
            selected = if sim_error { raw - 101 } else { raw };
            last_secs = st.clock.start_secs;
        }
    }

    if key_activates(ui, sim_id) {
        sim_error = !sim_error;
    }

    // Host demo stream tick (increments processed every 1.5s while running & not errored)
    let now = kui_ui::now_secs();
    if !sim_error && !paused && !reduced && last_secs >= 0.0 {
        let dt = kui_ui::clampf((now - last_secs) as f32, 0.0, 0.1);
        let prev_tick = floor(elapsed / 1.5) as i64;
        let next_tick = floor((elapsed + dt) / 1.5) as i64;
        if next_tick > prev_tick {
            processed += next_tick - prev_tick;
        }
    }

    let sources: DataFlowNode[3] = [
        node_new("app", kui::tr(ui, "App", "应用"))
            .with_detail(kui::tr(ui, "Application events", "应用事件"))
            .with_icon(kui::Glyph.Monitor),
        node_new("db", kui::tr(ui, "Database", "数据库"))
            .with_detail(kui::tr(ui, "Database changes", "数据库变更"))
            .with_brand(0),
        node_new("events", kui::tr(ui, "Events", "事件"))
            .with_detail(kui::tr(ui, "Incoming events", "外部事件"))
            .with_brand(1),
    ];
    let core = node_new("transform", kui::tr(ui, "Transform", "处理"))
        .with_icon(kui::Glyph.Settings);
    let dests: DataFlowNode[3] = [
        node_new("warehouse", kui::tr(ui, "Warehouse", "数据仓库"))
            .with_icon(kui::Glyph.Folder),
        node_new("dashboard", kui::tr(ui, "Dashboard", "仪表盘"))
            .with_icon(kui::Glyph.FolderKanban),
        node_new("alerts", kui::tr(ui, "Alerts", "告警"))
            .with_share(0.34)
            .with_brand(2),
    ];

    let snap = if sim_error {
        snapshot_new(processed, DataFlowStatus.Error)
            .with_message(kui::tr(ui, "Simulated source error", "模拟来源异常"))
    } else {
        snapshot_new(processed, DataFlowStatus.Running)
    };

    var d = new_flow("data-flow-demo", sources, core, dests, snap);
    d.paused = paused;
    d.selected = selected;
    d.elapsed = elapsed;
    d.last_secs = last_secs;

    let card = render(d, ui);

    {
        let st .= ui.state_of(sid);
        st.int_val = processed;
        st.bool_val = d.paused;
        st.float_val = d.elapsed;
        st.float_val2 = if sim_error { (d.selected + 101) } else { d.selected };
        st.clock.start_secs = d.last_secs;
    }

    let sim_lbl = if sim_error {
        kui::tr(ui, "Recover source", "恢复来源")
    } else {
        kui::tr(ui, "Simulate source error", "模拟来源异常")
    };

    kui_ui::div(ui)
        .w_full()
        .max_w(920.0)
        .flex_col()
        .items_center()
        .gap(12.0)
        .child(card)
        .child(
            kui_ui::div(ui)
                .id_u64(sim_id)
                .role(kgpui::Role.Button)
                .aria_label(sim_lbl)
                .tab_index(0)
                .h(34.0)
                .px_pad(12.0)
                .rounded(rad)
                .border_1()
                .border_color(p.line)
                .bg(p.panel)
                .hover_bg(p.hover)
                .flex_row()
                .items_center()
                .cursor_pointer()
                .child(kui_ui::text_el(ui, sim_lbl).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap()),
        )
}
