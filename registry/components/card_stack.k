// CardStack — Swipeable/clickable decision deck with 80ms flick velocity, snap-back springs,
// undo fly-home, staggered redeal, real back card faces, and native keyboard shortcuts.
// Source-to-source pure-K port of KUI `components/card_stack.rs` and `extra_story/media.rs`.

namespace kui_card_stack;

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

let CARD_HEIGHT: f32 = 304.0;
let STAGE_PEEK: f32 = 24.0;
let VISIBLE: i64 = 4;
let SHRINK: f32 = 0.05;
let PEEK: f32 = 12.0;
let LIFT: f32 = 0.4;
let LIFT_DISTANCE: f32 = 160.0;
let STAMP_DEAD: f32 = 16.0;
let STAMP_FULL: f32 = 96.0;
let FREE_Y: f32 = 48.0;
let STRETCH_Y: f32 = 140.0;
let FLICK: f32 = 500.0;

struct StackFact {
    glyph: kui::Glyph = kui::Glyph.Check,
    text: const u8[:] = "",
}

struct StackCard {
    id: const u8[:] = "",
    title: const u8[:] = "",
    subtitle: const u8[:] = "",
    code: const u8[:] = "",
    date: const u8[:] = "",
    pitch: const u8[:] = "",
    facts: StackFact[..6] = [],
}

fn card_new(id: const u8[:], title: const u8[:], subtitle: const u8[:]) -> StackCard {
    StackCard { id: id, title: title, subtitle: subtitle, .. }
}

fn card_with_meta(c: StackCard, code: const u8[:], date: const u8[:]) -> StackCard {
    StackCard { code: code, date: date, ..c }
}

fn card_with_pitch(c: StackCard, pitch: const u8[:]) -> StackCard {
    StackCard { pitch: pitch, ..c }
}

fn card_with_fact(c: StackCard, glyph: kui::Glyph, text: const u8[:]) -> StackCard {
    var out = c;
    if out.facts.len < 6 {
        out.facts.push(StackFact { glyph: glyph, text: text });
    }
    out
}

enum Decision {
    Skip,
    Choose,
}

struct StackDecision {
    has: bool = false,
    id: const u8[:] = "",
    decision: Decision = Decision.Skip,
}

struct StackUndo {
    has: bool = false,
    id: const u8[:] = "",
}

struct StackReset {
    has: bool = false,
}

struct DragSample {
    t: f64 = 0.0,
    x: f32 = 0.0,
    y: f32 = 0.0,
}

struct CardSlot {
    card: StackCard = StackCard {},
    depth: kui_ui::Slide = kui_ui::Slide {},
    dx: kui_ui::Slide = kui_ui::Slide {},
    dy: kui_ui::Slide = kui_ui::Slide {},
    op: kui_ui::Slide = kui_ui::Slide {},
    exit_x: f32 = 0.0,
    exit_y: f32 = 0.0,
    decided: bool = false,
    decision: Decision = Decision.Skip,
    returning: bool = false,
}

fn resist_y(raw: f32) -> f32 {
    let dist = abs(raw);
    if dist <= FREE_Y { return raw; }
    let sgn: f32 = if raw < 0.0 { -1.0 } else { 1.0 };
    sgn * (FREE_Y + (1.0 - 1.0 / ((dist - FREE_Y) * 0.55 / STRETCH_Y + 1.0)) * STRETCH_Y)
}

fn unresist_y(shown: f32) -> f32 {
    let over = abs(shown) - FREE_Y;
    if over <= 0.0 { return shown; }
    let cl = min(over, STRETCH_Y - 0.5);
    let sgn: f32 = if shown < 0.0 { -1.0 } else { 1.0 };
    sgn * (FREE_Y + cl / (STRETCH_Y - cl) * STRETCH_Y / 0.55)
}

fn ramp(val: f32, dead: f32, full: f32) -> f32 {
    kui_ui::clamp01((val - dead) / (full - dead))
}

fn slot_geometry(depth_in: f32, width: f32) -> f32, f32, f32, f32 {
    let depth = max(0.0, depth_in);
    return 1.0 - SHRINK * depth,
        width * SHRINK * depth * 0.5,
        PEEK * depth + CARD_HEIGHT * SHRINK * depth,
        kui_ui::clamp01(3.0 - depth);
}

fn shade_opacity(depth: f32) -> f32 {
    kui_ui::clamp01(max(0.0, depth) / 2.0)
}

fn velocity_of(samples: const DragSample[:], now: f64) -> f32, f32 {
    var first_i: i64 = -1;
    var last_i: i64 = -1;
    var i: i64 = 0;
    while i < samples.len {
        if (now - samples[i].t) <= 0.08 {
            if first_i < 0 { first_i = i; }
            last_i = i;
        }
        i += 1;
    }
    if first_i >= 0 && last_i > first_i {
        let dt = max(0.001, (samples[last_i].t - samples[first_i].t) as f32);
        return (samples[last_i].x - samples[first_i].x) / dt,
            (samples[last_i].y - samples[first_i].y) / dt;
    }
    return 0.0, 0.0;
}

