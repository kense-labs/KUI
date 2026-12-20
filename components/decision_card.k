// DecisionCard — Structured agent question card docked above a chat composer with numbered keys,
// wireframe Pick tiles, Approval facts, real interactive Editors, and Later fold.
// 1:1 source-level, visual, layout, motion, responsive, keyboard, and interaction pure-K port of:
//   - KUI registry/src/components/decision_card.rs (commit 1bc549e)
//   - KUI apps/story/src/extra_story/affect_pro.rs (L1107-1117)

namespace kui_decision_card;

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
import primitives.editor;
import primitives.clipboard;
import primitives.pro_icons;
import primitives.brand_mark;
import components.pro_chrome;

// --- Constants & Capacity Limits ---

const MAX_DECISIONS: i64 = 8;
const MAX_OPTIONS: i64 = 6;
const MAX_FACTS: i64 = 6;
const MAX_EVENTS: i64 = 24;

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:decision_card:slot0",  "demo:decision_card:slot1",
    "demo:decision_card:slot2",  "demo:decision_card:slot3",
    "demo:decision_card:slot4",  "demo:decision_card:slot5",
    "demo:decision_card:slot6",  "demo:decision_card:slot7",
    "demo:decision_card:slot8",  "demo:decision_card:slot9",
    "demo:decision_card:slot10", "demo:decision_card:slot11",
    "demo:decision_card:slot12", "demo:decision_card:slot13",
    "demo:decision_card:slot14", "demo:decision_card:slot15",
];

// --- ElementId Helpers (matching pro_eid(&self.id, ...) in decision_card.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn root_eid(id_str: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id_str.len > 0 { id_str } else { "decision-card" })
}

fn width_sensor_eid(base: u64) -> u64 { eid_key(base, "dc-width-sensor") }
fn loading_eid(base: u64) -> u64 { eid_key(base, "dc-loading") }
fn empty_eid(base: u64) -> u64 { eid_key(base, "dc-empty") }
fn orch_status_eid(base: u64) -> u64 { eid_key(base, "dc-orch-status") }
fn reset_btn_eid(base: u64) -> u64 { eid_key(base, "dc-reset") }
fn folded_dock_eid(base: u64) -> u64 { eid_key(base, "folded-dock") }
fn folded_dock_phase_eid(base: u64) -> u64 { eid_key(base, "folded-dock-ph") }
fn open_dock_eid(base: u64) -> u64 { eid_key(base, "open-dock") }
fn open_dock_phase_eid(base: u64) -> u64 { eid_key(base, "open-dock-ph") }
fn show_folded_btn_eid(base: u64) -> u64 { eid_key(base, "show-folded-btn") }
fn task_lbl_eid(base: u64) -> u64 { eid_key(base, "dc-task-lbl") }
fn prev_btn_eid(base: u64) -> u64 { eid_key(base, "dc-prev") }
fn page_lbl_eid(base: u64) -> u64 { eid_key(base, "dc-page-lbl") }
fn next_btn_eid(base: u64) -> u64 { eid_key(base, "dc-next") }
fn later_btn_eid(base: u64) -> u64 { eid_key(base, "dc-later") }
fn step_eid(base: u64) -> u64 { eid_key(base, "dc-step") }
fn own_row_eid(base: u64) -> u64 { eid_key(base, "own-row") }
fn own_editor_eid(base: u64) -> u64 { eid_key(base, "own-editor") }
fn own_send_btn_eid(base: u64) -> u64 { eid_key(base, "own-send-btn") }
fn composer_box_eid(base: u64) -> u64 { eid_key(base, "composer-box") }
fn composer_editor_eid(base: u64) -> u64 { eid_key(base, "composer-editor") }
fn composer_send_eid(base: u64) -> u64 { eid_key(base, "composer-send") }
fn mode_trigger_eid(base: u64) -> u64 { eid_key(base, "dc-mode-trigger") }
fn mode_lbl_eid(base: u64) -> u64 { eid_key(base, "dc-mode-lbl") }
fn mode_pop_eid(base: u64) -> u64 { eid_key(base, "dc-mode-pop") }
fn mode_menu_eid(base: u64) -> u64 { eid_key(base, "dc-mode-menu") }
fn model_trigger_eid(base: u64) -> u64 { eid_key(base, "dc-model-trigger") }
fn model_lbl_eid(base: u64) -> u64 { eid_key(base, "dc-model-lbl") }
fn model_pop_eid(base: u64) -> u64 { eid_key(base, "dc-model-pop") }
fn model_menu_eid(base: u64) -> u64 { eid_key(base, "dc-model-menu") }
fn toast_eid(base: u64) -> u64 { eid_key(base, "dc-toast") }

fn opt_row_eid(base: u64, idx: i64) -> u64 { eid_key(base, str("opt-", idx)) }
fn opt_tile_eid(base: u64, idx: i64) -> u64 { eid_key(base, str("tile-", idx)) }
fn mode_opt_eid(base: u64, idx: i64) -> u64 { eid_key(base, str("dc-mode-opt-", idx)) }
fn mode_chk_eid(base: u64, idx: i64) -> u64 { eid_key(base, str("dc-mode-chk-", idx)) }
fn model_opt_eid(base: u64, idx: i64) -> u64 { eid_key(base, str("dc-model-opt-", idx)) }
fn model_chk_eid(base: u64, idx: i64) -> u64 { eid_key(base, str("dc-model-chk-", idx)) }

// --- UTF-8 Safe Bounded Buffer & Utility Helpers ---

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

fn is_ascii_ws(ch: u8) -> bool {
    ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r'
}

fn trim_slice(src: const u8[:]) -> const u8[:] {
    var lo: i64 = 0;
    var hi: i64 = src.len;
    while lo < hi && is_ascii_ws(src[lo]) { lo += 1; }
    while hi > lo && is_ascii_ws(src[hi - 1]) { hi -= 1; }
    src[lo..hi]
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn frac_f32(val: f32) -> f32 {
    let f = val - (floor(val as f64) as f32);
    if f < 0.0 { f + 1.0 } else { f }
}

fn pt_in_bounds(b: kui_ui::Bounds, x: f32, y: f32) -> bool {
    b.size.width > 0.0
        && b.size.height > 0.0
        && x >= b.origin.x
        && x <= b.origin.x + b.size.width
        && y >= b.origin.y
        && y <= b.origin.y + b.size.height
}

fn dc_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.045), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

// --- Public Data Types, Enums, Constructors & Builders (1:1 Rust Parity) ---

// Presentation mode of an individual `DecisionPrompt` in `DecisionCard`.
enum DecisionKind {
    Choice,
    Pick,
    Approval,
}

// Miniature wireframe artwork preset for `DecisionKind.Pick` tiles.
enum DecisionTileWireframe {
    Columns,
    Matrix,
    Slider,
}

// Option selectable by click or number key inside a `DecisionPrompt`.
struct DecisionOption {
    id: u8[..32] = [],
    title: u8[..64] = [],
    title_zh: u8[..64] = [],
    summary: u8[..128] = [],
    summary_zh: u8[..128] = [],
    has_summary: bool = false,
    recommended: bool = false,
    wireframe: DecisionTileWireframe = DecisionTileWireframe.Columns,
}

fn option_new(id: const u8[:], title: const u8[:]) -> DecisionOption {
    DecisionOption {
        id: buf32(id),
        title: buf64(title),
        ..
    }
}

fn with_summary(opt: DecisionOption, summary: const u8[:]) -> DecisionOption {
    var out = opt;
    out.summary = buf128(summary);
    out.has_summary = summary.len > 0;
    out
}

fn with_recommended(opt: DecisionOption, recommended: bool) -> DecisionOption {
    var out = opt;
    out.recommended = recommended;
    out
}

fn with_wireframe(opt: DecisionOption, wireframe: DecisionTileWireframe) -> DecisionOption {
    var out = opt;
    out.wireframe = wireframe;
    out
}

fn with_title_zh(opt: DecisionOption, title_zh: const u8[:]) -> DecisionOption {
    var out = opt;
    out.title_zh = buf64(title_zh);
    out
}

fn with_summary_zh(opt: DecisionOption, summary_zh: const u8[:]) -> DecisionOption {
    var out = opt;
    out.summary_zh = buf128(summary_zh);
    out
}

// Key-value fact row displayed inside `DecisionKind.Approval` decisions.
struct DecisionFact {
    label: u8[..32] = [],
    label_zh: u8[..32] = [],
    value: u8[..96] = [],
    value_zh: u8[..96] = [],
}

fn fact_new(label: const u8[:], value: const u8[:]) -> DecisionFact {
    DecisionFact {
        label: buf32(label),
        value: buf96(value),
        ..
    }
}

fn with_label_zh(fact: DecisionFact, label_zh: const u8[:]) -> DecisionFact {
    var out = fact;
    out.label_zh = buf32(label_zh);
    out
}

fn with_value_zh(fact: DecisionFact, value_zh: const u8[:]) -> DecisionFact {
    var out = fact;
    out.value_zh = buf96(value_zh);
    out
}

// Open question queued in `DecisionCard`.
struct DecisionPrompt {
    id: u8[..32] = [],
    task: u8[..64] = [],
    task_zh: u8[..64] = [],
    question: u8[..128] = [],
    question_zh: u8[..128] = [],
    kind: DecisionKind = DecisionKind.Choice,
    options: DecisionOption[..6] = [],
    facts: DecisionFact[..6] = [],
}

fn prompt_new(id: const u8[:], task: const u8[:], question: const u8[:]) -> DecisionPrompt {
    DecisionPrompt {
        id: buf32(id),
        task: buf64(task),
        question: buf128(question),
        kind: DecisionKind.Choice,
        ..
    }
}

fn with_kind(prompt: DecisionPrompt, kind: DecisionKind) -> DecisionPrompt {
    var out = prompt;
    out.kind = kind;
    out
}

fn with_options(prompt: DecisionPrompt, options: const DecisionOption[:]) -> DecisionPrompt {
    var out = prompt;
    out.options.resize(0);
    var idx: i64 = 0;
    let stop = min(options.len, MAX_OPTIONS);
    while idx < stop {
        out.options.push(options[idx]);
        idx += 1;
    }
    out
}

fn with_facts(prompt: DecisionPrompt, facts: const DecisionFact[:]) -> DecisionPrompt {
    var out = prompt;
    out.facts.resize(0);
    var idx: i64 = 0;
    let stop = min(facts.len, MAX_FACTS);
    while idx < stop {
        out.facts.push(facts[idx]);
        idx += 1;
    }
    out
}

fn with_task_zh(prompt: DecisionPrompt, task_zh: const u8[:]) -> DecisionPrompt {
    var out = prompt;
    out.task_zh = buf64(task_zh);
    out
}

fn with_question_zh(prompt: DecisionPrompt, question_zh: const u8[:]) -> DecisionPrompt {
    var out = prompt;
    out.question_zh = buf128(question_zh);
    out
}

// Answer payload returned when a `DecisionPrompt` is resolved.
enum DecisionAnswer {
    Option {
        id: u8[..32],
    },
    Approve,
    Decline,
    Custom {
        text: u8[..256],
    },
}

fn answer_option(opt_id: const u8[:]) -> DecisionAnswer {
    DecisionAnswer.Option { id: buf32(opt_id) }
}

