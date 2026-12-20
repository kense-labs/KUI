// MemoryPanel — Grouped, editable assistant memory panel with master switch,
// sliding category filter chips, inline search/edit/add `kui::Editor`s, and timed Undo tray.
// 1:1 source-level, visual, layout, motion, keyboard, responsive, and interaction pure-K port of:
//   - KUI registry/src/components/memory_panel.rs (commit 1bc549e)
//   - KUI apps/story/src/extra_story/affect_pro.rs ("memory-panel")

namespace kui_memory_panel;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.draw;
import engine.path;
import engine.style;
import engine.state;
import engine.element;
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.pro_icons;
import primitives.brand_mark;
import primitives.clipboard;
import primitives.editor;
import components.pro_chrome;

// --- Constants & SVG Artwork (1:1 with memory_panel.rs L26-27) ---

const MAX_MEMORIES: i64 = 32;
const MAX_CATEGORIES: i64 = 12;
const MAX_ENTERING: i64 = 32;
const MAX_EVENTS: i64 = 16;

const EDIT_PENCIL_SVG: const u8[:] = "<path d=\"M14.5 4.5l5 5M4 20l1.2-5.5L15.8 3.9a2.1 2.1 0 0 1 3 0l1.3 1.3a2.1 2.1 0 0 1 0 3L9.5 18.8 4 20Z\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>";
const INFO_CIRCLE_SVG: const u8[:] = "<circle cx=\"12\" cy=\"12\" r=\"9\" stroke=\"currentColor\" stroke-width=\"1.8\"></circle><path d=\"M12 11v5M12 7.8h.01\" stroke=\"currentColor\" stroke-width=\"2\" stroke-linecap=\"round\"></path>";

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:memory_panel:slot0",  "demo:memory_panel:slot1",
    "demo:memory_panel:slot2",  "demo:memory_panel:slot3",
    "demo:memory_panel:slot4",  "demo:memory_panel:slot5",
    "demo:memory_panel:slot6",  "demo:memory_panel:slot7",
    "demo:memory_panel:slot8",  "demo:memory_panel:slot9",
    "demo:memory_panel:slot10", "demo:memory_panel:slot11",
    "demo:memory_panel:slot12", "demo:memory_panel:slot13",
    "demo:memory_panel:slot14", "demo:memory_panel:slot15",
];

// --- Deterministic Scoped ElementId Helpers (matching pro_eid(&self.id, ...)) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn panel_base_eid(id: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id.len > 0 { id } else { "memory-panel" })
}

fn card_frame_eid(base: u64) -> u64 { eid_key(base, "card-frame") }
fn loading_eid(base: u64) -> u64 { eid_key(base, "loading-shell") }
fn empty_eid(base: u64) -> u64 { eid_key(base, "empty-shell") }
fn restore_mp_eid(base: u64) -> u64 { eid_key(base, "restore-mp") }
fn head_cnt_eid(base: u64) -> u64 { eid_key(base, "head-cnt") }

fn master_sw_id(base: u64) -> u8[..48] {
    var out: u8[..48] = [];
    format(out, "mp-", base, "-master-sw");
    out
}

fn master_sw_eid(base: u64) -> u64 {
    kui_ui::eid_hash(master_sw_id(base))
}

fn off_note_phase_eid(base: u64) -> u64 { eid_key(base, "off-note-phase") }
fn off_note_fold_eid(base: u64) -> u64 { eid_key(base, "off-note") }
fn cat_strip_eid(base: u64) -> u64 { eid_key(base, "cat-strip") }
fn chip_all_eid(base: u64) -> u64 { eid_key(base, "chip-all") }
fn chip_cnt_all_eid(base: u64) -> u64 { eid_key(base, "chip-cnt-all") }
fn chip_cat_eid(base: u64, cat: const u8[:]) -> u64 { eid_key(base, str("chip-", cat)) }
fn chip_cnt_cat_eid(base: u64, cat: const u8[:]) -> u64 { eid_key(base, str("chip-cnt-", cat)) }

fn open_search_eid(base: u64) -> u64 { eid_key(base, "open-search") }
fn close_search_eid(base: u64) -> u64 { eid_key(base, "close-search") }
fn search_ed_eid(base: u64) -> u64 { eid_key(base, "search-ed") }
fn search_fold_phase_eid(base: u64) -> u64 { eid_key(base, "search-fold-phase") }
fn search_fold_eid(base: u64) -> u64 { eid_key(base, "search-fold") }

fn mem_scroll_eid(base: u64) -> u64 { eid_key(base, "mem-scroll") }
fn row_ed_eid(base: u64) -> u64 { eid_key(base, "row-ed") }
fn mrow_eid(base: u64, mid: const u8[:]) -> u64 { eid_key(base, str("mrow-", mid)) }
fn mrow_hit_eid(base: u64, mid: const u8[:]) -> u64 { eid_key(base, str("mrow-hit-", mid)) }
fn mact_op_eid(base: u64, mid: const u8[:]) -> u64 { eid_key(base, str("mact-op-", mid)) }
fn act_ed_eid(base: u64, mid: const u8[:]) -> u64 { eid_key(base, str("act-ed-", mid)) }
fn act_pa_eid(base: u64, mid: const u8[:]) -> u64 { eid_key(base, str("act-pa-", mid)) }
fn act_fg_eid(base: u64, mid: const u8[:]) -> u64 { eid_key(base, str("act-fg-", mid)) }
fn mchk_eid(base: u64, mid: const u8[:]) -> u64 { eid_key(base, str("mchk-", mid)) }
fn mst_lbl_eid(base: u64, mid: const u8[:]) -> u64 { eid_key(base, str("mst-lbl-", mid)) }
fn exp_ed_eid(base: u64, mid: const u8[:]) -> u64 { eid_key(base, str("exp-ed-", mid)) }
fn mrow_exp_phase_eid(base: u64, mid: const u8[:]) -> u64 { eid_key(base, str("mrow-exp-phase-", mid)) }
fn mrow_exp_eid(base: u64, mid: const u8[:]) -> u64 { eid_key(base, str("mrow-exp-", mid)) }
fn mrow_edit_phase_eid(base: u64, mid: const u8[:]) -> u64 { eid_key(base, str("mrow-edit-phase-", mid)) }
fn mrow_edit_fold_eid(base: u64, mid: const u8[:]) -> u64 { eid_key(base, str("mrow-edit-fold-", mid)) }
fn cancel_ed_eid(base: u64, mid: const u8[:]) -> u64 { eid_key(base, str("cancel-ed-", mid)) }
fn save_ed_eid(base: u64, mid: const u8[:]) -> u64 { eid_key(base, str("save-ed-", mid)) }
fn mrow_life_phase_eid(base: u64, mid: const u8[:]) -> u64 { eid_key(base, str("mrow-life-phase-", mid)) }
fn mrow_life_eid(base: u64, mid: const u8[:]) -> u64 { eid_key(base, str("mrow-life-", mid)) }

fn newcat_strip_eid(base: u64) -> u64 { eid_key(base, "newcat-strip") }
fn newcat_eid(base: u64, cat: const u8[:]) -> u64 { eid_key(base, str("newcat-", cat)) }
fn new_ed_eid(base: u64) -> u64 { eid_key(base, "new-ed") }
fn cancel_new_eid(base: u64) -> u64 { eid_key(base, "cancel-new") }
fn save_new_eid(base: u64) -> u64 { eid_key(base, "save-new") }
fn new_mem_phase_eid(base: u64) -> u64 { eid_key(base, "new-mem-phase") }
fn new_mem_fold_eid(base: u64) -> u64 { eid_key(base, "new-mem-fold") }
fn add_mem_btn_eid(base: u64) -> u64 { eid_key(base, "add-mem-btn") }
fn add_trig_phase_eid(base: u64) -> u64 { eid_key(base, "add-trig-phase") }
fn add_trig_fold_eid(base: u64) -> u64 { eid_key(base, "add-trig-fold") }

fn undo_btn_eid(base: u64) -> u64 { eid_key(base, "undo-btn") }
fn undo_tray_pres_eid(base: u64) -> u64 { eid_key(base, "undo-tray-pres") }
fn undo_tray_eid(base: u64) -> u64 { eid_key(base, "undo-tray") }
fn status_tray_eid(base: u64) -> u64 { eid_key(base, "status-tray") }
fn tray_cnt_eid(base: u64) -> u64 { eid_key(base, "tray-cnt") }

// --- UTF-8 Safe Bounded Buffers & String Helpers ---

fn utf8_clip(src: const u8[:], cap: i64) -> i64 {
    var n = min(src.len, cap);
    while n > 0 && n < src.len && (src[n] & 0xc0) == 0x80 {
        n -= 1;
    }
    n
}

