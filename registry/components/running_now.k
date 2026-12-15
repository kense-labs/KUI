// RunningNow — Compact live header/sidebar status pill and background-task popover.
// 1:1 source-level, visual, layout, motion, responsive, keyboard, ARIA, and interaction pure-K port of upstream KUI:
//   - registry/src/components/running_now.rs (commit 1bc549e)
//   - apps/story/src/extra_story/affect_pro.rs ("running-now")

namespace kui_running_now;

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
import components.pro_chrome;

// --- Constants & Capacity Limits ---

const MAX_TASKS: i64 = 24;
const MAX_SUB_STEPS: i64 = 12;
const MAX_EVENTS: i64 = 32;

const DEFAULT_WIDTH: f32 = 720.0;
const ULTRA_NARROW_BP: f32 = 380.0;
const POPOVER_MIN_W: f32 = 260.0;
const POPOVER_MAX_W: f32 = 348.0;
const TASK_LIST_MAX_H: f32 = 292.0;
const LIVE_TICK_SECS: f64 = 4.2;
const TOAST_LIFETIME_SECS: f64 = 2.60;

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:running_now:slot0",  "demo:running_now:slot1",
    "demo:running_now:slot2",  "demo:running_now:slot3",
    "demo:running_now:slot4",  "demo:running_now:slot5",
    "demo:running_now:slot6",  "demo:running_now:slot7",
    "demo:running_now:slot8",  "demo:running_now:slot9",
    "demo:running_now:slot10", "demo:running_now:slot11",
    "demo:running_now:slot12", "demo:running_now:slot13",
    "demo:running_now:slot14", "demo:running_now:slot15",
];

// --- ElementId Helpers (matching `pro_eid(&self.id, ...)` in running_now.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn eid_pair(base: u64, prefix: const u8[:], key: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_child(base, prefix), key)
}

fn root_eid(id_str: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id_str.len > 0 { id_str } else { "running-now" })
}

fn stage_h_eid(base: u64) -> u64 { eid_key(base, "rn-stage-h") }
fn trig_eid(base: u64) -> u64 { eid_key(base, "rn-trigger") }
fn trig_paused_eid(base: u64) -> u64 { eid_key(base, "trig-paused") }
fn trig_run_n_eid(base: u64) -> u64 { eid_key(base, "trig-run-n") }
fn trig_need_n_eid(base: u64) -> u64 { eid_key(base, "trig-need-n") }
fn popover_pres_eid(base: u64) -> u64 { eid_key(base, "rn-popover-pres") }
fn popover_panel_eid(base: u64) -> u64 { eid_key(base, "rn-popover-panel") }
fn list_scroll_eid(base: u64) -> u64 { eid_key(base, "rn-list-scroll") }
fn reset_btn_eid(base: u64) -> u64 { eid_key(base, "rn-reset-btn") }
fn open_all_eid(base: u64) -> u64 { eid_key(base, "rn-open-all") }
fn toast_eid(base: u64) -> u64 { eid_key(base, "rn-toast") }
fn header_bar_eid(base: u64) -> u64 { eid_key(base, "rn-header-bar") }
fn stage_box_eid(base: u64) -> u64 { eid_key(base, "rn-stage-box") }

fn ring_eid(base: u64, task_id: const u8[:]) -> u64 { eid_pair(base, "rn-ring", task_id) }
fn row_eid(base: u64, task_id: const u8[:]) -> u64 { eid_pair(base, "rn-row", task_id) }
fn row_wrap_eid(base: u64, task_id: const u8[:]) -> u64 { eid_pair(base, "rn-row-wrap", task_id) }
fn pause_btn_eid(base: u64, task_id: const u8[:]) -> u64 { eid_pair(base, "rn-pause", task_id) }
fn resume_btn_eid(base: u64, task_id: const u8[:]) -> u64 { eid_pair(base, "rn-resume", task_id) }
fn open_btn_eid(base: u64, task_id: const u8[:]) -> u64 { eid_pair(base, "rn-open", task_id) }
fn done_chk_eid(base: u64, task_id: const u8[:]) -> u64 { eid_pair(base, "rn-done-chk", task_id) }
fn step_tx_eid(base: u64, task_id: const u8[:]) -> u64 { eid_pair(base, "rn-step-tx", task_id) }
fn sub_fold_eid(base: u64, task_id: const u8[:]) -> u64 { eid_pair(base, "rn-sub-fold", task_id) }
fn sub_fold_phase_eid(base: u64, task_id: const u8[:]) -> u64 { eid_pair(base, "rn-sub-fold-p", task_id) }

fn sub_chk_eid(base: u64, task_id: const u8[:], step_idx: i64) -> u64 {
    kui_ui::eid_index(eid_pair(base, "rn-sub-chk", task_id), step_idx)
}

// --- UTF-8 Safe Bounded Buffers, Strings, Shadow & Key Helpers ---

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

fn tr_zh(zh: bool, en: const u8[:], zh_s: const u8[:]) -> const u8[:] {
    if zh { zh_s } else { en }
}

// Dual-layer card elevation shadow matching `pro_card_shadow(p.dark)` in `pro_chrome.rs`.
fn rn_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.055), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

fn fmt_ratio(done_v: i64, total_v: i64) -> u8[..24] {
    var out: u8[..24] = [];
    format(out, max(0, done_v), "/", max(1, total_v));
    out
}

fn fmt_count_u8(n: i64) -> u8[..24] {
    var out: u8[..24] = [];
    format(out, max(0, n));
    out
}

fn fmt_trigger_aria(running_cnt: i64, needs_cnt: i64, zh: bool) -> u8[..128] {
    var out: u8[..128] = [];
    let head = tr_zh(zh, "Background tasks", "后台任务");
    let run_w = tr_zh(zh, "running", "运行中");
    let need_w = tr_zh(zh, "need you", "待确认");
    format(out, head, ": ", running_cnt, " ", run_w, ", ", needs_cnt, " ", need_w);
    out
}

fn fmt_pair_colon(lhs: const u8[:], rhs: const u8[:]) -> u8[..160] {
    var out: u8[..160] = [];
    let n1 = utf8_clip(lhs, 76);
    if n1 > 0 { out.append(lhs[0..n1]); }
    out.append(": ");
    let rem = 160 - out.len;
    let n2 = utf8_clip(rhs, rem);
    if n2 > 0 { out.append(rhs[0..n2]); }
    out
}

fn fmt_prefix_title(prefix: const u8[:], title: const u8[:]) -> u8[..128] {
    var out: u8[..128] = [];
    let n1 = utf8_clip(prefix, 32);
    if n1 > 0 { out.append(prefix[0..n1]); }
    let rem = 128 - out.len;
    let n2 = utf8_clip(title, rem);
    if n2 > 0 { out.append(title[0..n2]); }
    out
}

fn key_is_escape(kn: const u8[:]) -> bool {
    kn == "Escape" || kn == "escape"
}

fn key_is_down(kn: const u8[:]) -> bool {
    kn == "Down" || kn == "ArrowDown" || kn == "down" || kn == "arrowdown"
}

fn key_is_up(kn: const u8[:]) -> bool {
    kn == "Up" || kn == "ArrowUp" || kn == "up" || kn == "arrowup"
}

fn key_is_activate(kn: const u8[:]) -> bool {
    kn == "Return" || kn == "Enter" || kn == "Space" || kn == " "
        || kn == "return" || kn == "enter" || kn == "space"
}

// --- Public Data Types & Builders (1:1 Rust Parity) ---

// Lifecycle state of an individual `RunningTask`.
enum RunningTaskState {
    // Actively executing background steps (shows `Pause`).
    Running,
    // Blocked waiting for human approval or input (shows `Needs you` badge + `Open`).
    NeedsYou,
    // Paused by the user (shows `Resume`).
    Paused,
    // Completed all steps (shows a full blue ring + check).
    Done,
}

fn default_task_state() -> RunningTaskState {
    RunningTaskState.Running
}

// Horizontal alignment of the `RunningNow` popover relative to its trigger pill.
enum RunningNowAlign {
    // Align popover's leading edge with the trigger (suited for sidebars).
    Start,
    // Align popover's trailing edge with the trigger (suited for app headers).
    End,
}

