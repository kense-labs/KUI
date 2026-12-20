// PiiRedaction — Review masked messages and restore model replies using local values.
// Source-to-source pure-K port of upstream KUI `registry/src/components/pii_redaction.rs`
// and `apps/story/src/extra_story/inputs.rs` ("pii-redaction").

namespace kui_pii_redaction;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.text;
import engine.state;
import engine.element;
import foundation.theme;
import foundation.init;
import primitives.control;
import primitives.family;
import primitives.glyph;
import primitives.brand_mark;
import primitives.clipboard;
import primitives.form_chrome;
import primitives.field;
import primitives.editor;
import components.textarea;

enum PiiReplyPhase {
    Idle,
    Sending,
    Streaming,
    Complete,
    Failed,
    Stopped,
}

enum PiiReplyEvent {
    None,
    Requested,
    Cancelled,
}

enum PiiKind {
    Name,
    Email,
    Phone,
    Card,
    Other,
}

struct PiiSpan {
    start: i64 = 0,
    end: i64 = 0,
    kind: PiiKind = PiiKind.Other,
}

enum PiiStatus {
    Idle,
    Scanning,
    Ready,
    Stopped,
    Failed,
}

enum PiiEvent {
    None,
    ScanRequested,
    Cancelled,
}

struct RedactionEntry {
    span: PiiSpan = PiiSpan {},
    token: u8[..32] = [],
}

struct TokenValue {
    token: u8[..32] = [],
    original: u8[..256] = [],
}

struct SpanList {
    items: PiiSpan[..32] = [],
}

struct Reply {
    phase: PiiReplyPhase = PiiReplyPhase.Idle,
    active_id: u64 = 0,
    values: TokenValue[..32] = [],
    text: u8[..1024] = [],
    error: u8[..256] = [],
}

fn cpy32(dst: u8[..32]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 32); if n > 0 { dst.append(src[0..n]); } }
fn cpy64(dst: u8[..64]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 64); if n > 0 { dst.append(src[0..n]); } }
fn cpy256(dst: u8[..256]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 256); if n > 0 { dst.append(src[0..n]); } }
fn cpy1024(dst: u8[..1024]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 1024); if n > 0 { dst.append(src[0..n]); } }

fn app1024(dst: u8[..1024]&, src: const u8[:]) {
    let rem = 1024 - dst.len;
    let n = min(src.len, rem);
    if n > 0 { dst.append(src[0..n]); }
}

fn span_new(start: i64, end: i64, kind: PiiKind) -> PiiSpan {
    PiiSpan { start: start, end: end, kind: kind }
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn is_rm(ui: const kui_ui::Ui&) -> bool {
    kui::disabled_motion() || ui.reduced_motion
}

fn loc(zh: bool, en: const u8[:], cn: const u8[:]) -> const u8[:] {
    if zh { cn } else { en }
}

fn is_ws(b: u8) -> bool {
    b == 32 || b == 9 || b == 10 || b == 13
}

fn is_trimmed_empty(s: const u8[:]) -> bool {
    var i: i64 = 0;
    while i < s.len {
        if !is_ws(s[i]) { return false; }
        i += 1;
    }
    true
}

fn set_text_if_changed(f: kui::Field&, text: const u8[:]) {
    if f.value() != text {
        f.set_value(text);
    }
}

fn eid_ci(p: u64, name: const u8[:], i: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_child(p, name), i)
}

fn kind_index(k: PiiKind) -> i64 {
    match k {
        Name => 0,
        Email => 1,
        Phone => 2,
        Card => 3,
        Other => 4,
    }
}

fn kind_by_index(idx: i64) -> PiiKind {
    match idx {
        0 => PiiKind.Name,
        1 => PiiKind.Email,
        2 => PiiKind.Phone,
        3 => PiiKind.Card,
        _ => PiiKind.Other,
    }
}

fn kind_token(k: PiiKind) -> const u8[:] {
    match k {
        Name => "NAME",
        Email => "EMAIL",
        Phone => "PHONE",
        Card => "CARD",
        Other => "OTHER",
    }
}

fn kind_tint(k: PiiKind) -> kgpui::Hsla {
    match k {
        Name => kui_ui::rgb(0x2b77b3),
        Email => kui_ui::rgb(0x8d54b4),
        Phone => kui_ui::rgb(0xb58329),
        Card => kui_ui::rgb(0x16836e),
        Other => kui_ui::rgb(0x6b7280),
    }
}

fn kind_label(zh: bool, k: PiiKind) -> const u8[:] {
    match k {
        Name => loc(zh, "Name", "姓名"),
        Email => loc(zh, "Email", "邮箱"),
        Phone => loc(zh, "Phone", "电话"),
        Card => loc(zh, "Card", "卡号"),
        Other => loc(zh, "Other", "其他"),
    }
}

fn kind_mark(ui: kui_ui::Ui&, k: PiiKind) -> kui_ui::El {
    let tint = kind_tint(k);
    match k {
        Name => kui::glyph_icon(ui, kui::Glyph.User, 14.0, tint).flex_none(),
        Email => kui_ui::svg_el(
            ui,
            "<circle cx=\"12\" cy=\"12\" r=\"4\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"2\"/><path d=\"M16 8v5a3 3 0 0 0 6 0v-1a10 10 0 1 0-4 8\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"2\" stroke-linecap=\"round\" stroke-linejoin=\"round\"/>",
            14.0,
            24.0,
            tint,
        ).flex_none(),
        Phone => kui_ui::svg_el(
            ui,
            "<path d=\"M13.832 16.568a1 1 0 0 0 1.213-.303l.355-.465A2 2 0 0 1 17 15h3a2 2 0 0 1 2 2v3a2 2 0 0 1-2 2A18 18 0 0 1 2 4a2 2 0 0 1 2-2h3a2 2 0 0 1 2 2v3a2 2 0 0 1-.8 1.6l-.468.351a1 1 0 0 0-.292 1.233 14 14 0 0 0 6.392 6.384\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"2\" stroke-linecap=\"round\" stroke-linejoin=\"round\"/>",
            14.0,
            24.0,
            tint,
        ).flex_none(),
        Card => kui::glyph_icon(ui, kui::Glyph.Card, 14.0, tint).flex_none(),
        Other => kui::glyph_icon(ui, kui::Glyph.Lock, 14.0, tint).flex_none(),
    }
}

fn is_utf8_boundary(s: const u8[:], idx: i64) -> bool {
    if idx < 0 || idx > s.len { return false; }
    if idx == 0 || idx == s.len { return true; }
    (s[idx] & 0xC0) != 0x80
}

fn contains_substr(haystack: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    if needle.len > haystack.len { return false; }
    let lim = haystack.len - needle.len;
    var i: i64 = 0;
    while i <= lim {
        if haystack[i..i + needle.len] == needle { return true; }
        i += 1;
    }
    false
}

fn find_substr(haystack: const u8[:], needle: const u8[:], from: i64 = 0) -> i64 {
    if needle.len == 0 || from < 0 || from + needle.len > haystack.len { return -1; }
    let lim = haystack.len - needle.len;
    var i: i64 = from;
    while i <= lim {
        if haystack[i..i + needle.len] == needle { return i; }
        i += 1;
    }
    -1
}

// ---- Reply state machine & single-pass non-recursive restorer ----

fn reply_active_request(r: const Reply&) -> u64 { r.active_id }
fn reply_phase_of(r: const Reply&) -> PiiReplyPhase { r.phase }
fn reply_text_of(r: const Reply&) -> const u8[:] { r.text }
fn reply_error_of(r: const Reply&) -> const u8[:] { r.error }

fn reply_begin(r: Reply&, id: u64, values: const TokenValue[:]) -> bool {
    if r.active_id != 0 || id == 0 { return false; }
    r.active_id = id;
    let n = min(values.len, 32);
    r.values.resize(n, TokenValue {});
    var i: i64 = 0;
    while i < n {
        r.values[i] = values[i];
        i += 1;
    }
    r.text.resize(0);
    r.error.resize(0);
    r.phase = PiiReplyPhase.Sending;
    true
}

