// ContextCompaction — Live context-window segmented bar and shimmer-to-summary compaction visualizer.
// 1:1 source-level, visual, layout, motion, responsive, keyboard, and interaction pure-K port of upstream KUI:
//   - registry/src/components/context_compaction.rs (commit 1bc549e)
//   - apps/story/src/extra_story/affect_pro.rs (L1073-1086)

namespace kui_context_compaction;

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
import components.pro_chrome;

// --- Constants & Capacity Limits ---

const SHIMMER_PHASE_SECS: f32 = 0.78;
const MAX_ENTRIES: i64 = 32;
const MAX_RETIRED: i64 = 32;
const MAX_ARCHIVED: i64 = 24;
const MAX_APPS: i64 = 6;
const MAX_EVENTS: i64 = 24;

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:context_compaction:slot0",  "demo:context_compaction:slot1",
    "demo:context_compaction:slot2",  "demo:context_compaction:slot3",
    "demo:context_compaction:slot4",  "demo:context_compaction:slot5",
    "demo:context_compaction:slot6",  "demo:context_compaction:slot7",
    "demo:context_compaction:slot8",  "demo:context_compaction:slot9",
    "demo:context_compaction:slot10", "demo:context_compaction:slot11",
    "demo:context_compaction:slot12", "demo:context_compaction:slot13",
    "demo:context_compaction:slot14", "demo:context_compaction:slot15",
];

// --- ElementId Helpers (matching pro_eid(&self.id, ...) in context_compaction.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn root_eid(id_str: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id_str.len > 0 { id_str } else { "context-compaction" })
}

fn card_eid(base: u64) -> u64 { eid_key(base, "card") }
fn loading_eid(base: u64) -> u64 { eid_key(base, "loading") }
fn empty_eid(base: u64) -> u64 { eid_key(base, "empty") }
fn seed_ctx_eid(base: u64) -> u64 { eid_key(base, "seed-ctx") }
fn model_chip_eid(base: u64) -> u64 { eid_key(base, "model-chip") }
fn compacting_pill_eid(base: u64) -> u64 { eid_key(base, "compacting-pill") }
fn near_limit_pill_eid(base: u64) -> u64 { eid_key(base, "near-limit-pill") }
fn pct_readout_eid(base: u64) -> u64 { eid_key(base, "pct-readout") }
fn meter_eid(base: u64) -> u64 { eid_key(base, "ctx-meter") }
fn used_k_num_eid(base: u64) -> u64 { eid_key(base, "used-k-num") }
fn right_meta_eid(base: u64) -> u64 { eid_key(base, "ctx-right-meta") }
fn listbox_eid(base: u64) -> u64 { eid_key(base, "entries-listbox") }
fn reset_btn_eid(base: u64) -> u64 { eid_key(base, "reset-ctx-btn") }
fn reset_pres_eid(base: u64) -> u64 { eid_key(base, "reset-ctx-pres") }
fn add_turn_btn_eid(base: u64) -> u64 { eid_key(base, "add-turn-btn") }
fn compact_btn_eid(base: u64) -> u64 { eid_key(base, "compact-now-btn") }

fn bar_seg_eid(base: u64, entry_id: const u8[:]) -> u64 {
    eid_key(base, str("bar-seg-", entry_id))
}

fn slice_spring_eid(base: u64, entry_id: const u8[:]) -> u64 {
    eid_key(base, str("slice-", entry_id))
}

fn salpha_spring_eid(base: u64, entry_id: const u8[:]) -> u64 {
    eid_key(base, str("salpha-", entry_id))
}

fn row_eid(base: u64, entry_id: const u8[:]) -> u64 {
    eid_key(base, str("ctx-row-", entry_id))
}

fn row_hot_eid(base: u64, entry_id: const u8[:]) -> u64 {
    eid_key(base, str("rhot-", entry_id))
}

fn row_shim_eid(base: u64, entry_id: const u8[:]) -> u64 {
    eid_key(base, str("row-shim-", entry_id))
}

fn sum_chk_eid(base: u64, entry_id: const u8[:]) -> u64 {
    eid_key(base, str("sum-chk-", entry_id))
}

fn ret_squeeze_eid(base: u64, entry_id: const u8[:]) -> u64 {
    eid_key(base, str("ret-squeeze-", entry_id))
}

fn ret_squeeze_phase_eid(base: u64, entry_id: const u8[:]) -> u64 {
    eid_key(base, str("ret-squeeze-ph-", entry_id))
}

fn sum_drawer_eid(base: u64, entry_id: const u8[:]) -> u64 {
    eid_key(base, str("sum-drawer-", entry_id))
}

fn sum_drawer_phase_eid(base: u64, entry_id: const u8[:]) -> u64 {
    eid_key(base, str("sum-drawer-ph-", entry_id))
}

fn apps_drawer_eid(base: u64, entry_id: const u8[:]) -> u64 {
    eid_key(base, str("apps-drawer-", entry_id))
}

fn apps_drawer_phase_eid(base: u64, entry_id: const u8[:]) -> u64 {
    eid_key(base, str("apps-drawer-ph-", entry_id))
}

// --- UTF-8 Safe Bounded Buffer, String & Math Helpers ---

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

fn buf96(src: const u8[:]) -> u8[..96] {
    var out: u8[..96] = [];
    let n = utf8_clip(src, 96);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf128(src: const u8[:]) -> u8[..128] {
    var out: u8[..128] = [];
    let n = utf8_clip(src, 128);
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

fn starts_with_bytes(hay: const u8[:], prefix: const u8[:]) -> bool {
    if prefix.len > hay.len { return false; }
    var idx: i64 = 0;
    while idx < prefix.len {
        if hay[idx] != prefix[idx] { return false; }
        idx += 1;
    }
    true
}

fn contains_bytes(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    if needle.len > hay.len { return false; }
    var idx: i64 = 0;
    let stop = hay.len - needle.len;
    while idx <= stop {
        var ok = true;
        var j: i64 = 0;
        while j < needle.len {
            if hay[idx + j] != needle[j] {
                ok = false;
                break;
            }
            j += 1;
        }
        if ok { return true; }
        idx += 1;
    }
    false
}

fn id_list_contains(list: const u8[..48][:], target: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < list.len {
        if bytes_eq(list[idx], target) { return true; }
        idx += 1;
    }
    false
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn frac_f32(val: f32) -> f32 {
    let f = val - (floor(val as f64) as f32);
    if f < 0.0 { f + 1.0 } else { f }
}

// --- Engine Style Helpers ---

fn el_items_baseline(el: kui_ui::El) -> kui_ui::El {
    el.ui.nodes[el.idx].style.align_items = kui_ui::Align.Baseline;
    el
}

fn cc_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.055), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

// --- Public Data Types, Constructors & Builders (1:1 Rust Parity) ---

// Semantic category of a `ContextEntry` determining its slice color and row icon.
enum ContextEntryKind {
    System,
    Tools,
    User,
    Assistant,
    ToolResult,
    File,
    Summary,
}

fn slice_color(kind: ContextEntryKind, p: kui::ProPalette) -> kgpui::Hsla {
    match kind {
        System => if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.40) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.30) },
        Tools => p.amber,
        User => p.pink,
        Assistant => p.blue,
        ToolResult => p.teal,
        File => p.purple,
        Summary => p.green,
    }
}

fn kind_name(ui: const kui_ui::Ui&, kind: ContextEntryKind) -> const u8[:] {
    match kind {
        System => kui::tr(ui, "System prompt", "系统提示词"),
        Tools => kui::tr(ui, "Tool definitions", "工具定义"),
        User => kui::tr(ui, "You", "用户"),
        Assistant => kui::tr(ui, "Agent", "智能体"),
        ToolResult => kui::tr(ui, "Tool result", "工具输出"),
        File => kui::tr(ui, "File", "文件"),
        Summary => kui::tr(ui, "Summary", "压缩摘要"),
    }
}

// One archived `(label, tokens)` turn folded into a `Summary` entry.
struct ArchivedItem {
    label: u8[..96] = [],
    tokens: i64 = 0,
}

fn archived_item(label: const u8[:], tokens: i64) -> ArchivedItem {
    ArchivedItem {
        label: buf96(label),
        tokens: max(0, tokens),
    }
}

// One ordered item occupying tokens inside `ContextCompaction`.
struct ContextEntry {
    id: u8[..48] = [],
    kind: ContextEntryKind = ContextEntryKind.System,
    label: u8[..128] = [],
    label_zh: u8[..128] = [],
    has_zh: bool = false,
    tokens: i64 = 0,
    has_before: bool = false,
    before_tokens: i64 = 0,
    archived: ArchivedItem[..24] = [],
    apps: u8[..32][..6] = [],
    extra_apps: i64 = 0,
}

