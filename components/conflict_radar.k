// ConflictRadar — Multi-branch coding-agent conflict matrix with horizontal
// PathBuilder overlap connectors + live pulse, column KPI hover popovers,
// cell tooltip popovers, row/column hover spotlight dimming, conflict switcher
// tabs with gliding pill indicator, resolution radio cards, loading/empty states,
// keyboard navigation, ARIA semantics, and Merge/Reset flow.
// 1:1 source-level, visual, layout, motion, responsive, and interaction pure-K port of:
//   - KUI registry/src/components/conflict_radar.rs (commit 1bc549e)
//   - KUI apps/story/src/extra_story/affect_pro.rs (L1062-1072)

namespace kui_conflict_radar;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.draw;
import engine.path;
import engine.style;
import engine.text;
import engine.state;
import engine.element;
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.pro_icons;
import primitives.brand_mark;
import components.pro_chrome;

// --- Capacity & Artwork Constants ---

const MAX_AGENTS: i64 = 12;
const MAX_FILES: i64 = 16;
const MAX_EDITS: i64 = 8;
const MAX_EVENTS: i64 = 24;

const RADAR_ICON_SVG: const u8[:] = "<circle cx=\"8\" cy=\"8\" r=\"6.4\" stroke=\"currentColor\" stroke-width=\"1.3\" opacity=\"0.45\"></circle><circle cx=\"8\" cy=\"8\" r=\"3.3\" stroke=\"currentColor\" stroke-width=\"1.3\" opacity=\"0.7\"></circle><path d=\"M8 8 12.6 3.4\" stroke=\"currentColor\" stroke-width=\"1.3\" stroke-linecap=\"round\"></path><circle cx=\"11.2\" cy=\"10.6\" r=\"1.3\" fill=\"currentColor\"></circle>";

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:conflict_radar:slot0",  "demo:conflict_radar:slot1",
    "demo:conflict_radar:slot2",  "demo:conflict_radar:slot3",
    "demo:conflict_radar:slot4",  "demo:conflict_radar:slot5",
    "demo:conflict_radar:slot6",  "demo:conflict_radar:slot7",
    "demo:conflict_radar:slot8",  "demo:conflict_radar:slot9",
    "demo:conflict_radar:slot10", "demo:conflict_radar:slot11",
    "demo:conflict_radar:slot12", "demo:conflict_radar:slot13",
    "demo:conflict_radar:slot14", "demo:conflict_radar:slot15",
];

// --- ElementId Helpers (1:1 with pro_eid(&self.id, ...) in conflict_radar.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn root_eid(id_str: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id_str.len > 0 { id_str } else { "conflict-radar" })
}

fn card_eid(base: u64) -> u64 { eid_key(base, "card") }
fn loading_eid(base: u64) -> u64 { eid_key(base, "loading") }
fn empty_eid(base: u64) -> u64 { eid_key(base, "empty") }
fn seed_radar_eid(base: u64) -> u64 { eid_key(base, "seed-radar") }
fn merge_btn_eid(base: u64) -> u64 { eid_key(base, "merge-branches-btn") }
fn reset_btn_eid(base: u64) -> u64 { eid_key(base, "reset-radar-btn") }
fn merged_chk_eid(base: u64) -> u64 { eid_key(base, "merged-chk") }
fn unresolved_cnt_eid(base: u64) -> u64 { eid_key(base, "unresolved-cnt") }
fn matrix_grid_eid(base: u64) -> u64 { eid_key(base, "matrix-grid") }
fn matrix_head_row_eid(base: u64) -> u64 { eid_key(base, "matrix-head-row") }
fn ctab_strip_eid(base: u64) -> u64 { eid_key(base, "ctab-strip") }
fn ways_group_eid(base: u64) -> u64 { eid_key(base, "ways-radiogroup") }
fn picker_tx_eid(base: u64) -> u64 { eid_key(base, "picker-tx") }

fn head_col_eid(base: u64, col_idx: i64) -> u64 {
    eid_key(base, str("head-col-", col_idx))
}

fn hcol_op_eid(base: u64, col_idx: i64) -> u64 {
    eid_key(base, str("cr-hcol-op-", col_idx))
}

fn hcol_pop_eid(base: u64, col_idx: i64) -> u64 {
    eid_key(base, str("hcol-pop-", col_idx))
}

fn hcol_pop_hit_eid(base: u64, col_idx: i64) -> u64 {
    eid_key(base, str("hcol-pop-hit-", col_idx))
}

fn kpi_files_eid(base: u64, col_idx: i64) -> u64 {
    eid_key(base, str("kpi-f-", col_idx))
}

fn kpi_open_eid(base: u64, col_idx: i64) -> u64 {
    eid_key(base, str("kpi-o-", col_idx))
}

fn kpi_kept_eid(base: u64, col_idx: i64) -> u64 {
    eid_key(base, str("kpi-k-", col_idx))
}

fn frow_eid(base: u64, row_idx: i64) -> u64 {
    eid_key(base, str("frow-", row_idx))
}

fn frow_chk_eid(base: u64, row_idx: i64) -> u64 {
    eid_key(base, str("frow-chk-", row_idx))
}

fn row_op_eid(base: u64, row_idx: i64) -> u64 {
    eid_key(base, str("cr-row-op-", row_idx))
}

fn cell_eid(base: u64, row_idx: i64, col_idx: i64) -> u64 {
    eid_key(base, str("cell-", row_idx, "-", col_idx))
}

fn cell_bw_eid(base: u64, row_idx: i64, col_idx: i64) -> u64 {
    eid_key(base, str("cr-bw-", row_idx, "-", col_idx))
}

fn cell_pop_eid(base: u64, row_idx: i64, col_idx: i64) -> u64 {
    eid_key(base, str("cell-pop-", row_idx, "-", col_idx))
}

fn cell_pop_hit_eid(base: u64, row_idx: i64, col_idx: i64) -> u64 {
    eid_key(base, str("cell-pop-hit-", row_idx, "-", col_idx))
}

fn cell_lns_eid(base: u64, row_idx: i64, col_idx: i64) -> u64 {
    eid_key(base, str("cell-lns-", row_idx, "-", col_idx))
}

fn ctab_eid(base: u64, path: const u8[:]) -> u64 {
    eid_key(base, str("ctab-", path))
}

fn ctab_chk_eid(base: u64, path: const u8[:]) -> u64 {
    eid_key(base, str("ctab-chk-", path))
}

fn way_card_eid(base: u64, path: const u8[:], agent_id: const u8[:]) -> u64 {
    eid_key(base, str("way-", path, "-", agent_id))
}

fn way_op_eid(base: u64, path: const u8[:], agent_id: const u8[:]) -> u64 {
    eid_key(base, str("way-op-", path, "-", agent_id))
}

fn way_ln_eid(base: u64, path: const u8[:], agent_id: const u8[:]) -> u64 {
    eid_key(base, str("way-ln-", path, "-", agent_id))
}

fn way_chk_eid(base: u64, path: const u8[:], agent_id: const u8[:]) -> u64 {
    eid_key(base, str("way-chk-", path, "-", agent_id))
}

// --- UTF-8 Safe Bounded Buffers & General Helpers ---

