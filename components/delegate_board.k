// DelegateBoard — Task delegation board with pointer drag-and-drop hand-off,
// live floating drag ghost, "Busy until …" proportional timeline previews,
// spinning active-task arcs, "+N" overflow hover tooltip popovers, keyboard
// shortcuts (1–4, Up/Down, Return/Space, Escape), and Auto routing.
// 1:1 source-accurate pure-K port of upstream KUI:
//   - registry/src/components/delegate_board.rs (commit 1bc549e)
//   - apps/story/src/extra_story/affect_pro.rs ("delegate-board", L1129-1139)

namespace kui_delegate_board;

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

// --- Capacity & Visual Constants ---

const MAX_AGENTS: i64 = 16;
const MAX_TASKS: i64 = 32;
const MAX_TOOLS: i64 = 4;
const MAX_EVENTS: i64 = 32;
const BASE_HOUR: i64 = 7;
const BASE_MIN: i64 = 57;
const AUTO_ROUTE_INTERVAL_SECS: f32 = 0.92;
const DRAG_THRESHOLD_SQ: f32 = 16.0;
const TAU_F: f32 = 6.2831853;

const SPARK_SVG: const u8[:] = "<path d=\"M7 1.2c.4 2.9 1.9 4.4 4.8 4.8-2.9.4-4.4 1.9-4.8 4.8C6.6 7.9 5.1 6.4 2.2 6 5.1 5.6 6.6 4.1 7 1.2Z\" fill=\"currentColor\"></path><circle cx=\"11.6\" cy=\"11.4\" r=\"1.1\" fill=\"currentColor\" opacity=\"0.55\"></circle>";
const GRIP_DOTS_SVG: const u8[:] = "<circle cx=\"4.3\" cy=\"3\" r=\"0.95\" fill=\"currentColor\"></circle><circle cx=\"7.7\" cy=\"3\" r=\"0.95\" fill=\"currentColor\"></circle><circle cx=\"4.3\" cy=\"6\" r=\"0.95\" fill=\"currentColor\"></circle><circle cx=\"7.7\" cy=\"6\" r=\"0.95\" fill=\"currentColor\"></circle><circle cx=\"4.3\" cy=\"9\" r=\"0.95\" fill=\"currentColor\"></circle><circle cx=\"7.7\" cy=\"9\" r=\"0.95\" fill=\"currentColor\"></circle>";

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:delegate_board:slot0",  "demo:delegate_board:slot1",
    "demo:delegate_board:slot2",  "demo:delegate_board:slot3",
    "demo:delegate_board:slot4",  "demo:delegate_board:slot5",
    "demo:delegate_board:slot6",  "demo:delegate_board:slot7",
    "demo:delegate_board:slot8",  "demo:delegate_board:slot9",
    "demo:delegate_board:slot10", "demo:delegate_board:slot11",
    "demo:delegate_board:slot12", "demo:delegate_board:slot13",
    "demo:delegate_board:slot14", "demo:delegate_board:slot15",
];

// --- Deterministic ElementId Helpers (matching `pro_eid(&self.id, ...)` in delegate_board.rs) ---

fn root_eid(id_str: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id_str.len > 0 { id_str } else { "delegate-board" })
}

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn card_eid(base: u64) -> u64 { eid_key(base, "card") }
fn reset_board_btn_eid(base: u64) -> u64 { eid_key(base, "reset-board-btn") }
fn add_task_btn_eid(base: u64) -> u64 { eid_key(base, "add-task-btn") }
fn auto_switch_eid(base: u64) -> u64 { eid_key(base, "auto-assign-switch") }
fn seed_delegate_eid(base: u64) -> u64 { eid_key(base, "seed-delegate") }
fn loading_eid(base: u64) -> u64 { eid_key(base, "loading") }
fn empty_eid(base: u64) -> u64 { eid_key(base, "empty") }
fn unassigned_pile_eid(base: u64) -> u64 { eid_key(base, "unassigned-pile") }
fn unassigned_cnt_eid(base: u64) -> u64 { eid_key(base, "unassigned-cnt") }
fn all_delegated_chk_eid(base: u64) -> u64 { eid_key(base, "all-delegated-chk") }
fn queue_spend_eid(base: u64) -> u64 { eid_key(base, "queue-spend") }
fn drag_ghost_eid(base: u64) -> u64 { eid_key(base, "drag-ghost") }

fn utask_eid(base: u64, task_id: const u8[:]) -> u64 {
    eid_key(base, str("utask-", task_id))
}

fn utask_est_eid(base: u64, task_id: const u8[:]) -> u64 {
    eid_key(base, str("utask-est-", task_id))
}

fn agent_row_eid(base: u64, agent_id: const u8[:]) -> u64 {
    eid_key(base, str("agent-row-", agent_id))
}

fn agent_spot_eid(base: u64, agent_id: const u8[:]) -> u64 {
    eid_key(base, str("agent-spot-", agent_id))
}

fn load_st_eid(base: u64, agent_id: const u8[:]) -> u64 {
    eid_key(base, str("load-st-", agent_id))
}

fn load_cur_eid(base: u64, agent_id: const u8[:]) -> u64 {
    eid_key(base, str("load-cur-", agent_id))
}

fn load_add_eid(base: u64, agent_id: const u8[:]) -> u64 {
    eid_key(base, str("load-add-", agent_id))
}

fn delta_cost_eid(base: u64, agent_id: const u8[:]) -> u64 {
    eid_key(base, str("delta-cost-", agent_id))
}

fn qchip_eid(base: u64, task_id: const u8[:]) -> u64 {
    eid_key(base, str("qchip-", task_id))
}

fn more_eid(base: u64, agent_id: const u8[:]) -> u64 {
    eid_key(base, str("more-", agent_id))
}

fn more_pop_eid(base: u64, agent_id: const u8[:]) -> u64 {
    eid_key(base, str("more-pop-", agent_id))
}

fn more_popover_card_eid(base: u64, agent_id: const u8[:]) -> u64 {
    eid_key(base, str("more-popover-card-", agent_id))
}

fn shortcut_badge_eid(base: u64, idx: i64) -> u64 {
    eid_key(base, str("shortcut-badge-", idx))
}

// --- UTF-8 Safe Bounded String & Utility Helpers ---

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

fn board_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.055), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

fn fmt_usd(amount: f64, prefix: const u8[:]) -> u8[..24] {
    let safe = if is_finite(amount) && amount > 0.0 { amount } else { 0.0 };
    let total_cents = floor(safe * 100.0 + 0.5) as i64;
    let dollars = total_cents / 100;
    let rem = total_cents % 100;
    var out: u8[..24] = [];
    if rem < 10 {
        format(out, prefix, dollars, ".0", rem);
    } else {
        format(out, prefix, dollars, ".", rem);
    }
    out
}

// --- Public Data Types, Constructors & Builders (1:1 Rust Parity) ---

// Routing mode controlled by the header `Auto` switch.
enum DelegateMode {
    Manual,
    Auto,
}

// Specialist AI agent row on the right side of `DelegateBoard`.
struct DelegateAgent {
    id: u8[..48] = [],
    name: u8[..64] = [],
    has_name_zh: bool = false,
    name_zh: u8[..64] = [],
    has_model: bool = false,
    model: u8[..64] = [],
    has_provider: bool = false,
    provider: u8[..32] = [],
    has_current_minutes: bool = false,
    current_minutes: i64 = 0,
    has_rate_per_min: bool = false,
    rate_per_min: f64 = 0.0,
}

fn agent_new(id: const u8[:], name: const u8[:]) -> DelegateAgent {
    DelegateAgent {
        id: buf48(id),
        name: buf64(name),
        has_name_zh: false,
        name_zh: [],
        has_model: false,
        model: [],
        has_provider: false,
        provider: [],
        has_current_minutes: false,
        current_minutes: 0,
        has_rate_per_min: false,
        rate_per_min: 0.0,
    }
}

fn with_name_zh(ag: DelegateAgent, name_zh: const u8[:]) -> DelegateAgent {
    var out = ag;
    out.has_name_zh = name_zh.len > 0;
    out.name_zh = buf64(name_zh);
    out
}

fn with_model(ag: DelegateAgent, model: const u8[:]) -> DelegateAgent {
    var out = ag;
    out.has_model = model.len > 0;
    out.model = buf64(model);
    out
}

fn with_provider(ag: DelegateAgent, provider: const u8[:]) -> DelegateAgent {
    var out = ag;
    out.has_provider = provider.len > 0;
    out.provider = buf32(provider);
    out
}

fn with_current_minutes(ag: DelegateAgent, minutes: i64) -> DelegateAgent {
    var out = ag;
    out.has_current_minutes = true;
    out.current_minutes = max(0, minutes);
    out
}

fn with_rate(ag: DelegateAgent, rate_per_min: f64) -> DelegateAgent {
    var out = ag;
    out.has_rate_per_min = true;
    out.rate_per_min = if is_finite(rate_per_min) && rate_per_min > 0.0 { rate_per_min } else { 0.0 };
    out
}

fn agent_display_name(ag: const DelegateAgent&, zh: bool) -> const u8[:] {
    if zh && ag.has_name_zh && ag.name_zh.len > 0 {
        return ag.name_zh;
    }
    ag.name
}

// One delegatable work item in `DelegateBoard`.
struct DelegateTask {
    id: u8[..48] = [],
    title: u8[..96] = [],
    has_title_zh: bool = false,
    title_zh: u8[..96] = [],
    estimate_minutes: i64 = 1,
    tools: u8[..24][..4] = [],
    has_agent_id: bool = false,
    agent_id: u8[..48] = [],
}

fn task_new(id: const u8[:], title: const u8[:], estimate_minutes: i64) -> DelegateTask {
    DelegateTask {
        id: buf48(id),
        title: buf96(title),
        has_title_zh: false,
        title_zh: [],
        estimate_minutes: max(1, estimate_minutes),
        tools: [],
        has_agent_id: false,
        agent_id: [],
    }
}

fn with_title_zh(tk: DelegateTask, title_zh: const u8[:]) -> DelegateTask {
    var out = tk;
    out.has_title_zh = title_zh.len > 0;
    out.title_zh = buf96(title_zh);
    out
}

fn with_tools(tk: DelegateTask, tools_in: const (u8[..24])[:]) -> DelegateTask {
    var out = tk;
    out.tools.resize(0);
    var idx: i64 = 0;
    let lim = min(tools_in.len, MAX_TOOLS);
    while idx < lim {
        if tools_in[idx].len > 0 {
            out.tools.push(tools_in[idx]);
        }
        idx += 1;
    }
    out
}

fn with_tool(tk: DelegateTask, tool: const u8[:]) -> DelegateTask {
    var out = tk;
    if tool.len > 0 && out.tools.len < MAX_TOOLS {
        out.tools.push(buf24(tool));
    }
    out
}

fn tool_list(
    t0: const u8[:],
    t1: const u8[:] = "",
    t2: const u8[:] = "",
    t3: const u8[:] = "",
) -> u8[..24][..4] {
    var out: u8[..24][..4] = [];
    if t0.len > 0 { out.push(buf24(t0)); }
    if t1.len > 0 { out.push(buf24(t1)); }
    if t2.len > 0 { out.push(buf24(t2)); }
    if t3.len > 0 { out.push(buf24(t3)); }
    out
}

fn with_agent(tk: DelegateTask, agent_id: const u8[:]) -> DelegateTask {
    var out = tk;
    out.has_agent_id = agent_id.len > 0;
    out.agent_id = buf48(agent_id);
    out
}

fn task_display_title(tk: const DelegateTask&, zh: bool) -> const u8[:] {
    if zh && tk.has_title_zh && tk.title_zh.len > 0 {
        return tk.title_zh;
    }
    tk.title
}

// Proposed hand-off preview highlighting a task and target agent before assignment.
struct DelegateSuggestion {
    task_id: u8[..48] = [],
    agent_id: u8[..48] = [],
}

fn suggestion_new(task_id: const u8[:], agent_id: const u8[:]) -> DelegateSuggestion {
    DelegateSuggestion {
        task_id: buf48(task_id),
        agent_id: buf48(agent_id),
    }
}

