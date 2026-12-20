// ApprovalGates — Stacked deck of pending agent approval requests with inline
// diff/payload editing, held-step tracking, prev/next pager, and decided log.
// 1:1 source-level, visual, layout, motion, responsive, and interaction pure-K port of upstream KUI:
//   - registry/src/components/approval_gates.rs (commit 1bc549e)
//   - apps/story/src/extra_story/affect_pro.rs (L1008-1018)

namespace kui_approval_gates;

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
import primitives.clipboard;
import primitives.editor;
import components.pro_chrome;

// --- Constants & Capacity Limits ---

const TAU_F: f32 = 6.2831853;
const MAX_GATES: i64 = 12;
const MAX_DIFF_FILES: i64 = 4;
const MAX_DIFF_LINES: i64 = 16;
const MAX_CONTEXT: i64 = 8;
const MAX_HOLDS: i64 = 8;
const MAX_EVENTS: i64 = 16;

// Exact upstream SVG fragments (`approval_gates.rs` L31-32)
const STACK_MARK_SVG: const u8[:] = "<rect x=\"3.4\" y=\"1.6\" width=\"9.2\" height=\"3\" rx=\"1.2\" fill=\"currentColor\" opacity=\"0.3\"></rect><rect x=\"2.2\" y=\"3.6\" width=\"11.6\" height=\"3.4\" rx=\"1.3\" fill=\"currentColor\" opacity=\"0.55\"></rect><rect x=\"1\" y=\"6.2\" width=\"14\" height=\"8.2\" rx=\"2\" fill=\"currentColor\"></rect>";
const MINI_CROSS_SVG: const u8[:] = "<path d=\"M4.8 4.8 11.2 11.2M11.2 4.8 4.8 11.2\" stroke=\"currentColor\" stroke-width=\"1.9\" stroke-linecap=\"round\"></path>";

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:approval_gates:slot0",  "demo:approval_gates:slot1",
    "demo:approval_gates:slot2",  "demo:approval_gates:slot3",
    "demo:approval_gates:slot4",  "demo:approval_gates:slot5",
    "demo:approval_gates:slot6",  "demo:approval_gates:slot7",
    "demo:approval_gates:slot8",  "demo:approval_gates:slot9",
    "demo:approval_gates:slot10", "demo:approval_gates:slot11",
    "demo:approval_gates:slot12", "demo:approval_gates:slot13",
    "demo:approval_gates:slot14", "demo:approval_gates:slot15",
];

// --- Deterministic ElementId Helpers (matching `pro_eid(&self.id, ...)` in `approval_gates.rs`) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn col_eid(base: u64) -> u64 { eid_key(base, "col") }
fn summary_eid(base: u64) -> u64 { eid_key(base, "summary") }
fn top_reset_eid(base: u64) -> u64 { eid_key(base, "top-reset") }
fn sum_pill_lbl_eid(base: u64) -> u64 { eid_key(base, "sum-pill-lbl") }
fn open_num_eid(base: u64) -> u64 { eid_key(base, "open-num") }
fn decided_num_eid(base: u64) -> u64 { eid_key(base, "decided-num") }
fn run_sum_lbl_eid(base: u64) -> u64 { eid_key(base, "run-sum-lbl") }
fn gates_prog_bar_eid(base: u64) -> u64 { eid_key(base, "gates-prog-bar") }
fn peek_eid(base: u64, k: i64) -> u64 { eid_key(base, str("peek-", k)) }
fn front_card_eid(base: u64) -> u64 { eid_key(base, "front-card") }
fn active_diff_eid(base: u64) -> u64 { eid_key(base, "active-diff") }
fn active_inp_eid(base: u64) -> u64 { eid_key(base, "active-inp") }
fn payload_editor_eid(base: u64) -> u64 { eid_key(base, "payload-ed") }
fn gate_edit_phase_eid(base: u64) -> u64 { eid_key(base, "gate-edit-phase") }
fn gate_edit_fold_eid(base: u64) -> u64 { eid_key(base, "gate-edit-fold") }
fn gate_ro_phase_eid(base: u64) -> u64 { eid_key(base, "gate-ro-phase") }
fn gate_ro_fold_eid(base: u64) -> u64 { eid_key(base, "gate-ro-fold") }
fn ctx_btn_eid(base: u64) -> u64 { eid_key(base, "ctx-btn") }
fn ctx_phase_eid(base: u64) -> u64 { eid_key(base, "ctx-phase") }
fn ctx_fold_eid(base: u64) -> u64 { eid_key(base, "ctx-fold") }
fn gate_step_tx_eid(base: u64) -> u64 { eid_key(base, "gate-step-tx") }
fn edit_btn_eid(base: u64) -> u64 { eid_key(base, "edit-gate-btn") }
fn reject_btn_eid(base: u64) -> u64 { eid_key(base, "reject-gate-btn") }
fn approve_btn_eid(base: u64) -> u64 { eid_key(base, "approve-gate-btn") }
fn prev_gate_eid(base: u64) -> u64 { eid_key(base, "prev-gate") }
fn next_gate_eid(base: u64) -> u64 { eid_key(base, "next-gate") }
fn gate_page_lbl_eid(base: u64) -> u64 { eid_key(base, "gate-page-lbl") }
fn open_deck_phase_eid(base: u64) -> u64 { eid_key(base, "open-deck-phase") }
fn open_deck_fold_eid(base: u64) -> u64 { eid_key(base, "open-deck-fold") }
fn cleared_deck_phase_eid(base: u64) -> u64 { eid_key(base, "cleared-deck-phase") }
fn cleared_deck_fold_eid(base: u64) -> u64 { eid_key(base, "cleared-deck-fold") }
fn all_clear_chk_eid(base: u64) -> u64 { eid_key(base, "all-clear-chk") }
fn empty_replay_eid(base: u64) -> u64 { eid_key(base, "empty-replay") }
fn toast_eid(base: u64) -> u64 { eid_key(base, "toast") }

fn dec_row_eid(base: u64, gid: const u8[:]) -> u64 {
    eid_key(base, str("dec-row-", gid))
}

fn dec_chk_eid(base: u64, gid: const u8[:]) -> u64 {
    eid_key(base, str("dec-chk-", gid))
}

fn dec_fold_phase_eid(base: u64, gid: const u8[:]) -> u64 {
    eid_key(base, str("dec-fold-phase-", gid))
}

fn dec_fold_eid(base: u64, gid: const u8[:]) -> u64 {
    eid_key(base, str("dec-fold-", gid))
}

fn dec_entry_phase_eid(base: u64, gid: const u8[:]) -> u64 {
    eid_key(base, str("dec-entry-phase-", gid))
}

fn dec_entry_eid(base: u64, gid: const u8[:]) -> u64 {
    eid_key(base, str("dec-entry-", gid))
}

// --- UTF-8 Safe Bounded Buffer & String Helpers ---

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

fn bytes_eq(lhs: const u8[:], rhs: const u8[:]) -> bool {
    if lhs.len != rhs.len { return false; }
    var idx: i64 = 0;
    while idx < lhs.len {
        if lhs[idx] != rhs[idx] { return false; }
        idx += 1;
    }
    true
}

fn ascii_lower(ch: u8) -> u8 {
    if ch >= 'A' && ch <= 'Z' { ch + 32 } else { ch }
}

fn str_eq_ci(lhs: const u8[:], rhs: const u8[:]) -> bool {
    if lhs.len != rhs.len { return false; }
    var idx: i64 = 0;
    while idx < lhs.len {
        if ascii_lower(lhs[idx]) != ascii_lower(rhs[idx]) { return false; }
        idx += 1;
    }
    true
}

fn str_contains_ci(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 || needle.len > hay.len { return false; }
    let limit = hay.len - needle.len + 1;
    var i: i64 = 0;
    while i < limit {
        var matched = true;
        var j: i64 = 0;
        while j < needle.len {
            if ascii_lower(hay[i + j]) != ascii_lower(needle[j]) {
                matched = false;
                break;
            }
            j += 1;
        }
        if matched { return true; }
        i += 1;
    }
    false
}

fn is_ascii_ws(ch: u8) -> bool {
    ch == ' ' || ch == '\t' || ch == '\r' || ch == '\n'
}

fn trim_ws(src: const u8[:]) -> const u8[:] {
    var lo: i64 = 0;
    while lo < src.len && is_ascii_ws(src[lo]) { lo += 1; }
    var hi: i64 = src.len;
    while hi > lo && is_ascii_ws(src[hi - 1]) { hi -= 1; }
    src[lo..hi]
}

fn frac_f32(val: f32) -> f32 {
    let fl = floor(val as f64) as f32;
    val - fl
}

fn clamp_f32(val: f32, lo: f32, hi: f32) -> f32 {
    if val < lo { return lo; }
    if val > hi { return hi; }
    val
}

// --- Public Domain Types & Builders (1:1 Rust Parity) ---

// Category of action gated by an `ApprovalGate`.
enum GateKind {
    Tool,
    File,
    Agent,
    Message,
}

fn gate_kind_label(ui: const kui_ui::Ui&, kind: GateKind) -> const u8[:] {
    match kind {
        Tool => kui::tr(ui, "Tool call", "工具调用"),
        File => kui::tr(ui, "File change", "文件变更"),
        Agent => kui::tr(ui, "Sub-agent", "子智能体"),
        Message => kui::tr(ui, "Outbound message", "外发消息"),
    }
}

// Resolution state of a single `ApprovalGate`.
enum GateStatus {
    Open,
    Approved,
    Edited,
    Rejected,
}

// Decision action chosen by the user on an open `ApprovalGate`.
enum GateDecision {
    Approved,
    Edited,
    Rejected,
}

// Line classification inside a `GateFileDiff`.
enum GateDiffLineKind {
    Context,
    Add,
    Del,
}

// Single line inside a `GateFileDiff`.
struct GateDiffLine {
    kind: GateDiffLineKind = GateDiffLineKind.Context,
    text: u8[..128] = [],
}

fn diff_context(text: const u8[:]) -> GateDiffLine {
    GateDiffLine {
        kind: GateDiffLineKind.Context,
        text: buf128(text),
    }
}

fn diff_add(text: const u8[:]) -> GateDiffLine {
    GateDiffLine {
        kind: GateDiffLineKind.Add,
        text: buf128(text),
    }
}

fn diff_del(text: const u8[:]) -> GateDiffLine {
    GateDiffLine {
        kind: GateDiffLineKind.Del,
        text: buf128(text),
    }
}

// Per-file diff preview attached to an `ApprovalGate`.
struct GateFileDiff {
    file: u8[..96] = [],
    lines: GateDiffLine[..16] = [],
}

fn file_diff(file_path: const u8[:]) -> GateFileDiff {
    GateFileDiff {
        file: buf96(file_path),
        lines: [],
    }
}

fn file_diff_new(file_path: const u8[:], lines: const GateDiffLine[:]) -> GateFileDiff {
    var out = file_diff(file_path);
    var idx: i64 = 0;
    while idx < lines.len && out.lines.len < MAX_DIFF_LINES {
        out.lines.push(lines[idx]);
        idx += 1;
    }
    out
}

fn with_line(df: GateFileDiff, line: GateDiffLine) -> GateFileDiff {
    var out = df;
    if out.lines.len < MAX_DIFF_LINES {
        out.lines.push(line);
    }
    out
}

fn with_lines(df: GateFileDiff, lines: const GateDiffLine[:]) -> GateFileDiff {
    var out = df;
    out.lines.resize(0);
    var idx: i64 = 0;
    while idx < lines.len && out.lines.len < MAX_DIFF_LINES {
        out.lines.push(lines[idx]);
        idx += 1;
    }
    out
}

// Fixed-capacity text wrappers for context steps and downstream held steps.
struct GateTextLine {
    text: u8[..160] = [],
}

struct GateHoldLine {
    text: u8[..96] = [],
}