// Create a `ContextEntry` with `id`, `kind`, `label`, and `tokens` (exact Rust `ContextEntry::new`).
fn entry_new(
    id: const u8[:],
    kind: ContextEntryKind,
    label: const u8[:],
    tokens: i64,
) -> ContextEntry {
    ContextEntry {
        id: buf48(id),
        kind: kind,
        label: buf128(label),
        label_zh: [],
        has_zh: false,
        tokens: max(0, tokens),
        has_before: false,
        before_tokens: 0,
        archived: [],
        apps: [],
        extra_apps: 0,
    }
}

fn new(
    id: const u8[:],
    kind: ContextEntryKind,
    label: const u8[:],
    tokens: i64,
) -> ContextEntry {
    entry_new(id, kind, label, tokens)
}

// Compatibility 5-arg overload accepting `label_zh` inline.
fn entry_new(
    id: const u8[:],
    kind: ContextEntryKind,
    label: const u8[:],
    label_zh: const u8[:],
    tokens: i64,
) -> ContextEntry {
    let base_entry = entry_new(id, kind, label, tokens);
    if label_zh.len > 0 {
        return with_label_zh(base_entry, label_zh);
    }
    base_entry
}

// Set localized Chinese label (`ContextEntry::with_label_zh`).
fn with_label_zh(entry: ContextEntry, label_zh: const u8[:]) -> ContextEntry {
    var out = entry;
    out.label_zh = buf128(label_zh);
    out.has_zh = label_zh.len > 0;
    out
}

// Attach overlapping provider marks (`"github"`, `"linear"`, `"stripe"`) and overflow count (`ContextEntry::with_apps`).
fn with_apps(entry: ContextEntry, apps: const (const u8[:])[:], extra_apps: i64 = 0) -> ContextEntry {
    var out = entry;
    out.apps.resize(0);
    var idx: i64 = 0;
    while idx < apps.len && out.apps.len < MAX_APPS {
        out.apps.push(buf32(apps[idx]));
        idx += 1;
    }
    out.extra_apps = max(0, extra_apps);
    out
}

// Mark pre-compaction token total and archived items on a `Summary` entry (`ContextEntry::with_summary_origin`).
fn with_summary_origin(
    entry: ContextEntry,
    before_tokens: i64,
    archived: const ArchivedItem[:],
) -> ContextEntry {
    var out = entry;
    out.has_before = true;
    out.before_tokens = max(0, before_tokens);
    out.archived.resize(0);
    var idx: i64 = 0;
    while idx < archived.len && out.archived.len < MAX_ARCHIVED {
        out.archived.push(archived[idx]);
        idx += 1;
    }
    out
}

fn display_label(entry: const ContextEntry&, ui: const kui_ui::Ui&) -> const u8[:] {
    if entry.has_zh && is_zh(ui) {
        return entry.label_zh;
    }
    entry.label
}

// Format raw token counts into compact `K` units (`"400"`, `"3.2K"`, `"200K"`).
fn format_tokens_compact(tokens_in: i64) -> u8[..24] {
    let tokens = max(0, tokens_in);
    var out: u8[..24] = [];
    if tokens < 1000 {
        format(out, tokens);
        return out;
    }
    let tenths = (tokens + 50) / 100;
    let whole = tenths / 10;
    let frac = tenths % 10;
    if frac == 0 {
        format(out, whole, "K");
    } else {
        format(out, whole, ".", frac, "K");
    }
    out
}

// Typed events emitted by `ContextCompaction` (1:1 Rust `ContextCompactionEvent`).
enum ContextCompactionEvent {
    CompactStarted {
        ids: u8[..48][..32],
    },
    Compacted {
        summary_id: u8[..48],
        before_tokens: i64,
        after_tokens: i64,
        count: i64,
    },
    TurnAppended {
        entry: ContextEntry,
    },
    Reset,
}

// Lightweight record for retired entries squeezing smoothly to `0` width on the bar.
struct RetiredSlice {
    id: u8[..48] = [],
    kind: ContextEntryKind = ContextEntryKind.User,
}

// --- Default Snapshot & Simulated Turn Builder (1:1 with context_compaction.rs) ---

fn default_entries() -> ContextEntry[..32] {
    var list: ContextEntry[..32] = [];
    list.push(
        entry_new("sys", ContextEntryKind.System, "System prompt", 3200)
            .with_label_zh("系统提示词"),
    );

    let tool_apps: (const u8[:])[3] = ["github", "linear", "stripe"];
    list.push(
        entry_new("tools", ContextEntryKind.Tools, "14 tools", 9800)
            .with_label_zh("14 项工具定义")
            .with_apps(tool_apps, 11),
    );

    list.push(
        entry_new(
            "u1",
            ContextEntryKind.User,
            "The cart total is off by a cent – can you fix it?",
            1400,
        )
        .with_label_zh("购物车总价总是差一美分，能排查修复吗？"),
    );

    list.push(
        entry_new(
            "a1",
            ContextEntryKind.Assistant,
            "Looking at how line items and tax rounding add up",
            4600,
        )
        .with_label_zh("正在检查商品行小计与税率舍入累加逻辑"),
    );

    list.push(entry_new(
        "tr1",
        ContextEntryKind.ToolResult,
        "search_code · cart total & tax rounding",
        48200,
    ));

    list.push(entry_new(
        "f-legacy",
        ContextEntryKind.File,
        "src/cart/pricing_legacy.ts",
        36400,
    ));

    list.push(entry_new(
        "tr2",
        ContextEntryKind.ToolResult,
        "run_tests · 48 vitest suites",
        42800,
    ));

    list.push(entry_new(
        "f-active",
        ContextEntryKind.File,
        "src/cart/cart.ts",
        18400,
    ));

    list
}

fn sample_turn_entry(seq: i64) -> ContextEntry {
    var id_buf: u8[..48] = [];
    var en_buf: u8[..128] = [];
    var zh_buf: u8[..128] = [];
    let rem = seq % 3;
    if rem == 1 {
        format(id_buf, "turn-tool-", seq);
        format(en_buf, "run_tests · checkout_rounding_", seq, ".spec.ts");
        format(zh_buf, "run_tests · 结账舍入单测 #", seq);
        return entry_new(id_buf, ContextEntryKind.ToolResult, en_buf, 24600)
            .with_label_zh(zh_buf);
    }
    if rem == 2 {
        format(id_buf, "turn-file-", seq);
        format(en_buf, "src/cart/discounts_", seq, ".ts");
        return entry_new(id_buf, ContextEntryKind.File, en_buf, 19200);
    }
    format(id_buf, "turn-agent-", seq);
    entry_new(
        id_buf,
        ContextEntryKind.Assistant,
        "Patched integer cents accumulator and verified tax split",
        6400,
    )
    .with_label_zh("已修复整数分累加器并核验税费拆分逻辑")
}

// --- Stateful Component Model & Public API (1:1 Rust Parity) ---

struct ContextCompaction {
    id_str: u8[..48] = [],
    title: u8[..96] = [],
    title_zh: u8[..96] = [],
    has_title_zh: bool = false,
    model: u8[..48] = [],
    has_model: bool = false,
    limit: i64 = 200000,
    threshold: f32 = 0.80,
    entries: ContextEntry[..32] = [],
    initial_entries: ContextEntry[..32] = [],
    retired_entries: RetiredSlice[..32] = [],
    compacting_ids: u8[..48][..32] = [],
    compacting: bool = false,
    compacting_started_at: f64 = -1.0,
    summary_seq: i64 = 0,
    turn_seq: i64 = 0,
    hovered_id: u8[..48] = [],
    has_hovered: bool = false,
    pointer_hovered: bool = false,
    focused_idx: i64 = -1,
    expanded_id: u8[..48] = [],
    has_expanded: bool = false,
    loading: bool = false,
    empty: bool = false,
    started_at: f64 = -1.0,
    event_log: ContextCompactionEvent[..24] = [],
}

// Create a `ContextCompaction` card preloaded with `"Fix the cart total"` near its `160K` auto-compact mark.
fn new(id: const u8[:] = "context-compaction") -> ContextCompaction {
    let init_list = default_entries();
    ContextCompaction {
        id_str: buf48(if id.len > 0 { id } else { "context-compaction" }),
        title: buf96("Fix the cart total"),
        title_zh: buf96("修复购物车分币舍入误差"),
        has_title_zh: true,
        model: buf48("Claude Sonnet"),
        has_model: true,
        limit: 200000,
        threshold: 0.80,
        entries: init_list,
        initial_entries: init_list,
        retired_entries: [],
        compacting_ids: [],
        compacting: false,
        compacting_started_at: -1.0,
        summary_seq: 0,
        turn_seq: 0,
        hovered_id: [],
        has_hovered: false,
        pointer_hovered: false,
        focused_idx: -1,
        expanded_id: [],
        has_expanded: false,
        loading: false,
        empty: false,
        started_at: kui_ui::now_secs(),
        event_log: [],
    }
}

