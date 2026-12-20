// CollaborationStream — Inter-agent collaboration feed with dynamic participant
// filter tabs (`pro_pill_indicator`), Live/Paused toggle (`pro_swap_label`),
// `From -> To` avatars (`agent_avatar` with `StreamAgentTone` & working animation /
// `pro_person_avatar` / `"all"` Users icon), `Handoff` & `Question for you` /
// `Answered` (`pro_check_draw`) badges, reply quote blocks, `"Reply"` / `"Answer"`
// buttons, scrollable feed (`max_height` default 484px), clickable file chips opening
// a centered scrim preview modal (Table / Code / Document), collapsible structured
// payload cards (`pro_fold`), real interactive `Editor` composer with `@agent`
// autocomplete popover (`active_at_query` + `resolve_recipients`), timed toast
// (`pro_timed_toast`), loading skeleton, empty state, keyboard nav, ARIA, & EN/ZH.
// 1:1 source-level, visual, layout, motion, responsive, and interaction pure-K port of upstream KUI:
//   - registry/src/components/collaboration_stream.rs (commit 1bc549e)
//   - apps/story/src/extra_story/affect_pro.rs (L1039-1052)

namespace kui_collaboration_stream;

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
import primitives.editor;
import primitives.clipboard;
import primitives.pro_icons;
import primitives.brand_mark;
import components.pro_chrome;

// --- Capacity Constants ---

const MAX_AGENTS: i64 = 16;
const MAX_MESSAGES: i64 = 20;
const MAX_ATTACHMENTS: i64 = 4;
const MAX_TABLE_COLS: i64 = 5;
const MAX_TABLE_ROWS: i64 = 6;
const MAX_FACTS: i64 = 8;
const MAX_PAYLOAD_ITEMS: i64 = 8;
const MAX_EVENTS: i64 = 32;
const TAU_F: f32 = 6.2831853;

// --- SVG Artwork Constants (1:1 with collaboration_stream.rs L27-29, viewBox 0 0 12 12) ---

const FILE_SHEET_SVG: const u8[:] = "<path d=\"M3.3 1h3.9L10 3.8v6.4c0 .72-.58 1.3-1.3 1.3H3.3c-.72 0-1.3-.58-1.3-1.3V2.3C2 1.58 2.58 1 3.3 1Z\" fill=\"currentColor\" opacity=\"0.35\"></path><path d=\"M7.2 1v1.8c0 .55.45 1 1 1H10Z\" fill=\"currentColor\"></path><rect x=\"3.4\" y=\"5.6\" width=\"2.3\" height=\"1.6\" rx=\"0.4\" fill=\"currentColor\"></rect><rect x=\"6.3\" y=\"5.6\" width=\"2.3\" height=\"1.6\" rx=\"0.4\" fill=\"currentColor\"></rect><rect x=\"3.4\" y=\"7.8\" width=\"2.3\" height=\"1.6\" rx=\"0.4\" fill=\"currentColor\"></rect><rect x=\"6.3\" y=\"7.8\" width=\"2.3\" height=\"1.6\" rx=\"0.4\" fill=\"currentColor\"></rect>";
const FILE_CODE_SVG: const u8[:] = "<path d=\"M3.8 3.6 1.6 6l2.2 2.4M8.2 3.6 10.4 6 8.2 8.4\" stroke=\"currentColor\" stroke-width=\"1.3\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path><path d=\"M6.9 2.8 5.1 9.2\" stroke=\"currentColor\" stroke-width=\"1.3\" stroke-linecap=\"round\" opacity=\"0.55\"></path>";
const FILE_DOC_SVG: const u8[:] = "<path d=\"M3.3 1h3.9L10 3.8v6.4c0 .72-.58 1.3-1.3 1.3H3.3c-.72 0-1.3-.58-1.3-1.3V2.3C2 1.58 2.58 1 3.3 1Z\" fill=\"currentColor\" opacity=\"0.35\"></path><path d=\"M4 6.2h4M4 8.2h2.8\" stroke=\"currentColor\" stroke-width=\"1.1\" stroke-linecap=\"round\"></path>";

let PREVIEW_DEMO_KEYS: (const u8[:])[16] = [
    "demo:collaboration_stream:slot0",  "demo:collaboration_stream:slot1",
    "demo:collaboration_stream:slot2",  "demo:collaboration_stream:slot3",
    "demo:collaboration_stream:slot4",  "demo:collaboration_stream:slot5",
    "demo:collaboration_stream:slot6",  "demo:collaboration_stream:slot7",
    "demo:collaboration_stream:slot8",  "demo:collaboration_stream:slot9",
    "demo:collaboration_stream:slot10", "demo:collaboration_stream:slot11",
    "demo:collaboration_stream:slot12", "demo:collaboration_stream:slot13",
    "demo:collaboration_stream:slot14", "demo:collaboration_stream:slot15",
];

// --- Deterministic ElementId Helpers (matching `pro_eid(&self.id, ...)` in collaboration_stream.rs) ---

fn eid_key(base: u64, suffix: const u8[:]) -> u64 {
    kui_ui::eid_child(base, suffix)
}

fn root_eid(id_str: const u8[:]) -> u64 {
    kui_ui::eid_hash(if id_str.len > 0 { id_str } else { "collaboration-stream" })
}

fn loading_eid(base: u64) -> u64 { eid_key(base, "loading") }
fn empty_eid(base: u64) -> u64 { eid_key(base, "empty") }
fn agent_tabs_eid(base: u64) -> u64 { eid_key(base, "agent-tabs") }
fn live_toggle_eid(base: u64) -> u64 { eid_key(base, "stream-live-toggle-btn") }
fn live_state_swap_eid(base: u64) -> u64 { eid_key(base, "live-state-swap") }
fn stream_scroll_eid(base: u64) -> u64 { eid_key(base, "stream-scroll") }
fn file_prev_pres_eid(base: u64) -> u64 { eid_key(base, "file-prev-pres") }
fn file_preview_scrim_eid(base: u64) -> u64 { eid_key(base, "file-preview-scrim") }
fn file_preview_win_eid(base: u64) -> u64 { eid_key(base, "file-preview-win") }
fn close_preview_eid(base: u64) -> u64 { eid_key(base, "close-preview") }
fn preview_scroll_eid(base: u64) -> u64 { eid_key(base, "preview-scroll") }
fn mention_pop_phase_eid(base: u64) -> u64 { eid_key(base, "mention-pop-pres") }
fn mention_menu_eid(base: u64) -> u64 { eid_key(base, "mention-menu") }
fn reply_banner_phase_eid(base: u64) -> u64 { eid_key(base, "reply-banner-phase") }
fn reply_banner_fold_eid(base: u64) -> u64 { eid_key(base, "reply-banner-fold") }
fn clear_reply_eid(base: u64) -> u64 { eid_key(base, "clear-reply") }
fn composer_box_eid(base: u64) -> u64 { eid_key(base, "composer-box") }
fn composer_editor_eid(base: u64) -> u64 { eid_key(base, "composer-editor") }
fn composer_editor_hit_eid(base: u64) -> u64 { eid_key(base, "composer-editor-hit") }
fn at_mention_btn_eid(base: u64) -> u64 { eid_key(base, "at-mention-btn") }
fn to_summary_swap_eid(base: u64) -> u64 { eid_key(base, "to-summary-swap") }
fn send_msg_btn_eid(base: u64) -> u64 { eid_key(base, "send-msg-btn") }
fn toast_eid(base: u64) -> u64 { eid_key(base, "toast") }

fn ptab_eid(base: u64, key: const u8[:]) -> u64 {
    eid_key(base, str("ptab-", key))
}

fn msg_row_eid(base: u64, mid: const u8[:]) -> u64 {
    eid_key(base, str("msg-row-", mid))
}

fn bubble_eid(base: u64, mid: const u8[:]) -> u64 {
    eid_key(base, str("bubble-", mid))
}

fn quote_eid(base: u64, mid: const u8[:]) -> u64 {
    eid_key(base, str("quote-", mid))
}

fn ans_chk_eid(base: u64, mid: const u8[:]) -> u64 {
    eid_key(base, str("ans-chk-", mid))
}

fn pld_btn_eid(base: u64, mid: const u8[:]) -> u64 {
    eid_key(base, str("pld-btn-", mid))
}

fn payload_phase_eid(base: u64, mid: const u8[:]) -> u64 {
    eid_key(base, str("payload-phase-", mid))
}

fn payload_fold_eid(base: u64, mid: const u8[:]) -> u64 {
    eid_key(base, str("payload-", mid))
}

fn rpl_btn_eid(base: u64, mid: const u8[:]) -> u64 {
    eid_key(base, str("rpl-btn-", mid))
}

fn typing_eid(base: u64, mid: const u8[:]) -> u64 {
    eid_key(base, str("typing-", mid))
}

fn file_chip_eid(base: u64, mid: const u8[:], att_idx: i64) -> u64 {
    eid_key(base, str("file-", mid, "-", att_idx))
}

fn mopt_eid(base: u64, agent_id: const u8[:]) -> u64 {
    eid_key(base, str("mopt-", agent_id))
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

fn buf384(src: const u8[:]) -> u8[..384] {
    var out: u8[..384] = [];
    let n = utf8_clip(src, 384);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn buf512(src: const u8[:]) -> u8[..512] {
    var out: u8[..512] = [];
    let n = utf8_clip(src, 512);
    if n > 0 { out.append(src[0..n]); }
    out
}

fn is_ascii_ws(ch: u8) -> bool {
    ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r'
}

fn ascii_lower(ch: u8) -> u8 {
    if ch >= 'A' && ch <= 'Z' { ch + 32 } else { ch }
}

fn trim_ws(src: const u8[:]) -> const u8[:] {
    var lo: i64 = 0;
    var hi: i64 = src.len;
    while lo < hi && is_ascii_ws(src[lo]) { lo += 1; }
    while hi > lo && is_ascii_ws(src[hi - 1]) { hi -= 1; }
    src[lo..hi]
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

fn contains_ci(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 || needle.len > hay.len { return false; }
    var idx: i64 = 0;
    let limit = hay.len - needle.len;
    while idx <= limit {
        var j: i64 = 0;
        var ok = true;
        while j < needle.len {
            if ascii_lower(hay[idx + j]) != ascii_lower(needle[j]) {
                ok = false;
                break;
            }
            j += 1;
        }
        if ok { return true; }
        idx += 1;
    }
    false
}

fn frac_f32(val: f32) -> f32 {
    let f = val - (floor(val as f64) as f32);
    if f < 0.0 { f + 1.0 } else { f }
}

fn stream_card_shadow(dark: bool) -> kgpui::BoxShadow {
    if dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.38), kui_ui::point(0.0, 2.0), 8.0, -1.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.055), kui_ui::point(0.0, 4.0), 12.0, -2.0)
    }
}

// --- Public Data Types, Constructors & Builders (1:1 Rust Parity) ---

// Accent color slot assigned to a `StreamAgent`.
enum StreamAgentTone {
    Blue,
    Cyan,
    Purple,
    Green,
    Amber,
}

fn tone_color(tone: StreamAgentTone, p: kui::ProPalette) -> kgpui::Hsla {
    match tone {
        Blue => p.blue,
        Cyan => p.cyan,
        Purple => p.purple,
        Green => p.green,
        Amber => p.amber,
    }
}

// Agent participant in `CollaborationStream`.
struct StreamAgent {
    id: u8[..48] = [],
    name: u8[..64] = [],
    has_model: bool = false,
    model: u8[..64] = [],
    tone: StreamAgentTone = StreamAgentTone.Blue,
}

fn agent_new(id: const u8[:], name: const u8[:]) -> StreamAgent {
    StreamAgent {
        id: buf48(id),
        name: buf64(name),
        has_model: false,
        model: [],
        tone: StreamAgentTone.Blue,
    }
}

fn with_model(ag: StreamAgent, model: const u8[:]) -> StreamAgent {
    var out = ag;
    out.has_model = model.len > 0;
    out.model = buf64(model);
    out
}

fn with_tone(ag: StreamAgent, tone: StreamAgentTone) -> StreamAgent {
    var out = ag;
    out.tone = tone;
    out
}

// Semantic kind of a `StreamMessage`.
enum StreamMessageKind {
    Ask,
    Reply,
    Handoff,
    Share,
    Question,
    Spawn,
}

// Single row of cells in a `StreamAttachmentBody.Table`.
struct StreamTableRow {
    cells: u8[..64][..5] = [],
}

fn table_row(
    c0: const u8[:],
    c1: const u8[:] = "",
    c2: const u8[:] = "",
    c3: const u8[:] = "",
    c4: const u8[:] = "",
) -> StreamTableRow {
    var out = StreamTableRow {};
    out.cells.push(buf64(c0));
    if c1.len > 0 || c2.len > 0 || c3.len > 0 || c4.len > 0 {
        out.cells.push(buf64(c1));
    }
    if c2.len > 0 || c3.len > 0 || c4.len > 0 {
        out.cells.push(buf64(c2));
    }
    if c3.len > 0 || c4.len > 0 {
        out.cells.push(buf64(c3));
    }
    if c4.len > 0 {
        out.cells.push(buf64(c4));
    }
    out
}

fn table_row_cells(cells_in: const (u8[..64])[:]) -> StreamTableRow {
    var out = StreamTableRow {};
    var idx: i64 = 0;
    let lim = min(cells_in.len, MAX_TABLE_COLS);
    while idx < lim {
        out.cells.push(cells_in[idx]);
        idx += 1;
    }
    out
}

// Preview format of a `StreamAttachment` chip (exact Rust parity).
enum StreamAttachmentBody {
    Table {
        headers: u8[..64][..5],
        rows: StreamTableRow[..6],
    },
    Code {
        snippet: u8[..512],
    },
    Document {
        has_heading: bool,
        heading: u8[..128],
        body: u8[..512],
    },
}

// Clickable file chip attached to a `StreamMessage`.
struct StreamAttachment {
    label: u8[..64] = [],
    has_meta: bool = false,
    meta: u8[..96] = [],
    content: StreamAttachmentBody = StreamAttachmentBody.Document {
        has_heading: false,
        heading: [],
        body: [],
    },
}

fn table_headers(
    h0: const u8[:],
    h1: const u8[:] = "",
    h2: const u8[:] = "",
    h3: const u8[:] = "",
    h4: const u8[:] = "",
) -> u8[..64][..5] {
    var out: u8[..64][..5] = [];
    out.push(buf64(h0));
    if h1.len > 0 || h2.len > 0 || h3.len > 0 || h4.len > 0 {
        out.push(buf64(h1));
    }
    if h2.len > 0 || h3.len > 0 || h4.len > 0 {
        out.push(buf64(h2));
    }
    if h3.len > 0 || h4.len > 0 {
        out.push(buf64(h3));
    }
    if h4.len > 0 {
        out.push(buf64(h4));
    }
    out
}

