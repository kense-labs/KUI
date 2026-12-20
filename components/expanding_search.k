// ExpandingSearch — An expandable search box with grouped suggestions,
// spring width transition, ranked filtering, bold substring highlighting,
// snappy sliding row highlight, smooth icon emphasis fade, and keyboard selection.
// 1:1 source-level, layout, motion, and interaction pure-K port of KUI:
//   - registry/src/components/expanding_search.rs
//   - apps/story/src/family_story/fields.rs

namespace kui_expanding_search;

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
import primitives.control;
import primitives.family;
import primitives.editor;
import primitives.glyph;

const MAX_ITEMS: i64 = 64;
const MAX_SUGGESTIONS: i64 = 32;
const ICON_FADE_SECONDS: f32 = 0.16;

// --- UTF-8 Safe Bounded Buffer, Case-Folding & Substring Highlight Helpers ---

fn utf8_clip(src: const u8[:], cap: i64) -> i64 {
    var n = min(src.len, cap);
    while n > 0 && n < src.len && (src[n] & 0xc0) == 0x80 {
        n -= 1;
    }
    n
}

fn buf64(src: const u8[:]) -> u8[..64] {
    var out: u8[..64] = [];
    let n = utf8_clip(src, 64);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf128(src: const u8[:]) -> u8[..128] {
    var out: u8[..128] = [];
    let n = utf8_clip(src, 128);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf160(src: const u8[:]) -> u8[..160] {
    var out: u8[..160] = [];
    let n = utf8_clip(src, 160);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf256(src: const u8[:]) -> u8[..256] {
    var out: u8[..256] = [];
    let n = utf8_clip(src, 256);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn is_ws(b: u8) -> bool {
    b == ' ' || b == '\t' || b == '\n' || b == '\r'
}

fn trim_ws(src: const u8[:]) -> const u8[:] {
    var lo: i64 = 0;
    var hi: i64 = src.len;
    while lo < hi && is_ws(src[lo]) { lo += 1; }
    while hi > lo && is_ws(src[hi - 1]) { hi -= 1; }
    src[lo..hi]
}

fn lower_codepoint(cp: u32) -> u32 {
    if cp >= 0x41 && cp <= 0x5A { return cp + 32; }
    if (cp >= 0xC0 && cp <= 0xD6) || (cp >= 0xD8 && cp <= 0xDE) { return cp + 32; }
    if cp >= 0x0100 && cp <= 0x017E && (cp & 1) == 0 {
        if cp != 0x0130 && cp != 0x0138 && cp != 0x0149 { return cp + 1; }
    }
    if cp >= 0x0391 && cp <= 0x03AB && cp != 0x03A2 { return cp + 32; }
    if cp >= 0x0410 && cp <= 0x042F { return cp + 32; }
    if cp >= 0xFF21 && cp <= 0xFF3A { return cp + 32; }
    cp
}

fn push_utf8_cp(dst: u8[>..]&, cp: u32) {
    if cp < 0x80 {
        dst.push(cp as u8);
    } else if cp < 0x800 {
        dst.push((0xC0 | (cp >> 6)) as u8);
        dst.push((0x80 | (cp & 0x3F)) as u8);
    } else if cp < 0x10000 {
        dst.push((0xE0 | (cp >> 12)) as u8);
        dst.push((0x80 | ((cp >> 6) & 0x3F)) as u8);
        dst.push((0x80 | (cp & 0x3F)) as u8);
    } else {
        dst.push((0xF0 | (cp >> 18)) as u8);
        dst.push((0x80 | ((cp >> 12) & 0x3F)) as u8);
        dst.push((0x80 | ((cp >> 6) & 0x3F)) as u8);
        dst.push((0x80 | (cp & 0x3F)) as u8);
    }
}

fn to_lower_utf8(src: const u8[:]) -> u8[>..] {
    var out: u8[>..] = [];
    var off: i64 = 0;
    while off < src.len {
        let cp, nxt = kui_ui::utf8_next(src, off);
        push_utf8_cp(out, lower_codepoint(cp));
        off = if nxt > off { nxt } else { off + 1 };
    }
    out
}

fn bytes_starts_with(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len > hay.len { return false; }
    var i: i64 = 0;
    while i < needle.len {
        if hay[i] != needle[i] { return false; }
        i += 1;
    }
    true
}

fn bytes_contains(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    if needle.len > hay.len { return false; }
    let lim = hay.len - needle.len;
    var i: i64 = 0;
    while i <= lim {
        var matched = true;
        var j: i64 = 0;
        while j < needle.len {
            if hay[i + j] != needle[j] {
                matched = false;
                break;
            }
            j += 1;
        }
        if matched { return true; }
        i += 1;
    }
    false
}

// Case-insensitive UTF-8 byte range of `needle` inside `text` (1:1 port of Rust `highlight_range`).
fn highlight_range(text: const u8[:], needle: const u8[:]) -> bool, i64, i64 {
    if needle.len == 0 { return false, 0, 0; }
    let needle_low = to_lower_utf8(needle);
    if needle_low.len == 0 { return false, 0, 0; }
    var start_off: i64 = 0;
    while start_off < text.len {
        var match_text: u8[>..] = [];
        var cur_off = start_off;
        while cur_off < text.len {
            let cp, nxt = kui_ui::utf8_next(text, cur_off);
            let adv = if nxt > cur_off { nxt } else { cur_off + 1 };
            push_utf8_cp(match_text, lower_codepoint(cp));
            if match_text.len == needle_low.len && bytes_starts_with(needle_low, match_text) {
                return true, start_off, adv;
            }
            if !bytes_starts_with(needle_low, match_text) {
                break;
            }
            cur_off = adv;
        }
        let _, next_start = kui_ui::utf8_next(text, start_off);
        start_off = if next_start > start_off { next_start } else { start_off + 1 };
    }
    return false, 0, 0;
}

// --- Public Data Model & Events (1:1 Rust Parity) ---

struct SearchItem {
    id: u8[..64] = [],
    title: u8[..128] = [],
    group: u8[..64] = [],
    detail: u8[..160] = [],
    keywords: u8[..256] = [],
    icon: kui::Glyph = kui::Glyph.FileText,
}

fn search_item(id: const u8[:], title: const u8[:]) -> SearchItem {
    SearchItem {
        id: buf64(id),
        title: buf128(title),
        group: [],
        detail: [],
        keywords: [],
        icon: kui::Glyph.FileText,
    }
}

fn description(item: SearchItem, group: const u8[:], detail: const u8[:], icon: kui::Glyph) -> SearchItem {
    var out = item;
    out.group = buf64(group);
    out.detail = buf160(detail);
    out.icon = icon;
    out
}

fn keywords(item: SearchItem, v: const u8[:]) -> SearchItem {
    var out = item;
    out.keywords = buf256(v);
    out
}

enum SearchEventKind {
    None,
    Expanded,
    Selected,
}

struct SearchEvent {
    kind: SearchEventKind = SearchEventKind.None,
    expanded: bool = false,
    selected_id: u8[..64] = [],
}

fn event_none() -> SearchEvent {
    SearchEvent { kind: SearchEventKind.None, expanded: false, selected_id: [] }
}

fn event_expanded(open: bool) -> SearchEvent {
    SearchEvent { kind: SearchEventKind.Expanded, expanded: open, selected_id: [] }
}

fn event_selected(id: const u8[:]) -> SearchEvent {
    SearchEvent { kind: SearchEventKind.Selected, expanded: false, selected_id: buf64(id) }
}

enum SearchAnchor {
    Start,
    Center,
    End,
}

struct SuggestionId {
    value: u8[..64] = [],
}

struct ExpandingSearch {
    id_str: u8[..64] = [],
    label: u8[..128] = [],
    items: SearchItem[..64] = [],
    suggestions: SuggestionId[..32] = [],
    results: i64[..64] = [],
    results_valid: bool = false,
    active_row: i64 = -1,
    open: bool = false,
    width: f32 = 360.0,
    limit: i64 = 6,
    anchor: SearchAnchor = SearchAnchor.End,
    editor: kui::Editor = kui::Editor { id: 0, mode: kui::InputMode.Combobox },
    slide: kui_ui::Slide = kui_ui::Slide { omega: 12.47 },
    high: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    icon_fade: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    icon_start: f32[..64] = [],
    last_hovered_id: u64 = 0,
}

// --- Deterministic ElementId Helpers ---

fn base_id(id: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id.len > 0 { id } else { "find" })
}

fn shell_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(base_id(id), "shell")
}

fn open_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(base_id(id), "open")
}

fn clear_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(base_id(id), "clear")
}

