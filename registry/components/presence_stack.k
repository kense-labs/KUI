// PresenceStack — Live, keyed overlapping avatar stack with floating name pill, typing indicators, and keyboard-accessible roster menu.
// Source-to-source pure-K port of KUI `registry/src/components/presence_stack.rs` & `extra_story/inputs.rs`.

namespace kui_presence_stack;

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
import primitives.menu;
import components.avatar;

enum PresenceStatus {
    Active,
    Idle,
    Typing,
}

enum PresenceSize {
    Small,
    Medium,
    Large,
}

enum PresenceAlign {
    Start,
    End,
}

fn size_pixels(sz: PresenceSize) -> f32 {
    match sz {
        Small => 28.0,
        Medium => 36.0,
        Large => 44.0,
    }
}

struct PresencePerson {
    id: u8[..48] = [],
    name: u8[..64] = [],
    status: PresenceStatus = PresenceStatus.Active,
    detail: u8[..64] = [],
    has_detail: bool = false,
    has_art: bool = false,
    grad_a: u32 = 0x7c53b1,
    grad_b: u32 = 0xe26094,
    grad_c: u32 = 0xffc46a,
}

fn copy48(dst: u8[..48]&, src: const u8[:]) {
    dst.resize(0);
    let n = min(src.len, 48);
    if n > 0 { dst.append(src[0..n]); }
}

fn copy64(dst: u8[..64]&, src: const u8[:]) {
    dst.resize(0);
    let n = min(src.len, 64);
    if n > 0 { dst.append(src[0..n]); }
}

fn person_new(id: const u8[:], name: const u8[:]) -> PresencePerson {
    var p = PresencePerson {};
    copy48(p.id, id);
    copy64(p.name, name);
    p
}

fn with_status(p: PresencePerson, status: PresenceStatus) -> PresencePerson {
    PresencePerson { status: status, ..p }
}

fn with_detail(p: PresencePerson, detail: const u8[:]) -> PresencePerson {
    var out = p;
    copy64(out.detail, detail);
    out.has_detail = out.detail.len > 0;
    out
}

fn with_art(p: PresencePerson, a: u32, b: u32, c: u32) -> PresencePerson {
    PresencePerson { has_art: true, grad_a: a, grad_b: b, grad_c: c, ..p }
}

// Local ChangingText for overflow counter ("+2" -> "+3")
struct OverflowRoll {
    shown: u8[..16] = [],
    previous: u8[..16] = [],
    has_shown: bool = false,
    direction: f32 = 1.0,
    clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
}

fn ov_copy(dst: u8[..16]&, src: const u8[:]) {
    dst.resize(0);
    let n = min(src.len, 16);
    if n > 0 { dst.append(src[0..n]); }
}

fn ov_set(o: OverflowRoll&, txt: const u8[:], dir: f32, rm: bool) {
    if !o.has_shown {
        ov_copy(o.shown, txt);
        o.has_shown = true;
        return;
    }
    if o.shown[0..o.shown.len] == txt { return; }
    ov_copy(o.previous, o.shown);
    ov_copy(o.shown, txt);
    o.direction = if dir < 0.0 { -1.0 } else { 1.0 };
    o.clock.restart(rm);
}

fn ov_render(o: OverflowRoll&, ui: kui_ui::Ui&, em: f32, col: kgpui::Hsla, rm: bool) -> kui_ui::El {
    let elapsed, active = o.clock.time(0.24, rm);
    if active { ui.request_animation_frame(); }
    let lh = em * 1.25;
    if elapsed >= 0.24 || rm {
        return kui_ui::text_el(ui, o.shown).text_size(em).line_height(lh).font_medium().text_color(col).whitespace_nowrap();
    }
    let in_t = kui_ui::ease(elapsed / 0.24);
    let out_t = kui_ui::standard_ease(elapsed / 0.14);
    let shift = em * 0.45;
    let w_cur = max(kui_ui::measure_text_width(o.shown, em, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Medium), kui_ui::measure_text_width(o.previous, em, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Medium));
    var box = kui_ui::div(ui).relative().w(w_cur).h(lh).overflow_hidden();
    if o.previous.len > 0 && elapsed < 0.14 {
        box = box.child(
            kui_ui::text_el(ui, o.previous)
                .absolute()
                .left(0.0)
                .top(-shift * o.direction * out_t)
                .text_size(em)
                .line_height(lh)
                .font_medium()
                .text_color(col.opacity(1.0 - out_t))
                .whitespace_nowrap(),
        );
    }
    box.child(
        kui_ui::text_el(ui, o.shown)
            .absolute()
            .left(0.0)
            .top(shift * o.direction * (1.0 - in_t))
            .text_size(em)
            .line_height(lh)
            .font_medium()
            .text_color(col.opacity(in_t))
            .whitespace_nowrap(),
    )
}

