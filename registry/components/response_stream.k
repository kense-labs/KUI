// ResponseStream — Streamed agent answer through every lifecycle state:
// `Streaming`, `Stopped`, `Failed`, and `Done`.
// Renders word-by-word streaming with soft tail arrival fade, inline breathing blue caret,
// fenced monospace code blocks, steer & queued message chips with `pro_fold` + `> 3` collapse,
// quiet inline steer-bend dividers, exact-word `Continue` / `Retry`, `Esc` stop, real clipboard
// `Copy` with 1.8s `pro_check_draw` receipt + floating overlay `pro_timed_toast`, and `Regenerate`.
// 1:1 source-level, visual, layout, motion, keyboard, responsive, and interaction pure-K port of:
//   - KUI registry/src/components/response_stream.rs (commit 1bc549e)
//   - KUI apps/story/src/extra_story/affect_pro.rs ("response-stream")

namespace kui_response_stream;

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
import primitives.clipboard;
import components.pro_chrome;

// --- Constants & SVG Artwork (1:1 with response_stream.rs L26-27) ---

const MAX_SEGMENTS: i64 = 256;
const MAX_PUBLIC_SEGMENTS: i64 = 128;
const MAX_CHIPS: i64 = 16;
const MAX_BENDS: i64 = 16;
const MAX_EVENTS: i64 = 16;

const STOP_ROUND_RECT_SVG: const u8[:] = "<path d=\"M5 9.5c0-2.12 0-3.18.66-3.84C6.32 5 7.38 5 9.5 5h5c2.12 0 3.18 0 3.84.66.66.66.66 1.72.66 3.84v5c0 2.12 0 3.18-.66 3.84-.66.66-1.72.66-3.84.66h-5c-2.12 0-3.18 0-3.84-.66C5 17.68 5 16.62 5 14.5v-5Z\" fill=\"currentColor\"></path>";
const BEND_ARROW_SVG: const u8[:] = "<path d=\"M4 3v3.5A4.5 4.5 0 0 0 8.5 11H18m-2.5-2.5L18 11l-2.5 2.5\" stroke=\"currentColor\" stroke-width=\"1.75\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>";

const DEFAULT_PROMPT: const u8[:] = "How should we roll out the new billing page?";
const DEFAULT_ERROR: const u8[:] = "Upstream model stream dropped (HTTP 502) — partial output preserved.";

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:response_stream:slot0",  "demo:response_stream:slot1",
    "demo:response_stream:slot2",  "demo:response_stream:slot3",
    "demo:response_stream:slot4",  "demo:response_stream:slot5",
    "demo:response_stream:slot6",  "demo:response_stream:slot7",
    "demo:response_stream:slot8",  "demo:response_stream:slot9",
    "demo:response_stream:slot10", "demo:response_stream:slot11",
    "demo:response_stream:slot12", "demo:response_stream:slot13",
    "demo:response_stream:slot14", "demo:response_stream:slot15",
];

// --- ElementId Helpers (matching pro_eid(&self.id, ...) in response_stream.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn stream_base_eid(id_str: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id_str.len > 0 { id_str } else { "response-stream" })
}

fn loading_eid(base: u64) -> u64 { eid_key(base, "rstr-loading-shell") }
fn empty_eid(base: u64) -> u64 { eid_key(base, "rstr-empty-shell") }
fn card_eid(base: u64) -> u64 { eid_key(base, "rstr-answer-card") }
fn prompt_bubble_eid(base: u64) -> u64 { eid_key(base, "rstr-prompt-bubble") }
fn body_col_eid(base: u64) -> u64 { eid_key(base, "rstr-body-col") }
fn caret_eid(base: u64) -> u64 { eid_key(base, "rstr-inline-caret") }
fn seg_strip_eid(base: u64) -> u64 { eid_key(base, "rstr-state-pill") }
fn add_steer_btn_eid(base: u64) -> u64 { eid_key(base, "add-steer-demo-btn") }
fn restore_dismissed_eid(base: u64) -> u64 { eid_key(base, "restore-dismissed") }
fn chips_fold_eid(base: u64) -> u64 { eid_key(base, "chips-fold") }
fn chips_fold_phase_eid(base: u64) -> u64 { eid_key(base, "chips-fold-phase") }
fn expand_chips_eid(base: u64) -> u64 { eid_key(base, "expand-more-chips") }
fn head_state_swap_eid(base: u64) -> u64 { eid_key(base, "rstr-head-state-swap") }
fn stop_swap_eid(base: u64) -> u64 { eid_key(base, "rstr-stop-swap") }
fn stop_btn_eid(base: u64) -> u64 { eid_key(base, "rstr-stop-btn") }
fn continue_btn_eid(base: u64) -> u64 { eid_key(base, "rstr-continue-btn") }
fn dismiss_stop_eid(base: u64) -> u64 { eid_key(base, "rstr-dismiss-stop") }
fn retry_btn_eid(base: u64) -> u64 { eid_key(base, "rstr-retry-btn") }
fn dismiss_fail_eid(base: u64) -> u64 { eid_key(base, "rstr-dismiss-fail") }
fn copy_btn_eid(base: u64) -> u64 { eid_key(base, "rstr-copy-btn") }
fn copy_chk_eid(base: u64) -> u64 { eid_key(base, "rstr-copy-chk") }
fn copy_chk_el_eid(base: u64) -> u64 { eid_key(base, "rstr-copy-chk-el") }
fn regen_btn_eid(base: u64) -> u64 { eid_key(base, "rstr-regen-btn") }
fn dur_roll_eid(base: u64) -> u64 { eid_key(base, "rstr-dur-s") }
fn tok_roll_eid(base: u64) -> u64 { eid_key(base, "rstr-tok-n") }
fn foot_tx_eid(base: u64) -> u64 { eid_key(base, "rstr-foot-tx") }
fn toast_eid(base: u64) -> u64 { eid_key(base, "rstr-toast-banner") }

fn status_tab_eid(base: u64, st: ResponseStreamStatus) -> u64 {
    match st {
        Streaming => eid_key(base, "st-tab-streaming"),
        Stopped => eid_key(base, "st-tab-stopped"),
        Failed => eid_key(base, "st-tab-failed"),
        Done => eid_key(base, "st-tab-done"),
    }
}

