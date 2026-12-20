// AvatarGroup — Overlapping profile portraits with keyed enter/exit slots, hover fan-out,
// absolute hover tooltip, ChangingText overflow badge, and Fold expandable roster.
// Source-to-source pure-K port of KUI registry/src/components/avatar_group.rs & family_story/insights.rs.

namespace kui_avatar_group;

import std;
import engine.color;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import foundation.init;
import primitives.control;
import primitives.family;
import components.avatar;

struct ChangingEntry {
    text: u8[..32] = [],
    opacity: f32 = 1.0,
    offset: f32 = 0.0,
}

struct ChangingText {
    current: u8[..32] = [],
    previous: ChangingEntry[..6] = [],
    clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    direction: f32 = 1.0,
}

fn ct_new(value: const u8[:]) -> ChangingText {
    var cur: u8[..32] = [];
    let n = min(value.len, 32);
    if n > 0 { cur.append(value[0..n]); }
    ChangingText {
        current: cur,
        previous: [],
        clock: kui_ui::phase_clock_new(),
        direction: 1.0,
    }
}

fn ct_set(ct: ChangingText&, target: const u8[:], direction: f32, rm: bool) {
    let n = min(target.len, 32);
    if ct.current == target[0..n] { return; }
    let age = ct.clock.age(rm);
    let enter = kui_ui::ease(age / 0.24);
    let exit = kui_ui::standard_ease(age / 0.16);
    var kept: ChangingEntry[..6] = [];
    var idx: i64 = 0;
    while idx < ct.previous.len {
        var entry = ct.previous[idx];
        entry.opacity = entry.opacity * (1.0 - exit);
        entry.offset = entry.offset - 0.3 * ct.direction * exit;
        if entry.opacity > 0.01 && kept.len < 5 {
            kept.push(entry);
        }
        idx += 1;
    }
    if !rm && enter > 0.01 && kept.len < 6 {
        var old_entry = ChangingEntry {
            text: [],
            opacity: enter,
            offset: 0.3 * ct.direction * (1.0 - enter),
        };
        old_entry.text.append(ct.current);
        kept.push(old_entry);
    }
    ct.previous = kept;
    ct.current.resize(0);
    if n > 0 { ct.current.append(target[0..n]); }
    ct.direction = if direction < 0.0 { -1.0 } else { 1.0 };
    ct.clock.restart(rm);
}

fn ct_render(ct: ChangingText&, ui: kui_ui::Ui&, em: f32, col: kgpui::Hsla, rm: bool) -> kui_ui::El {
    let age, active = ct.clock.time(0.24, rm);
    if active { ui.request_animation_frame(); }
    let enter = kui_ui::ease(age / 0.24);
    let exit = kui_ui::standard_ease(age / 0.16);

    var body = kui_ui::div(ui)
        .relative()
        .child(
            kui_ui::div(ui)
                .relative()
                .top(em * 0.3 * ct.direction * (1.0 - enter))
                .opacity(enter)
                .child(kui_ui::text_el(ui, ct.current).text_size(em).font_medium().text_color(col).whitespace_nowrap())
        );
    if exit < 1.0 && ct.previous.len > 0 {
        var idx: i64 = 0;
        while idx < ct.previous.len {
            let prev = ct.previous[idx];
            body = body.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(0.0)
                    .top(em * (prev.offset - 0.3 * ct.direction * exit))
                    .opacity(prev.opacity * (1.0 - exit))
                    .child(kui_ui::text_el(ui, prev.text).text_size(em).font_medium().text_color(col).whitespace_nowrap())
            );
            idx += 1;
        }
    }
    body
}

struct StoredPerson {
    name: u8[..64] = [],
    has_gradient: bool = false,
    grad_a: u32 = 0x7c53b1,
    grad_b: u32 = 0xe26094,
    grad_c: u32 = 0xffc46a,
}