fn reply_begin_masked(r: Reply&, id: u64, source: const u8[:], redactions: const RedactionEntry[:]) -> bool, u8[..1024] {
    var masked: u8[..1024] = [];
    if r.active_id != 0 || id == 0 { return false, masked; }
    var values: TokenValue[..32] = [];
    var prev: i64 = 0;
    var i: i64 = 0;
    while i < redactions.len {
        let sp = redactions[i].span;
        let tok = redactions[i].token;
        if sp.start < prev || sp.start >= sp.end || sp.end > source.len {
            return false, masked;
        }
        if !is_utf8_boundary(source, sp.start) || !is_utf8_boundary(source, sp.end) {
            return false, masked;
        }
        let orig = source[sp.start..sp.end];
        app1024(masked, source[prev..sp.start]);
        app1024(masked, tok);
        var found = false;
        var vi: i64 = 0;
        while vi < values.len {
            if values[vi].token == tok {
                if values[vi].original != orig {
                    return false, masked;
                }
                found = true;
                break;
            }
            vi += 1;
        }
        if !found && values.len < 32 {
            var tv = TokenValue {};
            cpy32(tv.token, tok);
            cpy256(tv.original, orig);
            values.push(tv);
        }
        prev = sp.end;
        i += 1;
    }
    app1024(masked, source[prev..source.len]);
    if !reply_begin(r, id, values[..]) {
        return false, masked;
    }
    return true, masked;
}

fn reply_append(r: Reply&, id: u64, chunk: const u8[:]) -> bool {
    if r.active_id == 0 || r.active_id != id { return false; }
    if chunk.len > 0 {
        app1024(r.text, chunk);
        r.phase = PiiReplyPhase.Streaming;
    }
    true
}

fn restore_reply(reply_str: const u8[:], values: const TokenValue[:]) -> u8[..1024] {
    var restored: u8[..1024] = [];
    var written: i64 = 0;
    var start: i64 = 0;
    while start < reply_str.len {
        if reply_str[start] != '[' || start < written {
            start += 1;
            continue;
        }
        // MAX_TOKEN_BYTES = 32
        let lim = min(reply_str.len, start + 32);
        var close: i64 = -1;
        var k: i64 = start;
        while k < lim {
            if reply_str[k] == ']' {
                close = k;
                break;
            }
            k += 1;
        }
        if close < 0 {
            start += 1;
            continue;
        }
        let end = close + 1;
        let cand = reply_str[start..end];
        var vi: i64 = 0;
        var matched: i64 = -1;
        while vi < values.len {
            if values[vi].token == cand {
                matched = vi;
                break;
            }
            vi += 1;
        }
        if matched >= 0 {
            app1024(restored, reply_str[written..start]);
            app1024(restored, values[matched].original);
            written = end;
            start = end;
        } else {
            start += 1;
        }
    }
    app1024(restored, reply_str[written..reply_str.len]);
    restored
}

fn reply_finish(r: Reply&, id: u64) -> bool {
    if r.active_id == 0 || r.active_id != id { return false; }
    var vals: TokenValue[..32] = [];
    vals.resize(r.values.len, TokenValue {});
    var i: i64 = 0;
    while i < r.values.len {
        vals[i] = r.values[i];
        i += 1;
    }
    r.active_id = 0;
    r.values.resize(0);
    let restored = restore_reply(r.text, vals[..]);
    cpy1024(r.text, restored);
    r.phase = PiiReplyPhase.Complete;
    true
}

fn reply_fail(r: Reply&, id: u64, err: const u8[:]) -> bool {
    if r.active_id == 0 || r.active_id != id { return false; }
    r.active_id = 0;
    r.values.resize(0);
    r.text.resize(0);
    cpy256(r.error, err);
    r.phase = PiiReplyPhase.Failed;
    true
}

fn reply_clear(r: Reply&) -> u64 {
    let id = r.active_id;
    r.active_id = 0;
    r.values.resize(0);
    r.text.resize(0);
    r.error.resize(0);
    r.phase = if id != 0 { PiiReplyPhase.Stopped } else { PiiReplyPhase.Idle };
    id
}

// ---- Span validation & collision-free token assignment ----

fn sort_spans(spans: PiiSpan[..32]&) {
    var i: i64 = 1;
    while i < spans.len {
        let key = spans[i];
        var j = i - 1;
        while j >= 0 && (spans[j].start > key.start || (spans[j].start == key.start && spans[j].end > key.end)) {
            spans[j + 1] = spans[j];
            j -= 1;
        }
        spans[j + 1] = key;
        i += 1;
    }
}

fn has_boundary(boundaries: const i64[:], pos: i64) -> bool {
    var lo: i64 = 0;
    var hi: i64 = boundaries.len;
    while lo < hi {
        let mid = lo + (hi - lo) / 2;
        if boundaries[mid] == pos { return true; }
        if boundaries[mid] < pos { lo = mid + 1; } else { hi = mid; }
    }
    false
}

fn valid_spans(text: const u8[:], spans: PiiSpan[..32]&) -> bool {
    sort_spans(spans);
    var boundaries: i64[>..] = [];
    boundaries.push(0);
    var pos: i64 = 0;
    while pos < text.len {
        let next = kgpui::next_grapheme(text, pos);
        if next <= pos { break; }
        boundaries.push(next);
        pos = next;
    }
    if boundaries[boundaries.len - 1] != text.len {
        boundaries.push(text.len);
    }

    var end_prev: i64 = 0;
    var i: i64 = 0;
    while i < spans.len {
        let sp = spans[i];
        if sp.start < end_prev || sp.start >= sp.end || sp.end > text.len
            || !has_boundary(boundaries[..], sp.start)
            || !has_boundary(boundaries[..], sp.end)
        {
            return false;
        }
        end_prev = sp.end;
        i += 1;
    }
    true
}

fn format_token(k: PiiKind, num: i64) -> u8[..32] {
    var out: u8[..32] = [];
    out.push('[');
    out.append(kind_token(k));
    out.push('_');
    var nb: u8[..16] = [];
    format(nb, num);
    out.append(nb);
    out.push(']');
    out
}

fn redaction_tokens(text: const u8[:], spans: const PiiSpan[:]) -> bool, RedactionEntry[..32] {
    var out: RedactionEntry[..32] = [];
    var sorted: PiiSpan[..32] = [];
    let n = min(spans.len, 32);
    sorted.resize(n, PiiSpan {});
    var i: i64 = 0;
    while i < n {
        sorted[i] = spans[i];
        i += 1;
    }
    if !valid_spans(text, sorted) {
        return false, out;
    }
    var counts: i64[5] = [0, 0, 0, 0, 0];
    var assigned_kind: PiiKind[..32] = [];
    var assigned_orig: TokenValue[..32] = [];

    var si: i64 = 0;
    while si < sorted.len {
        let sp = sorted[si];
        let orig = text[sp.start..sp.end];
        var found: i64 = -1;
        var ai: i64 = 0;
        while ai < assigned_orig.len {
            if assigned_kind[ai] == sp.kind && assigned_orig[ai].original == orig {
                found = ai;
                break;
            }
            ai += 1;
        }
        var tok: u8[..32] = [];
        if found >= 0 {
            cpy32(tok, assigned_orig[found].token);
        } else {
            let ki = kind_index(sp.kind);
            while true {
                counts[ki] += 1;
                tok = format_token(sp.kind, counts[ki]);
                if !contains_substr(text, tok) {
                    break;
                }
            }
            if assigned_orig.len < 32 {
                var tv = TokenValue {};
                cpy32(tv.token, tok);
                cpy256(tv.original, orig);
                assigned_kind.push(sp.kind);
                assigned_orig.push(tv);
            }
        }
        var entry = RedactionEntry { span: sp, token: [] };
        cpy32(entry.token, tok);
        out.push(entry);
        si += 1;
    }
    return true, out;
}

fn mask_text(text: const u8[:], spans: const PiiSpan[:]) -> bool, u8[..1024] {
    var output: u8[..1024] = [];
    let ok, entries = redaction_tokens(text, spans);
    if !ok { return false, output; }
    var prev: i64 = 0;
    var i: i64 = 0;
    while i < entries.len {
        let sp = entries[i].span;
        app1024(output, text[prev..sp.start]);
        app1024(output, entries[i].token);
        prev = sp.end;
        i += 1;
    }
    app1024(output, text[prev..text.len]);
    return true, output;
}

// ---- PiiRedaction component ----

