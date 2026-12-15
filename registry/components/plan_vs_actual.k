// PlanVsActual — Planned-vs-actual Gantt timeline for an autonomous agent run with live
// overrun shift, ETA projection, interactive hover spotlight, dependency elbow connectors,
// time-scrubber crosshair, and expandable step variance inspector.
// 1:1 source-level, visual, layout, motion, responsive, keyboard, ARIA, and interaction pure-K port of upstream KUI:
//   - registry/src/components/plan_vs_actual.rs (commit 1bc549e)
//   - apps/story/src/extra_story/affect_pro.rs (L1269-1279)

namespace kui_plan_vs_actual;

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

const PANEL_MAX_W: f32 = 756.0;
const ROW_H: f32 = 32.0;
const BAR_H: f32 = 14.0;
const AXIS_H: f32 = 30.0;
const FOOT_H: f32 = 40.0;
const NAME_COL_W: f32 = 204.0;
const TAU_F32: f32 = 6.28318530718;
const FRAC_PI_2_F32: f32 = 1.57079632679;
const FRAC_PI_4_F32: f32 = 0.78539816339;

const MAX_STEPS: i64 = 24;
const MAX_DEPS_PER_STEP: i64 = 12;
const MAX_DEP_EDGES: i64 = 48;
const MAX_EVENTS: i64 = 16;

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:plan_vs_actual:slot0",  "demo:plan_vs_actual:slot1",
    "demo:plan_vs_actual:slot2",  "demo:plan_vs_actual:slot3",
    "demo:plan_vs_actual:slot4",  "demo:plan_vs_actual:slot5",
    "demo:plan_vs_actual:slot6",  "demo:plan_vs_actual:slot7",
    "demo:plan_vs_actual:slot8",  "demo:plan_vs_actual:slot9",
    "demo:plan_vs_actual:slot10", "demo:plan_vs_actual:slot11",
    "demo:plan_vs_actual:slot12", "demo:plan_vs_actual:slot13",
    "demo:plan_vs_actual:slot14", "demo:plan_vs_actual:slot15",
];

// --- ElementId Helpers (matching `pro_eid(&self.id, ...)` in plan_vs_actual.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn eid_pair(base: u64, prefix: const u8[:], key: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_child(base, prefix), key)
}

fn root_eid(id_str: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id_str.len > 0 { id_str } else { "plan-vs-actual" })
}

fn card_eid(base: u64) -> u64 { eid_key(base, "pva-card") }
fn cost_act_eid(base: u64) -> u64 { eid_key(base, "pva-cost-act") }
fn verdict_eid(base: u64) -> u64 { eid_key(base, "pva-verdict") }
fn axis_range_eid(base: u64) -> u64 { eid_key(base, "axis-range") }
fn axis_ticks_eid(base: u64) -> u64 { eid_key(base, "pva-axis-ticks") }
fn scrub_badge_eid(base: u64) -> u64 { eid_key(base, "pva-scrub-badge") }
fn scrub_alpha_eid(base: u64) -> u64 { eid_key(base, "pva-scrub-a") }
fn dep_alpha_eid(base: u64) -> u64 { eid_key(base, "pva-dep-a") }
fn rows_box_eid(base: u64) -> u64 { eid_key(base, "pva-rows-box") }
fn plan_frac_eid(base: u64) -> u64 { eid_key(base, "pva-plan-f") }
fn eta_frac_eid(base: u64) -> u64 { eid_key(base, "pva-eta-f") }
fn insp_fold_eid(base: u64) -> u64 { eid_key(base, "pva-insp-fold") }
fn insp_fold_phase_eid(base: u64) -> u64 { eid_key(base, "pva-insp-fold-p") }
fn insp_pop_phase_eid(base: u64) -> u64 { eid_key(base, "pva-insp-pop-p") }
fn insp_chk_eid(base: u64) -> u64 { eid_key(base, "pva-insp-chk") }
fn replay_eid(base: u64) -> u64 { eid_key(base, "pva-replay") }

fn row_eid(base: u64, step_id: const u8[:]) -> u64 { eid_pair(base, "pva-row", step_id) }
fn row_lit_eid(base: u64, step_id: const u8[:]) -> u64 { eid_pair(base, "pva-lit", step_id) }
fn row_hov_eid(base: u64, step_id: const u8[:]) -> u64 { eid_pair(base, "pva-hov", step_id) }
fn bar_s_eid(base: u64, step_id: const u8[:]) -> u64 { eid_pair(base, "bar-s", step_id) }
fn bar_bw_eid(base: u64, step_id: const u8[:]) -> u64 { eid_pair(base, "bar-bw", step_id) }
fn bar_ow_eid(base: u64, step_id: const u8[:]) -> u64 { eid_pair(base, "bar-ow", step_id) }
fn chk_eid(base: u64, step_id: const u8[:]) -> u64 { eid_pair(base, "pva-chk", step_id) }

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

fn pva_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.055), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

// Format milliseconds into `m:ss` axis and bar notation (`0:42`, `2:55`).
fn format_plan_ms(ms: i64) -> u8[..16] {
    let clamped = max(0, ms);
    let secs = clamped / 1000;
    let mins = secs / 60;
    let rem = secs % 60;
    var out: u8[..16] = [];
    if rem < 10 {
        format(out, mins, ":0", rem);
    } else {
        format(out, mins, ":", rem);
    }
    out
}

