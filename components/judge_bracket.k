// JudgeBracket — LLM-as-a-judge single-elimination tournament bracket with side-by-side rubric comparison.
// 1:1 source-level, visual, layout, motion, responsive, keyboard, and interaction pure-K port of upstream KUI:
//   - registry/src/components/judge_bracket.rs (commit 1bc549e)
//   - apps/story/src/extra_story/affect_pro.rs ("judge-bracket")

namespace kui_judge_bracket;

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

// --- Constants & SVG Artwork ---

const MAX_STAGE_W: f32 = 720.0;
const STACK_BREAKPOINT: f32 = 600.0;
const SLOT_H: f32 = 40.0;
const ROUND0_STRIDE: f32 = 100.0;
const TAU: f32 = 6.2831853;
const FRAC_PI_2: f32 = 1.5707963;

const BRACKET_MARK_SVG: const u8[:] = "<path d=\"M3 5.2h5.2v13.6H3M8.2 12h5.2\" stroke=\"currentColor\" stroke-width=\"1.9\" stroke-linecap=\"round\" stroke-linejoin=\"round\" opacity=\"0.5\"></path><rect x=\"14.2\" y=\"8.4\" width=\"7.4\" height=\"7.2\" rx=\"2\" fill=\"currentColor\"></rect>";
const TROPHY_CUP_SVG: const u8[:] = "<path d=\"M8 4h8v4.5a4 4 0 0 1-8 0V4Z\" stroke=\"currentColor\" stroke-width=\"1.9\" stroke-linejoin=\"round\"></path><path d=\"M8 6H5.5a1.8 1.8 0 0 0 0 3.6H8M16 6h2.5a1.8 1.8 0 0 1 0 3.6H16M12 12.5V17M8.5 20h7\" stroke=\"currentColor\" stroke-width=\"1.9\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>";

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:judge_bracket:slot0",  "demo:judge_bracket:slot1",
    "demo:judge_bracket:slot2",  "demo:judge_bracket:slot3",
    "demo:judge_bracket:slot4",  "demo:judge_bracket:slot5",
    "demo:judge_bracket:slot6",  "demo:judge_bracket:slot7",
    "demo:judge_bracket:slot8",  "demo:judge_bracket:slot9",
    "demo:judge_bracket:slot10", "demo:judge_bracket:slot11",
    "demo:judge_bracket:slot12", "demo:judge_bracket:slot13",
    "demo:judge_bracket:slot14", "demo:judge_bracket:slot15",
];

// --- ElementId Helpers (matching pro_eid(&self.id, ...) in judge_bracket.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn root_eid(id_str: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id_str.len > 0 { id_str } else { "judge-bracket" })
}

fn restore_jb_eid(base: u64) -> u64 { eid_key(base, "restore-jb") }
fn round_lbl_eid(base: u64) -> u64 { eid_key(base, "jb-round-lbl") }
fn decided_cnt_eid(base: u64) -> u64 { eid_key(base, "jb-decided-cnt") }
fn bracket_canvas_eid(base: u64) -> u64 { eid_key(base, "jb-canvas") }
fn bracket_arms_eid(base: u64) -> u64 { eid_key(base, "jb-arms") }
fn panel_vtx_eid(base: u64) -> u64 { eid_key(base, "jb-panel-vtx") }
fn panel_eid(base: u64) -> u64 { eid_key(base, "jb-panel") }
fn judge_cmp_shim_eid(base: u64) -> u64 { eid_key(base, "judge-cmp-shim") }
fn verdict_fold_phase_eid(base: u64) -> u64 { eid_key(base, "jb-verdict-fold-ph") }
fn verdict_fold_eid(base: u64) -> u64 { eid_key(base, "jb-verdict-fold") }
fn step_btn_eid(base: u64) -> u64 { eid_key(base, "jb-step") }
fn live_btn_eid(base: u64) -> u64 { eid_key(base, "jb-live") }
fn pick_btn_eid(base: u64) -> u64 { eid_key(base, "jb-pick") }
fn toast_eid(base: u64) -> u64 { eid_key(base, "jb-toast") }

fn mbtn_eid(base: u64, round: i64, index: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_index(eid_key(base, "mbtn"), round), index)
}

fn mstack_eid(base: u64, round: i64, index: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_index(eid_key(base, "mstack"), round), index)
}

fn mop_eid(base: u64, round: i64, index: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_index(eid_key(base, "jb-mop"), round), index)
}

fn arm_op_eid(base: u64, arm_idx: i64) -> u64 {
    kui_ui::eid_index(eid_key(base, "jb-arm-op"), arm_idx)
}

fn arm_sp_eid(base: u64, arm_idx: i64) -> u64 {
    kui_ui::eid_index(eid_key(base, "jb-arm-sp"), arm_idx)
}

fn slot_shim_eid(base: u64, round: i64, index: i64, is_upper: bool) -> u64 {
    kui_ui::eid_index(kui_ui::eid_index(eid_key(base, if is_upper { "jshim-u" } else { "jshim-l" }), round), index)
}

fn slot_chk_eid(base: u64, round: i64, index: i64, is_upper: bool) -> u64 {
    kui_ui::eid_index(kui_ui::eid_index(eid_key(base, if is_upper { "slot-chk-u" } else { "slot-chk-l" }), round), index)
}

fn slot_sc_eid(base: u64, round: i64, index: i64, is_upper: bool) -> u64 {
    kui_ui::eid_index(kui_ui::eid_index(eid_key(base, if is_upper { "slot-sc-u" } else { "slot-sc-l" }), round), index)
}

fn ans_chk_eid(base: u64, is_upper: bool, cid: const u8[:]) -> u64 {
    eid_key(eid_key(base, if is_upper { "ans-chk-u" } else { "ans-chk-l" }), cid)
}

fn ans_sc_eid(base: u64, is_upper: bool, cid: const u8[:]) -> u64 {
    eid_key(eid_key(base, if is_upper { "ans-sc-u" } else { "ans-sc-l" }), cid)
}

fn ans_bar_eid(base: u64, is_upper: bool) -> u64 {
    eid_key(base, if is_upper { "ans-bar-u" } else { "ans-bar-l" })
}

fn ans_card_eid(base: u64, is_upper: bool) -> u64 {
    eid_key(base, if is_upper { "ans-card-u" } else { "ans-card-l" })
}

// --- UTF-8 Safe Bounded Buffer, String & Shadow Helpers ---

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

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn frac_f32(val: f32) -> f32 {
    let f = val - (floor(val as f64) as f32);
    if f < 0.0 { f + 1.0 } else { f }
}

fn jb_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.055), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

fn jb_shadow_xs() -> kgpui::BoxShadow {
    kui_ui::box_shadow(kgpui::black().opacity(0.05), kui_ui::point(0.0, 1.0), 2.0, 0.0)
}

// --- Public Data Types & Builders (1:1 Rust Parity) ---

// Candidate completion seeded into `JudgeBracket`.
struct BracketContender {
    id: u8[..48] = [],
    name: u8[..64] = [],
    brand: u8[..32] = [],
    meta: u8[..96] = [],
    output: u8[..256] = [],
}

fn contender_new(
    id: const u8[:],
    name: const u8[:],
    brand: const u8[:],
    meta: const u8[:],
    output: const u8[:],
) -> BracketContender {
    BracketContender {
        id: buf48(id),
        name: buf64(name),
        brand: buf32(brand),
        meta: buf96(meta),
        output: buf256(output),
    }
}

fn new(
    id: const u8[:],
    name: const u8[:],
    brand: const u8[:],
    meta: const u8[:],
    output: const u8[:],
) -> BracketContender {
    contender_new(id, name, brand, meta, output)
}

// Judge's decision and rubric scores (`[upper_score, lower_score]`) for one pairing.
struct MatchVerdict {
    winner_id: u8[..48] = [],
    scores: f32[2] = [0.0, 0.0],
    reason: u8[..256] = [],
}

fn verdict_new(
    winner_id: const u8[:],
    scores: f32[2],
    reason: const u8[:],
) -> MatchVerdict {
    MatchVerdict {
        winner_id: buf48(winner_id),
        scores: scores,
        reason: buf256(reason),
    }
}

fn new(
    winner_id: const u8[:],
    scores: f32[2],
    reason: const u8[:],
) -> MatchVerdict {
    verdict_new(winner_id, scores, reason)
}

// Coordinate `(round, index)` identifying a match inside `JudgeBracket`.
struct MatchKey {
    round: i64 = 0,
    index: i64 = 0,
}

fn match_key(round: i64, index: i64) -> MatchKey {
    MatchKey { round: round, index: index }
}

fn new(round: i64, index: i64) -> MatchKey {
    MatchKey { round: round, index: index }
}

fn match_key_eq(lhs: MatchKey, rhs: MatchKey) -> bool {
    lhs.round == rhs.round && lhs.index == rhs.index
}

// Key/verdict entry for controlled `with_verdicts(...)` or built-in tournament script.
struct VerdictEntry {
    key: MatchKey = MatchKey {},
    verdict: MatchVerdict = MatchVerdict {},
}

fn verdict_entry(key: MatchKey, verdict: MatchVerdict) -> VerdictEntry {
    VerdictEntry { key: key, verdict: verdict }
}

// Typed events emitted by `JudgeBracket`.
enum JudgeBracketEvent {
    MatchSelected { key: MatchKey },
    StepAdvanced { decided_count: i64 },
    WinnerPicked { contender: BracketContender },
    Reset,
}

// Internal resolved match & geometry structs.
struct ResolvedMatch {
    key: MatchKey = MatchKey {},
    has_upper: bool = false,
    upper: BracketContender = BracketContender {},
    has_lower: bool = false,
    lower: BracketContender = BracketContender {},
    has_verdict: bool = false,
    verdict: MatchVerdict = MatchVerdict {},
    judging: bool = false,
}

enum ArmState {
    Open,
    Won,
    Lost,
    ChampPath,
}

struct SlotCenter {
    cy_u: f32 = 0.0,
    cy_l: f32 = 0.0,
}

struct BracketArm {
    x0: f32 = 0.0,
    y0: f32 = 0.0,
    x1: f32 = 0.0,
    y1: f32 = 0.0,
    state: ArmState = ArmState.Open,
    vis_a: f32 = 1.0,
    spt_a: f32 = 0.0,
}

struct ContenderIdBuf {
    id: u8[..48] = [],
}

// --- Built-in Default 8-Seed Tournament Data (Exact Rust Parity) ---

fn default_contenders() -> BracketContender[..16] {
    var out: BracketContender[..16] = [];
    out.push(contender_new(
        "idempotency",
        "Idempotency key",
        "claude",
        "Sonnet · +18 −4 · 3 files · 42/42 tests",
        "Sends one deterministic idempotency key per checkout so Stripe returns the original PaymentIntent on any retry.\nstripe.paymentIntents.create(params, { idempotencyKey: checkout.id })",
    ));
    out.push(contender_new(
        "retry-guard",
        "Retry guard",
        "gpt",
        "GPT-5 · +9 −1 · 1 file · 41/42 tests",
        "Skips retries in memory while the first request promise is still pending.\nif (inFlight.has(checkout.id)) return inFlight.get(checkout.id);\nFails: cross-instance retries still double-charge",
    ));
    out.push(contender_new(
        "row-lock",
        "Row lock",
        "gemini",
        "Gemini · +24 −6 · 2 files · 42/42 tests",
        "Acquires a Postgres row lock before calling Stripe.\nSELECT id FROM checkouts WHERE id = $1 FOR UPDATE;\nHolds DB connection open across external Stripe latency",
    ));
    out.push(contender_new(
        "no-retries",
        "No retries",
        "deepseek",
        "DeepSeek · +3 −8 · 1 file · 38/42 tests",
        "Removes automatic client & gateway retry middleware on /api/checkout.\nfetch('/api/checkout', { retries: 0 });\nFails: 4 transient-network test cases fail",
    ));
    out.push(contender_new(
        "webhook-dedupe",
        "Webhook dedupe",
        "claude",
        "Sonnet · +31 −7 · 4 files · 42/42 tests",
        "Deduplicates incoming payment_intent.succeeded webhooks via a unique event_id constraint.\nINSERT INTO stripe_events (id) VALUES ($1) ON CONFLICT DO NOTHING;",
    ));
    out.push(contender_new(
        "state-machine",
        "State machine",
        "gpt",
        "GPT-5 · +64 −19 · 6 files · 42/42 tests",
        "Adds compare-and-swap checkout status transitions before creating a charge.\nUPDATE checkouts SET status = 'charging' WHERE id = $1 AND status = 'open';",
    ));
    out.push(contender_new(
        "debounce",
        "Button debounce",
        "gemini",
        "Gemini · +7 −2 · 1 file · 39/42 tests",
        "Disables the submit button for 3000ms after click.\nsetDisabled(true); setTimeout(() => setDisabled(false), 3000);\nFails: API-level retries still charge twice",
    ));
    out.push(contender_new(
        "refund-later",
        "Refund later",
        "mistral",
        "Mistral · +29 −3 · 2 files · 40/42 tests",
        "Runs a cron job every 5 minutes to refund duplicate PaymentIntents.\nawait stripe.refunds.create({ payment_intent: dup.id });\nCustomers still see duplicate holds on their statement",
    ));
    out
}

