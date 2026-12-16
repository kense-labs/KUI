// ReviewCenter — Focused human-in-the-loop review workspace for agent actions, diffs, plans, and drafts.
// Sorts pending agent proposals by risk (`High`, `Medium`, `Low`), oldest-first, or caller order in a
// left queue while presenting one item at a time on the right with uncertain amber spans, `Agent's note`
// inspection (`pro_fold`), real inline `kui::Editor` editing with `primitives/clipboard.k`, single-key
// shortcuts (`A`, `E`, `R`, `1..4`, `S`, `J`/`K`/arrows, `F`, `Z`/`Cmd+Z`, `Cmd+Return`, `Esc`),
// multi-level undo stack, responsive breakpoints (`stacked < 640`, `compact < 440`), loading/empty
// states, and an animated resolution stamp (`StampGhost`, 360ms) as decided cards yield to the next item.
// 1:1 source-level, visual, layout, motion, keyboard, responsive, and interaction pure-K port of:
//   - KUI registry/src/components/review_center.rs (commit 1bc549e)
//   - KUI apps/story/src/extra_story/affect_pro.rs ("review-center")

namespace kui_review_center;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.pro_icons;
import primitives.editor;
import primitives.clipboard;
import components.pro_chrome;

// --- Constants & SVG Artwork (1:1 with review_center.rs L28-30) ---

const MAX_ITEMS: i64 = 16;
const MAX_FIELDS_POOL: i64 = 24;
const MAX_LINES_POOL: i64 = 40;
const MAX_FILES_POOL: i64 = 16;
const MAX_SPANS_POOL: i64 = 64;
const MAX_STEPS_POOL: i64 = 24;
const MAX_SOURCES_POOL: i64 = 32;
const MAX_REASONS: i64 = 8;
const MAX_DECIDED: i64 = 32;
const MAX_SKIPPED: i64 = 16;
const MAX_OVERRIDES: i64 = 16;
const MAX_EVENTS: i64 = 32;
const MAX_FLAGS_PER_ITEM: i64 = 16;

const SEAL_BADGE_SVG: const u8[:] = "<path d=\"M18.99 19H19M18.99 19c-.62.62-1.75.46-2.54.46-.97 0-1.44.19-2.13.88-.59.59-1.38 1.66-2.32 1.66-.93 0-1.72-1.07-2.31-1.66-.69-.69-1.16-.88-2.13-.88-.79 0-1.92.16-2.54-.46-.63-.62-.47-1.75-.47-2.55 0-1.01-.22-1.47-.94-2.19C2.53 13.19 2 12.66 2 12s.53-1.19 1.61-2.26c.72-.72.94-1.18.94-2.19 0-.8-.16-1.93.47-2.55.62-.62 1.75-.46 2.54-.46.97 0 1.44-.19 2.13-.88C10.28 3.07 11.07 2 12 2s1.72 1.07 2.31 1.66c.69.69 1.16.88 2.13.88.79 0 1.92-.16 2.54.46.63.62.47 1.75.47 2.55 0 1.01.22 1.47.94 2.19C21.47 10.81 22 11.34 22 12s-.53 1.19-1.61 2.26c-.72.72-.94 1.18-.94 2.19 0 .8.16 1.93-.46 2.55Z\" stroke=\"currentColor\" stroke-width=\"1.85\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path><path d=\"m9 12.3 2 2 4.2-4.4\" stroke=\"currentColor\" stroke-width=\"1.85\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>";
const PENCIL_EDIT_SVG: const u8[:] = "<path d=\"m16.42 4.6 1-.99a2.1 2.1 0 0 1 2.97 2.97l-.99 1m-2.98-2.98-6.66 6.66c-.51.51-.87 1.15-1.04 1.84L8 16l2.9-.72c.69-.18 1.33-.54 1.84-1.04l6.66-6.66m-2.98-2.98 2.98 2.98\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>";

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:review_center:slot0",  "demo:review_center:slot1",
    "demo:review_center:slot2",  "demo:review_center:slot3",
    "demo:review_center:slot4",  "demo:review_center:slot5",
    "demo:review_center:slot6",  "demo:review_center:slot7",
    "demo:review_center:slot8",  "demo:review_center:slot9",
    "demo:review_center:slot10", "demo:review_center:slot11",
    "demo:review_center:slot12", "demo:review_center:slot13",
    "demo:review_center:slot14", "demo:review_center:slot15",
];

// --- ElementId Helpers (matching pro_eid(&self.id, ...) in review_center.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn center_base_eid(id_str: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id_str.len > 0 { id_str } else { "review-center" })
}

fn loading_eid(base: u64) -> u64 { eid_key(base, "rc-loading-shell") }
fn empty_eid(base: u64) -> u64 { eid_key(base, "rc-empty-shell") }
fn hdr_prog_eid(base: u64) -> u64 { eid_key(base, "hdr-prog") }
fn rev_num_eid(base: u64) -> u64 { eid_key(base, "rev-num") }
fn flt_pill_eid(base: u64) -> u64 { eid_key(base, "flt-pill") }
fn queue_scroll_eid(base: u64) -> u64 { eid_key(base, "queue-scroll") }
fn stage_scroll_eid(base: u64) -> u64 { eid_key(base, "stage-scroll") }
fn item_view_tx_eid(base: u64) -> u64 { eid_key(base, "rc-item-view-tx") }
fn caught_up_chk_eid(base: u64) -> u64 { eid_key(base, "caught-up-chk") }
fn stamp_ghost_eid(base: u64) -> u64 { eid_key(base, "stamp-ghost-overlay") }
fn inline_editor_eid(base: u64) -> u64 { eid_key(base, "inline-proposal-editor") }
fn cycle_flag_btn_eid(base: u64) -> u64 { eid_key(base, "cycle-flag-btn") }
fn save_approve_btn_eid(base: u64) -> u64 { eid_key(base, "save-approve-btn") }
fn cancel_edit_btn_eid(base: u64) -> u64 { eid_key(base, "cancel-edit-btn") }
fn cancel_reject_btn_eid(base: u64) -> u64 { eid_key(base, "cancel-reject-btn") }
fn act_approve_eid(base: u64) -> u64 { eid_key(base, "act-approve") }
fn act_edit_eid(base: u64) -> u64 { eid_key(base, "act-edit") }
fn act_reject_eid(base: u64) -> u64 { eid_key(base, "act-reject") }
fn act_skip_eid(base: u64) -> u64 { eid_key(base, "act-skip") }
fn nav_prev_eid(base: u64) -> u64 { eid_key(base, "nav-prev-item") }
fn nav_next_eid(base: u64) -> u64 { eid_key(base, "nav-next-item") }
fn nav_pos_swap_eid(base: u64) -> u64 { eid_key(base, "nav-pos-swap") }
fn undo_pres_eid(base: u64) -> u64 { eid_key(base, "undo-pres") }
fn undo_last_chk_eid(base: u64) -> u64 { eid_key(base, "undo-last-chk") }
fn undo_last_btn_eid(base: u64) -> u64 { eid_key(base, "undo-last-btn") }
fn toast_eid(base: u64) -> u64 { eid_key(base, "rc-toast-banner") }
fn left_queue_eid(base: u64) -> u64 { eid_key(base, "rc-left-queue") }
fn right_main_eid(base: u64) -> u64 { eid_key(base, "rc-right-main") }
fn note_card_eid(base: u64) -> u64 { eid_key(base, "rc-agent-note-card") }

fn flt_tab_eid(base: u64, flt: ReviewFilter) -> u64 {
    match flt {
        All => eid_key(base, "flt-all"),
        HighRisk => eid_key(base, "flt-high"),
        Unsure => eid_key(base, "flt-unsure"),
    }
}

fn flt_cnt_eid(base: u64, flt: ReviewFilter) -> u64 {
    match flt {
        All => eid_key(base, "flt-cnt-all"),
        HighRisk => eid_key(base, "flt-cnt-high"),
        Unsure => eid_key(base, "flt-cnt-unsure"),
    }
}

fn qrow_eid(base: u64, item_id: const u8[:]) -> u64 {
    var key_buf: u8[..80] = [];
    key_buf.append("qrow-");
    let rem = utf8_clip(item_id, 64);
    if rem > 0 { key_buf.append(item_id[0..rem]); }
    eid_key(base, key_buf)
}

fn flag_span_eid(base: u64, flag_idx: i64) -> u64 {
    kui_ui::eid_index(eid_key(base, "flag-span"), flag_idx)
}

fn plan_step_eid(base: u64, step_idx: i64) -> u64 {
    kui_ui::eid_index(eid_key(base, "plan-step"), step_idx)
}

fn reason_btn_eid(base: u64, r_idx: i64) -> u64 {
    kui_ui::eid_index(eid_key(base, "reason-btn"), r_idx)
}

fn note_fold_eid(base: u64, item_id: const u8[:]) -> u64 {
    var key_buf: u8[..80] = [];
    key_buf.append("note-fold-");
    let rem = utf8_clip(item_id, 60);
    if rem > 0 { key_buf.append(item_id[0..rem]); }
    eid_key(base, key_buf)
}

fn note_fold_phase_eid(base: u64, item_id: const u8[:]) -> u64 {
    var key_buf: u8[..80] = [];
    key_buf.append("note-phase-");
    let rem = utf8_clip(item_id, 60);
    if rem > 0 { key_buf.append(item_id[0..rem]); }
    eid_key(base, key_buf)
}

fn edit_chk_eid(base: u64, item_id: const u8[:]) -> u64 {
    var key_buf: u8[..80] = [];
    key_buf.append("edit-chk-");
    let rem = utf8_clip(item_id, 60);
    if rem > 0 { key_buf.append(item_id[0..rem]); }
    eid_key(base, key_buf)
}

fn stamp_chk_eid(base: u64, item_id: const u8[:]) -> u64 {
    var key_buf: u8[..80] = [];
    key_buf.append("stamp-chk-");
    let rem = utf8_clip(item_id, 60);
    if rem > 0 { key_buf.append(item_id[0..rem]); }
    eid_key(base, key_buf)
}

// --- UTF-8 Safe Bounded Buffer & Utility Helpers ---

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

fn append_clipped256(dst: u8[..256]&, src: const u8[:]) {
    let rem = 256 - dst.len;
    if rem <= 0 || src.len == 0 { return; }
    let n = utf8_clip(src, rem);
    if n > 0 { dst.append(src[0..n]); }
}

fn bytes_eq(a: const u8[:], b: const u8[:]) -> bool {
    if a.len != b.len { return false; }
    var idx: i64 = 0;
    while idx < a.len {
        if a[idx] != b[idx] { return false; }
        idx += 1;
    }
    true
}

fn is_ascii_ws(ch: u8) -> bool {
    ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r' || ch == 11 || ch == 12
}

fn trim_buf256(src: const u8[:]) -> u8[..256] {
    var lo: i64 = 0;
    var hi: i64 = src.len;
    while lo < hi && is_ascii_ws(src[lo]) { lo += 1; }
    while hi > lo && is_ascii_ws(src[hi - 1]) { hi -= 1; }
    if lo >= hi { return buf256(""); }
    buf256(src[lo..hi])
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn tr_zh(zh: bool, en: const u8[:], zh_s: const u8[:]) -> const u8[:] {
    if zh { zh_s } else { en }
}

fn frac_f32(val: f32) -> f32 {
    let fl = floor(val as f64) as f32;
    val - fl
}

fn fmt_int_buf(val: f64) -> u8[..24] {
    let clamped = if val < 0.0 { 0.0 } else { val };
    let n = floor(clamped + 0.5) as i64;
    var out: u8[..24] = [];
    out.append(str(n));
    out
}

fn fmt_line_no_3(n: i64) -> u8[..12] {
    let digits = str(n);
    var out: u8[..12] = [];
    if digits.len < 3 {
        var pad_n = 3 - digits.len;
        while pad_n > 0 {
            out.push(' ');
            pad_n -= 1;
        }
    }
    out.append(digits);
    out
}

fn rc_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.045), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

fn rc_shadow_xs(dark: bool) -> kgpui::BoxShadow {
    kgpui::BoxShadow {
        offset: kgpui::Point { x: 0.0, y: 1.0 },
        blur_radius: 2.0,
        spread_radius: 0.0,
        ink: kgpui::gray(0),
        opacity: if dark { 0.24 } else { 0.05 },
        inset: false,
    }
}

fn border_l_2(el: kui_ui::El) -> kui_ui::El {
    el.ui.nodes[el.idx].style.border_widths.left = 2.0;
    el
}

fn key_is_escape(kn: const u8[:]) -> bool { kn == "Escape" || kn == "escape" }
fn key_is_return(kn: const u8[:]) -> bool { kn == "Return" || kn == "Enter" || kn == "return" || kn == "enter" }
fn key_is_a(kn: const u8[:]) -> bool { kn == "a" || kn == "A" || kn == "KeyA" }
fn key_is_e(kn: const u8[:]) -> bool { kn == "e" || kn == "E" || kn == "KeyE" }
fn key_is_r(kn: const u8[:]) -> bool { kn == "r" || kn == "R" || kn == "KeyR" }
fn key_is_s(kn: const u8[:]) -> bool { kn == "s" || kn == "S" || kn == "KeyS" }
fn key_is_j(kn: const u8[:]) -> bool { kn == "j" || kn == "J" || kn == "KeyJ" }
fn key_is_k(kn: const u8[:]) -> bool { kn == "k" || kn == "K" || kn == "KeyK" }
fn key_is_f(kn: const u8[:]) -> bool { kn == "f" || kn == "F" || kn == "KeyF" }
fn key_is_z(kn: const u8[:]) -> bool { kn == "z" || kn == "Z" || kn == "KeyZ" }
fn key_is_down(kn: const u8[:]) -> bool { kn == "Down" || kn == "ArrowDown" || kn == "down" || kn == "arrowdown" }
fn key_is_up(kn: const u8[:]) -> bool { kn == "Up" || kn == "ArrowUp" || kn == "up" || kn == "arrowup" }
fn key_is_left(kn: const u8[:]) -> bool { kn == "Left" || kn == "ArrowLeft" || kn == "left" || kn == "arrowleft" }
fn key_is_right(kn: const u8[:]) -> bool { kn == "Right" || kn == "ArrowRight" || kn == "right" || kn == "arrowright" }

fn key_reason_digit(kn: const u8[:]) -> i64 {
    if kn == "1" || kn == "Digit1" { return 0; }
    if kn == "2" || kn == "Digit2" { return 1; }
    if kn == "3" || kn == "Digit3" { return 2; }
    if kn == "4" || kn == "Digit4" { return 3; }
    -1
}

// --- Public Data Types & Enums (1:1 with review_center.rs L33-579) ---

// Risk tier assigned to a `ReviewItem`.
enum ReviewRisk {
    High,
    Medium,
    Low,
}

fn default_risk() -> ReviewRisk { ReviewRisk.Medium }

fn risk_rank(r: ReviewRisk) -> i64 {
    match r {
        High => 0,
        Medium => 1,
        Low => 2,
    }
}

fn risk_label(r: ReviewRisk, zh: bool) -> const u8[:] {
    match r {
        High => tr_zh(zh, "High risk", "高风险"),
        Medium => tr_zh(zh, "Medium risk", "中风险"),
        Low => tr_zh(zh, "Low risk", "低风险"),
    }
}

fn risk_short_label(r: ReviewRisk, zh: bool) -> const u8[:] {
    match r {
        High => tr_zh(zh, "High", "高"),
        Medium => tr_zh(zh, "Med", "中"),
        Low => tr_zh(zh, "Low", "低"),
    }
}

// Queue filter tab in `ReviewCenter`.
enum ReviewFilter {
    All,
    HighRisk,
    Unsure,
}

fn default_filter() -> ReviewFilter { ReviewFilter.All }

fn filter_key(flt: ReviewFilter) -> const u8[:] {
    match flt {
        All => "all",
        HighRisk => "high",
        Unsure => "unsure",
    }
}

// Queue sort strategy for `ReviewCenter`.
enum ReviewOrder {
    Risk,
    Oldest,
    Given,
}

fn default_order() -> ReviewOrder { ReviewOrder.Risk }

// Final reviewer verdict on a `ReviewItem`.
enum ReviewDecisionKind {
    Approved,
    Rejected,
}

// Body rendering format for a `ReviewItem`.
enum ReviewFormat {
    Text,
    Code,
}

fn default_format() -> ReviewFormat { ReviewFormat.Text }

// Inline text run or amber-highlighted uncertain span inside a `ReviewItem`.
struct ReviewSpan {
    text: u8[..160] = [],
    has_note: bool = false,
    note: u8[..160] = [],
    has_source: bool = false,
    source: u8[..64] = [],
}

fn span_plain(text: const u8[:]) -> ReviewSpan {
    ReviewSpan {
        text: buf160(text),
        has_note: false,
        note: [],
        has_source: false,
        source: [],
    }
}

fn span_flagged(text: const u8[:], note: const u8[:], source: const u8[:] = "") -> ReviewSpan {
    ReviewSpan {
        text: buf160(text),
        has_note: true,
        note: buf160(note),
        has_source: source.len > 0,
        source: buf64(source),
    }
}

fn is_flagged(sp: const ReviewSpan&) -> bool {
    sp.has_note
}

// Structured key-value metadata field inside a `ReviewItem` proposal.
struct ReviewField {
    label: u8[..48] = [],
    spans: ReviewSpan[..3] = [],
}

fn field_plain(label: const u8[:], value: const u8[:]) -> ReviewField {
    var out = ReviewField { label: buf48(label), .. };
    out.spans.resize(1, ReviewSpan {});
    out.spans[0] = span_plain(value);
    out
}

fn field_with_spans(label: const u8[:], spans: const ReviewSpan[:]) -> ReviewField {
    var out = ReviewField { label: buf48(label), .. };
    let n = min(spans.len, 3);
    out.spans.resize(n, ReviewSpan {});
    var idx: i64 = 0;
    while idx < n {
        out.spans[idx] = spans[idx];
        idx += 1;
    }
    out
}

fn plain_text(fld: const ReviewField&) -> u8[..256] {
    var out: u8[..256] = [];
    var idx: i64 = 0;
    while idx < fld.spans.len {
        append_clipped256(out, fld.spans[idx].text);
        idx += 1;
    }
    out
}

// Line change kind in a `ReviewFile` unified diff.
enum ReviewDiffKind {
    Context,
    Add,
    Del,
}

// Single numbered line in a `ReviewFile` diff.
struct ReviewDiffLine {
    kind: ReviewDiffKind = ReviewDiffKind.Context,
    line_no: i64 = 0,
    spans: ReviewSpan[..3] = [],
}

fn diff_line_new(kind: ReviewDiffKind, line_no: i64, code: const u8[:]) -> ReviewDiffLine {
    var out = ReviewDiffLine { kind: kind, line_no: line_no, .. };
    out.spans.resize(1, ReviewSpan {});
    out.spans[0] = span_plain(code);
    out
}

fn diff_line_with_spans(kind: ReviewDiffKind, line_no: i64, spans: const ReviewSpan[:]) -> ReviewDiffLine {
    var out = ReviewDiffLine { kind: kind, line_no: line_no, .. };
    let n = min(spans.len, 3);
    out.spans.resize(n, ReviewSpan {});
    var idx: i64 = 0;
    while idx < n {
        out.spans[idx] = spans[idx];
        idx += 1;
    }
    out
}

// Code file change inspected inside `ReviewCenter`.
struct ReviewFile {
    path: u8[..96] = [],
    added: i64 = 0,
    removed: i64 = 0,
    lines: ReviewDiffLine[..6] = [],
}

fn file_new(path: const u8[:], added: i64, removed: i64, lines: const ReviewDiffLine[:]) -> ReviewFile {
    var out = ReviewFile {
        path: buf96(path),
        added: max(0, added),
        removed: max(0, removed),
        ..
    };
    let n = min(lines.len, 6);
    out.lines.resize(n, ReviewDiffLine {});
    var idx: i64 = 0;
    while idx < n {
        out.lines[idx] = lines[idx];
        idx += 1;
    }
    out
}

