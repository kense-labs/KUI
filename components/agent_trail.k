// AgentTrail — Quiet vertical step trail for an autonomous agent run with
// `"3/5"` completion count, branching S-curved sub-steps, a traveling fading
// rail light pulse, and dashed amber approval gates.
// 1:1 source-level, visual, layout, motion, responsive, and interaction pure-K port of upstream KUI:
//   - registry/src/components/agent_trail.rs (commit 1bc549e)
//   - apps/story/src/extra_story/affect_pro.rs (L968-976)

namespace kui_agent_trail;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.text;
import engine.draw;
import engine.path;
import engine.state;
import engine.element;
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.pro_icons;
import primitives.brand_mark;
import components.pro_chrome;

// --- Layout, Timing, & Capacity Constants (1:1 with agent_trail.rs) ---

const STEP_ROW_H: f32 = 32.0;
const SUB_ROW_H: f32 = 24.0;
const MAIN_RAIL_X: f32 = 17.0;
const SUB_RAIL_X: f32 = 29.0;
const LOOP_SECS: f32 = 2.40;
const TAU_F: f32 = 6.2831853;
const HALF_PI_F: f32 = 1.5707963;
const QUARTER_PI_F: f32 = 0.7853982;

const MAX_STEPS: i64 = 16;
const MAX_SUBSTEPS: i64 = 20;
const MAX_VISIBLE_SUBSTEPS: i64 = 24;
const MAX_EVENTS: i64 = 16;

// --- SVG Artwork Constants (1:1 with agent_trail.rs L31-33) ---

const FAIL_MARK_SVG: const u8[:] = "<path d=\"M5.5 5.5L10.5 10.5M10.5 5.5L5.5 10.5\" stroke=\"currentColor\" stroke-width=\"1.7\" stroke-linecap=\"round\"></path>";
const PAUSE_MARK_SVG: const u8[:] = "<path d=\"M6.4 5.4V10.6M9.6 5.4V10.6\" stroke=\"currentColor\" stroke-width=\"1.7\" stroke-linecap=\"round\"></path>";
const DASH_MARK_SVG: const u8[:] = "<path d=\"M5.3 8H10.7\" stroke=\"currentColor\" stroke-width=\"1.7\" stroke-linecap=\"round\"></path>";

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:agent_trail:slot0",  "demo:agent_trail:slot1",
    "demo:agent_trail:slot2",  "demo:agent_trail:slot3",
    "demo:agent_trail:slot4",  "demo:agent_trail:slot5",
    "demo:agent_trail:slot6",  "demo:agent_trail:slot7",
    "demo:agent_trail:slot8",  "demo:agent_trail:slot9",
    "demo:agent_trail:slot10", "demo:agent_trail:slot11",
    "demo:agent_trail:slot12", "demo:agent_trail:slot13",
    "demo:agent_trail:slot14", "demo:agent_trail:slot15",
];

// --- ElementId Helpers (matching pro_eid(&self.id, ...) in agent_trail.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn card_eid(base: u64) -> u64 { eid_key(base, "trail-card") }
fn header_eid(base: u64) -> u64 { eid_key(base, "trail-hdr") }
fn hdr_bar_eid(base: u64) -> u64 { eid_key(base, "trail-hdr-bar") }
fn done_n_eid(base: u64) -> u64 { eid_key(base, "trail-done-n") }
fn trail_list_eid(base: u64) -> u64 { eid_key(base, "trail-list") }
fn loading_eid(base: u64) -> u64 { eid_key(base, "trail-loading") }
fn empty_eid(base: u64) -> u64 { eid_key(base, "trail-empty") }

fn step_row_eid(base: u64, step_id: const u8[:]) -> u64 {
    eid_key(base, str("step-row-", step_id))
}

fn step_chk_eid(base: u64, step_id: const u8[:]) -> u64 {
    eid_key(base, str("step-chk-", step_id))
}

fn step_shim_eid(base: u64, step_id: const u8[:]) -> u64 {
    eid_key(base, str("st-shim-", step_id))
}

fn run_sec_eid(base: u64, step_id: const u8[:]) -> u64 {
    eid_key(base, str("run-sec-", step_id))
}

fn needs_btn_eid(base: u64, step_id: const u8[:]) -> u64 {
    eid_key(base, str("needs-btn-", step_id))
}

fn needs_hov_eid(base: u64, step_id: const u8[:]) -> u64 {
    eid_key(base, str("needs-hov-", step_id))
}

fn needs_prs_eid(base: u64, step_id: const u8[:]) -> u64 {
    eid_key(base, str("needs-prs-", step_id))
}

fn step_strike_eid(base: u64, step_id: const u8[:]) -> u64 {
    eid_key(base, str("step-strike-", step_id))
}

fn subs_fold_eid(base: u64, step_id: const u8[:]) -> u64 {
    eid_key(base, str("subs-fold-", step_id))
}

fn subs_fold_phase_eid(base: u64, step_id: const u8[:]) -> u64 {
    eid_key(base, str("subs-fold-phase-", step_id))
}

fn sub_chk_eid(base: u64, step_id: const u8[:], sub_idx: i64) -> u64 {
    eid_key(base, str("sub-chk-", step_id, "-", sub_idx))
}

fn fold_more_eid(base: u64, step_id: const u8[:], vis_idx: i64) -> u64 {
    eid_key(base, str("fold-more-", step_id, "-", vis_idx))
}

fn fold_fewer_eid(base: u64, step_id: const u8[:]) -> u64 {
    eid_key(base, str("fold-fewer-", step_id))
}

fn ask_fold_eid(base: u64, step_id: const u8[:]) -> u64 {
    eid_key(base, str("ask-fold-", step_id))
}

fn ask_fold_phase_eid(base: u64, step_id: const u8[:]) -> u64 {
    eid_key(base, str("ask-fold-phase-", step_id))
}

fn ask_dec_eid(base: u64, step_id: const u8[:]) -> u64 {
    eid_key(base, str("ask-dec-", step_id))
}

fn ask_app_eid(base: u64, step_id: const u8[:]) -> u64 {
    eid_key(base, str("ask-app-", step_id))
}

// --- UTF-8 Safe Bounded Buffer & String Helpers ---

fn utf8_clip(src: const u8[:], cap: i64) -> i64 {
    var n = min(src.len, cap);
    while n > 0 && n < src.len && (src[n] & 0xc0) == 0x80 {
        n -= 1;
    }
    n
}

