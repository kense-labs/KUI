// CostWaterfall — Financial and token waterfall of an agent run across LLM calls,
// tool calls, and arbitrarily nested sub-agents.
// 1:1 source-level, visual, layout, motion, responsive, keyboard, and interaction pure-K port of:
//   - KUI registry/src/components/cost_waterfall.rs (commit 1bc549e)
//   - KUI apps/story/src/extra_story/affect_pro.rs (L1096-1106)

namespace kui_cost_waterfall;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.draw;
import engine.path;
import engine.motion;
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

// --- Constants & Capacity Limits ---

const MAX_DESCENDANTS: i64 = 24;
const MAX_STEPS: i64 = 48;
const MAX_COLLAPSED: i64 = 24;
const MAX_EVENTS: i64 = 24;

const SPARK_SVG: const u8[:] = "<path d=\"M7 1.2c.4 2.9 1.9 4.4 4.8 4.8-2.9.4-4.4 1.9-4.8 4.8C6.6 7.9 5.1 6.4 2.2 6 5.1 5.6 6.6 4.1 7 1.2Z\" fill=\"currentColor\"></path><circle cx=\"11.6\" cy=\"11.4\" r=\"1.1\" fill=\"currentColor\" opacity=\"0.55\"></circle>";

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:cost_waterfall:slot0",  "demo:cost_waterfall:slot1",
    "demo:cost_waterfall:slot2",  "demo:cost_waterfall:slot3",
    "demo:cost_waterfall:slot4",  "demo:cost_waterfall:slot5",
    "demo:cost_waterfall:slot6",  "demo:cost_waterfall:slot7",
    "demo:cost_waterfall:slot8",  "demo:cost_waterfall:slot9",
    "demo:cost_waterfall:slot10", "demo:cost_waterfall:slot11",
    "demo:cost_waterfall:slot12", "demo:cost_waterfall:slot13",
    "demo:cost_waterfall:slot14", "demo:cost_waterfall:slot15",
];

// --- ElementId Helpers (1:1 with `pro_eid(&self.id, ...)` in cost_waterfall.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn root_eid(id_str: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id_str.len > 0 { id_str } else { "cost-waterfall" })
}

fn mode_switch_eid(base: u64) -> u64 { eid_key(base, "mode-switch") }
fn mode_cost_eid(base: u64) -> u64 { eid_key(base, "mode-cost") }
fn mode_tokens_eid(base: u64) -> u64 { eid_key(base, "mode-tokens") }
fn status_pill_eid(base: u64) -> u64 { eid_key(base, "status-pill") }
fn done_chk_eid(base: u64) -> u64 { eid_key(base, "cw-done-chk") }
fn status_lbl_eid(base: u64) -> u64 { eid_key(base, "cw-status-lbl") }
fn roll_cost_eid(base: u64) -> u64 { eid_key(base, "roll-cost") }
fn roll_tokens_eid(base: u64) -> u64 { eid_key(base, "roll-tokens") }
fn most_expensive_btn_eid(base: u64) -> u64 { eid_key(base, "most-expensive-btn") }
fn rows_scroll_eid(base: u64) -> u64 { eid_key(base, "rows-scroll") }
fn any_hov_eid(base: u64) -> u64 { eid_key(base, "cw-any-hov") }

fn row_eid(base: u64, row_id: const u8[:]) -> u64 {
    eid_key(base, str("row-", row_id))
}

fn chev_eid(base: u64, row_id: const u8[:]) -> u64 {
    eid_key(base, str("chev-", row_id))
}

fn row_hov_eid(base: u64, row_id: const u8[:]) -> u64 {
    eid_key(base, str("cw-hov-", row_id))
}

fn bar_start_eid(base: u64, row_id: const u8[:]) -> u64 {
    eid_key(base, str("bs-", row_id))
}

fn bar_delta_eid(base: u64, row_id: const u8[:]) -> u64 {
    eid_key(base, str("bd-", row_id))
}

fn bar_out_eid(base: u64, row_id: const u8[:]) -> u64 {
    eid_key(base, str("bo-", row_id))
}

fn detail_fold_eid(base: u64, row_id: const u8[:]) -> u64 {
    eid_key(base, str("detail-", row_id))
}

fn detail_fold_phase_eid(base: u64, row_id: const u8[:]) -> u64 {
    eid_key(base, str("detail-ph-", row_id))
}

fn detail_pop_eid(base: u64, row_id: const u8[:]) -> u64 {
    eid_key(base, str("detail-pop-", row_id))
}

fn branch_fold_eid(base: u64, row_id: const u8[:]) -> u64 {
    eid_key(base, str("branch-fold-", row_id))
}

fn branch_fold_phase_eid(base: u64, row_id: const u8[:]) -> u64 {
    eid_key(base, str("branch-fold-ph-", row_id))
}

// --- UTF-8 Safe Bounded Buffers, String & Math Helpers ---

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

