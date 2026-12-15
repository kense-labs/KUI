// RunControls — Unified composer and run-control deck for streaming, steering,
// stopping, and resuming an agent.
// Combines a scrollable current-turn conversation panel with a smooth-folding queued-message tray
// and real `kui::Editor` (`kui::input_line`) composer featuring `Stop` (`Esc`), exact-word `Resume`,
// error `Retry` / `Dismiss`, inline mid-answer steer pills, `Chat` vs `Act` mode (`pro_pill_indicator`
// + `ArrowLeft`/`ArrowRight`), floating `.overlay()` permission posture popover (`pro_popover_presence`),
// live context-window fill ring (`pro_progress_ring` + `pro_rolling_value`), and overlay `pro_timed_toast`.
// 1:1 source-level, visual, layout, motion, keyboard, responsive, and interaction pure-K port of:
//   - KUI registry/src/components/run_controls.rs (commit 1bc549e)
//   - KUI apps/story/src/extra_story/affect_pro.rs ("run-controls")

namespace kui_run_controls;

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
import primitives.editor;
import primitives.pro_icons;
import primitives.clipboard;
import components.pro_chrome;

// --- Constants & SVG Artwork (1:1 with run_controls.rs L28-31) ---

const MAX_WORDS: i64 = 320;
const MAX_PUBLIC_WORDS: i64 = 256;
const MAX_STEERS: i64 = 16;
const MAX_QUEUE: i64 = 16;
const MAX_EVENTS: i64 = 16;
const WORD_ARENA_CAP: i64 = 4096;

const STEER_CORNER_SVG: const u8[:] = "<path d=\"M4 3v2.1c0 2 0 3 .15 3.84.8 4.6 4.76 8.22 9.8 8.95.92.11 2.85.11 5.05.11m-2 3c.6-.59 3-2.16 3-3s-2.4-2.41-3-3\" stroke=\"currentColor\" stroke-width=\"1.9\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>";
const QUEUE_LINES_SVG: const u8[:] = "<path d=\"M18 18H6c-.94 0-1.41 0-1.71-.29C4 17.41 4 16.94 4 16s0-1.41.29-1.71C4.59 14 5.06 14 6 14h12c.94 0 1.41 0 1.71.29.29.3.29.77.29 1.71s0 1.41-.29 1.71c-.3.29-.77.29-1.71.29ZM4 10h16M4 6h16\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>";
const STOP_SQUARE_SVG: const u8[:] = "<rect x=\"6\" y=\"6\" width=\"12\" height=\"12\" rx=\"3\" fill=\"currentColor\"></rect>";

const DEFAULT_PROMPT: const u8[:] = "Plan four days in Lisbon in March – good food, one day trip, nothing too touristy.";
const DEFAULT_ERROR_NOTE: const u8[:] = "Stream connection dropped while generating Day 2";

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:run_controls:slot0",  "demo:run_controls:slot1",
    "demo:run_controls:slot2",  "demo:run_controls:slot3",
    "demo:run_controls:slot4",  "demo:run_controls:slot5",
    "demo:run_controls:slot6",  "demo:run_controls:slot7",
    "demo:run_controls:slot8",  "demo:run_controls:slot9",
    "demo:run_controls:slot10", "demo:run_controls:slot11",
    "demo:run_controls:slot12", "demo:run_controls:slot13",
    "demo:run_controls:slot14", "demo:run_controls:slot15",
];

// --- ElementId Helpers (matching pro_eid(&self.id, ...) in run_controls.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn rc_base_eid(id_str: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id_str.len > 0 { id_str } else { "run-controls" })
}

fn loading_eid(base: u64) -> u64 { eid_key(base, "rc-loading-shell") }
fn empty_eid(base: u64) -> u64 { eid_key(base, "rc-empty-shell") }
fn outer_card_eid(base: u64) -> u64 { eid_key(base, "rc-outer-card") }
fn conv_log_scroll_eid(base: u64) -> u64 { eid_key(base, "conv-log-scroll") }
fn prompt_bubble_eid(base: u64) -> u64 { eid_key(base, "rc-prompt-bubble") }
fn composer_tray_eid(base: u64) -> u64 { eid_key(base, "rc-composer-tray") }
fn write_card_eid(base: u64) -> u64 { eid_key(base, "rc-write-card") }
fn editor_eid(base: u64) -> u64 { eid_key(base, "rc-composer-editor") }
fn editor_hit_eid(base: u64) -> u64 { eid_key(base, "rc-composer-editor-hit") }
fn caret_eid(base: u64) -> u64 { eid_key(base, "rc-inline-caret") }
fn cut_marker_eid(base: u64) -> u64 { eid_key(base, "rc-cut-marker") }
fn done_chk_eid(base: u64) -> u64 { eid_key(base, "rc-done-chk") }
fn state_lbl_eid(base: u64) -> u64 { eid_key(base, "rc-state-lbl") }
fn idle_run_queued_eid(base: u64) -> u64 { eid_key(base, "idle-run-queued") }
fn act_resume_eid(base: u64) -> u64 { eid_key(base, "act-resume") }
fn act_retry_stop_eid(base: u64) -> u64 { eid_key(base, "act-retry-stop") }
fn act_dismiss_stop_eid(base: u64) -> u64 { eid_key(base, "act-dismiss-stop") }
fn act_retry_err_eid(base: u64) -> u64 { eid_key(base, "act-retry-err") }
fn act_dismiss_err_eid(base: u64) -> u64 { eid_key(base, "act-dismiss-err") }
fn act_run_next_eid(base: u64) -> u64 { eid_key(base, "act-run-next") }
fn act_retry_done_eid(base: u64) -> u64 { eid_key(base, "act-retry-done") }
fn tray_queue_scroll_eid(base: u64) -> u64 { eid_key(base, "tray-queue-scroll") }
fn queue_fold_eid(base: u64) -> u64 { eid_key(base, "rc-queue-fold") }
fn queue_fold_phase_eid(base: u64) -> u64 { eid_key(base, "rc-queue-fold-phase") }
fn mode_strip_eid(base: u64) -> u64 { eid_key(base, "mode-pill") }
fn mode_chat_eid(base: u64) -> u64 { eid_key(base, "mode-chat") }
fn mode_act_eid(base: u64) -> u64 { eid_key(base, "mode-act") }
fn perm_trigger_eid(base: u64) -> u64 { eid_key(base, "perm-trigger") }
fn perm_trig_lbl_eid(base: u64) -> u64 { eid_key(base, "perm-trig-lbl") }
fn perm_menu_pres_eid(base: u64) -> u64 { eid_key(base, "perm-menu-pres") }
fn perm_menu_panel_eid(base: u64) -> u64 { eid_key(base, "perm-menu-panel") }
fn ctx_pct_eid(base: u64) -> u64 { eid_key(base, "rc-ctx-pct") }
fn inline_queue_btn_eid(base: u64) -> u64 { eid_key(base, "inline-queue-btn") }
fn round_stop_btn_eid(base: u64) -> u64 { eid_key(base, "round-stop-btn") }
fn round_send_btn_eid(base: u64) -> u64 { eid_key(base, "round-send-btn") }
fn round_st_hov_eid(base: u64) -> u64 { eid_key(base, "rc-round-st-hov") }
fn round_st_down_eid(base: u64) -> u64 { eid_key(base, "rc-round-st-down") }
fn toast_eid(base: u64) -> u64 { eid_key(base, "rc-toast-banner") }

fn perm_opt_eid(base: u64, perm: RunPermission) -> u64 {
    match perm {
        AskFirst => eid_key(base, "perm-opt-AskFirst"),
        AutoEdits => eid_key(base, "perm-opt-AutoEdits"),
        FullAccess => eid_key(base, "perm-opt-FullAccess"),
    }
}

fn perm_chk_eid(base: u64, perm: RunPermission) -> u64 {
    match perm {
        AskFirst => eid_key(base, "perm-chk-AskFirst"),
        AutoEdits => eid_key(base, "perm-chk-AutoEdits"),
        FullAccess => eid_key(base, "perm-chk-FullAccess"),
    }
}

fn unq_eid(base: u64, qid: const u8[:]) -> u64 {
    var key_buf: u8[..64] = [];
    key_buf.append("unq-");
    let rem = utf8_clip(qid, 56);
    if rem > 0 { key_buf.append(qid[0..rem]); }
    eid_key(base, key_buf)
}

// --- UTF-8 Safe Bounded Buffers & String Utilities ---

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

fn is_ascii_ws(ch: u8) -> bool {
    ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r' || ch == 11 || ch == 12
}

fn trim_slice(src: const u8[:]) -> const u8[:] {
    var lo: i64 = 0;
    var hi: i64 = src.len;
    while lo < hi && is_ascii_ws(src[lo]) { lo += 1; }
    while hi > lo && is_ascii_ws(src[hi - 1]) { hi -= 1; }
    src[lo..hi]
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

fn key_is_escape(kn: const u8[:]) -> bool {
    kn == "Escape" || kn == "escape"
}

fn key_is_return(kn: const u8[:]) -> bool {
    kn == "Return" || kn == "Enter" || kn == "enter"
}

fn key_is_left(kn: const u8[:]) -> bool {
    kn == "Left" || kn == "ArrowLeft" || kn == "left"
}

fn key_is_right(kn: const u8[:]) -> bool {
    kn == "Right" || kn == "ArrowRight" || kn == "right"
}

fn rc_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.045), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

fn fmt_two_digit_secs(secs: i64) -> u8[..16] {
    let clamped = max(0, secs);
    var out: u8[..16] = [];
    out.append("0:");
    if clamped < 10 { out.push('0'); }
    out.append(str(clamped));
    out
}

// --- Public Data Types & Enums (1:1 with run_controls.rs L34-212) ---

// Execution lifecycle of `RunControls`.
enum RunControlStatus {
    // Quiet start awaiting a prompt.
    Idle,
    // Actively streaming words into the answer (default).
    Running,
    // Halted mid-answer by the user; ready to `Resume` from the exact word index.
    Stopped,
    // Interrupted by a stream/network error; ready to `Retry` from the exact word or `Dismiss`.
    Error,
    // Stream finished completely.
    Done,
}

fn default_status() -> RunControlStatus {
    RunControlStatus.Running
}

// Interaction mode in `RunControls`.
enum RunMode {
    // Conversational read-only answers (permission posture disabled).
    Chat,
    // Agentic execution mode with configurable tool/edit permissions (default).
    Act,
}

fn default_mode() -> RunMode {
    RunMode.Act
}

fn mode_key(m: RunMode) -> const u8[:] {
    match m {
        Chat => "chat",
        Act => "act",
    }
}

// Permission posture applied when `RunMode.Act` is active.
enum RunPermission {
    // Prompt before running tools or file edits (default).
    AskFirst,
    // Apply workspace edits automatically; ask before external actions.
    AutoEdits,
    // Unrestricted execution without confirmation prompts (rendered in alert red).
    FullAccess,
}

fn default_permission() -> RunPermission {
    RunPermission.AskFirst
}

