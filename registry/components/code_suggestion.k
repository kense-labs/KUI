// CodeSuggestion (PatchReview) — Review generated edits in the context of their original source file.
// Includes Rust syntax highlighting, overlapping-hunk validation, resolved_code(),
// Fold block/toolbar animations, 120ms streaming line reveal, keyboard shortcuts, and focus progression.
// Exact 1:1 pure-K port of upstream KUI `registry/src/components/code_suggestion.rs`
// and `apps/story/src/family_story/operations/patch_demo.rs`.

namespace kui_code_suggestion;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.draw;
import engine.path;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;
import primitives.brand_mark;
import primitives.ops_surface;

const LINE_HEIGHT: f32 = 20.0;

enum Decision {
    Pending,
    Accepted,
    Rejected,
}

struct CodeLine {
    text: u8[..160] = [],
}

struct Hunk {
    line: i64 = 1, // One-based line in the original file
    before: CodeLine[..12] = [],
    after: CodeLine[..12] = [],
    decision: Decision = Decision.Pending,
}

struct PatchEvent {
    active: bool = false,
    hunks: i64[..12] = [],
    decision: Decision = Decision.Pending,
}

enum PatchPhase {
    Thinking,
    Streaming,
    Ready,
    Error,
}

enum PatchControlEvent {
    None,
    Stop,
    Retry,
    Regenerate,
}

enum Syntax {
    Plain,
    Keyword,
    Literal,
    Number,
    Comment,
}

enum LineKind {
    Context,
    Removed,
    Added,
}

struct PatchReview {
    id_str: const u8[:] = "code-suggestion",
    file: const u8[:] = "",
    model: const u8[:] = "",
    summary: const u8[:] = "",
    hunks: Hunk[..12] = [],
    has_original: bool = false,
    original: CodeLine[..48] = [],
    crlf: bool = false,
    phase: PatchPhase = PatchPhase.Ready,
    error_msg: u8[..160] = [],
    phase_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    generation: u64 = 0,
    interactive: bool = false,
    code_height: f32 = 374.0,
    code_x: f32 = 0.0,
    max_code_x: f32 = 0.0,
    last_event: PatchEvent = PatchEvent {},
    last_control: PatchControlEvent = PatchControlEvent.None,
}

fn code_line(s: const u8[:]) -> CodeLine {
    var b: u8[..160] = [];
    var n = min(s.len, 160);
    while n > 0 && n < s.len && (s[n] & 0xc0) == 0x80 { n -= 1; }
    if n > 0 { b.append(s[0..n]); }
    CodeLine { text: b }
}

fn hunk_make(line: i64, before: const (const u8[:])[:], after: const (const u8[:])[:]) -> Hunk {
    var h = Hunk { line: line, before: [], after: [], decision: Decision.Pending };
    let bn = min(12, before.len);
    h.before.resize(bn, CodeLine {});
    var bi: i64 = 0;
    while bi < bn { h.before[bi] = code_line(before[bi]); bi += 1; }
    let an = min(12, after.len);
    h.after.resize(an, CodeLine {});
    var ai: i64 = 0;
    while ai < an { h.after[ai] = code_line(after[ai]); ai += 1; }
    h
}

fn new(id: const u8[:] = "code-suggestion", file: const u8[:] = "") -> PatchReview {
    PatchReview {
        id_str: id,
        file: file,
        model: "",
        summary: "",
        hunks: [],
        has_original: false,
        original: [],
        crlf: false,
        phase: PatchPhase.Ready,
        error_msg: [],
        phase_clock: kui_ui::phase_clock_new(),
        generation: 0,
        interactive: false,
        code_height: 374.0,
        code_x: 0.0,
        max_code_x: 0.0,
        last_event: PatchEvent {},
        last_control: PatchControlEvent.None,
    }
}

fn with_hunks(st: PatchReview, list: const Hunk[:]) -> PatchReview {
    var out = st;
    let n = min(12, list.len);
    out.hunks.resize(n, Hunk {});
    var i: i64 = 0;
    while i < n {
        out.hunks[i] = list[i];
        i += 1;
    }
    out
}

fn with_model(st: PatchReview, model: const u8[:]) -> PatchReview {
    var out = st;
    out.model = model;
    out
}

fn with_summary(st: PatchReview, summary: const u8[:]) -> PatchReview {
    var out = st;
    out.summary = summary;
    out
}

fn with_original(st: PatchReview, source: const u8[:]) -> PatchReview {
    var out = st;
    out.has_original = true;
    out.original.resize(0, CodeLine {});
    var has_crlf = false;
    var ci: i64 = 0;
    while ci + 1 < source.len {
        if source[ci] == '\r' && source[ci + 1] == '\n' {
            has_crlf = true;
            break;
        }
        ci += 1;
    }
    out.crlf = has_crlf;
    if source.len == 0 {
        return out;
    }
    var start: i64 = 0;
    var i: i64 = 0;
    while i <= source.len && out.original.len < 48 {
        var at_sep = false;
        var sep_len: i64 = 1;
        if i == source.len {
            at_sep = true;
            sep_len = 0;
        } else if has_crlf && i + 1 < source.len && source[i] == '\r' && source[i + 1] == '\n' {
            at_sep = true;
            sep_len = 2;
        } else if !has_crlf && source[i] == '\n' {
            at_sep = true;
            sep_len = 1;
        }
        if at_sep {
            let idx = out.original.len;
            out.original.resize(idx + 1, CodeLine {});
            out.original[idx] = code_line(source[start..i]);
            if i == source.len { break; }
            start = i + sep_len;
            i = start;
        } else {
            i += 1;
        }
    }
    out
}

fn with_generation_controls(st: PatchReview, max_code_height: f32 = 374.0) -> PatchReview {
    var out = st;
    out.interactive = true;
    out.code_height = max(LINE_HEIGHT, max_code_height);
    out
}

