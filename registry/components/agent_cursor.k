// AgentCursor — Host-driven read-only document & review cursor with floating vector agent
// and collaborator cursors, UTF-8 diff inline highlights, wavy typo underline,
// distance-scaled cursor spring, animated floating review bar, and full ARIA.
// Exact 1:1 pure-K port of KUI registry/src/components/agent_cursor.rs
// and apps/story/src/extra_story/agent_cursor.rs.

namespace kui_agent_cursor;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.draw;
import engine.path;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.init;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;
import primitives.brand_mark;

enum DocBlockKind {
    Title,
    Heading,
    Paragraph,
}

struct DocBlock {
    id: u8[..48] = [],
    kind: DocBlockKind = DocBlockKind.Paragraph,
    text: u8[..384] = [],
}

enum AgentCursorStatus {
    Idle,
    Thinking,
    Editing,
    Review,
    Accepted,
    Reverted,
    Stopped,
    Empty,
    Error,
}

enum AgentCursorEventKind {
    None,
    Run,
    Stop,
    Accept,
    Undo,
}

struct AgentCursorEvent {
    kind: AgentCursorEventKind = AgentCursorEventKind.None,
    ticket: u64 = 0,
}

struct RequestGate {
    serial: u64 = 0,
    has_active: bool = false,
    active: u64 = 0,
}

fn gate_begin(g: RequestGate&) -> u64 {
    g.serial += 1;
    g.has_active = true;
    g.active = g.serial;
    g.serial
}

fn gate_is_active(g: const RequestGate&, ticket: u64) -> bool {
    g.has_active && g.active == ticket
}

fn gate_cancel(g: RequestGate&) -> u64, bool {
    if !g.has_active { return 0, false; }
    let tk = g.active;
    g.has_active = false;
    g.active = 0;
    return tk, true;
}

fn gate_settle(g: RequestGate&, ticket: u64) -> bool {
    if g.has_active && g.active == ticket {
        g.has_active = false;
        g.active = 0;
        return true;
    }
    false
}

// UTF-8 scalar-aware prefix/suffix diff returning byte range (start, end) inside `edited`.
fn changed_text(original: const u8[:], edited: const u8[:]) -> i64, i64 {
    var oi: i64 = 0;
    var ei: i64 = 0;
    while oi < original.len && ei < edited.len {
        let cp_o, nxt_o = kui_ui::utf8_next(original, oi);
        let cp_e, nxt_e = kui_ui::utf8_next(edited, ei);
        if cp_o != cp_e { break; }
        oi = nxt_o;
        ei = nxt_e;
    }
    let prefix = ei;

    // Collect scalar start offsets in original[oi..] and edited[ei..]
    var o_starts: i64[>..] = [];
    var p = oi;
    while p < original.len {
        o_starts.push(p);
        let _, nxt = kui_ui::utf8_next(original, p);
        p = if nxt > p { nxt } else { p + 1 };
    }
    var e_starts: i64[>..] = [];
    p = ei;
    while p < edited.len {
        e_starts.push(p);
        let _, nxt = kui_ui::utf8_next(edited, p);
        p = if nxt > p { nxt } else { p + 1 };
    }

    var ok = o_starts.len;
    var ek = e_starts.len;
    var end_e = edited.len;
    while ok > 0 && ek > 0 {
        let os = o_starts[ok - 1];
        let oe = if ok < o_starts.len { o_starts[ok] } else { original.len };
        let es = e_starts[ek - 1];
        let ee = if ek < e_starts.len { e_starts[ek] } else { edited.len };
        if original[os..oe] != edited[es..ee] { break; }
        end_e = es;
        ok -= 1;
        ek -= 1;
    }
    if prefix >= end_e { return prefix, prefix; }
    return prefix, end_e;
}

struct AgentCursor {
    label: u8[..96] = [],
    agent_name: u8[..48] = [],
    agent_color: kgpui::Hsla = kgpui::Hsla { .. },
    has_collaborator: bool = false,
    collab_name: u8[..48] = [],
    collab_color: kgpui::Hsla = kgpui::Hsla { .. },
    meta: u8[..128] = [],
    blocks: DocBlock[..24] = [],
    original: DocBlock[..24] = [],
    status: AgentCursorStatus = AgentCursorStatus.Idle,
    error: u8[..160] = [],
    gate: RequestGate = RequestGate {},
    visible: bool = true,
    has_target: bool = false,
    target_id: u8[..48] = [],
    selection: bool = false,
    correction: bool = false,
    has_range: bool = false,
    range_start: i64 = 0,
    range_end: i64 = 0,
    selection_motion: kui_ui::Slide = kui_ui::Slide {},
    addition_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    review_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    activity: u8[..96] = [],
    cursor_x: kui_ui::Slide = kui_ui::Slide {},
    cursor_y: kui_ui::Slide = kui_ui::Slide {},
    cur_tx: f32 = 0.0,
    cur_ty: f32 = 0.0,
    cursor_ready: bool = false,
    has_peer_pos: bool = false,
    peer_x: f32 = 0.0,
    peer_y: f32 = 0.0,
    doc_w: f32 = 460.0,
    doc_h: f32 = 340.0,
    last_event: AgentCursorEvent = AgentCursorEvent {},
    // Demo-only driver state
    demo_zh: bool = false,
    demo_fail_scenario: bool = false,
    demo_run_tk: u64 = 0,
    demo_run_at: f64 = 0.0,
    demo_stage: i64 = 0,
}

fn cpy48(dst: u8[..48]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    while i < min(s.len, 48) { dst.push(s[i]); i += 1; }
}
fn cpy96(dst: u8[..96]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    while i < min(s.len, 96) { dst.push(s[i]); i += 1; }
}
fn cpy128(dst: u8[..128]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    while i < min(s.len, 128) { dst.push(s[i]); i += 1; }
}
fn cpy160(dst: u8[..160]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    while i < min(s.len, 160) { dst.push(s[i]); i += 1; }
}
fn cpy384(dst: u8[..384]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    while i < min(s.len, 384) { dst.push(s[i]); i += 1; }
}