// Individual approval request in `ApprovalGates`.
struct ApprovalGate {
    id: u8[..48] = [],
    agent: u8[..48] = [],
    kind: GateKind = GateKind.Tool,
    action: u8[..128] = [],
    has_action_zh: bool = false,
    action_zh: u8[..128] = [],
    reason: u8[..160] = [],
    has_reason_zh: bool = false,
    reason_zh: u8[..160] = [],
    status: GateStatus = GateStatus.Open,
    at: u8[..32] = [],
    has_input: bool = false,
    input: u8[..256] = [],
    diffs: GateFileDiff[..4] = [],
    context: GateTextLine[..8] = [],
    holds: GateHoldLine[..8] = [],
    has_note: bool = false,
    note: u8[..256] = [],
}

fn gate_new(
    gid: const u8[:],
    agent: const u8[:],
    kind: GateKind,
    action: const u8[:],
    reason: const u8[:],
) -> ApprovalGate {
    ApprovalGate {
        id: buf48(gid),
        agent: buf48(agent),
        kind: kind,
        action: buf128(action),
        has_action_zh: false,
        action_zh: [],
        reason: buf160(reason),
        has_reason_zh: false,
        reason_zh: [],
        status: GateStatus.Open,
        at: buf32("just now"),
        has_input: false,
        input: [],
        diffs: [],
        context: [],
        holds: [],
        has_note: false,
        note: [],
    }
}

fn with_status(gate: ApprovalGate, status: GateStatus) -> ApprovalGate {
    var out = gate;
    out.status = status;
    out
}

fn with_at(gate: ApprovalGate, at: const u8[:]) -> ApprovalGate {
    var out = gate;
    out.at = buf32(at);
    out
}

fn with_input(gate: ApprovalGate, input: const u8[:]) -> ApprovalGate {
    var out = gate;
    out.has_input = true;
    out.input = buf256(input);
    out
}

fn with_diff(gate: ApprovalGate, diffs: const GateFileDiff[:]) -> ApprovalGate {
    var out = gate;
    out.diffs.resize(0);
    var idx: i64 = 0;
    while idx < diffs.len && out.diffs.len < MAX_DIFF_FILES {
        out.diffs.push(diffs[idx]);
        idx += 1;
    }
    out
}

fn with_file_diff(gate: ApprovalGate, df: GateFileDiff) -> ApprovalGate {
    var out = gate;
    if out.diffs.len < MAX_DIFF_FILES {
        out.diffs.push(df);
    }
    out
}

fn with_context(gate: ApprovalGate, steps: const (const u8[:])[:]) -> ApprovalGate {
    var out = gate;
    out.context.resize(0);
    var idx: i64 = 0;
    while idx < steps.len && out.context.len < MAX_CONTEXT {
        out.context.push(GateTextLine { text: buf160(steps[idx]) });
        idx += 1;
    }
    out
}

fn with_context_step(gate: ApprovalGate, step: const u8[:]) -> ApprovalGate {
    var out = gate;
    if out.context.len < MAX_CONTEXT {
        out.context.push(GateTextLine { text: buf160(step) });
    }
    out
}

fn with_holds(gate: ApprovalGate, steps: const (const u8[:])[:]) -> ApprovalGate {
    var out = gate;
    out.holds.resize(0);
    var idx: i64 = 0;
    while idx < steps.len && out.holds.len < MAX_HOLDS {
        out.holds.push(GateHoldLine { text: buf96(steps[idx]) });
        idx += 1;
    }
    out
}

fn with_hold(gate: ApprovalGate, step: const u8[:]) -> ApprovalGate {
    var out = gate;
    if out.holds.len < MAX_HOLDS {
        out.holds.push(GateHoldLine { text: buf96(step) });
    }
    out
}

fn with_note(gate: ApprovalGate, note: const u8[:]) -> ApprovalGate {
    var out = gate;
    out.has_note = true;
    out.note = buf256(note);
    out
}

fn with_action_zh(gate: ApprovalGate, zh: const u8[:]) -> ApprovalGate {
    var out = gate;
    out.has_action_zh = true;
    out.action_zh = buf128(zh);
    out
}

fn with_reason_zh(gate: ApprovalGate, zh: const u8[:]) -> ApprovalGate {
    var out = gate;
    out.has_reason_zh = true;
    out.reason_zh = buf160(zh);
    out
}

// Events emitted by `ApprovalGates` (1:1 with Rust `ApprovalGatesEvent`).
enum ApprovalGatesEvent {
    Decided {
        id: u8[..48],
        decision: GateDecision,
        has_value: bool,
        value: u8[..256],
    },
    ActiveGateChanged {
        index: i64,
    },
    DecidedRowToggled {
        id: u8[..48],
        open: bool,
    },
    Reset,
}

// --- Internal Records for Reset Snapshot, Expanded Rows, & Per-Gate Check Clocks ---

struct GateInitialSnap {
    status: GateStatus = GateStatus.Open,
    has_input: bool = false,
    input: u8[..256] = [],
    has_note: bool = false,
    note: u8[..256] = [],
}

struct GateIdKey {
    id: u8[..48] = [],
}

struct GateClockEntry {
    id: u8[..48] = [],
    clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
}

fn id_set_contains(items: const GateIdKey[:], target: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < items.len {
        if bytes_eq(items[idx].id, target) { return true; }
        idx += 1;
    }
    false
}

fn id_set_insert(items: GateIdKey[..12]&, target: const u8[:]) {
    if id_set_contains(items, target) { return; }
    if items.len < MAX_GATES {
        items.push(GateIdKey { id: buf48(target) });
    }
}

fn id_set_remove(items: GateIdKey[..12]&, target: const u8[:]) {
    var idx: i64 = 0;
    while idx < items.len {
        if bytes_eq(items[idx].id, target) {
            var shift = idx + 1;
            while shift < items.len {
                items[shift - 1] = items[shift];
                shift += 1;
            }
            items.resize(items.len - 1);
            return;
        }
        idx += 1;
    }
}

fn clock_map_restart(entries: GateClockEntry[..12]&, gid: const u8[:], rm: bool) {
    var idx: i64 = 0;
    while idx < entries.len {
        if bytes_eq(entries[idx].id, gid) {
            entries[idx].clock.restart(rm);
            return;
        }
        idx += 1;
    }
    if entries.len < MAX_GATES {
        var clk = kui_ui::phase_clock_new();
        clk.restart(rm);
        entries.push(GateClockEntry { id: buf48(gid), clock: clk });
    }
}

fn clock_map_find(entries: const GateClockEntry[:], gid: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < entries.len {
        if bytes_eq(entries[idx].id, gid) { return idx; }
        idx += 1;
    }
    -1
}

// --- Default Pricing-Launch Run Gates (exact 1:1 with `approval_gates.rs` L276-329) ---

fn default_gates() -> ApprovalGate[..12] {
    var out: ApprovalGate[..12] = [];

    out.push(
        gate_new(
            "migrate",
            "Coder",
            GateKind.Tool,
            "Run the database migration",
            "Adds billing_interval column to production subscriptions schema",
        )
            .with_status(GateStatus.Approved)
            .with_at("6m ago")
            .with_input("pnpm prisma migrate deploy --schema prisma/billing.prisma"),
    );

    let pricing_diff = file_diff("src/billing/pricing.ts")
        .with_line(diff_context("export const PLANS = {"))
        .with_line(diff_del("  pro: { seat: 8, annualSeat: 7 },"))
        .with_line(diff_add("  pro: { seat: 12, annualSeat: 10 },"))
        .with_line(diff_del("  team: { seat: 16, sso: false },"))
        .with_line(diff_add("  team: { seat: 20, sso: true },"))
        .with_line(diff_context("} as const;"));

    out.push(
        gate_new(
            "prices",
            "Coder",
            GateKind.File,
            "Change prices in pricing.ts",
            "Changes what customers pay from Monday",
        )
            .with_at("1m ago")
            .with_file_diff(pricing_diff)
            .with_context_step("Compared seat pricing across Linear ($10), Notion ($12), and Figma ($15)")
            .with_context_step("Verified Stripe live-mode price IDs in staging checkout")
            .with_hold("Deploy to production")
            .with_hold("Post to #launch"),
    );

    out.push(
        gate_new(
            "email-trials",
            "Outreach",
            GateKind.Message,
            "Email 1,284 trial users",
            "Sends external plan announcement to active trial workspaces",
        )
            .with_at("just now")
            .with_input(
                "To: active-trials@segment.kense.dev (1,284 workspaces)\nSubject: New Pro & Team plans — existing trials keep $8/seat for 90 days",
            )
            .with_context_step("Queried active trial cohorts created within the last 30 days")
            .with_context_step("Excluded 19 enterprise annual contracts")
            .with_hold("Enable self-serve upgrade banner"),
    );

    out
}

fn snapshot_gates(gates: const ApprovalGate[:]) -> GateInitialSnap[..12] {
    var snaps: GateInitialSnap[..12] = [];
    var idx: i64 = 0;
    while idx < gates.len && snaps.len < MAX_GATES {
        snaps.push(GateInitialSnap {
            status: gates[idx].status,
            has_input: gates[idx].has_input,
            input: gates[idx].input,
            has_note: gates[idx].has_note,
            note: gates[idx].note,
        });
        idx += 1;
    }
    snaps
}

// --- Agent Accent & Avatar Seed (exact 1:1 with `approval_gates.rs` L331-356) ---

fn agent_accent(agent: const u8[:], p: kui::ProPalette) -> kgpui::Hsla {
    if str_eq_ci(agent, "coder") { return p.blue; }
    if str_eq_ci(agent, "outreach") || str_eq_ci(agent, "writer") { return p.purple; }
    if str_eq_ci(agent, "ops") || str_eq_ci(agent, "deployer") { return p.teal; }
    p.orange
}

fn agent_avatar_seed(agent: const u8[:]) -> u8[..64] {
    if str_contains_ci(agent, "claude")
        || str_contains_ci(agent, "gpt")
        || str_contains_ci(agent, "openai")
        || str_contains_ci(agent, "gemini")
        || str_contains_ci(agent, "grok")
    {
        return buf64(agent);
    }
    if str_eq_ci(agent, "coder") { return buf64(str("claude ", agent)); }
    if str_eq_ci(agent, "outreach") || str_eq_ci(agent, "growth agent") || str_eq_ci(agent, "writer") {
        return buf64(str("gpt ", agent));
    }
    if str_eq_ci(agent, "ops") || str_eq_ci(agent, "deployer") {
        return buf64(str("gemini ", agent));
    }
    buf64(str("claude ", agent))
}

// --- Main Component State (`ApprovalGates`) ---

struct ApprovalGates {
    id_buf: u8[..48] = [],
    title: u8[..96] = [],
    has_task: bool = true,
    task: u8[..128] = [],
    live: bool = true,
    gates: ApprovalGate[..12] = [],
    initial_snap: GateInitialSnap[..12] = [],
    open_cursor: i64 = 0,
    gate_step_serial: i64 = 0,
    context_open: bool = false,
    has_editing_gate: bool = false,
    editing_gate: u8[..48] = [],
    payload_editor: kui::Editor = kui::Editor { id: 0, .. },
    has_editor_seeded: bool = false,
    editor_seeded_for: u8[..48] = [],
    editor_focused: bool = false,
    expanded_decided: GateIdKey[..12] = [],
    decided_clocks: GateClockEntry[..12] = [],
    clear_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    deck_rise: kui_ui::Slide = kui_ui::Slide {},
    reject_shake: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    last_rejected: bool = false,
    boot_at: f64 = -1.0,
    measured_width: f32 = 560.0,
    has_toast: bool = false,
    toast_msg: u8[..128] = [],
    toast_timer: kui::ProToastTimer = kui::ProToastTimer {},
    loading: bool = false,
    empty: bool = false,
    event_log: ApprovalGatesEvent[..16] = [],
}

