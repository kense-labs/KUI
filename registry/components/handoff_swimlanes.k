// HandoffSwimlanes — Process swimlane diagram across people, agents, and tools with
// live handoff pulses, topological DAG column layout with cycle cutting, rounded bezier
// approval gate diamonds, clickable gate caption pills, connected-chain spotlighting,
// anchored floating detail popovers, loading/empty states, keyboard navigation, and EN/ZH.
//
// 1:1 source-level, visual, layout, motion, responsive, keyboard, and interaction pure-K port of:
//   - KUI registry/src/components/handoff_swimlanes.rs (commit 1bc549e)
//   - KUI apps/story/src/extra_story/affect_pro.rs (L1180-1193)

namespace kui_handoff_swimlanes;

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

let VERCEL_MARK_SVG: const u8[:] = "<path d=\"M12 3.5 22 20.5H2z\" fill=\"currentColor\"></path>";
let CROSS_TINY_SVG: const u8[:] = "<path d=\"M7 7l10 10M17 7 7 17\" stroke=\"currentColor\" stroke-width=\"2.2\" stroke-linecap=\"round\"></path>";
let GATE_ASK_SVG: const u8[:] = "<circle cx=\"12\" cy=\"12\" r=\"2.4\" fill=\"currentColor\"></circle>";

const LANE_H: f32 = 60.0;
const TASK_H: f32 = 40.0;
const GATE_HIT: f32 = 26.0;
const EVENT_SIDE: f32 = 18.0;
const TAU: f32 = 6.2831853;

const MAX_LANES: i64 = 12;
const MAX_TASKS: i64 = 24;
const MAX_PREDS: i64 = 8;
const MAX_SUCCS: i64 = 8;
const MAX_EVENTS: i64 = 32;

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:handoff_swimlanes:slot0",  "demo:handoff_swimlanes:slot1",
    "demo:handoff_swimlanes:slot2",  "demo:handoff_swimlanes:slot3",
    "demo:handoff_swimlanes:slot4",  "demo:handoff_swimlanes:slot5",
    "demo:handoff_swimlanes:slot6",  "demo:handoff_swimlanes:slot7",
    "demo:handoff_swimlanes:slot8",  "demo:handoff_swimlanes:slot9",
    "demo:handoff_swimlanes:slot10", "demo:handoff_swimlanes:slot11",
    "demo:handoff_swimlanes:slot12", "demo:handoff_swimlanes:slot13",
    "demo:handoff_swimlanes:slot14", "demo:handoff_swimlanes:slot15",
];

// --- ElementId Helpers (1:1 with `pro_eid(&self.id, ...)` in handoff_swimlanes.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn root_eid(id_str: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id_str.len > 0 { id_str } else { "handoff-swimlanes" })
}

fn stage_eid(base: u64) -> u64 { eid_key(base, "swim-stage") }
fn reset_btn_eid(base: u64) -> u64 { eid_key(base, "reset-run") }
fn done_cnt_eid(base: u64) -> u64 { eid_key(base, "swim-done-cnt") }
fn run_status_eid(base: u64) -> u64 { eid_key(base, "run-status") }
fn hdr_chk_eid(base: u64) -> u64 { eid_key(base, "swim-hdr-chk") }
fn run_lbl_eid(base: u64) -> u64 { eid_key(base, "swim-run-lbl") }
fn card_pres_eid(base: u64) -> u64 { eid_key(base, "swim-card-pres") }
fn card_vtx_eid(base: u64) -> u64 { eid_key(base, "swim-card-vtx") }
fn announce_eid(base: u64) -> u64 { eid_key(base, "swim-announce") }
fn toast_eid(base: u64) -> u64 { eid_key(base, "swim-toast") }
fn loading_eid(base: u64) -> u64 { eid_key(base, "swim-loading") }
fn empty_eid(base: u64) -> u64 { eid_key(base, "swim-empty") }

fn lane_btn_eid(base: u64, lane_id: const u8[:]) -> u64 {
    eid_key(base, str("lane-btn-", lane_id))
}

fn node_btn_eid(base: u64, task_id: const u8[:]) -> u64 {
    eid_key(base, str("node-", task_id))
}

fn gate_pill_eid(base: u64, task_id: const u8[:]) -> u64 {
    eid_key(base, str("gate-pill-", task_id))
}

fn node_op_eid(base: u64, task_id: const u8[:]) -> u64 {
    eid_key(base, str("swim-nop-", task_id))
}

fn task_chk_eid(base: u64, task_id: const u8[:]) -> u64 {
    eid_key(base, str("swim-chk-", task_id))
}

fn gate_chk_eid(base: u64, task_id: const u8[:]) -> u64 {
    eid_key(base, str("swim-gchk-", task_id))
}

fn task_strike_eid(base: u64, task_id: const u8[:]) -> u64 {
    eid_key(base, str("swim-strike-", task_id))
}

fn edge_vis_eid(base: u64, src_id: const u8[:], dst_id: const u8[:]) -> u64 {
    eid_key(base, str("swim-ev-", src_id, "-", dst_id))
}

fn edge_spt_eid(base: u64, src_id: const u8[:], dst_id: const u8[:]) -> u64 {
    eid_key(base, str("swim-es-", src_id, "-", dst_id))
}

fn card_task_eid(base: u64, task_id: const u8[:]) -> u64 {
    eid_key(base, str("card-task-", task_id))
}

fn card_lane_eid(base: u64, lane_id: const u8[:]) -> u64 {
    eid_key(base, str("card-lane-", lane_id))
}

fn close_task_eid(base: u64, task_id: const u8[:]) -> u64 {
    eid_key(base, str("close-", task_id))
}

fn close_lane_eid(base: u64, lane_id: const u8[:]) -> u64 {
    eid_key(base, str("close-lane-", lane_id))
}

fn rej_btn_eid(base: u64, task_id: const u8[:]) -> u64 {
    eid_key(base, str("rej-", task_id))
}

fn app_btn_eid(base: u64, task_id: const u8[:]) -> u64 {
    eid_key(base, str("app-", task_id))
}

fn step_btn_eid(base: u64, task_id: const u8[:]) -> u64 {
    eid_key(base, str("step-", task_id))
}

fn dchk_eid(base: u64, task_id: const u8[:]) -> u64 {
    eid_key(base, str("sw-dchk-", task_id))
}

// --- UTF-8 Safe Bounded Buffers, String & Math Helpers ---

fn utf8_clip(src: const u8[:], cap: i64) -> i64 {
    var n = min(src.len, cap);
    while n > 0 && n < src.len && (src[n] & 0xc0) == 0x80 {
        n -= 1;
    }
    n
}