fn utf8_clip(src: const u8[:], cap: i64) -> i64 {
    var n = min(src.len, cap);
    while n > 0 && n < src.len && (src[n] & 0xc0) == 0x80 {
        n -= 1;
    }
    n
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

fn buf160(src: const u8[:]) -> u8[..160] {
    var out: u8[..160] = [];
    let n = utf8_clip(src, 160);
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

fn contains_ci(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 || needle.len > hay.len { return false; }
    var start: i64 = 0;
    let limit = hay.len - needle.len;
    while start <= limit {
        var matched = true;
        var off: i64 = 0;
        while off < needle.len {
            var ch_a = hay[start + off];
            var ch_b = needle[off];
            if ch_a >= 'A' && ch_a <= 'Z' { ch_a += 32; }
            if ch_b >= 'A' && ch_b <= 'Z' { ch_b += 32; }
            if ch_a != ch_b {
                matched = false;
                break;
            }
            off += 1;
        }
        if matched { return true; }
        start += 1;
    }
    false
}

fn contains_i64(items: const i64[:], needle: i64) -> bool {
    var idx: i64 = 0;
    while idx < items.len {
        if items[idx] == needle { return true; }
        idx += 1;
    }
    false
}

fn frac_f32(val: f32) -> f32 {
    let f = val - (floor(val as f64) as f32);
    if f < 0.0 { f + 1.0 } else { f }
}

fn el_items_baseline(el: kui_ui::El) -> kui_ui::El {
    el.ui.nodes[el.idx].style.align_items = kui_ui::Align.Baseline;
    el
}

fn radar_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.055), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

// --- Public Data Types, Constructors & Builders (1:1 with conflict_radar.rs) ---

// One resolved file -> agent mapping entry (pure-K counterpart of `HashMap<SharedString, SharedString>`).
struct RadarResolution {
    path: u8[..96] = [],
    agent_id: u8[..48] = [],
}

fn resolution_new(path: const u8[:], agent_id: const u8[:]) -> RadarResolution {
    RadarResolution {
        path: buf96(path),
        agent_id: buf48(agent_id),
    }
}

// Events emitted by `ConflictRadar` (exact Rust variant names & payloads).
enum ConflictRadarEvent {
    Resolved {
        path: u8[..96],
        agent_id: u8[..48],
    },
    SelectedFile {
        path: u8[..96],
    },
    MergeBranches {
        resolutions: RadarResolution[..16],
    },
    Reset,
}

// Execution state of a branch agent column in `ConflictRadar`.
enum RadarAgentStatus {
    Running,
    Done,
}

// One parallel coding agent working on its own branch.
struct RadarAgent {
    id: u8[..48] = [],
    name: u8[..48] = [],
    has_name_zh: bool = false,
    name_zh: u8[..48] = [],
    has_model: bool = false,
    model: u8[..96] = [],
    has_color: bool = false,
    color: kgpui::Hsla = kgpui::transparent_black(),
    status: RadarAgentStatus = RadarAgentStatus.Done,
}

fn agent_new(id: const u8[:], name: const u8[:]) -> RadarAgent {
    RadarAgent {
        id: buf48(id),
        name: buf48(name),
        has_name_zh: false,
        name_zh: [],
        has_model: false,
        model: [],
        has_color: false,
        color: kgpui::transparent_black(),
        status: RadarAgentStatus.Done,
    }
}

fn new(id: const u8[:], name: const u8[:]) -> RadarAgent {
    agent_new(id, name)
}

fn with_name_zh(ag: RadarAgent, name_zh: const u8[:]) -> RadarAgent {
    var out = ag;
    out.has_name_zh = true;
    out.name_zh = buf48(name_zh);
    out
}

fn with_model(ag: RadarAgent, model: const u8[:]) -> RadarAgent {
    var out = ag;
    out.has_model = true;
    out.model = buf96(model);
    out
}

fn with_color(ag: RadarAgent, color: kgpui::Hsla) -> RadarAgent {
    var out = ag;
    out.has_color = true;
    out.color = color;
    out
}

fn with_status(ag: RadarAgent, status: RadarAgentStatus) -> RadarAgent {
    var out = ag;
    out.status = status;
    out
}

fn agent_display_name(ag: const RadarAgent&, zh: bool) -> const u8[:] {
    if zh && ag.has_name_zh { return ag.name_zh; }
    ag.name
}

// Infer provider avatar seed from `model`, falling back to `id` + `name` (exact Rust L1759-1797).
fn radar_avatar_seed(ag: const RadarAgent&) -> const u8[:] {
    if ag.has_model && ag.model.len > 0 {
        if contains_ci(ag.model, "claude")
            || contains_ci(ag.model, "opus")
            || contains_ci(ag.model, "sonnet")
            || contains_ci(ag.model, "haiku")
            || contains_ci(ag.model, "anthropic")
        {
            return "claude";
        }
        if contains_ci(ag.model, "gemini") { return "gemini"; }
        if contains_ci(ag.model, "deepseek") { return "deepseek"; }
        if contains_ci(ag.model, "mistral") || contains_ci(ag.model, "codestral") { return "mistral"; }
        if contains_ci(ag.model, "qwen") { return "qwen"; }
        if contains_ci(ag.model, "llama") { return "llama"; }
        if contains_ci(ag.model, "grok") { return "grok"; }
        if contains_ci(ag.model, "gpt") || contains_ci(ag.model, "openai") || contains_ci(ag.model, "codex") {
            return "gpt";
        }
    }
    var combined: u8[..104] = [];
    combined.append(ag.id);
    combined.append(" ");
    combined.append(ag.name);
    if contains_ci(combined, "checkout") || contains_ci(combined, "claude") || contains_ci(combined, "lead") {
        return "claude";
    }
    if contains_ci(combined, "retri") || contains_ci(combined, "gemini") || contains_ci(combined, "review") {
        return "gemini";
    }
    if contains_ci(combined, "deepseek") { return "deepseek"; }
    if contains_ci(combined, "mistral") { return "mistral"; }
    "gpt"
}

// One agent's line-range modification inside a `RadarFile`.
struct RadarEdit {
    agent_id: u8[..48] = [],
    line_start: i64 = 1,
    line_end: i64 = 1,
    has_summary: bool = false,
    summary: u8[..160] = [],
    has_summary_zh: bool = false,
    summary_zh: u8[..160] = [],
    active: bool = false,
}

fn edit_new(agent_id: const u8[:], start_line: i64, end_line: i64) -> RadarEdit {
    let lo = min(start_line, end_line);
    let hi = max(start_line, end_line);
    RadarEdit {
        agent_id: buf48(agent_id),
        line_start: lo,
        line_end: hi,
        has_summary: false,
        summary: [],
        has_summary_zh: false,
        summary_zh: [],
        active: false,
    }
}

fn new(agent_id: const u8[:], start_line: i64, end_line: i64) -> RadarEdit {
    edit_new(agent_id, start_line, end_line)
}

fn with_summary(ed: RadarEdit, summary: const u8[:], summary_zh: const u8[:] = "") -> RadarEdit {
    var out = ed;
    out.has_summary = true;
    out.summary = buf160(summary);
    if summary_zh.len > 0 {
        out.has_summary_zh = true;
        out.summary_zh = buf160(summary_zh);
    } else {
        out.has_summary_zh = false;
        out.summary_zh = [];
    }
    out
}

fn with_active(ed: RadarEdit, active: bool) -> RadarEdit {
    var out = ed;
    out.active = active;
    out
}

fn edit_display_summary(ed: const RadarEdit&, zh: bool) -> const u8[:], bool {
    if !ed.has_summary { return "", false; }
    if zh && ed.has_summary_zh { return ed.summary_zh, true; }
    return ed.summary, true;
}

// One repository file row in `ConflictRadar` (dir/file and overlaps are derived dynamically).
struct RadarFile {
    path: u8[..96] = [],
    edits: RadarEdit[..8] = [],
}

fn file_new(path: const u8[:], edits: const RadarEdit[:]) -> RadarFile {
    var out = RadarFile {
        path: buf96(path),
        edits: [],
    };
    var idx: i64 = 0;
    while idx < edits.len && out.edits.len < MAX_EDITS {
        out.edits.push(edits[idx]);
        idx += 1;
    }
    out
}

fn new(path: const u8[:], edits: const RadarEdit[:]) -> RadarFile {
    file_new(path, edits)
}

// --- Pure Algorithmic Helpers (1:1 with conflict_radar.rs L190-205, L1751-1757) ---

// Split a repository path into `(dir_with_trailing_slash, filename)`.
fn split_dir_file(path: const u8[:]) -> const u8[:], const u8[:] {
    var last_slash: i64 = -1;
    var idx: i64 = 0;
    while idx < path.len {
        if path[idx] == '/' { last_slash = idx; }
        idx += 1;
    }
    if last_slash >= 0 {
        return path[0..(last_slash + 1)], path[(last_slash + 1)..path.len];
    }
    return "", path;
}

fn find_agent_index(agents: const RadarAgent[:], agent_id: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < agents.len {
        if bytes_eq(agents[idx].id, agent_id) { return idx; }
        idx += 1;
    }
    -1
}

// Return sorted column indices of `agents` whose edits in `edits` overlap in line range
// with at least one other distinct agent.
fn overlapping_agent_columns(agents: const RadarAgent[:], edits: const RadarEdit[:]) -> i64[..12] {
    var cols: i64[..12] = [];
    var idx_a: i64 = 0;
    while idx_a < edits.len {
        let ed_a .= edits[idx_a];
        var overlaps_any = false;
        var idx_b: i64 = 0;
        while idx_b < edits.len {
            if idx_a != idx_b {
                let ed_b .= edits[idx_b];
                if !bytes_eq(ed_a.agent_id, ed_b.agent_id)
                    && ed_a.line_start <= ed_b.line_end
                    && ed_b.line_start <= ed_a.line_end
                {
                    overlaps_any = true;
                    break;
                }
            }
            idx_b += 1;
        }
        if overlaps_any {
            let col_idx = find_agent_index(agents, ed_a.agent_id);
            if col_idx >= 0 && !contains_i64(cols, col_idx) && cols.len < MAX_AGENTS {
                cols.push(col_idx);
            }
        }
        idx_a += 1;
    }
    // Insertion sort ascending
    var si: i64 = 1;
    while si < cols.len {
        let key_val = cols[si];
        var sj = si - 1;
        while sj >= 0 && cols[sj] > key_val {
            cols[sj + 1] = cols[sj];
            sj -= 1;
        }
        cols[sj + 1] = key_val;
        si += 1;
    }
    cols
}

fn find_edit_index_for_agent(edits: const RadarEdit[:], agent_id: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < edits.len {
        if bytes_eq(edits[idx].agent_id, agent_id) { return idx; }
        idx += 1;
    }
    -1
}

fn file_has_agent_edit(edits: const RadarEdit[:], agent_id: const u8[:]) -> bool {
    find_edit_index_for_agent(edits, agent_id) >= 0
}

fn find_resolution_index(entries: const RadarResolution[:], path: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < entries.len {
        if bytes_eq(entries[idx].path, path) { return idx; }
        idx += 1;
    }
    -1
}

fn count_running_agents(agents: const RadarAgent[:]) -> i64 {
    var cnt: i64 = 0;
    var idx: i64 = 0;
    while idx < agents.len {
        if agents[idx].status == RadarAgentStatus.Running { cnt += 1; }
        idx += 1;
    }
    cnt
}

fn count_files_touched(files: const RadarFile[:], agent_id: const u8[:]) -> i64 {
    var cnt: i64 = 0;
    var idx: i64 = 0;
    while idx < files.len {
        if file_has_agent_edit(files[idx].edits, agent_id) { cnt += 1; }
        idx += 1;
    }
    cnt
}

fn count_open_conflicts_for_agent(
    agents: const RadarAgent[:],
    files: const RadarFile[:],
    resolved: const RadarResolution[:],
    col_idx: i64,
) -> i64 {
    var cnt: i64 = 0;
    var idx: i64 = 0;
    while idx < files.len {
        let cols = overlapping_agent_columns(agents, files[idx].edits);
        if cols.len >= 2
            && contains_i64(cols, col_idx)
            && find_resolution_index(resolved, files[idx].path) < 0
        {
            cnt += 1;
        }
        idx += 1;
    }
    cnt
}

fn count_kept_for_agent(resolved: const RadarResolution[:], agent_id: const u8[:]) -> i64 {
    var cnt: i64 = 0;
    var idx: i64 = 0;
    while idx < resolved.len {
        if bytes_eq(resolved[idx].agent_id, agent_id) { cnt += 1; }
        idx += 1;
    }
    cnt
}

fn collect_conflict_file_indices(agents: const RadarAgent[:], files: const RadarFile[:]) -> i64[..16] {
    var out: i64[..16] = [];
    var idx: i64 = 0;
    while idx < files.len && out.len < MAX_FILES {
        let cols = overlapping_agent_columns(agents, files[idx].edits);
        if cols.len >= 2 { out.push(idx); }
        idx += 1;
    }
    out
}

fn edit_line_bounds(edits: const RadarEdit[:]) -> i64, i64 {
    if edits.len == 0 { return 1, 1; }
    var lo = edits[0].line_start;
    var hi = edits[0].line_end;
    var idx: i64 = 1;
    while idx < edits.len {
        if edits[idx].line_start < lo { lo = edits[idx].line_start; }
        if edits[idx].line_end > hi { hi = edits[idx].line_end; }
        idx += 1;
    }
    return lo, hi;
}

// --- Default Dataset (1:1 with conflict_radar.rs L1799-1859) ---

fn default_agents() -> RadarAgent[..12] {
    var out: RadarAgent[..12] = [];
    out.push(
        agent_new("checkout", "Checkout")
            .with_name_zh("结账流")
            .with_model("Claude Sonnet · feat/checkout")
            .with_color(kui_ui::rgb(0xd97757)),
    );
    out.push(
        agent_new("stripe", "Stripe v2")
            .with_name_zh("Stripe v2")
            .with_model("GPT-6 Sol · feat/stripe-v2")
            .with_color(kui_ui::rgb(0x0190fe)),
    );
    out.push(
        agent_new("retries", "Retries")
            .with_name_zh("幂等重试")
            .with_model("Gemini 3.8 · feat/idempotent-retry")
            .with_color(kui_ui::rgb(0xa651f0)),
    );
    out
}

fn default_files() -> RadarFile[..16] {
    var out: RadarFile[..16] = [];

    var edits_0: RadarEdit[..2] = [];
    edits_0.push(
        edit_new("checkout", 42, 78).with_summary(
            "Validates card intent client-side before confirming payment.",
            "在确认扣款前先于客户端校验支付意图状态与金额一致性。",
        ),
    );
    edits_0.push(
        edit_new("stripe", 54, 92).with_summary(
            "Delegates confirmation to Stripe PaymentElement and webhook callback.",
            "统一交由 Stripe PaymentElement 与服务端异步回调确认扣款。",
        ),
    );
    out.push(file_new("src/checkout/payment.ts", edits_0));

    var edits_1: RadarEdit[..1] = [];
    edits_1.push(edit_new("checkout", 12, 46));
    out.push(file_new("src/checkout/receipt.tsx", edits_1));

    var edits_2: RadarEdit[..2] = [];
    edits_2.push(
        edit_new("stripe", 18, 55).with_summary(
            "Pins Stripe SDK API 2026-08 with typed idempotency headers.",
            "锁定 Stripe 2026-08 版协议并生成强类型幂等请求头。",
        ),
    );
    edits_2.push(
        edit_new("retries", 36, 70).with_summary(
            "Wraps stripe.paymentIntents with jittered exponential backoff.",
            "为 paymentIntents 接口封装带随机抖动的指数退避重试层。",
        ),
    );
    out.push(file_new("src/lib/stripe.ts", edits_2));

    var edits_3: RadarEdit[..2] = [];
    edits_3.push(edit_new("checkout", 10, 38));
    edits_3.push(edit_new("retries", 112, 154));
    out.push(file_new("tests/checkout.spec.ts", edits_3));

    var edits_4: RadarEdit[..1] = [];
    edits_4.push(edit_new("retries", 1, 64));
    out.push(file_new("src/lib/retry.ts", edits_4));

    var edits_5: RadarEdit[..1] = [];
    edits_5.push(edit_new("stripe", 14, 19));
    out.push(file_new("package.json", edits_5));

    out
}

// --- Primary Component State ---

struct ConflictRadar {
    id_buf: u8[..64] = [],
    title: u8[..96] = [],
    has_title_zh: bool = true,
    title_zh: u8[..96] = [],
    agents: RadarAgent[..12] = [],
    files: RadarFile[..16] = [],
    resolved_entries: RadarResolution[..16] = [],
    has_selected_path: bool = false,
    selected_path: u8[..96] = [],
    hovered_agent_col: i64 = -1,
    hovered_cell_row: i64 = -1,
    hovered_cell_col: i64 = -1,
    hover_dismissed_eid: u64 = 0,
    merged: bool = false,
    loading: bool = false,
    empty: bool = false,
    started_at: f64 = -1.0,
    measured_width: f32 = 580.0,
    event_log: ConflictRadarEvent[..24] = [],
}

fn push_event(cr: ConflictRadar&, ev: ConflictRadarEvent) {
    if cr.event_log.len < MAX_EVENTS {
        cr.event_log.push(ev);
    }
}

fn sync_selected_conflict(cr: ConflictRadar&) {
    cr.has_selected_path = false;
    cr.selected_path = [];
    var idx: i64 = 0;
    while idx < cr.files.len {
        let cols = overlapping_agent_columns(cr.agents, cr.files[idx].edits);
        if cols.len >= 2 {
            cr.has_selected_path = true;
            cr.selected_path = cr.files[idx].path;
            return;
        }
        idx += 1;
    }
}

fn new(id: const u8[:] = "conflict-radar") -> ConflictRadar {
    var cr = ConflictRadar {
        id_buf: buf64(id),
        title: buf96("Parallel work"),
        has_title_zh: true,
        title_zh: buf96("多分支并行冲突雷达"),
        agents: default_agents(),
        files: default_files(),
        resolved_entries: [],
        has_selected_path: false,
        selected_path: [],
        hovered_agent_col: -1,
        hovered_cell_row: -1,
        hovered_cell_col: -1,
        hover_dismissed_eid: 0,
        merged: false,
        loading: false,
        empty: false,
        started_at: kui_ui::now_secs(),
        measured_width: 580.0,
        event_log: [],
    };
    sync_selected_conflict(cr);
    cr
}

fn populate_default_radar(cr: ConflictRadar&) {
    cr = new("conflict-radar");
}

// --- Builders (1:1 with conflict_radar.rs L291-334) ---

fn with_title(cr: ConflictRadar, title: const u8[:]) -> ConflictRadar {
    var out = cr;
    out.title = buf96(title);
    out.has_title_zh = false;
    out.title_zh = [];
    out
}

fn with_title_zh(cr: ConflictRadar, title_zh: const u8[:]) -> ConflictRadar {
    var out = cr;
    out.has_title_zh = true;
    out.title_zh = buf96(title_zh);
    out
}

fn with_agents(cr: ConflictRadar, agents: const RadarAgent[:]) -> ConflictRadar {
    var out = cr;
    out.agents.clear();
    var idx: i64 = 0;
    while idx < agents.len && out.agents.len < MAX_AGENTS {
        out.agents.push(agents[idx]);
        idx += 1;
    }
    sync_selected_conflict(out);
    out
}

fn with_files(cr: ConflictRadar, files: const RadarFile[:]) -> ConflictRadar {
    var out = cr;
    out.files.clear();
    var idx: i64 = 0;
    while idx < files.len && out.files.len < MAX_FILES {
        out.files.push(files[idx]);
        idx += 1;
    }
    sync_selected_conflict(out);
    out
}

fn with_resolved(cr: ConflictRadar, entries: const RadarResolution[:]) -> ConflictRadar {
    var out = cr;
    out.resolved_entries.clear();
    var idx: i64 = 0;
    while idx < entries.len {
        let existing = find_resolution_index(out.resolved_entries, entries[idx].path);
        if existing >= 0 {
            out.resolved_entries[existing].agent_id = entries[idx].agent_id;
        } else if out.resolved_entries.len < MAX_FILES {
            out.resolved_entries.push(entries[idx]);
        }
        idx += 1;
    }
    out
}

fn with_loading(cr: ConflictRadar, loading: bool) -> ConflictRadar {
    var out = cr;
    out.loading = loading;
    out
}

fn with_empty(cr: ConflictRadar, empty: bool) -> ConflictRadar {
    var out = cr;
    out.empty = empty;
    out
}

// --- Queries & Mutators (1:1 with conflict_radar.rs L336-419) ---

fn id(cr: const ConflictRadar&) -> const u8[:] {
    cr.id_buf
}

fn resolved(cr: const ConflictRadar&) -> const RadarResolution[:] {
    cr.resolved_entries
}

fn resolved_for(cr: const ConflictRadar&, path: const u8[:]) -> const u8[:], bool {
    let idx = find_resolution_index(cr.resolved_entries, path);
    if idx >= 0 { return cr.resolved_entries[idx].agent_id, true; }
    return "", false;
}

fn selected_path(cr: const ConflictRadar&) -> const u8[:], bool {
    if cr.has_selected_path { return cr.selected_path, true; }
    return "", false;
}

fn is_merged(cr: const ConflictRadar&) -> bool {
    cr.merged
}

fn unresolved_conflict_count(cr: const ConflictRadar&) -> i64 {
    var cnt: i64 = 0;
    var idx: i64 = 0;
    while idx < cr.files.len {
        let cols = overlapping_agent_columns(cr.agents, cr.files[idx].edits);
        if cols.len >= 2 && find_resolution_index(cr.resolved_entries, cr.files[idx].path) < 0 {
            cnt += 1;
        }
        idx += 1;
    }
    cnt
}

fn can_merge(cr: const ConflictRadar&) -> bool {
    if cr.merged || cr.files.len == 0 { return false; }
    if count_running_agents(cr.agents) > 0 { return false; }
    unresolved_conflict_count(cr) == 0
}

fn resolve_conflict(cr: ConflictRadar&, path: const u8[:], agent_id: const u8[:]) -> bool {
    var file_idx: i64 = -1;
    var scan: i64 = 0;
    while scan < cr.files.len {
        if bytes_eq(cr.files[scan].path, path) {
            file_idx = scan;
            break;
        }
        scan += 1;
    }
    if file_idx < 0 { return false; }

    let cols = overlapping_agent_columns(cr.agents, cr.files[file_idx].edits);
    if cols.len < 2 { return false; }

    let key_buf = cr.files[file_idx].path;
    let val_buf = buf48(agent_id);
    let existing = find_resolution_index(cr.resolved_entries, key_buf);
    if existing >= 0 {
        cr.resolved_entries[existing].agent_id = val_buf;
    } else if cr.resolved_entries.len < MAX_FILES {
        cr.resolved_entries.push(RadarResolution { path: key_buf, agent_id: val_buf });
    }
    cr.merged = false;

    // Auto-focus next unresolved conflict if one exists
    var next_scan: i64 = 0;
    while next_scan < cr.files.len {
        let next_cols = overlapping_agent_columns(cr.agents, cr.files[next_scan].edits);
        if next_cols.len >= 2 && find_resolution_index(cr.resolved_entries, cr.files[next_scan].path) < 0 {
            cr.has_selected_path = true;
            cr.selected_path = cr.files[next_scan].path;
            break;
        }
        next_scan += 1;
    }

    push_event(cr, ConflictRadarEvent.Resolved { path: key_buf, agent_id: val_buf });
    true
}

fn select_file(cr: ConflictRadar&, path: const u8[:]) -> bool {
    let key_buf = buf96(path);
    cr.has_selected_path = true;
    cr.selected_path = key_buf;
    push_event(cr, ConflictRadarEvent.SelectedFile { path: key_buf });
    true
}

fn merge_branches(cr: ConflictRadar&) -> bool {
    if !can_merge(cr) { return false; }
    cr.merged = true;
    var snapshot: RadarResolution[..16] = [];
    var idx: i64 = 0;
    while idx < cr.resolved_entries.len && snapshot.len < MAX_FILES {
        snapshot.push(cr.resolved_entries[idx]);
        idx += 1;
    }
    push_event(cr, ConflictRadarEvent.MergeBranches { resolutions: snapshot });
    true
}

fn reset_resolutions(cr: ConflictRadar&) {
    cr.resolved_entries.clear();
    cr.merged = false;
    sync_selected_conflict(cr);
    push_event(cr, ConflictRadarEvent.Reset);
}

fn events(cr: const ConflictRadar&) -> const ConflictRadarEvent[:] {
    cr.event_log
}

fn drain_events(cr: ConflictRadar&) -> ConflictRadarEvent[..24] {
    var out: ConflictRadarEvent[..24] = [];
    var idx: i64 = 0;
    while idx < cr.event_log.len && out.len < MAX_EVENTS {
        out.push(cr.event_log[idx]);
        idx += 1;
    }
    cr.event_log.clear();
    out
}

// --- Interaction & Keyboard Dispatch ---

fn target_conflict_file_index(cr: const ConflictRadar&, conflict_indices: const i64[:]) -> i64 {
    if conflict_indices.len == 0 { return -1; }
    if cr.has_selected_path {
        var idx: i64 = 0;
        while idx < conflict_indices.len {
            let fi = conflict_indices[idx];
            if bytes_eq(cr.files[fi].path, cr.selected_path) { return fi; }
            idx += 1;
        }
    }
    conflict_indices[0]
}

fn update_hover_state(cr: ConflictRadar&, ui: kui_ui::Ui&, base: u64) {
    let prev_col = cr.hovered_agent_col;
    let prev_row = cr.hovered_cell_row;
    let prev_ccol = cr.hovered_cell_col;

    let hov = ui.hovered_eid;
    if hov != cr.hover_dismissed_eid {
        cr.hover_dismissed_eid = 0;
    }

    cr.hovered_agent_col = -1;
    cr.hovered_cell_row = -1;
    cr.hovered_cell_col = -1;
    if cr.hover_dismissed_eid != 0 {
        return;
    }

    if hov != 0 && hov != cr.hover_dismissed_eid {
        var col_i: i64 = 0;
        while col_i < cr.agents.len {
            if hov == head_col_eid(base, col_i) {
                cr.hovered_agent_col = col_i;
                break;
            }
            col_i += 1;
        }
        if cr.hovered_agent_col < 0 {
            var row_i: i64 = 0;
            while row_i < cr.files.len {
                var cell_c: i64 = 0;
                while cell_c < cr.agents.len {
                    if hov == cell_eid(base, row_i, cell_c) {
                        cr.hovered_cell_row = row_i;
                        cr.hovered_cell_col = cell_c;
                        break;
                    }
                    cell_c += 1;
                }
                if cr.hovered_cell_row >= 0 { break; }
                row_i += 1;
            }
        }
    }

    // Header bounds win over overlapping tooltips so column inspection stays reachable.
    // An open tooltip or KPI panel still keeps its own inspection while the pointer is on it.
    var over_open_panel = false;
    if prev_col >= 0 {
        let pop_b = ui.bounds_of(hcol_pop_hit_eid(base, prev_col));
        over_open_panel = pop_b.size.width > 1.0 && pop_b.contains(ui.mouse_pos);
    }
    if !over_open_panel && prev_row >= 0 && prev_ccol >= 0 {
        let tip_b = ui.bounds_of(cell_pop_hit_eid(base, prev_row, prev_ccol));
        over_open_panel = tip_b.size.width > 1.0 && tip_b.contains(ui.mouse_pos);
    }
    if cr.hovered_agent_col < 0 && !over_open_panel {
        var col_i: i64 = 0;
        while col_i < cr.agents.len {
            let hb = ui.bounds_of(head_col_eid(base, col_i));
            if hb.size.width > 1.0 && hb.contains(ui.mouse_pos) {
                cr.hovered_agent_col = col_i;
                cr.hovered_cell_row = -1;
                cr.hovered_cell_col = -1;
                break;
            }
            col_i += 1;
        }
    }

    if hov != 0 && hov != cr.hover_dismissed_eid {
        // An open KPI popover keeps the column. A closing popover must not
        // steal the cell underneath after the pointer has already left.
        if cr.hovered_agent_col < 0 && cr.hovered_cell_row < 0 && prev_col >= 0
            && hov == hcol_pop_hit_eid(base, prev_col)
        {
            cr.hovered_agent_col = prev_col;
        }
        if cr.hovered_agent_col < 0 && cr.hovered_cell_row < 0 && prev_row >= 0 && prev_ccol >= 0
            && hov == cell_pop_hit_eid(base, prev_row, prev_ccol)
        {
            cr.hovered_cell_row = prev_row;
            cr.hovered_cell_col = prev_ccol;
        }
    }

    // Keep the KPI popover / cell tooltip open while the pointer is on the panel.
    if cr.hovered_agent_col < 0 && cr.hovered_cell_row < 0 && prev_col >= 0 {
        let pop_id = hcol_pop_hit_eid(base, prev_col);
        let pop_b = ui.bounds_of(pop_id);
        if ui.is_hovered(pop_id) || (pop_b.size.width > 1.0 && pop_b.contains(ui.mouse_pos)) {
            cr.hovered_agent_col = prev_col;
        }
    }
    if cr.hovered_agent_col < 0 && cr.hovered_cell_row < 0 && prev_row >= 0 && prev_ccol >= 0 {
        let tip_id = cell_pop_hit_eid(base, prev_row, prev_ccol);
        let tip_b = ui.bounds_of(tip_id);
        if ui.is_hovered(tip_id) || (tip_b.size.width > 1.0 && tip_b.contains(ui.mouse_pos)) {
            cr.hovered_cell_row = prev_row;
            cr.hovered_cell_col = prev_ccol;
        }
    }

    if cr.hovered_agent_col < 0 && cr.hovered_cell_row < 0 {
        var row_i: i64 = 0;
        while row_i < cr.files.len {
            var cell_c: i64 = 0;
            while cell_c < cr.agents.len {
                let cb = ui.bounds_of(cell_eid(base, row_i, cell_c));
                if cb.size.width > 1.0 && cb.contains(ui.mouse_pos) {
                    cr.hovered_cell_row = row_i;
                    cr.hovered_cell_col = cell_c;
                    break;
                }
                cell_c += 1;
            }
            if cr.hovered_cell_row >= 0 { break; }
            row_i += 1;
        }
    }

    if cr.hovered_agent_col != prev_col
        || cr.hovered_cell_row != prev_row
        || cr.hovered_cell_col != prev_ccol
    {
        ui.request_animation_frame();
    }
}

fn update_interactions(cr: ConflictRadar&, ui: kui_ui::Ui&, base: u64) {
    let is_empty_view = cr.empty || cr.agents.len == 0 || cr.files.len == 0;

    // 1. Empty state CTA ("Load parallel branches")
    if is_empty_view && !cr.loading {
        if ui.was_clicked(seed_radar_eid(base)) {
            cr.empty = false;
            if cr.agents.len == 0 { cr.agents = default_agents(); }
            if cr.files.len == 0 { cr.files = default_files(); }
            sync_selected_conflict(cr);
            ui.request_animation_frame();
        }
        return;
    }

    if cr.loading { return; }

    // 2. Escape dismisses hover popovers and focus ring
    if ui.key_pressed_named("Escape") {
        cr.hover_dismissed_eid = ui.hovered_eid;
        cr.hovered_agent_col = -1;
        cr.hovered_cell_row = -1;
        cr.hovered_cell_col = -1;
        ui.clear_focus();
        ui.request_animation_frame();
    } else {
        update_hover_state(cr, ui, base);
    }

    // 3. Header actions (Merge branches / Reset)
    if ui.was_clicked(merge_btn_eid(base)) {
        let _ = merge_branches(cr);
        ui.request_animation_frame();
    }
    if ui.was_clicked(reset_btn_eid(base)) {
        reset_resolutions(cr);
        ui.request_animation_frame();
    }

    // 4. Conflicting rows, conflict tabs, and resolution radio cards
    let conflict_indices = collect_conflict_file_indices(cr.agents, cr.files);
    let target_idx = target_conflict_file_index(cr, conflict_indices);

    // Check clicks on conflicting rows (row itself or any cell inside it) and switcher tabs
    var ci: i64 = 0;
    while ci < conflict_indices.len {
        let fi = conflict_indices[ci];
        var row_clicked = ui.was_clicked(frow_eid(base, fi)) || ui.was_clicked(ctab_eid(base, cr.files[fi].path));
        if !row_clicked {
            var cc: i64 = 0;
            while cc < cr.agents.len {
                if ui.was_clicked(cell_eid(base, fi, cc)) {
                    row_clicked = true;
                    break;
                }
                cc += 1;
            }
        }
        if row_clicked {
            let chosen_path = cr.files[fi].path;
            let _ = select_file(cr, chosen_path);
            ui.request_animation_frame();
            break;
        }
        ci += 1;
    }

    // Check clicks on resolution radio cards for the currently active target conflict
    if target_idx >= 0 {
        let target_path = cr.files[target_idx].path;
        let overlap_cols = overlapping_agent_columns(cr.agents, cr.files[target_idx].edits);
        var oi: i64 = 0;
        while oi < overlap_cols.len {
            let col_idx = overlap_cols[oi];
            let ag_id = cr.agents[col_idx].id;
            if ui.was_clicked(way_card_eid(base, target_path, ag_id)) {
                let _ = resolve_conflict(cr, target_path, ag_id);
                ui.request_animation_frame();
                break;
            }
            oi += 1;
        }
    }

    // 5. Keyboard navigation: Up/Down across conflict files, Left/Right across radio cards or tabs
    if conflict_indices.len > 0 {
        let up_pressed = ui.key_pressed_named("Up") || ui.key_pressed_named("ArrowUp");
        let down_pressed = ui.key_pressed_named("Down") || ui.key_pressed_named("ArrowDown");
        let left_pressed = ui.key_pressed_named("Left") || ui.key_pressed_named("ArrowLeft");
        let right_pressed = ui.key_pressed_named("Right") || ui.key_pressed_named("ArrowRight");

        let refreshed_target = target_conflict_file_index(cr, conflict_indices);
        var cur_cpos: i64 = 0;
        var scan_c: i64 = 0;
        while scan_c < conflict_indices.len {
            if conflict_indices[scan_c] == refreshed_target {
                cur_cpos = scan_c;
                break;
            }
            scan_c += 1;
        }

        if up_pressed || down_pressed {
            let step: i64 = if down_pressed { 1 } else { -1 };
            let next_cpos = (cur_cpos + step + conflict_indices.len) % conflict_indices.len;
            let next_fi = conflict_indices[next_cpos];
            let next_path = cr.files[next_fi].path;
            let _ = select_file(cr, next_path);
            ui.set_focus(frow_eid(base, next_fi), true);
            ui.request_animation_frame();
        } else if left_pressed || right_pressed {
            // If focus is currently on a conflict switcher tab, move across switcher tabs
            var focused_tab_pos: i64 = -1;
            var tc: i64 = 0;
            while tc < conflict_indices.len {
                if ui.is_focused(ctab_eid(base, cr.files[conflict_indices[tc]].path)) {
                    focused_tab_pos = tc;
                    break;
                }
                tc += 1;
            }
            if focused_tab_pos >= 0 {
                let step: i64 = if right_pressed { 1 } else { -1 };
                let next_tpos = (focused_tab_pos + step + conflict_indices.len) % conflict_indices.len;
                let next_fi = conflict_indices[next_tpos];
                let next_path = cr.files[next_fi].path;
                let _ = select_file(cr, next_path);
                ui.set_focus(ctab_eid(base, next_path), true);
                ui.request_animation_frame();
            } else if refreshed_target >= 0 {
                // Move keyboard focus across overlapping agent radio cards
                let target_path = cr.files[refreshed_target].path;
                let overlap_cols = overlapping_agent_columns(cr.agents, cr.files[refreshed_target].edits);
                if overlap_cols.len > 0 {
                    var focused_way: i64 = -1;
                    var wi: i64 = 0;
                    while wi < overlap_cols.len {
                        if ui.is_focused(way_card_eid(base, target_path, cr.agents[overlap_cols[wi]].id)) {
                            focused_way = wi;
                            break;
                        }
                        wi += 1;
                    }
                    let next_way = if focused_way >= 0 {
                        let step: i64 = if right_pressed { 1 } else { -1 };
                        (focused_way + step + overlap_cols.len) % overlap_cols.len
                    } else if right_pressed {
                        0
                    } else {
                        overlap_cols.len - 1
                    };
                    ui.set_focus(way_card_eid(base, target_path, cr.agents[overlap_cols[next_way]].id), true);
                    ui.request_animation_frame();
                }
            }
        }
    }
}

// --- Reusable Micro-Components ---

fn rolling_int_el(
    ui: kui_ui::Ui&,
    eid: u64,
    val: i64,
    prefix: const u8[:],
    suffix: const u8[:],
    size_px: f32,
    weight: kui_ui::FontWeight,
    color: kgpui::Hsla,
) -> kui_ui::El {
    let shown, dy = kui::pro_rolling_value(ui, eid, val);
    let rounded_v = round(shown) as i64;
    var buf: u8[..64] = [];
    buf.append(str(prefix, rounded_v, suffix));
    kui_ui::text_el(ui, buf)
        .relative()
        .top(dy)
        .text_size(size_px)
        .font_weight(weight)
        .text_color(color)
        .whitespace_nowrap()
}

fn radar_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    label: const u8[:],
    has_icon: bool,
    icon: kui::ProIcon,
    style_kind: kui::ProBtnStyle,
    p: kui::ProPalette,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "hov"), ui.is_hovered(eid));
    let down = kui::pro_snappy(ui, eid_key(eid, "prs"), ui.control_pressed(eid));

    let bg_rest = match style_kind {
        Primary => p.primary,
        Secondary => p.card,
        Ghost => kgpui::transparent_black(),
        Danger => p.red_soft,
        Subtle => p.subtle,
    };
    let bg_hov = match style_kind {
        Primary => kui::pro_mix_color(p.primary, p.on_primary, 0.12),
        Secondary => p.chip_hover,
        Ghost => p.hover,
        Danger => p.red.opacity(0.22),
        Subtle => p.hover,
    };
    let fg_rest = match style_kind {
        Primary => p.on_primary,
        Danger => p.red_ink,
        Ghost => p.text,
        _ => p.ink,
    };
    let bdr_c = match style_kind {
        Primary => kgpui::transparent_black(),
        Ghost => kgpui::transparent_black(),
        Danger => p.red.opacity(0.28),
        _ => p.line_strong,
    };

    let bg_cur = kui::pro_mix_color(bg_rest, bg_hov, hov);
    let fg_cur = if style_kind == kui::ProBtnStyle.Ghost {
        kui::pro_mix_color(fg_rest, p.ink, hov * 0.85)
    } else {
        fg_rest
    };

    var inner = kui_ui::div(ui)
        .relative()
        .top(0.5 * down)
        .flex_row()
        .items_center()
        .justify_center()
        .gap(5.0);
    if has_icon {
        inner = inner.child(kui::pro_icon(ui, icon, 13.0 * (1.0 - 0.05 * down), fg_cur));
    }
    inner = inner.child(
        kui_ui::text_el(ui, label)
            .text_size(12.5)
            .font_medium()
            .text_color(fg_cur)
            .whitespace_nowrap(),
    );

    var btn = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(label)
        .tab_index(0)
        .flex_none()
        .h(28.0)
        .px_pad(9.0)
        .rounded(7.0)
        .bg(bg_cur)
        .flex_row()
        .items_center()
        .justify_center()
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(inner);
    if bdr_c.a > 0.001 {
        btn = btn.border_1().border_color(bdr_c);
    }
    btn
}

