// ContextMap — Living 2D squarified treemap of an agent's context window with gliding Slide tiles,
// tactile press-in physics, floating inspector popover, profile switcher, and Before | After compaction.
// 1:1 source-level, visual, layout, motion, responsive, keyboard, and interaction pure-K port of upstream KUI:
//   - registry/src/components/context_map.rs (commit 1bc549e)
//   - apps/story/src/extra_story/affect_pro.rs (L1087-1095)

namespace kui_context_map;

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

const TREEMAP_MARK_SVG: const u8[:] = "<rect x=\"1.8\" y=\"1.8\" width=\"7\" height=\"12.4\" rx=\"1.6\" fill=\"currentColor\"></rect><rect x=\"10\" y=\"1.8\" width=\"4.2\" height=\"6\" rx=\"1.4\" fill=\"currentColor\" fill-opacity=\"0.6\"></rect><rect x=\"10\" y=\"9\" width=\"4.2\" height=\"5.2\" rx=\"1.4\" fill=\"currentColor\" fill-opacity=\"0.35\"></rect>";
const CHEV_DOWN_SVG: const u8[:] = "<path d=\"m3.5 4.75 2.5 2.5 2.5-2.5\" stroke=\"currentColor\" stroke-width=\"1.4\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>";

const MAP_W: f32 = 676.0;
const MAP_H: f32 = 264.0;
const TILE_GAP: f32 = 3.0;

const MAX_BLOCKS: i64 = 24;
const MAX_RECTS: i64 = 25;
const MAX_PROFILES: i64 = 6;
const MAX_ITEMS: i64 = 8;
const MAX_EVENTS: i64 = 24;

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:context_map:slot0",  "demo:context_map:slot1",
    "demo:context_map:slot2",  "demo:context_map:slot3",
    "demo:context_map:slot4",  "demo:context_map:slot5",
    "demo:context_map:slot6",  "demo:context_map:slot7",
    "demo:context_map:slot8",  "demo:context_map:slot9",
    "demo:context_map:slot10", "demo:context_map:slot11",
    "demo:context_map:slot12", "demo:context_map:slot13",
    "demo:context_map:slot14", "demo:context_map:slot15",
];

// --- ElementId Helpers (matching pro_eid(&self.id, ...) in context_map.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn root_eid(id_str: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id_str.len > 0 { id_str } else { "context-map" })
}

fn loading_eid(base: u64) -> u64 { eid_key(base, "loading") }
fn empty_eid(base: u64) -> u64 { eid_key(base, "empty") }
fn restore_map_eid(base: u64) -> u64 { eid_key(base, "restore-map") }
fn agent_dropdown_btn_eid(base: u64) -> u64 { eid_key(base, "agent-dropdown-btn") }
fn prof_menu_pop_eid(base: u64) -> u64 { eid_key(base, "prof-menu-pop") }
fn prof_menu_card_eid(base: u64) -> u64 { eid_key(base, "prof-menu-card") }
fn ba_switch_eid(base: u64) -> u64 { eid_key(base, "before-after-switch") }
fn view_before_eid(base: u64) -> u64 { eid_key(base, "view-before") }
fn view_after_eid(base: u64) -> u64 { eid_key(base, "view-after") }
fn add_turn_btn_eid(base: u64) -> u64 { eid_key(base, "map-add-turn") }
fn compact_btn_eid(base: u64) -> u64 { eid_key(base, "map-compact-btn") }
fn reset_btn_eid(base: u64) -> u64 { eid_key(base, "map-reset-btn") }
fn used_num_eid(base: u64) -> u64 { eid_key(base, "map-used-num") }
fn pct_num_eid(base: u64) -> u64 { eid_key(base, "map-pct-num") }
fn treemap_surface_eid(base: u64) -> u64 { eid_key(base, "treemap-surface") }
fn tile_free_eid(base: u64) -> u64 { eid_key(base, "tile-free") }
fn tile_insp_pop_eid(base: u64) -> u64 { eid_key(base, "tile-insp-pop") }
fn tile_insp_card_eid(base: u64) -> u64 { eid_key(base, "tile-insp-card") }
fn tile_insp_vtx_eid(base: u64) -> u64 { eid_key(base, "tile-insp-vtx") }
fn insp_tok_rn_eid(base: u64) -> u64 { eid_key(base, "insp-tok-rn") }
fn insp_share_rn_eid(base: u64) -> u64 { eid_key(base, "insp-share-rn") }
fn insp_share_bar_eid(base: u64) -> u64 { eid_key(base, "insp-share-bar") }
fn insp_pin_chk_eid(base: u64) -> u64 { eid_key(base, "insp-pin-chk") }
fn fates_vtx_eid(base: u64) -> u64 { eid_key(base, "fates-vtx") }
fn fate_sum_rn_eid(base: u64) -> u64 { eid_key(base, "fate-sum-rn") }
fn fate_drop_rn_eid(base: u64) -> u64 { eid_key(base, "fate-drop-rn") }
fn fate_saved_chk_eid(base: u64) -> u64 { eid_key(base, "fate-saved-chk") }
fn fate_saved_rn_eid(base: u64) -> u64 { eid_key(base, "fate-saved-rn") }

fn prof_opt_eid(base: u64, idx: i64) -> u64 {
    eid_key(base, str("prof-opt-", idx))
}

fn prof_chk_eid(base: u64, idx: i64) -> u64 {
    eid_key(base, str("prof-chk-", idx))
}

fn tile_eid(base: u64, block_id: const u8[:]) -> u64 {
    eid_key(base, str("tile-", block_id))
}

fn tile_strike_eid(base: u64, block_id: const u8[:]) -> u64 {
    eid_key(base, str("tile-strike-", block_id))
}

fn tile_op_eid(base: u64, block_id: const u8[:]) -> u64 {
    eid_key(tile_eid(base, block_id), "top")
}

fn tile_hot_eid(base: u64, block_id: const u8[:]) -> u64 {
    eid_key(tile_eid(base, block_id), "thot")
}

fn tile_prs_eid(base: u64, block_id: const u8[:]) -> u64 {
    eid_key(tile_eid(base, block_id), "tprs")
}

fn tile_chk_eid(base: u64, block_id: const u8[:]) -> u64 {
    eid_key(tile_eid(base, block_id), "tchk")
}

fn tile_rn_eid(base: u64, block_id: const u8[:]) -> u64 {
    eid_key(tile_eid(base, block_id), "trn")
}

// --- UTF-8 Safe Bounded Buffer, String & Math Helpers ---

fn utf8_clip(src: const u8[:], cap: i64) -> i64 {
    var n = min(src.len, cap);
    while n > 0 && n < src.len && (src[n] & 0xc0) == 0x80 {
        n -= 1;
    }
    n
}

fn buf28(src: const u8[:]) -> u8[..28] {
    var out: u8[..28] = [];
    let n = utf8_clip(src, 28);
    if n > 0 { out.append(src[0..n]); }
    out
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

fn buf80(src: const u8[:]) -> u8[..80] {
    var out: u8[..80] = [];
    let n = utf8_clip(src, 80);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf144(src: const u8[:]) -> u8[..144] {
    var out: u8[..144] = [];
    let n = utf8_clip(src, 144);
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

fn cm_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.055), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

// --- Public Data Types, Constructors & Builders (1:1 Rust Parity) ---

// Semantic kind of a `ContextBlock` tile inside `ContextMap`.
enum ContextBlockKind {
    System,
    Tools,
    Memory,
    File,
    Chat,
    Result,
    Summary,
    Free,
}

struct BlockColors {
    bg: kgpui::Hsla,
    edge: kgpui::Hsla,
    ink: kgpui::Hsla,
}

fn kind_colors(kind: ContextBlockKind, p: kui::ProPalette) -> BlockColors {
    match kind {
        System => BlockColors {
            bg: if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.07) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.05) },
            edge: if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.15) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.12) },
            ink: p.text,
        },
        Tools => BlockColors {
            bg: p.cyan.opacity(if p.dark { 0.16 } else { 0.10 }),
            edge: p.cyan.opacity(0.36),
            ink: if p.dark { p.cyan } else { kui_ui::rgb(0x08658c) },
        },
        Memory => BlockColors {
            bg: p.purple.opacity(if p.dark { 0.18 } else { 0.11 }),
            edge: p.purple.opacity(0.38),
            ink: p.purple,
        },
        File => BlockColors {
            bg: p.accent_soft,
            edge: p.blue.opacity(0.34),
            ink: p.accent_info,
        },
        Chat => BlockColors {
            bg: p.pink.opacity(if p.dark { 0.15 } else { 0.09 }),
            edge: p.pink.opacity(0.34),
            ink: p.pink,
        },
        Result => BlockColors {
            bg: p.orange.opacity(if p.dark { 0.17 } else { 0.13 }),
            edge: p.orange.opacity(0.40),
            ink: p.amber_ink,
        },
        Summary => BlockColors {
            bg: p.green_soft,
            edge: p.green.opacity(0.40),
            ink: p.green_ink,
        },
        Free => BlockColors {
            bg: kgpui::transparent_black(),
            edge: p.line_strong,
            ink: p.muted,
        },
    }
}

fn kind_label(ui: const kui_ui::Ui&, kind: ContextBlockKind) -> const u8[:] {
    match kind {
        System => kui::tr(ui, "System", "系统提示"),
        Tools => kui::tr(ui, "Tools", "工具定义"),
        Memory => kui::tr(ui, "Memory", "记忆库"),
        File => kui::tr(ui, "File", "源码文件"),
        Chat => kui::tr(ui, "Chat", "对话轮次"),
        Result => kui::tr(ui, "Tool result", "执行结果"),
        Summary => kui::tr(ui, "Summary", "压缩摘要"),
        Free => kui::tr(ui, "Free space", "剩余可用"),
    }
}

// Which side of a compaction snapshot `ContextMap` displays.
enum CompactionView {
    Before,
    After,
}

// Compaction fate tag shown when inspecting `CompactionView.Before`.
enum BlockFate {
    None,
    Kept,
    Summarized,
    Dropped,
    Summary,
}

// One context segment rendered as a proportional 2D tile in `ContextMap`.
struct ContextBlock {
    id: u8[..48] = [],
    label: u8[..80] = [],
    label_zh: u8[..80] = [],
    has_label_zh: bool = false,
    kind: ContextBlockKind = ContextBlockKind.System,
    tokens: i64 = 0,
    detail: u8[..144] = [],
    detail_zh: u8[..144] = [],
    has_detail: bool = false,
    has_detail_zh: bool = false,
    app: u8[..32] = [],
    has_app: bool = false,
    items: u8[..28][..8] = [],
}

// Create a `ContextBlock` with `id`, `label`, `kind`, and `tokens` (1:1 Rust `ContextBlock::new`).
fn block_new(
    id: const u8[:],
    label: const u8[:],
    kind: ContextBlockKind,
    tokens: i64,
) -> ContextBlock {
    ContextBlock {
        id: buf48(id),
        label: buf80(label),
        label_zh: [],
        has_label_zh: false,
        kind: kind,
        tokens: max(0, tokens),
        detail: [],
        detail_zh: [],
        has_detail: false,
        has_detail_zh: false,
        app: [],
        has_app: false,
        items: [],
    }
}

fn new(
    id: const u8[:],
    label: const u8[:],
    kind: ContextBlockKind,
    tokens: i64,
) -> ContextBlock {
    block_new(id, label, kind, tokens)
}

// Compatibility 7-arg overload matching legacy K callers.
fn block_new(
    id: const u8[:],
    label: const u8[:],
    label_zh: const u8[:],
    kind: ContextBlockKind,
    tokens: i64,
    detail: const u8[:],
    detail_zh: const u8[:],
) -> ContextBlock {
    var out = block_new(id, label, kind, tokens);
    if label_zh.len > 0 {
        out = with_label_zh(out, label_zh);
    }
    if detail.len > 0 {
        out = with_detail(out, detail, detail_zh);
    }
    out
}

