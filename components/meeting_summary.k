// MeetingSummary — Host-provided meeting notes, decisions, transcript citations,
// checkable action items, configurable delivery targets, copy & regenerate flows,
// staggered reveal motion, smooth height transitions, and keyboard Escape support.
// Exact 1:1 pure-K port of KUI registry/src/components/meeting_summary.rs
// and apps/story/src/extra_story/meeting_summary.rs.

namespace kui_meeting_summary;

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
import primitives.glyph;
import primitives.clipboard;
import primitives.brand_mark;

struct MeetingQuote {
    speaker: u8[..48] = [],
    time: u8[..16] = [],
    text: u8[..256] = [],
}

struct MeetingPoint {
    id: u8[..48] = [],
    text: u8[..256] = [],
    has_quote: bool = false,
    quote: MeetingQuote = MeetingQuote { .. },
}

struct MeetingAction {
    point: MeetingPoint = MeetingPoint { .. },
    owner: u8[..48] = [],
    due: u8[..48] = [],
    done: bool = false,
}

struct NameBuf {
    text: u8[..48] = [],
}

struct MeetingData {
    title: u8[..128] = [],
    meta: u8[..128] = [],
    attendees: NameBuf[..32] = [],
    summary: MeetingPoint[..32] = [],
    decisions: MeetingPoint[..32] = [],
    actions: MeetingAction[..32] = [],
}

enum MeetingStatus {
    Summarizing,
    Ready,
    Error,
    NoTranscript,
}

enum MeetingSummaryEventKind {
    None,
    ActionChanged,
    Send,
    Cancel,
    Regenerate,
    CopyResult,
}

struct MeetingSummaryEvent {
    kind: MeetingSummaryEventKind = MeetingSummaryEventKind.None,
    ticket: u64 = 0,
    id: u8[..48] = [],
    target: u8[..48] = [],
    done: bool = false,
    copy_ok: bool = false,
}

enum SendState {
    Idle,
    Pending,
    Sent,
    Failed,
}

struct SendEntry {
    point_id: u8[..48] = [],
    target: u8[..48] = [],
    state: SendState = SendState.Idle,
    ticket: u64 = 0,
    detail: u8[..128] = [],
}

struct MeetingSummary {
    service: u8[..64] = [],
    data: MeetingData = MeetingData { .. },
    status: MeetingStatus = MeetingStatus.Ready,
    error: u8[..160] = [],
    targets: NameBuf[..16] = [],
    send_entries: SendEntry[..48] = [],
    ticket: u64 = 0,
    has_open_quote: bool = false,
    open_quote: u8[..48] = [],
    copying: bool = false,
    copied: i64 = 0, // 0=none, 1=ok, -1=fail
    credit: u8[..64] = [],
    has_transcript_words: bool = false,
    transcript_words: i64 = 0,
    reveal: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    loading: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    measured_body: f32 = 0.0,
    body_height: kui_ui::Slide = kui_ui::Slide {},
    last_event: MeetingSummaryEvent = MeetingSummaryEvent {},
    // Demo-only simulation state
    demo_zh: bool = false,
    demo_scenario: i64 = 0,
    demo_regen_at: f64 = 0.0,
    demo_send_ticket: u64 = 0,
    demo_send_at: f64 = 0.0,
    demo_send_failed_once: bool = false,
}

fn cpy16(dst: u8[..16]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 16);
    while i < n { dst.push(s[i]); i += 1; }
}
fn cpy48(dst: u8[..48]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 48);
    while i < n { dst.push(s[i]); i += 1; }
}
fn cpy64(dst: u8[..64]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 64);
    while i < n { dst.push(s[i]); i += 1; }
}
fn cpy128(dst: u8[..128]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 128);
    while i < n { dst.push(s[i]); i += 1; }
}
fn cpy160(dst: u8[..160]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 160);
    while i < n { dst.push(s[i]); i += 1; }
}
fn cpy256(dst: u8[..256]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 256);
    while i < n { dst.push(s[i]); i += 1; }
}

fn name_buf(s: const u8[:]) -> NameBuf {
    var b = NameBuf { .. };
    cpy48(b.text, s);
    b
}

fn clone_data(src: const MeetingData&) -> MeetingData {
    var out = MeetingData { .. };
    cpy128(out.title, src.title);
    cpy128(out.meta, src.meta);
    out.attendees.resize(src.attendees.len, NameBuf { .. });
    var i: i64 = 0;
    while i < src.attendees.len { out.attendees[i] = src.attendees[i]; i += 1; }
    out.summary.resize(src.summary.len, MeetingPoint { .. });
    i = 0;
    while i < src.summary.len { out.summary[i] = src.summary[i]; i += 1; }
    out.decisions.resize(src.decisions.len, MeetingPoint { .. });
    i = 0;
    while i < src.decisions.len { out.decisions[i] = src.decisions[i]; i += 1; }
    out.actions.resize(src.actions.len, MeetingAction { .. });
    i = 0;
    while i < src.actions.len { out.actions[i] = src.actions[i]; i += 1; }
    out
}

fn meeting_quote_new(speaker: const u8[:], time: const u8[:], text: const u8[:]) -> MeetingQuote {
    var q = MeetingQuote { .. };
    cpy48(q.speaker, speaker);
    cpy16(q.time, time);
    cpy256(q.text, text);
    q
}

fn meeting_point_new(id: const u8[:], text: const u8[:]) -> MeetingPoint {
    var pt = MeetingPoint { has_quote: false, .. };
    cpy48(pt.id, id);
    cpy256(pt.text, text);
    pt
}

fn with_quote(pt: MeetingPoint, quote: MeetingQuote) -> MeetingPoint {
    MeetingPoint { has_quote: true, quote: quote, ..pt }
}

fn meeting_action_new(point: MeetingPoint, owner: const u8[:], due: const u8[:] = "", done: bool = false) -> MeetingAction {
    var a = MeetingAction { point: point, done: done, .. };
    cpy48(a.owner, owner);
    cpy48(a.due, due);
    a
}