fn legend_pill(
    ui: kui_ui::Ui&,
    bg: kgpui::Hsla,
    edge: kgpui::Hsla,
    lbl: const u8[:],
    txt_c: kgpui::Hsla,
) -> kui_ui::El {
    kui_ui::div(ui)
        .flex_none()
        .flex_row()
        .items_center()
        .gap(5.0)
        .child(
            kui_ui::div(ui)
                .w(12.0)
                .h(6.0)
                .rounded(3.0)
                .bg(bg)
                .border_1()
                .border_color(edge),
        )
        .child(
            kui_ui::text_el(ui, lbl)
                .text_size(11.0)
                .text_color(txt_c)
                .whitespace_nowrap(),
        )
}

fn kpi_mini_badge(
    ui: kui_ui::Ui&,
    num_eid: u64,
    num: i64,
    lbl: const u8[:],
    num_c: kgpui::Hsla,
    lbl_c: kgpui::Hsla,
    bg: kgpui::Hsla,
    border_c: kgpui::Hsla,
) -> kui_ui::El {
    kui_ui::div(ui)
        .flex_1()
        .h(24.0)
        .px_pad(5.0)
        .rounded(5.0)
        .bg(bg)
        .border_1()
        .border_color(border_c)
        .flex_row()
        .items_center()
        .justify_center()
        .gap(3.5)
        .child(rolling_int_el(ui, num_eid, num, "", "", 11.5, kui_ui::FontWeight.SemiBold, num_c))
        .child(
            kui_ui::text_el(ui, lbl)
                .text_size(10.5)
                .text_color(lbl_c)
                .whitespace_nowrap(),
        )
}