// Set localized Chinese tile heading (`ContextBlock::with_label_zh`).
fn with_label_zh(blk: ContextBlock, label_zh: const u8[:]) -> ContextBlock {
    var out = blk;
    out.label_zh = buf80(label_zh);
    out.has_label_zh = label_zh.len > 0;
    out
}

// Attach a provenance or timing subtitle (`ContextBlock::with_detail`).
fn with_detail(blk: ContextBlock, detail: const u8[:], detail_zh: const u8[:] = "") -> ContextBlock {
    var out = blk;
    out.detail = buf144(detail);
    out.has_detail = detail.len > 0;
    out.detail_zh = buf144(detail_zh);
    out.has_detail_zh = detail_zh.len > 0;
    out
}

// Set optional leading app logo key (`ContextBlock::with_app`).
fn with_app(blk: ContextBlock, app: const u8[:]) -> ContextBlock {
    var out = blk;
    out.app = buf32(app);
    out.has_app = app.len > 0;
    out
}

// Attach sub-items listed inside the tile inspector popover (`ContextBlock::with_items`).
fn with_items(blk: ContextBlock, items: const (const u8[:])[:]) -> ContextBlock {
    var out = blk;
    out.items.resize(0);
    var idx: i64 = 0;
    while idx < items.len && out.items.len < MAX_ITEMS {
        out.items.push(buf28(items[idx]));
        idx += 1;
    }
    out
}

fn block_display_label(b: const ContextBlock&, ui: const kui_ui::Ui&) -> const u8[:] {
    if b.has_label_zh && is_zh(ui) {
        return b.label_zh;
    }
    b.label
}

fn block_display_detail(b: const ContextBlock&, ui: const kui_ui::Ui&) -> const u8[:] {
    if !b.has_detail { return ""; }
    if b.has_detail_zh && is_zh(ui) {
        return b.detail_zh;
    }
    b.detail
}

// Switchable agent context profile in `ContextMap`.
struct ContextAgentProfile {
    id: u8[..48] = [],
    name: u8[..64] = [],
    name_zh: u8[..64] = [],
    has_name_zh: bool = false,
    model: u8[..48] = [],
    provider: u8[..32] = [],
    limit: i64 = 200000,
    blocks: ContextBlock[..24] = [],
}

// Create a `ContextAgentProfile` (1:1 Rust `ContextAgentProfile::new`, `limit` clamped `>= 1_000`).
fn profile_new(
    id: const u8[:],
    name: const u8[:],
    model: const u8[:],
    provider: const u8[:],
    limit: i64,
    blocks: const ContextBlock[:],
) -> ContextAgentProfile {
    var blks: ContextBlock[..24] = [];
    var idx: i64 = 0;
    while idx < blocks.len && blks.len < MAX_BLOCKS {
        blks.push(blocks[idx]);
        idx += 1;
    }
    ContextAgentProfile {
        id: buf48(id),
        name: buf64(name),
        name_zh: [],
        has_name_zh: false,
        model: buf48(model),
        provider: buf32(provider),
        limit: max(1000, limit),
        blocks: blks,
    }
}

fn new(
    id: const u8[:],
    name: const u8[:],
    model: const u8[:],
    provider: const u8[:],
    limit: i64,
    blocks: const ContextBlock[:],
) -> ContextAgentProfile {
    profile_new(id, name, model, provider, limit, blocks)
}

// Set localized Chinese profile name (`ContextAgentProfile::with_name_zh`).
fn with_name_zh(prof: ContextAgentProfile, name_zh: const u8[:]) -> ContextAgentProfile {
    var out = prof;
    out.name_zh = buf64(name_zh);
    out.has_name_zh = name_zh.len > 0;
    out
}

fn profile_display_name(prof: const ContextAgentProfile&, ui: const kui_ui::Ui&) -> const u8[:] {
    if prof.has_name_zh && is_zh(ui) {
        return prof.name_zh;
    }
    prof.name
}

// Typed events emitted by `ContextMap` (1:1 Rust `ContextMapEvent`).
enum ContextMapEvent {
    TileSelected {
        has_tile: bool,
        tile: ContextBlock,
    },
    AgentChanged {
        agent_id: u8[..48],
    },
    ViewChanged {
        view: CompactionView,
    },
    TurnAdded {
        tile: ContextBlock,
    },
    Compacted {
        before_tokens: i64,
        after_tokens: i64,
        summarized_count: i64,
    },
    Reset,
}

// Computed 2D tile bounds inside a squarified treemap.
struct TreemapRect {
    id: u8[..48] = [],
    x: f32 = 0.0,
    y: f32 = 0.0,
    w: f32 = 0.0,
    h: f32 = 0.0,
}

struct WeightedItem {
    id: u8[..48] = [],
    area: f32 = 0.0,
}

fn weighted_item(id: const u8[:], area: f32) -> WeightedItem {
    WeightedItem {
        id: buf48(id),
        area: area,
    }
}

struct TileBoundsAnim {
    tx: f32 = 0.0,
    ty: f32 = 0.0,
    tw: f32 = 0.0,
    th: f32 = 0.0,
}

struct CompactionRecord {
    active: bool = false,
    before_blocks: ContextBlock[..24] = [],
    summarized_ids: u8[..48][..24] = [],
    dropped_ids: u8[..48][..24] = [],
    before_used: i64 = 0,
    after_used: i64 = 0,
}

// --- Token Formatting & Default Profiles (1:1 Rust L1989-2101) ---

fn fmt_tok(tokens_in: i64, lower_k: bool = false) -> u8[..24] {
    let tokens = max(0, tokens_in);
    var out: u8[..24] = [];
    if tokens < 1000 {
        format(out, tokens);
        return out;
    }
    let k_sym: const u8[:] = if lower_k { "k" } else { "K" };
    let tenths = (tokens + 50) / 100;
    let whole = tenths / 10;
    let frac = tenths % 10;
    if frac == 0 {
        format(out, whole, k_sym);
    } else {
        format(out, whole, ".", frac, k_sym);
    }
    out
}

fn default_profiles() -> ContextAgentProfile[..6] {
    var profs: ContextAgentProfile[..6] = [];

    // Profile 0: Checkout fixer (Claude Opus 5.5 · 200k)
    var b0: ContextBlock[..24] = [];
    b0.push(
        block_new("system", "System prompt", ContextBlockKind.System, 6400)
            .with_label_zh("系统提示词")
            .with_detail(
                "Core coding conventions & repo rules",
                "核心代码规范与仓库约束",
            ),
    );
    let tool_items: (const u8[:])[4] = ["bash", "read_file", "edit_file", "github_pr"];
    b0.push(
        block_new("tools", "Tool definitions", ContextBlockKind.Tools, 14800)
            .with_label_zh("工具与插件定义")
            .with_items(tool_items),
    );
    b0.push(
        block_new("memory", "Project memory", ContextBlockKind.Memory, 7600)
            .with_label_zh("项目记忆")
            .with_detail(
                "Pinned Stripe webhook invariants",
                "已固定的 Stripe 幂等不变量备忘",
            ),
    );
    b0.push(
        block_new("f-cart", "cart.ts", ContextBlockKind.File, 22400).with_detail(
            "src/cart/cart.ts · Read at 0:04 · 418 lines",
            "src/cart/cart.ts · 0:04 读入 · 共 418 行",
        ),
    );
    b0.push(
        block_new("f-spec", "checkout.spec.ts", ContextBlockKind.File, 12200).with_detail(
            "tests/checkout.spec.ts · Read at 0:09 · 210 lines",
            "tests/checkout.spec.ts · 0:09 读入 · 共 210 行",
        ),
    );
    b0.push(
        block_new("chat", "Chat · 14 turns", ContextBlockKind.Chat, 38000)
            .with_label_zh("多轮对话 · 14 轮")
            .with_detail(
                "Debugging cent-rounding mismatch across tax tiers",
                "定位跨税率分币四舍五入偏差的对话记录",
            ),
    );
    b0.push(
        block_new("res-vitest", "Test run · 20×", ContextBlockKind.Result, 24600)
            .with_label_zh("测试输出 · 20 组")
            .with_detail(
                "Vitest runner stdout & stack traces",
                "Vitest 标准输出与失败调用栈",
            ),
    );
    b0.push(
        block_new("res-grep", "rg rounding · 34 hits", ContextBlockKind.Result, 11200)
            .with_label_zh("代码检索 · 34 处命中")
            .with_detail(
                "Matched currency helpers across src/",
                "检索 src/ 下全部金额计算辅助函数",
            ),
    );

    profs.push(
        profile_new("checkout-fixer", "Checkout fixer", "Claude Opus 5.5", "claude", 200000, b0)
            .with_name_zh("结账修复智能体"),
    );

    // Profile 1: Docs researcher (GPT-6 Sol · 128k)
    var b1: ContextBlock[..24] = [];
    b1.push(
        block_new("system", "System prompt", ContextBlockKind.System, 4800)
            .with_label_zh("系统提示词"),
    );
    b1.push(
        block_new("tools", "Search & Notion MCP", ContextBlockKind.Tools, 11200)
            .with_label_zh("检索与 Notion 工具"),
    );
    b1.push(block_new("f-api", "docs/API_V3.md", ContextBlockKind.File, 26000));
    b1.push(
        block_new("chat", "Chat · 8 turns", ContextBlockKind.Chat, 19500)
            .with_label_zh("研究问答 · 8 轮"),
    );
    b1.push(
        block_new("res-crawl", "Fetched 12 spec pages", ContextBlockKind.Result, 18900)
            .with_label_zh("抓取 12 篇规范文档"),
    );

    profs.push(
        profile_new("docs-indexer", "Docs researcher", "GPT-6 Sol", "openai", 128000, b1)
            .with_name_zh("文档研究智能体"),
    );

    profs
}

// --- Order-Preserving Squarified Treemap Algorithm (1:1 Rust L304-432) ---

fn worst_aspect(items: const WeightedItem[:], start: i64, end_idx: i64, sum: f32, side: f32) -> f32 {
    if end_idx <= start || sum <= 0.0001 || side <= 0.0001 {
        return 340282346638528859811704183484516925440.0;
    }
    let s2 = sum * sum;
    let side2 = side * side;
    var worst: f32 = 0.0;
    var idx = start;
    while idx < end_idx {
        let area = max(0.0001, items[idx].area);
        let r1 = (side2 * area) / s2;
        let r2 = s2 / (side2 * area);
        let mx = max(r1, r2);
        if mx > worst { worst = mx; }
        idx += 1;
    }
    worst
}