fn store_person(person: kui_avatar::Person) -> StoredPerson {
    var nb: u8[..64] = [];
    let n = min(person.name.len, 64);
    if n > 0 { nb.append(person.name[0..n]); }
    StoredPerson {
        name: nb,
        has_gradient: person.has_gradient,
        grad_a: person.grad_a,
        grad_b: person.grad_b,
        grad_c: person.grad_c,
    }
}

fn to_person(sp: const StoredPerson&) -> kui_avatar::Person {
    if sp.has_gradient {
        return kui_avatar::person_with_art(sp.name, sp.grad_a, sp.grad_b, sp.grad_c);
    }
    kui_avatar::person_new(sp.name)
}

struct Slot {
    sp: StoredPerson = StoredPerson {},
    space: kui_ui::Slide = kui_ui::Slide {},
    x: kui_ui::Slide = kui_ui::Slide {},
    y: kui_ui::Slide = kui_ui::Slide {},
    tip: kui_ui::Slide = kui_ui::Slide {},
    leaving: bool = false,
}

fn slot_new(person: kui_avatar::Person, visible: bool) -> Slot {
    Slot {
        sp: store_person(person),
        space: kui_ui::slide_new(if visible { 1.0 } else { 0.0 }),
        x: kui_ui::slide_new(0.0),
        y: kui_ui::slide_new(0.0),
        tip: kui_ui::slide_new(0.0),
        leaving: false,
    }
}

struct AvatarGroup {
    id_str: const u8[:],
    limit: i64 = 4,
    roster_open: bool = false,
    roster_slide: kui_ui::Slide = kui_ui::Slide {},
    roster_h: f32 = 120.0,
    people: StoredPerson[..64] = [],
    over: bool = false,
    active_name: u8[..64] = [],
    count: ChangingText = ChangingText {},
    overflow: kui_ui::Slide = kui_ui::Slide {},
    overflow_x: kui_ui::Slide = kui_ui::Slide {},
    slots_init: bool = false,
    slots: Slot[>..] = [],
}

fn new(id: const u8[:] = "avatar-group", limit: i64 = 4) -> AvatarGroup {
    AvatarGroup {
        id_str: id,
        limit: max(1, limit),
        roster_open: false,
        roster_slide: kui_ui::slide_new(0.0),
        roster_h: 120.0,
        people: [],
        over: false,
        active_name: [],
        count: ct_new("+0"),
        overflow: kui_ui::slide_new(0.0),
        overflow_x: kui_ui::slide_new(0.0),
        slots_init: false,
        slots: [],
    }
}

fn fan(ag: AvatarGroup&, rm: bool) {
    let shown_n = min(ag.people.len, ag.limit);
    let n = shown_n + (if ag.people.len > ag.limit { 1 } else { 0 });
    let middle: f32 = if n > 0 { (n - 1) * 0.5 } else { 0.0 };
    var focused: i64 = -1;
    if ag.active_name.len > 0 {
        var k: i64 = 0;
        while k < ag.slots.len {
            if ag.slots[k].sp.name == ag.active_name {
                focused = k;
                break;
            }
            k += 1;
        }
    }
    var i: i64 = 0;
    while i < ag.slots.len {
        let near: f32 = if focused == i + 1 { -3.0 } else if focused >= 0 && focused + 1 == i { 3.0 } else { 0.0 };
        let gx: f32 = if ag.over { (i - middle) * 4.0 + near } else { 0.0 };
        ag.slots[i].x.duration(gx, 0.26, rm);
        let sel = ag.over && focused == i;
        ag.slots[i].y.duration(if sel { -2.0 } else { 0.0 }, 0.18, rm);
        ag.slots[i].tip.delayed(if sel { 1.0 } else { 0.0 }, 0.16, if sel { 0.06 } else { 0.0 }, rm);
        i += 1;
    }
    ag.overflow_x.duration(if ag.over { middle * 4.0 } else { 0.0 }, 0.26, rm);
}