fn format_signed_delta_secs(delta_ms: i64) -> u8[..16] {
    let secs = delta_ms / 1000;
    var out: u8[..16] = [];
    if secs > 0 {
        format(out, "+", secs, "s");
    } else {
        format(out, "−", -secs, "s");
    }
    out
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

// --- Public Data Types & Builders (1:1 Rust Parity) ---

// Execution state derived from a `PlanStep`'s `start_ms` and `end_ms` timestamps relative to `now_ms`.
enum PlanStepStatus {
    Done,
    Running,
    Waiting,
}

// One step in `PlanVsActual` ordered after any steps it depends on.
struct PlanStep {
    id: u8[..48] = [],
    title: u8[..96] = [],
    has_title_zh: bool = false,
    title_zh: u8[..96] = [],
    plan_ms: i64 = 0,
    deps: u8[..48][..12] = [],
    has_start_ms: bool = false,
    start_ms: i64 = 0,
    has_end_ms: bool = false,
    end_ms: i64 = 0,
    has_icon: bool = false,
    icon: u8[..32] = [],
    planned_cost: f64 = 0.12,
    has_actual_cost: bool = false,
    actual_cost: f64 = 0.0,
}

fn step_new(id: const u8[:], title: const u8[:], plan_ms: i64) -> PlanStep {
    PlanStep {
        id: buf48(id),
        title: buf96(title),
        plan_ms: max(0, plan_ms),
        planned_cost: 0.12,
        ..
    }
}

// Rust-style overloaded constructor `PlanStep::new(id, title, plan_ms)`.
fn new(id: const u8[:], title: const u8[:], plan_ms: i64) -> PlanStep {
    step_new(id, title, plan_ms)
}

fn with_title_zh(step: PlanStep, zh: const u8[:]) -> PlanStep {
    var out = step;
    out.title_zh = buf96(zh);
    out.has_title_zh = zh.len > 0;
    out
}

fn with_dep(step: PlanStep, dep_id: const u8[:]) -> PlanStep {
    var out = step;
    if dep_id.len > 0 && out.deps.len < MAX_DEPS_PER_STEP {
        out.deps.push(buf48(dep_id));
    }
    out
}

fn copy_deps_str_into(dst: u8[..48][..12]&, src: const (const u8[:])[:]) {
    dst.resize(0);
    var idx: i64 = 0;
    while idx < src.len && dst.len < MAX_DEPS_PER_STEP {
        if src[idx].len > 0 {
            dst.push(buf48(src[idx]));
        }
        idx += 1;
    }
}

fn copy_deps_buf_into(dst: u8[..48][..12]&, src: const u8[..48][:]) {
    dst.resize(0);
    var idx: i64 = 0;
    while idx < src.len && dst.len < MAX_DEPS_PER_STEP {
        if src[idx].len > 0 {
            dst.push(src[idx]);
        }
        idx += 1;
    }
}

fn with_deps(step: PlanStep, deps: const (const u8[:])[:]) -> PlanStep {
    var out = step;
    copy_deps_str_into(out.deps, deps);
    out
}

fn with_deps(step: PlanStep, deps: const u8[..48][:]) -> PlanStep {
    var out = step;
    copy_deps_buf_into(out.deps, deps);
    out
}

// Set actual start and optional finish timestamps (ms from run start). Pass `< 0` for `None`.
fn with_actual(step: PlanStep, start_ms: i64, end_ms: i64) -> PlanStep {
    var out = step;
    out.has_start_ms = start_ms >= 0;
    out.start_ms = if start_ms >= 0 { start_ms } else { 0 };
    out.has_end_ms = end_ms >= 0;
    out.end_ms = if end_ms >= 0 { end_ms } else { 0 };
    out
}

fn with_actual(step: PlanStep, has_start: bool, start_ms: i64, has_end: bool, end_ms: i64) -> PlanStep {
    var out = step;
    out.has_start_ms = has_start;
    out.start_ms = if has_start { max(0, start_ms) } else { 0 };
    out.has_end_ms = has_end;
    out.end_ms = if has_end { max(0, end_ms) } else { 0 };
    out
}

fn with_icon(step: PlanStep, icon: const u8[:]) -> PlanStep {
    var out = step;
    out.icon = buf32(icon);
    out.has_icon = icon.len > 0;
    out
}

// Set planned and optional actual dollar costs. Pass `actual < 0.0` for `None`.
fn with_costs(step: PlanStep, planned: f64, actual: f64) -> PlanStep {
    var out = step;
    out.planned_cost = max(0.0, planned);
    out.has_actual_cost = actual >= 0.0;
    out.actual_cost = if actual >= 0.0 { actual } else { 0.0 };
    out
}

fn with_costs(step: PlanStep, planned: f64, has_actual: bool, actual: f64) -> PlanStep {
    var out = step;
    out.planned_cost = max(0.0, planned);
    out.has_actual_cost = has_actual;
    out.actual_cost = if has_actual { max(0.0, actual) } else { 0.0 };
    out
}

fn step_display_title(step: const PlanStep&, zh: bool) -> u8[..96] {
    if zh && step.has_title_zh {
        return step.title_zh;
    }
    step.title
}

// Typed events emitted by `PlanVsActual` (1:1 Rust `PlanVsActualEvent`).
enum PlanVsActualEvent {
    FocusStep { has_step_id: bool, step_id: u8[..48] },
    ReplayStarted,
}

// --- Schedule Computation (1:1 Rust `compute_schedule`) ---

struct ComputedStepSchedule {
    status: PlanStepStatus = PlanStepStatus.Waiting,
    plan_start_ms: i64 = 0,
    plan_end_ms: i64 = 0,
    actual_start_ms: i64 = 0,
    actual_end_ms: i64 = 0,
    base_dur_ms: i64 = 0,
    over_dur_ms: i64 = 0,
    delta_ms: i64 = 0,
}

struct ComputedPlanSchedule {
    rows: ComputedStepSchedule[..24] = [],
    planned_finish_ms: i64 = 0,
    projected_finish_ms: i64 = 0,
    axis_range_ms: i64 = 60000,
    any_running: bool = false,
}

struct DepEdge {
    from_i: i64 = 0,
    to_i: i64 = 0,
}

fn find_step_index_before(steps: const PlanStep[:], target_id: const u8[:], limit_idx: i64) -> i64 {
    var idx: i64 = 0;
    while idx < limit_idx && idx < steps.len {
        if bytes_eq(steps[idx].id, target_id) {
            return idx;
        }
        idx += 1;
    }
    -1
}

fn step_has_dep(step: const PlanStep&, dep_id: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < step.deps.len {
        if bytes_eq(step.deps[idx], dep_id) {
            return true;
        }
        idx += 1;
    }
    false
}

fn compute_step_dep_bounds(
    steps: const PlanStep[:],
    rows: const ComputedStepSchedule[:],
    step_idx: i64,
) -> i64, i64 {
    var plan_start: i64 = 0;
    var dep_expected_end: i64 = 0;
    let deps_cnt = steps[step_idx].deps.len;
    var d_idx: i64 = 0;
    while d_idx < deps_cnt {
        let di = find_step_index_before(steps, steps[step_idx].deps[d_idx], step_idx);
        if di >= 0 && di < rows.len {
            let dr = rows[di];
            if dr.plan_end_ms > plan_start {
                plan_start = dr.plan_end_ms;
            }
            var dep_end = dr.actual_end_ms;
            if dr.status == PlanStepStatus.Running {
                let min_end = dr.actual_start_ms + steps[di].plan_ms;
                if min_end > dep_end {
                    dep_end = min_end;
                }
            }
            if dep_end > dep_expected_end {
                dep_expected_end = dep_end;
            }
        }
        d_idx += 1;
    }
    return plan_start, dep_expected_end;
}

// Compute planned windows, actual/running bars, overrun slices, downstream forecast shifts, and finish markers.
fn compute_schedule(steps: const PlanStep[:], now_ms_in: i64) -> ComputedPlanSchedule {
    let now_ms = max(0, now_ms_in);
    var out = ComputedPlanSchedule {
        rows: [],
        planned_finish_ms: 0,
        projected_finish_ms: 0,
        axis_range_ms: 60000,
        any_running: false,
    };
    if steps.len == 0 {
        return out;
    }

    var idx: i64 = 0;
    while idx < steps.len && out.rows.len < MAX_STEPS {
        let step = steps[idx];
        let plan_start, dep_expected_end = compute_step_dep_bounds(steps, out.rows, idx);
        let plan_end = plan_start + step.plan_ms;
        if plan_end > out.planned_finish_ms {
            out.planned_finish_ms = plan_end;
        }

        let s_reached = step.has_start_ms && step.start_ms <= now_ms;
        let e_reached = step.has_end_ms && step.end_ms <= now_ms;

        var status = PlanStepStatus.Waiting;
        var actual_start: i64 = 0;
        var actual_end: i64 = 0;
        var base_dur: i64 = step.plan_ms;
        var over_dur: i64 = 0;
        var delta_ms: i64 = 0;

        if s_reached && e_reached {
            status = PlanStepStatus.Done;
            actual_start = step.start_ms;
            actual_end = step.end_ms;
            let dur = max(0, actual_end - actual_start);
            base_dur = min(dur, step.plan_ms);
            over_dur = max(0, dur - step.plan_ms);
            delta_ms = dur - step.plan_ms;
        } else if s_reached {
            status = PlanStepStatus.Running;
            actual_start = step.start_ms;
            actual_end = now_ms;
            let elapsed = max(0, now_ms - actual_start);
            base_dur = min(elapsed, step.plan_ms);
            over_dur = max(0, elapsed - step.plan_ms);
            delta_ms = if over_dur > 0 { over_dur } else { 0 };
            out.any_running = true;
        } else {
            status = PlanStepStatus.Waiting;
            actual_start = max(dep_expected_end, now_ms);
            actual_end = actual_start + step.plan_ms;
            base_dur = step.plan_ms;
            over_dur = 0;
            delta_ms = 0;
        }

        var row_proj = actual_end;
        if status == PlanStepStatus.Running {
            let min_proj = actual_start + step.plan_ms;
            if min_proj > row_proj {
                row_proj = min_proj;
            }
        }
        if row_proj > out.projected_finish_ms {
            out.projected_finish_ms = row_proj;
        }

        out.rows.push(ComputedStepSchedule {
            status: status,
            plan_start_ms: plan_start,
            plan_end_ms: plan_end,
            actual_start_ms: actual_start,
            actual_end_ms: actual_end,
            base_dur_ms: base_dur,
            over_dur_ms: over_dur,
            delta_ms: delta_ms,
        });
        idx += 1;
    }

    let max_fin = max(out.planned_finish_ms, out.projected_finish_ms);
    let raw_max = max(max_fin, now_ms) + 20000;
    let ticks = max(2, (raw_max + 29999) / 30000);
    out.axis_range_ms = ticks * 30000;
    out
}

fn compute_timeline_cap_ms(steps: const PlanStep[:], base_now_ms: i64) -> i64 {
    if steps.len == 0 {
        return max(208000, base_now_ms);
    }
    var max_end: i64 = 0;
    var plan_sum: i64 = 0;
    var idx: i64 = 0;
    while idx < steps.len {
        let st = steps[idx];
        plan_sum += st.plan_ms;
        if st.has_end_ms && st.end_ms > max_end {
            max_end = st.end_ms;
        }
        if st.has_start_ms {
            let est = st.start_ms + st.plan_ms;
            if est > max_end {
                max_end = est;
            }
        }
        idx += 1;
    }
    if max_end <= 0 {
        max_end = plan_sum;
    }
    max(max_end + 2000, base_now_ms)
}

fn default_pricing_plan_steps() -> PlanStep[..24] {
    var list: PlanStep[..24] = [];
    list.push(
        step_new("brief", "Read the brief", 20000)
            .with_title_zh("阅读需求简报")
            .with_icon("slack")
            .with_actual(0, 16000)
            .with_costs(0.06, 0.05),
    );
    list.push(
        step_new("copy", "Draft the copy", 40000)
            .with_title_zh("起草页面文案")
            .with_dep("brief")
            .with_icon("notion")
            .with_actual(16000, 52000)
            .with_costs(0.14, 0.12),
    );
    list.push(
        step_new("layout", "Build the layout", 60000)
            .with_title_zh("构建响应式布局")
            .with_dep("brief")
            .with_icon("figma")
            .with_actual(16000, 98000)
            .with_costs(0.24, 0.33),
    );
    list.push(
        step_new("tests", "Write the tests", 30000)
            .with_title_zh("编写单元测试")
            .with_dep("copy")
            .with_icon("github")
            .with_actual(52000, 84000)
            .with_costs(0.15, 0.16),
    );
    list.push(
        step_new("stripe", "Wire up Stripe", 45000)
            .with_title_zh("接入 Stripe 支付")
            .with_dep("layout")
            .with_icon("stripe")
            .with_actual(98000, 160000)
            .with_costs(0.22, 0.29),
    );
    list.push(
        step_new("fix", "Run tests and fix", 35000)
            .with_title_zh("执行测试并修复")
            .with_dep("tests")
            .with_dep("stripe")
            .with_icon("github")
            .with_actual(160000, 192000)
            .with_costs(0.15, 0.14),
    );
    list.push(
        step_new("pr", "Open the pull request", 15000)
            .with_title_zh("发起合并请求")
            .with_dep("fix")
            .with_icon("github")
            .with_actual(192000, 206000)
            .with_costs(0.07, 0.07),
    );
    list
}

fn copy_steps_into(dst: PlanStep[..24]&, src: const PlanStep[:]) {
    dst.resize(0);
    var idx: i64 = 0;
    while idx < src.len && dst.len < MAX_STEPS {
        dst.push(src[idx]);
        idx += 1;
    }
}

fn copy_edges_into(dst: DepEdge[..48]&, src: const DepEdge[:]) {
    dst.resize(0);
    var idx: i64 = 0;
    while idx < src.len && dst.len < MAX_DEP_EDGES {
        dst.push(src[idx]);
        idx += 1;
    }
}

// --- Main Component State (`PlanVsActual`, 1:1 Rust Parity) ---

struct PlanVsActual {
    id_str: u8[..48] = [],
    has_title: bool = false,
    title: u8[..96] = [],
    has_task: bool = false,
    task: u8[..128] = [],
    steps: PlanStep[..24] = [],
    initial_now_ms: i64 = 149000,
    base_now_ms: i64 = 149000,
    live: bool = true,
    replay_mode: bool = false,
    has_active_step: bool = false,
    active_step_idx: i64 = -1,
    has_hover_step: bool = false,
    hover_step_idx: i64 = -1,
    has_kbd_step: bool = false,
    kbd_step_idx: i64 = -1,
    has_open_step: bool = false,
    open_step_idx: i64 = -1,
    last_open_step_idx: i64 = -1,
    focused_idx: i64 = -1,
    scrubber_active: bool = false,
    scrubber_frac: f32 = 0.5,
    scrubber_slide: kui_ui::Slide = kui_ui::slide_snappy(0.5),
    last_dep_edges: DepEdge[..48] = [],
    started_at_secs: f64 = -1.0,
    loading: bool = false,
    empty: bool = false,
    measured_card_w: f32 = 756.0,
    measured_track_w: f32 = 504.0,
    last_viewport_w: f32 = 0.0,
    event_log: PlanVsActualEvent[..16] = [],
}

fn push_event(pva: PlanVsActual&, ev: PlanVsActualEvent) {
    if pva.event_log.len >= MAX_EVENTS {
        var idx: i64 = 1;
        while idx < pva.event_log.len {
            pva.event_log[idx - 1] = pva.event_log[idx];
            idx += 1;
        }
        pva.event_log.resize(MAX_EVENTS - 1);
    }
    pva.event_log.push(ev);
}

fn new(id_name: const u8[:]) -> PlanVsActual {
    PlanVsActual {
        id_str: buf48(if id_name.len > 0 { id_name } else { "plan-vs-actual" }),
        has_title: false,
        title: [],
        has_task: true,
        task: buf128("Ship the pricing page"),
        steps: default_pricing_plan_steps(),
        initial_now_ms: 149000,
        base_now_ms: 149000,
        live: true,
        replay_mode: false,
        scrubber_slide: kui_ui::slide_snappy(0.5),
        started_at_secs: kui_ui::now_secs(),
        ..
    }
}

fn with_title(pva: PlanVsActual, title: const u8[:]) -> PlanVsActual {
    var out = pva;
    out.title = buf96(title);
    out.has_title = title.len > 0;
    out
}

fn with_task(pva: PlanVsActual, task: const u8[:]) -> PlanVsActual {
    var out = pva;
    out.task = buf128(task);
    out.has_task = task.len > 0;
    out
}

fn with_steps(pva: PlanVsActual, steps: const PlanStep[:]) -> PlanVsActual {
    var out = pva;
    copy_steps_into(out.steps, steps);
    out.has_active_step = false;
    out.active_step_idx = -1;
    out.has_hover_step = false;
    out.hover_step_idx = -1;
    out.has_kbd_step = false;
    out.kbd_step_idx = -1;
    out.has_open_step = false;
    out.open_step_idx = -1;
    out.last_open_step_idx = -1;
    out.last_dep_edges.resize(0);
    out
}

fn with_now(pva: PlanVsActual, now_ms: i64) -> PlanVsActual {
    var out = pva;
    let clamped = max(0, now_ms);
    out.initial_now_ms = clamped;
    out.base_now_ms = clamped;
    out.replay_mode = false;
    out.started_at_secs = kui_ui::now_secs();
    out
}

fn with_live(pva: PlanVsActual, live: bool) -> PlanVsActual {
    var out = pva;
    out.live = live;
    out
}

fn with_loading(pva: PlanVsActual, loading: bool) -> PlanVsActual {
    var out = pva;
    out.loading = loading;
    out
}

fn with_empty(pva: PlanVsActual, empty: bool) -> PlanVsActual {
    var out = pva;
    out.empty = empty;
    out
}

// Current simulated `now_ms` timestamp (1:1 Rust `PlanVsActual::current_now_ms`).
fn current_now_ms(pva: const PlanVsActual&, reduced: bool) -> i64 {
    let now = kui_ui::now_secs();
    let elapsed_s: f32 = if pva.started_at_secs >= 0.0 && now >= pva.started_at_secs {
        (now - pva.started_at_secs) as f32
    } else {
        0.0
    };
    let cap = compute_timeline_cap_ms(pva.steps, pva.base_now_ms);
    if pva.replay_mode && !reduced {
        let speed: f32 = if cap > 208000 { max(21000.0, (cap as f32) / 10.0) } else { 21000.0 };
        let ms: i64 = (elapsed_s * speed) as i64;
        return max(0, min(ms, cap));
    }
    if pva.live && !reduced {
        let extra: i64 = (elapsed_s * 1800.0) as i64;
        return max(0, min(pva.base_now_ms + extra, cap));
    }
    max(0, pva.base_now_ms)
}

// Replay the entire plan-vs-actual timeline from `0:00` (1:1 Rust `PlanVsActual::replay`).
fn replay(pva: PlanVsActual&) {
    pva.replay_mode = true;
    pva.live = true;
    pva.started_at_secs = kui_ui::now_secs();
    push_event(pva, PlanVsActualEvent.ReplayStarted);
}

fn events(pva: const PlanVsActual&) -> const PlanVsActualEvent[:] {
    pva.event_log
}

fn drain_events(pva: PlanVsActual&) -> PlanVsActualEvent[..16] {
    var out: PlanVsActualEvent[..16] = [];
    var idx: i64 = 0;
    while idx < pva.event_log.len {
        out.push(pva.event_log[idx]);
        idx += 1;
    }
    pva.event_log.resize(0);
    out
}

fn steps(pva: const PlanVsActual&) -> const PlanStep[:] {
    pva.steps
}

// --- Aggregate, Spotlight & Interaction Helpers (`libtcc -O2` safe: dynamic slices + `while`) ---

fn compute_cost_rollups(steps: const PlanStep[:], rows: const ComputedStepSchedule[:]) -> f64, f64 {
    var planned_sum: f64 = 0.0;
    var actual_sum: f64 = 0.0;
    var idx: i64 = 0;
    while idx < steps.len {
        let st = steps[idx];
        planned_sum += st.planned_cost;
        if idx < rows.len {
            let row_s = rows[idx];
            if row_s.status == PlanStepStatus.Done {
                actual_sum += if st.has_actual_cost { st.actual_cost } else { st.planned_cost };
            } else if row_s.status == PlanStepStatus.Running {
                let dur = max(0, row_s.actual_end_ms - row_s.actual_start_ms) as f64;
                let den = max(1, st.plan_ms) as f64;
                let frac = min(1.35, max(0.0, dur / den));
                actual_sum += st.planned_cost * frac;
            }
        }
        idx += 1;
    }
    return planned_sum, actual_sum;
}

fn compute_spotlight(
    steps: const PlanStep[:],
    focus_target: i64,
    lit_out: bool[..24]&,
    edges_out: DepEdge[..48]&,
) {
    lit_out.resize(0);
    edges_out.resize(0);
    let has_focus = focus_target >= 0 && focus_target < steps.len;
    var idx: i64 = 0;
    while idx < steps.len && lit_out.len < MAX_STEPS {
        lit_out.push(!has_focus);
        idx += 1;
    }
    if !has_focus {
        return;
    }
    lit_out[focus_target] = true;
    let focus_step = steps[focus_target];
    idx = 0;
    while idx < steps.len {
        if idx < focus_target && step_has_dep(focus_step, steps[idx].id) {
            lit_out[idx] = true;
            if edges_out.len < MAX_DEP_EDGES {
                edges_out.push(DepEdge { from_i: idx, to_i: focus_target });
            }
        }
        if idx > focus_target && step_has_dep(steps[idx], focus_step.id) {
            lit_out[idx] = true;
            if edges_out.len < MAX_DEP_EDGES {
                edges_out.push(DepEdge { from_i: focus_target, to_i: idx });
            }
        }
        idx += 1;
    }
}

fn find_clicked_row_idx(steps: const PlanStep[:], ui: const kui_ui::Ui&, base: u64) -> i64 {
    var idx: i64 = 0;
    while idx < steps.len {
        if ui.was_clicked(row_eid(base, steps[idx].id)) {
            return idx;
        }
        idx += 1;
    }
    -1
}

fn find_focused_row_idx(steps: const PlanStep[:], ui: const kui_ui::Ui&, base: u64) -> i64 {
    var idx: i64 = 0;
    while idx < steps.len {
        if ui.is_focused(row_eid(base, steps[idx].id)) {
            return idx;
        }
        idx += 1;
    }
    -1
}

fn find_hovered_row_idx(steps: const PlanStep[:], ui: const kui_ui::Ui&, base: u64) -> i64 {
    var idx: i64 = 0;
    while idx < steps.len {
        if ui.is_hovered(row_eid(base, steps[idx].id)) {
            return idx;
        }
        idx += 1;
    }
    -1
}

fn format_deps_csv(deps: const u8[..48][:], zh: bool) -> u8[..160] {
    var out: u8[..160] = [];
    if deps.len == 0 {
        out.append(if zh { "根步骤" } else { "Root step" });
        return out;
    }
    var idx: i64 = 0;
    while idx < deps.len {
        if idx > 0 {
            if out.len + 2 <= 160 { out.append(", "); }
        }
        let avail = 160 - out.len;
        if avail > 0 {
            let take = utf8_clip(deps[idx], avail);
            if take > 0 { out.append(deps[idx][0..take]); }
        }
        idx += 1;
    }
    out
}

// --- Vector & Canvas Drawing Helpers ---

fn header_gantt_icon(ui: kui_ui::Ui&, side: f32, color: kgpui::Hsla) -> kui_ui::El {
    let sc = side / 16.0;
    var dl = kui_ui::DrawList { .. };
    let bh = max(1.5, 3.0 * sc);
    let rad = bh * 0.5;

    var p0 = kui_ui::PathBuilder { .. };
    p0.add_rounded_rect(1.5 * sc, 2.5 * sc, 7.0 * sc, bh, rad, rad);
    p0.fill_into(dl, color);

    var p1 = kui_ui::PathBuilder { .. };
    p1.add_rounded_rect(5.0 * sc, 6.5 * sc, 8.0 * sc, bh, rad, rad);
    p1.fill_into(dl, color.opacity(0.62));

    var p2 = kui_ui::PathBuilder { .. };
    p2.add_rounded_rect(8.5 * sc, 10.5 * sc, 6.0 * sc, bh, rad, rad);
    p2.fill_into(dl, color.opacity(0.34));

    kui_ui::canvas_el(ui, side, side, dl.vertices).flex_none()
}

fn draw_dashed_ghost_rect(dl: kui_ui::DrawList&, x0: f32, y0: f32, w: f32, h: f32, col: kgpui::Hsla) {
    if w <= 2.0 || h <= 2.0 { return; }
    let dash: f32 = 3.5;
    let step: f32 = 6.3;
    var sx = x0;
    while sx < x0 + w {
        let ex = min(sx + dash, x0 + w);
        if ex > sx {
            var pb_t = kui_ui::PathBuilder { .. };
            pb_t.move_to(kui_ui::point(sx, y0 + 0.5));
            pb_t.line_to(kui_ui::point(ex, y0 + 0.5));
            pb_t.stroke_into(dl, 1.0, col, false);

            var pb_b = kui_ui::PathBuilder { .. };
            pb_b.move_to(kui_ui::point(sx, y0 + h - 0.5));
            pb_b.line_to(kui_ui::point(ex, y0 + h - 0.5));
            pb_b.stroke_into(dl, 1.0, col, false);
        }
        sx += step;
    }
    var pb_l = kui_ui::PathBuilder { .. };
    pb_l.move_to(kui_ui::point(x0 + 0.5, y0 + 1.5));
    pb_l.line_to(kui_ui::point(x0 + 0.5, y0 + h - 1.5));
    pb_l.stroke_into(dl, 1.0, col, false);

    var pb_r = kui_ui::PathBuilder { .. };
    pb_r.move_to(kui_ui::point(x0 + w - 0.5, y0 + 1.5));
    pb_r.line_to(kui_ui::point(x0 + w - 0.5, y0 + h - 1.5));
    pb_r.stroke_into(dl, 1.0, col, false);
}

fn render_status_glyph(
    ui: kui_ui::Ui&,
    base: u64,
    step_id: const u8[:],
    st: PlanStepStatus,
    accent: kgpui::Hsla,
    green_ink: kgpui::Hsla,
    faint: kgpui::Hsla,
    spin_angle: f32,
) -> kui_ui::El {
    if st == PlanStepStatus.Done {
        return kui::pro_check_draw(ui, chk_eid(base, step_id), true, 14.0, false, green_ink);
    }
    var dl = kui_ui::DrawList { .. };
    if st == PlanStepStatus.Running {
        var trk = kui_ui::PathBuilder { .. };
        trk.add_circle(7.0, 7.0, 5.0, 20);
        trk.stroke_into(dl, 1.5, accent.opacity(0.24), true);

        var arc = kui_ui::PathBuilder { .. };
        arc.add_arc(7.0, 7.0, 5.0, spin_angle, spin_angle + TAU_F32 * 0.28, 10);
        arc.stroke_into(dl, 1.55, accent, false);
        return kui_ui::canvas_el(ui, 14.0, 14.0, dl.vertices).flex_none();
    }
    // Waiting dashed ring (7 segments matching Rust L1305)
    var d_idx: i64 = 0;
    while d_idx < 7 {
        let a0 = (d_idx / 7.0) * TAU_F32;
        let a1 = a0 + (TAU_F32 / 7.0) * 0.52;
        var seg = kui_ui::PathBuilder { .. };
        seg.move_to(kui_ui::point(7.0 + 4.5 * cos(a0), 7.0 + 4.5 * sin(a0)));
        seg.line_to(kui_ui::point(7.0 + 4.5 * cos(a1), 7.0 + 4.5 * sin(a1)));
        seg.stroke_into(dl, 1.25, faint, false);
        d_idx += 1;
    }
    kui_ui::canvas_el(ui, 14.0, 14.0, dl.vertices).flex_none()
}

// --- Rolling USD Helper & Tactile Replay Button ---

fn rolling_usd2_el(
    ui: kui_ui::Ui&,
    eid: u64,
    value: f64,
    size_px: f32,
    color: kgpui::Hsla,
) -> kui_ui::El {
    let shown, dy = kui::pro_rolling_value(ui, eid, value);
    let buf = format_usd_2(shown);
    kui_ui::text_el(ui, buf)
        .relative()
        .top(dy)
        .text_size(size_px)
        .font_medium()
        .text_color(color)
        .whitespace_nowrap()
}

fn pva_tactile_replay(
    ui: kui_ui::Ui&,
    eid: u64,
    aria: const u8[:],
    label: const u8[:],
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "hov"), ui.is_hovered(eid));
    let down = kui::pro_snappy(ui, eid_key(eid, "prs"), ui.control_pressed(eid));
    let face_bg = kui::pro_mix_color(kgpui::transparent_black(), p.hover, hov);
    let face_bdr = kui::pro_mix_color(kgpui::transparent_black(), p.line, hov);
    let ix: f32 = if rm { 0.0 } else { min(1.5, 1.0 * down) };
    let iy: f32 = if rm { 0.0 } else { min(1.1, 0.7 * down) };

    let inner = kui_ui::div(ui)
        .relative()
        .top(if rm { 0.0 } else { 0.5 * down })
        .h(24.0)
        .px_pad(8.0)
        .flex_none()
        .flex_row()
        .items_center()
        .gap(4.0)
        .child(kui::pro_icon(ui, kui::ProIcon.Refresh, 11.5, p.muted))
        .child(
            kui_ui::text_el(ui, label)
                .text_size(11.5)
                .text_color(p.muted)
                .whitespace_nowrap(),
        );

    var wrap = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(aria)
        .tab_index(0)
        .relative()
        .flex_none()
        .rounded(6.0)
        .cursor_pointer()
        .focus_ring(p.focus);

    if face_bg.a > 0.001 || face_bdr.a > 0.001 {
        var face = kui_ui::div(ui)
            .absolute()
            .top(iy)
            .left(ix)
            .right(ix)
            .bottom(iy)
            .rounded(max(2.0, 6.0 - iy * 0.4))
            .bg(face_bg);
        if face_bdr.a > 0.001 {
            face = face.border_1().border_color(face_bdr);
        }
        wrap = wrap.child(face);
    }

    wrap.child(inner)
}