fn new(id_name: const u8[:] = "approval-gates") -> ApprovalGates {
    let eff_id: const u8[:] = if id_name.len > 0 { id_name } else { "approval-gates" };
    let base = kui_ui::eid_hash(eff_id);
    let initial = default_gates();
    var ed = kui::editor_new(str(eff_id, "-payload-ed"), kui::InputMode.InlineMulti, "");
    ed.id = payload_editor_eid(base);
    ApprovalGates {
        id_buf: buf48(eff_id),
        title: buf96("Approvals"),
        has_task: true,
        task: buf128("Launch the new pricing page"),
        live: true,
        gates: initial,
        initial_snap: snapshot_gates(initial),
        open_cursor: 0,
        gate_step_serial: 0,
        context_open: false,
        has_editing_gate: false,
        editing_gate: [],
        payload_editor: ed,
        has_editor_seeded: false,
        editor_seeded_for: [],
        editor_focused: false,
        expanded_decided: [],
        decided_clocks: [],
        clear_clock: kui_ui::phase_clock_new(),
        deck_rise: kui_ui::slide_new(1.0),
        reject_shake: kui_ui::phase_clock_new(),
        last_rejected: false,
        boot_at: kui_ui::now_secs(),
        measured_width: 560.0,
        has_toast: false,
        toast_msg: [],
        toast_timer: kui::ProToastTimer {},
        loading: false,
        empty: false,
        event_log: [],
    }
}

// Backwards-compatible initializer for callers holding a zero-initialized struct.
fn populate_default_gates(ag: ApprovalGates&) {
    let id_copy = if ag.id_buf.len > 0 { ag.id_buf } else { buf48("approval-gates") };
    ag = new(id_copy);
}

// --- Fluent Builders (1:1 Rust Parity) ---

fn with_title(ag: ApprovalGates, title: const u8[:]) -> ApprovalGates {
    var out = ag;
    out.title = buf96(title);
    out
}

fn with_task(ag: ApprovalGates, has_task: bool, task: const u8[:] = "") -> ApprovalGates {
    var out = ag;
    out.has_task = has_task;
    out.task = if has_task { buf128(task) } else { [] };
    out
}

fn with_task_text(ag: ApprovalGates, task: const u8[:]) -> ApprovalGates {
    with_task(ag, true, task)
}

fn without_task(ag: ApprovalGates) -> ApprovalGates {
    with_task(ag, false, "")
}

fn with_live(ag: ApprovalGates, live: bool) -> ApprovalGates {
    var out = ag;
    out.live = live;
    out
}

fn with_gates(ag: ApprovalGates, gates: const ApprovalGate[:]) -> ApprovalGates {
    var out = ag;
    out.gates.resize(0);
    var idx: i64 = 0;
    while idx < gates.len && out.gates.len < MAX_GATES {
        out.gates.push(gates[idx]);
        idx += 1;
    }
    out.initial_snap = snapshot_gates(out.gates);
    out.open_cursor = 0;
    out.has_editing_gate = false;
    out.editing_gate.resize(0);
    out.has_editor_seeded = false;
    out.editor_seeded_for.resize(0);
    out.context_open = false;
    out.expanded_decided.resize(0);
    out.decided_clocks.resize(0);
    out.last_rejected = false;
    out
}

fn with_loading(ag: ApprovalGates, loading: bool) -> ApprovalGates {
    var out = ag;
    out.loading = loading;
    out
}

fn with_empty(ag: ApprovalGates, empty: bool) -> ApprovalGates {
    var out = ag;
    out.empty = empty;
    out
}

// --- Query & Event Methods ---

fn id(ag: const ApprovalGates&) -> const u8[:] {
    if ag.id_buf.len > 0 { ag.id_buf } else { "approval-gates" }
}

fn gates(ag: const ApprovalGates&) -> const ApprovalGate[:] {
    ag.gates
}

fn open_cursor(ag: const ApprovalGates&) -> i64 {
    ag.open_cursor
}

fn is_editing(ag: const ApprovalGates&) -> bool {
    ag.has_editing_gate
}

fn editing_gate_id(ag: const ApprovalGates&) -> const u8[:] {
    if ag.has_editing_gate { ag.editing_gate } else { "" }
}

fn is_decided_expanded(ag: const ApprovalGates&, gid: const u8[:]) -> bool {
    id_set_contains(ag.expanded_decided, gid)
}

fn open_count(ag: const ApprovalGates&) -> i64 {
    var cnt: i64 = 0;
    var idx: i64 = 0;
    while idx < ag.gates.len {
        if ag.gates[idx].status == GateStatus.Open { cnt += 1; }
        idx += 1;
    }
    cnt
}

fn decided_count(ag: const ApprovalGates&) -> i64 {
    var cnt: i64 = 0;
    var idx: i64 = 0;
    while idx < ag.gates.len {
        if ag.gates[idx].status != GateStatus.Open { cnt += 1; }
        idx += 1;
    }
    cnt
}

fn held_step_count(ag: const ApprovalGates&) -> i64 {
    var total: i64 = 0;
    var idx: i64 = 0;
    while idx < ag.gates.len {
        if ag.gates[idx].status == GateStatus.Open {
            total += ag.gates[idx].holds.len;
        }
        idx += 1;
    }
    total
}

fn collect_open_indices(items: const ApprovalGate[:]) -> i64[..12] {
    var out: i64[..12] = [];
    var idx: i64 = 0;
    while idx < items.len && out.len < MAX_GATES {
        if items[idx].status == GateStatus.Open {
            out.push(idx);
        }
        idx += 1;
    }
    out
}

fn any_gate_rejected(items: const ApprovalGate[:]) -> bool {
    var idx: i64 = 0;
    while idx < items.len {
        if items[idx].status == GateStatus.Rejected { return true; }
        idx += 1;
    }
    false
}

fn clamped_cursor(ag: const ApprovalGates&, open_len: i64) -> i64 {
    if open_len <= 0 { return 0; }
    if ag.open_cursor < 0 { return 0; }
    if ag.open_cursor >= open_len { return open_len - 1; }
    ag.open_cursor
}

fn push_event(ag: ApprovalGates&, ev: ApprovalGatesEvent) {
    if ag.event_log.len >= MAX_EVENTS {
        var idx: i64 = 1;
        while idx < ag.event_log.len {
            ag.event_log[idx - 1] = ag.event_log[idx];
            idx += 1;
        }
        ag.event_log.resize(ag.event_log.len - 1);
    }
    ag.event_log.push(ev);
}

fn events(ag: const ApprovalGates&) -> const ApprovalGatesEvent[:] {
    ag.event_log
}

fn drain_events(ag: ApprovalGates&) -> ApprovalGatesEvent[..16] {
    var out: ApprovalGatesEvent[..16] = [];
    var idx: i64 = 0;
    while idx < ag.event_log.len && out.len < MAX_EVENTS {
        out.push(ag.event_log[idx]);
        idx += 1;
    }
    ag.event_log.resize(0);
    out
}

// --- Core State Mutators (`decide`, `reset`, `step_open`, `toggle_decided_row`) ---

fn decide_with_motion(
    ag: ApprovalGates&,
    gid: const u8[:],
    decision: GateDecision,
    has_value: bool,
    value: const u8[:],
    rm: bool,
    is_zh: bool,
) {
    var found_idx: i64 = -1;
    var scan: i64 = 0;
    while scan < ag.gates.len {
        if bytes_eq(ag.gates[scan].id, gid) && ag.gates[scan].status == GateStatus.Open {
            found_idx = scan;
            break;
        }
        scan += 1;
    }
    if found_idx < 0 { return; }

    let id_copy = buf48(gid);
    let val_copy = if has_value { buf256(value) } else { [] };

    ag.gates[found_idx].status = match decision {
        Approved => GateStatus.Approved,
        Edited => GateStatus.Edited,
        Rejected => GateStatus.Rejected,
    };
    if has_value {
        if ag.gates[found_idx].kind != GateKind.File {
            ag.gates[found_idx].has_input = true;
            ag.gates[found_idx].input = val_copy;
        }
        ag.gates[found_idx].has_note = true;
        ag.gates[found_idx].note = val_copy;
    }

    ag.has_editing_gate = false;
    ag.editing_gate.resize(0);
    ag.has_editor_seeded = false;
    ag.editor_seeded_for.resize(0);
    ag.editor_focused = false;
    ag.context_open = false;
    ag.gate_step_serial += 1;

    clock_map_restart(ag.decided_clocks, id_copy, rm);

    let new_open_len = open_count(ag);
    if new_open_len == 0 {
        ag.clear_clock.restart(rm);
    } else if ag.open_cursor >= new_open_len {
        ag.open_cursor = new_open_len - 1;
    }

    ag.deck_rise.reset(0.0);
    ag.deck_rise.duration(1.0, 0.30, rm);
    if decision == GateDecision.Rejected {
        ag.last_rejected = true;
        ag.reject_shake.restart(rm);
    } else {
        ag.last_rejected = false;
    }

    let toast_txt: const u8[:] = match decision {
        Approved => if is_zh { "已批准 · 下一张待审卡就绪" } else { "Gate approved · next card ready" },
        Edited => if is_zh { "已按修改内容批准" } else { "Approved with your changes" },
        Rejected => if is_zh { "已拒绝 · 下游步骤已中止" } else { "Gate rejected · dependent steps held" },
    };
    ag.has_toast = true;
    ag.toast_msg = buf128(toast_txt);
    ag.toast_timer = kui::ProToastTimer {
        started: kui_ui::now_secs(),
        paused: 0.0,
        hover_start: -1.0,
    };

    push_event(
        ag,
        ApprovalGatesEvent.Decided {
            id: id_copy,
            decision: decision,
            has_value: has_value,
            value: val_copy,
        },
    );
}

fn decide(
    ag: ApprovalGates&,
    gid: const u8[:],
    decision: GateDecision,
    has_value: bool = false,
    value: const u8[:] = "",
) {
    let rm = kui::disabled_motion();
    let is_zh = kui::ui_language() == kui::UiLanguage.Chinese;
    decide_with_motion(ag, gid, decision, has_value, value, rm, is_zh);
}

fn reset_with_motion(ag: ApprovalGates&, rm: bool) {
    var idx: i64 = 0;
    while idx < ag.gates.len && idx < ag.initial_snap.len {
        ag.gates[idx].status = ag.initial_snap[idx].status;
        ag.gates[idx].has_input = ag.initial_snap[idx].has_input;
        ag.gates[idx].input = ag.initial_snap[idx].input;
        ag.gates[idx].has_note = ag.initial_snap[idx].has_note;
        ag.gates[idx].note = ag.initial_snap[idx].note;
        idx += 1;
    }
    ag.open_cursor = 0;
    ag.gate_step_serial += 1;
    ag.has_editing_gate = false;
    ag.editing_gate.resize(0);
    ag.has_editor_seeded = false;
    ag.editor_seeded_for.resize(0);
    ag.editor_focused = false;
    ag.context_open = false;
    ag.expanded_decided.resize(0);
    ag.decided_clocks.resize(0);
    ag.last_rejected = false;
    ag.deck_rise.reset(0.0);
    ag.deck_rise.duration(1.0, 0.28, rm);
    push_event(ag, ApprovalGatesEvent.Reset);
}

fn reset(ag: ApprovalGates&) {
    reset_with_motion(ag, kui::disabled_motion());
}

fn step_open_with_motion(ag: ApprovalGates&, delta: i64, rm: bool) {
    let len = open_count(ag);
    if len <= 1 { return; }
    let cur = clamped_cursor(ag, len);
    let next = ((cur + delta) % len + len) % len;
    if next != ag.open_cursor {
        ag.open_cursor = next;
        ag.gate_step_serial += if delta >= 0 { 1 } else { -1 };
        ag.has_editing_gate = false;
        ag.editing_gate.resize(0);
        ag.has_editor_seeded = false;
        ag.editor_seeded_for.resize(0);
        ag.editor_focused = false;
        ag.context_open = false;
        ag.deck_rise.reset(0.0);
        ag.deck_rise.duration(1.0, 0.24, rm);
        push_event(ag, ApprovalGatesEvent.ActiveGateChanged { index: next });
    }
}

fn step_open(ag: ApprovalGates&, delta: i64) {
    step_open_with_motion(ag, delta, kui::disabled_motion());
}

fn select_open_pos(ag: ApprovalGates&, target_pos: i64, rm: bool) {
    let len = open_count(ag);
    if len <= 1 || target_pos < 0 || target_pos >= len { return; }
    ag.open_cursor = target_pos;
    ag.gate_step_serial += 1;
    ag.has_editing_gate = false;
    ag.editing_gate.resize(0);
    ag.has_editor_seeded = false;
    ag.editor_seeded_for.resize(0);
    ag.editor_focused = false;
    ag.context_open = false;
    ag.deck_rise.reset(0.0);
    ag.deck_rise.duration(1.0, 0.24, rm);
    push_event(ag, ApprovalGatesEvent.ActiveGateChanged { index: target_pos });
}

