// ReplyDraft — Reviewable reply drafting with host-owned generation and a real text editor.
// Source-to-source pure-K port of upstream KUI `registry/src/components/reply_draft.rs`
// and `apps/story/src/extra_story/inputs.rs` ("reply-draft").

namespace kui_reply_draft;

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
import primitives.brand_mark;
import primitives.field;
import primitives.editor;
import components.textarea;

struct ReplyMessage {
    sender: u8[..128] = [],
    subject: u8[..160] = [],
    body: u8[..512] = [],
}

struct ReplyHint {
    id: u8[..48] = [],
    label: u8[..96] = [],
}

enum ReplyTone {
    Neutral,
    Warm,
    Formal,
}

enum ReplyLength {
    Short,
    Medium,
    Long,
}

enum ReplyStatus {
    Idle,
    Generating,
    Ready,
    Review,
    Stopped,
    Failed,
    Inserted,
}

struct ReplyRequest {
    id: u64 = 0,
    message: ReplyMessage = ReplyMessage {},
    tone: ReplyTone = ReplyTone.Neutral,
    length: ReplyLength = ReplyLength.Medium,
    has_hint: bool = false,
    hint: ReplyHint = ReplyHint {},
    previous: u8[..512] = [],
}

enum ReplyDraftEvent {
    None,
    Requested,
    Cancelled,
    Insert,
}

fn cpy48(dst: u8[..48]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 48); if n > 0 { dst.append(src[0..n]); } }
fn cpy64(dst: u8[..64]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 64); if n > 0 { dst.append(src[0..n]); } }
fn cpy96(dst: u8[..96]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 96); if n > 0 { dst.append(src[0..n]); } }
fn cpy128(dst: u8[..128]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 128); if n > 0 { dst.append(src[0..n]); } }
fn cpy160(dst: u8[..160]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 160); if n > 0 { dst.append(src[0..n]); } }
fn cpy256(dst: u8[..256]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 256); if n > 0 { dst.append(src[0..n]); } }
fn cpy512(dst: u8[..512]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 512); if n > 0 { dst.append(src[0..n]); } }

fn message_new(sender: const u8[:], subject: const u8[:], body: const u8[:]) -> ReplyMessage {
    var m = ReplyMessage {};
    cpy128(m.sender, sender);
    cpy160(m.subject, subject);
    cpy512(m.body, body);
    m
}

fn hint_new(id: const u8[:], label: const u8[:]) -> ReplyHint {
    var h = ReplyHint {};
    cpy48(h.id, id);
    cpy96(h.label, label);
    h
}