fn set_phase(st: PatchReview&, phase: PatchPhase, rm: bool, err_msg: const u8[:] = "") {
    if phase == PatchPhase.Thinking {
        st.hunks.resize(0, Hunk {});
        st.generation += 1;
    } else if st.phase == phase && (phase != PatchPhase.Error || st.error_msg == err_msg) {
        return;
    }
    let was_gen = st.phase == PatchPhase.Thinking || st.phase == PatchPhase.Streaming;
    let is_gen = phase == PatchPhase.Thinking || phase == PatchPhase.Streaming;
    if !was_gen || !is_gen {
        st.phase_clock.restart(rm);
    }
    st.phase = phase;
    st.error_msg.resize(0);
    if phase == PatchPhase.Error && err_msg.len > 0 {
        var n = min(err_msg.len, 160);
        while n > 0 && n < err_msg.len && (err_msg[n] & 0xc0) == 0x80 { n -= 1; }
        if n > 0 { st.error_msg.append(err_msg[0..n]); }
    }
}

fn ordered_hunks(st: const PatchReview&, out: i64[12]&) -> i64 {
    let n = min(12, st.hunks.len);
    var sorted: i64[12] = [0; 12];
    var i: i64 = 0;
    while i < n { sorted[i] = i; i += 1; }
    if !st.has_original {
        var k: i64 = 0;
        while k < n { out[k] = sorted[k]; k += 1; }
        return n;
    }
    // Stable insertion sort by hunk.line ascending
    var si: i64 = 1;
    while si < n {
        let key_idx = sorted[si];
        let key_line = st.hunks[key_idx].line;
        var sj = si;
        while sj > 0 && st.hunks[sorted[sj - 1]].line > key_line {
            sorted[sj] = sorted[sj - 1];
            sj -= 1;
        }
        sorted[sj] = key_idx;
        si += 1;
    }
    var end: i64 = 0;
    var has_last = false;
    var last_start: i64 = 0;
    var kept: i64 = 0;
    var oi: i64 = 0;
    while oi < n {
        let idx = sorted[oi];
        let h = st.hunks[idx];
        if h.line > 0 {
            let start = h.line - 1;
            let next = start + h.before.len;
            if !(start < end || (has_last && last_start == start) || next > st.original.len) {
                end = next;
                has_last = true;
                last_start = start;
                out[kept] = idx;
                kept += 1;
            }
        }
        oi += 1;
    }
    kept
}

fn resolved_code(st: const PatchReview&) -> u8[..4096], bool {
    var out: u8[..4096] = [];
    if !st.has_original {
        return out, false;
    }
    let nl: const u8[:] = if st.crlf { "\r\n" } else { "\n" };
    var order: i64[12] = [0; 12];
    let ord_n = ordered_hunks(st, order);
    var first = true;
    var at: i64 = 0;
    var oi: i64 = 0;
    while oi < ord_n {
        let h = st.hunks[order[oi]];
        let start = h.line - 1;
        if h.decision == Decision.Accepted {
            var li = at;
            while li < start && li < st.original.len {
                if !first && out.len + nl.len <= 4096 { out.append(nl); }
                first = false;
                let s = st.original[li].text;
                if out.len + s.len <= 4096 { out.append(s); }
                li += 1;
            }
            var ai: i64 = 0;
            while ai < h.after.len {
                if !first && out.len + nl.len <= 4096 { out.append(nl); }
                first = false;
                let s = h.after[ai].text;
                if out.len + s.len <= 4096 { out.append(s); }
                ai += 1;
            }
            at = start + h.before.len;
        }
        oi += 1;
    }
    var tail = at;
    while tail < st.original.len {
        if !first && out.len + nl.len <= 4096 { out.append(nl); }
        first = false;
        let s = st.original[tail].text;
        if out.len + s.len <= 4096 { out.append(s); }
        tail += 1;
    }
    return out, true;
}

fn decide(st: PatchReview&, ui: kui_ui::Ui&, at: i64, decision: Decision) -> bool {
    if st.phase != PatchPhase.Ready {
        return false;
    }
    var order: i64[12] = [0; 12];
    let ord_n = ordered_hunks(st, order);
    var changed: i64[..12] = [];
    var oi: i64 = 0;
    while oi < ord_n {
        let idx = order[oi];
        if st.hunks[idx].decision == Decision.Pending && (at < 0 || at == idx) {
            st.hunks[idx].decision = decision;
            changed.push(idx);
        }
        oi += 1;
    }
    if changed.len == 0 {
        return false;
    }

    // Focus progression: move to next pending hunk's Accept button (wrapping), else back to patch-code
    let base = kui_ui::eid_hash(st.id_str);
    let acc_ns = kui_ui::eid_child(base, "patch-accept");
    let code_id = kui_ui::eid_child(base, "patch-code");
    var offset: i64 = 0;
    if at >= 0 {
        var fi: i64 = 0;
        while fi < ord_n {
            if order[fi] == at {
                offset = fi + 1;
                break;
            }
            fi += 1;
        }
    }
    var next_focus = code_id;
    var step: i64 = 0;
    while step < ord_n {
        let pos = (offset + step) % ord_n;
        let idx = order[pos];
        if st.hunks[idx].decision == Decision.Pending {
            next_focus = kui_ui::eid_index(acc_ns, idx);
            break;
        }
        step += 1;
    }
    ui.set_focus(next_focus, ui.click_from_keyboard);
    st.last_event = PatchEvent { active: true, hunks: changed, decision: decision };
    true
}

fn scroll_code(st: PatchReview&, delta: f32) -> bool {
    let next = kui_ui::clampf(st.code_x + delta, 0.0, st.max_code_x);
    if abs(st.code_x - next) < 0.01 {
        return false;
    }
    st.code_x = next;
    true
}

fn int_to_str(v: i64) -> u8[..24] {
    var b: u8[..24] = [];
    format(b, v);
    b
}

fn is_ascii_alpha(b: u8) -> bool {
    (b >= 'a' && b <= 'z') || (b >= 'A' && b <= 'Z')
}

