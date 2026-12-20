// DatePicker — Civil date field with floating FormReveal calendar popover, min/max bounds,
// RollingValue label, 0.30s post-pick close delay, sliding cursor, and Clear action.
// Delegates directly to `kui::date_control_render` (`primitives/form_dates.k`).
// Exact 1:1 port of KUI `registry/src/components/date_picker.rs` & `family_story/forms.rs`.

namespace kui_date_picker;

import std;
import os;
import engine.state;
import engine.element;
import primitives.control;
import primitives.form_dates;

fn civil_serial(d: kui::CivilDate) -> i64 { kui::civil_serial(d) }
fn civil_from_serial(s: i64) -> kui::CivilDate { kui::civil_from_serial(s) }
fn add_days(d: kui::CivilDate, n: i32) -> kui::CivilDate { kui::add_days(d, n) }
fn add_months(d: kui::CivilDate, n: i32) -> kui::CivilDate { kui::add_months(d, n) }

fn format_civil(d: kui::CivilDate, zh: bool) -> u8[>..] {
    kui::civil_format(d, zh)
}

fn format_month_heading(m: kui::CivilDate, zh: bool) -> u8[>..] {
    kui::date_control_month_heading(m, zh)
}

struct DatePicker {
    id_str: const u8[:],
    label: const u8[:],
    description: const u8[:] = "",
    today: kui::CivilDate = kui::CivilDate { year: 2026, month: 10, day: 14 },
    view: kui::CivilDate = kui::CivilDate { year: 2026, month: 10, day: 1 },
    selected: kui::CivilDate = kui::CivilDate { year: 2026, month: 10, day: 17 },
    has_value: bool = false,
    has_min: bool = false,
    min_date: kui::CivilDate = kui::CivilDate { year: 1, month: 1, day: 1 },
    has_max: bool = false,
    max_date: kui::CivilDate = kui::CivilDate { year: 9999, month: 12, day: 31 },
    open: bool = false,
    ctrl: kui::DateControl = kui::DateControl { id_str: "", label: "", .. },
}

fn new(id: const u8[:], label: const u8[:], today: kui::CivilDate) -> DatePicker {
    let dc = kui::date_control_new(id, label, today, true, false);
    DatePicker {
        id_str: id,
        label: label,
        description: "",
        today: today,
        view: dc.view,
        selected: today,
        has_value: false,
        has_min: false,
        min_date: kui::CivilDate { year: 1, month: 1, day: 1 },
        has_max: false,
        max_date: kui::CivilDate { year: 9999, month: 12, day: 31 },
        open: false,
        ctrl: dc,
    }
}

fn with_value(dp: DatePicker, span: kui::DateSpan) -> DatePicker {
    var out = dp;
    out.ctrl = kui::with_value(out.ctrl, span);
    out.has_value = true;
    out.selected = out.ctrl.value.start;
    out.view = out.ctrl.view;
    out
}

fn with_date(dp: DatePicker, d: kui::CivilDate) -> DatePicker {
    with_value(dp, kui::date_span_new(d, d))
}

fn with_bounds(
    dp: DatePicker,
    has_min: bool,
    min_d: kui::CivilDate,
    has_max: bool,
    max_d: kui::CivilDate,
) -> DatePicker {
    var out = dp;
    out.ctrl = kui::with_bounds(out.ctrl, has_min, min_d, has_max, max_d);
    out.has_min = out.ctrl.has_min;
    out.min_date = out.ctrl.min_date;
    out.has_max = out.ctrl.has_max;
    out.max_date = out.ctrl.max_date;
    out.view = out.ctrl.view;
    out
}

fn with_description(dp: DatePicker, desc: const u8[:]) -> DatePicker {
    var out = dp;
    out.description = desc;
    out.ctrl = kui::with_description(out.ctrl, desc);
    out
}

fn value(dp: const DatePicker&) -> kui::DateSpan, bool {
    return dp.ctrl.value, dp.ctrl.has_value;
}

fn sync_fields_to_ctrl(dp: DatePicker&) {
    if dp.ctrl.id_str.len == 0 {
        dp.ctrl = kui::date_control_new(dp.id_str, dp.label, dp.today, true, false);
    }
    dp.ctrl.is_field = true;
    dp.ctrl.is_range = false;
    dp.ctrl.label = dp.label;
    dp.ctrl.help = dp.description;
    dp.ctrl.today = dp.today;
    if dp.has_min != dp.ctrl.has_min || dp.has_max != dp.ctrl.has_max
        || (dp.has_min && !kui::date_eq(dp.min_date, dp.ctrl.min_date))
        || (dp.has_max && !kui::date_eq(dp.max_date, dp.ctrl.max_date))
    {
        kui::date_control_set_bounds(dp.ctrl, dp.has_min, dp.min_date, dp.has_max, dp.max_date);
        dp.has_min = dp.ctrl.has_min;
        dp.min_date = dp.ctrl.min_date;
        dp.has_max = dp.ctrl.has_max;
        dp.max_date = dp.ctrl.max_date;
    }
    if dp.has_value && (!dp.ctrl.has_value || !kui::date_eq(dp.selected, dp.ctrl.value.start)) {
        kui::date_control_set_value(dp.ctrl, kui::date_span_new(dp.selected, dp.selected));
    } else if !dp.has_value && dp.ctrl.has_value {
        dp.ctrl.has_value = false;
    }
    if dp.open != dp.ctrl.open {
        dp.ctrl.open = dp.open;
    }
}