fn permission_label(perm: RunPermission, zh: bool) -> const u8[:] {
    match perm {
        AskFirst => tr_zh(zh, "Ask first", "每次询问"),
        AutoEdits => tr_zh(zh, "Auto-edit", "自动编辑"),
        FullAccess => tr_zh(zh, "Full access", "完全权限"),
    }
}

fn permission_description(perm: RunPermission, zh: bool) -> const u8[:] {
    match perm {
        AskFirst => tr_zh(
            zh,
            "Confirm before running commands or external tools",
            "执行命令或外部工具前均需确认",
        ),
        AutoEdits => tr_zh(
            zh,
            "Apply file edits automatically; ask before network actions",
            "自动写入文件修改，网络与外部操作前询问",
        ),
        FullAccess => tr_zh(
            zh,
            "Run commands, edits, and integrations without asking",
            "无需询问直接执行命令、编辑与外部集成",
        ),
    }
}

// Agent identity displayed on the current turn of `RunControls`.
struct RunAgentSpec {
    id: u8[..64] = [],
    name: u8[..64] = [],
}

fn agent_spec_new(id_s: const u8[:], name_s: const u8[:]) -> RunAgentSpec {
    RunAgentSpec {
        id: buf64(id_s),
        name: buf64(name_s),
    }
}

// Inline steer note anchored at a word index in the streamed answer.
struct RunSteerChip {
    word_index: i64 = 0,
    text: u8[..160] = [],
}

fn steer_chip_new(word_index: i64, text_s: const u8[:]) -> RunSteerChip {
    RunSteerChip {
        word_index: max(0, word_index),
        text: buf160(text_s),
    }
}

// Message waiting in the tray above the composer until the current run finishes.
struct RunQueuedMessage {
    id: u8[..32] = [],
    text: u8[..160] = [],
}

fn queued_message_new(id_s: const u8[:], text_s: const u8[:]) -> RunQueuedMessage {
    RunQueuedMessage {
        id: buf32(id_s),
        text: buf160(text_s),
    }
}

// Typed events emitted by `RunControls`.
enum RunControlsEvent {
    Sent { text: u8[..256] },
    Steered { word_index: i64, text: u8[..160] },
    Queued { id: u8[..32], text: u8[..160] },
    Unqueued { id: u8[..32] },
    Stopped { word_index: i64 },
    Resumed { word_index: i64 },
    Retried { from_word: i64 },
    Dismissed,
    ModeChanged { mode: RunMode },
    PermissionChanged { permission: RunPermission },
}

// --- Word Stream Tokenizer (1:1 with split_stream_words & default_answer_text in run_controls.rs L1809-1824) ---

struct WordSpan {
    off: i32 = 0,
    len: i32 = 0,
    is_para_break: bool = false,
}

fn append_word_arena(arena: u8[..4096]&, slice: const u8[:]) -> i32, i32 {
    let off = arena.len as i32;
    let rem = WORD_ARENA_CAP - arena.len;
    let n = utf8_clip(slice, rem);
    if n > 0 { arena.append(slice[0..n]); }
    return off, n as i32;
}

fn tokenize_into_spans(
    raw: const u8[:],
    arena: u8[..4096]&,
    spans: WordSpan[..320]&,
    clear_existing: bool,
) {
    if clear_existing {
        arena.resize(0);
        spans.resize(0);
    }
    var pos: i64 = 0;
    let total = raw.len;
    var p_idx: i64 = 0;

    while pos <= total {
        var split_end = total;
        var scan = pos;
        while scan + 1 < total {
            if raw[scan] == '\n' && raw[scan + 1] == '\n' {
                split_end = scan;
                break;
            }
            scan += 1;
        }

        if p_idx > 0 && spans.len < MAX_WORDS {
            let b_off, b_len = append_word_arena(arena, "\n\n");
            let idx_b = spans.len;
            spans.resize(idx_b + 1, WordSpan {});
            spans[idx_b] = WordSpan { off: b_off, len: b_len, is_para_break: true };
        }

        var wp = pos;
        while wp < split_end {
            while wp < split_end && is_ascii_ws(raw[wp]) { wp += 1; }
            if wp >= split_end { break; }
            let w_start = wp;
            while wp < split_end && !is_ascii_ws(raw[wp]) { wp += 1; }
            if spans.len < MAX_WORDS {
                let w_off, w_len = append_word_arena(arena, raw[w_start..wp]);
                let idx_w = spans.len;
                spans.resize(idx_w + 1, WordSpan {});
                spans[idx_w] = WordSpan { off: w_off, len: w_len, is_para_break: false };
            }
        }

        p_idx += 1;
        if split_end >= total { break; }
        pos = split_end + 2;
    }
}

// Public word splitter matching Rust `split_stream_words` (preserves `"\n\n"` paragraph breaks).
fn split_stream_words(text: const u8[:]) -> u8[..48][..256] {
    var arena: u8[..4096] = [];
    var spans: WordSpan[..320] = [];
    tokenize_into_spans(text, arena, spans, true);
    let count = min(spans.len, MAX_PUBLIC_WORDS);
    var out: u8[..48][..256] = [];
    out.resize(count, []);
    var idx: i64 = 0;
    while idx < count {
        let sp = spans[idx];
        if sp.is_para_break {
            out[idx] = buf48("\n\n");
        } else {
            let lo = sp.off as i64;
            let hi = (sp.off + sp.len) as i64;
            out[idx] = buf48(arena[lo..hi]);
        }
        idx += 1;
    }
    out
}

fn default_answer_text() -> const u8[:] {
    "Day 1 – Alfama and Graça. Start at the Miradouro da Senhora do Monte before the crowds, then walk down through Graça to a late lunch at a tasca near the Feira da Ladra.\n\nThree days it is – the market moves to Day 1's afternoon.\n\nDay 2 – Day trip to Setúbal. Grilled cuttlefish by the harbour, a boat out to the Arrábida coves, and Moscatel tasting in Azeitão on the way back.\n\nDay 3 – Príncipe Real and Estrela. Pastries at morning opening, independent bookshops, a quiet garden stroll, and seafood rice tucked off Rua das Flores."
}

// --- RunControls Component State & Public API ---

struct RunControls {
    id_buf: u8[..64] = [],
    agent: RunAgentSpec = RunAgentSpec {},
    has_prompt: bool = true,
    prompt_buf: u8[..256] = [],
    word_arena: u8[..4096] = [],
    word_spans: WordSpan[..320] = [],
    word_cursor: i64 = 52,
    status: RunControlStatus = RunControlStatus.Running,
    error_note: u8[..160] = [],
    steers: RunSteerChip[..16] = [],
    steer_slides: kui_ui::Slide[..16] = [],
    queue: RunQueuedMessage[..16] = [],
    queue_slides: kui_ui::Slide[..16] = [],
    last_queue: RunQueuedMessage[..4] = [],
    done_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    mode: RunMode = RunMode.Act,
    permission: RunPermission = RunPermission.AskFirst,
    perm_menu_open: bool = false,
    context_used: f32 = 0.44,
    took_secs: i64 = 14,
    words_per_sec: f32 = 7.5,
    stream_accum: f32 = 0.0,
    started_at: f64 = -1.0,
    has_last_frame: bool = false,
    last_frame_secs: f64 = 0.0,
    next_seq: i64 = 2,
    editor: kui::Editor = kui::Editor { id: 0, mode: kui::InputMode.Single, .. },
    editor_focused: bool = false,
    loading: bool = false,
    empty: bool = false,
    measured_width: f32 = 540.0,
    last_vp_w: f32 = 0.0,
    has_toast: bool = false,
    toast_msg: u8[..128] = [],
    toast_timer: kui::ProToastTimer = kui::ProToastTimer {},
    event_log: RunControlsEvent[..16] = [],
}

fn push_event(rc: RunControls&, ev: RunControlsEvent) {
    if rc.event_log.len >= MAX_EVENTS {
        var idx: i64 = 1;
        while idx < rc.event_log.len {
            rc.event_log[idx - 1] = rc.event_log[idx];
            idx += 1;
        }
        rc.event_log.pop();
    }
    let pos = rc.event_log.len;
    rc.event_log.resize(pos + 1, RunControlsEvent.Dismissed);
    rc.event_log[pos] = ev;
}

// Create `RunControls` preloaded with the `"Trip planner"` live streamed Lisbon itinerary.
fn new(id_str: const u8[:] = "run-controls") -> RunControls {
    let effective_id: const u8[:] = if id_str.len > 0 { id_str } else { "run-controls" };
    let base = rc_base_eid(effective_id);
    let now = kui_ui::now_secs();
    var rc = RunControls {
        id_buf: buf64(effective_id),
        agent: agent_spec_new("claude-travel", "Trip planner"),
        has_prompt: true,
        prompt_buf: buf256(DEFAULT_PROMPT),
        word_cursor: 52,
        status: RunControlStatus.Running,
        error_note: buf160(DEFAULT_ERROR_NOTE),
        done_clock: kui_ui::phase_clock_new(),
        mode: RunMode.Act,
        permission: RunPermission.AskFirst,
        perm_menu_open: false,
        context_used: 0.44,
        took_secs: 14,
        words_per_sec: 7.5,
        stream_accum: 0.0,
        started_at: now,
        has_last_frame: false,
        last_frame_secs: 0.0,
        next_seq: 2,
        editor: kui::Editor {
            id: editor_eid(base),
            mode: kui::InputMode.Single,
            placeholder: "Steer the agent, or queue what's next…",
            ..
        },
        editor_focused: false,
        loading: false,
        empty: false,
        measured_width: 540.0,
        last_vp_w: 0.0,
        has_toast: false,
        toast_msg: [],
        toast_timer: kui::ProToastTimer {},
        ..
    };
    tokenize_into_spans(default_answer_text(), rc.word_arena, rc.word_spans, true);
    rc.word_cursor = min(52, rc.word_spans.len);

    rc.steers.resize(1, RunSteerChip {});
    rc.steer_slides.resize(1, kui_ui::Slide {});
    rc.steers[0] = steer_chip_new(35, "Keep it to three days");
    rc.steer_slides[0] = kui_ui::slide_new(0.0);

    rc.queue.resize(1, RunQueuedMessage {});
    rc.queue_slides.resize(1, kui_ui::Slide {});
    rc.queue[0] = queued_message_new("q1", "Add a packing list for March weather");
    rc.queue_slides[0] = kui_ui::slide_new(0.0);
    rc.last_queue.resize(1, RunQueuedMessage {});
    rc.last_queue[0] = rc.queue[0];

    rc
}

// --- Fluent Builders (1:1 with run_controls.rs L319-398) ---

fn with_agent(rc_in: RunControls, id_s: const u8[:], name_s: const u8[:]) -> RunControls {
    var rc = rc_in;
    rc.agent = agent_spec_new(id_s, name_s);
    rc
}

fn with_agent(rc_in: RunControls, ag: RunAgentSpec) -> RunControls {
    var rc = rc_in;
    rc.agent = ag;
    rc
}

fn with_prompt(rc_in: RunControls, prompt: const u8[:]) -> RunControls {
    var rc = rc_in;
    if prompt.len > 0 {
        rc.has_prompt = true;
        rc.prompt_buf = buf256(prompt);
    } else {
        rc.has_prompt = false;
        rc.prompt_buf.resize(0);
    }
    rc
}