fn people_match(a: const StoredPerson[:], b: const kui_avatar::Person[:]) -> bool {
    if a.len != b.len { return false; }
    var i: i64 = 0;
    while i < a.len {
        if a[i].name != b[i].name { return false; }
        i += 1;
    }
    true
}

fn set_people(ag: AvatarGroup&, people: const kui_avatar::Person[:], rm: bool = false) {
    if !ag.slots_init {
        ag.slots_init = true;
        let pn = min(people.len, 64);
        ag.people.resize(pn, StoredPerson {});
        var pi: i64 = 0;
        while pi < pn {
            ag.people[pi] = store_person(people[pi]);
            pi += 1;
        }
        let take_n = min(pn, ag.limit);
        ag.slots.resize(take_n, Slot {});
        var si: i64 = 0;
        while si < take_n {
            ag.slots[si] = slot_new(people[si], true);
            si += 1;
        }
        let extra = if pn > ag.limit { pn - ag.limit } else { 0 };
        ag.count = ct_new(str("+", extra));
        ag.overflow.reset(if extra > 0 { 1.0 } else { 0.0 });
        ag.overflow_x.reset(0.0);
        return;
    }

    let pn2 = min(people.len, 64);
    let old_more = if ag.people.len > ag.limit { ag.people.len - ag.limit } else { 0 };
    let more = if pn2 > ag.limit { pn2 - ag.limit } else { 0 };
    let take_n = min(pn2, ag.limit);

    // Retain departing keyed slots and their velocities.
    var s_idx: i64 = 0;
    while s_idx < ag.slots.len {
        var found = false;
        var p_idx: i64 = 0;
        while p_idx < take_n {
            if people[p_idx].name == ag.slots[s_idx].sp.name {
                found = true;
                break;
            }
            p_idx += 1;
        }
        ag.slots[s_idx].leaving = !found;
        if ag.slots[s_idx].leaving {
            ag.slots[s_idx].space.duration(0.0, 0.42, rm);
        }
        s_idx += 1;
    }

    // Reorder / insert visible slots in target order, preserving leaving slots in place.
    var next_slots: Slot[>..] = [];
    var used: bool[>..] = [];
    used.resize(ag.slots.len, false);

    var ti: i64 = 0;
    while ti < take_n {
        var match_idx: i64 = -1;
        var sj: i64 = 0;
        while sj < ag.slots.len {
            if !used[sj] && ag.slots[sj].sp.name == people[ti].name {
                match_idx = sj;
                break;
            }
            sj += 1;
        }
        if match_idx >= 0 {
            used[match_idx] = true;
            var sl = ag.slots[match_idx];
            sl.sp = store_person(people[ti]);
            sl.leaving = false;
            sl.space.duration(1.0, 0.42, rm);
            next_slots.push(sl);
        } else {
            var sl = slot_new(people[ti], false);
            sl.space.duration(1.0, 0.42, rm);
            next_slots.push(sl);
        }
        ti += 1;
    }
    var lj: i64 = 0;
    while lj < ag.slots.len {
        if !used[lj] && ag.slots[lj].leaving {
            next_slots.push(ag.slots[lj]);
        }
        lj += 1;
    }
    ag.slots.resize(next_slots.len, Slot {});
    var cp: i64 = 0;
    while cp < next_slots.len {
        ag.slots[cp] = next_slots[cp];
        cp += 1;
    }

    if more > 0 {
        let dir: f32 = if more < old_more { -1.0 } else { 1.0 };
        ag.count.ct_set(str("+", more), dir, rm);
    }
    ag.overflow.duration(if more > 0 { 1.0 } else { 0.0 }, 0.42, rm);

    ag.people.resize(pn2, StoredPerson {});
    var pi2: i64 = 0;
    while pi2 < pn2 {
        ag.people[pi2] = store_person(people[pi2]);
        pi2 += 1;
    }

    // Rust set_people closes roster whenever people change.
    ag.roster_open = false;
    ag.roster_slide.duration(0.0, 0.22, rm);
    ag.fan(rm);
}