fn buf80(src: const u8[:]) -> u8[..80] {
    var out: u8[..80] = [];
    let n = utf8_clip(src, 80);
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

fn buf192(src: const u8[:]) -> u8[..192] {
    var out: u8[..192] = [];
    let n = utf8_clip(src, 192);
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

fn bytes_lt(lhs: const u8[:], rhs: const u8[:]) -> bool {
    let lim = min(lhs.len, rhs.len);
    var idx: i64 = 0;
    while idx < lim {
        if lhs[idx] != rhs[idx] { return lhs[idx] < rhs[idx]; }
        idx += 1;
    }
    lhs.len < rhs.len
}

fn contains_ci(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    if needle.len > hay.len { return false; }
    let lim = hay.len - needle.len;
    var start: i64 = 0;
    while start <= lim {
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

fn id_set_find(list: const u8[..48][:], target: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < list.len {
        if bytes_eq(list[idx], target) { return idx; }
        idx += 1;
    }
    -1
}

fn id_set_contains(list: const u8[..48][:], target: const u8[:]) -> bool {
    id_set_find(list, target) >= 0
}

fn sort_id_set(list: u8[..48][..24]&) {
    var i: i64 = 0;
    while i < list.len {
        var j = i + 1;
        while j < list.len {
            if bytes_lt(list[j], list[i]) {
                let tmp = list[i];
                list[i] = list[j];
                list[j] = tmp;
            }
            j += 1;
        }
        i += 1;
    }
}

fn remove_id_from_set(list: u8[..48][..24]&, target: const u8[:]) -> bool {
    let pos = id_set_find(list, target);
    if pos < 0 { return false; }
    var idx = pos;
    while idx + 1 < list.len {
        list[idx] = list[idx + 1];
        idx += 1;
    }
    list.resize(list.len - 1);
    true
}

fn insert_id_into_set(list: u8[..48][..24]&, target: const u8[:]) -> bool {
    if target.len == 0 || id_set_contains(list, target) || list.len >= MAX_COLLAPSED {
        return false;
    }
    list.push(buf48(target));
    true
}

fn frac_f32(val: f32) -> f32 {
    let f = val - (floor(val as f64) as f32);
    if f < 0.0 { f + 1.0 } else { f }
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn tr_zh(zh: bool, en: const u8[:], zh_s: const u8[:]) -> const u8[:] {
    if zh { zh_s } else { en }
}

fn el_items_baseline(el: kui_ui::El) -> kui_ui::El {
    el.ui.nodes[el.idx].style.align_items = kui_ui::Align.Baseline;
    el
}

fn cw_shadow_xs() -> kgpui::BoxShadow {
    kui_ui::box_shadow(kgpui::black().opacity(0.05), kui_ui::point(0.0, 1.0), 2.0, 0.0)
}

// --- Public Enums & Data Types (1:1 Rust Parity) ---

enum CostMeasureMode {
    Cost,
    Tokens,
}

fn mode_key(m: CostMeasureMode) -> const u8[:] {
    match m {
        Cost => "cost",
        Tokens => "tokens",
    }
}

fn mode_label(ui: const kui_ui::Ui&, m: CostMeasureMode) -> const u8[:] {
    match m {
        Cost => kui::tr(ui, "Cost", "费用"),
        Tokens => kui::tr(ui, "Tokens", "Token"),
    }
}

enum CostStepKind {
    Agent,
    Llm,
    Tool,
}

enum CostStepStatus {
    Running,
    Done,
    Failed,
}

enum CostWaterfallEvent {
    ModeChanged {
        mode: CostMeasureMode,
    },
    OpenChanged {
        has_open: bool,
        open_id: u8[..48],
    },
    CollapsedChanged {
        collapsed: u8[..48][..24],
    },
}

// Flat pre-order node stored in `CostStep.descendants` and `CostWaterfall.nodes`.
struct CostStepNode {
    id: u8[..48] = [],
    name: u8[..80] = [],
    kind: CostStepKind = CostStepKind.Llm,
    status: CostStepStatus = CostStepStatus.Done,
    has_model: bool = false,
    model: u8[..48] = [],
    has_detail: bool = false,
    detail: u8[..80] = [],
    has_icon: bool = false,
    icon: u8[..32] = [],
    tokens_in: i64 = 0,
    tokens_out: i64 = 0,
    cost: f64 = 0.0,
    duration_ms: i64 = 0,
    has_input: bool = false,
    input: u8[..192] = [],
    has_output: bool = false,
    output: u8[..192] = [],
    has_error: bool = false,
    error: u8[..160] = [],
    parent_idx: i64 = -1,
}

// Hierarchical step builder supporting arbitrary nesting depth via `with_children` / `with_child`.
struct CostStep {
    id: u8[..48] = [],
    name: u8[..80] = [],
    kind: CostStepKind = CostStepKind.Llm,
    status: CostStepStatus = CostStepStatus.Done,
    has_model: bool = false,
    model: u8[..48] = [],
    has_detail: bool = false,
    detail: u8[..80] = [],
    has_icon: bool = false,
    icon: u8[..32] = [],
    tokens_in: i64 = 0,
    tokens_out: i64 = 0,
    cost: f64 = 0.0,
    duration_ms: i64 = 0,
    has_input: bool = false,
    input: u8[..192] = [],
    has_output: bool = false,
    output: u8[..192] = [],
    has_error: bool = false,
    error: u8[..160] = [],
    descendants: CostStepNode[..24] = [],
}

fn step_new(id: const u8[:], name: const u8[:], kind: CostStepKind) -> CostStep {
    CostStep {
        id: buf48(id),
        name: buf80(name),
        kind: kind,
        status: CostStepStatus.Done,
        has_model: false,
        model: [],
        has_detail: false,
        detail: [],
        has_icon: false,
        icon: [],
        tokens_in: 0,
        tokens_out: 0,
        cost: 0.0,
        duration_ms: 0,
        has_input: false,
        input: [],
        has_output: false,
        output: [],
        has_error: false,
        error: [],
        descendants: [],
    }
}

fn with_status(step: CostStep, status: CostStepStatus) -> CostStep {
    var out = step;
    out.status = status;
    out
}

fn with_model(step: CostStep, model: const u8[:]) -> CostStep {
    var out = step;
    out.has_model = model.len > 0;
    out.model = buf48(model);
    out
}

fn with_detail(step: CostStep, detail: const u8[:]) -> CostStep {
    var out = step;
    out.has_detail = detail.len > 0;
    out.detail = buf80(detail);
    out
}

fn with_icon(step: CostStep, icon: const u8[:]) -> CostStep {
    var out = step;
    out.has_icon = icon.len > 0;
    out.icon = buf32(icon);
    out
}

fn with_tokens(step: CostStep, tokens_in: i64, tokens_out: i64) -> CostStep {
    var out = step;
    out.tokens_in = max(0, tokens_in);
    out.tokens_out = max(0, tokens_out);
    out
}

fn with_cost(step: CostStep, cost: f64) -> CostStep {
    var out = step;
    out.cost = cost;
    out
}

fn with_duration_ms(step: CostStep, duration_ms: i64) -> CostStep {
    var out = step;
    out.duration_ms = max(0, duration_ms);
    out
}

fn with_io(step: CostStep, input: const u8[:], output: const u8[:]) -> CostStep {
    var out = step;
    out.has_input = input.len > 0;
    out.input = buf192(input);
    out.has_output = output.len > 0;
    out.output = buf192(output);
    out
}

fn with_input(step: CostStep, input: const u8[:]) -> CostStep {
    var out = step;
    out.has_input = input.len > 0;
    out.input = buf192(input);
    out
}

fn with_output(step: CostStep, output: const u8[:]) -> CostStep {
    var out = step;
    out.has_output = output.len > 0;
    out.output = buf192(output);
    out
}

fn with_error(step: CostStep, err_msg: const u8[:]) -> CostStep {
    var out = step;
    out.status = CostStepStatus.Failed;
    out.has_error = err_msg.len > 0;
    out.error = buf160(err_msg);
    out
}

fn step_to_node(step: const CostStep&, parent_idx: i64) -> CostStepNode {
    CostStepNode {
        id: step.id,
        name: step.name,
        kind: step.kind,
        status: step.status,
        has_model: step.has_model,
        model: step.model,
        has_detail: step.has_detail,
        detail: step.detail,
        has_icon: step.has_icon,
        icon: step.icon,
        tokens_in: max(0, step.tokens_in),
        tokens_out: max(0, step.tokens_out),
        cost: step.cost,
        duration_ms: max(0, step.duration_ms),
        has_input: step.has_input,
        input: step.input,
        has_output: step.has_output,
        output: step.output,
        has_error: step.has_error,
        error: step.error,
        parent_idx: parent_idx,
    }
}

fn append_child_step(out: CostStep&, kid: const CostStep&) {
    if out.descendants.len >= MAX_DESCENDANTS { return; }
    let kid_slot = out.descendants.len;
    out.descendants.push(step_to_node(kid, -1));
    var di: i64 = 0;
    while di < kid.descendants.len && out.descendants.len < MAX_DESCENDANTS {
        var dn = kid.descendants[di];
        dn.parent_idx = if dn.parent_idx < 0 { kid_slot } else { kid_slot + 1 + dn.parent_idx };
        out.descendants.push(dn);
        di += 1;
    }
}

fn with_child(step: CostStep, kid: CostStep) -> CostStep {
    var out = step;
    append_child_step(out, kid);
    out
}

fn with_children(step: CostStep, kids: const CostStep[:]) -> CostStep {
    var out = step;
    out.descendants.resize(0);
    var ki: i64 = 0;
    while ki < kids.len {
        append_child_step(out, kids[ki]);
        ki += 1;
    }
    out
}

fn unpack_steps_into(out: CostStepNode[..48]&, steps: const CostStep[:]) {
    out.resize(0);
    var si: i64 = 0;
    while si < steps.len && out.len < MAX_STEPS {
        let base_idx = out.len;
        out.push(step_to_node(steps[si], -1));
        var di: i64 = 0;
        while di < steps[si].descendants.len && out.len < MAX_STEPS {
            var dn = steps[si].descendants[di];
            dn.parent_idx = if dn.parent_idx < 0 { base_idx } else { base_idx + 1 + dn.parent_idx };
            out.push(dn);
            di += 1;
        }
        si += 1;
    }
}

// --- Computed Waterfall Row & Summary ---

struct FlatCostRow {
    id: u8[..48] = [],
    has_parent: bool = false,
    parent_id: u8[..48] = [],
    name: u8[..80] = [],
    kind: CostStepKind = CostStepKind.Llm,
    status: CostStepStatus = CostStepStatus.Done,
    has_sub_label: bool = false,
    sub_label: u8[..80] = [],
    has_artwork: bool = false,
    artwork_key: u8[..32] = [],
    level: i64 = 0,
    has_children: bool = false,
    child_count: i64 = 0,
    folded: bool = false,
    visible: bool = true,
    tokens_in: i64 = 0,
    tokens_out: i64 = 0,
    cost: f64 = 0.0,
    duration_ms: i64 = 0,
    cost_start: f64 = 0.0,
    cost_delta: f64 = 0.0,
    tok_start: f64 = 0.0,
    tok_delta: f64 = 0.0,
    is_credit: bool = false,
    has_input: bool = false,
    input: u8[..192] = [],
    has_output: bool = false,
    output: u8[..192] = [],
    has_error: bool = false,
    error: u8[..160] = [],
}

struct WaterfallSummary {
    rows: FlatCostRow[..48] = [],
    total_cost: f64 = 0.0,
    total_in: i64 = 0,
    total_out: i64 = 0,
    cost_axis_max: f64 = 0.08,
    tok_axis_max: f64 = 15000.0,
    has_top_cost: bool = false,
    top_cost_idx: i64 = -1,
    top_cost_id: u8[..48] = [],
    top_cost_name: u8[..80] = [],
    top_cost_val: f64 = 0.0,
    has_top_tok: bool = false,
    top_tok_idx: i64 = -1,
    top_tok_id: u8[..48] = [],
    top_tok_name: u8[..80] = [],
    top_tok_val: i64 = 0,
    run_status: CostStepStatus = CostStepStatus.Done,
}

// --- Provider Artwork & Tool Icon Inference (1:1 Rust L260-338) ---

fn infer_provider_key(step: const CostStepNode&) -> u8[..32] {
    if step.has_icon && step.icon.len > 0 {
        return step.icon;
    }
    if step.has_model && step.model.len > 0 {
        if contains_ci(step.model, "claude")
            || contains_ci(step.model, "opus")
            || contains_ci(step.model, "sonnet")
            || contains_ci(step.model, "haiku")
        {
            return buf32("claude");
        }
        if contains_ci(step.model, "gemini") {
            return buf32("gemini");
        }
        if contains_ci(step.model, "gpt")
            || contains_ci(step.model, "o1")
            || contains_ci(step.model, "o3")
            || contains_ci(step.model, "o4")
            || contains_ci(step.model, "openai")
        {
            return buf32("openai");
        }
        if contains_ci(step.model, "grok") {
            return buf32("xai");
        }
        if contains_ci(step.model, "mistral") {
            return buf32("mistral");
        }
    }
    if contains_ci(step.name, "github") { return buf32("github"); }
    if contains_ci(step.name, "slack") { return buf32("slack"); }
    if contains_ci(step.name, "stripe") { return buf32("stripe"); }
    if contains_ci(step.name, "notion") { return buf32("notion"); }
    []
}

fn infer_tool_pro_icon(name: const u8[:]) -> kui::ProIcon {
    if contains_ci(name, "db")
        || contains_ci(name, "sql")
        || contains_ci(name, "postgres")
        || contains_ci(name, "warehouse")
        || contains_ci(name, "usage")
    {
        return kui::ProIcon.Database;
    }
    if contains_ci(name, "search")
        || contains_ci(name, "find")
        || contains_ci(name, "query")
    {
        return kui::ProIcon.Search;
    }
    if contains_ci(name, "fetch")
        || contains_ci(name, "http")
        || contains_ci(name, "web")
        || contains_ci(name, "url")
        || contains_ci(name, "crawl")
        || contains_ci(name, "page")
        || contains_ci(name, "review")
    {
        return kui::ProIcon.Globe;
    }
    if contains_ci(name, "verify")
        || contains_ci(name, "check")
        || contains_ci(name, "valid")
        || contains_ci(name, "cit")
    {
        return kui::ProIcon.Check;
    }
    if contains_ci(name, "read")
        || contains_ci(name, "file")
        || contains_ci(name, "doc")
    {
        return kui::ProIcon.PageDoc;
    }
    if contains_ci(name, "mail") || contains_ci(name, "send") {
        return kui::ProIcon.Mail;
    }
    kui::ProIcon.Terminal
}

// --- Nice Axis Ceilings & Exact Formatters (1:1 Rust L390-469) ---

fn nice_cost_ceiling(v_in: f64) -> f64 {
    let v = if is_finite(v_in) && v_in > 0.0 { v_in } else { 0.05 };
    let steps: f64[14] = [
        0.02, 0.05, 0.08, 0.10, 0.15, 0.20, 0.25, 0.40, 0.50, 0.80, 1.0, 2.0, 5.0, 10.0,
    ];
    var idx: i64 = 0;
    while idx < 14 {
        if steps[idx] >= v * 1.04 { return steps[idx]; }
        idx += 1;
    }
    ceil(v * 1.15 * 10.0) / 10.0
}

fn nice_token_ceiling(v_in: f64) -> f64 {
    let v = if is_finite(v_in) && v_in > 0.0 { v_in } else { 10000.0 };
    let steps: f64[12] = [
        2000.0, 5000.0, 10000.0, 15000.0, 20000.0, 30000.0, 40000.0, 50000.0, 80000.0,
        100000.0, 200000.0, 500000.0,
    ];
    var idx: i64 = 0;
    while idx < 12 {
        if steps[idx] >= v * 1.04 { return steps[idx]; }
        idx += 1;
    }
    ceil(v * 1.15 / 10000.0) * 10000.0
}

fn format_usd(amount: f64) -> u8[..24] {
    var out: u8[..24] = [];
    if !is_finite(amount) {
        out.append("–");
        return out;
    }
    let neg = amount < -0.0000001;
    let a = abs(amount);
    if a < 0.000001 {
        out.append("$0");
        return out;
    }
    if neg { out.append("-"); }
    if a < 0.01 {
        let ten_k = floor(a * 10000.0 + 0.5) as i64;
        let d0 = ten_k / 10000;
        let frac = ten_k % 10000;
        format(out, "$", d0, ".");
        if frac < 1000 { out.push('0'); }
        if frac < 100 { out.push('0'); }
        if frac < 10 { out.push('0'); }
        format(out, frac);
        return out;
    }
    if a < 1.0 {
        let mills = floor(a * 1000.0 + 0.5) as i64;
        if mills < 1000 {
            if (mills % 100) == 0 {
                format(out, "$0.", mills / 100);
            } else if (mills % 10) == 0 {
                let h = mills / 10;
                format(out, "$0.", if h < 10 { "0" } else { "" }, h);
            } else {
                format(
                    out,
                    "$0.",
                    if mills < 100 { "0" } else { "" },
                    if mills < 10 { "0" } else { "" },
                    mills,
                );
            }
            return out;
        }
    }
    let cents = floor(a * 100.0 + 0.5) as i64;
    let whole = cents / 100;
    let rem = cents % 100;
    format(out, "$", whole, ".", if rem < 10 { "0" } else { "" }, rem);
    out
}

fn format_tokens(count: i64) -> u8[..24] {
    var out: u8[..24] = [];
    if count <= 0 {
        out.append("0");
        return out;
    }
    if count < 1000 {
        format(out, count);
        return out;
    }
    if count < 100000 {
        let tenths = (count + 50) / 100;
        let whole = tenths / 10;
        let dec = tenths % 10;
        if dec == 0 {
            format(out, whole, "k");
        } else {
            format(out, whole, ".", dec, "k");
        }
        return out;
    }
    if count < 1000000 {
        let k = (count + 500) / 1000;
        format(out, k, "k");
        return out;
    }
    let hundredths = floor(count / 10000.0 + 0.5) as i64;
    let whole = hundredths / 100;
    let rem = hundredths % 100;
    format(out, whole, ".", if rem < 10 { "0" } else { "" }, rem, "M");
    out
}

fn format_duration_ms(ms: i64) -> u8[..24] {
    var out: u8[..24] = [];
    if ms <= 0 {
        out.append("–");
        return out;
    }
    if ms < 1000 {
        format(out, ms, "ms");
        return out;
    }
    if ms < 60000 {
        let tenths = (ms + 50) / 100;
        format(out, tenths / 10, ".", tenths % 10, "s");
        return out;
    }
    let mins = ms / 60000;
    let secs = (ms % 60000) / 1000;
    format(out, mins, "m ", if secs < 10 { "0" } else { "" }, secs, "s");
    out
}

// --- Exact Recursive Waterfall Computation (1:1 Rust L471-698) ---

struct WalkCursors {
    cost_cursor: f64 = 0.0,
    tok_cursor: f64 = 0.0,
    peak_cost: f64 = 0.0,
    peak_tok: f64 = 0.0,
    has_running: bool = false,
    has_failed: bool = false,
}

fn count_direct_children(nodes: const CostStepNode[:], parent_idx: i64) -> i64 {
    var cnt: i64 = 0;
    var idx: i64 = 0;
    while idx < nodes.len {
        if nodes[idx].parent_idx == parent_idx {
            cnt += 1;
        }
        idx += 1;
    }
    cnt
}

recursive fn walk_step_node(
    nodes: const CostStepNode[:],
    node_idx: i64,
    has_parent: bool,
    parent_id: const u8[:],
    level: i64,
    ancestor_hidden: bool,
    collapsed: const u8[..48][:],
    sum: WaterfallSummary&,
    cur: WalkCursors&,
) -> i64, i64, f64, i64, i64 {
    let step .= nodes[node_idx];
    if step.status == CostStepStatus.Running { cur.has_running = true; }
    if step.status == CostStepStatus.Failed { cur.has_failed = true; }

    let own_cost: f64 = if is_finite(step.cost) { step.cost } else { 0.0 };
    let own_in = max(0, step.tokens_in);
    let own_out = max(0, step.tokens_out);
    let own_tok = (own_in + own_out) as f64;
    let direct_kids = count_direct_children(nodes, node_idx);
    let has_kids = direct_kids > 0;
    let folded = id_set_contains(collapsed, step.id);

    let sub_lbl = if step.has_model && step.model.len > 0 {
        buf80(step.model)
    } else if step.has_detail && step.detail.len > 0 {
        step.detail
    } else {
        []
    };
    let art_key = infer_provider_key(step);

    if sum.rows.len >= MAX_STEPS {
        return own_in, own_out, own_cost, max(0, step.duration_ms), 0;
    }

    let row_idx = sum.rows.len;
    sum.rows.push(FlatCostRow {
        id: step.id,
        has_parent: has_parent,
        parent_id: if has_parent { buf48(parent_id) } else { [] },
        name: step.name,
        kind: step.kind,
        status: step.status,
        has_sub_label: sub_lbl.len > 0,
        sub_label: sub_lbl,
        has_artwork: art_key.len > 0,
        artwork_key: art_key,
        level: level,
        has_children: has_kids,
        child_count: 0,
        folded: folded,
        visible: !ancestor_hidden,
        tokens_in: own_in,
        tokens_out: own_out,
        cost: own_cost,
        duration_ms: max(0, step.duration_ms),
        cost_start: cur.cost_cursor,
        cost_delta: 0.0,
        tok_start: cur.tok_cursor,
        tok_delta: 0.0,
        is_credit: false,
        has_input: step.has_input && step.input.len > 0,
        input: step.input,
        has_output: step.has_output && step.output.len > 0,
        output: step.output,
        has_error: step.has_error && step.error.len > 0,
        error: step.error,
    });

    if !has_kids {
        let c_start = if own_cost >= 0.0 {
            cur.cost_cursor
        } else {
            max(0.0, cur.cost_cursor + own_cost)
        };
        let c_delta = abs(own_cost);
        cur.cost_cursor = max(0.0, cur.cost_cursor + own_cost);
        cur.peak_cost = max(cur.peak_cost, max(cur.cost_cursor, c_start + c_delta));

        let t_start = cur.tok_cursor;
        cur.tok_cursor += own_tok;
        cur.peak_tok = max(cur.peak_tok, cur.tok_cursor);

        sum.total_in += own_in;
        sum.total_out += own_out;

        sum.rows[row_idx].cost_start = c_start;
        sum.rows[row_idx].cost_delta = c_delta;
        sum.rows[row_idx].tok_start = t_start;
        sum.rows[row_idx].tok_delta = own_tok;
        sum.rows[row_idx].is_credit = own_cost < -0.0000001;

        if own_cost > 0.0 && (!sum.has_top_cost || own_cost > sum.top_cost_val) {
            sum.has_top_cost = true;
            sum.top_cost_idx = row_idx;
            sum.top_cost_id = step.id;
            sum.top_cost_name = step.name;
            sum.top_cost_val = own_cost;
        }
        let leaf_tok = own_in + own_out;
        if leaf_tok > 0 && (!sum.has_top_tok || leaf_tok > sum.top_tok_val) {
            sum.has_top_tok = true;
            sum.top_tok_idx = row_idx;
            sum.top_tok_id = step.id;
            sum.top_tok_name = step.name;
            sum.top_tok_val = leaf_tok;
        }

        return own_in, own_out, own_cost, max(0, step.duration_ms), 1;
    }

    let start_c = cur.cost_cursor;
    let start_t = cur.tok_cursor;
    var sum_in = own_in;
    var sum_out = own_out;
    var sum_cost = own_cost;
    var sum_dur: i64 = 0;
    var desc_leaves: i64 = 0;

    if abs(own_cost) > 0.00000001 || own_tok > 0.0 {
        cur.cost_cursor = max(0.0, cur.cost_cursor + own_cost);
        cur.tok_cursor += own_tok;
        cur.peak_cost = max(cur.peak_cost, cur.cost_cursor);
        cur.peak_tok = max(cur.peak_tok, cur.tok_cursor);
        sum.total_in += own_in;
        sum.total_out += own_out;
    }

    let child_hidden = ancestor_hidden || folded;
    var ci: i64 = 0;
    while ci < nodes.len {
        if nodes[ci].parent_idx == node_idx {
            let k_in, k_out, k_cost, k_dur, k_leaves = walk_step_node(
                nodes,
                ci,
                true,
                step.id,
                level + 1,
                child_hidden,
                collapsed,
                sum,
                cur,
            );
            sum_in += k_in;
            sum_out += k_out;
            sum_cost += k_cost;
            sum_dur += k_dur;
            desc_leaves += k_leaves;
        }
        ci += 1;
    }

    let dur = if step.duration_ms > 0 { step.duration_ms } else { sum_dur };
    let end_c = cur.cost_cursor;
    let end_t = cur.tok_cursor;
    sum.rows[row_idx].tokens_in = sum_in;
    sum.rows[row_idx].tokens_out = sum_out;
    sum.rows[row_idx].cost = sum_cost;
    sum.rows[row_idx].duration_ms = dur;
    sum.rows[row_idx].child_count = direct_kids;
    sum.rows[row_idx].cost_start = min(start_c, end_c);
    sum.rows[row_idx].cost_delta = abs(end_c - start_c);
    sum.rows[row_idx].tok_start = start_t;
    sum.rows[row_idx].tok_delta = max(0.0, end_t - start_t);
    sum.rows[row_idx].is_credit = sum_cost < -0.0000001;

    return sum_in, sum_out, sum_cost, dur, desc_leaves;
}

fn compute_waterfall_nodes(
    nodes: const CostStepNode[:],
    collapsed: const u8[..48][:],
) -> WaterfallSummary {
    var sum = WaterfallSummary {};
    var cur = WalkCursors {};

    var ni: i64 = 0;
    while ni < nodes.len {
        if nodes[ni].parent_idx < 0 {
            let _, _, _, _, _ = walk_step_node(
                nodes,
                ni,
                false,
                "",
                0,
                false,
                collapsed,
                sum,
                cur,
            );
        }
        ni += 1;
    }

    var actual_peak_tok = max(cur.peak_tok, cur.tok_cursor);
    var ri: i64 = 0;
    while ri < sum.rows.len {
        let end_tok = sum.rows[ri].tok_start + sum.rows[ri].tok_delta;
        if end_tok > actual_peak_tok { actual_peak_tok = end_tok; }
        ri += 1;
    }

    sum.total_cost = cur.cost_cursor;
    sum.cost_axis_max = nice_cost_ceiling(cur.peak_cost);
    sum.tok_axis_max = nice_token_ceiling(actual_peak_tok);
    sum.run_status = if cur.has_failed {
        CostStepStatus.Failed
    } else if cur.has_running {
        CostStepStatus.Running
    } else {
        CostStepStatus.Done
    };
    sum
}

fn compute_waterfall(
    steps: const CostStep[:],
    collapsed: const u8[..48][:],
) -> WaterfallSummary {
    var arena: CostStepNode[..48] = [];
    unpack_steps_into(arena, steps);
    compute_waterfall_nodes(arena, collapsed)
}

fn compute_waterfall(steps: const CostStep[:]) -> WaterfallSummary {
    var empty_set: u8[..48][..24] = [];
    compute_waterfall(steps, empty_set)
}

fn compute_waterfall_ids(
    steps: const CostStep[:],
    collapsed_ids: const (const u8[:])[:],
) -> WaterfallSummary {
    var set_buf: u8[..48][..24] = [];
    var idx: i64 = 0;
    while idx < collapsed_ids.len && set_buf.len < MAX_COLLAPSED {
        let _ = insert_id_into_set(set_buf, collapsed_ids[idx]);
        idx += 1;
    }
    compute_waterfall(steps, set_buf)
}

// --- Default Cost Steps (1:1 Rust L700-815) ---

fn default_cost_steps(zh: bool = false) -> CostStep[..8] {
    var list: CostStep[..8] = [];

    list.push(
        step_new("plan", tr_zh(zh, "Plan the report", "规划调研提纲"), CostStepKind.Llm)
            .with_model("Claude Opus 4.6")
            .with_tokens(4120, 960)
            .with_cost(0.044)
            .with_duration_ms(2900)
            .with_io(
                tr_zh(
                    zh,
                    "Write an executive benchmark report on 2026 frontier LLM API pricing, caching discounts, and batch tiers.",
                    "撰写 2026 前沿大模型 API 定价、上下文缓存折扣与批处理阶梯价格基准报告。",
                ),
                "1. Gather provider pricing tables\n2. Normalize USD / 1M token rates\n3. Synthesize workload cost matrix",
            ),
    );

    var research_kids: CostStep[..4] = [];
    research_kids.push(
        step_new("s1", "web_search", CostStepKind.Tool)
            .with_detail(tr_zh(zh, "API prices 2026", "2026 API 价格表"))
            .with_tokens(620, 1840)
            .with_cost(0.011)
            .with_duration_ms(1280)
            .with_io(
                "{ \"query\": \"frontier LLM API pricing per 1M tokens 2026\" }",
                "12 official pricing documents matched",
            ),
    );
    research_kids.push(
        step_new("s2", tr_zh(zh, "Extract rate cards", "提取结构化单价"), CostStepKind.Llm)
            .with_model("Gemini 2.5 Flash")
            .with_tokens(6800, 1420)
            .with_cost(0.018)
            .with_duration_ms(2140)
            .with_io(
                "Normalize input, cached-input, and output USD/1M rates into typed JSON.",
                "{ \"models\": 9, \"unit\": \"USD_per_1M\", \"cache_discount\": \"75%-90%\" }",
            ),
    );
    research_kids.push(
        step_new("s3", "verify_citations", CostStepKind.Tool)
            .with_detail(tr_zh(zh, "9 provider URLs", "核验 9 处官方来源"))
            .with_tokens(940, 510)
            .with_cost(0.007)
            .with_duration_ms(1120)
            .with_io(
                "{ \"urls\": 9, \"check_last_modified\": true }",
                "9/9 rate cards verified (HTTP 200)",
            ),
    );

    list.push(
        step_new("research", tr_zh(zh, "Researcher", "价格检索子智能体"), CostStepKind.Agent)
            .with_model("Gemini 2.5 Flash")
            .with_duration_ms(5100)
            .with_io(
                tr_zh(
                    zh,
                    "Collect official 2026 API rate cards across Anthropic, OpenAI, and Google Cloud.",
                    "抓取 Anthropic、OpenAI 与 Google Cloud 官方最新 API 价目表。",
                ),
                tr_zh(
                    zh,
                    "Indexed 9 frontier models with verified input, cached-input, and output rates.",
                    "已归档 9 款前沿模型的输入、缓存命中与输出单价。",
                ),
            )
            .with_children(research_kids),
    );

    list.push(
        step_new("synthesize", tr_zh(zh, "Synthesize pricing matrix", "汇总对比矩阵"), CostStepKind.Llm)
            .with_model("Claude Opus 4.6")
            .with_tokens(8450, 2180)
            .with_cost(0.062)
            .with_duration_ms(4200)
            .with_io(
                tr_zh(
                    zh,
                    "Build a side-by-side cost comparison across interactive chat, coding agents, and nightly batch pipelines.",
                    "生成交互对话、编码智能体与夜间批处理三类负载的成本对比矩阵。",
                ),
                tr_zh(
                    zh,
                    "Produced 9-model comparison table + caching break-even thresholds.",
                    "已输出 9 模型单价对比表与缓存盈亏平衡阈值分析。",
                ),
            ),
    );

    list.push(
        step_new("draft", tr_zh(zh, "Draft executive summary", "生成执行摘要"), CostStepKind.Llm)
            .with_status(CostStepStatus.Running)
            .with_model("GPT-5")
            .with_tokens(3600, 1140)
            .with_cost(0.024)
            .with_duration_ms(3100)
            .with_io(
                tr_zh(
                    zh,
                    "Summarize the key 2026 cost takeaways for engineering leadership in 3 crisp bullets.",
                    "用三条精炼要点为研发负责人总结 2026 API 选型与降本建议。",
                ),
                tr_zh(
                    zh,
                    "Streaming section 3 of 3: prompt-caching routing saves 64% on multi-turn agent loops…",
                    "正在流式生成第 3/3 节：多轮智能体循环启用提示词缓存可节省 64% 成本…",
                ),
            ),
    );

    list
}

// --- Stateful Component Model & Public API (1:1 Rust `CostWaterfall`) ---

struct CostWaterfall {
    id_str: u8[..48] = [],
    has_title: bool = false,
    title: u8[..96] = [],
    has_task: bool = false,
    task: u8[..96] = [],
    uses_default_task: bool = true,
    uses_default_steps: bool = true,
    default_lang_zh: bool = false,
    has_status_override: bool = false,
    status_override: CostStepStatus = CostStepStatus.Done,
    nodes: CostStepNode[..48] = [],
    mode: CostMeasureMode = CostMeasureMode.Cost,
    collapsed: u8[..48][..24] = [],
    has_open: bool = false,
    open_id: u8[..48] = [],
    has_hovered: bool = false,
    hovered_id: u8[..48] = [],
    focused_row: i64 = 0,
    has_max_height: bool = false,
    max_height: f32 = 0.0,
    loading: bool = false,
    empty: bool = false,
    started_at: f64 = -1.0,
    measured_w: f32 = 756.0,
    last_viewport_w: f32 = 0.0,
    pending_events: CostWaterfallEvent[..24] = [],
}

fn push_event(wf: CostWaterfall&, ev: CostWaterfallEvent) {
    if wf.pending_events.len >= MAX_EVENTS {
        var idx: i64 = 0;
        while idx + 1 < wf.pending_events.len {
            wf.pending_events[idx] = wf.pending_events[idx + 1];
            idx += 1;
        }
        wf.pending_events.resize(wf.pending_events.len - 1);
    }
    wf.pending_events.push(ev);
}

fn events(wf: const CostWaterfall&) -> const CostWaterfallEvent[:] {
    wf.pending_events
}

fn drain_events(wf: CostWaterfall&) -> CostWaterfallEvent[..24] {
    var out: CostWaterfallEvent[..24] = [];
    var idx: i64 = 0;
    while idx < wf.pending_events.len {
        out.push(wf.pending_events[idx]);
        idx += 1;
    }
    wf.pending_events.resize(0);
    out
}

fn new(id: const u8[:]) -> CostWaterfall {
    let zh = kui::ui_language() == kui::UiLanguage.Chinese;
    let steps = default_cost_steps(zh);
    var wf = CostWaterfall {
        id_str: buf48(if id.len > 0 { id } else { "cost-waterfall" }),
        has_title: false,
        title: [],
        has_task: true,
        task: buf96(tr_zh(zh, "Report on LLM API prices in 2026", "2026 大模型 API 定价基准报告")),
        uses_default_task: true,
        uses_default_steps: true,
        default_lang_zh: zh,
        has_status_override: false,
        status_override: CostStepStatus.Done,
        nodes: [],
        mode: CostMeasureMode.Cost,
        collapsed: [],
        has_open: false,
        open_id: [],
        has_hovered: false,
        hovered_id: [],
        focused_row: 0,
        has_max_height: false,
        max_height: 0.0,
        loading: false,
        empty: false,
        started_at: -1.0,
        measured_w: 756.0,
        last_viewport_w: 0.0,
        pending_events: [],
    };
    unpack_steps_into(wf.nodes, steps);
    wf
}

fn with_title(wf: CostWaterfall, title: const u8[:]) -> CostWaterfall {
    var out = wf;
    out.has_title = title.len > 0;
    out.title = buf96(title);
    out
}

fn with_task(wf: CostWaterfall, task: const u8[:]) -> CostWaterfall {
    var out = wf;
    out.uses_default_task = false;
    out.has_task = task.len > 0;
    out.task = buf96(task);
    out
}

fn with_steps(wf: CostWaterfall, steps: const CostStep[:]) -> CostWaterfall {
    var out = wf;
    out.uses_default_steps = false;
    unpack_steps_into(out.nodes, steps);
    out
}

fn with_mode(wf: CostWaterfall, mode: CostMeasureMode) -> CostWaterfall {
    var out = wf;
    out.mode = mode;
    out
}

fn with_status(wf: CostWaterfall, status: CostStepStatus) -> CostWaterfall {
    var out = wf;
    out.has_status_override = true;
    out.status_override = status;
    out
}

fn with_status_clear(wf: CostWaterfall) -> CostWaterfall {
    var out = wf;
    out.has_status_override = false;
    out
}

fn with_collapsed(wf: CostWaterfall, ids: const (const u8[:])[:]) -> CostWaterfall {
    var out = wf;
    out.collapsed.resize(0);
    var idx: i64 = 0;
    while idx < ids.len && out.collapsed.len < MAX_COLLAPSED {
        let _ = insert_id_into_set(out.collapsed, ids[idx]);
        idx += 1;
    }
    sort_id_set(out.collapsed);
    out
}

fn with_open_id(wf: CostWaterfall, open_id: const u8[:]) -> CostWaterfall {
    var out = wf;
    out.has_open = open_id.len > 0;
    out.open_id = buf48(open_id);
    out
}

fn with_max_height(wf: CostWaterfall, max_height: f32) -> CostWaterfall {
    var out = wf;
    out.has_max_height = max_height > 0.0;
    out.max_height = max(0.0, max_height);
    out
}

fn with_loading(wf: CostWaterfall, loading: bool) -> CostWaterfall {
    var out = wf;
    out.loading = loading;
    out
}

fn with_empty(wf: CostWaterfall, empty: bool) -> CostWaterfall {
    var out = wf;
    out.empty = empty;
    out
}

// --- State Mutations & Event Emission (1:1 Rust L958-1028) ---

fn set_mode(wf: CostWaterfall&, next: CostMeasureMode) {
    if wf.mode != next {
        wf.mode = next;
        push_event(wf, CostWaterfallEvent.ModeChanged { mode: next });
    }
}

fn toggle_open(wf: CostWaterfall&, target_id: const u8[:]) {
    if wf.has_open && bytes_eq(wf.open_id, target_id) {
        wf.has_open = false;
        wf.open_id.resize(0);
    } else {
        wf.has_open = true;
        wf.open_id = buf48(target_id);
    }
    push_event(
        wf,
        CostWaterfallEvent.OpenChanged {
            has_open: wf.has_open,
            open_id: wf.open_id,
        },
    );
}

fn row_is_hidden_in_summary(rows: const FlatCostRow[:], target_id: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < rows.len {
        if bytes_eq(rows[idx].id, target_id) {
            return !rows[idx].visible;
        }
        idx += 1;
    }
    false
}

fn toggle_fold(wf: CostWaterfall&, target_id: const u8[:]) {
    let was_folded = remove_id_from_set(wf.collapsed, target_id);
    if !was_folded {
        let _ = insert_id_into_set(wf.collapsed, target_id);
        let summary = compute_waterfall_nodes(wf.nodes, wf.collapsed);
        if wf.has_open && row_is_hidden_in_summary(summary.rows, wf.open_id) {
            wf.has_open = false;
            wf.open_id.resize(0);
            push_event(
                wf,
                CostWaterfallEvent.OpenChanged {
                    has_open: false,
                    open_id: [],
                },
            );
        }
    }
    sort_id_set(wf.collapsed);
    push_event(
        wf,
        CostWaterfallEvent.CollapsedChanged {
            collapsed: wf.collapsed,
        },
    );
}

fn find_row_index_by_id(rows: const FlatCostRow[:], target_id: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < rows.len {
        if bytes_eq(rows[idx].id, target_id) { return idx; }
        idx += 1;
    }
    -1
}

fn find_visible_pos_by_id(rows: const FlatCostRow[:], target_id: const u8[:]) -> i64 {
    var pos: i64 = 0;
    var idx: i64 = 0;
    while idx < rows.len {
        if rows[idx].visible {
            if bytes_eq(rows[idx].id, target_id) { return pos; }
            pos += 1;
        }
        idx += 1;
    }
    -1
}

fn jump_to_top_step(wf: CostWaterfall&, target_id: const u8[:]) {
    var empty_set: u8[..48][..24] = [];
    let full = compute_waterfall_nodes(wf.nodes, empty_set);
    var cur_id = buf48(target_id);
    var has_cur = cur_id.len > 0;
    var unfolded = false;
    var hops: i64 = 0;
    while has_cur && hops <= MAX_STEPS {
        hops += 1;
        let r_idx = find_row_index_by_id(full.rows, cur_id);
        if r_idx < 0 { break; }
        if full.rows[r_idx].has_parent {
            if remove_id_from_set(wf.collapsed, full.rows[r_idx].parent_id) {
                unfolded = true;
            }
            cur_id = full.rows[r_idx].parent_id;
        } else {
            has_cur = false;
        }
    }
    if unfolded {
        sort_id_set(wf.collapsed);
        push_event(
            wf,
            CostWaterfallEvent.CollapsedChanged {
                collapsed: wf.collapsed,
            },
        );
    }
    let vis_sum = compute_waterfall_nodes(wf.nodes, wf.collapsed);
    let pos = find_visible_pos_by_id(vis_sum.rows, target_id);
    if pos >= 0 {
        wf.focused_row = pos;
    }
    wf.has_open = true;
    wf.open_id = buf48(target_id);
    push_event(
        wf,
        CostWaterfallEvent.OpenChanged {
            has_open: true,
            open_id: wf.open_id,
        },
    );
}

// --- Pointer & Keyboard Interaction Helpers ---

fn collect_visible_indices(rows: const FlatCostRow[:]) -> i64[..48] {
    var vis: i64[..48] = [];
    var idx: i64 = 0;
    while idx < rows.len {
        if rows[idx].visible { vis.push(idx); }
        idx += 1;
    }
    vis
}

fn scan_row_interactions(
    ui: const kui_ui::Ui&,
    base: u64,
    rows: const FlatCostRow[:],
    vis: const i64[:],
) -> i64, i64, i64, bool {
    var hov_row: i64 = -1;
    var clicked_row_vis: i64 = -1;
    var clicked_chev_row: i64 = -1;
    var any_focus = false;

    var vi: i64 = 0;
    while vi < vis.len {
        let ri = vis[vi];
        let row .= rows[ri];
        let reid = row_eid(base, row.id);
        let ceid: u64 = if row.has_children { chev_eid(base, row.id) } else { 0 };

        if ui.is_hovered(reid) || (ceid != 0 && ui.is_hovered(ceid)) {
            hov_row = ri;
        }
        if ui.is_focused(reid) || (ceid != 0 && ui.is_focused(ceid)) {
            any_focus = true;
        }
        if ceid != 0 && ui.was_clicked(ceid) {
            clicked_chev_row = ri;
        } else if ui.was_clicked(reid) {
            clicked_row_vis = vi;
        }
        vi += 1;
    }
    return hov_row, clicked_row_vis, clicked_chev_row, any_focus;
}

fn find_vis_index_for_id(rows: const FlatCostRow[:], vis: const i64[:], target_id: const u8[:]) -> i64 {
    var vi: i64 = 0;
    while vi < vis.len {
        if bytes_eq(rows[vis[vi]].id, target_id) { return vi; }
        vi += 1;
    }
    -1
}

fn update_interactions(
    wf: CostWaterfall&,
    ui: kui_ui::Ui&,
    base: u64,
    summary_in: const WaterfallSummary&,
) {
    if wf.loading { return; }

    // 1. Mode segmented switch clicks
    if ui.was_clicked(mode_cost_eid(base)) {
        set_mode(wf, CostMeasureMode.Cost);
    }
    if ui.was_clicked(mode_tokens_eid(base)) {
        set_mode(wf, CostMeasureMode.Tokens);
    }

    // 2. Top step tactile button click
    if ui.was_clicked(most_expensive_btn_eid(base)) {
        let has_top = if wf.mode == CostMeasureMode.Tokens {
            summary_in.has_top_tok
        } else {
            summary_in.has_top_cost
        };
        if has_top {
            let tid = if wf.mode == CostMeasureMode.Tokens {
                summary_in.top_tok_id
            } else {
                summary_in.top_cost_id
            };
            jump_to_top_step(wf, tid);
            ui.set_focus(row_eid(base, tid), false);
            return;
        }
    }

    if wf.empty || summary_in.rows.len == 0 {
        wf.has_hovered = false;
        wf.hovered_id.resize(0);
        return;
    }

    let vis = collect_visible_indices(summary_in.rows);
    let hov_row, clicked_row_vis, clicked_chev_row, any_row_focus =
        scan_row_interactions(ui, base, summary_in.rows, vis);

    // 3. Hover tracking (for hover spotlight row dimming & +1.5px bar lift)
    if hov_row >= 0 {
        wf.has_hovered = true;
        wf.hovered_id = summary_in.rows[hov_row].id;
    } else {
        wf.has_hovered = false;
        wf.hovered_id.resize(0);
    }

    // 4. Separate chevron click from row click (zero double-triggering)
    if clicked_chev_row >= 0 {
        toggle_fold(wf, summary_in.rows[clicked_chev_row].id);
        return;
    }

    let tree_focused = ui.is_focused(base) || any_row_focus;
    let key_down = ui.key_pressed_named("Down") || ui.key_pressed_named("ArrowDown");
    let key_up = ui.key_pressed_named("Up") || ui.key_pressed_named("ArrowUp");
    let key_home = ui.key_pressed_named("Home");
    let key_end = ui.key_pressed_named("End");
    let key_right = ui.key_pressed_named("Right") || ui.key_pressed_named("ArrowRight");
    let key_left = ui.key_pressed_named("Left") || ui.key_pressed_named("ArrowLeft");
    let key_activate = ui.key_pressed_named("Return")
        || ui.key_pressed_named("Enter")
        || ui.key_pressed_named("Space")
        || ui.key_pressed_named(" ");
    let key_esc = ui.key_pressed_named("Escape");

    // 5. Escape closes any open detail drawer
    if key_esc && wf.has_open {
        wf.has_open = false;
        wf.open_id.resize(0);
        push_event(
            wf,
            CostWaterfallEvent.OpenChanged {
                has_open: false,
                open_id: [],
            },
        );
        return;
    }

    // 6. Keyboard tree navigation (exact Rust L1030-1084)
    if tree_focused && vis.len > 0 {
        let cur = if wf.focused_row < 0 { 0 } else { min(wf.focused_row, vis.len - 1) };
        if key_down {
            let nxt = min(cur + 1, vis.len - 1);
            wf.focused_row = nxt;
            ui.set_focus(row_eid(base, summary_in.rows[vis[nxt]].id), true);
            return;
        }
        if key_up {
            let prv = max(0, cur - 1);
            wf.focused_row = prv;
            ui.set_focus(row_eid(base, summary_in.rows[vis[prv]].id), true);
            return;
        }
        if key_home {
            wf.focused_row = 0;
            ui.set_focus(row_eid(base, summary_in.rows[vis[0]].id), true);
            return;
        }
        if key_end {
            let last = vis.len - 1;
            wf.focused_row = last;
            ui.set_focus(row_eid(base, summary_in.rows[vis[last]].id), true);
            return;
        }
        if key_right {
            let cur_row .= summary_in.rows[vis[cur]];
            if cur_row.has_children && cur_row.folded {
                toggle_fold(wf, cur_row.id);
            } else if cur_row.has_children && cur + 1 < vis.len {
                wf.focused_row = cur + 1;
                ui.set_focus(row_eid(base, summary_in.rows[vis[cur + 1]].id), true);
            }
            return;
        }
        if key_left {
            let cur_row .= summary_in.rows[vis[cur]];
            if cur_row.has_children && !cur_row.folded {
                toggle_fold(wf, cur_row.id);
            } else if cur_row.has_parent {
                let p_pos = find_vis_index_for_id(summary_in.rows, vis, cur_row.parent_id);
                if p_pos >= 0 {
                    wf.focused_row = p_pos;
                    ui.set_focus(row_eid(base, summary_in.rows[vis[p_pos]].id), true);
                }
            }
            return;
        }
        if key_activate {
            // Avoid double-toggling if dispatch already activated a focused row button
            let target_vi = if clicked_row_vis >= 0 { clicked_row_vis } else { cur };
            wf.focused_row = target_vi;
            toggle_open(wf, summary_in.rows[vis[target_vi]].id);
            return;
        }
    }

    // 7. Pointer click on row opens/closes its inspector drawer
    if clicked_row_vis >= 0 {
        wf.focused_row = clicked_row_vis;
        toggle_open(wf, summary_in.rows[vis[clicked_row_vis]].id);
    }
}

// --- Visual Primitives (Spinner, Rolling Number, Tactile Button, Icon Tile, Waterfall Track) ---

fn render_cost_running_spinner(
    ui: kui_ui::Ui&,
    elapsed_secs: f32,
    reduced: bool,
    color: kgpui::Hsla,
) -> kui_ui::El {
    let angle: f32 = if reduced {
        -((PI as f32) * 0.5)
    } else {
        frac_f32(elapsed_secs / 0.85) * TAU
    };
    let side: f32 = 12.5;
    let cx: f32 = side * 0.5;
    let cy: f32 = side * 0.5;
    let rad: f32 = (side - 2.0) * 0.5;
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    pb.add_circle(cx, cy, rad, 28);
    pb.stroke_into(dl, 1.65, color.opacity(0.22), true);
    pb.reset();
    let sweep: f32 = (TAU as f32) * 0.70;
    pb.add_arc(cx, cy, rad, angle, angle + sweep, 20);
    pb.stroke_into(dl, 1.65, color, true);
    kui_ui::canvas_el(ui, side, side, dl.vertices).flex_none()
}

fn build_rolling_number(
    ui: kui_ui::Ui&,
    eid: u64,
    value: f64,
    decimals: i64,
    prefix: const u8[:],
    suffix: const u8[:],
    size_px: f32,
    medium: bool,
    color: kgpui::Hsla,
) -> kui_ui::El {
    let safe_v: f64 = if is_finite(value) { value } else { 0.0 };
    let shown, dy = kui::pro_rolling_value(ui, eid, safe_v);
    let neg = shown < -0.0000001;
    let mag = abs(shown);
    var txt: u8[..48] = [];
    if neg { txt.push('-'); }
    if prefix.len > 0 { txt.append(prefix); }
    if decimals <= 0 {
        let iv = floor(mag + 0.5) as i64;
        format(txt, iv);
    } else if decimals == 1 {
        let tenths = floor(mag * 10.0 + 0.5) as i64;
        format(txt, tenths / 10, ".", tenths % 10);
    } else if decimals == 2 {
        let cents = floor(mag * 100.0 + 0.5) as i64;
        let whole = cents / 100;
        let rem = cents % 100;
        format(txt, whole, ".", if rem < 10 { "0" } else { "" }, rem);
    } else {
        let mills = floor(mag * 1000.0 + 0.5) as i64;
        let whole = mills / 1000;
        let rem = mills % 1000;
        format(
            txt,
            whole,
            ".",
            if rem < 100 { "0" } else { "" },
            if rem < 10 { "0" } else { "" },
            rem,
        );
    }
    if suffix.len > 0 { txt.append(suffix); }
    var el = kui_ui::text_el(ui, txt)
        .relative()
        .top(dy)
        .text_size(size_px)
        .text_color(color)
        .whitespace_nowrap();
    if medium { el = el.font_medium(); }
    el
}

fn build_tactile_button(
    ui: kui_ui::Ui&,
    eid: u64,
    aria: const u8[:],
    radius: f32,
    rest_bg: kgpui::Hsla,
    hover_bg: kgpui::Hsla,
    rest_border: kgpui::Hsla,
    hover_border: kgpui::Hsla,
    content: kui_ui::El,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "hov"), ui.is_hovered(eid));
    let prs = kui::pro_snappy(ui, eid_key(eid, "prs"), ui.control_pressed(eid));
    let bg_c = kui::pro_mix_color(rest_bg, hover_bg, hov);
    let bdr_c = kui::pro_mix_color(rest_border, hover_border, hov);
    let dy: f32 = if rm { 0.0 } else { 0.5 * prs };

    let inner = kui_ui::div(ui).relative().top(dy).min_w_0().flex_row().child(content);
    var box_el = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(aria)
        .tab_index(0)
        .min_w_0()
        .rounded(radius)
        .bg(bg_c)
        .cursor_pointer()
        .focus_ring(p.focus)
        .flex_row()
        .child(inner);
    if bdr_c.a > 0.001 {
        box_el = box_el.border_1().border_color(bdr_c);
    }
    box_el
}

fn build_step_icon_tile(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    row: const FlatCostRow&,
) -> kui_ui::El {
    if row.has_artwork && row.artwork_key.len > 0 {
        if contains_ci(row.artwork_key, "stripe") {
            let stripe_art = kui::pro_app_artwork("stripe");
            if stripe_art.len > 0 {
                return kui_ui::div(ui)
                    .size(20.0)
                    .mr(8.0)
                    .flex_none()
                    .rounded(6.0)
                    .overflow_hidden()
                    .child(kui_ui::svg_el(ui, stripe_art, 20.0, 24.0, p.ink));
            }
        }
        let art = kui::pro_app_artwork(row.artwork_key);
        let bm, has_bm = kui::infer_app_brand(row.artwork_key);
        if art.len > 0 || has_bm {
            let tile_bg = if p.dark { kui_ui::rgb(0x232327) } else { kui_ui::rgb(0xffffff) };
            let mark = if art.len > 0 {
                kui_ui::svg_el(ui, art, 12.0, 24.0, p.ink)
            } else {
                kui::brand_mark_el(ui, bm, 12.0, p.ink)
            };
            return kui_ui::div(ui)
                .size(20.0)
                .mr(8.0)
                .flex_none()
                .rounded(6.0)
                .bg(tile_bg)
                .border_1()
                .border_color(p.line)
                .flex_row()
                .items_center()
                .justify_center()
                .child(mark);
        }
    }

    var sq_bg = kui_ui::rgb(0xf5f0fc);
    var sq_bdr = p.purple.opacity(0.22);
    var ic = kui::ProIcon.Sparkles;
    var ic_col = p.purple;

    match row.kind {
        Tool => {
            sq_bg = if p.dark { kui_ui::rgb(0x1d2a30) } else { kui_ui::rgb(0xeef6fa) };
            sq_bdr = p.cyan.opacity(if p.dark { 0.24 } else { 0.22 });
            ic = infer_tool_pro_icon(row.name);
            ic_col = p.cyan;
        },
        Agent => {
            sq_bg = if p.dark { kui_ui::rgb(0x202630) } else { kui_ui::rgb(0xeef4fb) };
            sq_bdr = p.blue.opacity(0.22);
            ic = kui::ProIcon.Sparkles;
            ic_col = p.blue;
        },
        Llm => {
            sq_bg = if p.dark { kui_ui::rgb(0x262030) } else { kui_ui::rgb(0xf5f0fc) };
            sq_bdr = p.purple.opacity(0.22);
            ic = kui::ProIcon.Sparkles;
            ic_col = p.purple;
        },
    }

    kui_ui::div(ui)
        .size(20.0)
        .mr(8.0)
        .flex_none()
        .rounded(6.0)
        .bg(sq_bg)
        .border_1()
        .border_color(sq_bdr)
        .flex_row()
        .items_center()
        .justify_center()
        .child(kui::pro_icon(ui, ic, 11.5, ic_col))
}

fn build_indent_guides(ui: kui_ui::Ui&, depth: i64, p: kui::ProPalette) -> kui_ui::El {
    var guides = kui_ui::div(ui).h_full().flex_none().flex_row().items_stretch();
    var d: i64 = 0;
    while d < depth {
        guides = guides.child(
            kui_ui::div(ui)
                .w(14.0)
                .h_full()
                .flex_none()
                .flex_row()
                .justify_center()
                .child(kui_ui::div(ui).w(1.0).h_full().bg(p.line)),
        );
        d += 1;
    }
    guides
}

fn build_credit_hatch_canvas(
    ui: kui_ui::Ui&,
    bw: f32,
    bar_h: f32,
    hatch_col: kgpui::Hsla,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    var x_str: f32 = 3.0;
    while x_str < bw - 2.0 {
        pb.reset();
        pb.move_to(kui_ui::point(x_str, bar_h - 1.0));
        pb.line_to(kui_ui::point(min(x_str + 5.0, bw - 1.0), 1.0));
        pb.stroke_into(dl, 1.2, hatch_col, false);
        x_str += 6.0;
    }
    kui_ui::canvas_el(ui, bw, bar_h, dl.vertices).absolute().top(0.0).left(0.0)
}

fn build_waterfall_track(
    ui: kui_ui::Ui&,
    track_w: f32,
    is_stack: bool,
    s_ratio: f32,
    d_ratio: f32,
    out_ratio: f32,
    hov_amt: f32,
    row_dim: f32,
    is_credit: bool,
    is_running: bool,
    reduced: bool,
    sweep_phase: f32,
    glow_alpha: f32,
    bar_bg: kgpui::Hsla,
    bar_out: kgpui::Hsla,
    bar_edge: kgpui::Hsla,
    bar_border: kgpui::Hsla,
    mark_c: kgpui::Hsla,
    card_bg: kgpui::Hsla,
) -> kui_ui::El {
    let th: f32 = if is_stack { 12.0 } else { 32.0 };
    if track_w <= 2.0 {
        return kui_ui::div(ui).w_full().h(th);
    }

    let base_bar_h: f32 = if is_stack { 10.0 } else { 14.0 };
    let bar_h: f32 = base_bar_h + 1.5 * hov_amt;
    let bx = kui_ui::clampf(s_ratio * track_w, 0.0, max(0.0, track_w - 2.0));
    let bw = min(max(d_ratio * track_w, 2.5), max(0.0, track_w - bx));
    let by = (th - bar_h) * 0.5;
    let rad: f32 = 3.5;

    var bar_el = kui_ui::div(ui)
        .absolute()
        .left(bx)
        .top(by)
        .w(bw)
        .h(bar_h)
        .rounded(rad)
        .bg(bar_bg.opacity(row_dim))
        .border_1()
        .border_color(bar_border.opacity(row_dim))
        .overflow_hidden();

    if is_credit {
        bar_el = bar_el.child(build_credit_hatch_canvas(ui, bw, bar_h, bar_edge.opacity(row_dim)));
    } else if out_ratio > 0.02 && bw > 5.0 {
        let ow = kui_ui::clampf(bw * out_ratio, 1.5, bw);
        let oh = max(1.0, bar_h - 2.0);
        bar_el = bar_el.child(
            kui_ui::div(ui)
                .absolute()
                .right(0.0)
                .top(1.0)
                .w(ow)
                .h(oh)
                .rounded(2.5)
                .bg(bar_out.opacity(row_dim)),
        );
    }

    if is_running && !reduced {
        let sweep_w = kui_ui::clampf(bw * 0.45, 12.0, 56.0);
        let sx = -sweep_w + sweep_phase * (bw + sweep_w * 2.0);
        let s_left = max(0.0, sx);
        let s_right = min(bw, sx + sweep_w);
        if s_right > s_left + 1.0 {
            bar_el = bar_el.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(s_left)
                    .top(1.0)
                    .w(s_right - s_left)
                    .h(max(1.0, bar_h - 2.0))
                    .bg(card_bg.opacity(0.45)),
            );
        }
        let tip_w = min(18.0, bw);
        bar_el = bar_el.child(
            kui_ui::div(ui)
                .absolute()
                .right(0.0)
                .top(0.0)
                .w(tip_w)
                .h(bar_h)
                .rounded(rad)
                .bg_gradient(
                    bar_edge.opacity(0.0),
                    mark_c.opacity(0.55 * glow_alpha),
                    0.0,
                ),
        );
    }

    kui_ui::div(ui)
        .w_full()
        .h(th)
        .relative()
        .overflow_hidden()
        .child(bar_el)
}

// --- Detail Drawer (`pro_fold` + `pro_popover_presence`, Rust L2343-2470) ---

fn build_detail_drawer(
    ui: kui_ui::Ui&,
    base: u64,
    row: const FlatCostRow&,
    is_open: bool,
    is_stack: bool,
    depth: i64,
    pad_l: f32,
    pad_r: f32,
    card_bg: kgpui::Hsla,
    detail_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    let has_in = row.has_input && row.input.len > 0;
    let has_out = row.has_output && row.output.len > 0;
    let has_err = row.has_error && row.error.len > 0;
    let detail_open = is_open && (has_in || has_out || has_err);

    let fold_amt = kui::pro_phase(ui, detail_fold_phase_eid(base, row.id), detail_open, 0.24, 0.24);
    let pop_amt = kui::pro_phase(ui, detail_pop_eid(base, row.id), detail_open, 0.20, 0.15);
    if !detail_open && fold_amt <= 0.002 {
        return kui_ui::div(ui);
    }

    let in_title = match row.kind {
        Llm => kui::tr(ui, "PROMPT", "提示词"),
        Tool => kui::tr(ui, "INPUT", "输入参数"),
        Agent => kui::tr(ui, "TASK", "子任务"),
    };
    let out_title = match row.kind {
        Llm => kui::tr(ui, "RESPONSE", "模型回复"),
        Tool => kui::tr(ui, "OUTPUT", "返回结果"),
        Agent => kui::tr(ui, "RESULT", "汇总结果"),
    };
    let is_tool = row.kind == CostStepKind.Tool;
    let is_running = row.status == CostStepStatus.Running;
    let body_sz: f32 = if is_tool { 11.5 } else { 12.0 };
    let indent_px: f32 = pad_l + depth * 14.0 + (if is_stack { 8.0 } else { 44.0 });

    var inner_card = kui_ui::div(ui).w_full().min_w_0().flex_col().gap(8.0);

    if has_in || has_out {
        var io_grid = if is_stack {
            kui_ui::div(ui).w_full().min_w_0().flex_col().gap(8.0)
        } else {
            kui_ui::div(ui).w_full().min_w_0().flex_row().gap(8.0)
        };
        if has_in {
            var in_box = kui_ui::div(ui)
                .min_w_0()
                .p(9.0)
                .rounded(8.0)
                .bg(card_bg)
                .border_1()
                .border_color(p.line)
                .flex_col()
                .gap(4.0)
                .child(
                    kui_ui::text_el(ui, in_title)
                        .text_size(10.5)
                        .font_medium()
                        .text_color(p.muted),
                )
                .child(
                    kui_ui::text_el(ui, row.input)
                        .text_size(body_sz)
                        .line_height(17.5)
                        .text_color(p.ink),
                );
            if is_stack {
                in_box = in_box.w_full();
            } else {
                in_box = in_box.flex_1();
            }
            io_grid = io_grid.child(in_box);
        }
        if has_out {
            var out_box = kui_ui::div(ui)
                .min_w_0()
                .p(9.0)
                .rounded(8.0)
                .bg(card_bg)
                .border_1()
                .border_color(p.line)
                .flex_col()
                .gap(4.0)
                .child(
                    kui_ui::text_el(ui, out_title)
                        .text_size(10.5)
                        .font_medium()
                        .text_color(p.muted),
                )
                .child(
                    kui_ui::text_el(ui, row.output)
                        .text_size(body_sz)
                        .line_height(17.5)
                        .text_color(if is_running { p.muted } else { p.ink }),
                );
            if is_stack {
                out_box = out_box.w_full();
            } else {
                out_box = out_box.flex_1();
            }
            io_grid = io_grid.child(out_box);
        }
        inner_card = inner_card.child(io_grid);
    }

    if has_err {
        inner_card = inner_card.child(
            kui_ui::div(ui)
                .w_full()
                .min_w_0()
                .p(9.0)
                .rounded(8.0)
                .bg(p.red_soft)
                .flex_row()
                .items_start()
                .gap(8.0)
                .child(kui::pro_icon(ui, kui::ProIcon.AlertTriangle, 14.0, p.red_ink).flex_none())
                .child(
                    kui_ui::text_el(ui, row.error)
                        .flex_1()
                        .min_w_0()
                        .text_size(12.0)
                        .line_height(17.5)
                        .text_color(p.red_ink),
                ),
        );
    }

    let pop_el = kui_ui::div(ui)
        .relative()
        .top(5.0 * (1.0 - pop_amt))
        .opacity(pop_amt)
        .w_full()
        .min_w_0()
        .child(inner_card);

    let drawer_wrap = kui_ui::div(ui)
        .w_full()
        .min_w_0()
        .pl(indent_px)
        .pr(pad_r)
        .pt(4.0)
        .pb(10.0)
        .bg(detail_bg)
        .child(pop_el);

    kui::pro_fold(ui, detail_fold_eid(base, row.id), fold_amt, 96.0, drawer_wrap)
}

// --- Row Builder & Recursive Branch Subtree Packer ---

struct RowRenderCtx {
    base: u64 = 0,
    cur_mode: CostMeasureMode = CostMeasureMode.Cost,
    has_top_flag: bool = false,
    top_flag_id: u8[..48] = [],
    has_open: bool = false,
    open_id: u8[..48] = [],
    has_hovered: bool = false,
    hovered_id: u8[..48] = [],
    focused_row: i64 = 0,
    axis_max: f64 = 0.20,
    any_hov: f32 = 0.0,
    elapsed: f32 = 0.0,
    sweep_phase: f32 = 0.0,
    glow_alpha: f32 = 0.75,
    reduced: bool = false,
    is_stack: bool = false,
    hide_in_out: bool = false,
    pad_l: f32 = 10.0,
    pad_r: f32 = 16.0,
    col_gap: f32 = 12.0,
    name_w: f32 = 264.0,
    num_w: f32 = 46.0,
    cost_w: f32 = 58.0,
    time_w: f32 = 48.0,
    track_w: f32 = 240.0,
    card_bg: kgpui::Hsla = kgpui::transparent_black(),
}

fn build_row_item(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    ctx: const RowRenderCtx&,
    row: const FlatCostRow&,
    my_vis: i64,
) -> kui_ui::El {
    let is_open = ctx.has_open && bytes_eq(ctx.open_id, row.id);
    let is_hov = ctx.has_hovered && bytes_eq(ctx.hovered_id, row.id);
    let is_top = ctx.has_top_flag && bytes_eq(ctx.top_flag_id, row.id);

    let hov_amt = kui::pro_spring_f32(
        ui,
        row_hov_eid(ctx.base, row.id),
        if is_hov || is_open { 1.0 } else { 0.0 },
        0.20,
        ctx.reduced,
    );
    let row_dim: f32 = 1.0 - 0.28 * ctx.any_hov * (1.0 - hov_amt);

    // Resolve bar palette by kind & error status (exact Rust L1778-1818)
    var bar_bg = p.purple.opacity(if p.dark { 0.16 } else { 0.10 });
    var bar_out = p.purple.opacity(if p.dark { 0.24 } else { 0.20 });
    var bar_edge = p.purple.opacity(if p.dark { 0.38 } else { 0.30 });
    var mark_c = p.purple.opacity(0.76);

    if row.status == CostStepStatus.Failed {
        bar_bg = p.red.opacity(if p.dark { 0.17 } else { 0.10 });
        bar_out = p.red.opacity(if p.dark { 0.22 } else { 0.16 });
        bar_edge = p.red.opacity(if p.dark { 0.42 } else { 0.34 });
        mark_c = p.red.opacity(0.72);
    } else {
        match row.kind {
            Llm => {},
            Tool => {
                bar_bg = p.cyan.opacity(if p.dark { 0.14 } else { 0.09 });
                bar_out = p.cyan.opacity(if p.dark { 0.22 } else { 0.17 });
                bar_edge = p.cyan.opacity(if p.dark { 0.34 } else { 0.28 });
                mark_c = p.cyan.opacity(0.68);
            },
            Agent => {
                bar_bg = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.07) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.045) };
                bar_out = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.09) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.065) };
                bar_edge = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.15) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.11) };
                mark_c = p.muted;
            },
        }
    }

    let raw_start: f32 = match ctx.cur_mode {
        Cost => (row.cost_start / ctx.axis_max) as f32,
        Tokens => (row.tok_start / ctx.axis_max) as f32,
    };
    let raw_delta: f32 = match ctx.cur_mode {
        Cost => (row.cost_delta / ctx.axis_max) as f32,
        Tokens => (row.tok_delta / ctx.axis_max) as f32,
    };
    let tot_tok = row.tokens_in + row.tokens_out;
    let raw_out_split: f32 = if tot_tok > 0 {
        kui_ui::clamp01((row.tokens_out as f32) / tot_tok)
    } else {
        0.0
    };

    let s_ratio = kui_ui::clampf(
        kui::pro_spring_f32(
            ui,
            bar_start_eid(ctx.base, row.id),
            kui_ui::clampf(raw_start, 0.0, 0.99),
            0.34,
            ctx.reduced,
        ),
        0.0,
        0.99,
    );
    let d_ratio = kui_ui::clamp01(
        kui::pro_spring_f32(
            ui,
            bar_delta_eid(ctx.base, row.id),
            kui_ui::clampf(raw_delta, 0.0, max(0.0, 1.0 - s_ratio)),
            0.34,
            ctx.reduced,
        ),
    );
    let out_ratio = kui_ui::clamp01(
        kui::pro_spring_f32(
            ui,
            bar_out_eid(ctx.base, row.id),
            raw_out_split,
            0.30,
            ctx.reduced,
        ),
    );

    let is_running = row.status == CostStepStatus.Running;
    let is_credit = row.is_credit && ctx.cur_mode == CostMeasureMode.Cost;
    let bar_border = kui::pro_mix_color(bar_edge, mark_c, hov_amt);

    let waterfall_track = build_waterfall_track(
        ui,
        ctx.track_w,
        ctx.is_stack,
        s_ratio,
        d_ratio,
        out_ratio,
        hov_amt,
        row_dim,
        is_credit,
        is_running,
        ctx.reduced,
        ctx.sweep_phase,
        ctx.glow_alpha,
        bar_bg,
        bar_out,
        bar_edge,
        bar_border,
        mark_c,
        ctx.card_bg,
    );

    let max_depth: i64 = if ctx.is_stack { 4 } else { 6 };
    let depth = min(row.level, max_depth);
    let guides = build_indent_guides(ui, depth, p);

    let chev_el = if row.has_children {
        let chev_aria = if row.folded {
            kui::tr(ui, "Expand sub-agent", "展开子智能体")
        } else {
            kui::tr(ui, "Collapse sub-agent", "折叠子智能体")
        };
        kui_ui::div(ui)
            .id_u64(chev_eid(ctx.base, row.id))
            .role(kgpui::Role.Button)
            .aria_label(chev_aria)
            .expanded(!row.folded)
            .tab_index(0)
            .w(16.0)
            .h(20.0)
            .mr(4.0)
            .flex_none()
            .rounded(4.0)
            .hover_bg(p.chip)
            .focus_ring(p.focus)
            .cursor_pointer()
            .flex_row()
            .items_center()
            .justify_center()
            .child(kui::pro_icon(
                ui,
                if row.folded { kui::ProIcon.ChevronRight } else { kui::ProIcon.ChevronDown },
                12.0,
                p.muted,
            ))
    } else {
        kui_ui::div(ui).w(16.0).mr(4.0).flex_none()
    };

    let icon_tile = build_step_icon_tile(ui, p, row);

    let primary_metric_buf =
        if (ctx.is_stack || ctx.hide_in_out) && ctx.cur_mode == CostMeasureMode.Tokens {
            format_tokens(row.tokens_in + row.tokens_out)
        } else {
            format_usd(row.cost)
        };
    let dur_buf = format_duration_ms(row.duration_ms);
    let dur_col = if row.status == CostStepStatus.Failed { p.red_ink } else { p.text };

    let max_title_w = max(116.0, ctx.name_w - depth * 14.0 - 56.0);
    var label_box = el_items_baseline(
        kui_ui::div(ui)
            .flex_1()
            .min_w_0()
            .flex_row()
            .gap(6.0)
            .overflow_hidden(),
    );
    var title_txt = kui_ui::text_el(ui, row.name)
        .text_size(13.0)
        .font_medium()
        .text_color(if row.has_children { p.strong } else { p.ink })
        .truncate();
    if ctx.is_stack {
        title_txt = title_txt.flex_1().min_w_0();
    } else {
        title_txt = title_txt.flex_shrink_0().max_w(max_title_w);
    }
    label_box = label_box.child(title_txt);
    if !ctx.is_stack && row.has_sub_label && row.sub_label.len > 0 {
        label_box = label_box.child(
            kui_ui::text_el(ui, row.sub_label)
                .flex_1()
                .min_w_0()
                .text_size(12.0)
                .text_color(p.muted)
                .truncate(),
        );
    }

    var name_cell = if ctx.is_stack {
        kui_ui::div(ui).w_full().min_w_0().h(28.0).flex_none().flex_row().items_center()
    } else {
        kui_ui::div(ui).w(ctx.name_w).min_w_0().h(32.0).flex_none().flex_row().items_center()
    };
    name_cell = name_cell.child(guides).child(chev_el).child(icon_tile).child(label_box);

    if row.has_children && row.folded {
        var cnt_buf: u8[..16] = [];
        format(cnt_buf, "+", row.child_count);
        name_cell = name_cell.child(
            kui_ui::div(ui)
                .ml(6.0)
                .h(18.0)
                .px_pad(5.0)
                .flex_none()
                .rounded(4.0)
                .bg(p.chip)
                .flex_row()
                .items_center()
                .child(
                    kui_ui::text_el(ui, cnt_buf)
                        .text_size(11.0)
                        .font_medium()
                        .text_color(p.text)
                        .whitespace_nowrap(),
                ),
        );
    }
    if is_top {
        name_cell = name_cell.child(
            kui_ui::div(ui)
                .ml(6.0)
                .h(16.0)
                .px_pad(5.0)
                .flex_none()
                .rounded(4.0)
                .bg(p.amber_soft)
                .flex_row()
                .items_center()
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "TOP", "最高"))
                        .text_size(10.5)
                        .font_medium()
                        .text_color(p.amber_ink)
                        .whitespace_nowrap(),
                ),
        );
    }
    if is_running {
        name_cell = name_cell.child(
            kui_ui::div(ui)
                .ml(5.0)
                .flex_none()
                .flex_row()
                .items_center()
                .child(render_cost_running_spinner(ui, ctx.elapsed, ctx.reduced, p.blue)),
        );
    }
    if row.status == CostStepStatus.Failed {
        name_cell = name_cell.child(
            kui_ui::div(ui)
                .ml(4.0)
                .flex_none()
                .flex_row()
                .items_center()
                .child(kui::pro_icon(ui, kui::ProIcon.AlertTriangle, 13.0, p.red_ink)),
        );
    }
    if ctx.is_stack {
        name_cell = name_cell
            .child(
                kui_ui::div(ui)
                    .ml(8.0)
                    .w(ctx.cost_w)
                    .flex_none()
                    .flex_row()
                    .justify_end()
                    .child(
                        kui_ui::text_el(ui, primary_metric_buf)
                            .text_size(11.5)
                            .font_mono()
                            .text_color(p.ink)
                            .whitespace_nowrap(),
                    ),
            )
            .child(
                kui_ui::div(ui)
                    .ml(8.0)
                    .w(ctx.time_w)
                    .flex_none()
                    .flex_row()
                    .justify_end()
                    .child(
                        kui_ui::text_el(ui, dur_buf)
                            .text_size(11.5)
                            .font_mono()
                            .text_color(dur_col)
                            .whitespace_nowrap(),
                    ),
            );
    }

    let open_row_bg = kui::pro_mix_color(ctx.card_bg, p.ink, if p.dark { 0.04 } else { 0.03 });
    let cost_aria = format_usd(row.cost);
    let status_aria: const u8[:] = match row.status {
        Running => "running",
        Done => "done",
        Failed => "failed",
    };
    var aria_buf: u8[..192] = [];
    format(aria_buf, row.name, ", ", cost_aria, ", ", dur_buf, ", ", tot_tok, " tokens, ", status_aria);

    let tab_i: i32 = if my_vis >= 0 && my_vis == ctx.focused_row { 0 } else { -1 };
    var row_btn = kui_ui::div(ui)
        .id_u64(row_eid(ctx.base, row.id))
        .role(kgpui::Role.ListBoxOption)
        .aria_label(aria_buf)
        .expanded(is_open)
        .tab_index(tab_i)
        .w_full()
        .min_w_0()
        .pl(ctx.pad_l)
        .pr(ctx.pad_r)
        .hover_bg(p.hover)
        .focus_ring(p.focus)
        .cursor_pointer();
    if is_open {
        row_btn = row_btn.bg(open_row_bg);
    }

    if !ctx.is_stack {
        row_btn = row_btn
            .h(32.0)
            .flex_row()
            .items_center()
            .gap(ctx.col_gap)
            .child(name_cell)
            .child(kui_ui::div(ui).flex_1().min_w_0().child(waterfall_track));

        if !ctx.hide_in_out {
            let in_buf = format_tokens(row.tokens_in);
            let out_buf = format_tokens(row.tokens_out);
            row_btn = row_btn
                .child(
                    kui_ui::div(ui)
                        .w(ctx.num_w)
                        .flex_none()
                        .flex_row()
                        .justify_end()
                        .child(
                            kui_ui::text_el(ui, in_buf)
                                .text_size(11.5)
                                .font_mono()
                                .text_color(p.text)
                                .whitespace_nowrap(),
                        ),
                )
                .child(
                    kui_ui::div(ui)
                        .w(ctx.num_w)
                        .flex_none()
                        .flex_row()
                        .justify_end()
                        .child(
                            kui_ui::text_el(ui, out_buf)
                                .text_size(11.5)
                                .font_mono()
                                .text_color(p.text)
                                .whitespace_nowrap(),
                        ),
                );
        }

        var metric_txt = kui_ui::text_el(ui, primary_metric_buf)
            .text_size(11.5)
            .font_mono()
            .text_color(p.ink)
            .whitespace_nowrap();
        if row.has_children {
            metric_txt = metric_txt.font_medium();
        }
        row_btn = row_btn
            .child(
                kui_ui::div(ui)
                    .w(ctx.cost_w)
                    .flex_none()
                    .flex_row()
                    .justify_end()
                    .child(metric_txt),
            )
            .child(
                kui_ui::div(ui)
                    .w(ctx.time_w)
                    .flex_none()
                    .flex_row()
                    .justify_end()
                    .child(
                        kui_ui::text_el(ui, dur_buf)
                            .text_size(11.5)
                            .font_mono()
                            .text_color(dur_col)
                            .whitespace_nowrap(),
                    ),
            );
    } else {
        row_btn = row_btn
            .py_pad(4.0)
            .flex_col()
            .gap(2.0)
            .child(name_cell)
            .child(waterfall_track);
    }

    let detail_el = build_detail_drawer(
        ui,
        ctx.base,
        row,
        is_open,
        ctx.is_stack,
        depth,
        ctx.pad_l,
        ctx.pad_r,
        ctx.card_bg,
        open_row_bg,
        p,
    );

    kui_ui::div(ui)
        .w_full()
        .min_w_0()
        .flex_col()
        .child(row_btn)
        .child(detail_el)
}

