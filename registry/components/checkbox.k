// Checkbox — A tri-state checkbox with a persistent input label, shared form_chrome vector stroke,
// and full ARIA tri-state (`kgpui::Toggled.Mixed`) semantics.
// Exact 1:1 pure-K port of KUI registry/src/components/checkbox.rs,
// primitives/form_chrome.rs, and apps/story/src/family_story/forms.rs.

namespace kui_checkbox;

import std;
import engine.color;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.form_chrome;

enum CheckValue {
    Off,
    On,
    Mixed,
}

struct Checkbox {
    id_str: const u8[:],
    label_str: const u8[:],
    description_str: const u8[:] = "",
    val: CheckValue = CheckValue.Off,
    is_disabled: bool = false,
}

fn new(id: const u8[:], label: const u8[:], v: CheckValue) -> Checkbox {
    Checkbox {
        id_str: id,
        label_str: label,
        description_str: "",
        val: v,
        is_disabled: false,
    }
}

fn new(id: const u8[:], label: const u8[:], checked: bool = false) -> Checkbox {
    new(id, label, if checked { CheckValue.On } else { CheckValue.Off })
}

fn new_tri(id: const u8[:], label: const u8[:], v: CheckValue) -> Checkbox {
    new(id, label, v)
}

fn with_description(cb: Checkbox, desc: const u8[:]) -> Checkbox {
    Checkbox { description_str: desc, ..cb }
}

fn with_disabled(cb: Checkbox, d: bool) -> Checkbox {
    Checkbox { is_disabled: d, ..cb }
}

fn value(cb: const Checkbox&) -> CheckValue {
    cb.val
}

fn set_value(cb: Checkbox&, v: CheckValue) {
    cb.val = v;
}

fn is_checked(cb: const Checkbox&) -> bool {
    cb.val == CheckValue.On
}

fn is_mixed(cb: const Checkbox&) -> bool {
    cb.val == CheckValue.Mixed
}

fn render(cb: Checkbox&, ui: kui_ui::Ui&) -> kui_ui::El, bool {
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let eid = kui_ui::eid_hash(cb.id_str);
    var changed = false;

    if !cb.is_disabled && ui.was_clicked(eid) {
        cb.val = if cb.val == CheckValue.On { CheckValue.Off } else { CheckValue.On };
        changed = true;
    }

    let is_mixed = cb.val == CheckValue.Mixed;
    let is_on = cb.val == CheckValue.On;
    let active = is_on || is_mixed;

    var tint: f32 = if active { 1.0 } else { 0.0 };
    var mix_t: f32 = if is_mixed { 1.0 } else { 0.0 };
    var needs_anim = false;
    {
        let st .= ui.state_of(eid);
        if !st.initialized {
            st.initialized = true;
            st.primary_slide = kui_ui::slide_snappy(if active { 1.0 } else { 0.0 });
            st.secondary_slide = kui_ui::slide_snappy(if is_mixed { 1.0 } else { 0.0 });
        }
        st.primary_slide.duration(if active { 1.0 } else { 0.0 }, 0.26, rm);
        st.secondary_slide.duration(if is_mixed { 1.0 } else { 0.0 }, 0.26, rm);
        let t_raw, a1 = st.primary_slide.value(rm);
        let m_raw, a2 = st.secondary_slide.value(rm);
        tint = kui_ui::clamp01(t_raw);
        mix_t = kui_ui::clamp01(m_raw);
        needs_anim = a1 || a2;
    }
    if needs_anim { ui.request_animation_frame(); }

    let p = kui::paint_get();
    let r = kui::surface_radius();
    let box_bg = p.panel.blend(p.bright.opacity(tint));
    let box_bc = p.faint.blend(p.bright.opacity(tint));
    let inner_sz = 20.0 * (0.6 + 0.4 * tint);

    let bx = kui_ui::div(ui)
        .size(22.0)
        .flex_none()
        .rounded(r)
        .border_1()
        .border_color(box_bc)
        .bg(box_bg)
        .flex_row()
        .items_center()
        .justify_center()
        .child(
            kui_ui::div(ui)
                .size(inner_sz)
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui::check_stroke(ui, tint, mix_t, 16.0, p.inverse.opacity(tint)))
        );

    var text_col = kui_ui::div(ui)
        .min_w_0()
        .flex_col()
        .gap(2.0)
        .child(kui_ui::text_el(ui, cb.label_str).text_size(14.0).font_medium().text_color(p.ink));
    if cb.description_str.len > 0 {
        text_col = text_col.child(
            kui_ui::text_el(ui, cb.description_str)
                .text_size(12.0)
                .line_height(17.0)
                .text_color(p.faint)
        );
    }

    var el = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.CheckBox)
        .aria_label(cb.label_str)
        .tab_index(if cb.is_disabled { -1 } else { 0 })
        .disabled(cb.is_disabled)
        .h(48.0)
        .flex_none()
        .justify_center()
        .rounded(r)
        .flex_row()
        .items_center()
        .gap(12.0)
        .focus_ring(p.focus)
        .child(bx)
        .child(text_col);

    if is_mixed {
        el = el.checked_mixed();
    } else {
        el = el.checked(is_on);
    }

    if cb.is_disabled {
        el = el.opacity(0.45).cursor(kgpui::CursorStyle.Arrow);
    } else {
        el = el.cursor_pointer();
    }

    return el, changed;
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("demo:checkbox");
    var val = CheckValue.On;
    {
        let st .= ui.state_of(sid);
        if !st.initialized {
            st.initialized = true;
            st.int_val = 1;
        }
        val = if st.int_val == 2 {
            CheckValue.Mixed
        } else if st.int_val == 1 {
            CheckValue.On
        } else {
            CheckValue.Off
        };
    }
    var cb = new(
        "checkbox-archived",
        kui::tr(ui, "Include archived projects", "包含归档项目"),
        val,
    ).with_description(
        kui::tr(ui, "Show projects that are no longer active.", "显示不再活跃的项目。")
    );
    let el, _ = cb.render(ui);
    {
        let st2 .= ui.state_of(sid);
        st2.int_val = match cb.val {
            Off => 0,
            On => 1,
            Mixed => 2,
        };
    }
    kui_ui::div(ui)
        .max_w(max(1.0, ui.viewport_w - 16.0))
        .flex_col()
        .child(el)
}
