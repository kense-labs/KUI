// CivilDate ISO calendar math, leap years, weekday lookup, DateSpan, and DateControl
// powering Calendar, DatePicker, and DateRangePicker.
// Exact 1:1 port of KUI registry/src/primitives/form_dates.rs.

namespace kui;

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
import foundation.tokens;
import foundation.theme;
import .control;
import .family;
import .glyph;
import .form_chrome;

struct CivilDate {
    year: i32 = 2026,
    month: i32 = 11,
    day: i32 = 1,
}

struct DateSpan {
    start: CivilDate,
    end: CivilDate,
    has_end: bool = false,
}

fn is_leap_year(y: i32) -> bool {
    (y % 4 == 0 && y % 100 != 0) || (y % 400 == 0)
}

fn days_in_month(y: i32, m: i32) -> i32 {
    if m == 2 { return if is_leap_year(y) { 29 } else { 28 }; }
    if m == 4 || m == 6 || m == 9 || m == 11 { return 30; }
    31
}

fn civil_new(year: i32, month: i32, day: i32) -> CivilDate, bool {
    if year < 1 || year > 9999 || month < 1 || month > 12 || day < 1 || day > days_in_month(year, month) {
        return CivilDate { year: 1, month: 1, day: 1 }, false;
    }
    return CivilDate { year: year, month: month, day: day }, true;
}

// Sakamoto algorithm: 0 = Sunday .. 6 = Saturday.
fn weekday_sun0(d: CivilDate) -> i32 {
    let t: i32[12] = [0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4];
    var y = d.year;
    if d.month < 3 { y -= 1; }
    let m_idx = max(0, min(11, d.month - 1));
    (y + y / 4 - y / 100 + y / 400 + t[m_idx] + d.day) % 7
}

fn date_cmp(a: CivilDate, b: CivilDate) -> i32 {
    if a.year != b.year { return if a.year < b.year { -1 } else { 1 }; }
    if a.month != b.month { return if a.month < b.month { -1 } else { 1 }; }
    if a.day != b.day { return if a.day < b.day { -1 } else { 1 }; }
    0
}

fn date_eq(a: CivilDate, b: CivilDate) -> bool { date_cmp(a, b) == 0 }

fn civil_serial(d: CivilDate) -> i64 {
    let m: i64 = d.month;
    let y: i64 = d.year - (if m <= 2 { 1 } else { 0 });
    let era: i64 = if y >= 0 { y / 400 } else { (y - 399) / 400 };
    let yo: i64 = y - era * 400;
    let mp: i64 = if m > 2 { m - 3 } else { m + 9 };
    let doy: i64 = (153 * mp + 2) / 5 + d.day - 1;
    let doe: i64 = yo * 365 + yo / 4 - yo / 100 + doy;
    era * 146097 + doe - 719468
}

fn civil_from_serial(s: i64) -> CivilDate {
    let z = s + 719468;
    let era: i64 = if z >= 0 { z / 146097 } else { (z - 146096) / 146097 };
    let doe = z - era * 146097;
    let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let day = doy - (153 * mp + 2) / 5 + 1;
    let m = if mp < 10 { mp + 3 } else { mp - 9 };
    let y = yoe + era * 400 + (if m <= 2 { 1 } else { 0 });
    CivilDate { year: y as i32, month: m as i32, day: day as i32 }
}

fn add_days(d: CivilDate, n: i32) -> CivilDate {
    civil_from_serial(civil_serial(d) + n)
}

fn add_months(d: CivilDate, n: i32) -> CivilDate {
    let total = d.year * 12 + (d.month - 1) + n;
    let raw_yr: i32 = if total >= 0 { total / 12 } else { (total - 11) / 12 };
    let yr: i32 = max(1, min(9999, raw_yr));
    let mo: i32 = total - raw_yr * 12 + 1;
    let max_d = days_in_month(yr, mo);
    CivilDate { year: yr, month: mo, day: min(d.day, max_d) }
}

// DateControl::key moves the grid cursor. Only activation changes the value.
fn date_cursor_key(ui: const kui_ui::Ui&, cur: CivilDate) -> CivilDate, bool {
    if ui.key_pressed_named("Left") { return add_days(cur, -1), true; }
    if ui.key_pressed_named("Right") { return add_days(cur, 1), true; }
    if ui.key_pressed_named("Up") { return add_days(cur, -7), true; }
    if ui.key_pressed_named("Down") { return add_days(cur, 7), true; }
    if ui.key_pressed_named("Home") { return add_days(cur, -weekday_sun0(cur)), true; }
    if ui.key_pressed_named("End") { return add_days(cur, 6 - weekday_sun0(cur)), true; }
    if ui.key_pressed_named("PageUp") { return add_months(cur, -1), true; }
    if ui.key_pressed_named("PageDown") { return add_months(cur, 1), true; }
    return cur, false;
}

fn date_activate(ui: const kui_ui::Ui&) -> bool {
    ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space")
}

fn prev_month(d: CivilDate) -> CivilDate {
    if d.month <= 1 { return CivilDate { year: d.year - 1, month: 12, day: 1 }; }
    CivilDate { year: d.year, month: d.month - 1, day: 1 }
}

fn next_month(d: CivilDate) -> CivilDate {
    if d.month >= 12 { return CivilDate { year: d.year + 1, month: 1, day: 1 }; }
    CivilDate { year: d.year, month: d.month + 1, day: 1 }
}

fn month_name(m: i32, zh: bool) -> const u8[:] {
    if zh {
        return match m {
            1 => "1月", 2 => "2月", 3 => "3月", 4 => "4月",
            5 => "5月", 6 => "6月", 7 => "7月", 8 => "8月",
            9 => "9月", 10 => "10月", 11 => "11月", _ => "12月",
        };
    }
    match m {
        1 => "January", 2 => "February", 3 => "March", 4 => "April",
        5 => "May", 6 => "June", 7 => "July", 8 => "August",
        9 => "September", 10 => "October", 11 => "November", _ => "December",
    }
}

fn month_abbr(m: i32) -> const u8[:] {
    match m {
        1 => "Jan", 2 => "Feb", 3 => "Mar", 4 => "Apr",
        5 => "May", 6 => "Jun", 7 => "Jul", 8 => "Aug",
        9 => "Sep", 10 => "Oct", 11 => "Nov", _ => "Dec",
    }
}

fn civil_format(d: CivilDate, zh: bool) -> u8[>..] {
    var out: u8[>..] = [];
    if zh {
        format(out, d.year, "年", d.month, "月", d.day, "日");
    } else {
        format(out, month_abbr(d.month), " ", d.day, ", ", d.year);
    }
    out
}

fn date_span_new(a: CivilDate, b: CivilDate) -> DateSpan {
    if date_cmp(a, b) <= 0 {
        return DateSpan { start: a, end: b, has_end: true };
    }
    DateSpan { start: b, end: a, has_end: true }
}

fn date_span_eq(a: DateSpan, b: DateSpan) -> bool {
    date_eq(a.start, b.start) && date_eq(a.end, b.end)
}

fn date_span_days(s: DateSpan) -> i64 {
    civil_serial(s.end) - civil_serial(s.start) + 1
}

