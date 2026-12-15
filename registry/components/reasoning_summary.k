// ReasoningSummary — Compact multi-model reasoning breakdown card with cognitive bar,
// 4-bar effort meters, cross-linked hover highlighting, expandable model telemetry, and collapsible Sources / Steps drawers.
// 1:1 source-level, visual, layout, motion, responsive, keyboard, ARIA, and interaction pure-K port of upstream KUI:
//   - registry/src/components/reasoning_summary.rs (commit 1bc549e)
//   - apps/story/src/extra_story/affect_pro.rs (L1294-1307)

namespace kui_reasoning_summary;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.brand_mark;
import primitives.pro_icons;
import components.pro_chrome;

// --- Constants & Capacity Limits ---

const CARD_MAX_W: f32 = 428.0;
const BAR_H: f32 = 7.0;
const BAR_GAP: f32 = 2.0;

const MAX_STEPS: i64 = 24;
const MAX_MODELS: i64 = 16;
const MAX_SOURCES: i64 = 24;
const MAX_EVENTS: i64 = 16;

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:reasoning_summary:slot0",  "demo:reasoning_summary:slot1",
    "demo:reasoning_summary:slot2",  "demo:reasoning_summary:slot3",
    "demo:reasoning_summary:slot4",  "demo:reasoning_summary:slot5",
    "demo:reasoning_summary:slot6",  "demo:reasoning_summary:slot7",
    "demo:reasoning_summary:slot8",  "demo:reasoning_summary:slot9",
    "demo:reasoning_summary:slot10", "demo:reasoning_summary:slot11",
    "demo:reasoning_summary:slot12", "demo:reasoning_summary:slot13",
    "demo:reasoning_summary:slot14", "demo:reasoning_summary:slot15",
];

// --- ElementId Helpers (matching `pro_eid(&self.id, ...)` in reasoning_summary.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn eid_pair(base: u64, prefix: const u8[:], key: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_child(base, prefix), key)
}

fn root_eid(id_str: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id_str.len > 0 { id_str } else { "reasoning-summary" })
}

fn card_eid(base: u64) -> u64 { eid_key(base, "rs-card") }
fn load_reason_eid(base: u64) -> u64 { eid_key(base, "load-reason") }
fn head_shim_eid(base: u64) -> u64 { eid_key(base, "head-shim") }
fn head_done_chk_eid(base: u64) -> u64 { eid_key(base, "head-done-chk") }
fn hdr_tot_s_eid(base: u64) -> u64 { eid_key(base, "hdr-tot-s") }
fn seg_bar_eid(base: u64) -> u64 { eid_key(base, "seg-bar") }
fn src_btn_eid(base: u64) -> u64 { eid_key(base, "src-btn") }
fn src_cnt_eid(base: u64) -> u64 { eid_key(base, "src-cnt-num") }
fn steps_btn_eid(base: u64) -> u64 { eid_key(base, "steps-btn") }
fn steps_cnt_eid(base: u64) -> u64 { eid_key(base, "steps-cnt-num") }
fn sources_fold_eid(base: u64) -> u64 { eid_key(base, "sources-fold") }
fn sources_fold_phase_eid(base: u64) -> u64 { eid_key(base, "sources-fold-p") }
fn steps_fold_eid(base: u64) -> u64 { eid_key(base, "steps-fold") }
fn steps_fold_phase_eid(base: u64) -> u64 { eid_key(base, "steps-fold-p") }

fn seg_eid(base: u64, step_id: const u8[:]) -> u64 { eid_pair(base, "seg", step_id) }
fn seg_w_eid(base: u64, step_id: const u8[:]) -> u64 { eid_pair(base, "seg-w", step_id) }
fn kind_eid(base: u64, k: ReasonKind) -> u64 { eid_pair(base, "kind", kind_key(k)) }
fn kind_s_eid(base: u64, k: ReasonKind) -> u64 { eid_pair(base, "kind-s", kind_key(k)) }
fn mdl_eid(base: u64, model_id: const u8[:]) -> u64 { eid_pair(base, "mdl", model_id) }
fn mdl_s_eid(base: u64, model_id: const u8[:]) -> u64 { eid_pair(base, "mdl-s", model_id) }
fn mcost_eid(base: u64, model_id: const u8[:]) -> u64 { eid_pair(base, "mcost", model_id) }
fn mfold_eid(base: u64, model_id: const u8[:]) -> u64 { eid_pair(base, "mfold", model_id) }
fn mfold_phase_eid(base: u64, model_id: const u8[:]) -> u64 { eid_pair(base, "mfold-p", model_id) }
fn tshim_eid(base: u64, step_id: const u8[:]) -> u64 { eid_pair(base, "tshim", step_id) }
fn rstep_eid(base: u64, step_id: const u8[:]) -> u64 { eid_pair(base, "rstep", step_id) }
fn rstep_chk_eid(base: u64, step_id: const u8[:]) -> u64 { eid_key(rstep_eid(base, step_id), "chk") }
fn rstep_ms_eid(base: u64, step_id: const u8[:]) -> u64 { eid_key(rstep_eid(base, step_id), "ms") }

// --- UTF-8 Safe Bounded Buffers, Strings, Formatting & Math Helpers ---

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

fn bytes_eq(lhs: const u8[:], rhs: const u8[:]) -> bool {
    if lhs.len != rhs.len { return false; }
    var idx: i64 = 0;
    while idx < lhs.len {
        if lhs[idx] != rhs[idx] { return false; }
        idx += 1;
    }
    true
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn frac_f32(val: f32) -> f32 {
    let f = val - (floor(val as f64) as f32);
    if f < 0.0 { f + 1.0 } else { f }
}

// Dual-layer card elevation shadow matching `pro_card_shadow(p.dark)` in `pro_chrome.rs`.
fn rs_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.055), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

// Format fixed-precision decimals (`0`, `1`, `2`, `3`) with prefix & suffix (1:1 Rust `ProRollingNumber`).
fn format_fixed(val: f64, decimals: i64, prefix: const u8[:], suffix: const u8[:]) -> u8[..40] {
    var out: u8[..40] = [];
    if prefix.len > 0 {
        let take = utf8_clip(prefix, 16);
        if take > 0 { out.append(prefix[0..take]); }
    }
    let clamped = if val < 0.0 { 0.0 } else { val };
    if decimals <= 0 {
        let whole = floor(clamped + 0.5) as i64;
        format(out, whole);
    } else if decimals == 1 {
        let tenths = floor(clamped * 10.0 + 0.5) as i64;
        format(out, tenths / 10, ".", tenths % 10);
    } else if decimals == 2 {
        let hundredths = floor(clamped * 100.0 + 0.5) as i64;
        let rem = hundredths % 100;
        if rem < 10 {
            format(out, hundredths / 100, ".0", rem);
        } else {
            format(out, hundredths / 100, ".", rem);
        }
    } else {
        let thousandths = floor(clamped * 1000.0 + 0.5) as i64;
        let rem = thousandths % 1000;
        if rem < 10 {
            format(out, thousandths / 1000, ".00", rem);
        } else if rem < 100 {
            format(out, thousandths / 1000, ".0", rem);
        } else {
            format(out, thousandths / 1000, ".", rem);
        }
    }
    if suffix.len > 0 {
        let avail = 40 - out.len;
        if avail > 0 {
            let take = utf8_clip(suffix, avail);
            if take > 0 { out.append(suffix[0..take]); }
        }
    }
    out
}

fn fmt_secs_ms(ms: i64) -> u8[..16] {
    let clamped = max(0, ms);
    let tenths = floor(clamped / 100.0 + 0.5) as i64;
    var out: u8[..16] = [];
    format(out, tenths / 10, ".", tenths % 10, "s");
    out
}

fn format_secs_ms(ms: i64) -> u8[..16] {
    fmt_secs_ms(ms)
}

fn fmt_tok(n: i64) -> u8[..16] {
    let clamped = max(0, n);
    var out: u8[..16] = [];
    if clamped >= 1000000 {
        let tenths = floor(clamped / 100000.0 + 0.5) as i64;
        format(out, tenths / 10, ".", tenths % 10, "M");
        return out;
    }
    if clamped >= 1000 {
        let tenths = floor(clamped / 100.0 + 0.5) as i64;
        format(out, tenths / 10, ".", tenths % 10, "k");
        return out;
    }
    format(out, clamped);
    out
}

fn format_tok(n: i64) -> u8[..16] {
    fmt_tok(n)
}

// Compute exact gap count & available bar width (`steps.len - 1` when `!has_rest`, `steps.len` when `has_rest`).
fn cognitive_bar_gap_count(step_count: i64, has_rest: bool) -> i64 {
    if step_count <= 0 { return 0; }
    (step_count - 1) + (if has_rest { 1 } else { 0 })
}

fn cognitive_bar_avail_w(bar_w: f32, step_count: i64, has_rest: bool) -> f32 {
    let gaps = cognitive_bar_gap_count(step_count, has_rest);
    max(16.0, bar_w - gaps * BAR_GAP)
}

// --- Public Data Types & Builders (1:1 Rust Parity) ---

// Cognitive activity category of a `ReasonStep`.
enum ReasonKind {
    Search,
    Read,
    Plan,
    Verify,
}

let REASON_KIND_ALL: ReasonKind[4] = [
    ReasonKind.Search,
    ReasonKind.Read,
    ReasonKind.Plan,
    ReasonKind.Verify,
];

fn kind_index(k: ReasonKind) -> i64 {
    match k {
        Search => 0,
        Read => 1,
        Plan => 2,
        Verify => 3,
    }
}

