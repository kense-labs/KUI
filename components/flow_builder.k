// FlowBuilder — Top-down in-place workflow automation builder with conditional forks, undo, and live test runs.
// 1:1 source-level, layout, visual, motion, keyboard, and interaction pure-K port of upstream KUI:
//   - registry/src/components/flow_builder.rs (reference commit 1bc549e)
//   - apps/story/src/extra_story/affect_pro.rs ("flow-builder")

namespace kui_flow_builder;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.draw;
import engine.path;
import engine.svg;
import engine.text;
import engine.state;
import engine.element;
import foundation.tokens;
import foundation.theme;
import primitives.brand_mark;
import primitives.control;
import primitives.family;
import primitives.kense_mark;
import primitives.pro_icons;
import primitives.ops_surface;
import components.pro_chrome;

// --- Geometry & Capacity Constants (1:1 with flow_builder.rs) ---

const STEP_W: f32 = 256.0;
const STEP_H: f32 = 88.0;
const LANE_PAD_X: f32 = 14.0;
const LANE_W: f32 = STEP_W + 2.0 * LANE_PAD_X;
const LINK_H: f32 = 36.0;
const COMPACT_LINK_H: f32 = 28.0;
const FORK_TOP_H: f32 = 28.0;
const MENU_W: f32 = 244.0;
const DEFAULT_CANVAS_H: f32 = 428.0;

const MAX_ROOT_STEPS: i64 = 24;
const MAX_SEQ_STEPS: i64 = 24;
const MAX_BRANCH_PATHS: i64 = 8;
const MAX_TEMPLATES: i64 = 12;
const MAX_STATUS_ENTRIES: i64 = 48;
const MAX_RUN_ENTRIES: i64 = 48;
const MAX_SLOTS: i64 = 64;
const MAX_EVENTS: i64 = 32;
const MAX_TREE_DEPTH: i64 = 6;

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:flow_builder:slot0",  "demo:flow_builder:slot1",
    "demo:flow_builder:slot2",  "demo:flow_builder:slot3",
    "demo:flow_builder:slot4",  "demo:flow_builder:slot5",
    "demo:flow_builder:slot6",  "demo:flow_builder:slot7",
    "demo:flow_builder:slot8",  "demo:flow_builder:slot9",
    "demo:flow_builder:slot10", "demo:flow_builder:slot11",
    "demo:flow_builder:slot12", "demo:flow_builder:slot13",
    "demo:flow_builder:slot14", "demo:flow_builder:slot15",
];

// --- UTF-8 Safe Bounded Buffer, String Comparison & Formatting Helpers ---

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

