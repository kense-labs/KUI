// GhostText — Host-driven inline completion drawn seamlessly alongside editable text,
// with animated preview streaming, 450ms debounce, Tab / Word accept, Escape dismiss, and GitHub PR story card.
// Exact 1:1 pure-K source-to-source port of KUI registry/src/components/ghost_text.rs
// and apps/story/src/extra_story/ghost.rs.

namespace kui_ghost_text;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.editor;
import primitives.brand_mark;
import components.pro_chrome;

enum GhostStatus {
    Idle,
    Waiting,
    Loading,
    Ready,
    Error,
}

enum GhostTextEvent {
    None,
    Cancel,
    Request,
    Changed,
    Accepted,
    Dismissed,
    PreviewStopped,
}

struct Generation {
    serial: u64 = 0,
    has_active: bool = false,
    active: u64 = 0,
}

fn gen_invalidate(g: Generation&) -> u64, bool {
    g.serial += 1;
    if g.has_active {
        let old = g.active;
        g.has_active = false;
        return old, true;
    }
    return 0, false;
}

fn gen_start(g: Generation&) -> u64 {
    g.serial += 1;
    g.active = g.serial;
    g.has_active = true;
    g.serial
}

fn gen_accepts(g: Generation, id: u64, composing: bool) -> bool {
    !composing && g.has_active && g.active == id
}

struct GhostText {
    initialized: bool = false,
    editor: kui::Editor = kui::Editor { .. },
    label_text: u8[..64] = [],
    placeholder_text: u8[..96] = [],
    model_text: u8[..48] = [],
    previous: u8[..256] = [],
    request_value: u8[..256] = [],
    suggestion: u8[..160] = [],
    preview_text: u8[..160] = [],
    fade_out_text: u8[..160] = [],
    fade_out_at: f64 = -1.0,
    chunk_started_at: f64 = -1.0,
    status: GhostStatus = GhostStatus.Idle,
    generation: Generation = Generation {},
    focus: bool = false,
    action_pressed: bool = false,
    composing: bool = false,
    preview_allowed: bool = true,
    preview_active: bool = false,
    plain: bool = false,
    content_min_height: f32 = 84.0,
    delay_secs: f64 = 0.45,
    min_length: i64 = 3,
    user_edited: bool = false,
    last_chinese: bool = false,
    started_at: f64 = 0.0,
    wait_started_at: f64 = -1.0,
    last_event: GhostTextEvent = GhostTextEvent.None,
    event_request_id: u64 = 0,
    event_cancel_id: u64 = 0,
    event_accepted_word: bool = false,
    event_text: u8[..160] = [],
}

fn set_u8_48(dst: u8[..48]&, s: const u8[:]) {
    dst.resize(0);
    let n = min(s.len, 48);
    var i: i64 = 0;
    while i < n { dst.push(s[i]); i += 1; }
}

fn set_u8_64(dst: u8[..64]&, s: const u8[:]) {
    dst.resize(0);
    let n = min(s.len, 64);
    var i: i64 = 0;
    while i < n { dst.push(s[i]); i += 1; }
}

fn set_u8_96(dst: u8[..96]&, s: const u8[:]) {
    dst.resize(0);
    let n = min(s.len, 96);
    var i: i64 = 0;
    while i < n { dst.push(s[i]); i += 1; }
}

fn set_u8_160(dst: u8[..160]&, s: const u8[:]) {
    dst.resize(0);
    let n = min(s.len, 160);
    var i: i64 = 0;
    while i < n { dst.push(s[i]); i += 1; }
}

fn set_u8_256(dst: u8[..256]&, s: const u8[:]) {
    dst.resize(0);
    let n = min(s.len, 256);
    var i: i64 = 0;
    while i < n { dst.push(s[i]); i += 1; }
}

fn is_ascii_ws(b: u8) -> bool {
    b == ' ' || b == '\t' || b == '\n' || b == '\r'
}

fn is_ascii_word(b: u8) -> bool {
    (b >= 'a' && b <= 'z') || (b >= 'A' && b <= 'Z') || (b >= '0' && b <= '9') || b == '_'
}

fn utf8_char_count(s: const u8[:]) -> i64 {
    var i: i64 = 0;
    var count: i64 = 0;
    while i < s.len {
        let _, nxt = kui_ui::utf8_next(s, i);
        i = nxt;
        count += 1;
    }
    count
}