// Numbered execution step in a plan-style `ReviewItem`.
struct ReviewPlanStep {
    title: u8[..96] = [],
    has_tool: bool = false,
    tool: u8[..48] = [],
    has_detail: bool = false,
    detail: u8[..128] = [],
    has_flag_note: bool = false,
    flag_note: u8[..160] = [],
}

fn step_new(title: const u8[:]) -> ReviewPlanStep {
    ReviewPlanStep { title: buf96(title), .. }
}

fn with_tool(st: ReviewPlanStep, tool: const u8[:]) -> ReviewPlanStep {
    var out = st;
    out.has_tool = tool.len > 0;
    out.tool = buf48(tool);
    out
}

fn with_detail(st: ReviewPlanStep, detail: const u8[:]) -> ReviewPlanStep {
    var out = st;
    out.has_detail = detail.len > 0;
    out.detail = buf128(detail);
    out
}

fn with_flag(st: ReviewPlanStep, note: const u8[:]) -> ReviewPlanStep {
    var out = st;
    out.has_flag_note = note.len > 0;
    out.flag_note = buf160(note);
    out
}

// Grounding reference pill displayed in the footer of a `ReviewItem`.
struct ReviewSource {
    label: u8[..64] = [],
    has_app: bool = false,
    app: u8[..32] = [],
}

fn source_new(label: const u8[:], app: const u8[:] = "") -> ReviewSource {
    ReviewSource {
        label: buf64(label),
        has_app: app.len > 0,
        app: buf32(app),
    }
}

// Collected uncertain flag entry matching Rust `(text, note, Option<source>)`.
struct ReviewFlag {
    text: u8[..160] = [],
    note: u8[..160] = [],
    has_source: bool = false,
    source: u8[..96] = [],
}

// Proposal awaiting human sign-off in `ReviewCenter`.
struct ReviewItem {
    id: u8[..48] = [],
    title: u8[..96] = [],
    agent: u8[..48] = [],
    model: u8[..32] = [],
    has_app: bool = false,
    app: u8[..32] = [],
    kind_label: u8[..48] = [],
    risk: ReviewRisk = ReviewRisk.Medium,
    confidence: f32 = 0.80,
    waiting_mins: i64 = 5,
    has_reasoning: bool = false,
    reasoning: u8[..160] = [],
    fields: ReviewField[..4] = [],
    has_body_label: bool = false,
    body_label: u8[..64] = [],
    body: ReviewSpan[..4] = [],
    format: ReviewFormat = ReviewFormat.Text,
    files: ReviewFile[..2] = [],
    steps: ReviewPlanStep[..4] = [],
    sources: ReviewSource[..4] = [],
}

fn item_new(id: const u8[:], title: const u8[:]) -> ReviewItem {
    ReviewItem {
        id: buf48(id),
        title: buf96(title),
        agent: buf48("Support agent"),
        model: buf32("Sonnet 5.5"),
        has_app: false,
        app: [],
        kind_label: buf48("Action"),
        risk: ReviewRisk.Medium,
        confidence: 0.80,
        waiting_mins: 5,
        has_reasoning: false,
        reasoning: [],
        format: ReviewFormat.Text,
        ..
    }
}

fn with_agent(it: ReviewItem, agent: const u8[:], model: const u8[:]) -> ReviewItem {
    var out = it;
    out.agent = buf48(agent);
    out.model = buf32(model);
    out
}

fn with_app(it: ReviewItem, app: const u8[:]) -> ReviewItem {
    var out = it;
    out.has_app = app.len > 0;
    out.app = buf32(app);
    out
}

fn with_kind_label(it: ReviewItem, label: const u8[:]) -> ReviewItem {
    var out = it;
    out.kind_label = buf48(label);
    out
}

fn with_risk(it: ReviewItem, risk: ReviewRisk) -> ReviewItem {
    var out = it;
    out.risk = risk;
    out
}

fn with_confidence(it: ReviewItem, confidence: f32) -> ReviewItem {
    var out = it;
    out.confidence = kui_ui::clamp01(confidence);
    out
}

fn with_waiting_mins(it: ReviewItem, mins: i64) -> ReviewItem {
    var out = it;
    out.waiting_mins = max(0, mins);
    out
}

fn with_reasoning(it: ReviewItem, reasoning: const u8[:]) -> ReviewItem {
    var out = it;
    out.has_reasoning = reasoning.len > 0;
    out.reasoning = buf160(reasoning);
    out
}

fn with_fields(it: ReviewItem, fields: const ReviewField[:]) -> ReviewItem {
    var out = it;
    let n = min(fields.len, 4);
    out.fields.resize(n, ReviewField {});
    var idx: i64 = 0;
    while idx < n {
        out.fields[idx] = fields[idx];
        idx += 1;
    }
    out
}

fn with_body(it: ReviewItem, label: const u8[:], spans: const ReviewSpan[:]) -> ReviewItem {
    var out = it;
    out.has_body_label = label.len > 0;
    out.body_label = buf64(label);
    let n = min(spans.len, 4);
    out.body.resize(n, ReviewSpan {});
    var idx: i64 = 0;
    while idx < n {
        out.body[idx] = spans[idx];
        idx += 1;
    }
    out
}

fn with_format(it: ReviewItem, fmt: ReviewFormat) -> ReviewItem {
    var out = it;
    out.format = fmt;
    out
}

fn with_files(it: ReviewItem, files: const ReviewFile[:]) -> ReviewItem {
    var out = it;
    let n = min(files.len, 2);
    out.files.resize(n, ReviewFile {});
    var idx: i64 = 0;
    while idx < n {
        out.files[idx] = files[idx];
        idx += 1;
    }
    out
}

fn with_steps(it: ReviewItem, steps: const ReviewPlanStep[:]) -> ReviewItem {
    var out = it;
    let n = min(steps.len, 4);
    out.steps.resize(n, ReviewPlanStep {});
    var idx: i64 = 0;
    while idx < n {
        out.steps[idx] = steps[idx];
        idx += 1;
    }
    out
}

fn with_sources(it: ReviewItem, sources: const ReviewSource[:]) -> ReviewItem {
    var out = it;
    let n = min(sources.len, 4);
    out.sources.resize(n, ReviewSource {});
    var idx: i64 = 0;
    while idx < n {
        out.sources[idx] = sources[idx];
        idx += 1;
    }
    out
}

fn push_flag(out: ReviewFlag[..16]&, flag: ReviewFlag) {
    if out.len < MAX_FLAGS_PER_ITEM {
        let next_n = out.len + 1;
        out.resize(next_n, ReviewFlag {});
        out[next_n - 1] = flag;
    }
}

// Collect all flagged `(text, note, source)` notes on this item in reading order (review_center.rs L478-508).
fn collect_flags(it: const ReviewItem&) -> ReviewFlag[..16] {
    var out: ReviewFlag[..16] = [];
    var fi: i64 = 0;
    while fi < it.fields.len {
        var si: i64 = 0;
        while si < it.fields[fi].spans.len {
            let sp = it.fields[fi].spans[si];
            if sp.has_note {
                push_flag(out, ReviewFlag {
                    text: sp.text,
                    note: sp.note,
                    has_source: sp.has_source,
                    source: buf96(sp.source),
                });
            }
            si += 1;
        }
        fi += 1;
    }
    var bi: i64 = 0;
    while bi < it.body.len {
        let sp = it.body[bi];
        if sp.has_note {
            push_flag(out, ReviewFlag {
                text: sp.text,
                note: sp.note,
                has_source: sp.has_source,
                source: buf96(sp.source),
            });
        }
        bi += 1;
    }
    var fli: i64 = 0;
    while fli < it.files.len {
        let path_s = it.files[fli].path;
        var li: i64 = 0;
        while li < it.files[fli].lines.len {
            var si: i64 = 0;
            while si < it.files[fli].lines[li].spans.len {
                let sp = it.files[fli].lines[li].spans[si];
                if sp.has_note {
                    let has_s = sp.has_source || path_s.len > 0;
                    let src_s = if sp.has_source { buf96(sp.source) } else { path_s };
                    push_flag(out, ReviewFlag {
                        text: sp.text,
                        note: sp.note,
                        has_source: has_s,
                        source: src_s,
                    });
                }
                si += 1;
            }
            li += 1;
        }
        fli += 1;
    }
    var sti: i64 = 0;
    while sti < it.steps.len {
        let st = it.steps[sti];
        if st.has_flag_note {
            push_flag(out, ReviewFlag {
                text: buf160(st.title),
                note: st.flag_note,
                has_source: st.has_tool,
                source: buf96(st.tool),
            });
        }
        sti += 1;
    }
    out
}

// Plain text concatenation of `body` (review_center.rs L511-513).
fn body_plain_text(it: const ReviewItem&) -> u8[..256] {
    var out: u8[..256] = [];
    var idx: i64 = 0;
    while idx < it.body.len {
        append_clipped256(out, it.body[idx].text);
        idx += 1;
    }
    out
}

// Editable draft representation combining `body` (or fields / first diff file / reasoning / title) (L516-541).
fn editable_seed(it: const ReviewItem&) -> u8[..256] {
    if it.body.len > 0 {
        return body_plain_text(it);
    }
    if it.fields.len > 0 {
        var out: u8[..256] = [];
        var idx: i64 = 0;
        while idx < it.fields.len {
            if idx > 0 { append_clipped256(out, "\n"); }
            append_clipped256(out, it.fields[idx].label);
            append_clipped256(out, ": ");
            let pt = plain_text(it.fields[idx]);
            append_clipped256(out, pt);
            idx += 1;
        }
        return out;
    }
    if it.files.len > 0 {
        var out: u8[..256] = [];
        var emitted = false;
        var li: i64 = 0;
        while li < it.files[0].lines.len {
            if it.files[0].lines[li].kind != ReviewDiffKind.Del {
                if emitted { append_clipped256(out, "\n"); }
                emitted = true;
                var si: i64 = 0;
                while si < it.files[0].lines[li].spans.len {
                    append_clipped256(out, it.files[0].lines[li].spans[si].text);
                    si += 1;
                }
            }
            li += 1;
        }
        return out;
    }
    if it.has_reasoning {
        return buf256(it.reasoning);
    }
    buf256(it.title)
}

// Decision payload emitted when a reviewer approves or rejects a `ReviewItem`.
struct ReviewDecisionResult {
    decision: ReviewDecisionKind = ReviewDecisionKind.Approved,
    has_reason: bool = false,
    reason: u8[..64] = [],
    has_edited_text: bool = false,
    edited_text: u8[..256] = [],
}

// Typed events emitted by `ReviewCenter`.
enum ReviewCenterEvent {
    Decided {
        id: u8[..48],
        result: ReviewDecisionResult,
    },
    Skipped {
        id: u8[..48],
    },
    Undone {
        id: u8[..48],
        decision: ReviewDecisionKind,
    },
    Selected {
        id: u8[..48],
    },
    FilterChanged {
        filter: ReviewFilter,
    },
}

// --- Default 8 Canonical Review Items (1:1 with review_center.rs L3010-3228) ---

fn make_default_item_0() -> ReviewItem {
    var l2_spans: ReviewSpan[..3] = [];
    l2_spans.resize(3, ReviewSpan {});
    l2_spans[0] = span_plain("  const ");
    l2_spans[1] = span_flagged(
        "maxAttempts = 10",
        "Retries went from 3 to 10 with backoff – the last wait is over 2 minutes, longer than the worker's 60s timeout.",
        "queue/worker.ts",
    );
    l2_spans[2] = span_plain(";");

    var l3_spans: ReviewSpan[..3] = [];
    l3_spans.resize(3, ReviewSpan {});
    l3_spans[0] = span_plain("  const waitMs = ");
    l3_spans[1] = span_flagged(
        "2_000 * 2 ** attempt",
        "Unbounded exponential wait reaches 512s on attempt 8 unless capped by maxBackoffMs.",
        "config/limits.ts",
    );
    l3_spans[2] = span_plain(";");

    var lines: ReviewDiffLine[..6] = [];
    lines.resize(5, ReviewDiffLine {});
    lines[0] = diff_line_new(ReviewDiffKind.Context, 41, "export async function deliverWebhook(job: WebhookJob) {");
    lines[1] = diff_line_new(ReviewDiffKind.Del, 42, "  const maxAttempts = 3;");
    lines[2] = diff_line_with_spans(ReviewDiffKind.Add, 42, l2_spans);
    lines[3] = diff_line_with_spans(ReviewDiffKind.Add, 43, l3_spans);
    lines[4] = diff_line_new(ReviewDiffKind.Context, 44, "  return dispatchWithTimeout(job.url, job.payload, waitMs);");

    var files: ReviewFile[..2] = [];
    files.resize(1, ReviewFile {});
    files[0] = file_new("src/queue/worker.ts", 14, 3, lines);

    var srcs: ReviewSource[..4] = [];
    srcs.resize(2, ReviewSource {});
    srcs[0] = source_new("PR #511", "github");
    srcs[1] = source_new("queue/worker.ts", "");

    item_new("merge-511", "Merge #511 – retries for webhook delivery")
        .with_agent("Code agent", "Opus 5.5")
        .with_app("github")
        .with_kind_label("Code change")
        .with_risk(ReviewRisk.High)
        .with_confidence(0.41)
        .with_waiting_mins(28)
        .with_reasoning("Deliveries time out under load – I added retries with backoff. Tests pass.")
        .with_files(files)
        .with_sources(srcs)
}

fn make_default_item_1() -> ReviewItem {
    var cap_spans: ReviewSpan[..3] = [];
    cap_spans.resize(1, ReviewSpan {});
    cap_spans[0] = span_flagged(
        "24 months of fees paid",
        "Standard MSA playbook caps aggregate liability at 12 months unless VP Legal signs off.",
        "MSA Playbook §7.2",
    );

    var flds: ReviewField[..4] = [];
    flds.resize(2, ReviewField {});
    flds[0] = field_plain("Counterparty", "Northwind Health");
    flds[1] = field_with_spans("Liability cap", cap_spans);

    var body_sp: ReviewSpan[..4] = [];
    body_sp.resize(3, ReviewSpan {});
    body_sp[0] = span_plain("Each party's aggregate liability under this Agreement shall not exceed ");
    body_sp[1] = span_flagged(
        "twenty-four (24) months of fees",
        "Doubles our standard 12-month fee cap on a $140k ARR contract.",
        "MSA Playbook §7.2",
    );
    body_sp[2] = span_plain(" paid in the preceding period, excluding indirect or consequential damages.");

    var srcs: ReviewSource[..4] = [];
    srcs.resize(1, ReviewSource {});
    srcs[0] = source_new("MSA Playbook §7.2", "");

    item_new("redline-72", "Redline §7.2 Limitation of liability")
        .with_agent("Legal agent", "Opus 5.5")
        .with_kind_label("Contract clause")
        .with_risk(ReviewRisk.High)
        .with_confidence(0.58)
        .with_waiting_mins(18)
        .with_reasoning("Counterparty asked to raise the super-cap for data processing claims before Friday signature.")
        .with_fields(flds)
        .with_body("Proposed clause §7.2", body_sp)
        .with_sources(srcs)
}

fn make_default_item_2() -> ReviewItem {
    var l2_spans: ReviewSpan[..3] = [];
    l2_spans.resize(3, ReviewSpan {});
    l2_spans[0] = span_plain("UPDATE customers SET last_name = ");
    l2_spans[1] = span_flagged(
        "nullif(split_part(name, ' ', 2), '')",
        "Compound surnames like 'de la Cruz' lose tokens past the second space on 3.4% of rows.",
        "migrations/0089_split_customer_name.sql",
    );
    l2_spans[2] = span_plain(";");

    var lines: ReviewDiffLine[..6] = [];
    lines.resize(2, ReviewDiffLine {});
    lines[0] = diff_line_new(ReviewDiffKind.Add, 1, "ALTER TABLE customers ADD COLUMN first_name text, ADD COLUMN last_name text;");
    lines[1] = diff_line_with_spans(ReviewDiffKind.Add, 2, l2_spans);

    var files: ReviewFile[..2] = [];
    files.resize(1, ReviewFile {});
    files[0] = file_new("migrations/0089_split_customer_name.sql", 6, 0, lines);

    item_new("split-customers", "Split customers.name into first and last name")
        .with_agent("Data agent", "Sonnet 5.5")
        .with_kind_label("Migration")
        .with_risk(ReviewRisk.Medium)
        .with_confidence(0.64)
        .with_waiting_mins(14)
        .with_reasoning("CRM sync requires separate given_name and family_name columns on customers.")
        .with_files(files)
}

fn make_default_item_3() -> ReviewItem {
    var steps: ReviewPlanStep[..4] = [];
    steps.resize(3, ReviewPlanStep {});
    steps[0] = step_new("Create restricted live key with Billing & Webhook scopes")
        .with_tool("stripe.keys.create");
    steps[1] = step_new("Roll production secrets across 4 checkout workers")
        .with_tool("k8s.secret.patch");
    steps[2] = step_new("Expire previous live key after 15m grace window")
        .with_tool("stripe.keys.expire")
        .with_detail("Legacy cron retry queue runs every 30m and could still reference the old secret.")
        .with_flag("Grace window (15m) is shorter than the 30m billing reconciliation cron interval.");

    var srcs: ReviewSource[..4] = [];
    srcs.resize(1, ReviewSource {});
    srcs[0] = source_new("Stripe Security Runbook", "stripe");

    item_new("rotate-stripe", "Rotate the Stripe API keys")
        .with_agent("Ops agent", "Sonnet 5.5")
        .with_app("stripe")
        .with_kind_label("Plan")
        .with_risk(ReviewRisk.Medium)
        .with_confidence(0.72)
        .with_waiting_mins(11)
        .with_reasoning("Quarterly credential rotation scheduled by security policy.")
        .with_steps(steps)
        .with_sources(srcs)
}

fn make_default_item_4() -> ReviewItem {
    var amt_spans: ReviewSpan[..3] = [];
    amt_spans.resize(1, ReviewSpan {});
    amt_spans[0] = span_flagged(
        "$184.00",
        "Includes $20 express shipping – policy §4 normally refunds item subtotal ($164.00) only.",
        "Refund policy §4",
    );

    var flds: ReviewField[..4] = [];
    flds.resize(3, ReviewField {});
    flds[0] = field_with_spans("Amount", amt_spans);
    flds[1] = field_plain("Order", "#4821");
    flds[2] = field_plain("Customer", "Maya Chen");

    var body_sp: ReviewSpan[..4] = [];
    body_sp.resize(3, ReviewSpan {});
    body_sp[0] = span_plain("Hi Maya, I'm so sorry your blender arrived cracked. I've issued a full ");
    body_sp[1] = span_flagged(
        "$184.00 refund including express shipping",
        "Confirm whether express shipping should be refunded as a goodwill gesture.",
        "Refund policy §4",
    );
    body_sp[2] = span_plain(" back to your original card—it should post within 3–5 business days.");

    var srcs: ReviewSource[..4] = [];
    srcs.resize(1, ReviewSource {});
    srcs[0] = source_new("Refund policy §4", "");

    item_new("refund-4821", "Refund order #4821 for Maya Chen")
        .with_agent("Support agent", "Sonnet 5.5")
        .with_kind_label("Refund")
        .with_risk(ReviewRisk.Medium)
        .with_confidence(0.62)
        .with_waiting_mins(9)
        .with_reasoning("Her blender arrived cracked – damaged items are covered within 30 days.")
        .with_fields(flds)
        .with_body("Reply to Maya", body_sp)
        .with_sources(srcs)
}

fn make_default_item_5() -> ReviewItem {
    var flds: ReviewField[..4] = [];
    flds.resize(2, ReviewField {});
    flds[0] = field_plain("Queue", "Support Inbox");
    flds[1] = field_plain("Matched threads", "14 tickets");

    item_new("tag-billing", "Tag 14 tickets as Billing")
        .with_agent("Triage agent", "Haiku 5.5")
        .with_kind_label("Triage")
        .with_risk(ReviewRisk.Low)
        .with_confidence(0.97)
        .with_waiting_mins(6)
        .with_reasoning("Matched invoice, VAT receipt, and proration keywords across 14 unassigned inbox threads.")
        .with_fields(flds)
}