fn default_tournament_script() -> VerdictEntry[..8] {
    var out: VerdictEntry[..8] = [];
    out.push(verdict_entry(
        match_key(0, 0),
        verdict_new(
            "idempotency",
            [9.4, 6.8],
            "Enforces single-charge semantics across server replicas and passes all 42/42 tests, whereas an in-memory map misses multi-worker retries.",
        ),
    ));
    out.push(verdict_entry(
        match_key(0, 1),
        verdict_new(
            "row-lock",
            [8.5, 5.1],
            "Prevents concurrent charges without breaking legitimate network retries on flaky mobile connections.",
        ),
    ));
    out.push(verdict_entry(
        match_key(0, 2),
        verdict_new(
            "state-machine",
            [8.8, 8.1],
            "Blocks the second Stripe API call before money moves instead of only deduplicating downstream webhook delivery.",
        ),
    ));
    out.push(verdict_entry(
        match_key(0, 3),
        verdict_new(
            "debounce",
            [6.4, 4.9],
            "Prevents accidental double-clicks cleanly without placing temporary duplicate holds on customer cards.",
        ),
    ));
    out.push(verdict_entry(
        match_key(1, 0),
        verdict_new(
            "idempotency",
            [9.5, 8.3],
            "Achieves stronger guarantees without holding database row locks open during external Stripe HTTP calls.",
        ),
    ));
    out.push(verdict_entry(
        match_key(1, 1),
        verdict_new(
            "state-machine",
            [8.9, 5.8],
            "Guards API and mobile client retries at the persistence boundary, whereas UI debounce only blocks browser clicks.",
        ),
    ));
    out.push(verdict_entry(
        match_key(2, 0),
        verdict_new(
            "idempotency",
            [9.6, 8.7],
            "Solves the root cause in 18 lines across 3 files using Stripe's native idempotency contract rather than a 6-file schema change.",
        ),
    ));
    out
}

// --- Localization Helpers (Exact Rust `localize_str`, `round_title`, `round_match_title`) ---

fn localize_str(src: const u8[:], zh: bool) -> const u8[:] {
    if !zh { return src; }
    if bytes_eq(src, "Judge") { return "评审对决"; }
    if bytes_eq(src, "Fix: customers charged twice when a payment is retried") {
        return "修复：支付重试导致客户被重复扣款";
    }
    if bytes_eq(src, "Idempotency key") { return "幂等键校验"; }
    if bytes_eq(src, "Retry guard") { return "内存重试锁"; }
    if bytes_eq(src, "Row lock") { return "数据库行锁"; }
    if bytes_eq(src, "No retries") { return "禁用重试"; }
    if bytes_eq(src, "Webhook dedupe") { return "回调幂等去重"; }
    if bytes_eq(src, "State machine") { return "状态机流转"; }
    if bytes_eq(src, "Button debounce") { return "按钮防抖"; }
    if bytes_eq(src, "Refund later") { return "定时退款补偿"; }
    src
}

fn round_title(ui: const kui_ui::Ui&, round: i64, total_rounds: i64) -> const u8[:] {
    let remaining = max(0, total_rounds - round);
    if remaining == 1 { return kui::tr(ui, "Final", "决赛"); }
    if remaining == 2 { return kui::tr(ui, "Semifinal", "半决赛"); }
    if remaining == 3 { return kui::tr(ui, "Quarterfinal", "四分之一决赛"); }
    kui::tr(ui, "Round 1", "第一轮")
}

fn round_match_title(ui: const kui_ui::Ui&, key: MatchKey, total_rounds: i64) -> u8[..48] {
    var out: u8[..48] = [];
    let base_lbl = round_title(ui, key.round, total_rounds);
    if key.round + 1 == total_rounds {
        out.append(base_lbl);
    } else {
        format(out, base_lbl, " ", key.index + 1);
    }
    out
}

// --- Main Stateful Component (`JudgeBracket`) ---

struct JudgeBracket {
    id_str: u8[..48] = [],
    title: u8[..64] = [],
    task: u8[..128] = [],
    judge: u8[..64] = [],
    contenders: BracketContender[..16] = [],
    has_custom_verdicts: bool = false,
    custom_verdicts: VerdictEntry[..16] = [],
    has_custom_judging: bool = false,
    custom_judging: MatchKey = MatchKey {},
    script: VerdictEntry[..8] = [],
    demo_decided: i64 = 0,
    step_started: f64 = -1.0,
    live: bool = true,
    has_selected_match: bool = false,
    selected_match: MatchKey = MatchKey {},
    has_hovered_match: bool = false,
    hovered_match: MatchKey = MatchKey {},
    has_last_verdict_reason: bool = false,
    last_verdict_reason: u8[..256] = [],
    boot_at: f64 = -1.0,
    measured_width: f32 = 680.0,
    last_viewport_w: f32 = 0.0,
    has_toast: bool = false,
    toast_msg: u8[..128] = [],
    toast_timer: kui::ProToastTimer = kui::ProToastTimer {},
    loading: bool = false,
    empty: bool = false,
    event_queue: JudgeBracketEvent[..16] = [],
}

fn new(id_str: const u8[:] = "judge-bracket") -> JudgeBracket {
    JudgeBracket {
        id_str: buf48(if id_str.len > 0 { id_str } else { "judge-bracket" }),
        title: buf64("Judge"),
        task: buf128("Fix: customers charged twice when a payment is retried"),
        judge: buf64("Claude Opus 4.6"),
        contenders: default_contenders(),
        has_custom_verdicts: false,
        custom_verdicts: [],
        has_custom_judging: false,
        custom_judging: MatchKey {},
        script: default_tournament_script(),
        demo_decided: 0,
        step_started: -1.0,
        live: true,
        has_selected_match: false,
        selected_match: MatchKey {},
        has_hovered_match: false,
        hovered_match: MatchKey {},
        has_last_verdict_reason: false,
        last_verdict_reason: [],
        boot_at: -1.0,
        measured_width: 680.0,
        last_viewport_w: 0.0,
        has_toast: false,
        toast_msg: [],
        toast_timer: kui::ProToastTimer {},
        loading: false,
        empty: false,
        event_queue: [],
    }
}

fn with_title(jb: JudgeBracket, title: const u8[:]) -> JudgeBracket {
    var out = jb;
    out.title = buf64(title);
    out
}

fn with_task(jb: JudgeBracket, task: const u8[:]) -> JudgeBracket {
    var out = jb;
    out.task = buf128(task);
    out
}

fn with_judge(jb: JudgeBracket, judge: const u8[:]) -> JudgeBracket {
    var out = jb;
    out.judge = buf64(judge);
    out
}

fn with_contenders(jb: JudgeBracket, items: const BracketContender[:]) -> JudgeBracket {
    var out = jb;
    out.contenders.resize(0);
    var idx: i64 = 0;
    let lim = min(items.len, 16);
    while idx < lim {
        out.contenders.push(items[idx]);
        idx += 1;
    }
    out
}

fn with_verdicts(
    jb: JudgeBracket,
    entries: const VerdictEntry[:],
    has_judging: bool = false,
    judging: MatchKey = MatchKey {},
) -> JudgeBracket {
    var out = jb;
    out.has_custom_verdicts = true;
    out.custom_verdicts.resize(0);
    var idx: i64 = 0;
    let lim = min(entries.len, 16);
    while idx < lim {
        out.custom_verdicts.push(entries[idx]);
        idx += 1;
    }
    out.has_custom_judging = has_judging;
    out.custom_judging = judging;
    out.live = false;
    out
}

fn with_decided_count(jb: JudgeBracket, count: i64) -> JudgeBracket {
    var out = jb;
    out.demo_decided = max(0, min(count, out.script.len));
    out
}

fn with_live(jb: JudgeBracket, live: bool) -> JudgeBracket {
    var out = jb;
    out.live = live;
    out.step_started = kui_ui::now_secs();
    out
}

fn with_loading(jb: JudgeBracket, loading: bool) -> JudgeBracket {
    var out = jb;
    out.loading = loading;
    out
}

fn with_empty(jb: JudgeBracket, empty: bool) -> JudgeBracket {
    var out = jb;
    out.empty = empty;
    out
}

// --- Bracket Topology & Resolution Helpers (Dynamic Slices + `while` for libtcc -O2 Safety) ---

fn effective_seed_count(jb: const JudgeBracket&) -> i64 {
    let n = jb.contenders.len;
    if n >= 8 { return 8; }
    if n >= 4 { return 4; }
    if n >= 2 { return 2; }
    0
}

fn total_rounds_for_seeds(seeds: i64) -> i64 {
    if seeds == 8 { return 3; }
    if seeds == 4 { return 2; }
    if seeds == 2 { return 1; }
    0
}

fn total_rounds(jb: const JudgeBracket&) -> i64 {
    total_rounds_for_seeds(effective_seed_count(jb))
}

fn round_match_count(seeds: i64, round: i64) -> i64 {
    if seeds < 2 || round < 0 { return 0; }
    seeds >> (round + 1)
}

fn round_offset(seeds: i64, round: i64) -> i64 {
    if round <= 0 { return 0; }
    if round == 1 { return seeds >> 1; }
    (seeds >> 1) + (seeds >> 2)
}

fn flat_match_idx(seeds: i64, key: MatchKey) -> i64 {
    round_offset(seeds, key.round) + key.index
}

fn find_verdict(entries: const VerdictEntry[:], key: MatchKey, limit: i64) -> MatchVerdict, bool {
    let lim = min(entries.len, limit);
    var idx: i64 = 0;
    while idx < lim {
        if match_key_eq(entries[idx].key, key) {
            return entries[idx].verdict, true;
        }
        idx += 1;
    }
    return MatchVerdict {}, false;
}

fn find_match_winner(rm: const ResolvedMatch&) -> BracketContender, bool {
    if !rm.has_verdict { return BracketContender {}, false; }
    if rm.has_upper && bytes_eq(rm.upper.id, rm.verdict.winner_id) {
        return rm.upper, true;
    }
    if rm.has_lower && bytes_eq(rm.lower.id, rm.verdict.winner_id) {
        return rm.lower, true;
    }
    return BracketContender {}, false;
}

