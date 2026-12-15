// TicketRouter — Host-driven support classification and assignment with responsive lanes, pagination, review, and retry.
// Source-to-source pure-K port of KUI `registry/src/components/ticket_router.rs` & `extra_story/inputs.rs`.

namespace kui_ticket_router;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.draw;
import engine.path;
import engine.text;
import engine.state;
import engine.element;
import foundation.theme;
import foundation.init;
import primitives.control;
import primitives.family;
import primitives.brand_mark;

let CONNECTOR_MIN_WIDTH: f32 = 600.0;
let ROUTE_TRAVEL_SECONDS: f32 = 0.24;

enum TicketStatus {
    Idle,
    Queued,
    Classifying,
    Review,
    RouteQueued,
    Routing,
    Routed,
    Failed,
}

enum TicketRouterEvent {
    None,
    ClassifyRequested,
    RouteRequested,
    Cancelled,
}

struct Ticket {
    id: u8[..48] = [],
    subject: u8[..128] = [],
    body: u8[..256] = [],
    sender: u8[..64] = [],
    channel: u8[..32] = [],
}

struct TicketLane {
    id: u8[..32] = [],
    label: u8[..48] = [],
}

struct TicketDecision {
    intent: u8[..48] = [],
    sentiment: u8[..32] = [],
    confidence: f32 = 1.0,
    lane: u8[..32] = [],
    assignee: u8[..48] = [],
}

fn c32(dst: u8[..32]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 32); if n > 0 { dst.append(src[0..n]); } }
fn c48(dst: u8[..48]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 48); if n > 0 { dst.append(src[0..n]); } }
fn c64(dst: u8[..64]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 64); if n > 0 { dst.append(src[0..n]); } }
fn c128(dst: u8[..128]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 128); if n > 0 { dst.append(src[0..n]); } }
fn c256(dst: u8[..256]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 256); if n > 0 { dst.append(src[0..n]); } }

fn finite_conf(c: f32) -> f32 {
    if is_finite(c) { kui_ui::clamp01(c) } else { 0.0 }
}

fn ticket_new(id: const u8[:], subject: const u8[:], body: const u8[:]) -> Ticket {
    var t = Ticket {};
    c48(t.id, id);
    c128(t.subject, subject);
    c256(t.body, body);
    t
}

fn with_sender(t: Ticket, sender: const u8[:]) -> Ticket {
    var out = t;
    c64(out.sender, sender);
    out
}

fn with_channel(t: Ticket, ch: const u8[:]) -> Ticket {
    var out = t;
    c32(out.channel, ch);
    out
}

fn ticket_eq(a: const Ticket&, b: const Ticket&) -> bool {
    a.id == b.id && a.subject == b.subject && a.body == b.body && a.sender == b.sender && a.channel == b.channel
}

fn lane_new(id: const u8[:], label: const u8[:]) -> TicketLane {
    var l = TicketLane {};
    c32(l.id, id);
    c48(l.label, label);
    l
}

fn decision_new(lane: const u8[:], conf: f32) -> TicketDecision {
    var d = TicketDecision { confidence: finite_conf(conf), .. };
    c32(d.lane, lane);
    d
}

fn with_intent(d: TicketDecision, v: const u8[:]) -> TicketDecision {
    var out = d;
    c48(out.intent, v);
    out
}

fn with_sentiment(d: TicketDecision, v: const u8[:]) -> TicketDecision {
    var out = d;
    c32(out.sentiment, v);
    out
}

fn with_assignee(d: TicketDecision, v: const u8[:]) -> TicketDecision {
    var out = d;
    c48(out.assignee, v);
    out
}

fn match_brand(name: const u8[:]) -> kui::BrandMark, bool {
    if name.len >= 6 && name[0..6] == "Claude" { return kui::BrandMark.Claude, true; }
    if name.len >= 6 && name[0..6] == "Gemini" { return kui::BrandMark.Gemini, true; }
    if name.len >= 6 && name[0..6] == "OpenAI" { return kui::BrandMark.OpenAi, true; }
    if name == "Slack" { return kui::BrandMark.Slack, true; }
    if name == "Gmail" || name == "Email" { return kui::BrandMark.Gmail, true; }
    if name == "Intercom" { return kui::BrandMark.Intercom, true; }
    if name == "Zendesk" { return kui::BrandMark.Zendesk, true; }
    if name == "Linear" { return kui::BrandMark.Linear, true; }
    if name == "GitHub" { return kui::BrandMark.GitHub, true; }
    return kui::BrandMark.Kense, false;
}

// Local ChangingText for animated lane counters
struct CountRoll {
    cur_val: i64 = 0,
    shown: u8[..12] = [],
    previous: u8[..12] = [],
    has_shown: bool = false,
    direction: f32 = 1.0,
    clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
}

fn cr_copy(dst: u8[..12]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 12); if n > 0 { dst.append(src[0..n]); } }

fn cr_reset(c: CountRoll&, v: i64) {
    c.cur_val = v;
    c.shown.resize(0);
    format(c.shown, v);
    c.previous.resize(0);
    c.has_shown = true;
    c.clock.stop();
}

fn cr_set(c: CountRoll&, v: i64, rm: bool) {
    if !c.has_shown { cr_reset(c, v); return; }
    if c.cur_val == v { return; }
    cr_copy(c.previous, c.shown);
    c.shown.resize(0);
    format(c.shown, v);
    c.direction = if v < c.cur_val { -1.0 } else { 1.0 };
    c.cur_val = v;
    c.clock.restart(rm);
}

fn cr_render(c: CountRoll&, ui: kui_ui::Ui&, col: kgpui::Hsla, animate: bool) -> kui_ui::El {
    let rm = !animate;
    let elapsed, active = c.clock.time(0.24, rm);
    if active { ui.request_animation_frame(); }
    let em: f32 = 12.0;
    let lh: f32 = 16.0;
    if elapsed >= 0.24 || rm {
        return kui_ui::text_el(ui, c.shown).text_size(em).line_height(lh).text_color(col).whitespace_nowrap();
    }
    let in_t = kui_ui::ease(elapsed / 0.24);
    let out_t = kui_ui::standard_ease(elapsed / 0.14);
    let w_cur = max(kui_ui::measure_text_width(c.shown, em), kui_ui::measure_text_width(c.previous, em));
    var box = kui_ui::div(ui).relative().w(max(8.0, w_cur)).h(lh).overflow_hidden();
    if c.previous.len > 0 && elapsed < 0.14 {
        box = box.child(
            kui_ui::text_el(ui, c.previous)
                .absolute()
                .left(0.0)
                .top(-5.0 * c.direction * out_t)
                .text_size(em)
                .line_height(lh)
                .text_color(col.opacity(1.0 - out_t))
                .whitespace_nowrap(),
        );
    }
    box.child(
        kui_ui::text_el(ui, c.shown)
            .absolute()
            .left(0.0)
            .top(5.0 * c.direction * (1.0 - in_t))
            .text_size(em)
            .line_height(lh)
            .text_color(col.opacity(in_t))
            .whitespace_nowrap(),
    )
}

struct Entry {
    ticket: Ticket = Ticket {},
    status: TicketStatus = TicketStatus.Idle,
    request: u64 = 0,
    has_decision: bool = false,
    decision: TicketDecision = TicketDecision {},
    error: u8[..128] = [],
    route_failed: bool = false,
    clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
}

fn entry_new(t: Ticket, st: TicketStatus) -> Entry {
    Entry {
        ticket: t,
        status: st,
        request: 0,
        has_decision: false,
        decision: TicketDecision {},
        error: [],
        route_failed: false,
        clock: kui_ui::phase_clock_new(),
    }
}