fn answer_approve() -> DecisionAnswer {
    DecisionAnswer.Approve
}

fn answer_decline() -> DecisionAnswer {
    DecisionAnswer.Decline
}

fn answer_custom(text: const u8[:]) -> DecisionAnswer {
    DecisionAnswer.Custom { text: buf256(text) }
}

// Events emitted by `DecisionCard` with full typed payloads.
enum DecisionCardEvent {
    Decided {
        id: u8[..32],
        answer: DecisionAnswer,
    },
    FoldedChanged {
        folded: bool,
    },
    PageChanged {
        index: i64,
    },
    ComposerSubmitted {
        text: u8[..256],
    },
    Reset,
}

// Default 3-variant queue matching `decision_card.rs:203-252` (`Choice`, `Pick`, `Approval` w/ empty options).
fn default_decisions() -> DecisionPrompt[..8] {
    var list: DecisionPrompt[..8] = [];

    // 0: Choice
    var o0: DecisionOption[..6] = [];
    o0.push(
        option_new("kafka", "Kafka")
            .with_summary("A durable log – a day of events to replay after a bad deploy")
            .with_summary_zh("持久化日志 —— 异常发布后可重放整日事件")
            .with_recommended(true),
    );
    o0.push(
        option_new("sqs", "SQS")
            .with_summary("Managed, nothing to run – but no replay")
            .with_summary_zh("全托管免运维 —— 但不支持事件重放"),
    );
    o0.push(
        option_new("pg", "Postgres queue")
            .with_title_zh("Postgres 队列")
            .with_summary("The database you already have – won't keep up with the bursts")
            .with_summary_zh("复用现有数据库 —— 难以扛住突发流量峰值"),
    );
    o0.push(
        option_new("redis", "Redis Streams")
            .with_summary("Sub-millisecond fan-out – memory-capped retention")
            .with_summary_zh("亚毫秒级扇出 —— 保留时长受内存上限约束"),
    );
    list.push(
        prompt_new("queue", "Ingest pipeline", "Which queue should the ingest service use?")
            .with_task_zh("数据采集流水线")
            .with_question_zh("数据采集服务应当采用哪种消息队列？")
            .with_kind(DecisionKind.Choice)
            .with_options(o0),
    );

    // 1: Pick (wireframe tiles)
    var o1: DecisionOption[..6] = [];
    o1.push(
        option_new("columns", "Three columns")
            .with_title_zh("三列卡片")
            .with_summary("Side-by-side Free, Pro, and Team cards")
            .with_summary_zh("并排展示 Free、Pro 与 Team 卡片")
            .with_recommended(true)
            .with_wireframe(DecisionTileWireframe.Columns),
    );
    o1.push(
        option_new("matrix", "Feature matrix")
            .with_title_zh("功能矩阵")
            .with_summary("Sticky tier headers with grouped rows")
            .with_summary_zh("吸顶方案表头与分组能力对比")
            .with_wireframe(DecisionTileWireframe.Matrix),
    );
    o1.push(
        option_new("slider", "Seat slider")
            .with_title_zh("席位滑块")
            .with_summary("Live seat scrubber with annual savings callout")
            .with_summary_zh("实时席位滑块与年付折扣提示")
            .with_wireframe(DecisionTileWireframe.Slider),
    );
    list.push(
        prompt_new("layout", "Pricing page", "Which layout should the plan comparison section use?")
            .with_task_zh("定价对比页")
            .with_question_zh("套餐对比区块应当采用哪种版式？")
            .with_kind(DecisionKind.Pick)
            .with_options(o1),
    );

    // 2: Approval (empty options -> synthesized dynamically via `effective_options`)
    var f2: DecisionFact[..6] = [];
    f2.push(
        fact_new("Service", "ingest-worker · 6 replicas")
            .with_label_zh("服务")
            .with_value_zh("ingest-worker · 6 副本"),
    );
    f2.push(
        fact_new("Checks", "142 unit + staging smoke green")
            .with_label_zh("检查项")
            .with_value_zh("142 单测 + 预发冒烟全部通过"),
    );
    f2.push(
        fact_new("Rollback", "Auto-revert if 5xx exceeds 1% in 10m")
            .with_label_zh("回滚策略")
            .with_value_zh("10 分钟内 5xx 超 1% 自动回滚"),
    );
    list.push(
        prompt_new("deploy", "Production release", "Deploy ingest-worker v2.4.0 to us-east-1?")
            .with_task_zh("生产环境发布")
            .with_question_zh("是否将 ingest-worker v2.4.0 部署至生产可用区 us-east-1？")
            .with_kind(DecisionKind.Approval)
            .with_facts(f2),
    );

    list
}

// Synthesize Approve / Decline when an Approval prompt provides empty options (matching `decision_card.rs:531-550`).
fn effective_options(prompt: const DecisionPrompt&, zh: bool) -> DecisionOption[..6] {
    if prompt.kind == DecisionKind.Approval && prompt.options.len == 0 {
        var out: DecisionOption[..6] = [];
        out.push(
            option_new("approve", if zh { "批准发布" } else { "Approve" })
                .with_title_zh("批准发布")
                .with_summary(if zh {
                    "滚动部署至 6 个副本并开启金丝雀健康检查"
                } else {
                    "Roll out across 6 replicas with automatic canary check"
                })
                .with_summary_zh("滚动部署至 6 个副本并开启金丝雀健康检查")
                .with_recommended(true),
        );
        out.push(
            option_new("decline", if zh { "暂缓发布" } else { "Decline" })
                .with_title_zh("暂缓发布")
                .with_summary(if zh {
                    "保留在预发环境等待人工复核"
                } else {
                    "Hold the release on staging for manual review"
                })
                .with_summary_zh("保留在预发环境等待人工复核"),
        );
        return out;
    }
    prompt.options
}

fn effective_options(prompt: const DecisionPrompt&) -> DecisionOption[..6] {
    effective_options(prompt, kui::ui_language() == kui::UiLanguage.Chinese)
}

// --- Stateful Component Struct & Public Methods (1:1 Rust Parity) ---

struct DecisionCard {
    id_str: u8[..48] = [],
    decisions: DecisionPrompt[..8] = [],
    initial_decisions: DecisionPrompt[..8] = [],
    cursor: i64 = 0,
    highlighted_opt: i64 = 0,
    folded: bool = false,
    allow_own: bool = true,
    composer_chrome: bool = true,
    mode_menu_open: bool = false,
    composer_mode_idx: i64 = 0,
    model_menu_open: bool = false,
    composer_model_idx: i64 = 0,
    own_editor: kui::Editor = kui::Editor { id: 0, .. },
    own_focused: bool = false,
    composer_editor: kui::Editor = kui::Editor { id: 0, .. },
    composer_focused: bool = false,
    boot_secs: f64 = -1.0,
    step_serial: i64 = 0,
    measured_width: f32 = 600.0,
    last_viewport_w: f32 = 0.0,
    toast_msg: u8[..160] = [],
    has_toast: bool = false,
    toast_timer: kui::ProToastTimer = kui::ProToastTimer {},
    loading: bool = false,
    empty: bool = false,
    last_prompt: DecisionPrompt = DecisionPrompt {},
    has_last_prompt: bool = false,
    last_open_count: i64 = 1,
    events: DecisionCardEvent[..24] = [],
}

fn new(id: const u8[:] = "decision-card") -> DecisionCard {
    let sid = buf48(if id.len > 0 { id } else { "decision-card" });
    let base = root_eid(sid);
    let initial = default_decisions();

    var own_ed = kui::editor_new("decision-card-own", kui::InputMode.Single, "Other — type your own…");
    own_ed.id = own_editor_eid(base);
    var comp_ed = kui::editor_new("decision-card-composer", kui::InputMode.Multi, "Ask a follow-up or steer the running agents…");
    comp_ed.id = composer_editor_eid(base);

    DecisionCard {
        id_str: sid,
        decisions: initial,
        initial_decisions: initial,
        cursor: 0,
        highlighted_opt: 0,
        folded: false,
        allow_own: true,
        composer_chrome: true,
        mode_menu_open: false,
        composer_mode_idx: 0,
        model_menu_open: false,
        composer_model_idx: 0,
        own_editor: own_ed,
        own_focused: false,
        composer_editor: comp_ed,
        composer_focused: false,
        boot_secs: -1.0,
        step_serial: 0,
        measured_width: 600.0,
        last_viewport_w: 0.0,
        toast_msg: [],
        has_toast: false,
        toast_timer: kui::ProToastTimer {},
        loading: false,
        empty: false,
        last_prompt: if initial.len > 0 { initial[0] } else { DecisionPrompt {} },
        has_last_prompt: initial.len > 0,
        last_open_count: max(1, initial.len),
        events: [],
    }
}

fn with_decisions(st: DecisionCard, decisions: const DecisionPrompt[:]) -> DecisionCard {
    var out = st;
    out.decisions.resize(0);
    out.initial_decisions.resize(0);
    var idx: i64 = 0;
    let stop = min(decisions.len, MAX_DECISIONS);
    while idx < stop {
        out.decisions.push(decisions[idx]);
        out.initial_decisions.push(decisions[idx]);
        idx += 1;
    }
    out.cursor = 0;
    out.highlighted_opt = 0;
    out.has_last_prompt = out.decisions.len > 0;
    if out.decisions.len > 0 {
        out.last_prompt = out.decisions[0];
        out.last_open_count = out.decisions.len;
    }
    out
}

fn with_folded(st: DecisionCard, folded: bool) -> DecisionCard {
    var out = st;
    out.folded = folded;
    out
}

fn with_allow_own(st: DecisionCard, allow_own: bool) -> DecisionCard {
    var out = st;
    out.allow_own = allow_own;
    out
}

fn with_composer_chrome(st: DecisionCard, composer_chrome: bool) -> DecisionCard {
    var out = st;
    out.composer_chrome = composer_chrome;
    out
}

fn with_loading(st: DecisionCard, loading: bool) -> DecisionCard {
    var out = st;
    out.loading = loading;
    out
}

fn with_empty(st: DecisionCard, empty: bool) -> DecisionCard {
    var out = st;
    out.empty = empty;
    out
}

fn remaining_count(st: const DecisionCard&) -> i64 {
    st.decisions.len
}

fn is_folded(st: const DecisionCard&) -> bool {
    st.folded
}

fn push_event(st: DecisionCard&, ev: DecisionCardEvent) {
    if st.events.len >= MAX_EVENTS {
        var idx: i64 = 1;
        while idx < st.events.len {
            st.events[idx - 1] = st.events[idx];
            idx += 1;
        }
        st.events[st.events.len - 1] = ev;
    } else {
        st.events.push(ev);
    }
}

fn events(st: const DecisionCard&) -> const DecisionCardEvent[:] {
    st.events
}

fn drain_events(st: DecisionCard&) -> DecisionCardEvent[..24] {
    let out = st.events;
    st.events.resize(0);
    out
}

fn trigger_toast(st: DecisionCard&, message: const u8[:]) {
    st.toast_msg = buf160(message);
    st.has_toast = message.len > 0;
    st.toast_timer = kui::ProToastTimer {
        started: kui_ui::now_secs(),
        paused: 0.0,
        hover_start: -1.0,
    };
}