struct CardStack {
    id_str: const u8[:] = "kui-card-stack",
    label: const u8[:] = "Card stack",
    skip_label: const u8[:] = "Skip",
    choose_label: const u8[:] = "Choose",
    undo_label: const u8[:] = "Undo",
    empty_title: const u8[:] = "All done",
    empty_none: const u8[:] = "Nothing chosen yet",
    empty_action: const u8[:] = "Start over",
    index: i64 = 0,
    flying: i64 = -1,
    fly_until: f64 = -1.0,
    return_until: f64 = -1.0,
    empty_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    dragging: bool = false,
    drag_origin_x: f32 = 0.0,
    drag_origin_y: f32 = 0.0,
    samples: DragSample[..12] = [],
    message: u8[..256] = [],
    last_decision: StackDecision = StackDecision {},
    last_undo: StackUndo = StackUndo {},
    last_reset: StackReset = StackReset {},
    slots: CardSlot[>..] = [],
}

fn new(label: const u8[:] = "Card stack", id: const u8[:] = "kui-card-stack") -> CardStack {
    CardStack {
        id_str: id,
        label: label,
        empty_clock: kui_ui::phase_clock_new(),
        ..
    }
}

fn add_card(st: CardStack&, c: StackCard) {
    let idx = st.slots.len;
    st.slots.push(CardSlot {
        card: c,
        depth: kui_ui::slide_new(idx - st.index),
        dx: kui_ui::slide_new(0.0),
        dy: kui_ui::slide_new(0.0),
        op: kui_ui::slide_new(1.0),
        ..
    });
}

fn with_labels(st: CardStack&, skip_lbl: const u8[:], choose_lbl: const u8[:], undo_lbl: const u8[:]) {
    st.skip_label = skip_lbl;
    st.choose_label = choose_lbl;
    st.undo_label = undo_lbl;
}

fn with_empty(st: CardStack&, title: const u8[:], none_note: const u8[:], action: const u8[:]) {
    st.empty_title = title;
    st.empty_none = none_note;
    st.empty_action = action;
}

fn index(st: const CardStack&) -> i64 { st.index }
fn message(st: const CardStack&) -> const u8[:] { st.message }

fn history_len(st: const CardStack&) -> i64 {
    var cnt: i64 = 0;
    var i: i64 = 0;
    while i < st.slots.len {
        if st.slots[i].decided { cnt += 1; }
        i += 1;
    }
    cnt
}

fn clear_returning(st: CardStack&) {
    var i: i64 = 0;
    while i < st.slots.len {
        st.slots[i].returning = false;
        i += 1;
    }
    st.return_until = -1.0;
}

fn has_returning(st: const CardStack&) -> bool {
    var i: i64 = 0;
    while i < st.slots.len {
        if st.slots[i].returning { return true; }
        i += 1;
    }
    false
}

fn decide_with_velocity(st: CardStack&, dec: Decision, vx: f32, vy: f32, width: f32, reduced: bool) {
    if st.flying >= 0 || st.index >= st.slots.len { return; }
    let card = st.index;
    st.dragging = false;
    st.samples.resize(0);
    st.slots[card].decided = true;
    st.slots[card].decision = dec;
    st.index += 1;
    let left = st.slots.len - st.index;
    let outcome = if dec == Decision.Skip { st.skip_label } else { st.choose_label };
    st.message.resize(0);
    if left > 0 {
        format(st.message, st.slots[card].card.title, ": ", outcome, ". ", left, " left.");
    } else {
        format(st.message, st.slots[card].card.title, ": ", outcome, ". All cards reviewed.");
    }
    if st.index >= st.slots.len {
        st.empty_clock.restart(reduced);
    }
    st.last_decision = StackDecision { has: true, id: st.slots[card].card.id, decision: dec };

    var j: i64 = 0;
    while j < st.slots.len {
        if j != card {
            st.slots[j].depth.duration(j - st.index, 0.35, reduced);
        }
        j += 1;
    }

    if reduced {
        st.slots[card].exit_x = 0.0;
        st.slots[card].exit_y = 0.0;
        st.flying = -1;
        st.fly_until = -1.0;
        st.slots[card].dx.reset(0.0);
        st.slots[card].dy.reset(0.0);
        st.slots[card].op.reset(0.0);
        return;
    }

    var ux = vx;
    var uy = vy;
    let sgn: f32 = if dec == Decision.Skip { -1.0 } else { 1.0 };
    if abs(ux) + abs(uy) < 1.0 {
        ux = 900.0 * sgn;
        uy = -120.0;
    }
    let length = max(1.0, sqrt(ux * ux + uy * uy));
    ux /= length;
    uy /= length;
    if abs(ux) < 0.45 {
        let side: f32 = if uy >= 0.0 { -1.0 } else { 1.0 };
        let min_x: f32 = 0.45;
        ux = min_x * sgn;
        uy = side * sqrt(1.0 - min_x * min_x);
    }
    let reach = max(120.0, width) * 1.6;
    let now_x, _ = st.slots[card].dx.value(false);
    let now_y, _ = st.slots[card].dy.value(false);
    let ex = now_x + ux * reach;
    let ey = now_y + uy * reach;
    st.slots[card].exit_x = ex;
    st.slots[card].exit_y = ey;
    st.flying = card;
    st.fly_until = kui_ui::now_secs() + 0.50;
    st.slots[card].dx.duration(ex, 0.50, false);
    st.slots[card].dy.duration(ey, 0.50, false);
    st.slots[card].op.duration(0.0, 0.22, false);
}