fn draw_conflict_connector(
    ui: kui_ui::Ui&,
    total_w: f32,
    col_w: f32,
    first_col: i64,
    last_col: i64,
    pulse_phase: f32,
    rm: bool,
    line_c: kgpui::Hsla,
    glow_c: kgpui::Hsla,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    let x0 = (first_col + 0.5) * col_w;
    let x1 = (last_col + 0.5) * col_w;
    let cy: f32 = 18.0;

    var base_pb = kui_ui::PathBuilder { .. };
    base_pb.move_to(kui_ui::point(x0, cy));
    base_pb.line_to(kui_ui::point(x1, cy));
    base_pb.stroke_into(dl, 1.75, line_c, false);

    if !rm && (x1 - x0) > 8.0 {
        let head = x0 + (x1 - x0) * pulse_phase;
        let span: f32 = 22.0;
        let gx0 = max(x0, head - span);
        let gx1 = min(x1, head + span);
        if gx1 > gx0 {
            var pulse_pb = kui_ui::PathBuilder { .. };
            pulse_pb.move_to(kui_ui::point(gx0, cy));
            pulse_pb.line_to(kui_ui::point(gx1, cy));
            pulse_pb.stroke_into(dl, 2.5, glow_c, false);
        }
    }
    kui_ui::canvas_el(ui, total_w, 36.0, dl.vertices)
}