fn make_default_item_6() -> ReviewItem {
    var flds: ReviewField[..4] = [];
    flds.resize(2, ReviewField {});
    flds[0] = field_plain("Package", "@stripe/stripe-js");
    flds[1] = field_plain("Version", "4.2.0 -> 4.2.1");

    item_new("bump-stripe", "Bump @stripe/stripe-js to 4.2.1")
        .with_agent("Deps agent", "Haiku 5.5")
        .with_app("github")
        .with_kind_label("Code change")
        .with_risk(ReviewRisk.Low)
        .with_confidence(0.95)
        .with_waiting_mins(4)
        .with_reasoning("Patch release fixing TypeScript Element mount typings; 418 checkout tests green.")
        .with_fields(flds)
}

fn make_default_item_7() -> ReviewItem {
    var body_sp: ReviewSpan[..4] = [];
    body_sp.resize(1, ReviewSpan {});
    body_sp[0] = span_plain("KUI v2.18 is live: faster webhook retries, refined billing exports, and zero-downtime key rotation.");

    var srcs: ReviewSource[..4] = [];
    srcs.resize(1, ReviewSource {});
    srcs[0] = source_new("#announcements", "slack");

    item_new("post-release", "Post release notes to #announcements")
        .with_agent("Comms agent", "Sonnet 5.5")
        .with_app("slack")
        .with_kind_label("Slack message")
        .with_risk(ReviewRisk.Low)
        .with_confidence(0.91)
        .with_waiting_mins(2)
        .with_reasoning("v2.18 deployment succeeded in all regions; summary drafted from merged PRs.")
        .with_body("Message to #announcements", body_sp)
        .with_sources(srcs)
}

fn default_review_items() -> ReviewItem[..8] {
    var list: ReviewItem[..8] = [];
    list.resize(8, ReviewItem {});
    list[0] = make_default_item_0();
    list[1] = make_default_item_1();
    list[2] = make_default_item_2();
    list[3] = make_default_item_3();
    list[4] = make_default_item_4();
    list[5] = make_default_item_5();
    list[6] = make_default_item_6();
    list[7] = make_default_item_7();
    list
}

// --- Compact Internal Pool Slots (keeps `ReviewCenter` & `previews[16]` compact & stack-safe) ---

struct FieldSlot {
    label: u8[..48] = [],
    span_start: i32 = 0,
    span_len: i32 = 0,
}

struct DiffLineSlot {
    kind: ReviewDiffKind = ReviewDiffKind.Context,
    line_no: i64 = 0,
    span_start: i32 = 0,
    span_len: i32 = 0,
}

struct FileSlot {
    path: u8[..96] = [],
    added: i64 = 0,
    removed: i64 = 0,
    line_start: i32 = 0,
    line_len: i32 = 0,
}

struct ItemSlot {
    id: u8[..48] = [],
    title: u8[..96] = [],
    agent: u8[..48] = [],
    model: u8[..32] = [],
    has_app: bool = false,
    app: u8[..32] = [],
    kind_label: u8[..48] = [],
    risk: ReviewRisk = ReviewRisk.Medium,
    confidence: f32 = 0.80,
    waiting_mins: i64 = 5,
    has_reasoning: bool = false,
    reasoning: u8[..160] = [],
    field_start: i32 = 0,
    field_len: i32 = 0,
    has_body_label: bool = false,
    body_label: u8[..64] = [],
    body_start: i32 = 0,
    body_len: i32 = 0,
    format: ReviewFormat = ReviewFormat.Text,
    file_start: i32 = 0,
    file_len: i32 = 0,
    step_start: i32 = 0,
    step_len: i32 = 0,
    source_start: i32 = 0,
    source_len: i32 = 0,
}

struct DecidedRecord {
    id: u8[..48] = [],
    title: u8[..96] = [],
    decision: ReviewDecisionKind = ReviewDecisionKind.Approved,
    has_reason: bool = false,
    reason: u8[..64] = [],
    has_prev_edit: bool = false,
    prev_edit: u8[..256] = [],
    decided_at: f64 = -10.0,
}

struct EditedOverride {
    id: u8[..48] = [],
    text: u8[..256] = [],
}

struct StampGhost {
    active: bool = false,
    item_idx: i64 = -1,
    decision: ReviewDecisionKind = ReviewDecisionKind.Approved,
    has_reason: bool = false,
    reason: u8[..64] = [],
    started_at: f64 = -10.0,
}

struct ReasonSlot {
    text: u8[..64] = [],
}

struct SkippedSlot {
    id: u8[..48] = [],
}

// --- Stateful `ReviewCenter` Component (1:1 with review_center.rs L621-651) ---

struct ReviewCenter {
    id_buf: u8[..48] = [],
    has_title: bool = false,
    title: u8[..64] = [],

    // Compact flattened item storage
    items_pool: ItemSlot[..16] = [],
    spans_pool: ReviewSpan[..64] = [],
    fields_pool: FieldSlot[..24] = [],
    lines_pool: DiffLineSlot[..40] = [],
    files_pool: FileSlot[..16] = [],
    steps_pool: ReviewPlanStep[..24] = [],
    sources_pool: ReviewSource[..32] = [],

    base_reviewed: i64 = 24,
    sla_mins: i64 = 30,
    low_confidence: f32 = 0.70,
    order: ReviewOrder = ReviewOrder.Risk,
    filter: ReviewFilter = ReviewFilter.All,
    reasons: ReasonSlot[..8] = [],

    has_selected_id: bool = false,
    selected_id: u8[..48] = [],
    decided: DecidedRecord[..32] = [],
    skipped_ids: SkippedSlot[..16] = [],
    edited_overrides: EditedOverride[..16] = [],

    has_active_flag: bool = false,
    active_flag_idx: i64 = 0,
    last_note_item_idx: i64 = -1,
    last_note_flag_idx: i64 = 0,
    last_hovered_flag_eid: u64 = 0,

    reject_picker_open: bool = false,
    editing: bool = false,
    editor: kui::Editor = kui::Editor { id: 0, .. },
    editor_focused: bool = false,

    ghost: StampGhost = StampGhost {},
    approve_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    card_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    card_slide: kui_ui::Slide = kui_ui::Slide {},
    card_dir: f32 = 1.0,

    last_undo_summary: u8[..160] = [],
    last_undo_decision: ReviewDecisionKind = ReviewDecisionKind.Approved,

    loading: bool = false,
    empty: bool = false,
    measured_width: f32 = 780.0,
    started_at: f64 = -1.0,

    has_toast: bool = false,
    toast_msg: u8[..96] = [],
    toast_timer: kui::ProToastTimer = kui::ProToastTimer {},

    events: ReviewCenterEvent[..32] = [],
}

// --- Pool Insertion & Slot Query Helpers ---

fn push_span_pool(rc: ReviewCenter&, sp: ReviewSpan) -> bool {
    if rc.spans_pool.len >= MAX_SPANS_POOL { return false; }
    let next_n = rc.spans_pool.len + 1;
    rc.spans_pool.resize(next_n, ReviewSpan {});
    rc.spans_pool[next_n - 1] = sp;
    true
}

fn push_field_pool(rc: ReviewCenter&, fl: FieldSlot) -> bool {
    if rc.fields_pool.len >= MAX_FIELDS_POOL { return false; }
    let next_n = rc.fields_pool.len + 1;
    rc.fields_pool.resize(next_n, FieldSlot {});
    rc.fields_pool[next_n - 1] = fl;
    true
}

fn push_line_pool(rc: ReviewCenter&, ln: DiffLineSlot) -> bool {
    if rc.lines_pool.len >= MAX_LINES_POOL { return false; }
    let next_n = rc.lines_pool.len + 1;
    rc.lines_pool.resize(next_n, DiffLineSlot {});
    rc.lines_pool[next_n - 1] = ln;
    true
}

fn push_file_pool(rc: ReviewCenter&, fl: FileSlot) -> bool {
    if rc.files_pool.len >= MAX_FILES_POOL { return false; }
    let next_n = rc.files_pool.len + 1;
    rc.files_pool.resize(next_n, FileSlot {});
    rc.files_pool[next_n - 1] = fl;
    true
}

fn push_step_pool(rc: ReviewCenter&, st: ReviewPlanStep) -> bool {
    if rc.steps_pool.len >= MAX_STEPS_POOL { return false; }
    let next_n = rc.steps_pool.len + 1;
    rc.steps_pool.resize(next_n, ReviewPlanStep {});
    rc.steps_pool[next_n - 1] = st;
    true
}

fn push_source_pool(rc: ReviewCenter&, src: ReviewSource) -> bool {
    if rc.sources_pool.len >= MAX_SOURCES_POOL { return false; }
    let next_n = rc.sources_pool.len + 1;
    rc.sources_pool.resize(next_n, ReviewSource {});
    rc.sources_pool[next_n - 1] = src;
    true
}

fn append_item_to_pool(rc: ReviewCenter&, it: const ReviewItem&) {
    if rc.items_pool.len >= MAX_ITEMS { return; }

    var slot = ItemSlot {
        id: it.id,
        title: it.title,
        agent: it.agent,
        model: it.model,
        has_app: it.has_app,
        app: it.app,
        kind_label: it.kind_label,
        risk: it.risk,
        confidence: it.confidence,
        waiting_mins: it.waiting_mins,
        has_reasoning: it.has_reasoning,
        reasoning: it.reasoning,
        has_body_label: it.has_body_label,
        body_label: it.body_label,
        format: it.format,
        ..
    };

    // Fields
    slot.field_start = rc.fields_pool.len as i32;
    var fi: i64 = 0;
    while fi < it.fields.len {
        let sp_start = rc.spans_pool.len as i32;
        var sp_cnt: i32 = 0;
        var si: i64 = 0;
        while si < it.fields[fi].spans.len {
            if push_span_pool(rc, it.fields[fi].spans[si]) { sp_cnt += 1; }
            si += 1;
        }
        if push_field_pool(rc, FieldSlot {
            label: it.fields[fi].label,
            span_start: sp_start,
            span_len: sp_cnt,
        }) {
            slot.field_len += 1;
        }
        fi += 1;
    }

    // Body spans
    slot.body_start = rc.spans_pool.len as i32;
    var bi: i64 = 0;
    while bi < it.body.len {
        if push_span_pool(rc, it.body[bi]) { slot.body_len += 1; }
        bi += 1;
    }

    // Files & lines
    slot.file_start = rc.files_pool.len as i32;
    var fli: i64 = 0;
    while fli < it.files.len {
        let ln_start = rc.lines_pool.len as i32;
        var ln_cnt: i32 = 0;
        var li: i64 = 0;
        while li < it.files[fli].lines.len {
            let sp_start = rc.spans_pool.len as i32;
            var sp_cnt: i32 = 0;
            var si: i64 = 0;
            while si < it.files[fli].lines[li].spans.len {
                if push_span_pool(rc, it.files[fli].lines[li].spans[si]) { sp_cnt += 1; }
                si += 1;
            }
            if push_line_pool(rc, DiffLineSlot {
                kind: it.files[fli].lines[li].kind,
                line_no: it.files[fli].lines[li].line_no,
                span_start: sp_start,
                span_len: sp_cnt,
            }) {
                ln_cnt += 1;
            }
            li += 1;
        }
        if push_file_pool(rc, FileSlot {
            path: it.files[fli].path,
            added: it.files[fli].added,
            removed: it.files[fli].removed,
            line_start: ln_start,
            line_len: ln_cnt,
        }) {
            slot.file_len += 1;
        }
        fli += 1;
    }

    // Steps
    slot.step_start = rc.steps_pool.len as i32;
    var sti: i64 = 0;
    while sti < it.steps.len {
        if push_step_pool(rc, it.steps[sti]) { slot.step_len += 1; }
        sti += 1;
    }

    // Sources
    slot.source_start = rc.sources_pool.len as i32;
    var srci: i64 = 0;
    while srci < it.sources.len {
        if push_source_pool(rc, it.sources[srci]) { slot.source_len += 1; }
        srci += 1;
    }

    let next_n = rc.items_pool.len + 1;
    rc.items_pool.resize(next_n, ItemSlot {});
    rc.items_pool[next_n - 1] = slot;
}

fn clear_pools(rc: ReviewCenter&) {
    rc.items_pool.resize(0);
    rc.spans_pool.resize(0);
    rc.fields_pool.resize(0);
    rc.lines_pool.resize(0);
    rc.files_pool.resize(0);
    rc.steps_pool.resize(0);
    rc.sources_pool.resize(0);
}

fn load_default_items_into(rc: ReviewCenter&) {
    clear_pools(rc);
    let it0 = make_default_item_0();
    append_item_to_pool(rc, it0);
    let it1 = make_default_item_1();
    append_item_to_pool(rc, it1);
    let it2 = make_default_item_2();
    append_item_to_pool(rc, it2);
    let it3 = make_default_item_3();
    append_item_to_pool(rc, it3);
    let it4 = make_default_item_4();
    append_item_to_pool(rc, it4);
    let it5 = make_default_item_5();
    append_item_to_pool(rc, it5);
    let it6 = make_default_item_6();
    append_item_to_pool(rc, it6);
    let it7 = make_default_item_7();
    append_item_to_pool(rc, it7);
}

fn slot_collect_flags(rc: const ReviewCenter&, idx: i64) -> ReviewFlag[..16] {
    var out: ReviewFlag[..16] = [];
    if idx < 0 || idx >= rc.items_pool.len { return out; }
    let it = rc.items_pool[idx];

    var fi: i64 = 0;
    while fi < it.field_len {
        let fld = rc.fields_pool[it.field_start + fi];
        var si: i64 = 0;
        while si < fld.span_len {
            let sp = rc.spans_pool[fld.span_start + si];
            if sp.has_note {
                push_flag(out, ReviewFlag {
                    text: sp.text,
                    note: sp.note,
                    has_source: sp.has_source,
                    source: buf96(sp.source),
                });
            }
            si += 1;
        }
        fi += 1;
    }

    var bi: i64 = 0;
    while bi < it.body_len {
        let sp = rc.spans_pool[it.body_start + bi];
        if sp.has_note {
            push_flag(out, ReviewFlag {
                text: sp.text,
                note: sp.note,
                has_source: sp.has_source,
                source: buf96(sp.source),
            });
        }
        bi += 1;
    }

    var fli: i64 = 0;
    while fli < it.file_len {
        let fl = rc.files_pool[it.file_start + fli];
        var li: i64 = 0;
        while li < fl.line_len {
            let ln = rc.lines_pool[fl.line_start + li];
            var si: i64 = 0;
            while si < ln.span_len {
                let sp = rc.spans_pool[ln.span_start + si];
                if sp.has_note {
                    let has_s = sp.has_source || fl.path.len > 0;
                    let src_s = if sp.has_source { buf96(sp.source) } else { fl.path };
                    push_flag(out, ReviewFlag {
                        text: sp.text,
                        note: sp.note,
                        has_source: has_s,
                        source: src_s,
                    });
                }
                si += 1;
            }
            li += 1;
        }
        fli += 1;
    }

    var sti: i64 = 0;
    while sti < it.step_len {
        let st = rc.steps_pool[it.step_start + sti];
        if st.has_flag_note {
            push_flag(out, ReviewFlag {
                text: buf160(st.title),
                note: st.flag_note,
                has_source: st.has_tool,
                source: buf96(st.tool),
            });
        }
        sti += 1;
    }
    out
}

fn slot_flag_count(rc: const ReviewCenter&, idx: i64) -> i64 {
    if idx < 0 || idx >= rc.items_pool.len { return 0; }
    let it = rc.items_pool[idx];
    var cnt: i64 = 0;

    var fi: i64 = 0;
    while fi < it.field_len {
        let fld = rc.fields_pool[it.field_start + fi];
        var si: i64 = 0;
        while si < fld.span_len {
            if rc.spans_pool[fld.span_start + si].has_note { cnt += 1; }
            si += 1;
        }
        fi += 1;
    }
    var bi: i64 = 0;
    while bi < it.body_len {
        if rc.spans_pool[it.body_start + bi].has_note { cnt += 1; }
        bi += 1;
    }
    var fli: i64 = 0;
    while fli < it.file_len {
        let fl = rc.files_pool[it.file_start + fli];
        var li: i64 = 0;
        while li < fl.line_len {
            let ln = rc.lines_pool[fl.line_start + li];
            var si: i64 = 0;
            while si < ln.span_len {
                if rc.spans_pool[ln.span_start + si].has_note { cnt += 1; }
                si += 1;
            }
            li += 1;
        }
        fli += 1;
    }
    var sti: i64 = 0;
    while sti < it.step_len {
        if rc.steps_pool[it.step_start + sti].has_flag_note { cnt += 1; }
        sti += 1;
    }
    cnt
}

fn slot_editable_seed(rc: const ReviewCenter&, idx: i64) -> u8[..256] {
    var out: u8[..256] = [];
    if idx < 0 || idx >= rc.items_pool.len { return out; }
    let it = rc.items_pool[idx];

    if it.body_len > 0 {
        var bi: i64 = 0;
        while bi < it.body_len {
            append_clipped256(out, rc.spans_pool[it.body_start + bi].text);
            bi += 1;
        }
        return out;
    }
    if it.field_len > 0 {
        var fi: i64 = 0;
        while fi < it.field_len {
            if fi > 0 { append_clipped256(out, "\n"); }
            let fld = rc.fields_pool[it.field_start + fi];
            append_clipped256(out, fld.label);
            append_clipped256(out, ": ");
            var si: i64 = 0;
            while si < fld.span_len {
                append_clipped256(out, rc.spans_pool[fld.span_start + si].text);
                si += 1;
            }
            fi += 1;
        }
        return out;
    }
    if it.file_len > 0 {
        let fl = rc.files_pool[it.file_start];
        var emitted = false;
        var li: i64 = 0;
        while li < fl.line_len {
            let ln = rc.lines_pool[fl.line_start + li];
            if ln.kind != ReviewDiffKind.Del {
                if emitted { append_clipped256(out, "\n"); }
                emitted = true;
                var si: i64 = 0;
                while si < ln.span_len {
                    append_clipped256(out, rc.spans_pool[ln.span_start + si].text);
                    si += 1;
                }
            }
            li += 1;
        }
        return out;
    }
    if it.has_reasoning {
        return buf256(it.reasoning);
    }
    buf256(it.title)
}

fn push_event(rc: ReviewCenter&, ev: ReviewCenterEvent) {
    if rc.events.len < MAX_EVENTS {
        let next_n = rc.events.len + 1;
        rc.events.resize(next_n, ReviewCenterEvent.FilterChanged { filter: ReviewFilter.All });
        rc.events[next_n - 1] = ev;
    }
}

// --- Constructors & Builders (1:1 with review_center.rs L654-774) ---

fn new(id: const u8[:] = "review-center") -> ReviewCenter {
    let sid = buf48(if id.len > 0 { id } else { "review-center" });
    let base = center_base_eid(sid);

    var ed = kui::editor_new("review-center-editor", kui::InputMode.Multi, "Refine proposal before approving…");
    ed.id = inline_editor_eid(base);

    var rc = ReviewCenter {
        id_buf: sid,
        has_title: false,
        title: [],
        base_reviewed: 24,
        sla_mins: 30,
        low_confidence: 0.70,
        order: ReviewOrder.Risk,
        filter: ReviewFilter.All,
        has_selected_id: false,
        selected_id: [],
        has_active_flag: false,
        active_flag_idx: 0,
        last_note_item_idx: -1,
        last_note_flag_idx: 0,
        last_hovered_flag_eid: 0,
        reject_picker_open: false,
        editing: false,
        editor: ed,
        editor_focused: false,
        ghost: StampGhost {},
        approve_clock: kui_ui::phase_clock_new(),
        card_clock: kui_ui::phase_clock_new(),
        card_slide: kui_ui::slide_new(0.0),
        card_dir: 1.0,
        loading: false,
        empty: false,
        measured_width: 780.0,
        started_at: -1.0,
        has_toast: false,
        toast_msg: [],
        toast_timer: kui::ProToastTimer {},
        ..
    };

    rc.reasons.resize(4, ReasonSlot {});
    rc.reasons[0] = ReasonSlot { text: buf64("Wrong info") };
    rc.reasons[1] = ReasonSlot { text: buf64("Tone") };
    rc.reasons[2] = ReasonSlot { text: buf64("Not allowed") };
    rc.reasons[3] = ReasonSlot { text: buf64("Other") };

    load_default_items_into(rc);
    if rc.items_pool.len > 0 {
        rc.has_selected_id = true;
        rc.selected_id = rc.items_pool[0].id;
    }
    sync_default_flag(rc);
    rc
}