fn with_prompt(rc_in: RunControls, prompt: const u8[:], show: bool) -> RunControls {
    var rc = rc_in;
    if show && prompt.len > 0 {
        rc.has_prompt = true;
        rc.prompt_buf = buf256(prompt);
    } else {
        rc.has_prompt = false;
        rc.prompt_buf.resize(0);
    }
    rc
}

fn without_prompt(rc_in: RunControls) -> RunControls {
    var rc = rc_in;
    rc.has_prompt = false;
    rc.prompt_buf.resize(0);
    rc
}

fn with_answer(rc_in: RunControls, answer: const u8[:]) -> RunControls {
    var rc = rc_in;
    tokenize_into_spans(answer, rc.word_arena, rc.word_spans, true);
    if rc.status == RunControlStatus.Done {
        rc.word_cursor = rc.word_spans.len;
    } else {
        rc.word_cursor = min(rc.word_cursor, rc.word_spans.len);
    }
    rc
}

fn with_status(rc_in: RunControls, st: RunControlStatus) -> RunControls {
    var rc = rc_in;
    rc.status = st;
    if st == RunControlStatus.Done {
        rc.word_cursor = rc.word_spans.len;
    } else if st == RunControlStatus.Idle {
        rc.word_cursor = 0;
    }
    rc
}

fn with_steers(rc_in: RunControls, list: const RunSteerChip[:]) -> RunControls {
    var rc = rc_in;
    let n = min(list.len, MAX_STEERS);
    rc.steers.resize(n, RunSteerChip {});
    rc.steer_slides.resize(n, kui_ui::Slide {});
    var idx: i64 = 0;
    while idx < n {
        rc.steers[idx] = list[idx];
        rc.steer_slides[idx] = kui_ui::slide_new(0.0);
        idx += 1;
    }
    rc
}

fn with_queue(rc_in: RunControls, list: const RunQueuedMessage[:]) -> RunControls {
    var rc = rc_in;
    let n = min(list.len, MAX_QUEUE);
    rc.queue.resize(n, RunQueuedMessage {});
    rc.queue_slides.resize(n, kui_ui::Slide {});
    let snap_n = min(n, 4);
    rc.last_queue.resize(snap_n, RunQueuedMessage {});
    var idx: i64 = 0;
    while idx < n {
        rc.queue[idx] = list[idx];
        rc.queue_slides[idx] = kui_ui::slide_new(0.0);
        if idx < snap_n {
            rc.last_queue[idx] = list[idx];
        }
        idx += 1;
    }
    rc
}

fn with_mode(rc_in: RunControls, m: RunMode) -> RunControls {
    var rc = rc_in;
    rc.mode = m;
    if m == RunMode.Chat {
        rc.perm_menu_open = false;
    }
    rc
}

fn with_permission(rc_in: RunControls, perm: RunPermission) -> RunControls {
    var rc = rc_in;
    rc.permission = perm;
    rc
}

fn with_context_used(rc_in: RunControls, ratio: f32) -> RunControls {
    var rc = rc_in;
    rc.context_used = kui_ui::clamp01(ratio);
    rc
}

fn with_loading(rc_in: RunControls, loading: bool) -> RunControls {
    var rc = rc_in;
    rc.loading = loading;
    rc
}

fn with_empty(rc_in: RunControls, empty: bool) -> RunControls {
    var rc = rc_in;
    rc.empty = empty;
    rc
}

fn with_error_note(rc_in: RunControls, note: const u8[:]) -> RunControls {
    var rc = rc_in;
    rc.error_note = buf160(note);
    rc
}

fn with_draft(rc_in: RunControls, draft: const u8[:]) -> RunControls {
    var rc = rc_in;
    kui::set_text(rc.editor, draft);
    rc
}

// --- Read-Only Accessors (1:1 with run_controls.rs L400-418) ---

fn id(rc: const RunControls&) -> const u8[:] { rc.id_buf }
fn status(rc: const RunControls&) -> RunControlStatus { rc.status }
fn word_cursor(rc: const RunControls&) -> i64 { rc.word_cursor }
fn word_count(rc: const RunControls&) -> i64 { rc.word_spans.len }
fn mode(rc: const RunControls&) -> RunMode { rc.mode }
fn permission(rc: const RunControls&) -> RunPermission { rc.permission }
fn context_used(rc: const RunControls&) -> f32 { rc.context_used }
fn agent(rc: const RunControls&) -> RunAgentSpec { rc.agent }
fn prompt(rc: const RunControls&) -> const u8[:] { rc.prompt_buf }
fn has_prompt(rc: const RunControls&) -> bool { rc.has_prompt }
fn steers(rc: const RunControls&) -> const RunSteerChip[:] { rc.steers }
fn queue(rc: const RunControls&) -> const RunQueuedMessage[:] { rc.queue }
fn draft(rc: const RunControls&) -> const u8[:] { kui::text_value(rc.editor) }
fn is_perm_menu_open(rc: const RunControls&) -> bool { rc.perm_menu_open }
fn is_loading(rc: const RunControls&) -> bool { rc.loading }
fn is_empty(rc: const RunControls&) -> bool { rc.empty }
fn events(rc: const RunControls&) -> const RunControlsEvent[:] { rc.event_log }

fn drain_events(rc: RunControls&) -> RunControlsEvent[..16] {
    let n = rc.event_log.len;
    var out: RunControlsEvent[..16] = [];
    out.resize(n, RunControlsEvent.Dismissed);
    var idx: i64 = 0;
    while idx < n {
        out[idx] = rc.event_log[idx];
        idx += 1;
    }
    rc.event_log.resize(0);
    out
}

// --- Lifecycle & Control Mutations (1:1 with run_controls.rs L484-661) ---

fn show_toast(rc: RunControls&, msg: const u8[:]) {
    let now = kui_ui::now_secs();
    rc.has_toast = true;
    rc.toast_msg = buf128(msg);
    rc.toast_timer = kui::ProToastTimer {
        started: now,
        paused: 0.0,
        hover_start: -1.0,
    };
}

fn snapshot_queue_for_fold(rc: RunControls&) {
    let snap_n = min(rc.queue.len, 4);
    if snap_n > 0 {
        rc.last_queue.resize(snap_n, RunQueuedMessage {});
        var idx: i64 = 0;
        while idx < snap_n {
            rc.last_queue[idx] = rc.queue[idx];
            idx += 1;
        }
    }
}

fn submit_primary_draft(rc: RunControls&, raw: const u8[:], rm: bool = false) {
    if rc.status == RunControlStatus.Running {
        rc.steer_now(raw, rm);
    } else {
        rc.send_new_turn(raw);
    }
}

// Inject a mid-answer steer at the exact current `word_cursor`.
fn steer_now(rc: RunControls&, raw: const u8[:], rm: bool = false) {
    let trimmed = trim_slice(raw);
    if trimmed.len == 0 { return; }

    let at = min(rc.word_cursor, rc.word_spans.len);
    let steer_text = buf160(trimmed);

    if rc.steers.len < MAX_STEERS {
        var st_slide = kui_ui::slide_new(8.0);
        st_slide.duration(0.0, 0.22, rm);
        let s_idx = rc.steers.len;
        rc.steers.resize(s_idx + 1, RunSteerChip {});
        rc.steer_slides.resize(s_idx + 1, kui_ui::Slide {});
        rc.steers[s_idx] = RunSteerChip { word_index: at, text: steer_text };
        rc.steer_slides[s_idx] = st_slide;
    }

    // Build extra steer response sentence & splice into `word_spans` at `at`
    var extra_raw: u8[..320] = [];
    extra_raw.append("\n\nGot it (");
    let trim_clip = utf8_clip(trimmed, 160);
    if trim_clip > 0 { extra_raw.append(trimmed[0..trim_clip]); }
    extra_raw.append(") – adjusting the remaining itinerary around that preference right away.");

    var extra_spans: WordSpan[..320] = [];
    tokenize_into_spans(extra_raw, rc.word_arena, extra_spans, false);

    let old_len = rc.word_spans.len;
    let ins_n = min(extra_spans.len, MAX_WORDS - old_len);
    if ins_n > 0 {
        let new_len = old_len + ins_n;
        rc.word_spans.resize(new_len, WordSpan {});
        var shift_i = old_len - 1;
        while shift_i >= at {
            rc.word_spans[shift_i + ins_n] = rc.word_spans[shift_i];
            shift_i -= 1;
        }
        var ins_i: i64 = 0;
        while ins_i < ins_n {
            rc.word_spans[at + ins_i] = extra_spans[ins_i];
            ins_i += 1;
        }
    }

    rc.context_used = kui_ui::clampf(rc.context_used + 0.04, 0.0, 0.99);
    push_event(rc, RunControlsEvent.Steered { word_index: at, text: steer_text });
}

// Queue a follow-up message for after the current run (`Alt+Return` / `Option+Return`).
fn queue_message(rc: RunControls&, raw: const u8[:], rm: bool = false) {
    let trimmed = trim_slice(raw);
    if trimmed.len == 0 { return; }

    var qid_buf: u8[..32] = [];
    qid_buf.append("q-");
    qid_buf.append(str(rc.next_seq));
    rc.next_seq += 1;

    let q_text = buf160(trimmed);
    if rc.queue.len < MAX_QUEUE {
        var q_slide = kui_ui::slide_new(8.0);
        q_slide.duration(0.0, 0.22, rm);
        let q_idx = rc.queue.len;
        rc.queue.resize(q_idx + 1, RunQueuedMessage {});
        rc.queue_slides.resize(q_idx + 1, kui_ui::Slide {});
        rc.queue[q_idx] = RunQueuedMessage { id: qid_buf, text: q_text };
        rc.queue_slides[q_idx] = q_slide;
        rc.snapshot_queue_for_fold();
    }

    push_event(rc, RunControlsEvent.Queued { id: qid_buf, text: q_text });
}

// Remove a queued message by `id`.
fn remove_queued(rc: RunControls&, target_id: const u8[:]) {
    var removed = false;
    var write_i: i64 = 0;
    var read_i: i64 = 0;
    let total = rc.queue.len;
    while read_i < total {
        if rc.queue[read_i].id == target_id {
            removed = true;
        } else {
            if write_i != read_i {
                rc.queue[write_i] = rc.queue[read_i];
                rc.queue_slides[write_i] = rc.queue_slides[read_i];
            }
            write_i += 1;
        }
        read_i += 1;
    }
    if removed {
        if write_i > 0 {
            rc.queue.resize(write_i);
            rc.queue_slides.resize(write_i);
            rc.snapshot_queue_for_fold();
        } else {
            // Preserve `last_queue` snapshot so `pro_fold` smoothly collapses the tray
            rc.queue.resize(0);
            rc.queue_slides.resize(0);
        }
        push_event(rc, RunControlsEvent.Unqueued { id: buf32(target_id) });
    }
}