fn remove_decision_at(st: DecisionCard&, idx: i64) -> DecisionPrompt {
    let removed = st.decisions[idx];
    var next_list: DecisionPrompt[..8] = [];
    var i: i64 = 0;
    while i < st.decisions.len {
        if i != idx {
            next_list.push(st.decisions[i]);
        }
        i += 1;
    }
    st.decisions = next_list;
    removed
}

fn submit_answer(st: DecisionCard&, answer: DecisionAnswer, zh: bool) {
    if st.decisions.len == 0 {
        return;
    }
    let idx = min(max(0, st.cursor), st.decisions.len - 1);
    let removed = remove_decision_at(st, idx);
    st.last_prompt = removed;
    st.has_last_prompt = true;
    if st.cursor >= st.decisions.len && st.decisions.len > 0 {
        st.cursor = st.decisions.len - 1;
    }
    if st.decisions.len > 0 {
        st.last_open_count = st.decisions.len;
    }
    st.highlighted_opt = 0;
    st.step_serial += 1;

    kui::set_text(st.own_editor, "");

    var msg_buf: u8[..160] = [];
    match answer {
        Option opt_ans => {
            let prefix = if zh { "已选择: " } else { "Answered: " };
            msg_buf.append(prefix);
            let rem = 160 - msg_buf.len;
            let take = utf8_clip(opt_ans.id, rem);
            if take > 0 { msg_buf.append(opt_ans.id[0..take]); }
        },
        Approve => {
            msg_buf.append(if zh { "已批准发布" } else { "Approved release" });
        },
        Decline => {
            msg_buf.append(if zh { "已暂缓发布" } else { "Declined release" });
        },
        Custom custom_ans => {
            let prefix = if zh { "已发送: " } else { "Sent: " };
            msg_buf.append(prefix);
            let rem = 160 - msg_buf.len;
            let take = utf8_clip(custom_ans.text, rem);
            if take > 0 { msg_buf.append(custom_ans.text[0..take]); }
        },
    }
    trigger_toast(st, msg_buf);

    push_event(st, DecisionCardEvent.Decided {
        id: removed.id,
        answer: answer,
    });
}

fn submit_answer(st: DecisionCard&, answer: DecisionAnswer) {
    submit_answer(st, answer, kui::ui_language() == kui::UiLanguage.Chinese);
}

fn submit_composer_text(st: DecisionCard&, text: const u8[:], zh: bool) {
    let trimmed = trim_slice(text);
    if trimmed.len == 0 {
        return;
    }
    kui::set_text(st.composer_editor, "");
    trigger_toast(st, if zh { "已向编排智能体发送消息" } else { "Message sent to orchestrator" });
    push_event(st, DecisionCardEvent.ComposerSubmitted { text: buf256(trimmed) });
}

fn set_folded(st: DecisionCard&, folded: bool) {
    if st.folded != folded {
        st.folded = folded;
        push_event(st, DecisionCardEvent.FoldedChanged { folded: folded });
    }
}

fn reset(st: DecisionCard&) {
    st.decisions = st.initial_decisions;
    st.cursor = 0;
    st.highlighted_opt = 0;
    st.folded = false;
    st.step_serial += 1;
    st.has_last_prompt = st.decisions.len > 0;
    if st.decisions.len > 0 {
        st.last_prompt = st.decisions[0];
        st.last_open_count = st.decisions.len;
    }
    push_event(st, DecisionCardEvent.Reset);
}

fn step_page(st: DecisionCard&, delta: i64) {
    let n = st.decisions.len;
    if n <= 1 {
        return;
    }
    let cur = min(max(0, st.cursor), n - 1);
    var next = (cur + delta) % n;
    if next < 0 {
        next += n;
    }
    if next != st.cursor {
        st.cursor = next;
        st.highlighted_opt = 0;
        st.step_serial += if delta >= 0 { 1 } else { -1 };
        push_event(st, DecisionCardEvent.PageChanged { index: next });
    }
}

// --- Localization Helpers (matching `decision_card.rs:848-875` + optional `*_zh`) ---

fn localized_task(prompt: const DecisionPrompt&, zh: bool) -> const u8[:] {
    if !zh {
        return prompt.task;
    }
    if prompt.task_zh.len > 0 {
        return prompt.task_zh;
    }
    if prompt.task == "Ingest pipeline" { return "数据采集流水线"; }
    if prompt.task == "Pricing page" { return "定价对比页"; }
    if prompt.task == "Production release" { return "生产环境发布"; }
    prompt.task
}

fn localized_question(prompt: const DecisionPrompt&, zh: bool) -> const u8[:] {
    if !zh {
        return prompt.question;
    }
    if prompt.question_zh.len > 0 {
        return prompt.question_zh;
    }
    if prompt.question == "Which queue should the ingest service use?" {
        return "数据采集服务应当采用哪种消息队列？";
    }
    if prompt.question == "Which layout should the plan comparison section use?" {
        return "套餐对比区块应当采用哪种版式？";
    }
    if prompt.question == "Deploy ingest-worker v2.4.0 to us-east-1?" {
        return "是否将 ingest-worker v2.4.0 部署至生产可用区 us-east-1？";
    }
    prompt.question
}

fn localized_opt_title(opt: const DecisionOption&, zh: bool) -> const u8[:] {
    if zh && opt.title_zh.len > 0 {
        return opt.title_zh;
    }
    opt.title
}

fn localized_opt_summary(opt: const DecisionOption&, zh: bool) -> const u8[:] {
    if zh && opt.summary_zh.len > 0 {
        return opt.summary_zh;
    }
    opt.summary
}

fn localized_fact_label(fact: const DecisionFact&, zh: bool) -> const u8[:] {
    if zh && fact.label_zh.len > 0 {
        return fact.label_zh;
    }
    fact.label
}

fn localized_fact_value(fact: const DecisionFact&, zh: bool) -> const u8[:] {
    if zh && fact.value_zh.len > 0 {
        return fact.value_zh;
    }
    fact.value
}

// --- Keyboard, Focus, Hover & Click Interaction Logic ---

fn is_card_focused(ui: const kui_ui::Ui&, base: u64) -> bool {
    let f = ui.focused_eid;
    if f == 0 { return false; }
    if f == base
        || f == reset_btn_eid(base)
        || f == show_folded_btn_eid(base)
        || f == prev_btn_eid(base)
        || f == next_btn_eid(base)
        || f == later_btn_eid(base)
        || f == own_row_eid(base)
        || f == own_editor_eid(base)
        || f == own_send_btn_eid(base)
        || f == composer_box_eid(base)
        || f == composer_editor_eid(base)
        || f == composer_send_eid(base)
        || f == mode_trigger_eid(base)
        || f == model_trigger_eid(base)
    {
        return true;
    }
    var idx: i64 = 0;
    while idx < MAX_OPTIONS {
        if f == opt_row_eid(base, idx) || f == opt_tile_eid(base, idx) {
            return true;
        }
        idx += 1;
    }
    var mi: i64 = 0;
    while mi < 3 {
        if f == mode_opt_eid(base, mi) || f == model_opt_eid(base, mi) {
            return true;
        }
        mi += 1;
    }
    false
}