fn buf40(src: const u8[:]) -> u8[..40] {
    var out: u8[..40] = [];
    let n = utf8_clip(src, 40);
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

fn format_fixed_f64(value: f64, decimals: i64) -> u8[..32] {
    var out: u8[..32] = [];
    let safe: f64 = if is_finite(value) { value } else { 0.0 };
    let dec = max(0, min(6, decimals));
    var scale: i64 = 1;
    var di: i64 = 0;
    while di < dec {
        scale *= 10;
        di += 1;
    }
    let neg = safe < 0.0;
    let av = if neg { -safe } else { safe };
    let scaled: i64 = floor(av * scale + 0.5) as i64;
    let whole: i64 = scaled / scale;
    let frac: i64 = scaled % scale;
    if neg && scaled > 0 {
        out.push('-');
    }
    var rev: u8[..24] = [];
    if whole == 0 {
        rev.push('0');
    } else {
        var tmp = whole;
        while tmp > 0 {
            rev.push(('0' + (tmp % 10)) as u8);
            tmp /= 10;
        }
    }
    var ri = rev.len - 1;
    while ri >= 0 {
        out.push(rev[ri]);
        ri -= 1;
    }
    if dec > 0 {
        out.push('.');
        var fdigits: u8[..8] = [];
        var ftmp = frac;
        var fi: i64 = 0;
        while fi < dec {
            fdigits.push(('0' + (ftmp % 10)) as u8);
            ftmp /= 10;
            fi += 1;
        }
        var fj = dec - 1;
        while fj >= 0 {
            out.push(fdigits[fj]);
            fj -= 1;
        }
    }
    out
}

fn format_secs_1(secs: f32) -> u8[..24] {
    let clamped: f64 = if is_finite(secs) && secs >= 0.0 { secs } else { 0.0 };
    let num = format_fixed_f64(clamped, 1);
    buf24(str(num, "s"))
}

fn is_zh_active(zh_flag: bool) -> bool {
    zh_flag || kui::ui_language() == kui::UiLanguage.Chinese
}

fn is_ui_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

// --- ElementId Helpers (matching pro_eid(&self.id, ...) in flow_builder.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn outer_eid(base: u64) -> u64 { eid_key(base, "flb-outer") }
fn canvas_eid(base: u64) -> u64 { eid_key(base, "canvas") }
fn run_btn_eid(base: u64) -> u64 { eid_key(base, "run-btn") }
fn run_btn_lbl_eid(base: u64) -> u64 { eid_key(base, "run-btn-lbl") }
fn step_count_eid(base: u64) -> u64 { eid_key(base, "step-count") }
fn undo_btn_eid(base: u64) -> u64 { eid_key(base, "undo-btn") }
fn add_trigger_eid(base: u64) -> u64 { eid_key(base, "add-trigger") }
fn toast_eid(base: u64) -> u64 { eid_key(base, "flb-toast") }
fn loading_eid(base: u64) -> u64 { eid_key(base, "flb-loading") }
fn empty_eid(base: u64) -> u64 { eid_key(base, "flb-empty") }

fn card_eid(base: u64, step_id: const u8[:]) -> u64 { eid_key(base, str("card-", step_id)) }
fn up_eid(base: u64, step_id: const u8[:]) -> u64 { eid_key(base, str("up-", step_id)) }
fn dn_eid(base: u64, step_id: const u8[:]) -> u64 { eid_key(base, str("dn-", step_id)) }
fn rm_eid(base: u64, step_id: const u8[:]) -> u64 { eid_key(base, str("rm-", step_id)) }
fn tools_pres_eid(base: u64, step_id: const u8[:]) -> u64 { eid_key(base, str("tools-pres-", step_id)) }
fn tools_bar_eid(base: u64, step_id: const u8[:]) -> u64 { eid_key(base, str("tools-bar-", step_id)) }
fn sbar_eid(base: u64, step_id: const u8[:]) -> u64 { eid_key(base, str("sbar-", step_id)) }
fn shim_eid(base: u64, step_id: const u8[:]) -> u64 { eid_key(base, str("shim-", step_id)) }
fn chk_eid(base: u64, key: const u8[:]) -> u64 { eid_key(base, str("chk-", key)) }
fn step_op_eid(base: u64, step_id: const u8[:]) -> u64 { eid_key(base, str("fstep-op-", step_id)) }
fn path_op_eid(base: u64, path_id: const u8[:]) -> u64 { eid_key(base, str("fpath-op-", path_id)) }
fn path_pill_eid(base: u64, path_id: const u8[:]) -> u64 { eid_key(base, str("fpath-pill-", path_id)) }
fn path_strike_eid(base: u64, path_id: const u8[:]) -> u64 { eid_key(base, str("fpath-strike-", path_id)) }

fn plus_eid(base: u64, slot_key: const u8[:]) -> u64 { eid_key(base, str("plus-", slot_key)) }
fn menu_eid(base: u64, slot_key: const u8[:]) -> u64 { eid_key(base, str("menu-", slot_key)) }
fn menu_pop_eid(base: u64, slot_key: const u8[:]) -> u64 { eid_key(base, str("menu-pop-", slot_key)) }
fn tpl_eid(base: u64, slot_key: const u8[:], t_idx: i64) -> u64 {
    eid_key(base, str("tpl-", slot_key, "-", t_idx))
}

// --- Public API Types (1:1 Rust Parity with flow_builder.rs) ---

// Functional category of a `FlowStep` in `FlowBuilder`.
enum FlowStepKind {
    Trigger,
    Action,
    Agent,
    Branch,
    Wait,
}

// Live or controlled test-run execution state of a `FlowStep` or `FlowBranchPath`.
enum FlowRunStatus {
    Idle,
    Running,
    Done,
    Failed,
    Skipped,
}

// One named conditional branch lane under a `FlowStepKind.Branch` step.
struct FlowBranchPath {
    id: u8[..40] = [],
    label: u8[..48] = [],
    has_label_zh: bool = false,
    label_zh: u8[..48] = [],
    steps_seq: i64 = -1,
}

// One workflow step node inside `FlowBuilder` (supports arbitrary nested `paths`).
struct FlowStep {
    id: u8[..40] = [],
    kind: FlowStepKind = FlowStepKind.Action,
    has_icon: bool = false,
    icon: u8[..24] = [],
    title: u8[..64] = [],
    has_title_zh: bool = false,
    title_zh: u8[..64] = [],
    has_detail: bool = false,
    detail: u8[..64] = [],
    has_detail_zh: bool = false,
    detail_zh: u8[..64] = [],
    has_note: bool = false,
    note: u8[..96] = [],
    has_note_zh: bool = false,
    note_zh: u8[..96] = [],
    duration_s: f32 = 0.9,
    paths: FlowBranchPath[..8] = [],
}

// Insertable step blueprint offered in the `+` connector menu.
struct FlowTemplate {
    kind: FlowStepKind = FlowStepKind.Action,
    icon: u8[..24] = [],
    title: u8[..64] = [],
    title_zh: u8[..64] = [],
    detail: u8[..64] = [],
    detail_zh: u8[..64] = [],
    note: u8[..96] = [],
    note_zh: u8[..96] = [],
}

// Location where a `+` connector button inserts a new step.
enum FlowInsertTarget {
    Root { index: i64 },
    Branch { branch_id: u8[..40], path_idx: i64, index: i64 },
}

// Typed events emitted by `FlowBuilder`.
enum FlowBuilderEvent {
    StepsChanged { step_count: i64, root_count: i64 },
    Select { has_step: bool, step_id: u8[..40] },
    TestRunStarted,
    TestRunStopped,
    TestRunCompleted,
    Undone,
}

// External controlled status entry (`id` -> `FlowRunStatus`).
struct FlowStatusEntry {
    id: u8[..40] = [],
    status: FlowRunStatus = FlowRunStatus.Idle,
}

// Persisted post-run result entry (`id` -> `(FlowRunStatus, duration_s)`).
struct FlowFinishedEntry {
    id: u8[..40] = [],
    status: FlowRunStatus = FlowRunStatus.Idle,
    duration_s: f32 = 0.0,
}

struct RunEntry {
    step_id: u8[..40] = [],
    title: u8[..64] = [],
    has_title_zh: bool = false,
    title_zh: u8[..64] = [],
    incoming_key: u8[..48] = [],
    has_branch_choice: bool = false,
    branch_id: u8[..40] = [],
    branch_path_idx: i64 = 0,
    start_s: f32 = 0.0,
    end_s: f32 = 0.0,
}

struct LiveRun {
    active: bool = false,
    started_at: f64 = 0.0,
    schedule: RunEntry[..48] = [],
    skipped_paths: u8[..40][..24] = [],
    skipped_steps: u8[..40][..48] = [],
    total_s: f32 = 0.4,
}

// Internal connector slot descriptor (maps deterministic key <-> FlowInsertTarget).
struct ConnectorSlot {
    key: u8[..64] = [],
    target: FlowInsertTarget = FlowInsertTarget.Root { index: 0 },
}

// --- Heap-Backed Tree & Multi-Level Undo Arena ---

struct FlowSeqRec {
    items: i64[..24] = [],
}

struct FlowUndoSnap {
    owner: u64 = 0,
    seq_id: i64 = -1,
    alive: bool = true,
}

root struct FlowArena {
    next_owner: u64 = 1,
    steps: FlowStep[>..] = [],
    seqs: FlowSeqRec[>..] = [],
    undo_snaps: FlowUndoSnap[>..] = [],
}

var g_arena: FlowArena = FlowArena {};

fn alloc_undo_owner() -> u64 {
    let oid = g_arena.next_owner;
    g_arena.next_owner += 1;
    oid
}

fn arena_alloc_empty_seq() -> i64 {
    let sid = g_arena.seqs.len;
    g_arena.seqs.push(FlowSeqRec {});
    sid
}

fn arena_push_step(step: FlowStep) -> i64 {
    let idx = g_arena.steps.len;
    g_arena.steps.push(step);
    idx
}

recursive fn clone_step_deep(step: const FlowStep&, depth: i64 = 0) -> FlowStep {
    var out = step;
    if depth >= MAX_TREE_DEPTH {
        var pi_clear: i64 = 0;
        while pi_clear < out.paths.len {
            out.paths[pi_clear].steps_seq = -1;
            pi_clear += 1;
        }
        return out;
    }
    var pi: i64 = 0;
    while pi < out.paths.len {
        let old_seq = out.paths[pi].steps_seq;
        if old_seq >= 0 && old_seq < g_arena.seqs.len {
            out.paths[pi].steps_seq = clone_seq_deep(old_seq, depth + 1);
        } else {
            out.paths[pi].steps_seq = -1;
        }
        pi += 1;
    }
    out
}

recursive fn clone_seq_deep(src_seq: i64, depth: i64 = 0) -> i64 {
    if src_seq < 0 || src_seq >= g_arena.seqs.len { return -1; }
    let src_items = g_arena.seqs[src_seq].items;
    let new_seq = arena_alloc_empty_seq();
    var idx: i64 = 0;
    while idx < src_items.len && g_arena.seqs[new_seq].items.len < MAX_SEQ_STEPS {
        let step_idx = src_items[idx];
        if step_idx >= 0 && step_idx < g_arena.steps.len {
            let copied = clone_step_deep(g_arena.steps[step_idx], depth);
            let new_step_idx = arena_push_step(copied);
            g_arena.seqs[new_seq].items.push(new_step_idx);
        }
        idx += 1;
    }
    new_seq
}

fn clone_slice_to_seq(src: const FlowStep[:], depth: i64 = 0) -> i64 {
    let new_seq = arena_alloc_empty_seq();
    var idx: i64 = 0;
    while idx < src.len && g_arena.seqs[new_seq].items.len < MAX_SEQ_STEPS {
        let copied = clone_step_deep(src[idx], depth);
        let new_step_idx = arena_push_step(copied);
        g_arena.seqs[new_seq].items.push(new_step_idx);
        idx += 1;
    }
    new_seq
}

fn restore_seq_to_root(seq_id: i64, out: FlowStep[..24]&) {
    out.resize(0);
    if seq_id < 0 || seq_id >= g_arena.seqs.len { return; }
    let items = g_arena.seqs[seq_id].items;
    var idx: i64 = 0;
    while idx < items.len && out.len < MAX_ROOT_STEPS {
        let s_idx = items[idx];
        if s_idx >= 0 && s_idx < g_arena.steps.len {
            out.push(clone_step_deep(g_arena.steps[s_idx], 0));
        }
        idx += 1;
    }
}

fn push_undo_snapshot(fb: FlowBuilder&) {
    if fb.undo_owner == 0 {
        fb.undo_owner = alloc_undo_owner();
    }
    let snap_seq = clone_slice_to_seq(fb.root_steps, 0);
    g_arena.undo_snaps.push(FlowUndoSnap {
        owner: fb.undo_owner,
        seq_id: snap_seq,
        alive: true,
    });
    fb.undo_count += 1;
}

fn clear_undo_for_owner(owner: u64) {
    if owner == 0 { return; }
    var idx: i64 = 0;
    while idx < g_arena.undo_snaps.len {
        if g_arena.undo_snaps[idx].owner == owner {
            g_arena.undo_snaps[idx].alive = false;
        }
        idx += 1;
    }
}

// --- Public Target Helpers ---

fn insert_root(index: i64) -> FlowInsertTarget {
    FlowInsertTarget.Root { index: index }
}

fn insert_branch(branch_id: const u8[:], path_idx: i64, index: i64) -> FlowInsertTarget {
    FlowInsertTarget.Branch {
        branch_id: buf40(branch_id),
        path_idx: path_idx,
        index: index,
    }
}

fn target_eq(a: FlowInsertTarget, b: FlowInsertTarget) -> bool {
    match a {
        Root ra => match b {
            Root rb => ra.index == rb.index,
            _ => false,
        },
        Branch ba => match b {
            Branch bb => bytes_eq(ba.branch_id, bb.branch_id) && ba.path_idx == bb.path_idx && ba.index == bb.index,
            _ => false,
        },
    }
}

// --- FlowBranchPath Constructors & Builders ---

fn branch_path_new(id: const u8[:], label: const u8[:]) -> FlowBranchPath {
    FlowBranchPath {
        id: buf40(id),
        label: buf48(label),
        has_label_zh: false,
        label_zh: [],
        steps_seq: -1,
    }
}

fn new(id: const u8[:], label: const u8[:]) -> FlowBranchPath {
    branch_path_new(id, label)
}

fn with_label_zh(bp: FlowBranchPath, label_zh: const u8[:]) -> FlowBranchPath {
    var out = bp;
    out.has_label_zh = label_zh.len > 0;
    out.label_zh = buf48(label_zh);
    out
}

fn with_steps(bp: FlowBranchPath, steps_in: const FlowStep[:]) -> FlowBranchPath {
    var out = bp;
    if steps_in.len > 0 {
        out.steps_seq = clone_slice_to_seq(steps_in, 0);
    } else {
        out.steps_seq = -1;
    }
    out
}

fn path_step_count(bp: const FlowBranchPath&) -> i64 {
    if bp.steps_seq < 0 || bp.steps_seq >= g_arena.seqs.len { return 0; }
    g_arena.seqs[bp.steps_seq].items.len
}

fn path_step_at(bp: const FlowBranchPath&, idx: i64) -> FlowStep {
    if bp.steps_seq < 0 || bp.steps_seq >= g_arena.seqs.len { return FlowStep {}; }
    let items = g_arena.seqs[bp.steps_seq].items;
    if idx < 0 || idx >= items.len { return FlowStep {}; }
    let s_idx = items[idx];
    if s_idx < 0 || s_idx >= g_arena.steps.len { return FlowStep {}; }
    g_arena.steps[s_idx]
}

fn steps(bp: const FlowBranchPath&) -> FlowStep[..24] {
    var out: FlowStep[..24] = [];
    if bp.steps_seq < 0 || bp.steps_seq >= g_arena.seqs.len { return out; }
    let items = g_arena.seqs[bp.steps_seq].items;
    var idx: i64 = 0;
    while idx < items.len && out.len < MAX_SEQ_STEPS {
        let s_idx = items[idx];
        if s_idx >= 0 && s_idx < g_arena.steps.len {
            out.push(g_arena.steps[s_idx]);
        }
        idx += 1;
    }
    out
}

fn path_display_label(bp: const FlowBranchPath&, ui: const kui_ui::Ui&) -> const u8[:] {
    if bp.has_label_zh {
        return kui::tr(ui, bp.label, bp.label_zh);
    }
    bp.label
}

// --- FlowStep Constructors & Builders ---

fn step_new(id: const u8[:], kind: FlowStepKind, title: const u8[:]) -> FlowStep {
    FlowStep {
        id: buf40(id),
        kind: kind,
        has_icon: false,
        icon: [],
        title: buf64(title),
        has_title_zh: false,
        title_zh: [],
        has_detail: false,
        detail: [],
        has_detail_zh: false,
        detail_zh: [],
        has_note: false,
        note: [],
        has_note_zh: false,
        note_zh: [],
        duration_s: 0.9,
        paths: [],
    }
}

fn new(id: const u8[:], kind: FlowStepKind, title: const u8[:]) -> FlowStep {
    step_new(id, kind, title)
}

fn with_title_zh(step: FlowStep, title_zh: const u8[:]) -> FlowStep {
    var out = step;
    out.has_title_zh = title_zh.len > 0;
    out.title_zh = buf64(title_zh);
    out
}

fn with_icon(step: FlowStep, icon: const u8[:]) -> FlowStep {
    var out = step;
    out.has_icon = icon.len > 0;
    out.icon = buf24(icon);
    out
}

fn with_detail(step: FlowStep, detail: const u8[:]) -> FlowStep {
    var out = step;
    out.has_detail = detail.len > 0;
    out.detail = buf64(detail);
    out
}

fn with_detail_zh(step: FlowStep, detail_zh: const u8[:]) -> FlowStep {
    var out = step;
    out.has_detail_zh = detail_zh.len > 0;
    out.detail_zh = buf64(detail_zh);
    out
}

fn with_note(step: FlowStep, note: const u8[:]) -> FlowStep {
    var out = step;
    out.has_note = note.len > 0;
    out.note = buf96(note);
    out
}

fn with_note_zh(step: FlowStep, note_zh: const u8[:]) -> FlowStep {
    var out = step;
    out.has_note_zh = note_zh.len > 0;
    out.note_zh = buf96(note_zh);
    out
}

fn with_duration_s(step: FlowStep, duration_s: f32) -> FlowStep {
    var out = step;
    out.duration_s = if is_finite(duration_s) { max(0.2, duration_s) } else { 0.9 };
    out
}

fn with_paths(step: FlowStep, paths_in: const FlowBranchPath[:]) -> FlowStep {
    var out = step;
    out.paths.resize(0);
    var idx: i64 = 0;
    while idx < paths_in.len && out.paths.len < MAX_BRANCH_PATHS {
        var bp = paths_in[idx];
        if bp.steps_seq >= 0 && bp.steps_seq < g_arena.seqs.len {
            bp.steps_seq = clone_seq_deep(bp.steps_seq, 0);
        }
        out.paths.push(bp);
        idx += 1;
    }
    out
}

fn step_display_title_zh(step: const FlowStep&, zh: bool) -> const u8[:] {
    if step.has_title_zh && zh { return step.title_zh; }
    step.title
}

fn step_display_title(step: const FlowStep&, ui: const kui_ui::Ui&) -> const u8[:] {
    step_display_title_zh(step, is_ui_zh(ui))
}

fn step_display_detail(step: const FlowStep&, ui: const kui_ui::Ui&) -> const u8[:] {
    if !step.has_detail { return ""; }
    if step.has_detail_zh {
        return kui::tr(ui, step.detail, step.detail_zh);
    }
    step.detail
}

fn step_display_note(step: const FlowStep&, ui: const kui_ui::Ui&) -> const u8[:] {
    if !step.has_note { return kui::tr(ui, "Configured step", "已配置步骤"); }
    if step.has_note_zh {
        return kui::tr(ui, step.note, step.note_zh);
    }
    step.note
}

// --- FlowTemplate & FlowStatusEntry Constructors ---

fn template_new(
    kind: FlowStepKind,
    icon: const u8[:],
    title: const u8[:],
    title_zh: const u8[:],
    detail: const u8[:],
    detail_zh: const u8[:],
    note: const u8[:],
    note_zh: const u8[:],
) -> FlowTemplate {
    FlowTemplate {
        kind: kind,
        icon: buf24(icon),
        title: buf64(title),
        title_zh: buf64(title_zh),
        detail: buf64(detail),
        detail_zh: buf64(detail_zh),
        note: buf96(note),
        note_zh: buf96(note_zh),
    }
}

fn status_entry_new(id: const u8[:], status: FlowRunStatus) -> FlowStatusEntry {
    FlowStatusEntry {
        id: buf40(id),
        status: status,
    }
}

// --- Recursive Tree Traversal & Mutation Algorithms (1:1 with flow_builder.rs) ---

recursive fn count_flow_steps_seq(seq_id: i64, depth: i64 = 0) -> i64 {
    if seq_id < 0 || seq_id >= g_arena.seqs.len || depth > MAX_TREE_DEPTH { return 0; }
    let items = g_arena.seqs[seq_id].items;
    var total: i64 = 0;
    var idx: i64 = 0;
    while idx < items.len {
        let s_idx = items[idx];
        if s_idx >= 0 && s_idx < g_arena.steps.len {
            total += 1;
            let st = g_arena.steps[s_idx];
            var pi: i64 = 0;
            while pi < st.paths.len {
                total += count_flow_steps_seq(st.paths[pi].steps_seq, depth + 1);
                pi += 1;
            }
        }
        idx += 1;
    }
    total
}

// Count every step recursively across root steps and nested branch paths.
fn count_flow_steps(steps_in: const FlowStep[:]) -> i64 {
    var total: i64 = 0;
    var idx: i64 = 0;
    while idx < steps_in.len {
        total += 1;
        let st = steps_in[idx];
        var pi: i64 = 0;
        while pi < st.paths.len {
            total += count_flow_steps_seq(st.paths[pi].steps_seq, 1);
            pi += 1;
        }
        idx += 1;
    }
    total
}

recursive fn flatten_seq_ids(seq_id: i64, out: u8[..40][..64]&, depth: i64 = 0) {
    if seq_id < 0 || seq_id >= g_arena.seqs.len || depth > MAX_TREE_DEPTH { return; }
    let items = g_arena.seqs[seq_id].items;
    var idx: i64 = 0;
    while idx < items.len && out.len < 64 {
        let s_idx = items[idx];
        if s_idx >= 0 && s_idx < g_arena.steps.len {
            let st = g_arena.steps[s_idx];
            out.push(st.id);
            var pi: i64 = 0;
            while pi < st.paths.len {
                flatten_seq_ids(st.paths[pi].steps_seq, out, depth + 1);
                pi += 1;
            }
        }
        idx += 1;
    }
}

fn flatten_step_ids(steps_in: const FlowStep[:], out: u8[..40][..64]&) {
    var idx: i64 = 0;
    while idx < steps_in.len && out.len < 64 {
        let st = steps_in[idx];
        out.push(st.id);
        var pi: i64 = 0;
        while pi < st.paths.len {
            flatten_seq_ids(st.paths[pi].steps_seq, out, 1);
            pi += 1;
        }
        idx += 1;
    }
}

recursive fn collect_skipped_seq(seq_id: i64, out: u8[..40][..48]&, depth: i64 = 0) {
    if seq_id < 0 || seq_id >= g_arena.seqs.len || depth > MAX_TREE_DEPTH { return; }
    let items = g_arena.seqs[seq_id].items;
    var idx: i64 = 0;
    while idx < items.len && out.len < 48 {
        let s_idx = items[idx];
        if s_idx >= 0 && s_idx < g_arena.steps.len {
            let st = g_arena.steps[s_idx];
            out.push(st.id);
            var pi: i64 = 0;
            while pi < st.paths.len && out.len < 48 {
                out.push(st.paths[pi].id);
                collect_skipped_seq(st.paths[pi].steps_seq, out, depth + 1);
                pi += 1;
            }
        }
        idx += 1;
    }
}

recursive fn collect_all_path_ids_seq(seq_id: i64, out: u8[..40][..32]&, depth: i64 = 0) {
    if seq_id < 0 || seq_id >= g_arena.seqs.len || depth > MAX_TREE_DEPTH { return; }
    let items = g_arena.seqs[seq_id].items;
    var idx: i64 = 0;
    while idx < items.len && out.len < 32 {
        let s_idx = items[idx];
        if s_idx >= 0 && s_idx < g_arena.steps.len {
            let st = g_arena.steps[s_idx];
            var pi: i64 = 0;
            while pi < st.paths.len && out.len < 32 {
                out.push(st.paths[pi].id);
                collect_all_path_ids_seq(st.paths[pi].steps_seq, out, depth + 1);
                pi += 1;
            }
        }
        idx += 1;
    }
}

fn collect_all_path_ids(steps_in: const FlowStep[:], out: u8[..40][..32]&) {
    var idx: i64 = 0;
    while idx < steps_in.len && out.len < 32 {
        let st = steps_in[idx];
        var pi: i64 = 0;
        while pi < st.paths.len && out.len < 32 {
            out.push(st.paths[pi].id);
            collect_all_path_ids_seq(st.paths[pi].steps_seq, out, 1);
            pi += 1;
        }
        idx += 1;
    }
}

fn id_set_contains(list: const u8[..40][:], needle: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < list.len {
        if bytes_eq(list[idx], needle) { return true; }
        idx += 1;
    }
    false
}

fn id_set_add_64(list: u8[..40][..64]&, id: const u8[:]) {
    if id.len == 0 || id_set_contains(list, id) || list.len >= 64 { return; }
    list.push(buf40(id));
}

fn id_set_add_32(list: u8[..40][..32]&, id: const u8[:]) {
    if id.len == 0 || id_set_contains(list, id) || list.len >= 32 { return; }
    list.push(buf40(id));
}

fn light_branch_children(step: const FlowStep&, lit_steps: u8[..40][..64]&, lit_paths: u8[..40][..32]&) {
    if step.kind != FlowStepKind.Branch { return; }
    var pi: i64 = 0;
    while pi < step.paths.len {
        let bp = step.paths[pi];
        id_set_add_32(lit_paths, bp.id);
        if bp.steps_seq >= 0 && bp.steps_seq < g_arena.seqs.len {
            let items = g_arena.seqs[bp.steps_seq].items;
            if items.len > 0 {
                let first_idx = items[0];
                if first_idx >= 0 && first_idx < g_arena.steps.len {
                    id_set_add_64(lit_steps, g_arena.steps[first_idx].id);
                }
            }
        }
        pi += 1;
    }
}

recursive fn search_branch_seq(
    seq_id: i64,
    focus_id: const u8[:],
    lit_steps: u8[..40][..64]&,
    lit_paths: u8[..40][..32]&,
    depth: i64 = 0,
) -> bool {
    if seq_id < 0 || seq_id >= g_arena.seqs.len || depth > MAX_TREE_DEPTH { return false; }
    let items = g_arena.seqs[seq_id].items;
    var idx: i64 = 0;
    while idx < items.len {
        let s_idx = items[idx];
        if s_idx >= 0 && s_idx < g_arena.steps.len {
            let st = g_arena.steps[s_idx];
            if bytes_eq(st.id, focus_id) {
                var si: i64 = 0;
                while si < items.len {
                    let ti = items[si];
                    if ti >= 0 && ti < g_arena.steps.len {
                        id_set_add_64(lit_steps, g_arena.steps[ti].id);
                    }
                    si += 1;
                }
                light_branch_children(st, lit_steps, lit_paths);
                return true;
            }
            var pi: i64 = 0;
            while pi < st.paths.len {
                let bp = st.paths[pi];
                if search_branch_seq(bp.steps_seq, focus_id, lit_steps, lit_paths, depth + 1) {
                    id_set_add_32(lit_paths, bp.id);
                    var ti: i64 = 0;
                    while ti <= idx {
                        let trunk_idx = items[ti];
                        if trunk_idx >= 0 && trunk_idx < g_arena.steps.len {
                            id_set_add_64(lit_steps, g_arena.steps[trunk_idx].id);
                        }
                        ti += 1;
                    }
                    return true;
                }
                pi += 1;
            }
        }
        idx += 1;
    }
    false
}

// Compute connected spotlight sets for hover/selection dimming (1:1 Rust `collect_flow_spotlight`).
fn collect_flow_spotlight(
    steps_in: const FlowStep[:],
    focus_id: const u8[:],
    lit_steps: u8[..40][..64]&,
    lit_paths: u8[..40][..32]&,
) {
    lit_steps.resize(0);
    lit_paths.resize(0);
    if focus_id.len == 0 { return; }

    var pos: i64 = -1;
    var idx: i64 = 0;
    while idx < steps_in.len {
        if bytes_eq(steps_in[idx].id, focus_id) {
            pos = idx;
            break;
        }
        idx += 1;
    }
    if pos >= 0 {
        id_set_add_64(lit_steps, steps_in[pos].id);
        if pos > 0 { id_set_add_64(lit_steps, steps_in[pos - 1].id); }
        if pos + 1 < steps_in.len { id_set_add_64(lit_steps, steps_in[pos + 1].id); }
        light_branch_children(steps_in[pos], lit_steps, lit_paths);
        return;
    }

    var ri: i64 = 0;
    while ri < steps_in.len {
        let st = steps_in[ri];
        var pi: i64 = 0;
        while pi < st.paths.len {
            let bp = st.paths[pi];
            if search_branch_seq(bp.steps_seq, focus_id, lit_steps, lit_paths, 1) {
                id_set_add_32(lit_paths, bp.id);
                var ti: i64 = 0;
                while ti <= ri {
                    id_set_add_64(lit_steps, steps_in[ti].id);
                    ti += 1;
                }
                return;
            }
            pi += 1;
        }
        ri += 1;
    }
}

recursive fn build_run_schedule_seq(
    seq_id: i64,
    t_cursor: f32&,
    schedule: RunEntry[..48]&,
    skipped_paths: u8[..40][..24]&,
    skipped_steps: u8[..40][..48]&,
    depth: i64 = 0,
) {
    if seq_id < 0 || seq_id >= g_arena.seqs.len || depth > MAX_TREE_DEPTH { return; }
    let items = g_arena.seqs[seq_id].items;
    var idx: i64 = 0;
    while idx < items.len && schedule.len < MAX_RUN_ENTRIES {
        let s_idx = items[idx];
        if s_idx >= 0 && s_idx < g_arena.steps.len {
            let st = g_arena.steps[s_idx];
            let start_s = t_cursor + 0.34;
            let dur = max(0.35, st.duration_s);
            let end_s = start_s + dur;
            let has_bc = st.kind == FlowStepKind.Branch && st.paths.len > 0;
            schedule.push(RunEntry {
                step_id: st.id,
                title: st.title,
                has_title_zh: st.has_title_zh,
                title_zh: st.title_zh,
                incoming_key: buf48(str("in:", st.id)),
                has_branch_choice: has_bc,
                branch_id: if has_bc { st.id } else { buf40("") },
                branch_path_idx: 0,
                start_s: start_s,
                end_s: end_s,
            });
            t_cursor = end_s;

            if has_bc {
                var pi: i64 = 0;
                while pi < st.paths.len {
                    let bp = st.paths[pi];
                    if pi == 0 {
                        build_run_schedule_seq(bp.steps_seq, t_cursor, schedule, skipped_paths, skipped_steps, depth + 1);
                    } else {
                        if skipped_paths.len < 24 { skipped_paths.push(bp.id); }
                        collect_skipped_seq(bp.steps_seq, skipped_steps, depth + 1);
                    }
                    pi += 1;
                }
            }
        }
        idx += 1;
    }
}

fn build_run_schedule(
    steps_in: const FlowStep[:],
    t_cursor: f32&,
    schedule: RunEntry[..48]&,
    skipped_paths: u8[..40][..24]&,
    skipped_steps: u8[..40][..48]&,
) {
    var idx: i64 = 0;
    while idx < steps_in.len && schedule.len < MAX_RUN_ENTRIES {
        let st = steps_in[idx];
        let transit: f32 = if idx == 0 { 0.0 } else { 0.34 };
        let start_s = t_cursor + transit;
        let dur = max(0.35, st.duration_s);
        let end_s = start_s + dur;
        let has_bc = st.kind == FlowStepKind.Branch && st.paths.len > 0;
        schedule.push(RunEntry {
            step_id: st.id,
            title: st.title,
            has_title_zh: st.has_title_zh,
            title_zh: st.title_zh,
            incoming_key: buf48(str("in:", st.id)),
            has_branch_choice: has_bc,
            branch_id: if has_bc { st.id } else { buf40("") },
            branch_path_idx: 0,
            start_s: start_s,
            end_s: end_s,
        });
        t_cursor = end_s;

        if has_bc {
            var pi: i64 = 0;
            while pi < st.paths.len {
                let bp = st.paths[pi];
                if pi == 0 {
                    build_run_schedule_seq(bp.steps_seq, t_cursor, schedule, skipped_paths, skipped_steps, 1);
                } else {
                    if skipped_paths.len < 24 { skipped_paths.push(bp.id); }
                    collect_skipped_seq(bp.steps_seq, skipped_steps, 1);
                }
                pi += 1;
            }
        }
        idx += 1;
    }
}

fn insert_i64_at(arr: i64[..24]&, pos: i64, val: i64) {
    if arr.len >= MAX_SEQ_STEPS { return; }
    let p = max(0, min(pos, arr.len));
    arr.push(val);
    var k = arr.len - 1;
    while k > p {
        arr[k] = arr[k - 1];
        k -= 1;
    }
    arr[p] = val;
}

fn remove_i64_at(arr: i64[..24]&, pos: i64) -> i64 {
    if pos < 0 || pos >= arr.len { return -1; }
    let val = arr[pos];
    var k = pos;
    while k + 1 < arr.len {
        arr[k] = arr[k + 1];
        k += 1;
    }
    arr.resize(arr.len - 1);
    val
}

fn insert_step_root_at(arr: FlowStep[..24]&, pos: i64, step: FlowStep) {
    if arr.len >= MAX_ROOT_STEPS { return; }
    let p = max(0, min(pos, arr.len));
    arr.push(step);
    var k = arr.len - 1;
    while k > p {
        arr[k] = arr[k - 1];
        k -= 1;
    }
    arr[p] = step;
}

fn remove_step_root_at(arr: FlowStep[..24]&, pos: i64) -> FlowStep {
    if pos < 0 || pos >= arr.len { return FlowStep {}; }
    let removed = arr[pos];
    var k = pos;
    while k + 1 < arr.len {
        arr[k] = arr[k + 1];
        k += 1;
    }
    arr.resize(arr.len - 1);
    removed
}

recursive fn insert_in_branch_seq(
    seq_id: i64,
    branch_id: const u8[:],
    path_idx: i64,
    insert_index: i64,
    new_step: const FlowStep&,
    depth: i64 = 0,
) -> bool {
    if seq_id < 0 || seq_id >= g_arena.seqs.len || depth > MAX_TREE_DEPTH { return false; }
    let items = g_arena.seqs[seq_id].items;
    var idx: i64 = 0;
    while idx < items.len {
        let s_idx = items[idx];
        if s_idx >= 0 && s_idx < g_arena.steps.len {
            if bytes_eq(g_arena.steps[s_idx].id, branch_id) {
                if path_idx >= 0 && path_idx < g_arena.steps[s_idx].paths.len {
                    var target_seq = g_arena.steps[s_idx].paths[path_idx].steps_seq;
                    if target_seq < 0 || target_seq >= g_arena.seqs.len {
                        target_seq = arena_alloc_empty_seq();
                        g_arena.steps[s_idx].paths[path_idx].steps_seq = target_seq;
                    }
                    let copied = clone_step_deep(new_step, 0);
                    let new_s_idx = arena_push_step(copied);
                    insert_i64_at(g_arena.seqs[target_seq].items, insert_index, new_s_idx);
                    return true;
                }
                return false;
            }
            let p_len = g_arena.steps[s_idx].paths.len;
            var pi: i64 = 0;
            while pi < p_len {
                let child_seq = g_arena.steps[s_idx].paths[pi].steps_seq;
                if insert_in_branch_seq(child_seq, branch_id, path_idx, insert_index, new_step, depth + 1) {
                    return true;
                }
                pi += 1;
            }
        }
        idx += 1;
    }
    false
}

fn insert_in_branch_root(
    steps_mut: FlowStep[..24]&,
    branch_id: const u8[:],
    path_idx: i64,
    insert_index: i64,
    new_step: const FlowStep&,
) -> bool {
    var idx: i64 = 0;
    while idx < steps_mut.len {
        if bytes_eq(steps_mut[idx].id, branch_id) {
            if path_idx >= 0 && path_idx < steps_mut[idx].paths.len {
                var target_seq = steps_mut[idx].paths[path_idx].steps_seq;
                if target_seq < 0 || target_seq >= g_arena.seqs.len {
                    target_seq = arena_alloc_empty_seq();
                    steps_mut[idx].paths[path_idx].steps_seq = target_seq;
                }
                let copied = clone_step_deep(new_step, 0);
                let new_s_idx = arena_push_step(copied);
                insert_i64_at(g_arena.seqs[target_seq].items, insert_index, new_s_idx);
                return true;
            }
            return false;
        }
        var pi: i64 = 0;
        while pi < steps_mut[idx].paths.len {
            if insert_in_branch_seq(steps_mut[idx].paths[pi].steps_seq, branch_id, path_idx, insert_index, new_step, 1) {
                return true;
            }
            pi += 1;
        }
        idx += 1;
    }
    false
}

recursive fn remove_from_seq(seq_id: i64, target_id: const u8[:], zh: bool, depth: i64 = 0) -> bool, u8[..64] {
    if seq_id < 0 || seq_id >= g_arena.seqs.len || depth > MAX_TREE_DEPTH { return false, buf64(""); }
    var pos: i64 = -1;
    var idx: i64 = 0;
    while idx < g_arena.seqs[seq_id].items.len {
        let s_idx = g_arena.seqs[seq_id].items[idx];
        if s_idx >= 0 && s_idx < g_arena.steps.len && bytes_eq(g_arena.steps[s_idx].id, target_id) {
            pos = idx;
            break;
        }
        idx += 1;
    }
    if pos >= 0 {
        let rem_idx = remove_i64_at(g_arena.seqs[seq_id].items, pos);
        let removed = g_arena.steps[rem_idx];
        let title = buf64(step_display_title_zh(removed, zh));
        if removed.kind == FlowStepKind.Branch && removed.paths.len > 0 {
            let first_seq = removed.paths[0].steps_seq;
            if first_seq >= 0 && first_seq < g_arena.seqs.len {
                let lifted = g_arena.seqs[first_seq].items;
                var off: i64 = 0;
                while off < lifted.len {
                    insert_i64_at(g_arena.seqs[seq_id].items, pos + off, lifted[off]);
                    off += 1;
                }
            }
        }
        return true, title;
    }
    let items_copy = g_arena.seqs[seq_id].items;
    var si: i64 = 0;
    while si < items_copy.len {
        let s_idx = items_copy[si];
        if s_idx >= 0 && s_idx < g_arena.steps.len {
            let p_len = g_arena.steps[s_idx].paths.len;
            var pi: i64 = 0;
            while pi < p_len {
                let ok, title = remove_from_seq(g_arena.steps[s_idx].paths[pi].steps_seq, target_id, zh, depth + 1);
                if ok { return true, title; }
                pi += 1;
            }
        }
        si += 1;
    }
    return false, buf64("");
}

fn remove_from_root(steps_mut: FlowStep[..24]&, target_id: const u8[:], zh: bool) -> bool, u8[..64] {
    var pos: i64 = -1;
    var idx: i64 = 0;
    while idx < steps_mut.len {
        if bytes_eq(steps_mut[idx].id, target_id) {
            pos = idx;
            break;
        }
        idx += 1;
    }
    if pos >= 0 {
        let removed = remove_step_root_at(steps_mut, pos);
        let title = buf64(step_display_title_zh(removed, zh));
        if removed.kind == FlowStepKind.Branch && removed.paths.len > 0 {
            let first_seq = removed.paths[0].steps_seq;
            if first_seq >= 0 && first_seq < g_arena.seqs.len {
                let lifted = g_arena.seqs[first_seq].items;
                var off: i64 = 0;
                while off < lifted.len {
                    let child_idx = lifted[off];
                    if child_idx >= 0 && child_idx < g_arena.steps.len {
                        insert_step_root_at(steps_mut, pos + off, g_arena.steps[child_idx]);
                    }
                    off += 1;
                }
            }
        }
        return true, title;
    }
    var si: i64 = 0;
    while si < steps_mut.len {
        var pi: i64 = 0;
        while pi < steps_mut[si].paths.len {
            let ok, title = remove_from_seq(steps_mut[si].paths[pi].steps_seq, target_id, zh, 1);
            if ok { return true, title; }
            pi += 1;
        }
        si += 1;
    }
    return false, buf64("");
}

recursive fn move_in_seq(seq_id: i64, target_id: const u8[:], delta: i64, depth: i64 = 0) -> bool {
    if seq_id < 0 || seq_id >= g_arena.seqs.len || depth > MAX_TREE_DEPTH { return false; }
    let len = g_arena.seqs[seq_id].items.len;
    var pos: i64 = -1;
    var idx: i64 = 0;
    while idx < len {
        let s_idx = g_arena.seqs[seq_id].items[idx];
        if s_idx >= 0 && s_idx < g_arena.steps.len && bytes_eq(g_arena.steps[s_idx].id, target_id) {
            pos = idx;
            break;
        }
        idx += 1;
    }
    if pos >= 0 {
        let next = pos + delta;
        if next < 0 || next >= len { return false; }
        let tmp = g_arena.seqs[seq_id].items[pos];
        g_arena.seqs[seq_id].items[pos] = g_arena.seqs[seq_id].items[next];
        g_arena.seqs[seq_id].items[next] = tmp;
        return true;
    }
    let items_copy = g_arena.seqs[seq_id].items;
    var si: i64 = 0;
    while si < items_copy.len {
        let s_idx = items_copy[si];
        if s_idx >= 0 && s_idx < g_arena.steps.len {
            let p_len = g_arena.steps[s_idx].paths.len;
            var pi: i64 = 0;
            while pi < p_len {
                if move_in_seq(g_arena.steps[s_idx].paths[pi].steps_seq, target_id, delta, depth + 1) {
                    return true;
                }
                pi += 1;
            }
        }
        si += 1;
    }
    false
}

fn move_in_root(steps_mut: FlowStep[..24]&, target_id: const u8[:], delta: i64) -> bool {
    var pos: i64 = -1;
    var idx: i64 = 0;
    while idx < steps_mut.len {
        if bytes_eq(steps_mut[idx].id, target_id) {
            pos = idx;
            break;
        }
        idx += 1;
    }
    if pos >= 0 {
        if pos == 0 { return false; }
        let min_idx: i64 = if steps_mut.len > 0 && steps_mut[0].kind == FlowStepKind.Trigger { 1 } else { 0 };
        let next = pos + delta;
        if next < min_idx || next >= steps_mut.len { return false; }
        let tmp = steps_mut[pos];
        steps_mut[pos] = steps_mut[next];
        steps_mut[next] = tmp;
        return true;
    }
    var si: i64 = 0;
    while si < steps_mut.len {
        var pi: i64 = 0;
        while pi < steps_mut[si].paths.len {
            if move_in_seq(steps_mut[si].paths[pi].steps_seq, target_id, delta, 1) {
                return true;
            }
            pi += 1;
        }
        si += 1;
    }
    false
}

recursive fn collect_slots_seq(
    seq_id: i64,
    branch_id: const u8[:],
    path_idx: i64,
    out: ConnectorSlot[..64]&,
    depth: i64 = 0,
) {
    if depth > MAX_TREE_DEPTH || out.len >= MAX_SLOTS { return; }
    // Lead '+' connector at start of branch lane
    out.push(ConnectorSlot {
        key: buf64(str("bstart-", branch_id, "-", path_idx)),
        target: insert_branch(branch_id, path_idx, 0),
    });
    if seq_id < 0 || seq_id >= g_arena.seqs.len {
        // Empty branch lane also gets a tail '+' connector (matching Rust render_sequence!)
        if out.len < MAX_SLOTS {
            out.push(ConnectorSlot {
                key: buf64(str("btail-", branch_id, "-", path_idx)),
                target: insert_branch(branch_id, path_idx, 0),
            });
        }
        return;
    }
    let items = g_arena.seqs[seq_id].items;
    var idx: i64 = 0;
    var last_is_branch = false;
    while idx < items.len && out.len < MAX_SLOTS {
        if idx > 0 {
            out.push(ConnectorSlot {
                key: buf64(str("br-", branch_id, "-", path_idx, "-", idx)),
                target: insert_branch(branch_id, path_idx, idx),
            });
        }
        let s_idx = items[idx];
        if s_idx >= 0 && s_idx < g_arena.steps.len {
            let st = g_arena.steps[s_idx];
            last_is_branch = st.kind == FlowStepKind.Branch;
            if st.kind == FlowStepKind.Branch && st.paths.len > 0 {
                var pi: i64 = 0;
                while pi < st.paths.len {
                    collect_slots_seq(st.paths[pi].steps_seq, st.id, pi, out, depth + 1);
                    pi += 1;
                }
            }
        }
        idx += 1;
    }
    if !last_is_branch && out.len < MAX_SLOTS {
        out.push(ConnectorSlot {
            key: buf64(str("btail-", branch_id, "-", path_idx)),
            target: insert_branch(branch_id, path_idx, items.len),
        });
    }
}

fn collect_connector_slots(steps_in: const FlowStep[:], out: ConnectorSlot[..64]&) {
    out.resize(0);
    if steps_in.len == 0 { return; }
    var idx: i64 = 0;
    while idx < steps_in.len && out.len < MAX_SLOTS {
        if idx > 0 {
            out.push(ConnectorSlot {
                key: buf64(str("root-", idx)),
                target: insert_root(idx),
            });
        }
        let st = steps_in[idx];
        if st.kind == FlowStepKind.Branch && st.paths.len > 0 {
            var pi: i64 = 0;
            while pi < st.paths.len {
                collect_slots_seq(st.paths[pi].steps_seq, st.id, pi, out, 1);
                pi += 1;
            }
        }
        idx += 1;
    }
    let ends_branch = steps_in[steps_in.len - 1].kind == FlowStepKind.Branch;
    if !ends_branch && out.len < MAX_SLOTS {
        out.push(ConnectorSlot {
            key: buf64("root-tail"),
            target: insert_root(steps_in.len),
        });
    }
}

fn find_slot_key_for_target(slots: const ConnectorSlot[:], target: FlowInsertTarget) -> u8[..64] {
    var idx: i64 = 0;
    while idx < slots.len {
        if target_eq(slots[idx].target, target) {
            return slots[idx].key;
        }
        idx += 1;
    }
    buf64("")
}

// --- Default Onboarding Workflow & Templates (100% Verbatim Rust Copy) ---

fn default_onboarding_steps() -> FlowStep[..24] {
    var ent_steps: FlowStep[..4] = [];
    ent_steps.push(
        step_new("crm-deal", FlowStepKind.Action, "Create CRM deal")
            .with_title_zh("创建 CRM 商机")
            .with_icon("hubspot")
            .with_detail("HubSpot · Enterprise pipeline")
            .with_detail_zh("HubSpot · 企业销售漏斗")
            .with_note("Opens deal with enriched headcount")
            .with_note_zh("附带团队规模与行业数据创建商机")
            .with_duration_s(0.7),
    );
    ent_steps.push(
        step_new("slack-ae", FlowStepKind.Action, "Notify account exec")
            .with_title_zh("通知客户经理")
            .with_icon("slack")
            .with_detail("Slack · #enterprise-signups")
            .with_detail_zh("Slack · #enterprise-signups")
            .with_note("Posts company brief and booking link")
            .with_note_zh("发送客户简报与会议预约链接")
            .with_duration_s(0.6),
    );

    var ss_steps: FlowStep[..4] = [];
    ss_steps.push(
        step_new("welcome-mail", FlowStepKind.Action, "Send welcome email")
            .with_title_zh("发送欢迎邮件")
            .with_icon("gmail")
            .with_detail("Gmail · personalized note")
            .with_detail_zh("Gmail · 个性化欢迎信")
            .with_note("A personal welcome written from research")
            .with_note_zh("结合调研摘要生成定制欢迎邮件")
            .with_duration_s(0.7),
    );
    ss_steps.push(
        step_new("wait-2d", FlowStepKind.Wait, "Wait 2 days")
            .with_title_zh("等待 2 天")
            .with_icon("wait")
            .with_detail("Delay · check workspace activity")
            .with_detail_zh("延时 · 检查工作区活跃度")
            .with_note("Pauses until initial trial session")
            .with_note_zh("等待用户完成首次试用操作")
            .with_duration_s(0.5),
    );
    ss_steps.push(
        step_new("quickstart", FlowStepKind.Action, "Send quickstart tips")
            .with_title_zh("发送快速上手指南")
            .with_icon("gmail")
            .with_detail("Gmail · activation guide")
            .with_detail_zh("Gmail · 激活引导")
            .with_note("Shares tailored templates for their stack")
            .with_note_zh("推送匹配其技术栈的模板")
            .with_duration_s(0.6),
    );

    var paths: FlowBranchPath[..2] = [];
    paths.push(branch_path_new("enterprise", "Enterprise").with_label_zh("企业客户").with_steps(ent_steps));
    paths.push(branch_path_new("self-serve", "Self-serve").with_label_zh("自助团队").with_steps(ss_steps));

    var out: FlowStep[..24] = [];
    out.push(
        step_new("signup", FlowStepKind.Trigger, "New signup")
            .with_title_zh("新用户注册")
            .with_icon("form")
            .with_detail("Signup form")
            .with_detail_zh("官网注册表单")
            .with_note("Someone signs up on the website")
            .with_note_zh("访客在产品官网提交注册信息")
            .with_duration_s(0.6),
    );
    out.push(
        step_new("research", FlowStepKind.Agent, "Research the company")
            .with_title_zh("调研企业背景")
            .with_icon("research-agent")
            .with_detail("Claude · web search")
            .with_detail_zh("Claude · 联网检索")
            .with_note("Reads their site, finds size and industry")
            .with_note_zh("读取官网，识别团队规模与所属行业")
            .with_duration_s(1.2),
    );
    out.push(
        step_new("company-size", FlowStepKind.Branch, "Company size")
            .with_title_zh("判断企业规模")
            .with_icon("branch")
            .with_detail("employees > 200")
            .with_detail_zh("员工人数 > 200")
            .with_note("Goes on as Enterprise or Self-serve")
            .with_note_zh("按企业大客户或自助团队分流")
            .with_duration_s(0.5)
            .with_paths(paths),
    );
    out
}

fn default_templates() -> FlowTemplate[..12] {
    var out: FlowTemplate[..12] = [];
    out.push(template_new(
        FlowStepKind.Agent,
        "enrich-agent",
        "AI research step",
        "AI 联网调研步骤",
        "Claude · web & docs",
        "Claude · 网页与文档检索",
        "Summarizes account signals and intent",
        "归纳客户意图与关键业务信号",
    ));
    out.push(template_new(
        FlowStepKind.Action,
        "slack",
        "Send Slack message",
        "发送 Slack 通知",
        "Slack · #growth-feed",
        "Slack · #growth-feed",
        "Posts formatted summary to channel",
        "向指定频道发送结构化摘要",
    ));
    out.push(template_new(
        FlowStepKind.Action,
        "gmail",
        "Send email",
        "发送电子邮件",
        "Gmail · automated follow-up",
        "Gmail · 自动跟进邮件",
        "Delivers personalized follow-up note",
        "发送个性化跟进邮件",
    ));
    out.push(template_new(
        FlowStepKind.Wait,
        "wait",
        "Wait 24 hours",
        "等待 24 小时",
        "Delay · business hours",
        "延时 · 工作日窗口",
        "Holds until the next workday window",
        "暂停至下一个工作日时间窗",
    ));
    out.push(template_new(
        FlowStepKind.Branch,
        "branch",
        "If / else condition",
        "If / else 条件分支",
        "Split into True / Else paths",
        "拆分为双命名路径",
        "Routes execution based on rule match",
        "根据条件表达式分流执行路径",
    ));
    out
}

// --- FlowBuilder Component Struct ---

struct FlowBuilder {
    id_buf: u8[..48] = [],
    name: u8[..64] = [],
    name_zh: u8[..64] = [],
    root_steps: FlowStep[..24] = [],
    templates: FlowTemplate[..12] = [],
    controlled_status: FlowStatusEntry[..48] = [],
    last_finished_status: FlowFinishedEntry[..48] = [],
    live_run: LiveRun = LiveRun {},
    has_selected: bool = false,
    selected_id: u8[..40] = [],
    has_hovered: bool = false,
    hovered_id: u8[..40] = [],
    has_open_menu: bool = false,
    open_menu: FlowInsertTarget = FlowInsertTarget.Root { index: 0 },
    has_last_open_menu: bool = false,
    last_open_menu: FlowInsertTarget = FlowInsertTarget.Root { index: 0 },
    last_open_menu_key: u8[..64] = [],
    undo_owner: u64 = 0,
    undo_count: i64 = 0,
    toast_msg: u8[..160] = [],
    toast_timer: kui::ProToastTimer = kui::ProToastTimer {},
    next_seq: i64 = 100,
    canvas_height: f32 = DEFAULT_CANVAS_H,
    started_at: f64 = 0.0,
    loading: bool = false,
    empty: bool = false,
    last_vp_w: f32 = 0.0,
    measured_width: f32 = 620.0,
    event_log: FlowBuilderEvent[..32] = [],
}

fn new(id: const u8[:] = "flow-builder") -> FlowBuilder {
    let steps_init = default_onboarding_steps();
    var t_cursor: f32 = 0.0;
    var sched: RunEntry[..48] = [];
    var sk_paths: u8[..40][..24] = [];
    var sk_steps: u8[..40][..48] = [];
    build_run_schedule(steps_init, t_cursor, sched, sk_paths, sk_steps);
    let now = kui_ui::now_secs();
    FlowBuilder {
        id_buf: buf48(if id.len > 0 { id } else { "flow-builder" }),
        name: buf64("Onboard new signups"),
        name_zh: buf64("新注册用户自动引导"),
        root_steps: steps_init,
        templates: default_templates(),
        controlled_status: [],
        last_finished_status: [],
        live_run: LiveRun {
            active: true,
            started_at: now - 0.760,
            schedule: sched,
            skipped_paths: sk_paths,
            skipped_steps: sk_steps,
            total_s: max(0.4, t_cursor),
        },
        has_selected: false,
        selected_id: [],
        has_hovered: false,
        hovered_id: [],
        has_open_menu: false,
        open_menu: insert_root(0),
        has_last_open_menu: false,
        last_open_menu: insert_root(0),
        last_open_menu_key: [],
        undo_owner: alloc_undo_owner(),
        undo_count: 0,
        toast_msg: [],
        toast_timer: kui::ProToastTimer {},
        next_seq: 100,
        canvas_height: DEFAULT_CANVAS_H,
        started_at: now,
        loading: false,
        empty: false,
        last_vp_w: 0.0,
        measured_width: 620.0,
        event_log: [],
    }
}

// --- FlowBuilder Fluent Builders ---

fn with_name(fb: FlowBuilder, name: const u8[:]) -> FlowBuilder {
    var out = fb;
    out.name = buf64(name);
    out
}

fn with_name_zh(fb: FlowBuilder, name_zh: const u8[:]) -> FlowBuilder {
    var out = fb;
    out.name_zh = buf64(name_zh);
    out
}

fn with_steps(fb: FlowBuilder, steps_in: const FlowStep[:]) -> FlowBuilder {
    var out = fb;
    out.root_steps.resize(0);
    var idx: i64 = 0;
    while idx < steps_in.len && out.root_steps.len < MAX_ROOT_STEPS {
        out.root_steps.push(clone_step_deep(steps_in[idx], 0));
        idx += 1;
    }
    out.live_run.active = false;
    out.last_finished_status.resize(0);
    out.empty = false;
    out
}

fn with_templates(fb: FlowBuilder, templates_in: const FlowTemplate[:]) -> FlowBuilder {
    var out = fb;
    out.templates.resize(0);
    var idx: i64 = 0;
    while idx < templates_in.len && out.templates.len < MAX_TEMPLATES {
        out.templates.push(templates_in[idx]);
        idx += 1;
    }
    out
}

fn with_status(fb: FlowBuilder, entries: const FlowStatusEntry[:]) -> FlowBuilder {
    var out = fb;
    out.controlled_status.resize(0);
    var idx: i64 = 0;
    while idx < entries.len && out.controlled_status.len < MAX_STATUS_ENTRIES {
        out.controlled_status.push(entries[idx]);
        idx += 1;
    }
    out.live_run.active = false;
    out
}

fn with_step_status(fb: FlowBuilder, id: const u8[:], status: FlowRunStatus) -> FlowBuilder {
    var out = fb;
    var found = false;
    var idx: i64 = 0;
    while idx < out.controlled_status.len {
        if bytes_eq(out.controlled_status[idx].id, id) {
            out.controlled_status[idx].status = status;
            found = true;
            break;
        }
        idx += 1;
    }
    if !found && out.controlled_status.len < MAX_STATUS_ENTRIES {
        out.controlled_status.push(status_entry_new(id, status));
    }
    out.live_run.active = false;
    out
}

fn with_selected(fb: FlowBuilder, selected: const u8[:]) -> FlowBuilder {
    var out = fb;
    if selected.len > 0 {
        out.has_selected = true;
        out.selected_id = buf40(selected);
    } else {
        out.has_selected = false;
        out.selected_id.resize(0);
    }
    out
}

fn with_height(fb: FlowBuilder, height: f32) -> FlowBuilder {
    var out = fb;
    out.canvas_height = if is_finite(height) { max(240.0, height) } else { DEFAULT_CANVAS_H };
    out
}

fn with_loading(fb: FlowBuilder, loading: bool) -> FlowBuilder {
    var out = fb;
    out.loading = loading;
    out
}

fn with_empty(fb: FlowBuilder, empty: bool) -> FlowBuilder {
    var out = fb;
    out.empty = empty;
    if empty {
        out.root_steps.resize(0);
        out.live_run.active = false;
        out.last_finished_status.resize(0);
    }
    out
}

// --- FlowBuilder Getters & Events ---

fn id_str(fb: const FlowBuilder&) -> const u8[:] {
    fb.id_buf
}

fn steps(fb: const FlowBuilder&) -> const FlowStep[:] {
    fb.root_steps
}

fn total_step_count(fb: const FlowBuilder&) -> i64 {
    count_flow_steps(fb.root_steps)
}

fn has_selected(fb: const FlowBuilder&) -> bool {
    fb.has_selected && fb.selected_id.len > 0
}

fn selected_id(fb: const FlowBuilder&) -> const u8[:] {
    if !fb.has_selected { return ""; }
    fb.selected_id
}

fn can_undo(fb: const FlowBuilder&) -> bool {
    fb.undo_count > 0
}

fn is_running(fb: const FlowBuilder&) -> bool {
    fb.live_run.active
}

fn has_open_menu(fb: const FlowBuilder&) -> bool {
    fb.has_open_menu
}

fn push_event(fb: FlowBuilder&, ev: FlowBuilderEvent) {
    if fb.event_log.len < MAX_EVENTS {
        fb.event_log.push(ev);
    } else {
        var idx: i64 = 1;
        while idx < fb.event_log.len {
            fb.event_log[idx - 1] = fb.event_log[idx];
            idx += 1;
        }
        fb.event_log[fb.event_log.len - 1] = ev;
    }
}

fn events(fb: const FlowBuilder&) -> const FlowBuilderEvent[:] {
    fb.event_log
}

fn drain_events(fb: FlowBuilder&) -> FlowBuilderEvent[..32] {
    var out: FlowBuilderEvent[..32] = [];
    var idx: i64 = 0;
    while idx < fb.event_log.len {
        out.push(fb.event_log[idx]);
        idx += 1;
    }
    fb.event_log.resize(0);
    out
}

fn show_toast(fb: FlowBuilder&, msg: const u8[:]) {
    fb.toast_msg = buf160(msg);
    fb.toast_timer = kui::ProToastTimer {
        started: kui_ui::now_secs(),
        paused: 0.0,
        hover_start: -1.0,
    };
}

// --- FlowBuilder Mutators (1:1 Rust Parity) ---

fn select_step(fb: FlowBuilder&, id: const u8[:]) {
    if id.len > 0 {
        fb.has_selected = true;
        fb.selected_id = buf40(id);
    } else {
        fb.has_selected = false;
        fb.selected_id.resize(0);
    }
    fb.has_open_menu = false;
    push_event(fb, FlowBuilderEvent.Select {
        has_step: fb.has_selected,
        step_id: fb.selected_id,
    });
}

fn clear_selection(fb: FlowBuilder&) {
    select_step(fb, "");
}

fn instantiate_template(fb: FlowBuilder&, tpl: FlowTemplate) -> FlowStep {
    fb.next_seq += 1;
    let sid = buf40(str("step-", fb.next_seq));
    let dur: f32 = if tpl.kind == FlowStepKind.Agent { 1.3 } else { 0.7 };
    var step = step_new(sid, tpl.kind, tpl.title)
        .with_title_zh(tpl.title_zh)
        .with_icon(tpl.icon)
        .with_detail(tpl.detail)
        .with_detail_zh(tpl.detail_zh)
        .with_note(tpl.note)
        .with_note_zh(tpl.note_zh)
        .with_duration_s(dur);
    if tpl.kind == FlowStepKind.Branch {
        var yes_steps: FlowStep[..2] = [];
        yes_steps.push(
            step_new(str(sid, "-yes-1"), FlowStepKind.Action, "Notify channel")
                .with_title_zh("发送频道通知")
                .with_icon("slack")
                .with_detail("Slack · #ops-alerts")
                .with_detail_zh("Slack · #ops-alerts")
                .with_note("Posts context and owner mention")
                .with_note_zh("推送上下文摘要并提醒负责人")
                .with_duration_s(0.6),
        );
        var no_steps: FlowStep[..2] = [];
        no_steps.push(
            step_new(str(sid, "-no-1"), FlowStepKind.Action, "Log event")
                .with_title_zh("记录审计日志")
                .with_icon("database")
                .with_detail("Postgres · workflow_events")
                .with_detail_zh("Postgres · workflow_events")
                .with_note("Appends structured trace row")
                .with_note_zh("写入结构化执行追踪记录")
                .with_duration_s(0.5),
        );
        var paths: FlowBranchPath[..2] = [];
        paths.push(branch_path_new(str(sid, "-yes"), "True").with_label_zh("满足条件").with_steps(yes_steps));
        paths.push(branch_path_new(str(sid, "-no"), "Else").with_label_zh("其他情况").with_steps(no_steps));
        step = step.with_paths(paths);
    }
    step
}

fn insert_step_at(fb: FlowBuilder&, target: FlowInsertTarget, step: FlowStep, zh: bool = false) {
    let is_zh = is_zh_active(zh);
    push_undo_snapshot(fb);
    let new_id = step.id;
    let new_title = buf64(step_display_title_zh(step, is_zh));
    let copied = clone_step_deep(step, 0);
    match target {
        Root rt => {
            let pos = max(0, min(rt.index, fb.root_steps.len));
            insert_step_root_at(fb.root_steps, pos, copied);
        },
        Branch br => {
            let _ = insert_in_branch_root(fb.root_steps, br.branch_id, br.path_idx, br.index, copied);
        },
    }
    fb.empty = false;
    fb.live_run.active = false;
    fb.has_open_menu = false;
    fb.last_finished_status.resize(0);
    fb.has_selected = true;
    fb.selected_id = new_id;
    let prefix: const u8[:] = if is_zh { "已添加步骤" } else { "Added step" };
    show_toast(fb, str(prefix, ": ", new_title));
    push_event(fb, FlowBuilderEvent.StepsChanged {
        step_count: count_flow_steps(fb.root_steps),
        root_count: fb.root_steps.len,
    });
    push_event(fb, FlowBuilderEvent.Select {
        has_step: true,
        step_id: new_id,
    });
}

fn remove_step(fb: FlowBuilder&, step_id: const u8[:], zh: bool = false) -> bool {
    let is_zh = is_zh_active(zh);
    var flat: u8[..40][..64] = [];
    flatten_step_ids(fb.root_steps, flat);
    var prev_focus = buf40("");
    var has_prev = false;
    var fi: i64 = 0;
    while fi < flat.len {
        if bytes_eq(flat[fi], step_id) {
            if fi > 0 {
                prev_focus = flat[fi - 1];
                has_prev = true;
            } else if flat.len > 1 {
                prev_focus = flat[1];
                has_prev = true;
            }
            break;
        }
        fi += 1;
    }

    let snap_seq = clone_slice_to_seq(fb.root_steps, 0);
    let removed_ok, removed_title = remove_from_root(fb.root_steps, step_id, is_zh);
    if !removed_ok { return false; }

    if fb.undo_owner == 0 {
        fb.undo_owner = alloc_undo_owner();
    }
    g_arena.undo_snaps.push(FlowUndoSnap {
        owner: fb.undo_owner,
        seq_id: snap_seq,
        alive: true,
    });
    fb.undo_count += 1;

    fb.live_run.active = false;
    fb.last_finished_status.resize(0);
    fb.has_open_menu = false;
    fb.has_selected = has_prev;
    fb.selected_id = prev_focus;
    let prefix: const u8[:] = if is_zh { "已移除" } else { "Removed" };
    show_toast(fb, str(prefix, " \"", removed_title, "\""));
    push_event(fb, FlowBuilderEvent.StepsChanged {
        step_count: count_flow_steps(fb.root_steps),
        root_count: fb.root_steps.len,
    });
    push_event(fb, FlowBuilderEvent.Select {
        has_step: has_prev,
        step_id: prev_focus,
    });
    true
}

fn move_step(fb: FlowBuilder&, step_id: const u8[:], delta: i64) -> bool {
    let snap_seq = clone_slice_to_seq(fb.root_steps, 0);
    if !move_in_root(fb.root_steps, step_id, delta) { return false; }
    if fb.undo_owner == 0 {
        fb.undo_owner = alloc_undo_owner();
    }
    g_arena.undo_snaps.push(FlowUndoSnap {
        owner: fb.undo_owner,
        seq_id: snap_seq,
        alive: true,
    });
    fb.undo_count += 1;
    fb.live_run.active = false;
    fb.last_finished_status.resize(0);
    push_event(fb, FlowBuilderEvent.StepsChanged {
        step_count: count_flow_steps(fb.root_steps),
        root_count: fb.root_steps.len,
    });
    true
}

fn undo(fb: FlowBuilder&, zh: bool = false) -> bool {
    let is_zh = is_zh_active(zh);
    if fb.undo_count <= 0 || fb.undo_owner == 0 { return false; }
    var found_idx: i64 = -1;
    var idx = g_arena.undo_snaps.len - 1;
    while idx >= 0 {
        let sn = g_arena.undo_snaps[idx];
        if sn.alive && sn.owner == fb.undo_owner {
            found_idx = idx;
            break;
        }
        idx -= 1;
    }
    if found_idx < 0 {
        fb.undo_count = 0;
        return false;
    }
    g_arena.undo_snaps[found_idx].alive = false;
    fb.undo_count -= 1;
    restore_seq_to_root(g_arena.undo_snaps[found_idx].seq_id, fb.root_steps);
    fb.empty = fb.root_steps.len == 0;
    fb.live_run.active = false;
    fb.has_open_menu = false;
    fb.last_finished_status.resize(0);
    show_toast(fb, if is_zh { "已撤销上一步修改" } else { "Undid last change" });
    push_event(fb, FlowBuilderEvent.Undone);
    push_event(fb, FlowBuilderEvent.StepsChanged {
        step_count: count_flow_steps(fb.root_steps),
        root_count: fb.root_steps.len,
    });
    true
}

fn start_test_run(fb: FlowBuilder&) {
    if fb.root_steps.len == 0 { return; }
    var t_cursor: f32 = 0.0;
    var sched: RunEntry[..48] = [];
    var sk_paths: u8[..40][..24] = [];
    var sk_steps: u8[..40][..48] = [];
    build_run_schedule(fb.root_steps, t_cursor, sched, sk_paths, sk_steps);
    fb.has_open_menu = false;
    fb.last_finished_status.resize(0);
    fb.live_run = LiveRun {
        active: true,
        started_at: kui_ui::now_secs(),
        schedule: sched,
        skipped_paths: sk_paths,
        skipped_steps: sk_steps,
        total_s: max(0.4, t_cursor),
    };
    push_event(fb, FlowBuilderEvent.TestRunStarted);
}

fn stop_test_run(fb: FlowBuilder&) {
    if fb.live_run.active {
        fb.live_run.active = false;
        push_event(fb, FlowBuilderEvent.TestRunStopped);
    }
}

// --- Runtime Snapshot Evaluation (1:1 Rust `sample_runtime`) ---

struct StepStatusSnap {
    id: u8[..40] = [],
    status: FlowRunStatus = FlowRunStatus.Idle,
    prog: f32 = 0.0,
    has_secs: bool = false,
    secs: f32 = 0.0,
}

struct PulseSnap {
    key: u8[..48] = [],
    prog: f32 = 0.0,
}

struct BranchPulseSnap {
    branch_id: u8[..40] = [],
    path_idx: i64 = 0,
    prog: f32 = 0.0,
}

struct OpacitySnap {
    id: u8[..40] = [],
    opacity: f32 = 1.0,
}

struct RuntimeSnapshot {
    step_status: StepStatusSnap[..48] = [],
    skipped_paths: u8[..40][..32] = [],
    incoming_pulse: PulseSnap[..16] = [],
    branch_pulse: BranchPulseSnap[..16] = [],
    has_banner: bool = false,
    banner_status: FlowRunStatus = FlowRunStatus.Idle,
    banner_msg: u8[..160] = [],
    step_opacities: OpacitySnap[..64] = [],
    path_opacities: OpacitySnap[..32] = [],
}

fn snap_set_step_status(
    snap: RuntimeSnapshot&,
    id: const u8[:],
    status: FlowRunStatus,
    prog: f32,
    has_secs: bool,
    secs: f32,
) {
    var idx: i64 = 0;
    while idx < snap.step_status.len {
        if bytes_eq(snap.step_status[idx].id, id) {
            snap.step_status[idx].status = status;
            snap.step_status[idx].prog = prog;
            snap.step_status[idx].has_secs = has_secs;
            snap.step_status[idx].secs = secs;
            return;
        }
        idx += 1;
    }
    if snap.step_status.len < 48 {
        snap.step_status.push(StepStatusSnap {
            id: buf40(id),
            status: status,
            prog: prog,
            has_secs: has_secs,
            secs: secs,
        });
    }
}

fn snap_get_step_status(snap: const RuntimeSnapshot&, id: const u8[:]) -> FlowRunStatus, f32, bool, f32 {
    var idx: i64 = 0;
    while idx < snap.step_status.len {
        if bytes_eq(snap.step_status[idx].id, id) {
            let item = snap.step_status[idx];
            return item.status, item.prog, item.has_secs, item.secs;
        }
        idx += 1;
    }
    return FlowRunStatus.Idle, 0.0, false, 0.0;
}

fn snap_set_incoming_pulse(snap: RuntimeSnapshot&, key: const u8[:], prog: f32) {
    var idx: i64 = 0;
    while idx < snap.incoming_pulse.len {
        if bytes_eq(snap.incoming_pulse[idx].key, key) {
            snap.incoming_pulse[idx].prog = prog;
            return;
        }
        idx += 1;
    }
    if snap.incoming_pulse.len < 16 {
        snap.incoming_pulse.push(PulseSnap { key: buf48(key), prog: prog });
    }
}

fn snap_get_incoming_pulse(snap: const RuntimeSnapshot&, step_id: const u8[:]) -> f32 {
    let key = buf48(str("in:", step_id));
    var idx: i64 = 0;
    while idx < snap.incoming_pulse.len {
        if bytes_eq(snap.incoming_pulse[idx].key, key) {
            return snap.incoming_pulse[idx].prog;
        }
        idx += 1;
    }
    -1.0
}

fn snap_set_branch_pulse(snap: RuntimeSnapshot&, branch_id: const u8[:], path_idx: i64, prog: f32) {
    var idx: i64 = 0;
    while idx < snap.branch_pulse.len {
        if bytes_eq(snap.branch_pulse[idx].branch_id, branch_id) && snap.branch_pulse[idx].path_idx == path_idx {
            snap.branch_pulse[idx].prog = prog;
            return;
        }
        idx += 1;
    }
    if snap.branch_pulse.len < 16 {
        snap.branch_pulse.push(BranchPulseSnap {
            branch_id: buf40(branch_id),
            path_idx: path_idx,
            prog: prog,
        });
    }
}

fn snap_get_branch_pulse(snap: const RuntimeSnapshot&, branch_id: const u8[:], path_idx: i64) -> f32 {
    var idx: i64 = 0;
    while idx < snap.branch_pulse.len {
        if bytes_eq(snap.branch_pulse[idx].branch_id, branch_id) && snap.branch_pulse[idx].path_idx == path_idx {
            return snap.branch_pulse[idx].prog;
        }
        idx += 1;
    }
    -1.0
}

fn snap_step_opacity(snap: const RuntimeSnapshot&, step_id: const u8[:]) -> f32 {
    var idx: i64 = 0;
    while idx < snap.step_opacities.len {
        if bytes_eq(snap.step_opacities[idx].id, step_id) {
            return snap.step_opacities[idx].opacity;
        }
        idx += 1;
    }
    1.0
}

fn snap_path_opacity(snap: const RuntimeSnapshot&, path_id: const u8[:]) -> f32 {
    var idx: i64 = 0;
    while idx < snap.path_opacities.len {
        if bytes_eq(snap.path_opacities[idx].id, path_id) {
            return snap.path_opacities[idx].opacity;
        }
        idx += 1;
    }
    1.0
}

fn snap_is_path_skipped(snap: const RuntimeSnapshot&, path_id: const u8[:]) -> bool {
    id_set_contains(snap.skipped_paths, path_id)
}

fn snap_has_any_running(snap: const RuntimeSnapshot&) -> bool {
    var idx: i64 = 0;
    while idx < snap.step_status.len {
        if snap.step_status[idx].status == FlowRunStatus.Running { return true; }
        idx += 1;
    }
    false
}

fn sample_runtime(fb: FlowBuilder&, ui: kui_ui::Ui&, base: u64, rm: bool) -> RuntimeSnapshot {
    let zh = is_ui_zh(ui);
    var snap = RuntimeSnapshot {};

    // 1. Apply external controlled status map
    var ci: i64 = 0;
    while ci < fb.controlled_status.len {
        let entry = fb.controlled_status[ci];
        snap_set_step_status(snap, entry.id, entry.status, 1.0, false, 0.0);
        if entry.status == FlowRunStatus.Skipped {
            id_set_add_32(snap.skipped_paths, entry.id);
        }
        ci += 1;
    }

    // 2. Apply persisted finished run status
    var li: i64 = 0;
    while li < fb.last_finished_status.len {
        let entry = fb.last_finished_status[li];
        snap_set_step_status(snap, entry.id, entry.status, 1.0, entry.duration_s > 0.0, entry.duration_s);
        li += 1;
    }

    // 3. Evaluate live run (or settle immediately under reduced motion!)
    if fb.live_run.active {
        let elapsed: f32 = if rm {
            fb.live_run.total_s + 0.1
        } else {
            max(0.0, (kui_ui::now_secs() - fb.live_run.started_at) as f32)
        };

        if elapsed >= fb.live_run.total_s {
            fb.last_finished_status.resize(0);
            var si: i64 = 0;
            while si < fb.live_run.schedule.len && fb.last_finished_status.len < MAX_STATUS_ENTRIES {
                let item = fb.live_run.schedule[si];
                fb.last_finished_status.push(FlowFinishedEntry {
                    id: item.step_id,
                    status: FlowRunStatus.Done,
                    duration_s: max(0.0, item.end_s - item.start_s),
                });
                si += 1;
            }
            var ski: i64 = 0;
            while ski < fb.live_run.skipped_steps.len && fb.last_finished_status.len < MAX_STATUS_ENTRIES {
                fb.last_finished_status.push(FlowFinishedEntry {
                    id: fb.live_run.skipped_steps[ski],
                    status: FlowRunStatus.Skipped,
                    duration_s: 0.0,
                });
                ski += 1;
            }
            var skp: i64 = 0;
            while skp < fb.live_run.skipped_paths.len && fb.last_finished_status.len < MAX_STATUS_ENTRIES {
                fb.last_finished_status.push(FlowFinishedEntry {
                    id: fb.live_run.skipped_paths[skp],
                    status: FlowRunStatus.Skipped,
                    duration_s: 0.0,
                });
                skp += 1;
            }
            let done_steps = fb.live_run.schedule.len;
            let total_s = fb.live_run.total_s;
            fb.live_run.active = false;
            push_event(fb, FlowBuilderEvent.TestRunCompleted);

            var fi: i64 = 0;
            while fi < fb.last_finished_status.len {
                let fin = fb.last_finished_status[fi];
                snap_set_step_status(snap, fin.id, fin.status, 1.0, fin.duration_s > 0.0, fin.duration_s);
                if fin.status == FlowRunStatus.Skipped {
                    id_set_add_32(snap.skipped_paths, fin.id);
                }
                fi += 1;
            }
            let ts_str = format_fixed_f64(total_s, 1);
            snap.has_banner = true;
            snap.banner_status = FlowRunStatus.Done;
            snap.banner_msg = if zh {
                buf160(str("已完成 ", done_steps, " 个步骤，总耗时 ", ts_str, "s"))
            } else {
                buf160(str("Completed ", done_steps, " steps in ", ts_str, "s"))
            };
        } else {
            ui.request_animation_frame();
            var prev_end: f32 = 0.0;
            var has_prev_branch = false;
            var prev_branch_id = buf40("");
            var prev_branch_path: i64 = 0;
            var si: i64 = 0;
            while si < fb.live_run.schedule.len {
                let item = fb.live_run.schedule[si];
                let disp_title: const u8[:] = if item.has_title_zh && zh { item.title_zh } else { item.title };
                if elapsed >= item.end_s {
                    snap_set_step_status(snap, item.step_id, FlowRunStatus.Done, 1.0, true, item.end_s - item.start_s);
                } else if elapsed >= item.start_s {
                    let dur = max(0.1, item.end_s - item.start_s);
                    let prog = kui_ui::clamp01((elapsed - item.start_s) / dur);
                    snap_set_step_status(snap, item.step_id, FlowRunStatus.Running, prog, true, elapsed - item.start_s);
                    snap.has_banner = true;
                    snap.banner_status = FlowRunStatus.Running;
                    snap.banner_msg = buf160(disp_title);
                } else if elapsed >= prev_end {
                    let span = max(0.05, item.start_s - prev_end);
                    let p_prog = kui_ui::clamp01((elapsed - prev_end) / span);
                    snap_set_incoming_pulse(snap, item.incoming_key, p_prog);
                    if has_prev_branch {
                        snap_set_branch_pulse(snap, prev_branch_id, prev_branch_path, p_prog);
                    }
                    snap.has_banner = true;
                    snap.banner_status = FlowRunStatus.Running;
                    snap.banner_msg = buf160(disp_title);
                }

                if elapsed >= item.end_s && item.has_branch_choice {
                    var skp: i64 = 0;
                    while skp < fb.live_run.skipped_paths.len {
                        id_set_add_32(snap.skipped_paths, fb.live_run.skipped_paths[skp]);
                        skp += 1;
                    }
                    var sks: i64 = 0;
                    while sks < fb.live_run.skipped_steps.len {
                        snap_set_step_status(snap, fb.live_run.skipped_steps[sks], FlowRunStatus.Skipped, 0.0, false, 0.0);
                        sks += 1;
                    }
                }

                prev_end = item.end_s;
                has_prev_branch = item.has_branch_choice;
                prev_branch_id = item.branch_id;
                prev_branch_path = item.branch_path_idx;
                si += 1;
            }
        }
    } else if fb.last_finished_status.len > 0 {
        var done_n: i64 = 0;
        var sum_s: f32 = 0.0;
        var fi: i64 = 0;
        while fi < fb.last_finished_status.len {
            let fin = fb.last_finished_status[fi];
            if fin.status == FlowRunStatus.Done {
                done_n += 1;
                sum_s += fin.duration_s;
            } else if fin.status == FlowRunStatus.Skipped {
                id_set_add_32(snap.skipped_paths, fin.id);
            }
            fi += 1;
        }
        if done_n > 0 {
            let sum_str = format_fixed_f64(sum_s, 1);
            snap.has_banner = true;
            snap.banner_status = FlowRunStatus.Done;
            snap.banner_msg = if zh {
                buf160(str("已通过 ", done_n, " 个步骤 · ", sum_str, "s"))
            } else {
                buf160(str("Passed ", done_n, " steps · ", sum_str, "s"))
            };
        }
    }

    if fb.has_open_menu {
        fb.last_open_menu = fb.open_menu;
        fb.has_last_open_menu = true;
    }

    // 4. Spotlight dimming springs (`collect_flow_spotlight`, 0.34 dimmed / 0.48 skipped)
    var focus_id = buf40("");
    if !fb.live_run.active {
        if fb.has_hovered && fb.hovered_id.len > 0 {
            focus_id = fb.hovered_id;
        } else if fb.has_selected && fb.selected_id.len > 0 {
            focus_id = fb.selected_id;
        }
    }
    var lit_steps: u8[..40][..64] = [];
    var lit_paths: u8[..40][..32] = [];
    if focus_id.len > 0 {
        collect_flow_spotlight(fb.root_steps, focus_id, lit_steps, lit_paths);
    }

    var all_step_ids: u8[..40][..64] = [];
    flatten_step_ids(fb.root_steps, all_step_ids);
    var asi: i64 = 0;
    while asi < all_step_ids.len {
        let sid = all_step_ids[asi];
        let st_val, _, _, _ = snap_get_step_status(snap, sid);
        let is_sk = st_val == FlowRunStatus.Skipped;
        let target_op: f32 = if focus_id.len > 0 {
            if id_set_contains(lit_steps, sid) { 1.0 } else { 0.34 }
        } else if is_sk {
            0.48
        } else {
            1.0
        };
        let op = kui::pro_spring_f32(ui, step_op_eid(base, sid), target_op, 0.22);
        snap.step_opacities.push(OpacitySnap { id: sid, opacity: op });
        asi += 1;
    }

    var all_path_ids: u8[..40][..32] = [];
    collect_all_path_ids(fb.root_steps, all_path_ids);
    var api: i64 = 0;
    while api < all_path_ids.len {
        let pid = all_path_ids[api];
        let is_sk = snap_is_path_skipped(snap, pid);
        let target_op: f32 = if focus_id.len > 0 {
            if id_set_contains(lit_paths, pid) { 1.0 } else { 0.34 }
        } else if is_sk {
            0.48
        } else {
            1.0
        };
        let op = kui::pro_spring_f32(ui, path_op_eid(base, pid), target_op, 0.22);
        snap.path_opacities.push(OpacitySnap { id: pid, opacity: op });
        api += 1;
    }

    snap
}

// --- Shared Visual, Shadow, Tactile, Icon & Status Pill Helpers ---

fn pro_card_shadow_token(dark: bool) -> kgpui::BoxShadow {
    if dark {
        return kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0);
    }
    kui_ui::box_shadow(kgpui::black().opacity(0.045), kui_ui::point(0.0, 4.0), 12.0, -2.0)
}

