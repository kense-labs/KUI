// TimePicker — Fixed-step local wall-clock selection with floating overlay listbox and keyboard navigation.
// Source-to-source pure-K port of KUI `registry/src/components/time_picker.rs` & `family_story/forms.rs`.

namespace kui_time_picker;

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
import primitives.form_chrome;
import primitives.glyph;

struct WallTime {
    minutes: i32 = 570, // 9:30 AM default
}

fn wall_time_try_new(hour: i32, minute: i32) -> WallTime, bool {
    if hour < 0 || hour >= 24 || minute < 0 || minute >= 60 {
        return WallTime { minutes: 0 }, false;
    }
    return WallTime { minutes: hour * 60 + minute }, true;
}

fn wall_time_new(hour: i32, minute: i32) -> WallTime {
    let h = max(0, min(23, hour));
    let m = max(0, min(59, minute));
    WallTime { minutes: h * 60 + m }
}

fn hour(t: WallTime) -> i32 { t.minutes / 60 }
fn minute(t: WallTime) -> i32 { t.minutes % 60 }

fn display_time(t: WallTime, full_24h: bool) -> u8[>..] {
    var out: u8[>..] = [];
    let h = hour(t);
    let m = minute(t);
    if full_24h {
        if h < 10 { out.push('0'); }
        format(out, h, ":");
        if m < 10 { out.push('0'); }
        format(out, m);
    } else {
        let h12 = if (h % 12) == 0 { 12 } else { h % 12 };
        format(out, h12, ":");
        if m < 10 { out.push('0'); }
        format(out, m, if h < 12 { " AM" } else { " PM" });
    }
    out
}

fn trigger_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "time")
}

fn menu_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "times")
}

fn list_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "slots")
}

fn slot_id(id: const u8[:], idx: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash(id), "slot"), idx)
}

fn dot_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "time-selected-dot")
}

struct TimePicker {
    id_str: const u8[:],
    label: const u8[:],
    description: const u8[:] = "",
    value: WallTime = WallTime { minutes: 570 },
    step: i32 = 15,
    full_24h: bool = false,
    open: bool = false,
    active_mins: i32 = 570,
    direction: f32 = 1.0,
    reveal: kui::FormReveal = kui::FormReveal {},
    rolling: kui::RollingValue = kui::RollingValue {},
}

fn new(id: const u8[:], label: const u8[:], val: WallTime) -> TimePicker {
    let base = kui_ui::eid_hash(id);
    TimePicker {
        id_str: id,
        label: label,
        description: "",
        value: val,
        step: 15,
        full_24h: false,
        open: false,
        active_mins: val.minutes,
        direction: 1.0,
        reveal: kui::form_reveal_new(false, kui_ui::eid_child(base, "reveal")),
        rolling: kui::rolling_value_new(),
    }
}

fn with_step(tp: TimePicker, step: i32) -> TimePicker {
    if step == 1 || step == 5 || step == 10 || step == 15 || step == 30 {
        return TimePicker { step: step, ..tp };
    }
    tp
}

fn with_24h(tp: TimePicker, yes: bool) -> TimePicker {
    TimePicker { full_24h: yes, ..tp }
}

fn with_description(tp: TimePicker, text: const u8[:]) -> TimePicker {
    TimePicker { description: text, ..tp }
}

fn value(tp: const TimePicker&) -> WallTime {
    tp.value
}

fn scroll_to_slot(ui: kui_ui::Ui&, sc_id: u64, idx: i32, slot_count: i32, center: bool) {
    let row_h: f32 = 36.0;
    let view_h: f32 = 238.0;
    let max_scroll = max(0.0, slot_count * row_h - view_h);
    let item_top = idx * row_h;
    let item_bot = item_top + row_h;
    let st .= ui.state_of(sc_id);
    if center {
        st.scroll_y = clamp(item_top - (view_h - row_h) * 0.5, 0.0, max_scroll);
    } else if item_top < st.scroll_y {
        st.scroll_y = clamp(item_top, 0.0, max_scroll);
    } else if item_bot > st.scroll_y + view_h {
        st.scroll_y = clamp(item_bot - view_h, 0.0, max_scroll);
    }
}

fn open_picker(tp: TimePicker&, ui: kui_ui::Ui&, l_id: u64, sc_id: u64, step: i32, slot_count: i32, keyboard: bool) {
    tp.open = true;
    tp.active_mins = (tp.value.minutes / step) * step;
    let active_idx = max(0, min(slot_count - 1, tp.active_mins / step));
    scroll_to_slot(ui, sc_id, active_idx, slot_count, true);
    ui.set_focus(l_id, keyboard);
    ui.request_animation_frame();
}