fn default_align() -> RunningNowAlign {
    RunningNowAlign.End
}

// Background agent task entry displayed inside `RunningNow`.
struct RunningTask {
    // Stable task identifier (rows keep slice order and never jump positions).
    id: u8[..48] = [],
    // Task name (for example `"Ingest pipeline"`).
    title: u8[..96] = [],
    // Present-tense description of the current step (for example `"Embedding chunks"`).
    step: u8[..128] = [],
    // Ordered sub-steps for this task (inspected when expanding a row and stepped in live mode).
    sub_steps: u8[..128][..12] = [],
    // Number of completed steps (`0..=total`).
    done: i64 = 0,
    // Total number of steps in the task.
    total: i64 = 1,
    // Task state (`Running`, `NeedsYou`, `Paused`, `Done`).
    state: RunningTaskState = RunningTaskState.Running,
}

fn task_new(
    id: const u8[:],
    title: const u8[:],
    step: const u8[:],
    done: i64,
    total: i64,
    state: RunningTaskState,
) -> RunningTask {
    let clamped_total = max(1, total);
    let clamped_done = min(max(0, done), clamped_total);
    RunningTask {
        id: buf48(id),
        title: buf96(title),
        step: buf128(step),
        done: clamped_done,
        total: clamped_total,
        state: state,
        ..
    }
}

fn new(
    id: const u8[:],
    title: const u8[:],
    step: const u8[:],
    done: i64,
    total: i64,
    state: RunningTaskState,
) -> RunningTask {
    task_new(id, title, step, done, total, state)
}

fn with_sub_steps(task: RunningTask, steps: const (const u8[:])[:]) -> RunningTask {
    var out = task;
    let count = min(steps.len, MAX_SUB_STEPS);
    out.sub_steps.resize(count, buf128(""));
    var idx: i64 = 0;
    while idx < count {
        out.sub_steps[idx] = buf128(steps[idx]);
        idx += 1;
    }
    out
}

fn with_sub_steps(task: RunningTask, steps: const u8[..128][:]) -> RunningTask {
    var out = task;
    let count = min(steps.len, MAX_SUB_STEPS);
    out.sub_steps.resize(count, buf128(""));
    var idx: i64 = 0;
    while idx < count {
        out.sub_steps[idx] = steps[idx];
        idx += 1;
    }
    out
}

fn with_sub_step(task: RunningTask, step_lbl: const u8[:]) -> RunningTask {
    var out = task;
    if out.sub_steps.len < MAX_SUB_STEPS {
        let next_len = out.sub_steps.len + 1;
        out.sub_steps.resize(next_len, buf128(""));
        out.sub_steps[next_len - 1] = buf128(step_lbl);
    }
    out
}

// Completion fraction in `0.0..=1.0` (1:1 Rust `RunningTask::progress`).
fn progress(task: const RunningTask&) -> f32 {
    if task.state == RunningTaskState.Done {
        return 1.0;
    }
    if task.total <= 0 {
        return 0.0;
    }
    let done_f: f32 = task.done;
    let total_f: f32 = task.total;
    let ratio = done_f / total_f;
    kui_ui::clamp01(ratio)
}

// Typed events emitted by `RunningNow`.
enum RunningNowEvent {
    OpenChanged { open: bool },
    Paused { id: u8[..48] },
    Resumed { id: u8[..48] },
    OpenedTask { id: u8[..48] },
    OpenedAll,
}

// Per-task completion checkmark draw animation clock.
struct DoneClockEntry {
    task_id: u8[..48] = [],
    clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
}

// --- Default Background Tasks (1:1 Rust `default_running_tasks`, L1168-1243) ---

fn default_running_tasks() -> RunningTask[..24] {
    var out: RunningTask[..24] = [];
    out.resize(5, RunningTask {});

    let s0: (const u8[:])[4] = [
        "Parsed 184 source docs",
        "Chunked into 1,420 passages",
        "Embedding chunks",
        "Write vector index",
    ];
    out[0] = task_new(
        "ingest",
        "Ingest pipeline",
        "Embedding chunks",
        2,
        4,
        RunningTaskState.Running,
    ).with_sub_steps(s0);

    let s1: (const u8[:])[3] = [
        "Verified invoice #8912",
        "Approve a $240 refund to Northwind",
        "Issue Stripe credit",
    ];
    out[1] = task_new(
        "refund",
        "Refund review",
        "Approve a $240 refund to Northwind",
        1,
        3,
        RunningTaskState.NeedsYou,
    ).with_sub_steps(s1);

    let s2: (const u8[:])[5] = [
        "Queried analytics warehouse",
        "Normalized weekly cohorts",
        "Building 4 charts",
        "Draft executive summary",
        "Publish to #metrics",
    ];
    out[2] = task_new(
        "report",
        "Weekly report",
        "Building 4 charts",
        2,
        5,
        RunningTaskState.Running,
    ).with_sub_steps(s2);

    let s3: (const u8[:])[4] = [
        "Updated lockfile",
        "Running 212 tests",
        "Verify wasm32 check",
        "Open pull request",
    ];
    out[3] = task_new(
        "deps",
        "Dependency upgrade",
        "Running 212 tests",
        1,
        4,
        RunningTaskState.Paused,
    ).with_sub_steps(s3);

    let s4: (const u8[:])[6] = [
        "Connected HubSpot list",
        "Loading 420 leads",
        "Enrich company domains",
        "Score buying intent",
        "Assign territory owners",
        "Notify account reps",
    ];
    out[4] = task_new(
        "leads",
        "Lead enrichment",
        "Loading 420 leads",
        1,
        6,
        RunningTaskState.Running,
    ).with_sub_steps(s4);

    out
}

// --- Main Stateful Component (`RunningNow`, backwards-compatible `type State = RunningNow`) ---

struct RunningNow {
    id: u8[..48] = [],
    tasks: RunningTask[..24] = [],
    open: bool = true,
    align: RunningNowAlign = RunningNowAlign.End,
    header_chrome: bool = true,
    workspace_name: u8[..48] = [],
    page_name: u8[..48] = [],
    has_expanded_task: bool = false,
    expanded_task_id: u8[..48] = [],
    has_highlighted_row: bool = false,
    highlighted_row: i64 = 0,
    live_tick: bool = true,
    started_at_secs: f64 = 0.0,
    last_tick_secs: f64 = 0.0,
    has_clock_init: bool = false,
    done_clocks: DoneClockEntry[..24] = [],
    loading: bool = false,
    empty: bool = false,
    measured_width: f32 = DEFAULT_WIDTH,
    last_viewport_w: f32 = 0.0,
    has_toast: bool = false,
    toast_msg: u8[..128] = [],
    toast_timer: kui::ProToastTimer = kui::ProToastTimer {},
    event_log: RunningNowEvent[..32] = [],
}

type State = RunningNow;

fn new(id: const u8[:] = "running-now") -> RunningNow {
    let now = kui_ui::now_secs();
    RunningNow {
        id: buf48(if id.len > 0 { id } else { "running-now" }),
        tasks: default_running_tasks(),
        open: true,
        align: RunningNowAlign.End,
        header_chrome: true,
        workspace_name: buf48("Kense"),
        page_name: buf48("Agents"),
        has_expanded_task: true,
        expanded_task_id: buf48("ingest"),
        has_highlighted_row: false,
        highlighted_row: 0,
        live_tick: true,
        started_at_secs: now,
        last_tick_secs: now,
        has_clock_init: true,
        loading: false,
        empty: false,
        measured_width: DEFAULT_WIDTH,
        last_viewport_w: 0.0,
        has_toast: false,
        toast_timer: kui::ProToastTimer {},
        ..
    }
}

// --- Fluent Builders (1:1 Rust L197-237) ---

fn with_tasks(m: RunningNow, tasks: const RunningTask[:]) -> RunningNow {
    var out = m;
    let count = min(tasks.len, MAX_TASKS);
    out.tasks.resize(count, RunningTask {});
    var idx: i64 = 0;
    while idx < count {
        out.tasks[idx] = tasks[idx];
        idx += 1;
    }
    out
}

fn with_open(m: RunningNow, open: bool) -> RunningNow {
    var out = m;
    out.open = open;
    out
}