fn trimmed_char_count(s: const u8[:]) -> i64 {
    var lo: i64 = 0;
    var hi: i64 = s.len;
    while lo < hi && is_ascii_ws(s[lo]) { lo += 1; }
    while hi > lo && is_ascii_ws(s[hi - 1]) { hi -= 1; }
    if hi <= lo { return 0; }
    utf8_char_count(s[lo..hi])
}

fn utf8_prefix(s: const u8[:], max_chars: i64) -> u8[..160] {
    var out: u8[..160] = [];
    var i: i64 = 0;
    var count: i64 = 0;
    while i < s.len && count < max_chars {
        let _, nxt = kui_ui::utf8_next(s, i);
        if out.len + (nxt - i) > 160 { break; }
        var k = i;
        while k < nxt { out.push(s[k]); k += 1; }
        i = nxt;
        count += 1;
    }
    out
}

fn starts_with_bytes(hay: const u8[:], prefix: const u8[:]) -> bool {
    if prefix.len > hay.len { return false; }
    var i: i64 = 0;
    while i < prefix.len {
        if hay[i] != prefix[i] { return false; }
        i += 1;
    }
    true
}

// Next word boundary in UTF-8 (handles ASCII words + CJK/Unicode scalars cleanly).
fn next_word_end(s: const u8[:]) -> i64 {
    if s.len == 0 { return 0; }
    var i: i64 = 0;
    while i < s.len && is_ascii_ws(s[i]) { i += 1; }
    if i >= s.len { return s.len; }
    let cp, nxt = kui_ui::utf8_next(s, i);
    if cp < 128 && is_ascii_word(s[i]) {
        i = nxt;
        while i < s.len && s[i] < 128 && is_ascii_word(s[i]) { i += 1; }
        return i;
    }
    nxt
}

fn new(label: const u8[:] = "Description") -> GhostText {
    var gt = GhostText {
        initialized: true,
        editor: kui::editor_new("ghost-text-editor", kui::InputMode.Multi, ""),
        status: GhostStatus.Idle,
        generation: Generation {},
        focus: false,
        action_pressed: false,
        composing: false,
        preview_allowed: true,
        preview_active: false,
        plain: false,
        content_min_height: 84.0,
        delay_secs: 0.45,
        min_length: 3,
        started_at: kui_ui::now_secs(),
        wait_started_at: -1.0,
        ..
    };
    set_u8_64(gt.label_text, label);
    set_u8_48(gt.model_text, "Autocomplete");
    gt
}

fn plain(gt: GhostText) -> GhostText {
    GhostText { plain: true, ..gt }
}

fn min_height(gt: GhostText, h: f32) -> GhostText {
    if !is_finite(h) { return gt; }
    GhostText { content_min_height: kui_ui::clampf(h, 32.0, 2048.0), ..gt }
}

fn with_model(gt: GhostText, m: const u8[:]) -> GhostText {
    var out = gt;
    set_u8_48(out.model_text, m);
    out
}

fn with_placeholder(gt: GhostText, ph: const u8[:]) -> GhostText {
    var out = gt;
    set_u8_96(out.placeholder_text, ph);
    out
}

fn value(gt: const GhostText&) -> const u8[:] {
    gt.editor.value
}

fn status(gt: const GhostText&) -> GhostStatus {
    gt.status
}

fn set_value(gt: GhostText&, text: const u8[:]) {
    gt.editor.set_text(text);
    set_u8_256(gt.previous, gt.editor.value);
    gt.suggestion.resize(0);
    gt.fade_out_text.resize(0);
    gt.fade_out_at = -1.0;
    let cid, ok = gen_invalidate(gt.generation);
    if ok {
        gt.event_cancel_id = cid;
    }
    gt.wait_started_at = -1.0;
    gt.status = GhostStatus.Idle;
}

fn eligible(gt: const GhostText&) -> bool {
    if gt.composing || gt.editor.select_all { return false; }
    if gt.editor.cursor != gt.editor.value.len { return false; }
    trimmed_char_count(gt.editor.value) >= gt.min_length
}