fn date_span_label(s: DateSpan, zh: bool) -> u8[>..] {
    var out: u8[>..] = [];
    let a = s.start;
    let b = s.end;
    if zh {
        format(out, a.year, "年", a.month, "月", a.day, "日");
        if date_eq(a, b) { return out; }
        out.append(" – ");
        if a.year != b.year {
            format(out, b.year, "年", b.month, "月", b.day, "日");
        } else if a.month != b.month {
            format(out, b.month, "月", b.day, "日");
        } else {
            format(out, b.day, "日");
        }
        return out;
    }
    let ma = month_abbr(a.month);
    let mb = month_abbr(b.month);
    if date_eq(a, b) {
        format(out, ma, " ", a.day, ", ", a.year);
    } else if a.year != b.year {
        format(out, ma, " ", a.day, ", ", a.year, " – ", mb, " ", b.day, ", ", b.year);
    } else if a.month != b.month {
        format(out, ma, " ", a.day, " – ", mb, " ", b.day, ", ", b.year);
    } else {
        format(out, ma, " ", a.day, " – ", b.day, ", ", b.year);
    }
    out
}

fn format_iso_date(d: CivilDate) -> u8[>..] {
    var out: u8[>..] = [];
    format(out, d.year, "-");
    if d.month < 10 { out.push('0'); }
    format(out, d.month, "-");
    if d.day < 10 { out.push('0'); }
    format(out, d.day);
    return out;
}

// Backwards-compatible standalone calendar grid helper.
fn render_calendar_grid(
    ui: kui_ui::Ui&,
    id_prefix: const u8[:],
    view_month: CivilDate&,
    selected: CivilDate&,
) -> kui_ui::El, bool {
    let p = paint_get();
    let r = surface_radius();
    let zh = ui.chinese || g_language == UiLanguage.Chinese;
    let base_id = kui_ui::eid_hash(id_prefix);
    let prev_id = kui_ui::eid_child(base_id, "prev");
    let next_id = kui_ui::eid_child(base_id, "next");

    if ui.was_clicked(prev_id) { view_month = prev_month(view_month); }
    if ui.was_clicked(next_id) { view_month = next_month(view_month); }

    var changed = false;
    let header_title = if zh {
        str(view_month.year, "年 ", month_name(view_month.month, true))
    } else {
        str(month_name(view_month.month, false), " ", view_month.year)
    };

    let header = kui_ui::div(ui)
        .flex_row()
        .items_center()
        .justify_between()
        .w_full()
        .child(
            kui_ui::div(ui)
                .id_u64(prev_id)
                .role(kgpui::Role.Button)
                .aria_label(tr(ui, "Previous month", "上个月"))
                .tab_index(0)
                .size(28.0)
                .flex_row().items_center().justify_center()
                .rounded(r)
                .hover_bg(p.hover)
                .cursor_pointer()
                .child(kui_ui::text_el(ui, "‹").text_size(16.0).text_color(p.ink))
        )
        .child(kui_ui::text_el(ui, header_title).text_size(14.0).font_medium().text_color(p.ink))
        .child(
            kui_ui::div(ui)
                .id_u64(next_id)
                .role(kgpui::Role.Button)
                .aria_label(tr(ui, "Next month", "下个月"))
                .tab_index(0)
                .size(28.0)
                .flex_row().items_center().justify_center()
                .rounded(r)
                .hover_bg(p.hover)
                .cursor_pointer()
                .child(kui_ui::text_el(ui, "›").text_size(16.0).text_color(p.ink))
        );

    let wdays_en: const u8[:][7] = ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"];
    let wdays_zh: const u8[:][7] = ["日", "一", "二", "三", "四", "五", "六"];
    var wrow = kui_ui::div(ui).flex_row().gap(2.0);
    var wd: i64 = 0;
    while wd < 7 {
        let lbl = if zh { wdays_zh[wd] } else { wdays_en[wd] };
        wrow = wrow.child(
            kui_ui::div(ui)
                .w(32.0).h(24.0)
                .flex_row().items_center().justify_center()
                .child(kui_ui::text_el(ui, lbl).text_size(11.0).text_color(p.faint))
        );
        wd += 1;
    }

    let first_wd = weekday_sun0(CivilDate { year: view_month.year, month: view_month.month, day: 1 });
    let total_days = days_in_month(view_month.year, view_month.month);

    var grid = kui_ui::div(ui).flex_col().gap(2.0);
    var day_num: i32 = 1 - first_wd;
    var wk: i64 = 0;
    while wk < 6 {
        if day_num > total_days { break; }
        var row = kui_ui::div(ui).flex_row().gap(2.0);
        var dow: i64 = 0;
        while dow < 7 {
            if day_num < 1 || day_num > total_days {
                row = row.child(kui_ui::div(ui).w(32.0).h(32.0));
            } else {
                let d = CivilDate { year: view_month.year, month: view_month.month, day: day_num };
                let cell_id = kui_ui::eid_index(base_id, (day_num as i64) + 100);
                let is_sel = date_eq(d, selected);
                if ui.was_clicked(cell_id) {
                    selected = d;
                    changed = true;
                }
                row = row.child(
                    kui_ui::div(ui)
                        .id_u64(cell_id)
                        .role(kgpui::Role.Button)
                        .tab_index(0)
                        .w(32.0).h(32.0)
                        .flex_row().items_center().justify_center()
                        .rounded(r)
                        .bg(if is_sel { p.bright } else { kgpui::transparent_black() })
                        .when(!is_sel) { it.hover_bg(p.hover) }
                        .cursor_pointer()
                        .focus_ring(p.focus)
                        .child(
                            kui_ui::text_el(ui, str(day_num))
                                .text_size(13.0)
                                .font_medium()
                                .text_color(if is_sel { p.inverse } else { p.ink })
                        )
                );
            }
            day_num += 1;
            dow += 1;
        }
        grid = grid.child(row);
        wk += 1;
    }

    let panel = kui_ui::div(ui)
        .flex_col()
        .gap(8.0)
        .p(12.0)
        .rounded(r)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .shadow_sm()
        .child(header)
        .child(wrow)
        .child(grid);
    return panel, changed;
}

// --- Full 1:1 DateControl Primitive (Calendar, DatePicker, DateRangePicker) ---

struct DateEvent {
    changed: bool = false,
    cleared: bool = false,
    value: DateSpan = DateSpan { start: CivilDate {}, end: CivilDate {}, has_end: false },
}

struct DateControl {
    id_str: const u8[:],
    label: const u8[:],
    help: const u8[:] = "",
    is_field: bool = false,
    is_range: bool = false,
    today: CivilDate = CivilDate {},
    has_min: bool = false,
    min_date: CivilDate = CivilDate { year: 1, month: 1, day: 1 },
    has_max: bool = false,
    max_date: CivilDate = CivilDate { year: 9999, month: 12, day: 31 },
    view: CivilDate = CivilDate {},
    active: CivilDate = CivilDate {},
    has_value: bool = false,
    value: DateSpan = DateSpan { start: CivilDate {}, end: CivilDate {}, has_end: false },
    has_anchor: bool = false,
    anchor: CivilDate = CivilDate {},
    has_draft: bool = false,
    draft: DateSpan = DateSpan { start: CivilDate {}, end: CivilDate {}, has_end: false },
    open: bool = false,
    reveal: FormReveal = FormReveal {},
    month_offset: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    edge_start: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    edge_end: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    cursor_x: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    cursor_y: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    edges_init: bool = false,
    cursor_init: bool = false,
    has_previous_date: bool = false,
    previous_date: CivilDate = CivilDate {},
    value_label: RollingValue = RollingValue {},
    has_close_after: bool = false,
    close_after: kui_ui::PhaseClock = kui_ui::PhaseClock {},
}