fn buf32(src: const u8[:]) -> u8[..32] {
    var out: u8[..32] = [];
    let n = utf8_clip(src, 32);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf48(src: const u8[:]) -> u8[..48] {
    var out: u8[..48] = [];
    let n = utf8_clip(src, 48);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf64(src: const u8[:]) -> u8[..64] {
    var out: u8[..64] = [];
    let n = utf8_clip(src, 64);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf96(src: const u8[:]) -> u8[..96] {
    var out: u8[..96] = [];
    let n = utf8_clip(src, 96);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf256(src: const u8[:]) -> u8[..256] {
    var out: u8[..256] = [];
    let n = utf8_clip(src, 256);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn bytes_eq(lhs: const u8[:], rhs: const u8[:]) -> bool {
    if lhs.len != rhs.len { return false; }
    var idx: i64 = 0;
    while idx < lhs.len {
        if lhs[idx] != rhs[idx] { return false; }
        idx += 1;
    }
    true
}

fn is_ascii_ws(ch: u8) -> bool {
    ch == ' ' || ch == '\t' || ch == '\r' || ch == '\n'
}

fn trim_ws(src: const u8[:]) -> const u8[:] {
    var lo: i64 = 0;
    while lo < src.len && is_ascii_ws(src[lo]) { lo += 1; }
    var hi: i64 = src.len;
    while hi > lo && is_ascii_ws(src[hi - 1]) { hi -= 1; }
    src[lo..hi]
}

fn ascii_lower(ch: u8) -> u8 {
    if ch >= 'A' && ch <= 'Z' { ch + 32 } else { ch }
}

fn ascii_upper(ch: u8) -> u8 {
    if ch >= 'a' && ch <= 'z' { ch - 32 } else { ch }
}

fn to_ascii_upper_buf(src: const u8[:]) -> u8[..64] {
    var out: u8[..64] = [];
    let n = utf8_clip(src, 64);
    var idx: i64 = 0;
    while idx < n {
        out.push(ascii_upper(src[idx]));
        idx += 1;
    }
    out
}

fn str_contains_ci(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    if needle.len > hay.len { return false; }
    let limit = hay.len - needle.len + 1;
    var i: i64 = 0;
    while i < limit {
        var matched = true;
        var j: i64 = 0;
        while j < needle.len {
            if ascii_lower(hay[i + j]) != ascii_lower(needle[j]) {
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

fn check_enter_key_pressed(ui: const kui_ui::Ui&) -> bool {
    var idx: i64 = 0;
    while idx < ui.events.len {
        let ev = ui.events[idx];
        if ev.kind == kui_ui::UiEventKind.KeyDown {
            let kn = ui.event_key_name(ev);
            if kn == "Enter" || kn == "enter" || kn == "return" {
                return true;
            }
        }
        idx += 1;
    }
    false
}

fn check_escape_key_pressed(ui: const kui_ui::Ui&) -> bool {
    var idx: i64 = 0;
    while idx < ui.events.len {
        let ev = ui.events[idx];
        if ev.kind == kui_ui::UiEventKind.KeyDown {
            let kn = ui.event_key_name(ev);
            if kn == "Escape" || kn == "escape" {
                return true;
            }
        }
        idx += 1;
    }
    false
}

fn memory_panel_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.055), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

// --- Public Data Types & Typed Events (1:1 with memory_panel.rs L29-101) ---

// Single remembered fact managed inside `MemoryPanel`.
struct MemoryEntry {
    id: u8[..48] = [],
    text: u8[..256] = [],
    category: u8[..48] = [],
    source: u8[..48] = [],
    date: u8[..32] = [],
    paused: bool = false,
}

// Construct a `MemoryEntry` with `id`, `text`, `category`, `source`, and `date`.
fn memory_entry(
    id: const u8[:],
    text: const u8[:],
    category: const u8[:],
    source: const u8[:],
    date: const u8[:],
) -> MemoryEntry {
    MemoryEntry {
        id: buf48(id),
        text: buf256(text),
        category: buf48(category),
        source: buf48(source),
        date: buf32(date),
        paused: false,
    }
}

// Start this memory in the paused state.
fn with_paused(ent: MemoryEntry, paused: bool) -> MemoryEntry {
    var out = ent;
    out.paused = paused;
    out
}

// Typed events emitted by `MemoryPanel`.
enum MemoryPanelEvent {
    EnabledChanged {
        enabled: bool,
    },
    CategoryChanged {
        has_category: bool,
        category: u8[..48],
    },
    Added {
        entry: MemoryEntry,
    },
    Edited {
        id: u8[..48],
        text: u8[..256],
    },
    Paused {
        id: u8[..48],
        paused: bool,
    },
    Forgotten {
        id: u8[..48],
    },
    Restored {
        entry: MemoryEntry,
    },
    Changed {
        count: i64,
        paused_count: i64,
    },
}

struct ForgottenRecord {
    entry: MemoryEntry = MemoryEntry {},
    original_index: i64 = 0,
    forgotten_at: f64 = -100.0,
}

struct EnteringSlot {
    id: u8[..48] = [],
    slide: kui_ui::Slide = kui_ui::Slide {},
    clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
}

// Grouped and editable assistant memory manager with master switch, category pills,
// three inline `kui::Editor` widgets (search, row edit, + New memory), and timed Undo tray.
struct MemoryPanel {
    id_buf: u8[..48] = [],
    title_buf: u8[..96] = [],
    enabled: bool = true,
    categories: u8[..48][..12] = [],
    has_selected_cat: bool = false,
    selected_cat: u8[..48] = [],
    items: MemoryEntry[..32] = [],
    searching: bool = false,
    search_buf: u8[..256] = [],
    search_editor: kui::Editor = kui::Editor { id: 0, mode: kui::InputMode.Search, .. },
    has_editing_id: bool = false,
    editing_buf: u8[..48] = [],
    has_expanded_id: bool = false,
    expanded_buf: u8[..48] = [],
    row_editor: kui::Editor = kui::Editor { id: 0, mode: kui::InputMode.Single, .. },
    has_row_editor_seeded: bool = false,
    row_editor_seeded: u8[..48] = [],
    adding_new: bool = false,
    new_category: u8[..48] = [],
    new_editor: kui::Editor = kui::Editor { id: 0, mode: kui::InputMode.Single, .. },
    has_hovered_row: bool = false,
    hovered_row: u8[..48] = [],
    has_forgotten: bool = false,
    forgotten: ForgottenRecord = ForgottenRecord {},
    entering_clocks: EnteringSlot[..32] = [],
    undo_secs: f32 = 5.5,
    added_source: u8[..48] = [],
    max_height: f32 = 356.0,
    added_seq: i64 = 0,
    boot_at: f64 = 0.0,
    measured_width: f32 = 400.0,
    loading: bool = false,
    empty: bool = false,
    event_log: MemoryPanelEvent[..16] = [],
}

// --- Default Data & Localization (1:1 with memory_panel.rs L103-173, L614-670) ---

fn default_memories() -> MemoryEntry[..32] {
    var out: MemoryEntry[..32] = [];
    out.push(
        memory_entry(
            "short-answers",
            "Likes short answers first, details only when asked",
            "Preferences",
            "You added",
            "Oct 2",
        ).with_paused(true)
    );
    out.push(memory_entry(
        "grid-inter",
        "Designs with Inter and a 4px spacing grid",
        "Preferences",
        "From Figma",
        "Oct 7",
    ));
    out.push(memory_entry(
        "role-studio",
        "Product designer and front-end developer at a small studio",
        "Work",
        "From chat",
        "Sep 28",
    ));
    out.push(memory_entry(
        "stack-vercel",
        "Ships with React, Vite and Tailwind; deploys on Vercel",
        "Work",
        "From chat",
        "Oct 3",
    ));
    out.push(memory_entry(
        "pr-morning",
        "Reviews pull requests in the morning before standup",
        "Work",
        "From GitHub",
        "Oct 9",
    ));
    out.push(memory_entry(
        "fintech-flow",
        "Redesigning a fintech onboarding flow, due Oct 24",
        "Projects",
        "From chat",
        "Oct 11",
    ));
    out.push(memory_entry(
        "tokens-clean",
        "Migrating component tokens to clean neutral surfaces",
        "Projects",
        "From Linear",
        "Oct 14",
    ));
    out
}

fn default_categories() -> u8[..48][..12] {
    var out: u8[..48][..12] = [];
    out.push(buf48("Preferences"));
    out.push(buf48("Work"));
    out.push(buf48("Projects"));
    out.push(buf48("People"));
    out
}

fn is_chinese_ui(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn localize_cat(ui: const kui_ui::Ui&, cat: const u8[:]) -> const u8[:] {
    if bytes_eq(cat, "Preferences") { return kui::tr(ui, "Preferences", "偏好"); }
    if bytes_eq(cat, "Work") { return kui::tr(ui, "Work", "工作"); }
    if bytes_eq(cat, "Projects") { return kui::tr(ui, "Projects", "项目"); }
    if bytes_eq(cat, "People") { return kui::tr(ui, "People", "联系人"); }
    cat
}

fn localize_text(ui: const kui_ui::Ui&, src: const u8[:]) -> const u8[:] {
    if bytes_eq(src, "Memory") { return kui::tr(ui, "Memory", "记忆管理"); }
    if bytes_eq(src, "Likes short answers first, details only when asked") {
        return kui::tr(ui, "Likes short answers first, details only when asked", "偏好先给简短结论，追问时再展开细节");
    }
    if bytes_eq(src, "Designs with Inter and a 4px spacing grid") {
        return kui::tr(ui, "Designs with Inter and a 4px spacing grid", "使用 Inter 字体与 4px 间距网格设计");
    }
    if bytes_eq(src, "Product designer and front-end developer at a small studio") {
        return kui::tr(ui, "Product designer and front-end developer at a small studio", "在独立工作室担任产品设计师兼前端开发");
    }
    if bytes_eq(src, "Ships with React, Vite and Tailwind; deploys on Vercel") {
        return kui::tr(ui, "Ships with React, Vite and Tailwind; deploys on Vercel", "使用 React、Vite 与 Tailwind 构建并部署在 Vercel");
    }
    if bytes_eq(src, "Reviews pull requests in the morning before standup") {
        return kui::tr(ui, "Reviews pull requests in the morning before standup", "习惯每天早会前审阅团队的代码合并请求");
    }
    if bytes_eq(src, "Redesigning a fintech onboarding flow, due Oct 24") {
        return kui::tr(ui, "Redesigning a fintech onboarding flow, due Oct 24", "正在改版金融科技新用户引导流程，10 月 24 日截止");
    }
    if bytes_eq(src, "Migrating component tokens to clean neutral surfaces") {
        return kui::tr(ui, "Migrating component tokens to clean neutral surfaces", "正在将组件设计变量迁移至极简黑白中性表面");
    }
    if bytes_eq(src, "You added") { return kui::tr(ui, "You added", "手动添加"); }
    if bytes_eq(src, "From chat") { return kui::tr(ui, "From chat", "来自对话"); }
    if bytes_eq(src, "From Figma") { return kui::tr(ui, "From Figma", "来自 Figma"); }
    if bytes_eq(src, "From GitHub") { return kui::tr(ui, "From GitHub", "来自 GitHub"); }
    if bytes_eq(src, "From Linear") { return kui::tr(ui, "From Linear", "来自 Linear"); }
    if bytes_eq(src, "Today") { return kui::tr(ui, "Today", "今天"); }
    src
}

// --- Constructors & Fluent Builders (1:1 with memory_panel.rs L228-322) ---

fn new(id_in: const u8[:] = "memory-panel") -> MemoryPanel {
    let eff_id: const u8[:] = if id_in.len > 0 { id_in } else { "memory-panel" };
    let base = panel_base_eid(eff_id);
    MemoryPanel {
        id_buf: buf48(eff_id),
        title_buf: buf96("Memory"),
        enabled: true,
        categories: default_categories(),
        has_selected_cat: false,
        selected_cat: [],
        items: default_memories(),
        searching: false,
        search_buf: [],
        search_editor: kui::Editor {
            id: search_ed_eid(base),
            mode: kui::InputMode.Search,
            ..
        },
        has_editing_id: false,
        editing_buf: [],
        has_expanded_id: false,
        expanded_buf: [],
        row_editor: kui::Editor {
            id: row_ed_eid(base),
            mode: kui::InputMode.Single,
            ..
        },
        has_row_editor_seeded: false,
        row_editor_seeded: [],
        adding_new: false,
        new_category: buf48("Preferences"),
        new_editor: kui::Editor {
            id: new_ed_eid(base),
            mode: kui::InputMode.Single,
            ..
        },
        has_hovered_row: false,
        hovered_row: [],
        has_forgotten: false,
        forgotten: ForgottenRecord {},
        entering_clocks: [],
        undo_secs: 5.5,
        added_source: buf48("You added"),
        max_height: 356.0,
        added_seq: 0,
        boot_at: kui_ui::now_secs(),
        measured_width: 400.0,
        loading: false,
        empty: false,
        event_log: [],
    }
}

fn with_title(mp: MemoryPanel, title_in: const u8[:]) -> MemoryPanel {
    var out = mp;
    out.title_buf = buf96(title_in);
    out
}

fn with_enabled(mp: MemoryPanel, enabled: bool) -> MemoryPanel {
    var out = mp;
    out.enabled = enabled;
    out
}

fn with_memories(mp: MemoryPanel, entries: const MemoryEntry[:]) -> MemoryPanel {
    var out = mp;
    out.items.resize(0);
    var idx: i64 = 0;
    while idx < entries.len && out.items.len < MAX_MEMORIES {
        out.items.push(entries[idx]);
        idx += 1;
    }
    out
}

fn with_categories(mp: MemoryPanel, cats: const (const u8[:])[:]) -> MemoryPanel {
    var out = mp;
    out.categories.resize(0);
    var idx: i64 = 0;
    while idx < cats.len && out.categories.len < MAX_CATEGORIES {
        let cb = buf48(cats[idx]);
        if cb.len > 0 {
            out.categories.push(cb);
        }
        idx += 1;
    }
    if out.categories.len > 0 {
        out.new_category = out.categories[0];
    }
    out
}

fn with_max_height(mp: MemoryPanel, max_h: f32) -> MemoryPanel {
    var out = mp;
    out.max_height = max(180.0, max_h);
    out
}

fn with_undo_seconds(mp: MemoryPanel, seconds: f32) -> MemoryPanel {
    var out = mp;
    out.undo_secs = max(1.5, seconds);
    out
}

fn with_loading(mp: MemoryPanel, loading: bool) -> MemoryPanel {
    var out = mp;
    out.loading = loading;
    out
}

fn with_empty(mp: MemoryPanel, empty: bool) -> MemoryPanel {
    var out = mp;
    out.empty = empty;
    out
}

// --- Getters & Event Queue (1:1 with memory_panel.rs L324-338) ---

fn id(mp: const MemoryPanel&) -> const u8[:] {
    mp.id_buf
}

fn title(mp: const MemoryPanel&) -> const u8[:] {
    mp.title_buf
}

fn is_enabled(mp: const MemoryPanel&) -> bool {
    mp.enabled
}

fn memories(mp: const MemoryPanel&) -> const MemoryEntry[:] {
    mp.items
}

fn count_paused_slice(entries: const MemoryEntry[:]) -> i64 {
    var total: i64 = 0;
    var idx: i64 = 0;
    while idx < entries.len {
        if entries[idx].paused { total += 1; }
        idx += 1;
    }
    total
}

fn paused_count(mp: const MemoryPanel&) -> i64 {
    count_paused_slice(mp.items)
}

fn has_selected_category(mp: const MemoryPanel&) -> bool {
    mp.has_selected_cat
}

fn selected_category(mp: const MemoryPanel&) -> const u8[:] {
    if mp.has_selected_cat { mp.selected_cat } else { "" }
}

fn is_searching(mp: const MemoryPanel&) -> bool {
    mp.searching
}

fn search_query(mp: const MemoryPanel&) -> const u8[:] {
    mp.search_buf
}

fn is_adding_new(mp: const MemoryPanel&) -> bool {
    mp.adding_new
}

fn has_editing(mp: const MemoryPanel&) -> bool {
    mp.has_editing_id
}

fn editing_id(mp: const MemoryPanel&) -> const u8[:] {
    if mp.has_editing_id { mp.editing_buf } else { "" }
}

fn expanded_id(mp: const MemoryPanel&) -> const u8[:] {
    if mp.has_expanded_id { mp.expanded_buf } else { "" }
}

fn has_undo_record(mp: const MemoryPanel&) -> bool {
    mp.has_forgotten
}

fn push_event(mp: MemoryPanel&, ev: MemoryPanelEvent) {
    if mp.event_log.len >= MAX_EVENTS {
        var idx: i64 = 1;
        while idx < mp.event_log.len {
            mp.event_log[idx - 1] = mp.event_log[idx];
            idx += 1;
        }
        mp.event_log.resize(mp.event_log.len - 1);
    }
    mp.event_log.push(ev);
}

fn events(mp: const MemoryPanel&) -> const MemoryPanelEvent[:] {
    mp.event_log
}

fn drain_events(mp: MemoryPanel&) -> MemoryPanelEvent[..16] {
    var out: MemoryPanelEvent[..16] = [];
    var idx: i64 = 0;
    while idx < mp.event_log.len && out.len < MAX_EVENTS {
        out.push(mp.event_log[idx]);
        idx += 1;
    }
    mp.event_log.resize(0);
    out
}

// --- Entering-Clock Table Helpers (for libtcc-safe dynamic slice scans) ---

fn entering_start(mp: MemoryPanel&, mid: const u8[:], rm: bool) {
    var sl = kui_ui::slide_new(0.0);
    sl.duration(1.0, 0.26, rm);
    var clk = kui_ui::phase_clock_new();
    clk.restart(rm);
    var idx: i64 = 0;
    while idx < mp.entering_clocks.len {
        if bytes_eq(mp.entering_clocks[idx].id, mid) {
            mp.entering_clocks[idx].slide = sl;
            mp.entering_clocks[idx].clock = clk;
            return;
        }
        idx += 1;
    }
    if mp.entering_clocks.len >= MAX_ENTERING {
        var sh: i64 = 1;
        while sh < mp.entering_clocks.len {
            mp.entering_clocks[sh - 1] = mp.entering_clocks[sh];
            sh += 1;
        }
        mp.entering_clocks.resize(mp.entering_clocks.len - 1);
    }
    mp.entering_clocks.push(EnteringSlot {
        id: buf48(mid),
        slide: sl,
        clock: clk,
    });
}

fn entering_remove(mp: MemoryPanel&, mid: const u8[:]) {
    var idx: i64 = 0;
    while idx < mp.entering_clocks.len {
        if bytes_eq(mp.entering_clocks[idx].id, mid) {
            var sh = idx + 1;
            while sh < mp.entering_clocks.len {
                mp.entering_clocks[sh - 1] = mp.entering_clocks[sh];
                sh += 1;
            }
            mp.entering_clocks.resize(mp.entering_clocks.len - 1);
            return;
        }
        idx += 1;
    }
}

fn entering_sample(mp: MemoryPanel&, mid: const u8[:], rm: bool) -> f32, bool, bool {
    var idx: i64 = 0;
    while idx < mp.entering_clocks.len {
        if bytes_eq(mp.entering_clocks[idx].id, mid) {
            let s_val, s_mov = mp.entering_clocks[idx].slide.value(rm);
            let c_age, c_mov = mp.entering_clocks[idx].clock.time(0.30, rm);
            let enter_open = rm || c_age > 0.012;
            let active = s_mov || c_mov;
            if !active {
                entering_remove(mp, mid);
            }
            return kui_ui::clamp01(s_val), enter_open, active;
        }
        idx += 1;
    }
    return 1.0, true, false;
}

// --- Category Collection & Lookup Helpers ---

fn categories_contains(cats: const u8[..48][:], target: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < cats.len {
        if bytes_eq(cats[idx], target) { return true; }
        idx += 1;
    }
    false
}

fn effective_categories_from(base_cats: const u8[..48][:], mems: const MemoryEntry[:]) -> u8[..48][..12] {
    var out: u8[..48][..12] = [];
    var idx: i64 = 0;
    while idx < base_cats.len && out.len < MAX_CATEGORIES {
        if !categories_contains(out, base_cats[idx]) {
            out.push(base_cats[idx]);
        }
        idx += 1;
    }
    var mi: i64 = 0;
    while mi < mems.len && out.len < MAX_CATEGORIES {
        if mems[mi].category.len > 0 && !categories_contains(out, mems[mi].category) {
            out.push(mems[mi].category);
        }
        mi += 1;
    }
    out
}

fn effective_categories(mp: const MemoryPanel&) -> u8[..48][..12] {
    effective_categories_from(mp.categories, mp.items)
}

fn count_in_category(mems: const MemoryEntry[:], cat: const u8[:]) -> i64 {
    var total: i64 = 0;
    var idx: i64 = 0;
    while idx < mems.len {
        if bytes_eq(mems[idx].category, cat) { total += 1; }
        idx += 1;
    }
    total
}

fn find_memory_index(mems: const MemoryEntry[:], mid: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < mems.len {
        if bytes_eq(mems[idx].id, mid) { return idx; }
        idx += 1;
    }
    -1
}

// --- Core Public State Mutators (1:1 with memory_panel.rs L339-479) ---

fn set_enabled(mp: MemoryPanel&, enabled: bool) {
    if mp.enabled != enabled {
        mp.enabled = enabled;
        push_event(mp, MemoryPanelEvent.EnabledChanged { enabled: enabled });
    }
}

// Select a category filter (`""` selects `"All"`).
fn select_category(mp: MemoryPanel&, category: const u8[:]) {
    if category.len == 0 {
        if mp.has_selected_cat {
            mp.has_selected_cat = false;
            mp.selected_cat.resize(0);
            push_event(mp, MemoryPanelEvent.CategoryChanged { has_category: false, category: [] });
        }
        return;
    }
    if !mp.has_selected_cat || !bytes_eq(mp.selected_cat, category) {
        let cb = buf48(category);
        mp.new_category = cb;
        mp.has_selected_cat = true;
        mp.selected_cat = cb;
        push_event(mp, MemoryPanelEvent.CategoryChanged { has_category: true, category: cb });
    }
}

// Toggle pause state on a memory by `id`. Returns `(found, new_paused_state)`.
fn toggle_pause(mp: MemoryPanel&, mid: const u8[:]) -> bool, bool {
    let idx = find_memory_index(mp.items, mid);
    if idx < 0 { return false, false; }
    mp.items[idx].paused = !mp.items[idx].paused;
    let next_paused = mp.items[idx].paused;
    push_event(mp, MemoryPanelEvent.Paused { id: buf48(mid), paused: next_paused });
    push_event(mp, MemoryPanelEvent.Changed { count: mp.items.len, paused_count: paused_count(mp) });
    return true, next_paused;
}

// Save edited text onto an existing memory by `id`.
fn save_edit(mp: MemoryPanel&, mid: const u8[:], new_text: const u8[:]) -> bool {
    let trimmed = trim_ws(new_text);
    if trimmed.len == 0 { return false; }
    let idx = find_memory_index(mp.items, mid);
    if idx < 0 { return false; }
    let clean = buf256(trimmed);
    mp.items[idx].text = clean;
    mp.has_editing_id = false;
    mp.editing_buf.resize(0);
    mp.has_row_editor_seeded = false;
    mp.row_editor_seeded.resize(0);
    push_event(mp, MemoryPanelEvent.Edited { id: buf48(mid), text: clean });
    push_event(mp, MemoryPanelEvent.Changed { count: mp.items.len, paused_count: paused_count(mp) });
    true
}

fn insert_memory_at(mp: MemoryPanel&, pos_in: i64, ent: MemoryEntry) -> bool {
    if mp.items.len >= MAX_MEMORIES { return false; }
    let pos = max(0, min(pos_in, mp.items.len));
    mp.items.push(ent);
    var idx = mp.items.len - 1;
    while idx > pos {
        mp.items[idx] = mp.items[idx - 1];
        idx -= 1;
    }
    mp.items[pos] = ent;
    true
}

fn remove_memory_at(mp: MemoryPanel&, pos: i64) -> MemoryEntry {
    let removed = mp.items[pos];
    var idx = pos + 1;
    while idx < mp.items.len {
        mp.items[idx - 1] = mp.items[idx];
        idx += 1;
    }
    mp.items.resize(mp.items.len - 1);
    removed
}

fn add_memory_with_motion(
    mp: MemoryPanel&,
    text: const u8[:],
    category: const u8[:],
    rm: bool,
) -> bool, MemoryEntry {
    let trimmed = trim_ws(text);
    if trimmed.len == 0 { return false, MemoryEntry {}; }
    if mp.items.len >= MAX_MEMORIES { return false, MemoryEntry {}; }
    var cat_buf = buf48(category);
    if cat_buf.len == 0 {
        cat_buf = if mp.new_category.len > 0 { mp.new_category } else { buf48("Preferences") };
    }
    if !categories_contains(mp.categories, cat_buf) && mp.categories.len < MAX_CATEGORIES {
        mp.categories.push(cat_buf);
    }
    mp.added_seq += 1;
    var id_buf: u8[..48] = [];
    format(id_buf, "mem-new-", mp.added_seq);
    let src_buf = if mp.added_source.len > 0 { mp.added_source } else { buf48("You added") };
    let ent = memory_entry(id_buf, trimmed, cat_buf, src_buf, "Today");
    if !insert_memory_at(mp, 0, ent) { return false, MemoryEntry {}; }
    entering_start(mp, ent.id, rm);
    mp.adding_new = false;
    push_event(mp, MemoryPanelEvent.Added { entry: ent });
    push_event(mp, MemoryPanelEvent.Changed { count: mp.items.len, paused_count: paused_count(mp) });
    return true, ent;
}

// Add a new memory to `category` with `text`. Returns `(added, entry)`.
fn add_memory(mp: MemoryPanel&, text: const u8[:], category: const u8[:]) -> bool, MemoryEntry {
    add_memory_with_motion(mp, text, category, kui::disabled_motion())
}

// Forget a memory by `id`, storing it in the timed Undo slot.
fn forget(mp: MemoryPanel&, mid: const u8[:]) -> bool {
    let idx = find_memory_index(mp.items, mid);
    if idx < 0 { return false; }
    let removed = remove_memory_at(mp, idx);
    if mp.has_editing_id && bytes_eq(mp.editing_buf, mid) {
        mp.has_editing_id = false;
        mp.editing_buf.resize(0);
        mp.has_row_editor_seeded = false;
        mp.row_editor_seeded.resize(0);
    }
    if mp.has_expanded_id && bytes_eq(mp.expanded_buf, mid) {
        mp.has_expanded_id = false;
        mp.expanded_buf.resize(0);
    }
    entering_remove(mp, mid);
    mp.has_forgotten = true;
    mp.forgotten = ForgottenRecord {
        entry: removed,
        original_index: idx,
        forgotten_at: kui_ui::now_secs(),
    };
    push_event(mp, MemoryPanelEvent.Forgotten { id: buf48(mid) });
    push_event(mp, MemoryPanelEvent.Changed { count: mp.items.len, paused_count: paused_count(mp) });
    true
}

fn undo_forget_with_motion(mp: MemoryPanel&, rm: bool) -> bool {
    if !mp.has_forgotten { return false; }
    let rec = mp.forgotten;
    mp.has_forgotten = false;
    mp.forgotten = ForgottenRecord {};
    if !insert_memory_at(mp, rec.original_index, rec.entry) { return false; }
    entering_start(mp, rec.entry.id, rm);
    push_event(mp, MemoryPanelEvent.Restored { entry: rec.entry });
    push_event(mp, MemoryPanelEvent.Changed { count: mp.items.len, paused_count: paused_count(mp) });
    true
}

// Restore the most recently forgotten memory at its original index.
fn undo_forget(mp: MemoryPanel&) -> bool {
    undo_forget_with_motion(mp, kui::disabled_motion())
}

// --- Editor Sync & Seeding Helpers ---

fn sync_editor_ids(mp: MemoryPanel&, base: u64) {
    mp.search_editor.id = search_ed_eid(base);
    mp.search_editor.mode = kui::InputMode.Search;
    mp.row_editor.id = row_ed_eid(base);
    mp.row_editor.mode = kui::InputMode.Single;
    mp.new_editor.id = new_ed_eid(base);
    mp.new_editor.mode = kui::InputMode.Single;
}

fn ensure_row_editor_seeded(mp: MemoryPanel&, ui: kui_ui::Ui&, base: u64) {
    if !mp.has_editing_id { return; }
    if mp.has_row_editor_seeded && bytes_eq(mp.row_editor_seeded, mp.editing_buf) {
        return;
    }
    let idx = find_memory_index(mp.items, mp.editing_buf);
    if idx < 0 {
        mp.has_editing_id = false;
        mp.editing_buf.resize(0);
        mp.has_row_editor_seeded = false;
        mp.row_editor_seeded.resize(0);
        return;
    }
    let seed = localize_text(ui, mp.items[idx].text);
    kui::set_text(mp.row_editor, seed);
    mp.has_row_editor_seeded = true;
    mp.row_editor_seeded = mp.editing_buf;
    ui.set_focus(row_ed_eid(base), false);
}

// --- Shared Visual Micro-Primitives (1:1 with pro_chrome.rs) ---

fn render_rolling_int(
    ui: kui_ui::Ui&,
    eid: u64,
    val: i64,
    size_px: f32,
    color: kgpui::Hsla,
    medium: bool,
) -> kui_ui::El {
    let shown, dy = kui::pro_rolling_value(ui, eid, val);
    let rounded = round(shown) as i64;
    var num_buf: u8[..16] = [];
    format(num_buf, rounded);
    var tx = kui_ui::text_el(ui, num_buf)
        .text_size(size_px)
        .text_color(color)
        .whitespace_nowrap();
    if medium { tx = tx.font_medium(); }
    if abs(dy) > 0.02 {
        tx = tx.relative().top(dy);
    }
    tx
}

fn mp_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    label: const u8[:],
    has_icon: bool,
    icon: kui::ProIcon,
    style_kind: kui::ProBtnStyle,
    small: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let h_px: f32 = if small { 28.0 } else { 32.0 };
    let pad_x: f32 = if small { 9.0 } else { 12.0 };
    let fs: f32 = if small { 12.5 } else { 13.0 };
    let isz: f32 = if small { 13.0 } else { 14.0 };
    let bg_c = match style_kind {
        Primary => p.primary,
        Secondary => p.card,
        Ghost => kgpui::transparent_black(),
        Danger => p.red_soft,
        Subtle => p.subtle,
    };
    let hov_c = match style_kind {
        Primary => kui::pro_mix_color(p.primary, p.on_primary, 0.12),
        Secondary => p.chip_hover,
        Ghost => p.hover,
        Danger => p.red.opacity(0.22),
        Subtle => p.hover,
    };
    let fg_base = match style_kind {
        Primary => p.on_primary,
        Danger => p.red_ink,
        Ghost => p.text,
        _ => p.ink,
    };
    let bc = match style_kind {
        Primary => kgpui::transparent_black(),
        Ghost => kgpui::transparent_black(),
        Danger => p.red.opacity(0.28),
        _ => p.line_strong,
    };
    let hov = kui::pro_snappy(ui, eid_key(eid, "hov"), ui.is_hovered(eid));
    let down = kui::pro_snappy(ui, eid_key(eid, "prs"), ui.control_pressed(eid));
    let face_bg = kui::pro_mix_color(bg_c, hov_c, hov);
    let fg_c = if style_kind == kui::ProBtnStyle.Ghost {
        kui::pro_mix_color(fg_base, p.ink, hov * 0.85)
    } else {
        fg_base
    };

    var inner = kui_ui::div(ui)
        .relative()
        .top(0.5 * down)
        .flex_row()
        .items_center()
        .justify_center()
        .gap(5.0);
    if has_icon {
        inner = inner.child(kui::pro_icon(ui, icon, isz * (1.0 - 0.05 * down), fg_c));
    }
    inner = inner.child(
        kui_ui::text_el(ui, label)
            .text_size(fs)
            .font_medium()
            .text_color(fg_c)
            .whitespace_nowrap()
    );

    var btn = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(label)
        .tab_index(0)
        .h(h_px)
        .px_pad(pad_x)
        .flex_none()
        .flex_row()
        .items_center()
        .justify_center()
        .rounded(7.0)
        .bg(face_bg)
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(inner);
    if bc.a > 0.001 {
        btn = btn.border_1().border_color(bc);
    }
    btn
}

fn mp_icon_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    icon: kui::ProIcon,
    aria: const u8[:],
    side: f32,
    active: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "hov"), ui.is_hovered(eid));
    let down = kui::pro_snappy(ui, eid_key(eid, "prs"), ui.control_pressed(eid));
    let act = kui::pro_phase(ui, eid_key(eid, "act"), active, 0.18, 0.18);
    let base_bg = kui::pro_mix_color(kgpui::transparent_black(), p.chip, act);
    let face_bg = kui::pro_mix_color(base_bg, p.hover, hov * (1.0 - 0.35 * act));
    let fg = kui::pro_mix_color(kui::pro_mix_color(p.muted, p.ink, act), p.ink, hov * 0.75);
    let icon_px = min(16.0, max(12.0, round(side * 0.56))) * (1.0 - 0.10 * down);

    kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(aria)
        .tab_index(0)
        .size(side)
        .flex_none()
        .rounded(7.0)
        .bg(face_bg)
        .flex_row()
        .items_center()
        .justify_center()
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(kui::pro_icon(ui, icon, icon_px, fg))
}

// --- Interaction Dispatch Helpers (extracted for libtcc -O2 safety) ---

fn poll_category_clicks(
    mp: MemoryPanel&,
    ui: kui_ui::Ui&,
    base: u64,
    cats: const u8[..48][:],
) {
    if ui.was_clicked(chip_all_eid(base)) {
        select_category(mp, "");
        return;
    }
    var idx: i64 = 0;
    while idx < cats.len {
        let cat = cats[idx];
        if ui.was_clicked(chip_cat_eid(base, cat)) {
            select_category(mp, cat);
            return;
        }
        if ui.was_clicked(newcat_eid(base, cat)) {
            mp.new_category = cat;
            if mp.adding_new && !ui.focus_visible {
                ui.set_focus(new_ed_eid(base), false);
            }
            return;
        }
        idx += 1;
    }
}

fn poll_row_clicks(
    mp: MemoryPanel&,
    ui: kui_ui::Ui&,
    base: u64,
    mems: const MemoryEntry[:],
) -> bool {
    var idx: i64 = 0;
    while idx < mems.len {
        let mid = mems[idx].id;

        if ui.was_clicked(cancel_ed_eid(base, mid)) {
            mp.has_editing_id = false;
            mp.editing_buf.resize(0);
            mp.has_row_editor_seeded = false;
            mp.row_editor_seeded.resize(0);
            ui.set_focus(base, false);
            return true;
        }
        if ui.was_clicked(save_ed_eid(base, mid)) {
            let val_copy = mp.row_editor.value;
            let _ = save_edit(mp, mid, val_copy);
            ui.set_focus(base, false);
            return true;
        }
        if ui.was_clicked(act_ed_eid(base, mid)) || ui.was_clicked(exp_ed_eid(base, mid)) {
            mp.has_editing_id = true;
            mp.editing_buf = mid;
            mp.has_expanded_id = false;
            mp.expanded_buf.resize(0);
            mp.has_row_editor_seeded = false;
            mp.row_editor_seeded.resize(0);
            ensure_row_editor_seeded(mp, ui, base);
            return true;
        }
        if ui.was_clicked(act_pa_eid(base, mid)) {
            let _, _ = toggle_pause(mp, mid);
            return true;
        }
        if ui.was_clicked(act_fg_eid(base, mid)) {
            let _ = forget(mp, mid);
            return true;
        }
        if ui.was_clicked(mrow_hit_eid(base, mid)) {
            if mp.has_expanded_id && bytes_eq(mp.expanded_buf, mid) {
                mp.has_expanded_id = false;
                mp.expanded_buf.resize(0);
            } else {
                mp.has_expanded_id = true;
                mp.expanded_buf = mid;
            }
            return true;
        }
        idx += 1;
    }
    false
}

fn update_interactions(
    mp: MemoryPanel&,
    ui: kui_ui::Ui&,
    base: u64,
    rm: bool,
) {
    sync_editor_ids(mp, base);

    // 1. Handle Empty CTA ("Load sample memories")
    if mp.empty {
        if ui.was_clicked(restore_mp_eid(base)) {
            mp.empty = false;
            mp.items = default_memories();
            push_event(mp, MemoryPanelEvent.Changed { count: mp.items.len, paused_count: paused_count(mp) });
        }
        return;
    }
    if mp.loading { return; }

    let extra_enter = check_enter_key_pressed(ui);
    let esc_pressed = check_escape_key_pressed(ui);

    // 2. Real Inline Search `kui::Editor` input
    if mp.searching && ui.is_focused(search_ed_eid(base)) {
        let s_ev = kui::edit_input(mp.search_editor, ui, false, false);
        if s_ev == kui::EditEvent.Changed {
            mp.search_buf = mp.search_editor.value;
        } else if s_ev == kui::EditEvent.Cancelled {
            mp.searching = false;
            mp.search_buf.resize(0);
            kui::set_text(mp.search_editor, "");
            ui.set_focus(base, false);
            return;
        }
    }

    // 3. Real Inline Row Edit `kui::Editor` input
    if mp.has_editing_id && ui.is_focused(row_ed_eid(base)) {
        let r_ev = kui::edit_input(mp.row_editor, ui, false, true);
        if r_ev == kui::EditEvent.Submitted || extra_enter {
            let id_copy = mp.editing_buf;
            let val_copy = mp.row_editor.value;
            let _ = save_edit(mp, id_copy, val_copy);
            ui.set_focus(base, false);
            return;
        }
        if r_ev == kui::EditEvent.Cancelled {
            mp.has_editing_id = false;
            mp.editing_buf.resize(0);
            mp.has_row_editor_seeded = false;
            mp.row_editor_seeded.resize(0);
            ui.set_focus(base, false);
            return;
        }
    }

    // 4. Real "+ New memory" Composer `kui::Editor` input
    if mp.adding_new && ui.is_focused(new_ed_eid(base)) {
        let n_ev = kui::edit_input(mp.new_editor, ui, false, true);
        if n_ev == kui::EditEvent.Submitted || extra_enter {
            let val_copy = mp.new_editor.value;
            let cat_copy = mp.new_category;
            let ok, _ = add_memory_with_motion(mp, val_copy, cat_copy, rm);
            if ok {
                kui::set_text(mp.new_editor, "");
                ui.set_focus(base, false);
            }
            return;
        }
        if n_ev == kui::EditEvent.Cancelled {
            mp.adding_new = false;
            ui.set_focus(base, false);
            return;
        }
    }

    // 5. Fallback Escape when panel itself has focus
    if esc_pressed && ui.is_focused(base) {
        if mp.has_editing_id {
            mp.has_editing_id = false;
            mp.editing_buf.resize(0);
            mp.has_row_editor_seeded = false;
            mp.row_editor_seeded.resize(0);
            return;
        }
        if mp.adding_new {
            mp.adding_new = false;
            return;
        }
        if mp.searching {
            mp.searching = false;
            mp.search_buf.resize(0);
            kui::set_text(mp.search_editor, "");
            return;
        }
    }

    // 6. Search toggle & close buttons
    if ui.was_clicked(open_search_eid(base)) {
        mp.searching = !mp.searching;
        if mp.searching {
            ui.set_focus(search_ed_eid(base), false);
        } else {
            mp.search_buf.resize(0);
            kui::set_text(mp.search_editor, "");
            ui.set_focus(base, false);
        }
        return;
    }
    if ui.was_clicked(close_search_eid(base)) {
        mp.searching = false;
        mp.search_buf.resize(0);
        kui::set_text(mp.search_editor, "");
        ui.set_focus(base, false);
        return;
    }

    // 7. Category chips & composer category picker clicks
    let cats = effective_categories(mp);
    poll_category_clicks(mp, ui, base, cats);

    // 8. "+ New memory" trigger / Save / Cancel buttons
    if ui.was_clicked(add_mem_btn_eid(base)) {
        mp.adding_new = true;
        ui.set_focus(new_ed_eid(base), false);
        return;
    }
    if ui.was_clicked(cancel_new_eid(base)) {
        mp.adding_new = false;
        ui.set_focus(base, false);
        return;
    }
    if ui.was_clicked(save_new_eid(base)) {
        let val_copy = mp.new_editor.value;
        let cat_copy = mp.new_category;
        let ok, _ = add_memory_with_motion(mp, val_copy, cat_copy, rm);
        if ok {
            kui::set_text(mp.new_editor, "");
            ui.set_focus(base, false);
        }
        return;
    }

    // 9. Undo button (only while still active / not expired)
    if ui.was_clicked(undo_btn_eid(base)) && mp.has_forgotten {
        let age = (kui_ui::now_secs() - mp.forgotten.forgotten_at) as f32;
        if age < mp.undo_secs {
            let _ = undo_forget_with_motion(mp, rm);
            return;
        }
    }

    // 10. Per-row clicks (edit / pause / forget / expand / inline save / cancel)
    let mem_snapshot = mp.items;
    let _ = poll_row_clicks(mp, ui, base, mem_snapshot);
}

// --- Section Renderers (1:1 with memory_panel.rs L682-1922) ---

fn render_loading(mp: const MemoryPanel&, ui: kui_ui::Ui&, base: u64, p: kui::ProPalette, rm: bool) -> kui_ui::El {
    let phase = ((kui_ui::now_secs() - mp.boot_at) as f32) * 0.9;
    if !rm {
        ui.request_animation_frame();
    }
    let inner_cap = max(120.0, mp.measured_width - 32.0);
    let card = kui_ui::div(ui)
        .id_u64(card_frame_eid(base))
        .w_full()
        .max_w(400.0)
        .min_w_0()
        .p(16.0)
        .rounded(10.0)
        .bg(p.card)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(12.0)
        .child(kui::pro_skeleton_bar_shimmer(ui, min(140.0, inner_cap), 20.0, 6.0, phase))
        .child(kui::pro_skeleton_bar_shimmer(ui, min(320.0, inner_cap), 28.0, 6.0, phase + 0.1))
        .child(kui::pro_skeleton_bar_shimmer(ui, min(360.0, inner_cap), 52.0, 8.0, phase + 0.2))
        .child(kui::pro_skeleton_bar_shimmer(ui, min(360.0, inner_cap), 52.0, 8.0, phase + 0.3))
        .child(kui::pro_skeleton_bar_shimmer(ui, min(360.0, inner_cap), 52.0, 8.0, phase + 0.4));

    kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(localize_text(ui, mp.title_buf))
        .busy(true)
        .w_full()
        .flex_row()
        .justify_center()
        .child(card)
}

fn render_empty(mp: const MemoryPanel&, ui: kui_ui::Ui&, base: u64, p: kui::ProPalette) -> kui_ui::El {
    let cta_btn = mp_btn(
        ui,
        restore_mp_eid(base),
        kui::tr(ui, "Load sample memories", "加载示例记忆"),
        false,
        kui::ProIcon.Memory,
        kui::ProBtnStyle.Secondary,
        true,
        p,
    );
    let empty_inner = kui_ui::div(ui)
        .id_u64(empty_eid(base))
        .w_full()
        .py_pad(48.0)
        .px_pad(24.0)
        .flex_col()
        .items_center()
        .justify_center()
        .gap(10.0)
        .child(
            kui_ui::div(ui)
                .size(40.0)
                .rounded(10.0)
                .bg(p.chip)
                .border_1()
                .border_color(p.line)
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui::pro_icon(ui, kui::ProIcon.Memory, 18.0, p.muted))
        )
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "No saved memories", "暂无已保存记忆"))
                .text_size(14.0)
                .font_medium()
                .text_color(p.ink)
                .text_center()
        )
        .child(
            kui_ui::div(ui)
                .w_full()
                .max_w(320.0)
                .child(
                    kui_ui::text_el(
                        ui,
                        kui::tr(
                            ui,
                            "Add preferences, project notes, or work context for the assistant to keep.",
                            "添加你的偏好、工作角色或项目背景以便助手在后续对话中记住。",
                        ),
                    )
                    .text_size(13.0)
                    .line_height(19.0)
                    .text_color(p.muted)
                    .text_center()
                )
        )
        .child(kui_ui::div(ui).pt(4.0).child(cta_btn));

    let card = kui_ui::div(ui)
        .id_u64(card_frame_eid(base))
        .w_full()
        .max_w(400.0)
        .min_w_0()
        .rounded(10.0)
        .bg(p.card)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .child(empty_inner);

    kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(localize_text(ui, mp.title_buf))
        .w_full()
        .flex_row()
        .justify_center()
        .child(card)
}

fn render_category_strip(
    mp: const MemoryPanel&,
    ui: kui_ui::Ui&,
    base: u64,
    cats: const u8[..48][:],
    mems: const MemoryEntry[:],
    show_chip_counts: bool,
    card_bg: kgpui::Hsla,
    wash_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    let all_sel = !mp.has_selected_cat;
    let total_count = mems.len;
    let strip_id = cat_strip_eid(base);
    let sel_chip_eid = if all_sel { chip_all_eid(base) } else { chip_cat_eid(base, mp.selected_cat) };

    var strip = kui_ui::div(ui)
        .id_u64(strip_id)
        .role(kgpui::Role.Group)
        .aria_label(kui::tr(ui, "Memory categories", "记忆分类"))
        .relative()
        .flex_1()
        .min_w_0()
        .p(3.0)
        .rounded(8.0)
        .bg(wash_bg)
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(2.0)
        .child(kui::pro_pill_indicator(ui, strip_id, sel_chip_eid, 6.0, card_bg, p.line, true));

    // "All" chip
    let all_lbl = kui::tr(ui, "All", "全部");
    var all_chip = kui_ui::div(ui)
        .id_u64(chip_all_eid(base))
        .role(kgpui::Role.RadioButton)
        .aria_label(all_lbl)
        .selected(all_sel)
        .tab_index(if all_sel { 0 } else { -1 })
        .relative()
        .h(26.0)
        .px_pad(9.0)
        .rounded(6.0)
        .focus_ring(p.focus)
        .cursor_pointer()
        .flex_none()
        .flex_row()
        .items_center()
        .gap(5.0)
        .child(
            kui_ui::text_el(ui, all_lbl)
                .text_size(12.5)
                .font_medium()
                .text_color(if all_sel { p.strong } else { p.text })
                .whitespace_nowrap()
        );
    if !all_sel {
        all_chip = all_chip.hover_bg(wash_bg);
    }
    if show_chip_counts {
        all_chip = all_chip.child(render_rolling_int(
            ui,
            chip_cnt_all_eid(base),
            total_count,
            11.5,
            if all_sel { p.text } else { p.muted },
            false,
        ));
    }
    strip = strip.child(all_chip);

    // Category chips
    var ci: i64 = 0;
    while ci < cats.len {
        let cat = cats[ci];
        let cnt = count_in_category(mems, cat);
        let is_sel = mp.has_selected_cat && bytes_eq(mp.selected_cat, cat);
        if cnt > 0 || is_sel {
            let cat_lbl = localize_cat(ui, cat);
            var chip = kui_ui::div(ui)
                .id_u64(chip_cat_eid(base, cat))
                .role(kgpui::Role.RadioButton)
                .aria_label(cat_lbl)
                .selected(is_sel)
                .tab_index(if is_sel { 0 } else { -1 })
                .relative()
                .h(26.0)
                .px_pad(9.0)
                .rounded(6.0)
                .focus_ring(p.focus)
                .cursor_pointer()
                .flex_none()
                .flex_row()
                .items_center()
                .gap(5.0)
                .child(
                    kui_ui::text_el(ui, cat_lbl)
                        .text_size(12.5)
                        .font_medium()
                        .text_color(if is_sel { p.strong } else { p.text })
                        .whitespace_nowrap()
                );
            if !is_sel {
                chip = chip.hover_bg(wash_bg);
            }
            if show_chip_counts {
                chip = chip.child(render_rolling_int(
                    ui,
                    chip_cnt_cat_eid(base, cat),
                    cnt,
                    11.5,
                    if is_sel { p.text } else { p.muted },
                    false,
                ));
            }
            strip = strip.child(chip);
        }
        ci += 1;
    }

    strip
}

fn render_newcat_pills(
    mp: const MemoryPanel&,
    ui: kui_ui::Ui&,
    base: u64,
    cats: const u8[..48][:],
    card_bg: kgpui::Hsla,
    wash_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    let strip_id = newcat_strip_eid(base);
    var active_cat = mp.new_category;
    if !categories_contains(cats, active_cat) && cats.len > 0 {
        active_cat = cats[0];
    }
    let active_eid = newcat_eid(base, active_cat);

    var pills = kui_ui::div(ui)
        .id_u64(strip_id)
        .role(kgpui::Role.Group)
        .aria_label(kui::tr(ui, "New memory category", "新记忆分类"))
        .relative()
        .p(2.5)
        .rounded(7.5)
        .bg(wash_bg)
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(2.0)
        .child(kui::pro_pill_indicator(ui, strip_id, active_eid, 5.5, card_bg, p.line, true));

    var ci: i64 = 0;
    while ci < cats.len {
        let cat = cats[ci];
        let active = bytes_eq(active_cat, cat);
        let cat_lbl = localize_cat(ui, cat);
        var pill = kui_ui::div(ui)
            .id_u64(newcat_eid(base, cat))
            .role(kgpui::Role.RadioButton)
            .aria_label(cat_lbl)
            .selected(active)
            .tab_index(if active { 0 } else { -1 })
            .relative()
            .px_pad(8.0)
            .py_pad(3.5)
            .rounded(5.5)
            .focus_ring(p.focus)
            .cursor_pointer()
            .flex_none()
            .child(
                kui_ui::text_el(ui, cat_lbl)
                    .text_size(12.0)
                    .font_medium()
                    .text_color(if active { p.ink } else { p.text })
                    .whitespace_nowrap()
            );
        if !active {
            pill = pill.hover_bg(wash_bg);
        }
        pills = pills.child(pill);
        ci += 1;
    }

    pills
}

fn memory_matches_query(ui: const kui_ui::Ui&, item: const MemoryEntry&, q_trim: const u8[:]) -> bool {
    if q_trim.len == 0 { return true; }
    if str_contains_ci(item.text, q_trim) { return true; }
    if str_contains_ci(item.source, q_trim) { return true; }
    let loc_txt = localize_text(ui, item.text);
    if str_contains_ci(loc_txt, q_trim) { return true; }
    let loc_src = localize_text(ui, item.source);
    if str_contains_ci(loc_src, q_trim) { return true; }
    false
}

fn render_memory_row(
    mp: MemoryPanel&,
    ui: kui_ui::Ui&,
    base: u64,
    item: const MemoryEntry&,
    is_archiving: bool,
    card_bg: kgpui::Hsla,
    wash_bg: kgpui::Hsla,
    fill_bg: kgpui::Hsla,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let mid = item.id;
    let enabled_now = mp.enabled;
    let is_editing = !is_archiving && mp.has_editing_id && bytes_eq(mp.editing_buf, mid);
    let is_expanded = !is_archiving && !is_editing && mp.has_expanded_id && bytes_eq(mp.expanded_buf, mid);

    let enter_t, enter_open, enter_active = entering_sample(mp, mid, rm);
    if enter_active && !rm {
        ui.request_animation_frame();
    }
    let life_open = !is_archiving && enter_open;
    let life_amt = kui::pro_phase(ui, mrow_life_phase_eid(base, mid), life_open, 0.24, 0.24);

    let row_inner: kui_ui::El = if is_editing {
        ensure_row_editor_seeded(mp, ui, base);
        let edit_ph = kui::tr(ui, "Edit memory…", "编辑记忆内容…");
        let cancel_btn = mp_btn(
            ui,
            cancel_ed_eid(base, mid),
            kui::tr(ui, "Cancel", "取消"),
            false,
            kui::ProIcon.Close,
            kui::ProBtnStyle.Ghost,
            true,
            p,
        );
        let save_btn = mp_btn(
            ui,
            save_ed_eid(base, mid),
            kui::tr(ui, "Save", "保存"),
            true,
            kui::ProIcon.Check,
            kui::ProBtnStyle.Primary,
            true,
            p,
        );
        let ed_focused = ui.is_focused(row_ed_eid(base));
        let ed_box = kui_ui::div(ui)
            .w_full()
            .px_pad(10.0)
            .py_pad(8.0)
            .rounded(8.0)
            .bg(wash_bg)
            .border_1()
            .border_color(if ui.is_focus_visible(row_ed_eid(base)) { p.focus } else { p.line_strong })
            .flex_col()
            .gap(8.0)
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .h(42.0)
                    .px_pad(8.0)
                    .rounded(6.0)
                    .bg(card_bg)
                    .border_1()
                    .border_color(p.line)
                    .flex_row()
                    .items_center()
                    .child(kui::input_line(
                        ui,
                        mp.row_editor,
                        edit_ph,
                        13.0,
                        24.0,
                        p.ink,
                        p.muted,
                        p.accent_soft,
                    ))
            )
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .flex_row()
                    .items_center()
                    .justify_end()
                    .gap(6.0)
                    .child(cancel_btn)
                    .child(save_btn)
            );
        let ed_amt = kui::pro_phase(ui, mrow_edit_phase_eid(base, mid), true, 0.24, 0.20);
        kui::pro_fold(ui, mrow_edit_fold_eid(base, mid), ed_amt, 92.0, ed_box)
    } else {
        let row_eid = mrow_eid(base, mid);
        let hit_eid = mrow_hit_eid(base, mid);
        let ed_eid = act_ed_eid(base, mid);
        let pa_eid = act_pa_eid(base, mid);
        let fg_eid = act_fg_eid(base, mid);
        let exp_edit_eid = exp_ed_eid(base, mid);

        let is_hovered = !is_archiving && (
            ui.is_hovered(row_eid)
                || ui.is_hovered(hit_eid)
                || ui.is_hovered(ed_eid)
                || ui.is_hovered(pa_eid)
                || ui.is_hovered(fg_eid)
                || ui.is_hovered(exp_edit_eid)
        );
        if is_hovered {
            mp.has_hovered_row = true;
            mp.hovered_row = mid;
        }
        let any_act_focused = ui.is_focused(ed_eid) || ui.is_focused(pa_eid) || ui.is_focused(fg_eid);
        let show_acts = !is_archiving && (is_hovered || is_expanded || any_act_focused);
        let act_op = kui_ui::clamp01(kui::pro_spring_f32(
            ui,
            mact_op_eid(base, mid),
            if show_acts { 1.0 } else { 0.0 },
            0.16,
        ));

        let disp_txt = localize_text(ui, item.text);
        let src_txt = localize_text(ui, item.source);
        let date_txt = localize_text(ui, item.date);
        let cat_disp = localize_cat(ui, item.category);

        // Action overlay buttons (`right(8) top(28)`, spring fade `0.16s`, sibling to `tactile_row`)
        let ed_aria = str(kui::tr(ui, "Edit", "编辑"), " “", disp_txt, "”");
        let pa_verb = if item.paused { kui::tr(ui, "Resume", "恢复") } else { kui::tr(ui, "Pause", "暂停") };
        let pa_aria = str(pa_verb, " “", disp_txt, "”");
        let fg_aria = str(kui::tr(ui, "Forget", "遗忘"), " “", disp_txt, "”");
        let fg_hov = ui.is_hovered(fg_eid);
        let trash_col = if is_hovered || is_expanded || fg_hov {
            p.red.opacity(0.85)
        } else {
            p.muted
        };

        let actions = kui_ui::div(ui)
            .absolute()
            .right(8.0)
            .top(28.0)
            .opacity(act_op)
            .flex_row()
            .items_center()
            .gap(2.0)
            .child(
                kui_ui::div(ui)
                    .id_u64(ed_eid)
                    .role(kgpui::Role.Button)
                    .aria_label(ed_aria)
                    .tab_index(0)
                    .size(26.0)
                    .rounded(6.0)
                    .hover_bg(fill_bg)
                    .focus_ring(p.focus)
                    .cursor_pointer()
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(kui::pro_svg(ui, EDIT_PENCIL_SVG, 13.5, 24.0, p.muted))
            )
            .child(
                kui_ui::div(ui)
                    .id_u64(pa_eid)
                    .role(kgpui::Role.Button)
                    .aria_label(pa_aria)
                    .tab_index(0)
                    .size(26.0)
                    .rounded(6.0)
                    .hover_bg(fill_bg)
                    .focus_ring(p.focus)
                    .cursor_pointer()
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(kui::pro_icon(
                        ui,
                        if item.paused { kui::ProIcon.Play } else { kui::ProIcon.Pause },
                        13.5,
                        if item.paused { p.ink } else { p.muted },
                    ))
            )
            .child(
                kui_ui::div(ui)
                    .id_u64(fg_eid)
                    .role(kgpui::Role.Button)
                    .aria_label(fg_aria)
                    .tab_index(0)
                    .size(26.0)
                    .rounded(6.0)
                    .hover_bg(p.red_soft)
                    .focus_ring(p.focus)
                    .cursor_pointer()
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(kui::pro_icon(ui, kui::ProIcon.Trash, 13.5, trash_col))
            );

        // Row main face (`pro_tactile`)
        var meta_row = kui_ui::div(ui)
            .w_full()
            .min_h(22.0)
            .pr(82.0)
            .flex_row()
            .flex_wrap()
            .items_center()
            .gap(6.0)
            .child(kui_ui::text_el(ui, src_txt).text_size(12.0).text_color(p.muted).whitespace_nowrap())
            .child(kui_ui::text_el(ui, "·").text_size(12.0).text_color(p.faint))
            .child(kui_ui::text_el(ui, date_txt).text_size(12.0).text_color(p.muted).whitespace_nowrap());

        if item.paused {
            meta_row = meta_row.child(
                kui_ui::div(ui)
                    .h(18.0)
                    .px_pad(6.0)
                    .rounded(5.0)
                    .bg(p.amber_soft)
                    .flex_none()
                    .flex_row()
                    .items_center()
                    .child(
                        kui_ui::text_el(ui, kui::tr(ui, "Paused", "已暂停"))
                            .text_size(11.0)
                            .font_medium()
                            .text_color(p.amber_ink)
                            .whitespace_nowrap()
                    )
            );
        }

        let row_hov = kui::pro_snappy(ui, eid_key(hit_eid, "hov"), is_hovered);
        let row_bg = kui::pro_mix_color(
            kgpui::transparent_black(),
            wash_bg,
            max(row_hov, if is_expanded { 1.0 } else { 0.0 }),
        );
        let row_bdr = if is_expanded { p.line } else { kgpui::transparent_black() };

        let tactile_row = kui_ui::div(ui)
            .id_u64(hit_eid)
            .role(kgpui::Role.Button)
            .aria_label(disp_txt)
            .expanded(is_expanded)
            .tab_index(0)
            .w_full()
            .px_pad(10.0)
            .pt(8.0)
            .pb(7.0)
            .rounded(8.0)
            .bg(row_bg)
            .border_1()
            .border_color(row_bdr)
            .focus_ring(p.focus)
            .cursor_pointer()
            .flex_col()
            .gap(2.0)
            .child(
                kui_ui::text_el(ui, disp_txt)
                    .text_size(13.0)
                    .line_height(20.0)
                    .text_color(if item.paused { p.muted } else { p.ink })
            )
            .child(meta_row);

        var row_wrap = kui_ui::div(ui)
            .id_u64(row_eid)
            .relative()
            .w_full()
            .rounded(8.0)
            .flex_col()
            .child(tactile_row)
            .child(actions);

        // Expanded row drawer (`pro_fold`, `pro_check_draw`, `pro_swap_label`, `"Edit text"` button)
        let exp_amt = kui::pro_phase(ui, mrow_exp_phase_eid(base, mid), is_expanded, 0.24, 0.20);
        if is_expanded || exp_amt > 0.002 {
            let status_word = if item.paused {
                kui::tr(ui, "Excluded from prompt", "当前对话已暂停注入")
            } else {
                kui::tr(ui, "Active in system prompt", "已在系统上下文生效")
            };
            let chk_el = kui::pro_check_draw(
                ui,
                mchk_eid(base, mid),
                !item.paused && enabled_now,
                13.5,
                false,
                p.green,
            );
            let status_lbl = kui::pro_swap_label(
                ui,
                mst_lbl_eid(base, mid),
                status_word,
                11.5,
                if item.paused { p.amber_ink } else { p.text },
                true,
            );
            let edit_inline_btn = mp_btn(
                ui,
                exp_edit_eid,
                kui::tr(ui, "Edit text", "编辑内容"),
                false,
                kui::ProIcon.Note,
                kui::ProBtnStyle.Secondary,
                true,
                p,
            );
            let exp_box = kui_ui::div(ui)
                .w_full()
                .px_pad(10.0)
                .flex_col()
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .pt(6.0)
                        .pb(8.0)
                        .border_t_1()
                        .border_color(p.line)
                        .flex_row()
                        .flex_wrap()
                        .items_center()
                        .justify_between()
                        .gap(8.0)
                        .child(
                            kui_ui::div(ui)
                                .flex_row()
                                .flex_wrap()
                                .items_center()
                                .gap(6.0)
                                .child(chk_el)
                                .child(status_lbl)
                                .child(
                                    kui_ui::div(ui)
                                        .px_pad(6.0)
                                        .py_pad(1.5)
                                        .rounded(4.0)
                                        .bg(p.chip)
                                        .flex_none()
                                        .child(
                                            kui_ui::text_el(ui, cat_disp)
                                                .text_size(11.0)
                                                .text_color(p.muted)
                                                .whitespace_nowrap()
                                        )
                                )
                        )
                        .child(edit_inline_btn)
                );
            row_wrap = row_wrap.child(kui::pro_fold(ui, mrow_exp_eid(base, mid), exp_amt, 40.0, exp_box));
        }
        row_wrap
    };

    let life_body = kui_ui::div(ui)
        .relative()
        .top(-5.0 * (1.0 - enter_t))
        .w_full()
        .flex_col()
        .child(row_inner);

    kui::pro_fold(ui, mrow_life_eid(base, mid), life_amt, 58.0, life_body)
}