fn doc_block_new(id: const u8[:], kind: DocBlockKind, text: const u8[:]) -> DocBlock {
    var b = DocBlock { kind: kind, .. };
    cpy48(b.id, id);
    cpy384(b.text, text);
    b
}

fn copy_blocks(dst: DocBlock[..24]&, src: const DocBlock[:]) {
    let n = min(src.len, 24);
    dst.resize(n, DocBlock {});
    var i: i64 = 0;
    while i < n { dst[i] = src[i]; i += 1; }
}

fn blocks_equal(a: const DocBlock[:], b: const DocBlock[:]) -> bool {
    if a.len != b.len { return false; }
    var i: i64 = 0;
    while i < a.len {
        if a[i].id != b[i].id || a[i].kind != b[i].kind || a[i].text != b[i].text {
            return false;
        }
        i += 1;
    }
    true
}

fn new(label: const u8[:], blocks: const DocBlock[:]) -> AgentCursor {
    var st = AgentCursor {
        agent_color: kui_ui::rgb(0xc47148),
        status: AgentCursorStatus.Idle,
        visible: true,
        selection_motion: kui_ui::slide_new(0.0),
        ..
    };
    cpy96(st.label, label);
    cpy48(st.agent_name, "Agent");
    copy_blocks(st.blocks, blocks);
    copy_blocks(st.original, blocks);
    st
}

fn with_agent(st: AgentCursor, name: const u8[:], color: kgpui::Hsla) -> AgentCursor {
    var out = st;
    cpy48(out.agent_name, name);
    out.agent_color = color;
    out
}

fn with_collaborator(st: AgentCursor, name: const u8[:], color: kgpui::Hsla) -> AgentCursor {
    var out = st;
    out.has_collaborator = true;
    cpy48(out.collab_name, name);
    out.collab_color = color;
    out
}

fn with_meta(st: AgentCursor, meta: const u8[:]) -> AgentCursor {
    var out = st;
    cpy128(out.meta, meta);
    out
}

fn status(st: const AgentCursor&) -> AgentCursorStatus { st.status }
fn set_visible(st: AgentCursor&, visible: bool) { st.visible = visible; }
fn is_visible(st: const AgentCursor&) -> bool { st.visible }

fn set_blocks(st: AgentCursor&, blocks: const DocBlock[:]) -> bool {
    if st.gate.has_active { return false; }
    copy_blocks(st.blocks, blocks);
    copy_blocks(st.original, blocks);
    st.status = AgentCursorStatus.Idle;
    true
}

fn move_to(st: AgentCursor&, tx: f32, ty: f32, rm: bool) {
    if !st.cursor_ready {
        st.cursor_x.reset(tx);
        st.cursor_y.reset(ty);
        st.cur_tx = tx;
        st.cur_ty = ty;
        st.cursor_ready = true;
    } else {
        let dx = tx - st.cur_tx;
        let dy = ty - st.cur_ty;
        let dist = sqrt(dx * dx + dy * dy);
        let dur = max(280.0, min(600.0, 220.0 + 0.7 * dist)) / 1000.0;
        st.cur_tx = tx;
        st.cur_ty = ty;
        st.cursor_x.duration(tx, dur, rm);
        st.cursor_y.duration(ty, dur, rm);
    }
}

fn set_position(st: AgentCursor&, x: f32, y: f32, rm: bool = false) {
    move_to(st, x, y, rm);
}

fn set_position_for(st: AgentCursor&, ticket: u64, x: f32, y: f32, rm: bool = false) -> bool {
    if !gate_is_active(st.gate, ticket) { return false; }
    move_to(st, x, y, rm);
    true
}

fn set_target(st: AgentCursor&, id: const u8[:]) {
    st.has_target = id.len > 0;
    cpy48(st.target_id, id);
    st.selection = false;
    st.correction = false;
    st.has_range = false;
}

fn set_target_for(st: AgentCursor&, ticket: u64, id: const u8[:]) -> bool {
    if !gate_is_active(st.gate, ticket) { return false; }
    set_target(st, id);
    true
}

fn select_target_for(st: AgentCursor&, ticket: u64, id: const u8[:], start: i64 = -1, end: i64 = -1, rm: bool = false) -> bool {
    if !gate_is_active(st.gate, ticket) { return false; }
    st.has_target = id.len > 0;
    cpy48(st.target_id, id);
    st.selection = true;
    st.correction = false;
    if start >= 0 && end >= start {
        st.has_range = true;
        st.range_start = start;
        st.range_end = end;
    } else {
        st.has_range = false;
    }
    st.selection_motion.reset(0.0);
    st.selection_motion.duration(1.0, 0.28, rm);
    true
}

fn mark_correction_for(st: AgentCursor&, ticket: u64, id: const u8[:], start: i64, end: i64) -> bool {
    if !gate_is_active(st.gate, ticket) { return false; }
    st.has_target = id.len > 0;
    cpy48(st.target_id, id);
    st.selection = false;
    st.correction = true;
    st.has_range = start >= 0 && end > start;
    st.range_start = max(0, start);
    st.range_end = max(st.range_start, end);
    true
}

fn set_activity_for(st: AgentCursor&, ticket: u64, text: const u8[:]) -> bool {
    if !gate_is_active(st.gate, ticket) { return false; }
    cpy96(st.activity, text);
    true
}

fn set_status_for(st: AgentCursor&, ticket: u64, s: AgentCursorStatus) -> bool {
    if !gate_is_active(st.gate, ticket) { return false; }
    st.status = s;
    true
}

fn set_blocks_for(st: AgentCursor&, ticket: u64, blocks: const DocBlock[:], rm: bool = false) -> bool {
    if !gate_is_active(st.gate, ticket) { return false; }
    copy_blocks(st.blocks, blocks);
    st.addition_clock.restart(rm);
    true
}

