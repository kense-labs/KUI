// InlineDiff — Inline AI prose diff viewer with word-level accept/reject, gliding popover,
// keyboard navigation, smooth collapse/settle motion, and full multi-level undo stack.
// 1:1 source-level, visual, layout, motion, keyboard, responsive, and interaction pure-K port of:
//   - KUI registry/src/components/inline_diff.rs (commit 1bc549e)
//   - KUI apps/story/src/extra_story/affect_pro.rs ("inline-diff")

namespace kui_inline_diff;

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

// --- Constants & SVG Artwork (1:1 with inline_diff.rs L24, L281, L1399-1404) ---

const MAX_SEGMENTS: i64 = 48;
const MAX_CHANGES: i64 = 32;
const MAX_HISTORY_BATCHES: i64 = 64;
const MAX_HISTORY_ITEMS: i64 = 256;
const MAX_EVENTS: i64 = 16;
const MAX_TOKENS: i64 = 256;

const TWIN_SPARK_SVG: const u8[:] = "<path d=\"M8 1.75c.3 2.9 1.35 3.95 4.25 4.25-2.9.3-3.95 1.35-4.25 4.25C7.7 7.35 6.65 6.3 3.75 6 6.65 5.7 7.7 4.65 8 1.75Z\" fill=\"currentColor\"></path><path d=\"M12.5 10.25c.15 1.25.6 1.7 1.75 1.75-1.15.15-1.6.6-1.75 1.75-.15-1.15-.6-1.6-1.75-1.75 1.15-.05 1.6-.5 1.75-1.75Z\" fill=\"currentColor\" opacity=\"0.7\"></path>";

const DEFAULT_ORIG: const u8[:] = "Hi everyone, the new dashboard is now available for all users. It loads a lot faster than before, and you can now export any report to CSV with just a single click. Let us know what you think!";
const DEFAULT_SUGG: const u8[:] = "Hi everyone, the new dashboard is now available for all users. It loads twice as fast, and you can now export any report to CSV in one click. Let us know what you think!";
const DEFAULT_LABEL: const u8[:] = "Suggested by AI · Make it shorter";

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:inline_diff:slot0",  "demo:inline_diff:slot1",
    "demo:inline_diff:slot2",  "demo:inline_diff:slot3",
    "demo:inline_diff:slot4",  "demo:inline_diff:slot5",
    "demo:inline_diff:slot6",  "demo:inline_diff:slot7",
    "demo:inline_diff:slot8",  "demo:inline_diff:slot9",
    "demo:inline_diff:slot10", "demo:inline_diff:slot11",
    "demo:inline_diff:slot12", "demo:inline_diff:slot13",
    "demo:inline_diff:slot14", "demo:inline_diff:slot15",
];

// --- ElementId Helpers (matching pro_eid(&self.id, ...) in inline_diff.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn diff_base_eid(id: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id.len > 0 { id } else { "inline-diff" })
}

fn card_frame_eid(base: u64) -> u64 { eid_key(base, "card-frame") }
fn loading_eid(base: u64) -> u64 { eid_key(base, "loading-shell") }
fn empty_eid(base: u64) -> u64 { eid_key(base, "empty-shell") }
fn chg_pill_eid(base: u64, idx: i64) -> u64 { kui_ui::eid_index(eid_key(base, "chg-pill"), idx) }
fn acc_chk_eid(base: u64, idx: i64) -> u64 { kui_ui::eid_index(eid_key(base, "acc-chk"), idx) }
fn pop_hit_eid(base: u64) -> u64 { eid_key(base, "diff-pop-hit") }
fn pop_pres_eid(base: u64) -> u64 { eid_key(base, "diff-pop-pres") }
fn pop_x_eid(base: u64) -> u64 { eid_key(base, "pop-x") }
fn pop_y_eid(base: u64) -> u64 { eid_key(base, "pop-y") }
fn pop_acc_eid(base: u64) -> u64 { eid_key(base, "pop-accept-btn") }
fn pop_rej_eid(base: u64) -> u64 { eid_key(base, "pop-reject-btn") }
fn foot_tx_eid(base: u64) -> u64 { eid_key(base, "dfc-foot-tx") }
fn pend_n_eid(base: u64) -> u64 { eid_key(base, "pend-n") }
fn inline_undo_eid(base: u64) -> u64 { eid_key(base, "inline-undo-icon") }
fn nav_prev_eid(base: u64) -> u64 { eid_key(base, "nav-prev") }
fn nav_next_eid(base: u64) -> u64 { eid_key(base, "nav-next") }
fn btn_rej_all_eid(base: u64) -> u64 { eid_key(base, "btn-reject-all") }
fn btn_acc_all_eid(base: u64) -> u64 { eid_key(base, "btn-accept-all") }
fn done_chk_eid(base: u64) -> u64 { eid_key(base, "done-chk") }
fn done_undo_eid(base: u64) -> u64 { eid_key(base, "done-undo-btn") }
fn done_reset_eid(base: u64) -> u64 { eid_key(base, "done-reset-btn") }
fn toast_eid(base: u64) -> u64 { eid_key(base, "toast-banner") }

// --- UTF-8 Safe Bounded Buffers & Utility Helpers ---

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

fn buf64(src: const u8[:]) -> u8[..64] {
    var out: u8[..64] = [];
    let n = utf8_clip(src, 64);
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

fn is_ascii_ws(ch: u8) -> bool {
    ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r' || ch == 11 || ch == 12
}

fn is_prose_punct_byte(ch: u8) -> bool {
    ch == '.' || ch == ',' || ch == '!' || ch == '?' || ch == ';' || ch == ':'
}

fn is_punct_token(tok: const u8[:]) -> bool {
    if tok.len == 0 { return false; }
    var idx: i64 = 0;
    while idx < tok.len {
        if !is_prose_punct_byte(tok[idx]) { return false; }
        idx += 1;
    }
    true
}

fn frac_f32(val: f32) -> f32 {
    let fl = floor(val as f64) as f32;
    val - fl
}

fn inline_diff_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.055), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

fn key_is_tab(kn: const u8[:]) -> bool { kn == "Tab" || kn == "tab" }
fn key_is_left(kn: const u8[:]) -> bool { kn == "Left" || kn == "ArrowLeft" || kn == "left" || kn == "arrowleft" }
fn key_is_right(kn: const u8[:]) -> bool { kn == "Right" || kn == "ArrowRight" || kn == "right" || kn == "arrowright" }
fn key_is_return(kn: const u8[:]) -> bool { kn == "Return" || kn == "Enter" || kn == "return" || kn == "enter" }
fn key_is_backspace(kn: const u8[:]) -> bool { kn == "Backspace" || kn == "backspace" }
fn key_is_escape(kn: const u8[:]) -> bool { kn == "Escape" || kn == "escape" }
fn key_is_y(kn: const u8[:]) -> bool { kn == "y" || kn == "Y" || kn == "KeyY" }
fn key_is_n(kn: const u8[:]) -> bool { kn == "n" || kn == "N" || kn == "KeyN" }
fn key_is_z(kn: const u8[:]) -> bool { kn == "z" || kn == "Z" || kn == "KeyZ" }

// --- Public Data Types & Enums (1:1 with inline_diff.rs L26-50, L186-225) ---

// Resolution state of an individual `DiffSegment.Change`.
enum DiffDecision {
    Pending,
    Accepted,
    Rejected,
}

// Unchanged or changed prose run rendered inside `InlineDiff`.
enum DiffSegment {
    Equal {
        text: u8[..256],
    },
    Change {
        remove: u8[..128],
        insert: u8[..128],
    },
}

fn seg_equal(txt: const u8[:]) -> DiffSegment {
    DiffSegment.Equal { text: buf256(txt) }
}

fn seg_change(rem: const u8[:], ins_s: const u8[:]) -> DiffSegment {
    DiffSegment.Change { remove: buf128(rem), insert: buf128(ins_s) }
}

// Typed events emitted by `InlineDiff`.
enum InlineDiffEvent {
    Decided {
        change_index: i64,
        decision: DiffDecision,
        current_text: u8[..512],
    },
    BulkDecided {
        decision: DiffDecision,
        current_text: u8[..512],
    },
    Undone {
        current_text: u8[..512],
    },
    Done {
        current_text: u8[..512],
    },
    Reset,
}

struct ChangeSlot {
    remove: u8[..128] = [],
    insert: u8[..128] = [],
    decision: DiffDecision = DiffDecision.Pending,
    has_decided_at: bool = false,
    decided_at_secs: f64 = -1.0,
    accept_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
}

struct HistoryItem {
    change_index: i64 = 0,
    prev: DiffDecision = DiffDecision.Pending,
}

struct HistoryBatch {
    start: i64 = 0,
    len: i64 = 0,
}

// --- Word-Level DP LCS Diffing (1:1 with inline_diff.rs L52-184) ---

struct TokenSpan {
    start: i64 = 0,
    end: i64 = 0,
}

enum DiffOpKind {
    Eq,
    Del,
    Ins,
}

struct DiffOp {
    kind: DiffOpKind = DiffOpKind.Eq,
    start: i64 = 0,
    end: i64 = 0,
}

fn default_diff_pair() -> const u8[:], const u8[:] {
    return DEFAULT_ORIG, DEFAULT_SUGG;
}