struct PiiRedaction {
    id_str: const u8[:] = "pii-redaction",
    source: kui_textarea::Textarea = kui_textarea::Textarea {},
    composing: bool = false,
    spans: PiiSpan[..32] = [],
    snapshot: u8[..1024] = [],
    model: u8[..64] = [],
    status: PiiStatus = PiiStatus.Idle,
    active: u64 = 0,
    sequence: u64 = 0,
    reviewed: bool = false,
    selected_kind: PiiKind = PiiKind.Other,
    history: SpanList[..16] = [],
    error: u8[..256] = [],
    copied_state: i32 = 0, // 0 none, 1 ok, -1 fail
    copied_at: f64 = -1.0,
    reply_enabled: bool = false,
    reply: Reply = Reply {},
    reply_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    reply_before_restore: u8[..1024] = [],
    show_original: bool = false,
    original_thumb: kui_ui::Slide = kui_ui::Slide {},
    last_event: PiiEvent = PiiEvent.None,
    last_scan_id: u64 = 0,
    last_scan_text: u8[..1024] = [],
    last_cancelled: u64 = 0,
    last_reply_event: PiiReplyEvent = PiiReplyEvent.None,
    last_reply_id: u64 = 0,
    last_reply_prompt: u8[..1024] = [],
    last_reply_cancelled: u64 = 0,
}

fn new(zh: bool = false) -> PiiRedaction {
    PiiRedaction {
        id_str: "pii-redaction",
        source: kui_textarea::new("pii-source", loc(zh, "Message", "原始文本")),
        composing: false,
        spans: [],
        snapshot: [],
        model: [],
        status: PiiStatus.Idle,
        active: 0,
        sequence: 0,
        reviewed: false,
        selected_kind: PiiKind.Other,
        history: [],
        error: [],
        copied_state: 0,
        copied_at: -1.0,
        reply_enabled: false,
        reply: Reply {},
        reply_clock: kui_ui::PhaseClock {},
        reply_before_restore: [],
        show_original: false,
        original_thumb: kui_ui::slide_new(0.0),
        last_event: PiiEvent.None,
        last_scan_id: 0,
        last_scan_text: [],
        last_cancelled: 0,
        last_reply_event: PiiReplyEvent.None,
        last_reply_id: 0,
        last_reply_prompt: [],
        last_reply_cancelled: 0,
    }
}

fn with_id(s: PiiRedaction, id_str: const u8[:]) -> PiiRedaction {
    var out = s;
    out.id_str = id_str;
    out
}

fn with_model(s: PiiRedaction, model: const u8[:]) -> PiiRedaction {
    var out = s;
    cpy64(out.model, model);
    out
}

fn with_reply(s: PiiRedaction) -> PiiRedaction {
    var out = s;
    out.reply_enabled = true;
    out
}

fn status(s: const PiiRedaction&) -> PiiStatus { s.status }
fn active_request(s: const PiiRedaction&) -> u64 { s.active }
fn reply_phase(s: const PiiRedaction&) -> PiiReplyPhase { s.reply.phase }
fn reply_text(s: const PiiRedaction&) -> const u8[:] { s.reply.text }
fn reply_error(s: const PiiRedaction&) -> const u8[:] { s.reply.error }
fn source_value(s: const PiiRedaction&) -> const u8[:] { s.source.value() }

fn clear_events(s: PiiRedaction&) {
    s.last_event = PiiEvent.None;
    s.last_cancelled = 0;
    s.last_reply_event = PiiReplyEvent.None;
    s.last_reply_cancelled = 0;
}

fn clear_reply(s: PiiRedaction&) {
    s.reply_before_restore.resize(0);
    let cid = reply_clear(s.reply);
    if cid != 0 {
        s.last_reply_cancelled = cid;
        s.last_reply_event = PiiReplyEvent.Cancelled;
    }
}

fn cancel_all(s: PiiRedaction&) {
    clear_reply(s);
    s.reply = Reply {};
    if s.active != 0 {
        s.last_cancelled = s.active;
        s.last_event = PiiEvent.Cancelled;
        s.active = 0;
    }
}

fn invalidate(s: PiiRedaction&) {
    cancel_all(s);
    s.show_original = false;
    s.original_thumb.reset(0.0);
    s.spans.resize(0);
    s.history.resize(0);
    s.snapshot.resize(0);
    s.status = PiiStatus.Idle;
    s.reviewed = false;
    s.copied_state = 0;
    s.copied_at = -1.0;
    s.error.resize(0);
}

fn set_source_value(s: PiiRedaction&, text: const u8[:]) {
    let changed = s.source.value() != text;
    set_text_if_changed(s.source.field, text);
    if changed && text != s.snapshot {
        invalidate(s);
    }
}

fn set_source_composing(s: PiiRedaction&, composing: bool, text: const u8[:]) {
    s.composing = composing;
    set_text_if_changed(s.source.field, text);
}

fn push_history(s: PiiRedaction&) {
    var snap = SpanList {};
    snap.items.resize(s.spans.len, PiiSpan {});
    var i: i64 = 0;
    while i < s.spans.len {
        snap.items[i] = s.spans[i];
        i += 1;
    }
    if s.history.len >= 16 {
        var k: i64 = 0;
        while k + 1 < 16 {
            s.history[k] = s.history[k + 1];
            k += 1;
        }
        s.history[15] = snap;
    } else {
        s.history.push(snap);
    }
}

fn scan(s: PiiRedaction&, zh: bool = false) -> bool {
    if s.composing { return false; }
    let text = s.source.value();
    if is_trimmed_empty(text) {
        cpy256(s.error, loc(zh, "Enter text first", "请先输入文本"));
        return false;
    }
    cancel_all(s);
    if s.snapshot != text {
        s.spans.resize(0);
        s.history.resize(0);
    }
    cpy1024(s.snapshot, text);
    s.reviewed = false;
    s.copied_state = 0;
    s.copied_at = -1.0;
    s.error.resize(0);
    s.sequence += 1;
    if s.sequence == 0 { s.sequence = 1; }
    s.active = s.sequence;
    s.status = PiiStatus.Scanning;
    s.last_scan_id = s.sequence;
    cpy1024(s.last_scan_text, text);
    s.last_event = PiiEvent.ScanRequested;
    true
}

fn stop(s: PiiRedaction&) {
    if reply_active_request(s.reply) != 0 {
        clear_reply(s);
        return;
    }
    if s.active != 0 {
        cancel_all(s);
        s.status = PiiStatus.Stopped;
        s.reviewed = false;
    }
}

fn finish_scan(s: PiiRedaction&, id: u64, spans_in: const PiiSpan[:], zh: bool = false) -> bool {
    if s.active == 0 || s.active != id || s.status != PiiStatus.Scanning { return false; }
    if s.composing || s.source.value() != s.snapshot {
        invalidate(s);
        return false;
    }
    s.active = 0;
    var cand: PiiSpan[..32] = [];
    let n = min(spans_in.len, 32);
    cand.resize(n, PiiSpan {});
    var i: i64 = 0;
    while i < n {
        cand[i] = spans_in[i];
        i += 1;
    }
    if !valid_spans(s.snapshot, cand) {
        s.status = PiiStatus.Failed;
        s.reviewed = false;
        cpy256(s.error, loc(zh, "Invalid or overlapping ranges; nothing was applied.", "识别范围无效或重叠，未应用结果。"));
        return true;
    }
    push_history(s);
    s.spans.resize(cand.len, PiiSpan {});
    var j: i64 = 0;
    while j < cand.len {
        s.spans[j] = cand[j];
        j += 1;
    }
    s.status = PiiStatus.Ready;
    s.reviewed = false;
    true
}

fn fail_scan(s: PiiRedaction&, id: u64, message: const u8[:]) -> bool {
    if s.active == 0 || s.active != id { return false; }
    if s.composing || s.source.value() != s.snapshot {
        invalidate(s);
        return false;
    }
    s.active = 0;
    s.status = PiiStatus.Failed;
    s.reviewed = false;
    cpy256(s.error, message);
    true
}