fn run(st: AgentCursor&) -> u64 {
    if st.gate.has_active || st.status == AgentCursorStatus.Review { return 0; }
    copy_blocks(st.original, st.blocks);
    let tk = gate_begin(st.gate);
    st.status = AgentCursorStatus.Thinking;
    st.error.resize(0);
    st.activity.resize(0);
    st.selection = false;
    st.correction = false;
    st.has_range = false;
    st.has_target = false;
    st.target_id.resize(0);
    st.cursor_ready = false;
    st.last_event = AgentCursorEvent { kind: AgentCursorEventKind.Run, ticket: tk };
    tk
}

fn stop(st: AgentCursor&) {
    let tk, ok = gate_cancel(st.gate);
    if ok {
        copy_blocks(st.blocks, st.original);
        st.has_target = false;
        st.target_id.resize(0);
        st.selection = false;
        st.correction = false;
        st.has_range = false;
        st.activity.resize(0);
        st.status = AgentCursorStatus.Stopped;
        st.last_event = AgentCursorEvent { kind: AgentCursorEventKind.Stop, ticket: tk };
    }
}

fn finish(st: AgentCursor&, ticket: u64, blocks: const DocBlock[:], rm: bool = false) -> bool {
    if !gate_settle(st.gate, ticket) { return false; }
    copy_blocks(st.blocks, blocks);
    st.has_target = false;
    st.target_id.resize(0);
    st.selection = false;
    st.correction = false;
    st.has_range = false;
    st.activity.resize(0);
    if blocks_equal(st.blocks, st.original) {
        st.status = AgentCursorStatus.Empty;
    } else {
        st.status = AgentCursorStatus.Review;
        st.review_clock.restart(rm);
    }
    true
}

fn fail(st: AgentCursor&, ticket: u64, error: const u8[:]) -> bool {
    if !gate_settle(st.gate, ticket) { return false; }
    copy_blocks(st.blocks, st.original);
    st.has_target = false;
    st.target_id.resize(0);
    st.selection = false;
    st.correction = false;
    st.has_range = false;
    st.activity.resize(0);
    cpy160(st.error, error);
    st.status = AgentCursorStatus.Error;
    true
}

fn accept(st: AgentCursor&) {
    if st.status != AgentCursorStatus.Review { return; }
    copy_blocks(st.original, st.blocks);
    st.status = AgentCursorStatus.Accepted;
    st.last_event = AgentCursorEvent { kind: AgentCursorEventKind.Accept, ticket: 0 };
}

fn undo(st: AgentCursor&) {
    if st.status != AgentCursorStatus.Review { return; }
    copy_blocks(st.blocks, st.original);
    st.status = AgentCursorStatus.Reverted;
    st.last_event = AgentCursorEvent { kind: AgentCursorEventKind.Undo, ticket: 0 };
}

fn count_changed_blocks(blocks: const DocBlock[:], original: const DocBlock[:]) -> i64 {
    var cnt: i64 = 0;
    var i: i64 = 0;
    while i < blocks.len {
        var found_exact = false;
        var j: i64 = 0;
        while j < original.len {
            if blocks[i].id == original[j].id
                && blocks[i].kind == original[j].kind
                && blocks[i].text == original[j].text {
                found_exact = true;
                break;
            }
            j += 1;
        }
        if !found_exact { cnt += 1; }
        i += 1;
    }
    i = 0;
    while i < original.len {
        var exists = false;
        var j: i64 = 0;
        while j < blocks.len {
            if blocks[j].id == original[i].id { exists = true; break; }
            j += 1;
        }
        if !exists { cnt += 1; }
        i += 1;
    }
    cnt
}

fn match_agent_brand(name: const u8[:]) -> kui::BrandMark, bool {
    var lower: u8[..48] = [];
    var i: i64 = 0;
    while i < name.len && lower.len < 48 {
        let b = name[i];
        if b >= 'A' && b <= 'Z' { lower.push(b + 32); } else { lower.push(b); }
        i += 1;
    }
    if lower == "kense" || lower == "kense assistant" { return kui::BrandMark.Kense, true; }
    if lower == "claude" || (lower.len >= 7 && lower[0..7] == "claude ") { return kui::BrandMark.Claude, true; }
    if lower == "openai" || (lower.len >= 4 && lower[0..4] == "gpt-") { return kui::BrandMark.OpenAi, true; }
    return kui::BrandMark.Kense, false;
}

fn paint_cursor_arrow(ui: kui_ui::Ui&, fill_col: kgpui::Hsla, outline_col: kgpui::Hsla) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    pb.move_to(kui_ui::point(0.5, 0.5));
    pb.line_to(kui_ui::point(3.3, 18.5));
    pb.line_to(kui_ui::point(9.1, 13.0));
    pb.line_to(kui_ui::point(16.5, 11.0));
    pb.close();
    pb.stroke_into(dl, 2.0, outline_col, true);
    pb.fill_into(dl, fill_col);
    kui_ui::canvas_el(ui, 20.0, 20.0, dl.vertices)
}

fn render_floating_cursor(
    ui: kui_ui::Ui&,
    raw_x: f32,
    raw_y: f32,
    label: const u8[:],
    color: kgpui::Hsla,
    doc_w: f32,
    doc_h: f32,
    p: kui::Paint,
    rad: f32,
    id_name: const u8[:],
) -> kui_ui::El {
    let x = max(0.0, min(max(0.0, doc_w - 20.0), raw_x));
    let y = max(0.0, min(max(0.0, doc_h - 44.0), raw_y));
    let flip = x + 96.0 > doc_w;
    var badge = kui_ui::div(ui)
        .absolute()
        .top(18.0)
        .when(flip) { it.right(6.0) }
        .when(!flip) { it.left(12.0) }
        .h(24.0)
        .max_w(88.0)
        .px_pad(8.0)
        .rounded(rad)
        .border_1()
        .border_color(p.line.blend(color.opacity(0.34)))
        .bg(p.panel.blend(color.opacity(0.25)))
        .shadow_sm()
        .flex_row()
        .items_center()
        .child(kui_ui::text_el(ui, label).text_size(12.0).line_height(24.0).text_color(p.ink).whitespace_nowrap().truncate());

    kui_ui::div(ui)
        .id(id_name)
        .absolute()
        .left(x)
        .top(y)
        .z_index(20)
        .child(paint_cursor_arrow(ui, color, p.panel))
        .child(badge)
}