fn update_interactions(st: DecisionCard&, ui: kui_ui::Ui&, base: u64, zh: bool) {
    let own_ed_id = own_editor_eid(base);
    let comp_ed_id = composer_editor_eid(base);
    if st.own_editor.id != own_ed_id {
        st.own_editor.id = own_ed_id;
    }
    st.own_editor.mode = kui::InputMode.Single;
    if st.composer_editor.id != comp_ed_id {
        st.composer_editor.id = comp_ed_id;
    }
    st.composer_editor.mode = kui::InputMode.Multi;

    // Scan frame events for mouse-down (click-outside dismissal) and key-down shortcuts.
    var has_mouse_down = false;
    var md_x: f32 = 0.0;
    var md_y: f32 = 0.0;
    var has_escape = false;
    var has_up = false;
    var has_down = false;
    var has_left = false;
    var has_right = false;
    var has_activate = false;
    var digit_key: i64 = 0;

    var ei: i64 = 0;
    while ei < ui.events.len {
        let ev = ui.events[ei];
        if ev.kind == kui_ui::UiEventKind.MouseDown && ev.button == 1 {
            has_mouse_down = true;
            md_x = ev.x;
            md_y = ev.y;
        } else if ev.kind == kui_ui::UiEventKind.KeyDown {
            let kname = ui.event_key_name(ev);
            if kname == "Escape" {
                has_escape = true;
            } else if kname == "Up" || kname == "ArrowUp" {
                has_up = true;
            } else if kname == "Down" || kname == "ArrowDown" {
                has_down = true;
            } else if kname == "Left" || kname == "ArrowLeft" {
                has_left = true;
            } else if kname == "Right" || kname == "ArrowRight" {
                has_right = true;
            } else if kname == "Return" || kname == "Enter" || kname == "Space" || kname == " " {
                has_activate = true;
            } else if kname == "1" {
                digit_key = 1;
            } else if kname == "2" {
                digit_key = 2;
            } else if kname == "3" {
                digit_key = 3;
            } else if kname == "4" {
                digit_key = 4;
            } else if kname == "5" {
                digit_key = 5;
            }
        }
        ei += 1;
    }

    var handled_action = false;

    // 1. Escape closes Mode/Model popovers first (`decision_card.rs:1867-1873`).
    if has_escape && (st.mode_menu_open || st.model_menu_open) {
        st.mode_menu_open = false;
        st.model_menu_open = false;
        handled_action = true;
    }

    // 2. Click-outside dismissal for open Mode/Model popovers (`decision_card.rs:1859-1865`).
    if has_mouse_down {
        if st.mode_menu_open {
            let in_trig = pt_in_bounds(ui.bounds_of(mode_trigger_eid(base)), md_x, md_y);
            let in_menu = pt_in_bounds(ui.bounds_of(mode_menu_eid(base)), md_x, md_y);
            if !in_trig && !in_menu {
                st.mode_menu_open = false;
            }
        }
        if st.model_menu_open {
            let in_trig = pt_in_bounds(ui.bounds_of(model_trigger_eid(base)), md_x, md_y);
            let in_menu = pt_in_bounds(ui.bounds_of(model_menu_eid(base)), md_x, md_y);
            if !in_trig && !in_menu {
                st.model_menu_open = false;
            }
        }
    }

    // 3. Mode & Model menu trigger and item clicks.
    if st.composer_chrome {
        if ui.was_clicked(mode_trigger_eid(base)) {
            st.mode_menu_open = !st.mode_menu_open;
            if st.mode_menu_open { st.model_menu_open = false; }
            handled_action = true;
        }
        if ui.was_clicked(model_trigger_eid(base)) {
            st.model_menu_open = !st.model_menu_open;
            if st.model_menu_open { st.mode_menu_open = false; }
            handled_action = true;
        }
        var mi: i64 = 0;
        while mi < 3 {
            if ui.was_clicked(mode_opt_eid(base, mi)) {
                st.composer_mode_idx = mi;
                st.mode_menu_open = false;
                handled_action = true;
            }
            if ui.was_clicked(model_opt_eid(base, mi)) {
                st.composer_model_idx = mi;
                st.model_menu_open = false;
                handled_action = true;
            }
            mi += 1;
        }
    }

    // 4. Clicking own-row wrapper focuses the real `own_editor`.
    if st.allow_own && !st.folded && st.decisions.len > 0 {
        if ui.was_clicked(own_row_eid(base)) && !ui.was_clicked(own_send_btn_eid(base)) {
            ui.set_focus(own_ed_id, false);
            handled_action = true;
        }
    }
    if st.composer_chrome {
        if ui.was_clicked(composer_box_eid(base))
            && !ui.was_clicked(mode_trigger_eid(base))
            && !ui.was_clicked(model_trigger_eid(base))
            && !ui.was_clicked(composer_send_eid(base))
        {
            ui.set_focus(comp_ed_id, false);
            handled_action = true;
        }
    }

    // 5. Process real `own_editor` and `composer_editor` input when focused.
    if st.allow_own && !st.folded && st.decisions.len > 0 && ui.is_focused(own_ed_id) {
        let own_ev = kui::edit_input(st.own_editor, ui);
        match own_ev {
            Submitted => {
                let trimmed = trim_slice(kui::text_value(st.own_editor));
                if trimmed.len > 0 {
                    submit_answer(st, answer_custom(trimmed), zh);
                    ui.set_focus(base, true);
                }
                handled_action = true;
            },
            Cancelled => {
                if !handled_action {
                    ui.set_focus(base, true);
                }
                handled_action = true;
            },
            Changed => {
                handled_action = true;
            },
            _ => {},
        }
    }

    if st.composer_chrome && ui.is_focused(comp_ed_id) {
        let comp_ev = kui::edit_input(st.composer_editor, ui, false, true);
        match comp_ev {
            Submitted => {
                let trimmed = trim_slice(kui::text_value(st.composer_editor));
                if trimmed.len > 0 {
                    submit_composer_text(st, trimmed, zh);
                }
                handled_action = true;
            },
            Cancelled => {
                if !handled_action {
                    ui.set_focus(base, true);
                }
                handled_action = true;
            },
            Changed => {
                handled_action = true;
            },
            _ => {},
        }
    }

    // Sync live editor focus flags after editor input handling.
    st.own_focused = st.allow_own && !st.folded && st.decisions.len > 0 && ui.is_focused(own_ed_id);
    st.composer_focused = st.composer_chrome && ui.is_focused(comp_ed_id);

    // 6. Card action button clicks (Reset, Later, Show, Prev, Next).
    if ui.was_clicked(reset_btn_eid(base)) {
        reset(st);
        handled_action = true;
    }
    if ui.was_clicked(later_btn_eid(base)) {
        set_folded(st, true);
        st.mode_menu_open = false;
        st.model_menu_open = false;
        handled_action = true;
    }
    if ui.was_clicked(show_folded_btn_eid(base)) {
        set_folded(st, false);
        handled_action = true;
    }
    if st.decisions.len > 1 {
        if ui.was_clicked(prev_btn_eid(base)) {
            step_page(st, -1);
            handled_action = true;
        }
        if ui.was_clicked(next_btn_eid(base)) {
            step_page(st, 1);
            handled_action = true;
        }
    }

    // 7. Option hover tracking + click resolution + own-send button click.
    if st.decisions.len > 0 && !st.folded {
        let cidx = min(max(0, st.cursor), st.decisions.len - 1);
        let prompt = st.decisions[cidx];
        let eff_opts = effective_options(prompt, zh);
        let is_approval = prompt.kind == DecisionKind.Approval && prompt.options.len == 0;

        // Track actual pointer hover across option rows/tiles (NEVER stick option 0 highlighted!).
        var hi_i: i64 = 0;
        while hi_i < eff_opts.len {
            if ui.is_hovered(opt_row_eid(base, hi_i)) || ui.is_hovered(opt_tile_eid(base, hi_i)) {
                st.highlighted_opt = hi_i;
            }
            hi_i += 1;
        }

        // Clamp `highlighted_opt` in case options changed.
        if eff_opts.len > 0 {
            st.highlighted_opt = min(max(0, st.highlighted_opt), eff_opts.len - 1);
        } else {
            st.highlighted_opt = 0;
        }

        // Resolve clicked option row or Pick tile.
        if !handled_action {
            var oi: i64 = 0;
            while oi < eff_opts.len {
                if ui.was_clicked(opt_row_eid(base, oi)) || ui.was_clicked(opt_tile_eid(base, oi)) {
                    let ans = if is_approval {
                        if oi == 0 { answer_approve() } else { answer_decline() }
                    } else {
                        answer_option(eff_opts[oi].id)
                    };
                    submit_answer(st, ans, zh);
                    handled_action = true;
                    break;
                }
                oi += 1;
            }
        }

        // Resolve own-row send button click (only when non-empty).
        if !handled_action && st.allow_own && ui.was_clicked(own_send_btn_eid(base)) {
            let trimmed = trim_slice(kui::text_value(st.own_editor));
            if trimmed.len > 0 {
                submit_answer(st, answer_custom(trimmed), zh);
                handled_action = true;
            }
        }
    }

    // 8. Composer send button click (only sends when non-empty).
    if !handled_action && st.composer_chrome && ui.was_clicked(composer_send_eid(base)) {
        let trimmed = trim_slice(kui::text_value(st.composer_editor));
        if trimmed.len > 0 {
            submit_composer_text(st, trimmed, zh);
            st.mode_menu_open = false;
            st.model_menu_open = false;
            handled_action = true;
        }
    }

    // 9. Card-level keyboard shortcuts (`decision_card.rs:1874-1974`):
    //    `1`–`5`, `Up`, `Down`, `Left`, `Right`, `Return`, `Space`, `Escape`.
    if !handled_action && !st.own_focused && !st.composer_focused && st.decisions.len > 0 && is_card_focused(ui, base) {
        if st.folded {
            if has_activate {
                set_folded(st, false);
            }
            return;
        }

        let cur = min(max(0, st.cursor), st.decisions.len - 1);
        let prompt = st.decisions[cur];
        let eff_opts = effective_options(prompt, zh);
        let n = eff_opts.len;
        let is_approval = prompt.kind == DecisionKind.Approval && prompt.options.len == 0;

        if digit_key >= 1 && digit_key <= 5 {
            if digit_key <= n {
                let pick_idx = digit_key - 1;
                let ans = if is_approval {
                    if pick_idx == 0 { answer_approve() } else { answer_decline() }
                } else {
                    answer_option(eff_opts[pick_idx].id)
                };
                submit_answer(st, ans, zh);
            } else if digit_key == n + 1 && st.allow_own {
                ui.set_focus(own_ed_id, true);
                st.own_focused = true;
            }
            return;
        }

        if has_up {
            if n > 0 && st.highlighted_opt > 0 {
                st.highlighted_opt -= 1;
            }
        } else if has_down {
            if st.highlighted_opt + 1 < n {
                st.highlighted_opt += 1;
            } else if st.allow_own {
                ui.set_focus(own_ed_id, true);
                st.own_focused = true;
            }
        } else if has_left {
            step_page(st, -1);
        } else if has_right {
            step_page(st, 1);
        } else if has_activate {
            if n > 0 {
                let hi = min(max(0, st.highlighted_opt), n - 1);
                let ans = if is_approval {
                    if hi == 0 { answer_approve() } else { answer_decline() }
                } else {
                    answer_option(eff_opts[hi].id)
                };
                submit_answer(st, ans, zh);
            }
        } else if has_escape {
            set_folded(st, true);
        }
    }
}

// --- Tactile Button, Icon Button & Card Surface Helpers (1:1 with `pro_chrome.rs`) ---

fn dc_pro_btn(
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

fn dc_pro_icon_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    aria: const u8[:],
    icon: kui::ProIcon,
    side: f32,
    active: bool,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "hov"), ui.is_hovered(eid));
    let down = kui::pro_snappy(ui, eid_key(eid, "prs"), ui.control_pressed(eid));
    let act = kui::pro_phase(ui, eid_key(eid, "act"), active, 0.18, 0.18);

    let base_bg = kui::pro_mix_color(kgpui::transparent_black(), p.chip, act);
    let face_bg = kui::pro_mix_color(base_bg, p.hover, hov * (1.0 - 0.35 * act));
    let fg = kui::pro_mix_color(kui::pro_mix_color(p.muted, p.ink, act), p.ink, hov * 0.75);
    let icon_px = clamp(round(side * 0.56), 12.0, 16.0) * (1.0 - (if rm { 0.0 } else { 0.10 * down }));
    let inset: f32 = if rm { 0.0 } else { 1.3 * down };

    var wrap = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(aria)
        .tab_index(0)
        .size(side)
        .flex_none()
        .relative()
        .rounded(7.0)
        .flex_row()
        .items_center()
        .justify_center()
        .cursor_pointer()
        .focus_ring(p.focus);

    if face_bg.a > 0.001 {
        wrap = wrap.child(
            kui_ui::div(ui)
                .absolute()
                .top(inset)
                .left(inset)
                .right(inset)
                .bottom(inset)
                .rounded(min(7.0, max(2.0, (side - 2.0 * inset) * 0.5)))
                .bg(face_bg),
        );
    }

    wrap.child(kui_ui::div(ui).relative().child(kui::pro_icon(ui, icon, icon_px, fg)))
}

// Composer send button: muted when empty, `bg(p.primary)` + `p.on_primary` when non-empty.
fn dc_composer_send_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    aria: const u8[:],
    has_text: bool,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "hov"), ui.is_hovered(eid));
    let down = kui::pro_snappy(ui, eid_key(eid, "prs"), ui.control_pressed(eid));
    let act = kui::pro_phase(ui, eid_key(eid, "act"), has_text, 0.18, 0.18);

    let rest_bg = kui::pro_mix_color(p.chip, p.primary, act);
    let hov_bg = kui::pro_mix_color(
        p.chip_hover,
        kui::pro_mix_color(p.primary, p.on_primary, 0.12),
        act,
    );
    let face_bg = kui::pro_mix_color(rest_bg, hov_bg, hov);
    let fg = kui::pro_mix_color(p.muted, p.on_primary, act);
    let icon_px: f32 = 14.5 * (1.0 - (if rm { 0.0 } else { 0.10 * down }));
    let inset: f32 = if rm { 0.0 } else { 1.3 * down };

    kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(aria)
        .tab_index(0)
        .size(28.0)
        .flex_none()
        .relative()
        .rounded(7.0)
        .flex_row()
        .items_center()
        .justify_center()
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(
            kui_ui::div(ui)
                .absolute()
                .top(inset)
                .left(inset)
                .right(inset)
                .bottom(inset)
                .rounded(7.0)
                .bg(face_bg),
        )
        .child(kui_ui::div(ui).relative().child(kui::pro_icon(ui, kui::ProIcon.ArrowUp, icon_px, fg)))
}

struct TactileSpec {
    eid: u64 = 0,
    role: kgpui::Role = kgpui::Role.Button,
    aria: const u8[:] = "",
    radius: f32 = 8.0,
    rest_bg: kgpui::Hsla = kgpui::Hsla { .. },
    hover_bg: kgpui::Hsla = kgpui::Hsla { .. },
    rest_border: kgpui::Hsla = kgpui::Hsla { .. },
    hover_border: kgpui::Hsla = kgpui::Hsla { .. },
    selected: bool = false,
}