fn add_range(s: PiiRedaction&, span: PiiSpan, zh: bool = false) -> bool {
    if s.composing { return false; }
    let cur = s.source.value();
    if cur.len == 0 { return false; }
    if s.snapshot != cur {
        invalidate(s);
        cpy1024(s.snapshot, cur);
    }
    if s.spans.len >= 32 { return false; }
    var next: PiiSpan[..32] = [];
    next.resize(s.spans.len + 1, PiiSpan {});
    var i: i64 = 0;
    while i < s.spans.len {
        next[i] = s.spans[i];
        i += 1;
    }
    next[s.spans.len] = span;
    if !valid_spans(s.snapshot, next) {
        cpy256(s.error, loc(zh, "Select a non-overlapping text range.", "请选择不重叠的有效文本范围。"));
        return false;
    }
    cancel_all(s);
    push_history(s);
    s.spans.resize(next.len, PiiSpan {});
    var j: i64 = 0;
    while j < next.len {
        s.spans[j] = next[j];
        j += 1;
    }
    s.status = PiiStatus.Ready;
    s.reviewed = false;
    s.error.resize(0);
    s.copied_state = 0;
    s.copied_at = -1.0;
    true
}

fn grapheme_index_to_byte(text: const u8[:], target_g: i64) -> i64 {
    var pos: i64 = 0;
    var g: i64 = 0;
    while pos < text.len && g < target_g {
        let next = kgpui::next_grapheme(text, pos);
        if next <= pos { break; }
        pos = next;
        g += 1;
    }
    pos
}

fn add_selection(s: PiiRedaction&, kind: PiiKind, zh: bool = false) -> bool {
    if s.composing { return false; }
    let sel = s.source.field.editor.selection;
    let g_lo = min(sel.anchor, sel.cursor);
    let g_hi = max(sel.anchor, sel.cursor);
    let text = s.source.value();
    let b_lo = grapheme_index_to_byte(text, g_lo);
    let b_hi = grapheme_index_to_byte(text, g_hi);
    add_range(s, span_new(b_lo, b_hi, kind), zh)
}

fn remove_range(s: PiiRedaction&, index: i64) -> bool {
    if s.source.value() != s.snapshot || index < 0 || index >= s.spans.len || s.composing {
        return false;
    }
    cancel_all(s);
    push_history(s);
    var next: PiiSpan[..32] = [];
    var i: i64 = 0;
    while i < s.spans.len {
        if i != index { next.push(s.spans[i]); }
        i += 1;
    }
    s.spans.resize(next.len, PiiSpan {});
    var j: i64 = 0;
    while j < next.len {
        s.spans[j] = next[j];
        j += 1;
    }
    s.status = PiiStatus.Ready;
    s.reviewed = false;
    s.copied_state = 0;
    s.copied_at = -1.0;
    true
}

fn undo(s: PiiRedaction&) -> bool {
    if s.source.value() != s.snapshot || s.composing || s.history.len == 0 {
        return false;
    }
    let prev = s.history[s.history.len - 1];
    s.history.resize(s.history.len - 1, SpanList {});
    cancel_all(s);
    s.spans.resize(prev.items.len, PiiSpan {});
    var i: i64 = 0;
    while i < prev.items.len {
        s.spans[i] = prev.items[i];
        i += 1;
    }
    s.status = PiiStatus.Ready;
    s.reviewed = false;
    s.copied_state = 0;
    s.copied_at = -1.0;
    true
}

fn preview(s: const PiiRedaction&) -> bool, u8[..1024] {
    var empty: u8[..1024] = [];
    if s.status != PiiStatus.Ready || s.composing || s.source.value() != s.snapshot {
        return false, empty;
    }
    mask_text(s.snapshot, s.spans[..])
}

fn set_reviewed(s: PiiRedaction&, reviewed: bool) -> bool {
    let ok, _ = preview(s);
    if !ok { return false; }
    s.reviewed = reviewed;
    if !reviewed {
        clear_reply(s);
        s.reply = Reply {};
    }
    s.copied_state = 0;
    s.copied_at = -1.0;
    true
}

fn copy_preview(s: PiiRedaction&, ui: kui_ui::Ui&) -> bool {
    if !s.reviewed { return false; }
    let ok, text = preview(s);
    if !ok { return false; }
    let wrote = kui::clipboard_write(ui, text);
    s.copied_state = if wrote { 1 } else { -1 };
    s.copied_at = kui_ui::now_secs();
    true
}

fn reply_is_current(s: PiiRedaction&, id: u64) -> bool {
    if reply_active_request(s.reply) == 0 || reply_active_request(s.reply) != id {
        return false;
    }
    if !s.reviewed || s.composing || s.source.value() != s.snapshot {
        clear_reply(s);
        return false;
    }
    true
}

fn request_reply(s: PiiRedaction&, rm: bool = false) -> bool {
    if !s.reply_enabled || !s.reviewed || s.status != PiiStatus.Ready || s.composing || s.source.value() != s.snapshot {
        return false;
    }
    let ok, entries = redaction_tokens(s.snapshot, s.spans[..]);
    if !ok { return false; }
    let next_id = if s.sequence + 1 == 0 { 1 } else { s.sequence + 1 };
    let started, prompt = reply_begin_masked(s.reply, next_id, s.snapshot, entries[..]);
    if !started { return false; }
    s.sequence = next_id;
    s.reply_before_restore.resize(0);
    s.reply_clock.restart(rm);
    s.last_reply_id = next_id;
    cpy1024(s.last_reply_prompt, prompt);
    s.last_reply_event = PiiReplyEvent.Requested;
    true
}

fn append_reply(s: PiiRedaction&, id: u64, chunk: const u8[:], rm: bool = false) -> bool {
    let was_sending = s.reply.phase == PiiReplyPhase.Sending;
    if !reply_is_current(s, id) { return false; }
    let accepted = reply_append(s.reply, id, chunk);
    if accepted && was_sending && s.reply.phase == PiiReplyPhase.Streaming {
        s.reply_clock.restart(rm);
    }
    accepted
}

fn finish_reply(s: PiiRedaction&, id: u64, rm: bool = false) -> bool {
    if !reply_is_current(s, id) { return false; }
    var previous: u8[..1024] = [];
    cpy1024(previous, s.reply.text);
    let accepted = reply_finish(s.reply, id);
    if accepted {
        cpy1024(s.reply_before_restore, previous);
        s.reply_clock.restart(rm);
    }
    accepted
}

fn fail_reply(s: PiiRedaction&, id: u64, err: const u8[:]) -> bool {
    if !reply_is_current(s, id) { return false; }
    reply_fail(s.reply, id, err)
}

fn render_highlighted_spans(ui: kui_ui::Ui&, text: const u8[:], spans: const PiiSpan[:], p: kui::Paint) -> kui_ui::El {
    var wrap = kui_ui::div(ui).flex_row().flex_wrap().items_center().gap_y(2.0);
    var at: i64 = 0;
    var i: i64 = 0;
    while i < spans.len {
        let sp = spans[i];
        if sp.start > at && sp.start <= text.len {
            wrap = wrap.child(
                kui_ui::text_el(ui, text[at..sp.start]).text_size(13.0).line_height(20.0).text_color(p.secondary)
            );
        }
        if sp.end > sp.start && sp.end <= text.len {
            wrap = wrap.child(
                kui_ui::div(ui)
                    .px_pad(3.0)
                    .rounded(3.0)
                    .bg(kind_tint(sp.kind).opacity(0.20))
                    .child(kui_ui::text_el(ui, text[sp.start..sp.end]).text_size(13.0).line_height(20.0).text_color(p.ink))
            );
            at = sp.end;
        }
        i += 1;
    }
    if at < text.len {
        wrap = wrap.child(
            kui_ui::text_el(ui, text[at..text.len]).text_size(13.0).line_height(20.0).text_color(p.secondary)
        );
    }
    wrap
}

fn render_connector(ui: kui_ui::Ui&, conn_id: u64, active: bool, reverse: bool, flow: f32, p: kui::Paint) -> kui_ui::El {
    let pos = kui_ui::clamp01(if reverse { 1.0 - flow } else { flow });
    let cw = ui.bounds_of(conn_id).size.width;
    let span = max(0.0, (if cw > 8.0 { cw } else { 60.0 }) - 5.0);
    var line = kui_ui::div(ui)
        .id_u64(conn_id)
        .flex_1()
        .min_w(8.0)
        .h(1.0)
        .relative()
        .bg(p.line);
    if active {
        line = line.child(
            kui_ui::div(ui)
                .absolute()
                .top(-2.0)
                .left(pos * span)
                .size(5.0)
                .rounded(3.0)
                .bg(p.ink)
        );
    }
    line
}