fn count_subtree_rows(rows: const FlatCostRow[:], start_idx: i64, min_level: i64) -> i64 {
    var cnt: i64 = 0;
    var idx = start_idx;
    while idx < rows.len && rows[idx].level >= min_level {
        cnt += 1;
        idx += 1;
    }
    cnt
}

recursive fn build_branch_subtree(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    ctx: const RowRenderCtx&,
    rows: const FlatCostRow[:],
    vis_indices: const i64[:],
    cursor: i64&,
    min_level: i64,
    emit_nodes: bool,
) -> kui_ui::El {
    var col = kui_ui::div(ui).w_full().min_w_0().flex_col();
    while cursor < rows.len && rows[cursor].level >= min_level {
        let idx = cursor;
        cursor += 1;
        let row .= rows[idx];

        let has_nested = row.has_children && cursor < rows.len && rows[cursor].level > row.level;
        if emit_nodes {
            let row_el = build_row_item(ui, p, ctx, row, vis_indices[idx]);
            if has_nested {
                let is_expanded = !row.folded;
                let fold_amt = kui::pro_phase(
                    ui,
                    branch_fold_phase_eid(ctx.base, row.id),
                    is_expanded,
                    0.24,
                    0.24,
                );
                let show_kids = is_expanded || fold_amt > 0.002;
                let sub_count = count_subtree_rows(rows, cursor, row.level + 1);
                let est_h = max(32.0, (sub_count as f32) * (if ctx.is_stack { 48.0 } else { 32.0 }));
                let kids_col = build_branch_subtree(
                    ui,
                    p,
                    ctx,
                    rows,
                    vis_indices,
                    cursor,
                    row.level + 1,
                    show_kids,
                );
                var group = kui_ui::div(ui).w_full().min_w_0().flex_col().child(row_el);
                if show_kids {
                    group = group.child(kui::pro_fold(
                        ui,
                        branch_fold_eid(ctx.base, row.id),
                        fold_amt,
                        est_h,
                        kids_col,
                    ));
                }
                col = col.child(group);
            } else {
                col = col.child(row_el);
            }
        } else {
            // Advance cursor over hidden subtree without creating UI nodes
            if has_nested {
                let _ = build_branch_subtree(
                    ui,
                    p,
                    ctx,
                    rows,
                    vis_indices,
                    cursor,
                    row.level + 1,
                    false,
                );
            }
        }
    }
    col
}