fn is_ascii_digit(b: u8) -> bool {
    b >= '0' && b <= '9'
}

fn is_ident_cont(b: u8) -> bool {
    is_ascii_alpha(b) || is_ascii_digit(b) || b == '_'
}

fn is_rust_keyword(w: const u8[:]) -> bool {
    w == "as" || w == "async" || w == "await" || w == "break" || w == "const"
        || w == "else" || w == "enum" || w == "false" || w == "fn" || w == "for"
        || w == "if" || w == "impl" || w == "in" || w == "let" || w == "match"
        || w == "mod" || w == "move" || w == "mut" || w == "pub" || w == "return"
        || w == "self" || w == "struct" || w == "trait" || w == "true" || w == "type"
        || w == "use" || w == "where" || w == "while"
}

fn lower_ascii(b: u8) -> u8 {
    if b >= 'A' && b <= 'Z' { return b + 32; }
    b
}

fn contains_ci(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    if needle.len > hay.len { return false; }
    var i: i64 = 0;
    while i <= hay.len - needle.len {
        var ok = true;
        var j: i64 = 0;
        while j < needle.len {
            if lower_ascii(hay[i + j]) != lower_ascii(needle[j]) { ok = false; break; }
            j += 1;
        }
        if ok { return true; }
        i += 1;
    }
    false
}

fn lookup_brand(name: const u8[:]) -> kui::BrandMark, bool {
    if contains_ci(name, "claude") || contains_ci(name, "anthropic") { return kui::BrandMark.Claude, true; }
    if contains_ci(name, "gpt") || contains_ci(name, "openai") { return kui::BrandMark.OpenAi, true; }
    if contains_ci(name, "gemini") || contains_ci(name, "google") { return kui::BrandMark.Gemini, true; }
    if contains_ci(name, "mistral") { return kui::BrandMark.Mistral, true; }
    if contains_ci(name, "deepseek") { return kui::BrandMark.DeepSeek, true; }
    if contains_ci(name, "qwen") { return kui::BrandMark.Qwen, true; }
    if contains_ci(name, "kense") { return kui::BrandMark.Kense, true; }
    return kui::BrandMark.Kense, false;
}

fn syntax_color(kind: Syntax, dark: bool, p: kui::Paint) -> kgpui::Hsla {
    match kind {
        Keyword => kui_ui::rgb(if dark { 0xc7a3f0 } else { 0x7548a0 }),
        Literal => kui_ui::rgb(if dark { 0xb5d99c } else { 0x6d6820 }),
        Number => kui_ui::rgb(if dark { 0x98c6ed } else { 0x1b6294 }),
        Comment => p.faint,
        Plain => p.ink,
    }
}

fn highlighted_code(ui: kui_ui::Ui&, text: const u8[:], fs: f32, dark: bool, p: kui::Paint) -> kui_ui::El {
    var line_row = kui_ui::div(ui)
        .flex_row()
        .items_center()
        .gap(0.0);
    if text.len == 0 {
        return line_row.child(kui_ui::text_el(ui, " ").font_mono().text_size(fs).line_height(LINE_HEIGHT).text_color(p.ink).whitespace_nowrap());
    }
    var plain_start: i64 = 0;
    var i: i64 = 0;
    let n = text.len;
    while i < n {
        let ch = text[i];
        var tok_kind = Syntax.Plain;
        var tok_end = i;
        if ch == '/' && i + 1 < n && text[i + 1] == '/' {
            tok_kind = Syntax.Comment;
            tok_end = n;
        } else if ch == '"' {
            tok_kind = Syntax.Literal;
            tok_end = i + 1;
            var esc = false;
            while tok_end < n {
                let c = text[tok_end];
                tok_end += 1;
                if c == '"' && !esc { break; }
                esc = c == '\\' && !esc;
            }
        } else if is_ascii_digit(ch) {
            tok_kind = Syntax.Number;
            tok_end = i + 1;
            while tok_end < n && is_ident_cont(text[tok_end]) { tok_end += 1; }
        } else if is_ascii_alpha(ch) || ch == '_' {
            tok_end = i + 1;
            while tok_end < n && is_ident_cont(text[tok_end]) { tok_end += 1; }
            if is_rust_keyword(text[i..tok_end]) {
                tok_kind = Syntax.Keyword;
            } else {
                i = tok_end;
                continue;
            }
        } else {
            let _, nxt = kui_ui::utf8_next(text, i);
            i = if nxt > i { nxt } else { i + 1 };
            continue;
        }

        if tok_kind != Syntax.Plain {
            if i > plain_start {
                line_row = line_row.child(
                    kui_ui::text_el(ui, text[plain_start..i])
                        .font_mono().text_size(fs).line_height(LINE_HEIGHT).text_color(p.ink).whitespace_nowrap()
                );
            }
            line_row = line_row.child(
                kui_ui::text_el(ui, text[i..tok_end])
                    .font_mono().text_size(fs).line_height(LINE_HEIGHT).text_color(syntax_color(tok_kind, dark, p)).whitespace_nowrap()
            );
            plain_start = tok_end;
            i = tok_end;
        }
    }
    if plain_start < n {
        line_row = line_row.child(
            kui_ui::text_el(ui, text[plain_start..n])
                .font_mono().text_size(fs).line_height(LINE_HEIGHT).text_color(p.ink).whitespace_nowrap()
        );
    }
    line_row
}