// Compute an order-preserving squarified treemap layout over `(0, 0, width, height)`.
fn compute_squarified_treemap(items: const WeightedItem[:], width: f32, height: f32) -> TreemapRect[..25] {
    var out: TreemapRect[..25] = [];
    if items.len == 0 || width <= 1.0 || height <= 1.0 {
        return out;
    }

    var total_val: f32 = 0.0;
    var idx: i64 = 0;
    while idx < items.len {
        if items[idx].area > 0.0 {
            total_val += items[idx].area;
        }
        idx += 1;
    }
    if total_val <= 0.0001 {
        return out;
    }

    let total_area = width * height;
    var scaled: WeightedItem[..25] = [];
    idx = 0;
    while idx < items.len && scaled.len < MAX_RECTS {
        if items[idx].area > 0.0 {
            scaled.push(WeightedItem {
                id: items[idx].id,
                area: (items[idx].area / total_val) * total_area,
            });
        }
        idx += 1;
    }

    var cur_x: f32 = 0.0;
    var cur_y: f32 = 0.0;
    var rem_w: f32 = width;
    var rem_h: f32 = height;
    var pos: i64 = 0;

    while pos < scaled.len {
        if rem_w <= 0.5 || rem_h <= 0.5 {
            var tail = pos;
            while tail < scaled.len && out.len < MAX_RECTS {
                out.push(TreemapRect {
                    id: scaled[tail].id,
                    x: cur_x,
                    y: cur_y,
                    w: max(0.0, rem_w),
                    h: max(0.0, rem_h),
                });
                tail += 1;
            }
            break;
        }

        let short_side = max(1.0, min(rem_w, rem_h));
        var row_end = pos + 1;
        var row_sum = scaled[pos].area;
        var best_worst = worst_aspect(scaled, pos, row_end, row_sum, short_side);

        while row_end < scaled.len {
            let cand_sum = row_sum + scaled[row_end].area;
            let cand_worst = worst_aspect(scaled, pos, row_end + 1, cand_sum, short_side);
            if cand_worst <= best_worst {
                row_sum = cand_sum;
                best_worst = cand_worst;
                row_end += 1;
            } else {
                break;
            }
        }

        if rem_w >= rem_h {
            // Vertical strip on the left of width `strip_w = row_sum / rem_h`
            let strip_w = min(rem_w, row_sum / max(1.0, rem_h));
            var y_cursor = cur_y;
            var k = pos;
            while k < row_end && out.len < MAX_RECTS {
                let left_h = max(0.0, cur_y + rem_h - y_cursor);
                let tile_h = if k + 1 == row_end {
                    left_h
                } else {
                    min(left_h, scaled[k].area / max(1.0, strip_w))
                };
                out.push(TreemapRect {
                    id: scaled[k].id,
                    x: cur_x,
                    y: y_cursor,
                    w: strip_w,
                    h: tile_h,
                });
                y_cursor += tile_h;
                k += 1;
            }
            cur_x += strip_w;
            rem_w = max(0.0, rem_w - strip_w);
        } else {
            // Horizontal strip on the top of height `strip_h = row_sum / rem_w`
            let strip_h = min(rem_h, row_sum / max(1.0, rem_w));
            var x_cursor = cur_x;
            var k = pos;
            while k < row_end && out.len < MAX_RECTS {
                let left_w = max(0.0, cur_x + rem_w - x_cursor);
                let tile_w = if k + 1 == row_end {
                    left_w
                } else {
                    min(left_w, scaled[k].area / max(1.0, strip_h))
                };
                out.push(TreemapRect {
                    id: scaled[k].id,
                    x: x_cursor,
                    y: cur_y,
                    w: tile_w,
                    h: strip_h,
                });
                x_cursor += tile_w;
                k += 1;
            }
            cur_y += strip_h;
            rem_h = max(0.0, rem_h - strip_h);
        }

        pos = row_end;
    }
    out
}

// Public alias matching `squarified_treemap` API requirement.
fn squarified_treemap(items: const WeightedItem[:], width: f32, height: f32) -> TreemapRect[..25] {
    compute_squarified_treemap(items, width, height)
}

// --- Stateful Component Model & Public API (1:1 Rust Parity) ---

struct ContextMap {
    id_str: u8[..48] = [],
    title: u8[..64] = [],
    title_zh: u8[..64] = [],
    has_title_zh: bool = false,
    profiles: ContextAgentProfile[..6] = [],
    active_profile_idx: i64 = 0,
    blocks: ContextBlock[..24] = [],
    initial_blocks: ContextBlock[..24] = [],
    limit: i64 = 200000,
    compaction: CompactionRecord = CompactionRecord {},
    view: CompactionView = CompactionView.After,
    menu_open: bool = false,
    hovered_id: u8[..48] = [],
    has_hovered: bool = false,
    pointer_hovered: bool = false,
    pinned_id: u8[..48] = [],
    has_pinned: bool = false,
    focused_tile_id: u8[..48] = [],
    has_focused_tile: bool = false,
    filter_kind: ContextBlockKind = ContextBlockKind.System,
    has_filter_kind: bool = false,
    last_inspected_block: ContextBlock = ContextBlock {},
    has_last_inspected: bool = false,
    turn_seq: i64 = 0,
    loading: bool = false,
    empty: bool = false,
    started_at: f64 = -1.0,
    event_log: ContextMapEvent[..24] = [],
}

// Create a `ContextMap` preloaded with `"Checkout fixer"` (`200K` token window).
fn new(id: const u8[:] = "context-map") -> ContextMap {
    let profs = default_profiles();
    let first = profs[0];
    ContextMap {
        id_str: buf48(if id.len > 0 { id } else { "context-map" }),
        title: buf64("Context"),
        title_zh: buf64("上下文面积树图"),
        has_title_zh: true,
        profiles: profs,
        active_profile_idx: 0,
        blocks: first.blocks,
        initial_blocks: first.blocks,
        limit: first.limit,
        compaction: CompactionRecord {},
        view: CompactionView.After,
        menu_open: false,
        hovered_id: [],
        has_hovered: false,
        pointer_hovered: false,
        pinned_id: [],
        has_pinned: false,
        focused_tile_id: [],
        has_focused_tile: false,
        filter_kind: ContextBlockKind.System,
        has_filter_kind: false,
        last_inspected_block: ContextBlock {},
        has_last_inspected: false,
        turn_seq: 0,
        loading: false,
        empty: false,
        started_at: kui_ui::now_secs(),
        event_log: [],
    }
}

// Set tray heading (`"Context"` default). Clears `title_zh`, matching Rust.
fn with_title(st: ContextMap, title: const u8[:]) -> ContextMap {
    var out = st;
    out.title = buf64(title);
    out.title_zh.resize(0);
    out.has_title_zh = false;
    out
}

// Set localized Chinese tray heading.
fn with_title_zh(st: ContextMap, title_zh: const u8[:]) -> ContextMap {
    var out = st;
    out.title_zh = buf64(title_zh);
    out.has_title_zh = title_zh.len > 0;
    out
}

// Supply explicit `ContextBlock` tiles and token `limit` (clamped `>= 1_000`).
fn with_blocks(st: ContextMap, items: const ContextBlock[:], limit: i64) -> ContextMap {
    var out = st;
    out.blocks.resize(0);
    out.initial_blocks.resize(0);
    var idx: i64 = 0;
    while idx < items.len && out.blocks.len < MAX_BLOCKS {
        out.blocks.push(items[idx]);
        out.initial_blocks.push(items[idx]);
        idx += 1;
    }
    out.limit = max(1000, limit);
    out.compaction = CompactionRecord {};
    out.view = CompactionView.After;
    out.has_pinned = false;
    out.pinned_id.resize(0);
    out
}

// Configure switchable `ContextAgentProfile` presets.
fn with_profiles(st: ContextMap, profs: const ContextAgentProfile[:]) -> ContextMap {
    var out = st;
    out.profiles.resize(0);
    var idx: i64 = 0;
    while idx < profs.len && out.profiles.len < MAX_PROFILES {
        out.profiles.push(profs[idx]);
        idx += 1;
    }
    if out.profiles.len > 0 {
        let first = out.profiles[0];
        out.blocks = first.blocks;
        out.initial_blocks = first.blocks;
        out.limit = first.limit;
        out.active_profile_idx = 0;
    }
    out.compaction = CompactionRecord {};
    out.view = CompactionView.After;
    out.has_pinned = false;
    out.pinned_id.resize(0);
    out
}

// Show skeleton placeholder state.
fn with_loading(st: ContextMap, loading: bool) -> ContextMap {
    var out = st;
    out.loading = loading;
    out
}

// Show empty state when no blocks are loaded.
fn with_empty(st: ContextMap, empty: bool) -> ContextMap {
    var out = st;
    out.empty = empty;
    out
}

// Optional semantic kind filter for spotlight dimming.
fn with_filter_kind(st: ContextMap, kind: ContextBlockKind) -> ContextMap {
    var out = st;
    out.filter_kind = kind;
    out.has_filter_kind = true;
    out
}

fn clear_filter_kind(st: ContextMap&) {
    st.has_filter_kind = false;
}

