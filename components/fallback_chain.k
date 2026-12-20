// FallbackChain — Model failover flow diagram routing a request through prioritized LLM providers until one answers.
// 1:1 source-level, visual, layout, motion, responsive, keyboard, and interaction pure-K port of:
//   - KUI registry/src/components/fallback_chain.rs (commit 1bc549e)
//   - KUI apps/story/src/extra_story/affect_pro.rs (L1151-1161)

namespace kui_fallback_chain;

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

// --- Constants & Capacity Limits ---

const ROW_H: f32 = 68.0;
const ROW_GAP: f32 = 10.0;
const STAGE_DUR: f32 = 0.95;
const SEG_DOTS: i64 = 20;
const LINK_CANVAS_W: f32 = 44.0;
const MAX_ATTEMPTS: i64 = 16;
const MAX_EVENTS: i64 = 32;

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:fallback_chain:slot0",  "demo:fallback_chain:slot1",
    "demo:fallback_chain:slot2",  "demo:fallback_chain:slot3",
    "demo:fallback_chain:slot4",  "demo:fallback_chain:slot5",
    "demo:fallback_chain:slot6",  "demo:fallback_chain:slot7",
    "demo:fallback_chain:slot8",  "demo:fallback_chain:slot9",
    "demo:fallback_chain:slot10", "demo:fallback_chain:slot11",
    "demo:fallback_chain:slot12", "demo:fallback_chain:slot13",
    "demo:fallback_chain:slot14", "demo:fallback_chain:slot15",
];

// --- ElementId Helpers (1:1 with `pro_eid(&self.id, ...)` in fallback_chain.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn root_eid(id_str: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id_str.len > 0 { id_str } else { "fallback-chain" })
}

fn summary_eid(base: u64) -> u64 { eid_key(base, "fbk-summary") }
fn sum_chk_eid(base: u64) -> u64 { eid_key(base, "fbk-sum-chk") }
fn sum_lbl_eid(base: u64) -> u64 { eid_key(base, "fbk-sum-lbl") }
fn tot_ms_eid(base: u64) -> u64 { eid_key(base, "fbk-tot-ms") }
fn tot_cost_eid(base: u64) -> u64 { eid_key(base, "fbk-tot-cost") }
fn replay_eid(base: u64) -> u64 { eid_key(base, "fbk-replay") }
fn req_eid(base: u64) -> u64 { eid_key(base, "fbk-req") }
fn resp_eid(base: u64) -> u64 { eid_key(base, "fbk-resp") }
fn resp_op_eid(base: u64) -> u64 { eid_key(base, "fbk-resp-op") }
fn resp_sub_eid(base: u64) -> u64 { eid_key(base, "fbk-resp-sub") }
fn flow_stage_eid(base: u64) -> u64 { eid_key(base, "fbk-flow-stage") }
fn left_links_eid(base: u64) -> u64 { eid_key(base, "fbk-left-links") }
fn right_links_eid(base: u64) -> u64 { eid_key(base, "fbk-right-links") }
fn det_vtx_eid(base: u64) -> u64 { eid_key(base, "fbk-det-vtx") }
fn detail_card_eid(base: u64) -> u64 { eid_key(base, "fbk-detail-card") }
fn restore_fbk_eid(base: u64) -> u64 { eid_key(base, "restore-fbk") }
fn loading_bar_a_eid(base: u64) -> u64 { eid_key(base, "fbk-load-a") }
fn loading_bar_b_eid(base: u64) -> u64 { eid_key(base, "fbk-load-b") }
fn toast_eid(base: u64) -> u64 { eid_key(base, "fbk-toast") }

fn row_op_eid(base: u64, idx: i64) -> u64 {
    eid_key(base, str("fbk-op-", idx))
}

fn row_spt_eid(base: u64, idx: i64) -> u64 {
    eid_key(base, str("fbk-spt-", idx))
}

fn mrow_eid(base: u64, att_id: const u8[:]) -> u64 {
    eid_key(base, str("mrow-fbk-", att_id))
}

fn mrow_shim_eid(base: u64, att_id: const u8[:]) -> u64 {
    eid_key(base, str("try-shim-", att_id))
}

fn mrow_st_eid(base: u64, att_id: const u8[:]) -> u64 {
    eid_key(base, str("fbk-st-", att_id))
}

fn mrow_chk_eid(base: u64, att_id: const u8[:]) -> u64 {
    eid_key(base, str("fbk-chk-", att_id))
}

fn mrow_lat_eid(base: u64, att_id: const u8[:]) -> u64 {
    eid_key(base, str("fbk-lat-", att_id))
}

// --- UTF-8 Safe Bounded Buffers & General Helpers ---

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

fn frac_f32(val: f32) -> f32 {
    let f = val - (floor(val as f64) as f32);
    if f < 0.0 { f + 1.0 } else { f }
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn el_items_baseline(el: kui_ui::El) -> kui_ui::El {
    el.ui.nodes[el.idx].style.align_items = kui_ui::Align.Baseline;
    el
}

fn fbk_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.055), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

// --- Public Data Types, Constructors & Builders (1:1 with fallback_chain.rs) ---

enum AttemptStatus {
    Waiting,
    Trying,
    Failed,
    Answered,
    Skipped,
}

struct ChainEndpoint {
    name: u8[..96] = [],
    app: u8[..32] = [],
    text: u8[..256] = [],
}

fn endpoint_new(name: const u8[:], app: const u8[:], text: const u8[:]) -> ChainEndpoint {
    ChainEndpoint {
        name: buf96(name),
        app: buf32(app),
        text: buf256(text),
    }
}

fn make_endpoint(name: const u8[:], app: const u8[:], text: const u8[:]) -> ChainEndpoint {
    endpoint_new(name, app, text)
}

struct FallbackAttempt {
    id: u8[..48] = [],
    model: u8[..64] = [],
    brand: u8[..32] = [],
    provider: u8[..64] = [],
    status: AttemptStatus = AttemptStatus.Waiting,
    will_fail: bool = false,
    failure_reason: u8[..64] = [],
    duration_ms: i64 = 820,
    cost_usd: f64 = 0.0018,
}

fn attempt_new(
    id: const u8[:],
    model: const u8[:],
    brand: const u8[:],
    provider: const u8[:],
) -> FallbackAttempt {
    FallbackAttempt {
        id: buf48(id),
        model: buf64(model),
        brand: buf32(brand),
        provider: buf64(provider),
        status: AttemptStatus.Waiting,
        will_fail: false,
        failure_reason: buf64("Rate limited · 429"),
        duration_ms: 820,
        cost_usd: 0.0018,
    }
}

fn with_simulated_failure(
    att: FallbackAttempt,
    will_fail: bool,
    reason: const u8[:],
) -> FallbackAttempt {
    var out = att;
    out.will_fail = will_fail;
    out.failure_reason = buf64(reason);
    if will_fail {
        out.status = AttemptStatus.Failed;
    }
    out
}

fn with_status(att: FallbackAttempt, status: AttemptStatus) -> FallbackAttempt {
    var out = att;
    out.status = status;
    out.will_fail = status == AttemptStatus.Failed;
    out
}

fn with_metrics(att: FallbackAttempt, duration_ms: i64, cost_usd: f64) -> FallbackAttempt {
    var out = att;
    out.duration_ms = max(0, duration_ms);
    out.cost_usd = max(0.0, cost_usd);
    out
}

enum FocusedNode {
    Request,
    Model { idx: i64 },
    Response,
}

fn is_focused_request(node: FocusedNode) -> bool {
    match node {
        Request => true,
        _ => false,
    }
}

fn is_focused_response(node: FocusedNode) -> bool {
    match node {
        Response => true,
        _ => false,
    }
}

fn focused_model_idx(node: FocusedNode) -> i64 {
    match node {
        Model m => m.idx,
        _ => -1,
    }
}

enum FallbackChainEvent {
    ModelHealthToggled {
        model_id: u8[..48],
        will_fail: bool,
    },
    Settled {
        has_winner: bool,
        model_id: u8[..48],
    },
    Retried,
}

fn default_attempts() -> FallbackAttempt[..16] {
    var out: FallbackAttempt[..16] = [];
    out.push(
        attempt_new("claude-sonnet", "Claude Sonnet 4.5", "claude", "AWS Bedrock")
            .with_simulated_failure(true, "Rate limited · 429")
            .with_metrics(1620, 0.0),
    );
    out.push(
        attempt_new("gpt-5", "GPT-5.4", "gpt", "Azure OpenAI")
            .with_simulated_failure(false, "Rate limited · 429")
            .with_metrics(940, 0.0024),
    );
    out.push(
        attempt_new("gemini-pro", "Gemini 2.5 Pro", "gemini", "Google Vertex")
            .with_simulated_failure(false, "Timeout · 504")
            .with_metrics(780, 0.0016),
    );
    out.push(
        attempt_new("deepseek-v3", "DeepSeek V3", "deepseek", "Fireworks")
            .with_simulated_failure(false, "Upstream reset · 502")
            .with_metrics(690, 0.0007),
    );
    out
}

// --- Formatting & Localization Helpers (1:1 with fallback_chain.rs L297-313, L532-543) ---

fn format_ms(ms: i64) -> u8[..24] {
    var out: u8[..24] = [];
    let safe_ms = max(0, ms);
    if safe_ms >= 1000 {
        let tenths = (safe_ms + 50) / 100;
        let whole = tenths / 10;
        let frac = tenths % 10;
        format(out, whole, ".", frac, "s");
    } else {
        format(out, safe_ms, "ms");
    }
    out
}