fn tokenize_prose(src: const u8[:]) -> TokenSpan[..256] {
    var out: TokenSpan[..256] = [];
    var pos: i64 = 0;
    while pos < src.len && out.len < MAX_TOKENS {
        while pos < src.len && is_ascii_ws(src[pos]) {
            pos += 1;
        }
        if pos >= src.len { break; }
        let w_start = pos;
        while pos < src.len && !is_ascii_ws(src[pos]) {
            pos += 1;
        }
        let w_end = pos;
        var trim_end = w_end;
        while trim_end > w_start && is_prose_punct_byte(src[trim_end - 1]) {
            trim_end -= 1;
        }
        if trim_end == w_start {
            out.push(TokenSpan { start: w_start, end: w_end });
        } else {
            out.push(TokenSpan { start: w_start, end: trim_end });
            if trim_end < w_end && out.len < MAX_TOKENS {
                out.push(TokenSpan { start: trim_end, end: w_end });
            }
        }
    }
    out
}

fn join_spans_128(src: const u8[:], spans: const TokenSpan[:]) -> u8[..128] {
    var out: u8[..128] = [];
    var idx: i64 = 0;
    while idx < spans.len {
        let sp = spans[idx];
        let tok = src[sp.start..sp.end];
        if out.len > 0 && !is_punct_token(tok) {
            if out.len < 128 { out.push(' '); }
        }
        let room = 128 - out.len;
        if room > 0 {
            let n = utf8_clip(tok, room);
            if n > 0 { out.append(tok[0..n]); }
        }
        idx += 1;
    }
    out
}

fn join_spans_256(src: const u8[:], spans: const TokenSpan[:]) -> u8[..256] {
    var out: u8[..256] = [];
    var idx: i64 = 0;
    while idx < spans.len {
        let sp = spans[idx];
        let tok = src[sp.start..sp.end];
        if out.len > 0 && !is_punct_token(tok) {
            if out.len < 256 { out.push(' '); }
        }
        let room = 256 - out.len;
        if room > 0 {
            let n = utf8_clip(tok, room);
            if n > 0 { out.append(tok[0..n]); }
        }
        idx += 1;
    }
    out
}

fn append_prose_tokens_512(out: u8[..512]&, src: const u8[:]) {
    let spans = tokenize_prose(src);
    var idx: i64 = 0;
    while idx < spans.len {
        let sp = spans[idx];
        let tok = src[sp.start..sp.end];
        if out.len > 0 && !is_punct_token(tok) {
            if out.len < 512 { out.push(' '); }
        }
        let room = 512 - out.len;
        if room > 0 {
            let n = utf8_clip(tok, room);
            if n > 0 { out.append(tok[0..n]); }
        }
        idx += 1;
    }
}

// Compute a word-level diff between `original` and `suggested`, grouping adjacent edits
// into single `DiffSegment.Change` runs using DP LCS (matching `inline_diff.rs` L53-148).
fn diff_words(original: const u8[:], suggested: const u8[:]) -> DiffSegment[..48] {
    let orig_toks = tokenize_prose(original);
    let sugg_toks = tokenize_prose(suggested);
    let n = orig_toks.len;
    let m = sugg_toks.len;
    let stride = m + 1;
    let total_cells = (n + 1) * stride;

    // Dynamic programming LCS table over word/punctuation tokens
    var dp: u32[>..] = [];
    var init_i: i64 = 0;
    while init_i < total_cells {
        dp.push(0);
        init_i += 1;
    }

    var ri: i64 = n - 1;
    while ri >= 0 {
        let o_sp = orig_toks[ri];
        let o_tok = original[o_sp.start..o_sp.end];
        var rj: i64 = m - 1;
        while rj >= 0 {
            let s_sp = sugg_toks[rj];
            let s_tok = suggested[s_sp.start..s_sp.end];
            if o_tok == s_tok {
                dp[ri * stride + rj] = dp[(ri + 1) * stride + (rj + 1)] + 1;
            } else {
                let down = dp[(ri + 1) * stride + rj];
                let right = dp[ri * stride + (rj + 1)];
                dp[ri * stride + rj] = if down >= right { down } else { right };
            }
            rj -= 1;
        }
        ri -= 1;
    }

    var ops: DiffOp[>..] = [];
    var ti: i64 = 0;
    var tj: i64 = 0;
    while ti < n && tj < m {
        let o_sp = orig_toks[ti];
        let s_sp = sugg_toks[tj];
        if original[o_sp.start..o_sp.end] == suggested[s_sp.start..s_sp.end] {
            ops.push(DiffOp { kind: DiffOpKind.Eq, start: o_sp.start, end: o_sp.end });
            ti += 1;
            tj += 1;
        } else if dp[(ti + 1) * stride + tj] >= dp[ti * stride + (tj + 1)] {
            ops.push(DiffOp { kind: DiffOpKind.Del, start: o_sp.start, end: o_sp.end });
            ti += 1;
        } else {
            ops.push(DiffOp { kind: DiffOpKind.Ins, start: s_sp.start, end: s_sp.end });
            tj += 1;
        }
    }
    while ti < n {
        let o_sp = orig_toks[ti];
        ops.push(DiffOp { kind: DiffOpKind.Del, start: o_sp.start, end: o_sp.end });
        ti += 1;
    }
    while tj < m {
        let s_sp = sugg_toks[tj];
        ops.push(DiffOp { kind: DiffOpKind.Ins, start: s_sp.start, end: s_sp.end });
        tj += 1;
    }

    // Coalesce contiguous Eq runs and contiguous Del/Ins runs
    var segments: DiffSegment[..48] = [];
    var eq_buf: TokenSpan[..256] = [];
    var del_buf: TokenSpan[..256] = [];
    var ins_buf: TokenSpan[..256] = [];

    var oi: i64 = 0;
    while oi < ops.len {
        let op = ops[oi];
        match op.kind {
            Eq => {
                if del_buf.len > 0 || ins_buf.len > 0 {
                    if segments.len < MAX_SEGMENTS {
                        segments.push(DiffSegment.Change {
                            remove: join_spans_128(original, del_buf),
                            insert: join_spans_128(suggested, ins_buf),
                        });
                    }
                    del_buf.resize(0);
                    ins_buf.resize(0);
                }
                if eq_buf.len < MAX_TOKENS {
                    eq_buf.push(TokenSpan { start: op.start, end: op.end });
                }
            },
            Del => {
                if eq_buf.len > 0 {
                    if segments.len < MAX_SEGMENTS {
                        segments.push(DiffSegment.Equal { text: join_spans_256(original, eq_buf) });
                    }
                    eq_buf.resize(0);
                }
                if del_buf.len < MAX_TOKENS {
                    del_buf.push(TokenSpan { start: op.start, end: op.end });
                }
            },
            Ins => {
                if eq_buf.len > 0 {
                    if segments.len < MAX_SEGMENTS {
                        segments.push(DiffSegment.Equal { text: join_spans_256(original, eq_buf) });
                    }
                    eq_buf.resize(0);
                }
                if ins_buf.len < MAX_TOKENS {
                    ins_buf.push(TokenSpan { start: op.start, end: op.end });
                }
            },
        }
        oi += 1;
    }

    if del_buf.len > 0 || ins_buf.len > 0 {
        if segments.len < MAX_SEGMENTS {
            segments.push(DiffSegment.Change {
                remove: join_spans_128(original, del_buf),
                insert: join_spans_128(suggested, ins_buf),
            });
        }
    }
    if eq_buf.len > 0 {
        if segments.len < MAX_SEGMENTS {
            segments.push(DiffSegment.Equal { text: join_spans_256(original, eq_buf) });
        }
    }

    segments
}

fn build_change_slots(segments: const DiffSegment[:]) -> ChangeSlot[..32] {
    var out: ChangeSlot[..32] = [];
    var idx: i64 = 0;
    while idx < segments.len {
        let seg = segments[idx];
        match seg {
            Change chg => {
                if out.len < MAX_CHANGES {
                    out.push(ChangeSlot {
                        remove: chg.remove,
                        insert: chg.insert,
                        decision: DiffDecision.Pending,
                        has_decided_at: false,
                        decided_at_secs: -1.0,
                        accept_clock: kui_ui::phase_clock_new(),
                    });
                }
            },
            Equal _ => {},
        }
        idx += 1;
    }
    out
}

// --- Primary Component State (1:1 with inline_diff.rs L247-267) ---

struct InlineDiff {
    id_buf: u8[..64] = [],
    has_label: bool = true,
    label: u8[..128] = [],
    segments: DiffSegment[..48] = [],
    changes: ChangeSlot[..32] = [],

    // Full multi-level LIFO undo stack (`Vec<Vec<(usize, DiffDecision)>>`)
    history_batches: HistoryBatch[..64] = [],
    history_items: HistoryItem[..256] = [],

    has_active_change: bool = false,
    active_change: i64 = -1,
    has_hovered_change: bool = false,
    hovered_change: i64 = -1,
    popover_hovered: bool = false,
    keyboard_focused: bool = false,
    was_popover_open: bool = false,
    last_popover_idx: i64 = 0,

    has_done_at: bool = false,
    done_at_secs: f64 = -1.0,
    done_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},

    card_origin: kgpui::Point = kgpui::Point { x: 0.0, y: 0.0 },
    has_active_anchor: bool = false,
    active_anchor: kui_ui::Bounds = kui_ui::Bounds {},

    loading: bool = false,
    loading_started_secs: f64 = -1.0,
    empty: bool = false,
    measured_width: f32 = 520.0,
    last_viewport_w: f32 = 0.0,

    has_toast: bool = false,
    toast_msg: u8[..128] = [],
    toast_timer: kui::ProToastTimer = kui::ProToastTimer {},

    event_log: InlineDiffEvent[..16] = [],
}

fn push_event(diff: InlineDiff&, ev: InlineDiffEvent) {
    if diff.event_log.len < MAX_EVENTS {
        diff.event_log.push(ev);
    }
}