fn render_group_rows(
    mp: MemoryPanel&,
    ui: kui_ui::Ui&,
    base: u64,
    cat: const u8[:],
    mems: const MemoryEntry[:],
    q_trim: const u8[:],
    has_archiving: bool,
    arch_entry: const MemoryEntry&,
    card_bg: kgpui::Hsla,
    wash_bg: kgpui::Hsla,
    fill_bg: kgpui::Hsla,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El, i64, bool {
    var col = kui_ui::div(ui).w_full().flex_col();
    var live_len: i64 = 0;
    var has_any = false;
    var arch_already = false;

    // Count & collect matching live rows for this category
    var idx: i64 = 0;
    while idx < mems.len {
        if bytes_eq(mems[idx].category, cat) && memory_matches_query(ui, mems[idx], q_trim) {
            live_len += 1;
            has_any = true;
            if has_archiving && bytes_eq(mems[idx].id, arch_entry.id) {
                arch_already = true;
            }
        }
        idx += 1;
    }
    let show_ghost = has_archiving && bytes_eq(arch_entry.category, cat) && !arch_already;
    if show_ghost {
        has_any = true;
    }
    if !has_any {
        return col, 0, false;
    }

    let heading = to_ascii_upper_buf(localize_cat(ui, cat));
    col = col.child(
        kui_ui::div(ui)
            .w_full()
            .px_pad(10.0)
            .pt(12.0)
            .pb(4.0)
            .child(
                kui_ui::text_el(ui, heading)
                    .text_size(10.0)
                    .line_height(16.0)
                    .font_medium()
                    .text_color(p.muted)
            )
    );

    var ri: i64 = 0;
    while ri < mems.len {
        if bytes_eq(mems[ri].category, cat) && memory_matches_query(ui, mems[ri], q_trim) {
            let row_el = render_memory_row(mp, ui, base, mems[ri], false, card_bg, wash_bg, fill_bg, p, rm);
            col = col.child(row_el);
        }
        ri += 1;
    }

    if show_ghost {
        let ghost_el = render_memory_row(mp, ui, base, arch_entry, true, card_bg, wash_bg, fill_bg, p, rm);
        col = col.child(ghost_el);
    }

    return col, live_len, true;
}

fn render_memory_list(
    mp: MemoryPanel&,
    ui: kui_ui::Ui&,
    base: u64,
    cats: const u8[..48][:],
    mems: const MemoryEntry[:],
    has_archiving: bool,
    arch_entry: const MemoryEntry&,
    card_bg: kgpui::Hsla,
    wash_bg: kgpui::Hsla,
    fill_bg: kgpui::Hsla,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let q_trim = trim_ws(mp.search_buf);
    var list_col = kui_ui::div(ui)
        .id_u64(mem_scroll_eid(base))
        .w_full()
        .max_h(mp.max_height)
        .overflow_y_scroll()
        .px_pad(6.0)
        .pt(2.0)
        .pb(6.0)
        .opacity(if mp.enabled { 1.0 } else { 0.50 })
        .flex_col();

    var visible_total: i64 = 0;
    var ci: i64 = 0;
    while ci < cats.len {
        let cat = cats[ci];
        if !mp.has_selected_cat || bytes_eq(mp.selected_cat, cat) {
            let grp_el, grp_live, grp_has = render_group_rows(
                mp,
                ui,
                base,
                cat,
                mems,
                q_trim,
                has_archiving,
                arch_entry,
                card_bg,
                wash_bg,
                fill_bg,
                p,
                rm,
            );
            if grp_has {
                list_col = list_col.child(grp_el);
            }
            visible_total += grp_live;
        }
        ci += 1;
    }

    if visible_total == 0 {
        list_col = list_col.child(
            kui_ui::div(ui)
                .w_full()
                .py_pad(24.0)
                .px_pad(12.0)
                .flex_row()
                .justify_center()
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "No memories here", "当前分类下暂无记忆"))
                        .text_size(13.0)
                        .text_color(p.muted)
                        .text_center()
                )
        );
    }

    list_col
}