fn buf24(src: const u8[:]) -> u8[..24] {
    var out: u8[..24] = [];
    let n = utf8_clip(src, 24);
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

fn frac_f32(val: f32) -> f32 {
    let fl = floor(val as f64) as f32;
    val - fl
}

// --- Public Data Types & Builders (1:1 Rust Parity) ---

// Execution state of a top-level `TrailStep`.
enum TrailStepState {
    Done,
    Running,
    Pending,
    Waiting,
    Failed,
    Declined,
}

// Execution state of a nested `TrailSubstep`.
enum TrailSubstepState {
    Done,
    Running,
    Pending,
}

// One nested operation inside a `TrailStep`.
struct TrailSubstep {
    has_id: bool = false,
    id: u8[..32] = [],
    title: u8[..96] = [],
    has_title_zh: bool = false,
    title_zh: u8[..96] = [],
    has_detail: bool = false,
    detail: u8[..48] = [],
    state: TrailSubstepState = TrailSubstepState.Done,
}

fn substep_new(title: const u8[:]) -> TrailSubstep {
    TrailSubstep {
        has_id: false,
        id: [],
        title: buf96(title),
        has_title_zh: false,
        title_zh: [],
        has_detail: false,
        detail: [],
        state: TrailSubstepState.Done,
    }
}

fn with_id(sub: TrailSubstep, sid: const u8[:]) -> TrailSubstep {
    var out = sub;
    out.has_id = sid.len > 0;
    out.id = buf32(sid);
    out
}

fn with_title_zh(sub: TrailSubstep, zh: const u8[:]) -> TrailSubstep {
    var out = sub;
    out.has_title_zh = true;
    out.title_zh = buf96(zh);
    out
}

fn with_detail(sub: TrailSubstep, detail: const u8[:]) -> TrailSubstep {
    var out = sub;
    out.has_detail = true;
    out.detail = buf48(detail);
    out
}

fn with_state(sub: TrailSubstep, state: TrailSubstepState) -> TrailSubstep {
    var out = sub;
    out.state = state;
    out
}

// One main step along an `AgentTrail`.
struct TrailStep {
    id: u8[..32] = [],
    title: u8[..96] = [],
    has_title_zh: bool = false,
    title_zh: u8[..96] = [],
    state: TrailStepState = TrailStepState.Pending,
    has_tool: bool = false,
    tool: u8[..32] = [],
    has_duration: bool = false,
    duration: u8[..24] = [],
    has_status: bool = false,
    status: u8[..48] = [],
    has_status_zh: bool = false,
    status_zh: u8[..48] = [],
    elapsed_offset_secs: u64 = 24,
    gate: bool = false,
    has_ask: bool = false,
    ask: u8[..160] = [],
    has_ask_zh: bool = false,
    ask_zh: u8[..160] = [],
    substeps: TrailSubstep[..20] = [],
}

fn step_new(
    sid: const u8[:],
    title: const u8[:],
    state: TrailStepState,
) -> TrailStep {
    TrailStep {
        id: buf32(sid),
        title: buf96(title),
        has_title_zh: false,
        title_zh: [],
        state: state,
        has_tool: false,
        tool: [],
        has_duration: false,
        duration: [],
        has_status: false,
        status: [],
        has_status_zh: false,
        status_zh: [],
        elapsed_offset_secs: 24,
        gate: false,
        has_ask: false,
        ask: [],
        has_ask_zh: false,
        ask_zh: [],
        substeps: [],
    }
}

fn new(
    sid: const u8[:],
    title: const u8[:],
    state: TrailStepState,
) -> TrailStep {
    step_new(sid, title, state)
}

fn with_title_zh(step: TrailStep, zh: const u8[:]) -> TrailStep {
    var out = step;
    out.has_title_zh = true;
    out.title_zh = buf96(zh);
    out
}

fn with_tool(step: TrailStep, tool: const u8[:]) -> TrailStep {
    var out = step;
    out.has_tool = tool.len > 0;
    out.tool = buf32(tool);
    out
}

fn with_duration(step: TrailStep, duration: const u8[:]) -> TrailStep {
    var out = step;
    out.has_duration = true;
    out.duration = buf24(duration);
    out
}

fn with_status(step: TrailStep, status: const u8[:]) -> TrailStep {
    var out = step;
    out.has_status = true;
    out.status = buf48(status);
    out
}

fn with_status_zh(step: TrailStep, zh: const u8[:]) -> TrailStep {
    var out = step;
    out.has_status_zh = true;
    out.status_zh = buf48(zh);
    out
}

fn with_elapsed_offset_secs(step: TrailStep, secs: u64) -> TrailStep {
    var out = step;
    out.elapsed_offset_secs = secs;
    out
}

fn with_gate(step: TrailStep, gate: bool) -> TrailStep {
    var out = step;
    out.gate = gate;
    out
}

fn with_ask(step: TrailStep, ask: const u8[:]) -> TrailStep {
    var out = step;
    out.has_ask = true;
    out.ask = buf160(ask);
    out
}

fn with_ask_zh(step: TrailStep, zh: const u8[:]) -> TrailStep {
    var out = step;
    out.has_ask_zh = true;
    out.ask_zh = buf160(zh);
    out
}

fn with_substeps(step: TrailStep, items: const TrailSubstep[:]) -> TrailStep {
    var out = step;
    out.substeps.resize(0);
    var idx: i64 = 0;
    while idx < items.len && out.substeps.len < MAX_SUBSTEPS {
        out.substeps.push(items[idx]);
        idx += 1;
    }
    out
}

// Agent attribution chip displayed in the `AgentTrail` header.
struct TrailAgent {
    name: u8[..64] = [],
    has_logo: bool = false,
    logo: u8[..32] = [],
}

fn agent_new(name: const u8[:], logo: const u8[:]) -> TrailAgent {
    TrailAgent {
        name: buf64(name),
        has_logo: logo.len > 0,
        logo: buf32(logo),
    }
}

fn new(name: const u8[:], logo: const u8[:]) -> TrailAgent {
    agent_new(name, logo)
}

fn agent_name_only(name: const u8[:]) -> TrailAgent {
    TrailAgent {
        name: buf64(name),
        has_logo: false,
        logo: [],
    }
}

// Events emitted by `AgentTrail` (1:1 with Rust `AgentTrailEvent`).
enum AgentTrailEvent {
    ToggleExpanded {
        step_id: u8[..32],
        expanded: bool,
    },
    Approve {
        step_id: u8[..32],
    },
    Decline {
        step_id: u8[..32],
    },
}

// Visible sub-step slot produced by `compute_visible_substeps`.
enum VisibleSubstepItem {
    FoldEarlier { count: i64 },
    Substep { index: i64 },
    FoldMore { count: i64 },
    ShowFewer,
}

// Compute visible sub-step slice: lists > 6 fold to 5 items around the running sub-step unless `unfolded` is true.
fn compute_visible_substeps(
    substeps: const TrailSubstep[:],
    unfolded: bool,
) -> VisibleSubstepItem[..24] {
    var out: VisibleSubstepItem[..24] = [];
    let n = substeps.len;
    if n <= 6 || unfolded {
        var idx: i64 = 0;
        while idx < n && out.len < MAX_VISIBLE_SUBSTEPS - 1 {
            out.push(VisibleSubstepItem.Substep { index: idx });
            idx += 1;
        }
        if n > 6 && unfolded && out.len < MAX_VISIBLE_SUBSTEPS {
            out.push(VisibleSubstepItem.ShowFewer);
        }
        return out;
    }

    var anchor: i64 = n - 1;
    var scan: i64 = 0;
    while scan < n {
        if substeps[scan].state == TrailSubstepState.Running {
            anchor = scan;
            break;
        }
        scan += 1;
    }

    let win_len: i64 = 5;
    let half: i64 = win_len / 2;
    var start: i64 = if anchor > half { anchor - half } else { 0 };
    if start + win_len > n {
        start = n - win_len;
    }
    let end_idx = start + win_len;

    if start > 0 {
        out.push(VisibleSubstepItem.FoldEarlier { count: start });
    }
    var cur = start;
    while cur < end_idx && out.len < MAX_VISIBLE_SUBSTEPS - 1 {
        out.push(VisibleSubstepItem.Substep { index: cur });
        cur += 1;
    }
    if end_idx < n && out.len < MAX_VISIBLE_SUBSTEPS {
        out.push(VisibleSubstepItem.FoldMore { count: n - end_idx });
    }
    out
}

// Format elapsed seconds cleanly (`8s`, `1m 4s`, `1h 2m`, 1:1 with Rust `format_trail_secs`).
fn format_trail_secs(secs: u64) -> u8[..24] {
    var out: u8[..24] = [];
    if secs < 60 {
        out.append(str(secs, "s"));
    } else if secs < 3600 {
        let m = secs / 60;
        let s = secs % 60;
        if s == 0 {
            out.append(str(m, "m"));
        } else {
            out.append(str(m, "m ", s, "s"));
        }
    } else {
        let h = secs / 3600;
        let m = (secs % 3600) / 60;
        out.append(str(h, "h ", m, "m"));
    }
    out
}

fn default_trail_steps() -> TrailStep[..16] {
    var out: TrailStep[..16] = [];
    out.push(
        step_new("read", "Read the bug report", TrailStepState.Done)
            .with_title_zh("阅读缺陷报告")
            .with_tool("linear")
            .with_duration("8s"),
    );
    out.push(
        step_new("repro", "Reproduce the crash", TrailStepState.Done)
            .with_title_zh("复现结算页崩溃")
            .with_tool("vercel")
            .with_duration("34s"),
    );
    out.push(
        step_new("isolate", "Isolate null cart state", TrailStepState.Done)
            .with_title_zh("定位空购物车边界状态")
            .with_tool("github")
            .with_duration("19s"),
    );

    var patch_subs: TrailSubstep[..4] = [];
    patch_subs.push(
        substep_new("Found the empty-cart case")
            .with_title_zh("定位空购物车触发分支")
            .with_detail("cart.ts:142")
            .with_state(TrailSubstepState.Done),
    );
    patch_subs.push(
        substep_new("Added a guard and 2 tests")
            .with_title_zh("补充空值守卫与 2 项测试")
            .with_detail("+18 −3")
            .with_state(TrailSubstepState.Done),
    );
    patch_subs.push(
        substep_new("Running the test suite")
            .with_title_zh("运行回归测试套件")
            .with_detail("182/214")
            .with_state(TrailSubstepState.Running),
    );

    out.push(
        step_new("patch", "Patch the checkout form", TrailStepState.Running)
            .with_title_zh("修补结算表单逻辑")
            .with_tool("github")
            .with_status("Testing")
            .with_status_zh("测试中")
            .with_elapsed_offset_secs(24)
            .with_substeps(patch_subs),
    );
    out.push(
        step_new("pr", "Open a pull request", TrailStepState.Pending)
            .with_title_zh("发起合并请求")
            .with_tool("github")
            .with_gate(true)
            .with_ask("Open PR #482 against main – 3 files, 214 tests passing")
            .with_ask_zh("向 main 分支发起 PR #482 —— 涉及 3 个文件，214 项测试通过"),
    );
    out
}

// --- Internal ID Set & Done-Clock Records ---

struct TrailIdKey {
    id: u8[..32] = [],
}

struct TrailDoneClock {
    step_id: u8[..32] = [],
    clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
}

fn id_set_contains(items: const TrailIdKey[:], target: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < items.len {
        if bytes_eq(items[idx].id, target) { return true; }
        idx += 1;
    }
    false
}

fn id_set_insert(items: TrailIdKey[..16]&, target: const u8[:]) {
    if id_set_contains(items, target) { return; }
    if items.len < MAX_STEPS {
        items.push(TrailIdKey { id: buf32(target) });
    }
}

fn id_set_remove(items: TrailIdKey[..16]&, target: const u8[:]) {
    var pos: i64 = -1;
    var idx: i64 = 0;
    while idx < items.len {
        if bytes_eq(items[idx].id, target) {
            pos = idx;
            break;
        }
        idx += 1;
    }
    if pos < 0 { return; }
    var shift = pos;
    while shift + 1 < items.len {
        items[shift] = items[shift + 1];
        shift += 1;
    }
    items.resize(items.len - 1);
}

fn find_done_clock_idx(clocks: const TrailDoneClock[:], step_id: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < clocks.len {
        if bytes_eq(clocks[idx].step_id, step_id) {
            return idx;
        }
        idx += 1;
    }
    -1
}

fn restart_done_clock(clocks: TrailDoneClock[..16]&, step_id: const u8[:], rm: bool) {
    let existing = find_done_clock_idx(clocks, step_id);
    if existing >= 0 {
        clocks[existing].clock.restart(rm);
        return;
    }
    if clocks.len < MAX_STEPS {
        var clk = kui_ui::phase_clock_new();
        clk.restart(rm);
        clocks.push(TrailDoneClock {
            step_id: buf32(step_id),
            clock: clk,
        });
    }
}

// --- Primary Component State ---

struct AgentTrail {
    id_buf: u8[..48] = [],
    has_title: bool = true,
    title: u8[..128] = [],
    show_header: bool = true,
    has_agent: bool = true,
    agent: TrailAgent = TrailAgent {},
    steps: TrailStep[..16] = [],
    expanded_ids: TrailIdKey[..16] = [],
    unfolded_sub_ids: TrailIdKey[..16] = [],
    has_open_ask: bool = false,
    open_ask_id: u8[..32] = [],
    has_hovered_step: bool = false,
    hovered_step: u8[..32] = [],
    has_pressed_step: bool = false,
    pressed_step: u8[..32] = [],
    done_clocks: TrailDoneClock[..16] = [],
    started_at: f64 = -1.0,
    loading: bool = false,
    empty: bool = false,
    event_log: AgentTrailEvent[..16] = [],
}

fn init_expanded_and_ask(st: AgentTrail&, items: const TrailStep[:]) {
    st.expanded_ids.resize(0);
    st.unfolded_sub_ids.resize(0);
    st.has_open_ask = false;
    st.open_ask_id.resize(0);
    var idx: i64 = 0;
    while idx < items.len {
        if items[idx].state == TrailStepState.Running && items[idx].substeps.len > 0 {
            id_set_insert(st.expanded_ids, items[idx].id);
        }
        if items[idx].state == TrailStepState.Waiting {
            st.has_open_ask = true;
            st.open_ask_id = items[idx].id;
        }
        idx += 1;
    }
}

fn new(id: const u8[:] = "agent-trail") -> AgentTrail {
    let default_steps = default_trail_steps();
    var st = AgentTrail {
        id_buf: buf48(id),
        has_title: true,
        title: buf128("Fix the checkout crash"),
        show_header: true,
        has_agent: true,
        agent: agent_new("Claude Code", "claude"),
        steps: default_steps,
        expanded_ids: [],
        unfolded_sub_ids: [],
        has_open_ask: false,
        open_ask_id: [],
        has_hovered_step: false,
        hovered_step: [],
        has_pressed_step: false,
        pressed_step: [],
        done_clocks: [],
        started_at: kui_ui::now_secs(),
        loading: false,
        empty: false,
        event_log: [],
    };
    init_expanded_and_ask(st, st.steps);
    st
}

fn populate_default_trail(st: AgentTrail&) {
    st = new("agent-trail");
}

// --- Builders (1:1 with agent_trail.rs) ---

fn with_title(st: AgentTrail, title: const u8[:]) -> AgentTrail {
    var out = st;
    out.has_title = true;
    out.title = buf128(title);
    out.show_header = true;
    out
}

fn without_header(st: AgentTrail) -> AgentTrail {
    var out = st;
    out.show_header = false;
    out
}

fn with_agent(st: AgentTrail, agent: TrailAgent) -> AgentTrail {
    var out = st;
    out.has_agent = true;
    out.agent = agent;
    out
}

fn with_agent(st: AgentTrail, show: bool, agent: TrailAgent) -> AgentTrail {
    var out = st;
    out.has_agent = show;
    out.agent = agent;
    out
}

fn without_agent(st: AgentTrail) -> AgentTrail {
    var out = st;
    out.has_agent = false;
    out
}

fn with_steps(st: AgentTrail, items: const TrailStep[:]) -> AgentTrail {
    var out = st;
    out.steps.resize(0);
    var idx: i64 = 0;
    while idx < items.len && out.steps.len < MAX_STEPS {
        out.steps.push(items[idx]);
        idx += 1;
    }
    init_expanded_and_ask(out, out.steps);
    out
}

fn with_expanded(st: AgentTrail, ids: const (const u8[:])[:]) -> AgentTrail {
    var out = st;
    out.expanded_ids.resize(0);
    var idx: i64 = 0;
    while idx < ids.len {
        id_set_insert(out.expanded_ids, ids[idx]);
        idx += 1;
    }
    out
}

fn with_loading(st: AgentTrail, loading: bool) -> AgentTrail {
    var out = st;
    out.loading = loading;
    out
}

fn with_empty(st: AgentTrail, empty: bool) -> AgentTrail {
    var out = st;
    out.empty = empty;
    out
}

// --- Getters, Queries, Events, & Mutators ---

fn id(st: const AgentTrail&) -> const u8[:] {
    st.id_buf
}

fn steps(st: const AgentTrail&) -> const TrailStep[:] {
    st.steps
}

fn count_done_steps(items: const TrailStep[:]) -> i64 {
    var done: i64 = 0;
    var idx: i64 = 0;
    while idx < items.len {
        if items[idx].state == TrailStepState.Done {
            done += 1;
        }
        idx += 1;
    }
    done
}

fn progress_counts(st: const AgentTrail&) -> i64, i64 {
    return count_done_steps(st.steps), st.steps.len;
}

fn is_step_expanded(st: const AgentTrail&, step_id: const u8[:]) -> bool {
    id_set_contains(st.expanded_ids, step_id)
}

fn is_substeps_unfolded(st: const AgentTrail&, step_id: const u8[:]) -> bool {
    id_set_contains(st.unfolded_sub_ids, step_id)
}

fn open_ask_step_id(st: const AgentTrail&) -> const u8[:], bool {
    return st.open_ask_id, st.has_open_ask;
}

fn emit_event(st: AgentTrail&, ev: AgentTrailEvent) {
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

fn events(st: const AgentTrail&) -> const AgentTrailEvent[:] {
    st.event_log
}

fn clear_events(st: AgentTrail&) {
    st.event_log.resize(0);
}

fn drain_events(st: AgentTrail&) -> AgentTrailEvent[..16] {
    let out = st.event_log;
    st.event_log.resize(0);
    out
}

fn set_loading(st: AgentTrail&, loading: bool) {
    st.loading = loading;
}

fn set_empty(st: AgentTrail&, empty: bool) {
    st.empty = empty;
}

fn find_step_index_by_id(items: const TrailStep[:], step_id: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < items.len {
        if bytes_eq(items[idx].id, step_id) {
            return idx;
        }
        idx += 1;
    }
    -1
}

fn toggle_step_expanded(st: AgentTrail&, step_id: const u8[:]) {
    var now_open = false;
    if id_set_contains(st.expanded_ids, step_id) {
        id_set_remove(st.expanded_ids, step_id);
        now_open = false;
    } else {
        id_set_insert(st.expanded_ids, step_id);
        now_open = true;
    }
    st.emit_event(AgentTrailEvent.ToggleExpanded {
        step_id: buf32(step_id),
        expanded: now_open,
    });
}

fn approve_step_with_motion(st: AgentTrail&, step_id: const u8[:], rm: bool) {
    let pos = find_step_index_by_id(st.steps, step_id);
    if pos < 0 { return; }
    st.steps[pos].state = TrailStepState.Done;
    if !st.steps[pos].has_duration {
        st.steps[pos].has_duration = true;
        st.steps[pos].duration = buf24("2s");
    }
    let sid = st.steps[pos].id;
    restart_done_clock(st.done_clocks, sid, rm);
    if st.has_open_ask && bytes_eq(st.open_ask_id, step_id) {
        st.has_open_ask = false;
        st.open_ask_id.resize(0);
    }
    st.emit_event(AgentTrailEvent.Approve { step_id: sid });
}

fn approve_step(st: AgentTrail&, step_id: const u8[:]) {
    approve_step_with_motion(st, step_id, kui::disabled_motion());
}

fn decline_step(st: AgentTrail&, step_id: const u8[:]) {
    let pos = find_step_index_by_id(st.steps, step_id);
    if pos < 0 { return; }
    st.steps[pos].state = TrailStepState.Declined;
    let sid = st.steps[pos].id;
    if st.has_open_ask && bytes_eq(st.open_ask_id, step_id) {
        st.has_open_ask = false;
        st.open_ask_id.resize(0);
    }
    st.emit_event(AgentTrailEvent.Decline { step_id: sid });
}

fn toggle_open_ask(st: AgentTrail&, step_id: const u8[:]) {
    if st.has_open_ask && bytes_eq(st.open_ask_id, step_id) {
        st.has_open_ask = false;
        st.open_ask_id.resize(0);
    } else {
        st.has_open_ask = true;
        st.open_ask_id = buf32(step_id);
    }
}

// --- Visual, Shadow, & Artwork Helpers ---

fn trail_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.055), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

fn trail_medallion_shadow() -> kgpui::BoxShadow {
    kui_ui::box_shadow(kgpui::black().opacity(0.06), kui_ui::point(0.0, 1.0), 1.5, 0.0)
}

fn pro_chrome_fade(accent: kgpui::Hsla, card_bg: kgpui::Hsla) -> kgpui::Hsla {
    kui::pro_mix_color(accent, card_bg, 0.65)
}

// Resolve full multicolor app artwork or provider BrandMark (1:1 with Rust `pro_app_artwork`).
fn trail_app_artwork(
    ui: kui_ui::Ui&,
    name: const u8[:],
    side: f32,
    fallback_color: kgpui::Hsla,
) -> kui_ui::El, bool {
    if name.len == 0 {
        return kui_ui::div(ui), false;
    }
    let art = kui::pro_app_artwork(name);
    if art.len > 0 {
        return kui_ui::svg_el(ui, art, side, 24.0, fallback_color), true;
    }
    let bm, ok = kui::infer_app_brand(name);
    if ok {
        return kui::brand_mark_el(ui, bm, side, fallback_color), true;
    }
    return kui_ui::div(ui), false;
}

// --- Geometry Samplers (1:1 with agent_trail.rs L733-824) ---

fn sample_substep_branch_wire(
    x_main: f32,
    x_sub: f32,
    total_sub_h: f32,
    has_next_step: bool,
) -> kgpui::Point[..64] {
    var pts: kgpui::Point[..64] = [];
    let y0: f32 = -8.0;
    let y_bend_in: f32 = 6.0;

    var i: i64 = 0;
    while i <= 14 {
        let u = (i as f32) / 14.0;
        let inv = 1.0 - u;
        let cx1 = x_main;
        let cy1 = y0 + 8.0;
        let cx2 = x_sub;
        let cy2 = y_bend_in - 8.0;
        let px_x = inv * inv * inv * x_main
            + 3.0 * inv * inv * u * cx1
            + 3.0 * inv * u * u * cx2
            + u * u * u * x_sub;
        let py_y = inv * inv * inv * y0
            + 3.0 * inv * inv * u * cy1
            + 3.0 * inv * u * u * cy2
            + u * u * u * y_bend_in;
        pts.push(kui_ui::point(px_x, py_y));
        i += 1;
    }

    let spine_end_y: f32 = if has_next_step {
        max(total_sub_h - 6.0, y_bend_in)
    } else {
        max(total_sub_h - SUB_ROW_H * 0.5, y_bend_in)
    };

    var j: i64 = 1;
    while j <= 16 {
        let u = (j as f32) / 16.0;
        pts.push(kui_ui::point(x_sub, y_bend_in + (spine_end_y - y_bend_in) * u));
        j += 1;
    }

    if has_next_step {
        let y_out_end = total_sub_h + 8.0;
        var k: i64 = 1;
        while k <= 14 {
            let u = (k as f32) / 14.0;
            let inv = 1.0 - u;
            let cx1 = x_sub;
            let cy1 = spine_end_y + 8.0;
            let cx2 = x_main;
            let cy2 = y_out_end - 8.0;
            let px_x = inv * inv * inv * x_sub
                + 3.0 * inv * inv * u * cx1
                + 3.0 * inv * u * u * cx2
                + u * u * u * x_main;
            let py_y = inv * inv * inv * spine_end_y
                + 3.0 * inv * inv * u * cy1
                + 3.0 * inv * u * u * cy2
                + u * u * u * y_out_end;
            pts.push(kui_ui::point(px_x, py_y));
            k += 1;
        }
    }
    pts
}

fn sample_spark_path_to_substep(
    x_main: f32,
    x_sub: f32,
    target_sub_y: f32,
) -> kgpui::Point[..64] {
    var pts: kgpui::Point[..64] = [];
    let y0: f32 = -8.0;
    let y_bend_in: f32 = 6.0;

    var i: i64 = 0;
    while i <= 18 {
        let u = (i as f32) / 18.0;
        let inv = 1.0 - u;
        let cx1 = x_main;
        let cy1 = y0 + 8.0;
        let cx2 = x_sub;
        let cy2 = y_bend_in - 8.0;
        let px_x = inv * inv * inv * x_main
            + 3.0 * inv * inv * u * cx1
            + 3.0 * inv * u * u * cx2
            + u * u * u * x_sub;
        let py_y = inv * inv * inv * y0
            + 3.0 * inv * inv * u * cy1
            + 3.0 * inv * u * u * cy2
            + u * u * u * y_bend_in;
        pts.push(kui_ui::point(px_x, py_y));
        i += 1;
    }

    let end_y = max(target_sub_y, y_bend_in + 1.0);
    var j: i64 = 1;
    while j <= 22 {
        let u = (j as f32) / 22.0;
        pts.push(kui_ui::point(x_sub, y_bend_in + (end_y - y_bend_in) * u));
        j += 1;
    }
    pts
}

// --- Vector Canvas Helpers (libtcc -O2 safe slice loops) ---

fn stroke_polyline_into(
    dl: kui_ui::DrawList&,
    pts: const kgpui::Point[:],
    stroke_w: f32,
    color: kgpui::Hsla,
    round_caps: bool,
) {
    if pts.len < 2 { return; }
    var pb = kui_ui::PathBuilder { .. };
    var idx: i64 = 0;
    while idx < pts.len {
        if idx == 0 {
            pb.move_to(pts[idx]);
        } else {
            pb.line_to(pts[idx]);
        }
        idx += 1;
    }
    pb.stroke_into(dl, stroke_w, color, round_caps);
}

fn paint_spark_segments_into(
    dl: kui_ui::DrawList&,
    spark_pts: const kgpui::Point[:],
    loop_phase: f32,
    accent: kgpui::Hsla,
) {
    if spark_pts.len < 3 { return; }
    let seg_n = spark_pts.len - 1;
    let seg_f = seg_n as f32;
    let travel_u = kui_ui::clampf(loop_phase / 0.62, 0.0, 1.35);
    let head_pos = kui::pro_ease(min(1.0, travel_u)) * seg_f
        + max(0.0, travel_u - 1.0) * (seg_f * 0.85);
    let tail_len = max(6.0, seg_f * 0.42);

    var idx: i64 = 0;
    while idx < seg_n {
        let pos = (idx as f32) + 0.5;
        let behind = head_pos - pos;
        if behind >= -0.8 && behind <= tail_len {
            var alpha: f32 = 0.0;
            if behind < 0.0 {
                alpha = kui_ui::clamp01(1.0 + behind / 0.8);
            } else {
                let u = kui_ui::clamp01(1.0 - behind / tail_len);
                alpha = u * u;
            }
            if alpha > 0.02 {
                var seg = kui_ui::PathBuilder { .. };
                seg.move_to(spark_pts[idx]);
                seg.line_to(spark_pts[idx + 1]);
                seg.stroke_into(dl, 1.6 + 0.4 * alpha, accent.opacity(alpha), true);
            }
        }
        idx += 1;
    }
}

fn paint_substep_wire_canvas(
    ui: kui_ui::Ui&,
    total_h: f32,
    has_next: bool,
    wire_color: kgpui::Hsla,
    parent_step_running: bool,
    rm: bool,
    running_vis_idx: i64,
    loop_phase: f32,
    accent: kgpui::Hsla,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    let wire_pts = sample_substep_branch_wire(MAIN_RAIL_X, SUB_RAIL_X, total_h, has_next);
    stroke_polyline_into(dl, wire_pts, 1.5, wire_color, true);

    if parent_step_running && !rm && running_vis_idx >= 0 {
        let target_y = 2.0 + running_vis_idx * SUB_ROW_H + SUB_ROW_H * 0.5;
        let spark_pts = sample_spark_path_to_substep(MAIN_RAIL_X, SUB_RAIL_X, target_y);
        paint_spark_segments_into(dl, spark_pts, loop_phase, accent);

        // Arrival ring bloom at running sub-step dot (`0.50..=0.88` of cycle)
        if loop_phase >= 0.50 && loop_phase <= 0.88 {
            let rt = (loop_phase - 0.50) / 0.38;
            let ring_r = 2.5 + 5.0 * kui::pro_ease(rt);
            let ring_alpha = (1.0 - rt) * 0.55;
            var ring = kui_ui::PathBuilder { .. };
            var k: i64 = 0;
            while k <= 20 {
                let a = (k / 20.0) * TAU_F;
                let pt = kui_ui::point(
                    SUB_RAIL_X + ring_r * (cos(a as f64) as f32),
                    target_y + ring_r * (sin(a as f64) as f32),
                );
                if k == 0 { ring.move_to(pt); } else { ring.line_to(pt); }
                k += 1;
            }
            ring.stroke_into(dl, 1.35, accent.opacity(ring_alpha), true);
        }
    }

    kui_ui::canvas_el(ui, 40.0, total_h, dl.vertices)
        .absolute()
        .top(0.0)
        .left(0.0)
}

fn draw_running_marker_canvas(
    ui: kui_ui::Ui&,
    spin_angle: f32,
    accent: kgpui::Hsla,
    wash: kgpui::Hsla,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    let cx: f32 = 8.0;
    let cy: f32 = 8.0;
    let r: f32 = 6.25;

    var track = kui_ui::PathBuilder { .. };
    var i: i64 = 0;
    while i <= 28 {
        let a = (i / 28.0) * TAU_F;
        let pt = kui_ui::point(
            cx + r * (cos(a as f64) as f32),
            cy + r * (sin(a as f64) as f32),
        );
        if i == 0 { track.move_to(pt); } else { track.line_to(pt); }
        i += 1;
    }
    track.stroke_into(dl, 1.55, wash, false);

    let arc_sweep = TAU_F * 0.30;
    var arc = kui_ui::PathBuilder { .. };
    var j: i64 = 0;
    while j <= 12 {
        let a = spin_angle + (j / 12.0) * arc_sweep;
        let pt = kui_ui::point(
            cx + r * (cos(a as f64) as f32),
            cy + r * (sin(a as f64) as f32),
        );
        if j == 0 { arc.move_to(pt); } else { arc.line_to(pt); }
        j += 1;
    }
    arc.stroke_into(dl, 1.65, accent, true);

    kui_ui::canvas_el(ui, 16.0, 16.0, dl.vertices).flex_none()
}

fn draw_gate_ring_canvas(
    ui: kui_ui::Ui&,
    orange: kgpui::Hsla,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    let cx: f32 = 8.0;
    let cy: f32 = 8.0;
    let r: f32 = 6.25;

    var d: i64 = 0;
    while d < 8 {
        let a0 = (d / 8.0) * TAU_F - HALF_PI_F;
        let a1 = a0 + (TAU_F / 8.0) * 0.52;
        var seg = kui_ui::PathBuilder { .. };
        var k: i64 = 0;
        while k <= 4 {
            let a = a0 + (a1 - a0) * (k / 4.0);
            let pt = kui_ui::point(
                cx + r * (cos(a as f64) as f32),
                cy + r * (sin(a as f64) as f32),
            );
            if k == 0 { seg.move_to(pt); } else { seg.line_to(pt); }
            k += 1;
        }
        seg.stroke_into(dl, 1.55, orange, true);
        d += 1;
    }

    kui_ui::canvas_el(ui, 16.0, 16.0, dl.vertices).flex_none()
}

fn paint_step_marker(
    ui: kui_ui::Ui&,
    check_eid: u64,
    done_drawn: bool,
    state: TrailStepState,
    gate: bool,
    spin_angle: f32,
    accent: kgpui::Hsla,
    wash: kgpui::Hsla,
    rail_line: kgpui::Hsla,
    card_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    match state {
        Done => kui_ui::div(ui)
            .size(16.0)
            .rounded_full()
            .bg(wash)
            .flex_row()
            .items_center()
            .justify_center()
            .child(kui::pro_check_draw(ui, check_eid, done_drawn, 13.5, false, accent)),
        Running => draw_running_marker_canvas(ui, spin_angle, accent, wash),
        Pending => {
            if gate {
                draw_gate_ring_canvas(ui, p.orange)
            } else {
                kui_ui::div(ui)
                    .size(16.0)
                    .rounded_full()
                    .bg(card_bg)
                    .border(1.5)
                    .border_color(rail_line)
            }
        },
        Waiting => kui_ui::div(ui)
            .size(16.0)
            .rounded_full()
            .bg(p.amber_soft)
            .flex_row()
            .items_center()
            .justify_center()
            .child(kui_ui::svg_el(ui, PAUSE_MARK_SVG, 16.0, 16.0, p.amber_ink)),
        Failed => kui_ui::div(ui)
            .size(16.0)
            .rounded_full()
            .bg(p.red_soft)
            .flex_row()
            .items_center()
            .justify_center()
            .child(kui_ui::svg_el(ui, FAIL_MARK_SVG, 16.0, 16.0, p.red)),
        Declined => kui_ui::div(ui)
            .size(16.0)
            .rounded_full()
            .bg(rail_line.opacity(0.35))
            .flex_row()
            .items_center()
            .justify_center()
            .child(kui_ui::svg_el(ui, DASH_MARK_SVG, 16.0, 16.0, p.muted)),
    }
}

// Compact tactile action button (exact match to Rust `pro_btn(..., small: true)` -> h=28, px=9, r=7).
fn trail_action_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    label: const u8[:],
    has_icon: bool,
    icon: kui::ProIcon,
    style_kind: kui::ProBtnStyle,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let hov_t = kui::pro_snappy(ui, kui_ui::eid_child(eid, "hov"), ui.is_hovered(eid));
    let prs_t = kui::pro_snappy(ui, kui_ui::eid_child(eid, "prs"), ui.control_pressed(eid));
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
    let fg_c = match style_kind {
        Primary => p.on_primary,
        Danger => p.red_ink,
        Ghost => p.text,
        _ => p.ink,
    };
    let bc = match style_kind {
        Primary => kgpui::transparent_black(),
        Ghost => kgpui::transparent_black(),
        Danger => p.red.opacity(0.28),
        _ => p.line_strong,
    };
    let bg_c = kui::pro_mix_color(bg_rest, bg_hov, hov_t);
    var btn = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(label)
        .tab_index(0)
        .relative()
        .top(if rm { 0.0 } else { 0.5 * prs_t })
        .h(28.0)
        .px_pad(9.0)
        .flex_none()
        .flex_row()
        .items_center()
        .justify_center()
        .gap(5.0)
        .rounded(7.0)
        .bg(bg_c)
        .cursor_pointer()
        .focus_ring(p.focus);
    if bc.a > 0.001 {
        btn = btn.border_1().border_color(bc);
    }
    if has_icon {
        btn = btn.child(kui::pro_icon(ui, icon, 13.0, fg_c));
    }
    btn.child(
        kui_ui::text_el(ui, label)
            .text_size(12.5)
            .font_medium()
            .text_color(fg_c)
            .whitespace_nowrap(),
    )
}