// --- Section Builders (Loading, Header, Stats Strip, Tick Overlay, Column Header, Empty) ---

fn build_loading_card(
    ui: kui_ui::Ui&,
    base: u64,
    title_str: const u8[:],
    card_bg: kgpui::Hsla,
    width_px: f32,
    elapsed: f32,
    p: kui::ProPalette,
) -> kui_ui::El {
    let phase = frac_f32(elapsed / 1.4);
    let max_bar_w = max(120.0, width_px - 34.0);
    let hdr_l = min(180.0, max(72.0, width_px * 0.42));
    let hdr_r = min(120.0, max(64.0, width_px * 0.28));

    var skel_rows = kui_ui::div(ui).w_full().p(16.0).flex_col().gap(10.0);
    var idx: i64 = 0;
    while idx < 5 {
        let bw = min(max_bar_w, 320.0 + (idx % 3) * 60.0);
        skel_rows = skel_rows.child(kui::pro_skeleton_bar_shimmer(
            ui,
            bw,
            22.0,
            5.0,
            phase + idx * 0.08,
        ));
        idx += 1;
    }

    var card = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(title_str)
        .w_full()
        .min_w_0()
        .rounded(12.0)
        .bg(card_bg)
        .border_1()
        .border_color(p.line)
        .overflow_hidden()
        .flex_col()
        .child(
            kui_ui::div(ui)
                .w_full()
                .px_pad(16.0)
                .py_pad(10.0)
                .border_b_1()
                .border_color(p.line)
                .flex_row()
                .items_center()
                .justify_between()
                .gap(8.0)
                .child(kui::pro_skeleton_bar_shimmer(ui, hdr_l, 16.0, 5.0, phase))
                .child(kui::pro_skeleton_bar_shimmer(ui, hdr_r, 24.0, 6.0, phase + 0.15)),
        )
        .child(skel_rows);
    if !p.dark { card = card.shadow(cw_shadow_xs()); }
    card
}