// --- Sub-Builders (`libtcc -O2` safe: dynamic slices + `while`) ---

fn build_header(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    heading_str: const u8[:],
    task_str: const u8[:],
    shown_elapsed: i64,
    planned_finish_ms: i64,
    actual_cost_sum: f64,
    planned_cost_sum: f64,
    finish_diff_secs: i64,
    verdict_bg: kgpui::Hsla,
    verdict_fg: kgpui::Hsla,
    verdict_text: const u8[:],
    accent: kgpui::Hsla,
    over_ink: kgpui::Hsla,
    pad_x: f32,
    narrow: bool,
) -> kui_ui::El {
    var time_plan_buf: u8[..24] = [];
    format(time_plan_buf, "/ ", format_plan_ms(planned_finish_ms));
    var cost_plan_buf: u8[..24] = [];
    format(cost_plan_buf, "/ ", format_usd_2(planned_cost_sum));

    let time_metric = kui_ui::div(ui)
        .flex_row()
        .items_center()
        .gap(5.0)
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "Time", "耗时"))
                .text_size(12.0)
                .text_color(p.muted)
                .whitespace_nowrap(),
        )
        .child(
            kui_ui::text_el(ui, format_plan_ms(shown_elapsed))
                .text_size(12.0)
                .font_medium()
                .text_color(if finish_diff_secs > 2 { over_ink } else { p.ink })
                .whitespace_nowrap(),
        )
        .child(
            kui_ui::text_el(ui, time_plan_buf)
                .text_size(12.0)
                .text_color(p.muted)
                .whitespace_nowrap(),
        );

    let cost_metric = kui_ui::div(ui)
        .flex_row()
        .items_center()
        .gap(5.0)
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "Cost", "成本"))
                .text_size(12.0)
                .text_color(p.muted)
                .whitespace_nowrap(),
        )
        .child(rolling_usd2_el(
            ui,
            cost_act_eid(base),
            actual_cost_sum,
            12.0,
            if actual_cost_sum > planned_cost_sum + 0.02 { over_ink } else { p.ink },
        ))
        .child(
            kui_ui::text_el(ui, cost_plan_buf)
                .text_size(12.0)
                .text_color(p.muted)
                .whitespace_nowrap(),
        );

    let verdict_pill = kui_ui::div(ui)
        .min_w(76.0)
        .h(22.0)
        .px_pad(8.0)
        .flex_none()
        .rounded(6.0)
        .bg(verdict_bg)
        .flex_row()
        .items_center()
        .justify_center()
        .child(kui::pro_swap_label(
            ui,
            verdict_eid(base),
            verdict_text,
            12.0,
            verdict_fg,
            true,
        ));

    if narrow {
        return kui_ui::div(ui)
            .w_full()
            .px_pad(pad_x)
            .py_pad(10.0)
            .border_b_1()
            .border_color(p.line)
            .flex_col()
            .gap(8.0)
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .min_w_0()
                    .flex_row()
                    .items_center()
                    .gap(8.0)
                    .child(header_gantt_icon(ui, 16.0, accent))
                    .child(
                        kui_ui::text_el(ui, heading_str)
                            .flex_none()
                            .text_size(13.0)
                            .font_medium()
                            .text_color(p.strong)
                            .whitespace_nowrap(),
                    )
                    .child(
                        kui_ui::div(ui)
                            .flex_1()
                            .min_w_0()
                            .overflow_hidden()
                            .child(
                                kui_ui::text_el(ui, task_str)
                                    .text_size(12.5)
                                    .text_color(p.muted)
                                    .truncate(),
                            ),
                    )
                    .child(verdict_pill),
            )
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .flex_row()
                    .flex_wrap()
                    .items_center()
                    .gap(12.0)
                    .child(time_metric)
                    .child(cost_metric),
            );
    }

    kui_ui::div(ui)
        .w_full()
        .px_pad(pad_x)
        .py_pad(12.0)
        .border_b_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .gap(8.0)
        .child(header_gantt_icon(ui, 16.0, accent))
        .child(
            kui_ui::text_el(ui, heading_str)
                .flex_none()
                .text_size(13.0)
                .font_medium()
                .text_color(p.strong)
                .whitespace_nowrap(),
        )
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .overflow_hidden()
                .child(
                    kui_ui::text_el(ui, task_str)
                        .text_size(13.0)
                        .text_color(p.muted)
                        .truncate(),
                ),
        )
        .child(
            kui_ui::div(ui)
                .flex_none()
                .flex_row()
                .items_center()
                .gap(14.0)
                .mr(4.0)
                .child(time_metric)
                .child(cost_metric),
        )
        .child(verdict_pill)
}