// Set header task title (`"Fix the cart total"` default). Clears `title_zh`, matching Rust.
fn with_title(st: ContextCompaction, title: const u8[:]) -> ContextCompaction {
    var out = st;
    out.title = buf96(title);
    out.title_zh.resize(0);
    out.has_title_zh = false;
    out
}

// Set localized Chinese task title.
fn with_title_zh(st: ContextCompaction, title_zh: const u8[:]) -> ContextCompaction {
    var out = st;
    out.title_zh = buf96(title_zh);
    out.has_title_zh = title_zh.len > 0;
    out
}

// Set the model pill shown beside the title (`""` omits the chip).
fn with_model(st: ContextCompaction, model: const u8[:]) -> ContextCompaction {
    var out = st;
    out.model = buf48(model);
    out.has_model = model.len > 0;
    out
}

// Explicitly hide the model pill.
fn without_model(st: ContextCompaction) -> ContextCompaction {
    var out = st;
    out.model.resize(0);
    out.has_model = false;
    out
}

// Set total context window token limit (`200_000` default, clamped `>= 1_000`).
fn with_limit(st: ContextCompaction, limit: i64) -> ContextCompaction {
    var out = st;
    out.limit = max(1000, limit);
    out
}

// Set the auto-compaction share of `limit` (`0.80` default, clamped `0.25..=0.98`).
fn with_threshold(st: ContextCompaction, threshold: f32) -> ContextCompaction {
    var out = st;
    out.threshold = max(0.25, min(0.98, threshold));
    out
}

// Supply ordered `ContextEntry` slices (also sets reset snapshot and clears retired slices).
fn with_entries(st: ContextCompaction, items: const ContextEntry[:]) -> ContextCompaction {
    var out = st;
    out.entries.resize(0);
    out.initial_entries.resize(0);
    out.retired_entries.resize(0);
    var idx: i64 = 0;
    while idx < items.len && out.entries.len < MAX_ENTRIES {
        out.entries.push(items[idx]);
        out.initial_entries.push(items[idx]);
        idx += 1;
    }
    out
}

// Show skeleton placeholder state.
fn with_loading(st: ContextCompaction, loading: bool) -> ContextCompaction {
    var out = st;
    out.loading = loading;
    out
}

// Show empty context state.
fn with_empty(st: ContextCompaction, empty: bool) -> ContextCompaction {
    var out = st;
    out.empty = empty;
    out
}

fn push_event(st: ContextCompaction&, ev: ContextCompactionEvent) {
    if st.event_log.len < MAX_EVENTS {
        st.event_log.push(ev);
    } else {
        var idx: i64 = 1;
        while idx < st.event_log.len {
            st.event_log[idx - 1] = st.event_log[idx];
            idx += 1;
        }
        st.event_log[st.event_log.len - 1] = ev;
    }
}

fn events(st: const ContextCompaction&) -> const ContextCompactionEvent[:] {
    st.event_log
}

fn drain_events(st: ContextCompaction&) -> ContextCompactionEvent[..24] {
    var out: ContextCompactionEvent[..24] = [];
    var idx: i64 = 0;
    while idx < st.event_log.len {
        out.push(st.event_log[idx]);
        idx += 1;
    }
    st.event_log.resize(0);
    out
}

// Return current live entries in order.
fn entries(st: const ContextCompaction&) -> const ContextEntry[:] {
    st.entries
}

// Compute total active tokens across `entries()`.
fn used_tokens(st: const ContextCompaction&) -> i64 {
    sum_entry_tokens(st.entries)
}

fn sum_entry_tokens(items: const ContextEntry[:]) -> i64 {
    var total: i64 = 0;
    var idx: i64 = 0;
    while idx < items.len {
        total += items[idx].tokens;
        idx += 1;
    }
    total
}

fn sum_saved_tokens(items: const ContextEntry[:]) -> i64 {
    var total: i64 = 0;
    var idx: i64 = 0;
    while idx < items.len {
        if items[idx].has_before && items[idx].before_tokens > items[idx].tokens {
            total += items[idx].before_tokens - items[idx].tokens;
        }
        idx += 1;
    }
    total
}

fn list_has_summary(items: const ContextEntry[:]) -> bool {
    var idx: i64 = 0;
    while idx < items.len {
        if items[idx].kind == ContextEntryKind.Summary { return true; }
        idx += 1;
    }
    false
}

fn compute_compactable_ids(items: const ContextEntry[:]) -> u8[..48][..32] {
    var last_file_id: u8[..48] = [];
    var has_last_file = false;
    var rev: i64 = items.len - 1;
    while rev >= 0 {
        if items[rev].kind == ContextEntryKind.File {
            last_file_id = items[rev].id;
            has_last_file = true;
            break;
        }
        rev -= 1;
    }

    var out: u8[..48][..32] = [];
    var idx: i64 = 0;
    while idx < items.len && out.len < MAX_ENTRIES {
        let k = items[idx].kind;
        let eligible = match k {
            System => false,
            Tools => false,
            Summary => false,
            File => !has_last_file || !bytes_eq(items[idx].id, last_file_id),
            User => true,
            Assistant => true,
            ToolResult => true,
        };
        if eligible {
            out.push(items[idx].id);
        }
        idx += 1;
    }
    out
}

// Return candidate entry ids eligible for compaction (excludes `System`, `Tools`, existing `Summary`, and the newest active `File`).
fn compactable_ids(st: const ContextCompaction&) -> u8[..48][..32] {
    compute_compactable_ids(st.entries)
}

fn push_retired(st: ContextCompaction&, slice_id: const u8[:], kind: ContextEntryKind) {
    let rec = RetiredSlice { id: buf48(slice_id), kind: kind };
    if st.retired_entries.len < MAX_RETIRED {
        st.retired_entries.push(rec);
    } else {
        var idx: i64 = 1;
        while idx < st.retired_entries.len {
            st.retired_entries[idx - 1] = st.retired_entries[idx];
            idx += 1;
        }
        st.retired_entries[st.retired_entries.len - 1] = rec;
    }
}

fn start_compact_impl(st: ContextCompaction&, reduced: bool) -> bool {
    if st.compacting {
        return false;
    }
    let targets = compute_compactable_ids(st.entries);
    if targets.len == 0 {
        return false;
    }
    st.compacting_ids = targets;
    push_event(st, ContextCompactionEvent.CompactStarted { ids: targets });
    if reduced {
        let _ = finish_compaction(st);
    } else {
        st.compacting = true;
        st.compacting_started_at = kui_ui::now_secs();
    }
    true
}

// Trigger context compaction (`shimmers` first unless `reduced_motion` is active, then folds into a summary row).
fn start_compact(st: ContextCompaction&, ui: const kui_ui::Ui&) -> bool {
    let reduced = kui::disabled_motion() || ui.reduced_motion;
    start_compact_impl(st, reduced)
}

fn start_compact(st: ContextCompaction&) -> bool {
    let reduced = kui::disabled_motion();
    start_compact_impl(st, reduced)
}

// Complete the active compaction immediately, folding `compacting_ids` into a single `Summary` entry.
fn finish_compaction(st: ContextCompaction&) -> bool {
    var targets: u8[..48][..32] = [];
    if st.compacting_ids.len == 0 {
        targets = compute_compactable_ids(st.entries);
    } else {
        targets = st.compacting_ids;
        st.compacting_ids.resize(0);
    }
    st.compacting = false;
    st.compacting_started_at = -1.0;

    if targets.len == 0 {
        return false;
    }

    var has_insert_pos = false;
    var insert_pos: i64 = 0;
    var before_tokens: i64 = 0;
    var archived: ArchivedItem[..24] = [];
    var removed_count: i64 = 0;
    var kept: ContextEntry[..32] = [];

    var idx: i64 = 0;
    while idx < st.entries.len {
        let item = st.entries[idx];
        if id_list_contains(targets, item.id) {
            if !has_insert_pos {
                has_insert_pos = true;
                insert_pos = kept.len;
            }
            before_tokens += item.tokens;
            removed_count += 1;
            if archived.len < MAX_ARCHIVED {
                archived.push(ArchivedItem { label: buf96(item.label), tokens: item.tokens });
            }
            push_retired(st, item.id, item.kind);
        } else if kept.len < MAX_ENTRIES {
            kept.push(item);
        }
        idx += 1;
    }

    if removed_count == 0 {
        st.entries = kept;
        return false;
    }

    st.summary_seq += 1;
    let raw_after = floor(before_tokens * 0.055 + 0.5) as i64;
    let after_tokens = max(1200, min(9600, raw_after));

    var sum_id: u8[..48] = [];
    format(sum_id, "summary-", st.summary_seq);
    var sum_en: u8[..128] = [];
    format(sum_en, "Compacted summary · ", removed_count, " entries");
    var sum_zh: u8[..128] = [];
    format(sum_zh, "已压缩摘要 · 合并 ", removed_count, " 条记录");

    let summary_entry = entry_new(sum_id, ContextEntryKind.Summary, sum_en, after_tokens)
        .with_label_zh(sum_zh)
        .with_summary_origin(before_tokens, archived);

    let pos = if has_insert_pos { min(insert_pos, kept.len) } else { kept.len };
    var next_entries: ContextEntry[..32] = [];
    var ki: i64 = 0;
    while ki < pos && next_entries.len < MAX_ENTRIES {
        next_entries.push(kept[ki]);
        ki += 1;
    }
    if next_entries.len < MAX_ENTRIES {
        next_entries.push(summary_entry);
    }
    while ki < kept.len && next_entries.len < MAX_ENTRIES {
        next_entries.push(kept[ki]);
        ki += 1;
    }

    st.entries = next_entries;
    st.expanded_id = sum_id;
    st.has_expanded = true;
    if st.focused_idx >= st.entries.len {
        st.focused_idx = st.entries.len - 1;
    }

    push_event(st, ContextCompactionEvent.Compacted {
        summary_id: sum_id,
        before_tokens: before_tokens,
        after_tokens: after_tokens,
        count: removed_count,
    });
    true
}