fn build_mode_switch(
    ui: kui_ui::Ui&,
    base: u64,
    cur_mode: CostMeasureMode,
    card_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    let sw_eid = mode_switch_eid(base);
    let cost_eid = mode_cost_eid(base);
    let tok_eid = mode_tokens_eid(base);
    let active_eid = if cur_mode == CostMeasureMode.Tokens { tok_eid } else { cost_eid };
    let is_cost = cur_mode == CostMeasureMode.Cost;

    kui_ui::div(ui)
        .id_u64(sw_eid)
        .role(kgpui::Role.Group)
        .aria_label(kui::tr(ui, "Measure by", "统计维度"))
        .relative()
        .flex_none()
        .p(2.0)
        .rounded(7.0)
        .bg(p.chip)
        .flex_row()
        .items_center()
        .child(kui::pro_pill_indicator(ui, sw_eid, active_eid, 5.0, card_bg, p.line, true))
        .child(
            kui_ui::div(ui)
                .id_u64(cost_eid)
                .role(kgpui::Role.Button)
                .aria_label(mode_label(ui, CostMeasureMode.Cost))
                .checked(is_cost)
                .tab_index(0)
                .relative()
                .h(24.0)
                .px_pad(10.0)
                .rounded(5.0)
                .cursor_pointer()
                .focus_ring(p.focus)
                .flex_row()
                .items_center()
                .justify_center()
                .child(
                    kui_ui::text_el(ui, mode_label(ui, CostMeasureMode.Cost))
                        .text_size(12.0)
                        .font_medium()
                        .text_color(if is_cost { p.ink } else { p.text })
                        .whitespace_nowrap(),
                ),
        )
        .child(
            kui_ui::div(ui)
                .id_u64(tok_eid)
                .role(kgpui::Role.Button)
                .aria_label(mode_label(ui, CostMeasureMode.Tokens))
                .checked(!is_cost)
                .tab_index(0)
                .relative()
                .h(24.0)
                .px_pad(10.0)
                .rounded(5.0)
                .cursor_pointer()
                .focus_ring(p.focus)
                .flex_row()
                .items_center()
                .justify_center()
                .child(
                    kui_ui::text_el(ui, mode_label(ui, CostMeasureMode.Tokens))
                        .text_size(12.0)
                        .font_medium()
                        .text_color(if !is_cost { p.ink } else { p.text })
                        .whitespace_nowrap(),
                ),
        )
}

