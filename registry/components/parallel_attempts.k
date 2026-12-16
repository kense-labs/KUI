// ParallelAttempts — Best-of-N parallel agent attempts racer with live spring progress bars,
// judge scores, automatic winner crowning, hover "Use this one" pills, and monospace unified diff inspector.
// 1:1 source-level, visual, layout, motion, responsive, keyboard, ARIA, and interaction pure-K port of upstream KUI:
//   - registry/src/components/parallel_attempts.rs (commit 1bc549e)
//   - apps/story/src/extra_story/affect_pro.rs (L1241-1254)

namespace kui_parallel_attempts;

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

const PANEL_MAX_W: f32 = 756.0;
const ROW_H: f32 = 52.0;
const BAR_W: f32 = 196.0;
const BAR_H: f32 = 6.0;
const RIGHT_COL_W: f32 = 98.0;
const MOBILE_STACK_W: f32 = 460.0;
const COMPACT_BAR_W: f32 = 560.0;
const RACE_TOTAL_SECS: f32 = 2.85;

const MAX_ATTEMPTS: i64 = 16;
const MAX_DIFF_LINES: i64 = 10;
const MAX_EVENTS: i64 = 16;

const PARALLEL_MARK_SVG: const u8[:] = "<rect x=\"1.5\" y=\"2.5\" width=\"9\" height=\"2.4\" rx=\"1.2\" fill=\"currentColor\"></rect><rect x=\"1.5\" y=\"6.8\" width=\"12\" height=\"2.4\" rx=\"1.2\" fill=\"currentColor\" opacity=\"0.55\"></rect><rect x=\"1.5\" y=\"11.1\" width=\"6\" height=\"2.4\" rx=\"1.2\" fill=\"currentColor\" opacity=\"0.3\"></rect>";

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:parallel_attempts:slot0",  "demo:parallel_attempts:slot1",
    "demo:parallel_attempts:slot2",  "demo:parallel_attempts:slot3",
    "demo:parallel_attempts:slot4",  "demo:parallel_attempts:slot5",
    "demo:parallel_attempts:slot6",  "demo:parallel_attempts:slot7",
    "demo:parallel_attempts:slot8",  "demo:parallel_attempts:slot9",
    "demo:parallel_attempts:slot10", "demo:parallel_attempts:slot11",
    "demo:parallel_attempts:slot12", "demo:parallel_attempts:slot13",
    "demo:parallel_attempts:slot14", "demo:parallel_attempts:slot15",
];

// --- ElementId Helpers (matching pro_eid(&self.id, ...) in parallel_attempts.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn eid_pair(base: u64, prefix: const u8[:], key: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_child(base, prefix), key)
}

fn root_eid(id_str: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id_str.len > 0 { id_str } else { "parallel-attempts" })
}

fn load_demo_eid(base: u64) -> u64 { eid_key(base, "load-demo") }
fn done_cnt_eid(base: u64) -> u64 { eid_key(base, "done-cnt") }
fn tot_cost_eid(base: u64) -> u64 { eid_key(base, "tot-cost") }
fn replay_race_eid(base: u64) -> u64 { eid_key(base, "replay-race") }
fn radiogroup_eid(base: u64) -> u64 { eid_key(base, "radiogroup") }
fn row_eid(base: u64, att_id: const u8[:]) -> u64 { eid_pair(base, "row", att_id) }
fn row_op_eid(base: u64, att_id: const u8[:]) -> u64 { eid_pair(base, "pa-op", att_id) }
fn step_eid(base: u64, att_id: const u8[:]) -> u64 { eid_pair(base, "step", att_id) }
fn bar_eid(base: u64, att_id: const u8[:]) -> u64 { eid_pair(base, "bar", att_id) }
fn score_eid(base: u64, att_id: const u8[:]) -> u64 { eid_pair(base, "sc", att_id) }
fn pct_eid(base: u64, att_id: const u8[:]) -> u64 { eid_pair(base, "pct", att_id) }
fn pick_chk_eid(base: u64, att_id: const u8[:]) -> u64 { eid_pair(base, "pick-chk", att_id) }
fn pick_lbl_eid(base: u64, att_id: const u8[:]) -> u64 { eid_pair(base, "pick-lbl", att_id) }
fn active_patch_chk_eid(base: u64) -> u64 { eid_key(base, "active-patch-chk") }
fn diff_adds_eid(base: u64) -> u64 { eid_key(base, "diff-adds") }
fn diff_dels_eid(base: u64) -> u64 { eid_key(base, "diff-dels") }
fn diff_vtx_eid(base: u64) -> u64 { eid_key(base, "diff-vtx") }
fn diff_fold_phase_eid(base: u64) -> u64 { eid_key(base, "diff-fold-phase") }
fn diff_fold_eid(base: u64) -> u64 { eid_key(base, "diff-fold") }
fn diff_card_eid(base: u64) -> u64 { eid_key(base, "diff-card") }

// --- UTF-8 Safe Bounded Buffers, Strings, Formatting & Math Helpers ---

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

fn pa_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.055), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

fn format_usd_2(val: f64) -> u8[..24] {
    var cents: i64 = floor(val * 100.0 + 0.5) as i64;
    if cents < 0 { cents = 0; }
    let dollars = cents / 100;
    let rem = cents % 100;
    var out: u8[..24] = [];
    if rem < 10 {
        format(out, "$", dollars, ".0", rem);
    } else {
        format(out, "$", dollars, ".", rem);
    }
    out
}

fn format_took(ms: i64) -> u8[..24] {
    var out: u8[..24] = [];
    let clamped = max(0, ms);
    if clamped < 1000 {
        format(out, clamped, "ms");
        return out;
    }
    let secs = (clamped as f64) / 1000.0;
    if secs >= 60.0 {
        var mins: i64 = floor(secs / 60.0) as i64;
        var rem: i64 = floor((secs - mins * 60.0) + 0.5) as i64;
        if rem >= 60 {
            mins += 1;
            rem = 0;
        }
        if rem < 10 {
            format(out, mins, "m 0", rem, "s");
        } else {
            format(out, mins, "m ", rem, "s");
        }
        return out;
    }
    let whole_s: i64 = floor(secs + 0.5) as i64;
    format(out, whole_s, "s");
    out
}

fn race_duration_for(idx: i64) -> f32 {
    let slot = idx % 4;
    if slot == 0 { return 2.15; }
    if slot == 1 { return 1.75; }
    if slot == 2 { return 2.65; }
    1.45
}

// --- Public Data Types & Builders (1:1 Rust Parity) ---

// Execution status of one `ParallelAttempt`.
enum AttemptStatus {
    Running,
    Done,
    Failed,
}

// One candidate attempt in `ParallelAttempts` (1:1 Rust `ParallelAttempt`).
struct ParallelAttempt {
    id: u8[..48] = [],
    name: u8[..64] = [],
    approach: u8[..96] = [],
    has_approach_zh: bool = false,
    approach_zh: u8[..96] = [],
    has_icon: bool = false,
    icon: u8[..32] = [],
    status: AttemptStatus = AttemptStatus.Running,
    progress: f32 = 0.0,
    has_step: bool = false,
    step: u8[..64] = [],
    has_step_zh: bool = false,
    step_zh: u8[..64] = [],
    has_score: bool = false,
    score: i64 = 0,
    has_note: bool = false,
    note: u8[..128] = [],
    has_note_zh: bool = false,
    note_zh: u8[..128] = [],
    has_took_ms: bool = false,
    took_ms: i64 = 0,
    has_cost: bool = false,
    cost: f64 = 0.0,
    has_diff_file: bool = false,
    diff_file: u8[..96] = [],
    diff_lines: u8[..128][..10] = [],
}

fn attempt_new(id: const u8[:], name: const u8[:], approach: const u8[:]) -> ParallelAttempt {
    ParallelAttempt {
        id: buf48(id),
        name: buf64(name),
        approach: buf96(approach),
        status: AttemptStatus.Running,
        progress: 0.0,
        ..
    }
}

// Rust-style overloaded constructor `new(id, name, approach)` for `ParallelAttempt`.
fn new(id: const u8[:], name: const u8[:], approach: const u8[:]) -> ParallelAttempt {
    attempt_new(id, name, approach)
}

fn with_approach_zh(att: ParallelAttempt, approach_zh: const u8[:]) -> ParallelAttempt {
    var out = att;
    out.approach_zh = buf96(approach_zh);
    out.has_approach_zh = approach_zh.len > 0;
    out
}

fn with_icon(att: ParallelAttempt, icon: const u8[:]) -> ParallelAttempt {
    var out = att;
    out.icon = buf32(icon);
    out.has_icon = icon.len > 0;
    out
}

fn with_status(att: ParallelAttempt, status: AttemptStatus) -> ParallelAttempt {
    var out = att;
    out.status = status;
    if status == AttemptStatus.Done && out.progress <= 0.0 {
        out.progress = 1.0;
    }
    out
}