fn clear_transient(diff: InlineDiff&) {
    diff.history_batches.resize(0);
    diff.history_items.resize(0);
    diff.has_done_at = false;
    diff.done_at_secs = -1.0;
    diff.done_clock.stop();
    diff.has_active_change = false;
    diff.active_change = -1;
    diff.has_hovered_change = false;
    diff.hovered_change = -1;
    diff.popover_hovered = false;
    diff.keyboard_focused = false;
    diff.was_popover_open = false;
    diff.last_popover_idx = 0;
    diff.has_active_anchor = false;
}

// Create an `InlineDiff` preloaded with the `"Suggested by AI · Make it shorter"` announcement rewrite.
fn new(id: const u8[:] = "inline-diff") -> InlineDiff {
    let orig, sugg = default_diff_pair();
    let segs = diff_words(orig, sugg);
    let chgs = build_change_slots(segs);
    InlineDiff {
        id_buf: buf64(id),
        has_label: true,
        label: buf128(DEFAULT_LABEL),
        segments: segs,
        changes: chgs,
        history_batches: [],
        history_items: [],
        has_active_change: false,
        active_change: -1,
        has_hovered_change: false,
        hovered_change: -1,
        popover_hovered: false,
        keyboard_focused: false,
        was_popover_open: false,
        last_popover_idx: 0,
        has_done_at: false,
        done_at_secs: -1.0,
        done_clock: kui_ui::phase_clock_new(),
        card_origin: kgpui::Point { x: 0.0, y: 0.0 },
        has_active_anchor: false,
        active_anchor: kui_ui::Bounds {},
        loading: false,
        loading_started_secs: -1.0,
        empty: false,
        measured_width: 520.0,
        last_viewport_w: 0.0,
        has_toast: false,
        toast_msg: [],
        toast_timer: kui::ProToastTimer {},
        event_log: [],
    }
}

// --- Fluent Builders (1:1 with inline_diff.rs L300-342) ---

fn with_texts(diff: InlineDiff, original: const u8[:], suggested: const u8[:]) -> InlineDiff {
    var out = diff;
    out.segments = diff_words(original, suggested);
    out.changes = build_change_slots(out.segments);
    clear_transient(out);
    out
}

fn with_segments(diff: InlineDiff, segments: const DiffSegment[:]) -> InlineDiff {
    var out = diff;
    out.segments.resize(0);
    var idx: i64 = 0;
    while idx < segments.len && out.segments.len < MAX_SEGMENTS {
        out.segments.push(segments[idx]);
        idx += 1;
    }
    out.changes = build_change_slots(out.segments);
    clear_transient(out);
    out
}

fn with_label(diff: InlineDiff, label: const u8[:]) -> InlineDiff {
    var out = diff;
    out.has_label = label.len > 0;
    out.label = buf128(label);
    out
}

fn without_label(diff: InlineDiff) -> InlineDiff {
    var out = diff;
    out.has_label = false;
    out.label.resize(0);
    out
}

fn with_loading(diff: InlineDiff, loading: bool) -> InlineDiff {
    var out = diff;
    out.loading = loading;
    out
}

fn with_empty(diff: InlineDiff, empty: bool) -> InlineDiff {
    var out = diff;
    out.empty = empty;
    out
}

// --- Getters & Event Queue (1:1 with inline_diff.rs L344-379) ---

fn id(diff: const InlineDiff&) -> const u8[:] {
    diff.id_buf
}

fn change_count(diff: const InlineDiff&) -> i64 {
    diff.changes.len
}

fn history_len(diff: const InlineDiff&) -> i64 {
    diff.history_batches.len
}

fn pending_count(diff: const InlineDiff&) -> i64 {
    var count: i64 = 0;
    var idx: i64 = 0;
    while idx < diff.changes.len {
        if diff.changes[idx].decision == DiffDecision.Pending {
            count += 1;
        }
        idx += 1;
    }
    count
}

fn current_text(diff: const InlineDiff&) -> u8[..512] {
    var out: u8[..512] = [];
    var c_idx: i64 = 0;
    var si: i64 = 0;
    while si < diff.segments.len {
        let seg = diff.segments[si];
        match seg {
            Equal eq => {
                append_prose_tokens_512(out, eq.text);
            },
            Change _ => {
                if c_idx < diff.changes.len {
                    let slot = diff.changes[c_idx];
                    if slot.decision == DiffDecision.Accepted {
                        append_prose_tokens_512(out, slot.insert);
                    } else {
                        append_prose_tokens_512(out, slot.remove);
                    }
                }
                c_idx += 1;
            },
        }
        si += 1;
    }
    out
}

fn events(diff: const InlineDiff&) -> const InlineDiffEvent[:] {
    diff.event_log
}

fn drain_events(diff: InlineDiff&) -> InlineDiffEvent[..16] {
    var out: InlineDiffEvent[..16] = [];
    var idx: i64 = 0;
    while idx < diff.event_log.len {
        out.push(diff.event_log[idx]);
        idx += 1;
    }
    diff.event_log.resize(0);
    out
}

fn show_toast(diff: InlineDiff&, message: const u8[:]) {
    diff.has_toast = message.len > 0;
    diff.toast_msg = buf128(message);
    diff.toast_timer = kui::ProToastTimer {
        started: kui_ui::now_secs(),
        paused: 0.0,
        hover_start: -1.0,
    };
}

// --- Navigation & State Mutators (1:1 with inline_diff.rs L381-568) ---

fn first_pending(diff: const InlineDiff&) -> i64 {
    var idx: i64 = 0;
    while idx < diff.changes.len {
        if diff.changes[idx].decision == DiffDecision.Pending {
            return idx;
        }
        idx += 1;
    }
    -1
}

fn last_pending(diff: const InlineDiff&) -> i64 {
    var idx: i64 = diff.changes.len - 1;
    while idx >= 0 {
        if diff.changes[idx].decision == DiffDecision.Pending {
            return idx;
        }
        idx -= 1;
    }
    -1
}

fn next_pending_after(diff: const InlineDiff&, from: i64) -> i64 {
    let total = diff.changes.len;
    if total == 0 { return -1; }
    var step: i64 = 1;
    while step <= total {
        let idx = (from + step) % total;
        if diff.changes[idx].decision == DiffDecision.Pending {
            return idx;
        }
        step += 1;
    }
    -1
}

fn prev_pending_before(diff: const InlineDiff&, from: i64) -> i64 {
    let total = diff.changes.len;
    if total == 0 { return -1; }
    var step: i64 = 1;
    while step <= total {
        let idx = (from + total - step) % total;
        if diff.changes[idx].decision == DiffDecision.Pending {
            return idx;
        }
        step += 1;
    }
    -1
}

fn step_highlight(diff: InlineDiff&, forward: bool) {
    if diff.pending_count() == 0 {
        diff.has_active_change = false;
        diff.active_change = -1;
        diff.keyboard_focused = false;
        return;
    }
    let next_idx: i64 = if diff.has_active_change && diff.active_change >= 0 && diff.active_change < diff.changes.len {
        if forward {
            next_pending_after(diff, diff.active_change)
        } else {
            prev_pending_before(diff, diff.active_change)
        }
    } else if forward {
        first_pending(diff)
    } else {
        last_pending(diff)
    };
    if next_idx >= 0 {
        diff.has_active_change = true;
        diff.active_change = next_idx;
        diff.keyboard_focused = true;
    } else {
        diff.has_active_change = false;
        diff.active_change = -1;
        diff.keyboard_focused = false;
    }
}

fn decide_change(diff: InlineDiff&, change_index: i64, decision: DiffDecision, rm: bool = false) {
    if change_index < 0 || change_index >= diff.changes.len { return; }
    if diff.changes[change_index].decision != DiffDecision.Pending || decision == DiffDecision.Pending {
        return;
    }
    let now = kui_ui::now_secs();
    let prev = diff.changes[change_index].decision;
    diff.changes[change_index].decision = decision;
    diff.changes[change_index].has_decided_at = true;
    diff.changes[change_index].decided_at_secs = now;
    if decision == DiffDecision.Accepted {
        diff.changes[change_index].accept_clock.restart(rm);
    }

    if diff.history_batches.len < MAX_HISTORY_BATCHES && diff.history_items.len < MAX_HISTORY_ITEMS {
        let start = diff.history_items.len;
        diff.history_items.push(HistoryItem { change_index: change_index, prev: prev });
        diff.history_batches.push(HistoryBatch { start: start, len: 1 });
    }

    diff.has_hovered_change = false;
    diff.hovered_change = -1;
    diff.popover_hovered = false;
    if diff.keyboard_focused {
        let next_idx = next_pending_after(diff, change_index);
        if next_idx >= 0 {
            diff.has_active_change = true;
            diff.active_change = next_idx;
        } else {
            diff.has_active_change = false;
            diff.active_change = -1;
        }
    } else {
        diff.has_active_change = false;
        diff.active_change = -1;
    }

    let text = diff.current_text();
    push_event(diff, InlineDiffEvent.Decided {
        change_index: change_index,
        decision: decision,
        current_text: text,
    });
    if diff.pending_count() == 0 {
        diff.keyboard_focused = false;
        diff.has_done_at = true;
        diff.done_at_secs = now;
        diff.done_clock.restart(rm);
        push_event(diff, InlineDiffEvent.Done { current_text: text });
    }
}