fn build_loading_skeleton_rows(
    ui: kui_ui::Ui&,
    phase: f32,
    card_w: f32,
    name_col_w: f32,
    pad_x: f32,
) -> kui_ui::El {
    var skel = kui_ui::div(ui)
        .w_full()
        .p(pad_x)
        .flex_col()
        .gap(8.0);
    let left_w = min(160.0, max(64.0, name_col_w - 8.0));
    let max_right = max(48.0, card_w - 2.0 * pad_x - left_w - 16.0);
    var idx: i64 = 0;
    while idx < 5 {
        let p_off = phase + idx * 0.1;
        let rw = min(180.0 + idx * 30.0, max_right);
        skel = skel.child(
            kui_ui::div(ui)
                .w_full()
                .h(26.0)
                .flex_row()
                .items_center()
                .gap(16.0)
                .child(kui::pro_skeleton_bar_shimmer(ui, left_w, 12.0, 4.0, p_off).flex_none())
                .child(kui::pro_skeleton_bar_shimmer(ui, rw, 14.0, 4.0, p_off).flex_none()),
        );
        idx += 1;
    }
    skel
}

fn build_empty_body(ui: kui_ui::Ui&, p: kui::ProPalette) -> kui_ui::El {
    kui_ui::div(ui)
        .w_full()
        .px_pad(24.0)
        .py_pad(32.0)
        .flex_col()
        .items_center()
        .justify_center()
        .gap(10.0)
        .child(
            kui_ui::div(ui)
                .size(40.0)
                .rounded(10.0)
                .bg(p.subtle)
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui::pro_icon(ui, kui::ProIcon.Tasks, 20.0, p.muted)),
        )
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "No planned steps", "暂无计划步骤"))
                .text_size(14.0)
                .font_medium()
                .text_color(p.ink)
                .text_center(),
        )
        .child(
            kui_ui::div(ui)
                .w_full()
                .max_w(340.0)
                .child(
                    kui_ui::text_el(
                        ui,
                        kui::tr(
                            ui,
                            "Supply steps with planned durations to compare execution against the baseline plan.",
                            "提供包含预计耗时的步骤后，即可在此对比计划基准与实际执行进度。",
                        ),
                    )
                        .text_size(13.0)
                        .line_height(19.0)
                        .text_color(p.muted)
                        .text_center(),
                ),
        )
}

fn build_axis_bar(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    axis_range_ms: i64,
    smooth_range_ms: f32,
    track_w: f32,
    name_col_w: f32,
    pad_x: f32,
    col_gap: f32,
    scrub_x: f32,
    scrub_alpha: f32,
    card_bg: kgpui::Hsla,
) -> kui_ui::El {
    let tick_count = max(1, axis_range_ms / 30000);
    let spacing_px = (30000.0 / smooth_range_ms) * track_w;
    let tick_stride: i64 = if spacing_px < 36.0 { 2 } else { 1 };

    var axis_ticks = kui_ui::div(ui)
        .id_u64(axis_ticks_eid(base))
        .flex_1()
        .min_w_0()
        .h_full()
        .relative()
        .overflow_hidden();

    var tick_i: i64 = 1;
    while tick_i <= tick_count {
        if tick_stride == 1 || (tick_i % tick_stride) == 0 {
            let ms = tick_i * 30000;
            let frac = kui_ui::clamp01(ms / smooth_range_ms);
            let tick_x = frac * track_w + 5.0;
            if frac <= 0.96 && tick_x + 30.0 <= track_w {
                axis_ticks = axis_ticks.child(
                    kui_ui::div(ui)
                        .absolute()
                        .left(tick_x)
                        .top(7.0)
                        .child(
                            kui_ui::text_el(ui, format_plan_ms(ms))
                                .text_size(11.5)
                                .line_height(16.0)
                                .text_color(p.muted)
                                .whitespace_nowrap(),
                        ),
                );
            }
        }
        tick_i += 1;
    }

    if scrub_alpha > 0.01 {
        let scrub_ms: i64 = floor((scrub_x * smooth_range_ms) as f64 + 0.5) as i64;
        let pill_x = kui_ui::clampf(scrub_x * track_w - 19.0, 0.0, max(0.0, track_w - 44.0));
        axis_ticks = axis_ticks.child(
            kui_ui::div(ui)
                .id_u64(scrub_badge_eid(base))
                .absolute()
                .left(pill_x)
                .top(5.0)
                .h(19.0)
                .px_pad(6.0)
                .rounded(5.0)
                .bg(card_bg)
                .border_1()
                .border_color(p.line_strong)
                .opacity(scrub_alpha)
                .flex_row()
                .items_center()
                .child(
                    kui_ui::text_el(ui, format_plan_ms(scrub_ms))
                        .text_size(11.0)
                        .font_medium()
                        .text_color(p.ink)
                        .whitespace_nowrap(),
                ),
        );
    }

    kui_ui::div(ui)
        .w_full()
        .h(AXIS_H)
        .px_pad(pad_x)
        .border_b_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .gap(col_gap)
        .child(
            kui_ui::div(ui)
                .w(name_col_w)
                .flex_none()
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "STEP", "执行步骤"))
                        .text_size(10.5)
                        .font_medium()
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                ),
        )
        .child(axis_ticks)
}