fn push_event(st: ContextMap&, ev: ContextMapEvent) {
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

fn events(st: const ContextMap&) -> const ContextMapEvent[:] {
    st.event_log
}

fn drain_events(st: ContextMap&) -> ContextMapEvent[..24] {
    var out: ContextMapEvent[..24] = [];
    var idx: i64 = 0;
    while idx < st.event_log.len {
        out.push(st.event_log[idx]);
        idx += 1;
    }
    st.event_log.resize(0);
    out
}

// Return active post-compaction `ContextBlock` list.
fn blocks(st: const ContextMap&) -> const ContextBlock[:] {
    st.blocks
}

// Return current window limit in tokens.
fn limit(st: const ContextMap&) -> i64 {
    st.limit
}

// Return current `CompactionView` (`Before` or `After`).
fn view(st: const ContextMap&) -> CompactionView {
    st.view
}

fn sum_block_tokens(items: const ContextBlock[:]) -> i64 {
    var total: i64 = 0;
    var idx: i64 = 0;
    while idx < items.len {
        total += items[idx].tokens;
        idx += 1;
    }
    total
}

fn find_block_idx(items: const ContextBlock[:], target_id: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < items.len {
        if bytes_eq(items[idx].id, target_id) {
            return idx;
        }
        idx += 1;
    }
    -1
}

fn has_compactable_blocks(items: const ContextBlock[:]) -> bool {
    var idx: i64 = 0;
    while idx < items.len {
        if items[idx].kind == ContextBlockKind.Chat || items[idx].kind == ContextBlockKind.Result {
            return true;
        }
        idx += 1;
    }
    false
}

// Compute active used tokens for the currently displayed `CompactionView`.
fn displayed_used_tokens(st: const ContextMap&) -> i64 {
    if st.compaction.active && st.view == CompactionView.Before {
        return sum_block_tokens(st.compaction.before_blocks);
    }
    sum_block_tokens(st.blocks)
}

// Switch between `Before` and `After` compaction snapshots.
fn set_view(st: ContextMap&, next_view: CompactionView) {
    st.view = next_view;
    push_event(st, ContextMapEvent.ViewChanged { view: next_view });
}

// Append a new chat or tool-result block so tiles glide to accommodate the growing context (1:1 Rust L948-996).
fn add_turn(st: ContextMap&) {
    st.turn_seq += 1;
    let seq = st.turn_seq;
    st.view = CompactionView.After;
    let rem = seq % 3;

    if rem == 1 {
        var bid: u8[..48] = [];
        var en: u8[..80] = [];
        var zh: u8[..80] = [];
        format(bid, "res-turn-", seq);
        format(en, "Vitest run #", seq, " · 18 suites");
        format(zh, "Vitest 单测运行 #", seq);
        let blk = block_new(bid, en, ContextBlockKind.Result, 21400)
            .with_label_zh(zh)
            .with_detail(
                "Captured stdout & failing diff",
                "捕获测试标准输出与断言差异",
            );
        if st.blocks.len < MAX_BLOCKS {
            st.blocks.push(blk);
        }
        push_event(st, ContextMapEvent.TurnAdded { tile: blk });
        return;
    }

    if rem == 2 {
        var bid: u8[..48] = [];
        var en: u8[..80] = [];
        format(bid, "file-turn-", seq);
        format(en, "src/checkout/tax_", seq, ".ts");
        let blk = block_new(bid, en, ContextBlockKind.File, 16800)
            .with_detail(
                "Read full module into context",
                "已将完整模块读入上下文",
            );
        if st.blocks.len < MAX_BLOCKS {
            st.blocks.push(blk);
        }
        push_event(st, ContextMapEvent.TurnAdded { tile: blk });
        return;
    }

    // Grow existing chat block if present, or append a new chat turn
    var idx: i64 = 0;
    while idx < st.blocks.len {
        if st.blocks[idx].kind == ContextBlockKind.Chat {
            st.blocks[idx].tokens += 14200;
            let updated = st.blocks[idx];
            push_event(st, ContextMapEvent.TurnAdded { tile: updated });
            return;
        }
        idx += 1;
    }

    var bid: u8[..48] = [];
    format(bid, "chat-turn-", seq);
    let blk = block_new(bid, "Follow-up debugging turns", ContextBlockKind.Chat, 18400)
        .with_label_zh("后续调试对话轮次");
    if st.blocks.len < MAX_BLOCKS {
        st.blocks.push(blk);
    }
    push_event(st, ContextMapEvent.TurnAdded { tile: blk });
}

// Condense `Chat` and `Result` blocks into a green `Compacted summary` tile and enable `Before | After` (1:1 Rust L999-1084).
fn compact_context(st: ContextMap&) -> bool {
    var summarized_ids: u8[..48][..24] = [];
    var dropped_ids: u8[..48][..24] = [];
    var condensed_tokens: i64 = 0;

    var idx: i64 = 0;
    while idx < st.blocks.len {
        let blk = st.blocks[idx];
        if blk.kind == ContextBlockKind.Chat {
            if summarized_ids.len < MAX_BLOCKS {
                summarized_ids.push(blk.id);
            }
            condensed_tokens += blk.tokens;
        } else if blk.kind == ContextBlockKind.Result {
            if (idx % 2) == 0 {
                if summarized_ids.len < MAX_BLOCKS {
                    summarized_ids.push(blk.id);
                }
            } else {
                if dropped_ids.len < MAX_BLOCKS {
                    dropped_ids.push(blk.id);
                }
            }
            condensed_tokens += blk.tokens;
        }
        idx += 1;
    }

    if summarized_ids.len == 0 && dropped_ids.len == 0 {
        return false;
    }

    let before_blocks = st.blocks;
    let before_used = sum_block_tokens(before_blocks);
    let raw_sum = floor(condensed_tokens * 0.14 + 0.5) as i64;
    let summary_tokens = max(4200, min(12800, raw_sum));
    let summarized_count = summarized_ids.len + dropped_ids.len;

    let cond_s = fmt_tok(condensed_tokens);
    let sum_s = fmt_tok(summary_tokens);
    var det_en: u8[..144] = [];
    format(det_en, "Condensed ", summarized_count, " chat & tool blocks from ", cond_s, " to ", sum_s);
    var det_zh: u8[..144] = [];
    format(det_zh, "将 ", summarized_count, " 个对话与工具结果块从 ", cond_s, " 浓缩至 ", sum_s);

    var next_blocks: ContextBlock[..24] = [];
    var inserted_summary = false;
    idx = 0;
    while idx < before_blocks.len {
        let blk = before_blocks[idx];
        if id_list_contains(summarized_ids, blk.id) || id_list_contains(dropped_ids, blk.id) {
            if !inserted_summary && next_blocks.len < MAX_BLOCKS {
                inserted_summary = true;
                next_blocks.push(
                    block_new("compacted-summary", "Compacted summary", ContextBlockKind.Summary, summary_tokens)
                        .with_label_zh("已压缩会话摘要")
                        .with_detail(det_en, det_zh),
                );
            }
        } else if next_blocks.len < MAX_BLOCKS {
            next_blocks.push(blk);
        }
        idx += 1;
    }

    let after_used = sum_block_tokens(next_blocks);
    st.blocks = next_blocks;
    st.view = CompactionView.After;
    st.has_pinned = false;
    st.pinned_id.resize(0);
    st.compaction = CompactionRecord {
        active: true,
        before_blocks: before_blocks,
        summarized_ids: summarized_ids,
        dropped_ids: dropped_ids,
        before_used: before_used,
        after_used: after_used,
    };

    push_event(st, ContextMapEvent.Compacted {
        before_tokens: before_used,
        after_tokens: after_used,
        summarized_count: summarized_count,
    });
    true
}

// Switch to agent profile `idx` (1:1 Rust L1087-1100).
fn select_profile(st: ContextMap&, idx: i64) {
    if idx < 0 || idx >= st.profiles.len {
        return;
    }
    let prof = st.profiles[idx];
    st.active_profile_idx = idx;
    st.initial_blocks = prof.blocks;
    st.blocks = prof.blocks;
    st.limit = prof.limit;
    st.compaction = CompactionRecord {};
    st.view = CompactionView.After;
    st.menu_open = false;
    st.has_pinned = false;
    st.pinned_id.resize(0);
    st.has_hovered = false;
    st.hovered_id.resize(0);
    st.pointer_hovered = false;
    st.has_focused_tile = false;
    st.focused_tile_id.resize(0);
    push_event(st, ContextMapEvent.AgentChanged { agent_id: prof.id });
}

// Reset blocks back to the initial uncompacted snapshot (1:1 Rust L1103-1110).
fn reset_map(st: ContextMap&) {
    st.blocks = st.initial_blocks;
    st.compaction = CompactionRecord {};
    st.view = CompactionView.After;
    st.has_pinned = false;
    st.pinned_id.resize(0);
    push_event(st, ContextMapEvent.Reset);
}

// --- Shared Visual & Motion Sub-Builders ---

fn rolling_number_el(
    ui: kui_ui::Ui&,
    eid: u64,
    value: f64,
    decimals: i64,
    prefix: const u8[:],
    suffix: const u8[:],
    size_px: f32,
    weight: kui_ui::FontWeight,
    color: kgpui::Hsla,
) -> kui_ui::El {
    let shown, dy = kui::pro_rolling_value(ui, eid, value);
    let safe_val = max(0.0, shown);
    var buf: u8[..40] = [];
    if decimals == 1 {
        let tenths: i64 = floor(safe_val * 10.0 + 0.5) as i64;
        let whole = tenths / 10;
        let frac = tenths % 10;
        format(buf, prefix, whole, ".", frac, suffix);
    } else {
        let whole: i64 = floor(safe_val + 0.5) as i64;
        format(buf, prefix, whole, suffix);
    }
    kui_ui::text_el(ui, buf)
        .relative()
        .top(dy)
        .text_size(size_px)
        .font_weight(weight)
        .text_color(color)
        .whitespace_nowrap()
}

fn cm_pro_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    label: const u8[:],
    has_icon: bool,
    icon: kui::ProIcon,
    style_kind: kui::ProBtnStyle,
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

    content = content.child(
        kui_ui::text_el(ui, label)
            .text_size(12.5)
            .font_medium()
            .text_color(fg_c)
            .whitespace_nowrap(),
    );

    wrap.child(content)
}

fn cm_tactile(
    ui: kui_ui::Ui&,
    eid: u64,
    role_kind: kgpui::Role,
    aria: const u8[:],
    radius: f32,
    rest_bg: kgpui::Hsla,
    hover_bg: kgpui::Hsla,
    rest_border: kgpui::Hsla,
    hover_border: kgpui::Hsla,
    selected: bool,
    rm: bool,
    p: kui::ProPalette,
    content: kui_ui::El,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "hov"), ui.is_hovered(eid));
    let down = kui::pro_snappy(ui, eid_key(eid, "prs"), ui.control_pressed(eid));
    let sel_t = kui_ui::clamp01(kui::pro_spring_f32(
        ui,
        eid_key(eid, "sel"),
        if selected { 1.0 } else { 0.0 },
        0.20,
    ));

    let bg_c = kui::pro_mix_color(rest_bg, hover_bg, max(hov, sel_t * 0.65));
    let bdr_c = kui::pro_mix_color(rest_border, hover_border, max(hov, sel_t));
    let ix: f32 = if rm { 0.0 } else { min(1.8, 1.2 * down) };
    let iy: f32 = if rm { 0.0 } else { min(1.3, 0.8 * down) };
    let face_rad = max(2.0, radius - iy * 0.4);

    var wrap = kui_ui::div(ui)
        .id_u64(eid)
        .role(role_kind)
        .aria_label(aria)
        .selected(selected)
        .tab_index(0)
        .relative()
        .rounded(radius)
        .cursor_pointer()
        .focus_ring(p.focus);

    if bg_c.a > 0.001 || bdr_c.a > 0.001 {
        var face = kui_ui::div(ui)
            .absolute()
            .top(iy)
            .left(ix)
            .right(ix)
            .bottom(iy)
            .rounded(face_rad)
            .bg(bg_c);
        if bdr_c.a > 0.001 {
            face = face.border_1().border_color(bdr_c);
        }
        wrap = wrap.child(face);
    }

    wrap.child(
        kui_ui::div(ui)
            .relative()
            .top(if rm { 0.0 } else { 0.5 * down })
            .w_full()
            .child(content),
    )
}

fn glide_bounds(ui: kui_ui::Ui&, tid: u64, tx: f32, ty: f32, tw: f32, th: f32, rm: bool) -> TileBoundsAnim {
    let xy_eid = eid_key(tid, "xy");
    let wh_eid = eid_key(tid, "wh");
    var gx = tx;
    var gy = ty;
    var gw = tw;
    var gh = th;
    var active = false;
    {
        let s .= ui.state_of(xy_eid);
        if !s.initialized {
            s.initialized = true;
            s.float_val = tx;
            s.float_val2 = ty;
            s.primary_slide = kui_ui::slide_new(tx);
            s.secondary_slide = kui_ui::slide_new(ty);
        } else if rm || abs(s.float_val - tx) > 0.4 || abs(s.float_val2 - ty) > 0.4 {
            s.float_val = tx;
            s.float_val2 = ty;
            s.primary_slide.duration(tx, 0.38, rm);
            s.secondary_slide.duration(ty, 0.38, rm);
        }
        let vx, ax = s.primary_slide.value(rm);
        let vy, ay = s.secondary_slide.value(rm);
        gx = vx;
        gy = vy;
        if ax || ay { active = true; }
    }
    {
        let s .= ui.state_of(wh_eid);
        if !s.initialized {
            s.initialized = true;
            s.float_val = tw;
            s.float_val2 = th;
            s.primary_slide = kui_ui::slide_new(tw);
            s.secondary_slide = kui_ui::slide_new(th);
        } else if rm || abs(s.float_val - tw) > 0.4 || abs(s.float_val2 - th) > 0.4 {
            s.float_val = tw;
            s.float_val2 = th;
            s.primary_slide.duration(tw, 0.38, rm);
            s.secondary_slide.duration(th, 0.38, rm);
        }
        let vw, aw = s.primary_slide.value(rm);
        let vh, ah = s.secondary_slide.value(rm);
        gw = max(0.0, vw);
        gh = max(0.0, vh);
        if aw || ah { active = true; }
    }
    if active {
        ui.request_animation_frame();
    }
    TileBoundsAnim { tx: gx, ty: gy, tw: gw, th: gh }
}

fn render_hatch_dashed_canvas(
    ui: kui_ui::Ui&,
    bw: f32,
    bh: f32,
    draw_hatch: bool,
    hatch_col: kgpui::Hsla,
    dash_col: kgpui::Hsla,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    if bw > 6.0 && bh > 6.0 {
        if draw_hatch {
            var diag = -bh;
            while diag < bw + bh {
                let x0 = max(0.0, min(bw, diag));
                let y0 = max(0.0, min(bh, diag - x0));
                let x1 = max(0.0, min(bw, diag - bh));
                let y1 = max(0.0, min(bh, diag - x1));
                pb.reset();
                pb.move_to(kui_ui::point(x0, y0));
                pb.line_to(kui_ui::point(x1, y1));
                pb.stroke_into(dl, 1.0, hatch_col, true);
                diag += 10.0;
            }
        }
        // Dashed inner rectangle (`inset 2px`)
        let inset: f32 = 2.0;
        let rx0 = inset;
        let ry0 = inset;
        let rx1 = bw - inset;
        let ry1 = bh - inset;
        if rx1 > rx0 + 4.0 && ry1 > ry0 + 4.0 {
            let step: f32 = 5.0;
            let dash: f32 = 3.0;
            var x_pos = rx0;
            while x_pos < rx1 {
                let x_end = min(rx1, x_pos + dash);
                pb.reset();
                pb.move_to(kui_ui::point(x_pos, ry0));
                pb.line_to(kui_ui::point(x_end, ry0));
                pb.stroke_into(dl, 1.2, dash_col, true);
                pb.reset();
                pb.move_to(kui_ui::point(x_pos, ry1));
                pb.line_to(kui_ui::point(x_end, ry1));
                pb.stroke_into(dl, 1.2, dash_col, true);
                x_pos += step;
            }
            var y_pos = ry0;
            while y_pos < ry1 {
                let y_end = min(ry1, y_pos + dash);
                pb.reset();
                pb.move_to(kui_ui::point(rx0, y_pos));
                pb.line_to(kui_ui::point(rx0, y_end));
                pb.stroke_into(dl, 1.2, dash_col, true);
                pb.reset();
                pb.move_to(kui_ui::point(rx1, y_pos));
                pb.line_to(kui_ui::point(rx1, y_end));
                pb.stroke_into(dl, 1.2, dash_col, true);
                y_pos += step;
            }
        }
    }
    kui_ui::div(ui)
        .absolute()
        .inset_0()
        .child(kui_ui::canvas_el(ui, max(1.0, bw), max(1.0, bh), dl.vertices))
}

