// BookingPill — Reserve a table through one expanding, keyboard-accessible morphing pill control.
// Source-to-source pure-K port of KUI `registry/src/components/booking_pill.rs` & `extra_story/booking_pill.rs`.

namespace kui_booking_pill;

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
import foundation.init;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;
import primitives.form_chrome;
import primitives.form_dates;
import primitives.presentation;

let STEP_SECONDS: f32 = 0.42;
let CELL: f32 = 52.0;

enum BookingStep {
    Start,
    Party,
    Date,
    Time,
    Review,
    Booked,
}

enum BookingHourCycle {
    Twelve,
    TwentyFour,
}

enum BookingEvent {
    None,
    StepChanged,
    ConfirmRequested,
}

enum AvailabilityRule {
    AllOpen,
    Olea,
    Custom,
}

struct Booking {
    date: kui::CivilDate = kui::CivilDate { year: 2026, month: 9, day: 21 },
    minute_of_day: i32 = 1170,
    party_size: i32 = 2,
}

fn step_order(s: BookingStep) -> i32 {
    match s {
        Start => 0,
        Party => 1,
        Date => 2,
        Time => 3,
        Review => 4,
        Booked => 5,
    }
}

fn step_previous(s: BookingStep) -> BookingStep {
    match s {
        Start => BookingStep.Start,
        Party => BookingStep.Start,
        Date => BookingStep.Party,
        Time => BookingStep.Date,
        Review => BookingStep.Time,
        Booked => BookingStep.Start,
    }
}

struct StripDrag {
    active: bool = false,
    start_x: f32 = 0.0,
    last_x: f32 = 0.0,
    last_secs: f64 = 0.0,
    origin: f32 = 0.0,
    velocity: f32 = 0.0,
    moved: bool = false,
}

struct BookingPill {
    id_str: const u8[:] = "booking-pill",
    venue: const u8[:] = "Olea",
    detail: const u8[:] = "",
    label: const u8[:] = "Book a table",
    custom_label: bool = false,
    start: kui::CivilDate = kui::CivilDate { year: 2026, month: 9, day: 21 },
    day_count: i64 = 21,
    times: i32[..32] = [],
    avail_rule: AvailabilityRule = AvailabilityRule.AllOpen,
    // Per-day bitmask (bit t = slot t free) built by rebuild_slots()
    free_bits: u32[..366] = [],
    // Custom availability filters for hosts/tests
    custom_day_blocked: bool[..366] = [],
    custom_time_blocked: bool[..32] = [],
    custom_override_mask: u32[..366] = [],
    custom_override_val: u32[..366] = [],
    min_party: i32 = 1,
    max_party: i32 = 12,
    default_party: i32 = 2,
    party: i32 = 2,
    day: i64 = 0,
    has_time: bool = false,
    time_idx: i64 = 0,
    preferred: i32 = 1170, // 19:30
    cycle: BookingHourCycle = BookingHourCycle.Twelve,
    step: BookingStep = BookingStep.Start,
    request_focus: bool = false,
    focus_keyboard: bool = false,
    generation: u64 = 0,
    host_confirm: bool = false,
    pending: bool = false,
    pending_start: f64 = 0.0,
    pending_gen: u64 = 0,
    error_buf: u8[..256] = [],
    has_error: bool = false,
    width_slide: kui_ui::Slide = kui_ui::Slide {},
    height_slide: kui_ui::Slide = kui_ui::Slide {},
    radius_slide: kui_ui::Slide = kui_ui::Slide {},
    face_step: BookingStep = BookingStep.Start,
    face_w: f32 = 0.0,
    face_h: f32 = 0.0,
    width_limit: f32 = 0.0,
    direction: f32 = 1.0,
    entered: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    count_rn: kui::RollingNumber = kui::RollingNumber {},
    strip: kui_ui::Slide = kui_ui::Slide {},
    strip_w: f32 = 0.0,
    drag: StripDrag = StripDrag {},
    // Pending events for host observation
    step_changed: bool = false,
    last_step_changed: BookingStep = BookingStep.Start,
    confirm_requested: bool = false,
}

fn olea_slot_available(d: kui::CivilDate, minute: i32, party: i32) -> bool {
    let wd = kui::weekday_sun0(d);
    if wd == 1 { return false; }
    if minute >= 1200 && minute <= 1260 { return false; }
    if party > 6 && minute > 1200 { return false; }
    true
}

fn slot_bit_is_free(s: const BookingPill&, day_i: i64, time_i: i64) -> bool {
    if day_i < 0 || day_i >= s.free_bits.len || time_i < 0 || time_i >= s.times.len {
        return false;
    }
    ((s.free_bits[day_i] >> (time_i as u32)) & 1) != 0
}

fn any_free_on_day(s: const BookingPill&, day_i: i64) -> bool {
    if day_i < 0 || day_i >= s.free_bits.len { return false; }
    s.free_bits[day_i] != 0
}

fn count_free_on_day(s: const BookingPill&, day_i: i64) -> i64 {
    if day_i < 0 || day_i >= s.free_bits.len { return 0; }
    var n: i64 = 0;
    var ti: i64 = 0;
    while ti < s.times.len {
        if slot_bit_is_free(s, day_i, ti) { n += 1; }
        ti += 1;
    }
    n
}

fn rebuild_slots(s: BookingPill&) {
    s.free_bits.resize(0);
    var di: i64 = 0;
    while di < s.day_count {
        let date = kui::add_days(s.start, di as i32);
        var mask: u32 = 0;
        var ti: i64 = 0;
        while ti < s.times.len {
            let mins = s.times[ti];
            var avail = true;
            if s.avail_rule == AvailabilityRule.Olea {
                avail = olea_slot_available(date, mins, s.party);
            }
            if di < s.custom_day_blocked.len && s.custom_day_blocked[di] {
                avail = false;
            }
            if ti < s.custom_time_blocked.len && s.custom_time_blocked[ti] {
                avail = false;
            }
            if di < s.custom_override_mask.len {
                let bit: u32 = (1 as u32) << (ti as u32);
                if (s.custom_override_mask[di] & bit) != 0 {
                    avail = (s.custom_override_val[di] & bit) != 0;
                }
            }
            if avail {
                mask = mask | ((1 as u32) << (ti as u32));
            }
            ti += 1;
        }
        s.free_bits.push(mask);
        di += 1;
    }
}

fn nearest_time(s: const BookingPill&, day_i: i64, preferred_min: i32) -> i64, bool {
    var best_idx: i64 = -1;
    var best_diff: i32 = 999999;
    var ti: i64 = 0;
    while ti < s.times.len {
        if slot_bit_is_free(s, day_i, ti) {
            let diff = abs(s.times[ti] - preferred_min);
            if best_idx < 0 || diff < best_diff {
                best_idx = ti;
                best_diff = diff;
            }
        }
        ti += 1;
    }
    if best_idx >= 0 { return best_idx, true; }
    return 0, false;
}

