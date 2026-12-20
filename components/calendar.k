// Calendar — Proleptic Gregorian calendar grid with sliding cursor, dual-pane month slide,
// narrow-width header stacking, bounds clamping, and keyboard navigation.
// Delegates directly to `kui::date_control_render` (`primitives/form_dates.k`).
// Exact 1:1 port of KUI `registry/src/components/calendar.rs` & `family_story/forms.rs`.

namespace kui_calendar;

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

struct Calendar {
    id_str: const u8[:],
    label: const u8[:],
    today: kui::CivilDate = kui::CivilDate { year: 2026, month: 10, day: 14 },
    view: kui::CivilDate = kui::CivilDate { year: 2026, month: 10, day: 1 },
    selected: kui::CivilDate = kui::CivilDate { year: 2026, month: 10, day: 17 },
    has_selected: bool = false,
    has_min: bool = false,
    min_date: kui::CivilDate = kui::CivilDate { year: 1, month: 1, day: 1 },
    has_max: bool = false,
    max_date: kui::CivilDate = kui::CivilDate { year: 9999, month: 12, day: 31 },
    ctrl: kui::DateControl = kui::DateControl { id_str: "", label: "", .. },
}

fn new(id: const u8[:], label: const u8[:], today: kui::CivilDate) -> Calendar {
    let dc = kui::date_control_new(id, label, today, false, false);
    Calendar {
        id_str: id,
        label: label,
        today: today,
        view: dc.view,
        selected: today,
        has_selected: false,
        has_min: false,
        min_date: kui::CivilDate { year: 1, month: 1, day: 1 },
        has_max: false,
        max_date: kui::CivilDate { year: 9999, month: 12, day: 31 },
        ctrl: dc,
    }
}

fn with_value(c: Calendar, span: kui::DateSpan) -> Calendar {
    var out = c;
    out.ctrl = kui::with_value(out.ctrl, span);
    out.has_selected = true;
    out.selected = out.ctrl.value.start;
    out.view = out.ctrl.view;
    out
}

fn with_date(c: Calendar, d: kui::CivilDate) -> Calendar {
    with_value(c, kui::date_span_new(d, d))
}

fn with_bounds(
    c: Calendar,
    has_min: bool,
    min_d: kui::CivilDate,
    has_max: bool,
    max_d: kui::CivilDate,
) -> Calendar {
    var out = c;
    out.ctrl = kui::with_bounds(out.ctrl, has_min, min_d, has_max, max_d);
    out.has_min = out.ctrl.has_min;
    out.min_date = out.ctrl.min_date;
    out.has_max = out.ctrl.has_max;
    out.max_date = out.ctrl.max_date;
    out.view = out.ctrl.view;
    out
}

fn with_description(c: Calendar, desc: const u8[:]) -> Calendar {
    var out = c;
    out.ctrl = kui::with_description(out.ctrl, desc);
    out
}

fn value(c: const Calendar&) -> kui::DateSpan, bool {
    return c.ctrl.value, c.ctrl.has_value;
}

fn is_allowed(c: const Calendar&, d: kui::CivilDate) -> bool {
    if c.has_min && kui::date_cmp(d, c.min_date) < 0 { return false; }
    if c.has_max && kui::date_cmp(d, c.max_date) > 0 { return false; }
    true
}

fn sync_fields_to_ctrl(c: Calendar&) {
    if c.ctrl.id_str.len == 0 {
        c.ctrl = kui::date_control_new(c.id_str, c.label, c.today, false, false);
    }
    c.ctrl.is_field = false;
    c.ctrl.is_range = false;
    c.ctrl.open = true;
    c.ctrl.label = c.label;
    c.ctrl.today = c.today;
    if c.has_min != c.ctrl.has_min || c.has_max != c.ctrl.has_max
        || (c.has_min && !kui::date_eq(c.min_date, c.ctrl.min_date))
        || (c.has_max && !kui::date_eq(c.max_date, c.ctrl.max_date))
    {
        kui::date_control_set_bounds(c.ctrl, c.has_min, c.min_date, c.has_max, c.max_date);
        c.has_min = c.ctrl.has_min;
        c.min_date = c.ctrl.min_date;
        c.has_max = c.ctrl.has_max;
        c.max_date = c.ctrl.max_date;
    }
    if c.has_selected && (!c.ctrl.has_value || !kui::date_eq(c.selected, c.ctrl.value.start)) {
        kui::date_control_set_value(c.ctrl, kui::date_span_new(c.selected, c.selected));
    }
}

fn render_event(c: Calendar&, ui: kui_ui::Ui&) -> kui_ui::El, kui::DateEvent {
    sync_fields_to_ctrl(c);
    let el, ev = kui::date_control_render(c.ctrl, ui);
    c.view = c.ctrl.view;
    c.has_selected = c.ctrl.has_value;
    c.selected = c.ctrl.value.start;
    return kui_ui::El { idx: el.idx, ui: ui }, ev;
}

fn render(c: Calendar&, ui: kui_ui::Ui&) -> kui_ui::El, bool {
    let el, ev = render_event(c, ui);
    return el, ev.changed;
}

var cal_demos: Calendar[24] = [Calendar { id_str: "kui-calendar-demo", label: "Review calendar", .. }; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = max(0, min(23, ui.preview_slot));
    let cal .= cal_demos[slot];

    if ui.begin_demo("demo:calendar:session") {
        let today = civil_from_serial(time_ns() / 86400000000000);
        let default_sel = add_days(today, 3);
        cal = new("kui-calendar-demo", "Review calendar", today);
        cal.has_selected = true;
        cal.selected = default_sel;
        kui::date_control_set_value(cal.ctrl, kui::date_span_new(default_sel, default_sel));
        cal.view = cal.ctrl.view;
    }
    cal.label = kui::tr(ui, "Review calendar", "评审日历");
    let el, _ = cal.render(ui);
    el
}