fn results_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(base_id(id), "results")
}

fn count_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(base_id(id), "count")
}

fn result_row_id(id: const u8[:], item_id: const u8[:]) -> u64 {
    kui_ui::eid_child(results_id(id), item_id)
}

// --- Constructors, Builders & Accessors ---

fn set_items(es: ExpandingSearch&, items: const SearchItem[:]) {
    let n = min(items.len, MAX_ITEMS);
    es.items.resize(n, SearchItem {});
    var i: i64 = 0;
    while i < n {
        es.items[i] = items[i];
        i += 1;
    }
    es.results_valid = false;
}

fn new(id: const u8[:], label: const u8[:], items: const SearchItem[:]) -> ExpandingSearch {
    let id_use: const u8[:] = if id.len > 0 { id } else { "find" };
    let ed_id = str(id_use, "-ed");
    var es = ExpandingSearch {
        id_str: buf64(id_use),
        label: buf128(label),
        items: [],
        suggestions: [],
        results: [],
        results_valid: false,
        active_row: -1,
        open: false,
        width: 360.0,
        limit: 6,
        anchor: SearchAnchor.End,
        editor: kui::editor_new(ed_id, kui::InputMode.Combobox, ""),
        slide: kui_ui::slide_new(0.0),
        high: kui_ui::slide_snappy(0.0),
        icon_fade: kui_ui::phase_clock_new(),
        icon_start: [],
        last_hovered_id: 0,
    };
    es.set_items(items);
    es
}