fn meeting_data_new(title: const u8[:], meta: const u8[:] = "") -> MeetingData {
    var d = MeetingData { .. };
    cpy128(d.title, title);
    cpy128(d.meta, meta);
    d
}

fn new(data: const MeetingData&) -> MeetingSummary {
    var st = MeetingSummary {
        status: MeetingStatus.Ready,
        body_height: kui_ui::slide_new(0.0),
        ..
    };
    st.data = clone_data(data);
    st.targets.push(name_buf("Linear"));
    st.targets.push(name_buf("Notion"));
    st
}

fn with_service(st: MeetingSummary, service: const u8[:]) -> MeetingSummary {
    var out = st;
    cpy64(out.service, service);
    out
}

fn with_targets(st: MeetingSummary, targets: const NameBuf[:]) -> MeetingSummary {
    var out = st;
    out.targets.resize(targets.len, NameBuf { .. });
    var i: i64 = 0;
    while i < targets.len { out.targets[i] = targets[i]; i += 1; }
    out
}

fn with_transcript(st: MeetingSummary, credit: const u8[:], words: i64) -> MeetingSummary {
    var out = st;
    cpy64(out.credit, credit);
    out.has_transcript_words = true;
    out.transcript_words = max(0, words);
    out
}

fn set_data(st: MeetingSummary&, data: const MeetingData&, rm: bool = false) {
    var i: i64 = 0;
    while i < st.send_entries.len {
        if st.send_entries[i].state == SendState.Pending {
            st.last_event = MeetingSummaryEvent {
                kind: MeetingSummaryEventKind.Cancel,
                ticket: st.send_entries[i].ticket,
                ..
            };
        }
        i += 1;
    }
    st.send_entries.resize(0);
    st.has_open_quote = false;
    st.open_quote.resize(0);
    st.data = clone_data(data);
    st.copied = 0;
    if st.status == MeetingStatus.Summarizing {
        st.reveal.restart(rm);
    }
    st.status = MeetingStatus.Ready;
}

fn set_status(st: MeetingSummary&, status: MeetingStatus, error: const u8[:] = "", rm: bool = false) {
    if status != MeetingStatus.Ready {
        var kept: SendEntry[>..] = [];
        var i: i64 = 0;
        while i < st.send_entries.len {
            if st.send_entries[i].state == SendState.Pending {
                st.last_event = MeetingSummaryEvent {
                    kind: MeetingSummaryEventKind.Cancel,
                    ticket: st.send_entries[i].ticket,
                    ..
                };
            } else {
                kept.push(st.send_entries[i]);
            }
            i += 1;
        }
        st.send_entries.resize(kept.len, SendEntry { .. });
        i = 0;
        while i < kept.len { st.send_entries[i] = kept[i]; i += 1; }
        st.has_open_quote = false;
        st.open_quote.resize(0);
        st.reveal = kui_ui::PhaseClock {};
    }
    if status == MeetingStatus.Summarizing {
        st.loading.restart(rm);
    }
    st.status = status;
    cpy160(st.error, error);
}

fn find_send_entry(st: const MeetingSummary&, point_id: const u8[:], target: const u8[:]) -> i64 {
    var i: i64 = 0;
    while i < st.send_entries.len {
        if st.send_entries[i].point_id == point_id && st.send_entries[i].target == target {
            return i;
        }
        i += 1;
    }
    -1
}

fn send_action(st: MeetingSummary&, point_id: const u8[:], target: const u8[:]) -> u64 {
    let idx = find_send_entry(st, point_id, target);
    if idx >= 0 {
        let cur = st.send_entries[idx].state;
        if cur == SendState.Pending || cur == SendState.Sent { return 0; }
    }
    st.ticket += 1;
    let ticket = st.ticket;
    var entry = SendEntry { state: SendState.Pending, ticket: ticket, .. };
    cpy48(entry.point_id, point_id);
    cpy48(entry.target, target);
    if idx >= 0 {
        st.send_entries[idx] = entry;
    } else {
        st.send_entries.push(entry);
    }
    var ev = MeetingSummaryEvent {
        kind: MeetingSummaryEventKind.Send,
        ticket: ticket,
        ..
    };
    cpy48(ev.id, point_id);
    cpy48(ev.target, target);
    st.last_event = ev;
    ticket
}

fn finish_send_ok(st: MeetingSummary&, ticket: u64, reference: const u8[:]) -> bool {
    var i: i64 = 0;
    while i < st.send_entries.len {
        if st.send_entries[i].state == SendState.Pending && st.send_entries[i].ticket == ticket {
            st.send_entries[i].state = SendState.Sent;
            cpy128(st.send_entries[i].detail, reference);
            return true;
        }
        i += 1;
    }
    false
}

fn finish_send_err(st: MeetingSummary&, ticket: u64, message: const u8[:]) -> bool {
    var i: i64 = 0;
    while i < st.send_entries.len {
        if st.send_entries[i].state == SendState.Pending && st.send_entries[i].ticket == ticket {
            st.send_entries[i].state = SendState.Failed;
            cpy128(st.send_entries[i].detail, message);
            return true;
        }
        i += 1;
    }
    false
}

fn format_notes_markdown(data: const MeetingData&) -> u8[>..] {
    var out: u8[>..] = [];
    out.append(data.title);
    out.append("\n");
    out.append(data.meta);
    out.append("\n");
    var i: i64 = 0;
    while i < data.summary.len {
        out.append("\n• ");
        out.append(data.summary[i].text);
        i += 1;
    }
    i = 0;
    while i < data.decisions.len {
        out.append("\n• ");
        out.append(data.decisions[i].text);
        i += 1;
    }
    i = 0;
    while i < data.actions.len {
        out.append(if data.actions[i].done { "\n[x] " } else { "\n[ ] " });
        out.append(data.actions[i].point.text);
        out.append(" — ");
        out.append(data.actions[i].owner);
        i += 1;
    }
    out
}