fn avatar_chip(ui: kui_ui::Ui&, name: const u8[:], col: kgpui::Hsla, p: kui::Paint, overlap: bool = false) -> kui_ui::El {
    var ch: u8[..8] = [];
    if name.len > 0 {
        let cp, nxt = kui_ui::utf8_next(name, 0);
        if cp >= 'a' && cp <= 'z' { ch.push((cp - 32) as u8); }
        else {
            var k: i64 = 0;
            while k < min(nxt, 8) { ch.push(name[k]); k += 1; }
        }
    }
    var el = kui_ui::div(ui)
        .size(28.0)
        .rounded_full()
        .border_2()
        .border_color(p.panel)
        .bg(p.panel.blend(col.opacity(0.26)))
        .flex_row()
        .items_center()
        .justify_center()
        .flex_none()
        .child(kui_ui::text_el(ui, ch).text_size(11.0).font_semibold().text_color(p.ink).whitespace_nowrap());
    if overlap { el = el.ml(-7.0); }
    el
}

fn advance_utf8_chars(s: const u8[:], base: i64, end_limit: i64, frac: f32) -> i64 {
    let sub = s[base..end_limit];
    var total_chars: i64 = 0;
    var off: i64 = 0;
    while off < sub.len {
        let _, nxt = kui_ui::utf8_next(sub, off);
        total_chars += 1;
        off = if nxt > off { nxt } else { off + 1 };
    }
    let want = ceil(total_chars * kui_ui::clamp01(frac)) as i64;
    var count: i64 = 0;
    off = 0;
    while off < sub.len && count < want {
        let _, nxt = kui_ui::utf8_next(sub, off);
        count += 1;
        off = if nxt > off { nxt } else { off + 1 };
    }
    base + off
}

fn render_highlighted_text(
    ui: kui_ui::Ui&,
    text: const u8[:],
    h_start: i64,
    h_end: i64,
    is_sel: bool,
    is_corr: bool,
    fade: f32,
    size_px: f32,
    lh_px: f32,
    bold: bool,
    ink: kgpui::Hsla,
    p: kui::Paint,
) -> kui_ui::El {
    let s = max(0, min(text.len, h_start));
    let e_pos = max(s, min(text.len, h_end));
    if s >= e_pos {
        var plain = kui_ui::text_el(ui, text).w_full().text_size(size_px).line_height(lh_px).text_color(p.ink);
        if bold { plain = plain.font_semibold(); }
        return plain;
    }

    // Inline subrange highlight (prefix + highlighted subrange + suffix)
    var row = kui_ui::div(ui).w_full().flex_row().flex_wrap().items_center().gap(0.0);
    if s > 0 {
        var t0 = kui_ui::text_el(ui, text[0..s]).text_size(size_px).line_height(lh_px).text_color(p.ink);
        if bold { t0 = t0.font_semibold(); }
        row = row.child(t0);
    }
    var mid_t = kui_ui::text_el(ui, text[s..e_pos]).text_size(size_px).line_height(lh_px).text_color(p.ink.opacity(max(0.2, fade)));
    if bold { mid_t = mid_t.font_semibold(); }
    var mid_wrap = kui_ui::div(ui).flex_row().items_center().rounded(3.0);
    if is_corr {
        mid_wrap = mid_wrap.border_b_1().border_color(p.danger);
    } else if is_sel {
        mid_wrap = mid_wrap.bg(ink.opacity(0.28));
    } else {
        mid_wrap = mid_wrap.bg(ink.opacity(0.16 * fade));
    }
    row = row.child(mid_wrap.child(mid_t));
    if e_pos < text.len {
        var t2 = kui_ui::text_el(ui, text[e_pos..text.len]).text_size(size_px).line_height(lh_px).text_color(p.ink);
        if bold { t2 = t2.font_semibold(); }
        row = row.child(t2);
    }
    row
}