// --- Section Builders (Extracted Helpers for libtcc -O2 Safety) ---

fn build_header(
    ui: kui_ui::Ui&,
    base: u64,
    title_str: const u8[:],
    merged: bool,
    ready: bool,
    running_n: i64,
    unresolved_n: i64,
    narrow_header: bool,
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    var action_el = kui_ui::div(ui).flex_none().flex_row().items_center().gap(6.0);
    if merged {
        action_el = action_el
            .child(
                kui_ui::div(ui)
                    .h(26.0)
                    .px_pad(9.0)
                    .rounded(6.0)
                    .bg(p.green_soft)
                    .flex_row()
                    .items_center()
                    .gap(5.0)
                    .child(kui::pro_check_draw(ui, merged_chk_eid(base), true, 13.0, false, p.green))
                    .child(
                        kui_ui::text_el(ui, kui::tr(ui, "Merged", "已合并分支"))
                            .text_size(12.0)
                            .font_medium()
                            .text_color(p.green_ink)
                            .whitespace_nowrap(),
                    ),
            )
            .child(radar_btn(
                ui,
                reset_btn_eid(base),
                kui::tr(ui, "Reset", "重置"),
                true,
                kui::ProIcon.Refresh,
                kui::ProBtnStyle.Ghost,
                p,
            ));
    } else if ready {
        action_el = action_el.child(radar_btn(
            ui,
            merge_btn_eid(base),
            kui::tr(ui, "Merge branches", "合并分支"),
            true,
            kui::ProIcon.GitBranch,
            kui::ProBtnStyle.Primary,
            p,
        ));
    } else if running_n > 0 {
        var wait_buf: u8[..48] = [];
        if zh {
            wait_buf.append(str("等待 ", running_n, " 个分支完成"));
        } else {
            wait_buf.append(str("Waiting for ", running_n, " agents"));
        }
        action_el = action_el.child(
            kui_ui::div(ui)
                .h(26.0)
                .px_pad(9.0)
                .rounded(6.0)
                .bg(p.chip)
                .border_1()
                .border_color(p.line)
                .flex_row()
                .items_center()
                .child(
                    kui_ui::text_el(ui, wait_buf)
                        .text_size(12.0)
                        .font_medium()
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                ),
        );
    } else {
        let prefix: const u8[:] = if zh { "剩余 " } else { "" };
        let suffix: const u8[:] = if zh {
            " 处冲突待解"
        } else if unresolved_n == 1 {
            " conflict left"
        } else {
            " conflicts left"
        };
        action_el = action_el.child(
            kui_ui::div(ui)
                .h(26.0)
                .px_pad(9.0)
                .rounded(6.0)
                .bg(p.chip)
                .border_1()
                .border_color(p.line)
                .flex_row()
                .items_center()
                .child(rolling_int_el(
                    ui,
                    unresolved_cnt_eid(base),
                    unresolved_n,
                    prefix,
                    suffix,
                    12.0,
                    kui_ui::FontWeight.Medium,
                    p.muted,
                )),
        );
    }

    let legend_row = kui_ui::div(ui)
        .flex_none()
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(10.0)
        .child(legend_pill(
            ui,
            p.blue.opacity(0.24),
            p.blue.opacity(0.55),
            kui::tr(ui, "Changed", "已改"),
            p.muted,
        ))
        .child(legend_pill(
            ui,
            p.orange.opacity(0.26),
            p.orange,
            kui::tr(ui, "Conflict", "冲突"),
            p.muted,
        ))
        .child(legend_pill(
            ui,
            p.green.opacity(0.24),
            p.green,
            kui::tr(ui, "Kept", "采纳"),
            p.muted,
        ));

    if narrow_header {
        return kui_ui::div(ui)
            .w_full()
            .min_h(52.0)
            .px_pad(12.0)
            .py_pad(8.0)
            .border_b_1()
            .border_color(p.line)
            .flex_col()
            .gap(6.0)
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .flex_row()
                    .items_center()
                    .gap(8.0)
                    .child(kui_ui::svg_el(ui, RADAR_ICON_SVG, 16.0, 16.0, p.accent_info))
                    .child(
                        kui_ui::div(ui)
                            .flex_1()
                            .min_w_0()
                            .child(
                                kui_ui::text_el(ui, title_str)
                                    .text_size(13.5)
                                    .font_medium()
                                    .text_color(p.strong)
                                    .truncate(),
                            ),
                    )
                    .child(action_el),
            )
            .child(legend_row);
    }

    kui_ui::div(ui)
        .w_full()
        .h(52.0)
        .pl(16.0)
        .pr(12.0)
        .border_b_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .gap(10.0)
        .child(kui_ui::svg_el(ui, RADAR_ICON_SVG, 16.0, 16.0, p.accent_info))
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .child(
                    kui_ui::text_el(ui, title_str)
                        .text_size(13.5)
                        .font_medium()
                        .text_color(p.strong)
                        .truncate(),
                ),
        )
        .child(legend_row)
        .child(action_el)
}

fn build_loading_body(
    ui: kui_ui::Ui&,
    base: u64,
    card_w: f32,
    elapsed_secs: f32,
) -> kui_ui::El {
    let phase = frac_f32(elapsed_secs * 0.9);
    let sk_w = min(520.0, max(120.0, card_w - 32.0));
    kui_ui::div(ui)
        .id_u64(loading_eid(base))
        .w_full()
        .p(16.0)
        .flex_col()
        .gap(10.0)
        .child(kui::pro_skeleton_bar_shimmer(ui, sk_w, 28.0, 6.0, phase))
        .child(kui::pro_skeleton_bar_shimmer(ui, sk_w, 28.0, 6.0, phase + 0.15))
        .child(kui::pro_skeleton_bar_shimmer(ui, sk_w, 28.0, 6.0, phase + 0.30))
        .child(kui::pro_skeleton_bar_shimmer(ui, sk_w, 96.0, 8.0, phase + 0.45))
}

fn build_empty_body(
    ui: kui_ui::Ui&,
    base: u64,
    p: kui::ProPalette,
) -> kui_ui::El {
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
                .child(kui::pro_icon(ui, kui::ProIcon.GitBranch, 18.0, p.muted)),
        )
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "No parallel branches", "暂无并行分支"))
                .text_size(14.0)
                .font_medium()
                .text_color(p.ink),
        )
        .child(
            kui_ui::div(ui)
                .max_w(320.0)
                .child(
                    kui_ui::text_el(
                        ui,
                        kui::tr(
                            ui,
                            "Run coding agents on sibling branches to inspect overlapping line edits before merge.",
                            "启动多分支编码智能体即可在合并前检测重叠行号冲突。",
                        ),
                    )
                        .text_size(13.0)
                        .line_height(19.0)
                        .text_color(p.muted)
                        .text_center(),
                ),
        )
        .child(
            kui_ui::div(ui)
                .pt(4.0)
                .child(radar_btn(
                    ui,
                    seed_radar_eid(base),
                    kui::tr(ui, "Load parallel branches", "载入并行分支"),
                    false,
                    kui::ProIcon.GitBranch,
                    kui::ProBtnStyle.Secondary,
                    p,
                )),
        )
}