// Start a fresh turn with `raw` as the prompt.
fn send_new_turn(rc: RunControls&, raw: const u8[:]) {
    let trimmed = trim_slice(raw);
    if trimmed.len == 0 { return; }

    let prompt_ss = buf256(trimmed);
    rc.has_prompt = true;
    rc.prompt_buf = prompt_ss;
    rc.steers.resize(0);
    rc.steer_slides.resize(0);

    var reply: u8[..512] = [];
    reply.append("Here is a tailored plan for \"");
    let p_clip = utf8_clip(trimmed, 180);
    if p_clip > 0 { reply.append(trimmed[0..p_clip]); }
    reply.append("\":\n\n1. Start early with local neighbourhood spots and reserve ahead for dinner.\n2. Keep afternoon transitions light with walkable stops, backup indoor options, and clear timing buffers.");

    tokenize_into_spans(reply, rc.word_arena, rc.word_spans, true);
    rc.word_cursor = min(2, rc.word_spans.len);
    rc.stream_accum = 0.0;
    rc.status = RunControlStatus.Running;
    rc.has_last_frame = true;
    rc.last_frame_secs = kui_ui::now_secs();
    rc.context_used = kui_ui::clampf(rc.context_used + 0.06, 0.0, 0.99);
    push_event(rc, RunControlsEvent.Sent { text: prompt_ss });
}

// Pop and run the next queued message with its actual text.
fn run_next_queued(rc: RunControls&) {
    if rc.queue.len == 0 { return; }
    let next_msg = rc.queue[0];
    var shift_i: i64 = 1;
    while shift_i < rc.queue.len {
        rc.queue[shift_i - 1] = rc.queue[shift_i];
        rc.queue_slides[shift_i - 1] = rc.queue_slides[shift_i];
        shift_i += 1;
    }
    rc.queue.resize(rc.queue.len - 1);
    rc.queue_slides.resize(rc.queue_slides.len - 1);
    if rc.queue.len > 0 {
        rc.snapshot_queue_for_fold();
    }
    rc.send_new_turn(next_msg.text);
}

// Stop the stream immediately, preserving `word_cursor` for exact-word `resume_run`.
fn stop_run(rc: RunControls&) {
    if rc.status == RunControlStatus.Running {
        rc.status = RunControlStatus.Stopped;
        rc.has_last_frame = false;
        push_event(rc, RunControlsEvent.Stopped { word_index: rc.word_cursor });
    }
}

// Resume a stopped/failed stream from the exact `word_cursor` where it stopped.
fn resume_run(rc: RunControls&) {
    if rc.status == RunControlStatus.Stopped || rc.status == RunControlStatus.Error {
        if rc.word_cursor >= rc.word_spans.len {
            rc.word_cursor = 0;
        }
        rc.status = RunControlStatus.Running;
        rc.stream_accum = 0.0;
        rc.has_last_frame = true;
        rc.last_frame_secs = kui_ui::now_secs();
        push_event(rc, RunControlsEvent.Resumed { word_index: rc.word_cursor });
    }
}

// Trigger a mid-stream connection drop to inspect error recovery (`Retry` / `Dismiss`).
fn simulate_error(rc: RunControls&) {
    rc.status = RunControlStatus.Error;
    rc.has_last_frame = false;
}

// Retry from the exact word on `Error`, or restart from word `0` when `Stopped` / `Done`.
fn retry_run(rc: RunControls&) {
    var from_word: i64 = 0;
    if rc.status == RunControlStatus.Error {
        let max_idx = if rc.word_spans.len > 0 { rc.word_spans.len - 1 } else { 0 };
        from_word = min(rc.word_cursor, max_idx);
        rc.word_cursor = from_word;
    } else {
        rc.word_cursor = 0;
        from_word = 0;
    }
    rc.status = RunControlStatus.Running;
    rc.stream_accum = 0.0;
    rc.has_last_frame = true;
    rc.last_frame_secs = kui_ui::now_secs();
    push_event(rc, RunControlsEvent.Retried { from_word: from_word });
}

// Dismiss a stopped or failed turn back to `Idle`.
fn dismiss_turn(rc: RunControls&) {
    rc.status = RunControlStatus.Idle;
    rc.has_prompt = false;
    rc.prompt_buf.resize(0);
    rc.word_cursor = 0;
    rc.steers.resize(0);
    rc.steer_slides.resize(0);
    rc.has_last_frame = false;
    push_event(rc, RunControlsEvent.Dismissed);
}

// Set `Chat` or `Act` mode.
fn set_mode(rc: RunControls&, m: RunMode) {
    if rc.mode != m {
        rc.mode = m;
        if m == RunMode.Chat {
            rc.perm_menu_open = false;
        }
        push_event(rc, RunControlsEvent.ModeChanged { mode: m });
    }
}

// Set the permission posture.
fn set_permission(rc: RunControls&, perm: RunPermission) {
    rc.perm_menu_open = false;
    if rc.permission != perm {
        rc.permission = perm;
        push_event(rc, RunControlsEvent.PermissionChanged { permission: perm });
    }
}

// --- Focus & Interaction Handling ---

fn is_rc_focused(ui: const kui_ui::Ui&, base: u64, rc: const RunControls&) -> bool {
    let foc = ui.focused_eid;
    if foc == 0 { return false; }
    if foc == base
        || foc == outer_card_eid(base)
        || foc == conv_log_scroll_eid(base)
        || foc == rc.editor.id
        || foc == editor_hit_eid(base)
        || foc == mode_chat_eid(base)
        || foc == mode_act_eid(base)
        || foc == perm_trigger_eid(base)
        || foc == perm_opt_eid(base, RunPermission.AskFirst)
        || foc == perm_opt_eid(base, RunPermission.AutoEdits)
        || foc == perm_opt_eid(base, RunPermission.FullAccess)
        || foc == inline_queue_btn_eid(base)
        || foc == round_stop_btn_eid(base)
        || foc == round_send_btn_eid(base)
        || foc == idle_run_queued_eid(base)
        || foc == act_resume_eid(base)
        || foc == act_retry_stop_eid(base)
        || foc == act_dismiss_stop_eid(base)
        || foc == act_retry_err_eid(base)
        || foc == act_dismiss_err_eid(base)
        || foc == act_run_next_eid(base)
        || foc == act_retry_done_eid(base)
    {
        return true;
    }
    var qi: i64 = 0;
    while qi < rc.queue.len {
        if foc == unq_eid(base, rc.queue[qi].id) {
            return true;
        }
        qi += 1;
    }
    false
}

fn handle_interactions(rc: RunControls&, ui: kui_ui::Ui&, base: u64, rm: bool) {
    // Sync per-instance editor id
    let ed_id = editor_eid(base);
    if rc.editor.id != ed_id {
        rc.editor.id = ed_id;
        rc.editor.mode = kui::InputMode.Single;
    }

    // 1. Clicking editor container focuses the real `kui::Editor` and closes perm popover
    let hit_id = editor_hit_eid(base);
    if ui.was_clicked(hit_id) || ui.is_pressed(hit_id) {
        ui.set_focus(rc.editor.id, false);
        rc.perm_menu_open = false;
    }

    // Track editor focus transitions (closes perm popover on editor focus, matches Rust L449-457)
    let now_ed_focused = ui.is_focused(rc.editor.id);
    if now_ed_focused && (!rc.editor_focused || ui.was_clicked(rc.editor.id)) {
        rc.perm_menu_open = false;
    }
    rc.editor_focused = now_ed_focused;

    // 2. Scan keyboard & outside-click events once
    var has_alt_return = false;
    var has_plain_enter_alias = false;
    var has_escape = false;
    var has_left = false;
    var has_right = false;
    var clicked_outside_perm = false;

    let trig_b = ui.bounds_of(perm_trigger_eid(base));
    let panel_b = ui.bounds_of(perm_menu_panel_eid(base));

    var ev_i: i64 = 0;
    while ev_i < ui.events.len {
        let ev = ui.events[ev_i];
        if ev.kind == kui_ui::UiEventKind.KeyDown {
            let kn = ui.event_key_name(ev);
            if ev.alt && key_is_return(kn) {
                has_alt_return = true;
            } else if !ev.alt && (kn == "Enter" || kn == "enter") {
                has_plain_enter_alias = true;
            } else if key_is_escape(kn) {
                has_escape = true;
            } else if key_is_left(kn) {
                has_left = true;
            } else if key_is_right(kn) {
                has_right = true;
            }
        } else if ev.kind == kui_ui::UiEventKind.MouseDown && rc.perm_menu_open {
            let pt = kui_ui::point(ev.x, ev.y);
            let in_trig = trig_b.size.width > 0.0 && trig_b.contains(pt);
            let in_panel = panel_b.size.width > 0.0 && panel_b.contains(pt);
            if panel_b.size.width > 0.0 && !in_trig && !in_panel {
                clicked_outside_perm = true;
            }
        }
        ev_i += 1;
    }

    // 3. Outside-click dismissal for floating permission popover
    if clicked_outside_perm {
        rc.perm_menu_open = false;
    }

    // 4. Real `kui::Editor` input handling (`Return` steers/sends, `Alt+Return` queues, `Escape` stops/closes)
    var consumed_escape = false;
    var consumed_alt_return = false;
    if now_ed_focused {
        let ed_ev = kui::edit_input(rc.editor, ui);
        if has_alt_return {
            let draft_trim = trim_slice(kui::text_value(rc.editor));
            if draft_trim.len > 0 {
                let draft_copy = buf256(draft_trim);
                rc.queue_message(draft_copy, rm);
                kui::set_text(rc.editor, "");
            }
            consumed_alt_return = true;
        } else if ed_ev == kui::EditEvent.Submitted || has_plain_enter_alias {
            let draft_trim = trim_slice(kui::text_value(rc.editor));
            if draft_trim.len > 0 {
                let draft_copy = buf256(draft_trim);
                rc.submit_primary_draft(draft_copy, rm);
                kui::set_text(rc.editor, "");
            }
        } else if ed_ev == kui::EditEvent.Cancelled {
            consumed_escape = true;
            if rc.perm_menu_open {
                rc.perm_menu_open = false;
            } else if rc.status == RunControlStatus.Running {
                rc.stop_run();
            } else {
                ui.set_focus(base, false);
                rc.editor_focused = false;
            }
        }
    }

    // 5. Component-level keyboard shortcuts (Rust `handle_key_down` L663-692)
    let rc_focused = is_rc_focused(ui, base, rc);
    if has_alt_return && !consumed_alt_return && rc_focused {
        let draft_trim = trim_slice(kui::text_value(rc.editor));
        if draft_trim.len > 0 {
            let draft_copy = buf256(draft_trim);
            rc.queue_message(draft_copy, rm);
            kui::set_text(rc.editor, "");
            return;
        }
    }
    if has_escape && !consumed_escape {
        if rc.perm_menu_open {
            rc.perm_menu_open = false;
            return;
        } else if rc.status == RunControlStatus.Running && rc_focused {
            rc.stop_run();
            return;
        }
    }
    if !now_ed_focused && rc_focused {
        if has_left {
            rc.set_mode(RunMode.Chat);
            if ui.focused_eid == mode_act_eid(base) {
                ui.set_focus(mode_chat_eid(base), true);
            }
            return;
        }
        if has_right {
            rc.set_mode(RunMode.Act);
            if ui.focused_eid == mode_chat_eid(base) {
                ui.set_focus(mode_act_eid(base), true);
            }
            return;
        }
    }

    // 6. Permission popover option clicks (when menu is open & Act mode is active)
    let act_enabled = rc.mode == RunMode.Act;
    if rc.perm_menu_open && act_enabled {
        let perms: RunPermission[3] = [
            RunPermission.AskFirst,
            RunPermission.AutoEdits,
            RunPermission.FullAccess,
        ];
        var pi: i64 = 0;
        while pi < 3 {
            if ui.was_clicked(perm_opt_eid(base, perms[pi])) {
                rc.set_permission(perms[pi]);
                return;
            }
            pi += 1;
        }
    }

    // 7. Permission trigger toggle
    if act_enabled && ui.was_clicked(perm_trigger_eid(base)) {
        rc.perm_menu_open = !rc.perm_menu_open;
        return;
    }

    // 8. Mode toggle (`Chat` | `Act`)
    if ui.was_clicked(mode_chat_eid(base)) {
        rc.set_mode(RunMode.Chat);
        return;
    }
    if ui.was_clicked(mode_act_eid(base)) {
        rc.set_mode(RunMode.Act);
        return;
    }

    // 9. Queued message remove buttons
    var qi: i64 = 0;
    while qi < rc.queue.len {
        if ui.was_clicked(unq_eid(base, rc.queue[qi].id)) {
            let target = rc.queue[qi].id;
            rc.remove_queued(target);
            return;
        }
        qi += 1;
    }

    // 10. Composer inline `Queue  ⌥↵` button & round `Stop` / `Send` button
    let has_draft = trim_slice(kui::text_value(rc.editor)).len > 0;
    let is_running = rc.status == RunControlStatus.Running;

    if is_running && has_draft && ui.was_clicked(inline_queue_btn_eid(base)) {
        let draft_copy = buf256(trim_slice(kui::text_value(rc.editor)));
        rc.queue_message(draft_copy, rm);
        kui::set_text(rc.editor, "");
        return;
    }
    if is_running && !has_draft && ui.was_clicked(round_stop_btn_eid(base)) {
        rc.stop_run();
        return;
    }
    if has_draft && ui.was_clicked(round_send_btn_eid(base)) {
        let draft_copy = buf256(trim_slice(kui::text_value(rc.editor)));
        rc.submit_primary_draft(draft_copy, rm);
        kui::set_text(rc.editor, "");
        return;
    }

    // 11. Log panel lifecycle action buttons
    if (rc.status == RunControlStatus.Idle || !rc.has_prompt) && rc.queue.len > 0 {
        if ui.was_clicked(idle_run_queued_eid(base)) {
            rc.run_next_queued();
            return;
        }
    }
    match rc.status {
        Stopped => {
            if ui.was_clicked(act_resume_eid(base)) {
                rc.resume_run();
                return;
            }
            if ui.was_clicked(act_retry_stop_eid(base)) {
                rc.retry_run();
                return;
            }
            if ui.was_clicked(act_dismiss_stop_eid(base)) {
                rc.dismiss_turn();
                return;
            }
        },
        Error => {
            if ui.was_clicked(act_retry_err_eid(base)) {
                rc.retry_run();
                return;
            }
            if ui.was_clicked(act_dismiss_err_eid(base)) {
                rc.dismiss_turn();
                return;
            }
        },
        Done => {
            if rc.queue.len > 0 && ui.was_clicked(act_run_next_eid(base)) {
                rc.run_next_queued();
                return;
            }
            if ui.was_clicked(act_retry_done_eid(base)) {
                rc.retry_run();
                return;
            }
        },
        _ => {},
    }
}