// --- Loop-Bearing Sub-Builders (`libtcc -O2` safe: dynamic slices + `while` loops) ---

fn scan_profile_clicks(
    ui: const kui_ui::Ui&,
    base: u64,
    profs: const ContextAgentProfile[:],
) -> i64, bool {
    var clicked_idx: i64 = -1;
    var any_focused = false;
    var idx: i64 = 0;
    while idx < profs.len {
        let peid = prof_opt_eid(base, idx);
        if ui.was_clicked(peid) { clicked_idx = idx; }
        if ui.is_focused(peid) { any_focused = true; }
        idx += 1;
    }
    return clicked_idx, any_focused;
}

fn scan_tile_interactions(
    ui: const kui_ui::Ui&,
    base: u64,
    items: const ContextBlock[:],
) -> i64, i64, i64 {
    var hov_idx: i64 = -1;
    var clk_idx: i64 = -1;
    var foc_idx: i64 = -1;
    var idx: i64 = 0;
    while idx < items.len {
        let tid = tile_eid(base, items[idx].id);
        if ui.is_hovered(tid) { hov_idx = idx; }
        if ui.was_clicked(tid) { clk_idx = idx; }
        if ui.is_focused(tid) { foc_idx = idx; }
        idx += 1;
    }
    return hov_idx, clk_idx, foc_idx;
}

fn build_weighted_items(items: const ContextBlock[:], free_tokens: i64) -> WeightedItem[..25] {
    var weighted: WeightedItem[..25] = [];
    var idx: i64 = 0;
    while idx < items.len && weighted.len < MAX_BLOCKS {
        let wv: f32 = max(800.0, items[idx].tokens as f32);
        weighted.push(WeightedItem { id: items[idx].id, area: wv });
        idx += 1;
    }
    if free_tokens > 0 && weighted.len < MAX_RECTS {
        weighted.push(weighted_item("__free__", free_tokens));
    }
    weighted
}

fn render_gliding_tile(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    tid: u64,
    block_id: const u8[:],
    rect: TreemapRect,
    kind: ContextBlockKind,
    fate: BlockFate,
    label: const u8[:],
    tokens: i64,
    pinned: bool,
    hovered: bool,
    dimmed: bool,
    bc: BlockColors,
    hatch_col: kgpui::Hsla,
    rm: bool,
) -> kui_ui::El {
    let tx = rect.x + TILE_GAP * 0.5;
    let ty = rect.y + TILE_GAP * 0.5;
    let tw = max(0.0, rect.w - TILE_GAP);
    let th = max(0.0, rect.h - TILE_GAP);

    let gb = glide_bounds(ui, tid, tx, ty, tw, th, rm);
    let cw_w = gb.tw;
    let ch_h = gb.th;

    let is_free = kind == ContextBlockKind.Free;
    let is_summarized_before = fate == BlockFate.Summarized;
    let is_dropped_before = fate == BlockFate.Dropped;

    // Smooth `spot_op` & `hot_t` & tactile press-in (`down`) springs ALL keyed by stable block ID `tid`!
    let target_op: f32 = if is_dropped_before {
        0.40
    } else if dimmed {
        0.34
    } else {
        1.0
    };
    let spot_op = kui_ui::clamp01(kui::pro_spring_f32(ui, eid_key(tid, "top"), target_op, 0.20));
    let hot_t = kui_ui::clamp01(kui::pro_spring_f32(
        ui,
        eid_key(tid, "thot"),
        if !is_free && (pinned || hovered) { 1.0 } else { 0.0 },
        0.18,
    ));
    let down = if is_free {
        0.0
    } else {
        kui::pro_snappy(ui, eid_key(tid, "tprs"), ui.control_pressed(tid))
    };

    let press_ix: f32 = if is_free || rm { 0.0 } else { min(1.6, max(0.0, cw_w * 0.012 * down)) };
    let press_iy: f32 = if is_free || rm { 0.0 } else { min(1.4, max(0.0, ch_h * 0.020 * down)) };
    let draw_x = gb.tx + press_ix;
    let draw_y = gb.ty + press_iy;
    let draw_w = max(0.0, cw_w - 2.0 * press_ix);
    let draw_h = max(0.0, ch_h - 2.0 * press_iy);

    let radius = max(2.0, min(6.0, min(draw_w * 0.25, draw_h * 0.25)));
    let show_name = cw_w >= 62.0 && ch_h >= 26.0;
    let show_tokens = cw_w >= 62.0 && ch_h >= 44.0;

    let edge_col = if pinned {
        bc.ink
    } else {
        kui::pro_mix_color(bc.edge, bc.ink.opacity(0.72), hot_t * 0.65)
    };
    let face_bg = if is_free {
        bc.bg
    } else {
        kui::pro_mix_color(bc.bg, bc.ink.opacity(0.22), hot_t * 0.28)
    };

    let tokens_str = fmt_tok(tokens);
    var aria_buf: u8[..128] = [];
    format(aria_buf, label, ": ", tokens_str);

    var tile = kui_ui::div(ui)
        .id_u64(tid)
        .role(kgpui::Role.ListBoxOption)
        .aria_label(aria_buf)
        .selected(pinned)
        .tab_index(0)
        .focus_ring(p.focus)
        .absolute()
        .left(draw_x)
        .top(draw_y)
        .w(draw_w)
        .h(draw_h)
        .rounded(radius)
        .bg(face_bg)
        .opacity(spot_op)
        .overflow_hidden();

    if !is_free && !is_summarized_before {
        tile = tile.border_1().border_color(edge_col);
    }
    if !is_free {
        tile = tile.cursor_pointer();
    }

    if is_free || is_summarized_before {
        let dash_c = if is_summarized_before { bc.ink.opacity(0.55) } else { edge_col };
        tile = tile.child(render_hatch_dashed_canvas(ui, draw_w, draw_h, is_free, hatch_col, dash_c));
    }

    if show_name {
        let tok_val: f64 = if tokens >= 1000 { tokens / 1000.0 } else { tokens };
        let tok_dec: i64 = if tokens >= 10000 || tokens < 1000 { 0 } else { 1 };
        let tok_suf: const u8[:] = if tokens >= 1000 { "K" } else { "" };
        let tight_w = cw_w < 118.0;
        let pad_x: f32 = if tight_w { 6.5 } else { 9.0 };
        let name_fs: f32 = if tight_w { 11.0 } else { 12.0 };
        let tok_fs: f32 = if tight_w { 11.0 } else { 11.5 };

        let raw_lbl = kui_ui::text_el(ui, label)
            .text_size(name_fs)
            .font_medium()
            .text_color(bc.ink)
            .truncate();

        let lbl_node = if is_dropped_before {
            kui_ui::div(ui)
                .relative()
                .min_w_0()
                .flex_shrink(1.0)
                .flex_row()
                .items_center()
                .overflow_hidden()
                .child(raw_lbl)
                .child(
                    kui_ui::div(ui)
                        .id_u64(tile_strike_eid(base, block_id))
                        .absolute()
                        .left(0.0)
                        .right(0.0)
                        .top(name_fs * 0.70)
                        .h(1.0)
                        .bg(bc.ink),
                )
        } else {
            raw_lbl
        };

        var name_row = kui_ui::div(ui)
            .w_full()
            .flex_row()
            .items_center()
            .gap(4.0)
            .min_w_0()
            .child(
                kui_ui::div(ui)
                    .flex_1()
                    .min_w_0()
                    .overflow_hidden()
                    .flex_row()
                    .items_center()
                    .child(lbl_node),
            );

        if !is_free && cw_w >= 104.0 && (pinned || kind == ContextBlockKind.Summary) {
            name_row = name_row.child(kui::pro_check_draw(
                ui,
                eid_key(tid, "tchk"),
                true,
                12.0,
                false,
                bc.ink,
            ));
        }

        var content = kui_ui::div(ui)
            .relative()
            .top(if rm { 0.0 } else { 0.5 * down })
            .w_full()
            .px_pad(pad_x)
            .pt(6.5)
            .flex_col()
            .gap(1.0)
            .child(name_row);

        if show_tokens {
            content = content.child(rolling_number_el(
                ui,
                eid_key(tid, "trn"),
                tok_val,
                tok_dec,
                "",
                tok_suf,
                tok_fs,
                kui_ui::FontWeight.Regular,
                bc.ink.opacity(0.75),
            ));
        }

        tile = tile.child(content);
    }

    tile
}

fn append_treemap_tiles(
    stage_in: kui_ui::El,
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    rects: const TreemapRect[:],
    active_blocks: const ContextBlock[:],
    free_tokens: i64,
    has_inspect: bool,
    inspect_id: const u8[:],
    has_pinned: bool,
    pinned_id: const u8[:],
    has_hovered: bool,
    hovered_id: const u8[:],
    has_filter_kind: bool,
    filter_kind: ContextBlockKind,
    show_before: bool,
    summarized_ids: const u8[..48][:],
    dropped_ids: const u8[..48][:],
    hatch_col: kgpui::Hsla,
    rm: bool,
) -> kui_ui::El {
    var stage = stage_in;
    var ridx: i64 = 0;
    while ridx < rects.len {
        let r = rects[ridx];
        if bytes_eq(r.id, "__free__") {
            let fc = kind_colors(ContextBlockKind.Free, p);
            let free_lbl = kui::tr(ui, "Free space", "剩余可用");
            let tile = render_gliding_tile(
                ui,
                p,
                base,
                tile_free_eid(base),
                "__free__",
                r,
                ContextBlockKind.Free,
                BlockFate.None,
                free_lbl,
                free_tokens,
                false,
                false,
                has_inspect || has_filter_kind,
                fc,
                hatch_col,
                rm,
            );
            stage = stage.child(tile);
            ridx += 1;
            continue;
        }

        let bidx = find_block_idx(active_blocks, r.id);
        if bidx < 0 {
            ridx += 1;
            continue;
        }
        let blk = active_blocks[bidx];
        let bc = kind_colors(blk.kind, p);
        let is_pinned = has_pinned && bytes_eq(pinned_id, blk.id);
        let is_hovered = has_hovered && bytes_eq(hovered_id, blk.id);
        let is_hot = has_inspect && bytes_eq(inspect_id, blk.id);
        let kind_dimmed = has_filter_kind && filter_kind != blk.kind;
        let dimmed = if has_inspect { !is_hot } else { kind_dimmed };

        var fate = BlockFate.None;
        if show_before {
            if id_list_contains(summarized_ids, blk.id) {
                fate = BlockFate.Summarized;
            } else if id_list_contains(dropped_ids, blk.id) {
                fate = BlockFate.Dropped;
            } else {
                fate = BlockFate.Kept;
            }
        } else if blk.kind == ContextBlockKind.Summary {
            fate = BlockFate.Summary;
        }

        let tile = render_gliding_tile(
            ui,
            p,
            base,
            tile_eid(base, blk.id),
            blk.id,
            r,
            blk.kind,
            fate,
            block_display_label(blk, ui),
            blk.tokens,
            is_pinned,
            is_hovered,
            dimmed,
            bc,
            hatch_col,
            rm,
        );
        stage = stage.child(tile);
        ridx += 1;
    }
    stage
}