fn new(id: const u8[:] = "find", label: const u8[:] = "Search") -> ExpandingSearch {
    var empty_items: SearchItem[..1] = [];
    new(id, label, empty_items)
}

fn with_items(es: ExpandingSearch, items: const SearchItem[:]) -> ExpandingSearch {
    var out = es;
    out.set_items(items);
    out
}

fn with_suggestions(es: ExpandingSearch, ids: const (const u8[:])[:]) -> ExpandingSearch {
    var out = es;
    let n = min(ids.len, MAX_SUGGESTIONS);
    out.suggestions.resize(n, SuggestionId {});
    var i: i64 = 0;
    while i < n {
        out.suggestions[i] = SuggestionId { value: buf64(ids[i]) };
        i += 1;
    }
    out.results_valid = false;
    out
}

fn with_layout(es: ExpandingSearch, anchor: SearchAnchor, width: f32, max_results: i64) -> ExpandingSearch {
    var out = es;
    out.anchor = anchor;
    out.width = max(42.0, width);
    out.limit = max(1, max_results);
    out.results_valid = false;
    out
}

fn is_open(es: const ExpandingSearch&) -> bool { es.open }
fn query(es: const ExpandingSearch&) -> const u8[:] { es.editor.text_value() }
fn result_count(es: const ExpandingSearch&) -> i64 { es.results.len }
fn active_index(es: const ExpandingSearch&) -> i64 { es.active_row }

// --- Filtering, Grouping, Geometry & Icon Emphasis (Exact Rust Parity) ---

fn first_group_pos(items: const SearchItem[:], grp: const u8[:]) -> i64 {
    var i: i64 = 0;
    while i < items.len {
        if items[i].group[..] == grp { return i; }
        i += 1;
    }
    items.len
}

fn find_item_by_id(items: const SearchItem[:], target_id: const u8[:]) -> i64 {
    var i: i64 = 0;
    while i < items.len {
        if items[i].id[..] == target_id { return i; }
        i += 1;
    }
    -1
}

fn filter(es: ExpandingSearch&) {
    let trimmed = trim_ws(es.editor.text_value());
    let query_low = to_lower_utf8(trimmed);
    es.results.resize(0);

    if query_low.len == 0 {
        var si: i64 = 0;
        while si < es.suggestions.len && es.results.len < es.limit {
            let found = find_item_by_id(es.items, es.suggestions[si].value);
            if found >= 0 && es.results.len < MAX_ITEMS {
                es.results.push(found);
            }
            si += 1;
        }
    } else {
        var r_idx: i64[..64] = [];
        var r_rank: i64[..64] = [];
        var i: i64 = 0;
        while i < es.items.len {
            let title_low = to_lower_utf8(es.items[i].title);
            var rank: i64 = -1;
            if bytes_starts_with(title_low, query_low) {
                rank = 0;
            } else if bytes_contains(title_low, query_low) {
                rank = 1;
            } else {
                let kw_low = to_lower_utf8(es.items[i].keywords);
                if bytes_contains(kw_low, query_low) {
                    rank = 2;
                }
            }
            if rank >= 0 && r_idx.len < MAX_ITEMS {
                r_idx.push(i);
                r_rank.push(rank);
            }
            i += 1;
        }

        // Sort by (rank, index) ascending.
        var a: i64 = 0;
        while a < r_idx.len {
            var b = a + 1;
            while b < r_idx.len {
                if r_rank[b] < r_rank[a] || (r_rank[b] == r_rank[a] && r_idx[b] < r_idx[a]) {
                    let ti = r_idx[a]; r_idx[a] = r_idx[b]; r_idx[b] = ti;
                    let tr = r_rank[a]; r_rank[a] = r_rank[b]; r_rank[b] = tr;
                }
                b += 1;
            }
            a += 1;
        }

        let take_n = min(r_idx.len, es.limit);
        var k: i64 = 0;
        while k < take_n {
            es.results.push(r_idx[k]);
            k += 1;
        }

        // Stable sort by first catalog occurrence of item.group (preserves catalog group order
        // while keeping rank order within each group, matching Rust Vec::sort_by_key).
        var gi: i64 = 1;
        while gi < es.results.len {
            let key_idx = es.results[gi];
            let key_pos = first_group_pos(es.items, es.items[key_idx].group);
            var gj = gi;
            while gj > 0 && first_group_pos(es.items, es.items[es.results[gj - 1]].group) > key_pos {
                es.results[gj] = es.results[gj - 1];
                gj -= 1;
            }
            es.results[gj] = key_idx;
            gi += 1;
        }
    }

    es.results_valid = true;
    es.active_row = if query_low.len > 0 && es.results.len > 0 { 0 } else { -1 };
    es.icon_fade.stop();
    es.icon_start.resize(0);
    es.high.reset(0.0);
}