fn buf16(src: const u8[:]) -> u8[..16] {
    var out: u8[..16] = [];
    let n = utf8_clip(src, 16);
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

fn eq_ci(lhs: const u8[:], rhs: const u8[:]) -> bool {
    if lhs.len != rhs.len { return false; }
    var idx: i64 = 0;
    while idx < lhs.len {
        var a = lhs[idx];
        var b = rhs[idx];
        if a >= 'A' && a <= 'Z' { a += 32; }
        if b >= 'A' && b <= 'Z' { b += 32; }
        if a != b { return false; }
        idx += 1;
    }
    true
}

fn frac_f32(val: f32) -> f32 {
    let f = val - (floor(val as f64) as f32);
    if f < 0.0 { f + 1.0 } else { f }
}

fn clamp_f32(v: f32, lo: f32, hi: f32) -> f32 {
    if v < lo { return lo; }
    if v > hi { return hi; }
    v
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn tr_zh(zh: bool, en: const u8[:], cn: const u8[:]) -> const u8[:] {
    if zh { return cn; }
    en
}

fn pick_loc(zh: bool, en: const u8[:], cn: const u8[:]) -> const u8[:] {
    if zh && cn.len > 0 { return cn; }
    en
}

fn swim_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.045), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

fn swim_task_shadow_xs() -> kgpui::BoxShadow {
    kui_ui::box_shadow(kgpui::black().opacity(0.06), kui_ui::point(0.0, 1.0), 2.0, 0.0)
}

// --- Public Data Types, Constructors & Builders (1:1 Rust Parity) ---

// Participant category determining how a `SwimLane` mark is rendered.
enum SwimLaneKind {
    Person,
    Agent,
    Tool,
}

// Accent color preset for a `SwimLane`.
enum SwimLaneTone {
    Blue,
    Purple,
    Cyan,
    Green,
    Amber,
    Neutral,
}

fn resolve_lane_tone(tone: SwimLaneTone, kind: SwimLaneKind, p: kui::ProPalette) -> kgpui::Hsla {
    match kind {
        Person => p.ink,
        Tool => p.muted,
        Agent => match tone {
            Blue => if p.dark {
                kgpui::hsla(218.0 / 360.0, 1.0, 0.65, 0.88)
            } else {
                kgpui::hsla(214.0 / 360.0, 1.0, 0.45, 0.82)
            },
            Purple => p.purple.opacity(0.88),
            Cyan => p.cyan.opacity(0.88),
            Green => p.green.opacity(0.92),
            Amber => p.amber.opacity(0.90),
            Neutral => p.ink,
        },
    }
}

// Participant row in `HandoffSwimlanes`.
struct SwimLane {
    id: u8[..32] = [],
    name: u8[..48] = [],
    name_zh: u8[..48] = [],
    kind: SwimLaneKind = SwimLaneKind.Agent,
    role: u8[..48] = [],
    role_zh: u8[..48] = [],
    has_role: bool = false,
    logo: u8[..32] = [],
    has_logo: bool = false,
    tone: SwimLaneTone = SwimLaneTone.Blue,
    custom_color: kgpui::Hsla = kgpui::transparent_black(),
    has_custom_color: bool = false,
    description: u8[..192] = [],
    description_zh: u8[..192] = [],
    has_description: bool = false,
}

fn lane_new(id: const u8[:], name: const u8[:]) -> SwimLane {
    SwimLane {
        id: buf32(id),
        name: buf48(name),
        name_zh: [],
        kind: SwimLaneKind.Agent,
        role: [],
        role_zh: [],
        has_role: false,
        logo: [],
        has_logo: false,
        tone: SwimLaneTone.Blue,
        custom_color: kgpui::transparent_black(),
        has_custom_color: false,
        description: [],
        description_zh: [],
        has_description: false,
    }
}

fn swim_lane_new(id: const u8[:], name: const u8[:]) -> SwimLane {
    lane_new(id, name)
}

fn with_kind(lane: SwimLane, kind: SwimLaneKind) -> SwimLane {
    var out = lane;
    out.kind = kind;
    out
}

fn with_role(lane: SwimLane, role: const u8[:]) -> SwimLane {
    var out = lane;
    out.role = buf48(role);
    out.has_role = out.role.len > 0;
    out
}

fn with_role_zh(lane: SwimLane, role_zh: const u8[:]) -> SwimLane {
    var out = lane;
    out.role_zh = buf48(role_zh);
    if out.role_zh.len > 0 { out.has_role = true; }
    out
}

fn with_name_zh(lane: SwimLane, name_zh: const u8[:]) -> SwimLane {
    var out = lane;
    out.name_zh = buf48(name_zh);
    out
}

fn with_logo(lane: SwimLane, logo: const u8[:]) -> SwimLane {
    var out = lane;
    out.logo = buf32(logo);
    out.has_logo = out.logo.len > 0;
    out
}

fn with_tone(lane: SwimLane, tone: SwimLaneTone) -> SwimLane {
    var out = lane;
    out.tone = tone;
    out
}

fn with_color(lane: SwimLane, color: kgpui::Hsla) -> SwimLane {
    var out = lane;
    out.custom_color = color;
    out.has_custom_color = true;
    out
}

fn with_description(lane: SwimLane, description: const u8[:]) -> SwimLane {
    var out = lane;
    out.description = buf192(description);
    out.has_description = out.description.len > 0;
    out
}

fn with_description_zh(lane: SwimLane, description_zh: const u8[:]) -> SwimLane {
    var out = lane;
    out.description_zh = buf192(description_zh);
    if out.description_zh.len > 0 { out.has_description = true; }
    out
}

fn lane_color(lane: const SwimLane&, p: kui::ProPalette) -> kgpui::Hsla {
    if lane.has_custom_color {
        return lane.custom_color;
    }
    resolve_lane_tone(lane.tone, lane.kind, p)
}

// Visual node shape in `HandoffSwimlanes`.
enum SwimTaskKind {
    Task,
    Gate,
    Start,
    End,
}

// Execution state of a `SwimTask`.
enum SwimTaskStatus {
    Queued,
    Active,
    Waiting,
    Done,
    Failed,
    Skipped,
}

fn status_label_zh(zh: bool, st: SwimTaskStatus) -> const u8[:] {
    match st {
        Queued => tr_zh(zh, "Queued", "排队中"),
        Active => tr_zh(zh, "Running", "运行中"),
        Waiting => tr_zh(zh, "Waiting for you", "待你确认"),
        Done => tr_zh(zh, "Done", "已完成"),
        Failed => tr_zh(zh, "Failed", "失败"),
        Skipped => tr_zh(zh, "Skipped", "已跳过"),
    }
}

fn status_label(ui: const kui_ui::Ui&, st: SwimTaskStatus) -> const u8[:] {
    status_label_zh(is_zh(ui), st)
}

// Predecessor task id wrapper for fixed-capacity DAG adjacency lists.
struct TaskId {
    val: u8[..32] = [],
}

// Single step, approval gate, or start/end marker in `HandoffSwimlanes`.
struct SwimTask {
    id: u8[..32] = [],
    lane: u8[..32] = [],
    title: u8[..64] = [],
    title_zh: u8[..64] = [],
    status: SwimTaskStatus = SwimTaskStatus.Queued,
    kind: SwimTaskKind = SwimTaskKind.Task,
    has_after: bool = false,
    after: TaskId[..8] = [],
    duration: u8[..16] = [],
    has_duration: bool = false,
    detail: u8[..192] = [],
    detail_zh: u8[..192] = [],
    has_detail: bool = false,
}

fn task_new(id: const u8[:], lane: const u8[:], title: const u8[:]) -> SwimTask {
    SwimTask {
        id: buf32(id),
        lane: buf32(lane),
        title: buf64(title),
        title_zh: [],
        status: SwimTaskStatus.Queued,
        kind: SwimTaskKind.Task,
        has_after: false,
        after: [],
        duration: [],
        has_duration: false,
        detail: [],
        detail_zh: [],
        has_detail: false,
    }
}

fn swim_task_new(id: const u8[:], lane: const u8[:], title: const u8[:]) -> SwimTask {
    task_new(id, lane, title)
}

fn with_status(task: SwimTask, status: SwimTaskStatus) -> SwimTask {
    var out = task;
    out.status = status;
    out
}

fn with_kind(task: SwimTask, kind: SwimTaskKind) -> SwimTask {
    var out = task;
    out.kind = kind;
    out
}

fn with_after(task: SwimTask, after_ids: const (const u8[:])[:]) -> SwimTask {
    var out = task;
    out.has_after = true;
    out.after = [];
    var idx: i64 = 0;
    while idx < after_ids.len && out.after.len < MAX_PREDS {
        out.after.push(TaskId { val: buf32(after_ids[idx]) });
        idx += 1;
    }
    out
}

fn with_after_empty(task: SwimTask) -> SwimTask {
    var out = task;
    out.has_after = true;
    out.after = [];
    out
}

fn with_after_one(task: SwimTask, pred_id: const u8[:]) -> SwimTask {
    var out = task;
    out.has_after = true;
    out.after = [];
    out.after.push(TaskId { val: buf32(pred_id) });
    out
}

fn with_duration(task: SwimTask, duration: const u8[:]) -> SwimTask {
    var out = task;
    out.duration = buf16(duration);
    out.has_duration = out.duration.len > 0;
    out
}

fn with_detail(task: SwimTask, detail: const u8[:]) -> SwimTask {
    var out = task;
    out.detail = buf192(detail);
    out.has_detail = out.detail.len > 0;
    out
}

fn with_detail_zh(task: SwimTask, detail_zh: const u8[:]) -> SwimTask {
    var out = task;
    out.detail_zh = buf192(detail_zh);
    if out.detail_zh.len > 0 { out.has_detail = true; }
    out
}

fn with_title_zh(task: SwimTask, title_zh: const u8[:]) -> SwimTask {
    var out = task;
    out.title_zh = buf64(title_zh);
    out
}

// Active detail card target inside `HandoffSwimlanes`.
enum SwimSelection {
    None,
    Task { id: u8[..32] },
    Lane { id: u8[..32] },
}

fn selection_none() -> SwimSelection {
    SwimSelection.None
}

fn selection_task(id: const u8[:]) -> SwimSelection {
    SwimSelection.Task { id: buf32(id) }
}

fn selection_lane(id: const u8[:]) -> SwimSelection {
    SwimSelection.Lane { id: buf32(id) }
}

fn selection_is_some(sel: SwimSelection) -> bool {
    match sel {
        None => false,
        _ => true,
    }
}

fn selection_eq(lhs: SwimSelection, rhs: SwimSelection) -> bool {
    match lhs {
        None => match rhs {
            None => true,
            _ => false,
        },
        Task a => match rhs {
            Task b => bytes_eq(a.id, b.id),
            _ => false,
        },
        Lane a => match rhs {
            Lane b => bytes_eq(a.id, b.id),
            _ => false,
        },
    }
}

// Strongly typed events emitted by `HandoffSwimlanes`.
enum HandoffSwimlanesEvent {
    Select { selection: SwimSelection },
    Approve { task_id: u8[..32] },
    Reject { task_id: u8[..32] },
    Advance { task_id: u8[..32] },
}

// --- Topological DAG Layout & Cycle Cutting (Exact Rust Parity) ---

struct PlacedNode {
    task_idx: i64 = 0,
    lane_idx: i64 = 0,
    col: i64 = 0,
    preds: i64[..8] = [],
    succs: i64[..8] = [],
    x_left: f32 = 0.0,
    x_right: f32 = 0.0,
    x_center: f32 = 0.0,
    y_center: f32 = 0.0,
}

enum EdgeVisualState {
    Done,
    Live,
    Next,
}

struct SwimGraph {
    nodes: PlacedNode[..24] = [],
    col_count: i64 = 0,
}

struct IdxList {
    items: i64[..8] = [],
}

fn find_lane_idx_in(lanes: const SwimLane[:], lane_id: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < lanes.len {
        if bytes_eq(lanes[idx].id, lane_id) {
            return idx;
        }
        idx += 1;
    }
    -1
}

fn find_valid_node_by_id(
    tasks: const SwimTask[:],
    valid_indices: const i64[:],
    task_id: const u8[:],
) -> i64 {
    var idx: i64 = 0;
    while idx < valid_indices.len {
        let t_idx = valid_indices[idx];
        if bytes_eq(tasks[t_idx].id, task_id) {
            return idx;
        }
        idx += 1;
    }
    -1
}

fn graph_find_by_id(graph: const SwimGraph&, tasks: const SwimTask[:], task_id: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < graph.nodes.len {
        let t_idx = graph.nodes[idx].task_idx;
        if t_idx >= 0 && t_idx < tasks.len && bytes_eq(tasks[t_idx].id, task_id) {
            return idx;
        }
        idx += 1;
    }
    -1
}

fn idx_list_contains(list: const IdxList&, target: i64) -> bool {
    var idx: i64 = 0;
    while idx < list.items.len {
        if list.items[idx] == target { return true; }
        idx += 1;
    }
    false
}

recursive fn dfs_swim_visit(
    u: i64,
    raw_preds: const IdxList[:],
    clean_preds: IdxList[:],
    cols: i64[:],
    visit_state: u8[:],
) -> i64 {
    if visit_state[u] == 2 {
        return cols[u];
    }
    visit_state[u] = 1;
    var max_col: i64 = 0;
    var kept = IdxList {};
    var pi: i64 = 0;
    while pi < raw_preds[u].items.len {
        let pred_u = raw_preds[u].items[pi];
        pi += 1;
        if visit_state[pred_u] == 1 {
            // Cut cycle back-edge cleanly.
            continue;
        }
        let pc = dfs_swim_visit(pred_u, raw_preds, clean_preds, cols, visit_state);
        if pc + 1 > max_col {
            max_col = pc + 1;
        }
        if kept.items.len < MAX_PREDS {
            kept.items.push(pred_u);
        }
    }
    clean_preds[u] = kept;
    cols[u] = max_col;
    visit_state[u] = 2;
    max_col
}

// Build topological DAG from lanes & tasks, filtering unknown lanes / duplicate task ids and cutting cycles.
fn build_swim_graph(lanes: const SwimLane[:], tasks: const SwimTask[:]) -> SwimGraph {
    var valid_indices: i64[..24] = [];
    var t_idx: i64 = 0;
    while t_idx < tasks.len && valid_indices.len < MAX_TASKS {
        let ln_idx = find_lane_idx_in(lanes, tasks[t_idx].lane);
        if ln_idx >= 0 && find_valid_node_by_id(tasks, valid_indices, tasks[t_idx].id) < 0 {
            valid_indices.push(t_idx);
        }
        t_idx += 1;
    }

    let n = valid_indices.len;
    if n == 0 {
        return SwimGraph { nodes: [], col_count: 0 };
    }

    var raw_preds: IdxList[24] = [IdxList {}; 24];
    var clean_preds: IdxList[24] = [IdxList {}; 24];
    var succ_lists: IdxList[24] = [IdxList {}; 24];
    var cols: i64[24] = [0; 24];
    var visit_state: u8[24] = [0; 24];

    var n_idx: i64 = 0;
    while n_idx < n {
        let tk .= tasks[valid_indices[n_idx]];
        var list = IdxList {};
        if tk.has_after {
            var ai: i64 = 0;
            while ai < tk.after.len {
                let p_idx = find_valid_node_by_id(tasks, valid_indices, tk.after[ai].val);
                if p_idx >= 0 && p_idx != n_idx && !idx_list_contains(list, p_idx) && list.items.len < MAX_PREDS {
                    list.items.push(p_idx);
                }
                ai += 1;
            }
        } else if n_idx > 0 {
            list.items.push(n_idx - 1);
        }
        raw_preds[n_idx] = list;
        n_idx += 1;
    }

    var max_col_overall: i64 = 0;
    var u: i64 = 0;
    while u < n {
        let c = dfs_swim_visit(u, raw_preds[0..n], clean_preds[0..n], cols[0..n], visit_state[0..n]);
        if c > max_col_overall {
            max_col_overall = c;
        }
        u += 1;
    }

    var su: i64 = 0;
    while su < n {
        var pi: i64 = 0;
        while pi < clean_preds[su].items.len {
            let p_idx = clean_preds[su].items[pi];
            if succ_lists[p_idx].items.len < MAX_SUCCS {
                succ_lists[p_idx].items.push(su);
            }
            pi += 1;
        }
        su += 1;
    }

    var out_nodes: PlacedNode[..24] = [];
    var ni: i64 = 0;
    while ni < n {
        let orig_t = valid_indices[ni];
        let ln_idx = max(0, find_lane_idx_in(lanes, tasks[orig_t].lane));
        out_nodes.push(PlacedNode {
            task_idx: orig_t,
            lane_idx: ln_idx,
            col: cols[ni],
            preds: clean_preds[ni].items,
            succs: succ_lists[ni].items,
            x_left: 0.0,
            x_right: 0.0,
            x_center: 0.0,
            y_center: ln_idx * LANE_H + LANE_H * 0.5,
        });
        ni += 1;
    }

    SwimGraph {
        nodes: out_nodes,
        col_count: max_col_overall + 1,
    }
}

// Collect the full upstream + downstream connected chain for spotlighting.
fn collect_swim_chain(graph: const SwimGraph&, root_idx: i64) -> bool[24] {
    var out: bool[24] = [false; 24];
    if root_idx < 0 || root_idx >= graph.nodes.len {
        return out;
    }
    out[root_idx] = true;

    var up_stack: i64[..24] = [];
    up_stack.push(root_idx);
    while up_stack.len > 0 {
        let u = up_stack[up_stack.len - 1];
        up_stack.pop();
        var pi: i64 = 0;
        while pi < graph.nodes[u].preds.len {
            let p_idx = graph.nodes[u].preds[pi];
            if p_idx >= 0 && p_idx < graph.nodes.len && !out[p_idx] {
                out[p_idx] = true;
                if up_stack.len < MAX_TASKS { up_stack.push(p_idx); }
            }
            pi += 1;
        }
    }

    var dn_stack: i64[..24] = [];
    dn_stack.push(root_idx);
    while dn_stack.len > 0 {
        let u = dn_stack[dn_stack.len - 1];
        dn_stack.pop();
        var si: i64 = 0;
        while si < graph.nodes[u].succs.len {
            let s_idx = graph.nodes[u].succs[si];
            if s_idx >= 0 && s_idx < graph.nodes.len && !out[s_idx] {
                out[s_idx] = true;
                if dn_stack.len < MAX_TASKS { dn_stack.push(s_idx); }
            }
            si += 1;
        }
    }

    out
}

fn kind_col_rank(kind: SwimTaskKind) -> i64 {
    match kind {
        Start => 0,
        End => 0,
        Gate => 1,
        Task => 2,
    }
}

// Responsive column placement adapting `gap_x` (`12..24`) and `task_w` (`54..98` + bonus),
// with a tight-viewport fallback so narrow mobile screens (`390x760`) never overflow horizontally.
fn layout_swim_columns(graph: SwimGraph&, tasks: const SwimTask[:], canvas_w: f32, label_w: f32) {
    if graph.nodes.len == 0 || graph.col_count <= 0 {
        return;
    }
    let col_count = min(graph.col_count, MAX_TASKS);
    let avail = max(160.0, canvas_w - label_w - 10.0);

    var col_kinds: SwimTaskKind[24] = [SwimTaskKind.Start; 24];
    var ni: i64 = 0;
    while ni < graph.nodes.len {
        let c = graph.nodes[ni].col;
        if c >= 0 && c < col_count {
            let k = tasks[graph.nodes[ni].task_idx].kind;
            if kind_col_rank(k) > kind_col_rank(col_kinds[c]) {
                col_kinds[c] = k;
            }
        }
        ni += 1;
    }

    var task_col_cnt: i64 = 0;
    var fixed_non_task: f32 = 0.0;
    var ci: i64 = 0;
    while ci < col_count {
        match col_kinds[ci] {
            Start => { fixed_non_task += EVENT_SIDE; },
            End => { fixed_non_task += EVENT_SIDE; },
            Gate => { fixed_non_task += GATE_HIT; },
            Task => { task_col_cnt += 1; },
        }
        ci += 1;
    }
    let task_cols = max(1, task_col_cnt) as f32;
    let gaps = max(0, col_count - 1) as f32;

    // Exact Rust formula: adapt gap first (`12..24`), then task box width (`54..98`), plus spare bonus.
    var gap_x: f32 = 24.0;
    var task_w: f32 = 98.0;
    if fixed_non_task + task_cols * task_w + gaps * gap_x > avail {
        gap_x = clamp_f32((avail - fixed_non_task - task_cols * task_w) / max(1.0, gaps), 12.0, 24.0);
    }
    if fixed_non_task + task_cols * task_w + gaps * gap_x > avail {
        task_w = clamp_f32((avail - fixed_non_task - gaps * gap_x) / task_cols, 54.0, 98.0);
    } else if gaps > 0.0 {
        let spare = avail - (fixed_non_task + task_cols * task_w + gaps * gap_x);
        if spare > 0.0 {
            let bonus_w = clamp_f32(spare * 0.35 / task_cols, 0.0, 18.0);
            task_w += bonus_w;
            let rem = (avail - (fixed_non_task + task_cols * task_w)) / gaps;
            gap_x = clamp_f32(rem, 12.0, 46.0);
        }
    }

    // Tight-mobile overflow guard: only triggers when even min (54px task, 12px gap) exceeds `avail`
    // (e.g., 7-column workflow inside a 320-352px mobile canvas on 390px viewport).
    if fixed_non_task + task_cols * task_w + gaps * gap_x > avail {
        if gaps > 0.0 {
            gap_x = clamp_f32((avail - fixed_non_task - task_cols * task_w) / gaps, 6.0, 12.0);
        }
        if fixed_non_task + task_cols * task_w + gaps * gap_x > avail {
            task_w = max(32.0, (avail - fixed_non_task - gaps * gap_x) / task_cols);
        }
    }

    var col_x: f32[24] = [0.0; 24];
    var col_w: f32[24] = [0.0; 24];
    var cursor = label_w + 8.0;
    var c2: i64 = 0;
    while c2 < col_count {
        let w = match col_kinds[c2] {
            Start => EVENT_SIDE,
            End => EVENT_SIDE,
            Gate => GATE_HIT,
            Task => task_w,
        };
        col_x[c2] = cursor;
        col_w[c2] = w;
        cursor += w + gap_x;
        c2 += 1;
    }

    var pi: i64 = 0;
    while pi < graph.nodes.len {
        let c = graph.nodes[pi].col;
        let k = tasks[graph.nodes[pi].task_idx].kind;
        let cw = col_w[c];
        let nw = match k {
            Start => EVENT_SIDE,
            End => EVENT_SIDE,
            Gate => GATE_HIT,
            Task => task_w,
        };
        let cx_pos = col_x[c] + cw * 0.5;
        graph.nodes[pi].x_center = cx_pos;
        graph.nodes[pi].x_left = cx_pos - nw * 0.5;
        graph.nodes[pi].x_right = cx_pos + nw * 0.5;
        pi += 1;
    }
}

// Convenience combined DAG builder + responsive column layout helper.
fn swim_graph_layout(
    lanes: const SwimLane[:],
    tasks: const SwimTask[:],
    canvas_w: f32,
    label_w: f32,
) -> SwimGraph {
    var graph = build_swim_graph(lanes, tasks);
    layout_swim_columns(graph, tasks, canvas_w, label_w);
    graph
}

// --- Default 6-Lane, 8-Task "Ship the billing fix" Workflow (Exact Rust Parity) ---

fn default_swim_lanes() -> SwimLane[..12] {
    var out: SwimLane[..12] = [];
    out.push(
        lane_new("you", "You")
            .with_name_zh("你")
            .with_kind(SwimLaneKind.Person)
            .with_role("Owner")
            .with_role_zh("负责人")
            .with_tone(SwimLaneTone.Neutral)
            .with_description("Starts the run, reviews release risk at human gates, and signs off production deploys.")
            .with_description_zh("发起任务运行，在人工审批门把控发布风险并确认生产环境上线。"),
    );
    out.push(
        lane_new("planner", "Planner")
            .with_name_zh("规划智能体")
            .with_tone(SwimLaneTone.Blue)
            .with_role("Splits the work")
            .with_role_zh("拆解任务")
            .with_description("Breaks incoming requests into parallel code, test, and changelog workstreams.")
            .with_description_zh("将需求拆解为并行的代码修复、测试验证与更新日志分支。"),
    );
    out.push(
        lane_new("coder", "Coder")
            .with_name_zh("编码智能体")
            .with_tone(SwimLaneTone.Purple)
            .with_role("Writes code")
            .with_role_zh("编写代码")
            .with_description("Patches billing rounding logic, updates unit tests, and opens pull requests.")
            .with_description_zh("修复账单舍入逻辑、补充回归测试并提交拉取请求。"),
    );
    out.push(
        lane_new("writer", "Writer")
            .with_name_zh("文档智能体")
            .with_tone(SwimLaneTone.Cyan)
            .with_role("Docs & changelog")
            .with_role_zh("文档与日志")
            .with_description("Drafts customer-facing changelog entries and migration notes alongside code changes.")
            .with_description_zh("同步撰写面向用户的版本更新说明与接口变更记录。"),
    );
    out.push(
        lane_new("reviewer", "Reviewer")
            .with_name_zh("审查智能体")
            .with_tone(SwimLaneTone.Green)
            .with_role("Reviews PRs")
            .with_role_zh("审查 PR")
            .with_description("Verifies invoice math edge cases, tax totals, and test coverage before human sign-off.")
            .with_description_zh("在人工审批前核验发票精度边界、税额汇总与测试覆盖率。"),
    );
    out.push(
        lane_new("vercel", "Vercel")
            .with_name_zh("Vercel")
            .with_kind(SwimLaneKind.Tool)
            .with_logo("vercel")
            .with_tone(SwimLaneTone.Neutral)
            .with_role("Deploys")
            .with_role_zh("生产部署")
            .with_description("Builds and promotes the approved release artifact to production edge regions.")
            .with_description_zh("在人工放行后构建并将制品发布至生产边缘节点。"),
    );
    out
}

fn default_swim_tasks() -> SwimTask[..24] {
    var out: SwimTask[..24] = [];
    out.push(
        task_new("start", "you", "Ship the billing fix")
            .with_title_zh("发布账单精度修复")
            .with_kind(SwimTaskKind.Start)
            .with_status(SwimTaskStatus.Done)
            .with_after_empty()
            .with_detail("Triggered from #billing-ops after multi-currency cent rounding drifted by $0.01.")
            .with_detail_zh("源于多币种分位舍入偏差 $0.01 的线上修复请求。"),
    );
    out.push(
        task_new("plan", "planner", "Split into tasks")
            .with_title_zh("拆解并行子任务")
            .with_status(SwimTaskStatus.Done)
            .with_duration("14s")
            .with_after_one("start")
            .with_detail("Split into parallel invoice patch and changelog tracks, converging at deploy approval.")
            .with_detail_zh("拆分为账单补丁与更新日志两条并行轨道，并在部署审批门汇合。"),
    );
    out.push(
        task_new("fix", "coder", "Fix invoice rounding")
            .with_title_zh("修复发票分位舍入")
            .with_status(SwimTaskStatus.Done)
            .with_duration("19s")
            .with_after_one("plan")
            .with_detail("Switched line-item tax aggregation to banker's rounding and added 12 currency fixtures.")
            .with_detail_zh("将税额聚合切换为银行家舍入法并新增 12 组多币种回归用例。"),
    );
    out.push(
        task_new("docs", "writer", "Draft the changelog")
            .with_title_zh("撰写更新日志")
            .with_status(SwimTaskStatus.Active)
            .with_duration("9s")
            .with_after_one("plan")
            .with_detail("Summarizing the invoice rounding fix for the October billing release notes.")
            .with_detail_zh("正在整理十月账单版本说明中的舍入修复摘要。"),
    );
    out.push(
        task_new("review", "reviewer", "Review PR #482")
            .with_title_zh("审查 PR #482")
            .with_status(SwimTaskStatus.Done)
            .with_duration("11s")
            .with_after_one("fix")
            .with_detail("All 148 billing checks green; zero regressions across USD, EUR, and JPY invoices.")
            .with_detail_zh("全部 148 项账单测试通过，USD、EUR 与 JPY 发票零回归。"),
    );
    out.push(
        task_new("approve", "you", "Approve deploy")
            .with_title_zh("批准上线")
            .with_kind(SwimTaskKind.Gate)
            .with_status(SwimTaskStatus.Waiting)
            .with_after_one("review")
            .with_detail("PR #482 passed automated review. Approve to promote build #914 to Vercel production.")
            .with_detail_zh("PR #482 已通过自动审查。批准后将构建 #914 发布至 Vercel 生产环境。"),
    );
    let deploy_preds: (const u8[:])[2] = ["approve", "docs"];
    out.push(
        task_new("deploy", "vercel", "Deploy to production")
            .with_title_zh("部署至生产环境")
            .with_status(SwimTaskStatus.Queued)
            .with_after(deploy_preds)
            .with_detail("Promotes build #914 across global regions and verifies health checks.")
            .with_detail_zh("在审批通过与日志就绪后将构建 #914 推送至生产集群。"),
    );
    out.push(
        task_new("end", "you", "Shipped")
            .with_title_zh("已上线")
            .with_kind(SwimTaskKind.End)
            .with_status(SwimTaskStatus.Queued)
            .with_after_one("deploy")
            .with_detail("Billing hotfix is live in production and release notes are published.")
            .with_detail_zh("账单热修复已在生产环境生效并同步发布版本说明。"),
    );
    out
}

// --- Component State, Constructors, Fluent Builders & Generic State Machine ---

struct HandoffSwimlanes {
    id_buf: u8[..48] = [],
    title: u8[..96] = [],
    has_custom_title: bool = false,
    lanes_list: SwimLane[..12] = [],
    tasks_list: SwimTask[..24] = [],
    initial_lanes: SwimLane[..12] = [],
    initial_tasks: SwimTask[..24] = [],
    selected_target: SwimSelection = SwimSelection.None,
    last_selected: SwimSelection = SwimSelection.None,
    has_last_selected: bool = false,
    hovered_node: u8[..32] = [],
    has_hovered_node: bool = false,
    hovered_lane: u8[..32] = [],
    has_hovered_lane: bool = false,
    focused_kind: i64 = 0, // 0 = none, 1 = task, 2 = lane
    focused_id: u8[..32] = [],
    allow_actions: bool = true,
    loading: bool = false,
    empty: bool = false,
    started_at: f64 = 0.0,
    has_started: bool = false,
    measured_w: f32 = 0.0,
    has_toast: bool = false,
    toast_msg: u8[..128] = [],
    toast_timer: kui::ProToastTimer = kui::ProToastTimer {},
    announcement: u8[..128] = [],
    event_log: HandoffSwimlanesEvent[..32] = [],
}

fn push_event(sw: HandoffSwimlanes&, evt: HandoffSwimlanesEvent) {
    if sw.event_log.len >= MAX_EVENTS {
        var idx: i64 = 1;
        while idx < sw.event_log.len {
            sw.event_log[idx - 1] = sw.event_log[idx];
            idx += 1;
        }
        sw.event_log.pop();
    }
    sw.event_log.push(evt);
}

fn set_toast(sw: HandoffSwimlanes&, msg: const u8[:]) {
    sw.announcement = buf128(msg);
    sw.toast_msg = buf128(msg);
    sw.has_toast = msg.len > 0;
    sw.toast_timer = kui::ProToastTimer {
        started: kui_ui::now_secs(),
        paused: 0.0,
        hover_start: -1.0,
    };
}

fn new(id_str: const u8[:] = "handoff-swimlanes") -> HandoffSwimlanes {
    let lanes = default_swim_lanes();
    let tasks = default_swim_tasks();
    HandoffSwimlanes {
        id_buf: buf48(if id_str.len > 0 { id_str } else { "handoff-swimlanes" }),
        title: [],
        has_custom_title: false,
        lanes_list: lanes,
        tasks_list: tasks,
        initial_lanes: lanes,
        initial_tasks: tasks,
        selected_target: SwimSelection.None,
        last_selected: SwimSelection.None,
        has_last_selected: false,
        hovered_node: [],
        has_hovered_node: false,
        hovered_lane: [],
        has_hovered_lane: false,
        focused_kind: 0,
        focused_id: [],
        allow_actions: true,
        loading: false,
        empty: false,
        started_at: kui_ui::now_secs(),
        has_started: true,
        measured_w: 0.0,
        has_toast: false,
        toast_msg: [],
        toast_timer: kui::ProToastTimer {},
        announcement: [],
        event_log: [],
    }
}

fn with_title(sw: HandoffSwimlanes, title: const u8[:]) -> HandoffSwimlanes {
    var out = sw;
    out.title = buf96(title);
    out.has_custom_title = out.title.len > 0;
    out
}

fn with_lanes(sw: HandoffSwimlanes, lanes: const SwimLane[:]) -> HandoffSwimlanes {
    var out = sw;
    out.lanes_list = [];
    out.initial_lanes = [];
    var idx: i64 = 0;
    while idx < lanes.len && out.lanes_list.len < MAX_LANES {
        out.lanes_list.push(lanes[idx]);
        out.initial_lanes.push(lanes[idx]);
        idx += 1;
    }
    out
}

fn with_tasks(sw: HandoffSwimlanes, tasks: const SwimTask[:]) -> HandoffSwimlanes {
    var out = sw;
    out.tasks_list = [];
    out.initial_tasks = [];
    var idx: i64 = 0;
    while idx < tasks.len && out.tasks_list.len < MAX_TASKS {
        out.tasks_list.push(tasks[idx]);
        out.initial_tasks.push(tasks[idx]);
        idx += 1;
    }
    out
}

fn with_selected(sw: HandoffSwimlanes, selected: SwimSelection) -> HandoffSwimlanes {
    var out = sw;
    out.selected_target = selected;
    if selection_is_some(selected) {
        out.last_selected = selected;
        out.has_last_selected = true;
    }
    out
}

fn with_approvals_enabled(sw: HandoffSwimlanes, enabled: bool) -> HandoffSwimlanes {
    var out = sw;
    out.allow_actions = enabled;
    out
}

fn with_loading(sw: HandoffSwimlanes, loading: bool) -> HandoffSwimlanes {
    var out = sw;
    out.loading = loading;
    out
}

fn with_empty(sw: HandoffSwimlanes, empty: bool) -> HandoffSwimlanes {
    var out = sw;
    out.empty = empty;
    out
}

// Getters

fn id(sw: const HandoffSwimlanes&) -> const u8[:] {
    if sw.id_buf.len > 0 { return sw.id_buf; }
    "handoff-swimlanes"
}

fn lanes(sw: const HandoffSwimlanes&) -> const SwimLane[:] {
    sw.lanes_list
}

fn tasks(sw: const HandoffSwimlanes&) -> const SwimTask[:] {
    sw.tasks_list
}

fn selected(sw: const HandoffSwimlanes&) -> SwimSelection {
    sw.selected_target
}

fn events(sw: const HandoffSwimlanes&) -> const HandoffSwimlanesEvent[:] {
    sw.event_log
}

fn drain_events(sw: HandoffSwimlanes&) -> HandoffSwimlanesEvent[..32] {
    let out = sw.event_log;
    sw.event_log = [];
    out
}

fn resolved_title(sw: const HandoffSwimlanes&, zh: bool) -> const u8[:] {
    if sw.has_custom_title && sw.title.len > 0 {
        return sw.title;
    }
    tr_zh(zh, "Ship the billing fix", "发布账单精度修复")
}

fn overall_run_status_for(tasks: const SwimTask[:], graph: const SwimGraph&) -> SwimTaskStatus {
    var has_waiting = false;
    var has_active = false;
    var has_queued = false;
    var count: i64 = 0;
    var idx: i64 = 0;
    while idx < graph.nodes.len {
        let t_idx = graph.nodes[idx].task_idx;
        let tk .= tasks[t_idx];
        idx += 1;
        if tk.kind == SwimTaskKind.Start || tk.kind == SwimTaskKind.End {
            continue;
        }
        count += 1;
        match tk.status {
            Failed => { return SwimTaskStatus.Failed; },
            Waiting => { has_waiting = true; },
            Active => { has_active = true; },
            Queued => { has_queued = true; },
            _ => {},
        }
    }
    if count == 0 {
        SwimTaskStatus.Queued
    } else if has_waiting {
        SwimTaskStatus.Waiting
    } else if has_active {
        SwimTaskStatus.Active
    } else if has_queued {
        SwimTaskStatus.Queued
    } else {
        SwimTaskStatus.Done
    }
}

fn step_counts_for(tasks: const SwimTask[:], graph: const SwimGraph&) -> i64, i64 {
    var done: i64 = 0;
    var total: i64 = 0;
    var idx: i64 = 0;
    while idx < graph.nodes.len {
        let t_idx = graph.nodes[idx].task_idx;
        let tk .= tasks[t_idx];
        idx += 1;
        if tk.kind == SwimTaskKind.Start || tk.kind == SwimTaskKind.End {
            continue;
        }
        total += 1;
        if tk.status == SwimTaskStatus.Done {
            done += 1;
        }
    }
    return done, total;
}

fn overall_status(sw: const HandoffSwimlanes&) -> SwimTaskStatus {
    let graph = build_swim_graph(sw.lanes_list, sw.tasks_list);
    overall_run_status_for(sw.tasks_list, graph)
}

fn step_counts(sw: const HandoffSwimlanes&) -> i64, i64 {
    let graph = build_swim_graph(sw.lanes_list, sw.tasks_list);
    step_counts_for(sw.tasks_list, graph)
}

// Generic DAG state promotion & mutation methods (1:1 Rust parity; NO hardcoded 4-phase machine!)

fn toggle_selection(sw: HandoffSwimlanes&, target: SwimSelection) {
    if selection_eq(sw.selected_target, target) {
        sw.selected_target = SwimSelection.None;
    } else {
        sw.selected_target = target;
        if selection_is_some(target) {
            sw.last_selected = target;
            sw.has_last_selected = true;
        }
    }
    push_event(sw, HandoffSwimlanesEvent.Select { selection: sw.selected_target });
}

fn select(sw: HandoffSwimlanes&, target: SwimSelection) {
    sw.selected_target = target;
    if selection_is_some(target) {
        sw.last_selected = target;
        sw.has_last_selected = true;
    }
    push_event(sw, HandoffSwimlanesEvent.Select { selection: sw.selected_target });
}

fn close_card(sw: HandoffSwimlanes&) {
    if selection_is_some(sw.selected_target) {
        sw.selected_target = SwimSelection.None;
        push_event(sw, HandoffSwimlanesEvent.Select { selection: SwimSelection.None });
    }
}

fn promote_downstream(sw: HandoffSwimlanes&) {
    let graph = build_swim_graph(sw.lanes_list, sw.tasks_list);
    var changed = true;
    var passes: i64 = 0;
    while changed && passes < MAX_TASKS + 2 {
        changed = false;
        passes += 1;
        var ni: i64 = 0;
        while ni < graph.nodes.len {
            let t_idx = graph.nodes[ni].task_idx;
            if sw.tasks_list[t_idx].status == SwimTaskStatus.Queued && graph.nodes[ni].preds.len > 0 {
                var all_done = true;
                var pi: i64 = 0;
                while pi < graph.nodes[ni].preds.len {
                    let pred_node = graph.nodes[ni].preds[pi];
                    let pred_t = graph.nodes[pred_node].task_idx;
                    if sw.tasks_list[pred_t].status != SwimTaskStatus.Done {
                        all_done = false;
                        break;
                    }
                    pi += 1;
                }
                if all_done {
                    let kind = sw.tasks_list[t_idx].kind;
                    match kind {
                        Gate => { sw.tasks_list[t_idx].status = SwimTaskStatus.Waiting; },
                        End => {
                            sw.tasks_list[t_idx].status = SwimTaskStatus.Done;
                            changed = true;
                        },
                        Start => {
                            sw.tasks_list[t_idx].status = SwimTaskStatus.Done;
                            changed = true;
                        },
                        Task => { sw.tasks_list[t_idx].status = SwimTaskStatus.Active; },
                    }
                }
            }
            ni += 1;
        }
    }
}

fn approve_gate(sw: HandoffSwimlanes&, task_id: const u8[:], zh: bool = false) -> bool {
    var found = false;
    var idx: i64 = 0;
    while idx < sw.tasks_list.len {
        if bytes_eq(sw.tasks_list[idx].id, task_id) {
            sw.tasks_list[idx].status = SwimTaskStatus.Done;
            if !sw.tasks_list[idx].has_duration || sw.tasks_list[idx].duration.len == 0 {
                sw.tasks_list[idx].duration = buf16("2s");
                sw.tasks_list[idx].has_duration = true;
            }
            found = true;
        } else if sw.tasks_list[idx].status == SwimTaskStatus.Active && bytes_eq(sw.tasks_list[idx].id, "docs") {
            // Allow parallel changelog draft in default workflow to finish cleanly when deploy gate is approved.
            sw.tasks_list[idx].status = SwimTaskStatus.Done;
            sw.tasks_list[idx].duration = buf16("12s");
            sw.tasks_list[idx].has_duration = true;
        }
        idx += 1;
    }
    if !found {
        return false;
    }
    promote_downstream(sw);
    sw.selected_target = SwimSelection.None;
    set_toast(sw, tr_zh(zh, "Approved handoff gate", "已批准交接关卡"));
    push_event(sw, HandoffSwimlanesEvent.Approve { task_id: buf32(task_id) });
    push_event(sw, HandoffSwimlanesEvent.Select { selection: SwimSelection.None });
    true
}

fn reject_gate(sw: HandoffSwimlanes&, task_id: const u8[:], zh: bool = false) -> bool {
    let graph = build_swim_graph(sw.lanes_list, sw.tasks_list);
    let start_node = graph_find_by_id(graph, sw.tasks_list, task_id);
    if start_node < 0 {
        return false;
    }
    sw.tasks_list[graph.nodes[start_node].task_idx].status = SwimTaskStatus.Failed;

    var stack: i64[..24] = [];
    var visited: bool[24] = [false; 24];
    var si: i64 = 0;
    while si < graph.nodes[start_node].succs.len {
        stack.push(graph.nodes[start_node].succs[si]);
        si += 1;
    }
    while stack.len > 0 {
        let u = stack[stack.len - 1];
        stack.pop();
        if u < 0 || u >= graph.nodes.len || visited[u] {
            continue;
        }
        visited[u] = true;
        let t_idx = graph.nodes[u].task_idx;
        if sw.tasks_list[t_idx].status == SwimTaskStatus.Queued {
            sw.tasks_list[t_idx].status = SwimTaskStatus.Skipped;
        }
        var nx_i: i64 = 0;
        while nx_i < graph.nodes[u].succs.len {
            let nx = graph.nodes[u].succs[nx_i];
            if stack.len < MAX_TASKS { stack.push(nx); }
            nx_i += 1;
        }
    }

    sw.selected_target = SwimSelection.None;
    set_toast(sw, tr_zh(zh, "Gate rejected — downstream skipped", "已拒绝关卡并跳过后续步骤"));
    push_event(sw, HandoffSwimlanesEvent.Reject { task_id: buf32(task_id) });
    push_event(sw, HandoffSwimlanesEvent.Select { selection: SwimSelection.None });
    true
}

// Complete an Active step (promoting downstream) or retry a Failed step (un-skipping downstream).
fn advance_phase(sw: HandoffSwimlanes&, task_id: const u8[:], zh: bool = false) -> bool {
    var target_idx: i64 = -1;
    var idx: i64 = 0;
    while idx < sw.tasks_list.len {
        if bytes_eq(sw.tasks_list[idx].id, task_id) {
            target_idx = idx;
            break;
        }
        idx += 1;
    }
    if target_idx < 0 {
        return false;
    }

    let was_failed = sw.tasks_list[target_idx].status == SwimTaskStatus.Failed;
    if was_failed {
        sw.tasks_list[target_idx].status = if sw.tasks_list[target_idx].kind == SwimTaskKind.Gate {
            SwimTaskStatus.Waiting
        } else {
            SwimTaskStatus.Active
        };
        var si: i64 = 0;
        while si < sw.tasks_list.len {
            if si != target_idx && sw.tasks_list[si].status == SwimTaskStatus.Skipped {
                sw.tasks_list[si].status = SwimTaskStatus.Queued;
            }
            si += 1;
        }
    } else {
        sw.tasks_list[target_idx].status = SwimTaskStatus.Done;
        if !sw.tasks_list[target_idx].has_duration || sw.tasks_list[target_idx].duration.len == 0 {
            sw.tasks_list[target_idx].duration = buf16("15s");
            sw.tasks_list[target_idx].has_duration = true;
        }
        promote_downstream(sw);
    }

    sw.selected_target = SwimSelection.None;
    let msg = if was_failed {
        tr_zh(zh, "Step restarted", "已重新启动步骤")
    } else {
        tr_zh(zh, "Step completed — handed off", "步骤已完成并移交下一步")
    };
    set_toast(sw, msg);
    push_event(sw, HandoffSwimlanesEvent.Advance { task_id: buf32(task_id) });
    push_event(sw, HandoffSwimlanesEvent.Select { selection: SwimSelection.None });
    true
}

// Convenience overload: advance the first Active or Failed task (or Waiting gate if none).
fn advance_phase(sw: HandoffSwimlanes&) -> bool {
    var idx: i64 = 0;
    while idx < sw.tasks_list.len {
        if sw.tasks_list[idx].status == SwimTaskStatus.Active || sw.tasks_list[idx].status == SwimTaskStatus.Failed {
            let tid = sw.tasks_list[idx].id;
            return advance_phase(sw, tid, false);
        }
        idx += 1;
    }
    var wi: i64 = 0;
    while wi < sw.tasks_list.len {
        if sw.tasks_list[wi].status == SwimTaskStatus.Waiting {
            let tid = sw.tasks_list[wi].id;
            return approve_gate(sw, tid, false);
        }
        wi += 1;
    }
    false
}

fn replay(sw: HandoffSwimlanes&, zh: bool = false) {
    sw.lanes_list = sw.initial_lanes;
    sw.tasks_list = sw.initial_tasks;
    sw.selected_target = SwimSelection.None;
    sw.has_last_selected = false;
    set_toast(sw, tr_zh(zh, "Reset swimlane run", "已重置泳道流程"));
}

// --- Lane Marks (Person / Agent with lane color & twinkle / Tool with pro_app_artwork & pro_app_tile) ---

fn swim_agent_seed(lane: const SwimLane&) -> const u8[:] {
    var combined: u8[..128] = [];
    if lane.has_logo && lane.logo.len > 0 {
        combined.append(lane.logo[0..utf8_clip(lane.logo, 32)]);
        combined.push(' ');
    }
    combined.append(lane.id[0..utf8_clip(lane.id, 32)]);
    combined.push(' ');
    combined.append(lane.name[0..utf8_clip(lane.name, 48)]);

    if kui::contains_ci(combined, "claude")
        || kui::contains_ci(combined, "opus")
        || kui::contains_ci(combined, "sonnet")
        || kui::contains_ci(combined, "haiku")
        || kui::contains_ci(combined, "plan")
        || kui::contains_ci(combined, "write")
        || kui::contains_ci(combined, "lead")
    {
        return "claude";
    }
    if kui::contains_ci(combined, "gemini")
        || kui::contains_ci(combined, "review")
        || kui::contains_ci(combined, "audit")
    {
        return "gemini";
    }
    if kui::contains_ci(combined, "deepseek") { return "deepseek"; }
    if kui::contains_ci(combined, "mistral") { return "mistral"; }
    if kui::contains_ci(combined, "qwen") { return "qwen"; }
    if kui::contains_ci(combined, "llama") { return "llama"; }
    if kui::contains_ci(combined, "grok") { return "grok"; }
    "gpt"
}

fn render_lane_mark(
    ui: kui_ui::Ui&,
    lane: const SwimLane&,
    side: f32,
    busy: bool,
    p: kui::ProPalette,
    zh: bool,
) -> kui_ui::El {
    let color = lane_color(lane, p);
    let box_side = max(16.0, side);
    let disp_name = pick_loc(zh, lane.name, lane.name_zh);
    match lane.kind {
        Person => kui::pro_person_avatar(ui, disp_name, box_side, false, kui::ProPresence.Hidden),
        Agent => kui::agent_avatar(ui, swim_agent_seed(lane), box_side, color, busy),
        Tool => {
            let key: const u8[:] = if lane.has_logo && lane.logo.len > 0 { lane.logo } else { lane.name };
            let icon_sz = max(10.0, round(box_side * 0.58));
            let rad = clamp_f32(box_side * 0.28, 5.0, 7.0);
            if eq_ci(key, "vercel") {
                return kui_ui::div(ui)
                    .size(box_side)
                    .flex_none()
                    .rounded(rad)
                    .bg(p.logo_tile)
                    .border_1()
                    .border_color(p.line)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(kui::pro_svg(ui, VERCEL_MARK_SVG, icon_sz, 24.0, p.ink));
            }
            let art = kui::pro_app_artwork(key);
            if art.len > 0 {
                return kui_ui::div(ui)
                    .size(box_side)
                    .flex_none()
                    .rounded(rad)
                    .bg(p.logo_tile)
                    .border_1()
                    .border_color(p.line)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(kui_ui::svg_el(ui, art, icon_sz, 24.0, p.ink));
            }
            kui::pro_app_tile(ui, key, box_side)
        },
    }
}

// --- Vector Painting: Horizontal-First Rounded S-Bend Pulse, Dashed 4/4.5, Arrowhead, Bezier Diamond ---

// Exact horizontal-first `pro_connector_pulse` (`vertical_first = false`, `r = 6`) with trail glow.
fn swim_connector_pulse(
    dl: kui_ui::DrawList&,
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
    var path = kui_ui::PathBuilder { .. };
    let xm = (x0 + x1) * 0.5;
    let dy = y1 - y0;
    let dx1 = xm - x0;
    let dx2 = x1 - xm;
    let rad = max(0.0, min(radius, min(abs(dy) * 0.5, min(abs(dx1), abs(dx2)))));

    if rad < 1.0 || abs(dy) < 1.0 {
        let steps: i64 = 40;
        var si: i64 = 0;
        while si <= steps {
            let frac = (si as f32) / steps;
            let px_v = x0 + (x1 - x0) * frac;
            let py_v = y0 + dy * frac;
            if si == 0 {
                path.move_to(kui_ui::point(px_v, py_v));
            } else {
                path.line_to(kui_ui::point(px_v, py_v));
            }
            si += 1;
        }
    } else {
        let sy: f32 = if dy >= 0.0 { 1.0 } else { -1.0 };
        let sx1: f32 = if dx1 >= 0.0 { 1.0 } else { -1.0 };
        let sx2: f32 = if dx2 >= 0.0 { 1.0 } else { -1.0 };

        let bx = xm - sx1 * rad;
        let by = y0;
        let c1x = xm;
        let c1y = y0;
        let dx_p = xm;
        let dy_p = y0 + sy * rad;
        let ex_p = xm;
        let ey_p = y1 - sy * rad;
        let c2x = xm;
        let c2y = y1;
        let fx = xm + sx2 * rad;
        let fy = y1;

        path.move_to(kui_ui::point(x0, y0));
        path.line_to(kui_ui::point(bx, by));

        var k1: i64 = 1;
        while k1 <= 8 {
            let u = (k1 as f32) / 8.0;
            let inv = 1.0 - u;
            let qx = inv * inv * bx + 2.0 * inv * u * c1x + u * u * dx_p;
            let qy = inv * inv * by + 2.0 * inv * u * c1y + u * u * dy_p;
            path.line_to(kui_ui::point(qx, qy));
            k1 += 1;
        }

        var k2: i64 = 1;
        while k2 <= 10 {
            let u = (k2 as f32) / 10.0;
            path.line_to(kui_ui::point(xm, dy_p + (ey_p - dy_p) * u));
            k2 += 1;
        }

        var k3: i64 = 1;
        while k3 <= 8 {
            let u = (k3 as f32) / 8.0;
            let inv = 1.0 - u;
            let qx = inv * inv * ex_p + 2.0 * inv * u * c2x + u * u * fx;
            let qy = inv * inv * ey_p + 2.0 * inv * u * c2y + u * u * fy;
            path.line_to(kui_ui::point(qx, qy));
            k3 += 1;
        }

        path.line_to(kui_ui::point(x1, y1));
    }

    if path.pts.len < 2 { return; }
    path.stroke_into(dl, stroke_w, base_color, false);

    if has_pulse {
        let prog = kui_ui::clamp01(progress);
        let seg_count = path.pts.len - 1;
        let total = seg_count as f32;
        let head = prog * total;
        let span = max(3.0, total * 0.24);
        var seg = kui_ui::PathBuilder { .. };
        var idx: i64 = 0;
        while idx < seg_count {
            let mid = (idx as f32) + 0.5;
            let dist = abs(mid - head);
            if dist <= span {
                let falloff = kui_ui::clamp01(1.0 - dist / span);
                let glow_a = falloff * falloff;
                seg.reset();
                seg.move_to(path.pts[idx]);
                seg.line_to(path.pts[idx + 1]);
                seg.stroke_into(dl, stroke_w + 0.65 * glow_a, pulse_color.opacity(pulse_color.a * glow_a), false);
            }
            idx += 1;
        }
    }
}

// Exact Rust `paint_dashed_connector`: rounded `r = 6` S-bend with `4.0px` dash / `4.5px` gap.
fn paint_dashed_connector(
    dl: kui_ui::DrawList&,
    x0: f32,
    y0: f32,
    x1: f32,
    y1: f32,
    radius: f32,
    color: kgpui::Hsla,
    stroke_w: f32,
) {
    let xm = (x0 + x1) * 0.5;
    let dy = y1 - y0;
    let dx1 = xm - x0;
    let dx2 = x1 - xm;
    let rad = max(0.0, min(radius, min(abs(dy) * 0.5, min(abs(dx1), abs(dx2)))));

    var pts_x: f32[..32] = [];
    var pts_y: f32[..32] = [];

    if rad < 1.0 || abs(dy) < 1.0 {
        var idx: i64 = 0;
        while idx <= 24 {
            let t = (idx as f32) / 24.0;
            pts_x.push(x0 + (x1 - x0) * t);
            pts_y.push(y0 + dy * t);
            idx += 1;
        }
    } else {
        let sy: f32 = if dy >= 0.0 { 1.0 } else { -1.0 };
        let sx1: f32 = if dx1 >= 0.0 { 1.0 } else { -1.0 };
        let sx2: f32 = if dx2 >= 0.0 { 1.0 } else { -1.0 };

        let bx = xm - sx1 * rad;
        let by = y0;
        let c1x = xm;
        let c1y = y0;
        let dx_p = xm;
        let dy_p = y0 + sy * rad;
        let ex_p = xm;
        let ey_p = y1 - sy * rad;
        let c2x = xm;
        let c2y = y1;
        let fx = xm + sx2 * rad;
        let fy = y1;

        pts_x.push(x0); pts_y.push(y0);
        pts_x.push(bx); pts_y.push(by);
        var k1: i64 = 1;
        while k1 <= 6 {
            let u = (k1 as f32) / 6.0;
            let inv = 1.0 - u;
            pts_x.push(inv * inv * bx + 2.0 * inv * u * c1x + u * u * dx_p);
            pts_y.push(inv * inv * by + 2.0 * inv * u * c1y + u * u * dy_p);
            k1 += 1;
        }
        pts_x.push(ex_p); pts_y.push(ey_p);
        var k2: i64 = 1;
        while k2 <= 6 {
            let u = (k2 as f32) / 6.0;
            let inv = 1.0 - u;
            pts_x.push(inv * inv * ex_p + 2.0 * inv * u * c2x + u * u * fx);
            pts_y.push(inv * inv * ey_p + 2.0 * inv * u * c2y + u * u * fy);
            k2 += 1;
        }
        pts_x.push(x1); pts_y.push(y1);
    }

    let dash_len: f32 = 4.0;
    let gap_len: f32 = 4.5;
    let cycle: f32 = dash_len + gap_len;
    var dist_acc: f32 = 0.0;
    var seg_pb = kui_ui::PathBuilder { .. };
    var idx: i64 = 0;
    while idx + 1 < pts_x.len {
        let ax = pts_x[idx];
        let ay = pts_y[idx];
        let bx = pts_x[idx + 1];
        let by = pts_y[idx + 1];
        let sdx = bx - ax;
        let sdy = by - ay;
        let seg_len = sqrt((sdx * sdx + sdy * sdy) as f64) as f32;
        if seg_len >= 0.25 {
            var s_pos: f32 = 0.0;
            while s_pos < seg_len {
                let raw_ph = (dist_acc + s_pos) / cycle;
                let phase = (raw_ph - (floor(raw_ph as f64) as f32)) * cycle;
                if phase < dash_len {
                    let take = min(dash_len - phase, seg_len - s_pos);
                    let t0 = s_pos / seg_len;
                    let t1 = (s_pos + take) / seg_len;
                    seg_pb.reset();
                    seg_pb.move_to(kui_ui::point(ax + sdx * t0, ay + sdy * t0));
                    seg_pb.line_to(kui_ui::point(ax + sdx * t1, ay + sdy * t1));
                    seg_pb.stroke_into(dl, stroke_w, color, false);
                    s_pos += max(0.25, take);
                } else {
                    s_pos += max(0.5, min(cycle - phase, seg_len - s_pos));
                }
            }
            dist_acc += seg_len;
        }
        idx += 1;
    }
}

fn paint_arrowhead(dl: kui_ui::DrawList&, tip_x: f32, tip_y: f32, color: kgpui::Hsla) {
    var head = kui_ui::PathBuilder { .. };
    head.move_to(kui_ui::point(tip_x - 6.5, tip_y - 3.8));
    head.line_to(kui_ui::point(tip_x, tip_y));
    head.line_to(kui_ui::point(tip_x - 6.5, tip_y + 3.8));
    head.close();
    head.fill_into(dl, color);
}

// Exact Rust `paint_diamond`: rounded (`r = min(2.6, half_diag * 0.28)`) quadratic-bezier diamond.
fn paint_diamond(
    dl: kui_ui::DrawList&,
    cx: f32,
    cy: f32,
    half_diag: f32,
    fill_c: kgpui::Hsla,
    stroke_c: kgpui::Hsla,
    stroke_w: f32,
) {
    let rad = min(2.6, half_diag * 0.28);
    let corner_x: f32[4] = [cx, cx + half_diag, cx, cx - half_diag];
    let corner_y: f32[4] = [cy - half_diag, cy, cy + half_diag, cy];

    var pts_x: f32[..32] = [];
    var pts_y: f32[..32] = [];
    var ci: i64 = 0;
    while ci < 4 {
        let prev_i = (ci + 3) % 4;
        let next_i = (ci + 1) % 4;
        let cur_x = corner_x[ci];
        let cur_y = corner_y[ci];
        let dx_in = cur_x - corner_x[prev_i];
        let dy_in = cur_y - corner_y[prev_i];
        let dx_out = corner_x[next_i] - cur_x;
        let dy_out = corner_y[next_i] - cur_y;
        let d_in = max(1.0, sqrt((dx_in * dx_in + dy_in * dy_in) as f64) as f32);
        let d_out = max(1.0, sqrt((dx_out * dx_out + dy_out * dy_out) as f64) as f32);

        let pin_x = cur_x - dx_in / d_in * rad;
        let pin_y = cur_y - dy_in / d_in * rad;
        let pout_x = cur_x + dx_out / d_out * rad;
        let pout_y = cur_y + dy_out / d_out * rad;

        pts_x.push(pin_x);
        pts_y.push(pin_y);
        var k: i64 = 1;
        while k <= 5 {
            let u = (k as f32) / 5.0;
            let inv = 1.0 - u;
            pts_x.push(inv * inv * pin_x + 2.0 * inv * u * cur_x + u * u * pout_x);
            pts_y.push(inv * inv * pin_y + 2.0 * inv * u * cur_y + u * u * pout_y);
            k += 1;
        }
        ci += 1;
    }

    if pts_x.len < 3 { return; }

    var pb = kui_ui::PathBuilder { .. };
    if fill_c.a > 0.001 {
        pb.reset();
        var fi: i64 = 0;
        while fi < pts_x.len {
            if fi == 0 {
                pb.move_to(kui_ui::point(pts_x[fi], pts_y[fi]));
            } else {
                pb.line_to(kui_ui::point(pts_x[fi], pts_y[fi]));
            }
            fi += 1;
        }
        pb.close();
        pb.fill_into(dl, fill_c);
    }

    if stroke_w > 0.01 && stroke_c.a > 0.001 {
        pb.reset();
        var si: i64 = 0;
        while si < pts_x.len {
            if si == 0 {
                pb.move_to(kui_ui::point(pts_x[si], pts_y[si]));
            } else {
                pb.line_to(kui_ui::point(pts_x[si], pts_y[si]));
            }
            si += 1;
        }
        pb.close();
        pb.stroke_into(dl, stroke_w, stroke_c, true);
    }
}

// --- Edge Painting Layer Helper ---

struct EdgeDraw {
    x0: f32 = 0.0,
    y0: f32 = 0.0,
    x1: f32 = 0.0,
    y1: f32 = 0.0,
    state: EdgeVisualState = EdgeVisualState.Next,
    color: kgpui::Hsla = kgpui::transparent_black(),
    draw_dot: bool = false,
    vis: f32 = 1.0,
    spt: f32 = 0.0,
}

fn collect_edge_draws(
    ui: kui_ui::Ui&,
    base: u64,
    graph: const SwimGraph&,
    lanes: const SwimLane[:],
    tasks: const SwimTask[:],
    has_spotlight: bool,
    lit_nodes: const bool[:],
    p: kui::ProPalette,
    out_edges: EdgeDraw[..96]&,
) {
    var dst_idx: i64 = 0;
    while dst_idx < graph.nodes.len {
        let dst = graph.nodes[dst_idx];
        let dst_task .= tasks[dst.task_idx];
        let dst_lane .= lanes[dst.lane_idx];
        let dst_color = if dst_task.status == SwimTaskStatus.Waiting {
            p.amber
        } else {
            lane_color(dst_lane, p)
        };

        var pi: i64 = 0;
        while pi < dst.preds.len && out_edges.len < 96 {
            let src_idx = dst.preds[pi];
            let src = graph.nodes[src_idx];
            let src_task .= tasks[src.task_idx];
            let state = if src_task.status == SwimTaskStatus.Done
                && (dst_task.status == SwimTaskStatus.Active || dst_task.status == SwimTaskStatus.Waiting)
            {
                EdgeVisualState.Live
            } else if src_task.status == SwimTaskStatus.Done && dst_task.status == SwimTaskStatus.Done {
                EdgeVisualState.Done
            } else {
                EdgeVisualState.Next
            };
            let on_chain = has_spotlight && lit_nodes[src_idx] && lit_nodes[dst_idx];
            let target_vis: f32 = if has_spotlight {
                if on_chain { 1.0 } else { 0.22 }
            } else {
                1.0
            };
            let target_spt: f32 = if on_chain { 1.0 } else { 0.0 };
            let vis = kui::pro_spring_f32(ui, edge_vis_eid(base, src_task.id, dst_task.id), target_vis, 0.22);
            let spt = kui::pro_spring_f32(ui, edge_spt_eid(base, src_task.id, dst_task.id), target_spt, 0.20);
            out_edges.push(EdgeDraw {
                x0: src.x_right,
                y0: src.y_center,
                x1: dst.x_left,
                y1: dst.y_center,
                state: state,
                color: dst_color,
                draw_dot: src_task.kind == SwimTaskKind.Task,
                vis: vis,
                spt: spt,
            });
            pi += 1;
        }
        dst_idx += 1;
    }
}

fn build_edge_canvas(
    ui: kui_ui::Ui&,
    edges: const EdgeDraw[:],
    canvas_w: f32,
    total_h: f32,
    pulse_phase: f32,
    rm: bool,
    box_surface: kgpui::Hsla,
    edge_done: kgpui::Hsla,
    edge_next: kgpui::Hsla,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var dot_pb = kui_ui::PathBuilder { .. };
    var idx: i64 = 0;
    while idx < edges.len {
        let ed = edges[idx];
        let p1_line_x = max(ed.x0 + 2.0, ed.x1 - 4.0);
        let sw = 1.5 + 0.35 * ed.spt;
        match ed.state {
            Live => {
                let line_c = ed.color.opacity(0.65 * ed.vis);
                swim_connector_pulse(
                    dl, ed.x0, ed.y0, p1_line_x, ed.y1, 6.0,
                    line_c, ed.color.opacity(ed.vis), !rm, pulse_phase, sw,
                );
                paint_arrowhead(dl, ed.x1, ed.y1, line_c);
            },
            Done => {
                let done_c = kui::pro_mix_color(edge_done, ed.color, 0.55 * ed.spt)
                    .opacity(min(0.92, edge_done.a + 0.35 * ed.spt) * ed.vis);
                swim_connector_pulse(
                    dl, ed.x0, ed.y0, p1_line_x, ed.y1, 6.0,
                    done_c, ed.color.opacity(ed.vis), ed.spt > 0.5 && !rm, pulse_phase, sw,
                );
                paint_arrowhead(dl, ed.x1, ed.y1, done_c);
            },
            Next => {
                let next_c = edge_next.opacity(edge_next.a * ed.vis + 0.18 * ed.spt);
                paint_dashed_connector(dl, ed.x0, ed.y0, p1_line_x, ed.y1, 6.0, next_c, sw);
                paint_arrowhead(dl, ed.x1, ed.y1, next_c);
            },
        }

        if ed.draw_dot {
            let stroke_c = match ed.state {
                Live => ed.color.opacity(0.75 * ed.vis),
                Done => edge_done.opacity(edge_done.a * ed.vis),
                Next => edge_next.opacity(edge_next.a * ed.vis),
            };
            dot_pb.reset();
            dot_pb.add_circle(ed.x0, ed.y0, 3.25, 12);
            dot_pb.fill_into(dl, box_surface);
            dot_pb.reset();
            dot_pb.add_circle(ed.x0, ed.y0, 3.25, 12);
            dot_pb.stroke_into(dl, 1.5, stroke_c, true);
        }
        idx += 1;
    }

    kui_ui::div(ui)
        .absolute()
        .inset_0()
        .child(kui_ui::canvas_el(ui, canvas_w, total_h, dl.vertices))
}

// --- Shared Small UI Helpers (Status Chip, Compact Action Button, Tactile Wrapper) ---

fn render_status_chip(
    ui: kui_ui::Ui&,
    base: u64,
    key_id: const u8[:],
    st: SwimTaskStatus,
    p: kui::ProPalette,
    zh: bool,
) -> kui_ui::El {
    let bg = match st {
        Active => p.accent_soft,
        Waiting => p.amber_soft,
        Done => p.green_soft,
        Failed => p.red_soft,
        _ => p.chip,
    };
    let fg = match st {
        Active => p.blue,
        Waiting => p.amber_ink,
        Done => p.green_ink,
        Failed => p.red_ink,
        _ => p.muted,
    };
    var chip = kui_ui::div(ui)
        .h(18.0)
        .px_pad(6.0)
        .rounded(5.0)
        .bg(bg)
        .flex_none()
        .flex_row()
        .items_center()
        .gap(3.5);
    if st == SwimTaskStatus.Done {
        chip = chip.child(kui::pro_check_draw(ui, dchk_eid(base, key_id), true, 12.0, false, fg));
    }
    chip.child(
        kui_ui::text_el(ui, status_label_zh(zh, st))
            .text_size(11.0)
            .font_medium()
            .text_color(fg)
            .whitespace_nowrap(),
    )
}

fn swim_compact_btn(
    ui: kui_ui::Ui&,
    btn_eid: u64,
    label: const u8[:],
    has_icon: bool,
    icon: kui::ProIcon,
    style_kind: kui::ProBtnStyle,
    p: kui::ProPalette,
) -> kui_ui::El {
    let bg_c = match style_kind {
        Primary => p.primary,
        Secondary => p.card,
        Ghost => kgpui::transparent_black(),
        Danger => p.red_soft,
        Subtle => p.subtle,
    };
    let hov_c = match style_kind {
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
    var btn = kui_ui::div(ui)
        .id_u64(btn_eid)
        .role(kgpui::Role.Button)
        .aria_label(label)
        .tab_index(0)
        .h(26.0)
        .px_pad(9.0)
        .flex_none()
        .flex_row()
        .items_center()
        .justify_center()
        .gap(5.0)
        .rounded(7.0)
        .bg(bg_c)
        .hover_bg(hov_c)
        .cursor_pointer()
        .focus_ring(p.focus);
    if bc.a > 0.001 {
        btn = btn.border_1().border_color(bc);
    }
    if has_icon {
        btn = btn.child(kui::pro_icon(ui, icon, 12.0, fg_c));
    }
    btn.child(
        kui_ui::text_el(ui, label)
            .text_size(12.0)
            .font_medium()
            .text_color(fg_c)
            .whitespace_nowrap(),
    )
}

fn swim_close_icon_btn(
    ui: kui_ui::Ui&,
    btn_eid: u64,
    label: const u8[:],
    p: kui::ProPalette,
) -> kui_ui::El {
    kui_ui::div(ui)
        .id_u64(btn_eid)
        .role(kgpui::Role.Button)
        .aria_label(label)
        .tab_index(0)
        .size(22.0)
        .flex_none()
        .rounded(6.0)
        .bg(kgpui::transparent_black())
        .hover_bg(p.hover)
        .flex_row()
        .items_center()
        .justify_center()
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(kui::pro_icon(ui, kui::ProIcon.Close, 12.0, p.muted))
}

// --- Loading Skeleton & Empty State Builders ---

fn build_skeleton_rows(ui: kui_ui::Ui&, phase: f32, canvas_w: f32, p: kui::ProPalette) -> kui_ui::El {
    var rows = kui_ui::div(ui).w_full().flex_col();
    let lbl_w = clamp_f32(canvas_w * 0.24, 44.0, 92.0);
    let max_indent = max(0.0, canvas_w - lbl_w - 116.0);
    var idx: i64 = 0;
    while idx < 5 {
        let indent = min(idx * 44.0, max_indent);
        rows = rows.child(
            kui_ui::div(ui)
                .w_full()
                .h(56.0)
                .border_t_1()
                .border_color(p.line)
                .flex_row()
                .items_center()
                .gap(16.0)
                .child(kui::pro_skeleton_bar_shimmer(ui, lbl_w, 14.0, 5.0, phase + idx * 0.08))
                .child(
                    kui_ui::div(ui)
                        .ml(indent)
                        .child(kui::pro_skeleton_bar_shimmer(ui, 96.0, 34.0, 8.0, phase + idx * 0.12)),
                ),
        );
        idx += 1;
    }
    rows
}

fn build_loading_view(
    ui: kui_ui::Ui&,
    base: u64,
    title: const u8[:],
    elapsed_secs: f32,
    canvas_w: f32,
    card_surface: kgpui::Hsla,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    if !rm {
        ui.request_animation_frame();
    }
    let phase = frac_f32(elapsed_secs / 1.4);
    let skel_rows = build_skeleton_rows(ui, phase, canvas_w, p);
    kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(title)
        .w_full()
        .min_w_0()
        .p(16.0)
        .rounded(14.0)
        .bg(card_surface)
        .border_1()
        .border_color(p.line)
        .shadow(swim_card_shadow(p.dark))
        .flex_col()
        .gap(12.0)
        .child(
            kui_ui::div(ui)
                .id_u64(loading_eid(base))
                .w_full()
                .flex_row()
                .items_center()
                .justify_between()
                .child(kui::pro_skeleton_bar_shimmer(ui, min(160.0, max(80.0, canvas_w * 0.45)), 16.0, 5.0, phase))
                .child(kui::pro_skeleton_bar_shimmer(ui, 90.0, 20.0, 5.0, phase + 0.2)),
        )
        .child(skel_rows)
}

fn build_empty_view(
    ui: kui_ui::Ui&,
    base: u64,
    title: const u8[:],
    card_surface: kgpui::Hsla,
    p: kui::ProPalette,
    zh: bool,
) -> kui_ui::El {
    kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(title)
        .w_full()
        .min_w_0()
        .p(16.0)
        .rounded(14.0)
        .bg(card_surface)
        .border_1()
        .border_color(p.line)
        .shadow(swim_card_shadow(p.dark))
        .flex_col()
        .gap(12.0)
        .child(
            kui_ui::text_el(ui, title)
                .text_size(13.0)
                .font_medium()
                .text_color(p.strong),
        )
        .child(
            kui_ui::div(ui)
                .id_u64(empty_eid(base))
                .w_full()
                .child(kui::pro_empty_state(
                    ui,
                    kui::ProIcon.GitBranch,
                    tr_zh(zh, "Nothing to hand over yet", "暂无泳道交接步骤"),
                    tr_zh(
                        zh,
                        "Add participants and tasks to map how work moves across people, agents, and tools.",
                        "添加参与方与任务节点以展示人机与工具间的交接链路。",
                    ),
                )),
        )
}

// --- Swimlane Row & Node Layer Builders (Extracted Helpers for libtcc -O2 Safety) ---

fn count_lane_tasks_and_busy(tasks: const SwimTask[:], lane_id: const u8[:]) -> i64, i64, bool {
    var total: i64 = 0;
    var done: i64 = 0;
    var busy = false;
    var idx: i64 = 0;
    while idx < tasks.len {
        if bytes_eq(tasks[idx].lane, lane_id) {
            total += 1;
            if tasks[idx].status == SwimTaskStatus.Done {
                done += 1;
            }
            if tasks[idx].status == SwimTaskStatus.Active {
                busy = true;
            }
        }
        idx += 1;
    }
    return total, done, busy;
}

fn build_lanes_stack(
    ui: kui_ui::Ui&,
    base: u64,
    lanes: const SwimLane[:],
    tasks: const SwimTask[:],
    selected_target: SwimSelection,
    label_w: f32,
    mark_only: bool,
    p: kui::ProPalette,
    zh: bool,
) -> kui_ui::El {
    var stack = kui_ui::div(ui).w_full().flex_col();
    var li: i64 = 0;
    while li < lanes.len {
        let ln .= lanes[li];
        let task_cnt, _, lane_busy = count_lane_tasks_and_busy(tasks, ln.id);
        let lane_open = selection_eq(selected_target, selection_lane(ln.id));
        let disp_name = pick_loc(zh, ln.name, ln.name_zh);
        let disp_role = pick_loc(zh, ln.role, ln.role_zh);

        var aria_buf: u8[..128] = [];
        if ln.has_role && disp_role.len > 0 {
            format(aria_buf, disp_name, ", ", disp_role, " – ", task_cnt, " steps");
        } else {
            format(aria_buf, disp_name, " – ", task_cnt, " steps");
        }

        let leid = lane_btn_eid(base, ln.id);
        var btn = kui_ui::div(ui)
            .id_u64(leid)
            .role(kgpui::Role.Button)
            .aria_label(aria_buf)
            .tab_index(0)
            .expanded(lane_open)
            .cursor_pointer()
            .w(label_w)
            .h(LANE_H - 4.0)
            .px_pad(4.0)
            .rounded(6.0)
            .bg(if lane_open { p.select } else { kgpui::transparent_black() })
            .hover_bg(p.hover)
            .focus_ring(p.focus)
            .flex_none()
            .flex_row()
            .items_center()
            .gap(8.0)
            .child(render_lane_mark(ui, ln, 16.0, lane_busy, p, zh));

        if !mark_only {
            var info_col = kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .flex_col()
                .child(
                    kui_ui::text_el(ui, disp_name)
                        .text_size(13.0)
                        .line_height(18.0)
                        .font_medium()
                        .text_color(if lane_open { p.strong } else { p.ink })
                        .truncate(),
                );
            if ln.has_role && disp_role.len > 0 {
                info_col = info_col.child(
                    kui_ui::text_el(ui, disp_role)
                        .text_size(12.0)
                        .line_height(16.0)
                        .text_color(p.muted)
                        .truncate(),
                );
            }
            btn = btn.child(info_col);
        }

        stack = stack.child(
            kui_ui::div(ui)
                .w_full()
                .h(LANE_H)
                .border_t_1()
                .border_color(p.line)
                .flex_row()
                .items_center()
                .child(btn),
        );
        li += 1;
    }
    stack
}

fn build_gate_diamond_canvas(
    ui: kui_ui::Ui&,
    is_waiting: bool,
    rm: bool,
    ask_breath: f32,
    warn_c: kgpui::Hsla,
    fill_c: kgpui::Hsla,
    stroke_c: kgpui::Hsla,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    let side: f32 = 34.0;
    let center: f32 = side * 0.5;
    let halo_alpha: f32 = if is_waiting && !rm { 0.28 * (1.0 - ask_breath) } else { 0.0 };
    if halo_alpha > 0.01 {
        let halo_expand = 3.5 * ask_breath;
        paint_diamond(dl, center, center, 11.8 + halo_expand, kgpui::transparent_black(), warn_c.opacity(halo_alpha), 1.5);
    }
    paint_diamond(dl, center, center, 11.5, fill_c, stroke_c, 1.15);
    kui_ui::canvas_el(ui, side, side, dl.vertices)
        .absolute()
        .left((GATE_HIT - side) * 0.5)
        .top((GATE_HIT - side) * 0.5)
}

fn build_nodes_layer(
    ui: kui_ui::Ui&,
    base: u64,
    graph: const SwimGraph&,
    lanes: const SwimLane[:],
    tasks: const SwimTask[:],
    selected_target: SwimSelection,
    hovered_node: const u8[:],
    has_hovered_node: bool,
    node_opacities: const f32[:],
    canvas_w: f32,
    sheen_phase: f32,
    ask_breath: f32,
    box_surface: kgpui::Hsla,
    edge_done: kgpui::Hsla,
    edge_next: kgpui::Hsla,
    p: kui::ProPalette,
    rm: bool,
    zh: bool,
) -> kui_ui::El {
    var layer = kui_ui::div(ui).absolute().inset_0();
    var ni: i64 = 0;
    while ni < graph.nodes.len {
        let node = graph.nodes[ni];
        let tk .= tasks[node.task_idx];
        let ln .= lanes[node.lane_idx];
        let lane_c = lane_color(ln, p);
        let disp_title = pick_loc(zh, tk.title, tk.title_zh);
        let disp_lane = pick_loc(zh, ln.name, ln.name_zh);
        let is_open = selection_eq(selected_target, selection_task(tk.id));
        let is_hovered = has_hovered_node && bytes_eq(hovered_node, tk.id);
        let nop = if ni < node_opacities.len { node_opacities[ni] } else { 1.0 };

        var aria_buf: u8[..128] = [];
        format(aria_buf, disp_title, " – ", disp_lane, ", ", status_label_zh(zh, tk.status));

        let neid = node_btn_eid(base, tk.id);
        if tk.kind == SwimTaskKind.Start || tk.kind == SwimTaskKind.End {
            let is_end = tk.kind == SwimTaskKind.End;
            let ring_w: f32 = if is_end { 3.0 } else { 1.5 };
            let ring_c = if is_open || is_hovered {
                p.ink
            } else if is_end {
                if tk.status == SwimTaskStatus.Done { p.ink } else { edge_next }
            } else {
                edge_done
            };
            layer = layer.child(
                kui_ui::div(ui)
                    .id_u64(neid)
                    .role(kgpui::Role.Button)
                    .aria_label(aria_buf)
                    .tab_index(0)
                    .expanded(is_open)
                    .cursor_pointer()
                    .focus_ring(p.focus)
                    .absolute()
                    .left(node.x_left)
                    .top(node.y_center - EVENT_SIDE * 0.5)
                    .size(EVENT_SIDE)
                    .rounded_full()
                    .bg(box_surface)
                    .border(ring_w)
                    .border_color(ring_c)
                    .opacity(nop),
            );
        } else if tk.kind == SwimTaskKind.Gate {
            let fill_c = match tk.status {
                Waiting => kui::pro_mix_color(box_surface, p.amber, if p.dark { 0.22 } else { 0.16 }),
                Failed => kui::pro_mix_color(box_surface, p.red, if p.dark { 0.22 } else { 0.14 }),
                _ => box_surface,
            };
            let stroke_c = match tk.status {
                Waiting => p.amber.opacity(0.68),
                Failed => p.red.opacity(0.65),
                Done => p.green.opacity(0.60),
                Active => p.blue.opacity(0.60),
                _ => if is_open || is_hovered { p.line_strong } else { edge_done },
            };
            let glyph_c = match tk.status {
                Waiting => p.amber_ink,
                Failed => p.red_ink,
                Done => p.green_ink,
                Active => p.blue,
                _ => p.muted,
            };
            let pill_bg = match tk.status {
                Waiting => kui::pro_mix_color(box_surface, p.amber, if p.dark { 0.20 } else { 0.14 }),
                Failed => kui::pro_mix_color(box_surface, p.red, if p.dark { 0.20 } else { 0.12 }),
                _ => box_surface,
            };
            let pill_fg = match tk.status {
                Waiting => p.amber_ink,
                Failed => p.red_ink,
                Done => p.text,
                Active => p.ink,
                _ => p.muted,
            };
            let glyph_el = match tk.status {
                Done => kui::pro_check_draw(ui, gate_chk_eid(base, tk.id), true, 12.0, false, glyph_c),
                Failed => kui::pro_svg(ui, CROSS_TINY_SVG, 10.5, 24.0, glyph_c),
                _ => kui::pro_svg(ui, GATE_ASK_SVG, 11.0, 24.0, glyph_c),
            };
            let diamond_el = build_gate_diamond_canvas(
                ui, tk.status == SwimTaskStatus.Waiting, rm, ask_breath, p.amber, fill_c, stroke_c,
            );

            let pill_w: f32 = 104.0;
            let gate_left = node.x_center - GATE_HIT * 0.5;
            let ideal_pill_abs_x = node.x_center - pill_w * 0.5;
            let clamped_pill_abs_x = clamp_f32(ideal_pill_abs_x, 0.0, max(0.0, canvas_w - pill_w));
            let pill_rel_left = clamped_pill_abs_x - gate_left;

            // Clickable `104x18` `11px` gate caption pill INSIDE the gate button (matches Rust L2518-2543, widened for Inter metrics).
            let pill_el = kui_ui::div(ui)
                .id_u64(gate_pill_eid(base, tk.id))
                .role(kgpui::Role.Button)
                .aria_label(aria_buf)
                .cursor_pointer()
                .absolute()
                .top(GATE_HIT + 3.0)
                .left(pill_rel_left)
                .w(pill_w)
                .h(18.0)
                .px_pad(6.0)
                .rounded(5.0)
                .bg(pill_bg)
                .border_1()
                .border_color(if is_open { p.focus } else { p.line })
                .flex_row()
                .items_center()
                .justify_center()
                .child(
                    kui_ui::text_el(ui, disp_title)
                        .text_size(11.0)
                        .font_medium()
                        .text_color(pill_fg)
                        .truncate(),
                );

            layer = layer.child(
                kui_ui::div(ui)
                    .id_u64(neid)
                    .role(kgpui::Role.Button)
                    .aria_label(aria_buf)
                    .tab_index(0)
                    .expanded(is_open)
                    .cursor_pointer()
                    .focus_ring(p.focus)
                    .absolute()
                    .left(gate_left)
                    .top(node.y_center - GATE_HIT * 0.5)
                    .size(GATE_HIT)
                    .rounded(6.0)
                    .opacity(nop)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(diamond_el)
                    .child(kui_ui::div(ui).relative().child(glyph_el))
                    .child(pill_el),
            );
        } else {
            let bw = max(32.0, node.x_right - node.x_left);
            let is_active = tk.status == SwimTaskStatus.Active;
            let is_skipped = tk.status == SwimTaskStatus.Skipped;
            let bg_c = match tk.status {
                Active => kui::pro_mix_color(box_surface, lane_c, if p.dark { 0.16 } else { 0.11 }),
                Done => kui::pro_mix_color(box_surface, lane_c, if p.dark { 0.09 } else { 0.06 }),
                Waiting => kui::pro_mix_color(box_surface, p.amber, if p.dark { 0.18 } else { 0.13 }),
                Failed => kui::pro_mix_color(box_surface, p.red, if p.dark { 0.18 } else { 0.12 }),
                _ => box_surface,
            };
            let border_c = match tk.status {
                Active => lane_c.opacity(0.58),
                Waiting => p.amber.opacity(0.55),
                Failed => p.red.opacity(0.55),
                _ => if is_open || is_hovered { p.line_strong } else { p.line },
            };
            let text_c = match tk.status {
                Active => p.strong,
                Done => p.text,
                Waiting => p.amber_ink,
                Failed => p.red_ink,
                _ => p.muted,
            };
            let hov_bg = kui::pro_mix_color(bg_c, lane_c, if p.dark { 0.08 } else { 0.05 });
            let pad_x: f32 = if bw < 68.0 { 5.0 } else { 9.0 };
            let box_gap: f32 = if bw < 68.0 { 3.5 } else { 5.0 };

            var box_el = kui_ui::div(ui)
                .id_u64(neid)
                .role(kgpui::Role.Button)
                .aria_label(aria_buf)
                .tab_index(0)
                .expanded(is_open)
                .cursor_pointer()
                .focus_ring(p.focus)
                .absolute()
                .left(node.x_left)
                .top(node.y_center - TASK_H * 0.5)
                .w(bw)
                .h(TASK_H)
                .px_pad(pad_x)
                .rounded(8.0)
                .bg(bg_c)
                .hover_bg(hov_bg)
                .border_1()
                .border_color(if is_open { p.line_strong } else { border_c })
                .overflow_hidden()
                .opacity(nop)
                .flex_row()
                .items_center()
                .gap(box_gap);

            if !p.dark && (is_open || is_hovered || is_active) {
                box_el = box_el.shadow(swim_task_shadow_xs());
            }

            // 1.8s sweeping linear_gradient sheen on Active task boxes (Rust L2650-2674).
            if is_active && !rm {
                let band_w = max(28.0, bw * 0.52);
                let sx = -band_w + sheen_phase * (bw + band_w * 2.0);
                let half_band = band_w * 0.5;
                box_el = box_el.child(
                    kui_ui::div(ui)
                        .absolute()
                        .left(sx)
                        .top(0.0)
                        .w(band_w)
                        .h(TASK_H)
                        .flex_row()
                        .child(
                            kui_ui::div(ui)
                                .w(half_band)
                                .h(TASK_H)
                                .bg_gradient(lane_c.opacity(0.0), lane_c.opacity(0.18), 0.0, true),
                        )
                        .child(
                            kui_ui::div(ui)
                                .w(half_band)
                                .h(TASK_H)
                                .bg_gradient(lane_c.opacity(0.18), lane_c.opacity(0.0), 0.0, true),
                        ),
                );
            }

            // Lead status glyph (Check draw / Animated lane mark / Clock / Cross)
            var lead_w: f32 = 0.0;
            if tk.status == SwimTaskStatus.Done {
                box_el = box_el.child(kui::pro_check_draw(ui, task_chk_eid(base, tk.id), true, 12.0, false, lane_c));
                lead_w = 12.0;
            } else if tk.status == SwimTaskStatus.Active {
                box_el = box_el.child(render_lane_mark(ui, ln, 12.0, true, p, zh));
                lead_w = 16.0;
            } else if tk.status == SwimTaskStatus.Waiting {
                box_el = box_el.child(kui::pro_icon(ui, kui::ProIcon.Clock, 11.5, p.amber_ink));
                lead_w = 11.5;
            } else if tk.status == SwimTaskStatus.Failed {
                box_el = box_el.child(kui::pro_svg(ui, CROSS_TINY_SVG, 11.5, 24.0, p.red_ink));
                lead_w = 11.5;
            }

            // 2-line wrapping title (`12px`, `line_height 14.5`, NOT single-line truncate) + strikethrough on Skipped.
            let text_avail_w = max(14.0, bw - pad_x * 2.0 - (if lead_w > 0.0 { lead_w + box_gap } else { 0.0 }));
            var title_wrap = kui_ui::div(ui)
                .relative()
                .flex_1()
                .min_w_0()
                .max_h(29.0)
                .overflow_hidden()
                .child(
                    kui_ui::text_el(ui, disp_title)
                        .text_size(12.0)
                        .line_height(14.5)
                        .text_color(text_c),
                );

            if is_skipped {
                let tb = kui_ui::measure_text_wrapped(
                    disp_title, text_avail_w, 12.0, 14.5,
                    kui_ui::FontFamily.Sans, kui_ui::FontWeight.Regular, false,
                );
                let line_w = max(8.0, min(text_avail_w, tb.width));
                title_wrap = title_wrap.child(
                    kui_ui::div(ui)
                        .id_u64(task_strike_eid(base, tk.id))
                        .absolute()
                        .left(0.0)
                        .top(7.2)
                        .w(line_w)
                        .h(1.0)
                        .bg(text_c),
                );
                if tb.lines >= 2 {
                    title_wrap = title_wrap.child(
                        kui_ui::div(ui)
                            .absolute()
                            .left(0.0)
                            .top(21.7)
                            .w(line_w)
                            .h(1.0)
                            .bg(text_c),
                    );
                }
            }

            box_el = box_el.child(title_wrap);
            layer = layer.child(box_el);
        }
        ni += 1;
    }
    layer
}

// --- Floating Anchored Detail Popover Builders (`.overlay()`, `200..260px`, Zero Layout Jump!) ---

fn build_chain_items(
    ui: kui_ui::Ui&,
    indices: const i64[:],
    graph: const SwimGraph&,
    lanes: const SwimLane[:],
    tasks: const SwimTask[:],
    p: kui::ProPalette,
    zh: bool,
) -> kui_ui::El {
    var wrap = kui_ui::div(ui).flex_row().flex_wrap().gap(6.0).flex_1().min_w_0();
    var idx: i64 = 0;
    while idx < indices.len {
        let ni = indices[idx];
        let nd = graph.nodes[ni];
        let tk .= tasks[nd.task_idx];
        let ln .= lanes[nd.lane_idx];
        let disp_title = pick_loc(zh, tk.title, tk.title_zh);
        wrap = wrap.child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(4.0)
                .child(render_lane_mark(ui, ln, 12.0, false, p, zh))
                .child(
                    kui_ui::text_el(ui, disp_title)
                        .text_size(11.5)
                        .text_color(p.ink),
                ),
        );
        idx += 1;
    }
    wrap
}

fn build_lane_task_chips(
    ui: kui_ui::Ui&,
    tasks: const SwimTask[:],
    lane_id: const u8[:],
    p: kui::ProPalette,
    zh: bool,
) -> kui_ui::El, i64 {
    var chips = kui_ui::div(ui).w_full().flex_row().flex_wrap().gap(4.0);
    var count: i64 = 0;
    var idx: i64 = 0;
    while idx < tasks.len {
        if bytes_eq(tasks[idx].lane, lane_id) {
            count += 1;
            let st = tasks[idx].status;
            let bg = match st {
                Active => p.accent_soft,
                Waiting => p.amber_soft,
                Done => p.green_soft,
                Failed => p.red_soft,
                _ => p.chip,
            };
            let fg = match st {
                Active => p.blue,
                Waiting => p.amber_ink,
                Done => p.green_ink,
                Failed => p.red_ink,
                _ => p.text,
            };
            let disp_title = pick_loc(zh, tasks[idx].title, tasks[idx].title_zh);
            chips = chips.child(
                kui_ui::div(ui)
                    .px_pad(6.0)
                    .py_pad(1.5)
                    .rounded(5.0)
                    .bg(bg)
                    .child(
                        kui_ui::text_el(ui, disp_title)
                            .text_size(11.0)
                            .text_color(fg)
                            .whitespace_nowrap(),
                    ),
            );
        }
        idx += 1;
    }
    return chips, count;
}

fn build_detail_popover(
    ui: kui_ui::Ui&,
    base: u64,
    sel: SwimSelection,
    graph: const SwimGraph&,
    lanes: const SwimLane[:],
    tasks: const SwimTask[:],
    allow_actions: bool,
    canvas_w: f32,
    total_h: f32,
    amount: f32,
    p: kui::ProPalette,
    zh: bool,
) -> kui_ui::El, bool {
    let card_w = clamp_f32(canvas_w - 16.0, 200.0, 260.0);
    let card_bg = if p.dark { kui_ui::rgb(0x232327) } else { kui_ui::rgb(0xffffff) };

    match sel {
        None => { return kui_ui::div(ui), false; },
        Task t_sel => {
            let n_idx = graph_find_by_id(graph, tasks, t_sel.id);
            if n_idx < 0 {
                return kui_ui::div(ui), false;
            }
            let node = graph.nodes[n_idx];
            let tk .= tasks[node.task_idx];
            let ln .= lanes[node.lane_idx];
            let _, _, lane_busy = count_lane_tasks_and_busy(tasks, ln.id);

            let disp_title = pick_loc(zh, tk.title, tk.title_zh);
            let disp_detail = pick_loc(zh, tk.detail, tk.detail_zh);
            let disp_lane = pick_loc(zh, ln.name, ln.name_zh);
            let disp_role = pick_loc(zh, ln.role, ln.role_zh);

            let left_x = clamp_f32(node.x_center - card_w * 0.5, 4.0, max(4.0, canvas_w - card_w - 4.0));
            let open_above = node.y_center > total_h * 0.58 && total_h > 210.0;
            let slide_dy = if open_above { 4.0 * (1.0 - amount) } else { -4.0 * (1.0 - amount) };

            var top_row = kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .justify_between()
                .gap(6.0);
            var top_left = kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(render_status_chip(ui, base, tk.id, tk.status, p, zh));
            if tk.has_duration && tk.duration.len > 0 {
                top_left = top_left.child(
                    kui_ui::text_el(ui, tk.duration)
                        .text_size(11.5)
                        .font_mono()
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                );
            }
            top_row = top_row
                .child(top_left)
                .child(swim_close_icon_btn(
                    ui, close_task_eid(base, tk.id), tr_zh(zh, "Close card", "关闭卡片"), p,
                ));

            var owner_row = kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(render_lane_mark(ui, ln, 14.0, lane_busy, p, zh))
                .child(
                    kui_ui::text_el(ui, disp_lane)
                        .text_size(12.0)
                        .font_medium()
                        .text_color(p.ink)
                        .whitespace_nowrap(),
                );
            if ln.has_role && disp_role.len > 0 {
                owner_row = owner_row.child(
                    kui_ui::text_el(ui, disp_role)
                        .text_size(11.5)
                        .text_color(p.muted)
                        .truncate(),
                );
            }

            var body = kui_ui::div(ui)
                .id_u64(card_task_eid(base, tk.id))
                .role(kgpui::Role.Dialog)
                .aria_label(disp_title)
                .w(card_w)
                .p(10.0)
                .rounded(8.0)
                .bg(card_bg)
                .border_1()
                .border_color(p.line_strong)
                .shadow_lg()
                .flex_col()
                .gap(8.0)
                .child(top_row)
                .child(
                    kui_ui::text_el(ui, disp_title)
                        .w_full()
                        .text_size(13.0)
                        .line_height(18.0)
                        .font_medium()
                        .text_color(p.strong),
                )
                .child(owner_row);

            if tk.has_detail && disp_detail.len > 0 {
                body = body.child(
                    kui_ui::text_el(ui, disp_detail)
                        .w_full()
                        .text_size(12.0)
                        .line_height(16.5)
                        .text_color(p.text),
                );
            }

            if node.preds.len > 0 || node.succs.len > 0 {
                var flow = kui_ui::div(ui)
                    .w_full()
                    .pt(7.0)
                    .border_t_1()
                    .border_color(p.line)
                    .flex_col()
                    .gap(5.0);
                if node.preds.len > 0 {
                    let from_items = build_chain_items(ui, node.preds, graph, lanes, tasks, p, zh);
                    flow = flow.child(
                        kui_ui::div(ui)
                            .w_full()
                            .flex_row()
                            .items_start()
                            .gap(6.0)
                            .child(
                                kui_ui::div(ui)
                                    .w(38.0)
                                    .flex_none()
                                    .child(
                                        kui_ui::text_el(ui, tr_zh(zh, "From", "来自"))
                                            .text_size(11.0)
                                            .text_color(p.muted)
                                            .whitespace_nowrap(),
                                    ),
                            )
                            .child(from_items),
                    );
                }
                if node.succs.len > 0 {
                    let to_items = build_chain_items(ui, node.succs, graph, lanes, tasks, p, zh);
                    flow = flow.child(
                        kui_ui::div(ui)
                            .w_full()
                            .flex_row()
                            .items_start()
                            .gap(6.0)
                            .child(
                                kui_ui::div(ui)
                                    .w(38.0)
                                    .flex_none()
                                    .child(
                                        kui_ui::text_el(ui, tr_zh(zh, "To", "移交"))
                                            .text_size(11.0)
                                            .text_color(p.muted)
                                            .whitespace_nowrap(),
                                    ),
                            )
                            .child(to_items),
                    );
                }
                body = body.child(flow);
            }

            if allow_actions {
                if tk.status == SwimTaskStatus.Waiting {
                    body = body.child(
                        kui_ui::div(ui)
                            .w_full()
                            .pt(8.0)
                            .border_t_1()
                            .border_color(p.line)
                            .flex_row()
                            .justify_end()
                            .gap(6.0)
                            .child(swim_compact_btn(
                                ui, rej_btn_eid(base, tk.id), tr_zh(zh, "Reject", "拒绝"),
                                false, kui::ProIcon.Close, kui::ProBtnStyle.Secondary, p,
                            ))
                            .child(swim_compact_btn(
                                ui, app_btn_eid(base, tk.id), tr_zh(zh, "Approve", "批准"),
                                true, kui::ProIcon.Check, kui::ProBtnStyle.Primary, p,
                            )),
                    );
                } else if tk.status == SwimTaskStatus.Active || tk.status == SwimTaskStatus.Failed {
                    let is_fail = tk.status == SwimTaskStatus.Failed;
                    let btn_lbl = if is_fail {
                        tr_zh(zh, "Retry step", "重试步骤")
                    } else {
                        tr_zh(zh, "Complete step", "完成此步")
                    };
                    let btn_ic = if is_fail { kui::ProIcon.Refresh } else { kui::ProIcon.Check };
                    body = body.child(
                        kui_ui::div(ui)
                            .w_full()
                            .pt(8.0)
                            .border_t_1()
                            .border_color(p.line)
                            .flex_row()
                            .justify_end()
                            .child(swim_compact_btn(
                                ui, step_btn_eid(base, tk.id), btn_lbl,
                                true, btn_ic, kui::ProBtnStyle.Secondary, p,
                            )),
                    );
                }
            }

            let vtx_key = kui_ui::eid_hash(str("task:", tk.id)) as i64;
            let vtx_body = kui::pro_view_transition(ui, card_vtx_eid(base), vtx_key, body);
            var pos_wrap = kui_ui::div(ui)
                .absolute()
                .overlay()
                .z_index(20)
                .w(card_w)
                .left(left_x)
                .opacity(amount);
            if open_above {
                pos_wrap = pos_wrap.bottom(max(8.0, total_h - node.y_center + 24.0 + slide_dy));
            } else {
                pos_wrap = pos_wrap.top(max(8.0, node.y_center + 24.0 + slide_dy));
            }
            return pos_wrap.child(vtx_body), true;
        },
        Lane l_sel => {
            let l_idx = find_lane_idx_in(lanes, l_sel.id);
            if l_idx < 0 {
                return kui_ui::div(ui), false;
            }
            let ln .= lanes[l_idx];
            let task_cnt, done_cnt, busy = count_lane_tasks_and_busy(tasks, ln.id);
            let disp_name = pick_loc(zh, ln.name, ln.name_zh);
            let disp_role = pick_loc(zh, ln.role, ln.role_zh);
            let disp_desc = pick_loc(zh, ln.description, ln.description_zh);
            let kind_lbl = match ln.kind {
                Person => tr_zh(zh, "Person", "成员"),
                Agent => tr_zh(zh, "Agent", "智能体"),
                Tool => tr_zh(zh, "Tool", "工具"),
            };

            let y_mid = l_idx * LANE_H + LANE_H * 0.5;
            let open_above = y_mid > total_h * 0.62 && total_h > 200.0;
            let slide_dy = if open_above { 4.0 * (1.0 - amount) } else { -4.0 * (1.0 - amount) };

            var steps_buf: u8[..16] = [];
            format(steps_buf, task_cnt);
            var comp_buf: u8[..24] = [];
            format(comp_buf, done_cnt, "/", task_cnt);

            var meta_row = kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(
                    kui_ui::div(ui)
                        .px_pad(6.0)
                        .py_pad(1.0)
                        .rounded(5.0)
                        .bg(p.chip)
                        .flex_none()
                        .child(
                            kui_ui::text_el(ui, kind_lbl)
                                .text_size(11.0)
                                .font_medium()
                                .text_color(p.text)
                                .whitespace_nowrap(),
                        ),
                );
            if ln.has_role && disp_role.len > 0 {
                meta_row = meta_row.child(
                    kui_ui::text_el(ui, disp_role)
                        .text_size(12.0)
                        .text_color(p.muted)
                        .truncate(),
                );
            }

            var card = kui_ui::div(ui)
                .id_u64(card_lane_eid(base, ln.id))
                .role(kgpui::Role.Dialog)
                .aria_label(disp_name)
                .w(card_w)
                .p(10.0)
                .rounded(8.0)
                .bg(card_bg)
                .border_1()
                .border_color(p.line_strong)
                .shadow_lg()
                .flex_col()
                .gap(8.0)
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .flex_row()
                        .items_center()
                        .gap(6.0)
                        .child(render_lane_mark(ui, ln, 15.0, busy, p, zh))
                        .child(
                            kui_ui::text_el(ui, disp_name)
                                .flex_1()
                                .min_w_0()
                                .text_size(13.0)
                                .font_medium()
                                .text_color(p.strong)
                                .truncate(),
                        )
                        .child(swim_close_icon_btn(
                            ui, close_lane_eid(base, ln.id), tr_zh(zh, "Close card", "关闭卡片"), p,
                        )),
                )
                .child(meta_row);

            if ln.has_description && disp_desc.len > 0 {
                card = card.child(
                    kui_ui::text_el(ui, disp_desc)
                        .w_full()
                        .text_size(12.0)
                        .line_height(16.5)
                        .text_color(p.text),
                );
            }

            card = card.child(
                kui_ui::div(ui)
                    .w_full()
                    .pt(7.0)
                    .border_t_1()
                    .border_color(p.line)
                    .flex_row()
                    .items_center()
                    .gap(16.0)
                    .child(
                        kui_ui::div(ui)
                            .flex_col()
                            .child(kui_ui::text_el(ui, tr_zh(zh, "Steps", "步骤数")).text_size(11.0).text_color(p.muted))
                            .child(kui_ui::text_el(ui, steps_buf).text_size(12.5).font_medium().text_color(p.ink)),
                    )
                    .child(
                        kui_ui::div(ui)
                            .flex_col()
                            .child(kui_ui::text_el(ui, tr_zh(zh, "Completed", "已完成")).text_size(11.0).text_color(p.muted))
                            .child(kui_ui::text_el(ui, comp_buf).text_size(12.5).font_medium().text_color(p.ink)),
                    ),
            );

            let chips_el, chips_cnt = build_lane_task_chips(ui, tasks, ln.id, p, zh);
            if chips_cnt > 0 {
                card = card.child(chips_el);
            }

            let vtx_key = kui_ui::eid_hash(str("lane:", ln.id)) as i64;
            let vtx_body = kui::pro_view_transition(ui, card_vtx_eid(base), vtx_key, card);
            var pos_wrap = kui_ui::div(ui)
                .absolute()
                .overlay()
                .z_index(20)
                .w(card_w)
                .left(6.0)
                .opacity(amount);
            if open_above {
                pos_wrap = pos_wrap.bottom(max(8.0, total_h - y_mid + 22.0 + slide_dy));
            } else {
                pos_wrap = pos_wrap.top(max(8.0, y_mid + 22.0 + slide_dy));
            }
            return pos_wrap.child(vtx_body), true;
        },
    }
}