fn format_cost(usd: f64) -> u8[..24] {
    var out: u8[..24] = [];
    if usd <= 0.0 {
        out.append("$0");
    } else if usd < 0.0001 {
        out.append("<$0.0001");
    } else {
        let ten_thou: i64 = floor(usd * 10000.0 + 0.5) as i64;
        let d0 = ten_thou / 10000;
        let rem = ten_thou % 10000;
        let d1 = rem / 1000;
        let d2 = (rem / 100) % 10;
        let d3 = (rem / 10) % 10;
        let d4 = rem % 10;
        format(out, "$", d0, ".", d1, d2, d3, d4);
    }
    out
}

fn localize_str(ui: const kui_ui::Ui&, src: const u8[:]) -> const u8[:] {
    if bytes_eq(src, "Summarize support ticket") {
        return kui::tr(ui, "Summarize support ticket", "汇总客服工单故障详情");
    }
    if bytes_eq(src, "Overloaded · 529") {
        return kui::tr(ui, "Overloaded · 529", "负载过高 · 529");
    }
    if bytes_eq(src, "Rate limited · 429") {
        return kui::tr(ui, "Rate limited · 429", "触发限流 · 429");
    }
    if bytes_eq(src, "Timeout · 504") {
        return kui::tr(ui, "Timeout · 504", "网关超时 · 504");
    }
    if bytes_eq(src, "Upstream reset · 502") {
        return kui::tr(ui, "Upstream reset · 502", "上游连接重置 · 502");
    }
    src
}

fn localize_reason(ui: const kui_ui::Ui&, reason: const u8[:]) -> const u8[:] {
    localize_str(ui, reason)
}

// --- Stateful FallbackChain Struct & Public API (1:1 with fallback_chain.rs L336-544) ---

struct FallbackChain {
    id_buf: u8[..64] = [],
    title: u8[..96] = [],
    route: u8[..48] = [],
    request: ChainEndpoint = ChainEndpoint {},
    response: ChainEndpoint = ChainEndpoint {},
    attempts_list: FallbackAttempt[..16] = [],
    controlled: bool = false,
    run_started: f64 = 0.0,
    settled_emitted: bool = false,
    inspected: FocusedNode = FocusedNode.Model { idx: 1 },
    hovered_idx: i64 = -1,
    focused_row: i64 = -1,
    boot_at: f64 = 0.0,
    measured_width: f32 = 720.0,
    has_toast: bool = false,
    toast_msg: u8[..128] = [],
    toast_timer: kui::ProToastTimer = kui::ProToastTimer {},
    loading: bool = false,
    empty: bool = false,
    event_log: FallbackChainEvent[..32] = [],
}

fn push_event(fc: FallbackChain&, evt: FallbackChainEvent) {
    if fc.event_log.len >= MAX_EVENTS {
        var shift: i64 = 1;
        while shift < fc.event_log.len {
            fc.event_log[shift - 1] = fc.event_log[shift];
            shift += 1;
        }
        fc.event_log.resize(fc.event_log.len - 1);
    }
    fc.event_log.push(evt);
}

fn recompute_statuses_at(fc: FallbackChain&, elapsed_s: f32) -> bool {
    let stage_dur: f32 = STAGE_DUR;
    var cursor_t: f32 = 0.0;
    var winner_found = false;
    var still_animating = false;
    var idx: i64 = 0;

    while idx < fc.attempts_list.len {
        if winner_found {
            fc.attempts_list[idx].status = AttemptStatus.Skipped;
            idx += 1;
            continue;
        }
        if elapsed_s < cursor_t {
            fc.attempts_list[idx].status = AttemptStatus.Waiting;
            still_animating = true;
        } else if elapsed_s < cursor_t + stage_dur {
            let prev_st = fc.attempts_list[idx].status;
            fc.attempts_list[idx].status = AttemptStatus.Trying;
            if prev_st != AttemptStatus.Trying {
                fc.inspected = FocusedNode.Model { idx: idx };
            }
            still_animating = true;
            var rest = idx + 1;
            while rest < fc.attempts_list.len {
                fc.attempts_list[rest].status = AttemptStatus.Waiting;
                rest += 1;
            }
            break;
        } else if fc.attempts_list[idx].will_fail {
            fc.attempts_list[idx].status = AttemptStatus.Failed;
            cursor_t += stage_dur;
        } else {
            let prev_st = fc.attempts_list[idx].status;
            fc.attempts_list[idx].status = AttemptStatus.Answered;
            if prev_st != AttemptStatus.Answered {
                fc.inspected = FocusedNode.Model { idx: idx };
            }
            winner_found = true;
        }
        idx += 1;
    }

    still_animating
}

fn new(id_str: const u8[:] = "fallback-chain") -> FallbackChain {
    let now = kui_ui::now_secs();
    var chain = FallbackChain {
        id_buf: buf64(id_str),
        title: buf96("Summarize support ticket"),
        route: buf48("kense/auto"),
        request: endpoint_new(
            "HubSpot · Ticket #4821",
            "hubspot",
            "Summarize this ticket for the on-call engineer: what broke, who is affected, and what the customer already tried.",
        ),
        response: endpoint_new(
            "Slack · #support",
            "slack",
            "SSO callback fails on Safari 18 due to SameSite=Strict cookie drop; 14 enterprise seats affected; customer cleared cache with no change.",
        ),
        attempts_list: default_attempts(),
        controlled: false,
        run_started: now,
        settled_emitted: false,
        inspected: FocusedNode.Model { idx: 1 },
        hovered_idx: -1,
        focused_row: -1,
        boot_at: now,
        measured_width: 720.0,
        has_toast: false,
        toast_msg: [],
        toast_timer: kui::ProToastTimer {},
        loading: false,
        empty: false,
        event_log: [],
    };
    let _ = recompute_statuses_at(chain, 99.0);
    // Start with a fresh animated wave on mount when motion is enabled
    chain.run_started = now;
    chain
}

fn with_title(fc: FallbackChain, title: const u8[:]) -> FallbackChain {
    var out = fc;
    out.title = buf96(title);
    out
}

fn with_route(fc: FallbackChain, route: const u8[:]) -> FallbackChain {
    var out = fc;
    out.route = buf48(route);
    out
}

fn with_request(fc: FallbackChain, request: ChainEndpoint) -> FallbackChain {
    var out = fc;
    out.request = request;
    out
}

fn with_response(fc: FallbackChain, response: ChainEndpoint) -> FallbackChain {
    var out = fc;
    out.response = response;
    out
}

fn with_attempts(fc: FallbackChain, items: const FallbackAttempt[:]) -> FallbackChain {
    var out = fc;
    out.attempts_list.clear();
    var idx: i64 = 0;
    while idx < items.len && out.attempts_list.len < MAX_ATTEMPTS {
        out.attempts_list.push(items[idx]);
        idx += 1;
    }
    out.controlled = true;
    out
}

fn with_loading(fc: FallbackChain, loading: bool) -> FallbackChain {
    var out = fc;
    out.loading = loading;
    out
}

fn with_empty(fc: FallbackChain, empty: bool) -> FallbackChain {
    var out = fc;
    out.empty = empty;
    out
}

fn id(fc: const FallbackChain&) -> const u8[:] {
    fc.id_buf
}

fn attempts(fc: const FallbackChain&) -> const FallbackAttempt[:] {
    fc.attempts_list
}

fn is_controlled(fc: const FallbackChain&) -> bool {
    fc.controlled
}

fn answered_model_id(fc: const FallbackChain&) -> const u8[:], bool {
    var idx: i64 = 0;
    while idx < fc.attempts_list.len {
        if fc.attempts_list[idx].status == AttemptStatus.Answered {
            return fc.attempts_list[idx].id, true;
        }
        idx += 1;
    }
    return "", false;
}

fn all_failed(fc: const FallbackChain&) -> bool {
    if fc.attempts_list.len == 0 { return false; }
    var idx: i64 = 0;
    while idx < fc.attempts_list.len {
        if fc.attempts_list[idx].status != AttemptStatus.Failed {
            return false;
        }
        idx += 1;
    }
    true
}

fn find_attempt_index(items: const FallbackAttempt[:], target_id: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < items.len {
        if bytes_eq(items[idx].id, target_id) { return idx; }
        idx += 1;
    }
    -1
}

fn toggle_model_failure_with_motion(
    fc: FallbackChain&,
    target_id: const u8[:],
    rm: bool,
) -> bool, bool {
    let idx = find_attempt_index(fc.attempts_list, target_id);
    if idx < 0 { return false, false; }
    fc.controlled = false;
    fc.attempts_list[idx].will_fail = !fc.attempts_list[idx].will_fail;
    let will_fail = fc.attempts_list[idx].will_fail;
    fc.inspected = FocusedNode.Model { idx: idx };
    fc.focused_row = idx;
    fc.run_started = kui_ui::now_secs();
    fc.settled_emitted = false;
    if rm {
        let _ = recompute_statuses_at(fc, 99.0);
    } else {
        let _ = recompute_statuses_at(fc, 0.0);
    }
    push_event(
        fc,
        FallbackChainEvent.ModelHealthToggled {
            model_id: buf48(target_id),
            will_fail: will_fail,
        },
    );
    return will_fail, true;
}

fn toggle_model_failure(fc: FallbackChain&, target_id: const u8[:]) -> bool, bool {
    toggle_model_failure_with_motion(fc, target_id, kui::disabled_motion())
}

fn retry_with_motion(fc: FallbackChain&, rm: bool) {
    fc.controlled = false;
    fc.run_started = kui_ui::now_secs();
    fc.settled_emitted = false;
    if rm {
        let _ = recompute_statuses_at(fc, 99.0);
    } else {
        let _ = recompute_statuses_at(fc, 0.0);
    }
    push_event(fc, FallbackChainEvent.Retried);
}

fn retry(fc: FallbackChain&) {
    retry_with_motion(fc, kui::disabled_motion());
}