fn build_matches_from_slices(
    seeds: i64,
    rounds_n: i64,
    contenders: const BracketContender[:],
    has_custom: bool,
    custom_verdicts: const VerdictEntry[:],
    has_custom_judging: bool,
    custom_judging: MatchKey,
    script: const VerdictEntry[:],
    demo_decided: i64,
) -> ResolvedMatch[..8] {
    var out: ResolvedMatch[..8] = [];
    if seeds < 2 || rounds_n <= 0 { return out; }

    let upto = max(0, min(demo_decided, script.len));
    var has_judging = false;
    var judging_key = MatchKey {};
    if has_custom {
        has_judging = has_custom_judging;
        judging_key = custom_judging;
    } else if upto < script.len {
        has_judging = true;
        judging_key = script[upto].key;
    }

    var r: i64 = 0;
    while r < rounds_n {
        let mc = round_match_count(seeds, r);
        var m_idx: i64 = 0;
        while m_idx < mc {
            let mk = MatchKey { round: r, index: m_idx };
            var has_u = false;
            var up_c = BracketContender {};
            var has_l = false;
            var lo_c = BracketContender {};

            if r == 0 {
                let ui_idx = m_idx * 2;
                let li_idx = m_idx * 2 + 1;
                if ui_idx < contenders.len {
                    has_u = true;
                    up_c = contenders[ui_idx];
                }
                if li_idx < contenders.len {
                    has_l = true;
                    lo_c = contenders[li_idx];
                }
            } else {
                let prev_off = round_offset(seeds, r - 1);
                let pa = out[prev_off + m_idx * 2];
                let pb = out[prev_off + m_idx * 2 + 1];
                let wa, ok_a = find_match_winner(pa);
                let wb, ok_b = find_match_winner(pb);
                has_u = ok_a;
                up_c = wa;
                has_l = ok_b;
                lo_c = wb;
            }

            var has_v = false;
            var v_val = MatchVerdict {};
            if has_u && has_l {
                if has_custom {
                    let fv, ok_v = find_verdict(custom_verdicts, mk, custom_verdicts.len);
                    has_v = ok_v;
                    v_val = fv;
                } else {
                    let fv, ok_v = find_verdict(script, mk, upto);
                    has_v = ok_v;
                    v_val = fv;
                }
            }

            let is_jd = !has_v && has_u && has_l && has_judging && match_key_eq(judging_key, mk);
            out.push(ResolvedMatch {
                key: mk,
                has_upper: has_u,
                upper: up_c,
                has_lower: has_l,
                lower: lo_c,
                has_verdict: has_v,
                verdict: v_val,
                judging: is_jd,
            });
            m_idx += 1;
        }
        r += 1;
    }
    out
}

fn build_matches(jb: const JudgeBracket&) -> ResolvedMatch[..8] {
    let seeds = effective_seed_count(jb);
    let rounds_n = total_rounds_for_seeds(seeds);
    build_matches_from_slices(
        seeds,
        rounds_n,
        jb.contenders,
        jb.has_custom_verdicts,
        jb.custom_verdicts,
        jb.has_custom_judging,
        jb.custom_judging,
        jb.script,
        jb.demo_decided,
    )
}

fn push_event(jb: JudgeBracket&, ev: JudgeBracketEvent) {
    if jb.event_queue.len >= 16 {
        var i: i64 = 1;
        while i < jb.event_queue.len {
            jb.event_queue[i - 1] = jb.event_queue[i];
            i += 1;
        }
        jb.event_queue.resize(15);
    }
    jb.event_queue.push(ev);
}

// Tournament champion once the final round match has been decided.
fn champion(jb: const JudgeBracket&) -> BracketContender, bool {
    let matches = build_matches(jb);
    if matches.len == 0 { return BracketContender {}, false; }
    let final_m = matches[matches.len - 1];
    find_match_winner(final_m)
}

// Select a specific `(round, index)` match (`has_key = false` clears selection to follow live judging).
fn select_match(jb: JudgeBracket&, has_key: bool, key: MatchKey = MatchKey {}) {
    jb.has_selected_match = has_key;
    jb.selected_match = key;
    if has_key {
        push_event(jb, JudgeBracketEvent.MatchSelected { key: key });
    }
}

fn select_match(jb: JudgeBracket&, key: MatchKey) {
    select_match(jb, true, key);
}

// Advance one match decision in the built-in tournament walkthrough (`0..=script.len`).
fn step_tournament(jb: JudgeBracket&) {
    if jb.script.len == 0 { return; }
    jb.has_custom_verdicts = false;
    jb.has_custom_judging = false;
    jb.demo_decided = (jb.demo_decided + 1) % (jb.script.len + 1);
    jb.step_started = kui_ui::now_secs();
    push_event(jb, JudgeBracketEvent.StepAdvanced { decided_count: jb.demo_decided });
}

// Reset tournament progression back to `0` decided matches.
fn reset(jb: JudgeBracket&) {
    jb.demo_decided = 0;
    jb.has_selected_match = false;
    jb.step_started = kui_ui::now_secs();
    push_event(jb, JudgeBracketEvent.Reset);
}

// Accept and emit `WinnerPicked` for `contender`, launching a floating auto-expiring toast.
fn pick_winner(jb: JudgeBracket&, contender: BracketContender, zh: bool = false) {
    let use_zh = zh || kui::ui_language() == kui::UiLanguage.Chinese;
    var msg: u8[..128] = [];
    if use_zh {
        format(msg, "已选用方案：", localize_str(contender.name, true));
    } else {
        format(msg, "Selected winner: ", contender.name);
    }
    jb.has_toast = true;
    jb.toast_msg = msg;
    jb.toast_timer = kui::ProToastTimer {
        started: kui_ui::now_secs(),
        paused: 0.0,
        hover_start: -1.0,
    };
    push_event(jb, JudgeBracketEvent.WinnerPicked { contender: contender });
}

fn events(jb: const JudgeBracket&) -> const JudgeBracketEvent[:] {
    jb.event_queue
}

fn drain_events(jb: JudgeBracket&) -> JudgeBracketEvent[..16] {
    var out: JudgeBracketEvent[..16] = [];
    var idx: i64 = 0;
    while idx < jb.event_queue.len {
        out.push(jb.event_queue[idx]);
        idx += 1;
    }
    jb.event_queue.resize(0);
    out
}

// --- Match Slice Query & Spotlight Helpers ---

fn find_active_judging(matches: const ResolvedMatch[:]) -> MatchKey, bool {
    var idx: i64 = 0;
    while idx < matches.len {
        if matches[idx].judging {
            return matches[idx].key, true;
        }
        idx += 1;
    }
    return MatchKey {}, false;
}

fn count_decided(matches: const ResolvedMatch[:]) -> i64 {
    var cnt: i64 = 0;
    var idx: i64 = 0;
    while idx < matches.len {
        if matches[idx].has_verdict { cnt += 1; }
        idx += 1;
    }
    cnt
}

fn find_match_by_key(matches: const ResolvedMatch[:], key: MatchKey) -> i64 {
    var idx: i64 = 0;
    while idx < matches.len {
        if match_key_eq(matches[idx].key, key) { return idx; }
        idx += 1;
    }
    -1
}

fn find_hovered_match(matches: const ResolvedMatch[:], ui: const kui_ui::Ui&, base: u64) -> MatchKey, bool {
    var idx: i64 = 0;
    while idx < matches.len {
        let mk = matches[idx].key;
        if ui.is_hovered(mbtn_eid(base, mk.round, mk.index))
            || ui.is_hovered(mstack_eid(base, mk.round, mk.index))
        {
            return mk, true;
        }
        idx += 1;
    }
    return MatchKey {}, false;
}

fn find_clicked_match(matches: const ResolvedMatch[:], ui: const kui_ui::Ui&, base: u64) -> MatchKey, bool {
    var idx: i64 = 0;
    while idx < matches.len {
        let mk = matches[idx].key;
        if ui.was_clicked(mbtn_eid(base, mk.round, mk.index))
            || ui.was_clicked(mstack_eid(base, mk.round, mk.index))
        {
            return mk, true;
        }
        idx += 1;
    }
    return MatchKey {}, false;
}

fn find_focused_match(matches: const ResolvedMatch[:], ui: const kui_ui::Ui&, base: u64) -> MatchKey, bool {
    var idx: i64 = 0;
    while idx < matches.len {
        let mk = matches[idx].key;
        if ui.is_focused(mbtn_eid(base, mk.round, mk.index))
            || ui.is_focused(mstack_eid(base, mk.round, mk.index))
        {
            return mk, true;
        }
        idx += 1;
    }
    return MatchKey {}, false;
}

fn is_lineage(lhs: MatchKey, rhs: MatchKey) -> bool {
    if lhs.round == rhs.round {
        return lhs.index == rhs.index;
    }
    if lhs.round < rhs.round {
        return (lhs.index >> (rhs.round - lhs.round)) == rhs.index;
    }
    (rhs.index >> (lhs.round - rhs.round)) == lhs.index
}

fn cids_contains(cids: const ContenderIdBuf[:], target: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < cids.len {
        if bytes_eq(cids[idx].id, target) { return true; }
        idx += 1;
    }
    false
}

fn collect_spotlight_cids(matches: const ResolvedMatch[:], has_spotlight: bool, hk: MatchKey) -> ContenderIdBuf[..2] {
    var out: ContenderIdBuf[..2] = [];
    if !has_spotlight { return out; }
    let pos = find_match_by_key(matches, hk);
    if pos < 0 { return out; }
    let hm = matches[pos];
    if hm.has_upper {
        out.push(ContenderIdBuf { id: hm.upper.id });
    }
    if hm.has_lower {
        out.push(ContenderIdBuf { id: hm.lower.id });
    }
    out
}

fn compute_match_opacities(
    ui: kui_ui::Ui&,
    base: u64,
    matches: const ResolvedMatch[:],
    has_spotlight: bool,
    hk: MatchKey,
    cids: const ContenderIdBuf[:],
) -> f32[..8] {
    var out: f32[..8] = [];
    var idx: i64 = 0;
    while idx < matches.len {
        let rm = matches[idx];
        let mk = rm.key;
        var lit = true;
        if has_spotlight {
            if match_key_eq(mk, hk) {
                lit = true;
            } else if is_lineage(mk, hk) {
                if cids.len == 0 {
                    lit = true;
                } else if mk.round < hk.round {
                    let win_in = rm.has_verdict && cids_contains(cids, rm.verdict.winner_id);
                    let open_in = !rm.has_verdict && (
                        (rm.has_upper && cids_contains(cids, rm.upper.id))
                        || (rm.has_lower && cids_contains(cids, rm.lower.id))
                    );
                    lit = win_in || open_in;
                } else {
                    let empty_both = !rm.has_upper && !rm.has_lower;
                    let slot_in = (rm.has_upper && cids_contains(cids, rm.upper.id))
                        || (rm.has_lower && cids_contains(cids, rm.lower.id));
                    lit = empty_both || slot_in;
                }
            } else {
                lit = false;
            }
        }
        let target_op: f32 = if lit { 1.0 } else { 0.34 };
        out.push(kui::pro_spring_f32(ui, mop_eid(base, mk.round, mk.index), target_op, 0.22));
        idx += 1;
    }
    out
}

// --- Symmetric Binary-Tree Slot Geometry & Two-Pass Connector Arms ---

fn compute_slot_centers(seeds: i64, total_rounds_n: i64) -> SlotCenter[..8] {
    var out: SlotCenter[..8] = [];
    if seeds < 2 || total_rounds_n <= 0 { return out; }

    let r0_matches = round_match_count(seeds, 0);
    var m0: i64 = 0;
    while m0 < r0_matches {
        let base_y: f32 = m0 * ROUND0_STRIDE;
        out.push(SlotCenter { cy_u: base_y + 20.0, cy_l: base_y + 64.0 });
        m0 += 1;
    }

    var r: i64 = 1;
    while r < total_rounds_n {
        let mc = round_match_count(seeds, r);
        let prev_off = round_offset(seeds, r - 1);
        var m_idx: i64 = 0;
        while m_idx < mc {
            let pa = out[prev_off + m_idx * 2];
            let pb = out[prev_off + m_idx * 2 + 1];
            out.push(SlotCenter {
                cy_u: (pa.cy_u + pa.cy_l) * 0.5,
                cy_l: (pb.cy_u + pb.cy_l) * 0.5,
            });
            m_idx += 1;
        }
        r += 1;
    }
    out
}