struct Slot {
    person: PresencePerson = PresencePerson {},
    position: kui_ui::Slide = kui_ui::Slide {},
    visible: kui_ui::Slide = kui_ui::Slide {},
    leaving: bool = false,
}

fn slot_new(person: PresencePerson, idx: i64, arriving: bool) -> Slot {
    Slot {
        person: person,
        position: kui_ui::slide_new(idx),
        visible: kui_ui::slide_new(if arriving { 0.0 } else { 1.0 }),
        leaving: false,
    }
}

struct PresenceStack {
    id_str: const u8[:] = "presence-stack",
    people: PresencePerson[..32] = [],
    slots: Slot[..32] = [],
    max_visible: i64 = 4,
    size: PresenceSize = PresenceSize.Medium,
    align: PresenceAlign = PresenceAlign.Start,
    self_id: u8[..48] = [],
    has_self: bool = false,
    over: bool = false,
    active_id: u8[..48] = [],
    has_active: bool = false,
    label_text: u8[..64] = [],
    fan: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    label_x: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    label_width: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    label_positioned: bool = false,
    overflow: OverflowRoll = OverflowRoll {},
    clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    // Roster menu state
    open: bool = false,
    menu_active: i64 = -1,
    menu_appear: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    menu_highlight: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    menu_rows: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    menu_reveal: bool = false,
    // Last selected event
    selected_id: u8[..48] = [],
    has_selected: bool = false,
}

fn dedup_people(src: const PresencePerson[:]) -> PresencePerson[..32] {
    var out: PresencePerson[..32] = [];
    var i: i64 = 0;
    while i < src.len && out.len < 32 {
        let cand = src[i];
        var dup = false;
        var j: i64 = 0;
        while j < out.len {
            if out[j].id == cand.id { dup = true; break; }
            j += 1;
        }
        if !dup { out.push(cand); }
        i += 1;
    }
    out
}

fn rebuild_initial_slots(s: PresenceStack&) {
    s.slots.resize(0);
    let n = min(s.people.len, s.max_visible);
    var i: i64 = 0;
    while i < n {
        s.slots.push(slot_new(s.people[i], i, false));
        i += 1;
    }
    let extra = max(0, s.people.len - s.max_visible);
    var ov_txt: u8[..16] = [];
    format(ov_txt, "+", extra);
    s.overflow = OverflowRoll {};
    ov_set(s.overflow, ov_txt, 0.0, true);
}

fn new(id: const u8[:], people_in: const PresencePerson[:] = []) -> PresenceStack {
    var s = PresenceStack {
        id_str: id,
        people: dedup_people(people_in),
        slots: [],
        max_visible: 4,
        size: PresenceSize.Medium,
        align: PresenceAlign.Start,
        self_id: [],
        has_self: false,
        over: false,
        active_id: [],
        has_active: false,
        label_text: [],
        fan: kui_ui::slide_snappy(0.0),
        label_x: kui_ui::slide_snappy(0.0),
        label_width: kui_ui::slide_snappy(0.0),
        label_positioned: false,
        overflow: OverflowRoll {},
        clock: kui_ui::phase_clock_new(),
        open: false,
        menu_active: -1,
        menu_appear: kui_ui::slide_snappy(0.0),
        menu_highlight: kui_ui::slide_snappy(0.0),
        menu_rows: kui_ui::phase_clock_new(),
        menu_reveal: false,
        selected_id: [],
        has_selected: false,
    };
    s.clock.restart(false);
    rebuild_initial_slots(s);
    s
}

fn with_limit(s: PresenceStack, max_n: i64) -> PresenceStack {
    var out = s;
    out.max_visible = max(1, min(20, max_n));
    rebuild_initial_slots(out);
    out
}

fn with_size(s: PresenceStack, sz: PresenceSize) -> PresenceStack {
    PresenceStack { size: sz, ..s }
}

fn with_align(s: PresenceStack, align: PresenceAlign) -> PresenceStack {
    PresenceStack { align: align, ..s }
}

fn with_self_id(s: PresenceStack, id: const u8[:]) -> PresenceStack {
    var out = s;
    copy48(out.self_id, id);
    out.has_self = out.self_id.len > 0;
    out
}

fn is_open(s: const PresenceStack&) -> bool { s.open }
fn people_count(s: const PresenceStack&) -> i64 { s.people.len }
fn last_selected_id(s: const PresenceStack&) -> const u8[:] {
    if s.has_selected { s.selected_id } else { "" }
}