fn rm_chip_eid(base: u64, chip_id: const u8[:]) -> u64 {
    var key_buf: u8[..80] = [];
    key_buf.append("rm-chip-");
    let rem = utf8_clip(chip_id, 72);
    if rem > 0 { key_buf.append(chip_id[0..rem]); }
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

fn buf1024(src: const u8[:]) -> u8[..1024] {
    var out: u8[..1024] = [];
    let n = utf8_clip(src, 1024);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf2048(src: const u8[:]) -> u8[..2048] {
    var out: u8[..2048] = [];
    let n = utf8_clip(src, 2048);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn is_ascii_ws(ch: u8) -> bool {
    ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r' || ch == 11 || ch == 12
}

fn trim_bounds(src: const u8[:], lo_in: i64, hi_in: i64) -> i64, i64 {
    var lo = lo_in;
    var hi = hi_in;
    while lo < hi && is_ascii_ws(src[lo]) { lo += 1; }
    while hi > lo && is_ascii_ws(src[hi - 1]) { hi -= 1; }
    return lo, hi;
}

fn trim_start_pos(src: const u8[:], lo_in: i64, hi: i64) -> i64 {
    var lo = lo_in;
    while lo < hi && is_ascii_ws(src[lo]) { lo += 1; }
    lo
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

fn rstr_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.045), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

fn rstr_shadow_xs(dark: bool) -> kgpui::BoxShadow {
    kgpui::BoxShadow {
        offset: kgpui::Point { x: 0.0, y: 1.0 },
        blur_radius: 2.0,
        spread_radius: 0.0,
        ink: kgpui::gray(0),
        opacity: if dark { 0.24 } else { 0.05 },
        inset: false,
    }
}

fn fmt_one_decimal_s(val: f64) -> u8[..32] {
    let clamped = if val < 0.0 { 0.0 } else { val };
    let tenths = floor(clamped * 10.0 + 0.5) as i64;
    let whole = tenths / 10;
    let frac = tenths % 10;
    var out: u8[..32] = [];
    out.append(str(whole));
    out.push('.');
    out.append(str(frac));
    out.push('s');
    out
}

fn fmt_int_buf(val: f64) -> u8[..32] {
    let clamped = if val < 0.0 { 0.0 } else { val };
    let n = floor(clamped + 0.5) as i64;
    var out: u8[..32] = [];
    out.append(str(n));
    out
}

// --- Public Data Types & Enums (1:1 with response_stream.rs L29-190) ---

// Lifecycle state of a `ResponseStream` answer.
enum ResponseStreamStatus {
    // Actively streaming words with a breathing blue caret and pulsing avatar.
    Streaming,
    // Stopped by the user (`Esc` or `Stop`); `Continue` picks up at the exact word index.
    Stopped,
    // Interrupted by an error mid-sentence; `Retry` continues from that exact word index.
    Failed,
    // Completed answer showing `Copy`, `Regenerate`, and duration/token metadata.
    Done,
}

fn default_status() -> ResponseStreamStatus {
    ResponseStreamStatus.Streaming
}

fn status_key(st: ResponseStreamStatus) -> const u8[:] {
    match st {
        Streaming => "streaming",
        Stopped => "stopped",
        Failed => "failed",
        Done => "done",
    }
}

fn status_index(st: ResponseStreamStatus) -> i64 {
    match st {
        Streaming => 0,
        Stopped => 1,
        Failed => 2,
        Done => 3,
    }
}

// Kind of chip displayed above the `ResponseStream` answer.
enum ResponseChipKind {
    // Mid-stream steering instruction that bends the current answer.
    Steer,
    // Message queued to become the next turn once this answer finishes.
    Queued,
}

// Steer or queued-message chip displayed above `ResponseStream`.
struct ResponseSteerChip {
    id: u8[..48] = [],
    text: u8[..160] = [],
    kind: ResponseChipKind = ResponseChipKind.Steer,
}

fn chip_new(id: const u8[:], text: const u8[:], kind: ResponseChipKind) -> ResponseSteerChip {
    ResponseSteerChip {
        id: buf48(id),
        text: buf160(text),
        kind: kind,
    }
}

fn new(id: const u8[:], text: const u8[:], kind: ResponseChipKind) -> ResponseSteerChip {
    chip_new(id, text, kind)
}

// Quiet inline divider marking the exact word offset where a steer bent the answer.
struct ResponseBend {
    word_index: i64 = 0,
    text: u8[..160] = [],
}

fn bend_new(word_index: i64, text: const u8[:]) -> ResponseBend {
    ResponseBend {
        word_index: max(0, word_index),
        text: buf160(text),
    }
}

fn new(word_index: i64, text: const u8[:]) -> ResponseBend {
    bend_new(word_index, text)
}

// Agent identity for `ResponseStream`.
struct ResponseAgent {
    id: u8[..64] = [],
    name: u8[..64] = [],
}

fn agent_new(id: const u8[:], name: const u8[:]) -> ResponseAgent {
    ResponseAgent {
        id: buf64(id),
        name: buf64(name),
    }
}

fn new(id: const u8[:], name: const u8[:]) -> ResponseAgent {
    agent_new(id, name)
}

// Completion statistics displayed in the `Done` footer of `ResponseStream`.
struct ResponseMeta {
    tokens: i64 = 182,
    duration_ms: i64 = 6400,
}

fn meta_default() -> ResponseMeta {
    ResponseMeta { tokens: 182, duration_ms: 6400 }
}

fn meta_new(tokens: i64, duration_ms: i64) -> ResponseMeta {
    ResponseMeta {
        tokens: max(0, tokens),
        duration_ms: max(0, duration_ms),
    }
}

// Typed events emitted by `ResponseStream`.
enum ResponseStreamEvent {
    Stopped { word_index: i64 },
    Continued { word_index: i64 },
    Failed { word_index: i64, error: u8[..160] },
    Retried { word_index: i64 },
    Dismissed,
    ChipRemoved { id: u8[..48] },
    Copied { text: u8[..1024] },
    Regenerated,
}

// --- Markdown Stream Segment Parser (1:1 with parse_stream_segments in response_stream.rs L182-251) ---

enum StreamSegmentKind {
    Word,
    ParagraphBreak,
    CodeFence,
}

struct StreamSegment {
    kind: StreamSegmentKind = StreamSegmentKind.Word,
    text: u8[..256] = [],
    has_lang: bool = false,
    lang: u8[..32] = [],
}

// Compact internal segment span referencing `ResponseStream.seg_arena`.
struct SegSpan {
    kind: StreamSegmentKind = StreamSegmentKind.Word,
    text_off: i32 = 0,
    text_len: i32 = 0,
    has_lang: bool = false,
    lang_off: i32 = 0,
    lang_len: i32 = 0,
}

fn append_arena(arena: u8[..2048]&, slice: const u8[:]) -> i32, i32 {
    let off = arena.len as i32;
    let rem = 2048 - arena.len;
    let n = utf8_clip(slice, rem);
    if n > 0 { arena.append(slice[0..n]); }
    return off, n as i32;
}

fn flush_prose_into_spans(
    prose: u8[..2048]&,
    has_prose: bool&,
    arena: u8[..2048]&,
    spans: SegSpan[..256]&,
) {
    if !has_prose { return; }
    has_prose = false;
    var emitted_in_buf = false;
    var pos: i64 = 0;
    let total = prose.len;

    while pos <= total {
        // Locate next "\n\n" paragraph boundary
        var split_end = total;
        var scan = pos;
        while scan + 1 < total {
            if prose[scan] == '\n' && prose[scan + 1] == '\n' {
                split_end = scan;
                break;
            }
            scan += 1;
        }
        let lo, hi = trim_bounds(prose, pos, split_end);
        if lo < hi {
            if emitted_in_buf && spans.len < MAX_SEGMENTS {
                spans.push(SegSpan { kind: StreamSegmentKind.ParagraphBreak, .. });
            }
            emitted_in_buf = true;
            var wp = lo;
            while wp < hi {
                while wp < hi && is_ascii_ws(prose[wp]) { wp += 1; }
                if wp >= hi { break; }
                let w_start = wp;
                while wp < hi && !is_ascii_ws(prose[wp]) { wp += 1; }
                if spans.len < MAX_SEGMENTS {
                    let t_off, t_len = append_arena(arena, prose[w_start..wp]);
                    spans.push(SegSpan {
                        kind: StreamSegmentKind.Word,
                        text_off: t_off,
                        text_len: t_len,
                        ..
                    });
                }
            }
        }
        if split_end >= total { break; }
        pos = split_end + 2;
    }
    prose.resize(0);
}

fn parse_into_spans(raw: const u8[:], arena: u8[..2048]&, spans: SegSpan[..256]&) {
    arena.resize(0);
    spans.resize(0);

    var in_fence = false;
    var has_fence_lang = false;
    var fence_lang: u8[..32] = [];
    var fence_buf: u8[..2048] = [];
    var fence_has_lines = false;
    var prose_buf: u8[..2048] = [];
    var prose_has_lines = false;

    var pos: i64 = 0;
    let raw_len = raw.len;
    while pos < raw_len {
        let line_start = pos;
        while pos < raw_len && raw[pos] != '\n' { pos += 1; }
        var line_end = pos;
        if pos < raw_len && raw[pos] == '\n' { pos += 1; }
        if line_end > line_start && raw[line_end - 1] == '\r' {
            line_end -= 1;
        }

        let trimmed_start = trim_start_pos(raw, line_start, line_end);
        let is_fence_delim = trimmed_start + 3 <= line_end
            && raw[trimmed_start] == '`'
            && raw[trimmed_start + 1] == '`'
            && raw[trimmed_start + 2] == '`';

        if is_fence_delim {
            if in_fence {
                if spans.len < MAX_SEGMENTS {
                    let c_off, c_len = append_arena(arena, fence_buf);
                    var l_off: i32 = 0;
                    var l_len: i32 = 0;
                    if has_fence_lang {
                        l_off, l_len = append_arena(arena, fence_lang);
                    }
                    spans.push(SegSpan {
                        kind: StreamSegmentKind.CodeFence,
                        text_off: c_off,
                        text_len: c_len,
                        has_lang: has_fence_lang,
                        lang_off: l_off,
                        lang_len: l_len,
                    });
                }
                fence_buf.resize(0);
                fence_has_lines = false;
                fence_lang.resize(0);
                has_fence_lang = false;
                in_fence = false;
            } else {
                flush_prose_into_spans(prose_buf, prose_has_lines, arena, spans);
                let l_lo, l_hi = trim_bounds(raw, trimmed_start + 3, line_end);
                fence_lang.resize(0);
                if l_lo < l_hi {
                    let n_l = utf8_clip(raw[l_lo..l_hi], 32);
                    if n_l > 0 { fence_lang.append(raw[l_lo..(l_lo + n_l)]); }
                    has_fence_lang = fence_lang.len > 0;
                } else {
                    has_fence_lang = false;
                }
                in_fence = true;
            }
        } else if in_fence {
            if fence_has_lines && fence_buf.len < 2048 {
                fence_buf.push('\n');
            }
            fence_has_lines = true;
            let rem_f = 2048 - fence_buf.len;
            let n_f = utf8_clip(raw[line_start..line_end], rem_f);
            if n_f > 0 { fence_buf.append(raw[line_start..(line_start + n_f)]); }
        } else {
            if prose_has_lines && prose_buf.len < 2048 {
                prose_buf.push('\n');
            }
            prose_has_lines = true;
            let rem_p = 2048 - prose_buf.len;
            let n_p = utf8_clip(raw[line_start..line_end], rem_p);
            if n_p > 0 { prose_buf.append(raw[line_start..(line_start + n_p)]); }
        }
    }

    if in_fence && fence_has_lines && spans.len < MAX_SEGMENTS {
        let c_off, c_len = append_arena(arena, fence_buf);
        var l_off: i32 = 0;
        var l_len: i32 = 0;
        if has_fence_lang {
            l_off, l_len = append_arena(arena, fence_lang);
        }
        spans.push(SegSpan {
            kind: StreamSegmentKind.CodeFence,
            text_off: c_off,
            text_len: c_len,
            has_lang: has_fence_lang,
            lang_off: l_off,
            lang_len: l_len,
        });
    }
    flush_prose_into_spans(prose_buf, prose_has_lines, arena, spans);
}

// Parse markdown paragraphs and fenced code blocks into streamable segments.
fn parse_stream_segments(raw: const u8[:]) -> StreamSegment[..128] {
    var arena: u8[..2048] = [];
    var spans: SegSpan[..256] = [];
    parse_into_spans(raw, arena, spans);
    let count = min(spans.len, MAX_PUBLIC_SEGMENTS);
    var out: StreamSegment[..128] = [];
    out.resize(count, StreamSegment {});
    var idx: i64 = 0;
    while idx < count {
        let sp = spans[idx];
        let t_lo = sp.text_off as i64;
        let t_hi = (sp.text_off + sp.text_len) as i64;
        let l_lo = sp.lang_off as i64;
        let l_hi = (sp.lang_off + sp.lang_len) as i64;
        out[idx] = StreamSegment {
            kind: sp.kind,
            text: if sp.text_len > 0 { buf256(arena[t_lo..t_hi]) } else { [] },
            has_lang: sp.has_lang,
            lang: if sp.has_lang && sp.lang_len > 0 { buf32(arena[l_lo..l_hi]) } else { [] },
        };
        idx += 1;
    }
    out
}

// Default sample steer + queued chip pair (1:1 with `default_steer_chips` in response_stream.rs L1492).
fn default_steer_chips() -> ResponseSteerChip[..4] {
    var out: ResponseSteerChip[..4] = [];
    out.resize(2, ResponseSteerChip {});
    out[0] = chip_new("c1", "Keep rollout behind flag billing_v2", ResponseChipKind.Steer);
    out[1] = chip_new("c2", "Draft the customer migration email next", ResponseChipKind.Queued);
    out
}

// Default 3-step billing rollout answer text (1:1 with `default_stream_text` in response_stream.rs L1507).
fn default_stream_text() -> const u8[:] {
    "Roll the new billing page out in three steps. First, ship it behind a flag to the internal team for a week and watch the error rate and the time to first payment.\n\n```ts\nconst enabled = flags.check(\"billing_v2\", { orgId, cohort: \"canary_10\" });\n```\n\nSecond, ramp 10% of self-serve workspaces while keeping one-click fallback to the legacy checkout route.\n\nThird, promote to 100% once 48 hours of renewal runs finish with zero failed charges."
}

// --- ResponseStream Component State & Public API ---

struct ResponseStream {
    id_buf: u8[..64] = [],
    has_prompt: bool = true,
    prompt: u8[..256] = [],
    agent: ResponseAgent = ResponseAgent {},
    raw_text: u8[..2048] = [],
    seg_arena: u8[..2048] = [],
    seg_spans: SegSpan[..256] = [],
    word_cursor: i64 = 31,
    last_advance_at: f64 = 0.0,
    status: ResponseStreamStatus = ResponseStreamStatus.Streaming,
    error: u8[..160] = [],
    chips: ResponseSteerChip[..16] = [],
    chip_slides: kui_ui::Slide[..16] = [],
    chip_clocks: kui_ui::PhaseClock[..16] = [],
    expand_chips: bool = false,
    bends: ResponseBend[..16] = [],
    bend_slides: kui_ui::Slide[..16] = [],
    bend_clocks: kui_ui::PhaseClock[..16] = [],
    meta: ResponseMeta = ResponseMeta {},
    esc_to_stop: bool = true,
    interactive_controls: bool = false,
    words_per_sec: f32 = 8.5,
    stream_accum: f32 = 0.0,
    started_at: f64 = -1.0,
    has_last_frame: bool = false,
    last_frame_secs: f64 = 0.0,
    has_copied: bool = false,
    copied_at_secs: f64 = 0.0,
    copy_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    dismissed: bool = false,
    next_seq: i64 = 3,
    loading: bool = false,
    empty: bool = false,
    measured_width: f32 = 560.0,
    has_toast: bool = false,
    toast_timer: kui::ProToastTimer = kui::ProToastTimer {},
    event_log: ResponseStreamEvent[..16] = [],
}

fn push_event(rs: ResponseStream&, ev: ResponseStreamEvent) {
    if rs.event_log.len >= MAX_EVENTS {
        var idx: i64 = 1;
        while idx < rs.event_log.len {
            rs.event_log[idx - 1] = rs.event_log[idx];
            idx += 1;
        }
        rs.event_log.pop();
    }
    rs.event_log.push(ev);
}

// Create a `ResponseStream` preloaded with `"Atlas"` streaming a 3-step rollout plan.
// Matches Rust `ResponseStream::new` defaults (`interactive_controls: false`, `chips: []`).
fn new(id_str: const u8[:] = "response-stream") -> ResponseStream {
    let now = kui_ui::now_secs();
    let raw = default_stream_text();
    var rs = ResponseStream {
        id_buf: buf64(if id_str.len > 0 { id_str } else { "response-stream" }),
        has_prompt: true,
        prompt: buf256(DEFAULT_PROMPT),
        agent: agent_new("claude-atlas", "Atlas"),
        raw_text: buf2048(raw),
        word_cursor: 31,
        last_advance_at: now,
        status: ResponseStreamStatus.Streaming,
        error: buf160(DEFAULT_ERROR),
        expand_chips: false,
        meta: meta_default(),
        esc_to_stop: true,
        interactive_controls: false,
        words_per_sec: 8.5,
        stream_accum: 0.0,
        started_at: now,
        has_last_frame: false,
        last_frame_secs: 0.0,
        has_copied: false,
        copied_at_secs: 0.0,
        copy_clock: kui_ui::phase_clock_new(),
        dismissed: false,
        next_seq: 3,
        loading: false,
        empty: false,
        measured_width: 560.0,
        has_toast: false,
        toast_timer: kui::ProToastTimer {},
        ..
    };
    parse_into_spans(rs.raw_text, rs.seg_arena, rs.seg_spans);
    rs.word_cursor = min(31, rs.seg_spans.len);
    rs
}

// --- Fluent Builders (1:1 with response_stream.rs L353-439) ---

fn with_text(rs_in: ResponseStream, text: const u8[:]) -> ResponseStream {
    var rs = rs_in;
    rs.raw_text = buf2048(text);
    parse_into_spans(rs.raw_text, rs.seg_arena, rs.seg_spans);
    if rs.status == ResponseStreamStatus.Done {
        rs.word_cursor = rs.seg_spans.len;
    } else {
        rs.word_cursor = min(rs.word_cursor, rs.seg_spans.len);
    }
    rs
}

fn with_prompt(rs_in: ResponseStream, prompt: const u8[:]) -> ResponseStream {
    var rs = rs_in;
    if prompt.len > 0 {
        rs.has_prompt = true;
        rs.prompt = buf256(prompt);
    } else {
        rs.has_prompt = false;
        rs.prompt.resize(0);
    }
    rs
}

fn with_prompt(rs_in: ResponseStream, prompt: const u8[:], show: bool) -> ResponseStream {
    var rs = rs_in;
    if show && prompt.len > 0 {
        rs.has_prompt = true;
        rs.prompt = buf256(prompt);
    } else {
        rs.has_prompt = false;
        rs.prompt.resize(0);
    }
    rs
}

fn without_prompt(rs_in: ResponseStream) -> ResponseStream {
    var rs = rs_in;
    rs.has_prompt = false;
    rs.prompt.resize(0);
    rs
}

fn with_status(rs_in: ResponseStream, status: ResponseStreamStatus) -> ResponseStream {
    var rs = rs_in;
    rs.status = status;
    if status == ResponseStreamStatus.Done {
        rs.word_cursor = rs.seg_spans.len;
    }
    rs
}

fn with_agent(rs_in: ResponseStream, id: const u8[:], name: const u8[:]) -> ResponseStream {
    var rs = rs_in;
    rs.agent = agent_new(id, name);
    rs
}

fn with_agent(rs_in: ResponseStream, ag: ResponseAgent) -> ResponseStream {
    var rs = rs_in;
    rs.agent = ag;
    rs
}

fn with_error(rs_in: ResponseStream, err_msg: const u8[:]) -> ResponseStream {
    var rs = rs_in;
    rs.error = buf160(err_msg);
    rs
}

fn with_chips(rs_in: ResponseStream, list: const ResponseSteerChip[:]) -> ResponseStream {
    var rs = rs_in;
    let n = min(list.len, MAX_CHIPS);
    rs.chips.resize(n, ResponseSteerChip {});
    rs.chip_slides.resize(n, kui_ui::Slide {});
    rs.chip_clocks.resize(n, kui_ui::PhaseClock {});
    var idx: i64 = 0;
    while idx < n {
        rs.chips[idx] = list[idx];
        rs.chip_slides[idx] = kui_ui::slide_new(0.0);
        rs.chip_clocks[idx] = kui_ui::phase_clock_new();
        idx += 1;
    }
    rs
}

fn with_bends(rs_in: ResponseStream, list: const ResponseBend[:]) -> ResponseStream {
    var rs = rs_in;
    let n = min(list.len, MAX_BENDS);
    rs.bends.resize(n, ResponseBend {});
    rs.bend_slides.resize(n, kui_ui::Slide {});
    rs.bend_clocks.resize(n, kui_ui::PhaseClock {});
    var idx: i64 = 0;
    while idx < n {
        rs.bends[idx] = list[idx];
        rs.bend_slides[idx] = kui_ui::slide_new(0.0);
        rs.bend_clocks[idx] = kui_ui::phase_clock_new();
        idx += 1;
    }
    rs
}

fn with_meta(rs_in: ResponseStream, tokens: i64, duration_ms: i64) -> ResponseStream {
    var rs = rs_in;
    rs.meta = meta_new(tokens, duration_ms);
    rs
}

fn with_meta(rs_in: ResponseStream, m: ResponseMeta) -> ResponseStream {
    var rs = rs_in;
    rs.meta = m;
    rs
}

fn with_controls(rs_in: ResponseStream, controls: bool) -> ResponseStream {
    var rs = rs_in;
    rs.interactive_controls = controls;
    rs
}

fn with_esc_to_stop(rs_in: ResponseStream, enabled: bool) -> ResponseStream {
    var rs = rs_in;
    rs.esc_to_stop = enabled;
    rs
}

fn with_loading(rs_in: ResponseStream, loading: bool) -> ResponseStream {
    var rs = rs_in;
    rs.loading = loading;
    rs
}

fn with_empty(rs_in: ResponseStream, empty: bool) -> ResponseStream {
    var rs = rs_in;
    rs.empty = empty;
    rs
}

// --- Read-Only Accessors ---

fn id(rs: const ResponseStream&) -> const u8[:] { rs.id_buf }
fn status(rs: const ResponseStream&) -> ResponseStreamStatus { rs.status }
fn word_cursor(rs: const ResponseStream&) -> i64 { rs.word_cursor }
fn segment_count(rs: const ResponseStream&) -> i64 { rs.seg_spans.len }
fn is_dismissed(rs: const ResponseStream&) -> bool { rs.dismissed }
fn is_loading(rs: const ResponseStream&) -> bool { rs.loading }
fn is_empty(rs: const ResponseStream&) -> bool { rs.empty }
fn chips(rs: const ResponseStream&) -> const ResponseSteerChip[:] { rs.chips }
fn bends(rs: const ResponseStream&) -> const ResponseBend[:] { rs.bends }
fn meta(rs: const ResponseStream&) -> ResponseMeta { rs.meta }
fn agent(rs: const ResponseStream&) -> ResponseAgent { rs.agent }
fn raw_text(rs: const ResponseStream&) -> const u8[:] { rs.raw_text }
fn events(rs: const ResponseStream&) -> const ResponseStreamEvent[:] { rs.event_log }

fn drain_events(rs: ResponseStream&) -> ResponseStreamEvent[..16] {
    let n = rs.event_log.len;
    var out: ResponseStreamEvent[..16] = [];
    out.resize(n, ResponseStreamEvent.Dismissed);
    var idx: i64 = 0;
    while idx < n {
        out[idx] = rs.event_log[idx];
        idx += 1;
    }
    rs.event_log.resize(0);
    out
}

// --- Lifecycle & Mutation Methods (1:1 with response_stream.rs L451-591) ---

// Stop the stream immediately, preserving `word_cursor`.
fn stop_stream(rs: ResponseStream&) {
    if rs.status == ResponseStreamStatus.Streaming {
        rs.status = ResponseStreamStatus.Stopped;
        rs.has_last_frame = false;
        push_event(rs, ResponseStreamEvent.Stopped { word_index: rs.word_cursor });
    }
}

// Continue streaming from the exact `word_cursor` after a stop.
fn continue_stream(rs: ResponseStream&) {
    rs.dismissed = false;
    let seg_len = rs.seg_spans.len;
    if rs.word_cursor >= seg_len {
        rs.word_cursor = min(seg_len, max(1, seg_len / 2));
    }
    rs.status = ResponseStreamStatus.Streaming;
    rs.stream_accum = 0.0;
    rs.has_last_frame = true;
    rs.last_frame_secs = kui_ui::now_secs();
    push_event(rs, ResponseStreamEvent.Continued { word_index: rs.word_cursor });
}

// Trigger a mid-sentence failure at the current `word_cursor`.
fn fail_stream(rs: ResponseStream&) {
    rs.dismissed = false;
    let seg_len = rs.seg_spans.len;
    if rs.word_cursor >= seg_len {
        rs.word_cursor = min(seg_len, max(1, (seg_len * 2) / 3));
    }
    rs.status = ResponseStreamStatus.Failed;
    rs.has_last_frame = false;
    push_event(rs, ResponseStreamEvent.Failed {
        word_index: rs.word_cursor,
        error: rs.error,
    });
}

// Retry after `Failed`, picking back up from the exact `word_cursor`.
fn retry_from_failure(rs: ResponseStream&) {
    rs.dismissed = false;
    if rs.word_cursor >= rs.seg_spans.len {
        rs.word_cursor = 0;
    }
    rs.status = ResponseStreamStatus.Streaming;
    rs.stream_accum = 0.0;
    rs.has_last_frame = true;
    rs.last_frame_secs = kui_ui::now_secs();
    push_event(rs, ResponseStreamEvent.Retried { word_index: rs.word_cursor });
}

// Jump directly to `Done` with the complete answer revealed.
fn complete_stream(rs: ResponseStream&) {
    rs.dismissed = false;
    rs.word_cursor = rs.seg_spans.len;
    rs.status = ResponseStreamStatus.Done;
    rs.has_last_frame = false;
}

// Regenerate the answer from near word `0` (`min(2, segments.len)`).
fn regenerate(rs: ResponseStream&) {
    rs.dismissed = false;
    rs.word_cursor = min(2, rs.seg_spans.len);
    rs.stream_accum = 0.0;
    rs.status = ResponseStreamStatus.Streaming;
    rs.has_last_frame = true;
    rs.last_frame_secs = kui_ui::now_secs();
    rs.last_advance_at = rs.last_frame_secs;
    push_event(rs, ResponseStreamEvent.Regenerated);
}

// Dismiss a stopped or failed answer.
fn dismiss(rs: ResponseStream&) {
    rs.dismissed = true;
    rs.has_last_frame = false;
    push_event(rs, ResponseStreamEvent.Dismissed);
}

// Inject a live steer chip and bend marker at the current `word_cursor`.
fn add_sample_steer(rs: ResponseStream&, rm: bool = false) {
    let seq = rs.next_seq;
    rs.next_seq += 1;
    let note: const u8[:] = if seq % 2 == 1 {
        "Include 5% canary error-budget threshold"
    } else {
        "Keep rollback command to a single CLI line"
    };
    var id_buf: u8[..48] = [];
    id_buf.append("chip-");
    id_buf.append(str(seq));

    if rs.chips.len < MAX_CHIPS {
        var chip_slide = kui_ui::slide_new(8.0);
        chip_slide.duration(0.0, 0.24, rm);
        var chip_clk = kui_ui::phase_clock_new();
        chip_clk.restart(rm);
        let c_idx = rs.chips.len;
        rs.chips.resize(c_idx + 1, ResponseSteerChip {});
        rs.chip_slides.resize(c_idx + 1, kui_ui::Slide {});
        rs.chip_clocks.resize(c_idx + 1, kui_ui::PhaseClock {});
        rs.chips[c_idx] = chip_new(id_buf, note, ResponseChipKind.Steer);
        rs.chip_slides[c_idx] = chip_slide;
        rs.chip_clocks[c_idx] = chip_clk;
    }

    let seg_len = rs.seg_spans.len;
    var bend_pos = rs.word_cursor;
    if seg_len <= 0 {
        bend_pos = 0;
    } else {
        if bend_pos < 1 { bend_pos = 1; }
        if bend_pos > seg_len { bend_pos = seg_len; }
    }
    if rs.bends.len < MAX_BENDS {
        var bend_slide = kui_ui::slide_new(6.0);
        bend_slide.duration(0.0, 0.22, rm);
        var bend_clk = kui_ui::phase_clock_new();
        bend_clk.restart(rm);
        let b_idx = rs.bends.len;
        rs.bends.resize(b_idx + 1, ResponseBend {});
        rs.bend_slides.resize(b_idx + 1, kui_ui::Slide {});
        rs.bend_clocks.resize(b_idx + 1, kui_ui::PhaseClock {});
        rs.bends[b_idx] = bend_new(bend_pos, note);
        rs.bend_slides[b_idx] = bend_slide;
        rs.bend_clocks[b_idx] = bend_clk;
    }
}

// Remove a steer or queued chip by `id`.
fn remove_chip(rs: ResponseStream&, target_id: const u8[:]) {
    var removed = false;
    var write_i: i64 = 0;
    var read_i: i64 = 0;
    let total = rs.chips.len;
    while read_i < total {
        if rs.chips[read_i].id == target_id {
            removed = true;
        } else {
            if write_i != read_i {
                rs.chips[write_i] = rs.chips[read_i];
                rs.chip_slides[write_i] = rs.chip_slides[read_i];
                rs.chip_clocks[write_i] = rs.chip_clocks[read_i];
            }
            write_i += 1;
        }
        read_i += 1;
    }
    if removed {
        rs.chips.resize(write_i);
        rs.chip_slides.resize(write_i);
        rs.chip_clocks.resize(write_i);
        push_event(rs, ResponseStreamEvent.ChipRemoved { id: buf48(target_id) });
    }
}

// Copy the answer text to the real KUI clipboard via `primitives/clipboard.k`.
fn copy_answer(rs: ResponseStream&, ui: kui_ui::Ui&) {
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let _ = kui::clipboard_write(ui, rs.raw_text);
    let now = kui_ui::now_secs();
    rs.has_copied = true;
    rs.copied_at_secs = now;
    rs.copy_clock.restart(rm);
    rs.has_toast = true;
    rs.toast_timer = kui::ProToastTimer {
        started: now,
        paused: 0.0,
        hover_start: -1.0,
    };
    push_event(rs, ResponseStreamEvent.Copied { text: buf1024(rs.raw_text) });
}

// Programmatic overload without `Ui` (emits event and starts copy receipt / toast timers).
fn copy_answer(rs: ResponseStream&) {
    let rm = kui::disabled_motion();
    let now = kui_ui::now_secs();
    rs.has_copied = true;
    rs.copied_at_secs = now;
    rs.copy_clock.restart(rm);
    rs.has_toast = true;
    rs.toast_timer = kui::ProToastTimer {
        started: now,
        paused: 0.0,
        hover_start: -1.0,
    };
    push_event(rs, ResponseStreamEvent.Copied { text: buf1024(rs.raw_text) });
}

// --- Focus & Interaction Handling ---

fn is_stream_focused(ui: const kui_ui::Ui&, base: u64, rs: const ResponseStream&) -> bool {
    let foc = ui.focused_eid;
    if foc == 0 { return false; }
    if foc == base
        || foc == card_eid(base)
        || foc == stop_btn_eid(base)
        || foc == continue_btn_eid(base)
        || foc == dismiss_stop_eid(base)
        || foc == retry_btn_eid(base)
        || foc == dismiss_fail_eid(base)
        || foc == copy_btn_eid(base)
        || foc == regen_btn_eid(base)
        || foc == restore_dismissed_eid(base)
        || foc == add_steer_btn_eid(base)
        || foc == expand_chips_eid(base)
        || foc == status_tab_eid(base, ResponseStreamStatus.Streaming)
        || foc == status_tab_eid(base, ResponseStreamStatus.Stopped)
        || foc == status_tab_eid(base, ResponseStreamStatus.Failed)
        || foc == status_tab_eid(base, ResponseStreamStatus.Done)
    {
        return true;
    }
    var ci: i64 = 0;
    while ci < rs.chips.len {
        if foc == rm_chip_eid(base, rs.chips[ci].id) {
            return true;
        }
        ci += 1;
    }
    false
}

fn handle_interactions(rs: ResponseStream&, ui: kui_ui::Ui&, base: u64, rm: bool) {
    let seg_len = rs.seg_spans.len;

    // 1. Optional interactive simulation controls bar clicks
    if rs.interactive_controls {
        if ui.was_clicked(status_tab_eid(base, ResponseStreamStatus.Streaming)) {
            rs.dismissed = false;
            if rs.word_cursor >= seg_len {
                rs.word_cursor = min(8, seg_len);
            }
            rs.continue_stream();
            return;
        }
        if ui.was_clicked(status_tab_eid(base, ResponseStreamStatus.Stopped)) {
            rs.dismissed = false;
            if rs.word_cursor >= seg_len || rs.word_cursor == 0 {
                rs.word_cursor = min(seg_len, max(1, seg_len / 2));
            }
            rs.status = ResponseStreamStatus.Stopped;
            rs.has_last_frame = false;
            return;
        }
        if ui.was_clicked(status_tab_eid(base, ResponseStreamStatus.Failed)) {
            rs.fail_stream();
            return;
        }
        if ui.was_clicked(status_tab_eid(base, ResponseStreamStatus.Done)) {
            rs.complete_stream();
            return;
        }
        if ui.was_clicked(add_steer_btn_eid(base)) {
            rs.add_sample_steer(rm);
            return;
        }
    }

    // 2. Dismissed restore button
    if rs.dismissed {
        if ui.was_clicked(restore_dismissed_eid(base)) {
            rs.regenerate();
        }
        return;
    }

    // 3. Steer / queued chip removal and "+ N more" expansion
    let max_vis = if rs.expand_chips || rs.chips.len <= 3 { rs.chips.len } else { 3 };
    var ci: i64 = 0;
    while ci < max_vis {
        if ui.was_clicked(rm_chip_eid(base, rs.chips[ci].id)) {
            let cid = rs.chips[ci].id;
            rs.remove_chip(cid);
            return;
        }
        ci += 1;
    }
    if rs.chips.len > max_vis && ui.was_clicked(expand_chips_eid(base)) {
        rs.expand_chips = true;
        return;
    }

    // 4. Footer action buttons
    match rs.status {
        Streaming => {
            if ui.was_clicked(stop_btn_eid(base)) {
                rs.stop_stream();
                return;
            }
        },
        Stopped => {
            if ui.was_clicked(continue_btn_eid(base)) {
                rs.continue_stream();
                return;
            }
            if ui.was_clicked(dismiss_stop_eid(base)) {
                rs.dismiss();
                return;
            }
        },
        Failed => {
            if ui.was_clicked(retry_btn_eid(base)) {
                rs.retry_from_failure();
                return;
            }
            if ui.was_clicked(dismiss_fail_eid(base)) {
                rs.dismiss();
                return;
            }
        },
        Done => {
            if ui.was_clicked(copy_btn_eid(base)) {
                rs.copy_answer(ui);
                return;
            }
            if ui.was_clicked(regen_btn_eid(base)) {
                rs.regenerate();
                return;
            }
        },
    }

    // 5. Real `Escape` key handler (matching Rust handle_key_down L593-600)
    if rs.esc_to_stop
        && rs.status == ResponseStreamStatus.Streaming
        && is_stream_focused(ui, base, rs)
    {
        var ev_i: i64 = 0;
        while ev_i < ui.events.len {
            let ev = ui.events[ev_i];
            if ev.kind == kui_ui::UiEventKind.KeyDown && key_is_escape(ui.event_key_name(ev)) {
                rs.stop_stream();
                return;
            }
            ev_i += 1;
        }
    }
}

// --- Tactile Controls (1:1 with pro_tactile / pro_btn / pro_icon_btn in pro_chrome.rs) ---

struct RstrTactileSpec {
    eid: u64 = 0,
    aria: const u8[:] = "",
    radius: f32 = 6.0,
    rest_bg: kgpui::Hsla = kgpui::Hsla { .. },
    hover_bg: kgpui::Hsla = kgpui::Hsla { .. },
    border: kgpui::Hsla = kgpui::Hsla { .. },
    elevated_hover: bool = false,
    with_shadow_xs: bool = false,
    has_checked_state: bool = false,
    checked_val: bool = false,
}

fn render_tactile_shell(
    ui: kui_ui::Ui&,
    spec: RstrTactileSpec,
    inner: kui_ui::El,
    p: kui::ProPalette,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(spec.eid, "rstr-tac-hov"), ui.is_hovered(spec.eid));
    let down = kui::pro_snappy(ui, eid_key(spec.eid, "rstr-tac-prs"), ui.control_pressed(spec.eid));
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
        .flex_none()
        .rounded(spec.radius)
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(face)
        .child(inner.relative());

    if spec.with_shadow_xs {
        btn = btn.shadow(rstr_shadow_xs(p.dark));
    }
    if spec.has_checked_state {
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
    let hov = kui::pro_snappy(ui, eid_key(eid, "rstr-tac-hov"), ui.is_hovered(eid));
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
        RstrTactileSpec {
            eid: eid,
            aria: label,
            radius: 7.0,
            rest_bg: rest_bg,
            hover_bg: hover_bg,
            border: bdr,
            elevated_hover: elev,
            with_shadow_xs: false,
            has_checked_state: false,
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
        RstrTactileSpec {
            eid: eid,
            aria: aria,
            radius: 6.0,
            rest_bg: kgpui::transparent_black(),
            hover_bg: p.hover,
            border: kgpui::transparent_black(),
            elevated_hover: false,
            with_shadow_xs: false,
            has_checked_state: false,
            checked_val: false,
        },
        inner,
        p,
    )
}

// --- Sub-Render Helpers ---

fn render_controls_bar(
    rs: const ResponseStream&,
    ui: kui_ui::Ui&,
    base: u64,
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let strip_id = seg_strip_eid(base);
    let sel_id: u64 = if rs.dismissed { 0 } else { status_tab_eid(base, rs.status) };

    var seg_strip = kui_ui::div(ui)
        .id_u64(strip_id)
        .relative()
        .p(2.0)
        .rounded(8.0)
        .bg(p.subtle)
        .border_1()
        .border_color(p.line)
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(2.0);

    if sel_id != 0 {
        seg_strip = seg_strip.child(kui::pro_pill_indicator(
            ui,
            strip_id,
            sel_id,
            6.0,
            p.card,
            p.line,
            true,
        ));
    }

    let tabs: ResponseStreamStatus[4] = [
        ResponseStreamStatus.Streaming,
        ResponseStreamStatus.Stopped,
        ResponseStreamStatus.Failed,
        ResponseStreamStatus.Done,
    ];
    let labels_en: (const u8[:])[4] = ["Streaming", "Stopped", "Failed", "Done"];
    let labels_zh: (const u8[:])[4] = ["流式输出", "手动暂停", "异常中断", "已完成"];

    var ti: i64 = 0;
    while ti < 4 {
        let st = tabs[ti];
        let lbl = tr_zh(zh, labels_en[ti], labels_zh[ti]);
        let selected = rs.status == st && !rs.dismissed;
        let tab_id = status_tab_eid(base, st);
        let hov = ui.is_hovered(tab_id);
        let txt_col = if selected || hov { p.ink } else { p.muted };

        seg_strip = seg_strip.child(
            kui_ui::div(ui)
                .id_u64(tab_id)
                .role(kgpui::Role.Button)
                .aria_label(lbl)
                .tab_index(0)
                .relative()
                .h(25.0)
                .px_pad(9.0)
                .rounded(6.0)
                .flex_row()
                .items_center()
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(
                    kui_ui::text_el(ui, lbl)
                        .text_size(12.0)
                        .font_medium()
                        .text_color(txt_col)
                        .whitespace_nowrap()
                )
        );
        ti += 1;
    }

    let steer_btn = render_pro_btn_tactile(
        ui,
        add_steer_btn_eid(base),
        tr_zh(zh, "Inject steer", "插入引导胶囊"),
        true,
        kui::ProIcon.Plus,
        kui::ProBtnStyle.Secondary,
        p,
    );

    kui_ui::div(ui)
        .w_full()
        .mb(14.0)
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(seg_strip)
        .child(steer_btn)
}

fn render_prompt_row(
    rs: const ResponseStream&,
    ui: kui_ui::Ui&,
    base: u64,
    prompt_max_w: f32,
    p: kui::ProPalette,
) -> kui_ui::El {
    kui_ui::div(ui)
        .w_full()
        .mb(14.0)
        .flex_row()
        .justify_end()
        .child(
            kui_ui::div(ui)
                .id_u64(prompt_bubble_eid(base))
                .max_w(prompt_max_w)
                .px_pad(12.0)
                .py_pad(8.0)
                .rounded_tl(12.0)
                .rounded_tr(12.0)
                .rounded_bl(12.0)
                .rounded_br(4.0)
                .bg(p.card)
                .border_1()
                .border_color(p.line)
                .shadow(rstr_shadow_xs(p.dark))
                .child(
                    kui_ui::text_el(ui, rs.prompt)
                        .text_size(13.0)
                        .line_height(19.0)
                        .text_color(p.ink)
                )
        )
}

fn render_chips_inner(
    rs: ResponseStream&,
    ui: kui_ui::Ui&,
    base: u64,
    rm: bool,
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let max_vis = if rs.expand_chips || rs.chips.len <= 3 { rs.chips.len } else { 3 };
    let hidden_n = if rs.chips.len > max_vis { rs.chips.len - max_vis } else { 0 };

    var chips_col = kui_ui::div(ui)
        .w_full()
        .mb(12.0)
        .flex_col()
        .gap(4.0);

    var seen_queued = false;
    var ci: i64 = 0;
    while ci < max_vis {
        var dy: f32 = 0.0;
        var alpha: f32 = 1.0;
        if !rm {
            let y_val, y_mov = rs.chip_slides[ci].value(rm);
            let age, a_mov = rs.chip_clocks[ci].time(0.22, rm);
            if y_mov || a_mov { ui.request_animation_frame(); }
            dy = y_val;
            if a_mov {
                alpha = 0.25 + 0.75 * kui::pro_ease(kui_ui::clamp01(age / 0.22));
            }
        }

        let kind = rs.chips[ci].kind;
        var badge_txt: const u8[:] = "";
        var badge_bg = p.accent_soft;
        var badge_fg = p.blue;
        match kind {
            Steer => {
                badge_txt = tr_zh(zh, "Steer", "实时引导");
                badge_bg = p.accent_soft;
                badge_fg = p.blue;
            },
            Queued => {
                if !seen_queued {
                    seen_queued = true;
                    badge_txt = tr_zh(zh, "Next", "下一条");
                } else {
                    badge_txt = tr_zh(zh, "Queued", "排队中");
                }
                badge_bg = p.chip;
                badge_fg = p.text;
            },
        }

        var rm_aria: u8[..192] = [];
        rm_aria.append("Remove ");
        let rem_a = utf8_clip(rs.chips[ci].text, 180);
        if rem_a > 0 { rm_aria.append(rs.chips[ci].text[0..rem_a]); }

        let close_btn = render_pro_icon_btn_tactile(
            ui,
            rm_chip_eid(base, rs.chips[ci].id),
            rm_aria,
            kui::ProIcon.Close,
            22.0,
            p,
        );

        chips_col = chips_col.child(
            kui_ui::div(ui)
                .w_full()
                .relative()
                .top(dy)
                .opacity(alpha)
                .h(28.0)
                .pl(6.0)
                .pr(4.0)
                .rounded(7.0)
                .bg(p.card)
                .border_1()
                .border_color(p.line)
                .shadow(rstr_shadow_xs(p.dark))
                .flex_row()
                .items_center()
                .gap(8.0)
                .child(
                    kui_ui::div(ui)
                        .h(20.0)
                        .px_pad(6.0)
                        .rounded(5.0)
                        .bg(badge_bg)
                        .flex_none()
                        .flex_row()
                        .items_center()
                        .child(
                            kui_ui::text_el(ui, badge_txt)
                                .text_size(11.5)
                                .font_medium()
                                .text_color(badge_fg)
                                .whitespace_nowrap()
                        )
                )
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .overflow_hidden()
                        .child(
                            kui_ui::text_el(ui, rs.chips[ci].text)
                                .text_size(12.5)
                                .text_color(p.text)
                                .truncate()
                        )
                )
                .child(close_btn)
        );
        ci += 1;
    }

    if hidden_n > 0 {
        var more_lbl: u8[..48] = [];
        more_lbl.append("+ ");
        more_lbl.append(str(hidden_n));
        more_lbl.push(' ');
        more_lbl.append(tr_zh(zh, "more", "条更多"));
        chips_col = chips_col.child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .justify_start()
                .child(render_pro_btn_tactile(
                    ui,
                    expand_chips_eid(base),
                    more_lbl,
                    false,
                    kui::ProIcon.Plus,
                    kui::ProBtnStyle.Ghost,
                    p,
                ))
        );
    }

    chips_col
}

fn new_para_el(ui: kui_ui::Ui&) -> kui_ui::El {
    kui_ui::div(ui)
        .w_full()
        .min_w_0()
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap_x(3.5)
        .gap_y(2.0)
}

fn render_code_fence(
    ui: kui_ui::Ui&,
    has_lang: bool,
    lang_s: const u8[:],
    code_s: const u8[:],
    p: kui::ProPalette,
) -> kui_ui::El {
    var box_el = kui_ui::div(ui)
        .w_full()
        .px_pad(12.0)
        .py_pad(10.0)
        .rounded(8.0)
        .bg(p.subtle)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(4.0);

    if has_lang && lang_s.len > 0 {
        box_el = box_el.child(
            kui_ui::text_el(ui, lang_s)
                .text_size(11.0)
                .text_color(p.muted)
        );
    }

    // Preserve explicit line breaks inside multi-line code fences while wrapping long lines cleanly.
    var has_nl = false;
    var scan: i64 = 0;
    while scan < code_s.len {
        if code_s[scan] == '\n' { has_nl = true; break; }
        scan += 1;
    }

    if !has_nl {
        box_el = box_el.child(
            kui_ui::text_el(ui, code_s)
                .w_full()
                .font_mono()
                .text_size(12.0)
                .line_height(18.0)
                .text_color(p.ink)
        );
    } else {
        var lines_col = kui_ui::div(ui).w_full().flex_col();
        var lpos: i64 = 0;
        while lpos <= code_s.len {
            let lstart = lpos;
            while lpos < code_s.len && code_s[lpos] != '\n' { lpos += 1; }
            let line_slice = code_s[lstart..lpos];
            lines_col = lines_col.child(
                kui_ui::text_el(ui, line_slice)
                    .w_full()
                    .font_mono()
                    .text_size(12.0)
                    .line_height(18.0)
                    .text_color(p.ink)
            );
            if lpos >= code_s.len { break; }
            lpos += 1;
        }
        box_el = box_el.child(lines_col);
    }

    box_el
}

fn render_body(
    rs: ResponseStream&,
    ui: kui_ui::Ui&,
    base: u64,
    indent_px: f32,
    is_streaming: bool,
    elapsed_ms: f32,
    now: f64,
    rm: bool,
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let seg_len = rs.seg_spans.len;
    let limit = min(rs.word_cursor, seg_len);
    let newest_age = max(0.0, (now - rs.last_advance_at) as f32);
    let newest_alpha: f32 = if !is_streaming || rm {
        1.0
    } else {
        kui_ui::clampf(0.45 + 0.55 * kui::pro_ease(kui_ui::clamp01(newest_age / 0.18)), 0.45, 1.0)
    };
    if is_streaming && newest_age < 0.20 && !rm {
        ui.request_animation_frame();
    }

    var body_col = kui_ui::div(ui)
        .id_u64(body_col_eid(base))
        .w_full()
        .pl(indent_px)
        .mt(8.0)
        .flex_col()
        .gap(10.0);

    var cur_para = new_para_el(ui);
    var cur_para_has_items = false;

    var idx: i64 = 0;
    while idx < limit {
        // Render any steer bend dividers anchored at `idx` with smooth Slide entrance
        var b_idx: i64 = 0;
        while b_idx < rs.bends.len {
            if rs.bends[b_idx].word_index == idx {
                if cur_para_has_items {
                    body_col = body_col.child(cur_para);
                    cur_para = new_para_el(ui);
                    cur_para_has_items = false;
                }
                var b_dy: f32 = 0.0;
                var b_alpha: f32 = 1.0;
                if !rm {
                    let y_v, y_m = rs.bend_slides[b_idx].value(rm);
                    let age, a_m = rs.bend_clocks[b_idx].time(0.20, rm);
                    if y_m || a_m { ui.request_animation_frame(); }
                    b_dy = y_v;
                    if a_m {
                        b_alpha = 0.25 + 0.75 * kui::pro_ease(kui_ui::clamp01(age / 0.20));
                    }
                }
                body_col = body_col.child(
                    kui_ui::div(ui)
                        .w_full()
                        .relative()
                        .top(b_dy)
                        .opacity(b_alpha)
                        .h(18.0)
                        .flex_row()
                        .items_center()
                        .gap(6.0)
                        .child(kui::pro_svg(ui, BEND_ARROW_SVG, 12.0, 24.0, p.blue))
                        .child(
                            kui_ui::text_el(ui, rs.bends[b_idx].text)
                                .text_size(11.5)
                                .text_color(p.muted)
                                .min_w_0()
                                .flex_shrink(1.0)
                                .truncate()
                        )
                        .child(kui_ui::div(ui).flex_1().min_w(16.0).h(1.0).bg(p.line_strong))
                );
            }
            b_idx += 1;
        }

        let is_tail_word = is_streaming && (idx + 2 >= limit);
        let sp = rs.seg_spans[idx];
        let t_lo = sp.text_off as i64;
        let t_hi = (sp.text_off + sp.text_len) as i64;

        match sp.kind {
            Word => {
                cur_para_has_items = true;
                let w_alpha: f32 = if is_tail_word { newest_alpha } else { 1.0 };
                let word_txt = rs.seg_arena[t_lo..t_hi];
                cur_para = cur_para.child(
                    kui_ui::text_el(ui, word_txt)
                        .text_size(13.0)
                        .line_height(20.0)
                        .text_color(p.ink)
                        .whitespace_nowrap()
                        .flex_none()
                        .opacity(w_alpha)
                );
            },
            ParagraphBreak => {
                if cur_para_has_items {
                    body_col = body_col.child(cur_para);
                    cur_para = new_para_el(ui);
                    cur_para_has_items = false;
                }
            },
            CodeFence => {
                if cur_para_has_items {
                    body_col = body_col.child(cur_para);
                    cur_para = new_para_el(ui);
                    cur_para_has_items = false;
                }
                let l_lo = sp.lang_off as i64;
                let l_hi = (sp.lang_off + sp.lang_len) as i64;
                let lang_s: const u8[:] = if sp.has_lang && sp.lang_len > 0 { rs.seg_arena[l_lo..l_hi] } else { "" };
                let code_s: const u8[:] = if sp.text_len > 0 { rs.seg_arena[t_lo..t_hi] } else { "" };
                body_col = body_col.child(render_code_fence(ui, sp.has_lang, lang_s, code_s, p));
            },
        }
        idx += 1;
    }

    // Inline breathing blue caret immediately after the last streamed word
    if is_streaming {
        let breathe: f32 = if rm {
            0.90
        } else {
            let phase = ((elapsed_ms / 1100.0) as f64) * TAU;
            0.38 + 0.57 * (abs(cos(phase)) as f32)
        };
        cur_para_has_items = true;
        cur_para = cur_para.child(
            kui_ui::div(ui)
                .id_u64(caret_eid(base))
                .w(2.0)
                .h(15.0)
                .ml(2.0)
                .rounded(1.0)
                .bg(p.blue.opacity(breathe))
                .flex_none()
        );
    }

    if cur_para_has_items {
        body_col = body_col.child(cur_para);
    }

    // Cut line & error explanation for Stopped / Failed (1:1 with response_stream.rs L1188-1233)
    if rs.status == ResponseStreamStatus.Stopped {
        var cut_s: u8[..64] = [];
        cut_s.append(tr_zh(zh, "Stopped at ", "已暂停于第 "));
        cut_s.append(str(limit));
        cut_s.append(tr_zh(zh, " words", " 词"));
        body_col = body_col.child(
            kui_ui::div(ui)
                .w_full()
                .h(16.0)
                .flex_row()
                .items_center()
                .gap(8.0)
                .child(
                    kui_ui::text_el(ui, cut_s)
                        .text_size(11.5)
                        .text_color(p.muted)
                        .whitespace_nowrap()
                )
                .child(kui_ui::div(ui).flex_1().h(1.0).bg(p.line))
        );
    } else if rs.status == ResponseStreamStatus.Failed {
        var cut_s: u8[..64] = [];
        cut_s.append(tr_zh(zh, "Interrupted at ", "异常中断于第 "));
        cut_s.append(str(limit));
        cut_s.append(tr_zh(zh, " words", " 词"));
        body_col = body_col
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .h(16.0)
                    .flex_row()
                    .items_center()
                    .gap(8.0)
                    .child(
                        kui_ui::text_el(ui, cut_s)
                            .text_size(11.5)
                            .text_color(p.red_ink)
                            .whitespace_nowrap()
                    )
                    .child(kui_ui::div(ui).flex_1().h(1.0).bg(p.red.opacity(0.28)))
            )
            .child(
                kui_ui::text_el(ui, rs.error)
                    .w_full()
                    .text_size(12.0)
                    .line_height(18.0)
                    .text_color(p.text)
            );
    }

    body_col
}