fn reset_selection(s: BookingPill&) {
    rebuild_slots(s);
    var chosen_day: i64 = 0;
    var di: i64 = 0;
    while di < s.day_count {
        if any_free_on_day(s, di) {
            chosen_day = di;
            break;
        }
        di += 1;
    }
    s.day = chosen_day;
    let ti, found = nearest_time(s, s.day, s.preferred);
    s.has_time = found;
    s.time_idx = ti;
    s.strip.reset(s.day);
}

fn new(venue: const u8[:], start: kui::CivilDate) -> BookingPill {
    var pill = BookingPill {
        id_str: "booking-pill",
        venue: venue,
        detail: "",
        label: "Book a table",
        custom_label: false,
        start: start,
        day_count: 21,
        times: [],
        avail_rule: AvailabilityRule.AllOpen,
        free_bits: [],
        custom_day_blocked: [],
        custom_time_blocked: [],
        custom_override_mask: [],
        custom_override_val: [],
        min_party: 1,
        max_party: 12,
        default_party: 2,
        party: 2,
        day: 0,
        has_time: false,
        time_idx: 0,
        preferred: 1170,
        cycle: BookingHourCycle.Twelve,
        step: BookingStep.Start,
        request_focus: false,
        focus_keyboard: false,
        generation: 0,
        host_confirm: false,
        pending: false,
        pending_start: 0.0,
        pending_gen: 0,
        error_buf: [],
        has_error: false,
        width_slide: kui_ui::slide_new(164.0),
        height_slide: kui_ui::slide_new(52.0),
        radius_slide: kui_ui::slide_new(26.0),
        face_step: BookingStep.Start,
        face_w: 0.0,
        face_h: 0.0,
        width_limit: 0.0,
        direction: 1.0,
        entered: kui_ui::phase_clock_new(),
        count_rn: kui::rolling_number_new(2.0, false),
        strip: kui_ui::slide_new(0.0),
        strip_w: 0.0,
        drag: StripDrag {},
        step_changed: false,
        last_step_changed: BookingStep.Start,
        confirm_requested: false,
    };
    var ti: i32 = 34;
    while ti < 46 {
        pill.times.push((ti / 2) * 60 + (ti % 2) * 30);
        ti += 1;
    }
    reset_selection(pill);
    pill
}

fn with_id(p: BookingPill, id: const u8[:]) -> BookingPill {
    BookingPill { id_str: id, ..p }
}

fn with_label(p: BookingPill, label: const u8[:]) -> BookingPill {
    BookingPill { label: label, custom_label: true, ..p }
}

fn with_venue_detail(p: BookingPill, detail: const u8[:]) -> BookingPill {
    BookingPill { detail: detail, ..p }
}

fn with_days(p: BookingPill, days: i64) -> BookingPill {
    var out = p;
    out.day_count = max(1, min(366, days));
    reset_selection(out);
    out
}

fn with_times(p: BookingPill, times_in: const i32[:]) -> BookingPill {
    var out = p;
    out.times.resize(0);
    var i: i64 = 0;
    while i < times_in.len && out.times.len < 32 {
        let m = ((times_in[i] % 1440) + 1440) % 1440;
        var dup = false;
        var j: i64 = 0;
        while j < out.times.len {
            if out.times[j] == m { dup = true; break; }
            j += 1;
        }
        if !dup { out.times.push(m); }
        i += 1;
    }
    reset_selection(out);
    out
}

fn with_preferred_time(p: BookingPill, minute_of_day: i32) -> BookingPill {
    var out = p;
    out.preferred = ((minute_of_day % 1440) + 1440) % 1440;
    let ti, found = nearest_time(out, out.day, out.preferred);
    out.has_time = found;
    out.time_idx = ti;
    out
}

fn with_party_range(p: BookingPill, lo: i32, hi: i32) -> BookingPill {
    var out = p;
    out.min_party = max(1, min(lo, hi));
    out.max_party = max(1, max(lo, hi));
    out.default_party = max(out.min_party, min(out.max_party, out.default_party));
    out.party = out.default_party;
    out.count_rn = kui::rolling_number_new(out.party, false);
    reset_selection(out);
    out
}

fn with_default_party(p: BookingPill, party: i32) -> BookingPill {
    var out = p;
    out.default_party = max(out.min_party, min(out.max_party, party));
    out.party = out.default_party;
    out.count_rn = kui::rolling_number_new(out.party, false);
    reset_selection(out);
    out
}

fn with_olea_availability(p: BookingPill) -> BookingPill {
    var out = p;
    out.avail_rule = AvailabilityRule.Olea;
    reset_selection(out);
    out
}

fn with_host_confirm(p: BookingPill, enabled: bool = true) -> BookingPill {
    BookingPill { host_confirm: enabled, ..p }
}

fn with_hour_cycle(p: BookingPill, cycle: BookingHourCycle) -> BookingPill {
    BookingPill { cycle: cycle, ..p }
}

fn set_day_available(s: BookingPill&, day_i: i64, avail: bool) {
    if day_i < 0 || day_i >= 366 { return; }
    while s.custom_day_blocked.len <= day_i { s.custom_day_blocked.push(false); }
    s.custom_day_blocked[day_i] = !avail;
    if s.step == BookingStep.Start {
        reset_selection(s);
    } else {
        rebuild_slots(s);
    }
}

fn set_time_available(s: BookingPill&, minute_of_day: i32, avail: bool) {
    var ti: i64 = 0;
    while ti < s.times.len {
        if s.times[ti] == minute_of_day {
            while s.custom_time_blocked.len <= ti { s.custom_time_blocked.push(false); }
            s.custom_time_blocked[ti] = !avail;
        }
        ti += 1;
    }
    if s.step == BookingStep.Start {
        reset_selection(s);
    } else {
        rebuild_slots(s);
    }
}

fn set_slot_available(s: BookingPill&, day_i: i64, time_i: i64, avail: bool) {
    if day_i < 0 || day_i >= 366 || time_i < 0 || time_i >= 32 { return; }
    while s.custom_override_mask.len <= day_i {
        s.custom_override_mask.push(0);
        s.custom_override_val.push(0);
    }
    let bit: u32 = (1 as u32) << (time_i as u32);
    s.custom_override_mask[day_i] = s.custom_override_mask[day_i] | bit;
    if avail {
        s.custom_override_val[day_i] = s.custom_override_val[day_i] | bit;
    } else {
        s.custom_override_val[day_i] = s.custom_override_val[day_i] & (~bit);
    }
    if s.step == BookingStep.Start {
        reset_selection(s);
    } else {
        rebuild_slots(s);
    }
}

fn step(s: const BookingPill&) -> BookingStep { s.step }