fn build_header(
    ui: kui_ui::Ui&,
    base: u64,
    title_str: const u8[:],
    has_task: bool,
    task_str: const u8[:],
    cur_mode: CostMeasureMode,
    run_status: CostStepStatus,
    is_stack: bool,
    card_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    let switch_el = build_mode_switch(ui, base, cur_mode, card_bg, p);

    var pill_bg = p.accent_soft;
    var pill_fg = p.blue;
    var pill_lbl: const u8[:] = kui::tr(ui, "Live", "实时");
    var pill_dot = false;
    match run_status {
        Running => {
            pill_bg = p.accent_soft;
            pill_fg = p.blue;
            pill_lbl = kui::tr(ui, "Live", "实时");
            pill_dot = true;
        },
        Done => {
            pill_bg = p.green_soft;
            pill_fg = p.green_ink;
            pill_lbl = kui::tr(ui, "Done", "完成");
            pill_dot = false;
        },
        Failed => {
            pill_bg = p.red_soft;
            pill_fg = p.red_ink;
            pill_lbl = kui::tr(ui, "Failed", "失败");
            pill_dot = false;
        },
    }

    var status_pill = kui_ui::div(ui)
        .id_u64(status_pill_eid(base))
        .role(kgpui::Role.Status)
        .aria_label(pill_lbl)
        .h(20.0)
        .px_pad(7.0)
        .flex_none()
        .rounded(5.0)
        .bg(pill_bg)
        .flex_row()
        .items_center()
        .gap(5.0);
    if pill_dot {
        status_pill = status_pill.child(kui_ui::div(ui).size(6.0).rounded_full().bg(pill_fg));
    }
    if run_status == CostStepStatus.Done {
        status_pill = status_pill.child(kui::pro_check_draw(
            ui,
            done_chk_eid(base),
            true,
            12.0,
            false,
            pill_fg,
        ));
    }
    status_pill = status_pill.child(kui::pro_swap_label(
        ui,
        status_lbl_eid(base),
        pill_lbl,
        12.0,
        pill_fg,
        true,
    ));

    var left_grp = kui_ui::div(ui)
        .flex_1()
        .min_w_0()
        .flex_row()
        .items_center()
        .gap(8.0)
        .child(kui_ui::svg_el(ui, SPARK_SVG, 14.0, 14.0, p.blue))
        .child(
            kui_ui::text_el(ui, title_str)
                .text_size(13.0)
                .font_medium()
                .text_color(p.strong)
                .when(is_stack) { it.min_w_0().truncate() }
                .when(!is_stack) { it.whitespace_nowrap() },
        );
    if !is_stack && has_task && task_str.len > 0 {
        left_grp = left_grp.child(
            kui_ui::text_el(ui, task_str)
                .flex_1()
                .min_w_0()
                .text_size(13.0)
                .text_color(p.muted)
                .truncate(),
        );
    }

    let right_grp = kui_ui::div(ui)
        .flex_none()
        .flex_row()
        .items_center()
        .gap(8.0)
        .child(switch_el)
        .child(status_pill);

    let top_row = kui_ui::div(ui)
        .w_full()
        .min_w_0()
        .flex_row()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(left_grp)
        .child(right_grp);

    var head = kui_ui::div(ui)
        .w_full()
        .min_w_0()
        .px_pad(if is_stack { 12.0 } else { 16.0 })
        .py_pad(10.0)
        .border_b_1()
        .border_color(p.line)
        .flex_col()
        .gap(6.0)
        .child(top_row);
    if is_stack && has_task && task_str.len > 0 {
        head = head.child(
            kui_ui::text_el(ui, task_str)
                .w_full()
                .min_w_0()
                .text_size(12.5)
                .text_color(p.muted)
                .truncate(),
        );
    }
    head
}