// --- Interaction, Click-Outside Dismissal, Hover Spotlight & Keyboard Handling ---

fn is_swim_focused(
    ui: const kui_ui::Ui&,
    base: u64,
    lanes: const SwimLane[:],
    tasks: const SwimTask[:],
) -> bool {
    let f = ui.focused_eid;
    if f == 0 || f == base || f == stage_eid(base) || f == reset_btn_eid(base) {
        return true;
    }
    var li: i64 = 0;
    while li < lanes.len {
        let lid = lanes[li].id;
        if f == lane_btn_eid(base, lid) || f == card_lane_eid(base, lid) || f == close_lane_eid(base, lid) {
            return true;
        }
        li += 1;
    }
    var ti: i64 = 0;
    while ti < tasks.len {
        let tid = tasks[ti].id;
        if f == node_btn_eid(base, tid)
            || f == gate_pill_eid(base, tid)
            || f == card_task_eid(base, tid)
            || f == close_task_eid(base, tid)
            || f == rej_btn_eid(base, tid)
            || f == app_btn_eid(base, tid)
            || f == step_btn_eid(base, tid)
        {
            return true;
        }
        ti += 1;
    }
    false
}

fn build_sorted_node_order(graph: const SwimGraph&) -> i64[..24] {
    var order: i64[..24] = [];
    var idx: i64 = 0;
    while idx < graph.nodes.len {
        order.push(idx);
        idx += 1;
    }
    // Insertion sort by (col, lane_idx, n_idx) for predictable Left/Right traversal.
    var i: i64 = 1;
    while i < order.len {
        let cur = order[i];
        let cur_col = graph.nodes[cur].col;
        let cur_ln = graph.nodes[cur].lane_idx;
        var j = i - 1;
        while j >= 0 {
            let prev = order[j];
            let prev_col = graph.nodes[prev].col;
            let prev_ln = graph.nodes[prev].lane_idx;
            if prev_col > cur_col || (prev_col == cur_col && prev_ln > cur_ln) {
                order[j + 1] = prev;
                j -= 1;
            } else {
                break;
            }
        }
        order[j + 1] = cur;
        i += 1;
    }
    order
}

