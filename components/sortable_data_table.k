// SortableTable — Stable text or numeric sorting with row identities preserved,
// animated row reordering, rotated sort indicator, horizontal scroll viewport,
// and multi-row selection checkboxes.
// Pure-K port of KUI registry/src/components/sortable_data_table.rs + family_story/navigation.rs.

namespace kui_sortable_data_table;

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

struct TableColumn {
    name: const u8[:] = "",
    numeric: bool = false,
}

struct StoredColumn {
    name_off: i64 = 0,
    name_len: i64 = 0,
    numeric: bool = false,
}

struct CellSpan {
    off: i64 = 0,
    len: i64 = 0,
}

struct TableSorted {
    column: i64 = -1,
    descending: bool = false,
    fired: bool = false,
}

struct TableSelection {
    selected_count: i64 = 0,
    fired: bool = false,
}

root struct SortableTable {
    id_str: const u8[:] = "sortable-data-table",
    str_pool: u8[>..] = [],
    title_off: i64 = 0,
    title_len: i64 = 0,
    columns: StoredColumn[>..] = [],
    cells: CellSpan[>..] = [],
    row_count: i64 = 0,
    order: i64[>..] = [],
    selected: bool[>..] = [],
    positions: kui_ui::Slide[>..] = [],
    arrows: kui_ui::Slide[>..] = [],
    sort_col: i64 = -1,
    sort_desc: bool = false,
    sorted_changed: bool = false,
    selection_changed: bool = false,
}

fn pool_intern(st: SortableTable&, s: const u8[:]) -> i64, i64 {
    let off = st.str_pool.len;
    if s.len > 0 { st.str_pool.append(s); }
    return off, s.len;
}

fn pool_slice(st: const SortableTable&, off: i64, len: i64) -> const u8[:] {
    if len <= 0 || off < 0 || off + len > st.str_pool.len { return ""; }
    st.str_pool[off..(off + len)]
}

fn col_name(st: const SortableTable&, col: i64) -> const u8[:] {
    if col < 0 || col >= st.columns.len { return ""; }
    pool_slice(st, st.columns[col].name_off, st.columns[col].name_len)
}

fn cell_text(st: const SortableTable&, row: i64, col: i64) -> const u8[:] {
    let nc = st.columns.len;
    if row < 0 || row >= st.row_count || col < 0 || col >= nc { return ""; }
    let span = st.cells[row * nc + col];
    pool_slice(st, span.off, span.len)
}

fn reset_table(st: SortableTable&, id: const u8[:], title: const u8[:]) {
    st.id_str = id;
    st.str_pool.resize(0);
    let toff, tlen = pool_intern(st, title);
    st.title_off = toff;
    st.title_len = tlen;
    st.columns.resize(0);
    st.cells.resize(0);
    st.row_count = 0;
    st.order.resize(0);
    st.selected.resize(0);
    st.positions.resize(0);
    st.arrows.resize(0);
    st.sort_col = -1;
    st.sort_desc = false;
    st.sorted_changed = false;
    st.selection_changed = false;
}

fn add_column(st: SortableTable&, name: const u8[:], numeric: bool) {
    let off, len = pool_intern(st, name);
    st.columns.push(StoredColumn { name_off: off, name_len: len, numeric: numeric });
    st.arrows.push(kui_ui::slide_new(0.0));
}

fn add_row(st: SortableTable&, row_cells: const (const u8[:])[:]) {
    let nc = st.columns.len;
    let ridx = st.row_count;
    var c: i64 = 0;
    while c < nc {
        let s: const u8[:] = if c < row_cells.len { row_cells[c] } else { "" };
        let off, len = pool_intern(st, s);
        st.cells.push(CellSpan { off: off, len: len });
        c += 1;
    }
    st.order.push(ridx);
    st.selected.push(false);
    st.positions.push(kui_ui::slide_new(ridx));
    st.row_count += 1;
}