fn render(s: PiiRedaction&, ui: kui_ui::Ui&) -> kui_ui::El, PiiEvent, PiiReplyEvent {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let zh = is_zh(ui);
    let rm = is_rm(ui);
    let sid = kui_ui::eid_hash(s.id_str);
    let now = kui_ui::now_secs();
    clear_events(s);

    s.source.field.label = loc(zh, "Message", "原始文本");

    // Reset copy feedback after 1800ms
    if s.copied_state != 0 && s.copied_at >= 0.0 {
        if now - s.copied_at >= 1.8 {
            s.copied_state = 0;
            s.copied_at = -1.0;
        } else {
            ui.request_animation_frame();
        }
    }

    let action_id = kui_ui::eid_child(sid, "pii-action");
    let reset_id = kui_ui::eid_child(sid, "pii-reset");
    let show_orig_id = kui_ui::eid_child(sid, "pii-show-original");
    let add_id = kui_ui::eid_child(sid, "pii-add");
    let undo_id = kui_ui::eid_child(sid, "pii-undo");
    let reviewed_id = kui_ui::eid_child(sid, "pii-reviewed");
    let copy_id = kui_ui::eid_child(sid, "pii-copy");
    let src_editor_id = kui_ui::eid_child(s.source.field.id, "editor");

    // 1. Shortcuts on source editor: Cmd/Ctrl+Return -> scan, Escape -> stop
    if ui.is_focused(src_editor_id) {
        var ke: i64 = 0;
        while ke < ui.events.len {
            let ev = ui.events[ke];
            if !ev.cancelled && ev.kind == kui_ui::UiEventKind.KeyDown {
                let key = ui.event_key_name(ev);
                if key == "Escape" {
                    stop(s);
                    ui.events[ke].cancelled = true;
                    break;
                } else if (key == "Return" || key == "Enter") && (ev.meta || ev.ctrl) {
                    if s.active == 0 && reply_active_request(s.reply) == 0 && scan(s, zh) {
                        ui.set_focus(action_id, true);
                    }
                    ui.events[ke].cancelled = true;
                    break;
                }
            }
            ke += 1;
        }
    }

    // 2. Button interactions
    let can_send_pre = s.reply_enabled && s.status == PiiStatus.Ready && s.reviewed;

    if s.reply_enabled && s.status != PiiStatus.Idle && ui.was_clicked(reset_id) {
        invalidate(s);
        ui.set_focus(src_editor_id, true);
    }
    if ui.was_clicked(action_id) {
        if s.active != 0 || reply_active_request(s.reply) != 0 {
            stop(s);
        } else if can_send_pre {
            request_reply(s, rm);
        } else {
            scan(s, zh);
        }
    }
    if s.reply_enabled && ui.was_clicked(show_orig_id) {
        let has_prev, _ = preview(s);
        if has_prev {
            s.show_original = !s.show_original;
            s.original_thumb.duration(if s.show_original { 1.0 } else { 0.0 }, 0.16, rm);
        }
    }

    if !s.reply_enabled {
        var ki: i64 = 0;
        while ki < 5 {
            if ui.was_clicked(eid_ci(sid, "pii-kind", ki)) {
                s.selected_kind = kind_by_index(ki);
            }
            ki += 1;
        }
        if ui.was_clicked(add_id) {
            add_selection(s, s.selected_kind, zh);
        }
        var ri: i64 = 0;
        while ri < s.spans.len {
            if ui.was_clicked(eid_ci(sid, "pii-remove", ri)) {
                remove_range(s, ri);
                break;
            }
            ri += 1;
        }
        if s.history.len > 0 && ui.was_clicked(undo_id) {
            undo(s);
        }
    }

    if ui.was_clicked(reviewed_id) {
        set_reviewed(s, !s.reviewed);
    }
    if ui.was_clicked(copy_id) && s.reviewed {
        if copy_preview(s, ui) {
            ui.request_animation_frame();
        }
    }

    // 3. Recompute derived state & render message area (real Textarea or masked view)
    let has_masked, masked_text = preview(s);
    let show_masked = s.reply_enabled && !s.show_original && has_masked;
    let thumb_raw, thumb_moving = s.original_thumb.value(rm);
    if thumb_moving { ui.request_animation_frame(); }
    let thumb_pos = kui_ui::clamp01(thumb_raw);

    let card_b = ui.bounds_of(sid);
    let avail_w = if card_b.size.width > 64.0 { card_b.size.width - 32.0 } else { max(200.0, min(640.0, ui.viewport_w - 24.0) - 32.0) };

    var message_el = kui_ui::div(ui);
    if s.reply_enabled {
        let show_orig_lbl = loc(zh, "Show original", "显示原文");
        var toggle_btn = kui::face(ui, "pii-show-original", show_orig_lbl, 28.0, rad, kui::Tone.Clear)
            .id_u64(show_orig_id)
            .px_pad(8.0)
            .aria_toggled(if s.show_original { kgpui::Toggled.True } else { kgpui::Toggled.False })
            .hover_bg(p.hover)
            .child(kui_ui::text_el(ui, show_orig_lbl).text_size(12.0).text_color(p.ink))
            .child(
                kui_ui::div(ui)
                    .w(32.0)
                    .h(18.0)
                    .rounded(9.0)
                    .relative()
                    .bg(if s.show_original { p.bright } else { p.line })
                    .child(
                        kui_ui::div(ui)
                            .absolute()
                            .left(2.0 + 14.0 * thumb_pos)
                            .top(2.0)
                            .size(14.0)
                            .rounded(7.0)
                            .bg(if s.show_original { p.inverse } else { p.panel })
                    )
            );
        if !has_masked {
            toggle_btn = toggle_btn.opacity(0.45).tab_index(-1);
        }

        var msg_col = kui_ui::div(ui)
            .flex_col()
            .gap(8.0)
            .child(
                kui_ui::div(ui)
                    .flex_row()
                    .items_center()
                    .justify_between()
                    .child(kui_ui::text_el(ui, loc(zh, "Message", "消息")).text_size(14.0).font_medium().text_color(p.ink))
                    .child(toggle_btn)
            );

        if show_masked {
            msg_col = msg_col.child(
                kui_ui::div(ui)
                    .min_h(110.0)
                    .rounded(rad)
                    .border_1()
                    .border_color(p.line)
                    .bg(p.stage)
                    .px_pad(12.0)
                    .py_pad(10.0)
                    .child(
                        kui_ui::text_el(ui, masked_text)
                            .text_size(14.0)
                            .line_height(22.0)
                            .text_color(p.ink)
                    )
            );
        } else {
            s.source.field.height = 110.0;
            var ed = kgpui::Editor { .. };
            var lay = kgpui::TextLayout { .. };
            let ev = s.source.field.field_edit(ui, ed, lay, max(120.0, avail_w - 24.0));
            if ev == kui::FieldEvent.Changed && s.source.value() != s.snapshot {
                invalidate(s);
            }
            let ed_el = s.source.field.field_text(ui, ed, lay, max(120.0, avail_w - 24.0), rm);
            msg_col = msg_col.child(
                kui_ui::div(ui)
                    .id_u64(kui_ui::eid_child(s.source.field.id, "shell"))
                    .h(110.0)
                    .rounded(rad)
                    .border_1()
                    .border_color(if ui.is_focus_visible(kui_ui::eid_child(s.source.field.id, "editor")) { p.focus } else { p.line })
                    .bg(p.stage)
                    .px_pad(12.0)
                    .py_pad(10.0)
                    .flex_col()
                    .child(ed_el)
            );
        }
        message_el = msg_col;
    } else {
        let src_el, src_ev = s.source.field.render_control(ui, avail_w, kui::FieldCheck.None);
        if src_ev == kui::FieldEvent.Changed && s.source.value() != s.snapshot {
            invalidate(s);
        }
        var wrap = kui_ui::div(ui).flex_col().gap(8.0).child(src_el);
        if s.spans.len > 0 && s.source.value() == s.snapshot {
            wrap = wrap.child(
                kui_ui::div(ui)
                    .rounded(rad)
                    .bg(p.stage)
                    .px_pad(10.0)
                    .py_pad(8.0)
                    .child(render_highlighted_spans(ui, s.snapshot, s.spans[..], p))
            );
        }
        message_el = wrap;
    }

    // 4. Status & Footer actions
    let replying = reply_active_request(s.reply) != 0;
    let can_send = s.reply_enabled && s.status == PiiStatus.Ready && s.reviewed;
    let busy = s.active != 0 || replying;

    let status_lbl = match s.reply.phase {
        Sending => loc(zh, "Sending masked message", "正在发送脱敏文本"),
        Streaming => loc(zh, "Receiving reply", "正在接收回复"),
        Complete => loc(zh, "Reply restored", "回复已恢复"),
        Failed => loc(zh, "Reply failed", "回复失败"),
        Stopped => loc(zh, "Reply stopped", "已停止回复"),
        Idle => match s.status {
            Idle => loc(zh, "Ready to scan", "等待识别"),
            Scanning => loc(zh, "Scanning", "正在识别"),
            Ready => if can_send { loc(zh, "Ready to send", "可以发送脱敏文本") }
                else if s.reply_enabled { loc(zh, "Review the masked message", "核对脱敏文本") }
                else { loc(zh, "Review all ranges before copying", "复制前请核对全部范围") },
            Stopped => loc(zh, "Stopped", "已停止"),
            Failed => loc(zh, "Scan failed", "识别失败"),
        },
    };

    let action_lbl = if busy {
        loc(zh, "Stop", "停止")
    } else if can_send {
        match s.reply.phase {
            Complete => loc(zh, "Run again", "再试一次"),
            Failed => loc(zh, "Try again", "重试"),
            Stopped => loc(zh, "Try again", "重试"),
            _ => loc(zh, "Send masked message", "发送脱敏文本"),
        }
    } else if s.status == PiiStatus.Failed || s.status == PiiStatus.Stopped {
        loc(zh, "Try again", "重试")
    } else {
        loc(zh, "Scan", "识别")
    };

    var actions = kui_ui::div(ui).flex_row().flex_wrap().gap(8.0);
    if s.reply_enabled && s.status != PiiStatus.Idle {
        let rlbl = loc(zh, "Reset", "重置");
        actions = actions.child(
            kui::face(ui, "pii-reset", rlbl, 32.0, rad, kui::Tone.Clear)
                .id_u64(reset_id)
                .px_pad(8.0)
                .hover_bg(p.hover)
                .child(kui_ui::text_el(ui, rlbl).text_size(14.0).font_medium().text_color(p.ink))
        );
    }
    var primary_btn = kui::face(ui, "pii-action", action_lbl, 32.0, rad, if busy { kui::Tone.Surface } else { kui::Tone.Primary })
        .id_u64(action_id)
        .px_pad(14.0)
        .child(kui_ui::text_el(ui, action_lbl).text_size(14.0).font_medium().text_color(if busy { p.ink } else { p.inverse }));
    if busy {
        primary_btn = primary_btn.border_1().border_color(p.line).hover_bg(p.hover);
    } else {
        primary_btn = primary_btn.hover_bg(kui::primary_hover(p, 0.12));
    }
    actions = actions.child(primary_btn);

    // 5. Redaction entries
    let ok_red, entries = redaction_tokens(s.snapshot, s.spans[..]);
    let can_edit_ranges = !s.reply_enabled;

    var root = kui_ui::div(ui)
        .id_u64(sid)
        .role(kgpui::Role.Group)
        .aria_label(loc(zh, "Review redaction", "核对脱敏范围"))
        .w_full()
        .max_w(640.0)
        .rounded(rad)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .p(16.0)
        .flex_col()
        .gap(16.0)
        .child(message_el);

    if can_edit_ranges {
        var kinds_row = kui_ui::div(ui).flex_row().flex_wrap().gap(8.0).mt(4.0);
        var ki2: i64 = 0;
        while ki2 < 5 {
            let k_opt = kind_by_index(ki2);
            let sel = s.selected_kind == k_opt;
            let klbl = kind_label(zh, k_opt);
            var kbtn = kui::face(ui, "pii-kind", klbl, 28.0, rad, kui::Tone.Clear)
                .id_u64(eid_ci(sid, "pii-kind", ki2))
                .px_pad(2.0)
                .aria_toggled(if sel { kgpui::Toggled.True } else { kgpui::Toggled.False })
                .child(
                    kui_ui::text_el(ui, klbl)
                        .text_size(14.0)
                        .line_height(20.0)
                        .text_color(if sel { p.ink } else { p.secondary })
                );
            if sel { kbtn = kbtn.font_medium(); }
            kinds_row = kinds_row.child(kbtn);
            ki2 += 1;
        }
        let add_lbl = loc(zh, "Mask selected text", "脱敏所选文本");
        root = root
            .child(kinds_row)
            .child(
                kui::face(ui, "pii-add", add_lbl, 36.0, rad, kui::Tone.Surface)
                    .id_u64(add_id)
                    .px_pad(10.0)
                    .border_1()
                    .border_color(p.line)
                    .hover_bg(p.hover)
                    .child(kui_ui::text_el(ui, add_lbl).text_size(14.0).font_medium().text_color(p.ink))
            );

        var list_el = kui_ui::div(ui)
            .id_u64(kui_ui::eid_child(sid, "pii-ranges"))
            .role(kgpui::Role.List)
            .aria_label(loc(zh, "Redaction ranges", "脱敏范围"))
            .flex_row()
            .flex_wrap()
            .gap(8.0);
        if ok_red {
            var ei: i64 = 0;
            while ei < entries.len {
                let ent = entries[ei];
                var lbl_buf: u8[..96] = [];
                lbl_buf.append(kind_label(zh, ent.span.kind));
                lbl_buf.append(" · ");
                lbl_buf.append(ent.token);
                var rm_aria: u8[..128] = [];
                rm_aria.append(loc(zh, "Remove", "移除"));
                rm_aria.push(' ');
                rm_aria.append(lbl_buf);
                let rm_lbl = loc(zh, "Remove", "移除");
                list_el = list_el.child(
                    kui_ui::div(ui)
                        .id_u64(eid_ci(sid, "pii-range", ei))
                        .role(kgpui::Role.ListItem)
                        .flex_row()
                        .items_center()
                        .justify_between()
                        .min_w(140.0)
                        .flex_1()
                        .p(6.0)
                        .rounded(rad)
                        .bg(p.tray)
                        .min_h(28.0)
                        .gap(12.0)
                        .child(kui_ui::text_el(ui, lbl_buf).text_size(14.0).line_height(20.0).text_color(p.secondary))
                        .child(
                            kui::face(ui, "pii-remove", rm_aria, 32.0, rad, kui::Tone.Clear)
                                .id_u64(eid_ci(sid, "pii-remove", ei))
                                .px_pad(8.0)
                                .hover_bg(p.hover)
                                .child(kui_ui::text_el(ui, rm_lbl).text_size(13.0).font_medium().text_color(p.ink))
                        )
                );
                ei += 1;
            }
        }
        root = root.child(list_el);
        if s.history.len > 0 {
            let ulbl = loc(zh, "Undo", "撤销");
            root = root.child(
                kui::face(ui, "pii-undo", loc(zh, "Undo range change", "撤销范围修改"), 32.0, rad, kui::Tone.Clear)
                    .id_u64(undo_id)
                    .px_pad(8.0)
                    .hover_bg(p.hover)
                    .child(kui_ui::text_el(ui, ulbl).text_size(13.0).font_medium().text_color(p.ink))
            );
        }
    }

    // 6. Reply-mode non-interactive entity summary (2 columns, borderless)
    if s.reply_enabled {
        var has_other = false;
        var si0: i64 = 0;
        while si0 < s.spans.len {
            if s.spans[si0].kind == PiiKind.Other { has_other = true; break; }
            si0 += 1;
        }
        let cell_count: i64 = if has_other { 5 } else { 4 };
        var grid = kui_ui::div(ui).flex_row().flex_wrap();
        var ci: i64 = 0;
        while ci < cell_count {
            let kind = kind_by_index(ci);
            var toks: u8[..128] = [];
            if ok_red {
                var ei: i64 = 0;
                while ei < entries.len {
                    if entries[ei].span.kind == kind {
                        if toks.len > 0 && toks.len + 3 < 128 { toks.append(" · "); }
                        let rem = min(entries[ei].token.len, 128 - toks.len);
                        if rem > 0 { toks.append(entries[ei].token[0..rem]); }
                    }
                    ei += 1;
                }
            }
            if toks.len == 0 {
                let fallback = match s.status {
                    Scanning => loc(zh, "Checking", "正在检查"),
                    Ready => loc(zh, "None found", "未发现"),
                    _ => loc(zh, "Not scanned", "尚未识别"),
                };
                toks.append(fallback);
            }
            grid = grid.child(
                kui_ui::div(ui)
                    .w_pct(0.5)
                    .min_w_0()
                    .pb(6.0)
                    .flex_row()
                    .items_start()
                    .gap(8.0)
                    .child(kind_mark(ui, kind))
                    .child(
                        kui_ui::div(ui)
                            .min_w_0()
                            .flex_1()
                            .flex_col()
                            .child(kui_ui::text_el(ui, kind_label(zh, kind)).text_size(13.0).line_height(18.0).text_color(p.ink))
                            .child(kui_ui::text_el(ui, toks).text_size(12.0).text_color(p.secondary))
                    )
            );
            ci += 1;
        }
        root = root.child(grid);
    }

    // 7. Error alert
    if s.error.len > 0 {
        root = root.child(
            kui_ui::div(ui)
                .id_u64(kui_ui::eid_child(sid, "pii-error"))
                .role(kgpui::Role.Alert)
                .child(kui_ui::text_el(ui, s.error).text_size(14.0).line_height(22.0).text_color(p.danger))
        );
    }

    // 8. Masked preview (default mode), Review checkbox, and Copy masked text button
    if has_masked {
        if !s.reply_enabled {
            root = root.child(
                kui_ui::div(ui)
                    .min_h(90.0)
                    .rounded(rad)
                    .bg(p.tray)
                    .px_pad(14.0)
                    .py_pad(12.0)
                    .flex_col()
                    .gap(6.0)
                    .child(kui_ui::text_el(ui, loc(zh, "Masked preview", "脱敏预览")).text_size(12.0).text_color(p.secondary))
                    .child(kui_ui::text_el(ui, masked_text).text_size(14.0).line_height(22.0).text_color(p.ink))
            );
        }

        let rev_txt = if s.reviewed { loc(zh, "Reviewed", "已核对") } else { loc(zh, "I reviewed these ranges", "我已核对脱敏范围") };
        root = root.child(
            kui::face(ui, "pii-reviewed", loc(zh, "I reviewed these ranges", "我已核对脱敏范围"), 36.0, rad, kui::Tone.Clear)
                .id_u64(reviewed_id)
                .px_pad(8.0)
                .gap(8.0)
                .justify_start()
                .aria_toggled(if s.reviewed { kgpui::Toggled.True } else { kgpui::Toggled.False })
                .hover_bg(p.hover)
                .child(
                    kui_ui::div(ui)
                        .size(16.0)
                        .rounded(4.0)
                        .border_1()
                        .border_color(if s.reviewed { p.bright } else { p.faint })
                        .bg(if s.reviewed { p.bright } else { p.panel })
                        .flex_none()
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .child(kui::check_stroke(ui, if s.reviewed { 1.0 } else { 0.0 }, 0.0, 12.0, p.inverse))
                )
                .child(kui_ui::text_el(ui, rev_txt).text_size(14.0).font_medium().text_color(p.ink))
        );

        let copy_lbl = if s.copied_state == 1 { loc(zh, "Copied", "已复制") }
            else if s.copied_state == -1 { loc(zh, "Copy failed", "复制失败") }
            else { loc(zh, "Copy masked text", "复制脱敏文本") };
        var copy_btn = kui::face(ui, "pii-copy", copy_lbl, 36.0, rad, kui::Tone.Surface)
            .id_u64(copy_id)
            .px_pad(10.0)
            .border_1()
            .border_color(p.line)
            .child(kui_ui::text_el(ui, copy_lbl).text_size(14.0).font_medium().text_color(p.ink));
        if s.reviewed {
            copy_btn = copy_btn.hover_bg(p.hover);
        } else {
            copy_btn = copy_btn.opacity(0.45).tab_index(-1);
        }
        root = root.child(copy_btn);
    }

    // 9. Reply pipeline & reply box (reply mode)
    if s.reply_enabled {
        var restore_age: f32 = 999.0;
        if s.reply.phase == PiiReplyPhase.Complete {
            let rt, r_active = s.reply_clock.time(0.26, rm);
            if r_active { ui.request_animation_frame(); }
            restore_age = rt;
        }
        let reply_alpha: f32 = if restore_age < 0.10 {
            1.0 - restore_age / 0.10
        } else if restore_age < 0.26 {
            (restore_age - 0.10) / 0.16
        } else {
            1.0
        };

        let shown_reply: const u8[:] = match s.reply.phase {
            Idle => loc(zh, "The reply will appear here with your details restored.", "回复会显示在这里，并在本地恢复原始信息。"),
            Stopped => loc(zh, "The reply will appear here with your details restored.", "回复会显示在这里，并在本地恢复原始信息。"),
            Sending => loc(zh, "Waiting for the model", "正在等待模型"),
            Failed => s.reply.error,
            Complete => if restore_age < 0.10 && s.reply_before_restore.len > 0 { s.reply_before_restore } else { s.reply.text },
            Streaming => s.reply.text,
        };

        var flow: f32 = 0.0;
        if replying {
            let ft, f_active = s.reply_clock.time(0.46, rm);
            if f_active { ui.request_animation_frame(); }
            flow = ft / 0.46;
        }

        let model_lbl: const u8[:] = if s.model.len > 0 { s.model } else { loc(zh, "Model", "模型") };
        var reply_head: u8[..128] = [];
        if zh {
            let r1 = min(model_lbl.len, 110);
            if r1 > 0 { reply_head.append(model_lbl[0..r1]); }
            reply_head.append(" 的回复");
        } else {
            reply_head.append("Reply from ");
            let r1 = min(model_lbl.len, 128 - reply_head.len);
            if r1 > 0 { reply_head.append(model_lbl[0..r1]); }
        }

        var pipe = kui_ui::div(ui)
            .flex_row()
            .items_center()
            .gap(8.0)
            .child(kui::glyph_icon(ui, kui::Glyph.User, 15.0, p.secondary).flex_none())
            .child(kui_ui::text_el(ui, loc(zh, "You", "你")).text_size(12.0).text_color(p.secondary).whitespace_nowrap())
            .child(render_connector(ui, kui_ui::eid_child(sid, "pii-conn-0"), s.reply.phase == PiiReplyPhase.Streaming, true, flow, p))
            .child(kui::glyph_icon(ui, kui::Glyph.Lock, 15.0, p.secondary).flex_none())
            .child(kui_ui::text_el(ui, loc(zh, "PII guard", "隐私防护")).text_size(12.0).text_color(p.secondary).whitespace_nowrap())
            .child(render_connector(ui, kui_ui::eid_child(sid, "pii-conn-1"), replying, s.reply.phase == PiiReplyPhase.Streaming, flow, p));
        if s.model.len > 0 {
            let brand, has_brand = kui::infer_app_brand(s.model);
            if has_brand {
                pipe = pipe.child(kui::brand_mark_el(ui, brand, 16.0, p.ink));
            }
        }
        pipe = pipe.child(
            kui_ui::div(ui)
                .min_w_0()
                .overflow_hidden()
                .child(kui_ui::text_el(ui, model_lbl).text_size(12.0).text_color(p.secondary).whitespace_nowrap())
        );

        var rhead_row = kui_ui::div(ui).flex_row().items_center().gap(7.0);
        if s.model.len > 0 {
            let brand, has_brand = kui::infer_app_brand(s.model);
            if has_brand {
                rhead_row = rhead_row.child(kui::brand_mark_el(ui, brand, 16.0, p.ink));
            }
        }
        rhead_row = rhead_row.child(kui_ui::text_el(ui, reply_head).text_size(12.0).text_color(p.secondary));

        root = root
            .child(pipe)
            .child(
                kui_ui::div(ui)
                    .id_u64(kui_ui::eid_child(sid, "pii-reply"))
                    .role(kgpui::Role.Group)
                    .aria_label(loc(zh, "Model reply", "模型回复"))
                    .min_h(134.0)
                    .rounded(rad)
                    .border_1()
                    .border_color(p.line)
                    .bg(p.stage)
                    .px_pad(12.0)
                    .py_pad(10.0)
                    .flex_col()
                    .child(rhead_row)
                    .child(
                        kui_ui::div(ui)
                            .mt(6.0)
                            .opacity(reply_alpha)
                            .child(
                                kui_ui::text_el(ui, shown_reply)
                                    .text_size(14.0)
                                    .line_height(22.0)
                                    .text_color(if s.reply.phase == PiiReplyPhase.Failed { p.danger } else { p.ink })
                            )
                    )
            );
    }

    // 10. Footer
    var foot_left = kui_ui::div(ui).flex_row().items_center().gap(7.0);
    if s.model.len > 0 && !s.reply_enabled {
        let brand, has_brand = kui::infer_app_brand(s.model);
        if has_brand {
            foot_left = foot_left.child(kui::brand_mark_el(ui, brand, 14.0, p.ink));
        }
    }
    foot_left = foot_left.child(kui_ui::text_el(ui, status_lbl).text_size(14.0).line_height(22.0).text_color(p.secondary));

    let footer = kui_ui::div(ui)
        .id_u64(kui_ui::eid_child(sid, "pii-status"))
        .role(kgpui::Role.Status)
        .min_h(32.0)
        .pt(16.0)
        .border_t_1()
        .border_color(p.line)
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(12.0)
        .child(foot_left)
        .child(actions);

    return root.child(footer), s.last_event, s.last_reply_event;
}