fn attachment_table(
    label: const u8[:],
    meta: const u8[:],
    headers: const (u8[..64])[:],
    rows: const StreamTableRow[:],
) -> StreamAttachment {
    var hdrs: u8[..64][..5] = [];
    var hi: i64 = 0;
    let hlim = min(headers.len, MAX_TABLE_COLS);
    while hi < hlim {
        hdrs.push(headers[hi]);
        hi += 1;
    }
    var rws: StreamTableRow[..6] = [];
    var ri: i64 = 0;
    let rlim = min(rows.len, MAX_TABLE_ROWS);
    while ri < rlim {
        rws.push(rows[ri]);
        ri += 1;
    }
    StreamAttachment {
        label: buf64(label),
        has_meta: meta.len > 0,
        meta: buf96(meta),
        content: StreamAttachmentBody.Table {
            headers: hdrs,
            rows: rws,
        },
    }
}

fn attachment_code(label: const u8[:], meta: const u8[:], snippet: const u8[:]) -> StreamAttachment {
    StreamAttachment {
        label: buf64(label),
        has_meta: meta.len > 0,
        meta: buf96(meta),
        content: StreamAttachmentBody.Code {
            snippet: buf512(snippet),
        },
    }
}

fn attachment_document(
    label: const u8[:],
    meta: const u8[:],
    heading: const u8[:],
    body: const u8[:],
) -> StreamAttachment {
    StreamAttachment {
        label: buf64(label),
        has_meta: meta.len > 0,
        meta: buf96(meta),
        content: StreamAttachmentBody.Document {
            has_heading: heading.len > 0,
            heading: buf128(heading),
            body: buf512(body),
        },
    }
}

fn attachment_icon_svg(att: const StreamAttachment&) -> const u8[:] {
    match att.content {
        Table _ => FILE_SHEET_SVG,
        Code _ => FILE_CODE_SVG,
        Document _ => FILE_DOC_SVG,
    }
}

// Structured key-value telemetry pair inside `StreamPayload`.
struct StreamPayloadFact {
    key: u8[..48] = [],
    val: u8[..96] = [],
}

fn payload_fact(key: const u8[:], val: const u8[:]) -> StreamPayloadFact {
    StreamPayloadFact {
        key: buf48(key),
        val: buf96(val),
    }
}

// Structured item row inside `StreamPayload`.
struct StreamPayloadItem {
    has_app: bool = false,
    app: u8[..48] = [],
    label: u8[..64] = [],
    detail: u8[..128] = [],
}

fn payload_item(app: const u8[:], label: const u8[:], detail: const u8[:]) -> StreamPayloadItem {
    StreamPayloadItem {
        has_app: app.len > 0,
        app: buf48(app),
        label: buf64(label),
        detail: buf128(detail),
    }
}

// Structured telemetry and payload facts attached under a `StreamMessage` (`pro_fold`).
struct StreamPayload {
    facts: StreamPayloadFact[..8] = [],
    items: StreamPayloadItem[..8] = [],
}

fn payload_new(
    facts: const StreamPayloadFact[:],
    items: const StreamPayloadItem[:],
) -> StreamPayload {
    var out = StreamPayload {};
    var fi: i64 = 0;
    let flim = min(facts.len, MAX_FACTS);
    while fi < flim {
        out.facts.push(facts[fi]);
        fi += 1;
    }
    var ii: i64 = 0;
    let ilim = min(items.len, MAX_PAYLOAD_ITEMS);
    while ii < ilim {
        out.items.push(items[ii]);
        ii += 1;
    }
    out
}

fn payload_is_empty(pl: const StreamPayload&) -> bool {
    pl.facts.len == 0 && pl.items.len == 0
}

// Single message or spawn event in `CollaborationStream`.
struct StreamMessage {
    id: u8[..48] = [],
    from: u8[..48] = [],
    to: u8[..48] = [],
    kind: StreamMessageKind = StreamMessageKind.Share,
    text: u8[..384] = [],
    has_at: bool = false,
    at: u8[..32] = [],
    has_reply_to: bool = false,
    reply_to: u8[..48] = [],
    typing: bool = false,
    attachments: StreamAttachment[..4] = [],
    has_details: bool = false,
    details: StreamPayload = StreamPayload {},
    // Per-message retained interaction/animation state
    payload_open: bool = false,
    answered_at: f64 = -1.0,
    entered_at: f64 = -1.0,
    entrance: kui_ui::Slide = kui_ui::Slide {},
}

fn message_new(
    id: const u8[:],
    from: const u8[:],
    to: const u8[:],
    kind: StreamMessageKind,
    text: const u8[:],
) -> StreamMessage {
    StreamMessage {
        id: buf48(id),
        from: buf48(from),
        to: buf48(to),
        kind: kind,
        text: buf384(text),
        ..
    }
}

fn with_at(msg: StreamMessage, at: const u8[:]) -> StreamMessage {
    var out = msg;
    out.has_at = at.len > 0;
    out.at = buf32(at);
    out
}

fn with_reply_to(msg: StreamMessage, parent_id: const u8[:]) -> StreamMessage {
    var out = msg;
    out.has_reply_to = parent_id.len > 0;
    out.reply_to = buf48(parent_id);
    out
}

fn with_typing(msg: StreamMessage, typing: bool) -> StreamMessage {
    var out = msg;
    out.typing = typing;
    out
}

fn with_attachments(msg: StreamMessage, atts: const StreamAttachment[:]) -> StreamMessage {
    var out = msg;
    out.attachments.resize(0);
    var idx: i64 = 0;
    let lim = min(atts.len, MAX_ATTACHMENTS);
    while idx < lim {
        out.attachments.push(atts[idx]);
        idx += 1;
    }
    out
}

fn with_details(msg: StreamMessage, details: StreamPayload) -> StreamMessage {
    var out = msg;
    out.has_details = !payload_is_empty(details);
    out.details = details;
    out
}

// Strongly typed events emitted by `CollaborationStream` (exact Rust variants & payloads).
enum CollaborationStreamEvent {
    FocusAgentChanged {
        has_agent: bool,
        agent_id: u8[..48],
    },
    PayloadToggled {
        message_id: u8[..48],
        open: bool,
    },
    PreviewChanged {
        has_label: bool,
        label: u8[..64],
    },
    Send {
        text: u8[..384],
        to: u8[..48][..16],
        has_reply_to: bool,
        reply_to: u8[..48],
    },
}

// --- Pure Mention & Recipient Parsers (1:1 with collaboration_stream.rs L344-384) ---

// Extract `@agent` mention targets from `text`, falling back to `reply_sender` or `["all"]`.
fn resolve_recipients(
    text: const u8[:],
    agents: const StreamAgent[:],
    reply_sender: const u8[:] = "",
) -> u8[..48][..16] {
    var matched: u8[..48][..16] = [];
    var idx: i64 = 0;
    while idx < agents.len && matched.len < MAX_AGENTS {
        let ag .= agents[idx];
        var hit = false;
        if ag.name.len > 0 {
            var by_name: u8[..72] = [];
            by_name.push('@');
            by_name.append(ag.name);
            if contains_ci(text, by_name) {
                hit = true;
            }
        }
        if !hit && ag.id.len > 0 {
            var by_id: u8[..56] = [];
            by_id.push('@');
            by_id.append(ag.id);
            if contains_ci(text, by_id) {
                hit = true;
            }
        }
        if hit {
            matched.push(ag.id);
        }
        idx += 1;
    }
    if matched.len > 0 {
        return matched;
    }
    if reply_sender.len > 0 {
        matched.push(buf48(reply_sender));
        return matched;
    }
    matched.push(buf48("all"));
    matched
}

// Detect an active trailing `@query` token at the end of `text`.
// Returns `(true, lowercase_query)` when `@` is at start or preceded by whitespace
// and has no whitespace after it; otherwise `(false, [])`.
fn active_at_query(text: const u8[:]) -> bool, u8[..64] {
    var end = text.len;
    while end > 0 && text[end - 1] == '\n' {
        end -= 1;
    }
    var last_at: i64 = -1;
    var scan: i64 = end - 1;
    while scan >= 0 {
        if text[scan] == '@' {
            last_at = scan;
            break;
        }
        scan -= 1;
    }
    if last_at < 0 {
        return false, [];
    }
    if last_at > 0 && !is_ascii_ws(text[last_at - 1]) {
        return false, [];
    }
    var out: u8[..64] = [];
    var pos = last_at + 1;
    while pos < end {
        let b = text[pos];
        if is_ascii_ws(b) {
            return false, [];
        }
        if out.len < 64 {
            out.push(ascii_lower(b));
        }
        pos += 1;
    }
    return true, out;
}

// --- Default Sample Data (1:1 with collaboration_stream.rs L386-543) ---

fn default_stream_agents() -> StreamAgent[..16] {
    var out: StreamAgent[..16] = [];
    out.push(
        agent_new("orch", "Orchestrator")
            .with_model("Claude Opus 4.6")
            .with_tone(StreamAgentTone.Blue),
    );
    out.push(
        agent_new("research", "Researcher")
            .with_model("Gemini 2.5 Flash")
            .with_tone(StreamAgentTone.Cyan),
    );
    out.push(
        agent_new("writer", "Writer")
            .with_model("Claude Sonnet 4.6")
            .with_tone(StreamAgentTone.Purple),
    );
    out
}

fn default_stream_messages() -> StreamMessage[..20] {
    var out: StreamMessage[..20] = [];
    out.push(
        message_new(
            "m1",
            "you",
            "orch",
            StreamMessageKind.Ask,
            "Launch the new pricing page by Friday — per-seat plans, keep a generous free tier.",
        )
        .with_at("14:02"),
    );
    out.push(
        message_new(
            "m2",
            "orch",
            "research",
            StreamMessageKind.Spawn,
            "Find out what Linear, Notion, and Figma charge per seat and what their free tiers allow.",
        )
        .with_at("14:02"),
    );

    // m3: Researcher -> Writer (Handoff + pricing-table.csv + sources.json + details)
    let csv_hdrs = table_headers("Product", "Pro / seat", "Free tier cap");
    var csv_rows: StreamTableRow[..6] = [];
    csv_rows.push(table_row("Linear", "$10 / mo", "Unlimited members · 250 issues"));
    csv_rows.push(table_row("Notion", "$12 / mo", "Unlimited blocks · 10 guests"));
    csv_rows.push(table_row("Figma", "$15 / mo", "Unlimited viewers · 3 files"));

    var m3_atts: StreamAttachment[..4] = [];
    m3_atts.push(attachment_table("pricing-table.csv", "3 rows · CSV", csv_hdrs, csv_rows));
    m3_atts.push(attachment_code(
        "sources.json",
        "6 queries · JSON",
        "{\n  \"verified_at\": \"2026-10-30T14:04Z\",\n  \"billing\": \"annual_per_seat\",\n  \"sources\": [\"linear.app/pricing\", \"notion.so/pricing\", \"figma.com/pricing\"]\n}",
    ));

    var m3_facts: StreamPayloadFact[..8] = [];
    m3_facts.push(payload_fact("MODEL", "Gemini 2.5 Flash"));
    m3_facts.push(payload_fact("TOOL CALLS", "web_search × 6"));
    m3_facts.push(payload_fact("TOKENS", "4,820"));
    m3_facts.push(payload_fact("DURATION", "2.1s"));

    var m3_items: StreamPayloadItem[..8] = [];
    m3_items.push(payload_item("linear", "Linear", "$10 / seat · 250 issue free cap"));
    m3_items.push(payload_item("notion", "Notion", "$12 / seat · 10 guest free cap"));
    m3_items.push(payload_item("figma", "Figma", "$15 / seat · 3 starter files"));

    out.push(
        message_new(
            "m3",
            "research",
            "writer",
            StreamMessageKind.Handoff,
            "Linear $10, Notion $12, Figma $15 per seat. None cap members on free — Notion caps guests at 10 and Linear caps issues at 250.",
        )
        .with_at("14:04")
        .with_attachments(m3_atts)
        .with_details(payload_new(m3_facts, m3_items)),
    );

    // m4: Writer -> You (Question, reply_to m1, copy-draft.md, details)
    var m4_atts: StreamAttachment[..4] = [];
    m4_atts.push(attachment_document(
        "copy-draft.md",
        "Draft v1 · Markdown",
        "Kense Pricing Tiers (Draft v1)",
        "• Free — Unlimited seats, up to 3 active workflows.\n• Pro ($12 / seat) — Unlimited runs, Handoff Swimlanes & Agent Ledger.\n• Enterprise — SSO, custom retention, dedicated cluster.",
    ));

    var m4_facts: StreamPayloadFact[..8] = [];
    m4_facts.push(payload_fact("MODEL", "Claude Sonnet 4.6"));
    m4_facts.push(payload_fact("BLOCKED ON", "Enterprise price display"));
    var m4_items: StreamPayloadItem[..8] = [];

    out.push(
        message_new(
            "m4",
            "writer",
            "you",
            StreamMessageKind.Question,
            "Should the Enterprise tier display 'Custom annual' or a transparent '$49 / seat' anchor price?",
        )
        .with_at("14:05")
        .with_reply_to("m1")
        .with_attachments(m4_atts)
        .with_details(payload_new(m4_facts, m4_items)),
    );

    // m5: Orchestrator -> Researcher (Share, typing = true)
    out.push(
        message_new(
            "m5",
            "orch",
            "research",
            StreamMessageKind.Share,
            "Cross-checking annual discount percentages while Writer waits on your answer…",
        )
        .with_at("14:06")
        .with_typing(true),
    );
    out
}

// --- Bilingual Localization Helpers for Built-In Sample Strings ---