// Events emitted by `DelegateBoard` (full Rust payload parity).
enum DelegateBoardEvent {
    Assigned {
        task_id: u8[..48],
        has_agent_id: bool,
        agent_id: u8[..48],
    },
    ModeChanged {
        mode: DelegateMode,
    },
    TaskAdded {
        task: DelegateTask,
    },
    Reset,
}

// --- Pure Scheduling & Formatting Helpers (1:1 with delegate_board.rs L196-229) ---

// Compute total busy minutes queued on `agent` across `tasks`, honoring `agent.current_minutes` override.
fn agent_busy_minutes(agent: const DelegateAgent&, tasks: const DelegateTask[:]) -> i64 {
    var count: i64 = 0;
    var first_est: i64 = 0;
    var rest_sum: i64 = 0;
    var idx: i64 = 0;
    while idx < tasks.len {
        let tk .= tasks[idx];
        if tk.has_agent_id && bytes_eq(tk.agent_id, agent.id) {
            if count == 0 {
                first_est = tk.estimate_minutes;
            } else {
                rest_sum += tk.estimate_minutes;
            }
            count += 1;
        }
        idx += 1;
    }
    if count == 0 {
        return if agent.has_current_minutes { agent.current_minutes } else { 0 };
    }
    let first_mins = if agent.has_current_minutes { agent.current_minutes } else { first_est };
    first_mins + rest_sum
}

// Return `(true, agent_id)` for whichever `DelegateAgent` frees up earliest (minimum `agent_busy_minutes`).
fn earliest_free_agent_id(agents: const DelegateAgent[:], tasks: const DelegateTask[:]) -> bool, u8[..48] {
    if agents.len == 0 {
        return false, [];
    }
    var best_idx: i64 = 0;
    var best_mins: i64 = agent_busy_minutes(agents[0], tasks);
    var idx: i64 = 1;
    while idx < agents.len {
        let mins = agent_busy_minutes(agents[idx], tasks);
        if mins < best_mins {
            best_mins = mins;
            best_idx = idx;
        }
        idx += 1;
    }
    return true, agents[best_idx].id;
}

// Format `base_hour:base_min` plus `added_minutes` into `HH:MM` 24-hour clock notation.
fn format_busy_clock(base_hour: i64, base_min: i64, added_minutes: i64) -> u8[..12] {
    let raw = base_hour * 60 + base_min + added_minutes;
    let total = if raw < 0 { 0 } else { raw };
    let hh = (total / 60) % 24;
    let mm = total % 60;
    var out: u8[..12] = [];
    if hh < 10 { out.push('0'); }
    format(out, hh, ":");
    if mm < 10 { out.push('0'); }
    format(out, mm);
    out
}

// --- Default Seed Data (1:1 with delegate_board.rs L1674-1738) ---

fn default_agents() -> DelegateAgent[..16] {
    var list: DelegateAgent[..16] = [];
    list.push(
        agent_new("researcher", "Researcher")
            .with_name_zh("研究智能体")
            .with_model("Opus 5.5")
            .with_provider("claude")
            .with_current_minutes(6)
            .with_rate(0.08),
    );
    list.push(
        agent_new("writer", "Writer")
            .with_name_zh("撰稿智能体")
            .with_model("Sonnet 5.5")
            .with_provider("claude")
            .with_current_minutes(12)
            .with_rate(0.03),
    );
    list.push(
        agent_new("coder", "Coder")
            .with_name_zh("编码智能体")
            .with_model("GPT-6 Sol")
            .with_provider("openai")
            .with_current_minutes(8)
            .with_rate(0.06),
    );
    list.push(
        agent_new("ops", "Ops")
            .with_name_zh("运维智能体")
            .with_model("Gemini 3.8 Flash")
            .with_provider("gemini")
            .with_rate(0.01),
    );
    list
}

fn default_tasks() -> DelegateTask[..32] {
    var list: DelegateTask[..32] = [];
    // Unassigned pile (4 tasks)
    list.push(
        task_new("t-flaky", "Fix flaky checkout test", 20)
            .with_title_zh("修复偶发失败的结账单测")
            .with_tools(tool_list("github")),
    );
    list.push(
        task_new("t-churn", "Summarize churn calls", 15)
            .with_title_zh("汇总流失客户访谈纪要")
            .with_tools(tool_list("slack", "notion")),
    );
    list.push(
        task_new("t-pricing", "Update pricing page", 10)
            .with_title_zh("更新官网定价页视觉")
            .with_tools(tool_list("figma")),
    );
    list.push(
        task_new("t-crm", "Clean up CRM duplicates", 18)
            .with_title_zh("清理 CRM 重复客户档案")
            .with_tools(tool_list("hubspot")),
    );
    // Active & queued agent tasks ($2.16 total)
    list.push(
        task_new("r-scan", "Competitor scan", 6)
            .with_title_zh("竞品动态扫描")
            .with_agent("researcher"),
    );
    list.push(
        task_new("w-notes", "Write release notes", 12)
            .with_title_zh("撰写版本发布说明")
            .with_agent("writer"),
    );
    list.push(
        task_new("c-auth", "Refactor auth", 8)
            .with_title_zh("重构鉴权模块")
            .with_agent("coder"),
    );
    list.push(
        task_new("c-stripe", "Upgrade Stripe SDK", 14)
            .with_title_zh("升级 Stripe SDK")
            .with_tools(tool_list("stripe", "github"))
            .with_agent("coder"),
    );
    list
}

// --- Active Pointer Drag-and-Drop State ---

struct DragState {
    active: bool = false,
    dragging: bool = false,
    task_id: u8[..48] = [],
    title: u8[..96] = [],
    estimate_minutes: i64 = 0,
    start_x: f32 = 0.0,
    start_y: f32 = 0.0,
    cur_x: f32 = 0.0,
    cur_y: f32 = 0.0,
    over_agent_idx: i64 = -1,
    over_pile: bool = false,
}

// --- DelegateBoard State & Public API ---

struct DelegateBoard {
    id_str: u8[..48] = [],
    title: u8[..64] = [],
    has_title_zh: bool = false,
    title_zh: u8[..64] = [],
    agents: DelegateAgent[..16] = [],
    tasks: DelegateTask[..32] = [],
    initial_tasks: DelegateTask[..32] = [],
    mode: DelegateMode = DelegateMode.Manual,
    has_suggestion: bool = false,
    suggestion: DelegateSuggestion = DelegateSuggestion {},
    has_initial_suggestion: bool = false,
    initial_suggestion: DelegateSuggestion = DelegateSuggestion {},
    has_picked_task: bool = false,
    picked_task_id: u8[..48] = [],
    hovered_agent_idx: i64 = -1,
    has_drag_preview: bool = false,
    drag_preview_task_id: u8[..48] = [],
    drag_preview_agent_id: u8[..48] = [],
    has_hovered_overflow: bool = false,
    hovered_overflow_agent: u8[..48] = [],
    last_auto_step: f64 = -1.0,
    task_seq: i64 = 10,
    loading: bool = false,
    empty: bool = false,
    boot_at: f64 = -1.0,
    last_vp_w: f32 = 0.0,
    drag: DragState = DragState {},
    event_log: DelegateBoardEvent[..32] = [],
}

fn new(id: const u8[:] = "delegate-board") -> DelegateBoard {
    let tasks = default_tasks();
    let sug = suggestion_new("t-flaky", "coder");
    let now = kui_ui::now_secs();
    DelegateBoard {
        id_str: buf48(if id.len > 0 { id } else { "delegate-board" }),
        title: buf64("Delegate"),
        has_title_zh: true,
        title_zh: buf64("任务委派看板"),
        agents: default_agents(),
        tasks: tasks,
        initial_tasks: tasks,
        mode: DelegateMode.Manual,
        has_suggestion: true,
        suggestion: sug,
        has_initial_suggestion: true,
        initial_suggestion: sug,
        has_picked_task: false,
        picked_task_id: [],
        hovered_agent_idx: -1,
        has_drag_preview: false,
        drag_preview_task_id: [],
        drag_preview_agent_id: [],
        has_hovered_overflow: false,
        hovered_overflow_agent: [],
        last_auto_step: now,
        task_seq: 10,
        loading: false,
        empty: false,
        boot_at: now,
        last_vp_w: 0.0,
        drag: DragState {},
        event_log: [],
    }
}

// --- Builders (1:1 with delegate_board.rs L360-411) ---

fn with_title(b: DelegateBoard, title: const u8[:]) -> DelegateBoard {
    var out = b;
    out.title = buf64(title);
    out.has_title_zh = false;
    out.title_zh = [];
    out
}

fn with_title_zh(b: DelegateBoard, title_zh: const u8[:]) -> DelegateBoard {
    var out = b;
    out.has_title_zh = title_zh.len > 0;
    out.title_zh = buf64(title_zh);
    out
}

fn with_agents(b: DelegateBoard, agents_in: const DelegateAgent[:]) -> DelegateBoard {
    var out = b;
    out.agents.resize(0);
    var idx: i64 = 0;
    let lim = min(agents_in.len, MAX_AGENTS);
    while idx < lim {
        out.agents.push(agents_in[idx]);
        idx += 1;
    }
    out
}

fn with_tasks(b: DelegateBoard, tasks_in: const DelegateTask[:]) -> DelegateBoard {
    var out = b;
    out.tasks.resize(0);
    out.initial_tasks.resize(0);
    var idx: i64 = 0;
    let lim = min(tasks_in.len, MAX_TASKS);
    while idx < lim {
        out.tasks.push(tasks_in[idx]);
        out.initial_tasks.push(tasks_in[idx]);
        idx += 1;
    }
    out.has_suggestion = false;
    out.has_initial_suggestion = false;
    out.has_picked_task = false;
    out.picked_task_id = [];
    out
}

fn with_mode(b: DelegateBoard, mode: DelegateMode) -> DelegateBoard {
    var out = b;
    out.mode = mode;
    out.last_auto_step = kui_ui::now_secs();
    out
}

fn with_suggestion(b: DelegateBoard, sug: DelegateSuggestion) -> DelegateBoard {
    var out = b;
    let valid = sug.task_id.len > 0 && sug.agent_id.len > 0;
    out.has_suggestion = valid;
    out.suggestion = sug;
    out.has_initial_suggestion = valid;
    out.initial_suggestion = sug;
    out
}

fn with_suggestion(b: DelegateBoard, has: bool, sug: DelegateSuggestion = DelegateSuggestion {}) -> DelegateBoard {
    var out = b;
    let valid = has && sug.task_id.len > 0 && sug.agent_id.len > 0;
    out.has_suggestion = valid;
    out.suggestion = sug;
    out.has_initial_suggestion = valid;
    out.initial_suggestion = sug;
    out
}

fn without_suggestion(b: DelegateBoard) -> DelegateBoard {
    var out = b;
    out.has_suggestion = false;
    out.suggestion = DelegateSuggestion {};
    out.has_initial_suggestion = false;
    out.initial_suggestion = DelegateSuggestion {};
    out
}

fn with_loading(b: DelegateBoard, loading: bool) -> DelegateBoard {
    var out = b;
    out.loading = loading;
    out
}

fn with_empty(b: DelegateBoard, empty: bool) -> DelegateBoard {
    var out = b;
    out.empty = empty;
    out
}

// --- Queries & Event Log ---

fn mode(b: const DelegateBoard&) -> DelegateMode { b.mode }
fn agents(b: const DelegateBoard&) -> const DelegateAgent[:] { b.agents }
fn tasks(b: const DelegateBoard&) -> const DelegateTask[:] { b.tasks }

fn unassigned_count(b: const DelegateBoard&) -> i64 {
    var cnt: i64 = 0;
    var idx: i64 = 0;
    while idx < b.tasks.len {
        if !b.tasks[idx].has_agent_id {
            cnt += 1;
        }
        idx += 1;
    }
    cnt
}

fn emit_event(b: DelegateBoard&, ev: DelegateBoardEvent) {
    if b.event_log.len < MAX_EVENTS {
        b.event_log.push(ev);
    } else {
        var idx: i64 = 1;
        while idx < b.event_log.len {
            b.event_log[idx - 1] = b.event_log[idx];
            idx += 1;
        }
        b.event_log[b.event_log.len - 1] = ev;
    }
}