fn kind_from_index(i: i64) -> ReasonKind {
    if i == 0 { return ReasonKind.Search; }
    if i == 1 { return ReasonKind.Read; }
    if i == 2 { return ReasonKind.Plan; }
    ReasonKind.Verify
}

fn kind_key(k: ReasonKind) -> const u8[:] {
    match k {
        Search => "Search",
        Read => "Read",
        Plan => "Plan",
        Verify => "Verify",
    }
}

fn kind_label(ui: const kui_ui::Ui&, k: ReasonKind) -> const u8[:] {
    match k {
        Search => kui::tr(ui, "Search", "检索"),
        Read => kui::tr(ui, "Read", "阅读分析"),
        Plan => kui::tr(ui, "Plan", "方案规划"),
        Verify => kui::tr(ui, "Verify", "沙箱验证"),
    }
}

fn kind_icon(k: ReasonKind) -> kui::ProIcon {
    match k {
        Search => kui::ProIcon.Search,
        Read => kui::ProIcon.PageDoc,
        Plan => kui::ProIcon.Code,
        Verify => kui::ProIcon.Shield,
    }
}

fn kind_color(k: ReasonKind, p: kui::ProPalette) -> kgpui::Hsla {
    match k {
        Search => p.red,
        Read => p.amber,
        Plan => p.blue,
        Verify => p.green,
    }
}

// Reasoning compute effort level (`1..=4` lit bars) of a `ReasonModel`.
enum EffortLevel {
    Low,
    Medium,
    High,
    Max,
}

fn effort_lit_bars(level: EffortLevel) -> i64 {
    match level {
        Low => 1,
        Medium => 2,
        High => 3,
        Max => 4,
    }
}

fn effort_label(ui: const kui_ui::Ui&, level: EffortLevel) -> const u8[:] {
    match level {
        Low => kui::tr(ui, "low effort", "低推理强度"),
        Medium => kui::tr(ui, "medium effort", "中推理强度"),
        High => kui::tr(ui, "high effort", "高推理强度"),
        Max => kui::tr(ui, "max effort", "最高推理强度"),
    }
}

// One sequential reasoning step rendered as a bar segment and trace item.
struct ReasonStep {
    id: u8[..48] = [],
    kind: ReasonKind = ReasonKind.Search,
    label: u8[..128] = [],
    has_label_zh: bool = false,
    label_zh: u8[..128] = [],
    has_model_id: bool = false,
    model_id: u8[..48] = [],
    ms: i64 = 0,
    running: bool = false,
}

fn step_new(id: const u8[:], kind: ReasonKind, label: const u8[:], ms: i64) -> ReasonStep {
    ReasonStep {
        id: buf48(id),
        kind: kind,
        label: buf128(label),
        has_label_zh: false,
        label_zh: [],
        has_model_id: false,
        model_id: [],
        ms: max(0, ms),
        running: false,
    }
}

// Rust-style overloaded constructor `ReasonStep::new(id, kind, label, ms)`.
fn new(id: const u8[:], kind: ReasonKind, label: const u8[:], ms: i64) -> ReasonStep {
    step_new(id, kind, label, ms)
}

fn with_label_zh(step: ReasonStep, label_zh: const u8[:]) -> ReasonStep {
    var out = step;
    out.label_zh = buf128(label_zh);
    out.has_label_zh = label_zh.len > 0;
    out
}

fn with_model(step: ReasonStep, model_id: const u8[:]) -> ReasonStep {
    var out = step;
    out.model_id = buf48(model_id);
    out.has_model_id = model_id.len > 0;
    out
}

fn with_running(step: ReasonStep, running: bool) -> ReasonStep {
    var out = step;
    out.running = running;
    out
}

fn step_display_label(step: const ReasonStep&, zh: bool) -> u8[..128] {
    if zh && step.has_label_zh {
        return step.label_zh;
    }
    step.label
}

// One participating model row in `ReasoningSummary`.
struct ReasonModel {
    id: u8[..48] = [],
    name: u8[..64] = [],
    icon: u8[..48] = [],
    effort: EffortLevel = EffortLevel.Medium,
    role: u8[..64] = [],
    has_role_zh: bool = false,
    role_zh: u8[..64] = [],
    provider: u8[..48] = [],
    input_tokens: i64 = 0,
    output_tokens: i64 = 0,
    cost: f64 = 0.0,
    has_note: bool = false,
    note: u8[..160] = [],
    has_note_zh: bool = false,
    note_zh: u8[..160] = [],
}

fn model_new(id: const u8[:], name: const u8[:], icon: const u8[:], provider: const u8[:]) -> ReasonModel {
    ReasonModel {
        id: buf48(id),
        name: buf64(name),
        icon: buf48(icon),
        effort: EffortLevel.Medium,
        role: buf64("Reasoning"),
        has_role_zh: false,
        role_zh: [],
        provider: buf48(provider),
        input_tokens: 0,
        output_tokens: 0,
        cost: 0.0,
        has_note: false,
        note: [],
        has_note_zh: false,
        note_zh: [],
    }
}

fn with_effort(model: ReasonModel, effort: EffortLevel) -> ReasonModel {
    var out = model;
    out.effort = effort;
    out
}

fn with_role(model: ReasonModel, role: const u8[:]) -> ReasonModel {
    var out = model;
    out.role = buf64(role);
    out
}

fn with_role_zh(model: ReasonModel, role_zh: const u8[:]) -> ReasonModel {
    var out = model;
    out.role_zh = buf64(role_zh);
    out.has_role_zh = role_zh.len > 0;
    out
}

fn with_tokens(model: ReasonModel, input_tokens: i64, output_tokens: i64) -> ReasonModel {
    var out = model;
    out.input_tokens = max(0, input_tokens);
    out.output_tokens = max(0, output_tokens);
    out
}

fn with_cost(model: ReasonModel, cost: f64) -> ReasonModel {
    var out = model;
    out.cost = if cost < 0.0 { 0.0 } else { cost };
    out
}

fn with_note(model: ReasonModel, note: const u8[:]) -> ReasonModel {
    var out = model;
    out.note = buf160(note);
    out.has_note = note.len > 0;
    out
}

fn with_note_zh(model: ReasonModel, note_zh: const u8[:]) -> ReasonModel {
    var out = model;
    out.note_zh = buf160(note_zh);
    out.has_note_zh = note_zh.len > 0;
    out
}

fn model_display_role(model: const ReasonModel&, zh: bool) -> u8[..64] {
    if zh && model.has_role_zh {
        return model.role_zh;
    }
    model.role
}

fn model_display_note(model: const ReasonModel&, zh: bool) -> u8[..160], bool {
    if !model.has_note {
        var empty_note: u8[..160] = [];
        return empty_note, false;
    }
    if zh && model.has_note_zh {
        return model.note_zh, true;
    }
    return model.note, true;
}

// One searched integration or document source in `ReasoningSummary`.
struct ReasonSource {
    id: u8[..48] = [],
    name: u8[..64] = [],
    icon: u8[..48] = [],
    detail: u8[..96] = [],
    has_detail_zh: bool = false,
    detail_zh: u8[..96] = [],
}

fn source_new(id: const u8[:], name: const u8[:], icon: const u8[:], detail: const u8[:]) -> ReasonSource {
    ReasonSource {
        id: buf48(id),
        name: buf64(name),
        icon: buf48(icon),
        detail: buf96(detail),
        has_detail_zh: false,
        detail_zh: [],
    }
}

fn with_detail_zh(src: ReasonSource, detail_zh: const u8[:]) -> ReasonSource {
    var out = src;
    out.detail_zh = buf96(detail_zh);
    out.has_detail_zh = detail_zh.len > 0;
    out
}

fn source_display_detail(src: const ReasonSource&, zh: bool) -> u8[..96] {
    if zh && src.has_detail_zh {
        return src.detail_zh;
    }
    src.detail
}

// Internal hover / focus cross-highlight target (1:1 Rust `FocusHighlight`).
enum FocusHighlightKind {
    None,
    Kind,
    Model,
    Step,
}

struct FocusHighlight {
    tag: FocusHighlightKind = FocusHighlightKind.None,
    kind: ReasonKind = ReasonKind.Search,
    target_id: u8[..48] = [],
}

// Typed events emitted by `ReasoningSummary` (1:1 Rust `ReasoningSummaryEvent`).
enum ReasoningSummaryEvent {
    ModelToggled { has_model_id: bool, model_id: u8[..48] },
    SourcesToggled { open: bool },
    StepsToggled { open: bool },
}

// --- Copy Helpers (`k 0.8.1` safe: `.resize(n)` + indexed assignment) ---

fn copy_steps_into(dst: ReasonStep[..24]&, src: const ReasonStep[:]) {
    let n = min(src.len, MAX_STEPS);
    dst.resize(n, ReasonStep {});
    var idx: i64 = 0;
    while idx < n {
        dst[idx] = src[idx];
        idx += 1;
    }
}

fn copy_models_into(dst: ReasonModel[..16]&, src: const ReasonModel[:]) {
    let n = min(src.len, MAX_MODELS);
    dst.resize(n, ReasonModel {});
    var idx: i64 = 0;
    while idx < n {
        dst[idx] = src[idx];
        idx += 1;
    }
}

fn copy_sources_into(dst: ReasonSource[..24]&, src: const ReasonSource[:]) {
    let n = min(src.len, MAX_SOURCES);
    dst.resize(n, ReasonSource {});
    var idx: i64 = 0;
    while idx < n {
        dst[idx] = src[idx];
        idx += 1;
    }
}

// --- Default Dataset (1:1 Rust `default_reason_*`) ---