fn localize_sample_text(src: const u8[:], zh: bool) -> const u8[:] {
    if !zh { return src; }
    if bytes_eq(src, "Launch the new pricing page") { return "上线新版定价页"; }
    if bytes_eq(src, "Launch the new pricing page by Friday — per-seat plans, keep a generous free tier.") {
        return "周五前上线新版定价页：按席位计费，并保留慷慨的免费档。";
    }
    if bytes_eq(src, "Find out what Linear, Notion, and Figma charge per seat and what their free tiers allow.") {
        return "调研 Linear、Notion 与 Figma 的席位单价及免费版额度。";
    }
    if bytes_eq(src, "Linear $10, Notion $12, Figma $15 per seat. None cap members on free — Notion caps guests at 10 and Linear caps issues at 250.") {
        return "Linear $10、Notion $12、Figma $15/席位。三家免费版均不限成员数（Notion 限制 10 名访客，Linear 限制 250 个 Issue）。";
    }
    if bytes_eq(src, "Should the Enterprise tier display 'Custom annual' or a transparent '$49 / seat' anchor price?") {
        return "企业版一栏应当显示“按年定制报价”，还是直接标出透明的“$49 / 席位”锚定价格？";
    }
    if bytes_eq(src, "Cross-checking annual discount percentages while Writer waits on your answer…") {
        return "等待你确认企业版定价期间，正在交叉核验年付折扣比例…";
    }
    if bytes_eq(src, "Kense Pricing Tiers (Draft v1)") { return "Kense 套餐方案草稿 v1"; }
    if bytes_eq(src, "• Free — Unlimited seats, up to 3 active workflows.\n• Pro ($12 / seat) — Unlimited runs, Handoff Swimlanes & Agent Ledger.\n• Enterprise — SSO, custom retention, dedicated cluster.") {
        return "• 免费版 — 不限成员席位，支持 3 条活跃工作流。\n• 专业版（$12 / 席位）— 不限运行次数，解锁交接泳道与审计账本。\n• 企业版 — SSO 单点登录、专属集群与合规留存。";
    }
    if bytes_eq(src, "Product") { return "产品"; }
    if bytes_eq(src, "Pro / seat") { return "专业版单价"; }
    if bytes_eq(src, "Free tier cap") { return "免费版上限"; }
    if bytes_eq(src, "MODEL") { return "模型"; }
    if bytes_eq(src, "TOOL CALLS") { return "工具调用"; }
    if bytes_eq(src, "TOKENS") { return "TOKEN"; }
    if bytes_eq(src, "DURATION") { return "耗时"; }
    if bytes_eq(src, "BLOCKED ON") { return "等待决策"; }
    if bytes_eq(src, "Enterprise price display") { return "企业版价格展示方式"; }
    if bytes_eq(src, "$10 / seat · 250 issue free cap") { return "$10 / 席 · 250 Issue 上限"; }
    if bytes_eq(src, "$12 / seat · 10 guest free cap") { return "$12 / 席 · 10 访客上限"; }
    if bytes_eq(src, "$15 / seat · 3 starter files") { return "$15 / 席 · 3 初始文件"; }
    if bytes_eq(src, "now") { return "刚刚"; }
    src
}

// --- Primary Component State ---

struct CollaborationStream {
    id_buf: u8[..48] = [],
    has_title: bool = false,
    title: u8[..96] = [],
    has_task: bool = false,
    task: u8[..128] = [],
    agents: StreamAgent[..16] = [],
    messages: StreamMessage[..20] = [],
    has_focus_agent: bool = false,
    focus_agent: u8[..48] = [],
    // Preview modal state (keeps cached copy for smooth 150ms fade-out)
    has_preview: bool = false,
    preview_sender: u8[..64] = [],
    preview_att: StreamAttachment = StreamAttachment {},
    // Reply banner & mention menu state
    has_replying_to: bool = false,
    replying_to: u8[..48] = [],
    last_reply_is_q: bool = false,
    last_reply_summary: u8[..160] = [],
    mention_menu_open: bool = false,
    mention_dismissed_for_at: bool = false,
    mention_cursor: i64 = 0,
    mention_navigated: bool = false,
    composer_enabled: bool = true,
    live: bool = true,
    max_height: f32 = 484.0,
    loading: bool = false,
    empty: bool = false,
    next_seq: i64 = 100,
    boot_at: f64 = -1.0,
    // Interactive single-line Editor
    editor: kui::Editor = kui::Editor { id: 0, .. },
    editor_focused: bool = false,
    pending_focus_editor: bool = false,
    // Timed toast state
    has_toast: bool = false,
    toast_msg: u8[..160] = [],
    toast_timer: kui::ProToastTimer = kui::ProToastTimer {},
    // Typed event log
    event_log: CollaborationStreamEvent[..32] = [],
}

fn new(id: const u8[:] = "collaboration-stream") -> CollaborationStream {
    let base = root_eid(id);
    var ed = kui::editor_new(
        "collaboration-stream-editor",
        kui::InputMode.Single,
        "Message the agents — type @ to mention or answer a question…",
    );
    ed.id = composer_editor_eid(base);
    CollaborationStream {
        id_buf: buf48(id),
        has_title: false,
        title: [],
        has_task: true,
        task: buf128("Launch the new pricing page"),
        agents: default_stream_agents(),
        messages: default_stream_messages(),
        has_focus_agent: false,
        focus_agent: [],
        has_preview: false,
        preview_sender: [],
        preview_att: StreamAttachment {},
        has_replying_to: false,
        replying_to: [],
        last_reply_is_q: false,
        last_reply_summary: [],
        mention_menu_open: false,
        mention_dismissed_for_at: false,
        mention_cursor: 0,
        mention_navigated: false,
        composer_enabled: true,
        live: true,
        max_height: 484.0,
        loading: false,
        empty: false,
        next_seq: 100,
        boot_at: kui_ui::now_secs(),
        editor: ed,
        editor_focused: false,
        pending_focus_editor: false,
        has_toast: false,
        toast_msg: [],
        toast_timer: kui::ProToastTimer {},
        event_log: [],
    }
}

fn populate_default_stream(cs: CollaborationStream&) {
    cs = new("collaboration-stream");
}

// --- Builders (1:1 with collaboration_stream.rs L642-700) ---

fn with_title(cs: CollaborationStream, title: const u8[:]) -> CollaborationStream {
    var out = cs;
    out.has_title = title.len > 0;
    out.title = buf96(title);
    out
}

fn with_task(cs: CollaborationStream, task: const u8[:]) -> CollaborationStream {
    var out = cs;
    out.has_task = task.len > 0;
    out.task = buf128(task);
    out
}

fn with_agents(cs: CollaborationStream, agents_in: const StreamAgent[:]) -> CollaborationStream {
    var out = cs;
    out.agents.resize(0);
    var idx: i64 = 0;
    let lim = min(agents_in.len, MAX_AGENTS);
    while idx < lim {
        out.agents.push(agents_in[idx]);
        idx += 1;
    }
    out
}

fn with_messages(cs: CollaborationStream, messages_in: const StreamMessage[:]) -> CollaborationStream {
    var out = cs;
    out.messages.resize(0);
    var idx: i64 = 0;
    let lim = min(messages_in.len, MAX_MESSAGES);
    while idx < lim {
        out.messages.push(messages_in[idx]);
        idx += 1;
    }
    out
}

fn with_focus_agent(cs: CollaborationStream, agent_id: const u8[:]) -> CollaborationStream {
    var out = cs;
    out.has_focus_agent = agent_id.len > 0;
    out.focus_agent = buf48(agent_id);
    out
}

fn with_live(cs: CollaborationStream, live: bool) -> CollaborationStream {
    var out = cs;
    out.live = live;
    out
}

fn with_composer(cs: CollaborationStream, enabled: bool) -> CollaborationStream {
    var out = cs;
    out.composer_enabled = enabled;
    out
}

fn with_max_height(cs: CollaborationStream, max_height: f32) -> CollaborationStream {
    var out = cs;
    out.max_height = max(200.0, max_height);
    out
}

fn with_loading(cs: CollaborationStream, loading: bool) -> CollaborationStream {
    var out = cs;
    out.loading = loading;
    out
}

fn with_empty(cs: CollaborationStream, empty: bool) -> CollaborationStream {
    var out = cs;
    out.empty = empty;
    out
}

// --- Queries, Event Log & Mutators ---

fn id(cs: const CollaborationStream&) -> const u8[:] { cs.id_buf }
fn agents(cs: const CollaborationStream&) -> const StreamAgent[:] { cs.agents }
fn messages(cs: const CollaborationStream&) -> const StreamMessage[:] { cs.messages }
fn focus_agent(cs: const CollaborationStream&) -> const u8[:] {
    if cs.has_focus_agent { cs.focus_agent } else { "" }
}
fn is_live(cs: const CollaborationStream&) -> bool { cs.live }
fn set_live(cs: CollaborationStream&, live: bool) { cs.live = live; }
fn is_loading(cs: const CollaborationStream&) -> bool { cs.loading }
fn set_loading(cs: CollaborationStream&, loading: bool) { cs.loading = loading; }
fn is_empty(cs: const CollaborationStream&) -> bool { cs.empty }
fn set_empty(cs: CollaborationStream&, empty: bool) { cs.empty = empty; }
fn is_composer_enabled(cs: const CollaborationStream&) -> bool { cs.composer_enabled }
fn max_height(cs: const CollaborationStream&) -> f32 { cs.max_height }
fn has_open_preview(cs: const CollaborationStream&) -> bool { cs.has_preview }
fn replying_to_id(cs: const CollaborationStream&) -> const u8[:] {
    if cs.has_replying_to { cs.replying_to } else { "" }
}

fn emit_event(cs: CollaborationStream&, ev: CollaborationStreamEvent) {
    if cs.event_log.len < MAX_EVENTS {
        cs.event_log.push(ev);
    } else {
        var idx: i64 = 1;
        while idx < cs.event_log.len {
            cs.event_log[idx - 1] = cs.event_log[idx];
            idx += 1;
        }
        cs.event_log[cs.event_log.len - 1] = ev;
    }
}

fn events(cs: const CollaborationStream&) -> const CollaborationStreamEvent[:] {
    cs.event_log
}

fn clear_events(cs: CollaborationStream&) {
    cs.event_log.resize(0);
}

fn drain_events(cs: CollaborationStream&) -> CollaborationStreamEvent[..32] {
    let out = cs.event_log;
    cs.event_log.resize(0);
    out
}

fn trigger_toast(cs: CollaborationStream&, msg: const u8[:]) {
    cs.has_toast = true;
    cs.toast_msg = buf160(msg);
    cs.toast_timer = kui::ProToastTimer {
        started: kui_ui::now_secs(),
        paused: 0.0,
        hover_start: -1.0,
    };
}

fn find_agent_idx(agents_in: const StreamAgent[:], aid: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < agents_in.len {
        if bytes_eq(agents_in[idx].id, aid) {
            return idx;
        }
        idx += 1;
    }
    -1
}

fn find_message_idx(msgs: const StreamMessage[:], mid: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < msgs.len {
        if bytes_eq(msgs[idx].id, mid) {
            return idx;
        }
        idx += 1;
    }
    -1
}

fn is_question_answered_in(msgs: const StreamMessage[:], question_id: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < msgs.len {
        if bytes_eq(msgs[idx].from, "you")
            && msgs[idx].has_reply_to
            && bytes_eq(msgs[idx].reply_to, question_id)
        {
            return true;
        }
        idx += 1;
    }
    false
}

fn is_question_answered(cs: const CollaborationStream&, question_id: const u8[:]) -> bool {
    is_question_answered_in(cs.messages, question_id)
}

fn any_message_typing(msgs: const StreamMessage[:]) -> bool {
    var idx: i64 = 0;
    while idx < msgs.len {
        if msgs[idx].typing { return true; }
        idx += 1;
    }
    false
}

fn has_typing_from(msgs: const StreamMessage[:], aid: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < msgs.len {
        if msgs[idx].typing && bytes_eq(msgs[idx].from, aid) {
            return true;
        }
        idx += 1;
    }
    false
}

fn any_msg_animating(msgs: const StreamMessage[:], now: f64) -> bool {
    var idx: i64 = 0;
    while idx < msgs.len {
        if msgs[idx].entered_at >= 0.0 {
            let _, _, moving = msgs[idx].entrance.sample(now);
            let age = (now - msgs[idx].entered_at) as f32;
            if moving || (age >= 0.0 && age < 0.26) {
                return true;
            }
        }
        if msgs[idx].answered_at >= 0.0 {
            let a_age = (now - msgs[idx].answered_at) as f32;
            if a_age >= 0.0 && a_age < 0.30 {
                return true;
            }
        }
        idx += 1;
    }
    false
}

fn set_focus_agent(cs: CollaborationStream&, next_id: const u8[:]) {
    let next_has = next_id.len > 0;
    if cs.has_focus_agent == next_has && (!next_has || bytes_eq(cs.focus_agent, next_id)) {
        return;
    }
    cs.has_focus_agent = next_has;
    cs.focus_agent = buf48(next_id);
    cs.emit_event(CollaborationStreamEvent.FocusAgentChanged {
        has_agent: next_has,
        agent_id: cs.focus_agent,
    });
}

fn toggle_payload(cs: CollaborationStream&, msg_id: const u8[:]) {
    let idx = find_message_idx(cs.messages, msg_id);
    if idx < 0 { return; }
    let next_open = !cs.messages[idx].payload_open;
    cs.messages[idx].payload_open = next_open;
    cs.emit_event(CollaborationStreamEvent.PayloadToggled {
        message_id: buf48(msg_id),
        open: next_open,
    });
}

fn open_preview(cs: CollaborationStream&, sender_name: const u8[:], att: StreamAttachment) {
    cs.has_preview = true;
    cs.preview_sender = buf64(sender_name);
    cs.preview_att = att;
    cs.emit_event(CollaborationStreamEvent.PreviewChanged {
        has_label: true,
        label: att.label,
    });
}

fn close_preview(cs: CollaborationStream&) {
    if !cs.has_preview { return; }
    cs.has_preview = false;
    cs.emit_event(CollaborationStreamEvent.PreviewChanged {
        has_label: false,
        label: [],
    });
}

fn start_reply(cs: CollaborationStream&, msg_id: const u8[:]) {
    if find_message_idx(cs.messages, msg_id) < 0 { return; }
    cs.has_replying_to = true;
    cs.replying_to = buf48(msg_id);
    cs.pending_focus_editor = true;
}

fn cancel_reply(cs: CollaborationStream&) {
    cs.has_replying_to = false;
    cs.replying_to.resize(0);
}

fn insert_mention(cs: CollaborationStream&, agent_name: const u8[:]) {
    let cur = kui::text_value(cs.editor);
    let has_at, _ = active_at_query(cur);
    var next_buf: u8[..256] = [];
    if has_at {
        var end = cur.len;
        while end > 0 && cur[end - 1] == '\n' { end -= 1; }
        var last_at: i64 = -1;
        var scan = end - 1;
        while scan >= 0 {
            if cur[scan] == '@' {
                last_at = scan;
                break;
            }
            scan -= 1;
        }
        if last_at > 0 {
            let prefix_len = utf8_clip(cur[0..last_at], 256);
            if prefix_len > 0 { next_buf.append(cur[0..prefix_len]); }
        }
    } else if cur.len > 0 {
        let prefix_len = utf8_clip(cur, 256);
        if prefix_len > 0 { next_buf.append(cur[0..prefix_len]); }
        if next_buf.len < 256 && next_buf[next_buf.len - 1] != ' ' {
            next_buf.push(' ');
        }
    }
    if next_buf.len < 256 { next_buf.push('@'); }
    let rem_name = 256 - next_buf.len;
    let name_n = utf8_clip(agent_name, rem_name);
    if name_n > 0 { next_buf.append(agent_name[0..name_n]); }
    if next_buf.len < 256 { next_buf.push(' '); }

    kui::set_text(cs.editor, next_buf);
    cs.mention_menu_open = false;
    cs.mention_dismissed_for_at = false;
    cs.mention_cursor = 0;
    cs.mention_navigated = false;
    cs.pending_focus_editor = true;
}