fn events(b: const DelegateBoard&) -> const DelegateBoardEvent[:] {
    b.event_log
}

fn drain_events(b: DelegateBoard&) -> DelegateBoardEvent[..32] {
    let out = b.event_log;
    b.event_log.resize(0);
    out
}

fn find_agent_idx(agents_in: const DelegateAgent[:], aid: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < agents_in.len {
        if bytes_eq(agents_in[idx].id, aid) {
            return idx;
        }
        idx += 1;
    }
    -1
}

fn find_task_idx(tasks_in: const DelegateTask[:], tid: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < tasks_in.len {
        if bytes_eq(tasks_in[idx].id, tid) {
            return idx;
        }
        idx += 1;
    }
    -1
}

fn find_first_unassigned_idx(tasks_in: const DelegateTask[:]) -> i64 {
    var idx: i64 = 0;
    while idx < tasks_in.len {
        if !tasks_in[idx].has_agent_id {
            return idx;
        }
        idx += 1;
    }
    -1
}

// --- Core Mutations (1:1 with delegate_board.rs L428-582) ---

// Assign `task_id` to `agent_id` (empty `agent_id` returns the task to `Unassigned`).
// Appends the moved task to the END of `b.tasks` so queue order stays strictly chronological
// and newly assigned tasks NEVER hijack an agent's currently running slot (`q_idx == 0`).
fn assign_task(b: DelegateBoard&, task_id: const u8[:], agent_id: const u8[:]) -> bool {
    let pos = find_task_idx(b.tasks, task_id);
    if pos < 0 { return false; }

    let next_has = agent_id.len > 0;
    let next_owner = if next_has { buf48(agent_id) } else { buf48("") };
    let cur_has = b.tasks[pos].has_agent_id;
    if cur_has == next_has && (!next_has || bytes_eq(b.tasks[pos].agent_id, next_owner)) {
        return false;
    }

    // Remove task at `pos` and push to the end of `b.tasks` (exact Rust queue order!)
    var moved = b.tasks[pos];
    var shift = pos + 1;
    while shift < b.tasks.len {
        b.tasks[shift - 1] = b.tasks[shift];
        shift += 1;
    }
    b.tasks.resize(b.tasks.len - 1);
    moved.has_agent_id = next_has;
    moved.agent_id = next_owner;
    let tid = moved.id;
    b.tasks.push(moved);

    if b.has_picked_task && bytes_eq(b.picked_task_id, task_id) {
        let next_u = find_first_unassigned_idx(b.tasks);
        if next_u >= 0 {
            b.picked_task_id = b.tasks[next_u].id;
        } else {
            b.has_picked_task = false;
            b.picked_task_id = [];
        }
    }
    if b.has_suggestion && bytes_eq(b.suggestion.task_id, task_id) {
        b.has_suggestion = false;
    }
    b.has_drag_preview = false;
    b.drag_preview_task_id = [];
    b.drag_preview_agent_id = [];

    b.emit_event(DelegateBoardEvent.Assigned {
        task_id: tid,
        has_agent_id: next_has,
        agent_id: next_owner,
    });
    true
}

// Route the next unassigned task to whichever agent frees up earliest.
fn route_next_auto(b: DelegateBoard&) -> bool {
    let u_idx = find_first_unassigned_idx(b.tasks);
    if u_idx < 0 { return false; }
    let has_best, best_aid = earliest_free_agent_id(b.agents, b.tasks);
    if !has_best { return false; }
    let tid = b.tasks[u_idx].id;
    b.assign_task(tid, best_aid)
}

// Switch between `Manual` and `Auto` delegation modes.
fn set_mode(b: DelegateBoard&, next_mode: DelegateMode, reduced: bool = false) {
    if b.mode == next_mode { return; }
    b.mode = next_mode;
    b.last_auto_step = kui_ui::now_secs();
    let rm = reduced || kui::disabled_motion() || kui::theme_global().reduced_motion;
    if next_mode == DelegateMode.Auto {
        b.has_picked_task = false;
        b.picked_task_id = [];
        b.has_suggestion = false;
        if rm {
            while b.route_next_auto() {}
        }
    }
    b.emit_event(DelegateBoardEvent.ModeChanged { mode: next_mode });
}

// Add a fresh unassigned task to the pile (up to `MAX_TASKS = 32`).
fn add_sample_task(b: DelegateBoard&, reduced: bool = false) -> bool {
    if b.tasks.len >= MAX_TASKS { return false; }
    let had_unassigned = b.unassigned_count() > 0;
    b.task_seq += 1;
    let n = b.task_seq;
    var tid: u8[..48] = [];
    format(tid, "t-auto-", n);
    let rem = n % 3;
    let task = if rem == 0 {
        task_new(tid, "Audit webhook retry backoff", 14)
            .with_title_zh("审查 Webhook 退避重试逻辑")
            .with_tools(tool_list("stripe", "github"))
    } else if rem == 1 {
        task_new(tid, "Draft Q4 customer digest", 12)
            .with_title_zh("撰写 Q4 客户进展双周报")
            .with_tools(tool_list("notion"))
    } else {
        task_new(tid, "Verify staging CSP headers", 9)
            .with_title_zh("核验预发环境 CSP 安全响应头")
            .with_tools(tool_list("github"))
    };
    b.tasks.push(task);
    let rm = reduced || kui::disabled_motion() || kui::theme_global().reduced_motion;
    if b.mode == DelegateMode.Auto {
        if rm {
            let _ = b.route_next_auto();
        } else if !had_unassigned {
            b.last_auto_step = kui_ui::now_secs();
        }
    }
    b.emit_event(DelegateBoardEvent.TaskAdded { task: task });
    true
}

// Reset all tasks back to the initial unassigned/queued layout.
fn reset_board(b: DelegateBoard&) {
    b.tasks = b.initial_tasks;
    b.mode = DelegateMode.Manual;
    b.has_picked_task = false;
    b.picked_task_id = [];
    b.hovered_agent_idx = -1;
    b.has_suggestion = b.has_initial_suggestion;
    b.suggestion = b.initial_suggestion;
    b.has_drag_preview = false;
    b.drag_preview_task_id = [];
    b.drag_preview_agent_id = [];
    b.has_hovered_overflow = false;
    b.hovered_overflow_agent = [];
    b.drag = DragState {};
    b.emit_event(DelegateBoardEvent.Reset);
}

fn total_queued_spend(agents_in: const DelegateAgent[:], tasks_in: const DelegateTask[:]) -> f64 {
    var sum: f64 = 0.0;
    var idx: i64 = 0;
    while idx < agents_in.len {
        let ag .= agents_in[idx];
        if ag.has_rate_per_min {
            let mins = agent_busy_minutes(ag, tasks_in) as f64;
            sum += mins * ag.rate_per_min;
        }
        idx += 1;
    }
    sum
}

fn any_agent_busy(agents_in: const DelegateAgent[:], tasks_in: const DelegateTask[:]) -> bool {
    var idx: i64 = 0;
    while idx < agents_in.len {
        if agent_busy_minutes(agents_in[idx], tasks_in) > 0 {
            return true;
        }
        idx += 1;
    }
    false
}

fn active_preview_pair(b: const DelegateBoard&) -> bool, i64, i64 {
    if b.has_drag_preview {
        let ti = find_task_idx(b.tasks, b.drag_preview_task_id);
        let ai = find_agent_idx(b.agents, b.drag_preview_agent_id);
        if ti >= 0 && ai >= 0 {
            let tk .= b.tasks[ti];
            if !tk.has_agent_id || !bytes_eq(tk.agent_id, b.agents[ai].id) {
                return true, ti, ai;
            }
        }
    }
    if b.mode == DelegateMode.Auto {
        let ti = find_first_unassigned_idx(b.tasks);
        if ti >= 0 {
            let has_best, best_aid = earliest_free_agent_id(b.agents, b.tasks);
            if has_best {
                let ai = find_agent_idx(b.agents, best_aid);
                if ai >= 0 {
                    return true, ti, ai;
                }
            }
        }
        return false, -1, -1;
    }
    if b.has_picked_task && b.hovered_agent_idx >= 0 && b.hovered_agent_idx < b.agents.len {
        let ti = find_task_idx(b.tasks, b.picked_task_id);
        if ti >= 0 {
            let tk .= b.tasks[ti];
            let ag .= b.agents[b.hovered_agent_idx];
            if !tk.has_agent_id || !bytes_eq(tk.agent_id, ag.id) {
                return true, ti, b.hovered_agent_idx;
            }
        }
    }
    if b.has_suggestion {
        let ti = find_task_idx(b.tasks, b.suggestion.task_id);
        let ai = find_agent_idx(b.agents, b.suggestion.agent_id);
        if ti >= 0 && ai >= 0 && !b.tasks[ti].has_agent_id {
            return true, ti, ai;
        }
    }
    return false, -1, -1;
}

// Collect task indices belonging to `agent_id` in chronological order.
fn collect_agent_task_indices(tasks_in: const DelegateTask[:], agent_id: const u8[:]) -> i64[..32] {
    var out: i64[..32] = [];
    var idx: i64 = 0;
    while idx < tasks_in.len {
        if tasks_in[idx].has_agent_id && bytes_eq(tasks_in[idx].agent_id, agent_id) {
            out.push(idx);
        }
        idx += 1;
    }
    out
}

// --- Pointer Drag-and-Drop Hit-Testing Helpers ---

fn hit_test_agent_at(
    agents_in: const DelegateAgent[:],
    ui: kui_ui::Ui&,
    base: u64,
    pt: kgpui::Point,
) -> i64 {
    var ai: i64 = 0;
    while ai < agents_in.len {
        let bounds = ui.bounds_of(agent_row_eid(base, agents_in[ai].id));
        if bounds.size.width > 1.0 && bounds.size.height > 1.0 && bounds.contains(pt) {
            return ai;
        }
        ai += 1;
    }
    -1
}

fn hit_test_pile_at(ui: kui_ui::Ui&, base: u64, pt: kgpui::Point) -> bool {
    let bounds = ui.bounds_of(unassigned_pile_eid(base));
    bounds.size.width > 1.0 && bounds.size.height > 1.0 && bounds.contains(pt)
}

// Find a draggable task (unassigned card or visible queued chip with q_idx 1..2) under `pt`.
fn hit_test_draggable_task(
    agents_in: const DelegateAgent[:],
    tasks_in: const DelegateTask[:],
    ui: kui_ui::Ui&,
    base: u64,
    pt: kgpui::Point,
) -> i64 {
    // Check visible queued chips first (q_idx == 1 or 2) because they sit inside agent cards.
    var ai: i64 = 0;
    while ai < agents_in.len {
        let indices = collect_agent_task_indices(tasks_in, agents_in[ai].id);
        var q: i64 = 1;
        let qlim = min(indices.len, 3);
        while q < qlim {
            let ti = indices[q];
            let bounds = ui.bounds_of(qchip_eid(base, tasks_in[ti].id));
            if bounds.size.width > 1.0 && bounds.size.height > 1.0 && bounds.contains(pt) {
                return ti;
            }
            q += 1;
        }
        ai += 1;
    }
    // Check unassigned task cards.
    var ti: i64 = 0;
    while ti < tasks_in.len {
        if !tasks_in[ti].has_agent_id {
            let bounds = ui.bounds_of(utask_eid(base, tasks_in[ti].id));
            if bounds.size.width > 1.0 && bounds.size.height > 1.0 && bounds.contains(pt) {
                return ti;
            }
        }
        ti += 1;
    }
    -1
}

fn update_drag_hover(b: DelegateBoard&, ui: kui_ui::Ui&, base: u64, pt: kgpui::Point) {
    let hit_ag = hit_test_agent_at(b.agents, ui, base, pt);
    if hit_ag >= 0 {
        b.drag.over_agent_idx = hit_ag;
        b.drag.over_pile = false;
        b.has_drag_preview = true;
        b.drag_preview_task_id = b.drag.task_id;
        b.drag_preview_agent_id = b.agents[hit_ag].id;
    } else if hit_test_pile_at(ui, base, pt) {
        b.drag.over_agent_idx = -1;
        b.drag.over_pile = true;
        b.has_drag_preview = false;
        b.drag_preview_task_id = [];
        b.drag_preview_agent_id = [];
    } else {
        b.drag.over_agent_idx = -1;
        b.drag.over_pile = false;
        b.has_drag_preview = false;
        b.drag_preview_task_id = [];
        b.drag_preview_agent_id = [];
    }
}