fn code_row(
    ui: kui_ui::Ui&,
    line_num: i64, // <= 0 for omitted
    text: const u8[:],
    kind: LineKind,
    strength: f32,
    p: kui::Paint,
    narrow: bool,
    scroll_x: f32,
    dark: bool,
) -> kui_ui::El {
    let mark = match kind {
        Context => " ",
        Removed => "−",
        Added => "+",
    };
    let accent = match kind {
        Context => p.ink,
        Removed => p.danger,
        Added => p.success,
    };
    let num_str: u8[..24] = if line_num > 0 { int_to_str(line_num) } else { [] };
    let fs: f32 = if narrow { 12.0 } else { 13.0 };

    var row = kui_ui::div(ui)
        .w_full()
        .h(LINE_HEIGHT)
        .flex_none()
        .flex_row()
        .items_center()
        .gap(0.0);
    if strength > 0.001 {
        row = row.bg(accent.opacity(0.10 * strength));
    }
    row
        .child(
            kui_ui::div(ui)
                .w(if narrow { 23.0 } else { 31.0 })
                .flex_none()
                .pr(5.0)
                .flex_row()
                .justify_end()
                .child(kui_ui::text_el(ui, num_str).font_mono().text_size(fs).line_height(LINE_HEIGHT).text_color(p.faint).whitespace_nowrap())
        )
        .child(
            kui_ui::div(ui)
                .w(16.0)
                .flex_none()
                .flex_row()
                .justify_center()
                .child(kui_ui::text_el(ui, mark).font_mono().text_size(fs).line_height(LINE_HEIGHT).text_color(accent.opacity(strength)).whitespace_nowrap())
        )
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w(0.0)
                .h_full()
                .overflow_hidden()
                .flex_row()
                .items_center()
                .child(
                    kui_ui::div(ui)
                        .relative()
                        .left(-scroll_x)
                        .flex_none()
                        .child(highlighted_code(ui, text, fs, dark, p))
                )
        )
}

