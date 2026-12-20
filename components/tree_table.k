// TreeTable — Arbitrary-depth hierarchical table with dynamic columns, responsive column hiding,
// horizontal scroll, ancestor guides, tri-state selection, sorting, branch spring animation,
// full TreeGrid keyboard navigation, and host-driven lazy loading.
// Source-to-source pure-K translation of KUI registry/src/components/tree_table.rs and apps/story/src/extra_story/inputs.rs.

namespace kui_tree_table;

import std;
import math;
import engine.color;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;
import primitives.form_chrome;

enum TreeTableEvent {
    None,
    LoadRequested,
    Activated,
    SelectionChanged,
    ExpandedChanged,
    SortChanged,
}

struct TreeColumn {
    label_en: const u8[:],
    label_zh: const u8[:],
    hide_below: f32 = -1.0, // <0 uses upstream defaults: col 0 always, col 1 >= 420, col 2+ >= 560
    align_end: bool = true,
    sortable: bool = true,
}

struct CellText {
    text: u8[..64] = [],
}

fn make_cell(s: const u8[:]) -> CellText {
    var c = CellText {};
    let n = min(s.len, 64);
    if n > 0 { c.text.append(s[0..n]); }
    c
}

struct TreeTableRow {
    id: u8[..48] = [],
    name_en: u8[..64] = [],
    name_zh: u8[..64] = [],
    cells: CellText[..6] = [],
    parent_idx: i64 = -1, // -1 for root rows
    lazy: bool = false,
    has_children: bool = false,
    expanded: bool = false,
    selected: bool = false,
    loading: bool = false,
    failed: bool = false,
    branch_slide: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
}

fn make_row(
    id: const u8[:],
    name_en: const u8[:],
    name_zh: const u8[:],
    c0: const u8[:],
    c1: const u8[:],
    parent_idx: i64 = -1,
    lazy: bool = false,
    has_children: bool = false,
) -> TreeTableRow {
    var r = TreeTableRow {
        parent_idx: parent_idx,
        lazy: lazy,
        has_children: has_children,
        expanded: false,
        selected: false,
        loading: false,
        failed: false,
        branch_slide: kui_ui::slide_snappy(0.0),
        ..
    };
    let nid = min(id.len, 48);
    if nid > 0 { r.id.append(id[0..nid]); }
    let ne = min(name_en.len, 64);
    if ne > 0 { r.name_en.append(name_en[0..ne]); }
    let nz = min(name_zh.len, 64);
    if nz > 0 { r.name_zh.append(name_zh[0..nz]); }
    r.cells.push(make_cell(c0));
    r.cells.push(make_cell(c1));
    r
}

struct VisibleRow {
    row_idx: i64 = 0,
    parent_idx: i64 = -1,
    depth: i64 = 0,
    amount: f32 = 1.0,
}

struct TreeTable {
    id_str: const u8[:],
    label_en: const u8[:] = "Resources",
    label_zh: const u8[:] = "资源",
    columns: TreeColumn[..16] = [],
    focused_idx: i64 = -1,
    sort_col: i64 = -1,
    sort_asc: bool = true,
    selectable: bool = true,
    last_event: TreeTableEvent = TreeTableEvent.None,
    last_event_row: i64 = -1,
    last_event_id: u8[..48] = [],
    reveal_focused: bool = false,
    rows: TreeTableRow[>..] = [],
}

fn new(id: const u8[:], label_en: const u8[:], label_zh: const u8[:]) -> TreeTable {
    TreeTable {
        id_str: id,
        label_en: label_en,
        label_zh: label_zh,
        columns: [],
        focused_idx: -1,
        sort_col: -1,
        sort_asc: true,
        selectable: true,
        last_event: TreeTableEvent.None,
        last_event_row: -1,
        last_event_id: [],
        reveal_focused: false,
        rows: [],
    }
}

fn with_selectable(tt: TreeTable, selectable: bool) -> TreeTable {
    var out = TreeTable {
        id_str: tt.id_str,
        label_en: tt.label_en,
        label_zh: tt.label_zh,
        columns: tt.columns,
        focused_idx: tt.focused_idx,
        sort_col: tt.sort_col,
        sort_asc: tt.sort_asc,
        selectable: selectable,
        last_event: tt.last_event,
        last_event_row: tt.last_event_row,
        last_event_id: tt.last_event_id,
        reveal_focused: tt.reveal_focused,
        rows: [],
    };
    out.rows.resize(tt.rows.len, TreeTableRow {});
    var i: i64 = 0;
    while i < tt.rows.len {
        out.rows[i] = tt.rows[i];
        i += 1;
    }
    out
}

fn with_hide_below(tt: TreeTable&, col_idx: i64, px: f32) {
    if col_idx >= 0 && col_idx < tt.columns.len {
        tt.columns[col_idx].hide_below = px;
    }
}

fn find_row_by_id(tt: const TreeTable&, id: const u8[:]) -> i64 {
    var i: i64 = 0;
    while i < tt.rows.len {
        if tt.rows[i].id[0..tt.rows[i].id.len] == id { return i; }
        i += 1;
    }
    -1
}