// Wrap the trigger child with a passive layout-only alias node ("trigger") behind it
// so legacy callers using `eid_child(base, "trigger")` resolve the exact trigger bounds
// while pointer clicks still land on `date_control_trigger_id(id)` ("open") on top.
fn attach_trigger_bounds_alias(ui: kui_ui::Ui&, root_idx: i32, base: u64) {
    let open_id = kui_ui::eid_child(base, "open");
    let alias_id = kui_ui::eid_child(base, "trigger");
    var child_idx = ui.nodes[root_idx].first_child;
    while child_idx >= 0 {
        if ui.nodes[child_idx].eid == open_id {
            let wrap = kui_ui::div(ui).id_u64(alias_id).w_full().flex_col();
            let prev = ui.nodes[child_idx].prev_sibling;
            let next = ui.nodes[child_idx].next_sibling;
            ui.nodes[wrap.idx].parent = root_idx;
            ui.nodes[wrap.idx].prev_sibling = prev;
            ui.nodes[wrap.idx].next_sibling = next;
            if prev >= 0 {
                ui.nodes[prev].next_sibling = wrap.idx;
            } else {
                ui.nodes[root_idx].first_child = wrap.idx;
            }
            if next >= 0 {
                ui.nodes[next].prev_sibling = wrap.idx;
            } else {
                ui.nodes[root_idx].last_child = wrap.idx;
            }
            ui.nodes[wrap.idx].first_child = child_idx;
            ui.nodes[wrap.idx].last_child = child_idx;
            ui.nodes[wrap.idx].child_count = 1;
            ui.nodes[child_idx].parent = wrap.idx;
            ui.nodes[child_idx].prev_sibling = -1;
            ui.nodes[child_idx].next_sibling = -1;
            return;
        }
        child_idx = ui.nodes[child_idx].next_sibling;
    }
}

fn render_event(dp: DatePicker&, ui: kui_ui::Ui&) -> kui_ui::El, kui::DateEvent {
    sync_fields_to_ctrl(dp);
    let el, ev = kui::date_control_render(dp.ctrl, ui);
    dp.view = dp.ctrl.view;
    dp.has_value = dp.ctrl.has_value;
    dp.selected = dp.ctrl.value.start;
    dp.open = dp.ctrl.open;
    attach_trigger_bounds_alias(ui, el.idx, kui_ui::eid_hash(dp.id_str));
    return kui_ui::El { idx: el.idx, ui: ui }, ev;
}

fn render(dp: DatePicker&, ui: kui_ui::Ui&) -> kui_ui::El, bool {
    let el, ev = render_event(dp, ui);
    return el, ev.changed;
}

var dp_demos: DatePicker[24] = [DatePicker { id_str: "kui-date-picker-demo", label: "Launch date", .. }; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = max(0, min(23, ui.preview_slot));
    let dp .= dp_demos[slot];

    if ui.begin_demo("demo:date-picker:session") {
        let today = civil_from_serial(time_ns() / 86400000000000);
        let default_d = add_days(today, 3);
        dp = new("kui-date-picker-demo", "Launch date", today);
        dp.has_min = true;
        dp.min_date = today;
        dp.has_max = false;
        dp.max_date = kui::CivilDate { year: 9999, month: 12, day: 31 };
        kui::date_control_set_bounds(dp.ctrl, true, today, false, dp.max_date);
        dp.has_value = true;
        dp.selected = default_d;
        kui::date_control_set_value(dp.ctrl, kui::date_span_new(default_d, default_d));
        dp.view = dp.ctrl.view;
    }
    dp.label = kui::tr(ui, "Launch date", "发布日期");
    dp.description = kui::tr(ui, "Pick the date for the review handoff.", "选择评审交接的日期。");

    let el, _ = dp.render(ui);

    // Mirror state into legacy state key for existing test compatibility.
    let sid = kui_ui::eid_hash("demo:date-picker:state");
    {
        let st .= ui.state_of(sid);
        st.initialized = true;
        st.int_val = civil_serial(dp.selected);
        st.bool_val = dp.open;
        st.float_val = dp.view.year * 12 + dp.view.month;
        st.float_val2 = if dp.has_value { 1.0 } else { 0.0 };
    }
    el
}