fn with_progress(att: ParallelAttempt, progress: f32) -> ParallelAttempt {
    var out = att;
    out.progress = kui_ui::clamp01(progress);
    out
}

fn with_step(att: ParallelAttempt, step: const u8[:]) -> ParallelAttempt {
    var out = att;
    out.step = buf64(step);
    out.has_step = step.len > 0;
    out
}

fn with_step_zh(att: ParallelAttempt, step_zh: const u8[:]) -> ParallelAttempt {
    var out = att;
    out.step_zh = buf64(step_zh);
    out.has_step_zh = step_zh.len > 0;
    out
}

fn with_score(att: ParallelAttempt, score: i64) -> ParallelAttempt {
    var out = att;
    out.has_score = true;
    out.score = max(0, min(100, score));
    out
}

fn with_note(att: ParallelAttempt, note: const u8[:]) -> ParallelAttempt {
    var out = att;
    out.note = buf128(note);
    out.has_note = note.len > 0;
    out
}

fn with_note_zh(att: ParallelAttempt, note_zh: const u8[:]) -> ParallelAttempt {
    var out = att;
    out.note_zh = buf128(note_zh);
    out.has_note_zh = note_zh.len > 0;
    out
}

fn with_took_ms(att: ParallelAttempt, took_ms: i64) -> ParallelAttempt {
    var out = att;
    out.has_took_ms = true;
    out.took_ms = max(0, took_ms);
    out
}

fn with_cost(att: ParallelAttempt, cost: f64) -> ParallelAttempt {
    var out = att;
    out.has_cost = true;
    out.cost = max(0.0, cost);
    out
}

fn with_diff_file(att: ParallelAttempt, file: const u8[:]) -> ParallelAttempt {
    var out = att;
    out.diff_file = buf96(file);
    out.has_diff_file = file.len > 0;
    out
}

fn with_diff_line(att: ParallelAttempt, line: const u8[:]) -> ParallelAttempt {
    var out = att;
    if out.diff_lines.len < MAX_DIFF_LINES {
        out.diff_lines.push(buf128(line));
    }
    out
}

fn copy_diff_lines_into(dst: u8[..128][..10]&, lines: const (const u8[:])[:]) {
    dst.resize(0);
    let lim = min(lines.len, MAX_DIFF_LINES);
    var idx: i64 = 0;
    while idx < lim {
        dst.push(buf128(lines[idx]));
        idx += 1;
    }
}

fn with_diff(att: ParallelAttempt, file: const u8[:], lines: const (const u8[:])[:]) -> ParallelAttempt {
    var out = att;
    out.diff_file = buf96(file);
    out.has_diff_file = file.len > 0;
    copy_diff_lines_into(out.diff_lines, lines);
    out
}

fn display_approach(att: const ParallelAttempt&, zh: bool) -> const u8[:] {
    if zh && att.has_approach_zh { return att.approach_zh; }
    att.approach
}

fn display_step(att: const ParallelAttempt&, zh: bool) -> const u8[:], bool {
    if !att.has_step { return "", false; }
    if zh && att.has_step_zh { return att.step_zh, true; }
    return att.step, true;
}

fn display_note(att: const ParallelAttempt&, zh: bool) -> const u8[:], bool {
    if !att.has_note { return "", false; }
    if zh && att.has_note_zh { return att.note_zh, true; }
    return att.note, true;
}

// --- Winner Selection & Lookup Helpers (`libtcc -O2` safe: dynamic slices + `while`) ---

fn find_best_attempt_idx(items: const ParallelAttempt[:]) -> i64 {
    var best_idx: i64 = -1;
    var best_score: i64 = -1;
    var idx: i64 = 0;
    while idx < items.len {
        if items[idx].status == AttemptStatus.Done {
            let sc: i64 = if items[idx].has_score { items[idx].score } else { 0 };
            if best_idx < 0 || sc > best_score {
                best_idx = idx;
                best_score = sc;
            }
        }
        idx += 1;
    }
    best_idx
}

// Find the highest-scoring `Done` attempt id (ties resolved by earlier order; ignores `Failed`/`Running`).
fn find_best_attempt_id(items: const ParallelAttempt[:]) -> u8[..48], bool {
    let idx = find_best_attempt_idx(items);
    if idx < 0 { return buf48(""), false; }
    return items[idx].id, true;
}

fn find_attempt_idx_by_id(items: const ParallelAttempt[:], target_id: const u8[:]) -> i64 {
    if target_id.len == 0 { return -1; }
    var idx: i64 = 0;
    while idx < items.len {
        if bytes_eq(items[idx].id, target_id) {
            return idx;
        }
        idx += 1;
    }
    -1
}

fn copy_attempts_into(dst: ParallelAttempt[..16]&, src: const ParallelAttempt[:]) {
    dst.resize(0);
    let lim = min(src.len, MAX_ATTEMPTS);
    var idx: i64 = 0;
    while idx < lim {
        dst.push(src[idx]);
        idx += 1;
    }
}

// --- Default Checkout Attempts (1:1 Rust `default_checkout_attempts`) ---

fn default_checkout_attempts() -> ParallelAttempt[..16] {
    var list: ParallelAttempt[..16] = [];

    let d0: (const u8[:])[6] = [
        "  let key = IdempotencyKey::from_order(order.id);",
        "- gateway.charge(&order).await?;",
        "+ retry_with_jitter(3, Duration::from_millis(80), || {",
        "+     gateway.charge_idempotent(&order, &key)",
        "+ }).await?;",
        "  assert_eq!(ledger.settled_count(order.id), 1);",
    ];
    list.push(
        attempt_new("att-claude", "Claude Opus 4.6", "Idempotency key + jittered webhook retry")
            .with_approach_zh("幂等键去重 + 带抖动 Webhook 重试")
            .with_icon("claude")
            .with_status(AttemptStatus.Done)
            .with_progress(1.0)
            .with_score(96)
            .with_took_ms(21000)
            .with_cost(0.26)
            .with_note("20/20 stress runs green · zero duplicate charges")
            .with_note_zh("20/20 压测全绿 · 零重复扣款")
            .with_diff("tests/checkout_webhook.rs", d0),
    );

    let d1: (const u8[:])[5] = [
        "- tokio::time::sleep(Duration::from_millis(250)).await;",
        "+ tokio::time::pause();",
        "+ tokio::time::advance(Duration::from_secs(2)).await;",
        "+ mock_stripe.flush_pending_webhooks().await;",
        "  assert!(checkout.is_confirmed());",
    ];
    list.push(
        attempt_new("att-openai", "GPT-5", "Deterministic mock clock for Stripe webhook")
            .with_approach_zh("注入确定性虚拟时钟模拟回调")
            .with_icon("openai")
            .with_status(AttemptStatus.Done)
            .with_progress(1.0)
            .with_score(89)
            .with_took_ms(17000)
            .with_cost(0.19)
            .with_note("20/20 unit runs green · skips live socket path")
            .with_note_zh("20/20 单测通过 · 绕过真实套接字路径")
            .with_diff("tests/checkout_webhook.rs", d1),
    );

    let d2: (const u8[:])[3] = [
        "  checkout.submit_payment(&card).await?;",
        "+ outbox.wait_until_drained(Duration::from_secs(3)).await?;",
        "  assert_eq!(checkout.status(), OrderStatus::Paid);",
    ];
    list.push(
        attempt_new("att-gemini", "Gemini 2.5 Pro", "Wait for outbox barrier before assertion")
            .with_approach_zh("断言前等待发件箱排空屏障")
            .with_icon("gemini")
            .with_status(AttemptStatus.Done)
            .with_progress(1.0)
            .with_score(84)
            .with_took_ms(24000)
            .with_cost(0.16)
            .with_note("19/20 runs green · +40ms tail latency in CI")
            .with_note_zh("19/20 通过 · CI 尾延迟增加 40ms")
            .with_diff("tests/checkout_webhook.rs", d2),
    );

    let d3: (const u8[:])[3] = [
        "- let mut tx = pool.begin().await?;",
        "+ let _guard = CHECKOUT_MUTEX.lock().await;",
        "+ let mut tx = pool.begin().await?; // blocks re-entrant ack",
    ];
    list.push(
        attempt_new("att-deepseek", "DeepSeek R1", "Serialize checkout handler behind process mutex")
            .with_approach_zh("使用进程级互斥锁串行化结账回调")
            .with_icon("deepseek")
            .with_status(AttemptStatus.Failed)
            .with_progress(0.62)
            .with_took_ms(14000)
            .with_cost(0.09)
            .with_note("Deadlocked under concurrent webhook burst (test 13/20)")
            .with_note_zh("并发回调峰值下触发死锁（第 13/20 轮超时）")
            .with_diff("src/checkout/handler.rs", d3),
    );

    list
}

// --- Typed Events (1:1 Rust `ParallelAttemptsEvent`) ---

enum ParallelAttemptsEvent {
    Pick { attempt: ParallelAttempt },
    Inspect { attempt: ParallelAttempt },
    RaceRestarted,
}

