// Sunburst: hierarchical radial chart with drilldown, breadcrumbs, side legend, and tooltips.
// Source-to-source pure-K translation of upstream `registry/src/components/sunburst.rs`
// and `apps/story/src/extra_story/charts.rs`.

namespace kui_sunburst;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.draw;
import engine.path;
import engine.text;
import engine.state;
import engine.element;
import foundation.theme;
import foundation.init;
import primitives.control;
import primitives.family;
import components.animated_counter;

const PI_F: f32 = 3.141592653589793;
const TAU_F: f32 = 6.283185307179586;
const F32_MAX_F64: f64 = 3.4028234663852886e38;
const COUNTER_CAP: f64 = 1000000000000.0;

struct SunburstNode {
    id: u8[..64],
    label: u8[..64],
    value: f32,
    color: kgpui::Hsla,
    parent: i64, // -1 for root
    depth: i64,
}

fn node_new(
    id: const u8[:],
    label: const u8[:],
    value: f32,
    color: kgpui::Hsla,
    parent: i64 = -1,
    depth: i64 = 0,
) -> SunburstNode {
    var nid: u8[..64] = [];
    let ilen = min(id.len, 64);
    if ilen > 0 { nid.append(id[0..ilen]); }
    var nlbl: u8[..64] = [];
    let llen = min(label.len, 64);
    if llen > 0 { nlbl.append(label[0..llen]); }
    SunburstNode {
        id: nid,
        label: nlbl,
        value: value,
        color: color,
        parent: parent,
        depth: depth,
    }
}

struct SunburstFocus {
    id: u8[..64] = [],
    path: u8[..256] = [],
    value: f32 = 0.0,
    emitted: bool = false,
}

struct Pose {
    start_a: f32 = 0.0,
    end_a: f32 = 0.0,
    inner_r: f32 = 0.0,
    outer_r: f32 = 0.0,
}

struct ArcItem {
    node_idx: i64,
    ring_level: i64,
    value: f32,
    share: f32,
    start_a: f32,
    end_a: f32,
    inner_r: f32,
    outer_r: f32,
    color: kgpui::Hsla,
}

struct Sunburst {
    id: const u8[:],
    title: const u8[:],
    subtitle: const u8[:],
    prefix: const u8[:],
    suffix: const u8[:],
    decimals: i64,
    max_depth: i64,
    focus_node: i64,  // index into nodes array (0 = root)
    active_node: i64, // hovered or keyboard-selected node index (-1 = none)
    period: i64,      // demo period index (0 = Aug, 1 = Sep)
    visible: bool,
    last_focus: SunburstFocus,
}

fn new(id: const u8[:], title: const u8[:]) -> Sunburst {
    Sunburst {
        id: id,
        title: title,
        subtitle: "",
        prefix: "",
        suffix: "",
        decimals: 0,
        max_depth: 3,
        focus_node: 0,
        active_node: -1,
        period: 1,
        visible: true,
        last_focus: SunburstFocus {},
    }
}

fn with_depth(sb: Sunburst, depth: i64) -> Sunburst {
    let clamped = max(1, min(8, depth));
    Sunburst { max_depth: clamped, ..sb }
}

fn with_value_format(sb: Sunburst, prefix: const u8[:], suffix: const u8[:], decimals: i64) -> Sunburst {
    let clamped = max(0, min(6, decimals));
    Sunburst { prefix: prefix, suffix: suffix, decimals: clamped, ..sb }
}

fn set_header(sb: Sunburst&, subtitle: const u8[:]) {
    sb.subtitle = subtitle;
}