fn set_expanded(tt: TreeTable&, id: const u8[:], exp: bool) {
    let idx = tt.find_row_by_id(id);
    if idx >= 0 {
        tt.rows[idx].expanded = exp;
        tt.rows[idx].branch_slide.reset(if exp { 1.0 } else { 0.0 });
    }
}

fn clear_selection(tt: TreeTable&) {
    var i: i64 = 0;
    while i < tt.rows.len {
        tt.rows[i].selected = false;
        i += 1;
    }
}

fn selected_count(tt: const TreeTable&) -> i64 {
    var n: i64 = 0;
    var i: i64 = 0;
    while i < tt.rows.len {
        if tt.is_leaf(i) && tt.rows[i].selected { n += 1; }
        i += 1;
    }
    n
}

// Parse money/numeric strings including negatives and decimals (e.g. "-$1,250.50" -> -1250.5)
fn parse_money_num(s: const u8[:]) -> f64, bool {
    var i: i64 = 0;
    while i < s.len && s[i] == ' ' { i += 1; }
    var neg = false;
    if i < s.len && s[i] == '-' { neg = true; i += 1; }
    if i < s.len && s[i] == '$' { i += 1; }
    if i < s.len && s[i] == '-' && !neg { neg = true; i += 1; }
    var int_p: f64 = 0.0;
    var frac_p: f64 = 0.0;
    var frac_d: f64 = 1.0;
    var in_frac = false;
    var digits: i64 = 0;
    while i < s.len {
        let ch = s[i];
        if ch == ',' { i += 1; continue; }
        if ch == '.' {
            if in_frac { return 0.0, false; }
            in_frac = true;
            i += 1;
            continue;
        }
        if ch < '0' || ch > '9' { return 0.0, false; }
        digits += 1;
        if in_frac {
            frac_d *= 10.0;
            frac_p += (ch - '0') / frac_d;
        } else {
            int_p = int_p * 10.0 + (ch - '0');
        }
        i += 1;
    }
    if digits == 0 { return 0.0, false; }
    let v = int_p + frac_p;
    return (if neg { -v } else { v }), true;
}

fn cmp_str_ci(a: const u8[:], b: const u8[:]) -> i64 {
    let n = min(a.len, b.len);
    var i: i64 = 0;
    while i < n {
        var ca = a[i];
        var cb = b[i];
        if ca >= 'A' && ca <= 'Z' { ca += 32; }
        if cb >= 'A' && cb <= 'Z' { cb += 32; }
        if ca < cb { return -1; }
        if ca > cb { return 1; }
        i += 1;
    }
    if a.len < b.len { return -1; }
    if a.len > b.len { return 1; }
    0
}

fn row_cell_val(row: const TreeTableRow&, col: i64, ui: const kui_ui::Ui&) -> const u8[:] {
    if col == 0 { return kui::tr(ui, row.name_en, row.name_zh); }
    let ci = col - 1;
    if ci >= 0 && ci < row.cells.len { return row.cells[ci].text; }
    ""
}

fn cmp_rows(a: const TreeTableRow&, b: const TreeTableRow&, col: i64, asc: bool, ui: const kui_ui::Ui&) -> i64 {
    let sa = row_cell_val(a, col, ui);
    let sb = row_cell_val(b, col, ui);
    let na, oka = parse_money_num(sa);
    let nb, okb = parse_money_num(sb);
    let c: i64 = if oka && okb {
        if na < nb { -1 } else if na > nb { 1 } else { 0 }
    } else {
        cmp_str_ci(sa, sb)
    };
    if asc { c } else { -c }
}

fn is_leaf(tt: const TreeTable&, idx: i64) -> bool {
    var i: i64 = 0;
    while i < tt.rows.len {
        if tt.rows[i].parent_idx == idx { return false; }
        i += 1;
    }
    true
}

// Arbitrary-depth recursive leaf counts for tri-state selection
recursive fn subtree_leaf_counts(tt: const TreeTable&, idx: i64) -> i64, i64 {
    if tt.is_leaf(idx) {
        return 1, (if tt.rows[idx].selected { 1 } else { 0 });
    }
    var tot: i64 = 0;
    var chk: i64 = 0;
    var i: i64 = 0;
    while i < tt.rows.len {
        if tt.rows[i].parent_idx == idx {
            let ct, cc = subtree_leaf_counts(tt, i);
            tot += ct;
            chk += cc;
        }
        i += 1;
    }
    return tot, chk;
}

fn check_state(tt: const TreeTable&, idx: i64) -> bool, bool {
    let tot, chk = subtree_leaf_counts(tt, idx);
    return (tot > 0 && chk == tot), (chk > 0 && chk < tot);
}

recursive fn set_subtree_selected(tt: TreeTable&, idx: i64, next: bool) {
    tt.rows[idx].selected = next;
    var i: i64 = 0;
    while i < tt.rows.len {
        if tt.rows[i].parent_idx == idx {
            set_subtree_selected(tt, i, next);
        }
        i += 1;
    }
}

