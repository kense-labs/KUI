// Switch — Labelled setting with a spring-driven capsule thumb.
// Exact 1:1 port of KUI registry/src/components/switch.rs & DESIGN.md capsule exception:
//   - 42x24px track uses `radius.full` (clamped to 12px ends)
//   - 18px circular thumb stretches while pressed and travels across 18px over 0.30s Slide.

namespace kui_switch;

import std;
import math;
import engine.color;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;

let THUMB: f32 = 18.0;
let TRAVEL: f32 = 18.0;
let FADE: f32 = 0.24;

struct Switch {
    id_str: const u8[:],
    label_str: const u8[:],
    track_radius: f32 = -1.0, // < 0 uses Theme.tokens.radius.full (9999px -> 12px capsule)
    is_disabled: bool = false,
    checked: bool = false,
    position: kui_ui::Slide = kui_ui::Slide {},
    stretch: kui_ui::Slide = kui_ui::Slide {},
    hover: kui_ui::Slide = kui_ui::Slide {},
    fade: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    external: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    fade_from: f32 = 0.0,
    external_pulse_pending: bool = false,
    toggle_pending: bool = false,
}

fn new(id: const u8[:], label: const u8[:] = "", initial_checked: bool = false) -> Switch {
    let v: f32 = if initial_checked { 1.0 } else { 0.0 };
    Switch {
        id_str: id,
        label_str: label,
        track_radius: -1.0,
        is_disabled: false,
        checked: initial_checked,
        position: kui_ui::slide_new(v),
        stretch: kui_ui::slide_snappy(0.0),
        hover: kui_ui::slide_snappy(0.0),
        fade: kui_ui::phase_clock_new(),
        external: kui_ui::phase_clock_new(),
        fade_from: v,
        external_pulse_pending: false,
        toggle_pending: false,
    }
}

fn with_checked(s: Switch, checked: bool) -> Switch {
    let v: f32 = if checked { 1.0 } else { 0.0 };
    Switch {
        checked: checked,
        position: kui_ui::slide_new(v),
        fade_from: v,
        fade: kui_ui::phase_clock_new(),
        external: kui_ui::phase_clock_new(),
        external_pulse_pending: false,
        toggle_pending: false,
        ..s
    }
}

fn with_disabled(s: Switch, d: bool) -> Switch {
    Switch { is_disabled: d, ..s }
}

fn with_track_radius(s: Switch, r: f32) -> Switch {
    Switch { track_radius: r, ..s }
}

fn is_checked(s: const Switch&) -> bool { s.checked }

fn tint_at(s: const Switch&, elapsed: f32) -> f32 {
    let end: f32 = if s.checked { 1.0 } else { 0.0 };
    s.fade_from + (end - s.fade_from) * kui_ui::standard_ease(elapsed / FADE)
}

fn toggle(s: Switch&, next: bool) {
    if s.checked == next { return; }
    let rm = kui::disabled_motion();
    s.fade_from = s.tint_at(s.fade.age(rm));
    s.checked = next;
    s.position.duration(if next { 1.0 } else { 0.0 }, 0.30, rm);
    s.fade.restart(rm);
    s.toggle_pending = true;
    s.external_pulse_pending = false;
}

fn toggle(s: Switch&) {
    s.toggle(!s.checked);
}

fn set_checked(s: Switch&, next: bool) {
    if s.checked != next {
        s.toggle(next);
        s.external.restart(kui::disabled_motion());
        s.external_pulse_pending = true;
        s.toggle_pending = false;
    }
}

fn is_std_activate_key(name: const u8[:]) -> bool {
    name == "Space" || name == " " || name == "Return" || name == "Enter"
}

fn is_lc_activate_key(name: const u8[:]) -> bool {
    name == "space" || name == "enter"
}

fn is_activate_key(name: const u8[:]) -> bool {
    is_std_activate_key(name) || is_lc_activate_key(name)
}