fn was_activated(ui: const kui_ui::Ui&, eid: u64) -> bool {
    if ui.was_clicked(eid) { return true; }
    if ui.is_focused(eid) && (
        ui.key_pressed_named("Return")
        || ui.key_pressed_named("Enter")
        || ui.key_pressed_named("Space")
        || ui.key_pressed_named(" ")
    ) {
        return true;
    }
    false
}

fn point_in_bounds(b: kui_ui::Bounds, x: f32, y: f32) -> bool {
    if b.size.width <= 0.0 || b.size.height <= 0.0 { return false; }
    x >= b.origin.x && x <= b.origin.x + b.size.width
        && y >= b.origin.y && y <= b.origin.y + b.size.height
}

fn rolling_number_el(
    ui: kui_ui::Ui&,
    eid: u64,
    value: f64,
    decimals: i64,
    prefix: const u8[:],
    suffix: const u8[:],
    font_size: f32,
    medium: bool,
    color: kgpui::Hsla,
) -> kui_ui::El {
    let safe: f64 = if is_finite(value) { value } else { 0.0 };
    let shown, dy = kui::pro_rolling_value(ui, eid, safe);
    let num_s = format_fixed_f64(shown, decimals);
    var txt = kui_ui::text_el(ui, str(prefix, num_s, suffix))
        .relative()
        .top(dy)
        .text_size(font_size)
        .text_color(color)
        .whitespace_nowrap();
    if medium { txt = txt.font_medium(); }
    txt
}