fn append_inspector_items(
    chips_in: kui_ui::El,
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    items: const u8[..28][:],
) -> kui_ui::El {
    var chips = chips_in;
    var idx: i64 = 0;
    while idx < items.len {
        chips = chips.child(
            kui_ui::div(ui)
                .px_pad(6.0)
                .py_pad(2.0)
                .rounded(4.5)
                .bg(p.subtle)
                .flex_none()
                .child(
                    kui_ui::text_el(ui, items[idx])
                        .text_size(11.0)
                        .text_color(p.text)
                        .whitespace_nowrap(),
                ),
        );
        idx += 1;
    }
    chips
}

fn render_inspector_popover(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    blk: const ContextBlock&,
    limit_val: i64,
    is_pinned_blk: bool,
    inspect_open: bool,
    stage_w: f32,
) -> kui_ui::El, bool {
    let pop_amt = kui::pro_phase(ui, tile_insp_pop_eid(base), inspect_open, 0.20, 0.15);
    if !inspect_open && pop_amt <= 0.003 {
        return kui_ui::div(ui), false;
    }

    let bc = kind_colors(blk.kind, p);
    let safe_lim: f64 = max(1.0, limit_val as f64);
    let share: f64 = (blk.tokens / safe_lim) * 100.0;
    let share_ratio: f32 = kui_ui::clamp01((share / 100.0) as f32);
    let tok_k: f64 = blk.tokens / 1000.0;
    let blk_lbl = block_display_label(blk, ui);
    let blk_kind_lbl = kind_label(ui, blk.kind);
    let blk_det = block_display_detail(blk, ui);
    let pop_w = min(268.0, max(180.0, stage_w - 20.0));

    var kind_dot_buf: u8[..48] = [];
    format(kind_dot_buf, blk_kind_lbl, " ·");

    var head_row = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .items_center()
        .gap(7.0)
        .child(
            kui_ui::div(ui)
                .size(9.0)
                .rounded(2.5)
                .bg(bc.bg)
                .border_1()
                .border_color(bc.edge)
                .flex_none(),
        )
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .overflow_hidden()
                .child(
                    kui_ui::text_el(ui, blk_lbl)
                        .text_size(12.5)
                        .font_semibold()
                        .text_color(p.ink)
                        .truncate(),
                ),
        );

    if is_pinned_blk {
        head_row = head_row.child(kui::pro_check_draw(
            ui,
            insp_pin_chk_eid(base),
            true,
            12.0,
            false,
            bc.ink,
        ));
    }

    let meta_row = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(4.5)
        .child(
            kui_ui::text_el(ui, kind_dot_buf)
                .text_size(11.5)
                .text_color(p.muted)
                .whitespace_nowrap(),
        )
        .child(rolling_number_el(
            ui,
            insp_tok_rn_eid(base),
            tok_k,
            1,
            "",
            "K",
            11.5,
            kui_ui::FontWeight.Medium,
            p.ink,
        ))
        .child(rolling_number_el(
            ui,
            insp_share_rn_eid(base),
            share,
            1,
            "(",
            "%)",
            11.5,
            kui_ui::FontWeight.Regular,
            p.muted,
        ));

    var pop = kui_ui::div(ui)
        .id_u64(tile_insp_card_eid(base))
        .w(pop_w)
        .p(10.5)
        .rounded(9.0)
        .bg(p.card)
        .border_1()
        .border_color(p.line_strong)
        .shadow_lg()
        .flex_col()
        .gap(5.0)
        .child(head_row)
        .child(meta_row)
        .child(kui::pro_spring_bar_keyed(
            ui,
            insp_share_bar_eid(base),
            share_ratio,
            bc.ink,
            p.chip,
            4.0,
            2.0,
        ));

    if blk_det.len > 0 {
        pop = pop.child(
            kui_ui::text_el(ui, blk_det)
                .text_size(11.5)
                .line_height(17.0)
                .text_color(p.text),
        );
    }

    if blk.items.len > 0 {
        let chips_base = kui_ui::div(ui)
            .w_full()
            .pt(5.0)
            .mt(2.0)
            .border_t_1()
            .border_color(p.line)
            .flex_row()
            .flex_wrap()
            .gap(5.0);
        pop = pop.child(append_inspector_items(chips_base, ui, p, blk.items));
    }

    let vtx_key = kui_ui::eid_hash(blk.id) as i64;
    let transitioned = kui::pro_view_transition(ui, tile_insp_vtx_eid(base), vtx_key, pop);
    let vis_op = if inspect_open && pop_amt < 0.02 { 0.02 } else { pop_amt };
    let dy = 5.0 * (1.0 - pop_amt);

    let wrapped = kui_ui::div(ui)
        .absolute()
        .right(10.0)
        .bottom(10.0 - dy)
        .z_index(12)
        .opacity(vis_op)
        .child(transitioned);

    return wrapped, true;
}

fn append_profile_rows(
    menu_in: kui_ui::El,
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    profs: const ContextAgentProfile[:],
    active_idx: i64,
    rm: bool,
) -> kui_ui::El {
    var menu_box = menu_in;
    var idx: i64 = 0;
    while idx < profs.len {
        let prof = profs[idx];
        let active = idx == active_idx;
        let pname = profile_display_name(prof, ui);
        let lim_s = fmt_tok(prof.limit, true);

        var row_inner = kui_ui::div(ui)
            .w_full()
            .px_pad(7.0)
            .py_pad(6.0)
            .flex_row()
            .items_center()
            .gap(8.0)
            .child(kui::pro_app_tile(ui, prof.provider, 22.0))
            .child(
                kui_ui::div(ui)
                    .flex_1()
                    .min_w_0()
                    .flex_col()
                    .child(
                        kui_ui::text_el(ui, pname)
                            .text_size(12.5)
                            .font_medium()
                            .text_color(p.ink)
                            .truncate(),
                    )
                    .child(
                        kui_ui::text_el(ui, prof.model)
                            .text_size(11.0)
                            .text_color(p.muted)
                            .truncate(),
                    ),
            );

        if active {
            row_inner = row_inner.child(kui::pro_check_draw(
                ui,
                prof_chk_eid(base, idx),
                true,
                12.0,
                false,
                p.green,
            ));
        }

        row_inner = row_inner.child(
            kui_ui::div(ui)
                .px_pad(5.5)
                .h(18.0)
                .rounded(4.5)
                .bg(p.chip)
                .flex_none()
                .flex_row()
                .items_center()
                .child(
                    kui_ui::text_el(ui, lim_s)
                        .text_size(10.5)
                        .text_color(p.text)
                        .whitespace_nowrap(),
                ),
        );

        let item_btn = cm_tactile(
            ui,
            prof_opt_eid(base, idx),
            kgpui::Role.MenuItem,
            pname,
            7.0,
            if active { p.select } else { kgpui::transparent_black() },
            p.hover,
            kgpui::transparent_black(),
            kgpui::transparent_black(),
            active,
            rm,
            p,
            row_inner,
        )
        .w_full();

        menu_box = menu_box.child(item_btn);
        idx += 1;
    }
    menu_box
}