// Render Switch. Returns (El, changed: bool).
// Persists all spring Slides & PhaseClocks inside `ui.state_of(eid)` so both retained structs
// and stateless demos animate smoothly at 60fps across frames and settle cleanly to idle.
fn render(s: Switch&, ui: kui_ui::Ui&) -> kui_ui::El, bool {
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let eid = kui_ui::eid_hash(s.id_str);
    var changed = false;

    let is_hov = !s.is_disabled && ui.is_hovered(eid);
    var clicked = !s.is_disabled && ui.was_clicked(eid);
    if !clicked && !s.is_disabled && ui.is_focused(eid) {
        for ev in ui.events {
            if ev.kind == kui_ui::UiEventKind.KeyDown && !ev.ctrl && !ev.alt && !ev.meta
                && is_lc_activate_key(ui.event_key_name(ev)) {
                clicked = true;
                break;
            }
        }
    }

    var pos: f32 = if s.checked { 1.0 } else { 0.0 };
    var str_v: f32 = 0.0;
    var hov: f32 = 0.0;
    var tint: f32 = pos;
    var ext_t: f32 = 0.34;
    var needs_anim = false;

    {
        let st .= ui.state_of(eid);
        if !st.initialized {
            st.initialized = true;
            st.hover_slide = kui_ui::slide_snappy(0.0);
            st.press_slide = kui_ui::slide_snappy(0.0);
            st.int_val = 0;
            let init_v: f32 = if s.checked { 1.0 } else { 0.0 };
            st.bool_val = s.checked;
            if s.external_pulse_pending || s.toggle_pending {
                if rm {
                    st.primary_slide.reset(init_v);
                    st.float_val = init_v;
                    st.clock.stop();
                    st.clock2.stop();
                } else {
                    st.primary_slide = s.position;
                    st.float_val = s.fade_from;
                    st.clock = s.fade;
                    if s.external_pulse_pending { st.clock2 = s.external; }
                    else { st.clock2.stop(); }
                }
            } else {
                st.primary_slide.reset(init_v);
                st.float_val = init_v;
                st.clock.stop();
                st.clock2.stop();
            }
            s.external_pulse_pending = false;
            s.toggle_pending = false;
        } else if s.external_pulse_pending || s.toggle_pending {
            let target_v: f32 = if s.checked { 1.0 } else { 0.0 };
            st.bool_val = s.checked;
            if rm {
                st.primary_slide.reset(target_v);
                st.float_val = target_v;
                st.clock.stop();
                if s.external_pulse_pending { st.clock2.stop(); }
            } else {
                st.primary_slide = s.position;
                st.float_val = s.fade_from;
                st.clock = s.fade;
                if s.external_pulse_pending { st.clock2 = s.external; }
            }
            s.external_pulse_pending = false;
            s.toggle_pending = false;
        } else if s.checked != st.bool_val {
            // Stateless caller updated checked state externally.
            let cur_fade_age = st.clock.age(rm);
            let old_end: f32 = if st.bool_val { 1.0 } else { 0.0 };
            st.float_val = st.float_val + (old_end - st.float_val) * kui_ui::standard_ease(cur_fade_age / FADE);
            st.bool_val = s.checked;
            st.primary_slide.duration(if s.checked { 1.0 } else { 0.0 }, 0.30, rm);
            st.clock.restart(rm);
            if !clicked { st.clock2.restart(rm); }
        }

        if clicked {
            let next = !st.bool_val;
            let cur_fade_age = st.clock.age(rm);
            let old_end: f32 = if st.bool_val { 1.0 } else { 0.0 };
            st.float_val = st.float_val + (old_end - st.float_val) * kui_ui::standard_ease(cur_fade_age / FADE);
            st.bool_val = next;
            st.primary_slide.duration(if next { 1.0 } else { 0.0 }, 0.30, rm);
            st.clock.restart(rm);
            changed = true;
        }

        // Track held keyboard Space/Return/Enter alongside pointer hold while focused.
        var kb_mode: i64 = 0;
        if !s.is_disabled && ui.is_focused(eid) {
            if st.int_val == 2 {
                kb_mode = 2;
            } else if ui.key_press_eid == eid {
                kb_mode = 1;
            }
            for ev in ui.events {
                if ev.kind == kui_ui::UiEventKind.KeyDown && !ev.ctrl && !ev.alt && !ev.meta {
                    let kname = ui.event_key_name(ev);
                    if is_std_activate_key(kname) { kb_mode = 1; }
                    else if is_lc_activate_key(kname) { kb_mode = 2; }
                } else if ev.kind == kui_ui::UiEventKind.KeyUp {
                    let kname = ui.event_key_name(ev);
                    if kname.len == 0 || is_activate_key(kname) { kb_mode = 0; }
                } else if ev.kind == kui_ui::UiEventKind.MouseDown {
                    kb_mode = 0;
                }
            }
        }
        st.int_val = kb_mode;
        let is_prs = !s.is_disabled && (ui.control_pressed(eid) || kb_mode != 0);

        st.hover_slide.duration(if is_hov { 1.0 } else { 0.0 }, 0.16, rm);
        st.press_slide.set(if is_prs { 1.0 } else { 0.0 }, rm);

        let pos_raw, a1 = st.primary_slide.value(rm);
        let str_raw, a2 = st.press_slide.value(rm);
        let hov_raw, a3 = st.hover_slide.value(rm);
        let fade_t, a4 = st.clock.time(FADE, rm);
        let ext_raw, a5 = st.clock2.time(0.34, rm);
        needs_anim = a1 || a2 || a3 || a4 || a5;

        pos = kui_ui::clamp01(pos_raw);
        str_v = kui_ui::clamp01(str_raw);
        hov = kui_ui::clamp01(hov_raw);
        let end_v: f32 = if st.bool_val { 1.0 } else { 0.0 };
        tint = st.float_val + (end_v - st.float_val) * kui_ui::standard_ease(fade_t / FADE);
        ext_t = ext_raw;

        s.checked = st.bool_val;
        s.position = st.primary_slide;
        s.stretch = st.press_slide;
        s.hover = st.hover_slide;
        s.fade = st.clock;
        s.external = st.clock2;
        s.fade_from = st.float_val;
    }
    if needs_anim { ui.request_animation_frame(); }

    let extra: f32 = if rm { 0.0 } else { 5.0 * str_v };

    let p = kui::paint_get();
    let track_color = p.hover.blend(p.ink.opacity(0.08 * hov)).blend(p.bright.opacity(tint));
    let thumb_color = kui::paint_for_mode(kui::ThemeMode.Light).panel.blend(p.inverse.opacity(tint));
    let phase = ext_t / 0.34;
    let pulse: f32 = if rm || phase >= 1.0 { 1.0 } else { 1.0 + 0.16 * max(0.0, sin(PI * phase)) };

    let rad = if s.track_radius >= 0.0 { s.track_radius } else { kui::theme_global().tokens.radius.full };
    let thumb = kui_ui::div(ui)
        .absolute()
        .left(3.0 + pos * (TRAVEL - extra) - THUMB * (pulse - 1.0) * 0.5)
        .top(3.0)
        .w(THUMB * pulse + extra)
        .h(THUMB)
        .rounded_full()
        .bg(thumb_color)
        .shadow_sm();

    let track = kui_ui::div(ui)
        .relative()
        .flex_none()
        .w(42.0)
        .h(24.0)
        .rounded(rad)
        .bg(track_color)
        .child(thumb);

    let aria = if s.label_str.len > 0 { s.label_str } else { s.id_str };
    var el = kui::face(ui, s.id_str, aria, 44.0, kui::surface_radius(), kui::Tone.Clear)
        .id_u64(eid)
        .role(kgpui::Role.Switch)
        .checked(s.checked)
        .disabled(s.is_disabled)
        .relative()
        .justify_start()
        .gap(12.0)
        .child(track);

    if s.is_disabled {
        el = el.tab_index(-1).cursor(kgpui::CursorStyle.Arrow).opacity(0.50);
    }

    if s.label_str.len > 0 {
        el = el.child(
            kui_ui::text_el(ui, s.label_str)
                .text_size(14.0)
                .line_height(19.6)
                .font_medium()
                .text_color(p.ink)
                .whitespace_nowrap()
        );
    }
    return el, changed;
}


fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let sid = kui_ui::eid_hash("demo:switch");
    var init_checked = true;
    {
        let st .= ui.state_of(sid);
        if !st.initialized {
            st.initialized = true;
            st.bool_val = true;
        }
        init_checked = st.bool_val;
    }
    let label: const u8[:] = if zh { "每周摘要" } else { "Weekly digest" };
    var s = new("digest", label, init_checked);
    let el, _ = s.render(ui);
    {
        let st2 .= ui.state_of(sid);
        st2.bool_val = s.checked;
    }
    kui_ui::div(ui).flex_col().items_center().min_w_0().pb(34.0).child(el)
}