fn dc_pro_tactile(
    ui: kui_ui::Ui&,
    spec: TactileSpec,
    content: kui_ui::El,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(spec.eid, "hov"), ui.is_hovered(spec.eid));
    let down = kui::pro_snappy(ui, eid_key(spec.eid, "prs"), ui.control_pressed(spec.eid));
    let sel_t = kui::pro_phase(ui, eid_key(spec.eid, "sel"), spec.selected, 0.20, 0.20);

    let bg = kui::pro_mix_color(spec.rest_bg, spec.hover_bg, max(hov, sel_t * 0.65));
    let bdr = kui::pro_mix_color(spec.rest_border, spec.hover_border, max(hov, sel_t));
    let ix: f32 = if rm { 0.0 } else { min(1.8, 1.2 * down) };
    let iy: f32 = if rm { 0.0 } else { min(1.3, 0.8 * down) };

    var wrap = kui_ui::div(ui)
        .id_u64(spec.eid)
        .role(spec.role)
        .aria_label(spec.aria)
        .selected(spec.selected)
        .tab_index(0)
        .relative()
        .rounded(spec.radius)
        .cursor_pointer()
        .focus_ring(p.focus);

    if bg.a > 0.001 || bdr.a > 0.001 {
        var face = kui_ui::div(ui)
            .absolute()
            .top(iy)
            .left(ix)
            .right(ix)
            .bottom(iy)
            .rounded(spec.radius);
        if bg.a > 0.001 {
            face = face.bg(bg);
        }
        if bdr.a > 0.001 {
            face = face.border_1().border_color(bdr);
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

// --- Miniature Wireframe Previews (extracted `while` builders, 1:1 with `decision_card.rs:254-401`) ---

fn render_wireframe_columns(
    ui: kui_ui::Ui&,
    page_bg: kgpui::Hsla,
    ink_bar: kgpui::Hsla,
    mid_bar: kgpui::Hsla,
    soft_bar: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    var row = kui_ui::div(ui)
        .size_full()
        .p(6.0)
        .rounded(5.0)
        .bg(page_bg)
        .border_1()
        .border_color(p.line)
        .flex_row()
        .items_stretch()
        .gap(5.0);

    var idx: i64 = 0;
    while idx < 3 {
        let featured = idx == 1;
        row = row.child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .p(5.0)
                .rounded(4.0)
                .bg(if featured { p.accent_soft } else { soft_bar })
                .border_1()
                .border_color(if featured { p.blue.opacity(0.35) } else { p.line })
                .flex_col()
                .gap(4.0)
                .child(kui_ui::div(ui).w_pct(0.65).max_w(22.0).h(4.0).rounded(2.0).bg(ink_bar))
                .child(kui_ui::div(ui).w_full().h(3.0).rounded(1.5).bg(mid_bar))
                .child(kui_ui::div(ui).w_pct(0.75).h(3.0).rounded(1.5).bg(mid_bar))
                .child(kui_ui::div(ui).flex_1())
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .h(7.0)
                        .rounded(2.5)
                        .bg(if featured { p.blue } else { mid_bar }),
                ),
        );
        idx += 1;
    }
    row
}

fn render_wireframe_matrix(
    ui: kui_ui::Ui&,
    page_bg: kgpui::Hsla,
    ink_bar: kgpui::Hsla,
    mid_bar: kgpui::Hsla,
    soft_bar: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    var col = kui_ui::div(ui)
        .size_full()
        .p(6.0)
        .rounded(5.0)
        .bg(page_bg)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(4.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .h(8.0)
                .px_pad(4.0)
                .rounded(2.5)
                .bg(soft_bar)
                .flex_row()
                .items_center()
                .justify_between()
                .child(kui_ui::div(ui).w(26.0).h(3.5).rounded(1.5).bg(ink_bar))
                .child(kui_ui::div(ui).w(14.0).h(3.5).rounded(1.5).bg(mid_bar))
                .child(kui_ui::div(ui).w(14.0).h(3.5).rounded(1.5).bg(p.blue)),
        );

    var r: i64 = 0;
    while r < 4 {
        col = col.child(
            kui_ui::div(ui)
                .w_full()
                .h(7.0)
                .px_pad(4.0)
                .border_b_1()
                .border_color(p.line_soft)
                .flex_row()
                .items_center()
                .justify_between()
                .child(
                    kui_ui::div(ui)
                        .w(if (r % 2) == 0 { 34.0 } else { 26.0 })
                        .h(3.0)
                        .rounded(1.5)
                        .bg(mid_bar),
                )
                .child(kui_ui::div(ui).size(4.5).rounded_full().bg(mid_bar))
                .child(kui_ui::div(ui).size(4.5).rounded_full().bg(p.blue.opacity(0.85))),
        );
        r += 1;
    }
    col
}

fn render_wireframe_slider(
    ui: kui_ui::Ui&,
    page_bg: kgpui::Hsla,
    ink_bar: kgpui::Hsla,
    mid_bar: kgpui::Hsla,
    soft_bar: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    // Proportional `0.58` thumb placement via `w_pct(0.58)` spacer inside full-width overlay (ZERO hardcoded px!).
    kui_ui::div(ui)
        .size_full()
        .p(7.0)
        .rounded(5.0)
        .bg(page_bg)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .justify_between()
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .justify_between()
                .child(kui_ui::div(ui).w(32.0).h(4.0).rounded(2.0).bg(ink_bar))
                .child(kui_ui::div(ui).w(18.0).h(4.0).rounded(2.0).bg(p.blue)),
        )
        .child(
            kui_ui::div(ui)
                .relative()
                .w_full()
                .h(5.0)
                .rounded_full()
                .bg(soft_bar)
                .child(kui_ui::div(ui).w_pct(0.62).h_full().rounded_full().bg(p.blue))
                .child(
                    kui_ui::div(ui)
                        .absolute()
                        .top(-2.5)
                        .left(0.0)
                        .w_full()
                        .h(10.0)
                        .flex_row()
                        .items_center()
                        .child(kui_ui::div(ui).w_pct(0.58).h(1.0).flex_none())
                        .child(
                            kui_ui::div(ui)
                                .size(10.0)
                                .flex_none()
                                .rounded_full()
                                .bg(page_bg)
                                .border_2()
                                .border_color(p.blue),
                        ),
                ),
        )
        .child(
            kui_ui::div(ui)
                .w_full()
                .h(16.0)
                .px_pad(6.0)
                .rounded(4.0)
                .bg(soft_bar)
                .flex_row()
                .items_center()
                .justify_between()
                .child(kui_ui::div(ui).w(36.0).h(3.5).rounded(1.5).bg(mid_bar))
                .child(kui_ui::div(ui).w(22.0).h(6.0).rounded(2.5).bg(ink_bar)),
        )
}

fn render_wireframe_preview(ui: kui_ui::Ui&, kind: DecisionTileWireframe, p: kui::ProPalette) -> kui_ui::El {
    let page_bg = if p.dark { kui_ui::rgb(0x1c1c1f) } else { kui_ui::rgb(0xffffff) };
    let ink_bar = p.ink.opacity(0.44);
    let mid_bar = p.ink.opacity(0.18);
    let soft_bar = p.ink.opacity(0.08);
    match kind {
        Columns => render_wireframe_columns(ui, page_bg, ink_bar, mid_bar, soft_bar, p),
        Matrix => render_wireframe_matrix(ui, page_bg, ink_bar, mid_bar, soft_bar, p),
        Slider => render_wireframe_slider(ui, page_bg, ink_bar, mid_bar, soft_bar, p),
    }
}

// --- Loop-Bearing Extracted UI Builders (`libtcc -O2` safe: dynamic slices + `while` loops) ---

fn build_facts_box(
    ui: kui_ui::Ui&,
    facts: const DecisionFact[:],
    well_bg: kgpui::Hsla,
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    var col = kui_ui::div(ui)
        .w_full()
        .px_pad(6.0)
        .py_pad(4.0)
        .rounded(8.0)
        .bg(well_bg)
        .flex_col()
        .gap(3.0);

    var idx: i64 = 0;
    while idx < facts.len {
        let flbl = localized_fact_label(facts[idx], zh);
        let fval = localized_fact_value(facts[idx], zh);
        col = col.child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .gap(12.0)
                .child(
                    kui_ui::div(ui)
                        .w(72.0)
                        .flex_none()
                        .child(kui_ui::text_el(ui, flbl).text_size(12.5).text_color(p.muted).truncate()),
                )
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .child(kui_ui::text_el(ui, fval).text_size(12.5).text_color(p.ink).truncate()),
                ),
        );
        idx += 1;
    }
    col
}

fn build_pick_tiles(
    ui: kui_ui::Ui&,
    base: u64,
    opts: const DecisionOption[:],
    highlighted_opt: i64,
    own_focused: bool,
    card_bg: kgpui::Hsla,
    well_bg: kgpui::Hsla,
    fill_bg: kgpui::Hsla,
    rm: bool,
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    var grid = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .items_stretch()
        .gap(6.0);

    let rec_lbl = kui::tr(ui, "Recommended", "推荐");
    var idx: i64 = 0;
    while idx < opts.len {
        let opt = opts[idx];
        let is_hi = (highlighted_opt == idx) && !own_focused;
        let ot = localized_opt_title(opt, zh);
        let os = localized_opt_summary(opt, zh);
        var nbuf: u8[..8] = [];
        format(nbuf, idx + 1);

        var prev_wrap = kui_ui::div(ui)
            .relative()
            .w_full()
            .h(86.0)
            .p(5.0)
            .rounded(7.0)
            .bg(well_bg)
            .border_1()
            .border_color(p.line)
            .child(render_wireframe_preview(ui, opt.wireframe, p));

        if opt.recommended {
            prev_wrap = prev_wrap.child(
                kui_ui::div(ui)
                    .absolute()
                    .top(6.0)
                    .right(6.0)
                    .h(18.0)
                    .px_pad(6.0)
                    .rounded(5.0)
                    .bg(card_bg)
                    .border_1()
                    .border_color(p.line_strong)
                    .flex_row()
                    .items_center()
                    .child(
                        kui_ui::text_el(ui, rec_lbl)
                            .text_size(10.5)
                            .font_medium()
                            .text_color(p.ink)
                            .whitespace_nowrap(),
                    ),
            );
        }

        var text_col = kui_ui::div(ui)
            .flex_1()
            .min_w_0()
            .flex_col()
            .child(
                kui_ui::text_el(ui, ot)
                    .text_size(12.5)
                    .font_medium()
                    .text_color(p.ink)
                    .truncate(),
            );
        if opt.has_summary && os.len > 0 {
            text_col = text_col.child(
                kui_ui::text_el(ui, os)
                    .text_size(11.5)
                    .text_color(p.muted)
                    .truncate(),
            );
        }

        let tile_body = kui_ui::div(ui)
            .w_full()
            .p(5.0)
            .flex_col()
            .gap(6.0)
            .child(prev_wrap)
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .px_pad(2.0)
                    .flex_row()
                    .items_start()
                    .gap(7.0)
                    .child(
                        kui_ui::div(ui)
                            .size(20.0)
                            .flex_none()
                            .rounded(5.5)
                            .bg(if is_hi { card_bg } else { fill_bg })
                            .when(is_hi) { it.border_1().border_color(p.line) }
                            .flex_row()
                            .items_center()
                            .justify_center()
                            .child(
                                kui_ui::text_el(ui, nbuf)
                                    .text_size(11.0)
                                    .font_medium()
                                    .text_color(if is_hi { p.ink } else { p.muted }),
                            ),
                    )
                    .child(text_col),
            );

        let tile_el = dc_pro_tactile(
            ui,
            TactileSpec {
                eid: opt_tile_eid(base, idx),
                role: kgpui::Role.Button,
                aria: ot,
                radius: 10.0,
                rest_bg: kgpui::transparent_black(),
                hover_bg: fill_bg,
                rest_border: kgpui::transparent_black(),
                hover_border: p.line,
                selected: is_hi,
            },
            tile_body,
            rm,
            p,
        )
        .flex_1()
        .min_w_0();

        grid = grid.child(tile_el);
        idx += 1;
    }
    grid
}