fn render(st: PatchReview&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let radius = kui::surface_radius();
    let base = kui_ui::eid_hash(st.id_str);
    let code_id = kui_ui::eid_child(base, "patch-code");
    let status_id = kui_ui::eid_child(base, "patch-status");
    let rej_all_id = kui_ui::eid_child(base, "reject-all");
    let acc_all_id = kui_ui::eid_child(base, "accept-all");
    let ctrl_id = kui_ui::eid_child(base, "patch-ctrl");
    let rej_ns = kui_ui::eid_child(base, "patch-reject");
    let acc_ns = kui_ui::eid_child(base, "patch-accept");

    st.last_event = PatchEvent {};
    st.last_control = PatchControlEvent.None;

    let measured = ui.bounds_of(base).size.width;
    let width = if measured > 1.0 { measured } else { min(ui.viewport_w, 720.0) };
    let narrow = width < 440.0;
    let dark = ui.dark_mode;

    // 1. Compute widest code line for horizontal scrolling
    var max_chars: i64 = 0;
    var oi0: i64 = 0;
    while oi0 < st.original.len {
        let c = st.original[oi0].text.len;
        if c > max_chars { max_chars = c; }
        oi0 += 1;
    }
    var hi0: i64 = 0;
    while hi0 < st.hunks.len {
        var bi: i64 = 0;
        while bi < st.hunks[hi0].before.len {
            if st.hunks[hi0].before[bi].text.len > max_chars { max_chars = st.hunks[hi0].before[bi].text.len; }
            bi += 1;
        }
        var ai: i64 = 0;
        while ai < st.hunks[hi0].after.len {
            if st.hunks[hi0].after[ai].text.len > max_chars { max_chars = st.hunks[hi0].after[ai].text.len; }
            ai += 1;
        }
        hi0 += 1;
    }
    let char_w: f32 = if narrow { 7.4 } else { 8.0 };
    st.max_code_x = max(0.0, max_chars * char_w + 48.0 - width);
    st.code_x = kui_ui::clampf(st.code_x, 0.0, st.max_code_x);

    // 2. Keyboard shortcuts (Ctrl/Cmd+Return Accept all, Ctrl/Cmd+Backspace Reject all, Left/Right scroll)
    var ei: i64 = 0;
    while ei < ui.events.len {
        let item = ui.events[ei];
        if item.kind == kui_ui::UiEventKind.KeyDown {
            let kn = ui.event_key_name(item);
            if item.ctrl || item.meta {
                if kn == "Return" || kn == "Enter" {
                    let _ = st.decide(ui, -1, Decision.Accepted);
                } else if kn == "Backspace" {
                    let _ = st.decide(ui, -1, Decision.Rejected);
                }
            } else if ui.is_focused(code_id) {
                if kn == "Left" {
                    let _ = st.scroll_code(-36.0);
                } else if kn == "Right" {
                    let _ = st.scroll_code(36.0);
                }
            }
        } else if item.kind == kui_ui::UiEventKind.MouseWheel && !item.ctrl && !item.meta {
            let code_b = ui.bounds_of(code_id);
            if code_b.size.width > 1.0 && code_b.contains(ui.mouse_pos) && abs(item.dx) > abs(item.dy) {
                let _ = st.scroll_code(-item.dx * LINE_HEIGHT);
            }
        }
        ei += 1;
    }

    // 3. Button clicks (per-hunk, Reject all, Accept all, Stop/Retry/Regenerate)
    var order: i64[12] = [0; 12];
    let ord_n = ordered_hunks(st, order);

    if st.phase == PatchPhase.Ready {
        var ci: i64 = 0;
        while ci < ord_n {
            let hidx = order[ci];
            if ui.was_clicked(kui_ui::eid_index(rej_ns, hidx)) {
                let _ = st.decide(ui, hidx, Decision.Rejected);
            } else if ui.was_clicked(kui_ui::eid_index(acc_ns, hidx)) {
                let _ = st.decide(ui, hidx, Decision.Accepted);
            }
            ci += 1;
        }
        if ui.was_clicked(rej_all_id) {
            let _ = st.decide(ui, -1, Decision.Rejected);
        } else if ui.was_clicked(acc_all_id) {
            let _ = st.decide(ui, -1, Decision.Accepted);
        }
    }

    if st.interactive && ui.was_clicked(ctrl_id) {
        ui.set_focus(code_id, ui.click_from_keyboard);
        st.last_control = match st.phase {
            Thinking => PatchControlEvent.Stop,
            Streaming => PatchControlEvent.Stop,
            Error => PatchControlEvent.Retry,
            Ready => PatchControlEvent.Regenerate,
        };
    }

    // 4. Recompute counts after decisions
    var pending: i64 = 0;
    var accepted = false;
    var plus_n: i64 = 0;
    var minus_n: i64 = 0;
    var ki: i64 = 0;
    while ki < ord_n {
        let h = st.hunks[order[ki]];
        if h.decision == Decision.Pending { pending += 1; }
        if h.decision == Decision.Accepted { accepted = true; }
        if h.decision != Decision.Rejected {
            plus_n += h.after.len;
            minus_n += h.before.len;
        }
        ki += 1;
    }

    let writing = st.phase == PatchPhase.Streaming;
    let generating = st.phase == PatchPhase.Thinking || st.phase == PatchPhase.Streaming;
    let ready = st.phase == PatchPhase.Ready;
    let gen_ns = kui_ui::eid_index(kui_ui::eid_child(base, "gen"), st.generation as i64);

    // 5. Render scrollable code viewport (id("patch-code"), Role.Region, max_h(code_height), overflow_y_scroll)
    var body = kui_ui::div(ui)
        .id_u64(code_id)
        .role(kgpui::Role.Region)
        .aria_label(st.file)
        .tab_index(0)
        .w_full()
        .max_h(st.code_height)
        .overflow_y_scroll()
        .flex_col()
        .gap(0.0)
        .focus_ring(p.focus);

    var anim_active = false;
    var at: i64 = 0;
    var display_line: i64 = 1;
    var oi: i64 = 0;
    while oi < ord_n {
        let hidx = order[oi];
        let h = st.hunks[hidx];

        if st.has_original {
            let start = h.line - 1;
            var li = at;
            while li < start && li < st.original.len {
                body = body.child(code_row(ui, display_line, st.original[li].text, LineKind.Context, 0.0, p, narrow, st.code_x, dark));
                display_line += 1;
                li += 1;
            }
            at = start + h.before.len;
        } else {
            display_line = h.line;
        }

        let base_ln = display_line;
        let settled = h.decision != Decision.Pending;
        let h_ns = kui_ui::eid_index(gen_ns, hidx);

        var part = kui_ui::div(ui).w_full().flex_col().gap(0.0);

        // Old block (before) + New block (after), each wrapped in measured-height 0.26s Fold
        var pass: i64 = 0;
        while pass < 2 {
            let is_old = pass == 0;
            let line_cnt = if is_old { h.before.len } else { h.after.len };
            let visible = if is_old { h.decision != Decision.Accepted } else { h.decision != Decision.Rejected };
            let fid = kui_ui::eid_child(h_ns, if is_old { "old" } else { "new" });
            let fbid = kui_ui::eid_child(fid, "body");
            let est_h = line_cnt * LINE_HEIGHT;
            var fold_a: f32 = if visible { 1.0 } else { 0.0 };
            var saved_h = max(LINE_HEIGHT, est_h);
            let fb = ui.bounds_of(fbid);
            {
                let fs .= ui.state_of(fid);
                if !fs.initialized {
                    fs.initialized = true;
                    fs.primary_slide.reset(fold_a);
                    fs.float_val = saved_h;
                }
                if fb.size.height > 1.0 { fs.float_val = fb.size.height; }
                saved_h = max(1.0, fs.float_val);
                fs.primary_slide.duration(if visible { 1.0 } else { 0.0 }, 0.26, rm);
                let fv, fa = fs.primary_slide.value(rm);
                fold_a = kui_ui::clamp01(fv);
                if fa { anim_active = true; }
            }

            if line_cnt > 0 && (visible || fold_a > 0.001) {
                let kept = if is_old { h.decision == Decision.Rejected } else { h.decision == Decision.Accepted };
                let lkind = if kept { LineKind.Context } else if is_old { LineKind.Removed } else { LineKind.Added };
                let str_v: f32 = if kept { 0.0 } else { 1.0 };

                var lines_col = kui_ui::div(ui).id_u64(fbid).w_full().flex_none().flex_col().gap(0.0);
                var ni: i64 = 0;
                while ni < line_cnt {
                    let show_ln: i64 = if is_old && !kept && st.has_original { 0 } else { base_ln + ni };
                    let txt: const u8[:] = if is_old {
                        if st.has_original && (at - h.before.len + ni) >= 0 && (at - h.before.len + ni) < st.original.len {
                            st.original[at - h.before.len + ni].text
                        } else {
                            h.before[ni].text
                        }
                    } else {
                        h.after[ni].text
                    };
                    let row_el = code_row(ui, show_ln, txt, lkind, str_v, p, narrow, st.code_x, dark);

                    if writing && !is_old && !rm {
                        let lanim_id = kui_ui::eid_index(fid, ni);
                        var lt: f32 = 1.0;
                        {
                            let ls .= ui.state_of(lanim_id);
                            if !ls.initialized {
                                ls.initialized = true;
                                ls.clock.restart(rm);
                            }
                            let dt, lact = ls.clock.time(0.12, rm);
                            lt = kui_ui::clamp01(dt / 0.12);
                            if lact { anim_active = true; }
                        }
                        lines_col = lines_col.child(
                            kui_ui::div(ui)
                                .w_full()
                                .h(LINE_HEIGHT * kui_ui::ease(lt))
                                .overflow_hidden()
                                .opacity(lt)
                                .child(row_el)
                        );
                    } else {
                        lines_col = lines_col.child(row_el);
                    }
                    ni += 1;
                }

                var shell = kui_ui::div(ui).w_full().flex_none().opacity(fold_a).child(lines_col);
                if fold_a < 0.999 {
                    shell = shell.h(saved_h * fold_a).overflow_hidden();
                }
                part = part.child(shell);
            }
            pass += 1;
        }

        // Hunk action toolbar Fold (0.26s closing / 0.24s opening, estimate 34)
        let act_open = ready && !settled;
        let afid = kui_ui::eid_child(h_ns, "actions");
        let afbid = kui_ui::eid_child(afid, "body");
        var act_a: f32 = if act_open { 1.0 } else { 0.0 };
        var act_h: f32 = 34.0;
        let afb = ui.bounds_of(afbid);
        {
            let afs .= ui.state_of(afid);
            if !afs.initialized {
                afs.initialized = true;
                afs.primary_slide.reset(act_a);
                afs.float_val = 34.0;
            }
            if afb.size.height > 1.0 { afs.float_val = afb.size.height; }
            act_h = max(1.0, afs.float_val);
            afs.primary_slide.duration(if act_open { 1.0 } else { 0.0 }, if settled { 0.26 } else { 0.24 }, rm);
            let av, aa = afs.primary_slide.value(rm);
            act_a = kui_ui::clamp01(av);
            if aa { anim_active = true; }
        }
        if act_open || act_a > 0.001 {
            var toolbar = kui_ui::div(ui)
                .id_u64(afbid)
                .w_full()
                .flex_none()
                .min_h(34.0)
                .px_pad(4.0)
                .flex_row()
                .items_center()
                .justify_end()
                .gap(3.0);
            if act_open {
                let rej_lbl = kui::tr(ui, "Reject", "拒绝");
                let acc_lbl = kui::tr(ui, "Accept", "接受");
                let at_line_str = kui::tr(ui, "change at line", "变更行");
                let ln_txt = int_to_str(h.line);
                toolbar = toolbar
                    .child(
                        kui::ops_action(ui, kui_ui::eid_index(rej_ns, hidx), str(rej_lbl, " ", at_line_str, " ", ln_txt), false)
                            .h(28.0).px_pad(8.0)
                            .child(kui_ui::text_el(ui, rej_lbl).text_size(12.0).text_color(p.ink).whitespace_nowrap())
                    )
                    .child(
                        kui::ops_action(ui, kui_ui::eid_index(acc_ns, hidx), str(acc_lbl, " ", at_line_str, " ", ln_txt), false)
                            .h(28.0).px_pad(8.0)
                            .child(kui_ui::text_el(ui, acc_lbl).text_size(12.0).text_color(p.ink).whitespace_nowrap())
                    );
            }
            var act_shell = kui_ui::div(ui).w_full().flex_none().opacity(act_a).child(toolbar);
            if act_a < 0.999 {
                act_shell = act_shell.h(act_h * act_a).overflow_hidden();
            }
            part = part.child(act_shell);
        }

        body = body.child(part);
        display_line += if h.decision == Decision.Rejected { h.before.len } else { h.after.len };
        oi += 1;
    }

    if st.has_original {
        var tail = at;
        while tail < st.original.len {
            body = body.child(code_row(ui, display_line, st.original[tail].text, LineKind.Context, 0.0, p, narrow, st.code_x, dark));
            display_line += 1;
            tail += 1;
        }
    }

    // 6. Status message & pulsing spinner (static Glyph.Spinner under rm)
    var status_buf: u8[..160] = [];
    var status_c = p.secondary;
    var status_g = kui::Glyph.Edit;
    match st.phase {
        Thinking => {
            status_buf.append(kui::tr(ui, "Reading", "正在读取"));
            status_buf.append(" ");
            status_buf.append(st.file);
            status_g = kui::Glyph.Spinner;
        },
        Streaming => {
            status_buf.append(kui::tr(ui, "Writing changes", "正在写入改动"));
            status_g = kui::Glyph.Spinner;
        },
        Error => {
            if st.error_msg.len > 0 {
                status_buf.append(st.error_msg);
            } else {
                status_buf.append(kui::tr(ui, "The model timed out. The original code is intact.", "模型响应超时，原始代码保持不变。"));
            }
            status_c = p.danger;
            status_g = kui::Glyph.Alert;
        },
        Ready => {
            if pending > 0 {
                status_buf.append(int_to_str(pending));
                status_buf.append(" ");
                status_buf.append(kui::tr(ui, "changes to review", "项改动待审阅"));
                status_g = kui::Glyph.Edit;
            } else if ord_n == 0 {
                status_buf.append(kui::tr(ui, "No changes needed", "无需修改"));
                status_g = kui::Glyph.Check;
            } else if accepted {
                status_buf.append(kui::tr(ui, "Changes accepted", "已接受改动"));
                status_c = p.success;
                status_g = kui::Glyph.Check;
            } else {
                status_buf.append(kui::tr(ui, "Changes rejected", "已拒绝改动"));
                status_g = kui::Glyph.Close;
            }
        },
    }

    let status_icon = if generating && !rm {
        let secs = st.phase_clock.age(rm);
        anim_active = true;
        let pulse = 0.62 + 0.38 * abs(sin(secs * 4.0));
        kui::glyph_spinner(ui, 14.0, secs, status_c.opacity(pulse))
    } else {
        kui::glyph_icon(ui, status_g, 14.0, status_c)
    };

    if anim_active { ui.request_animation_frame(); }

    let status_row = kui_ui::div(ui)
        .flex_1()
        .min_w(0.0)
        .flex_row()
        .items_center()
        .gap(6.0)
        .child(status_icon)
        .child(
            kui_ui::text_el(ui, status_buf)
                .id_u64(status_id)
                .role(kgpui::Role.Status)
                .text_size(12.0)
                .line_height(17.0)
                .text_color(status_c)
        );

    var footer = kui_ui::div(ui)
        .w_full()
        .flex_wrap()
        .justify_between()
        .gap(6.0);
    if narrow {
        footer = footer.flex_col().items_start();
    } else {
        footer = footer.flex_row().items_center();
    }
    footer = footer.child(status_row);

    if ready && pending > 0 {
        footer = footer.child(
            kui_ui::div(ui)
                .flex_row()
                .flex_wrap()
                .items_center()
                .gap(4.0)
                .flex_none()
                .child(kui::ops_text_action(ui, rej_all_id, kui::tr(ui, "Reject all", "全部拒绝"), false))
                .child(kui::ops_text_action(ui, acc_all_id, kui::tr(ui, "Accept all", "全部接受"), true))
        );
    } else if st.interactive {
        let ctrl_lbl = match st.phase {
            Thinking => kui::tr(ui, "Stop", "停止"),
            Streaming => kui::tr(ui, "Stop", "停止"),
            Error => kui::tr(ui, "Retry", "重试"),
            Ready => kui::tr(ui, "Regenerate", "重新生成"),
        };
        footer = footer.child(
            kui::ops_text_action(ui, ctrl_id, ctrl_lbl, false)
                .border_1()
                .border_color(p.line)
        );
    }

    // 7. Header (only shows brand_mark & model note when st.model.len > 0!)
    var head_col = kui_ui::div(ui)
        .flex_1()
        .min_w(0.0)
        .flex_col()
        .gap(2.0)
        .child(kui::ops_title(ui, st.summary));
    var top_head = kui_ui::div(ui).w_full().pl(4.0).flex_row().items_start().gap(8.0);
    if st.model.len > 0 {
        let mbm, has_mbm = lookup_brand(st.model);
        if has_mbm {
            top_head = top_head.child(kui::brand_mark_el(ui, mbm, 16.0, p.ink));
        }
        head_col = head_col.child(kui::ops_note(ui, st.model));
    }
    top_head = top_head.child(head_col);

    // 8. File header bar (px(8), min_h(34), regular 12px filename & +N/-N)
    var plus_buf: u8[..16] = [];
    plus_buf.append("+");
    plus_buf.append(int_to_str(plus_n));
    var minus_buf: u8[..16] = [];
    minus_buf.append("−");
    minus_buf.append(int_to_str(minus_n));

    let code_box = kui_ui::div(ui)
        .w_full()
        .rounded(radius)
        .border_1()
        .border_color(p.line)
        .overflow_hidden()
        .flex_col()
        .gap(0.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .min_h(34.0)
                .px_pad(8.0)
                .border_b_1()
                .border_color(p.line)
                .flex_row()
                .items_center()
                .justify_between()
                .gap(8.0)
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w(0.0)
                        .flex_row()
                        .items_center()
                        .gap(6.0)
                        .child(kui::glyph_icon(ui, kui::Glyph.FileText, 14.0, p.secondary))
                        .child(kui_ui::text_el(ui, st.file).text_size(12.0).text_color(p.ink).truncate())
                )
                .child(
                    kui_ui::div(ui)
                        .flex_none()
                        .flex_row()
                        .items_center()
                        .gap(9.0)
                        .child(kui_ui::text_el(ui, plus_buf).text_size(12.0).text_color(if plus_n == 0 { p.faint } else { p.success }).whitespace_nowrap())
                        .child(kui_ui::text_el(ui, minus_buf).text_size(12.0).text_color(if minus_n == 0 { p.faint } else { p.danger }).whitespace_nowrap())
                )
        )
        .child(body);

    kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(str(kui::tr(ui, "Code suggestion", "代码改动审阅"), ": ", st.summary))
        .w_full()
        .max_w(720.0)
        .p(if narrow { 9.0 } else { 12.0 })
        .rounded(radius)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(9.0)
        .child(top_head)
        .child(code_box)
        .child(footer)
}