// ---- Demo host (extra_story/inputs.rs "pii-redaction") ----

struct PiiDemo {
    view: PiiRedaction = PiiRedaction {},
    fail_next: bool = false,
    scan_req: u64 = 0,
    scan_start: f64 = -1.0,
    reply_req: u64 = 0,
    reply_start: f64 = -1.0,
    reply_sent: i64 = 0,
}

var demo_slots: PiiDemo[>..] = [];

fn demo_source_text(zh: bool) -> const u8[:] {
    loc(
        zh,
        "Hi, this is Sofia Ramirez. I was charged twice for my order on card 4242 4242 4242 4242. Please contact me at sofia@example.com or +1 415 555 0100.",
        "你好，我是 Sofia Ramirez。我的银行卡 4242 4242 4242 4242 被重复扣款。请联系 sofia@example.com 或 +1 415 555 0100。",
    )
}

fn demo_detect_spans(text: const u8[:]) -> PiiSpan[..32] {
    var out: PiiSpan[..32] = [];
    let p_name = find_substr(text, "Sofia Ramirez", 0);
    if p_name >= 0 { out.push(span_new(p_name, p_name + 13, PiiKind.Name)); }
    let p_card = find_substr(text, "4242 4242 4242 4242", 0);
    if p_card >= 0 { out.push(span_new(p_card, p_card + 19, PiiKind.Card)); }
    let p_email = find_substr(text, "sofia@example.com", 0);
    if p_email >= 0 { out.push(span_new(p_email, p_email + 17, PiiKind.Email)); }
    let p_phone = find_substr(text, "+1 415 555 0100", 0);
    if p_phone >= 0 { out.push(span_new(p_phone, p_phone + 15, PiiKind.Phone)); }
    out
}

