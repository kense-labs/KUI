// AgentHandoff — Host-controlled assistant-to-human handoff conversation with async transfer
// & send gates, draft-preservation guard, animated collapsible summary, scrollable thread,
// inline multiline composer, and full ARIA.
// Exact 1:1 pure-K port of KUI registry/src/components/agent_handoff.rs
// and apps/story/src/extra_story/agent_handoff.rs.

namespace kui_agent_handoff;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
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
import primitives.editor;

enum HandoffStage {
    Assistant,
    Transferring,
    Connected,
    Unavailable,
    Resolved,
}

enum HandoffAuthor {
    Customer,
    Assistant,
    Agent,
}

struct HandoffMessage {
    id: u8[..48] = [],
    author: HandoffAuthor = HandoffAuthor.Customer,
    text: u8[..256] = [],
    time: u8[..24] = [],
    after_handoff: bool = false,
}

struct HandoffField {
    name: u8[..48] = [],
    val: u8[..96] = [],
}

struct HandoffSummary {
    issue: u8[..160] = [],
    fields: HandoffField[..24] = [],
}

enum AgentHandoffEventKind {
    None,
    Request,
    Cancel,
    Send,
    CancelSend,
}

struct AgentHandoffEvent {
    kind: AgentHandoffEventKind = AgentHandoffEventKind.None,
    ticket: u64 = 0,
    text: u8[..256] = [],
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

fn draft_is_unchanged(has_sent: bool, sent: const u8[:], current: const u8[:]) -> bool {
    has_sent && sent == current
}

struct AgentHandoff {
    title: u8[..96] = [],
    subtitle: u8[..96] = [],
    assistant_model: u8[..64] = [],
    task: u8[..96] = [],
    summary: HandoffSummary = HandoffSummary {},
    messages: HandoffMessage[..48] = [],
    stage: HandoffStage = HandoffStage.Assistant,
    agent: u8[..64] = [],
    estimate: u8[..96] = [],
    error: u8[..160] = [],
    summary_open: bool = true,
    summary_motion: kui_ui::Slide = kui_ui::Slide {},
    summary_height: f32 = 80.0,
    transfer: RequestGate = RequestGate {},
    sending: RequestGate = RequestGate {},
    has_sent_text: bool = false,
    sent_text: u8[..256] = [],
    send_error: u8[..160] = [],
    composer: kui::Editor = kui::Editor { id: 0, .. },
    previous_count: i64 = 0,
    last_event: AgentHandoffEvent = AgentHandoffEvent {},
    // Demo-only simulation state
    demo_zh: bool = false,
    demo_unavailable: bool = false,
    demo_transfer_tk: u64 = 0,
    demo_transfer_at: f64 = 0.0,
    demo_send_tk: u64 = 0,
    demo_send_at: f64 = 0.0,
    demo_send_text: u8[..256] = [],
    demo_msg_seq: i64 = 10,
}

fn cpy24(dst: u8[..24]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    while i < min(s.len, 24) { dst.push(s[i]); i += 1; }
}
fn cpy48(dst: u8[..48]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    while i < min(s.len, 48) { dst.push(s[i]); i += 1; }
}
fn cpy64(dst: u8[..64]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    while i < min(s.len, 64) { dst.push(s[i]); i += 1; }
}
fn cpy96(dst: u8[..96]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    while i < min(s.len, 96) { dst.push(s[i]); i += 1; }
}
fn cpy160(dst: u8[..160]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    while i < min(s.len, 160) { dst.push(s[i]); i += 1; }
}
fn cpy256(dst: u8[..256]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    while i < min(s.len, 256) { dst.push(s[i]); i += 1; }
}

fn handoff_message_new(id: const u8[:], author: HandoffAuthor, text: const u8[:]) -> HandoffMessage {
    var m = HandoffMessage { author: author, after_handoff: false, .. };
    cpy48(m.id, id);
    cpy256(m.text, text);
    m
}

fn with_after_handoff(m: HandoffMessage) -> HandoffMessage {
    HandoffMessage { after_handoff: true, ..m }
}

fn with_time(m: HandoffMessage, tm: const u8[:]) -> HandoffMessage {
    var out = m;
    cpy24(out.time, tm);
    out
}

fn handoff_field_new(name: const u8[:], val: const u8[:]) -> HandoffField {
    var f = HandoffField {};
    cpy48(f.name, name);
    cpy96(f.val, val);
    f
}

fn handoff_summary_new(issue: const u8[:]) -> HandoffSummary {
    var s = HandoffSummary {};
    cpy160(s.issue, issue);
    s
}

fn clone_summary(src: const HandoffSummary&) -> HandoffSummary {
    var out = HandoffSummary {};
    cpy160(out.issue, src.issue);
    out.fields.resize(src.fields.len, HandoffField {});
    var i: i64 = 0;
    while i < src.fields.len { out.fields[i] = src.fields[i]; i += 1; }
    out
}

fn new(title: const u8[:], task: const u8[:], summary: const HandoffSummary&) -> AgentHandoff {
    var st = AgentHandoff {
        stage: HandoffStage.Assistant,
        summary_open: true,
        summary_motion: kui_ui::slide_new(1.0),
        summary_height: 80.0,
        composer: kui::editor_new("handoff-composer", kui::InputMode.InlineMulti, "Write a message…"),
        ..
    };
    cpy96(st.title, title);
    cpy96(st.task, task);
    st.summary = clone_summary(summary);
    st
}

fn with_subtitle(st: AgentHandoff, sub: const u8[:]) -> AgentHandoff {
    var out = st;
    cpy96(out.subtitle, sub);
    out
}

fn with_assistant_model(st: AgentHandoff, model: const u8[:]) -> AgentHandoff {
    var out = st;
    cpy64(out.assistant_model, model);
    out
}

fn with_estimate(st: AgentHandoff, est: const u8[:]) -> AgentHandoff {
    var out = st;
    cpy96(out.estimate, est);
    out
}

fn set_messages(st: AgentHandoff&, msgs: const HandoffMessage[:]) {
    st.messages.resize(msgs.len, HandoffMessage {});
    var i: i64 = 0;
    while i < msgs.len { st.messages[i] = msgs[i]; i += 1; }
}

fn append_message(st: AgentHandoff&, msg: const HandoffMessage&) -> bool {
    var i: i64 = 0;
    while i < st.messages.len {
        if st.messages[i].id == msg.id { return false; }
        i += 1;
    }
    st.messages.push(msg);
    true
}

fn set_summary(st: AgentHandoff&, summary: const HandoffSummary&) {
    st.summary = clone_summary(summary);
}

fn stage(st: const AgentHandoff&) -> HandoffStage {
    st.stage
}

fn request_human(st: AgentHandoff&) {
    if (st.stage != HandoffStage.Assistant && st.stage != HandoffStage.Unavailable) || st.transfer.has_active {
        return;
    }
    let tk = gate_begin(st.transfer);
    st.stage = HandoffStage.Transferring;
    st.error.resize(0);
    st.last_event = AgentHandoffEvent { kind: AgentHandoffEventKind.Request, ticket: tk, .. };
}

fn cancel_transfer(st: AgentHandoff&) {
    let tk, ok = gate_cancel(st.transfer);
    if ok {
        st.stage = HandoffStage.Assistant;
        st.last_event = AgentHandoffEvent { kind: AgentHandoffEventKind.Cancel, ticket: tk, .. };
    }
}

fn connect(st: AgentHandoff&, ticket: u64, agent: const u8[:]) -> bool {
    if st.stage != HandoffStage.Transferring || !gate_settle(st.transfer, ticket) {
        return false;
    }
    cpy64(st.agent, agent);
    st.stage = HandoffStage.Connected;
    true
}

fn fail_transfer(st: AgentHandoff&, ticket: u64, error: const u8[:]) -> bool {
    if st.stage != HandoffStage.Transferring || !gate_settle(st.transfer, ticket) {
        return false;
    }
    cpy160(st.error, error);
    st.stage = HandoffStage.Unavailable;
    true
}

fn set_resolved(st: AgentHandoff&, resolved: bool) {
    if st.stage == HandoffStage.Connected || st.stage == HandoffStage.Resolved {
        st.stage = if resolved { HandoffStage.Resolved } else { HandoffStage.Connected };
    }
}

fn send_draft(st: AgentHandoff&) {
    if st.stage == HandoffStage.Resolved || st.sending.has_active { return; }
    let raw = kui::text_value(st.composer);
    var a: i64 = 0;
    var b = raw.len;
    while a < b && (raw[a] == ' ' || raw[a] == 9 || raw[a] == 10 || raw[a] == 13) { a += 1; }
    while b > a && (raw[b - 1] == ' ' || raw[b - 1] == 9 || raw[b - 1] == 10 || raw[b - 1] == 13) { b -= 1; }
    if b <= a { return; }
    let tk = gate_begin(st.sending);
    st.has_sent_text = true;
    cpy256(st.sent_text, raw);
    st.send_error.resize(0);
    var ev = AgentHandoffEvent { kind: AgentHandoffEventKind.Send, ticket: tk, .. };
    cpy256(ev.text, raw[a..b]);
    st.last_event = ev;
}

fn cancel_send(st: AgentHandoff&) {
    let tk, ok = gate_cancel(st.sending);
    if ok {
        st.has_sent_text = false;
        st.sent_text.resize(0);
        st.last_event = AgentHandoffEvent { kind: AgentHandoffEventKind.CancelSend, ticket: tk, .. };
    }
}

fn finish_send_ok(st: AgentHandoff&, ticket: u64) -> bool {
    if !gate_settle(st.sending, ticket) { return false; }
    let had = st.has_sent_text;
    let sent = st.sent_text;
    st.has_sent_text = false;
    st.sent_text.resize(0);
    if draft_is_unchanged(had, sent, kui::text_value(st.composer)) {
        kui::set_text(st.composer, "");
    }
    st.send_error.resize(0);
    true
}

fn finish_send_err(st: AgentHandoff&, ticket: u64, error: const u8[:]) -> bool {
    if !gate_settle(st.sending, ticket) { return false; }
    st.has_sent_text = false;
    st.sent_text.resize(0);
    cpy160(st.send_error, error);
    true
}

fn match_assistant_brand(model: const u8[:]) -> kui::BrandMark, bool {
    var lower: u8[..64] = [];
    var i: i64 = 0;
    while i < model.len && lower.len < 64 {
        let b = model[i];
        if b >= 'A' && b <= 'Z' { lower.push(b + 32); } else { lower.push(b); }
        i += 1;
    }
    if lower == "claude" || (lower.len >= 7 && lower[0..7] == "claude ") { return kui::BrandMark.Claude, true; }
    if lower == "openai" || (lower.len >= 4 && (lower[0..4] == "gpt-" || lower[0..4] == "gpt ")) { return kui::BrandMark.OpenAi, true; }
    if lower == "gemini" || (lower.len >= 7 && lower[0..7] == "gemini ") { return kui::BrandMark.Gemini, true; }
    if lower == "kense" || lower == "kense assistant" { return kui::BrandMark.Kense, true; }
    return kui::BrandMark.Kense, false;
}

fn render_message(ui: kui_ui::Ui&, m: const HandoffMessage&, st: const AgentHandoff&, p: kui::Paint, rad: f32) -> kui_ui::El {
    let own = m.author == HandoffAuthor.Customer;
    let author_name: const u8[:] = if m.author == HandoffAuthor.Customer {
        kui::tr(ui, "You", "你")
    } else if m.author == HandoffAuthor.Assistant {
        kui::tr(ui, "Assistant", "智能助手")
    } else {
        st.agent
    };

    var meta = kui_ui::div(ui).min_h(28.0).flex_row().items_center().gap(6.0);
    if m.author == HandoffAuthor.Assistant && st.assistant_model.len > 0 {
        let bm, has_bm = match_assistant_brand(st.assistant_model);
        if has_bm { meta = meta.child(kui::brand_mark_el(ui, bm, 14.0, p.ink)); }
    }
    let meta_str = if m.author == HandoffAuthor.Assistant && st.assistant_model.len > 0 {
        if m.time.len > 0 { str(author_name, " ", st.assistant_model, " ", m.time) }
        else { str(author_name, " ", st.assistant_model) }
    } else if m.time.len > 0 {
        str(author_name, " ", m.time)
    } else {
        str(author_name)
    };
    meta = meta.child(kui_ui::text_el(ui, meta_str).text_size(12.0).line_height(16.0).text_color(p.secondary));

    var col = kui_ui::div(ui).w_full().flex_col().gap(3.0);
    if own { col = col.items_end(); } else { col = col.items_start(); }
    col.child(meta)
        .child(
            kui_ui::div(ui)
                .max_w(440.0)
                .min_h(36.0)
                .py_pad(8.0)
                .px_pad(12.0)
                .rounded(rad)
                .bg(if own { p.bright } else { p.tray })
                .flex_row()
                .items_center()
                .child(kui_ui::text_el(ui, m.text).text_size(14.0).line_height(20.0).text_color(if own { p.inverse } else { p.ink }))
        )
}

fn render(st: AgentHandoff&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;

    let req_id = kui_ui::eid_hash("handoff-request");
    let cancel_id = kui_ui::eid_hash("handoff-cancel");
    let retry_id = kui_ui::eid_hash("handoff-retry");
    let sum_tog_id = kui_ui::eid_hash("handoff-summary-toggle");
    let sum_body_id = kui_ui::eid_hash("handoff-summary-body");
    let send_id = kui_ui::eid_hash("handoff-send");
    let thread_id = kui_ui::eid_hash("handoff-thread");

    st.last_event = AgentHandoffEvent {};

    // Handle composer input & button clicks
    if st.stage != HandoffStage.Resolved {
        let ev = st.composer.handle_input(ui);
        if ev == kui::EditEvent.Submitted {
            send_draft(st);
        }
        if ui.was_clicked(send_id) {
            if st.sending.has_active { cancel_send(st); } else { send_draft(st); }
        }
    }
    if ui.was_clicked(req_id) || ui.was_clicked(retry_id) {
        request_human(st);
    }
    if ui.was_clicked(cancel_id) {
        cancel_transfer(st);
    }
    if ui.was_clicked(sum_tog_id) {
        st.summary_open = !st.summary_open;
        st.summary_motion.duration(if st.summary_open { 1.0 } else { 0.0 }, 0.24, rm);
    }

    // Sample summary expand motion + measure real body height
    let sum_val, sum_moving = st.summary_motion.value(rm);
    if sum_moving { ui.request_animation_frame(); }
    let progress = kui_ui::clamp01(sum_val);

    let measured_sh = ui.bounds_of(sum_body_id).size.height;
    if measured_sh > 0.0 && abs(measured_sh - st.summary_height) > 0.5 {
        st.summary_height = measured_sh;
        ui.request_animation_frame();
    }

    let stage_lbl = match st.stage {
        Assistant => kui::tr(ui, "Assistant", "智能助手"),
        Transferring => kui::tr(ui, "Connecting", "正在转接"),
        Connected => kui::tr(ui, "Connected", "已接入"),
        Unavailable => kui::tr(ui, "No one available", "暂时无人接入"),
        Resolved => kui::tr(ui, "Resolved", "已解决"),
    };
    let dot_col = match st.stage {
        Connected => p.success,
        Resolved => p.success,
        Unavailable => p.danger,
        Transferring => p.bright,
        Assistant => p.secondary,
    };

    // Scrollable thread
    var thread = kui_ui::div(ui)
        .id_u64(thread_id)
        .role(kgpui::Role.Region)
        .aria_label(kui::tr(ui, "Conversation", "对话"))
        .tab_index(0)
        .flex_1()
        .min_h(0.0)
        .w_full()
        .overflow_y_scroll()
        .pt(20.0)
        .pr(20.0)
        .pb(20.0)
        .pl(12.0)
        .flex_col()
        .gap(12.0)
        .focus_ring(p.focus);

    var i: i64 = 0;
    while i < st.messages.len {
        if !st.messages[i].after_handoff {
            thread = thread.child(render_message(ui, st.messages[i], st, p, rad));
        }
        i += 1;
    }

    if st.stage == HandoffStage.Assistant {
        let req_lbl = kui::tr(ui, "Talk to a person", "转人工客服");
        thread = thread.child(
            kui_ui::div(ui).w_full().flex_row().items_center().child(
                kui_ui::div(ui)
                    .id_u64(req_id)
                    .role(kgpui::Role.Button)
                    .aria_label(req_lbl)
                    .tab_index(0)
                    .h(36.0)
                    .pl(12.0)
                    .pr(14.0)
                    .rounded(rad)
                    .bg(p.panel)
                    .hover_bg(p.tray)
                    .flex_row()
                    .items_center()
                    .gap(8.0)
                    .cursor_pointer()
                    .focus_ring(p.focus)
                    .child(kui::glyph_icon(ui, kui::Glyph.User, 15.0, p.ink))
                    .child(kui_ui::text_el(ui, req_lbl).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap())
            )
        );
    } else {
        let card_icon = match st.stage {
            Transferring => kui::Glyph.Clock,
            Connected => kui::Glyph.User,
            Unavailable => kui::Glyph.Alert,
            Resolved => kui::Glyph.Check,
            Assistant => kui::Glyph.User,
        };
        let card_title = match st.stage {
            Transferring => kui::tr(ui, "Connecting to a person", "正在连接人工客服"),
            Connected => kui::tr(ui, "Connected to a person", "已连接人工客服"),
            Unavailable => kui::tr(ui, "No one is available right now", "暂时无人接入"),
            Resolved => kui::tr(ui, "Conversation resolved", "对话已解决"),
            Assistant => kui::tr(ui, "Assistant", "智能助手"),
        };

        var card = kui_ui::div(ui)
            .w_full()
            .rounded(rad)
            .border_1()
            .border_color(p.line)
            .bg(p.stage)
            .flex_col()
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .min_h(62.0)
                    .pt(12.0)
                    .pr(12.0)
                    .pb(12.0)
                    .pl(16.0)
                    .flex_row()
                    .items_center()
                    .gap(10.0)
                    .child(kui::glyph_icon(ui, card_icon, 16.0, p.secondary))
                    .child(kui_ui::text_el(ui, card_title).text_size(14.0).font_medium().text_color(p.ink))
            );

        if st.stage == HandoffStage.Transferring {
            if st.estimate.len > 0 {
                card = card.child(
                    kui_ui::div(ui).px_pad(16.0).child(
                        kui_ui::text_el(ui, st.estimate).text_size(12.0).text_color(p.secondary)
                    )
                );
            }
            card = card.child(
                kui_ui::div(ui).px_pad(8.0).flex_row().items_center().child(
                    kui_ui::div(ui)
                        .id_u64(cancel_id)
                        .role(kgpui::Role.Button)
                        .aria_label(kui::tr(ui, "Cancel transfer", "取消转接"))
                        .tab_index(0)
                        .h(32.0)
                        .px_pad(8.0)
                        .rounded(8.0)
                        .hover_bg(p.hover)
                        .flex_row()
                        .items_center()
                        .cursor_pointer()
                        .focus_ring(p.focus)
                        .child(kui_ui::text_el(ui, kui::tr(ui, "Cancel", "取消")).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap())
                )
            );
        } else if st.stage == HandoffStage.Unavailable {
            if st.error.len > 0 {
                card = card.child(
                    kui_ui::div(ui)
                        .id("handoff-error")
                        .role(kgpui::Role.Alert)
                        .px_pad(16.0)
                        .child(kui_ui::text_el(ui, st.error).text_size(12.0).text_color(p.danger))
                );
            }
            card = card.child(
                kui_ui::div(ui).px_pad(12.0).py_pad(4.0).flex_row().items_center().child(
                    kui_ui::div(ui)
                        .id_u64(retry_id)
                        .role(kgpui::Role.Button)
                        .aria_label(kui::tr(ui, "Try again", "重试"))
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
                        .child(kui_ui::text_el(ui, kui::tr(ui, "Try again", "重试")).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap())
                )
            );
        } else if (st.stage == HandoffStage.Connected || st.stage == HandoffStage.Resolved) && st.agent.len > 0 {
            card = card.child(
                kui_ui::div(ui).px_pad(16.0).child(
                    kui_ui::text_el(ui, st.agent).text_size(12.0).text_color(p.secondary)
                )
            );
        }

        // Shared summary toggle (no border, no chevron icon)
        let sum_lbl = kui::tr(ui, "Shared summary", "共享摘要");
        card = card.child(
            kui_ui::div(ui)
                .id_u64(sum_tog_id)
                .role(kgpui::Role.Button)
                .aria_label(sum_lbl)
                .expanded(st.summary_open)
                .tab_index(0)
                .w_full()
                .h(32.0)
                .py_pad(8.0)
                .pl(16.0)
                .pr(12.0)
                .rounded(8.0)
                .hover_bg(p.tray.opacity(0.6))
                .flex_row()
                .items_center()
                .justify_between()
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui_ui::text_el(ui, sum_lbl).text_size(13.0).font_medium().text_color(p.secondary))
        );