// --- Step State / Localization Helpers ---

fn step_can_open_ask(step: const TrailStep&) -> bool {
    (step.gate && (step.state == TrailStepState.Pending || step.state == TrailStepState.Waiting))
        || step.state == TrailStepState.Waiting
}

fn step_display_title(ui: const kui_ui::Ui&, step: const TrailStep&) -> const u8[:] {
    if step.title.len == 0 {
        return kui::tr(ui, "Untitled step", "未命名步骤");
    }
    if step.has_title_zh && step.title_zh.len > 0 {
        return kui::tr(ui, step.title, step.title_zh);
    }
    step.title
}

fn step_display_status(ui: const kui_ui::Ui&, step: const TrailStep&) -> const u8[:] {
    if step.has_status && step.status.len > 0 {
        if step.has_status_zh && step.status_zh.len > 0 {
            return kui::tr(ui, step.status, step.status_zh);
        }
        return step.status;
    }
    kui::tr(ui, "Working", "执行中")
}

fn step_display_ask(ui: const kui_ui::Ui&, step: const TrailStep&) -> const u8[:] {
    if step.has_ask && step.ask.len > 0 {
        if step.has_ask_zh && step.ask_zh.len > 0 {
            return kui::tr(ui, step.ask, step.ask_zh);
        }
        return step.ask;
    }
    kui::tr(
        ui,
        "Approve this gated action before the agent continues?",
        "确认允许智能体执行此受控步骤？",
    )
}