fn decide(st: CardStack&, dec: Decision, width: f32, reduced: bool) {
    let vx: f32 = if dec == Decision.Skip { -900.0 } else { 900.0 };
    decide_with_velocity(st, dec, vx, -120.0, width, reduced);
}

fn undo(st: CardStack&, reduced: bool) {
    if st.flying >= 0 || st.index <= 0 { return; }
    st.index -= 1;
    let card = st.index;
    st.slots[card].decided = false;
    st.message.resize(0);
    format(st.message, st.slots[card].card.title, " restored.");
    st.last_undo = StackUndo { has: true, id: st.slots[card].card.id };

    var j: i64 = 0;
    while j < st.slots.len {
        st.slots[j].depth.duration(j - st.index, 0.35, reduced);
        j += 1;
    }

    clear_returning(st);
    if reduced {
        st.slots[card].dx.reset(0.0);
        st.slots[card].dy.reset(0.0);
        st.slots[card].op.reset(1.0);
    } else {
        st.slots[card].dx.reset(st.slots[card].exit_x);
        st.slots[card].dy.reset(st.slots[card].exit_y);
        st.slots[card].op.reset(0.0);
        st.slots[card].returning = true;
        st.return_until = kui_ui::now_secs() + 0.45;
        st.slots[card].dx.duration(0.0, 0.40, false);
        st.slots[card].dy.duration(0.0, 0.40, false);
        st.slots[card].op.duration(1.0, 0.15, false);
    }
}

fn reset(st: CardStack&, reduced: bool) {
    if st.index == 0 && history_len(st) == 0 { return; }
    st.index = 0;
    st.flying = -1;
    st.fly_until = -1.0;
    st.dragging = false;
    st.message.resize(0);
    st.message.append("All cards are back in the stack.");
    st.last_reset = StackReset { has: true };

    var j: i64 = 0;
    while j < st.slots.len {
        st.slots[j].decided = false;
        st.slots[j].returning = false;
        st.slots[j].depth.reset(j);
        j += 1;
    }

    let count = min(VISIBLE, st.slots.len);
    if reduced {
        j = 0;
        while j < st.slots.len {
            st.slots[j].dx.reset(0.0);
            st.slots[j].dy.reset(0.0);
            st.slots[j].op.reset(1.0);
            j += 1;
        }
        st.return_until = -1.0;
    } else {
        j = 0;
        while j < count {
            st.slots[j].dx.reset(st.slots[j].exit_x);
            st.slots[j].dy.reset(st.slots[j].exit_y);
            st.slots[j].op.reset(0.0);
            let delay = ((count - 1 - j) as f32) * 0.06;
            st.slots[j].dx.delayed(0.0, 0.35, delay, false);
            st.slots[j].dy.delayed(0.0, 0.35, delay, false);
            st.slots[j].op.duration(1.0, 0.20, false);
            st.slots[j].returning = true;
            j += 1;
        }
        j = count;
        while j < st.slots.len {
            st.slots[j].dx.reset(0.0);
            st.slots[j].dy.reset(0.0);
            st.slots[j].op.reset(1.0);
            j += 1;
        }
        st.return_until = kui_ui::now_secs() + 0.75;
    }
}