fn with_align(m: RunningNow, align: RunningNowAlign) -> RunningNow {
    var out = m;
    out.align = align;
    out
}

fn with_header_chrome(m: RunningNow, chrome: bool) -> RunningNow {
    var out = m;
    out.header_chrome = chrome;
    out
}

fn with_live_tick(m: RunningNow, live_tick: bool) -> RunningNow {
    var out = m;
    out.live_tick = live_tick;
    out
}

fn with_loading(m: RunningNow, loading: bool) -> RunningNow {
    var out = m;
    out.loading = loading;
    out
}

fn with_empty(m: RunningNow, empty: bool) -> RunningNow {
    var out = m;
    out.empty = empty;
    out
}

fn with_workspace_name(m: RunningNow, name: const u8[:]) -> RunningNow {
    var out = m;
    out.workspace_name = buf48(name);
    out
}

fn with_page_name(m: RunningNow, name: const u8[:]) -> RunningNow {
    var out = m;
    out.page_name = buf48(name);
    out
}

// --- Internal Event, Clock & Toast Helpers ---

fn push_event(m: RunningNow&, ev: RunningNowEvent) {
    if m.event_log.len >= MAX_EVENTS {
        var idx: i64 = 1;
        while idx < m.event_log.len {
            m.event_log[idx - 1] = m.event_log[idx];
            idx += 1;
        }
        m.event_log[m.event_log.len - 1] = ev;
        return;
    }
    let next_len = m.event_log.len + 1;
    m.event_log.resize(next_len, RunningNowEvent.OpenedAll);
    m.event_log[next_len - 1] = ev;
}

fn find_task_idx(m: const RunningNow&, id: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < m.tasks.len {
        if bytes_eq(m.tasks[idx].id, id) {
            return idx;
        }
        idx += 1;
    }
    -1
}

fn find_done_clock_idx(m: const RunningNow&, id: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < m.done_clocks.len {
        if bytes_eq(m.done_clocks[idx].task_id, id) {
            return idx;
        }
        idx += 1;
    }
    -1
}

fn restart_done_clock(m: RunningNow&, id: const u8[:], rm: bool) {
    let existing = find_done_clock_idx(m, id);
    if existing >= 0 {
        m.done_clocks[existing].clock.restart(rm);
        return;
    }
    if m.done_clocks.len < MAX_TASKS {
        var entry = DoneClockEntry {
            task_id: buf48(id),
            clock: kui_ui::phase_clock_new(),
        };
        entry.clock.restart(rm);
        let next_len = m.done_clocks.len + 1;
        m.done_clocks.resize(next_len, DoneClockEntry {});
        m.done_clocks[next_len - 1] = entry;
    }
}

fn show_toast(m: RunningNow&, msg: const u8[:]) {
    m.has_toast = true;
    m.toast_msg = buf128(msg);
    m.toast_timer = kui::ProToastTimer {
        started: kui_ui::now_secs(),
        paused: 0.0,
        hover_start: -1.0,
    };
}

// --- Public Queries & Programmatic Actions (1:1 Rust L239-355) ---

fn is_open(m: const RunningNow&) -> bool {
    m.open
}

fn tasks(m: const RunningNow&) -> const RunningTask[:] {
    m.tasks
}

fn events(m: const RunningNow&) -> const RunningNowEvent[:] {
    m.event_log
}

fn drain_events(m: RunningNow&) -> RunningNowEvent[..32] {
    var out: RunningNowEvent[..32] = [];
    let count = m.event_log.len;
    out.resize(count, RunningNowEvent.OpenedAll);
    var idx: i64 = 0;
    while idx < count {
        out[idx] = m.event_log[idx];
        idx += 1;
    }
    m.event_log.resize(0);
    out
}

// Return `(running_count, needs_you_count, paused_count)` across `tasks`.
fn summary_counts(m: const RunningNow&) -> i64, i64, i64 {
    var running: i64 = 0;
    var needs_you: i64 = 0;
    var paused: i64 = 0;
    var idx: i64 = 0;
    while idx < m.tasks.len {
        let st = m.tasks[idx].state;
        if st == RunningTaskState.Running {
            running += 1;
        } else if st == RunningTaskState.NeedsYou {
            needs_you += 1;
        } else if st == RunningTaskState.Paused {
            paused += 1;
        }
        idx += 1;
    }
    return running, needs_you, paused;
}

// Open or close the popover and emit `RunningNowEvent.OpenChanged`.
fn set_open(m: RunningNow&, next: bool) {
    if m.open != next {
        m.open = next;
        push_event(m, RunningNowEvent.OpenChanged { open: next });
    }
}

// Pause a running task by `id`.
fn pause_task(m: RunningNow&, id: const u8[:]) {
    let idx = find_task_idx(m, id);
    if idx >= 0 && m.tasks[idx].state == RunningTaskState.Running {
        m.tasks[idx].state = RunningTaskState.Paused;
        push_event(m, RunningNowEvent.Paused { id: buf48(id) });
    }
}

// Resume a paused task by `id`.
fn resume_task(m: RunningNow&, id: const u8[:]) {
    let idx = find_task_idx(m, id);
    if idx >= 0 && m.tasks[idx].state == RunningTaskState.Paused {
        m.tasks[idx].state = RunningTaskState.Running;
        push_event(m, RunningNowEvent.Resumed { id: buf48(id) });
    }
}

// Open a task (resolving `NeedsYou` into `Running` when opened, or toggling sub-step inspection).
fn open_task(m: RunningNow&, id: const u8[:], zh: bool = false) {
    var resolved_blocker = false;
    let idx = find_task_idx(m, id);
    if idx >= 0 && m.tasks[idx].state == RunningTaskState.NeedsYou {
        m.tasks[idx].state = RunningTaskState.Running;
        let next_done = min(m.tasks[idx].done + 1, m.tasks[idx].total);
        m.tasks[idx].done = next_done;
        if next_done >= 0 && next_done < m.tasks[idx].sub_steps.len {
            m.tasks[idx].step = m.tasks[idx].sub_steps[next_done];
        }
        resolved_blocker = true;
    }
    if m.has_expanded_task && bytes_eq(m.expanded_task_id, id) && !resolved_blocker {
        m.has_expanded_task = false;
        m.expanded_task_id.resize(0);
    } else {
        m.has_expanded_task = true;
        m.expanded_task_id = buf48(id);
    }
    if resolved_blocker {
        let is_cn = zh || kui::ui_language() == kui::UiLanguage.Chinese;
        show_toast(m, tr_zh(is_cn, "Opened blocker & resumed task", "已打开待办项并恢复任务执行"));
    }
    push_event(m, RunningNowEvent.OpenedTask { id: buf48(id) });
}

fn open_all_tasks(m: RunningNow&, zh: bool = false) {
    let is_cn = zh || kui::ui_language() == kui::UiLanguage.Chinese;
    show_toast(m, tr_zh(is_cn, "Opened Tasks workspace", "已跳转至全部任务视图"));
    push_event(m, RunningNowEvent.OpenedAll);
}

fn reset_tasks(m: RunningNow&) {
    m.tasks = default_running_tasks();
    m.done_clocks.resize(0);
    m.last_tick_secs = kui_ui::now_secs();
}

fn advance_one_live_step(m: RunningNow&, now: f64, rm: bool) {
    var running_indices: i64[..24] = [];
    var idx: i64 = 0;
    while idx < m.tasks.len {
        if m.tasks[idx].state == RunningTaskState.Running {
            running_indices.push(idx);
        }
        idx += 1;
    }
    if running_indices.len == 0 {
        return;
    }
    let elapsed_whole = max(0, floor(max(0.0, now - m.started_at_secs)) as i64);
    let slot = (elapsed_whole / 4) % running_indices.len;
    let tidx = running_indices[slot];
    if m.tasks[tidx].done + 1 < m.tasks[tidx].total {
        let next_d = m.tasks[tidx].done + 1;
        m.tasks[tidx].done = next_d;
        if next_d >= 0 && next_d < m.tasks[tidx].sub_steps.len {
            m.tasks[tidx].step = m.tasks[tidx].sub_steps[next_d];
        }
    } else {
        m.tasks[tidx].done = m.tasks[tidx].total;
        m.tasks[tidx].state = RunningTaskState.Done;
        m.tasks[tidx].step = buf128("Completed");
        let done_id = m.tasks[tidx].id;
        restart_done_clock(m, done_id, rm);
    }
}