// --- Tactile Controls (1:1 with pro_tactile / pro_btn / pro_icon_btn in pro_chrome.rs) ---

struct RcTactileSpec {
    eid: u64 = 0,
    aria: const u8[:] = "",
    radius: f32 = 7.0,
    rest_bg: kgpui::Hsla = kgpui::Hsla { .. },
    hover_bg: kgpui::Hsla = kgpui::Hsla { .. },
    border: kgpui::Hsla = kgpui::Hsla { .. },
    elevated_hover: bool = false,
    full_width: bool = false,
    has_checked: bool = false,
    checked_val: bool = false,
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
    let b = ui.bounds_of(spec.eid);
    let bw = if b.size.width > 1.0 { b.size.width } else { 64.0 };
    let bh = if b.size.height > 1.0 { b.size.height } else { 28.0 };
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
    if spec.border.a > 0.001 {
        face = face.border_1().border_color(spec.border);
    }
    if !p.dark && spec.elevated_hover && hov > 0.02 && down < 0.7 {
        let sh_a = 0.045 * hov * (1.0 - down);
        face = face.shadow(kui_ui::box_shadow(kgpui::black().opacity(sh_a), kui_ui::point(0.0, 1.0), 2.0, 0.0));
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

    if spec.full_width {
        btn = btn.w_full();
    } else {
        btn = btn.flex_none();
    }
    if spec.has_checked {
        btn = btn.checked(spec.checked_val);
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
    let elev = style_kind == kui::ProBtnStyle.Primary || style_kind == kui::ProBtnStyle.Secondary;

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
            elevated_hover: elev,
            full_width: false,
            has_checked: false,
            checked_val: false,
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
            elevated_hover: false,
            full_width: false,
            has_checked: false,
            checked_val: false,
        },
        inner,
        p,
    )
}

// --- Sub-Render Helpers ---

fn render_agent_mark(
    rc: const RunControls&,
    ui: kui_ui::Ui&,
    busy: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    var seed: u8[..160] = [];
    seed.append(rc.agent.id);
    seed.push(' ');
    seed.append(rc.agent.name);
    seed.append(" claude");
    kui::agent_avatar(ui, seed, 20.0, p.blue, busy)
}

fn new_flow_para(ui: kui_ui::Ui&) -> kui_ui::El {
    kui_ui::div(ui)
        .w_full()
        .min_w_0()
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap_x(3.5)
        .gap_y(2.0)
}

fn render_steer_pill(
    ui: kui_ui::Ui&,
    text_s: const u8[:],
    dy: f32,
    p: kui::ProPalette,
) -> kui_ui::El {
    kui_ui::div(ui)
        .relative()
        .top(dy)
        .h(20.0)
        .pl(6.0)
        .pr(8.0)
        .ml(2.0)
        .mr(2.0)
        .rounded_full()
        .bg(p.accent_soft)
        .flex_none()
        .flex_row()
        .items_center()
        .gap(4.0)
        .child(kui::pro_svg(ui, STEER_CORNER_SVG, 12.0, 24.0, p.blue))
        .child(
            kui_ui::text_el(ui, text_s)
                .text_size(12.0)
                .text_color(p.blue)
                .whitespace_nowrap()
        )
}

fn render_log_flow(
    rc: RunControls&,
    ui: kui_ui::Ui&,
    base: u64,
    elapsed_ms: f32,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let shown_limit = min(rc.word_cursor, rc.word_spans.len);
    var flow_col = kui_ui::div(ui)
        .w_full()
        .pl(24.0)
        .mt(6.0)
        .flex_col()
        .gap(10.0);

    var cur_para = new_flow_para(ui);
    var cur_para_has_items = false;

    var idx: i64 = 0;
    while idx < shown_limit {
        // Inline steer chips anchored at exact `word_index == idx`
        var st_i: i64 = 0;
        while st_i < rc.steers.len {
            if rc.steers[st_i].word_index == idx {
                var dy: f32 = 0.0;
                if !rm {
                    let y_v, y_mov = rc.steer_slides[st_i].value(rm);
                    if y_mov { ui.request_animation_frame(); }
                    dy = y_v;
                }
                cur_para = cur_para.child(render_steer_pill(ui, rc.steers[st_i].text, dy, p));
                cur_para_has_items = true;
            }
            st_i += 1;
        }

        let sp = rc.word_spans[idx];
        if sp.is_para_break {
            if cur_para_has_items {
                flow_col = flow_col.child(cur_para);
                cur_para = new_flow_para(ui);
                cur_para_has_items = false;
            }
        } else {
            let lo = sp.off as i64;
            let hi = (sp.off + sp.len) as i64;
            let word_s = rc.word_arena[lo..hi];
            cur_para = cur_para.child(
                kui_ui::text_el(ui, word_s)
                    .text_size(13.0)
                    .line_height(20.0)
                    .text_color(p.ink)
                    .whitespace_nowrap()
                    .flex_none()
            );
            cur_para_has_items = true;
        }
        idx += 1;
    }

    // Inline steer chips anchored right at `shown_limit`
    var st_tail: i64 = 0;
    while st_tail < rc.steers.len {
        if rc.steers[st_tail].word_index == shown_limit {
            var dy: f32 = 0.0;
            if !rm {
                let y_v, y_mov = rc.steer_slides[st_tail].value(rm);
                if y_mov { ui.request_animation_frame(); }
                dy = y_v;
            }
            cur_para = cur_para.child(render_steer_pill(ui, rc.steers[st_tail].text, dy, p));
            cur_para_has_items = true;
        }
        st_tail += 1;
    }

    // Inline block caret (Running) or vertical cut marker (Stopped / Error) directly after last streamed word
    match rc.status {
        Running => {
            let caret_alpha: f32 = if rm {
                0.90
            } else {
                let phase = ((elapsed_ms / 1000.0) as f64) * 6.283185307179586;
                0.45 + 0.50 * (abs(cos(phase)) as f32)
            };
            cur_para = cur_para.child(
                kui_ui::div(ui)
                    .id_u64(caret_eid(base))
                    .w(7.0)
                    .h(14.0)
                    .ml(2.0)
                    .rounded(2.0)
                    .bg(p.ink.opacity(caret_alpha))
                    .flex_none()
            );
            cur_para_has_items = true;
        },
        Stopped => {
            cur_para = cur_para.child(
                kui_ui::div(ui)
                    .id_u64(cut_marker_eid(base))
                    .w(2.0)
                    .h(14.0)
                    .ml(2.0)
                    .rounded(1.0)
                    .bg(p.faint)
                    .flex_none()
            );
            cur_para_has_items = true;
        },
        Error => {
            cur_para = cur_para.child(
                kui_ui::div(ui)
                    .id_u64(cut_marker_eid(base))
                    .w(2.0)
                    .h(14.0)
                    .ml(2.0)
                    .rounded(1.0)
                    .bg(p.red_ink)
                    .flex_none()
            );
            cur_para_has_items = true;
        },
        _ => {},
    }

    if cur_para_has_items {
        flow_col = flow_col.child(cur_para);
    }

    flow_col
}

