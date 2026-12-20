// ActionMorph — Floating create FAB that morphs with overshoot springs into a shortcut-driven
// action menu and inline composer with per-action draft preservation, deferred tickets, and validation.
// Exact 1:1 pure-K source-to-source port of KUI registry/src/components/action_morph.rs
// and apps/story/src/extra_story/action_morph.rs.

namespace kui_action_morph;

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
import engine.text;
import foundation.theme;
import primitives.control;
import primitives.editor;
import primitives.family;
import primitives.glyph;

let REST: f32 = 56.0;
let PAD_PX: f32 = 6.0;
let FACE_SECONDS: f32 = 0.22;
let DEFAULT_RESET_AFTER: f64 = 1.6;
let DEMO_SAVE_DELAY: f64 = 0.58;

enum ActionMorphCorner {
    Start,
    End,
}

struct ActionMorphChoice {
    value: u8[..32] = [],
    label: u8[..32] = [],
}

struct ActionMorphComposer {
    title: u8[..48] = [],
    placeholder: u8[..64] = [],
    submit_label: u8[..32] = [],
    success_label: u8[..48] = [],
    empty_hint: u8[..64] = [],
    multiline: bool = false,
    choices_label: u8[..32] = [],
    choices: ActionMorphChoice[..6] = [],
    default_choice: i64 = 0,
}

struct ActionMorphAction {
    id: u8[..32] = [],
    label: u8[..48] = [],
    description: u8[..64] = [],
    icon: kui::Glyph = kui::Glyph.Check,
    shortcut: u8[..8] = [],
    composer: ActionMorphComposer = ActionMorphComposer {},
}

struct ActionMorphSubmit {
    ticket: i64 = 0,
    action: u8[..32] = [],
    text: u8[..256] = [],
    choice: u8[..32] = [],
}

struct ActionMorphFailure {
    message: u8[..96] = [],
}

enum Face {
    Rest,
    Menu,
    Compose,
}

struct ActionSlot {
    action: ActionMorphAction = ActionMorphAction {},
    editor: kui::Editor = kui::Editor { id: 0, .. },
    choice_idx: i64 = 0,
}

struct Skin {
    paint: kui::Paint,
    surface: kgpui::Hsla,
    field: kgpui::Hsla,
    primary: kgpui::Hsla,
    inverse: kgpui::Hsla,
    hover: kgpui::Hsla,
}

struct ActionMorph {
    initialized: bool = false,
    id_str: u8[..48] = [],
    label: u8[..48] = [],
    corner: ActionMorphCorner = ActionMorphCorner.End,
    max_width: f32 = 320.0,
    reset_after: f64 = 1.6,
    deferred_submit: bool = false,

    slots: ActionSlot[..8] = [],
    face: Face = Face.Rest,
    prev_face: Face = Face.Rest,
    face_dir: f32 = 1.0,
    face_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    compose_idx: i64 = 0,
    active_menu: i64 = 0,
    problem: u8[..96] = [],
    success: u8[..48] = [],
    success_until: f64 = 0.0,
    status_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    announcement: u8[..64] = [],

    // Deferred ticket lifecycle
    sequence: i64 = 0,
    pending_ticket: i64 = 0,
    pending_action: i64 = -1,
    pending_started_at: f64 = 0.0,
    submit_count: i64 = 0,
    last_submit: ActionMorphSubmit = ActionMorphSubmit {},

    // Springs (surface w/h/r, highlight y/h, trigger press)
    sp_w_from: f32 = 56.0, sp_w_to: f32 = 56.0, sp_w_vel: f32 = 0.0, sp_w_open: bool = false, sp_w_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    sp_h_from: f32 = 56.0, sp_h_to: f32 = 56.0, sp_h_vel: f32 = 0.0, sp_h_open: bool = false, sp_h_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    sp_r_from: f32 = 28.0, sp_r_to: f32 = 28.0, sp_r_vel: f32 = 0.0, sp_r_open: bool = false, sp_r_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    hi_y: kui_ui::Slide = kui_ui::Slide {},
    hi_h: kui_ui::Slide = kui_ui::Slide {},
    hi_init: bool = false,
    springs_init: bool = false,
    cur_w: f32 = 56.0,
    cur_h: f32 = 56.0,
}

fn s8(dst: u8[..8]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 8); while i < n { dst.push(s[i]); i += 1; } }
fn s32(dst: u8[..32]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 32); while i < n { dst.push(s[i]); i += 1; } }
fn s48(dst: u8[..48]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 48); while i < n { dst.push(s[i]); i += 1; } }
fn s64(dst: u8[..64]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 64); while i < n { dst.push(s[i]); i += 1; } }
fn s96(dst: u8[..96]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 96); while i < n { dst.push(s[i]); i += 1; } }
fn s256(dst: u8[..256]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 256); while i < n { dst.push(s[i]); i += 1; } }

