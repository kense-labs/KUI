// TreeView — Single-select tree with visible-order keyboard navigation,
// smooth selection marker, rotated chevron indicator, staggered row entrances,
// and BranchRows animated branch expand/collapse.
// Pure-K port of KUI registry/src/components/tree_view.rs + family_story/navigation.rs.

namespace kui_tree_view;

import std;
import math;
import engine.color;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;

struct TreeNode {
    id: const u8[:] = "",
    name: const u8[:] = "",
    parent_idx: i64 = -1,
    depth: i64 = 0,
    is_branch: bool = false,
}

struct StoredNode {
    id_off: i64 = 0,
    id_len: i64 = 0,
    name_off: i64 = 0,
    name_len: i64 = 0,
    parent_idx: i64 = -1,
    depth: i64 = 0,
    is_branch: bool = false,
}

struct TreeSelected {
    id: u8[..128] = [],
    fired: bool = false,
}

struct RowEntrance {
    active: bool = false,
    alpha: kui_ui::Slide = kui_ui::Slide {},
    offset: kui_ui::Slide = kui_ui::Slide {},
    starts_at: f64 = -1.0,
}

struct BranchSlot {
    node_idx: i64 = -1,
    slide: kui_ui::Slide = kui_ui::Slide {},
}

struct RenderedRow {
    node_idx: i64 = -1,
    height: f32 = 1.0,
    live: bool = true,
}

root struct TreeView {
    id_str: const u8[:] = "tree",
    str_pool: u8[>..] = [],
    nodes: StoredNode[>..] = [],
    expanded: bool[>..] = [],
    chevrons: kui_ui::Slide[>..] = [],
    entrances: RowEntrance[>..] = [],
    slots: BranchSlot[>..] = [],
    mounted: bool = false,
    selected: i64 = -1,
    marker: kui_ui::Slide = kui_ui::Slide {},
    has_marker: bool = false,
    opened: i64 = -1,
    settled_once: bool = false,
    last_selected_changed: bool = false,
}

fn tree_node_new(id: const u8[:], name: const u8[:], parent_idx: i64, depth: i64, is_branch: bool) -> TreeNode {
    TreeNode {
        id: id,
        name: name,
        parent_idx: parent_idx,
        depth: depth,
        is_branch: is_branch,
    }
}

fn pool_intern(tv: TreeView&, s: const u8[:]) -> i64, i64 {
    let off = tv.str_pool.len;
    if s.len > 0 { tv.str_pool.append(s); }
    return off, s.len;
}

fn node_id(tv: const TreeView&, idx: i64) -> const u8[:] {
    if idx < 0 || idx >= tv.nodes.len { return ""; }
    let nd = tv.nodes[idx];
    if nd.id_len <= 0 { return ""; }
    tv.str_pool[nd.id_off..(nd.id_off + nd.id_len)]
}

fn node_name(tv: const TreeView&, idx: i64) -> const u8[:] {
    if idx < 0 || idx >= tv.nodes.len { return ""; }
    let nd = tv.nodes[idx];
    if nd.name_len <= 0 { return ""; }
    tv.str_pool[nd.name_off..(nd.name_off + nd.name_len)]
}

fn selected_id(tv: const TreeView&) -> const u8[:] {
    node_id(tv, tv.selected)
}

fn reset_tree(tv: TreeView&, id: const u8[:] = "tree") {
    tv.id_str = id;
    tv.str_pool.resize(0);
    tv.nodes.resize(0);
    tv.expanded.resize(0);
    tv.chevrons.resize(0);
    tv.entrances.resize(0);
    tv.slots.resize(0);
    tv.mounted = false;
    tv.selected = -1;
    tv.marker.reset(0.0);
    tv.has_marker = false;
    tv.opened = -1;
    tv.settled_once = false;
    tv.last_selected_changed = false;
}