fn render(st: AgentCursor&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let ink = st.agent_color;
    let active = st.gate.has_active;
    let review = st.status == AgentCursorStatus.Review;

    let run_id = kui_ui::eid_hash("cursor-run");
    let undo_id = kui_ui::eid_hash("cursor-undo");
    let accept_id = kui_ui::eid_hash("cursor-accept");
    let doc_id = kui_ui::eid_hash("cursor-doc");
    let blk_base = kui_ui::eid_hash("cursor-block");

    st.last_event = AgentCursorEvent {};

    // Button actions
    if !review && ui.was_clicked(run_id) {
        if active { stop(st); } else { let _ = run(st); }
    }
    if review && ui.was_clicked(undo_id) {
        undo(st);
    }
    if review && ui.was_clicked(accept_id) {
        accept(st);
    }

    // Measure document bounds for floating cursor clamping & responsive inset
    let doc_b = ui.bounds_of(doc_id);
    if doc_b.size.width > 40.0 {
        st.doc_w = doc_b.size.width;
        st.doc_h = max(120.0, doc_b.size.height);
    } else {
        st.doc_w = min(680.0, max(240.0, ui.viewport_w - 32.0));
    }
    let inset: f32 = if st.doc_w < 480.0 { 16.0 } else { 32.0 };

    // Sample cursor spring, selection sweep, addition fade, and review bar animation
    let cx_val, cx_moving = st.cursor_x.value(rm);
    let cy_val, cy_moving = st.cursor_y.value(rm);
    if cx_moving || cy_moving { ui.request_animation_frame(); }

    let sel_val, sel_moving = st.selection_motion.value(rm);
    if sel_moving { ui.request_animation_frame(); }
    let sel_prog = kui_ui::clamp01(sel_val);

    let add_t, add_moving = st.addition_clock.time(0.14, rm);
    if add_moving { ui.request_animation_frame(); }
    let add_fade = if active && st.visible && !rm { kui_ui::ease(kui_ui::clamp01(add_t / 0.14)) } else { 1.0 };

    var rev_prog: f32 = 1.0;
    if review && st.visible {
        let rt, rev_moving = st.review_clock.time(0.20, rm);
        if rev_moving { ui.request_animation_frame(); }
        rev_prog = kui_ui::ease(kui_ui::clamp01(rt / 0.20));
    }

    let status_text: const u8[:] = if active && st.activity.len > 0 {
        st.activity
    } else {
        match st.status {
            Idle => kui::tr(ui, "Ready", "准备就绪"),
            Thinking => if st.selection { kui::tr(ui, "Selecting text", "选择文字") } else { kui::tr(ui, "Reading the document", "正在阅读文档") },
            Editing => kui::tr(ui, "Editing", "编辑中"),
            Review => kui::tr(ui, "Ready for review", "等待确认"),
            Accepted => kui::tr(ui, "Changes accepted", "已接受修改"),
            Reverted => kui::tr(ui, "Changes reverted", "已撤销修改"),
            Stopped => kui::tr(ui, "Stopped", "已停止"),
            Empty => kui::tr(ui, "No changes needed", "无需修改"),
            Error => kui::tr(ui, "Edit failed", "修改失败"),
        }
    };

    let action_lbl = if active { kui::tr(ui, "Stop", "停止") }
        else if st.status == AgentCursorStatus.Error { kui::tr(ui, "Retry", "重试") }
        else { kui::tr(ui, "Ask agent", "让助手修改") };

    // Avatars
    let abm, has_abm = match_agent_brand(st.agent_name);
    var avatars = kui_ui::div(ui).flex_row().items_center().flex_none();
    if has_abm {
        avatars = avatars.child(
            kui_ui::div(ui)
                .size(28.0)
                .rounded_full()
                .border_2()
                .border_color(p.panel)
                .bg(p.panel.blend(ink.opacity(0.12)))
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui::brand_mark_el(ui, abm, 18.0, p.ink))
        );
    } else {
        avatars = avatars.child(avatar_chip(ui, st.agent_name, ink, p, false));
    }
    if st.has_collaborator {
        avatars = avatars.child(avatar_chip(ui, st.collab_name, st.collab_color, p, true));
    }

    // Header
    var header = kui_ui::div(ui)
        .w_full()
        .h(56.0)
        .pl(16.0)
        .pr(12.0)
        .border_b_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .justify_between()
        .gap(12.0)
        .child(avatars)
        .child(
            kui_ui::div(ui)
                .id("cursor-status")
                .role(kgpui::Role.Status)
                .min_w(0.0)
                .flex_1()
                .flex_row()
                .items_center()
                .child(kui_ui::text_el(ui, status_text).text_size(13.0).line_height(20.0).text_color(p.secondary).truncate())
        );

    if !review {
        var run_btn = kui_ui::div(ui)
            .id_u64(run_id)
            .role(kgpui::Role.Button)
            .aria_label(action_lbl)
            .tab_index(0)
            .h(36.0)
            .px_pad(8.0)
            .gap(5.0)
            .flex_none()
            .rounded(8.0)
            .bg(p.panel)
            .hover_bg(p.hover)
            .flex_row()
            .items_center()
            .justify_center()
            .cursor_pointer()
            .focus_ring(p.focus);
        if active {
            run_btn = run_btn.child(kui_ui::div(ui).size(7.0).rounded(1.5).bg(p.secondary));
        } else {
            run_btn = run_btn.child(kui::glyph_icon(ui, kui::Glyph.Play, 12.0, p.secondary));
        }
        run_btn = run_btn.child(kui_ui::text_el(ui, action_lbl).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap());
        header = header.child(run_btn);
    }

    // Document body
    var doc = kui_ui::div(ui)
        .id_u64(doc_id)
        .relative()
        .w_full()
        .pt(24.0)
        .px_pad(inset)
        .pb(80.0)
        .flex_col();

    var first_para_idx: i64 = -1;
    var bi: i64 = 0;
    while bi < st.blocks.len {
        if st.blocks[bi].kind == DocBlockKind.Paragraph { first_para_idx = bi; break; }
        bi += 1;
    }

    bi = 0;
    while bi < st.blocks.len {
        let blk = st.blocks[bi];
        let is_target = st.has_target && st.target_id == blk.id;
        let is_sel = active && is_target && st.selection;
        let is_corr = active && is_target && st.correction;

        // Find original block with matching ID for UTF-8 diff
        var prev_idx: i64 = -1;
        var oi: i64 = 0;
        while oi < st.original.len {
            if st.original[oi].id == blk.id {
                prev_idx = oi;
                break;
            }
            oi += 1;
        }
        var diff_s: i64 = 0;
        var diff_e: i64 = 0;
        if prev_idx >= 0 {
            diff_s, diff_e = changed_text(st.original[prev_idx].text, blk.text);
        } else {
            diff_s, diff_e = changed_text("", blk.text);
        }

        var h_s: i64 = 0;
        var h_e: i64 = 0;
        if is_sel {
            let bs = if st.has_range { min(blk.text.len, st.range_start) } else { 0 };
            let be = if st.has_range { min(blk.text.len, st.range_end) } else { blk.text.len };
            h_s = bs;
            h_e = advance_utf8_chars(blk.text, bs, be, sel_prog);
        } else if is_corr {
            h_s = if st.has_range { min(blk.text.len, st.range_start) } else { 0 };
            h_e = if st.has_range { min(blk.text.len, st.range_end) } else { blk.text.len };
        } else if diff_e > diff_s {
            h_s = diff_s;
            h_e = diff_e;
        }

        let sz: f32 = if blk.kind == DocBlockKind.Title { 20.0 } else { 15.0 };
        let lh: f32 = if blk.kind == DocBlockKind.Title { 28.0 } else { 24.0 };
        let bold = blk.kind != DocBlockKind.Paragraph;
        var pad_t: f32 = 0.0;
        if blk.kind == DocBlockKind.Heading {
            pad_t = 24.0;
        } else if blk.kind == DocBlockKind.Paragraph {
            if bi > 0 && st.blocks[bi - 1].kind == DocBlockKind.Heading { pad_t = 4.0; }
            else if bi > 0 && st.blocks[bi - 1].kind == DocBlockKind.Title { pad_t = 16.0; }
            else { pad_t = 12.0; }
        }

        let bid = kui_ui::eid_child(blk_base, blk.id);
        let blk_role = if blk.kind == DocBlockKind.Paragraph { kgpui::Role.Paragraph } else { kgpui::Role.Heading };
        var line = kui_ui::div(ui)
            .id_u64(bid)
            .role(blk_role)
            .w_full()
            .pt(pad_t)
            .child(render_highlighted_text(ui, blk.text, h_s, h_e, is_sel, is_corr, if is_target { add_fade } else { 1.0 }, sz, lh, bold, ink, p));

        // Update collaborator cursor anchor from measured first paragraph bounds
        if active && st.has_collaborator && bi == first_para_idx {
            let pb_rect = ui.bounds_of(bid);
            if pb_rect.size.width > 0.0 && doc_b.size.width > 0.0 {
                st.has_peer_pos = true;
                st.peer_x = max(inset, pb_rect.origin.x - doc_b.origin.x + min(pb_rect.size.width * 0.72, pb_rect.size.width - 40.0));
                st.peer_y = max(24.0, pb_rect.origin.y - doc_b.origin.y + pb_rect.size.height - 16.0);
            } else {
                st.has_peer_pos = true;
                st.peer_x = max(inset, st.doc_w * 0.62);
                st.peer_y = 92.0;
            }
        }

        doc = doc.child(line);
        if bi == 0 && blk.kind == DocBlockKind.Title && st.meta.len > 0 {
            doc = doc.child(
                kui_ui::div(ui).pt(4.0).child(
                    kui_ui::text_el(ui, st.meta).text_size(13.0).line_height(20.0).text_color(p.secondary)
                )
            );
        }
        bi += 1;
    }

    // Floating vector cursors overlaid directly on document!
    if active && st.visible && st.cursor_ready {
        if st.has_collaborator && st.has_peer_pos {
            doc = doc.child(render_floating_cursor(
                ui, st.peer_x, st.peer_y, st.collab_name, st.collab_color, st.doc_w, st.doc_h, p, rad, "cursor-peer-overlay",
            ));
        }
        doc = doc.child(render_floating_cursor(
            ui, cx_val, cy_val, st.agent_name, ink, st.doc_w, st.doc_h, p, rad, "cursor-agent-overlay",
        ));
    }

    // Floating bottom review bar with dynamic change count and slide-up/fade animation
    if review {
        let ch_count = count_changed_blocks(st.blocks, st.original);
        let undo_lbl = kui::tr(ui, "Undo", "撤销");
        let accept_lbl = kui::tr(ui, "Accept", "接受");
        doc = doc.child(
            kui_ui::div(ui)
                .id("cursor-review-bar")
                .absolute()
                .left(inset)
                .right(inset)
                .bottom(16.0 - 8.0 * (1.0 - rev_prog))
                .opacity(rev_prog)
                .z_index(30)
                .rounded(rad)
                .border_1()
                .border_color(p.line)
                .bg(p.panel)
                .shadow_sm()
                .p(4.0)
                .flex_row()
                .flex_wrap()
                .items_center()
                .gap(8.0)
                .child(
                    kui_ui::div(ui).flex_1().min_w(100.0).px_pad(8.0).child(
                        kui_ui::text_el(ui, str(ch_count, " ", kui::tr(ui, "changes", "项修改"), " · ", st.agent_name))
                            .text_size(14.0)
                            .text_color(p.secondary)
                    )
                )
                .child(
                    kui_ui::div(ui)
                        .id_u64(undo_id)
                        .role(kgpui::Role.Button)
                        .aria_label(undo_lbl)
                        .tab_index(0)
                        .h(32.0)
                        .px_pad(8.0)
                        .rounded(8.0)
                        .bg(p.panel)
                        .hover_bg(p.hover)
                        .flex_row()
                        .items_center()
                        .cursor_pointer()
                        .focus_ring(p.focus)
                        .child(kui_ui::text_el(ui, undo_lbl).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap())
                )
                .child(
                    kui_ui::div(ui)
                        .id_u64(accept_id)
                        .role(kgpui::Role.Button)
                        .aria_label(accept_lbl)
                        .tab_index(0)
                        .h(32.0)
                        .px_pad(10.0)
                        .rounded(8.0)
                        .bg(p.bright)
                        .hover_bg(kui::primary_hover(p, 0.12))
                        .flex_row()
                        .items_center()
                        .cursor_pointer()
                        .focus_ring(p.focus)
                        .child(kui_ui::text_el(ui, accept_lbl).text_size(14.0).font_medium().text_color(p.inverse).whitespace_nowrap())
                )
        );
    }

    var card = kui_ui::div(ui)
        .id("agent-cursor")
        .role(kgpui::Role.Group)
        .aria_label(st.label)
        .w_full()
        .max_w(680.0)
        .rounded(rad)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .flex_col()
        .child(header);

    if st.status == AgentCursorStatus.Error && st.error.len > 0 {
        card = card.child(
            kui_ui::div(ui)
                .id("cursor-error")
                .role(kgpui::Role.Alert)
                .w_full()
                .px_pad(inset)
                .py_pad(10.0)
                .bg(p.danger.opacity(0.06))
                .child(kui_ui::text_el(ui, st.error).text_size(13.0).line_height(20.0).text_color(p.danger))
        );
    }

    card.child(doc)
}