// --- Main Stateful Component (`ParallelAttempts`) ---

struct ParallelAttempts {
    id_str: u8[..48] = [],
    has_title: bool = false,
    title: u8[..64] = [],
    has_title_zh: bool = false,
    title_zh: u8[..64] = [],
    task: u8[..128] = [],
    task_zh: u8[..128] = [],
    attempts: ParallelAttempt[..16] = [],
    final_targets: ParallelAttempt[..16] = [],
    has_picked_override: bool = false,
    picked_override: u8[..48] = [],
    has_inspected_id: bool = false,
    inspected_id: u8[..48] = [],
    has_last_diff_attempt: bool = false,
    last_diff_attempt: ParallelAttempt = ParallelAttempt {},
    has_hovered_id: bool = false,
    hovered_id: u8[..48] = [],
    focused_idx: i64 = -1,
    race_active: bool = false,
    race_started_secs: f64 = 0.0,
    started_at_secs: f64 = -1.0,
    measured_width: f32 = PANEL_MAX_W,
    last_viewport_w: f32 = 0.0,
    loading: bool = false,
    empty: bool = false,
    event_queue: ParallelAttemptsEvent[..16] = [],
}

fn new(id_str: const u8[:] = "parallel-attempts") -> ParallelAttempts {
    let defaults = default_checkout_attempts();
    var final_copy: ParallelAttempt[..16] = [];
    copy_attempts_into(final_copy, defaults);
    ParallelAttempts {
        id_str: buf48(if id_str.len > 0 { id_str } else { "parallel-attempts" }),
        task: buf128("Fix the flaky checkout test"),
        task_zh: buf128("修复结账页偶发失败测试"),
        attempts: defaults,
        final_targets: final_copy,
        started_at_secs: kui_ui::now_secs(),
        measured_width: PANEL_MAX_W,
        ..
    }
}

fn push_event(pa: ParallelAttempts&, ev: ParallelAttemptsEvent) {
    if pa.event_queue.len >= MAX_EVENTS {
        var idx: i64 = 0;
        while idx + 1 < pa.event_queue.len {
            pa.event_queue[idx] = pa.event_queue[idx + 1];
            idx += 1;
        }
        pa.event_queue.resize(MAX_EVENTS - 1);
    }
    pa.event_queue.push(ev);
}

fn with_title(pa: ParallelAttempts, title: const u8[:]) -> ParallelAttempts {
    var out = pa;
    out.title = buf64(title);
    out.has_title = title.len > 0;
    out
}

fn with_title_zh(pa: ParallelAttempts, title_zh: const u8[:]) -> ParallelAttempts {
    var out = pa;
    out.title_zh = buf64(title_zh);
    out.has_title_zh = title_zh.len > 0;
    out
}

fn with_task(pa: ParallelAttempts, task: const u8[:]) -> ParallelAttempts {
    var out = pa;
    out.task = buf128(task);
    out
}

fn with_task_zh(pa: ParallelAttempts, task_zh: const u8[:]) -> ParallelAttempts {
    var out = pa;
    out.task_zh = buf128(task_zh);
    out
}

fn with_attempts(pa: ParallelAttempts, items: const ParallelAttempt[:]) -> ParallelAttempts {
    var out = pa;
    copy_attempts_into(out.final_targets, items);
    copy_attempts_into(out.attempts, items);
    out.race_active = false;
    if out.has_inspected_id && find_attempt_idx_by_id(out.attempts, out.inspected_id) < 0 {
        out.has_inspected_id = false;
        out.inspected_id.resize(0);
    }
    if out.has_hovered_id && find_attempt_idx_by_id(out.attempts, out.hovered_id) < 0 {
        out.has_hovered_id = false;
        out.hovered_id.resize(0);
    }
    if out.focused_idx >= out.attempts.len {
        out.focused_idx = -1;
    }
    out
}

fn with_picked(pa: ParallelAttempts, picked: const u8[:]) -> ParallelAttempts {
    var out = pa;
    if picked.len > 0 {
        out.has_picked_override = true;
        out.picked_override = buf48(picked);
    } else {
        out.has_picked_override = false;
        out.picked_override.resize(0);
    }
    out
}

fn with_live_race(pa: ParallelAttempts, active: bool) -> ParallelAttempts {
    var out = pa;
    out.race_active = active;
    out.race_started_secs = if active { kui_ui::now_secs() } else { 0.0 };
    out
}

fn with_loading(pa: ParallelAttempts, loading: bool) -> ParallelAttempts {
    var out = pa;
    out.loading = loading;
    out
}

fn with_empty(pa: ParallelAttempts, empty: bool) -> ParallelAttempts {
    var out = pa;
    out.empty = empty;
    out
}

// --- Getters & Mutators (1:1 Rust Parity) ---

fn attempts(pa: const ParallelAttempts&) -> const ParallelAttempt[:] {
    pa.attempts
}

fn set_attempts(pa: ParallelAttempts&, items: const ParallelAttempt[:]) {
    copy_attempts_into(pa.final_targets, items);
    copy_attempts_into(pa.attempts, items);
    pa.race_active = false;
    if pa.has_inspected_id && find_attempt_idx_by_id(pa.attempts, pa.inspected_id) < 0 {
        pa.has_inspected_id = false;
        pa.inspected_id.resize(0);
    }
    if pa.has_hovered_id && find_attempt_idx_by_id(pa.attempts, pa.hovered_id) < 0 {
        pa.has_hovered_id = false;
        pa.hovered_id.resize(0);
    }
    if pa.focused_idx >= pa.attempts.len {
        pa.focused_idx = -1;
    }
}

fn best_attempt_id(pa: const ParallelAttempts&) -> u8[..48], bool {
    find_best_attempt_id(pa.attempts)
}

fn effective_picked_idx(pa: const ParallelAttempts&) -> i64 {
    if pa.has_picked_override {
        let ov_idx = find_attempt_idx_by_id(pa.attempts, pa.picked_override);
        if ov_idx >= 0 && pa.attempts[ov_idx].status == AttemptStatus.Done {
            return ov_idx;
        }
    }
    find_best_attempt_idx(pa.attempts)
}

fn effective_picked_id(pa: const ParallelAttempts&) -> u8[..48], bool {
    let idx = effective_picked_idx(pa);
    if idx < 0 { return buf48(""), false; }
    return pa.attempts[idx].id, true;
}

fn picked_attempt(pa: const ParallelAttempts&) -> ParallelAttempt, bool {
    let idx = effective_picked_idx(pa);
    if idx < 0 { return ParallelAttempt {}, false; }
    return pa.attempts[idx], true;
}

fn inspected_idx(pa: const ParallelAttempts&) -> i64 {
    if pa.has_inspected_id {
        let idx = find_attempt_idx_by_id(pa.attempts, pa.inspected_id);
        if idx >= 0 { return idx; }
    }
    let pk = effective_picked_idx(pa);
    if pk >= 0 { return pk; }
    if pa.attempts.len > 0 { return 0; }
    -1
}

fn inspected_attempt(pa: const ParallelAttempts&) -> ParallelAttempt, bool {
    let idx = inspected_idx(pa);
    if idx < 0 { return ParallelAttempt {}, false; }
    return pa.attempts[idx], true;
}

// Switch chosen winner to `id` (must be `Done`), focus its diff, and emit `Inspect` (+ `Pick` if `Done`).
fn pick_attempt(pa: ParallelAttempts&, target_id: const u8[:]) -> bool {
    let idx = find_attempt_idx_by_id(pa.attempts, target_id);
    if idx < 0 { return false; }
    let found = pa.attempts[idx];
    pa.has_inspected_id = true;
    pa.inspected_id = found.id;
    push_event(pa, ParallelAttemptsEvent.Inspect { attempt: found });
    if found.status == AttemptStatus.Done {
        pa.has_picked_override = true;
        pa.picked_override = found.id;
        push_event(pa, ParallelAttemptsEvent.Pick { attempt: found });
        return true;
    }
    false
}

// Replay the parallel race from 0% across all configured attempts.
fn start_race(pa: ParallelAttempts&) {
    if pa.final_targets.len == 0 { return; }
    pa.has_picked_override = false;
    pa.picked_override.resize(0);
    pa.race_active = true;
    pa.race_started_secs = kui_ui::now_secs();
    push_event(pa, ParallelAttemptsEvent.RaceRestarted);
}

fn events(pa: const ParallelAttempts&) -> const ParallelAttemptsEvent[:] {
    pa.event_queue
}

fn drain_events(pa: ParallelAttempts&) -> ParallelAttemptsEvent[..16] {
    var out: ParallelAttemptsEvent[..16] = [];
    var idx: i64 = 0;
    while idx < pa.event_queue.len {
        out.push(pa.event_queue[idx]);
        idx += 1;
    }
    pa.event_queue.resize(0);
    out
}

// --- Live Race Progression (`libtcc -O2` safe: dynamic slice helper + `while`) ---