fn render_after_row(
    rc: const RunControls&,
    ui: kui_ui::Ui&,
    base: u64,
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    match rc.status {
        Running => {
            kui_ui::div(ui)
                .w_full()
                .pl(24.0)
                .mt(10.0)
                .min_h(24.0)
                .flex_row()
                .items_center()
                .gap(5.0)
                .child(
                    kui_ui::div(ui)
                        .px_pad(5.0)
                        .py_pad(1.0)
                        .rounded(4.0)
                        .bg(p.subtle)
                        .border_1()
                        .border_color(p.line_strong)
                        .flex_none()
                        .child(
                            kui_ui::text_el(ui, "Esc")
                                .text_size(11.0)
                                .text_color(p.muted)
                                .whitespace_nowrap()
                        )
                )
                .child(
                    kui_ui::text_el(ui, tr_zh(zh, "to stop", "停止输出"))
                        .text_size(12.0)
                        .text_color(p.muted)
                        .whitespace_nowrap()
                )
        },
        Stopped => {
            kui_ui::div(ui)
                .w_full()
                .pl(24.0)
                .mt(10.0)
                .min_h(28.0)
                .flex_row()
                .flex_wrap()
                .items_center()
                .justify_between()
                .gap(8.0)
                .child(
                    kui_ui::text_el(
                        ui,
                        tr_zh(
                            zh,
                            "Paused mid-sentence—resume from the exact word",
                            "已在词位暂停，可从当前词无缝续写",
                        ),
                    )
                    .text_size(12.0)
                    .text_color(p.muted)
                )
                .child(
                    kui_ui::div(ui)
                        .flex_none()
                        .flex_row()
                        .items_center()
                        .gap(4.0)
                        .child(render_pro_btn_tactile(
                            ui,
                            act_resume_eid(base),
                            tr_zh(zh, "Resume", "继续"),
                            true,
                            kui::ProIcon.Play,
                            kui::ProBtnStyle.Primary,
                            p,
                        ))
                        .child(render_pro_btn_tactile(
                            ui,
                            act_retry_stop_eid(base),
                            tr_zh(zh, "Retry", "重试"),
                            true,
                            kui::ProIcon.Refresh,
                            kui::ProBtnStyle.Ghost,
                            p,
                        ))
                        .child(render_pro_btn_tactile(
                            ui,
                            act_dismiss_stop_eid(base),
                            tr_zh(zh, "Dismiss", "忽略"),
                            true,
                            kui::ProIcon.Close,
                            kui::ProBtnStyle.Ghost,
                            p,
                        ))
                )
        },
        Error => {
            kui_ui::div(ui)
                .w_full()
                .pl(24.0)
                .mt(10.0)
                .min_h(28.0)
                .flex_row()
                .flex_wrap()
                .items_center()
                .justify_between()
                .gap(8.0)
                .child(
                    kui_ui::text_el(ui, rc.error_note)
                        .text_size(12.0)
                        .text_color(p.red_ink)
                )
                .child(
                    kui_ui::div(ui)
                        .flex_none()
                        .flex_row()
                        .items_center()
                        .gap(4.0)
                        .child(render_pro_btn_tactile(
                            ui,
                            act_retry_err_eid(base),
                            tr_zh(zh, "Retry from here", "从断点重试"),
                            true,
                            kui::ProIcon.Refresh,
                            kui::ProBtnStyle.Primary,
                            p,
                        ))
                        .child(render_pro_btn_tactile(
                            ui,
                            act_dismiss_err_eid(base),
                            tr_zh(zh, "Dismiss", "关闭"),
                            true,
                            kui::ProIcon.Close,
                            kui::ProBtnStyle.Ghost,
                            p,
                        ))
                )
        },
        Done => {
            var wc_s: u8[..32] = [];
            wc_s.append(str(rc.word_spans.len));
            wc_s.push(' ');
            wc_s.append(tr_zh(zh, "words", "词"));

            var right_acts = kui_ui::div(ui)
                .flex_none()
                .flex_row()
                .items_center()
                .gap(6.0);
            if rc.queue.len > 0 {
                right_acts = right_acts.child(render_pro_btn_tactile(
                    ui,
                    act_run_next_eid(base),
                    tr_zh(zh, "Send Next queued", "发送排队消息"),
                    false,
                    kui::ProIcon.Play,
                    kui::ProBtnStyle.Secondary,
                    p,
                ));
            }
            right_acts = right_acts.child(render_pro_btn_tactile(
                ui,
                act_retry_done_eid(base),
                tr_zh(zh, "Retry", "重新生成"),
                true,
                kui::ProIcon.Refresh,
                kui::ProBtnStyle.Ghost,
                p,
            ));

            kui_ui::div(ui)
                .w_full()
                .pl(24.0)
                .mt(10.0)
                .min_h(28.0)
                .flex_row()
                .flex_wrap()
                .items_center()
                .justify_between()
                .gap(8.0)
                .child(
                    kui_ui::text_el(ui, wc_s)
                        .text_size(12.0)
                        .text_color(p.muted)
                        .whitespace_nowrap()
                )
                .child(right_acts)
        },
        Idle => kui_ui::div(ui),
    }
}

fn render_queue_rows(
    rc: RunControls&,
    ui: kui_ui::Ui&,
    base: u64,
    use_snapshot: bool,
    rm: bool,
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    var queue_rows = kui_ui::div(ui)
        .id_u64(tray_queue_scroll_eid(base))
        .w_full()
        .max_h(124.0)
        .overflow_y_scroll()
        .px_pad(4.0)
        .pt(2.0)
        .pb(4.0)
        .flex_col();

    let count = if use_snapshot { rc.last_queue.len } else { rc.queue.len };
    var qi: i64 = 0;
    while qi < count {
        let q_msg = if use_snapshot { rc.last_queue[qi] } else { rc.queue[qi] };
        var pos_lbl: u8[..24] = [];
        if qi == 0 {
            pos_lbl.append(tr_zh(zh, "Next", "下一条"));
        } else {
            pos_lbl.push('#');
            pos_lbl.append(str(qi + 1));
        }

        var q_dy: f32 = 0.0;
        if !use_snapshot && !rm && qi < rc.queue_slides.len {
            let y_v, y_mov = rc.queue_slides[qi].value(rm);
            if y_mov { ui.request_animation_frame(); }
            q_dy = y_v;
        }

        let rm_btn = render_pro_icon_btn_tactile(
            ui,
            unq_eid(base, q_msg.id),
            tr_zh(zh, "Remove queued prompt", "移除排队提示词"),
            kui::ProIcon.Close,
            24.0,
            p,
        );

        queue_rows = queue_rows.child(
            kui_ui::div(ui)
                .w_full()
                .relative()
                .top(q_dy)
                .h(30.0)
                .pl(8.0)
                .pr(2.0)
                .flex_row()
                .items_center()
                .gap(8.0)
                .child(kui::pro_svg(ui, QUEUE_LINES_SVG, 13.0, 24.0, p.muted))
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .overflow_hidden()
                        .child(
                            kui_ui::text_el(ui, q_msg.text)
                                .text_size(12.5)
                                .text_color(p.ink)
                                .truncate()
                        )
                )
                .child(
                    kui_ui::text_el(ui, pos_lbl)
                        .flex_none()
                        .text_size(11.5)
                        .text_color(p.faint)
                        .whitespace_nowrap()
                )
                .child(rm_btn)
        );
        qi += 1;
    }

    queue_rows
}

fn render_mode_strip(
    rc: const RunControls&,
    ui: kui_ui::Ui&,
    base: u64,
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let strip_id = mode_strip_eid(base);
    let sel_id = if rc.mode == RunMode.Chat { mode_chat_eid(base) } else { mode_act_eid(base) };
    let pill_ready = ui.bounds_of(strip_id).size.width >= 1.0 && ui.bounds_of(sel_id).size.height >= 1.0;

    let modes: RunMode[2] = [RunMode.Chat, RunMode.Act];
    let labels_en: (const u8[:])[2] = ["Chat", "Act"];
    let labels_zh: (const u8[:])[2] = ["对话", "执行"];

    var strip = kui_ui::div(ui)
        .id_u64(strip_id)
        .role(kgpui::Role.RadioGroup)
        .aria_label(tr_zh(zh, "Run mode", "运行模式"))
        .relative()
        .p(2.0)
        .rounded(7.0)
        .bg(p.subtle)
        .border_1()
        .border_color(p.line)
        .flex_none()
        .flex_row()
        .items_center()
        .child(kui::pro_pill_indicator(
            ui,
            strip_id,
            sel_id,
            5.0,
            p.card,
            p.line,
            true,
        ));

    var mi: i64 = 0;
    while mi < 2 {
        let m = modes[mi];
        let selected = rc.mode == m;
        let tab_id = if m == RunMode.Chat { mode_chat_eid(base) } else { mode_act_eid(base) };
        let lbl = tr_zh(zh, labels_en[mi], labels_zh[mi]);
        let hov = ui.is_hovered(tab_id);
        let txt_col = if selected || hov { p.ink } else { p.muted };

        var tab = kui_ui::div(ui)
            .id_u64(tab_id)
            .role(kgpui::Role.RadioButton)
            .aria_label(lbl)
            .checked(selected)
            .tab_index(if selected { 0 } else { -1 })
            .relative()
            .h(24.0)
            .px_pad(10.0)
            .rounded(5.0)
            .flex_row()
            .items_center()
            .cursor_pointer()
            .focus_ring(p.focus)
            .child(
                kui_ui::text_el(ui, lbl)
                    .text_size(12.5)
                    .font_medium()
                    .text_color(txt_col)
                    .whitespace_nowrap()
            );

        if selected && !pill_ready {
            tab = tab.bg(p.card).border_1().border_color(p.line);
        }
        strip = strip.child(tab);
        mi += 1;
    }

    strip
}