fn build_option_rows(
    ui: kui_ui::Ui&,
    base: u64,
    opts: const DecisionOption[:],
    highlighted_opt: i64,
    own_focused: bool,
    card_bg: kgpui::Hsla,
    fill_bg: kgpui::Hsla,
    rm: bool,
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    var rows = kui_ui::div(ui)
        .w_full()
        .flex_col()
        .gap(2.0);

    let rec_lbl = kui::tr(ui, "Recommended", "推荐");
    var idx: i64 = 0;
    while idx < opts.len {
        let opt = opts[idx];
        let is_hi = (highlighted_opt == idx) && !own_focused;
        let ot = localized_opt_title(opt, zh);
        let os = localized_opt_summary(opt, zh);
        var nbuf: u8[..8] = [];
        format(nbuf, idx + 1);

        var text_col = kui_ui::div(ui)
            .flex_1()
            .min_w_0()
            .flex_col()
            .child(
                kui_ui::text_el(ui, ot)
                    .text_size(13.0)
                    .font_medium()
                    .line_height(19.0)
                    .text_color(p.ink)
                    .truncate(),
            );
        if opt.has_summary && os.len > 0 {
            text_col = text_col.child(
                kui_ui::text_el(ui, os)
                    .text_size(12.0)
                    .line_height(16.0)
                    .text_color(p.muted)
                    .truncate(),
            );
        }

        var row_body = kui_ui::div(ui)
            .w_full()
            .min_h(42.0)
            .pl(6.0)
            .pr(8.0)
            .py_pad(4.0)
            .flex_row()
            .items_center()
            .gap(10.0)
            .child(
                kui_ui::div(ui)
                    .size(22.0)
                    .flex_none()
                    .rounded(6.0)
                    .bg(if is_hi { card_bg } else { fill_bg })
                    .when(is_hi) { it.border_1().border_color(p.line) }
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(
                        kui_ui::text_el(ui, nbuf)
                            .text_size(12.0)
                            .font_medium()
                            .text_color(if is_hi { p.ink } else { p.muted }),
                    ),
            )
            .child(text_col);

        if opt.recommended {
            row_body = row_body.child(
                kui_ui::div(ui)
                    .h(19.0)
                    .px_pad(6.5)
                    .flex_none()
                    .rounded(5.0)
                    .bg(if is_hi { card_bg } else { fill_bg })
                    .when(is_hi) { it.border_1().border_color(p.line) }
                    .flex_row()
                    .items_center()
                    .child(
                        kui_ui::text_el(ui, rec_lbl)
                            .text_size(11.0)
                            .font_medium()
                            .text_color(p.muted)
                            .whitespace_nowrap(),
                    ),
            );
        }

        let row_el = dc_pro_tactile(
            ui,
            TactileSpec {
                eid: opt_row_eid(base, idx),
                role: kgpui::Role.Button,
                aria: ot,
                radius: 8.0,
                rest_bg: kgpui::transparent_black(),
                hover_bg: fill_bg,
                rest_border: kgpui::transparent_black(),
                hover_border: p.line,
                selected: is_hi,
            },
            row_body,
            rm,
            p,
        )
        .w_full();

        rows = rows.child(row_el);
        idx += 1;
    }
    rows
}

fn build_mode_menu(
    ui: kui_ui::Ui&,
    base: u64,
    active_idx: i64,
    card_bg: kgpui::Hsla,
    fill_bg: kgpui::Hsla,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    var menu = kui_ui::div(ui)
        .id_u64(mode_menu_eid(base))
        .role(kgpui::Role.Menu)
        .aria_label(kui::tr(ui, "Execution mode", "执行模式"))
        .w(196.0)
        .p(4.0)
        .rounded(10.0)
        .bg(card_bg)
        .border_1()
        .border_color(p.line_strong)
        .shadow_lg()
        .flex_col()
        .gap(2.0);

    var mi: i64 = 0;
    while mi < 3 {
        let sel = mi == active_idx;
        let ml = if mi == 1 {
            kui::tr(ui, "Auto-edit safe", "安全变更自动执行")
        } else if mi == 2 {
            kui::tr(ui, "Plan only", "仅生成计划")
        } else {
            kui::tr(ui, "Ask before acting", "操作前询问")
        };
        let mic = if mi == 1 {
            kui::ProIcon.Bolt
        } else if mi == 2 {
            kui::ProIcon.List
        } else {
            kui::ProIcon.Shield
        };

        let row_inner = kui_ui::div(ui)
            .w_full()
            .h(28.0)
            .px_pad(8.0)
            .flex_row()
            .items_center()
            .gap(7.0)
            .child(kui::pro_icon(ui, mic, 13.5, if sel { p.ink } else { p.muted }))
            .child(
                kui_ui::div(ui)
                    .flex_1()
                    .min_w_0()
                    .child(
                        kui_ui::text_el(ui, ml)
                            .text_size(12.0)
                            .font_weight(if sel { kui_ui::FontWeight.Medium } else { kui_ui::FontWeight.Regular })
                            .text_color(if sel { p.strong } else { p.text })
                            .truncate(),
                    ),
            )
            .child(kui::pro_check_draw(ui, mode_chk_eid(base, mi), sel, 14.0, false, p.primary));

        menu = menu.child(
            dc_pro_tactile(
                ui,
                TactileSpec {
                    eid: mode_opt_eid(base, mi),
                    role: kgpui::Role.MenuItem,
                    aria: ml,
                    radius: 6.0,
                    rest_bg: kgpui::transparent_black(),
                    hover_bg: fill_bg,
                    rest_border: kgpui::transparent_black(),
                    hover_border: kgpui::transparent_black(),
                    selected: sel,
                },
                row_inner,
                rm,
                p,
            )
            .w_full(),
        );
        mi += 1;
    }
    menu
}

fn build_model_menu(
    ui: kui_ui::Ui&,
    base: u64,
    active_idx: i64,
    card_bg: kgpui::Hsla,
    fill_bg: kgpui::Hsla,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    var menu = kui_ui::div(ui)
        .id_u64(model_menu_eid(base))
        .role(kgpui::Role.Menu)
        .aria_label(kui::tr(ui, "Select model", "选择模型"))
        .w(184.0)
        .p(4.0)
        .rounded(10.0)
        .bg(card_bg)
        .border_1()
        .border_color(p.line_strong)
        .shadow_lg()
        .flex_col()
        .gap(2.0);

    var mi: i64 = 0;
    while mi < 3 {
        let sel = mi == active_idx;
        let ml: const u8[:] = if mi == 1 {
            "GPT-6 Sol"
        } else if mi == 2 {
            "Gemini 3.1 Pro"
        } else {
            "Sonnet 5.5"
        };
        let mb = if mi == 1 {
            kui::BrandMark.OpenAi
        } else if mi == 2 {
            kui::BrandMark.Gemini
        } else {
            kui::BrandMark.Claude
        };

        let row_inner = kui_ui::div(ui)
            .w_full()
            .h(28.0)
            .px_pad(8.0)
            .flex_row()
            .items_center()
            .gap(7.0)
            .child(kui::brand_mark_el(ui, mb, 13.0, p.ink))
            .child(
                kui_ui::div(ui)
                    .flex_1()
                    .min_w_0()
                    .child(
                        kui_ui::text_el(ui, ml)
                            .text_size(12.0)
                            .font_weight(if sel { kui_ui::FontWeight.Medium } else { kui_ui::FontWeight.Regular })
                            .text_color(if sel { p.strong } else { p.text })
                            .truncate(),
                    ),
            )
            .child(kui::pro_check_draw(ui, model_chk_eid(base, mi), sel, 14.0, false, p.primary));

        menu = menu.child(
            dc_pro_tactile(
                ui,
                TactileSpec {
                    eid: model_opt_eid(base, mi),
                    role: kgpui::Role.MenuItem,
                    aria: ml,
                    radius: 6.0,
                    rest_bg: kgpui::transparent_black(),
                    hover_bg: fill_bg,
                    rest_border: kgpui::transparent_black(),
                    hover_border: kgpui::transparent_black(),
                    selected: sel,
                },
                row_inner,
                rm,
                p,
            )
            .w_full(),
        );
        mi += 1;
    }
    menu
}

// --- Loading & Empty States (`decision_card.rs:706-744`) ---

fn render_loading_state(st: DecisionCard&, ui: kui_ui::Ui&, base: u64, rm: bool) -> kui_ui::El {
    let now = kui_ui::now_secs();
    if st.boot_secs < 0.0 || now < st.boot_secs {
        st.boot_secs = now;
    }
    let phase: f32 = if rm {
        0.5
    } else {
        ui.request_animation_frame();
        frac_f32(((now - st.boot_secs) as f32) * 0.5)
    };
    let bar_w = min(600.0, max(120.0, ui.viewport_w - 32.0));
    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .py_pad(24.0)
        .px_pad(16.0)
        .flex_row()
        .justify_center()
        .child(
            kui_ui::div(ui)
                .id_u64(loading_eid(base))
                .role(kgpui::Role.Status)
                .aria_label(kui::tr(ui, "Loading decisions", "正在加载待决策问题"))
                .busy(true)
                .w_full()
                .max_w(600.0)
                .min_w_0()
                .flex_col()
                .gap(10.0)
                .child(kui::pro_skeleton_bar_shimmer(ui, bar_w, 220.0, 14.0, phase))
                .child(kui::pro_skeleton_bar_shimmer(ui, bar_w, 96.0, 16.0, phase)),
        )
}

fn render_empty_state(ui: kui_ui::Ui&, base: u64) -> kui_ui::El {
    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .child(
            kui_ui::div(ui)
                .id_u64(empty_eid(base))
                .w_full()
                .child(kui::pro_empty_state(
                    ui,
                    kui::ProIcon.Sparkles,
                    kui::tr(ui, "No open decisions", "暂无待回答问题"),
                    kui::tr(
                        ui,
                        "Questions from running agents dock right above your chat composer when they need an answer.",
                        "当运行中的智能体需要你拍板选择时，问题卡片将停靠在聊天输入框正上方。",
                    ),
                )),
        )
}

// --- Folded Bar, Expanded Card, Status Line & Composer Sub-Builders ---