fn render_composer(
    mp: const MemoryPanel&,
    ui: kui_ui::Ui&,
    base: u64,
    cats: const u8[..48][:],
    card_bg: kgpui::Hsla,
    wash_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    let adding_now = mp.adding_new;
    var bottom_composer = kui_ui::div(ui).w_full().flex_col();

    // Fold 1: Real inline "+ New memory" composer (`kui::Editor` + sliding category pills)
    let comp_amt = kui::pro_phase(ui, new_mem_phase_eid(base), adding_now, 0.24, 0.20);
    if adding_now || comp_amt > 0.002 {
        let new_ph = kui::tr(ui, "What should the assistant remember?", "希望助手记住什么偏好或背景？");
        let cat_pills = render_newcat_pills(mp, ui, base, cats, card_bg, wash_bg, p);
        let cancel_new_btn = mp_btn(
            ui,
            cancel_new_eid(base),
            kui::tr(ui, "Cancel", "取消"),
            false,
            kui::ProIcon.Close,
            kui::ProBtnStyle.Ghost,
            true,
            p,
        );
        let save_new_btn = mp_btn(
            ui,
            save_new_eid(base),
            kui::tr(ui, "Save", "保存"),
            true,
            kui::ProIcon.Check,
            kui::ProBtnStyle.Primary,
            true,
            p,
        );
        let new_focused = ui.is_focused(new_ed_eid(base));
        let comp_inner = kui_ui::div(ui)
            .w_full()
            .p(10.0)
            .border_t_1()
            .border_color(p.line)
            .flex_col()
            .gap(10.0)
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .h(54.0)
                    .px_pad(8.0)
                    .py_pad(6.0)
                    .rounded(7.0)
                    .bg(wash_bg)
                    .border_1()
                    .border_color(if ui.is_focus_visible(new_ed_eid(base)) { p.focus } else { p.line_strong })
                    .flex_row()
                    .items_center()
                    .child(kui::input_line(
                        ui,
                        mp.new_editor,
                        new_ph,
                        13.0,
                        24.0,
                        p.ink,
                        p.muted,
                        p.accent_soft,
                    ))
            )
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .flex_row()
                    .flex_wrap()
                    .items_center()
                    .justify_between()
                    .gap(6.0)
                    .child(cat_pills)
                    .child(
                        kui_ui::div(ui)
                            .flex_none()
                            .flex_row()
                            .items_center()
                            .gap(4.0)
                            .child(cancel_new_btn)
                            .child(save_new_btn)
                    )
            );
        bottom_composer = bottom_composer.child(kui::pro_fold(
            ui,
            new_mem_fold_eid(base),
            comp_amt,
            116.0,
            comp_inner,
        ));
    }

    // Fold 2: "+ New memory" trigger button
    let trig_amt = kui::pro_phase(ui, add_trig_phase_eid(base), !adding_now, 0.24, 0.20);
    if !adding_now || trig_amt > 0.002 {
        let add_id = add_mem_btn_eid(base);
        let add_hov = kui::pro_snappy(ui, eid_key(add_id, "hov"), ui.is_hovered(add_id));
        let add_bg = kui::pro_mix_color(kgpui::transparent_black(), wash_bg, add_hov);
        let add_btn = kui_ui::div(ui)
            .id_u64(add_id)
            .role(kgpui::Role.Button)
            .aria_label(kui::tr(ui, "New memory", "新建记忆"))
            .tab_index(0)
            .w_full()
            .h(32.0)
            .px_pad(10.0)
            .rounded(6.5)
            .bg(add_bg)
            .focus_ring(p.focus)
            .cursor_pointer()
            .flex_row()
            .items_center()
            .gap(8.0)
            .child(kui::pro_icon(ui, kui::ProIcon.Plus, 14.0, p.muted))
            .child(
                kui_ui::text_el(ui, kui::tr(ui, "New memory", "新建记忆"))
                    .text_size(13.0)
                    .text_color(p.text)
                    .whitespace_nowrap()
            );
        let trig_inner = kui_ui::div(ui)
            .w_full()
            .p(6.0)
            .border_t_1()
            .border_color(p.line)
            .flex_col()
            .child(add_btn);
        bottom_composer = bottom_composer.child(kui::pro_fold(
            ui,
            add_trig_fold_eid(base),
            trig_amt,
            44.0,
            trig_inner,
        ));
    }

    bottom_composer
}