fn build_track_overlay(
    ui: kui_ui::Ui&,
    rows: const ComputedStepSchedule[:],
    dep_edges: const DepEdge[:],
    axis_range_ms: i64,
    planned_finish_ms: i64,
    projected_finish_ms: i64,
    now_ms: i64,
    show_now: bool,
    smooth_range_ms: f32,
    track_w: f32,
    rows_total_h: f32,
    left_offset: f32,
    scrub_x: f32,
    scrub_alpha: f32,
    dep_alpha: f32,
    card_bg: kgpui::Hsla,
    grid_c: kgpui::Hsla,
    late_gap_bg: kgpui::Hsla,
    early_gap_bg: kgpui::Hsla,
    ghost_c: kgpui::Hsla,
    over_edge: kgpui::Hsla,
    green_c: kgpui::Hsla,
    scrub_line_c: kgpui::Hsla,
    now_line_c: kgpui::Hsla,
    accent: kgpui::Hsla,
    link_c: kgpui::Hsla,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    if track_w <= 4.0 || rows_total_h <= 4.0 {
        return kui_ui::canvas_el(ui, max(1.0, track_w), max(1.0, rows_total_h), dl.vertices)
            .absolute()
            .top(0.0)
            .left(left_offset);
    }

    // 1. 30s vertical hairlines
    let tick_count = max(1, axis_range_ms / 30000);
    var tick_i: i64 = 1;
    while tick_i <= tick_count {
        let frac = kui_ui::clamp01((tick_i * 30000) / smooth_range_ms);
        if frac < 0.995 {
            let gx = frac * track_w;
            var vl = kui_ui::PathBuilder { .. };
            vl.move_to(kui_ui::point(gx, 0.0));
            vl.line_to(kui_ui::point(gx, rows_total_h));
            vl.stroke_into(dl, 1.0, grid_c, false);
        }
        tick_i += 1;
    }

    // 2. Tinted gap between Planned finish and Projected finish (`ETA`)
    let plan_x = kui_ui::clamp01(planned_finish_ms / smooth_range_ms) * track_w;
    let eta_x = kui_ui::clamp01(projected_finish_ms / smooth_range_ms) * track_w;
    if abs(eta_x - plan_x) > 2.0 {
        let x_left = min(plan_x, eta_x);
        let w_gap = abs(eta_x - plan_x);
        let gap_c = if eta_x > plan_x { late_gap_bg } else { early_gap_bg };
        var gb = kui_ui::PathBuilder { .. };
        gb.add_rect(x_left, 0.0, w_gap, rows_total_h);
        gb.fill_into(dl, gap_c);
    }

    // 3. Planned finish vertical dashed line
    var dy: f32 = 0.0;
    while dy < rows_total_h {
        let dy1 = min(dy + 3.0, rows_total_h);
        var dp = kui_ui::PathBuilder { .. };
        dp.move_to(kui_ui::point(plan_x, dy));
        dp.line_to(kui_ui::point(plan_x, dy1));
        dp.stroke_into(dl, 1.0, ghost_c, false);
        dy += 5.5;
    }

    // 4. Projected ETA solid vertical line
    if abs(eta_x - plan_x) > 2.0 {
        let eta_c = if eta_x > plan_x { over_edge } else { green_c.opacity(0.50) };
        var ep = kui_ui::PathBuilder { .. };
        ep.move_to(kui_ui::point(eta_x, 0.0));
        ep.line_to(kui_ui::point(eta_x, rows_total_h));
        ep.stroke_into(dl, 1.2, eta_c, false);
    }

    // 5. Smooth `Slide::snappy` time-scrubber crosshair on hover
    if scrub_alpha > 0.01 {
        let sx = scrub_x * track_w;
        var spb = kui_ui::PathBuilder { .. };
        spb.move_to(kui_ui::point(sx, 0.0));
        spb.line_to(kui_ui::point(sx, rows_total_h));
        spb.stroke_into(dl, 1.0, scrub_line_c.opacity(scrub_line_c.a * scrub_alpha), false);
    }

    // 6. Live `now` cursor line + top halo dot
    if show_now {
        let nx = kui_ui::clamp01(now_ms / smooth_range_ms) * track_w;
        var nl = kui_ui::PathBuilder { .. };
        nl.move_to(kui_ui::point(nx, 0.0));
        nl.line_to(kui_ui::point(nx, rows_total_h));
        nl.stroke_into(dl, 1.1, now_line_c, false);

        var nd = kui_ui::PathBuilder { .. };
        nd.add_circle(nx, 2.5, 2.5, 12);
        nd.fill_into(dl, accent);
    }

    // 7. Dependency elbow links on hover/focus (`from_row -> to_row`) with BOTH hollow start-square AND filled end-square anchors
    if dep_alpha > 0.01 && dep_edges.len > 0 {
        let lc = link_c.opacity(link_c.a * dep_alpha);
        let hollow_fill = card_bg.opacity(dep_alpha);
        var edge_i: i64 = 0;
        while edge_i < dep_edges.len {
            let edge = dep_edges[edge_i];
            if edge.from_i >= 0 && edge.from_i < rows.len && edge.to_i >= 0 && edge.to_i < rows.len {
                let r_from = rows[edge.from_i];
                let r_to = rows[edge.to_i];
                let a1_x = kui_ui::clamp01(r_from.actual_end_ms / smooth_range_ms) * track_w;
                let b0_x = kui_ui::clamp01(r_to.actual_start_ms / smooth_range_ms) * track_w;
                let start_x = max(2.0, min(a1_x, b0_x - 6.0));
                let start_y = edge.from_i * ROW_H + ROW_H * 0.5 + BAR_H * 0.5;
                let end_y = edge.to_i * ROW_H + ROW_H * 0.5;
                let end_x = max(b0_x, start_x + 4.0);

                var link = kui_ui::PathBuilder { .. };
                link.move_to(kui_ui::point(start_x, start_y));
                link.line_to(kui_ui::point(start_x, end_y));
                link.line_to(kui_ui::point(end_x, end_y));
                link.stroke_into(dl, 1.15, lc, false);

                // Hollow start-square anchor (`4.4x4.4`, r=1, `card_bg` fill + `1px` `lc` border)
                var sq_start = kui_ui::PathBuilder { .. };
                sq_start.add_rounded_rect(start_x - 2.2, start_y - 2.2, 4.4, 4.4, 1.0, 1.0);
                sq_start.fill_into(dl, hollow_fill);
                sq_start.stroke_into(dl, 1.0, lc, true);

                // Filled end-square anchor (`4.4x4.4`, r=1, solid `lc` fill)
                var sq_end = kui_ui::PathBuilder { .. };
                sq_end.add_rounded_rect(end_x - 2.2, end_y - 2.2, 4.4, 4.4, 1.0, 1.0);
                sq_end.fill_into(dl, lc);
            }
            edge_i += 1;
        }
    }

    kui_ui::canvas_el(ui, track_w, rows_total_h, dl.vertices)
        .absolute()
        .top(0.0)
        .left(left_offset)
}

fn build_single_row(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    step: const PlanStep&,
    row_s: ComputedStepSchedule,
    is_lit: bool,
    is_focused: bool,
    is_open: bool,
    smooth_range_ms: f32,
    track_w: f32,
    name_col_w: f32,
    pad_x: f32,
    col_gap: f32,
    spin_angle: f32,
    card_bg: kgpui::Hsla,
    accent: kgpui::Hsla,
    ghost_c: kgpui::Hsla,
    actual_bg: kgpui::Hsla,
    actual_edge: kgpui::Hsla,
    over_bg: kgpui::Hsla,
    over_edge: kgpui::Hsla,
    over_ink: kgpui::Hsla,
    forecast_bg: kgpui::Hsla,
    forecast_edge: kgpui::Hsla,
    zh: bool,
) -> kui_ui::El {
    let row_lit_alpha = kui::pro_spring_f32(ui, row_lit_eid(base, step.id), if is_lit { 1.0 } else { 0.42 }, 0.22);
    let hov_amt = kui::pro_spring_f32(ui, row_hov_eid(base, step.id), if is_focused { 1.0 } else { 0.0 }, 0.18);

    let smooth_actual_start = kui::pro_spring_f32(ui, bar_s_eid(base, step.id), row_s.actual_start_ms, 0.32);
    let smooth_base_dur = kui::pro_spring_f32(ui, bar_bw_eid(base, step.id), row_s.base_dur_ms, 0.28);
    let smooth_over_dur = kui::pro_spring_f32(ui, bar_ow_eid(base, step.id), row_s.over_dur_ms, 0.28);

    let ghost_left = kui_ui::clamp01(row_s.plan_start_ms / smooth_range_ms);
    let ghost_w_f = kui_ui::clampf(step.plan_ms / smooth_range_ms, 0.008, max(0.008, 1.0 - ghost_left));
    let ghost_x = ghost_left * track_w;
    let ghost_w = max(3.0, min(ghost_w_f * track_w, max(3.0, track_w - ghost_x)));

    let act_left = kui_ui::clamp01(smooth_actual_start / smooth_range_ms);
    let base_w_f = kui_ui::clampf(smooth_base_dur / smooth_range_ms, 0.004, max(0.004, 1.0 - act_left));
    let over_left = kui_ui::clamp01(act_left + base_w_f);
    let over_w_f = kui_ui::clampf(smooth_over_dur / smooth_range_ms, 0.0, max(0.0, 1.0 - over_left));

    let act_x = act_left * track_w;
    let base_w = max(2.0, min(base_w_f * track_w, max(2.0, track_w - act_x)));
    let has_over = row_s.over_dur_ms > 0;
    let over_x = act_x + base_w;
    let over_w = max(2.0, min(over_w_f * track_w, max(2.0, track_w - over_x)));
    let row_bar_h = BAR_H + 1.5 * hov_amt;
    let bar_top = (ROW_H - row_bar_h) * 0.5;

    // 1. Dashed planned ghost rectangle
    var ghost_dl = kui_ui::DrawList { .. };
    draw_dashed_ghost_rect(ghost_dl, 0.0, 0.0, ghost_w, BAR_H, ghost_c);
    let ghost_el = kui_ui::canvas_el(ui, ghost_w, BAR_H, ghost_dl.vertices)
        .absolute()
        .top((ROW_H - BAR_H) * 0.5)
        .left(ghost_x);

    // 2. Track cell (anonymous so hover & click bubble cleanly to full-row `row_eid`!)
    var track_cell = kui_ui::div(ui)
        .flex_1()
        .min_w_0()
        .h_full()
        .relative()
        .overflow_hidden()
        .child(ghost_el);

    if row_s.status == PlanStepStatus.Waiting {
        let forecast_bar = kui_ui::div(ui)
            .absolute()
            .top(bar_top)
            .left(act_x)
            .w(base_w)
            .h(row_bar_h)
            .rounded(4.0)
            .bg(forecast_bg)
            .border_1()
            .border_color(kui::pro_mix_color(forecast_edge, p.line_strong, hov_amt));
        track_cell = track_cell.child(forecast_bar);
    } else {
        let act_border = kui::pro_mix_color(actual_edge, p.purple, hov_amt);
        let ov_border = kui::pro_mix_color(over_edge, p.orange, hov_amt);

        // Split-bar seam fix: purple base has left-only rounded corners when overrun exists,
        // and amber overrun has right-only rounded corners joined flush at `act_x + base_w`!
        var base_bar = kui_ui::div(ui)
            .absolute()
            .top(bar_top)
            .left(act_x)
            .w(base_w)
            .h(row_bar_h)
            .rounded_tl(4.0)
            .rounded_bl(4.0)
            .bg(actual_bg)
            .border_1()
            .border_color(act_border);
        if !has_over {
            base_bar = base_bar.rounded_tr(4.0).rounded_br(4.0);
        }
        track_cell = track_cell.child(base_bar);

        if has_over && over_x < track_w - 1.0 {
            let over_bar = kui_ui::div(ui)
                .absolute()
                .top(bar_top)
                .left(over_x)
                .w(over_w)
                .h(row_bar_h)
                .rounded_tr(4.0)
                .rounded_br(4.0)
                .bg(over_bg)
                .border_1()
                .border_color(ov_border);
            track_cell = track_cell.child(over_bar);
        }
    }

    // 3. Right-of-bar duration + delta badge (clamped cleanly within `track_w`)
    let dur_shown = if row_s.status == PlanStepStatus.Waiting {
        step.plan_ms
    } else {
        max(0, row_s.actual_end_ms - row_s.actual_start_ms)
    };
    let has_delta = row_s.delta_ms >= 1000 || row_s.delta_ms <= -1000;
    let est_tag_w: f32 = if has_delta { 82.0 } else { 42.0 };
    let bar_end_x = if has_over && row_s.status != PlanStepStatus.Waiting {
        over_x + over_w
    } else {
        act_x + base_w
    };
    let tag_x = kui_ui::clampf(bar_end_x + 4.0, 0.0, max(0.0, track_w - est_tag_w));

    var tag_box = kui_ui::div(ui)
        .absolute()
        .top((ROW_H - 18.0) * 0.5)
        .left(tag_x)
        .h(18.0)
        .px_pad(4.0)
        .rounded(4.0)
        .bg(if is_focused { kgpui::transparent_black() } else { card_bg.opacity(0.88) })
        .flex_row()
        .items_center()
        .gap(5.0)
        .child(
            kui_ui::text_el(ui, format_plan_ms(dur_shown))
                .text_size(11.5)
                .text_color(if row_s.status == PlanStepStatus.Waiting { p.faint } else { p.ink })
                .whitespace_nowrap(),
        );

    if has_delta {
        let is_late = row_s.delta_ms > 0;
        tag_box = tag_box.child(
            kui_ui::div(ui)
                .h(16.0)
                .px_pad(4.0)
                .rounded(4.0)
                .bg(if is_late { over_bg } else { p.green_soft })
                .flex_row()
                .items_center()
                .child(
                    kui_ui::text_el(ui, format_signed_delta_secs(row_s.delta_ms))
                        .text_size(11.0)
                        .font_medium()
                        .text_color(if is_late { over_ink } else { p.green_ink })
                        .whitespace_nowrap(),
                ),
        );
    }
    track_cell = track_cell.child(tag_box);

    // 4. Left name column (status glyph + optional app tile + truncated title)
    let step_title = step_display_title(step, zh);
    let compact_name = name_col_w < 150.0;
    var name_col = kui_ui::div(ui)
        .w(name_col_w)
        .flex_none()
        .min_w_0()
        .flex_row()
        .items_center()
        .gap(if compact_name { 5.0 } else { 7.0 })
        .child(render_status_glyph(ui, base, step.id, row_s.status, accent, p.green_ink, p.faint, spin_angle));
    if step.has_icon {
        name_col = name_col.child(kui::pro_app_tile(ui, step.icon, 18.0));
    }
    name_col = name_col.child(
        kui_ui::div(ui)
            .flex_1()
            .min_w_0()
            .overflow_hidden()
            .child(
                kui_ui::text_el(ui, step_title)
                    .text_size(if compact_name { 12.0 } else { 13.0 })
                    .text_color(if row_s.status == PlanStepStatus.Waiting { p.text } else { p.ink })
                    .truncate(),
            ),
    );

    // 5. Full-row interactive container (BOTH name column AND Gantt track share `row_eid`!)
    let act_dur = max(0, row_s.actual_end_ms - row_s.actual_start_ms);
    var aria_buf: u8[..160] = [];
    format(
        aria_buf,
        step_title,
        ": ",
        format_plan_ms(act_dur),
        " (",
        kui::tr(ui, "planned", "计划"),
        " ",
        format_plan_ms(step.plan_ms),
        ")",
    );

    kui_ui::div(ui)
        .id_u64(row_eid(base, step.id))
        .role(kgpui::Role.ListItem)
        .aria_label(aria_buf)
        .expanded(is_open)
        .tab_index(0)
        .w_full()
        .h(ROW_H)
        .px_pad(pad_x)
        .opacity(row_lit_alpha)
        .bg(kui::pro_mix_color(kgpui::transparent_black(), p.hover, hov_amt))
        .flex_row()
        .items_center()
        .gap(col_gap)
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(name_col)
        .child(track_cell)
}