fn decide_all(diff: InlineDiff&, verdict: DiffDecision, rm: bool = false) {
    if verdict == DiffDecision.Pending { return; }
    let now = kui_ui::now_secs();
    let batch_start = diff.history_items.len;
    var batch_count: i64 = 0;

    var idx: i64 = 0;
    while idx < diff.changes.len {
        if diff.changes[idx].decision == DiffDecision.Pending {
            if diff.history_items.len < MAX_HISTORY_ITEMS {
                diff.history_items.push(HistoryItem { change_index: idx, prev: DiffDecision.Pending });
            }
            diff.changes[idx].decision = verdict;
            diff.changes[idx].has_decided_at = true;
            diff.changes[idx].decided_at_secs = now;
            if verdict == DiffDecision.Accepted {
                diff.changes[idx].accept_clock.restart(rm);
            }
            batch_count += 1;
        }
        idx += 1;
    }

    if batch_count == 0 { return; }
    let stored_len = diff.history_items.len - batch_start;
    if stored_len > 0 && diff.history_batches.len < MAX_HISTORY_BATCHES {
        diff.history_batches.push(HistoryBatch { start: batch_start, len: stored_len });
    }

    diff.has_active_change = false;
    diff.active_change = -1;
    diff.has_hovered_change = false;
    diff.hovered_change = -1;
    diff.popover_hovered = false;
    diff.keyboard_focused = false;
    diff.has_done_at = true;
    diff.done_at_secs = now;
    diff.done_clock.restart(rm);

    let text = diff.current_text();
    push_event(diff, InlineDiffEvent.BulkDecided {
        decision: verdict,
        current_text: text,
    });
    push_event(diff, InlineDiffEvent.Done { current_text: text });
}

fn accept_all(diff: InlineDiff&, rm: bool = false) {
    decide_all(diff, DiffDecision.Accepted, rm);
}

fn reject_all(diff: InlineDiff&, rm: bool = false) {
    decide_all(diff, DiffDecision.Rejected, rm);
}

fn undo(diff: InlineDiff&) {
    if diff.history_batches.len == 0 { return; }
    let last_b = diff.history_batches.len - 1;
    let batch = diff.history_batches[last_b];
    diff.history_batches.resize(last_b);

    var has_first_restored = false;
    var first_restored: i64 = -1;
    var bi: i64 = 0;
    while bi < batch.len {
        let item_idx = batch.start + bi;
        if item_idx >= 0 && item_idx < diff.history_items.len {
            let item = diff.history_items[item_idx];
            if item.change_index >= 0 && item.change_index < diff.changes.len {
                diff.changes[item.change_index].decision = item.prev;
                diff.changes[item.change_index].has_decided_at = false;
                diff.changes[item.change_index].decided_at_secs = -1.0;
                diff.changes[item.change_index].accept_clock.stop();
                if !has_first_restored && item.prev == DiffDecision.Pending {
                    has_first_restored = true;
                    first_restored = item.change_index;
                }
            }
        }
        bi += 1;
    }
    if batch.start >= 0 && batch.start <= diff.history_items.len {
        diff.history_items.resize(batch.start);
    }

    if diff.pending_count() > 0 {
        diff.has_done_at = false;
        diff.done_at_secs = -1.0;
        diff.done_clock.stop();
    }
    if diff.keyboard_focused && has_first_restored {
        diff.has_active_change = true;
        diff.active_change = first_restored;
    }

    let text = diff.current_text();
    push_event(diff, InlineDiffEvent.Undone { current_text: text });
}

fn reset(diff: InlineDiff&) {
    var idx: i64 = 0;
    while idx < diff.changes.len {
        diff.changes[idx].decision = DiffDecision.Pending;
        diff.changes[idx].has_decided_at = false;
        diff.changes[idx].decided_at_secs = -1.0;
        diff.changes[idx].accept_clock.stop();
        idx += 1;
    }
    clear_transient(diff);
    push_event(diff, InlineDiffEvent.Reset);
}

// --- Focus Detection, Click Handling & Keyboard Shortcuts (1:1 with inline_diff.rs L570-620) ---

fn is_diff_focused(diff: const InlineDiff&, ui: const kui_ui::Ui&, base: u64) -> bool {
    let f = ui.focused_eid;
    if f == 0 { return false; }
    if f == base || f == card_frame_eid(base)
        || f == pop_hit_eid(base) || f == pop_acc_eid(base) || f == pop_rej_eid(base)
        || f == inline_undo_eid(base) || f == nav_prev_eid(base) || f == nav_next_eid(base)
        || f == btn_rej_all_eid(base) || f == btn_acc_all_eid(base)
        || f == done_undo_eid(base) || f == done_reset_eid(base)
    {
        return true;
    }
    var idx: i64 = 0;
    while idx < diff.changes.len {
        if f == chg_pill_eid(base, idx) { return true; }
        idx += 1;
    }
    false
}

fn handle_key_events(diff: InlineDiff&, ui: kui_ui::Ui&, base: u64, rm: bool) {
    var idx: i64 = 0;
    while idx < ui.events.len {
        let ev = ui.events[idx];
        if ev.kind == kui_ui::UiEventKind.KeyDown {
            let kn = ui.event_key_name(ev);
            let cmd = ev.meta || ev.ctrl;
            if cmd && key_is_z(kn) {
                diff.undo();
                ui.request_animation_frame();
            } else if !cmd && !ev.alt {
                if key_is_tab(kn) {
                    if diff.pending_count() > 0 {
                        diff.step_highlight(!ev.shift);
                        ui.set_focus(base, true);
                        ui.request_animation_frame();
                    }
                } else if key_is_right(kn) {
                    diff.step_highlight(true);
                    ui.set_focus(base, true);
                    ui.request_animation_frame();
                } else if key_is_left(kn) {
                    diff.step_highlight(false);
                    ui.set_focus(base, true);
                    ui.request_animation_frame();
                } else if key_is_return(kn) || key_is_y(kn) {
                    let target = if diff.has_active_change && diff.active_change >= 0 && diff.active_change < diff.changes.len
                        && diff.changes[diff.active_change].decision == DiffDecision.Pending
                    {
                        diff.active_change
                    } else {
                        first_pending(diff)
                    };
                    if target >= 0 {
                        diff.decide_change(target, DiffDecision.Accepted, rm);
                        ui.request_animation_frame();
                    }
                } else if key_is_backspace(kn) || key_is_n(kn) {
                    let target = if diff.has_active_change && diff.active_change >= 0 && diff.active_change < diff.changes.len
                        && diff.changes[diff.active_change].decision == DiffDecision.Pending
                    {
                        diff.active_change
                    } else {
                        first_pending(diff)
                    };
                    if target >= 0 {
                        diff.decide_change(target, DiffDecision.Rejected, rm);
                        ui.request_animation_frame();
                    }
                } else if key_is_z(kn) {
                    diff.undo();
                    ui.request_animation_frame();
                } else if key_is_escape(kn) {
                    if diff.has_active_change || diff.has_hovered_change || diff.keyboard_focused || diff.popover_hovered {
                        diff.has_active_change = false;
                        diff.active_change = -1;
                        diff.has_hovered_change = false;
                        diff.hovered_change = -1;
                        diff.keyboard_focused = false;
                        diff.popover_hovered = false;
                        ui.request_animation_frame();
                    }
                }
            }
        }
        idx += 1;
    }
}

fn update_interactions(diff: InlineDiff&, ui: kui_ui::Ui&, base: u64, rm: bool) {
    // 1. Live hover detection across arbitrary pending change pills & floating popover
    var hov_pill: i64 = -1;
    var pi: i64 = 0;
    while pi < diff.changes.len {
        if diff.changes[pi].decision == DiffDecision.Pending && ui.is_hovered(chg_pill_eid(base, pi)) {
            hov_pill = pi;
            break;
        }
        pi += 1;
    }

    let pop_hit = pop_hit_eid(base);
    let pop_acc = pop_acc_eid(base);
    let pop_rej = pop_rej_eid(base);
    var is_pop_hov = ui.is_hovered(pop_hit) || ui.is_hovered(pop_acc) || ui.is_hovered(pop_rej);
    if !is_pop_hov && diff.was_popover_open {
        let pb = ui.bounds_of(pop_hit);
        if pb.size.width > 1.0 && pb.size.height > 1.0 && pb.contains(ui.mouse_pos) {
            is_pop_hov = true;
        }
    }

    if hov_pill >= 0 {
        diff.has_hovered_change = true;
        diff.hovered_change = hov_pill;
        diff.has_active_change = true;
        diff.active_change = hov_pill;
        diff.popover_hovered = false;
    } else {
        diff.has_hovered_change = false;
        diff.hovered_change = -1;
        diff.popover_hovered = is_pop_hov;
    }

    // 2. Click handling (popover buttons, direct 1-click pill accept, footer nav/bulk/undo/reset)
    var handled_click = false;

    let chosen_idx = if diff.has_active_change && diff.active_change >= 0 && diff.active_change < diff.changes.len
        && diff.changes[diff.active_change].decision == DiffDecision.Pending
    {
        diff.active_change
    } else {
        first_pending(diff)
    };

    if ui.was_clicked(pop_acc) {
        if chosen_idx >= 0 {
            diff.decide_change(chosen_idx, DiffDecision.Accepted, rm);
            ui.request_animation_frame();
        }
        handled_click = true;
    } else if ui.was_clicked(pop_rej) {
        if chosen_idx >= 0 {
            diff.decide_change(chosen_idx, DiffDecision.Rejected, rm);
            ui.request_animation_frame();
        }
        handled_click = true;
    } else if ui.was_clicked(nav_prev_eid(base)) {
        diff.step_highlight(false);
        ui.set_focus(base, true);
        ui.request_animation_frame();
        handled_click = true;
    } else if ui.was_clicked(nav_next_eid(base)) {
        diff.step_highlight(true);
        ui.set_focus(base, true);
        ui.request_animation_frame();
        handled_click = true;
    } else if ui.was_clicked(btn_rej_all_eid(base)) {
        diff.reject_all(rm);
        ui.request_animation_frame();
        handled_click = true;
    } else if ui.was_clicked(btn_acc_all_eid(base)) {
        diff.accept_all(rm);
        ui.request_animation_frame();
        handled_click = true;
    } else if ui.was_clicked(inline_undo_eid(base)) || ui.was_clicked(done_undo_eid(base)) {
        diff.undo();
        ui.request_animation_frame();
        handled_click = true;
    } else if ui.was_clicked(done_reset_eid(base)) {
        diff.reset();
        ui.request_animation_frame();
        handled_click = true;
    } else {
        // Clicking any pending change pill directly accepts it immediately (1-click, matching Rust L808-810!)
        var ci: i64 = 0;
        while ci < diff.changes.len {
            if diff.changes[ci].decision == DiffDecision.Pending && ui.was_clicked(chg_pill_eid(base, ci)) {
                diff.decide_change(ci, DiffDecision.Accepted, rm);
                ui.request_animation_frame();
                handled_click = true;
                break;
            }
            ci += 1;
        }
    }

    // 3. Focus-scoped keyboard shortcuts (skip when a button/pill already consumed Return activation)
    let key_eligible = is_diff_focused(diff, ui, base)
        || diff.keyboard_focused
        || ((diff.has_hovered_change || diff.popover_hovered) && ui.focused_eid == 0);
    if !handled_click && key_eligible {
        handle_key_events(diff, ui, base, rm);
    }
}