// Append a new simulated turn to grow the context window again.
fn append_sample_turn(st: ContextCompaction&) {
    st.turn_seq += 1;
    let entry = sample_turn_entry(st.turn_seq);
    if st.entries.len < MAX_ENTRIES {
        st.entries.push(entry);
    }
    push_event(st, ContextCompactionEvent.TurnAppended { entry: entry });
}

// Restore the pre-compaction entry list.
fn reset_context(st: ContextCompaction&) {
    st.entries = st.initial_entries;
    st.retired_entries.resize(0);
    st.compacting_ids.resize(0);
    st.compacting = false;
    st.compacting_started_at = -1.0;
    st.expanded_id.resize(0);
    st.has_expanded = false;
    if st.focused_idx >= st.entries.len {
        st.focused_idx = st.entries.len - 1;
    }
    push_event(st, ContextCompactionEvent.Reset);
}

// --- Shared Visual Sub-Builders (Rolling Numbers, Tactile ProBtn, Swatch Key, Icons) ---

fn rolling_number_el(
    ui: kui_ui::Ui&,
    eid: u64,
    value: f64,
    decimals: i64,
    suffix: const u8[:],
    size_px: f32,
    weight: kui_ui::FontWeight,
    color: kgpui::Hsla,
) -> kui_ui::El {
    let shown, dy = kui::pro_rolling_value(ui, eid, value);
    let safe_val = max(0.0, shown);
    var buf: u8[..32] = [];
    if decimals == 1 {
        let tenths: i64 = floor(safe_val * 10.0 + 0.5) as i64;
        let whole = tenths / 10;
        let frac = tenths % 10;
        format(buf, whole, ".", frac, suffix);
    } else {
        let whole: i64 = floor(safe_val + 0.5) as i64;
        format(buf, whole, suffix);
    }
    kui_ui::text_el(ui, buf)
        .relative()
        .top(dy)
        .text_size(size_px)
        .font_weight(weight)
        .text_color(color)
        .whitespace_nowrap()
}

fn cc_pro_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    label: const u8[:],
    has_icon: bool,
    icon: kui::ProIcon,
    style_kind: kui::ProBtnStyle,
    swap_label: bool,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "hov"), ui.is_hovered(eid));
    let down = kui::pro_snappy(ui, eid_key(eid, "prs"), ui.control_pressed(eid));

    let rest_bg = match style_kind {
        Primary => p.primary,
        Secondary => p.card,
        Ghost => kgpui::transparent_black(),
        Danger => p.red_soft,
        Subtle => p.subtle,
    };
    let hover_bg = match style_kind {
        Primary => kui::pro_mix_color(p.primary, p.on_primary, 0.12),
        Secondary => p.chip_hover,
        Ghost => p.hover,
        Danger => p.red.opacity(0.22),
        Subtle => p.hover,
    };
    let base_fg = match style_kind {
        Primary => p.on_primary,
        Danger => p.red_ink,
        Ghost => p.text,
        _ => p.ink,
    };
    let fg_c = if style_kind == kui::ProBtnStyle.Ghost {
        kui::pro_mix_color(base_fg, p.ink, hov * 0.85)
    } else {
        base_fg
    };
    let border_c = match style_kind {
        Primary => kgpui::transparent_black(),
        Ghost => kgpui::transparent_black(),
        Danger => p.red.opacity(0.28),
        _ => p.line_strong,
    };

    let face_bg = kui::pro_mix_color(rest_bg, hover_bg, hov);
    let ix: f32 = if rm { 0.0 } else { min(2.0, 1.2 * down) };
    let iy: f32 = if rm { 0.0 } else { min(1.3, 0.8 * down) };
    let face_rad = max(3.0, 7.0 - iy * 0.5);
    let icon_sz: f32 = 13.0 * (1.0 - (if rm { 0.0 } else { 0.05 * down }));

    var wrap = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(label)
        .tab_index(0)
        .relative()
        .h(28.0)
        .px_pad(9.0)
        .flex_none()
        .rounded(7.0)
        .flex_row()
        .items_center()
        .justify_center()
        .cursor_pointer()
        .focus_ring(p.focus);

    if face_bg.a > 0.001 || border_c.a > 0.001 {
        var face = kui_ui::div(ui)
            .absolute()
            .top(iy)
            .left(ix)
            .right(ix)
            .bottom(iy)
            .rounded(face_rad)
            .bg(face_bg);
        if border_c.a > 0.001 {
            face = face.border_1().border_color(border_c);
        }
        wrap = wrap.child(face);
    }

    var content = kui_ui::div(ui)
        .relative()
        .top(if rm { 0.0 } else { 0.5 * down })
        .flex_row()
        .items_center()
        .justify_center()
        .gap(5.0);

    if has_icon {
        content = content.child(kui::pro_icon(ui, icon, icon_sz, fg_c));
    }

    if swap_label {
        content = content.child(kui::pro_swap_label(ui, eid_key(eid, "lbl"), label, 12.5, fg_c, true));
    } else {
        content = content.child(
            kui_ui::text_el(ui, label)
                .text_size(12.5)
                .font_medium()
                .text_color(fg_c)
                .whitespace_nowrap(),
        );
    }

    wrap.child(content)
}

fn swatch_key(ui: kui_ui::Ui&, p: kui::ProPalette, col: kgpui::Hsla, label: const u8[:]) -> kui_ui::El {
    kui_ui::div(ui)
        .flex_none()
        .flex_row()
        .items_center()
        .gap(4.5)
        .child(kui_ui::div(ui).size(8.0).rounded(2.0).bg(col).flex_none())
        .child(
            kui_ui::text_el(ui, label)
                .text_size(11.5)
                .text_color(p.muted)
                .whitespace_nowrap(),
        )
}

fn render_entry_icon(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    entry: const ContextEntry&,
    model_seed: const u8[:],
) -> kui_ui::El {
    let col = slice_color(entry.kind, p);
    match entry.kind {
        System => kui::pro_icon(ui, kui::ProIcon.Settings, 14.5, p.muted),
        Tools => kui::pro_icon(ui, kui::ProIcon.Sliders, 14.5, col),
        User => kui::pro_icon(ui, kui::ProIcon.User, 14.5, p.ink),
        Assistant => kui::agent_avatar(ui, model_seed, 16.0, col, false),
        ToolResult => {
            let is_term = starts_with_bytes(entry.label, "run_") || contains_bytes(entry.label, "test");
            kui::pro_icon(
                ui,
                if is_term { kui::ProIcon.Terminal } else { kui::ProIcon.Search },
                14.5,
                col,
            )
        },
        File => kui_ui::div(ui)
            .w(16.0)
            .h(18.0)
            .flex_none()
            .rounded(3.0)
            .bg(p.card)
            .border_1()
            .border_color(p.line_strong)
            .flex_row()
            .items_center()
            .justify_center()
            .child(
                kui_ui::text_el(ui, "TS")
                    .text_size(7.5)
                    .font_bold()
                    .text_color(col),
            ),
        Summary => kui::pro_icon(ui, kui::ProIcon.Sparkles, 14.5, col),
    }
}

// --- Loop-Bearing Sub-Builders (`libtcc -O2` safe: dynamic slices + `while` loops) ---