fn build_tactile_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    aria: const u8[:],
    radius: f32,
    rest_bg: kgpui::Hsla,
    hover_bg: kgpui::Hsla,
    rest_border: kgpui::Hsla,
    hover_border: kgpui::Hsla,
    selected: bool,
    content: kui_ui::El,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "hov"), ui.is_hovered(eid));
    let prs = kui::pro_snappy(ui, eid_key(eid, "prs"), ui.control_pressed(eid));
    let sel_t = kui::pro_phase(ui, eid_key(eid, "sel"), selected, 0.20, 0.20);
    let bg_c = kui::pro_mix_color(rest_bg, hover_bg, max(hov, sel_t * 0.65));
    let bdr_c = kui::pro_mix_color(rest_border, hover_border, max(hov, sel_t));
    let dy: f32 = if rm { 0.0 } else { 0.5 * prs };

    let inner = kui_ui::div(ui)
        .relative()
        .top(dy)
        .flex_row()
        .items_center()
        .justify_center()
        .child(content);

    var btn = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(aria)
        .selected(selected)
        .tab_index(0)
        .flex_none()
        .rounded(radius)
        .bg(bg_c)
        .cursor_pointer()
        .focus_ring(p.focus)
        .flex_row()
        .items_center()
        .justify_center()
        .child(inner);
    if bdr_c.a > 0.001 {
        btn = btn.border_1().border_color(bdr_c);
    }
    btn
}