// --- Tactile Controls (1:1 with pro_chrome.rs `pro_tactile`, `pro_btn`, `pro_icon_btn`) ---

struct IdTactileBtn {
    eid: u64 = 0,
    aria: const u8[:] = "",
    height: f32 = 28.0,
    pad_l: f32 = 9.0,
    pad_r: f32 = 9.0,
    radius: f32 = 7.0,
    rest_bg: kgpui::Hsla = kgpui::Hsla { .. },
    hover_bg: kgpui::Hsla = kgpui::Hsla { .. },
    rest_border: kgpui::Hsla = kgpui::Hsla { .. },
    hover_border: kgpui::Hsla = kgpui::Hsla { .. },
}

fn render_tactile_btn(
    ui: kui_ui::Ui&,
    cfg: IdTactileBtn,
    inner: kui_ui::El,
    p: kui::ProPalette,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, kui_ui::eid_child(cfg.eid, "id-hov"), ui.is_hovered(cfg.eid));
    let down = kui::pro_snappy(ui, kui_ui::eid_child(cfg.eid, "id-prs"), ui.control_pressed(cfg.eid));
    let face_bg = kui::pro_mix_color(cfg.rest_bg, cfg.hover_bg, hov);
    let face_bdr = kui::pro_mix_color(cfg.rest_border, cfg.hover_border, hov);

    let b = ui.bounds_of(cfg.eid);
    let bw = if b.size.width > 1.0 { b.size.width } else { 72.0 };
    let bh = if b.size.height > 1.0 { b.size.height } else { cfg.height };
    let ix = clamp(bw * 0.022 * down, 0.0, 2.0);
    let iy = clamp(bh * 0.042 * down, 0.0, 1.4);

    var face = kui_ui::div(ui)
        .absolute()
        .left(ix)
        .right(ix)
        .top(iy)
        .bottom(iy)
        .rounded(cfg.radius);
    if face_bg.a > 0.001 {
        face = face.bg(face_bg);
    }
    if face_bdr.a > 0.001 {
        face = face.border_1().border_color(face_bdr);
    }

    kui_ui::div(ui)
        .id_u64(cfg.eid)
        .role(kgpui::Role.Button)
        .aria_label(cfg.aria)
        .tab_index(0)
        .relative()
        .h(cfg.height)
        .pl(cfg.pad_l)
        .pr(cfg.pad_r)
        .rounded(cfg.radius)
        .flex_none()
        .flex_row()
        .items_center()
        .justify_center()
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(face)
        .child(
            kui_ui::div(ui)
                .relative()
                .top(0.5 * down)
                .flex_row()
                .items_center()
                .justify_center()
                .child(inner),
        )
}

fn render_small_pro_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    label: const u8[:],
    has_icon: bool,
    icon: kui::ProIcon,
    style_kind: kui::ProBtnStyle,
    p: kui::ProPalette,
) -> kui_ui::El {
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
    let fg = match style_kind {
        Primary => p.on_primary,
        Danger => p.red_ink,
        Ghost => p.text,
        _ => p.ink,
    };
    let bdr = match style_kind {
        Primary => kgpui::transparent_black(),
        Ghost => kgpui::transparent_black(),
        Danger => p.red.opacity(0.28),
        _ => p.line_strong,
    };

    var content = kui_ui::div(ui).flex_row().items_center().justify_center().gap(5.0);
    if has_icon {
        content = content.child(kui::pro_icon(ui, icon, 12.5, fg));
    }
    content = content.child(
        kui_ui::text_el(ui, label)
            .text_size(12.5)
            .font_medium()
            .text_color(fg)
            .whitespace_nowrap(),
    );

    render_tactile_btn(
        ui,
        IdTactileBtn {
            eid: eid,
            aria: label,
            height: 28.0,
            pad_l: 9.0,
            pad_r: 9.0,
            radius: 7.0,
            rest_bg: rest_bg,
            hover_bg: hover_bg,
            rest_border: bdr,
            hover_border: bdr,
        },
        content,
        p,
    )
}

fn render_tactile_icon_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    aria: const u8[:],
    icon: kui::ProIcon,
    side: f32,
    p: kui::ProPalette,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, kui_ui::eid_child(eid, "ib-hov"), ui.is_hovered(eid));
    let down = kui::pro_snappy(ui, kui_ui::eid_child(eid, "ib-prs"), ui.control_pressed(eid));
    let face_bg = kui::pro_mix_color(kgpui::transparent_black(), p.hover, hov);
    let icon_fg = kui::pro_mix_color(p.muted, p.ink, hov);
    let inset = clamp(side * 0.04 * down, 0.0, 1.4);

    var face = kui_ui::div(ui)
        .absolute()
        .left(inset)
        .right(inset)
        .top(inset)
        .bottom(inset)
        .rounded(7.0);
    if face_bg.a > 0.001 {
        face = face.bg(face_bg);
    }

    kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(aria)
        .tab_index(0)
        .relative()
        .size(side)
        .rounded(7.0)
        .flex_none()
        .flex_row()
        .items_center()
        .justify_center()
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(face)
        .child(
            kui_ui::div(ui)
                .relative()
                .top(0.4 * down)
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui::pro_icon(ui, icon, max(13.0, side * 0.52), icon_fg)),
        )
}

// --- Loop-Bearing Extracted UI Builders (libtcc -O2 Safe Dynamic Slices) ---

fn append_prose_words(flow_in: kui_ui::El, ui: kui_ui::Ui&, txt: const u8[:], col: kgpui::Hsla) -> kui_ui::El {
    var out = flow_in;
    var pos: i64 = 0;
    while pos < txt.len {
        while pos < txt.len && is_ascii_ws(txt[pos]) {
            pos += 1;
        }
        if pos >= txt.len { break; }
        let start = pos;
        while pos < txt.len && !is_ascii_ws(txt[pos]) {
            pos += 1;
        }
        out = out.child(
            kui_ui::text_el(ui, txt[start..pos])
                .text_size(13.0)
                .line_height(22.0)
                .text_color(col)
                .whitespace_nowrap(),
        );
    }
    out
}

fn advance_change_clocks(diff: InlineDiff&, ui: kui_ui::Ui&, rm: bool) -> bool[..32] {
    var drawn: bool[..32] = [];
    var idx: i64 = 0;
    while idx < diff.changes.len {
        if diff.changes[idx].decision == DiffDecision.Accepted {
            let age, moving = diff.changes[idx].accept_clock.time(0.28, rm);
            if moving { ui.request_animation_frame(); }
            drawn.push(rm || age > 0.012);
        } else {
            drawn.push(false);
        }
        idx += 1;
    }
    drawn
}