fn append_meter_slices(
    track_in: kui_ui::El,
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    items: const ContextEntry[:],
    retired: const RetiredSlice[:],
    limit_f: f32,
    has_active: bool,
    active_id: const u8[:],
) -> kui_ui::El {
    var track = track_in;

    var idx: i64 = 0;
    while idx < items.len {
        let item = items[idx];
        let target_frac = max(0.006, min(1.0, item.tokens / limit_f));
        let frac = kui_ui::clamp01(kui::pro_spring_f32(ui, slice_spring_eid(base, item.id), target_frac, 0.38));
        let is_hot = has_active && bytes_eq(active_id, item.id);
        let dimmed = has_active && !is_hot;
        let seg_alpha = kui_ui::clamp01(kui::pro_spring_f32(
            ui,
            salpha_spring_eid(base, item.id),
            if dimmed { 0.35 } else { 1.0 },
            0.20,
        ));
        let col = slice_color(item.kind, p);

        track = track.child(
            kui_ui::div(ui)
                .id_u64(bar_seg_eid(base, item.id))
                .h_full()
                .w_pct(frac)
                .bg(col)
                .opacity(seg_alpha)
                .cursor_pointer(),
        );
        idx += 1;
    }

    var ridx: i64 = 0;
    while ridx < retired.len {
        let ret = retired[ridx];
        let squeezed = kui_ui::clamp01(kui::pro_spring_f32(ui, slice_spring_eid(base, ret.id), 0.0, 0.36));
        if squeezed > 0.002 {
            track = track.child(
                kui_ui::div(ui)
                    .h_full()
                    .w_pct(squeezed)
                    .bg(slice_color(ret.kind, p).opacity(0.55)),
            );
        }
        ridx += 1;
    }

    track
}

fn render_segmented_meter(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    items: const ContextEntry[:],
    retired: const RetiredSlice[:],
    used: i64,
    limit: i64,
    threshold: f32,
    has_active: bool,
    active_id: const u8[:],
) -> kui_ui::El {
    let limit_f: f32 = max(1.0, limit as f32);
    let track_base = kui_ui::div(ui)
        .w_full()
        .h(8.0)
        .rounded(3.5)
        .bg(p.chip)
        .overflow_hidden()
        .flex_row()
        .items_center()
        .gap(1.0);

    let track = append_meter_slices(
        track_base,
        ui,
        p,
        base,
        items,
        retired,
        limit_f,
        has_active,
        active_id,
    );

    // Responsive dashed vertical amber auto-compact threshold mark (`1.25px` stroke, 3px dash / 2px gap).
    // Anonymous overlay & canvas (`eid == 0`) stay transparent to pointer hit-testing over segments.
    let thresh_ratio = max(0.1, min(0.98, threshold));
    let meter_h: f32 = 14.0;
    var dash_dl = kui_ui::DrawList { .. };
    var dash_pb = kui_ui::PathBuilder { .. };
    var cy: f32 = 0.0;
    while cy < meter_h {
        let end_y = min(cy + 3.0, meter_h);
        dash_pb.reset();
        dash_pb.move_to(kui_ui::point(1.5, cy));
        dash_pb.line_to(kui_ui::point(1.5, end_y));
        dash_pb.stroke_into(dash_dl, 1.25, p.amber, false);
        cy += 5.0;
    }

    let threshold_overlay = kui_ui::div(ui)
        .absolute()
        .inset_0()
        .flex_row()
        .items_stretch()
        .child(kui_ui::div(ui).w_pct(thresh_ratio).flex_none())
        .child(kui_ui::canvas_el(ui, 3.0, meter_h, dash_dl.vertices).ml(-1.5).flex_none());

    let used_s = format_tokens_compact(used);
    let lim_s = format_tokens_compact(limit);
    var aria_buf: u8[..64] = [];
    format(aria_buf, used_s, " / ", lim_s, " tokens");

    kui_ui::div(ui)
        .id_u64(meter_eid(base))
        .role(kgpui::Role.Image)
        .aria_label(aria_buf)
        .w_full()
        .py_pad(3.0)
        .relative()
        .child(track)
        .child(threshold_overlay)
}

fn build_app_badges(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    apps: const u8[..32][:],
    extra_apps: i64,
) -> kui_ui::El {
    var row = kui_ui::div(ui).flex_none().flex_row().items_center();
    var idx: i64 = 0;
    let take_n = min(3, apps.len);
    while idx < take_n {
        var tile_wrap = kui_ui::div(ui).flex_none().child(kui::pro_app_tile(ui, apps[idx], 17.0));
        if idx > 0 {
            tile_wrap = tile_wrap.ml(-4.0);
        }
        row = row.child(tile_wrap);
        idx += 1;
    }
    if extra_apps > 0 {
        var ex_buf: u8[..16] = [];
        format(ex_buf, "+", extra_apps);
        row = row.child(
            kui_ui::text_el(ui, ex_buf)
                .ml(4.0)
                .text_size(11.0)
                .font_medium()
                .text_color(p.muted)
                .whitespace_nowrap(),
        );
    }
    row
}

fn append_archived_rows(
    box_in: kui_ui::El,
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    archived: const ArchivedItem[:],
) -> kui_ui::El {
    var box_el = box_in;
    var idx: i64 = 0;
    while idx < archived.len {
        let item = archived[idx];
        let tok_s = format_tokens_compact(item.tokens);
        box_el = box_el.child(
            kui_ui::div(ui)
                .w_full()
                .h(20.0)
                .flex_row()
                .items_center()
                .justify_between()
                .gap(8.0)
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .overflow_hidden()
                        .child(
                            kui_ui::text_el(ui, item.label)
                                .text_size(11.5)
                                .text_color(p.text)
                                .truncate(),
                        ),
                )
                .child(
                    kui_ui::text_el(ui, tok_s)
                        .flex_none()
                        .text_size(11.5)
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                ),
        );
        idx += 1;
    }
    box_el
}

fn build_apps_drawer_row(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    apps: const u8[..32][:],
    extra_apps: i64,
) -> kui_ui::El {
    var row = kui_ui::div(ui).w_full().flex_row().flex_wrap().items_center().gap(10.0);
    var idx: i64 = 0;
    while idx < apps.len {
        row = row.child(
            kui_ui::div(ui)
                .px_pad(7.0)
                .py_pad(3.0)
                .rounded(5.0)
                .border_1()
                .border_color(p.line)
                .flex_none()
                .child(
                    kui_ui::text_el(ui, apps[idx])
                        .text_size(11.5)
                        .text_color(p.text)
                        .whitespace_nowrap(),
                ),
        );
        idx += 1;
    }
    if extra_apps > 0 {
        var more_buf: u8[..48] = [];
        format(more_buf, "+", extra_apps, " ", kui::tr(ui, "built-in tools", "项内置工具"));
        row = row.child(
            kui_ui::text_el(ui, more_buf)
                .text_size(11.5)
                .text_color(p.muted)
                .whitespace_nowrap(),
        );
    }
    row
}

fn render_entry_drawer(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    entry: const ContextEntry&,
    open: bool,
) -> kui_ui::El {
    if entry.kind == ContextEntryKind.Summary && entry.archived.len > 0 {
        let amt = kui::pro_phase(ui, sum_drawer_phase_eid(base, entry.id), open, 0.24, 0.24);
        if !open && amt <= 0.002 {
            return kui_ui::div(ui);
        }
        let bef = if entry.has_before { entry.before_tokens } else { entry.tokens };
        let bef_s = format_tokens_compact(bef);
        let aft_s = format_tokens_compact(entry.tokens);
        var head_lbl: u8[..96] = [];
        format(head_lbl, kui::tr(ui, "Compacted turns", "已归档条目"), " (", bef_s, " → ", aft_s, ")");

        let card_box = kui_ui::div(ui)
            .w_full()
            .p(10.0)
            .rounded(8.0)
            .bg(p.subtle)
            .border_1()
            .border_color(p.line)
            .flex_col()
            .gap(4.0)
            .child(
                kui_ui::text_el(ui, head_lbl)
                    .text_size(11.5)
                    .font_semibold()
                    .text_color(p.ink),
            );
        let populated = append_archived_rows(card_box, ui, p, entry.archived);
        let wrapped = kui_ui::div(ui).w_full().px_pad(8.0).py_pad(4.0).child(populated);
        return kui::pro_fold(ui, sum_drawer_eid(base, entry.id), amt, 118.0, wrapped);
    }

    if entry.apps.len > 0 {
        let amt = kui::pro_phase(ui, apps_drawer_phase_eid(base, entry.id), open, 0.24, 0.24);
        if !open && amt <= 0.002 {
            return kui_ui::div(ui);
        }
        let chips_row = build_apps_drawer_row(ui, p, entry.apps, entry.extra_apps);
        let card_box = kui_ui::div(ui)
            .w_full()
            .p(9.0)
            .rounded(8.0)
            .bg(p.subtle)
            .border_1()
            .border_color(p.line)
            .child(chips_row);
        let wrapped = kui_ui::div(ui).w_full().px_pad(8.0).py_pad(4.0).child(card_box);
        return kui::pro_fold(ui, apps_drawer_eid(base, entry.id), amt, 64.0, wrapped);
    }

    kui_ui::div(ui)
}