fn add_node(tv: TreeView&, id: const u8[:], name: const u8[:], parent_idx: i64, depth: i64, is_branch: bool, open: bool = false) -> i64 {
    let id_off, id_len = pool_intern(tv, id);
    let name_off, name_len = pool_intern(tv, name);
    let idx = tv.nodes.len;
    tv.nodes.push(StoredNode {
        id_off: id_off,
        id_len: id_len,
        name_off: name_off,
        name_len: name_len,
        parent_idx: parent_idx,
        depth: depth,
        is_branch: is_branch,
    });
    tv.expanded.push(open && is_branch);
    tv.chevrons.push(kui_ui::slide_new(if open && is_branch { 1.0 } else { 0.0 }));
    tv.entrances.push(RowEntrance {
        active: false,
        alpha: kui_ui::slide_new(1.0),
        offset: kui_ui::slide_new(0.0),
        starts_at: -1.0,
    });
    if parent_idx >= 0 && parent_idx < tv.nodes.len {
        tv.nodes[parent_idx].is_branch = true;
    }
    idx
}

fn load_nodes(tv: TreeView&, id: const u8[:], items: const TreeNode[:]) {
    reset_tree(tv, id);
    var i: i64 = 0;
    while i < items.len {
        let it = items[i];
        let _ = add_node(tv, it.id, it.name, it.parent_idx, it.depth, it.is_branch, false);
        i += 1;
    }
}

fn set_expanded_ids(tv: TreeView&, ids: const (const u8[:])[:]) {
    var i: i64 = 0;
    while i < tv.nodes.len {
        var open = false;
        let cur_id = node_id(tv, i);
        var j: i64 = 0;
        while j < ids.len {
            if cur_id == ids[j] { open = true; break; }
            j += 1;
        }
        tv.expanded[i] = open && tv.nodes[i].is_branch;
        tv.chevrons[i].reset(if tv.expanded[i] { 1.0 } else { 0.0 });
        i += 1;
    }
}

fn init_demo_tree(tv: TreeView&, id: const u8[:] = "tree") {
    reset_tree(tv, id);
    let src = add_node(tv, "src", "src", -1, 0, true, true);
    let comps = add_node(tv, "components", "components", src, 1, true, true);
    let _ = add_node(tv, "button", "button.rs", comps, 2, false, false);
    let _ = add_node(tv, "style", "style.rs", comps, 2, false, false);
    let _ = add_node(tv, "app", "app.rs", src, 1, false, false);
    let _ = add_node(tv, "readme", "README.md", -1, 0, false, false);
}

fn init_tree(tv: TreeView&, id: const u8[:] = "tree") {
    init_demo_tree(tv, id);
}

fn is_visible(tv: const TreeView&, idx: i64) -> bool {
    var cur = tv.nodes[idx].parent_idx;
    while cur >= 0 {
        if !tv.expanded[cur] { return false; }
        cur = tv.nodes[cur].parent_idx;
    }
    true
}

fn visible_indices(tv: const TreeView&) -> i64[>..] {
    var out: i64[>..] = [];
    var i: i64 = 0;
    while i < tv.nodes.len {
        if is_visible(tv, i) {
            out.push(i);
        }
        i += 1;
    }
    out
}

fn toggle(tv: TreeView&, idx: i64) {
    if idx < 0 || idx >= tv.nodes.len || !tv.nodes[idx].is_branch { return; }
    if tv.expanded[idx] {
        tv.expanded[idx] = false;
    } else {
        tv.expanded[idx] = true;
        tv.opened = idx;
    }
}

fn select_node(tv: TreeView&, idx: i64) -> bool {
    if idx < 0 || idx >= tv.nodes.len { return false; }
    if tv.selected != idx {
        tv.selected = idx;
        tv.last_selected_changed = true;
        return true;
    }
    false
}