fn build_small_icon_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    aria: const u8[:],
    icon: kui::ProIcon,
    size_px: f32,
    p: kui::ProPalette,
) -> kui_ui::El {
    kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(aria)
        .tab_index(0)
        .size(size_px)
        .flex_none()
        .rounded(size_px * 0.5)
        .bg(kgpui::transparent_black())
        .hover_bg(p.hover)
        .cursor_pointer()
        .focus_ring(p.focus)
        .flex_row()
        .items_center()
        .justify_center()
        .child(kui::pro_icon(ui, icon, max(10.0, size_px * 0.56), p.muted))
}

fn strike_label(
    ui: kui_ui::Ui&,
    strike_eid: u64,
    content: const u8[:],
    size_px: f32,
    color: kgpui::Hsla,
    skipped: bool,
) -> kui_ui::El {
    let txt = kui_ui::text_el(ui, content)
        .text_size(size_px)
        .line_height(14.0)
        .font_medium()
        .text_color(color)
        .whitespace_nowrap();
    if !skipped { return txt; }
    kui_ui::div(ui)
        .relative()
        .flex_row()
        .items_center()
        .child(txt)
        .child(
            kui_ui::div(ui)
                .id_u64(strike_eid)
                .absolute()
                .left(0.0)
                .top(7.0)
                .w_pct(1.0)
                .h(1.0)
                .bg(color.opacity(0.88)),
        )
}

fn render_step_icon(
    ui: kui_ui::Ui&,
    p: kui::ProPalette,
    kind: FlowStepKind,
    has_icon: bool,
    icon_key: const u8[:],
    has_detail: bool,
    detail_hint: const u8[:],
    is_running: bool,
) -> kui_ui::El {
    if kind == FlowStepKind.Agent {
        var seed: u8[..96] = [];
        if has_icon && has_detail {
            seed = buf96(str(icon_key, " ", detail_hint));
        } else if has_icon {
            seed = buf96(icon_key);
        } else if has_detail {
            seed = buf96(detail_hint);
        } else {
            seed = buf96("claude");
        }
        return kui::agent_avatar(ui, seed, 24.0, p.blue, is_running);
    }

    if has_icon && (
        bytes_eq(icon_key, "slack")
        || bytes_eq(icon_key, "gmail")
        || bytes_eq(icon_key, "hubspot")
        || bytes_eq(icon_key, "stripe")
        || bytes_eq(icon_key, "github")
        || bytes_eq(icon_key, "notion")
        || bytes_eq(icon_key, "linear")
    ) {
        return kui::pro_app_tile(ui, icon_key, 24.0);
    }

    let is_trig = kind == FlowStepKind.Trigger;
    let tile_bg = if is_trig {
        p.primary
    } else if p.dark {
        kui_ui::rgb(0x222226)
    } else {
        p.card
    };
    let tile_fg = if is_trig { p.on_primary } else { p.ink };

    var ic = kui::ProIcon.Sparkles;
    if kind == FlowStepKind.Branch || (has_icon && bytes_eq(icon_key, "branch")) {
        ic = kui::ProIcon.GitBranch;
    } else if kind == FlowStepKind.Wait || (has_icon && (bytes_eq(icon_key, "wait") || bytes_eq(icon_key, "schedule"))) {
        ic = kui::ProIcon.Clock;
    } else if has_icon && bytes_eq(icon_key, "mail") {
        ic = kui::ProIcon.Mail;
    } else if has_icon && bytes_eq(icon_key, "database") {
        ic = kui::ProIcon.Database;
    } else if has_icon && (bytes_eq(icon_key, "http") || bytes_eq(icon_key, "globe")) {
        ic = kui::ProIcon.Globe;
    } else if has_icon && (bytes_eq(icon_key, "webhook") || bytes_eq(icon_key, "flash")) {
        ic = kui::ProIcon.Bolt;
    } else if has_icon && bytes_eq(icon_key, "user") {
        ic = kui::ProIcon.User;
    } else if has_icon && bytes_eq(icon_key, "task") {
        ic = kui::ProIcon.Tasks;
    } else if has_icon && bytes_eq(icon_key, "form") {
        ic = kui::ProIcon.Note;
    } else if is_trig {
        ic = kui::ProIcon.Bolt;
    }

    var box_el = kui_ui::div(ui)
        .size(24.0)
        .flex_none()
        .rounded(7.0)
        .bg(tile_bg)
        .flex_row()
        .items_center()
        .justify_center()
        .child(kui::pro_icon(ui, ic, 13.5, tile_fg));
    if !is_trig {
        box_el = box_el.border_1().border_color(p.line_strong);
    }
    box_el
}