fn submit_composer_lang(cs: CollaborationStream&, zh: bool, rm: bool) {
    let raw = kui::text_value(cs.editor);
    let trimmed = trim_ws(raw);
    if trimmed.len == 0 {
        return;
    }
    let text_copy = buf384(trimmed);

    var reply_sender: u8[..48] = [];
    var had_reply = false;
    var reply_id: u8[..48] = [];
    if cs.has_replying_to && cs.replying_to.len > 0 {
        had_reply = true;
        reply_id = cs.replying_to;
        let ridx = find_message_idx(cs.messages, reply_id);
        if ridx >= 0 {
            reply_sender = cs.messages[ridx].from;
        }
    }

    let to_list = resolve_recipients(text_copy, cs.agents, reply_sender);
    let primary_to: u8[..48] = if to_list.len > 0 { to_list[0] } else { buf48("all") };

    cs.has_replying_to = false;
    cs.replying_to.resize(0);
    cs.next_seq += 1;
    let new_id = buf48(str("u-", cs.next_seq));
    let now = kui_ui::now_secs();

    var ent_slide = kui_ui::slide_new(12.0);
    ent_slide.duration(0.0, 0.26, rm);

    var msg = message_new(
        new_id,
        "you",
        primary_to,
        if had_reply { StreamMessageKind.Reply } else { StreamMessageKind.Ask },
        text_copy,
    )
    .with_at(if zh { "刚刚" } else { "now" });
    if had_reply {
        msg = msg.with_reply_to(reply_id);
        let qidx = find_message_idx(cs.messages, reply_id);
        if qidx >= 0 {
            cs.messages[qidx].answered_at = if rm { -1.0 } else { now };
        }
    }
    msg.entrance = ent_slide;
    msg.entered_at = if rm { -1.0 } else { now };

    if cs.messages.len < MAX_MESSAGES {
        cs.messages.push(msg);
    } else {
        var sh: i64 = 1;
        while sh < cs.messages.len {
            cs.messages[sh - 1] = cs.messages[sh];
            sh += 1;
        }
        cs.messages[cs.messages.len - 1] = msg;
    }

    cs.mention_menu_open = false;
    cs.mention_dismissed_for_at = false;
    cs.mention_cursor = 0;
    cs.mention_navigated = false;
    kui::set_text(cs.editor, "");

    cs.trigger_toast(if zh { "已发送至协作流" } else { "Sent to collaboration stream" });
    cs.emit_event(CollaborationStreamEvent.Send {
        text: text_copy,
        to: to_list,
        has_reply_to: had_reply,
        reply_to: reply_id,
    });
}

fn submit_composer(cs: CollaborationStream&) {
    let zh = kui::ui_language() == kui::UiLanguage.Chinese;
    let rm = kui::disabled_motion();
    submit_composer_lang(cs, zh, rm);
}

// --- Dynamic Participant Display & Avatar Helpers (ZERO Hardcoding) ---

fn participant_display(ui: const kui_ui::Ui&, agents_in: const StreamAgent[:], pid: const u8[:]) -> const u8[:] {
    if bytes_eq(pid, "you") {
        return kui::tr(ui, "You", "你");
    }
    if bytes_eq(pid, "all") {
        return kui::tr(ui, "Everyone", "全员");
    }
    let idx = find_agent_idx(agents_in, pid);
    if idx >= 0 {
        return agents_in[idx].name;
    }
    pid
}

fn agent_avatar_seed(ag: const StreamAgent&) -> u8[..128] {
    var out: u8[..128] = [];
    if ag.has_model && ag.model.len > 0 {
        let n1 = utf8_clip(ag.model, 128);
        if n1 > 0 { out.append(ag.model[0..n1]); }
    } else {
        out.append("claude");
    }
    if out.len < 128 { out.push(' '); }
    let rem = 128 - out.len;
    let n2 = utf8_clip(ag.name, rem);
    if n2 > 0 { out.append(ag.name[0..n2]); }
    out
}

fn render_participant_avatar(
    ui: kui_ui::Ui&,
    agents_in: const StreamAgent[:],
    pid: const u8[:],
    side: f32,
    busy: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    if bytes_eq(pid, "you") {
        return kui::pro_person_avatar(ui, "You", side, true, kui::ProPresence.Hidden);
    }
    if bytes_eq(pid, "all") {
        return kui_ui::div(ui)
            .size(side)
            .flex_none()
            .rounded(round(side * 0.30))
            .bg(p.chip)
            .border_1()
            .border_color(p.line)
            .flex_row()
            .items_center()
            .justify_center()
            .child(kui::pro_icon(ui, kui::ProIcon.Users, max(10.0, side * 0.62), p.muted));
    }
    let idx = find_agent_idx(agents_in, pid);
    if idx >= 0 {
        let ag .= agents_in[idx];
        let seed = agent_avatar_seed(ag);
        return kui::agent_avatar(ui, seed, side, tone_color(ag.tone, p), busy);
    }
    var fallback: u8[..64] = [];
    let n1 = utf8_clip(pid, 56);
    if n1 > 0 { fallback.append(pid[0..n1]); }
    fallback.append(" claude");
    kui::agent_avatar(ui, fallback, side, p.blue, busy)
}

fn collect_matching_agents(agents_in: const StreamAgent[:], query: const u8[:]) -> i64[..16] {
    var out: i64[..16] = [];
    var idx: i64 = 0;
    while idx < agents_in.len && out.len < MAX_AGENTS {
        let ag .= agents_in[idx];
        if query.len == 0 || contains_ci(ag.name, query) || contains_ci(ag.id, query) {
            out.push(idx);
        }
        idx += 1;
    }
    out
}

// --- Pre-Render Interaction Dispatch Helpers (`const T[:]` + `while`) ---

fn btn_activated(ui: const kui_ui::Ui&, eid: u64, key_activate: bool) -> bool {
    ui.was_clicked(eid) || (key_activate && ui.is_focused(eid))
}

fn find_clicked_agent_tab(
    ui: const kui_ui::Ui&,
    base: u64,
    agents_in: const StreamAgent[:],
    key_activate: bool,
) -> i64 {
    var idx: i64 = 0;
    while idx < agents_in.len {
        if btn_activated(ui, ptab_eid(base, agents_in[idx].id), key_activate) {
            return idx;
        }
        idx += 1;
    }
    -1
}

fn find_clicked_payload_msg(
    ui: const kui_ui::Ui&,
    base: u64,
    msgs: const StreamMessage[:],
    key_activate: bool,
) -> i64 {
    var idx: i64 = 0;
    while idx < msgs.len {
        if msgs[idx].kind != StreamMessageKind.Spawn
            && msgs[idx].has_details
            && !payload_is_empty(msgs[idx].details)
        {
            if btn_activated(ui, pld_btn_eid(base, msgs[idx].id), key_activate) {
                return idx;
            }
        }
        idx += 1;
    }
    -1
}

fn find_clicked_reply_msg(
    ui: const kui_ui::Ui&,
    base: u64,
    msgs: const StreamMessage[:],
    key_activate: bool,
) -> i64 {
    var idx: i64 = 0;
    while idx < msgs.len {
        if msgs[idx].kind != StreamMessageKind.Spawn && !bytes_eq(msgs[idx].from, "you") {
            if btn_activated(ui, rpl_btn_eid(base, msgs[idx].id), key_activate) {
                return idx;
            }
        }
        idx += 1;
    }
    -1
}

fn find_clicked_attachment_in_msg(
    ui: const kui_ui::Ui&,
    base: u64,
    mid: const u8[:],
    atts: const StreamAttachment[:],
    key_activate: bool,
) -> i64 {
    var ai: i64 = 0;
    while ai < atts.len {
        if btn_activated(ui, file_chip_eid(base, mid, ai), key_activate) {
            return ai;
        }
        ai += 1;
    }
    -1
}

fn find_clicked_attachment(
    ui: const kui_ui::Ui&,
    base: u64,
    msgs: const StreamMessage[:],
    key_activate: bool,
) -> i64, i64 {
    var mi: i64 = 0;
    while mi < msgs.len {
        if msgs[mi].kind != StreamMessageKind.Spawn && msgs[mi].attachments.len > 0 {
            let ai = find_clicked_attachment_in_msg(
                ui,
                base,
                msgs[mi].id,
                msgs[mi].attachments,
                key_activate,
            );
            if ai >= 0 {
                return mi, ai;
            }
        }
        mi += 1;
    }
    return -1, -1;
}

fn find_clicked_mention_opt(
    ui: const kui_ui::Ui&,
    base: u64,
    agents_in: const StreamAgent[:],
    matched_idxs: const i64[:],
    key_activate: bool,
) -> i64 {
    var idx: i64 = 0;
    while idx < matched_idxs.len {
        let ag_i = matched_idxs[idx];
        if ag_i >= 0 && ag_i < agents_in.len {
            if btn_activated(ui, mopt_eid(base, agents_in[ag_i].id), key_activate) {
                return ag_i;
            }
        }
        idx += 1;
    }
    -1
}

fn update_interactions(
    cs: CollaborationStream&,
    ui: kui_ui::Ui&,
    base: u64,
    zh: bool,
    rm: bool,
) {
    let ed_id = composer_editor_eid(base);
    if cs.editor.id != ed_id {
        cs.editor.id = ed_id;
    }
    cs.editor.mode = kui::InputMode.Single;
    cs.editor.disabled = !cs.composer_enabled;

    // Scan keyboard events for this frame.
    var has_escape = false;
    var has_return = false;
    var has_space = false;
    var has_up = false;
    var has_down = false;
    var has_tab = false;
    var ki: i64 = 0;
    while ki < ui.events.len {
        let ev = ui.events[ki];
        if ev.kind == kui_ui::UiEventKind.KeyDown {
            let kname = ui.event_key_name(ev);
            if kname == "Escape" { has_escape = true; }
            else if kname == "Return" || kname == "Enter" { has_return = true; }
            else if kname == "Space" || kname == " " { has_space = true; }
            else if kname == "Up" || kname == "ArrowUp" { has_up = true; }
            else if kname == "Down" || kname == "ArrowDown" { has_down = true; }
            else if kname == "Tab" { has_tab = true; }
        }
        ki += 1;
    }

    // 1. Centered scrim modal preview captures interaction while open.
    if cs.has_preview {
        let close_hit = ui.was_clicked(close_preview_eid(base))
            || ((has_return || has_space) && ui.is_focused(close_preview_eid(base)));
        let scrim_hit = ui.was_clicked(file_preview_scrim_eid(base));
        if has_escape || close_hit || scrim_hit {
            cs.close_preview();
        }
        return;
    }

    let was_ed_focused = cs.editor_focused;

    // Determine whether @mention popup was open entering this frame.
    let draft_before = kui::text_value(cs.editor);
    let has_at_before, at_q_before = active_at_query(draft_before);
    let show_mentions_before = cs.composer_enabled
        && (cs.mention_menu_open || (has_at_before && !cs.mention_dismissed_for_at));
    let filter_q_before: const u8[:] = if has_at_before && !cs.mention_dismissed_for_at {
        at_q_before
    } else {
        ""
    };
    let matched_before = if show_mentions_before {
        collect_matching_agents(cs.agents, filter_q_before)
    } else {
        []
    };
    let mention_open_before = show_mentions_before && matched_before.len > 0;

    // 2. Mention option clicks take priority before composer focus/blur.
    var consumed = false;
    if mention_open_before {
        let key_act_mopt = (has_return || has_space) && !ui.is_focused(ed_id);
        let picked_ag = find_clicked_mention_opt(ui, base, cs.agents, matched_before, key_act_mopt);
        if picked_ag >= 0 {
            let ag_nm = cs.agents[picked_ag].name;
            cs.insert_mention(ag_nm);
            ui.set_focus(ed_id, false);
            cs.pending_focus_editor = false;
            cs.editor_focused = true;
            consumed = true;
        }
    }

    // 3. Clicking composer input slot focuses the real Editor.
    if !consumed && cs.composer_enabled {
        let hit_id = composer_editor_hit_eid(base);
        let box_id = composer_box_eid(base);
        let at_id = at_mention_btn_eid(base);
        let send_id = send_msg_btn_eid(base);
        let clr_id = clear_reply_eid(base);
        if ui.was_clicked(hit_id)
            || ui.is_pressed(hit_id)
            || ui.was_clicked(ed_id)
            || (ui.was_clicked(box_id) && !ui.was_clicked(at_id) && !ui.was_clicked(send_id) && !ui.was_clicked(clr_id))
        {
            ui.set_focus(ed_id, false);
        }
        if cs.pending_focus_editor {
            cs.pending_focus_editor = false;
            ui.set_focus(ed_id, false);
        }
    }

    let ed_focused = cs.composer_enabled && ui.is_focused(ed_id);
    cs.editor_focused = ed_focused;

    // 4. Tab autocomplete when @mention menu is open (handles focus shift from kgpui Tab dispatch).
    if !consumed && mention_open_before && has_tab && (ed_focused || was_ed_focused) {
        let cur_slot = min(max(0, cs.mention_cursor), matched_before.len - 1);
        let ag_idx = matched_before[cur_slot];
        if ag_idx >= 0 && ag_idx < cs.agents.len {
            let ag_nm = cs.agents[ag_idx].name;
            cs.insert_mention(ag_nm);
            ui.set_focus(ed_id, false);
            cs.pending_focus_editor = false;
            cs.editor_focused = true;
            consumed = true;
        }
    }

    // 5. Real Editor keyboard & text input when focused.
    if !consumed && ed_focused {
        if mention_open_before && has_down {
            cs.mention_cursor = (cs.mention_cursor + 1) % matched_before.len;
            cs.mention_navigated = true;
            consumed = true;
        } else if mention_open_before && has_up {
            cs.mention_cursor = if cs.mention_cursor <= 0 {
                matched_before.len - 1
            } else {
                cs.mention_cursor - 1
            };
            cs.mention_navigated = true;
            consumed = true;
        } else if has_escape {
            if mention_open_before {
                cs.mention_menu_open = false;
                if has_at_before { cs.mention_dismissed_for_at = true; }
                cs.mention_navigated = false;
            } else if cs.has_replying_to {
                cs.cancel_reply();
            } else {
                ui.set_focus(base, false);
                cs.editor_focused = false;
            }
            consumed = true;
        } else if has_return {
            if mention_open_before && cs.mention_navigated {
                let cur_slot = min(max(0, cs.mention_cursor), matched_before.len - 1);
                let ag_idx = matched_before[cur_slot];
                if ag_idx >= 0 && ag_idx < cs.agents.len {
                    let ag_nm = cs.agents[ag_idx].name;
                    cs.insert_mention(ag_nm);
                    ui.set_focus(ed_id, false);
                    cs.pending_focus_editor = false;
                }
            } else {
                cs.submit_composer_lang(zh, rm);
            }
            consumed = true;
        } else {
            let ed_ev = kui::edit_input(cs.editor, ui, false, false);
            if ed_ev == kui::EditEvent.Changed {
                cs.mention_cursor = 0;
                cs.mention_navigated = false;
                cs.mention_dismissed_for_at = false;
            } else if ed_ev == kui::EditEvent.Submitted {
                cs.submit_composer_lang(zh, rm);
                consumed = true;
            } else if ed_ev == kui::EditEvent.Cancelled {
                if mention_open_before {
                    cs.mention_menu_open = false;
                    if has_at_before { cs.mention_dismissed_for_at = true; }
                } else if cs.has_replying_to {
                    cs.cancel_reply();
                } else {
                    ui.set_focus(base, false);
                    cs.editor_focused = false;
                }
                consumed = true;
            }
        }
    } else if !consumed && has_escape {
        if cs.mention_menu_open {
            cs.mention_menu_open = false;
            cs.mention_navigated = false;
            consumed = true;
        } else if cs.has_replying_to {
            cs.cancel_reply();
            consumed = true;
        }
    }

    if consumed {
        return;
    }

    let key_activate = (has_return || has_space) && !ed_focused;

    // 6. Top bar participant filter tabs & Live/Paused toggle.
    if btn_activated(ui, ptab_eid(base, "everyone"), key_activate) {
        cs.set_focus_agent("");
        return;
    }
    if btn_activated(ui, ptab_eid(base, "you"), key_activate) {
        cs.set_focus_agent("you");
        return;
    }
    let clicked_tab = find_clicked_agent_tab(ui, base, cs.agents, key_activate);
    if clicked_tab >= 0 {
        let aid = cs.agents[clicked_tab].id;
        cs.set_focus_agent(aid);
        return;
    }
    if btn_activated(ui, live_toggle_eid(base), key_activate) {
        cs.live = !cs.live;
        return;
    }

    // 7. Feed controls: payload fold toggle, Reply/Answer button, attachment preview chips.
    let pld_msg_i = find_clicked_payload_msg(ui, base, cs.messages, key_activate);
    if pld_msg_i >= 0 {
        let mid = cs.messages[pld_msg_i].id;
        cs.toggle_payload(mid);
        return;
    }

    if cs.composer_enabled {
        let rpl_msg_i = find_clicked_reply_msg(ui, base, cs.messages, key_activate);
        if rpl_msg_i >= 0 {
            let mid = cs.messages[rpl_msg_i].id;
            cs.start_reply(mid);
            ui.set_focus(ed_id, false);
            cs.pending_focus_editor = false;
            cs.editor_focused = true;
            return;
        }
    }

    let att_mi, att_ai = find_clicked_attachment(ui, base, cs.messages, key_activate);
    if att_mi >= 0 && att_ai >= 0 {
        let sender_lbl = buf64(participant_display(ui, cs.agents, cs.messages[att_mi].from));
        let att_copy = cs.messages[att_mi].attachments[att_ai];
        cs.open_preview(sender_lbl, att_copy);
        return;
    }

    // 8. Composer controls: `@` mention button, cancel reply button, Send button.
    if cs.composer_enabled {
        if btn_activated(ui, at_mention_btn_eid(base), key_activate) {
            cs.mention_menu_open = !cs.mention_menu_open;
            cs.mention_dismissed_for_at = false;
            cs.mention_cursor = 0;
            cs.mention_navigated = false;
            return;
        }
        if cs.has_replying_to && btn_activated(ui, clear_reply_eid(base), key_activate) {
            cs.cancel_reply();
            return;
        }
        if btn_activated(ui, send_msg_btn_eid(base), key_activate) {
            if trim_ws(kui::text_value(cs.editor)).len > 0 {
                cs.submit_composer_lang(zh, rm);
            }
            return;
        }
    }
}