fn substep_display_title(ui: const kui_ui::Ui&, sub: const TrailSubstep&) -> const u8[:] {
    if sub.title.len == 0 {
        return kui::tr(ui, "Untitled step", "未命名子步骤");
    }
    if sub.has_title_zh && sub.title_zh.len > 0 {
        return kui::tr(ui, sub.title, sub.title_zh);
    }
    sub.title
}

fn any_step_running(items: const TrailStep[:]) -> bool {
    var idx: i64 = 0;
    while idx < items.len {
        if items[idx].state == TrailStepState.Running { return true; }
        idx += 1;
    }
    false
}

fn find_running_visible_idx(
    visible: const VisibleSubstepItem[:],
    substeps: const TrailSubstep[:],
) -> i64 {
    var idx: i64 = 0;
    while idx < visible.len {
        let is_run = match visible[idx] {
            Substep si => si.index >= 0 && si.index < substeps.len
                && substeps[si.index].state == TrailSubstepState.Running,
            _ => false,
        };
        if is_run { return idx; }
        idx += 1;
    }
    -1
}

// --- Pre-Render Interaction Dispatch ---

fn check_substep_fold_clicks(
    st: AgentTrail&,
    ui: const kui_ui::Ui&,
    base: u64,
    step_id: const u8[:],
    visible: const VisibleSubstepItem[:],
    key_act: bool,
) {
    var v_idx: i64 = 0;
    while v_idx < visible.len {
        match visible[v_idx] {
            FoldEarlier _ => {
                let fm_eid = fold_more_eid(base, step_id, v_idx);
                if ui.was_clicked(fm_eid) || (key_act && ui.is_focused(fm_eid)) {
                    id_set_insert(st.unfolded_sub_ids, step_id);
                    return;
                }
            },
            FoldMore _ => {
                let fm_eid = fold_more_eid(base, step_id, v_idx);
                if ui.was_clicked(fm_eid) || (key_act && ui.is_focused(fm_eid)) {
                    id_set_insert(st.unfolded_sub_ids, step_id);
                    return;
                }
            },
            ShowFewer => {
                let ff_eid = fold_fewer_eid(base, step_id);
                if ui.was_clicked(ff_eid) || (key_act && ui.is_focused(ff_eid)) {
                    id_set_remove(st.unfolded_sub_ids, step_id);
                    return;
                }
            },
            Substep _ => {},
        }
        v_idx += 1;
    }
}