fn close_picker(tp: TimePicker&, ui: kui_ui::Ui&, t_id: u64, keyboard: bool) {
    tp.open = false;
    ui.set_focus(t_id, keyboard);
    ui.request_animation_frame();
}

fn choose_time(tp: TimePicker&, ui: kui_ui::Ui&, next: WallTime, t_id: u64, keyboard: bool) -> bool {
    var changed = false;
    if tp.value.minutes != next.minutes {
        tp.direction = if next.minutes > tp.value.minutes { 1.0 } else { -1.0 };
        tp.value = next;
        changed = true;
    }
    close_picker(tp, ui, t_id, keyboard);
    changed
}

fn render(tp: TimePicker&, ui: kui_ui::Ui&) -> kui_ui::El, bool {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let base = kui_ui::eid_hash(tp.id_str);
    let trig_id = trigger_id(tp.id_str);
    let m_id = menu_id(tp.id_str);
    let sc_id = list_id(tp.id_str);

    if tp.reveal.panel_id == 0 {
        tp.reveal = kui::form_reveal_new(tp.open, kui_ui::eid_child(base, "reveal"));
    }
    tp.reveal.bind_anchor(trig_id);

    var changed = false;
    let step = max(1, tp.step);
    let slot_count = 1440 / step;
    let was_open = tp.open;

    let trig_b = ui.bounds_of(trig_id);
    let panel_b = ui.bounds_of(tp.reveal.panel_id);
    let has_bounds = (trig_b.size.width > 0.0 || trig_b.size.height > 0.0)
        || (panel_b.size.width > 0.0 || panel_b.size.height > 0.0);

    // Check slot clicks first while open.
    var clicked_slot: i32 = -1;
    if was_open {
        var si: i32 = 0;
        while si < slot_count {
            let sid = slot_id(tp.id_str, si);
            if ui.was_clicked(sid) {
                clicked_slot = si;
                break;
            }
            si += 1;
        }
    }

    if !was_open {
        let trig_open_key = ui.is_focused(trig_id) && (
            ui.key_pressed_named("Up")
                || ui.key_pressed_named("Down")
                || ui.key_pressed_named("Space")
                || ui.key_pressed_named("Return")
                || ui.key_pressed_named("Enter")
        );
        if ui.was_clicked(trig_id) || trig_open_key {
            open_picker(tp, ui, m_id, sc_id, step, slot_count, ui.click_from_keyboard || trig_open_key);
        }
    } else {
        let outside_down = has_bounds && ui.mouse_down_outside2(trig_b, panel_b);
        if clicked_slot >= 0 {
            let mins = clicked_slot * step;
            tp.active_mins = mins;
            changed = choose_time(tp, ui, WallTime { minutes: mins }, trig_id, ui.click_from_keyboard);
        } else if outside_down {
            close_picker(tp, ui, trig_id, false);
        } else if ui.was_clicked_pointer(trig_id) {
            close_picker(tp, ui, trig_id, false);
        } else if ui.is_focused(m_id) || ui.is_focused(trig_id) {
            if ui.key_pressed_named("Escape") {
                close_picker(tp, ui, trig_id, true);
            } else if ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space") {
                changed = choose_time(tp, ui, WallTime { minutes: tp.active_mins }, trig_id, true);
            } else if ui.key_pressed_named("Up") {
                tp.active_mins = (tp.active_mins + 1440 - step) % 1440;
                scroll_to_slot(ui, sc_id, tp.active_mins / step, slot_count, false);
            } else if ui.key_pressed_named("Down") {
                tp.active_mins = (tp.active_mins + step) % 1440;
                scroll_to_slot(ui, sc_id, tp.active_mins / step, slot_count, false);
            } else if ui.key_pressed_named("Home") {
                tp.active_mins = 0;
                scroll_to_slot(ui, sc_id, 0, slot_count, false);
            } else if ui.key_pressed_named("End") {
                tp.active_mins = 1440 - step;
                scroll_to_slot(ui, sc_id, slot_count - 1, slot_count, false);
            }
        }
    }

    // Hover moves active row only when pointer moves.
    if tp.open && ui.has_mouse_move() {
        var hi: i32 = 0;
        while hi < slot_count {
            let sid = slot_id(tp.id_str, hi);
            if ui.is_hovered(sid) {
                tp.active_mins = hi * step;
                break;
            }
            hi += 1;
        }
    }

    let progress = tp.reveal.sample(ui, tp.open, 0.26, 0.14);

    let trigger = kui::form_field(ui, trig_id, tp.label)
        .relative()
        .w_full()
        .expanded(tp.open)
        .gap(9.0)
        .child(
            kui_ui::div(ui)
                .flex_none()
                .size(16.0)
                .child(kui::glyph_icon(ui, kui::Glyph.Clock, 16.0, p.faint))
        )
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .overflow_hidden()
                .child(kui::rolling_value_label(tp.rolling, ui, display_time(tp.value, tp.full_24h), tp.direction))
        )
        .child(
            kui_ui::div(ui)
                .flex_none()
                .size(16.0)
                .child(kui::glyph_chevron_rotated(ui, 16.0, p.faint, PI * progress))
        );

    var root = kui::form_section(ui, 340.0)
        .relative()
        .id_u64(base)
        .child(kui_ui::text_el(ui, tp.label).text_size(14.0).line_height(20.0).text_color(p.ink))
        .child(trigger);

    if tp.open || progress > 0.0 {
        var list = kui_ui::div(ui)
            .id_u64(sc_id)
            .w_full()
            .h(238.0)
            .overflow_y_scroll()
            .flex_col()
            .gap(0.0);

        var i: i32 = 0;
        while i < slot_count {
            let mins = i * step;
            let wt = WallTime { minutes: mins };
            let lbl = display_time(wt, tp.full_24h);
            let is_sel = mins == tp.value.minutes;
            let is_act = mins == tp.active_mins;
            let sid = slot_id(tp.id_str, i);

            var row = kui::face(ui, "", lbl, 36.0, r, kui::Tone.Clear)
                .id_u64(sid)
                .tab_index(-1)
                .role(kgpui::Role.ListBoxOption)
                .selected(is_sel)
                .w_full()
                .px_pad(12.0)
                .justify_between()
                .font_weight(kui_ui::FontWeight.Regular)
                .bg(if is_act { p.stage } else { kgpui::transparent_black() })
                .child(
                    kui_ui::text_el(ui, lbl)
                        .text_size(14.0)
                        .font_weight(kui_ui::FontWeight.Regular)
                        .text_color(p.ink)
                        .whitespace_nowrap()
                );
            if is_sel {
                row = row.child(
                    kui_ui::div(ui)
                        .id_u64(dot_id(tp.id_str))
                        .size(6.0)
                        .rounded_full()
                        .bg(p.ink)
                        .flex_none()
                );
            }
            list = list.child(row);
            i += 1;
        }

        let menu = kui::form_panel(ui)
            .id_u64(m_id)
            .role(kgpui::Role.ListBox)
            .aria_label(tp.label)
            .tab_index(0)
            .p(5.0)
            .gap(0.0)
            .shadow_lg()
            .child(list);

        let rb = ui.bounds_of(base);
        let p_origin = if rb.size.width > 0.0 || rb.size.height > 0.0 {
            rb.origin
        } else {
            kgpui::Point { x: -1000000.0, y: -1000000.0 }
        };

        root = root.child(
            kui::form_reveal_popup(tp.reveal, ui, menu, progress, tp.open, 0.0, 250.0, 6.0, p_origin)
        );
    }

    if tp.description.len > 0 {
        root = root.child(kui::form_hint(ui, tp.description).opacity(1.0 - progress));
    }

    return root, changed;
}

var preview_states: TimePicker[24] = [TimePicker { id_str: "kui-time-picker-demo", label: "Review time", .. }; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = clamp(ui.preview_slot, 0, 23);
    let tp .= preview_states[slot];
    var dk: u8[..48] = [];
    format(dk, "demo:time_picker:s", slot);
    if kui_ui::begin_demo(ui, dk, true) {
        tp = new("kui-time-picker-demo", kui::tr(ui, "Review time", "评审时间"), wall_time_new(9, 30))
            .with_description(kui::tr(ui, "Local time for the review.", "评审使用当地时间。"));
    }
    tp.label = kui::tr(ui, "Review time", "评审时间");
    tp.description = kui::tr(ui, "Local time for the review.", "评审使用当地时间。");
    let el, _ = tp.render(ui);
    kui_ui::div(ui)
        .w_full()
        .min_h(313.0)
        .flex_col()
        .items_center()
        .justify_start()
        .child(el)
}