fn header_at(es: const ExpandingSearch&, row_i: i64, empty: bool) -> bool {
    if row_i == 0 { return true; }
    if empty { return false; }
    if row_i < 0 || row_i >= es.results.len { return false; }
    es.items[es.results[row_i]].group[..] != es.items[es.results[row_i - 1]].group[..]
}

fn row_y(es: const ExpandingSearch&, row_i: i64, empty: bool) -> f32 {
    var headers: i64 = 0;
    var k: i64 = 0;
    while k <= row_i {
        if es.header_at(k, empty) { headers += 1; }
        k += 1;
    }
    8.0 + row_i * 48.0 + headers * 30.0
}

fn icon_emphasis(es: const ExpandingSearch&, row_i: i64, progress: f32) -> f32 {
    let target: f32 = if es.active_row == row_i { 1.0 } else { 0.0 };
    let start: f32 = if row_i >= 0 && row_i < es.icon_start.len { es.icon_start[row_i] } else { target };
    kui_ui::clamp01(start + (target - start) * progress)
}

fn activate(es: ExpandingSearch&, row_i: i64, empty: bool, rm: bool) {
    if es.active_row == row_i || row_i < 0 || row_i >= es.results.len {
        return;
    }
    // Snapshot the visible icon emphasis so rapid pointer/keyboard retargets stay continuous.
    let progress = kui_ui::standard_ease(es.icon_fade.age(rm) / ICON_FADE_SECONDS);
    let n = es.results.len;
    var snap: f32[..64] = [];
    snap.resize(n, 0.0);
    var r: i64 = 0;
    while r < n {
        snap[r] = es.icon_emphasis(r, progress);
        r += 1;
    }
    es.icon_start.resize(n, 0.0);
    r = 0;
    while r < n {
        es.icon_start[r] = snap[r];
        r += 1;
    }
    es.icon_fade.restart(rm);
    es.active_row = row_i;
    es.high.set(es.row_y(row_i, empty), rm);
}

fn expand(es: ExpandingSearch&, ui: kui_ui::Ui&, rm: bool) {
    if es.open { return; }
    es.open = true;
    es.slide.set(1.0, rm);
    es.editor.set_text("");
    ui.set_focus(es.editor.id, false);
    es.editor.was_focused = true;
    es.last_hovered_id = 0;
    es.filter();
}

fn collapse(es: ExpandingSearch&, restore: bool, ui: kui_ui::Ui&, trig_id: u64, rm: bool, kb_focus: bool) {
    if !es.open { return; }
    es.open = false;
    es.slide.set(0.0, rm);
    es.editor.was_focused = false;
    es.last_hovered_id = 0;
    if restore {
        ui.set_focus(trig_id, kb_focus);
    }
}

fn choose(es: ExpandingSearch&, row_i: i64, ui: kui_ui::Ui&, trig_id: u64, rm: bool, kb_focus: bool) -> SearchEvent {
    if !es.open || row_i < 0 || row_i >= es.results.len {
        return event_none();
    }
    let idx = es.results[row_i];
    let ev = event_selected(es.items[idx].id);
    es.collapse(true, ui, trig_id, rm, kb_focus);
    ev
}

fn is_internal_eid(
    es: const ExpandingSearch&,
    base: u64,
    sh_id: u64,
    clr_id: u64,
    res_id: u64,
    cnt_id: u64,
    target: u64,
) -> bool {
    if target == 0 { return false; }
    if target == base || target == sh_id || target == clr_id || target == res_id || target == cnt_id || target == es.editor.id {
        return true;
    }
    var ri: i64 = 0;
    while ri < es.results.len {
        let idx = es.results[ri];
        if kui_ui::eid_child(res_id, es.items[idx].id) == target {
            return true;
        }
        ri += 1;
    }
    false
}

fn render_title(ui: kui_ui::Ui&, title: const u8[:], term: const u8[:], ink: kgpui::Hsla) -> kui_ui::El {
    let matched, hl_start, hl_end = highlight_range(title, term);
    if !matched {
        return kui_ui::text_el(ui, title)
            .text_size(14.0)
            .text_color(ink)
            .truncate();
    }
    var row = kui_ui::div(ui)
        .w_full().min_w_0().overflow_hidden()
        .flex_row().items_center();
    if hl_start > 0 {
        row = row.child(
            kui_ui::text_el(ui, title[0..hl_start])
                .flex_none()
                .text_size(14.0)
                .text_color(ink)
                .whitespace_nowrap()
        );
    }
    row = row.child(
        kui_ui::text_el(ui, title[hl_start..hl_end])
            .flex_none()
            .text_size(14.0)
            .font_bold()
            .text_color(ink)
            .whitespace_nowrap()
    );
    if hl_end < title.len {
        row = row.child(
            kui_ui::text_el(ui, title[hl_end..title.len])
                .min_w_0()
                .text_size(14.0)
                .text_color(ink)
                .truncate()
        );
    }
    row
}