fn preview_suggestion(gt: GhostText&, text: const u8[:]) -> bool {
    if !gt.preview_allowed || gt.focus || gt.status != GhostStatus.Idle || gt.generation.has_active {
        return false;
    }
    if gt.composing || gt.editor.value.len == 0 || gt.editor.select_all || gt.editor.cursor != gt.editor.value.len {
        return false;
    }
    set_u8_256(gt.previous, gt.editor.value);
    set_u8_160(gt.preview_text, text);
    gt.preview_active = text.len > 0;
    true
}

fn stop_preview(st: GhostText&) {
    if !st.preview_allowed { return; }
    st.preview_allowed = false;
    st.preview_active = false;
    st.preview_text.resize(0);
    st.last_event = GhostTextEvent.PreviewStopped;
}

fn clear_ghost_with_fade(st: GhostText&, fade: bool, rm: bool) {
    let cid, ok = gen_invalidate(st.generation);
    if ok {
        st.event_cancel_id = cid;
        st.last_event = GhostTextEvent.Cancel;
    }
    st.wait_started_at = -1.0;
    if fade && !rm && st.suggestion.len > 0 {
        st.fade_out_text = st.suggestion;
        st.fade_out_at = kui_ui::now_secs();
    } else {
        st.fade_out_text.resize(0);
        st.fade_out_at = -1.0;
    }
    st.suggestion.resize(0);
    st.request_value.resize(0);
    st.status = GhostStatus.Idle;
    st.preview_active = false;
}

fn clear_ghost(st: GhostText&) {
    clear_ghost_with_fade(st, false, true);
}

fn schedule(st: GhostText&) {
    if !eligible(st) {
        st.wait_started_at = -1.0;
        if st.status == GhostStatus.Waiting { st.status = GhostStatus.Idle; }
        return;
    }
    st.wait_started_at = kui_ui::now_secs();
    st.status = GhostStatus.Waiting;
}

fn request(st: GhostText&) -> u64 {
    let cid, ok = gen_invalidate(st.generation);
    if ok { st.event_cancel_id = cid; }
    st.wait_started_at = -1.0;
    let id = gen_start(st.generation);
    st.suggestion.resize(0);
    set_u8_256(st.request_value, st.editor.value);
    st.status = GhostStatus.Loading;
    st.event_request_id = id;
    st.last_event = GhostTextEvent.Request;
    id
}

fn push_chunk(st: GhostText&, id: u64, chunk: const u8[:], done: bool) -> bool {
    if !gen_accepts(st.generation, id, st.composing) {
        return false;
    }
    if st.editor.value != st.request_value {
        return false;
    }
    var start: i64 = 0;
    if st.suggestion.len == 0 && st.editor.value.len > 0 && is_ascii_ws(st.editor.value[st.editor.value.len - 1]) {
        while start < chunk.len && is_ascii_ws(chunk[start]) { start += 1; }
    }
    let was_empty = st.suggestion.len == 0;
    var i = start;
    while i < chunk.len && st.suggestion.len < 160 {
        st.suggestion.push(chunk[i]);
        i += 1;
    }
    if was_empty && st.suggestion.len > 0 {
        st.chunk_started_at = kui_ui::now_secs();
    }
    if done {
        st.generation.has_active = false;
    }
    st.status = if st.suggestion.len > 0 {
        GhostStatus.Ready
    } else if done {
        GhostStatus.Idle
    } else {
        GhostStatus.Loading
    };
    true
}

fn set_error(st: GhostText&, id: u64) -> bool {
    if !gen_accepts(st.generation, id, st.composing) {
        return false;
    }
    st.generation.has_active = false;
    st.suggestion.resize(0);
    st.status = GhostStatus.Error;
    true
}

fn accept_ghost(st: GhostText&, word_only: bool) -> bool {
    // Visual preview is NEVER accepted!
    if st.preview_active || st.suggestion.len == 0 || st.status != GhostStatus.Ready {
        return false;
    }
    let take = if word_only { next_word_end(st.suggestion) } else { st.suggestion.len };
    if take <= 0 { return false; }

    st.event_text.resize(0);
    var k: i64 = 0;
    while k < take {
        if st.editor.value.len < 256 {
            st.editor.value.push(st.suggestion[k]);
        }
        if st.event_text.len < 160 {
            st.event_text.push(st.suggestion[k]);
        }
        k += 1;
    }
    st.editor.cursor = st.editor.value.len;
    set_u8_256(st.previous, st.editor.value);

    var rem: u8[..160] = [];
    k = take;
    while k < st.suggestion.len {
        rem.push(st.suggestion[k]);
        k += 1;
    }
    st.suggestion = rem;
    let cid, ok = gen_invalidate(st.generation);
    if ok { st.event_cancel_id = cid; }
    st.request_value.resize(0);
    st.status = if st.suggestion.len == 0 { GhostStatus.Idle } else { GhostStatus.Ready };
    st.user_edited = true;
    st.event_accepted_word = word_only;
    st.last_event = GhostTextEvent.Accepted;
    true
}

