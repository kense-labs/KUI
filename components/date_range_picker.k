// DateRangePicker — Dual-month date range picker delegating directly to `primitives/form_dates.k` (`DateControl`).
// Exact 1:1 port of KUI `registry/src/components/date_range_picker.rs` & `family_story/forms.rs`.

namespace kui_date_range_picker;

import std;
import os;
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
import primitives.form_dates;
import primitives.glyph;

fn civil_serial(d: kui::CivilDate) -> i64 { kui::civil_serial(d) }
fn civil_from_serial(s: i64) -> kui::CivilDate { kui::civil_from_serial(s) }
fn add_days(d: kui::CivilDate, n: i32) -> kui::CivilDate { kui::add_days(d, n) }
fn add_months(d: kui::CivilDate, n: i32) -> kui::CivilDate { kui::add_months(d, n) }

fn format_span(a: kui::CivilDate, b: kui::CivilDate, zh: bool) -> u8[>..] {
    kui::date_span_label(kui::date_span_new(a, b), zh)
}

fn format_month_heading(m: kui::CivilDate, zh: bool) -> u8[>..] {
    kui::date_control_month_heading(m, zh)
}

struct DateRangePicker {
    inner: kui::DateControl = kui::DateControl { id_str: "date-range-picker", label: "", .. },
}

fn new(id: const u8[:], label: const u8[:], today: kui::CivilDate) -> DateRangePicker {
    DateRangePicker {
        inner: kui::date_control_new(id, label, today, true, true),
    }
}

fn with_value(drp: DateRangePicker, span: kui::DateSpan) -> DateRangePicker {
    DateRangePicker { inner: drp.inner.with_value(span) }
}

fn with_bounds(
    drp: DateRangePicker,
    has_min: bool,
    min_d: kui::CivilDate,
    has_max: bool,
    max_d: kui::CivilDate,
) -> DateRangePicker {
    DateRangePicker { inner: drp.inner.with_bounds(has_min, min_d, has_max, max_d) }
}

fn with_description(drp: DateRangePicker, help: const u8[:]) -> DateRangePicker {
    DateRangePicker { inner: drp.inner.with_description(help) }
}

fn value(drp: const DateRangePicker&) -> kui::DateSpan, bool {
    return drp.inner.value, drp.inner.has_value;
}

fn is_open(drp: const DateRangePicker&) -> bool {
    drp.inner.open
}

fn trigger_id(id: const u8[:]) -> u64 { kui::date_control_trigger_id(id) }
fn grid_id(id: const u8[:]) -> u64 { kui::date_control_grid_id(id) }
fn prev_id(id: const u8[:]) -> u64 { kui::date_control_prev_id(id) }
fn next_id(id: const u8[:]) -> u64 { kui::date_control_next_id(id) }
fn cancel_id(id: const u8[:]) -> u64 { kui::date_control_cancel_id(id) }
fn apply_id(id: const u8[:]) -> u64 { kui::date_control_apply_id(id) }
fn preset_id(id: const u8[:], idx: i64) -> u64 { kui::date_control_preset_id(id, idx) }
fn day_id(id: const u8[:], d: kui::CivilDate) -> u64 { kui::date_control_day_id(id, d) }

fn render_event(drp: DateRangePicker&, ui: kui_ui::Ui&) -> kui_ui::El, kui::DateEvent {
    let el, ev = kui::date_control_render(drp.inner, ui);
    return kui_ui::El { idx: el.idx, ui: ui }, ev;
}

fn render(drp: DateRangePicker&, ui: kui_ui::Ui&) -> kui_ui::El, bool {
    let el, ev = render_event(drp, ui);
    return el, ev.changed;
}

var preview_states: DateRangePicker[24] = [DateRangePicker {}; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = clamp(ui.preview_slot, 0, 23);
    let drp .= preview_states[slot];
    var dk: u8[..48] = [];
    format(dk, "demo:date_range_picker:s", slot);
    if kui_ui::begin_demo(ui, dk, true) {
        let today = civil_from_serial(time_ns() / 86400000000000);
        drp = new("kui-date-range-picker", "", today);
        kui::date_control_set_bounds(drp.inner, false, today, true, today);
        kui::date_control_set_value(drp.inner, kui::date_span_new(add_days(today, -6), today));
    }
    let el, _ = drp.render(ui);
    kui_ui::div(ui)
        .w_full()
        .min_h(317.0)
        .flex_col()
        .items_center()
        .justify_start()
        .child(el)
}