// --- Focus & Interaction Handling (Clicks + Full Keyboard Navigation) ---

fn is_rn_focused(ui: const kui_ui::Ui&, base: u64, m: const RunningNow&) -> bool {
    let foc = ui.focused_eid;
    if foc == 0 { return false; }
    if foc == base
        || foc == trig_eid(base)
        || foc == reset_btn_eid(base)
        || foc == open_all_eid(base)
        || foc == popover_panel_eid(base)
        || foc == list_scroll_eid(base)
    {
        return true;
    }
    var idx: i64 = 0;
    while idx < m.tasks.len {
        let tid = m.tasks[idx].id;
        if foc == row_eid(base, tid)
            || foc == pause_btn_eid(base, tid)
            || foc == resume_btn_eid(base, tid)
            || foc == open_btn_eid(base, tid)
        {
            return true;
        }
        idx += 1;
    }
    false
}

fn handle_interactions(m: RunningNow&, ui: kui_ui::Ui&, base: u64, zh: bool) {
    let focused = is_rn_focused(ui, base, m);
    let eff_len: i64 = if m.empty { 0 } else { m.tasks.len };
    if m.has_highlighted_row && (eff_len == 0 || m.highlighted_row < 0 || m.highlighted_row >= eff_len) {
        m.has_highlighted_row = false;
        m.highlighted_row = 0;
    }

    // Inspect keyboard events first so Enter/Space on highlighted row takes precedence over trigger click
    var key_esc = false;
    var key_down = false;
    var key_up = false;
    var key_activate = false;
    if focused {
        var ev_i: i64 = 0;
        while ev_i < ui.events.len {
            let ev = ui.events[ev_i];
            if ev.kind == kui_ui::UiEventKind.KeyDown {
                let kn = ui.event_key_name(ev);
                if key_is_escape(kn) {
                    key_esc = true;
                } else if key_is_down(kn) {
                    key_down = true;
                } else if key_is_up(kn) {
                    key_up = true;
                } else if key_is_activate(kn) {
                    key_activate = true;
                }
            }
            ev_i += 1;
        }
    }

    // Priority 1: Enter/Space activating highlighted row while region or trigger holds focus
    if key_activate && focused && m.open && m.has_highlighted_row
        && (ui.focused_eid == base || ui.focused_eid == trig_eid(base))
        && m.highlighted_row >= 0 && m.highlighted_row < eff_len
    {
        let tid = m.tasks[m.highlighted_row].id;
        open_task(m, tid, zh);
        return;
    }

    // Priority 2: Direct button & row clicks (and keyboard Enter/Space activation dispatched by kgpui)
    var handled_click = false;
    if ui.was_clicked(trig_eid(base)) {
        set_open(m, !m.open);
        handled_click = true;
    } else if ui.was_clicked(reset_btn_eid(base)) {
        reset_tasks(m);
        handled_click = true;
    } else if ui.was_clicked(open_all_eid(base)) {
        open_all_tasks(m, zh);
        handled_click = true;
    } else if !m.empty {
        var idx: i64 = 0;
        while idx < m.tasks.len {
            let tid = m.tasks[idx].id;
            let st = m.tasks[idx].state;
            if st == RunningTaskState.Running && ui.was_clicked(pause_btn_eid(base, tid)) {
                pause_task(m, tid);
                handled_click = true;
                break;
            }
            if st == RunningTaskState.Paused && ui.was_clicked(resume_btn_eid(base, tid)) {
                resume_task(m, tid);
                handled_click = true;
                break;
            }
            if st == RunningTaskState.NeedsYou && ui.was_clicked(open_btn_eid(base, tid)) {
                open_task(m, tid, zh);
                handled_click = true;
                break;
            }
            if ui.was_clicked(row_eid(base, tid)) {
                open_task(m, tid, zh);
                handled_click = true;
                break;
            }
            idx += 1;
        }
    }

    if handled_click || !focused {
        return;
    }

    // Priority 3: Region keyboard navigation (1:1 Rust `handle_key_down`, L357-401)
    if key_esc && m.open {
        set_open(m, false);
        return;
    }
    if key_down {
        if !m.open {
            set_open(m, true);
            if eff_len > 0 {
                m.has_highlighted_row = true;
                m.highlighted_row = 0;
            } else {
                m.has_highlighted_row = false;
                m.highlighted_row = 0;
            }
        } else if eff_len > 0 {
            let next_i: i64 = if m.has_highlighted_row {
                (m.highlighted_row + 1) % eff_len
            } else {
                0
            };
            m.has_highlighted_row = true;
            m.highlighted_row = next_i;
        }
        return;
    }
    if key_up {
        if !m.open {
            set_open(m, true);
            if eff_len > 0 {
                m.has_highlighted_row = true;
                m.highlighted_row = eff_len - 1;
            } else {
                m.has_highlighted_row = false;
                m.highlighted_row = 0;
            }
        } else if eff_len > 0 {
            let prev_i: i64 = if m.has_highlighted_row {
                if m.highlighted_row == 0 { eff_len - 1 } else { m.highlighted_row - 1 }
            } else {
                eff_len - 1
            };
            m.has_highlighted_row = true;
            m.highlighted_row = prev_i;
        }
        return;
    }
    if key_activate {
        if m.has_highlighted_row && m.open && m.highlighted_row >= 0 && m.highlighted_row < eff_len {
            let tid = m.tasks[m.highlighted_row].id;
            open_task(m, tid, zh);
        } else {
            set_open(m, !m.open);
        }
    }
}

// --- Tactile Spring Controls & Rolling Readout (1:1 with `pro_chrome.rs`) ---

fn rn_rolling_int(
    ui: kui_ui::Ui&,
    eid: u64,
    value: i64,
    font_size: f32,
    color: kgpui::Hsla,
) -> kui_ui::El {
    let val_f: f64 = value;
    let shown, dy = kui::pro_rolling_value(ui, eid, val_f);
    let n = floor(max(0.0, shown) + 0.5) as i64;
    let txt = fmt_count_u8(n);
    kui_ui::text_el(ui, txt)
        .relative()
        .top(dy)
        .text_size(font_size)
        .font_medium()
        .text_color(color)
        .whitespace_nowrap()
}

struct TactileCfg {
    eid: u64 = 0,
    radius: f32 = 6.0,
    rest_bg: kgpui::Hsla = kgpui::Hsla { .. },
    hover_bg: kgpui::Hsla = kgpui::Hsla { .. },
    rest_border: kgpui::Hsla = kgpui::Hsla { .. },
    hover_border: kgpui::Hsla = kgpui::Hsla { .. },
    selected: bool = false,
    has_expanded: bool = false,
    expanded_val: bool = false,
}