fn resolve_arm_state(
    has_verdict: bool,
    winner_id: const u8[:],
    has_slot: bool,
    slot_id: const u8[:],
    has_champ: bool,
    champ_id: const u8[:],
) -> ArmState {
    if !has_verdict { return ArmState.Open; }
    if has_slot && bytes_eq(slot_id, winner_id) {
        if has_champ && bytes_eq(champ_id, winner_id) {
            return ArmState.ChampPath;
        }
        return ArmState.Won;
    }
    ArmState.Lost
}

fn build_arms_list(
    ui: kui_ui::Ui&,
    base: u64,
    seeds: i64,
    total_rounds_n: i64,
    matches: const ResolvedMatch[:],
    centers: const SlotCenter[:],
    col_w: f32,
    col_gap: f32,
    has_champ: bool,
    champ_id: const u8[:],
    has_spotlight: bool,
    hk: MatchKey,
    cids: const ContenderIdBuf[:],
) -> BracketArm[..16] {
    var out: BracketArm[..16] = [];
    if total_rounds_n <= 1 { return out; }

    var arm_idx: i64 = 0;
    var r: i64 = 0;
    while r < total_rounds_n - 1 {
        let x_right = r * (col_w + col_gap) + col_w;
        let x_next_left = (r + 1) * (col_w + col_gap);
        let cur_off = round_offset(seeds, r);
        let next_off = round_offset(seeds, r + 1);
        let mc = round_match_count(seeds, r);

        var m_idx: i64 = 0;
        while m_idx < mc {
            let flat = cur_off + m_idx;
            let rm = matches[flat];
            let ctr = centers[flat];
            let dst_idx = m_idx / 2;
            let dst_mk = MatchKey { round: r + 1, index: dst_idx };
            let next_ctr = centers[next_off + dst_idx];
            let next_cy = if (m_idx % 2) == 0 { next_ctr.cy_u } else { next_ctr.cy_l };

            let up_st = resolve_arm_state(rm.has_verdict, rm.verdict.winner_id, rm.has_upper, rm.upper.id, has_champ, champ_id);
            let lo_st = resolve_arm_state(rm.has_verdict, rm.verdict.winner_id, rm.has_lower, rm.lower.id, has_champ, champ_id);

            // Upper arm
            let up_spt = has_spotlight
                && is_lineage(rm.key, hk)
                && is_lineage(dst_mk, hk)
                && rm.has_upper
                && cids_contains(cids, rm.upper.id)
                && up_st != ArmState.Lost;
            let up_vis_target: f32 = if !has_spotlight {
                1.0
            } else if up_spt {
                1.0
            } else if match_key_eq(rm.key, hk) && up_st != ArmState.Lost {
                0.88
            } else {
                0.28
            };
            let up_vis = kui::pro_spring_f32(ui, arm_op_eid(base, arm_idx), up_vis_target, 0.22);
            let up_spt_a = kui::pro_spring_f32(ui, arm_sp_eid(base, arm_idx), if up_spt { 1.0 } else { 0.0 }, 0.22);
            arm_idx += 1;
            out.push(BracketArm {
                x0: x_right,
                y0: ctr.cy_u,
                x1: x_next_left,
                y1: next_cy,
                state: up_st,
                vis_a: up_vis,
                spt_a: up_spt_a,
            });

            // Lower arm
            let lo_spt = has_spotlight
                && is_lineage(rm.key, hk)
                && is_lineage(dst_mk, hk)
                && rm.has_lower
                && cids_contains(cids, rm.lower.id)
                && lo_st != ArmState.Lost;
            let lo_vis_target: f32 = if !has_spotlight {
                1.0
            } else if lo_spt {
                1.0
            } else if match_key_eq(rm.key, hk) && lo_st != ArmState.Lost {
                0.88
            } else {
                0.28
            };
            let lo_vis = kui::pro_spring_f32(ui, arm_op_eid(base, arm_idx), lo_vis_target, 0.22);
            let lo_spt_a = kui::pro_spring_f32(ui, arm_sp_eid(base, arm_idx), if lo_spt { 1.0 } else { 0.0 }, 0.22);
            arm_idx += 1;
            out.push(BracketArm {
                x0: x_right,
                y0: ctr.cy_l,
                x1: x_next_left,
                y1: next_cy,
                state: lo_st,
                vis_a: lo_vis,
                spt_a: lo_spt_a,
            });

            m_idx += 1;
        }
        r += 1;
    }
    out
}

// Dashed orthogonal bracket arm (`step = 6.5`, dash `2.8`, stroke `1.4`, exact Rust `paint_dashed_arm`).
fn paint_dashed_arm(
    dl: kui_ui::DrawList&,
    pb: kui_ui::PathBuilder&,
    x0: f32,
    y0: f32,
    x1: f32,
    y1: f32,
    col: kgpui::Hsla,
) {
    let xm = (x0 + x1) * 0.5;
    let xs: f32[4] = [x0, xm, xm, x1];
    let ys: f32[4] = [y0, y0, y1, y1];
    var seg_i: i64 = 0;
    while seg_i < 3 {
        let ax = xs[seg_i];
        let ay = ys[seg_i];
        let bx = xs[seg_i + 1];
        let by = ys[seg_i + 1];
        let dx = bx - ax;
        let dy = by - ay;
        let len = sqrt((dx * dx + dy * dy) as f64) as f32;
        if len >= 1.5 {
            let step: f32 = 6.5;
            let count = ceil((len / step) as f64) as i64;
            var di: i64 = 0;
            while di < count {
                let t0 = (di * step) / len;
                let t1 = min(1.0, (di * step + 2.8) / len);
                if t1 > t0 {
                    pb.reset();
                    pb.move_to(kui_ui::point(ax + dx * t0, ay + dy * t0));
                    pb.line_to(kui_ui::point(ax + dx * t1, ay + dy * t1));
                    pb.stroke_into(dl, 1.4, col, false);
                }
                di += 1;
            }
        }
        seg_i += 1;
    }
}

// Horizontal-first rounded orthogonal connector (`r = 6.0`) with traveling trail glow
// (exact 1:1 port of Rust `pro_connector_pulse(..., vertical_first = false)`).
fn paint_horizontal_connector_pulse(
    dl: kui_ui::DrawList&,
    path: kui_ui::PathBuilder&,
    seg: kui_ui::PathBuilder&,
    x0: f32,
    y0: f32,
    x1: f32,
    y1: f32,
    radius: f32,
    base_color: kgpui::Hsla,
    pulse_color: kgpui::Hsla,
    has_pulse: bool,
    progress: f32,
    stroke_w: f32,
) {
    path.reset();
    let xm = (x0 + x1) * 0.5;
    let dy = y1 - y0;
    let dx1 = xm - x0;
    let dx2 = x1 - xm;
    let rad = max(0.0, min(radius, min(abs(dy) * 0.5, min(abs(dx1), abs(dx2)))));

    if rad < 1.0 || abs(dy) < 1.0 {
        path.move_to(kui_ui::point(x0, y0));
        var k: i64 = 1;
        while k <= 40 {
            let t: f32 = k / 40.0;
            path.line_to(kui_ui::point(x0 + (x1 - x0) * t, y0 + dy * t));
            k += 1;
        }
    } else {
        let sy: f32 = if dy >= 0.0 { 1.0 } else { -1.0 };
        let sx1: f32 = if dx1 >= 0.0 { 1.0 } else { -1.0 };
        let sx2: f32 = if dx2 >= 0.0 { 1.0 } else { -1.0 };

        let bx = xm - sx1 * rad;
        let by = y0;
        let c1x = xm;
        let c1y = y0;
        let dx_pt = xm;
        let dy_pt = y0 + sy * rad;
        let ex_pt = xm;
        let ey_pt = y1 - sy * rad;
        let c2x = xm;
        let c2y = y1;
        let fx = xm + sx2 * rad;
        let fy = y1;

        path.move_to(kui_ui::point(x0, y0));
        path.line_to(kui_ui::point(bx, by));

        var k1: i64 = 1;
        while k1 <= 8 {
            let u: f32 = k1 / 8.0;
            let inv = 1.0 - u;
            let qx = inv * inv * bx + 2.0 * inv * u * c1x + u * u * dx_pt;
            let qy = inv * inv * by + 2.0 * inv * u * c1y + u * u * dy_pt;
            path.line_to(kui_ui::point(qx, qy));
            k1 += 1;
        }

        var k2: i64 = 1;
        while k2 <= 10 {
            let u: f32 = k2 / 10.0;
            path.line_to(kui_ui::point(xm, dy_pt + (ey_pt - dy_pt) * u));
            k2 += 1;
        }

        var k3: i64 = 1;
        while k3 <= 8 {
            let u: f32 = k3 / 8.0;
            let inv = 1.0 - u;
            let qx = inv * inv * ex_pt + 2.0 * inv * u * c2x + u * u * fx;
            let qy = inv * inv * ey_pt + 2.0 * inv * u * c2y + u * u * fy;
            path.line_to(kui_ui::point(qx, qy));
            k3 += 1;
        }

        path.line_to(kui_ui::point(x1, y1));
    }

    if path.pts.len < 2 { return; }
    path.stroke_into(dl, stroke_w, base_color, false);

    if has_pulse {
        let prog = kui_ui::clamp01(progress);
        let n_seg = path.pts.len - 1;
        let total = n_seg as f32;
        let head = prog * total;
        let span = max(3.0, total * 0.24);
        var j: i64 = 0;
        while j < n_seg {
            let mid: f32 = j + 0.5;
            let dist = abs(mid - head);
            if dist <= span {
                let falloff = kui_ui::clamp01(1.0 - dist / span);
                let alpha = falloff * falloff;
                seg.reset();
                seg.move_to(path.pts[j]);
                seg.line_to(path.pts[j + 1]);
                seg.stroke_into(dl, stroke_w + 0.6 * alpha, pulse_color.opacity(alpha), false);
            }
            j += 1;
        }
    }
}

// Two-pass bracket arm canvas: Pass 1 paints Lost & Open arms; Pass 2 paints Won & ChampPath arms on top.
fn paint_arms_canvas(
    ui: kui_ui::Ui&,
    canvas_eid: u64,
    actual_w: f32,
    bracket_h: f32,
    arms: const BracketArm[:],
    rail_col: kgpui::Hsla,
    won_col: kgpui::Hsla,
    path_blue: kgpui::Hsla,
    has_pulse: bool,
    pulse_t: f32,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var path = kui_ui::PathBuilder { .. };
    var seg = kui_ui::PathBuilder { .. };
    let pulse_col = kui_ui::rgb(0xc6e6ff);

    // Pass 1: Lost & Open arms
    var i1: i64 = 0;
    while i1 < arms.len {
        let arm = arms[i1];
        if arm.state == ArmState.Lost {
            paint_dashed_arm(dl, path, arm.x0, arm.y0, arm.x1, arm.y1, rail_col.opacity(rail_col.a * arm.vis_a));
        } else if arm.state == ArmState.Open {
            let base_c = kui::pro_mix_color(rail_col, path_blue, arm.spt_a * 0.72);
            paint_horizontal_connector_pulse(
                dl,
                path,
                seg,
                arm.x0,
                arm.y0,
                arm.x1,
                arm.y1,
                6.0,
                base_c.opacity(base_c.a * arm.vis_a),
                pulse_col,
                has_pulse && arm.spt_a > 0.25,
                pulse_t,
                1.4 + 0.35 * arm.spt_a,
            );
        }
        i1 += 1;
    }

    // Pass 2: Won & ChampPath arms cleanly on top
    var i2: i64 = 0;
    while i2 < arms.len {
        let arm = arms[i2];
        if arm.state == ArmState.Won {
            let base_c = kui::pro_mix_color(won_col, path_blue, arm.spt_a);
            paint_horizontal_connector_pulse(
                dl,
                path,
                seg,
                arm.x0,
                arm.y0,
                arm.x1,
                arm.y1,
                6.0,
                base_c.opacity(base_c.a * arm.vis_a),
                pulse_col,
                has_pulse && arm.spt_a > 0.25,
                pulse_t,
                1.55 + 0.30 * arm.spt_a,
            );
        } else if arm.state == ArmState.ChampPath {
            paint_horizontal_connector_pulse(
                dl,
                path,
                seg,
                arm.x0,
                arm.y0,
                arm.x1,
                arm.y1,
                6.0,
                path_blue.opacity(path_blue.a * arm.vis_a),
                pulse_col,
                has_pulse,
                pulse_t,
                1.85 + 0.25 * arm.spt_a,
            );
        }
        i2 += 1;
    }

    kui_ui::canvas_el(ui, actual_w, bracket_h, dl.vertices)
        .id_u64(canvas_eid)
        .absolute()
        .top(0.0)
        .left(0.0)
}