fn render(ag: AvatarGroup&, ui: kui_ui::Ui&, people: const kui_avatar::Person[:]) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash(ag.id_str);
    let stack_id = kui_ui::eid_child(base, "member-stack");
    let roster_btn_id = kui_ui::eid_child(base, "roster");
    let roster_body_id = kui_ui::eid_child(base, "roster-body");

    if !ag.slots_init || !people_match(ag.people, people) {
        ag.set_people(people, rm);
    }

    // Drop fully exited leaving slots.
    var kept_slots: Slot[>..] = [];
    var ki: i64 = 0;
    while ki < ag.slots.len {
        let sv, _ = ag.slots[ki].space.value(rm);
        if !ag.slots[ki].leaving || sv > 0.001 {
            kept_slots.push(ag.slots[ki]);
        }
        ki += 1;
    }
    if kept_slots.len != ag.slots.len {
        ag.slots.resize(kept_slots.len, Slot {});
        var ci: i64 = 0;
        while ci < kept_slots.len {
            ag.slots[ci] = kept_slots[ci];
            ci += 1;
        }
    }

    if ag.people.len <= ag.limit && ag.roster_open {
        ag.roster_open = false;
        ag.roster_slide.duration(0.0, 0.22, rm);
    }
    if ag.people.len > ag.limit && ui.was_clicked(roster_btn_id) {
        ag.roster_open = !ag.roster_open;
        ag.roster_slide.duration(if ag.roster_open { 1.0 } else { 0.0 }, 0.22, rm);
        ui.request_animation_frame();
    }

    // Hover state detection for stack & individual keyed slots (includes inner portrait child hits).
    var focused_name: u8[..64] = [];
    var hi: i64 = 0;
    while hi < ag.slots.len {
        let slot_id = kui_ui::eid_child(stack_id, ag.slots[hi].sp.name);
        let sb = ui.bounds_of(slot_id);
        let hit_slot = ui.is_hovered(slot_id) || (sb.size.width > 0.0 && sb.contains(ui.mouse_pos));
        if hit_slot {
            focused_name.resize(0);
            focused_name.append(ag.slots[hi].sp.name);
            break;
        }
        hi += 1;
    }
    let stack_b = ui.bounds_of(stack_id);
    let now_over = ui.is_hovered(stack_id) || focused_name.len > 0 || (stack_b.size.width > 0.0 && stack_b.contains(ui.mouse_pos));
    if now_over != ag.over || focused_name != ag.active_name {
        ag.over = now_over;
        ag.active_name = focused_name;
        ag.fan(rm);
        ui.request_animation_frame();
    }

    var faces = kui_ui::div(ui)
        .id_u64(stack_id)
        .flex_none().flex_row().items_center();

    var si: i64 = 0;
    while si < ag.slots.len {
        let slot_id = kui_ui::eid_child(stack_id, ag.slots[si].sp.name);
        let t_raw, t_act = ag.slots[si].space.value(rm);
        let ox, x_act = ag.slots[si].x.value(rm);
        let oy, y_act = ag.slots[si].y.value(rm);
        let tip_raw, tip_act = ag.slots[si].tip.value(rm);
        if t_act || x_act || y_act || tip_act { ui.request_animation_frame(); }

        let t = kui_ui::clamp01(t_raw);
        let tip = kui_ui::clamp01(tip_raw);
        let slot_person = to_person(ag.slots[si].sp);

        var face = kui_ui::div(ui)
            .id_u64(slot_id)
            .relative().left(ox).top(oy)
            .size(40.0).flex_none().p(2.0)
            .bg(p.stage).rounded_full()
            .flex_row().items_center().justify_center()
            .child(kui_avatar::portrait(ui, slot_person, 36.0 * (0.9 + 0.1 * t), str("ag-", si)));

        // Exact Rust avatar_group.rs:190-205: absolute above hovered avatar (flip below only if clipped by top edge).
        if tip > 0.001 {
            let slot_b = ui.bounds_of(slot_id);
            var tip_el = kui_ui::div(ui)
                .overlay()
                .absolute()
                .opacity(tip)
                .whitespace_nowrap()
                .px_pad(8.0)
                .py_pad(4.0)
                .bg(p.panel)
                .rounded(r)
                .child(
                    kui_ui::text_el(ui, ag.slots[si].sp.name)
                        .text_size(12.0)
                        .line_height(17.0)
                        .text_color(p.secondary)
                        .whitespace_nowrap()
                );
            if slot_b.size.height > 0.0 && slot_b.origin.y < 28.0 {
                tip_el = tip_el.top(43.0);
            } else {
                tip_el = tip_el.bottom(43.0);
            }
            face = face.child(tip_el);
        }

        let is_last = (si + 1 == ag.slots.len) && (ag.people.len <= ag.limit);
        let slot_w: f32 = if is_last { 40.0 * t } else { 33.0 * t };
        faces = faces.child(
            kui_ui::div(ui)
                .w(slot_w)
                .flex_none()
                .relative()
                .opacity(t)
                .child(face)
        );
        si += 1;
    }

    let extra_raw, extra_act = ag.overflow.value(rm);
    let ov_x, ovx_act = ag.overflow_x.value(rm);
    if extra_act || ovx_act { ui.request_animation_frame(); }
    let extra_t = kui_ui::clamp01(extra_raw);

    if extra_t > 0.001 {
        var roster_btn = kui_ui::div(ui)
            .id_u64(roster_btn_id)
            .role(kgpui::Role.Button)
            .aria_label(kui::tr(ui, "Show members", "显示成员"))
            .expanded(ag.roster_open)
            .tab_index(0)
            .size(36.0).rounded_full()
            .bg(p.panel).hover_bg(p.hover)
            .border_1().border_color(p.line)
            .flex_row().items_center().justify_center()
            .cursor_pointer().focus_ring(p.focus)
            .child(ag.count.ct_render(ui, 12.0, p.ink, rm));
        if ui.control_pressed(roster_btn_id) {
            roster_btn = roster_btn.opacity(0.74);
        }
        faces = faces.child(
            kui_ui::div(ui)
                .relative()
                .left(ov_x)
                .w(36.0 * extra_t)
                .flex_none()
                .opacity(extra_t)
                .child(roster_btn)
        );
    }

    var root = kui_ui::div(ui)
        .id_u64(base)
        .flex_col().items_center()
        .child(faces);

    // Roster Fold (0.22s height clip + -6*(1-a) slide + opacity)
    let rf_raw, rf_act = ag.roster_slide.value(rm);
    if rf_act { ui.request_animation_frame(); }
    let rf = kui_ui::clamp01(rf_raw);

    if ag.roster_open || rf > 0.001 {
        let prev_b = ui.bounds_of(roster_body_id);
        if prev_b.size.height > 1.0 {
            ag.roster_h = prev_b.size.height;
        }
        var roster = kui_ui::div(ui)
            .id_u64(roster_body_id)
            .w(min(220.0, max(1.0, ui.viewport_w - 24.0)))
            .max_w(220.0)
            .mt(8.0)
            .p(16.0).rounded(r)
            .bg(p.panel).border_1().border_color(p.line)
            .flex_col().gap(12.0);
        var ri: i64 = 0;
        while ri < ag.people.len {
            let rp = to_person(ag.people[ri]);
            roster = roster.child(
                kui_ui::div(ui).flex_row().items_center().gap(8.0)
                    .child(kui_avatar::portrait(ui, rp, 24.0, str("roster-", ri)))
                    .child(
                        kui_ui::text_el(ui, ag.people[ri].name)
                            .text_size(12.0)
                            .line_height(17.0)
                            .text_color(p.secondary)
                            .whitespace_nowrap()
                    )
            );
            ri += 1;
        }
        var fold_wrap = kui_ui::div(ui).flex_col().flex_none();
        if rf < 0.999 {
            fold_wrap = fold_wrap.h(ag.roster_h * rf).overflow_hidden();
        }
        fold_wrap = fold_wrap.child(
            kui_ui::div(ui)
                .relative()
                .top(-6.0 * (1.0 - rf))
                .opacity(rf)
                .flex_col()
                .flex_none()
                .child(roster)
        );
        root = root.child(fold_wrap);
    }

    root
}