// Tactile spring button matching `pro_tactile` in `pro_chrome.rs` (L2383-2576).
fn rn_tactile(
    ui: kui_ui::Ui&,
    cfg: TactileCfg,
    aria: const u8[:],
    inner: kui_ui::El,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(cfg.eid, "tact-hov"), ui.is_hovered(cfg.eid));
    let down = kui::pro_snappy(ui, eid_key(cfg.eid, "tact-prs"), ui.control_pressed(cfg.eid));
    let sel_t = kui::pro_phase(ui, eid_key(cfg.eid, "tact-sel"), cfg.selected, 0.20, 0.20);

    let bg_t = max(hov, sel_t * 0.65);
    let bdr_t = max(hov, sel_t);
    let face_bg = kui::pro_mix_color(cfg.rest_bg, cfg.hover_bg, bg_t);
    let face_bdr = kui::pro_mix_color(cfg.rest_border, cfg.hover_border, bdr_t);

    let b = ui.bounds_of(cfg.eid);
    let bw = if b.size.width > 1.0 { b.size.width } else { 120.0 };
    let bh = if b.size.height > 1.0 { b.size.height } else { 32.0 };
    let ix: f32 = if rm { 0.0 } else { clamp(bw * 0.012 * down, 0.0, 1.8) };
    let iy: f32 = if rm { 0.0 } else { clamp(bh * 0.024 * down, 0.0, 1.3) };

    var wrap = kui_ui::div(ui)
        .id_u64(cfg.eid)
        .role(kgpui::Role.Button)
        .aria_label(aria)
        .selected(cfg.selected)
        .tab_index(0)
        .relative()
        .rounded(cfg.radius)
        .cursor_pointer()
        .focus_ring(p.focus);

    if cfg.has_expanded {
        wrap = wrap.expanded(cfg.expanded_val);
    }

    if face_bg.a > 0.001 || face_bdr.a > 0.001 {
        var face = kui_ui::div(ui)
            .absolute()
            .left(ix)
            .right(ix)
            .top(iy)
            .bottom(iy)
            .rounded(max(2.0, cfg.radius - iy * 0.35));
        if face_bg.a > 0.001 {
            face = face.bg(face_bg);
        }
        if face_bdr.a > 0.001 {
            face = face.border_1().border_color(face_bdr);
        }
        if !p.dark && hov > 0.02 && down < 0.75 {
            let sh_a = 0.04 * hov * (1.0 - down);
            face = face.shadow(kui_ui::box_shadow(
                kgpui::black().opacity(sh_a),
                kui_ui::point(0.0, 1.5),
                2.0,
                0.0,
            ));
        }
        wrap = wrap.child(face);
    }

    let content_wrap = if !rm && down > 0.01 {
        inner.relative().top(0.5 * down)
    } else {
        inner.relative()
    };
    wrap.child(content_wrap)
}

// Small tactile Pro button (`28px` height) matching `pro_btn(..., small=true)` in `pro_chrome.rs`.
fn rn_pro_btn_small(
    ui: kui_ui::Ui&,
    eid: u64,
    label: const u8[:],
    has_icon: bool,
    icon: kui::ProIcon,
    style_kind: kui::ProBtnStyle,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "btn-hov"), ui.is_hovered(eid));
    let down = kui::pro_snappy(ui, eid_key(eid, "btn-prs"), ui.control_pressed(eid));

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
    let fg_base = match style_kind {
        Primary => p.on_primary,
        Danger => p.red_ink,
        Ghost => p.text,
        _ => p.ink,
    };
    let fg = if style_kind == kui::ProBtnStyle.Ghost {
        kui::pro_mix_color(fg_base, p.ink, hov * 0.85)
    } else {
        fg_base
    };
    let bdr = match style_kind {
        Primary => kgpui::transparent_black(),
        Ghost => kgpui::transparent_black(),
        Danger => p.red.opacity(0.28),
        _ => p.line_strong,
    };

    let face_bg = kui::pro_mix_color(rest_bg, hover_bg, hov);
    let b = ui.bounds_of(eid);
    let bw = if b.size.width > 1.0 { b.size.width } else { 54.0 };
    let ix: f32 = if rm { 0.0 } else { clamp(bw * 0.022 * down, 0.0, 2.2) };
    let iy: f32 = if rm { 0.0 } else { clamp(28.0 * 0.042 * down, 0.0, 1.4) };

    var face = kui_ui::div(ui)
        .absolute()
        .left(ix)
        .right(ix)
        .top(iy)
        .bottom(iy)
        .rounded(7.0);
    if face_bg.a > 0.001 {
        face = face.bg(face_bg);
    }
    if bdr.a > 0.001 {
        face = face.border_1().border_color(bdr);
    }
    if !p.dark && hov > 0.02 && down < 0.7
        && (style_kind == kui::ProBtnStyle.Primary || style_kind == kui::ProBtnStyle.Secondary)
    {
        let sh_a = 0.045 * hov * (1.0 - down);
        face = face.shadow(kui_ui::box_shadow(
            kgpui::black().opacity(sh_a),
            kui_ui::point(0.0, 1.0),
            2.0,
            0.0,
        ));
    }

    var row = kui_ui::div(ui)
        .relative()
        .flex_row()
        .items_center()
        .justify_center()
        .gap(5.0);
    if !rm && down > 0.01 {
        row = row.top(0.5 * down);
    }
    if has_icon {
        let icon_sz: f32 = 13.0 * (1.0 - (if rm { 0.0 } else { 0.05 * down }));
        row = row.child(kui::pro_icon(ui, icon, icon_sz, fg));
    }
    row = row.child(
        kui_ui::text_el(ui, label)
            .text_size(12.5)
            .font_medium()
            .text_color(fg)
            .whitespace_nowrap(),
    );

    kui_ui::div(ui)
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
        .focus_ring(p.focus)
        .child(face)
        .child(row)
}

// Square icon-only tactile button (`28x28`) matching `pro_icon_btn` in `pro_chrome.rs`.
fn rn_pro_icon_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    aria: const u8[:],
    icon: kui::ProIcon,
    side: f32,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "ibtn-hov"), ui.is_hovered(eid));
    let down = kui::pro_snappy(ui, eid_key(eid, "ibtn-prs"), ui.control_pressed(eid));
    let face_bg = kui::pro_mix_color(kgpui::transparent_black(), p.hover, hov);
    let fg = kui::pro_mix_color(p.muted, p.ink, hov * 0.75);
    let inset: f32 = if rm { 0.0 } else { 1.3 * down };
    let base_icon_px = clamp(round(side * 0.56), 12.0, 16.0);
    let icon_px = base_icon_px * (1.0 - (if rm { 0.0 } else { 0.10 * down }));

    var btn = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(aria)
        .tab_index(0)
        .relative()
        .size(side)
        .flex_none()
        .rounded(7.0)
        .flex_row()
        .items_center()
        .justify_center()
        .cursor_pointer()
        .focus_ring(p.focus);

    if face_bg.a > 0.001 {
        btn = btn.child(
            kui_ui::div(ui)
                .absolute()
                .left(inset)
                .right(inset)
                .top(inset)
                .bottom(inset)
                .rounded(7.0)
                .bg(face_bg),
        );
    }

    btn.child(kui_ui::div(ui).relative().child(kui::pro_icon(ui, icon, icon_px, fg)))
}

// --- View Sub-Builders ---