var preview_states: AgentCursor[24] = [AgentCursor { .. }; 24];

fn build_demo_blocks(ui: const kui_ui::Ui&) -> DocBlock[..24] {
    var out: DocBlock[..24] = [];
    out.push(doc_block_new("title", DocBlockKind.Title, kui::tr(ui, "Workspace launch brief", "工作区发布计划")));
    out.push(doc_block_new("intro", DocBlockKind.Paragraph, kui::tr(ui, "The next release brings a shared activity view to every Team workspace.", "下个版本将加入共享活动视图。")));
    out.push(doc_block_new("heading", DocBlockKind.Heading, kui::tr(ui, "Goals", "发布目标")));
    out.push(doc_block_new("body", DocBlockKind.Paragraph, kui::tr(
        ui,
        "We want people to be able to find out what changed without needing to ask someone, since the last update led to a lot of questions and nobody was sure where to look.",
        "上次更新后有很多同事来问发生了什么，大家也不知道要到哪里找。我们希望这次大家可以自己看到有些什么变化，减少重复询问。",
    )));
    out.push(doc_block_new("next", DocBlockKind.Paragraph, kui::tr(
        ui,
        "Start with five workpsaces and review the feedback on Friday.",
        "先在五个工区开放，周五检查反馈。",
    )));
    out
}