fn service_brand(service: const u8[:]) -> kui::BrandMark, bool {
    var lower: u8[..64] = [];
    var i: i64 = 0;
    while i < service.len && lower.len < 64 {
        let b = service[i];
        if b >= 'A' && b <= 'Z' { lower.push(b + 32); } else { lower.push(b); }
        i += 1;
    }
    if lower == "google meet" || lower == "meet" { return kui::BrandMark.Meet, true; }
    if lower == "zoom" { return kui::BrandMark.Zoom, true; }
    if lower == "slack" { return kui::BrandMark.Slack, true; }
    if lower == "linear" { return kui::BrandMark.Linear, true; }
    if lower == "notion" { return kui::BrandMark.Notion, true; }
    return kui::BrandMark.Kense, false;
}

fn meeting_avatar(ui: kui_ui::Ui&, name: const u8[:], sz: f32, p: kui::Paint, overlap_left: bool = false) -> kui_ui::El {
    let palette: u32[4] = [0x8468ab, 0x328b85, 0xbb7856, 0x5b78ab];
    var sum: i64 = 0;
    var i: i64 = 0;
    while i < name.len { sum += name[i]; i += 1; }
    let col = kui_ui::rgb(palette[sum % 4]);
    var letter: u8[..8] = [];
    if name.len > 0 {
        let cp, nxt = kui_ui::utf8_next(name, 0);
        if cp >= 'a' && cp <= 'z' {
            letter.push((cp - 32) as u8);
        } else {
            var k: i64 = 0;
            let lim = min(nxt, 8);
            while k < lim { letter.push(name[k]); k += 1; }
        }
    }
    var el = kui_ui::div(ui)
        .size(sz)
        .flex_none()
        .rounded_full()
        .border_1()
        .border_color(p.panel)
        .bg(p.panel.blend(col.opacity(0.24)))
        .flex_row()
        .items_center()
        .justify_center()
        .child(kui_ui::text_el(ui, letter).text_size(sz * 0.40).text_color(p.ink));
    if overlap_left { el = el.ml(-6.0); }
    el
}

fn render_quote_box(ui: kui_ui::Ui&, pt: const MeetingPoint&, p: kui::Paint) -> kui_ui::El {
    var box = kui_ui::div(ui)
        .w_full()
        .ml(22.0)
        .mt(4.0)
        .py_pad(7.0)
        .pl(10.0)
        .border_color(p.line)
        .flex_col()
        .child(kui_ui::text_el(ui, str(pt.quote.speaker, " · ", pt.quote.time)).text_size(12.0).line_height(18.0).text_color(p.ink))
        .child(kui_ui::text_el(ui, pt.quote.text).text_size(12.0).line_height(18.0).text_color(p.secondary));
    box.ui.nodes[box.idx].style.border_widths.left = 2.0;
    box
}

fn citation_btn(
    ui: kui_ui::Ui&,
    pt: const MeetingPoint&,
    open: bool,
    enabled: bool,
    p: kui::Paint,
) -> kui_ui::El {
    let qid = kui_ui::eid_child(kui_ui::eid_hash("meeting-quote"), pt.id);
    var el = kui_ui::div(ui)
        .id_u64(qid)
        .role(kgpui::Role.Button)
        .aria_label(str(pt.quote.time, " · ", pt.text))
        .tab_index(if enabled { 0 } else { -1 })
        .expanded(open)
        .h(22.0)
        .px_pad(5.0)
        .flex_none()
        .rounded(5.0)
        .bg(if open { p.tray } else { kgpui::transparent_black() })
        .when(enabled) { it.hover_bg(p.hover).cursor_pointer().focus_ring(p.focus) }
        .when(!enabled) { it.opacity(0.0) }
        .flex_row()
        .items_center()
        .child(kui_ui::text_el(ui, pt.quote.time).text_size(11.0).text_color(p.faint).whitespace_nowrap());
    el
}

fn reveal_text_el(ui: kui_ui::Ui&, text: const u8[:], age: f32, ink: kgpui::Hsla) -> kui_ui::El {
    if age >= 0.24 {
        return kui_ui::text_el(ui, text).w_full().min_w(0.0).text_size(13.0).line_height(19.0).text_color(ink);
    }
    let overall = kui_ui::ease(kui_ui::clamp01((age - 0.032) / 0.14));
    kui_ui::text_el(ui, text)
        .w_full()
        .min_w(0.0)
        .text_size(13.0)
        .line_height(19.0)
        .text_color(ink.opacity(max(0.08, overall)))
}

fn format_thousands(n: i64) -> u8[..24] {
    var out: u8[..24] = [];
    if n >= 1000 {
        let hi = n / 1000;
        let lo = n % 1000;
        let zpad = if lo < 10 { "00" } else if lo < 100 { "0" } else { "" };
        let s = str(hi, ",", zpad, lo);
        var i: i64 = 0;
        while i < min(s.len, 24) { out.push(s[i]); i += 1; }
    } else {
        let s = str(n);
        var i: i64 = 0;
        while i < min(s.len, 24) { out.push(s[i]); i += 1; }
    }
    out
}