fn build_trigger_pill(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    is_open_v: bool,
    active_tasks: i64,
    running_cnt: i64,
    needs_cnt: i64,
    paused_cnt: i64,
    twinkle: f32,
    dot_pulse: f32,
    ultra_narrow: bool,
    zh: bool,
    rm: bool,
) -> kui_ui::El {
    let aria_buf = fmt_trigger_aria(running_cnt, needs_cnt, zh);

    var pill = kui_ui::div(ui)
        .h(28.0)
        .pl(10.0)
        .pr(8.0)
        .flex_row()
        .items_center()
        .gap(7.0);

    if active_tasks == 0 || (running_cnt == 0 && needs_cnt == 0 && paused_cnt == 0) {
        pill = pill
            .child(
                kui_ui::div(ui)
                    .size(8.0)
                    .flex_none()
                    .rounded_full()
                    .border_2()
                    .border_color(p.faint),
            )
            .child(
                kui_ui::text_el(ui, tr_zh(zh, "No tasks running", "暂无运行任务"))
                    .text_size(12.0)
                    .text_color(p.text)
                    .whitespace_nowrap(),
            );
    } else if running_cnt == 0 && needs_cnt == 0 && paused_cnt > 0 {
        pill = pill
            .child(
                kui_ui::div(ui)
                    .size(8.0)
                    .flex_none()
                    .rounded_full()
                    .border_2()
                    .border_color(p.faint),
            )
            .child(rn_rolling_int(ui, trig_paused_eid(base), paused_cnt, 12.0, p.ink))
            .child(
                kui_ui::text_el(ui, tr_zh(zh, "paused", "已暂停"))
                    .text_size(12.0)
                    .text_color(p.text)
                    .whitespace_nowrap(),
            );
    } else {
        if running_cnt > 0 || needs_cnt == 0 {
            var run_grp = kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(5.0)
                .child(
                    kui_ui::div(ui)
                        .size(8.0)
                        .flex_none()
                        .rounded_full()
                        .border_2()
                        .border_color(p.teal.opacity(twinkle)),
                )
                .child(rn_rolling_int(ui, trig_run_n_eid(base), running_cnt, 12.0, p.ink));
            if !(ultra_narrow && needs_cnt > 0) {
                run_grp = run_grp.child(
                    kui_ui::text_el(ui, tr_zh(zh, "running", "运行中"))
                        .text_size(12.0)
                        .text_color(p.text)
                        .whitespace_nowrap(),
                );
            }
            pill = pill.child(run_grp);
        }
        if running_cnt > 0 && needs_cnt > 0 {
            pill = pill.child(
                kui_ui::text_el(ui, "·")
                    .text_size(12.0)
                    .text_color(p.faint)
                    .whitespace_nowrap(),
            );
        }
        if needs_cnt > 0 {
            let needs_word = if needs_cnt == 1 {
                tr_zh(zh, "needs you", "待你处理")
            } else {
                tr_zh(zh, "need you", "待你处理")
            };
            var need_grp = kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(5.0)
                .child(
                    kui_ui::div(ui)
                        .size(6.0)
                        .flex_none()
                        .rounded_full()
                        .bg(p.amber.opacity(dot_pulse)),
                )
                .child(rn_rolling_int(ui, trig_need_n_eid(base), needs_cnt, 12.0, p.ink));
            if !(ultra_narrow && running_cnt > 0) {
                need_grp = need_grp.child(
                    kui_ui::text_el(ui, needs_word)
                        .text_size(12.0)
                        .text_color(p.text)
                        .whitespace_nowrap(),
                );
            }
            pill = pill.child(need_grp);
        }
    }

    let pill_inner = pill.child(kui::pro_icon(
        ui,
        if is_open_v { kui::ProIcon.ChevronUp } else { kui::ProIcon.ChevronDown },
        12.0,
        p.muted,
    ));

    let t_cfg = TactileCfg {
        eid: trig_eid(base),
        radius: 6.0,
        rest_bg: p.card,
        hover_bg: p.chip_hover,
        rest_border: p.line_strong,
        hover_border: p.line_strong,
        selected: is_open_v,
        has_expanded: true,
        expanded_val: is_open_v,
    };

    rn_tactile(ui, t_cfg, aria_buf, pill_inner, p, rm)
        .flex_none()
        .shadow(rn_card_shadow(p.dark))
}

fn build_sub_steps_col(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    task: const RunningTask&,
) -> kui_ui::El {
    var col = kui_ui::div(ui)
        .w_full()
        .pl(34.0)
        .pr(10.0)
        .pb(8.0)
        .flex_col()
        .gap(4.0);

    var si: i64 = 0;
    while si < task.sub_steps.len {
        let is_done = task.state == RunningTaskState.Done || si < task.done;
        let is_cur = !is_done && si == task.done;
        let lead_mark = if is_done {
            kui::pro_check_draw(ui, sub_chk_eid(base, task.id, si), true, 12.0, false, p.teal)
        } else {
            let dot_c = if is_cur {
                if task.state == RunningTaskState.NeedsYou { p.amber } else { p.blue }
            } else {
                p.faint
            };
            kui_ui::div(ui)
                .size(12.0)
                .flex_none()
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui_ui::div(ui).size(5.0).rounded_full().bg(dot_c))
        };
        let txt_c = if is_cur { p.ink } else if is_done { p.muted } else { p.faint };
        col = col.child(
            kui_ui::div(ui)
                .w_full()
                .min_w_0()
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(lead_mark)
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .child(
                            kui_ui::text_el(ui, task.sub_steps[si])
                                .w_full()
                                .text_size(11.5)
                                .text_color(txt_c)
                                .whitespace_nowrap()
                                .truncate(),
                        ),
                ),
        );
        si += 1;
    }
    col
}

fn build_task_row(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    task: const RunningTask&,
    pct: f32,
    done_draw: bool,
    is_exp: bool,
    is_hi: bool,
    zh: bool,
    rm: bool,
) -> kui_ui::El {
    let ring_color = match task.state {
        Done => p.blue,
        NeedsYou => p.amber,
        Paused => p.muted,
        Running => if pct < 0.35 { p.orange } else { p.teal },
    };

    let right_action = match task.state {
        Running => {
            let ratio_s = fmt_ratio(task.done, task.total);
            let pause_aria = fmt_prefix_title("Pause ", task.title);
            kui_ui::div(ui)
                .flex_none()
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(
                    kui_ui::text_el(ui, ratio_s)
                        .text_size(12.0)
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                )
                .child(rn_pro_icon_btn(
                    ui,
                    pause_btn_eid(base, task.id),
                    pause_aria,
                    kui::ProIcon.Pause,
                    28.0,
                    p,
                    rm,
                ))
        },
        Paused => {
            let resume_aria = fmt_prefix_title("Resume ", task.title);
            kui_ui::div(ui)
                .flex_none()
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(
                    kui_ui::text_el(ui, tr_zh(zh, "Paused", "已暂停"))
                        .text_size(12.0)
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                )
                .child(rn_pro_icon_btn(
                    ui,
                    resume_btn_eid(base, task.id),
                    resume_aria,
                    kui::ProIcon.Play,
                    28.0,
                    p,
                    rm,
                ))
        },
        NeedsYou => {
            kui_ui::div(ui)
                .flex_none()
                .flex_row()
                .items_center()
                .gap(6.0)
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
                            kui_ui::text_el(ui, tr_zh(zh, "Needs you", "待确认"))
                                .text_size(11.0)
                                .font_medium()
                                .text_color(p.amber_ink)
                                .whitespace_nowrap(),
                        ),
                )
                .child(rn_pro_btn_small(
                    ui,
                    open_btn_eid(base, task.id),
                    tr_zh(zh, "Open", "打开"),
                    false,
                    kui::ProIcon.Check,
                    kui::ProBtnStyle.Secondary,
                    p,
                    rm,
                ))
        },
        Done => {
            let ratio_s = fmt_ratio(task.total, task.total);
            kui_ui::div(ui)
                .flex_none()
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(
                    kui_ui::text_el(ui, ratio_s)
                        .text_size(12.0)
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                )
                .child(
                    kui_ui::div(ui)
                        .size(28.0)
                        .flex_none()
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .child(kui::pro_check_draw(
                            ui,
                            done_chk_eid(base, task.id),
                            done_draw,
                            14.0,
                            false,
                            p.blue,
                        )),
                )
        },
    };

    let step_key = kui_ui::eid_hash(task.step) as! i64;
    let step_el = kui::pro_view_transition(
        ui,
        step_tx_eid(base, task.id),
        step_key,
        kui_ui::text_el(ui, task.step)
            .w_full()
            .text_size(12.0)
            .text_color(p.muted)
            .whitespace_nowrap()
            .truncate(),
    ).min_w_0();

    let row_inner = kui_ui::div(ui)
        .w_full()
        .h(52.0)
        .pl(9.0)
        .pr(4.0)
        .flex_row()
        .items_center()
        .gap(10.0)
        .child(kui::pro_progress_ring(ui, pct, 15.0, ring_color, 2.2))
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .flex_col()
                .child(
                    kui_ui::text_el(ui, task.title)
                        .w_full()
                        .text_size(13.0)
                        .font_medium()
                        .text_color(if task.state == RunningTaskState.Done { p.text } else { p.ink })
                        .whitespace_nowrap()
                        .truncate(),
                )
                .child(step_el),
        );

    let row_aria = fmt_pair_colon(task.title, task.step);
    let row_cfg = TactileCfg {
        eid: row_eid(base, task.id),
        radius: 6.0,
        rest_bg: kgpui::transparent_black(),
        hover_bg: p.hover,
        rest_border: kgpui::transparent_black(),
        hover_border: kgpui::transparent_black(),
        selected: is_exp || is_hi,
        has_expanded: task.sub_steps.len > 0,
        expanded_val: is_exp,
    };
    let row_tactile = rn_tactile(ui, row_cfg, row_aria, row_inner, p, rm)
        .flex_1()
        .min_w_0();

    var outer = kui_ui::div(ui)
        .id_u64(row_wrap_eid(base, task.id))
        .w_full()
        .flex_none()
        .rounded(7.0)
        .bg(if is_hi { p.hover } else { kgpui::transparent_black() })
        .flex_col()
        .child(
            kui_ui::div(ui)
                .w_full()
                .pr(6.0)
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(row_tactile)
                .child(right_action),
        );

    let fold_open = is_exp && task.sub_steps.len > 0;
    let fold_amt = kui::pro_phase(ui, sub_fold_phase_eid(base, task.id), fold_open, 0.24, 0.24);
    if fold_open || fold_amt > 0.002 {
        let sub_col = build_sub_steps_col(ui, p, base, task);
        let sub_fold = kui::pro_fold(ui, sub_fold_eid(base, task.id), fold_amt, 78.0, sub_col);
        outer = outer.child(sub_fold);
    }

    outer
}