fn is_reduced(ui: const kui_ui::Ui&) -> bool {
    kui::disabled_motion() || ui.reduced_motion
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn trim_ws(s: const u8[:]) -> const u8[:] {
    var lo: i64 = 0;
    var hi: i64 = s.len;
    while lo < hi && (s[lo] == ' ' || s[lo] == '\t' || s[lo] == '\n' || s[lo] == '\r') { lo += 1; }
    while hi > lo && (s[hi - 1] == ' ' || s[hi - 1] == '\t' || s[hi - 1] == '\n' || s[hi - 1] == '\r') { hi -= 1; }
    s[lo..hi]
}

fn ascii_lo(b: u8) -> u8 {
    if b >= 'A' && b <= 'Z' { return b + 32; }
    b
}

fn make_choice(value: const u8[:], label: const u8[:]) -> ActionMorphChoice {
    var c = ActionMorphChoice {};
    s32(c.value, value);
    s32(c.label, label);
    c
}

fn skin_new() -> Skin {
    let theme = kui::theme_global();
    let p = kui::paint_get();
    let dark = theme.mode == kui::ThemeMode.Dark;
    let neutral = kui_ui::rgb(if dark { 0xbebebe } else { 0x383838 });
    let accent = theme.accent.for_mode(theme.mode);
    let primary = neutral.blend(accent);
    Skin {
        paint: p,
        surface: kui_ui::rgb(if dark { 0x1f1f1f } else { 0xffffff }),
        field: kui_ui::rgb(if dark { 0x242424 } else { 0xf4f4f4 }),
        primary: primary,
        inverse: theme.accent.on_fill(primary, p.inverse),
        hover: p.ink.opacity(if dark { 0.065 } else { 0.06 }),
    }
}

fn new_action_morph(id: const u8[:], actions: const ActionMorphAction[:]) -> ActionMorph {
    var am = ActionMorph {
        initialized: true,
        corner: ActionMorphCorner.End,
        max_width: 320.0,
        reset_after: DEFAULT_RESET_AFTER,
        face: Face.Rest,
        prev_face: Face.Rest,
    };
    s48(am.id_str, id);
    s48(am.label, "Create");
    let slot_n = min(actions.len, 8);
    am.slots.resize(slot_n, ActionSlot {});
    var i: i64 = 0;
    while i < slot_n {
        let act = actions[i];
        let mode = if act.composer.multiline { kui::InputMode.Multi } else { kui::InputMode.Single };
        let ed_id = str(id, "-field-", i);
        am.slots[i] = ActionSlot {
            action: act,
            editor: kui::editor_new(ed_id, mode, ""),
            choice_idx: act.composer.default_choice,
        };
        i += 1;
    }
    am
}

fn set_max_width(am: ActionMorph&, w: f32) {
    am.max_width = max(REST, w);
}

fn is_saving(am: const ActionMorph&) -> bool {
    am.pending_ticket != 0
}

fn set_face(am: ActionMorph&, next: Face, rm: bool) {
    if am.face == next { return; }
    let cur_ord: i64 = match am.face { .Rest => 0, .Menu => 1, .Compose => 2 };
    let nxt_ord: i64 = match next { .Rest => 0, .Menu => 1, .Compose => 2 };
    am.prev_face = am.face;
    am.face = next;
    am.face_dir = if nxt_ord >= cur_ord { 1.0 } else { -1.0 };
    am.face_clock.restart(rm);
}

// Complete a deferred submit ticket. Returns true ONLY for the active pending ticket.
fn complete(am: ActionMorph&, ticket: i64, ok: bool, err_msg: const u8[:], now: f64, ui: kui_ui::Ui&) -> bool {
    if am.pending_ticket == 0 || am.pending_ticket != ticket { return false; }
    let rm = is_reduced(ui);
    let act_idx = am.pending_action;
    am.pending_ticket = 0;
    am.pending_action = -1;
    if act_idx >= 0 && act_idx < am.slots.len {
        am.slots[act_idx].editor.read_only = false;
    }
    let sid = kui_ui::eid_hash(if am.id_str.len > 0 { am.id_str } else { "action-morph" });
    let trig_eid = kui_ui::eid_child(sid, "trigger");

    if !ok {
        if err_msg.len > 0 { s96(am.problem, err_msg); }
        else { s96(am.problem, kui::tr(ui, "Could not save. Try again.", "保存失败，请重试。")); }
        if act_idx >= 0 && act_idx < am.slots.len {
            ui.set_focus(am.slots[act_idx].editor.id, true);
        }
        return true;
    }

    am.problem.resize(0);
    if act_idx >= 0 && act_idx < am.slots.len {
        kui::set_text(am.slots[act_idx].editor, "");
        am.slots[act_idx].choice_idx = am.slots[act_idx].action.composer.default_choice;
        let slbl: const u8[:] = am.slots[act_idx].action.composer.success_label;
        s48(am.success, slbl);
        s64(am.announcement, slbl);
    }
    am.success_until = now + am.reset_after;
    am.status_clock.restart(rm);
    set_face(am, Face.Rest, rm);
    ui.set_focus(trig_eid, true);
    true
}

// Damped overshoot spring on expand / critically damped on collapse (action_morph.rs `Spring::sample`)
fn spring_sample_val(start: f32, target: f32, velocity: f32, opens: bool, age: f32, rm: bool) -> f32, f32, bool {
    if rm || age >= 0.68 { return target, 0.0, false; }
    let delta = start - target;
    var x: f32 = 0.0;
    var spd: f32 = 0.0;
    if opens {
        let decay: f32 = 16.0;
        let freq: f32 = 10.4;
        let coef = (velocity + decay * delta) / freq;
        let s = sin(freq * age);
        let c = cos(freq * age);
        let env = exp(-decay * age);
        let wave = delta * c + coef * s;
        x = wave * env;
        spd = (freq * (coef * c - delta * s) - decay * wave) * env;
    } else {
        let decay: f32 = 17.6;
        let coef = velocity + decay * delta;
        let wave = delta + coef * age;
        let env = exp(-decay * age);
        x = wave * env;
        spd = (coef - decay * wave) * env;
    }
    if (abs(x) < 0.045 && abs(spd) < 0.8) || (!opens && x * delta < 0.0) {
        return target, 0.0, false;
    }
    return target + x, spd, true;
}

fn step_am_spring(from_v: f32&, to_v: f32&, vel_v: f32&, opens_v: bool&, clk: kui_ui::PhaseClock&, target: f32, growing: bool, rm: bool) -> f32, bool {
    let age = clk.age(rm);
    let cur, spd, _ = spring_sample_val(from_v, to_v, vel_v, opens_v, age, rm);
    if abs(target - to_v) > 0.01 {
        if rm {
            from_v = target; to_v = target; vel_v = 0.0; clk.stop();
            return target, false;
        }
        from_v = cur; to_v = target; vel_v = spd; opens_v = growing; clk.restart(false);
        return cur, true;
    }
    let val, _, active = spring_sample_val(from_v, to_v, vel_v, opens_v, age, rm);
    return val, active;
}

fn render_back_arrow(ui: kui_ui::Ui&, color: kgpui::Hsla) -> kui_ui::El {
    // Glyph::Arrow rotated PI (pointing left, 15px)
    let sc: f32 = 15.0 / 24.0;
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    pb.move_to(kui_ui::point(19.0 * sc, 12.0 * sc));
    pb.line_to(kui_ui::point(5.0 * sc, 12.0 * sc));
    pb.move_to(kui_ui::point(11.0 * sc, 6.0 * sc));
    pb.line_to(kui_ui::point(5.0 * sc, 12.0 * sc));
    pb.line_to(kui_ui::point(11.0 * sc, 18.0 * sc));
    pb.stroke_into(dl, 1.8 * sc, color, true);
    kui_ui::canvas_el(ui, 15.0, 15.0, dl.vertices)
}

fn render_return_key(ui: kui_ui::Ui&, color: kgpui::Hsla) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    pb.move_to(kui_ui::point(10.0, 2.0));
    pb.line_to(kui_ui::point(10.0, 7.0));
    pb.line_to(kui_ui::point(2.0, 7.0));
    pb.move_to(kui_ui::point(5.0, 4.0));
    pb.line_to(kui_ui::point(2.0, 7.0));
    pb.line_to(kui_ui::point(5.0, 10.0));
    pb.stroke_into(dl, 1.1, color, true);
    kui_ui::canvas_el(ui, 12.0, 12.0, dl.vertices)
}