fn build_prose_flow(
    ui: kui_ui::Ui&,
    base: u64,
    segments: const DiffSegment[:],
    changes: const ChangeSlot[:],
    acc_drawn_flags: const bool[:],
    has_active_change: bool,
    active_change: i64,
    popover_open: bool,
    keyboard_focused: bool,
    now: f64,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    var flow = kui_ui::div(ui)
        .w_full()
        .min_w_0()
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap_x(3.8)
        .gap_y(3.0);

    let total_changes = changes.len;
    let strike_col = p.red.opacity(if p.dark { 0.76 } else { 0.62 });
    let del_txt_col = if p.dark { p.red_ink.opacity(0.85) } else { p.red_ink };

    var c_idx: i64 = 0;
    var si: i64 = 0;
    while si < segments.len {
        let seg = segments[si];
        match seg {
            Equal eq => {
                flow = append_prose_words(flow, ui, eq.text, p.ink);
            },
            Change _ => {
                let cur_i = c_idx;
                c_idx += 1;
                if cur_i < changes.len {
                    let slot = changes[cur_i];
                    let is_active = slot.decision == DiffDecision.Pending
                        && has_active_change
                        && active_change == cur_i
                        && popover_open;

                    var settle_t: f32 = 0.0;
                    if slot.has_decided_at {
                        if rm {
                            settle_t = 1.0;
                        } else {
                            let el_s = max(0.0, (now - slot.decided_at_secs) as f32);
                            settle_t = kui::pro_ease(kui_ui::clamp01(el_s / 0.38));
                        }
                    }

                    let del_bg = p.red.opacity(if is_active {
                        if p.dark { 0.25 } else { 0.16 }
                    } else if p.dark {
                        0.16
                    } else {
                        0.10
                    });
                    let add_bg = p.green.opacity(if is_active {
                        if p.dark { 0.25 } else { 0.18 }
                    } else if p.dark {
                        0.16
                    } else {
                        0.11
                    });

                    match slot.decision {
                        Pending => {
                            var aria_buf: u8[..48] = [];
                            aria_buf.append(str("Suggestion ", cur_i + 1, " of ", total_changes));
                            var chg_group = kui_ui::div(ui)
                                .id_u64(chg_pill_eid(base, cur_i))
                                .role(kgpui::Role.Button)
                                .aria_label(aria_buf)
                                .tab_index(0)
                                .relative()
                                .rounded(4.0)
                                .when(is_active && keyboard_focused) {
                                    it.border_1().border_color(p.focus.opacity(0.65))
                                }
                                .flex_row()
                                .flex_wrap()
                                .items_center()
                                .gap(3.0)
                                .cursor_pointer();

                            if slot.remove.len > 0 {
                                // Red deletion pill with explicit 1px horizontal strikethrough bar (inline_diff.rs L813-836)
                                chg_group = chg_group.child(
                                    kui_ui::div(ui)
                                        .relative()
                                        .px_pad(4.0)
                                        .py_pad(1.0)
                                        .rounded(4.0)
                                        .bg(del_bg)
                                        .flex_row()
                                        .items_center()
                                        .child(
                                            kui_ui::text_el(ui, slot.remove)
                                                .text_size(13.0)
                                                .line_height(22.0)
                                                .text_color(del_txt_col),
                                        )
                                        .child(
                                            kui_ui::div(ui)
                                                .absolute()
                                                .left(3.0)
                                                .right(3.0)
                                                .top(11.0)
                                                .h(1.0)
                                                .bg(strike_col),
                                        ),
                                );
                            }
                            if slot.insert.len > 0 {
                                chg_group = chg_group.child(
                                    kui_ui::div(ui)
                                        .px_pad(4.0)
                                        .py_pad(1.0)
                                        .rounded(4.0)
                                        .bg(add_bg)
                                        .flex_row()
                                        .items_center()
                                        .child(
                                            kui_ui::text_el(ui, slot.insert)
                                                .text_size(13.0)
                                                .line_height(22.0)
                                                .font_medium()
                                                .text_color(p.green_ink),
                                        ),
                                );
                            }
                            flow = flow.child(chg_group);
                        },
                        Accepted => {
                            let acc_drawn = if cur_i < acc_drawn_flags.len { acc_drawn_flags[cur_i] } else { true };
                            let rem_alpha = kui_ui::clamp01(1.0 - settle_t);
                            if rem_alpha > 0.04 && slot.remove.len > 0 {
                                let rem_sz = max(1.0, 13.0 * rem_alpha);
                                let rem_lh = max(2.0, 22.0 * rem_alpha);
                                flow = flow.child(
                                    kui_ui::div(ui)
                                        .relative()
                                        .px_pad(3.0 * rem_alpha)
                                        .rounded(4.0)
                                        .bg(del_bg.opacity(rem_alpha))
                                        .opacity(rem_alpha)
                                        .flex_row()
                                        .items_center()
                                        .child(
                                            kui_ui::text_el(ui, slot.remove)
                                                .text_size(rem_sz)
                                                .line_height(rem_lh)
                                                .text_color(p.muted),
                                        )
                                        .child(
                                            kui_ui::div(ui)
                                                .absolute()
                                                .left(2.0)
                                                .right(2.0)
                                                .top(max(1.0, 11.0 * rem_alpha))
                                                .h(1.0)
                                                .bg(strike_col.opacity(rem_alpha)),
                                        ),
                                );
                            }
                            let fade_tint = kui_ui::clamp01(1.0 - settle_t);
                            if fade_tint > 0.02 {
                                var badge = kui_ui::div(ui)
                                    .px_pad(max(2.0, 4.0 * fade_tint))
                                    .py_pad(1.0)
                                    .rounded(4.0)
                                    .bg(add_bg.opacity(fade_tint))
                                    .flex_row()
                                    .items_center()
                                    .gap(3.0)
                                    .child(kui::pro_check_draw(
                                        ui,
                                        acc_chk_eid(base, cur_i),
                                        acc_drawn,
                                        12.0,
                                        false,
                                        p.green_ink,
                                    ));
                                if slot.insert.len > 0 {
                                    badge = badge.child(
                                        kui_ui::text_el(ui, slot.insert)
                                            .text_size(13.0)
                                            .line_height(22.0)
                                            .text_color(p.ink),
                                    );
                                }
                                flow = flow.child(badge);
                            } else if slot.insert.len > 0 {
                                // Settled cleanly into plain prose words (no green badge / no check!)
                                flow = append_prose_words(flow, ui, slot.insert, p.ink);
                            }
                        },
                        Rejected => {
                            if slot.remove.len > 0 {
                                let fade_tint = kui_ui::clamp01(1.0 - settle_t);
                                if fade_tint > 0.02 {
                                    flow = flow.child(
                                        kui_ui::div(ui)
                                            .px_pad(4.0 * fade_tint)
                                            .rounded(4.0)
                                            .bg(del_bg.opacity(fade_tint))
                                            .flex_row()
                                            .items_center()
                                            .child(
                                                kui_ui::text_el(ui, slot.remove)
                                                    .text_size(13.0)
                                                    .line_height(22.0)
                                                    .text_color(p.ink),
                                            ),
                                    );
                                } else {
                                    flow = append_prose_words(flow, ui, slot.remove, p.ink);
                                }
                            }
                            let ins_alpha = kui_ui::clamp01(1.0 - settle_t);
                            if ins_alpha > 0.04 && slot.insert.len > 0 {
                                let ins_sz = max(1.0, 13.0 * ins_alpha);
                                let ins_lh = max(2.0, 22.0 * ins_alpha);
                                flow = flow.child(
                                    kui_ui::div(ui)
                                        .px_pad(3.0 * ins_alpha)
                                        .rounded(4.0)
                                        .bg(add_bg.opacity(ins_alpha))
                                        .opacity(ins_alpha)
                                        .flex_row()
                                        .items_center()
                                        .child(
                                            kui_ui::text_el(ui, slot.insert)
                                                .text_size(ins_sz)
                                                .line_height(ins_lh)
                                                .text_color(p.ink),
                                        ),
                                );
                            }
                        },
                    }
                }
            },
        }
        si += 1;
    }

    flow
}

// --- Floating Gliding Popover (1:1 with inline_diff.rs L934-1095) ---