// --- Shared Micro-Control Builders ---

fn stream_tactile_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    aria: const u8[:],
    radius: f32,
    rest_bg: kgpui::Hsla,
    hover_bg: kgpui::Hsla,
    rest_border: kgpui::Hsla,
    hover_border: kgpui::Hsla,
    is_sel: bool,
    fill_width: bool,
    content: kui_ui::El,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let hov = kui::pro_snappy(ui, eid_key(eid, "hov"), ui.is_hovered(eid));
    let down = kui::pro_snappy(ui, eid_key(eid, "prs"), ui.control_pressed(eid));
    let face_bg = kui::pro_mix_color(rest_bg, hover_bg, hov);
    let face_bdr = kui::pro_mix_color(rest_border, hover_border, hov);
    let ix: f32 = if rm { 0.0 } else { min(1.8, 1.1 * down) };
    let iy: f32 = if rm { 0.0 } else { min(1.3, 0.7 * down) };
    let face_rad = max(2.0, radius - iy * 0.5);

    var wrap = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(aria)
        .selected(is_sel)
        .tab_index(0)
        .relative()
        .rounded(radius)
        .cursor_pointer()
        .focus_ring(p.focus);
    if fill_width {
        wrap = wrap.w_full();
    } else {
        wrap = wrap.flex_none();
    }
    var face = kui_ui::div(ui)
        .absolute()
        .top(iy)
        .bottom(iy)
        .left(ix)
        .right(ix)
        .rounded(face_rad)
        .bg(face_bg);
    if face_bdr.a > 0.001 {
        face = face.border_1().border_color(face_bdr);
    }
    wrap.child(face).child(content.relative())
}

fn stream_icon_btn(
    ui: kui_ui::Ui&,
    eid: u64,
    icon: kui::ProIcon,
    label: const u8[:],
    size_px: f32,
    p: kui::ProPalette,
) -> kui_ui::El {
    kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Button)
        .aria_label(label)
        .tab_index(0)
        .size(size_px)
        .flex_none()
        .rounded(7.0)
        .bg(kgpui::transparent_black())
        .hover_bg(p.hover)
        .flex_row()
        .items_center()
        .justify_center()
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(kui::pro_icon(ui, icon, max(12.0, size_px * 0.52), p.muted))
}

// --- Loading & Empty View Builders (`const T[:]` + `while`) ---

fn build_loading_view(
    ui: kui_ui::Ui&,
    base: u64,
    title_str: const u8[:],
    avail_w: f32,
    elapsed_secs: f32,
    rm: bool,
    card_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    if !rm {
        ui.request_animation_frame();
    }
    let phase = if rm { 0.3 } else { frac_f32(elapsed_secs / 1.4) };
    let bar_top_w = min(260.0, max(120.0, avail_w - 72.0));
    let bar_mid_w = min(160.0, max(96.0, avail_w - 48.0));
    let bar_wide_w = min(360.0, max(120.0, avail_w - 48.0));

    var cards = kui_ui::div(ui).w_full().flex_col().gap(10.0);
    var idx: i64 = 0;
    while idx < 3 {
        cards = cards.child(
            kui_ui::div(ui)
                .w_full()
                .p(12.0)
                .rounded(12.0)
                .bg(card_bg)
                .border_1()
                .border_color(p.line)
                .flex_col()
                .gap(6.0)
                .child(kui::pro_skeleton_bar_shimmer(
                    ui,
                    bar_mid_w,
                    13.0,
                    4.0,
                    phase + idx * 0.08,
                ))
                .child(kui::pro_skeleton_bar_shimmer(
                    ui,
                    bar_wide_w,
                    14.0,
                    4.0,
                    phase + idx * 0.12,
                )),
        );
        idx += 1;
    }

    kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(title_str)
        .w_full()
        .min_w_0()
        .flex_col()
        .gap(12.0)
        .child(
            kui_ui::div(ui)
                .id_u64(loading_eid(base))
                .w_full()
                .flex_row()
                .items_center()
                .justify_between()
                .gap(8.0)
                .child(kui::pro_skeleton_bar_shimmer(ui, bar_top_w, 26.0, 7.0, phase))
                .child(kui::pro_skeleton_bar_shimmer(ui, 48.0, 16.0, 4.0, phase + 0.15)),
        )
        .child(cards)
}

// --- Top Bar & Dynamic Filter Tabs (`pro_pill_indicator` + `pro_swap_label`) ---

fn build_tab_button(
    ui: kui_ui::Ui&,
    teid: u64,
    lbl: const u8[:],
    is_sel: bool,
    has_av: bool,
    av_el: kui_ui::El,
    p: kui::ProPalette,
) -> kui_ui::El {
    let hov = ui.is_hovered(teid);
    var txt = kui_ui::text_el(ui, lbl)
        .text_size(12.5)
        .text_color(if is_sel || hov { p.ink } else { p.muted })
        .whitespace_nowrap();
    if is_sel {
        txt = txt.font_medium();
    }
    var btn = kui_ui::div(ui)
        .id_u64(teid)
        .role(kgpui::Role.Tab)
        .aria_label(lbl)
        .selected(is_sel)
        .tab_index(0)
        .relative()
        .flex_none()
        .h(26.0)
        .px_pad(8.0)
        .rounded(7.0)
        .flex_row()
        .items_center()
        .gap(6.0)
        .cursor_pointer()
        .focus_ring(p.focus);
    if has_av {
        btn = btn.child(av_el);
    }
    btn.child(txt)
}

fn append_agent_tabs(
    ui: kui_ui::Ui&,
    tabs_in: kui_ui::El,
    base: u64,
    agents_in: const StreamAgent[:],
    msgs: const StreamMessage[:],
    has_focus: bool,
    focus_id: const u8[:],
    live: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    var tabs = tabs_in;
    var idx: i64 = 0;
    while idx < agents_in.len {
        let ag .= agents_in[idx];
        let is_sel = has_focus && bytes_eq(focus_id, ag.id);
        let ag_busy = live && has_typing_from(msgs, ag.id);
        let seed = agent_avatar_seed(ag);
        let av = kui::agent_avatar(ui, seed, 16.0, tone_color(ag.tone, p), ag_busy);
        tabs = tabs.child(build_tab_button(
            ui,
            ptab_eid(base, ag.id),
            ag.name,
            is_sel,
            true,
            av,
            p,
        ));
        idx += 1;
    }
    tabs
}

fn build_top_bar(
    ui: kui_ui::Ui&,
    base: u64,
    cs: const CollaborationStream&,
    title_str: const u8[:],
    elapsed_secs: f32,
    rm: bool,
    zh: bool,
    card_bg: kgpui::Hsla,
    p: kui::ProPalette,
) -> kui_ui::El {
    let tabs_eid = agent_tabs_eid(base);
    let active_tab_eid: u64 = if !cs.has_focus_agent || cs.focus_agent.len == 0 {
        ptab_eid(base, "everyone")
    } else if bytes_eq(cs.focus_agent, "you") {
        ptab_eid(base, "you")
    } else {
        ptab_eid(base, cs.focus_agent)
    };

    var tablist_aria: u8[..256] = [];
    let t_n = utf8_clip(title_str, 256);
    if t_n > 0 { tablist_aria.append(title_str[0..t_n]); }
    if cs.has_task && cs.task.len > 0 {
        let loc_task = localize_sample_text(cs.task, zh);
        if tablist_aria.len + 2 < 256 {
            tablist_aria.append(": ");
            let rem = 256 - tablist_aria.len;
            let k_n = utf8_clip(loc_task, rem);
            if k_n > 0 { tablist_aria.append(loc_task[0..k_n]); }
        }
    }

    let everyone_sel = !cs.has_focus_agent || cs.focus_agent.len == 0;
    let you_sel = cs.has_focus_agent && bytes_eq(cs.focus_agent, "you");
    let dummy_av = kui_ui::div(ui);
    let you_av = kui::pro_person_avatar(ui, "You", 16.0, true, kui::ProPresence.Hidden);

    var tabs_row = kui_ui::div(ui)
        .id_u64(tabs_eid)
        .role(kgpui::Role.TabList)
        .aria_label(tablist_aria)
        .relative()
        .min_w_0()
        .p(2.0)
        .rounded(9.0)
        .bg(p.subtle)
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(2.0)
        .child(kui::pro_pill_indicator(
            ui,
            tabs_eid,
            active_tab_eid,
            7.0,
            card_bg,
            p.line,
            true,
        ))
        .child(build_tab_button(
            ui,
            ptab_eid(base, "everyone"),
            kui::tr(ui, "Everyone", "全员"),
            everyone_sel,
            false,
            dummy_av,
            p,
        ))
        .child(build_tab_button(
            ui,
            ptab_eid(base, "you"),
            kui::tr(ui, "You", "你"),
            you_sel,
            true,
            you_av,
            p,
        ));

    tabs_row = append_agent_tabs(
        ui,
        tabs_row,
        base,
        cs.agents,
        cs.messages,
        cs.has_focus_agent,
        cs.focus_agent,
        cs.live,
        p,
    );

    let live_dot_alpha: f32 = if !cs.live {
        0.35
    } else if rm {
        1.0
    } else {
        0.40 + 0.60 * (0.5 + 0.5 * (cos(((elapsed_secs / 1.4) * TAU_F) as f64) as f32))
    };
    let live_lbl = if cs.live {
        kui::tr(ui, "Live", "实时")
    } else {
        kui::tr(ui, "Paused", "已暂停")
    };

    let live_btn = kui_ui::div(ui)
        .id_u64(live_toggle_eid(base))
        .role(kgpui::Role.Button)
        .aria_label(live_lbl)
        .tab_index(0)
        .h(26.0)
        .px_pad(8.0)
        .rounded(6.0)
        .cursor_pointer()
        .hover_bg(p.hover)
        .focus_ring(p.focus)
        .flex_none()
        .flex_row()
        .items_center()
        .gap(6.0)
        .child(
            kui_ui::div(ui)
                .size(6.0)
                .flex_none()
                .rounded_full()
                .bg(if cs.live { p.blue.opacity(live_dot_alpha) } else { p.faint }),
        )
        .child(kui::pro_swap_label(
            ui,
            live_state_swap_eid(base),
            live_lbl,
            12.0,
            p.muted,
            false,
        ));

    kui_ui::div(ui)
        .w_full()
        .pb(4.0)
        .flex_row()
        .items_center()
        .justify_between()
        .gap(10.0)
        .child(tabs_row)
        .child(live_btn)
}

// --- Message Sub-Builders (`const T[:]` + `while`) ---