fn date_control_base_id(id: const u8[:]) -> u64 {
    kui_ui::eid_hash(id)
}

fn date_control_trigger_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "open")
}

fn date_control_grid_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "grid")
}

fn date_control_prev_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "prev")
}

fn date_control_next_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "next")
}

fn date_control_today_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "today")
}

fn date_control_clear_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "clear-date")
}

fn date_control_cancel_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "cancel")
}

fn date_control_apply_id(id: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), "apply")
}

fn date_control_preset_id(id: const u8[:], idx: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash(id), "preset"), idx)
}

fn date_control_day_id(id: const u8[:], d: CivilDate) -> u64 {
    kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash(id), "day"), civil_serial(d))
}

fn date_control_weekday_id(id: const u8[:], second: bool, idx: i64) -> u64 {
    kui_ui::eid_index(
        kui_ui::eid_child(kui_ui::eid_hash(id), if second { "weekday-1" } else { "weekday-0" }),
        idx,
    )
}

fn date_control_head_id(id: const u8[:], second: bool) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id), if second { "calendar-head-1" } else { "calendar-head-0" })
}

fn date_control_new(
    id: const u8[:],
    label: const u8[:],
    today: CivilDate,
    is_field: bool = false,
    is_range: bool = false,
) -> DateControl {
    let base = kui_ui::eid_hash(id);
    DateControl {
        id_str: id,
        label: label,
        help: "",
        is_field: is_field,
        is_range: is_range,
        today: today,
        has_min: false,
        min_date: CivilDate { year: 1, month: 1, day: 1 },
        has_max: false,
        max_date: CivilDate { year: 9999, month: 12, day: 31 },
        view: today,
        active: today,
        has_value: false,
        value: DateSpan { start: today, end: today, has_end: false },
        has_anchor: false,
        anchor: today,
        has_draft: false,
        draft: DateSpan { start: today, end: today, has_end: false },
        open: !is_field,
        reveal: form_reveal_new(!is_field, kui_ui::eid_child(base, "reveal")),
        month_offset: kui_ui::slide_snappy(today.year * 12 + today.month),
        edge_start: kui_ui::slide_snappy(0.0),
        edge_end: kui_ui::slide_snappy(0.0),
        cursor_x: kui_ui::slide_snappy(0.0),
        cursor_y: kui_ui::slide_snappy(0.0),
        edges_init: false,
        cursor_init: false,
        has_previous_date: false,
        previous_date: today,
        value_label: rolling_value_new(),
        has_close_after: false,
        close_after: kui_ui::phase_clock_new(),
    }
}

fn date_control_bounded(dc: const DateControl&, date: CivilDate) -> CivilDate {
    var d = date;
    if dc.has_min && date_cmp(d, dc.min_date) < 0 { d = dc.min_date; }
    if dc.has_max && date_cmp(d, dc.max_date) > 0 { d = dc.max_date; }
    d
}

fn date_control_set_value(dc: DateControl&, span: DateSpan) {
    let s = date_span_new(span.start, span.end);
    dc.view = s.end;
    dc.active = s.end;
    dc.has_value = true;
    dc.value = s;
    dc.month_offset.reset(s.end.year * 12 + s.end.month);
    dc.edge_start.reset(civil_serial(s.start));
    dc.edge_end.reset(civil_serial(s.end));
    dc.edges_init = true;
    let s_end_f: f32 = civil_serial(s.end);
    let wk = floor((s_end_f + 4.0) / 7.0);
    dc.cursor_x.reset(weekday_sun0(s.end));
    dc.cursor_y.reset(wk);
    dc.cursor_init = true;
}

fn with_value(dc: DateControl, span: DateSpan) -> DateControl {
    var out = dc;
    date_control_set_value(out, span);
    out
}

fn date_control_set_bounds(
    dc: DateControl&,
    has_min: bool,
    min_d: CivilDate,
    has_max: bool,
    max_d: CivilDate,
) {
    if has_min && has_max && date_cmp(min_d, max_d) > 0 {
        dc.has_min = true;
        dc.min_date = max_d;
        dc.has_max = true;
        dc.max_date = min_d;
    } else {
        dc.has_min = has_min;
        dc.min_date = min_d;
        dc.has_max = has_max;
        dc.max_date = max_d;
    }
    dc.active = date_control_bounded(dc, dc.active);
    dc.view = dc.active;
    dc.month_offset.reset(dc.view.year * 12 + dc.view.month);
}

fn with_bounds(
    dc: DateControl,
    has_min: bool,
    min_d: CivilDate,
    has_max: bool,
    max_d: CivilDate,
) -> DateControl {
    var out = dc;
    date_control_set_bounds(out, has_min, min_d, has_max, max_d);
    out
}

fn with_description(dc: DateControl, help: const u8[:]) -> DateControl {
    DateControl { help: help, ..dc }
}

fn date_control_visible_month(dc: const DateControl&, d: CivilDate, wide: bool) -> CivilDate {
    let dk = d.year * 12 + d.month;
    let vk = dc.view.year * 12 + dc.view.month;
    if wide && dk > vk {
        let nv = add_months(dc.view, 1);
        let nvk = nv.year * 12 + nv.month;
        if dk == nvk { return dc.view; }
        return add_months(d, -1);
    }
    d
}

fn date_control_month_heading(m: CivilDate, zh: bool) -> u8[>..] {
    var out: u8[>..] = [];
    if zh {
        format(out, m.year, "年", m.month, "月");
    } else {
        format(out, month_name(m.month, false), " ", m.year);
    }
    out
}

fn date_control_format_range(r: DateSpan, zh: bool, available: f32) -> u8[>..] {
    var out = date_span_label(r, zh);
    let pref = ceil(label_advance(out, 14.0)) + 82.0;
    if pref <= available {
        return out;
    }
    out.resize(0);
    if r.start.year == r.end.year {
        format(out, r.start.year, "/", r.start.month, "/", r.start.day, " – ", r.end.month, "/", r.end.day);
    } else {
        format(
            out,
            r.start.year, "/", r.start.month, "/", r.start.day,
            " – ",
            r.end.year, "/", r.end.month, "/", r.end.day,
        );
    }
    out
}

fn date_control_show(dc: DateControl&, ui: kui_ui::Ui&, grid_id: u64, wide: bool, keyboard: bool) {
    dc.open = true;
    dc.has_anchor = false;
    dc.has_draft = dc.has_value;
    dc.draft = dc.value;
    let base_day = if dc.has_value { dc.value.end } else { dc.today };
    dc.active = date_control_bounded(dc, base_day);
    dc.view = if dc.is_range && wide { add_months(dc.active, -1) } else { dc.active };
    ui.set_focus(grid_id, keyboard);
    dc.has_close_after = false;
    dc.close_after.stop();
    dc.month_offset.reset(dc.view.year * 12 + dc.view.month);
    ui.request_animation_frame();
}

fn date_control_close(dc: DateControl&, ui: kui_ui::Ui&, trig_id: u64, restore_focus: bool, keyboard: bool) {
    dc.has_close_after = false;
    dc.close_after.stop();
    if dc.is_field {
        dc.open = false;
        if restore_focus {
            ui.set_focus(trig_id, keyboard);
        }
    }
    dc.has_anchor = false;
    // Keep the last drawn range through the exit; opening resets it from the committed value.
    if !dc.is_range {
        dc.has_draft = false;
    }
    ui.request_animation_frame();
}