fn has_status_pill(kind: FlowStepKind, status: FlowRunStatus) -> bool {
    status != FlowRunStatus.Idle || kind == FlowStepKind.Branch
}

fn render_status_pill(
    ui: kui_ui::Ui&,
    base: u64,
    key: const u8[:],
    p: kui::ProPalette,
    kind: FlowStepKind,
    status: FlowRunStatus,
) -> kui_ui::El {
    let blue_bg = if p.dark { p.blue.opacity(0.16) } else { kgpui::hsla(205.0 / 360.0, 1.0, 0.48, 0.10) };
    let blue_fg = if p.dark { kui_ui::rgb(0x6cbcff) } else { kui_ui::rgb(0x006dcb) };

    let bg_c = match status {
        Running => blue_bg,
        Done => p.green_soft,
        Failed => p.red_soft,
        _ => p.chip,
    };
    let fg_c = match status {
        Running => blue_fg,
        Done => p.green_ink,
        Failed => p.red_ink,
        _ => p.muted,
    };
    let lbl: const u8[:] = match status {
        Running => kui::tr(ui, "Running", "运行中"),
        Done => kui::tr(ui, "Passed", "已通过"),
        Failed => kui::tr(ui, "Failed", "失败"),
        Skipped => kui::tr(ui, "Skipped", "已跳过"),
        Idle => kui::tr(ui, "If / else", "条件分支"),
    };

    var pill = kui_ui::div(ui)
        .h(18.0)
        .px_pad(6.0)
        .flex_none()
        .rounded(4.0)
        .bg(bg_c)
        .flex_row()
        .items_center()
        .gap(3.5);
    if status == FlowRunStatus.Done {
        pill = pill.child(kui::pro_check_draw(ui, chk_eid(base, key), true, 12.0, false, fg_c));
    } else if status == FlowRunStatus.Running {
        pill = pill.child(
            kui_ui::div(ui)
                .size(6.0)
                .flex_none()
                .rounded_full()
                .border(1.5)
                .border_color(fg_c),
        );
    }
    pill.child(
        kui_ui::text_el(ui, lbl)
            .text_size(11.0)
            .font_medium()
            .text_color(fg_c)
            .whitespace_nowrap(),
    )
}

// --- Connector Rail, Step Card, Branch Fork & Sequence Renderers ---

fn render_connector(
    ui: kui_ui::Ui&,
    base: u64,
    slot_key: const u8[:],
    aria_en: const u8[:],
    aria_zh: const u8[:],
    pulse: f32,
    skipped: bool,
    compact: bool,
    menu_open: bool,
    is_running: bool,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let link_h: f32 = if compact { COMPACT_LINK_H } else { LINK_H };
    let rail_w: f32 = 24.0;
    let mid_x: f32 = 12.0;
    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1e) } else { p.panel };
    let link_c = kui::pro_mix_color(p.blue, card_bg, if p.dark { 0.35 } else { 0.42 });

    var dl = kui_ui::DrawList { .. };
    if skipped {
        var pb = kui_ui::PathBuilder { .. };
        var y: f32 = 0.0;
        while y < link_h {
            let seg_end = min(y + 3.5, link_h);
            pb.reset();
            pb.move_to(kui_ui::point(mid_x, y));
            pb.line_to(kui_ui::point(mid_x, seg_end));
            pb.stroke_into(dl, 1.5, link_c.opacity(0.45), false);
            y += 7.0;
        }
    } else {
        let pulse_val: f32 = if rm { -1.0 } else { pulse };
        kui::pro_connector_pulse(dl, mid_x, 0.0, mid_x, link_h, pulse_val, link_c, 0.0, 1.6);
    }

    let line_canvas = kui_ui::canvas_el(ui, rail_w, link_h, dl.vertices)
        .absolute()
        .top(0.0)
        .left(0.0);

    let port_dot = kui_ui::div(ui)
        .absolute()
        .top(-3.5)
        .left(8.5)
        .size(7.0)
        .rounded_full()
        .bg(card_bg)
        .border(1.5)
        .border_color(if skipped { link_c.opacity(0.45) } else { link_c });

    let peid = plus_eid(base, slot_key);
    let plus_fg = if menu_open { p.blue } else { p.muted };
    let plus_bdr = if menu_open { link_c } else { p.line_strong };
    let plus_btn = if is_running {
        kui_ui::div(ui)
            .id_u64(peid)
            .size(18.0)
            .flex_none()
            .opacity(0.0)
    } else {
        build_tactile_btn(
            ui,
            peid,
            kui::tr(ui, aria_en, aria_zh),
            9.0,
            card_bg,
            p.hover,
            plus_bdr,
            link_c,
            menu_open,
            kui_ui::div(ui)
                .size(18.0)
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui::pro_icon(ui, kui::ProIcon.Plus, 10.0, plus_fg)),
            p,
            rm,
        )
        .size(18.0)
    };

    kui_ui::div(ui)
        .relative()
        .w(rail_w)
        .h(link_h)
        .flex_none()
        .flex_row()
        .items_center()
        .justify_center()
        .child(line_canvas)
        .child(port_dot)
        .child(plus_btn)
}

fn render_step_card(
    ui: kui_ui::Ui&,
    base: u64,
    step: const FlowStep&,
    step_w: f32,
    can_up: bool,
    can_down: bool,
    can_rm: bool,
    is_selected: bool,
    is_hovered: bool,
    is_live_running: bool,
    snap: const RuntimeSnapshot&,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let status, prog, has_secs, shown_secs = snap_get_step_status(snap, step.id);
    let is_running = status == FlowRunStatus.Running;
    let is_skipped = status == FlowRunStatus.Skipped;
    let step_op = snap_step_opacity(snap, step.id);

    let card_bg = if is_skipped {
        kgpui::transparent_black()
    } else if p.dark {
        kui_ui::rgb(0x1c1c1e)
    } else {
        p.card
    };

    let border_c = if is_selected {
        p.blue.opacity(0.65)
    } else if is_running {
        p.blue.opacity(0.45)
    } else if is_hovered {
        p.line_strong
    } else if p.dark {
        kgpui::hsla(0.0, 0.0, 1.0, 0.08)
    } else {
        kgpui::hsla(0.0, 0.0, 0.0, 0.07)
    };

    let hover_bg = if is_skipped {
        p.hover
    } else {
        kui::pro_mix_color(card_bg, p.blue, if p.dark { 0.05 } else { 0.03 })
    };

    let tile = render_step_icon(
        ui,
        p,
        step.kind,
        step.has_icon,
        step.icon,
        step.has_detail,
        step.detail,
        is_running,
    );

    let title_str = step_display_title(step, ui);
    let detail_str = step_display_detail(step, ui);
    let note_str = step_display_note(step, ui);

    var head_row = kui_ui::div(ui)
        .w_full()
        .h(30.0)
        .flex_row()
        .items_center()
        .gap(8.0)
        .child(tile)
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .flex_col()
                .child(
                    kui_ui::text_el(ui, title_str)
                        .text_size(13.0)
                        .line_height(16.0)
                        .font_medium()
                        .text_color(p.strong)
                        .truncate(),
                )
                .child(
                    kui_ui::text_el(ui, detail_str)
                        .text_size(11.5)
                        .line_height(14.0)
                        .text_color(p.muted)
                        .truncate(),
                ),
        );

    if has_status_pill(step.kind, status) {
        head_row = head_row.child(render_status_pill(ui, base, step.id, p, step.kind, status));
    }

    let note_el = if is_running {
        kui_ui::div(ui)
            .w_full()
            .h(16.0)
            .overflow_hidden()
            .flex_row()
            .items_center()
            .child(kui::pro_shimmer_text(ui, shim_eid(base, step.id), note_str, p.text, p.strong, 12.0, 16.0))
    } else {
        kui_ui::text_el(ui, note_str)
            .w_full()
            .text_size(12.0)
            .line_height(16.0)
            .text_color(p.text)
            .truncate()
    };

    let link_c = kui::pro_mix_color(p.blue, card_bg, if p.dark { 0.28 } else { 0.35 });
    let meter_fill = match status {
        Running => p.blue,
        Done => link_c,
        Failed => p.red,
        _ => kgpui::transparent_black(),
    };
    let meter_ratio: f32 = match status {
        Running => kui_ui::clampf(prog, 0.08, 1.0),
        Done => 1.0,
        Failed => 1.0,
        _ => 0.0,
    };
    let dur_buf: u8[..24] = if has_secs { format_secs_1(shown_secs) } else { buf24("–") };

    let step_bar = kui::pro_spring_bar_keyed(ui, sbar_eid(base, step.id), meter_ratio, meter_fill, p.line, 3.0, 2.0);

    var card_body = kui_ui::div(ui)
        .relative()
        .w(step_w)
        .h(STEP_H)
        .px_pad(10.0)
        .pt(10.0)
        .pb(9.0)
        .overflow_hidden();

    // 180deg vertical top-to-bottom blue ambient wash while Running (1:1 Rust L1494-1520)
    if is_running {
        let wash_top = p.blue.opacity(if p.dark { 0.20 } else { 0.14 });
        let wash_bot = p.blue.opacity(0.0);
        card_body = card_body.child(
            kui_ui::div(ui)
                .absolute()
                .top(0.0)
                .left(0.0)
                .right(0.0)
                .h_pct(0.78)
                .bg_gradient(wash_top, wash_bot, (PI as f32) * 0.5),
        );
    }

    card_body = card_body.child(
        kui_ui::div(ui)
            .relative()
            .size_full()
            .flex_col()
            .justify_between()
            .child(head_row)
            .child(note_el)
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .flex_row()
                    .items_center()
                    .gap(8.0)
                    .child(kui_ui::div(ui).flex_1().min_w_0().child(step_bar))
                    .child(
                        kui_ui::text_el(ui, dur_buf)
                            .min_w(26.0)
                            .text_size(11.0)
                            .text_color(p.muted)
                            .text_right()
                            .whitespace_nowrap()
                            .flex_none(),
                    ),
            ),
    );

    var card_btn = build_tactile_btn(
        ui,
        card_eid(base, step.id),
        title_str,
        8.0,
        card_bg,
        hover_bg,
        border_c,
        p.line_strong,
        is_selected,
        card_body,
        p,
        rm,
    )
    .w(step_w)
    .h(STEP_H);
    if !is_skipped {
        card_btn = card_btn.shadow(pro_card_shadow_token(p.dark));
    }

    var wrap = kui_ui::div(ui)
        .relative()
        .w(step_w)
        .flex_none()
        .opacity(step_op)
        .child(card_btn);

    // Floating Up / Down / Remove action overlay via pro_phase (1:1 Rust L1524-1612)
    let has_any_tool = can_up || can_down || can_rm;
    let show_tools = (is_hovered || is_selected) && !is_live_running && has_any_tool;
    let tools_amt = kui::pro_phase(ui, tools_pres_eid(base, step.id), show_tools, 0.15, 0.11);
    if has_any_tool && (show_tools || tools_amt > 0.005) {
        let pop_bg = if p.dark { kui_ui::rgb(0x232327) } else { p.card };
        var bar = kui_ui::div(ui)
            .h(22.0)
            .px_pad(3.0)
            .rounded_full()
            .bg(pop_bg)
            .border_1()
            .border_color(p.line_strong)
            .shadow_sm()
            .flex_row()
            .items_center()
            .gap(2.0);
        if show_tools {
            bar = bar.id_u64(tools_bar_eid(base, step.id));
        }
        if can_up {
            bar = bar.child(if show_tools {
                build_small_icon_btn(ui, up_eid(base, step.id), kui::tr(ui, "Move step up", "上移步骤"), kui::ProIcon.ChevronUp, 18.0, p)
            } else {
                kui_ui::div(ui).size(18.0).flex_none().flex_row().items_center().justify_center()
                    .child(kui::pro_icon(ui, kui::ProIcon.ChevronUp, 10.0, p.muted))
            });
        }
        if can_down {
            bar = bar.child(if show_tools {
                build_small_icon_btn(ui, dn_eid(base, step.id), kui::tr(ui, "Move step down", "下移步骤"), kui::ProIcon.ChevronDown, 18.0, p)
            } else {
                kui_ui::div(ui).size(18.0).flex_none().flex_row().items_center().justify_center()
                    .child(kui::pro_icon(ui, kui::ProIcon.ChevronDown, 10.0, p.muted))
            });
        }
        if can_rm {
            bar = bar.child(if show_tools {
                build_small_icon_btn(ui, rm_eid(base, step.id), kui::tr(ui, "Remove step", "删除步骤"), kui::ProIcon.Close, 18.0, p)
            } else {
                kui_ui::div(ui).size(18.0).flex_none().flex_row().items_center().justify_center()
                    .child(kui::pro_icon(ui, kui::ProIcon.Close, 10.0, p.muted))
            });
        }
        wrap = wrap.child(
            kui_ui::div(ui)
                .absolute()
                .top(-10.0 + 2.0 * (1.0 - tools_amt))
                .right(6.0)
                .opacity(tools_amt)
                .child(bar),
        );
    }

    wrap
}

fn build_fork_canvas_wide(
    ui: kui_ui::Ui&,
    branch: const FlowStep&,
    snap: const RuntimeSnapshot&,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El, f32 {
    let lane_count = branch.paths.len;
    let total_w = lane_count * LANE_W;
    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1e) } else { p.panel };
    let link_c = kui::pro_mix_color(p.blue, card_bg, if p.dark { 0.35 } else { 0.42 });

    var dl = kui_ui::DrawList { .. };
    let mid_x = total_w * 0.5;
    var pi: i64 = 0;
    while pi < lane_count {
        let p_id = branch.paths[pi].id;
        let path_op = snap_path_opacity(snap, p_id);
        let lane_cx = pi * LANE_W + LANE_W * 0.5;
        let base_c = link_c.opacity(kui_ui::clampf(path_op, 0.28, 1.0));
        let pulse_val: f32 = if rm { -1.0 } else { snap_get_branch_pulse(snap, branch.id, pi) };
        kui::pro_connector_pulse(dl, mid_x, 0.0, lane_cx, FORK_TOP_H, pulse_val, base_c, 10.0, 1.6);
        pi += 1;
    }

    return kui_ui::canvas_el(ui, total_w, FORK_TOP_H, dl.vertices), total_w;
}

fn build_fork_canvas_narrow(
    ui: kui_ui::Ui&,
    branch: const FlowStep&,
    snap: const RuntimeSnapshot&,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1e) } else { p.panel };
    let link_c = kui::pro_mix_color(p.blue, card_bg, if p.dark { 0.35 } else { 0.42 });
    var dl = kui_ui::DrawList { .. };
    let pulse_val: f32 = if rm { -1.0 } else { snap_get_branch_pulse(snap, branch.id, 0) };
    kui::pro_connector_pulse(dl, 12.0, 0.0, 12.0, FORK_TOP_H, pulse_val, link_c, 0.0, 1.6);
    kui_ui::canvas_el(ui, 24.0, FORK_TOP_H, dl.vertices)
}