fn build_rows_col(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    steps: const PlanStep[:],
    rows: const ComputedStepSchedule[:],
    lit_flags: const bool[:],
    focus_target: i64,
    open_step_idx: i64,
    has_open_step: bool,
    track_overlay: kui_ui::El,
    smooth_range_ms: f32,
    track_w: f32,
    name_col_w: f32,
    pad_x: f32,
    col_gap: f32,
    spin_angle: f32,
    card_bg: kgpui::Hsla,
    accent: kgpui::Hsla,
    ghost_c: kgpui::Hsla,
    actual_bg: kgpui::Hsla,
    actual_edge: kgpui::Hsla,
    over_bg: kgpui::Hsla,
    over_edge: kgpui::Hsla,
    over_ink: kgpui::Hsla,
    forecast_bg: kgpui::Hsla,
    forecast_edge: kgpui::Hsla,
    zh: bool,
) -> kui_ui::El {
    var col = kui_ui::div(ui)
        .id_u64(rows_box_eid(base))
        .w_full()
        .relative()
        .flex_col()
        .child(track_overlay);

    var idx: i64 = 0;
    while idx < steps.len && idx < rows.len {
        let is_lit = if idx < lit_flags.len { lit_flags[idx] } else { true };
        let is_focused = focus_target == idx;
        let is_open = has_open_step && open_step_idx == idx;
        let row_el = build_single_row(
            ui,
            p,
            base,
            steps[idx],
            rows[idx],
            is_lit,
            is_focused,
            is_open,
            smooth_range_ms,
            track_w,
            name_col_w,
            pad_x,
            col_gap,
            spin_angle,
            card_bg,
            accent,
            ghost_c,
            actual_bg,
            actual_edge,
            over_bg,
            over_edge,
            over_ink,
            forecast_bg,
            forecast_edge,
            zh,
        );
        col = col.child(row_el);
        idx += 1;
    }
    col
}

fn build_finish_strip(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    planned_finish_ms: i64,
    projected_finish_ms: i64,
    finish_diff_ms: i64,
    smooth_range_ms: f32,
    track_w: f32,
    name_col_w: f32,
    pad_x: f32,
    col_gap: f32,
    over_bg: kgpui::Hsla,
    over_ink: kgpui::Hsla,
) -> kui_ui::El {
    let plan_frac = kui::pro_spring_f32(
        ui,
        plan_frac_eid(base),
        kui_ui::clampf(planned_finish_ms / smooth_range_ms, 0.05, 0.92),
        0.28,
    );
    let eta_frac = kui::pro_spring_f32(
        ui,
        eta_frac_eid(base),
        kui_ui::clampf(projected_finish_ms / smooth_range_ms, 0.05, 0.92),
        0.28,
    );
    let show_separate_eta = abs(finish_diff_ms) >= 2000 && abs(eta_frac - plan_frac) > 0.02;

    var plan_lbl: u8[..24] = [];
    format(plan_lbl, kui::tr(ui, "Plan", "计划"), " ", format_plan_ms(planned_finish_ms));
    var eta_lbl: u8[..24] = [];
    format(eta_lbl, kui::tr(ui, "ETA", "预计"), " ", format_plan_ms(projected_finish_ms));

    let plan_w: f32 = 72.0;
    let eta_w: f32 = 68.0;
    let raw_plan_x = (plan_frac - (if show_separate_eta && eta_frac > plan_frac { 0.11 } else { 0.05 })) * track_w;
    var plan_x = kui_ui::clampf(raw_plan_x, 0.0, max(0.0, track_w - plan_w));
    var eta_x = kui_ui::clampf(eta_frac * track_w, 0.0, max(0.0, track_w - eta_w));

    if show_separate_eta {
        if finish_diff_ms > 0 && plan_x + plan_w + 4.0 > eta_x {
            plan_x = max(0.0, eta_x - plan_w - 4.0);
        } else if finish_diff_ms < 0 && eta_x + eta_w + 4.0 > plan_x {
            eta_x = max(0.0, plan_x - eta_w - 4.0);
        }
    }

    var finish_track = kui_ui::div(ui)
        .flex_1()
        .min_w_0()
        .h_full()
        .relative()
        .overflow_hidden()
        .child(
            kui_ui::div(ui)
                .absolute()
                .top(3.0)
                .left(plan_x)
                .h(20.0)
                .px_pad(6.0)
                .rounded(5.0)
                .bg(p.chip)
                .flex_row()
                .items_center()
                .child(
                    kui_ui::text_el(ui, plan_lbl)
                        .text_size(11.5)
                        .font_medium()
                        .text_color(p.text)
                        .whitespace_nowrap(),
                ),
        );

    if show_separate_eta {
        let is_late = finish_diff_ms > 0;
        finish_track = finish_track.child(
            kui_ui::div(ui)
                .absolute()
                .top(3.0)
                .left(eta_x)
                .h(20.0)
                .px_pad(6.0)
                .rounded(5.0)
                .bg(if is_late { over_bg } else { p.green_soft })
                .flex_row()
                .items_center()
                .child(
                    kui_ui::text_el(ui, eta_lbl)
                        .text_size(11.5)
                        .font_medium()
                        .text_color(if is_late { over_ink } else { p.green_ink })
                        .whitespace_nowrap(),
                ),
        );
    }

    kui_ui::div(ui)
        .w_full()
        .h(26.0)
        .px_pad(pad_x)
        .flex_row()
        .items_center()
        .gap(col_gap)
        .child(kui_ui::div(ui).w(name_col_w).flex_none())
        .child(finish_track)
}

fn build_inspector_drawer(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    step: const PlanStep&,
    row_s: ComputedStepSchedule,
    fold_amt: f32,
    pop_amt: f32,
    pad_x: f32,
    zh: bool,
) -> kui_ui::El {
    let title_s = step_display_title(step, zh);

    var plan_win: u8[..48] = [];
    format(
        plan_win,
        format_plan_ms(row_s.plan_start_ms),
        " – ",
        format_plan_ms(row_s.plan_end_ms),
        " (",
        format_plan_ms(step.plan_ms),
        ")",
    );

    let act_dur = max(0, row_s.actual_end_ms - row_s.actual_start_ms);
    var act_win: u8[..48] = [];
    format(
        act_win,
        format_plan_ms(row_s.actual_start_ms),
        " – ",
        format_plan_ms(row_s.actual_end_ms),
        " (",
        format_plan_ms(act_dur),
        ")",
    );

    // Cost fix: only display `actual / planned` when `has_actual_cost` AND the step is actually Done;
    // for Waiting/Running steps (or steps without actual_cost), display `$X.XX (planned)`!
    var cost_str: u8[..40] = [];
    if step.has_actual_cost && row_s.status == PlanStepStatus.Done {
        format(cost_str, format_usd_2(step.actual_cost), " / ", format_usd_2(step.planned_cost));
    } else {
        format(cost_str, format_usd_2(step.planned_cost), " (", kui::tr(ui, "planned", "计划"), ")");
    }

    let deps_str = format_deps_csv(step.deps, zh);

    var title_box = kui_ui::div(ui)
        .min_w_0()
        .flex_row()
        .items_center()
        .gap(6.0);
    if row_s.status == PlanStepStatus.Done {
        title_box = title_box.child(kui::pro_check_draw(ui, insp_chk_eid(base), true, 14.0, false, p.green_ink));
    }
    title_box = title_box.child(
        kui_ui::text_el(ui, title_s)
            .text_size(12.5)
            .font_semibold()
            .text_color(p.strong),
    );

    let metrics_box = kui_ui::div(ui)
        .min_w_0()
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(16.0)
        .child(
            kui_ui::div(ui)
                .flex_col()
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "PLANNED", "计划窗口"))
                        .text_size(9.5)
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                )
                .child(
                    kui_ui::text_el(ui, plan_win)
                        .text_size(11.5)
                        .text_color(p.ink)
                        .whitespace_nowrap(),
                ),
        )
        .child(
            kui_ui::div(ui)
                .flex_col()
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "ACTUAL / ETA", "实际 / 预计"))
                        .text_size(9.5)
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                )
                .child(
                    kui_ui::text_el(ui, act_win)
                        .text_size(11.5)
                        .text_color(p.ink)
                        .whitespace_nowrap(),
                ),
        )
        .child(
            kui_ui::div(ui)
                .flex_col()
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "COST", "费用"))
                        .text_size(9.5)
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                )
                .child(
                    kui_ui::text_el(ui, cost_str)
                        .text_size(11.5)
                        .text_color(p.ink)
                        .whitespace_nowrap(),
                ),
        )
        .child(
            kui_ui::div(ui)
                .min_w_0()
                .flex_col()
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "DEPENDS ON", "前置依赖"))
                        .text_size(9.5)
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                )
                .child(
                    kui_ui::text_el(ui, deps_str)
                        .text_size(11.5)
                        .text_color(p.text),
                ),
        );

    let card = kui_ui::div(ui)
        .w_full()
        .px_pad(14.0)
        .py_pad(10.0)
        .rounded(9.0)
        .bg(p.subtle)
        .border_1()
        .border_color(p.line)
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(12.0)
        .child(title_box)
        .child(metrics_box);

    let pop_wrap = kui_ui::div(ui)
        .w_full()
        .px_pad(pad_x)
        .pb(8.0)
        .child(
            kui_ui::div(ui)
                .relative()
                .w_full()
                .top(5.0 * (1.0 - pop_amt))
                .opacity(pop_amt)
                .child(card),
        );

    kui::pro_fold(ui, insp_fold_eid(base), fold_amt, 76.0, pop_wrap)
}