fn step_race_slots(
    slots: ParallelAttempt[..16]&,
    targets: const ParallelAttempt[:],
    elapsed: f32,
) {
    if slots.len != targets.len {
        copy_attempts_into(slots, targets);
    }
    var idx: i64 = 0;
    while idx < targets.len {
        let target = targets[idx];
        let dur = race_duration_for(idx);
        if elapsed >= dur {
            slots[idx] = target;
        } else {
            let frac = kui_ui::clampf(elapsed / dur, 0.04, 0.98);
            let end_p: f32 = if target.status == AttemptStatus.Failed {
                max(target.progress, 0.45)
            } else {
                1.0
            };
            var cur = target;
            cur.status = AttemptStatus.Running;
            cur.progress = kui_ui::clampf(frac * end_p, 0.05, 0.96);
            cur.has_score = false;
            cur.score = 0;
            let raw_step: i64 = ceil((frac * 20.0) as f64) as i64;
            let step_n = max(1, min(19, raw_step));
            var st_en: u8[..64] = [];
            format(st_en, "Running tests ", step_n, "/20");
            cur.step = st_en;
            cur.has_step = true;
            var st_zh: u8[..64] = [];
            format(st_zh, "正在运行测试 ", step_n, "/20");
            cur.step_zh = st_zh;
            cur.has_step_zh = true;
            if target.has_cost {
                cur.cost = max(0.02, target.cost * frac);
                cur.has_cost = true;
            }
            slots[idx] = cur;
        }
        idx += 1;
    }
}

fn advance_live_race(pa: ParallelAttempts&, ui: kui_ui::Ui&, reduced: bool, now: f64) {
    if !pa.race_active { return; }
    if now < pa.race_started_secs {
        pa.race_started_secs = now;
    }
    let elapsed: f32 = max(0.0, (now - pa.race_started_secs) as f32);
    if reduced || elapsed >= RACE_TOTAL_SECS {
        copy_attempts_into(pa.attempts, pa.final_targets);
        pa.race_active = false;
        return;
    }
    ui.request_animation_frame();
    step_race_slots(pa.attempts, pa.final_targets, elapsed);
}

// --- Aggregate & Interaction Scan Helpers (`libtcc -O2` safe: dynamic slices + `while`) ---

struct AttemptsStats {
    any_running: bool = false,
    done_count: i64 = 0,
    total_cost: f64 = 0.0,
}

fn compute_stats(items: const ParallelAttempt[:]) -> AttemptsStats {
    var st = AttemptsStats {};
    var idx: i64 = 0;
    while idx < items.len {
        let att = items[idx];
        if att.status == AttemptStatus.Running {
            st.any_running = true;
        } else {
            st.done_count += 1;
        }
        if att.has_cost {
            st.total_cost += att.cost;
        }
        idx += 1;
    }
    st
}

fn find_clicked_row_idx(items: const ParallelAttempt[:], ui: const kui_ui::Ui&, base: u64) -> i64 {
    var idx: i64 = 0;
    while idx < items.len {
        if ui.was_clicked(row_eid(base, items[idx].id)) {
            return idx;
        }
        idx += 1;
    }
    -1
}

fn find_focused_row_idx(items: const ParallelAttempt[:], ui: const kui_ui::Ui&, base: u64) -> i64 {
    var idx: i64 = 0;
    while idx < items.len {
        if ui.is_focused(row_eid(base, items[idx].id)) {
            return idx;
        }
        idx += 1;
    }
    -1
}

fn find_hovered_row_idx(items: const ParallelAttempt[:], ui: const kui_ui::Ui&, base: u64) -> i64 {
    var idx: i64 = 0;
    while idx < items.len {
        if ui.is_hovered(row_eid(base, items[idx].id)) {
            return idx;
        }
        idx += 1;
    }
    -1
}

fn count_diff_changes(lines: const u8[..128][:]) -> i64, i64 {
    var adds: i64 = 0;
    var dels: i64 = 0;
    var idx: i64 = 0;
    while idx < lines.len {
        if lines[idx].len > 0 {
            if lines[idx][0] == '+' { adds += 1; }
            else if lines[idx][0] == '-' { dels += 1; }
        }
        idx += 1;
    }
    return adds, dels;
}

// --- Shared Visual, Rolling-Number & Tactile Sub-Builders ---

fn rolling_int_el(
    ui: kui_ui::Ui&,
    eid: u64,
    value: i64,
    size_px: f32,
    weight: kui_ui::FontWeight,
    color: kgpui::Hsla,
) -> kui_ui::El {
    let shown, dy = kui::pro_rolling_value(ui, eid, value);
    let whole: i64 = floor(max(0.0, shown) + 0.5) as i64;
    var buf: u8[..24] = [];
    format(buf, whole);
    kui_ui::text_el(ui, buf)
        .relative()
        .top(dy)
        .text_size(size_px)
        .font_weight(weight)
        .text_color(color)
        .whitespace_nowrap()
}

fn rolling_signed_int_el(
    ui: kui_ui::Ui&,
    eid: u64,
    value: i64,
    prefix: const u8[:],
    size_px: f32,
    weight: kui_ui::FontWeight,
    color: kgpui::Hsla,
) -> kui_ui::El {
    let shown, dy = kui::pro_rolling_value(ui, eid, value);
    let whole: i64 = floor(max(0.0, shown) + 0.5) as i64;
    var buf: u8[..24] = [];
    format(buf, prefix, whole);
    kui_ui::text_el(ui, buf)
        .relative()
        .top(dy)
        .text_size(size_px)
        .font_weight(weight)
        .text_color(color)
        .whitespace_nowrap()
}

fn rolling_pct_el(
    ui: kui_ui::Ui&,
    eid: u64,
    value_pct: f64,
    size_px: f32,
    weight: kui_ui::FontWeight,
    color: kgpui::Hsla,
) -> kui_ui::El {
    let shown, dy = kui::pro_rolling_value(ui, eid, value_pct);
    let whole: i64 = floor(max(0.0, shown) + 0.5) as i64;
    var buf: u8[..24] = [];
    format(buf, whole, "%");
    kui_ui::text_el(ui, buf)
        .relative()
        .top(dy)
        .text_size(size_px)
        .font_weight(weight)
        .text_color(color)
        .whitespace_nowrap()
}

fn rolling_usd2_el(
    ui: kui_ui::Ui&,
    eid: u64,
    value: f64,
    size_px: f32,
    weight: kui_ui::FontWeight,
    color: kgpui::Hsla,
) -> kui_ui::El {
    let shown, dy = kui::pro_rolling_value(ui, eid, value);
    let buf = format_usd_2(shown);
    kui_ui::text_el(ui, buf)
        .relative()
        .top(dy)
        .text_size(size_px)
        .font_weight(weight)
        .text_color(color)
        .whitespace_nowrap()
}

fn pa_pro_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    label: const u8[:],
    has_icon: bool,
    icon: kui::ProIcon,
    style_kind: kui::ProBtnStyle,
    compact: bool,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let h_px: f32 = if compact { 26.0 } else { 32.0 };
    let pad_x: f32 = if compact { 8.0 } else { 12.0 };
    let fs: f32 = if compact { 12.0 } else { 13.0 };
    let isz: f32 = if compact { 12.5 } else { 14.0 };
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
    let fg_c = match style_kind {
        Primary => p.on_primary,
        Danger => p.red_ink,
        Ghost => p.text,
        _ => p.ink,
    };
    let icon_c = match style_kind {
        Ghost => p.muted,
        _ => fg_c,
    };
    let rest_bdr = match style_kind {
        Primary => kgpui::transparent_black(),
        Ghost => kgpui::transparent_black(),
        Danger => p.red.opacity(0.28),
        _ => p.line_strong,
    };
    let hover_bdr = match style_kind {
        Primary => kgpui::transparent_black(),
        Ghost => kgpui::transparent_black(),
        Danger => p.red.opacity(0.45),
        _ => p.line_strong,
    };

    let hov = kui::pro_snappy(ui, eid_key(eid, "hov"), ui.is_hovered(eid));
    let down = kui::pro_snappy(ui, eid_key(eid, "prs"), ui.control_pressed(eid));
    let face_bg = kui::pro_mix_color(rest_bg, hover_bg, hov);
    let face_bdr = kui::pro_mix_color(rest_bdr, hover_bdr, hov);
    let ix: f32 = if rm { 0.0 } else { min(1.5, 1.0 * down) };
    let iy: f32 = if rm { 0.0 } else { min(1.1, 0.7 * down) };

    var inner = kui_ui::div(ui)
        .relative()
        .top(if rm { 0.0 } else { 0.5 * down })
        .h(h_px)
        .px_pad(pad_x)
        .flex_none()
        .flex_row()
        .items_center()
        .justify_center()
        .gap(5.0);
    if has_icon {
        inner = inner.child(kui::pro_icon(ui, icon, isz, icon_c));
    }
    inner = inner.child(
        kui_ui::text_el(ui, label)
            .text_size(fs)
            .font_medium()
            .text_color(fg_c)
            .whitespace_nowrap(),
    );

    var wrap = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(label)
        .tab_index(0)
        .relative()
        .flex_none()
        .rounded(7.0)
        .cursor_pointer()
        .focus_ring(p.focus);

    if face_bg.a > 0.001 || face_bdr.a > 0.001 {
        var face = kui_ui::div(ui)
            .absolute()
            .top(iy)
            .left(ix)
            .right(ix)
            .bottom(iy)
            .rounded(max(2.0, 7.0 - iy * 0.4))
            .bg(face_bg);
        if face_bdr.a > 0.001 {
            face = face.border_1().border_color(face_bdr);
        }
        wrap = wrap.child(face);
    }

    wrap.child(inner)
}