struct TicketRouter {
    id_str: const u8[:] = "ticket-router",
    title: u8[..64] = [],
    model: u8[..64] = [],
    has_model: bool = false,
    lanes: TicketLane[..4] = [],
    entries: Entry[..32] = [],
    threshold: f32 = 0.75,
    concurrency: i64 = 1,
    request_seq: u64 = 0,
    paused: bool = false,
    visible: bool = true,
    lane_counts: CountRoll[5] = [CountRoll {}; 5],
    lane_pages: i64[5] = [0, 0, 0, 0, 0],
    review_options_id: u8[..48] = [],
    has_review_options: bool = false,
    content_width: f32 = 0.0,
    last_event: TicketRouterEvent = TicketRouterEvent.None,
    last_cancelled: u64 = 0,
}

fn tickets_per_page(w: f32) -> i64 {
    if w >= CONNECTOR_MIN_WIDTH { 3 } else { 2 }
}

fn new(title: const u8[:], lanes_in: const TicketLane[:], tickets_in: const Ticket[:]) -> TicketRouter {
    var r = TicketRouter {
        id_str: "ticket-router",
        title: [],
        model: [],
        has_model: false,
        lanes: [],
        entries: [],
        threshold: 0.75,
        concurrency: 1,
        request_seq: 0,
        paused: false,
        visible: true,
        lane_counts: [CountRoll {}; 5],
        lane_pages: [0, 0, 0, 0, 0],
        review_options_id: [],
        has_review_options: false,
        content_width: 0.0,
        last_event: TicketRouterEvent.None,
        last_cancelled: 0,
    };
    c64(r.title, title);
    var li: i64 = 0;
    while li < lanes_in.len && r.lanes.len < 4 {
        let ln = lanes_in[li];
        var dup = false;
        var j: i64 = 0;
        while j < r.lanes.len {
            if r.lanes[j].id == ln.id { dup = true; break; }
            j += 1;
        }
        if !dup { r.lanes.push(ln); }
        li += 1;
    }
    var ti: i64 = 0;
    while ti < tickets_in.len && r.entries.len < 32 {
        let tk = tickets_in[ti];
        var dup = false;
        var j: i64 = 0;
        while j < r.entries.len {
            if r.entries[j].ticket.id == tk.id { dup = true; break; }
            j += 1;
        }
        if !dup { r.entries.push(entry_new(tk, TicketStatus.Idle)); }
        ti += 1;
    }
    var ci: i64 = 0;
    while ci < 5 { cr_reset(r.lane_counts[ci], 0); ci += 1; }
    r
}

fn with_id(r: TicketRouter, id: const u8[:]) -> TicketRouter { TicketRouter { id_str: id, ..r } }
fn with_model(r: TicketRouter, model: const u8[:]) -> TicketRouter {
    var out = r;
    c64(out.model, model);
    out.has_model = out.model.len > 0;
    out
}
fn with_review_threshold(r: TicketRouter, thr: f32) -> TicketRouter {
    if is_finite(thr) { return TicketRouter { threshold: kui_ui::clamp01(thr), ..r }; }
    r
}
fn with_concurrency(r: TicketRouter, c: i64) -> TicketRouter {
    TicketRouter { concurrency: max(1, min(8, c)), ..r }
}

fn lane_exists(r: const TicketRouter&, lane_id: const u8[:]) -> i64 {
    var i: i64 = 0;
    while i < r.lanes.len {
        if r.lanes[i].id == lane_id { return i; }
        i += 1;
    }
    -1
}

fn entry_exists(r: const TicketRouter&, ticket_id: const u8[:]) -> i64 {
    var i: i64 = 0;
    while i < r.entries.len {
        if r.entries[i].ticket.id == ticket_id { return i; }
        i += 1;
    }
    -1
}

fn with_history(
    r: TicketRouter,
    assigned_t: const Ticket[:],
    assigned_d: const TicketDecision[:],
    review_t: const Ticket[:],
    review_d: const TicketDecision[:],
) -> TicketRouter {
    var out = r;
    var restored: Entry[..32] = [];
    let an = min(assigned_t.len, assigned_d.len);
    var ai: i64 = 0;
    while ai < an && restored.len + out.entries.len < 32 {
        let tk = assigned_t[ai];
        var dec = assigned_d[ai];
        dec.confidence = finite_conf(dec.confidence);
        if lane_exists(out, dec.lane) >= 0 && entry_exists(out, tk.id) < 0 {
            var dup = false;
            var k: i64 = 0;
            while k < restored.len { if restored[k].ticket.id == tk.id { dup = true; break; } k += 1; }
            if !dup {
                var en = entry_new(tk, TicketStatus.Routed);
                en.has_decision = true;
                en.decision = dec;
                restored.push(en);
            }
        }
        ai += 1;
    }
    let rn = min(review_t.len, review_d.len);
    var ri: i64 = 0;
    while ri < rn && restored.len + out.entries.len < 32 {
        let tk = review_t[ri];
        var dec = review_d[ri];
        dec.confidence = finite_conf(dec.confidence);
        if lane_exists(out, dec.lane) >= 0 && entry_exists(out, tk.id) < 0 {
            var dup = false;
            var k: i64 = 0;
            while k < restored.len { if restored[k].ticket.id == tk.id { dup = true; break; } k += 1; }
            if !dup {
                var en = entry_new(tk, TicketStatus.Review);
                en.has_decision = true;
                en.decision = dec;
                restored.push(en);
            }
        }
        ri += 1;
    }
    // Prepend restored before existing entries
    var combined: Entry[..32] = [];
    var ci: i64 = 0;
    while ci < restored.len && combined.len < 32 { combined.push(restored[ci]); ci += 1; }
    var ei: i64 = 0;
    while ei < out.entries.len && combined.len < 32 { combined.push(out.entries[ei]); ei += 1; }
    out.entries.resize(combined.len, Entry {});
    var fi: i64 = 0;
    while fi < combined.len { out.entries[fi] = combined[fi]; fi += 1; }

    // Sync initial lane counts
    var li: i64 = 0;
    while li < out.lanes.len {
        var cnt: i64 = 0;
        var e2: i64 = 0;
        while e2 < out.entries.len {
            if out.entries[e2].status == TicketStatus.Routed && out.entries[e2].has_decision && out.entries[e2].decision.lane == out.lanes[li].id {
                cnt += 1;
            }
            e2 += 1;
        }
        cr_reset(out.lane_counts[li], cnt);
        li += 1;
    }
    var rcnt: i64 = 0;
    var e3: i64 = 0;
    while e3 < out.entries.len {
        if out.entries[e3].status == TicketStatus.Review { rcnt += 1; }
        e3 += 1;
    }
    cr_reset(out.lane_counts[out.lanes.len], rcnt);
    out
}

fn status(r: const TicketRouter&, ticket_id: const u8[:]) -> TicketStatus, bool {
    let idx = entry_exists(r, ticket_id);
    if idx < 0 { return TicketStatus.Idle, false; }
    return r.entries[idx].status, true;
}

fn active_request(r: const TicketRouter&, ticket_id: const u8[:]) -> u64 {
    let idx = entry_exists(r, ticket_id);
    if idx < 0 { return 0; }
    r.entries[idx].request
}

fn is_paused(r: const TicketRouter&) -> bool { r.paused }

