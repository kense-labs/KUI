// DataGrid — Virtual, editable spreadsheet with stable backing row indices,
// GridTracks column solver, horizontal scroll + frozen gutter, 8-Slide selection frame,
// virtual-row FLIP sort animation, floating overlay popovers, drag-fill, and RFC-4180 CSV export.
// Pure-K port of KUI registry/src/components/data_grid.rs + family_story/navigation.rs.

namespace kui_data_grid;

import std;
import math;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import engine.text;
import foundation.theme;
import primitives.control;
import primitives.editor;
import primitives.family;
import primitives.flyout;
import primitives.glyph;
import primitives.clipboard;

const DEMO_TOTAL_ROWS: i64 = 10000;
const ROW_H: f32 = 31.0;
const BODY_H: f32 = 310.0;
const HEADER_H: f32 = 32.0;
const GUTTER_W: f32 = 32.0;

struct CsvDownload {
    enabled: bool = false,
}

struct GridExport {
    filename: u8[..96] = [],
    csv: u8[>..] = [],
}

struct CellEdited {
    row: i64 = 0,
    column: i64 = 0,
    value: u8[..128] = [],
}

struct GridCell {
    row: i64 = 0,
    col: i64 = 0,
}

enum GridPanel {
    None,
    Filters,
    Columns,
}

struct GridTracks {
    width: f32 = 520.0,
    gutter: f32 = 32.0,
    columns: f32[>..] = [],
}

struct CellOverride {
    row: i64 = 0,
    col: i64 = 0,
    value: u8[..128] = [],
}

struct EditFlash {
    row: i64 = 0,
    col: i64 = 0,
    clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
}

struct RowMove {
    data_row: i64 = 0,
    slide: kui_ui::Slide = kui_ui::Slide {},
}

struct HeaderStr {
    buf: u8[..64] = [],
}

root struct DataGrid {
    id_str: const u8[:],
    title: u8[..96] = [],
    headers: HeaderStr[>..] = [],
    // Generic custom data store (flat UTF-8 arena + per-cell offset/length)
    virtual_demo: bool = false,
    demo_chinese: bool = false,
    num_rows: i64 = 0,
    num_cols: i64 = 0,
    data_arena: u8[>..] = [],
    cell_off: i32[>..] = [],
    cell_len: i32[>..] = [],

    visible_cols: i64[>..] = [],
    panel: GridPanel = GridPanel.None,
    search: kui::Editor = kui::Editor { id: 0, .. },
    col_filters: kui::Editor[>..] = [],
    cell_editor: kui::Editor = kui::Editor { id: 0, .. },
    order: i64[>..] = [],
    moving: RowMove[>..] = [],
    sorted_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    edits: EditFlash[>..] = [],
    scroll_y: f32 = 0.0,
    scroll_x: f32 = 0.0,
    viewport_width: f32 = 0.0,
    min_column_width: f32 = 94.0,
    max_panel_width: f32 = 680.0,

    anchor: GridCell = GridCell {},
    active: GridCell = GridCell {},
    editing_row: i64 = -1,
    editing_col: i64 = -1,
    sort_col: i64 = -1,
    sort_desc: bool = false,

    // 8-Slide selection frame [rx0, rx1, ry0, ry1, ax0, ax1, ay0, ay1]
    sel_slides: kui_ui::Slide[8] = [
        kui_ui::Slide {}, kui_ui::Slide {}, kui_ui::Slide {}, kui_ui::Slide {},
        kui_ui::Slide {}, kui_ui::Slide {}, kui_ui::Slide {}, kui_ui::Slide {},
    ],
    sel_init: bool = false,
    sel_last_w: f32 = 0.0,
    sel_last_cols: i64 = 0,

    originals: CellOverride[>..] = [],
    overrides: CellOverride[>..] = [],
    dragging: bool = false,
    fill: bool = false,

    // Emitted events for callers & tests
    edited_events: CellEdited[>..] = [],
    has_export: bool = false,
    last_export: GridExport = GridExport {},
}

fn to_lower_ascii(c: u8) -> u8 {
    if c >= 'A' && c <= 'Z' { return c + 32; }
    c
}

fn str_eq_ci(a: const u8[:], b: const u8[:]) -> bool {
    if a.len != b.len { return false; }
    var i: i64 = 0;
    while i < a.len {
        if to_lower_ascii(a[i]) != to_lower_ascii(b[i]) { return false; }
        i += 1;
    }
    true
}

fn contains_ci(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    if hay.len < needle.len { return false; }
    let limit = hay.len - needle.len + 1;
    var i: i64 = 0;
    while i < limit {
        var ok = true;
        var j: i64 = 0;
        while j < needle.len {
            if to_lower_ascii(hay[i + j]) != to_lower_ascii(needle[j]) {
                ok = false;
                break;
            }
            j += 1;
        }
        if ok { return true; }
        i += 1;
    }
    false
}

fn trim_bounds(s: const u8[:]) -> i64, i64 {
    var lo: i64 = 0;
    var hi: i64 = s.len;
    while lo < hi && (s[lo] == ' ' || s[lo] == '\t' || s[lo] == '\n' || s[lo] == '\r') { lo += 1; }
    while hi > lo && (s[hi - 1] == ' ' || s[hi - 1] == '\t' || s[hi - 1] == '\n' || s[hi - 1] == '\r') { hi -= 1; }
    return lo, hi;
}

fn parse_numeric(raw: const u8[:]) -> f64, bool {
    var lo, hi = trim_bounds(raw);
    if lo < hi && raw[lo] == '$' { lo += 1; }
    if lo < hi && raw[hi - 1] == '%' { hi -= 1; }
    if lo >= hi { return 0.0, false; }

    var neg = false;
    if raw[lo] == '-' {
        neg = true;
        lo += 1;
    } else if raw[lo] == '+' {
        lo += 1;
    }
    if lo >= hi { return 0.0, false; }

    var val: f64 = 0.0;
    var frac: f64 = 0.0;
    var frac_div: f64 = 1.0;
    var in_frac = false;
    var digits: i64 = 0;
    var i = lo;
    while i < hi {
        let ch = raw[i];
        if ch == ',' {
            i += 1;
            continue;
        }
        if ch == '.' {
            if in_frac { return 0.0, false; }
            in_frac = true;
            i += 1;
            continue;
        }
        if ch < '0' || ch > '9' { return 0.0, false; }
        let d = (ch - '0') as f64;
        if in_frac {
            frac_div = frac_div * 10.0;
            frac = frac + d / frac_div;
        } else {
            val = val * 10.0 + d;
        }
        digits += 1;
        i += 1;
    }
    if digits == 0 { return 0.0, false; }
    var res = val + frac;
    if neg { res = -res; }
    return res, true;
}

fn matches_filter(value: const u8[:], query_raw: const u8[:]) -> bool {
    let qlo, qhi = trim_bounds(query_raw);
    if qlo >= qhi { return true; }
    let q = query_raw[qlo..qhi];

    // Numeric operators: >=, <=, >, <
    if q.len >= 2 && q[0] == '>' && q[1] == '=' {
        let nv, ok1 = parse_numeric(value);
        let qv, ok2 = parse_numeric(q[2..q.len]);
        return ok1 && ok2 && nv >= qv;
    }
    if q.len >= 2 && q[0] == '<' && q[1] == '=' {
        let nv, ok1 = parse_numeric(value);
        let qv, ok2 = parse_numeric(q[2..q.len]);
        return ok1 && ok2 && nv <= qv;
    }
    if q.len >= 1 && q[0] == '>' {
        let nv, ok1 = parse_numeric(value);
        let qv, ok2 = parse_numeric(q[1..q.len]);
        return ok1 && ok2 && nv > qv;
    }
    if q.len >= 1 && q[0] == '<' {
        let nv, ok1 = parse_numeric(value);
        let qv, ok2 = parse_numeric(q[1..q.len]);
        return ok1 && ok2 && nv < qv;
    }
    if q.len >= 1 && q[0] == '=' {
        return str_eq_ci(value, q[1..q.len]);
    }
    if q.len >= 1 && q[0] == '!' {
        return !contains_ci(value, q[1..q.len]);
    }
    contains_ci(value, q)
}

fn cmp_str_lex(a: const u8[:], b: const u8[:]) -> i64 {
    let n = min(a.len, b.len);
    var i: i64 = 0;
    while i < n {
        if a[i] < b[i] { return -1; }
        if a[i] > b[i] { return 1; }
        i += 1;
    }
    if a.len < b.len { return -1; }
    if a.len > b.len { return 1; }
    0
}

fn pad2(n: i64) -> u8[>..] {
    if n < 10 { str("0", n) } else { str(n) }
}