fn toggle_decided_row(ag: ApprovalGates&, gid: const u8[:]) -> bool {
    let id_copy = buf48(gid);
    var now_open = false;
    if id_set_contains(ag.expanded_decided, id_copy) {
        id_set_remove(ag.expanded_decided, id_copy);
        now_open = false;
    } else {
        id_set_insert(ag.expanded_decided, id_copy);
        now_open = true;
    }
    push_event(ag, ApprovalGatesEvent.DecidedRowToggled { id: id_copy, open: now_open });
    now_open
}

// --- Seed Helper for Real Inline `kui::Editor` (1:1 with `approval_gates.rs` L749-766) ---

fn seed_text_for_gate(gate: const ApprovalGate&) -> u8[..256] {
    if gate.has_input {
        return gate.input;
    }
    var out: u8[..256] = [];
    if gate.diffs.len > 0 {
        let first_diff .= gate.diffs[0];
        var first_written = false;
        var idx: i64 = 0;
        while idx < first_diff.lines.len {
            if first_diff.lines[idx].kind != GateDiffLineKind.Del {
                if first_written && out.len + 1 <= 256 {
                    out.push('\n');
                }
                let line_txt = first_diff.lines[idx].text;
                let avail = 256 - out.len;
                if avail > 0 && line_txt.len > 0 {
                    let clip_n = utf8_clip(line_txt, avail);
                    if clip_n > 0 {
                        out.append(line_txt[0..clip_n]);
                    }
                }
                first_written = true;
            }
            idx += 1;
        }
    }
    out
}

fn ensure_editor_seeded(ag: ApprovalGates&, base: u64, gate_idx: i64) {
    let ed_id = payload_editor_eid(base);
    ag.payload_editor.id = ed_id;
    ag.payload_editor.mode = kui::InputMode.InlineMulti;
    let gid_copy = ag.gates[gate_idx].id;
    if !ag.has_editor_seeded || !bytes_eq(ag.editor_seeded_for, gid_copy) {
        let seed = seed_text_for_gate(ag.gates[gate_idx]);
        kui::set_text(ag.payload_editor, seed);
        ag.has_editor_seeded = true;
        ag.editor_seeded_for = gid_copy;
    }
}

// --- Visual, Shadow, Localization, & Tactile Helpers ---

fn gates_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.055), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

fn localize_title(ui: const kui_ui::Ui&, title: const u8[:]) -> const u8[:] {
    if bytes_eq(title, "Approvals") {
        return kui::tr(ui, "Approvals", "运行审批关卡");
    }
    title
}

fn localize_task(ui: const kui_ui::Ui&, task: const u8[:]) -> const u8[:] {
    if bytes_eq(task, "Launch the new pricing page") {
        return kui::tr(ui, "Launch the new pricing page", "上线新版定价页面");
    }
    task
}

fn localize_action(ui: const kui_ui::Ui&, gate: const ApprovalGate&) -> const u8[:] {
    if gate.has_action_zh && gate.action_zh.len > 0 {
        return kui::tr(ui, gate.action, gate.action_zh);
    }
    if bytes_eq(gate.action, "Run the database migration") {
        return kui::tr(ui, "Run the database migration", "执行数据库结构迁移");
    }
    if bytes_eq(gate.action, "Change prices in pricing.ts") {
        return kui::tr(ui, "Change prices in pricing.ts", "修改 pricing.ts 中的套餐单价");
    }
    if bytes_eq(gate.action, "Email 1,284 trial users") {
        return kui::tr(ui, "Email 1,284 trial users", "向 1,284 个试用工作区发送通知邮件");
    }
    gate.action
}

fn localize_reason(ui: const kui_ui::Ui&, gate: const ApprovalGate&) -> const u8[:] {
    if gate.has_reason_zh && gate.reason_zh.len > 0 {
        return kui::tr(ui, gate.reason, gate.reason_zh);
    }
    if bytes_eq(gate.reason, "Adds billing_interval column to production subscriptions schema") {
        return kui::tr(
            ui,
            "Adds billing_interval column to production subscriptions schema",
            "向生产环境订阅表新增 billing_interval 字段",
        );
    }
    if bytes_eq(gate.reason, "Changes what customers pay from Monday") {
        return kui::tr(
            ui,
            "Changes what customers pay from Monday",
            "将直接变更周一零点生效的客户订阅结算价格",
        );
    }
    if bytes_eq(gate.reason, "Sends external plan announcement to active trial workspaces") {
        return kui::tr(
            ui,
            "Sends external plan announcement to active trial workspaces",
            "向外部活跃试用客户批量发送套餐调整公告",
        );
    }
    gate.reason
}

// Compact spring-animated small Pro button matching Rust `pro_btn(..., small: true)` (h=28, px=9, r=7).
fn gates_small_btn(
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
    let fg_rest = match style_kind {
        Primary => p.on_primary,
        Danger => p.red_ink,
        Ghost => p.text,
        _ => p.ink,
    };
    let fg_c = if style_kind == kui::ProBtnStyle.Ghost {
        kui::pro_mix_color(fg_rest, p.ink, hov_t * 0.85)
    } else {
        fg_rest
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
        let isz: f32 = if rm { 13.0 } else { 13.0 * (1.0 - 0.05 * prs_t) };
        btn = btn.child(kui::pro_icon(ui, icon, isz, fg_c));
    }
    btn.child(kui::pro_swap_label(
        ui,
        kui_ui::eid_child(eid, "lbl"),
        label,
        12.5,
        fg_c,
        true,
    ))
}

// Compact square icon button matching Rust `pro_icon_btn(..., side: 24.0)` with snappy hover/press.
fn gates_icon_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    aria: const u8[:],
    icon: kui::ProIcon,
    side: f32,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let hov_t = kui::pro_snappy(ui, kui_ui::eid_child(eid, "hov"), ui.is_hovered(eid));
    let prs_t = kui::pro_snappy(ui, kui_ui::eid_child(eid, "prs"), ui.control_pressed(eid));
    let face_bg = kui::pro_mix_color(kgpui::transparent_black(), p.hover, hov_t);
    let fg = kui::pro_mix_color(p.muted, p.ink, hov_t * 0.75);
    let base_icon = clamp_f32(round(side * 0.56), 12.0, 16.0);
    let icon_px = if rm { base_icon } else { base_icon * (1.0 - 0.10 * prs_t) };

    kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(aria)
        .tab_index(0)
        .relative()
        .top(if rm { 0.0 } else { 0.5 * prs_t })
        .size(side)
        .flex_none()
        .rounded(7.0)
        .bg(face_bg)
        .flex_row()
        .items_center()
        .justify_center()
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(kui::pro_icon(ui, icon, icon_px, fg))
}

// Rolling integer label matching Rust `pro_rolling_number` (0 decimals + optional suffix).
fn build_rolling_int(
    ui: kui_ui::Ui&,
    eid: u64,
    val: i64,
    suffix: const u8[:],
    p: kui::ProPalette,
) -> kui_ui::El {
    let shown, dy = kui::pro_rolling_value(ui, eid, val);
    let rounded = round(shown) as i64;
    var buf: u8[..48] = [];
    buf.append(str(rounded));
    if suffix.len > 0 {
        buf.append(suffix);
    }
    kui_ui::text_el(ui, buf)
        .relative()
        .top(dy)
        .text_size(13.0)
        .font_medium()
        .text_color(p.ink)
        .whitespace_nowrap()
}

// --- Focus Scope & Pre-Render Interaction Dispatch ---

fn is_decided_row_focused(
    ui: const kui_ui::Ui&,
    base: u64,
    items: const ApprovalGate[:],
) -> bool {
    var idx: i64 = 0;
    while idx < items.len {
        if items[idx].status != GateStatus.Open {
            if ui.is_focused(dec_row_eid(base, items[idx].id)) {
                return true;
            }
        }
        idx += 1;
    }
    false
}

fn is_component_focused(
    ui: const kui_ui::Ui&,
    ag: const ApprovalGates&,
    base: u64,
) -> bool {
    let fid = ui.focused_eid;
    if fid == 0 { return false; }
    if fid == base
        || fid == top_reset_eid(base)
        || fid == peek_eid(base, 1)
        || fid == peek_eid(base, 2)
        || fid == ctx_btn_eid(base)
        || fid == edit_btn_eid(base)
        || fid == reject_btn_eid(base)
        || fid == approve_btn_eid(base)
        || fid == prev_gate_eid(base)
        || fid == next_gate_eid(base)
        || fid == empty_replay_eid(base)
        || fid == payload_editor_eid(base)
    {
        return true;
    }
    is_decided_row_focused(ui, base, ag.gates)
}

fn check_enter_key_in_events(ui: const kui_ui::Ui&) -> bool, bool {
    var submit_enter = false;
    var shift_enter = false;
    var idx: i64 = 0;
    while idx < ui.events.len {
        let ev = ui.events[idx];
        if ev.kind == kui_ui::UiEventKind.KeyDown {
            let kname = ui.event_key_name(ev);
            if kname == "Enter" {
                if ev.ctrl || ev.meta || !ev.shift {
                    submit_enter = true;
                } else if ev.shift {
                    shift_enter = true;
                }
            }
        }
        idx += 1;
    }
    return submit_enter, shift_enter;
}

fn check_decided_row_clicks(
    ag: ApprovalGates&,
    ui: const kui_ui::Ui&,
    base: u64,
) {
    var idx: i64 = 0;
    while idx < ag.gates.len {
        if ag.gates[idx].status != GateStatus.Open {
            let gid = ag.gates[idx].id;
            let row_id = dec_row_eid(base, gid);
            if ui.was_clicked(row_id) {
                let _ = toggle_decided_row(ag, gid);
                return;
            }
        }
        idx += 1;
    }
}