fn messages_equal(a: const ReplyMessage&, b: const ReplyMessage&) -> bool {
    a.sender == b.sender && a.subject == b.subject && a.body == b.body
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

fn first_utf8_scalar(s: const u8[:]) -> const u8[:] {
    if s.len == 0 { return ""; }
    let b0 = s[0];
    let n: i64 = if b0 < 0x80 { 1 }
        else if b0 < 0xE0 { 2 }
        else if b0 < 0xF0 { 3 }
        else { 4 };
    let end = min(s.len, n);
    s[0..end]
}

fn set_text_if_changed(f: kui::Field&, text: const u8[:]) {
    if f.value() != text {
        f.set_value(text);
    }
}

fn normalize_newlines(src: const u8[:]) -> u8[..512] {
    var out: u8[..512] = [];
    var i: i64 = 0;
    while i < src.len && out.len < 512 {
        let ch = src[i];
        if ch == 13 {
            out.push(10);
            if i + 1 < src.len && src[i + 1] == 10 {
                i += 2;
            } else {
                i += 1;
            }
        } else {
            out.push(ch);
            i += 1;
        }
    }
    out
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

fn eid_ci(p: u64, name: const u8[:], i: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_child(p, name), i)
}

struct ReplyDraft {
    id_str: const u8[:] = "reply-draft",
    message: ReplyMessage = ReplyMessage {},
    model: u8[..64] = [],
    hints: ReplyHint[..8] = [],
    hint: i64 = -1,
    tone: ReplyTone = ReplyTone.Neutral,
    length: ReplyLength = ReplyLength.Medium,
    status: ReplyStatus = ReplyStatus.Idle,
    draft: kui_textarea::Textarea = kui_textarea::Textarea {},
    composing: bool = false,
    has_programmatic: bool = false,
    programmatic: u8[..512] = [],
    revision: u64 = 0,
    start_revision: u64 = 0,
    start_text: u8[..512] = [],
    request_seq: u64 = 0,
    active: u64 = 0,
    candidate: u8[..512] = [],
    error: u8[..256] = [],
    motion: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    last_event: ReplyDraftEvent = ReplyDraftEvent.None,
    last_request: ReplyRequest = ReplyRequest {},
    last_cancelled: u64 = 0,
    last_inserted: u8[..512] = [],
}

fn new(message: ReplyMessage, hints: const ReplyHint[:], zh: bool = false) -> ReplyDraft {
    var d = ReplyDraft {
        id_str: "reply-draft",
        message: message,
        model: [],
        hints: [],
        hint: -1,
        tone: ReplyTone.Neutral,
        length: ReplyLength.Medium,
        status: ReplyStatus.Idle,
        draft: kui_textarea::new("reply-draft-text", loc(zh, "Reply draft", "回复草稿")),
        composing: false,
        has_programmatic: false,
        programmatic: [],
        revision: 0,
        start_revision: 0,
        start_text: [],
        request_seq: 0,
        active: 0,
        candidate: [],
        error: [],
        motion: kui_ui::PhaseClock {},
        last_event: ReplyDraftEvent.None,
        last_request: ReplyRequest {},
        last_cancelled: 0,
        last_inserted: [],
    };
    let n = min(hints.len, 8);
    if n > 0 {
        d.hints.resize(n, ReplyHint {});
        var i: i64 = 0;
        while i < n {
            d.hints[i] = hints[i];
            i += 1;
        }
    }
    d
}

fn with_id(s: ReplyDraft, id_str: const u8[:]) -> ReplyDraft {
    var out = s;
    out.id_str = id_str;
    out
}

fn with_model(s: ReplyDraft, model: const u8[:]) -> ReplyDraft {
    var out = s;
    cpy64(out.model, model);
    out
}

fn status(s: const ReplyDraft&) -> ReplyStatus { s.status }
fn active_request(s: const ReplyDraft&) -> u64 { s.active }
fn value(s: const ReplyDraft&) -> const u8[:] { s.draft.value() }

fn clear_event(s: ReplyDraft&) {
    s.last_event = ReplyDraftEvent.None;
    s.last_cancelled = 0;
}

fn cancel_active(s: ReplyDraft&) {
    if s.active != 0 {
        s.last_cancelled = s.active;
        s.last_event = ReplyDraftEvent.Cancelled;
        s.active = 0;
    }
}

fn set_message(s: ReplyDraft&, message: ReplyMessage) {
    if messages_equal(s.message, message) { return; }
    cancel_active(s);
    s.message = message;
    s.candidate.resize(0);
    s.status = if s.draft.value().len == 0 { ReplyStatus.Idle } else { ReplyStatus.Ready };
}

fn on_editor_changed(s: ReplyDraft&) {
    let cur = s.draft.value();
    if s.has_programmatic {
        let same = s.programmatic == cur;
        s.has_programmatic = false;
        s.programmatic.resize(0);
        if same { return; }
    }
    s.revision += 1;
    if s.status == ReplyStatus.Inserted {
        s.status = ReplyStatus.Ready;
    }
}

fn set_value(s: ReplyDraft&, text: const u8[:]) {
    let changed = s.draft.value() != text;
    set_text_if_changed(s.draft.field, text);
    if changed {
        on_editor_changed(s);
    }
}

fn set_composing(s: ReplyDraft&, composing: bool, text: const u8[:]) {
    s.composing = composing;
    set_text_if_changed(s.draft.field, text);
}

fn generate(s: ReplyDraft&, rm: bool = false) {
    cancel_active(s);
    s.request_seq += 1;
    if s.request_seq == 0 { s.request_seq = 1; }
    s.active = s.request_seq;
    s.start_revision = s.revision;
    cpy512(s.start_text, s.draft.value());
    s.candidate.resize(0);
    s.error.resize(0);
    s.status = ReplyStatus.Generating;
    s.motion.restart(rm);

    var req = ReplyRequest {
        id: s.request_seq,
        message: s.message,
        tone: s.tone,
        length: s.length,
        has_hint: s.hint >= 0 && s.hint < s.hints.len,
        hint: if s.hint >= 0 && s.hint < s.hints.len { s.hints[s.hint] } else { ReplyHint {} },
        previous: [],
    };
    cpy512(req.previous, s.draft.value());
    s.last_request = req;
    s.last_event = ReplyDraftEvent.Requested;
}

fn set_tone(s: ReplyDraft&, tone: ReplyTone, rm: bool = false) {
    if s.tone != tone {
        s.tone = tone;
        generate(s, rm);
    }
}

fn set_length(s: ReplyDraft&, length: ReplyLength, rm: bool = false) {
    if s.length != length {
        s.length = length;
        generate(s, rm);
    }
}

fn choose_hint(s: ReplyDraft&, id: const u8[:], rm: bool = false) -> bool {
    var idx: i64 = -1;
    var i: i64 = 0;
    while i < s.hints.len {
        if s.hints[i].id == id {
            idx = i;
            break;
        }
        i += 1;
    }
    if idx < 0 { return false; }
    s.hint = idx;
    generate(s, rm);
    true
}

fn append(s: ReplyDraft&, request: u64, chunk: const u8[:]) -> bool {
    if s.active == 0 || s.active != request { return false; }
    let space = 512 - s.candidate.len;
    let n = min(chunk.len, space);
    if n > 0 { s.candidate.append(chunk[0..n]); }
    true
}

fn apply_candidate(s: ReplyDraft&) {
    let norm = normalize_newlines(s.candidate);
    if s.draft.value() != norm {
        // Editor::set_value does not defer a Changed event in pure-K,
        // so update directly without incrementing revision and leave no stale programmatic suppression.
        s.has_programmatic = false;
        s.programmatic.resize(0);
        set_text_if_changed(s.draft.field, norm);
    } else {
        s.has_programmatic = false;
        s.programmatic.resize(0);
    }
    s.candidate.resize(0);
    s.status = ReplyStatus.Ready;
}

fn finish(s: ReplyDraft&, request: u64, focused: bool = false, zh: bool = false, rm: bool = false) -> bool {
    if s.active == 0 || s.active != request { return false; }
    s.active = 0;
    if is_trimmed_empty(s.candidate) {
        cpy256(s.error, loc(zh, "No draft was returned. Try again.", "没有收到草稿，请重试。"));
        s.status = ReplyStatus.Failed;
        s.motion.restart(rm);
        return true;
    }
    if s.composing || focused || s.draft.field.editor.focused || s.revision != s.start_revision || s.draft.value() != s.start_text {
        s.status = ReplyStatus.Review;
    } else {
        apply_candidate(s);
    }
    s.motion.restart(rm);
    true
}

fn review(s: ReplyDraft&, accept: bool, rm: bool = false) -> bool {
    if s.status != ReplyStatus.Review { return false; }
    if s.composing { return false; }
    if accept {
        apply_candidate(s);
    } else {
        s.candidate.resize(0);
        s.status = ReplyStatus.Ready;
    }
    s.motion.restart(rm);
    true
}

fn fail(s: ReplyDraft&, request: u64, message: const u8[:], rm: bool = false) -> bool {
    if s.active == 0 || s.active != request { return false; }
    s.active = 0;
    cpy256(s.error, message);
    s.status = ReplyStatus.Failed;
    s.motion.restart(rm);
    true
}

fn stop(s: ReplyDraft&, rm: bool = false) {
    if s.active != 0 {
        cancel_active(s);
        s.status = ReplyStatus.Stopped;
        s.motion.restart(rm);
    }
}

fn insert(s: ReplyDraft&, rm: bool = false) -> bool {
    if s.composing { return false; }
    let val = s.draft.value();
    if is_trimmed_empty(val) { return false; }
    cancel_active(s);
    s.candidate.resize(0);
    s.status = ReplyStatus.Inserted;
    cpy512(s.last_inserted, val);
    s.last_event = ReplyDraftEvent.Insert;
    s.motion.restart(rm);
    true
}

fn tone_by_index(idx: i64) -> ReplyTone {
    match idx {
        1 => ReplyTone.Warm,
        2 => ReplyTone.Formal,
        _ => ReplyTone.Neutral,
    }
}

fn length_by_index(idx: i64) -> ReplyLength {
    match idx {
        0 => ReplyLength.Short,
        2 => ReplyLength.Long,
        _ => ReplyLength.Medium,
    }
}

fn render(s: ReplyDraft&, ui: kui_ui::Ui&) -> kui_ui::El, ReplyDraftEvent {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let zh = is_zh(ui);
    let rm = is_rm(ui);
    let sid = kui_ui::eid_hash(s.id_str);
    clear_event(s);

    // Keep editor label localized.
    s.draft.field.label = loc(zh, "Reply draft", "回复草稿");

    let action_id = kui_ui::eid_child(sid, "reply-action");
    let insert_id = kui_ui::eid_child(sid, "reply-insert");
    let accept_id = kui_ui::eid_child(sid, "reply-accept");
    let keep_id = kui_ui::eid_child(sid, "reply-keep");

    // 1. Handle hint clicks
    var hi: i64 = 0;
    while hi < s.hints.len {
        let hid = eid_ci(sid, "reply-hint", hi);
        if ui.was_clicked(hid) {
            choose_hint(s, s.hints[hi].id, rm);
        }
        hi += 1;
    }

    // 2. Handle tone radio clicks & roving keyboard navigation
    var ti: i64 = 0;
    while ti < 3 {
        let tid = eid_ci(sid, "reply-tone", ti);
        if ui.was_clicked(tid) {
            set_tone(s, tone_by_index(ti), rm);
            ui.set_focus(tid, false);
        } else if ui.is_focused(tid) {
            var ev_i: i64 = 0;
            while ev_i < ui.events.len {
                let ev = ui.events[ev_i];
                if !ev.cancelled && ev.kind == kui_ui::UiEventKind.KeyDown {
                    let key = ui.event_key_name(ev);
                    var next_t: i64 = -1;
                    if key == "Left" || key == "Up" { next_t = (ti + 2) % 3; }
                    else if key == "Right" || key == "Down" { next_t = (ti + 1) % 3; }
                    else if key == "Home" { next_t = 0; }
                    else if key == "End" { next_t = 2; }
                    if next_t >= 0 {
                        set_tone(s, tone_by_index(next_t), rm);
                        ui.set_focus(eid_ci(sid, "reply-tone", next_t), true);
                        ui.events[ev_i].cancelled = true;
                        break;
                    }
                }
                ev_i += 1;
            }
        }
        ti += 1;
    }

    // 3. Handle length radio clicks & roving keyboard navigation
    var li: i64 = 0;
    while li < 3 {
        let lid = eid_ci(sid, "reply-length", li);
        if ui.was_clicked(lid) {
            set_length(s, length_by_index(li), rm);
            ui.set_focus(lid, false);
        } else if ui.is_focused(lid) {
            var ev_i: i64 = 0;
            while ev_i < ui.events.len {
                let ev = ui.events[ev_i];
                if !ev.cancelled && ev.kind == kui_ui::UiEventKind.KeyDown {
                    let key = ui.event_key_name(ev);
                    var next_l: i64 = -1;
                    if key == "Left" || key == "Up" { next_l = (li + 2) % 3; }
                    else if key == "Right" || key == "Down" { next_l = (li + 1) % 3; }
                    else if key == "Home" { next_l = 0; }
                    else if key == "End" { next_l = 2; }
                    if next_l >= 0 {
                        set_length(s, length_by_index(next_l), rm);
                        ui.set_focus(eid_ci(sid, "reply-length", next_l), true);
                        ui.events[ev_i].cancelled = true;
                        break;
                    }
                }
                ev_i += 1;
            }
        }
        li += 1;
    }

    // 4. Action / Review / Insert clicks
    if ui.was_clicked(action_id) {
        if s.active != 0 {
            stop(s, rm);
        } else {
            generate(s, rm);
        }
    }
    if ui.was_clicked(insert_id) {
        insert(s, rm);
    }
    if s.status == ReplyStatus.Review {
        if ui.was_clicked(accept_id) {
            review(s, true, rm);
        }
        if ui.was_clicked(keep_id) {
            review(s, false, rm);
        }
    }

    // 5. Render real Textarea editor and handle live edit events
    let card_w = ui.bounds_of(sid).size.width;
    let editor_avail = if card_w > 64.0 { card_w - 48.0 } else { max(180.0, min(600.0, ui.viewport_w - 32.0) - 48.0) };
    let draft_el, draft_ev = s.draft.field.render_control(ui, editor_avail, kui::FieldCheck.None);
    if draft_ev == kui::FieldEvent.Changed {
        on_editor_changed(s);
    }

    // 6. Status opacity animation
    let m_t, m_active = s.motion.time(0.16, rm);
    if m_active { ui.request_animation_frame(); }
    let age = kui_ui::ease(m_t / 0.16);

    // 7. Build hint chips
    let selected_hint = p.panel.blend(p.bright.opacity(0.09));
    let selected_hint_hover = p.panel.blend(p.bright.opacity(0.13));
    let selected_edge = p.line.blend(p.bright.opacity(0.55));
    var hints_el = kui_ui::div(ui).flex_row().flex_wrap().gap(8.0);
    var hj: i64 = 0;
    while hj < s.hints.len {
        let sel = s.hint == hj;
        let lbl = s.hints[hj].label;
        var chip = kui::face(ui, "reply-hint", lbl, 32.0, rad, kui::Tone.Surface)
            .id_u64(eid_ci(sid, "reply-hint", hj))
            .px_pad(12.0)
            .border_1()
            .border_color(if sel { selected_edge } else { p.line })
            .line_height(20.0)
            .aria_toggled(if sel { kgpui::Toggled.True } else { kgpui::Toggled.False })
            .hover_bg(if sel { selected_hint_hover } else { p.tray })
            .child(kui_ui::text_el(ui, lbl).text_size(14.0).line_height(20.0).text_color(p.ink));
        if sel {
            chip = chip.bg(selected_hint);
        }
        hints_el = hints_el.child(chip);
        hj += 1;
    }

    // 8. Build Tone radio group
    var tone_group = kui_ui::div(ui)
        .id_u64(kui_ui::eid_child(sid, "reply-tones"))
        .role(kgpui::Role.RadioGroup)
        .aria_label(loc(zh, "Tone", "语气"))
        .flex_row()
        .flex_wrap()
        .gap(2.0);
    var tk: i64 = 0;
    while tk < 3 {
        let tone = tone_by_index(tk);
        let active = s.tone == tone;
        let lbl = match tk {
            1 => loc(zh, "Warm", "亲切"),
            2 => loc(zh, "Formal", "正式"),
            _ => loc(zh, "Neutral", "自然"),
        };
        let tid = eid_ci(sid, "reply-tone", tk);
        var btn = kui::face(ui, "reply-tone", lbl, 28.0, rad, kui::Tone.Clear)
            .id_u64(tid)
            .px_pad(12.0)
            .text_size(12.0)
            .line_height(16.0)
            .tab_index(if active { 0 } else { -1 })
            .role(kgpui::Role.RadioButton)
            .aria_toggled(if active { kgpui::Toggled.True } else { kgpui::Toggled.False })
            .child(
                kui_ui::text_el(ui, lbl)
                    .text_size(12.0)
                    .line_height(16.0)
                    .text_color(if active { p.ink } else { p.secondary })
            );
        if active {
            btn = btn.bg(p.panel).text_color(p.ink).border_1().border_color(p.line);
        } else {
            btn = btn.text_color(p.secondary).hover_bg(p.ink.opacity(0.05));
        }
        tone_group = tone_group.child(btn);
        tk += 1;
    }

    // 9. Build Length radio group
    var length_group = kui_ui::div(ui)
        .id_u64(kui_ui::eid_child(sid, "reply-lengths"))
        .role(kgpui::Role.RadioGroup)
        .aria_label(loc(zh, "Length", "长度"))
        .flex_row()
        .flex_wrap()
        .gap(2.0);
    var lk: i64 = 0;
    while lk < 3 {
        let length = length_by_index(lk);
        let active = s.length == length;
        let lbl = match lk {
            0 => loc(zh, "Short", "简短"),
            2 => loc(zh, "Long", "详细"),
            _ => loc(zh, "Medium", "适中"),
        };
        let lid = eid_ci(sid, "reply-length", lk);
        var btn = kui::face(ui, "reply-length", lbl, 28.0, rad, kui::Tone.Clear)
            .id_u64(lid)
            .px_pad(12.0)
            .text_size(12.0)
            .line_height(16.0)
            .tab_index(if active { 0 } else { -1 })
            .role(kgpui::Role.RadioButton)
            .aria_toggled(if active { kgpui::Toggled.True } else { kgpui::Toggled.False })
            .child(
                kui_ui::text_el(ui, lbl)
                    .text_size(12.0)
                    .line_height(16.0)
                    .text_color(if active { p.ink } else { p.secondary })
            );
        if active {
            btn = btn.bg(p.panel).text_color(p.ink).border_1().border_color(p.line);
        } else {
            btn = btn.text_color(p.secondary).hover_bg(p.ink.opacity(0.05));
        }
        length_group = length_group.child(btn);
        lk += 1;
    }

    // 10. Status text & footer actions
    let status_lbl = match s.status {
        Idle => loc(zh, "Ready to draft", "可以生成草稿"),
        Generating => loc(zh, "Drafting", "正在起草"),
        Ready => loc(zh, "Draft ready", "草稿已就绪"),
        Review => loc(zh, "Review new draft", "请确认新草稿"),
        Stopped => loc(zh, "Stopped", "已停止"),
        Failed => loc(zh, "Failed", "失败"),
        Inserted => loc(zh, "Inserted", "已插入"),
    };

    var actions = kui_ui::div(ui).flex_row().flex_wrap().gap(6.0);
    if s.active != 0 {
        let stop_lbl = loc(zh, "Stop", "停止");
        actions = actions.child(
            kui::face(ui, "reply-action", stop_lbl, 36.0, rad, kui::Tone.Surface)
                .id_u64(action_id)
                .px_pad(10.0)
                .border_1()
                .border_color(p.line)
                .hover_bg(p.hover)
                .child(kui_ui::text_el(ui, stop_lbl).text_size(14.0).font_medium().text_color(p.ink))
        );
    } else {
        let act_lbl = if s.status == ReplyStatus.Failed || s.status == ReplyStatus.Stopped {
            loc(zh, "Try again", "重试")
        } else {
            loc(zh, "Generate", "生成草稿")
        };
        actions = actions.child(
            kui::face(ui, "reply-action", act_lbl, 36.0, rad, kui::Tone.Surface)
                .id_u64(action_id)
                .px_pad(10.0)
                .border_1()
                .border_color(p.line)
                .hover_bg(p.hover)
                .child(kui_ui::text_el(ui, act_lbl).text_size(14.0).font_medium().text_color(p.ink))
        );
    }
    actions = actions.child(
        kui::face(ui, "reply-insert", loc(zh, "Insert draft", "插入草稿"), 36.0, rad, kui::Tone.Primary)
            .id_u64(insert_id)
            .min_w(88.0)
            .px_pad(12.0)
            .hover_bg(kui::primary_hover(p, 0.12))
            .child(kui_ui::text_el(ui, loc(zh, "Insert", "插入")).text_size(14.0).font_medium().text_color(p.inverse))
    );

    // 11. Build Draft section
    var draft_sec = kui_ui::div(ui)
        .mt(8.0)
        .pt(24.0)
        .border_t_1()
        .border_color(p.line)
        .flex_col()
        .gap(12.0)
        .child(hints_el);

    if s.model.len > 0 {
        let brand, has_brand = kui::infer_app_brand(s.model);
        var model_row = kui_ui::div(ui)
            .flex_row()
            .items_center()
            .gap(6.0);
        if has_brand {
            model_row = model_row.child(kui::brand_mark_el(ui, brand, 14.0, p.ink));
        }
        model_row = model_row.child(
            kui_ui::text_el(ui, s.model).text_size(12.0).text_color(p.secondary)
        );
        draft_sec = draft_sec.child(model_row);
    }

    draft_sec = draft_sec
        .child(draft_el)
        .child(
            kui_ui::div(ui)
                .border_t_1()
                .border_color(p.line)
                .p(8.0)
                .flex_row()
                .flex_wrap()
                .items_center()
                .gap(8.0)
                .child(tone_group)
                .child(kui_ui::div(ui).w(1.0).h(16.0).flex_none().bg(p.line))
                .child(length_group)
        );

    // 12. Build root card
    var aria_buf: u8[..192] = [];
    aria_buf.append(loc(zh, "Message from", "来信"));
    aria_buf.append(": ");
    let s_rem = min(s.message.sender.len, 192 - aria_buf.len);
    if s_rem > 0 { aria_buf.append(s.message.sender[0..s_rem]); }

    var root = kui_ui::div(ui)
        .id_u64(sid)
        .role(kgpui::Role.Article)
        .aria_label(aria_buf)
        .w_full()
        .max_w(600.0)
        .rounded(rad)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .p(24.0)
        .flex_col()
        .gap(16.0)
        .child(
            kui_ui::text_el(ui, s.message.subject)
                .text_size(16.0)
                .line_height(24.0)
                .font_medium()
                .text_color(p.ink)
        )
        .child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(12.0)
                .child(
                    kui_ui::div(ui)
                        .w(36.0)
                        .h(36.0)
                        .rounded(18.0)
                        .bg(p.tray)
                        .flex_none()
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .overflow_hidden()
                        .child(
                            kui_ui::text_el(ui, first_utf8_scalar(s.message.sender))
                                .text_size(14.0)
                                .font_medium()
                                .text_color(p.ink)
                        )
                )
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .child(
                            kui_ui::text_el(ui, s.message.sender)
                                .text_size(14.0)
                                .line_height(20.0)
                                .font_medium()
                                .text_color(p.ink)
                        )
                )
        )
        .child(
            kui_ui::div(ui)
                .pl(48.0)
                .child(
                    kui_ui::text_el(ui, s.message.body)
                        .text_size(14.0)
                        .line_height(22.0)
                        .text_color(p.secondary)
                )
        )
        .child(draft_sec);

    if s.candidate.len > 0 && (s.status == ReplyStatus.Generating || s.status == ReplyStatus.Review || s.status == ReplyStatus.Stopped) {
        root = root.child(
            kui_ui::div(ui)
                .rounded(rad)
                .bg(p.tray)
                .p(10.0)
                .flex_col()
                .gap(4.0)
                .child(
                    kui_ui::text_el(ui, loc(zh, "New draft preview", "新草稿预览"))
                        .text_size(12.0)
                        .line_height(16.0)
                        .text_color(p.secondary)
                )
                .child(
                    kui_ui::text_el(ui, s.candidate)
                        .text_size(14.0)
                        .line_height(22.0)
                        .text_color(p.ink)
                )
        );
    }

    if s.status == ReplyStatus.Review {
        let acc_lbl = loc(zh, "Use new draft", "使用新草稿");
        let keep_lbl = loc(zh, "Keep my draft", "保留我的草稿");
        root = root.child(
            kui_ui::div(ui)
                .flex_row()
                .flex_wrap()
                .gap(8.0)
                .child(
                    kui::face(ui, "reply-accept", acc_lbl, 36.0, rad, kui::Tone.Surface)
                        .id_u64(accept_id)
                        .px_pad(10.0)
                        .border_1()
                        .border_color(p.line)
                        .hover_bg(p.hover)
                        .child(kui_ui::text_el(ui, acc_lbl).text_size(14.0).font_medium().text_color(p.ink))
                )
                .child(
                    kui::face(ui, "reply-keep", keep_lbl, 36.0, rad, kui::Tone.Clear)
                        .id_u64(keep_id)
                        .px_pad(10.0)
                        .hover_bg(p.hover)
                        .child(kui_ui::text_el(ui, keep_lbl).text_size(14.0).font_medium().text_color(p.ink))
                )
        );
    }

    if s.status == ReplyStatus.Failed {
        root = root.child(
            kui_ui::div(ui)
                .id_u64(kui_ui::eid_child(sid, "reply-error"))
                .role(kgpui::Role.Alert)
                .child(
                    kui_ui::text_el(ui, s.error)
                        .text_size(14.0)
                        .line_height(22.0)
                        .text_color(p.danger)
                )
        );
    }

    root = root.child(
        kui_ui::div(ui)
            .flex_row()
            .flex_wrap()
            .items_center()
            .justify_between()
            .gap(8.0)
            .child(
                kui_ui::div(ui)
                    .id_u64(kui_ui::eid_child(sid, "reply-status"))
                    .role(kgpui::Role.Status)
                    .opacity(age)
                    .child(
                        kui_ui::text_el(ui, status_lbl)
                            .text_size(12.0)
                            .line_height(16.0)
                            .text_color(p.secondary)
                    )
            )
            .child(actions)
    );

    return root, s.last_event;
}