// --- Shared Visual Micro-Primitives (Spinner, Brand Mark, Rolling Numbers, Tactile, Pro Button) ---

fn render_spinning_ring(
    ui: kui_ui::Ui&,
    side: f32,
    stroke: f32,
    col: kgpui::Hsla,
    elapsed_s: f32,
    active: bool,
) -> kui_ui::El {
    let ang = if active { (elapsed_s / 0.85) * TAU } else { -FRAC_PI_2 };
    let ctr = side * 0.5;
    let rad = (side - stroke) * 0.5;
    var dl = kui_ui::DrawList { .. };
    if rad > 1.0 {
        var pb = kui_ui::PathBuilder { .. };
        pb.add_circle(ctr, ctr, rad, 20);
        pb.stroke_into(dl, stroke, col.opacity(0.25), true);
        pb.reset();
        pb.add_arc(ctr, ctr, rad, ang, ang + FRAC_PI_2, 8);
        pb.stroke_into(dl, stroke, col, false);
    }
    kui_ui::canvas_el(ui, side, side, dl.vertices).flex_none()
}

fn build_brand_mark(ui: kui_ui::Ui&, brand: const u8[:], side: f32, ink: kgpui::Hsla) -> kui_ui::El {
    let artwork = kui::pro_app_artwork(brand);
    if artwork.len > 0 {
        return kui_ui::svg_el(ui, artwork, side, 24.0, ink);
    }
    let bm, has_bm = kui::infer_app_brand(brand);
    if has_bm {
        return kui::brand_mark_el(ui, bm, side, ink);
    }
    kui::pro_icon(ui, kui::ProIcon.Sparkles, max(10.0, side - 1.0), ink)
}

fn rolling_decided_el(
    ui: kui_ui::Ui&,
    eid: u64,
    decided: i64,
    total: i64,
    color: kgpui::Hsla,
) -> kui_ui::El {
    let shown, dy = kui::pro_rolling_value(ui, eid, decided);
    let rounded = floor(max(0.0, shown) + 0.5) as i64;
    var buf: u8[..24] = [];
    format(buf, rounded, "/", total);
    kui_ui::text_el(ui, buf)
        .relative()
        .top(dy)
        .text_size(12.0)
        .font_medium()
        .text_color(color)
        .whitespace_nowrap()
}

fn rolling_score1_el(
    ui: kui_ui::Ui&,
    eid: u64,
    score: f32,
    size_px: f32,
    semibold: bool,
    medium: bool,
    color: kgpui::Hsla,
) -> kui_ui::El {
    let shown, dy = kui::pro_rolling_value(ui, eid, score);
    let tenths = floor(max(0.0, shown) * 10.0 + 0.5) as i64;
    let whole = tenths / 10;
    let frac = tenths % 10;
    var buf: u8[..16] = [];
    format(buf, whole, ".", frac);
    var txt = kui_ui::text_el(ui, buf)
        .relative()
        .top(dy)
        .text_size(size_px)
        .text_color(color)
        .whitespace_nowrap()
        .flex_none();
    if semibold {
        txt = txt.font_semibold();
    } else if medium {
        txt = txt.font_medium();
    }
    txt
}

// Fixed-hitbox press-physics tactile surface matching Rust `pro_tactile`.
fn jb_tactile(
    ui: kui_ui::Ui&,
    eid: u64,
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
    let hov = kui::pro_snappy(ui, eid_key(eid, "t-hov"), ui.is_hovered(eid));
    let down = kui::pro_snappy(ui, eid_key(eid, "t-prs"), ui.control_pressed(eid));
    let bg_cur = kui::pro_mix_color(rest_bg, hover_bg, hov);
    let bdr_cur = kui::pro_mix_color(rest_border, hover_border, hov);
    let ix: f32 = if rm { 0.0 } else { min(2.0, 1.2 * down) };
    let iy: f32 = if rm { 0.0 } else { min(1.3, 0.8 * down) };
    let face_rad = max(3.0, radius - iy * 0.5);

    var wrap = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(aria)
        .tab_index(0)
        .relative()
        .rounded(radius)
        .cursor_pointer()
        .focus_ring(p.focus);

    if selected {
        wrap = wrap.selected(true);
    }

    if bg_cur.a > 0.001 || bdr_cur.a > 0.001 {
        var face = kui_ui::div(ui)
            .absolute()
            .top(iy)
            .left(ix)
            .right(ix)
            .bottom(iy)
            .rounded(face_rad)
            .bg(bg_cur);
        if bdr_cur.a > 0.001 {
            face = face.border_1().border_color(bdr_cur);
        }
        wrap = wrap.child(face);
    }

    wrap.child(
        kui_ui::div(ui)
            .relative()
            .top(if rm { 0.0 } else { 0.5 * down })
            .w_full()
            .h_full()
            .child(content),
    )
}

// Compact spring-tactile Pro button matching Rust `pro_btn(..., small = true)`.
fn jb_pro_btn(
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

// --- Section Builders (Cleanly Extracted for libtcc -O2 Safety) ---

fn build_slot(
    ui: kui_ui::Ui&,
    base: u64,
    p: kui::ProPalette,
    has_contender: bool,
    contender: const BracketContender&,
    has_score: bool,
    score: f32,
    is_winner: bool,
    is_loser: bool,
    is_judging: bool,
    is_final_slot: bool,
    has_champ: bool,
    champ_id: const u8[:],
    round: i64,
    index: i64,
    is_upper: bool,
    card_bg: kgpui::Hsla,
    hint_bg: kgpui::Hsla,
    path_blue: kgpui::Hsla,
    brand_fg: kgpui::Hsla,
    zh: bool,
) -> kui_ui::El {
    if !has_contender {
        return kui_ui::div(ui)
            .w_full()
            .h(SLOT_H)
            .px_pad(10.0)
            .rounded(10.0)
            .bg(hint_bg)
            .border_1()
            .border_color(p.line_strong)
            .flex_row()
            .items_center()
            .child(
                kui_ui::text_el(ui, kui::tr(ui, "To be decided", "待晋级"))
                    .text_size(11.5)
                    .text_color(p.faint)
                    .truncate(),
            );
    }

    let on_champ_way = has_champ && bytes_eq(champ_id, contender.id) && (is_winner || is_final_slot);
    let cname = localize_str(contender.name, zh);
    let bdr = if on_champ_way { path_blue.opacity(0.55) } else { p.line };

    let name_el = if is_judging {
        kui::pro_shimmer_text(
            ui,
            slot_shim_eid(base, round, index, is_upper),
            cname,
            p.ink,
            p.strong,
            12.5,
            17.0,
        )
    } else {
        kui_ui::text_el(ui, cname)
            .text_size(12.5)
            .font_medium()
            .text_color(if is_loser { p.muted } else { p.ink })
            .truncate()
    };

    var row = kui_ui::div(ui)
        .w_full()
        .h(SLOT_H)
        .px_pad(10.0)
        .rounded(10.0)
        .bg(if is_loser { kgpui::transparent_black() } else { card_bg })
        .border_1()
        .border_color(bdr)
        .when(!is_loser && !p.dark) { it.shadow(jb_shadow_xs()) }
        .opacity(if is_loser { 0.48 } else { 1.0 })
        .flex_row()
        .items_center()
        .gap(7.0)
        .child(
            kui_ui::div(ui)
                .size(18.0)
                .flex_none()
                .rounded(5.0)
                .bg(card_bg)
                .border_1()
                .border_color(p.line)
                .flex_row()
                .items_center()
                .justify_center()
                .child(build_brand_mark(ui, contender.brand, 11.0, p.ink)),
        )
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .overflow_hidden()
                .child(name_el),
        );

    if is_final_slot && is_winner && has_champ {
        row = row.child(kui::pro_svg(ui, TROPHY_CUP_SVG, 13.0, 24.0, brand_fg));
    } else if is_winner {
        row = row.child(kui::pro_check_draw(
            ui,
            slot_chk_eid(base, round, index, is_upper),
            true,
            12.0,
            false,
            p.green,
        ));
    }

    if has_score {
        row = row.child(rolling_score1_el(
            ui,
            slot_sc_eid(base, round, index, is_upper),
            score,
            11.5,
            is_winner,
            false,
            if is_winner { p.strong } else { p.muted },
        ));
    }

    row
}

fn build_stacked_bracket(
    ui: kui_ui::Ui&,
    base: u64,
    p: kui::ProPalette,
    seeds: i64,
    total_rounds_n: i64,
    matches: const ResolvedMatch[:],
    match_ops: const f32[:],
    inspected_key: MatchKey,
    has_champ: bool,
    champ_id: const u8[:],
    card_bg: kgpui::Hsla,
    well_bg: kgpui::Hsla,
    hint_bg: kgpui::Hsla,
    path_blue: kgpui::Hsla,
    brand_fg: kgpui::Hsla,
    hover_border: kgpui::Hsla,
    rm: bool,
    zh: bool,
) -> kui_ui::El {
    var col = kui_ui::div(ui).w_full().flex_col().gap(12.0);
    var r: i64 = 0;
    while r < total_rounds_n {
        col = col.child(
            kui_ui::text_el(ui, round_title(ui, r, total_rounds_n))
                .text_size(11.0)
                .font_medium()
                .text_color(p.muted),
        );
        let off = round_offset(seeds, r);
        let mc = round_match_count(seeds, r);
        let is_fin = r + 1 == total_rounds_n;
        var m_idx: i64 = 0;
        while m_idx < mc {
            let flat = off + m_idx;
            let cur_m = matches[flat];
            let mk = cur_m.key;
            let is_sel = match_key_eq(mk, inspected_key);
            let m_op = if flat < match_ops.len { match_ops[flat] } else { 1.0 };
            let up_won = cur_m.has_verdict && cur_m.has_upper && bytes_eq(cur_m.upper.id, cur_m.verdict.winner_id);
            let lo_won = cur_m.has_verdict && cur_m.has_lower && bytes_eq(cur_m.lower.id, cur_m.verdict.winner_id);

            let inner_stack = kui_ui::div(ui)
                .w_full()
                .p(6.0)
                .flex_col()
                .gap(4.0)
                .child(build_slot(
                    ui, base, p,
                    cur_m.has_upper, cur_m.upper,
                    cur_m.has_verdict, cur_m.verdict.scores[0],
                    up_won, lo_won, cur_m.judging, is_fin,
                    has_champ, champ_id, mk.round, mk.index, true,
                    card_bg, hint_bg, path_blue, brand_fg, zh,
                ))
                .child(build_slot(
                    ui, base, p,
                    cur_m.has_lower, cur_m.lower,
                    cur_m.has_verdict, cur_m.verdict.scores[1],
                    lo_won, up_won, cur_m.judging, is_fin,
                    has_champ, champ_id, mk.round, mk.index, false,
                    card_bg, hint_bg, path_blue, brand_fg, zh,
                ));

            let aria_title = round_match_title(ui, mk, total_rounds_n);
            let stack_card = jb_tactile(
                ui,
                mstack_eid(base, mk.round, mk.index),
                aria_title,
                12.0,
                if is_sel { well_bg } else { kgpui::transparent_black() },
                well_bg,
                if is_sel { path_blue.opacity(0.5) } else { p.line },
                if is_sel { path_blue.opacity(0.75) } else { hover_border },
                is_sel,
                rm,
                p,
                inner_stack,
            )
                .w_full()
                .opacity(m_op);

            col = col.child(stack_card);
            m_idx += 1;
        }
        r += 1;
    }
    col
}