// --- Main Component Render (Zero Hardcoded Catalog Data) ---

fn render(es: ExpandingSearch&, ui: kui_ui::Ui&) -> kui_ui::El, SearchEvent {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;

    let base = base_id(es.id_str);
    let sh_id = kui_ui::eid_child(base, "shell");
    let trig_id = kui_ui::eid_child(base, "open");
    let clr_id = kui_ui::eid_child(base, "clear");
    let res_id = kui_ui::eid_child(base, "results");
    let cnt_id = kui_ui::eid_child(base, "count");

    var out_ev = event_none();
    var just_opened = false;

    if !es.open {
        if ui.was_clicked(trig_id) {
            es.expand(ui, rm);
            out_ev = event_expanded(true);
            just_opened = true;
        }
    }

    if es.open && !just_opened {
        if !es.results_valid {
            es.filter();
        }
        var handled_pointer = false;

        // 1. Clear button click (clears query and retains editor focus, matching Rust).
        if es.editor.text_value().len > 0 && ui.was_clicked(clr_id) {
            es.editor.set_text("");
            ui.set_focus(es.editor.id, false);
            es.editor.was_focused = true;
            es.filter();
            handled_pointer = true;
        }

        // 2. Result row click (selects item, collapses, and restores focus to trigger).
        if !handled_pointer {
            var ci: i64 = 0;
            while ci < es.results.len {
                let idx = es.results[ci];
                let rid = kui_ui::eid_child(res_id, es.items[idx].id);
                if ui.was_clicked(rid) {
                    out_ev = es.choose(ci, ui, trig_id, rm, ui.click_from_keyboard);
                    handled_pointer = true;
                    break;
                }
                ci += 1;
            }
        }

        // 3. Click outside both shell and dropdown panel collapses without stealing focus.
        if es.open && !handled_pointer {
            let sh_b = ui.bounds_of(sh_id);
            let res_b = ui.bounds_of(res_id);
            if sh_b.size.width > 0.0 && sh_b.size.height > 0.0 && ui.mouse_down_outside2(sh_b, res_b) {
                es.collapse(false, ui, trig_id, rm, false);
                out_ev = event_expanded(false);
                handled_pointer = true;
            }
        }

        // 4. Preserve editor focus on internal MouseDown (Rust on_mouse_down prevent_default on clear/rows).
        if es.open && !handled_pointer && !ui.is_focused(es.editor.id) {
            if is_internal_eid(es, base, sh_id, clr_id, res_id, cnt_id, ui.focused_eid) {
                ui.set_focus(es.editor.id, false);
            }
        }

        // 5. Edge-triggered pointer hover activation (never overrides keyboard while mouse is stationary).
        if es.open && !handled_pointer {
            let empty_now = trim_ws(es.editor.text_value()).len == 0;
            let hov_eid = ui.hovered_eid;
            if hov_eid != es.last_hovered_id {
                var hi: i64 = 0;
                while hi < es.results.len {
                    let idx = es.results[hi];
                    let rid = kui_ui::eid_child(res_id, es.items[idx].id);
                    if hov_eid == rid && es.active_row != hi {
                        es.activate(hi, empty_now, rm);
                        break;
                    }
                    hi += 1;
                }
                es.last_hovered_id = hov_eid;
            }
        }

        // 6. Editor input (Combobox mode) + multi-keystroke Escape/Up/Down/Return handling.
        if es.open && !handled_pointer {
            let prev_text = buf256(es.editor.text_value());
            let ed_ev = es.editor.handle_input(ui);
            if ed_ev == kui::EditEvent.Blurred {
                if trim_ws(es.editor.text_value()).len == 0 {
                    es.collapse(false, ui, trig_id, rm, false);
                    out_ev = event_expanded(false);
                }
            } else if ui.is_focused(es.editor.id) {
                let text_changed = (prev_text[..] != es.editor.text_value()) || (ed_ev == kui::EditEvent.Changed);
                if text_changed {
                    es.filter();
                }
                let empty_after = trim_ws(es.editor.text_value()).len == 0;
                var ki: i64 = 0;
                while ki < ui.events.len && es.open {
                    let item = ui.events[ki];
                    if item.kind == kui_ui::UiEventKind.KeyDown {
                        let kn = ui.event_key_name(item);
                        if kn == "Escape" {
                            es.collapse(true, ui, trig_id, rm, true);
                            out_ev = event_expanded(false);
                            break;
                        } else if kn == "Down" {
                            let n = es.results.len;
                            if n > 0 {
                                let next_i = if es.active_row < 0 { 0 } else { (es.active_row + 1) % n };
                                es.activate(next_i, empty_after, rm);
                            }
                        } else if kn == "Up" {
                            let n = es.results.len;
                            if n > 0 {
                                let next_i = if es.active_row < 0 { n - 1 } else { (es.active_row + n - 1) % n };
                                es.activate(next_i, empty_after, rm);
                            }
                        } else if kn == "Return" || kn == "Enter" {
                            if es.active_row >= 0 && es.active_row < es.results.len {
                                out_ev = es.choose(es.active_row, ui, trig_id, rm, true);
                                break;
                            }
                        }
                    }
                    ki += 1;
                }
            }
        }
    }

    // Sample spring expansion progress (0.0..1.0).
    let p_raw, slide_active = es.slide.value(rm);
    let progress = kui_ui::clamp01(p_raw);
    var anim_active = slide_active;

    let raw_query = es.editor.text_value();
    let trimmed_query = trim_ws(raw_query);
    let empty = trimmed_query.len == 0;

    let max_w = max(42.0, min(es.width, ui.viewport_w - 32.0));
    let cur_w = 42.0 + (max_w - 42.0) * progress;

    // Shell bar: open border is always p.faint; closed border is p.line.
    var shell = kui_ui::div(ui)
        .id_u64(sh_id)
        .relative()
        .w(cur_w).max_w(max_w).h(42.0).flex_none()
        .px_pad(10.0)
        .rounded(r).bg(p.panel)
        .border_1().border_color(if es.open { p.faint } else { p.line })
        .overflow_hidden()
        .flex_row().items_center().gap(6.0);

    if es.open {
        let ed_line = kui::input_line(
            ui,
            es.editor,
            es.label,
            14.0,
            40.0,
            p.ink,
            p.faint,
            p.bright.opacity(0.18),
        );
        shell = shell
            .child(kui::glyph_icon(ui, kui::Glyph.Search, 17.0, p.secondary))
            .child(
                kui_ui::div(ui)
                    .flex_1().min_w_0().h_full()
                    .flex_row().items_center()
                    .child(ed_line)
            );
        if raw_query.len > 0 {
            shell = shell.child(
                kui_ui::div(ui)
                    .id_u64(clr_id)
                    .role(kgpui::Role.Button)
                    .aria_label(kui::tr(ui, "Clear search", "清除搜索"))
                    .tab_index(-1)
                    .size(26.0).flex_none().rounded(r)
                    .bg(kgpui::transparent_black()).hover_bg(p.hover)
                    .flex_row().items_center().justify_center().cursor_pointer()
                    .child(kui::glyph_icon(ui, kui::Glyph.Close, 15.0, p.secondary))
            );
        }
    } else {
        shell = shell.child(
            kui_ui::div(ui)
                .id_u64(trig_id)
                .role(kgpui::Role.Button)
                .aria_label(es.label)
                .expanded(es.open)
                .tab_index(0)
                .absolute().left(0.0).top(0.0)
                .size(40.0).rounded(r)
                .bg(kgpui::transparent_black()).hover_bg(p.hover)
                .flex_row().items_center().justify_center()
                .cursor_pointer().focus_ring(p.focus)
                .child(kui::glyph_icon(ui, kui::Glyph.Search, 18.0, p.ink))
        );
    }

    var root = kui_ui::div(ui)
        .id_u64(base)
        .relative()
        .w_full().max_w(es.width)
        .flex_col();
    if es.anchor == SearchAnchor.End { root = root.items_end(); }
    else if es.anchor == SearchAnchor.Center { root = root.items_center(); }
    else { root = root.items_start(); }

    root = root.child(shell);

    if es.open || progress > 0.03 {
        var panel = kui_ui::div(ui)
            .id_u64(res_id)
            .role(kgpui::Role.ListBox)
            .aria_label(es.label)
            .relative()
            .w(cur_w).max_w(max_w)
            .px_pad(6.0).py_pad(8.0)
            .rounded(r).bg(p.panel).border_1().border_color(p.line).shadow_md()
            .overflow_hidden()
            .opacity(progress)
            .flex_col();

        if es.active_row >= 0 && es.active_row < es.results.len {
            let ty = es.row_y(es.active_row, empty);
            es.high.set(ty, rm);
            let high_y, high_active = es.high.value(rm);
            if high_active { anim_active = true; }
            panel = panel.child(
                kui_ui::div(ui)
                    .absolute().left(6.0).right(6.0).top(high_y).h(48.0)
                    .bg(p.hover).rounded(r)
            );
        }

        let fade_t, fade_active = es.icon_fade.time(ICON_FADE_SECONDS, rm);
        if fade_active { anim_active = true; }
        let icon_progress = kui_ui::standard_ease(fade_t / ICON_FADE_SECONDS);

        var row_i: i64 = 0;
        while row_i < es.results.len {
            let idx = es.results[row_i];
            let it = es.items[idx];
            if es.header_at(row_i, empty) {
                let grp_lbl: const u8[:] = if empty {
                    kui::tr(ui, "Recent", "最近")
                } else {
                    it.group
                };
                panel = panel.child(
                    kui_ui::div(ui)
                        .h(30.0).px_pad(8.0)
                        .flex_row().items_center()
                        .child(
                            kui_ui::text_el(ui, grp_lbl)
                                .text_size(11.0).text_color(p.secondary).whitespace_nowrap()
                        )
                );
            }

            let rid = kui_ui::eid_child(res_id, it.id);
            let is_act = es.active_row == row_i;
            let emph = es.icon_emphasis(row_i, icon_progress);
            let icon_col = p.faint.blend(p.ink.opacity(emph));
            let title_el = render_title(ui, it.title, trimmed_query, p.ink);

            panel = panel.child(
                kui_ui::div(ui)
                    .id_u64(rid)
                    .role(kgpui::Role.ListBoxOption)
                    .aria_label(it.title)
                    .selected(is_act)
                    .aria_active_descendant(is_act)
                    .tab_index(-1)
                    .h(48.0).w_full().px_pad(12.0)
                    .flex_row().items_center().gap(12.0)
                    .cursor_pointer()
                    .child(
                        kui_ui::div(ui)
                            .w(18.0).flex_none()
                            .flex_row().justify_center().items_center()
                            .child(kui::glyph_icon(ui, it.icon, 16.0, icon_col))
                    )
                    .child(
                        kui_ui::div(ui)
                            .min_w_0().flex_1().flex_col()
                            .child(title_el)
                            .child(
                                kui_ui::text_el(ui, it.detail)
                                    .truncate().text_size(12.0).text_color(p.secondary)
                            )
                    )
            );
            row_i += 1;
        }

        if es.results.len == 0 {
            panel = panel.child(
                kui_ui::div(ui)
                    .p(12.0).flex_col()
                    .child(
                        kui_ui::text_el(ui, kui::tr(ui, "No results", "没有结果"))
                            .text_size(13.0).text_color(p.ink)
                    )
                    .child(
                        kui_ui::text_el(
                            ui,
                            kui::tr(
                                ui,
                                "Try a shorter word or check the spelling.",
                                "试试更短的词，或检查拼写。",
                            ),
                        )
                            .text_size(13.0).text_color(p.secondary)
                    )
            );
        }

        let n = es.results.len;
        let cnt_txt: u8[>..] = if is_zh {
            if empty { str(n, " 项最近使用") } else { str(n, " 项结果") }
        } else {
            if empty { str(n, " recent items") }
            else if n == 1 { str("1 result") }
            else { str(n, " results") }
        };
        panel = panel.child(
            kui_ui::div(ui)
                .id_u64(cnt_id)
                .role(kgpui::Role.Status)
                .px_pad(8.0)
                .child(kui_ui::text_el(ui, cnt_txt).text_size(11.0).text_color(p.secondary))
        );

        var overlay_wrap = kui_ui::div(ui)
            .overlay()
            .absolute().top(51.0)
            .child(panel);
        if es.anchor == SearchAnchor.End { overlay_wrap = overlay_wrap.right(0.0); }
        else if es.anchor == SearchAnchor.Start { overlay_wrap = overlay_wrap.left(0.0); }
        root = root.child(overlay_wrap);
    }

    if anim_active { ui.request_animation_frame(); }

    return root, out_ev;
}