fn find_substr(hay: const u8[:], needle: const u8[:]) -> i64, i64 {
    if needle.len == 0 || needle.len > hay.len { return 0, 0; }
    var i: i64 = 0;
    let lim = hay.len - needle.len;
    while i <= lim {
        if hay[i..(i + needle.len)] == needle { return i, i + needle.len; }
        i += 1;
    }
    return 0, 0;
}

fn build_demo_cursor(ui: const kui_ui::Ui&, fail_scen: bool, now: f64, rm: bool, is_zh: bool) -> AgentCursor {
    var st = new(
        kui::tr(ui, "Document review", "文档审阅"),
        build_demo_blocks(ui),
    )
    .with_agent("Kense", kui_ui::rgb(0xc47148))
    .with_collaborator(kui::tr(ui, "Maya", "林雨"), kui_ui::rgb(0x8b70c7))
    .with_meta(kui::tr(ui, "Updated 2m ago · Shared with Product", "2 分钟前更新 · 已与产品团队共享"));
    st.demo_zh = is_zh;
    st.demo_fail_scenario = fail_scen;
    if !rm {
        let tk = run(st);
        st.demo_run_tk = tk;
        st.demo_run_at = now;
        st.demo_stage = 0;
        let _ = set_target_for(st, tk, "title");
        let _ = set_position_for(st, tk, 320.0, 28.0, rm);
    }
    st
}