fn render_card_face(
    ui: kui_ui::Ui&,
    card: const StackCard&,
    s: f32,
    shade: f32,
    keep: f32,
    pass: f32,
    choose_label: const u8[:],
    skip_label: const u8[:],
    p: kui::Paint,
    radius: f32,
) -> kui_ui::El {
    var face = kui_ui::div(ui)
        .w_full()
        .h_full()
        .overflow_hidden()
        .border_1()
        .border_color(p.line)
        .rounded(radius)
        .bg(p.panel)
        .relative()
        .flex_col()
        .px_pad(20.0 * s)
        .py_pad(20.0 * s);

    if card.code.len > 0 || card.date.len > 0 {
        face = face.child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .justify_between()
                .child(kui_ui::text_el(ui, card.code).text_size(12.0 * s).line_height(16.0 * s).text_color(p.faint))
                .child(kui_ui::text_el(ui, card.date).text_size(12.0 * s).line_height(16.0 * s).text_color(p.faint)),
        );
    }

    face = face.child(kui_ui::div(ui).flex_1().min_h(0.0));

    face = face.child(
        kui_ui::div(ui)
            .w_full()
            .flex_col()
            .child(
                kui_ui::text_el(ui, card.title)
                    .text_size(36.0 * s)
                    .line_height(39.6 * s)
                    .font_medium()
                    .text_color(p.ink),
            )
            .child(
                kui_ui::div(ui).mt(2.0 * s).child(
                    kui_ui::text_el(ui, card.subtitle)
                        .text_size(14.0 * s)
                        .line_height(19.6 * s)
                        .text_color(p.secondary),
                ),
            ),
    );

    if card.pitch.len > 0 {
        face = face.child(
            kui_ui::div(ui).mt(12.0 * s).child(
                kui_ui::text_el(ui, card.pitch)
                    .text_size(14.0 * s)
                    .line_height(19.6 * s)
                    .text_color(p.secondary),
            ),
        );
    }

    if card.facts.len > 0 {
        var facts_col = kui_ui::div(ui)
            .w_full()
            .mt(16.0 * s)
            .pt(16.0 * s)
            .border_t_1()
            .border_color(p.line)
            .flex_col()
            .gap(6.0 * s);
        var fi: i64 = 0;
        while fi < card.facts.len {
            let fct = card.facts[fi];
            facts_col = facts_col.child(
                kui_ui::div(ui)
                    .w_full()
                    .flex_row()
                    .items_center()
                    .gap(8.0 * s)
                    .child(kui::glyph_icon(ui, fct.glyph, 16.0 * s, p.faint))
                    .child(
                        kui_ui::text_el(ui, fct.text)
                            .text_size(14.0 * s)
                            .line_height(19.6 * s)
                            .text_color(p.ink),
                    ),
            );
            fi += 1;
        }
        face = face.child(facts_col);
    }

    if shade > 0.001 {
        face = face.child(
            kui_ui::div(ui)
                .absolute()
                .inset_0()
                .bg(kgpui::black().opacity(0.22 * shade)),
        );
    }

    var wrap = kui_ui::div(ui).relative().w_full().h_full().child(face);

    if keep > 0.01 {
        let keep_bdr = kui_ui::mix_color(p.line, p.success, 0.45);
        let keep_bg = p.panel.blend(p.success.opacity(0.10));
        wrap = wrap.child(
            kui_ui::div(ui)
                .absolute().top(16.0).left(16.0)
                .h(32.0).pl(10.0).pr(12.0).rounded(radius)
                .border_1().border_color(keep_bdr).bg(keep_bg)
                .opacity(keep)
                .flex_row().items_center().gap(6.0)
                .child(kui::glyph_icon(ui, kui::Glyph.Check, 16.0, p.success))
                .child(kui_ui::text_el(ui, choose_label).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap()),
        );
    }

    if pass > 0.01 {
        wrap = wrap.child(
            kui_ui::div(ui)
                .absolute().top(16.0).right(16.0)
                .h(32.0).pl(10.0).pr(12.0).rounded(radius)
                .border_1().border_color(p.line).bg(p.panel)
                .opacity(pass)
                .flex_row().items_center().gap(6.0)
                .child(kui::glyph_icon(ui, kui::Glyph.Close, 16.0, p.secondary))
                .child(kui_ui::text_el(ui, skip_label).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap()),
        );
    }

    wrap
}