fn process_pointer_drag(b: DelegateBoard&, ui: kui_ui::Ui&, base: u64, zh: bool) -> bool {
    var drag_consumed_release = false;
    var ev_idx: i64 = 0;
    while ev_idx < ui.events.len {
        let ev = ui.events[ev_idx];
        if ev.kind == kui_ui::UiEventKind.MouseDown && ev.button == 1 && !ev.cancelled {
            let pt = kui_ui::point(ev.x, ev.y);
            let hit_ti = hit_test_draggable_task(b.agents, b.tasks, ui, base, pt);
            if hit_ti >= 0 {
                let tk .= b.tasks[hit_ti];
                b.drag = DragState {
                    active: true,
                    dragging: false,
                    task_id: tk.id,
                    title: buf96(task_display_title(tk, zh)),
                    estimate_minutes: tk.estimate_minutes,
                    start_x: ev.x,
                    start_y: ev.y,
                    cur_x: ev.x,
                    cur_y: ev.y,
                    over_agent_idx: -1,
                    over_pile: false,
                };
            }
        } else if ev.kind == kui_ui::UiEventKind.MouseMove && b.drag.active {
            b.drag.cur_x = ev.x;
            b.drag.cur_y = ev.y;
            let dx = ev.x - b.drag.start_x;
            let dy = ev.y - b.drag.start_y;
            if !b.drag.dragging && (dx * dx + dy * dy > DRAG_THRESHOLD_SQ) {
                b.drag.dragging = true;
            }
            if b.drag.dragging {
                update_drag_hover(b, ui, base, kui_ui::point(ev.x, ev.y));
            }
        } else if ev.kind == kui_ui::UiEventKind.MouseUp && ev.button == 1 && b.drag.active {
            b.drag.cur_x = ev.x;
            b.drag.cur_y = ev.y;
            let dx = ev.x - b.drag.start_x;
            let dy = ev.y - b.drag.start_y;
            if !b.drag.dragging && (dx * dx + dy * dy > DRAG_THRESHOLD_SQ) {
                b.drag.dragging = true;
            }
            if b.drag.dragging {
                let pt = kui_ui::point(ev.x, ev.y);
                let drop_ag = hit_test_agent_at(b.agents, ui, base, pt);
                let drag_tid = b.drag.task_id;
                if drop_ag >= 0 {
                    let drop_aid = b.agents[drop_ag].id;
                    let _ = b.assign_task(drag_tid, drop_aid);
                } else if hit_test_pile_at(ui, base, pt) {
                    let _ = b.assign_task(drag_tid, "");
                }
                drag_consumed_release = true;
            }
            b.drag = DragState {};
            b.has_drag_preview = false;
            b.drag_preview_task_id = [];
            b.drag_preview_agent_id = [];
        }
        ev_idx += 1;
    }

    // Reconcile if left button was released outside event batch or dragged continuously
    if b.drag.active && !ui.mouse_down_left {
        b.drag = DragState {};
        b.has_drag_preview = false;
        b.drag_preview_task_id = [];
        b.drag_preview_agent_id = [];
    } else if b.drag.active && ui.mouse_down_left {
        b.drag.cur_x = ui.mouse_pos.x;
        b.drag.cur_y = ui.mouse_pos.y;
        let dx = ui.mouse_pos.x - b.drag.start_x;
        let dy = ui.mouse_pos.y - b.drag.start_y;
        if !b.drag.dragging && (dx * dx + dy * dy > DRAG_THRESHOLD_SQ) {
            b.drag.dragging = true;
        }
        if b.drag.dragging {
            update_drag_hover(b, ui, base, ui.mouse_pos);
        }
    }
    drag_consumed_release
}

fn is_clicked_other_control(
    b: const DelegateBoard&,
    base: u64,
    clicked: u64,
) -> bool {
    if clicked == 0 { return false; }
    if clicked == reset_board_btn_eid(base)
        || clicked == add_task_btn_eid(base)
        || clicked == auto_switch_eid(base)
        || clicked == seed_delegate_eid(base)
    {
        return true;
    }
    // Check if focused/clicked element is a queued chip
    var ti: i64 = 0;
    while ti < b.tasks.len {
        let tk .= b.tasks[ti];
        if tk.has_agent_id && clicked == qchip_eid(base, tk.id) {
            return true;
        }
        // Check if it's a DIFFERENT unassigned task (not the currently picked one)
        if !tk.has_agent_id && clicked == utask_eid(base, tk.id) {
            if !b.has_picked_task || !bytes_eq(b.picked_task_id, tk.id) {
                return true;
            }
        }
        ti += 1;
    }
    // Check if it's a specific agent row (let agent row click assign directly to that agent)
    var ai: i64 = 0;
    while ai < b.agents.len {
        if clicked == agent_row_eid(base, b.agents[ai].id) {
            return true;
        }
        ai += 1;
    }
    false
}

fn process_keyboard(b: DelegateBoard&, ui: kui_ui::Ui&, base: u64) -> bool {
    var consumed_activate = false;
    var ev_idx: i64 = 0;
    while ev_idx < ui.events.len {
        let ev = ui.events[ev_idx];
        if ev.kind == kui_ui::UiEventKind.KeyDown {
            let key = ui.event_key_name(ev);
            var digit: i64 = -1;
            if key == "1" { digit = 0; }
            else if key == "2" { digit = 1; }
            else if key == "3" { digit = 2; }
            else if key == "4" { digit = 3; }
            else if key == "5" { digit = 4; }
            else if key == "6" { digit = 5; }
            else if key == "7" { digit = 6; }
            else if key == "8" { digit = 7; }
            else if key == "9" { digit = 8; }

            if digit >= 0 {
                if b.has_picked_task && digit < b.agents.len {
                    let tid = b.picked_task_id;
                    let aid = b.agents[digit].id;
                    let _ = b.assign_task(tid, aid);
                }
            } else if key == "Down" || key == "ArrowDown" || key == "down" {
                if b.has_picked_task && b.agents.len > 0 {
                    let n = b.agents.len;
                    let cur = if b.hovered_agent_idx >= 0 && b.hovered_agent_idx < n {
                        b.hovered_agent_idx
                    } else {
                        0
                    };
                    b.hovered_agent_idx = (cur + 1) % n;
                }
            } else if key == "Up" || key == "ArrowUp" || key == "up" {
                if b.has_picked_task && b.agents.len > 0 {
                    let n = b.agents.len;
                    let cur = if b.hovered_agent_idx >= 0 && b.hovered_agent_idx < n {
                        b.hovered_agent_idx
                    } else {
                        0
                    };
                    b.hovered_agent_idx = if cur == 0 { n - 1 } else { cur - 1 };
                }
            } else if key == "Return" || key == "Enter" || key == "enter" || key == "Space" || key == " " {
                if b.has_picked_task
                    && b.hovered_agent_idx >= 0
                    && b.hovered_agent_idx < b.agents.len
                    && !is_clicked_other_control(b, base, ui.clicked_eid)
                {
                    let tid = b.picked_task_id;
                    let aid = b.agents[b.hovered_agent_idx].id;
                    let _ = b.assign_task(tid, aid);
                    consumed_activate = true;
                }
            } else if key == "Escape" || key == "escape" {
                b.has_picked_task = false;
                b.picked_task_id = [];
                b.has_suggestion = false;
                b.has_drag_preview = false;
                b.drag_preview_task_id = [];
                b.drag_preview_agent_id = [];
                b.has_hovered_overflow = false;
                b.hovered_overflow_agent = [];
                b.drag = DragState {};
            }
        }
        ev_idx += 1;
    }
    consumed_activate
}

fn update_hover_states(b: DelegateBoard&, ui: kui_ui::Ui&, base: u64) {
    // Update hovered agent row only on real pointer movement so keyboard Up/Down isn't overwritten.
    if ui.has_mouse_move() && !b.drag.dragging {
        let hit_ag = hit_test_agent_at(b.agents, ui, base, ui.mouse_pos);
        if hit_ag >= 0 {
            b.hovered_agent_idx = hit_ag;
        }
    }

    // Update `+N` overflow badge hover state for popover display.
    b.has_hovered_overflow = false;
    b.hovered_overflow_agent = [];
    if !b.drag.dragging {
        var ai: i64 = 0;
        while ai < b.agents.len {
            let aid = b.agents[ai].id;
            let indices = collect_agent_task_indices(b.tasks, aid);
            if indices.len > 3 {
                let me = more_eid(base, aid);
                let bounds = ui.bounds_of(me);
                let pop_id = more_popover_card_eid(base, aid);
                let pop_b = ui.bounds_of(pop_id);
                if ui.is_hovered(me) || (bounds.size.width > 1.0 && bounds.size.height > 1.0 && bounds.contains(ui.mouse_pos))
                    || ui.is_hovered(pop_id) || (pop_b.size.width > 1.0 && pop_b.contains(ui.mouse_pos))
                {
                    b.has_hovered_overflow = true;
                    b.hovered_overflow_agent = aid;
                    break;
                }
            }
            ai += 1;
        }
    }
}

fn update_interactions(b: DelegateBoard&, ui: kui_ui::Ui&, base: u64, zh: bool, rm: bool) {
    // 1. Empty state CTA button ("Load specialist team")
    if b.empty || b.agents.len == 0 {
        if ui.was_clicked(seed_delegate_eid(base)) {
            b.empty = false;
            b.agents = default_agents();
            let dt = default_tasks();
            b.tasks = dt;
            b.initial_tasks = dt;
            let sug = suggestion_new("t-flaky", "coder");
            b.has_suggestion = true;
            b.suggestion = sug;
            b.has_initial_suggestion = true;
            b.initial_suggestion = sug;
            b.has_picked_task = false;
            b.picked_task_id = [];
            b.hovered_agent_idx = -1;
        }
    }

    // 2. Header actions (Auto switch, Reset, + Task)
    if ui.was_clicked(auto_switch_eid(base)) {
        let next_m = if b.mode == DelegateMode.Auto { DelegateMode.Manual } else { DelegateMode.Auto };
        b.set_mode(next_m, rm);
    }
    if ui.was_clicked(reset_board_btn_eid(base)) {
        b.reset_board();
    }
    if ui.was_clicked(add_task_btn_eid(base)) {
        let _ = b.add_sample_task(rm);
    }

    if b.loading || b.empty || b.agents.len == 0 {
        return;
    }

    // 3. Pointer drag-and-drop (unassigned cards & visible queued chips)
    let drag_consumed = process_pointer_drag(b, ui, base, zh);

    // 4. Keyboard shortcuts (1-4, Up/Down, Return/Space, Escape)
    let key_consumed = process_keyboard(b, ui, base);

    // 5. Click actions (suppressed when drag released or Return/Space already assigned)
    if !drag_consumed && !key_consumed {
        var click_handled = false;

        // 5a. Check unassigned task card clicks (toggle pick)
        var ti: i64 = 0;
        while ti < b.tasks.len {
            if !b.tasks[ti].has_agent_id {
                let tid = b.tasks[ti].id;
                if ui.was_clicked(utask_eid(base, tid)) {
                    if b.has_picked_task && bytes_eq(b.picked_task_id, tid) {
                        b.has_picked_task = false;
                        b.picked_task_id = [];
                        b.has_suggestion = false;
                    } else {
                        b.has_picked_task = true;
                        b.picked_task_id = tid;
                        if b.hovered_agent_idx < 0 || b.hovered_agent_idx >= b.agents.len {
                            b.hovered_agent_idx = 0;
                        }
                    }
                    click_handled = true;
                    break;
                }
            }
            ti += 1;
        }

        // 5b. Check queued chip clicks (unassign cleanly WITHOUT picking it!)
        if !click_handled {
            var ai: i64 = 0;
            while ai < b.agents.len {
                let indices = collect_agent_task_indices(b.tasks, b.agents[ai].id);
                var q: i64 = 1;
                let qlim = min(indices.len, 3);
                while q < qlim {
                    let qti = indices[q];
                    let qtid = b.tasks[qti].id;
                    if ui.was_clicked(qchip_eid(base, qtid)) {
                        let _ = b.assign_task(qtid, "");
                        click_handled = true;
                        break;
                    }
                    q += 1;
                }
                if click_handled { break; }
                ai += 1;
            }
        }

        // 5c. Check full agent card clicks (assign picked task or matching suggestion)
        if !click_handled {
            var ai: i64 = 0;
            while ai < b.agents.len {
                let aid = b.agents[ai].id;
                if ui.was_clicked(agent_row_eid(base, aid)) {
                    if b.has_picked_task {
                        let tid = b.picked_task_id;
                        let _ = b.assign_task(tid, aid);
                    } else if b.has_suggestion && bytes_eq(b.suggestion.agent_id, aid) {
                        let stid = b.suggestion.task_id;
                        let _ = b.assign_task(stid, aid);
                    }
                    break;
                }
                ai += 1;
            }
        }
    }

    // 6. Live hover states (agent preview target & `+N` overflow tooltip)
    update_hover_states(b, ui, base);
}