fn pa_tactile_radio(
    ui: kui_ui::Ui&,
    eid: u64,
    aria: const u8[:],
    tab_idx: i32,
    is_checked: bool,
    is_selected: bool,
    row_op: f32,
    rest_bg: kgpui::Hsla,
    hover_bg: kgpui::Hsla,
    rest_border: kgpui::Hsla,
    hover_border: kgpui::Hsla,
    rm: bool,
    p: kui::ProPalette,
    content: kui_ui::El,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "hov"), ui.is_hovered(eid));
    let down = kui::pro_snappy(ui, eid_key(eid, "prs"), ui.control_pressed(eid));
    let face_bg = kui::pro_mix_color(rest_bg, hover_bg, hov);
    let face_bdr = kui::pro_mix_color(rest_border, hover_border, hov);
    let ix: f32 = if rm { 0.0 } else { min(1.8, 1.2 * down) };
    let iy: f32 = if rm { 0.0 } else { min(1.3, 0.8 * down) };
    let face_rad = max(2.0, 10.0 - iy * 0.4);

    let face = kui_ui::div(ui)
        .absolute()
        .top(iy)
        .left(ix)
        .right(ix)
        .bottom(iy)
        .rounded(face_rad)
        .bg(face_bg)
        .border_1()
        .border_color(face_bdr);

    kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.RadioButton)
        .aria_label(aria)
        .tab_index(tab_idx)
        .checked(is_checked)
        .selected(is_selected)
        .relative()
        .w_full()
        .rounded(10.0)
        .shadow(pa_card_shadow(p.dark))
        .opacity(row_op)
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(face)
        .child(
            kui_ui::div(ui)
                .relative()
                .w_full()
                .top(if rm { 0.0 } else { 0.5 * down })
                .child(content),
        )
}

fn render_progress_bar(
    ui: kui_ui::Ui&,
    bar_w: f32,
    smooth_prog: f32,
    track_c: kgpui::Hsla,
    fill_c: kgpui::Hsla,
    is_running: bool,
    sweep_phase: f32,
    dark: bool,
    rm: bool,
) -> kui_ui::El {
    let w_px = max(48.0, bar_w);
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    pb.add_rounded_rect(0.0, 0.0, w_px, BAR_H, 3.0, 3.0);
    pb.fill_into(dl, track_c);

    let clamped = kui_ui::clamp01(smooth_prog);
    let fill_w = w_px * clamped;
    if fill_w > 1.0 {
        pb.reset();
        pb.add_rounded_rect(0.0, 0.0, fill_w, BAR_H, 3.0, 3.0);
        pb.fill_into(dl, fill_c);

        if is_running && !rm && fill_w > 6.0 {
            let band = min(38.0, fill_w * 0.65);
            let bx = -band + sweep_phase * (fill_w + band);
            let cl_l = max(0.0, bx);
            let cl_r = min(fill_w, bx + band);
            if cl_r > cl_l + 1.0 {
                let sheen_c = kgpui::hsla(0.0, 0.0, 1.0, if dark { 0.25 } else { 0.55 });
                pb.reset();
                pb.add_rounded_rect(cl_l, 0.0, cl_r - cl_l, BAR_H, 3.0, 3.0);
                pb.fill_into(dl, sheen_c);
            }
        }
    }
    kui_ui::canvas_el(ui, w_px, BAR_H, dl.vertices).flex_none()
}

// --- Row List & Diff Inspector Builders (`libtcc -O2` safe: dynamic slices + `while`) ---

fn build_single_row(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    idx: i64,
    att: const ParallelAttempt&,
    is_best: bool,
    is_picked: bool,
    is_inspected: bool,
    is_hovered: bool,
    has_any_picked: bool,
    tab_idx: i32,
    bar_w: f32,
    right_w: f32,
    stacked_bar: bool,
    elapsed_s: f32,
    panel_bg: kgpui::Hsla,
    panel_border: kgpui::Hsla,
    track_c: kgpui::Hsla,
    running_ink: kgpui::Hsla,
    zh: bool,
    rm: bool,
) -> kui_ui::El {
    let quiet = has_any_picked && !is_picked && !is_inspected && !is_hovered;
    let row_op = kui::pro_spring_f32(ui, row_op_eid(base, att.id), if quiet { 0.62 } else { 1.0 }, 0.22);

    let row_bg = if is_picked {
        kui::pro_mix_color(panel_bg, p.green, if p.dark { 0.075 } else { 0.045 })
    } else {
        panel_bg
    };
    let row_hover_bg = kui::pro_mix_color(row_bg, p.hover, 0.85);
    let row_border = if is_picked {
        p.green.opacity(if p.dark { 0.45 } else { 0.36 })
    } else if is_inspected {
        p.blue.opacity(0.45)
    } else {
        panel_border
    };
    let row_hover_border = if is_picked {
        p.green.opacity(0.65)
    } else {
        p.line_strong
    };

    let bar_fill = match att.status {
        Running => p.blue.opacity(if p.dark { 0.52 } else { 0.38 }),
        Done => if is_best {
            p.green.opacity(if p.dark { 0.58 } else { 0.46 })
        } else {
            p.green.opacity(if p.dark { 0.36 } else { 0.30 })
        },
        Failed => p.red.opacity(if p.dark { 0.45 } else { 0.38 }),
    };

    let is_running = att.status == AttemptStatus.Running;
    let prog = kui_ui::clamp01(att.progress);

    let sub_line = match att.status {
        Running => {
            let st_txt, has_st = display_step(att, zh);
            let label_txt: const u8[:] = if has_st { st_txt } else { kui::tr(ui, "Running…", "运行中…") };
            kui::pro_shimmer_text(ui, step_eid(base, att.id), label_txt, running_ink, p.strong, 11.5, 16.0)
        },
        Done => {
            let nt_txt, has_nt = display_note(att, zh);
            let label_txt: const u8[:] = if has_nt { nt_txt } else { kui::tr(ui, "Completed cleanly", "顺利通过") };
            kui_ui::text_el(ui, label_txt)
                .text_size(11.5)
                .line_height(16.0)
                .text_color(p.text)
                .truncate()
        },
        Failed => {
            let er_txt, has_er = display_note(att, zh);
            let label_txt: const u8[:] = if has_er { er_txt } else { kui::tr(ui, "Attempt failed", "尝试失败") };
            kui_ui::text_el(ui, label_txt)
                .text_size(11.5)
                .line_height(16.0)
                .text_color(p.red_ink)
                .truncate()
        },
    };

    let smooth_prog = kui_ui::clamp01(kui::pro_spring_f32(ui, bar_eid(base, att.id), prog, 0.34));
    let sweep_phase = frac_f32((elapsed_s + idx * 0.23) / 1.35);
    let bar_el = render_progress_bar(
        ui,
        bar_w,
        smooth_prog,
        track_c,
        bar_fill,
        is_running,
        sweep_phase,
        p.dark,
        rm,
    );

    let score_line = match att.status {
        Done => {
            let sc_val: i64 = if att.has_score { att.score } else { 0 };
            var sc_row = kui_ui::div(ui)
                .flex_row()
                .items_center()
                .justify_end()
                .gap(5.0);
            if is_best {
                sc_row = sc_row.child(
                    kui_ui::div(ui)
                        .h(17.0)
                        .px_pad(6.0)
                        .rounded(5.0)
                        .bg(p.green_soft)
                        .border_1()
                        .border_color(p.green.opacity(0.28))
                        .flex_none()
                        .flex_row()
                        .items_center()
                        .child(
                            kui_ui::text_el(ui, kui::tr(ui, "Best", "最佳"))
                                .text_size(10.5)
                                .font_semibold()
                                .text_color(p.green_ink)
                                .whitespace_nowrap(),
                        ),
                );
            }
            sc_row.child(rolling_int_el(ui, score_eid(base, att.id), sc_val, 12.5, kui_ui::FontWeight.SemiBold, p.ink))
        },
        Running => rolling_pct_el(
            ui,
            pct_eid(base, att.id),
            (prog as f64) * 100.0,
            12.5,
            kui_ui::FontWeight.Regular,
            p.muted,
        ),
        Failed => kui_ui::text_el(ui, kui::tr(ui, "Failed", "失败"))
            .text_size(12.0)
            .font_medium()
            .text_color(p.red_ink)
            .whitespace_nowrap(),
    };

    var meta_buf: u8[..40] = [];
    if att.has_took_ms && !is_running {
        meta_buf.append(format_took(att.took_ms));
    }
    if att.has_cost {
        if meta_buf.len > 0 { meta_buf.append(" · "); }
        meta_buf.append(format_usd_2(att.cost));
    }

    let bottom_right = if is_picked {
        kui_ui::div(ui)
            .flex_row()
            .items_center()
            .justify_end()
            .gap(4.0)
            .child(kui::pro_check_draw(ui, pick_chk_eid(base, att.id), true, 12.0, false, p.green))
            .child(kui::pro_swap_label(
                ui,
                pick_lbl_eid(base, att.id),
                kui::tr(ui, "Using", "已采用"),
                11.5,
                p.green_ink,
                true,
            ))
    } else if is_hovered && att.status == AttemptStatus.Done {
        kui_ui::div(ui)
            .px_pad(6.0)
            .h(18.0)
            .rounded(5.0)
            .bg(p.chip)
            .flex_none()
            .flex_row()
            .items_center()
            .child(
                kui_ui::text_el(ui, kui::tr(ui, "Use this one", "选用此方案"))
                    .text_size(11.0)
                    .font_medium()
                    .text_color(p.ink)
                    .whitespace_nowrap(),
            )
    } else {
        kui_ui::div(ui)
            .flex_row()
            .items_center()
            .justify_end()
            .child(
                kui_ui::text_el(ui, meta_buf)
                    .text_size(11.5)
                    .text_color(p.muted)
                    .whitespace_nowrap(),
            )
    };

    let seed: const u8[:] = if att.has_icon { att.icon } else { att.name };
    let tile = kui::agent_avatar(ui, seed, 26.0, p.blue, is_running);

    let approach_txt = display_approach(att, zh);
    var aria_buf: u8[..168] = [];
    format(aria_buf, att.name, " — ", approach_txt);

    let info_col = kui_ui::div(ui)
        .flex_1()
        .min_w_0()
        .flex_col()
        .gap(1.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .min_w_0()
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(
                    kui_ui::text_el(ui, att.name)
                        .flex_none()
                        .whitespace_nowrap()
                        .text_size(12.5)
                        .font_medium()
                        .text_color(p.ink),
                )
                .child(
                    kui_ui::text_el(ui, "·")
                        .flex_none()
                        .text_size(12.0)
                        .text_color(p.faint),
                )
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .overflow_hidden()
                        .child(
                            kui_ui::text_el(ui, approach_txt)
                                .text_size(12.5)
                                .text_color(p.muted)
                                .truncate(),
                        ),
                ),
        )
        .child(
            kui_ui::div(ui)
                .w_full()
                .min_w_0()
                .overflow_hidden()
                .child(sub_line),
        );

    let right_col = kui_ui::div(ui)
        .w(right_w)
        .flex_none()
        .flex_col()
        .items_end()
        .gap(1.0)
        .child(score_line)
        .child(bottom_right);

    let row_inner = if stacked_bar {
        kui_ui::div(ui)
            .w_full()
            .min_h(ROW_H)
            .pl(11.0)
            .pr(14.0)
            .py_pad(7.0)
            .flex_col()
            .gap(6.0)
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .min_w_0()
                    .flex_row()
                    .items_center()
                    .gap(10.0)
                    .child(tile)
                    .child(info_col)
                    .child(right_col),
            )
            .child(bar_el)
    } else {
        kui_ui::div(ui)
            .w_full()
            .min_h(ROW_H)
            .pl(11.0)
            .pr(14.0)
            .py_pad(7.0)
            .flex_row()
            .items_center()
            .gap(12.0)
            .child(tile)
            .child(info_col)
            .child(bar_el)
            .child(right_col)
    };

    pa_tactile_radio(
        ui,
        row_eid(base, att.id),
        aria_buf,
        tab_idx,
        is_picked,
        is_picked || is_inspected,
        row_op,
        row_bg,
        row_hover_bg,
        row_border,
        row_hover_border,
        rm,
        p,
        row_inner,
    )
}