fn demo_cell_text(row: i64, col: i64, chinese: bool) -> u8[>..] {
    let names: const u8[:][8] = [
        "Northwind", "Lumen", "Cedar", "Brightline",
        "Aurora", "Redwood", "Bluebird", "Cinder",
    ];
    let owners: const u8[:][4] = ["Owen Park", "Tyler Hayes", "Marcus Johnson", "Priya Raman"];
    let regions_en: const u8[:][4] = ["North America", "Europe", "Asia Pacific", "Latin America"];
    let regions_zh: const u8[:][4] = ["北美", "欧洲", "亚太", "拉丁美洲"];
    let stages_en: const u8[:][4] = ["Closed won", "Proposal", "Discovery", "Negotiation"];
    let stages_zh: const u8[:][4] = ["已签约", "提案", "调研", "谈判"];

    var out: u8[>..] = [];
    match col {
        0 => { format(out, names[row % 8], " ", if chinese { "货运" } else { "Freight" }); },
        1 => { out.append(owners[(row / 3) % 4]); },
        2 => { out.append(if chinese { regions_zh[(row / 5) % 4] } else { regions_en[(row / 5) % 4] }); },
        3 => { out.append(if chinese { stages_zh[(row / 7) % 4] } else { stages_en[(row / 7) % 4] }); },
        4 => { format(out, 40 + (row * 65) % 720); },
        5 => { format(out, "$", (40 + (row * 65) % 720) * 240); },
        6 => { format(out, 58 + (row * 7) % 43, "%"); },
        _ => {
            let mm = pad2(1 + row % 12);
            let dd = pad2(1 + (row / 12) % 28);
            format(out, "2027-", mm, "-", dd);
        },
    }
    out
}

fn cell_text(dg: const DataGrid&, row: i64, col: i64) -> u8[>..] {
    var oi: i64 = 0;
    while oi < dg.overrides.len {
        if dg.overrides[oi].row == row && dg.overrides[oi].col == col {
            var out: u8[>..] = [];
            out.append(dg.overrides[oi].value);
            return out;
        }
        oi += 1;
    }
    if dg.virtual_demo {
        return demo_cell_text(row, col, dg.demo_chinese);
    }
    let idx = row * dg.num_cols + col;
    if idx >= 0 && idx < dg.cell_off.len {
        let off = dg.cell_off[idx] as i64;
        let ln = dg.cell_len[idx] as i64;
        var out: u8[>..] = [];
        if ln > 0 && off >= 0 && off + ln <= dg.data_arena.len {
            out.append(dg.data_arena[off..(off + ln)]);
        }
        return out;
    }
    var empty: u8[>..] = [];
    empty
}

fn find_override(list: const CellOverride[:], row: i64, col: i64) -> i64 {
    var i: i64 = 0;
    while i < list.len {
        if list[i].row == row && list[i].col == col { return i; }
        i += 1;
    }
    -1
}

fn write_cell(dg: DataGrid&, row: i64, col: i64, val: const u8[:], rm: bool) {
    let cur = cell_text(dg, row, col);
    if cur == val { return; }

    // Record original value on first modification so reset() can restore and emit CellEdited.
    if find_override(dg.originals, row, col) < 0 {
        var orig = CellOverride { row: row, col: col, value: [] };
        let on = min(cur.len, 128);
        if on > 0 { orig.value.append(cur[0..on]); }
        dg.originals.push(orig);
    }

    var new_val: u8[..128] = [];
    let vn = min(val.len, 128);
    if vn > 0 { new_val.append(val[0..vn]); }

    let ov_idx = find_override(dg.overrides, row, col);
    if ov_idx >= 0 {
        dg.overrides[ov_idx].value = new_val;
    } else {
        dg.overrides.push(CellOverride { row: row, col: col, value: new_val });
    }

    // Restart edit flash PhaseClock (0.9s)
    var found_f = false;
    var fi: i64 = 0;
    while fi < dg.edits.len {
        if dg.edits[fi].row == row && dg.edits[fi].col == col {
            dg.edits[fi].clock.restart(rm);
            found_f = true;
            break;
        }
        fi += 1;
    }
    if !found_f {
        var ef = EditFlash { row: row, col: col, clock: kui_ui::phase_clock_new() };
        ef.clock.restart(rm);
        dg.edits.push(ef);
    }

    dg.edited_events.push(CellEdited { row: row, column: col, value: new_val });
}

fn init_table(dg: DataGrid&, id: const u8[:], title: const u8[:], headers: const (const u8[:])[:]) {
    dg.id_str = id;
    dg.title.resize(0);
    let tn = min(title.len, 96);
    if tn > 0 { dg.title.append(title[0..tn]); }
    dg.virtual_demo = false;
    dg.demo_chinese = false;
    dg.num_rows = 0;
    dg.num_cols = headers.len;
    dg.data_arena.resize(0);
    dg.cell_off.resize(0);
    dg.cell_len.resize(0);

    dg.headers.resize(headers.len, HeaderStr {});
    dg.visible_cols.resize(0);
    dg.col_filters.resize(headers.len, kui::Editor { id: 0, .. });
    var i: i64 = 0;
    while i < headers.len {
        var hs = HeaderStr {};
        let hn = min(headers[i].len, 64);
        if hn > 0 { hs.buf.append(headers[i][0..hn]); }
        dg.headers[i] = hs;
        dg.visible_cols.push(i);
        dg.col_filters[i] = kui::editor_new(str(id, "-flt-", i), kui::InputMode.Single, "Filter value");
        i += 1;
    }

    dg.search = kui::editor_new(str(id, "-search"), kui::InputMode.Search, "Search rows");
    dg.cell_editor = kui::editor_new(str(id, "-cell-ed"), kui::InputMode.Single, "");
    dg.panel = GridPanel.None;
    dg.order.resize(0);
    dg.moving.resize(0);
    dg.sorted_clock.stop();
    dg.edits.resize(0);
    dg.scroll_y = 0.0;
    dg.scroll_x = 0.0;
    dg.viewport_width = 0.0;
    dg.min_column_width = 94.0;
    dg.max_panel_width = 680.0;
    dg.anchor = GridCell { row: 0, col: 0 };
    dg.active = GridCell { row: 0, col: 0 };
    dg.editing_row = -1;
    dg.editing_col = -1;
    dg.sort_col = -1;
    dg.sort_desc = false;
    dg.sel_init = false;
    dg.originals.resize(0);
    dg.overrides.resize(0);
    dg.dragging = false;
    dg.fill = false;
    dg.edited_events.resize(0);
    dg.has_export = false;
}

fn add_row(dg: DataGrid&, cells: const (const u8[:])[:]) {
    let cols = dg.num_cols;
    var c: i64 = 0;
    while c < cols {
        let off = dg.data_arena.len as i32;
        var ln: i32 = 0;
        if c < cells.len {
            let s = cells[c];
            dg.data_arena.append(s);
            ln = s.len as i32;
        }
        dg.cell_off.push(off);
        dg.cell_len.push(ln);
        c += 1;
    }
    let row_idx = dg.num_rows;
    dg.num_rows += 1;
    dg.order.push(row_idx);
}

fn with_min_column_width(dg: DataGrid&, width: f32) {
    dg.min_column_width = clamp(width, 72.0, 360.0);
}

fn demo_header_for(col: i64, chinese: bool) -> const u8[:] {
    match col {
        0 => if chinese { "客户" } else { "Account" },
        1 => if chinese { "负责人" } else { "Owner" },
        2 => if chinese { "区域" } else { "Region" },
        3 => if chinese { "阶段" } else { "Stage" },
        4 => if chinese { "席位" } else { "Seats" },
        5 => "ARR",
        6 => if chinese { "健康度" } else { "Health" },
        _ => if chinese { "续约日期" } else { "Renews" },
    }
}

fn init_grid(dg: DataGrid&, id: const u8[:], chinese: bool = false) {
    let hdrs: (const u8[:])[8] = [
        demo_header_for(0, chinese),
        demo_header_for(1, chinese),
        demo_header_for(2, chinese),
        demo_header_for(3, chinese),
        demo_header_for(4, chinese),
        demo_header_for(5, chinese),
        demo_header_for(6, chinese),
        demo_header_for(7, chinese),
    ];
    let title: const u8[:] = if chinese { "客户续约" } else { "Renewals" };
    init_table(dg, id, title, hdrs);
    dg.virtual_demo = true;
    dg.demo_chinese = chinese;
    dg.num_rows = DEMO_TOTAL_ROWS;
    dg.min_column_width = 146.0;
    dg.max_panel_width = 522.0;
    dg.order.resize(DEMO_TOTAL_ROWS, 0);
    var r: i64 = 0;
    while r < DEMO_TOTAL_ROWS {
        dg.order[r] = r;
        r += 1;
    }
}

fn sync_demo_locale(dg: DataGrid&, chinese: bool) {
    if !dg.virtual_demo || dg.demo_chinese == chinese { return; }
    dg.demo_chinese = chinese;
    dg.title.resize(0);
    dg.title.append(if chinese { "客户续约" } else { "Renewals" });
    var i: i64 = 0;
    while i < dg.headers.len && i < 8 {
        var hs = HeaderStr {};
        hs.buf.append(demo_header_for(i, chinese));
        dg.headers[i] = hs;
        i += 1;
    }
}