fn initial_body(ui: const kui_ui::Ui&) -> const u8[:] {
    kui::tr(
        ui,
        "Customers who upgraded mid-cycle could be charged twice.\n\nThis change keeps the original subscription reference",
        "在账期中途升级的客户可能被重复扣款。\n\n此改动保留原订阅记录",
    )
}

fn preview_suffix(ui: const kui_ui::Ui&) -> const u8[:] {
    kui::tr(ui, " when a billing request is retried.", "，便于重试账单请求。")
}

fn live_completion(ui: const kui_ui::Ui&) -> const u8[:] {
    kui::tr(ui, " when the billing request is retried.", "，便于重试账单请求。")
}

// Backwards-compatible initializer
fn init_ghost(st: GhostText&, ui: const kui_ui::Ui&) {
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    if !st.initialized {
        st = new(kui::tr(ui, "Description", "说明"))
            .plain()
            .min_height(186.0)
            .with_model("Claude Haiku 5.5")
            .with_placeholder(kui::tr(ui, "Write a description…", "输入说明…"));
        st.set_value(initial_body(ui));
        let _ = st.preview_suggestion(preview_suffix(ui));
        st.started_at = kui_ui::now_secs();
        st.last_chinese = is_zh;
    } else if !st.user_edited && st.last_chinese != is_zh {
        set_u8_64(st.label_text, kui::tr(ui, "Description", "说明"));
        set_u8_96(st.placeholder_text, kui::tr(ui, "Write a description…", "输入说明…"));
        st.editor.set_text(initial_body(ui));
        set_u8_256(st.previous, st.editor.value);
        st.last_chinese = is_zh;
        if st.preview_active {
            set_u8_160(st.preview_text, preview_suffix(ui));
        } else if st.status == GhostStatus.Ready {
            set_u8_160(st.suggestion, live_completion(ui));
        }
    }
}

// Helper to append inline word/CJK spans into a wrapping flex_row so ghost suffix flows inline seamlessly!
fn append_inline_spans(
    ui: kui_ui::Ui&,
    row_in: kui_ui::El,
    txt: const u8[:],
    col: kgpui::Hsla,
    draw_caret_at: i64, // -1 if no caret in this text
    caret_col: kgpui::Hsla,
    caret_op: f32 = 1.0,
) -> kui_ui::El {
    var row = row_in;
    var i: i64 = 0;
    var caret_drawn = false;
    while i < txt.len {
        if draw_caret_at == i {
            row = row.child(kui_ui::div(ui).w(1.2).h(17.0).mt(2.0).bg(caret_col).flex_none().opacity(caret_op));
            caret_drawn = true;
        }
        let cp, nxt = kui_ui::utf8_next(txt, i);
        if cp >= 0x2E80 {
            // CJK / full-width scalar wraps cleanly per character
            let slice = txt[i..nxt];
            row = row.child(kui_ui::text_el(ui, slice).text_size(14.0).line_height(22.0).text_color(col).whitespace_nowrap());
            i = nxt;
        } else if txt[i] == ' ' {
            let sp_w = kui_ui::measure_text_width(" ", 14.0);
            row = row.child(kui_ui::div(ui).w(max(3.5, sp_w)).h(22.0).flex_none());
            i = nxt;
        } else {
            // Collect ASCII/Latin word until space, CJK, or caret position
            let start = i;
            i = nxt;
            while i < txt.len && i != draw_caret_at {
                let cp2, nxt2 = kui_ui::utf8_next(txt, i);
                if cp2 == ' ' || cp2 >= 0x2E80 { break; }
                i = nxt2;
            }
            let slice = txt[start..i];
            row = row.child(kui_ui::text_el(ui, slice).text_size(14.0).line_height(22.0).text_color(col).whitespace_nowrap());
        }
    }
    if draw_caret_at == txt.len && !caret_drawn {
        row = row.child(kui_ui::div(ui).w(1.2).h(17.0).mt(2.0).bg(caret_col).flex_none().opacity(caret_op));
    }
    row
}