fn build_attachment_chips(
    ui: kui_ui::Ui&,
    base: u64,
    mid: const u8[:],
    atts: const StreamAttachment[:],
    well_bg: kgpui::Hsla,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    var row = kui_ui::div(ui).w_full().pt(2.0).flex_row().flex_wrap().gap(6.0);
    var ai: i64 = 0;
    while ai < atts.len {
        let att .= atts[ai];
        let chip_inner = kui_ui::div(ui)
            .h(24.0)
            .px_pad(8.0)
            .flex_row()
            .items_center()
            .gap(5.0)
            .child(kui_ui::svg_el(ui, attachment_icon_svg(att), 12.0, 12.0, p.muted))
            .child(
                kui_ui::text_el(ui, att.label)
                    .text_size(12.0)
                    .text_color(p.ink)
                    .whitespace_nowrap(),
            );
        row = row.child(stream_tactile_btn(
            ui,
            file_chip_eid(base, mid, ai),
            str("Preview ", att.label),
            7.0,
            well_bg,
            p.chip_hover,
            p.line,
            p.line_strong,
            false,
            false,
            chip_inner,
            rm,
            p,
        ));
        ai += 1;
    }
    row
}

fn build_payload_facts(
    ui: kui_ui::Ui&,
    facts: const StreamPayloadFact[:],
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    var row = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .flex_wrap()
        .gap_x(18.0)
        .gap_y(6.0);
    var fi: i64 = 0;
    while fi < facts.len {
        let fct .= facts[fi];
        row = row.child(
            kui_ui::div(ui)
                .flex_col()
                .child(
                    kui_ui::text_el(ui, localize_sample_text(fct.key, zh))
                        .text_size(10.0)
                        .font_medium()
                        .text_color(p.muted)
                        .whitespace_nowrap(),
                )
                .child(
                    kui_ui::text_el(ui, localize_sample_text(fct.val, zh))
                        .text_size(12.5)
                        .font_medium()
                        .text_color(p.ink)
                        .whitespace_nowrap(),
                ),
        );
        fi += 1;
    }
    row
}

fn build_payload_items(
    ui: kui_ui::Ui&,
    items: const StreamPayloadItem[:],
    card_bg: kgpui::Hsla,
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    var col = kui_ui::div(ui)
        .w_full()
        .pt(7.0)
        .border_t_1()
        .border_color(p.line)
        .flex_col()
        .gap(4.0);
    var ii: i64 = 0;
    while ii < items.len {
        let pit .= items[ii];
        let tile_el = if pit.has_app && pit.app.len > 0 {
            kui::pro_app_tile(ui, pit.app, 20.0)
        } else {
            // Exact Rust fallback tile: 20x20 rounded(5) bordered box with centered 6x6 rounded(2) faint dot.
            kui_ui::div(ui)
                .size(20.0)
                .flex_none()
                .rounded(5.0)
                .bg(card_bg)
                .border_1()
                .border_color(p.line)
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui_ui::div(ui).size(6.0).rounded(2.0).bg(p.faint))
        };
        col = col.child(
            kui_ui::div(ui)
                .w_full()
                .h(26.0)
                .flex_row()
                .items_center()
                .gap(8.0)
                .min_w_0()
                .child(tile_el)
                .child(
                    kui_ui::text_el(ui, pit.label)
                        .text_size(12.5)
                        .font_medium()
                        .text_color(p.ink)
                        .whitespace_nowrap(),
                )
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .truncate()
                        .child(
                            kui_ui::text_el(ui, localize_sample_text(pit.detail, zh))
                                .text_size(12.0)
                                .text_color(p.muted)
                                .truncate(),
                        ),
                ),
        );
        ii += 1;
    }
    col
}

fn build_payload_card(
    ui: kui_ui::Ui&,
    details: const StreamPayload&,
    card_bg: kgpui::Hsla,
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    var card = kui_ui::div(ui)
        .mt(4.0)
        .w_full()
        .max_w(560.0)
        .px_pad(12.0)
        .py_pad(10.0)
        .rounded(11.0)
        .bg(card_bg)
        .border_1()
        .border_color(p.line)
        .shadow(stream_card_shadow(p.dark))
        .flex_col()
        .gap(8.0);
    if details.facts.len > 0 {
        card = card.child(build_payload_facts(ui, details.facts, zh, p));
    }
    if details.items.len > 0 {
        card = card.child(build_payload_items(ui, details.items, card_bg, zh, p));
    }
    card
}

fn build_feed_messages(
    ui: kui_ui::Ui&,
    base: u64,
    cs: const CollaborationStream&,
    card_bg: kgpui::Hsla,
    well_bg: kgpui::Hsla,
    you_bg: kgpui::Hsla,
    now: f64,
    rm: bool,
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    var feed_col = kui_ui::div(ui).w_full().py_pad(8.0).flex_col().gap(8.0);
    var mi: i64 = 0;
    while mi < cs.messages.len {
        let msg .= cs.messages[mi];
        let matches_focus = !cs.has_focus_agent
            || cs.focus_agent.len == 0
            || bytes_eq(msg.from, cs.focus_agent)
            || bytes_eq(msg.to, cs.focus_agent);
        let item_opacity: f32 = if matches_focus { 1.0 } else { 0.30 };
        let from_name = participant_display(ui, cs.agents, msg.from);
        let to_name = participant_display(ui, cs.agents, msg.to);
        let display_text = localize_sample_text(msg.text, zh);

        if msg.kind == StreamMessageKind.Spawn {
            feed_col = feed_col.child(
                kui_ui::div(ui)
                    .id_u64(msg_row_eid(base, msg.id))
                    .w_full()
                    .pl(32.0)
                    .py_pad(2.0)
                    .opacity(item_opacity)
                    .flex_row()
                    .flex_wrap()
                    .items_center()
                    .gap(5.0)
                    .child(
                        kui_ui::text_el(ui, str(from_name, " ", kui::tr(ui, "started", "启动了")))
                            .text_size(12.0)
                            .text_color(p.faint)
                            .whitespace_nowrap(),
                    )
                    .child(
                        kui_ui::text_el(ui, to_name)
                            .text_size(12.0)
                            .font_medium()
                            .text_color(p.muted)
                            .whitespace_nowrap(),
                    )
                    .child(
                        kui_ui::text_el(ui, "—")
                            .text_size(12.0)
                            .text_color(p.faint)
                            .whitespace_nowrap(),
                    )
                    .child(
                        kui_ui::div(ui)
                            .flex_1()
                            .min_w(120.0)
                            .truncate()
                            .child(
                                kui_ui::text_el(ui, display_text)
                                    .text_size(12.0)
                                    .text_color(p.muted)
                                    .truncate(),
                            ),
                    ),
            );
            mi += 1;
            continue;
        }

        let is_you = bytes_eq(msg.from, "you");
        let has_payload = msg.has_details && !payload_is_empty(msg.details);
        let payload_open = msg.payload_open;
        let answered = is_question_answered_in(cs.messages, msg.id);
        let is_unanswered_q = msg.kind == StreamMessageKind.Question
            && bytes_eq(msg.to, "you")
            && !answered;
        let is_answered_q = msg.kind == StreamMessageKind.Question
            && bytes_eq(msg.to, "you")
            && answered;

        let ans_drawn = if is_answered_q {
            if rm || msg.answered_at < 0.0 {
                true
            } else {
                ((now - msg.answered_at) as f32) > 0.012
            }
        } else {
            false
        };

        var ent_dy: f32 = 0.0;
        var ent_alpha: f32 = 1.0;
        if !rm && msg.entered_at >= 0.0 {
            let y, _, _ = msg.entrance.sample(now);
            let age = max(0.0, (now - msg.entered_at) as f32);
            ent_dy = y;
            ent_alpha = 0.25 + 0.75 * kui::pro_ease(kui_ui::clamp01(age / 0.24));
        }

        let to_av = render_participant_avatar(ui, cs.agents, msg.to, 15.0, false, p);

        // Header left: From -> [To avatar] To + semantic badges
        var hdr_left = kui_ui::div(ui)
            .flex_row()
            .flex_wrap()
            .items_center()
            .gap(6.0)
            .min_w_0()
            .child(
                kui_ui::text_el(ui, from_name)
                    .text_size(13.0)
                    .font_medium()
                    .text_color(p.ink)
                    .whitespace_nowrap(),
            )
            .child(
                kui_ui::text_el(ui, "→")
                    .text_size(12.0)
                    .text_color(p.faint)
                    .whitespace_nowrap(),
            )
            .child(
                kui_ui::div(ui)
                    .flex_none()
                    .flex_row()
                    .items_center()
                    .gap(4.5)
                    .child(to_av)
                    .child(
                        kui_ui::text_el(ui, to_name)
                            .text_size(12.5)
                            .font_medium()
                            .text_color(p.text)
                            .whitespace_nowrap(),
                    ),
            );

        if msg.kind == StreamMessageKind.Handoff {
            hdr_left = hdr_left.child(
                kui_ui::div(ui)
                    .flex_none()
                    .h(18.0)
                    .px_pad(6.0)
                    .rounded(5.0)
                    .bg(p.accent_soft)
                    .flex_row()
                    .items_center()
                    .child(
                        kui_ui::text_el(ui, kui::tr(ui, "Handoff", "任务移交"))
                            .text_size(11.0)
                            .font_medium()
                            .text_color(p.blue)
                            .whitespace_nowrap(),
                    ),
            );
        }
        if is_unanswered_q {
            hdr_left = hdr_left.child(
                kui_ui::div(ui)
                    .flex_none()
                    .h(18.0)
                    .px_pad(6.0)
                    .rounded(5.0)
                    .bg(p.amber_soft)
                    .flex_row()
                    .items_center()
                    .child(
                        kui_ui::text_el(ui, kui::tr(ui, "Question for you", "向你提问"))
                            .text_size(11.0)
                            .font_medium()
                            .text_color(p.amber_ink)
                            .whitespace_nowrap(),
                    ),
            );
        }
        if is_answered_q {
            hdr_left = hdr_left.child(
                kui_ui::div(ui)
                    .flex_none()
                    .h(18.0)
                    .px_pad(6.0)
                    .rounded(5.0)
                    .bg(p.green_soft)
                    .flex_row()
                    .items_center()
                    .gap(4.0)
                    .child(kui::pro_check_draw(
                        ui,
                        ans_chk_eid(base, msg.id),
                        ans_drawn,
                        12.0,
                        false,
                        p.green_ink,
                    ))
                    .child(
                        kui_ui::text_el(ui, kui::tr(ui, "Answered", "已回答"))
                            .text_size(11.0)
                            .font_medium()
                            .text_color(p.green_ink)
                            .whitespace_nowrap(),
                    ),
            );
        }

        // Header right: Details toggle, Reply/Answer button, timestamp
        var hdr_right = kui_ui::div(ui)
            .flex_none()
            .flex_row()
            .items_center()
            .gap(4.0);

        if has_payload {
            let pld_inner = kui_ui::div(ui)
                .h(20.0)
                .px_pad(6.0)
                .flex_row()
                .items_center()
                .gap(3.0)
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "Details", "结构化负载"))
                        .text_size(11.0)
                        .font_medium()
                        .text_color(if payload_open { p.ink } else { p.muted })
                        .whitespace_nowrap(),
                )
                .child(kui::pro_icon(
                    ui,
                    if payload_open { kui::ProIcon.ChevronUp } else { kui::ProIcon.ChevronDown },
                    11.0,
                    p.muted,
                ));
            hdr_right = hdr_right.child(
                stream_tactile_btn(
                    ui,
                    pld_btn_eid(base, msg.id),
                    kui::tr(ui, "Toggle structured payload", "切换结构化详情"),
                    5.0,
                    if payload_open { p.select } else { kgpui::transparent_black() },
                    p.chip_hover,
                    kgpui::transparent_black(),
                    kgpui::transparent_black(),
                    payload_open,
                    false,
                    pld_inner,
                    rm,
                    p,
                )
                .expanded(payload_open),
            );
        }

        if cs.composer_enabled && !is_you {
            let rpl_lbl = if is_unanswered_q {
                kui::tr(ui, "Answer", "回答")
            } else {
                kui::tr(ui, "Reply", "回复")
            };
            let rpl_inner = kui_ui::div(ui)
                .h(20.0)
                .px_pad(6.0)
                .flex_row()
                .items_center()
                .child(
                    kui_ui::text_el(ui, rpl_lbl)
                        .text_size(11.0)
                        .font_medium()
                        .text_color(if is_unanswered_q { p.amber_ink } else { p.muted })
                        .whitespace_nowrap(),
                );
            hdr_right = hdr_right.child(stream_tactile_btn(
                ui,
                rpl_btn_eid(base, msg.id),
                str(rpl_lbl, ": ", from_name),
                5.0,
                if is_unanswered_q { p.amber_soft } else { kgpui::transparent_black() },
                p.chip_hover,
                kgpui::transparent_black(),
                kgpui::transparent_black(),
                false,
                false,
                rpl_inner,
                rm,
                p,
            ));
        }

        if msg.has_at && msg.at.len > 0 {
            hdr_right = hdr_right.child(
                kui_ui::div(ui)
                    .pl(4.0)
                    .child(
                        kui_ui::text_el(ui, localize_sample_text(msg.at, zh))
                            .text_size(11.5)
                            .text_color(p.faint)
                            .whitespace_nowrap(),
                    ),
            );
        }

        let head_row = kui_ui::div(ui)
            .w_full()
            .flex_row()
            .flex_wrap()
            .items_center()
            .justify_between()
            .gap(6.0)
            .child(hdr_left)
            .child(hdr_right);

        // Message bubble
        var bubble = kui_ui::div(ui)
            .id_u64(bubble_eid(base, msg.id))
            .w_full()
            .max_w(560.0)
            .px_pad(12.0)
            .py_pad(10.0)
            .rounded(12.0)
            .bg(if is_you { you_bg } else { card_bg })
            .border_1()
            .border_color(if is_unanswered_q { p.amber.opacity(0.45) } else { p.line })
            .flex_col()
            .gap(6.0)
            .child(head_row);
        if !is_you {
            bubble = bubble.shadow(stream_card_shadow(p.dark));
        }

        // Optional reply quote block (`"Replying to ..."`)
        if msg.has_reply_to && msg.reply_to.len > 0 {
            let pidx = find_message_idx(cs.messages, msg.reply_to);
            if pidx >= 0 {
                let parent .= cs.messages[pidx];
                let p_author = participant_display(ui, cs.agents, parent.from);
                bubble = bubble.child(
                    kui_ui::div(ui)
                        .id_u64(quote_eid(base, msg.id))
                        .w_full()
                        .px_pad(9.0)
                        .py_pad(5.5)
                        .rounded(8.0)
                        .bg(if is_you { card_bg } else { well_bg })
                        .flex_col()
                        .gap(1.0)
                        .child(
                            kui_ui::text_el(
                                ui,
                                str(kui::tr(ui, "Replying to", "回复"), " ", p_author),
                            )
                            .text_size(11.5)
                            .font_medium()
                            .text_color(p.text),
                        )
                        .child(
                            kui_ui::text_el(ui, localize_sample_text(parent.text, zh))
                                .w_full()
                                .text_size(12.0)
                                .text_color(p.muted)
                                .truncate(),
                        ),
                );
            }
        }

        // Body text or live shimmer typing indicator
        if msg.typing {
            bubble = bubble.child(kui::pro_shimmer_text(
                ui,
                typing_eid(base, msg.id),
                display_text,
                p.muted,
                p.strong,
                13.0,
                19.5,
            ));
        } else {
            bubble = bubble.child(
                kui_ui::text_el(ui, display_text)
                    .w_full()
                    .text_size(13.0)
                    .line_height(19.5)
                    .text_color(p.ink),
            );
        }

        // Clickable file attachment chips
        if msg.attachments.len > 0 {
            bubble = bubble.child(build_attachment_chips(
                ui,
                base,
                msg.id,
                msg.attachments,
                well_bg,
                rm,
                p,
            ));
        }

        var col_wrap = kui_ui::div(ui)
            .flex_1()
            .min_w_0()
            .flex_col()
            .child(bubble);
        if is_you {
            col_wrap = col_wrap.items_end();
        } else {
            col_wrap = col_wrap.items_start();
        }

        // Collapsible structured payload card (`pro_fold`) right beneath the message bubble
        if has_payload {
            let pld_amt = kui::pro_phase(
                ui,
                payload_phase_eid(base, msg.id),
                payload_open,
                0.24,
                0.24,
            );
            if payload_open || pld_amt > 0.002 {
                let pcard = build_payload_card(ui, msg.details, card_bg, zh, p);
                col_wrap = col_wrap.child(kui::pro_fold(
                    ui,
                    payload_fold_eid(base, msg.id),
                    pld_amt,
                    120.0,
                    pcard,
                ));
            }
        }

        var row_el = kui_ui::div(ui)
            .id_u64(msg_row_eid(base, msg.id))
            .w_full()
            .relative()
            .top(ent_dy)
            .opacity(item_opacity * ent_alpha)
            .flex_row()
            .items_start()
            .gap(10.0);
        if is_you {
            row_el = row_el.justify_end().child(col_wrap);
        } else {
            row_el = row_el
                .child(
                    kui_ui::div(ui)
                        .pt(6.0)
                        .flex_none()
                        .child(render_participant_avatar(
                            ui,
                            cs.agents,
                            msg.from,
                            22.0,
                            msg.typing,
                            p,
                        )),
                )
                .child(col_wrap);
        }

        feed_col = feed_col.child(row_el);
        mi += 1;
    }
    feed_col
}