// Exact Rust GridTracks::distribute & GridTracks::new (data_grid.rs:36-113)
fn tracks_distribute(total: f32, weights: const f32[:]) -> f32[>..] {
    var out: f32[>..] = [];
    if weights.len == 0 { return out; }
    var sum: f32 = 0.0;
    var i: i64 = 0;
    while i < weights.len {
        sum += weights[i];
        i += 1;
    }
    var acc: f32 = 0.0;
    var prev: f32 = 0.0;
    var j: i64 = 0;
    while j < weights.len {
        acc += weights[j];
        let next: f32 = if j + 1 == weights.len {
            round(total)
        } else if sum > 0.0 {
            round(total * acc / sum)
        } else {
            round(total * (j + 1) / weights.len)
        };
        let span = max(1.0, next - prev);
        prev = next;
        out.push(span);
        j += 1;
    }
    out
}

fn solve_tracks(viewport: f32, naturals: const f32[:], minimum: f32) -> GridTracks {
    let gutter: f32 = GUTTER_W;
    let count = naturals.len;
    let avail = max(1.0, viewport - gutter);
    if count == 0 {
        return GridTracks { width: gutter + round(avail), gutter: gutter, columns: [] };
    }
    var floor_weights: f32[>..] = [];
    var floor_sum: f32 = 0.0;
    var natural_sum: f32 = 0.0;
    var i: i64 = 0;
    while i < count {
        let fw = max(naturals[i], minimum);
        floor_weights.push(fw);
        floor_sum += fw;
        natural_sum += naturals[i];
        i += 1;
    }

    var cols: f32[>..] = [];
    if floor_sum <= avail {
        cols = tracks_distribute(avail, floor_weights);
    } else if avail >= 420.0 {
        if natural_sum <= avail && (avail / count) >= 88.0 {
            cols = tracks_distribute(avail, naturals);
        } else {
            var vis: i64 = 1;
            var k: i64 = 2;
            while k <= count {
                var psum: f32 = 0.0;
                var m: i64 = 0;
                while m < k {
                    psum += naturals[m];
                    m += 1;
                }
                if psum <= avail && (avail / k) >= 112.0 {
                    vis = k;
                }
                k += 1;
            }
            cols = tracks_distribute(avail, naturals[0..vis]);
            let fallback = min(minimum, avail / vis);
            var r: i64 = vis;
            while r < count {
                cols.push(round(max(naturals[r], fallback)));
                r += 1;
            }
        }
    } else {
        var j: i64 = 0;
        while j < count {
            cols.push(round(floor_weights[j]));
            j += 1;
        }
    }

    var total_cols: f32 = 0.0;
    var ci: i64 = 0;
    while ci < cols.len {
        total_cols += cols[ci];
        ci += 1;
    }
    GridTracks {
        width: gutter + total_cols,
        gutter: gutter,
        columns: cols,
    }
}

fn col_edge(tracks: const GridTracks&, col: i64) -> f32 {
    var x = tracks.gutter;
    var i: i64 = 0;
    let lim = min(col, tracks.columns.len);
    while i < lim {
        x += tracks.columns[i];
        i += 1;
    }
    x
}

fn compare_rows(dg: const DataGrid&, a: i64, b: i64, col: i64, desc: bool) -> i64 {
    let sa = cell_text(dg, a, col);
    let sb = cell_text(dg, b, col);
    let na, oka = parse_numeric(sa);
    let nb, okb = parse_numeric(sb);
    var c: i64 = 0;
    if oka && okb {
        if na < nb { c = -1; } else if na > nb { c = 1; } else { c = 0; }
    } else if oka && !okb {
        c = -1;
    } else if !oka && okb {
        c = 1;
    } else {
        c = cmp_str_lex(sa, sb);
    }
    if desc { -c } else { c }
}

// Stable bottom-up iterative mergesort over ALL rows (zero 500-row cap, preserves equal-key order).
fn order_rows(dg: DataGrid&, col: i64, desc: bool) {
    let n = dg.order.len;
    if n <= 1 || col < 0 || col >= dg.num_cols { return; }
    var tmp: i64[>..] = [];
    tmp.resize(n, 0);
    var width: i64 = 1;
    while width < n {
        var left: i64 = 0;
        while left < n {
            let mid = min(left + width, n);
            let right = min(left + width * 2, n);
            var i = left;
            var j = mid;
            var k = left;
            while i < mid && j < right {
                if compare_rows(dg, dg.order[i], dg.order[j], col, desc) <= 0 {
                    tmp[k] = dg.order[i];
                    i += 1;
                } else {
                    tmp[k] = dg.order[j];
                    j += 1;
                }
                k += 1;
            }
            while i < mid {
                tmp[k] = dg.order[i];
                i += 1;
                k += 1;
            }
            while j < right {
                tmp[k] = dg.order[j];
                j += 1;
                k += 1;
            }
            var cp = left;
            while cp < right {
                dg.order[cp] = tmp[cp];
                cp += 1;
            }
            left += width * 2;
        }
        width = width * 2;
    }
}

fn commit(dg: DataGrid&, rm: bool) {
    if dg.editing_row >= 0 && dg.editing_col >= 0 {
        let r = dg.editing_row;
        let c = dg.editing_col;
        dg.editing_row = -1;
        dg.editing_col = -1;
        let val = kui::text_value(dg.cell_editor);
        write_cell(dg, r, c, val, rm);
    }
}

fn end_edit(dg: DataGrid&, ui: kui_ui::Ui&, save: bool, rm: bool) {
    if save {
        commit(dg, rm);
    } else {
        dg.editing_row = -1;
        dg.editing_col = -1;
    }
    ui.set_focus(kui_ui::eid_hash(dg.id_str), true);
}

fn begin_edit(dg: DataGrid&, ui: kui_ui::Ui&) {
    if dg.active.row < 0 || dg.active.row >= dg.order.len { return; }
    if dg.active.col < 0 || dg.active.col >= dg.visible_cols.len { return; }
    let data_r = dg.order[dg.active.row];
    let data_c = dg.visible_cols[dg.active.col];
    dg.editing_row = data_r;
    dg.editing_col = data_c;
    let cur = cell_text(dg, data_r, data_c);
    kui::set_text(dg.cell_editor, cur);
    dg.cell_editor.select_all = true;
    ui.set_focus(dg.cell_editor.id, true);
}

// Search splits query into whitespace words; ALL words must match space-joined visible row text.
fn row_matches_search(dg: const DataGrid&, row: i64, q: const u8[:]) -> bool {
    let qlo, qhi = trim_bounds(q);
    if qlo >= qhi { return true; }

    var joined: u8[>..] = [];
    var vc: i64 = 0;
    while vc < dg.visible_cols.len {
        if vc > 0 { joined.push(' '); }
        let ct = cell_text(dg, row, dg.visible_cols[vc]);
        joined.append(ct);
        vc += 1;
    }

    var i = qlo;
    while i < qhi {
        while i < qhi && (q[i] == ' ' || q[i] == '\t' || q[i] == '\n' || q[i] == '\r') { i += 1; }
        if i >= qhi { break; }
        let ws = i;
        while i < qhi && !(q[i] == ' ' || q[i] == '\t' || q[i] == '\n' || q[i] == '\r') { i += 1; }
        if !contains_ci(joined, q[ws..i]) {
            return false;
        }
    }
    true
}

fn rebuild_order(dg: DataGrid&, rm: bool) {
    dg.sel_init = false;
    dg.moving.resize(0);
    dg.sorted_clock.stop();
    commit(dg, rm);

    let q = kui::text_value(dg.search);
    var active_flts: i64[>..] = [];
    var c: i64 = 0;
    while c < dg.col_filters.len {
        let fq = kui::text_value(dg.col_filters[c]);
        let lo, hi = trim_bounds(fq);
        if lo < hi { active_flts.push(c); }
        c += 1;
    }

    let qlo, qhi = trim_bounds(q);
    let has_q = qlo < qhi;

    dg.order.resize(0);
    var r: i64 = 0;
    while r < dg.num_rows {
        var ok = true;
        var fi: i64 = 0;
        while fi < active_flts.len {
            let fc = active_flts[fi];
            let fq = kui::text_value(dg.col_filters[fc]);
            let ct = cell_text(dg, r, fc);
            if !matches_filter(ct, fq) {
                ok = false;
                break;
            }
            fi += 1;
        }
        if ok && has_q {
            ok = row_matches_search(dg, r, q);
        }
        if ok {
            dg.order.push(r);
        }
        r += 1;
    }

    if dg.sort_col >= 0 && dg.sort_col < dg.num_cols {
        order_rows(dg, dg.sort_col, dg.sort_desc);
    }

    dg.active = GridCell { row: 0, col: 0 };
    dg.anchor = dg.active;
    dg.scroll_y = 0.0;
}

fn find_moving(list: const RowMove[:], data_row: i64) -> i64 {
    var i: i64 = 0;
    while i < list.len {
        if list[i].data_row == data_row { return i; }
        i += 1;
    }
    -1
}