fn init_demo_table(st: SortableTable&, id: const u8[:], ui: const kui_ui::Ui&) {
    reset_table(st, id, kui::tr(ui, "Project health", "项目健康度"));
    add_column(st, kui::tr(ui, "Project", "项目"), false);
    add_column(st, kui::tr(ui, "Owner", "负责人"), false);
    add_column(st, kui::tr(ui, "Status", "状态"), false);
    add_column(st, kui::tr(ui, "Due", "截止日期"), false);
    add_column(st, kui::tr(ui, "Score", "评分"), true);

    let r0: (const u8[:])[5] = [kui::tr(ui, "Docs refresh", "文档更新"), "Marcus Johnson", kui::tr(ui, "Done", "已完成"), "Sep 18", "97"];
    let r1: (const u8[:])[5] = [kui::tr(ui, "Aurora redesign", "极光改版"), "Emma Collins", kui::tr(ui, "In review", "审核中"), "Oct 2", "92"];
    let r2: (const u8[:])[5] = [kui::tr(ui, "Billing migration", "账单迁移"), "Noah Williams", kui::tr(ui, "On track", "进度正常"), "Oct 14", "86"];
    let r3: (const u8[:])[5] = [kui::tr(ui, "Mobile onboarding", "移动端入门"), "Ari Singh", kui::tr(ui, "On track", "进度正常"), "Nov 6", "78"];
    let r4: (const u8[:])[5] = [kui::tr(ui, "Cinder analytics", "分析面板"), "Hadi Park", kui::tr(ui, "At risk", "有风险"), "Sep 28", "64"];
    add_row(st, r0);
    add_row(st, r1);
    add_row(st, r2);
    add_row(st, r3);
    add_row(st, r4);
}

fn cmp_str(a: const u8[:], b: const u8[:]) -> i64 {
    let n = min(a.len, b.len);
    var i: i64 = 0;
    while i < n {
        if a[i] != b[i] {
            return if a[i] < b[i] { -1 } else { 1 };
        }
        i += 1;
    }
    if a.len < b.len { -1 } else if a.len > b.len { 1 } else { 0 }
}

// Strict f64 parser matching Rust `str::parse::<f64>()` for numeric columns.
fn parse_f64_strict(s: const u8[:]) -> f64, bool {
    var i: i64 = 0;
    while i < s.len && (s[i] == ' ' || s[i] == '\t') { i += 1; }
    var end = s.len;
    while end > i && (s[end - 1] == ' ' || s[end - 1] == '\t') { end -= 1; }
    if i >= end { return 0.0, false; }

    var neg = false;
    if s[i] == '-' { neg = true; i += 1; }
    else if s[i] == '+' { i += 1; }

    var val: f64 = 0.0;
    var has_digits = false;
    while i < end && s[i] >= '0' && s[i] <= '9' {
        val = val * 10.0 + (s[i] - '0');
        has_digits = true;
        i += 1;
    }
    if i < end && s[i] == '.' {
        i += 1;
        var scale: f64 = 0.1;
        while i < end && s[i] >= '0' && s[i] <= '9' {
            val += (s[i] - '0') * scale;
            scale *= 0.1;
            has_digits = true;
            i += 1;
        }
    }
    if !has_digits { return 0.0, false; }
    if i < end && (s[i] == 'e' || s[i] == 'E') {
        i += 1;
        var eneg = false;
        if i < end && s[i] == '-' { eneg = true; i += 1; }
        else if i < end && s[i] == '+' { i += 1; }
        var exp_v: i64 = 0;
        var has_exp = false;
        while i < end && s[i] >= '0' && s[i] <= '9' {
            exp_v = exp_v * 10 + (s[i] - '0');
            has_exp = true;
            i += 1;
        }
        if !has_exp { return 0.0, false; }
        let p10 = pow(10.0, (if eneg { -exp_v } else { exp_v }) as f64);
        val *= p10;
    }
    if i != end { return 0.0, false; }
    return if neg { -val } else { val }, true;
}