fn build_popover(
    diff: InlineDiff&,
    ui: kui_ui::Ui&,
    base: u64,
    active_idx: i64,
    show_popover: bool,
    width: f32,
    p: kui::ProPalette,
) -> kui_ui::El, bool {
    let pop_amt = kui::pro_phase(ui, pop_pres_eid(base), show_popover, 0.20, 0.15);

    let card_b = ui.bounds_of(card_frame_eid(base));
    if card_b.size.width > 1.0 {
        diff.card_origin = card_b.origin;
    }

    let anchor_idx = if active_idx >= 0 { active_idx } else { diff.last_popover_idx };
    if active_idx >= 0 {
        diff.last_popover_idx = active_idx;
    }

    var target_x: f32 = 16.0;
    var target_y: f32 = 44.0;
    let anchor_b = if anchor_idx >= 0 && anchor_idx < diff.changes.len {
        ui.bounds_of(chg_pill_eid(base, anchor_idx))
    } else {
        kui_ui::Bounds {}
    };

    if anchor_idx >= 0 && anchor_b.size.width > 1.0 && card_b.size.width > 1.0 {
        diff.has_active_anchor = true;
        diff.active_anchor = anchor_b;
        let rel_x = anchor_b.origin.x - card_b.origin.x;
        let rel_y = anchor_b.origin.y - card_b.origin.y;
        let hunk_w = anchor_b.size.width;
        let hunk_h = anchor_b.size.height;
        let rx = rel_x + hunk_w * 0.5 - 92.0;
        let max_x = max(10.0, min(width, 500.0) - 196.0);
        // Keep top header `"Suggested by AI · Make it shorter"` unobstructed (`y >= 34`)
        let above_y = rel_y - 38.0;
        let ry = if above_y >= 34.0 {
            above_y
        } else {
            rel_y + hunk_h + 6.0
        };
        target_x = clamp(rx, 10.0, max_x);
        target_y = ry;
    } else {
        diff.has_active_anchor = false;
        if show_popover {
            ui.request_animation_frame();
        }
    }

    // Snap directly to anchor on fresh open from closed; glide smoothly (`0.20s`) when moving between hunks!
    let snap_pos = show_popover && !diff.was_popover_open && diff.has_active_anchor;
    let pop_x = kui::pro_spring_f32(ui, pop_x_eid(base), target_x, 0.20, snap_pos);
    let pop_y = kui::pro_spring_f32(ui, pop_y_eid(base), target_y, 0.20, snap_pos);
    diff.was_popover_open = show_popover;

    if !show_popover && pop_amt <= 0.002 {
        return kui_ui::div(ui), false;
    }

    let acc_lbl = kui::tr(ui, "Accept", "接受");
    let rej_lbl = kui::tr(ui, "Reject", "拒绝");

    // Dark-mode Accept [Y] badge uses dark 0.16 over white primary button for crisp contrast (inline_diff.rs L990-994)
    let accept_kbd_bg = if p.dark {
        kgpui::hsla(0.0, 0.0, 0.0, 0.16)
    } else {
        kgpui::hsla(0.0, 0.0, 1.0, 0.20)
    };

    let accept_inner = kui_ui::div(ui)
        .flex_row()
        .items_center()
        .gap(5.0)
        .child(kui::pro_icon(ui, kui::ProIcon.Check, 12.5, p.on_primary))
        .child(
            kui_ui::text_el(ui, acc_lbl)
                .text_size(12.0)
                .font_medium()
                .text_color(p.on_primary)
                .whitespace_nowrap(),
        )
        .child(
            kui_ui::div(ui)
                .min_w(15.0)
                .h(15.0)
                .px_pad(3.5)
                .rounded(4.0)
                .bg(accept_kbd_bg)
                .flex_none()
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui_ui::text_el(ui, "Y").text_size(9.5).text_color(p.on_primary)),
        );

    let accept_btn = render_tactile_btn(
        ui,
        IdTactileBtn {
            eid: pop_acc_eid(base),
            aria: acc_lbl,
            height: 26.0,
            pad_l: 8.0,
            pad_r: 6.0,
            radius: 6.0,
            rest_bg: p.primary,
            hover_bg: p.primary.opacity(0.90),
            rest_border: kgpui::transparent_black(),
            hover_border: kgpui::transparent_black(),
        },
        accept_inner,
        p,
    );

    let reject_rest = if p.dark { kui_ui::rgb(0x28282c) } else { p.card };
    let reject_inner = kui_ui::div(ui)
        .flex_row()
        .items_center()
        .gap(5.0)
        .child(kui::pro_icon(ui, kui::ProIcon.Close, 12.5, p.muted))
        .child(
            kui_ui::text_el(ui, rej_lbl)
                .text_size(12.0)
                .font_medium()
                .text_color(p.strong)
                .whitespace_nowrap(),
        )
        .child(
            kui_ui::div(ui)
                .min_w(15.0)
                .h(15.0)
                .px_pad(3.5)
                .rounded(4.0)
                .bg(p.chip)
                .flex_none()
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui_ui::text_el(ui, "N").text_size(9.5).text_color(p.muted)),
        );

    let reject_btn = render_tactile_btn(
        ui,
        IdTactileBtn {
            eid: pop_rej_eid(base),
            aria: rej_lbl,
            height: 26.0,
            pad_l: 8.0,
            pad_r: 6.0,
            radius: 6.0,
            rest_bg: reject_rest,
            hover_bg: p.chip_hover,
            rest_border: p.line_strong,
            hover_border: p.line_strong,
        },
        reject_inner,
        p,
    );

    let pop_bg = if p.dark { kui_ui::rgb(0x222226) } else { p.card };
    let dy = 5.0 * (1.0 - pop_amt);
    let vis_op = if show_popover && pop_amt < 0.02 { 0.02 } else { pop_amt };

    let pop_pill = kui_ui::div(ui)
        .p(3.5)
        .rounded(9.0)
        .bg(pop_bg)
        .border_1()
        .border_color(p.line_strong)
        .shadow(inline_diff_card_shadow(p.dark))
        .flex_row()
        .items_center()
        .gap(4.0)
        .child(accept_btn)
        .child(reject_btn);

    let layer = kui_ui::div(ui)
        .id_u64(pop_hit_eid(base))
        .absolute()
        .overlay()
        .left(pop_x)
        .top(pop_y)
        .py_pad(4.0)
        .child(
            kui_ui::div(ui)
                .relative()
                .top(dy)
                .opacity(vis_op)
                .child(pop_pill),
        );

    return layer, true;
}

// --- Footer Builders (Pending Toolbar & Done Bar with `pro_view_transition`) ---

fn build_pending_footer(
    ui: kui_ui::Ui&,
    base: u64,
    pending_cnt: i64,
    has_undo: bool,
    compact: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let shown_val, roll_dy = kui::pro_rolling_value(ui, pend_n_eid(base), pending_cnt);
    let display_cnt = round(shown_val) as i64;
    var cnt_buf: u8[..16] = [];
    cnt_buf.append(str(display_cnt));

    let word_lbl: const u8[:] = if pending_cnt == 1 {
        kui::tr(ui, "suggestion", "处修改建议")
    } else {
        kui::tr(ui, "suggestions", "处修改建议")
    };

    var foot_left = kui_ui::div(ui)
        .flex_row()
        .items_center()
        .gap(8.0)
        .child(
            kui_ui::div(ui)
                .min_w(20.0)
                .h(20.0)
                .px_pad(6.0)
                .rounded(5.0)
                .bg(p.chip)
                .flex_none()
                .flex_row()
                .items_center()
                .justify_center()
                .overflow_hidden()
                .child(
                    kui_ui::text_el(ui, cnt_buf)
                        .relative()
                        .top(roll_dy)
                        .text_size(12.0)
                        .font_medium()
                        .font_mono()
                        .text_color(p.ink),
                ),
        );

    if !compact {
        foot_left = foot_left.child(
            kui_ui::text_el(ui, word_lbl)
                .text_size(12.5)
                .text_color(p.muted)
                .whitespace_nowrap(),
        );
    }

    if has_undo {
        foot_left = foot_left.child(render_tactile_icon_btn(
            ui,
            inline_undo_eid(base),
            kui::tr(ui, "Undo last decision (⌘Z)", "撤销上一步 (⌘Z)"),
            kui::ProIcon.Undo,
            26.0,
            p,
        ));
    }

    var foot_right = kui_ui::div(ui).flex_row().items_center().gap(6.0);
    if !compact {
        foot_right = foot_right.child(
            kui_ui::div(ui)
                .flex_none()
                .flex_row()
                .items_center()
                .gap(2.0)
                .child(render_tactile_icon_btn(
                    ui,
                    nav_prev_eid(base),
                    kui::tr(ui, "Previous suggestion", "上一处修改"),
                    kui::ProIcon.ChevronLeft,
                    26.0,
                    p,
                ))
                .child(render_tactile_icon_btn(
                    ui,
                    nav_next_eid(base),
                    kui::tr(ui, "Next suggestion", "下一处修改"),
                    kui::ProIcon.ChevronRight,
                    26.0,
                    p,
                )),
        );
    }

    foot_right = foot_right
        .child(render_small_pro_btn(
            ui,
            btn_rej_all_eid(base),
            kui::tr(ui, "Reject all", "全部拒绝"),
            false,
            kui::ProIcon.Close,
            kui::ProBtnStyle.Secondary,
            p,
        ))
        .child(render_small_pro_btn(
            ui,
            btn_acc_all_eid(base),
            kui::tr(ui, "Accept all", "全部接受"),
            false,
            kui::ProIcon.Check,
            kui::ProBtnStyle.Primary,
            p,
        ));

    kui::pro_view_transition(
        ui,
        foot_tx_eid(base),
        1,
        kui_ui::div(ui)
            .w_full()
            .flex_row()
            .flex_wrap()
            .items_center()
            .justify_between()
            .gap(8.0)
            .child(foot_left)
            .child(foot_right),
    )
}

fn build_done_footer(
    diff: InlineDiff&,
    ui: kui_ui::Ui&,
    base: u64,
    has_undo: bool,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let done_age, done_moving = diff.done_clock.time(0.28, rm);
    if done_moving {
        ui.request_animation_frame();
    }
    let done_checked = rm || done_age > 0.012;
    let animated_check = kui::pro_check_draw(
        ui,
        done_chk_eid(base),
        done_checked,
        16.0,
        false,
        p.green_ink,
    );

    var done_right = kui_ui::div(ui).flex_none().flex_row().items_center().gap(6.0);
    if has_undo {
        done_right = done_right.child(render_small_pro_btn(
            ui,
            done_undo_eid(base),
            kui::tr(ui, "Undo", "撤销"),
            true,
            kui::ProIcon.Undo,
            kui::ProBtnStyle.Secondary,
            p,
        ));
    }
    done_right = done_right.child(render_small_pro_btn(
        ui,
        done_reset_eid(base),
        kui::tr(ui, "Reset", "重置"),
        false,
        kui::ProIcon.Undo,
        kui::ProBtnStyle.Ghost,
        p,
    ));

    kui::pro_view_transition(
        ui,
        foot_tx_eid(base),
        2,
        kui_ui::div(ui)
            .w_full()
            .flex_row()
            .flex_wrap()
            .items_center()
            .justify_between()
            .gap(8.0)
            .child(
                kui_ui::div(ui)
                    .flex_row()
                    .items_center()
                    .gap(7.0)
                    .child(animated_check)
                    .child(
                        kui_ui::text_el(ui, kui::tr(ui, "All changes reviewed", "全部修改已审阅完成"))
                            .text_size(13.0)
                            .font_medium()
                            .text_color(p.ink)
                            .whitespace_nowrap(),
                    ),
            )
            .child(done_right),
    )
}

// --- Loading Skeleton & Empty States (1:1 with inline_diff.rs L637-687) ---