fn render(st: CardStack&, ui: kui_ui::Ui&, container_w: f32 = 320.0) -> kui_ui::El {
    let p = kui::paint_get();
    let radius = kui::surface_radius();
    let reduced = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();
    let sid = kui_ui::eid_hash(st.id_str);
    let stage_eid = kui_ui::eid_child(sid, "stage");
    let skip_eid = kui_ui::eid_child(sid, "skip");
    let undo_eid = kui_ui::eid_child(sid, "undo");
    let choose_eid = kui_ui::eid_child(sid, "choose");
    let reset_eid = kui_ui::eid_child(sid, "reset");
    let slot_base = kui_ui::eid_child(sid, "slot");

    st.last_decision = StackDecision {};
    st.last_undo = StackUndo {};
    st.last_reset = StackReset {};

    let width = kui_ui::clampf(container_w, 240.0, 320.0);

    if st.flying >= 0 && (reduced || now >= st.fly_until) {
        st.flying = -1;
        st.fly_until = -1.0;
    }
    if has_returning(st) && (reduced || now >= st.return_until) {
        clear_returning(st);
    }

    let sb = ui.bounds_of(stage_eid);

    var ei: i64 = 0;
    while ei < ui.events.len {
        let uev = ui.events[ei];
        if uev.kind == kui_ui::UiEventKind.MouseDown && uev.button == 1 && sb.size.width > 1.0 {
            if sb.contains(kui_ui::point(uev.x, uev.y)) && st.flying < 0 && st.index < st.slots.len {
                ui.set_focus(stage_eid, false);
                let card = st.index;
                clear_returning(st);
                let now_x, _ = st.slots[card].dx.value(reduced);
                let now_y, _ = st.slots[card].dy.value(reduced);
                st.slots[card].dx.reset(now_x);
                st.slots[card].dy.reset(now_y);
                st.dragging = true;
                st.drag_origin_x = now_x - uev.x;
                st.drag_origin_y = unresist_y(now_y) - uev.y;
                st.samples.resize(0);
                st.samples.push(DragSample { t: now, x: uev.x, y: uev.y });
            }
        } else if uev.kind == kui_ui::UiEventKind.MouseMove && st.dragging && st.index < st.slots.len {
            let card = st.index;
            let x = st.drag_origin_x + uev.x;
            let y = resist_y(st.drag_origin_y + uev.y);
            st.slots[card].dx.reset(x);
            st.slots[card].dy.reset(y);
            if st.samples.len >= 12 {
                var si: i64 = 0;
                while si + 1 < st.samples.len {
                    st.samples[si] = st.samples[si + 1];
                    si += 1;
                }
                st.samples[st.samples.len - 1] = DragSample { t: now, x: uev.x, y: uev.y };
            } else {
                st.samples.push(DragSample { t: now, x: uev.x, y: uev.y });
            }
            let lift = kui_ui::clamp01(sqrt(x * x + y * y * 0.25) / LIFT_DISTANCE);
            var j = st.index + 1;
            let lim = min(st.index + VISIBLE, st.slots.len);
            while j < lim {
                st.slots[j].depth.set((j - st.index) - lift * LIFT, reduced);
                j += 1;
            }
        } else if (uev.kind == kui_ui::UiEventKind.MouseUp && uev.button == 1) || uev.cancelled {
            if st.dragging && st.index < st.slots.len {
                st.dragging = false;
                let card = st.index;
                let off_x, _ = st.slots[card].dx.value(reduced);
                var vx: f32 = 0.0;
                var vy: f32 = 0.0;
                if !uev.cancelled {
                    let v0, v1 = velocity_of(st.samples, now);
                    vx = v0;
                    vy = v1;
                }
                st.samples.resize(0);
                let dir: f32 = if off_x > 0.0 { 1.0 } else if off_x < 0.0 { -1.0 } else { 0.0 };
                let vx_sgn: f32 = if vx > 0.0 { 1.0 } else if vx < 0.0 { -1.0 } else { 0.0 };
                var decided = false;
                if !uev.cancelled && dir != 0.0 {
                    let flick = abs(vx) > FLICK && vx_sgn == dir && abs(off_x) > 12.0;
                    let far = abs(off_x) > min(width * 0.35, 140.0) && !(vx_sgn == -dir && abs(vx) > 300.0);
                    decided = flick || far;
                }
                if decided {
                    let dec = if off_x < 0.0 { Decision.Skip } else { Decision.Choose };
                    decide_with_velocity(st, dec, vx, vy, width, reduced);
                } else {
                    var j = st.index + 1;
                    let lim = min(st.index + VISIBLE, st.slots.len);
                    while j < lim {
                        st.slots[j].depth.set(j - st.index, reduced);
                        j += 1;
                    }
                    if reduced {
                        st.slots[card].dx.reset(0.0);
                        st.slots[card].dy.reset(0.0);
                    } else {
                        st.slots[card].dx.release(0.0, vx, 0.40, false);
                        st.slots[card].dy.release(0.0, vy, 0.40, false);
                    }
                }
            }
        }
        ei += 1;
    }
    if !ui.mouse_down_left && st.dragging && st.index < st.slots.len {
        st.dragging = false;
        let card = st.index;
        st.slots[card].dx.duration(0.0, 0.40, reduced);
        st.slots[card].dy.duration(0.0, 0.40, reduced);
    }

    let focused_in = ui.is_focused(stage_eid) || ui.is_focused(skip_eid) || ui.is_focused(undo_eid) || ui.is_focused(choose_eid) || ui.is_focused(reset_eid);
    if ui.was_clicked(reset_eid) {
        st.reset(reduced);
    } else if ui.was_clicked(undo_eid) {
        st.undo(reduced);
    } else if ui.was_clicked(skip_eid) {
        st.decide(Decision.Skip, width, reduced);
    } else if ui.was_clicked(choose_eid) {
        st.decide(Decision.Choose, width, reduced);
    } else if focused_in {
        var kei: i64 = 0;
        while kei < ui.events.len {
            let uev = ui.events[kei];
            if uev.kind == kui_ui::UiEventKind.KeyDown {
                let kname = ui.event_key_name(uev);
                if (uev.meta || uev.ctrl) && (kname == "z" || kname == "Z") {
                    st.undo(reduced);
                } else if !uev.meta && !uev.ctrl && !uev.alt {
                    if kname == "Left" { st.decide(Decision.Skip, width, reduced); }
                    else if kname == "Right" { st.decide(Decision.Choose, width, reduced); }
                    else if kname == "Backspace" { st.undo(reduced); }
                }
            }
            kei += 1;
        }
    }

    var needs_raf = st.flying >= 0 || has_returning(st);
    let stack_done = st.index >= st.slots.len;
    let can_undo = st.index > 0 && st.flying < 0;

    var stage = kui_ui::div(ui)
        .id_u64(stage_eid)
        .role(kgpui::Role.Group)
        .aria_label(st.label)
        .tab_index(0)
        .relative()
        .w(width)
        .h(CARD_HEIGHT + STAGE_PEEK)
        .cursor(if st.dragging { kgpui::CursorStyle.ClosedHand } else { kgpui::CursorStyle.OpenHand })
        .focus_ring(p.focus);

    if stack_done && st.flying < 0 {
        let e_age, e_act = st.empty_clock.time(0.20, reduced);
        if e_act { needs_raf = true; }
        let et = if reduced { 1.0 } else { kui_ui::ease(kui_ui::clamp01(e_age / 0.20)) };

        var kept_buf: u8[>..] = [];
        var ki: i64 = 0;
        while ki < st.slots.len {
            if st.slots[ki].decided && st.slots[ki].decision == Decision.Choose {
                if kept_buf.len > 0 { kept_buf.append(", "); }
                kept_buf.append(st.slots[ki].card.title);
            }
            ki += 1;
        }

        let again_btn = kui_ui::div(ui)
            .id_u64(reset_eid)
            .role(kgpui::Role.Button)
            .aria_label(st.empty_action)
            .tab_index(0)
            .h(36.0).px_pad(16.0).rounded(radius)
            .border_1().border_color(p.line)
            .bg(if ui.is_hovered(reset_eid) { p.tray } else { p.panel })
            .flex_row().items_center().gap(8.0)
            .cursor_pointer().focus_ring(p.focus)
            .child(kui::glyph_icon(ui, kui::Glyph.Undo, 16.0, p.ink))
            .child(kui_ui::text_el(ui, st.empty_action).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap());

        let note_el = if kept_buf.len == 0 {
            kui_ui::text_el(ui, st.empty_none).text_size(14.0).text_color(p.secondary).text_center()
        } else {
            kui_ui::text_el(ui, kept_buf).text_size(14.0).text_color(p.secondary).text_center()
        };

        stage = stage.child(
            kui_ui::div(ui)
                .absolute().top(8.0 * (1.0 - et)).left(0.0)
                .w(width).h(CARD_HEIGHT)
                .opacity(et)
                .rounded(radius).border_1().border_color(p.line).bg(p.panel)
                .px_pad(24.0)
                .flex_col().items_center().justify_center().gap(12.0)
                .child(kui_ui::text_el(ui, st.empty_title).text_size(16.0).font_medium().text_color(p.ink))
                .child(kui_ui::div(ui).max_w(240.0).child(note_el))
                .child(again_btn),
        );
    } else {
        let end_i = min(st.index + VISIBLE, st.slots.len);
        var j = end_i - 1;
        while j >= st.index {
            let active = st.slots[j].returning;
            let is_top = j == st.index && !active;
            let raw_depth, da = st.slots[j].depth.value(reduced);
            if da { needs_raf = true; }
            let sc, inset, drop, presence = slot_geometry(raw_depth, width);
            var ox: f32 = 0.0;
            var oy: f32 = 0.0;
            if is_top || active {
                let x_v, xa = st.slots[j].dx.value(reduced);
                let y_v, ya = st.slots[j].dy.value(reduced);
                ox = x_v;
                oy = y_v;
                if xa || ya { needs_raf = true; }
            }
            var card_op = presence;
            if active {
                let o_v, oa = st.slots[j].op.value(reduced);
                card_op = kui_ui::clamp01(o_v);
                if oa { needs_raf = true; }
            }
            let shade: f32 = if is_top || active { 0.0 } else { shade_opacity(raw_depth) };
            let keep = ramp(ox, STAMP_DEAD, STAMP_FULL);
            let pass = ramp(-ox, STAMP_DEAD, STAMP_FULL);

            var card_box = kui_ui::div(ui)
                .id_u64(kui_ui::eid_index(slot_base, j))
                .absolute()
                .top(drop + oy)
                .left(inset + ox)
                .w(max(1.0, width * sc))
                .h(max(1.0, CARD_HEIGHT * sc))
                .opacity(card_op)
                .child(render_card_face(ui, st.slots[j].card, sc, shade, keep, pass, st.choose_label, st.skip_label, p, radius));
            if is_top {
                var top_aria: u8[>..] = [];
                format(top_aria, st.slots[j].card.title, ", ", j + 1, " of ", st.slots.len);
                card_box = card_box.role(kgpui::Role.Group).aria_label(top_aria);
            }
            stage = stage.child(card_box);
            j -= 1;
        }

        if st.flying >= 0 && st.flying < st.slots.len {
            let fj = st.flying;
            let fx, fa = st.slots[fj].dx.value(reduced);
            let fy, fb = st.slots[fj].dy.value(reduced);
            let fo, fc = st.slots[fj].op.value(reduced);
            if fa || fb || fc { needs_raf = true; }
            let fop = kui_ui::clamp01(fo);
            if fop > 0.005 {
                let keep_f = ramp(fx, STAMP_DEAD, STAMP_FULL);
                let pass_f = ramp(-fx, STAMP_DEAD, STAMP_FULL);
                stage = stage.child(
                    kui_ui::div(ui)
                        .id_u64(kui_ui::eid_child(sid, "flying"))
                        .absolute().top(fy).left(fx)
                        .w(width).h(CARD_HEIGHT).opacity(fop)
                        .child(render_card_face(ui, st.slots[fj].card, 1.0, 0.0, keep_f, pass_f, st.choose_label, st.skip_label, p, radius)),
                );
            }
        }
    }

    if needs_raf { ui.request_animation_frame(); }

    let undo_hov = ui.is_hovered(undo_eid) && can_undo;
    let skip_btn = kui_ui::div(ui)
        .id_u64(skip_eid)
        .role(kgpui::Role.Button)
        .aria_label(st.skip_label)
        .tab_index(0)
        .h(44.0).px_pad(16.0).rounded(radius)
        .border_1().border_color(p.line)
        .bg(if ui.is_hovered(skip_eid) && !stack_done { p.tray } else { p.panel })
        .opacity(if stack_done { 0.42 } else { 1.0 })
        .flex_row().items_center().gap(8.0)
        .cursor_pointer().focus_ring(p.focus)
        .child(kui::glyph_icon(ui, kui::Glyph.Close, 16.0, p.ink))
        .child(kui_ui::text_el(ui, st.skip_label).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap());

    let undo_btn = kui_ui::div(ui)
        .id_u64(undo_eid)
        .role(kgpui::Role.Button)
        .aria_label(st.undo_label)
        .tab_index(0)
        .h(44.0).px_pad(16.0).rounded(radius)
        .bg(if undo_hov { p.hover } else { kgpui::transparent_black() })
        .opacity(if can_undo { 1.0 } else { 0.42 })
        .flex_row().items_center().gap(8.0)
        .cursor_pointer().focus_ring(p.focus)
        .child(kui::glyph_icon(ui, kui::Glyph.Undo, 16.0, if undo_hov { p.ink } else { p.secondary }))
        .child(kui_ui::text_el(ui, st.undo_label).text_size(14.0).font_medium().text_color(if undo_hov { p.ink } else { p.secondary }).whitespace_nowrap());

    let choose_btn = kui_ui::div(ui)
        .id_u64(choose_eid)
        .role(kgpui::Role.Button)
        .aria_label(st.choose_label)
        .tab_index(0)
        .h(44.0).px_pad(16.0).rounded(radius)
        .border_1().border_color(p.bright)
        .bg(if ui.is_hovered(choose_eid) && !stack_done { kui::primary_hover(p, 0.12) } else { p.bright })
        .opacity(if stack_done { 0.42 } else { 1.0 })
        .flex_row().items_center().gap(8.0)
        .cursor_pointer().focus_ring(p.focus)
        .child(kui::glyph_icon(ui, kui::Glyph.Check, 16.0, p.inverse))
        .child(kui_ui::text_el(ui, st.choose_label).text_size(14.0).font_medium().text_color(p.inverse).whitespace_nowrap());

    var out = kui_ui::div(ui)
        .w(width)
        .flex_col()
        .gap(20.0)
        .child(stage)
        .child(
            kui_ui::div(ui)
                .w(width).flex_row().flex_wrap().gap(8.0).justify_center()
                .child(skip_btn)
                .child(undo_btn)
                .child(choose_btn),
        );

    if st.message.len > 0 {
        out = out.child(
            kui_ui::div(ui)
                .id_u64(kui_ui::eid_child(sid, "status"))
                .role(kgpui::Role.Status)
                .aria_label(st.message)
                .w(0.0).h(0.0)
        );
    }
    out
}