fn update_interactions(
    ag: ApprovalGates&,
    ui: kui_ui::Ui&,
    base: u64,
    rm: bool,
    is_zh: bool,
) {
    let ed_id = payload_editor_eid(base);
    ag.payload_editor.id = ed_id;
    ag.payload_editor.mode = kui::InputMode.InlineMulti;

    // Track live editor focus state
    let ed_focused = ag.has_editing_gate && ui.is_focused(ed_id);
    ag.editor_focused = ed_focused;

    // 1. Handle real inline `kui::Editor` input when editing & focused
    if ed_focused {
        let submit_enter, shift_enter = check_enter_key_in_events(ui);
        let ed_ev = kui::edit_input(ag.payload_editor, ui, false, true);
        if shift_enter && ag.payload_editor.value.len < 256 {
            kui::insert_text(ag.payload_editor, "\n");
        }
        if ed_ev == kui::EditEvent.Cancelled {
            ag.has_editing_gate = false;
            ag.editing_gate.resize(0);
            ag.has_editor_seeded = false;
            ag.editor_seeded_for.resize(0);
            ag.editor_focused = false;
            ui.set_focus(base, false);
            return;
        }
        if ed_ev == kui::EditEvent.Submitted || submit_enter {
            let gid_copy = ag.editing_gate;
            let trimmed = trim_ws(kui::text_value(ag.payload_editor));
            let note_copy = buf256(trimmed);
            decide_with_motion(
                ag,
                gid_copy,
                GateDecision.Edited,
                note_copy.len > 0,
                note_copy,
                rm,
                is_zh,
            );
            ui.set_focus(base, false);
            return;
        }
    }

    // 2. Top-bar Replay & Cleared-card Replay stack buttons
    if ui.was_clicked(top_reset_eid(base)) || ui.was_clicked(empty_replay_eid(base)) {
        reset_with_motion(ag, rm);
        return;
    }

    // 3. Active open gate interactions
    let open_idxs = collect_open_indices(ag.gates);
    let open_len = open_idxs.len;
    if open_len > 0 {
        let cur_pos = clamped_cursor(ag, open_len);
        let active_idx = open_idxs[cur_pos];
        let active_id = ag.gates[active_idx].id;

        // Peeking card rim clicks (`peek-1`, `peek-2`)
        let back_count = min(2, open_len - 1);
        var pk: i64 = 1;
        while pk <= back_count {
            if ui.was_clicked(peek_eid(base, pk)) {
                let next_pos = (cur_pos + pk) % open_len;
                select_open_pos(ag, next_pos, rm);
                return;
            }
            pk += 1;
        }

        // Prev / Next pager clicks
        if open_len > 1 {
            if ui.was_clicked(prev_gate_eid(base)) {
                step_open_with_motion(ag, -1, rm);
                return;
            }
            if ui.was_clicked(next_gate_eid(base)) {
                step_open_with_motion(ag, 1, rm);
                return;
            }
        }

        // Context disclosure toggle
        if ui.was_clicked(ctx_btn_eid(base)) {
            ag.context_open = !ag.context_open;
        }

        // Edit / Cancel toggle button
        if ui.was_clicked(edit_btn_eid(base)) {
            if ag.has_editing_gate && bytes_eq(ag.editing_gate, active_id) {
                ag.has_editing_gate = false;
                ag.editing_gate.resize(0);
                ag.has_editor_seeded = false;
                ag.editor_seeded_for.resize(0);
                ag.editor_focused = false;
                ui.set_focus(base, false);
            } else {
                ag.has_editing_gate = true;
                ag.editing_gate = active_id;
                ag.has_editor_seeded = false;
                ag.editor_seeded_for.resize(0);
                ensure_editor_seeded(ag, base, active_idx);
                ui.set_focus(ed_id, false);
                ag.editor_focused = true;
            }
            return;
        }

        // Reject button (attaches trimmed editor note if currently editing, matching Rust L1533-1541)
        if ui.was_clicked(reject_btn_eid(base)) {
            var has_note = false;
            var note_buf: u8[..256] = [];
            if ag.has_editing_gate && bytes_eq(ag.editing_gate, active_id) {
                let trimmed = trim_ws(kui::text_value(ag.payload_editor));
                if trimmed.len > 0 {
                    has_note = true;
                    note_buf = buf256(trimmed);
                }
            }
            decide_with_motion(ag, active_id, GateDecision.Rejected, has_note, note_buf, rm, is_zh);
            return;
        }

        // Approve / Approve changes button
        if ui.was_clicked(approve_btn_eid(base)) {
            if ag.has_editing_gate && bytes_eq(ag.editing_gate, active_id) {
                let trimmed = trim_ws(kui::text_value(ag.payload_editor));
                let note_buf = buf256(trimmed);
                decide_with_motion(
                    ag,
                    active_id,
                    GateDecision.Edited,
                    note_buf.len > 0,
                    note_buf,
                    rm,
                    is_zh,
                );
            } else {
                decide_with_motion(ag, active_id, GateDecision.Approved, false, "", rm, is_zh);
            }
            return;
        }
    }

    // 4. Decided row expand/collapse clicks
    check_decided_row_clicks(ag, ui, base);

    // 5. Component-scoped keyboard navigation (`Left`/`Right` deck cycling, `Escape` cancel edit)
    if !ag.editor_focused && is_component_focused(ui, ag, base) {
        if ag.has_editing_gate && ui.key_pressed_named("Escape") {
            ag.has_editing_gate = false;
            ag.editing_gate.resize(0);
            ag.has_editor_seeded = false;
            ag.editor_seeded_for.resize(0);
            ui.set_focus(base, false);
            return;
        }
        if open_len > 1 {
            if ui.key_pressed_named("Left") {
                step_open_with_motion(ag, -1, rm);
                return;
            }
            if ui.key_pressed_named("Right") {
                step_open_with_motion(ag, 1, rm);
                return;
            }
        }
    }
}

// --- Loop-Bearing Extracted UI Sub-Builders (`libtcc -O2` Safe) ---

fn append_peeking_cards(
    ui: kui_ui::Ui&,
    base: u64,
    items: const ApprovalGate[:],
    open_idxs: const i64[:],
    cur_pos: i64,
    back_count: i64,
    top_pad: f32,
    peek: f32,
    card_bg: kgpui::Hsla,
    p: kui::ProPalette,
    pile_in: kui_ui::El,
) -> kui_ui::El {
    var pile = pile_in;
    let open_len = open_idxs.len;
    var k = back_count;
    while k >= 1 {
        let next_open_pos = (cur_pos + k) % open_len;
        let behind_idx = open_idxs[next_open_pos];
        let behind_action = localize_action(ui, items[behind_idx]);
        let inset_x = k * 12.0;
        let lift_y = top_pad - k * peek;
        let peek_bg = kui::pro_mix_color(card_bg, p.subtle, clamp_f32(0.38 * k, 0.0, 0.8));
        let pk_id = peek_eid(base, k);
        let rest_alpha = clamp_f32(1.0 - k * 0.18, 0.55, 0.92);
        let eff_alpha: f32 = if ui.is_hovered(pk_id) { 1.0 } else { rest_alpha };

        pile = pile.child(
            kui_ui::div(ui)
                .id_u64(pk_id)
                .role(kgpui::Role.Button)
                .aria_label(behind_action)
                .tab_index(0)
                .absolute()
                .top(lift_y)
                .left(inset_x)
                .right(inset_x)
                .h(48.0)
                .rounded(14.0)
                .bg(peek_bg)
                .border_1()
                .border_color(p.line_strong)
                .opacity(eff_alpha)
                .cursor_pointer()
                .focus_ring(p.focus),
        );
        k -= 1;
    }
    pile
}

fn build_diff_file_lines(
    ui: kui_ui::Ui&,
    lines: const GateDiffLine[:],
    p: kui::ProPalette,
) -> kui_ui::El {
    var lines_col = kui_ui::div(ui).w_full().flex_col();
    var idx: i64 = 0;
    while idx < lines.len {
        let dl_item .= lines[idx];
        let row_bg = match dl_item.kind {
            Context => kgpui::transparent_black(),
            Add => p.green.opacity(if p.dark { 0.12 } else { 0.10 }),
            Del => p.red.opacity(if p.dark { 0.12 } else { 0.09 }),
        };
        let row_fg = match dl_item.kind {
            Context => p.text,
            Add => p.green_ink,
            Del => p.red_ink,
        };
        let sigil: const u8[:] = match dl_item.kind {
            Context => " ",
            Add => "+",
            Del => "−",
        };
        lines_col = lines_col.child(
            kui_ui::div(ui)
                .w_full()
                .px_pad(10.0)
                .py_pad(1.0)
                .bg(row_bg)
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(
                    kui_ui::text_el(ui, sigil)
                        .w(10.0)
                        .flex_none()
                        .font_mono()
                        .text_size(11.5)
                        .line_height(18.0)
                        .text_color(row_fg),
                )
                .child(
                    kui_ui::text_el(ui, dl_item.text)
                        .flex_1()
                        .min_w_0()
                        .font_mono()
                        .text_size(11.5)
                        .line_height(18.0)
                        .text_color(row_fg)
                        .truncate(),
                ),
        );
        idx += 1;
    }
    lines_col
}

fn build_diff_box(
    ui: kui_ui::Ui&,
    base: u64,
    diffs: const GateFileDiff[:],
    well_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    var diff_box = kui_ui::div(ui)
        .id_u64(active_diff_eid(base))
        .w_full()
        .max_h(176.0)
        .overflow_y_scroll()
        .py_pad(8.0)
        .rounded(8.0)
        .bg(well_bg)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(6.0);

    var fi: i64 = 0;
    while fi < diffs.len {
        let fd .= diffs[fi];
        let lines_col = build_diff_file_lines(ui, fd.lines, p);
        diff_box = diff_box.child(
            kui_ui::div(ui)
                .w_full()
                .flex_col()
                .gap(3.0)
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .px_pad(10.0)
                        .child(
                            kui_ui::text_el(ui, fd.file)
                                .font_mono()
                                .text_size(11.0)
                                .text_color(p.muted),
                        ),
                )
                .child(lines_col),
        );
        fi += 1;
    }
    diff_box
}

fn build_input_box(
    ui: kui_ui::Ui&,
    base: u64,
    inp: const u8[:],
    well_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    var box = kui_ui::div(ui)
        .id_u64(active_inp_eid(base))
        .w_full()
        .max_h(128.0)
        .overflow_y_scroll()
        .px_pad(10.0)
        .py_pad(8.0)
        .rounded(8.0)
        .bg(well_bg)
        .border_1()
        .border_color(p.line)
        .flex_col();

    var start: i64 = 0;
    var idx: i64 = 0;
    while idx <= inp.len {
        let at_end = idx == inp.len;
        let is_nl = !at_end && inp[idx] == '\n';
        if at_end || is_nl {
            let seg = inp[start..idx];
            if seg.len > 0 {
                box = box.child(
                    kui_ui::text_el(ui, seg)
                        .w_full()
                        .font_mono()
                        .text_size(11.5)
                        .line_height(18.0)
                        .text_color(p.ink),
                );
            } else {
                box = box.child(kui_ui::div(ui).h(18.0));
            }
            start = idx + 1;
        }
        idx += 1;
    }
    box
}

fn build_context_list(
    ui: kui_ui::Ui&,
    steps: const GateTextLine[:],
    p: kui::ProPalette,
) -> kui_ui::El {
    var ol = kui_ui::div(ui).w_full().pt(6.0).flex_col().gap(4.0);
    var idx: i64 = 0;
    while idx < steps.len {
        let num_lbl = buf32(str(idx + 1, "."));
        ol = ol.child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_start()
                .gap(7.0)
                .child(
                    kui_ui::text_el(ui, num_lbl)
                        .w(14.0)
                        .flex_none()
                        .text_size(11.0)
                        .line_height(17.0)
                        .text_color(p.faint),
                )
                .child(
                    kui_ui::text_el(ui, steps[idx].text)
                        .flex_1()
                        .min_w_0()
                        .text_size(12.0)
                        .line_height(17.0)
                        .text_color(p.text),
                ),
        );
        idx += 1;
    }
    ol
}

fn join_holds(holds: const GateHoldLine[:]) -> u8[..256] {
    var out: u8[..256] = [];
    var idx: i64 = 0;
    while idx < holds.len {
        if idx > 0 && out.len + 2 <= 256 {
            out.append(", ");
        }
        let item = holds[idx].text;
        let avail = 256 - out.len;
        if avail > 0 && item.len > 0 {
            let n = utf8_clip(item, avail);
            if n > 0 { out.append(item[0..n]); }
        }
        idx += 1;
    }
    out
}

fn build_holds_row(
    ui: kui_ui::Ui&,
    holds: const GateHoldLine[:],
    is_zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let n = holds.len;
    if n <= 0 {
        return kui_ui::div(ui).flex_1();
    }
    let prefix = if is_zh {
        buf64(str("阻塞 ", n, " 个下游步骤："))
    } else if n == 1 {
        buf64("Holds 1 step: ")
    } else {
        buf64(str("Holds ", n, " steps: "))
    };
    let joined = join_holds(holds);
    kui_ui::div(ui)
        .flex_1()
        .min_w_0()
        .flex_row()
        .items_center()
        .gap(6.0)
        .overflow_hidden()
        .child(kui::pro_icon(ui, kui::ProIcon.Lock, 12.0, p.amber_ink))
        .child(
            kui_ui::text_el(ui, prefix)
                .flex_none()
                .text_size(12.0)
                .font_medium()
                .text_color(p.amber_ink)
                .whitespace_nowrap(),
        )
        .child(
            kui_ui::text_el(ui, joined)
                .flex_1()
                .min_w_0()
                .text_size(12.0)
                .text_color(p.muted)
                .truncate(),
        )
}