// --- Centered Scrim File Preview Modal Overlay (1:1 with collaboration_stream.rs L940-1148) ---

fn build_multiline_text(
    ui: kui_ui::Ui&,
    src: const u8[:],
    size_px: f32,
    lh_px: f32,
    col: kgpui::Hsla,
    mono: bool,
) -> kui_ui::El {
    var col_el = kui_ui::div(ui).w_full().flex_col();
    var start: i64 = 0;
    var idx: i64 = 0;
    while idx <= src.len {
        let at_end = idx == src.len;
        let is_nl = !at_end && src[idx] == 10;
        if at_end || is_nl {
            let line = src[start..idx];
            if line.len > 0 {
                var t = kui_ui::text_el(ui, line)
                    .w_full()
                    .text_size(size_px)
                    .line_height(lh_px)
                    .text_color(col);
                if mono {
                    t = t.font_mono();
                }
                col_el = col_el.child(t);
            } else {
                col_el = col_el.child(kui_ui::div(ui).h(lh_px));
            }
            start = idx + 1;
        }
        idx += 1;
    }
    col_el
}

fn build_table_header_row(
    ui: kui_ui::Ui&,
    headers: const (u8[..64])[:],
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    var hdr_row = kui_ui::div(ui)
        .w_full()
        .pb(6.0)
        .border_b_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .gap(10.0);
    var hi: i64 = 0;
    while hi < headers.len {
        hdr_row = hdr_row.child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .truncate()
                .child(
                    kui_ui::text_el(ui, localize_sample_text(headers[hi], zh))
                        .text_size(11.5)
                        .font_medium()
                        .text_color(p.muted)
                        .truncate(),
                ),
        );
        hi += 1;
    }
    hdr_row
}

fn build_table_cells_row(
    ui: kui_ui::Ui&,
    cells: const (u8[..64])[:],
    p: kui::ProPalette,
) -> kui_ui::El {
    var row_el = kui_ui::div(ui)
        .w_full()
        .py_pad(7.0)
        .border_b_1()
        .border_color(p.line_soft)
        .flex_row()
        .items_center()
        .gap(10.0);
    var ci: i64 = 0;
    while ci < cells.len {
        var ctxt = kui_ui::text_el(ui, cells[ci])
            .text_size(12.5)
            .text_color(if ci == 0 { p.ink } else { p.text })
            .truncate();
        if ci == 0 {
            ctxt = ctxt.font_medium();
        }
        row_el = row_el.child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .truncate()
                .child(ctxt),
        );
        ci += 1;
    }
    row_el
}

fn build_table_preview(
    ui: kui_ui::Ui&,
    headers: const (u8[..64])[:],
    rows: const StreamTableRow[:],
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    var tbl = kui_ui::div(ui)
        .w_full()
        .flex_col()
        .child(build_table_header_row(ui, headers, zh, p));
    var ri: i64 = 0;
    while ri < rows.len {
        tbl = tbl.child(build_table_cells_row(ui, rows[ri].cells, p));
        ri += 1;
    }
    tbl
}

fn build_preview_overlay(
    ui: kui_ui::Ui&,
    base: u64,
    sender: const u8[:],
    att: const StreamAttachment&,
    amount: f32,
    interactive: bool,
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let eased = kui::pro_ease(amount);
    let modal_bg = if p.dark { kui_ui::rgb(0x202024) } else { kui_ui::rgb(0xffffff) };
    let scrim_c = if p.dark {
        kgpui::hsla(240.0 / 360.0, 0.06, 0.07, 0.72 * eased)
    } else {
        kgpui::hsla(0.0, 0.0, 0.98, 0.76 * eased)
    };

    let body_el = match att.content {
        Table tbl => build_table_preview(ui, tbl.headers, tbl.rows, zh, p),
        Code cd => kui_ui::div(ui)
            .w_full()
            .p(10.0)
            .rounded(8.0)
            .bg(p.subtle)
            .border_1()
            .border_color(p.line)
            .child(build_multiline_text(ui, cd.snippet, 12.0, 18.5, p.ink, true)),
        Document doc => {
            var doc_col = kui_ui::div(ui).w_full().flex_col().gap(6.0);
            if doc.has_heading && doc.heading.len > 0 {
                doc_col = doc_col.child(
                    kui_ui::text_el(ui, localize_sample_text(doc.heading, zh))
                        .w_full()
                        .text_size(14.0)
                        .font_semibold()
                        .text_color(p.ink),
                );
            }
            doc_col.child(build_multiline_text(
                ui,
                localize_sample_text(doc.body, zh),
                12.5,
                19.5,
                p.text,
                false,
            ))
        },
    };

    var meta_line: u8[..160] = [];
    let sn = utf8_clip(sender, 160);
    if sn > 0 { meta_line.append(sender[0..sn]); }
    if att.has_meta && att.meta.len > 0 {
        if meta_line.len + 4 < 160 {
            meta_line.append(" · ");
            let rem = 160 - meta_line.len;
            let mn = utf8_clip(att.meta, rem);
            if mn > 0 { meta_line.append(att.meta[0..mn]); }
        }
    }

    let close_btn = if interactive {
        stream_icon_btn(
            ui,
            close_preview_eid(base),
            kui::ProIcon.Close,
            kui::tr(ui, "Close file preview", "关闭文件预览"),
            28.0,
            p,
        )
    } else {
        kui_ui::div(ui)
            .size(28.0)
            .flex_none()
            .rounded(7.0)
            .flex_row()
            .items_center()
            .justify_center()
            .child(kui::pro_icon(ui, kui::ProIcon.Close, 14.56, p.muted))
    };

    let modal_hdr = kui_ui::div(ui)
        .w_full()
        .px_pad(14.0)
        .py_pad(11.0)
        .border_b_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .gap(10.0)
        .child(
            kui_ui::div(ui)
                .size(28.0)
                .flex_none()
                .rounded(8.0)
                .bg(p.chip)
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui_ui::svg_el(ui, attachment_icon_svg(att), 14.0, 12.0, p.muted)),
        )
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .flex_col()
                .child(
                    kui_ui::text_el(ui, att.label)
                        .w_full()
                        .text_size(13.0)
                        .font_medium()
                        .text_color(p.ink)
                        .truncate(),
                )
                .child(
                    kui_ui::text_el(ui, meta_line)
                        .w_full()
                        .text_size(12.0)
                        .text_color(p.muted)
                        .truncate(),
                ),
        )
        .child(close_btn);

    var scroll_body = kui_ui::div(ui)
        .w_full()
        .max_h(280.0)
        .overflow_y_scroll()
        .p(14.0)
        .child(body_el);
    if interactive {
        scroll_body = scroll_body.id_u64(preview_scroll_eid(base));
    }

    var modal_win = kui_ui::div(ui)
        .role(kgpui::Role.Group)
        .aria_label(att.label)
        .relative()
        .top(6.0 * (1.0 - eased))
        .opacity(eased)
        .w_full()
        .max_w(520.0)
        .rounded(14.0)
        .bg(modal_bg)
        .border_1()
        .border_color(p.line_strong)
        .shadow_lg()
        .overflow_hidden()
        .flex_col()
        .child(modal_hdr)
        .child(scroll_body);
    if interactive {
        modal_win = modal_win.id_u64(file_preview_win_eid(base));
    }

    var scrim = kui_ui::div(ui)
        .absolute()
        .inset_0()
        .overlay()
        .p(16.0)
        .bg(scrim_c)
        .flex_row()
        .items_center()
        .justify_center()
        .child(modal_win);
    if interactive {
        scrim = scrim.id_u64(file_preview_scrim_eid(base)).cursor_pointer();
    }
    scrim
}

// --- Composer & Floating `@mention` Autocomplete Menu ---

fn build_mention_rows(
    ui: kui_ui::Ui&,
    base: u64,
    agents_in: const StreamAgent[:],
    matched_idxs: const i64[:],
    cursor: i64,
    rm: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    var menu = kui_ui::div(ui)
        .id_u64(mention_menu_eid(base))
        .role(kgpui::Role.ListBox)
        .aria_label(kui::tr(ui, "Mention an agent", "选择点名的智能体"))
        .mb(6.0)
        .p(4.0)
        .w_full()
        .max_w(280.0)
        .rounded(10.0)
        .bg(if p.dark { kui_ui::rgb(0x1c1c1f) } else { kui_ui::rgb(0xffffff) })
        .border_1()
        .border_color(p.line_strong)
        .shadow_lg()
        .overlay()
        .flex_col()
        .gap(2.0);

    let clamped_cur = if matched_idxs.len > 0 {
        min(max(0, cursor), matched_idxs.len - 1)
    } else {
        0
    };

    var idx: i64 = 0;
    while idx < matched_idxs.len {
        let ag_i = matched_idxs[idx];
        if ag_i >= 0 && ag_i < agents_in.len {
            let ag .= agents_in[ag_i];
            let is_cur = idx == clamped_cur;
            let av = render_participant_avatar(ui, agents_in, ag.id, 18.0, false, p);
            var m_inner = kui_ui::div(ui)
                .w_full()
                .h(32.0)
                .px_pad(8.0)
                .flex_row()
                .items_center()
                .gap(8.0)
                .child(av)
                .child(
                    kui_ui::text_el(ui, str("@", ag.name))
                        .text_size(12.5)
                        .font_medium()
                        .text_color(p.ink)
                        .whitespace_nowrap(),
                );
            if ag.has_model && ag.model.len > 0 {
                m_inner = m_inner
                    .child(kui_ui::div(ui).flex_1().min_w(4.0))
                    .child(
                        kui_ui::text_el(ui, ag.model)
                            .text_size(11.0)
                            .text_color(p.muted)
                            .whitespace_nowrap()
                            .truncate(),
                    );
            }
            menu = menu.child(stream_tactile_btn(
                ui,
                mopt_eid(base, ag.id),
                str("@", ag.name),
                7.0,
                if is_cur { p.select } else { kgpui::transparent_black() },
                p.hover,
                kgpui::transparent_black(),
                kgpui::transparent_black(),
                is_cur,
                true,
                m_inner,
                rm,
                p,
            ));
        }
        idx += 1;
    }
    menu
}

fn format_to_summary(
    ui: const kui_ui::Ui&,
    agents_in: const StreamAgent[:],
    recipients: const (u8[..48])[:],
) -> u8[..160] {
    var out: u8[..160] = [];
    if recipients.len == 0 || (recipients.len == 1 && bytes_eq(recipients[0], "all")) {
        let s = kui::tr(ui, "to everyone", "发送给全员");
        let n = utf8_clip(s, 160);
        if n > 0 { out.append(s[0..n]); }
        return out;
    }
    let prefix = kui::tr(ui, "to", "发送给");
    let pn = utf8_clip(prefix, 160);
    if pn > 0 { out.append(prefix[0..pn]); }
    if out.len < 160 { out.push(' '); }
    var idx: i64 = 0;
    while idx < recipients.len {
        if idx > 0 && out.len + 2 < 160 {
            out.append(", ");
        }
        let nm = participant_display(ui, agents_in, recipients[idx]);
        let rem = 160 - out.len;
        let nn = utf8_clip(nm, rem);
        if nn > 0 { out.append(nm[0..nn]); }
        idx += 1;
    }
    out
}