fn pump(r: TicketRouter&, rm: bool = false) {
    if r.paused || !r.visible { return; }
    let eff_rm = rm || kui::disabled_motion();
    var active_n: i64 = 0;
    var ai: i64 = 0;
    while ai < r.entries.len {
        if r.entries[ai].request != 0 { active_n += 1; }
        ai += 1;
    }
    var slots = max(0, r.concurrency - active_n);
    var i: i64 = 0;
    while i < r.entries.len && slots > 0 {
        let st = r.entries[i].status;
        if st == TicketStatus.Queued || st == TicketStatus.RouteQueued {
            r.request_seq += 1;
            if r.request_seq == 0 { r.request_seq = 1; }
            let req = r.request_seq;
            r.entries[i].request = req;
            r.entries[i].clock.restart(eff_rm);
            slots -= 1;
            if st == TicketStatus.RouteQueued {
                if r.entries[i].has_decision {
                    r.entries[i].status = TicketStatus.Routing;
                    r.last_event = TicketRouterEvent.RouteRequested;
                } else {
                    r.entries[i].request = 0;
                    r.entries[i].status = TicketStatus.Failed;
                    slots += 1;
                }
            } else {
                r.entries[i].status = TicketStatus.Classifying;
                r.last_event = TicketRouterEvent.ClassifyRequested;
            }
        }
        i += 1;
    }
}

fn run(r: TicketRouter&, rm: bool = false) {
    r.paused = false;
    var i: i64 = 0;
    while i < r.entries.len {
        if r.entries[i].status == TicketStatus.Idle {
            r.entries[i].status = TicketStatus.Queued;
        }
        i += 1;
    }
    pump(r, rm);
}

fn suspend_work(r: TicketRouter&) {
    var i: i64 = 0;
    while i < r.entries.len {
        if r.entries[i].request != 0 {
            r.last_cancelled = r.entries[i].request;
            r.last_event = TicketRouterEvent.Cancelled;
            r.entries[i].request = 0;
        }
        if r.entries[i].status == TicketStatus.Classifying {
            r.entries[i].status = TicketStatus.Queued;
        } else if r.entries[i].status == TicketStatus.Routing {
            r.entries[i].status = TicketStatus.RouteQueued;
        }
        i += 1;
    }
}

fn pause(r: TicketRouter&) {
    r.paused = true;
    suspend_work(r);
}

fn resume(r: TicketRouter&, rm: bool = false) {
    r.paused = false;
    pump(r, rm);
}

fn set_visible(r: TicketRouter&, vis: bool, rm: bool = false) {
    if r.visible != vis {
        r.visible = vis;
        if vis { pump(r, rm); } else { suspend_work(r); }
    }
}

fn set_ticket(r: TicketRouter&, tk: Ticket, rm: bool = false) {
    let idx = entry_exists(r, tk.id);
    if idx >= 0 {
        if ticket_eq(r.entries[idx].ticket, tk) { return; }
        if r.entries[idx].request != 0 {
            r.last_cancelled = r.entries[idx].request;
            r.last_event = TicketRouterEvent.Cancelled;
            r.entries[idx].request = 0;
        }
        let st = r.entries[idx].status;
        let working = st == TicketStatus.Classifying || st == TicketStatus.Queued || st == TicketStatus.Routing || st == TicketStatus.RouteQueued;
        r.entries[idx].ticket = tk;
        r.entries[idx].has_decision = false;
        r.entries[idx].error.resize(0);
        r.entries[idx].route_failed = false;
        r.entries[idx].status = if working { TicketStatus.Queued } else { TicketStatus.Idle };
    } else if r.entries.len < 32 {
        r.entries.push(entry_new(tk, TicketStatus.Queued));
    }
    pump(r, rm);
}

fn classified(r: TicketRouter&, request: u64, dec_in: TicketDecision, rm: bool = false) -> bool {
    if request == 0 { return false; }
    var idx: i64 = -1;
    var i: i64 = 0;
    while i < r.entries.len {
        if r.entries[i].request == request && r.entries[i].status == TicketStatus.Classifying {
            idx = i;
            break;
        }
        i += 1;
    }
    if idx < 0 { return false; }
    var dec = dec_in;
    dec.confidence = finite_conf(dec.confidence);
    if lane_exists(r, dec.lane) < 0 {
        if r.lanes.len == 0 {
            r.entries[idx].request = 0;
            r.entries[idx].status = TicketStatus.Failed;
            c128(r.entries[idx].error, "No destination available");
            pump(r, rm);
            return true;
        }
        dec.lane = r.lanes[0].id;
    }
    r.entries[idx].request = 0;
    r.entries[idx].route_failed = false;
    r.entries[idx].status = if dec.confidence < r.threshold { TicketStatus.Review } else { TicketStatus.RouteQueued };
    r.entries[idx].has_decision = true;
    r.entries[idx].decision = dec;
    r.entries[idx].clock.restart(rm || kui::disabled_motion());
    pump(r, rm);
    true
}

fn route_to(r: TicketRouter&, ticket_id: const u8[:], lane_id: const u8[:], rm: bool = false) -> bool {
    if lane_exists(r, lane_id) < 0 { return false; }
    let idx = entry_exists(r, ticket_id);
    if idx < 0 || !r.entries[idx].has_decision { return false; }
    if r.entries[idx].request != 0 {
        r.last_cancelled = r.entries[idx].request;
        r.last_event = TicketRouterEvent.Cancelled;
        r.entries[idx].request = 0;
    }
    c32(r.entries[idx].decision.lane, lane_id);
    r.entries[idx].status = TicketStatus.RouteQueued;
    r.entries[idx].error.resize(0);
    r.entries[idx].clock.restart(rm || kui::disabled_motion());
    pump(r, rm);
    true
}

fn routed(r: TicketRouter&, request: u64, ok: bool, err_msg: const u8[:] = "", rm: bool = false) -> bool {
    if request == 0 { return false; }
    var idx: i64 = -1;
    var i: i64 = 0;
    while i < r.entries.len {
        if r.entries[i].request == request && r.entries[i].status == TicketStatus.Routing {
            idx = i;
            break;
        }
        i += 1;
    }
    if idx < 0 { return false; }
    r.entries[idx].request = 0;
    r.entries[idx].clock.restart(rm || kui::disabled_motion());
    if ok {
        r.entries[idx].status = TicketStatus.Routed;
        r.entries[idx].error.resize(0);
        r.entries[idx].route_failed = false;
    } else {
        r.entries[idx].status = TicketStatus.Failed;
        c128(r.entries[idx].error, err_msg);
        r.entries[idx].route_failed = true;
    }
    pump(r, rm);
    true
}

fn failed(r: TicketRouter&, request: u64, err_msg: const u8[:], rm: bool = false) -> bool {
    if request == 0 { return false; }
    var idx: i64 = -1;
    var i: i64 = 0;
    while i < r.entries.len {
        if r.entries[i].request == request { idx = i; break; }
        i += 1;
    }
    if idx < 0 { return false; }
    r.entries[idx].route_failed = r.entries[idx].status == TicketStatus.Routing;
    r.entries[idx].request = 0;
    r.entries[idx].status = TicketStatus.Failed;
    c128(r.entries[idx].error, err_msg);
    r.entries[idx].clock.restart(rm || kui::disabled_motion());
    pump(r, rm);
    true
}

fn retry(r: TicketRouter&, ticket_id: const u8[:], rm: bool = false) -> bool {
    let idx = entry_exists(r, ticket_id);
    if idx < 0 || r.entries[idx].status != TicketStatus.Failed { return false; }
    r.entries[idx].status = if r.entries[idx].route_failed && r.entries[idx].has_decision {
        TicketStatus.RouteQueued
    } else {
        TicketStatus.Queued
    };
    r.entries[idx].error.resize(0);
    pump(r, rm);
    true
}

fn send_to_review(r: TicketRouter&, ticket_id: const u8[:], rm: bool = false) -> bool {
    if r.lanes.len == 0 { return false; }
    let idx = entry_exists(r, ticket_id);
    if idx < 0 || r.entries[idx].status != TicketStatus.Failed { return false; }
    if !r.entries[idx].has_decision {
        r.entries[idx].decision = decision_new(r.lanes[0].id, 0.0);
        r.entries[idx].has_decision = true;
    }
    r.entries[idx].status = TicketStatus.Review;
    r.entries[idx].error.resize(0);
    r.entries[idx].route_failed = false;
    r.entries[idx].clock.restart(rm || kui::disabled_motion());
    true
}