// --- Shared Visual Sub-Builders (1:1 Rust ProChrome Parity) ---

fn board_rolling_usd(
    ui: kui_ui::Ui&,
    eid: u64,
    value: f64,
    prefix: const u8[:],
    size_px: f32,
    medium: bool,
    color: kgpui::Hsla,
) -> kui_ui::El {
    let shown, dy = kui::pro_rolling_value(ui, eid, value);
    let txt = fmt_usd(shown, prefix);
    var lbl = kui_ui::text_el(ui, txt)
        .text_size(size_px)
        .text_color(color)
        .whitespace_nowrap();
    if medium { lbl = lbl.font_medium(); }
    if abs(dy) > 0.01 {
        return kui_ui::div(ui).relative().top(dy).flex_none().child(lbl);
    }
    lbl
}

fn board_rolling_int(
    ui: kui_ui::Ui&,
    eid: u64,
    value: i64,
    prefix: const u8[:],
    suffix: const u8[:],
    size_px: f32,
    medium: bool,
    color: kgpui::Hsla,
) -> kui_ui::El {
    let shown, dy = kui::pro_rolling_value(ui, eid, value);
    let iv = floor(shown + 0.5) as i64;
    var txt: u8[..32] = [];
    format(txt, prefix, iv, suffix);
    var lbl = kui_ui::text_el(ui, txt)
        .text_size(size_px)
        .text_color(color)
        .whitespace_nowrap();
    if medium { lbl = lbl.font_medium(); }
    if abs(dy) > 0.01 {
        return kui_ui::div(ui).relative().top(dy).flex_none().child(lbl);
    }
    lbl
}

fn build_board_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    label: const u8[:],
    has_icon: bool,
    icon: kui::ProIcon,
    style_kind: kui::ProBtnStyle,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "hov"), ui.is_hovered(eid));
    let down = if rm { 0.0 } else { kui::pro_snappy(ui, eid_key(eid, "prs"), ui.control_pressed(eid)) };
    let rest_bg = match style_kind {
        Primary => p.primary,
        Secondary => p.card,
        Ghost => kgpui::transparent_black(),
        Danger => p.red_soft,
        Subtle => p.subtle,
    };
    let hov_bg = match style_kind {
        Primary => kui::pro_mix_color(p.primary, p.on_primary, 0.12),
        Secondary => p.chip_hover,
        Ghost => p.hover,
        Danger => p.red.opacity(0.22),
        Subtle => p.hover,
    };
    let fg = match style_kind {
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
    let face_bg = kui::pro_mix_color(rest_bg, hov_bg, hov);

    var inner = kui_ui::div(ui)
        .relative()
        .top(0.5 * down)
        .flex_row()
        .items_center()
        .justify_center()
        .gap(5.0);
    if has_icon {
        inner = inner.child(kui::pro_icon(ui, icon, 13.0, fg));
    }
    inner = inner.child(
        kui_ui::text_el(ui, label)
            .text_size(12.5)
            .font_medium()
            .text_color(fg)
            .whitespace_nowrap(),
    );

    var btn = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(label)
        .tab_index(0)
        .h(28.0)
        .px_pad(9.0)
        .flex_none()
        .rounded(7.0)
        .bg(face_bg)
        .cursor_pointer()
        .focus_ring(p.focus)
        .flex_row()
        .items_center()
        .justify_center()
        .child(inner);
    if bc.a > 0.001 {
        btn = btn.border_1().border_color(bc);
    }
    btn
}

// Scoped 34x20 capsule switch matching `pro_switch` in `pro_chrome.rs` (synced immediately on Reset).
fn build_auto_switch(
    ui: kui_ui::Ui&,
    sw_eid: u64,
    checked: bool,
    aria: const u8[:],
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let pos = kui::pro_phase(ui, eid_key(sw_eid, "position"), checked, 0.28, 0.28);
    let tint = kui::pro_phase(ui, eid_key(sw_eid, "tint"), checked, 0.22, 0.22);
    let hov = kui::pro_snappy(ui, eid_key(sw_eid, "hover"), ui.is_hovered(sw_eid));
    let pressed = ui.control_pressed(sw_eid);
    let extra = if rm { 0.0 } else { 3.5 * kui::pro_snappy(ui, eid_key(sw_eid, "stretch"), pressed) };
    let off_track = if p.dark { kui_ui::rgb(0x3a3a3f) } else { kui_ui::rgb(0xe2e2e2) };
    let off_hover = kui::pro_mix_color(off_track, p.ink, 0.08 * hov);
    let track_bg = kui::pro_mix_color(off_hover, p.primary, tint);
    let thumb_bg = kui::pro_mix_color(kgpui::white(), p.on_primary, tint);
    let thumb_x = 2.0 + pos * (14.0 - extra);

    var thumb = kui_ui::div(ui)
        .absolute()
        .left(thumb_x)
        .top(2.0)
        .w(16.0 + extra)
        .h(16.0)
        .rounded_full()
        .bg(thumb_bg);
    if !p.dark {
        thumb = thumb.shadow_sm();
    }

    kui_ui::div(ui)
        .id_u64(sw_eid)
        .role(kgpui::Role.Switch)
        .aria_label(aria)
        .checked(checked)
        .tab_index(0)
        .relative()
        .flex_none()
        .w(34.0)
        .h(20.0)
        .rounded_full()
        .bg(track_bg)
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(thumb)
}

fn build_spinner_canvas(ui: kui_ui::Ui&, angle: f32, color: kgpui::Hsla) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let cx: f32 = 6.5;
    let cy: f32 = 6.5;
    let rad: f32 = 4.6;
    pb.add_circle(cx, cy, rad, 16);
    pb.stroke_into(dl, 1.5, color.opacity(0.25), true);
    pb.reset();
    pb.add_arc(cx, cy, rad, angle, angle + TAU_F * 0.28, 10);
    pb.stroke_into(dl, 1.6, color, true);
    kui_ui::canvas_el(ui, 13.0, 13.0, dl.vertices)
}

fn build_tool_tiles(
    ui: kui_ui::Ui&,
    tools: const (u8[..24])[:],
    tile_sz: f32,
    gap_px: f32,
    max_count: i64,
) -> kui_ui::El {
    var row = kui_ui::div(ui).flex_none().flex_row().items_center().gap(gap_px);
    var idx: i64 = 0;
    let lim = min(tools.len, max_count);
    while idx < lim {
        row = row.child(kui::pro_app_tile(ui, tools[idx], tile_sz));
        idx += 1;
    }
    row
}

// --- Section Builders (Loop-Bearing Helpers Taking Dynamic Slices for libtcc -O2 Safety) ---

fn build_header(
    ui: kui_ui::Ui&,
    base: u64,
    title_str: const u8[:],
    hint_str: const u8[:],
    has_unassigned: bool,
    is_auto: bool,
    narrow: bool,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let auto_ctrl = kui_ui::div(ui)
        .flex_none()
        .flex_row()
        .items_center()
        .gap(7.0)
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "Auto", "自动指派"))
                .text_size(12.0)
                .font_medium()
                .text_color(if is_auto { p.strong } else { p.muted })
                .whitespace_nowrap(),
        )
        .child(build_auto_switch(
            ui,
            auto_switch_eid(base),
            is_auto,
            kui::tr(ui, "Auto-assign tasks", "自动将任务分发给最早空闲的智能体"),
            p,
            rm,
        ));

    if narrow {
        var right_ctrls = kui_ui::div(ui)
            .flex_row()
            .flex_wrap()
            .items_center()
            .gap(6.0);
        if !has_unassigned {
            right_ctrls = right_ctrls
                .child(build_board_btn(
                    ui,
                    reset_board_btn_eid(base),
                    kui::tr(ui, "Reset", "重置"),
                    true,
                    kui::ProIcon.Undo,
                    kui::ProBtnStyle.Ghost,
                    p,
                    rm,
                ))
                .child(build_board_btn(
                    ui,
                    add_task_btn_eid(base),
                    kui::tr(ui, "+ Task", "+ 任务"),
                    false,
                    kui::ProIcon.Plus,
                    kui::ProBtnStyle.Secondary,
                    p,
                    rm,
                ));
        }
        right_ctrls = right_ctrls.child(auto_ctrl);

        return kui_ui::div(ui)
            .w_full()
            .min_w_0()
            .px_pad(12.0)
            .py_pad(10.0)
            .border_b_1()
            .border_color(p.line)
            .flex_col()
            .gap(6.0)
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .min_w_0()
                    .flex_row()
                    .flex_wrap()
                    .items_center()
                    .justify_between()
                    .gap(8.0)
                    .child(
                        kui_ui::div(ui)
                            .flex_none()
                            .flex_row()
                            .items_center()
                            .gap(8.0)
                            .child(kui::pro_svg(ui, SPARK_SVG, 15.0, 14.0, p.accent_info))
                            .child(
                                kui_ui::text_el(ui, title_str)
                                    .text_size(13.5)
                                    .font_medium()
                                    .text_color(p.strong)
                                    .whitespace_nowrap(),
                            ),
                    )
                    .child(right_ctrls),
            )
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .min_w_0()
                    .child(
                        kui_ui::text_el(ui, hint_str)
                            .text_size(12.0)
                            .text_color(p.muted)
                            .truncate(),
                    ),
            );
    }

    var hdr = kui_ui::div(ui)
        .w_full()
        .min_w_0()
        .px_pad(16.0)
        .py_pad(12.0)
        .border_b_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .gap(10.0)
        .child(kui::pro_svg(ui, SPARK_SVG, 15.0, 14.0, p.accent_info))
        .child(
            kui_ui::text_el(ui, title_str)
                .text_size(13.5)
                .font_medium()
                .text_color(p.strong)
                .whitespace_nowrap(),
        )
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .child(
                    kui_ui::text_el(ui, hint_str)
                        .text_size(12.0)
                        .text_color(p.muted)
                        .truncate(),
                ),
        );

    if !has_unassigned {
        hdr = hdr
            .child(build_board_btn(
                ui,
                reset_board_btn_eid(base),
                kui::tr(ui, "Reset", "重置"),
                true,
                kui::ProIcon.Undo,
                kui::ProBtnStyle.Ghost,
                p,
                rm,
            ))
            .child(build_board_btn(
                ui,
                add_task_btn_eid(base),
                kui::tr(ui, "+ Task", "+ 任务"),
                false,
                kui::ProIcon.Plus,
                kui::ProBtnStyle.Secondary,
                p,
                rm,
            ));
    }
    hdr.child(auto_ctrl)
}