fn selection(s: const BookingPill&) -> Booking, bool {
    if !s.has_time || !slot_bit_is_free(s, s.day, s.time_idx) {
        return Booking {}, false;
    }
    return Booking {
        date: kui::add_days(s.start, s.day as i32),
        minute_of_day: s.times[s.time_idx],
        party_size: s.party,
    }, true;
}

fn error_text(s: const BookingPill&) -> const u8[:] {
    if !s.has_error { return ""; }
    s.error_buf
}

fn set_error_msg(s: BookingPill&, msg: const u8[:]) {
    s.error_buf.resize(0);
    let n = min(msg.len, 256);
    if n > 0 { s.error_buf.append(msg[0..n]); }
    s.has_error = n > 0;
}

fn clear_error(s: BookingPill&) {
    s.error_buf.resize(0);
    s.has_error = false;
}

fn refresh_availability(s: BookingPill&) {
    if s.pending || s.step == BookingStep.Booked { return; }
    rebuild_slots(s);
    if s.step != BookingStep.Review && (!s.has_time || !slot_bit_is_free(s, s.day, s.time_idx)) {
        let ti, found = nearest_time(s, s.day, s.preferred);
        s.has_time = found;
        s.time_idx = ti;
    }
}

fn show_step(s: BookingPill&, next_step: BookingStep, rm: bool, via_keyboard: bool = false) {
    if s.step == next_step { return; }
    let diff = step_order(next_step) - step_order(s.step);
    s.direction = if diff > 0 { 1.0 } else if diff < 0 { -1.0 } else { 0.0 };
    s.step = next_step;
    s.drag.active = false;
    clear_error(s);
    s.generation += 1;
    s.request_focus = true;
    s.focus_keyboard = via_keyboard;
    s.entered.restart(rm);
    s.step_changed = true;
    s.last_step_changed = next_step;
}

fn back(s: BookingPill&, rm: bool, via_keyboard: bool = false) {
    if s.pending { return; }
    if s.step == BookingStep.Booked {
        s.party = s.default_party;
        s.count_rn = kui::rolling_number_new(s.party, false);
        reset_selection(s);
    }
    if s.step == BookingStep.Date {
        s.strip.duration(s.day, 0.36, rm);
    }
    show_step(s, step_previous(s.step), rm, via_keyboard);
    if s.step == BookingStep.Time {
        refresh_availability(s);
    }
}

fn bump_party(s: BookingPill&, delta: i32, rm: bool) {
    let next_p = max(s.min_party, min(s.max_party, s.party + delta));
    if next_p == s.party { return; }
    s.party = next_p;
    s.count_rn.update(next_p, rm);
    rebuild_slots(s);
    if !any_free_on_day(s, s.day) {
        var best_day = s.day;
        var best_dist: i64 = 999999;
        var di: i64 = 0;
        while di < s.day_count {
            if any_free_on_day(s, di) {
                let d = abs(di - s.day);
                if d < best_dist {
                    best_dist = d;
                    best_day = di;
                }
            }
            di += 1;
        }
        s.day = best_day;
    }
    let ti, found = nearest_time(s, s.day, s.preferred);
    s.has_time = found;
    s.time_idx = ti;
    s.strip.reset(s.day);
}

fn set_day(s: BookingPill&, index: i64, velocity: f32, rm: bool) {
    let clamped = max(0, min(s.day_count - 1, index));
    if clamped != s.day {
        s.day = clamped;
        let ti, found = nearest_time(s, clamped, s.preferred);
        s.has_time = found;
        s.time_idx = ti;
    }
    if abs(velocity) > 0.1 && !rm {
        s.strip.release(clamped, velocity, 0.47, rm);
    } else {
        s.strip.duration(clamped, 0.36, rm);
    }
}

fn continue_to_times(s: BookingPill&, rm: bool, via_keyboard: bool = false) {
    if any_free_on_day(s, s.day) {
        show_step(s, BookingStep.Time, rm, via_keyboard);
    }
}

fn set_time(s: BookingPill&, index: i64) {
    if slot_bit_is_free(s, s.day, index) {
        s.has_time = true;
        s.time_idx = index;
        clear_error(s);
    }
}

fn continue_to_review(s: BookingPill&, rm: bool, via_keyboard: bool = false) {
    let _, ok = selection(s);
    if ok {
        show_step(s, BookingStep.Review, rm, via_keyboard);
    }
}

fn submit(s: BookingPill&, zh: bool, rm: bool) -> bool {
    if s.pending || s.step != BookingStep.Review { return false; }
    // Revalidate the ticket itself without changing the chosen slot.
    rebuild_slots(s);
    let _, ok = selection(s);
    if !ok {
        set_error_msg(s, if zh { "该时段已不可订。" } else { "That time is no longer available." });
        return false;
    }
    s.pending = true;
    clear_error(s);
    s.pending_gen = s.generation;
    s.pending_start = kui_ui::now_secs();
    s.entered.restart(rm);
    if s.host_confirm {
        s.confirm_requested = true;
    }
    true
}

fn finish_confirm(s: BookingPill&, ok: bool, message: const u8[:], rm: bool) -> bool {
    if !s.pending || s.step != BookingStep.Review || s.pending_gen != s.generation {
        return false;
    }
    s.pending = false;
    if ok {
        show_step(s, BookingStep.Booked, rm, false);
    } else {
        set_error_msg(s, message);
    }
    true
}