fn default_reason_steps() -> ReasonStep[..24] {
    var list: ReasonStep[..24] = [];
    list.resize(5, ReasonStep {});
    list[0] = step_new(
        "s1",
        ReasonKind.Search,
        "Searched API docs & GitHub issues for 429 limits",
        1800,
    )
        .with_label_zh("检索 API 文档与 GitHub Issue 中的 429 限流规则")
        .with_model("opus");
    list[1] = step_new(
        "s2",
        ReasonKind.Search,
        "Queried Linear tickets for burst incidents",
        1400,
    )
        .with_label_zh("检索 Linear 工单中的突发限流故障单")
        .with_model("opus");
    list[2] = step_new(
        "s3",
        ReasonKind.Read,
        "Compared token bucket headers across three tiers",
        2100,
    )
        .with_label_zh("对比三档套餐的令牌桶响应头与窗口策略")
        .with_model("grok");
    list[3] = step_new(
        "s4",
        ReasonKind.Plan,
        "Designed adaptive backoff & queue jitter policy",
        2300,
    )
        .with_label_zh("设计自适应指数退避与队列抖动调度策略")
        .with_model("gpt");
    list[4] = step_new(
        "s5",
        ReasonKind.Verify,
        "Verifying retry schedule against sandbox burst",
        1900,
    )
        .with_label_zh("在沙箱突发流量下验证重试退避曲线")
        .with_model("gpt")
        .with_running(true);
    list
}

fn default_reason_models() -> ReasonModel[..16] {
    var list: ReasonModel[..16] = [];
    list.resize(3, ReasonModel {});
    list[0] = model_new("opus", "Claude Opus 4.6", "claude", "Anthropic")
        .with_effort(EffortLevel.Medium)
        .with_role("Researching")
        .with_role_zh("检索取证")
        .with_tokens(18400, 1920)
        .with_cost(0.086)
        .with_note("Picked for fast parallel synthesis across docs and issue threads.")
        .with_note_zh("负责跨文档与工单仓库的高并发证据归纳。");
    list[1] = model_new("grok", "Grok 3", "xai", "xAI")
        .with_effort(EffortLevel.High)
        .with_role("Analyzing")
        .with_role_zh("对比分析")
        .with_tokens(12800, 2450)
        .with_cost(0.064)
        .with_note("Cross-checked rate-limit reset headers against live traces.")
        .with_note_zh("交叉核验限流重置响应头与线上调用日志。");
    list[2] = model_new("gpt", "GPT-5", "openai", "OpenAI")
        .with_effort(EffortLevel.Max)
        .with_role("Planning & verifying")
        .with_role_zh("规划与验证")
        .with_tokens(24100, 4680)
        .with_cost(0.142)
        .with_note("Extended thinking pass to prove zero starvation under burst load.")
        .with_note_zh("启用深度推理证明突发负载下无队列饥饿。");
    list
}

fn default_reason_sources() -> ReasonSource[..24] {
    var list: ReasonSource[..24] = [];
    list.resize(4, ReasonSource {});
    list[0] = source_new("src-gh", "GitHub", "github", "11 issues · 3 PRs")
        .with_detail_zh("11 个 Issue · 3 个 PR");
    list[1] = source_new("src-nt", "Notion", "notion", "API rate limits")
        .with_detail_zh("API 速率限制规范");
    list[2] = source_new("src-ln", "Linear", "linear", "6 incident tickets")
        .with_detail_zh("6 张故障复盘工单");
    list[3] = source_new("src-fg", "Figma", "figma", "Quota warning banner")
        .with_detail_zh("配额预警横幅稿");
    list
}

// --- ReasoningSummary Stateful Component (1:1 Rust API) ---

struct ReasoningSummary {
    id_str: u8[..64] = [],
    agent_seed: u8[..48] = [],
    steps: ReasonStep[..24] = [],
    models: ReasonModel[..16] = [],
    sources: ReasonSource[..24] = [],
    source_count: i64 = 24,
    running: bool = true,
    has_estimate_ms: bool = true,
    estimate_ms: i64 = 11400,
    has_expanded_model: bool = false,
    expanded_model: u8[..48] = [],
    sources_open: bool = false,
    steps_open: bool = false,
    highlight: FocusHighlight = FocusHighlight {},
    started_at_secs: f64 = -1.0,
    loading: bool = false,
    empty: bool = false,
    last_viewport_w: f32 = 0.0,
    measured_card_w: f32 = CARD_MAX_W,
    measured_bar_w: f32 = CARD_MAX_W - 34.0,
    events: ReasoningSummaryEvent[..16] = [],
}

// Create a `ReasoningSummary` preloaded with a 5-step multi-model reasoning run across 24 sources.
fn new(id_str: const u8[:] = "reasoning-summary") -> ReasoningSummary {
    ReasoningSummary {
        id_str: buf64(if id_str.len > 0 { id_str } else { "reasoning-summary" }),
        agent_seed: buf48("claude"),
        steps: default_reason_steps(),
        models: default_reason_models(),
        sources: default_reason_sources(),
        source_count: 24,
        running: true,
        has_estimate_ms: true,
        estimate_ms: 11400,
        has_expanded_model: false,
        expanded_model: [],
        sources_open: false,
        steps_open: false,
        highlight: FocusHighlight {},
        started_at_secs: kui_ui::now_secs(),
        loading: false,
        empty: false,
        last_viewport_w: 0.0,
        measured_card_w: CARD_MAX_W,
        measured_bar_w: CARD_MAX_W - 34.0,
        events: [],
    }
}

fn with_agent_seed(rs: ReasoningSummary, seed: const u8[:]) -> ReasoningSummary {
    var out = rs;
    out.agent_seed = buf48(seed);
    out
}

fn with_steps(rs: ReasoningSummary, steps_in: const ReasonStep[:]) -> ReasoningSummary {
    var out = rs;
    copy_steps_into(out.steps, steps_in);
    var any_run = false;
    var idx: i64 = 0;
    while idx < out.steps.len {
        if out.steps[idx].running {
            any_run = true;
            break;
        }
        idx += 1;
    }
    out.running = any_run;
    out
}

fn with_models(rs: ReasoningSummary, models_in: const ReasonModel[:]) -> ReasoningSummary {
    var out = rs;
    copy_models_into(out.models, models_in);
    out
}

fn with_sources(rs: ReasoningSummary, sources_in: const ReasonSource[:]) -> ReasoningSummary {
    var out = rs;
    copy_sources_into(out.sources, sources_in);
    if out.sources.len > out.source_count {
        out.source_count = out.sources.len;
    }
    out
}

fn with_source_count(rs: ReasoningSummary, count: i64) -> ReasoningSummary {
    var out = rs;
    out.source_count = max(0, count);
    out
}

fn with_running(rs: ReasoningSummary, running: bool) -> ReasoningSummary {
    var out = rs;
    out.running = running;
    out
}

// Pass `< 0` for `None` or `>= 0` for `Some(estimate_ms)`.
fn with_estimate_ms(rs: ReasoningSummary, estimate_ms: i64) -> ReasoningSummary {
    var out = rs;
    if estimate_ms < 0 {
        out.has_estimate_ms = false;
        out.estimate_ms = 0;
    } else {
        out.has_estimate_ms = true;
        out.estimate_ms = estimate_ms;
    }
    out
}

fn with_estimate_ms(rs: ReasoningSummary, has_estimate: bool, estimate_ms: i64) -> ReasoningSummary {
    var out = rs;
    out.has_estimate_ms = has_estimate;
    out.estimate_ms = if has_estimate { max(0, estimate_ms) } else { 0 };
    out
}

fn without_estimate_ms(rs: ReasoningSummary) -> ReasoningSummary {
    var out = rs;
    out.has_estimate_ms = false;
    out.estimate_ms = 0;
    out
}

fn with_default_steps_open(rs: ReasoningSummary, open: bool) -> ReasoningSummary {
    var out = rs;
    out.steps_open = open;
    if open { out.sources_open = false; }
    out
}

fn with_loading(rs: ReasoningSummary, loading: bool) -> ReasoningSummary {
    var out = rs;
    out.loading = loading;
    out
}

fn with_empty(rs: ReasoningSummary, empty: bool) -> ReasoningSummary {
    var out = rs;
    out.empty = empty;
    out
}

// --- Getters & Mutators ---

fn steps(rs: const ReasoningSummary&) -> const ReasonStep[:] { rs.steps }
fn models(rs: const ReasoningSummary&) -> const ReasonModel[:] { rs.models }
fn sources(rs: const ReasoningSummary&) -> const ReasonSource[:] { rs.sources }
fn source_count(rs: const ReasoningSummary&) -> i64 { rs.source_count }
fn is_running(rs: const ReasoningSummary&) -> bool { rs.running }
fn is_sources_open(rs: const ReasoningSummary&) -> bool { rs.sources_open }
fn is_steps_open(rs: const ReasoningSummary&) -> bool { rs.steps_open }
fn events(rs: const ReasoningSummary&) -> const ReasoningSummaryEvent[:] { rs.events }

fn total_ms(rs: const ReasoningSummary&) -> i64 {
    var sum: i64 = 0;
    var idx: i64 = 0;
    while idx < rs.steps.len {
        sum += rs.steps[idx].ms;
        idx += 1;
    }
    sum
}

fn expanded_model_id(rs: const ReasoningSummary&) -> u8[..48], bool {
    return rs.expanded_model, rs.has_expanded_model;
}