fn has_mouse_click_outside_bounds(ui: const kui_ui::Ui&, box_b: kui_ui::Bounds) -> bool {
    var idx: i64 = 0;
    while idx < ui.events.len {
        let ev = ui.events[idx];
        if ev.kind == kui_ui::UiEventKind.MouseUp && ev.button == 1 {
            let inside = box_b.size.width > 0.0
                && box_b.size.height > 0.0
                && ev.x >= box_b.origin.x
                && ev.x <= box_b.origin.x + box_b.size.width
                && ev.y >= box_b.origin.y
                && ev.y <= box_b.origin.y + box_b.size.height;
            if !inside {
                return true;
            }
        }
        idx += 1;
    }
    false
}

fn update_interactions(
    sw: HandoffSwimlanes&,
    ui: kui_ui::Ui&,
    base: u64,
    graph: const SwimGraph&,
    zh: bool,
) {
    if sw.loading || sw.empty || sw.lanes_list.len == 0 || graph.nodes.len == 0 {
        return;
    }

    // 1. Live hover detection across nodes (including gate caption pills) and lane headers.
    sw.has_hovered_node = false;
    sw.hovered_node = [];
    var ni: i64 = 0;
    while ni < graph.nodes.len {
        let tk .= sw.tasks_list[graph.nodes[ni].task_idx];
        if ui.is_hovered(node_btn_eid(base, tk.id))
            || (tk.kind == SwimTaskKind.Gate && ui.is_hovered(gate_pill_eid(base, tk.id)))
        {
            sw.hovered_node = tk.id;
            sw.has_hovered_node = true;
            break;
        }
        ni += 1;
    }

    sw.has_hovered_lane = false;
    sw.hovered_lane = [];
    var li: i64 = 0;
    while li < sw.lanes_list.len {
        let lid = sw.lanes_list[li].id;
        if ui.is_hovered(lane_btn_eid(base, lid)) {
            sw.hovered_lane = lid;
            sw.has_hovered_lane = true;
            break;
        }
        li += 1;
    }

    // 2. Pointer & button click actions (popover actions first, then replay, lanes, nodes, click-outside).
    var handled_click = false;

    if ui.was_clicked(reset_btn_eid(base)) {
        replay(sw, zh);
        ui.request_animation_frame();
        handled_click = true;
    }

    if !handled_click {
        match sw.selected_target {
            Task t_sel => {
                if ui.was_clicked(close_task_eid(base, t_sel.id)) {
                    close_card(sw);
                    ui.request_animation_frame();
                    handled_click = true;
                } else if sw.allow_actions && ui.was_clicked(app_btn_eid(base, t_sel.id)) {
                    let _ = approve_gate(sw, t_sel.id, zh);
                    ui.request_animation_frame();
                    handled_click = true;
                } else if sw.allow_actions && ui.was_clicked(rej_btn_eid(base, t_sel.id)) {
                    let _ = reject_gate(sw, t_sel.id, zh);
                    ui.request_animation_frame();
                    handled_click = true;
                } else if sw.allow_actions && ui.was_clicked(step_btn_eid(base, t_sel.id)) {
                    let _ = advance_phase(sw, t_sel.id, zh);
                    ui.request_animation_frame();
                    handled_click = true;
                } else if ui.was_clicked(card_task_eid(base, t_sel.id)) {
                    // Clicking blank space inside the open popover keeps it open.
                    handled_click = true;
                }
            },
            Lane l_sel => {
                if ui.was_clicked(close_lane_eid(base, l_sel.id)) {
                    close_card(sw);
                    ui.request_animation_frame();
                    handled_click = true;
                } else if ui.was_clicked(card_lane_eid(base, l_sel.id)) {
                    handled_click = true;
                }
            },
            None => {},
        }
    }

    if !handled_click {
        var lj: i64 = 0;
        while lj < sw.lanes_list.len {
            let lid = sw.lanes_list[lj].id;
            if ui.was_clicked(lane_btn_eid(base, lid)) {
                sw.focused_kind = 2;
                sw.focused_id = lid;
                toggle_selection(sw, selection_lane(lid));
                ui.request_animation_frame();
                handled_click = true;
                break;
            }
            lj += 1;
        }
    }

    if !handled_click {
        var nj: i64 = 0;
        while nj < graph.nodes.len {
            let tk .= sw.tasks_list[graph.nodes[nj].task_idx];
            let clicked_node = ui.was_clicked(node_btn_eid(base, tk.id))
                || (tk.kind == SwimTaskKind.Gate && ui.was_clicked(gate_pill_eid(base, tk.id)));
            if clicked_node {
                let tid = tk.id;
                sw.focused_kind = 1;
                sw.focused_id = tid;
                toggle_selection(sw, selection_task(tid));
                ui.request_animation_frame();
                handled_click = true;
                break;
            }
            nj += 1;
        }
    }

    // Click-outside dismissal (empty area of card/stage OR viewport margin outside open popover).
    if !handled_click && selection_is_some(sw.selected_target) {
        let pop_eid = match sw.selected_target {
            Task t_sel => card_task_eid(base, t_sel.id),
            Lane l_sel => card_lane_eid(base, l_sel.id),
            None => 0,
        };
        let clicked_bg = ui.was_clicked(base)
            || ui.was_clicked(stage_eid(base))
            || ui.was_clicked(run_status_eid(base))
            || has_mouse_click_outside_bounds(ui, ui.bounds_of(pop_eid));
        if clicked_bg {
            close_card(sw);
            ui.request_animation_frame();
            handled_click = true;
        }
    }

    // 3. Keyboard Navigation (`Escape`, `Left`, `Right`, `Up`, `Down`, `Return`, `Space`).
    if !is_swim_focused(ui, base, sw.lanes_list, sw.tasks_list) {
        return;
    }

    let esc_pressed = ui.key_pressed_named("Escape");
    let left_pressed = ui.key_pressed_named("Left") || ui.key_pressed_named("ArrowLeft");
    let right_pressed = ui.key_pressed_named("Right") || ui.key_pressed_named("ArrowRight");
    let up_pressed = ui.key_pressed_named("Up") || ui.key_pressed_named("ArrowUp");
    let down_pressed = ui.key_pressed_named("Down") || ui.key_pressed_named("ArrowDown");
    let activate_pressed = ui.key_pressed_named("Return")
        || ui.key_pressed_named("Enter")
        || ui.key_pressed_named("Space")
        || ui.key_pressed_named(" ");

    if esc_pressed {
        if selection_is_some(sw.selected_target) {
            close_card(sw);
            ui.request_animation_frame();
        }
        return;
    }

    // Sync focused tracking with actual `ui.focused_eid` if user tabbed onto a node/lane.
    if ui.focused_eid != 0 {
        var nk: i64 = 0;
        while nk < graph.nodes.len {
            let tid = sw.tasks_list[graph.nodes[nk].task_idx].id;
            if ui.focused_eid == node_btn_eid(base, tid) {
                sw.focused_kind = 1;
                sw.focused_id = tid;
                break;
            }
            nk += 1;
        }
        var lk: i64 = 0;
        while lk < sw.lanes_list.len {
            let lid = sw.lanes_list[lk].id;
            if ui.focused_eid == lane_btn_eid(base, lid) {
                sw.focused_kind = 2;
                sw.focused_id = lid;
                break;
            }
            lk += 1;
        }
    }

    if left_pressed || right_pressed {
        let order = build_sorted_node_order(graph);
        if order.len > 0 {
            var cur_ord: i64 = -1;
            var target_tid: u8[..32] = [];
            if sw.focused_kind == 1 && sw.focused_id.len > 0 {
                target_tid = sw.focused_id;
            } else {
                match sw.selected_target {
                    Task t_sel => { target_tid = t_sel.id; },
                    _ => {},
                }
            }
            if target_tid.len > 0 {
                var oi: i64 = 0;
                while oi < order.len {
                    let t_idx = graph.nodes[order[oi]].task_idx;
                    if bytes_eq(sw.tasks_list[t_idx].id, target_tid) {
                        cur_ord = oi;
                        break;
                    }
                    oi += 1;
                }
            }
            let next_ord = if cur_ord < 0 {
                if left_pressed { order.len - 1 } else { 0 }
            } else if left_pressed {
                (cur_ord - 1 + order.len) % order.len
            } else {
                (cur_ord + 1) % order.len
            };
            let next_tid = sw.tasks_list[graph.nodes[order[next_ord]].task_idx].id;
            sw.focused_kind = 1;
            sw.focused_id = next_tid;
            ui.set_focus(node_btn_eid(base, next_tid), true);
            if selection_is_some(sw.selected_target) {
                select(sw, selection_task(next_tid));
            }
            ui.request_animation_frame();
        }
        return;
    }

    if up_pressed || down_pressed {
        let lane_cnt = sw.lanes_list.len;
        if lane_cnt > 0 {
            var cur_lane: i64 = -1;
            var is_on_node = false;
            var cur_col: i64 = 0;

            if sw.focused_kind == 1 && sw.focused_id.len > 0 {
                let fn_idx = graph_find_by_id(graph, sw.tasks_list, sw.focused_id);
                if fn_idx >= 0 {
                    is_on_node = true;
                    cur_lane = graph.nodes[fn_idx].lane_idx;
                    cur_col = graph.nodes[fn_idx].col;
                }
            } else if sw.focused_kind == 2 && sw.focused_id.len > 0 {
                cur_lane = find_lane_idx_in(sw.lanes_list, sw.focused_id);
            } else {
                match sw.selected_target {
                    Task t_sel => {
                        let fn_idx = graph_find_by_id(graph, sw.tasks_list, t_sel.id);
                        if fn_idx >= 0 {
                            is_on_node = true;
                            cur_lane = graph.nodes[fn_idx].lane_idx;
                            cur_col = graph.nodes[fn_idx].col;
                        }
                    },
                    Lane l_sel => {
                        cur_lane = find_lane_idx_in(sw.lanes_list, l_sel.id);
                    },
                    None => {},
                }
            }

            if is_on_node {
                // Step vertically across lanes to the closest node in column distance.
                let next_lane = if up_pressed {
                    (cur_lane - 1 + lane_cnt) % lane_cnt
                } else {
                    (cur_lane + 1) % lane_cnt
                };
                var best_node: i64 = -1;
                var best_dist: i64 = 9999;
                var nm: i64 = 0;
                while nm < graph.nodes.len {
                    if graph.nodes[nm].lane_idx == next_lane {
                        let d = abs(graph.nodes[nm].col - cur_col);
                        if d < best_dist {
                            best_dist = d;
                            best_node = nm;
                        }
                    }
                    nm += 1;
                }
                if best_node >= 0 {
                    let n_tid = sw.tasks_list[graph.nodes[best_node].task_idx].id;
                    sw.focused_kind = 1;
                    sw.focused_id = n_tid;
                    ui.set_focus(node_btn_eid(base, n_tid), true);
                    if selection_is_some(sw.selected_target) {
                        select(sw, selection_task(n_tid));
                    }
                } else {
                    let n_lid = sw.lanes_list[next_lane].id;
                    sw.focused_kind = 2;
                    sw.focused_id = n_lid;
                    ui.set_focus(lane_btn_eid(base, n_lid), true);
                    if selection_is_some(sw.selected_target) {
                        select(sw, selection_lane(n_lid));
                    }
                }
            } else {
                let next_lane = if cur_lane < 0 {
                    if up_pressed { lane_cnt - 1 } else { 0 }
                } else if up_pressed {
                    (cur_lane - 1 + lane_cnt) % lane_cnt
                } else {
                    (cur_lane + 1) % lane_cnt
                };
                let n_lid = sw.lanes_list[next_lane].id;
                sw.focused_kind = 2;
                sw.focused_id = n_lid;
                ui.set_focus(lane_btn_eid(base, n_lid), true);
                if selection_is_some(sw.selected_target) {
                    select(sw, selection_lane(n_lid));
                }
            }
            ui.request_animation_frame();
        }
        return;
    }

    if activate_pressed && !handled_click {
        if sw.focused_kind == 1 && sw.focused_id.len > 0 {
            let tid = sw.focused_id;
            toggle_selection(sw, selection_task(tid));
            ui.request_animation_frame();
        } else if sw.focused_kind == 2 && sw.focused_id.len > 0 {
            let lid = sw.focused_id;
            toggle_selection(sw, selection_lane(lid));
            ui.request_animation_frame();
        } else {
            // Default keyboard activation: focus & open the waiting gate (or first node).
            var pick_idx: i64 = 0;
            var wi: i64 = 0;
            while wi < graph.nodes.len {
                if sw.tasks_list[graph.nodes[wi].task_idx].status == SwimTaskStatus.Waiting {
                    pick_idx = wi;
                    break;
                }
                wi += 1;
            }
            let tid = sw.tasks_list[graph.nodes[pick_idx].task_idx].id;
            sw.focused_kind = 1;
            sw.focused_id = tid;
            ui.set_focus(node_btn_eid(base, tid), true);
            toggle_selection(sw, selection_task(tid));
            ui.request_animation_frame();
        }
    }
}