fn emit_event(tt: TreeTable&, kind: TreeTableEvent, row_idx: i64) {
    tt.last_event = kind;
    tt.last_event_row = row_idx;
    tt.last_event_id.resize(0);
    if row_idx >= 0 && row_idx < tt.rows.len {
        tt.last_event_id.append(tt.rows[row_idx].id);
    }
}

fn toggle_select(tt: TreeTable&, idx: i64) {
    if !tt.selectable || idx < 0 || idx >= tt.rows.len { return; }
    let all, _ = tt.check_state(idx);
    set_subtree_selected(tt, idx, !all);
    tt.emit_event(TreeTableEvent.SelectionChanged, idx);
}

fn toggle_select_all(tt: TreeTable&) {
    if !tt.selectable { return; }
    var all_sel = true;
    var leaf_count: i64 = 0;
    var i: i64 = 0;
    while i < tt.rows.len {
        if tt.is_leaf(i) {
            leaf_count += 1;
            if !tt.rows[i].selected { all_sel = false; }
        }
        i += 1;
    }
    let target = !(leaf_count > 0 && all_sel);
    i = 0;
    while i < tt.rows.len {
        tt.rows[i].selected = target;
        i += 1;
    }
    tt.emit_event(TreeTableEvent.SelectionChanged, -1);
}

fn toggle_expand_all(tt: TreeTable&, rm: bool) {
    var all_open = true;
    var i: i64 = 0;
    while i < tt.rows.len {
        if (tt.rows[i].has_children || !tt.is_leaf(i)) && !tt.rows[i].expanded {
            all_open = false;
            break;
        }
        i += 1;
    }
    let next = !all_open;
    i = 0;
    while i < tt.rows.len {
        if tt.rows[i].has_children || !tt.is_leaf(i) {
            tt.rows[i].expanded = next;
            tt.rows[i].branch_slide.duration(if next { 1.0 } else { 0.0 }, 0.40, rm);
        }
        i += 1;
    }
    tt.emit_event(TreeTableEvent.ExpandedChanged, -1);
}

fn toggle_row(tt: TreeTable&, idx: i64, rm: bool) {
    if idx < 0 || idx >= tt.rows.len { return; }
    if tt.rows[idx].lazy && tt.is_leaf(idx) {
        if tt.rows[idx].loading { return; }
        tt.rows[idx].failed = false;
        tt.rows[idx].loading = true;
        tt.rows[idx].expanded = true;
        tt.emit_event(TreeTableEvent.LoadRequested, idx);
    } else if tt.rows[idx].has_children || !tt.is_leaf(idx) {
        let next = !tt.rows[idx].expanded;
        tt.rows[idx].expanded = next;
        tt.rows[idx].branch_slide.duration(if next { 1.0 } else { 0.0 }, 0.40, rm);
        tt.emit_event(TreeTableEvent.ExpandedChanged, idx);
    } else {
        tt.emit_event(TreeTableEvent.Activated, idx);
    }
}

// Explicit host resolution for lazy-loaded children
fn resolve_children(tt: TreeTable&, parent_id: const u8[:], ok: bool, children: const TreeTableRow[:], rm: bool) {
    let idx = tt.find_row_by_id(parent_id);
    if idx < 0 { return; }
    tt.rows[idx].loading = false;
    if !ok {
        tt.rows[idx].failed = true;
        tt.rows[idx].expanded = false;
        return;
    }
    tt.rows[idx].failed = false;
    tt.rows[idx].lazy = false;
    tt.rows[idx].has_children = children.len > 0;
    tt.rows[idx].expanded = children.len > 0;
    tt.rows[idx].branch_slide.reset(0.0);
    tt.rows[idx].branch_slide.duration(1.0, 0.40, rm);
    let inherited = tt.rows[idx].selected;
    var ci: i64 = 0;
    while ci < children.len {
        var child_row = children[ci];
        child_row.parent_idx = idx;
        child_row.selected = inherited;
        let old_len = tt.rows.len;
        tt.rows.resize(old_len + 1, TreeTableRow {});
        tt.rows[old_len] = child_row;
        ci += 1;
    }
}

fn sort_group(tt: const TreeTable&, indices: i64[>..]&, ui: const kui_ui::Ui&) {
    if tt.sort_col < 0 || indices.len < 2 { return; }
    var i: i64 = 1;
    while i < indices.len {
        let key = indices[i];
        var j = i - 1;
        while j >= 0 && cmp_rows(tt.rows[indices[j]], tt.rows[key], tt.sort_col, tt.sort_asc, ui) > 0 {
            indices[j + 1] = indices[j];
            j -= 1;
        }
        indices[j + 1] = key;
        i += 1;
    }
}