fn render_retired_squeeze(
    ui: kui_ui::Ui&,
    base: u64,
    summary_id: const u8[:],
    count_ret: i64,
    rm: bool,
) -> kui_ui::El {
    if count_ret <= 0 || rm {
        return kui_ui::div(ui);
    }
    let ph_eid = ret_squeeze_phase_eid(base, summary_id);
    let fold_eid = ret_squeeze_eid(base, summary_id);
    var amt: f32 = 0.0;
    var active = false;
    {
        let rstate .= ui.state_of(ph_eid);
        if !rstate.initialized {
            rstate.initialized = true;
            rstate.primary_slide = kui_ui::slide_new(1.0);
            rstate.primary_slide.duration(0.0, 0.24, rm);
        }
        let val, moving = rstate.primary_slide.value(rm);
        amt = kui_ui::clamp01(val);
        active = moving;
    }
    if active {
        ui.request_animation_frame();
    }
    if amt <= 0.002 {
        return kui_ui::div(ui);
    }
    let est = (count_ret as f32) * 26.0;
    kui::pro_fold(ui, fold_eid, amt, est, kui_ui::div(ui).w_full().h(est))
}

fn append_entry_rows(
    col_in: kui_ui::El,
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    items: const ContextEntry[:],
    compacting_ids: const u8[..48][:],
    retired_count: i64,
    model_seed: const u8[:],
    has_active: bool,
    active_id: const u8[:],
    has_expanded: bool,
    expanded_id: const u8[:],
    rm: bool,
) -> kui_ui::El {
    var rows_col = col_in;
    var idx: i64 = 0;
    while idx < items.len {
        let item = items[idx];
        let rid = row_eid(base, item.id);
        let is_hot = has_active && bytes_eq(active_id, item.id);
        let hot_t = kui_ui::clamp01(kui::pro_spring_f32(
            ui,
            row_hot_eid(base, item.id),
            if is_hot { 1.0 } else { 0.0 },
            0.18,
        ));
        let is_shimmering = id_list_contains(compacting_ids, item.id);
        let is_expandable = item.apps.len > 0 || item.kind == ContextEntryKind.Summary;
        let is_expanded = has_expanded && bytes_eq(expanded_id, item.id);

        let lead_icon = render_entry_icon(ui, p, item, model_seed);
        let label_str = display_label(item, ui);
        let tok_str = format_tokens_compact(item.tokens);
        let kind_lbl = kind_name(ui, item.kind);
        let row_bg = kui::pro_mix_color(kgpui::transparent_black(), p.hover, hot_t);

        var aria_buf: u8[..192] = [];
        format(aria_buf, kind_lbl, ": ", label_str, ", ", tok_str, " tokens");

        let label_el = if is_shimmering {
            kui::pro_shimmer_text(
                ui,
                row_shim_eid(base, item.id),
                label_str,
                p.muted,
                p.accent_info,
                12.5,
                17.5,
            )
        } else {
            let is_quiet = item.kind == ContextEntryKind.System || item.kind == ContextEntryKind.Tools;
            kui_ui::text_el(ui, label_str)
                .text_size(12.5)
                .font_weight(if item.kind == ContextEntryKind.Summary {
                    kui_ui::FontWeight.Medium
                } else {
                    kui_ui::FontWeight.Regular
                })
                .text_color(if is_quiet { p.text } else { p.ink })
                .truncate()
        };

        var label_wrap = kui_ui::div(ui)
            .min_w_0()
            .flex_shrink(1.0)
            .overflow_hidden()
            .child(label_el);
        if is_shimmering {
            label_wrap = label_wrap.h(18.0);
        }

        var row_left = kui_ui::div(ui)
            .flex_1()
            .min_w_0()
            .flex_row()
            .items_center()
            .gap(8.0)
            .child(lead_icon)
            .child(label_wrap);

        if item.kind == ContextEntryKind.Summary {
            row_left = row_left.child(kui::pro_check_draw(
                ui,
                sum_chk_eid(base, item.id),
                true,
                13.0,
                false,
                p.green,
            ));
        }

        if item.apps.len > 0 {
            row_left = row_left.child(build_app_badges(ui, p, item.apps, item.extra_apps));
        }

        if item.has_before {
            let bef_fmt = format_tokens_compact(item.before_tokens);
            row_left = row_left.child(
                kui_ui::div(ui)
                    .flex_none()
                    .flex_row()
                    .items_center()
                    .gap(4.0)
                    .child(
                        kui_ui::text_el(ui, kui::tr(ui, "was", "原"))
                            .text_size(11.5)
                            .text_color(p.muted)
                            .whitespace_nowrap(),
                    )
                    .child(
                        kui_ui::div(ui)
                            .relative()
                            .flex_none()
                            .flex_row()
                            .items_center()
                            .child(
                                kui_ui::text_el(ui, bef_fmt)
                                    .text_size(11.5)
                                    .text_color(p.faint)
                                    .whitespace_nowrap(),
                            )
                            .child(
                                kui_ui::div(ui)
                                    .absolute()
                                    .left(0.0)
                                    .right(0.0)
                                    .top(8.0)
                                    .h(1.0)
                                    .bg(p.faint),
                            ),
                    ),
            );
        }

        var row_line = kui_ui::div(ui)
            .id_u64(rid)
            .role(kgpui::Role.ListBoxOption)
            .aria_label(aria_buf)
            .selected(is_hot)
            .w_full()
            .h(29.0)
            .px_pad(8.0)
            .rounded(6.0)
            .bg(row_bg)
            .flex_row()
            .items_center()
            .justify_between()
            .gap(8.0)
            .child(row_left)
            .child(
                kui_ui::text_el(ui, tok_str)
                    .flex_none()
                    .text_size(12.0)
                    .text_color(if item.kind == ContextEntryKind.Summary { p.green_ink } else { p.muted })
                    .whitespace_nowrap(),
            );

        if is_expandable {
            row_line = row_line.cursor_pointer().expanded(is_expanded);
        }

        let detail_drawer = render_entry_drawer(ui, p, base, item, is_expanded);
        let retired_fold = if item.kind == ContextEntryKind.Summary && retired_count > 0 {
            render_retired_squeeze(ui, base, item.id, retired_count, rm)
        } else {
            kui_ui::div(ui)
        };

        rows_col = rows_col.child(
            kui_ui::div(ui)
                .w_full()
                .flex_col()
                .child(row_line)
                .child(retired_fold)
                .child(detail_drawer),
        );

        idx += 1;
    }
    rows_col
}

// --- Pointer & Keyboard Interaction Helpers ---

fn scan_pointer_targets(
    ui: const kui_ui::Ui&,
    base: u64,
    items: const ContextEntry[:],
) -> i64, i64, i64, bool {
    var hov_row: i64 = -1;
    var hov_seg: i64 = -1;
    var clicked_row: i64 = -1;
    var any_row_focused = false;
    var idx: i64 = 0;
    while idx < items.len {
        let rid = row_eid(base, items[idx].id);
        let sid = bar_seg_eid(base, items[idx].id);
        if ui.is_hovered(rid) { hov_row = idx; }
        if ui.is_hovered(sid) { hov_seg = idx; }
        if ui.was_clicked(rid) { clicked_row = idx; }
        if ui.is_focused(rid) { any_row_focused = true; }
        idx += 1;
    }
    return hov_row, hov_seg, clicked_row, any_row_focused;
}

// --- Loading & Empty Views (1:1 with context_compaction.rs L609-678) ---

fn skeleton_bar_full(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    h_px: f32,
    radius: f32,
    phase: f32,
    rm: bool,
) -> kui_ui::El {
    let pulse: f32 = if rm {
        0.55
    } else {
        (0.42 + 0.26 * abs(sin((phase as f64) * TAU))) as f32
    };
    kui_ui::div(ui)
        .w_full()
        .max_w(456.0)
        .h(h_px)
        .rounded(radius)
        .bg(p.chip_hover.opacity(pulse))
}