        // Animated collapsible summary body
        if progress > 0.001 {
            var body = kui_ui::div(ui)
                .id_u64(sum_body_id)
                .relative()
                .w_full()
                .flex_none()
                .pt(12.0)
                .px_pad(16.0)
                .pb(16.0)
                .gap(4.0)
                .flex_col()
                .child(kui_ui::text_el(ui, st.summary.issue).text_size(12.0).line_height(16.0).text_color(p.secondary));
            var fi: i64 = 0;
            while fi < st.summary.fields.len {
                body = body.child(
                    kui_ui::text_el(ui, str(st.summary.fields[fi].name, ": ", st.summary.fields[fi].val))
                        .text_size(12.0)
                        .line_height(16.0)
                        .text_color(p.secondary)
                );
                fi += 1;
            }
            var sum_wrap = kui_ui::div(ui).w_full().overflow_hidden().h(st.summary_height * progress);
            card = card.child(sum_wrap.child(body));
        }

        thread = thread.child(card);
    }

    i = 0;
    while i < st.messages.len {
        if st.messages[i].after_handoff {
            thread = thread.child(render_message(ui, st.messages[i], st, p, rad));
        }
        i += 1;
    }

    // Track message count for auto-scroll
    st.previous_count = st.messages.len;

    var root = kui_ui::div(ui)
        .id("agent-handoff")
        .role(kgpui::Role.Group)
        .aria_label(st.title)
        .w_full()
        .max_w(560.0)
        .h(600.0)
        .rounded(rad)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .flex_col()
        .child(
            kui_ui::div(ui)
                .w_full()
                .min_h(64.0)
                .pt(12.0)
                .pr(12.0)
                .pb(12.0)
                .pl(20.0)
                .border_b_1()
                .border_color(p.line)
                .flex_row()
                .items_center()
                .gap(12.0)
                .child(
                    kui_ui::div(ui).flex_1().min_w(0.0).flex_col()
                        .child(kui_ui::text_el(ui, st.title).text_size(14.0).line_height(20.0).text_color(p.ink).truncate())
                        .child(kui_ui::text_el(ui, st.subtitle).text_size(12.0).line_height(16.0).text_color(p.secondary).truncate())
                )
                .child(
                    kui_ui::div(ui)
                        .id("handoff-status")
                        .role(kgpui::Role.Status)
                        .h(32.0)
                        .px_pad(8.0)
                        .gap(8.0)
                        .rounded(rad)
                        .bg(p.stage)
                        .flex_none()
                        .flex_row()
                        .items_center()
                        .child(kui_ui::div(ui).size(6.0).flex_none().rounded_full().bg(dot_col))
                        .child(kui_ui::text_el(ui, stage_lbl).text_size(12.0).line_height(16.0).text_color(p.secondary).whitespace_nowrap())
                )
        )
        .child(
            kui_ui::div(ui).w_full().px_pad(20.0).pt(8.0).child(
                kui_ui::text_el(ui, st.task).text_size(12.0).text_color(p.secondary)
            )
        )
        .child(thread);

    if st.stage != HandoffStage.Resolved {
        let pending = st.sending.has_active;
        let action_lbl = if pending {
            kui::tr(ui, "Cancel sending", "取消发送")
        } else if st.send_error.len == 0 {
            kui::tr(ui, "Send", "发送")
        } else {
            kui::tr(ui, "Retry send", "重试发送")
        };
        let ph = kui::tr(ui, "Write a message…", "输入消息…");
        let bar = kui_ui::div(ui)
            .w_full()
            .h(42.0)
            .pl(16.0)
            .pr(4.0)
            .gap(8.0)
            .rounded(rad)
            .border_1()
            .border_color(p.line)
            .flex_row()
            .items_center()
            .child(
                kui::input_line(ui, st.composer, ph, 14.0, 38.0, p.ink, p.faint, p.bright.opacity(0.18))
            )
            .child(
                kui_ui::div(ui)
                    .id_u64(send_id)
                    .role(kgpui::Role.Button)
                    .aria_label(action_lbl)
                    .tab_index(0)
                    .size(32.0)
                    .flex_none()
                    .rounded(8.0)
                    .bg(p.panel)
                    .hover_bg(p.hover)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .cursor_pointer()
                    .focus_ring(p.focus)
                    .child(kui::glyph_icon(ui, kui::Glyph.Send, 16.0, p.ink))
            );
        var footer = kui_ui::div(ui).m(12.0).flex_col().gap(8.0);
        if st.send_error.len > 0 {
            footer = footer.child(
                kui_ui::div(ui)
                    .id("handoff-send-error")
                    .role(kgpui::Role.Alert)
                    .child(kui_ui::text_el(ui, st.send_error).text_size(12.0).text_color(p.danger))
            );
        }
        root = root.child(footer.child(bar));
    }

    root
}