fn push_event(rs: ReasoningSummary&, ev: ReasoningSummaryEvent) {
    if rs.events.len < MAX_EVENTS {
        rs.events.push(ev);
    } else {
        var idx: i64 = 1;
        while idx < MAX_EVENTS {
            rs.events[idx - 1] = rs.events[idx];
            idx += 1;
        }
        rs.events[MAX_EVENTS - 1] = ev;
    }
}

fn drain_events(rs: ReasoningSummary&) -> ReasoningSummaryEvent[..16] {
    var out: ReasoningSummaryEvent[..16] = [];
    let n = rs.events.len;
    out.resize(n, ReasoningSummaryEvent.SourcesToggled { open: false });
    var idx: i64 = 0;
    while idx < n {
        out[idx] = rs.events[idx];
        idx += 1;
    }
    rs.events.resize(0);
    out
}

fn toggle_model(rs: ReasoningSummary&, model_id: const u8[:]) {
    if rs.has_expanded_model && bytes_eq(rs.expanded_model, model_id) {
        rs.has_expanded_model = false;
        rs.expanded_model = [];
    } else {
        var found = false;
        var idx: i64 = 0;
        while idx < rs.models.len {
            if bytes_eq(rs.models[idx].id, model_id) {
                rs.has_expanded_model = true;
                rs.expanded_model = rs.models[idx].id;
                found = true;
                break;
            }
            idx += 1;
        }
        if !found {
            rs.has_expanded_model = false;
            rs.expanded_model = [];
        }
    }
    push_event(
        rs,
        ReasoningSummaryEvent.ModelToggled {
            has_model_id: rs.has_expanded_model,
            model_id: rs.expanded_model,
        },
    );
}

fn toggle_sources(rs: ReasoningSummary&) {
    rs.sources_open = !rs.sources_open;
    if rs.sources_open {
        rs.steps_open = false;
    }
    push_event(rs, ReasoningSummaryEvent.SourcesToggled { open: rs.sources_open });
}

fn toggle_steps(rs: ReasoningSummary&) {
    rs.steps_open = !rs.steps_open;
    if rs.steps_open {
        rs.sources_open = false;
    }
    push_event(rs, ReasoningSummaryEvent.StepsToggled { open: rs.steps_open });
}

// --- Lookup & Cross-Highlight Helpers ---

fn effective_step_ms(step: const ReasonStep&, is_running_global: bool, live_bonus_ms: i64) -> i64 {
    if step.running && is_running_global {
        return step.ms + live_bonus_ms;
    }
    step.ms
}

fn step_matches_hl(step: const ReasonStep&, hl: const FocusHighlight&) -> bool {
    match hl.tag {
        None => true,
        Kind => step.kind == hl.kind,
        Model => step.has_model_id && bytes_eq(step.model_id, hl.target_id),
        Step => bytes_eq(step.id, hl.target_id),
    }
}

fn kind_matches_hl(steps_list: const ReasonStep[:], kind: ReasonKind, hl: const FocusHighlight&) -> bool {
    match hl.tag {
        None => true,
        Kind => kind == hl.kind,
        Model => {
            var idx: i64 = 0;
            while idx < steps_list.len {
                let stp = steps_list[idx];
                if stp.kind == kind && stp.has_model_id && bytes_eq(stp.model_id, hl.target_id) {
                    return true;
                }
                idx += 1;
            }
            false
        },
        Step => {
            var idx: i64 = 0;
            while idx < steps_list.len {
                let stp = steps_list[idx];
                if bytes_eq(stp.id, hl.target_id) && stp.kind == kind {
                    return true;
                }
                idx += 1;
            }
            false
        },
    }
}

fn model_matches_hl(steps_list: const ReasonStep[:], model_id: const u8[:], hl: const FocusHighlight&) -> bool {
    match hl.tag {
        None => true,
        Model => bytes_eq(hl.target_id, model_id),
        Kind => {
            var idx: i64 = 0;
            while idx < steps_list.len {
                let stp = steps_list[idx];
                if stp.has_model_id && bytes_eq(stp.model_id, model_id) && stp.kind == hl.kind {
                    return true;
                }
                idx += 1;
            }
            false
        },
        Step => {
            var idx: i64 = 0;
            while idx < steps_list.len {
                let stp = steps_list[idx];
                if bytes_eq(stp.id, hl.target_id) && stp.has_model_id && bytes_eq(stp.model_id, model_id) {
                    return true;
                }
                idx += 1;
            }
            false
        },
    }
}

// Compute dominant ReasonKind for a model using Rust `Iterator::max_by_key` semantics (`>=` tie-break).
fn compute_model_dom_kind(
    steps_list: const ReasonStep[:],
    step_ms_list: const i64[:],
    model_id: const u8[:],
) -> ReasonKind {
    var sums: i64[4] = [0, 0, 0, 0];
    var any_step = false;
    var idx: i64 = 0;
    while idx < steps_list.len && idx < step_ms_list.len {
        let stp = steps_list[idx];
        if stp.has_model_id && bytes_eq(stp.model_id, model_id) {
            sums[kind_index(stp.kind)] += step_ms_list[idx];
            any_step = true;
        }
        idx += 1;
    }
    if !any_step {
        return ReasonKind.Verify;
    }
    var best_k = ReasonKind.Search;
    var best_v: i64 = sums[0];
    var ki: i64 = 1;
    while ki < 4 {
        if sums[ki] >= best_v {
            best_v = sums[ki];
            best_k = REASON_KIND_ALL[ki];
        }
        ki += 1;
    }
    best_k
}

fn find_model_icon_for_step(models_list: const ReasonModel[:], model_id: const u8[:]) -> u8[..48], bool {
    var idx: i64 = 0;
    while idx < models_list.len {
        if bytes_eq(models_list[idx].id, model_id) {
            return models_list[idx].icon, true;
        }
        idx += 1;
    }
    var empty_icon: u8[..48] = [];
    return empty_icon, false;
}

// --- Visual Primitives (Artwork, Logo Tile, Rolling Number, Tactile Button) ---

// Resolve multicolor app artwork OR provider BrandMark SVG (1:1 Rust `pro_icons::pro_app_artwork`).
fn app_artwork_el(ui: kui_ui::Ui&, icon: const u8[:], side: f32, p: kui::ProPalette) -> kui_ui::El, bool {
    let art = kui::pro_app_artwork(icon);
    if art.len > 0 {
        return kui_ui::svg_el(ui, art, side, 24.0, p.ink), true;
    }
    let bm, has_bm = kui::infer_app_brand(icon);
    if has_bm {
        return kui::brand_mark_el(ui, bm, side, p.ink), true;
    }
    return kui_ui::div(ui), false;
}

// Model logo tile with `p.line_strong` border and `person_initials` fallback (1:1 Rust `model_logo_tile`).
fn model_logo_tile(
    ui: kui_ui::Ui&,
    icon: const u8[:],
    name: const u8[:],
    side: f32,
    p: kui::ProPalette,
) -> kui_ui::El {
    let bg_c = if p.dark { p.logo_tile } else { p.card };
    let art_sz = round(side * 0.60);
    let art_el, has_art = app_artwork_el(ui, icon, art_sz, p);
    var tile = kui_ui::div(ui)
        .size(side)
        .flex_none()
        .rounded(6.0)
        .bg(bg_c)
        .border_1()
        .border_color(p.line_strong)
        .flex_row()
        .items_center()
        .justify_center();
    if has_art {
        return tile.child(art_el);
    }
    let init = kui::person_initials(name);
    let lbl: const u8[:] = if init.len == 0 { "M" } else { init };
    tile.child(
        kui_ui::text_el(ui, lbl)
            .text_size(10.5)
            .font_semibold()
            .text_color(p.ink)
            .whitespace_nowrap(),
    )
}

// Rolling tabular readout backed by `kui::pro_rolling_value` (1:1 Rust `pro_rolling_number`).
fn rolling_number_el(
    ui: kui_ui::Ui&,
    eid: u64,
    value: f64,
    decimals: i64,
    prefix: const u8[:],
    suffix: const u8[:],
    font_size: f32,
    weight: kui_ui::FontWeight,
    color: kgpui::Hsla,
) -> kui_ui::El {
    let shown, dy = kui::pro_rolling_value(ui, eid, value);
    let txt = format_fixed(shown, decimals, prefix, suffix);
    kui_ui::text_el(ui, txt)
        .relative()
        .top(dy)
        .text_size(font_size)
        .font_weight(weight)
        .text_color(color)
        .whitespace_nowrap()
}

// Tactile spring button matching `pro_tactile` in `pro_chrome.rs`.
fn rs_tactile(
    ui: kui_ui::Ui&,
    eid: u64,
    aria: const u8[:],
    radius: f32,
    rest_bg: kgpui::Hsla,
    hover_bg: kgpui::Hsla,
    selected: bool,
    inner: kui_ui::El,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "hov"), ui.is_hovered(eid));
    let down = kui::pro_snappy(ui, eid_key(eid, "prs"), ui.control_pressed(eid));
    let face_bg = kui::pro_mix_color(rest_bg, hover_bg, hov);
    let ix: f32 = if rm { 0.0 } else { min(1.5, 1.0 * down) };
    let iy: f32 = if rm { 0.0 } else { min(1.1, 0.7 * down) };

    var wrap = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(aria)
        .tab_index(0)
        .expanded(selected)
        .relative()
        .rounded(radius)
        .cursor_pointer()
        .focus_ring(p.focus);

    if face_bg.a > 0.001 {
        wrap = wrap.child(
            kui_ui::div(ui)
                .absolute()
                .top(iy)
                .left(ix)
                .right(ix)
                .bottom(iy)
                .rounded(max(2.0, radius - iy * 0.4))
                .bg(face_bg),
        );
    }

    if !rm && down > 0.01 {
        return wrap.child(inner.relative().top(0.5 * down));
    }
    wrap.child(inner)
}