fn sort_by(dg: DataGrid&, col: i64, rm: bool = false) {
    if col < 0 || col >= dg.num_cols { return; }
    commit(dg, rm);
    let desc = dg.sort_col == col && !dg.sort_desc;

    var from: RowMove[>..] = [];
    if !rm {
        let first = max(0, (floor(dg.scroll_y / ROW_H) as i64) - 1);
        let count = (ceil(BODY_H / ROW_H) as i64) + 3;
        let end = min(dg.order.len, first + count);
        var r = first;
        while r < end {
            let key = dg.order[r];
            let prev_idx = find_moving(dg.moving, key);
            var sl = if prev_idx >= 0 { dg.moving[prev_idx].slide } else { kui_ui::slide_new(r) };
            from.push(RowMove { data_row: key, slide: sl });
            r += 1;
        }
        dg.sorted_clock.restart(false);
    }

    order_rows(dg, col, desc);

    if !rm && from.len > 0 {
        var r2: i64 = 0;
        while r2 < dg.order.len {
            let mi = find_moving(from, dg.order[r2]);
            if mi >= 0 {
                from[mi].slide.duration(r2, 0.58, false);
            }
            r2 += 1;
        }
    }
    dg.moving.resize(from.len, RowMove {});
    var cp: i64 = 0;
    while cp < from.len {
        dg.moving[cp] = from[cp];
        cp += 1;
    }
    dg.sort_col = col;
    dg.sort_desc = desc;
}

// Exact RFC-4180 CSV across ALL filtered/sorted rows in current visible column order.
fn csv(dg: const DataGrid&) -> u8[>..] {
    var out: u8[>..] = [];
    // Header record
    var c: i64 = 0;
    while c < dg.visible_cols.len {
        if c > 0 { out.push(','); }
        let field = dg.headers[dg.visible_cols[c]].buf;
        var needs_q = false;
        var k: i64 = 0;
        while k < field.len {
            let b = field[k];
            if b == ',' || b == '"' || b == '\n' || b == '\r' { needs_q = true; break; }
            k += 1;
        }
        if needs_q {
            out.push('"');
            var m: i64 = 0;
            while m < field.len {
                if field[m] == '"' { out.push('"'); }
                out.push(field[m]);
                m += 1;
            }
            out.push('"');
        } else {
            out.append(field);
        }
        c += 1;
    }
    out.append("\r\n");

    // Data records
    var r: i64 = 0;
    while r < dg.order.len {
        let dr = dg.order[r];
        var vc: i64 = 0;
        while vc < dg.visible_cols.len {
            if vc > 0 { out.push(','); }
            let field = cell_text(dg, dr, dg.visible_cols[vc]);
            var needs_q = false;
            var k: i64 = 0;
            while k < field.len {
                let b = field[k];
                if b == ',' || b == '"' || b == '\n' || b == '\r' { needs_q = true; break; }
                k += 1;
            }
            if needs_q {
                out.push('"');
                var m: i64 = 0;
                while m < field.len {
                    if field[m] == '"' { out.push('"'); }
                    out.push(field[m]);
                    m += 1;
                }
                out.push('"');
            } else {
                out.append(field);
            }
            vc += 1;
        }
        out.append("\r\n");
        r += 1;
    }
    out
}

fn export_filename(title: const u8[:]) -> u8[..96] {
    var stem: u8[..88] = [];
    var i: i64 = 0;
    while i < title.len && stem.len < 88 {
        let b = title[i];
        let is_alnum = (b >= 'a' && b <= 'z') || (b >= 'A' && b <= 'Z') || (b >= '0' && b <= '9') || b >= 128;
        if is_alnum || b == '-' || b == '_' || b == ' ' {
            stem.push(to_lower_ascii(b));
        }
        i += 1;
    }
    let lo, hi = trim_bounds(stem);
    var out: u8[..96] = [];
    if lo >= hi {
        out.append("export.csv");
        return out;
    }
    var j = lo;
    while j < hi && out.len < 92 {
        out.push(if stem[j] == ' ' { '-' } else { stem[j] });
        j += 1;
    }
    out.append(".csv");
    out
}

fn export_grid(dg: DataGrid&, rm: bool = false) {
    commit(dg, rm);
    let out_fn = export_filename(dg.title);
    let out_csv = csv(dg);
    dg.last_export = GridExport {
        filename: out_fn,
        csv: copy(out_csv),
    };
    dg.has_export = true;
}

fn reset(dg: DataGrid&, ui: kui_ui::Ui&) {
    let rm = kui::disabled_motion() || ui.reduced_motion;
    dg.editing_row = -1;
    dg.editing_col = -1;

    // Emit CellEdited for every restored cell, matching data_grid.rs:619-622
    var i: i64 = 0;
    while i < dg.originals.len {
        let orig = dg.originals[i];
        dg.edited_events.push(CellEdited {
            row: orig.row,
            column: orig.col,
            value: orig.value,
        });
        i += 1;
    }
    dg.originals.resize(0);
    dg.overrides.resize(0);
    dg.edits.resize(0);

    kui::set_text(dg.search, "");
    dg.sort_col = -1;
    dg.sort_desc = false;
    dg.visible_cols.resize(0);
    var c: i64 = 0;
    while c < dg.num_cols {
        dg.visible_cols.push(c);
        if c < dg.col_filters.len {
            kui::set_text(dg.col_filters[c], "");
        }
        c += 1;
    }
    dg.panel = GridPanel.None;
    dg.scroll_x = 0.0;
    rebuild_order(dg, rm);
}

fn toggle_column(dg: DataGrid&, col: i64, rm: bool) {
    var pos: i64 = -1;
    var i: i64 = 0;
    while i < dg.visible_cols.len {
        if dg.visible_cols[i] == col { pos = i; break; }
        i += 1;
    }
    if pos >= 0 {
        if dg.visible_cols.len <= 1 { return; }
        var j = pos;
        while j + 1 < dg.visible_cols.len {
            dg.visible_cols[j] = dg.visible_cols[j + 1];
            j += 1;
        }
        dg.visible_cols.resize(dg.visible_cols.len - 1, 0);
    } else {
        dg.visible_cols.push(col);
    }
    rebuild_order(dg, rm);
}

fn move_column(dg: DataGrid&, col: i64, left: bool) {
    var pos: i64 = -1;
    var i: i64 = 0;
    while i < dg.visible_cols.len {
        if dg.visible_cols[i] == col { pos = i; break; }
        i += 1;
    }
    if pos < 0 { return; }
    let to: i64 = if left { max(0, pos - 1) } else { min(dg.visible_cols.len - 1, pos + 1) };
    if to == pos { return; }
    let tmp = dg.visible_cols[pos];
    dg.visible_cols[pos] = dg.visible_cols[to];
    dg.visible_cols[to] = tmp;
    dg.anchor.col = to;
    dg.active.col = to;
}

fn selection_sum(dg: const DataGrid&) -> f64, bool {
    if dg.order.len == 0 || dg.visible_cols.len == 0 { return 0.0, false; }
    let r0 = min(dg.anchor.row, dg.active.row);
    let r1 = min(dg.order.len - 1, max(dg.anchor.row, dg.active.row));
    let c0 = min(dg.anchor.col, dg.active.col);
    let c1 = min(dg.visible_cols.len - 1, max(dg.anchor.col, dg.active.col));
    var any = false;
    var total: f64 = 0.0;
    var r = r0;
    while r <= r1 {
        let dr = dg.order[r];
        var c = c0;
        while c <= c1 {
            let ct = cell_text(dg, dr, dg.visible_cols[c]);
            let v, ok = parse_numeric(ct);
            if ok {
                total += v;
                any = true;
            }
            c += 1;
        }
        r += 1;
    }
    return total, any;
}

fn format_sum_f64(v: f64) -> u8[>..] {
    var out: u8[>..] = [];
    let rounded = round(v);
    if abs(v - rounded) < 0.0001 {
        format(out, rounded as i64);
        return out;
    }
    var a = v;
    if a < 0.0 {
        out.push('-');
        a = -a;
    }
    let hundredths = round(a * 100.0) as i64;
    let whole = hundredths / 100;
    let frac = hundredths % 100;
    if frac % 10 == 0 {
        format(out, whole, ".", frac / 10);
    } else if frac < 10 {
        format(out, whole, ".0", frac);
    } else {
        format(out, whole, ".", frac);
    }
    out
}

fn finish_drag(dg: DataGrid&, rm: bool) {
    if dg.fill && dg.order.len > 0 && dg.visible_cols.len > 0 {
        let ar = clamp(dg.anchor.row, 0, dg.order.len - 1);
        let ac = clamp(dg.anchor.col, 0, dg.visible_cols.len - 1);
        let val = cell_text(dg, dg.order[ar], dg.visible_cols[ac]);
        let r0 = min(dg.anchor.row, dg.active.row);
        let r1 = min(dg.order.len - 1, max(dg.anchor.row, dg.active.row));
        let c0 = min(dg.anchor.col, dg.active.col);
        let c1 = min(dg.visible_cols.len - 1, max(dg.anchor.col, dg.active.col));
        var r = r0;
        while r <= r1 {
            let dr = dg.order[r];
            var c = c0;
            while c <= c1 {
                write_cell(dg, dr, dg.visible_cols[c], val, rm);
                c += 1;
            }
            r += 1;
        }
    }
    dg.fill = false;
    dg.dragging = false;
}