// --- Session-Isolated Preview Demo (previews[16] + begin_demo) matching patch_demo.rs ---

const DEMO_ORIGINAL: const u8[:] = "use std::time::Duration;\nuse crate::billing::{Invoice, Request, send};\n\npub async fn fetch_invoice(request: Request) -> Result<Invoice> {\n    let response = send(request).await?;\n    response.body()\n}";

fn demo_hunks() -> Hunk[3] {
    let b0: (const u8[:])[0] = [];
    let a0: (const u8[:])[4] = [
        "use crate::time::sleep;",
        "",
        "const MAX_ATTEMPTS: usize = 4;",
        "const RETRY_DELAY_MS: u64 = 250;",
    ];
    let b1: (const u8[:])[1] = ["    let response = send(request).await?;"];
    let a1: (const u8[:])[6] = [
        "    let mut response = send(request.clone()).await?;",
        "    for attempt in 1..MAX_ATTEMPTS {",
        "        if !response.is_retryable() { break; }",
        "        sleep(Duration::from_millis(RETRY_DELAY_MS << (attempt - 1))).await;",
        "        response = send(request.clone()).await?;",
        "    }",
    ];
    let b2: (const u8[:])[1] = ["    response.body()"];
    let a2: (const u8[:])[1] = ["    response.ensure_success()?.body()"];
    [
        hunk_make(3, b0, a0),
        hunk_make(5, b1, a1),
        hunk_make(6, b2, a2),
    ]
}