fn toggle_run(r: TicketRouter&, rm: bool) {
    if r.paused {
        resume(r, rm);
        return;
    }
    var any_work = false;
    var i: i64 = 0;
    while i < r.entries.len {
        let st = r.entries[i].status;
        if st == TicketStatus.Queued || st == TicketStatus.Classifying || st == TicketStatus.RouteQueued || st == TicketStatus.Routing {
            any_work = true;
            break;
        }
        i += 1;
    }
    if any_work { pause(r); } else { run(r, rm); }
}

fn lane_item_count(r: const TicketRouter&, lane_i: i64) -> i64 {
    var cnt: i64 = 0;
    var i: i64 = 0;
    if lane_i < r.lanes.len {
        while i < r.entries.len {
            if r.entries[i].status == TicketStatus.Routed && r.entries[i].has_decision && r.entries[i].decision.lane == r.lanes[lane_i].id {
                cnt += 1;
            }
            i += 1;
        }
    } else {
        while i < r.entries.len {
            if r.entries[i].status == TicketStatus.Review { cnt += 1; }
            i += 1;
        }
    }
    cnt
}

fn change_page(r: TicketRouter&, lane_i: i64, delta: i64, per_page: i64) {
    if lane_i < 0 || lane_i > r.lanes.len || lane_i >= 5 { return; }
    let total = lane_item_count(r, lane_i);
    let last = max(0, total - 1) / max(1, per_page);
    r.lane_pages[lane_i] = max(0, min(last, r.lane_pages[lane_i] + delta));
    if lane_i == r.lanes.len {
        r.has_review_options = false;
        r.review_options_id.resize(0);
    }
}

fn draw_connector(ui: kui_ui::Ui&, w: f32, cols: i64, pulse_lane: i64, pulse_t: f32, p: kui::Paint) -> kui_ui::El {
    let h: f32 = 24.0;
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let col_w = (w - 8.0 * (cols - 1)) / max(1, cols);
    let start_x = w * 0.5;

    var ci: i64 = 0;
    while ci < cols {
        let end_x = col_w * (ci + 0.5) + 8.0 * ci;
        // Base 1.0px stroke
        pb.reset();
        pb.move_to(kui_ui::point(start_x, 0.0));
        var st: i64 = 1;
        while st <= 16 {
            let t = (st as f32) / 16.0;
            let sx = t * t * (3.0 - 2.0 * t);
            pb.line_to(kui_ui::point(start_x + (end_x - start_x) * sx, h * t));
            st += 1;
        }
        pb.stroke_into(dl, 1.0, p.line, false);

        // Pulse segment (1.0px, skip review column i + 1 < cols, no tip dot)
        if pulse_lane == ci && ci + 1 < cols && pulse_t > 0.0 && pulse_t < 1.0 {
            let from_t = max(0.0, pulse_t - 0.14);
            pb.reset();
            var ps: i64 = 0;
            while ps <= 16 {
                let t = from_t + (pulse_t - from_t) * (ps / 16.0);
                let sx = t * t * (3.0 - 2.0 * t);
                let pt = kui_ui::point(start_x + (end_x - start_x) * sx, h * t);
                if ps == 0 { pb.move_to(pt); } else { pb.line_to(pt); }
                ps += 1;
            }
            pb.stroke_into(dl, 1.0, p.bright, false);
        }
        ci += 1;
    }
    kui_ui::canvas_el(ui, max(1.0, w), h, dl.vertices)
}

fn page_controls_el(
    ui: kui_ui::Ui&,
    base: u64,
    lane_i: i64,
    label: const u8[:],
    page: i64,
    last: i64,
    zh: bool,
    rad: f32,
    p: kui::Paint,
) -> kui_ui::El, bool {
    if last <= 0 { return kui_ui::div(ui), false; }
    let newer_lbl = if zh { "较新" } else { "Newer" };
    let older_lbl = if zh { "较早" } else { "Older" };
    var row = kui_ui::div(ui).flex_row().flex_wrap().items_center().gap(4.0);
    if page > 0 {
        var na: u8[>..] = [];
        format(na, newer_lbl, " ", label);
        row = row.child(
            kui::face(ui, "", na, 32.0, rad, kui::Tone.Clear)
                .id_u64(kui_ui::eid_index(kui_ui::eid_child(base, "newer"), lane_i))
                .px_pad(6.0)
                .hover_bg(p.hover)
                .text(newer_lbl),
        );
    }
    var pg_txt: u8[>..] = [];
    format(pg_txt, page + 1, " / ", last + 1);
    row = row.child(kui_ui::text_el(ui, pg_txt).text_size(11.0).text_color(p.secondary));
    if page < last {
        var oa: u8[>..] = [];
        format(oa, older_lbl, " ", label);
        row = row.child(
            kui::face(ui, "", oa, 32.0, rad, kui::Tone.Clear)
                .id_u64(kui_ui::eid_index(kui_ui::eid_child(base, "older"), lane_i))
                .px_pad(6.0)
                .hover_bg(p.hover)
                .text(older_lbl),
        );
    }
    return row, true;
}