recursive fn render_branch_fork(
    ui: kui_ui::Ui&,
    base: u64,
    branch: const FlowStep&,
    fb: const FlowBuilder&,
    snap: const RuntimeSnapshot&,
    step_w: f32,
    narrow: bool,
    p: kui::ProPalette,
    rm: bool,
    depth: i64 = 0,
) -> kui_ui::El {
    let lane_count = branch.paths.len;
    if lane_count == 0 || depth > MAX_TREE_DEPTH {
        return kui_ui::div(ui).flex_none();
    }

    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1e) } else { p.panel };
    let link_c = kui::pro_mix_color(p.blue, card_bg, if p.dark { 0.35 } else { 0.42 });
    let brand_bg = if p.dark { p.blue.opacity(0.14) } else { kgpui::hsla(205.0 / 360.0, 1.0, 0.48, 0.10) };
    let brand_fg = if p.dark { kui_ui::rgb(0x6cbcff) } else { kui_ui::rgb(0x006dcb) };

    if narrow {
        let stem = build_fork_canvas_narrow(ui, branch, snap, p, rm);
        let port_dot = kui_ui::div(ui)
            .absolute()
            .top(-3.5)
            .left(8.5)
            .size(7.0)
            .rounded_full()
            .bg(card_bg)
            .border(1.5)
            .border_color(link_c);

        var stacked = kui_ui::div(ui).w_full().flex_col().items_center().gap(10.0);
        var pi: i64 = 0;
        while pi < lane_count {
            let bp = branch.paths[pi];
            let skipped = snap_is_path_skipped(snap, bp.id);
            let path_op = snap_path_opacity(snap, bp.id);
            let pill_lbl = path_display_label(bp, ui);
            let seq_el = render_sequence_branch(
                ui, base, bp.steps_seq, branch.id, pi, skipped, fb, snap, step_w, narrow, p, rm, depth + 1,
            );
            let lane_col = kui_ui::div(ui)
                .w_full()
                .flex_col()
                .items_center()
                .child(
                    kui_ui::div(ui)
                        .id_u64(path_pill_eid(base, bp.id))
                        .h(18.0)
                        .px_pad(8.0)
                        .rounded_full()
                        .bg(brand_bg)
                        .opacity(path_op)
                        .flex_row()
                        .items_center()
                        .child(strike_label(ui, path_strike_eid(base, bp.id), pill_lbl, 11.0, brand_fg, skipped)),
                )
                .child(seq_el);
            stacked = stacked.child(lane_col);
            pi += 1;
        }

        return kui_ui::div(ui)
            .relative()
            .w_full()
            .flex_col()
            .items_center()
            .child(
                kui_ui::div(ui)
                    .relative()
                    .w(24.0)
                    .h(FORK_TOP_H)
                    .flex_none()
                    .child(stem)
                    .child(port_dot),
            )
            .child(stacked);
    }

    let fork_canvas, total_w = build_fork_canvas_wide(ui, branch, snap, p, rm);
    let port_dot = kui_ui::div(ui)
        .absolute()
        .top(-3.5)
        .left(total_w * 0.5 - 3.5)
        .size(7.0)
        .rounded_full()
        .bg(card_bg)
        .border(1.5)
        .border_color(link_c);

    var lanes_row = kui_ui::div(ui).flex_row().items_start().flex_none();
    var pi: i64 = 0;
    while pi < lane_count {
        let bp = branch.paths[pi];
        let skipped = snap_is_path_skipped(snap, bp.id);
        let path_op = snap_path_opacity(snap, bp.id);
        let pill_lbl = path_display_label(bp, ui);
        let seq_el = render_sequence_branch(
            ui, base, bp.steps_seq, branch.id, pi, skipped, fb, snap, STEP_W, false, p, rm, depth + 1,
        );
        let lane = kui_ui::div(ui)
            .w(LANE_W)
            .px_pad(LANE_PAD_X)
            .flex_none()
            .flex_col()
            .items_center()
            .child(
                kui_ui::div(ui)
                    .id_u64(path_pill_eid(base, bp.id))
                    .h(18.0)
                    .px_pad(8.0)
                    .rounded_full()
                    .bg(brand_bg)
                    .opacity(path_op)
                    .flex_row()
                    .items_center()
                    .child(strike_label(ui, path_strike_eid(base, bp.id), pill_lbl, 11.0, brand_fg, skipped)),
            )
            .child(seq_el);
        lanes_row = lanes_row.child(lane);
        pi += 1;
    }

    kui_ui::div(ui)
        .relative()
        .flex_none()
        .flex_col()
        .items_center()
        .child(fork_canvas)
        .child(port_dot)
        .child(lanes_row)
}

recursive fn render_sequence_branch(
    ui: kui_ui::Ui&,
    base: u64,
    seq_id: i64,
    branch_id: const u8[:],
    path_idx: i64,
    lane_skipped: bool,
    fb: const FlowBuilder&,
    snap: const RuntimeSnapshot&,
    step_w: f32,
    narrow: bool,
    p: kui::ProPalette,
    rm: bool,
    depth: i64 = 1,
) -> kui_ui::El {
    var col = kui_ui::div(ui).flex_col().items_center().flex_none();
    if depth > MAX_TREE_DEPTH { return col; }

    var items: i64[..24] = [];
    if seq_id >= 0 && seq_id < g_arena.seqs.len {
        items = g_arena.seqs[seq_id].items;
    }

    // Branch lead '+' connector (28px compact)
    let lead_key = buf64(str("bstart-", branch_id, "-", path_idx));
    let lead_target = insert_branch(branch_id, path_idx, 0);
    var first_pulse: f32 = -1.0;
    if items.len > 0 {
        let first_idx = items[0];
        if first_idx >= 0 && first_idx < g_arena.steps.len {
            first_pulse = snap_get_incoming_pulse(snap, g_arena.steps[first_idx].id);
        }
    }
    col = col.child(render_connector(
        ui,
        base,
        lead_key,
        "Add step at start of branch",
        "在分支起点添加步骤",
        first_pulse,
        lane_skipped,
        true,
        fb.has_open_menu && target_eq(fb.open_menu, lead_target),
        fb.live_run.active,
        p,
        rm,
    ));

    var last_is_branch = false;
    var idx: i64 = 0;
    while idx < items.len {
        let s_idx = items[idx];
        if s_idx >= 0 && s_idx < g_arena.steps.len {
            let st = g_arena.steps[s_idx];
            if idx > 0 {
                let br_key = buf64(str("br-", branch_id, "-", path_idx, "-", idx));
                let br_target = insert_branch(branch_id, path_idx, idx);
                let pulse = snap_get_incoming_pulse(snap, st.id);
                col = col.child(render_connector(
                    ui,
                    base,
                    br_key,
                    "Add step in branch",
                    "在分支内添加步骤",
                    pulse,
                    lane_skipped,
                    false,
                    fb.has_open_menu && target_eq(fb.open_menu, br_target),
                    fb.live_run.active,
                    p,
                    rm,
                ));
            }
            let can_up = idx > 0;
            let can_down = idx + 1 < items.len;
            let is_sel = fb.has_selected && bytes_eq(fb.selected_id, st.id);
            let is_hov = fb.has_hovered && bytes_eq(fb.hovered_id, st.id);
            col = col.child(render_step_card(
                ui, base, st, step_w, can_up, can_down, true, is_sel, is_hov, fb.live_run.active, snap, p, rm,
            ));
            last_is_branch = st.kind == FlowStepKind.Branch;
            if st.kind == FlowStepKind.Branch && st.paths.len > 0 {
                col = col.child(render_branch_fork(ui, base, st, fb, snap, step_w, narrow, p, rm, depth + 1));
            }
        }
        idx += 1;
    }

    // Branch tail '+' connector (28px compact) when lane does not end in a Branch
    if !last_is_branch {
        let tail_key = buf64(str("btail-", branch_id, "-", path_idx));
        let tail_target = insert_branch(branch_id, path_idx, items.len);
        col = col.child(render_connector(
            ui,
            base,
            tail_key,
            "Add step at end",
            "在末尾追加步骤",
            -1.0,
            lane_skipped,
            true,
            fb.has_open_menu && target_eq(fb.open_menu, tail_target),
            fb.live_run.active,
            p,
            rm,
        ));
    }

    col
}

fn render_sequence_root(
    ui: kui_ui::Ui&,
    base: u64,
    steps_in: const FlowStep[:],
    fb: const FlowBuilder&,
    snap: const RuntimeSnapshot&,
    step_w: f32,
    narrow: bool,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    var col = kui_ui::div(ui).flex_col().items_center().flex_none();
    let min_move_idx: i64 = if steps_in.len > 0 && steps_in[0].kind == FlowStepKind.Trigger { 1 } else { 0 };

    var idx: i64 = 0;
    while idx < steps_in.len {
        let st = steps_in[idx];
        if idx > 0 {
            let prev_title = steps_in[idx - 1].title;
            let slot_key = buf64(str("root-", idx));
            let target = insert_root(idx);
            let pulse = snap_get_incoming_pulse(snap, st.id);
            let step_st, _, _, _ = snap_get_step_status(snap, st.id);
            let skipped = step_st == FlowRunStatus.Skipped;
            col = col.child(render_connector(
                ui,
                base,
                slot_key,
                str("Add a step after ", prev_title),
                "在此步骤后添加步骤",
                pulse,
                skipped,
                false,
                fb.has_open_menu && target_eq(fb.open_menu, target),
                fb.live_run.active,
                p,
                rm,
            ));
        }

        let can_up = idx > min_move_idx;
        let can_down = idx >= min_move_idx && idx + 1 < steps_in.len;
        let can_rm = !(idx == 0 && st.kind == FlowStepKind.Trigger && steps_in.len > 1);
        let is_sel = fb.has_selected && bytes_eq(fb.selected_id, st.id);
        let is_hov = fb.has_hovered && bytes_eq(fb.hovered_id, st.id);

        col = col.child(render_step_card(
            ui, base, st, step_w, can_up, can_down, can_rm, is_sel, is_hov, fb.live_run.active, snap, p, rm,
        ));

        if st.kind == FlowStepKind.Branch && st.paths.len > 0 {
            col = col.child(render_branch_fork(ui, base, st, fb, snap, step_w, narrow, p, rm, 1));
        }
        idx += 1;
    }

    // Root tail '+' connector (28px compact) when root does not end in a Branch
    let ends_branch = steps_in.len > 0 && steps_in[steps_in.len - 1].kind == FlowStepKind.Branch;
    if steps_in.len > 0 && !ends_branch {
        let tail_target = insert_root(steps_in.len);
        col = col.child(render_connector(
            ui,
            base,
            "root-tail",
            "Add step at end",
            "在末尾追加步骤",
            -1.0,
            false,
            true,
            fb.has_open_menu && target_eq(fb.open_menu, tail_target),
            fb.live_run.active,
            p,
            rm,
        ));
    }

    col
}

// --- Anchored 244px Floating Template Popover (1:1 Rust L1286-1378) ---

fn build_template_menu_items(
    ui: kui_ui::Ui&,
    base: u64,
    slot_key: const u8[:],
    templates_in: const FlowTemplate[:],
    interactive: bool,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let pop_bg = if p.dark { kui_ui::rgb(0x1f1f22) } else { p.card };
    var menu_col = kui_ui::div(ui)
        .w(MENU_W)
        .p(4.0)
        .rounded(10.0)
        .bg(pop_bg)
        .border_1()
        .border_color(p.line_strong)
        .shadow_lg()
        .flex_col()
        .gap(2.0);
    if interactive {
        menu_col = menu_col
            .id_u64(menu_eid(base, slot_key))
            .role(kgpui::Role.Group)
            .aria_label(kui::tr(ui, "Insert workflow step", "插入工作流步骤"));
    }

    var ti: i64 = 0;
    while ti < templates_in.len {
        let tpl = templates_in[ti];
        let t_title = kui::tr(ui, tpl.title, tpl.title_zh);
        let t_detail = kui::tr(ui, tpl.detail, tpl.detail_zh);
        let tile_ic = render_step_icon(ui, p, tpl.kind, tpl.icon.len > 0, tpl.icon, tpl.detail.len > 0, tpl.detail, false);
        let item_content = kui_ui::div(ui)
            .w_full()
            .min_h(38.0)
            .px_pad(8.0)
            .py_pad(4.0)
            .flex_row()
            .items_center()
            .gap(9.0)
            .child(tile_ic)
            .child(
                kui_ui::div(ui)
                    .flex_1()
                    .min_w_0()
                    .flex_col()
                    .child(
                        kui_ui::text_el(ui, t_title)
                            .text_size(12.5)
                            .font_medium()
                            .text_color(p.ink)
                            .truncate(),
                    )
                    .child(
                        kui_ui::text_el(ui, t_detail)
                            .text_size(11.0)
                            .text_color(p.muted)
                            .truncate(),
                    ),
            );
        if interactive {
            menu_col = menu_col.child(
                build_tactile_btn(
                    ui,
                    tpl_eid(base, slot_key, ti),
                    t_title,
                    6.0,
                    kgpui::transparent_black(),
                    p.hover,
                    kgpui::transparent_black(),
                    kgpui::transparent_black(),
                    false,
                    item_content,
                    p,
                    rm,
                )
                .w_full(),
            );
        } else {
            menu_col = menu_col.child(item_content);
        }
        ti += 1;
    }

    menu_col
}

fn render_template_popover(
    ui: kui_ui::Ui&,
    base: u64,
    slot_key: const u8[:],
    templates_in: const FlowTemplate[:],
    interactive: bool,
    pop_amt: f32,
    avail_w: f32,
    canvas_h: f32,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let menu_col = build_template_menu_items(ui, base, slot_key, templates_in, interactive, p, rm);
    let outer_b = ui.bounds_of(outer_eid(base));
    let plus_b = ui.bounds_of(plus_eid(base, slot_key));

    let est_menu_h: f32 = 8.0 + templates_in.len * 40.0;
    let outer_w: f32 = if outer_b.size.width > 20.0 { outer_b.size.width } else { avail_w };
    let outer_h: f32 = if outer_b.size.height > 40.0 { outer_b.size.height } else { canvas_h + 74.0 };

    var left_px: f32 = max(4.0, (outer_w - MENU_W) * 0.5);
    var top_px: f32 = 96.0;
    if plus_b.size.width > 0.0 && outer_b.size.width > 0.0 {
        let plus_cx = plus_b.origin.x + plus_b.size.width * 0.5 - outer_b.origin.x;
        let raw_x = plus_cx - MENU_W * 0.5;
        left_px = kui_ui::clampf(raw_x, 4.0, max(4.0, outer_w - MENU_W - 4.0));
        let below_y = (plus_b.origin.y + plus_b.size.height + 6.0) - outer_b.origin.y;
        let above_y = (plus_b.origin.y - est_menu_h - 6.0) - outer_b.origin.y;
        if below_y + est_menu_h <= outer_h + 24.0 || above_y < 4.0 {
            top_px = max(4.0, below_y);
        } else {
            top_px = above_y;
        }
    } else {
        ui.request_animation_frame();
    }

    let glide_dy: f32 = if rm { 0.0 } else { 4.0 * (1.0 - pop_amt) };
    kui_ui::div(ui)
        .absolute()
        .left(left_px)
        .top(top_px + glide_dy)
        .opacity(pop_amt)
        .overlay()
        .z_index(25)
        .child(menu_col)
}

// --- Loading, Header, Empty & Footer Renderers ---

fn render_loading(ui: kui_ui::Ui&, base: u64, avail_w: f32, started_at: f64, rm: bool) -> kui_ui::El {
    if !rm { ui.request_animation_frame(); }
    let elapsed_s = max(0.0, (kui_ui::now_secs() - started_at) as f32);
    let raw = elapsed_s / 1.4;
    let phase = raw - floor(raw);
    let bar_w = min(256.0, max(160.0, avail_w - 24.0));
    let head_left_w = min(190.0, max(100.0, avail_w - 110.0));

    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .flex_row()
        .justify_center()
        .child(
            kui_ui::div(ui)
                .id_u64(loading_eid(base))
                .w_full()
                .max_w(640.0)
                .flex_col()
                .items_center()
                .gap(16.0)
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .flex_row()
                        .items_center()
                        .justify_between()
                        .child(kui::pro_skeleton_bar_shimmer(ui, head_left_w, 16.0, 5.0, phase))
                        .child(kui::pro_skeleton_bar_shimmer(ui, 84.0, 28.0, 6.0, phase + 0.10)),
                )
                .child(kui::pro_skeleton_bar_shimmer(ui, bar_w, 92.0, 8.0, phase + 0.15))
                .child(kui::pro_skeleton_bar_shimmer(ui, bar_w, 92.0, 8.0, phase + 0.25))
                .child(kui::pro_skeleton_bar_shimmer(ui, bar_w, 92.0, 8.0, phase + 0.35)),
        )
}

fn render_header(
    ui: kui_ui::Ui&,
    base: u64,
    fb: const FlowBuilder&,
    total_steps: i64,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    let is_running = fb.live_run.active;
    let can_run = fb.root_steps.len > 0 && !fb.empty;
    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1e) } else { p.card };
    let btn_label = if is_running { kui::tr(ui, "Stop", "停止") } else { kui::tr(ui, "Test run", "测试运行") };
    let rest_bg = if is_running { card_bg } else { p.primary };
    let hover_bg = if is_running { p.chip_hover } else { kui::pro_mix_color(p.primary, p.on_primary, 0.12) };
    let rest_bdr = if is_running { p.line_strong } else { p.primary };
    let fg_c = if is_running { p.ink } else { p.on_primary };

    let run_btn = if can_run {
        let icon_el = if is_running {
            kui_ui::div(ui).size(9.0).flex_none().rounded(2.0).bg(p.ink)
        } else {
            kui::pro_icon(ui, kui::ProIcon.Play, 11.5, p.on_primary)
        };
        build_tactile_btn(
            ui,
            run_btn_eid(base),
            btn_label,
            6.0,
            rest_bg,
            hover_bg,
            rest_bdr,
            rest_bdr,
            false,
            kui_ui::div(ui)
                .h(28.0)
                .px_pad(10.0)
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(icon_el)
                .child(kui::pro_swap_label(ui, run_btn_lbl_eid(base), btn_label, 12.5, fg_c, true)),
            p,
            rm,
        )
    } else {
        kui_ui::div(ui)
            .id_u64(run_btn_eid(base))
            .role(kgpui::Role.Button)
            .aria_label(btn_label)
            .disabled(true)
            .tab_index(-1)
            .h(28.0)
            .px_pad(10.0)
            .rounded(6.0)
            .bg(p.primary)
            .opacity(0.42)
            .flex_none()
            .flex_row()
            .items_center()
            .gap(6.0)
            .child(kui::pro_icon(ui, kui::ProIcon.Play, 11.5, p.on_primary))
            .child(
                kui_ui::text_el(ui, btn_label)
                    .text_size(12.5)
                    .font_medium()
                    .text_color(p.on_primary)
                    .whitespace_nowrap(),
            )
    };

    let steps_sfx = kui::tr(ui, " steps", " 个步骤");
    kui_ui::div(ui)
        .w_full()
        .min_h(32.0)
        .mb(6.0)
        .flex_row()
        .items_center()
        .justify_between()
        .gap(12.0)
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .flex_row()
                .items_center()
                .gap(8.0)
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, fb.name, fb.name_zh))
                        .text_size(13.0)
                        .font_medium()
                        .text_color(p.strong)
                        .truncate(),
                )
                .child(rolling_number_el(
                    ui,
                    step_count_eid(base),
                    total_steps,
                    0,
                    "",
                    steps_sfx,
                    12.0,
                    false,
                    p.muted,
                )),
        )
        .child(run_btn)
}

fn render_empty_state(ui: kui_ui::Ui&, base: u64, canvas_h: f32, p: kui::ProPalette, rm: bool) -> kui_ui::El {
    let cta_lbl = kui::tr(ui, "Load onboarding flow", "加载示例工作流");
    let cta_btn = build_tactile_btn(
        ui,
        add_trigger_eid(base),
        cta_lbl,
        7.0,
        p.card,
        p.chip_hover,
        p.line_strong,
        p.line_strong,
        false,
        kui_ui::div(ui)
            .h(30.0)
            .px_pad(12.0)
            .flex_row()
            .items_center()
            .justify_center()
            .child(
                kui_ui::text_el(ui, cta_lbl)
                    .text_size(12.5)
                    .font_medium()
                    .text_color(p.ink)
                    .whitespace_nowrap(),
            ),
        p,
        rm,
    );

    kui_ui::div(ui)
        .id_u64(empty_eid(base))
        .w_full()
        .h(canvas_h)
        .flex_col()
        .items_center()
        .justify_center()
        .child(
            kui::pro_empty_state(
                ui,
                kui::ProIcon.Bolt,
                kui::tr(ui, "Start with a trigger", "从触发器开始构建工作流"),
                kui::tr(
                    ui,
                    "Add a signup, webhook, or schedule trigger to assemble your automation.",
                    "添加表单、Webhook 或定时触发器，原地编排后续智能体与条件分支。",
                ),
            )
            .child(kui_ui::div(ui).mt(4.0).child(cta_btn)),
        )
}