fn demo_tick(st: AgentCursor&, ui: const kui_ui::Ui&, now: f64, rm: bool) -> bool {
    if st.demo_run_tk == 0 || !gate_is_active(st.gate, st.demo_run_tk) {
        st.demo_run_tk = 0;
        return false;
    }
    let tk = st.demo_run_tk;
    let elapsed = now - st.demo_run_at;

    if st.demo_fail_scenario && (elapsed >= 0.55 || rm) {
        let _ = fail(st, tk, kui::tr(ui, "Connection lost while streaming edits. Retry to continue.", "流式修改时连接中断，请重试。"));
        st.demo_run_tk = 0;
        return false;
    }

    if rm {
        var final_blks = build_demo_blocks(ui);
        cpy384(final_blks[3].text, kui::tr(
            ui,
            "Make workspace changes easy to find. A shared activity view gives everyone one place to see updates and follow-up tasks.",
            "让团队随时查看工作区的最新变化，并在一个页面找到需要跟进的事项。",
        ));
        let last_b = final_blks[4];
        final_blks[4] = doc_block_new("rollout", DocBlockKind.Heading, kui::tr(ui, "Rollout", "发布节奏"));
        final_blks.push(last_b);
        cpy384(final_blks[5].text, kui::tr(
            ui,
            "Start with five workspaces and review the feedback on Friday.",
            "先在五个工作区开放，周五检查反馈。",
        ));
        let _ = finish(st, tk, final_blks, rm);
        st.demo_run_tk = 0;
        return false;
    }

    if elapsed >= 0.35 && st.demo_stage < 1 {
        st.demo_stage = 1;
        let _ = set_activity_for(st, tk, kui::tr(ui, "Reviewing the goals", "正在查看发布目标"));
        let _ = set_target_for(st, tk, "body");
        let _ = set_position_for(st, tk, 310.0, 152.0, rm);
    } else if elapsed >= 0.72 && st.demo_stage < 2 {
        st.demo_stage = 2;
        let _ = select_target_for(st, tk, "body", -1, -1, rm);
        let _ = set_position_for(st, tk, 345.0, 178.0, rm);
    } else if elapsed >= 1.15 && st.demo_stage < 3 {
        st.demo_stage = 3;
        let _ = set_target_for(st, tk, "body");
        let _ = set_status_for(st, tk, AgentCursorStatus.Editing);
        let _ = set_activity_for(st, tk, kui::tr(ui, "Tightening the goal statement", "正在精简发布目标"));
        var blks = build_demo_blocks(ui);
        cpy384(blks[3].text, kui::tr(ui, "Make workspace changes easy to find. A shared activity view", "让团队随时查看工作区的最新变化，"));
        let _ = set_blocks_for(st, tk, blks, rm);
        let _ = set_position_for(st, tk, 330.0, 170.0, rm);
    } else if elapsed >= 1.50 && st.demo_stage < 4 {
        st.demo_stage = 4;
        var blks = build_demo_blocks(ui);
        cpy384(blks[3].text, kui::tr(
            ui,
            "Make workspace changes easy to find. A shared activity view gives everyone one place to see updates and follow-up tasks.",
            "让团队随时查看工作区的最新变化，并在一个页面找到需要跟进的事项。",
        ));
        let _ = set_blocks_for(st, tk, blks, rm);
        let _ = set_position_for(st, tk, 350.0, 190.0, rm);
    } else if elapsed >= 1.90 && st.demo_stage < 5 {
        st.demo_stage = 5;
        let _ = set_activity_for(st, tk, kui::tr(ui, "Adding a rollout heading", "正在添加发布节奏标题"));
        let _ = set_target_for(st, tk, "rollout");
        var blks = build_demo_blocks(ui);
        cpy384(blks[3].text, kui::tr(
            ui,
            "Make workspace changes easy to find. A shared activity view gives everyone one place to see updates and follow-up tasks.",
            "让团队随时查看工作区的最新变化，并在一个页面找到需要跟进的事项。",
        ));
        let last_b = blks[4];
        blks[4] = doc_block_new("rollout", DocBlockKind.Heading, kui::tr(ui, "Rollout", "发布节奏"));
        blks.push(last_b);
        let _ = set_blocks_for(st, tk, blks, rm);
        let _ = set_position_for(st, tk, 110.0, 234.0, rm);
    } else if elapsed >= 2.35 && st.demo_stage < 6 {
        st.demo_stage = 6;
        let _ = set_activity_for(st, tk, kui::tr(ui, "Fixing a typo", "正在修正错字"));
        let typo_needle = kui::tr(ui, "workpsaces", "工区");
        var ts: i64 = 0;
        var te: i64 = 0;
        if st.blocks.len > 5 { ts, te = find_substr(st.blocks[5].text, typo_needle); }
        let _ = mark_correction_for(st, tk, "next", ts, te);
        let _ = set_position_for(st, tk, 195.0, 272.0, rm);
    } else if elapsed >= 2.85 && st.demo_stage < 7 {
        st.demo_stage = 7;
        let _ = set_target_for(st, tk, "next");
        var blks: DocBlock[..24] = [];
        copy_blocks(blks, st.blocks);
        if blks.len > 5 {
            cpy384(blks[5].text, kui::tr(
                ui,
                "Start with five workspaces and review the feedback on Friday.",
                "先在五个工作区开放，周五检查反馈。",
            ));
        }
        let _ = set_blocks_for(st, tk, blks, rm);
        let _ = set_position_for(st, tk, 340.0, 276.0, rm);
    } else if elapsed >= 3.20 && st.demo_stage < 8 {
        st.demo_stage = 8;
        var blks: DocBlock[..24] = [];
        copy_blocks(blks, st.blocks);
        let _ = finish(st, tk, blks, rm);
        st.demo_run_tk = 0;
        return false;
    }
    true
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let g_demo .= preview_states[ui.preview_slot];
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let now = kui_ui::now_secs();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let scen_base = kui_ui::eid_hash("cursor-demo-scen");

    if kui_ui::begin_demo(ui, "demo:agent_cursor:session") || g_demo.demo_zh != is_zh {
        g_demo = build_demo_cursor(ui, false, now, rm, is_zh);
    }

    var sc: i64 = 0;
    while sc < 2 {
        if ui.was_clicked(kui_ui::eid_index(scen_base, sc)) {
            g_demo = build_demo_cursor(ui, sc == 1, now, rm, is_zh);
            if g_demo.demo_run_tk == 0 {
                let tk = run(g_demo);
                g_demo.demo_run_tk = tk;
                g_demo.demo_run_at = now;
                g_demo.demo_stage = 0;
                let _ = set_position_for(g_demo, tk, 320.0, 28.0, rm);
            }
        }
        sc += 1;
    }

    if demo_tick(g_demo, ui, now, rm) {
        ui.request_animation_frame();
    }

    let card = render(g_demo, ui);
    if g_demo.last_event.kind == AgentCursorEventKind.Run {
        g_demo.demo_run_tk = g_demo.last_event.ticket;
        g_demo.demo_run_at = now;
        g_demo.demo_stage = 0;
        let _ = set_target_for(g_demo, g_demo.demo_run_tk, "title");
        let _ = set_position_for(g_demo, g_demo.demo_run_tk, 320.0, 28.0, rm);
        ui.request_animation_frame();
    } else if g_demo.last_event.kind == AgentCursorEventKind.Stop {
        g_demo.demo_run_tk = 0;
    }

    var scen_bar = kui_ui::div(ui).flex_row().flex_wrap().items_center().justify_center().gap(6.0);
    sc = 0;
    while sc < 2 {
        let active = g_demo.demo_fail_scenario == (sc == 1);
        let lbl = if sc == 0 { kui::tr(ui, "Edits land", "修改完成") } else { kui::tr(ui, "Connection drops", "连接中断") };
        scen_bar = scen_bar.child(
            kui_ui::div(ui)
                .id_u64(kui_ui::eid_index(scen_base, sc))
                .role(kgpui::Role.Button)
                .aria_label(lbl)
                .selected(active)
                .tab_index(0)
                .h(30.0)
                .px_pad(11.0)
                .rounded(rad)
                .bg(if active { p.bright } else { p.panel })
                .border_1()
                .border_color(if active { p.bright } else { p.line })
                .hover_bg(if active { kui::primary_hover(p, 0.12) } else { p.hover })
                .flex_row()
                .items_center()
                .justify_center()
                .cursor_pointer()
                .focus_ring(p.focus)
                .flex_none()
                .child(kui_ui::text_el(ui, lbl).text_size(12.0).font_medium().text_color(if active { p.inverse } else { p.ink }).whitespace_nowrap())
        );
        sc += 1;
    }

    kui_ui::div(ui)
        .w_full()
        .p(if ui.viewport_w < 540.0 { 8.0 } else { 14.0 })
        .flex_col()
        .items_center()
        .gap(12.0)
        .child(scen_bar)
        .child(kui_ui::div(ui).w_full().max_w(522.0).child(card))
}