fn format_time(mins: i32, cycle: BookingHourCycle) -> u8[>..] {
    var out: u8[>..] = [];
    let h = mins / 60;
    let m = mins % 60;
    if cycle == BookingHourCycle.TwentyFour {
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

fn format_full_date(d: kui::CivilDate, zh: bool) -> u8[>..] {
    var out: u8[>..] = [];
    let wd = kui::weekday_sun0(d);
    if zh {
        let wzh: (const u8[:])[7] = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"];
        format(out, d.month, "月", d.day, "日 ", wzh[wd]);
    } else {
        let wen: (const u8[:])[7] = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"];
        let men: (const u8[:])[12] = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"];
        format(out, wen[wd], ", ", men[max(0, min(11, d.month - 1))], " ", d.day);
    }
    out
}

fn format_short_date(d: kui::CivilDate, zh: bool) -> u8[>..] {
    if zh { return format_full_date(d, true); }
    var out: u8[>..] = [];
    let wd = kui::weekday_sun0(d);
    let wen: (const u8[:])[7] = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
    let men: (const u8[:])[12] = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
    format(out, wen[wd], ", ", men[max(0, min(11, d.month - 1))], " ", d.day);
    out
}

fn format_guests(party: i32, zh: bool) -> u8[>..] {
    var out: u8[>..] = [];
    if zh {
        format(out, party, " 位");
    } else if party == 1 {
        format(out, "1 guest");
    } else {
        format(out, party, " guests");
    }
    out
}

fn left_arrow_icon(ui: kui_ui::Ui&, size_px: f32, color: kgpui::Hsla) -> kui_ui::El {
    // Exact 180-degree rotation of Glyph::Arrow on the 24x24 grid
    let svg = "<path d=\"M19 12 L5 12 M11 6 L5 12 L11 18\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>";
    kui_ui::svg_el(ui, svg, size_px, 24.0, color)
}

fn strike_text(ui: kui_ui::Ui&, txt: const u8[:], sz: f32, lh: f32, col: kgpui::Hsla, med: bool, struck: bool) -> kui_ui::El {
    var t = kui_ui::text_el(ui, txt).text_size(sz).line_height(lh).text_color(col).whitespace_nowrap();
    if med { t = t.font_medium(); }
    if !struck { return t; }
    kui_ui::div(ui)
        .relative()
        .flex_none()
        .child(t)
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(0.0)
                .right(0.0)
                .top(lh * 0.5)
                .h(1.0)
                .bg(col),
        )
}

fn round_button(
    ui: kui_ui::Ui&,
    eid: u64,
    aria: const u8[:],
    icon_g: kui::Glyph,
    side: f32,
    strong: bool,
    disabled_flag: bool,
    clear_bg: bool = false,
) -> kui_ui::El {
    let p = kui::paint_get();
    let tone = if strong { kui::Tone.Primary } else { kui::Tone.Muted };
    var el = kui::face(ui, "", aria, side, side * 0.5, tone)
        .id_u64(eid)
        .size(side);
    if !strong {
        el = el.bg(if clear_bg { kgpui::transparent_black() } else { p.hover.opacity(0.58) })
            .text_color(p.ink)
            .hover_bg(p.hover);
    }
    if disabled_flag {
        el = el.opacity(0.37).tab_index(-1).disabled(true).cursor(kgpui::CursorStyle.Arrow);
    }
    el.child(kui::glyph_icon(ui, icon_g, 16.0, if strong { p.inverse } else { p.ink }))
}

fn back_button(ui: kui_ui::Ui&, eid: u64, aria: const u8[:], disabled_flag: bool = false) -> kui_ui::El {
    let p = kui::paint_get();
    var el = kui::face(ui, "", aria, 44.0, 22.0, kui::Tone.Clear)
        .id_u64(eid)
        .size(44.0)
        .bg(p.hover.opacity(0.58))
        .hover_bg(p.hover)
        .child(left_arrow_icon(ui, 16.0, p.ink));
    if disabled_flag {
        el = el.opacity(0.45).tab_index(-1).disabled(true).cursor(kgpui::CursorStyle.Arrow);
    }
    el
}

fn ticket_perforation(ui: kui_ui::Ui&, w: f32, col: kgpui::Hsla) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    let c = kui_ui::to_rgba(col);
    var x: f32 = 10.0;
    let limit = max(10.0, w - 10.0);
    while x < limit {
        let x1 = min(limit, x + 3.0);
        dl.emit_tri(x, 0.0, x1, 0.0, x1, 1.0, c);
        dl.emit_tri(x, 0.0, x1, 1.0, x, 1.0, c);
        x += 5.0;
    }
    kui_ui::canvas_el(ui, max(1.0, w), 1.0, dl.vertices)
}