// --- Sub-Builders (`libtcc -O2` safe: dynamic slices + `while` loops) ---

fn detect_hover_highlight(
    rs: const ReasoningSummary&,
    ui: const kui_ui::Ui&,
    base: u64,
    step_ms_list: const i64[:],
) -> FocusHighlight {
    let hov = ui.hovered_eid;
    if hov != 0 {
        // 1. Cognitive bar segments -> FocusHighlight.Step
        var si: i64 = 0;
        while si < rs.steps.len {
            if hov == seg_eid(base, rs.steps[si].id) {
                return FocusHighlight {
                    tag: FocusHighlightKind.Step,
                    kind: rs.steps[si].kind,
                    target_id: rs.steps[si].id,
                };
            }
            si += 1;
        }
        // 2. Kind pills -> FocusHighlight.Kind
        var ki: i64 = 0;
        while ki < 4 {
            let k = REASON_KIND_ALL[ki];
            if hov == kind_eid(base, k) {
                return FocusHighlight {
                    tag: FocusHighlightKind.Kind,
                    kind: k,
                    target_id: [],
                };
            }
            ki += 1;
        }
        // 3. Model rows -> FocusHighlight.Model
        var mi: i64 = 0;
        while mi < rs.models.len {
            if hov == mdl_eid(base, rs.models[mi].id) {
                return FocusHighlight {
                    tag: FocusHighlightKind.Model,
                    kind: ReasonKind.Plan,
                    target_id: rs.models[mi].id,
                };
            }
            mi += 1;
        }
    }

    // Keyboard Tab focus preview on visible kind pills (only when focus_visible is active)
    if ui.focus_visible && ui.focused_eid != 0 {
        var ki: i64 = 0;
        while ki < 4 {
            let k = REASON_KIND_ALL[ki];
            if ui.focused_eid == kind_eid(base, k) {
                var sum_k: i64 = 0;
                var si: i64 = 0;
                while si < rs.steps.len && si < step_ms_list.len {
                    if rs.steps[si].kind == k { sum_k += step_ms_list[si]; }
                    si += 1;
                }
                if sum_k > 0 {
                    return FocusHighlight {
                        tag: FocusHighlightKind.Kind,
                        kind: k,
                        target_id: [],
                    };
                }
            }
            ki += 1;
        }
    }

    FocusHighlight {}
}

fn build_header(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    agent_seed: const u8[:],
    is_live: bool,
    total_ms_val: i64,
    zh: bool,
) -> kui_ui::El {
    let head_seed: const u8[:] = if agent_seed.len > 0 { agent_seed } else { "claude" };
    let head_label = if is_live {
        kui::pro_shimmer_text(
            ui,
            head_shim_eid(base),
            kui::tr(ui, "Reasoning…", "正在深度推理…"),
            p.text,
            p.strong,
            13.0,
            18.2,
        )
    } else {
        var done_lbl: u8[..48] = [];
        if zh {
            format(done_lbl, "推理完成 · 共耗时 ", fmt_secs_ms(total_ms_val));
        } else {
            format(done_lbl, "Reasoned for ", fmt_secs_ms(total_ms_val));
        }
        kui_ui::div(ui)
            .flex_row()
            .items_center()
            .gap(5.0)
            .child(kui::pro_check_draw(ui, head_done_chk_eid(base), true, 13.0, false, p.green))
            .child(
                kui_ui::text_el(ui, done_lbl)
                    .text_size(13.0)
                    .text_color(p.text)
                    .whitespace_nowrap(),
            )
    };

    kui_ui::div(ui)
        .w_full()
        .flex_row()
        .items_center()
        .justify_between()
        .gap(10.0)
        .child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(7.0)
                .min_w_0()
                .child(kui::agent_avatar(ui, head_seed, 18.0, p.blue, is_live))
                .child(head_label),
        )
        .child(
            kui_ui::div(ui)
                .flex_none()
                .child(rolling_number_el(
                    ui,
                    hdr_tot_s_eid(base),
                    total_ms_val / 1000.0,
                    1,
                    "",
                    "s",
                    13.0,
                    kui_ui::FontWeight.Medium,
                    p.strong,
                )),
        )
}

fn build_cognitive_bar(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    steps_list: const ReasonStep[:],
    step_ms_list: const i64[:],
    total_ms_val: i64,
    bar_denom_ms: i64,
    bar_w: f32,
    is_live: bool,
    sweep_phase: f32,
    hl: const FocusHighlight&,
    rm: bool,
) -> kui_ui::El {
    let has_rest = bar_denom_ms > total_ms_val;
    let avail_w = cognitive_bar_avail_w(bar_w, steps_list.len, has_rest);

    var fracs: f32[..24] = [];
    fracs.resize(steps_list.len, 0.0);
    var sum_frac: f32 = 0.0;
    var idx: i64 = 0;
    while idx < steps_list.len && idx < step_ms_list.len {
        let sms = max(80, step_ms_list[idx]);
        let target_frac = kui_ui::clampf((sms as f32) / bar_denom_ms, 0.03, 1.0);
        let frac = kui::pro_spring_f32(ui, seg_w_eid(base, steps_list[idx].id), target_frac, 0.28);
        let safe_f = max(0.01, frac);
        fracs[idx] = safe_f;
        sum_frac += safe_f;
        idx += 1;
    }

    let rest_frac: f32 = if has_rest {
        kui_ui::clampf(((bar_denom_ms - total_ms_val) as f32) / bar_denom_ms, 0.02, 0.5)
    } else {
        0.0
    };
    let total_frac = max(0.01, sum_frac + rest_frac);

    var seg_bar = kui_ui::div(ui)
        .id_u64(seg_bar_eid(base))
        .role(kgpui::Role.Image)
        .aria_label(kui::tr(
            ui,
            "Reasoning time breakdown by step",
            "按认知步骤划分的推理耗时条",
        ))
        .w_full()
        .h(BAR_H)
        .flex_row()
        .items_center()
        .gap(BAR_GAP);

    idx = 0;
    while idx < steps_list.len {
        let stp = steps_list[idx];
        let s_eid = seg_eid(base, stp.id);
        let lit = step_matches_hl(stp, hl);
        let k_col = kind_color(stp.kind, p);
        let seg_running = stp.running && is_live;
        let f_w = fracs[idx];

        var seg = kui_ui::div(ui)
            .id_u64(s_eid)
            .relative()
            .flex_grow(f_w)
            .h_full()
            .min_w(4.0)
            .rounded(2.0)
            .overflow_hidden()
            .bg(k_col)
            .opacity(if lit { 1.0 } else { 0.25 })
            .cursor_pointer();

        if seg_running && !rm {
            let meas_seg_w = ui.bounds_of(s_eid).size.width;
            let sw = if meas_seg_w > 4.0 { meas_seg_w } else { max(4.0, (f_w / total_frac) * avail_w) };
            if sw > 4.0 {
                let band = kui_ui::clampf(sw * 0.45, 8.0, 36.0);
                let bx = -band + sweep_phase * (sw + band * 1.3);
                let cl_l = max(0.0, bx);
                let cl_r = min(sw, bx + band);
                if cl_r > cl_l + 0.5 {
                    seg = seg.child(
                        kui_ui::div(ui)
                            .absolute()
                            .top(0.0)
                            .bottom(0.0)
                            .left(cl_l)
                            .w(cl_r - cl_l)
                            .bg(kgpui::hsla(0.0, 0.0, 1.0, 0.48)),
                    );
                }
            }
        }
        seg_bar = seg_bar.child(seg);
        idx += 1;
    }

    if has_rest {
        let rest_bg = if p.dark {
            kgpui::hsla(0.0, 0.0, 1.0, 0.06)
        } else {
            kgpui::hsla(0.0, 0.0, 0.0, 0.045)
        };
        seg_bar = seg_bar.child(
            kui_ui::div(ui)
                .flex_grow(rest_frac)
                .h_full()
                .rounded(2.0)
                .bg(rest_bg),
        );
    }

    seg_bar
}

fn build_kind_pill(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    steps_list: const ReasonStep[:],
    kind: ReasonKind,
    sum_k: i64,
    hl: const FocusHighlight&,
    pill_min_w: f32,
) -> kui_ui::El {
    let lit = kind_matches_hl(steps_list, kind, hl);
    let k_col = kind_color(kind, p);
    let lbl = kind_label(ui, kind);

    var aria: u8[..48] = [];
    format(aria, lbl, " ", fmt_secs_ms(sum_k));

    kui_ui::div(ui)
        .id_u64(kind_eid(base, kind))
        .role(kgpui::Role.Button)
        .aria_label(aria)
        .tab_index(0)
        .flex_1()
        .min_w(pill_min_w)
        .h(28.0)
        .px_pad(6.0)
        .rounded(6.0)
        .opacity(if lit { 1.0 } else { 0.40 })
        .cursor_pointer()
        .hover_bg(p.chip)
        .focus_ring(p.focus)
        .flex_row()
        .items_center()
        .gap(8.0)
        .child(
            kui_ui::div(ui)
                .size(20.0)
                .flex_none()
                .rounded(5.0)
                .bg(k_col.opacity(0.13))
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui::pro_icon(ui, kind_icon(kind), 12.5, k_col)),
        )
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .overflow_hidden()
                .child(
                    kui_ui::text_el(ui, lbl)
                        .text_size(12.5)
                        .text_color(p.text)
                        .truncate(),
                ),
        )
        .child(
            kui_ui::div(ui)
                .flex_none()
                .child(rolling_number_el(
                    ui,
                    kind_s_eid(base, kind),
                    sum_k / 1000.0,
                    1,
                    "",
                    "s",
                    12.5,
                    kui_ui::FontWeight.Medium,
                    p.ink,
                )),
        )
}