var preview_states: AgentHandoff[24] = [AgentHandoff { .. }; 24];

fn build_demo_handoff(ui: const kui_ui::Ui&, unavailable: bool, is_zh: bool) -> AgentHandoff {
    var sum = handoff_summary_new(kui::tr(ui, "A customer needs help with an order.", "客户需要订单方面的帮助。"));
    sum.fields.push(handoff_field_new(kui::tr(ui, "Request", "请求"), kui::tr(ui, "Talk to support", "联系支持")));

    var st = new(
        "Order NW-48213",
        kui::tr(ui, "Order delivery", "订单配送"),
        sum,
    )
    .with_subtitle(kui::tr(ui, "Kense support", "Kense 客服"))
    .with_assistant_model("Claude Sonnet 5.5")
    .with_estimate(kui::tr(ui, "Usually connects in under 2 minutes", "通常在 2 分钟内接入"));

    let m1 = handoff_message_new(
        "one",
        HandoffAuthor.Customer,
        kui::tr(ui, "My desk arrived with a cracked leg. What should I do?", "书桌送到时有一条腿裂了。我该怎么处理？"),
    ).with_time("10:14");
    let _ = append_message(st, m1);
    let m2 = handoff_message_new(
        "two",
        HandoffAuthor.Assistant,
        kui::tr(
            ui,
            "I found your order. I can share the damage report with a support specialist so you won't have to repeat these details.",
            "我已找到订单。可以把损坏情况转交给客服，你无需重复说明。",
        ),
    ).with_time("10:14");
    let _ = append_message(st, m2);

    st.demo_zh = is_zh;
    st.demo_unavailable = unavailable;
    st
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let g_demo .= preview_states[ui.preview_slot];
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let now = kui_ui::now_secs();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let scen_base = kui_ui::eid_hash("handoff-scenario");

    if kui_ui::begin_demo(ui, "demo:agent_handoff:session") || g_demo.demo_zh != is_zh {
        g_demo = build_demo_handoff(ui, false, is_zh);
    }

    var si: i64 = 0;
    while si < 2 {
        if ui.was_clicked(kui_ui::eid_index(scen_base, si)) {
            g_demo = build_demo_handoff(ui, si == 1, is_zh);
        }
        si += 1;
    }

    // Resolve simulated 1.2s transfer
    if g_demo.demo_transfer_tk > 0 {
        if now - g_demo.demo_transfer_at >= 1.2 || rm {
            let tk = g_demo.demo_transfer_tk;
            g_demo.demo_transfer_tk = 0;
            if g_demo.demo_unavailable {
                let _ = fail_transfer(g_demo, tk, kui::tr(ui, "All specialists are currently busy. Try again shortly.", "目前所有客服都正忙，请稍后重试。"));
            } else {
                if connect(g_demo, tk, kui::tr(ui, "Maya", "小林")) {
                    let greet = handoff_message_new(
                        "agent-greeting",
                        HandoffAuthor.Agent,
                        kui::tr(ui, "I have the details. How can I help?", "我已收到情况，有什么可以帮你？"),
                    ).with_after_handoff().with_time("10:16");
                    let _ = append_message(g_demo, greet);
                }
            }
        } else {
            ui.request_animation_frame();
        }
    }

    // Resolve simulated 250ms message send
    if g_demo.demo_send_tk > 0 {
        if now - g_demo.demo_send_at >= 0.25 || rm {
            let tk = g_demo.demo_send_tk;
            g_demo.demo_send_tk = 0;
            if finish_send_ok(g_demo, tk) {
                g_demo.demo_msg_seq += 1;
                var msg = handoff_message_new(str("message-", g_demo.demo_msg_seq), HandoffAuthor.Customer, g_demo.demo_send_text);
                if g_demo.stage != HandoffStage.Assistant { msg = msg.with_after_handoff(); }
                let _ = append_message(g_demo, msg);
            }
        } else {
            ui.request_animation_frame();
        }
    }

    let card = render(g_demo, ui);

    // Handle host events emitted during render
    if g_demo.last_event.kind == AgentHandoffEventKind.Request {
        g_demo.demo_transfer_tk = g_demo.last_event.ticket;
        g_demo.demo_transfer_at = now;
        ui.request_animation_frame();
    } else if g_demo.last_event.kind == AgentHandoffEventKind.Cancel {
        g_demo.demo_transfer_tk = 0;
    } else if g_demo.last_event.kind == AgentHandoffEventKind.Send {
        g_demo.demo_send_tk = g_demo.last_event.ticket;
        g_demo.demo_send_at = now;
        cpy256(g_demo.demo_send_text, g_demo.last_event.text);
        ui.request_animation_frame();
    } else if g_demo.last_event.kind == AgentHandoffEventKind.CancelSend {
        g_demo.demo_send_tk = 0;
    }

    var scen_bar = kui_ui::div(ui).flex_row().flex_wrap().items_center().justify_center().gap(6.0);
    si = 0;
    while si < 2 {
        let active = g_demo.demo_unavailable == (si == 1);
        let lbl = if si == 0 { kui::tr(ui, "Person joins", "人工接入") } else { kui::tr(ui, "No one available", "暂无客服") };
        scen_bar = scen_bar.child(
            kui_ui::div(ui)
                .id_u64(kui_ui::eid_index(scen_base, si))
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
        si += 1;
    }

    kui_ui::div(ui)
        .w_full()
        .p(if ui.viewport_w < 540.0 { 8.0 } else { 14.0 })
        .flex_col()
        .items_center()
        .gap(10.0)
        .child(scen_bar)
        .child(card)
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "Simulated handoff — no messages are sent", "模拟转接 — 不会发送真实消息")).text_size(12.0).text_color(p.secondary)
        )
}