fn with_title(rc: ReviewCenter, title: const u8[:]) -> ReviewCenter {
    var out = rc;
    out.has_title = title.len > 0;
    out.title = buf64(title);
    out
}

fn with_items(rc: ReviewCenter, items: const ReviewItem[:]) -> ReviewCenter {
    var out = rc;
    clear_pools(out);
    out.decided.resize(0);
    out.skipped_ids.resize(0);
    out.edited_overrides.resize(0);
    out.ghost.active = false;
    out.editing = false;
    out.editor_focused = false;
    out.reject_picker_open = false;

    let n = min(items.len, MAX_ITEMS);
    var idx: i64 = 0;
    while idx < n {
        append_item_to_pool(out, items[idx]);
        idx += 1;
    }
    let vis = visible_indices(out);
    if vis.len > 0 {
        out.has_selected_id = true;
        out.selected_id = out.items_pool[vis[0]].id;
    } else {
        out.has_selected_id = false;
        out.selected_id.resize(0);
    }
    sync_default_flag(out);
    out
}

fn with_reviewed(rc: ReviewCenter, reviewed: i64) -> ReviewCenter {
    var out = rc;
    out.base_reviewed = max(0, reviewed);
    out
}

fn with_sla_mins(rc: ReviewCenter, sla_mins: i64) -> ReviewCenter {
    var out = rc;
    out.sla_mins = max(1, sla_mins);
    out
}

fn with_low_confidence(rc: ReviewCenter, cutoff: f32) -> ReviewCenter {
    var out = rc;
    out.low_confidence = clamp(cutoff, 0.05, 0.99);
    out
}

fn with_order(rc: ReviewCenter, order: ReviewOrder) -> ReviewCenter {
    var out = rc;
    out.order = order;
    let vis = visible_indices(out);
    if vis.len > 0 {
        out.has_selected_id = true;
        out.selected_id = out.items_pool[vis[0]].id;
    } else {
        out.has_selected_id = false;
        out.selected_id.resize(0);
    }
    sync_default_flag(out);
    out
}

fn with_default_filter(rc: ReviewCenter, flt: ReviewFilter) -> ReviewCenter {
    var out = rc;
    out.filter = flt;
    let vis = visible_indices(out);
    if vis.len > 0 {
        out.has_selected_id = true;
        out.selected_id = out.items_pool[vis[0]].id;
    } else {
        out.has_selected_id = false;
        out.selected_id.resize(0);
    }
    sync_default_flag(out);
    out
}

fn with_reasons(rc: ReviewCenter, reasons: const (const u8[:])[:]) -> ReviewCenter {
    var out = rc;
    if reasons.len > 0 {
        let n = min(reasons.len, MAX_REASONS);
        out.reasons.resize(n, ReasonSlot {});
        var idx: i64 = 0;
        while idx < n {
            out.reasons[idx] = ReasonSlot { text: buf64(reasons[idx]) };
            idx += 1;
        }
    }
    out
}

fn with_loading(rc: ReviewCenter, loading: bool) -> ReviewCenter {
    var out = rc;
    out.loading = loading;
    out
}

fn with_empty(rc: ReviewCenter, empty: bool) -> ReviewCenter {
    var out = rc;
    out.empty = empty;
    out
}

// --- Public Queries & Queue Ordering (1:1 with review_center.rs L776-870) ---

fn id(rc: const ReviewCenter&) -> const u8[:] { rc.id_buf }
fn filter(rc: const ReviewCenter&) -> ReviewFilter { rc.filter }
fn order(rc: const ReviewCenter&) -> ReviewOrder { rc.order }
fn reviewed_count(rc: const ReviewCenter&) -> i64 { rc.base_reviewed + rc.decided.len }
fn decided_count(rc: const ReviewCenter&) -> i64 { rc.decided.len }
fn item_count(rc: const ReviewCenter&) -> i64 { rc.items_pool.len }
fn is_editing(rc: const ReviewCenter&) -> bool { rc.editing }
fn is_reject_picker_open(rc: const ReviewCenter&) -> bool { rc.reject_picker_open }
fn active_flag_index(rc: const ReviewCenter&) -> i64 {
    if rc.has_active_flag { rc.active_flag_idx } else { -1 }
}
fn selected_id(rc: const ReviewCenter&) -> const u8[:] {
    if rc.has_selected_id { rc.selected_id } else { "" }
}
fn events(rc: const ReviewCenter&) -> const ReviewCenterEvent[:] { rc.events }
fn clear_events(rc: ReviewCenter&) { rc.events.resize(0); }

fn is_decided(rc: const ReviewCenter&, item_id: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < rc.decided.len {
        if bytes_eq(rc.decided[idx].id, item_id) { return true; }
        idx += 1;
    }
    false
}

fn is_skipped(rc: const ReviewCenter&, item_id: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < rc.skipped_ids.len {
        if bytes_eq(rc.skipped_ids[idx].id, item_id) { return true; }
        idx += 1;
    }
    false
}

fn waiting_count(rc: const ReviewCenter&) -> i64 {
    var cnt: i64 = 0;
    var idx: i64 = 0;
    while idx < rc.items_pool.len {
        if !is_decided(rc, rc.items_pool[idx].id) { cnt += 1; }
        idx += 1;
    }
    cnt
}

fn is_unsure_slot(rc: const ReviewCenter&, idx: i64) -> bool {
    if idx < 0 || idx >= rc.items_pool.len { return false; }
    rc.items_pool[idx].confidence < rc.low_confidence || slot_flag_count(rc, idx) > 0
}

fn comes_before(rc: const ReviewCenter&, a: i64, b: i64) -> bool {
    let ia = rc.items_pool[a];
    let ib = rc.items_pool[b];
    match rc.order {
        Risk => {
            let ra = risk_rank(ia.risk);
            let rb = risk_rank(ib.risk);
            if ra != rb { return ra < rb; }
            ia.waiting_mins > ib.waiting_mins
        },
        Oldest => {
            ia.waiting_mins > ib.waiting_mins
        },
        Given => false,
    }
}

fn sorted_undecided_indices(rc: const ReviewCenter&) -> i64[..16] {
    var out: i64[..16] = [];
    var idx: i64 = 0;
    while idx < rc.items_pool.len {
        if !is_decided(rc, rc.items_pool[idx].id) {
            out.push(idx);
        }
        idx += 1;
    }
    if rc.order != ReviewOrder.Given {
        // Stable insertion sort preserving original order on ties
        var i: i64 = 1;
        while i < out.len {
            let key = out[i];
            var j = i;
            while j > 0 && comes_before(rc, key, out[j - 1]) {
                out[j] = out[j - 1];
                j -= 1;
            }
            out[j] = key;
            i += 1;
        }
    }
    out
}

fn visible_indices(rc: const ReviewCenter&) -> i64[..16] {
    let sorted = sorted_undecided_indices(rc);
    var out: i64[..16] = [];
    var i: i64 = 0;
    while i < sorted.len {
        let idx = sorted[i];
        let keep = match rc.filter {
            All => true,
            HighRisk => rc.items_pool[idx].risk == ReviewRisk.High,
            Unsure => is_unsure_slot(rc, idx),
        };
        if keep { out.push(idx); }
        i += 1;
    }
    out
}

fn current_item_index(rc: const ReviewCenter&) -> i64 {
    let vis = visible_indices(rc);
    if vis.len == 0 { return -1; }
    if rc.has_selected_id {
        var i: i64 = 0;
        while i < vis.len {
            if bytes_eq(rc.items_pool[vis[i]].id, rc.selected_id) {
                return vis[i];
            }
            i += 1;
        }
    }
    vis[0]
}

fn edited_text_for(rc: const ReviewCenter&, item_id: const u8[:]) -> u8[..256], bool {
    var idx: i64 = 0;
    while idx < rc.edited_overrides.len {
        if bytes_eq(rc.edited_overrides[idx].id, item_id) {
            return rc.edited_overrides[idx].text, true;
        }
        idx += 1;
    }
    return [], false;
}

fn set_edited_override(rc: ReviewCenter&, item_id: const u8[:], text: const u8[:]) {
    var idx: i64 = 0;
    while idx < rc.edited_overrides.len {
        if bytes_eq(rc.edited_overrides[idx].id, item_id) {
            rc.edited_overrides[idx].text = buf256(text);
            return;
        }
        idx += 1;
    }
    if rc.edited_overrides.len < MAX_OVERRIDES {
        let next_n = rc.edited_overrides.len + 1;
        rc.edited_overrides.resize(next_n, EditedOverride {});
        rc.edited_overrides[next_n - 1] = EditedOverride {
            id: buf48(item_id),
            text: buf256(text),
        };
    }
}

fn remove_edited_override(rc: ReviewCenter&, item_id: const u8[:]) {
    var write_i: i64 = 0;
    var read_i: i64 = 0;
    while read_i < rc.edited_overrides.len {
        if !bytes_eq(rc.edited_overrides[read_i].id, item_id) {
            if write_i != read_i {
                rc.edited_overrides[write_i] = rc.edited_overrides[read_i];
            }
            write_i += 1;
        }
        read_i += 1;
    }
    rc.edited_overrides.resize(write_i, EditedOverride {});
}

fn remove_skipped_id(rc: ReviewCenter&, item_id: const u8[:]) {
    var write_i: i64 = 0;
    var read_i: i64 = 0;
    while read_i < rc.skipped_ids.len {
        if !bytes_eq(rc.skipped_ids[read_i].id, item_id) {
            if write_i != read_i {
                rc.skipped_ids[write_i] = rc.skipped_ids[read_i];
            }
            write_i += 1;
        }
        read_i += 1;
    }
    rc.skipped_ids.resize(write_i, SkippedSlot {});
}

fn sync_default_flag(rc: ReviewCenter&) {
    let cur_idx = current_item_index(rc);
    if cur_idx >= 0 && slot_flag_count(rc, cur_idx) > 0 {
        rc.has_active_flag = true;
        rc.active_flag_idx = 0;
    } else {
        rc.has_active_flag = false;
        rc.active_flag_idx = 0;
    }
}

// --- State Mutation Actions (1:1 with review_center.rs L872-1172) ---

fn set_filter_internal(rc: ReviewCenter&, next: ReviewFilter, rm: bool) {
    if rc.filter == next { return; }
    rc.filter = next;
    rc.editing = false;
    rc.editor_focused = false;
    rc.reject_picker_open = false;

    let vis = visible_indices(rc);
    var found = false;
    if rc.has_selected_id {
        var i: i64 = 0;
        while i < vis.len {
            if bytes_eq(rc.items_pool[vis[i]].id, rc.selected_id) {
                found = true;
                break;
            }
            i += 1;
        }
    }
    if !found {
        if vis.len > 0 {
            rc.has_selected_id = true;
            rc.selected_id = rc.items_pool[vis[0]].id;
        } else {
            rc.has_selected_id = false;
            rc.selected_id.resize(0);
        }
    }
    sync_default_flag(rc);
    rc.card_dir = 1.0;
    rc.card_slide.reset(12.0);
    rc.card_slide.duration(0.0, 0.28, rm);
    rc.card_clock.restart(rm);
    push_event(rc, ReviewCenterEvent.FilterChanged { filter: next });
}

fn set_filter(rc: ReviewCenter&, next: ReviewFilter) {
    set_filter_internal(rc, next, kui::disabled_motion());
}

fn select_item_internal(rc: ReviewCenter&, item_id: const u8[:], dir: f32, rm: bool) {
    if rc.has_selected_id && bytes_eq(rc.selected_id, item_id) { return; }
    rc.has_selected_id = true;
    rc.selected_id = buf48(item_id);
    rc.editing = false;
    rc.editor_focused = false;
    rc.reject_picker_open = false;
    sync_default_flag(rc);
    rc.card_dir = dir;
    rc.card_slide.reset(12.0 * dir);
    rc.card_slide.duration(0.0, 0.26, rm);
    rc.card_clock.restart(rm);
    push_event(rc, ReviewCenterEvent.Selected { id: buf48(item_id) });
}

fn select_item(rc: ReviewCenter&, item_id: const u8[:], dir: f32 = 1.0) {
    select_item_internal(rc, item_id, dir, kui::disabled_motion());
}

fn step_selection_internal(rc: ReviewCenter&, delta: i64, rm: bool) {
    let vis = visible_indices(rc);
    if vis.len == 0 { return; }
    let cur_idx = current_item_index(rc);
    var cur_pos: i64 = 0;
    var i: i64 = 0;
    while i < vis.len {
        if vis[i] == cur_idx { cur_pos = i; break; }
        i += 1;
    }
    let next_pos = if delta >= 0 {
        min(cur_pos + 1, vis.len - 1)
    } else {
        max(0, cur_pos - 1)
    };
    if next_pos != cur_pos {
        let next_id = rc.items_pool[vis[next_pos]].id;
        select_item_internal(rc, next_id, if delta >= 0 { 1.0 } else { -1.0 }, rm);
    }
}

fn open_inline_editor(rc: ReviewCenter&, ui: kui_ui::Ui&, base: u64, zh: bool) {
    let cur_idx = current_item_index(rc);
    if cur_idx < 0 { return; }
    let item_id = rc.items_pool[cur_idx].id;
    let existing_ed, has_ed = edited_text_for(rc, item_id);
    let seed = if has_ed { existing_ed } else { slot_editable_seed(rc, cur_idx) };

    rc.editor.id = inline_editor_eid(base);
    rc.editor.mode = kui::InputMode.Multi;
    rc.editor.placeholder = tr_zh(zh, "Refine proposal before approving…", "在批准前微调提案内容…");
    rc.editor.disabled = false;
    rc.editor.read_only = false;
    kui::set_text(rc.editor, seed);

    rc.editing = true;
    rc.editor_focused = true;
    rc.reject_picker_open = false;
    ui.set_focus(rc.editor.id, true);
}

fn commit_decision_internal(
    rc: ReviewCenter&,
    decision: ReviewDecisionKind,
    has_reason: bool,
    reason: const u8[:],
    has_edited: bool,
    edited_text: const u8[:],
    rm: bool,
) {
    let vis = visible_indices(rc);
    let cur_idx = current_item_index(rc);
    if cur_idx < 0 { return; }

    var cur_pos: i64 = 0;
    var vi: i64 = 0;
    while vi < vis.len {
        if vis[vi] == cur_idx { cur_pos = vi; break; }
        vi += 1;
    }

    let item_id = rc.items_pool[cur_idx].id;
    let item_title = rc.items_pool[cur_idx].title;
    let prev_edit, has_prev_edit = edited_text_for(rc, item_id);

    if has_edited {
        set_edited_override(rc, item_id, edited_text);
    }

    // Retain position in queue: advance to cur_pos + 1, else step back to cur_pos - 1 (L1052-1055)
    var has_next = false;
    var next_id: u8[..48] = [];
    if cur_pos + 1 < vis.len {
        has_next = true;
        next_id = rc.items_pool[vis[cur_pos + 1]].id;
    } else if cur_pos > 0 {
        has_next = true;
        next_id = rc.items_pool[vis[cur_pos - 1]].id;
    }

    let now = kui_ui::now_secs();
    rc.ghost = StampGhost {
        active: true,
        item_idx: cur_idx,
        decision: decision,
        has_reason: has_reason && reason.len > 0,
        reason: buf64(reason),
        started_at: now,
    };
    if decision == ReviewDecisionKind.Approved {
        rc.approve_clock.restart(rm);
    }

    if rc.decided.len < MAX_DECIDED {
        let next_n = rc.decided.len + 1;
        rc.decided.resize(next_n, DecidedRecord {});
        rc.decided[next_n - 1] = DecidedRecord {
            id: item_id,
            title: item_title,
            decision: decision,
            has_reason: has_reason && reason.len > 0,
            reason: buf64(reason),
            has_prev_edit: has_prev_edit,
            prev_edit: prev_edit,
            decided_at: now,
        };
    }

    remove_skipped_id(rc, item_id);

    rc.has_selected_id = has_next;
    rc.selected_id = next_id;
    rc.editing = false;
    rc.editor_focused = false;
    rc.reject_picker_open = false;
    sync_default_flag(rc);

    rc.card_dir = 1.0;
    rc.card_slide.reset(14.0);
    rc.card_slide.duration(0.0, 0.30, rm);
    rc.card_clock.restart(rm);

    push_event(rc, ReviewCenterEvent.Decided {
        id: item_id,
        result: ReviewDecisionResult {
            decision: decision,
            has_reason: has_reason && reason.len > 0,
            reason: buf64(reason),
            has_edited_text: has_edited,
            edited_text: buf256(edited_text),
        },
    });
}

fn save_edit_and_approve(rc: ReviewCenter&, ui: kui_ui::Ui&, base: u64, rm: bool) {
    let draft = trim_buf256(rc.editor.value);
    rc.editing = false;
    rc.editor_focused = false;
    ui.set_focus(base, true);
    commit_decision_internal(
        rc,
        ReviewDecisionKind.Approved,
        false,
        "",
        draft.len > 0,
        draft,
        rm,
    );
}

fn approve_current_internal(rc: ReviewCenter&, rm: bool) {
    let cur_idx = current_item_index(rc);
    if cur_idx < 0 { return; }
    let existing_ed, has_ed = edited_text_for(rc, rc.items_pool[cur_idx].id);
    commit_decision_internal(rc, ReviewDecisionKind.Approved, false, "", has_ed, existing_ed, rm);
}

fn approve_current(rc: ReviewCenter&) {
    approve_current_internal(rc, kui::disabled_motion());
}

fn reject_current_internal(rc: ReviewCenter&, reason: const u8[:], rm: bool) {
    commit_decision_internal(rc, ReviewDecisionKind.Rejected, reason.len > 0, reason, false, "", rm);
}

fn reject_current(rc: ReviewCenter&, reason: const u8[:] = "") {
    reject_current_internal(rc, reason, kui::disabled_motion());
}

fn skip_current_internal(rc: ReviewCenter&, rm: bool, zh: bool) {
    let vis = visible_indices(rc);
    let cur_idx = current_item_index(rc);
    if cur_idx < 0 { return; }
    let item_id = rc.items_pool[cur_idx].id;

    if !is_skipped(rc, item_id) && rc.skipped_ids.len < MAX_SKIPPED {
        let next_n = rc.skipped_ids.len + 1;
        rc.skipped_ids.resize(next_n, SkippedSlot {});
        rc.skipped_ids[next_n - 1] = SkippedSlot { id: item_id };
    }

    if vis.len > 1 {
        var cur_pos: i64 = 0;
        var vi: i64 = 0;
        while vi < vis.len {
            if vis[vi] == cur_idx { cur_pos = vi; break; }
            vi += 1;
        }
        let next_pos = (cur_pos + 1) % vis.len;
        rc.has_selected_id = true;
        rc.selected_id = rc.items_pool[vis[next_pos]].id;
    }

    rc.editing = false;
    rc.editor_focused = false;
    rc.reject_picker_open = false;
    sync_default_flag(rc);

    rc.card_dir = 1.0;
    rc.card_slide.reset(14.0);
    rc.card_slide.duration(0.0, 0.30, rm);
    rc.card_clock.restart(rm);

    let now = kui_ui::now_secs();
    rc.has_toast = true;
    rc.toast_msg = buf96(tr_zh(zh, "Skipped for later review", "已跳过，稍后复核"));
    rc.toast_timer = kui::ProToastTimer {
        started: now,
        paused: 0.0,
        hover_start: -1.0,
    };

    push_event(rc, ReviewCenterEvent.Skipped { id: item_id });
}