fn build_header_cols(
    ui: kui_ui::Ui&,
    base: u64,
    agents: const RadarAgent[:],
    files: const RadarFile[:],
    resolved: const RadarResolution[:],
    hovered_agent_col: i64,
    active_col_focus: i64,
    col_w: f32,
    right_w: f32,
    card_w: f32,
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let head_px: f32 = if col_w < 88.0 { 4.0 } else { 8.0 };
    let head_gap: f32 = if col_w < 88.0 { 4.0 } else { 6.0 };
    let pop_w = min(214.0, max(168.0, card_w - 16.0));
    let file_col_w = max(0.0, card_w - right_w);

    var head_cells = kui_ui::div(ui).w(right_w).flex_none().h_full().flex_row();
    var col_i: i64 = 0;
    while col_i < agents.len {
        let ag .= agents[col_i];
        let hovered = hovered_agent_col == col_i;
        let col_lit = active_col_focus < 0 || active_col_focus == col_i;
        let col_op = kui::pro_spring_f32(
            ui,
            hcol_op_eid(base, col_i),
            if col_lit { 1.0 } else { 0.48 },
            0.20,
        );
        let avatar_col = if ag.has_color { ag.color } else { p.accent_info };
        let is_running = ag.status == RadarAgentStatus.Running;
        let name_txt = agent_display_name(ag, zh);

        var col_el = kui_ui::div(ui)
            .id_u64(head_col_eid(base, col_i))
            .role(kgpui::Role.ColumnHeader)
            .aria_label(name_txt)
            .w(col_w)
            .h_full()
            .relative()
            .border_l_1()
            .border_color(p.line)
            .px_pad(head_px)
            .flex_row()
            .items_center()
            .justify_center()
            .gap(head_gap)
            .child(
                kui_ui::div(ui)
                    .max_w(max(18.0, col_w - head_px * 2.0))
                    .overflow_hidden()
                    .flex_row()
                    .items_center()
                    .gap(head_gap)
                    .min_w_0()
                    .opacity(col_op)
                    .child(kui::agent_avatar(ui, radar_avatar_seed(ag), 18.0, avatar_col, is_running))
                    .child(
                        kui_ui::text_el(ui, name_txt)
                            .text_size(12.0)
                            .font_medium()
                            .text_color(p.muted)
                            .truncate(),
                    ),
            );

        // Column hover KPI popover (`pro_popover_presence` 0.20s open / 0.15s close + 5px settle)
        let pop_amt = kui::pro_phase(ui, hcol_pop_eid(base, col_i), hovered, 0.20, 0.15);
        if hovered || pop_amt > 0.003 {
            let vis_alpha: f32 = if hovered && pop_amt < 0.02 { 0.02 } else { pop_amt };
            let files_touched = count_files_touched(files, ag.id);
            let open_conflicts = count_open_conflicts_for_agent(agents, files, resolved, col_i);
            let kept_count = count_kept_for_agent(resolved, ag.id);

            let status_lbl = if is_running {
                kui::tr(ui, "Running", "编写中")
            } else {
                kui::tr(ui, "Ready", "已就绪")
            };

            var pop_card = kui_ui::div(ui)
                .w(pop_w)
                .p(10.0)
                .rounded(9.0)
                .bg(p.card)
                .border_1()
                .border_color(p.line_strong)
                .shadow_lg()
                .flex_col()
                .gap(4.0)
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .flex_row()
                        .items_center()
                        .justify_between()
                        .gap(6.0)
                        .child(
                            kui_ui::text_el(ui, name_txt)
                                .text_size(12.5)
                                .font_semibold()
                                .text_color(p.strong)
                                .truncate(),
                        )
                        .child(
                            kui_ui::div(ui)
                                .flex_none()
                                .px_pad(6.0)
                                .h(18.0)
                                .rounded(4.5)
                                .bg(if is_running { p.accent_soft } else { p.chip })
                                .flex_row()
                                .items_center()
                                .child(
                                    kui_ui::text_el(ui, status_lbl)
                                        .text_size(10.5)
                                        .font_medium()
                                        .text_color(if is_running { p.accent_info } else { p.muted })
                                        .whitespace_nowrap(),
                                ),
                        ),
                );
            if ag.has_model && ag.model.len > 0 {
                pop_card = pop_card.child(
                    kui_ui::text_el(ui, ag.model)
                        .text_size(11.0)
                        .text_color(p.muted)
                        .truncate(),
                );
            }
            pop_card = pop_card.child(
                kui_ui::div(ui)
                    .w_full()
                    .pt(4.0)
                    .flex_row()
                    .gap(5.0)
                    .child(kpi_mini_badge(
                        ui,
                        kpi_files_eid(base, col_i),
                        files_touched,
                        kui::tr(ui, "files", "文件"),
                        p.ink,
                        p.muted,
                        p.subtle,
                        p.line,
                    ))
                    .child(kpi_mini_badge(
                        ui,
                        kpi_open_eid(base, col_i),
                        open_conflicts,
                        kui::tr(ui, "open", "冲突"),
                        if open_conflicts > 0 { p.amber_ink } else { p.ink },
                        p.muted,
                        p.subtle,
                        p.line,
                    ))
                    .child(kpi_mini_badge(
                        ui,
                        kpi_kept_eid(base, col_i),
                        kept_count,
                        kui::tr(ui, "kept", "采纳"),
                        if kept_count > 0 { p.green_ink } else { p.ink },
                        p.muted,
                        p.subtle,
                        p.line,
                    )),
            );

            let animated_pop = kui_ui::div(ui)
                .id_u64(hcol_pop_hit_eid(base, col_i))
                .relative()
                .top(5.0 * (1.0 - pop_amt))
                .opacity(vis_alpha)
                .child(pop_card);

            let col_left_in_card = file_col_w + col_i * col_w;
            var pos_pop = kui_ui::div(ui).absolute().overlay().top(34.0);
            if col_i + 1 == agents.len {
                pos_pop = pos_pop.right(6.0);
            } else {
                let desired_left = col_left_in_card - 36.0;
                let clamped_card_left = max(4.0, min(desired_left, card_w - pop_w - 4.0));
                pos_pop = pos_pop.left(clamped_card_left - col_left_in_card);
            }
            col_el = col_el.child(pos_pop.child(animated_pop));
        }

        head_cells = head_cells.child(col_el);
        col_i += 1;
    }
    head_cells
}

fn build_row_cells(
    ui: kui_ui::Ui&,
    base: u64,
    agents: const RadarAgent[:],
    edits: const RadarEdit[:],
    overlap_cols: const i64[:],
    row_idx: i64,
    has_overlap: bool,
    has_chosen: bool,
    chosen_id: const u8[:],
    is_open_conflict: bool,
    hovered_cell_row: i64,
    hovered_cell_col: i64,
    row_op: f32,
    col_w: f32,
    right_w: f32,
    card_w: f32,
    pulse_phase: f32,
    rm: bool,
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let file_col_w = max(0.0, card_w - right_w);
    var cells_row = kui_ui::div(ui).w(right_w).flex_none().h_full().relative().flex_row();

    if is_open_conflict && overlap_cols.len >= 2 {
        let first_col = overlap_cols[0];
        let last_col = overlap_cols[overlap_cols.len - 1];
        cells_row = cells_row.child(
            kui_ui::div(ui)
                .absolute()
                .inset_0()
                .child(draw_conflict_connector(
                    ui,
                    right_w,
                    col_w,
                    first_col,
                    last_col,
                    pulse_phase,
                    rm,
                    p.orange.opacity(0.62),
                    p.amber_ink,
                )),
        );
    }

    var col_i: i64 = 0;
    while col_i < agents.len {
        let ag .= agents[col_i];
        let ed_idx = find_edit_index_for_agent(edits, ag.id);
        let cell_hovered = hovered_cell_row == row_idx && hovered_cell_col == col_i;
        let is_conflict_participant = contains_i64(overlap_cols, col_i);

        var target_bar_w: f32 = 4.0;
        var bar_h: f32 = 4.0;
        var bar_rad: f32 = 99.0;
        var bar_bg = p.chip_hover;
        var bar_edge = kgpui::transparent_black();
        var has_tip = false;
        var tip_lbl: const u8[:] = "";
        var tip_bg = p.chip;
        var tip_fg = p.muted;
        var tip_l0: i64 = 1;
        var tip_l1: i64 = 1;

        if ed_idx >= 0 {
            let ed .= edits[ed_idx];
            has_tip = true;
            tip_l0 = ed.line_start;
            tip_l1 = ed.line_end;
            bar_h = 8.0;
            bar_rad = 4.0;
            if is_conflict_participant {
                if !has_chosen {
                    target_bar_w = 32.0;
                    bar_bg = p.orange.opacity(0.24);
                    bar_edge = p.orange.opacity(0.68);
                    tip_lbl = kui::tr(ui, "Conflict", "行号冲突");
                    tip_bg = p.amber_soft;
                    tip_fg = p.amber_ink;
                } else if bytes_eq(chosen_id, ag.id) {
                    target_bar_w = 32.0;
                    bar_bg = p.green_soft;
                    bar_edge = p.green.opacity(0.55);
                    tip_lbl = kui::tr(ui, "Kept", "已采纳");
                    tip_bg = p.green_soft;
                    tip_fg = p.green_ink;
                } else {
                    target_bar_w = 12.0;
                    bar_bg = p.chip_hover;
                    bar_edge = kgpui::transparent_black();
                    tip_lbl = kui::tr(ui, "Discarded", "未采用");
                    tip_bg = p.chip;
                    tip_fg = p.muted;
                }
            } else {
                target_bar_w = 32.0;
                bar_bg = p.accent_soft;
                bar_edge = p.blue.opacity(0.45);
                tip_lbl = kui::tr(ui, "Changed", "独立变更");
                tip_bg = p.accent_soft;
                tip_fg = p.accent_info;
            }
        }

        let bar_w = kui::pro_spring_f32(ui, cell_bw_eid(base, row_idx, col_i), target_bar_w, 0.24);
        var bar_el = kui_ui::div(ui)
            .w(bar_w)
            .h(bar_h)
            .rounded(bar_rad)
            .bg(bar_bg)
            .opacity(row_op);
        if bar_edge.a > 0.01 {
            bar_el = bar_el.border_1().border_color(bar_edge);
        }

        var cell_el = kui_ui::div(ui)
            .id_u64(cell_eid(base, row_idx, col_i))
            .role(kgpui::Role.Cell)
            .w(col_w)
            .h_full()
            .relative()
            .border_l_1()
            .border_color(p.line)
            .flex_row()
            .items_center()
            .justify_center()
            .child(bar_el);
        if has_overlap {
            cell_el = cell_el.cursor_pointer();
        }

        // Cell hover tooltip popover (`pro_popover_presence` 0.20s open / 0.15s close)
        if has_tip {
            let tip_amt = kui::pro_phase(ui, cell_pop_eid(base, row_idx, col_i), cell_hovered, 0.20, 0.15);
            if cell_hovered || tip_amt > 0.003 {
                let vis_alpha: f32 = if cell_hovered && tip_amt < 0.02 { 0.02 } else { tip_amt };
                let ag_lbl = agent_display_name(ag, zh);
                let span_lines = max(0, tip_l1 - tip_l0) + 1;
                var range_buf: u8[..48] = [];
                range_buf.append(str("L", tip_l0, "–", tip_l1, " ·"));

                let tip_card = kui_ui::div(ui)
                    .px_pad(8.5)
                    .py_pad(5.5)
                    .rounded(7.0)
                    .bg(p.card)
                    .border_1()
                    .border_color(p.line_strong)
                    .shadow_md()
                    .flex_col()
                    .gap(2.0)
                    .child(
                        kui_ui::div(ui)
                            .flex_row()
                            .items_center()
                            .gap(6.0)
                            .child(
                                kui_ui::text_el(ui, ag_lbl)
                                    .text_size(11.5)
                                    .font_semibold()
                                    .text_color(p.ink)
                                    .whitespace_nowrap(),
                            )
                            .child(
                                kui_ui::div(ui)
                                    .px_pad(5.0)
                                    .h(16.0)
                                    .rounded(4.0)
                                    .bg(tip_bg)
                                    .flex_row()
                                    .items_center()
                                    .child(
                                        kui_ui::text_el(ui, tip_lbl)
                                            .text_size(10.0)
                                            .font_medium()
                                            .text_color(tip_fg)
                                            .whitespace_nowrap(),
                                    ),
                            ),
                    )
                    .child(
                        kui_ui::div(ui)
                            .flex_row()
                            .items_center()
                            .gap(5.0)
                            .child(
                                kui_ui::text_el(ui, range_buf)
                                    .text_size(11.0)
                                    .text_color(p.muted)
                                    .whitespace_nowrap(),
                            )
                            .child(rolling_int_el(
                                ui,
                                cell_lns_eid(base, row_idx, col_i),
                                span_lines,
                                "",
                                " ln",
                                11.0,
                                kui_ui::FontWeight.Medium,
                                p.ink,
                            )),
                    );

                let anim_tip = kui_ui::div(ui)
                    .id_u64(cell_pop_hit_eid(base, row_idx, col_i))
                    .relative()
                    .top(5.0 * (1.0 - tip_amt))
                    .opacity(vis_alpha)
                    .child(tip_card);

                let col_left_in_card = file_col_w + col_i * col_w;
                let est_tip_w: f32 = 154.0;
                // First-row tips open below the cell so they do not cover the column header.
                var tip_pos = if row_idx == 0 {
                    kui_ui::div(ui).absolute().overlay().top(40.0)
                } else {
                    kui_ui::div(ui).absolute().overlay().bottom(30.0)
                };
                if col_i + 1 == agents.len {
                    tip_pos = tip_pos.right(6.0);
                } else {
                    let desired_left = col_left_in_card - 16.0;
                    let clamped_left = max(4.0, min(desired_left, card_w - est_tip_w - 4.0));
                    tip_pos = tip_pos.left(clamped_left - col_left_in_card);
                }
                cell_el = cell_el.child(tip_pos.child(anim_tip));
            }
        }

        cells_row = cells_row.child(cell_el);
        col_i += 1;
    }

    cells_row
}