fn render_check_mark(ui: kui_ui::Ui&, progress: f32, color: kgpui::Hsla) -> kui_ui::El {
    let t = kui_ui::clamp01(progress);
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let ax: f32 = 3.0; let ay: f32 = 10.5;
    let bx: f32 = 8.0; let by: f32 = 15.5;
    let ex: f32 = 18.0; let ey: f32 = 5.5;
    pb.move_to(kui_ui::point(ax, ay));
    if t < 0.3333 {
        let f = t * 3.0;
        pb.line_to(kui_ui::point(ax + (bx - ax) * f, ay + (by - ay) * f));
    } else {
        pb.line_to(kui_ui::point(bx, by));
        let f = (t - 0.3333) * 1.5;
        pb.line_to(kui_ui::point(bx + (ex - bx) * f, by + (ey - by) * f));
    }
    pb.stroke_into(dl, 2.0, color, true);
    kui_ui::canvas_el(ui, 21.0, 21.0, dl.vertices)
}

fn render_error_mark(ui: kui_ui::Ui&, color: kgpui::Hsla) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    pb.add_rounded_rect(1.0, 1.0, 11.0, 11.0, 6.0, 6.0);
    pb.move_to(kui_ui::point(6.5, 3.6));
    pb.line_to(kui_ui::point(6.5, 7.0));
    pb.move_to(kui_ui::point(6.5, 8.6));
    pb.line_to(kui_ui::point(6.5, 9.6));
    pb.stroke_into(dl, 1.0, color, true);
    kui_ui::canvas_el(ui, 13.0, 13.0, dl.vertices)
}

fn menu_row_height(act: const ActionMorphAction&) -> f32 {
    if act.description.len > 0 { 55.4 } else { 40.0 }
}

fn menu_row_top(am: const ActionMorph&, idx: i64) -> f32 {
    var y: f32 = 0.0;
    var i: i64 = 0;
    while i < idx && i < am.slots.len {
        y += menu_row_height(am.slots[i].action) + 2.0;
        i += 1;
    }
    y
}

fn btn_act(ui: const kui_ui::Ui&, eid: u64) -> bool {
    ui.was_clicked(eid) || (ui.is_focused(eid) && (ui.key_pressed_named("Return") || ui.key_pressed_named("Space")))
}

fn submit_active_compose(am: ActionMorph&, now: f64, ui: kui_ui::Ui&) -> bool {
    if am.pending_ticket != 0 || am.compose_idx < 0 || am.compose_idx >= am.slots.len { return false; }
    let raw = kui::text_value(am.slots[am.compose_idx].editor);
    let trimmed = trim_ws(raw);
    let comp = am.slots[am.compose_idx].action.composer;
    if trimmed.len == 0 {
        if comp.empty_hint.len > 0 { s96(am.problem, comp.empty_hint); }
        else { s96(am.problem, kui::tr(ui, "A title is required", "请输入内容")); }
        ui.set_focus(am.slots[am.compose_idx].editor.id, true);
        return false;
    }
    am.problem.resize(0);
    am.sequence += 1;
    let ticket = am.sequence;
    var sub = ActionMorphSubmit { ticket: ticket };
    s32(sub.action, am.slots[am.compose_idx].action.id);
    s256(sub.text, trimmed);
    if comp.choices.len > 0 {
        let ci = max(0, min(comp.choices.len - 1, am.slots[am.compose_idx].choice_idx));
        s32(sub.choice, comp.choices[ci].value);
    }
    am.last_submit = sub;
    am.submit_count += 1;
    am.pending_ticket = ticket;
    am.pending_action = am.compose_idx;
    am.pending_started_at = now;
    am.slots[am.compose_idx].editor.read_only = true;
    if !am.deferred_submit {
        let _ = complete(am, ticket, true, "", now, ui);
    }
    true
}