fn skip_current(rc: ReviewCenter&) {
    skip_current_internal(rc, kui::disabled_motion(), kui::ui_language() == kui::UiLanguage.Chinese);
}

fn undo_last_internal(rc: ReviewCenter&, rm: bool) {
    if rc.decided.len == 0 { return; }
    let last = rc.decided[rc.decided.len - 1];
    rc.decided.resize(rc.decided.len - 1, DecidedRecord {});

    if last.has_prev_edit {
        set_edited_override(rc, last.id, last.prev_edit);
    } else {
        remove_edited_override(rc, last.id);
    }

    rc.ghost.active = false;
    rc.has_selected_id = true;
    rc.selected_id = last.id;
    rc.editing = false;
    rc.editor_focused = false;
    rc.reject_picker_open = false;
    sync_default_flag(rc);

    rc.card_dir = -1.0;
    rc.card_slide.reset(-12.0);
    rc.card_slide.duration(0.0, 0.28, rm);
    rc.card_clock.restart(rm);

    push_event(rc, ReviewCenterEvent.Undone {
        id: last.id,
        decision: last.decision,
    });
}

fn undo_last(rc: ReviewCenter&) {
    undo_last_internal(rc, kui::disabled_motion());
}

fn cycle_flag(rc: ReviewCenter&) {
    let cur_idx = current_item_index(rc);
    if cur_idx < 0 { return; }
    let count = slot_flag_count(rc, cur_idx);
    if count == 0 {
        rc.has_active_flag = false;
        rc.active_flag_idx = 0;
        return;
    }
    if rc.has_active_flag {
        if rc.active_flag_idx + 1 < count {
            rc.active_flag_idx += 1;
        } else {
            rc.has_active_flag = false;
            rc.active_flag_idx = 0;
        }
    } else {
        rc.has_active_flag = true;
        rc.active_flag_idx = 0;
    }
}

// --- Focus Scoping & Interaction Handling (Clicks, Hovers, Editor, Keyboard Shortcuts) ---

fn is_center_focused(ui: const kui_ui::Ui&, base: u64, rc: const ReviewCenter&) -> bool {
    let foc = ui.focused_eid;
    if foc == 0 { return false; }
    if foc == base
        || foc == flt_tab_eid(base, ReviewFilter.All)
        || foc == flt_tab_eid(base, ReviewFilter.HighRisk)
        || foc == flt_tab_eid(base, ReviewFilter.Unsure)
        || foc == inline_editor_eid(base)
        || foc == cycle_flag_btn_eid(base)
        || foc == save_approve_btn_eid(base)
        || foc == cancel_edit_btn_eid(base)
        || foc == cancel_reject_btn_eid(base)
        || foc == act_approve_eid(base)
        || foc == act_edit_eid(base)
        || foc == act_reject_eid(base)
        || foc == act_skip_eid(base)
        || foc == nav_prev_eid(base)
        || foc == nav_next_eid(base)
        || foc == undo_last_btn_eid(base)
        || foc == queue_scroll_eid(base)
        || foc == stage_scroll_eid(base)
    {
        return true;
    }
    var i: i64 = 0;
    while i < rc.items_pool.len {
        if foc == qrow_eid(base, rc.items_pool[i].id) { return true; }
        i += 1;
    }
    var ri: i64 = 0;
    while ri < 4 {
        if foc == reason_btn_eid(base, ri) { return true; }
        ri += 1;
    }
    var fi: i64 = 0;
    while fi < MAX_FLAGS_PER_ITEM {
        if foc == flag_span_eid(base, fi) { return true; }
        fi += 1;
    }
    var si: i64 = 0;
    while si < 8 {
        if foc == plan_step_eid(base, si) { return true; }
        si += 1;
    }
    false
}

fn handle_flag_hover_and_click(rc: ReviewCenter&, ui: kui_ui::Ui&, base: u64) -> bool {
    let cur_idx = current_item_index(rc);
    if cur_idx < 0 || rc.editing {
        rc.last_hovered_flag_eid = 0;
        return false;
    }
    let it = rc.items_pool[cur_idx];
    let total_flags = slot_flag_count(rc, cur_idx);

    var cur_hov_eid: u64 = 0;
    var cur_hov_flag: i64 = -1;
    var clicked_flag: i64 = -1;

    // 1. Check inline flagged spans (fields + body + files)
    var fi: i64 = 0;
    while fi < total_flags {
        let se = flag_span_eid(base, fi);
        if ui.was_clicked(se) { clicked_flag = fi; }
        if ui.is_hovered(se) {
            cur_hov_eid = se;
            cur_hov_flag = fi;
        }
        fi += 1;
    }

    // 2. Check flagged plan steps (steps follow fields+body+files in flag order)
    var step_flag_cursor: i64 = 0;
    var fld_i: i64 = 0;
    while fld_i < it.field_len {
        let fld = rc.fields_pool[it.field_start + fld_i];
        var si: i64 = 0;
        while si < fld.span_len {
            if rc.spans_pool[fld.span_start + si].has_note { step_flag_cursor += 1; }
            si += 1;
        }
        fld_i += 1;
    }
    var bi: i64 = 0;
    while bi < it.body_len {
        if rc.spans_pool[it.body_start + bi].has_note { step_flag_cursor += 1; }
        bi += 1;
    }
    var fli: i64 = 0;
    while fli < it.file_len {
        let fl = rc.files_pool[it.file_start + fli];
        var li: i64 = 0;
        while li < fl.line_len {
            let ln = rc.lines_pool[fl.line_start + li];
            var si: i64 = 0;
            while si < ln.span_len {
                if rc.spans_pool[ln.span_start + si].has_note { step_flag_cursor += 1; }
                si += 1;
            }
            li += 1;
        }
        fli += 1;
    }
    var sti: i64 = 0;
    while sti < it.step_len {
        if rc.steps_pool[it.step_start + sti].has_flag_note {
            let pe = plan_step_eid(base, sti);
            if ui.was_clicked(pe) { clicked_flag = step_flag_cursor; }
            if ui.is_hovered(pe) {
                cur_hov_eid = pe;
                cur_hov_flag = step_flag_cursor;
            }
            step_flag_cursor += 1;
        }
        sti += 1;
    }

    // Mouse-enter hover preview (matches GPUI on_hover inside edge, does NOT fight click toggle)
    if cur_hov_eid != 0 && cur_hov_eid != rc.last_hovered_flag_eid && cur_hov_flag >= 0 {
        rc.has_active_flag = true;
        rc.active_flag_idx = cur_hov_flag;
    }
    rc.last_hovered_flag_eid = cur_hov_eid;

    if clicked_flag >= 0 {
        if rc.has_active_flag && rc.active_flag_idx == clicked_flag {
            rc.has_active_flag = false;
            rc.active_flag_idx = 0;
        } else {
            rc.has_active_flag = true;
            rc.active_flag_idx = clicked_flag;
        }
        return true;
    }
    false
}

fn handle_interactions(rc: ReviewCenter&, ui: kui_ui::Ui&, base: u64, rm: bool, zh: bool) {
    // 1. Filter tabs
    if ui.was_clicked(flt_tab_eid(base, ReviewFilter.All)) {
        set_filter_internal(rc, ReviewFilter.All, rm);
        return;
    }
    if ui.was_clicked(flt_tab_eid(base, ReviewFilter.HighRisk)) {
        set_filter_internal(rc, ReviewFilter.HighRisk, rm);
        return;
    }
    if ui.was_clicked(flt_tab_eid(base, ReviewFilter.Unsure)) {
        set_filter_internal(rc, ReviewFilter.Unsure, rm);
        return;
    }

    // 2. Queue row clicks
    let vis = visible_indices(rc);
    var vi: i64 = 0;
    while vi < vis.len {
        let idx = vis[vi];
        let item_id = rc.items_pool[idx].id;
        if ui.was_clicked(qrow_eid(base, item_id)) {
            select_item_internal(rc, item_id, 1.0, rm);
            return;
        }
        vi += 1;
    }

    // 3. Undo chip click (works in any mode)
    if rc.decided.len > 0 && ui.was_clicked(undo_last_btn_eid(base)) {
        undo_last_internal(rc, rm);
        return;
    }

    // 4. Inline editing mode: buttons + real `kui::Editor` input
    if rc.editing {
        if ui.was_clicked(save_approve_btn_eid(base)) {
            save_edit_and_approve(rc, ui, base, rm);
            return;
        }
        if ui.was_clicked(cancel_edit_btn_eid(base)) {
            rc.editing = false;
            rc.editor_focused = false;
            ui.set_focus(base, true);
            return;
        }
        rc.editor.id = inline_editor_eid(base);
        rc.editor_focused = ui.is_focused(rc.editor.id);

        let edit_ev = kui::edit_input(rc.editor, ui, false, true);
        match edit_ev {
            Submitted => {
                save_edit_and_approve(rc, ui, base, rm);
                return;
            },
            Cancelled => {
                rc.editing = false;
                rc.editor_focused = false;
                ui.set_focus(base, true);
                return;
            },
            Changed => {
                return;
            },
            _ => {},
        }

        // Also handle Cmd+Enter / Esc even if focus momentarily shifted inside the ReviewCenter
        if is_center_focused(ui, base, rc) {
            var ev_i: i64 = 0;
            while ev_i < ui.events.len {
                let ev = ui.events[ev_i];
                if ev.kind == kui_ui::UiEventKind.KeyDown {
                    let kn = ui.event_key_name(ev);
                    let cmd = ev.meta || ev.ctrl;
                    if cmd && key_is_return(kn) {
                        save_edit_and_approve(rc, ui, base, rm);
                        return;
                    }
                    if key_is_escape(kn) {
                        rc.editing = false;
                        rc.editor_focused = false;
                        ui.set_focus(base, true);
                        return;
                    }
                }
                ev_i += 1;
            }
        }
        // Never allow single-key shortcuts while inline editing
        return;
    }

    let has_cur = current_item_index(rc) >= 0;

    // 5. Reject reason picker mode clicks
    if rc.reject_picker_open && has_cur {
        let r_cap = min(rc.reasons.len, 4);
        var ri: i64 = 0;
        while ri < r_cap {
            if ui.was_clicked(reason_btn_eid(base, ri)) {
                let r_txt = rc.reasons[ri].text;
                reject_current_internal(rc, r_txt, rm);
                return;
            }
            ri += 1;
        }
        if ui.was_clicked(cancel_reject_btn_eid(base)) {
            rc.reject_picker_open = false;
            return;
        }
    } else {
        // 6. Primary action bar clicks
        if has_cur && ui.was_clicked(act_approve_eid(base)) {
            approve_current_internal(rc, rm);
            return;
        }
        if has_cur && ui.was_clicked(act_edit_eid(base)) {
            open_inline_editor(rc, ui, base, zh);
            return;
        }
        if has_cur && ui.was_clicked(act_reject_eid(base)) {
            rc.reject_picker_open = true;
            return;
        }
        if has_cur && ui.was_clicked(act_skip_eid(base)) {
            skip_current_internal(rc, rm, zh);
            return;
        }
        if vis.len > 1 && ui.was_clicked(nav_prev_eid(base)) {
            step_selection_internal(rc, -1, rm);
            return;
        }
        if vis.len > 1 && ui.was_clicked(nav_next_eid(base)) {
            step_selection_internal(rc, 1, rm);
            return;
        }
    }

    // 7. Flag counter button & inline flagged spans / plan steps hover+click
    if has_cur && ui.was_clicked(cycle_flag_btn_eid(base)) {
        cycle_flag(rc);
        return;
    }
    if handle_flag_hover_and_click(rc, ui, base) {
        return;
    }

    // 8. Full keyboard shortcuts when ReviewCenter (or any child control) has focus (L1174-1239)
    if !is_center_focused(ui, base, rc) { return; }

    var ev_i: i64 = 0;
    while ev_i < ui.events.len {
        let ev = ui.events[ev_i];
        if ev.kind == kui_ui::UiEventKind.KeyDown {
            let kn = ui.event_key_name(ev);
            let cmd = ev.meta || ev.ctrl;

            if cmd && key_is_z(kn) {
                undo_last_internal(rc, rm);
                return;
            }
            if cmd || ev.alt {
                ev_i += 1;
                continue;
            }

            if rc.reject_picker_open {
                let d_idx = key_reason_digit(kn);
                if d_idx >= 0 {
                    if d_idx < rc.reasons.len {
                        let r_txt = rc.reasons[d_idx].text;
                        reject_current_internal(rc, r_txt, rm);
                    } else {
                        reject_current_internal(rc, "", rm);
                    }
                    return;
                }
                if key_is_escape(kn) {
                    rc.reject_picker_open = false;
                    return;
                }
            }

            if key_is_a(kn) {
                approve_current_internal(rc, rm);
                return;
            }
            if key_is_e(kn) {
                open_inline_editor(rc, ui, base, zh);
                return;
            }
            if key_is_r(kn) {
                if current_item_index(rc) >= 0 {
                    rc.reject_picker_open = !rc.reject_picker_open;
                }
                return;
            }
            if key_is_s(kn) {
                skip_current_internal(rc, rm, zh);
                return;
            }
            if key_is_j(kn) || key_is_down(kn) || key_is_right(kn) {
                step_selection_internal(rc, 1, rm);
                return;
            }
            if key_is_k(kn) || key_is_up(kn) || key_is_left(kn) {
                step_selection_internal(rc, -1, rm);
                return;
            }
            if key_is_f(kn) {
                cycle_flag(rc);
                return;
            }
            if key_is_z(kn) {
                undo_last_internal(rc, rm);
                return;
            }
            if key_is_escape(kn) {
                if rc.reject_picker_open {
                    rc.reject_picker_open = false;
                } else if rc.has_active_flag {
                    rc.has_active_flag = false;
                    rc.active_flag_idx = 0;
                }
                return;
            }
        }
        ev_i += 1;
    }
}

// --- Tactile Shell & Micro-Components (1:1 with pro_tactile / pro_btn / render_kbd) ---

struct RcTactileSpec {
    eid: u64 = 0,
    aria: const u8[:] = "",
    radius: f32 = 6.0,
    rest_bg: kgpui::Hsla = kgpui::Hsla { .. },
    hover_bg: kgpui::Hsla = kgpui::Hsla { .. },
    border: kgpui::Hsla = kgpui::Hsla { .. },
    hover_border: kgpui::Hsla = kgpui::Hsla { .. },
    selected_flag: bool = false,
    with_shadow_xs: bool = false,
    full_w: bool = false,
}

fn render_tactile_shell(
    ui: kui_ui::Ui&,
    spec: RcTactileSpec,
    inner: kui_ui::El,
    p: kui::ProPalette,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(spec.eid, "rc-tac-hov"), ui.is_hovered(spec.eid));
    let down = kui::pro_snappy(ui, eid_key(spec.eid, "rc-tac-prs"), ui.control_pressed(spec.eid));
    let face_bg = kui::pro_mix_color(spec.rest_bg, spec.hover_bg, hov);
    let face_bdr = kui::pro_mix_color(spec.border, spec.hover_border, hov);

    let b = ui.bounds_of(spec.eid);
    let bw = if b.size.width > 1.0 { b.size.width } else { 72.0 };
    let bh = if b.size.height > 1.0 { b.size.height } else { 30.0 };
    let ix = clamp(bw * 0.022 * down, 0.0, 2.0);
    let iy = clamp(bh * 0.042 * down, 0.0, 1.3);

    var face = kui_ui::div(ui)
        .absolute()
        .left(ix)
        .right(ix)
        .top(iy)
        .bottom(iy)
        .rounded(spec.radius);
    if face_bg.a > 0.001 {
        face = face.bg(face_bg);
    }
    if face_bdr.a > 0.001 {
        face = face.border_1().border_color(face_bdr);
    }

    var btn = kui_ui::div(ui)
        .id_u64(spec.eid)
        .role(kgpui::Role.Button)
        .aria_label(spec.aria)
        .tab_index(0)
        .relative()
        .rounded(spec.radius)
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(face)
        .child(inner.relative());

    if spec.full_w {
        btn = btn.w_full();
    } else {
        btn = btn.flex_none();
    }
    if spec.selected_flag {
        btn = btn.selected(true);
    }
    if spec.with_shadow_xs {
        btn = btn.shadow(rc_shadow_xs(p.dark));
    }
    btn
}

fn render_pro_btn_tactile(
    ui: kui_ui::Ui&,
    eid: u64,
    label: const u8[:],
    has_icon: bool,
    icon: kui::ProIcon,
    style_kind: kui::ProBtnStyle,
    p: kui::ProPalette,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "rc-tac-hov"), ui.is_hovered(eid));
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

    var inner = kui_ui::div(ui)
        .h(28.0)
        .px_pad(9.0)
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
            .whitespace_nowrap()
    );

    render_tactile_shell(
        ui,
        RcTactileSpec {
            eid: eid,
            aria: label,
            radius: 7.0,
            rest_bg: rest_bg,
            hover_bg: hover_bg,
            border: bdr,
            hover_border: bdr,
            ..
        },
        inner,
        p,
    )
}

fn render_pro_icon_btn_tactile(
    ui: kui_ui::Ui&,
    eid: u64,
    aria: const u8[:],
    icon: kui::ProIcon,
    size_px: f32,
    p: kui::ProPalette,
) -> kui_ui::El {
    let icon_sz = max(12.0, size_px * 0.52);
    let inner = kui_ui::div(ui)
        .size(size_px)
        .flex_row()
        .items_center()
        .justify_center()
        .child(kui::pro_icon(ui, icon, icon_sz, p.muted));

    render_tactile_shell(
        ui,
        RcTactileSpec {
            eid: eid,
            aria: aria,
            radius: 6.0,
            rest_bg: kgpui::transparent_black(),
            hover_bg: p.hover,
            border: kgpui::transparent_black(),
            hover_border: kgpui::transparent_black(),
            ..
        },
        inner,
        p,
    )
}

fn render_kbd(ui: kui_ui::Ui&, label: const u8[:], inverted: bool, p: kui::ProPalette) -> kui_ui::El {
    let bg = if inverted {
        if p.dark { kgpui::hsla(0.0, 0.0, 0.0, 0.14) } else { kgpui::hsla(0.0, 0.0, 1.0, 0.16) }
    } else {
        p.chip
    };
    let fg = if inverted {
        if p.dark { kgpui::hsla(0.0, 0.0, 0.0, 0.62) } else { kgpui::hsla(0.0, 0.0, 1.0, 0.75) }
    } else {
        p.muted
    };
    kui_ui::div(ui)
        .min_w(16.0)
        .h(16.0)
        .px_pad(4.0)
        .rounded(4.0)
        .bg(bg)
        .flex_none()
        .flex_row()
        .items_center()
        .justify_center()
        .child(
            kui_ui::text_el(ui, label)
                .text_size(10.0)
                .font_medium()
                .text_color(fg)
                .whitespace_nowrap()
        )
}

fn render_avatar_tile(
    ui: kui_ui::Ui&,
    has_app: bool,
    app: const u8[:],
    model: const u8[:],
    agent: const u8[:],
    size_px: f32,
    p: kui::ProPalette,
) -> kui_ui::El {
    if has_app && app.len > 0 {
        return kui::pro_app_tile(ui, app, size_px);
    }
    var seed: u8[..96] = [];
    seed.append(model);
    seed.push(' ');
    seed.append(agent);
    kui::agent_avatar(ui, seed, size_px, p.blue, false)
}

// --- Inline Flagged Span Renderer (1:1 with review_center.rs L1266-1319) ---