fn build_loading_view(
    ui: kui_ui::Ui&,
    base: u64,
    title_str: const u8[:],
    header: kui_ui::El,
    avail_w: f32,
    narrow: bool,
    elapsed_secs: f32,
    card_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    let phase = frac_f32(elapsed_secs * 0.9);
    let body = if narrow {
        let sk_w = max(120.0, avail_w - 32.0);
        kui_ui::div(ui)
            .id_u64(loading_eid(base))
            .w_full()
            .p(14.0)
            .flex_col()
            .gap(12.0)
            .child(kui::pro_skeleton_bar_shimmer(ui, sk_w, 140.0, 10.0, phase))
            .child(kui::pro_skeleton_bar_shimmer(ui, sk_w, 220.0, 10.0, phase + 0.2))
    } else {
        let card_inner = max(360.0, min(740.0, avail_w) - 32.0);
        let left_w = if card_inner >= 702.0 { 228.0 } else { max(140.0, floor((card_inner - 14.0) * 0.33)) };
        let right_w = if card_inner >= 702.0 { 460.0 } else { max(180.0, card_inner - 14.0 - left_w) };
        kui_ui::div(ui)
            .id_u64(loading_eid(base))
            .w_full()
            .p(16.0)
            .flex_row()
            .gap(14.0)
            .child(kui::pro_skeleton_bar_shimmer(ui, left_w, 280.0, 10.0, phase))
            .child(kui::pro_skeleton_bar_shimmer(ui, right_w, 280.0, 10.0, phase + 0.2))
    };

    kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(title_str)
        .w_full()
        .min_w_0()
        .flex_row()
        .justify_center()
        .child(
            kui_ui::div(ui)
                .id_u64(card_eid(base))
                .w_full()
                .max_w(740.0)
                .min_w_0()
                .rounded(12.0)
                .bg(card_bg)
                .border_1()
                .border_color(p.line)
                .shadow(board_card_shadow(p.dark))
                .overflow_hidden()
                .flex_col()
                .child(header)
                .child(body),
        )
}

fn build_empty_view(
    ui: kui_ui::Ui&,
    base: u64,
    title_str: const u8[:],
    header: kui_ui::El,
    card_bg: kgpui::Hsla,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let empty_box = kui_ui::div(ui)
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
                .child(kui::pro_icon(ui, kui::ProIcon.Users, 18.0, p.muted)),
        )
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "No agents available", "暂无可指派智能体"))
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
                            "Configure specialist agents to dispatch tasks and preview completion times.",
                            "配置专职智能体即可拖拽分发任务并预览预计繁忙截止时间。",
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
                .child(build_board_btn(
                    ui,
                    seed_delegate_eid(base),
                    kui::tr(ui, "Load specialist team", "加载智能体团队"),
                    false,
                    kui::ProIcon.Users,
                    kui::ProBtnStyle.Secondary,
                    p,
                    rm,
                )),
        );

    kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(title_str)
        .w_full()
        .min_w_0()
        .flex_row()
        .justify_center()
        .child(
            kui_ui::div(ui)
                .id_u64(card_eid(base))
                .w_full()
                .max_w(740.0)
                .min_w_0()
                .rounded(12.0)
                .bg(card_bg)
                .border_1()
                .border_color(p.line)
                .shadow(board_card_shadow(p.dark))
                .overflow_hidden()
                .flex_col()
                .child(header)
                .child(empty_box),
        )
}

fn build_unassigned_stack(
    ui: kui_ui::Ui&,
    base: u64,
    tasks_in: const DelegateTask[:],
    has_picked: bool,
    picked_id: const u8[:],
    has_prev: bool,
    prev_task_idx: i64,
    dragging_active: bool,
    drag_task_id: const u8[:],
    card_bg: kgpui::Hsla,
    zh: bool,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El, i64 {
    var stack = kui_ui::div(ui).w_full().min_w_0().flex_col().gap(5.0);
    var count: i64 = 0;
    var ti: i64 = 0;
    while ti < tasks_in.len {
        let tk .= tasks_in[ti];
        if !tk.has_agent_id {
            count += 1;
            let teid = utask_eid(base, tk.id);
            let is_picked = (has_picked && bytes_eq(picked_id, tk.id))
                || (has_prev && prev_task_idx == ti);
            let is_dragged = dragging_active && bytes_eq(drag_task_id, tk.id);
            let ttl = task_display_title(tk, zh);

            let hov = kui::pro_snappy(ui, eid_key(teid, "hov"), ui.is_hovered(teid));
            let down = if rm { 0.0 } else { kui::pro_snappy(ui, eid_key(teid, "prs"), ui.control_pressed(teid)) };
            let sel_t = kui::pro_phase(ui, eid_key(teid, "sel"), is_picked, 0.20, 0.20);
            let target_bg = p.accent_soft;
            let target_edge = p.blue.opacity(0.38);
            let rest_bg = if is_picked { target_bg } else { card_bg };
            let hov_bg = if is_picked { target_bg } else { p.hover };
            let rest_bdr = if is_picked { target_edge } else { p.line };
            let hov_bdr = if is_picked { target_edge } else { p.line_strong };
            let eff_bg = kui::pro_mix_color(rest_bg, hov_bg, max(hov, sel_t * 0.65));
            let eff_bdr = kui::pro_mix_color(rest_bdr, hov_bdr, max(hov, sel_t));

            var aria_buf: u8[..128] = [];
            format(aria_buf, ttl, ", ~", tk.estimate_minutes, " min");

            var meta = kui_ui::div(ui).flex_row().items_center().gap(5.5);
            if tk.tools.len > 0 {
                meta = meta.child(build_tool_tiles(ui, tk.tools, 15.0, 4.0, MAX_TOOLS));
            }
            meta = meta.child(board_rolling_int(
                ui,
                utask_est_eid(base, tk.id),
                tk.estimate_minutes,
                "~",
                " min",
                11.5,
                false,
                p.muted,
            ));

            var card = kui_ui::div(ui)
                .id_u64(teid)
                .role(kgpui::Role.Button)
                .aria_label(aria_buf)
                .selected(is_picked)
                .checked(is_picked)
                .tab_index(0)
                .w_full()
                .min_w_0()
                .rounded(8.0)
                .bg(eff_bg)
                .border_1()
                .border_color(eff_bdr)
                .cursor_grab()
                .focus_ring(p.focus)
                .child(
                    kui_ui::div(ui)
                        .relative()
                        .top(0.5 * down)
                        .w_full()
                        .min_w_0()
                        .px_pad(8.0)
                        .py_pad(8.5)
                        .flex_row()
                        .items_start()
                        .gap(7.0)
                        .child(
                            kui_ui::div(ui)
                                .pt(3.0)
                                .flex_none()
                                .child(kui::pro_svg(ui, GRIP_DOTS_SVG, 12.5, 12.0, p.faint)),
                        )
                        .child(
                            kui_ui::div(ui)
                                .flex_1()
                                .min_w_0()
                                .flex_col()
                                .gap(4.0)
                                .child(
                                    kui_ui::text_el(ui, ttl)
                                        .text_size(12.5)
                                        .font_medium()
                                        .text_color(p.ink)
                                        .truncate(),
                                )
                                .child(meta),
                        ),
                );
            if is_dragged {
                card = card.opacity(0.55);
            }
            stack = stack.child(card);
        }
        ti += 1;
    }

    if count == 0 {
        stack = stack.child(
            kui_ui::div(ui)
                .w_full()
                .min_h(72.0)
                .px_pad(10.0)
                .flex_col()
                .items_center()
                .justify_center()
                .gap(6.0)
                .child(kui::pro_check_draw(
                    ui,
                    all_delegated_chk_eid(base),
                    true,
                    18.0,
                    true,
                    p.green_ink,
                ))
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "All tasks handed off", "待办池已全部指派"))
                        .text_size(12.0)
                        .text_color(p.muted)
                        .text_center(),
                ),
        );
    }

    return stack, count;
}

fn build_unassigned_pile(
    ui: kui_ui::Ui&,
    base: u64,
    b: const DelegateBoard&,
    has_prev: bool,
    prev_task_idx: i64,
    narrow: bool,
    card_bg: kgpui::Hsla,
    lane_bg: kgpui::Hsla,
    zh: bool,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let stack, u_count = build_unassigned_stack(
        ui,
        base,
        b.tasks,
        b.has_picked_task,
        b.picked_task_id,
        has_prev,
        prev_task_idx,
        b.drag.dragging,
        b.drag.task_id,
        card_bg,
        zh,
        rm,
        p,
    );

    let pile_header = kui_ui::div(ui)
        .px_pad(4.0)
        .flex_row()
        .items_center()
        .gap(6.0)
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "Unassigned", "待分配"))
                .text_size(12.0)
                .text_color(p.muted)
                .whitespace_nowrap(),
        )
        .child(
            kui_ui::div(ui)
                .min_w(17.0)
                .h(17.0)
                .px_pad(4.5)
                .rounded(4.0)
                .bg(card_bg)
                .border_1()
                .border_color(p.line)
                .flex_none()
                .flex_row()
                .items_center()
                .justify_center()
                .child(board_rolling_int(
                    ui,
                    unassigned_cnt_eid(base),
                    u_count,
                    "",
                    "",
                    10.5,
                    true,
                    p.text,
                )),
        );

    var pile = kui_ui::div(ui)
        .id_u64(unassigned_pile_eid(base))
        .role(kgpui::Role.Group)
        .aria_label(kui::tr(ui, "Unassigned tasks", "未分配任务列表"))
        .p(8.0)
        .rounded(10.0)
        .bg(lane_bg)
        .flex_col()
        .gap(8.0)
        .child(pile_header)
        .child(stack);

    if b.drag.dragging && b.drag.over_pile {
        pile = pile.border_1().border_color(p.line_strong);
    }

    if narrow {
        return kui_ui::div(ui)
            .w_full()
            .min_w_0()
            .px_pad(12.0)
            .pt(12.0)
            .flex_col()
            .child(pile.w_full().min_w_0());
    }

    pile.w(236.0).flex_none().m(12.0).mr(0.0)
}

fn build_overflow_popover(
    ui: kui_ui::Ui&,
    base: u64,
    agent_id: const u8[:],
    tasks_in: const DelegateTask[:],
    task_indices: const i64[:],
    pop_amt: f32,
    anchor_left: bool,
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    var list = kui_ui::div(ui)
        .id_u64(more_popover_card_eid(base, agent_id))
        .px_pad(10.0)
        .py_pad(7.5)
        .rounded(8.0)
        .bg(p.primary)
        .shadow_lg()
        .flex_col()
        .gap(3.0);

    var q: i64 = 3;
    while q < task_indices.len {
        let tk .= tasks_in[task_indices[q]];
        let ttl = task_display_title(tk, zh);
        var mins_buf: u8[..16] = [];
        format(mins_buf, "~", tk.estimate_minutes, "m");
        list = list.child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .justify_between()
                .gap(10.0)
                .child(
                    kui_ui::text_el(ui, ttl)
                        .text_size(11.5)
                        .text_color(p.on_primary)
                        .whitespace_nowrap(),
                )
                .child(
                    kui_ui::text_el(ui, mins_buf)
                        .text_size(11.5)
                        .text_color(p.on_primary.opacity(0.65))
                        .whitespace_nowrap(),
                ),
        );
        q += 1;
    }

    let dy = 5.0 * (1.0 - pop_amt);
    var wrap = kui_ui::div(ui)
        .overlay()
        .absolute()
        .bottom(30.0 - dy)
        .opacity(pop_amt);
    if anchor_left {
        wrap = wrap.left(0.0);
    } else {
        wrap = wrap.right(0.0);
    }
    wrap.child(list)
}