fn build_header(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    st: const ContextCompaction&,
    pct_f: f64,
    over_threshold: bool,
    is_compacting: bool,
) -> kui_ui::El {
    let title_str: const u8[:] = if st.has_title_zh && is_zh(ui) { st.title_zh } else { st.title };

    var hdr_left = kui_ui::div(ui)
        .flex_1()
        .min_w_0()
        .flex_row()
        .items_center()
        .gap(8.0)
        .child(
            kui_ui::div(ui)
                .min_w_0()
                .flex_shrink(1.0)
                .overflow_hidden()
                .child(
                    kui_ui::text_el(ui, title_str)
                        .text_size(13.5)
                        .font_medium()
                        .text_color(p.strong)
                        .truncate(),
                ),
        );

    if st.has_model && st.model.len > 0 {
        hdr_left = hdr_left.child(
            kui_ui::div(ui)
                .id_u64(model_chip_eid(base))
                .h(20.0)
                .px_pad(6.5)
                .rounded(5.5)
                .bg(p.chip)
                .flex_none()
                .flex_row()
                .items_center()
                .child(
                    kui_ui::text_el(ui, st.model)
                        .text_size(11.5)
                        .font_medium()
                        .text_color(p.text)
                        .whitespace_nowrap(),
                ),
        );
    }

    var hdr_right = kui_ui::div(ui)
        .flex_none()
        .flex_row()
        .items_center()
        .gap(8.0);

    if is_compacting {
        hdr_right = hdr_right.child(
            kui_ui::div(ui)
                .id_u64(compacting_pill_eid(base))
                .h(20.0)
                .px_pad(7.0)
                .rounded(5.5)
                .bg(p.accent_soft)
                .flex_none()
                .flex_row()
                .items_center()
                .gap(5.0)
                .child(kui::agent_avatar(ui, "compact", 14.0, p.accent_info, true))
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Compacting", "压缩中"))
                        .text_size(11.5)
                        .font_medium()
                        .text_color(p.accent_info)
                        .whitespace_nowrap(),
                ),
        );
    } else if over_threshold {
        hdr_right = hdr_right.child(
            kui_ui::div(ui)
                .id_u64(near_limit_pill_eid(base))
                .h(20.0)
                .px_pad(7.0)
                .rounded(5.5)
                .bg(p.amber_soft)
                .flex_none()
                .flex_row()
                .items_center()
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Near limit", "临近阈值"))
                        .text_size(11.5)
                        .font_medium()
                        .text_color(p.amber_ink)
                        .whitespace_nowrap(),
                ),
        );
    }

    hdr_right = hdr_right.child(rolling_number_el(
        ui,
        pct_readout_eid(base),
        pct_f,
        0,
        "%",
        12.5,
        kui_ui::FontWeight.SemiBold,
        if over_threshold { p.amber_ink } else { p.ink },
    ));

    kui_ui::div(ui)
        .w_full()
        .mb(11.0)
        .flex_row()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(hdr_left)
        .child(hdr_right)
}

fn build_empty_body(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    rm: bool,
) -> kui_ui::El {
    let cta = cc_pro_btn(
        ui,
        seed_ctx_eid(base),
        kui::tr(ui, "Load session context", "加载会话上下文"),
        false,
        kui::ProIcon.Sparkles,
        kui::ProBtnStyle.Secondary,
        false,
        rm,
        p,
    );

    kui_ui::div(ui)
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
                .child(kui::pro_icon(ui, kui::ProIcon.Memory, 18.0, p.muted)),
        )
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "Empty context window", "上下文窗口为空"))
                .text_size(14.0)
                .font_medium()
                .text_color(p.ink),
        )
        .child(
            kui_ui::text_el(
                ui,
                kui::tr(
                    ui,
                    "Add system instructions, files, or turns to inspect slice usage and compaction.",
                    "载入系统提示词、文件或对话轮次即可观察上下文占用与摘要压缩。",
                ),
            )
            .max_w(320.0)
            .text_size(13.0)
            .line_height(19.0)
            .text_color(p.muted)
            .text_center(),
        )
        .child(kui_ui::div(ui).pt(4.0).child(cta))
}

// --- Main Render Entry Point (1:1 Rust Parity) ---