fn render_loading_state(
    diff: InlineDiff&,
    ui: kui_ui::Ui&,
    base: u64,
    width: f32,
    card_bg: kgpui::Hsla,
    card_border: kgpui::Hsla,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let now = kui_ui::now_secs();
    if diff.loading_started_secs < 0.0 || now < diff.loading_started_secs {
        diff.loading_started_secs = now;
    }
    let shift: f32 = if rm {
        0.0
    } else {
        ui.request_animation_frame();
        frac_f32(((now - diff.loading_started_secs) as f32) * 0.5)
    };
    let bar_max = max(80.0, min(width, 500.0) - 34.0);

    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .min_w_0()
        .flex_row()
        .justify_center()
        .child(
            kui_ui::div(ui)
                .id_u64(loading_eid(base))
                .w_full()
                .max_w(500.0)
                .rounded(12.0)
                .bg(card_bg)
                .border_1()
                .border_color(card_border)
                .shadow(inline_diff_card_shadow(p.dark))
                .p(16.0)
                .flex_col()
                .gap(10.0)
                .child(kui::pro_skeleton_bar_shimmer(ui, min(190.0, bar_max), 14.0, 4.0, 0.1 + shift))
                .child(kui::pro_skeleton_bar_shimmer(ui, min(450.0, bar_max), 68.0, 6.0, 0.35 + shift))
                .child(kui::pro_skeleton_bar_shimmer(ui, min(460.0, bar_max), 32.0, 6.0, 0.65 + shift)),
        )
}

fn render_empty_state(
    ui: kui_ui::Ui&,
    base: u64,
    card_bg: kgpui::Hsla,
    card_border: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .min_w_0()
        .flex_row()
        .justify_center()
        .child(
            kui_ui::div(ui)
                .id_u64(empty_eid(base))
                .w_full()
                .max_w(500.0)
                .rounded(12.0)
                .bg(card_bg)
                .border_1()
                .border_color(card_border)
                .shadow(inline_diff_card_shadow(p.dark))
                .p(28.0)
                .flex_col()
                .items_center()
                .justify_center()
                .gap(10.0)
                .child(
                    kui_ui::div(ui)
                        .size(40.0)
                        .rounded(kui::surface_radius())
                        .bg(p.subtle)
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .child(kui::pro_icon(ui, kui::ProIcon.Sparkles, 20.0, p.muted)),
                )
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "No prose edits to review", "暂无待审阅的文本润色"))
                        .text_size(14.0)
                        .font_medium()
                        .text_color(p.ink)
                        .text_center(),
                )
                .child(
                    kui_ui::text_el(
                        ui,
                        kui::tr(
                            ui,
                            "Pass original and suggested text to inspect word-level deletions and insertions.",
                            "传入原文与建议修改稿即可逐处审阅增删词句。",
                        ),
                    )
                    .text_size(13.0)
                    .text_color(p.muted)
                    .text_center(),
                ),
        )
}

// --- Main Render Entry Points (1:1 with inline_diff.rs L623-1381) ---

fn render(diff: InlineDiff&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = ui.reduced_motion || kui::disabled_motion();
    let base = diff_base_eid(diff.id_buf);

    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1f) } else { p.card };
    let card_border = if p.dark {
        kgpui::hsla(0.0, 0.0, 1.0, 0.10)
    } else {
        kgpui::hsla(0.0, 0.0, 0.0, 0.075)
    };

    // Measure root width dynamically (matching Rust L627-629, L1362-1377)
    let had_vp = diff.last_viewport_w > 10.0;
    let vp_changed = ui.viewport_w > 10.0 && abs(ui.viewport_w - diff.last_viewport_w) > 1.0;
    let measured = ui.bounds_of(base).size.width;
    let width: f32 = if !vp_changed && measured > 10.0 {
        if abs(diff.measured_width - measured) > 1.0 {
            diff.measured_width = measured;
            if !rm { ui.request_animation_frame(); }
        }
        measured
    } else if ui.viewport_w > 10.0 {
        diff.last_viewport_w = ui.viewport_w;
        diff.measured_width = ui.viewport_w;
        if had_vp && vp_changed && !rm { ui.request_animation_frame(); }
        ui.viewport_w
    } else {
        diff.measured_width
    };
    let compact = width < 400.0;

    if diff.loading {
        return render_loading_state(diff, ui, base, width, card_bg, card_border, rm, p);
    }

    if diff.empty || diff.segments.len == 0 {
        return render_empty_state(ui, base, card_bg, card_border, p);
    }

    // 1. Update hover, clicks, and focus-scoped keyboard shortcuts
    update_interactions(diff, ui, base, rm);

    // 2. Schedule animation frames while collapsing/settling or drawing completion check
    let now = kui_ui::now_secs();
    var any_collapsing = false;
    var ci: i64 = 0;
    while ci < diff.changes.len {
        if diff.changes[ci].has_decided_at && (now - diff.changes[ci].decided_at_secs) < 0.42 {
            any_collapsing = true;
            break;
        }
        ci += 1;
    }
    let check_animating = diff.has_done_at && (now - diff.done_at_secs) < 0.55;
    if !rm && (any_collapsing || check_animating) {
        ui.request_animation_frame();
    }

    // Advance per-change accept check clocks before pure flow building
    let acc_drawn_flags = advance_change_clocks(diff, ui, rm);

    // 3. Determine active pending hunk & popover visibility
    let pending_cnt = diff.pending_count();
    let popover_open = diff.has_hovered_change || diff.popover_hovered || diff.keyboard_focused;
    let active_idx: i64 = if diff.has_active_change && diff.active_change >= 0 && diff.active_change < diff.changes.len
        && diff.changes[diff.active_change].decision == DiffDecision.Pending
    {
        diff.active_change
    } else {
        -1
    };
    let show_popover = active_idx >= 0 && popover_open;

    // 4. Build flowing prose paragraph with struck red deletions & green insertions
    let flow = build_prose_flow(
        ui,
        base,
        diff.segments,
        diff.changes,
        acc_drawn_flags,
        diff.has_active_change,
        diff.active_change,
        popover_open,
        diff.keyboard_focused,
        now,
        rm,
        p,
    );

    // 5. Build floating gliding popover (`.overlay()`, zero layout shift)
    let popover_el, has_popover = build_popover(diff, ui, base, active_idx, show_popover, width, p);

    // 6. Build footer bar crossfading cleanly between Pending toolbar & "All changes reviewed"
    let has_undo = diff.history_batches.len > 0;
    let footer_content = if pending_cnt > 0 {
        build_pending_footer(ui, base, pending_cnt, has_undo, compact, p)
    } else {
        build_done_footer(diff, ui, base, has_undo, rm, p)
    };

    // 7. Assemble body with optional AI provenance caption
    var body_col = kui_ui::div(ui)
        .w_full()
        .min_w_0()
        .p(16.0)
        .flex_col()
        .gap(10.0);

    if diff.has_label && diff.label.len > 0 {
        let lbl_txt: const u8[:] = if diff.label == DEFAULT_LABEL {
            kui::tr(ui, DEFAULT_LABEL, "AI 改写建议 · 更精简")
        } else {
            diff.label
        };
        body_col = body_col.child(
            kui_ui::div(ui)
                .w_full()
                .min_w_0()
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(kui_ui::svg_el(ui, TWIN_SPARK_SVG, 14.0, 16.0, p.blue))
                .child(
                    kui_ui::text_el(ui, lbl_txt)
                        .flex_1()
                        .min_w_0()
                        .text_size(12.0)
                        .text_color(p.muted)
                        .truncate(),
                ),
        );
    }
    body_col = body_col.child(flow);

    // 8. Card shell (`max_w 500`, `rounded 12`, `pro_card_shadow`) + floating popover child
    let card_surface = kui_ui::div(ui)
        .w_full()
        .min_w_0()
        .rounded(12.0)
        .bg(card_bg)
        .border_1()
        .border_color(card_border)
        .shadow(inline_diff_card_shadow(p.dark))
        .flex_col()
        .child(body_col)
        .child(
            kui_ui::div(ui)
                .w_full()
                .min_w_0()
                .min_h(44.0)
                .pl(16.0)
                .pr(10.0)
                .py_pad(8.0)
                .border_t_1()
                .border_color(card_border)
                .flex_row()
                .items_center()
                .child(footer_content),
        );

    var card_wrap = kui_ui::div(ui)
        .id_u64(card_frame_eid(base))
        .relative()
        .w_full()
        .max_w(500.0)
        .min_w_0()
        .flex_col()
        .child(card_surface);

    if has_popover {
        card_wrap = card_wrap.child(popover_el);
    }

    // 9. Root ARIA region container + optional timed toast
    var root_el = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Region)
        .aria_label(kui::tr(ui, "Inline AI prose diff", "行内 AI 文本对比审阅"))
        .tab_index(0)
        .relative()
        .w_full()
        .min_w_0()
        .flex_row()
        .justify_center()
        .child(card_wrap);

    if diff.has_toast && diff.toast_msg.len > 0 {
        root_el = root_el.child(kui::pro_timed_toast(ui, toast_eid(base), diff.toast_timer, diff.toast_msg));
    }

    root_el
}

// Alternate argument-order compatibility overload.
fn render(ui: kui_ui::Ui&, diff: InlineDiff&) -> kui_ui::El {
    render(diff, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: InlineDiff[16] = [InlineDiff {}; 16];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("inline-diff"); }
    buf48(str("inline-diff-", slot))
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let diff .= previews[slot];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        diff = new(sid);
    }
    diff.render(ui)
}

// Legacy helper retained for source compatibility.
fn render_inline_diff(ui: kui_ui::Ui&, id_name: const u8[:]) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let diff .= previews[slot];
    if kui_ui::begin_demo(ui, id_name) {
        diff = new(id_name);
    }
    diff.render(ui)
}