fn render_span_el(
    rc: const ReviewCenter&,
    ui: kui_ui::Ui&,
    base: u64,
    sp: const ReviewSpan&,
    flag_cursor: i64&,
    interactive: bool,
    mono: bool,
    size_px: f32,
    line_h: f32,
    medium: bool,
    plain_col: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    if sp.has_note {
        let my_idx = flag_cursor;
        flag_cursor += 1;
        let active = interactive && rc.has_active_flag && rc.active_flag_idx == my_idx;
        let flag_bg = if active {
            p.amber.opacity(if p.dark { 0.30 } else { 0.28 })
        } else {
            p.amber_soft
        };
        let flag_edge = p.orange.opacity(0.60);

        var lbl = kui_ui::text_el(ui, sp.text)
            .text_size(size_px)
            .line_height(line_h)
            .text_color(p.amber_ink);
        if mono {
            lbl = lbl.font_mono().whitespace_nowrap();
        } else if medium {
            lbl = lbl.font_medium();
        }

        var box_el = kui_ui::div(ui)
            .px_pad(4.0)
            .py_pad(1.0)
            .rounded(4.0)
            .bg(flag_bg)
            .border_b_1()
            .border_color(flag_edge)
            .flex_row()
            .items_center()
            .child(lbl);

        if interactive {
            var aria_buf: u8[..256] = [];
            append_clipped256(aria_buf, sp.text);
            append_clipped256(aria_buf, " — ");
            append_clipped256(aria_buf, sp.note);
            box_el = box_el
                .id_u64(flag_span_eid(base, my_idx))
                .role(kgpui::Role.Button)
                .aria_label(aria_buf)
                .tab_index(0)
                .cursor_pointer()
                .focus_ring(p.focus);
        }
        return box_el;
    }

    var plain_el = kui_ui::text_el(ui, sp.text)
        .text_size(size_px)
        .line_height(line_h)
        .text_color(plain_col);
    if mono {
        plain_el = plain_el.font_mono();
    }
    if medium {
        plain_el = plain_el.font_medium();
    }
    plain_el
}

// --- Item Card Renderer (1:1 with review_center.rs L1321-2020) ---

fn render_item_card(
    rc: ReviewCenter&,
    ui: kui_ui::Ui&,
    base: u64,
    item_idx: i64,
    interactive: bool,
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let it = rc.items_pool[item_idx];
    var flag_cursor: i64 = 0;

    let avatar_el = render_avatar_tile(ui, it.has_app, it.app, it.model, it.agent, 32.0, p);
    let risk_bg = match it.risk {
        High => p.red_soft,
        Medium => p.amber_soft,
        Low => p.green_soft,
    };
    let risk_fg = match it.risk {
        High => p.red_ink,
        Medium => p.amber_ink,
        Low => p.green_ink,
    };
    let conf_pct = floor((it.confidence * 100.0) as f64 + 0.5) as i64;
    let conf_unsure = it.confidence < rc.low_confidence;

    var conf_s: u8[..32] = [];
    conf_s.append(str(conf_pct));
    conf_s.append("% ");
    conf_s.append(tr_zh(zh, "confidence", "置信度"));

    var conf_el = kui_ui::text_el(ui, conf_s)
        .text_size(12.0)
        .text_color(if conf_unsure { p.amber_ink } else { p.muted })
        .whitespace_nowrap();
    if conf_unsure { conf_el = conf_el.font_medium(); }

    let who_row = kui_ui::div(ui)
        .w_full()
        .min_w_0()
        .flex_row()
        .items_center()
        .gap(10.0)
        .child(avatar_el)
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .flex_col()
                .child(
                    kui_ui::div(ui)
                        .min_w_0()
                        .flex_row()
                        .items_center()
                        .gap(8.0)
                        .child(
                            kui_ui::text_el(ui, it.agent)
                                .text_size(13.0)
                                .font_medium()
                                .text_color(p.strong)
                                .truncate()
                        )
                        .child(
                            kui_ui::div(ui)
                                .h(20.0)
                                .px_pad(7.0)
                                .rounded(5.0)
                                .bg(risk_bg)
                                .flex_none()
                                .flex_row()
                                .items_center()
                                .child(
                                    kui_ui::text_el(ui, risk_label(it.risk, zh))
                                        .text_size(11.5)
                                        .font_medium()
                                        .text_color(risk_fg)
                                        .whitespace_nowrap()
                                )
                        )
                )
                .child(
                    kui_ui::div(ui)
                        .flex_row()
                        .flex_wrap()
                        .items_center()
                        .gap(6.0)
                        .child(kui_ui::text_el(ui, it.model).text_size(12.0).text_color(p.muted).whitespace_nowrap())
                        .child(kui_ui::text_el(ui, "·").text_size(12.0).text_color(p.faint))
                        .child(kui_ui::text_el(ui, it.kind_label).text_size(12.0).text_color(p.muted).whitespace_nowrap())
                        .child(kui_ui::text_el(ui, "·").text_size(12.0).text_color(p.faint))
                        .child(conf_el)
                )
        );

    var proposal = kui_ui::div(ui).w_full().min_w_0().flex_col().gap(14.0);

    // 1. Key-value fields block (L1414-1447)
    if it.field_len > 0 {
        var fields_wrap = kui_ui::div(ui)
            .w_full()
            .flex_row()
            .flex_wrap()
            .gap_x(32.0)
            .gap_y(10.0);
        var fi: i64 = 0;
        while fi < it.field_len {
            let fld = rc.fields_pool[it.field_start + fi];
            var val_row = kui_ui::div(ui)
                .flex_row()
                .flex_wrap()
                .items_center()
                .gap(3.0);
            var si: i64 = 0;
            while si < fld.span_len {
                let sp = rc.spans_pool[fld.span_start + si];
                val_row = val_row.child(render_span_el(
                    rc, ui, base, sp, flag_cursor, interactive, false, 13.0, 19.0, true, p.ink, p,
                ));
                si += 1;
            }
            fields_wrap = fields_wrap.child(
                kui_ui::div(ui)
                    .flex_col()
                    .gap(2.0)
                    .child(kui_ui::text_el(ui, fld.label).text_size(12.0).text_color(p.muted).whitespace_nowrap())
                    .child(val_row)
            );
            fi += 1;
        }
        proposal = proposal.child(fields_wrap);
    }

    // 2. Inline REAL `kui::Editor` when editing == true (L1450-1482)
    let edited_ov, has_edited_ov = edited_text_for(rc, it.id);
    if interactive && rc.editing {
        let ph = tr_zh(zh, "Refine proposal before approving…", "在批准前微调提案内容…");
        let ed_el = kui::input_multi(
            ui,
            rc.editor,
            ph,
            13.0,
            20.0,
            86.0,
            86.0,
            p.ink,
            p.faint,
            p.accent_soft,
        );
        proposal = proposal.child(
            kui_ui::div(ui)
                .w_full()
                .flex_col()
                .gap(6.0)
                .child(
                    kui_ui::text_el(
                        ui,
                        tr_zh(
                            zh,
                            "Editing proposal inline (⌘↵ approves with edits, Esc cancels)",
                            "行内编辑提案（⌘↵ 保存并批准，Esc 取消）",
                        ),
                    )
                    .text_size(12.0)
                    .font_medium()
                    .text_color(p.blue)
                )
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .h(108.0)
                        .p(10.0)
                        .rounded(8.0)
                        .bg(p.subtle)
                        .border_1()
                        .border_color(p.focus)
                        .child(ed_el)
                )
        );
    } else {
        // 3a. Edited override banner (L1485-1522)
        if has_edited_ov {
            var ov_col = kui_ui::div(ui).w_full().flex_col().gap(6.0);
            if it.has_body_label {
                ov_col = ov_col.child(kui_ui::text_el(ui, it.body_label).text_size(12.0).text_color(p.muted));
            }
            ov_col = ov_col.child(
                border_l_2(
                    kui_ui::div(ui)
                        .w_full()
                        .pl(14.0)
                        .border_color(p.green)
                        .py_pad(2.0)
                )
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .px_pad(6.0)
                        .py_pad(3.0)
                        .rounded(5.0)
                        .bg(p.green_soft)
                        .flex_row()
                        .items_start()
                        .gap(6.0)
                        .child(
                            kui_ui::div(ui)
                                .mt(4.0)
                                .flex_none()
                                .child(kui::pro_check_draw(ui, edit_chk_eid(base, it.id), true, 13.0, false, p.green_ink))
                        )
                        .child(
                            kui_ui::div(ui)
                                .flex_1()
                                .min_w_0()
                                .child(
                                    kui_ui::text_el(ui, edited_ov)
                                        .w_full()
                                        .text_size(13.0)
                                        .line_height(21.0)
                                        .text_color(p.green_ink)
                                )
                        )
                )
            );
            proposal = proposal.child(ov_col);
        } else if it.body_len > 0 {
            // 3b. Body prose / code spans with left quotation rule (L1523-1558)
            let is_code_fmt = it.format == ReviewFormat.Code;
            var text_flow = border_l_2(
                kui_ui::div(ui)
                    .w_full()
                    .pl(14.0)
                    .border_color(p.line_strong)
                    .flex_row()
                    .flex_wrap()
                    .items_center()
                    .gap_x(3.0)
                    .gap_y(3.0)
            );
            var bi: i64 = 0;
            while bi < it.body_len {
                let sp = rc.spans_pool[it.body_start + bi];
                text_flow = text_flow.child(render_span_el(
                    rc, ui, base, sp, flag_cursor, interactive, is_code_fmt, 13.0, 21.0, false, p.ink, p,
                ));
                bi += 1;
            }
            var body_col = kui_ui::div(ui).w_full().flex_col().gap(6.0);
            if it.has_body_label {
                body_col = body_col.child(kui_ui::text_el(ui, it.body_label).text_size(12.0).text_color(p.muted));
            }
            body_col = body_col.child(text_flow);
            proposal = proposal.child(body_col);
        }

        // 4. Unified diff files (L1561-1699)
        if it.file_len > 0 {
            var code_box = kui_ui::div(ui)
                .w_full()
                .rounded(10.0)
                .bg(p.card)
                .border_1()
                .border_color(p.line)
                .overflow_hidden()
                .flex_col();

            var fli: i64 = 0;
            while fli < it.file_len {
                let fl = rc.files_pool[it.file_start + fli];
                var slash_pos: i64 = -1;
                var scan_i: i64 = 0;
                while scan_i < fl.path.len {
                    if fl.path[scan_i] == '/' { slash_pos = scan_i; }
                    scan_i += 1;
                }

                var path_row = kui_ui::div(ui)
                    .flex_1()
                    .min_w_0()
                    .overflow_hidden()
                    .flex_row()
                    .items_center();
                if slash_pos >= 0 {
                    let dir_part = fl.path[0..(slash_pos + 1)];
                    let base_part = fl.path[(slash_pos + 1)..fl.path.len];
                    path_row = path_row
                        .child(kui_ui::text_el(ui, dir_part).text_size(12.5).text_color(p.muted).whitespace_nowrap())
                        .child(kui_ui::text_el(ui, base_part).text_size(12.5).font_medium().text_color(p.ink).truncate());
                } else {
                    path_row = path_row
                        .child(kui_ui::text_el(ui, fl.path).text_size(12.5).font_medium().text_color(p.ink).truncate());
                }

                var add_lbl: u8[..16] = [];
                add_lbl.push('+');
                add_lbl.append(str(fl.added));
                var del_lbl: u8[..16] = [];
                del_lbl.push('-');
                del_lbl.append(str(fl.removed));

                var head = kui_ui::div(ui)
                    .w_full()
                    .h(36.0)
                    .px_pad(14.0)
                    .flex_row()
                    .items_center()
                    .gap(8.0)
                    .child(kui::pro_icon(ui, kui::ProIcon.Code, 14.0, p.muted))
                    .child(path_row)
                    .child(kui_ui::text_el(ui, add_lbl).text_size(12.0).font_medium().text_color(p.green_ink).whitespace_nowrap().flex_none())
                    .child(kui_ui::text_el(ui, del_lbl).text_size(12.0).font_medium().text_color(p.red_ink).whitespace_nowrap().flex_none());
                if fli > 0 {
                    head = head.border_t_1().border_color(p.line);
                }

                var diff_rows = kui_ui::div(ui)
                    .w_full()
                    .py_pad(6.0)
                    .border_t_1()
                    .border_color(p.line)
                    .flex_col();

                var li: i64 = 0;
                while li < fl.line_len {
                    let ln = rc.lines_pool[fl.line_start + li];
                    let row_bg = match ln.kind {
                        Context => kgpui::transparent_black(),
                        Add => p.green.opacity(if p.dark { 0.13 } else { 0.11 }),
                        Del => p.red.opacity(if p.dark { 0.13 } else { 0.10 }),
                    };
                    let sign_str: const u8[:] = match ln.kind {
                        Context => " ",
                        Add => "+",
                        Del => "−",
                    };
                    let sign_col = match ln.kind {
                        Context => p.faint,
                        Add => p.green_ink,
                        Del => p.red_ink,
                    };
                    let line_fg = match ln.kind {
                        Context => p.text,
                        Add => p.green_ink,
                        Del => p.red_ink,
                    };
                    let lno_col = if ln.kind == ReviewDiffKind.Context { p.faint } else { sign_col.opacity(0.78) };

                    var code_spans = kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .flex_row()
                        .flex_wrap()
                        .items_center();
                    var si: i64 = 0;
                    while si < ln.span_len {
                        let sp = rc.spans_pool[ln.span_start + si];
                        code_spans = code_spans.child(render_span_el(
                            rc, ui, base, sp, flag_cursor, interactive, true, 12.0, 20.0, false, line_fg, p,
                        ));
                        si += 1;
                    }

                    let lno_txt = fmt_line_no_3(ln.line_no);
                    diff_rows = diff_rows.child(
                        kui_ui::div(ui)
                            .w_full()
                            .px_pad(10.0)
                            .py_pad(1.0)
                            .bg(row_bg)
                            .flex_row()
                            .items_start()
                            .gap(8.0)
                            .child(
                                kui_ui::div(ui)
                                    .w(12.0)
                                    .flex_none()
                                    .child(kui_ui::text_el(ui, sign_str).font_mono().text_size(12.0).line_height(20.0).text_color(sign_col).whitespace_nowrap())
                            )
                            .child(
                                kui_ui::div(ui)
                                    .w(26.0)
                                    .flex_none()
                                    .child(kui_ui::text_el(ui, lno_txt).font_mono().text_size(12.0).line_height(20.0).text_color(lno_col).whitespace_nowrap())
                            )
                            .child(code_spans)
                    );
                    li += 1;
                }

                code_box = code_box.child(head).child(diff_rows);
                fli += 1;
            }
            proposal = proposal.child(code_box);
        }

        // 5. Numbered plan steps (L1702-1816)
        if it.step_len > 0 {
            var steps_col = kui_ui::div(ui).w_full().flex_col().gap(10.0);
            var sti: i64 = 0;
            while sti < it.step_len {
                let st = rc.steps_pool[it.step_start + sti];
                let is_flagged = st.has_flag_note;
                var my_flag_idx: i64 = -1;
                if is_flagged {
                    my_flag_idx = flag_cursor;
                    flag_cursor += 1;
                }
                let badge_hot = interactive && my_flag_idx >= 0 && rc.has_active_flag && rc.active_flag_idx == my_flag_idx;
                let num_s = str(sti + 1);

                let num_badge = kui_ui::div(ui)
                    .size(22.0)
                    .flex_none()
                    .rounded_full()
                    .bg(if is_flagged { p.amber.opacity(if badge_hot { 0.30 } else { 0.16 }) } else { kgpui::transparent_black() })
                    .border_1()
                    .border_color(if is_flagged { p.orange.opacity(0.60) } else { p.line_strong })
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(
                        kui_ui::text_el(ui, num_s)
                            .text_size(11.5)
                            .font_medium()
                            .text_color(if is_flagged { p.amber_ink } else { p.muted })
                            .whitespace_nowrap()
                    );

                var title_el = kui_ui::text_el(ui, st.title)
                    .text_size(13.0)
                    .text_color(if is_flagged { p.amber_ink } else { p.ink });
                if is_flagged { title_el = title_el.font_medium(); }

                var title_row = kui_ui::div(ui)
                    .flex_row()
                    .flex_wrap()
                    .items_center()
                    .gap(8.0)
                    .child(title_el);
                if st.has_tool {
                    title_row = title_row.child(
                        kui_ui::div(ui)
                            .px_pad(6.0)
                            .py_pad(1.0)
                            .rounded(4.0)
                            .bg(p.chip)
                            .flex_none()
                            .child(
                                kui_ui::text_el(ui, st.tool)
                                    .font_mono()
                                    .text_size(11.0)
                                    .text_color(p.muted)
                                    .whitespace_nowrap()
                            )
                    );
                }

                var step_body = kui_ui::div(ui)
                    .flex_1()
                    .min_w_0()
                    .flex_col()
                    .gap(2.0)
                    .child(title_row);
                if st.has_detail {
                    step_body = step_body.child(
                        kui_ui::text_el(ui, st.detail)
                            .text_size(12.5)
                            .line_height(18.0)
                            .text_color(p.muted)
                    );
                }

                var step_el = kui_ui::div(ui)
                    .w_full()
                    .flex_row()
                    .items_start()
                    .gap(12.0)
                    .child(num_badge)
                    .child(step_body);

                if interactive && is_flagged {
                    var step_aria: u8[..256] = [];
                    append_clipped256(step_aria, st.title);
                    append_clipped256(step_aria, " — ");
                    append_clipped256(step_aria, st.flag_note);
                    step_el = step_el
                        .id_u64(plan_step_eid(base, sti))
                        .role(kgpui::Role.Button)
                        .aria_label(step_aria)
                        .tab_index(0)
                        .rounded(6.0)
                        .cursor_pointer()
                        .focus_ring(p.focus);
                }
                steps_col = steps_col.child(step_el);
                sti += 1;
            }
            proposal = proposal.child(steps_col);
        }
    }

    let flags = slot_collect_flags(rc, item_idx);

    // 6. Active Agent's Note inspection card via smooth `pro_fold` (L1889-1980)
    var has_note_fold = false;
    var note_fold_el = kui_ui::div(ui);
    if interactive && flags.len > 0 {
        let note_open = rc.has_active_flag && rc.active_flag_idx >= 0 && rc.active_flag_idx < flags.len;
        if note_open {
            rc.last_note_item_idx = item_idx;
            rc.last_note_flag_idx = rc.active_flag_idx;
        }
        let note_amt = kui::pro_phase(ui, note_fold_phase_eid(base, it.id), note_open, 0.24, 0.20);
        if note_open || note_amt > 0.002 {
            let disp_idx = if note_open {
                rc.active_flag_idx
            } else if rc.last_note_item_idx == item_idx && rc.last_note_flag_idx >= 0 && rc.last_note_flag_idx < flags.len {
                rc.last_note_flag_idx
            } else {
                0
            };
            let flg = flags[disp_idx];
            var note_card = kui_ui::div(ui)
                .id_u64(note_card_eid(base))
                .w_full()
                .p(12.0)
                .rounded(10.0)
                .bg(if p.dark { kui_ui::rgb(0x202024) } else { p.subtle })
                .border_1()
                .border_color(p.orange.opacity(0.42))
                .shadow_sm()
                .flex_col()
                .gap(5.0)
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .flex_row()
                        .items_center()
                        .justify_between()
                        .gap(8.0)
                        .child(
                            kui_ui::div(ui)
                                .flex_row()
                                .items_center()
                                .gap(6.0)
                                .child(kui::pro_icon(ui, kui::ProIcon.AlertTriangle, 12.0, p.amber_ink))
                                .child(
                                    kui_ui::text_el(ui, tr_zh(zh, "AGENT'S NOTE", "智能体存疑说明"))
                                        .text_size(10.5)
                                        .font_semibold()
                                        .text_color(p.amber_ink)
                                        .whitespace_nowrap()
                                )
                        )
                        .child(
                            kui_ui::div(ui)
                                .px_pad(6.0)
                                .py_pad(1.0)
                                .rounded(4.0)
                                .bg(p.amber_soft)
                                .max_w(180.0)
                                .overflow_hidden()
                                .child(
                                    kui_ui::text_el(ui, flg.text)
                                        .font_mono()
                                        .text_size(11.0)
                                        .text_color(p.amber_ink)
                                        .truncate()
                                )
                        )
                )
                .child(
                    kui_ui::text_el(ui, flg.note)
                        .text_size(13.0)
                        .line_height(19.0)
                        .text_color(p.ink)
                );

            if flg.has_source && flg.source.len > 0 {
                note_card = note_card.child(
                    kui_ui::div(ui)
                        .pt(2.0)
                        .flex_row()
                        .child(
                            kui_ui::div(ui)
                                .px_pad(6.0)
                                .py_pad(2.0)
                                .rounded(5.0)
                                .bg(p.chip)
                                .child(
                                    kui_ui::text_el(ui, flg.source)
                                        .text_size(11.5)
                                        .text_color(p.text)
                                        .whitespace_nowrap()
                                )
                        )
                );
            }

            has_note_fold = true;
            note_fold_el = kui::pro_fold(ui, note_fold_eid(base, it.id), note_amt, 96.0, note_card);
        }
    }

    // 7. Sources + Flag counter footer (L1819-1887)
    var has_foot = false;
    var foot_el = kui_ui::div(ui);
    if it.source_len > 0 || flags.len > 0 {
        has_foot = true;
        var srcs = kui_ui::div(ui).flex_row().flex_wrap().items_center().gap(12.0);
        var srci: i64 = 0;
        while srci < it.source_len {
            let src = rc.sources_pool[it.source_start + srci];
            let src_icon = if src.has_app && src.app.len > 0 {
                kui::pro_app_tile(ui, src.app, 15.0)
            } else {
                kui::pro_icon(ui, kui::ProIcon.PageDoc, 13.0, p.muted)
            };
            srcs = srcs.child(
                kui_ui::div(ui)
                    .flex_row()
                    .items_center()
                    .gap(5.0)
                    .child(src_icon)
                    .child(kui_ui::text_el(ui, src.label).text_size(12.0).text_color(p.muted).whitespace_nowrap())
            );
            srci += 1;
        }

        foot_el = kui_ui::div(ui)
            .w_full()
            .pt(4.0)
            .flex_row()
            .flex_wrap()
            .items_center()
            .justify_between()
            .gap(10.0)
            .child(srcs);

        if flags.len > 0 && interactive {
            let shown_idx = if rc.has_active_flag && rc.active_flag_idx >= 0 && rc.active_flag_idx < flags.len {
                rc.active_flag_idx + 1
            } else {
                0
            };
            var flag_lbl: u8[..48] = [];
            if shown_idx > 0 {
                flag_lbl.append(str(shown_idx));
                flag_lbl.push('/');
                flag_lbl.append(str(flags.len));
                flag_lbl.push(' ');
                flag_lbl.append(tr_zh(zh, "flagged", "处存疑"));
            } else {
                flag_lbl.append(str(flags.len));
                flag_lbl.push(' ');
                flag_lbl.append(tr_zh(zh, "flagged", "处存疑"));
            }
            let flag_inner = kui_ui::div(ui)
                .h(22.0)
                .px_pad(7.0)
                .flex_row()
                .items_center()
                .gap(5.0)
                .child(kui::pro_icon(ui, kui::ProIcon.AlertTriangle, 12.0, p.amber_ink))
                .child(kui_ui::text_el(ui, flag_lbl).text_size(11.5).font_medium().text_color(p.amber_ink).whitespace_nowrap())
                .child(render_kbd(ui, "F", false, p));

            let flag_btn = render_tactile_shell(
                ui,
                RcTactileSpec {
                    eid: cycle_flag_btn_eid(base),
                    aria: flag_lbl,
                    radius: 5.0,
                    rest_bg: p.amber_soft,
                    hover_bg: p.amber.opacity(0.24),
                    border: kgpui::transparent_black(),
                    hover_border: kgpui::transparent_black(),
                    selected_flag: shown_idx > 0,
                    ..
                },
                flag_inner,
                p,
            );
            foot_el = foot_el.child(flag_btn);
        }
    }

    // Assemble card column (L1982-2020)
    var card = kui_ui::div(ui)
        .w_full()
        .p(20.0)
        .flex_col()
        .gap(14.0)
        .child(who_row)
        .child(
            kui_ui::text_el(ui, it.title)
                .text_size(15.0)
                .font_medium()
                .line_height(22.0)
                .text_color(p.strong)
        );

    if it.has_reasoning && it.reasoning.len > 0 {
        card = card.child(
            kui_ui::div(ui)
                .w_full()
                .mt(-6.0)
                .flex_row()
                .flex_wrap()
                .items_start()
                .gap(6.0)
                .child(
                    kui_ui::text_el(ui, tr_zh(zh, "Why", "原因"))
                        .text_size(13.0)
                        .font_medium()
                        .line_height(20.0)
                        .text_color(p.text)
                        .whitespace_nowrap()
                        .flex_none()
                )
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .child(
                            kui_ui::text_el(ui, it.reasoning)
                                .text_size(13.0)
                                .line_height(20.0)
                                .text_color(p.muted)
                        )
                )
        );
    }

    card = card.child(proposal);
    if has_note_fold { card = card.child(note_fold_el); }
    if has_foot { card = card.child(foot_el); }
    card
}