fn set_people(s: PresenceStack&, people_in: const PresencePerson[:], rm: bool = false) {
    let unique = dedup_people(people_in);
    let eff_rm = rm || kui::disabled_motion();
    let before = max(0, s.people.len - s.max_visible);
    let vis_n = min(unique.len, s.max_visible);

    // Mark slots leaving if no longer in first max_visible
    var si: i64 = 0;
    while si < s.slots.len {
        var found = false;
        var vi: i64 = 0;
        while vi < vis_n {
            if unique[vi].id == s.slots[si].person.id { found = true; break; }
            vi += 1;
        }
        s.slots[si].leaving = !found;
        if s.slots[si].leaving {
            s.slots[si].visible.duration(0.0, 0.16, eff_rm);
        }
        si += 1;
    }

    // Reconcile arriving & returning slots
    var i: i64 = 0;
    while i < vis_n {
        let p = unique[i];
        var existing: i64 = -1;
        var k: i64 = 0;
        while k < s.slots.len {
            if s.slots[k].person.id == p.id { existing = k; break; }
            k += 1;
        }
        if existing >= 0 {
            s.slots[existing].person = p;
            s.slots[existing].leaving = false;
            s.slots[existing].position.duration(i, 0.40, eff_rm);
            s.slots[existing].visible.duration(1.0, 0.42, eff_rm);
        } else if s.slots.len < 32 {
            var sl = slot_new(p, i, true);
            sl.visible.duration(1.0, 0.42, eff_rm);
            s.slots.push(sl);
        }
        i += 1;
    }

    let after = max(0, unique.len - s.max_visible);
    var ov_txt: u8[..16] = [];
    format(ov_txt, "+", after);
    let dir: f32 = if after > before { 1.0 } else if after < before { -1.0 } else { 0.0 };
    ov_set(s.overflow, ov_txt, dir, eff_rm);

    // Clear active if no longer visible
    if s.has_active {
        var still = false;
        var vi: i64 = 0;
        while vi < vis_n {
            if unique[vi].id == s.active_id { still = true; break; }
            vi += 1;
        }
        if !still { s.has_active = false; }
    }

    s.people.resize(unique.len, PresencePerson {});
    var pi: i64 = 0;
    while pi < unique.len {
        s.people[pi] = unique[pi];
        pi += 1;
    }
    if s.menu_active >= s.people.len {
        s.menu_active = if s.people.len > 0 { 0 } else { -1 };
    }
}

fn choose_active(s: PresenceStack&, idx: i64) {
    if idx >= 0 && idx < min(s.people.len, s.max_visible) {
        copy48(s.active_id, s.people[idx].id);
        copy64(s.label_text, s.people[idx].name);
        s.has_active = true;
    }
}

fn status_text(zh: bool, st: PresenceStatus) -> const u8[:] {
    match st {
        Active => if zh { "在线" } else { "Active now" },
        Idle => if zh { "暂离" } else { "Idle" },
        Typing => if zh { "正在输入" } else { "Typing" },
    }
}

fn rem_euclid_f32(a: f32, m: f32) -> f32 {
    let r = a - floor(a / m) * m;
    if r < 0.0 { r + m } else if r >= m { r - m } else { r }
}

fn close_roster(s: PresenceStack&, ui: kui_ui::Ui&, trig_id: u64, rm: bool, keyboard: bool, restore: bool) {
    if !s.open { return; }
    s.open = false;
    s.menu_appear.duration(0.0, 0.13, rm);
    if restore { ui.set_focus(trig_id, keyboard); }
}

fn move_menu(s: PresenceStack&, idx: i64, keyboard: bool, rm: bool) {
    if idx < 0 || idx >= s.people.len { return; }
    let y = (idx as f32) * 48.0;
    if keyboard || s.menu_active < 0 { s.menu_highlight.reset(y); }
    else { s.menu_highlight.set(y, rm); }
    s.menu_active = idx;
    s.menu_reveal = keyboard;
}