fn render_tray(
    mp: const MemoryPanel&,
    ui: kui_ui::Ui&,
    base: u64,
    undo_active: bool,
    total_count: i64,
    paused_cnt: i64,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let undo_amt = kui::pro_phase(ui, undo_tray_pres_eid(base), undo_active, 0.22, 0.18);
    if mp.has_forgotten && undo_active {
        let forgot_txt = localize_text(ui, mp.forgotten.entry.text);
        var quoted: u8[..264] = [];
        quoted.append("“");
        let n_clip = utf8_clip(forgot_txt, 256);
        if n_clip > 0 { quoted.append(forgot_txt[0..n_clip]); }
        quoted.append("”");

        let undo_btn = mp_btn(
            ui,
            undo_btn_eid(base),
            kui::tr(ui, "Undo", "撤销"),
            true,
            kui::ProIcon.Undo,
            kui::ProBtnStyle.Secondary,
            true,
            p,
        );
        let eff_op = if rm { 1.0 } else { undo_amt };

        return kui_ui::div(ui)
            .id_u64(undo_tray_eid(base))
            .role(kgpui::Role.Status)
            .w_full()
            .min_h(44.0)
            .pl(16.0)
            .pr(8.0)
            .py_pad(6.0)
            .border_t_1()
            .border_color(p.line)
            .opacity(eff_op)
            .flex_row()
            .items_center()
            .justify_between()
            .gap(8.0)
            .child(
                kui_ui::div(ui)
                    .flex_1()
                    .min_w_0()
                    .flex_row()
                    .items_center()
                    .gap(4.0)
                    .child(
                        kui_ui::text_el(ui, kui::tr(ui, "Forgot", "已遗忘"))
                            .text_size(12.0)
                            .text_color(p.muted)
                            .whitespace_nowrap()
                            .flex_none()
                    )
                    .child(
                        kui_ui::text_el(ui, quoted)
                            .flex_1()
                            .min_w_0()
                            .text_size(12.0)
                            .font_medium()
                            .text_color(p.ink)
                            .truncate()
                    )
            )
            .child(undo_btn);
    }

    var suffix: u8[..64] = [];
    if is_chinese_ui(ui) {
        if paused_cnt > 0 {
            format(suffix, " 条记忆 · ", paused_cnt, " 条已暂停");
        } else {
            suffix.append(" 条记忆");
        }
    } else {
        let word: const u8[:] = if total_count == 1 { " memory" } else { " memories" };
        if paused_cnt > 0 {
            format(suffix, word, " · ", paused_cnt, " paused");
        } else {
            suffix.append(word);
        }
    }

    kui_ui::div(ui)
        .id_u64(status_tray_eid(base))
        .role(kgpui::Role.Status)
        .w_full()
        .min_h(44.0)
        .px_pad(16.0)
        .py_pad(6.0)
        .border_t_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .child(render_rolling_int(ui, tray_cnt_eid(base), total_count, 12.0, p.ink, true))
                .child(
                    kui_ui::text_el(ui, suffix)
                        .text_size(12.0)
                        .text_color(p.muted)
                        .whitespace_nowrap()
                )
        )
}