fn render(s: BookingPill&, ui: kui_ui::Ui&) -> kui_ui::El, BookingEvent {
    let p = kui::paint_get();
    let visual_r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;

    s.step_changed = false;
    s.confirm_requested = false;

    let base = kui_ui::eid_hash(s.id_str);
    let surface_id = kui_ui::eid_child(base, "surface");
    let face_inner_id = kui_ui::eid_child(base, "face-inner");
    let start_id = kui_ui::eid_child(base, "start");
    let back_id = kui_ui::eid_child(base, "back");
    let fewer_id = kui_ui::eid_child(base, "fewer");
    let more_id = kui_ui::eid_child(base, "more");
    let date_next_id = kui_ui::eid_child(base, "date-next");
    let strip_id = kui_ui::eid_child(base, "strip");
    let time_next_id = kui_ui::eid_child(base, "time-next");
    let time_grid_id = kui_ui::eid_child(base, "time-grid");
    let review_id = kui_ui::eid_child(base, "review");
    let confirm_id = kui_ui::eid_child(base, "confirm");
    let done_id = kui_ui::eid_child(base, "done");

    // Default 620ms built-in confirmation timer when host_confirm is false
    if s.pending && !s.host_confirm && s.step == BookingStep.Review {
        let elapsed = kui_ui::now_secs() - s.pending_start;
        if elapsed >= 0.62 {
            let _ = finish_confirm(s, true, "", rm);
        } else {
            ui.request_animation_frame();
        }
    }

    // Handle global Escape when expanded
    if s.step != BookingStep.Start && !s.pending && ui.key_pressed_named("Escape") {
        back(s, rm, true);
    }

    // Step-specific interactions
    if s.step == BookingStep.Start {
        if ui.was_clicked(start_id) {
            show_step(s, BookingStep.Party, rm, ui.click_from_keyboard);
        }
    } else if s.step == BookingStep.Party {
        if ui.was_clicked(back_id) {
            back(s, rm, ui.click_from_keyboard);
        } else if ui.was_clicked(fewer_id) {
            bump_party(s, -1, rm);
        } else if ui.was_clicked(more_id) {
            bump_party(s, 1, rm);
        } else if ui.was_clicked(date_next_id) {
            show_step(s, BookingStep.Date, rm, ui.click_from_keyboard);
        }
    } else if s.step == BookingStep.Date {
        if ui.was_clicked(back_id) {
            back(s, rm, ui.click_from_keyboard);
        } else if ui.was_clicked(time_next_id) {
            continue_to_times(s, rm, ui.click_from_keyboard);
        } else {
            // Keyboard on Date strip
            let strip_focused = ui.is_focused(strip_id);
            if strip_focused || (!ui.is_focused(back_id) && !ui.is_focused(time_next_id)) {
                var key_idx: i64 = -1;
                var advance = false;
                var ev_i: i64 = 0;
                while ev_i < ui.events.len {
                    let ev = ui.events[ev_i];
                    if ev.kind == kui_ui::UiEventKind.KeyDown {
                        let kn = ui.event_key_name(ev);
                        if kn == "Left" || kn == "Up" { key_idx = max(0, s.day - 1); }
                        else if kn == "Right" || kn == "Down" { key_idx = min(s.day_count - 1, s.day + 1); }
                        else if kn == "PageUp" { key_idx = max(0, s.day - 7); }
                        else if kn == "PageDown" { key_idx = min(s.day_count - 1, s.day + 7); }
                        else if kn == "Home" { key_idx = 0; }
                        else if kn == "End" { key_idx = s.day_count - 1; }
                        else if kn == "Return" || kn == "Enter" { advance = true; }
                    }
                    ev_i += 1;
                }
                if key_idx >= 0 {
                    set_day(s, key_idx, 0.0, rm);
                    ui.set_focus(strip_id, true);
                }
                if advance {
                    continue_to_times(s, rm, true);
                }
            }

            // Pointer drag / flick / tap on strip
            let sb = ui.bounds_of(strip_id);
            if sb.size.width > 1.0 { s.strip_w = sb.size.width; }
            var ev_j: i64 = 0;
            while ev_j < ui.events.len {
                let ev = ui.events[ev_j];
                let pt = kui_ui::point(ev.x, ev.y);
                if ev.kind == kui_ui::UiEventKind.MouseDown && ev.button == 1 && sb.contains(pt) && !s.drag.active {
                    let cur_pos, _ = s.strip.value(rm);
                    s.strip.reset(cur_pos);
                    s.drag = StripDrag {
                        active: true,
                        start_x: ev.x,
                        last_x: ev.x,
                        last_secs: kui_ui::now_secs(),
                        origin: cur_pos,
                        velocity: 0.0,
                        moved: false,
                    };
                    ui.set_focus(strip_id, false);
                } else if ev.kind == kui_ui::UiEventKind.MouseMove && s.drag.active {
                    if abs(ev.x - s.drag.start_x) > 3.0 { s.drag.moved = true; }
                    if s.drag.moved {
                        let now = kui_ui::now_secs();
                        let delta = (s.drag.last_x - ev.x) / CELL;
                        let secs = max(0.008, (now - s.drag.last_secs) as f32);
                        if abs(delta) > 0.001 {
                            let next_v = kui_ui::clampf(delta / secs, -18.0, 18.0);
                            s.drag.velocity = if secs > 0.10 { next_v } else { s.drag.velocity * 0.35 + next_v * 0.65 };
                            s.drag.last_x = ev.x;
                            s.drag.last_secs = now;
                        }
                        let raw = s.drag.origin + (s.drag.start_x - ev.x) / CELL;
                        let edge = kui_ui::clampf(raw, 0.0, s.day_count - 1);
                        let beyond = raw - edge;
                        s.strip.reset(edge + beyond / (1.0 + 0.65 * abs(beyond)));
                    }
                } else if ev.kind == kui_ui::UiEventKind.MouseUp && ev.button == 1 && s.drag.active {
                    let cancelled = ev.cancelled;
                    if !cancelled && s.drag.moved {
                        let raw = s.drag.origin + (s.drag.start_x - ev.x) / CELL;
                        let edge = kui_ui::clampf(raw, 0.0, s.day_count - 1);
                        let beyond = raw - edge;
                        s.strip.reset(edge + beyond / (1.0 + 0.65 * abs(beyond)));
                    }
                    let moved = s.drag.moved;
                    let origin = s.drag.origin;
                    let vel = s.drag.velocity;
                    let dt = (kui_ui::now_secs() - s.drag.last_secs) as f32;
                    s.drag.active = false;
                    if cancelled {
                        set_day(s, s.day, 0.0, rm);
                    } else if !moved {
                        let center_x = sb.origin.x + sb.size.width * 0.5;
                        let clicked = max(0, round(origin + (ev.x - center_x) / CELL) as i64);
                        set_day(s, clicked, 0.0, rm);
                    } else {
                        let speed = if rm || dt > 0.09 { 0.0 } else { vel };
                        let cur_p, _ = s.strip.value(rm);
                        let projected = max(0, round(cur_p + speed * 0.20) as i64);
                        set_day(s, projected, speed, rm);
                    }
                }
                ev_j += 1;
            }
        }
    } else if s.step == BookingStep.Time {
        if ui.was_clicked(back_id) {
            back(s, rm, ui.click_from_keyboard);
        } else if ui.was_clicked(review_id) {
            continue_to_review(s, rm, ui.click_from_keyboard);
        } else {
            var any_slot_focused = ui.is_focused(time_grid_id);
            var ti: i64 = 0;
            while ti < s.times.len {
                let tid = kui_ui::eid_index(kui_ui::eid_child(base, "time"), ti);
                if ui.is_focused(tid) { any_slot_focused = true; }
                if ui.was_clicked(tid) {
                    set_time(s, ti);
                }
                ti += 1;
            }
            if any_slot_focused && s.has_time {
                var ev_k: i64 = 0;
                while ev_k < ui.events.len {
                    let ev = ui.events[ev_k];
                    if ev.kind == kui_ui::UiEventKind.KeyDown {
                        let kn = ui.event_key_name(ev);
                        let last = s.times.len;
                        var cur: i64 = -1;
                        var delta: i64 = 0;
                        if kn == "Left" { cur = s.time_idx - 1; delta = -1; }
                        else if kn == "Right" { cur = s.time_idx + 1; delta = 1; }
                        else if kn == "Up" { cur = s.time_idx - 4; delta = -4; }
                        else if kn == "Down" { cur = s.time_idx + 4; delta = 4; }
                        else if kn == "Home" { cur = 0; delta = 1; }
                        else if kn == "End" { cur = last - 1; delta = -1; }
                        if delta != 0 {
                            while cur >= 0 && cur < last {
                                if slot_bit_is_free(s, s.day, cur) {
                                    set_time(s, cur);
                                    ui.set_focus(kui_ui::eid_index(kui_ui::eid_child(base, "time"), cur), true);
                                    break;
                                }
                                cur += delta;
                            }
                        }
                    }
                    ev_k += 1;
                }
            }
        }
    } else if s.step == BookingStep.Review {
        if !s.pending && ui.was_clicked(back_id) {
            back(s, rm, ui.click_from_keyboard);
        } else if !s.pending && ui.was_clicked(confirm_id) {
            let _ = submit(s, zh, rm);
        }
    } else if s.step == BookingStep.Booked {
        if ui.was_clicked(done_id) {
            back(s, rm, ui.click_from_keyboard);
        }
    }

    // Apply focus transfer on step transitions
    if s.request_focus {
        s.request_focus = false;
        let focus_target = match s.step {
            Start => start_id,
            Party => more_id,
            Date => strip_id,
            Time => if s.has_time { kui_ui::eid_index(kui_ui::eid_child(base, "time"), s.time_idx) } else { review_id },
            Review => confirm_id,
            Booked => done_id,
        };
        ui.set_focus(focus_target, s.focus_keyboard);
    }

    // Measure host width and face natural height from previous layout
    let root_b = ui.bounds_of(base);
    if root_b.size.width > 1.0 && abs(root_b.size.width - s.width_limit) > 0.5 {
        s.width_limit = root_b.size.width;
        ui.request_animation_frame();
    }
    let host_width = if s.width_limit > 1.0 { s.width_limit } else { min(ui.viewport_w, 444.0) };

    let start_label = if s.custom_label { s.label } else if zh { "预订餐桌" } else { "Book a table" };
    let closed_width = kui::label_advance(start_label, 16.0) + 70.0;
    let preferred: f32 = match s.step {
        Start => closed_width,
        Party => 300.0,
        Date => 420.0,
        Time => 360.0,
        Review => 340.0,
        Booked => 340.0,
    };
    let guessed_h: f32 = match s.step {
        Start => 52.0,
        Party => 60.0,
        Date => 124.0,
        Time => 262.0,
        Review => 215.0,
        Booked => 126.0,
    };
    let target_r: f32 = match s.step {
        Start => 26.0,
        Party => 30.0,
        _ => visual_r,
    };

    let max_shell_w = max(1.0, host_width - 24.0);
    let target_width = min(preferred, max_shell_w);

    let fi_b = ui.bounds_of(face_inner_id);
    if fi_b.size.height > 1.0 && abs(fi_b.size.width - target_width) < 1.5 {
        if s.face_step != s.step || abs(s.face_w - target_width) > 0.5 || abs(s.face_h - fi_b.size.height) > 0.5 {
            s.face_step = s.step;
            s.face_w = target_width;
            s.face_h = fi_b.size.height;
            ui.request_animation_frame();
        }
    }
    let target_height = if s.face_step == s.step && abs(s.face_w - target_width) < 1.0 && s.face_h > 1.0 {
        s.face_h
    } else {
        guessed_h
    };

    // Snap springs on very first mount so Start pill doesn't fly in from wrong width
    if !ui.state_of(surface_id).initialized {
        ui.state_of(surface_id).initialized = true;
        s.width_slide.reset(target_width);
        s.height_slide.reset(target_height);
        s.radius_slide.reset(target_r);
    }

    s.width_slide.duration(target_width, STEP_SECONDS, rm);
    s.height_slide.duration(target_height, STEP_SECONDS, rm);
    s.radius_slide.duration(target_r, STEP_SECONDS, rm);

    let w_val, w_act = s.width_slide.value(rm);
    let h_val, h_act = s.height_slide.value(rm);
    let r_val, r_act = s.radius_slide.value(rm);
    let ent_t, ent_act = s.entered.time(0.26, rm);
    if w_act || h_act || r_act || ent_act {
        ui.request_animation_frame();
    }

    let cur_w = min(max(1.0, w_val), max_shell_w);
    let cur_h = max(0.0, h_val);
    let cur_r = max(0.0, r_val);
    let progress = kui_ui::ease((ent_t - 0.045) / 0.215);
    let fit = min(cur_w / max(1.0, target_width), cur_h / max(1.0, target_height));
    let reveal = progress * kui_ui::ease((fit - 0.90) / 0.10);
    let offset = if rm { 0.0 } else { s.direction * (1.0 - progress) * 10.0 };

    // Build active face
    var face_el = kui_ui::div(ui);
    if s.step == BookingStep.Start {
        face_el = kui::face(ui, "", start_label, 52.0, 26.0, kui::Tone.Clear)
            .id_u64(start_id)
            .w_full()
            .text_size(16.0)
            .child(kui::calendar_mark(ui, p.ink))
            .child(kui_ui::text_el(ui, start_label).text_size(16.0).font_medium().text_color(p.ink).whitespace_nowrap());
    } else if s.step == BookingStep.Party {
        let word = if zh { "位" } else if s.party == 1 { "guest" } else { "guests" };
        face_el = kui_ui::div(ui)
            .w_full()
            .h(60.0)
            .px_pad(8.0)
            .flex_row()
            .items_center()
            .gap(8.0)
            .child(back_button(ui, back_id, if zh { "返回" } else { "Back" }))
            .child(round_button(ui, fewer_id, if zh { "减少人数" } else { "Fewer guests" }, kui::Glyph.Minus, 36.0, false, s.party <= s.min_party, true))
            .child(
                kui_ui::div(ui)
                    .flex_1()
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .gap(5.0)
                    .child(s.count_rn.render(ui, 22.0, p.ink).font_medium())
                    .child(kui_ui::text_el(ui, word).text_size(14.0).line_height(18.5).text_color(p.secondary).whitespace_nowrap()),
            )
            .child(round_button(ui, more_id, if zh { "增加人数" } else { "More guests" }, kui::Glyph.Plus, 36.0, false, s.party >= s.max_party, true))
            .child(round_button(ui, date_next_id, if zh { "下一步，选择日期" } else { "Next, choose a date" }, kui::Glyph.Arrow, 44.0, true, false));
    } else if s.step == BookingStep.Date {
        let cur_date = kui::add_days(s.start, s.day as i32);
        let available = any_free_on_day(s, s.day);
        let caption = format_full_date(cur_date, zh);
        let strip_pos, strip_act = s.strip.value(rm);
        if strip_act { ui.request_animation_frame(); }

        let sw = if s.strip_w > 1.0 { s.strip_w } else { max(1.0, target_width - 16.0) };
        let center_x = sw * 0.5;
        let vis_span = (ceil(center_x / CELL) as i64) + 2;
        let near = round(strip_pos) as i64;
        let lo = max(0, near - vis_span);
        let hi = min(s.day_count, near + vis_span + 1);

        var aria_val: u8[>..] = [];
        aria_val.append(caption);
        if !available {
            aria_val.append(if zh { ", 已订满" } else { ", no tables free" });
        }

        var strip_el = kui_ui::div(ui)
            .id_u64(strip_id)
            .role(kgpui::Role.Slider)
            .aria_label(if zh { "日期" } else { "Date" })
            .aria_value(aria_val)
            .aria_numeric_value(s.day)
            .aria_min_numeric_value(0.0)
            .aria_max_numeric_value(s.day_count - 1)
            .aria_numeric_value_step(1.0)
            .tab_index(0)
            .focus_ring(p.focus)
            .relative()
            .w_full()
            .h(60.0)
            .overflow_hidden()
            .rounded(visual_r)
            .cursor(if s.drag.active { kgpui::CursorStyle.ClosedHand } else { kgpui::CursorStyle.OpenHand });

        let wd_zh: (const u8[:])[7] = ["日", "一", "二", "三", "四", "五", "六"];
        let wd_en: (const u8[:])[7] = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
        let mo_en: (const u8[:])[12] = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];

        var di = lo;
        while di < hi {
            let d = kui::add_days(s.start, di as i32);
            let x = center_x + (di - strip_pos) * CELL;
            let alpha = kui_ui::clamp01(min(x, sw - x) / max(1.0, sw * 0.14));
            let closeness = kui_ui::clamp01(1.0 - abs(di - strip_pos));
            let active = closeness > 0.5;
            let enabled = any_free_on_day(s, di);
            let wd = kui::weekday_sun0(d);
            var top_lbl: u8[>..] = [];
            if zh {
                if d.day == 1 { format(top_lbl, d.month, "月"); }
                else { top_lbl.append(wd_zh[wd]); }
            } else {
                if d.day == 1 { top_lbl.append(mo_en[max(0, min(11, d.month - 1))]); }
                else { top_lbl.append(wd_en[wd]); }
            }
            let num_col = if active { p.inverse } else if enabled { p.ink } else { p.faint };
            let top_col = if active { p.inverse.opacity(0.82) } else { p.faint };
            strip_el = strip_el.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(x - CELL * 0.5)
                    .top(4.0)
                    .w(CELL)
                    .h(52.0)
                    .rounded(visual_r)
                    .bg(p.bright.opacity(closeness))
                    .opacity(alpha)
                    .flex_col()
                    .items_center()
                    .justify_center()
                    .child(kui_ui::text_el(ui, top_lbl).text_size(12.0).line_height(15.8).text_color(top_col).whitespace_nowrap())
                    .child(strike_text(ui, str(d.day), 16.0, 21.1, num_col, true, !enabled)),
            );
            di += 1;
        }

        face_el = kui_ui::div(ui)
            .w_full()
            .flex_col()
            .p(8.0)
            .gap(4.0)
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .h(44.0)
                    .flex_row()
                    .items_center()
                    .gap(8.0)
                    .child(back_button(ui, back_id, if zh { "返回人数" } else { "Back to party size" }))
                    .child(
                        kui_ui::text_el(ui, caption)
                            .flex_1()
                            .min_w_0()
                            .text_size(16.0)
                            .line_height(21.1)
                            .font_medium()
                            .text_color(p.ink)
                            .text_center()
                            .truncate(),
                    )
                    .child(round_button(ui, time_next_id, if zh { "下一步，选择时段" } else { "Next, choose a time" }, kui::Glyph.Arrow, 44.0, true, !available)),
            )
            .child(strip_el);
    } else if s.step == BookingStep.Time {
        let cur_date = kui::add_days(s.start, s.day as i32);
        let free_n = count_free_on_day(s, s.day);
        let guest_txt = format_guests(s.party, zh);
        var status_txt: u8[>..] = [];
        if zh {
            format(status_txt, guest_txt, " · ", free_n, " 个可订时段");
        } else {
            format(status_txt, guest_txt, " · ", free_n, " free");
        }

        var grid = kui_ui::div(ui)
            .id_u64(time_grid_id)
            .role(kgpui::Role.RadioGroup)
            .aria_label(if zh { "可预订时段" } else { "Seating times" })
            .w_full()
            .flex_col()
            .gap(6.0);

        var row_start: i64 = 0;
        while row_start < s.times.len {
            var r_el = kui_ui::div(ui).w_full().flex_row().items_center().gap(6.0);
            var col_i: i64 = 0;
            while col_i < 4 {
                let idx = row_start + col_i;
                if idx >= s.times.len {
                    r_el = r_el.child(kui_ui::div(ui).flex_1());
                } else {
                    let is_free = slot_bit_is_free(s, s.day, idx);
                    let active = is_free && s.has_time && s.time_idx == idx;
                    let lbl = format_time(s.times[idx], s.cycle);
                    var acc: u8[>..] = [];
                    acc.append(lbl);
                    if !is_free {
                        acc.append(if zh { ", 不可订" } else { ", unavailable" });
                    }
                    let tid = kui_ui::eid_index(kui_ui::eid_child(base, "time"), idx);
                    var slot_el = kui_ui::div(ui)
                        .id_u64(tid)
                        .role(kgpui::Role.RadioButton)
                        .aria_label(acc)
                        .aria_toggled(if active { kgpui::Toggled.True } else { kgpui::Toggled.False })
                        .tab_index(if active { 0 } else { -1 })
                        .h(40.0)
                        .flex_1()
                        .min_w_0()
                        .rounded(visual_r)
                        .border_1()
                        .border_color(p.line)
                        .focus_ring(p.focus)
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .child(strike_text(
                            ui,
                            lbl,
                            13.0,
                            17.0,
                            if active { p.inverse } else if is_free { p.ink } else { p.faint },
                            true,
                            !is_free,
                        ));
                    if active {
                        slot_el = slot_el.bg(p.bright);
                    } else if is_free {
                        slot_el = slot_el.hover_bg(p.hover);
                    }
                    if is_free {
                        slot_el = slot_el.cursor_pointer();
                    }
                    r_el = r_el.child(slot_el);
                }
                col_i += 1;
            }
            grid = grid.child(r_el);
            row_start += 4;
        }

        let _, has_sel = selection(s);
        let rev_lbl = if zh { "查看预订" } else { "Review booking" };
        var rev_btn = kui::face(ui, "", rev_lbl, 44.0, 22.0, kui::Tone.Primary)
            .id_u64(review_id)
            .w_full()
            .text(rev_lbl);
        if !has_sel {
            rev_btn = rev_btn.opacity(0.4).tab_index(-1).disabled(true);
        }

        face_el = kui_ui::div(ui)
            .w_full()
            .flex_col()
            .p(10.0)
            .gap(10.0)
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .h(44.0)
                    .flex_row()
                    .items_center()
                    .gap(8.0)
                    .child(back_button(ui, back_id, if zh { "返回日期" } else { "Back to dates" }))
                    .child(
                        kui_ui::div(ui)
                            .flex_1()
                            .min_w_0()
                            .flex_col()
                            .items_center()
                            .child(kui_ui::text_el(ui, format_full_date(cur_date, zh)).text_size(16.0).line_height(21.1).font_medium().text_color(p.ink).truncate())
                            .child(kui_ui::text_el(ui, status_txt).text_size(14.0).line_height(18.5).text_color(p.secondary).whitespace_nowrap()),
                    )
                    .child(kui_ui::div(ui).w(44.0).flex_none()),
            )
            .child(grid)
            .child(rev_btn);
    } else if s.step == BookingStep.Review {
        let cur_date = kui::add_days(s.start, s.day as i32);
        var time_lbl: u8[>..] = [];
        if s.has_time && s.time_idx < s.times.len {
            time_lbl = format_time(s.times[s.time_idx], s.cycle);
        }
        let _, has_sel = selection(s);
        let confirm_lbl = if s.pending {
            if zh { "正在预订…" } else { "Booking…" }
        } else if s.has_error && has_sel {
            if zh { "重试" } else { "Try again" }
        } else {
            if zh { "确认预订" } else { "Confirm booking" }
        };
        var primary = kui::face(ui, "", confirm_lbl, 44.0, 22.0, kui::Tone.Primary)
            .id_u64(confirm_id)
            .min_w_0()
            .flex_1()
            .text(confirm_lbl);
        if s.pending {
            let phase = if rm { 0.0 } else { (kui_ui::now_secs() - s.pending_start) as f32 };
            if !rm { ui.request_animation_frame(); }
            primary = primary
                .child(kui::glyph_spinner(ui, 16.0, phase * 4.0, p.inverse))
                .cursor(kgpui::CursorStyle.Arrow);
        }

        var top_box = kui_ui::div(ui)
            .w_full()
            .p(22.0)
            .flex_col()
            .gap(14.0)
            .child(
                kui_ui::div(ui)
                    .flex_col()
                    .gap(2.0)
                    .child(kui_ui::text_el(ui, s.venue).text_size(20.0).line_height(26.4).font_medium().text_color(p.ink))
                    .when(s.detail.len > 0) {
                        it.child(kui_ui::text_el(ui, s.detail).text_size(14.0).line_height(18.5).text_color(p.secondary))
                    },
            )
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .flex_row()
                    .items_start()
                    .gap(10.0)
                    .child(
                        kui_ui::div(ui)
                            .flex_grow(1.5)
                            .min_w_0()
                            .flex_col()
                            .gap(2.0)
                            .child(kui_ui::text_el(ui, if zh { "日期" } else { "Date" }).text_size(12.0).line_height(15.8).text_color(p.faint))
                            .child(kui_ui::text_el(ui, format_short_date(cur_date, zh)).text_size(16.0).line_height(21.1).font_medium().text_color(p.ink).whitespace_nowrap()),
                    )
                    .child(
                        kui_ui::div(ui)
                            .flex_1()
                            .min_w_0()
                            .flex_col()
                            .gap(2.0)
                            .child(kui_ui::text_el(ui, if zh { "时间" } else { "Time" }).text_size(12.0).line_height(15.8).text_color(p.faint))
                            .child(kui_ui::text_el(ui, time_lbl).text_size(16.0).line_height(21.1).font_medium().text_color(p.ink).whitespace_nowrap()),
                    )
                    .child(
                        kui_ui::div(ui)
                            .flex_1()
                            .min_w_0()
                            .flex_col()
                            .gap(2.0)
                            .child(kui_ui::text_el(ui, if zh { "人数" } else { "Guests" }).text_size(12.0).line_height(15.8).text_color(p.faint))
                            .child(kui_ui::text_el(ui, str(s.party)).text_size(16.0).line_height(21.1).font_medium().text_color(p.ink).whitespace_nowrap()),
                    ),
            );

        face_el = kui_ui::div(ui)
            .w_full()
            .flex_col()
            .child(top_box)
            .child(ticket_perforation(ui, target_width, p.faint.opacity(0.52)));

        if s.has_error {
            face_el = face_el.child(
                kui_ui::text_el(ui, s.error_buf)
                    .id_u64(kui_ui::eid_child(base, "error"))
                    .role(kgpui::Role.Alert)
                    .px_pad(16.0)
                    .pt(10.0)
                    .text_size(13.0)
                    .line_height(17.2)
                    .text_color(p.danger),
            );
        }

        face_el = face_el.child(
            kui_ui::div(ui)
                .w_full()
                .p(14.0)
                .flex_row()
                .items_center()
                .gap(8.0)
                .child(back_button(ui, back_id, if zh { "更改时段" } else { "Change time" }, s.pending))
                .child(primary),
        );
    } else {
        let bk, ok = selection(s);
        var summary: u8[>..] = [];
        if ok {
            format(summary, format_short_date(bk.date, zh), " · ", format_time(bk.minute_of_day, s.cycle), " · ", format_guests(bk.party_size, zh));
        }
        let done_lbl = if zh { "完成" } else { "Done" };
        face_el = kui_ui::div(ui)
            .w_full()
            .flex_col()
            .gap(14.0)
            .p(14.0)
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .flex_row()
                    .items_center()
                    .gap(10.0)
                    .child(
                        kui_ui::div(ui)
                            .size(44.0)
                            .flex_none()
                            .rounded_full()
                            .bg(p.success.opacity(0.14))
                            .flex_row()
                            .items_center()
                            .justify_center()
                            .child(kui::glyph_icon(ui, kui::Glyph.Check, 20.0, p.success)),
                    )
                    .child(
                        kui_ui::div(ui)
                            .flex_1()
                            .min_w_0()
                            .flex_col()
                            .child(kui_ui::text_el(ui, if zh { "已预订" } else { "Booked" }).text_size(16.0).line_height(21.1).font_medium().text_color(p.ink))
                            .child(kui_ui::text_el(ui, s.venue).text_size(14.0).line_height(18.5).text_color(p.secondary))
                            .child(kui_ui::text_el(ui, summary).text_size(13.0).line_height(17.2).text_color(p.secondary)),
                    ),
            )
            .child(
                kui::face(ui, "", done_lbl, 44.0, 22.0, kui::Tone.Primary)
                    .id_u64(done_id)
                    .w_full()
                    .text(done_lbl),
            );
    }

    var group_aria: u8[>..] = [];
    format(group_aria, start_label, " · ", s.venue);

    let shell = kui_ui::div(ui)
        .id_u64(surface_id)
        .relative()
        .w(cur_w)
        .h(cur_h)
        .flex_none()
        .rounded(cur_r)
        .overflow_hidden()
        .bg(p.panel.opacity(0.96))
        .shadow(kui_ui::box_shadow(kgpui::black().opacity(0.10), kui_ui::point(0.0, 8.0), 22.0, 0.0))
        .child(
            kui_ui::div(ui)
                .id_u64(face_inner_id)
                .absolute()
                .bottom(0.0)
                .left((cur_w - target_width) * 0.5 + offset)
                .w(target_width)
                .opacity(reveal)
                .child(face_el),
        );

    let root = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(group_aria)
        .relative()
        .w_full()
        .max_w(444.0)
        .flex_row()
        .justify_center()
        .child(shell);

    let ev_out = if s.confirm_requested {
        BookingEvent.ConfirmRequested
    } else if s.step_changed {
        BookingEvent.StepChanged
    } else {
        BookingEvent.None
    };
    return root, ev_out;
}

var demo_pills: BookingPill[24] = [BookingPill {}; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let slot .= demo_pills[ui.preview_slot];
    if ui.begin_demo("demo:booking-pill", true) {
        slot = new("Olea", kui::CivilDate { year: 2026, month: 9, day: 21 })
            .with_id("kui-booking-pill")
            .with_venue_detail(if zh { "旧金山奥克塔维亚街 432 号" } else { "432 Octavia Street, San Francisco" })
            .with_olea_availability();
    }
    let pill_el, _ = slot.render(ui);
    let stage_h = min(456.0, max(280.0, ui.viewport_h));
    kui_ui::div(ui)
        .w_full()
        .h(stage_h)
        .pb(24.0)
        .flex_col()
        .items_center()
        .justify_end()
        .child(pill_el)
}