fn build_col_heads(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    total_rounds_n: i64,
    actual_w: f32,
    col_w: f32,
    col_gap: f32,
) -> kui_ui::El {
    var row = kui_ui::div(ui)
        .w(actual_w)
        .pb(8.0)
        .flex_row()
        .gap(col_gap);
    var r: i64 = 0;
    while r < total_rounds_n {
        row = row.child(
            kui_ui::div(ui)
                .w(col_w)
                .child(
                    kui_ui::text_el(ui, round_title(ui, r, total_rounds_n))
                        .text_size(11.0)
                        .font_medium()
                        .text_color(p.muted),
                ),
        );
        r += 1;
    }
    row
}

fn build_columns_bracket(
    ui: kui_ui::Ui&,
    base: u64,
    p: kui::ProPalette,
    seeds: i64,
    total_rounds_n: i64,
    matches: const ResolvedMatch[:],
    match_ops: const f32[:],
    centers: const SlotCenter[:],
    arms: const BracketArm[:],
    actual_w: f32,
    bracket_h: f32,
    col_w: f32,
    col_gap: f32,
    inspected_key: MatchKey,
    has_champ: bool,
    champ_id: const u8[:],
    card_bg: kgpui::Hsla,
    well_bg: kgpui::Hsla,
    hint_bg: kgpui::Hsla,
    rail_col: kgpui::Hsla,
    won_col: kgpui::Hsla,
    path_blue: kgpui::Hsla,
    brand_fg: kgpui::Hsla,
    hover_border: kgpui::Hsla,
    has_pulse: bool,
    pulse_t: f32,
    rm: bool,
    zh: bool,
) -> kui_ui::El {
    let col_heads = build_col_heads(ui, p, total_rounds_n, actual_w, col_w, col_gap);
    let lines_canvas = paint_arms_canvas(
        ui,
        bracket_arms_eid(base),
        actual_w,
        bracket_h,
        arms,
        rail_col,
        won_col,
        path_blue,
        has_pulse,
        pulse_t,
    );

    var bracket_canvas = kui_ui::div(ui)
        .id_u64(bracket_canvas_eid(base))
        .w(actual_w)
        .h(bracket_h)
        .relative()
        .child(lines_canvas);

    var r: i64 = 0;
    while r < total_rounds_n {
        let col_x = r * (col_w + col_gap);
        let is_fin = r + 1 == total_rounds_n;
        let off = round_offset(seeds, r);
        let mc = round_match_count(seeds, r);
        var m_idx: i64 = 0;
        while m_idx < mc {
            let flat = off + m_idx;
            let cur_m = matches[flat];
            let ctr = centers[flat];
            let top_y = ctr.cy_u - 20.0;
            let box_h = (ctr.cy_l + 20.0) - top_y;
            let mk = cur_m.key;
            let is_sel = match_key_eq(mk, inspected_key);
            let m_op = if flat < match_ops.len { match_ops[flat] } else { 1.0 };
            let up_won = cur_m.has_verdict && cur_m.has_upper && bytes_eq(cur_m.upper.id, cur_m.verdict.winner_id);
            let lo_won = cur_m.has_verdict && cur_m.has_lower && bytes_eq(cur_m.lower.id, cur_m.verdict.winner_id);

            let match_inner = kui_ui::div(ui)
                .w_full()
                .h_full()
                .flex_col()
                .justify_between()
                .child(build_slot(
                    ui, base, p,
                    cur_m.has_upper, cur_m.upper,
                    cur_m.has_verdict, cur_m.verdict.scores[0],
                    up_won, lo_won, cur_m.judging, is_fin,
                    has_champ, champ_id, mk.round, mk.index, true,
                    card_bg, hint_bg, path_blue, brand_fg, zh,
                ))
                .child(build_slot(
                    ui, base, p,
                    cur_m.has_lower, cur_m.lower,
                    cur_m.has_verdict, cur_m.verdict.scores[1],
                    lo_won, up_won, cur_m.judging, is_fin,
                    has_champ, champ_id, mk.round, mk.index, false,
                    card_bg, hint_bg, path_blue, brand_fg, zh,
                ));

            let aria_title = round_match_title(ui, mk, total_rounds_n);
            let match_btn = jb_tactile(
                ui,
                mbtn_eid(base, mk.round, mk.index),
                aria_title,
                11.0,
                kgpui::transparent_black(),
                well_bg,
                if is_sel { path_blue.opacity(0.45) } else { kgpui::transparent_black() },
                if is_sel { path_blue.opacity(0.75) } else { hover_border },
                is_sel,
                rm,
                p,
                match_inner,
            )
                .absolute()
                .left(col_x)
                .top(top_y)
                .w(col_w)
                .h(box_h)
                .opacity(m_op);

            bracket_canvas = bracket_canvas.child(match_btn);
            m_idx += 1;
        }
        r += 1;
    }

    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .child(col_heads)
        .child(bracket_canvas)
}

fn build_answer_card(
    ui: kui_ui::Ui&,
    base: u64,
    p: kui::ProPalette,
    has_contender: bool,
    contender: const BracketContender&,
    has_score: bool,
    score: f32,
    won: bool,
    lost: bool,
    is_upper: bool,
    stacked: bool,
    card_bg: kgpui::Hsla,
    well_bg: kgpui::Hsla,
    path_blue: kgpui::Hsla,
    zh: bool,
) -> kui_ui::El {
    if !has_contender {
        var empty_card = kui_ui::div(ui)
            .id_u64(ans_card_eid(base, is_upper))
            .min_w_0()
            .p(12.0)
            .rounded(9.0)
            .bg(well_bg)
            .border_1()
            .border_color(p.line)
            .child(
                kui_ui::text_el(ui, kui::tr(ui, "Contender not decided yet", "对阵席位待定"))
                    .text_size(12.0)
                    .text_color(p.faint),
            );
        if stacked {
            empty_card = empty_card.w_full();
        } else {
            empty_card = empty_card.flex_1();
        }
        return empty_card;
    }

    let cname = localize_str(contender.name, zh);
    var top_row = kui_ui::div(ui)
        .w_full()
        .min_w_0()
        .flex_row()
        .items_center()
        .gap(7.0)
        .child(
            kui_ui::div(ui)
                .size(18.0)
                .flex_none()
                .rounded(5.0)
                .bg(card_bg)
                .border_1()
                .border_color(p.line)
                .flex_row()
                .items_center()
                .justify_center()
                .child(build_brand_mark(ui, contender.brand, 11.0, p.ink)),
        )
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .overflow_hidden()
                .child(
                    kui_ui::text_el(ui, cname)
                        .text_size(12.5)
                        .font_medium()
                        .text_color(p.strong)
                        .truncate(),
                ),
        );

    if has_score {
        var pill = kui_ui::div(ui)
            .h(19.0)
            .px_pad(6.0)
            .rounded(4.0)
            .bg(if won { p.green_soft } else { p.chip })
            .flex_none()
            .flex_row()
            .items_center()
            .gap(4.0);
        if won {
            pill = pill.child(kui::pro_check_draw(
                ui,
                ans_chk_eid(base, is_upper, contender.id),
                true,
                12.0,
                false,
                p.green,
            ));
        }
        pill = pill.child(rolling_score1_el(
            ui,
            ans_sc_eid(base, is_upper, contender.id),
            score,
            11.0,
            false,
            true,
            if won { p.green_ink } else { p.muted },
        ));
        top_row = top_row.child(pill);
    }

    var card = kui_ui::div(ui)
        .id_u64(ans_card_eid(base, is_upper))
        .min_w_0()
        .p(11.0)
        .rounded(9.0)
        .bg(well_bg)
        .border_1()
        .border_color(if won { p.green.opacity(0.45) } else { p.line })
        .opacity(if lost { 0.72 } else { 1.0 })
        .flex_col()
        .gap(5.0)
        .child(top_row);

    if stacked {
        card = card.w_full();
    } else {
        card = card.flex_1();
    }

    if has_score {
        card = card.child(kui::pro_spring_bar_keyed(
            ui,
            ans_bar_eid(base, is_upper),
            kui_ui::clamp01(score / 10.0),
            if won { p.green } else { path_blue.opacity(0.55) },
            p.chip,
            4.0,
            2.0,
        ));
    }

    card = card
        .child(
            kui_ui::text_el(ui, contender.meta)
                .text_size(11.0)
                .text_color(p.muted)
                .truncate(),
        )
        .child(
            kui_ui::div(ui)
                .w_full()
                .min_w_0()
                .mt(2.0)
                .p(8.0)
                .rounded(6.0)
                .bg(card_bg)
                .border_1()
                .border_color(p.line)
                .overflow_hidden()
                .child(
                    kui_ui::text_el(ui, contender.output)
                        .font_mono()
                        .text_size(11.5)
                        .line_height(17.0)
                        .text_color(p.text),
                ),
        );
    card
}