fn build_kinds_grid(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    steps_list: const ReasonStep[:],
    step_ms_list: const i64[:],
    hl: const FocusHighlight&,
    bar_w: f32,
) -> kui_ui::El {
    var visible_kinds: ReasonKind[..4] = [];
    var visible_sums: i64[..4] = [];

    var ki: i64 = 0;
    while ki < 4 {
        let k = REASON_KIND_ALL[ki];
        var sum_k: i64 = 0;
        var si: i64 = 0;
        while si < steps_list.len && si < step_ms_list.len {
            if steps_list[si].kind == k {
                sum_k += step_ms_list[si];
            }
            si += 1;
        }
        if sum_k > 0 {
            visible_kinds.push(k);
            visible_sums.push(sum_k);
        }
        ki += 1;
    }

    let pill_min_w: f32 = if bar_w >= 288.0 { 140.0 } else { 0.0 };
    var kinds_grid = kui_ui::div(ui).w_full().flex_col().gap(2.0);
    var pos: i64 = 0;
    while pos < visible_kinds.len {
        let first = build_kind_pill(
            ui,
            p,
            base,
            steps_list,
            visible_kinds[pos],
            visible_sums[pos],
            hl,
            pill_min_w,
        );
        var row = kui_ui::div(ui)
            .w_full()
            .flex_row()
            .items_center()
            .gap(4.0)
            .child(first);
        if pos + 1 < visible_kinds.len {
            let second = build_kind_pill(
                ui,
                p,
                base,
                steps_list,
                visible_kinds[pos + 1],
                visible_sums[pos + 1],
                hl,
                pill_min_w,
            );
            row = row.child(second);
        } else {
            row = row.child(kui_ui::div(ui).flex_1());
        }
        kinds_grid = kinds_grid.child(row);
        pos += 2;
    }
    kinds_grid
}

fn build_model_detail_fold(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    model: const ReasonModel&,
    steps_list: const ReasonStep[:],
    step_ms_list: const i64[:],
    m_ms: i64,
    fold_amt: f32,
    zh: bool,
) -> kui_ui::El {
    var mini = kui_ui::div(ui).w_full().h(4.0).flex_row().gap(2.0);
    if m_ms > 0 {
        var si: i64 = 0;
        while si < steps_list.len && si < step_ms_list.len {
            let stp = steps_list[si];
            if stp.has_model_id && bytes_eq(stp.model_id, model.id) {
                let sf = max(0.05, (step_ms_list[si] as f32) / m_ms);
                mini = mini.child(
                    kui_ui::div(ui)
                        .flex_grow(sf)
                        .h_full()
                        .rounded(2.0)
                        .bg(kind_color(stp.kind, p)),
                );
            }
            si += 1;
        }
    }

    var meta: u8[..160] = [];
    if zh {
        format(
            meta,
            model.provider,
            " · ",
            effort_label(ui, model.effort),
            " · 输入 ",
            fmt_tok(model.input_tokens),
            " · 输出 ",
            fmt_tok(model.output_tokens),
            " ·",
        );
    } else {
        format(
            meta,
            model.provider,
            " · ",
            effort_label(ui, model.effort),
            " · ",
            fmt_tok(model.input_tokens),
            " in · ",
            fmt_tok(model.output_tokens),
            " out ·",
        );
    }

    var detail_body = kui_ui::div(ui)
        .w_full()
        .pl(30.0)
        .pt(4.0)
        .pb(8.0)
        .flex_col()
        .gap(5.0)
        .child(mini)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .flex_wrap()
                .items_center()
                .gap(4.0)
                .child(
                    kui_ui::text_el(ui, meta)
                        .text_size(11.5)
                        .text_color(p.text),
                )
                .child(rolling_number_el(
                    ui,
                    mcost_eid(base, model.id),
                    model.cost,
                    3,
                    "$",
                    "",
                    11.5,
                    kui_ui::FontWeight.Medium,
                    p.ink,
                )),
        );

    let note_txt, has_note = model_display_note(model, zh);
    if has_note {
        detail_body = detail_body.child(
            kui_ui::text_el(ui, note_txt)
                .text_size(11.5)
                .line_height(16.0)
                .text_color(p.muted),
        );
    }

    kui::pro_fold(ui, mfold_eid(base, model.id), fold_amt, 58.0, detail_body)
}

fn build_models_block(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    rs: const ReasoningSummary&,
    step_ms_list: const i64[:],
    hl: const FocusHighlight&,
    zh: bool,
    rm: bool,
) -> kui_ui::El {
    var models_block = kui_ui::div(ui)
        .w_full()
        .px_pad(16.0)
        .py_pad(8.0)
        .border_t_1()
        .border_color(p.line)
        .flex_col();

    let heights: f32[4] = [3.5, 5.2, 7.0, 9.0];
    var mi: i64 = 0;
    while mi < rs.models.len {
        let mdl = rs.models[mi];
        var m_ms: i64 = 0;
        var si: i64 = 0;
        while si < rs.steps.len && si < step_ms_list.len {
            let stp = rs.steps[si];
            if stp.has_model_id && bytes_eq(stp.model_id, mdl.id) {
                m_ms += step_ms_list[si];
            }
            si += 1;
        }

        let dom_kind = compute_model_dom_kind(rs.steps, step_ms_list, mdl.id);
        let dom_col = kind_color(dom_kind, p);
        let lit = model_matches_hl(rs.steps, mdl.id, hl);
        let lit_bars = effort_lit_bars(mdl.effort);

        var effort_el = kui_ui::div(ui)
            .h(9.0)
            .px_pad(2.0)
            .flex_none()
            .flex_row()
            .items_end()
            .gap(1.5);
        var bi: i64 = 0;
        while bi < 4 {
            let bar_on = bi < lit_bars;
            effort_el = effort_el.child(
                kui_ui::div(ui)
                    .w(2.5)
                    .h(heights[bi])
                    .rounded(0.8)
                    .bg(if bar_on { dom_col } else { p.strong.opacity(0.14) }),
            );
            bi += 1;
        }

        let is_expanded = rs.has_expanded_model && bytes_eq(rs.expanded_model, mdl.id);
        let role_txt = model_display_role(mdl, zh);
        var aria: u8[..160] = [];
        format(
            aria,
            mdl.name,
            ", ",
            role_txt,
            ", ",
            fmt_secs_ms(m_ms),
            ", ",
            effort_label(ui, mdl.effort),
        );

        let model_inner = kui_ui::div(ui)
            .w_full()
            .min_h(32.0)
            .px_pad(6.0)
            .flex_row()
            .items_center()
            .gap(8.0)
            .child(model_logo_tile(ui, mdl.icon, mdl.name, 22.0, p))
            .child(
                kui_ui::text_el(ui, mdl.name)
                    .text_size(13.0)
                    .font_medium()
                    .text_color(p.strong)
                    .whitespace_nowrap()
                    .flex_none(),
            )
            .child(effort_el)
            .child(
                kui_ui::div(ui)
                    .flex_1()
                    .min_w_0()
                    .overflow_hidden()
                    .flex_row()
                    .justify_end()
                    .child(
                        kui_ui::text_el(ui, role_txt)
                            .text_size(12.0)
                            .text_color(p.muted)
                            .truncate(),
                    ),
            )
            .child(
                kui_ui::div(ui)
                    .flex_none()
                    .min_w(34.0)
                    .flex_row()
                    .justify_end()
                    .child(rolling_number_el(
                        ui,
                        mdl_s_eid(base, mdl.id),
                        m_ms / 1000.0,
                        1,
                        "",
                        "s",
                        12.5,
                        kui_ui::FontWeight.Regular,
                        p.ink,
                    )),
            );

        let model_row = rs_tactile(
            ui,
            mdl_eid(base, mdl.id),
            aria,
            6.0,
            if is_expanded { p.chip } else { kgpui::transparent_black() },
            p.chip,
            is_expanded,
            model_inner,
            p,
            rm,
        )
            .ml(-6.0)
            .mr(-6.0)
            .opacity(if lit { 1.0 } else { 0.38 });

        models_block = models_block.child(model_row);

        let fold_amt = kui::pro_phase(ui, mfold_phase_eid(base, mdl.id), is_expanded, 0.22, 0.20);
        if is_expanded || fold_amt > 0.005 {
            let detail_fold = build_model_detail_fold(
                ui,
                p,
                base,
                mdl,
                rs.steps,
                step_ms_list,
                m_ms,
                fold_amt,
                zh,
            );
            models_block = models_block.child(detail_fold);
        }

        mi += 1;
    }

    models_block
}