fn render(st: MeetingSummary&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash("meeting-summary");
    let quote_base = kui_ui::eid_hash("meeting-quote");
    let check_base = kui_ui::eid_hash("meeting-check");
    let send_base = kui_ui::eid_hash("meeting-send");
    let copy_id = kui_ui::eid_hash("meeting-copy");
    let regen_id = kui_ui::eid_hash("meeting-regenerate");
    let body_inner_id = kui_ui::eid_hash("meeting-body-inner");

    st.last_event = MeetingSummaryEvent {};

    // Escape dismisses open transcript quote
    if st.has_open_quote && ui.key_pressed_named("Escape") {
        st.has_open_quote = false;
        st.open_quote.resize(0);
    }

    let ready = st.status == MeetingStatus.Ready;

    // Copy & regenerate clicks
    if ui.was_clicked(copy_id) && ready && !st.copying {
        let formatted = format_notes_markdown(st.data);
        let ok = kui::clipboard_write(ui, formatted);
        st.copied = if ok { 1 } else { -1 };
        st.last_event = MeetingSummaryEvent {
            kind: MeetingSummaryEventKind.CopyResult,
            copy_ok: ok,
            ..
        };
    }
    if ui.was_clicked(regen_id) && st.status != MeetingStatus.Summarizing {
        st.last_event = MeetingSummaryEvent {
            kind: MeetingSummaryEventKind.Regenerate,
            ..
        };
    }

    // Citation toggle clicks (summary, decisions, actions)
    var i: i64 = 0;
    while i < st.data.summary.len {
        if st.data.summary[i].has_quote {
            let qid = kui_ui::eid_child(quote_base, st.data.summary[i].id);
            if ui.was_clicked(qid) {
                if st.has_open_quote && st.open_quote == st.data.summary[i].id {
                    st.has_open_quote = false;
                    st.open_quote.resize(0);
                } else {
                    st.has_open_quote = true;
                    cpy48(st.open_quote, st.data.summary[i].id);
                }
            }
        }
        i += 1;
    }
    i = 0;
    while i < st.data.decisions.len {
        if st.data.decisions[i].has_quote {
            let qid = kui_ui::eid_child(quote_base, st.data.decisions[i].id);
            if ui.was_clicked(qid) {
                if st.has_open_quote && st.open_quote == st.data.decisions[i].id {
                    st.has_open_quote = false;
                    st.open_quote.resize(0);
                } else {
                    st.has_open_quote = true;
                    cpy48(st.open_quote, st.data.decisions[i].id);
                }
            }
        }
        i += 1;
    }
    i = 0;
    while i < st.data.actions.len {
        if st.data.actions[i].point.has_quote {
            let qid = kui_ui::eid_child(quote_base, st.data.actions[i].point.id);
            if ui.was_clicked(qid) {
                if st.has_open_quote && st.open_quote == st.data.actions[i].point.id {
                    st.has_open_quote = false;
                    st.open_quote.resize(0);
                } else {
                    st.has_open_quote = true;
                    cpy48(st.open_quote, st.data.actions[i].point.id);
                }
            }
        }
        let cid = kui_ui::eid_child(check_base, st.data.actions[i].point.id);
        if ui.was_clicked(cid) {
            st.data.actions[i].done = !st.data.actions[i].done;
            var ev = MeetingSummaryEvent {
                kind: MeetingSummaryEventKind.ActionChanged,
                done: st.data.actions[i].done,
                ..
            };
            cpy48(ev.id, st.data.actions[i].point.id);
            st.last_event = ev;
        }
        var ti: i64 = 0;
        while ti < st.targets.len {
            let key = str(st.data.actions[i].point.id, ":", st.targets[ti].text);
            let sid = kui_ui::eid_child(send_base, key);
            if ui.was_clicked(sid) {
                let _ = send_action(st, st.data.actions[i].point.id, st.targets[ti].text);
            }
            ti += 1;
        }
        i += 1;
    }

    // Header: service mark + title + meta + overlapping attendee avatars (safe for < 4 attendees)
    var people = kui_ui::div(ui).flex_none().flex_row().items_center();
    let vis_att = min(4, st.data.attendees.len);
    i = 0;
    while i < vis_att {
        people = people.child(meeting_avatar(ui, st.data.attendees[i].text, 25.0, p, i > 0));
        i += 1;
    }
    let extra = max(0, st.data.attendees.len - 4);
    if extra > 0 {
        people = people.child(
            kui_ui::div(ui)
                .ml(-4.0)
                .size(25.0)
                .flex_none()
                .rounded_full()
                .border_1()
                .border_color(p.panel)
                .bg(p.tray)
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui_ui::text_el(ui, str("+", extra)).text_size(10.0).text_color(p.ink))
        );
    }

    let sbm, has_sbm = service_brand(st.service);
    let svc_icon = if has_sbm {
        kui::brand_mark_el(ui, sbm, 20.0, p.ink)
    } else {
        kui::glyph_icon(ui, kui::Glyph.Monitor, 20.0, p.secondary)
    };

    let header = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(8.0)
        .pt(18.0)
        .px_pad(20.0)
        .pb(16.0)
        .border_b_1()
        .border_color(p.line)
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w(160.0)
                .flex_row()
                .items_center()
                .gap(10.0)
                .child(svc_icon)
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w(0.0)
                        .flex_col()
                        .gap(2.0)
                        .child(kui_ui::text_el(ui, st.data.title).text_size(15.0).line_height(22.0).font_medium().text_color(p.ink))
                        .child(kui_ui::text_el(ui, st.data.meta).text_size(12.0).line_height(18.0).text_color(p.secondary))
                )
        )
        .child(people);

    // Body content
    var body = kui_ui::div(ui).id_u64(body_inner_id).w_full().flex_none().flex_col();
    match st.status {
        Ready => {
            let count = st.data.summary.len + st.data.decisions.len + st.data.actions.len;
            let max_dur = count * 0.17 + 0.40;
            let age, r_anim = st.reveal.time(max_dur, rm);
            if r_anim { ui.request_animation_frame(); }

            body = body.pt(16.0).px_pad(20.0).pb(16.0).gap(16.0);
            var offset: f32 = 0.0;

            // Summary section
            if st.data.summary.len > 0 && age >= offset {
                var sum_sec = kui_ui::div(ui).w_full().flex_col().gap(6.0)
                    .child(kui_ui::text_el(ui, kui::tr(ui, "Summary", "摘要")).text_size(13.0).line_height(19.0).font_medium().text_color(p.ink));
                i = 0;
                while i < st.data.summary.len {
                    let tm = age - offset;
                    offset += 0.17;
                    if tm < 0.0 { break; }
                    let pt = st.data.summary[i];
                    let open = st.has_open_quote && st.open_quote == pt.id;
                    let op = kui_ui::ease(kui_ui::clamp01(tm / 0.14));
                    var top_row = kui_ui::div(ui)
                        .w_full()
                        .flex_row()
                        .items_start()
                        .gap(8.0)
                        .child(
                            kui_ui::div(ui).size(14.0).mt(2.0).flex_none().flex_row().items_center().justify_center()
                                .child(kui_ui::div(ui).size(4.0).rounded_full().bg(p.faint))
                        )
                        .child(kui_ui::div(ui).flex_1().min_w(0.0).child(reveal_text_el(ui, pt.text, tm, p.ink)));
                    if pt.has_quote {
                        top_row = top_row.child(citation_btn(ui, pt, open, tm >= 0.14, p));
                    }
                    var row_el = kui_ui::div(ui).w_full().flex_col().opacity(op).child(top_row);
                    if open && pt.has_quote { row_el = row_el.child(render_quote_box(ui, pt, p)); }
                    sum_sec = sum_sec.child(row_el);
                    i += 1;
                }
                body = body.child(sum_sec);
                offset += 0.08;
            }

            // Decisions section
            if st.data.decisions.len > 0 && age >= offset {
                var dec_sec = kui_ui::div(ui).w_full().flex_col().gap(6.0)
                    .child(kui_ui::text_el(ui, kui::tr(ui, "Decisions", "决定")).text_size(13.0).line_height(19.0).font_medium().text_color(p.ink));
                i = 0;
                while i < st.data.decisions.len {
                    let tm = age - offset;
                    offset += 0.17;
                    if tm < 0.0 { break; }
                    let pt = st.data.decisions[i];
                    let open = st.has_open_quote && st.open_quote == pt.id;
                    let op = kui_ui::ease(kui_ui::clamp01(tm / 0.14));
                    var top_row = kui_ui::div(ui)
                        .w_full()
                        .flex_row()
                        .items_start()
                        .gap(8.0)
                        .child(
                            kui_ui::div(ui).size(14.0).mt(2.0).flex_none().flex_row().items_center().justify_center()
                                .child(kui::glyph_icon(ui, kui::Glyph.Check, 13.0, p.success))
                        )
                        .child(kui_ui::div(ui).flex_1().min_w(0.0).child(reveal_text_el(ui, pt.text, tm, p.ink)));
                    if pt.has_quote {
                        top_row = top_row.child(citation_btn(ui, pt, open, tm >= 0.14, p));
                    }
                    var row_el = kui_ui::div(ui).w_full().flex_col().opacity(op).child(top_row);
                    if open && pt.has_quote { row_el = row_el.child(render_quote_box(ui, pt, p)); }
                    dec_sec = dec_sec.child(row_el);
                    i += 1;
                }
                body = body.child(dec_sec);
                offset += 0.08;
            }

            // Action items section
            if st.data.actions.len > 0 && age >= offset {
                var done_cnt: i64 = 0;
                i = 0;
                while i < st.data.actions.len {
                    if st.data.actions[i].done { done_cnt += 1; }
                    i += 1;
                }
                var act_sec = kui_ui::div(ui).w_full().flex_col()
                    .child(
                        kui_ui::div(ui)
                            .w_full()
                            .flex_row()
                            .items_center()
                            .gap(8.0)
                            .pb(6.0)
                            .child(kui_ui::text_el(ui, kui::tr(ui, "Action items", "行动事项")).text_size(13.0).line_height(19.0).font_medium().text_color(p.ink))
                            .child(kui_ui::text_el(ui, str(done_cnt, "/", st.data.actions.len)).text_size(11.0).text_color(p.faint))
                    );
                i = 0;
                while i < st.data.actions.len {
                    let tm = age - offset;
                    offset += 0.17;
                    if tm < 0.0 { break; }
                    let item = st.data.actions[i];
                    let open = st.has_open_quote && st.open_quote == item.point.id;
                    let op = kui_ui::ease(kui_ui::clamp01(tm / 0.14));
                    let revealed_ctrl = tm >= 0.14;
                    let ink = if item.done { p.secondary } else { p.ink };
                    let cid = kui_ui::eid_child(check_base, item.point.id);

                    var chk_slot = kui_ui::div(ui).size(16.0).mt(2.0).flex_none();
                    if revealed_ctrl {
                        var chk_box = kui_ui::div(ui)
                            .id_u64(cid)
                            .role(kgpui::Role.CheckBox)
                            .aria_label(item.point.text)
                            .tab_index(0)
                            .checked(item.done)
                            .size(16.0)
                            .flex_none()
                            .rounded(4.0)
                            .border_1()
                            .border_color(if item.done { p.bright } else { p.line })
                            .bg(if item.done { p.bright } else { kgpui::transparent_black() })
                            .flex_row()
                            .items_center()
                            .justify_center()
                            .cursor_pointer()
                            .focus_ring(p.focus);
                        if item.done { chk_box = chk_box.child(kui::glyph_icon(ui, kui::Glyph.Check, 12.0, p.inverse)); }
                        chk_slot = chk_slot.child(chk_box);
                    }

                    // Delivery targets
                    let d_min_w: f32 = max(0.0, min(st.targets.len, 2) * 30.0 - 2.0) as f32;
                    var deliv = kui_ui::div(ui)
                        .flex_none()
                        .flex_row()
                        .flex_wrap()
                        .justify_end()
                        .items_center()
                        .gap(2.0)
                        .min_w(d_min_w);
                    if revealed_ctrl {
                        var ti: i64 = 0;
                        while ti < st.targets.len {
                            let tname = st.targets[ti].text;
                            let eidx = find_send_entry(st, item.point.id, tname);
                            var sstate = SendState.Idle;
                            var det: u8[..128] = [];
                            if eidx >= 0 {
                                sstate = st.send_entries[eidx].state;
                                cpy128(det, st.send_entries[eidx].detail);
                            }
                            let blocked = sstate == SendState.Pending || sstate == SendState.Sent;
                            let gl = match sstate {
                                Pending => kui::Glyph.Clock,
                                Sent => kui::Glyph.Check,
                                Failed => kui::Glyph.Alert,
                                Idle => if tname == "Linear" { kui::Glyph.Slash } else { kui::Glyph.Book },
                            };
                            let gcol = match sstate {
                                Pending => p.faint,
                                Sent => p.success,
                                Failed => p.danger,
                                Idle => p.secondary,
                            };
                            let det_str: const u8[:] = match sstate {
                                Pending => kui::tr(ui, "Sending…", "发送中…"),
                                Sent => if det.len > 0 { det } else { tname },
                                Failed => if det.len > 0 { det } else { tname },
                                Idle => tname,
                            };
                            let skey = str(item.point.id, ":", tname);
                            let sid = kui_ui::eid_child(send_base, skey);
                            deliv = deliv.child(
                                kui_ui::div(ui)
                                    .id_u64(sid)
                                    .role(kgpui::Role.Button)
                                    .aria_label(str(tname, " · ", det_str, " · ", item.point.text))
                                    .tab_index(if blocked { -1 } else { 0 })
                                    .size(28.0)
                                    .flex_none()
                                    .rounded(6.0)
                                    .when(!blocked) { it.hover_bg(p.hover).cursor_pointer().focus_ring(p.focus) }
                                    .flex_row()
                                    .items_center()
                                    .justify_center()
                                    .child(kui::glyph_icon(ui, gl, 14.0, gcol))
                            );
                            ti += 1;
                        }
                    }

                    var meta_row = kui_ui::div(ui)
                        .flex_row()
                        .flex_wrap()
                        .items_center()
                        .gap(6.0)
                        .child(meeting_avatar(ui, item.owner, 17.0, p, false))
                        .child(kui_ui::text_el(ui, item.owner).text_size(11.0).text_color(p.faint).whitespace_nowrap());
                    if item.due.len > 0 {
                        meta_row = meta_row
                            .child(kui_ui::text_el(ui, "·").text_size(11.0).text_color(p.faint))
                            .child(kui_ui::text_el(ui, item.due).text_size(11.0).text_color(p.faint).whitespace_nowrap());
                    }
                    if item.point.has_quote {
                        meta_row = meta_row.child(citation_btn(ui, item.point, open, revealed_ctrl, p));
                    }

                    var act_row = kui_ui::div(ui)
                        .w_full()
                        .py_pad(7.0)
                        .border_t_1()
                        .border_color(p.line)
                        .opacity(op)
                        .flex_col()
                        .child(
                            kui_ui::div(ui)
                                .w_full()
                                .flex_row()
                                .items_start()
                                .gap(8.0)
                                .child(chk_slot)
                                .child(
                                    kui_ui::div(ui)
                                        .flex_1()
                                        .min_w(0.0)
                                        .flex_col()
                                        .gap(3.0)
                                        .child(reveal_text_el(ui, item.point.text, tm, ink))
                                        .child(meta_row)
                                )
                                .child(deliv)
                        );
                    if open && item.point.has_quote { act_row = act_row.child(render_quote_box(ui, item.point, p)); }
                    act_sec = act_sec.child(act_row);
                    i += 1;
                }
                body = body.child(act_sec);
            }
        },
        Summarizing => {
            let age, l_anim = st.loading.time(1.5, rm);
            if l_anim { ui.request_animation_frame(); }
            let phase = if rm { 0.0 } else { age * 340.0 / 360.0 };
            let op0 = 0.42 + (cos(age * 3.0) + 1.0) * 0.5 * 0.50;
            let op1 = 0.42 + (cos(age * 3.0 - 0.42) + 1.0) * 0.5 * 0.50;
            body = body.min_h(102.0).py_pad(15.0).px_pad(20.0).gap(10.0)
                .child(
                    kui_ui::div(ui).flex_row().items_center().gap(8.0)
                        .child(kui::glyph_spinner(ui, 14.0, phase, p.secondary))
                        .child(kui_ui::text_el(ui, kui::tr(ui, "Summarizing transcript…", "正在整理会议记录…")).text_size(13.0).text_color(p.secondary))
                )
                .child(kui_ui::div(ui).w_pct(0.80).h(7.0).rounded(4.0).bg(p.line.opacity(op0)))
                .child(kui_ui::div(ui).w_pct(0.59).h(7.0).rounded(4.0).bg(p.line.opacity(op1)));
        },
        Error => {
            let err_txt: const u8[:] = if st.error.len > 0 { st.error } else {
                kui::tr(ui, "Couldn't summarize the transcript. Try again.", "无法整理转录记录，请重试。")
            };
            body = body.min_h(102.0).p(20.0).justify_center().child(
                kui_ui::div(ui).id("meeting-error").role(kgpui::Role.Alert).child(
                    kui_ui::text_el(ui, err_txt).text_size(13.0).line_height(20.0).text_color(p.danger)
                )
            );
        },
        NoTranscript => {
            body = body.min_h(102.0).p(20.0).justify_center().child(
                kui_ui::text_el(ui, kui::tr(ui, "No transcript is available for this meeting.", "这场会议没有转录记录。")).text_size(13.0).text_color(p.secondary)
            );
        },
    }

    // Smooth body height transition using last frame measured bounds of body_inner_id
    let measured_h = ui.bounds_of(body_inner_id).size.height;
    if measured_h > 0.0 {
        if st.measured_body <= 0.0 {
            st.body_height.reset(measured_h);
        } else if abs(measured_h - st.measured_body) > 0.5 {
            st.body_height.duration(measured_h, 0.24, rm);
        }
        st.measured_body = measured_h;
    }
    let bh_val, bh_moving = st.body_height.value(rm);
    if bh_moving { ui.request_animation_frame(); }

    var body_wrap = kui_ui::div(ui).w_full().flex_col();
    if bh_moving && bh_val > 0.0 {
        body_wrap = body_wrap.overflow_hidden().h(bh_val);
    }
    body_wrap = body_wrap.child(body);

    // Footer: transcript credit + Copy + Regenerate
    let copy_lbl = if st.copied == 1 { kui::tr(ui, "Copied", "已复制") }
        else if st.copied < 0 { kui::tr(ui, "Copy failed — retry", "复制失败，重试") }
        else { kui::tr(ui, "Copy notes", "复制纪要") };
    let copy_gl = if st.copied == 1 { kui::Glyph.Check } else if st.copied < 0 { kui::Glyph.Alert } else { kui::Glyph.Copy };
    let copy_blocked = !ready || st.copying;

    var foot_btns = kui_ui::div(ui).flex_none().flex_row().items_center().gap(4.0)
        .child(
            kui_ui::div(ui)
                .id_u64(copy_id)
                .role(kgpui::Role.Button)
                .aria_label(copy_lbl)
                .tab_index(if copy_blocked { -1 } else { 0 })
                .size(30.0)
                .flex_none()
                .rounded(6.0)
                .when(!copy_blocked) { it.hover_bg(p.hover).cursor_pointer().focus_ring(p.focus) }
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui::glyph_icon(ui, copy_gl, 15.0, p.secondary))
        );
    if st.status != MeetingStatus.Summarizing {
        foot_btns = foot_btns.child(
            kui_ui::div(ui)
                .id_u64(regen_id)
                .role(kgpui::Role.Button)
                .aria_label(kui::tr(ui, "Regenerate", "重新生成"))
                .tab_index(0)
                .size(30.0)
                .flex_none()
                .rounded(6.0)
                .hover_bg(p.hover)
                .flex_row()
                .items_center()
                .justify_center()
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui::glyph_icon(ui, kui::Glyph.Redo, 15.0, p.secondary))
        );
    }

    var credit_row = kui_ui::div(ui).flex_row().flex_wrap().items_center().gap(6.0);
    if st.credit.len > 0 {
        credit_row = credit_row.child(kui_ui::text_el(ui, st.credit).text_size(11.0).text_color(p.faint).whitespace_nowrap());
    }
    if st.has_transcript_words {
        let wfmt = format_thousands(st.transcript_words);
        credit_row = credit_row.child(
            kui_ui::text_el(ui, str("· ", wfmt, " ", kui::tr(ui, "words", "词"))).text_size(11.0).text_color(p.faint).whitespace_nowrap()
        );
    }

    let footer = kui_ui::div(ui)
        .w_full()
        .min_h(53.0)
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(4.0)
        .pl(20.0)
        .pr(12.0)
        .py_pad(6.0)
        .border_t_1()
        .border_color(p.line)
        .child(credit_row)
        .child(foot_btns);

    kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(st.data.title)
        .w_full()
        .max_w(640.0)
        .rounded(r)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .flex_col()
        .child(header)
        .child(body_wrap)
        .child(footer)
}