fn build_decided_rows(
    ui: kui_ui::Ui&,
    base: u64,
    ag: ApprovalGates&,
    narrow: bool,
    rm: bool,
    card_bg: kgpui::Hsla,
    well_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    var rows = kui_ui::div(ui).w_full().flex_col().gap(4.0);
    var idx: i64 = 0;
    while idx < ag.gates.len {
        let dg .= ag.gates[idx];
        let is_decided = dg.status != GateStatus.Open;
        let entry_amt = kui::pro_phase(ui, dec_entry_phase_eid(base, dg.id), is_decided, 0.24, 0.24);
        if is_decided || entry_amt > 0.002 {
            let row_open = is_decided && id_set_contains(ag.expanded_decided, dg.id);
            let is_rej = dg.status == GateStatus.Rejected;

            var dec_age: f32 = 999.0;
            let clk_idx = clock_map_find(ag.decided_clocks, dg.id);
            if clk_idx >= 0 {
                let age_v, moving = ag.decided_clocks[clk_idx].clock.time(0.28, rm);
                dec_age = age_v;
                if moving { ui.request_animation_frame(); }
            }
            let chk_on = is_decided && !is_rej && (rm || dec_age > 0.012);
            let chk_color = if dg.status == GateStatus.Edited { p.blue } else { p.green };

            let outcome_el = match dg.status {
                Approved => kui_ui::text_el(ui, kui::tr(ui, "Approved", "已批准"))
                    .flex_none()
                    .text_size(11.5)
                    .text_color(p.text)
                    .whitespace_nowrap(),
                Edited => kui_ui::div(ui)
                    .h(18.0)
                    .px_pad(6.0)
                    .flex_none()
                    .rounded(5.0)
                    .bg(p.accent_soft)
                    .flex_row()
                    .items_center()
                    .child(
                        kui_ui::text_el(ui, kui::tr(ui, "Edited", "已修改批准"))
                            .text_size(11.0)
                            .font_medium()
                            .text_color(p.blue)
                            .whitespace_nowrap(),
                    ),
                _ => kui_ui::div(ui)
                    .h(18.0)
                    .px_pad(6.0)
                    .flex_none()
                    .rounded(5.0)
                    .bg(p.red_soft)
                    .flex_row()
                    .items_center()
                    .child(
                        kui_ui::text_el(ui, kui::tr(ui, "Stopped the run", "已中止运行"))
                            .text_size(11.0)
                            .font_medium()
                            .text_color(p.red_ink)
                            .whitespace_nowrap(),
                    ),
            };

            let act_txt = localize_action(ui, dg);
            let reason_txt = localize_reason(ui, dg);
            let mark_el = if is_rej {
                kui_ui::div(ui)
                    .size(16.0)
                    .flex_none()
                    .rounded_full()
                    .bg(p.red_soft)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(kui_ui::svg_el(ui, MINI_CROSS_SVG, 9.5, 16.0, p.red_ink))
            } else {
                kui::pro_check_draw(ui, dec_chk_eid(base, dg.id), chk_on, 16.0, false, chk_color)
            };

            let row_id = dec_row_eid(base, dg.id);
            let hov_t = kui::pro_snappy(ui, kui_ui::eid_child(row_id, "hov"), ui.is_hovered(row_id));
            let prs_t = kui::pro_snappy(ui, kui_ui::eid_child(row_id, "prs"), ui.control_pressed(row_id));
            let sel_t = kui::pro_phase(ui, kui_ui::eid_child(row_id, "sel"), row_open, 0.20, 0.20);
            let hdr_bg = kui::pro_mix_color(kgpui::transparent_black(), well_bg, max(hov_t, sel_t * 0.65));

            var hdr_inner = kui_ui::div(ui)
                .relative()
                .top(if rm { 0.0 } else { 0.5 * prs_t })
                .w_full()
                .h(34.0)
                .px_pad(9.0)
                .flex_row()
                .items_center()
                .gap(8.0)
                .child(mark_el)
                .child(
                    kui_ui::text_el(ui, act_txt)
                        .flex_1()
                        .min_w_0()
                        .text_size(12.5)
                        .font_medium()
                        .text_color(p.ink)
                        .truncate(),
                );

            if !narrow {
                let dec_seed = agent_avatar_seed(dg.agent);
                hdr_inner = hdr_inner.child(
                    kui_ui::div(ui)
                        .flex_none()
                        .flex_row()
                        .items_center()
                        .gap(5.0)
                        .child(kui::agent_avatar(ui, dec_seed, 15.0, agent_accent(dg.agent, p), false))
                        .child(
                            kui_ui::text_el(ui, dg.agent)
                                .text_size(11.5)
                                .text_color(p.muted)
                                .whitespace_nowrap(),
                        ),
                );
            }

            hdr_inner = hdr_inner.child(outcome_el);

            if !narrow && dg.at.len > 0 {
                let at_lbl = buf48(str("· ", dg.at));
                hdr_inner = hdr_inner.child(
                    kui_ui::text_el(ui, at_lbl)
                        .flex_none()
                        .text_size(11.5)
                        .text_color(p.faint)
                        .whitespace_nowrap(),
                );
            }

            hdr_inner = hdr_inner.child(kui::pro_icon(
                ui,
                if row_open { kui::ProIcon.ChevronUp } else { kui::ProIcon.ChevronDown },
                12.0,
                p.faint,
            ));

            let header_tactile = kui_ui::div(ui)
                .id_u64(row_id)
                .role(kgpui::Role.Button)
                .aria_label(act_txt)
                .selected(row_open)
                .expanded(row_open)
                .tab_index(0)
                .w_full()
                .rounded(9.0)
                .bg(hdr_bg)
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(hdr_inner);

            var card_item = kui_ui::div(ui)
                .w_full()
                .rounded(9.0)
                .bg(card_bg)
                .border_1()
                .border_color(p.line)
                .shadow(gates_card_shadow(p.dark))
                .flex_col()
                .child(header_tactile);

            let det_amt = kui::pro_phase(ui, dec_fold_phase_eid(base, dg.id), row_open, 0.24, 0.24);
            if row_open || det_amt > 0.002 {
                var detail_col = kui_ui::div(ui)
                    .w_full()
                    .pl(32.0)
                    .pr(10.0)
                    .pb(10.0)
                    .flex_col()
                    .gap(6.0)
                    .child(
                        kui_ui::text_el(ui, reason_txt)
                            .text_size(12.0)
                            .text_color(p.text),
                    );
                if dg.has_input && dg.input.len > 0 {
                    detail_col = detail_col.child(
                        kui_ui::div(ui)
                            .w_full()
                            .px_pad(8.0)
                            .py_pad(6.0)
                            .rounded(6.0)
                            .bg(well_bg)
                            .child(
                                kui_ui::text_el(ui, dg.input)
                                    .font_mono()
                                    .text_size(11.0)
                                    .text_color(p.muted)
                                    .truncate(),
                            ),
                    );
                }
                if dg.has_note && dg.note.len > 0 {
                    detail_col = detail_col.child(
                        kui_ui::div(ui)
                            .w_full()
                            .px_pad(8.0)
                            .py_pad(6.0)
                            .rounded(6.0)
                            .bg(if is_rej { p.red_soft } else { p.accent_soft })
                            .child(
                                kui_ui::text_el(ui, dg.note)
                                    .text_size(12.0)
                                    .text_color(if is_rej { p.red_ink } else { p.blue }),
                            ),
                    );
                }
                card_item = card_item.child(kui::pro_fold(
                    ui,
                    dec_fold_eid(base, dg.id),
                    det_amt,
                    64.0,
                    detail_col,
                ));
            }

            var folded_entry = kui::pro_fold(
                ui,
                dec_entry_eid(base, dg.id),
                entry_amt,
                38.0,
                card_item,
            );
            if entry_amt < 0.998 {
                folded_entry = folded_entry.mt(-4.0 * (1.0 - entry_amt));
            }
            rows = rows.child(folded_entry);
        }
        idx += 1;
    }
    rows
}

// --- Section Builders (Summary Card, Active Deck, Cleared Card) ---

fn build_summary_card(
    ui: kui_ui::Ui&,
    base: u64,
    ag: const ApprovalGates&,
    open_len: i64,
    decided_len: i64,
    total_len: i64,
    held_steps: i64,
    any_rejected: bool,
    elapsed_ms: f32,
    narrow: bool,
    rm: bool,
    is_zh: bool,
    card_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    // Exact Rust priority order (`approval_gates.rs` L812-830):
    // open_len > 0 ALWAYS beats any_rejected!
    let pill_bg = if open_len > 0 {
        p.amber_soft
    } else if any_rejected {
        p.red_soft
    } else if ag.live {
        p.accent_soft
    } else {
        p.green_soft
    };
    let pill_fg = if open_len > 0 {
        p.amber_ink
    } else if any_rejected {
        p.red_ink
    } else if ag.live {
        p.blue
    } else {
        p.green_ink
    };
    let pill_txt: const u8[:] = if open_len > 0 {
        kui::tr(ui, "Waiting on you", "等待你审批")
    } else if any_rejected {
        kui::tr(ui, "Stopped", "已中止")
    } else if ag.live {
        kui::tr(ui, "Running", "运行中")
    } else {
        kui::tr(ui, "All clear", "全部通过")
    };
    let pulse_dot = open_len > 0 || (!any_rejected && ag.live);
    let pulse_alpha: f32 = if pulse_dot && !rm {
        0.45 + 0.55 * (abs(cos(((elapsed_ms / 1400.0) * TAU_F) as f64)) as f32)
    } else {
        1.0
    };

    let title_str = localize_title(ui, ag.title);
    let has_task_inline = !narrow && ag.has_task && ag.task.len > 0;

    var run_summary: u8[..128] = [];
    if open_len > 0 {
        if is_zh {
            run_summary.append(str("已暂停 — ", held_steps, " 个下游步骤等待 ", open_len, " 道关卡"));
        } else {
            let step_word: const u8[:] = if held_steps == 1 { " step" } else { " steps" };
            let gate_word: const u8[:] = if open_len == 1 { " gate" } else { " gates" };
            run_summary.append(str("Paused – ", held_steps, step_word, " wait on ", open_len, gate_word));
        }
    } else if any_rejected {
        run_summary.append(kui::tr(ui, "Stopped at rejected gate", "已在被拒绝的关卡处停止"));
    } else if ag.live {
        run_summary.append(kui::tr(ui, "Running – no gates blocking", "运行中 — 当前无阻塞关卡"));
    } else {
        run_summary.append(kui::tr(ui, "Completed – all gates decided", "已完成 — 全部关卡均已处理"));
    }

    let prog_ratio: f32 = (decided_len as f32) / max(1, total_len);
    let prog_fill = if any_rejected {
        p.red
    } else if open_len == 0 {
        p.green
    } else {
        p.blue
    };

    var hdr = kui_ui::div(ui)
        .w_full()
        .px_pad(12.0)
        .py_pad(9.0)
        .border_b_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .gap(8.0)
        .child(kui_ui::svg_el(ui, STACK_MARK_SVG, 16.0, 16.0, p.muted))
        .child(
            kui_ui::text_el(ui, title_str)
                .flex_none()
                .text_size(13.0)
                .font_medium()
                .text_color(p.strong)
                .whitespace_nowrap(),
        );

    if has_task_inline {
        let task_str = localize_task(ui, ag.task);
        hdr = hdr.child(
            kui_ui::text_el(ui, task_str)
                .flex_1()
                .min_w_0()
                .text_size(13.0)
                .text_color(p.muted)
                .truncate(),
        );
    } else {
        hdr = hdr.child(kui_ui::div(ui).flex_1());
    }

    if decided_len > 1 {
        hdr = hdr.child(gates_small_btn(
            ui,
            top_reset_eid(base),
            kui::tr(ui, "Replay", "重置"),
            true,
            kui::ProIcon.Undo,
            kui::ProBtnStyle.Ghost,
            rm,
            p,
        ));
    }

    var pill = kui_ui::div(ui)
        .h(20.0)
        .px_pad(7.0)
        .flex_none()
        .rounded(5.0)
        .bg(pill_bg)
        .flex_row()
        .items_center()
        .gap(5.0);
    if pulse_dot {
        pill = pill.child(
            kui_ui::div(ui)
                .size(6.0)
                .rounded_full()
                .bg(pill_fg.opacity(pulse_alpha)),
        );
    }
    pill = pill.child(kui::pro_swap_label(
        ui,
        sum_pill_lbl_eid(base),
        pill_txt,
        11.5,
        pill_fg,
        true,
    ));
    hdr = hdr.child(pill);

    let dec_suffix = buf32(str(" / ", total_len));
    let col_wait = kui_ui::div(ui)
        .w(if narrow { 120.0 } else { 132.0 })
        .flex_none()
        .px_pad(12.0)
        .flex_col()
        .gap(1.0)
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "WAITING ON YOU", "待你处理"))
                .text_size(10.5)
                .font_medium()
                .text_color(p.muted)
                .whitespace_nowrap(),
        )
        .child(build_rolling_int(ui, open_num_eid(base), open_len, "", p));

    let col_dec = kui_ui::div(ui)
        .w(if narrow { 100.0 } else { 104.0 })
        .flex_none()
        .px_pad(12.0)
        .border_l_1()
        .border_color(p.line)
        .flex_col()
        .gap(1.0)
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "DECIDED", "已决定"))
                .text_size(10.5)
                .font_medium()
                .text_color(p.muted)
                .whitespace_nowrap(),
        )
        .child(build_rolling_int(ui, decided_num_eid(base), decided_len, dec_suffix, p));

    var col_run = kui_ui::div(ui)
        .flex_1()
        .min_w(180.0)
        .px_pad(12.0)
        .flex_col()
        .gap(1.0);
    if !narrow {
        col_run = col_run.border_l_1().border_color(p.line);
    }
    col_run = col_run
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "RUN", "运行状态"))
                .text_size(10.5)
                .font_medium()
                .text_color(p.muted)
                .whitespace_nowrap(),
        )
        .child(
            kui_ui::div(ui)
                .w_full()
                .overflow_hidden()
                .child(kui::pro_swap_label(
                    ui,
                    run_sum_lbl_eid(base),
                    run_summary,
                    13.0,
                    p.ink,
                    true,
                )),
        );

    let stats_row = kui_ui::div(ui)
        .w_full()
        .py_pad(9.0)
        .flex_row()
        .flex_wrap()
        .items_center()
        .child(col_wait)
        .child(col_dec)
        .child(col_run);

    let prog_wrap = kui_ui::div(ui)
        .w_full()
        .px_pad(12.0)
        .pb(9.0)
        .child(kui::pro_spring_bar_keyed(
            ui,
            gates_prog_bar_eid(base),
            prog_ratio,
            prog_fill,
            p.chip,
            3.0,
            2.0,
        ));

    kui_ui::div(ui)
        .id_u64(summary_eid(base))
        .w_full()
        .rounded(12.0)
        .bg(card_bg)
        .border_1()
        .border_color(p.line)
        .shadow(gates_card_shadow(p.dark))
        .overflow_hidden()
        .flex_col()
        .child(hdr)
        .child(stats_row)
        .child(prog_wrap)
}