fn build_footer_block(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    rs: const ReasoningSummary&,
    zh: bool,
    rm: bool,
) -> kui_ui::El {
    var icon_stack = kui_ui::div(ui).flex_row().items_center().gap(3.0);
    let icon_limit = min(4, rs.sources.len);
    var si: i64 = 0;
    while si < icon_limit {
        icon_stack = icon_stack.child(kui::pro_app_tile(ui, rs.sources[si].icon, 18.0));
        si += 1;
    }

    var sources_aria: u8[..48] = [];
    if zh {
        format(sources_aria, "已检索 ", rs.source_count, " 个来源");
    } else {
        format(sources_aria, "Searched ", rs.source_count, " sources");
    }

    let src_ink = if rs.sources_open { p.ink } else { p.text };
    let src_inner = kui_ui::div(ui)
        .h(28.0)
        .px_pad(6.0)
        .flex_row()
        .items_center()
        .gap(8.0)
        .child(icon_stack)
        .child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Searched ", "已检索 "))
                        .text_size(12.5)
                        .text_color(src_ink)
                        .whitespace_nowrap(),
                )
                .child(rolling_number_el(
                    ui,
                    src_cnt_eid(base),
                    rs.source_count as f64,
                    0,
                    "",
                    kui::tr(ui, " sources", " 个来源"),
                    12.5,
                    kui_ui::FontWeight.Medium,
                    src_ink,
                )),
        );

    let src_btn = rs_tactile(
        ui,
        src_btn_eid(base),
        sources_aria,
        6.0,
        if rs.sources_open { p.chip } else { kgpui::transparent_black() },
        p.chip,
        rs.sources_open,
        src_inner,
        p,
        rm,
    )
        .ml(-6.0)
        .mr(-6.0)
        .flex_none();

    let stp_ink = if rs.steps_open { p.ink } else { p.muted };
    let steps_inner = kui_ui::div(ui)
        .h(28.0)
        .px_pad(7.0)
        .flex_row()
        .items_center()
        .gap(5.0)
        .child(kui::pro_icon(ui, kui::ProIcon.List, 14.0, stp_ink))
        .child(rolling_number_el(
            ui,
            steps_cnt_eid(base),
            rs.steps.len as f64,
            0,
            "",
            kui::tr(ui, " steps", " 步"),
            12.0,
            kui_ui::FontWeight.Regular,
            stp_ink,
        ));

    let steps_btn = rs_tactile(
        ui,
        steps_btn_eid(base),
        kui::tr(ui, "Toggle step trace", "展开或收起推理步骤明细"),
        6.0,
        if rs.steps_open { p.chip } else { kgpui::transparent_black() },
        p.chip,
        rs.steps_open,
        steps_inner,
        p,
        rm,
    )
        .flex_none();

    kui_ui::div(ui)
        .w_full()
        .px_pad(16.0)
        .py_pad(9.0)
        .border_t_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .justify_between()
        .gap(10.0)
        .child(src_btn)
        .child(steps_btn)
}

fn build_sources_fold(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    rs: const ReasoningSummary&,
    fold_amt: f32,
    zh: bool,
) -> kui_ui::El {
    var col = kui_ui::div(ui)
        .w_full()
        .px_pad(14.0)
        .pt(6.0)
        .pb(10.0)
        .border_t_1()
        .border_color(p.line)
        .flex_col()
        .gap(2.0);

    var idx: i64 = 0;
    while idx < rs.sources.len {
        let src = rs.sources[idx];
        let det = source_display_detail(src, zh);
        col = col.child(
            kui_ui::div(ui)
                .w_full()
                .h(30.0)
                .px_pad(2.0)
                .flex_row()
                .items_center()
                .gap(8.0)
                .child(kui::pro_app_tile(ui, src.icon, 20.0))
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .overflow_hidden()
                        .child(
                            kui_ui::text_el(ui, src.name)
                                .text_size(12.0)
                                .text_color(p.ink)
                                .truncate(),
                        ),
                )
                .child(
                    kui_ui::div(ui)
                        .flex_none()
                        .child(
                            kui_ui::text_el(ui, det)
                                .text_size(12.0)
                                .text_color(p.muted)
                                .whitespace_nowrap(),
                        ),
                ),
        );
        idx += 1;
    }

    let extra = rs.source_count - rs.sources.len;
    if extra > 0 {
        var more_txt: u8[..48] = [];
        if zh {
            format(more_txt, "+ 其余 ", extra, " 个来源");
        } else {
            format(more_txt, "+ ", extra, " more sources");
        }
        col = col.child(
            kui_ui::div(ui)
                .h(26.0)
                .pl(28.0)
                .flex_row()
                .items_center()
                .child(
                    kui_ui::text_el(ui, more_txt)
                        .text_size(12.0)
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                ),
        );
    }

    let est_rows = rs.sources.len + (if extra > 0 { 1 } else { 0 });
    let est_h = (est_rows as f32) * 30.0 + 14.0;
    kui::pro_fold(ui, sources_fold_eid(base), fold_amt, est_h, col)
}

fn build_steps_fold(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    rs: const ReasoningSummary&,
    step_ms_list: const i64[:],
    is_live: bool,
    fold_amt: f32,
    zh: bool,
) -> kui_ui::El {
    var col = kui_ui::div(ui)
        .w_full()
        .px_pad(14.0)
        .pt(6.0)
        .pb(10.0)
        .border_t_1()
        .border_color(p.line)
        .flex_col()
        .gap(2.0);

    var idx: i64 = 0;
    while idx < rs.steps.len && idx < step_ms_list.len {
        let stp = rs.steps[idx];
        let k_col = kind_color(stp.kind, p);
        let sms = step_ms_list[idx];
        let s_run = stp.running && is_live;
        let lbl = step_display_label(stp, zh);

        let label_el = if s_run {
            kui::pro_shimmer_text(ui, tshim_eid(base, stp.id), lbl, p.ink, p.strong, 12.0, 16.8)
        } else {
            kui_ui::text_el(ui, lbl)
                .text_size(12.0)
                .text_color(p.ink)
                .truncate()
        };

        var row_el = kui_ui::div(ui)
            .w_full()
            .h(30.0)
            .px_pad(2.0)
            .flex_row()
            .items_center()
            .gap(8.0)
            .child(
                kui_ui::div(ui)
                    .size(20.0)
                    .flex_none()
                    .rounded(5.0)
                    .bg(k_col.opacity(0.13))
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(kui::pro_icon(ui, kind_icon(stp.kind), 12.5, k_col)),
            )
            .child(
                kui_ui::div(ui)
                    .flex_1()
                    .min_w_0()
                    .overflow_hidden()
                    .child(label_el),
            );

        if !s_run {
            row_el = row_el.child(kui::pro_check_draw(
                ui,
                rstep_chk_eid(base, stp.id),
                true,
                12.5,
                false,
                p.green,
            ));
        }

        // Per-step 12px model artwork icon at 0.85 opacity (1:1 Rust L1473-1531).
        if stp.has_model_id {
            let m_icon, found_m = find_model_icon_for_step(rs.models, stp.model_id);
            if found_m {
                let art_el, has_art = app_artwork_el(ui, m_icon, 12.0, p);
                if has_art {
                    row_el = row_el.child(
                        kui_ui::div(ui)
                            .flex_none()
                            .opacity(0.85)
                            .child(art_el),
                    );
                }
            }
        }

        row_el = row_el.child(
            kui_ui::div(ui)
                .min_w(34.0)
                .flex_none()
                .flex_row()
                .justify_end()
                .child(rolling_number_el(
                    ui,
                    rstep_ms_eid(base, stp.id),
                    sms / 1000.0,
                    1,
                    "",
                    "s",
                    12.0,
                    kui_ui::FontWeight.Regular,
                    if s_run { p.ink } else { p.muted },
                )),
        );

        col = col.child(row_el);
        idx += 1;
    }

    let est_h = (rs.steps.len as f32) * 31.0 + 14.0;
    kui::pro_fold(ui, steps_fold_eid(base), fold_amt, est_h, col)
}

fn build_empty_card(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    card_bg: kgpui::Hsla,
    card_border: kgpui::Hsla,
) -> kui_ui::El {
    let cta_eid = load_reason_eid(base);
    let cta_lbl = kui::tr(ui, "Load reasoning trace", "加载推理摘要示例");
    let cta_btn = kui_ui::div(ui)
        .id_u64(cta_eid)
        .role(kgpui::Role.Button)
        .aria_label(cta_lbl)
        .tab_index(0)
        .h(28.0)
        .px_pad(10.0)
        .rounded(7.0)
        .bg(p.card)
        .hover_bg(p.chip_hover)
        .border_1()
        .border_color(p.line_strong)
        .cursor_pointer()
        .focus_ring(p.focus)
        .flex_row()
        .items_center()
        .justify_center()
        .child(
            kui_ui::text_el(ui, cta_lbl)
                .text_size(12.5)
                .font_medium()
                .text_color(p.ink)
                .whitespace_nowrap(),
        );

    let empty_body = kui_ui::div(ui)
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
            kui_ui::text_el(ui, kui::tr(ui, "No reasoning steps recorded", "暂无推理记录"))
                .text_size(14.0)
                .font_medium()
                .text_color(p.ink)
                .text_center(),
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
                            "Attach cognitive steps and model telemetry to summarize how an answer was produced.",
                            "传入认知步骤与模型耗用详情，即可在此汇总答案推理全貌。",
                        ),
                    )
                        .text_size(13.0)
                        .line_height(19.0)
                        .text_color(p.muted)
                        .text_center(),
                ),
        )
        .child(kui_ui::div(ui).pt(4.0).child(cta_btn));

    kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(kui::tr(ui, "Reasoning summary", "推理摘要"))
        .w_full()
        .py_pad(12.0)
        .flex_row()
        .justify_center()
        .child(
            kui_ui::div(ui)
                .id_u64(card_eid(base))
                .w_full()
                .max_w(CARD_MAX_W)
                .rounded(12.0)
                .bg(card_bg)
                .border_1()
                .border_color(card_border)
                .shadow(rs_card_shadow(p.dark))
                .overflow_hidden()
                .child(empty_body),
        )
}

// --- Main Render Pipeline (1:1 Rust Parity) ---