fn build_agent_chips(
    ui: kui_ui::Ui&,
    base: u64,
    agent_id: const u8[:],
    tasks_in: const DelegateTask[:],
    task_indices: const i64[:],
    spin_angle: f32,
    show_overflow_tip: bool,
    dragging_active: bool,
    drag_task_id: const u8[:],
    avail_w: f32,
    narrow: bool,
    card_bg: kgpui::Hsla,
    zh: bool,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    var chips = kui_ui::div(ui).w_full().min_w_0().flex_row().flex_wrap().items_center().gap(5.0);
    let run_max_w = if narrow { max(90.0, min(160.0, avail_w - 115.0)) } else { 160.0 };
    let q_max_w = if narrow { max(85.0, min(150.0, avail_w - 125.0)) } else { 150.0 };

    var q: i64 = 0;
    let vis_lim = min(task_indices.len, 3);
    while q < vis_lim {
        let tk .= tasks_in[task_indices[q]];
        let qtitle = task_display_title(tk, zh);
        if q == 0 {
            chips = chips.child(
                kui_ui::div(ui)
                    .h(24.0)
                    .pl(6.5)
                    .pr(8.5)
                    .rounded(6.0)
                    .bg(p.accent_soft)
                    .flex_none()
                    .flex_row()
                    .items_center()
                    .gap(5.5)
                    .child(build_spinner_canvas(ui, spin_angle, p.accent_info))
                    .child(
                        kui_ui::div(ui)
                            .max_w(run_max_w)
                            .min_w_0()
                            .child(
                                kui_ui::text_el(ui, qtitle)
                                    .text_size(12.0)
                                    .font_medium()
                                    .text_color(p.accent_info)
                                    .truncate(),
                            ),
                    ),
            );
        } else {
            let qeid = qchip_eid(base, tk.id);
            let hov = kui::pro_snappy(ui, eid_key(qeid, "hov"), ui.is_hovered(qeid));
            let down = if rm { 0.0 } else { kui::pro_snappy(ui, eid_key(qeid, "prs"), ui.control_pressed(qeid)) };
            let chip_bg = kui::pro_mix_color(card_bg, p.hover, hov);
            let is_dragged = dragging_active && bytes_eq(drag_task_id, tk.id);

            var aria_buf: u8[..160] = [];
            format(aria_buf, qtitle, " (", kui::tr(ui, "click or drag to unassign", "点击退回待分配"), ")");

            var inner = kui_ui::div(ui)
                .relative()
                .top(0.5 * down)
                .h(24.0)
                .pl(6.0)
                .pr(8.0)
                .flex_row()
                .items_center()
                .gap(5.0);
            if tk.tools.len > 0 {
                inner = inner.child(build_tool_tiles(ui, tk.tools, 14.0, 3.0, 2));
            }
            inner = inner.child(
                kui_ui::div(ui)
                    .max_w(q_max_w)
                    .min_w_0()
                    .child(
                        kui_ui::text_el(ui, qtitle)
                            .text_size(12.0)
                            .text_color(p.ink)
                            .truncate(),
                    ),
            );

            var qchip = kui_ui::div(ui)
                .id_u64(qeid)
                .role(kgpui::Role.Button)
                .aria_label(aria_buf)
                .tab_index(0)
                .flex_none()
                .rounded(6.0)
                .bg(chip_bg)
                .border_1()
                .border_color(p.line_strong)
                .cursor_grab()
                .focus_ring(p.focus)
                .child(inner);
            if is_dragged {
                qchip = qchip.opacity(0.55);
            }
            chips = chips.child(qchip);
        }
        q += 1;
    }

    if task_indices.len > 3 {
        let extra_n = task_indices.len - 3;
        let me = more_eid(base, agent_id);
        var more_lbl: u8[..12] = [];
        format(more_lbl, "+", extra_n);

        let pop_amt = kui::pro_phase(ui, more_pop_eid(base, agent_id), show_overflow_tip, 0.20, 0.15);
        var more_chip = kui_ui::div(ui)
            .id_u64(me)
            .relative()
            .h(24.0)
            .px_pad(7.5)
            .rounded(6.0)
            .bg(card_bg)
            .border_1()
            .border_color(p.line)
            .flex_none()
            .flex_row()
            .items_center()
            .child(
                kui_ui::text_el(ui, more_lbl)
                    .text_size(11.5)
                    .font_medium()
                    .text_color(p.text)
                    .whitespace_nowrap(),
            );

        if show_overflow_tip || pop_amt > 0.003 {
            let m_bounds = ui.bounds_of(me);
            let anchor_left = m_bounds.size.width > 0.0 && (m_bounds.origin.x + m_bounds.size.width < 220.0);
            more_chip = more_chip.child(build_overflow_popover(
                ui,
                base,
                agent_id,
                tasks_in,
                task_indices,
                pop_amt,
                anchor_left,
                zh,
                p,
            ));
        }
        chips = chips.child(more_chip);
    }

    chips
}

fn build_load_badge(
    ui: kui_ui::Ui&,
    base: u64,
    ag: const DelegateAgent&,
    busy_mins: i64,
    is_targeted: bool,
    extra_m: i64,
    card_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    if is_targeted {
        let new_until = format_busy_clock(BASE_HOUR, BASE_MIN, busy_mins + extra_m);
        var prev_lbl: u8[..48] = [];
        format(prev_lbl, "+", extra_m, "m ", kui::tr(ui, "until", "至"), " ", new_until);

        var row = kui_ui::div(ui).flex_none().flex_row().items_center().gap(8.0);
        if ag.has_rate_per_min {
            let delta_cost = ag.rate_per_min * extra_m;
            row = row.child(board_rolling_usd(
                ui,
                delta_cost_eid(base, ag.id),
                delta_cost,
                "+$",
                11.5,
                true,
                p.accent_info,
            ));
        }
        return row.child(
            kui_ui::div(ui)
                .h(21.0)
                .px_pad(7.5)
                .rounded(5.5)
                .bg(card_bg)
                .border_1()
                .border_color(p.blue.opacity(0.35))
                .flex_none()
                .flex_row()
                .items_center()
                .child(kui::pro_swap_label(
                    ui,
                    load_st_eid(base, ag.id),
                    prev_lbl,
                    11.0,
                    p.accent_info,
                    true,
                )),
        );
    }

    if busy_mins == 0 {
        return kui_ui::div(ui)
            .h(21.0)
            .px_pad(7.5)
            .rounded(5.5)
            .bg(p.green_soft)
            .flex_none()
            .flex_row()
            .items_center()
            .child(kui::pro_swap_label(
                ui,
                load_st_eid(base, ag.id),
                kui::tr(ui, "Free", "空闲"),
                11.0,
                p.green_ink,
                true,
            ));
    }

    let until_str = format_busy_clock(BASE_HOUR, BASE_MIN, busy_mins);
    var busy_lbl: u8[..48] = [];
    format(busy_lbl, kui::tr(ui, "Busy until", "忙至"), " ", until_str);
    kui_ui::div(ui)
        .h(21.0)
        .px_pad(7.5)
        .rounded(5.5)
        .bg(p.chip)
        .flex_none()
        .flex_row()
        .items_center()
        .child(kui::pro_swap_label(
            ui,
            load_st_eid(base, ag.id),
            busy_lbl,
            11.0,
            p.text,
            true,
        ))
}

fn build_agents_roster_rows(
    ui: kui_ui::Ui&,
    base: u64,
    agents_in: const DelegateAgent[:],
    tasks_in: const DelegateTask[:],
    has_prev: bool,
    prev_task_idx: i64,
    prev_agent_idx: i64,
    show_shortcuts: bool,
    has_hov_overflow: bool,
    hov_overflow_aid: const u8[:],
    dragging_active: bool,
    drag_task_id: const u8[:],
    drag_over_agent_idx: i64,
    spin_angle: f32,
    avail_w: f32,
    narrow: bool,
    card_bg: kgpui::Hsla,
    zh: bool,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    var roster = kui_ui::div(ui).w_full().min_w_0().flex_col().gap(5.0);
    var ai: i64 = 0;
    while ai < agents_in.len {
        let ag .= agents_in[ai];
        let busy_mins = agent_busy_minutes(ag, tasks_in);
        let task_indices = collect_agent_task_indices(tasks_in, ag.id);
        let is_targeted = has_prev && prev_agent_idx == ai && prev_task_idx >= 0 && prev_task_idx < tasks_in.len;
        let is_drag_over = dragging_active && drag_over_agent_idx == ai;
        let highlighted = is_targeted || is_drag_over;
        let extra_m = if is_targeted { tasks_in[prev_task_idx].estimate_minutes } else { 0 };
        let ag_name = agent_display_name(ag, zh);

        // Avatar (`28px` provider tile or `agent_avatar` fallback when provider absent)
        let avatar = if ag.has_provider && ag.provider.len > 0 {
            kui::pro_app_tile(ui, ag.provider, 28.0)
        } else {
            var seed_buf: u8[..128] = [];
            format(seed_buf, ag_name, " ", ag.model);
            kui::agent_avatar(ui, seed_buf, 28.0, p.accent_info, busy_mins > 0)
        };

        let load_badge = build_load_badge(ui, base, ag, busy_mins, is_targeted, extra_m, card_bg, p);

        // Proportional 0..60m timeline bar via `pro_spring_f32`
        let cur_ratio = kui_ui::clamp01(busy_mins / 60.0);
        let anim_cur = kui_ui::clamp01(kui::pro_spring_f32(ui, load_cur_eid(base, ag.id), cur_ratio, 0.34));
        let rem_space = max(0.0, 1.0 - anim_cur);
        let add_ratio = min(rem_space, max(0.0, (extra_m as f32) / 60.0));
        let anim_add = min(rem_space, max(0.0, kui::pro_spring_f32(ui, load_add_eid(base, ag.id), add_ratio, 0.28)));

        var timeline_bar = kui_ui::div(ui)
            .w_full()
            .h(4.0)
            .rounded(2.0)
            .bg(p.chip)
            .overflow_hidden()
            .flex_row()
            .items_center();
        if anim_cur > 0.002 {
            timeline_bar = timeline_bar.child(
                kui_ui::div(ui).h_full().w_pct(anim_cur).bg(p.ink.opacity(0.24)),
            );
        }
        if anim_add > 0.002 {
            timeline_bar = timeline_bar.child(
                kui_ui::div(ui).h_full().w_pct(anim_add).bg(p.accent_info),
            );
        }

        // Name row + `1`–`9` shortcut keycap badge when a task is picked
        var name_row = kui_ui::div(ui)
            .flex_row()
            .items_center()
            .gap(6.0)
            .min_w_0()
            .child(
                kui_ui::text_el(ui, ag_name)
                    .text_size(13.0)
                    .font_medium()
                    .text_color(p.strong)
                    .truncate(),
            );
        if show_shortcuts && ai < 9 {
            var key_buf: u8[..8] = [];
            format(key_buf, ai + 1);
            name_row = name_row.child(
                kui_ui::div(ui)
                    .id_u64(shortcut_badge_eid(base, ai))
                    .size(16.0)
                    .rounded(4.0)
                    .bg(card_bg)
                    .border_1()
                    .border_color(p.line)
                    .flex_none()
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(
                        kui_ui::text_el(ui, key_buf)
                            .text_size(10.0)
                            .font_medium()
                            .text_color(p.muted),
                    ),
            );
        }

        // Model + rate subtitle row
        var sub_row = kui_ui::div(ui)
            .flex_row()
            .items_center()
            .gap(6.0);
        if narrow {
            sub_row = sub_row.flex_wrap();
        }
        if ag.has_model && ag.model.len > 0 {
            sub_row = sub_row.child(
                kui_ui::text_el(ui, ag.model)
                    .text_size(12.0)
                    .text_color(p.muted)
                    .whitespace_nowrap(),
            );
        }
        if ag.has_rate_per_min {
            let rate_s = fmt_usd(ag.rate_per_min, "$");
            var rate_buf: u8[..32] = [];
            format(rate_buf, rate_s, "/min");
            sub_row = sub_row.child(
                kui_ui::text_el(ui, rate_buf)
                    .text_size(12.0)
                    .text_color(p.faint)
                    .whitespace_nowrap(),
            );
        }

        var top_info = kui_ui::div(ui)
            .w_full()
            .min_w_0()
            .flex_row()
            .items_start()
            .justify_between()
            .gap(8.0);
        if narrow {
            top_info = top_info.flex_wrap();
        }
        top_info = top_info
            .child(
                kui_ui::div(ui)
                    .min_w_0()
                    .flex_col()
                    .gap(1.5)
                    .child(name_row)
                    .child(sub_row),
            )
            .child(load_badge);

        var right_col = kui_ui::div(ui)
            .flex_1()
            .min_w_0()
            .flex_col()
            .gap(6.0)
            .child(top_info)
            .child(timeline_bar);

        if task_indices.len > 0 {
            let show_tip = has_hov_overflow && bytes_eq(hov_overflow_aid, ag.id);
            right_col = right_col.child(build_agent_chips(
                ui,
                base,
                ag.id,
                tasks_in,
                task_indices,
                spin_angle,
                show_tip,
                dragging_active,
                drag_task_id,
                avail_w,
                narrow,
                card_bg,
                zh,
                rm,
                p,
            ));
        }

        // Full agent card clickable + tactile hover/press + drag-over highlight
        let aeid = agent_row_eid(base, ag.id);
        let target_bg = p.accent_soft;
        let target_edge = p.blue.opacity(0.35);
        let spot = kui::pro_spring_f32(ui, agent_spot_eid(base, ag.id), if highlighted { 1.0 } else { 0.0 }, 0.22);
        let rest_row_bg = kui::pro_mix_color(kgpui::transparent_black(), target_bg, spot);
        let rest_row_edge = kui::pro_mix_color(kgpui::transparent_black(), target_edge, spot);
        let hov = kui::pro_snappy(ui, eid_key(aeid, "hov"), ui.is_hovered(aeid));
        let down = if rm { 0.0 } else { kui::pro_snappy(ui, eid_key(aeid, "prs"), ui.control_pressed(aeid)) };
        let hov_row_bg = if highlighted { target_bg } else { p.hover };
        let hov_row_edge = if highlighted { target_edge } else { p.line };
        let eff_bg = if is_drag_over { target_bg } else { kui::pro_mix_color(rest_row_bg, hov_row_bg, hov) };
        let eff_edge = if is_drag_over { target_edge } else { kui::pro_mix_color(rest_row_edge, hov_row_edge, hov) };

        var aria_q: u8[..96] = [];
        format(aria_q, ag_name, " queue");

        let ag_card = kui_ui::div(ui)
            .id_u64(aeid)
            .role(kgpui::Role.Group)
            .aria_label(aria_q)
            .selected(highlighted)
            .tab_index(0)
            .w_full()
            .min_w_0()
            .rounded(9.0)
            .bg(eff_bg)
            .border_1()
            .border_color(eff_edge)
            .cursor_pointer()
            .focus_ring(p.focus)
            .child(
                kui_ui::div(ui)
                    .relative()
                    .top(0.5 * down)
                    .w_full()
                    .min_w_0()
                    .p(9.0)
                    .flex_row()
                    .items_start()
                    .gap(10.0)
                    .child(avatar)
                    .child(right_col),
            );

        roster = roster.child(ag_card);
        ai += 1;
    }
    roster
}