fn build_composer(
    ui: kui_ui::Ui&,
    base: u64,
    cs: CollaborationStream&,
    card_bg: kgpui::Hsla,
    well_bg: kgpui::Hsla,
    rm: bool,
    zh: bool,
    p: kui::ProPalette,
) -> kui_ui::El {
    let draft_text = kui::text_value(cs.editor);
    let has_at, at_q = active_at_query(draft_text);
    let show_mentions = cs.mention_menu_open || (has_at && !cs.mention_dismissed_for_at);
    let filter_q: const u8[:] = if has_at && !cs.mention_dismissed_for_at { at_q } else { "" };
    let matched_idxs = if show_mentions {
        collect_matching_agents(cs.agents, filter_q)
    } else {
        []
    };
    let mention_open = show_mentions && matched_idxs.len > 0;

    // Floating @mention autocomplete popover with pro_phase presence (0.20s / 0.15s)
    let mention_amt = kui::pro_phase(ui, mention_pop_phase_eid(base), mention_open, 0.20, 0.15);
    var comp_wrap = kui_ui::div(ui).w_full().pt(4.0).flex_col();
    if mention_open || mention_amt > 0.002 {
        let list_for_pop = if matched_idxs.len > 0 {
            matched_idxs
        } else {
            collect_matching_agents(cs.agents, "")
        };
        if list_for_pop.len > 0 {
            let eased_m = kui::pro_ease(mention_amt);
            comp_wrap = comp_wrap.child(
                kui_ui::div(ui)
                    .relative()
                    .top(5.0 * (1.0 - eased_m))
                    .opacity(eased_m)
                    .child(build_mention_rows(ui, base, cs.agents, list_for_pop, cs.mention_cursor, rm, p)),
            );
        }
    }

    // Dynamic reply/answer banner with pro_fold
    var has_reply_banner = false;
    var reply_sender: u8[..48] = [];
    if cs.has_replying_to && cs.replying_to.len > 0 {
        let ridx = find_message_idx(cs.messages, cs.replying_to);
        if ridx >= 0 {
            has_reply_banner = true;
            let target .= cs.messages[ridx];
            reply_sender = target.from;
            let who = participant_display(ui, cs.agents, target.from);
            let is_q = target.kind == StreamMessageKind.Question;
            cs.last_reply_is_q = is_q;
            var sbuf: u8[..160] = [];
            let verb = if is_q {
                kui::tr(ui, "Answering", "正在回答")
            } else {
                kui::tr(ui, "Replying to", "正在回复")
            };
            sbuf.append(verb);
            if sbuf.len < 160 { sbuf.push(' '); }
            let wn = utf8_clip(who, 160 - sbuf.len);
            if wn > 0 { sbuf.append(who[0..wn]); }
            if sbuf.len + 2 < 160 { sbuf.append(": "); }
            let loc_t = localize_sample_text(target.text, zh);
            let tn = utf8_clip(loc_t, 160 - sbuf.len);
            if tn > 0 { sbuf.append(loc_t[0..tn]); }
            cs.last_reply_summary = sbuf;
        }
    }

    let rpl_amt = kui::pro_phase(ui, reply_banner_phase_eid(base), has_reply_banner, 0.22, 0.18);

    // Resolve recipients dynamically via `resolve_recipients`
    let recipients = resolve_recipients(draft_text, cs.agents, reply_sender);
    let to_summary = format_to_summary(ui, cs.agents, recipients);
    let can_send = trim_ws(draft_text).len > 0;

    // `@` mention button with hover & press spring inset
    let at_eid = at_mention_btn_eid(base);
    let at_hov = kui::pro_snappy(ui, eid_key(at_eid, "hov"), ui.is_hovered(at_eid));
    let at_down = kui::pro_snappy(ui, eid_key(at_eid, "prs"), ui.control_pressed(at_eid));
    let at_base = if show_mentions { p.select } else { kgpui::transparent_black() };
    let at_bg = kui::pro_mix_color(at_base, p.chip_hover, at_hov);
    let at_inset: f32 = if rm { 0.0 } else { 1.3 * at_down };

    var at_btn = kui_ui::div(ui)
        .id_u64(at_eid)
        .role(kgpui::Role.Button)
        .aria_label(kui::tr(ui, "Mention an agent", "点名智能体"))
        .expanded(show_mentions)
        .tab_index(0)
        .size(28.0)
        .flex_none()
        .relative()
        .rounded_full()
        .flex_row()
        .items_center()
        .justify_center()
        .cursor_pointer()
        .focus_ring(p.focus);
    if at_bg.a > 0.001 {
        at_btn = at_btn.child(
            kui_ui::div(ui)
                .absolute()
                .top(at_inset)
                .bottom(at_inset)
                .left(at_inset)
                .right(at_inset)
                .rounded_full()
                .bg(at_bg),
        );
    }
    at_btn = at_btn.child(
        kui_ui::text_el(ui, "@")
            .relative()
            .text_size(14.0)
            .font_medium()
            .text_color(if show_mentions { p.ink } else { p.muted }),
    );

    // Send button (disabled when empty; active tactile spring when non-empty)
    let send_eid = send_msg_btn_eid(base);
    let send_hov = kui::pro_snappy(ui, eid_key(send_eid, "hov"), can_send && ui.is_hovered(send_eid));
    let send_down = if can_send {
        kui::pro_snappy(ui, eid_key(send_eid, "prs"), ui.control_pressed(send_eid))
    } else {
        0.0
    };
    let send_base = if can_send { p.primary } else { p.chip };
    let send_bg = if can_send {
        kui::pro_mix_color(
            send_base,
            kui::pro_mix_color(p.primary, p.on_primary, 0.14),
            send_hov,
        )
    } else {
        send_base
    };
    let send_fg = if can_send { p.on_primary } else { p.faint };
    let send_inset: f32 = if rm { 0.0 } else { 1.4 * send_down };
    let arrow_sz: f32 = 15.0 * (1.0 - (if rm { 0.0 } else { 0.08 * send_down }));

    var send_btn = kui_ui::div(ui)
        .id_u64(send_eid)
        .role(kgpui::Role.Button)
        .aria_label(kui::tr(ui, "Send message", "发送消息"))
        .disabled(!can_send)
        .tab_index(if can_send { 0 } else { -1 })
        .size(28.0)
        .flex_none()
        .relative()
        .rounded_full()
        .flex_row()
        .items_center()
        .justify_center()
        .focus_ring(p.focus);
    if can_send {
        send_btn = send_btn.cursor_pointer();
    }
    send_btn = send_btn
        .child(
            kui_ui::div(ui)
                .absolute()
                .top(send_inset)
                .bottom(send_inset)
                .left(send_inset)
                .right(send_inset)
                .rounded_full()
                .bg(send_bg),
        )
        .child(
            kui_ui::div(ui)
                .relative()
                .child(kui::pro_icon(ui, kui::ProIcon.ArrowUp, arrow_sz, send_fg)),
        );

    let ph_str = kui::tr(
        ui,
        "Message the agents — type @ to mention or answer a question…",
        "向智能体发送指令 — 输入 @ 点名特定智能体或直接回答提问…",
    );
    let input_slot = kui_ui::div(ui)
        .id_u64(composer_editor_hit_eid(base))
        .w_full()
        .h(26.0)
        .px_pad(2.0)
        .flex_row()
        .items_center()
        .cursor_text()
        .child(kui::input_line(
            ui,
            cs.editor,
            ph_str,
            13.0,
            26.0,
            p.ink,
            p.faint,
            p.accent_soft,
        ));

    var comp_card = kui_ui::div(ui)
        .id_u64(composer_box_eid(base))
        .w_full()
        .px_pad(12.0)
        .pt(10.0)
        .pb(9.0)
        .rounded(16.0)
        .bg(card_bg)
        .border_1()
        .border_color(if ui.is_focus_visible(cs.editor.id) { p.focus } else { p.line_strong })
        .shadow(stream_card_shadow(p.dark))
        .flex_col()
        .gap(8.0);

    if (has_reply_banner || rpl_amt > 0.002) && cs.last_reply_summary.len > 0 {
        let banner = kui_ui::div(ui)
            .w_full()
            .px_pad(9.0)
            .py_pad(5.0)
            .rounded(8.0)
            .bg(if cs.last_reply_is_q { p.amber_soft } else { well_bg })
            .flex_row()
            .items_center()
            .gap(8.0)
            .child(
                kui_ui::div(ui)
                    .flex_1()
                    .min_w_0()
                    .truncate()
                    .child(
                        kui_ui::text_el(ui, cs.last_reply_summary)
                            .text_size(12.0)
                            .text_color(if cs.last_reply_is_q { p.amber_ink } else { p.text })
                            .truncate(),
                    ),
            )
            .child(stream_icon_btn(
                ui,
                clear_reply_eid(base),
                kui::ProIcon.Close,
                kui::tr(ui, "Cancel reply", "取消回复"),
                20.0,
                p,
            ));
        comp_card = comp_card.child(kui::pro_fold(
            ui,
            reply_banner_fold_eid(base),
            rpl_amt,
            32.0,
            banner,
        ));
    }

    comp_card = comp_card
        .child(input_slot)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .gap(8.0)
                .child(at_btn)
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .truncate()
                        .child(kui::pro_swap_label(
                            ui,
                            to_summary_swap_eid(base),
                            to_summary,
                            12.0,
                            p.muted,
                            false,
                        )),
                )
                .child(send_btn),
        );

    comp_wrap.child(comp_card)
}

// --- Main Render Entry Points ---

fn render(cs: CollaborationStream&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let now = kui_ui::now_secs();
    if cs.boot_at < 0.0 || now < cs.boot_at {
        cs.boot_at = now;
    }
    let elapsed_secs = max(0.0, (now - cs.boot_at) as f32);
    let base = root_eid(cs.id_buf);

    let card_bg = if p.dark { kui_ui::rgb(0x1c1c1f) } else { kui_ui::rgb(0xffffff) };
    let well_bg = if p.dark {
        kgpui::hsla(0.0, 0.0, 1.0, 0.055)
    } else {
        kgpui::hsla(0.0, 0.0, 0.0, 0.035)
    };
    let you_bg = if p.dark {
        kgpui::hsla(0.0, 0.0, 1.0, 0.05)
    } else {
        kgpui::hsla(0.0, 0.0, 0.0, 0.024)
    };

    let title_str: const u8[:] = if cs.has_title && cs.title.len > 0 {
        cs.title
    } else {
        kui::tr(ui, "Collaboration stream", "多智能体协作流")
    };

    // 1. Loading skeleton state
    if cs.loading {
        let avail_w = if ui.viewport_w > 20.0 { ui.viewport_w } else { 640.0 };
        return build_loading_view(ui, base, title_str, avail_w, elapsed_secs, rm, card_bg, p);
    }

    // 2. Pre-render interaction handling (modal dismiss, Editor input, @mentions, tabs, payloads, replies)
    update_interactions(cs, ui, base, zh, rm);

    // 3. Schedule animation frames when live / typing / animating (unless reduced motion)
    let any_typing = any_message_typing(cs.messages);
    if !rm && (cs.live || any_typing || cs.has_toast || any_msg_animating(cs.messages, now)) {
        ui.request_animation_frame();
    }

    // 4. Top bar (participant filter tabs + Live/Paused toggle)
    let top_bar = build_top_bar(ui, base, cs, title_str, elapsed_secs, rm, zh, card_bg, p);

    // 5. Empty state (keeps top bar, renders ProIcon.Thread empty state)
    if cs.empty || cs.messages.len == 0 {
        return kui_ui::div(ui)
            .id_u64(base)
            .role(kgpui::Role.Group)
            .aria_label(title_str)
            .relative()
            .w_full()
            .min_w_0()
            .flex_col()
            .gap(10.0)
            .child(top_bar)
            .child(
                kui_ui::div(ui)
                    .id_u64(empty_eid(base))
                    .w_full()
                    .child(kui::pro_empty_state(
                        ui,
                        kui::ProIcon.Thread,
                        kui::tr(ui, "No inter-agent messages yet", "暂无智能体协作消息"),
                        kui::tr(
                            ui,
                            "Handoffs, shared files, and human-in-the-loop questions appear here as agents collaborate.",
                            "多智能体协同过程中的交接消息、共享文件与人工提问将实时呈现在此。",
                        ),
                    )),
            );
    }

    // 6. Scrollable feed (`max_h(cs.max_height)` default 484px) + centered scrim file preview overlay
    let feed_col = build_feed_messages(ui, base, cs, card_bg, well_bg, you_bg, now, rm, zh, p);
    var scroll_panel = kui_ui::div(ui)
        .relative()
        .w_full()
        .child(
            kui_ui::div(ui)
                .id_u64(stream_scroll_eid(base))
                .w_full()
                .max_h(cs.max_height)
                .overflow_y_scroll()
                .pr(4.0)
                .child(feed_col),
        );

    let prev_amt = kui::pro_phase(ui, file_prev_pres_eid(base), cs.has_preview, 0.20, 0.15);
    if (cs.has_preview || prev_amt > 0.002) && cs.preview_att.label.len > 0 {
        scroll_panel = scroll_panel.child(build_preview_overlay(
            ui,
            base,
            cs.preview_sender,
            cs.preview_att,
            prev_amt,
            cs.has_preview,
            zh,
            p,
        ));
    }

    // 7. Auto-dismissing floating timed toast (`pro_timed_toast`) pinned to bottom-right of feed so it never blocks the Send button
    if cs.has_toast && cs.toast_msg.len > 0 && cs.toast_timer.started >= 0.0 {
        let t_eid = toast_eid(base);
        let toast_el = kui::pro_timed_toast(ui, t_eid, cs.toast_timer, cs.toast_msg).overlay();
        let eff_age = ((if ui.is_hovered(t_eid) && cs.toast_timer.hover_start >= 0.0 {
            cs.toast_timer.hover_start
        } else {
            now
        }) - cs.toast_timer.started - cs.toast_timer.paused) as f32;
        if eff_age >= 2.60 && !kui::pro_toast_inspecting(ui, t_eid, cs.toast_timer) {
            cs.has_toast = false;
        }
        scroll_panel = scroll_panel.child(toast_el);
    }

    var root = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(title_str)
        .relative()
        .w_full()
        .min_w_0()
        .flex_col()
        .gap(4.0)
        .child(top_bar)
        .child(scroll_panel);

    // 8. Real interactive Editor composer with `@agent` mentions
    if cs.composer_enabled {
        root = root.child(build_composer(ui, base, cs, card_bg, well_bg, rm, zh, p));
    }

    root
}

// Legacy argument-order compatibility overload (`render(ui, cs)`).
fn render(ui: kui_ui::Ui&, cs: CollaborationStream&) -> kui_ui::El {
    render(cs, ui)
}

// --- Session-Isolated Preview Demo (`previews[16]` + `begin_demo`) ---

var previews: CollaborationStream[>..] = [];

fn preview_slot_id(slot: i64) -> u8[..48] {
    if slot == 0 { return buf48("collaboration-stream"); }
    buf48(str("collaboration-stream-", slot))
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let _slot_idx = slot;
    while previews.len <= _slot_idx { previews.push(CollaborationStream {}); }
    let cs .= previews[_slot_idx];
    if kui_ui::begin_demo(ui, PREVIEW_DEMO_KEYS[slot]) {
        let sid = preview_slot_id(slot);
        cs = new(sid);
    }
    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .child(
            kui_ui::div(ui)
                .w_full()
                .max_w(640.0)
                .child(cs.render(ui)),
        )
}