// Arbitrary-depth iterative DFS flatten with animated branch collapse/expand progress
fn flatten_visible(tt: const TreeTable&, prog: const f32[:], ui: const kui_ui::Ui&) -> VisibleRow[>..] {
    var out: VisibleRow[>..] = [];
    var stack: VisibleRow[>..] = [];
    var kids: i64[>..] = [];

    var i: i64 = 0;
    while i < tt.rows.len {
        if tt.rows[i].parent_idx == -1 { kids.push(i); }
        i += 1;
    }
    tt.sort_group(kids, ui);
    var k: i64 = kids.len - 1;
    while k >= 0 {
        stack.push(VisibleRow { row_idx: kids[k], parent_idx: -1, depth: 0, amount: 1.0 });
        k -= 1;
    }

    while stack.len > 0 {
        let cur = stack[stack.len - 1];
        stack.resize(stack.len - 1);
        out.push(cur);
        let child_amt = cur.amount * prog[cur.row_idx];
        if child_amt > 0.005 {
            kids.resize(0);
            var ci: i64 = 0;
            while ci < tt.rows.len {
                if tt.rows[ci].parent_idx == cur.row_idx { kids.push(ci); }
                ci += 1;
            }
            tt.sort_group(kids, ui);
            var ck: i64 = kids.len - 1;
            while ck >= 0 {
                stack.push(VisibleRow {
                    row_idx: kids[ck],
                    parent_idx: cur.row_idx,
                    depth: cur.depth + 1,
                    amount: child_amt,
                });
                ck -= 1;
            }
        }
    }
    out
}

fn checkbox_el(ui: kui_ui::Ui&, checked: bool, mixed: bool, p: kui::Paint) -> kui_ui::El {
    let active = checked || mixed;
    var box = kui_ui::div(ui)
        .size(16.0)
        .rounded(4.0)
        .border_1()
        .border_color(if active { p.bright } else { p.faint })
        .bg(if active { p.bright } else { p.panel })
        .flex_row()
        .items_center()
        .justify_center();
    if active {
        box = box.child(kui::check_stroke(ui, 1.0, if mixed { 1.0 } else { 0.0 }, 12.0, p.inverse));
    }
    box
}