fn render(r: TicketRouter&, ui: kui_ui::Ui&) -> kui_ui::El, TicketRouterEvent {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let animate = r.visible && !rm;

    r.last_event = TicketRouterEvent.None;

    let base = kui_ui::eid_hash(r.id_str);
    let run_id = kui_ui::eid_child(base, "run");

    // Measure card width -> content_width = width - 34
    let card_b = ui.bounds_of(base);
    if card_b.size.width > 1.0 {
        let next_cw = max(0.0, card_b.size.width - 34.0);
        if abs(next_cw - r.content_width) > 0.5 {
            r.content_width = next_cw;
            ui.request_animation_frame();
        }
    }
    let width = if r.content_width > 1.0 { r.content_width } else { max(0.0, min(840.0, ui.viewport_w) - 34.0) };
    let wide = width >= CONNECTOR_MIN_WIDTH && r.lanes.len <= 3;
    let per_page = tickets_per_page(width);
    let columns: i64 = if wide {
        min(4, r.lanes.len + 1)
    } else if width >= 256.0 {
        2
    } else {
        1
    };

    // Handle interactions: Run/Pause, Retry, Send to review, Confirm review, Review options, Alternatives, Pagination
    if ui.was_clicked(run_id) {
        toggle_run(r, rm);
    }
    var pi_c: i64 = 0;
    while pi_c <= r.lanes.len {
        if ui.was_clicked(kui_ui::eid_index(kui_ui::eid_child(base, "newer"), pi_c)) {
            change_page(r, pi_c, -1, per_page);
        }
        if ui.was_clicked(kui_ui::eid_index(kui_ui::eid_child(base, "older"), pi_c)) {
            change_page(r, pi_c, 1, per_page);
        }
        pi_c += 1;
    }
    var ei_c: i64 = 0;
    while ei_c < r.entries.len {
        let tid = r.entries[ei_c].ticket.id;
        if ui.was_clicked(kui_ui::eid_index(kui_ui::eid_child(base, "retry"), ei_c)) {
            let _ = retry(r, tid, rm);
        }
        if ui.was_clicked(kui_ui::eid_index(kui_ui::eid_child(base, "manual-review"), ei_c)) {
            let _ = send_to_review(r, tid, rm);
        }
        if ui.was_clicked(kui_ui::eid_index(kui_ui::eid_child(base, "confirm"), ei_c)) && r.entries[ei_c].has_decision {
            r.has_review_options = false;
            r.review_options_id.resize(0);
            let ln = r.entries[ei_c].decision.lane;
            let _ = route_to(r, tid, ln, rm);
        }
        if ui.was_clicked(kui_ui::eid_index(kui_ui::eid_child(base, "review-options"), ei_c)) {
            if r.has_review_options && r.review_options_id == tid {
                r.has_review_options = false;
                r.review_options_id.resize(0);
            } else {
                c48(r.review_options_id, tid);
                r.has_review_options = true;
            }
        }
        var alt_j: i64 = 0;
        while alt_j < r.lanes.len {
            if ui.was_clicked(kui_ui::eid_index(kui_ui::eid_child(base, "alt"), ei_c * 16 + alt_j)) {
                r.has_review_options = false;
                r.review_options_id.resize(0);
                let _ = route_to(r, tid, r.lanes[alt_j].id, rm);
            }
            alt_j += 1;
        }
        ei_c += 1;
    }

    // Compute counts & active/departing/featured queue items
    var completed: i64 = 0;
    var working: i64 = 0;
    var active_idx: i64 = -1;
    var any_failed = false;
    var ci: i64 = 0;
    while ci < r.entries.len {
        let st = r.entries[ci].status;
        if st == TicketStatus.Routed { completed += 1; }
        if st == TicketStatus.Queued || st == TicketStatus.Classifying || st == TicketStatus.RouteQueued || st == TicketStatus.Routing {
            working += 1;
        }
        if active_idx < 0 && (st == TicketStatus.Classifying || st == TicketStatus.Routing) {
            active_idx = ci;
        }
        if st == TicketStatus.Failed { any_failed = true; }
        ci += 1;
    }

    // Header
    let btn_lbl = if r.paused {
        if zh { "继续" } else { "Resume" }
    } else if working > 0 {
        if zh { "暂停" } else { "Pause" }
    } else {
        if zh { "开始" } else { "Start" }
    };
    var hdr_left = kui_ui::div(ui)
        .min_w_0()
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(7.0);
    if r.has_model {
        let mbm, has_mbm = match_brand(r.model);
        if has_mbm { hdr_left = hdr_left.child(kui::brand_mark_el(ui, mbm, 14.0, p.ink)); }
    }
    hdr_left = hdr_left.child(kui_ui::text_el(ui, r.title).min_w_0().text_size(16.0).font_medium().text_color(p.ink).truncate());
    if width >= 400.0 && r.has_model {
        hdr_left = hdr_left.child(kui_ui::text_el(ui, r.model).min_w_0().text_size(12.0).text_color(p.secondary).truncate());
    }
    if wide {
        var rt_txt: u8[>..] = [];
        format(rt_txt, completed, " ", if zh { "已分配" } else { "routed" });
        hdr_left = hdr_left.child(kui_ui::text_el(ui, rt_txt).text_size(12.0).text_color(p.faint));
    }

    let header = kui_ui::div(ui)
        .w_full()
        .min_h(48.0)
        .flex_row()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(hdr_left)
        .child(
            kui::face(ui, "", btn_lbl, 32.0, rad, kui::Tone.Surface)
                .id_u64(run_id)
                .px_pad(8.0)
                .border_1()
                .border_color(p.line)
                .hover_bg(p.hover)
                .child(kui_ui::text_el(ui, if !r.paused && working > 0 { "Ⅱ" } else { "▷" }).text_size(12.0).text_color(p.secondary))
                .child(kui_ui::text_el(ui, btn_lbl).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap()),
        );

    // Departing crossfade detection (0.26s)
    var dep_idx: i64 = -1;
    var dep_age: f32 = 99.0;
    if animate {
        var di: i64 = 0;
        while di < r.entries.len {
            let st = r.entries[di].status;
            if st == TicketStatus.Routed || st == TicketStatus.Review {
                let a = r.entries[di].clock.age(false);
                if a < 0.26 && a < dep_age {
                    dep_age = a;
                    dep_idx = di;
                }
            }
            di += 1;
        }
        if dep_idx >= 0 {
            let dt_c, d_act = r.entries[dep_idx].clock.time(0.26, false);
            dep_age = dt_c;
            if d_act { ui.request_animation_frame(); }
        }
    }

    var featured_idx: i64 = -1;
    if dep_idx >= 0 && dep_age < 0.10 {
        featured_idx = dep_idx;
    } else if active_idx >= 0 {
        featured_idx = active_idx;
    } else {
        var fi: i64 = 0;
        while fi < r.entries.len {
            let st = r.entries[fi].status;
            if st == TicketStatus.Idle || st == TicketStatus.Queued || st == TicketStatus.RouteQueued {
                featured_idx = fi;
                break;
            }
            fi += 1;
        }
    }

    // Queue card(s)
    var queue = kui_ui::div(ui).w_full().flex_col().gap(6.0);
    if featured_idx < 0 && !any_failed {
        queue = queue.child(
            kui_ui::div(ui)
                .id_u64(kui_ui::eid_child(base, "caught-up"))
                .role(kgpui::Role.Status)
                .w_full()
                .min_h(160.0)
                .flex_row()
                .items_center()
                .justify_center()
                .rounded(rad)
                .border_1()
                .border_color(p.line)
                .child(kui_ui::text_el(ui, if zh { "已处理完毕" } else { "All caught up" }).text_size(13.0).text_color(p.secondary)),
        );
    }

    var qi: i64 = 0;
    while qi < r.entries.len {
        let st = r.entries[qi].status;
        if qi == featured_idx || st == TicketStatus.Failed {
            let st_lbl: const u8[:] = match st {
                Idle => if zh { "等待中" } else { "Waiting" },
                Queued => if zh { "排队中" } else { "Queued" },
                Classifying => if zh { "分类中" } else { "Classifying" },
                RouteQueued => if zh { "等待分配" } else { "Awaiting assignment" },
                Routing => if zh { "分配中" } else { "Assigning" },
                Failed => if zh { "失败" } else { "Failed" },
                Review => if zh { "待审核" } else { "Needs review" },
                Routed => if zh { "已分配" } else { "Assigned" },
            };
            var fade: f32 = 1.0;
            if dep_idx >= 0 && qi == featured_idx {
                if dep_idx == qi { fade = 1.0 - kui_ui::ease(dep_age / 0.10); }
                else { fade = kui_ui::ease(kui_ui::clamp01((dep_age - 0.10) / 0.16)); }
            } else if animate && st == TicketStatus.Classifying {
                let ca, c_act = r.entries[qi].clock.time(0.22, false);
                if c_act { ui.request_animation_frame(); }
                fade = kui_ui::ease(ca / 0.22);
            }
            let busy = st == TicketStatus.Classifying || st == TicketStatus.Routing;
            if animate && busy { ui.request_animation_frame(); }
            let shimmer: f32 = if animate && busy { 0.76 + 0.24 * sin(r.entries[qi].clock.age(false) * 3.0) } else { 1.0 };

            var info = kui_ui::div(ui).min_w_0().flex_1().flex_col().gap(4.0);
            if r.entries[qi].ticket.sender.len > 0 {
                let cbm, has_cbm = match_brand(r.entries[qi].ticket.channel);
                var srow = kui_ui::div(ui).flex_row().items_center().gap(5.0);
                if has_cbm { srow = srow.child(kui::brand_mark_el(ui, cbm, 13.0, p.ink)); }
                srow = srow.child(kui_ui::text_el(ui, r.entries[qi].ticket.sender).min_w_0().text_size(12.0).text_color(p.secondary).truncate());
                info = info.child(srow);
            }
            info = info
                .child(kui_ui::text_el(ui, r.entries[qi].ticket.subject).text_size(13.0).font_medium().text_color(p.ink).truncate())
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .max_h(36.0)
                        .overflow_hidden()
                        .child(kui_ui::text_el(ui, r.entries[qi].ticket.body).text_size(12.0).line_height(18.0).text_color(p.secondary)),
                );

            var row_box = kui_ui::div(ui)
                .w_full()
                .min_h(160.0)
                .p(12.0)
                .flex_row()
                .flex_wrap()
                .items_center()
                .justify_between()
                .gap(6.0)
                .opacity(fade)
                .relative()
                .top(3.0 * (1.0 - fade))
                .child(info)
                .child(
                    kui_ui::text_el(ui, st_lbl)
                        .id_u64(kui_ui::eid_index(kui_ui::eid_child(base, "active-status"), qi))
                        .role(kgpui::Role.Status)
                        .text_size(12.0)
                        .text_color(if st == TicketStatus.Failed { p.danger } else { p.secondary })
                        .opacity(shimmer),
                );

            if r.entries[qi].has_decision {
                let dec = r.entries[qi].decision;
                var label_age: f32 = 0.15;
                if animate && st == TicketStatus.Routing {
                    let la, l_act = r.entries[qi].clock.time(0.15, false);
                    if l_act { ui.request_animation_frame(); }
                    label_age = la;
                }
                var chips = kui_ui::div(ui)
                    .w_full()
                    .flex_row()
                    .flex_wrap()
                    .items_center()
                    .gap(8.0)
                    .pt(8.0)
                    .border_t_1()
                    .border_color(p.line);

                var chip_idx: i64 = 0;
                if dec.intent.len > 0 {
                    let cop = kui_ui::ease(kui_ui::clamp01((label_age - chip_idx * 0.05) / 0.05));
                    chips = chips.child(
                        kui_ui::div(ui).px_pad(6.0).py_pad(2.0).rounded(4.0).bg(p.stage).opacity(cop)
                            .child(kui_ui::text_el(ui, dec.intent).text_size(12.0).text_color(p.secondary)),
                    );
                    chip_idx += 1;
                }
                if dec.sentiment.len > 0 {
                    let cop = kui_ui::ease(kui_ui::clamp01((label_age - chip_idx * 0.05) / 0.05));
                    chips = chips.child(
                        kui_ui::div(ui).px_pad(6.0).py_pad(2.0).rounded(4.0).bg(p.stage).opacity(cop)
                            .child(kui_ui::text_el(ui, dec.sentiment).text_size(12.0).text_color(p.secondary)),
                    );
                    chip_idx += 1;
                }
                let conf_op = kui_ui::ease(kui_ui::clamp01((label_age - chip_idx * 0.05) / 0.05));
                let pct = round(dec.confidence * 100.0) as i64;
                chips = chips.child(
                    kui_ui::div(ui).px_pad(6.0).py_pad(2.0).rounded(4.0).bg(p.stage).opacity(conf_op)
                        .child(kui_ui::text_el(ui, str(pct, "%")).text_size(12.0).text_color(p.secondary)),
                );
                row_box = row_box.child(chips);

                let dl_i = lane_exists(r, dec.lane);
                if dl_i >= 0 {
                    var dest: u8[>..] = [];
                    format(dest, "→ ", r.lanes[dl_i].label);
                    if dec.assignee.len > 0 { format(dest, " · ", dec.assignee); }
                    row_box = row_box.child(kui_ui::text_el(ui, dest).w_full().min_w_0().text_size(12.0).text_color(p.secondary).truncate());
                }
            }

            if st == TicketStatus.Failed {
                if r.entries[qi].error.len > 0 {
                    row_box = row_box.child(kui_ui::text_el(ui, r.entries[qi].error).text_size(12.0).text_color(p.danger));
                }
                let retry_lbl = if zh { "重试" } else { "Retry" };
                var ra: u8[>..] = [];
                format(ra, retry_lbl, " ", r.entries[qi].ticket.subject);
                row_box = row_box.child(
                    kui::face(ui, "", ra, 32.0, rad, kui::Tone.Surface)
                        .id_u64(kui_ui::eid_index(kui_ui::eid_child(base, "retry"), qi))
                        .px_pad(8.0)
                        .border_1()
                        .border_color(p.line)
                        .hover_bg(p.hover)
                        .text(retry_lbl),
                );
                if r.lanes.len > 0 {
                    let sr_lbl = if zh { "送交审核" } else { "Send to review" };
                    row_box = row_box.child(
                        kui::face(ui, "", sr_lbl, 32.0, rad, kui::Tone.Clear)
                            .id_u64(kui_ui::eid_index(kui_ui::eid_child(base, "manual-review"), qi))
                            .px_pad(8.0)
                            .hover_bg(p.hover)
                            .text(sr_lbl),
                    );
                }
            }

            queue = queue.child(
                kui_ui::div(ui)
                    .id_u64(kui_ui::eid_index(kui_ui::eid_child(base, "entry"), qi))
                    .w_full()
                    .rounded(rad)
                    .border_1()
                    .border_color(if active_idx == qi { p.ink.opacity(0.16) } else { p.line })
                    .bg(p.panel)
                    .overflow_hidden()
                    .child(row_box),
            );
        }
        qi += 1;
    }

    // Pulse calculation for connector
    var pulse_lane: i64 = -1;
    var pulse_t: f32 = 0.0;
    if animate && wide && active_idx >= 0 && r.entries[active_idx].status == TicketStatus.Routing && r.entries[active_idx].has_decision {
        let dl = lane_exists(r, r.entries[active_idx].decision.lane);
        if dl >= 0 {
            let age_p, p_act = r.entries[active_idx].clock.time(0.15 + ROUTE_TRAVEL_SECONDS, false);
            if p_act { ui.request_animation_frame(); }
            let phase = (age_p - 0.15) / ROUTE_TRAVEL_SECONDS;
            if phase > 0.0 && phase < 1.0 {
                pulse_lane = dl;
                pulse_t = kui_ui::ease(phase);
            }
        }
    }

    // Build destination lane panels + review panel
    var panel_els: i32[..5] = [];
    var li: i64 = 0;
    while li < r.lanes.len {
        let ln = r.lanes[li];
        var matched: i64[..32] = [];
        var ei: i64 = 0;
        while ei < r.entries.len {
            if r.entries[ei].status == TicketStatus.Routed && r.entries[ei].has_decision && r.entries[ei].decision.lane == ln.id {
                matched.push(ei);
            }
            ei += 1;
        }
        let total = matched.len;
        let last_pg = max(0, total - 1) / max(1, per_page);
        let page = min(r.lane_pages[li], last_pg);
        r.lane_pages[li] = page;
        cr_set(r.lane_counts[li], total, !animate);

        var l_aria: u8[>..] = [];
        format(l_aria, ln.label, " · ", total);

        var panel = kui_ui::div(ui)
            .id_u64(kui_ui::eid_index(kui_ui::eid_child(base, "lane"), li))
            .role(kgpui::Role.List)
            .aria_label(l_aria)
            .flex_1()
            .min_w_0()
            .min_h(136.0)
            .rounded(rad)
            .bg(p.stage)
            .p(3.0)
            .flex_col()
            .child(
                kui_ui::div(ui)
                    .h(32.0)
                    .px_pad(8.0)
                    .flex_row()
                    .items_center()
                    .justify_between()
                    .gap(8.0)
                    .child(kui_ui::text_el(ui, ln.label).text_size(14.0).font_medium().text_color(p.ink).truncate())
                    .child(cr_render(r.lane_counts[li], ui, p.secondary, animate)),
            );

        // Newest first (reversed)
        let skip = page * per_page;
        var shown: i64 = 0;
        var rev_k: i64 = total - 1 - skip;
        while rev_k >= 0 && shown < per_page {
            let e_idx = matched[rev_k];
            let dec = r.entries[e_idx].decision;
            var landing: f32 = 1.0;
            if animate {
                let la, l_act = r.entries[e_idx].clock.time(ROUTE_TRAVEL_SECONDS, false);
                if l_act { ui.request_animation_frame(); }
                landing = kui_ui::ease(la / ROUTE_TRAVEL_SECONDS);
            }
            let cbm, has_cbm = match_brand(r.entries[e_idx].ticket.channel);
            let pct = round(dec.confidence * 100.0) as i64;
            panel = panel.child(
                kui_ui::div(ui)
                    .id_u64(kui_ui::eid_index(kui_ui::eid_child(base, "lane-item"), li * 100 + shown))
                    .role(kgpui::Role.ListItem)
                    .relative()
                    .top(3.0 * (1.0 - landing))
                    .opacity(landing)
                    .h(52.0)
                    .px_pad(8.0)
                    .rounded(rad)
                    .hover_bg(p.ink.opacity(0.05))
                    .flex_col()
                    .justify_center()
                    .gap(2.0)
                    .child(
                        kui_ui::div(ui)
                            .flex_row()
                            .items_center()
                            .gap(6.0)
                            .when(has_cbm) { it.child(kui::brand_mark_el(ui, cbm, 12.0, p.ink)) }
                            .child(kui_ui::text_el(ui, r.entries[e_idx].ticket.subject).min_w_0().text_size(14.0).line_height(20.0).text_color(p.ink).truncate()),
                    )
                    .child(
                        kui_ui::div(ui)
                            .flex_row()
                            .items_center()
                            .gap(6.0)
                            .child(kui_ui::text_el(ui, dec.assignee).flex_1().min_w_0().text_size(12.0).line_height(18.0).text_color(p.secondary).truncate())
                            .child(kui_ui::text_el(ui, str(pct, "%")).text_size(12.0).line_height(18.0).text_color(p.faint)),
                    ),
            );
            rev_k -= 1;
            shown += 1;
        }
        let pg_el, has_pg = page_controls_el(ui, base, li, ln.label, page, last_pg, zh, rad, p);
        if has_pg { panel = panel.child(pg_el); }
        panel_els.push(panel.idx);
        li += 1;
    }

    // Review lane panel (neutral bg(p.stage), NO amber border!)
    var rev_matched: i64[..32] = [];
    var rmi: i64 = 0;
    while rmi < r.entries.len {
        if r.entries[rmi].status == TicketStatus.Review { rev_matched.push(rmi); }
        rmi += 1;
    }
    let rev_lane = r.lanes.len;
    let rev_total = rev_matched.len;
    let rev_last = max(0, rev_total - 1) / max(1, per_page);
    let rev_page = min(r.lane_pages[rev_lane], rev_last);
    r.lane_pages[rev_lane] = rev_page;
    cr_set(r.lane_counts[rev_lane], rev_total, !animate);
    let rev_lbl = if zh { "待审核" } else { "Needs review" };
    var rev_aria: u8[>..] = [];
    format(rev_aria, rev_lbl, " · ", rev_total);

    var rev_panel = kui_ui::div(ui)
        .id_u64(kui_ui::eid_child(base, "review"))
        .role(kgpui::Role.List)
        .aria_label(rev_aria)
        .flex_1()
        .min_w_0()
        .min_h(136.0)
        .rounded(rad)
        .bg(p.stage)
        .p(3.0)
        .flex_col()
        .child(
            kui_ui::div(ui)
                .h(32.0)
                .px_pad(8.0)
                .flex_row()
                .items_center()
                .justify_between()
                .gap(8.0)
                .child(kui_ui::text_el(ui, rev_lbl).text_size(14.0).font_medium().text_color(p.ink).truncate())
                .child(cr_render(r.lane_counts[rev_lane], ui, p.secondary, animate)),
        );

    let r_skip = rev_page * per_page;
    var r_shown: i64 = 0;
    var r_k: i64 = rev_total - 1 - r_skip;
    while r_k >= 0 && r_shown < per_page {
        let e_idx = rev_matched[r_k];
        if r.entries[e_idx].has_decision {
            let dec = r.entries[e_idx].decision;
            let dl_i = lane_exists(r, dec.lane);
            let sug_lbl: const u8[:] = if dl_i >= 0 { r.lanes[dl_i].label } else { "" };
            let pct = round(dec.confidence * 100.0) as i64;
            var conf_aria: u8[>..] = [];
            format(conf_aria, if zh { "分配" } else { "Route" }, " ", r.entries[e_idx].ticket.subject, ", ", pct, "%: ", sug_lbl);
            let expanded = r.has_review_options && r.review_options_id == r.entries[e_idx].ticket.id;
            let cbm, has_cbm = match_brand(r.entries[e_idx].ticket.channel);

            var top_row = kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .min_w_0()
                .gap(2.0)
                .child(
                    kui::face(ui, "", conf_aria, 52.0, rad, kui::Tone.Clear)
                        .id_u64(kui_ui::eid_index(kui_ui::eid_child(base, "confirm"), e_idx))
                        .flex_1()
                        .min_w_0()
                        .px_pad(8.0)
                        .flex_col()
                        .items_start()
                        .justify_center()
                        .gap(2.0)
                        .hover_bg(p.ink.opacity(0.05))
                        .child(
                            kui_ui::div(ui)
                                .w_full()
                                .flex_row()
                                .items_center()
                                .gap(6.0)
                                .when(has_cbm) { it.child(kui::brand_mark_el(ui, cbm, 12.0, p.ink)) }
                                .child(kui_ui::text_el(ui, r.entries[e_idx].ticket.subject).min_w_0().text_size(14.0).text_color(p.ink).truncate()),
                        )
                        .child(
                            kui_ui::div(ui)
                                .w_full()
                                .flex_row()
                                .items_center()
                                .justify_between()
                                .gap(4.0)
                                .child(kui_ui::text_el(ui, str(sug_lbl, "?")).min_w_0().text_size(12.0).text_color(p.secondary).truncate())
                                .child(kui_ui::text_el(ui, str(pct, "%")).text_size(12.0).text_color(p.secondary)),
                        ),
                );

            if r.lanes.len > 1 {
                top_row = top_row.child(
                    kui::face(ui, "", if zh { "其他队列" } else { "Other destinations" }, 28.0, rad, kui::Tone.Clear)
                        .id_u64(kui_ui::eid_index(kui_ui::eid_child(base, "review-options"), e_idx))
                        .w(28.0)
                        .expanded(expanded)
                        .hover_bg(p.hover)
                        .child(kui_ui::text_el(ui, "…").text_size(14.0).text_color(p.secondary)),
                );
            }

            var item_card = kui_ui::div(ui)
                .id_u64(kui_ui::eid_index(kui_ui::eid_child(base, "review-item"), e_idx))
                .role(kgpui::Role.ListItem)
                .min_w_0()
                .flex_col()
                .child(top_row);

            if expanded {
                var alts = kui_ui::div(ui).flex_row().flex_wrap().gap(3.0).px_pad(5.0).pb(5.0);
                var aj: i64 = 0;
                while aj < r.lanes.len {
                    if r.lanes[aj].id != dec.lane {
                        alts = alts.child(
                            kui::face(ui, "", r.lanes[aj].label, 28.0, rad, kui::Tone.Surface)
                                .id_u64(kui_ui::eid_index(kui_ui::eid_child(base, "alt"), e_idx * 16 + aj))
                                .px_pad(6.0)
                                .border_1()
                                .border_color(p.line)
                                .hover_bg(p.hover)
                                .text_size(12.0)
                                .text(r.lanes[aj].label),
                        );
                    }
                    aj += 1;
                }
                item_card = item_card.child(alts);
            }
            rev_panel = rev_panel.child(item_card);
        }
        r_k -= 1;
        r_shown += 1;
    }

    let rpg_el, has_rpg = page_controls_el(ui, base, rev_lane, rev_lbl, rev_page, rev_last, zh, rad, p);
    if has_rpg { rev_panel = rev_panel.child(rpg_el); }
    panel_els.push(rev_panel.idx);

    // Responsive grid of lanes (1, 2, or up to 4 columns)
    var lanes_grid = kui_ui::div(ui).w_full().flex_col().gap(8.0);
    var gi: i64 = 0;
    while gi < panel_els.len {
        var row = kui_ui::div(ui).w_full().flex_row().items_stretch().gap(8.0);
        var c_i: i64 = 0;
        while c_i < columns {
            if gi + c_i < panel_els.len {
                row = row.child(kui_ui::El { idx: panel_els[gi + c_i], ui: ui });
            } else {
                row = row.child(kui_ui::div(ui).flex_1().min_w_0());
            }
            c_i += 1;
        }
        lanes_grid = lanes_grid.child(row);
        gi += columns;
    }

    var card = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(r.title)
        .w_full()
        .max_w(840.0)
        .rounded(rad)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .p(16.0)
        .flex_col()
        .gap(12.0)
        .child(header)
        .child(queue);

    if wide {
        card = card.child(draw_connector(ui, width, columns, pulse_lane, pulse_t, p));
    }
    card = card.child(lanes_grid);

    return card, r.last_event;
}