var g_demo_ag: AvatarGroup = AvatarGroup { id_str: "avatar-group", .. };
var g_demo_ag_owner: i64 = -1;

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let sid = kui_ui::eid_hash("demo:avatar-group");
    let minus_id = kui_ui::eid_child(sid, "minus");
    let plus_id = kui_ui::eid_child(sid, "plus");

    var count: i64 = 5;
    var need_init = false;
    {
        let st .= ui.state_of(sid);
        if !st.initialized || g_demo_ag_owner != ui.kg_session_id {
            st.initialized = true;
            st.int_val = 5;
            need_init = true;
        }
        count = st.int_val;
    }

    var changed = false;
    if ui.was_clicked(minus_id) && count > 0 { count -= 1; changed = true; }
    if ui.was_clicked(plus_id) && count < 8 { count += 1; changed = true; }

    let pool: kui_avatar::Person[8] = [
        kui_avatar::person_with_art("Emma Collins", 0x7c53b1, 0xe26094, 0xffc46a),
        kui_avatar::person_with_art("Marcus Johnson", 0x62b39c, 0x65d1c2, 0xf281ba),
        kui_avatar::person_with_art("Ava Mitchell", 0xfa9d6b, 0xe8c956, 0xb8d686),
        kui_avatar::person_new("Ari Singh"),
        kui_avatar::person_with_art("Sofia Ramirez", 0x7c53b1, 0xe26094, 0xffc46a),
        kui_avatar::person_new("Taylor Li"),
        kui_avatar::person_new("Daniel Park"),
        kui_avatar::person_new("Zoe Yang"),
    ];
    let active_people = pool[0..count];

    if need_init {
        g_demo_ag = new("avatar-group", 4);
        g_demo_ag.set_people(active_people, rm);
        g_demo_ag_owner = ui.kg_session_id;
    } else if changed {
        g_demo_ag.set_people(active_people, rm);
        ui.request_animation_frame();
    }

    let group_el = g_demo_ag.render(ui, active_people);

    {
        let st2 .= ui.state_of(sid);
        st2.int_val = count;
    }

    var minus_btn = kui_ui::div(ui)
        .id_u64(minus_id).role(kgpui::Role.Button).aria_label("−").tab_index(0)
        .flex_none().h(34.0).px_pad(12.0).rounded(r)
        .bg(p.panel).hover_bg(p.hover).border_1().border_color(p.line)
        .flex_row().items_center().justify_center().cursor_pointer().focus_ring(p.focus)
        .child(kui_ui::text_el(ui, "−").text_size(13.0).line_height(19.6).font_medium().text_color(p.ink));
    if ui.control_pressed(minus_id) { minus_btn = minus_btn.opacity(0.74); }

    var plus_btn = kui_ui::div(ui)
        .id_u64(plus_id).role(kgpui::Role.Button).aria_label("+").tab_index(0)
        .flex_none().h(34.0).px_pad(12.0).rounded(r)
        .bg(p.panel).hover_bg(p.hover).border_1().border_color(p.line)
        .flex_row().items_center().justify_center().cursor_pointer().focus_ring(p.focus)
        .child(kui_ui::text_el(ui, "+").text_size(13.0).line_height(19.6).font_medium().text_color(p.ink));
    if ui.control_pressed(plus_id) { plus_btn = plus_btn.opacity(0.74); }

    let controls = kui_ui::div(ui)
        .flex_row().items_center().gap(4.0)
        .child(minus_btn)
        .child(plus_btn);

    kui_ui::div(ui)
        .w_full()
        .flex_col().items_center().gap(12.0)
        .child(group_el)
        .child(controls)
}