// --- Story Demo (Exact 1:1 Port of apps/story/src/family_story/fields.rs) ---

fn story_items(is_zh: bool) -> SearchItem[8] {
    let projects: const u8[:] = if is_zh { "项目" } else { "Projects" };
    let docs: const u8[:] = if is_zh { "文档" } else { "Docs" };
    let d0: const u8[:] = if is_zh { "支付 · 10 月 14 日到期" } else { "Payments · Due Oct 14" };
    let d1: const u8[:] = if is_zh { "增长 · 11 月 3 日到期" } else { "Growth · Due Nov 3" };
    let d2: const u8[:] = if is_zh { "管理 · 8 份文档" } else { "Leadership · 8 docs" };
    let d3: const u8[:] = if is_zh { "支持 · 5 个待办任务" } else { "Support · 5 open tasks" };
    let d4: const u8[:] = if is_zh { "平台 · 9 月 3 日更新" } else { "Platform · Edited Sep 3" };
    let d5: const u8[:] = if is_zh { "平台 · 9 月 12 日更新" } else { "Platform · Edited Sep 12" };
    let d6: const u8[:] = if is_zh { "工程 · 9 月 18 日更新" } else { "Engineering · Edited Sep 18" };
    let d7: const u8[:] = if is_zh { "市场 · 9 月 20 日更新" } else { "Marketing · Edited Sep 20" };

    [
        search_item("billing", if is_zh { "计费迁移" } else { "Billing migration" })
            .description(projects, d0, kui::Glyph.FolderKanban)
            .keywords(str("billing ", d0)),
        search_item("mobile", if is_zh { "移动端入门" } else { "Mobile onboarding" })
            .description(projects, d1, kui::Glyph.FolderKanban)
            .keywords(str("mobile ", d1)),
        search_item("planning", if is_zh { "第四季度计划" } else { "Q4 planning" })
            .description(projects, d2, kui::Glyph.FolderKanban)
            .keywords(str("planning ", d2)),
        search_item("portal", if is_zh { "客户门户" } else { "Customer portal" })
            .description(projects, d3, kui::Glyph.FolderKanban)
            .keywords(str("portal ", d3)),
        search_item("limits", if is_zh { "API 速率限制" } else { "API rate limits" })
            .description(docs, d4, kui::Glyph.FileText)
            .keywords(str("limits ", d4)),
        search_item("incident", if is_zh { "事件响应手册" } else { "Incident response runbook" })
            .description(docs, d5, kui::Glyph.FileText)
            .keywords(str("incident ", d5)),
        search_item("release", if is_zh { "发布清单" } else { "Release checklist" })
            .description(docs, d6, kui::Glyph.FileText)
            .keywords(str("release ", d6)),
        search_item("pricing", if is_zh { "定价页文案" } else { "Pricing page copy" })
            .description(docs, d7, kui::Glyph.FileText)
            .keywords(str("pricing ", d7)),
    ]
}