fn set_visible(sb: Sunburst&, visible: bool) {
    sb.visible = visible;
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn is_reduced(ui: const kui_ui::Ui&) -> bool {
    kui::disabled_motion() || ui.reduced_motion
}

fn intersects_viewport(b: kui_ui::Bounds, vp_w: f32, vp_h: f32) -> bool {
    b.size.width > 0.0
        && b.size.height > 0.0
        && b.origin.x < vp_w
        && b.origin.y < vp_h
        && b.origin.x + b.size.width > 0.0
        && b.origin.y + b.size.height > 0.0
}

fn format_scientific_2e(prefix: const u8[:], value: f64, suffix: const u8[:]) -> u8[>..] {
    var out: u8[>..] = [];
    out.append(prefix);
    if !is_finite(value) || value == 0.0 {
        out.append("0.00e0");
        out.append(suffix);
        return out;
    }
    var mag = abs(value);
    if value < 0.0 { out.push('-'); }
    var exp_i: i64 = 0;
    while mag >= 10.0 && exp_i < 310 {
        mag /= 10.0;
        exp_i += 1;
    }
    while mag > 0.0 && mag < 1.0 && exp_i > -310 {
        mag *= 10.0;
        exp_i -= 1;
    }
    var scaled = round(mag * 100.0) as i64;
    if scaled >= 1000 {
        scaled = scaled / 10;
        exp_i += 1;
    }
    let whole = scaled / 100;
    let frac = scaled % 100;
    let d1 = frac / 10;
    let d2 = frac % 10;
    format(out, whole, ".", d1, d2, "e", exp_i);
    out.append(suffix);
    out
}

fn format_value(prefix: const u8[:], value: f64, suffix: const u8[:], decimals: i64) -> u8[>..] {
    var out: u8[>..] = [];
    if !is_finite(value) {
        out.append(prefix);
        out.append("0");
        out.append(suffix);
        return out;
    }
    let dec = max(0, min(6, decimals));
    if abs(value) > 9007199254740992.0 {
        return format_scientific_2e(prefix, value, suffix);
    }
    out.append(prefix);
    if value < 0.0 { out.push('-'); }
    let mag = abs(value);
    var scale: f64 = 1.0;
    var k: i64 = 0;
    while k < dec {
        scale *= 10.0;
        k += 1;
    }
    let whole_f = floor(mag);
    let rem = mag - whole_f;
    var frac_i = round(rem * scale) as i64;
    let div_i = scale as i64;
    var carry: f64 = 0.0;
    if dec == 0 {
        if rem >= 0.5 { carry = 1.0; }
        frac_i = 0;
    } else if frac_i >= div_i {
        frac_i -= div_i;
        carry = 1.0;
    }
    let whole_i = (whole_f + carry) as i64;
    format(out, whole_i);
    if dec > 0 {
        out.push('.');
        let fstr = str(frac_i);
        var z_pad = dec - fstr.len;
        while z_pad > 0 {
            out.push('0');
            z_pad -= 1;
        }
        out.append(fstr);
    }
    out.append(suffix);
    out
}

fn format_pct1(share: f32) -> u8[>..] {
    var out: u8[>..] = [];
    let pct10 = round(max(0.0, share) * 1000.0) as i64;
    format(out, pct10 / 10, ".", pct10 % 10, "%");
    out
}

fn compute_totals(nodes: const SunburstNode[:]) -> f64[>..] {
    let n = nodes.len;
    var totals: f64[>..] = [];
    var has_child: i64[>..] = [];
    var i: i64 = 0;
    while i < n {
        totals.push(0.0);
        has_child.push(0);
        i += 1;
    }
    i = 0;
    while i < n {
        if nodes[i].parent >= 0 && nodes[i].parent < n {
            has_child[nodes[i].parent] = 1;
        }
        i += 1;
    }
    i = n - 1;
    while i >= 0 {
        if has_child[i] == 0 {
            let v = nodes[i].value;
            if is_finite(v) && v > 0.0 {
                totals[i] = v;
            } else {
                totals[i] = 0.0;
            }
        }
        let par = nodes[i].parent;
        if par >= 0 && par < n {
            totals[par] = totals[par] + totals[i];
        }
        i -= 1;
    }
    totals
}

fn subtree_depth(nodes: const SunburstNode[:], root_idx: i64) -> i64 {
    let n = nodes.len;
    if root_idx < 0 || root_idx >= n { return 0; }
    let root_d = nodes[root_idx].depth;
    var max_d: i64 = 0;
    var i: i64 = 0;
    while i < n {
        var cur = i;
        var is_desc = false;
        var hops: i64 = 0;
        while cur >= 0 && cur < n && hops <= n {
            if cur == root_idx {
                is_desc = true;
                break;
            }
            cur = nodes[cur].parent;
            hops += 1;
        }
        if is_desc {
            let rel = nodes[i].depth - root_d;
            if rel > max_d { max_d = rel; }
        }
        i += 1;
    }
    max_d
}

recursive fn partition_subtree(
    nodes: const SunburstNode[:],
    totals: const f64[:],
    node_idx: i64,
    rel_depth: i64,
    max_d: i64,
    start_a: f32,
    end_a: f32,
    out: ArcItem[>..]& ,
) {
    if rel_depth >= max_d { return; }
    if node_idx < 0 || node_idx >= nodes.len { return; }
    let par_total = totals[node_idx];
    if par_total <= 0.0 || !is_finite(par_total) { return; }
    let ring = (1.0 - 0.36) / (max(1, max_d) as f32);
    var ang = start_a;
    var i: i64 = 0;
    while i < nodes.len {
        if nodes[i].parent == node_idx {
            let v = totals[i];
            if v > 0.0 && is_finite(v) {
                let share = (v / par_total) as f32;
                let next_a = ang + (end_a - start_a) * share;
                let val_f32 = (if v > F32_MAX_F64 { F32_MAX_F64 } else { v }) as f32;
                out.push(ArcItem {
                    node_idx: i,
                    ring_level: rel_depth,
                    value: val_f32,
                    share: share,
                    start_a: ang,
                    end_a: next_a,
                    inner_r: 0.36 + (rel_depth) * ring,
                    outer_r: 0.36 + ((rel_depth + 1)) * ring,
                    color: nodes[i].color,
                });
                partition_subtree(nodes, totals, i, rel_depth + 1, max_d, ang, next_a, out);
                ang = next_a;
            }
        }
        i += 1;
    }
}

fn find_children(nodes: const SunburstNode[:], parent_idx: i64) -> i64[>..] {
    var out: i64[>..] = [];
    var i: i64 = 0;
    while i < nodes.len {
        if nodes[i].parent == parent_idx {
            out.push(i);
        }
        i += 1;
    }
    out
}

fn build_breadcrumb_path(nodes: const SunburstNode[:], target_idx: i64) -> u8[..256] {
    var rev: i64[>..] = [];
    var cur = target_idx;
    var hops: i64 = 0;
    while cur >= 0 && cur < nodes.len && hops <= nodes.len {
        rev.push(cur);
        cur = nodes[cur].parent;
        hops += 1;
    }
    var out: u8[..256] = [];
    var i = rev.len - 1;
    while i >= 0 {
        if out.len > 0 && out.len + 3 < 256 {
            out.append(" / ");
        }
        let lbl = nodes[rev[i]].label;
        let take = min(lbl.len, 256 - out.len);
        if take > 0 { out.append(lbl[0..take]); }
        i -= 1;
    }
    out
}

fn set_focus(sb: Sunburst&, nodes: const SunburstNode[:], totals: const f64[:], next_idx: i64) {
    if next_idx < 0 || next_idx >= nodes.len { return; }
    if sb.focus_node == next_idx { return; }
    sb.focus_node = next_idx;
    sb.active_node = -1;
    let tv = totals[next_idx];
    let val_f32 = (if tv > F32_MAX_F64 { F32_MAX_F64 } else { tv }) as f32;
    sb.last_focus = SunburstFocus {
        id: nodes[next_idx].id,
        path: build_breadcrumb_path(nodes, next_idx),
        value: val_f32,
        emitted: true,
    };
}

fn back(sb: Sunburst&, nodes: const SunburstNode[:], totals: const f64[:]) {
    if sb.focus_node >= 0 && sb.focus_node < nodes.len {
        let par = nodes[sb.focus_node].parent;
        if par >= 0 {
            set_focus(sb, nodes, totals, par);
        }
    }
}

fn set_root_preserve_focus(
    sb: Sunburst&,
    old_nodes: const SunburstNode[:],
    new_nodes: const SunburstNode[:],
) {
    if new_nodes.len == 0 {
        sb.focus_node = 0;
        sb.active_node = -1;
        return;
    }
    // Extract id chain from old root -> old focus
    var rev: i64[>..] = [];
    var cur = sb.focus_node;
    var hops: i64 = 0;
    while cur >= 0 && cur < old_nodes.len && hops <= old_nodes.len {
        rev.push(cur);
        cur = old_nodes[cur].parent;
        hops += 1;
    }
    var mapped: i64 = 0;
    var k = rev.len - 2; // skip root
    while k >= 0 {
        let wanted = old_nodes[rev[k]].id;
        var found: i64 = -1;
        var j: i64 = 0;
        while j < new_nodes.len {
            if new_nodes[j].parent == mapped && new_nodes[j].id == wanted {
                found = j;
                break;
            }
            j += 1;
        }
        if found < 0 { break; }
        mapped = found;
        k -= 1;
    }
    sb.focus_node = mapped;
    sb.active_node = -1;
}

fn table_row_text(nodes: const SunburstNode[:], totals: const f64[:], idx: i64) -> u8[>..] {
    let path_s = build_breadcrumb_path(nodes, idx);
    let val = totals[idx];
    let par = nodes[idx].parent;
    let par_tot = if par >= 0 && par < nodes.len { totals[par] } else { val };
    let share = if par_tot > 0.0 { (val / par_tot) * 100.0 } else { 0.0 };
    let val_s = format_value("", val, "", 0);
    let sh10 = round(share * 10.0) as i64;
    str(path_s, " · ", val_s, " · ", sh10 / 10, ".", sh10 % 10, "%")
}

fn lerp_f32(a: f32, b: f32, t: f32) -> f32 {
    a + (b - a) * t
}

fn key_activates(ui: const kui_ui::Ui&, eid: u64) -> bool {
    let key_act = ui.is_focused(eid)
        && (ui.key_pressed_named("Return")
            || ui.key_pressed_named("Enter")
            || ui.key_pressed_named("Space")
            || ui.key_pressed_named(" "));
    ui.was_clicked(eid) || (key_act && !ui.was_clicked_keyboard(eid))
}

fn render_sunburst(
    sb: Sunburst&,
    ui: kui_ui::Ui&,
    nodes: const SunburstNode[:],
    period_labels: const (const u8[:])[:],
) -> kui_ui::El {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let dark = p.panel.l < 0.5;
    let reduced = is_reduced(ui);
    let base = kui_ui::eid_hash(sb.id);
    let card_id = kui_ui::eid_child(base, "card");
    let graph_id = kui_ui::eid_child(base, "sunburst");
    let center_id = kui_ui::eid_child(base, "center");
    let tip_state_id = kui_ui::eid_child(base, "tip-slide");
    let focus_state_id = kui_ui::eid_child(base, "focus-track");

    sb.last_focus.emitted = false;
    if nodes.len == 0 {
        return kui_ui::div(ui)
            .id_u64(card_id)
            .w_full()
            .max_w(640.0)
            .p(24.0)
            .rounded(rad)
            .bg(p.panel)
            .border_1()
            .border_color(p.line)
            .child(kui_ui::text_el(ui, kui::tr(ui, "No data yet", "暂无数据")).text_size(12.0).text_color(p.secondary));
    }

    if sb.focus_node < 0 || sb.focus_node >= nodes.len {
        sb.focus_node = 0;
    }

    let totals = compute_totals(nodes);

    // Pre-click/keyboard checks against previous frame's focus_root
    let prev_focus = sb.focus_node;
    let prev_children = find_children(nodes, prev_focus);

    // Build breadcrumb chain for previous focus
    var rev_crumbs0: i64[>..] = [];
    var cur0 = prev_focus;
    while cur0 >= 0 && cur0 < nodes.len {
        rev_crumbs0.push(cur0);
        cur0 = nodes[cur0].parent;
    }
    var crumbs0: i64[>..] = [];
    var i: i64 = rev_crumbs0.len - 1;
    while i >= 0 {
        crumbs0.push(rev_crumbs0[i]);
        i -= 1;
    }

    // Breadcrumb activation
    i = 0;
    while i < crumbs0.len {
        let cid = kui_ui::eid_index(kui_ui::eid_child(base, "sunburst-crumb"), i);
        if key_activates(ui, cid) {
            set_focus(sb, nodes, totals, crumbs0[i]);
        }
        i += 1;
    }

    // Legend row activation (drills into any node including leaf nodes, matching Rust set_focus)
    i = 0;
    while i < prev_children.len {
        let lid = kui_ui::eid_index(kui_ui::eid_child(base, "sunburst-legend"), i);
        if key_activates(ui, lid) {
            set_focus(sb, nodes, totals, prev_children[i]);
        }
        i += 1;
    }

    // Center back activation
    if key_activates(ui, center_id) && nodes[prev_focus].parent >= 0 {
        back(sb, nodes, totals);
    }

    // Compute layout partition for current focus
    let focus_root = sb.focus_node;
    let total = totals[focus_root];
    let empty = total <= 0.0;
    let depth_avail = max(1, min(sb.max_depth, subtree_depth(nodes, focus_root)));
    var arcs: ArcItem[>..] = [];
    partition_subtree(nodes, totals, focus_root, 0, depth_avail, -PI_F * 0.5, TAU_F - PI_F * 0.5, arcs);

    // Track focus entry & keyboard navigation on #sunburst
    let graph_focused = ui.is_focused(graph_id);
    var was_focused = false;
    {
        let fs .= ui.state_of(focus_state_id);
        was_focused = fs.bool_val;
        fs.bool_val = graph_focused;
    }
    if graph_focused && !was_focused && sb.active_node < 0 && arcs.len > 0 {
        sb.active_node = arcs[0].node_idx;
    }

    if graph_focused {
        let k_left = ui.key_pressed_named("Left");
        let k_right = ui.key_pressed_named("Right");
        let k_down = ui.key_pressed_named("Down");
        let k_up = ui.key_pressed_named("Up");
        let k_enter = ui.key_pressed_named("Return")
            || ui.key_pressed_named("Enter")
            || ui.key_pressed_named("Space")
            || ui.key_pressed_named(" ");
        let k_back = ui.key_pressed_named("Escape") || ui.key_pressed_named("Backspace");

        if sb.active_node < 0 && (k_left || k_right || k_up || k_down) {
            if arcs.len > 0 {
                sb.active_node = arcs[0].node_idx;
            }
        } else if k_left || k_right {
            var cur_act = sb.active_node;
            if cur_act < 0 && arcs.len > 0 { cur_act = arcs[0].node_idx; }
            if cur_act >= 0 && cur_act < nodes.len {
                let par = nodes[cur_act].parent;
                let sibs = find_children(nodes, par);
                if sibs.len > 0 {
                    var pos: i64 = 0;
                    var si: i64 = 0;
                    while si < sibs.len {
                        if sibs[si] == cur_act { pos = si; break; }
                        si += 1;
                    }
                    let next_pos = if k_right { (pos + 1) % sibs.len } else { (pos + sibs.len - 1) % sibs.len };
                    sb.active_node = sibs[next_pos];
                }
            }
        } else if k_down {
            if sb.active_node >= 0 && sb.active_node < nodes.len {
                let ch = find_children(nodes, sb.active_node);
                if ch.len > 0 {
                    sb.active_node = ch[0];
                }
            }
        } else if k_up {
            if sb.active_node >= 0 && sb.active_node < nodes.len {
                let par = nodes[sb.active_node].parent;
                if par >= 0 && par != focus_root && nodes[par].depth > nodes[focus_root].depth {
                    sb.active_node = par;
                }
            }
        } else if k_enter {
            let tgt = if sb.active_node >= 0 {
                sb.active_node
            } else if arcs.len > 0 {
                arcs[0].node_idx
            } else {
                -1
            };
            if tgt >= 0 {
                set_focus(sb, nodes, totals, tgt);
            }
        } else if k_back {
            back(sb, nodes, totals);
        }
    }

    // Recompute if keyboard changed focus_node
    let focus_root_final = sb.focus_node;
    let total_final = totals[focus_root_final];
    let empty_final = total_final <= 0.0;
    let focus_children = find_children(nodes, focus_root_final);
    if focus_root_final != focus_root {
        arcs.resize(0);
        let d2 = max(1, min(sb.max_depth, subtree_depth(nodes, focus_root_final)));
        partition_subtree(nodes, totals, focus_root_final, 0, d2, -PI_F * 0.5, TAU_F - PI_F * 0.5, arcs);
    }

    // Build current breadcrumb chain root -> ... -> focus_root_final
    var rev_crumbs: i64[>..] = [];
    var cur = focus_root_final;
    while cur >= 0 && cur < nodes.len {
        rev_crumbs.push(cur);
        cur = nodes[cur].parent;
    }
    var crumbs: i64[>..] = [];
    i = rev_crumbs.len - 1;
    while i >= 0 {
        crumbs.push(rev_crumbs[i]);
        i -= 1;
    }

    // Ring pointer hit testing
    let grect = ui.bounds_of(graph_id);
    let on_screen = sb.visible && (grect.size.width <= 0.0 || intersects_viewport(grect, ui.viewport_w, ui.viewport_h));
    var ptr_x: f32 = 0.0;
    var ptr_y: f32 = 0.0;
    var has_ptr = false;
    var picked_arc: i64 = -1;
    if grect.size.width > 10.0 && grect.size.height > 10.0 && (ui.is_hovered(graph_id) || ui.was_clicked_pointer(graph_id)) {
        ptr_x = ui.mouse_pos.x - grect.origin.x;
        ptr_y = ui.mouse_pos.y - grect.origin.y;
        has_ptr = true;
        let radius = min(grect.size.width, grect.size.height) * 0.5;
        let dx = ptr_x - grect.size.width * 0.5;
        let dy = ptr_y - grect.size.height * 0.5;
        let dist = sqrt(dx * dx + dy * dy);
        let r_norm = dist / max(1.0, radius);
        var ang = atan2(dy, dx);
        if ang < -PI_F * 0.5 { ang += TAU_F; }
        var ai: i64 = 0;
        while ai < arcs.len {
            let a = arcs[ai];
            if r_norm >= a.inner_r && r_norm <= a.outer_r && ang >= a.start_a && ang <= a.end_a {
                picked_arc = ai;
                break;
            }
            ai += 1;
        }
        if picked_arc >= 0 {
            sb.active_node = arcs[picked_arc].node_idx;
            if ui.was_clicked_pointer(graph_id) {
                set_focus(sb, nodes, totals, arcs[picked_arc].node_idx);
                // Recompute arcs immediately so frame reflects new drilldown
                arcs.resize(0);
                let d3 = max(1, min(sb.max_depth, subtree_depth(nodes, sb.focus_node)));
                partition_subtree(nodes, totals, sb.focus_node, 0, d3, -PI_F * 0.5, TAU_F - PI_F * 0.5, arcs);
                picked_arc = -1;
            }
        } else if ui.was_clicked_pointer(graph_id) && dist < min(grect.size.width, grect.size.height) * 0.12 && nodes[sb.focus_node].parent >= 0 {
            back(sb, nodes, totals);
            arcs.resize(0);
            let d3 = max(1, min(sb.max_depth, subtree_depth(nodes, sb.focus_node)));
            partition_subtree(nodes, totals, sb.focus_node, 0, d3, -PI_F * 0.5, TAU_F - PI_F * 0.5, arcs);
        } else if !graph_focused {
            sb.active_node = -1;
        }
    } else {
        var leg_hov: i64 = -1;
        i = 0;
        while i < focus_children.len {
            let lid = kui_ui::eid_index(kui_ui::eid_child(base, "sunburst-legend"), i);
            if ui.is_hovered(lid) {
                leg_hov = focus_children[i];
                break;
            }
            i += 1;
        }
        if leg_hov >= 0 {
            sb.active_node = leg_hov;
        } else if !graph_focused {
            sb.active_node = -1;
        }
    }

    // Reconcile final focus data in case pointer click drilled in/out
    let cur_root = sb.focus_node;
    let cur_total = totals[cur_root];
    let cur_empty = cur_total <= 0.0;
    let cur_children = find_children(nodes, cur_root);
    if cur_root != focus_root_final {
        rev_crumbs.resize(0);
        cur = cur_root;
        while cur >= 0 && cur < nodes.len {
            rev_crumbs.push(cur);
            cur = nodes[cur].parent;
        }
        crumbs.resize(0);
        i = rev_crumbs.len - 1;
        while i >= 0 {
            crumbs.push(rev_crumbs[i]);
            i -= 1;
        }
    }

    // Card width measurement & responsive ring sizing (exact Rust formula)
    let card_b = ui.bounds_of(card_id);
    let measured_card = card_b.size.width;
    let estimated_card: f32 = if measured_card > 0.0 {
        measured_card
    } else {
        kui_ui::clampf(ui.viewport_w - 40.0, 240.0, 640.0)
    };
    let side_by_side = estimated_card >= 520.0;
    let inner_w = max(180.0, estimated_card - 50.0);
    let ring_size: f32 = if side_by_side {
        kui_ui::clampf(round(inner_w * 0.47), 220.0, 280.0)
    } else {
        kui_ui::clampf(inner_w, 200.0, 300.0)
    };

    // Animate per-arc motion slides (0.9s on first layout, 0.62s on transitions)
    let anim_root_id = kui_ui::eid_child(base, "arc-epoch");
    var first_layout = false;
    var layout_epoch: i64 = 0;
    {
        let ae .= ui.state_of(anim_root_id);
        if !ae.initialized {
            ae.initialized = true;
            ae.int_val = cur_root;
            ae.float_val = cur_total as f32;
            first_layout = true;
        } else if ae.int_val != cur_root || abs(ae.float_val - (cur_total as f32)) > 0.01 {
            ae.int_val = cur_root;
            ae.float_val = cur_total as f32;
            ae.float_val2 = ae.float_val2 + 1.0;
        }
        layout_epoch = ae.float_val2 as i64;
    }

    var poses: Pose[>..] = [];
    var any_anim = false;
    var ai: i64 = 0;
    while ai < arcs.len {
        let item = arcs[ai];
        let arc_eid = kui_ui::eid_child(base, nodes[item.node_idx].id);
        let dur: f32 = if first_layout { 0.9 } else { 0.62 };
        var prog: f32 = 1.0;
        var from_s = item.start_a;
        var from_e = item.start_a;
        var from_in = item.inner_r;
        var from_out = item.inner_r;
        {
            let as_st .= ui.state_of(arc_eid);
            if !as_st.initialized {
                as_st.initialized = true;
                as_st.int_val = layout_epoch;
                as_st.float_val = item.start_a;
                as_st.float_val2 = item.start_a;
                as_st.scroll_x = item.inner_r;
                as_st.scroll_y = item.inner_r;
                as_st.primary_slide = kui_ui::slide_new(if reduced { 1.0 } else { 0.0 });
                as_st.primary_slide.duration(1.0, dur, reduced);
            } else if as_st.int_val != layout_epoch {
                let cur_t, _ = as_st.primary_slide.value(reduced);
                let ct = kui_ui::clamp01(cur_t);
                as_st.float_val = lerp_f32(as_st.float_val, item.start_a, ct);
                as_st.float_val2 = lerp_f32(as_st.float_val2, item.end_a, ct);
                as_st.scroll_x = lerp_f32(as_st.scroll_x, item.inner_r, ct);
                as_st.scroll_y = lerp_f32(as_st.scroll_y, item.outer_r, ct);
                as_st.int_val = layout_epoch;
                as_st.primary_slide.reset(if reduced { 1.0 } else { 0.0 });
                as_st.primary_slide.duration(1.0, 0.62, reduced);
            }
            from_s = as_st.float_val;
            from_e = as_st.float_val2;
            from_in = as_st.scroll_x;
            from_out = as_st.scroll_y;
            let pv, mov = as_st.primary_slide.value(reduced);
            prog = kui_ui::clamp01(pv);
            if mov && on_screen { any_anim = true; }
        }
        poses.push(Pose {
            start_a: lerp_f32(from_s, item.start_a, prog),
            end_a: lerp_f32(from_e, item.end_a, prog),
            inner_r: lerp_f32(from_in, item.inner_r, prog),
            outer_r: lerp_f32(from_out, item.outer_r, prog),
        });
        ai += 1;
    }

    // Build annular wedge geometry + collect in-arc horizontal labels
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let radius = ring_size * 0.5 - 2.0;
    let cx = ring_size * 0.5;
    let cy = ring_size * 0.5;

    var label_idx: i64[>..] = [];
    var label_x: f32[>..] = [];
    var label_y: f32[>..] = [];
    var label_col: kgpui::Hsla[>..] = [];

    ai = 0;
    while ai < arcs.len {
        let item = arcs[ai];
        let pose = poses[ai];
        let sweep = pose.end_a - pose.start_a;
        let dr = pose.outer_r - pose.inner_r;
        if sweep >= 0.0001 && dr >= 0.001 {
            let a_gap = min(1.0 / max(1.0, radius), sweep * 0.18);
            let r_gap = min(0.75 / max(1.0, radius), dr * 0.12);
            let a0 = pose.start_a + a_gap;
            let a1 = pose.end_a - a_gap;
            let r_in_n = pose.inner_r + r_gap;
            let r_out_n = pose.outer_r - r_gap;
            let r_in = r_in_n * radius;
            let r_out = r_out_n * radius;
            let steps = max(2, min(180, ceil(abs(a1 - a0) * radius / 5.0) as i64));

            pb.reset();
            pb.move_to(kgpui::Point { x: cx + cos(a0) * r_out, y: cy + sin(a0) * r_out });
            var s: i64 = 1;
            while s <= steps {
                let ang = a0 + (a1 - a0) * (s) / (steps);
                pb.line_to(kgpui::Point { x: cx + cos(ang) * r_out, y: cy + sin(ang) * r_out });
                s += 1;
            }
            s = steps;
            while s >= 0 {
                let ang = a0 + (a1 - a0) * (s) / (steps);
                pb.line_to(kgpui::Point { x: cx + cos(ang) * r_in, y: cy + sin(ang) * r_in });
                s -= 1;
            }
            pb.close();

            let is_act = sb.active_node == item.node_idx;
            let r_lvl = min(3, max(0, item.ring_level));
            let base_op: f32 = kui_ui::clampf((if dark { 0.86 } else { 0.78 }) - 0.13 * (r_lvl), 0.42, 0.92);
            let op: f32 = if is_act { 0.96 } else { base_op };
            let s_col = if dark { item.color.blend(kgpui::hsla(0.0, 0.0, 1.0, 0.12)) } else { item.color };
            var fill_col = p.panel.blend(s_col.opacity(op));
            if sb.active_node >= 0 && !is_act {
                fill_col = fill_col.opacity(0.42);
            }
            pb.fill_into(dl, fill_col);

            // In-arc horizontal label (exact Rust geometry & luminance ink check)
            let ring_radius = radius * (r_in_n + r_out_n) * 0.5;
            let thickness = (r_out_n - r_in_n) * radius;
            if (sb.active_node < 0 || is_act) && ring_radius > 0.0 && thickness >= 16.0 {
                let mid = (a0 + a1) * 0.5;
                let srgb = kui_ui::to_rgba(fill_col);
                let lum = 0.2126 * srgb.r + 0.7152 * srgb.g + 0.0722 * srgb.b;
                let label_ink = if lum < 0.48 {
                    kgpui::hsla(0.0, 0.0, 0.98, 0.96)
                } else {
                    kgpui::hsla(0.0, 0.0, 0.08, 0.92)
                };
                let lbl_w = kui_ui::measure_text_width(nodes[item.node_idx].label, 10.5, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Medium);
                let lbl_h: f32 = 12.0;
                let tangent = lbl_w * abs(sin(mid)) + lbl_h * abs(cos(mid));
                let radial = lbl_w * abs(cos(mid)) + lbl_h * abs(sin(mid));
                if tangent + 10.0 < (a1 - a0) * ring_radius && radial + 5.0 <= thickness {
                    label_idx.push(item.node_idx);
                    label_x.push(cx + cos(mid) * ring_radius - lbl_w * 0.5);
                    label_y.push(cy + sin(mid) * ring_radius - lbl_h * 0.5);
                    label_col.push(label_ink);
                }
            }
        }
        ai += 1;
    }

    // Center overlay (exact 0.25 / 0.50 geometry + AnimatedCounter or scientific / empty state)
    var center_box = kui_ui::div(ui)
        .id_u64(center_id)
        .role(kgpui::Role.Button)
        .aria_label(nodes[cur_root].label)
        .tab_index(if cur_root != 0 { 0 } else { -1 })
        .absolute()
        .left(ring_size * 0.25)
        .top(ring_size * 0.25)
        .w(ring_size * 0.50)
        .h(ring_size * 0.50)
        .rounded_full()
        .flex_col()
        .items_center()
        .justify_center()
        .gap(2.0);
    if cur_root != 0 {
        center_box = center_box.cursor_pointer().hover_bg(p.ink.opacity(0.035));
    }

    if cur_empty {
        center_box = center_box.child(
            kui_ui::text_el(ui, kui::tr(ui, "No data yet", "暂无数据"))
                .text_size(12.0)
                .line_height(20.0)
                .text_color(p.secondary)
                .whitespace_nowrap(),
        );
    } else {
        center_box = center_box.child(
            kui_ui::text_el(ui, nodes[cur_root].label)
                .text_size(12.0)
                .line_height(20.0)
                .text_color(p.secondary)
                .whitespace_nowrap(),
        );
        if cur_total <= COUNTER_CAP {
            let ctr = kui_animated_counter::new("sunburst-total", cur_total)
                .with_size(22.0)
                .with_prefix(sb.prefix)
                .with_suffix(sb.suffix)
                .with_decimals(sb.decimals)
                .with_accessibility(false);
            center_box = center_box.child(
                kui_animated_counter::render_u64(ctr, ui, kui_ui::eid_child(base, "counter"))
            );
        } else {
            center_box = center_box.child(
                kui_ui::text_el(ui, format_scientific_2e(sb.prefix, cur_total, sb.suffix))
                    .text_size(20.0)
                    .font_medium()
                    .text_color(p.ink)
                    .whitespace_nowrap(),
            );
        }
        if cur_children.len > 0 {
            center_box = center_box.child(
                kui_ui::text_el(ui, str(cur_children.len, " ", kui::tr(ui, "groups", "组")))
                    .text_size(12.0)
                    .line_height(17.0)
                    .text_color(p.secondary)
                    .whitespace_nowrap(),
            );
        }
    }

    // Selected arc metadata (for info hint, aria_label, and tooltip)
    var sel_arc_idx: i64 = -1;
    if sb.active_node >= 0 {
        ai = 0;
        while ai < arcs.len {
            if arcs[ai].node_idx == sb.active_node {
                sel_arc_idx = ai;
                break;
            }
            ai += 1;
        }
    }
    let info_line = if sel_arc_idx >= 0 {
        let sel = arcs[sel_arc_idx];
        str(nodes[sel.node_idx].label, " · ", format_value("", sel.value, "", 0), " · ", format_pct1(sel.share))
    } else {
        str(kui::tr(ui, "Select a segment to inspect", "选择扇区查看数据"))
    };

    var graph = kui_ui::div(ui)
        .id_u64(graph_id)
        .role(kgpui::Role.Figure)
        .aria_label(str(
            sb.title,
            ". ",
            kui::tr(ui, "Use arrow keys to inspect, enter to zoom and escape to go back", "使用方向键查看，回车进入，Esc 返回"),
            ". ",
            info_line,
        ))
        .tab_index(0)
        .relative()
        .flex_none()
        .w(ring_size)
        .h(ring_size)
        .max_w(ring_size)
        .cursor_pointer()
        .child(kui_ui::canvas_el(ui, ring_size, ring_size, dl.vertices));

    // Overlay in-arc horizontal labels
    var li: i64 = 0;
    while li < label_idx.len {
        graph = graph.child(
            kui_ui::text_el(ui, nodes[label_idx[li]].label)
                .absolute()
                .left(label_x[li])
                .top(label_y[li])
                .text_size(10.5)
                .line_height(12.0)
                .font_medium()
                .text_color(label_col[li])
                .whitespace_nowrap(),
        );
        li += 1;
    }

    graph = graph.child(center_box);

    // Floating tooltip when hovering OR keyboard-selecting a slice (animated Slide 0.26s)
    if sel_arc_idx >= 0 {
        let sel = arcs[sel_arc_idx];
        let pose = poses[sel_arc_idx];
        var anchor_x = ptr_x;
        var anchor_y = ptr_y;
        if !has_ptr {
            let mid = (pose.start_a + pose.end_a) * 0.5;
            let rr = radius * (pose.inner_r + pose.outer_r) * 0.5;
            anchor_x = cx + cos(mid) * rr;
            anchor_y = cy + sin(mid) * rr;
        }
        let tip_w: f32 = 150.0;
        let tip_h: f32 = 72.0;
        var tgt_l = anchor_x + 14.0;
        if tgt_l + tip_w > ring_size {
            tgt_l = max(0.0, anchor_x - 14.0 - tip_w);
        }
        var tgt_t = anchor_y - 14.0 - tip_h;
        if tgt_t < 0.0 {
            tgt_t = anchor_y + 14.0;
        }
        tgt_l = max(0.0, tgt_l);
        tgt_t = kui_ui::clampf(tgt_t, 0.0, max(0.0, ring_size - tip_h));

        var tx = tgt_l;
        var ty = tgt_t;
        {
            let ts .= ui.state_of(tip_state_id);
            if !ts.initialized {
                ts.initialized = true;
                ts.primary_slide = kui_ui::slide_new(tgt_l);
                ts.secondary_slide = kui_ui::slide_new(tgt_t);
            } else {
                ts.primary_slide.duration(tgt_l, 0.26, reduced);
                ts.secondary_slide.duration(tgt_t, 0.26, reduced);
            }
            let vx, mx = ts.primary_slide.value(reduced);
            let vy, my = ts.secondary_slide.value(reduced);
            tx = vx;
            ty = vy;
            if (mx || my) && on_screen { any_anim = true; }
        }

        graph = graph.child(
            kui_ui::div(ui)
                .absolute()
                .left(tx)
                .top(ty)
                .min_w(150.0)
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
                .child(
                    kui_ui::text_el(ui, nodes[sel.node_idx].label)
                        .text_size(12.0)
                        .line_height(20.0)
                        .text_color(p.faint)
                        .whitespace_nowrap(),
                )
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .flex_row()
                        .items_end()
                        .justify_between()
                        .gap(12.0)
                        .child(
                            kui_ui::text_el(ui, format_value(sb.prefix, sel.value, sb.suffix, sb.decimals))
                                .text_size(14.0)
                                .line_height(18.9)
                                .font_medium()
                                .text_color(p.ink)
                                .whitespace_nowrap(),
                        )
                        .child(
                            kui_ui::text_el(ui, format_pct1(sel.share))
                                .text_size(12.0)
                                .line_height(18.9)
                                .text_color(p.faint)
                                .whitespace_nowrap(),
                        ),
                ),
        );
    }

    if any_anim {
        ui.request_animation_frame();
    }

    // Right-hand interactive legend (h=36, 14px text, dim non-hot to 0.55, min_w=46 pct)
    var legend = kui_ui::div(ui).flex_col().gap(2.0);
    if side_by_side {
        legend = legend.flex_1().min_w(0.0);
    } else {
        legend = legend.w_full();
    }

    var hot_child: i64 = -1;
    if sb.active_node >= 0 && sb.active_node < nodes.len {
        var walk = sb.active_node;
        var g: i64 = 0;
        while walk >= 0 && walk < nodes.len && g <= nodes.len {
            if nodes[walk].parent == cur_root {
                hot_child = walk;
                break;
            }
            walk = nodes[walk].parent;
            g += 1;
        }
    }

    i = 0;
    while i < cur_children.len {
        let ch_idx = cur_children[i];
        let ch = nodes[ch_idx];
        let lid = kui_ui::eid_index(kui_ui::eid_child(base, "sunburst-legend"), i);
        let ch_tot = totals[ch_idx];
        let sh = if cur_total > 0.0 { (ch_tot / cur_total) as f32 } else { 0.0 };
        let is_hot = hot_child == ch_idx;
        let is_dim = hot_child >= 0 && !is_hot;

        var row_el = kui_ui::div(ui)
            .id_u64(lid)
            .role(kgpui::Role.Button)
            .aria_label(ch.label)
            .tab_index(0)
            .w_full()
            .h(36.0)
            .px_pad(10.0)
            .rounded(rad)
            .flex_row()
            .items_center()
            .justify_start()
            .gap(10.0)
            .cursor_pointer();
        if is_hot {
            row_el = row_el.bg(p.ink.opacity(0.05));
        } else {
            row_el = row_el.hover_bg(p.ink.opacity(0.04));
        }
        if is_dim {
            row_el = row_el.opacity(0.55);
        }
        row_el = row_el
            .child(kui_ui::div(ui).size(8.0).flex_none().rounded_full().bg(ch.color))
            .child(
                kui_ui::div(ui)
                    .flex_1()
                    .min_w(0.0)
                    .truncate()
                    .child(
                        kui_ui::text_el(ui, ch.label)
                            .text_size(14.0)
                            .text_color(if is_hot { p.ink } else { p.secondary })
                            .whitespace_nowrap(),
                    ),
            )
            .child(
                kui_ui::text_el(ui, format_value(sb.prefix, ch_tot, sb.suffix, sb.decimals))
                    .flex_none()
                    .text_size(14.0)
                    .font_medium()
                    .text_color(p.ink)
                    .whitespace_nowrap(),
            )
            .child(
                kui_ui::div(ui)
                    .min_w(46.0)
                    .flex_none()
                    .flex_row()
                    .justify_end()
                    .child(
                        kui_ui::text_el(ui, format_pct1(sh))
                            .text_size(14.0)
                            .text_color(p.faint)
                            .whitespace_nowrap(),
                    ),
            );
        legend = legend.child(row_el);
        i += 1;
    }

    // Header title + optional subtitle + optional period switcher extra
    var title_col = kui_ui::div(ui)
        .flex_col()
        .gap(2.0)
        .child(
            kui_ui::text_el(ui, sb.title)
                .text_size(16.0)
                .line_height(22.0)
                .font_medium()
                .text_color(p.ink)
                .whitespace_nowrap(),
        );
    if sb.subtitle.len > 0 {
        title_col = title_col.child(
            kui_ui::text_el(ui, sb.subtitle)
                .text_size(12.0)
                .line_height(17.0)
                .text_color(p.secondary)
                .whitespace_nowrap(),
        );
    }

    var header_row = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(title_col);

    if period_labels.len > 0 {
        var period_bar = kui_ui::div(ui)
            .flex_none()
            .flex_row()
            .items_center()
            .gap(3.0)
            .p(3.0)
            .rounded(rad)
            .bg(p.stage);
        var pi: i64 = 0;
        while pi < period_labels.len {
            let pid = kui_ui::eid_index(kui_ui::eid_child(base, "period"), pi);
            let sel = sb.period == pi;
            var pill = kui_ui::div(ui)
                .id_u64(pid)
                .role(kgpui::Role.Button)
                .aria_label(period_labels[pi])
                .aria_toggled(if sel { kgpui::Toggled.True } else { kgpui::Toggled.False })
                .tab_index(0)
                .h(28.0)
                .px_pad(10.0)
                .rounded(rad)
                .flex_row()
                .items_center()
                .justify_center()
                .cursor_pointer();
            if sel { pill = pill.bg(p.hover); } else { pill = pill.hover_bg(p.hover.opacity(0.6)); }
            pill = pill.child(
                kui_ui::text_el(ui, period_labels[pi])
                    .text_size(12.0)
                    .font_medium()
                    .text_color(if sel { p.ink } else { p.secondary })
                    .whitespace_nowrap(),
            );
            period_bar = period_bar.child(pill);
            pi += 1;
        }
        header_row = header_row.child(period_bar);
    }

    // Breadcrumb trail (exact Rust: h=32, px 4/6, gap 4, no "/" separator)
    var crumb_row = kui_ui::div(ui).w_full().flex_row().flex_wrap().items_center().gap(4.0);
    i = 0;
    while i < crumbs.len {
        let cid = kui_ui::eid_index(kui_ui::eid_child(base, "sunburst-crumb"), i);
        let is_cur = i + 1 == crumbs.len;
        let clbl = nodes[crumbs[i]].label;
        var c_txt = kui_ui::text_el(ui, clbl)
            .text_size(14.0)
            .text_color(if is_cur { p.ink } else { p.secondary })
            .whitespace_nowrap();
        if is_cur { c_txt = c_txt.font_medium(); }
        var crumb_btn = kui_ui::div(ui)
            .id_u64(cid)
            .role(kgpui::Role.Button)
            .aria_label(clbl)
            .tab_index(0)
            .h(32.0)
            .px_pad(if is_cur { 4.0 } else { 6.0 })
            .rounded(rad)
            .flex_row()
            .items_center()
            .cursor_pointer()
            .child(c_txt);
        if !is_cur {
            crumb_btn = crumb_btn.hover_bg(p.ink.opacity(0.05));
        }
        crumb_row = crumb_row.child(crumb_btn);
        i += 1;
    }

    var body = kui_ui::div(ui).w_full();
    if side_by_side {
        body = body.flex_row().items_center().gap(24.0);
    } else {
        body = body.flex_col().items_center().justify_center().gap_y(20.0);
    }
    body = body.child(graph).child(legend);

    // Accessible screen-reader data table
    var sr_table = kui_ui::div(ui)
        .id_u64(kui_ui::eid_child(base, "sunburst-data-table"))
        .absolute()
        .size(1.0)
        .overflow_hidden()
        .role(kgpui::Role.Table)
        .aria_label(kui::tr(ui, "Hierarchy data", "层级数据"));
    var ti: i64 = 0;
    while ti < nodes.len {
        sr_table = sr_table.child(
            kui_ui::div(ui)
                .id_u64(kui_ui::eid_index(kui_ui::eid_child(base, "sunburst-data-row"), ti))
                .role(kgpui::Role.Row)
                .aria_label(table_row_text(nodes, totals, ti)),
        );
        ti += 1;
    }

    kui_ui::div(ui)
        .id_u64(card_id)
        .relative()
        .w_full()
        .max_w(640.0)
        .p(24.0)
        .rounded(rad)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(16.0)
        .child(header_row)
        .child(crumb_row)
        .child(body)
        .child(
            kui_ui::text_el(ui, info_line)
                .text_size(12.0)
                .line_height(17.0)
                .text_color(p.secondary)
                .whitespace_nowrap(),
        )
        .child(sr_table)
}