fn render_footer(
    rs: ResponseStream&,
    ui: kui_ui::Ui&,
    base: u64,
    indent_px: f32,
    copy_fresh: bool,
    rm: bool,
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let btn_surface = if p.dark { kui_ui::rgb(0x2c2c2f) } else { p.card };
    let copy_age, copy_anim = rs.copy_clock.time(0.26, rm);
    if copy_anim { ui.request_animation_frame(); }
    let copy_drawn = rm || copy_age > 0.012;

    let footer_row = match rs.status {
        Streaming => {
            let stop_lbl = tr_zh(zh, "Stop", "停止");
            let stop_inner = kui_ui::div(ui)
                .h(28.0)
                .px_pad(8.0)
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(kui::pro_svg(ui, STOP_ROUND_RECT_SVG, 13.0, 24.0, p.strong))
                .child(kui::pro_swap_label(ui, stop_swap_eid(base), stop_lbl, 13.0, p.strong, true))
                .child(
                    kui_ui::div(ui)
                        .h(18.0)
                        .px_pad(5.0)
                        .rounded(4.0)
                        .bg(p.subtle)
                        .border_1()
                        .border_color(p.line)
                        .flex_none()
                        .flex_row()
                        .items_center()
                        .child(
                            kui_ui::text_el(ui, "Esc")
                                .text_size(11.0)
                                .text_color(p.muted)
                                .whitespace_nowrap()
                        )
                );

            let stop_btn = render_tactile_shell(
                ui,
                RstrTactileSpec {
                    eid: stop_btn_eid(base),
                    aria: stop_lbl,
                    radius: 6.0,
                    rest_bg: btn_surface,
                    hover_bg: p.chip_hover,
                    border: p.line_strong,
                    elevated_hover: false,
                    with_shadow_xs: true,
                    has_checked_state: false,
                    checked_val: false,
                },
                stop_inner,
                p,
            );

            kui_ui::div(ui)
                .min_h(28.0)
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(stop_btn)
        },
        Stopped => {
            kui_ui::div(ui)
                .min_h(28.0)
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(render_pro_btn_tactile(
                    ui,
                    continue_btn_eid(base),
                    tr_zh(zh, "Continue", "从断点继续"),
                    true,
                    kui::ProIcon.Play,
                    kui::ProBtnStyle.Secondary,
                    p,
                ))
                .child(render_pro_btn_tactile(
                    ui,
                    dismiss_stop_eid(base),
                    tr_zh(zh, "Dismiss", "移除"),
                    true,
                    kui::ProIcon.Close,
                    kui::ProBtnStyle.Ghost,
                    p,
                ))
        },
        Failed => {
            kui_ui::div(ui)
                .min_h(28.0)
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(render_pro_btn_tactile(
                    ui,
                    retry_btn_eid(base),
                    tr_zh(zh, "Retry", "从断点重试"),
                    true,
                    kui::ProIcon.Refresh,
                    kui::ProBtnStyle.Secondary,
                    p,
                ))
                .child(render_pro_btn_tactile(
                    ui,
                    dismiss_fail_eid(base),
                    tr_zh(zh, "Dismiss", "移除"),
                    true,
                    kui::ProIcon.Close,
                    kui::ProBtnStyle.Ghost,
                    p,
                ))
        },
        Done => {
            let copy_icon_el = if copy_fresh {
                kui::pro_check_draw(ui, copy_chk_eid(base), copy_drawn, 14.0, false, p.green_ink)
                    .id_u64(copy_chk_el_eid(base))
            } else {
                kui::pro_icon(ui, kui::ProIcon.Copy, 14.0, p.muted)
            };
            let copy_inner = kui_ui::div(ui)
                .size(28.0)
                .flex_row()
                .items_center()
                .justify_center()
                .child(copy_icon_el);

            let copy_btn = render_tactile_shell(
                ui,
                RstrTactileSpec {
                    eid: copy_btn_eid(base),
                    aria: tr_zh(zh, "Copy answer", "复制回答"),
                    radius: 6.0,
                    rest_bg: kgpui::transparent_black(),
                    hover_bg: p.hover,
                    border: kgpui::transparent_black(),
                    elevated_hover: false,
                    with_shadow_xs: false,
                    has_checked_state: true,
                    checked_val: copy_fresh,
                },
                copy_inner,
                p,
            );

            let regen_btn = render_pro_icon_btn_tactile(
                ui,
                regen_btn_eid(base),
                tr_zh(zh, "Regenerate answer", "重新生成回答"),
                kui::ProIcon.Refresh,
                28.0,
                p,
            );

            let dur_val, dur_dy = kui::pro_rolling_value(ui, dur_roll_eid(base), rs.meta.duration_ms / 1000.0);
            let tok_val, tok_dy = kui::pro_rolling_value(ui, tok_roll_eid(base), rs.meta.tokens);
            let dur_txt = fmt_one_decimal_s(dur_val);
            let tok_txt = fmt_int_buf(tok_val);

            kui_ui::div(ui)
                .min_h(28.0)
                .flex_row()
                .flex_wrap()
                .items_center()
                .gap(4.0)
                .child(copy_btn)
                .child(regen_btn)
                .child(
                    kui_ui::div(ui)
                        .ml(6.0)
                        .flex_row()
                        .items_center()
                        .gap(4.0)
                        .child(
                            kui_ui::text_el(ui, dur_txt)
                                .relative()
                                .top(dur_dy)
                                .text_size(12.0)
                                .text_color(p.muted)
                                .whitespace_nowrap()
                        )
                        .child(
                            kui_ui::text_el(ui, "·")
                                .text_size(12.0)
                                .text_color(p.muted)
                                .whitespace_nowrap()
                        )
                        .child(
                            kui_ui::text_el(ui, tok_txt)
                                .relative()
                                .top(tok_dy)
                                .text_size(12.0)
                                .text_color(p.muted)
                                .whitespace_nowrap()
                        )
                        .child(
                            kui_ui::text_el(ui, tr_zh(zh, "tokens", "Tokens"))
                                .text_size(12.0)
                                .text_color(p.muted)
                                .whitespace_nowrap()
                        )
                )
        },
    };

    kui_ui::div(ui)
        .w_full()
        .pl(indent_px)
        .mt(10.0)
        .min_h(28.0)
        .child(kui::pro_view_transition(
            ui,
            foot_tx_eid(base),
            status_index(rs.status),
            footer_row,
        ))
}