fn build_folded_bar(
    ui: kui_ui::Ui&,
    base: u64,
    shown_len: i64,
    card_bg: kgpui::Hsla,
    rm: bool,
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    var wait_buf: u8[..48] = [];
    if zh {
        format(wait_buf, shown_len, " 项决策等待回答");
    } else if shown_len == 1 {
        wait_buf.append("1 decision waiting");
    } else {
        format(wait_buf, shown_len, " decisions waiting");
    }
    let show_lbl = kui::tr(ui, "Show", "展开");

    kui_ui::div(ui)
        .w_full()
        .p(6.0)
        .rounded(14.0)
        .bg(card_bg)
        .border_1()
        .border_color(p.line_strong)
        .shadow(dc_card_shadow(p.dark))
        .flex_row()
        .items_center()
        .gap(8.0)
        .child(
            kui_ui::div(ui)
                .ml(4.0)
                .h(18.0)
                .px_pad(6.0)
                .flex_none()
                .rounded(5.0)
                .bg(p.amber_soft)
                .flex_row()
                .items_center()
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Needs you", "待你拍板"))
                        .text_size(11.0)
                        .font_medium()
                        .text_color(p.amber_ink)
                        .whitespace_nowrap(),
                ),
        )
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .child(kui_ui::text_el(ui, wait_buf).text_size(12.5).text_color(p.text).truncate()),
        )
        .child(dc_pro_btn(
            ui,
            show_folded_btn_eid(base),
            show_lbl,
            false,
            kui::ProIcon.Undo,
            kui::ProBtnStyle.Ghost,
            rm,
            p,
        ))
}

fn build_expanded_card(
    st: const DecisionCard&,
    ui: kui_ui::Ui&,
    base: u64,
    prompt: const DecisionPrompt&,
    open_len: i64,
    cur_idx: i64,
    tiles_as_rows: bool,
    card_bg: kgpui::Hsla,
    well_bg: kgpui::Hsla,
    fill_bg: kgpui::Hsla,
    rm: bool,
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let eff_opts = effective_options(prompt, zh);
    let opt_count = eff_opts.len;
    let own_num = opt_count + 1;

    let task_lbl = localized_task(prompt, zh);
    let q_lbl = localized_question(prompt, zh);

    var pager_tools = kui_ui::div(ui).flex_none().flex_row().items_center().gap(4.0);
    if open_len > 1 {
        var pg_buf: u8[..16] = [];
        format(pg_buf, cur_idx + 1, " / ", open_len);
        pager_tools = pager_tools.child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(2.0)
                .child(dc_pro_icon_btn(
                    ui,
                    prev_btn_eid(base),
                    kui::tr(ui, "Previous decision", "上一题"),
                    kui::ProIcon.ChevronLeft,
                    22.0,
                    false,
                    rm,
                    p,
                ))
                .child(
                    kui_ui::div(ui)
                        .min_w(36.0)
                        .flex_row()
                        .justify_center()
                        .child(kui::pro_swap_label(ui, page_lbl_eid(base), pg_buf, 12.0, p.muted, false)),
                )
                .child(dc_pro_icon_btn(
                    ui,
                    next_btn_eid(base),
                    kui::tr(ui, "Next decision", "下一题"),
                    kui::ProIcon.ChevronRight,
                    22.0,
                    false,
                    rm,
                    p,
                )),
        );
    }
    pager_tools = pager_tools.child(dc_pro_btn(
        ui,
        later_btn_eid(base),
        kui::tr(ui, "Later", "稍后"),
        false,
        kui::ProIcon.Undo,
        kui::ProBtnStyle.Ghost,
        rm,
        p,
    ));

    var step_body = kui_ui::div(ui)
        .w_full()
        .flex_col()
        .gap(5.0)
        .child(
            kui_ui::div(ui)
                .px_pad(6.0)
                .pt(3.0)
                .pb(1.0)
                .child(
                    kui_ui::text_el(ui, q_lbl)
                        .text_size(14.0)
                        .font_medium()
                        .line_height(20.0)
                        .text_color(p.strong),
                ),
        );

    if prompt.facts.len > 0 {
        step_body = step_body.child(build_facts_box(ui, prompt.facts, well_bg, zh, p));
    }

    if prompt.kind == DecisionKind.Pick && !tiles_as_rows {
        step_body = step_body.child(build_pick_tiles(
            ui,
            base,
            eff_opts,
            st.highlighted_opt,
            st.own_focused,
            card_bg,
            well_bg,
            fill_bg,
            rm,
            zh,
            p,
        ));
    } else {
        step_body = step_body.child(build_option_rows(
            ui,
            base,
            eff_opts,
            st.highlighted_opt,
            st.own_focused,
            card_bg,
            fill_bg,
            rm,
            zh,
            p,
        ));
    }

    if st.allow_own {
        let has_own_text = trim_slice(kui::text_value(st.own_editor)).len > 0;
        let own_ph = kui::tr(ui, "Other — type your own…", "其他 — 输入你自己的指令…");
        var own_nbuf: u8[..8] = [];
        format(own_nbuf, own_num);

        var own_row = kui_ui::div(ui)
            .id_u64(own_row_eid(base))
            .w_full()
            .min_h(36.0)
            .px_pad(6.0)
            .py_pad(3.0)
            .rounded(8.0)
            .bg(if st.own_focused { well_bg } else { kgpui::transparent_black() })
            .hover_bg(well_bg)
            .border_1()
            .border_color(if st.own_focused { p.line_strong } else { kgpui::transparent_black() })
            .flex_row()
            .items_center()
            .gap(10.0)
            .child(
                kui_ui::div(ui)
                    .size(22.0)
                    .flex_none()
                    .rounded(6.0)
                    .bg(if st.own_focused { card_bg } else { fill_bg })
                    .when(st.own_focused) { it.border_1().border_color(p.line) }
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(
                        kui_ui::text_el(ui, own_nbuf)
                            .text_size(12.0)
                            .font_medium()
                            .text_color(if st.own_focused { p.ink } else { p.muted }),
                    ),
            )
            .child(
                kui_ui::div(ui)
                    .flex_1()
                    .min_w_0()
                    .h(22.0)
                    .flex_row()
                    .items_center()
                    .child(kui::input_line(
                        ui,
                        st.own_editor,
                        own_ph,
                        13.0,
                        22.0,
                        p.ink,
                        p.muted,
                        p.blue.opacity(0.22),
                    )),
            );

        // Own-row send button ONLY shown when non-empty!
        if has_own_text {
            own_row = own_row.child(dc_pro_icon_btn(
                ui,
                own_send_btn_eid(base),
                kui::tr(ui, "Send custom answer", "发送自定义回答"),
                kui::ProIcon.ArrowUp,
                24.0,
                true,
                rm,
                p,
            ));
        }

        step_body = step_body.child(own_row);
    }

    let body_step = kui::pro_step_transition(ui, step_eid(base), st.step_serial, step_body);

    kui_ui::div(ui)
        .w_full()
        .p(6.0)
        .rounded(14.0)
        .bg(card_bg)
        .border_1()
        .border_color(p.line_strong)
        .shadow(dc_card_shadow(p.dark))
        .flex_col()
        .gap(4.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .h(28.0)
                .pl(6.0)
                .pr(2.0)
                .flex_row()
                .items_center()
                .gap(8.0)
                .child(
                    kui_ui::div(ui)
                        .h(18.0)
                        .px_pad(6.0)
                        .flex_none()
                        .rounded(5.0)
                        .bg(p.amber_soft)
                        .flex_row()
                        .items_center()
                        .child(
                            kui_ui::text_el(ui, kui::tr(ui, "Needs you", "待你拍板"))
                                .text_size(11.0)
                                .font_medium()
                                .text_color(p.amber_ink)
                                .whitespace_nowrap(),
                        ),
                )
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .overflow_hidden()
                        .child(kui::pro_swap_label(ui, task_lbl_eid(base), task_lbl, 12.0, p.muted, false)),
                )
                .child(pager_tools),
        )
        .child(body_step)
}

fn build_status_header(
    st: const DecisionCard&,
    ui: kui_ui::Ui&,
    base: u64,
    open_len: i64,
    rm: bool,
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let total_init = st.initial_decisions.len;
    var status_buf: u8[..128] = [];
    if open_len == 0 {
        if total_init == 3 {
            status_buf.append(if zh {
                "全部 3 项问题均已拍板——智能体已恢复全速执行。"
            } else {
                "All 3 decisions answered – agents resumed full execution."
            });
        } else if zh {
            format(status_buf, "全部 ", total_init, " 项问题均已拍板——智能体已恢复全速执行。");
        } else {
            format(status_buf, "All ", total_init, " decisions answered – agents resumed full execution.");
        }
    } else if zh {
        format(status_buf, open_len, " 项任务等待你拍板——其余智能体仍在并行推进。");
    } else if open_len == 3 {
        status_buf.append("Three tasks wait on you – everything else keeps running.");
    } else if open_len == 1 {
        status_buf.append("1 task waits on you – everything else keeps running.");
    } else {
        format(status_buf, open_len, " tasks wait on you – everything else keeps running.");
    }

    var row = kui_ui::div(ui)
        .w_full()
        .px_pad(6.0)
        .flex_row()
        .items_center()
        .gap(8.0)
        .child(kui::agent_avatar(ui, "claude", 20.0, p.purple, open_len > 0))
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .overflow_hidden()
                .child(kui::pro_swap_label(ui, orch_status_eid(base), status_buf, 13.0, p.muted, false)),
        );

    if open_len < total_init {
        var replay_buf: u8[..48] = [];
        if total_init == 3 {
            replay_buf.append(if zh { "重置 3 道问题" } else { "Replay 3 decisions" });
        } else if zh {
            format(replay_buf, "重置 ", total_init, " 道问题");
        } else {
            format(replay_buf, "Replay ", total_init, " decisions");
        }
        row = row.child(dc_pro_btn(
            ui,
            reset_btn_eid(base),
            replay_buf,
            true,
            kui::ProIcon.Undo,
            kui::ProBtnStyle.Ghost,
            rm,
            p,
        ));
    }
    row
}