fn build_rows_column(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    heading: const u8[:],
    items: const ParallelAttempt[:],
    best_idx: i64,
    picked_idx: i64,
    inspected_i: i64,
    hovered_idx: i64,
    roving_idx: i64,
    bar_w: f32,
    right_w: f32,
    stacked_bar: bool,
    elapsed_s: f32,
    panel_bg: kgpui::Hsla,
    panel_border: kgpui::Hsla,
    track_c: kgpui::Hsla,
    running_ink: kgpui::Hsla,
    zh: bool,
    rm: bool,
) -> kui_ui::El {
    var col = kui_ui::div(ui)
        .id_u64(radiogroup_eid(base))
        .role(kgpui::Role.Group)
        .aria_label(heading)
        .w_full()
        .flex_col()
        .gap(6.0);

    let has_any_picked = picked_idx >= 0;
    var idx: i64 = 0;
    while idx < items.len {
        let tab_i: i32 = if idx == roving_idx { 0 } else { -1 };
        let row_el = build_single_row(
            ui,
            p,
            base,
            idx,
            items[idx],
            idx == best_idx,
            idx == picked_idx,
            idx == inspected_i,
            idx == hovered_idx,
            has_any_picked,
            tab_i,
            bar_w,
            right_w,
            stacked_bar,
            elapsed_s,
            panel_bg,
            panel_border,
            track_c,
            running_ink,
            zh,
            rm,
        );
        col = col.child(row_el);
        idx += 1;
    }
    col
}

fn build_diff_code_col(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    lines: const u8[..128][:],
) -> kui_ui::El {
    var code_col = kui_ui::div(ui)
        .w_full()
        .px_pad(10.0)
        .py_pad(5.0)
        .flex_col()
        .gap(1.0);
    let lim = min(lines.len, 4);
    var idx: i64 = 0;
    while idx < lim {
        let ln = lines[idx];
        let is_add = ln.len > 0 && ln[0] == '+';
        let is_del = ln.len > 0 && ln[0] == '-';
        let line_bg = if is_add {
            p.green_soft.opacity(0.65)
        } else if is_del {
            p.red_soft.opacity(0.65)
        } else {
            kgpui::transparent_black()
        };
        let line_fg = if is_add {
            p.green_ink
        } else if is_del {
            p.red_ink
        } else {
            p.text
        };
        code_col = code_col.child(
            kui_ui::div(ui)
                .w_full()
                .px_pad(6.0)
                .py_pad(0.5)
                .rounded(3.5)
                .bg(line_bg)
                .overflow_hidden()
                .child(
                    kui_ui::text_el(ui, ln)
                        .font_mono()
                        .text_size(11.0)
                        .line_height(15.0)
                        .text_color(line_fg)
                        .truncate(),
                ),
        );
        idx += 1;
    }
    code_col
}

fn build_diff_inspector(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    att: const ParallelAttempt&,
    is_winner: bool,
    has_diff_open: bool,
    fold_amt: f32,
    panel_bg: kgpui::Hsla,
    panel_border: kgpui::Hsla,
) -> kui_ui::El {
    let file_txt: const u8[:] = if att.has_diff_file { att.diff_file } else { "src/checkout.rs" };
    let adds, dels = count_diff_changes(att.diff_lines);
    let code_col = build_diff_code_col(ui, p, att.diff_lines);

    let adds_num = rolling_signed_int_el(ui, diff_adds_eid(base), adds, "+", 11.0, kui_ui::FontWeight.Medium, p.green_ink);
    let dels_num = rolling_signed_int_el(ui, diff_dels_eid(base), dels, "-", 11.0, kui_ui::FontWeight.Medium, p.red_ink);

    var diff_right = kui_ui::div(ui)
        .flex_none()
        .flex_row()
        .items_center()
        .gap(7.0)
        .child(adds_num)
        .child(dels_num);

    if is_winner {
        let chk_el = kui::pro_check_draw(ui, active_patch_chk_eid(base), true, 11.5, false, p.green);
        diff_right = diff_right.child(
            kui_ui::div(ui)
                .h(18.0)
                .px_pad(6.0)
                .rounded(4.0)
                .bg(p.green_soft)
                .flex_none()
                .flex_row()
                .items_center()
                .gap(4.0)
                .child(chk_el)
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Active patch", "当前采用补丁"))
                        .text_size(10.5)
                        .font_medium()
                        .text_color(p.green_ink)
                        .whitespace_nowrap(),
                ),
        );
    } else {
        let _ = kui::pro_phase(ui, active_patch_chk_eid(base), false, 0.25, 0.25);
    }

    var author_buf: u8[..80] = [];
    format(author_buf, "— ", att.name);

    let card = kui_ui::div(ui)
        .id_u64(diff_card_eid(base))
        .w_full()
        .mt(7.0)
        .rounded(10.0)
        .bg(panel_bg)
        .border_1()
        .border_color(panel_border)
        .shadow(pa_card_shadow(p.dark))
        .overflow_hidden()
        .flex_col()
        .child(
            kui_ui::div(ui)
                .w_full()
                .px_pad(11.0)
                .py_pad(5.5)
                .bg(p.subtle)
                .border_b_1()
                .border_color(p.line)
                .flex_row()
                .flex_wrap()
                .items_center()
                .justify_between()
                .gap(7.0)
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .flex_row()
                        .items_center()
                        .gap(7.0)
                        .child(kui::pro_icon(ui, kui::ProIcon.Code, 12.5, p.muted))
                        .child(
                            kui_ui::text_el(ui, file_txt)
                                .min_w_0()
                                .font_mono()
                                .text_size(11.5)
                                .text_color(p.ink)
                                .truncate(),
                        )
                        .child(
                            kui_ui::div(ui)
                                .flex_1()
                                .min_w_0()
                                .overflow_hidden()
                                .child(
                                    kui_ui::text_el(ui, author_buf)
                                        .text_size(11.5)
                                        .text_color(p.muted)
                                        .truncate(),
                                ),
                        ),
                )
                .child(diff_right),
        )
        .child(code_col);

    let vtx_key = kui_ui::eid_hash(att.id) as i64;
    let vtx_card = kui::pro_view_transition(ui, diff_vtx_eid(base), vtx_key, card);
    let _ = has_diff_open;
    kui::pro_fold(ui, diff_fold_eid(base), fold_amt, 98.0, vtx_card)
}