fn build_matrix_rows(
    ui: kui_ui::Ui&,
    base: u64,
    agents: const RadarAgent[:],
    files: const RadarFile[:],
    resolved: const RadarResolution[:],
    has_selected_path: bool,
    selected_path: const u8[:],
    hovered_agent_col: i64,
    hovered_cell_row: i64,
    hovered_cell_col: i64,
    col_w: f32,
    right_w: f32,
    card_w: f32,
    pulse_phase: f32,
    rm: bool,
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let file_px: f32 = if col_w < 88.0 { 10.0 } else { 16.0 };
    let file_gap: f32 = if col_w < 88.0 { 6.0 } else { 9.0 };
    let narrow_hide_dir = card_w < 430.0;

    var rows_col = kui_ui::div(ui).w_full().flex_col();
    var r_idx: i64 = 0;
    while r_idx < files.len {
        let fl .= files[r_idx];
        let overlap_cols = overlapping_agent_columns(agents, fl.edits);
        let has_overlap = overlap_cols.len >= 2;
        let res_idx = find_resolution_index(resolved, fl.path);
        let has_chosen = res_idx >= 0;
        let chosen_id: const u8[:] = if has_chosen { resolved[res_idx].agent_id } else { "" };
        let is_settled = has_overlap && has_chosen;
        let is_open_conflict = has_overlap && !has_chosen;
        let is_selected = has_selected_path && bytes_eq(selected_path, fl.path);

        let row_lit = if hovered_cell_row >= 0 {
            hovered_cell_row == r_idx
        } else if hovered_agent_col >= 0 && hovered_agent_col < agents.len {
            file_has_agent_edit(fl.edits, agents[hovered_agent_col].id)
        } else {
            true
        };
        let row_op = kui::pro_spring_f32(
            ui,
            row_op_eid(base, r_idx),
            if row_lit { 1.0 } else { 0.38 },
            0.20,
        );

        let dot_col = if is_open_conflict {
            p.amber_ink
        } else if is_settled {
            p.green_ink
        } else {
            p.chip_hover
        };

        let dir_part, name_part = split_dir_file(fl.path);

        let lead_el = if is_settled {
            kui::pro_check_draw(ui, frow_chk_eid(base, r_idx), true, 12.0, false, p.green)
        } else {
            kui_ui::div(ui).size(6.0).rounded_full().flex_none().bg(dot_col)
        };

        var path_row = kui_ui::div(ui)
            .flex_1()
            .min_w_0()
            .flex_row()
            .items_center()
            .overflow_hidden();
        if dir_part.len > 0 && !narrow_hide_dir {
            path_row = path_row.child(
                kui_ui::text_el(ui, dir_part)
                    .text_size(12.5)
                    .text_color(p.faint)
                    .whitespace_nowrap(),
            );
        }
        path_row = path_row.child(
            kui_ui::text_el(ui, name_part)
                .text_size(12.5)
                .font_weight(if has_overlap { kui_ui::FontWeight.Medium } else { kui_ui::FontWeight.Regular })
                .text_color(if has_overlap { p.ink } else { p.text })
                .truncate(),
        );

        let file_cell = kui_ui::div(ui)
            .flex_1()
            .min_w_0()
            .px_pad(file_px)
            .opacity(row_op)
            .flex_row()
            .items_center()
            .gap(file_gap)
            .child(lead_el)
            .child(path_row);

        let cells_row = build_row_cells(
            ui,
            base,
            agents,
            fl.edits,
            overlap_cols,
            r_idx,
            has_overlap,
            has_chosen,
            chosen_id,
            is_open_conflict,
            hovered_cell_row,
            hovered_cell_col,
            row_op,
            col_w,
            right_w,
            card_w,
            pulse_phase,
            rm,
            zh,
            p,
        );

        let row_bg = if is_selected && is_open_conflict {
            p.orange.opacity(if p.dark { 0.09 } else { 0.06 })
        } else if is_selected {
            p.select
        } else if (r_idx % 2) != 0 {
            p.ink.opacity(0.015)
        } else {
            kgpui::transparent_black()
        };

        let rid = frow_eid(base, r_idx);
        if has_overlap {
            let row_hov = ui.is_hovered(rid) || hovered_cell_row == r_idx;
            let hov_t = kui::pro_snappy(ui, eid_key(rid, "t-hov"), row_hov);
            let prs_t = kui::pro_snappy(ui, eid_key(rid, "t-prs"), ui.control_pressed(rid));
            let sel_t = kui::pro_phase(ui, eid_key(rid, "t-sel"), is_selected, 0.20, 0.20);
            let bg_cur = kui::pro_mix_color(row_bg, p.hover, max(hov_t, sel_t * 0.65));

            let row_inner = kui_ui::div(ui)
                .relative()
                .top(0.5 * prs_t)
                .h(36.0)
                .w_full()
                .flex_row()
                .items_center()
                .child(file_cell)
                .child(cells_row);

            rows_col = rows_col.child(
                kui_ui::div(ui)
                    .id_u64(rid)
                    .role(kgpui::Role.Row)
                    .aria_label(fl.path)
                    .selected(is_selected)
                    .tab_index(0)
                    .h(36.0)
                    .w_full()
                    .border_t_1()
                    .border_color(p.line)
                    .bg(bg_cur)
                    .cursor_pointer()
                    .focus_ring(p.focus)
                    .flex_row()
                    .items_center()
                    .child(row_inner),
            );
        } else {
            rows_col = rows_col.child(
                kui_ui::div(ui)
                    .id_u64(rid)
                    .role(kgpui::Role.Row)
                    .aria_label(fl.path)
                    .h(36.0)
                    .w_full()
                    .border_t_1()
                    .border_color(p.line)
                    .bg(row_bg)
                    .flex_row()
                    .items_center()
                    .child(file_cell)
                    .child(cells_row),
            );
        }

        r_idx += 1;
    }

    rows_col
}

fn build_matrix(
    ui: kui_ui::Ui&,
    base: u64,
    cr: const ConflictRadar&,
    card_w: f32,
    elapsed_secs: f32,
    rm: bool,
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let n_agents = cr.agents.len;
    let min_file_w = min(card_w * 0.44, if card_w < 440.0 { 132.0 } else { 180.0 });
    let avail_right = max(64.0, card_w - min_file_w);
    let col_w: f32 = if n_agents > 0 {
        min(104.0, avail_right / n_agents)
    } else {
        104.0
    };
    let right_w = col_w * n_agents;
    let file_px: f32 = if col_w < 88.0 { 10.0 } else { 16.0 };

    let active_col_focus = if cr.hovered_agent_col >= 0 {
        cr.hovered_agent_col
    } else {
        cr.hovered_cell_col
    };

    let head_cells = build_header_cols(
        ui,
        base,
        cr.agents,
        cr.files,
        cr.resolved_entries,
        cr.hovered_agent_col,
        active_col_focus,
        col_w,
        right_w,
        card_w,
        zh,
        p,
    );

    let head_row = kui_ui::div(ui)
        .id_u64(matrix_head_row_eid(base))
        .role(kgpui::Role.Row)
        .h(34.0)
        .w_full()
        .flex_row()
        .items_center()
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .px_pad(file_px)
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "FILE", "变更文件"))
                        .text_size(11.0)
                        .font_semibold()
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                ),
        )
        .child(head_cells);

    let pulse_phase: f32 = if rm {
        0.5
    } else {
        kui_ui::clamp01((sin((elapsed_secs / 1.5) as f64) as f32) * 0.5 + 0.5)
    };

    let rows_col = build_matrix_rows(
        ui,
        base,
        cr.agents,
        cr.files,
        cr.resolved_entries,
        cr.has_selected_path,
        cr.selected_path,
        cr.hovered_agent_col,
        cr.hovered_cell_row,
        cr.hovered_cell_col,
        col_w,
        right_w,
        card_w,
        pulse_phase,
        rm,
        zh,
        p,
    );

    kui_ui::div(ui)
        .id_u64(matrix_grid_eid(base))
        .role(kgpui::Role.Table)
        .aria_label(kui::tr(ui, "Files by agent", "按智能体展示的文件变更矩阵"))
        .w_full()
        .flex_col()
        .child(head_row)
        .child(rows_col)
}

fn build_conflict_tabs(
    ui: kui_ui::Ui&,
    base: u64,
    files: const RadarFile[:],
    conflict_indices: const i64[:],
    resolved: const RadarResolution[:],
    target_idx: i64,
    p: kui::ProPalette,
) -> kui_ui::El {
    let strip_id = ctab_strip_eid(base);
    let active_tab_id = ctab_eid(base, files[target_idx].path);
    let pill_fill = if p.dark { kui_ui::rgb(0x26262a) } else { kui_ui::rgb(0xffffff) };

    var tabs = kui_ui::div(ui)
        .id_u64(strip_id)
        .relative()
        .flex_none()
        .p(2.0)
        .rounded(7.0)
        .bg(p.chip)
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(3.0)
        .child(kui::pro_pill_indicator(
            ui,
            strip_id,
            active_tab_id,
            5.5,
            pill_fill,
            p.line_strong,
            true,
        ));

    var idx: i64 = 0;
    while idx < conflict_indices.len {
        let fi = conflict_indices[idx];
        let cf .= files[fi];
        let active = fi == target_idx;
        let settled = find_resolution_index(resolved, cf.path) >= 0;
        let _, short_name = split_dir_file(cf.path);

        let lead = if settled {
            kui::pro_check_draw(ui, ctab_chk_eid(base, cf.path), true, 12.0, false, p.green)
        } else {
            kui_ui::div(ui).size(5.5).rounded_full().bg(p.amber_ink)
        };

        tabs = tabs.child(
            kui_ui::div(ui)
                .id_u64(ctab_eid(base, cf.path))
                .role(kgpui::Role.Button)
                .aria_label(short_name)
                .checked(active)
                .tab_index(0)
                .relative()
                .h(22.0)
                .px_pad(7.5)
                .rounded(5.5)
                .cursor_pointer()
                .focus_ring(p.focus)
                .flex_row()
                .items_center()
                .gap(5.0)
                .child(lead)
                .child(
                    kui_ui::text_el(ui, short_name)
                        .text_size(11.5)
                        .font_medium()
                        .text_color(if active { p.ink } else { p.muted })
                        .whitespace_nowrap(),
                ),
        );
        idx += 1;
    }

    tabs
}