fn build_popover(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    m: const RunningNow&,
    ring_pcts: const f32[:],
    done_draws: const bool[:],
    pop_w: f32,
    zh: bool,
    rm: bool,
) -> kui_ui::El {
    // Bidirectional `pro_popover_presence` (`0.20s` enter / `0.15s` leave + `5px` vertical settle)
    let pres_amt = kui::pro_phase(ui, popover_pres_eid(base), m.open, 0.20, 0.15);
    if !m.open && pres_amt <= 0.003 {
        return kui_ui::div(ui);
    }

    let show_count: i64 = if m.empty { 0 } else { m.tasks.len };
    var any_done = false;
    var check_i: i64 = 0;
    while check_i < show_count {
        if m.tasks[check_i].state == RunningTaskState.Done {
            any_done = true;
            break;
        }
        check_i += 1;
    }

    let head_lbl = tr_zh(zh, "BACKGROUND TASKS", "后台智能体任务");
    let count_s = fmt_count_u8(show_count);
    let empty_copy = tr_zh(zh, "No background tasks right now.", "当前没有后台运行中的任务。");
    let open_all_lbl = tr_zh(zh, "Open Tasks", "打开全部任务");
    let reset_lbl = tr_zh(zh, "Reset", "重置");

    var header = kui_ui::div(ui)
        .w_full()
        .h(28.0)
        .px_pad(8.0)
        .flex_row()
        .items_center()
        .gap(6.0)
        .child(
            kui_ui::text_el(ui, head_lbl)
                .text_size(10.0)
                .font_medium()
                .text_color(p.muted)
                .whitespace_nowrap(),
        )
        .child(
            kui_ui::text_el(ui, count_s)
                .text_size(10.0)
                .font_medium()
                .text_color(p.faint)
                .whitespace_nowrap(),
        );

    // Reset button ONLY shown when `any_done` (1:1 Rust L912)
    if any_done {
        header = header
            .child(kui_ui::div(ui).flex_1())
            .child(rn_pro_btn_small(
                ui,
                reset_btn_eid(base),
                reset_lbl,
                true,
                kui::ProIcon.Refresh,
                kui::ProBtnStyle.Ghost,
                p,
                rm,
            ));
    }

    let list_body = if show_count == 0 {
        kui_ui::div(ui)
            .w_full()
            .px_pad(10.0)
            .py_pad(16.0)
            .child(
                kui_ui::text_el(ui, empty_copy)
                    .text_size(12.0)
                    .text_color(p.muted),
            )
    } else {
        var scroll_col = kui_ui::div(ui)
            .id_u64(list_scroll_eid(base))
            .w_full()
            .max_h(TASK_LIST_MAX_H)
            .overflow_y_scroll()
            .flex_col();

        var r_idx: i64 = 0;
        while r_idx < show_count {
            let pct = if r_idx < ring_pcts.len { ring_pcts[r_idx] } else { progress(m.tasks[r_idx]) };
            let d_draw = if r_idx < done_draws.len { done_draws[r_idx] } else { true };
            let is_exp = m.has_expanded_task && bytes_eq(m.expanded_task_id, m.tasks[r_idx].id);
            let is_hi = m.has_highlighted_row && m.highlighted_row == r_idx;
            scroll_col = scroll_col.child(build_task_row(
                ui,
                p,
                base,
                m.tasks[r_idx],
                pct,
                d_draw,
                is_exp,
                is_hi,
                zh,
                rm,
            ));
            r_idx += 1;
        }
        scroll_col
    };

    let open_all_inner = kui_ui::div(ui)
        .w_full()
        .h(32.0)
        .px_pad(9.0)
        .flex_row()
        .items_center()
        .gap(8.0)
        .child(kui::pro_icon(ui, kui::ProIcon.Tasks, 14.0, p.muted))
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .child(
                    kui_ui::text_el(ui, open_all_lbl)
                        .w_full()
                        .text_size(13.0)
                        .text_color(p.ink)
                        .whitespace_nowrap()
                        .truncate(),
                ),
        )
        .child(kui::pro_icon(ui, kui::ProIcon.ChevronRight, 12.0, p.muted));

    let open_all_cfg = TactileCfg {
        eid: open_all_eid(base),
        radius: 6.0,
        rest_bg: kgpui::transparent_black(),
        hover_bg: p.hover,
        rest_border: kgpui::transparent_black(),
        hover_border: kgpui::transparent_black(),
        selected: false,
        has_expanded: false,
        expanded_val: false,
    };
    let open_all_btn = rn_tactile(ui, open_all_cfg, open_all_lbl, open_all_inner, p, rm).w_full();

    let panel = kui_ui::div(ui)
        .id_u64(popover_panel_eid(base))
        .mt(6.0)
        .w(pop_w)
        .p(4.0)
        .rounded(10.0)
        .bg(if p.dark { kui_ui::rgb(0x1c1c1f) } else { p.card })
        .border_1()
        .border_color(p.line_strong)
        .shadow_lg()
        .flex_col()
        .child(header)
        .child(list_body)
        .child(
            kui_ui::div(ui)
                .w_full()
                .mt(4.0)
                .pt(4.0)
                .border_t_1()
                .border_color(p.line)
                .child(open_all_btn),
        );

    let dy: f32 = if rm { 0.0 } else { 5.0 * (1.0 - pres_amt) };
    kui_ui::div(ui)
        .relative()
        .top(dy)
        .opacity(pres_amt)
        .child(panel)
}

fn build_header_chrome_body(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    m: const RunningNow&,
    stage_min_h: f32,
    trigger_pill: kui_ui::El,
    popover: kui_ui::El,
    zh: bool,
) -> kui_ui::El {
    let ws_name: const u8[:] = if m.workspace_name.len > 0 { m.workspace_name } else { "Kense" };
    let pg_label: const u8[:] = if m.page_name.len == 0 || bytes_eq(m.page_name, "Agents") {
        tr_zh(zh, "Agents", "智能体")
    } else {
        m.page_name
    };

    let header_bar = kui_ui::div(ui)
        .id_u64(header_bar_eid(base))
        .w_full()
        .h(48.0)
        .px_pad(14.0)
        .rounded(10.0)
        .bg(if p.dark { kui_ui::rgb(0x18181b) } else { p.subtle })
        .border_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .justify_between()
        .gap(12.0)
        .child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(8.0)
                .min_w_0()
                .child(
                    kui_ui::div(ui)
                        .size(18.0)
                        .flex_none()
                        .rounded(5.0)
                        .bg(p.strong)
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .child(
                            kui_ui::text_el(ui, "K")
                                .text_size(10.5)
                                .font_bold()
                                .text_color(p.card),
                        ),
                )
                .child(
                    kui_ui::div(ui)
                        .flex_row()
                        .items_center()
                        .gap(6.0)
                        .min_w_0()
                        .overflow_hidden()
                        .child(
                            kui_ui::text_el(ui, ws_name)
                                .text_size(13.0)
                                .text_color(p.muted)
                                .whitespace_nowrap(),
                        )
                        .child(
                            kui_ui::text_el(ui, "/")
                                .text_size(13.0)
                                .text_color(p.faint)
                                .whitespace_nowrap(),
                        )
                        .child(
                            kui_ui::text_el(ui, pg_label)
                                .text_size(13.0)
                                .font_medium()
                                .text_color(p.ink)
                                .whitespace_nowrap()
                                .truncate(),
                        ),
                ),
        )
        .child(trigger_pill);

    var pop_row = kui_ui::div(ui).w_full().flex_row();
    if m.align == RunningNowAlign.End {
        pop_row = pop_row.justify_end();
    } else {
        pop_row = pop_row.justify_start();
    }
    pop_row = pop_row.child(popover);

    kui_ui::div(ui)
        .id_u64(stage_box_eid(base))
        .w_full()
        .max_w(DEFAULT_WIDTH)
        .min_h(stage_min_h)
        .flex_col()
        .child(header_bar)
        .child(pop_row)
}