// ---- Demo host (extra_story/inputs.rs "reply-draft") ----

struct ReplyDemo {
    draft: ReplyDraft = ReplyDraft {},
    fail_next: bool = false,
    inserted_note: bool = false,
    gen_req: u64 = 0,
    gen_start: f64 = -1.0,
    gen_sent: i64 = 0,
    gen_tone: ReplyTone = ReplyTone.Neutral,
    gen_length: ReplyLength = ReplyLength.Medium,
    gen_hint_id: u8[..48] = [],
}

var demo_slots: ReplyDemo[24] = [ReplyDemo {}; 24];

fn demo_chunk(zh: bool, hint_id: const u8[:], tone: ReplyTone, length: ReplyLength, idx: i64) -> const u8[:] {
    if idx == 0 {
        return match tone {
            Formal => loc(zh, "Dear Diana,\n\n", "您好，\n\n"),
            Warm => loc(zh, "Hi Diana, great to hear from you.\n\n", "你好，很高兴收到你的消息。\n\n"),
            Neutral => loc(zh, "Hi Diana,\n\n", "你好，\n\n"),
        };
    }
    if idx == 1 {
        if hint_id == "friday" {
            return loc(zh, "I have a conflict Thursday. Would Friday work for you?", "周四我有其他安排，周五方便吗？");
        }
        if hint_id == "sso" {
            return loc(zh, "Could you share which identity provider you use for single sign-on?", "能否先告诉我你们的单点登录服务商？");
        }
        return loc(
            zh,
            "Thursday afternoon works. I can review the new seats and single sign-on options before we meet.",
            "周四下午合适。我会提前准备新增席位和单点登录的资料。",
        );
    }
    if idx == 2 {
        return match length {
            Short => "",
            Long => loc(
                zh,
                " Please let me know if there is anything else we should discuss beforehand.",
                "如果还有需要提前讨论的内容，欢迎随时告诉我。",
            ),
            Medium => loc(zh, " Looking forward to it.", "期待后续沟通。"),
        };
    }
    loc(zh, "\n\nThank you!", "\n\n谢谢！")
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let zh = is_zh(ui);
    let rm = is_rm(ui);
    let p = kui::paint_get();
    let st .= demo_slots[ui.preview_slot];

    if ui.begin_demo("demo:reply-draft", true) {
        let msg = message_new(
            "Diana Foster",
            loc(zh, "Plan upgrade", "套餐升级"),
            loc(
                zh,
                "We are adding twenty seats this month and want single sign-on before rollout. Do you have time Thursday afternoon to walk through the options?",
                "本月我们将新增二十个席位，并希望上线前启用单点登录。周四下午方便一起看方案吗？",
            ),
        );
        let hints: ReplyHint[3] = [
            hint_new("thursday", loc(zh, "Thursday works", "周四可以")),
            hint_new("friday", loc(zh, "Suggest Friday", "建议周五")),
            hint_new("sso", loc(zh, "Ask about SSO", "询问单点登录")),
        ];
        st = ReplyDemo {
            draft: new(msg, hints[..], zh).with_id("reply-draft-demo").with_model("Claude Sonnet 5.5"),
            fail_next: false,
            inserted_note: false,
            gen_req: 0,
            gen_start: -1.0,
            gen_sent: 0,
            gen_tone: ReplyTone.Neutral,
            gen_length: ReplyLength.Medium,
            gen_hint_id: [],
        };
        // Pre-fill initial ready sample draft matching upstream story.
        st.draft.hint = 0;
        var init_buf: u8[..512] = [];
        var ci: i64 = 0;
        while ci < 4 {
            let chunk = demo_chunk(zh, "thursday", ReplyTone.Neutral, ReplyLength.Medium, ci);
            let rem = min(chunk.len, 512 - init_buf.len);
            if rem > 0 { init_buf.append(chunk[0..rem]); }
            ci += 1;
        }
        set_text_if_changed(st.draft.draft.field, init_buf);
        st.draft.status = ReplyStatus.Ready;
    }

    let fail_id = kui_ui::eid_hash("reply-example-fail");
    if ui.was_clicked(fail_id) {
        st.fail_next = !st.fail_next;
    }

    // Advance simulated stream (550ms lead + 4 * 180ms chunks)
    let now = kui_ui::now_secs();
    if st.gen_req != 0 && st.draft.active_request() == st.gen_req {
        let elapsed = now - st.gen_start;
        if rm || elapsed >= 0.55 {
            if st.fail_next {
                st.fail_next = false;
                fail(st.draft, st.gen_req, loc(zh, "Sample draft failed. Try again.", "样例草稿生成失败，请重试。"), rm);
                st.gen_req = 0;
                st.gen_start = -1.0;
            } else {
                let target_chunks: i64 = if rm { 4 } else { min(4, (((elapsed - 0.55) / 0.18) as i64) + 1) };
                while st.gen_sent < target_chunks {
                    let chunk = demo_chunk(zh, st.gen_hint_id, st.gen_tone, st.gen_length, st.gen_sent);
                    append(st.draft, st.gen_req, chunk);
                    st.gen_sent += 1;
                }
                if rm || elapsed >= 0.55 + 4.0 * 0.18 {
                    finish(st.draft, st.gen_req, false, zh, rm);
                    st.gen_req = 0;
                    st.gen_start = -1.0;
                } else {
                    ui.request_animation_frame();
                }
            }
        } else {
            ui.request_animation_frame();
        }
    } else if st.gen_req != 0 {
        st.gen_req = 0;
        st.gen_start = -1.0;
    }

    let card, ev = render(st.draft, ui);
    if ev == ReplyDraftEvent.Requested {
        st.inserted_note = false;
        st.gen_req = st.draft.last_request.id;
        st.gen_start = now;
        st.gen_sent = 0;
        st.gen_tone = st.draft.last_request.tone;
        st.gen_length = st.draft.last_request.length;
        if st.draft.last_request.has_hint {
            cpy48(st.gen_hint_id, st.draft.last_request.hint.id);
        } else {
            st.gen_hint_id.resize(0);
        }
        ui.request_animation_frame();
    } else if ev == ReplyDraftEvent.Cancelled {
        st.gen_req = 0;
        st.gen_start = -1.0;
    } else if ev == ReplyDraftEvent.Insert {
        st.inserted_note = true;
        st.gen_req = 0;
        st.gen_start = -1.0;
    }

    let fail_lbl = if st.fail_next {
        loc(zh, "Next request will fail", "下次请求将失败")
    } else {
        loc(zh, "Simulate a failed request", "模拟一次请求失败")
    };

    var root = kui_ui::div(ui)
        .w_full()
        .max_w(600.0)
        .flex_col()
        .gap(10.0)
        .child(card)
        .child(
            kui::face(ui, "reply-example-fail", fail_lbl, 28.0, kui::surface_radius(), kui::Tone.Clear)
                .id_u64(fail_id)
                .px_pad(6.0)
                .justify_start()
                .text_size(12.0)
                .child(
                    kui_ui::text_el(ui, fail_lbl)
                        .text_size(12.0)
                        .text_color(if st.fail_next { p.danger } else { p.secondary })
                )
        );

    if st.inserted_note {
        root = root.child(
            kui_ui::text_el(ui, loc(zh, "Sample inserted; no message sent.", "已触发样例插入，未发送消息。"))
                .text_size(12.0)
                .text_color(p.secondary)
        );
    }

    root
}