fn render(s: PresenceStack&, ui: kui_ui::Ui&) -> kui_ui::El, i64 {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let d = size_pixels(s.size);

    s.has_selected = false;
    var picked_idx: i64 = -1;

    // Prune fully faded leaving slots
    var kept: Slot[..32] = [];
    var ki: i64 = 0;
    while ki < s.slots.len {
        let v, _ = s.slots[ki].visible.value(rm);
        if !s.slots[ki].leaving || v > 0.01 {
            kept.push(s.slots[ki]);
        }
        ki += 1;
    }
    s.slots.resize(kept.len, Slot {});
    var kj: i64 = 0;
    while kj < kept.len {
        s.slots[kj] = kept[kj];
        kj += 1;
    }

    let base = kui_ui::eid_hash(s.id_str);
    let trig_id = kui_ui::eid_child(base, "trigger");
    let panel_id = kui_ui::eid_child(base, "panel");
    let count = min(s.people.len, s.max_visible);
    let extra = max(0, s.people.len - s.max_visible);

    let trig_focused = ui.is_focused(trig_id);
    let trig_bounds = ui.bounds_of(trig_id);
    let panel_bounds = ui.bounds_of(panel_id);
    s.over = ui.is_hovered(trig_id) || trig_bounds.contains(ui.mouse_pos);

    // Check individual avatar hover
    var hi: i64 = 0;
    while hi < s.slots.len {
        let av_id = kui_ui::eid_child(base, s.slots[hi].person.id);
        if ui.is_hovered(av_id) || ui.bounds_of(av_id).contains(ui.mouse_pos) {
            s.over = true;
            copy48(s.active_id, s.slots[hi].person.id);
            copy64(s.label_text, s.slots[hi].person.name);
            s.has_active = true;
        }
        hi += 1;
    }
    if !s.over && !trig_focused {
        s.has_active = false;
    }

    // Menu & trigger keyboard + pointer input
    var outside = false;
    var moved = false;
    var ev_i: i64 = 0;
    while ev_i < ui.events.len {
        let ev = ui.events[ev_i];
        if ev.kind == kui_ui::UiEventKind.MouseMove { moved = true; }
        if ev.kind == kui_ui::UiEventKind.MouseDown {
            let pt = kui_ui::point(ev.x, ev.y);
            if !trig_bounds.contains(pt) && !panel_bounds.contains(pt) {
                outside = true;
            }
        }
        ev_i += 1;
    }

    let up_k = ui.key_pressed_named("Up");
    let down_k = ui.key_pressed_named("Down");
    let accept_k = ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space");
    let esc_k = ui.key_pressed_named("Escape");

    if !s.open {
        let trig_open_key = trig_focused && (up_k || down_k || accept_k);
        if trig_open_key || ui.was_clicked(trig_id) {
            s.open = true;
            s.menu_active = -1;
            s.menu_appear.set(1.0, rm);
            s.menu_rows.restart(rm);
            ui.state_of(panel_id).scroll_y = 0.0;
            if trig_open_key && s.people.len > 0 {
                move_menu(s, if up_k { s.people.len - 1 } else { 0 }, true, rm);
            }
            ui.set_focus(panel_id, trig_open_key);
        } else if trig_focused && count > 0 {
            let right_k = ui.key_pressed_named("Right");
            let left_k = ui.key_pressed_named("Left");
            if right_k || left_k {
                var old_i: i64 = -1;
                if s.has_active {
                    var oi: i64 = 0;
                    while oi < count {
                        if s.people[oi].id == s.active_id { old_i = oi; break; }
                        oi += 1;
                    }
                }
                let next_i = if right_k {
                    if old_i < 0 { 0 } else { (old_i + 1) % count }
                } else {
                    if old_i < 0 { count - 1 } else { (old_i + count - 1) % count }
                };
                choose_active(s, next_i);
            }
        }
    } else {
        if outside {
            close_roster(s, ui, trig_id, rm, false, false);
        } else if esc_k || (!accept_k && ui.was_clicked(trig_id)) {
            close_roster(s, ui, trig_id, rm, esc_k, true);
        } else {
            var mi: i64 = 0;
            while mi < s.people.len {
                let row_id = kui_ui::eid_child(panel_id, s.people[mi].id);
                if ui.was_clicked(row_id) {
                    picked_idx = mi;
                    break;
                }
                if moved && ui.is_hovered(row_id) && s.menu_active != mi {
                    move_menu(s, mi, false, rm);
                }
                mi += 1;
            }
            if picked_idx < 0 && accept_k && s.people.len > 0 {
                picked_idx = if s.menu_active >= 0 && s.menu_active < s.people.len { s.menu_active } else { 0 };
            }
            if picked_idx >= 0 && picked_idx < s.people.len {
                copy48(s.selected_id, s.people[picked_idx].id);
                s.has_selected = true;
                close_roster(s, ui, trig_id, rm, accept_k, true);
            } else if s.people.len > 0 {
                var next_m: i64 = -1;
                if ui.key_pressed_named("Home") { next_m = 0; }
                else if ui.key_pressed_named("End") { next_m = s.people.len - 1; }
                else if down_k { next_m = if s.menu_active < 0 { 0 } else { (s.menu_active + 1) % s.people.len }; }
                else if up_k { next_m = if s.menu_active <= 0 { s.people.len - 1 } else { s.menu_active - 1 }; }
                if next_m >= 0 {
                    move_menu(s, next_m, true, rm);
                    ui.set_focus(panel_id, true);
                }
            }
        }
    }

    let expanded = s.over || ui.is_focused(trig_id);
    if expanded && !s.has_active && s.people.len > 0 {
        copy48(s.active_id, s.people[0].id);
        copy64(s.label_text, s.people[0].name);
        s.has_active = true;
    }
    if !expanded {
        s.label_positioned = false;
    }

    s.fan.duration(if expanded { 1.0 } else { 0.0 }, 0.40, rm);
    let fan_v, fan_act = s.fan.value(rm);
    if fan_act { ui.request_animation_frame(); }
    let fan = kui_ui::clamp01(fan_v);

    let step = d * (0.67 + 0.39 * fan);
    let gaps = (max(0, count - 1) + (if extra > 0 { 1 } else { 0 })) as f32;
    let reserve = d + gaps * d * 1.06;
    let used = d + gaps * step;
    let origin: f32 = if s.align == PresenceAlign.End { reserve - used } else { 0.0 };

    var has_typing = false;
    var ti: i64 = 0;
    while ti < count {
        if s.people[ti].status == PresenceStatus.Typing { has_typing = true; break; }
        ti += 1;
    }
    let animated_typing = !rm && has_typing;
    if animated_typing { ui.request_animation_frame(); }
    let age = s.clock.age(rm);

    var stack = kui_ui::div(ui).relative().w(reserve).h(d + 4.0).flex_none();

    // Pass 1: Avatar discs (underneath status marks)
    var mark_indices: i32[..32] = [];
    var sl_i: i64 = 0;
    while sl_i < s.slots.len {
        let idx_v, pos_act = s.slots[sl_i].position.value(rm);
        let prog_v, vis_act = s.slots[sl_i].visible.value(rm);
        if pos_act || vis_act { ui.request_animation_frame(); }
        let idx_f = max(0.0, idx_v);
        let prog = kui_ui::clamp01(prog_v);
        let person = s.slots[sl_i].person;
        let is_act = expanded && s.has_active && person.id == s.active_id;
        let left_x = origin + idx_f * step;
        let top_y: f32 = if is_act { -2.0 } else { 0.0 };
        let inner_d = max(1.0, (d - 4.0) * (0.4 + 0.6 * prog));
        let av_id = kui_ui::eid_child(base, person.id);

        var av_person = if person.has_art {
            kui_avatar::person_with_art(person.name, person.grad_a, person.grad_b, person.grad_c)
        } else {
            kui_avatar::person_new(person.name)
        };
        var av_ctrl = kui_avatar::new(av_person, inner_d);
        var portrait = av_ctrl.render(ui);
        if person.status == PresenceStatus.Idle {
            portrait = portrait.opacity(0.55);
        }

        stack = stack.child(
            kui_ui::div(ui)
                .id_u64(av_id)
                .absolute()
                .left(left_x)
                .top(top_y)
                .size(d)
                .rounded_full()
                .border_2()
                .border_color(p.stage)
                .flex_row()
                .items_center()
                .justify_center()
                .opacity(prog)
                .child(portrait),
        );

        // Build status mark now, defer appending to stack after all discs!
        let is_typing = person.status == PresenceStatus.Typing;
        let st_col = if person.status == PresenceStatus.Idle { p.faint } else { p.success };
        var mark = kui_ui::div(ui)
            .absolute()
            .top(top_y + d - (if is_typing { 10.0 } else { 9.0 }))
            .left(left_x + d - (if is_typing { 17.0 } else { 10.0 }))
            .opacity(prog)
            .h(if is_typing { 12.0 } else { 10.0 })
            .w(if is_typing { 21.0 } else { 10.0 })
            .rounded_full()
            .border_2()
            .border_color(p.stage)
            .bg(if is_typing { p.ink } else { st_col });

        if is_typing {
            mark = mark.flex_row().items_center().justify_center().gap(2.0);
            var dot: i64 = 0;
            while dot < 3 {
                let cycle = if animated_typing {
                    rem_euclid_f32((age - dot * 0.14) / 1.1, 1.0)
                } else {
                    1.0
                };
                let lift: f32 = if cycle < 0.3 {
                    cycle / 0.3
                } else if cycle < 0.6 {
                    1.0 - (cycle - 0.3) / 0.3
                } else {
                    0.0
                };
                mark = mark.child(
                    kui_ui::div(ui)
                        .relative()
                        .top(-2.0 * lift)
                        .size(3.0)
                        .rounded_full()
                        .bg(p.stage.opacity(0.5 + 0.5 * lift)),
                );
                dot += 1;
            }
        }
        mark_indices.push(mark.idx);
        sl_i += 1;
    }

    // Overflow badge
    if extra > 0 {
        stack = stack.child(
            kui_ui::div(ui)
                .absolute()
                .left(origin + count * step)
                .top(0.0)
                .size(d)
                .rounded_full()
                .border_2()
                .border_color(p.stage)
                .bg(p.tray)
                .flex_row()
                .items_center()
                .justify_center()
                .child(ov_render(s.overflow, ui, d * 0.34, p.secondary, rm)),
        );
    }

    // Pass 2: Append all status marks AFTER all discs so overlapping avatars never cover dots
    var mk_i: i64 = 0;
    while mk_i < mark_indices.len {
        stack = stack.child(kui_ui::El { idx: mark_indices[mk_i], ui: ui });
        mk_i += 1;
    }

    // Floating name pill when expanded && active is in 0..max
    if expanded && s.has_active {
        var act_pos: i64 = -1;
        var ai: i64 = 0;
        while ai < count {
            if s.people[ai].id == s.active_id { act_pos = ai; break; }
            ai += 1;
        }
        if act_pos >= 0 {
            var pill_txt: u8[>..] = [];
            pill_txt.append(s.label_text);
            if s.has_self && s.self_id == s.active_id {
                pill_txt.append(if zh { "（你）" } else { " (you)" });
            }
            let target_w = min(kui::label_advance(pill_txt, 12.0) + 20.0, reserve);
            let cur_lw, _ = s.label_width.value(rm);
            if cur_lw < 1.0 {
                s.label_width.reset(target_w);
            } else {
                s.label_width.duration(target_w, 0.42, rm);
            }
            let target_x = origin + act_pos * step + d * 0.5;
            if !s.label_positioned {
                s.label_x.reset(target_x);
                s.label_positioned = true;
            } else {
                s.label_x.duration(target_x, 0.42, rm);
            }
            let lw_v, lw_act = s.label_width.value(rm);
            let lx_v, lx_act = s.label_x.value(rm);
            if lw_act || lx_act { ui.request_animation_frame(); }
            let label_w = min(lw_v, reserve);
            let pill_left = kui_ui::clampf(lx_v - label_w * 0.5, 0.0, max(0.0, reserve - label_w));
            stack = stack.child(
                kui_ui::div(ui)
                    .id_u64(kui_ui::eid_child(base, "pill"))
                    .absolute()
                    .left(pill_left)
                    .top(d + 8.0)
                    .w(label_w)
                    .h(26.0)
                    .px_pad(10.0)
                    .rounded_full()
                    .bg(p.ink)
                    .shadow(kui_ui::box_shadow(kgpui::black().opacity(0.12), kui_ui::point(0.0, 4.0), 12.0, 0.0))
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .gap(6.0)
                    .child(
                        kui_ui::text_el(ui, pill_txt)
                            .min_w_0()
                            .text_size(12.0)
                            .line_height(26.0)
                            .text_color(p.stage)
                            .truncate(),
                    ),
            );
        }
    }

    var trig_aria: u8[>..] = [];
    format(trig_aria, if zh { "当前在线" } else { "People here now" }, ": ", s.people.len);

    let trigger = kui_ui::div(ui)
        .id_u64(trig_id)
        .role(kgpui::Role.Button)
        .aria_label(trig_aria)
        .expanded(s.open)
        .tab_index(0)
        .relative()
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(stack);

    var wrap = kui_ui::div(ui).id_u64(base).relative().flex_none().child(trigger);

    // Floating overlay roster menu (288px, Start/End aligned, NO trailing 8px dot)
    let menu_op, menu_sliding = s.menu_appear.value(rm);
    if menu_sliding { ui.request_animation_frame(); }
    if s.open || menu_op >= 0.015 {
        let menu_w = max(1.0, min(288.0, ui.viewport_w - 16.0));
        let row_h: f32 = 48.0;
        let header_h: f32 = 34.0;
        let full_h = header_h + s.people.len * row_h + 12.0;
        let menu_h = min(full_h, max(120.0, ui.viewport_h - 16.0));

        let tb = ui.bounds_of(trig_id);
        var rel_x: f32 = if s.align == PresenceAlign.End { reserve - menu_w } else { 0.0 };
        if tb.size.width > 0.0 {
            let abs_x = kui_ui::clampf(tb.origin.x + rel_x, 8.0, max(8.0, ui.viewport_w - menu_w - 8.0));
            rel_x = abs_x - tb.origin.x;
        }
        let rel_y = d + 12.0 - 5.0 * (1.0 - menu_op);

        let age_rows, rows_ent = s.menu_rows.time(0.35, rm);
        let hl_y, hl_mov = s.menu_highlight.value(rm);
        if rows_ent || hl_mov { ui.request_animation_frame(); }

        var panel = kui_ui::div(ui)
            .id_u64(panel_id)
            .role(kgpui::Role.Menu)
            .aria_label(trig_aria)
            .tab_index(-1)
            .absolute()
            .overlay()
            .left(rel_x)
            .top(rel_y)
            .w(menu_w)
            .h(menu_h)
            .p(5.0)
            .rounded(r)
            .bg(p.panel)
            .border_1()
            .border_color(p.line)
            .shadow_lg()
            .opacity(menu_op)
            .overflow_y_scroll()
            .flex_col();

        // Roster header
        panel = panel.child(
            kui_ui::div(ui)
                .pt(8.0)
                .px_pad(12.0)
                .pb(6.0)
                .flex_none()
                .flex_row()
                .items_end()
                .justify_between()
                .gap(12.0)
                .child(kui_ui::text_el(ui, if zh { "当前在线" } else { "Here now" }).text_size(14.0).line_height(20.0).font_medium().text_color(p.ink))
                .child(kui_ui::text_el(ui, str(s.people.len)).text_size(14.0).line_height(20.0).text_color(p.faint)),
        );

        if s.menu_active >= 0 && s.menu_active < s.people.len {
            panel = panel.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(5.0)
                    .right(5.0)
                    .top(5.0 + header_h + hl_y)
                    .h(row_h)
                    .rounded(r)
                    .bg(p.hover),
            );
        }

        var ri: i64 = 0;
        while ri < s.people.len {
            let person = s.people[ri];
            let is_mact = ri == s.menu_active;
            let row_id = kui_ui::eid_child(panel_id, person.id);
            let ring_col = if is_mact { p.tray } else { p.panel };
            let initials = kui_avatar::initials_of(person.name);

            var disp_name: u8[>..] = [];
            disp_name.append(person.name);
            if s.has_self && s.self_id == person.id {
                disp_name.append(if zh { "（你）" } else { " (you)" });
            }
            let det: const u8[:] = if person.has_detail { person.detail } else { status_text(zh, person.status) };
            var row_aria: u8[>..] = [];
            format(row_aria, disp_name, " · ", det);

            let alpha = kui_ui::ease((age_rows - min(ri, 4) * 0.024) / 0.16);
            let row_el = kui_ui::div(ui)
                .id_u64(row_id)
                .role(kgpui::Role.MenuItem)
                .aria_label(row_aria)
                .selected(is_mact)
                .tab_index(-1)
                .w_full()
                .h(row_h)
                .flex_none()
                .px_pad(10.0)
                .flex_row()
                .items_center()
                .gap(9.0)
                .opacity(alpha)
                .cursor_pointer()
                .child(
                    kui_ui::div(ui)
                        .size(32.0)
                        .flex_none()
                        .rounded_full()
                        .overflow_hidden()
                        .bg(p.tray)
                        .border_2()
                        .border_color(ring_col)
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .child(kui_ui::text_el(ui, initials).text_size(12.0).line_height(12.0).font_medium().text_color(p.secondary)),
                )
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .flex_col()
                        .child(kui_ui::text_el(ui, disp_name).text_size(14.0).line_height(19.0).font_medium().text_color(p.ink).truncate())
                        .child(kui_ui::text_el(ui, det).text_size(12.0).line_height(16.0).text_color(p.faint).truncate()),
                );
            panel = panel.child(row_el);
            ri += 1;
        }
        wrap = wrap.child(panel);
    }

    return wrap, picked_idx;
}