fn update_interactions(
    st: AgentTrail&,
    ui: const kui_ui::Ui&,
    base: u64,
    rm: bool,
) {
    let key_activate = ui.key_pressed_named("Return")
        || ui.key_pressed_named("Enter")
        || ui.key_pressed_named("Space")
        || ui.key_pressed_named(" ");
    let esc_pressed = ui.key_pressed_named("Escape");

    st.has_hovered_step = false;
    st.hovered_step.resize(0);
    st.has_pressed_step = false;
    st.pressed_step.resize(0);

    var idx: i64 = 0;
    while idx < st.steps.len {
        let step_id = st.steps[idx].id;
        let has_subs = st.steps[idx].substeps.len > 0;
        let can_ask = step_can_open_ask(st.steps[idx]);
        let is_waiting = st.steps[idx].state == TrailStepState.Waiting;
        let is_interactive = has_subs || can_ask;

        let r_eid = step_row_eid(base, step_id);
        let n_eid = needs_btn_eid(base, step_id);
        let dec_eid = ask_dec_eid(base, step_id);
        let app_eid = ask_app_eid(base, step_id);

        if ui.is_hovered(r_eid) || (is_waiting && ui.is_hovered(n_eid)) {
            st.has_hovered_step = true;
            st.hovered_step = step_id;
        }
        if is_interactive && ui.control_pressed(r_eid) {
            st.has_pressed_step = true;
            st.pressed_step = step_id;
        }

        // Handle Decline / Approve buttons inside open approval drawer
        if can_ask {
            let dec_hit = ui.was_clicked(dec_eid)
                || (key_activate && ui.is_focused(dec_eid) && !ui.was_clicked(dec_eid));
            let app_hit = ui.was_clicked(app_eid)
                || (key_activate && ui.is_focused(app_eid) && !ui.was_clicked(app_eid));
            if dec_hit {
                st.decline_step(step_id);
                idx += 1;
                continue;
            }
            if app_hit {
                approve_step_with_motion(st, step_id, rm);
                idx += 1;
                continue;
            }
        }

        // Handle "Needs you" tactile button on Waiting step
        if is_waiting {
            let needs_hit = ui.was_clicked(n_eid)
                || (key_activate && ui.is_focused(n_eid) && !ui.was_clicked(n_eid));
            if needs_hit {
                toggle_open_ask(st, step_id);
                idx += 1;
                continue;
            }
        }

        // Handle row click or keyboard Enter / Space activation
        if is_interactive {
            let row_hit = ui.was_clicked(r_eid)
                || (key_activate && ui.is_focused(r_eid) && !ui.was_clicked(r_eid));
            if row_hit {
                if has_subs {
                    st.toggle_step_expanded(step_id);
                } else if can_ask {
                    toggle_open_ask(st, step_id);
                }
            }
        }

        // Handle Escape to dismiss open approval drawer on focused row / child buttons
        if esc_pressed && st.has_open_ask && bytes_eq(st.open_ask_id, step_id) {
            let focus_matches = ui.is_focused(r_eid)
                || ui.is_focused(n_eid)
                || ui.is_focused(dec_eid)
                || ui.is_focused(app_eid)
                || ui.is_focused(base)
                || ui.focused_eid == 0;
            if focus_matches {
                st.has_open_ask = false;
                st.open_ask_id.resize(0);
            }
        }

        // Handle substep folding buttons (`+N earlier`, `+N more`, `Show fewer`)
        if has_subs && is_step_expanded(st, step_id) {
            let vis = compute_visible_substeps(
                st.steps[idx].substeps,
                is_substeps_unfolded(st, step_id),
            );
            check_substep_fold_clicks(st, ui, base, step_id, vis, key_activate);
        }

        idx += 1;
    }
}

// --- Header, Loading, & Empty Builders ---