fn build_empty_body(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    rm: bool,
) -> kui_ui::El {
    let cta = cm_pro_btn(
        ui,
        restore_map_eid(base),
        kui::tr(ui, "Load default map", "加载示例树图"),
        false,
        kui::ProIcon.Grid,
        kui::ProBtnStyle.Secondary,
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
                .child(kui::pro_icon(ui, kui::ProIcon.Grid, 18.0, p.muted)),
        )
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "No context blocks", "暂无上下文块"))
                .text_size(14.0)
                .font_medium()
                .text_color(p.ink),
        )
        .child(
            kui_ui::text_el(
                ui,
                kui::tr(
                    ui,
                    "Populate blocks to render the living context treemap.",
                    "载入上下文分块即可生成实时面积树图。",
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

fn build_header(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    st: const ContextMap&,
    card_bg: kgpui::Hsla,
    pill_fill: kgpui::Hsla,
    used_tokens: i64,
    can_compact: bool,
    rm: bool,
) -> kui_ui::El {
    let title_str: const u8[:] = if st.has_title_zh && is_zh(ui) { st.title_zh } else { st.title };
    let safe_lim: f64 = max(1.0, st.limit as f64);
    let pct: f64 = max(0.0, min(100.0, (used_tokens / safe_lim) * 100.0));
    let pct_bg = if pct >= 90.0 { p.red_soft } else if pct >= 75.0 { p.amber_soft } else { p.chip };
    let pct_fg = if pct >= 90.0 { p.red_ink } else if pct >= 75.0 { p.amber_ink } else { p.text };
    let lim_tag = fmt_tok(st.limit, true);

    var header_left = kui_ui::div(ui)
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(8.0)
        .child(kui::pro_svg(ui, TREEMAP_MARK_SVG, 16.0, 16.0, p.accent_info))
        .child(
            kui_ui::text_el(ui, title_str)
                .text_size(13.5)
                .font_medium()
                .text_color(p.strong)
                .whitespace_nowrap(),
        );

    if st.active_profile_idx >= 0 && st.active_profile_idx < st.profiles.len {
        let prof = st.profiles[st.active_profile_idx];
        let pname = profile_display_name(prof, ui);
        var aria_pk: u8[..96] = [];
        format(aria_pk, pname, " (", lim_tag, ")");

        let btn_inner = kui_ui::div(ui)
            .h(28.0)
            .pl(6.0)
            .pr(7.0)
            .flex_row()
            .items_center()
            .gap(6.0)
            .child(kui::pro_app_tile(ui, prof.provider, 18.0))
            .child(
                kui_ui::text_el(ui, pname)
                    .text_size(12.5)
                    .text_color(p.ink)
                    .whitespace_nowrap(),
            )
            .child(
                kui_ui::div(ui)
                    .h(18.0)
                    .px_pad(5.5)
                    .rounded(4.5)
                    .bg(p.chip)
                    .flex_none()
                    .flex_row()
                    .items_center()
                    .child(
                        kui_ui::text_el(ui, lim_tag)
                            .text_size(11.0)
                            .font_medium()
                            .text_color(p.text)
                            .whitespace_nowrap(),
                    ),
            )
            .child(kui::pro_svg(ui, CHEV_DOWN_SVG, 12.0, 12.0, p.muted));

        let picker_btn = cm_tactile(
            ui,
            agent_dropdown_btn_eid(base),
            kgpui::Role.Button,
            aria_pk,
            8.0,
            card_bg,
            p.hover,
            p.line_strong,
            p.focus,
            st.menu_open,
            rm,
            p,
            btn_inner,
        )
        .expanded(st.menu_open)
        .flex_none();

        header_left = header_left.child(picker_btn);
    }

    if st.compaction.active {
        let is_before = st.view == CompactionView.Before;
        let sw_eid = ba_switch_eid(base);
        let bef_eid = view_before_eid(base);
        let aft_eid = view_after_eid(base);
        let active_tab_eid = if is_before { bef_eid } else { aft_eid };

        let ba_group = kui_ui::div(ui)
            .id_u64(sw_eid)
            .role(kgpui::Role.Group)
            .aria_label(kui::tr(ui, "Compare compaction", "对比压缩前后"))
            .relative()
            .p(2.0)
            .rounded(7.0)
            .bg(p.chip)
            .flex_none()
            .flex_row()
            .items_center()
            .gap(2.0)
            .child(kui::pro_pill_indicator(
                ui,
                sw_eid,
                active_tab_eid,
                5.0,
                pill_fill,
                p.line_strong,
                true,
            ))
            .child(
                kui_ui::div(ui)
                    .id_u64(bef_eid)
                    .role(kgpui::Role.Button)
                    .aria_label(kui::tr(ui, "Before compaction", "压缩前"))
                    .checked(is_before)
                    .tab_index(0)
                    .focus_ring(p.focus)
                    .relative()
                    .h(22.0)
                    .px_pad(8.5)
                    .rounded(5.0)
                    .cursor_pointer()
                    .flex_none()
                    .flex_row()
                    .items_center()
                    .child(
                        kui_ui::text_el(ui, kui::tr(ui, "Before", "压缩前"))
                            .text_size(11.5)
                            .font_medium()
                            .text_color(if is_before { p.ink } else { p.muted })
                            .whitespace_nowrap(),
                    ),
            )
            .child(
                kui_ui::div(ui)
                    .id_u64(aft_eid)
                    .role(kgpui::Role.Button)
                    .aria_label(kui::tr(ui, "After compaction", "压缩后"))
                    .checked(!is_before)
                    .tab_index(0)
                    .focus_ring(p.focus)
                    .relative()
                    .h(22.0)
                    .px_pad(8.5)
                    .rounded(5.0)
                    .cursor_pointer()
                    .flex_none()
                    .flex_row()
                    .items_center()
                    .child(
                        kui_ui::text_el(ui, kui::tr(ui, "After", "压缩后"))
                            .text_size(11.5)
                            .font_medium()
                            .text_color(if !is_before { p.ink } else { p.muted })
                            .whitespace_nowrap(),
                    ),
            );

        header_left = header_left.child(ba_group);
    }

    var header_right = kui_ui::div(ui)
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(6.0)
        .child(cm_pro_btn(
            ui,
            add_turn_btn_eid(base),
            kui::tr(ui, "+ Turn", "+ 轮次"),
            false,
            kui::ProIcon.Sparkles,
            kui::ProBtnStyle.Secondary,
            rm,
            p,
        ));

    if can_compact {
        header_right = header_right.child(cm_pro_btn(
            ui,
            compact_btn_eid(base),
            kui::tr(ui, "Compact", "压缩"),
            true,
            kui::ProIcon.Sparkles,
            kui::ProBtnStyle.Primary,
            rm,
            p,
        ));
    } else if st.compaction.active {
        header_right = header_right.child(cm_pro_btn(
            ui,
            reset_btn_eid(base),
            kui::tr(ui, "Reset", "还原"),
            true,
            kui::ProIcon.Undo,
            kui::ProBtnStyle.Ghost,
            rm,
            p,
        ));
    }

    var div_lim: u8[..24] = [];
    format(div_lim, "/ ", lim_tag);

    header_right = header_right
        .child(
            kui_ui::div(ui)
                .pl(4.0)
                .flex_none()
                .flex_row()
                .items_center()
                .gap(3.0)
                .child(rolling_number_el(
                    ui,
                    used_num_eid(base),
                    used_tokens / 1000.0,
                    1,
                    "",
                    "k",
                    12.0,
                    kui_ui::FontWeight.SemiBold,
                    p.ink,
                ))
                .child(
                    kui_ui::text_el(ui, div_lim)
                        .text_size(12.0)
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                ),
        )
        .child(
            kui_ui::div(ui)
                .h(20.0)
                .px_pad(6.5)
                .rounded(5.0)
                .bg(pct_bg)
                .flex_none()
                .flex_row()
                .items_center()
                .child(rolling_number_el(
                    ui,
                    pct_num_eid(base),
                    pct,
                    0,
                    "",
                    "%",
                    11.5,
                    kui_ui::FontWeight.Medium,
                    pct_fg,
                )),
        );

    kui_ui::div(ui)
        .w_full()
        .mb(8.0)
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(header_left)
        .child(header_right)
}

fn build_fates_line(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    comp: const CompactionRecord&,
) -> kui_ui::El {
    if !comp.active {
        let hint = kui_ui::div(ui)
            .w_full()
            .mt(8.0)
            .child(
                kui_ui::text_el(
                    ui,
                    kui::tr(
                        ui,
                        "Not compacted yet – click Compact to squeeze old turns into a summary and compare Before | After.",
                        "尚未压缩 —— 点击“压缩”将历史对话与测试输出浓缩为摘要块，并对比压缩前后树图变化。",
                    ),
                )
                .text_size(12.0)
                .text_color(p.faint),
            );
        return kui::pro_view_transition(ui, fates_vtx_eid(base), 0, hint);
    }

    let saved = max(0, comp.before_used - comp.after_used);
    var sum_lbl: u8[..32] = [];
    format(sum_lbl, kui::tr(ui, "Summarized", "归入摘要"), ":");
    var drop_lbl: u8[..32] = [];
    format(drop_lbl, kui::tr(ui, "Dropped logs", "丢弃冗余输出"), ":");
    var range_buf: u8[..48] = [];
    format(range_buf, "(", fmt_tok(comp.before_used), " → ", fmt_tok(comp.after_used), ")");

    let row = kui_ui::div(ui)
        .w_full()
        .mt(8.0)
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(14.0)
        .child(
            kui_ui::div(ui)
                .flex_none()
                .flex_row()
                .items_center()
                .gap(4.0)
                .child(
                    kui_ui::text_el(ui, sum_lbl)
                        .text_size(12.0)
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                )
                .child(rolling_number_el(
                    ui,
                    fate_sum_rn_eid(base),
                    comp.summarized_ids.len as f64,
                    0,
                    "",
                    "",
                    12.0,
                    kui_ui::FontWeight.Medium,
                    p.ink,
                )),
        )
        .child(
            kui_ui::div(ui)
                .flex_none()
                .flex_row()
                .items_center()
                .gap(4.0)
                .child(
                    kui_ui::text_el(ui, drop_lbl)
                        .text_size(12.0)
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                )
                .child(rolling_number_el(
                    ui,
                    fate_drop_rn_eid(base),
                    comp.dropped_ids.len as f64,
                    0,
                    "",
                    "",
                    12.0,
                    kui_ui::FontWeight.Medium,
                    p.ink,
                )),
        )
        .child(
            kui_ui::div(ui)
                .flex_none()
                .flex_row()
                .items_center()
                .gap(4.0)
                .child(kui::pro_check_draw(
                    ui,
                    fate_saved_chk_eid(base),
                    true,
                    12.0,
                    false,
                    p.green,
                ))
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Saved", "共释放"))
                        .text_size(12.0)
                        .font_medium()
                        .text_color(p.green_ink)
                        .whitespace_nowrap(),
                )
                .child(rolling_number_el(
                    ui,
                    fate_saved_rn_eid(base),
                    saved / 1000.0,
                    1,
                    "",
                    "K",
                    12.0,
                    kui_ui::FontWeight.SemiBold,
                    p.green_ink,
                ))
                .child(
                    kui_ui::text_el(ui, range_buf)
                        .text_size(12.0)
                        .font_medium()
                        .text_color(p.green_ink)
                        .whitespace_nowrap(),
                ),
        );

    kui::pro_view_transition(ui, fates_vtx_eid(base), 1, row)
}

// --- Main Render Entry Point (1:1 Rust Parity, Embeddable Responsive Container) ---

fn render(st: ContextMap&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();
    if st.started_at < 0.0 {
        st.started_at = now;
    }

    let base = root_eid(st.id_str);
    let eid_agent_btn = agent_dropdown_btn_eid(base);
    let eid_before = view_before_eid(base);
    let eid_after = view_after_eid(base);
    let eid_turn = add_turn_btn_eid(base);
    let eid_compact = compact_btn_eid(base);
    let eid_reset = reset_btn_eid(base);
    let eid_free = tile_free_eid(base);
    let eid_surface = treemap_surface_eid(base);
    let eid_restore = restore_map_eid(base);
    let eid_insp_card = tile_insp_card_eid(base);

    // Clamp `active_profile_idx` defensively if profiles exist
    if st.profiles.len > 0 && (st.active_profile_idx < 0 || st.active_profile_idx >= st.profiles.len) {
        st.active_profile_idx = 0;
    }

    // 1. Handle empty-state CTA click before branch return
    if (st.empty || st.blocks.len == 0) && ui.was_clicked(eid_restore) {
        let defs = default_profiles();
        st.empty = false;
        st.blocks = defs[0].blocks;
        if st.initial_blocks.len == 0 {
            st.initial_blocks = defs[0].blocks;
        }
        if st.limit < 1000 {
            st.limit = defs[0].limit;
        }
        st.compaction = CompactionRecord {};
        st.view = CompactionView.After;
    }

    if !rm && st.loading {
        ui.request_animation_frame();
    }

    // 2. Process header, dropdown, tile pointer, & keyboard interactions when interactive
    if !st.loading && !st.empty && st.blocks.len > 0 {
        if ui.was_clicked(eid_agent_btn) {
            st.menu_open = !st.menu_open;
        }

        let clicked_prof, any_prof_focused = scan_profile_clicks(ui, base, st.profiles);
        if clicked_prof >= 0 {
            select_profile(st, clicked_prof);
        }

        if ui.was_clicked(eid_before) && st.compaction.active {
            st.menu_open = false;
            set_view(st, CompactionView.Before);
        }
        if ui.was_clicked(eid_after) && st.compaction.active {
            st.menu_open = false;
            set_view(st, CompactionView.After);
        }
        if ui.was_clicked(eid_turn) {
            st.menu_open = false;
            add_turn(st);
        }
        if ui.was_clicked(eid_compact) {
            st.menu_open = false;
            let _ = compact_context(st);
        }
        if ui.was_clicked(eid_reset) && st.compaction.active {
            st.menu_open = false;
            reset_map(st);
        }
        if ui.was_clicked(eid_free) {
            st.menu_open = false;
            if st.has_pinned {
                st.has_pinned = false;
                st.pinned_id.resize(0);
                push_event(st, ContextMapEvent.TileSelected {
                    has_tile: false,
                    tile: ContextBlock {},
                });
            }
        }

        let show_before_now = st.compaction.active && st.view == CompactionView.Before;
        let cur_blocks = if show_before_now { st.compaction.before_blocks } else { st.blocks };

        let hov_idx, clk_idx, foc_idx = scan_tile_interactions(ui, base, cur_blocks);
        let map_focused = ui.is_focused(eid_surface)
            || ui.is_focused(base)
            || foc_idx >= 0
            || ui.is_focused(eid_free);
        let menu_focused = ui.is_focused(eid_agent_btn) || any_prof_focused;

        // Pointer hover tracking (preserve hover if pointer is over floating inspector card)
        if hov_idx >= 0 {
            st.hovered_id = cur_blocks[hov_idx].id;
            st.has_hovered = true;
            st.pointer_hovered = true;
            st.focused_tile_id = cur_blocks[hov_idx].id;
            st.has_focused_tile = true;
        } else if ui.is_hovered(eid_insp_card) && st.has_hovered {
            // Keep active hover stable while pointer rests over floating inspector card
        } else if st.pointer_hovered {
            st.has_hovered = false;
            st.hovered_id.resize(0);
            st.pointer_hovered = false;
        }

        // Keyboard navigation (`Escape`, `Left`, `Right`, `Up`, `Down`, `Return`, `Space`)
        let key_esc = ui.key_pressed_named("Escape");
        let key_left = ui.key_pressed_named("Left") || ui.key_pressed_named("ArrowLeft");
        let key_right = ui.key_pressed_named("Right") || ui.key_pressed_named("ArrowRight");
        let key_up = ui.key_pressed_named("Up") || ui.key_pressed_named("ArrowUp");
        let key_down = ui.key_pressed_named("Down") || ui.key_pressed_named("ArrowDown");
        let key_activate = ui.key_pressed_named("Return")
            || ui.key_pressed_named("Enter")
            || ui.key_pressed_named("Space")
            || ui.key_pressed_named(" ");

        var handled_key_activate = false;

        if key_esc {
            if st.menu_open {
                st.menu_open = false;
            } else if st.has_pinned && (map_focused || menu_focused || ui.focused_eid == 0) {
                st.has_pinned = false;
                st.pinned_id.resize(0);
                push_event(st, ContextMapEvent.TileSelected {
                    has_tile: false,
                    tile: ContextBlock {},
                });
            } else if st.has_hovered && map_focused {
                st.has_hovered = false;
                st.hovered_id.resize(0);
                st.has_focused_tile = false;
                st.focused_tile_id.resize(0);
                st.pointer_hovered = false;
            }
        } else if map_focused && !st.menu_open && cur_blocks.len > 0 {
            // Resolve current keyboard cursor index in `cur_blocks`
            var cur_idx: i64 = -1;
            if foc_idx >= 0 {
                cur_idx = foc_idx;
            } else if st.has_focused_tile {
                cur_idx = find_block_idx(cur_blocks, st.focused_tile_id);
            } else if st.has_pinned {
                cur_idx = find_block_idx(cur_blocks, st.pinned_id);
            } else if st.has_hovered {
                cur_idx = find_block_idx(cur_blocks, st.hovered_id);
            }

            if key_right || key_down {
                let next_idx = if cur_idx < 0 { 0 } else { min(cur_idx + 1, cur_blocks.len - 1) };
                st.focused_tile_id = cur_blocks[next_idx].id;
                st.has_focused_tile = true;
                st.hovered_id = cur_blocks[next_idx].id;
                st.has_hovered = true;
                st.pointer_hovered = false;
            } else if key_left || key_up {
                let prev_idx = if cur_idx < 0 { cur_blocks.len - 1 } else { max(0, cur_idx - 1) };
                st.focused_tile_id = cur_blocks[prev_idx].id;
                st.has_focused_tile = true;
                st.hovered_id = cur_blocks[prev_idx].id;
                st.has_hovered = true;
                st.pointer_hovered = false;
            } else if key_activate {
                let target_idx = if cur_idx >= 0 { cur_idx } else { 0 };
                let target_blk = cur_blocks[target_idx];
                handled_key_activate = true;
                if st.has_pinned && bytes_eq(st.pinned_id, target_blk.id) {
                    st.has_pinned = false;
                    st.pinned_id.resize(0);
                    push_event(st, ContextMapEvent.TileSelected {
                        has_tile: false,
                        tile: ContextBlock {},
                    });
                } else {
                    st.pinned_id = target_blk.id;
                    st.has_pinned = true;
                    st.focused_tile_id = target_blk.id;
                    st.has_focused_tile = true;
                    push_event(st, ContextMapEvent.TileSelected {
                        has_tile: true,
                        tile: target_blk,
                    });
                }
            }
        }

        // Mouse click on tile toggles pin by stable block ID (suppressed when keyboard already activated)
        if clk_idx >= 0 && !handled_key_activate {
            let clicked_blk = cur_blocks[clk_idx];
            st.menu_open = false;
            st.focused_tile_id = clicked_blk.id;
            st.has_focused_tile = true;
            if st.has_pinned && bytes_eq(st.pinned_id, clicked_blk.id) {
                st.has_pinned = false;
                st.pinned_id.resize(0);
                push_event(st, ContextMapEvent.TileSelected {
                    has_tile: false,
                    tile: ContextBlock {},
                });
            } else {
                st.pinned_id = clicked_blk.id;
                st.has_pinned = true;
                push_event(st, ContextMapEvent.TileSelected {
                    has_tile: true,
                    tile: clicked_blk,
                });
            }
        }
    }

    // 3. Surface tokens & responsive container dimensions
    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1f) } else { kui_ui::rgb(0xffffff) };
    let surface_bdr = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.10) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.075) };
    let pill_fill = if p.dark { kui_ui::rgb(0x28282d) } else { kui_ui::rgb(0xffffff) };
    let hatch_col = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.045) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.038) };

    let vp_eid = eid_key(base, "vp-w");
    let measured_outer = ui.bounds_of(base).size.width;
    var same_vp = false;
    {
        let vp_st .= ui.state_of(vp_eid);
        if vp_st.initialized && abs(vp_st.float_val - ui.viewport_w) < 0.5 {
            same_vp = true;
        } else {
            vp_st.initialized = true;
            vp_st.float_val = ui.viewport_w;
        }
    }
    let host_w = if same_vp && measured_outer > 1.0 {
        min(measured_outer, ui.viewport_w)
    } else {
        ui.viewport_w
    };
    let outer_w = min(MAP_W + 12.0, max(240.0, host_w));
    let stage_w = max(228.0, outer_w - 12.0);
    let skel_w = min(668.0, max(240.0, host_w));

    let used_tokens = displayed_used_tokens(st);
    let can_compact = has_compactable_blocks(st.blocks);
    let header = build_header(ui, p, base, st, card_bg, pill_fill, used_tokens, can_compact, rm);

    // 4. Loading skeleton state (Rust L1389-1406: `max_w(668)` + `pro_skeleton_bar(668, 268)`)
    if st.loading {
        let phase = if rm { 0.5 } else { frac_f32(((now - st.started_at) as f32) * 0.9) };
        let loading_box = kui_ui::div(ui)
            .id_u64(loading_eid(base))
            .busy(true)
            .w_full()
            .max_w(668.0)
            .flex_col()
            .child(header)
            .child(kui::pro_skeleton_bar_shimmer(ui, skel_w, 268.0, 10.0, phase));

        return kui_ui::div(ui)
            .id_u64(base)
            .w_full()
            .flex_row()
            .justify_center()
            .child(loading_box);
    }

    // 5. Empty state (Rust L1408-1453: `pro_empty_state` + `"Load default map"` CTA)
    if st.empty || st.blocks.len == 0 {
        let empty_box = kui_ui::div(ui)
            .w_full()
            .max_w(668.0)
            .flex_col()
            .child(header)
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .rounded(10.0)
                    .bg(card_bg)
                    .border_1()
                    .border_color(p.line)
                    .child(build_empty_body(ui, p, base, rm)),
            );

        return kui_ui::div(ui)
            .id_u64(base)
            .w_full()
            .flex_row()
            .justify_center()
            .child(empty_box);
    }

    // 6. Active blocks & order-preserving squarified treemap layout
    let show_before = st.compaction.active && st.view == CompactionView.Before;
    let active_blocks = if show_before { st.compaction.before_blocks } else { st.blocks };
    let free_tokens = max(0, st.limit - used_tokens);

    let weighted = build_weighted_items(active_blocks, free_tokens);
    let rects = compute_squarified_treemap(weighted, stage_w, MAP_H);

    // Determine active inspected block ID (`pinned_id` takes priority over `hovered_id`)
    var has_inspect = false;
    var inspect_id: u8[..48] = [];
    if st.has_pinned && st.pinned_id.len > 0 {
        has_inspect = true;
        inspect_id = st.pinned_id;
    } else if st.has_hovered && st.hovered_id.len > 0 {
        has_inspect = true;
        inspect_id = st.hovered_id;
    }

    let stage_base = kui_ui::div(ui).relative().w(stage_w).h(MAP_H);
    var inner_stage = append_treemap_tiles(
        stage_base,
        ui,
        p,
        base,
        rects,
        active_blocks,
        free_tokens,
        has_inspect,
        inspect_id,
        st.has_pinned,
        st.pinned_id,
        st.has_hovered,
        st.hovered_id,
        st.has_filter_kind,
        st.filter_kind,
        show_before,
        st.compaction.summarized_ids,
        st.compaction.dropped_ids,
        hatch_col,
        rm,
    );

    // 7. Bidirectional Floating Tile Inspector Popover (`pro_phase` + cached `last_inspected_block`)
    var inspect_open = false;
    var disp_blk = st.last_inspected_block;
    if has_inspect {
        let live_idx = find_block_idx(active_blocks, inspect_id);
        if live_idx >= 0 {
            disp_blk = active_blocks[live_idx];
            st.last_inspected_block = disp_blk;
            st.has_last_inspected = true;
            inspect_open = true;
        }
    }
    if st.has_last_inspected {
        let is_pinned_blk = st.has_pinned && bytes_eq(st.pinned_id, disp_blk.id);
        let insp_el, insp_vis = render_inspector_popover(
            ui,
            p,
            base,
            disp_blk,
            st.limit,
            is_pinned_blk,
            inspect_open,
            stage_w,
        );
        if insp_vis {
            inner_stage = inner_stage.child(insp_el);
        }
    } else {
        // Keep phase settled at 0 when nothing has ever been inspected
        let _ = kui::pro_phase(ui, tile_insp_pop_eid(base), false, 0.20, 0.15);
    }

    let map_canvas = kui_ui::div(ui)
        .id_u64(eid_surface)
        .role(kgpui::Role.ListBox)
        .aria_label(kui::tr(ui, "Context window treemap", "上下文窗口面积树图"))
        .tab_index(0)
        .focus_ring(p.focus)
        .w(outer_w)
        .h(MAP_H + 12.0)
        .p(6.0)
        .rounded(12.0)
        .bg(card_bg)
        .border_1()
        .border_color(surface_bdr)
        .shadow(cm_card_shadow(p.dark))
        .relative()
        .child(inner_stage);

    // 8. Bottom Compaction Fates Summary Line (`pro_view_transition` + rolling numbers)
    let fates_line = build_fates_line(ui, p, base, st.compaction);

    // 9. Agent Profile Dropdown Menu Overlay (`w(244)` + `pro_phase` + `pro_check_draw`)
    var inner_container = kui_ui::div(ui)
        .w(outer_w)
        .relative()
        .flex_col()
        .child(header)
        .child(map_canvas)
        .child(fates_line);

    let menu_amt = kui::pro_phase(ui, prof_menu_pop_eid(base), st.menu_open, 0.20, 0.15);
    if (st.menu_open || menu_amt > 0.003) && st.profiles.len > 0 {
        let menu_w = min(244.0, max(180.0, outer_w - 16.0));
        let menu_left = min(74.0, max(0.0, outer_w - menu_w));
        let menu_base = kui_ui::div(ui)
            .id_u64(prof_menu_card_eid(base))
            .role(kgpui::Role.Menu)
            .w(menu_w)
            .p(4.0)
            .rounded(10.0)
            .bg(p.card)
            .border_1()
            .border_color(p.line_strong)
            .shadow_lg()
            .flex_col()
            .gap(2.0);
        let menu_box = append_profile_rows(
            menu_base,
            ui,
            p,
            base,
            st.profiles,
            st.active_profile_idx,
            rm,
        );
        let vis_op = if st.menu_open && menu_amt < 0.02 { 0.02 } else { menu_amt };
        let dy = 5.0 * (1.0 - menu_amt);
        inner_container = inner_container.child(
            kui_ui::div(ui)
                .absolute()
                .top(34.0 + dy)
                .left(menu_left)
                .z_index(20)
                .opacity(vis_op)
                .child(menu_box),
        );
    }

    // 10. Embeddable Root Container (NO `.h_full().bg(p.page).p(14)` viewport wrapper!)
    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .flex_row()
        .justify_center()
        .child(inner_container)
}

// Legacy argument-order compatibility overload.
fn render(ui: kui_ui::Ui&, st: ContextMap&) -> kui_ui::El {
    render(st, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`, NO 3-bit `turn_seq < 5` cap!) ---

var previews: ContextMap[>..] = [];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("context-map"); }
    buf48(str("context-map-", slot))
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let _slot_idx = slot;
    while previews.len <= _slot_idx { previews.push(ContextMap {}); }
    let cm .= previews[_slot_idx];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        cm = new(sid);
    }
    cm.render(ui)
}