var preview_states: MeetingSummary[>..] = [];

fn build_demo_data(ui: const kui_ui::Ui&) -> MeetingData {
    var d = meeting_data_new(
        kui::tr(ui, "Annual billing launch review", "年度账单上线评审"),
        kui::tr(ui, "Google Meet · Tue, Oct 27 · 10:00–10:42 · 42 min", "Google Meet · 10 月 27 日 · 10:00–10:42 · 42 分钟"),
    );
    let names: const u8[:][6] = ["Maya", "Leon", "Lin", "Noah", "Sam", "Jo"];
    var i: i64 = 0;
    while i < 6 { d.attendees.push(name_buf(names[i])); i += 1; }

    d.summary.push(
        meeting_point_new("scope", kui::tr(ui, "Annual billing is ready for a staged release. Monthly plans stay unchanged.", "年度账单已准备好分批发布，月度方案保持原样。"))
            .with_quote(meeting_quote_new("Maya", "04:18", kui::tr(ui, "Start with annual billing. We don't need to touch monthly plans.", "先发布年度账单，月度方案不用动。")))
    );
    d.summary.push(
        meeting_point_new("pilot", kui::tr(ui, "Start with five pilot workspaces and check invoice totals before widening access.", "先向五个工作区开放试用，核对账单金额后再扩大范围。"))
            .with_quote(meeting_quote_new("Lin", "09:52", kui::tr(ui, "Five pilot workspaces will give us enough invoices to verify.", "五个试用工作区就能提供足够的账单来核对。")))
    );
    d.summary.push(
        meeting_point_new("support", kui::tr(ui, "Support needs a short note explaining credits and invoice dates.", "客服需要一份简短说明，解释抵扣额度和开票日期。"))
            .with_quote(meeting_quote_new("Jo", "15:06", kui::tr(ui, "People are going to ask how credits appear on their first invoice.", "用户可能会问抵扣额度如何显示在首张账单上。")))
    );
    d.summary.push(
        meeting_point_new("watch", kui::tr(ui, "Review the first day of payment failures and decide whether to expand on Thursday.", "观察首日的付款失败情况，再决定周四是否扩大开放。"))
            .with_quote(meeting_quote_new("Noah", "28:10", kui::tr(ui, "Let's look at a full day of failures before we expand.", "扩大范围前，先看一整天的付款失败情况。")))
    );

    d.decisions.push(
        meeting_point_new("rollout", kui::tr(ui, "Release to pilot workspaces first.", "优先向试用工作区发布。"))
            .with_quote(meeting_quote_new("Maya", "31:05", kui::tr(ui, "Pilot first, then open it up when the invoices check out.", "先试用，账单核对无误后再开放。")))
    );
    d.decisions.push(
        meeting_point_new("threshold", kui::tr(ui, "Pause rollout if the payment failure rate exceeds 2%.", "付款失败率超过 2% 时暂停发布。"))
            .with_quote(meeting_quote_new("Lin", "33:14", kui::tr(ui, "Two percent is our cutoff.", "以百分之二为暂停阈值。")))
    );
    d.decisions.push(
        meeting_point_new("faq", kui::tr(ui, "Publish the billing FAQ alongside the release.", "随发布一并上线账单常见问题。"))
            .with_quote(meeting_quote_new("Jo", "36:24", kui::tr(ui, "The FAQ should go live when the pilot starts.", "试用开始时就要上线常见问题。")))
    );

    d.actions.push(meeting_action_new(
        meeting_point_new("checklist", kui::tr(ui, "Prepare and share the rollout checklist.", "准备并分享发布检查清单。"))
            .with_quote(meeting_quote_new("Leon", "18:32", kui::tr(ui, "I'll send a checklist before end of day.", "我今天结束前发一份检查清单。"))),
        "Leon", kui::tr(ui, "Today", "今天"), true,
    ));
    d.actions.push(meeting_action_new(
        meeting_point_new("invoices", kui::tr(ui, "Compare the first five annual invoices against the ledger.", "将首批五张年度账单与台账逐一核对。"))
            .with_quote(meeting_quote_new("Lin", "26:18", kui::tr(ui, "I'll match those invoices against the ledger.", "我会把这些账单与台账核对。"))),
        "Lin", kui::tr(ui, "Tomorrow", "明天"), false,
    ));
    d.actions.push(meeting_action_new(
        meeting_point_new("draft", kui::tr(ui, "Draft the support FAQ for credit balances and invoice dates.", "起草抵扣余额与开票日期的客服说明。"))
            .with_quote(meeting_quote_new("Jo", "36:24", kui::tr(ui, "I'll cover credits and billing dates in the FAQ.", "我会在常见问题里说明抵扣和开票日期。"))),
        "Jo", kui::tr(ui, "Wednesday", "周三"), false,
    ));
    d.actions.push(meeting_action_new(
        meeting_point_new("dashboard", kui::tr(ui, "Add a payment-failure alert to the rollout dashboard.", "在发布仪表板中添加付款失败告警。"))
            .with_quote(meeting_quote_new("Noah", "39:40", kui::tr(ui, "I'll wire the alert into the rollout dashboard.", "我会把告警接到发布仪表板上。"))),
        "Noah", kui::tr(ui, "Thursday", "周四"), false,
    ));
    d
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let _slot_idx = ui.preview_slot;
    while preview_states.len <= _slot_idx { preview_states.push(MeetingSummary { .. }); }
    let g_demo .= preview_states[_slot_idx];
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let now = kui_ui::now_secs();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let scen_base = kui_ui::eid_hash("meeting-demo-scen");

    if kui_ui::begin_demo(ui, "demo:meeting_summary:session") || g_demo.demo_zh != is_zh {
        let init_d = build_demo_data(ui);
        g_demo = new(init_d)
            .with_service("Google Meet")
            .with_transcript("Kense", 4182);
        g_demo.demo_zh = is_zh;
        g_demo.demo_scenario = 0;
        g_demo.demo_send_failed_once = false;
    }

    // Scenario clicks
    var sc: i64 = 0;
    while sc < 3 {
        if ui.was_clicked(kui_ui::eid_index(scen_base, sc)) {
            g_demo.demo_scenario = sc;
            if sc == 1 {
                set_status(g_demo, MeetingStatus.Error, kui::tr(ui, "Couldn't summarize the transcript. Try again.", "无法整理转录记录，请重试。"), rm);
            } else if sc == 2 {
                set_status(g_demo, MeetingStatus.NoTranscript, "", rm);
            } else {
                set_status(g_demo, MeetingStatus.Summarizing, "", rm);
                g_demo.demo_regen_at = now;
            }
        }
        sc += 1;
    }

    // Advance simulated 900ms regeneration
    if g_demo.status == MeetingStatus.Summarizing {
        if now - g_demo.demo_regen_at >= 0.90 || rm {
            let next_d = build_demo_data(ui);
            set_data(g_demo, next_d, rm);
        } else {
            ui.request_animation_frame();
        }
    }

    // Advance simulated 380ms send delivery
    if g_demo.demo_send_ticket > 0 {
        if now - g_demo.demo_send_at >= 0.38 || rm {
            let tk = g_demo.demo_send_ticket;
            g_demo.demo_send_ticket = 0;
            if !g_demo.demo_send_failed_once {
                g_demo.demo_send_failed_once = true;
                let _ = finish_send_err(g_demo, tk, kui::tr(ui, "Could not reach workspace", "无法连接工作区"));
            } else {
                let _ = finish_send_ok(g_demo, tk, "BIL-142");
            }
        } else {
            ui.request_animation_frame();
        }
    }

    let card = render(g_demo, ui);

    // Handle host events emitted during render
    if g_demo.last_event.kind == MeetingSummaryEventKind.Regenerate {
        g_demo.demo_scenario = 0;
        set_status(g_demo, MeetingStatus.Summarizing, "", rm);
        g_demo.demo_regen_at = now;
        ui.request_animation_frame();
    } else if g_demo.last_event.kind == MeetingSummaryEventKind.Send {
        g_demo.demo_send_ticket = g_demo.last_event.ticket;
        g_demo.demo_send_at = now;
        ui.request_animation_frame();
    }

    // Scenario switcher row
    var scen_row = kui_ui::div(ui).flex_row().flex_wrap().justify_center().gap(6.0);
    sc = 0;
    while sc < 3 {
        let lbl = if sc == 0 { kui::tr(ui, "Live", "正常") }
            else if sc == 1 { kui::tr(ui, "Error", "错误") }
            else { kui::tr(ui, "No transcript", "无转录") };
        let active = g_demo.demo_scenario == sc;
        scen_row = scen_row.child(
            kui_ui::div(ui)
                .id_u64(kui_ui::eid_index(scen_base, sc))
                .role(kgpui::Role.Button)
                .aria_label(lbl)
                .tab_index(0)
                .selected(active)
                .h(30.0)
                .px_pad(11.0)
                .flex_none()
                .rounded(r)
                .bg(if active { p.bright } else { p.panel })
                .border_1()
                .border_color(if active { p.bright } else { p.line })
                .hover_bg(if active { kui::primary_hover(p, 0.12) } else { p.hover })
                .flex_row()
                .items_center()
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui_ui::text_el(ui, lbl).text_size(12.5).font_medium().text_color(if active { p.inverse } else { p.ink }).whitespace_nowrap())
        );
        sc += 1;
    }

    kui_ui::div(ui)
        .w_full()
        .p(if ui.viewport_w < 540.0 { 8.0 } else { 14.0 })
        .flex_col()
        .items_center()
        .justify_center()
        .gap(12.0)
        .child(scen_row)
        .child(kui_ui::div(ui).w_full().max_w(522.0).child(card))
}