fn handle_keys(tv: TreeView&, ui: kui_ui::Ui&, root_id: u64) {
    if !ui.is_focused(root_id) { return; }
    let vis = visible_indices(tv);
    if vis.len == 0 { return; }

    var cur_vis: i64 = 0;
    var vi: i64 = 0;
    while vi < vis.len {
        if vis[vi] == tv.selected {
            cur_vis = vi;
            break;
        }
        vi += 1;
    }
    let cur_node = vis[cur_vis];
    var next_vis: i64 = -1;

    if ui.key_pressed_named("Up") {
        next_vis = max(0, cur_vis - 1);
    } else if ui.key_pressed_named("Down") {
        next_vis = min(vis.len - 1, cur_vis + 1);
    } else if ui.key_pressed_named("Home") {
        next_vis = 0;
    } else if ui.key_pressed_named("End") {
        next_vis = vis.len - 1;
    } else if ui.key_pressed_named("Left") {
        if tv.nodes[cur_node].is_branch && tv.expanded[cur_node] {
            tv.expanded[cur_node] = false;
            next_vis = cur_vis;
        } else {
            let p_idx = tv.nodes[cur_node].parent_idx;
            next_vis = cur_vis;
            var pi: i64 = 0;
            while pi < vis.len {
                if vis[pi] == p_idx {
                    next_vis = pi;
                    break;
                }
                pi += 1;
            }
        }
    } else if ui.key_pressed_named("Right") {
        if tv.nodes[cur_node].is_branch && !tv.expanded[cur_node] {
            toggle(tv, cur_node);
            next_vis = cur_vis;
        } else if tv.nodes[cur_node].is_branch && cur_vis + 1 < vis.len {
            next_vis = cur_vis + 1;
        }
    } else if ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space") || ui.key_pressed_named(" ") {
        if tv.nodes[cur_node].is_branch {
            toggle(tv, cur_node);
        }
        next_vis = cur_vis;
    }

    if next_vis >= 0 && next_vis < vis.len {
        let _ = select_node(tv, vis[next_vis]);
    }
}

// BranchRows::default() sync matching Rust primitives/nav.rs:379-456.
fn sync_branch_rows(tv: TreeView&, ui: kui_ui::Ui&, vis: const i64[:], still: bool) -> RenderedRow[>..] {
    var out: RenderedRow[>..] = [];
    if !tv.mounted || max(vis.len, tv.slots.len) > 400 || still {
        tv.mounted = true;
        tv.slots.resize(0);
        var i: i64 = 0;
        while i < vis.len {
            tv.slots.push(BranchSlot { node_idx: vis[i], slide: kui_ui::slide_new(1.0) });
            out.push(RenderedRow { node_idx: vis[i], height: 1.0, live: true });
            i += 1;
        }
        return out;
    }

    // Map vis position for each live node
    var live_has: bool[>..] = [];
    var live_slides: kui_ui::Slide[>..] = [];
    live_has.resize(vis.len, false);
    live_slides.resize(vis.len, kui_ui::slide_new(0.0));

    var dep_slots: BranchSlot[>..] = [];
    var dep_anchors: i64[>..] = [];
    var anchor: i64 = vis.len;

    var si: i64 = tv.slots.len - 1;
    while si >= 0 {
        var old = tv.slots[si];
        var found_pos: i64 = -1;
        var vi: i64 = 0;
        while vi < vis.len {
            if vis[vi] == old.node_idx {
                found_pos = vi;
                break;
            }
            vi += 1;
        }
        if found_pos >= 0 {
            anchor = found_pos;
            live_has[found_pos] = true;
            live_slides[found_pos] = old.slide;
        } else {
            old.slide.duration(0.0, 0.16, false);
            let h, active = old.slide.value(false);
            if active { ui.request_animation_frame(); }
            if h > 0.001 {
                dep_slots.push(old);
                dep_anchors.push(anchor);
            }
        }
        si -= 1;
    }

    var next_slots: BranchSlot[>..] = [];
    var bucket: i64 = 0;
    while bucket <= vis.len {
        // Departing slots for this anchor in reverse (restoring document order)
        var di: i64 = dep_slots.len - 1;
        while di >= 0 {
            if dep_anchors[di] == bucket {
                var dslot = dep_slots[di];
                let dh, dact = dslot.slide.value(false);
                if dact { ui.request_animation_frame(); }
                out.push(RenderedRow { node_idx: dslot.node_idx, height: kui_ui::clamp01(dh), live: false });
                next_slots.push(dslot);
            }
            di -= 1;
        }
        if bucket < vis.len {
            var sl = if live_has[bucket] { live_slides[bucket] } else { kui_ui::slide_new(0.0) };
            sl.duration(1.0, 0.24, false);
            let lh, lact = sl.value(false);
            if lact { ui.request_animation_frame(); }
            out.push(RenderedRow { node_idx: vis[bucket], height: kui_ui::clamp01(lh), live: true });
            next_slots.push(BranchSlot { node_idx: vis[bucket], slide: sl });
        }
        bucket += 1;
    }

    tv.slots.resize(next_slots.len, BranchSlot {});
    var ci: i64 = 0;
    while ci < next_slots.len {
        tv.slots[ci] = next_slots[ci];
        ci += 1;
    }
    out
}