fn build_agents_roster(
    ui: kui_ui::Ui&,
    base: u64,
    b: const DelegateBoard&,
    has_prev: bool,
    prev_task_idx: i64,
    prev_agent_idx: i64,
    elapsed_secs: f32,
    avail_w: f32,
    narrow: bool,
    card_bg: kgpui::Hsla,
    zh: bool,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let total_spend = total_queued_spend(b.agents, b.tasks);
    let spin_angle: f32 = if rm { -1.2 } else { frac_f32(elapsed_secs / 0.90) * TAU_F };

    let roster_rows = build_agents_roster_rows(
        ui,
        base,
        b.agents,
        b.tasks,
        has_prev,
        prev_task_idx,
        prev_agent_idx,
        b.has_picked_task,
        b.has_hovered_overflow,
        b.hovered_overflow_agent,
        b.drag.dragging,
        b.drag.task_id,
        b.drag.over_agent_idx,
        spin_angle,
        avail_w,
        narrow,
        card_bg,
        zh,
        rm,
        p,
    );

    let top_bar = kui_ui::div(ui)
        .px_pad(4.0)
        .flex_row()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "Agents", "智能体队列"))
                .text_size(12.0)
                .text_color(p.muted)
                .whitespace_nowrap(),
        )
        .child(
            kui_ui::div(ui)
                .flex_none()
                .flex_row()
                .items_center()
                .gap(4.0)
                .child(board_rolling_usd(
                    ui,
                    queue_spend_eid(base),
                    total_spend,
                    "$",
                    12.0,
                    true,
                    p.muted,
                ))
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "in queues", "队列预计费用"))
                        .text_size(12.0)
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                ),
        );

    let pad_px: f32 = if narrow { 12.0 } else { 14.0 };
    var panel = kui_ui::div(ui)
        .min_w_0()
        .p(pad_px)
        .flex_col()
        .gap(8.0)
        .child(top_bar)
        .child(roster_rows);

    if narrow {
        return panel.w_full();
    }
    panel.flex_1()
}

// Floating drag ghost following pointer cursor (`TaskDragGhost` in delegate_board.rs L239-276).
fn build_drag_ghost(
    ui: kui_ui::Ui&,
    base: u64,
    drag: DragState,
    p: kui::ProPalette,
) -> kui_ui::El {
    let root_b = ui.bounds_of(base);
    let ghost_w: f32 = 210.0;
    let ghost_h: f32 = 34.0;
    let vp_w = if ui.viewport_w > ghost_w + 8.0 { ui.viewport_w } else { 740.0 };
    let vp_h = if ui.viewport_h > ghost_h + 8.0 { ui.viewport_h } else { 480.0 };
    let target_vp_x = min(vp_w - ghost_w - 4.0, max(4.0, drag.cur_x - ghost_w * 0.5));
    let target_vp_y = min(vp_h - ghost_h - 4.0, max(4.0, drag.cur_y - ghost_h * 0.5));
    let local_x = target_vp_x - root_b.origin.x;
    let local_y = target_vp_y - root_b.origin.y;

    var est_buf: u8[..16] = [];
    format(est_buf, "~", drag.estimate_minutes, "m");

    kui_ui::div(ui)
        .id_u64(drag_ghost_eid(base))
        .overlay()
        .absolute()
        .left(local_x)
        .top(local_y)
        .w(ghost_w)
        .px_pad(10.0)
        .py_pad(7.5)
        .rounded(8.0)
        .bg(p.card)
        .border_1()
        .border_color(p.accent_info)
        .shadow_lg()
        .flex_row()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .child(
                    kui_ui::text_el(ui, drag.title)
                        .text_size(12.5)
                        .font_medium()
                        .text_color(p.strong)
                        .truncate(),
                ),
        )
        .child(
            kui_ui::text_el(ui, est_buf)
                .text_size(11.5)
                .text_color(p.accent_info)
                .whitespace_nowrap()
                .flex_none(),
        )
}

// --- Main Render Entry Points ---

fn render(b: DelegateBoard&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = ui.reduced_motion || kui::disabled_motion() || kui::theme_global().reduced_motion;
    let zh = is_zh(ui);
    let now = kui_ui::now_secs();
    if b.boot_at < 0.0 || now < b.boot_at {
        b.boot_at = now;
    }
    if b.last_auto_step < 0.0 || now < b.last_auto_step {
        b.last_auto_step = now;
    }
    let elapsed_secs: f32 = if rm { 0.0 } else { max(0.0, (now - b.boot_at) as f32) };
    let base = root_eid(b.id_str);

    // 1. Pre-render interaction handling (clicks, pointer drag-and-drop, keyboard shortcuts, hovers)
    update_interactions(b, ui, base, zh, rm);

    // 2. Auto-routing tick (0.92s interval; immediate drain under reduced_motion)
    var has_unassigned = b.unassigned_count() > 0;
    if !b.loading && !b.empty && b.agents.len > 0 && b.mode == DelegateMode.Auto && has_unassigned {
        if rm {
            while b.route_next_auto() {}
            has_unassigned = b.unassigned_count() > 0;
        } else {
            let dt = (now - b.last_auto_step) as f32;
            if dt >= AUTO_ROUTE_INTERVAL_SECS {
                b.last_auto_step = now;
                let _ = b.route_next_auto();
                has_unassigned = b.unassigned_count() > 0;
            }
            ui.request_animation_frame();
        }
    } else if !rm && (b.loading || (!b.empty && any_agent_busy(b.agents, b.tasks))) {
        ui.request_animation_frame();
    }

    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1f) } else { kui_ui::rgb(0xffffff) };
    let lane_bg = if p.dark {
        kgpui::hsla(0.0, 0.0, 1.0, 0.035)
    } else {
        kgpui::hsla(0.0, 0.0, 0.0, 0.035)
    };

    let vp_w = if ui.viewport_w > 40.0 { ui.viewport_w } else { 740.0 };
    let measured_w = ui.bounds_of(base).size.width;
    let vp_changed = b.last_vp_w > 0.0 && abs(b.last_vp_w - vp_w) > 1.0;
    b.last_vp_w = vp_w;
    let avail_w = if !vp_changed && measured_w > 40.0 { min(measured_w, vp_w) } else { vp_w };
    let narrow = avail_w < 580.0;

    let title_str: const u8[:] = if zh && b.has_title_zh && b.title_zh.len > 0 {
        b.title_zh
    } else {
        b.title
    };

    let hint_str: const u8[:] = if b.mode == DelegateMode.Auto {
        if has_unassigned {
            kui::tr(
                ui,
                "Auto-routing tasks to whichever agent frees up earliest…",
                "正自动将待办任务分发给最早空闲的智能体…",
            )
        } else {
            kui::tr(
                ui,
                "All tasks delegated — add a task to watch Auto route it",
                "全部任务已分派 —— 点击“+ 任务”可观察自动路由",
            )
        }
    } else if b.has_picked_task {
        kui::tr(
            ui,
            "Drag onto an agent, click an agent card, or press 1–4",
            "拖拽至智能体卡片，或直接点击智能体 / 按数字键 1–4 指派",
        )
    } else {
        kui::tr(
            ui,
            "Drag a task onto an agent",
            "将任务拖放到右侧智能体卡片上",
        )
    };

    let is_auto = b.mode == DelegateMode.Auto;
    let header = build_header(ui, base, title_str, hint_str, has_unassigned, is_auto, narrow, p, rm);

    // 3. Loading skeleton view
    if b.loading {
        return build_loading_view(ui, base, title_str, header, avail_w, narrow, elapsed_secs, card_bg, p);
    }

    // 4. Empty state view
    if b.empty || b.agents.len == 0 {
        return build_empty_view(ui, base, title_str, header, card_bg, p, rm);
    }

    // 5. Active two-column (or narrow-stacked) board
    let has_prev, prev_task_idx, prev_agent_idx = active_preview_pair(b);
    let left_pile = build_unassigned_pile(ui, base, b, has_prev, prev_task_idx, narrow, card_bg, lane_bg, zh, rm, p);
    let right_roster = build_agents_roster(
        ui,
        base,
        b,
        has_prev,
        prev_task_idx,
        prev_agent_idx,
        elapsed_secs,
        avail_w,
        narrow,
        card_bg,
        zh,
        rm,
        p,
    );

    let body = if narrow {
        kui_ui::div(ui)
            .w_full()
            .min_w_0()
            .flex_col()
            .items_stretch()
            .child(left_pile)
            .child(right_roster)
    } else {
        kui_ui::div(ui)
            .w_full()
            .min_w_0()
            .flex_row()
            .items_stretch()
            .child(left_pile)
            .child(right_roster)
    };

    var outer = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(title_str)
        .relative()
        .w_full()
        .min_w_0()
        .flex_row()
        .justify_center()
        .child(
            kui_ui::div(ui)
                .id_u64(card_eid(base))
                .w_full()
                .max_w(740.0)
                .min_w_0()
                .rounded(12.0)
                .bg(card_bg)
                .border_1()
                .border_color(p.line)
                .shadow(board_card_shadow(p.dark))
                .overflow_hidden()
                .flex_col()
                .child(header)
                .child(body),
        );

    if b.drag.dragging {
        outer = outer.child(build_drag_ghost(ui, base, b.drag, p));
    }

    outer
}

// Argument-order compatibility overload (`render(ui, b)`).
fn render(ui: kui_ui::Ui&, b: DelegateBoard&) -> kui_ui::El {
    render(b, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: DelegateBoard[16] = [DelegateBoard {}; 16];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("delegate-board"); }
    buf48(str("delegate-board-", slot))
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let st .= previews[slot];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        st = new(preview_slot_id(slot));
    }
    st.render(ui)
}