fn date_control_commit(
    dc: DateControl&,
    ui: kui_ui::Ui&,
    span: DateSpan,
    trig_id: u64,
    rm: bool,
    keyboard: bool,
    ev_out: DateEvent&,
) {
    let norm = date_span_new(span.start, span.end);
    if !dc.has_value || !date_span_eq(dc.value, norm) {
        if dc.has_value {
            dc.has_previous_date = true;
            dc.previous_date = dc.value.start;
        }
        dc.has_value = true;
        dc.value = norm;
        ev_out = DateEvent { changed: true, cleared: false, value: norm };
    }
    if dc.is_field && !dc.is_range && !rm {
        dc.close_after.restart(rm);
        dc.has_close_after = true;
        ui.request_animation_frame();
    } else {
        date_control_close(dc, ui, trig_id, true, keyboard);
    }
}

fn date_control_move_to(dc: DateControl&, d: CivilDate) {
    dc.active = d;
    dc.view = d;
    if dc.has_anchor {
        dc.has_draft = true;
        dc.draft = date_span_new(dc.anchor, d);
    }
}

fn date_control_day(
    dc: DateControl&,
    ui: kui_ui::Ui&,
    d: CivilDate,
    wide: bool,
    trig_id: u64,
    rm: bool,
    keyboard: bool,
    ev_out: DateEvent&,
) {
    if !date_eq(date_control_bounded(dc, d), d) { return; }
    dc.active = d;
    dc.view = date_control_visible_month(dc, d, dc.is_range && wide);
    if dc.is_range {
        if dc.has_anchor {
            let first = dc.anchor;
            dc.has_anchor = false;
            dc.has_draft = true;
            dc.draft = date_span_new(first, d);
        } else {
            dc.has_anchor = true;
            dc.anchor = d;
            dc.has_draft = true;
            dc.draft = date_span_new(d, d);
        }
        ui.request_animation_frame();
    } else {
        date_control_commit(dc, ui, date_span_new(d, d), trig_id, rm, keyboard, ev_out);
    }
}

fn date_control_preset_bounds(today: CivilDate, idx: i64) -> CivilDate, CivilDate {
    let month = CivilDate { year: today.year, month: today.month, day: 1 };
    let previous = add_months(month, -1);
    let q = ((today.month - 1) / 3) * 3 + 1;
    if idx == 0 { return today, today; }
    if idx == 1 { let y = add_days(today, -1); return y, y; }
    if idx == 2 { return add_days(today, -6), today; }
    if idx == 3 { return add_days(today, -29), today; }
    if idx == 4 { return month, today; }
    if idx == 5 { return previous, add_days(month, -1); }
    if idx == 6 { return CivilDate { year: today.year, month: q, day: 1 }, today; }
    return CivilDate { year: today.year, month: 1, day: 1 }, today;
}

fn date_control_preset_label(ui: const kui_ui::Ui&, idx: i64) -> const u8[:] {
    if idx == 0 { return tr(ui, "Today", "今天"); }
    if idx == 1 { return tr(ui, "Yesterday", "昨天"); }
    if idx == 2 { return tr(ui, "Last 7 days", "近 7 天"); }
    if idx == 3 { return tr(ui, "Last 30 days", "近 30 天"); }
    if idx == 4 { return tr(ui, "This month", "本月"); }
    if idx == 5 { return tr(ui, "Last month", "上月"); }
    if idx == 6 { return tr(ui, "This quarter", "本季度"); }
    tr(ui, "Year to date", "本年")
}

fn date_control_month_grid(
    dc: const DateControl&,
    ui: kui_ui::Ui&,
    month: CivilDate,
    live: bool,
    width: f32,
    grid_id: u64,
    edge_s: f32,
    edge_e: f32,
    cur_x: f32,
    cur_y: f32,
    has_span: bool,
    span: DateSpan,
) -> kui_ui::El {
    let p = paint_get();
    let r = surface_radius();
    let zh = ui.chinese || g_language == UiLanguage.Chinese;
    let base = kui_ui::eid_hash(dc.id_str);
    let gap_px: f32 = if dc.is_range { 0.0 } else { 4.0 };
    let cell = (width - gap_px * 6.0) / 7.0;

    let first = CivilDate { year: month.year, month: month.month, day: 1 };
    let start = add_days(first, -weekday_sun0(first));
    let week_base: f32 = civil_serial(start);
    let first_serial: f32 = civil_serial(first);
    let month_end_serial: f32 = civil_serial(CivilDate { year: month.year, month: month.month, day: days_in_month(month.year, month.month) });
    let grid_focused = ui.is_focused(grid_id);

    var grid = form_col(ui, gap_px).w_full();
    var week: i32 = 0;
    while week < 6 {
        var days = form_row(ui, gap_px).relative().w_full().h(cell);
        let week_start = week_base + week * 7.0;

        if dc.is_range && has_span && edge_e >= week_start && edge_s < week_start + 7.0 {
            let x_f = kui_ui::clampf(max(edge_s, first_serial) - week_start, 0.0, 7.0) / 7.0;
            let end_f = kui_ui::clampf(min(edge_e, month_end_serial) - week_start + 1.0, 0.0, 7.0) / 7.0;
            let span_w = max(0.0, end_f - x_f);
            if span_w > 0.001 {
                days = days.child(
                    kui_ui::div(ui)
                        .absolute()
                        .left(x_f * width)
                        .w(span_w * width)
                        .top(4.0)
                        .bottom(4.0)
                        .rounded(r)
                        .bg(p.hover)
                );
            }
        }

        if !dc.is_range && dc.has_value {
            let rel_y = cur_y - floor((week_base + 4.0) / 7.0) - week;
            if abs(rel_y) < 1.0 {
                days = days.child(
                    kui_ui::div(ui)
                        .absolute()
                        .top(rel_y * (cell + gap_px))
                        .left(cur_x * (cell + gap_px))
                        .size(cell)
                        .rounded(r)
                        .bg(p.bright)
                );
            }
        }

        var day: i32 = 0;
        while day < 7 {
            let d = add_days(start, week * 7 + day);
            if dc.is_range && month.month != d.month {
                days = days.child(kui_ui::div(ui).w(cell).h(cell).flex_none());
                day += 1;
                continue;
            }
            let enabled = date_eq(date_control_bounded(dc, d), d);
            let on = has_span && (date_eq(span.start, d) || date_eq(span.end, d));
            let dname = civil_format(d, zh);
            let cid = if live {
                date_control_day_id(dc.id_str, d)
            } else {
                kui_ui::eid_index(kui_ui::eid_child(base, "leaving-day"), civil_serial(d))
            };

            let ds_f: f32 = civil_serial(d);
            let d_week = floor((ds_f + 4.0) / 7.0);
            let cursor_on = abs(cur_x - weekday_sun0(d)) < 0.55 && abs(cur_y - d_week) < 0.55;
            let text_col = if on && (dc.is_range || cursor_on) {
                p.inverse
            } else if month.month != d.month {
                p.faint
            } else {
                p.ink
            };
            let is_today = date_eq(d, dc.today);
            let weight = if on || is_today { kui_ui::FontWeight.Medium } else { kui_ui::FontWeight.Regular };

            var b = face(ui, "", dname, cell, r, Tone.Clear)
                .id_u64(cid)
                .tab_index(-1)
                .role(kgpui::Role.GridCell)
                .selected(on)
                .relative()
                .w(cell)
                .flex_none()
                .rounded(r)
                .bg(if on && dc.is_range { p.bright } else { kgpui::transparent_black() })
                .text_color(text_col)
                .font_weight(weight)
                .child(kui_ui::text_el(ui, str(d.day)).text_size(14.0).font_weight(weight).text_color(text_col));

            if !enabled {
                b = b
                    .disabled(true)
                    .aria_description(tr(ui, "Unavailable", "不可用"))
                    .opacity(0.38)
                    .cursor(kgpui::CursorStyle.Arrow);
            } else if !on {
                b = b.hover_bg(p.hover);
            }
            if date_eq(dc.active, d) && !on && grid_focused {
                b = b.border_1().border_color(p.faint);
            }
            if is_today {
                b = b.child(
                    kui_ui::div(ui)
                        .absolute()
                        .bottom(4.0)
                        .size(4.0)
                        .rounded_full()
                        .bg(if on { p.inverse } else { p.ink })
                );
            }
            days = days.child(b);
            day += 1;
        }
        grid = grid.child(days);
        week += 1;
    }
    grid
}