fn ensure_row_visible(dg: DataGrid&, row: i64) {
    let top = row * ROW_H;
    let bot = top + ROW_H;
    let max_y = max(0.0, dg.order.len * ROW_H - BODY_H);
    if top < dg.scroll_y {
        dg.scroll_y = max(0.0, top);
    } else if bot > dg.scroll_y + BODY_H {
        dg.scroll_y = min(max_y, bot - BODY_H);
    }
}

fn close_panel(dg: DataGrid&, ui: kui_ui::Ui&) {
    match dg.panel {
        Filters => {
            dg.panel = GridPanel.None;
            ui.set_focus(kui_ui::eid_hash("grid-filter"), true);
        },
        Columns => {
            dg.panel = GridPanel.None;
            ui.set_focus(kui_ui::eid_hash("grid-columns"), true);
        },
        None => {},
    }
}

fn toggle_panel(dg: DataGrid&, ui: kui_ui::Ui&, kind: GridPanel) {
    if dg.panel == kind {
        close_panel(dg, ui);
        return;
    }
    dg.panel = kind;
    if kind == GridPanel.Filters && dg.col_filters.len > 0 {
        ui.set_focus(dg.col_filters[0].id, true);
    } else {
        ui.set_focus(kui_ui::eid_hash("grid-panel"), true);
    }
}

fn col_is_visible(dg: const DataGrid&, col: i64) -> bool {
    var i: i64 = 0;
    while i < dg.visible_cols.len {
        if dg.visible_cols[i] == col { return true; }
        i += 1;
    }
    false
}