fn build_header(
    ui: kui_ui::Ui&,
    base: u64,
    st: const AgentTrail&,
    done_count: i64,
    total_count: i64,
    accent: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    let task_label: const u8[:] = if st.has_title && st.title.len > 0 {
        if bytes_eq(st.title, "Fix the checkout crash") {
            kui::tr(ui, "Fix the checkout crash", "修复结算页崩溃")
        } else {
            st.title
        }
    } else {
        kui::tr(ui, "Agent run", "智能体运行")
    };

    var hdr = kui_ui::div(ui)
        .id_u64(header_eid(base))
        .w_full()
        .h(36.0)
        .px_pad(8.0)
        .flex_row()
        .items_center()
        .gap(10.0)
        .child(
            kui_ui::text_el(ui, task_label)
                .flex_1()
                .min_w_0()
                .truncate()
                .text_size(13.0)
                .line_height(20.0)
                .font_medium()
                .text_color(p.strong),
        );

    if st.has_agent {
        var chip = kui_ui::div(ui)
            .h(22.0)
            .pl(7.0)
            .pr(8.0)
            .flex_none()
            .rounded(5.0)
            .bg(p.hover)
            .flex_row()
            .items_center()
            .gap(6.0);
        if st.agent.has_logo && st.agent.logo.len > 0 {
            let mark, has_mark = trail_app_artwork(ui, st.agent.logo, 12.0, p.ink);
            if has_mark {
                chip = chip.child(mark);
            }
        }
        chip = chip.child(
            kui_ui::text_el(ui, st.agent.name)
                .text_size(12.0)
                .line_height(16.0)
                .text_color(p.text)
                .whitespace_nowrap(),
        );
        hdr = hdr.child(chip);
    }

    let frac: f32 = if total_count > 0 {
        (done_count as f32) / total_count
    } else {
        0.0
    };
    let shown_done_f, dy_done = kui::pro_rolling_value(ui, done_n_eid(base), done_count);
    let shown_done_i: i64 = floor(shown_done_f + 0.5) as i64;
    var done_buf: u8[..16] = [];
    done_buf.append(str(shown_done_i));
    var slash_buf: u8[..16] = [];
    slash_buf.append(str("/", total_count));

    hdr.child(
        kui_ui::div(ui)
            .flex_none()
            .flex_row()
            .items_center()
            .gap(6.0)
            .child(
                kui_ui::div(ui)
                    .w(36.0)
                    .flex_none()
                    .child(kui::pro_spring_bar_keyed(
                        ui,
                        hdr_bar_eid(base),
                        frac,
                        accent,
                        p.chip,
                        4.0,
                        2.0,
                    )),
            )
            .child(
                kui_ui::div(ui)
                    .flex_none()
                    .flex_row()
                    .items_center()
                    .child(
                        kui_ui::text_el(ui, done_buf)
                            .relative()
                            .top(dy_done)
                            .text_size(12.0)
                            .line_height(16.0)
                            .font_medium()
                            .text_color(p.ink)
                            .whitespace_nowrap(),
                    )
                    .child(
                        kui_ui::text_el(ui, slash_buf)
                            .text_size(12.0)
                            .line_height(16.0)
                            .text_color(p.muted)
                            .whitespace_nowrap(),
                    ),
            ),
    )
}

fn build_loading_rows(ui: kui_ui::Ui&, base: u64, phase: f32) -> kui_ui::El {
    var skel = kui_ui::div(ui)
        .id_u64(loading_eid(base))
        .w_full()
        .pt(6.0)
        .pb(4.0)
        .flex_col()
        .gap(4.0);
    var i: i64 = 0;
    while i < 4 {
        let fi = i as f32;
        let row_phase = phase + fi * 0.1;
        skel = skel.child(
            kui_ui::div(ui)
                .w_full()
                .h(STEP_ROW_H)
                .px_pad(8.0)
                .flex_row()
                .items_center()
                .gap(10.0)
                .child(kui::pro_skeleton_bar_shimmer(ui, 16.0, 16.0, 8.0, row_phase))
                .child(kui::pro_skeleton_bar_shimmer(ui, 20.0, 20.0, 10.0, row_phase))
                .child(kui::pro_skeleton_bar_shimmer(ui, 130.0 + fi * 18.0, 12.0, 4.0, row_phase))
                .child(kui_ui::div(ui).flex_1().min_w_0())
                .child(kui::pro_skeleton_bar_shimmer(ui, 32.0, 11.0, 4.0, row_phase)),
        );
        i += 1;
    }
    skel
}

fn build_empty_content(ui: kui_ui::Ui&, base: u64, p: kui::ProPalette) -> kui_ui::El {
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
                .child(kui::pro_icon(ui, kui::ProIcon.Activity, 18.0, p.muted)),
        )
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "No steps yet", "暂无执行步骤"))
                .text_size(14.0)
                .font_medium()
                .text_color(p.ink),
        )
        .child(
            kui_ui::text_el(
                ui,
                kui::tr(
                    ui,
                    "Steps and live sub-tasks appear here once the agent starts working.",
                    "智能体开始运行后，执行步骤与实时子任务将在此处展开。",
                ),
            )
                .max_w(320.0)
                .text_size(13.0)
                .line_height(19.0)
                .text_color(p.muted)
                .text_center(),
        )
}

// --- Substep List & Fold Builder (libtcc -O2 safe slice loops) ---

fn build_substeps_col(
    ui: kui_ui::Ui&,
    base: u64,
    step_id: const u8[:],
    substeps: const TrailSubstep[:],
    visible: const VisibleSubstepItem[:],
    parent_step_done: bool,
    parent_step_running: bool,
    has_next: bool,
    loop_phase: f32,
    rm: bool,
    accent: kgpui::Hsla,
    rail_line: kgpui::Hsla,
    card_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    let sub_count = visible.len;
    let total_h = sub_count * SUB_ROW_H + 4.0;
    let wire_color = if parent_step_done { accent } else { rail_line };
    let running_vis_idx = find_running_visible_idx(visible, substeps);
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;

    let wire_canvas = paint_substep_wire_canvas(
        ui,
        total_h,
        has_next,
        wire_color,
        parent_step_running,
        rm,
        running_vis_idx,
        loop_phase,
        accent,
    );

    var sub_col = kui_ui::div(ui)
        .w_full()
        .relative()
        .py_pad(2.0)
        .flex_col()
        .child(wire_canvas);

    var v_idx: i64 = 0;
    while v_idx < visible.len {
        match visible[v_idx] {
            Substep item => {
                if item.index >= 0 && item.index < substeps.len {
                    let sub .= substeps[item.index];
                    let dot_bg = match sub.state {
                        Running => accent,
                        Done => {
                            if parent_step_done {
                                accent
                            } else if p.dark {
                                kui_ui::rgb(0x636369)
                            } else {
                                kui_ui::rgb(0xb5b5ba)
                            }
                        },
                        Pending => card_bg,
                    };
                    let sub_fg = match sub.state {
                        Running => p.text,
                        Done => p.muted,
                        Pending => p.faint,
                    };
                    let sub_title = substep_display_title(ui, sub);

                    let sub_lead = if sub.state == TrailSubstepState.Done {
                        kui_ui::div(ui)
                            .ml(-3.5)
                            .flex_none()
                            .child(kui::pro_check_draw(
                                ui,
                                sub_chk_eid(base, step_id, item.index),
                                true,
                                12.0,
                                false,
                                if parent_step_done { accent } else { p.muted },
                            ))
                    } else {
                        var dot = kui_ui::div(ui)
                            .size(5.0)
                            .flex_none()
                            .rounded_full()
                            .bg(dot_bg);
                        if sub.state == TrailSubstepState.Pending {
                            dot = dot.border_1().border_color(p.faint);
                        }
                        dot
                    };

                    var srow = kui_ui::div(ui)
                        .w_full()
                        .h(SUB_ROW_H)
                        .pl(SUB_RAIL_X - 2.5)
                        .pr(8.0)
                        .flex_row()
                        .items_center()
                        .gap(if sub.state == TrailSubstepState.Done { 10.5 } else { 14.0 })
                        .child(sub_lead)
                        .child(
                            kui_ui::text_el(ui, sub_title)
                                .flex_1()
                                .min_w_0()
                                .truncate()
                                .text_size(12.0)
                                .line_height(16.0)
                                .text_color(sub_fg),
                        );

                    if sub.has_detail && sub.detail.len > 0 {
                        srow = srow.child(
                            kui_ui::div(ui)
                                .pl(8.0)
                                .flex_none()
                                .child(
                                    kui_ui::text_el(ui, sub.detail)
                                        .text_size(11.0)
                                        .line_height(16.0)
                                        .text_color(p.faint)
                                        .whitespace_nowrap(),
                                ),
                        );
                    }
                    sub_col = sub_col.child(srow);
                }
            },
            FoldEarlier fe => {
                var lbl: u8[..40] = [];
                if is_zh {
                    lbl.append(str("+前序 ", fe.count, " 项"));
                } else {
                    lbl.append(str("+", fe.count, " earlier"));
                }
                let fm_eid = fold_more_eid(base, step_id, v_idx);
                sub_col = sub_col.child(
                    kui_ui::div(ui)
                        .id_u64(fm_eid)
                        .role(kgpui::Role.Button)
                        .aria_label(lbl)
                        .tab_index(0)
                        .w_full()
                        .h(SUB_ROW_H)
                        .pl(SUB_RAIL_X - 2.5)
                        .pr(8.0)
                        .rounded(5.0)
                        .flex_row()
                        .items_center()
                        .gap(14.0)
                        .cursor_pointer()
                        .hover_bg(p.hover)
                        .focus_ring(p.focus)
                        .child(
                            kui_ui::div(ui)
                                .size(5.0)
                                .flex_none()
                                .rounded_full()
                                .bg(card_bg)
                                .border_1()
                                .border_color(p.faint),
                        )
                        .child(
                            kui_ui::text_el(ui, lbl)
                                .text_size(12.0)
                                .line_height(16.0)
                                .text_color(p.muted),
                        ),
                );
            },
            FoldMore fm => {
                var lbl: u8[..40] = [];
                if is_zh {
                    lbl.append(str("+后续 ", fm.count, " 项"));
                } else {
                    lbl.append(str("+", fm.count, " more"));
                }
                let fm_eid = fold_more_eid(base, step_id, v_idx);
                sub_col = sub_col.child(
                    kui_ui::div(ui)
                        .id_u64(fm_eid)
                        .role(kgpui::Role.Button)
                        .aria_label(lbl)
                        .tab_index(0)
                        .w_full()
                        .h(SUB_ROW_H)
                        .pl(SUB_RAIL_X - 2.5)
                        .pr(8.0)
                        .rounded(5.0)
                        .flex_row()
                        .items_center()
                        .gap(14.0)
                        .cursor_pointer()
                        .hover_bg(p.hover)
                        .focus_ring(p.focus)
                        .child(
                            kui_ui::div(ui)
                                .size(5.0)
                                .flex_none()
                                .rounded_full()
                                .bg(card_bg)
                                .border_1()
                                .border_color(p.faint),
                        )
                        .child(
                            kui_ui::text_el(ui, lbl)
                                .text_size(12.0)
                                .line_height(16.0)
                                .text_color(p.muted),
                        ),
                );
            },
            ShowFewer => {
                let lbl: const u8[:] = if is_zh { "收起部分" } else { "Show fewer" };
                let ff_eid = fold_fewer_eid(base, step_id);
                sub_col = sub_col.child(
                    kui_ui::div(ui)
                        .id_u64(ff_eid)
                        .role(kgpui::Role.Button)
                        .aria_label(lbl)
                        .tab_index(0)
                        .w_full()
                        .h(SUB_ROW_H)
                        .pl(SUB_RAIL_X - 2.5)
                        .pr(8.0)
                        .rounded(5.0)
                        .flex_row()
                        .items_center()
                        .gap(14.0)
                        .cursor_pointer()
                        .hover_bg(p.hover)
                        .focus_ring(p.focus)
                        .child(
                            kui_ui::div(ui)
                                .size(5.0)
                                .flex_none()
                                .rounded_full()
                                .bg(card_bg)
                                .border_1()
                                .border_color(p.faint),
                        )
                        .child(
                            kui_ui::text_el(ui, lbl)
                                .text_size(12.0)
                                .line_height(16.0)
                                .text_color(p.muted),
                        ),
                );
            },
        }
        v_idx += 1;
    }

    sub_col
}