fn show_toast(fc: FallbackChain&, msg: const u8[:]) {
    fc.has_toast = msg.len > 0;
    fc.toast_msg = buf128(msg);
    fc.toast_timer = kui::ProToastTimer {
        started: kui_ui::now_secs(),
        paused: 0.0,
        hover_start: -1.0,
    };
}

fn clear_toast(fc: FallbackChain&) {
    fc.has_toast = false;
    fc.toast_msg = [];
}

fn events(fc: const FallbackChain&) -> const FallbackChainEvent[:] {
    fc.event_log
}

fn drain_events(fc: FallbackChain&) -> FallbackChainEvent[..32] {
    var out: FallbackChainEvent[..32] = [];
    var idx: i64 = 0;
    while idx < fc.event_log.len {
        out.push(fc.event_log[idx]);
        idx += 1;
    }
    fc.event_log.clear();
    out
}

// --- Geometry, Bezier Links & Dotted Backdrop Canvas Helpers ---

struct Pt2 {
    x: f32,
    y: f32,
}

fn paint_bezier_link(
    dl: kui_ui::DrawList&,
    pb: kui_ui::PathBuilder&,
    x0: f32,
    y0: f32,
    x1: f32,
    y1: f32,
    base_color: kgpui::Hsla,
    pulse_color: kgpui::Hsla,
    has_pulse: bool,
    pulse_prog: f32,
    broken_red: bool,
    stroke_w: f32,
) {
    let dx = x1 - x0;
    let c1x = x0 + dx * 0.55;
    let c2x = x0 + dx * 0.45;
    let steps: i64 = 32;
    let steps_f: f32 = 32.0;

    var pts: Pt2[..36] = [];
    var step_i: i64 = 0;
    while step_i <= steps {
        let t = step_i / steps_f;
        let inv = 1.0 - t;
        let bx = inv * inv * inv * x0
            + 3.0 * inv * inv * t * c1x
            + 3.0 * inv * t * t * c2x
            + t * t * t * x1;
        let by = inv * inv * inv * y0
            + 3.0 * inv * inv * t * y0
            + 3.0 * inv * t * t * y1
            + t * t * t * y1;
        pts.push(Pt2 { x: bx, y: by });
        step_i += 1;
    }

    if broken_red {
        // Exact Rust L61-103: split_a = 20, split_b = 25, break cross at pts[22]
        let split_a: i64 = 20;
        let split_b: i64 = 25;
        pb.reset();
        var s1_i: i64 = 0;
        while s1_i <= split_a {
            let pt = kui_ui::point(pts[s1_i].x, pts[s1_i].y);
            if s1_i == 0 { pb.move_to(pt); } else { pb.line_to(pt); }
            s1_i += 1;
        }
        pb.stroke_into(dl, stroke_w, base_color, false);

        pb.reset();
        var s2_i: i64 = split_b;
        while s2_i <= steps {
            let pt = kui_ui::point(pts[s2_i].x, pts[s2_i].y);
            if s2_i == split_b { pb.move_to(pt); } else { pb.line_to(pt); }
            s2_i += 1;
        }
        pb.stroke_into(dl, stroke_w, base_color.opacity(0.45), false);

        let mid = pts[22];
        pb.reset();
        pb.move_to(kui_ui::point(mid.x - 3.2, mid.y - 3.2));
        pb.line_to(kui_ui::point(mid.x + 3.2, mid.y + 3.2));
        pb.stroke_into(dl, 1.5, base_color, false);

        pb.reset();
        pb.move_to(kui_ui::point(mid.x + 3.2, mid.y - 3.2));
        pb.line_to(kui_ui::point(mid.x - 3.2, mid.y + 3.2));
        pb.stroke_into(dl, 1.5, base_color, false);
        return;
    }

    pb.reset();
    var b_i: i64 = 0;
    while b_i <= steps {
        let pt = kui_ui::point(pts[b_i].x, pts[b_i].y);
        if b_i == 0 { pb.move_to(pt); } else { pb.line_to(pt); }
        b_i += 1;
    }
    pb.stroke_into(dl, stroke_w, base_color, false);

    if has_pulse {
        let prog = kui_ui::clamp01(pulse_prog);
        let head = prog * steps_f;
        let span: f32 = 8.5;
        var p_i: i64 = 0;
        while p_i < steps {
            let mid = (p_i as f32) + 0.5;
            let dist = abs(mid - head);
            if dist <= span {
                let falloff = kui_ui::clamp01(1.0 - dist / span);
                let alpha = falloff * falloff;
                pb.reset();
                pb.move_to(kui_ui::point(pts[p_i].x, pts[p_i].y));
                pb.line_to(kui_ui::point(pts[p_i + 1].x, pts[p_i + 1].y));
                pb.stroke_into(dl, stroke_w + 0.9 * alpha, pulse_color.opacity(alpha), false);
            }
            p_i += 1;
        }
    }
}

// Vertical failover cascade connector matching Rust `pro_connector_pulse` (L1495-1505)
// with caller-supplied `pulse_color` (`accent_blue` when Trying, `ok_col` when Answered).
fn paint_cascade_connector(
    dl: kui_ui::DrawList&,
    pb: kui_ui::PathBuilder&,
    rail_x: f32,
    y0: f32,
    y1: f32,
    base_color: kgpui::Hsla,
    pulse_color: kgpui::Hsla,
    has_pulse: bool,
    pulse_prog: f32,
    stroke_w: f32,
) {
    let steps: i64 = 40;
    let steps_f: f32 = 40.0;
    let dy = y1 - y0;

    pb.reset();
    pb.move_to(kui_ui::point(rail_x, y0));
    pb.line_to(kui_ui::point(rail_x, y1));
    pb.stroke_into(dl, stroke_w, base_color, false);

    if !has_pulse { return; }

    let prog = kui_ui::clamp01(pulse_prog);
    let head = prog * steps_f;
    let span: f32 = max(3.0, steps_f * 0.24);
    var seg_i: i64 = 0;
    while seg_i < steps {
        let mid = (seg_i as f32) + 0.5;
        let dist = abs(mid - head);
        if dist <= span {
            let falloff = kui_ui::clamp01(1.0 - dist / span);
            let alpha = falloff * falloff;
            let sy0 = y0 + dy * (seg_i / steps_f);
            let sy1 = y0 + dy * ((seg_i + 1) / steps_f);
            pb.reset();
            pb.move_to(kui_ui::point(rail_x, sy0));
            pb.line_to(kui_ui::point(rail_x, sy1));
            pb.stroke_into(dl, stroke_w + 0.6 * alpha, pulse_color.opacity(alpha), false);
        }
        seg_i += 1;
    }
}

fn build_links_canvas(
    ui: kui_ui::Ui&,
    canvas_eid: u64,
    is_left: bool,
    items: const FallbackAttempt[:],
    vis_arr: const f32[:],
    spt_arr: const f32[:],
    stack_h: f32,
    link_idle: kgpui::Hsla,
    accent_blue: kgpui::Hsla,
    ok_col: kgpui::Hsla,
    fail_col: kgpui::Hsla,
    has_pulse: bool,
    pulse_t: f32,
) -> kui_ui::El {
    let bw: f32 = LINK_CANVAS_W;
    let mid_y = stack_h * 0.5;
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let green_glow = kui_ui::rgb(0xd8ffe6);

    var idx: i64 = 0;
    while idx < items.len {
        let st = items[idx].status;
        let vis: f32 = if idx < vis_arr.len { vis_arr[idx] } else { 1.0 };
        let spt: f32 = if idx < spt_arr.len { spt_arr[idx] } else { 0.0 };
        let ry = idx * (ROW_H + ROW_GAP) + ROW_H * 0.5;

        if is_left {
            match st {
                Failed => {
                    paint_bezier_link(
                        dl, pb, 0.0, mid_y, bw, ry,
                        fail_col.opacity(vis), fail_col, false, 0.0, true, 1.5 + 0.3 * spt,
                    );
                },
                Trying => {
                    paint_bezier_link(
                        dl, pb, 0.0, mid_y, bw, ry,
                        accent_blue.opacity(0.65 * vis), accent_blue, has_pulse, pulse_t, false, 1.75 + 0.3 * spt,
                    );
                },
                Answered => {
                    paint_bezier_link(
                        dl, pb, 0.0, mid_y, bw, ry,
                        ok_col.opacity(vis), green_glow, has_pulse, pulse_t, false, 1.75 + 0.3 * spt,
                    );
                },
                _ => {
                    paint_bezier_link(
                        dl, pb, 0.0, mid_y, bw, ry,
                        link_idle.opacity(min(1.0, 0.78 * vis + 0.22 * spt)),
                        accent_blue,
                        has_pulse && spt > 0.5,
                        pulse_t,
                        false,
                        1.3 + 0.35 * spt,
                    );
                },
            }

            if idx > 0
                && items[idx - 1].status == AttemptStatus.Failed
                && (st == AttemptStatus.Trying || st == AttemptStatus.Answered)
            {
                let prev_y = (idx - 1) * (ROW_H + ROW_GAP) + ROW_H * 0.5 + 9.0;
                let cur_y = ry - 9.0;
                let rail_x = bw - 6.0;
                let cascade_col = if st == AttemptStatus.Trying { accent_blue } else { ok_col };
                paint_cascade_connector(
                    dl, pb, rail_x, prev_y, cur_y,
                    cascade_col.opacity(0.55 * vis), cascade_col,
                    has_pulse, pulse_t, 1.55,
                );
            }
        } else {
            if st == AttemptStatus.Answered {
                paint_bezier_link(
                    dl, pb, 0.0, ry, bw, mid_y,
                    ok_col.opacity(vis), green_glow, has_pulse, pulse_t, false, 1.8 + 0.3 * spt,
                );
            } else {
                paint_bezier_link(
                    dl, pb, 0.0, ry, bw, mid_y,
                    link_idle.opacity(0.6 * vis), link_idle, false, 0.0, false, 1.2,
                );
            }
        }
        idx += 1;
    }

    kui_ui::canvas_el(ui, bw, stack_h, dl.vertices)
        .id_u64(canvas_eid)
        .flex_none()
}