fn build_stats_strip(
    ui: kui_ui::Ui&,
    base: u64,
    summary: const WaterfallSummary&,
    cur_mode: CostMeasureMode,
    is_stack: bool,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let total_tokens = summary.total_in + summary.total_out;

    let cost_stat_val = if summary.total_cost <= 0.0000001 {
        kui_ui::text_el(ui, "$0")
            .text_size(15.0)
            .font_medium()
            .text_color(p.ink)
            .whitespace_nowrap()
    } else {
        build_rolling_number(
            ui,
            roll_cost_eid(base),
            summary.total_cost,
            if summary.total_cost < 1.0 { 3 } else { 2 },
            "$",
            "",
            15.0,
            true,
            p.ink,
        )
    };

    let tok_stat_val = if total_tokens == 0 {
        kui_ui::text_el(ui, "0")
            .text_size(15.0)
            .font_medium()
            .text_color(p.ink)
            .whitespace_nowrap()
    } else if total_tokens < 1000 {
        build_rolling_number(
            ui,
            roll_tokens_eid(base),
            total_tokens,
            0,
            "",
            "",
            15.0,
            true,
            p.ink,
        )
    } else {
        build_rolling_number(
            ui,
            roll_tokens_eid(base),
            total_tokens / 1000.0,
            1,
            "",
            "k",
            15.0,
            true,
            p.ink,
        )
    };

    let has_top = if cur_mode == CostMeasureMode.Tokens {
        summary.has_top_tok
    } else {
        summary.has_top_cost
    };
    let top_stat_content = if has_top {
        let tname: const u8[:] = if cur_mode == CostMeasureMode.Tokens {
            summary.top_tok_name
        } else {
            summary.top_cost_name
        };
        let tval_buf = if cur_mode == CostMeasureMode.Tokens {
            format_tokens(summary.top_tok_val)
        } else {
            format_usd(summary.top_cost_val)
        };
        var aria_buf: u8[..128] = [];
        format(aria_buf, tname, " (", tval_buf, ")");
        let inner = el_items_baseline(
            kui_ui::div(ui)
                .px_pad(6.0)
                .py_pad(1.0)
                .min_w_0()
                .flex_row()
                .gap(8.0),
        )
            .child(
                kui_ui::text_el(ui, tname)
                    .min_w_0()
                    .text_size(15.0)
                    .font_medium()
                    .text_color(p.ink)
                    .truncate(),
            )
            .child(
                kui_ui::text_el(ui, tval_buf)
                    .flex_none()
                    .text_size(12.0)
                    .text_color(p.muted)
                    .whitespace_nowrap(),
            );
        build_tactile_button(
            ui,
            most_expensive_btn_eid(base),
            aria_buf,
            6.0,
            kgpui::transparent_black(),
            p.chip,
            kgpui::transparent_black(),
            p.line_strong,
            inner,
            p,
            rm,
        )
        .ml(-6.0)
    } else {
        kui_ui::text_el(ui, "–").text_size(12.0).text_color(p.muted)
    };

    let in_buf = format_tokens(summary.total_in);
    let out_buf = format_tokens(summary.total_out);
    var in_out_buf: u8[..48] = [];
    format(in_out_buf, in_buf, " in · ", out_buf, " out");

    var tok_row = el_items_baseline(kui_ui::div(ui).min_w_0().flex_row().gap(8.0)).child(tok_stat_val);
    if !is_stack {
        tok_row = tok_row.child(
            kui_ui::text_el(ui, in_out_buf)
                .min_w_0()
                .text_size(12.0)
                .text_color(p.muted)
                .truncate(),
        );
    }

    let top_lbl = match cur_mode {
        Cost => kui::tr(ui, "MOST EXPENSIVE", "最高花费步骤"),
        Tokens => kui::tr(ui, "MOST TOKENS", "最高消耗步骤"),
    };

    if is_stack {
        let col1 = kui_ui::div(ui)
            .flex_1()
            .min_w_0()
            .pl(16.0)
            .pr(12.0)
            .flex_col()
            .gap(2.0)
            .child(
                kui_ui::text_el(ui, kui::tr(ui, "TOTAL COST", "总费用"))
                    .text_size(10.5)
                    .font_medium()
                    .text_color(p.muted),
            )
            .child(cost_stat_val);
        let col2 = kui_ui::div(ui)
            .flex_1()
            .min_w_0()
            .px_pad(12.0)
            .border_l_1()
            .border_color(p.line)
            .flex_col()
            .gap(2.0)
            .child(
                kui_ui::text_el(ui, kui::tr(ui, "TOTAL TOKENS", "总 TOKEN"))
                    .text_size(10.5)
                    .font_medium()
                    .text_color(p.muted),
            )
            .child(tok_row);
        let col3 = kui_ui::div(ui)
            .w_full()
            .min_w_0()
            .px_pad(16.0)
            .flex_col()
            .gap(2.0)
            .child(
                kui_ui::text_el(ui, top_lbl)
                    .text_size(10.5)
                    .font_medium()
                    .text_color(p.muted),
            )
            .child(top_stat_content);
        return kui_ui::div(ui)
            .w_full()
            .min_w_0()
            .py_pad(12.0)
            .border_b_1()
            .border_color(p.line)
            .flex_col()
            .gap(10.0)
            .child(kui_ui::div(ui).w_full().min_w_0().flex_row().child(col1).child(col2))
            .child(col3);
    }

    let col1 = kui_ui::div(ui)
        .flex_1()
        .min_w_0()
        .pl(22.0)
        .pr(16.0)
        .flex_col()
        .gap(2.0)
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "TOTAL COST", "总费用"))
                .text_size(10.5)
                .font_medium()
                .text_color(p.muted),
        )
        .child(cost_stat_val);
    let col2 = kui_ui::div(ui)
        .flex_1()
        .min_w_0()
        .px_pad(16.0)
        .border_l_1()
        .border_color(p.line)
        .flex_col()
        .gap(2.0)
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "TOTAL TOKENS", "总 TOKEN"))
                .text_size(10.5)
                .font_medium()
                .text_color(p.muted),
        )
        .child(tok_row);
    let col3 = kui_ui::div(ui)
        .w_pct(0.38)
        .min_w_0()
        .px_pad(16.0)
        .border_l_1()
        .border_color(p.line)
        .flex_col()
        .gap(2.0)
        .child(
            kui_ui::text_el(ui, top_lbl)
                .text_size(10.5)
                .font_medium()
                .text_color(p.muted),
        )
        .child(top_stat_content);

    kui_ui::div(ui)
        .w_full()
        .min_w_0()
        .py_pad(12.0)
        .border_b_1()
        .border_color(p.line)
        .flex_row()
        .child(col1)
        .child(col2)
        .child(col3)
}