// --- Primary `render` Entry Point (1:1 with MemoryPanel::render in memory_panel.rs) ---

fn render(mp: MemoryPanel&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = ui.reduced_motion || kui::disabled_motion();
    let base = panel_base_eid(mp.id_buf);

    // Measure card width for responsive breakpoints (`show_chip_counts >= 340`, `show_switch_label >= 316`)
    let measured = ui.bounds_of(card_frame_eid(base)).size.width;
    if measured > 1.0 {
        mp.measured_width = measured;
    } else if ui.viewport_w > 1.0 {
        mp.measured_width = min(400.0, ui.viewport_w);
    }

    // 1. Handle user interactions, clicks, and all three real `kui::Editor` widgets
    update_interactions(mp, ui, base, rm);

    // 2. Loading & Empty short-circuit states
    if mp.loading {
        return render_loading(mp, ui, base, p, rm);
    }
    if mp.empty {
        return render_empty(mp, ui, base, p);
    }

    // 3. Scoped master `pro_switch` (runs before sections so toggle takes effect on frame 0!)
    let sw_id_buf = master_sw_id(base);
    var sw_checked = mp.enabled;
    let sw_raw, sw_toggled = kui::pro_switch(ui, sw_id_buf, sw_checked, "");
    let master_sw_el = sw_raw.aria_label(kui::tr(ui, "Use memory", "启用记忆"));
    if sw_toggled {
        set_enabled(mp, sw_checked);
    }

    // 4. Expire timed Undo banner once `undo_secs` elapses (default 5.5s)
    var undo_active = false;
    var has_archiving = false;
    var arch_entry = MemoryEntry {};
    if mp.has_forgotten {
        let f_age = (kui_ui::now_secs() - mp.forgotten.forgotten_at) as f32;
        if f_age < mp.undo_secs {
            if !rm {
                ui.request_animation_frame();
            }
            undo_active = true;
            if !rm && f_age >= 0.0 && f_age < 0.28 {
                has_archiving = true;
                arch_entry = mp.forgotten.entry;
            }
        } else {
            mp.has_forgotten = false;
            mp.forgotten = ForgottenRecord {};
        }
    }

    let panel_w = mp.measured_width;
    let show_chip_counts = panel_w >= 340.0;
    let show_switch_label = panel_w >= 316.0;

    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1e) } else { kui_ui::rgb(0xffffff) };
    let wash_bg = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.04) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.03) };
    let fill_bg = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.08) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.06) };

    let total_count = mp.items.len;
    let paused_cnt = paused_count(mp);
    let enabled_now = mp.enabled;

    // Reset live hovered-row marker for this frame before rows report hover
    mp.has_hovered_row = false;
    mp.hovered_row.resize(0);

    // 5. Header bar: Title + rolling count + Use memory switch
    var sw_grp = kui_ui::div(ui)
        .flex_none()
        .flex_row()
        .items_center()
        .gap(8.0);
    if show_switch_label {
        sw_grp = sw_grp.child(
            kui_ui::text_el(ui, kui::tr(ui, "Use memory", "启用记忆"))
                .text_size(13.0)
                .text_color(p.text)
                .whitespace_nowrap()
        );
    }
    sw_grp = sw_grp.child(master_sw_el);

    let header = kui_ui::div(ui)
        .w_full()
        .px_pad(16.0)
        .pt(14.0)
        .pb(2.0)
        .flex_row()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .flex_row()
                .items_center()
                .gap(8.0)
                .child(
                    kui_ui::text_el(ui, localize_text(ui, mp.title_buf))
                        .text_size(15.0)
                        .line_height(22.0)
                        .font_medium()
                        .text_color(p.strong)
                        .truncate()
                )
                .child(
                    kui_ui::div(ui)
                        .min_w(20.0)
                        .h(18.0)
                        .px_pad(5.0)
                        .rounded(5.0)
                        .bg(fill_bg)
                        .flex_none()
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .child(render_rolling_int(ui, head_cnt_eid(base), total_count, 11.0, p.text, true))
                )
        )
        .child(sw_grp);

    // 6. Disabled note folded cleanly under header (`pro_fold`)
    let off_amt = kui::pro_phase(ui, off_note_phase_eid(base), !enabled_now, 0.24, 0.20);
    let show_off_note = !enabled_now || off_amt > 0.002;
    let off_note_el = if show_off_note {
        let off_inner = kui_ui::div(ui)
            .w_full()
            .px_pad(16.0)
            .pt(10.0)
            .flex_col()
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .px_pad(10.0)
                    .py_pad(8.0)
                    .rounded(8.0)
                    .bg(wash_bg)
                    .flex_row()
                    .items_start()
                    .gap(8.0)
                    .child(
                        kui_ui::div(ui)
                            .pt(1.0)
                            .flex_none()
                            .child(kui::pro_svg(ui, INFO_CIRCLE_SVG, 15.0, 24.0, p.muted))
                    )
                    .child(
                        kui_ui::div(ui)
                            .flex_1()
                            .min_w_0()
                            .child(
                                kui_ui::text_el(
                                    ui,
                                    kui::tr(
                                        ui,
                                        "The assistant won't use or save memories in new chats. Nothing here is deleted.",
                                        "助手不会在新对话中使用或保存记忆，此处已保存的条目不会被删除。",
                                    ),
                                )
                                .text_size(12.0)
                                .line_height(16.0)
                                .text_color(p.text)
                            )
                    )
            );
        kui::pro_fold(ui, off_note_fold_eid(base), off_amt, 46.0, off_inner)
    } else {
        kui_ui::div(ui)
    };

    // 7. Category Filter Chips + Search toggle + Search `kui::Editor` (`pro_fold`)
    let cats = effective_categories(mp);
    let mem_copy = mp.items;
    let strip = render_category_strip(mp, ui, base, cats, mem_copy, show_chip_counts, card_bg, wash_bg, p);
    let open_search_btn = mp_icon_btn(
        ui,
        open_search_eid(base),
        kui::ProIcon.Search,
        kui::tr(ui, "Search memories", "搜索记忆"),
        28.0,
        mp.searching,
        p,
    );

    var filter_bar = kui_ui::div(ui)
        .w_full()
        .px_pad(14.0)
        .py_pad(10.0)
        .border_b_1()
        .border_color(p.line)
        .opacity(if enabled_now { 1.0 } else { 0.55 })
        .flex_col()
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .gap(8.0)
                .child(strip)
                .child(open_search_btn)
        );

    let search_amt = kui::pro_phase(ui, search_fold_phase_eid(base), mp.searching, 0.24, 0.20);
    if mp.searching || search_amt > 0.002 {
        let search_ph = kui::tr(ui, "Search memories…", "搜索记忆条目…");
        let close_btn = mp_icon_btn(
            ui,
            close_search_eid(base),
            kui::ProIcon.Close,
            kui::tr(ui, "Close search", "关闭搜索"),
            24.0,
            false,
            p,
        );
        let s_focused = ui.is_focused(search_ed_eid(base));
        let search_inner = kui_ui::div(ui)
            .w_full()
            .pt(8.0)
            .flex_col()
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .h(30.0)
                    .px_pad(8.0)
                    .rounded(6.0)
                    .bg(wash_bg)
                    .border_1()
                    .border_color(if ui.is_focus_visible(search_ed_eid(base)) { p.focus } else { p.line_strong })
                    .flex_row()
                    .items_center()
                    .gap(6.0)
                    .child(kui::pro_icon(ui, kui::ProIcon.Search, 14.0, p.muted))
                    .child(kui::input_line(
                        ui,
                        mp.search_editor,
                        search_ph,
                        13.0,
                        20.0,
                        p.ink,
                        p.muted,
                        p.accent_soft,
                    ))
                    .child(close_btn)
            );
        filter_bar = filter_bar.child(kui::pro_fold(
            ui,
            search_fold_eid(base),
            search_amt,
            40.0,
            search_inner,
        ));
    }

    // 8. Grouped Memory Rows
    let list_col = render_memory_list(
        mp,
        ui,
        base,
        cats,
        mem_copy,
        has_archiving,
        arch_entry,
        card_bg,
        wash_bg,
        fill_bg,
        p,
        rm,
    );

    // 9. "+ New memory" trigger + inline composer
    let bottom_composer = render_composer(mp, ui, base, cats, card_bg, wash_bg, p);

    // 10. Bottom Status Tray / Timed Undo Banner
    let tray = render_tray(mp, ui, base, undo_active, total_count, paused_cnt, p, rm);

    // 11. Card Shell (`max_w 400`, `pro_card_shadow`)
    var card = kui_ui::div(ui)
        .id_u64(card_frame_eid(base))
        .relative()
        .w_full()
        .max_w(400.0)
        .min_w_0()
        .rounded(10.0)
        .bg(card_bg)
        .border_1()
        .border_color(p.line)
        .shadow(memory_panel_card_shadow(p.dark))
        .flex_col()
        .child(header);

    if show_off_note {
        card = card.child(off_note_el);
    }

    card = card
        .child(filter_bar)
        .child(list_col)
        .child(bottom_composer)
        .child(tray);

    kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(localize_text(ui, mp.title_buf))
        .tab_index(0)
        .w_full()
        .min_w_0()
        .flex_row()
        .justify_center()
        .child(card)
}

// Alternate argument-order compatibility overload (`render(ui, mp)`).
fn render(ui: kui_ui::Ui&, mp: MemoryPanel&) -> kui_ui::El {
    render(mp, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: MemoryPanel[16] = [MemoryPanel {}; 16];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("memory-panel"); }
    var out: u8[..48] = [];
    format(out, "memory-panel-", slot);
    out
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let mp .= previews[slot];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        mp = new(sid);
    }
    mp.render(ui)
}

// Legacy compatibility wrapper retained for callers using `render_memory_panel(ui, id_name)`.
fn render_memory_panel(ui: kui_ui::Ui&, id_name: const u8[:]) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let mp .= previews[slot];
    if kui_ui::begin_demo(ui, id_name) {
        mp = new(id_name);
    }
    mp.render(ui)
}