fn render(st: ContextCompaction&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();
    if st.started_at < 0.0 {
        st.started_at = now;
    }

    let base = root_eid(st.id_str);
    let lb_eid = listbox_eid(base);
    let eid_compact = compact_btn_eid(base);
    let eid_turn = add_turn_btn_eid(base);
    let eid_reset = reset_btn_eid(base);
    let eid_seed = seed_ctx_eid(base);

    // 1. Handle empty-state CTA before branch return
    if (st.empty || st.entries.len == 0) && ui.was_clicked(eid_seed) {
        st.empty = false;
        st.entries = default_entries();
        st.initial_entries = st.entries;
        st.retired_entries.resize(0);
    }

    // 2. Advance shimmer timer -> transition smoothly into folded summary!
    if st.compacting {
        if st.compacting_started_at < 0.0 {
            st.compacting_started_at = now;
        }
        let elapsed = (now - st.compacting_started_at) as f32;
        if rm || elapsed >= SHIMMER_PHASE_SECS {
            let _ = finish_compaction(st);
        } else {
            ui.request_animation_frame();
        }
    } else if !rm && st.loading {
        ui.request_animation_frame();
    }

    // 3. Process pointer & keyboard interactions when active (non-loading, non-empty)
    if !st.loading && !st.empty && st.entries.len > 0 {
        if ui.was_clicked(eid_compact) {
            if start_compact(st, ui) && st.compacting {
                ui.request_animation_frame();
            }
        }
        if ui.was_clicked(eid_turn) {
            append_sample_turn(st);
        }
        if ui.was_clicked(eid_reset) && list_has_summary(st.entries) {
            reset_context(st);
        }

        let hov_row, hov_seg, clicked_row, any_row_focused = scan_pointer_targets(ui, base, st.entries);
        let list_focused = ui.is_focused(lb_eid) || ui.is_focused(base) || any_row_focused;

        // Pointer hover updates (meter <-> row two-way synchronization)
        if hov_row >= 0 {
            st.hovered_id = st.entries[hov_row].id;
            st.has_hovered = true;
            st.focused_idx = hov_row;
            st.pointer_hovered = true;
        } else if hov_seg >= 0 {
            st.hovered_id = st.entries[hov_seg].id;
            st.has_hovered = true;
            st.pointer_hovered = true;
        } else if st.pointer_hovered {
            st.has_hovered = false;
            st.hovered_id.resize(0);
            st.pointer_hovered = false;
        }

        // Keyboard navigation on `entries-listbox` (`Up`, `Down`, `Home`, `End`, `Return`, `Space`, `Escape`)
        let key_down = ui.key_pressed_named("Down") || ui.key_pressed_named("ArrowDown");
        let key_up = ui.key_pressed_named("Up") || ui.key_pressed_named("ArrowUp");
        let key_home = ui.key_pressed_named("Home");
        let key_end = ui.key_pressed_named("End");
        let key_activate = ui.key_pressed_named("Return")
            || ui.key_pressed_named("Enter")
            || ui.key_pressed_named("Space")
            || ui.key_pressed_named(" ");
        let key_esc = ui.key_pressed_named("Escape");

        let count = st.entries.len;
        if list_focused && count > 0 {
            let cur = if st.focused_idx < 0 { 0 } else { min(st.focused_idx, count - 1) };
            if key_down {
                let next = min(cur + 1, count - 1);
                st.focused_idx = next;
                st.hovered_id = st.entries[next].id;
                st.has_hovered = true;
                st.pointer_hovered = false;
            } else if key_up {
                let prev = max(0, cur - 1);
                st.focused_idx = prev;
                st.hovered_id = st.entries[prev].id;
                st.has_hovered = true;
                st.pointer_hovered = false;
            } else if key_home {
                st.focused_idx = 0;
                st.hovered_id = st.entries[0].id;
                st.has_hovered = true;
                st.pointer_hovered = false;
            } else if key_end {
                let last = count - 1;
                st.focused_idx = last;
                st.hovered_id = st.entries[last].id;
                st.has_hovered = true;
                st.pointer_hovered = false;
            } else if key_activate {
                let target_id = st.entries[cur].id;
                if st.has_expanded && bytes_eq(st.expanded_id, target_id) {
                    st.has_expanded = false;
                    st.expanded_id.resize(0);
                } else {
                    st.expanded_id = target_id;
                    st.has_expanded = true;
                }
            } else if key_esc && st.has_expanded {
                st.has_expanded = false;
                st.expanded_id.resize(0);
            }
        }

        // Mouse click on expandable row toggles single `expanded_id`; non-expandable rows do not toggle or stick.
        if clicked_row >= 0 && !(list_focused && key_activate) {
            let entry = st.entries[clicked_row];
            let is_expandable = entry.apps.len > 0 || entry.kind == ContextEntryKind.Summary;
            if is_expandable {
                if st.has_expanded && bytes_eq(st.expanded_id, entry.id) {
                    st.has_expanded = false;
                    st.expanded_id.resize(0);
                } else {
                    st.expanded_id = entry.id;
                    st.has_expanded = true;
                }
            }
        }
    }

    // 4. Compute current window totals & visual surface tokens
    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1e) } else { kui_ui::rgb(0xffffff) };
    let card_border = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.10) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.075) };

    let used = sum_entry_tokens(st.entries);
    let safe_limit: i64 = max(1, st.limit);
    let pct_f = max(0.0, min(100.0, ((used as f64) / safe_limit) * 100.0));
    let over_threshold = ((used as f32) / safe_limit) >= st.threshold;
    let is_compacting = st.compacting;

    let header = build_header(ui, p, base, st, pct_f, over_threshold, is_compacting);

    // 5. Loading skeleton state (Rust L609-636)
    if st.loading {
        let phase = if rm { 0.5 } else { frac_f32(((now - st.started_at) as f32) * 0.9) };
        let loading_card = kui_ui::div(ui)
            .id_u64(loading_eid(base))
            .busy(true)
            .w_full()
            .max_w(490.0)
            .p(16.0)
            .rounded(12.0)
            .bg(card_bg)
            .border_1()
            .border_color(card_border)
            .shadow(cc_card_shadow(p.dark))
            .flex_col()
            .gap(10.0)
            .child(header)
            .child(skeleton_bar_full(ui, p, 8.0, 3.0, phase, rm))
            .child(skeleton_bar_full(ui, p, 26.0, 6.0, phase + 0.15, rm))
            .child(skeleton_bar_full(ui, p, 26.0, 6.0, phase + 0.30, rm))
            .child(skeleton_bar_full(ui, p, 26.0, 6.0, phase + 0.45, rm));

        return kui_ui::div(ui)
            .id_u64(base)
            .w_full()
            .flex_row()
            .justify_center()
            .child(loading_card);
    }

    // 6. Empty state (Rust L638-678)
    if st.empty || st.entries.len == 0 {
        let empty_card = kui_ui::div(ui)
            .id_u64(card_eid(base))
            .w_full()
            .max_w(490.0)
            .p(16.0)
            .rounded(12.0)
            .bg(card_bg)
            .border_1()
            .border_color(card_border)
            .shadow(cc_card_shadow(p.dark))
            .flex_col()
            .child(header)
            .child(build_empty_body(ui, p, base, rm));

        return kui_ui::div(ui)
            .id_u64(base)
            .w_full()
            .flex_row()
            .justify_center()
            .child(empty_card);
    }

    // 7. Resolve active synchronized highlight (`hovered_id.or_else(focused_idx)`)
    var has_active = false;
    var active_id: u8[..48] = [];
    if st.has_hovered && st.hovered_id.len > 0 {
        has_active = true;
        active_id = st.hovered_id;
    } else if st.focused_idx >= 0 && st.focused_idx < st.entries.len {
        has_active = true;
        active_id = st.entries[st.focused_idx].id;
    }

    // 8. Top Responsive Interactive Segmented Meter + Dashed Amber Auto-Compact Mark
    let meter = render_segmented_meter(
        ui,
        p,
        base,
        st.entries,
        st.retired_entries,
        used,
        st.limit,
        st.threshold,
        has_active,
        active_id,
    );

    // 9. Metadata line (`164.8K of 200K` | `35.2K left · compacts at 160K`)
    let left_tokens = max(0, st.limit - used);
    let threshold_tokens = floor((st.limit as f64) * st.threshold + 0.5) as i64;
    let saved_tokens = sum_saved_tokens(st.entries);

    let lim_fmt = format_tokens_compact(st.limit);
    let left_fmt = format_tokens_compact(left_tokens);
    let saved_fmt = format_tokens_compact(saved_tokens);
    let thresh_fmt = format_tokens_compact(threshold_tokens);

    var of_buf: u8[..32] = [];
    format(of_buf, kui::tr(ui, "of", "/"), " ", lim_fmt);

    var right_meta: u8[..96] = [];
    let zh = is_zh(ui);
    if saved_tokens > 0 {
        if zh {
            format(right_meta, "剩余 ", left_fmt, " · 已节省 ", saved_fmt);
        } else {
            format(right_meta, left_fmt, " left · saved ", saved_fmt);
        }
    } else if zh {
        format(right_meta, "剩余 ", left_fmt, " · ", thresh_fmt, " 自动压缩");
    } else {
        format(right_meta, left_fmt, " left · compacts at ", thresh_fmt);
    }

    let meta_left = el_items_baseline(
        kui_ui::div(ui)
            .flex_none()
            .flex_row()
            .gap(4.0)
            .child(rolling_number_el(
                ui,
                used_k_num_eid(base),
                used / 1000.0,
                1,
                "K",
                12.0,
                kui_ui::FontWeight.SemiBold,
                p.ink,
            ))
            .child(
                kui_ui::text_el(ui, of_buf)
                    .text_size(12.0)
                    .text_color(p.muted)
                    .whitespace_nowrap(),
            ),
    );

    let meta_row = kui_ui::div(ui)
        .w_full()
        .mt(4.0)
        .mb(10.0)
        .flex_row()
        .items_center()
        .justify_between()
        .gap(10.0)
        .child(meta_left)
        .child(
            kui_ui::div(ui)
                .min_w_0()
                .flex_shrink(1.0)
                .overflow_hidden()
                .child(kui::pro_swap_label(
                    ui,
                    right_meta_eid(base),
                    right_meta,
                    12.0,
                    if saved_tokens > 0 { p.green_ink } else { p.muted },
                    false,
                )),
        );

    // 10. Ordered Entry List (expands freely, `mx(-6)`, `Role.ListBox`, keyboard nav + focus ring)
    let model_seed: const u8[:] = if st.has_model && st.model.len > 0 { st.model } else { "claude" };
    let rows_col_base = kui_ui::div(ui)
        .ml(-6.0)
        .mr(-6.0)
        .flex_col()
        .gap(1.0);
    let rows_col = append_entry_rows(
        rows_col_base,
        ui,
        p,
        base,
        st.entries,
        st.compacting_ids,
        st.retired_entries.len,
        model_seed,
        has_active,
        active_id,
        st.has_expanded,
        st.expanded_id,
        rm,
    );

    let list_section = kui_ui::div(ui)
        .id_u64(lb_eid)
        .role(kgpui::Role.ListBox)
        .aria_label(kui::tr(ui, "Entries in the context", "上下文窗口条目列表"))
        .tab_index(0)
        .w_full()
        .rounded(6.0)
        .focus_ring(p.focus)
        .flex_col()
        .child(rows_col);

    // 11. Footer Legend & `Reset` (presence-gated on `has_summary`) / `+ Turn` / `Compact now`
    let comp_ids = compute_compactable_ids(st.entries);
    let can_compact = !is_compacting && comp_ids.len > 0;
    let has_summary = list_has_summary(st.entries);
    let reset_amt = kui::pro_phase(ui, reset_pres_eid(base), has_summary, 0.18, 0.14);

    var btns = kui_ui::div(ui)
        .flex_none()
        .flex_row()
        .items_center()
        .gap(6.0);

    if has_summary || reset_amt > 0.003 {
        let reset_btn = cc_pro_btn(
            ui,
            eid_reset,
            kui::tr(ui, "Reset", "还原"),
            true,
            kui::ProIcon.Undo,
            kui::ProBtnStyle.Ghost,
            false,
            rm,
            p,
        );
        btns = btns.child(kui_ui::div(ui).flex_none().opacity(reset_amt).child(reset_btn));
    }

    let turn_btn = cc_pro_btn(
        ui,
        eid_turn,
        kui::tr(ui, "+ Turn", "+ 轮次"),
        false,
        kui::ProIcon.Sparkles,
        kui::ProBtnStyle.Secondary,
        false,
        rm,
        p,
    );

    let compact_lbl = if is_compacting {
        kui::tr(ui, "Compacting…", "压缩中…")
    } else {
        kui::tr(ui, "Compact now", "立即压缩")
    };
    let compact_btn = cc_pro_btn(
        ui,
        eid_compact,
        compact_lbl,
        true,
        kui::ProIcon.Sparkles,
        kui::ProBtnStyle.Primary,
        true,
        rm,
        p,
    );

    btns = btns
        .child(turn_btn)
        .child(
            kui_ui::div(ui)
                .flex_none()
                .opacity(if can_compact { 1.0 } else { 0.45 })
                .child(compact_btn),
        );

    let footer = kui_ui::div(ui)
        .w_full()
        .mt(8.0)
        .pt(9.0)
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
                .gap(10.0)
                .child(swatch_key(ui, p, p.pink, kui::tr(ui, "You", "用户")))
                .child(swatch_key(ui, p, p.blue, kui::tr(ui, "Agent", "智能体")))
                .child(swatch_key(ui, p, p.teal, kui::tr(ui, "Tools", "工具")))
                .child(swatch_key(ui, p, p.purple, kui::tr(ui, "Files", "文件")))
                .child(swatch_key(ui, p, p.green, kui::tr(ui, "Summary", "摘要"))),
        )
        .child(btns);

    // 12. Embeddable Card (max_w 490, p 16, card shadow, NO full-page viewport wrapper!)
    let card = kui_ui::div(ui)
        .id_u64(card_eid(base))
        .w_full()
        .max_w(490.0)
        .p(16.0)
        .rounded(12.0)
        .bg(card_bg)
        .border_1()
        .border_color(card_border)
        .shadow(cc_card_shadow(p.dark))
        .flex_col()
        .child(header)
        .child(meter)
        .child(meta_row)
        .child(list_section)
        .child(footer);

    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .flex_row()
        .justify_center()
        .child(card)
}

// Legacy argument-order compatibility overload.
fn render(ui: kui_ui::Ui&, st: ContextCompaction&) -> kui_ui::El {
    render(st, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: ContextCompaction[>..] = [];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("context-compaction"); }
    buf48(str("context-compaction-", slot))
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let _slot_idx = slot;
    while previews.len <= _slot_idx { previews.push(ContextCompaction {}); }
    let cc .= previews[_slot_idx];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        cc = new(sid);
    }
    cc.render(ui)
}