// --- Step List Builder (libtcc -O2 safe slice loops) ---

fn build_step_right_meta(
    ui: kui_ui::Ui&,
    base: u64,
    step: const TrailStep&,
    ask_open: bool,
    elapsed_secs: f32,
    rm: bool,
    accent: kgpui::Hsla,
    card_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    match step.state {
        Done => {
            let dur: const u8[:] = if step.has_duration { step.duration } else { "" };
            kui_ui::text_el(ui, dur)
                .text_size(12.0)
                .line_height(16.0)
                .text_color(p.faint)
                .whitespace_nowrap()
        },
        Running => {
            let live_secs: u64 = step.elapsed_offset_secs
                + (floor(max(0.0, elapsed_secs) as f64) as u64);
            let status_word = step_display_status(ui, step);
            let fade_accent = pro_chrome_fade(accent, card_bg);

            let timer_el = if live_secs < 60 {
                let shown_f, dy_s = kui::pro_rolling_value(
                    ui,
                    run_sec_eid(base, step.id),
                    live_secs,
                );
                let shown_i: i64 = floor(shown_f + 0.5) as i64;
                var sec_buf: u8[..16] = [];
                sec_buf.append(str(shown_i, "s"));
                kui_ui::div(ui)
                    .min_w(26.0)
                    .flex_none()
                    .flex_row()
                    .justify_end()
                    .child(
                        kui_ui::text_el(ui, sec_buf)
                            .relative()
                            .top(dy_s)
                            .text_size(12.0)
                            .line_height(16.0)
                            .text_color(p.faint)
                            .whitespace_nowrap(),
                    )
            } else {
                let fmt_buf = format_trail_secs(live_secs);
                kui_ui::div(ui)
                    .min_w(26.0)
                    .flex_none()
                    .flex_row()
                    .justify_end()
                    .child(
                        kui_ui::text_el(ui, fmt_buf)
                            .text_size(12.0)
                            .line_height(16.0)
                            .text_color(p.faint)
                            .whitespace_nowrap(),
                    )
            };

            kui_ui::div(ui)
                .flex_none()
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(
                    kui_ui::div(ui)
                        .flex_none()
                        .child(kui::pro_shimmer_text(
                            ui,
                            step_shim_eid(base, step.id),
                            status_word,
                            accent,
                            fade_accent,
                            12.0,
                            16.0,
                        )),
                )
                .child(timer_el)
        },
        Waiting => {
            let n_eid = needs_btn_eid(base, step.id);
            let hov_t = kui::pro_snappy(ui, needs_hov_eid(base, step.id), ui.is_hovered(n_eid));
            let prs_t = kui::pro_snappy(ui, needs_prs_eid(base, step.id), ui.control_pressed(n_eid));
            let bg_c = kui::pro_mix_color(p.amber_soft, p.amber.opacity(0.24), hov_t);
            kui_ui::div(ui)
                .id_u64(n_eid)
                .role(kgpui::Role.Button)
                .aria_label(kui::tr(ui, "Needs your approval", "等待您的审批"))
                .tab_index(0)
                .expanded(ask_open)
                .relative()
                .top(if rm { 0.0 } else { 0.5 * prs_t })
                .h(20.0)
                .px_pad(7.0)
                .flex_none()
                .rounded(6.0)
                .bg(bg_c)
                .flex_row()
                .items_center()
                .gap(4.0)
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Needs you", "待您确认"))
                        .text_size(12.0)
                        .font_medium()
                        .text_color(p.amber_ink)
                        .whitespace_nowrap(),
                )
                .child(kui::pro_icon(
                    ui,
                    if ask_open { kui::ProIcon.ChevronUp } else { kui::ProIcon.ChevronDown },
                    11.0,
                    p.amber_ink,
                ))
        },
        Pending => {
            if step.gate {
                kui_ui::div(ui)
                    .h(20.0)
                    .px_pad(7.0)
                    .flex_none()
                    .rounded(6.0)
                    .bg(p.amber_soft)
                    .flex_row()
                    .items_center()
                    .child(
                        kui_ui::text_el(ui, kui::tr(ui, "Approval", "需审批"))
                            .text_size(12.0)
                            .font_medium()
                            .text_color(p.amber_ink)
                            .whitespace_nowrap(),
                    )
            } else {
                kui_ui::div(ui)
            }
        },
        Failed => kui_ui::text_el(ui, kui::tr(ui, "Failed", "失败"))
            .text_size(12.0)
            .line_height(16.0)
            .font_medium()
            .text_color(p.red)
            .whitespace_nowrap(),
        Declined => kui_ui::text_el(ui, kui::tr(ui, "Declined", "已拒绝"))
            .text_size(12.0)
            .line_height(16.0)
            .font_medium()
            .text_color(p.muted)
            .whitespace_nowrap(),
    }
}