fn date_control_nav_btn(
    dc: const DateControl&,
    ui: kui_ui::Ui&,
    next: bool,
    wide: bool,
    btn_id: u64,
) -> kui_ui::El {
    let p = paint_get();
    let r = surface_radius();
    let outer = if dc.is_range && wide { add_months(dc.view, 1) } else { dc.view };
    let dis = if next {
        dc.has_max && (outer.year * 12 + outer.month) >= (dc.max_date.year * 12 + dc.max_date.month)
    } else {
        dc.has_min && (dc.view.year * 12 + dc.view.month) <= (dc.min_date.year * 12 + dc.min_date.month)
    };
    let name = if next { tr(ui, "Next month", "下个月") } else { tr(ui, "Previous month", "上个月") };
    var btn = face(ui, "", name, 32.0, r, Tone.Clear)
        .id_u64(btn_id)
        .size(32.0)
        .tab_index(if dis { -1 } else { 0 })
        .disabled(dis)
        .child(
            glyph_chevron_rotated(
                ui,
                14.0,
                p.secondary,
                if next { -PI * 0.5 } else { PI * 0.5 },
            )
        );
    if dis {
        btn = btn
            .aria_description(tr(ui, "Unavailable", "不可用"))
            .opacity(0.36)
            .cursor(kgpui::CursorStyle.Arrow);
    } else {
        btn = btn.hover_bg(p.hover);
    }
    btn
}

fn date_control_month_strip(
    dc: const DateControl&,
    ui: kui_ui::Ui&,
    month: CivilDate,
    second: bool,
    offset: f32,
    width: f32,
    wide: bool,
    grid_id: u64,
    prev_id: u64,
    next_id: u64,
    today_id: u64,
    edge_s: f32,
    edge_e: f32,
    cur_x: f32,
    cur_y: f32,
    has_span: bool,
    span: DateSpan,
) -> kui_ui::El {
    let p = paint_get();
    let zh = ui.chinese || g_language == UiLanguage.Chinese;
    let old = add_months(month, if offset > 0.0 { -1 } else { 1 });
    let sign: f32 = if offset > 0.0 { 1.0 } else { -1.0 };
    let head_sz: f32 = if dc.is_range { 14.0 } else { 16.0 };

    var heading = kui_ui::div(ui)
        .relative()
        .flex_1()
        .min_w_0()
        .text_size(head_sz)
        .font_weight(kui_ui::FontWeight.Medium);
    if abs(offset) > 0.001 {
        heading = heading.child(
            kui_ui::div(ui)
                .absolute()
                .left((offset - sign) * 12.0)
                .opacity(abs(offset))
                .child(
                    kui_ui::text_el(ui, date_control_month_heading(old, zh))
                        .text_size(head_sz)
                        .font_medium()
                        .text_color(p.ink)
                        .whitespace_nowrap()
                )
        );
    }
    heading = heading.child(
        kui_ui::div(ui)
            .relative()
            .left(offset * 12.0)
            .opacity(1.0 - abs(offset))
            .child(
                kui_ui::text_el(ui, date_control_month_heading(month, zh))
                    .text_size(head_sz)
                    .font_medium()
                    .text_color(p.ink)
                    .whitespace_nowrap()
            )
    );

    var head = if dc.is_range {
        var rh = form_row(ui, 8.0)
            .relative()
            .w_full()
            .h(32.0)
            .justify_center()
            .child(heading.flex_none());
        if !second {
            rh = rh.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(0.0)
                    .top(0.0)
                    .child(date_control_nav_btn(dc, ui, false, wide, prev_id))
            );
        }
        if second || !wide {
            rh = rh.child(
                kui_ui::div(ui)
                    .absolute()
                    .right(0.0)
                    .top(0.0)
                    .child(date_control_nav_btn(dc, ui, true, wide, next_id))
            );
        }
        rh
    } else {
        let controls = form_row(ui, 2.0)
            .flex_none()
            .child(form_button(ui, today_id, tr(ui, "Today", "今天")))
            .child(date_control_nav_btn(dc, ui, false, wide, prev_id))
            .child(date_control_nav_btn(dc, ui, true, wide, next_id));
        if width < 260.0 {
            form_col(ui, 4.0)
                .w_full()
                .child(heading.flex_none())
                .child(form_row(ui, 0.0).w_full().justify_end().child(controls))
        } else {
            form_row(ui, 8.0)
                .h(34.0)
                .w_full()
                .justify_between()
                .child(heading)
                .child(controls)
        }
    };
    head = head.id_u64(date_control_head_id(dc.id_str, second));

    let gap_px: f32 = if dc.is_range { 0.0 } else { 4.0 };
    let cell = (width - gap_px * 6.0) / 7.0;
    let wdays_en: const u8[:][7] = ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"];
    let wdays_zh: const u8[:][7] = ["日", "一", "二", "三", "四", "五", "六"];
    var labels = form_row(ui, gap_px)
        .h(if dc.is_range { 28.0 } else { 24.0 })
        .w_full();
    var wi: i64 = 0;
    while wi < 7 {
        let wlbl = if zh { wdays_zh[wi] } else { wdays_en[wi] };
        labels = labels.child(
            kui_ui::div(ui)
                .id_u64(date_control_weekday_id(dc.id_str, second, wi))
                .w(cell)
                .flex_none()
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui_ui::text_el(ui, wlbl).text_size(12.0).text_color(p.faint).text_center())
        );
        wi += 1;
    }
    if !dc.is_range {
        labels = labels.mt(14.0).mb(6.0);
    }

    let travel: f32 = if dc.is_range { 48.0 } else { width };
    var panes = kui_ui::div(ui).relative().w_full().overflow_hidden();
    if abs(offset) > 0.0001 {
        panes = panes.child(
            kui_ui::div(ui)
                .absolute()
                .top(0.0)
                .left((offset - sign) * (if dc.is_range { 36.0 } else { travel }))
                .w_full()
                .opacity(if dc.is_range { abs(offset) } else { 1.0 })
                .child(date_control_month_grid(dc, ui, old, false, width, grid_id, edge_s, edge_e, cur_x, cur_y, has_span, span))
        );
    }
    panes = panes.child(
        kui_ui::div(ui)
            .relative()
            .left(offset * travel)
            .w_full()
            .opacity(if dc.is_range { 1.0 - abs(offset) } else { 1.0 })
            .child(date_control_month_grid(dc, ui, month, true, width, grid_id, edge_s, edge_e, cur_x, cur_y, has_span, span))
    );

    form_col(ui, 0.0)
        .w(width)
        .max_w(max(1.0, ui.viewport_w))
        .child(head)
        .child(labels)
        .child(panes)
}