fn render_perm_control(
    rc: const RunControls&,
    ui: kui_ui::Ui&,
    base: u64,
    compact: bool,
    card_w: f32,
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let act_enabled = rc.mode == RunMode.Act;
    let is_alert_perm = act_enabled && rc.permission == RunPermission.FullAccess;
    let perm_fg = if is_alert_perm { p.red_ink } else { p.muted };
    let trig_id = perm_trigger_eid(base);
    let hov_trig = act_enabled && ui.is_hovered(trig_id);
    let label_fg = if is_alert_perm { p.red_ink } else if hov_trig { p.ink } else { p.muted };
    let pop_open = rc.perm_menu_open && act_enabled;

    var perm_aria: u8[..96] = [];
    perm_aria.append(tr_zh(zh, "Permissions", "权限策略"));
    perm_aria.append(": ");
    perm_aria.append(permission_label(rc.permission, zh));

    var perm_btn = kui_ui::div(ui)
        .id_u64(trig_id)
        .role(kgpui::Role.Button)
        .aria_label(perm_aria)
        .expanded(pop_open)
        .disabled(!act_enabled)
        .tab_index(if act_enabled { 0 } else { -1 })
        .h(28.0)
        .px_pad(8.0)
        .rounded(7.0)
        .opacity(if act_enabled { 1.0 } else { 0.45 })
        .flex_none()
        .flex_row()
        .items_center()
        .gap(5.0)
        .focus_ring(p.focus);

    if act_enabled {
        perm_btn = perm_btn
            .cursor_pointer()
            .hover_bg(if is_alert_perm { p.red_soft } else { p.hover });
    }

    perm_btn = perm_btn.child(kui::pro_icon(
        ui,
        if rc.permission == RunPermission.FullAccess { kui::ProIcon.Bolt } else { kui::ProIcon.Shield },
        14.0,
        perm_fg,
    ));

    if !compact {
        perm_btn = perm_btn.child(kui::pro_swap_label(
            ui,
            perm_trig_lbl_eid(base),
            permission_label(rc.permission, zh),
            12.5,
            label_fg,
            false,
        ));
    }

    perm_btn = perm_btn.child(kui::pro_icon(
        ui,
        if pop_open { kui::ProIcon.ChevronUp } else { kui::ProIcon.ChevronDown },
        11.0,
        perm_fg,
    ));

    // Floating `.overlay()` permission popover (`pro_popover_presence`: 200ms enter / 150ms leave)
    let pop_amt = kui::pro_phase(ui, perm_menu_pres_eid(base), pop_open, 0.20, 0.15);
    var wrap = kui_ui::div(ui)
        .relative()
        .flex_none()
        .child(perm_btn);

    if pop_open || pop_amt > 0.002 {
        let pop_w = min(272.0, max(208.0, card_w - 24.0));
        let pop_left: f32 = if compact { -72.0 } else { 0.0 };
        let dy: f32 = 5.0 * (1.0 - pop_amt);

        var menu_col = kui_ui::div(ui)
            .id_u64(perm_menu_panel_eid(base))
            .role(kgpui::Role.Menu)
            .aria_label(tr_zh(zh, "Permission posture", "权限策略菜单"))
            .w(pop_w)
            .p(4.0)
            .rounded(10.0)
            .bg(if p.dark { kui_ui::rgb(0x1f1f23) } else { p.card })
            .border_1()
            .border_color(p.line_strong)
            .shadow_lg()
            .flex_col()
            .gap(2.0);

        let all_perms: RunPermission[3] = [
            RunPermission.AskFirst,
            RunPermission.AutoEdits,
            RunPermission.FullAccess,
        ];
        var pi: i64 = 0;
        while pi < 3 {
            let pm = all_perms[pi];
            let checked = rc.permission == pm;
            let danger = pm == RunPermission.FullAccess;
            let ic_col = if danger { p.red_ink } else { p.muted };
            let ic = if danger {
                kui::ProIcon.Bolt
            } else if pm == RunPermission.AutoEdits {
                kui::ProIcon.Sparkles
            } else {
                kui::ProIcon.Shield
            };

            let opt_inner = kui_ui::div(ui)
                .w_full()
                .px_pad(8.0)
                .py_pad(6.0)
                .flex_row()
                .items_center()
                .gap(9.0)
                .child(kui::pro_icon(ui, ic, 14.0, ic_col))
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .flex_col()
                        .child(
                            kui_ui::text_el(ui, permission_label(pm, zh))
                                .text_size(12.5)
                                .font_medium()
                                .text_color(if danger { p.red_ink } else { p.ink })
                        )
                        .child(
                            kui_ui::text_el(ui, permission_description(pm, zh))
                                .text_size(11.5)
                                .text_color(p.muted)
                        )
                )
                .child(kui::pro_check_draw(
                    ui,
                    perm_chk_eid(base, pm),
                    checked,
                    15.0,
                    false,
                    if danger { p.red } else { p.primary },
                ));

            menu_col = menu_col.child(render_tactile_shell(
                ui,
                RcTactileSpec {
                    eid: perm_opt_eid(base, pm),
                    aria: permission_label(pm, zh),
                    radius: 6.0,
                    rest_bg: kgpui::transparent_black(),
                    hover_bg: p.hover,
                    border: kgpui::transparent_black(),
                    elevated_hover: false,
                    full_width: true,
                    has_checked: true,
                    checked_val: checked,
                },
                opt_inner,
                p,
            ));
            pi += 1;
        }

        let perm_overlay = kui_ui::div(ui)
            .overlay()
            .absolute()
            .bottom(34.0)
            .left(pop_left)
            .child(
                kui_ui::div(ui)
                    .relative()
                    .top(dy)
                    .opacity(pop_amt)
                    .child(menu_col)
            );
        wrap = wrap.child(perm_overlay);
    }

    wrap
}

fn render_round_action_btn(
    ui: kui_ui::Ui&,
    base: u64,
    is_running: bool,
    has_draft: bool,
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let active_stop = is_running && !has_draft;
    let active_send = has_draft;
    let btn_id = if active_stop { round_stop_btn_eid(base) } else { round_send_btn_eid(base) };
    let interactive = active_stop || active_send;

    let round_hov = kui::pro_snappy(ui, round_st_hov_eid(base), interactive && ui.is_hovered(btn_id));
    let round_down = kui::pro_snappy(ui, round_st_down_eid(base), interactive && ui.control_pressed(btn_id));
    let round_bg = kui::pro_mix_color(
        p.primary,
        kui::pro_mix_color(p.primary, p.on_primary, 0.14),
        round_hov,
    );
    let round_scale: f32 = 1.0 - 0.08 * round_down;
    let round_side: f32 = 28.0 * round_scale;
    let round_inset: f32 = (28.0 - round_side) * 0.5;

    if active_stop {
        return kui_ui::div(ui)
            .id_u64(btn_id)
            .role(kgpui::Role.Button)
            .aria_label(tr_zh(zh, "Stop the run (Esc)", "停止当前输出 (Esc)"))
            .tab_index(0)
            .size(28.0)
            .relative()
            .flex_none()
            .rounded_full()
            .cursor_pointer()
            .focus_ring(p.focus)
            .child(
                kui_ui::div(ui)
                    .absolute()
                    .left(round_inset)
                    .top(round_inset)
                    .size(round_side)
                    .rounded_full()
                    .bg(round_bg)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(kui::pro_svg(ui, STOP_SQUARE_SVG, 14.0 * round_scale, 24.0, p.on_primary))
            );
    }

    let aria_send = if is_running {
        tr_zh(zh, "Steer now (Enter)", "立即引导 (Enter)")
    } else {
        tr_zh(zh, "Send message", "发送消息")
    };
    var btn = kui_ui::div(ui)
        .id_u64(btn_id)
        .role(kgpui::Role.Button)
        .aria_label(aria_send)
        .disabled(!has_draft)
        .tab_index(if has_draft { 0 } else { -1 })
        .size(28.0)
        .relative()
        .flex_none()
        .rounded_full()
        .opacity(if has_draft { 1.0 } else { 0.24 })
        .focus_ring(p.focus);
    if has_draft {
        btn = btn.cursor_pointer();
    }

    btn.child(
        kui_ui::div(ui)
            .absolute()
            .left(if has_draft { round_inset } else { 0.0 })
            .top(if has_draft { round_inset } else { 0.0 })
            .size(if has_draft { round_side } else { 28.0 })
            .rounded_full()
            .bg(if has_draft { round_bg } else { p.primary })
            .flex_row()
            .items_center()
            .justify_center()
            .child(kui::pro_icon(ui, kui::ProIcon.ArrowUp, 14.0, p.on_primary))
    )
}