fn build_match_panel(
    ui: kui_ui::Ui&,
    base: u64,
    p: kui::ProPalette,
    im: const ResolvedMatch&,
    total_rounds_n: i64,
    judge_name: const u8[:],
    has_custom_verdicts: bool,
    live_now: bool,
    has_champ: bool,
    champ: const BracketContender&,
    has_cached_reason: bool,
    cached_reason: const u8[:],
    stacked: bool,
    card_bg: kgpui::Hsla,
    well_bg: kgpui::Hsla,
    brand_bg: kgpui::Hsla,
    path_blue: kgpui::Hsla,
    rm: bool,
    zh: bool,
) -> kui_ui::El {
    let match_heading = round_match_title(ui, im.key, total_rounds_n);

    let meta_right = if im.judging {
        var cmp_buf: u8[..96] = [];
        if zh {
            format(cmp_buf, judge_name, " 正在对比评分…");
        } else {
            format(cmp_buf, judge_name, " is comparing…");
        }
        kui::pro_shimmer_text(
            ui,
            judge_cmp_shim_eid(base),
            cmp_buf,
            p.muted,
            p.strong,
            12.0,
            17.0,
        )
    } else if im.has_verdict {
        var judged_buf: u8[..96] = [];
        format(judged_buf, kui::tr(ui, "Judged by", "裁判模型："), " ", judge_name);
        kui_ui::text_el(ui, judged_buf)
            .text_size(12.0)
            .text_color(p.muted)
    } else {
        kui_ui::text_el(ui, kui::tr(ui, "Waiting for earlier round", "等待上一轮晋级结果"))
            .text_size(12.0)
            .text_color(p.faint)
    };

    let up_won = im.has_verdict && im.has_upper && bytes_eq(im.upper.id, im.verdict.winner_id);
    let lo_won = im.has_verdict && im.has_lower && bytes_eq(im.lower.id, im.verdict.winner_id);

    var has_match_winner = false;
    var match_winner = BracketContender {};
    if up_won {
        has_match_winner = true;
        match_winner = im.upper;
    } else if lo_won {
        has_match_winner = true;
        match_winner = im.lower;
    } else if has_champ {
        has_match_winner = true;
        match_winner = champ;
    }

    let reason_txt: const u8[:] = if im.has_verdict {
        im.verdict.reason
    } else if has_cached_reason {
        cached_reason
    } else {
        ""
    };
    let verdict_open = im.has_verdict && reason_txt.len > 0;
    let fold_amt = kui::pro_phase(ui, verdict_fold_phase_eid(base), verdict_open, 0.24, 0.24);

    let upper_card = build_answer_card(
        ui, base, p,
        im.has_upper, im.upper,
        im.has_verdict, im.verdict.scores[0],
        up_won, lo_won, true, stacked,
        card_bg, well_bg, path_blue, zh,
    );
    let lower_card = build_answer_card(
        ui, base, p,
        im.has_lower, im.lower,
        im.has_verdict, im.verdict.scores[1],
        lo_won, up_won, false, stacked,
        card_bg, well_bg, path_blue, zh,
    );

    let answers_el = if stacked {
        kui_ui::div(ui)
            .w_full()
            .flex_col()
            .gap(8.0)
            .child(upper_card)
            .child(lower_card)
    } else {
        kui_ui::div(ui)
            .w_full()
            .flex_row()
            .items_stretch()
            .gap(10.0)
            .child(upper_card)
            .child(lower_card)
    };

    let foot_left = if !has_custom_verdicts {
        let step_btn = jb_pro_btn(
            ui,
            step_btn_eid(base),
            kui::tr(ui, "Next match", "下一场评审"),
            true,
            kui::ProIcon.ArrowRight,
            kui::ProBtnStyle.Secondary,
            false,
            rm,
            p,
        );
        let live_lbl = if live_now {
            kui::tr(ui, "Pause", "暂停")
        } else {
            kui::tr(ui, "Auto", "自动演进")
        };
        let live_btn = jb_pro_btn(
            ui,
            live_btn_eid(base),
            live_lbl,
            true,
            if live_now { kui::ProIcon.Pause } else { kui::ProIcon.Play },
            kui::ProBtnStyle.Ghost,
            true,
            rm,
            p,
        );
        kui_ui::div(ui)
            .flex_row()
            .items_center()
            .gap(6.0)
            .child(step_btn)
            .child(live_btn)
    } else {
        kui_ui::div(ui)
    };

    var foot = kui_ui::div(ui)
        .w_full()
        .pt(2.0)
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(foot_left);

    if has_match_winner {
        var pick_lbl: u8[..96] = [];
        let wname = localize_str(match_winner.name, zh);
        if has_champ && bytes_eq(champ.id, match_winner.id) {
            format(pick_lbl, kui::tr(ui, "Use champion:", "选用冠军方案："), " ", wname);
        } else {
            format(pick_lbl, kui::tr(ui, "Use", "选用"), " ", wname);
        }
        let pick_btn = jb_pro_btn(
            ui,
            pick_btn_eid(base),
            pick_lbl,
            true,
            kui::ProIcon.Check,
            kui::ProBtnStyle.Primary,
            true,
            rm,
            p,
        );
        foot = foot.child(pick_btn);
    }

    var panel_card = kui_ui::div(ui)
        .id_u64(panel_eid(base))
        .role(kgpui::Role.Status)
        .w_full()
        .p(14.0)
        .rounded(12.0)
        .bg(card_bg)
        .border_1()
        .border_color(p.line)
        .when(!p.dark) { it.shadow(jb_shadow_xs()) }
        .flex_col()
        .gap(10.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .flex_wrap()
                .items_center()
                .justify_between()
                .gap(8.0)
                .child(
                    kui_ui::text_el(ui, match_heading)
                        .text_size(13.0)
                        .font_medium()
                        .text_color(p.strong)
                        .whitespace_nowrap(),
                )
                .child(meta_right),
        );

    if (verdict_open || fold_amt > 0.002) && reason_txt.len > 0 {
        let reason_box = kui_ui::div(ui)
            .w_full()
            .px_pad(10.0)
            .py_pad(7.0)
            .rounded(7.0)
            .bg(brand_bg)
            .child(
                kui_ui::text_el(ui, reason_txt)
                    .text_size(12.0)
                    .line_height(18.0)
                    .text_color(p.ink),
            );
        panel_card = panel_card.child(kui::pro_fold(ui, verdict_fold_eid(base), fold_amt, 38.0, reason_box));
    }

    panel_card = panel_card
        .child(answers_el)
        .child(foot);

    let vtx_key = im.key.round * 16 + im.key.index;
    kui::pro_view_transition(ui, panel_vtx_eid(base), vtx_key, panel_card)
}

fn build_loading_view(
    ui: kui_ui::Ui&,
    base: u64,
    stage_w: f32,
    elapsed_s: f32,
    rm: bool,
) -> kui_ui::El {
    let phase = elapsed_s * 0.9;
    if !rm {
        ui.request_animation_frame();
    }
    let eff_w = min(stage_w, MAX_STAGE_W);
    let head_w = min(280.0, max(120.0, eff_w));
    let col_w = max(48.0, (eff_w - 40.0) / 3.0);
    let col_item_w = min(200.0, col_w);

    let inner = kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .max_w(MAX_STAGE_W)
        .flex_col()
        .gap(16.0)
        .child(kui::pro_skeleton_bar_shimmer(ui, head_w, 18.0, 6.0, phase))
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .justify_between()
                .gap(20.0)
                .child(kui::pro_skeleton_bar_shimmer(ui, col_item_w, 340.0, 10.0, phase + 0.1).flex_1().min_w_0())
                .child(kui::pro_skeleton_bar_shimmer(ui, col_item_w, 260.0, 10.0, phase + 0.2).flex_1().min_w_0())
                .child(kui::pro_skeleton_bar_shimmer(ui, col_item_w, 180.0, 10.0, phase + 0.3).flex_1().min_w_0()),
        )
        .child(kui::pro_skeleton_bar_shimmer(ui, min(680.0, eff_w), 170.0, 12.0, phase + 0.4).w_full());

    kui_ui::div(ui)
        .w_full()
        .flex_row()
        .justify_center()
        .child(inner)
}

fn build_empty_view(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    rm: bool,
) -> kui_ui::El {
    let cta_btn = jb_pro_btn(
        ui,
        restore_jb_eid(base),
        kui::tr(ui, "Load 8-seed bracket", "加载 8 强对决示例"),
        false,
        kui::ProIcon.Sparkles,
        kui::ProBtnStyle.Secondary,
        false,
        rm,
        p,
    );

    let card = kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .max_w(MAX_STAGE_W)
        .rounded(12.0)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .shadow(jb_card_shadow(p.dark))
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
                .child(kui::pro_icon(ui, kui::ProIcon.Sparkles, 18.0, p.muted)),
        )
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "Need at least two contenders", "至少需要两个候选结果"))
                .text_size(14.0)
                .font_medium()
                .text_color(p.ink),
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
                            "Seed 2, 4, or 8 candidate completions so the judge model can compare them.",
                            "传入 2、4 或 8 个候选回答即可启动大模型成对淘汰评审。",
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
        .w_full()
        .flex_row()
        .justify_center()
        .child(card)
}

// --- Main Render Pipeline (1:1 Rust Parity) ---