fn populate_demo_cards(st: CardStack&, ui: const kui_ui::Ui&) {
    let cards: StackCard[6] = [
        card_new("lisbon", kui::tr(ui, "Lisbon", "里斯本"), kui::tr(ui, "Portugal", "葡萄牙"))
            .card_with_meta("LIS", kui::tr(ui, "14–17 Oct", "10 月 14–17 日"))
            .card_with_pitch(kui::tr(ui, "Tiled hills, long lunches, and a riverside workshop space for 18.", "山丘绵延、午宴悠长，还有一间可容 18 人的河畔工坊。"))
            .card_with_fact(kui::Glyph.Plane, kui::tr(ui, "3h 35m direct from Berlin", "3 小时 35 分柏林直达"))
            .card_with_fact(kui::Glyph.Sun, kui::tr(ui, "22° and mostly sunny", "22°，晴间多云"))
            .card_with_fact(kui::Glyph.Wallet, kui::tr(ui, "From €780 per person", "每人 €780 起")),
        card_new("copenhagen", kui::tr(ui, "Copenhagen", "哥本哈根"), kui::tr(ui, "Denmark", "丹麦"))
            .card_with_meta("CPH", kui::tr(ui, "21–24 Oct", "10 月 21–24 日"))
            .card_with_pitch(kui::tr(ui, "Harbour saunas, bikes for everyone, and a studio loft in Nørrebro.", "港口桑拿、人手一辆单车，还有诺雷布罗的阁楼工作室。"))
            .card_with_fact(kui::Glyph.Plane, kui::tr(ui, "1h 10m direct from Berlin", "1 小时 10 分柏林直达"))
            .card_with_fact(kui::Glyph.Sun, kui::tr(ui, "11° with light rain", "11°，小雨"))
            .card_with_fact(kui::Glyph.Wallet, kui::tr(ui, "From €1,140 per person", "每人 €1,140 起")),
        card_new("porto", kui::tr(ui, "Porto", "波尔图"), kui::tr(ui, "Portugal", "葡萄牙"))
            .card_with_meta("OPO", kui::tr(ui, "14–17 Oct", "10 月 14–17 日"))
            .card_with_pitch(kui::tr(ui, "A river-view warehouse by day and dinners in Ribeira by night.", "白天是河景仓库，夜晚在里贝拉区晚餐。"))
            .card_with_fact(kui::Glyph.Plane, kui::tr(ui, "3h 20m direct from Berlin", "3 小时 20 分柏林直达"))
            .card_with_fact(kui::Glyph.Sun, kui::tr(ui, "19° and clear", "19°，晴"))
            .card_with_fact(kui::Glyph.Wallet, kui::tr(ui, "From €690 per person", "每人 €690 起")),
        card_new("kyoto", kui::tr(ui, "Kyoto", "京都"), kui::tr(ui, "Japan", "日本"))
            .card_with_meta("KIX", kui::tr(ui, "3–9 Nov", "11 月 3–9 日"))
            .card_with_pitch(kui::tr(ui, "Temple mornings, ryokan evenings, and a long flight to earn them.", "寺院的清晨、旅店的夜晚，还有一段配得上它们的长途飞行。"))
            .card_with_fact(kui::Glyph.Plane, kui::tr(ui, "15h 40m with one stop", "15 小时 40 分，中转一次"))
            .card_with_fact(kui::Glyph.Sun, kui::tr(ui, "17° and dry", "17°，干燥"))
            .card_with_fact(kui::Glyph.Wallet, kui::tr(ui, "From €2,380 per person", "每人 €2,380 起")),
        card_new("edinburgh", kui::tr(ui, "Edinburgh", "爱丁堡"), kui::tr(ui, "Scotland", "苏格兰"))
            .card_with_meta("EDI", kui::tr(ui, "18–21 Nov", "11 月 18–21 日"))
            .card_with_pitch(kui::tr(ui, "Museum afternoons, a rehearsal room with a view of the castle.", "博物馆的午后，还有一间望得见城堡的排练室。"))
            .card_with_fact(kui::Glyph.Plane, kui::tr(ui, "2h 25m direct from Berlin", "2 小时 25 分柏林直达"))
            .card_with_fact(kui::Glyph.Sun, kui::tr(ui, "8° and windy", "8°，有风"))
            .card_with_fact(kui::Glyph.Wallet, kui::tr(ui, "From €520 per person", "每人 €520 起")),
        card_new("seville", kui::tr(ui, "Seville", "塞维利亚"), kui::tr(ui, "Spain", "西班牙"))
            .card_with_meta("SVQ", kui::tr(ui, "25–28 Nov", "11 月 25–28 日"))
            .card_with_pitch(kui::tr(ui, "Courtyard tapas and a rooftop session under the lights.", "庭院里的塔帕斯，还有华灯之下的天台会议。"))
            .card_with_fact(kui::Glyph.Plane, kui::tr(ui, "3h 55m with one stop", "3 小时 55 分，中转一次"))
            .card_with_fact(kui::Glyph.Sun, kui::tr(ui, "18° and sunny", "18°，晴"))
            .card_with_fact(kui::Glyph.Wallet, kui::tr(ui, "From €460 per person", "每人 €460 起")),
    ];

    if st.slots.len == 6 {
        var i: i64 = 0;
        while i < 6 {
            st.slots[i].card = cards[i];
            i += 1;
        }
    } else {
        st.slots.resize(0, CardSlot {});
        var i: i64 = 0;
        while i < 6 {
            st.add_card(cards[i]);
            i += 1;
        }
    }
}