struct DemoSlot {
    search: ExpandingSearch = ExpandingSearch {},
    notice: u8[..160] = [],
    lang_zh: bool = false,
}

var demo_slots: DemoSlot[>..] = [];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let slot_idx = if ui.preview_slot >= 0 && ui.preview_slot < 24 { ui.preview_slot } else { 0 };
    let _slot_idx = slot_idx;
    while demo_slots.len <= _slot_idx { demo_slots.push(DemoSlot {}); }
    let slot .= demo_slots[_slot_idx];
    let sid = kui_ui::eid_hash("demo:expanding-search");

    var need_init = false;
    var lang_changed = false;
    {
        let rs .= ui.state_of(sid);
        if !rs.initialized {
            rs.initialized = true;
            rs.bool_val = is_zh;
            need_init = true;
        } else if rs.bool_val != is_zh || slot.lang_zh != is_zh {
            rs.bool_val = is_zh;
            lang_changed = true;
        }
    }

    let label: const u8[:] = if is_zh { "搜索项目和文档" } else { "Search projects and docs" };
    if need_init {
        let items = story_items(is_zh);
        let recents: (const u8[:])[3] = ["release", "billing", "pricing"];
        slot.search = new("find", label, items)
            .with_suggestions(recents)
            .with_layout(SearchAnchor.Center, 360.0, 5);
        slot.notice.resize(0);
        slot.lang_zh = is_zh;
        ui.write_text_state(sid, "");
    } else if lang_changed {
        let items = story_items(is_zh);
        slot.search.label = buf128(label);
        slot.search.set_items(items);
        if slot.search.open {
            slot.search.filter();
        }
        slot.notice.resize(0);
        slot.lang_zh = is_zh;
    }

    let saved_text = ui.read_text_state(sid, "");
    let before_sync = buf256(slot.search.editor.text_value());
    slot.search.editor.set_text_if_changed(saved_text);
    if before_sync[..] != slot.search.editor.text_value() {
        slot.search.results_valid = false;
    }

    let search_el, ev = slot.search.render(ui);
    ui.write_text_state(sid, slot.search.editor.text_value());

    match ev.kind {
        Selected => {
            let found = find_item_by_id(slot.search.items, ev.selected_id);
            if found >= 0 {
                let prefix: const u8[:] = if is_zh { "已选择：" } else { "Selected: " };
                slot.notice = buf160(str(prefix, slot.search.items[found].title));
            }
        },
        Expanded => {
            if ev.expanded {
                slot.notice.resize(0);
            }
        },
        None => {},
    }

    let w_cap = min(360.0, max(1.0, ui.viewport_w - 32.0));
    var box = kui_ui::div(ui)
        .w(w_cap).max_w(360.0).h(268.0)
        .flex_col().items_center()
        .child(search_el);

    if slot.notice.len > 0 {
        box = box.child(
            kui_ui::div(ui)
                .mt(14.0).w_full().flex_row().justify_center()
                .child(
                    kui_ui::text_el(ui, slot.notice)
                        .text_center().text_size(13.0).text_color(p.secondary)
                )
        );
    }

    box
}