fn render(tt: TreeTable&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();
    let base = kui_ui::eid_hash(tt.id_str);
    let body_id = kui_ui::eid_child(base, "body");
    let sel_all_id = kui_ui::eid_child(base, "tree-select-all");
    let exp_all_id = kui_ui::eid_child(base, "tree-expand-all");

    tt.last_event = TreeTableEvent.None;
    tt.last_event_row = -1;
    tt.last_event_id.resize(0);

    // Sample branch spring progress
    var prog: f32[>..] = [];
    prog.resize(tt.rows.len, 0.0);
    var need_anim = false;
    var ri: i64 = 0;
    while ri < tt.rows.len {
        let tgt: f32 = if tt.rows[ri].expanded { 1.0 } else { 0.0 };
        if abs(tt.rows[ri].branch_slide.to - tgt) > 0.001 {
            tt.rows[ri].branch_slide.duration(tgt, 0.40, rm);
        }
        let v, act = tt.rows[ri].branch_slide.value(rm);
        prog[ri] = kui_ui::clamp01(v);
        if act || tt.rows[ri].loading { need_anim = true; }
        ri += 1;
    }

    // Header actions
    if ui.was_clicked(sel_all_id) { tt.toggle_select_all(); }
    if ui.was_clicked(exp_all_id) { tt.toggle_expand_all(rm); }
    var ci: i64 = 0;
    while ci < tt.columns.len {
        let sid = kui_ui::eid_index(kui_ui::eid_child(base, "tree-sort"), ci);
        if tt.columns[ci].sortable && ui.was_clicked(sid) {
            if tt.sort_col == ci {
                if tt.sort_asc { tt.sort_asc = false; }
                else { tt.sort_col = -1; }
            } else {
                tt.sort_col = ci;
                tt.sort_asc = true;
            }
            tt.emit_event(TreeTableEvent.SortChanged, -1);
        }
        ci += 1;
    }

    let visible = tt.flatten_visible(prog, ui);

    // Row click / checkbox / retry handlers
    var vi: i64 = 0;
    while vi < visible.len {
        let idx = visible[vi].row_idx;
        let chk_id = kui_ui::eid_index(kui_ui::eid_child(base, "tree-check"), idx);
        let retry_id = kui_ui::eid_index(kui_ui::eid_child(base, "tree-retry"), idx);
        let row_id = kui_ui::eid_index(kui_ui::eid_child(base, "tree-row"), idx);
        if ui.was_clicked(chk_id) {
            tt.toggle_select(idx);
        } else if ui.was_clicked(retry_id) {
            tt.toggle_row(idx, rm);
            ui.request_animation_frame();
        } else if ui.was_clicked(row_id) {
            tt.focused_idx = idx;
            ui.set_focus(base, false);
            tt.toggle_row(idx, rm);
        }
        vi += 1;
    }

    // Full TreeGrid keyboard navigation when root focused
    if ui.is_focused(base) && visible.len > 0 {
        var ki: i64 = 0;
        while ki < ui.events.len {
            let kev = ui.events[ki];
            if kev.kind == kui_ui::UiEventKind.KeyDown {
                let k = ui.event_key_name(kev);
                if (kev.meta || kev.ctrl) && (k == "a" || k == "A") && tt.selectable {
                    tt.toggle_select_all();
                } else {
                    var cur_pos: i64 = 0;
                    var fi: i64 = 0;
                    while fi < visible.len {
                        if visible[fi].row_idx == tt.focused_idx { cur_pos = fi; break; }
                        fi += 1;
                    }
                    let cur_v = visible[cur_pos];
                    let cur_idx = cur_v.row_idx;
                    var next_pos: i64 = -1;
                    if k == "Up" { next_pos = max(0, cur_pos - 1); }
                    else if k == "Down" { next_pos = min(visible.len - 1, cur_pos + 1); }
                    else if k == "Home" { next_pos = 0; }
                    else if k == "End" { next_pos = visible.len - 1; }
                    else if k == "PageUp" { next_pos = max(0, cur_pos - 10); }
                    else if k == "PageDown" { next_pos = min(visible.len - 1, cur_pos + 10); }
                    else if k == "Right" {
                        let is_par = tt.rows[cur_idx].has_children || !tt.is_leaf(cur_idx) || tt.rows[cur_idx].lazy;
                        if is_par && !tt.rows[cur_idx].expanded {
                            tt.toggle_row(cur_idx, rm);
                        } else if cur_pos + 1 < visible.len && visible[cur_pos + 1].parent_idx == cur_idx {
                            next_pos = cur_pos + 1;
                        }
                    } else if k == "Left" {
                        if tt.rows[cur_idx].expanded {
                            tt.rows[cur_idx].expanded = false;
                            tt.rows[cur_idx].branch_slide.duration(0.0, 0.40, rm);
                            tt.emit_event(TreeTableEvent.ExpandedChanged, cur_idx);
                        } else if cur_v.parent_idx >= 0 {
                            var pi: i64 = 0;
                            while pi < visible.len {
                                if visible[pi].row_idx == cur_v.parent_idx { next_pos = pi; break; }
                                pi += 1;
                            }
                        }
                    } else if k == "Return" || k == "Enter" {
                        tt.toggle_row(cur_idx, rm);
                    } else if k == "Space" || k == " " {
                        tt.toggle_select(cur_idx);
                    } else if k == "*" {
                        var si: i64 = 0;
                        while si < visible.len {
                            let sidx = visible[si].row_idx;
                            if visible[si].parent_idx == cur_v.parent_idx
                                && (tt.rows[sidx].has_children || tt.rows[sidx].lazy || !tt.is_leaf(sidx))
                                && !tt.rows[sidx].expanded
                            {
                                tt.toggle_row(sidx, rm);
                            }
                            si += 1;
                        }
                    }
                    if next_pos >= 0 && next_pos < visible.len {
                        tt.focused_idx = visible[next_pos].row_idx;
                        tt.reveal_focused = true;
                    }
                }
            }
            ki += 1;
        }
    }

    // Re-sample progress after toggle mutations
    ri = 0;
    while ri < tt.rows.len {
        let v, act = tt.rows[ri].branch_slide.value(rm);
        prog[ri] = kui_ui::clamp01(v);
        if act { need_anim = true; }
        ri += 1;
    }
    if need_anim && !rm { ui.request_animation_frame(); }

    let visible2 = tt.flatten_visible(prog, ui);

    // Focus fallback to nearest visible ancestor if focused row collapsed
    if tt.focused_idx >= 0 && tt.focused_idx < tt.rows.len {
        var found_vis = false;
        var v2: i64 = 0;
        while v2 < visible2.len {
            if visible2[v2].row_idx == tt.focused_idx { found_vis = true; break; }
            v2 += 1;
        }
        if !found_vis {
            var anc = tt.rows[tt.focused_idx].parent_idx;
            while anc >= 0 {
                var ok_anc = false;
                var a2: i64 = 0;
                while a2 < visible2.len {
                    if visible2[a2].row_idx == anc { ok_anc = true; break; }
                    a2 += 1;
                }
                if ok_anc { tt.focused_idx = anc; break; }
                anc = tt.rows[anc].parent_idx;
            }
        }
    }

    // Responsive column hiding matching tree_table.rs:747-760
    let root_b = ui.bounds_of(base);
    let eff_w = if root_b.size.width > 40.0 { min(root_b.size.width, ui.viewport_w) } else { ui.viewport_w };
    var shown_cols: i64[>..] = [];
    ci = 0;
    while ci < tt.columns.len {
        let hb = if tt.columns[ci].hide_below >= 0.0 {
            tt.columns[ci].hide_below
        } else if ci == 0 {
            0.0
        } else if ci == 1 {
            420.0
        } else {
            560.0
        };
        if ci == 0 || eff_w >= hb {
            shown_cols.push(ci);
        }
        ci += 1;
    }
    let extra_cols = max(0, shown_cols.len - 1);
    let content_w: f32 = 180.0 + extra_cols * 100.0 + (if tt.selectable { 44.0 } else { 0.0 });

    // Compute header select-all tri-state & expand-all presence
    var total_leaves: i64 = 0;
    var checked_leaves: i64 = 0;
    var has_expandable = false;
    var all_open = true;
    ri = 0;
    while ri < tt.rows.len {
        if tt.is_leaf(ri) {
            total_leaves += 1;
            if tt.rows[ri].selected { checked_leaves += 1; }
        }
        if tt.rows[ri].has_children || !tt.is_leaf(ri) {
            has_expandable = true;
            if !tt.rows[ri].expanded { all_open = false; }
        }
        ri += 1;
    }
    let all_checked = total_leaves > 0 && checked_leaves == total_leaves;
    let all_mixed = checked_leaves > 0 && checked_leaves < total_leaves;

    var header = kui_ui::div(ui)
        .w_full()
        .h(40.0)
        .border_b_1()
        .border_color(p.line)
        .bg(p.tray.opacity(0.40))
        .flex_row()
        .items_center();

    if tt.selectable {
        var sel_all_el = kui_ui::div(ui)
            .id_u64(sel_all_id)
            .role(kgpui::Role.CheckBox)
            .aria_label(kui::tr(ui, "Select all rows", "选择全部行"))
            .tab_index(0)
            .w(44.0)
            .h_full()
            .pl(6.0)
            .flex_none()
            .cursor_pointer()
            .focus_ring(p.focus)
            .flex_row()
            .items_center()
            .justify_center()
            .child(checkbox_el(ui, all_checked, all_mixed, p));
        if all_mixed { sel_all_el = sel_all_el.aria_toggled(kgpui::Toggled.Mixed); }
        else { sel_all_el = sel_all_el.checked(all_checked); }
        header = header.child(sel_all_el);
    }

    var sci: i64 = 0;
    while sci < shown_cols.len {
        let col_idx = shown_cols[sci];
        let col = tt.columns[col_idx];
        let sid = kui_ui::eid_index(kui_ui::eid_child(base, "tree-sort"), col_idx);
        let arrow = if tt.sort_col == col_idx { if tt.sort_asc { " ↑" } else { " ↓" } } else { "" };
        let hdr_txt: u8[>..] = str(kui::tr(ui, col.label_en, col.label_zh), arrow);
        var cell = kui_ui::div(ui)
            .h_full()
            .px_pad(12.0)
            .flex_row()
            .items_center()
            .gap(4.0);
        if col_idx == 0 {
            cell = cell.flex_1().min_w(180.0).pl(6.0);
            if has_expandable {
                let chev_ang: f32 = if all_open { 0.0 } else { -PI * 0.5 };
                cell = cell.child(
                    kui_ui::div(ui)
                        .id_u64(exp_all_id)
                        .role(kgpui::Role.Button)
                        .aria_label(if all_open { kui::tr(ui, "Collapse all", "全部收起") } else { kui::tr(ui, "Expand all", "全部展开") })
                        .tab_index(0)
                        .size(28.0)
                        .rounded(8.0)
                        .flex_none()
                        .hover_bg(p.tray)
                        .cursor_pointer()
                        .focus_ring(p.focus)
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .child(kui::glyph_chevron_rotated(ui, 16.0, p.secondary, chev_ang))
                );
            }
        } else {
            cell = cell.flex_1().min_w(100.0);
            if col.align_end { cell = cell.justify_end(); }
        }
        cell = cell.child(
            kui_ui::div(ui)
                .id_u64(sid)
                .role(kgpui::Role.Button)
                .aria_label(hdr_txt)
                .tab_index(if col.sortable { 0 } else { -1 })
                .h(28.0)
                .px_pad(6.0)
                .rounded(6.0)
                .hover_bg(p.tray)
                .cursor_pointer()
                .focus_ring(p.focus)
                .flex_row()
                .items_center()
                .child(
                    kui_ui::text_el(ui, hdr_txt)
                        .text_size(12.0)
                        .font_medium()
                        .text_color(if tt.sort_col == col_idx { p.ink } else { p.secondary })
                        .whitespace_nowrap()
                )
        );
        header = header.child(cell);
        sci += 1;
    }

    let body_h: f32 = clamp((visible2.len as f32) * 44.0, 44.0, 350.0);
    if tt.reveal_focused && tt.focused_idx >= 0 {
        var fpos: i64 = -1;
        var k2: i64 = 0;
        while k2 < visible2.len {
            if visible2[k2].row_idx == tt.focused_idx { fpos = k2; break; }
            k2 += 1;
        }
        if fpos >= 0 {
            let bst .= ui.state_of(body_id);
            let rtop = (fpos as f32) * 44.0;
            if rtop < bst.scroll_y { bst.scroll_y = rtop; }
            else if rtop + 44.0 > bst.scroll_y + body_h { bst.scroll_y = rtop + 44.0 - body_h; }
        }
        tt.reveal_focused = false;
    }

    var body = kui_ui::div(ui)
        .id_u64(body_id)
        .w_full()
        .h(body_h)
        .overflow_y_scroll()
        .flex_col();

    if visible2.len == 0 {
        body = body.child(
            kui_ui::div(ui)
                .p(16.0)
                .child(kui_ui::text_el(ui, kui::tr(ui, "Nothing to show", "暂无内容")).text_size(13.0).text_color(p.faint))
        );
    } else {
        var v2: i64 = 0;
        while v2 < visible2.len {
            let vrow = visible2[v2];
            let idx = vrow.row_idx;
            let depth = vrow.depth;
            let amt = vrow.amount;
            let row = tt.rows[idx];
            let is_parent = row.has_children || !tt.is_leaf(idx) || row.lazy;
            let is_open = row.expanded;
            let checked, mixed = tt.check_state(idx);
            let row_name = kui::tr(ui, row.name_en, row.name_zh);
            let chk_id = kui_ui::eid_index(kui_ui::eid_child(base, "tree-check"), idx);
            let retry_id = kui_ui::eid_index(kui_ui::eid_child(base, "tree-retry"), idx);
            let row_id = kui_ui::eid_index(kui_ui::eid_child(base, "tree-row"), idx);

            let row_bg = if tt.focused_idx == idx {
                p.panel.blend(p.bright.opacity(0.16))
            } else if checked {
                p.panel.blend(p.bright.opacity(0.10))
            } else {
                p.panel
            };

            var line = kui_ui::div(ui)
                .id_u64(row_id)
                .role(kgpui::Role.Row)
                .aria_label(row_name)
                .selected(checked)
                .expanded(is_open)
                .w_full()
                .h(44.0 * amt)
                .overflow_hidden()
                .opacity(amt)
                .border_b_1()
                .border_color(p.line)
                .bg(row_bg)
                .hover_bg(if checked { p.panel.blend(p.bright.opacity(0.16)) } else { p.tray })
                .cursor_pointer()
                .flex_row()
                .items_center();

            if row.loading {
                line = line.aria_description(kui::tr(ui, "Loading", "加载中"));
            } else if row.failed {
                line = line.aria_description(kui::tr(ui, "Failed to load", "加载失败"));
            }

            if tt.selectable {
                var chk_el = kui_ui::div(ui)
                    .id_u64(chk_id)
                    .role(kgpui::Role.CheckBox)
                    .aria_label(str(kui::tr(ui, "Select", "选择"), " ", row_name))
                    .tab_index(-1)
                    .w(44.0)
                    .h_full()
                    .pl(6.0)
                    .flex_none()
                    .cursor_pointer()
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(checkbox_el(ui, checked, mixed, p));
                if mixed { chk_el = chk_el.aria_toggled(kgpui::Toggled.Mixed); }
                else { chk_el = chk_el.checked(checked); }
                line = line.child(chk_el);
            }

            // Tree column with one vertical ancestor guide per depth level & rotated Down chevron
            var tree_cell = kui_ui::div(ui)
                .relative()
                .flex_1()
                .min_w(180.0)
                .h_full()
                .pl(10.0 + depth * 20.0)
                .pr(12.0)
                .gap(6.0)
                .flex_row()
                .items_center();

            var d: i64 = 0;
            while d < depth {
                tree_cell = tree_cell.child(
                    kui_ui::div(ui)
                        .absolute()
                        .top(0.0)
                        .bottom(0.0)
                        .left(10.0 + d * 20.0 + 12.0)
                        .w(1.0)
                        .bg(p.line)
                );
                d += 1;
            }

            let indicator = if row.loading {
                kui::glyph_spinner(ui, 16.0, if rm { 0.25 } else { ((now * 1.4) as f32) }, p.secondary)
            } else if row.failed {
                kui::glyph_icon(ui, kui::Glyph.Alert, 16.0, p.danger)
            } else if is_parent {
                let ang: f32 = if is_open { 0.0 } else { -PI * 0.5 };
                kui::glyph_chevron_rotated(ui, 16.0, if is_open { p.ink } else { p.faint }, ang)
            } else {
                kui_ui::div(ui).size(16.0).flex_none()
            };

            var name_el = kui_ui::text_el(ui, row_name)
                .text_size(14.0)
                .text_color(p.ink)
                .truncate();
            if is_parent { name_el = name_el.font_medium(); }

            tree_cell = tree_cell
                .child(
                    kui_ui::div(ui)
                        .size(24.0)
                        .flex_none()
                        .rounded(6.0)
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .child(indicator)
                )
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w(0.0)
                        .child(name_el)
                );

            if row.failed {
                let retry_lbl = kui::tr(ui, "Retry", "重试");
                tree_cell = tree_cell.child(
                    kui_ui::div(ui)
                        .id_u64(retry_id)
                        .role(kgpui::Role.Button)
                        .aria_label(retry_lbl)
                        .tab_index(0)
                        .flex_none()
                        .h(28.0)
                        .px_pad(10.0)
                        .rounded_full()
                        .bg(p.panel)
                        .border_1()
                        .border_color(p.danger.opacity(0.40))
                        .cursor_pointer()
                        .focus_ring(p.focus)
                        .flex_row()
                        .items_center()
                        .child(kui_ui::text_el(ui, retry_lbl).text_size(12.0).font_medium().text_color(p.danger).whitespace_nowrap())
                );
            }

            line = line.child(tree_cell);

            var sc2: i64 = 1;
            while sc2 < shown_cols.len {
                let col_idx = shown_cols[sc2];
                let val_txt = row_cell_val(row, col_idx, ui);
                var data_cell = kui_ui::div(ui)
                    .flex_1()
                    .min_w(100.0)
                    .px_pad(12.0)
                    .flex_row()
                    .items_center()
                    .child(kui_ui::text_el(ui, val_txt).text_size(14.0).text_color(p.secondary).whitespace_nowrap());
                if tt.columns[col_idx].align_end { data_cell = data_cell.justify_end(); }
                line = line.child(data_cell);
                sc2 += 1;
            }

            body = body.child(line);
            v2 += 1;
        }
    }

    let inner_table = kui_ui::div(ui)
        .w_full()
        .min_w(content_w)
        .flex_col()
        .child(header)
        .child(body);

    kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.TreeGrid)
        .aria_label(kui::tr(ui, tt.label_en, tt.label_zh))
        .tab_index(0)
        .focus_ring(p.focus)
        .w_full()
        .rounded(r)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .overflow_x_scroll()
        .flex_col()
        .child(inner_table)
}