fn render(am: ActionMorph&, ui: kui_ui::Ui&) -> kui_ui::El {
    let skin = skin_new();
    let p = skin.paint;
    let radius = kui::surface_radius();
    let rm = is_reduced(ui);
    let now = kui_ui::now_secs();
    let rtl = ui.rtl || kui::ui_direction() == kui::UiDirection.Rtl;

    let id_str: const u8[:] = if am.id_str.len > 0 { am.id_str } else { "action-morph" };
    let sid = kui_ui::eid_hash(id_str);
    let surface_eid = kui_ui::eid_child(sid, "action-morph-surface");
    let trig_eid = kui_ui::eid_child(sid, "trigger");
    let mclose_eid = kui_ui::eid_child(sid, "menu-close");
    let back_eid = kui_ui::eid_child(sid, "back");
    let cclose_eid = kui_ui::eid_child(sid, "comp-close");
    let submit_eid = kui_ui::eid_child(sid, "submit");

    // Success confirmation 1.6s timer ALWAYS ticks even under reduced motion!
    let success_active = am.success.len > 0 && now < am.success_until;
    if am.success.len > 0 && !success_active {
        am.success.resize(0);
    } else if success_active {
        ui.request_animation_frame();
    }
    if am.pending_ticket != 0 {
        ui.request_animation_frame();
    }

    // Outside click closes when open and not saving
    if am.face != Face.Rest && am.pending_ticket == 0 && ui.mouse_down_outside(ui.bounds_of(surface_eid)) {
        am.problem.resize(0);
        set_face(am, Face.Rest, rm);
    }

    // Interactions per face
    if am.face == Face.Rest {
        if btn_act(ui, trig_eid) && am.slots.len > 0 {
            am.active_menu = 0;
            am.problem.resize(0);
            am.success.resize(0);
            set_face(am, Face.Menu, rm);
            ui.set_focus(kui_ui::eid_child(sid, str("m-", 0)), true);
        }
    } else if am.face == Face.Menu {
        if ui.key_pressed_named("Escape") || btn_act(ui, mclose_eid) {
            set_face(am, Face.Rest, rm);
            ui.set_focus(trig_eid, true);
        } else if am.slots.len > 0 {
            // Up/Down/Home/End roving in menu
            if ui.key_pressed_named("Down") {
                am.active_menu = (am.active_menu + 1) % am.slots.len;
                ui.set_focus(kui_ui::eid_child(sid, str("m-", am.active_menu)), true);
            } else if ui.key_pressed_named("Up") {
                am.active_menu = (am.active_menu + am.slots.len - 1) % am.slots.len;
                ui.set_focus(kui_ui::eid_child(sid, str("m-", am.active_menu)), true);
            } else if ui.key_pressed_named("Home") {
                am.active_menu = 0;
                ui.set_focus(kui_ui::eid_child(sid, "m-0"), true);
            } else if ui.key_pressed_named("End") {
                am.active_menu = am.slots.len - 1;
                ui.set_focus(kui_ui::eid_child(sid, str("m-", am.active_menu)), true);
            }
            // Click / Return / Space / action single-letter shortcut (ignoring modifiers)
            var pick_i: i64 = -1;
            var mi: i64 = 0;
            while mi < am.slots.len {
                let meid = kui_ui::eid_child(sid, str("m-", mi));
                if btn_act(ui, meid) { pick_i = mi; break; }
                let sc = am.slots[mi].action.shortcut;
                if sc.len == 1 {
                    var ev_i: i64 = 0;
                    while ev_i < ui.events.len {
                        let ev = ui.events[ev_i];
                        if ev.kind == kui_ui::UiEventKind.KeyDown && !ev.ctrl && !ev.meta && !ev.alt {
                            let kn = ui.event_key_name(ev);
                            if kn.len == 1 && ascii_lo(kn[0]) == ascii_lo(sc[0]) {
                                pick_i = mi;
                                break;
                            }
                        }
                        ev_i += 1;
                    }
                    if pick_i >= 0 { break; }
                }
                mi += 1;
            }
            if pick_i >= 0 {
                am.compose_idx = pick_i;
                am.active_menu = pick_i;
                am.problem.resize(0);
                set_face(am, Face.Compose, rm);
                ui.set_focus(am.slots[pick_i].editor.id, true);
            }
        }
    } else if am.face == Face.Compose && am.compose_idx >= 0 && am.compose_idx < am.slots.len {
        let busy = am.pending_ticket != 0;
        let cidx = am.compose_idx;
        let is_multi = am.slots[cidx].action.composer.multiline;
        am.slots[cidx].editor.read_only = busy;
        let ed_ev = kui::edit_input(am.slots[cidx].editor, ui, false, is_multi);
        if ed_ev == kui::EditEvent.Changed { am.problem.resize(0); }

        if !busy {
            if btn_act(ui, back_eid) {
                am.problem.resize(0);
                set_face(am, Face.Menu, rm);
                ui.set_focus(kui_ui::eid_child(sid, str("m-", cidx)), true);
            } else if btn_act(ui, cclose_eid) || ui.key_pressed_named("Escape") || ed_ev == kui::EditEvent.Cancelled {
                am.problem.resize(0);
                set_face(am, Face.Rest, rm);
                ui.set_focus(trig_eid, true);
            } else if btn_act(ui, submit_eid) || ed_ev == kui::EditEvent.Submitted {
                let _ = submit_active_compose(am, now, ui);
            }

            // RadioGroup choices click & keyboard nav (RTL-aware Left/Right, Up/Down, Home/End)
            let nch = am.slots[cidx].action.composer.choices.len;
            if nch > 0 {
                let key_next = if rtl { "Left" } else { "Right" };
                let key_prev = if rtl { "Right" } else { "Left" };
                var ci: i64 = 0;
                while ci < nch {
                    let ceid = kui_ui::eid_child(sid, str("ch-", ci));
                    if btn_act(ui, ceid) {
                        am.slots[cidx].choice_idx = ci;
                    }
                    if ui.is_focused(ceid) {
                        var nxt: i64 = -1;
                        if ui.key_pressed_named(key_next) || ui.key_pressed_named("Down") { nxt = (ci + 1) % nch; }
                        else if ui.key_pressed_named(key_prev) || ui.key_pressed_named("Up") { nxt = (ci + nch - 1) % nch; }
                        else if ui.key_pressed_named("Home") { nxt = 0; }
                        else if ui.key_pressed_named("End") { nxt = nch - 1; }
                        if nxt >= 0 {
                            am.slots[cidx].choice_idx = nxt;
                            ui.set_focus(kui_ui::eid_child(sid, str("ch-", nxt)), true);
                            break;
                        }
                    }
                    ci += 1;
                }
            }
        }
    }

    // Target morph dimensions
    let avail_w = max(REST, min(ui.viewport_w - 32.0, am.max_width));
    let menu_h = 38.0 + max(0.0, menu_row_top(am, am.slots.len) - 2.0) + 12.0;
    var comp_h: f32 = 180.0;
    if am.compose_idx >= 0 && am.compose_idx < am.slots.len {
        let comp = am.slots[am.compose_idx].action.composer;
        let fh: f32 = if comp.multiline { 88.0 } else { 42.4 };
        let ch: f32 = if comp.choices.len > 0 { if comp.choices_label.len > 0 { 58.8 + 12.0 } else { 36.0 + 12.0 } } else { 0.0 };
        comp_h = 96.0 + fh + ch + 12.0;
    }

    let tgt_w: f32 = match am.face { .Rest => REST, .Menu => min(256.0, avail_w), .Compose => avail_w };
    let tgt_h: f32 = match am.face { .Rest => REST, .Menu => menu_h, .Compose => comp_h };
    let tgt_r: f32 = if am.face == Face.Rest { REST * 0.5 } else { max(12.0, radius + 4.0) };
    let growing = am.face != Face.Rest;

    var anim_active = false;
    if !am.springs_init {
        am.springs_init = true;
        am.sp_w_from = tgt_w; am.sp_w_to = tgt_w;
        am.sp_h_from = tgt_h; am.sp_h_to = tgt_h;
        am.sp_r_from = tgt_r; am.sp_r_to = tgt_r;
    }
    let surf_w, wa = step_am_spring(am.sp_w_from, am.sp_w_to, am.sp_w_vel, am.sp_w_open, am.sp_w_clock, tgt_w, growing, rm);
    let surf_h, ha = step_am_spring(am.sp_h_from, am.sp_h_to, am.sp_h_vel, am.sp_h_open, am.sp_h_clock, tgt_h, growing, rm);
    let surf_r, ra = step_am_spring(am.sp_r_from, am.sp_r_to, am.sp_r_vel, am.sp_r_open, am.sp_r_clock, tgt_r, growing, rm);
    if wa || ha || ra { anim_active = true; }
    am.cur_w = max(REST, surf_w);
    am.cur_h = max(REST, surf_h);

    let f_age, f_act = am.face_clock.time(FACE_SECONDS, rm);
    if f_act { anim_active = true; }
    let in_blend = if f_act { kui_ui::ease(kui_ui::clamp01((f_age - 0.05) / 0.17)) } else { 1.0 };
    let in_dx = 22.0 * am.face_dir * (if rtl { -1.0 } else { 1.0 }) * (1.0 - in_blend);

    let st_age, st_act = am.status_clock.time(0.24, rm);
    if st_act { anim_active = true; }
    let check_prog = if st_act { kui_ui::ease(st_age / 0.24) } else { 1.0 };

    // Build face content
    var face_el = kui_ui::div(ui);
    if am.face == Face.Rest {
        var trig_aria: u8[>..] = [];
        trig_aria.append(am.label);
        if success_active {
            trig_aria.append(", ");
            trig_aria.append(am.success);
        }
        let icon_el = if success_active {
            render_check_mark(ui, check_prog, kgpui::white())
        } else {
            kui::glyph_icon(ui, kui::Glyph.Plus, 21.0, skin.inverse)
        };
        face_el = kui_ui::div(ui)
            .id_u64(trig_eid)
            .role(kgpui::Role.Button)
            .aria_label(trig_aria)
            .expanded(false)
            .tab_index(0)
            .size(REST)
            .flex_row().items_center().justify_center()
            .rounded_full().cursor_pointer().focus_ring(p.focus)
            .child(icon_el);
    } else if am.face == Face.Menu {
        var hovered_m: i64 = -1;
        var mi: i64 = 0;
        while mi < am.slots.len {
            if ui.is_hovered(kui_ui::eid_child(sid, str("m-", mi))) { hovered_m = mi; }
            mi += 1;
        }
        let hi_idx = if hovered_m >= 0 { hovered_m } else { max(0, min(max(0, am.slots.len - 1), am.active_menu)) };
        let hi_ty = menu_row_top(am, hi_idx);
        let hi_th = if hi_idx < am.slots.len { menu_row_height(am.slots[hi_idx].action) } else { 40.0 };
        if !am.hi_init {
            am.hi_init = true;
            am.hi_y.reset(hi_ty);
            am.hi_h.reset(hi_th);
        } else {
            am.hi_y.duration(hi_ty, 0.20, rm);
            am.hi_h.duration(hi_th, 0.20, rm);
        }
        let cur_hy, hya = am.hi_y.value(rm);
        let cur_hh, hha = am.hi_h.value(rm);
        if hya || hha { anim_active = true; }

        var list_el = kui_ui::div(ui).role(kgpui::Role.Menu).aria_label(am.label).relative().w_full().flex_col().gap(2.0);
        if am.slots.len > 0 {
            list_el = list_el.child(
                kui_ui::div(ui).absolute().left(0.0).right(0.0).top(cur_hy).h(cur_hh)
                    .rounded(radius).bg(skin.hover)
            );
        }
        mi = 0;
        while mi < am.slots.len {
            let act = am.slots[mi].action;
            let meid = kui_ui::eid_child(sid, str("m-", mi));
            let row_h = menu_row_height(act);
            let stag = if rm || !f_act { 1.0 } else { kui_ui::ease(kui_ui::clamp01((f_age - min(mi, 5) * 0.028) / 0.14)) };
            var m_aria: u8[>..] = [];
            m_aria.append(act.label);
            if act.description.len > 0 { m_aria.append(" "); m_aria.append(act.description); }
            var row = kui_ui::div(ui)
                .id_u64(meid).role(kgpui::Role.MenuItem).aria_label(m_aria)
                .tab_index(if am.active_menu == mi { 0 } else { -1 })
                .relative().top((1.0 - stag) * 5.0).opacity(stag)
                .w_full().h(row_h).px_pad(12.0).rounded(radius)
                .flex_row().items_center().gap(12.0).cursor_pointer().focus_ring(p.focus)
                .child(
                    kui_ui::div(ui).size(20.0).flex_none().flex_row().items_center().justify_center()
                        .child(kui::glyph_icon(ui, act.icon, 18.0, p.ink))
                )
                .child(
                    kui_ui::div(ui).flex_1().min_w(0.0).flex_col().gap(1.0)
                        .child(kui_ui::text_el(ui, act.label).text_size(14.0).line_height(19.6).text_color(p.ink).truncate())
                        .when(act.description.len > 0) {
                            it.child(kui_ui::text_el(ui, act.description).text_size(12.0).line_height(16.8).text_color(p.secondary).truncate())
                        }
                );
            if act.shortcut.len > 0 {
                row = row.child(
                    kui_ui::div(ui).flex_none().h(22.0).min_w(22.0).px_pad(5.0).rounded(6.0)
                        .bg(p.ink.opacity(0.06)).flex_row().items_center().justify_center()
                        .child(kui_ui::text_el(ui, act.shortcut).text_size(11.0).text_color(p.secondary).whitespace_nowrap())
                );
            }
            list_el = list_el.child(row);
            mi += 1;
        }

        face_el = kui_ui::div(ui).w_full().p(PAD_PX).flex_col().gap(4.0)
            .relative().left(in_dx).opacity(in_blend)
            .child(
                kui_ui::div(ui).w_full().h(32.0).pl(10.0).pr(2.0).flex_row().items_center().justify_between()
                    .child(kui_ui::text_el(ui, am.label).text_size(12.5).font_medium().text_color(p.secondary))
                    .child(
                        kui_ui::div(ui).id_u64(mclose_eid).role(kgpui::Role.Button).aria_label(kui::tr(ui, "Close", "关闭")).tab_index(0)
                            .size(28.0).rounded(radius).hover_bg(skin.hover).focus_ring(p.focus)
                            .flex_row().items_center().justify_center().cursor_pointer()
                            .child(kui::glyph_icon(ui, kui::Glyph.Close, 14.0, p.secondary))
                    )
            )
            .child(list_el);
    } else if am.compose_idx >= 0 && am.compose_idx < am.slots.len {
        let busy = am.pending_ticket != 0;
        let act = am.slots[am.compose_idx].action;
        let comp = act.composer;
        let fh: f32 = if comp.multiline { 88.0 } else { 42.4 };
        let field_bdr = if am.problem.len > 0 { p.danger } else if ui.is_focused(am.slots[am.compose_idx].editor.id) { p.ink.opacity(0.45) } else { p.line };

        let editor_box = kui_ui::div(ui)
            .id_u64(am.slots[am.compose_idx].editor.id)
            .role(kgpui::Role.TextInput)
            .aria_label(comp.placeholder)
            .tab_index(if busy { -1 } else { 0 })
            .w_full().h(fh).px_pad(12.0).py_pad(if comp.multiline { 10.0 } else { 8.0 })
            .rounded(radius).bg(skin.field).border_1().border_color(field_bdr)
            .overflow_y_scroll().cursor_text().focus_ring(p.focus)
            .child(kui::input_line(ui, am.slots[am.compose_idx].editor, comp.placeholder, 16.0, 22.4, p.ink, p.faint, p.accent.for_mode(kui::theme_global().mode).opacity(0.24)));

        var comp_el = kui_ui::div(ui).w_full().p(12.0).flex_col().gap(12.0)
            .relative().left(in_dx).opacity(in_blend)
            .child(
                kui_ui::div(ui).w_full().h(36.0).flex_row().items_center().justify_between().gap(6.0)
                    .child(
                        kui_ui::div(ui).flex_row().items_center().gap(6.0).flex_1().min_w(0.0)
                            .child(
                                kui_ui::div(ui).id_u64(back_eid).role(kgpui::Role.Button).aria_label(kui::tr(ui, "Back", "返回")).tab_index(0)
                                    .size(30.0).rounded(radius).hover_bg(skin.hover).focus_ring(p.focus)
                                    .flex_row().items_center().justify_center().cursor_pointer().flex_none()
                                    .child(render_back_arrow(ui, p.secondary))
                            )
                            .child(kui_ui::text_el(ui, comp.title).pl(2.0).text_size(14.5).font_medium().text_color(p.ink).truncate())
                    )
                    .child(
                        kui_ui::div(ui).id_u64(cclose_eid).role(kgpui::Role.Button).aria_label(kui::tr(ui, "Close", "关闭")).tab_index(0)
                            .size(30.0).rounded(radius).hover_bg(skin.hover).focus_ring(p.focus)
                            .flex_row().items_center().justify_center().cursor_pointer().flex_none()
                            .child(kui::glyph_icon(ui, kui::Glyph.Close, 14.0, p.secondary))
                    )
            )
            .child(editor_box);

        if comp.choices.len > 0 {
            let ch_h: f32 = if comp.choices_label.len > 0 { 58.8 } else { 36.0 };
            var rail = kui_ui::div(ui).role(kgpui::Role.RadioGroup).w_full().h(36.0).p(3.0)
                .rounded(radius).bg(skin.field).flex_row().items_center();
            var ci: i64 = 0;
            while ci < comp.choices.len {
                let chosen = am.slots[am.compose_idx].choice_idx == ci;
                let ceid = kui_ui::eid_child(sid, str("ch-", ci));
                rail = rail.child(
                    kui_ui::div(ui).id_u64(ceid).role(kgpui::Role.RadioButton).aria_label(comp.choices[ci].label)
                        .checked(chosen).tab_index(if chosen && !busy { 0 } else { -1 })
                        .flex_1().min_w(0.0).h(30.0).px_pad(6.0).rounded(max(4.0, radius - 2.0))
                        .bg(if chosen { skin.surface } else { kgpui::transparent_black() })
                        .flex_row().items_center().justify_center().cursor_pointer().focus_ring(p.focus)
                        .child(kui_ui::text_el(ui, comp.choices[ci].label).text_size(12.5).text_color(if chosen { p.ink } else { p.secondary }).truncate())
                );
                ci += 1;
            }
            var ch_wrap = kui_ui::div(ui).w_full().h(ch_h).px_pad(2.0).flex_col().gap(6.0);
            if comp.choices_label.len > 0 {
                ch_wrap = ch_wrap.child(kui_ui::text_el(ui, comp.choices_label).text_size(12.0).text_color(p.secondary));
            }
            comp_el = comp_el.child(ch_wrap.child(rail));
        }

        // Footer: error slot + fixed-width submit button (with ⌘/Ctrl hint on multiline, Saving spinner)
        let keys_w: f32 = if comp.multiline { 28.0 } else { 16.0 };
        let sub_w = max(90.0, ceil(kui_ui::measure_text_width(comp.submit_label, 14.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Medium)) + 36.0 + keys_w);
        let sp_period: f32 = if rm { 2.2 } else { 0.84 };
        var sub_btn = kui_ui::div(ui).id_u64(submit_eid)
            .role(if busy { kgpui::Role.Status } else { kgpui::Role.Button })
            .aria_label(if busy { kui::tr(ui, "Saving", "保存中") } else { comp.submit_label })
            .busy(busy).tab_index(if busy { -1 } else { 0 })
            .w(sub_w).h(36.0).rounded(radius)
            .bg(skin.primary).opacity(if busy { 0.74 } else { 1.0 })
            .flex_row().items_center().justify_center().gap(5.0)
            .cursor(if busy { kgpui::CursorStyle.Arrow } else { kgpui::CursorStyle.PointingHand })
            .focus_ring(p.focus).flex_none();
        if busy {
            sub_btn = sub_btn
                .child(kui::glyph_spinner(ui, 14.0, ((now as f32) / sp_period), skin.inverse))
                .child(kui_ui::text_el(ui, kui::tr(ui, "Saving", "保存中")).text_size(14.0).font_medium().text_color(skin.inverse).whitespace_nowrap());
        } else {
            sub_btn = sub_btn
                .child(kui_ui::text_el(ui, comp.submit_label).text_size(14.0).font_medium().text_color(skin.inverse).whitespace_nowrap());
            if comp.multiline {
                sub_btn = sub_btn.child(kui_ui::text_el(ui, "⌘").text_size(12.0).text_color(skin.inverse.opacity(0.72)).whitespace_nowrap());
            }
            sub_btn = sub_btn.child(render_return_key(ui, skin.inverse.opacity(0.78)));
        }

        var err_slot = kui_ui::div(ui).flex_1().min_w(0.0).flex_row().items_center().gap(5.0);
        if am.problem.len > 0 {
            err_slot = err_slot
                .child(render_error_mark(ui, p.danger))
                .child(kui_ui::text_el(ui, am.problem).text_size(12.0).text_color(p.danger).truncate());
        }

        comp_el = comp_el.child(
            kui_ui::div(ui).w_full().h(36.0).flex_row().items_center().justify_between().gap(8.0)
                .child(err_slot)
                .child(sub_btn)
        );
        face_el = comp_el;
    }

    if anim_active { ui.request_animation_frame(); }

    let surf_bg = if am.face == Face.Rest {
        if success_active { p.success } else { skin.primary }
    } else {
        skin.surface
    };
    let outer_sh = kui_ui::box_shadow(kgpui::black().opacity(0.25), kui_ui::point(0.0, 12.0), 30.0, -5.0);
    let inset_sh = kui_ui::box_shadow(p.ink.opacity(if am.face == Face.Rest { 0.04 } else { 0.07 }), kui_ui::point(0.0, 0.0), 0.0, 1.0, true);
    let anchor_left = (am.corner == ActionMorphCorner.Start) != rtl;

    var surface = kui_ui::div(ui)
        .id_u64(surface_eid)
        .absolute().bottom(0.0)
        .w(am.cur_w).h(am.cur_h)
        .rounded(surf_r).bg(surf_bg).shadow(outer_sh).shadow(inset_sh).overflow_hidden()
        .child(face_el);
    if anchor_left { surface = surface.left(0.0); } else { surface = surface.right(0.0); }

    let status_el = kui_ui::div(ui).id("action-morph-status").role(kgpui::Role.Status)
        .aria_label(am.announcement).w(0.0).h(0.0).overflow_hidden();

    kui_ui::div(ui).id_u64(sid).relative().size(REST).flex_none()
        .child(surface)
        .child(status_el)
}