// --- Primary Render Entry Point ---

fn render(m: RunningNow&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = is_zh(ui);
    let base = root_eid(m.id);
    let now = kui_ui::now_secs();

    if !m.has_clock_init || now < m.started_at_secs || now < m.last_tick_secs {
        m.started_at_secs = now;
        m.last_tick_secs = now;
        m.has_clock_init = true;
    }

    // 1. Responsive width sensing (1:1 Rust `measured_width` & `ultra_narrow < 380.0`)
    let same_vp = m.last_viewport_w > 0.5 && abs(m.last_viewport_w - ui.viewport_w) < 0.5;
    m.last_viewport_w = ui.viewport_w;
    let meas_w = ui.bounds_of(base).size.width;
    let width: f32 = if same_vp && meas_w > 10.0 {
        min(meas_w, if ui.viewport_w > 10.0 { ui.viewport_w } else { meas_w })
    } else if ui.viewport_w > 10.0 {
        ui.viewport_w
    } else {
        m.measured_width
    };
    if abs(width - m.measured_width) > 1.0 {
        m.measured_width = width;
        ui.request_animation_frame();
    }
    let ultra_narrow = m.measured_width < ULTRA_NARROW_BP;

    // 2. Loading skeleton state (1:1 Rust L412-425)
    if m.loading {
        if !rm {
            ui.request_animation_frame();
        }
        let max_bar_w = max(80.0, m.measured_width - 16.0);
        return kui_ui::div(ui)
            .id_u64(base)
            .role(kgpui::Role.Region)
            .aria_label(tr_zh(zh, "Running now status", "正在运行的后台任务"))
            .w_full()
            .min_w_0()
            .flex_col()
            .items_end()
            .gap(8.0)
            .child(kui::pro_skeleton_bar_shimmer(ui, min(196.0, max_bar_w), 28.0, 6.0, 0.15))
            .child(kui::pro_skeleton_bar_shimmer(ui, min(340.0, max_bar_w), 240.0, 10.0, 0.45));
    }

    // 3. Process click & keyboard interactions before computing live summary counts
    handle_interactions(m, ui, base, zh);

    // 4. Gentle live step tick every 4.2s when `live_tick == true` (NEVER gated by `!rm` — 1:1 Rust L428-435)
    let pre_running_cnt, pre_needs_cnt, _ = summary_counts(m);
    if !m.empty && pre_running_cnt > 0 && (!rm || m.live_tick) {
        ui.request_animation_frame();
        if m.live_tick && (now - m.last_tick_secs) >= LIVE_TICK_SECS {
            m.last_tick_secs = now;
            advance_one_live_step(m, now, rm);
        }
    } else if !m.empty && pre_needs_cnt > 0 && !rm {
        ui.request_animation_frame();
    }

    // 5. Recompute counts & twinkle/dot pulses
    let running_cnt, needs_cnt, paused_cnt = summary_counts(m);
    let active_tasks: i64 = if m.empty { 0 } else { m.tasks.len };
    let phase_s: f32 = max(0.0, (now - m.started_at_secs) as f32);
    let twinkle: f32 = if !m.empty && running_cnt > 0 && !rm {
        0.55 + 0.45 * abs(sin(phase_s * 3.2))
    } else {
        1.0
    };
    let dot_pulse: f32 = if !m.empty && needs_cnt > 0 && !rm {
        0.62 + 0.38 * abs(cos(phase_s * 3.8))
    } else {
        1.0
    };

    // 6. Empty standalone state (`empty && !header_chrome && !open`, 1:1 Rust L1117-1129)
    if m.empty && !m.header_chrome && !m.open {
        return kui_ui::div(ui)
            .id_u64(base)
            .role(kgpui::Role.Region)
            .aria_label(tr_zh(zh, "Running now status", "正在运行的后台任务"))
            .w_full()
            .min_w_0()
            .child(kui::pro_empty_state(
                ui,
                kui::ProIcon.Activity,
                tr_zh(zh, "No tasks running", "暂无运行任务"),
                tr_zh(
                    zh,
                    "Background agent jobs appear here.",
                    "后台智能体作业将汇总在此。",
                ),
            ));
    }

    // 7. Pre-sample `0.34s` spring progress rings and completion check clocks for every task
    var ring_pcts: f32[..24] = [];
    ring_pcts.resize(m.tasks.len, 0.0);
    var done_draws: bool[..24] = [];
    done_draws.resize(m.tasks.len, false);
    var ti: i64 = 0;
    while ti < m.tasks.len {
        let sp_pct = kui_ui::clamp01(kui::pro_spring_f32(
            ui,
            ring_eid(base, m.tasks[ti].id),
            progress(m.tasks[ti]),
            0.34,
        ));
        ring_pcts[ti] = sp_pct;
        var draw_ok = false;
        if m.tasks[ti].state == RunningTaskState.Done {
            if rm {
                draw_ok = true;
            } else {
                let c_idx = find_done_clock_idx(m, m.tasks[ti].id);
                if c_idx >= 0 {
                    let clk_age, moving = m.done_clocks[c_idx].clock.time(0.28, rm);
                    if moving { ui.request_animation_frame(); }
                    draw_ok = clk_age > 0.012;
                } else {
                    draw_ok = true;
                }
            }
        }
        done_draws[ti] = draw_ok;
        ti += 1;
    }

    // 8. Stage height spring (`rn-stage-h`: `404.0 <-> 64.0`, `0.22s`)
    let stage_min_h = kui::pro_spring_f32(
        ui,
        stage_h_eid(base),
        if m.open { 404.0 } else { 64.0 },
        0.22,
    );

    // 9. Build Trigger Pill & Popover
    let trigger_pill = build_trigger_pill(
        ui,
        p,
        base,
        m.open,
        active_tasks,
        running_cnt,
        needs_cnt,
        paused_cnt,
        twinkle,
        dot_pulse,
        ultra_narrow,
        zh,
        rm,
    );

    let pop_w = clamp(m.measured_width - 24.0, POPOVER_MIN_W, POPOVER_MAX_W);
    let popover = build_popover(ui, p, base, m, ring_pcts, done_draws, pop_w, zh, rm);

    let body = if m.header_chrome {
        build_header_chrome_body(ui, p, base, m, stage_min_h, trigger_pill, popover, zh)
    } else {
        var col = kui_ui::div(ui).flex_col();
        if m.align == RunningNowAlign.End {
            col = col.items_end();
        } else {
            col = col.items_start();
        }
        col.child(trigger_pill).child(popover)
    };

    // 10. Root region + overlay timed toast (expires cleanly under `rm`)
    var root = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Region)
        .aria_label(tr_zh(zh, "Running now status", "正在运行的后台任务"))
        .relative()
        .w_full()
        .min_w_0()
        .flex_row()
        .justify_center()
        .child(body);

    if m.has_toast && m.toast_msg.len > 0 {
        let toast_el = kui::pro_timed_toast(ui, toast_eid(base), m.toast_timer, m.toast_msg).overlay();
        let hover_on_toast = m.toast_timer.hover_start >= 0.0;
        let toast_age = max(0.0, (if hover_on_toast { m.toast_timer.hover_start } else { now }) - m.toast_timer.started - m.toast_timer.paused);
        if toast_age >= TOAST_LIFETIME_SECS {
            m.has_toast = false;
        } else {
            root = root.child(toast_el);
        }
    }

    root
}

// Backwards-compatible alternate argument-order overload.
fn render(ui: kui_ui::Ui&, m: RunningNow&) -> kui_ui::El {
    render(m, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: RunningNow[16] = [RunningNow {}; 16];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("running-now"); }
    var out: u8[..48] = [];
    format(out, "running-now-", slot);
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