fn build_tick_overlay(
    ui: kui_ui::Ui&,
    cur_mode: CostMeasureMode,
    axis_max: f64,
    layer_left: f32,
    layer_right: f32,
    track_w: f32,
    is_empty_rows: bool,
    is_stack: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let t0: const u8[:] = if cur_mode == CostMeasureMode.Tokens { "0" } else { "$0" };
    let t1_buf = if cur_mode == CostMeasureMode.Tokens {
        format_tokens(floor(axis_max * 0.5 + 0.5) as i64)
    } else {
        format_usd(axis_max * 0.5)
    };
    let t2_buf = if cur_mode == CostMeasureMode.Tokens {
        format_tokens(floor(axis_max + 0.5) as i64)
    } else {
        format_usd(axis_max)
    };
    let mid_x = round(track_w * 0.5);

    var overlay = kui_ui::div(ui)
        .absolute()
        .top(0.0)
        .left(layer_left)
        .right(layer_right)
        .overflow_hidden();
    if !is_empty_rows && !is_stack {
        overlay = overlay.bottom(0.0);
    } else {
        overlay = overlay.h(30.0);
    }

    overlay
        .child(kui_ui::div(ui).absolute().top(0.0).bottom(0.0).left(0.0).w(1.0).bg(p.line_strong))
        .child(
            kui_ui::div(ui)
                .absolute()
                .top(7.0)
                .left(6.0)
                .child(kui_ui::text_el(ui, t0).text_size(11.5).text_color(p.muted).whitespace_nowrap()),
        )
        .child(kui_ui::div(ui).absolute().top(0.0).bottom(0.0).left(mid_x).w(1.0).bg(p.line_soft))
        .child(
            kui_ui::div(ui)
                .absolute()
                .top(7.0)
                .left(mid_x + 6.0)
                .child(kui_ui::text_el(ui, t1_buf).text_size(11.5).text_color(p.muted).whitespace_nowrap()),
        )
        .child(
            kui_ui::div(ui)
                .absolute()
                .top(7.0)
                .right(4.0)
                .child(kui_ui::text_el(ui, t2_buf).text_size(11.5).text_color(p.faint).whitespace_nowrap()),
        )
}

fn build_col_header(
    ui: kui_ui::Ui&,
    cur_mode: CostMeasureMode,
    is_stack: bool,
    hide_in_out: bool,
    pad_l: f32,
    pad_r: f32,
    col_gap: f32,
    name_w: f32,
    num_w: f32,
    cost_w: f32,
    time_w: f32,
    p: kui::ProPalette,
) -> kui_ui::El {
    var hdr = kui_ui::div(ui)
        .w_full()
        .h(30.0)
        .pl(pad_l)
        .pr(pad_r)
        .border_b_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .gap(col_gap);
    if is_stack {
        return hdr;
    }

    hdr = hdr
        .child(
            kui_ui::div(ui)
                .w(name_w)
                .flex_none()
                .pl(6.0)
                .child(kui_ui::text_el(ui, kui::tr(ui, "STEP", "步骤")).text_size(10.5).font_medium().text_color(p.muted).whitespace_nowrap()),
        )
        .child(kui_ui::div(ui).flex_1().min_w_0());

    if !hide_in_out {
        hdr = hdr
            .child(
                kui_ui::div(ui)
                    .w(num_w)
                    .flex_none()
                    .flex_row()
                    .justify_end()
                    .child(kui_ui::text_el(ui, kui::tr(ui, "IN", "输入")).text_size(10.5).font_medium().text_color(p.muted).whitespace_nowrap()),
            )
            .child(
                kui_ui::div(ui)
                    .w(num_w)
                    .flex_none()
                    .flex_row()
                    .justify_end()
                    .child(kui_ui::text_el(ui, kui::tr(ui, "OUT", "输出")).text_size(10.5).font_medium().text_color(p.muted).whitespace_nowrap()),
            );
    }

    // Exact Rust L1643-1647: swap `COST -> TOKENS` ONLY when `hide_in_out && cur_mode == Tokens`.
    let cost_col_lbl = if hide_in_out && cur_mode == CostMeasureMode.Tokens {
        kui::tr(ui, "TOKENS", "TOKEN")
    } else {
        kui::tr(ui, "COST", "费用")
    };

    hdr.child(
        kui_ui::div(ui)
            .w(cost_w)
            .flex_none()
            .flex_row()
            .justify_end()
            .child(kui_ui::text_el(ui, cost_col_lbl).text_size(10.5).font_medium().text_color(p.muted).whitespace_nowrap()),
    )
    .child(
        kui_ui::div(ui)
            .w(time_w)
            .flex_none()
            .flex_row()
            .justify_end()
            .child(kui_ui::text_el(ui, kui::tr(ui, "TIME", "耗时")).text_size(10.5).font_medium().text_color(p.muted).whitespace_nowrap()),
    )
}

fn build_empty_body(ui: kui_ui::Ui&) -> kui_ui::El {
    kui_ui::div(ui)
        .w_full()
        .py_pad(22.0)
        .px_pad(16.0)
        .child(kui::pro_empty_state(
            ui,
            kui::ProIcon.Coins,
            kui::tr(ui, "Waiting for the first step…", "等待首个步骤开始…"),
            kui::tr(
                ui,
                "LLM calls, tool invocations, and sub-agent token costs step across this waterfall as they run.",
                "智能体运行中的模型推理、工具调用与子智能体开销将在此逐级展开。",
            ),
        ))
}

fn any_row_running(rows: const FlatCostRow[:]) -> bool {
    var idx: i64 = 0;
    while idx < rows.len {
        if rows[idx].visible && rows[idx].status == CostStepStatus.Running {
            return true;
        }
        idx += 1;
    }
    false
}

fn build_vis_index_map(rows: const FlatCostRow[:]) -> i64[..48] {
    var out: i64[..48] = [];
    var vis_pos: i64 = 0;
    var idx: i64 = 0;
    while idx < rows.len {
        if rows[idx].visible {
            out.push(vis_pos);
            vis_pos += 1;
        } else {
            out.push(-1);
        }
        idx += 1;
    }
    out
}

fn sync_default_locale(wf: CostWaterfall&, zh: bool) {
    if wf.uses_default_task {
        wf.task = buf96(tr_zh(zh, "Report on LLM API prices in 2026", "2026 大模型 API 定价基准报告"));
    }
    if wf.uses_default_steps && wf.default_lang_zh != zh {
        let steps = default_cost_steps(zh);
        unpack_steps_into(wf.nodes, steps);
        wf.default_lang_zh = zh;
    }
}

// --- Main Render Entry Points ---

fn render(wf: CostWaterfall&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let reduced = kui::disabled_motion() || ui.reduced_motion;
    let zh = is_zh(ui);
    let base = root_eid(wf.id_str);
    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1f) } else { kui_ui::rgb(0xffffff) };

    sync_default_locale(wf, zh);

    let now = kui_ui::now_secs();
    if wf.started_at < 0.0 || now < wf.started_at {
        wf.started_at = now;
    }
    let elapsed: f32 = if reduced { 0.0 } else { max(0.0, (now - wf.started_at) as f32) };

    // Responsive width tracking (zero viewport backdrop, zero 740..980 clamp!)
    let vp_w: f32 = if ui.viewport_w > 40.0 { ui.viewport_w } else { 756.0 };
    let measured = ui.bounds_of(base).size.width;
    let vp_changed = wf.last_viewport_w > 0.0 && abs(wf.last_viewport_w - vp_w) > 1.0;
    wf.last_viewport_w = vp_w;
    let eff_w: f32 = if !vp_changed && measured > 40.0 {
        min(measured, vp_w)
    } else {
        vp_w
    };
    let width_px = max(280.0, eff_w);
    if abs(wf.measured_w - width_px) > 1.0 {
        wf.measured_w = width_px;
        if !vp_changed && measured > 40.0 {
            ui.request_animation_frame();
        }
    }

    let title_str: const u8[:] = if wf.has_title && wf.title.len > 0 {
        wf.title
    } else {
        kui::tr(ui, "Run cost", "运行成本")
    };

    if wf.loading {
        if !reduced { ui.request_animation_frame(); }
        return build_loading_card(ui, base, title_str, card_bg, width_px, elapsed, p);
    }

    // 1. Pre-interaction summary & input dispatch
    var empty_nodes: CostStepNode[..1] = [];
    var pre_summary = if wf.empty {
        compute_waterfall_nodes(empty_nodes, wf.collapsed)
    } else {
        compute_waterfall_nodes(wf.nodes, wf.collapsed)
    };
    update_interactions(wf, ui, base, pre_summary);

    // 2. Post-interaction summary (reflects mode switch / fold / open / jump in the same frame!)
    let summary = if wf.empty {
        compute_waterfall_nodes(empty_nodes, wf.collapsed)
    } else {
        compute_waterfall_nodes(wf.nodes, wf.collapsed)
    };
    let is_empty_rows = summary.rows.len == 0;
    let run_status = if wf.has_status_override { wf.status_override } else { summary.run_status };

    if !reduced && !is_empty_rows && any_row_running(summary.rows) {
        ui.request_animation_frame();
    }

    // 3. Responsive layout breakpoints (exact Rust L1153-1154 & L1503-1543)
    let is_stack = width_px < 520.0;
    let hide_in_out = width_px < 720.0;
    let pad_l: f32 = 10.0;
    let pad_r: f32 = if is_stack { 12.0 } else { 16.0 };
    let col_gap: f32 = 12.0;
    let name_w: f32 = if hide_in_out {
        round(kui_ui::clampf(width_px * 0.40, 212.0, 248.0))
    } else {
        round(kui_ui::clampf(width_px * 0.35, 254.0, 278.0))
    };
    let num_w: f32 = 46.0;
    let cost_w: f32 = 58.0;
    let time_w: f32 = 48.0;

    let layer_left: f32 = if is_stack { pad_l } else { pad_l + name_w + col_gap };
    let layer_right: f32 = if is_stack {
        pad_r
    } else if hide_in_out {
        pad_r + cost_w + time_w + 2.0 * col_gap
    } else {
        pad_r + 2.0 * num_w + cost_w + time_w + 4.0 * col_gap
    };
    let inner_w = max(240.0, width_px - 2.0);
    let track_w = max(20.0, inner_w - layer_left - layer_right);

    let axis_max: f64 = match wf.mode {
        Cost => max(0.01, summary.cost_axis_max),
        Tokens => max(1.0, summary.tok_axis_max),
    };

    let head_bar = build_header(
        ui,
        base,
        title_str,
        wf.has_task,
        wf.task,
        wf.mode,
        run_status,
        is_stack,
        card_bg,
        p,
    );
    let stats_strip = build_stats_strip(ui, base, summary, wf.mode, is_stack, p, reduced);
    let tick_overlay = build_tick_overlay(
        ui,
        wf.mode,
        axis_max,
        layer_left,
        layer_right,
        track_w,
        is_empty_rows,
        is_stack,
        p,
    );
    let col_header = build_col_header(
        ui,
        wf.mode,
        is_stack,
        hide_in_out,
        pad_l,
        pad_r,
        col_gap,
        name_w,
        num_w,
        cost_w,
        time_w,
        p,
    );

    let body_content = if is_empty_rows {
        build_empty_body(ui)
    } else {
        let sweep_phase = kui_ui::clamp01(frac_f32(elapsed / 1.5));
        let glow_alpha: f32 = if reduced {
            0.75
        } else {
            0.45 + 0.55 * (0.5 + 0.5 * (sin(((elapsed / 1.1) as f64) * TAU) as f32))
        };
        let any_hov = kui::pro_spring_f32(
            ui,
            any_hov_eid(base),
            if wf.has_hovered { 1.0 } else { 0.0 },
            0.20,
            reduced,
        );
        let has_top_flag = if wf.mode == CostMeasureMode.Tokens {
            summary.has_top_tok
        } else {
            summary.has_top_cost
        };
        let top_flag_id = if wf.mode == CostMeasureMode.Tokens {
            summary.top_tok_id
        } else {
            summary.top_cost_id
        };

        let ctx = RowRenderCtx {
            base: base,
            cur_mode: wf.mode,
            has_top_flag: has_top_flag,
            top_flag_id: top_flag_id,
            has_open: wf.has_open,
            open_id: wf.open_id,
            has_hovered: wf.has_hovered,
            hovered_id: wf.hovered_id,
            focused_row: wf.focused_row,
            axis_max: axis_max,
            any_hov: any_hov,
            elapsed: elapsed,
            sweep_phase: sweep_phase,
            glow_alpha: glow_alpha,
            reduced: reduced,
            is_stack: is_stack,
            hide_in_out: hide_in_out,
            pad_l: pad_l,
            pad_r: pad_r,
            col_gap: col_gap,
            name_w: name_w,
            num_w: num_w,
            cost_w: cost_w,
            time_w: time_w,
            track_w: track_w,
            card_bg: card_bg,
        };
        let vis_indices = build_vis_index_map(summary.rows);
        var cursor: i64 = 0;
        let rows_col = build_branch_subtree(ui, p, ctx, summary.rows, vis_indices, cursor, 0, true)
            .relative();

        if wf.has_max_height && wf.max_height > 0.0 {
            kui_ui::div(ui)
                .id_u64(rows_scroll_eid(base))
                .w_full()
                .max_h(wf.max_height)
                .overflow_y_scroll()
                .child(rows_col)
        } else {
            rows_col
        }
    };

    var card = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(title_str)
        .relative()
        .w_full()
        .min_w_0()
        .rounded(12.0)
        .bg(card_bg)
        .border_1()
        .border_color(p.line)
        .overflow_hidden()
        .flex_col()
        .child(head_bar)
        .child(stats_strip)
        .child(
            kui_ui::div(ui)
                .relative()
                .w_full()
                .min_w_0()
                .flex_col()
                .child(tick_overlay)
                .child(col_header)
                .child(body_content),
        );
    if !p.dark {
        card = card.shadow(cw_shadow_xs());
    }
    card
}

// Argument-order compatibility overload.
fn render(ui: kui_ui::Ui&, wf: CostWaterfall&) -> kui_ui::El {
    render(wf, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: CostWaterfall[>..] = [];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("cost-waterfall"); }
    var out: u8[..48] = [];
    format(out, "cost-waterfall-", slot);
    out
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let _slot_idx = slot;
    while previews.len <= _slot_idx { previews.push(CostWaterfall {}); }
    let wf .= previews[_slot_idx];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        wf = new(sid);
    }
    wf.render(ui)
}