fn render_footer(
    ui: kui_ui::Ui&,
    base: u64,
    fb: const FlowBuilder&,
    snap: const RuntimeSnapshot&,
    p: kui::ProPalette,
    rm: bool,
) -> kui_ui::El {
    var left_foot = kui_ui::div(ui).flex_1().min_w_0().flex_row().items_center().gap(8.0);
    if snap.has_banner {
        if has_status_pill(FlowStepKind.Action, snap.banner_status) {
            left_foot = left_foot.child(render_status_pill(ui, base, "foot-banner", p, FlowStepKind.Action, snap.banner_status));
        }
        left_foot = left_foot.child(
            kui_ui::text_el(ui, snap.banner_msg)
                .text_size(12.0)
                .text_color(p.muted)
                .truncate(),
        );
    } else if fb.has_selected && fb.selected_id.len > 0 {
        let sel_txt: u8[..128] = if is_ui_zh(ui) {
            var b: u8[..128] = [];
            let s = str("已选 ", fb.selected_id, " · ⌥↑↓ 调整顺序 · ⌫ 删除");
            b.append(s[0..utf8_clip(s, 128)]);
            b
        } else {
            var b: u8[..128] = [];
            let s = str("Selected ", fb.selected_id, " · ⌥↑↓ reorder · ⌫ remove");
            b.append(s[0..utf8_clip(s, 128)]);
            b
        };
        left_foot = left_foot.child(
            kui_ui::text_el(ui, sel_txt)
                .text_size(12.0)
                .text_color(p.muted)
                .truncate(),
        );
    } else {
        left_foot = left_foot.child(
            kui_ui::text_el(
                ui,
                kui::tr(
                    ui,
                    "Click + on any connector to insert a step, or Test run to trace live",
                    "点击任意连线上的 + 插入步骤，或点击“测试运行”观察脉冲执行",
                ),
            )
            .text_size(12.0)
            .text_color(p.muted)
            .truncate(),
        );
    }

    var footer = kui_ui::div(ui)
        .w_full()
        .min_h(32.0)
        .mt(4.0)
        .flex_row()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(left_foot);

    if fb.can_undo() {
        let undo_lbl = kui::tr(ui, "Undo", "撤销");
        let undo_btn = build_tactile_btn(
            ui,
            undo_btn_eid(base),
            undo_lbl,
            7.0,
            p.card,
            p.chip_hover,
            p.line_strong,
            p.line_strong,
            false,
            kui_ui::div(ui)
                .h(28.0)
                .px_pad(9.0)
                .flex_row()
                .items_center()
                .gap(5.0)
                .child(kui::pro_icon(ui, kui::ProIcon.Undo, 13.0, p.ink))
                .child(
                    kui_ui::text_el(ui, undo_lbl)
                        .text_size(12.5)
                        .font_medium()
                        .text_color(p.ink)
                        .whitespace_nowrap(),
                ),
            p,
            rm,
        );
        footer = footer.child(undo_btn);
    }

    footer
}

// --- Interaction & Keyboard Dispatcher ---

fn check_hover_step(ui: const kui_ui::Ui&, base: u64, step_ids: const u8[..40][:]) -> bool, u8[..40] {
    var idx: i64 = 0;
    while idx < step_ids.len {
        let sid = step_ids[idx];
        if ui.is_hovered(card_eid(base, sid))
            || ui.is_hovered(tools_bar_eid(base, sid))
            || ui.is_hovered(up_eid(base, sid))
            || ui.is_hovered(dn_eid(base, sid))
            || ui.is_hovered(rm_eid(base, sid))
        {
            return true, sid;
        }
        idx += 1;
    }
    return false, buf40("");
}

fn find_flat_pos(flat: const u8[..40][:], needle: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < flat.len {
        if bytes_eq(flat[idx], needle) { return idx; }
        idx += 1;
    }
    -1
}

fn handle_keyboard(fb: FlowBuilder&, ui: const kui_ui::Ui&, flat: const u8[..40][:], zh: bool) {
    var ei: i64 = 0;
    while ei < ui.events.len {
        let ev = ui.events[ei];
        if ev.kind == kui_ui::UiEventKind.KeyDown {
            let k = ui.event_key_name(ev);
            if (ev.meta || ev.ctrl) && (bytes_eq(k, "z") || bytes_eq(k, "Z")) {
                let _ = undo(fb, zh);
                return;
            }
            if ev.alt && fb.has_selected && fb.selected_id.len > 0 {
                if bytes_eq(k, "Up") || bytes_eq(k, "ArrowUp") || bytes_eq(k, "up") || bytes_eq(k, "arrowup") {
                    let _ = move_step(fb, fb.selected_id, -1);
                    return;
                }
                if bytes_eq(k, "Down") || bytes_eq(k, "ArrowDown") || bytes_eq(k, "down") || bytes_eq(k, "arrowdown") {
                    let _ = move_step(fb, fb.selected_id, 1);
                    return;
                }
            }
            if !ev.alt && !ev.meta && !ev.ctrl {
                if (bytes_eq(k, "Up") || bytes_eq(k, "ArrowUp") || bytes_eq(k, "up") || bytes_eq(k, "arrowup")) && flat.len > 0 {
                    let cur = if fb.has_selected { find_flat_pos(flat, fb.selected_id) } else { -1 };
                    let next = if cur < 0 { 0 } else if cur > 0 { cur - 1 } else { 0 };
                    select_step(fb, flat[next]);
                    return;
                }
                if (bytes_eq(k, "Down") || bytes_eq(k, "ArrowDown") || bytes_eq(k, "down") || bytes_eq(k, "arrowdown")) && flat.len > 0 {
                    let cur = if fb.has_selected { find_flat_pos(flat, fb.selected_id) } else { -1 };
                    let next = if cur < 0 { 0 } else { min(cur + 1, flat.len - 1) };
                    select_step(fb, flat[next]);
                    return;
                }
                if (bytes_eq(k, "Home") || bytes_eq(k, "home")) && flat.len > 0 {
                    select_step(fb, flat[0]);
                    return;
                }
                if (bytes_eq(k, "End") || bytes_eq(k, "end")) && flat.len > 0 {
                    select_step(fb, flat[flat.len - 1]);
                    return;
                }
                if bytes_eq(k, "Backspace") || bytes_eq(k, "Delete") || bytes_eq(k, "backspace") || bytes_eq(k, "delete") {
                    if fb.has_selected && fb.selected_id.len > 0 {
                        let sel_copy = fb.selected_id;
                        let _ = remove_step(fb, sel_copy, zh);
                        return;
                    }
                }
                if bytes_eq(k, "Escape") || bytes_eq(k, "escape") {
                    if fb.has_open_menu {
                        fb.has_open_menu = false;
                    } else if fb.has_selected {
                        select_step(fb, "");
                    }
                    return;
                }
            }
        }
        ei += 1;
    }
}

fn handle_interactions(fb: FlowBuilder&, ui: kui_ui::Ui&, base: u64) {
    let zh = is_ui_zh(ui);

    // 1. Empty state CTA ("Load onboarding flow")
    if (fb.empty || fb.root_steps.len == 0) && was_activated(ui, add_trigger_eid(base)) {
        fb.empty = false;
        fb.root_steps = default_onboarding_steps();
        fb.live_run.active = false;
        fb.last_finished_status.resize(0);
        fb.has_open_menu = false;
        push_event(fb, FlowBuilderEvent.StepsChanged {
            step_count: count_flow_steps(fb.root_steps),
            root_count: fb.root_steps.len,
        });
        return;
    }

    // 2. Test run / Stop button
    if fb.root_steps.len > 0 && !fb.empty && was_activated(ui, run_btn_eid(base)) {
        if fb.live_run.active {
            stop_test_run(fb);
        } else {
            start_test_run(fb);
        }
        return;
    }

    // 3. Undo button
    if fb.can_undo() && was_activated(ui, undo_btn_eid(base)) {
        let _ = undo(fb, zh);
        return;
    }

    // Snapshot step IDs & active connector slots BEFORE mutations
    var flat: u8[..40][..64] = [];
    flatten_step_ids(fb.root_steps, flat);
    var slots: ConnectorSlot[..64] = [];
    collect_connector_slots(fb.root_steps, slots);

    // Update live hover state for spotlight & floating tools overlay
    let hov_found, hov_sid = check_hover_step(ui, base, flat);
    fb.has_hovered = hov_found;
    fb.hovered_id = hov_sid;

    // 4. Open template popover item clicks
    var active_menu_key = buf64("");
    if fb.has_open_menu && !fb.live_run.active {
        active_menu_key = find_slot_key_for_target(slots, fb.open_menu);
        if active_menu_key.len > 0 {
            var ti: i64 = 0;
            while ti < fb.templates.len {
                if was_activated(ui, tpl_eid(base, active_menu_key, ti)) {
                    let target_copy = fb.open_menu;
                    let step = instantiate_template(fb, fb.templates[ti]);
                    insert_step_at(fb, target_copy, step, zh);
                    return;
                }
                ti += 1;
            }
        }
    }

    // 5. Floating card action buttons (Up / Down / Remove) take priority over card click
    if !fb.live_run.active {
        var si: i64 = 0;
        while si < flat.len {
            let sid = flat[si];
            if was_activated(ui, up_eid(base, sid)) {
                let _ = move_step(fb, sid, -1);
                return;
            }
            if was_activated(ui, dn_eid(base, sid)) {
                let _ = move_step(fb, sid, 1);
                return;
            }
            if was_activated(ui, rm_eid(base, sid)) {
                let _ = remove_step(fb, sid, zh);
                return;
            }
            si += 1;
        }
    }

    // 6. Connector '+' buttons (disabled during live run)
    if !fb.live_run.active {
        var ci: i64 = 0;
        while ci < slots.len {
            let sl = slots[ci];
            if was_activated(ui, plus_eid(base, sl.key)) {
                if fb.has_open_menu && target_eq(fb.open_menu, sl.target) {
                    fb.has_open_menu = false;
                } else {
                    fb.open_menu = sl.target;
                    fb.has_open_menu = true;
                    fb.last_open_menu = sl.target;
                    fb.has_last_open_menu = true;
                    fb.last_open_menu_key = sl.key;
                }
                return;
            }
            ci += 1;
        }
    }

    // 7. Step card click toggles selection
    var ki: i64 = 0;
    while ki < flat.len {
        let sid = flat[ki];
        if was_activated(ui, card_eid(base, sid)) {
            if fb.has_selected && bytes_eq(fb.selected_id, sid) {
                select_step(fb, "");
            } else {
                select_step(fb, sid);
            }
            return;
        }
        ki += 1;
    }

    // 8. Click-outside dismissal of open template popover
    if fb.has_open_menu && active_menu_key.len > 0 {
        let m_bounds = ui.bounds_of(menu_eid(base, active_menu_key));
        let p_bounds = ui.bounds_of(plus_eid(base, active_menu_key));
        var clicked_outside = false;
        var ei: i64 = 0;
        while ei < ui.events.len {
            let ev = ui.events[ei];
            if ev.kind == kui_ui::UiEventKind.MouseDown && ev.button == 1 {
                if !point_in_bounds(m_bounds, ev.x, ev.y) && !point_in_bounds(p_bounds, ev.x, ev.y) {
                    clicked_outside = true;
                    break;
                }
            }
            ei += 1;
        }
        if !clicked_outside && ui.clicked_eid != 0
            && ui.clicked_eid != menu_eid(base, active_menu_key)
            && ui.clicked_eid != plus_eid(base, active_menu_key)
        {
            clicked_outside = true;
        }
        if clicked_outside {
            fb.has_open_menu = false;
        }
    }

    // 9. Keyboard navigation & shortcuts
    handle_keyboard(fb, ui, flat, zh);
}

// --- Max Fork Width Helper (for horizontal overflow guard with 3+ lanes on desktop) ---

recursive fn max_branch_lanes_seq(seq_id: i64, depth: i64 = 0) -> i64 {
    if seq_id < 0 || seq_id >= g_arena.seqs.len || depth > MAX_TREE_DEPTH { return 1; }
    let items = g_arena.seqs[seq_id].items;
    var best: i64 = 1;
    var idx: i64 = 0;
    while idx < items.len {
        let s_idx = items[idx];
        if s_idx >= 0 && s_idx < g_arena.steps.len {
            let st = g_arena.steps[s_idx];
            if st.kind == FlowStepKind.Branch && st.paths.len > best {
                best = st.paths.len;
            }
            var pi: i64 = 0;
            while pi < st.paths.len {
                let sub = max_branch_lanes_seq(st.paths[pi].steps_seq, depth + 1);
                if sub > best { best = sub; }
                pi += 1;
            }
        }
        idx += 1;
    }
    best
}

fn max_branch_lanes(steps_in: const FlowStep[:]) -> i64 {
    var best: i64 = 1;
    var idx: i64 = 0;
    while idx < steps_in.len {
        let st = steps_in[idx];
        if st.kind == FlowStepKind.Branch && st.paths.len > best {
            best = st.paths.len;
        }
        var pi: i64 = 0;
        while pi < st.paths.len {
            let sub = max_branch_lanes_seq(st.paths[pi].steps_seq, 1);
            if sub > best { best = sub; }
            pi += 1;
        }
        idx += 1;
    }
    best
}

// --- Main Render Entrypoint ---

fn render(fb: FlowBuilder&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = ui.reduced_motion || kui::disabled_motion();
    let base = kui_ui::eid_hash(if fb.id_buf.len > 0 { fb.id_buf } else { "flow-builder" });

    // Measure available container width for responsive narrow layout on mobile (390x760)
    let measured_outer = ui.bounds_of(outer_eid(base)).size.width;
    let vp_changed = abs(ui.viewport_w - fb.last_vp_w) > 0.5;
    fb.last_vp_w = ui.viewport_w;
    let est_w = min(620.0, max(240.0, ui.viewport_w));
    var avail_w: f32 = est_w;
    if measured_outer > 20.0 && !vp_changed {
        avail_w = measured_outer;
    }
    fb.measured_width = avail_w;

    if fb.loading {
        return render_loading(ui, base, avail_w, fb.started_at, rm);
    }

    handle_interactions(fb, ui, base);

    let snap = sample_runtime(fb, ui, base, rm);
    let elapsed_ms = max(0.0, (kui_ui::now_secs() - fb.started_at) as f32) * 1000.0;
    if (fb.live_run.active || snap_has_any_running(snap) || elapsed_ms < 850.0) && !rm {
        ui.request_animation_frame();
    }

    let total_steps = total_step_count(fb);
    let header = render_header(ui, base, fb, total_steps, p, rm);

    let narrow = avail_w < 584.0;
    let step_w: f32 = if narrow { min(STEP_W, max(200.0, avail_w - 28.0)) } else { STEP_W };
    let needs_x_scroll = !narrow && (max_branch_lanes(fb.root_steps) * LANE_W > avail_w - 16.0);

    let canvas_body = if fb.empty || fb.root_steps.len == 0 {
        render_empty_state(ui, base, fb.canvas_height, p, rm)
    } else {
        let flow_tree = render_sequence_root(ui, base, fb.root_steps, fb, snap, step_w, narrow, p, rm);
        var sc = kui_ui::div(ui)
            .id_u64(canvas_eid(base))
            .role(kgpui::Role.Group)
            .aria_label(kui::tr(ui, "Workflow steps", "工作流步骤画布"))
            .tab_index(0)
            .w_full()
            .h(fb.canvas_height)
            .overflow_y_scroll()
            .focus_ring(p.focus);
        if needs_x_scroll {
            sc = sc.overflow_x_scroll();
        }
        sc.child(
            kui_ui::div(ui)
                .w_full()
                .py_pad(12.0)
                .px_pad(8.0)
                .flex_col()
                .items_center()
                .child(flow_tree),
        )
    };

    var canvas_wrap = kui_ui::div(ui)
        .relative()
        .w_full()
        .child(canvas_body);

    // Floating auto-dismissing toast (`pro_timed_toast`) above the footer so it never occludes `Undo`
    if fb.toast_msg.len > 0 && fb.toast_timer.started >= 0.0 {
        canvas_wrap = canvas_wrap.child(
            kui::pro_timed_toast(ui, toast_eid(base), fb.toast_timer, fb.toast_msg)
                .overlay()
                .z_index(30),
        );
    }

    let footer = render_footer(ui, base, fb, snap, p, rm);

    var outer = kui_ui::div(ui)
        .id_u64(outer_eid(base))
        .relative()
        .w_full()
        .max_w(620.0)
        .flex_col()
        .child(header)
        .child(canvas_wrap)
        .child(footer);

    // Anchored 244px floating template popover with pro_phase presence animation
    var slots_now: ConnectorSlot[..64] = [];
    collect_connector_slots(fb.root_steps, slots_now);
    var pop_key = buf64("");
    if fb.has_open_menu && !fb.live_run.active {
        pop_key = find_slot_key_for_target(slots_now, fb.open_menu);
        if pop_key.len > 0 {
            fb.last_open_menu_key = pop_key;
        }
    } else if fb.has_last_open_menu && fb.last_open_menu_key.len > 0 {
        pop_key = fb.last_open_menu_key;
    }
    if pop_key.len > 0 {
        let show_pop = fb.has_open_menu && !fb.live_run.active && find_slot_key_for_target(slots_now, fb.open_menu).len > 0;
        let pop_amt = kui::pro_phase(ui, menu_pop_eid(base, pop_key), show_pop, 0.16, 0.12);
        if show_pop || pop_amt > 0.005 {
            outer = outer.child(render_template_popover(
                ui, base, pop_key, fb.templates, show_pop, pop_amt, avail_w, fb.canvas_height, p, rm,
            ));
        }
    }

    kui_ui::div(ui)
        .id_u64(base)
        .relative()
        .w_full()
        .flex_row()
        .justify_center()
        .child(outer)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: FlowBuilder[>..] = [];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("flow-builder"); }
    buf48(str("flow-builder-", slot))
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let _slot_idx = slot;
    while previews.len <= _slot_idx { previews.push(FlowBuilder {}); }
    let fb .= previews[_slot_idx];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        fb = new(sid);
    }
    fb.render(ui)
}