fn render(sb: Sunburst&, ui: kui_ui::Ui&, nodes: const SunburstNode[:]) -> kui_ui::El {
    let empty_periods: (const u8[:])[0] = [];
    render_sunburst(sb, ui, nodes, empty_periods)
}

fn build_demo_nodes(ui: const kui_ui::Ui&, period: i64) -> SunburstNode[>..] {
    let grp_ids: (const u8[:])[5] = ["platform", "data", "ml", "product", "security"];
    let grp_labels: (const u8[:])[5] = [
        kui::tr(ui, "Platform", "平台"),
        kui::tr(ui, "Data", "数据"),
        kui::tr(ui, "ML", "机器学习"),
        kui::tr(ui, "Product", "产品"),
        kui::tr(ui, "Security", "安全"),
    ];
    let grp_colors: kgpui::Hsla[5] = [
        kui_ui::rgb(0x217aca),
        kui_ui::rgb(0x7936aa),
        kui_ui::rgb(0xe99800),
        kui_ui::rgb(0x109d88),
        kui_ui::rgb(0x9b9b9b),
    ];
    let grp_totals: f32[5] = [49.8, 50.1, 61.8, 17.6, 8.9];

    let br_ids: (const u8[:])[3] = ["compute", "storage", "network"];
    let br_labels: (const u8[:])[3] = [
        kui::tr(ui, "Compute", "计算"),
        kui::tr(ui, "Storage", "存储"),
        kui::tr(ui, "Network", "网络"),
    ];
    let br_shares: f32[3] = [0.52, 0.31, 0.17];
    let lbl_primary = kui::tr(ui, "Primary", "主要");
    let lbl_backup = kui::tr(ui, "Backup", "备份");

    var nodes: SunburstNode[>..] = [];
    // Root color matches Rust charts.rs: 0x8f7ad4
    nodes.push(node_new("all", kui::tr(ui, "All teams", "所有团队"), 0.0, kui_ui::rgb(0x8f7ad4), -1, 0));

    var i: i64 = 0;
    while i < 5 {
        let g_idx = nodes.len;
        nodes.push(node_new(grp_ids[i], grp_labels[i], 0.0, grp_colors[i], 0, 1));
        var j: i64 = 0;
        while j < 3 {
            let scale: f32 = if period == 0 { 0.8 + ((i + j)) * 0.026 } else { 1.0 };
            let br_val = grp_totals[i] * br_shares[j] * scale;
            let b_idx = nodes.len;
            let br_id = str(grp_ids[i], "/", br_ids[j]);
            let pri_id = str(grp_ids[i], "/", br_ids[j], "/primary");
            let bak_id = str(grp_ids[i], "/", br_ids[j], "/backup");
            nodes.push(node_new(br_id, br_labels[j], 0.0, grp_colors[i], g_idx, 2));
            nodes.push(node_new(pri_id, lbl_primary, br_val * 0.65, grp_colors[i], b_idx, 3));
            nodes.push(node_new(bak_id, lbl_backup, br_val * 0.35, grp_colors[i], b_idx, 3));
            j += 1;
        }
        i += 1;
    }
    nodes
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("demo:sunburst");
    let base = kui_ui::eid_hash("sunburst-demo");

    var sb = new("sunburst-demo", kui::tr(ui, "Cloud spend", "云服务开销"))
        .with_value_format("$", "K", 1);
    {
        let r .= ui.state_of(sid);
        if r.initialized {
            sb.period = r.int_val & 1;
            sb.focus_node = (r.int_val >> 1) & 63;
            sb.active_node = ((r.int_val >> 7) & 63) - 1;
        }
    }

    var pi: i64 = 0;
    while pi < 2 {
        let pid = kui_ui::eid_index(kui_ui::eid_child(base, "period"), pi);
        if key_activates(ui, pid) {
            sb.period = pi;
        }
        pi += 1;
    }

    sb.subtitle = if sb.period == 0 {
        kui::tr(ui, "August 2026", "2026 年 8 月")
    } else {
        kui::tr(ui, "September 2026", "2026 年 9 月")
    };

    let period_labels: (const u8[:])[2] = [
        kui::tr(ui, "Aug", "八月"),
        kui::tr(ui, "Sep", "九月"),
    ];

    let nodes = build_demo_nodes(ui, sb.period);
    let el = render_sunburst(sb, ui, nodes, period_labels);
    {
        let r .= ui.state_of(sid);
        r.initialized = true;
        r.int_val = (sb.period & 1)
            | ((sb.focus_node & 63) << 1)
            | (((sb.active_node + 1) & 63) << 7);
    }
    el
}