fn render(rs: ReasoningSummary&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = is_zh(ui);
    let now = kui_ui::now_secs();
    if rs.started_at_secs < 0.0 || now < rs.started_at_secs {
        rs.started_at_secs = now;
    }

    let base = root_eid(rs.id_str);
    let eid_card = card_eid(base);
    let eid_bar = seg_bar_eid(base);

    let elapsed_s: f32 = max(0.0, (now - rs.started_at_secs) as f32);
    let elapsed_ms: f32 = elapsed_s * 1000.0;
    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1e) } else { p.panel };
    let card_border = if p.dark {
        kgpui::hsla(0.0, 0.0, 1.0, 0.09)
    } else {
        kgpui::hsla(0.0, 0.0, 0.0, 0.06)
    };

    // 1. Measure responsive card & bar widths (desktop 428px -> mobile 390px with ZERO clipping)
    let same_vp = rs.last_viewport_w > 0.5 && abs(rs.last_viewport_w - ui.viewport_w) < 0.5;
    rs.last_viewport_w = ui.viewport_w;
    let meas_card_w = ui.bounds_of(eid_card).size.width;
    let card_w: f32 = if same_vp && meas_card_w > 40.0 {
        min(CARD_MAX_W, min(meas_card_w, ui.viewport_w))
    } else if ui.viewport_w > 40.0 {
        min(CARD_MAX_W, ui.viewport_w)
    } else {
        rs.measured_card_w
    };
    if abs(card_w - rs.measured_card_w) > 1.0 {
        rs.measured_card_w = card_w;
        ui.request_animation_frame();
    }

    let meas_bar_w = ui.bounds_of(eid_bar).size.width;
    let bar_w: f32 = if same_vp && meas_bar_w > 20.0 {
        meas_bar_w
    } else {
        max(40.0, card_w - 34.0)
    };
    if abs(bar_w - rs.measured_bar_w) > 1.0 {
        rs.measured_bar_w = bar_w;
        ui.request_animation_frame();
    }

    // 2. Loading skeleton state (1:1 Rust L626-649)
    if rs.loading {
        if !rm {
            ui.request_animation_frame();
        }
        let phase = frac_f32(elapsed_s / 1.4);
        let skel_w = max(80.0, min(CARD_MAX_W - 32.0, card_w - 34.0));
        return kui_ui::div(ui)
            .id_u64(base)
            .role(kgpui::Role.Group)
            .aria_label(kui::tr(ui, "Reasoning summary", "推理摘要"))
            .w_full()
            .py_pad(12.0)
            .flex_row()
            .justify_center()
            .child(
                kui_ui::div(ui)
                    .id_u64(eid_card)
                    .w_full()
                    .max_w(CARD_MAX_W)
                    .p(16.0)
                    .rounded(12.0)
                    .bg(card_bg)
                    .border_1()
                    .border_color(card_border)
                    .shadow(rs_card_shadow(p.dark))
                    .flex_col()
                    .gap(12.0)
                    .child(kui::pro_skeleton_bar_shimmer(ui, min(190.0, skel_w), 15.0, 4.0, phase))
                    .child(kui::pro_skeleton_bar_shimmer(ui, skel_w, 7.0, 2.0, phase + 0.1))
                    .child(kui::pro_skeleton_bar_shimmer(ui, skel_w, 28.0, 6.0, phase + 0.2))
                    .child(kui::pro_skeleton_bar_shimmer(ui, skel_w, 28.0, 6.0, phase + 0.3)),
            );
    }

    // 3. Empty state with "Load reasoning trace" CTA (1:1 Rust L651-684)
    if rs.empty || rs.steps.len == 0 {
        if ui.was_clicked(load_reason_eid(base)) {
            rs.empty = false;
            rs.steps = default_reason_steps();
            rs.models = default_reason_models();
            rs.sources = default_reason_sources();
            rs.source_count = max(24, rs.sources.len);
            rs.running = true;
            rs.has_estimate_ms = true;
            rs.estimate_ms = 11400;
            rs.started_at_secs = now;
        } else {
            return build_empty_card(ui, p, base, card_bg, card_border);
        }
    }

    // 4. Process clicks & keyboard activation (Enter/Space on focused buttons maps to `was_clicked`)
    var mi: i64 = 0;
    while mi < rs.models.len {
        let mid = rs.models[mi].id;
        if ui.was_clicked(mdl_eid(base, mid)) {
            toggle_model(rs, mid);
            break;
        }
        mi += 1;
    }
    if ui.was_clicked(src_btn_eid(base)) {
        toggle_sources(rs);
    }
    if ui.was_clicked(steps_btn_eid(base)) {
        toggle_steps(rs);
    }

    // 5. Compute live running state & effective step durations (1:1 Rust L686-708)
    var any_step_running = false;
    var si: i64 = 0;
    while si < rs.steps.len {
        if rs.steps[si].running {
            any_step_running = true;
            break;
        }
        si += 1;
    }
    let is_live = rs.running && any_step_running;
    if is_live && !rm {
        ui.request_animation_frame();
    }

    var live_bonus_ms: i64 = 0;
    if is_live && !rm {
        let cyc = (elapsed_ms as i64) % 3200;
        live_bonus_ms = min(1800, max(0, cyc));
    }

    var step_ms_list: i64[..24] = [];
    step_ms_list.resize(rs.steps.len, 0);
    var total_ms_val: i64 = 0;
    si = 0;
    while si < rs.steps.len {
        let eff = effective_step_ms(rs.steps[si], is_live, live_bonus_ms);
        step_ms_list[si] = eff;
        total_ms_val += eff;
        si += 1;
    }
    if total_ms_val < 1 { total_ms_val = 1; }

    var bar_denom_ms = total_ms_val;
    if is_live {
        let est = if rs.has_estimate_ms { rs.estimate_ms } else { total_ms_val + 1800 };
        if est > bar_denom_ms {
            bar_denom_ms = est;
        }
    }

    // 6. Determine active cross-highlight (`hover` takes precedence over `expanded_model`)
    rs.highlight = detect_hover_highlight(rs, ui, base, step_ms_list);
    let active_hl = if rs.highlight.tag != FocusHighlightKind.None {
        rs.highlight
    } else if rs.has_expanded_model {
        FocusHighlight {
            tag: FocusHighlightKind.Model,
            kind: ReasonKind.Plan,
            target_id: rs.expanded_model,
        }
    } else {
        FocusHighlight {}
    };

    // 7. Assemble Header + Cognitive Bar + 2-column Kind Pills (top_block)
    let sweep_phase = frac_f32(elapsed_s / 1.55);
    let header = build_header(ui, p, base, rs.agent_seed, is_live, total_ms_val, zh);
    let seg_bar = build_cognitive_bar(
        ui,
        p,
        base,
        rs.steps,
        step_ms_list,
        total_ms_val,
        bar_denom_ms,
        bar_w,
        is_live,
        sweep_phase,
        active_hl,
        rm,
    );
    let kinds_grid = build_kinds_grid(ui, p, base, rs.steps, step_ms_list, active_hl, bar_w);

    let top_block = kui_ui::div(ui)
        .w_full()
        .px_pad(16.0)
        .py_pad(14.0)
        .flex_col()
        .gap(11.0)
        .child(header)
        .child(seg_bar)
        .child(kinds_grid);

    // 8. Participating models block with 4-bar effort meters & `pro_fold` detail drawers
    let models_block = build_models_block(ui, p, base, rs, step_ms_list, active_hl, zh, rm);

    // 9. Footer & mutually exclusive collapsible Sources / Steps drawers (`pro_fold`)
    let footer_block = build_footer_block(ui, p, base, rs, zh, rm);

    let src_fold_amt = kui::pro_phase(ui, sources_fold_phase_eid(base), rs.sources_open, 0.22, 0.20);
    let stp_fold_amt = kui::pro_phase(ui, steps_fold_phase_eid(base), rs.steps_open, 0.22, 0.20);

    var card = kui_ui::div(ui)
        .id_u64(eid_card)
        .w_full()
        .max_w(CARD_MAX_W)
        .rounded(12.0)
        .bg(card_bg)
        .border_1()
        .border_color(card_border)
        .shadow(rs_card_shadow(p.dark))
        .overflow_hidden()
        .flex_col()
        .child(top_block)
        .child(models_block)
        .child(footer_block);

    if rs.sources_open || src_fold_amt > 0.005 {
        card = card.child(build_sources_fold(ui, p, base, rs, src_fold_amt, zh));
    }
    if rs.steps_open || stp_fold_amt > 0.005 {
        card = card.child(build_steps_fold(
            ui,
            p,
            base,
            rs,
            step_ms_list,
            is_live,
            stp_fold_amt,
            zh,
        ));
    }

    kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(kui::tr(ui, "Reasoning summary", "推理摘要"))
        .w_full()
        .py_pad(12.0)
        .flex_row()
        .justify_center()
        .child(card)
}

// Legacy argument-order compatibility overload.
fn render(ui: kui_ui::Ui&, rs: ReasoningSummary&) -> kui_ui::El {
    render(rs, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: ReasoningSummary[16] = [ReasoningSummary {}; 16];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("reasoning-summary"); }
    var out: u8[..48] = [];
    format(out, "reasoning-summary-", slot);
    out
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let inst .= previews[slot];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        inst = new(sid);
    }
    inst.render(ui)
}

// Backwards-compatible functional entry point.
fn render_reasoning_summary(ui: kui_ui::Ui&, id_name: const u8[:]) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let inst .= previews[slot];
    if kui_ui::begin_demo(ui, id_name) {
        inst = new(id_name);
    }
    inst.render(ui)
}