fn build_active_deck(
    ui: kui_ui::Ui&,
    base: u64,
    ag: const ApprovalGates&,
    open_idxs: const i64[:],
    cur_pos: i64,
    rise_t: f32,
    shake_dx: f32,
    narrow: bool,
    rm: bool,
    is_zh: bool,
    card_bg: kgpui::Hsla,
    well_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    let open_len = open_idxs.len;
    let active_idx = open_idxs[cur_pos];
    let active .= ag.gates[active_idx];
    let peek: f32 = 9.0;
    let back_count = min(2, max(0, open_len - 1));
    let top_pad = back_count * peek;

    var pile = kui_ui::div(ui)
        .relative()
        .w_full()
        .pt(top_pad)
        .left(shake_dx)
        .flex_col();

    if back_count > 0 {
        pile = append_peeking_cards(
            ui,
            base,
            ag.gates,
            open_idxs,
            cur_pos,
            back_count,
            top_pad,
            peek,
            card_bg,
            p,
            pile,
        );
    }

    let is_editing = ag.has_editing_gate && bytes_eq(ag.editing_gate, active.id);
    let active_seed = agent_avatar_seed(active.agent);
    let avatar_el = kui::agent_avatar(ui, active_seed, 20.0, agent_accent(active.agent, p), true);
    let who_suffix = buf96(str(" · ", gate_kind_label(ui, active.kind), " · ", active.at));
    let action_loc = localize_action(ui, active);
    let reason_loc = localize_reason(ui, active);

    // Payload section: real inline `kui::Editor` edit fold + readonly diff/input fold
    var payload_el = kui_ui::div(ui).w_full().flex_col();

    let edit_amt = kui::pro_phase(ui, gate_edit_phase_eid(base), is_editing, 0.24, 0.24);
    if is_editing || edit_amt > 0.002 {
        let edit_hint = kui::tr(
            ui,
            "EDIT BEFORE APPROVING  ·  ⌘↵ TO APPROVE",
            "批准前修改参数或指令  ·  按 ⌘↵ 确认",
        );
        let ph = kui::tr(
            ui,
            "Edit arguments or describe what should change…",
            "编辑参数内容，或说明需要修改的地方…",
        );
        let ed_el = kui::input_multi(
            ui,
            ag.payload_editor,
            ph,
            12.0,
            16.0,
            62.0,
            62.0,
            p.ink,
            p.faint,
            p.accent_soft,
        );
        let edit_box = kui_ui::div(ui)
            .w_full()
            .flex_col()
            .gap(5.0)
            .child(
                kui_ui::text_el(ui, edit_hint)
                    .text_size(10.5)
                    .font_medium()
                    .text_color(p.blue),
            )
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .h(82.0)
                    .p(9.0)
                    .rounded(8.0)
                    .bg(p.subtle)
                    .border_1()
                    .border_color(if ui.is_focus_visible(ag.payload_editor.id) { p.focus } else { p.line_strong })
                    .child(ed_el),
            );
        payload_el = payload_el.child(kui::pro_fold(
            ui,
            gate_edit_fold_eid(base),
            edit_amt,
            104.0,
            edit_box,
        ));
    }

    let has_ro = active.diffs.len > 0 || (active.has_input && active.input.len > 0);
    let ro_amt = kui::pro_phase(ui, gate_ro_phase_eid(base), !is_editing, 0.24, 0.24);
    if has_ro && (!is_editing || ro_amt > 0.002) {
        let ro_box = if active.diffs.len > 0 {
            build_diff_box(ui, base, active.diffs, well_bg, p)
        } else {
            build_input_box(ui, base, active.input, well_bg, p)
        };
        payload_el = payload_el.child(kui::pro_fold(
            ui,
            gate_ro_fold_eid(base),
            ro_amt,
            168.0,
            kui_ui::div(ui).w_full().flex_col().child(ro_box),
        ));
    }

    // Stepped body inside front card
    var body_col = kui_ui::div(ui)
        .w_full()
        .flex_col()
        .gap(10.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .gap(8.0)
                .child(avatar_el)
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .flex_row()
                        .items_center()
                        .overflow_hidden()
                        .child(
                            kui_ui::text_el(ui, active.agent)
                                .flex_none()
                                .text_size(12.0)
                                .font_medium()
                                .text_color(p.text)
                                .whitespace_nowrap(),
                        )
                        .child(
                            kui_ui::text_el(ui, who_suffix)
                                .flex_1()
                                .min_w_0()
                                .text_size(12.0)
                                .text_color(p.muted)
                                .truncate(),
                        ),
                )
                .child(
                    kui_ui::div(ui)
                        .h(20.0)
                        .px_pad(7.0)
                        .flex_none()
                        .rounded(5.0)
                        .bg(p.amber_soft)
                        .flex_row()
                        .items_center()
                        .gap(4.0)
                        .child(kui::pro_icon(ui, kui::ProIcon.Lock, 11.0, p.amber_ink))
                        .child(
                            kui_ui::text_el(ui, kui::tr(ui, "Blocking", "阻塞中"))
                                .text_size(11.5)
                                .font_medium()
                                .text_color(p.amber_ink)
                                .whitespace_nowrap(),
                        ),
                ),
        )
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_col()
                .gap(3.0)
                .child(
                    kui_ui::text_el(ui, action_loc)
                        .text_size(15.0)
                        .font_medium()
                        .line_height(22.0)
                        .text_color(p.strong),
                )
                .child(
                    kui_ui::text_el(ui, reason_loc)
                        .text_size(12.5)
                        .line_height(18.0)
                        .text_color(p.text),
                ),
        )
        .child(payload_el);

    if active.context.len > 0 {
        let ctx_id = ctx_btn_eid(base);
        let ctx_lbl = kui::tr(ui, "Full context", "完整上下文");
        var ctx_sec = kui_ui::div(ui)
            .w_full()
            .flex_col()
            .child(
                kui_ui::div(ui)
                    .id_u64(ctx_id)
                    .role(kgpui::Role.Button)
                    .aria_label(ctx_lbl)
                    .expanded(ag.context_open)
                    .tab_index(0)
                    .w(116.0)
                    .h(22.0)
                    .px_pad(6.0)
                    .ml(-6.0)
                    .rounded(5.0)
                    .flex_row()
                    .items_center()
                    .gap(4.0)
                    .hover_bg(p.hover)
                    .cursor_pointer()
                    .focus_ring(p.focus)
                    .child(
                        kui_ui::text_el(ui, ctx_lbl)
                            .text_size(12.0)
                            .font_medium()
                            .text_color(if ui.is_hovered(ctx_id) { p.ink } else { p.text })
                            .whitespace_nowrap(),
                    )
                    .child(kui::pro_icon(
                        ui,
                        if ag.context_open { kui::ProIcon.ChevronUp } else { kui::ProIcon.ChevronDown },
                        12.0,
                        p.muted,
                    )),
            );
        let ctx_amt = kui::pro_phase(ui, ctx_phase_eid(base), ag.context_open, 0.24, 0.24);
        if ag.context_open || ctx_amt > 0.002 {
            ctx_sec = ctx_sec.child(kui::pro_fold(
                ui,
                ctx_fold_eid(base),
                ctx_amt,
                56.0,
                build_context_list(ui, active.context, p),
            ));
        }
        body_col = body_col.child(ctx_sec);
    }

    let stepped_body = kui::pro_step_transition(
        ui,
        gate_step_tx_eid(base),
        ag.gate_step_serial,
        body_col,
    );

    let edit_lbl = if is_editing {
        kui::tr(ui, "Cancel", "取消编辑")
    } else {
        kui::tr(ui, "Edit", "修改后批准")
    };
    let reject_lbl = kui::tr(ui, "Reject", "拒绝");
    let approve_lbl = if is_editing {
        kui::tr(ui, "Approve changes", "按修改批准")
    } else {
        kui::tr(ui, "Approve", "批准")
    };

    let ease_rise = kui::pro_ease(rise_t);
    let dy_rise = -10.0 * (1.0 - ease_rise);
    let alpha_rise = 0.65 + 0.35 * ease_rise;

    let front_card = kui_ui::div(ui)
        .id_u64(front_card_eid(base))
        .relative()
        .top(dy_rise)
        .opacity(alpha_rise)
        .w_full()
        .min_h(262.0)
        .p(if narrow { 13.0 } else { 15.0 })
        .rounded(14.0)
        .bg(card_bg)
        .border_1()
        .border_color(p.line_strong)
        .shadow(gates_card_shadow(p.dark))
        .flex_col()
        .gap(10.0)
        .child(stepped_body)
        .child(kui_ui::div(ui).flex_1())
        .child(
            kui_ui::div(ui)
                .w_full()
                .pt(4.0)
                .flex_row()
                .flex_wrap()
                .items_center()
                .gap(6.0)
                .child(gates_small_btn(
                    ui,
                    edit_btn_eid(base),
                    edit_lbl,
                    true,
                    kui::ProIcon.NewChat,
                    kui::ProBtnStyle.Ghost,
                    rm,
                    p,
                ))
                .child(kui_ui::div(ui).flex_1())
                .child(gates_small_btn(
                    ui,
                    reject_btn_eid(base),
                    reject_lbl,
                    false,
                    kui::ProIcon.Close,
                    kui::ProBtnStyle.Secondary,
                    rm,
                    p,
                ))
                .child(gates_small_btn(
                    ui,
                    approve_btn_eid(base),
                    approve_lbl,
                    false,
                    kui::ProIcon.Check,
                    kui::ProBtnStyle.Primary,
                    rm,
                    p,
                )),
        );

    pile = pile.child(front_card);

    var footer = kui_ui::div(ui)
        .w_full()
        .min_h(34.0)
        .pt(10.0)
        .px_pad(2.0)
        .flex_row()
        .items_center()
        .justify_between()
        .gap(12.0)
        .child(build_holds_row(ui, active.holds, is_zh, p));

    if open_len > 1 {
        let page_txt = if is_zh {
            buf32(str(cur_pos + 1, " / ", open_len))
        } else {
            buf32(str(cur_pos + 1, " of ", open_len))
        };
        let pager = kui_ui::div(ui)
            .flex_none()
            .flex_row()
            .items_center()
            .gap(2.0)
            .child(gates_icon_btn(
                ui,
                prev_gate_eid(base),
                kui::tr(ui, "Previous request", "上一项请求"),
                kui::ProIcon.ChevronLeft,
                24.0,
                rm,
                p,
            ))
            .child(
                kui_ui::div(ui)
                    .min_w(44.0)
                    .flex_row()
                    .justify_center()
                    .child(kui::pro_swap_label(
                        ui,
                        gate_page_lbl_eid(base),
                        page_txt,
                        12.0,
                        p.muted,
                        false,
                    )),
            )
            .child(gates_icon_btn(
                ui,
                next_gate_eid(base),
                kui::tr(ui, "Next request", "下一项请求"),
                kui::ProIcon.ChevronRight,
                24.0,
                rm,
                p,
            ));
        footer = footer.child(pager);
    }

    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .child(pile)
        .child(footer)
}