fn date_control_scan_pane_days(
    dc: DateControl&,
    ui: kui_ui::Ui&,
    month: CivilDate,
    wide: bool,
    trig_id: u64,
    rm: bool,
    ev_out: DateEvent&,
) -> bool {
    let first = CivilDate { year: month.year, month: month.month, day: 1 };
    let start = add_days(first, -weekday_sun0(first));
    let mouse_moved = ui.has_mouse_move();
    var idx: i32 = 0;
    while idx < 42 {
        let d = add_days(start, idx);
        if dc.is_range && d.month != month.month {
            idx += 1;
            continue;
        }
        let enabled = date_eq(date_control_bounded(dc, d), d);
        if enabled {
            let cid = date_control_day_id(dc.id_str, d);
            if ui.was_clicked(cid) {
                date_control_day(dc, ui, d, wide, trig_id, rm, ui.click_from_keyboard, ev_out);
                return true;
            }
            if dc.is_range && dc.has_anchor && mouse_moved && ui.is_hovered(cid) {
                dc.has_draft = true;
                dc.draft = date_span_new(dc.anchor, d);
                ui.request_animation_frame();
            }
        }
        idx += 1;
    }
    false
}

fn date_control_render(dc: DateControl&, ui: kui_ui::Ui&) -> kui_ui::El, DateEvent {
    let p = paint_get();
    let rm = disabled_motion() || ui.reduced_motion;
    let zh = ui.chinese || g_language == UiLanguage.Chinese;
    let vw = ui.viewport_w;
    let compact = vw < 728.0;
    let wide = !compact;

    let base = kui_ui::eid_hash(dc.id_str);
    let trig_id = kui_ui::eid_child(base, "open");
    let grid_id = kui_ui::eid_child(base, "grid");
    let prev_id = kui_ui::eid_child(base, "prev");
    let next_id = kui_ui::eid_child(base, "next");
    let today_id = kui_ui::eid_child(base, "today");
    let clear_id = kui_ui::eid_child(base, "clear-date");
    let cancel_id = kui_ui::eid_child(base, "cancel");
    let apply_id = kui_ui::eid_child(base, "apply");
    let range_trig_slot_id = kui_ui::eid_child(base, "range-trig-slot");
    let range_sum_slot_id = kui_ui::eid_child(base, "range-sum-slot");
    let range_exit_id = kui_ui::eid_child(base, "range-exit");

    if dc.reveal.panel_id == 0 {
        dc.reveal = form_reveal_new(!dc.is_field, kui_ui::eid_child(base, "reveal"));
    }
    if dc.is_field {
        dc.reveal.bind_anchor(trig_id);
    }

    var ev = DateEvent {
        changed: false,
        cleared: false,
        value: dc.value,
    };

    // Check 0.30s post-pick auto-close timer for DatePicker.
    if dc.has_close_after {
        let elapsed, active = dc.close_after.time(0.30, rm);
        if elapsed >= 0.30 {
            date_control_close(dc, ui, trig_id, true, false);
        } else if active {
            ui.request_animation_frame();
        }
    }

    let was_open = dc.open;
    let outer_m = if dc.is_range && wide { add_months(dc.view, 1) } else { dc.view };
    let prev_disabled = dc.has_min && (dc.view.year * 12 + dc.view.month) <= (dc.min_date.year * 12 + dc.min_date.month);
    let next_disabled = dc.has_max && (outer_m.year * 12 + outer_m.month) >= (dc.max_date.year * 12 + dc.max_date.month);

    // --- Event handling ---
    let trig_clicked = ui.was_clicked(trig_id) || (dc.is_range && ui.was_clicked(range_trig_slot_id));
    if !was_open {
        let trig_open_key = ui.is_focused(trig_id) && (ui.key_pressed_named("Down") || date_activate(ui));
        let exit_reopen = dc.is_range && ui.was_clicked(range_exit_id) && dc.reveal.anchor_bounds().contains(ui.mouse_pos);
        if dc.is_field && (trig_clicked || trig_open_key || exit_reopen) {
            date_control_show(dc, ui, grid_id, wide, ui.click_from_keyboard || trig_open_key);
        }
    } else {
        let trig_b = ui.bounds_of(trig_id);
        let panel_b = ui.bounds_of(dc.reveal.panel_id);
        let has_bounds = (trig_b.size.width > 0.0 || trig_b.size.height > 0.0)
            || (panel_b.size.width > 0.0 || panel_b.size.height > 0.0);
        let outside_down = dc.is_field && has_bounds && ui.mouse_down_outside2(trig_b, panel_b);

        if outside_down {
            date_control_close(dc, ui, trig_id, true, false);
        } else if dc.is_field && trig_clicked {
            date_control_close(dc, ui, trig_id, true, ui.click_from_keyboard);
        } else if dc.is_field && ui.key_pressed_named("Escape") {
            date_control_close(dc, ui, trig_id, true, true);
        } else if !dc.is_range && ui.was_clicked(today_id) {
            date_control_day(dc, ui, dc.today, wide, trig_id, rm, ui.click_from_keyboard, ev);
        } else if dc.is_field && !dc.is_range && ui.was_clicked(clear_id) {
            if dc.has_value {
                dc.has_value = false;
                ev = DateEvent { changed: true, cleared: true, value: dc.value };
            }
            date_control_close(dc, ui, trig_id, true, ui.click_from_keyboard);
        } else if dc.is_range && ui.was_clicked(cancel_id) {
            date_control_close(dc, ui, trig_id, true, ui.click_from_keyboard);
        } else if dc.is_range && ui.was_clicked(apply_id) {
            if dc.has_draft {
                date_control_commit(dc, ui, dc.draft, trig_id, rm, ui.click_from_keyboard, ev);
            }
        } else if !prev_disabled && ui.was_clicked(prev_id) {
            date_control_move_to(dc, date_control_bounded(dc, add_months(dc.view, -1)));
        } else if !next_disabled && ui.was_clicked(next_id) {
            date_control_move_to(dc, date_control_bounded(dc, add_months(dc.view, 1)));
        } else {
            var handled = false;
            if dc.is_range {
                var pi: i64 = 0;
                while pi < 8 {
                    if ui.was_clicked(date_control_preset_id(dc.id_str, pi)) {
                        let ps, pe = date_control_preset_bounds(dc.today, pi);
                        let chosen = date_span_new(date_control_bounded(dc, ps), date_control_bounded(dc, pe));
                        dc.has_anchor = false;
                        dc.active = chosen.end;
                        dc.view = if compact { chosen.end } else { add_months(chosen.end, -1) };
                        dc.has_draft = true;
                        dc.draft = chosen;
                        handled = true;
                        break;
                    }
                    pi += 1;
                }
            }
            if !handled {
                handled = date_control_scan_pane_days(dc, ui, dc.view, wide, trig_id, rm, ev);
            }
            if !handled && dc.is_range && wide {
                handled = date_control_scan_pane_days(dc, ui, add_months(dc.view, 1), wide, trig_id, rm, ev);
            }
            if !handled && ui.is_focused(grid_id) {
                let next_d, moved = date_cursor_key(ui, dc.active);
                if moved {
                    let bounded_d = date_control_bounded(dc, next_d);
                    let wanted_v = date_control_visible_month(dc, bounded_d, dc.is_range && wide);
                    date_control_move_to(dc, bounded_d);
                    dc.view = wanted_v;
                    ui.set_focus(grid_id, true);
                } else if date_activate(ui) {
                    date_control_day(dc, ui, dc.active, wide, trig_id, rm, true, ev);
                }
            }
        }
    }

    // --- Sample reveal & spring states ---
    let progress = if dc.is_range {
        dc.reveal.range_progress(ui, dc.open)
    } else {
        dc.reveal.sample(ui, dc.open, 0.26, 0.14)
    };

    let target_m: f32 = dc.view.year * 12 + dc.view.month;
    let cur_m_val, _ = dc.month_offset.value(rm);
    if abs(target_m - cur_m_val) > 2.0 {
        let dir: f32 = if target_m > cur_m_val { 1.0 } else { -1.0 };
        dc.month_offset.reset(target_m - dir);
    }
    dc.month_offset.duration(target_m, 0.42, rm);
    let m_val, m_active = dc.month_offset.value(rm);
    if m_active { ui.request_animation_frame(); }
    let offset = kui_ui::clampf(target_m - m_val, -1.0, 1.0);

    let has_span = if dc.is_range && dc.open {
        dc.has_draft || dc.has_value
    } else {
        dc.has_value
    };
    let span = if dc.is_range && dc.open && dc.has_draft {
        dc.draft
    } else {
        dc.value
    };

    var edge_s: f32 = 0.0;
    var edge_e: f32 = 0.0;
    var cur_x: f32 = 0.0;
    var cur_y: f32 = 0.0;
    if has_span {
        let s_target: f32 = civil_serial(span.start);
        let e_target: f32 = civil_serial(span.end);
        let es_now, _ = dc.edge_start.value(rm);
        let ee_now, _ = dc.edge_end.value(rm);
        if !dc.edges_init || abs(es_now - s_target) > 65.0 { dc.edge_start.reset(s_target); }
        if !dc.edges_init || abs(ee_now - e_target) > 65.0 { dc.edge_end.reset(e_target); }
        dc.edges_init = true;
        dc.edge_start.duration(s_target, 0.40, rm);
        dc.edge_end.duration(e_target, 0.40, rm);
        let es_v, es_a = dc.edge_start.value(rm);
        let ee_v, ee_a = dc.edge_end.value(rm);
        if es_a || ee_a { ui.request_animation_frame(); }
        edge_s = es_v;
        edge_e = ee_v;

        let end_d = span.end;
        let end_sf: f32 = civil_serial(end_d);
        let target_x: f32 = weekday_sun0(end_d);
        let target_y = floor((end_sf + 4.0) / 7.0);
        let cy_now, _ = dc.cursor_y.value(rm);
        if !dc.cursor_init || abs(cy_now - target_y) > 6.0 {
            dc.cursor_x.reset(target_x);
            dc.cursor_y.reset(target_y);
        }
        dc.cursor_init = true;
        dc.cursor_x.duration(target_x, 0.42, rm);
        dc.cursor_y.duration(target_y, 0.42, rm);
        let cx_v, cx_a = dc.cursor_x.value(rm);
        let cy_v, cy_a = dc.cursor_y.value(rm);
        if cx_a || cy_a { ui.request_animation_frame(); }
        cur_x = cx_v;
        cur_y = cy_v;
    }

    let available = max(1.0, vw - 16.0);
    var title_buf: u8[>..] = [];
    if dc.has_value {
        if dc.is_range {
            title_buf = date_control_format_range(dc.value, zh, available);
        } else {
            title_buf = civil_format(dc.value.start, zh);
        }
    } else {
        title_buf.append(tr(ui, "Select date", "选择日期"));
    }

    let flying = dc.is_range && (if dc.open { progress < 1.0 } else { progress > 0.0 });
    var displayed_buf: u8[>..] = [];
    if dc.is_range && dc.open {
        if dc.has_draft {
            displayed_buf = date_control_format_range(dc.draft, zh, available);
        } else {
            displayed_buf.append(tr(ui, "No dates", "未选日期"));
        }
    } else {
        displayed_buf.append(title_buf);
    }

    let direction: f32 = if dc.has_previous_date && dc.has_value && date_cmp(dc.value.start, dc.previous_date) < 0 {
        -1.0
    } else {
        1.0
    };

    var value_label_idx: i32 = -1;
    if dc.is_field {
        var vl = rolling_value_label(dc.value_label, ui, displayed_buf, direction);
        if dc.is_range {
            vl = vl
                .font_medium()
                .text_color(p.ink)
                .text_size(14.0)
                .line_height(20.0)
                .whitespace_nowrap();
        }
        value_label_idx = vl.idx;
    }

    let closed_w = min(available, max(220.0, ceil(label_advance(title_buf, 14.0)) + 82.0));
    let open_width: f32 = if compact { min(352.0, available) } else { 712.0 };
    let section_w: f32 = if dc.is_range {
        closed_w
    } else if dc.is_field {
        min(340.0, available)
    } else {
        min(328.0, available)
    };

    var root = form_section(ui, section_w)
        .relative()
        .id_u64(base);

    if dc.is_field {
        if dc.label.len > 0 {
            root = root.child(kui_ui::text_el(ui, dc.label).text_size(14.0).line_height(20.0).text_color(p.ink));
        }

        var val_slot = kui_ui::div(ui)
            .flex_1()
            .min_w_0()
            .overflow_hidden()
            .whitespace_nowrap()
            .h(20.0)
            .relative();
        if dc.is_range {
            val_slot = val_slot.id_u64(range_trig_slot_id);
        }
        if (!dc.is_range || (!dc.open && !flying)) && value_label_idx >= 0 {
            val_slot = val_slot.child(kui_ui::El { idx: value_label_idx, ui: ui });
            value_label_idx = -1;
        }

        var trig = form_field(ui, trig_id, title_buf)
            .relative()
            .w_full()
            .gap(9.0)
            .expanded(dc.open)
            .child(kui_ui::div(ui).flex_none().size(16.0).child(calendar_mark(ui, p.faint)))
            .child(val_slot)
            .child(
                kui_ui::div(ui)
                    .flex_none()
                    .size(16.0)
                    .child(glyph_chevron_rotated(ui, 16.0, p.faint, PI * progress))
            );
        if dc.is_range {
            trig = trig
                .h(44.0)
                .opacity(kui_ui::clamp01(1.0 - progress * 1.6))
                .overflow_hidden()
                .tab_index(if dc.open { -1 } else { 0 });
        }
        root = root.child(trig);
    }

    if dc.open || progress > 0.0 {
        let ab = dc.reveal.anchor_bounds();
        let pop_width: f32 = if vw <= 360.0 {
            let aw = if ab.size.width > 1.0 { ab.size.width } else { section_w };
            min(max(1.0, aw), available)
        } else {
            320.0
        };
        let pad_px: f32 = if dc.is_range {
            if compact { 8.0 } else { 10.0 }
        } else if dc.is_field && vw > 360.0 {
            16.0
        } else {
            12.0
        };
        let grid_width: f32 = if dc.is_range {
            if compact {
                kui_ui::clampf(floor((open_width - 24.0) / 7.0), 1.0, 42.0) * 7.0
            } else {
                252.0
            }
        } else if dc.is_field {
            max(1.0, pop_width - pad_px * 2.0 - 2.0)
        } else {
            max(1.0, section_w - pad_px * 2.0 - 2.0)
        };

        var body = form_panel(ui)
            .id_u64(grid_id)
            .role(kgpui::Role.Grid)
            .aria_label(dc.label)
            .tab_index(0)
            .p(pad_px);
        if dc.is_range {
            body = body.border(0.0).bg(kgpui::transparent_black()).relative();
        } else {
            body = body.shadow_lg();
        }

        var layout = if compact { form_col(ui, 8.0) } else { form_row(ui, 8.0).items_start() };
        if dc.is_range {
            var presets = if compact {
                form_row(ui, 4.0).w_full().overflow_x_scroll()
            } else {
                form_col(ui, 2.0).flex_none()
            };
            var pi: i64 = 0;
            while pi < 8 {
                let ps, pe = date_control_preset_bounds(dc.today, pi);
                let chosen = date_span_new(date_control_bounded(dc, ps), date_control_bounded(dc, pe));
                var pb = form_button(ui, date_control_preset_id(dc.id_str, pi), date_control_preset_label(ui, pi));
                if dc.has_draft && date_span_eq(dc.draft, chosen) {
                    pb = pb.bg(p.hover);
                }
                presets = presets.child(pb);
                pi += 1;
            }
            layout = layout.child(presets);
        }

        var months = form_row(ui, 24.0)
            .justify_center()
            .items_start()
            .min_w_0()
            .child(
                date_control_month_strip(
                    dc, ui, dc.view, false, offset, grid_width, wide,
                    grid_id, prev_id, next_id, today_id,
                    edge_s, edge_e, cur_x, cur_y, has_span, span,
                )
            );
        if dc.is_range && wide {
            months = months.child(
                date_control_month_strip(
                    dc, ui, add_months(dc.view, 1), true, offset, grid_width, wide,
                    grid_id, prev_id, next_id, today_id,
                    edge_s, edge_e, cur_x, cur_y, has_span, span,
                )
            );
        }
        body = body.child(layout.child(months));

        if dc.is_range {
            let cancel_lbl = tr(ui, "Cancel", "取消");
            let apply_lbl = tr(ui, "Apply", "应用");
            let actions_w = ceil(label_advance(cancel_lbl, 14.0)) + ceil(label_advance(apply_lbl, 14.0)) + 36.0 + 8.0;
            let summary_w: f32 = if dc.has_draft {
                ceil(label_advance(date_control_format_range(dc.draft, zh, available), 14.0))
            } else {
                0.0
            };
            let stack = summary_w + 8.0 + actions_w > open_width - 2.0 * pad_px - 2.0;

            var sum_slot = kui_ui::div(ui)
                .id_u64(range_sum_slot_id)
                .relative()
                .h(20.0)
                .w_full()
                .overflow_hidden();
            if !flying && dc.open && value_label_idx >= 0 {
                sum_slot = sum_slot.child(kui_ui::El { idx: value_label_idx, ui: ui });
                value_label_idx = -1;
            }

            var summary = form_col(ui, 0.0).child(sum_slot);
            if !stack { summary = summary.flex_1(); }
            if dc.has_draft {
                var days_buf: u8[>..] = [];
                format(days_buf, date_span_days(dc.draft), " ", tr(ui, "days", "天"));
                summary = summary.child(form_hint(ui, days_buf));
            }

            let actions = form_row(ui, 8.0)
                .justify_end()
                .flex_none()
                .child(form_button(ui, cancel_id, cancel_lbl))
                .child(form_button(ui, apply_id, apply_lbl).bg(p.bright).text_color(p.inverse));

            let footer = if stack {
                form_col(ui, 6.0).w_full().child(summary).child(actions)
            } else {
                form_row(ui, 8.0).w_full().justify_between().child(summary).child(actions)
            };
            body = body.child(footer);

            if !dc.open {
                body = body.child(
                    kui_ui::div(ui)
                        .id_u64(range_exit_id)
                        .absolute()
                        .inset_0()
                );
            }
        }

        if dc.is_field && !dc.is_range {
            var status_buf: u8[>..] = [];
            if dc.has_value {
                format(status_buf, tr(ui, "Selected", "已选择"), " ", civil_format(dc.value.start, zh));
            } else {
                status_buf.append(tr(ui, "Choose a day", "选择一天"));
            }
            body = body.child(
                form_row(ui, 8.0)
                    .w_full()
                    .justify_between()
                    .mt(6.0)
                    .pt(10.0)
                    .border_t_1()
                    .border_color(p.line)
                    .child(
                        form_button(ui, clear_id, tr(ui, "Clear", "清除"))
                            .h(25.0)
                            .text_size(12.0)
                    )
                    .child(form_hint(ui, status_buf))
            );
        }

        let rb = ui.bounds_of(base);
        let p_origin = if rb.size.width > 0.0 || rb.size.height > 0.0 {
            rb.origin
        } else {
            kgpui::Point { x: -1000000.0, y: -1000000.0 }
        };

        if dc.is_range {
            var moving_idx: i32 = -1;
            if value_label_idx >= 0 {
                let from_b = ui.bounds_of(range_trig_slot_id);
                let raw_to = ui.bounds_of(range_sum_slot_id);
                let to_b = if raw_to.size.width > 0.0 { raw_to } else { from_b };
                let avail_w = max(1.0, vw - 16.0);
                let avail_h = max(1.0, ui.viewport_h - 16.0);
                let morph_w = min(open_width, avail_w);
                let target_left = kui_ui::clampf(ab.origin.x, 8.0, max(8.0, vw - morph_w - 8.0));
                let shell_x = ab.origin.x + (target_left - ab.origin.x) * progress;
                let full_h = if dc.reveal.height > 1.0 { dc.reveal.height + 2.0 } else { 400.0 };
                let cur_h = ab.size.height + (min(full_h, avail_h) - ab.size.height) * progress;
                let shell_y = min(max(8.0, ab.origin.y), max(8.0, ui.viewport_h - 8.0 - cur_h));
                let fx = from_b.origin.x + (to_b.origin.x - from_b.origin.x) * progress;
                let fy = from_b.origin.y + (to_b.origin.y - from_b.origin.y) * progress;
                let fw = max(1.0, from_b.size.width + (to_b.size.width - from_b.size.width) * progress);
                let fl = kui_ui::div(ui)
                    .absolute()
                    .left(fx - shell_x)
                    .top(fy - shell_y)
                    .w(fw)
                    .h(20.0)
                    .overflow_hidden()
                    .child(kui_ui::El { idx: value_label_idx, ui: ui });
                moving_idx = fl.idx;
            }
            root = root.child(
                form_reveal_over_trigger(dc.reveal, ui, body, progress, dc.open, open_width, moving_idx, p_origin)
            );
        } else if dc.is_field {
            root = root.child(
                form_reveal_popup(dc.reveal, ui, body, progress, dc.open, pop_width, 407.0, 8.0, p_origin)
            );
        } else {
            root = root.child(
                form_reveal_wrap(dc.reveal, ui, body, progress, dc.open, 300.0, 8.0)
            );
        }
    }

    if dc.help.len > 0 {
        root = root.child(form_hint(ui, dc.help).opacity(1.0 - progress));
    }
    if dc.is_range && dc.has_value {
        var sel_buf: u8[>..] = [];
        format(sel_buf, date_span_days(dc.value), " ", tr(ui, "days selected", "天已选"));
        root = root.child(form_hint(ui, sel_buf).opacity(1.0 - progress));
    }
    return root, ev;
}