fn build_way_cards(
    ui: kui_ui::Ui&,
    base: u64,
    agents: const RadarAgent[:],
    target_path: const u8[:],
    edits: const RadarEdit[:],
    overlap_cols: const i64[:],
    has_chosen: bool,
    chosen_id: const u8[:],
    card_w: f32,
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let stack_cards = card_w < 440.0;
    let wrap_many = !stack_cards && overlap_cols.len >= 3;

    var aria_buf: u8[..160] = [];
    aria_buf.append(str(kui::tr(ui, "Pick implementation for ", "选择采纳的分支方案："), target_path));

    var ways_row = kui_ui::div(ui)
        .id_u64(ways_group_eid(base))
        .role(kgpui::Role.RadioGroup)
        .aria_label(aria_buf)
        .w_full()
        .px_pad(12.0)
        .pb(12.0)
        .gap(8.0);
    if stack_cards {
        ways_row = ways_row.flex_col();
    } else if wrap_many {
        ways_row = ways_row.flex_row().flex_wrap().items_stretch();
    } else {
        ways_row = ways_row.flex_row().items_stretch();
    }

    var oi: i64 = 0;
    while oi < overlap_cols.len {
        let col_idx = overlap_cols[oi];
        let ag .= agents[col_idx];
        let ed_idx = find_edit_index_for_agent(edits, ag.id);
        if ed_idx < 0 {
            oi += 1;
            continue;
        }
        let ed .= edits[ed_idx];
        let is_kept = has_chosen && bytes_eq(chosen_id, ag.id);
        let is_lost = has_chosen && !is_kept;
        let card_op = kui::pro_spring_f32(
            ui,
            way_op_eid(base, target_path, ag.id),
            if is_lost { 0.56 } else { 1.0 },
            0.22,
        );

        let avatar_col = if ag.has_color { ag.color } else { p.accent_info };
        let ag_name = agent_display_name(ag, zh);
        let raw_sum, has_sum = edit_display_summary(ed, zh);
        let summary_txt: const u8[:] = if has_sum {
            raw_sum
        } else {
            kui::tr(ui, "Modified overlapping lines.", "修改了同一段代码区间。")
        };
        let line_span = max(0, ed.line_end - ed.line_start) + 1;

        var range_buf: u8[..32] = [];
        range_buf.append(str("L", ed.line_start, "–", ed.line_end));

        let badge_el = if is_kept {
            kui_ui::div(ui)
                .flex_none()
                .h(18.0)
                .px_pad(6.0)
                .rounded(4.5)
                .bg(p.green_soft)
                .flex_row()
                .items_center()
                .gap(4.0)
                .child(kui::pro_check_draw(ui, way_chk_eid(base, target_path, ag.id), true, 12.0, false, p.green))
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Kept", "已选"))
                        .text_size(10.5)
                        .font_medium()
                        .text_color(p.green_ink)
                        .whitespace_nowrap(),
                )
        } else {
            kui_ui::div(ui)
                .flex_none()
                .size(14.0)
                .rounded_full()
                .border_1()
                .border_color(p.line_strong)
        };

        let way_inner = kui_ui::div(ui)
            .w_full()
            .p(11.0)
            .flex_col()
            .gap(6.5)
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .flex_row()
                    .items_center()
                    .gap(7.0)
                    .child(kui::agent_avatar(ui, radar_avatar_seed(ag), 18.0, avatar_col, false))
                    .child(
                        kui_ui::div(ui)
                            .flex_1()
                            .min_w_0()
                            .child(
                                kui_ui::text_el(ui, ag_name)
                                    .text_size(12.5)
                                    .font_medium()
                                    .text_color(p.ink)
                                    .truncate(),
                            ),
                    )
                    .child(
                        kui_ui::div(ui)
                            .flex_none()
                            .flex_row()
                            .items_center()
                            .gap(4.0)
                            .child(
                                kui_ui::text_el(ui, range_buf)
                                    .text_size(11.0)
                                    .text_color(p.muted)
                                    .whitespace_nowrap(),
                            )
                            .child(rolling_int_el(
                                ui,
                                way_ln_eid(base, target_path, ag.id),
                                line_span,
                                "(",
                                ")",
                                10.5,
                                kui_ui::FontWeight.Regular,
                                p.faint,
                            )),
                    )
                    .child(badge_el),
            )
            .child(
                kui_ui::text_el(ui, summary_txt)
                    .text_size(12.0)
                    .line_height(17.5)
                    .text_color(p.text),
            );

        let wid = way_card_eid(base, target_path, ag.id);
        let rest_bg = if is_kept { p.card } else { p.subtle };
        let rest_bdr = if is_kept { p.green.opacity(0.55) } else { p.line };
        let hover_bdr = if is_kept { p.green.opacity(0.78) } else { p.line_strong };
        let hov = kui::pro_snappy(ui, eid_key(wid, "t-hov"), ui.is_hovered(wid));
        let down = kui::pro_snappy(ui, eid_key(wid, "t-prs"), ui.control_pressed(wid));
        let sel_t = kui::pro_phase(ui, eid_key(wid, "t-sel"), is_kept, 0.20, 0.20);
        let bg_cur = kui::pro_mix_color(rest_bg, p.select, max(hov, sel_t * 0.65));
        let bdr_cur = kui::pro_mix_color(rest_bdr, hover_bdr, max(hov, sel_t));

        var way_aria: u8[..160] = [];
        way_aria.append(str(ag_name, ": ", summary_txt));

        var card = kui_ui::div(ui)
            .id_u64(wid)
            .role(kgpui::Role.RadioButton)
            .aria_label(way_aria)
            .checked(is_kept)
            .selected(is_kept)
            .tab_index(0)
            .relative()
            .rounded(8.0)
            .bg(bg_cur)
            .border_1()
            .border_color(bdr_cur)
            .opacity(card_op)
            .cursor_pointer()
            .focus_ring(p.focus)
            .child(kui_ui::div(ui).relative().top(0.5 * down).w_full().child(way_inner));
        if stack_cards {
            card = card.w_full();
        } else if wrap_many {
            card = card.flex_1().min_w(160.0);
        } else {
            card = card.flex_1().min_w_0();
        }

        ways_row = ways_row.child(card);
        oi += 1;
    }

    ways_row
}

fn build_resolution_picker(
    ui: kui_ui::Ui&,
    base: u64,
    cr: const ConflictRadar&,
    card_w: f32,
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let conflict_indices = collect_conflict_file_indices(cr.agents, cr.files);
    if conflict_indices.len == 0 {
        return kui_ui::div(ui)
            .w_full()
            .h(72.0)
            .px_pad(16.0)
            .border_t_1()
            .border_color(p.line)
            .flex_row()
            .items_center()
            .justify_center()
            .child(
                kui_ui::text_el(
                    ui,
                    kui::tr(
                        ui,
                        "Watching parallel branches — zero overlapping edits.",
                        "正监控各分支改动，未检测到行号重叠冲突。",
                    ),
                )
                    .text_size(12.0)
                    .text_color(p.muted)
                    .text_center(),
            );
    }

    let target_idx = target_conflict_file_index(cr, conflict_indices);
    if target_idx < 0 { return kui_ui::div(ui); }

    let target .= cr.files[target_idx];
    let overlap_cols = overlapping_agent_columns(cr.agents, target.edits);
    let chosen_id, has_chosen = resolved_for(cr, target.path);
    let min_line, max_line = edit_line_bounds(target.edits);

    var span_buf: u8[..128] = [];
    span_buf.append(str(target.path, " · L", min_line, "–", max_line));

    let conflict_tabs = build_conflict_tabs(
        ui,
        base,
        cr.files,
        conflict_indices,
        cr.resolved_entries,
        target_idx,
        p,
    );

    let ways_row = build_way_cards(
        ui,
        base,
        cr.agents,
        target.path,
        target.edits,
        overlap_cols,
        has_chosen,
        chosen_id,
        card_w,
        zh,
        p,
    );

    let picker_hdr = kui_ui::div(ui)
        .w_full()
        .px_pad(16.0)
        .pt(12.0)
        .pb(8.0)
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(
            el_items_baseline(
                kui_ui::div(ui)
                    .min_w_0()
                    .flex_row()
                    .flex_wrap()
                    .gap(7.0),
            )
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Pick one implementation", "选择保留的修改方案"))
                        .text_size(12.5)
                        .font_medium()
                        .text_color(p.ink)
                        .whitespace_nowrap(),
                )
                .child(
                    kui_ui::text_el(ui, span_buf)
                        .text_size(11.5)
                        .text_color(p.muted)
                        .truncate(),
                ),
        )
        .child(conflict_tabs);

    let inner = kui_ui::div(ui)
        .w_full()
        .flex_col()
        .child(picker_hdr)
        .child(ways_row);

    let tx_key = kui_ui::eid_hash(target.path) as i64;
    kui_ui::div(ui)
        .w_full()
        .border_t_1()
        .border_color(p.line)
        .child(kui::pro_view_transition(ui, picker_tx_eid(base), tx_key, inner))
}

// --- Main Render Entry Points ---

fn render(cr: ConflictRadar&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let base = root_eid(cr.id_buf);

    let now = kui_ui::now_secs();
    if cr.started_at < 0.0 || now < cr.started_at {
        cr.started_at = now;
    }
    let elapsed_secs: f32 = if rm { 0.0 } else { max(0.0, (now - cr.started_at) as f32) };

    // Responsive card width measurement (bounded to Rust `max_w(580)` on desktop and live viewport width on resize)
    let vp_cap = if ui.viewport_w > 20.0 { min(580.0, max(240.0, ui.viewport_w)) } else { 580.0 };
    let measured = ui.bounds_of(card_eid(base)).size.width;
    if measured > 20.0 {
        cr.measured_width = min(measured, vp_cap);
    } else {
        cr.measured_width = vp_cap;
    }
    let card_w = min(vp_cap, max(240.0, cr.measured_width));
    let narrow_header = card_w < 480.0;

    // 1. Pre-render interaction, hover, & keyboard dispatch
    update_interactions(cr, ui, base);

    // 2. Live counts & animation frame scheduling (exact Rust L433-441)
    let unresolved_n = unresolved_conflict_count(cr);
    let running_n = count_running_agents(cr.agents);
    let any_running = running_n > 0;
    let is_empty_view = cr.empty || cr.agents.len == 0 || cr.files.len == 0;

    if !rm && (cr.loading || (!is_empty_view && (unresolved_n > 0 || any_running))) {
        ui.request_animation_frame();
    }

    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1f) } else { kui_ui::rgb(0xffffff) };
    let title_str: const u8[:] = if zh && cr.has_title_zh { cr.title_zh } else { cr.title };
    let ready = can_merge(cr);

    let header = build_header(
        ui,
        base,
        title_str,
        cr.merged,
        ready,
        running_n,
        unresolved_n,
        narrow_header,
        zh,
        p,
    );

    var card = kui_ui::div(ui)
        .id_u64(card_eid(base))
        .w_full()
        .max_w(580.0)
        .rounded(10.0)
        .bg(card_bg)
        .border_1()
        .border_color(p.line)
        .shadow(radar_card_shadow(p.dark))
        .overflow_hidden()
        .flex_col()
        .child(header);

    if cr.loading {
        card = card.child(build_loading_body(ui, base, card_w, elapsed_secs));
    } else if is_empty_view {
        card = card.child(build_empty_body(ui, base, p));
    } else {
        card = card
            .child(build_matrix(ui, base, cr, card_w, elapsed_secs, rm, zh, p))
            .child(build_resolution_picker(ui, base, cr, card_w, zh, p));
    }

    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .flex_row()
        .justify_center()
        .child(card)
}

// Legacy argument-order compatibility overload.
fn render(ui: kui_ui::Ui&, cr: ConflictRadar&) -> kui_ui::El {
    render(cr, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: ConflictRadar[>..] = [];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("conflict-radar"); }
    buf48(str("conflict-radar-", slot))
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let _slot_idx = slot;
    while previews.len <= _slot_idx { previews.push(ConflictRadar {}); }
    let cr .= previews[_slot_idx];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        cr = new(sid);
    }
    cr.render(ui)
}