struct PatchDemoState {
    review: PatchReview = PatchReview {},
    scenario: i64 = 0, // 0=Suggestion, 1=No changes, 2=Error
    running: bool = false,
    started_at: f64 = 0.0,
    completed: i64 = 0,
}

var demo_previews: PatchDemoState[16] = [PatchDemoState {}; 16];

let DEMO_KEYS: (const u8[:])[16] = [
    "demo:code-suggestion:0", "demo:code-suggestion:1", "demo:code-suggestion:2", "demo:code-suggestion:3",
    "demo:code-suggestion:4", "demo:code-suggestion:5", "demo:code-suggestion:6", "demo:code-suggestion:7",
    "demo:code-suggestion:8", "demo:code-suggestion:9", "demo:code-suggestion:10", "demo:code-suggestion:11",
    "demo:code-suggestion:12", "demo:code-suggestion:13", "demo:code-suggestion:14", "demo:code-suggestion:15",
];

fn start_demo_stream(ds: PatchDemoState&, ui: kui_ui::Ui&, rm: bool) {
    ds.scenario = 0;
    ds.completed = 0;
    ds.review.set_phase(PatchPhase.Thinking, rm);
    if rm {
        let full = demo_hunks();
        ds.review.hunks.resize(3, Hunk {});
        ds.review.hunks[0] = full[0];
        ds.review.hunks[1] = full[1];
        ds.review.hunks[2] = full[2];
        ds.completed = 3;
        ds.running = false;
        ds.review.set_phase(PatchPhase.Ready, rm);
    } else {
        ds.running = true;
        ds.started_at = kui_ui::now_secs();
        ui.request_animation_frame();
    }
}