struct PresenceDemoSlot {
    stack: PresenceStack = PresenceStack {},
    people: PresencePerson[..32] = [],
    next_guest: i64 = 1,
    emma_status: i64 = 2,
    selected_note: u8[..48] = [],
    has_note: bool = false,
}

var demo_slots: PresenceDemoSlot[24] = [PresenceDemoSlot {}; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let slot .= demo_slots[ui.preview_slot];

    if ui.begin_demo("demo:presence-stack", true) {
        slot.people.resize(0);
        slot.people.push(with_art(person_new("me", "Alex Chen"), 0xfa9d6b, 0xe8c956, 0xb8d686));
        slot.people.push(with_art(with_status(person_new("em", "Emma Lin"), PresenceStatus.Typing), 0x7c53b1, 0xe26094, 0xffc46a));
        slot.people.push(with_art(with_status(person_new("sam", "Sam Park"), PresenceStatus.Idle), 0x62b39c, 0x65d1c2, 0xf281ba));
        slot.people.push(with_art(person_new("lee", "Lee Kim"), 0xa6c0c9, 0xd1cbae, 0xa8b8ae));
        slot.people.push(person_new("mia", "Mia Evans"));
        slot.people.push(person_new("kai", "Kai Liu"));
        slot.next_guest = 1;
        slot.emma_status = 2;
        slot.has_note = false;
        slot.selected_note.resize(0);
        slot.stack = new("presence-example", slot.people)
            .with_self_id("me")
            .with_align(PresenceAlign.End);
    }

    let sid = kui_ui::eid_hash("demo:presence-stack");
    let add_id = kui_ui::eid_child(sid, "presence-add");
    let rem_id = kui_ui::eid_child(sid, "presence-remove");
    let st_id = kui_ui::eid_child(sid, "presence-status");

    if ui.was_clicked(add_id) && slot.people.len < 32 {
        var gid: u8[..48] = [];
        format(gid, "guest-", slot.next_guest);
        var gname: u8[..64] = [];
        if zh { format(gname, "访客 ", slot.next_guest); }
        else { format(gname, "Guest ", slot.next_guest); }
        slot.next_guest += 1;
        slot.people.push(person_new(gid, gname));
        slot.stack.set_people(slot.people, rm);
    }
    if ui.was_clicked(rem_id) && slot.people.len > 1 {
        slot.people.resize(slot.people.len - 1, PresencePerson {});
        slot.stack.set_people(slot.people, rm);
    }
    if ui.was_clicked(st_id) {
        if slot.emma_status == 0 { slot.emma_status = 2; }
        else if slot.emma_status == 2 { slot.emma_status = 1; }
        else { slot.emma_status = 0; }
        let em_st = if slot.emma_status == 2 {
            PresenceStatus.Typing
        } else if slot.emma_status == 1 {
            PresenceStatus.Idle
        } else {
            PresenceStatus.Active
        };
        if slot.people.len > 1 {
            slot.people[1].status = em_st;
            slot.stack.set_people(slot.people, rm);
        }
    }

    let stack_el, picked = slot.stack.render(ui);
    if picked >= 0 && slot.stack.has_selected {
        copy48(slot.selected_note, slot.stack.selected_id);
        slot.has_note = true;
    }

    let others = max(0, slot.people.len - 1);
    var sub_txt: u8[>..] = [];
    if zh { format(sub_txt, "你和另外 ", others, " 人"); }
    else { format(sub_txt, "You and ", others, " others"); }

    let card = kui_ui::div(ui)
        .w_full()
        .min_h(104.0)
        .p(16.0)
        .pb(36.0)
        .rounded(r)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(12.0)
        .child(
            kui_ui::div(ui)
                .flex_col()
                .gap(2.0)
                .child(kui_ui::text_el(ui, if zh { "项目计划" } else { "Project plan" }).text_size(14.0).font_medium().text_color(p.ink))
                .child(kui_ui::text_el(ui, sub_txt).text_size(13.0).text_color(p.secondary)),
        )
        .child(stack_el);

    let join_lbl = if zh { "有人加入" } else { "Someone joins" };
    let leave_lbl = if zh { "有人离开" } else { "Someone leaves" };
    let status_lbl = if zh { "切换状态" } else { "Change status" };

    let ctrl_row = kui_ui::div(ui)
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(8.0)
        .child(
            kui_ui::div(ui)
                .id_u64(add_id).role(kgpui::Role.Button).aria_label(join_lbl).tab_index(0)
                .flex_none().h(32.0).px_pad(10.0).rounded(r).border_1().border_color(p.line).bg(p.panel).hover_bg(p.hover)
                .flex_row().items_center().cursor_pointer().focus_ring(p.focus)
                .child(kui_ui::text_el(ui, join_lbl).text_size(12.0).text_color(p.ink).whitespace_nowrap()),
        )
        .child(
            kui_ui::div(ui)
                .id_u64(rem_id).role(kgpui::Role.Button).aria_label(leave_lbl).tab_index(0)
                .flex_none().h(32.0).px_pad(10.0).rounded(r).border_1().border_color(p.line).bg(p.panel).hover_bg(p.hover)
                .flex_row().items_center().cursor_pointer().focus_ring(p.focus)
                .child(kui_ui::text_el(ui, leave_lbl).text_size(12.0).text_color(p.ink).whitespace_nowrap()),
        )
        .child(
            kui_ui::div(ui)
                .id_u64(st_id).role(kgpui::Role.Button).aria_label(status_lbl).tab_index(0)
                .flex_none().h(32.0).px_pad(10.0).rounded(r).border_1().border_color(p.line).bg(p.panel).hover_bg(p.hover)
                .flex_row().items_center().cursor_pointer().focus_ring(p.focus)
                .child(kui_ui::text_el(ui, status_lbl).text_size(12.0).text_color(p.ink).whitespace_nowrap()),
        );

    var root = kui_ui::div(ui)
        .w_full()
        .max_w(520.0)
        .flex_col()
        .gap(16.0)
        .child(card)
        .child(ctrl_row);

    if slot.has_note {
        var note: u8[>..] = [];
        format(note, if zh { "已选择" } else { "Selected" }, ": ", slot.selected_note);
        root = root.child(kui_ui::text_el(ui, note).text_size(12.0).text_color(p.secondary).whitespace_nowrap());
    }
    root
}