// ---------------------------------------------------------------------------
// Story Demo (exact port of apps/story/src/extra_story/action_morph.rs)
// ---------------------------------------------------------------------------

struct DemoEntry {
    kind: i64 = 0, // 0=Task, 1=Note, 2=Reminder
    text: u8[..96] = [],
    time: u8[..32] = [],
    done: bool = false,
}

struct DemoState {
    initialized: bool = false,
    am: ActionMorph = ActionMorph {},
    entries: DemoEntry[..32] = [],
    fail_mode: bool = false,
    last_handled_ticket: i64 = 0,
}

var preview_demos: DemoState[24] = [DemoState {}; 24];

fn make_entry(kind: i64, text: const u8[:], time: const u8[:], done: bool) -> DemoEntry {
    var item = DemoEntry { kind: kind, done: done };
    s96(item.text, text);
    s32(item.time, time);
    item
}

fn build_demo_state(ui: const kui_ui::Ui&) -> DemoState {
    var task_c = ActionMorphComposer { multiline: false, default_choice: 0 };
    s48(task_c.title, kui::tr(ui, "New task", "新任务"));
    s64(task_c.placeholder, kui::tr(ui, "What needs doing?", "需要做什么？"));
    s32(task_c.submit_label, kui::tr(ui, "Add task", "添加任务"));
    s48(task_c.success_label, kui::tr(ui, "Task added", "任务已添加"));
    s64(task_c.empty_hint, kui::tr(ui, "Give the task a title", "请填写任务标题"));
    s32(task_c.choices_label, kui::tr(ui, "Due", "到期时间"));
    task_c.choices.push(make_choice("today", kui::tr(ui, "Today", "今天")));
    task_c.choices.push(make_choice("tomorrow", kui::tr(ui, "Tomorrow", "明天")));
    task_c.choices.push(make_choice("next-week", kui::tr(ui, "Next week", "下周")));

    var note_c = ActionMorphComposer { multiline: true, default_choice: 0 };
    s48(note_c.title, kui::tr(ui, "New note", "新便笺"));
    s64(note_c.placeholder, kui::tr(ui, "Write it down", "写下你的想法"));
    s32(note_c.submit_label, kui::tr(ui, "Save note", "保存便笺"));
    s48(note_c.success_label, kui::tr(ui, "Note saved", "便笺已保存"));
    s64(note_c.empty_hint, kui::tr(ui, "Write a note first", "请先写下便笺内容"));

    var rem_c = ActionMorphComposer { multiline: false, default_choice: 0 };
    s48(rem_c.title, kui::tr(ui, "New reminder", "新提醒"));
    s64(rem_c.placeholder, kui::tr(ui, "What should we remind you?", "需要提醒你什么？"));
    s32(rem_c.submit_label, kui::tr(ui, "Set reminder", "设置提醒"));
    s48(rem_c.success_label, kui::tr(ui, "Reminder set", "提醒已设置"));
    s64(rem_c.empty_hint, kui::tr(ui, "Add a reminder first", "请先填写提醒内容"));
    s32(rem_c.choices_label, kui::tr(ui, "When", "时间"));
    rem_c.choices.push(make_choice("in-one-hour", kui::tr(ui, "In 1 hour", "1 小时后")));
    rem_c.choices.push(make_choice("five", "5:00 PM"));
    rem_c.choices.push(make_choice("tomorrow", kui::tr(ui, "Tomorrow", "明天")));

    var acts: ActionMorphAction[3] = [ActionMorphAction {}, ActionMorphAction {}, ActionMorphAction {}];
    s32(acts[0].id, "task"); s48(acts[0].label, kui::tr(ui, "Task", "任务"));
    s64(acts[0].description, kui::tr(ui, "Add to your list", "添加到待办清单"));
    acts[0].icon = kui::Glyph.Check; s8(acts[0].shortcut, "T"); acts[0].composer = task_c;

    s32(acts[1].id, "note"); s48(acts[1].label, kui::tr(ui, "Note", "便笺"));
    s64(acts[1].description, kui::tr(ui, "Private to you", "仅自己可见"));
    acts[1].icon = kui::Glyph.FileText; s8(acts[1].shortcut, "N"); acts[1].composer = note_c;

    s32(acts[2].id, "reminder"); s48(acts[2].label, kui::tr(ui, "Reminder", "提醒"));
    s64(acts[2].description, kui::tr(ui, "Ping me later", "稍后提醒我"));
    acts[2].icon = kui::Glyph.Clock; s8(acts[2].shortcut, "R"); acts[2].composer = rem_c;

    var st = DemoState {
        initialized: true,
        am: new_action_morph("demo-action-morph", acts),
    };
    st.am.deferred_submit = true;
    s48(st.am.label, kui::tr(ui, "Create", "新建"));
    st.entries.resize(4, DemoEntry {});
    st.entries[0] = make_entry(0, kui::tr(ui, "Review launch notes", "审阅发布说明"), kui::tr(ui, "Today", "今天"), false);
    st.entries[1] = make_entry(2, kui::tr(ui, "Check in with design", "与设计团队对齐"), "3:30 PM", false);
    st.entries[2] = make_entry(1, kui::tr(ui, "Keep onboarding copy brief", "引导文案尽量简洁"), kui::tr(ui, "Note", "便笺"), false);
    st.entries[3] = make_entry(0, kui::tr(ui, "Send weekly summary", "发送每周总结"), kui::tr(ui, "Done", "已完成"), true);
    st
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let st .= preview_demos[ui.preview_slot];
    if kui_ui::begin_demo(ui, "demo:action_morph:session", true) || !st.initialized {
        st = build_demo_state(ui);
    }

    let p = kui::paint_get();
    let radius = kui::surface_radius();
    let now = kui_ui::now_secs();
    let ok_eid = kui_ui::eid_hash("am-mode-ok");
    let fail_eid = kui_ui::eid_hash("am-mode-fail");
    if ui.was_clicked(ok_eid) { st.fail_mode = false; }
    if ui.was_clicked(fail_eid) { st.fail_mode = true; }

    // Settle simulated async save after 0.58s (always ticks even in reduced motion!)
    if st.am.pending_ticket != 0 && (now - st.am.pending_started_at) >= DEMO_SAVE_DELAY {
        let tk = st.am.pending_ticket;
        if st.fail_mode {
            let _ = complete(st.am, tk, false, kui::tr(ui, "Could not save. Try again.", "保存失败，请重试。"), now, ui);
        } else {
            let sub = st.am.last_submit;
            let k_id: i64 = if sub.action == "note" { 1 } else if sub.action == "reminder" { 2 } else { 0 };
            let t_lbl: const u8[:] = if sub.choice.len > 0 { sub.choice } else { kui::tr(ui, "Just now", "刚刚") };
            let new_e = make_entry(k_id, sub.text, t_lbl, false);
            let new_n = min(st.entries.len + 1, 32);
            var next_list: DemoEntry[..32] = [];
            next_list.resize(new_n, DemoEntry {});
            next_list[0] = new_e;
            var ei: i64 = 0;
            while ei < new_n - 1 { next_list[ei + 1] = st.entries[ei]; ei += 1; }
            st.entries.resize(new_n, DemoEntry {});
            var ci: i64 = 0;
            while ci < new_n { st.entries[ci] = next_list[ci]; ci += 1; }
            let _ = complete(st.am, tk, true, "", now, ui);
        }
    }

    let morph_el = render(st.am, ui);

    var list_el = kui_ui::div(ui).id("action-morph-list").w_full().h(305.0).overflow_y_scroll().flex_col();
    var ei: i64 = 0;
    while ei < st.entries.len {
        let item = st.entries[ei];
        let row_eid = kui_ui::eid_hash(str("am-entry-", ei));
        if item.kind == 0 && ui.was_clicked(row_eid) {
            st.entries[ei].done = !st.entries[ei].done;
        }
        let icon_g = if item.kind == 0 { kui::Glyph.Check } else if item.kind == 1 { kui::Glyph.FileText } else { kui::Glyph.Clock };
        list_el = list_el.child(
            kui_ui::div(ui).id_u64(row_eid).w_full().h(48.0).px_pad(16.0)
                .border_t_1().border_color(p.line).flex_row().items_center().justify_between().gap(10.0)
                .when(item.kind == 0) { it.cursor_pointer().hover_bg(p.hover) }
                .child(
                    kui_ui::div(ui).flex_1().min_w(0.0).flex_row().items_center().gap(10.0)
                        .child(kui::glyph_icon(ui, icon_g, 20.0, if item.done { p.success } else { p.secondary }))
                        .child(kui_ui::text_el(ui, item.text).text_size(14.0).text_color(if item.done { p.faint } else { p.ink }).truncate())
                )
                .child(kui_ui::text_el(ui, item.time).text_size(12.0).text_color(p.faint).whitespace_nowrap())
        );
        ei += 1;
    }

    let count_str = if is_zh(ui) { str(st.entries.len, " 项") } else { str(st.entries.len, " items") };
    let board = kui_ui::div(ui).relative().w_full().max_w(488.0).h(460.0)
        .rounded(radius).bg(p.panel).border_1().border_color(p.line).overflow_hidden().flex_col()
        .child(
            kui_ui::div(ui).w_full().h(56.0).px_pad(18.0).flex_row().items_center().justify_between()
                .child(kui_ui::text_el(ui, kui::tr(ui, "Today", "今天")).text_size(26.0).font_semibold().text_color(p.ink))
                .child(kui_ui::text_el(ui, count_str).text_size(14.0).text_color(p.faint))
        )
        .child(list_el)
        .child(
            kui_ui::div(ui).absolute().bottom(16.0).right(16.0).child(morph_el)
        );

    let controls = kui_ui::div(ui).h(42.0).flex_row().items_center().justify_center().gap(6.0)
        .child(
            kui_ui::div(ui).id_u64(ok_eid).role(kgpui::Role.Button).tab_index(0)
                .h(34.0).px_pad(12.0).rounded(radius).bg(if !st.fail_mode { p.hover } else { kgpui::transparent_black() })
                .hover_bg(p.hover).flex_row().items_center().cursor_pointer()
                .child(kui_ui::text_el(ui, kui::tr(ui, "Saving works", "保存成功")).text_size(14.0).text_color(p.ink).whitespace_nowrap())
        )
        .child(
            kui_ui::div(ui).id_u64(fail_eid).role(kgpui::Role.Button).tab_index(0)
                .h(34.0).px_pad(12.0).rounded(radius).bg(if st.fail_mode { p.hover } else { kgpui::transparent_black() })
                .hover_bg(p.hover).flex_row().items_center().cursor_pointer()
                .child(kui_ui::text_el(ui, kui::tr(ui, "Saving fails", "保存失败")).text_size(14.0).text_color(p.ink).whitespace_nowrap())
        );

    kui_ui::div(ui).w_full().py_pad(40.0).px_pad(16.0).flex_col().items_center().gap(16.0)
        .child(board)
        .child(controls)
}