// --- Loading & Empty Views (1:1 Rust Parity) ---

fn build_loading_view(
    ui: kui_ui::Ui&,
    base: u64,
    stage_w: f32,
    elapsed_s: f32,
    rm: bool,
) -> kui_ui::El {
    if !rm {
        ui.request_animation_frame();
    }
    let phase = frac_f32(elapsed_s / 1.4);
    let eff_w = min(stage_w, PANEL_MAX_W);
    let head_w = min(240.0, max(120.0, eff_w));

    let inner = kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .max_w(PANEL_MAX_W)
        .flex_col()
        .gap(8.0)
        .child(kui::pro_skeleton_bar_shimmer(ui, head_w, 16.0, 4.0, phase))
        .child(kui::pro_skeleton_bar_shimmer(ui, eff_w, ROW_H, 10.0, phase + 0.1).w_full())
        .child(kui::pro_skeleton_bar_shimmer(ui, eff_w, ROW_H, 10.0, phase + 0.2).w_full())
        .child(kui::pro_skeleton_bar_shimmer(ui, eff_w, ROW_H, 10.0, phase + 0.3).w_full());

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
    panel_bg: kgpui::Hsla,
    panel_border: kgpui::Hsla,
    rm: bool,
) -> kui_ui::El {
    let cta_btn = pa_pro_btn(
        ui,
        load_demo_eid(base),
        kui::tr(ui, "Run Best-of-4 demo", "启动 4 路竞速示例"),
        false,
        kui::ProIcon.Sparkles,
        kui::ProBtnStyle.Secondary,
        true,
        rm,
        p,
    );

    let card = kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .max_w(PANEL_MAX_W)
        .rounded(10.0)
        .bg(panel_bg)
        .border_1()
        .border_color(panel_border)
        .shadow(pa_card_shadow(p.dark))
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
            kui_ui::text_el(ui, kui::tr(ui, "No parallel attempts running", "暂无并行尝试"))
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
                            "Launch multiple models or strategies simultaneously to compare scores and diffs.",
                            "同时发起多模型或多策略求解，自动评选最高分结果并对比代码差异。",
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

fn render(pa: ParallelAttempts&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = ui.reduced_motion || kui::disabled_motion();
    let zh = is_zh(ui);
    let now = kui_ui::now_secs();
    if pa.started_at_secs < 0.0 || now < pa.started_at_secs {
        pa.started_at_secs = now;
    }
    let elapsed_s: f32 = max(0.0, (now - pa.started_at_secs) as f32);

    let base = root_eid(pa.id_str);
    let eid_load_demo = load_demo_eid(base);
    let eid_replay = replay_race_eid(base);
    let eid_group = radiogroup_eid(base);

    let panel_bg = if p.dark { kui_ui::rgb(0x1c1c1f) } else { p.panel };
    let panel_border = if p.dark {
        kgpui::hsla(0.0, 0.0, 1.0, 0.10)
    } else {
        kgpui::hsla(0.0, 0.0, 0.0, 0.06)
    };

    // Measure responsive available stage width (desktop 756px max vs mobile 390px)
    let same_vp = pa.last_viewport_w > 0.5 && abs(pa.last_viewport_w - ui.viewport_w) < 0.5;
    pa.last_viewport_w = ui.viewport_w;
    let measured_root_w = ui.bounds_of(base).size.width;
    let stage_w: f32 = if same_vp && measured_root_w > 40.0 {
        max(280.0, min(measured_root_w, ui.viewport_w))
    } else if ui.viewport_w > 40.0 {
        max(280.0, min(PANEL_MAX_W, ui.viewport_w))
    } else {
        max(280.0, pa.measured_width)
    };
    if abs(stage_w - pa.measured_width) > 1.0 {
        pa.measured_width = stage_w;
        ui.request_animation_frame();
    }

    // 1. Handle empty-state CTA before early returns so state transitions immediately
    if (pa.empty || pa.attempts.len == 0) && ui.was_clicked(eid_load_demo) {
        pa.empty = false;
        if pa.attempts.len == 0 {
            let defaults = default_checkout_attempts();
            copy_attempts_into(pa.final_targets, defaults);
            copy_attempts_into(pa.attempts, defaults);
        }
        start_race(pa);
    }

    // 2. Loading skeleton state
    if pa.loading {
        return build_loading_view(ui, base, stage_w, elapsed_s, rm);
    }

    // 3. Empty state
    if pa.empty || pa.attempts.len == 0 {
        return build_empty_view(ui, p, base, panel_bg, panel_border, rm);
    }

    // 4. Advance live race before interaction & telemetry checks
    advance_live_race(pa, ui, rm, now);

    // 5. Handle Re-run button, row clicks, and keyboard radio navigation
    var handled_action = false;
    if ui.was_clicked(eid_replay) {
        handled_action = true;
        start_race(pa);
        advance_live_race(pa, ui, rm, now);
    }

    let clicked_row = find_clicked_row_idx(pa.attempts, ui, base);
    if !handled_action && clicked_row >= 0 && clicked_row < pa.attempts.len {
        handled_action = true;
        pa.focused_idx = clicked_row;
        let clicked_id = pa.attempts[clicked_row].id;
        let _ = pick_attempt(pa, clicked_id);
    }

    let foc_row = find_focused_row_idx(pa.attempts, ui, base);
    if foc_row >= 0 {
        pa.focused_idx = foc_row;
    }
    let replay_focused = ui.is_focused(eid_replay);
    let group_active = foc_row >= 0
        || ui.is_focused(base)
        || ui.is_focused(eid_group)
        || (!replay_focused && ui.focused_eid == 0);

    if !handled_action && group_active && pa.attempts.len > 0 {
        let key_up = ui.key_pressed_named("Up")
            || ui.key_pressed_named("ArrowUp")
            || ui.key_pressed_named("up")
            || ui.key_pressed_named("arrowup");
        let key_down = ui.key_pressed_named("Down")
            || ui.key_pressed_named("ArrowDown")
            || ui.key_pressed_named("down")
            || ui.key_pressed_named("arrowdown");
        let key_home = ui.key_pressed_named("Home") || ui.key_pressed_named("home");
        let key_end = ui.key_pressed_named("End") || ui.key_pressed_named("end");
        let key_esc = ui.key_pressed_named("Escape") || ui.key_pressed_named("escape");
        let key_activate = ui.key_pressed_named("Return")
            || ui.key_pressed_named("Enter")
            || ui.key_pressed_named("Space")
            || ui.key_pressed_named(" ")
            || ui.key_pressed_named("enter")
            || ui.key_pressed_named("space");

        let n_att = pa.attempts.len;
        let cur_idx: i64 = if foc_row >= 0 {
            foc_row
        } else if pa.focused_idx >= 0 && pa.focused_idx < n_att {
            pa.focused_idx
        } else {
            let insp0 = inspected_idx(pa);
            if insp0 >= 0 { insp0 } else { 0 }
        };

        if key_up {
            let next_idx = (cur_idx - 1 + n_att) % n_att;
            pa.focused_idx = next_idx;
            let next_att = pa.attempts[next_idx];
            pa.has_inspected_id = true;
            pa.inspected_id = next_att.id;
            push_event(pa, ParallelAttemptsEvent.Inspect { attempt: next_att });
            ui.set_focus(row_eid(base, next_att.id), true);
        } else if key_down {
            let next_idx = (cur_idx + 1) % n_att;
            pa.focused_idx = next_idx;
            let next_att = pa.attempts[next_idx];
            pa.has_inspected_id = true;
            pa.inspected_id = next_att.id;
            push_event(pa, ParallelAttemptsEvent.Inspect { attempt: next_att });
            ui.set_focus(row_eid(base, next_att.id), true);
        } else if key_home {
            pa.focused_idx = 0;
            let next_att = pa.attempts[0];
            pa.has_inspected_id = true;
            pa.inspected_id = next_att.id;
            push_event(pa, ParallelAttemptsEvent.Inspect { attempt: next_att });
            ui.set_focus(row_eid(base, next_att.id), true);
        } else if key_end {
            let last_idx = n_att - 1;
            pa.focused_idx = last_idx;
            let next_att = pa.attempts[last_idx];
            pa.has_inspected_id = true;
            pa.inspected_id = next_att.id;
            push_event(pa, ParallelAttemptsEvent.Inspect { attempt: next_att });
            ui.set_focus(row_eid(base, next_att.id), true);
        } else if key_activate {
            let cur_att = pa.attempts[cur_idx];
            pa.focused_idx = cur_idx;
            let _ = pick_attempt(pa, cur_att.id);
            ui.set_focus(row_eid(base, cur_att.id), true);
        } else if key_esc {
            pa.has_inspected_id = false;
            pa.inspected_id.resize(0);
            pa.has_hovered_id = false;
            pa.hovered_id.resize(0);
            if foc_row >= 0 || ui.is_focused(eid_group) || ui.is_focused(base) {
                ui.clear_focus();
            }
        }
    }

    // 6. Update hover state directly from current pointer frame (zero 1-frame lag!)
    let hovered_idx = find_hovered_row_idx(pa.attempts, ui, base);
    if hovered_idx >= 0 && hovered_idx < pa.attempts.len {
        pa.has_hovered_id = true;
        pa.hovered_id = pa.attempts[hovered_idx].id;
    } else {
        pa.has_hovered_id = false;
        pa.hovered_id.resize(0);
    }

    // 7. Compute aggregates & request RAF while any attempt is actively running
    let stats = compute_stats(pa.attempts);
    if stats.any_running && !rm {
        ui.request_animation_frame();
    }

    let n_total = pa.attempts.len;
    var heading_buf: u8[..64] = [];
    if pa.has_title && pa.has_title_zh {
        heading_buf.append(kui::tr(ui, pa.title, pa.title_zh));
    } else if pa.has_title {
        heading_buf.append(pa.title);
    } else if zh {
        format(heading_buf, n_total, " 路择优");
    } else {
        format(heading_buf, "Best of ", n_total);
    }

    let task_txt = kui::tr(ui, pa.task, pa.task_zh);
    var done_suffix_buf: u8[..32] = [];
    if zh {
        format(done_suffix_buf, "/ ", n_total, " 已完成");
    } else {
        format(done_suffix_buf, "of ", n_total, " done");
    }

    let mark_c = if p.dark {
        p.blue
    } else {
        kgpui::hsla(215.0 / 360.0, 1.0, 0.44, 0.78)
    };
    let track_c = if p.dark {
        kgpui::hsla(0.0, 0.0, 1.0, 0.06)
    } else {
        kgpui::hsla(0.0, 0.0, 0.0, 0.045)
    };
    let running_ink = if p.dark {
        kui_ui::rgb(0x8bcbfe)
    } else {
        p.accent_info
    };

    // 8. Header bar (flex_wrap, done_count & total_cost styled `p.ink`, "of N done" styled `p.muted`)
    let replay_btn = pa_pro_btn(
        ui,
        eid_replay,
        kui::tr(ui, "Re-run", "重跑"),
        true,
        kui::ProIcon.Refresh,
        kui::ProBtnStyle.Ghost,
        true,
        rm,
        p,
    );

    let header = kui_ui::div(ui)
        .w_full()
        .mb(8.0)
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(
            kui_ui::div(ui)
                .min_w_0()
                .flex_row()
                .flex_wrap()
                .items_center()
                .gap(8.0)
                .child(kui::pro_svg(ui, PARALLEL_MARK_SVG, 16.0, 16.0, mark_c))
                .child(
                    kui_ui::text_el(ui, heading_buf)
                        .text_size(13.0)
                        .font_medium()
                        .text_color(p.strong)
                        .whitespace_nowrap(),
                )
                .child(
                    kui_ui::text_el(ui, task_txt)
                        .text_size(13.0)
                        .text_color(p.muted),
                ),
        )
        .child(
            kui_ui::div(ui)
                .flex_none()
                .flex_row()
                .items_center()
                .gap(12.0)
                .child(
                    kui_ui::div(ui)
                        .flex_row()
                        .items_center()
                        .gap(3.0)
                        .child(rolling_int_el(ui, done_cnt_eid(base), stats.done_count, 12.0, kui_ui::FontWeight.Medium, p.ink))
                        .child(
                            kui_ui::text_el(ui, done_suffix_buf)
                                .text_size(12.0)
                                .text_color(p.muted)
                                .whitespace_nowrap(),
                        ),
                )
                .child(rolling_usd2_el(ui, tot_cost_eid(base), stats.total_cost, 12.0, kui_ui::FontWeight.Medium, p.ink))
                .child(replay_btn),
        );

    // 9. Rows with responsive bar width (exact 196px on desktop, responsive on narrow mobile)
    let best_idx = find_best_attempt_idx(pa.attempts);
    let picked_idx = effective_picked_idx(pa);
    let insp_idx = inspected_idx(pa);
    let roving_idx: i64 = if pa.focused_idx >= 0 && pa.focused_idx < n_total {
        pa.focused_idx
    } else if insp_idx >= 0 {
        insp_idx
    } else if picked_idx >= 0 {
        picked_idx
    } else {
        0
    };

    let stacked_bar = stage_w < MOBILE_STACK_W;
    let bar_w: f32 = if stacked_bar {
        max(120.0, stage_w - 28.0)
    } else if stage_w < COMPACT_BAR_W {
        kui_ui::clampf(stage_w - 380.0, 84.0, BAR_W)
    } else {
        BAR_W
    };
    let right_w: f32 = if stacked_bar { 92.0 } else { RIGHT_COL_W };

    let rows_col = build_rows_column(
        ui,
        p,
        base,
        heading_buf,
        pa.attempts,
        best_idx,
        picked_idx,
        insp_idx,
        hovered_idx,
        roving_idx,
        bar_w,
        right_w,
        stacked_bar,
        elapsed_s,
        panel_bg,
        panel_border,
        track_c,
        running_ink,
        zh,
        rm,
    );

    // 10. Diff / Output Inspector (`pro_view_transition` + `pro_fold` + `.font_mono()`)
    var has_active_diff = false;
    var active_diff = ParallelAttempt {};
    if insp_idx >= 0 && insp_idx < pa.attempts.len && pa.attempts[insp_idx].diff_lines.len > 0 {
        has_active_diff = true;
        active_diff = pa.attempts[insp_idx];
        pa.has_last_diff_attempt = true;
        pa.last_diff_attempt = active_diff;
    }

    let fold_amt = kui::pro_phase(ui, diff_fold_phase_eid(base), has_active_diff, 0.24, 0.24);
    var show_inspector = false;
    var shown_diff = ParallelAttempt {};
    if has_active_diff {
        show_inspector = true;
        shown_diff = active_diff;
    } else if fold_amt > 0.005 && pa.has_last_diff_attempt {
        show_inspector = true;
        shown_diff = pa.last_diff_attempt;
    }

    var body = kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .max_w(PANEL_MAX_W)
        .flex_col()
        .child(header)
        .child(rows_col);

    if show_inspector {
        let is_winner = picked_idx >= 0
            && picked_idx < pa.attempts.len
            && bytes_eq(pa.attempts[picked_idx].id, shown_diff.id);
        let insp_el = build_diff_inspector(
            ui,
            p,
            base,
            shown_diff,
            is_winner,
            has_active_diff,
            fold_amt,
            panel_bg,
            panel_border,
        );
        body = body.child(insp_el);
    }

    kui_ui::div(ui)
        .w_full()
        .flex_row()
        .justify_center()
        .child(body)
}

// Legacy argument-order compatibility overload.
fn render(ui: kui_ui::Ui&, pa: ParallelAttempts&) -> kui_ui::El {
    render(pa, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: ParallelAttempts[>..] = [];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("parallel-attempts"); }
    var out: u8[..48] = [];
    format(out, "parallel-attempts-", slot);
    out
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let _slot_idx = slot;
    while previews.len <= _slot_idx { previews.push(ParallelAttempts {}); }
    let inst .= previews[_slot_idx];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        inst = new(sid);
    }
    inst.render(ui)
}

// Backwards-compatible functional entry point.
fn render_parallel_attempts(ui: kui_ui::Ui&, id_name: const u8[:]) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let _slot_idx = slot;
    while previews.len <= _slot_idx { previews.push(ParallelAttempts {}); }
    let inst .= previews[_slot_idx];
    if kui_ui::begin_demo(ui, id_name) {
        inst = new(id_name);
    }
    inst.render(ui)
}