fn build_footer(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    base: u64,
    ghost_c: kgpui::Hsla,
    actual_bg: kgpui::Hsla,
    actual_edge: kgpui::Hsla,
    over_bg: kgpui::Hsla,
    over_edge: kgpui::Hsla,
    pad_x: f32,
    narrow: bool,
    rm: bool,
) -> kui_ui::El {
    var ghost_sw_dl = kui_ui::DrawList { .. };
    draw_dashed_ghost_rect(ghost_sw_dl, 0.0, 0.0, 14.0, 8.0, ghost_c);

    let legend = kui_ui::div(ui)
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(if narrow { 10.0 } else { 16.0 })
        .child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(kui_ui::canvas_el(ui, 14.0, 8.0, ghost_sw_dl.vertices).flex_none())
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Plan", "计划窗口"))
                        .text_size(12.0)
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                ),
        )
        .child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(
                    kui_ui::div(ui)
                        .w(14.0)
                        .h(8.0)
                        .rounded(2.5)
                        .bg(actual_bg)
                        .border_1()
                        .border_color(actual_edge)
                        .flex_none(),
                )
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Actual", "实际执行"))
                        .text_size(12.0)
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                ),
        )
        .child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(
                    kui_ui::div(ui)
                        .w(14.0)
                        .h(8.0)
                        .rounded(2.5)
                        .bg(over_bg)
                        .border_1()
                        .border_color(over_edge)
                        .flex_none(),
                )
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Over plan", "超出计划"))
                        .text_size(12.0)
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                ),
        );

    let replay_btn = pva_tactile_replay(
        ui,
        replay_eid(base),
        kui::tr(ui, "Replay plan vs actual run", "重放计划与实际对比运行"),
        kui::tr(ui, "Replay", "重放"),
        p,
        rm,
    );

    kui_ui::div(ui)
        .w_full()
        .min_h(FOOT_H)
        .px_pad(pad_x)
        .py_pad(if narrow { 8.0 } else { 0.0 })
        .border_t_1()
        .border_color(p.line)
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(12.0)
        .child(legend)
        .child(replay_btn)
}

// --- Main Render Pipeline (1:1 Rust Parity) ---