fn render_ghost_text(st: GhostText&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();
    st.last_event = GhostTextEvent.None;

    let ed_id = st.editor.id;
    let action_id = kui_ui::eid_hash("ghost-action");
    let root_id = kui_ui::eid_hash("ghost-text");

    // Clicking editor focuses it, stops preview, and schedules debounce (450ms)
    if ui.was_clicked(ed_id) {
        ui.set_focus(ed_id, false);
        stop_preview(st);
        st.focus = true;
        if st.status == GhostStatus.Idle {
            schedule(st);
        }
    }

    // Handle action button click ("Tab to accept" / "Retry") — NEVER active during preview!
    if ui.was_clicked(action_id) {
        st.action_pressed = true;
        if st.status == GhostStatus.Ready && !st.preview_active {
            let _ = accept_ghost(st, false);
            ui.set_focus(ed_id, false);
        } else if st.status == GhostStatus.Error {
            ui.set_focus(ed_id, false);
            st.focus = true;
            let _ = request(st);
        }
    }

    let is_focused = ui.is_focused(ed_id);
    if is_focused && !st.focus {
        stop_preview(st);
        st.focus = true;
        if st.status == GhostStatus.Idle {
            schedule(st);
        }
    } else if !is_focused && st.focus {
        st.focus = false;
        if !st.action_pressed && st.status != GhostStatus.Error {
            clear_ghost_with_fade(st, true, rm);
        }
    }
    st.action_pressed = false;

    // Keyboard shortcuts when editor is focused
    if is_focused {
        var handled_key = false;
        var ev_i: i64 = 0;
        while ev_i < ui.events.len {
            let ev = ui.events[ev_i];
            if ev.kind == kui_ui::UiEventKind.KeyDown {
                let k = ui.event_key_name(ev);
                if k == "Tab" && !ev.shift && !ev.alt && !ev.ctrl && !ev.meta && st.status == GhostStatus.Ready && !st.preview_active {
                    let _ = accept_ghost(st, false);
                    handled_key = true;
                    break;
                } else if k == "Right" && (ev.meta || ev.ctrl || ev.alt) && !ev.shift && st.status == GhostStatus.Ready && !st.preview_active {
                    let _ = accept_ghost(st, true);
                    handled_key = true;
                    break;
                } else if k == "Escape" && (st.status == GhostStatus.Ready || st.status == GhostStatus.Waiting || st.status == GhostStatus.Loading) {
                    clear_ghost_with_fade(st, true, rm);
                    st.last_event = GhostTextEvent.Dismissed;
                    handled_key = true;
                    break;
                }
            }
            ev_i += 1;
        }
        if !handled_key {
            let old_cursor = st.editor.cursor;
            let ev_res = st.editor.handle_input(ui);
            if ev_res == kui::EditEvent.Changed {
                st.user_edited = true;
                stop_preview(st);
                let cur = st.editor.value;
                let unchanged = cur == st.previous;
                var preserved_prefix = false;
                if !unchanged && !st.composing && starts_with_bytes(cur, st.previous) && cur.len > st.previous.len {
                    let added = cur[st.previous.len..cur.len];
                    if starts_with_bytes(st.suggestion, added) {
                        // Prefix-typing preservation: drain matching prefix without re-requesting!
                        let cid, ok = gen_invalidate(st.generation);
                        if ok { st.event_cancel_id = cid; }
                        st.request_value.resize(0);
                        var rem: u8[..160] = [];
                        var ri = added.len;
                        while ri < st.suggestion.len {
                            rem.push(st.suggestion[ri]);
                            ri += 1;
                        }
                        st.suggestion = rem;
                        if st.suggestion.len == 0 {
                            st.status = GhostStatus.Idle;
                        }
                        preserved_prefix = true;
                    }
                }
                set_u8_256(st.previous, cur);
                st.last_event = GhostTextEvent.Changed;
                if !unchanged && !preserved_prefix {
                    clear_ghost_with_fade(st, false, rm);
                    schedule(st);
                }
            } else if st.editor.cursor != old_cursor {
                clear_ghost_with_fade(st, false, rm);
                schedule(st);
            }
        }
    }

    // 450ms debounce transition: Waiting -> Loading (Request)
    if st.status == GhostStatus.Waiting && st.wait_started_at >= 0.0 {
        let elapsed = now - st.wait_started_at;
        if elapsed >= st.delay_secs {
            let _ = request(st);
        } else {
            ui.request_animation_frame();
        }
    }

    // Compute displayed ghost suffix + fade opacity (0.14s chunk fade-in, 0.11s dismiss/blur fade-out)
    var display_ghost: u8[..160] = [];
    var ghost_alpha: f32 = 1.0;

    if st.preview_active && st.preview_allowed && !st.focus && st.status == GhostStatus.Idle {
        let full_preview = st.preview_text;
        let total_chars = utf8_char_count(full_preview);
        if rm {
            set_u8_160(display_ghost, full_preview);
        } else {
            let elapsed = max(0.0, now - st.started_at);
            let cycle_steps = (total_chars + 2) / 3 + 16;
            let step = ((elapsed / 0.16) as i64) % max(1, cycle_steps);
            let count = min(total_chars, step * 3);
            display_ghost = utf8_prefix(full_preview, count);
            ui.request_animation_frame();
        }
    } else if st.suggestion.len > 0 {
        set_u8_160(display_ghost, st.suggestion);
        if !rm && st.chunk_started_at >= 0.0 {
            let age = max(0.0, (now - st.chunk_started_at) as f32);
            if age < 0.14 {
                ghost_alpha = kui_ui::standard_ease(kui_ui::clamp01(age / 0.14));
                ui.request_animation_frame();
            }
        }
    } else if !rm && st.fade_out_text.len > 0 && st.fade_out_at >= 0.0 {
        let age = max(0.0, (now - st.fade_out_at) as f32);
        if age < 0.11 {
            display_ghost = st.fade_out_text;
            ghost_alpha = 1.0 - kui_ui::standard_ease(kui_ui::clamp01(age / 0.11));
            ui.request_animation_frame();
        } else {
            st.fade_out_text.resize(0);
            st.fade_out_at = -1.0;
        }
    }

    let label = if st.label_text.len > 0 { st.label_text } else { kui::tr(ui, "Description", "说明") };
    let placeholder = if st.placeholder_text.len > 0 { st.placeholder_text } else { kui::tr(ui, "Write a description…", "输入说明…") };

    var editor_content = kui_ui::div(ui)
        .id_u64(ed_id)
        .role(kgpui::Role.MultilineTextInput)
        .aria_label(label)
        .aria_description(kui::tr(
            ui,
            "Tab accepts a suggestion, Command or Control plus Right accepts one word, and Escape dismisses it.",
            "按 Tab 接受建议，按 Command 或 Control 加右方向键逐词接受，按 Escape 取消建议。",
        ))
        .tab_index(0)
        .relative()
        .w_full()
        .min_h(st.content_min_height)
        .flex_col()
        .cursor_text();

    if st.editor.value.len == 0 {
        var ph_row = kui_ui::div(ui).w_full().min_h(22.0).flex_row().items_center();
        if is_focused {
            ph_row = ph_row.child(kui_ui::div(ui).w(1.2).h(17.0).bg(p.ink).flex_none()
                .opacity(kui::editor_caret_opacity(ui, st.editor.id, st.editor.cursor, st.editor.value.len)));
        }
        ph_row = ph_row.child(kui_ui::text_el(ui, placeholder).relative().left(if is_focused { 3.0 } else { 0.0 }).text_size(14.0).line_height(22.0).text_color(p.faint));
        editor_content = editor_content.child(ph_row);
    } else {
        if is_focused && st.editor.select_all {
            editor_content = editor_content.child(
                kui_ui::div(ui).absolute().inset_0().rounded(3.0).bg(p.bright.opacity(0.16))
            );
        }
        let val = st.editor.value;
        let cur = min(val.len, max(0, st.editor.cursor));
        var start: i64 = 0;
        var idx: i64 = 0;
        while idx <= val.len {
            let at_end = idx == val.len;
            let is_nl = !at_end && val[idx] == 10;
            if at_end || is_nl {
                let line = val[start..idx];
                let caret_local: i64 = if is_focused && !st.editor.select_all && cur >= start && cur <= idx {
                    cur - start
                } else {
                    -1
                };
                if line.len == 0 && !at_end {
                    var blank = kui_ui::div(ui).w_full().h(22.0).flex_row().items_center();
                    if caret_local == 0 {
                        blank = blank.child(kui_ui::div(ui).w(1.2).h(17.0).bg(p.ink).flex_none()
                            .opacity(kui::editor_caret_opacity(ui, st.editor.id, st.editor.cursor, st.editor.value.len)));
                    }
                    editor_content = editor_content.child(blank);
                } else {
                    var line_row = kui_ui::div(ui).w_full().min_h(22.0).flex_row().flex_wrap().items_start();
                    let caret_op = if caret_local >= 0 {
                        kui::editor_caret_opacity(ui, st.editor.id, st.editor.cursor, st.editor.value.len)
                    } else {
                        1.0
                    };
                    line_row = append_inline_spans(ui, line_row, line, p.ink, caret_local, p.ink, caret_op);
                    // Inline ghost suffix directly after the final line in the SAME wrapping flex row!
                    if at_end && display_ghost.len > 0 && ghost_alpha > 0.01 {
                        line_row = append_inline_spans(ui, line_row, display_ghost, p.faint.opacity(ghost_alpha), -1, p.ink);
                    }
                    editor_content = editor_content.child(line_row);
                }
                start = idx + 1;
            }
            idx += 1;
        }
    }

    let action_txt: const u8[:] = match st.status {
        Loading => kui::tr(ui, "Thinking…", "思考中…"),
        Ready => kui::tr(ui, "Tab to accept", "点击或按 Tab 接受"),
        Error => kui::tr(ui, "Retry", "重试"),
        _ => st.model_text,
    };

    var announcement: u8[..200] = [];
    if st.status == GhostStatus.Ready && !st.preview_active && st.suggestion.len > 0 {
        let s = str(kui::tr(ui, "Suggestion: ", "建议："), st.suggestion, " ", kui::tr(ui, "Press Tab to accept.", "按 Tab 接受。"));
        let n = min(s.len, 200);
        var ai: i64 = 0;
        while ai < n { announcement.push(s[ai]); ai += 1; }
    } else if st.status == GhostStatus.Loading {
        let s = kui::tr(ui, "Thinking", "思考中");
        var ai: i64 = 0;
        while ai < min(s.len, 200) { announcement.push(s[ai]); ai += 1; }
    } else if st.status == GhostStatus.Error {
        let s = kui::tr(ui, "Could not get a suggestion", "无法获取建议");
        var ai: i64 = 0;
        while ai < min(s.len, 200) { announcement.push(s[ai]); ai += 1; }
    } else {
        var ai: i64 = 0;
        while ai < min(st.model_text.len, 200) { announcement.push(st.model_text[ai]); ai += 1; }
    }

    let bm, has_bm = kui::infer_app_brand(st.model_text);
    var status_el = kui_ui::div(ui)
        .id("ghost-status")
        .role(kgpui::Role.Status)
        .aria_label(announcement)
        .flex_row()
        .items_center()
        .gap(6.0);
    if has_bm {
        status_el = status_el.child(kui::brand_mark_el(ui, bm, 14.0, p.secondary));
    }
    status_el = status_el.child(kui_ui::text_el(ui, st.model_text).text_size(12.0).text_color(p.secondary).whitespace_nowrap());

    var footer = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .justify_between()
        .items_center()
        .min_h(if st.plain { 24.0 } else { 30.0 })
        .gap(10.0)
        .child(status_el);
    if !st.plain {
        footer = footer.pr(6.0).pb(6.0).pl(16.0);
    }

    // Only show actionable chip for real Ready/Error states — NEVER during preview_active!
    if (st.status == GhostStatus.Ready && !st.preview_active) || st.status == GhostStatus.Error {
        let ready = st.status == GhostStatus.Ready;
        let aria = if ready {
            kui::tr(ui, "Accept suggestion", "接受建议")
        } else {
            kui::tr(ui, "Retry suggestion", "重试建议")
        };
        footer = footer.child(
            kui_ui::div(ui)
                .id_u64(action_id)
                .role(kgpui::Role.Button)
                .aria_label(aria)
                .tab_index(if ready { -1 } else { 0 })
                .h(24.0)
                .px_pad(8.0)
                .flex_none()
                .rounded(8.0)
                .bg(kgpui::transparent_black())
                .hover_bg(p.tray)
                .flex_row()
                .items_center()
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui_ui::text_el(ui, action_txt).text_size(12.0).text_color(p.secondary).whitespace_nowrap())
        );
    } else if st.status == GhostStatus.Loading {
        footer = footer.child(kui_ui::text_el(ui, action_txt).text_size(12.0).text_color(p.secondary).whitespace_nowrap());
    }

    var root_el = kui_ui::div(ui)
        .id_u64(root_id)
        .role(kgpui::Role.Group)
        .aria_label(label)
        .w_full()
        .max_w(680.0)
        .flex_col();
    if st.plain {
        root_el = root_el.gap(8.0).child(editor_content).child(footer);
    } else {
        let hovered = ui.is_hovered(root_id);
        let border_col = if st.focus {
            p.line.blend(p.ink.opacity(0.5))
        } else if hovered {
            p.line.blend(p.ink.opacity(0.22))
        } else {
            p.line
        };
        root_el = root_el
            .rounded(r)
            .border_1()
            .border_color(border_col)
            .bg(p.panel)
            .child(
                kui_ui::div(ui).pt(12.0).px_pad(16.0)
                    .child(kui_ui::text_el(ui, label).text_size(12.0).line_height(20.0).text_color(p.secondary))
            )
            .child(kui_ui::div(ui).w_full().pt(14.0).px_pad(16.0).pb(4.0).child(editor_content))
            .child(footer);
        if st.focus {
            root_el = root_el.focus_ring(p.bright.opacity(0.35));
        }
    }
    root_el
}