// Dotted backdrop canvas (`14px` grid of `1.5x1.5` dots, exact Rust L1583-1611)
fn build_dots_bg_canvas(
    ui: kui_ui::Ui&,
    w_px: f32,
    h_px: f32,
    dot_col_grid: kgpui::Hsla,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    let qc = kui_ui::to_rgba(dot_col_grid);
    let step: f32 = 14.0;
    let dot_sz: f32 = 1.5;
    var y: f32 = 8.0;
    while y < h_px - 4.0 {
        var x: f32 = 8.0;
        while x < w_px - 4.0 {
            let x2 = x + dot_sz;
            let y2 = y + dot_sz;
            kui_ui::emit_tri(dl, x, y, x2, y, x2, y2, qc);
            kui_ui::emit_tri(dl, x, y, x2, y2, x, y2, qc);
            x += step;
        }
        y += step;
    }
    kui_ui::canvas_el(ui, w_px, h_px, dl.vertices)
        .absolute()
        .top(0.0)
        .left(0.0)
}

// --- Rolling Readouts, Tactile Controls & Button Helpers ---

fn fbk_rolling_ms(
    ui: kui_ui::Ui&,
    eid: u64,
    value: f64,
    size_px: f32,
    color: kgpui::Hsla,
) -> kui_ui::El {
    let shown, dy = kui::pro_rolling_value(ui, eid, value);
    let rounded: i64 = floor(max(0.0, shown) + 0.5) as i64;
    var buf: u8[..24] = [];
    format(buf, rounded, "ms");
    kui_ui::text_el(ui, buf)
        .relative()
        .top(dy)
        .text_size(size_px)
        .text_color(color)
        .whitespace_nowrap()
}

fn fbk_rolling_usd(
    ui: kui_ui::Ui&,
    eid: u64,
    value: f64,
    size_px: f32,
    color: kgpui::Hsla,
) -> kui_ui::El {
    let shown, dy = kui::pro_rolling_value(ui, eid, value);
    let ten_thou: i64 = floor(max(0.0, shown) * 10000.0 + 0.5) as i64;
    let d0 = ten_thou / 10000;
    let rem = ten_thou % 10000;
    let d1 = rem / 1000;
    let d2 = (rem / 100) % 10;
    let d3 = (rem / 10) % 10;
    let d4 = rem % 10;
    var buf: u8[..24] = [];
    format(buf, "$", d0, ".", d1, d2, d3, d4);
    kui_ui::text_el(ui, buf)
        .relative()
        .top(dy)
        .text_size(size_px)
        .text_color(color)
        .whitespace_nowrap()
}

fn fbk_pro_btn(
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

fn fbk_tactile(
    ui: kui_ui::Ui&,
    eid: u64,
    role_val: kgpui::Role,
    aria: const u8[:],
    radius: f32,
    rest_bg: kgpui::Hsla,
    hover_bg: kgpui::Hsla,
    rest_border: kgpui::Hsla,
    hover_border: kgpui::Hsla,
    selected: bool,
    has_toggle: bool,
    toggled_val: bool,
    rm: bool,
    p: kui::ProPalette,
    content: kui_ui::El,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "t-hov"), ui.is_hovered(eid));
    let down = kui::pro_snappy(ui, eid_key(eid, "t-prs"), ui.control_pressed(eid));
    let sel_t = kui::pro_phase(ui, eid_key(eid, "t-sel"), selected, 0.20, 0.20);
    let bg_cur = kui::pro_mix_color(rest_bg, hover_bg, max(hov, sel_t * 0.65));
    let bdr_cur = kui::pro_mix_color(rest_border, hover_border, max(hov, sel_t));

    var card = kui_ui::div(ui)
        .id_u64(eid)
        .role(role_val)
        .aria_label(aria)
        .tab_index(0)
        .relative()
        .rounded(radius)
        .bg(bg_cur)
        .border_1()
        .border_color(bdr_cur)
        .cursor_pointer()
        .focus_ring(p.focus);

    if selected {
        card = card.selected(true);
    }
    if has_toggle {
        card = card.checked(toggled_val);
    }

    card.child(
        kui_ui::div(ui)
            .relative()
            .top(if rm { 0.0 } else { 0.5 * down })
            .w_full()
            .child(content),
    )
}

// --- State Query & Interaction Helpers (Loop-Bearing Helpers on Dynamic Slices) ---

fn find_trying_index(items: const FallbackAttempt[:]) -> i64 {
    var idx: i64 = 0;
    while idx < items.len {
        if items[idx].status == AttemptStatus.Trying { return idx; }
        idx += 1;
    }
    -1
}

fn find_answered_index(items: const FallbackAttempt[:]) -> i64 {
    var idx: i64 = 0;
    while idx < items.len {
        if items[idx].status == AttemptStatus.Answered { return idx; }
        idx += 1;
    }
    -1
}

fn compute_totals(items: const FallbackAttempt[:]) -> i64, f64 {
    var total_ms: i64 = 0;
    var total_cost: f64 = 0.0;
    var idx: i64 = 0;
    while idx < items.len {
        match items[idx].status {
            Failed => { total_ms += items[idx].duration_ms; },
            Answered => {
                total_ms += items[idx].duration_ms;
                total_cost += items[idx].cost_usd;
            },
            Trying => { total_ms += 380; },
            _ => {},
        }
        idx += 1;
    }
    return total_ms, total_cost;
}

fn find_hovered_model_index(items: const FallbackAttempt[:], ui: const kui_ui::Ui&, base: u64) -> i64 {
    var idx: i64 = 0;
    while idx < items.len {
        if ui.is_hovered(mrow_eid(base, items[idx].id)) { return idx; }
        idx += 1;
    }
    -1
}

fn find_focused_model_index(items: const FallbackAttempt[:], ui: const kui_ui::Ui&, base: u64) -> i64 {
    var idx: i64 = 0;
    while idx < items.len {
        if ui.is_focused(mrow_eid(base, items[idx].id)) { return idx; }
        idx += 1;
    }
    -1
}

fn sample_row_springs(
    ui: kui_ui::Ui&,
    base: u64,
    items: const FallbackAttempt[:],
    hovered_idx: i64,
    out_op: f32[..16]&,
    out_spt: f32[..16]&,
) {
    out_op.clear();
    out_spt.clear();
    var idx: i64 = 0;
    while idx < items.len && idx < MAX_ATTEMPTS {
        let base_op: f32 = match items[idx].status {
            Skipped => 0.52,
            Waiting => 0.78,
            _ => 1.0,
        };
        let target_op: f32 = if hovered_idx == idx {
            1.0
        } else if hovered_idx >= 0 {
            0.34
        } else {
            base_op
        };
        let target_spt: f32 = if hovered_idx == idx { 1.0 } else { 0.0 };
        let op = kui::pro_spring_f32(ui, row_op_eid(base, idx), target_op, 0.22);
        let spt = kui::pro_spring_f32(ui, row_spt_eid(base, idx), target_spt, 0.20);
        out_op.push(op);
        out_spt.push(spt);
        idx += 1;
    }
}