// --- Action Bar Helper ---

fn render_action_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    label: const u8[:],
    kbd: const u8[:],
    primary: bool,
    show_kbd: bool,
    has_current: bool,
    icon_el: kui_ui::El,
    p: kui::ProPalette,
) -> kui_ui::El {
    let rest_bg = if primary {
        p.primary
    } else if p.dark {
        kui_ui::rgb(0x26262a)
    } else {
        p.card
    };
    let hov_bg = if primary { p.primary.opacity(0.90) } else { p.chip_hover };
    let fg = if primary { p.on_primary } else { p.strong };
    let bdr = if primary { kgpui::transparent_black() } else { p.line_strong };

    var inner = kui_ui::div(ui)
        .h(30.0)
        .px_pad(10.0)
        .flex_row()
        .items_center()
        .gap(6.0)
        .child(icon_el)
        .child(kui_ui::text_el(ui, label).text_size(13.0).font_medium().text_color(fg).whitespace_nowrap());
    if show_kbd {
        inner = inner.child(render_kbd(ui, kbd, primary, p));
    }

    if has_current {
        return render_tactile_shell(
            ui,
            RcTactileSpec {
                eid: eid,
                aria: label,
                radius: 6.0,
                rest_bg: rest_bg,
                hover_bg: hov_bg,
                border: bdr,
                hover_border: bdr,
                ..
            },
            inner,
            p,
        );
    }

    var dis = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(label)
        .disabled(true)
        .h(28.0)
        .rounded(6.0)
        .bg(rest_bg)
        .opacity(0.45)
        .flex_none()
        .flex_row()
        .items_center()
        .child(inner);
    if !primary {
        dis = dis.border_1().border_color(bdr);
    }
    dis
}

fn attach_overlay_toast(
    rc: ReviewCenter&,
    ui: kui_ui::Ui&,
    base: u64,
    now: f64,
    root_el: kui_ui::El,
) -> kui_ui::El {
    if !rc.has_toast { return root_el; }
    let t_eid = toast_eid(base);
    let hov = ui.is_hovered(t_eid);
    let eff_age = max(
        0.0,
        ((if hov && rc.toast_timer.hover_start >= 0.0 {
            rc.toast_timer.hover_start
        } else {
            now
        }) - rc.toast_timer.started - rc.toast_timer.paused) as f32,
    );
    if eff_age >= 2.60 {
        rc.has_toast = false;
        return root_el;
    }
    root_el.child(kui::pro_timed_toast(ui, t_eid, rc.toast_timer, rc.toast_msg).overlay())
}

// --- Main Render Entrypoint (1:1 with impl Render for ReviewCenter, L2023-3008) ---