fn step_demo_stream(ds: PatchDemoState&, ui: kui_ui::Ui&, rm: bool) {
    if !ds.running { return; }
    let full = demo_hunks();
    if rm {
        ds.review.hunks.resize(3, Hunk {});
        ds.review.hunks[0] = full[0];
        ds.review.hunks[1] = full[1];
        ds.review.hunks[2] = full[2];
        ds.completed = 3;
        ds.running = false;
        ds.review.set_phase(PatchPhase.Ready, rm);
        return;
    }
    let elapsed = max(0.0, (kui_ui::now_secs() - ds.started_at) as f32);
    if elapsed < 0.800 {
        ds.review.set_phase(PatchPhase.Thinking, rm);
        ui.request_animation_frame();
        return;
    }
    ds.review.set_phase(PatchPhase.Streaming, rm);
    // Exact patch_demo.rs schedule: 800ms thinking, then per hunk: 38ms per added line + 120ms pause
    var t = elapsed - 0.800;
    var built_hunks: i64 = 0;
    var comp: i64 = 0;
    ds.review.hunks.resize(0, Hunk {});
    var hi: i64 = 0;
    var finished_all = true;
    while hi < 3 {
        let fh = full[hi];
        let total_lines = fh.after.len;
        let lines_due = min(total_lines, max(0, floor(t / 0.038) as i64));
        var partial = Hunk { line: fh.line, before: fh.before, after: [], decision: Decision.Pending };
        partial.after.resize(lines_due, CodeLine {});
        var li: i64 = 0;
        while li < lines_due {
            partial.after[li] = fh.after[li];
            li += 1;
        }
        ds.review.hunks.resize(built_hunks + 1, Hunk {});
        ds.review.hunks[built_hunks] = partial;
        built_hunks += 1;

        let hunk_stream_dur = (total_lines as f32) * 0.038;
        if t < hunk_stream_dur {
            finished_all = false;
            break;
        }
        comp = hi + 1;
        if t < hunk_stream_dur + 0.120 {
            finished_all = false;
            break;
        }
        t -= hunk_stream_dur + 0.120;
        hi += 1;
    }
    ds.completed = comp;
    if finished_all {
        ds.running = false;
        ds.review.set_phase(PatchPhase.Ready, rm);
    } else {
        ui.request_animation_frame();
    }
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let ds .= demo_previews[slot];
    if ui.begin_demo(DEMO_KEYS[slot]) {
        ds.review = new("code-suggestion", "fetch_invoice.rs")
            .with_model("Claude Sonnet 5.5")
            .with_summary(kui::tr(ui, "Add retry with backoff", "添加退避重试"))
            .with_original(DEMO_ORIGINAL)
            .with_generation_controls(374.0);
        start_demo_stream(ds, ui, rm);
    }
    ds.review.summary = kui::tr(ui, "Add retry with backoff", "添加退避重试");

    let seg_base = kui_ui::eid_hash("demo:code-suggestion:seg");
    let seg_ids: u64[3] = [
        kui_ui::eid_index(seg_base, 0),
        kui_ui::eid_index(seg_base, 1),
        kui_ui::eid_index(seg_base, 2),
    ];

    if ui.was_clicked(seg_ids[0]) {
        start_demo_stream(ds, ui, rm);
    } else if ui.was_clicked(seg_ids[1]) {
        ds.scenario = 1;
        ds.running = false;
        ds.completed = 0;
        ds.review.set_phase(PatchPhase.Thinking, rm);
        ds.review.set_phase(PatchPhase.Ready, rm);
    } else if ui.was_clicked(seg_ids[2]) {
        ds.scenario = 2;
        ds.running = false;
        ds.completed = 0;
        ds.review.set_phase(PatchPhase.Thinking, rm);
        ds.review.set_phase(
            PatchPhase.Error,
            rm,
            kui::tr(ui, "The model timed out. The original code is intact.", "模型响应超时，原始代码保持不变。"),
        );
    }

    step_demo_stream(ds, ui, rm);

    let card = ds.review.render(ui);

    match ds.review.last_control {
        Stop => {
            ds.running = false;
            let keep = max(0, min(ds.completed, ds.review.hunks.len));
            ds.review.hunks.resize(keep, Hunk {});
            ds.review.set_phase(PatchPhase.Ready, rm);
        },
        Retry => start_demo_stream(ds, ui, rm),
        Regenerate => start_demo_stream(ds, ui, rm),
        None => {},
    }

    let seg_labels: const u8[:][3] = [
        kui::tr(ui, "Suggestion", "建议"),
        kui::tr(ui, "No changes", "无改动"),
        kui::tr(ui, "Error", "错误"),
    ];
    var seg = kui_ui::div(ui)
        .p(3.0)
        .rounded(r)
        .bg(p.stage)
        .border_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .gap(3.0);

    var si: i64 = 0;
    while si < 3 {
        let act = ds.scenario == si;
        seg = seg.child(
            kui_ui::div(ui)
                .id_u64(seg_ids[si])
                .role(kgpui::Role.Button)
                .aria_label(seg_labels[si])
                .tab_index(0)
                .h(30.0)
                .px_pad(12.0)
                .flex_none()
                .rounded(r - 2.0)
                .bg(if act { p.panel } else { kgpui::transparent_black() })
                .when(act) { it.border_1().border_color(p.line) }
                .hover_bg(p.hover)
                .flex_row()
                .items_center()
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui_ui::text_el(ui, seg_labels[si]).text_size(12.5).font_medium().text_color(p.ink).whitespace_nowrap())
        );
        si += 1;
    }

    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .gap(12.0)
        .child(seg)
        .child(card)
}