fn attach_overlay_toast(
    rs: ResponseStream&,
    ui: kui_ui::Ui&,
    base: u64,
    now: f64,
    zh: bool,
    root_el: kui_ui::El,
) -> kui_ui::El {
    if !rs.has_toast { return root_el; }
    let t_eid = toast_eid(base);
    let hov = ui.is_hovered(t_eid);
    let eff_age = max(
        0.0,
        ((if hov && rs.toast_timer.hover_start >= 0.0 {
            rs.toast_timer.hover_start
        } else {
            now
        }) - rs.toast_timer.started - rs.toast_timer.paused) as f32,
    );
    if eff_age >= 2.60 {
        rs.has_toast = false;
        return root_el;
    }
    let msg = tr_zh(zh, "Copied answer to clipboard", "已复制回答至剪贴板");
    root_el.child(kui::pro_timed_toast(ui, t_eid, rs.toast_timer, msg).overlay())
}

// --- Main Render Entrypoint (1:1 with impl Render for ResponseStream) ---

fn render(rs: ResponseStream&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = is_zh(ui);
    let base = stream_base_eid(rs.id_buf);
    let now = kui_ui::now_secs();
    if rs.started_at < 0.0 {
        rs.started_at = now;
        rs.last_advance_at = now;
    }

    // Responsive width sensing (1:1 with measured_width canvas in response_stream.rs L623-625, L1460-1476)
    let measured = ui.bounds_of(base).size.width;
    if measured > 10.0 {
        if abs(rs.measured_width - measured) > 1.0 {
            rs.measured_width = measured;
            ui.request_animation_frame();
        }
    } else if ui.viewport_w > 10.0 {
        rs.measured_width = ui.viewport_w;
    }
    let narrow = rs.measured_width < 380.0;
    let indent_px: f32 = if narrow { 0.0 } else { 24.0 };
    let col_w = min(540.0, max(160.0, rs.measured_width));
    let prompt_max_w = col_w * 0.84;

    var aria_lbl: u8[..96] = [];
    aria_lbl.append(rs.agent.name);
    aria_lbl.append(" answer");

    // 1. Loading skeleton state (response_stream.rs L627-648)
    if rs.loading {
        let elapsed_ms = max(0.0, ((now - rs.started_at) * 1000.0) as f32);
        let sweep = frac_f32(elapsed_ms / 1500.0);
        if !rm { ui.request_animation_frame(); }
        let skel_cap = max(80.0, col_w - 32.0);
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
                    .max_w(540.0)
                    .p(16.0)
                    .flex_col()
                    .gap(10.0)
                    .child(kui::pro_skeleton_bar_shimmer(ui, min(240.0, skel_cap), 26.0, 7.0, sweep + 0.10))
                    .child(kui::pro_skeleton_bar_shimmer(ui, min(140.0, skel_cap), 16.0, 5.0, sweep + 0.25))
                    .child(kui::pro_skeleton_bar_shimmer(ui, min(460.0, skel_cap), 96.0, 8.0, sweep + 0.50))
            );
    }

    // 2. Empty state (response_stream.rs L650-669)
    if rs.empty {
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
                        kui::ProIcon.Sparkles,
                        tr_zh(zh, "No response streaming", "暂无流式回答"),
                        tr_zh(
                            zh,
                            "Streamed agent answers, steer chips, and exact-word recovery controls appear here.",
                            "流式智能体回答、中途引导胶囊与精确词位恢复控件将在此展示。",
                        ),
                    ))
            );
    }

    // 3. Process click & keyboard interactions before advancing stream
    handle_interactions(rs, ui, base, rm);

    // 4. Advance live streaming cursor (ALWAYS advances even under reduced motion!)
    let seg_len = rs.seg_spans.len;
    if rs.status == ResponseStreamStatus.Streaming && !rs.dismissed {
        if rs.has_last_frame {
            var dt = (now - rs.last_frame_secs) as f32;
            if dt < 0.0 { dt = 0.0; }
            if dt > 0.10 { dt = 0.10; }
            rs.stream_accum += dt * rs.words_per_sec;
            let step = floor(rs.stream_accum as f64) as i64;
            if step > 0 {
                rs.stream_accum -= step;
                rs.word_cursor = min(rs.word_cursor + step, seg_len);
                rs.last_advance_at = now;
            }
        }
        rs.last_frame_secs = now;
        rs.has_last_frame = true;
        if rs.word_cursor >= seg_len {
            rs.status = ResponseStreamStatus.Done;
            rs.has_last_frame = false;
        } else {
            ui.request_animation_frame();
        }
    } else {
        rs.has_last_frame = false;
    }

    // 5. 1.8s copy receipt (still expires cleanly under reduced motion!)
    let copy_fresh = rs.has_copied && (now - rs.copied_at_secs) < 1.8;
    if rs.has_copied && !copy_fresh {
        rs.has_copied = false;
    }
    if copy_fresh {
        ui.request_animation_frame();
    }

    let elapsed_ms = max(0.0, ((now - rs.started_at) * 1000.0) as f32);
    let is_streaming = rs.status == ResponseStreamStatus.Streaming;

    // 6. Dismissed state (response_stream.rs L823-864)
    if rs.dismissed {
        var d_col = kui_ui::div(ui)
            .w_full()
            .max_w(540.0)
            .flex_col();
        if rs.interactive_controls {
            d_col = d_col.child(render_controls_bar(rs, ui, base, zh, p));
        }
        if rs.has_prompt {
            d_col = d_col.child(render_prompt_row(rs, ui, base, prompt_max_w, p));
        }
        d_col = d_col.child(
            kui_ui::div(ui)
                .w_full()
                .p(16.0)
                .rounded(10.0)
                .bg(p.card)
                .border_1()
                .border_color(p.line)
                .flex_row()
                .items_center()
                .justify_between()
                .gap(8.0)
                .child(
                    kui_ui::text_el(ui, tr_zh(zh, "Partial response dismissed.", "已移除未完成的流式回答。"))
                        .text_size(12.5)
                        .text_color(p.muted)
                )
                .child(render_pro_btn_tactile(
                    ui,
                    restore_dismissed_eid(base),
                    tr_zh(zh, "Stream again", "重新流式生成"),
                    true,
                    kui::ProIcon.Refresh,
                    kui::ProBtnStyle.Secondary,
                    p,
                ))
        );

        let d_root = kui_ui::div(ui)
            .id_u64(base)
            .role(kgpui::Role.Region)
            .aria_label(aria_lbl)
            .tab_index(0)
            .relative()
            .w_full()
            .min_w_0()
            .py_pad(20.0)
            .flex_row()
            .justify_center()
            .focus_ring(p.focus)
            .child(d_col);
        return attach_overlay_toast(rs, ui, base, now, zh, d_root);
    }

    // 7. Header line (agent_avatar with live pulse & Failed red ink + name + pro_swap_label)
    let avatar_col = if rs.status == ResponseStreamStatus.Failed { p.red_ink } else { p.blue };
    var avatar_seed: u8[..160] = [];
    avatar_seed.append(rs.agent.id);
    avatar_seed.push(' ');
    avatar_seed.append(rs.agent.name);
    avatar_seed.append(" claude");

    let state_lbl: const u8[:] = match rs.status {
        Streaming => tr_zh(zh, "Writing", "正在输出"),
        Stopped => tr_zh(zh, "Stopped", "已暂停"),
        Failed => tr_zh(zh, "Failed", "输出中断"),
        Done => "",
    };
    let state_col = if rs.status == ResponseStreamStatus.Failed { p.red_ink } else { p.muted };

    var head = kui_ui::div(ui)
        .h(20.0)
        .flex_row()
        .items_center()
        .gap(8.0)
        .child(kui::agent_avatar(ui, avatar_seed, 20.0, avatar_col, is_streaming))
        .child(
            kui_ui::text_el(ui, rs.agent.name)
                .text_size(13.0)
                .font_medium()
                .text_color(p.strong)
                .whitespace_nowrap()
        );
    if state_lbl.len > 0 {
        head = head.child(kui::pro_swap_label(
            ui,
            head_state_swap_eid(base),
            state_lbl,
            12.0,
            state_col,
            false,
        ));
    }

    // 8. Steer & queued chips above answer (`pro_fold`)
    let has_chips = rs.chips.len > 0;
    let chips_amt = kui::pro_phase(ui, chips_fold_phase_eid(base), has_chips, 0.24, 0.20);

    var answer_card = kui_ui::div(ui)
        .id_u64(card_eid(base))
        .w_full()
        .p(18.0)
        .rounded(12.0)
        .bg(p.card)
        .border_1()
        .border_color(p.line)
        .shadow(rstr_card_shadow(p.dark))
        .flex_col();

    if has_chips || chips_amt > 0.002 {
        let chips_el = render_chips_inner(rs, ui, base, rm, zh, p);
        answer_card = answer_card.child(kui::pro_fold(
            ui,
            chips_fold_eid(base),
            chips_amt,
            72.0,
            chips_el,
        ));
    }

    answer_card = answer_card
        .child(head)
        .child(render_body(rs, ui, base, indent_px, is_streaming, elapsed_ms, now, rm, zh, p))
        .child(render_footer(rs, ui, base, indent_px, copy_fresh, rm, zh, p));

    // 9. Main column (`max_w(540.0)`) & outer container (`py_pad(20.0)`, `Role.Region`, `focus_ring`)
    var main_col = kui_ui::div(ui)
        .w_full()
        .max_w(540.0)
        .flex_col();
    if rs.interactive_controls {
        main_col = main_col.child(render_controls_bar(rs, ui, base, zh, p));
    }
    if rs.has_prompt {
        main_col = main_col.child(render_prompt_row(rs, ui, base, prompt_max_w, p));
    }
    main_col = main_col.child(answer_card);

    let root_el = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Region)
        .aria_label(aria_lbl)
        .tab_index(0)
        .relative()
        .w_full()
        .min_w_0()
        .py_pad(20.0)
        .flex_row()
        .justify_center()
        .focus_ring(p.focus)
        .child(main_col);

    attach_overlay_toast(rs, ui, base, now, zh, root_el)
}

// Argument-order compatibility overload.
fn render(ui: kui_ui::Ui&, rs: ResponseStream&) -> kui_ui::El {
    render(rs, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: ResponseStream[16] = [ResponseStream {}; 16];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("response-stream"); }
    var out: u8[..48] = [];
    out.append("response-stream-");
    out.append(str(slot));
    out
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let rs .= previews[slot];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        rs = new(sid);
    }
    rs.render(ui)
}

// Backwards-compatible legacy helper using session-isolated state.
fn render_response_stream(ui: kui_ui::Ui&, id_name: const u8[:]) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let rs .= previews[slot];
    var key: u8[..96] = [];
    key.append("demo:response_stream:compat:");
    let rem = utf8_clip(id_name, 56);
    if rem > 0 { key.append(id_name[0..rem]); }
    key.push(':');
    key.append(str(slot));
    if kui_ui::begin_demo(ui, key) {
        rs = new(id_name);
    }
    rs.render(ui)
}