var g_stack: CardStack = CardStack {};
var g_stack_session: i64 = -1;

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let fresh = ui.begin_demo("demo:card-stack:session", false) || g_stack_session != ui.kg_session_id;
    if fresh {
        g_stack = new(kui::tr(ui, "Offsite destinations", "团建目的地"), "kui-card-stack-demo");
        g_stack_session = ui.kg_session_id;
    }
    populate_demo_cards(g_stack, ui);
    g_stack.label = kui::tr(ui, "Offsite destinations", "团建目的地");
    g_stack.with_labels(
        kui::tr(ui, "Skip", "跳过"),
        kui::tr(ui, "Shortlist", "收藏"),
        kui::tr(ui, "Undo", "撤销"),
    );
    g_stack.with_empty(
        kui::tr(ui, "Shortlist ready", "收藏清单已就绪"),
        kui::tr(ui, "Nothing shortlisted yet", "还没有收藏"),
        kui::tr(ui, "Start over", "重新开始"),
    );

    let width = kui_ui::clampf(ui.viewport_w - 40.0, 240.0, 320.0);
    let body = g_stack.render(ui, width);

    kui_ui::div(ui)
        .w_full()
        .min_h(520.0)
        .p(20.0)
        .bg(p.stage)
        .text_color(p.ink)
        .flex_col()
        .items_center()
        .justify_center()
        .child(body)
}