fn render(tv: TreeView&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let still = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash(tv.id_str);
    let root_id = kui_ui::eid_child(base, "tree");
    let now = kui_ui::now_secs();
    tv.last_selected_changed = false;

    // Handle row clicks on live rows only
    let vis_pre = visible_indices(tv);
    var vpi: i64 = 0;
    while vpi < vis_pre.len {
        let nidx = vis_pre[vpi];
        let rid = kui_ui::eid_index(kui_ui::eid_child(base, "node"), nidx);
        if ui.was_clicked(rid) {
            ui.set_focus(root_id, ui.click_from_keyboard);
            if tv.nodes[nidx].is_branch {
                toggle(tv, nidx);
            }
            let _ = select_node(tv, nidx);
            break;
        }
        vpi += 1;
    }

    // Handle keyboard navigation
    handle_keys(tv, ui, root_id);

    let vis = visible_indices(tv);
    var opened_vis: i64 = -1;
    var ovi: i64 = 0;
    while ovi < vis.len {
        if vis[ovi] == tv.opened {
            opened_vis = ovi;
            break;
        }
        ovi += 1;
    }

    let rows = sync_branch_rows(tv, ui, vis, still);
    let initial = !tv.settled_once;
    tv.settled_once = true;

    // Mark which nodes are present this frame so removed rows get fresh entrances next time
    var seen: bool[>..] = [];
    seen.resize(tv.nodes.len, false);

    // Selection marker y sums 36.0 * row.height across live + departing rows before selected live row
    var sel_row_idx: i64 = -1;
    var sel_y: f32 = 0.0;
    var sri: i64 = 0;
    while sri < rows.len {
        if rows[sri].live && rows[sri].node_idx == tv.selected {
            sel_row_idx = sri;
            break;
        }
        sel_y += 36.0 * rows[sri].height;
        sri += 1;
    }

    let fit_w: f32 = max(1.0, min(390.0, ui.viewport_w - 24.0));
    var panel = kui_ui::div(ui)
        .id_u64(root_id)
        .role(kgpui::Role.Tree)
        .tab_index(0)
        .relative()
        .w(fit_w)
        .p(8.0)
        .rounded(r)
        .bg(p.panel)
        .text_color(p.ink)
        .border_1()
        .border_color(p.line)
        .overflow_hidden()
        .flex_col()
        .focus_ring(p.focus);

    if sel_row_idx >= 0 {
        if !tv.has_marker || still || initial {
            tv.marker.reset(sel_y);
            tv.has_marker = true;
        } else {
            tv.marker.duration(sel_y, 0.22, still);
        }
        let my, m_active = tv.marker.value(still);
        if m_active { ui.request_animation_frame(); }
        panel = panel.child(
            kui_ui::div(ui)
                .absolute()
                .left(8.0)
                .right(8.0)
                .top(8.0 + my)
                .h(36.0)
                .rounded(r)
                .bg(p.hover)
        );
    }

    var ri: i64 = 0;
    while ri < rows.len {
        let row = rows[ri];
        let nidx = row.node_idx;
        seen[nidx] = true;
        let nd = tv.nodes[nidx];
        let live = row.live;
        let a = row.height;

        if !tv.entrances[nidx].active {
            let rank = if opened_vis >= 0 {
                min(7, max(0, ri - (opened_vis + 1)))
            } else {
                0
            };
            let animate = !initial && !still;
            tv.entrances[nidx].active = true;
            tv.entrances[nidx].alpha = kui_ui::slide_new(if animate { 0.0 } else { 1.0 });
            tv.entrances[nidx].offset = kui_ui::slide_new(if animate { -6.0 } else { 0.0 });
            tv.entrances[nidx].starts_at = if animate && rank > 0 {
                now + 0.035 * rank
            } else {
                -1.0
            };
        }
        if !live || still {
            tv.entrances[nidx].starts_at = -1.0;
        }
        if tv.entrances[nidx].starts_at > 0.0 && now < tv.entrances[nidx].starts_at {
            ui.request_animation_frame();
        } else {
            tv.entrances[nidx].starts_at = -1.0;
            tv.entrances[nidx].alpha.duration(
                if live { 1.0 } else { 0.0 },
                if live { 0.15 } else { 0.09 },
                still,
            );
            tv.entrances[nidx].offset.duration(
                if live { 0.0 } else { -4.0 },
                if live { 0.40 } else { 0.09 },
                still,
            );
        }

        let alpha_raw, alpha_act = tv.entrances[nidx].alpha.value(still);
        let offset_val, offset_act = tv.entrances[nidx].offset.value(still);
        if alpha_act || offset_act { ui.request_animation_frame(); }
        let opacity = kui_ui::clamp01(alpha_raw);

        let open = tv.expanded[nidx];
        let branch = nd.is_branch;
        let target_chev: f32 = if open { 1.0 } else { 0.0 };
        if still || initial {
            tv.chevrons[nidx].reset(target_chev);
        } else {
            tv.chevrons[nidx].duration(target_chev, 0.20, still);
        }
        let chev_val, chev_act = tv.chevrons[nidx].value(still);
        if chev_act { ui.request_animation_frame(); }
        let angle: f32 = (chev_val - 1.0) * 1.5707963;

        let name = node_name(tv, nidx);
        let indent_px: f32 = 8.0 + nd.depth * 16.0;
        let rid = kui_ui::eid_index(kui_ui::eid_child(base, "node"), nidx);

        var row_btn = kui_ui::div(ui)
            .role(kgpui::Role.TreeItem)
            .aria_label(name)
            .selected(live && tv.selected == nidx)
            .tab_index(-1)
            .relative()
            .left(offset_val)
            .w_full()
            .h(36.0)
            .pl(indent_px)
            .pr(10.0)
            .rounded(r)
            .flex_row()
            .items_center()
            .justify_start()
            .gap(6.0)
            .hover_bg(p.hover)
            .active_bg(p.line)
            .cursor_pointer();
        if live {
            row_btn = row_btn.id_u64(rid);
        }
        if branch {
            row_btn = row_btn
                .expanded(open)
                .child(
                    kui_ui::div(ui)
                        .w(12.0)
                        .flex_none()
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .child(kui::glyph_chevron_rotated(ui, 12.0, p.faint, angle))
                );
        } else {
            row_btn = row_btn.child(kui_ui::div(ui).w(12.0).flex_none());
        }

        row_btn = row_btn
            .child(
                kui_ui::div(ui)
                    .w(16.0)
                    .flex_none()
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(kui::glyph_icon(
                        ui,
                        if branch { kui::Glyph.Folder } else { kui::Glyph.FileText },
                        16.0,
                        p.secondary,
                    ))
            )
            .child(
                kui_ui::div(ui)
                    .flex_1()
                    .min_w_0()
                    .child(
                        kui_ui::text_el(ui, name)
                            .text_size(13.0)
                            .text_color(p.ink)
                            .truncate()
                    )
            );

        panel = panel.child(
            kui_ui::div(ui)
                .w_full()
                .h(36.0 * a)
                .opacity(opacity)
                .overflow_hidden()
                .child(row_btn)
        );
        ri += 1;
    }

    var ci: i64 = 0;
    while ci < tv.nodes.len {
        if !seen[ci] {
            tv.entrances[ci].active = false;
        }
        ci += 1;
    }

    panel
}

fn render_selected(tv: TreeView&, ui: kui_ui::Ui&) -> kui_ui::El, TreeSelected {
    let el = render(tv, ui);
    var ev = TreeSelected {};
    if tv.last_selected_changed {
        let sid = selected_id(tv);
        let lim = min(sid.len, 128);
        var i: i64 = 0;
        while i < lim {
            ev.id.push(sid[i]);
            i += 1;
        }
        ev.fired = true;
    }
    return el, ev;
}

var g_tv: TreeView = TreeView {};
var g_tv_notice: u8[..128] = [];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    if ui.begin_demo("demo:tree-view") {
        init_demo_tree(g_tv, "demo-tree-view");
        g_tv_notice.resize(0);
    }
    let p = kui::paint_get();
    let tree_el, ev = render_selected(g_tv, ui);
    if ev.fired {
        g_tv_notice.resize(0);
        g_tv_notice.append(ev.id[..]);
    }
    var root = kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .gap(12.0)
        .child(tree_el);
    if g_tv_notice.len > 0 {
        root = root.child(
            kui_ui::text_el(ui, g_tv_notice[..])
                .text_size(12.0)
                .text_color(p.secondary)
        );
    }
    root
}