struct RouterDemoSlot {
    router: TicketRouter = TicketRouter {},
    next_sample: i64 = 1,
    req_id: u64 = 0,
    req_start: f64 = 0.0,
    fail_next: bool = false,
}

var demo_slots: RouterDemoSlot[24] = [RouterDemoSlot {}; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let slot .= demo_slots[ui.preview_slot];

    if ui.begin_demo("demo:ticket-router", true) {
        let lanes: TicketLane[3] = if zh {
            [lane_new("support", "技术支持"), lane_new("billing", "账单计费"), lane_new("sales", "企业销售")]
        } else {
            [lane_new("support", "Support"), lane_new("billing", "Billing"), lane_new("sales", "Sales")]
        };
        let tickets: Ticket[3] = if zh {
            [
                with_channel(with_sender(ticket_new("t1", "SAML 单点登录重定向循环", "配置 Okta 元数据后，用户登录时一直跳转回登录页。"), "陈明"), "Intercom"),
                with_channel(with_sender(ticket_new("t2", "三月发票增值税号需要更新", "请协助重新开具 3 月账单并补充我们的欧洲税号。"), "林晓"), "Gmail"),
                with_channel(with_sender(ticket_new("t3", "年度企业版扩容及合规审计", "我们需要将席位从 50 增至 180，并咨询 SOC 2 报告。"), "周宁"), "Slack"),
            ]
        } else {
            [
                with_channel(with_sender(ticket_new("t1", "SAML SSO redirect loop", "After uploading Okta metadata, users loop back to sign-in."), "Alex Rivera"), "Intercom"),
                with_channel(with_sender(ticket_new("t2", "Update VAT ID on March invoice", "Could you reissue invoice #4082 with our EU VAT number?"), "Nora Patel"), "Gmail"),
                with_channel(with_sender(ticket_new("t3", "Enterprise seat expansion & SOC 2", "Looking to grow from 50 to 180 seats and review compliance."), "Samira Chen"), "Slack"),
            ]
        };
        let hist_t: Ticket[1] = [with_channel(ticket_new("h1", if zh { "Webhook 签名校验失败" } else { "Webhook signature mismatch" }, ""), "Linear")];
        let hist_d: TicketDecision[1] = [with_assignee(decision_new("support", 0.94), "Priya")];
        let rev_t: Ticket[1] = [with_channel(ticket_new("r1", if zh { "试用期账单折扣申请" } else { "Trial billing discount request" }, ""), "Gmail")];
        let rev_d: TicketDecision[1] = [with_assignee(decision_new("billing", 0.62), "Devon")];
        slot.router = with_history(
            with_model(with_id(new(if zh { "收件箱路由" } else { "Inbox router" }, lanes, tickets), "ticket-router"), "Claude Haiku 5.5"),
            hist_t,
            hist_d,
            rev_t,
            rev_d,
        );
        slot.next_sample = 1;
        slot.req_id = 0;
        slot.fail_next = false;
    }

    let add_id = kui_ui::eid_hash("demo:ticket-add");
    let fail_id = kui_ui::eid_hash("demo:ticket-fail");
    if ui.was_clicked(add_id) {
        var sid: u8[..48] = [];
        format(sid, "sample-", slot.next_sample);
        var subj: u8[..128] = [];
        if zh { format(subj, "新工单 #", slot.next_sample, "：API 限流咨询"); }
        else { format(subj, "Incoming ticket #", slot.next_sample, ": API rate limit question"); }
        slot.next_sample += 1;
        let tk = with_channel(with_sender(ticket_new(sid, subj, if zh { "批量导入任务触发了 429 限流。" } else { "Bulk import job hit HTTP 429 rate limit." }), "Jordan"), "Slack");
        slot.router.set_ticket(tk, rm);
    }
    if ui.was_clicked(fail_id) { slot.fail_next = !slot.fail_next; }

    // Drive simulated host classification & routing with animation frame scheduling!
    let now = kui_ui::now_secs();
    var ei: i64 = 0;
    while ei < slot.router.entries.len {
        let req = slot.router.entries[ei].request;
        if req != 0 {
            if slot.req_id != req {
                slot.req_id = req;
                slot.req_start = now;
            }
            let st = slot.router.entries[ei].status;
            let wait: f64 = if st == TicketStatus.Classifying { 0.65 } else { 0.45 };
            if now - slot.req_start >= wait {
                if slot.fail_next {
                    slot.fail_next = false;
                    let _ = slot.router.failed(req, if zh { "路由器暂时超时" } else { "Routing service timed out" }, rm);
                } else if st == TicketStatus.Classifying {
                    let lane_id = if ei % 3 == 0 { "support" } else if ei % 3 == 1 { "billing" } else { "sales" };
                    let conf: f32 = if ei % 3 == 2 { 0.68 } else { 0.92 };
                    let dec = with_assignee(
                        with_sentiment(
                            with_intent(decision_new(lane_id, conf), if zh { "自动分类" } else { "Auto triage" }),
                            if zh { "中性" } else { "Neutral" },
                        ),
                        if ei % 3 == 0 { "Priya" } else if ei % 3 == 1 { "Devon" } else { "Elena" },
                    );
                    let _ = slot.router.classified(req, dec, rm);
                } else if st == TicketStatus.Routing {
                    let _ = slot.router.routed(req, true, "", rm);
                }
                slot.req_id = 0;
            } else {
                ui.request_animation_frame();
            }
            break;
        }
        ei += 1;
    }

    let card, _ = slot.router.render(ui);
    let add_lbl = if zh { "添加示例工单" } else { "Add sample ticket" };
    let fail_lbl = if slot.fail_next {
        if zh { "下次请求将失败" } else { "Next request will fail" }
    } else {
        if zh { "模拟一次失败" } else { "Simulate a failure" }
    };

    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .gap(10.0)
        .child(card)
        .child(
            kui_ui::div(ui)
                .flex_row()
                .flex_wrap()
                .gap(8.0)
                .child(
                    kui::face(ui, "", add_lbl, 28.0, rad, kui::Tone.Clear)
                        .id_u64(add_id)
                        .px_pad(10.0)
                        .hover_bg(p.hover)
                        .text_size(12.0)
                        .text(add_lbl),
                )
                .child(
                    kui::face(ui, "", fail_lbl, 28.0, rad, kui::Tone.Clear)
                        .id_u64(fail_id)
                        .px_pad(10.0)
                        .hover_bg(p.hover)
                        .text_size(12.0)
                        .text_color(if slot.fail_next { p.danger } else { p.secondary })
                        .text(fail_lbl),
                ),
        )
}