fn render(rc: ReviewCenter&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = is_zh(ui);
    let base = center_base_eid(rc.id_buf);
    let now = kui_ui::now_secs();
    if rc.started_at < 0.0 {
        rc.started_at = now;
    }

    // Responsive width sensing (1:1 with measured_width canvas in review_center.rs L2027-2030, L2983-2996)
    let measured = ui.bounds_of(base).size.width;
    if measured > 10.0 {
        if abs(rc.measured_width - measured) > 1.0 {
            rc.measured_width = measured;
            ui.request_animation_frame();
        }
    } else if ui.viewport_w > 10.0 {
        rc.measured_width = ui.viewport_w;
    }
    let width = rc.measured_width;
    let stacked = width < 640.0;
    let compact = width < 440.0;

    let heading_text: const u8[:] = if rc.has_title && rc.title.len > 0 {
        rc.title
    } else {
        tr_zh(zh, "Review center", "审查工作台")
    };

    // 1. Loading skeleton state (L2032-2064)
    if rc.loading {
        let elapsed_ms = max(0.0, ((now - rc.started_at) * 1000.0) as f32);
        let sweep = frac_f32(elapsed_ms / 1500.0);
        if !rm { ui.request_animation_frame(); }
        let inner_w = max(120.0, width - 36.0);
        let left_w = if stacked { inner_w } else { min(220.0, inner_w * 0.36) };
        let right_w = if stacked { inner_w } else { max(120.0, inner_w - left_w - 16.0) };

        let right_skel = kui_ui::div(ui)
            .flex_1()
            .min_w_0()
            .flex_col()
            .gap(12.0)
            .child(kui::pro_skeleton_bar_shimmer(ui, min(280.0, right_w), 20.0, 6.0, sweep + 0.40))
            .child(kui::pro_skeleton_bar_shimmer(ui, min(360.0, right_w), 14.0, 5.0, sweep + 0.55))
            .child(kui::pro_skeleton_bar_shimmer(ui, min(380.0, right_w), 160.0, 8.0, sweep + 0.70));

        var split_skel = if stacked {
            kui_ui::div(ui).w_full().flex_col().gap(14.0)
        } else {
            kui_ui::div(ui).w_full().flex_row().gap(16.0)
        };
        split_skel = split_skel
            .child(kui::pro_skeleton_bar_shimmer(ui, left_w, if stacked { 110.0 } else { 280.0 }, 8.0, sweep + 0.25))
            .child(right_skel);

        return kui_ui::div(ui)
            .id_u64(base)
            .role(kgpui::Role.Region)
            .aria_label(heading_text)
            .w_full()
            .min_w_0()
            .rounded(12.0)
            .bg(p.card)
            .border_1()
            .border_color(p.line)
            .shadow(rc_card_shadow(p.dark))
            .p(18.0)
            .flex_col()
            .gap(14.0)
            .child(
                kui_ui::div(ui)
                    .id_u64(loading_eid(base))
                    .w_full()
                    .flex_col()
                    .gap(14.0)
                    .child(kui::pro_skeleton_bar_shimmer(ui, min(240.0, inner_w), 16.0, 6.0, sweep + 0.10))
                    .child(split_skel)
            );
    }

    // 2. Empty state (L2066-2085)
    if rc.empty {
        return kui_ui::div(ui)
            .id_u64(base)
            .role(kgpui::Role.Region)
            .aria_label(heading_text)
            .w_full()
            .min_w_0()
            .rounded(12.0)
            .bg(p.card)
            .border_1()
            .border_color(p.line)
            .shadow(rc_card_shadow(p.dark))
            .child(
                kui_ui::div(ui)
                    .id_u64(empty_eid(base))
                    .w_full()
                    .child(kui::pro_empty_state(
                        ui,
                        kui::ProIcon.Check,
                        tr_zh(zh, "No items awaiting review", "暂无待审批提案"),
                        tr_zh(
                            zh,
                            "Agent actions requiring human sign-off will queue here by risk.",
                            "需要人工确认的智能体操作将按风险等级排列在此处。",
                        ),
                    ))
            );
    }

    // 3. Process interactions (clicks, hovers, inline Editor, keyboard shortcuts)
    handle_interactions(rc, ui, base, rm, zh);

    // 4. Sample StampGhost animation (360ms exit + stamp, L2087-2099)
    var ghost_visible = false;
    var ghost_progress: f32 = 1.0;
    if rc.ghost.active {
        let elapsed = (now - rc.ghost.started_at) as f32;
        if rm || elapsed >= 0.36 || rc.ghost.item_idx < 0 || rc.ghost.item_idx >= rc.items_pool.len {
            rc.ghost.active = false;
        } else {
            ui.request_animation_frame();
            ghost_visible = true;
            ghost_progress = kui_ui::clamp01(elapsed / 0.36);
        }
    }

    // 5. Sample card entrance glide via Slide + PhaseClock (L2101-2113)
    let card_age, card_clk_mov = rc.card_clock.time(0.26, rm);
    let slide_val, slide_mov = rc.card_slide.value(rm);
    if card_clk_mov || slide_mov {
        ui.request_animation_frame();
    }
    let card_t = if rm { 1.0 } else { kui::pro_ease(kui_ui::clamp01(card_age / 0.26)) };
    let card_dy = if rm { 0.0 } else { slide_val * max(1.0, abs(rc.card_dir)) };
    let card_alpha = 0.35 + 0.65 * card_t;

    let app_age, app_mov = rc.approve_clock.time(0.28, rm);
    if app_mov { ui.request_animation_frame(); }
    let approve_drawn = rm || app_age > 0.012;

    // 6. Counts & SLA (L2115-2145)
    let undecided = sorted_undecided_indices(rc);
    let all_count = undecided.len;
    var high_count: i64 = 0;
    var unsure_count: i64 = 0;
    var oldest_mins: i64 = 0;
    var ui_i: i64 = 0;
    while ui_i < undecided.len {
        let idx = undecided[ui_i];
        let it = rc.items_pool[idx];
        if it.risk == ReviewRisk.High { high_count += 1; }
        if is_unsure_slot(rc, idx) { unsure_count += 1; }
        if it.waiting_mins > oldest_mins { oldest_mins = it.waiting_mins; }
        ui_i += 1;
    }

    let reviewed_now = reviewed_count(rc);
    let total_session = reviewed_now + all_count;
    let progress_ratio: f32 = if total_session > 0 {
        (reviewed_now as f32) / total_session
    } else {
        1.0
    };
    let sla_ratio: f32 = (oldest_mins as f32) / rc.sla_mins;
    let oldest_col = if sla_ratio >= 1.0 {
        p.red_ink
    } else if sla_ratio >= 0.75 {
        p.amber_ink
    } else {
        p.text
    };

    // 7. Top header bar (L2152-2233)
    let rev_val, rev_dy = kui::pro_rolling_value(ui, rev_num_eid(base), reviewed_now);
    let rev_num_s = fmt_int_buf(rev_val);
    var rev_tail: u8[..48] = [];
    rev_tail.append(tr_zh(zh, "of ", "/ "));
    rev_tail.append(str(total_session));
    rev_tail.push(' ');
    rev_tail.append(tr_zh(zh, "reviewed", "已审"));

    var header = kui_ui::div(ui)
        .w_full()
        .min_h(48.0)
        .px_pad(16.0)
        .py_pad(10.0)
        .border_b_1()
        .border_color(p.line)
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap_x(12.0)
        .gap_y(8.0)
        .child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(8.0)
                .child(kui::pro_svg(ui, SEAL_BADGE_SVG, 16.0, 24.0, p.blue))
                .child(
                    kui_ui::text_el(ui, heading_text)
                        .text_size(13.0)
                        .font_medium()
                        .text_color(p.strong)
                        .whitespace_nowrap()
                )
        )
        .child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(8.0)
                .child(
                    kui_ui::div(ui)
                        .w(80.0)
                        .flex_none()
                        .child(kui::pro_spring_bar_keyed(
                            ui,
                            hdr_prog_eid(base),
                            progress_ratio,
                            p.blue.opacity(if p.dark { 0.75 } else { 0.65 }),
                            p.chip,
                            6.0,
                            3.0,
                        ))
                )
                .child(
                    kui_ui::div(ui)
                        .flex_row()
                        .items_center()
                        .gap(4.0)
                        .child(
                            kui_ui::text_el(ui, rev_num_s)
                                .relative()
                                .top(rev_dy)
                                .text_size(12.0)
                                .font_medium()
                                .text_color(p.ink)
                                .whitespace_nowrap()
                        )
                        .child(
                            kui_ui::text_el(ui, rev_tail)
                                .text_size(12.0)
                                .text_color(p.muted)
                                .whitespace_nowrap()
                        )
                )
        );

    if oldest_mins > 0 {
        var old_m: u8[..16] = [];
        old_m.append(str(oldest_mins));
        old_m.push('m');
        header = header.child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(kui_ui::text_el(ui, "·").text_size(12.0).text_color(p.faint))
                .child(kui_ui::text_el(ui, tr_zh(zh, "oldest", "最久等待")).text_size(12.0).text_color(p.muted).whitespace_nowrap())
                .child(kui_ui::text_el(ui, old_m).text_size(12.0).font_medium().text_color(oldest_col).whitespace_nowrap())
        );
    }

    // 8. Left queue filter strip (`pro_pill_indicator` + rolling counts, L2235-2299)
    let strip_id = flt_pill_eid(base);
    let sel_flt_id = flt_tab_eid(base, rc.filter);
    var filter_bar = kui_ui::div(ui)
        .id_u64(strip_id)
        .relative()
        .w_full()
        .p(2.0)
        .rounded(8.0)
        .bg(p.subtle)
        .flex_row()
        .items_center()
        .gap(2.0)
        .child(kui::pro_pill_indicator(
            ui,
            strip_id,
            sel_flt_id,
            6.0,
            p.card,
            p.line,
            true,
        ));

    let flts: ReviewFilter[3] = [ReviewFilter.All, ReviewFilter.HighRisk, ReviewFilter.Unsure];
    let flt_cnts: i64[3] = [all_count, high_count, unsure_count];
    var fi: i64 = 0;
    while fi < 3 {
        let flt = flts[fi];
        let lbl: const u8[:] = match flt {
            All => tr_zh(zh, "All", "全部"),
            HighRisk => tr_zh(zh, "High risk", "高风险"),
            Unsure => tr_zh(zh, "Unsure", "存疑"),
        };
        let sel = rc.filter == flt;
        let tab_id = flt_tab_eid(base, flt);
        let hov = ui.is_hovered(tab_id);
        let cnt_val, cnt_dy = kui::pro_rolling_value(ui, flt_cnt_eid(base, flt), flt_cnts[fi]);
        let cnt_s = fmt_int_buf(cnt_val);

        filter_bar = filter_bar.child(
            kui_ui::div(ui)
                .id_u64(tab_id)
                .role(kgpui::Role.Button)
                .aria_label(lbl)
                .tab_index(0)
                .selected(sel)
                .relative()
                .h(26.0)
                .px_pad(9.0)
                .rounded(6.0)
                .flex_row()
                .items_center()
                .gap(5.0)
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(
                    kui_ui::text_el(ui, lbl)
                        .text_size(12.0)
                        .font_medium()
                        .text_color(if sel || hov { p.ink } else { p.muted })
                        .whitespace_nowrap()
                )
                .child(
                    kui_ui::text_el(ui, cnt_s)
                        .relative()
                        .top(cnt_dy)
                        .text_size(11.5)
                        .text_color(if sel { p.muted } else { p.faint })
                        .whitespace_nowrap()
                )
        );
        fi += 1;
    }

    // 9. Left queue scroll list (L2301-2482)
    let vis = visible_indices(rc);
    let cur_idx = current_item_index(rc);
    var cur_vis_pos: i64 = 0;
    var vp_i: i64 = 0;
    while vp_i < vis.len {
        if vis[vp_i] == cur_idx { cur_vis_pos = vp_i; break; }
        vp_i += 1;
    }

    var queue_list = kui_ui::div(ui)
        .id_u64(queue_scroll_eid(base))
        .w_full()
        .p(8.0)
        .overflow_y_scroll()
        .flex_col()
        .gap(2.0);
    if stacked {
        queue_list = queue_list.max_h(184.0);
    } else {
        queue_list = queue_list.flex_1().min_h_0();
    }

    if vis.len == 0 {
        queue_list = queue_list.child(
            kui_ui::div(ui)
                .w_full()
                .h(110.0)
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui_ui::text_el(ui, tr_zh(zh, "Queue clear", "队列已清空")).text_size(12.0).text_color(p.faint))
        );
    } else {
        var qi: i64 = 0;
        while qi < vis.len {
            let idx = vis[qi];
            let it = rc.items_pool[idx];
            let is_cur = cur_idx == idx;
            let skipped = is_skipped(rc, it.id);
            let row_sla: f32 = (it.waiting_mins as f32) / rc.sla_mins;
            let wait_col = if row_sla >= 1.0 {
                p.red_ink
            } else if row_sla >= 0.75 {
                p.amber_ink
            } else {
                p.faint
            };
            let tile = render_avatar_tile(ui, it.has_app, it.app, it.model, it.agent, 24.0, p);
            let risk_col = match it.risk {
                High => p.red_ink,
                Medium => p.amber_ink,
                Low => p.muted,
            };

            var row_aria: u8[..256] = [];
            append_clipped256(row_aria, it.title);
            append_clipped256(row_aria, ". ");
            append_clipped256(row_aria, it.kind_label);
            append_clipped256(row_aria, ", ");
            append_clipped256(row_aria, risk_label(it.risk, zh));
            append_clipped256(row_aria, ", ");
            append_clipped256(row_aria, str(it.waiting_mins));
            append_clipped256(row_aria, "m");

            let row_rest = if is_cur {
                if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.06) } else { p.card }
            } else {
                kgpui::transparent_black()
            };
            let row_hover = if is_cur { row_rest } else { p.hover };
            let row_bdr = if is_cur { p.line } else { kgpui::transparent_black() };

            var wm_s: u8[..16] = [];
            wm_s.append(str(it.waiting_mins));
            wm_s.push('m');

            var sub_meta = kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(5.0)
                .child(kui_ui::text_el(ui, it.kind_label).text_size(11.5).text_color(p.muted).whitespace_nowrap());
            if it.risk != ReviewRisk.Low {
                sub_meta = sub_meta
                    .child(kui_ui::text_el(ui, "·").text_size(11.5).text_color(p.faint))
                    .child(kui_ui::text_el(ui, risk_short_label(it.risk, zh)).text_size(11.5).font_medium().text_color(risk_col).whitespace_nowrap());
            }
            if skipped {
                sub_meta = sub_meta
                    .child(kui_ui::text_el(ui, "·").text_size(11.5).text_color(p.faint))
                    .child(kui_ui::text_el(ui, tr_zh(zh, "Skipped", "已跳过")).text_size(11.5).text_color(p.faint).whitespace_nowrap());
            }

            let row_inner = kui_ui::div(ui)
                .w_full()
                .h(54.0)
                .px_pad(8.0)
                .flex_row()
                .items_center()
                .gap(9.0)
                .child(tile)
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .flex_col()
                        .gap(2.0)
                        .child(
                            kui_ui::div(ui)
                                .w_full()
                                .min_w_0()
                                .flex_row()
                                .items_center()
                                .gap(6.0)
                                .child(
                                    kui_ui::div(ui)
                                        .flex_1()
                                        .min_w_0()
                                        .overflow_hidden()
                                        .child(
                                            kui_ui::text_el(ui, it.title)
                                                .text_size(12.5)
                                                .font_medium()
                                                .text_color(p.ink)
                                                .truncate()
                                        )
                                )
                                .child(
                                    kui_ui::text_el(ui, wm_s)
                                        .text_size(11.5)
                                        .text_color(wait_col)
                                        .whitespace_nowrap()
                                        .flex_none()
                                )
                        )
                        .child(sub_meta)
                );

            queue_list = queue_list.child(render_tactile_shell(
                ui,
                RcTactileSpec {
                    eid: qrow_eid(base, it.id),
                    aria: row_aria,
                    radius: 8.0,
                    rest_bg: row_rest,
                    hover_bg: row_hover,
                    border: row_bdr,
                    hover_border: row_bdr,
                    selected_flag: is_cur,
                    with_shadow_xs: is_cur,
                    full_w: true,
                },
                row_inner,
                p,
            ));
            qi += 1;
        }
    }

    var left_queue = kui_ui::div(ui)
        .id_u64(left_queue_eid(base))
        .bg(if p.dark { kgpui::hsla(0.0, 0.0, 1.0, 0.015) } else { kgpui::hsla(0.0, 0.0, 0.0, 0.015) })
        .flex_col()
        .min_w_0()
        .min_h_0()
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_none()
                .p(8.0)
                .bg(p.card)
                .border_b_1()
                .border_color(p.line)
                .child(filter_bar)
        )
        .child(queue_list);
    if !stacked {
        left_queue = left_queue.w(296.0).h_full().flex_none().border_r_1().border_color(p.line);
    } else {
        left_queue = left_queue.w_full().border_b_1().border_color(p.line);
    }

    // 10. Right detail stage with `pro_view_transition` + card glide + `StampGhost` (L2484-2613)
    let detail_body = if cur_idx >= 0 {
        let cur_id = rc.items_pool[cur_idx].id;
        let view_key = kui_ui::eid_hash(cur_id) as! i64;
        let card_el = render_item_card(rc, ui, base, cur_idx, true, zh, p);
        kui::pro_view_transition(
            ui,
            item_view_tx_eid(base),
            view_key,
            kui_ui::div(ui)
                .w_full()
                .relative()
                .top(card_dy)
                .opacity(card_alpha)
                .child(card_el),
        )
    } else {
        let caught_key = kui_ui::eid_hash("rc-all-caught-up") as! i64;
        kui::pro_view_transition(
            ui,
            item_view_tx_eid(base),
            caught_key,
            kui_ui::div(ui)
                .w_full()
                .h_full()
                .py_pad(56.0)
                .px_pad(24.0)
                .flex_col()
                .items_center()
                .justify_center()
                .gap(8.0)
                .child(
                    kui_ui::div(ui)
                        .size(40.0)
                        .rounded(10.0)
                        .bg(p.green_soft)
                        .border_1()
                        .border_color(p.green.opacity(0.32))
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .child(kui::pro_check_draw(ui, caught_up_chk_eid(base), approve_drawn, 18.0, false, p.green_ink))
                )
                .child(
                    kui_ui::text_el(ui, tr_zh(zh, "All caught up", "已全部审阅完毕"))
                        .text_size(15.0)
                        .font_medium()
                        .text_color(p.strong)
                )
                .child(
                    kui_ui::div(ui)
                        .max_w(280.0)
                        .child(
                            kui_ui::text_el(
                                ui,
                                tr_zh(
                                    zh,
                                    "Every queued proposal in this view has been resolved.",
                                    "当前筛选视图下的所有智能体提案均已处理完成。",
                                ),
                            )
                            .text_size(13.0)
                            .line_height(19.0)
                            .text_color(p.muted)
                            .text_center()
                        )
                ),
        )
    };

    var stage_scroll = kui_ui::div(ui)
        .id_u64(stage_scroll_eid(base))
        .w_full()
        .relative()
        .child(detail_body);
    if !stacked {
        stage_scroll = stage_scroll.flex_1().min_h_0().overflow_y_scroll();
    }

    // Animated resolution stamp overlay on leaving card (360ms)
    if ghost_visible {
        let fade_out = 1.0 - kui::pro_ease(kui_ui::clamp01((ghost_progress - 0.35) / 0.65));
        let stamp_pop = kui::pro_ease(kui_ui::clamp01(ghost_progress / 0.35));
        let lift_y = -8.0 * kui::pro_ease(ghost_progress);

        let is_app = rc.ghost.decision == ReviewDecisionKind.Approved;
        let stamp_col = if is_app { p.green_ink } else { p.red_ink };
        let stamp_bg = if is_app { p.green_soft } else { p.red_soft };
        let stamp_word = if is_app {
            tr_zh(zh, "APPROVED", "已批准")
        } else {
            tr_zh(zh, "REJECTED", "已驳回")
        };
        let ghost_item_id = rc.items_pool[rc.ghost.item_idx].id;
        let stamp_mark = if is_app {
            kui::pro_check_draw(ui, stamp_chk_eid(base, ghost_item_id), approve_drawn, 14.0, false, stamp_col)
        } else {
            kui::pro_icon(ui, kui::ProIcon.Close, 14.0, stamp_col)
        };

        var stamp_badge = kui_ui::div(ui)
            .absolute()
            .top(20.0 + 4.0 * (1.0 - stamp_pop))
            .right(22.0)
            .opacity(stamp_pop)
            .h(30.0)
            .px_pad(10.0)
            .rounded(7.0)
            .bg(stamp_bg)
            .border_2()
            .border_color(stamp_col.opacity(0.65))
            .shadow_sm()
            .flex_row()
            .items_center()
            .gap(6.0)
            .child(stamp_mark)
            .child(kui_ui::text_el(ui, stamp_word).text_size(12.0).font_bold().text_color(stamp_col).whitespace_nowrap());

        if rc.ghost.has_reason && rc.ghost.reason.len > 0 {
            var r_s: u8[..80] = [];
            r_s.append("· ");
            r_s.append(rc.ghost.reason);
            stamp_badge = stamp_badge.child(
                kui_ui::text_el(ui, r_s).text_size(12.0).font_medium().text_color(stamp_col).whitespace_nowrap()
            );
        }

        let ghost_card = render_item_card(rc, ui, base, rc.ghost.item_idx, false, zh, p);
        stage_scroll = stage_scroll.child(
            kui_ui::div(ui)
                .id_u64(stamp_ghost_eid(base))
                .absolute()
                .inset_0()
                .bg(p.card.opacity(fade_out))
                .top(lift_y)
                .opacity(fade_out)
                .overflow_hidden()
                .child(ghost_card)
                .child(stamp_badge)
        );
    }

    // 11. Bottom action bar (L2615-2964)
    let has_current = cur_idx >= 0;
    if rc.decided.len > 0 && !rm {
        let last_age = (now - rc.decided[rc.decided.len - 1].decided_at) as f32;
        if last_age < 8.0 { ui.request_animation_frame(); }
    }

    var left_controls = kui_ui::div(ui).flex_row().flex_wrap().items_center().gap(8.0);
    if rc.editing {
        left_controls = left_controls
            .child(render_pro_btn_tactile(
                ui,
                save_approve_btn_eid(base),
                tr_zh(zh, "Save & approve", "保存并批准"),
                true,
                kui::ProIcon.Check,
                kui::ProBtnStyle.Primary,
                p,
            ))
            .child(render_pro_btn_tactile(
                ui,
                cancel_edit_btn_eid(base),
                tr_zh(zh, "Cancel", "取消"),
                false,
                kui::ProIcon.Close,
                kui::ProBtnStyle.Ghost,
                p,
            ));
    } else if rc.reject_picker_open && has_current {
        left_controls = kui_ui::div(ui)
            .flex_row()
            .flex_wrap()
            .items_center()
            .gap(6.0)
            .child(
                kui_ui::text_el(ui, tr_zh(zh, "Reason:", "驳回原因："))
                    .text_size(12.5)
                    .font_medium()
                    .text_color(p.strong)
                    .mr(2.0)
                    .whitespace_nowrap()
            );
        let r_cap = min(rc.reasons.len, 4);
        var ri: i64 = 0;
        while ri < r_cap {
            let r_lbl = rc.reasons[ri].text;
            let key_num = str(ri + 1);
            let r_inner = kui_ui::div(ui)
                .h(28.0)
                .px_pad(8.0)
                .flex_row()
                .items_center()
                .gap(5.0)
                .child(render_kbd(ui, key_num, false, p))
                .child(kui_ui::text_el(ui, r_lbl).text_size(12.5).font_medium().text_color(p.strong).whitespace_nowrap());
            left_controls = left_controls.child(render_tactile_shell(
                ui,
                RcTactileSpec {
                    eid: reason_btn_eid(base, ri),
                    aria: r_lbl,
                    radius: 6.0,
                    rest_bg: p.card,
                    hover_bg: p.red_soft,
                    border: p.line_strong,
                    hover_border: p.red.opacity(0.45),
                    ..
                },
                r_inner,
                p,
            ));
            ri += 1;
        }
        left_controls = left_controls.child(render_pro_btn_tactile(
            ui,
            cancel_reject_btn_eid(base),
            tr_zh(zh, "Cancel", "取消"),
            false,
            kui::ProIcon.Close,
            kui::ProBtnStyle.Ghost,
            p,
        ));
    } else {
        let show_kbd = !compact;
        left_controls = left_controls
            .child(render_action_btn(
                ui,
                act_approve_eid(base),
                tr_zh(zh, "Approve", "批准"),
                "A",
                true,
                show_kbd,
                has_current,
                kui::pro_icon(ui, kui::ProIcon.Check, 14.0, p.on_primary),
                p,
            ))
            .child(render_action_btn(
                ui,
                act_edit_eid(base),
                tr_zh(zh, "Edit", "编辑"),
                "E",
                false,
                show_kbd,
                has_current,
                kui::pro_svg(ui, PENCIL_EDIT_SVG, 14.0, 24.0, p.muted),
                p,
            ))
            .child(render_action_btn(
                ui,
                act_reject_eid(base),
                tr_zh(zh, "Reject", "驳回"),
                "R",
                false,
                show_kbd,
                has_current,
                kui::pro_icon(ui, kui::ProIcon.Close, 14.0, p.muted),
                p,
            ))
            .child(render_action_btn(
                ui,
                act_skip_eid(base),
                tr_zh(zh, "Skip", "跳过"),
                "S",
                false,
                show_kbd,
                has_current,
                kui::pro_icon(ui, kui::ProIcon.ChevronRight, 14.0, p.muted),
                p,
            ));

        if vis.len > 1 && !compact {
            var pos_s: u8[..16] = [];
            pos_s.append(str(cur_vis_pos + 1));
            pos_s.push('/');
            pos_s.append(str(vis.len));
            left_controls = left_controls.child(
                kui_ui::div(ui)
                    .flex_row()
                    .items_center()
                    .gap(2.0)
                    .ml(2.0)
                    .child(render_pro_icon_btn_tactile(
                        ui,
                        nav_prev_eid(base),
                        tr_zh(zh, "Previous proposal", "上一项提案"),
                        kui::ProIcon.ChevronLeft,
                        28.0,
                        p,
                    ))
                    .child(
                        kui_ui::div(ui)
                            .min_w(30.0)
                            .flex_row()
                            .items_center()
                            .justify_center()
                            .child(kui::pro_swap_label(
                                ui,
                                nav_pos_swap_eid(base),
                                pos_s,
                                11.5,
                                p.muted,
                                true,
                            ))
                    )
                    .child(render_pro_icon_btn_tactile(
                        ui,
                        nav_next_eid(base),
                        tr_zh(zh, "Next proposal", "下一项提案"),
                        kui::ProIcon.ChevronRight,
                        28.0,
                        p,
                    ))
            );
        }
    }

    // Undo chip via `pro_phase` presence (L2856-2930)
    let undo_open = rc.decided.len > 0;
    if undo_open {
        let last = rc.decided[rc.decided.len - 1];
        rc.last_undo_decision = last.decision;
        var sum_buf: u8[..160] = [];
        let t_clip = utf8_clip(last.title, 150);
        if t_clip > 0 { sum_buf.append(last.title[0..t_clip]); }
        if last.has_reason && last.reason.len > 0 {
            let r_rem = 160 - sum_buf.len;
            if r_rem > 4 {
                sum_buf.append(" (");
                let r_n = utf8_clip(last.reason, 159 - sum_buf.len);
                if r_n > 0 { sum_buf.append(last.reason[0..r_n]); }
                sum_buf.push(')');
            }
        }
        rc.last_undo_summary = sum_buf;
    }
    let undo_amt = kui::pro_phase(ui, undo_pres_eid(base), undo_open, 0.22, 0.20);

    var action_bar = kui_ui::div(ui)
        .w_full()
        .flex_none()
        .min_h(52.0)
        .px_pad(16.0)
        .py_pad(10.0)
        .border_t_1()
        .border_color(p.line)
        .bg(p.card)
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(10.0)
        .child(left_controls);

    if undo_open || undo_amt > 0.002 {
        let undo_word = tr_zh(zh, "Undo", "撤销");
        let undo_icon = if rc.last_undo_decision == ReviewDecisionKind.Rejected {
            kui::pro_icon(ui, kui::ProIcon.Close, 12.0, p.red_ink)
        } else {
            kui::pro_check_draw(ui, undo_last_chk_eid(base), approve_drawn, 12.0, false, p.green_ink)
        };
        let undo_inner = kui_ui::div(ui)
            .h(26.0)
            .px_pad(8.0)
            .flex_row()
            .items_center()
            .gap(5.0)
            .child(undo_icon)
            .child(kui_ui::text_el(ui, undo_word).text_size(12.0).font_medium().text_color(p.strong).whitespace_nowrap())
            .child(render_kbd(ui, "Z", false, p));
        let undo_btn = render_tactile_shell(
            ui,
            RcTactileSpec {
                eid: undo_last_btn_eid(base),
                aria: undo_word,
                radius: 6.0,
                rest_bg: p.subtle,
                hover_bg: p.chip_hover,
                border: p.line,
                hover_border: p.line_strong,
                ..
            },
            undo_inner,
            p,
        );

        var undo_row = kui_ui::div(ui)
            .opacity(undo_amt)
            .flex_row()
            .items_center()
            .gap(6.0)
            .min_w_0();
        if !compact && rc.last_undo_summary.len > 0 {
            undo_row = undo_row.child(
                kui_ui::div(ui)
                    .max_w(140.0)
                    .overflow_hidden()
                    .child(
                        kui_ui::text_el(ui, rc.last_undo_summary)
                            .text_size(11.5)
                            .text_color(p.muted)
                            .truncate()
                    )
            );
        }
        undo_row = undo_row.child(undo_btn);
        action_bar = action_bar.child(undo_row);
    }

    var right_main = kui_ui::div(ui)
        .id_u64(right_main_eid(base))
        .w_full()
        .min_w_0()
        .bg(p.card)
        .flex_col()
        .child(stage_scroll)
        .child(action_bar);
    if !stacked {
        right_main = right_main.flex_1().min_h_0().h_full();
    }

    let split_body = if !stacked {
        kui_ui::div(ui)
            .w_full()
            .h(564.0)
            .flex_row()
            .child(left_queue)
            .child(right_main)
    } else {
        kui_ui::div(ui)
            .w_full()
            .flex_col()
            .child(left_queue)
            .child(right_main)
    };

    let root_el = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Region)
        .aria_label(heading_text)
        .tab_index(0)
        .focus_ring(p.focus)
        .relative()
        .w_full()
        .min_w_0()
        .rounded(12.0)
        .bg(p.card)
        .border_1()
        .border_color(p.line)
        .shadow(rc_card_shadow(p.dark))
        .overflow_hidden()
        .flex_col()
        .child(header)
        .child(split_body);

    attach_overlay_toast(rc, ui, base, now, root_el)
}

// Argument-order compatibility overload.
fn render(ui: kui_ui::Ui&, rc: ReviewCenter&) -> kui_ui::El {
    render(rc, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: ReviewCenter[>..] = [];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("review-center"); }
    var out: u8[..48] = [];
    out.append("review-center-");
    out.append(str(slot));
    out
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let _slot_idx = slot;
    while previews.len <= _slot_idx { previews.push(ReviewCenter {}); }
    let rc .= previews[_slot_idx];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        rc = new(sid);
    }
    rc.render(ui)
}

// Backwards-compatible legacy helper using session-isolated state.
fn render_review_center(ui: kui_ui::Ui&, id_name: const u8[:]) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let _slot_idx = slot;
    while previews.len <= _slot_idx { previews.push(ReviewCenter {}); }
    let rc .= previews[_slot_idx];
    var key: u8[..96] = [];
    key.append("demo:review_center:compat:");
    let rem = utf8_clip(id_name, 56);
    if rem > 0 { key.append(id_name[0..rem]); }
    key.push(':');
    key.append(str(slot));
    if kui_ui::begin_demo(ui, key) {
        rc = new(id_name);
    }
    rc.render(ui)
}