fn render(jb: JudgeBracket&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = ui.reduced_motion || kui::disabled_motion();
    let zh = is_zh(ui);
    let now = kui_ui::now_secs();
    if jb.boot_at < 0.0 || now < jb.boot_at {
        jb.boot_at = now;
    }
    if jb.step_started < 0.0 || now < jb.step_started {
        jb.step_started = now;
    }
    let elapsed_s: f32 = max(0.0, (now - jb.boot_at) as f32);

    let base = root_eid(jb.id_str);
    let eid_restore = restore_jb_eid(base);
    let eid_step = step_btn_eid(base);
    let eid_live = live_btn_eid(base);
    let eid_pick = pick_btn_eid(base);

    // Measure responsive available stage width (desktop 720px max vs stacked < 600px)
    let same_vp = jb.last_viewport_w > 0.5 && abs(jb.last_viewport_w - ui.viewport_w) < 0.5;
    jb.last_viewport_w = ui.viewport_w;
    let measured_root_w = ui.bounds_of(base).size.width;
    let stage_w: f32 = if same_vp && measured_root_w > 40.0 {
        max(320.0, min(measured_root_w, ui.viewport_w))
    } else if ui.viewport_w > 40.0 {
        max(320.0, min(MAX_STAGE_W, ui.viewport_w))
    } else {
        max(320.0, jb.measured_width)
    };
    if abs(stage_w - jb.measured_width) > 1.0 {
        jb.measured_width = stage_w;
        ui.request_animation_frame();
    }
    let stacked = stage_w < STACK_BREAKPOINT;

    // 1. Handle empty-state restore CTA click before early returns
    if (jb.empty || effective_seed_count(jb) < 2) && ui.was_clicked(eid_restore) {
        jb.empty = false;
        jb.contenders = default_contenders();
        jb.has_custom_verdicts = false;
        jb.has_custom_judging = false;
        reset(jb);
    }

    // 2. Loading skeleton state
    if jb.loading {
        return build_loading_view(ui, base, stage_w, elapsed_s, rm);
    }

    // 3. Empty state
    if jb.empty || effective_seed_count(jb) < 2 {
        return build_empty_view(ui, p, base, rm);
    }

    let seeds = effective_seed_count(jb);
    let total_rounds_n = total_rounds_for_seeds(seeds);

    // 4. Process pointer clicks & keyboard navigation against current bracket state
    let pre_matches = build_matches(jb);
    let pre_judging_key, pre_has_judging = find_active_judging(pre_matches);
    let pre_champ, pre_has_champ = champion(jb);
    let pre_inspected = if jb.has_selected_match && find_match_by_key(pre_matches, jb.selected_match) >= 0 {
        jb.selected_match
    } else if pre_has_judging {
        pre_judging_key
    } else {
        MatchKey { round: max(0, total_rounds_n - 1), index: 0 }
    };

    var handled_btn = false;
    if ui.was_clicked(eid_pick) {
        handled_btn = true;
        let pre_idx = find_match_by_key(pre_matches, pre_inspected);
        if pre_idx >= 0 {
            let mw, ok_mw = find_match_winner(pre_matches[pre_idx]);
            if ok_mw {
                pick_winner(jb, mw, zh);
            } else if pre_has_champ {
                pick_winner(jb, pre_champ, zh);
            }
        } else if pre_has_champ {
            pick_winner(jb, pre_champ, zh);
        }
    }

    if ui.was_clicked(eid_step) && !jb.has_custom_verdicts {
        handled_btn = true;
        jb.live = false;
        jb.has_selected_match = false;
        step_tournament(jb);
    }

    if ui.was_clicked(eid_live) && !jb.has_custom_verdicts {
        handled_btn = true;
        jb.live = !jb.live;
        jb.has_selected_match = false;
        jb.step_started = now;
    }

    let clicked_mk, has_clicked_mk = find_clicked_match(pre_matches, ui, base);
    if !handled_btn && has_clicked_mk {
        handled_btn = true;
        // Clicking an already-selected match keeps it selected (Escape clears, matching Rust!)
        select_match(jb, true, clicked_mk);
    }

    // Keyboard navigation (`Escape`, `Up`, `Down`, `Left`, `Right`, `Return`, `Space`)
    let foc_mk, has_foc_mk = find_focused_match(pre_matches, ui, base);
    let footer_focused = ui.is_focused(eid_step) || ui.is_focused(eid_live) || ui.is_focused(eid_pick);
    let bracket_focused = ui.is_focused(base) || has_foc_mk || (!footer_focused && ui.focused_eid == 0);

    if !handled_btn && bracket_focused {
        let cur = if jb.has_selected_match && find_match_by_key(pre_matches, jb.selected_match) >= 0 {
            jb.selected_match
        } else if has_foc_mk {
            foc_mk
        } else {
            pre_inspected
        };

        let key_esc = ui.key_pressed_named("Escape") || ui.key_pressed_named("escape");
        let key_up = ui.key_pressed_named("Up")
            || ui.key_pressed_named("ArrowUp")
            || ui.key_pressed_named("up")
            || ui.key_pressed_named("arrowup");
        let key_down = ui.key_pressed_named("Down")
            || ui.key_pressed_named("ArrowDown")
            || ui.key_pressed_named("down")
            || ui.key_pressed_named("arrowdown");
        let key_left = ui.key_pressed_named("Left")
            || ui.key_pressed_named("ArrowLeft")
            || ui.key_pressed_named("left")
            || ui.key_pressed_named("arrowleft");
        let key_right = ui.key_pressed_named("Right")
            || ui.key_pressed_named("ArrowRight")
            || ui.key_pressed_named("right")
            || ui.key_pressed_named("arrowright");
        let key_activate = ui.key_pressed_named("Return")
            || ui.key_pressed_named("Enter")
            || ui.key_pressed_named("Space")
            || ui.key_pressed_named(" ")
            || ui.key_pressed_named("enter")
            || ui.key_pressed_named("space");

        if key_esc {
            if jb.has_selected_match {
                select_match(jb, false);
            }
        } else if key_up {
            if cur.index > 0 {
                let next_k = MatchKey { round: cur.round, index: cur.index - 1 };
                select_match(jb, true, next_k);
                ui.set_focus(if stacked { mstack_eid(base, next_k.round, next_k.index) } else { mbtn_eid(base, next_k.round, next_k.index) }, true);
            }
        } else if key_down {
            let max_m = max(0, round_match_count(seeds, cur.round) - 1);
            if cur.index < max_m {
                let next_k = MatchKey { round: cur.round, index: cur.index + 1 };
                select_match(jb, true, next_k);
                ui.set_focus(if stacked { mstack_eid(base, next_k.round, next_k.index) } else { mbtn_eid(base, next_k.round, next_k.index) }, true);
            }
        } else if key_right {
            if cur.round + 1 < total_rounds_n {
                let next_k = MatchKey { round: cur.round + 1, index: cur.index / 2 };
                select_match(jb, true, next_k);
                ui.set_focus(if stacked { mstack_eid(base, next_k.round, next_k.index) } else { mbtn_eid(base, next_k.round, next_k.index) }, true);
            }
        } else if key_left {
            if cur.round > 0 {
                let next_k = MatchKey { round: cur.round - 1, index: cur.index * 2 };
                select_match(jb, true, next_k);
                ui.set_focus(if stacked { mstack_eid(base, next_k.round, next_k.index) } else { mbtn_eid(base, next_k.round, next_k.index) }, true);
            }
        } else if key_activate {
            select_match(jb, true, cur);
        }
    }

    // 5. Auto-advance tournament when live and user isn't manually inspecting a specific match
    if jb.live && !rm && !jb.has_custom_verdicts && !jb.has_selected_match {
        let hold: f64 = if jb.demo_decided >= jb.script.len { 4.2 } else { 1.85 };
        if (now - jb.step_started) >= hold {
            step_tournament(jb);
        }
        ui.request_animation_frame();
    }

    // 6. Rebuild final matches for zero-lag rendering
    let matches = build_matches(jb);
    let total_matches = matches.len;
    let decided_matches = count_decided(matches);
    let active_judging, has_active_judging = find_active_judging(matches);
    let champ, has_champ = champion(jb);

    if (has_active_judging || has_champ) && !rm {
        ui.request_animation_frame();
    }

    // Update hover state for connected-branch spotlight
    let hov_mk, has_hov_mk = find_hovered_match(matches, ui, base);
    jb.has_hovered_match = has_hov_mk;
    jb.hovered_match = hov_mk;

    let has_pulse = !rm;
    let pulse_t: f32 = if rm { 0.0 } else { kui_ui::clamp01(frac_f32(elapsed_s / 1.40)) };

    let inspected_key = if jb.has_selected_match && find_match_by_key(matches, jb.selected_match) >= 0 {
        jb.selected_match
    } else if has_active_judging {
        active_judging
    } else {
        MatchKey { round: max(0, total_rounds_n - 1), index: 0 }
    };

    // Derived palette tokens (1:1 Rust L781-821)
    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1f) } else { kui_ui::rgb(0xffffff) };
    let well_bg = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.035) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.025) };
    let hint_bg = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.015) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.012) };
    let rail_col = if p.dark { kui_ui::rgb(0x333338) } else { kui_ui::rgb(0xe2e2e5) };
    let won_col = if p.dark { kui_ui::rgb(0x5a5a61) } else { kui_ui::rgb(0xb4b4ba) };
    let path_blue = if p.dark { kui_ui::rgb(0x4fb0fe) } else { kui_ui::rgb(0x0190fe) };
    let brand_bg = if p.dark {
        kui_ui::rgb(0x0077ff).opacity(58.0 / 255.0)
    } else {
        kui_ui::rgb(0x008ff5).opacity(25.0 / 255.0)
    };
    let brand_fg = if p.dark { kui_ui::rgb(0x70b8ff) } else { kui_ui::rgb(0x006dcb) };
    let hover_border = p.line_strong;

    // 7. Header Bar
    let cur_round_lbl = if has_active_judging {
        round_title(ui, active_judging.round, total_rounds_n)
    } else {
        round_title(ui, max(0, total_rounds_n - 1), total_rounds_n)
    };

    var hdr_right = kui_ui::div(ui)
        .flex_none()
        .flex_row()
        .items_center()
        .gap(8.0);

    if has_active_judging {
        hdr_right = hdr_right.child(
            kui_ui::div(ui)
                .h(18.0)
                .pl(5.0)
                .pr(6.0)
                .rounded(4.0)
                .bg(brand_bg)
                .flex_none()
                .flex_row()
                .items_center()
                .gap(4.0)
                .child(render_spinning_ring(ui, 9.5, 1.5, brand_fg, elapsed_s, !rm))
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Judging", "评审中"))
                        .text_size(11.0)
                        .font_medium()
                        .text_color(brand_fg)
                        .whitespace_nowrap(),
                ),
        );
    }

    if has_champ {
        hdr_right = hdr_right.child(
            kui_ui::div(ui)
                .h(19.0)
                .px_pad(6.0)
                .rounded(5.0)
                .bg(brand_bg)
                .flex_none()
                .flex_row()
                .items_center()
                .gap(4.0)
                .child(kui::pro_svg(ui, TROPHY_CUP_SVG, 11.5, 24.0, brand_fg))
                .child(
                    kui_ui::text_el(ui, localize_str(champ.name, zh))
                        .text_size(11.0)
                        .font_medium()
                        .text_color(brand_fg)
                        .whitespace_nowrap(),
                ),
        );
    }

    hdr_right = hdr_right.child(
        kui_ui::div(ui)
            .flex_none()
            .flex_row()
            .items_center()
            .gap(4.0)
            .child(kui::pro_swap_label(ui, round_lbl_eid(base), cur_round_lbl, 12.0, p.muted, false))
            .child(kui_ui::text_el(ui, "·").text_size(12.0).text_color(p.faint))
            .child(rolling_decided_el(ui, decided_cnt_eid(base), decided_matches, total_matches, p.muted)),
    );

    let title_loc = localize_str(jb.title, zh);
    let head_bar = kui_ui::div(ui)
        .w_full()
        .pb(12.0)
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w(180.0)
                .flex_row()
                .items_center()
                .gap(8.0)
                .child(kui::pro_svg(ui, BRACKET_MARK_SVG, 16.0, 24.0, p.muted))
                .child(
                    kui_ui::text_el(ui, title_loc)
                        .text_size(13.0)
                        .font_medium()
                        .text_color(p.strong)
                        .whitespace_nowrap(),
                )
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w(100.0)
                        .overflow_hidden()
                        .child(
                            kui_ui::text_el(ui, localize_str(jb.task, zh))
                                .text_size(13.0)
                                .text_color(p.muted)
                                .truncate(),
                        ),
                ),
        )
        .child(hdr_right);

    // 8. Connected-Branch Spotlight & Bracket Layout
    let spotlight_cids = collect_spotlight_cids(matches, jb.has_hovered_match, jb.hovered_match);
    let match_ops = compute_match_opacities(ui, base, matches, jb.has_hovered_match, jb.hovered_match, spotlight_cids);
    let champ_id: const u8[:] = if has_champ { champ.id } else { "" };

    let eff_w = min(stage_w, MAX_STAGE_W);
    let bracket_el = if stacked {
        build_stacked_bracket(
            ui, base, p, seeds, total_rounds_n,
            matches, match_ops, inspected_key, has_champ, champ_id,
            card_bg, well_bg, hint_bg, path_blue, brand_fg, hover_border,
            rm, zh,
        )
    } else {
        let col_gap: f32 = if total_rounds_n >= 3 { 28.0 } else { 44.0 };
        let col_w = kui_ui::clampf(
            (eff_w - col_gap * max(0, total_rounds_n - 1)) / max(1, total_rounds_n),
            160.0,
            224.0,
        );
        let actual_w = col_w * total_rounds_n + col_gap * max(0, total_rounds_n - 1);
        let r0_matches = round_match_count(seeds, 0);
        let bracket_h = max(84.0, r0_matches * ROUND0_STRIDE - 16.0);
        let centers = compute_slot_centers(seeds, total_rounds_n);
        let arms = build_arms_list(
            ui, base, seeds, total_rounds_n,
            matches, centers, col_w, col_gap,
            has_champ, champ_id,
            jb.has_hovered_match, jb.hovered_match, spotlight_cids,
        );
        build_columns_bracket(
            ui, base, p, seeds, total_rounds_n,
            matches, match_ops, centers, arms,
            actual_w, bracket_h, col_w, col_gap,
            inspected_key, has_champ, champ_id,
            card_bg, well_bg, hint_bg, rail_col, won_col, path_blue, brand_fg, hover_border,
            has_pulse, pulse_t, rm, zh,
        )
    };

    // 9. Side-by-Side Match Comparison & Judge Reasoning Panel
    var inspected_idx = find_match_by_key(matches, inspected_key);
    if inspected_idx < 0 && matches.len > 0 {
        inspected_idx = 0;
    }

    var match_panel = kui_ui::div(ui);
    if inspected_idx >= 0 {
        let im = matches[inspected_idx];
        if im.has_verdict && im.verdict.reason.len > 0 {
            jb.has_last_verdict_reason = true;
            jb.last_verdict_reason = im.verdict.reason;
        }
        match_panel = build_match_panel(
            ui, base, p, im, total_rounds_n, jb.judge,
            jb.has_custom_verdicts, jb.live, has_champ, champ,
            jb.has_last_verdict_reason, jb.last_verdict_reason,
            stacked, card_bg, well_bg, brand_bg, path_blue, rm, zh,
        );
    }

    // 10. Root Container (NO `max_h(484)` scroll clipping!) + Floating Auto-Expiring Timed Toast
    var root_box = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(title_loc)
        .tab_index(0)
        .focus_ring(p.focus)
        .w_full()
        .max_w(MAX_STAGE_W)
        .relative()
        .flex_col()
        .gap(16.0)
        .child(head_bar)
        .child(bracket_el)
        .child(match_panel);

    if jb.has_toast && jb.toast_msg.len > 0 {
        let toast_el = kui::pro_timed_toast(ui, toast_eid(base), jb.toast_timer, jb.toast_msg).overlay();
        let hover_toast = ui.is_hovered(toast_eid(base));
        let toast_age = max(0.0, ((if hover_toast && jb.toast_timer.hover_start >= 0.0 { jb.toast_timer.hover_start } else { now }) - jb.toast_timer.started - jb.toast_timer.paused) as f32);
        if toast_age >= 2.60 && !hover_toast {
            jb.has_toast = false;
        }
        root_box = root_box.child(toast_el);
    }

    kui_ui::div(ui)
        .w_full()
        .flex_row()
        .justify_center()
        .child(root_box)
}

// Alternate argument-order compatibility overload.
fn render(ui: kui_ui::Ui&, jb: JudgeBracket&) -> kui_ui::El {
    render(jb, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: JudgeBracket[16] = [JudgeBracket {}; 16];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("judge-bracket"); }
    buf48(str("judge-bracket-", slot))
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let jb .= previews[slot];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        jb = new(sid);
    }
    jb.render(ui)
}