fn sort_rows(st: SortableTable&, ui: kui_ui::Ui&, col: i64, descending: bool) {
    if col < 0 || col >= st.columns.len { return; }
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let numeric = st.columns[col].numeric;
    // Stable insertion sort preserving row identity order on ties
    var i: i64 = 1;
    while i < st.order.len {
        let key = st.order[i];
        var j: i64 = i - 1;
        while j >= 0 {
            let lhs_idx = st.order[j];
            let lhs = cell_text(st, lhs_idx, col);
            let rhs = cell_text(st, key, col);
            var cmp: i64 = 0;
            if numeric {
                let xv, xok = parse_f64_strict(lhs);
                let yv, yok = parse_f64_strict(rhs);
                if xok && yok {
                    cmp = if xv < yv { -1 } else if xv > yv { 1 } else { 0 };
                } else {
                    cmp = cmp_str(lhs, rhs);
                }
            } else {
                cmp = cmp_str(lhs, rhs);
            }
            let out_of_order = if descending { cmp < 0 } else { cmp > 0 };
            if !out_of_order { break; }
            st.order[j + 1] = st.order[j];
            j -= 1;
        }
        st.order[j + 1] = key;
        i += 1;
    }

    var pi: i64 = 0;
    while pi < st.order.len {
        let ridx = st.order[pi];
        st.positions[ridx].duration(pi, 0.28, rm);
        pi += 1;
    }
    st.arrows[col].duration(if descending { 1.0 } else { 0.0 }, 0.18, rm);
    st.sort_col = col;
    st.sort_desc = descending;
    st.sorted_changed = true;
}

fn render_check(ui: kui_ui::Ui&, eid: u64, name: const u8[:], checked: bool, p: kui::Paint, r: f32) -> kui_ui::El {
    var box_el = kui_ui::div(ui)
        .size(15.0)
        .rounded(r)
        .border_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .justify_center();
    if checked {
        box_el = box_el
            .bg(p.bright)
            .child(kui::glyph_icon(ui, kui::Glyph.Check, 11.0, p.inverse));
    }
    kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.CheckBox)
        .aria_label(name)
        .checked(checked)
        .tab_index(0)
        .size(32.0)
        .flex_none()
        .rounded(r)
        .flex_row()
        .items_center()
        .justify_center()
        .hover_bg(p.hover)
        .active_bg(p.line)
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(box_el)
}

fn selected_count(st: const SortableTable&) -> i64 {
    var c: i64 = 0;
    var i: i64 = 0;
    while i < st.selected.len {
        if st.selected[i] { c += 1; }
        i += 1;
    }
    c
}