fn render(dg: DataGrid&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    sync_demo_locale(dg, zh);

    dg.has_export = false;
    let grid_eid = kui_ui::eid_hash(dg.id_str);
    let reset_eid = kui_ui::eid_hash("reset");
    let filter_btn_eid = kui_ui::eid_hash("grid-filter");
    let cols_btn_eid = kui_ui::eid_hash("grid-columns");
    let export_btn_eid = kui_ui::eid_hash("grid-export");
    let panel_eid = kui_ui::eid_hash("grid-panel");
    let hscroll_eid = kui_ui::eid_hash("horizontal");
    let fill_eid = kui_ui::eid_hash("grid-fill");
    let body_eid = kui_ui::eid_child(grid_eid, "body");

    // 1. Toolbar & header button actions
    if ui.was_clicked(reset_eid) {
        reset(dg, ui);
        ui.request_animation_frame();
    }
    if ui.was_clicked(filter_btn_eid) {
        toggle_panel(dg, ui, GridPanel.Filters);
        ui.request_animation_frame();
    }
    if ui.was_clicked(cols_btn_eid) {
        toggle_panel(dg, ui, GridPanel.Columns);
        ui.request_animation_frame();
    }
    if ui.was_clicked(export_btn_eid) {
        export_grid(dg, rm);
        ui.request_animation_frame();
    }

    // Popover outside-click & Escape dismissal
    if dg.panel != GridPanel.None {
        let pop_b = ui.bounds_of(panel_eid);
        let fb = ui.bounds_of(filter_btn_eid);
        let cb = ui.bounds_of(cols_btn_eid);
        if ui.key_pressed_named("Escape") {
            close_panel(dg, ui);
            ui.request_animation_frame();
        } else if pop_b.size.width > 0.0 {
            var outside_click = false;
            var ei: i64 = 0;
            while ei < ui.events.len {
                let ev = ui.events[ei];
                if ev.kind == kui_ui::UiEventKind.MouseDown {
                    let pt = kui_ui::point(ev.x, ev.y);
                    if !pop_b.contains(pt) && !fb.contains(pt) && !cb.contains(pt) {
                        outside_click = true;
                        break;
                    }
                }
                ei += 1;
            }
            if outside_click {
                close_panel(dg, ui);
                ui.request_animation_frame();
            }
        }
    }

    // Column panel toggle/reorder clicks
    if dg.panel == GridPanel.Columns {
        var c: i64 = 0;
        while c < dg.num_cols {
            let tog_eid = kui_ui::eid_hash(str("show-col-", c));
            let ml_eid = kui_ui::eid_hash(str("move-left-", c));
            let mr_eid = kui_ui::eid_hash(str("move-right-", c));
            if ui.was_clicked(tog_eid) {
                toggle_column(dg, c, rm);
                ui.request_animation_frame();
            } else if ui.was_clicked(ml_eid) {
                move_column(dg, c, true);
                ui.request_animation_frame();
            } else if ui.was_clicked(mr_eid) {
                move_column(dg, c, false);
                ui.request_animation_frame();
            }
            c += 1;
        }
    }

    // Column header clicks -> sort_by
    var hci: i64 = 0;
    while hci < dg.visible_cols.len {
        let col_idx = dg.visible_cols[hci];
        let hdr_eid = kui_ui::eid_hash(dg.headers[col_idx].buf);
        if ui.was_clicked(hdr_eid) {
            sort_by(dg, col_idx, rm);
            ui.request_animation_frame();
        }
        hci += 1;
    }

    // 2. Handle search & active cell editor input BEFORE grid keyboard navigation
    dg.search.placeholder = kui::tr(ui, "Search rows", "搜索行");
    let search_ev = kui::edit_input(dg.search, ui);
    match search_ev {
        Changed => { rebuild_order(dg, rm); ui.request_animation_frame(); },
        Cancelled => {
            kui::set_text(dg.search, "");
            ui.set_focus(grid_eid, true);
            rebuild_order(dg, rm);
            ui.request_animation_frame();
        },
        Submitted => {
            ui.set_focus(grid_eid, true);
        },
        _ => {},
    }
    let search_el = kui_ui::div(ui)
        .w_full()
        .h(28.0)
        .px_pad(8.0)
        .rounded(r)
        .border_1()
        .border_color(if ui.is_focus_visible(dg.search.id) { p.focus } else { p.line })
        .bg(p.panel)
        .flex_row()
        .items_center()
        .child(kui::input_line(ui, dg.search, dg.search.placeholder, 12.0, 26.0, p.ink, p.faint, p.bright.opacity(0.22)));

    // Cell editor handling when actively editing
    let was_editing = dg.editing_row >= 0 && dg.editing_col >= 0;
    if was_editing {
        let ed_ev = kui::edit_input(dg.cell_editor, ui);
        match ed_ev {
            Submitted => { end_edit(dg, ui, true, rm); ui.request_animation_frame(); },
            Cancelled => { end_edit(dg, ui, false, rm); ui.request_animation_frame(); },
            Blurred => { commit(dg, rm); ui.request_animation_frame(); },
            _ => {},
        }
    }

    // 3. Keyboard navigation when grid has focus (native K key names!)
    if !was_editing && ui.is_focused(grid_eid) && dg.editing_row < 0 && dg.order.len > 0 && dg.visible_cols.len > 0 {
        var ki: i64 = 0;
        while ki < ui.events.len {
            let ev = ui.events[ki];
            if ev.kind == kui_ui::UiEventKind.KeyDown {
                let kname = ui.event_key_name(ev);
                if kname == "Return" || kname == "F2" {
                    begin_edit(dg, ui);
                    ui.request_animation_frame();
                } else {
                    var cell = dg.active;
                    var moved = false;
                    if kname == "Up" { cell.row = max(0, cell.row - 1); moved = true; }
                    else if kname == "Down" { cell.row = min(dg.order.len - 1, cell.row + 1); moved = true; }
                    else if kname == "Left" { cell.col = max(0, cell.col - 1); moved = true; }
                    else if kname == "Right" { cell.col = min(dg.visible_cols.len - 1, cell.col + 1); moved = true; }
                    else if kname == "Home" { cell.col = 0; moved = true; }
                    else if kname == "End" { cell.col = dg.visible_cols.len - 1; moved = true; }
                    if moved {
                        dg.active = cell;
                        if !ev.shift { dg.anchor = cell; }
                        ensure_row_visible(dg, cell.row);
                        ui.request_animation_frame();
                    }
                }
            }
            ki += 1;
        }
    }

    // 4. Solve column tracks (exact Rust GridTracks::new)
    let panel_w: f32 = max(1.0, min(dg.max_panel_width, ui.viewport_w - 24.0));
    let hscroll_b = ui.bounds_of(hscroll_eid);
    if hscroll_b.size.width > 1.0 && abs(hscroll_b.size.width - dg.viewport_width) > 0.01 {
        dg.viewport_width = hscroll_b.size.width;
    }
    let viewport: f32 = if dg.viewport_width > 1.0 { dg.viewport_width } else { max(1.0, panel_w - 2.0) };

    var naturals: f32[>..] = [];
    let sample_rows = min(64, dg.num_rows);
    var vci: i64 = 0;
    while vci < dg.visible_cols.len {
        let col = dg.visible_cols[vci];
        var best = kui_ui::measure_text_width(dg.headers[col].buf, 12.0) + 16.0;
        var sr: i64 = 0;
        while sr < sample_rows {
            let ct = cell_text(dg, sr, col);
            let cw = kui_ui::measure_text_width(ct, 12.0) + 16.0;
            if cw > best { best = cw; }
            sr += 1;
        }
        naturals.push(clamp(best, 76.0, 220.0));
        vci += 1;
    }
    let tracks = solve_tracks(viewport, naturals, dg.min_column_width);
    let width = tracks.width;
    let gutter = tracks.gutter;

    // 5. Scrolling (vertical body scroll + horizontal viewport scroll)
    let max_scroll_y = max(0.0, dg.order.len * ROW_H - BODY_H);
    let max_scroll_x = max(0.0, width - viewport);
    {
        let hst .= ui.state_of(hscroll_eid);
        if abs(hst.scroll_x - dg.scroll_x) > 0.01 {
            dg.scroll_x = clamp(hst.scroll_x, 0.0, max_scroll_x);
        }
    }
    let body_b = ui.bounds_of(body_eid);
    var wi: i64 = 0;
    while wi < ui.events.len {
        let ev = ui.events[wi];
        if ev.kind == kui_ui::UiEventKind.MouseWheel {
            if body_b.size.width <= 0.0 || body_b.contains(kui_ui::point(ev.x, ev.y)) {
                if ev.shift || abs(ev.dx) > abs(ev.dy) {
                    let dx = if ev.shift && abs(ev.dx) < 0.01 { ev.dy } else { ev.dx };
                    dg.scroll_x = clamp(dg.scroll_x + dx, 0.0, max_scroll_x);
                    let hst .= ui.state_of(hscroll_eid);
                    hst.scroll_x = dg.scroll_x;
                } else {
                    dg.scroll_y = clamp(dg.scroll_y + ev.dy, 0.0, max_scroll_y);
                }
                ui.request_animation_frame();
            }
        }
        wi += 1;
    }
    dg.scroll_y = clamp(dg.scroll_y, 0.0, max_scroll_y);
    dg.scroll_x = clamp(dg.scroll_x, 0.0, max_scroll_x);

    // 6. Pointer cell selection, double-click edit, drag-select & fill handle drag
    let first_vis = max(0, floor(dg.scroll_y / ROW_H) as i64);
    let end_vis = min(dg.order.len, first_vis + 12);

    var md_shift = false;
    var md_clicks: i32 = 0;
    var has_md = false;
    var has_mu = false;
    var pei: i64 = 0;
    while pei < ui.events.len {
        let ev = ui.events[pei];
        if ev.kind == kui_ui::UiEventKind.MouseDown {
            has_md = true;
            md_shift = ev.shift;
            md_clicks = ev.clicks;
        } else if ev.kind == kui_ui::UiEventKind.MouseUp {
            has_mu = true;
        }
        pei += 1;
    }

    if has_md && ui.pressed_eid == fill_eid {
        dg.dragging = true;
        dg.fill = true;
    } else if has_md || (dg.dragging && ui.mouse_down_left) {
        var rr = first_vis;
        var hit_cell = false;
        while rr < end_vis && !hit_cell {
            var cc: i64 = 0;
            while cc < dg.visible_cols.len {
                let ceid = kui_ui::eid_hash(str("grid-cell-", rr, "-", cc));
                let cb = ui.bounds_of(ceid);
                let inside = (ui.pressed_eid == ceid) || (cb.size.width > 0.0 && cb.contains(ui.mouse_pos));
                if has_md && (ui.pressed_eid == ceid || (cb.size.width > 0.0 && cb.contains(ui.mouse_pos))) {
                    let cell = GridCell { row: rr, col: cc };
                    if dg.editing_row != dg.order[rr] || dg.editing_col != dg.visible_cols[cc] {
                        commit(dg, rm);
                        dg.active = cell;
                        if !md_shift { dg.anchor = cell; }
                        dg.dragging = true;
                        dg.fill = false;
                        ui.set_focus(grid_eid, false);
                        if md_clicks >= 2 || ui.double_clicked_eid == ceid {
                            dg.dragging = false;
                            begin_edit(dg, ui);
                        }
                        ui.request_animation_frame();
                    }
                    hit_cell = true;
                    break;
                } else if dg.dragging && ui.mouse_down_left && inside {
                    let cell = GridCell { row: rr, col: cc };
                    if dg.active.row != cell.row || dg.active.col != cell.col {
                        dg.active = cell;
                        ui.request_animation_frame();
                    }
                    hit_cell = true;
                    break;
                }
                cc += 1;
            }
            rr += 1;
        }
    }
    if has_mu && dg.dragging {
        finish_drag(dg, rm);
        ui.request_animation_frame();
    }

    // Also handle double-click reported on click frame
    if dg.editing_row < 0 && ui.double_clicked_eid != 0 {
        var rr = first_vis;
        while rr < end_vis {
            var cc: i64 = 0;
            while cc < dg.visible_cols.len {
                let ceid = kui_ui::eid_hash(str("grid-cell-", rr, "-", cc));
                if ui.double_clicked_eid == ceid {
                    dg.active = GridCell { row: rr, col: cc };
                    dg.anchor = dg.active;
                    begin_edit(dg, ui);
                    ui.request_animation_frame();
                }
                cc += 1;
            }
            rr += 1;
        }
    }

    // 7. Prune expired edit flash clocks (0.9s)
    var kept_edits: EditFlash[>..] = [];
    var efi: i64 = 0;
    while efi < dg.edits.len {
        if dg.edits[efi].clock.age(rm) < 0.9 {
            kept_edits.push(dg.edits[efi]);
        }
        efi += 1;
    }
    if kept_edits.len != dg.edits.len {
        dg.edits.resize(kept_edits.len, EditFlash {});
        var cp: i64 = 0;
        while cp < kept_edits.len { dg.edits[cp] = kept_edits[cp]; cp += 1; }
    }

    // 8. 8-Slide selection frame targets (0.19s, exact data_grid.rs:927-951)
    let has_cells = dg.order.len > 0 && dg.visible_cols.len > 0;
    if has_cells {
        dg.anchor.row = clamp(dg.anchor.row, 0, dg.order.len - 1);
        dg.active.row = clamp(dg.active.row, 0, dg.order.len - 1);
        dg.anchor.col = clamp(dg.anchor.col, 0, dg.visible_cols.len - 1);
        dg.active.col = clamp(dg.active.col, 0, dg.visible_cols.len - 1);
    }
    let targets: f32[8] = [
        col_edge(tracks, min(dg.anchor.col, dg.active.col)),
        col_edge(tracks, max(dg.anchor.col, dg.active.col) + 1),
        ROW_H * min(dg.anchor.row, dg.active.row),
        ROW_H * (max(dg.anchor.row, dg.active.row) + 1),
        col_edge(tracks, dg.active.col),
        col_edge(tracks, dg.active.col + 1),
        ROW_H * dg.active.row,
        ROW_H * (dg.active.row + 1),
    ];
    if !dg.sel_init || abs(dg.sel_last_w - width) > 0.01 || dg.sel_last_cols != dg.visible_cols.len {
        for si in 0..8 { dg.sel_slides[si].reset(targets[si]); }
        dg.sel_init = true;
        dg.sel_last_w = width;
        dg.sel_last_cols = dg.visible_cols.len;
    }
    var sel_rect: f32[8] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0];
    for si in 0..8 {
        dg.sel_slides[si].duration(targets[si], 0.19, rm);
        let sv, sa = dg.sel_slides[si].value(rm);
        if sa { ui.request_animation_frame(); }
        sel_rect[si] = sv;
    }

    // 9. Toolbar (h 36px, hide row count below 410px viewport, 32x32 buttons w/ 16px icons)
    var toolbar = kui_ui::div(ui)
        .w_full()
        .h(36.0)
        .px_pad(8.0)
        .flex_row()
        .items_center()
        .gap(4.0)
        .child(
            kui_ui::div(ui)
                .min_w_0()
                .h(28.0)
                .flex_1()
                .child(search_el)
        );

    if ui.viewport_w >= 410.0 {
        var cnt_str: u8[>..] = [];
        if dg.order.len == dg.num_rows {
            format(cnt_str, dg.num_rows, " ", kui::tr(ui, "rows", "行"));
        } else {
            format(cnt_str, dg.order.len, " / ", dg.num_rows, " ", kui::tr(ui, "rows", "行"));
        }
        toolbar = toolbar.child(
            kui_ui::text_el(ui, cnt_str)
                .flex_none()
                .px_pad(8.0)
                .text_size(11.0)
                .text_color(p.secondary)
                .whitespace_nowrap()
        );
    }

    toolbar = toolbar
        .child(
            kui_ui::div(ui)
                .id("grid-filter")
                .role(kgpui::Role.Button)
                .aria_label(kui::tr(ui, "Filters", "筛选"))
                .expanded(dg.panel == GridPanel.Filters)
                .tab_index(0)
                .size(32.0).flex_none().rounded(r)
                .bg(p.panel).hover_bg(p.hover)
                .flex_row().items_center().justify_center()
                .cursor_pointer().focus_ring(p.focus)
                .child(kui::glyph_icon(ui, kui::Glyph.Settings, 16.0, p.secondary))
        )
        .child(
            kui_ui::div(ui)
                .id("grid-columns")
                .role(kgpui::Role.Button)
                .aria_label(kui::tr(ui, "Columns", "列"))
                .expanded(dg.panel == GridPanel.Columns)
                .tab_index(0)
                .size(32.0).flex_none().rounded(r)
                .bg(p.panel).hover_bg(p.hover)
                .flex_row().items_center().justify_center()
                .cursor_pointer().focus_ring(p.focus)
                .child(kui::glyph_icon(ui, kui::Glyph.Menu, 16.0, p.secondary))
        )
        .child(
            kui_ui::div(ui)
                .id("grid-export")
                .role(kgpui::Role.Button)
                .aria_label(kui::tr(ui, "Export", "导出"))
                .tab_index(0)
                .size(32.0).flex_none().rounded(r)
                .bg(p.panel).hover_bg(p.hover)
                .flex_row().items_center().justify_center()
                .cursor_pointer().focus_ring(p.focus)
                .child(kui::glyph_icon(ui, kui::Glyph.Download, 16.0, p.secondary))
        );

    // 10. Header row (h 32px, bg p.stage, exact tracks, no sort arrows)
    var head = kui_ui::div(ui)
        .w(width)
        .h(HEADER_H)
        .bg(p.stage)
        .flex_row()
        .items_center()
        .child(
            kui_ui::div(ui)
                .id("grid-number-heading")
                .w(gutter)
                .h_full()
                .flex_none()
        );

    var hi: i64 = 0;
    while hi < dg.visible_cols.len {
        let col = dg.visible_cols[hi];
        let h_txt = dg.headers[col].buf;
        head = head.child(
            kui_ui::div(ui)
                .id(h_txt)
                .role(kgpui::Role.Button)
                .aria_label(h_txt)
                .tab_index(0)
                .flex_none()
                .w(tracks.columns[hi])
                .h_full()
                .px_pad(4.0)
                .overflow_hidden()
                .flex_row()
                .items_center()
                .justify_start()
                .cursor_pointer()
                .hover_bg(p.hover)
                .focus_ring(p.focus)
                .child(
                    kui_ui::text_el(ui, h_txt)
                        .text_size(12.0)
                        .text_color(p.secondary)
                        .truncate()
                )
        );
        hi += 1;
    }

    // 11. Virtual rows body (h 310px, 31px rows, FLIP sort animation + decaying 0.9s edit flash)
    let sort_age, sort_act = dg.sorted_clock.time(0.7, rm);
    if sort_act { ui.request_animation_frame(); }
    let sort_t = sort_age / 0.7;

    var rows_box = kui_ui::div(ui)
        .id_u64(body_eid)
        .relative()
        .w(width)
        .h(BODY_H)
        .overflow_hidden()
        .bg(p.panel);

    var vr = first_vis;
    while vr < end_vis {
        let data_r = dg.order[vr];
        let mi = find_moving(dg.moving, data_r);
        var y_off: f32 = 0.0;
        var row_op: f32 = 1.0;
        if sort_t < 1.0 && !rm {
            if mi >= 0 {
                let sv, sa = dg.moving[mi].slide.value(false);
                if sa { ui.request_animation_frame(); }
                y_off = (sv - vr) * ROW_H;
                row_op = 1.0;
            } else {
                row_op = min(1.0, sort_t * 2.0);
            }
        }
        let row_y = vr * ROW_H - dg.scroll_y + y_off;

        var line = kui_ui::div(ui)
            .absolute()
            .left(0.0)
            .top(row_y)
            .w(width)
            .h(ROW_H)
            .bg(p.panel)
            .border_b_1()
            .border_color(p.line)
            .opacity(row_op)
            .flex_row()
            .items_center()
            .child(
                kui_ui::div(ui)
                    .id(str("grid-row-number-", vr))
                    .w(gutter)
                    .h_full()
                    .flex_none()
                    .px_pad(4.0)
                    .flex_row()
                    .items_center()
                    .child(
                        kui_ui::text_el(ui, str(vr + 1))
                            .text_size(11.0)
                            .text_color(p.faint)
                    )
            );

        var vc: i64 = 0;
        while vc < dg.visible_cols.len {
            let col = dg.visible_cols[vc];
            var cell_bg = kgpui::transparent_black();
            // Decaying edit highlight (0.9s, p.success opacity 0.20)
            var fi: i64 = 0;
            while fi < dg.edits.len {
                if dg.edits[fi].row == data_r && dg.edits[fi].col == col {
                    let e_age, e_act = dg.edits[fi].clock.time(0.9, rm);
                    if e_act { ui.request_animation_frame(); }
                    let strength = 1.0 - e_age / 0.9;
                    if strength > 0.0 {
                        cell_bg = p.success.opacity(strength * 0.20);
                    }
                    break;
                }
                fi += 1;
            }

            var cell_el = kui_ui::div(ui)
                .id(str("grid-cell-", vr, "-", vc))
                .role(kgpui::Role.GridCell)
                .relative()
                .flex_none()
                .w(tracks.columns[vc])
                .h_full()
                .overflow_hidden()
                .border_l_1()
                .border_color(p.line)
                .px_pad(4.0)
                .bg(cell_bg)
                .flex_row()
                .items_center();

            if dg.editing_row == data_r && dg.editing_col == col {
                cell_el = cell_el.child(
                    kui::input_line(ui, dg.cell_editor, "", 12.0, 28.0, p.ink, p.faint, p.bright.opacity(0.22))
                );
            } else {
                let v = cell_text(dg, data_r, col);
                cell_el = cell_el.child(
                    kui_ui::text_el(ui, v)
                        .text_size(12.0)
                        .text_color(p.ink)
                        .truncate()
                );
                if dg.anchor.row == vr && dg.anchor.col == vc && dg.active.row == vr && dg.active.col == vc {
                    cell_el = cell_el.child(
                        kui_ui::div(ui)
                            .id("grid-fill")
                            .absolute()
                            .right(0.0)
                            .bottom(0.0)
                            .size(7.0)
                            .bg(p.secondary)
                            .cursor_pointer()
                    );
                }
            }
            line = line.child(cell_el);
            vc += 1;
        }
        rows_box = rows_box.child(line);
        vr += 1;
    }

    // 12. 8-Slide animated selection range + active border overlays clipped to body
    if has_cells {
        let rx0 = sel_rect[0];
        let rx1 = sel_rect[1];
        let ry0 = sel_rect[2] - dg.scroll_y;
        let ry1 = sel_rect[3] - dg.scroll_y;
        let ax0 = sel_rect[4];
        let ax1 = sel_rect[5];
        let ay0 = sel_rect[6] - dg.scroll_y;
        let ay1 = sel_rect[7] - dg.scroll_y;

        rows_box = rows_box
            .child(
                kui_ui::div(ui)
                    .absolute()
                    .left(rx0)
                    .top(ry0)
                    .w(max(1.0, rx1 - rx0))
                    .h(max(1.0, ry1 - ry0))
                    .bg(p.ink.opacity(0.045))
                    .border_1()
                    .border_color(p.secondary.opacity(0.44))
            )
            .child(
                kui_ui::div(ui)
                    .absolute()
                    .left(ax0)
                    .top(ay0)
                    .w(max(1.0, ax1 - ax0))
                    .h(max(1.0, ay1 - ay0))
                    .border_1()
                    .border_color(p.secondary)
            );
    }

    // 13. Horizontal scrollable viewport + sticky frozen gutter overlay
    var table_wrap = kui_ui::div(ui)
        .relative()
        .w_full()
        .child(
            kui_ui::div(ui)
                .id("horizontal")
                .w_full()
                .overflow_x_scroll()
                .child(
                    kui_ui::div(ui)
                        .w(width)
                        .flex_none()
                        .flex_col()
                        .child(head)
                        .child(rows_box)
                )
        );

    if dg.scroll_x > 0.01 {
        var frozen_body = kui_ui::div(ui)
            .relative()
            .w(gutter)
            .h(BODY_H)
            .bg(p.panel)
            .border_r_1()
            .border_color(p.line)
            .overflow_hidden();
        var fr = first_vis;
        while fr < end_vis {
            frozen_body = frozen_body.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(0.0)
                    .top(fr * ROW_H - dg.scroll_y)
                    .w(gutter)
                    .h(ROW_H)
                    .px_pad(4.0)
                    .border_b_1()
                    .border_color(p.line)
                    .flex_row()
                    .items_center()
                    .child(kui_ui::text_el(ui, str(fr + 1)).text_size(11.0).text_color(p.faint))
            );
            fr += 1;
        }
        table_wrap = table_wrap.child(
            kui_ui::div(ui)
                .id("grid-fixed-gutter")
                .absolute()
                .left(0.0)
                .top(0.0)
                .w(gutter)
                .h(HEADER_H + BODY_H)
                .flex_col()
                .child(kui_ui::div(ui).w(gutter).h(HEADER_H).bg(p.stage))
                .child(frozen_body)
        );
    } else {
        table_wrap = table_wrap.child(
            kui_ui::div(ui)
                .id("grid-fixed-gutter")
                .absolute()
                .left(0.0)
                .top(0.0)
                .w(gutter)
                .h(HEADER_H + BODY_H)
        );
    }

    // 14. Footer (Row R · Count C [· Sum S] over full anchor..=active rect)
    let sel_count: i64 = if !has_cells {
        0
    } else {
        (abs(dg.active.row - dg.anchor.row) + 1) * (abs(dg.active.col - dg.anchor.col) + 1)
    };
    let sum_val, has_sum = selection_sum(dg);
    var footer_txt: u8[>..] = [];
    format(
        footer_txt,
        kui::tr(ui, "Row", "行"), " ", dg.active.row + 1,
        "  ·  ",
        kui::tr(ui, "Count", "计数"), " ", sel_count,
    );
    if has_sum {
        format(footer_txt, "   ·   ", kui::tr(ui, "Sum", "合计"), " ", format_sum_f64(sum_val));
    }

    let reset_lbl = kui::tr(ui, "Reset", "重置");
    var reset_btn = kui_ui::div(ui)
        .id("reset")
        .role(kgpui::Role.Button)
        .aria_label(reset_lbl)
        .tab_index(0)
        .flex_none()
        .h(28.0)
        .px_pad(10.0)
        .rounded(r)
        .bg(p.panel)
        .hover_bg(p.hover)
        .cursor_pointer()
        .focus_ring(p.focus)
        .flex_row()
        .items_center()
        .justify_center()
        .child(
            kui_ui::text_el(ui, reset_lbl)
                .text_size(13.0)
                .font_medium()
                .text_color(p.ink)
                .whitespace_nowrap()
        );
    if ui.control_pressed(reset_eid) { reset_btn = reset_btn.opacity(0.74); }

    var card = kui_ui::div(ui)
        .id(dg.id_str)
        .role(kgpui::Role.Grid)
        .tab_index(0)
        .relative()
        .w(panel_w)
        .max_w(panel_w)
        .rounded(r)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .child(
            kui_ui::div(ui)
                .w_full()
                .p(8.0)
                .flex_row()
                .items_center()
                .justify_between()
                .child(kui_ui::text_el(ui, dg.title).text_size(15.0).text_color(p.ink))
                .child(reset_btn)
        )
        .child(toolbar)
        .child(table_wrap)
        .child(
            kui_ui::div(ui)
                .w_full()
                .px_pad(8.0)
                .py_pad(4.0)
                .child(kui_ui::text_el(ui, footer_txt).text_size(12.0).text_color(p.secondary))
        );

    // 15. Floating overlay Filters / Columns popover (exact data_grid.rs:513-615)
    if dg.panel != GridPanel.None {
        let pop_w = max(1.0, min(260.0, ui.viewport_w - 24.0));
        let pop_max_h = max(80.0, ui.viewport_h - 24.0);
        var pop = kui_ui::div(ui)
            .id("grid-panel")
            .role(kgpui::Role.Dialog)
            .tab_index(-1)
            .w(pop_w)
            .max_h(pop_max_h)
            .overflow_y_scroll()
            .p(8.0)
            .gap(4.0)
            .flex_col()
            .rounded(r)
            .bg(p.panel)
            .border_1()
            .border_color(p.line)
            .shadow_lg();

        if dg.panel == GridPanel.Filters {
            let ph_txt = kui::tr(ui, "Filter value", "筛选值");
            var fi: i64 = 0;
            while fi < dg.num_cols && fi < dg.col_filters.len {
                dg.col_filters[fi].placeholder = ph_txt;
                let fe_ev = kui::edit_input(dg.col_filters[fi], ui);
                match fe_ev {
                    Changed => { rebuild_order(dg, rm); ui.request_animation_frame(); },
                    Cancelled => { close_panel(dg, ui); ui.request_animation_frame(); },
                    Submitted => { close_panel(dg, ui); ui.request_animation_frame(); },
                    _ => {},
                }
                let fe_el = kui::input_line(ui, dg.col_filters[fi], ph_txt, 12.0, 26.0, p.ink, p.faint, p.bright.opacity(0.22));
                pop = pop.child(
                    kui_ui::div(ui)
                        .w_full()
                        .flex_row()
                        .items_center()
                        .gap(4.0)
                        .child(
                            kui_ui::text_el(ui, dg.headers[fi].buf)
                                .w(78.0)
                                .flex_none()
                                .text_size(12.0)
                                .text_color(p.ink)
                                .truncate()
                        )
                        .child(
                            kui_ui::div(ui)
                                .h(28.0)
                                .flex_1()
                                .min_w_0()
                                .px_pad(6.0)
                                .rounded(r)
                                .border_1()
                                .border_color(if ui.is_focus_visible(dg.col_filters[fi].id) { p.focus } else { p.line })
                                .flex_row()
                                .items_center()
                                .child(fe_el)
                        )
                );
                fi += 1;
            }
        } else {
            // Rust column order: visible columns in current order, followed by hidden columns.
            var col_order: i64[>..] = [];
            var vi: i64 = 0;
            while vi < dg.visible_cols.len {
                col_order.push(dg.visible_cols[vi]);
                vi += 1;
            }
            var hc: i64 = 0;
            while hc < dg.num_cols {
                if !col_is_visible(dg, hc) { col_order.push(hc); }
                hc += 1;
            }

            var ci: i64 = 0;
            while ci < col_order.len {
                let col = col_order[ci];
                let vis = col_is_visible(dg, col);
                let name = dg.headers[col].buf;
                let tog_aria = str(kui::tr(ui, "Show column", "显示列"), " ", name);

                var line = kui_ui::div(ui)
                    .w_full()
                    .flex_row()
                    .items_center()
                    .gap(4.0)
                    .child(
                        kui_ui::div(ui)
                            .id(str("show-col-", col))
                            .role(kgpui::Role.Button)
                            .aria_label(tog_aria)
                            .tab_index(0)
                            .flex_1()
                            .min_w_0()
                            .h(28.0)
                            .px_pad(6.0)
                            .rounded(r)
                            .bg(p.panel)
                            .hover_bg(p.hover)
                            .cursor_pointer()
                            .focus_ring(p.focus)
                            .flex_row()
                            .items_center()
                            .justify_start()
                            .gap(6.0)
                            .child(if vis {
                                kui::glyph_icon(ui, kui::Glyph.Check, 12.0, p.ink)
                            } else {
                                kui_ui::div(ui).size(12.0).flex_none()
                            })
                            .child(kui_ui::text_el(ui, name).text_size(12.0).text_color(p.ink).truncate())
                    );
                if vis {
                    let ml_aria = str(kui::tr(ui, "Move left", "左移"), " ", name);
                    let mr_aria = str(kui::tr(ui, "Move right", "右移"), " ", name);
                    line = line
                        .child(
                            kui_ui::div(ui)
                                .id(str("move-left-", col))
                                .role(kgpui::Role.Button)
                                .aria_label(ml_aria)
                                .tab_index(0)
                                .size(26.0).flex_none().rounded(r)
                                .bg(p.panel).hover_bg(p.hover)
                                .cursor_pointer().focus_ring(p.focus)
                                .flex_row().items_center().justify_center()
                                .child(kui::glyph_icon(ui, kui::Glyph.Up, 12.0, p.secondary))
                        )
                        .child(
                            kui_ui::div(ui)
                                .id(str("move-right-", col))
                                .role(kgpui::Role.Button)
                                .aria_label(mr_aria)
                                .tab_index(0)
                                .size(26.0).flex_none().rounded(r)
                                .bg(p.panel).hover_bg(p.hover)
                                .cursor_pointer().focus_ring(p.focus)
                                .flex_row().items_center().justify_center()
                                .child(kui::glyph_icon(ui, kui::Glyph.Down, 12.0, p.secondary))
                        );
                }
                pop = pop.child(line);
                ci += 1;
            }
        }

        let anchor_eid = if dg.panel == GridPanel.Filters { filter_btn_eid } else { cols_btn_eid };
        let anchor_b = ui.bounds_of(anchor_eid);
        let grid_b = ui.bounds_of(grid_eid);
        let est_h = min(pop_max_h, 36.0 * dg.num_cols + 16.0);
        let pos = kui::place_flyout(
            anchor_b,
            pop_w,
            est_h,
            ui.viewport_w,
            ui.viewport_h,
            kui::FlyoutSide.Bottom,
            kui::FlyoutAlign.End,
            4.0,
            12.0,
        );
        let local_x = if grid_b.size.width > 0.0 { pos.x - grid_b.origin.x } else { max(0.0, panel_w - pop_w - 8.0) };
        let local_y = if grid_b.size.height > 0.0 { pos.y - grid_b.origin.y } else { 76.0 };

        card = card.child(
            kui_ui::div(ui)
                .overlay()
                .absolute()
                .left(local_x)
                .top(local_y)
                .child(pop)
        );
    }

    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .child(card)
}

var g_dg: DataGrid = DataGrid {
    id_str: "grid",
    ..
};
var g_dg_owner: i64 = -1;

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("demo:data-grid");
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    var need_init = false;
    {
        let st .= ui.state_of(sid);
        if !st.initialized || g_dg_owner != ui.kg_session_id {
            st.initialized = true;
            need_init = true;
        }
    }
    if need_init {
        init_grid(g_dg, "grid", zh);
        g_dg_owner = ui.kg_session_id;
    }
    render(g_dg, ui)
}