fn render(pva: PlanVsActual&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = ui.reduced_motion || kui::disabled_motion();
    let zh = is_zh(ui);
    let now = kui_ui::now_secs();
    if pva.started_at_secs < 0.0 || now < pva.started_at_secs {
        pva.started_at_secs = now;
    }

    let base = root_eid(pva.id_str);
    let eid_replay = replay_eid(base);
    let eid_card = card_eid(base);
    let eid_axis_ticks = axis_ticks_eid(base);
    let eid_rows_box = rows_box_eid(base);

    // 1. Measure responsive card & track widths (`1280x760` desktop -> `390x760` mobile with ZERO overflow!)
    let same_vp = pva.last_viewport_w > 0.5 && abs(pva.last_viewport_w - ui.viewport_w) < 0.5;
    pva.last_viewport_w = ui.viewport_w;
    let measured_card_w = ui.bounds_of(eid_card).size.width;
    let card_w: f32 = if same_vp && measured_card_w > 40.0 {
        max(260.0, min(measured_card_w, ui.viewport_w))
    } else if ui.viewport_w > 40.0 {
        max(260.0, min(PANEL_MAX_W, ui.viewport_w))
    } else {
        max(260.0, pva.measured_card_w)
    };
    if abs(card_w - pva.measured_card_w) > 1.0 {
        pva.measured_card_w = card_w;
        ui.request_animation_frame();
    }

    let narrow = card_w < 540.0;
    let pad_x: f32 = if card_w < 480.0 { 12.0 } else if card_w < 620.0 { 14.0 } else { 16.0 };
    let col_gap: f32 = if card_w < 480.0 { 8.0 } else if card_w < 620.0 { 10.0 } else { 14.0 };
    let name_col_w: f32 = if card_w < 480.0 { 124.0 } else if card_w < 620.0 { 164.0 } else { NAME_COL_W };

    let est_track_w = max(80.0, card_w - 2.0 - 2.0 * pad_x - name_col_w - col_gap);
    let axis_b = ui.bounds_of(eid_axis_ticks);
    let track_w: f32 = if same_vp && axis_b.size.width > 40.0 {
        axis_b.size.width
    } else {
        est_track_w
    };
    if abs(track_w - pva.measured_track_w) > 1.0 {
        pva.measured_track_w = track_w;
        ui.request_animation_frame();
    }

    // 2. Handle Replay button click, full-row clicks, keyboard nav, hover spotlight, and time-scrubber
    var handled_action = false;
    if ui.was_clicked(eid_replay) {
        handled_action = true;
        replay(pva);
    }

    // Reduced-motion Replay fix: settle cleanly without stranding `replay_mode = true`!
    if pva.replay_mode && rm {
        pva.replay_mode = false;
        pva.base_now_ms = pva.initial_now_ms;
        pva.started_at_secs = now;
    }

    let n_rows = pva.steps.len;
    if !pva.loading && !pva.empty && n_rows > 0 {
        let clicked_row = find_clicked_row_idx(pva.steps, ui, base);
        if !handled_action && clicked_row >= 0 && clicked_row < n_rows {
            handled_action = true;
            pva.focused_idx = clicked_row;
            if pva.has_open_step && pva.open_step_idx == clicked_row {
                pva.has_open_step = false;
                pva.open_step_idx = -1;
            } else {
                pva.has_open_step = true;
                pva.open_step_idx = clicked_row;
                pva.last_open_step_idx = clicked_row;
            }
        }

        let foc_row = find_focused_row_idx(pva.steps, ui, base);
        if foc_row >= 0 {
            pva.focused_idx = foc_row;
        }
        let replay_focused = ui.is_focused(eid_replay);
        let group_active = foc_row >= 0
            || ui.is_focused(base)
            || ui.is_focused(eid_card)
            || ui.is_focused(eid_rows_box)
            || (!replay_focused && ui.focused_eid == 0);

        if !handled_action && group_active {
            let key_up = ui.key_pressed_named("Up")
                || ui.key_pressed_named("ArrowUp")
                || ui.key_pressed_named("up")
                || ui.key_pressed_named("arrowup");
            let key_down = ui.key_pressed_named("Down")
                || ui.key_pressed_named("ArrowDown")
                || ui.key_pressed_named("down")
                || ui.key_pressed_named("arrowdown");
            let key_esc = ui.key_pressed_named("Escape") || ui.key_pressed_named("escape");
            let key_activate = ui.key_pressed_named("Return")
                || ui.key_pressed_named("Enter")
                || ui.key_pressed_named("Space")
                || ui.key_pressed_named(" ")
                || ui.key_pressed_named("enter")
                || ui.key_pressed_named("space");

            let cur_idx: i64 = if foc_row >= 0 {
                foc_row
            } else if pva.focused_idx >= 0 && pva.focused_idx < n_rows {
                pva.focused_idx
            } else if pva.has_open_step && pva.open_step_idx >= 0 && pva.open_step_idx < n_rows {
                pva.open_step_idx
            } else {
                -1
            };

            if key_up {
                let next_idx = if cur_idx < 0 { n_rows - 1 } else { (cur_idx - 1 + n_rows) % n_rows };
                pva.focused_idx = next_idx;
                pva.has_kbd_step = true;
                pva.kbd_step_idx = next_idx;
                pva.has_active_step = true;
                pva.active_step_idx = next_idx;
                let step_id = pva.steps[next_idx].id;
                push_event(pva, PlanVsActualEvent.FocusStep { has_step_id: true, step_id: step_id });
                ui.set_focus(row_eid(base, step_id), true);
            } else if key_down {
                let next_idx = if cur_idx < 0 { 0 } else { (cur_idx + 1) % n_rows };
                pva.focused_idx = next_idx;
                pva.has_kbd_step = true;
                pva.kbd_step_idx = next_idx;
                pva.has_active_step = true;
                pva.active_step_idx = next_idx;
                let step_id = pva.steps[next_idx].id;
                push_event(pva, PlanVsActualEvent.FocusStep { has_step_id: true, step_id: step_id });
                ui.set_focus(row_eid(base, step_id), true);
            } else if key_activate {
                let target_idx = if cur_idx >= 0 { cur_idx } else { 0 };
                pva.focused_idx = target_idx;
                if pva.has_open_step && pva.open_step_idx == target_idx {
                    pva.has_open_step = false;
                    pva.open_step_idx = -1;
                } else {
                    pva.has_open_step = true;
                    pva.open_step_idx = target_idx;
                    pva.last_open_step_idx = target_idx;
                }
                ui.set_focus(row_eid(base, pva.steps[target_idx].id), true);
            } else if key_esc {
                let was_active = pva.has_active_step;
                pva.has_open_step = false;
                pva.open_step_idx = -1;
                pva.has_kbd_step = false;
                pva.kbd_step_idx = -1;
                pva.has_active_step = false;
                pva.active_step_idx = -1;
                if was_active {
                    push_event(pva, PlanVsActualEvent.FocusStep { has_step_id: false, step_id: [] });
                }
                if foc_row >= 0 || ui.is_focused(base) || ui.is_focused(eid_card) || ui.is_focused(eid_rows_box) {
                    ui.clear_focus();
                }
            }
        }

        // Update hover spotlight (full row including Gantt bars!)
        let hovered_idx = find_hovered_row_idx(pva.steps, ui, base);
        let hov_changed = (hovered_idx >= 0) != pva.has_hover_step
            || (hovered_idx >= 0 && hovered_idx != pva.hover_step_idx);
        if hov_changed {
            pva.has_hover_step = hovered_idx >= 0;
            pva.hover_step_idx = hovered_idx;
            pva.has_kbd_step = false;
            pva.kbd_step_idx = -1;
            pva.has_active_step = hovered_idx >= 0;
            pva.active_step_idx = hovered_idx;
            if hovered_idx >= 0 && hovered_idx < n_rows {
                push_event(pva, PlanVsActualEvent.FocusStep { has_step_id: true, step_id: pva.steps[hovered_idx].id });
            } else {
                push_event(pva, PlanVsActualEvent.FocusStep { has_step_id: false, step_id: [] });
            }
        }

        // Update interactive time-scrubber crosshair from pointer position over the Gantt track
        let rows_b = ui.bounds_of(eid_rows_box);
        let mx = ui.mouse_pos.x;
        let my = ui.mouse_pos.y;
        let has_track_rect = axis_b.size.width > 8.0 && rows_b.size.height > 4.0;
        if has_track_rect
            && mx >= axis_b.origin.x
            && mx <= axis_b.origin.x + axis_b.size.width
            && my >= rows_b.origin.y
            && my <= rows_b.origin.y + rows_b.size.height
        {
            let frac = kui_ui::clamp01((mx - axis_b.origin.x) / axis_b.size.width);
            pva.scrubber_active = true;
            pva.scrubber_frac = frac;
            pva.scrubber_slide.set(frac, rm);
        } else {
            pva.scrubber_active = false;
        }
    } else {
        pva.scrubber_active = false;
    }

    // 3. Compute schedule & live progression
    let now_ms = current_now_ms(pva, rm);
    let sched = compute_schedule(pva.steps, now_ms);

    if ((pva.live || pva.replay_mode) && sched.any_running && !rm) || (pva.loading && !rm) {
        ui.request_animation_frame();
    }
    if pva.replay_mode && !sched.any_running && now_ms >= sched.projected_finish_ms {
        pva.replay_mode = false;
        pva.base_now_ms = now_ms;
    }

    // 4. Palette (exact Rust L571-621 & L987-1005)
    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1f) } else { kui_ui::rgb(0xffffff) };
    let card_border = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.10) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.065) };
    let accent = if p.dark { kui_ui::rgb(0x4fb0fe) } else { kui_ui::rgba(0x0060e2c4) };
    let ghost_c = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.30) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.26) };
    let actual_bg = p.purple.opacity(if p.dark { 0.20 } else { 0.13 });
    let actual_edge = p.purple.opacity(if p.dark { 0.45 } else { 0.35 });
    let over_bg = p.orange.opacity(if p.dark { 0.22 } else { 0.17 });
    let over_edge = p.orange.opacity(if p.dark { 0.50 } else { 0.44 });
    let over_ink = p.amber_ink;
    let forecast_bg = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.05) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.038) };
    let forecast_edge = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.10) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.08) };
    let grid_c = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.05) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.04) };
    let late_gap_bg = p.orange.opacity(if p.dark { 0.07 } else { 0.065 });
    let early_gap_bg = p.green.opacity(0.06);
    let link_c = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.55) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.48) };
    let scrub_line_c = p.ink.opacity(0.32);
    let now_line_c = accent.opacity(0.55);

    // 5. Header labels, cost rollups & verdict pill
    var heading_buf: u8[..96] = [];
    if pva.has_title {
        heading_buf.append(pva.title);
    } else {
        heading_buf.append(kui::tr(ui, "Plan vs actual", "计划与实际对比"));
    }

    var task_buf: u8[..128] = [];
    if pva.has_task {
        if bytes_eq(pva.task, "Ship the pricing page") {
            task_buf.append(kui::tr(ui, "Ship the pricing page", "上线定价页面"));
        } else {
            task_buf.append(pva.task);
        }
    }

    let planned_cost_sum, actual_cost_sum = compute_cost_rollups(pva.steps, sched.rows);
    let finish_diff_ms = sched.projected_finish_ms - sched.planned_finish_ms;
    let finish_diff_secs = finish_diff_ms / 1000;

    var verdict_bg = p.chip;
    var verdict_fg = p.text;
    var verdict_buf: u8[..32] = [];
    if finish_diff_secs > 2 {
        verdict_bg = over_bg;
        verdict_fg = over_ink;
        if zh {
            format(verdict_buf, "延迟 ", finish_diff_secs, "s");
        } else {
            format(verdict_buf, finish_diff_secs, "s behind");
        }
    } else if finish_diff_secs < -2 {
        verdict_bg = p.green_soft;
        verdict_fg = p.green_ink;
        let ahead = -finish_diff_secs;
        if zh {
            format(verdict_buf, "提前 ", ahead, "s");
        } else {
            format(verdict_buf, ahead, "s ahead");
        }
    } else {
        verdict_buf.append(kui::tr(ui, "On plan", "符合计划"));
    }

    let shown_elapsed = min(now_ms, sched.projected_finish_ms);
    let header = build_header(
        ui,
        p,
        base,
        heading_buf,
        task_buf,
        shown_elapsed,
        sched.planned_finish_ms,
        actual_cost_sum,
        planned_cost_sum,
        finish_diff_secs,
        verdict_bg,
        verdict_fg,
        verdict_buf,
        accent,
        over_ink,
        pad_x,
        narrow,
    );

    // 6. Loading skeleton view
    if pva.loading {
        let elapsed_s: f32 = max(0.0, (now - pva.started_at_secs) as f32);
        let phase: f32 = if rm { 0.5 } else { frac_f32(elapsed_s * 0.9) };
        let skel = build_loading_skeleton_rows(ui, phase, card_w, name_col_w, pad_x);
        return kui_ui::div(ui)
            .id_u64(base)
            .w_full()
            .py_pad(14.0)
            .flex_row()
            .justify_center()
            .child(
                kui_ui::div(ui)
                    .id_u64(eid_card)
                    .w_full()
                    .max_w(PANEL_MAX_W)
                    .rounded(12.0)
                    .bg(card_bg)
                    .border_1()
                    .border_color(card_border)
                    .shadow(pva_card_shadow(p.dark))
                    .flex_col()
                    .child(header)
                    .child(skel),
            );
    }

    // 7. Empty state view
    if pva.empty || n_rows == 0 {
        let empty_el = build_empty_body(ui, p);
        return kui_ui::div(ui)
            .id_u64(base)
            .w_full()
            .py_pad(14.0)
            .flex_row()
            .justify_center()
            .child(
                kui_ui::div(ui)
                    .id_u64(eid_card)
                    .w_full()
                    .max_w(PANEL_MAX_W)
                    .rounded(12.0)
                    .bg(card_bg)
                    .border_1()
                    .border_color(card_border)
                    .shadow(pva_card_shadow(p.dark))
                    .flex_col()
                    .child(header)
                    .child(empty_el),
            );
    }

    // 8. Smooth axis range, spotlight, scrubber & dependency edge springs
    let smooth_range_ms = max(
        30000.0,
        kui::pro_spring_f32(ui, axis_range_eid(base), sched.axis_range_ms, 0.42),
    );

    let focus_target: i64 = if pva.has_active_step && pva.active_step_idx >= 0 && pva.active_step_idx < n_rows {
        pva.active_step_idx
    } else if pva.has_open_step && pva.open_step_idx >= 0 && pva.open_step_idx < n_rows {
        pva.open_step_idx
    } else {
        -1
    };

    var lit_flags: bool[..24] = [];
    var dep_edges: DepEdge[..48] = [];
    compute_spotlight(pva.steps, focus_target, lit_flags, dep_edges);

    if dep_edges.len > 0 {
        copy_edges_into(pva.last_dep_edges, dep_edges);
    }

    let scrub_raw, scrub_moving = pva.scrubber_slide.value(rm);
    if scrub_moving {
        ui.request_animation_frame();
    }
    let scrub_x = kui_ui::clamp01(scrub_raw);
    let scrub_alpha = kui::pro_spring_f32(
        ui,
        scrub_alpha_eid(base),
        if pva.scrubber_active { 1.0 } else { 0.0 },
        0.18,
    );
    let dep_alpha = kui::pro_spring_f32(
        ui,
        dep_alpha_eid(base),
        if dep_edges.len > 0 { 1.0 } else { 0.0 },
        0.20,
    );

    // 9. Axis header bar
    let axis_bar = build_axis_bar(
        ui,
        p,
        base,
        sched.axis_range_ms,
        smooth_range_ms,
        track_w,
        name_col_w,
        pad_x,
        col_gap,
        scrub_x,
        scrub_alpha,
        card_bg,
    );

    // 10. Track overlay canvas (gridlines, gap wash, Plan/ETA lines, scrubber crosshair, now line, dep elbows)
    let rows_total_h: f32 = n_rows * ROW_H;
    let show_now = sched.any_running && now_ms < smooth_range_ms;
    var drawn_edges: DepEdge[..48] = [];
    if dep_edges.len > 0 {
        copy_edges_into(drawn_edges, dep_edges);
    } else if dep_alpha > 0.01 {
        copy_edges_into(drawn_edges, pva.last_dep_edges);
    }

    let track_overlay = build_track_overlay(
        ui,
        sched.rows,
        drawn_edges,
        sched.axis_range_ms,
        sched.planned_finish_ms,
        sched.projected_finish_ms,
        now_ms,
        show_now,
        smooth_range_ms,
        track_w,
        rows_total_h,
        pad_x + name_col_w + col_gap,
        scrub_x,
        scrub_alpha,
        dep_alpha,
        card_bg,
        grid_c,
        late_gap_bg,
        early_gap_bg,
        ghost_c,
        over_edge,
        p.green,
        scrub_line_c,
        now_line_c,
        accent,
        link_c,
    );

    // 11. Full-row interactive Gantt rows
    let elapsed_s: f32 = max(0.0, (now - pva.started_at_secs) as f32);
    let spin_angle: f32 = if rm {
        -FRAC_PI_4_F32
    } else {
        frac_f32(elapsed_s / 0.90) * TAU_F32 - FRAC_PI_2_F32
    };

    let rows_col = build_rows_col(
        ui,
        p,
        base,
        pva.steps,
        sched.rows,
        lit_flags,
        focus_target,
        pva.open_step_idx,
        pva.has_open_step,
        track_overlay,
        smooth_range_ms,
        track_w,
        name_col_w,
        pad_x,
        col_gap,
        spin_angle,
        card_bg,
        accent,
        ghost_c,
        actual_bg,
        actual_edge,
        over_bg,
        over_edge,
        over_ink,
        forecast_bg,
        forecast_edge,
        zh,
    );

    // 12. Finish pills (`Plan 2:55` and `ETA 3:19`)
    let finish_strip = build_finish_strip(
        ui,
        p,
        base,
        sched.planned_finish_ms,
        sched.projected_finish_ms,
        finish_diff_ms,
        smooth_range_ms,
        track_w,
        name_col_w,
        pad_x,
        col_gap,
        over_bg,
        over_ink,
    );

    // 13. Expandable step inspector drawer (`pro_fold` + `pro_phase` + popover presence)
    let insp_open = pva.has_open_step && pva.open_step_idx >= 0 && pva.open_step_idx < n_rows;
    if insp_open {
        pva.last_open_step_idx = pva.open_step_idx;
    }
    let fold_amt = kui::pro_phase(ui, insp_fold_phase_eid(base), insp_open, 0.22, 0.20);
    let pop_amt = kui::pro_phase(ui, insp_pop_phase_eid(base), insp_open, 0.20, 0.15);

    // 14. Footer & tactile Replay button
    let footer = build_footer(
        ui,
        p,
        base,
        ghost_c,
        actual_bg,
        actual_edge,
        over_bg,
        over_edge,
        pad_x,
        narrow,
        rm,
    );

    var card = kui_ui::div(ui)
        .id_u64(eid_card)
        .w_full()
        .max_w(PANEL_MAX_W)
        .rounded(12.0)
        .bg(card_bg)
        .border_1()
        .border_color(card_border)
        .shadow(pva_card_shadow(p.dark))
        .flex_col()
        .child(header)
        .child(axis_bar)
        .child(rows_col)
        .child(finish_strip);

    let shown_insp_idx = if insp_open { pva.open_step_idx } else { pva.last_open_step_idx };
    if (insp_open || fold_amt > 0.005) && shown_insp_idx >= 0 && shown_insp_idx < n_rows && shown_insp_idx < sched.rows.len {
        let insp_el = build_inspector_drawer(
            ui,
            p,
            base,
            pva.steps[shown_insp_idx],
            sched.rows[shown_insp_idx],
            fold_amt,
            pop_amt,
            pad_x,
            zh,
        );
        card = card.child(insp_el);
    }

    card = card.child(footer);

    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .py_pad(14.0)
        .flex_row()
        .justify_center()
        .child(card)
}

// Legacy argument-order compatibility overload.
fn render(ui: kui_ui::Ui&, pva: PlanVsActual&) -> kui_ui::El {
    render(pva, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: PlanVsActual[16] = [PlanVsActual {}; 16];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("plan-vs-actual"); }
    var out: u8[..48] = [];
    format(out, "plan-vs-actual-", slot);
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
fn render_plan_vs_actual(ui: kui_ui::Ui&, id_name: const u8[:]) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let inst .= previews[slot];
    if kui_ui::begin_demo(ui, id_name) {
        inst = new(id_name);
    }
    inst.render(ui)
}