var g_tt: TreeTable = TreeTable { id_str: "tree-table", .. };
var g_tt_fail_once: bool = true;
var g_tt_load_pending: bool = false;
var g_tt_load_started: f64 = 0.0;
var g_tt_load_target: u8[..48] = [];

fn seed_demo_tree(tt: TreeTable&) {
    tt = new("tree-table", "Resources", "资源");
    tt.columns.push(TreeColumn { label_en: "Name", label_zh: "名称", align_end: false });
    tt.columns.push(TreeColumn { label_en: "Resources", label_zh: "资源", align_end: true });
    tt.columns.push(TreeColumn { label_en: "Monthly", label_zh: "每月", align_end: true });

    let seed: TreeTableRow[11] = [
        make_row("platform", "Platform", "平台", "48", "$4,450", -1, false, true),
        make_row("api", "API", "API", "16", "$2,150", 0, false, false),
        make_row("auth", "Authentication", "身份验证", "8", "$1,180", 0, false, false),
        make_row("database", "Database", "数据库", "6", "$420", 0, false, false),
        make_row("storage", "Storage", "存储", "4", "$210", 0, false, false),
        make_row("metrics", "Metrics", "指标", "3", "$180", 0, false, false),
        make_row("preview", "Preview", "预览", "2", "$120", 0, false, false),
        make_row("search", "Search", "搜索", "2", "$110", 0, false, false),
        make_row("cache", "Cache", "缓存", "2", "$80", 0, false, false),
        make_row("growth", "Growth", "增长", "7", "$600", -1, true, true),
        make_row("design", "Design", "设计", "4", "$320", -1, false, false),
    ];
    tt.rows.resize(11, TreeTableRow {});
    var i: i64 = 0;
    while i < 11 {
        tt.rows[i] = seed[i];
        i += 1;
    }
    tt.set_expanded("platform", true);
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let rm = kui::disabled_motion() || ui.reduced_motion;
    if ui.begin_demo("demo:tree-table", false) {
        seed_demo_tree(g_tt);
        g_tt_fail_once = true;
        g_tt_load_pending = false;
        g_tt_load_target.resize(0);
    }

    // Host-side 300ms async lazy-load simulation matching TreeExample
    let now = kui_ui::now_secs();
    if g_tt_load_pending {
        if now - g_tt_load_started >= 0.30 {
            g_tt_load_pending = false;
            if g_tt_fail_once {
                g_tt_fail_once = false;
                let empty_kids: TreeTableRow[>..] = [];
                g_tt.resolve_children(g_tt_load_target, false, empty_kids, rm);
            } else {
                var kids: TreeTableRow[>..] = [];
                kids.resize(1, TreeTableRow {});
                kids[0] = make_row("campaign", "Campaign analytics", "活动分析", "7", "$600", -1, false, false);
                g_tt.resolve_children(g_tt_load_target, true, kids, rm);
            }
        } else {
            ui.request_animation_frame();
        }
    }

    let table_el = g_tt.render(ui);
    if g_tt.last_event == TreeTableEvent.LoadRequested {
        g_tt_load_pending = true;
        g_tt_load_started = now;
        g_tt_load_target.resize(0);
        g_tt_load_target.append(g_tt.last_event_id);
        ui.request_animation_frame();
    }

    kui_ui::div(ui)
        .w_full()
        .max_w(680.0)
        .flex_col()
        .items_center()
        .justify_center()
        .child(table_el)
}