// --- Main Render Function (1:1 Rust `HandoffSwimlanes::render` Parity) ---

fn render(sw: HandoffSwimlanes&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = ui.reduced_motion || kui::disabled_motion();
    let zh = is_zh(ui);
    let base = root_eid(sw.id());

    if !sw.has_started {
        sw.started_at = kui_ui::now_secs();
        sw.has_started = true;
    }
    let elapsed_secs = max(0.0, (kui_ui::now_secs() - sw.started_at) as f32);

    let card_surface = if p.dark { kui_ui::rgb(0x1c1c1e) } else { kui_ui::rgb(0xffffff) };
    let box_surface = if p.dark { kui_ui::rgb(0x2c2c2f) } else { kui_ui::rgb(0xffffff) };
    let edge_done = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.32) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.30) };
    let edge_next = if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.16) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.16) };

    let title = resolved_title(sw, zh);

    // Measure actual stage width dynamically (bounded against viewport so frame-1 narrow resize never overflows).
    let meas_stage = ui.bounds_of(stage_eid(base)).size.width;
    let meas_root = ui.bounds_of(base).size.width;
    let vp_avail = max(260.0, ui.viewport_w - 38.0);
    if meas_stage > 40.0 {
        if abs(sw.measured_w - meas_stage) > 1.0 {
            sw.measured_w = meas_stage;
            ui.request_animation_frame();
        }
    } else if meas_root > 78.0 {
        let est = meas_root - 38.0;
        if abs(sw.measured_w - est) > 1.0 {
            sw.measured_w = est;
            ui.request_animation_frame();
        }
    } else if sw.measured_w <= 40.0 {
        sw.measured_w = vp_avail;
    }
    let canvas_w = max(260.0, min(sw.measured_w, vp_avail));

    // 1. Loading State (5 synchronized shimmer skeleton rows)
    if sw.loading {
        return build_loading_view(ui, base, title, elapsed_secs, canvas_w, card_surface, p, rm);
    }

    // 2. Build Graph & Process Interactions
    var graph = build_swim_graph(sw.lanes_list, sw.tasks_list);
    if sw.empty || sw.lanes_list.len == 0 || graph.nodes.len == 0 {
        return build_empty_view(ui, base, title, card_surface, p, zh);
    }

    update_interactions(sw, ui, base, graph, zh);

    // Rebuild graph in case replay() replaced lanes/tasks.
    graph = build_swim_graph(sw.lanes_list, sw.tasks_list);
    if sw.empty || sw.lanes_list.len == 0 || graph.nodes.len == 0 {
        return build_empty_view(ui, base, title, card_surface, p, zh);
    }

    // 3. Responsive Breakpoint (`mark_only` at `< 484px`, `label_w = 30.0` vs `112.0`) & Column Layout
    let mark_only = canvas_w < 484.0;
    let label_w: f32 = if mark_only { 30.0 } else { 112.0 };
    layout_swim_columns(graph, sw.tasks_list, canvas_w, label_w);

    // 4. Overall Run Status, Rolling Step Count & Motion Clocks
    let run_status = overall_run_status_for(sw.tasks_list, graph);
    let done_count, total_count = step_counts_for(sw.tasks_list, graph);

    // Expire timed toast cleanly once past 2.60s (unless hovered).
    if sw.has_toast && sw.toast_msg.len > 0 {
        let now_s = kui_ui::now_secs();
        let hover_t = ui.is_hovered(toast_eid(base));
        let toast_age = if hover_t && sw.toast_timer.hover_start >= 0.0 {
            sw.toast_timer.hover_start - sw.toast_timer.started - sw.toast_timer.paused
        } else {
            now_s - sw.toast_timer.started - sw.toast_timer.paused
        };
        if toast_age >= 2.60 && !hover_t {
            sw.has_toast = false;
        }
    }

    let has_motion = run_status == SwimTaskStatus.Active
        || run_status == SwimTaskStatus.Waiting
        || sw.has_toast;
    if has_motion && !rm {
        ui.request_animation_frame();
    }

    let pulse_phase = kui_ui::clamp01(frac_f32(elapsed_secs / 1.55));
    let sheen_phase = kui_ui::clamp01(frac_f32(elapsed_secs / 1.80));
    let ask_breath: f32 = if rm { 0.0 } else { 0.5 + 0.5 * (sin(((elapsed_secs / 2.0) * TAU) as f64) as f32) };
    let status_dot_alpha: f32 = if rm { 1.0 } else { 0.45 + 0.55 * (0.5 + 0.5 * (cos(((elapsed_secs / 1.6) * TAU) as f64) as f32)) };

    let state_bg = match run_status {
        Active => p.accent_soft,
        Waiting => p.amber_soft,
        Done => p.green_soft,
        Failed => p.red_soft,
        _ => p.chip,
    };
    let state_fg = match run_status {
        Active => p.blue,
        Waiting => p.amber_ink,
        Done => p.green_ink,
        Failed => p.red_ink,
        _ => p.text,
    };
    let show_pulse_dot = run_status == SwimTaskStatus.Active || run_status == SwimTaskStatus.Waiting;
    let show_reset = run_status == SwimTaskStatus.Done || run_status == SwimTaskStatus.Failed;

    if selection_is_some(sw.selected_target) {
        sw.last_selected = sw.selected_target;
        sw.has_last_selected = true;
    }

    // 5. Header Row (Title, Conditional Replay on Done/Failed, Rolling Step Count, Animated Status Pill)
    let shown_done, roll_dy = kui::pro_rolling_value(ui, done_cnt_eid(base), done_count);
    var cnt_buf: u8[..32] = [];
    format(cnt_buf, round(shown_done) as i64, " ", tr_zh(zh, "of", "/"), " ", total_count);

    var status_pill = kui_ui::div(ui)
        .id_u64(run_status_eid(base))
        .role(kgpui::Role.Status)
        .h(20.0)
        .px_pad(7.0)
        .rounded(5.0)
        .bg(state_bg)
        .flex_none()
        .flex_row()
        .items_center()
        .gap(5.0);
    if show_pulse_dot {
        status_pill = status_pill.child(
            kui_ui::div(ui).size(6.0).rounded_full().bg(state_fg.opacity(status_dot_alpha)),
        );
    } else if run_status == SwimTaskStatus.Done {
        status_pill = status_pill.child(
            kui::pro_check_draw(ui, hdr_chk_eid(base), true, 12.0, false, state_fg),
        );
    }
    status_pill = status_pill.child(
        kui::pro_swap_label(ui, run_lbl_eid(base), status_label_zh(zh, run_status), 12.0, state_fg, true),
    );

    var hdr_right = kui_ui::div(ui)
        .flex_none()
        .flex_row()
        .items_center()
        .gap(8.0);
    if show_reset {
        hdr_right = hdr_right.child(swim_compact_btn(
            ui, reset_btn_eid(base), tr_zh(zh, "Replay", "重放"),
            true, kui::ProIcon.Refresh, kui::ProBtnStyle.Secondary, p,
        ));
    }
    hdr_right = hdr_right
        .child(
            kui_ui::div(ui)
                .relative()
                .top(roll_dy)
                .child(
                    kui_ui::text_el(ui, cnt_buf)
                        .text_size(12.0)
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                ),
        )
        .child(status_pill);

    let header = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(10.0)
        .child(
            kui_ui::text_el(ui, title)
                .flex_1()
                .min_w(120.0)
                .text_size(13.0)
                .font_medium()
                .text_color(p.strong)
                .truncate(),
        )
        .child(hdr_right);

    // 6. Connected-Chain Hover / Selection Spotlight (`collect_swim_chain` + `pro_spring_f32`)
    var focus_task_id: u8[..32] = [];
    var has_focus_task = false;
    if sw.has_hovered_node && sw.hovered_node.len > 0 {
        focus_task_id = sw.hovered_node;
        has_focus_task = true;
    } else {
        match sw.selected_target {
            Task t_sel => {
                focus_task_id = t_sel.id;
                has_focus_task = true;
            },
            _ => {},
        }
    }

    var focus_lane_id: u8[..32] = [];
    var has_focus_lane = false;
    if sw.has_hovered_lane && sw.hovered_lane.len > 0 {
        focus_lane_id = sw.hovered_lane;
        has_focus_lane = true;
    } else {
        match sw.selected_target {
            Lane l_sel => {
                focus_lane_id = l_sel.id;
                has_focus_lane = true;
            },
            _ => {},
        }
    }

    var lit_nodes: bool[24] = [false; 24];
    var has_spotlight = false;
    if has_focus_task {
        let root_n = graph_find_by_id(graph, sw.tasks_list, focus_task_id);
        if root_n >= 0 {
            lit_nodes = collect_swim_chain(graph, root_n);
            has_spotlight = true;
        }
    } else if has_focus_lane {
        var ni: i64 = 0;
        while ni < graph.nodes.len {
            let nd = graph.nodes[ni];
            if bytes_eq(sw.lanes_list[nd.lane_idx].id, focus_lane_id) {
                lit_nodes[ni] = true;
                has_spotlight = true;
                var pi: i64 = 0;
                while pi < nd.preds.len {
                    lit_nodes[nd.preds[pi]] = true;
                    pi += 1;
                }
                var si: i64 = 0;
                while si < nd.succs.len {
                    lit_nodes[nd.succs[si]] = true;
                    si += 1;
                }
            }
            ni += 1;
        }
    }

    var node_opacities: f32[..24] = [];
    var op_i: i64 = 0;
    while op_i < graph.nodes.len {
        let tid = sw.tasks_list[graph.nodes[op_i].task_idx].id;
        let target_op: f32 = if has_spotlight {
            if lit_nodes[op_i] { 1.0 } else { 0.30 }
        } else {
            1.0
        };
        node_opacities.push(kui::pro_spring_f32(ui, node_op_eid(base, tid), target_op, 0.22));
        op_i += 1;
    }

    // 7. Build Swimlanes Stage (Lane Rows + Rounded Connector Canvas + Interactive Nodes + Floating Popover)
    let total_h: f32 = sw.lanes_list.len * LANE_H;
    var edges_buf: EdgeDraw[..96] = [];
    collect_edge_draws(ui, base, graph, sw.lanes_list, sw.tasks_list, has_spotlight, lit_nodes, p, edges_buf);

    let lanes_stack = build_lanes_stack(
        ui, base, sw.lanes_list, sw.tasks_list, sw.selected_target, label_w, mark_only, p, zh,
    );
    let edge_layer = build_edge_canvas(
        ui, edges_buf, canvas_w, total_h, pulse_phase, rm, box_surface, edge_done, edge_next,
    );
    let nodes_layer = build_nodes_layer(
        ui, base, graph, sw.lanes_list, sw.tasks_list, sw.selected_target,
        sw.hovered_node, sw.has_hovered_node, node_opacities, canvas_w,
        sheen_phase, ask_breath, box_surface, edge_done, edge_next, p, rm, zh,
    );

    var stage = kui_ui::div(ui)
        .id_u64(stage_eid(base))
        .relative()
        .w_full()
        .h(total_h)
        .child(lanes_stack)
        .child(edge_layer)
        .child(nodes_layer);

    let card_open = selection_is_some(sw.selected_target);
    let card_amt = kui::pro_phase(ui, card_pres_eid(base), card_open, 0.18, 0.14);
    if card_open || (card_amt > 0.005 && sw.has_last_selected) {
        let shown_sel = if card_open { sw.selected_target } else { sw.last_selected };
        let eased_amt = kui::pro_ease(card_amt);
        let pop_el, has_pop = build_detail_popover(
            ui, base, shown_sel, graph, sw.lanes_list, sw.tasks_list,
            sw.allow_actions, canvas_w, total_h, max(0.02, eased_amt), p, zh,
        );
        if has_pop {
            stage = stage.child(pop_el);
        }
    }

    // 8. Outer Card Container + Live Status Announcement + Floating Timed Toast
    var root = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(title)
        .tab_index(0)
        .focus_ring(p.focus)
        .relative()
        .w_full()
        .min_w_0()
        .pt(16.0)
        .px_pad(18.0)
        .pb(14.0)
        .rounded(14.0)
        .bg(card_surface)
        .border_1()
        .border_color(p.line)
        .shadow(swim_card_shadow(p.dark))
        .flex_col()
        .gap(12.0)
        .child(header)
        .child(stage);

    if sw.announcement.len > 0 {
        root = root.child(
            kui_ui::div(ui)
                .id_u64(announce_eid(base))
                .role(kgpui::Role.Status)
                .aria_label(sw.announcement)
                .size(0.0)
                .overflow_hidden(),
        );
    }

    if sw.has_toast && sw.toast_msg.len > 0 {
        root = root.child(
            kui::pro_timed_toast(ui, toast_eid(base), sw.toast_timer, sw.toast_msg)
                .overlay()
                .z_index(30),
        );
    }

    root
}

// Alternate argument-order compatibility overload.
fn render(ui: kui_ui::Ui&, sw: HandoffSwimlanes&) -> kui_ui::El {
    render(sw, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: HandoffSwimlanes[>..] = [];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("handoff-swimlanes"); }
    buf48(str("handoff-swimlanes-", slot))
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let _slot_idx = slot;
    while previews.len <= _slot_idx { previews.push(HandoffSwimlanes {}); }
    let sw .= previews[_slot_idx];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        sw = new(sid);
    }
    sw.render(ui)
}

// Legacy compatibility entry point.
fn render_handoff_swimlanes(ui: kui_ui::Ui&, id_name: const u8[:]) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let _slot_idx = slot;
    while previews.len <= _slot_idx { previews.push(HandoffSwimlanes {}); }
    let sw .= previews[_slot_idx];
    if kui_ui::begin_demo(ui, str("demo:handoff_swimlanes:compat:", id_name, ":", slot)) {
        sw = new(id_name);
    }
    sw.render(ui)
}