fn render(st: SortableTable&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash(st.id_str);
    let fit_w: f32 = max(1.0, min(680.0, ui.viewport_w - 24.0));
    st.sorted_changed = false;
    st.selection_changed = false;

    let all_checked = st.row_count > 0 && selected_count(st) == st.row_count;
    let all_id = kui_ui::eid_child(base, "all");
    if ui.was_clicked(all_id) {
        let next = !all_checked;
        var si: i64 = 0;
        while si < st.selected.len {
            st.selected[si] = next;
            si += 1;
        }
        st.selection_changed = true;
    }

    var c: i64 = 0;
    while c < st.columns.len {
        let hid = kui_ui::eid_index(kui_ui::eid_child(base, "heading"), c);
        if ui.was_clicked(hid) {
            let desc = st.sort_col == c && !st.sort_desc;
            sort_rows(st, ui, c, desc);
        }
        c += 1;
    }

    var ri: i64 = 0;
    while ri < st.row_count {
        let cid = kui_ui::eid_index(kui_ui::eid_child(base, "select"), ri);
        if ui.was_clicked(cid) {
            st.selected[ri] = !st.selected[ri];
            st.selection_changed = true;
        }
        ri += 1;
    }

    let all_now = st.row_count > 0 && selected_count(st) == st.row_count;
    var anim_active = false;

    var head = kui_ui::div(ui)
        .w_full()
        .bg(p.stage)
        .flex_row()
        .items_center()
        .child(render_check(ui, all_id, kui::tr(ui, "Select all rows", "选择所有行"), all_now, p, r));

    var hc: i64 = 0;
    while hc < st.columns.len {
        let hid = kui_ui::eid_index(kui_ui::eid_child(base, "heading"), hc);
        let cname = col_name(st, hc);
        let active = st.sort_col == hc;
        let arr_val, arr_act = st.arrows[hc].value(rm);
        if arr_act { anim_active = true; }
        var hbtn = kui_ui::div(ui)
            .id_u64(hid)
            .role(kgpui::Role.Button)
            .aria_label(cname)
            .tab_index(0)
            .flex_1()
            .min_w(80.0)
            .h(34.0)
            .px_pad(10.0)
            .rounded(r)
            .flex_row()
            .items_center()
            .justify_start()
            .gap(6.0)
            .cursor_pointer()
            .hover_bg(p.hover)
            .active_bg(p.line)
            .focus_ring(p.focus)
            .child(
                kui_ui::text_el(ui, cname)
                    .text_size(13.0)
                    .text_color(p.ink)
                    .truncate()
            );
        if active {
            // glyph_chevron_rotated: 0 rad = Down, PI rad = Up. Ascending (arr_val=0) -> PI (Up), descending (arr_val=1) -> 0 (Down).
            let angle: f32 = (1.0 - arr_val) * 3.14159265;
            hbtn = hbtn.child(
                kui_ui::div(ui)
                    .flex_none()
                    .child(kui::glyph_chevron_rotated(ui, 12.0, p.faint, angle))
            );
        }
        head = head.child(hbtn);
        hc += 1;
    }

    var table = kui_ui::div(ui)
        .w_full()
        .min_w(st.columns.len * 100.0)
        .flex_col()
        .child(head);

    var at: i64 = 0;
    while at < st.order.len {
        let ridx = st.order[at];
        let pos_val, pos_act = st.positions[ridx].value(rm);
        if pos_act { anim_active = true; }
        let offset = 40.0 * (pos_val - at);
        let is_sel = st.selected[ridx];
        let cid = kui_ui::eid_index(kui_ui::eid_child(base, "select"), ridx);
        var line = kui_ui::div(ui)
            .relative()
            .top(offset)
            .w_full()
            .h(40.0)
            .bg(if is_sel { p.stage } else { p.panel })
            .border_t_1()
            .border_color(p.line)
            .flex_row()
            .items_center()
            .child(render_check(ui, cid, kui::tr(ui, "Select row", "选择行"), is_sel, p, r));

        var cc: i64 = 0;
        while cc < st.columns.len {
            let txt = cell_text(st, ridx, cc);
            line = line.child(
                kui_ui::div(ui)
                    .flex_1()
                    .min_w(80.0)
                    .px_pad(8.0)
                    .child(
                        kui_ui::text_el(ui, txt)
                            .text_size(12.0)
                            .text_color(p.ink)
                            .truncate()
                    )
            );
            cc += 1;
        }
        table = table.child(line);
        at += 1;
    }

    if anim_active { ui.request_animation_frame(); }

    let scroll_id = kui_ui::eid_child(base, "table-scroll");
    let scroller = kui_ui::div(ui)
        .id_u64(scroll_id)
        .w_full()
        .overflow_x_scroll()
        .child(table);

    let title_txt = pool_slice(st, st.title_off, st.title_len);
    kui_ui::div(ui)
        .id_u64(base)
        .w(fit_w)
        .rounded(r)
        .bg(p.panel)
        .text_color(p.ink)
        .border_1()
        .border_color(p.line)
        .overflow_hidden()
        .flex_col()
        .child(
            kui_ui::div(ui)
                .w_full()
                .px_pad(12.0)
                .py_pad(8.0)
                .child(
                    kui_ui::text_el(ui, title_txt)
                        .text_size(15.0)
                        .text_color(p.ink)
                )
        )
        .child(scroller)
}

var g_st: SortableTable = SortableTable {};

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    if ui.begin_demo("demo:sortable-data-table", true) {
        init_demo_table(g_st, "demo-sortable-data-table", ui);
    }
    render(g_st, ui)
}