fn attach_overlay_toast(
    rc: RunControls&,
    ui: kui_ui::Ui&,
    base: u64,
    now: f64,
    root_el: kui_ui::El,
) -> kui_ui::El {
    if !rc.has_toast || rc.toast_msg.len == 0 { return root_el; }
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

// --- Main Render Entrypoint (1:1 with impl Render for RunControls) ---

fn render(rc: RunControls&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = is_zh(ui);
    let base = rc_base_eid(rc.id_buf);
    let now = kui_ui::now_secs();
    if rc.started_at < 0.0 {
        rc.started_at = now;
    }

    // Responsive width sensing (breakpoint < 420.0, 1:1 with run_controls.rs L710-712, L1788-1803)
    let measured = ui.bounds_of(base).size.width;
    let vp_changed = abs(ui.viewport_w - rc.last_vp_w) > 0.5;
    rc.last_vp_w = ui.viewport_w;
    let width: f32 = if measured > 10.0 && !vp_changed {
        measured
    } else if ui.viewport_w > 10.0 {
        ui.viewport_w
    } else {
        rc.measured_width
    };
    if abs(rc.measured_width - width) > 1.0 {
        rc.measured_width = width;
        ui.request_animation_frame();
    }
    let compact = width < 420.0;
    let card_w = min(520.0, max(160.0, width));
    let prompt_max_w = max(100.0, (card_w - 32.0) * 0.84);

    var aria_lbl: u8[..96] = [];
    aria_lbl.append(rc.agent.name);
    aria_lbl.append(" run");

    // 1. Loading skeleton state (run_controls.rs L714-739)
    if rc.loading {
        let elapsed_ms = max(0.0, ((now - rc.started_at) * 1000.0) as f32);
        let sweep = frac_f32(elapsed_ms / 1500.0);
        if !rm { ui.request_animation_frame(); }
        let skel_cap = max(80.0, card_w - 32.0);
        return kui_ui::div(ui)
            .id_u64(base)
            .role(kgpui::Role.Region)
            .aria_label(aria_lbl)
            .w_full()
            .min_w_0()
            .flex_row()
            .justify_center()
            .child(
                kui_ui::div(ui)
                    .id_u64(loading_eid(base))
                    .w_full()
                    .max_w(520.0)
                    .rounded(10.0)
                    .bg(p.card)
                    .border_1()
                    .border_color(p.line)
                    .p(16.0)
                    .flex_col()
                    .gap(12.0)
                    .child(kui::pro_skeleton_bar_shimmer(ui, min(280.0, skel_cap), 36.0, 10.0, sweep + 0.10))
                    .child(kui::pro_skeleton_bar_shimmer(ui, min(420.0, skel_cap), 110.0, 8.0, sweep + 0.35))
                    .child(kui::pro_skeleton_bar_shimmer(ui, min(480.0, skel_cap), 96.0, 8.0, sweep + 0.65))
            );
    }

    // 2. Empty state (run_controls.rs L741-760)
    if rc.empty {
        return kui_ui::div(ui)
            .id_u64(base)
            .role(kgpui::Role.Region)
            .aria_label(aria_lbl)
            .w_full()
            .min_w_0()
            .rounded(10.0)
            .bg(p.card)
            .border_1()
            .border_color(p.line)
            .child(
                kui_ui::div(ui)
                    .id_u64(empty_eid(base))
                    .w_full()
                    .child(kui::pro_empty_state(
                        ui,
                        kui::ProIcon.Thread,
                        tr_zh(zh, "Ready when you are", "智能体已就绪"),
                        tr_zh(
                            zh,
                            "Ask a question or switch to Act mode to run tools with granular permission controls.",
                            "输入问题发起对话，或切换至执行模式按权限策略调用工具。",
                        ),
                    ))
            );
    }

    // 3. Process clicks, editor text input, keyboard shortcuts, and popover outside-click dismissal
    handle_interactions(rc, ui, base, rm);

    // 4. Advance live word streaming while Running (ALWAYS advances even under reduced motion!)
    let total_words = rc.word_spans.len;
    if rc.status == RunControlStatus.Running {
        if rc.has_last_frame {
            var dt = (now - rc.last_frame_secs) as f32;
            if dt < 0.0 { dt = 0.0; }
            if dt > 0.10 { dt = 0.10; }
            rc.stream_accum += dt * rc.words_per_sec;
            let step_words = floor(rc.stream_accum as f64) as i64;
            if step_words > 0 {
                rc.stream_accum -= step_words;
                rc.word_cursor = min(rc.word_cursor + step_words, total_words);
            }
        }
        rc.last_frame_secs = now;
        rc.has_last_frame = true;
        if rc.word_cursor >= total_words {
            rc.status = RunControlStatus.Done;
            rc.done_clock.restart(rm);
            rc.has_last_frame = false;
        } else {
            ui.request_animation_frame();
        }
    } else {
        rc.has_last_frame = false;
    }

    let elapsed_ms = max(0.0, ((now - rc.started_at) * 1000.0) as f32);
    let is_running = rc.status == RunControlStatus.Running;
    let done_age, done_anim = rc.done_clock.time(0.28, rm);
    if done_anim { ui.request_animation_frame(); }
    let done_chk_on = rc.status == RunControlStatus.Done && (rm || done_age > 0.012);

    // 5. Top conversation log body (min_h 276, max_h 340, scrollable)
    let log_body = if rc.status == RunControlStatus.Idle || !rc.has_prompt {
        var idle_col = kui_ui::div(ui)
            .w_full()
            .min_h(244.0)
            .px_pad(24.0)
            .flex_col()
            .items_center()
            .justify_center()
            .gap(8.0)
            .child(render_agent_mark(rc, ui, false, p))
            .child(
                kui_ui::text_el(ui, rc.agent.name)
                    .text_size(13.0)
                    .font_medium()
                    .text_color(p.ink)
            )
            .child(
                kui_ui::text_el(
                    ui,
                    tr_zh(
                        zh,
                        "Send a prompt below—or try one of your queued messages.",
                        "在下方输入任务提示词，或直接运行排队中的下一条消息。",
                    ),
                )
                .text_size(12.5)
                .text_color(p.muted)
                .text_center()
            );
        if rc.queue.len > 0 {
            idle_col = idle_col.child(
                kui_ui::div(ui)
                    .mt(4.0)
                    .child(render_pro_btn_tactile(
                        ui,
                        idle_run_queued_eid(base),
                        tr_zh(zh, "Run queued message", "运行排队消息"),
                        true,
                        kui::ProIcon.Play,
                        kui::ProBtnStyle.Primary,
                        p,
                    ))
            );
        }
        idle_col
    } else {
        // State text for `pro_swap_label`
        var state_text: u8[..64] = [];
        match rc.status {
            Running => {
                if rc.steers.len == 0 {
                    state_text.append(tr_zh(zh, "Writing", "正在输出"));
                } else {
                    state_text.append(tr_zh(zh, "Writing · steered", "正在输出 · 已纠偏"));
                }
            },
            Stopped => {
                state_text.append(tr_zh(zh, "Stopped at", "已停在第"));
                state_text.push(' ');
                state_text.append(str(rc.word_cursor));
                state_text.push(' ');
                state_text.append(tr_zh(zh, "words", "词"));
            },
            Error => {
                state_text.append(tr_zh(zh, "Connection dropped", "连接中断"));
            },
            Done => {
                state_text.append(tr_zh(zh, "Done in", "完成耗时"));
                state_text.push(' ');
                state_text.append(fmt_two_digit_secs(rc.took_secs));
            },
            Idle => {},
        }

        let leading_mark = if rc.status == RunControlStatus.Done {
            kui::pro_check_draw(ui, done_chk_eid(base), done_chk_on, 16.0, false, p.green)
        } else {
            render_agent_mark(rc, ui, is_running, p)
        };

        kui_ui::div(ui)
            .w_full()
            .flex_col()
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .flex_row()
                    .justify_end()
                    .child(
                        kui_ui::div(ui)
                            .id_u64(prompt_bubble_eid(base))
                            .max_w(prompt_max_w)
                            .px_pad(12.0)
                            .py_pad(7.0)
                            .rounded_tl(14.0)
                            .rounded_tr(14.0)
                            .rounded_bl(14.0)
                            .rounded_br(4.0)
                            .bg(p.subtle)
                            .border_1()
                            .border_color(p.line)
                            .child(
                                kui_ui::text_el(ui, rc.prompt_buf)
                                    .text_size(13.0)
                                    .line_height(19.0)
                                    .text_color(p.ink)
                            )
                    )
            )
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .mt(12.0)
                    .flex_row()
                    .items_center()
                    .gap(8.0)
                    .child(leading_mark)
                    .child(
                        kui_ui::text_el(ui, rc.agent.name)
                            .text_size(12.0)
                            .font_medium()
                            .text_color(p.ink)
                            .truncate()
                    )
                    .child(kui::pro_swap_label(
                        ui,
                        state_lbl_eid(base),
                        state_text,
                        12.0,
                        if rc.status == RunControlStatus.Error { p.red_ink } else { p.muted },
                        false,
                    ))
            )
            .child(render_log_flow(rc, ui, base, elapsed_ms, rm, p))
            .child(render_after_row(rc, ui, base, zh, p))
    };

    // 6. Queued messages fold inside composer tray (`pro_fold`)
    let has_queue = rc.queue.len > 0;
    let q_fold_amt = kui::pro_phase(ui, queue_fold_phase_eid(base), has_queue, 0.24, 0.20);
    let show_queue_fold = has_queue || (q_fold_amt > 0.002 && rc.last_queue.len > 0);

    // 7. Composer toolbar: Mode strip (`Chat | Act`) + Permission posture + Context ring + Queue/Round buttons
    let mode_strip = render_mode_strip(rc, ui, base, zh, p);
    let perm_ctrl = render_perm_control(rc, ui, base, compact, card_w, zh, p);

    let ctx_pct = floor(rc.context_used * 100.0 + 0.5) as i64;
    let ctx_warn = rc.context_used >= 0.80;
    let ring_col = if ctx_warn { p.orange } else { p.muted };
    let rolled_v, rolled_dy = kui::pro_rolling_value(ui, ctx_pct_eid(base), ctx_pct);
    let rolled_n = floor(max(0.0, rolled_v) + 0.5) as i64;
    var ctx_pct_buf: u8[..16] = [];
    ctx_pct_buf.append(str(rolled_n));
    ctx_pct_buf.push('%');

    var ctx_meter = kui_ui::div(ui)
        .h(28.0)
        .flex_none()
        .flex_row()
        .items_center()
        .gap(5.0)
        .child(kui::pro_progress_ring(ui, rc.context_used, 15.0, ring_col, 2.0));
    if !compact {
        ctx_meter = ctx_meter.child(
            kui_ui::text_el(ui, ctx_pct_buf)
                .relative()
                .top(rolled_dy)
                .text_size(12.0)
                .text_color(if ctx_warn { p.orange } else { p.muted })
                .whitespace_nowrap()
        );
    }

    let has_draft = trim_slice(kui::text_value(rc.editor)).len > 0;
    var right_bar = kui_ui::div(ui)
        .flex_none()
        .flex_row()
        .items_center()
        .gap(8.0)
        .child(ctx_meter);

    if is_running && has_draft {
        var q_btn_lbl: u8[..32] = [];
        q_btn_lbl.append(tr_zh(zh, "Queue", "排队"));
        q_btn_lbl.append("  ⌥↵");
        right_bar = right_bar.child(render_pro_btn_tactile(
            ui,
            inline_queue_btn_eid(base),
            q_btn_lbl,
            false,
            kui::ProIcon.Plus,
            kui::ProBtnStyle.Secondary,
            p,
        ));
    }

    right_bar = right_bar.child(render_round_action_btn(ui, base, is_running, has_draft, zh, p));

    // 8. Real `kui::Editor` (`kui::input_line`) composer card
    let ph: const u8[:] = if is_running {
        tr_zh(zh, "Steer the agent, or queue what's next…", "中途引导当前回答，或排队下一条提问…")
    } else {
        tr_zh(zh, "Ask a follow-up or start a new turn…", "继续追问或发起新一轮任务…")
    };
    let ph_col = kui::paint_get().secondary;

    let write_card = kui_ui::div(ui)
        .id_u64(write_card_eid(base))
        .w_full()
        .p(10.0)
        .rounded(8.0)
        .bg(p.card)
        .border_1()
        .border_color(if rc.editor_focused { p.line_strong } else { p.line })
        .flex_col()
        .gap(10.0)
        .child(
            kui_ui::div(ui)
                .id_u64(editor_hit_eid(base))
                .w_full()
                .h(34.0)
                .px_pad(2.0)
                .flex_row()
                .items_center()
                .cursor_text()
                .child(kui::input_line(
                    ui,
                    rc.editor,
                    ph,
                    13.0,
                    34.0,
                    p.ink,
                    ph_col,
                    p.accent_soft,
                ))
        )
        .child(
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
                        .gap(6.0)
                        .child(mode_strip)
                        .child(perm_ctrl)
                )
                .child(right_bar)
        );

    var composer_tray = kui_ui::div(ui)
        .id_u64(composer_tray_eid(base))
        .w_full()
        .p(4.0)
        .rounded_bl(10.0)
        .rounded_br(10.0)
        .bg(p.tray)
        .border_t_1()
        .border_color(p.line)
        .flex_col();

    if show_queue_fold {
        let q_el = render_queue_rows(rc, ui, base, !has_queue, rm, zh, p);
        composer_tray = composer_tray.child(kui::pro_fold(
            ui,
            queue_fold_eid(base),
            kui::pro_ease(q_fold_amt),
            38.0,
            q_el,
        ));
    }
    composer_tray = composer_tray.child(write_card);

    // 9. Outer card (`max_w(520.0)`, `pro_card_shadow(p.dark)`, scrollable log `min_h(276) max_h(340)`)
    let outer_card = kui_ui::div(ui)
        .id_u64(outer_card_eid(base))
        .w_full()
        .max_w(520.0)
        .rounded(11.0)
        .bg(p.card)
        .border_1()
        .border_color(p.line)
        .shadow(rc_card_shadow(p.dark))
        .overflow_hidden()
        .flex_col()
        .child(
            kui_ui::div(ui)
                .id_u64(conv_log_scroll_eid(base))
                .w_full()
                .min_h(276.0)
                .max_h(340.0)
                .p(16.0)
                .overflow_y_scroll()
                .child(log_body)
        )
        .child(composer_tray);

    let root_el = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Region)
        .aria_label(aria_lbl)
        .tab_index(0)
        .relative()
        .w_full()
        .min_w_0()
        .flex_row()
        .justify_center()
        .focus_ring(p.focus)
        .child(outer_card);

    attach_overlay_toast(rc, ui, base, now, root_el)
}

// Argument-order compatibility overload.
fn render(ui: kui_ui::Ui&, rc: RunControls&) -> kui_ui::El {
    render(rc, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: RunControls[16] = [RunControls {}; 16];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("run-controls"); }
    var out: u8[..48] = [];
    out.append("run-controls-");
    out.append(str(slot));
    out
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let rc .= previews[slot];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        rc = new(sid);
    }
    rc.render(ui)
}

// Backwards-compatible legacy helper using session-isolated state.
fn render_run_controls(ui: kui_ui::Ui&, id_name: const u8[:]) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let rc .= previews[slot];
    var key_buf: u8[..96] = [];
    key_buf.append("demo:run_controls:compat:");
    let rem = utf8_clip(id_name, 56);
    if rem > 0 { key_buf.append(id_name[0..rem]); }
    key_buf.push(':');
    key_buf.append(str(slot));
    if kui_ui::begin_demo(ui, key_buf) {
        rc = new(id_name);
    }
    rc.render(ui)
}