var preview_states: GhostText[24] = [GhostText { .. }; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot_idx = if ui.preview_slot >= 0 && ui.preview_slot < 24 { ui.preview_slot } else { 0 };
    let g_demo .= preview_states[slot_idx];
    if kui_ui::begin_demo(ui, "demo:ghost_text:session", true) {
        g_demo = GhostText { .. };
    }
    init_ghost(g_demo, ui);
    let view = render_ghost_text(g_demo, ui);

    // Host-side simulated completion responder matching extra_story/ghost.rs
    if g_demo.last_event == GhostTextEvent.Request {
        let _ = push_chunk(g_demo, g_demo.event_request_id, live_completion(ui), true);
    }

    let p = kui::paint_get();
    let r = kui::surface_radius();

    kui_ui::div(ui)
        .w_full()
        .min_h(540.0)
        .p(16.0)
        .bg(p.stage)
        .flex_col()
        .items_center()
        .justify_center()
        .child(
            kui_ui::div(ui)
                .w_full()
                .max_w(520.0)
                .overflow_hidden()
                .rounded(r)
                .border_1()
                .border_color(p.line)
                .bg(p.panel)
                .flex_col()
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .flex_row()
                        .items_start()
                        .gap(10.0)
                        .px_pad(16.0)
                        .py_pad(14.0)
                        .border_b_1()
                        .border_color(p.line)
                        .child(
                            kui_ui::div(ui)
                                .mt(2.0)
                                .flex_none()
                                .child(kui::brand_mark_el(ui, kui::BrandMark.GitHub, 16.0, p.ink))
                        )
                        .child(
                            kui_ui::div(ui)
                                .flex_1()
                                .min_w_0()
                                .flex_col()
                                .gap(4.0)
                                .child(
                                    kui_ui::text_el(ui, kui::tr(
                                        ui,
                                        "Fix double charge on mid-cycle upgrades",
                                        "修复账期中途升级时的重复扣款",
                                    )).text_size(13.0).font_medium().text_color(p.ink)
                                )
                                .child(
                                    kui_ui::text_el(ui, kui::tr(
                                        ui,
                                        "Daniel Kim wants to merge 1 commit into main",
                                        "Daniel Kim 请求将 1 个提交合并至 main",
                                    )).text_size(12.0).text_color(p.secondary)
                                )
                        )
                )
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .p(16.0)
                        .child(view)
                )
        )
}