fn demo_reply_chunk(zh: bool, idx: i64) -> const u8[:] {
    if idx == 0 {
        return loc(zh, "Hi [NAME_1], ", "你好，[NAME_1]。");
    }
    if idx == 1 {
        return loc(
            zh,
            "I can help check the duplicate charge for [CARD_1]. ",
            "我可以帮你核对 [CARD_1] 的重复扣款。",
        );
    }
    if idx == 2 {
        return loc(
            zh,
            "I can share the update with [EMAIL_1]. ",
            "处理进展可以发送至 [EMAIL_1]。",
        );
    }
    loc(
        zh,
        "The contact number on the request is [PHONE_1].",
        "请求中留下的联系电话是 [PHONE_1]。",
    )
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let zh = is_zh(ui);
    let rm = is_rm(ui);
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let _slot_idx = ui.preview_slot;
    while demo_slots.len <= _slot_idx { demo_slots.push(PiiDemo {}); }
    let st .= demo_slots[_slot_idx];

    if ui.begin_demo("demo:pii-redaction", true) {
        var v = new(zh).with_id("pii-redaction-demo").with_model("Claude Sonnet 5.5").with_reply();
        let src = demo_source_text(zh);
        set_source_value(v, src);
        let _ = scan(v, zh);
        let sid_req = v.active_request();
        let spans = demo_detect_spans(src);
        let _ = finish_scan(v, sid_req, spans[..], zh);
        let _ = set_reviewed(v, true);
        let _ = request_reply(v, true);
        let rid = reply_active_request(v.reply);
        var ci: i64 = 0;
        while ci < 4 {
            let _ = append_reply(v, rid, demo_reply_chunk(zh, ci), true);
            ci += 1;
        }
        let _ = finish_reply(v, rid, true);
        st = PiiDemo {
            view: v,
            fail_next: false,
            scan_req: 0,
            scan_start: -1.0,
            reply_req: 0,
            reply_start: -1.0,
            reply_sent: 0,
        };
    }

    let fail_id = kui_ui::eid_hash("pii-example-fail");
    if ui.was_clicked(fail_id) {
        st.fail_next = !st.fail_next;
    }

    let now = kui_ui::now_secs();
    // Advance simulated scan (0.60s)
    if st.scan_req != 0 && st.view.active_request() == st.scan_req {
        if rm || now - st.scan_start >= 0.60 {
            if st.fail_next {
                st.fail_next = false;
                let _ = fail_scan(st.view, st.scan_req, loc(zh, "Sample scan failed. Try again.", "样例识别失败，请重试。"));
            } else {
                let spans = demo_detect_spans(st.view.source_value());
                let _ = finish_scan(st.view, st.scan_req, spans[..], zh);
            }
            st.scan_req = 0;
            st.scan_start = -1.0;
        } else {
            ui.request_animation_frame();
        }
    } else if st.scan_req != 0 {
        st.scan_req = 0;
    }

    // Advance simulated reply (0.46s sending + 4 * 0.18s streaming)
    if st.reply_req != 0 && reply_active_request(st.view.reply) == st.reply_req {
        let elapsed = now - st.reply_start;
        if rm || elapsed >= 0.46 {
            if st.fail_next {
                st.fail_next = false;
                let _ = fail_reply(st.view, st.reply_req, loc(zh, "Sample reply failed. Try again.", "样例回复失败，请重试。"));
                st.reply_req = 0;
                st.reply_start = -1.0;
            } else {
                let want: i64 = if rm { 4 } else { min(4, (((elapsed - 0.46) / 0.18) as i64) + 1) };
                while st.reply_sent < want {
                    let _ = append_reply(st.view, st.reply_req, demo_reply_chunk(zh, st.reply_sent), rm);
                    st.reply_sent += 1;
                }
                if rm || elapsed >= 0.46 + 4.0 * 0.18 {
                    let _ = finish_reply(st.view, st.reply_req, rm);
                    st.reply_req = 0;
                    st.reply_start = -1.0;
                } else {
                    ui.request_animation_frame();
                }
            }
        } else {
            ui.request_animation_frame();
        }
    } else if st.reply_req != 0 {
        st.reply_req = 0;
    }

    let card, scan_ev, reply_ev = render(st.view, ui);
    if scan_ev == PiiEvent.ScanRequested {
        st.scan_req = st.view.last_scan_id;
        st.scan_start = now;
        ui.request_animation_frame();
    } else if scan_ev == PiiEvent.Cancelled {
        st.scan_req = 0;
    }
    if reply_ev == PiiReplyEvent.Requested {
        st.reply_req = st.view.last_reply_id;
        st.reply_start = now;
        st.reply_sent = 0;
        ui.request_animation_frame();
    } else if reply_ev == PiiReplyEvent.Cancelled {
        st.reply_req = 0;
    }

    let fail_lbl = if st.fail_next {
        loc(zh, "Next request will fail", "下次请求将失败")
    } else {
        loc(zh, "Simulate a failed request", "模拟一次请求失败")
    };

    kui_ui::div(ui)
        .w_full()
        .max_w(640.0)
        .flex_col()
        .gap(10.0)
        .child(card)
        .child(
            kui::face(ui, "pii-example-fail", fail_lbl, 28.0, rad, kui::Tone.Clear)
                .id_u64(fail_id)
                .px_pad(6.0)
                .justify_start()
                .hover_bg(p.hover)
                .child(
                    kui_ui::text_el(ui, fail_lbl)
                        .text_size(12.0)
                        .text_color(if st.fail_next { p.danger } else { p.secondary })
                )
        )
}