fn update_interactions(fc: FallbackChain&, ui: kui_ui::Ui&, base: u64, rm: bool) {
    if fc.loading { return; }

    let is_empty_view = fc.empty || fc.attempts_list.len == 0;
    if is_empty_view {
        let clicked_restore = ui.was_clicked(restore_fbk_eid(base))
            || (ui.was_clicked(base) && (ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space") || ui.key_pressed_named(" ")));
        if clicked_restore {
            fc.empty = false;
            fc.attempts_list = default_attempts();
            retry_with_motion(fc, rm);
            ui.request_animation_frame();
        }
        return;
    }

    // Track live hover across model rows
    let hov_idx = find_hovered_model_index(fc.attempts_list, ui, base);
    fc.hovered_idx = hov_idx;

    var handled_click = false;

    // Top bar Replay / Retry button
    if ui.was_clicked(replay_eid(base)) {
        retry_with_motion(fc, rm);
        ui.request_animation_frame();
        handled_click = true;
    }

    // Request / Response endpoint node toggles
    if !handled_click && ui.was_clicked(req_eid(base)) {
        if is_focused_request(fc.inspected) {
            fc.inspected = FocusedNode.Model { idx: 0 };
        } else {
            fc.inspected = FocusedNode.Request;
        }
        ui.request_animation_frame();
        handled_click = true;
    }

    if !handled_click && ui.was_clicked(resp_eid(base)) {
        if is_focused_response(fc.inspected) {
            fc.inspected = FocusedNode.Model { idx: 0 };
        } else {
            fc.inspected = FocusedNode.Response;
        }
        ui.request_animation_frame();
        handled_click = true;
    }

    // Model row toggles (also handles Return/Space when a model row has keyboard focus via engine click synthesis)
    if !handled_click {
        var idx: i64 = 0;
        while idx < fc.attempts_list.len {
            let rid = mrow_eid(base, fc.attempts_list[idx].id);
            if ui.was_clicked(rid) {
                let target_id = fc.attempts_list[idx].id;
                let _, _ = toggle_model_failure_with_motion(fc, target_id, rm);
                ui.request_animation_frame();
                handled_click = true;
                break;
            }
            idx += 1;
        }
    }

    // Keyboard navigation & shortcuts: Up, Down, Return, Space, r, Escape
    let up_pressed = ui.key_pressed_named("Up") || ui.key_pressed_named("ArrowUp");
    let down_pressed = ui.key_pressed_named("Down") || ui.key_pressed_named("ArrowDown");
    let activate_pressed = ui.key_pressed_named("Return")
        || ui.key_pressed_named("Enter")
        || ui.key_pressed_named("Space")
        || ui.key_pressed_named(" ");
    let retry_key = ui.key_pressed_named("r") || ui.key_pressed_named("R");
    let esc_pressed = ui.key_pressed_named("Escape");

    if esc_pressed {
        if is_focused_request(fc.inspected) || is_focused_response(fc.inspected) {
            let fallback_idx = if fc.focused_row >= 0 && fc.focused_row < fc.attempts_list.len { fc.focused_row } else { 0 };
            fc.inspected = FocusedNode.Model { idx: fallback_idx };
        }
        fc.hovered_idx = -1;
        fc.has_toast = false;
        ui.clear_focus();
        ui.request_animation_frame();
        return;
    }

    if fc.attempts_list.len == 0 { return; }

    let n = fc.attempts_list.len;
    let cur_focused_row = find_focused_model_index(fc.attempts_list, ui, base);
    if cur_focused_row >= 0 {
        fc.focused_row = cur_focused_row;
    }

    if down_pressed {
        let next_idx = if cur_focused_row >= 0 {
            (cur_focused_row + 1) % n
        } else if fc.focused_row >= 0 && fc.focused_row < n {
            (fc.focused_row + 1) % n
        } else {
            0
        };
        fc.focused_row = next_idx;
        fc.inspected = FocusedNode.Model { idx: next_idx };
        ui.set_focus(mrow_eid(base, fc.attempts_list[next_idx].id), true);
        ui.request_animation_frame();
    } else if up_pressed {
        let prev_idx = if cur_focused_row >= 0 {
            (cur_focused_row + n - 1) % n
        } else if fc.focused_row >= 0 && fc.focused_row < n {
            (fc.focused_row + n - 1) % n
        } else {
            n - 1
        };
        fc.focused_row = prev_idx;
        fc.inspected = FocusedNode.Model { idx: prev_idx };
        ui.set_focus(mrow_eid(base, fc.attempts_list[prev_idx].id), true);
        ui.request_animation_frame();
    } else if retry_key {
        retry_with_motion(fc, rm);
        ui.request_animation_frame();
    } else if activate_pressed && !handled_click {
        // Fallback activation if focus was on root group `base` or no engine click fired
        if ui.is_focused(req_eid(base)) {
            fc.inspected = if is_focused_request(fc.inspected) { FocusedNode.Model { idx: 0 } } else { FocusedNode.Request };
            ui.request_animation_frame();
        } else if ui.is_focused(resp_eid(base)) {
            fc.inspected = if is_focused_response(fc.inspected) { FocusedNode.Model { idx: 0 } } else { FocusedNode.Response };
            ui.request_animation_frame();
        } else if ui.is_focused(replay_eid(base)) {
            retry_with_motion(fc, rm);
            ui.request_animation_frame();
        } else if cur_focused_row >= 0 {
            let target_id = fc.attempts_list[cur_focused_row].id;
            let _, _ = toggle_model_failure_with_motion(fc, target_id, rm);
            ui.request_animation_frame();
        } else if ui.is_focused(base) || fc.focused_row >= 0 {
            let pick = if fc.focused_row >= 0 && fc.focused_row < n { fc.focused_row } else { 0 };
            let target_id = fc.attempts_list[pick].id;
            let _, _ = toggle_model_failure_with_motion(fc, target_id, rm);
            ui.request_animation_frame();
        }
    }
}

// --- Section Builders (Cleanly Extracted for libtcc -O2 Safety) ---

fn build_brand_artwork(ui: kui_ui::Ui&, brand: const u8[:], p: kui::ProPalette) -> kui_ui::El {
    let artwork = kui::pro_app_artwork(brand);
    if artwork.len > 0 {
        return kui_ui::svg_el(ui, artwork, 14.5, 24.0, p.ink);
    }
    let bm, has_bm = kui::infer_app_brand(brand);
    if has_bm {
        return kui::brand_mark_el(ui, bm, 14.5, p.ink);
    }
    kui::pro_icon(ui, kui::ProIcon.Sparkles, 13.0, p.ink)
}

fn build_seg_bar(
    ui: kui_ui::Ui&,
    status: AttemptStatus,
    stage_frac: f32,
    dot_w: f32,
    dot_gap: f32,
    accent_blue: kgpui::Hsla,
    ok_col: kgpui::Hsla,
    fail_col: kgpui::Hsla,
    dot_idle_bg: kgpui::Hsla,
) -> kui_ui::El {
    var bar = kui_ui::div(ui).mt(4.0).flex_row().items_center().gap(dot_gap);
    let lit_raw: i64 = ceil(stage_frac * SEG_DOTS) as i64;
    let lit: i64 = max(3, min(19, lit_raw));
    var d_i: i64 = 0;
    while d_i < SEG_DOTS {
        let dot_fill = match status {
            Failed => if d_i < 9 { fail_col.opacity(0.82) } else { dot_idle_bg },
            Trying => if d_i + 1 == lit {
                accent_blue
            } else if d_i < lit {
                accent_blue.opacity(0.80)
            } else {
                dot_idle_bg
            },
            Answered => ok_col.opacity(0.80),
            _ => dot_idle_bg,
        };
        bar = bar.child(kui_ui::div(ui).w(dot_w).h(3.5).rounded(1.5).bg(dot_fill).flex_none());
        d_i += 1;
    }
    bar
}

fn count_failed_before(items: const FallbackAttempt[:], stop_idx: i64) -> i64 {
    var cnt: i64 = 0;
    var j: i64 = 0;
    while j < stop_idx && j < items.len {
        if items[j].status == AttemptStatus.Failed { cnt += 1; }
        j += 1;
    }
    cnt
}

fn build_models_column(
    ui: kui_ui::Ui&,
    base: u64,
    items: const FallbackAttempt[:],
    row_op: const f32[:],
    hovered_idx: i64,
    trying_idx: i64,
    controlled: bool,
    run_age_s: f32,
    show_provider: bool,
    compact_stack: bool,
    container_w: f32,
    card_bg: kgpui::Hsla,
    accent_blue: kgpui::Hsla,
    ok_col: kgpui::Hsla,
    ok_ink: kgpui::Hsla,
    fail_col: kgpui::Hsla,
    fail_ink: kgpui::Hsla,
    hover_border: kgpui::Hsla,
    dot_idle_bg: kgpui::Hsla,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let min_col_w: f32 = if compact_stack {
        220.0
    } else if container_w >= 690.0 {
        304.0
    } else {
        0.0
    };
    let tight_mid = !compact_stack && container_w < 640.0;
    let seg_dot_w: f32 = if tight_mid { 3.5 } else { 5.0 };
    let seg_gap: f32 = if tight_mid { 1.5 } else { 3.0 };

    var col = kui_ui::div(ui)
        .flex_1()
        .min_w(min_col_w)
        .flex_col()
        .gap(ROW_GAP);

    var idx: i64 = 0;
    while idx < items.len {
        let att = items[idx];
        let status = att.status;
        let is_hovered = hovered_idx == idx;
        let vis: f32 = if idx < row_op.len { row_op[idx] } else { 1.0 };

        let badge_bg = match status {
            Trying => accent_blue,
            Failed => fail_col,
            Answered => ok_col,
            _ => card_bg,
        };
        let badge_fg = match status {
            Trying => kui_ui::rgb(0xffffff),
            Failed => kui_ui::rgb(0xffffff),
            Answered => kui_ui::rgb(0xffffff),
            _ => p.muted,
        };
        let row_border = match status {
            Trying => accent_blue.opacity(0.62),
            Answered => ok_col.opacity(0.55),
            Failed => fail_col.opacity(0.38),
            _ => p.line,
        };

        let status_el = match status {
            Trying => kui::pro_shimmer_text(
                ui,
                mrow_shim_eid(base, att.id),
                kui::tr(ui, "Trying…", "正在尝试请求…"),
                accent_blue,
                p.strong,
                11.5,
                15.0,
            ),
            Failed => kui::pro_swap_label(
                ui,
                mrow_st_eid(base, att.id),
                localize_str(ui, att.failure_reason),
                11.5,
                fail_ink,
                false,
            ),
            Answered => kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(4.5)
                .child(kui::pro_check_draw(ui, mrow_chk_eid(base, att.id), true, 12.0, false, ok_ink))
                .child(kui::pro_swap_label(
                    ui,
                    mrow_st_eid(base, att.id),
                    kui::tr(ui, "Answered · 200 OK", "成功响应 · 200 OK"),
                    11.5,
                    ok_ink,
                    true,
                )),
            Skipped => kui::pro_swap_label(
                ui,
                mrow_st_eid(base, att.id),
                kui::tr(ui, "Waiting", "排队待命"),
                11.5,
                p.muted,
                false,
            ),
            Waiting => kui::pro_swap_label(
                ui,
                mrow_st_eid(base, att.id),
                if trying_idx >= 0 && trying_idx + 1 == idx {
                    kui::tr(ui, "Up next", "下一顺位备选")
                } else {
                    kui::tr(ui, "Waiting", "排队待命")
                },
                11.5,
                p.muted,
                false,
            ),
        };

        let failed_before = count_failed_before(items, idx);
        let stage_frac: f32 = if controlled || rm {
            0.62
        } else {
            let stage_t0 = failed_before * STAGE_DUR;
            kui_ui::clampf((run_age_s - stage_t0) / STAGE_DUR, 0.18, 0.96)
        };

        let seg_bar = build_seg_bar(
            ui, status, stage_frac, seg_dot_w, seg_gap,
            accent_blue, ok_col, fail_col, dot_idle_bg,
        );

        let right_metrics = match status {
            Failed => kui_ui::div(ui)
                .flex_none()
                .flex_col()
                .items_end()
                .child(kui::pro_swap_label(ui, mrow_lat_eid(base, att.id), format_ms(att.duration_ms), 11.5, p.ink, false))
                .child(kui_ui::text_el(ui, format_cost(0.0)).text_size(11.0).text_color(p.muted).whitespace_nowrap()),
            Answered => kui_ui::div(ui)
                .flex_none()
                .flex_col()
                .items_end()
                .child(kui::pro_swap_label(ui, mrow_lat_eid(base, att.id), format_ms(att.duration_ms), 11.5, p.ink, false))
                .child(kui_ui::text_el(ui, format_cost(att.cost_usd)).text_size(11.0).text_color(p.muted).whitespace_nowrap()),
            Trying => {
                let est_ms: i64 = max(380, floor(stage_frac * att.duration_ms) as i64);
                kui_ui::div(ui)
                    .flex_none()
                    .flex_col()
                    .items_end()
                    .child(kui::pro_swap_label(ui, mrow_lat_eid(base, att.id), format_ms(est_ms), 11.5, p.ink, false))
                    .child(kui_ui::text_el(ui, format_cost(att.cost_usd * 0.5)).text_size(11.0).text_color(p.muted).whitespace_nowrap())
            },
            _ => kui_ui::div(ui)
                .flex_none()
                .child(kui_ui::text_el(ui, "–").text_size(11.5).text_color(p.faint)),
        };

        var num_buf: u8[..8] = [];
        format(num_buf, idx + 1);

        // Brand tile (`28x28`) with priority badge overlaid at `bottom(-4), right(-5)` (exact Rust L1314-1349)
        let brand_tile = kui_ui::div(ui)
            .size(28.0)
            .flex_none()
            .relative()
            .rounded(7.0)
            .bg(if p.dark { kui_ui::rgb(0x2b2b30) } else { kui_ui::rgb(0xffffff) })
            .border_1()
            .border_color(p.line)
            .flex_row()
            .items_center()
            .justify_center()
            .child(build_brand_artwork(ui, att.brand, p))
            .child(
                kui_ui::div(ui)
                    .absolute()
                    .right(-5.0)
                    .bottom(-4.0)
                    .min_w(14.0)
                    .h(14.0)
                    .px_pad(3.0)
                    .rounded_full()
                    .bg(badge_bg)
                    .border_1()
                    .border_color(p.line)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(kui_ui::text_el(ui, num_buf).text_size(8.5).font_semibold().text_color(badge_fg)),
            );

        var heading_row = el_items_baseline(
            kui_ui::div(ui)
                .flex_row()
                .gap(6.0)
                .min_w_0(),
        )
            .child(
                kui_ui::text_el(ui, att.model)
                    .flex_none()
                    .whitespace_nowrap()
                    .text_size(12.5)
                    .line_height(16.0)
                    .font_medium()
                    .text_color(p.ink),
            );
        if show_provider {
            heading_row = heading_row.child(
                kui_ui::text_el(ui, att.provider)
                    .flex_1()
                    .min_w_0()
                    .text_size(11.0)
                    .line_height(15.0)
                    .text_color(p.faint)
                    .truncate(),
            );
        }

        var row_inner = kui_ui::div(ui)
            .w_full()
            .h(ROW_H)
            .pl(10.0)
            .pr(12.0)
            .flex_row()
            .items_center()
            .gap(10.0)
            .child(brand_tile)
            .child(
                kui_ui::div(ui)
                    .flex_1()
                    .min_w_0()
                    .flex_col()
                    .justify_center()
                    .child(heading_row)
                    .child(status_el)
                    .child(seg_bar),
            );

        if is_hovered {
            let chip_bg = if att.will_fail { p.red_soft } else { p.chip };
            let chip_fg = if att.will_fail { fail_ink } else { p.text };
            let chip_lbl = if att.will_fail {
                kui::tr(ui, "Restore", "恢复正常")
            } else {
                kui::tr(ui, "Fail 429", "模拟限流")
            };
            row_inner = row_inner.child(
                kui_ui::div(ui)
                    .h(19.0)
                    .px_pad(6.0)
                    .flex_none()
                    .rounded(5.0)
                    .bg(chip_bg)
                    .border_1()
                    .border_color(chip_fg.opacity(0.22))
                    .flex_row()
                    .items_center()
                    .child(kui_ui::text_el(ui, chip_lbl).text_size(10.5).font_medium().text_color(chip_fg).whitespace_nowrap()),
            );
        }

        row_inner = row_inner.child(right_metrics);

        var row_aria: u8[..160] = [];
        let aria_state = if att.will_fail {
            kui::tr(ui, "simulating outage (click to restore)", "模拟故障（点击恢复）")
        } else {
            kui::tr(ui, "healthy (click to simulate failover)", "健康可用（点击模拟故障转移）")
        };
        format(row_aria, "#", idx + 1, " ", att.model, " — ", aria_state);

        let hov_tint = if status == AttemptStatus.Answered { ok_col } else { accent_blue };
        let model_card = fbk_tactile(
            ui,
            mrow_eid(base, att.id),
            kgpui::Role.Switch,
            row_aria,
            10.0,
            card_bg,
            kui::pro_mix_color(card_bg, hov_tint, if p.dark { 0.05 } else { 0.03 }),
            row_border,
            hover_border,
            false,
            true,
            !att.will_fail,
            rm,
            p,
            row_inner,
        )
            .w_full()
            .h(ROW_H)
            .opacity(vis)
            .shadow(fbk_card_shadow(p.dark));

        col = col.child(model_card);
        idx += 1;
    }

    col
}

fn build_top_bar(
    ui: kui_ui::Ui&,
    base: u64,
    title_loc: const u8[:],
    n_models: i64,
    trying_idx: i64,
    answered_idx: i64,
    is_all_failed: bool,
    total_ms: i64,
    total_cost: f64,
    accent_blue: kgpui::Hsla,
    ok_col: kgpui::Hsla,
    ok_ink: kgpui::Hsla,
    fail_col: kgpui::Hsla,
    fail_ink: kgpui::Hsla,
    zh: bool,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    var state_txt: u8[..64] = [];
    var dot_col = p.faint;
    var state_fg = p.muted;

    if trying_idx >= 0 {
        dot_col = accent_blue;
        state_fg = p.ink;
        if zh {
            format(state_txt, "第 ", trying_idx + 1, " / ", n_models, " 次尝试");
        } else {
            format(state_txt, "Attempt ", trying_idx + 1, " of ", n_models);
        }
    } else if answered_idx >= 0 {
        dot_col = ok_col;
        state_fg = ok_ink;
        let ms_f = format_ms(total_ms);
        if zh {
            format(state_txt, "已在 ", ms_f, " 内成功响应");
        } else {
            format(state_txt, "Answered in ", ms_f);
        }
    } else if is_all_failed {
        dot_col = fail_col;
        state_fg = fail_ink;
        if zh {
            format(state_txt, "全部 ", n_models, " 个模型尝试失败");
        } else {
            format(state_txt, "All ", n_models, " attempts failed");
        }
    } else {
        state_txt.append(kui::tr(ui, "Queued", "等待请求"));
    }

    let state_lead = if answered_idx >= 0 {
        kui::pro_check_draw(ui, sum_chk_eid(base), true, 12.5, false, ok_ink)
    } else {
        kui_ui::div(ui).size(6.0).rounded_full().bg(dot_col).flex_none()
    };

    let replay_lbl = if is_all_failed {
        kui::tr(ui, "Retry", "重试请求")
    } else {
        kui::tr(ui, "Replay", "重播转移")
    };
    let replay_style = if is_all_failed {
        kui::ProBtnStyle.Primary
    } else {
        kui::ProBtnStyle.Secondary
    };
    let replay_btn = fbk_pro_btn(
        ui,
        replay_eid(base),
        replay_lbl,
        true,
        kui::ProIcon.Refresh,
        replay_style,
        true,
        rm,
        p,
    );

    kui_ui::div(ui)
        .id_u64(summary_eid(base))
        .role(kgpui::Role.Status)
        .aria_label(state_txt)
        .w_full()
        .min_h(28.0)
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(10.0)
        .child(
            kui_ui::text_el(ui, title_loc)
                .text_size(13.0)
                .font_medium()
                .text_color(p.strong)
                .truncate(),
        )
        .child(
            kui_ui::div(ui)
                .flex_row()
                .flex_wrap()
                .items_center()
                .gap(12.0)
                .child(
                    kui_ui::div(ui)
                        .flex_row()
                        .items_center()
                        .gap(6.0)
                        .child(state_lead)
                        .child(kui::pro_swap_label(ui, sum_lbl_eid(base), state_txt, 12.0, state_fg, true)),
                )
                .child(
                    kui_ui::div(ui)
                        .pl(10.0)
                        .border_l_1()
                        .border_color(p.line_strong)
                        .flex_none()
                        .flex_row()
                        .items_center()
                        .gap(4.0)
                        .child(kui::pro_icon(ui, kui::ProIcon.Clock, 12.0, p.faint))
                        .child(fbk_rolling_ms(ui, tot_ms_eid(base), total_ms, 12.0, p.ink)),
                )
                .child(
                    kui_ui::div(ui)
                        .pl(10.0)
                        .border_l_1()
                        .border_color(p.line_strong)
                        .flex_none()
                        .flex_row()
                        .items_center()
                        .child(fbk_rolling_usd(ui, tot_cost_eid(base), total_cost, 12.0, p.ink)),
                )
                .child(replay_btn),
        )
}

fn build_endpoint_detail(
    ui: kui_ui::Ui&,
    base: u64,
    fc: const FallbackChain&,
    answered_idx: i64,
    is_all_failed: bool,
    card_bg: kgpui::Hsla,
    req_sq_bg: kgpui::Hsla,
    resp_sq_bg: kgpui::Hsla,
    accent_blue: kgpui::Hsla,
    resp_ic_fg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El, bool {
    if is_focused_request(fc.inspected) {
        let inner = kui_ui::div(ui)
            .flex_row()
            .items_start()
            .gap(9.0)
            .child(
                kui_ui::div(ui)
                    .size(22.0)
                    .flex_none()
                    .rounded(6.0)
                    .bg(req_sq_bg)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(kui::pro_icon(ui, kui::ProIcon.Sparkles, 12.0, accent_blue)),
            )
            .child(
                kui_ui::div(ui)
                    .flex_1()
                    .min_w_0()
                    .flex_col()
                    .gap(1.0)
                    .child(
                        kui_ui::text_el(ui, kui::tr(ui, "Incoming prompt", "入站提示词"))
                            .text_size(11.5)
                            .font_medium()
                            .text_color(p.strong),
                    )
                    .child(
                        kui_ui::text_el(ui, fc.request.text)
                            .text_size(11.5)
                            .line_height(17.0)
                            .text_color(p.text),
                    ),
            );
        let card = kui_ui::div(ui)
            .id_u64(detail_card_eid(base))
            .w_full()
            .px_pad(12.0)
            .py_pad(9.0)
            .rounded(10.0)
            .bg(card_bg)
            .border_1()
            .border_color(p.line)
            .shadow(fbk_card_shadow(p.dark))
            .child(inner);
        return kui::pro_view_transition(ui, det_vtx_eid(base), 1, card), true;
    }

    if is_focused_response(fc.inspected) {
        var hdr_buf: u8[..96] = [];
        if answered_idx >= 0 && answered_idx < fc.attempts_list.len {
            format(hdr_buf, kui::tr(ui, "Answered by", "响应模型："), " ", fc.attempts_list[answered_idx].model);
        } else {
            hdr_buf.append(kui::tr(ui, "Awaiting completion", "等待模型完成响应"));
        }

        let body_txt: const u8[:] = if answered_idx >= 0 {
            fc.response.text
        } else if is_all_failed {
            kui::tr(
                ui,
                "Every configured provider failed — click a model row to restore it or press Retry.",
                "所有候选模型均返回错误——点击任一模型行恢复正常或点击重试。",
            )
        } else {
            kui::tr(ui, "Routing request across fallback chain…", "正在沿备用链路由请求…")
        };

        let inner = kui_ui::div(ui)
            .flex_row()
            .items_start()
            .gap(9.0)
            .child(
                kui_ui::div(ui)
                    .size(22.0)
                    .flex_none()
                    .rounded(6.0)
                    .bg(resp_sq_bg)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(kui::pro_icon(ui, kui::ProIcon.Thread, 12.0, resp_ic_fg)),
            )
            .child(
                kui_ui::div(ui)
                    .flex_1()
                    .min_w_0()
                    .flex_col()
                    .gap(1.0)
                    .child(
                        kui_ui::text_el(ui, hdr_buf)
                            .text_size(11.5)
                            .font_medium()
                            .text_color(p.strong),
                    )
                    .child(
                        kui_ui::text_el(ui, body_txt)
                            .text_size(11.5)
                            .line_height(17.0)
                            .text_color(if answered_idx >= 0 { p.text } else { p.muted }),
                    ),
            );
        let card = kui_ui::div(ui)
            .id_u64(detail_card_eid(base))
            .w_full()
            .px_pad(12.0)
            .py_pad(9.0)
            .rounded(10.0)
            .bg(card_bg)
            .border_1()
            .border_color(p.line)
            .shadow(fbk_card_shadow(p.dark))
            .child(inner);
        return kui::pro_view_transition(ui, det_vtx_eid(base), 2, card), true;
    }

    return kui_ui::div(ui), false;
}

fn build_loading_view(
    ui: kui_ui::Ui&,
    base: u64,
    title_loc: const u8[:],
    vp_cap: f32,
    phase: f32,
    p: kui::ProPalette,
) -> kui_ui::El {
    let w_a = min(240.0, max(120.0, vp_cap));
    let w_b = min(720.0, max(120.0, vp_cap));
    let root_box = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(title_loc)
        .tab_index(0)
        .w_full()
        .max_w(740.0)
        .flex_col()
        .gap(12.0)
        .focus_ring(p.focus)
        .child(kui::pro_skeleton_bar_shimmer(ui, w_a, 20.0, 6.0, phase).id_u64(loading_bar_a_eid(base)))
        .child(kui::pro_skeleton_bar_shimmer(ui, w_b, 290.0, 12.0, phase + 0.15).w_full().id_u64(loading_bar_b_eid(base)));

    kui_ui::div(ui)
        .w_full()
        .flex_row()
        .justify_center()
        .child(root_box)
}

fn build_empty_view(
    ui: kui_ui::Ui&,
    base: u64,
    title_loc: const u8[:],
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let cta_btn = fbk_pro_btn(
        ui,
        restore_fbk_eid(base),
        kui::tr(ui, "Load sample chain", "加载示例故障转移链"),
        false,
        kui::ProIcon.Refresh,
        kui::ProBtnStyle.Secondary,
        false,
        rm,
        p,
    );

    let card = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(title_loc)
        .tab_index(0)
        .w_full()
        .max_w(740.0)
        .rounded(12.0)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .focus_ring(p.focus)
        .child(
            kui_ui::div(ui)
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
                    kui_ui::text_el(ui, kui::tr(ui, "No fallback models configured", "尚未配置备用模型链"))
                        .text_size(14.0)
                        .font_medium()
                        .text_color(p.ink),
                )
                .child(
                    kui_ui::text_el(
                        ui,
                        kui::tr(
                            ui,
                            "Add ordered model candidates to visualize failover routing and latency.",
                            "添加按优先级排列的模型列表即可可视化故障转移路由与耗时。",
                        ),
                    )
                        .max_w(320.0)
                        .text_size(13.0)
                        .line_height(19.0)
                        .text_color(p.muted)
                        .text_center(),
                )
                .child(kui_ui::div(ui).pt(4.0).child(cta_btn)),
        );

    kui_ui::div(ui)
        .w_full()
        .flex_row()
        .justify_center()
        .child(card)
}

// --- Main Render Entry Points ---

fn render(fc: FallbackChain&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = ui.reduced_motion || kui::disabled_motion();
    let zh = is_zh(ui);
    let base = root_eid(fc.id_buf);

    let now = kui_ui::now_secs();
    if fc.boot_at <= 0.0 || now < fc.boot_at {
        fc.boot_at = now;
    }
    if fc.run_started <= 0.0 || now < fc.run_started {
        fc.run_started = now;
    }

    let vp_cap: f32 = if ui.viewport_w > 20.0 { min(756.0, max(280.0, ui.viewport_w)) } else { 756.0 };
    let measured = ui.bounds_of(base).size.width;
    if measured > 20.0 {
        fc.measured_width = min(measured, vp_cap);
    } else {
        fc.measured_width = vp_cap;
    }
    let container_w = max(320.0, fc.measured_width);
    let title_loc = localize_str(ui, fc.title);

    // 1. Pre-render interaction, hover, & keyboard dispatch
    update_interactions(fc, ui, base, rm);

    // 2. Loading skeleton state (exact Rust L559-575)
    if fc.loading {
        let phase: f32 = max(0.0, (now - fc.boot_at) as f32) * 0.9;
        if !rm {
            ui.request_animation_frame();
        }
        return build_loading_view(ui, base, title_loc, vp_cap, phase, p);
    }

    // 3. Empty state (exact Rust L577-607)
    if fc.empty || fc.attempts_list.len == 0 {
        return build_empty_view(ui, base, title_loc, rm, p);
    }

    // 4. Advance failover wave & emit `Settled` once settled (exact Rust L609-623)
    let run_age_s: f32 = if rm { 99.0 } else { max(0.0, (now - fc.run_started) as f32) };
    if !fc.controlled {
        let animating = recompute_statuses_at(fc, run_age_s);
        if animating && !rm {
            ui.request_animation_frame();
        } else if !animating && !fc.settled_emitted {
            fc.settled_emitted = true;
            let win_id, has_win = answered_model_id(fc);
            push_event(
                fc,
                FallbackChainEvent.Settled {
                    has_winner: has_win,
                    model_id: buf48(win_id),
                },
            );
        }
    }

    let trying_idx = find_trying_index(fc.attempts_list);
    let answered_idx = find_answered_index(fc.attempts_list);
    let is_all_failed = all_failed(fc);

    let elapsed_s: f32 = max(0.0, (now - fc.boot_at) as f32);
    if (trying_idx >= 0 || answered_idx >= 0) && !rm {
        ui.request_animation_frame();
    }
    let has_pulse = !rm;
    let pulse_t: f32 = if rm { 0.0 } else { kui_ui::clamp01(frac_f32(elapsed_s / 1.35)) };

    let total_ms, total_cost = compute_totals(fc.attempts_list);

    // Responsive breakpoints (exact Rust L664-665)
    let show_provider = container_w >= 640.0;
    let compact_stack = container_w < 540.0;

    let area_bg = if p.dark { kui_ui::rgb(0x19191b) } else { kui_ui::rgb(0xfbfbfb) };
    let card_bg = if p.dark { kui_ui::rgb(0x232327) } else { kui_ui::rgb(0xffffff) };
    let fill_bg = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.08) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.05) };
    let link_idle = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.18) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.15) };
    let accent_blue = if p.dark { kui_ui::rgb(0x4fb0fe) } else { kui_ui::rgb(0x0070d6) };
    let ok_col = p.green;
    let ok_ink = p.green_ink;
    let fail_col = p.red;
    let fail_ink = p.red_ink;
    let hover_border = p.line_strong;
    let dot_idle_bg = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.085) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.065) };

    // Pre-sample per-provider spotlight & opacity springs
    var vis_arr: f32[..16] = [];
    var spt_arr: f32[..16] = [];
    sample_row_springs(ui, base, fc.attempts_list, fc.hovered_idx, vis_arr, spt_arr);

    // 5. Top Summary Bar
    let top_bar = build_top_bar(
        ui, base, title_loc, fc.attempts_list.len,
        trying_idx, answered_idx, is_all_failed,
        total_ms, total_cost,
        accent_blue, ok_col, ok_ink, fail_col, fail_ink,
        zh, rm, p,
    );

    // 6. Request & Response Endpoint Nodes (exact Rust L870-1059)
    let ep_w: f32 = if compact_stack {
        min(172.0, max(120.0, (container_w - 38.0) * 0.5))
    } else {
        132.0
    };
    let req_selected = is_focused_request(fc.inspected);
    let req_sq_bg = accent_blue.opacity(if p.dark { 0.14 } else { 0.10 });
    var req_aria: u8[..80] = [];
    format(req_aria, "Request · ", fc.route);

    let req_inner = kui_ui::div(ui)
        .w(ep_w)
        .h(50.0)
        .px_pad(9.0)
        .flex_row()
        .items_center()
        .gap(8.0)
        .child(
            kui_ui::div(ui)
                .size(28.0)
                .flex_none()
                .rounded(7.0)
                .bg(req_sq_bg)
                .border_1()
                .border_color(accent_blue.opacity(0.22))
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui::pro_icon(ui, kui::ProIcon.Sparkles, 14.0, accent_blue)),
        )
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .flex_col()
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Request", "入站请求"))
                        .text_size(12.5)
                        .line_height(16.0)
                        .font_medium()
                        .text_color(p.strong)
                        .truncate(),
                )
                .child(
                    kui_ui::text_el(ui, fc.route)
                        .font_mono()
                        .text_size(10.5)
                        .line_height(14.0)
                        .text_color(p.muted)
                        .truncate(),
                ),
        );

    let req_node = fbk_tactile(
        ui,
        req_eid(base),
        kgpui::Role.Button,
        req_aria,
        10.0,
        card_bg,
        kui::pro_mix_color(card_bg, accent_blue, if p.dark { 0.06 } else { 0.03 }),
        if req_selected { accent_blue.opacity(0.6) } else { p.line },
        hover_border,
        req_selected,
        false,
        false,
        rm,
        p,
        req_inner,
    )
        .w(ep_w)
        .h(50.0)
        .flex_none()
        .shadow(fbk_card_shadow(p.dark));

    let resp_selected = is_focused_response(fc.inspected);
    let resp_sub: const u8[:] = if answered_idx >= 0 {
        kui::tr(ui, "200 OK", "已返回")
    } else if is_all_failed {
        kui::tr(ui, "No answer", "未获得响应")
    } else {
        kui::tr(ui, "Waiting…", "等待中…")
    };
    let resp_bdr = if resp_selected {
        accent_blue.opacity(0.6)
    } else if answered_idx >= 0 {
        ok_col.opacity(0.50)
    } else if is_all_failed {
        fail_col.opacity(0.45)
    } else {
        p.line
    };
    let resp_op = kui::pro_spring_f32(
        ui,
        resp_op_eid(base),
        if answered_idx >= 0 || is_all_failed { 1.0 } else { 0.76 },
        0.22,
    );
    let resp_sq_bg = if answered_idx >= 0 {
        ok_col.opacity(0.14)
    } else if is_all_failed {
        fail_col.opacity(0.14)
    } else {
        fill_bg
    };
    let resp_sq_bdr = if answered_idx >= 0 {
        ok_col.opacity(0.26)
    } else if is_all_failed {
        fail_col.opacity(0.26)
    } else {
        p.line
    };
    let resp_ic_fg = if answered_idx >= 0 {
        ok_ink
    } else if is_all_failed {
        fail_ink
    } else {
        p.muted
    };

    var resp_aria: u8[..80] = [];
    format(resp_aria, "Response · ", resp_sub);

    let resp_inner = kui_ui::div(ui)
        .w(ep_w)
        .h(50.0)
        .px_pad(9.0)
        .flex_row()
        .items_center()
        .gap(8.0)
        .child(
            kui_ui::div(ui)
                .size(28.0)
                .flex_none()
                .rounded(7.0)
                .bg(resp_sq_bg)
                .border_1()
                .border_color(resp_sq_bdr)
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui::pro_icon(ui, kui::ProIcon.Thread, 14.0, resp_ic_fg)),
        )
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .flex_col()
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Response", "返回结果"))
                        .text_size(12.5)
                        .line_height(16.0)
                        .font_medium()
                        .text_color(p.strong)
                        .truncate(),
                )
                .child(kui::pro_swap_label(ui, resp_sub_eid(base), resp_sub, 11.0, resp_ic_fg, false)),
        );

    let resp_node = fbk_tactile(
        ui,
        resp_eid(base),
        kgpui::Role.Button,
        resp_aria,
        10.0,
        card_bg,
        kui::pro_mix_color(card_bg, ok_col, if p.dark { 0.06 } else { 0.03 }),
        resp_bdr,
        hover_border,
        resp_selected,
        false,
        false,
        rm,
        p,
        resp_inner,
    )
        .w(ep_w)
        .h(50.0)
        .flex_none()
        .opacity(resp_op)
        .shadow(fbk_card_shadow(p.dark));

    // 7. Ordered Priority Model Cards
    let n_models = fc.attempts_list.len;
    let stack_h: f32 = n_models * ROW_H + max(0, n_models - 1) * ROW_GAP;
    let models_col = build_models_column(
        ui, base, fc.attempts_list, vis_arr,
        fc.hovered_idx, trying_idx, fc.controlled, run_age_s,
        show_provider, compact_stack, container_w,
        card_bg, accent_blue, ok_col, ok_ink, fail_col, fail_ink, hover_border, dot_idle_bg,
        rm, p,
    );

    // 8. Flow Stage (Compact Stacked `< 540px` vs Full Horizontal + Dotted Backdrop + 44px Bezier Canvases)
    let flow_stage = if compact_stack {
        kui_ui::div(ui)
            .id_u64(flow_stage_eid(base))
            .w_full()
            .p(14.0)
            .rounded(12.0)
            .bg(area_bg)
            .border_1()
            .border_color(p.line)
            .shadow(fbk_card_shadow(p.dark))
            .flex_col()
            .gap(12.0)
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .flex_row()
                    .flex_wrap()
                    .items_center()
                    .justify_between()
                    .gap(8.0)
                    .child(req_node)
                    .child(resp_node),
            )
            .child(models_col)
    } else {
        let dot_col_grid = if p.dark {
            kgpui::hsla(0.0, 0.0, 1.0, 0.05)
        } else {
            kgpui::hsla(0.0, 0.0, 0.0, 0.045)
        };
        let stage_bounds = ui.bounds_of(flow_stage_eid(base));
        let bg_w: f32 = if stage_bounds.size.width > 20.0 {
            min(stage_bounds.size.width, container_w) - 2.0
        } else {
            container_w - 2.0
        };
        let bg_h: f32 = stack_h + 40.0;
        let dots_bg = build_dots_bg_canvas(ui, max(16.0, bg_w), max(16.0, bg_h), dot_col_grid);

        let left_links = build_links_canvas(
            ui, left_links_eid(base), true, fc.attempts_list, vis_arr, spt_arr, stack_h,
            link_idle, accent_blue, ok_col, fail_col, has_pulse, pulse_t,
        );
        let right_links = build_links_canvas(
            ui, right_links_eid(base), false, fc.attempts_list, vis_arr, spt_arr, stack_h,
            link_idle, accent_blue, ok_col, fail_col, has_pulse, pulse_t,
        );

        kui_ui::div(ui)
            .id_u64(flow_stage_eid(base))
            .w_full()
            .relative()
            .py_pad(20.0)
            .px_pad(16.0)
            .rounded(12.0)
            .bg(area_bg)
            .border_1()
            .border_color(p.line)
            .shadow(fbk_card_shadow(p.dark))
            .overflow_hidden()
            .child(dots_bg)
            .child(
                kui_ui::div(ui)
                    .relative()
                    .w_full()
                    .flex_row()
                    .items_center()
                    .child(req_node)
                    .child(left_links)
                    .child(models_col)
                    .child(right_links)
                    .child(resp_node),
            )
    };

    // 9. Root Container + Optional Endpoint Inspector + Auto-Expiring Timed Toast
    var root_box = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(title_loc)
        .tab_index(0)
        .w_full()
        .max_w(756.0)
        .relative()
        .flex_col()
        .gap(10.0)
        .focus_ring(p.focus)
        .child(top_bar)
        .child(flow_stage);

    let detail_el, has_detail = build_endpoint_detail(
        ui, base, fc, answered_idx, is_all_failed,
        card_bg, req_sq_bg, resp_sq_bg, accent_blue, resp_ic_fg, p,
    );
    if has_detail {
        root_box = root_box.child(detail_el);
    }

    if fc.has_toast && fc.toast_msg.len > 0 {
        root_box = root_box.child(
            kui::pro_timed_toast(ui, toast_eid(base), fc.toast_timer, fc.toast_msg).overlay(),
        );
    }

    kui_ui::div(ui)
        .w_full()
        .flex_row()
        .justify_center()
        .child(root_box)
}

// Alternate argument-order compatibility overload.
fn render(ui: kui_ui::Ui&, fc: FallbackChain&) -> kui_ui::El {
    render(fc, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: FallbackChain[16] = [FallbackChain {}; 16];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("fallback-chain"); }
    buf48(str("fallback-chain-", slot))
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let fc .= previews[slot];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        fc = new(sid);
    }
    fc.render(ui)
}