fn build_cleared_card(
    ui: kui_ui::Ui&,
    base: u64,
    any_rejected: bool,
    clear_chk_on: bool,
    rm: bool,
    well_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    let head_txt: const u8[:] = if any_rejected {
        kui::tr(ui, "Run stopped at rejected gate", "运行已在拒绝关卡处停止")
    } else {
        kui::tr(ui, "All approval gates cleared", "所有审批关卡均已放行")
    };
    let sub_txt: const u8[:] = if any_rejected {
        kui::tr(
            ui,
            "Downstream steps held behind the rejected gate were not executed.",
            "受拒绝关卡保护的下游步骤均未执行。",
        )
    } else {
        kui::tr(
            ui,
            "Downstream deployment and launch steps are unblocked.",
            "下游部署与发布步骤已解除阻塞并继续执行。",
        )
    };
    let mark_el = if any_rejected {
        kui_ui::div(ui)
            .size(28.0)
            .rounded_full()
            .bg(p.red_soft)
            .flex_row()
            .items_center()
            .justify_center()
            .child(kui_ui::svg_el(ui, MINI_CROSS_SVG, 12.0, 16.0, p.red_ink))
    } else {
        kui::pro_check_draw(ui, all_clear_chk_eid(base), clear_chk_on, 28.0, false, p.green)
    };

    kui_ui::div(ui)
        .w_full()
        .py_pad(22.0)
        .px_pad(16.0)
        .rounded(14.0)
        .bg(well_bg)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .items_center()
        .justify_center()
        .gap(5.0)
        .child(mark_el)
        .child(
            kui_ui::text_el(ui, head_txt)
                .text_size(13.5)
                .font_medium()
                .text_color(p.ink),
        )
        .child(
            kui_ui::text_el(ui, sub_txt)
                .text_size(12.0)
                .text_color(p.muted)
                .text_center(),
        )
        .child(
            kui_ui::div(ui)
                .mt(6.0)
                .child(gates_small_btn(
                    ui,
                    empty_replay_eid(base),
                    kui::tr(ui, "Replay stack", "重新演示审批栈"),
                    true,
                    kui::ProIcon.Refresh,
                    kui::ProBtnStyle.Secondary,
                    rm,
                    p,
                )),
        )
}

// --- Main Render Entry Points ---

fn render(ag: ApprovalGates&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = ui.reduced_motion || kui::disabled_motion();
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let now = kui_ui::now_secs();
    if ag.boot_at < 0.0 || now < ag.boot_at {
        ag.boot_at = now;
    }
    let elapsed_secs = max(0.0, (now - ag.boot_at) as f32);
    let elapsed_ms = elapsed_secs * 1000.0;

    let base = kui_ui::eid_hash(id(ag));

    // Measure responsive width (desktop vs narrow < 500px) with frame-0 viewport fallback
    let measured = ui.bounds_of(col_eid(base)).size.width;
    let fallback_w = min(560.0, max(0.0, ui.viewport_w - 32.0));
    let cw = if measured > 20.0 {
        measured
    } else if fallback_w > 20.0 {
        fallback_w
    } else {
        ag.measured_width
    };
    ag.measured_width = cw;
    let narrow = cw < 500.0;

    // 1. Loading skeleton state (`approval_gates.rs` L701-721)
    if ag.loading {
        if !rm { ui.request_animation_frame(); }
        let phase: f32 = if rm { 0.5 } else { frac_f32(elapsed_secs * 0.5) };
        let skel_w = min(560.0, max(120.0, cw));
        return kui_ui::div(ui)
            .id_u64(base)
            .w_full()
            .py_pad(24.0)
            .px_pad(16.0)
            .flex_row()
            .justify_center()
            .child(
                kui_ui::div(ui)
                    .id_u64(col_eid(base))
                    .w_full()
                    .max_w(560.0)
                    .flex_col()
                    .gap(14.0)
                    .child(kui::pro_skeleton_bar_shimmer(ui, skel_w, 92.0, 12.0, phase))
                    .child(kui::pro_skeleton_bar_shimmer(ui, skel_w, 280.0, 14.0, phase)),
            );
    }

    // 2. Empty state (`approval_gates.rs` L723-739)
    if ag.empty || ag.gates.len == 0 {
        return kui_ui::div(ui)
            .id_u64(base)
            .w_full()
            .py_pad(22.0)
            .px_pad(16.0)
            .flex_col()
            .items_center()
            .child(
                kui_ui::div(ui)
                    .id_u64(col_eid(base))
                    .w_full()
                    .max_w(560.0)
                    .child(kui::pro_empty_state(
                        ui,
                        kui::ProIcon.Shield,
                        kui::tr(ui, "No approval gates in this run", "本次运行暂无审批关卡"),
                        kui::tr(
                            ui,
                            "Gates appear automatically whenever an agent pauses for file, tool, or outbound message approval.",
                            "当智能体因文件改动、工具调用或对外消息暂停等待确认时，审批卡将自动堆叠于此。",
                        ),
                    )),
            );
    }

    // 3. Process interactions (editor input, button clicks, peek clicks, decided row toggles, keyboard)
    update_interactions(ag, ui, base, rm, is_zh);

    // 4. Recompute open indices, stats, & ensure editor seeded if editing active gate
    let open_idxs = collect_open_indices(ag.gates);
    let open_len = open_idxs.len;
    let cur_pos = clamped_cursor(ag, open_len);
    if open_len > 0 {
        let active_idx = open_idxs[cur_pos];
        if ag.has_editing_gate && bytes_eq(ag.editing_gate, ag.gates[active_idx].id) {
            ensure_editor_seeded(ag, base, active_idx);
        }
    }

    if !rm && (open_len > 0 || ag.live) {
        ui.request_animation_frame();
    }

    // 5. Sample deck_rise slide & reject_shake horizontal sine oscillation (`0.28s, ±4px`)
    let rise_v, rise_moving = ag.deck_rise.value(rm);
    if rise_moving { ui.request_animation_frame(); }
    let rise_t: f32 = if rm { 1.0 } else { kui_ui::clamp01(rise_v) };

    var shake_dx: f32 = 0.0;
    if ag.last_rejected && !rm {
        let age, shaking = ag.reject_shake.time(0.28, rm);
        if shaking {
            ui.request_animation_frame();
            let u = age / 0.28;
            shake_dx = (sin((u * TAU_F * 2.0) as f64) as f32) * 4.0 * (1.0 - u);
        }
    }

    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1f) } else { kui_ui::rgb(0xffffff) };
    let well_bg = if p.dark {
        kgpui::hsla(0.0, 0.0, 1.0, 0.035)
    } else {
        kgpui::hsla(0.0, 0.0, 0.0, 0.026)
    };

    let total_len = ag.gates.len;
    let decided_len = decided_count(ag);
    let held_steps = held_step_count(ag);
    let any_rejected = any_gate_rejected(ag.gates);

    // 6. Top Summary Card
    let summary_card = build_summary_card(
        ui,
        base,
        ag,
        open_len,
        decided_len,
        total_len,
        held_steps,
        any_rejected,
        elapsed_ms,
        narrow,
        rm,
        is_zh,
        card_bg,
        p,
    );

    // 7. Stacked Open Deck / Cleared Card with smooth `pro_fold` swap
    let open_amt = kui::pro_phase(ui, open_deck_phase_eid(base), open_len > 0, 0.24, 0.24);
    let cleared_amt = kui::pro_phase(ui, cleared_deck_phase_eid(base), open_len == 0, 0.24, 0.24);

    let clear_age, clear_moving = ag.clear_clock.time(0.28, rm);
    if clear_moving { ui.request_animation_frame(); }
    let clear_chk_on = !any_rejected && (rm || clear_age > 0.012);

    var stack_section = kui_ui::div(ui).w_full().flex_col();
    if open_len > 0 {
        let deck_el = build_active_deck(
            ui,
            base,
            ag,
            open_idxs,
            cur_pos,
            rise_t,
            shake_dx,
            narrow,
            rm,
            is_zh,
            card_bg,
            well_bg,
            p,
        );
        stack_section = stack_section.child(kui::pro_fold(
            ui,
            open_deck_fold_eid(base),
            open_amt,
            364.0,
            deck_el,
        ));
    }
    if open_len == 0 || cleared_amt > 0.002 {
        let clr_el = build_cleared_card(ui, base, any_rejected, clear_chk_on, rm, well_bg, p);
        stack_section = stack_section.child(kui::pro_fold(
            ui,
            cleared_deck_fold_eid(base),
            cleared_amt,
            138.0,
            clr_el,
        ));
    }

    // 8. Column assembly
    var col = kui_ui::div(ui)
        .id_u64(col_eid(base))
        .w_full()
        .max_w(560.0)
        .flex_col()
        .gap(12.0)
        .child(summary_card)
        .child(stack_section);

    // 9. Decided History Section (ONLY shown when `decided_len > 0`)
    if decided_len > 0 {
        let dec_rows = build_decided_rows(ui, base, ag, narrow, rm, card_bg, well_bg, p);
        col = col.child(
            kui_ui::div(ui)
                .w_full()
                .mt(6.0)
                .flex_col()
                .gap(6.0)
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "DECIDED", "已决定记录"))
                        .text_size(10.5)
                        .font_medium()
                        .text_color(p.muted),
                )
                .child(dec_rows),
        );
    }

    // 10. Root Group + Floating Timed Toast (`pro_timed_toast`)
    let a11y_group = kui::tr(
        ui,
        "Stacked agent approval gates and decided history",
        "智能体运行待审批卡堆叠与已决定记录",
    );
    var root = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(a11y_group)
        .tab_index(0)
        .relative()
        .w_full()
        .py_pad(22.0)
        .px_pad(16.0)
        .flex_col()
        .items_center()
        .border_1()
        .border_color(kgpui::transparent_black())
        .focus_ring(p.focus)
        .child(col);

    if ag.has_toast && ag.toast_msg.len > 0 {
        root = root.child(kui::pro_timed_toast(ui, toast_eid(base), ag.toast_timer, ag.toast_msg));
    }

    root
}

// Legacy argument-order compatibility overload (`render(ui, ag)`).
fn render(ui: kui_ui::Ui&, ag: ApprovalGates&) -> kui_ui::El {
    render(ag, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: ApprovalGates[>..] = [];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("approval-gates"); }
    buf48(str("approval-gates-", slot))
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let _slot_idx = slot;
    while previews.len <= _slot_idx { previews.push(ApprovalGates {}); }
    let st .= previews[_slot_idx];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        st = new(sid);
    }
    st.render(ui)
}