fn build_composer_card(
    st: const DecisionCard&,
    ui: kui_ui::Ui&,
    base: u64,
    narrow: bool,
    card_bg: kgpui::Hsla,
    well_bg: kgpui::Hsla,
    fill_bg: kgpui::Hsla,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let composer_bg = if p.dark { kui_ui::rgb(0x1c1c1e) } else { kui_ui::rgb(0xffffff) };
    let comp_has_text = trim_slice(kui::text_value(st.composer_editor)).len > 0;
    let comp_ph = kui::tr(
        ui,
        "Ask a follow-up or steer the running agents…",
        "继续追问或向运行中的智能体发送新指令…",
    );

    let active_mode_idx = min(max(0, st.composer_mode_idx), 2);
    let active_mode_lbl = if active_mode_idx == 1 {
        kui::tr(ui, "Auto-edit safe", "安全变更自动执行")
    } else if active_mode_idx == 2 {
        kui::tr(ui, "Plan only", "仅生成计划")
    } else {
        kui::tr(ui, "Ask before acting", "操作前询问")
    };
    let active_mode_icon = if active_mode_idx == 1 {
        kui::ProIcon.Bolt
    } else if active_mode_idx == 2 {
        kui::ProIcon.List
    } else {
        kui::ProIcon.Shield
    };

    let active_model_idx = min(max(0, st.composer_model_idx), 2);
    let active_model_lbl: const u8[:] = if active_model_idx == 1 {
        "GPT-6 Sol"
    } else if active_model_idx == 2 {
        "Gemini 3.1 Pro"
    } else {
        "Sonnet 5.5"
    };
    let active_brand = if active_model_idx == 1 {
        kui::BrandMark.OpenAi
    } else if active_model_idx == 2 {
        kui::BrandMark.Gemini
    } else {
        kui::BrandMark.Claude
    };

    // Anchored Mode trigger + floating animated popover (`pro_phase` 0.20s / 0.15s)
    let mode_pop_amt = kui::pro_phase(ui, mode_pop_eid(base), st.mode_menu_open, 0.20, 0.15);
    var mode_wrap = kui_ui::div(ui)
        .relative()
        .child(
            kui_ui::div(ui)
                .id_u64(mode_trigger_eid(base))
                .role(kgpui::Role.Button)
                .aria_label(active_mode_lbl)
                .expanded(st.mode_menu_open)
                .tab_index(0)
                .h(28.0)
                .px_pad(8.0)
                .rounded(8.0)
                .bg(if st.mode_menu_open { fill_bg } else { well_bg })
                .hover_bg(fill_bg)
                .flex_none()
                .flex_row()
                .items_center()
                .gap(6.0)
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui::pro_icon(ui, active_mode_icon, 14.0, p.muted))
                .child(kui::pro_swap_label(ui, mode_lbl_eid(base), active_mode_lbl, 12.0, p.muted, false))
                .child(kui::pro_icon(
                    ui,
                    if st.mode_menu_open { kui::ProIcon.ChevronUp } else { kui::ProIcon.ChevronDown },
                    11.5,
                    p.muted,
                )),
        );
    if st.mode_menu_open || mode_pop_amt > 0.003 {
        let menu_el = build_mode_menu(ui, base, active_mode_idx, card_bg, fill_bg, rm, p);
        mode_wrap = mode_wrap.child(
            kui_ui::div(ui)
                .absolute()
                .bottom(34.0)
                .left(0.0)
                .overlay()
                .child(
                    kui_ui::div(ui)
                        .relative()
                        .top(5.0 * (1.0 - mode_pop_amt))
                        .opacity(mode_pop_amt)
                        .child(menu_el),
                ),
        );
    }

    // Anchored Model trigger + floating animated popover (`pro_phase` 0.20s / 0.15s)
    let model_pop_amt = kui::pro_phase(ui, model_pop_eid(base), st.model_menu_open, 0.20, 0.15);
    var model_wrap = kui_ui::div(ui)
        .relative()
        .child(
            kui_ui::div(ui)
                .id_u64(model_trigger_eid(base))
                .role(kgpui::Role.Button)
                .aria_label(active_model_lbl)
                .expanded(st.model_menu_open)
                .tab_index(0)
                .h(28.0)
                .px_pad(8.0)
                .rounded(8.0)
                .bg(if st.model_menu_open { fill_bg } else { kgpui::transparent_black() })
                .hover_bg(fill_bg)
                .flex_none()
                .flex_row()
                .items_center()
                .gap(5.0)
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui::brand_mark_el(ui, active_brand, 13.0, p.ink))
                .child(kui::pro_swap_label(ui, model_lbl_eid(base), active_model_lbl, 12.0, p.ink, false))
                .child(kui::pro_icon(
                    ui,
                    if st.model_menu_open { kui::ProIcon.ChevronUp } else { kui::ProIcon.ChevronDown },
                    12.0,
                    p.muted,
                )),
        );
    if st.model_menu_open || model_pop_amt > 0.003 {
        let menu_el = build_model_menu(ui, base, active_model_idx, card_bg, fill_bg, rm, p);
        var pop_anchor = kui_ui::div(ui).absolute().bottom(34.0).overlay();
        if narrow {
            pop_anchor = pop_anchor.left(0.0);
        } else {
            pop_anchor = pop_anchor.right(0.0);
        }
        model_wrap = model_wrap.child(
            pop_anchor.child(
                kui_ui::div(ui)
                    .relative()
                    .top(5.0 * (1.0 - model_pop_amt))
                    .opacity(model_pop_amt)
                    .child(menu_el),
            ),
        );
    }

    let send_btn = dc_composer_send_btn(
        ui,
        composer_send_eid(base),
        kui::tr(ui, "Send message", "发送消息"),
        comp_has_text,
        rm,
        p,
    );

    kui_ui::div(ui)
        .id_u64(composer_box_eid(base))
        .w_full()
        .p(12.0)
        .rounded(16.0)
        .bg(composer_bg)
        .border_1()
        .border_color(if ui.is_focus_visible(st.composer_editor.id) { p.focus } else { p.line_strong })
        .shadow(dc_card_shadow(p.dark))
        .flex_col()
        .gap(12.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .min_h(38.0)
                .px_pad(2.0)
                .flex_row()
                .items_start()
                .child(kui::input_multi(
                    ui,
                    st.composer_editor,
                    comp_ph,
                    13.0,
                    19.0,
                    38.0,
                    38.0,
                    p.ink,
                    p.faint,
                    p.blue.opacity(0.22),
                )),
        )
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .flex_wrap()
                .items_center()
                .justify_between()
                .gap(8.0)
                .child(
                    kui_ui::div(ui)
                        .flex_row()
                        .items_center()
                        .gap(4.0)
                        .child(
                            kui_ui::div(ui)
                                .size(28.0)
                                .rounded(8.0)
                                .flex_none()
                                .flex_row()
                                .items_center()
                                .justify_center()
                                .child(kui::pro_icon(ui, kui::ProIcon.Plus, 15.0, p.muted)),
                        )
                        .child(mode_wrap),
                )
                .child(
                    kui_ui::div(ui)
                        .flex_row()
                        .items_center()
                        .gap(6.0)
                        .child(model_wrap)
                        .child(send_btn),
                ),
        )
}

// --- Primary Render Function (Embeddable Container, 1:1 with `decision_card.rs:701-1993`) ---

fn render(st: DecisionCard&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = ui.reduced_motion || kui::disabled_motion();
    let zh = is_zh(ui);
    let base = root_eid(st.id_str);

    if st.loading {
        return render_loading_state(st, ui, base, rm);
    }
    if st.empty {
        return render_empty_state(ui, base);
    }

    // Measure live container width (responsive `< 420px` tile-to-row collapse).
    let sensor_b = ui.bounds_of(width_sensor_eid(base));
    let avail_w = min(600.0, max(120.0, ui.viewport_w - 32.0));
    if abs(ui.viewport_w - st.last_viewport_w) > 0.5 || sensor_b.size.width <= 20.0 {
        st.measured_width = avail_w;
        st.last_viewport_w = ui.viewport_w;
    } else {
        st.measured_width = sensor_b.size.width;
    }
    let tiles_as_rows = st.measured_width < 420.0;

    // Process interactions (editors, clicks, hover highlight, keyboard shortcuts, popovers).
    update_interactions(st, ui, base, zh);

    // Continuous RAF only while active decisions exist and motion is enabled (`decision_card.rs:750-752`).
    if !rm && st.decisions.len > 0 {
        ui.request_animation_frame();
    }

    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1f) } else { kui_ui::rgb(0xffffff) };
    let well_bg = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.035) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.025) };
    let fill_bg = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.07) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.05) };

    let open_len = st.decisions.len;
    let has_open = open_len > 0;
    let cur_idx = if has_open { min(max(0, st.cursor), open_len - 1) } else { 0 };
    if has_open {
        st.last_prompt = st.decisions[cur_idx];
        st.has_last_prompt = true;
        st.last_open_count = open_len;
    }

    // Spring-folded decision dock (`folded-dock` / `open-dock`, 0.24s)
    let folded_open = has_open && st.folded;
    let expanded_open = has_open && !st.folded;
    let folded_amt = kui::pro_phase(ui, folded_dock_phase_eid(base), folded_open, 0.24, 0.24);
    let open_amt = kui::pro_phase(ui, open_dock_phase_eid(base), expanded_open, 0.24, 0.24);

    var decision_dock = kui_ui::div(ui).w_full().flex_col();
    if folded_open || folded_amt > 0.002 {
        let shown_cnt = if has_open { open_len } else { max(1, st.last_open_count) };
        let folded_bar = build_folded_bar(ui, base, shown_cnt, card_bg, rm, zh, p);
        decision_dock = decision_dock.child(kui::pro_fold(ui, folded_dock_eid(base), folded_amt, 42.0, folded_bar));
    }
    if (expanded_open || open_amt > 0.002) && (has_open || st.has_last_prompt) {
        let active_prompt = if has_open { st.decisions[cur_idx] } else { st.last_prompt };
        let expanded_box = build_expanded_card(
            st,
            ui,
            base,
            active_prompt,
            open_len,
            cur_idx,
            tiles_as_rows,
            card_bg,
            well_bg,
            fill_bg,
            rm,
            zh,
            p,
        );
        decision_dock = decision_dock.child(kui::pro_fold(ui, open_dock_eid(base), open_amt, 286.0, expanded_box));
    }

    var column = kui_ui::div(ui)
        .w_full()
        .max_w(600.0)
        .min_w_0()
        .flex_col()
        .gap(10.0);

    if st.composer_chrome {
        column = column.child(build_status_header(st, ui, base, open_len, rm, zh, p));
    }
    column = column.child(decision_dock);
    if st.composer_chrome {
        column = column.child(build_composer_card(
            st,
            ui,
            base,
            tiles_as_rows,
            card_bg,
            well_bg,
            fill_bg,
            rm,
            p,
        ));
    }

    var root_el = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(kui::tr(
            ui,
            "Agent decision card docked above composer",
            "停靠于输入框上方的智能体结构化提问卡",
        ))
        .tab_index(0)
        .relative()
        .w_full()
        .py_pad(22.0)
        .px_pad(16.0)
        .flex_col()
        .items_center()
        .rounded(16.0)
        .border_1()
        .border_color(kgpui::transparent_black())
        .focus_ring(p.focus)
        .child(
            kui_ui::div(ui)
                .id_u64(width_sensor_eid(base))
                .w_full()
                .max_w(600.0)
                .min_w_0()
                .child(column),
        );

    // Floating timed toast overlay (`pro_timed_toast`, never shifts layout or popovers, auto-dismisses cleanly).
    if st.has_toast && st.toast_msg.len > 0 {
        root_el = root_el.child(
            kui::pro_timed_toast(ui, toast_eid(base), st.toast_timer, st.toast_msg).overlay(),
        );
    }

    root_el
}

// Alternate argument-order compatibility overload.
fn render(ui: kui_ui::Ui&, st: DecisionCard&) -> kui_ui::El {
    render(st, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: DecisionCard[>..] = [];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("decision-card"); }
    buf48(str("decision-card-", slot))
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let _slot_idx = slot;
    while previews.len <= _slot_idx { previews.push(DecisionCard {}); }
    let card .= previews[_slot_idx];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        card = new(sid);
    }
    card.render(ui)
}