fn build_steps_list(
    ui: kui_ui::Ui&,
    base: u64,
    st: AgentTrail&,
    elapsed_secs: f32,
    spin_angle: f32,
    loop_phase: f32,
    rm: bool,
    accent: kgpui::Hsla,
    wash: kgpui::Hsla,
    rail_line: kgpui::Hsla,
    logo_edge: kgpui::Hsla,
    card_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    let num_steps = st.steps.len;
    var list_col = kui_ui::div(ui)
        .id_u64(trail_list_eid(base))
        .role(kgpui::Role.List)
        .aria_label(kui::tr(ui, "Agent step trail", "智能体步骤轨迹"))
        .w_full()
        .pt(4.0)
        .flex_col();

    var idx: i64 = 0;
    while idx < num_steps {
        let step .= st.steps[idx];
        let step_id = step.id;
        let has_prev = idx > 0;
        let has_next = idx + 1 < num_steps;
        let prev_had_open_branch = idx > 0
            && st.steps[idx - 1].substeps.len > 0
            && is_step_expanded(st, st.steps[idx - 1].id);
        let prev_done = idx > 0 && st.steps[idx - 1].state == TrailStepState.Done;
        let cur_done = step.state == TrailStepState.Done;

        let has_substeps = step.substeps.len > 0;
        let is_open = has_substeps && is_step_expanded(st, step_id);
        let can_ask = step_can_open_ask(step);
        let ask_open = st.has_open_ask && bytes_eq(st.open_ask_id, step_id);
        let is_interactive = has_substeps || can_ask;
        let is_hovered = st.has_hovered_step && bytes_eq(st.hovered_step, step_id);
        let is_pressed = st.has_pressed_step && bytes_eq(st.pressed_step, step_id);

        let top_seg_color = if prev_done { accent } else { rail_line };
        let bot_seg_color = if cur_done { accent } else { rail_line };

        var done_drawn = false;
        if cur_done {
            if rm {
                done_drawn = true;
            } else {
                let clk_idx = find_done_clock_idx(st.done_clocks, step_id);
                if clk_idx >= 0 {
                    let clk_t, clk_moving = st.done_clocks[clk_idx].clock.time(0.28, rm);
                    if clk_moving {
                        ui.request_animation_frame();
                    }
                    done_drawn = clk_t > 0.012;
                } else {
                    done_drawn = true;
                }
            }
        }

        let marker_el = paint_step_marker(
            ui,
            step_chk_eid(base, step_id),
            done_drawn,
            step.state,
            step.gate,
            spin_angle,
            accent,
            wash,
            rail_line,
            card_bg,
            p,
        );

        let title_color = match step.state {
            Running => p.ink,
            Failed => p.ink,
            Waiting => p.ink,
            Done => p.text,
            Pending => p.muted,
            Declined => p.muted,
        };
        let title_text = step_display_title(ui, step);
        let declined = step.state == TrailStepState.Declined;

        let right_meta = build_step_right_meta(
            ui,
            base,
            step,
            ask_open,
            elapsed_secs,
            rm,
            accent,
            card_bg,
            p,
        );

        let r_eid = step_row_eid(base, step_id);
        var row = kui_ui::div(ui)
            .id_u64(r_eid)
            .role(if is_interactive { kgpui::Role.Button } else { kgpui::Role.ListItem })
            .aria_label(title_text)
            .w_full()
            .h(STEP_ROW_H)
            .px_pad(8.0)
            .rounded(6.0)
            .relative()
            .top(if is_interactive && is_pressed && !rm { 0.5 } else { 0.0 })
            .flex_row()
            .items_center()
            .bg(if is_interactive && is_pressed {
                p.chip
            } else if is_interactive && is_hovered {
                p.hover
            } else {
                kgpui::transparent_black()
            });

        if is_interactive {
            row = row
                .tab_index(0)
                .cursor_pointer()
                .focus_ring(p.focus);
            if has_substeps {
                row = row.expanded(is_open);
            } else if can_ask {
                row = row.expanded(ask_open);
            }
        }

        // Upper 8px connector (`top: 0..8`) unless first step or previous step ended with an open branch wire.
        if has_prev && !prev_had_open_branch {
            row = row.child(
                kui_ui::div(ui)
                    .absolute()
                    .top(0.0)
                    .left(MAIN_RAIL_X - 0.75)
                    .w(1.5)
                    .h((STEP_ROW_H - 16.0) * 0.5)
                    .bg(top_seg_color),
            );
        }

        // Lower 8px connector (`bottom: 0..8`) unless last step or this step opens a branch wire.
        if has_next && !is_open {
            row = row.child(
                kui_ui::div(ui)
                    .absolute()
                    .bottom(0.0)
                    .left(MAIN_RAIL_X - 0.75)
                    .w(1.5)
                    .h((STEP_ROW_H - 16.0) * 0.5)
                    .bg(bot_seg_color),
            );
        }

        // 1. Separate 16px status marker centered on `MAIN_RAIL_X`
        row = row.child(
            kui_ui::div(ui)
                .w(18.0)
                .h(16.0)
                .mr(14.0)
                .flex_none()
                .flex_row()
                .items_center()
                .justify_center()
                .child(marker_el),
        );

        // 2. Separate 20px circular tool medallion (`opacity 0.55` when Pending)
        if step.has_tool && step.tool.len > 0 {
            let mark, has_mark = trail_app_artwork(ui, step.tool, 11.0, p.ink);
            var med = kui_ui::div(ui)
                .size(20.0)
                .mr(6.0)
                .flex_none()
                .rounded_full()
                .bg(p.logo_tile)
                .border_1()
                .border_color(logo_edge)
                .opacity(if step.state == TrailStepState.Pending { 0.55 } else { 1.0 })
                .flex_row()
                .items_center()
                .justify_center();
            if !p.dark {
                med = med.shadow(trail_medallion_shadow());
            }
            if has_mark {
                med = med.child(mark);
            }
            row = row.child(med);
        }

        // 3. Step title (with true strikethrough when Declined) + optional disclosure chevron
        let raw_title_el = kui_ui::text_el(ui, title_text)
            .min_w_0()
            .flex_shrink(1.0)
            .truncate()
            .text_size(13.0)
            .line_height(20.0)
            .text_color(title_color);

        let title_node = if declined {
            kui_ui::div(ui)
                .relative()
                .min_w_0()
                .flex_shrink(1.0)
                .flex_row()
                .items_center()
                .overflow_hidden()
                .child(raw_title_el)
                .child(
                    kui_ui::div(ui)
                        .id_u64(step_strike_eid(base, step_id))
                        .absolute()
                        .left(0.0)
                        .right(0.0)
                        .top(10.0)
                        .h(1.0)
                        .bg(title_color),
                )
        } else {
            raw_title_el
        };

        var mid_cluster = kui_ui::div(ui)
            .flex_1()
            .min_w_0()
            .flex_row()
            .items_center()
            .child(title_node);

        if has_substeps {
            mid_cluster = mid_cluster.child(
                kui_ui::div(ui)
                    .ml(4.0)
                    .flex_none()
                    .opacity(if is_hovered || is_open { 0.85 } else { 0.0 })
                    .child(kui::pro_icon(
                        ui,
                        if is_open { kui::ProIcon.ChevronDown } else { kui::ProIcon.ChevronRight },
                        12.0,
                        p.faint,
                    )),
            );
        }

        row = row
            .child(mid_cluster)
            .child(
                kui_ui::div(ui)
                    .pl(12.0)
                    .flex_none()
                    .flex_row()
                    .items_center()
                    .justify_end()
                    .child(right_meta),
            );

        var step_block = kui_ui::div(ui)
            .w_full()
            .relative()
            .flex_col()
            .child(row);

        // Sub-steps disclosure with S-curved rail wire + traveling fading light pulse (`pro_fold`)
        if has_substeps {
            let fold_amt = kui::pro_phase(
                ui,
                subs_fold_phase_eid(base, step_id),
                is_open,
                0.24,
                0.20,
            );
            if is_open || fold_amt > 0.003 {
                let unfolded = is_substeps_unfolded(st, step_id);
                let visible_items = compute_visible_substeps(step.substeps, unfolded);
                let est_h = visible_items.len * SUB_ROW_H + 4.0;
                let sub_col = build_substeps_col(
                    ui,
                    base,
                    step_id,
                    step.substeps,
                    visible_items,
                    step.state == TrailStepState.Done,
                    step.state == TrailStepState.Running,
                    has_next,
                    loop_phase,
                    rm,
                    accent,
                    rail_line,
                    card_bg,
                    p,
                );
                step_block = step_block.child(kui::pro_fold(
                    ui,
                    subs_fold_eid(base, step_id),
                    fold_amt,
                    est_h,
                    sub_col,
                ));
            }
        }

        // Borderless indented inline approval drawer (`pro_fold`, maintains vertical rail if `has_next`)
        if can_ask {
            let ask_amt = kui::pro_phase(
                ui,
                ask_fold_phase_eid(base, step_id),
                ask_open,
                0.24,
                0.20,
            );
            if ask_open || ask_amt > 0.003 {
                let ask_prompt = step_display_ask(ui, step);
                let dec_btn = trail_action_btn(
                    ui,
                    ask_dec_eid(base, step_id),
                    kui::tr(ui, "Decline", "拒绝"),
                    false,
                    kui::ProIcon.Check,
                    kui::ProBtnStyle.Secondary,
                    rm,
                    p,
                );
                let app_btn = trail_action_btn(
                    ui,
                    ask_app_eid(base, step_id),
                    kui::tr(ui, "Approve", "批准"),
                    true,
                    kui::ProIcon.Check,
                    kui::ProBtnStyle.Primary,
                    rm,
                    p,
                );

                var drawer = kui_ui::div(ui)
                    .w_full()
                    .relative()
                    .pl(40.0)
                    .pr(8.0)
                    .pt(2.0)
                    .pb(8.0)
                    .flex_col()
                    .gap(8.0);

                if has_next {
                    drawer = drawer.child(
                        kui_ui::div(ui)
                            .absolute()
                            .top(0.0)
                            .bottom(0.0)
                            .left(MAIN_RAIL_X - 0.75)
                            .w(1.5)
                            .bg(rail_line),
                    );
                }

                drawer = drawer
                    .child(
                        kui_ui::text_el(ui, ask_prompt)
                            .text_size(12.0)
                            .line_height(17.0)
                            .text_color(p.text),
                    )
                    .child(
                        kui_ui::div(ui)
                            .w_full()
                            .flex_row()
                            .items_center()
                            .justify_end()
                            .gap(6.0)
                            .child(dec_btn)
                            .child(app_btn),
                    );

                step_block = step_block.child(kui::pro_fold(
                    ui,
                    ask_fold_eid(base, step_id),
                    ask_amt,
                    74.0,
                    drawer,
                ));
            }
        }

        list_col = list_col.child(step_block);
        idx += 1;
    }

    list_col
}

// --- Main Render Entry Points ---

fn render(st: AgentTrail&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();
    if st.started_at < 0.0 || now < st.started_at {
        st.started_at = now;
    }
    let elapsed_secs = max(0.0, (now - st.started_at) as f32);
    let base = kui_ui::eid_hash(if st.id_buf.len > 0 { st.id_buf } else { "agent-trail" });

    // Pre-render interaction handling (clicks, keyboard Enter/Space/Escape, hover/press)
    if !st.loading && !st.empty && st.steps.len > 0 {
        update_interactions(st, ui, base, rm);
    }

    let has_running = !st.empty && any_step_running(st.steps);
    if (has_running || st.loading) && !rm {
        ui.request_animation_frame();
    }

    // Exact Rust palette tokens (`agent_trail.rs` L840-870)
    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1e) } else { kui_ui::rgb(0xffffff) };
    let card_border = if p.dark {
        kgpui::hsla(0.0, 0.0, 1.0, 0.10)
    } else {
        kgpui::hsla(0.0, 0.0, 0.0, 0.065)
    };
    let accent = if p.dark { kui_ui::rgb(0x4fb0fe) } else { kui_ui::rgb(0x0190fe) };
    let wash = if p.dark { accent.opacity(0.18) } else { accent.opacity(0.12) };
    let rail_line = if p.dark {
        kgpui::hsla(0.0, 0.0, 1.0, 0.12)
    } else {
        kgpui::hsla(0.0, 0.0, 0.0, 0.10)
    };
    let logo_edge = if p.dark {
        kgpui::hsla(0.0, 0.0, 1.0, 0.12)
    } else {
        kgpui::hsla(0.0, 0.0, 0.0, 0.08)
    };

    var done_count: i64 = 0;
    var total_count: i64 = 0;
    if !st.empty {
        let dc, tc = st.progress_counts();
        done_count = dc;
        total_count = tc;
    }

    var card = kui_ui::div(ui)
        .id_u64(card_eid(base))
        .w_full()
        .max_w(392.0)
        .min_w_0()
        .pt(4.0)
        .px_pad(8.0)
        .pb(10.0)
        .rounded(12.0)
        .bg(card_bg)
        .border_1()
        .border_color(card_border)
        .shadow(trail_card_shadow(p.dark))
        .flex_col();

    if st.show_header {
        card = card.child(build_header(ui, base, st, done_count, total_count, accent, p));
    }

    if st.loading {
        let phase: f32 = if rm { 0.5 } else { frac_f32(elapsed_secs * 0.9) };
        card = card.child(build_loading_rows(ui, base, phase));
    } else if st.empty || st.steps.len == 0 {
        card = card.child(build_empty_content(ui, base, p));
    } else {
        let spin_angle: f32 = if rm {
            -QUARTER_PI_F
        } else {
            frac_f32(elapsed_secs / 0.90) * TAU_F - HALF_PI_F
        };
        let loop_phase: f32 = if rm {
            0.0
        } else {
            frac_f32(elapsed_secs / LOOP_SECS)
        };
        let list_col = build_steps_list(
            ui,
            base,
            st,
            elapsed_secs,
            spin_angle,
            loop_phase,
            rm,
            accent,
            wash,
            rail_line,
            logo_edge,
            card_bg,
            p,
        );
        card = card.child(list_col);
    }

    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .min_w_0()
        .flex_row()
        .justify_center()
        .child(card)
}

// Legacy argument-order compatibility overload.
fn render(ui: kui_ui::Ui&, st: AgentTrail&) -> kui_ui::El {
    render(st, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: AgentTrail[>..] = [];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("agent-trail"); }
    buf48(str("agent-trail-", slot))
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let _slot_idx = slot;
    while previews.len <= _slot_idx { previews.push(AgentTrail {}); }
    let st .= previews[_slot_idx];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        st = new(sid);
    }
    st.render(ui)
}
