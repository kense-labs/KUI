// TimeDial — Choose one moment across time zones with a 24-hour rotary dial, office-hours sector, and quarter-hour detents.
// Source-to-source pure-K port of KUI `registry/src/components/time_dial.rs` & `extra_story/time_dial.rs`.

namespace kui_time_dial;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.draw;
import engine.path;
import engine.text;
import engine.state;
import engine.element;
import foundation.init;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;

let DAY: i64 = 1440;
let QUARTER: i64 = 15;
let DIAMETER: f32 = 256.0;
let FLICK_LOOKAHEAD: f64 = 0.15;
let INITIAL_UTC: i32 = 1260;
let I32_MIN_VAL: i32 = -2147483647 - 1;
let I32_MAX_VAL: i32 = 2147483647;

enum TimeDialCycle {
    Twelve,
    TwentyFour,
}

enum TimeDialEvent {
    None,
    ValueChanged,
    HomeChanged,
}

struct TimeDialCity {
    id: u8[..32] = [],
    name: u8[..64] = [],
    code: u8[..16] = [],
    offset_minutes: i32 = 0,
}

fn cpy32(dst: u8[..32]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 32); if n > 0 { dst.append(src[0..n]); } }
fn cpy64(dst: u8[..64]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 64); if n > 0 { dst.append(src[0..n]); } }
fn cpy16(dst: u8[..16]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 16); if n > 0 { dst.append(src[0..n]); } }

fn city_new(id: const u8[:], name: const u8[:], code: const u8[:], offset_minutes: i32) -> TimeDialCity {
    var c = TimeDialCity { offset_minutes: offset_minutes, .. };
    cpy32(c.id, id);
    cpy64(c.name, name);
    cpy16(c.code, code);
    c
}

fn rem_euclid_i64(a: i64, m: i64) -> i64 {
    let r = a % m;
    if r < 0 { r + m } else { r }
}

fn div_euclid_i64(a: i64, m: i64) -> i64 {
    let r = rem_euclid_i64(a, m);
    (a - r) / m
}

fn rem_euclid_f64(a: f64, m: f64) -> f64 {
    let r = a - floor(a / m) * m;
    if r < 0.0 { r + m } else if r >= m { r - m } else { r }
}

fn working(minute: i64, start_h: i32, end_h: i32) -> bool {
    let s = start_h as i64;
    let e = end_h as i64;
    let m = rem_euclid_i64(minute, DAY);
    if s <= e { m >= s && m < e } else { m >= s || m < e }
}

fn daylight(minute: i64) -> bool {
    let m = rem_euclid_i64(minute, DAY);
    m >= 360 && m < 1080
}

fn marker_radius(city: i64, home: i64) -> f32 {
    if city == home { return 106.0; }
    let slot = city - (if city > home { 1 } else { 0 });
    88.0 - 11.0 * slot
}

fn bounded_i32(v: i64) -> i32 {
    if v < I32_MIN_VAL { return I32_MIN_VAL; }
    if v > I32_MAX_VAL { return I32_MAX_VAL; }
    v as i32
}

fn snapped(value: f64) -> i64 {
    (round(value / QUARTER) as i64) * QUARTER
}

fn angle_delta(next: f64, previous: f64) -> f64 {
    rem_euclid_f64(next - previous + 720.0, 1440.0) - 720.0
}

fn rubber(value: f64, min_v: i32, max_v: i32) -> f64 {
    let lo = min_v as f64;
    let hi = max_v as f64;
    let edge = if value < lo { lo } else if value > hi { hi } else { value };
    let extra = value - edge;
    edge + extra / (1.0 + abs(extra) / 72.0)
}

fn dial_at(cx: f32, cy: f32, scale: f32, minute: f32, radius: f32) -> kgpui::Point {
    let angle = ((PI as f32) * 0.5) + (minute / DAY) * TAU;
    kui_ui::point(cx + cos(angle) * radius * scale, cy + sin(angle) * radius * scale)
}

fn cursor_minutes(pt: kgpui::Point, b: kui_ui::Bounds) -> f64, bool {
    let cx = b.origin.x + b.size.width * 0.5;
    let cy = b.origin.y + b.size.height * 0.5;
    let dx = (pt.x - cx) as f64;
    let dy = (pt.y - cy) as f64;
    let dist = sqrt(dx * dx + dy * dy);
    if dist <= (b.size.width as f64) * 0.17 {
        return 0.0, false;
    }
    let ang = atan2(dx, -dy);
    let mins = rem_euclid_f64(ang / TAU * 1440.0 + 720.0, 1440.0);
    return mins, true;
}

fn clock_parts(minute: i64, cycle: TimeDialCycle) -> u8[4], const u8[:] {
    let local = rem_euclid_i64(minute, DAY);
    let h24 = local / 60;
    let m = local % 60;
    var h = h24;
    var suffix: const u8[:] = "";
    if cycle == TimeDialCycle.Twelve {
        h = (h24 + 11) % 12 + 1;
        suffix = if h24 < 12 { "AM" } else { "PM" };
    }
    let d0: u8 = if h < 10 && cycle == TimeDialCycle.Twelve { 32 } else { (48 + (h / 10)) as u8 };
    let d1: u8 = (48 + (h % 10)) as u8;
    let d2: u8 = (48 + (m / 10)) as u8;
    let d3: u8 = (48 + (m % 10)) as u8;
    let arr: u8[4] = [d0, d1, d2, d3];
    return arr, suffix;
}

fn clock_label(minute: i64, cycle: TimeDialCycle) -> u8[>..] {
    let digits, suffix = clock_parts(minute, cycle);
    var out: u8[>..] = [];
    if digits[0] != 32 { out.push(digits[0]); }
    out.push(digits[1]);
    out.push(':');
    out.push(digits[2]);
    out.push(digits[3]);
    if suffix.len > 0 {
        out.push(' ');
        out.append(suffix);
    }
    out
}

fn week_label(weekday: i32, local: i64, zh: bool) -> const u8[:] {
    let idx = rem_euclid_i64(weekday + div_euclid_i64(local, DAY), 7);
    if zh {
        let wzh: (const u8[:])[7] = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"];
        return wzh[idx];
    }
    let wen: (const u8[:])[7] = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"];
    wen[idx]
}

fn utc_offset(minutes: i32) -> u8[>..] {
    var out: u8[>..] = [];
    out.append("UTC");
    if minutes < 0 { out.append("−"); } else { out.push('+'); }
    let m = abs(minutes as i64);
    let h = m / 60;
    let rem = m % 60;
    if rem == 0 {
        format(out, h);
    } else if rem < 10 {
        format(out, h, ":0", rem);
    } else {
        format(out, h, ":", rem);
    }
    out
}

fn difference(minutes: i64, zh: bool) -> u8[>..] {
    var out: u8[>..] = [];
    if minutes == 0 {
        out.append(if zh { "同一时区" } else { "same time" });
        return out;
    }
    let behind = minutes < 0;
    let a = abs(minutes);
    let h = a / 60;
    let rem = a % 60;
    if zh {
        let sign = if behind { "晚" } else { "早" };
        if rem == 0 { format(out, sign, " ", h, " 小时"); }
        else { format(out, sign, " ", h, " 小时 ", rem, " 分"); }
    } else {
        let sign = if behind { "behind" } else { "ahead" };
        if rem == 0 { format(out, h, " h ", sign); }
        else { format(out, h, " h ", rem, " min ", sign); }
    }
    out
}

// Local ChangingText matching Rust primitives/presentation.rs::ChangingText.
struct ChangingText {
    shown: u8[..16] = [],
    previous: u8[..16] = [],
    has_shown: bool = false,
    direction: f32 = 1.0,
    clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
}

fn ct_copy(dst: u8[..16]&, src: const u8[:]) {
    dst.resize(0);
    let n = min(src.len, 16);
    if n > 0 { dst.append(src[0..n]); }
}

fn ct_reset(c: ChangingText&, txt: const u8[:]) {
    ct_copy(c.shown, txt);
    c.previous.resize(0);
    c.has_shown = true;
    c.clock.stop();
}

fn ct_set(c: ChangingText&, txt: const u8[:], dir: f32, rm: bool) {
    if !c.has_shown {
        ct_reset(c, txt);
        return;
    }
    if c.shown[0..c.shown.len] == txt { return; }
    ct_copy(c.previous, c.shown);
    ct_copy(c.shown, txt);
    c.direction = if dir < 0.0 { -1.0 } else { 1.0 };
    c.clock.restart(rm);
}

fn ct_render(c: ChangingText&, ui: kui_ui::Ui&, em: f32, lh: f32, col: kgpui::Hsla, rm: bool) -> kui_ui::El {
    let elapsed, active = c.clock.time(0.24, rm);
    if active { ui.request_animation_frame(); }
    if elapsed >= 0.24 || rm {
        return kui_ui::text_el(ui, c.shown).text_size(em).line_height(lh).font_medium().text_color(col).whitespace_nowrap();
    }
    let in_t = kui_ui::ease(elapsed / 0.24);
    let out_t = kui_ui::standard_ease(elapsed / 0.14);
    let shift = em * 0.42;
    var box = kui_ui::div(ui).relative().w_full().h(lh).overflow_hidden();
    if c.previous.len > 0 && elapsed < 0.14 {
        box = box.child(
            kui_ui::text_el(ui, c.previous)
                .absolute()
                .left(0.0)
                .top(-shift * c.direction * out_t)
                .text_size(em)
                .line_height(lh)
                .font_medium()
                .text_color(col.opacity(1.0 - out_t))
                .whitespace_nowrap(),
        );
    }
    box.child(
        kui_ui::text_el(ui, c.shown)
            .absolute()
            .left(0.0)
            .top(shift * c.direction * (1.0 - in_t))
            .text_size(em)
            .line_height(lh)
            .font_medium()
            .text_color(col.opacity(in_t))
            .whitespace_nowrap(),
    )
}

struct ClockText {
    d0: ChangingText = ChangingText {},
    d1: ChangingText = ChangingText {},
    d2: ChangingText = ChangingText {},
    d3: ChangingText = ChangingText {},
    meridiem: ChangingText = ChangingText {},
    has_minute: bool = false,
    last_minute: i64 = 0,
}

fn render_clock_text(ct: ClockText&, ui: kui_ui::Ui&, minute: i64, cycle: TimeDialCycle, em: f32, col: kgpui::Hsla, animate: bool) -> kui_ui::El {
    let digits, meridiem = clock_parts(minute, cycle);
    let dir: f32 = if !ct.has_minute { 1.0 } else if minute < ct.last_minute { -1.0 } else { 1.0 };
    let first = !ct.has_minute;
    ct.has_minute = true;
    ct.last_minute = minute;

    let lh = em * 1.22;
    let dw = kui_ui::measure_text_width("0", em, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Medium);
    let rm = !animate;

    var s0: u8[..2] = []; if digits[0] != 32 { s0.push(digits[0]); }
    var s1: u8[..2] = []; s1.push(digits[1]);
    var s2: u8[..2] = []; s2.push(digits[2]);
    var s3: u8[..2] = []; s3.push(digits[3]);

    if first || !animate {
        ct_reset(ct.d0, s0);
        ct_reset(ct.d1, s1);
        ct_reset(ct.d2, s2);
        ct_reset(ct.d3, s3);
        ct_reset(ct.meridiem, meridiem);
    } else {
        ct_set(ct.d0, s0, dir, rm);
        ct_set(ct.d1, s1, dir, rm);
        ct_set(ct.d2, s2, dir, rm);
        ct_set(ct.d3, s3, dir, rm);
        ct_set(ct.meridiem, meridiem, dir, rm);
    }

    var row = kui_ui::div(ui)
        .flex_row()
        .items_end()
        .flex_none()
        .child(kui_ui::div(ui).w(dw).h(lh).overflow_hidden().child(ct_render(ct.d0, ui, em, lh, col, rm)))
        .child(kui_ui::div(ui).w(dw).h(lh).overflow_hidden().child(ct_render(ct.d1, ui, em, lh, col, rm)))
        .child(kui_ui::text_el(ui, ":").text_size(em).line_height(lh).font_medium().text_color(col).whitespace_nowrap())
        .child(kui_ui::div(ui).w(dw).h(lh).overflow_hidden().child(ct_render(ct.d2, ui, em, lh, col, rm)))
        .child(kui_ui::div(ui).w(dw).h(lh).overflow_hidden().child(ct_render(ct.d3, ui, em, lh, col, rm)));

    if cycle == TimeDialCycle.Twelve {
        let sm = em * 0.54;
        let slh = em * 0.72;
        let sw = kui_ui::measure_text_width("PM", sm, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Medium) + 2.0;
        row = row.child(
            kui_ui::div(ui)
                .w(sw)
                .ml(3.0)
                .pb(em * 0.05)
                .h(slh + em * 0.05)
                .overflow_hidden()
                .child(ct_render(ct.meridiem, ui, sm, slh, col, rm)),
        );
    }
    row
}

struct DialDrag {
    active: bool = false,
    last_angle: f64 = 0.0,
    raw: f64 = 0.0,
    velocity: f64 = 0.0,
    last_sample: f64 = 0.0,
}

struct CityMotion {
    radius: kui_ui::Slide = kui_ui::Slide {},
    selected: kui_ui::Slide = kui_ui::Slide {},
    light: kui_ui::Slide = kui_ui::Slide {},
    clock: ClockText = ClockText {},
}

struct TimeDial {
    id_str: const u8[:] = "time-dial",
    cities: TimeDialCity[..5] = [],
    home: i64 = 0,
    home_controlled: bool = false,
    value: i32 = 0,
    value_controlled: bool = false,
    min_val: i32 = -2147483647 - 1,
    max_val: i32 = 2147483647,
    weekday: i32 = 1,
    cycle: TimeDialCycle = TimeDialCycle.Twelve,
    hours_start: i32 = 540,
    hours_end: i32 = 1080,
    label: const u8[:] = "Time",
    custom_label: bool = false,
    visible: bool = true,
    measured_w: f32 = 0.0,
    drag: DialDrag = DialDrag {},
    origin: i32 = 0,
    position: kui_ui::Slide = kui_ui::Slide {},
    motion: CityMotion[..5] = [],
    center_clock: ClockText = ClockText {},
    // Event output fields for host / controlled observation
    proposed_value: i32 = 0,
    value_event: bool = false,
    proposed_home_idx: i64 = -1,
    home_event: bool = false,
}

fn new(cities_in: const TimeDialCity[:]) -> TimeDial {
    var d = TimeDial {
        id_str: "time-dial",
        cities: [],
        home: 0,
        home_controlled: false,
        value: 0,
        value_controlled: false,
        min_val: I32_MIN_VAL,
        max_val: I32_MAX_VAL,
        weekday: 1,
        cycle: TimeDialCycle.Twelve,
        hours_start: 540,
        hours_end: 1080,
        label: "Time",
        custom_label: false,
        visible: true,
        measured_w: 0.0,
        drag: DialDrag {},
        origin: 0,
        position: kui_ui::slide_new(0.0),
        motion: [],
        center_clock: ClockText {},
        proposed_value: 0,
        value_event: false,
        proposed_home_idx: -1,
        home_event: false,
    };
    var i: i64 = 0;
    while i < cities_in.len && d.cities.len < 5 {
        let c = cities_in[i];
        var dup = false;
        var j: i64 = 0;
        while j < d.cities.len {
            if d.cities[j].id == c.id { dup = true; break; }
            j += 1;
        }
        if !dup {
            let idx = d.cities.len;
            d.cities.push(c);
            d.motion.push(CityMotion {
                radius: kui_ui::slide_new(marker_radius(idx, 0)),
                selected: kui_ui::slide_new(if idx == 0 { 1.0 } else { 0.0 }),
                light: kui_ui::slide_new(if daylight(c.offset_minutes) { 1.0 } else { 0.0 }),
                clock: ClockText {},
            });
        }
        i += 1;
    }
    d
}

fn with_id(d: TimeDial, id: const u8[:]) -> TimeDial {
    TimeDial { id_str: id, ..d }
}

fn with_label(d: TimeDial, label: const u8[:]) -> TimeDial {
    TimeDial { label: label, custom_label: true, ..d }
}

fn sync_initial_lights(d: TimeDial&) {
    var i: i64 = 0;
    while i < d.cities.len {
        let m = (d.value as i64) + d.cities[i].offset_minutes;
        d.motion[i].light.reset(if daylight(m) { 1.0 } else { 0.0 });
        i += 1;
    }
}

fn with_default_value(d: TimeDial, v: i32) -> TimeDial {
    var out = d;
    out.value = max(out.min_val, min(out.max_val, v));
    out.origin = out.value;
    out.position.reset(0.0);
    sync_initial_lights(out);
    out
}

fn with_value(d: TimeDial, v: i32) -> TimeDial {
    var out = with_default_value(d, v);
    out.value_controlled = true;
    out
}

fn city_index(d: const TimeDial&, id: const u8[:]) -> i64 {
    var i: i64 = 0;
    while i < d.cities.len {
        if d.cities[i].id == id { return i; }
        i += 1;
    }
    -1
}

fn with_default_home(d: TimeDial, id: const u8[:]) -> TimeDial {
    var out = d;
    let hi = city_index(out, id);
    if hi >= 0 {
        out.home = hi;
        var i: i64 = 0;
        while i < out.motion.len {
            out.motion[i].radius.reset(marker_radius(i, hi));
            out.motion[i].selected.reset(if i == hi { 1.0 } else { 0.0 });
            i += 1;
        }
    }
    out
}

fn with_home(d: TimeDial, id: const u8[:]) -> TimeDial {
    var out = with_default_home(d, id);
    out.home_controlled = true;
    out
}

fn with_bounds(d: TimeDial, has_min: bool, lo: i32, has_max: bool, hi: i32) -> TimeDial {
    var out = d;
    let a = if has_min { lo } else { I32_MIN_VAL };
    let b = if has_max { hi } else { I32_MAX_VAL };
    out.min_val = min(a, b);
    out.max_val = max(a, b);
    with_default_value(out, out.value)
}

fn with_weekday(d: TimeDial, wd: i32) -> TimeDial {
    TimeDial { weekday: ((wd % 7) + 7) % 7, ..d }
}

fn with_hour_cycle(d: TimeDial, cycle: TimeDialCycle) -> TimeDial {
    TimeDial { cycle: cycle, ..d }
}

fn with_working_hours(d: TimeDial, start_h: i32, end_h: i32) -> TimeDial {
    TimeDial {
        hours_start: max(0, min(1440, start_h)),
        hours_end: max(0, min(1440, end_h)),
        ..d
    }
}

fn set_visible(d: TimeDial&, vis: bool) { d.visible = vis; }
fn value(d: const TimeDial&) -> i32 { d.value }
fn home_id(d: const TimeDial&) -> const u8[:] {
    if d.home >= 0 && d.home < d.cities.len { return d.cities[d.home].id; }
    ""
}
fn proposed_home_id(d: const TimeDial&) -> const u8[:] {
    if d.proposed_home_idx >= 0 && d.proposed_home_idx < d.cities.len { return d.cities[d.proposed_home_idx].id; }
    ""
}

fn local(d: const TimeDial&, val: i32) -> i64 {
    let off: i64 = if d.home >= 0 && d.home < d.cities.len { d.cities[d.home].offset_minutes } else { 0 };
    val + off
}

fn land(d: TimeDial&, val: i32, velocity: f32, rm: bool) {
    let delta = (d.origin as f64) - val;
    if abs(delta) > DAY * 2 {
        let pv, _ = d.position.value(rm);
        let visual = pv + delta;
        d.position.reset(angle_delta(visual, 0.0) as f32);
    } else {
        d.position.translate(delta as f32);
    }
    d.origin = val;
    if abs(velocity) > 1.0 && !rm {
        d.position.release(0.0, velocity, 0.50, rm);
    } else {
        d.position.duration(0.0, 0.36, rm);
    }
}

fn set_value(d: TimeDial&, val: i32, rm: bool = false) {
    let clamped = max(d.min_val, min(d.max_val, val));
    if clamped != d.value {
        d.drag.active = false;
        d.value = clamped;
        land(d, clamped, 0.0, rm || kui::disabled_motion());
    }
}

fn set_home(d: TimeDial&, id: const u8[:]) {
    let hi = city_index(d, id);
    if hi >= 0 && hi != d.home {
        d.home = hi;
    }
}

fn commit(d: TimeDial&, val_i64: i64, velocity: f32, rm: bool) {
    let clamped = max(d.min_val, min(d.max_val, bounded_i32(val_i64)));
    if d.value != clamped {
        if !d.value_controlled {
            d.value = clamped;
        }
        d.proposed_value = clamped;
        d.value_event = true;
    }
    land(d, d.value, velocity, rm);
}

fn choose_home(d: TimeDial&, index: i64) {
    if index >= 0 && index < d.cities.len && d.home != index {
        if !d.home_controlled {
            d.home = index;
        }
        d.proposed_home_idx = index;
        d.home_event = true;
    }
}

fn show_drag(d: TimeDial&, raw: f64) {
    let snap = snapped(raw) as f64;
    let detent = raw + (snap - raw) * 0.32;
    d.position.reset((rubber(detent, d.min_val, d.max_val) - d.origin) as f32);
}

fn begin_drag(d: TimeDial&, pt: kgpui::Point, stage_b: kui_ui::Bounds, rm: bool) {
    let angle, ok = cursor_minutes(pt, stage_b);
    if !ok || d.drag.active { return; }
    let pv, _ = d.position.value(rm);
    let start = (d.origin as f64) + pv;
    let off: f64 = if d.home >= 0 && d.home < d.cities.len { d.cities[d.home].offset_minutes } else { 0.0 };
    let loc = start + off;
    let raw = start + angle_delta(angle, loc);
    d.drag = DialDrag {
        active: true,
        last_angle: angle,
        raw: raw,
        velocity: 0.0,
        last_sample: kui_ui::now_secs(),
    };
    show_drag(d, raw);
}

fn drag_to(d: TimeDial&, pt: kgpui::Point, stage_b: kui_ui::Bounds) {
    if !d.drag.active { return; }
    let angle, ok = cursor_minutes(pt, stage_b);
    if !ok { return; }
    let delta = angle_delta(angle, d.drag.last_angle);
    if abs(delta) < 0.002 { return; }
    let now = kui_ui::now_secs();
    let secs = max(0.008, now - d.drag.last_sample);
    let sample = delta / secs;
    d.drag.velocity = if secs > 0.10 { sample } else { d.drag.velocity * 0.36 + sample * 0.64 };
    d.drag.raw += delta;
    d.drag.last_angle = angle;
    d.drag.last_sample = now;
    show_drag(d, d.drag.raw);
}

fn end_drag(d: TimeDial&, pt: kgpui::Point, stage_b: kui_ui::Bounds, cancelled: bool, rm: bool) {
    if !cancelled { drag_to(d, pt, stage_b); }
    if !d.drag.active { return; }
    let raw = d.drag.raw;
    let vel = d.drag.velocity;
    let age = kui_ui::now_secs() - d.drag.last_sample;
    d.drag.active = false;
    if cancelled {
        land(d, d.value, 0.0, rm);
        return;
    }
    let max_v = DAY / FLICK_LOOKAHEAD;
    let velocity = if rm || age > 0.09 { 0.0 } else { max(-max_v, min(max_v, vel)) };
    let dest = snapped(raw + velocity * FLICK_LOOKAHEAD);
    commit(d, dest, velocity as f32, rm);
}

fn on_key(d: TimeDial&, key: const u8[:], rm: bool) -> bool {
    let val = d.value as i64;
    let loc = local(d, d.value);
    let minute = rem_euclid_i64(loc, DAY);
    var next = val;
    if key == "Right" || key == "Up" { next = val + QUARTER; }
    else if key == "Left" || key == "Down" { next = val - QUARTER; }
    else if key == "PageUp" { next = val + 60; }
    else if key == "PageDown" { next = val - 60; }
    else if key == "Home" { next = val - minute; }
    else if key == "End" { next = val - minute + DAY - QUARTER; }
    else { return false; }
    d.drag.active = false;
    commit(d, next, 0.0, rm);
    true
}

fn draw_dial_face(
    ui: kui_ui::Ui&,
    side: f32,
    p: kui::Paint,
    track: kgpui::Hsla,
    hours_start: i32,
    hours_end: i32,
    city_count: i64,
    local_precise: f32,
    hand_r: f32,
) -> kui_ui::El {
    let cx = side * 0.5;
    let cy = side * 0.5;
    let scale = side / 300.0;
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };

    // Outer disk (r=146)
    pb.reset();
    pb.add_circle(cx, cy, 146.0 * scale, 64);
    pb.fill_into(dl, p.panel);
    pb.stroke_into(dl, 1.0 * scale, p.line, true);

    // Working-hours sector (inner=60, outer=130, supporting wrap across midnight)
    let st = hours_start as f32;
    let en = hours_end as f32;
    let span = if st <= en { en - st } else { DAY - st + en };
    if span > 0.0 {
        let segs = max(1, ceil(span / 15.0) as i64);
        let fill_col = kui_ui::to_rgba(p.success.opacity(0.09));
        var si: i64 = 0;
        while si < segs {
            let m0 = st + span * si / segs;
            let m1 = st + span * (si + 1) / segs;
            let o0 = dial_at(cx, cy, scale, m0, 130.0);
            let o1 = dial_at(cx, cy, scale, m1, 130.0);
            let i0 = dial_at(cx, cy, scale, m0, 60.0);
            let i1 = dial_at(cx, cy, scale, m1, 60.0);
            dl.emit_tri(o0.x, o0.y, o1.x, o1.y, i1.x, i1.y, fill_col);
            dl.emit_tri(o0.x, o0.y, i1.x, i1.y, i0.x, i0.y, fill_col);
            si += 1;
        }
        pb.reset();
        pb.move_to(dial_at(cx, cy, scale, st, 130.0));
        var k: i64 = 1;
        while k <= segs {
            pb.line_to(dial_at(cx, cy, scale, st + span * k / segs, 130.0));
            k += 1;
        }
        var kr = segs;
        while kr >= 0 {
            pb.line_to(dial_at(cx, cy, scale, st + span * kr / segs, 60.0));
            kr -= 1;
        }
        pb.close();
        pb.stroke_into(dl, 0.75 * scale, p.success.opacity(0.22), true);
    }

    // Home track circle (r=106)
    pb.reset();
    pb.add_circle(cx, cy, 106.0 * scale, 56);
    pb.stroke_into(dl, 1.0 * scale, p.line, true);

    // Inner dashed tracks: count - 1 rings
    let rings = max(0, city_count - 1);
    var ri: i64 = 0;
    while ri < rings {
        let radius = 88.0 - 11.0 * (ri as f32);
        let dots = max(1, round(radius * TAU / 6.0) as i64);
        let dash = DAY / (radius * TAU);
        var di: i64 = 0;
        while di < dots {
            let m0 = (di / (dots as f32)) * DAY;
            pb.reset();
            pb.move_to(dial_at(cx, cy, scale, m0, radius));
            pb.line_to(dial_at(cx, cy, scale, m0 + dash, radius));
            pb.stroke_into(dl, 0.8 * scale, track, false);
            di += 1;
        }
        ri += 1;
    }

    // Center hub (r=56)
    pb.reset();
    pb.add_circle(cx, cy, 56.0 * scale, 44);
    pb.fill_into(dl, p.panel);
    pb.stroke_into(dl, 0.65 * scale, p.line, true);

    // 24 hour rim ticks
    var hr: i64 = 0;
    while hr < 24 {
        let m = (hr as f32) * 60.0;
        pb.reset();
        if (hr % 6) == 0 {
            pb.move_to(dial_at(cx, cy, scale, m, 141.0));
            pb.line_to(dial_at(cx, cy, scale, m, 133.0));
            pb.stroke_into(dl, 1.1 * scale, p.secondary, false);
        } else {
            pb.move_to(dial_at(cx, cy, scale, m, 141.0));
            pb.line_to(dial_at(cx, cy, scale, m, 137.0));
            pb.stroke_into(dl, 1.0 * scale, track.opacity(0.48), false);
        }
        hr += 1;
    }

    // Active hand (r=56 -> hand_r)
    pb.reset();
    pb.move_to(dial_at(cx, cy, scale, local_precise, 56.0));
    pb.line_to(dial_at(cx, cy, scale, local_precise, hand_r));
    pb.stroke_into(dl, 1.35 * scale, p.ink, true);

    kui_ui::canvas_el(ui, side, side, dl.vertices)
}

fn positioned_label(ui: kui_ui::Ui&, txt: const u8[:], at: kgpui::Point, anchor: f32, em: f32, col: kgpui::Hsla) -> kui_ui::El {
    let w = kui_ui::measure_text_width(txt, em);
    kui_ui::text_el(ui, txt)
        .absolute()
        .left(at.x - w * anchor)
        .top(at.y - em * 0.6)
        .text_size(em)
        .line_height(em * 1.2)
        .text_color(col)
        .whitespace_nowrap()
}

fn city_icon(ui: kui_ui::Ui&, side: f32, day_t: f32, col: kgpui::Hsla) -> kui_ui::El {
    let d = kui_ui::clamp01(day_t);
    let sun_sz = side * (0.8 + 0.2 * d);
    let moon_sz = side * (1.0 - 0.2 * d);
    var box = kui_ui::div(ui).relative().flex_none().size(side);
    if d > 0.01 {
        box = box.child(
            kui_ui::div(ui)
                .absolute()
                .left((side - sun_sz) * 0.5)
                .top((side - sun_sz) * 0.5)
                .child(kui::glyph_icon(ui, kui::Glyph.Sun, sun_sz, col.opacity(d))),
        );
    }
    if d < 0.99 {
        box = box.child(
            kui_ui::div(ui)
                .absolute()
                .left((side - moon_sz) * 0.5)
                .top((side - moon_sz) * 0.5)
                .child(kui::glyph_icon(ui, kui::Glyph.Moon, moon_sz, col.opacity(1.0 - d))),
        );
    }
    box
}

fn render(d: TimeDial&, ui: kui_ui::Ui&) -> kui_ui::El, TimeDialEvent {
    let dark = kui::theme_global().mode == kui::ThemeMode.Dark;
    var p = kui::paint_get();
    p.panel = kui_ui::rgb(if dark { 0x1f1f1f } else { 0xffffff });
    p.line = kui_ui::rgb(if dark { 0x2b2b2b } else { 0xe9e9e9 });
    p.success = kui_ui::rgb(if dark { 0x55d69f } else { 0x00774d });
    let track = kui_ui::rgb(if dark { 0x484848 } else { 0xc4c4c4 });
    let selected_row = kui_ui::rgb(if dark { 0x242424 } else { 0xf8f8f8 });
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;

    d.value_event = false;
    d.home_event = false;

    let base = kui_ui::eid_hash(d.id_str);
    let stage_id = kui_ui::eid_child(base, "stage");
    let cities_id = kui_ui::eid_child(base, "cities");

    if d.cities.len == 0 {
        return kui_ui::div(ui).id_u64(base).w_full().max_w(720.0), TimeDialEvent.None;
    }

    // Measure root width
    let root_b = ui.bounds_of(base);
    if root_b.size.width > 1.0 && abs(root_b.size.width - d.measured_w) > 0.5 {
        d.measured_w = root_b.size.width;
        ui.request_animation_frame();
    }
    let root_width = if d.measured_w > 1.0 { d.measured_w } else { min(ui.viewport_w, 720.0) };
    let wide = root_width >= 600.0;
    let side = kui_ui::clampf(root_width, 0.0, DIAMETER);

    // Handle interactions: city row clicks, keyboard on stage, pointer drag on stage
    var ci: i64 = 0;
    while ci < d.cities.len {
        let row_id = kui_ui::eid_index(kui_ui::eid_child(base, "city"), ci);
        if ui.was_clicked(row_id) {
            choose_home(d, ci);
        }
        ci += 1;
    }

    let stage_b = ui.bounds_of(stage_id);
    if ui.is_focused(stage_id) {
        var ei: i64 = 0;
        while ei < ui.events.len {
            let ev = ui.events[ei];
            if ev.kind == kui_ui::UiEventKind.KeyDown {
                let _ = on_key(d, ui.event_key_name(ev), rm);
            }
            ei += 1;
        }
    }

    var ej: i64 = 0;
    while ej < ui.events.len {
        let ev = ui.events[ej];
        let pt = kui_ui::point(ev.x, ev.y);
        if ev.kind == kui_ui::UiEventKind.MouseDown && ev.button == 1 && stage_b.contains(pt) {
            ui.set_focus(stage_id, false);
            begin_drag(d, pt, stage_b, rm);
        } else if ev.kind == kui_ui::UiEventKind.MouseMove && d.drag.active {
            drag_to(d, pt, stage_b);
        } else if ev.kind == kui_ui::UiEventKind.MouseUp && ev.button == 1 && d.drag.active {
            end_drag(d, pt, stage_b, ev.cancelled, rm);
        }
        ej += 1;
    }

    let animate = d.visible && !rm;
    let pos_off, moving = d.position.value(!animate);
    var motion_active = moving;
    let visual = (d.origin as f64) + pos_off;
    let minute: i64 = if d.drag.active || moving { snapped(visual) } else { d.value };
    let home = d.cities[d.home];
    let local_m = minute + home.offset_minutes;
    let local_precise = rem_euclid_f64(visual + home.offset_minutes, 1440.0) as f32;
    let committed_local = local(d, d.value);
    let day_word = week_label(d.weekday, local_m, zh);
    let comm_time = clock_label(committed_local, d.cycle);
    let comm_word = week_label(d.weekday, committed_local, zh);
    let comm_day_min = rem_euclid_i64(committed_local, DAY);
    let day_base = committed_local - comm_day_min;
    let aria_min = max(0, min(DAY - 1, (d.min_val as i64) + home.offset_minutes - day_base));
    let aria_max_raw = max(0, min(DAY - 1, (d.max_val as i64) + home.offset_minutes - day_base));
    let aria_max = max(comm_day_min, min(DAY - QUARTER, aria_max_raw));

    var st_radius: f32[5] = [106.0, 88.0, 77.0, 66.0, 55.0];
    var st_selected: f32[5] = [0.0, 0.0, 0.0, 0.0, 0.0];
    var st_light: f32[5] = [1.0, 1.0, 1.0, 1.0, 1.0];
    var st_phase: f32[5] = [0.0, 0.0, 0.0, 0.0, 0.0];
    var st_min: i64[5] = [0, 0, 0, 0, 0];

    var mi: i64 = 0;
    while mi < d.cities.len {
        let is_home = mi == d.home;
        let cm = minute + d.cities[mi].offset_minutes;
        d.motion[mi].radius.duration(marker_radius(mi, d.home), 0.38, !animate);
        d.motion[mi].selected.duration(if is_home { 1.0 } else { 0.0 }, 0.31, !animate);
        d.motion[mi].light.duration(if daylight(cm) { 1.0 } else { 0.0 }, 0.24, !animate);
        let rv, ra = d.motion[mi].radius.value(!animate);
        let sv, sa = d.motion[mi].selected.value(!animate);
        let lv, la = d.motion[mi].light.value(!animate);
        if ra || sa || la { motion_active = true; }
        st_radius[mi] = rv;
        st_selected[mi] = kui_ui::clamp01(sv);
        st_light[mi] = kui_ui::clamp01(lv);
        st_phase[mi] = rem_euclid_f64(visual + d.cities[mi].offset_minutes, 1440.0) as f32;
        st_min[mi] = cm;
        mi += 1;
    }
    if motion_active && animate {
        ui.request_animation_frame();
    }

    let scale = side / 300.0;
    let cx = side * 0.5;
    let cy = side * 0.5;
    let dial_lbl = if d.custom_label { d.label } else if zh { "时间" } else { "Time" };
    var stage_aria_val: u8[>..] = [];
    format(stage_aria_val, comm_time, ", ", comm_word, ", ", home.name);

    var face = kui_ui::div(ui)
        .id_u64(stage_id)
        .relative()
        .size(side)
        .flex_none()
        .rounded_full()
        .tab_index(0)
        .role(kgpui::Role.Slider)
        .aria_label(dial_lbl)
        .aria_value(stage_aria_val)
        .aria_numeric_value(comm_day_min)
        .aria_min_numeric_value(aria_min)
        .aria_max_numeric_value(aria_max)
        .aria_numeric_value_step(QUARTER)
        .focus_ring(p.focus)
        .cursor(if d.drag.active { kgpui::CursorStyle.ClosedHand } else { kgpui::CursorStyle.OpenHand })
        .child(draw_dial_face(ui, side, p, track, d.hours_start, d.hours_end, d.cities.len, local_precise, st_radius[d.home]));

    // Cardinal numerals
    let num_em = 9.8 * scale;
    let c_mins: f32[4] = [0.0, 360.0, 720.0, 1080.0];
    let c_rads: f32[4] = [127.0, 130.0, 127.0, 130.0];
    let c_ancs: f32[4] = [0.5, 0.0, 0.5, 1.0];
    let c_en: (const u8[:])[4] = ["12 AM", "6 AM", "Noon", "6 PM"];
    let c_zh: (const u8[:])[4] = ["午夜", "早 6 点", "正午", "晚 6 点"];
    let c_24: (const u8[:])[4] = ["00:00", "06:00", "12:00", "18:00"];
    var ni: i64 = 0;
    while ni < 4 {
        let lbl = if d.cycle == TimeDialCycle.TwentyFour { c_24[ni] } else if zh { c_zh[ni] } else { c_en[ni] };
        face = face.child(positioned_label(ui, lbl, dial_at(cx, cy, scale, c_mins[ni], c_rads[ni]), c_ancs[ni], num_em, p.faint));
        ni += 1;
    }

    // Markers (non-home first, home last on top)
    var pass: i64 = 0;
    while pass < 2 {
        var ki: i64 = 0;
        while ki < d.cities.len {
            let is_h = ki == d.home;
            if (pass == 0 && !is_h) || (pass == 1 && is_h) {
                let rad = st_radius[ki];
                let sel = st_selected[ki];
                let lgt = st_light[ki];
                let ph = st_phase[ki];
                let at = dial_at(cx, cy, scale, ph, rad);
                let dot = (10.0 + sel * 22.0) * scale;
                let on = working(st_min[ki], d.hours_start, d.hours_end);
                let marker_col = if on { p.success } else { p.secondary };
                let fill_col = (if on { p.success } else { p.panel }).blend(p.ink.opacity(sel));
                var knob = kui_ui::div(ui)
                    .absolute()
                    .left(at.x - dot * 0.5)
                    .top(at.y - dot * 0.5)
                    .size(dot)
                    .rounded_full()
                    .bg(fill_col)
                    .border_1()
                    .border_color(marker_col.opacity(1.0 - sel))
                    .flex_row()
                    .items_center()
                    .justify_center();
                if sel > 0.01 {
                    knob = knob.child(city_icon(ui, 14.0 * scale, lgt, p.panel.opacity(sel)));
                }
                face = face.child(knob);
                if sel < 0.999 {
                    let lbl_at = dial_at(cx, cy, scale, ph, rad - 14.0);
                    face = face.child(positioned_label(ui, d.cities[ki].code, lbl_at, 0.5, num_em, p.secondary.opacity(1.0 - sel)));
                }
            }
            ki += 1;
        }
        pass += 1;
    }

    // Center hub readout
    let center_w = side * 0.42;
    let center_el = kui_ui::div(ui)
        .absolute()
        .left((side - center_w) * 0.5)
        .top(side * 0.365)
        .w(center_w)
        .flex_col()
        .items_center()
        .gap(side * 0.007)
        .child(
            kui_ui::text_el(ui, home.name)
                .text_size(side * 0.044)
                .line_height(side * 0.052)
                .text_color(p.secondary)
                .max_w(center_w)
                .truncate(),
        )
        .child(render_clock_text(d.center_clock, ui, local_m, d.cycle, side * 0.10, p.ink, animate))
        .child(
            kui_ui::text_el(ui, day_word)
                .text_size(side * 0.039)
                .line_height(side * 0.06)
                .text_color(p.faint)
                .whitespace_nowrap(),
        );
    face = face.child(center_el);

    // City list
    let list_width = if wide { max(1.0, root_width - side - 28.0) } else { min(root_width, 420.0) };
    let tight = list_width < 360.0;
    var list = kui_ui::div(ui)
        .id_u64(cities_id)
        .flex_col()
        .gap(2.0)
        .w(list_width)
        .min_w_0()
        .role(kgpui::Role.List)
        .aria_label(if zh { "城市" } else { "Cities" });

    var li: i64 = 0;
    while li < d.cities.len {
        let city = d.cities[li];
        let sel = st_selected[li];
        let lgt = st_light[li];
        let cm = st_min[li];
        let active = li == d.home;
        let on = working(cm, d.hours_start, d.hours_end);
        let delta = (city.offset_minutes as i64) - home.offset_minutes;
        let delta_day = div_euclid_i64(cm, DAY) - div_euclid_i64(local_m, DAY);
        let off_s = utc_offset(city.offset_minutes);
        var rel_s: u8[>..] = [];
        if active { rel_s.append(if zh { "主城市" } else { "Home" }); }
        else { rel_s = difference(delta, zh); }

        var note_s: u8[>..] = [];
        if active { format(note_s, rel_s, " · ", off_s); }
        else { format(note_s, off_s, " · ", rel_s); }

        var suffix: u8[>..] = [];
        if delta_day != 0 {
            if delta_day > 0 { suffix.push('+'); }
            if zh { format(suffix, delta_day, " 天"); }
            else if abs(delta_day) == 1 { format(suffix, delta_day, " day"); }
            else { format(suffix, delta_day, " days"); }
        }

        var row_aria: u8[>..] = [];
        format(row_aria, city.name, ", ", clock_label(cm, d.cycle), ", ", rel_s);
        if on { row_aria.append(if zh { "，工作时段" } else { ", working hours" }); }
        if delta_day > 0 { row_aria.append(if zh { "，次日" } else { ", next day" }); }
        else if delta_day < 0 { row_aria.append(if zh { "，前一日" } else { ", previous day" }); }

        let row_id = kui_ui::eid_index(kui_ui::eid_child(base, "city"), li);
        let r = kui::surface_radius();

        var name_col = kui_ui::div(ui)
            .flex_1()
            .min_w_0()
            .flex_col()
            .items_start()
            .child(kui_ui::text_el(ui, city.name).text_size(14.0).line_height(18.4).text_color(p.ink).truncate())
            .child(kui_ui::text_el(ui, note_s).text_size(12.0).line_height(16.0).text_color(p.faint).truncate());

        if tight && suffix.len > 0 {
            name_col = name_col.child(
                kui_ui::text_el(ui, suffix)
                    .flex_none()
                    .px_pad(6.0)
                    .text_size(11.0)
                    .line_height(18.0)
                    .rounded(4.0)
                    .bg(p.hover)
                    .text_color(p.secondary)
                    .whitespace_nowrap(),
            );
        }

        var row_el = kui_ui::div(ui)
            .id_u64(row_id)
            .role(kgpui::Role.Button)
            .aria_label(row_aria)
            .aria_toggled(if active { kgpui::Toggled.True } else { kgpui::Toggled.False })
            .tab_index(0)
            .w_full()
            .relative()
            .min_h(52.0)
            .px_pad(if tight { 12.0 } else { 16.0 })
            .py_pad(7.0)
            .gap(if tight { 8.0 } else { 12.0 })
            .rounded(r)
            .flex_row()
            .items_center()
            .bg(selected_row.opacity(sel))
            .hover_bg(p.hover)
            .focus_ring(p.focus)
            .cursor_pointer();

        if sel > 0.01 {
            row_el = row_el.child(
                kui_ui::div(ui)
                    .absolute()
                    .inset_0()
                    .rounded(r)
                    .border_1()
                    .border_color(p.line.opacity(sel)),
            );
        }

        row_el = row_el
            .child(city_icon(ui, 16.0, lgt, if on { p.success } else { p.faint }))
            .child(name_col);

        if !tight && suffix.len > 0 {
            row_el = row_el.child(
                kui_ui::text_el(ui, suffix)
                    .flex_none()
                    .px_pad(6.0)
                    .text_size(11.0)
                    .line_height(18.0)
                    .rounded(4.0)
                    .bg(p.hover)
                    .text_color(p.secondary)
                    .whitespace_nowrap(),
            );
        }

        row_el = row_el.child(render_clock_text(d.motion[li].clock, ui, cm, d.cycle, 18.0, p.ink, animate));
        list = list.child(row_el);
        li += 1;
    }

    var root = kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .max_w(720.0)
        .items_center()
        .child(face)
        .child(list);
    if wide {
        root = root.flex_row().gap(28.0);
    } else {
        root = root.flex_col().gap(20.0);
    }

    let ev_out = if d.value_event {
        TimeDialEvent.ValueChanged
    } else if d.home_event {
        TimeDialEvent.HomeChanged
    } else {
        TimeDialEvent.None
    };
    return root, ev_out;
}

// Overlap search helpers matching extra_story/time_dial.rs
fn working_count(utc: i64) -> i64 {
    let offices: i32[4] = [-240, -420, 60, 540];
    var n: i64 = 0;
    var i: i64 = 0;
    while i < 4 {
        let m = rem_euclid_i64(utc + offices[i], DAY);
        if m >= 540 && m < 1080 { n += 1; }
        i += 1;
    }
    n
}

fn nearest_overlap(utc: i32, home_offset: i32) -> i32 {
    let u = utc as i64;
    let off = home_offset as i64;
    let start = div_euclid_i64(u + off, DAY) * DAY - off;
    var best = u;
    var best_cnt: i64 = -1;
    var best_dist: i64 = 999999999;
    var tick: i64 = 0;
    while tick < 96 {
        let m = start + tick * 15;
        let cnt = working_count(m);
        let dist = abs(m - u);
        if cnt > best_cnt || (cnt == best_cnt && dist < best_dist) {
            best_cnt = cnt;
            best_dist = dist;
            best = m;
        }
        tick += 1;
    }
    bounded_i32(best)
}

var demo_dials: TimeDial[24] = [TimeDial {}; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let slot .= demo_dials[ui.preview_slot];

    if ui.begin_demo("demo:time-dial", true) {
        let cs: TimeDialCity[4] = [
            city_new("nyc", if zh { "纽约" } else { "New York" }, "NYC", -240),
            city_new("sf", if zh { "旧金山" } else { "San Francisco" }, "SF", -420),
            city_new("lon", if zh { "伦敦" } else { "London" }, "LON", 60),
            city_new("tyo", if zh { "东京" } else { "Tokyo" }, "TYO", 540),
        ];
        slot = new(cs)
            .with_id("kui-time-dial")
            .with_default_value(INITIAL_UTC)
            .with_label(if zh { "会议时间" } else { "Call time" });
    }

    let base = kui_ui::eid_hash("kui-time-dial-story");
    let overlap_id = kui_ui::eid_child(base, "overlap");
    let reset_id = kui_ui::eid_child(base, "reset");

    let cur_utc = slot.value();
    let cur_home_off: i32 = if slot.home >= 0 && slot.home < slot.cities.len { slot.cities[slot.home].offset_minutes } else { -240 };
    let best = nearest_overlap(cur_utc, cur_home_off);
    let can_reset = cur_utc != INITIAL_UTC || home_id(slot) != "nyc";

    if ui.was_clicked(overlap_id) && best != cur_utc {
        slot.set_value(best, rm);
    }
    if ui.was_clicked(reset_id) && can_reset {
        slot.set_value(INITIAL_UTC, rm);
        slot.set_home("nyc");
    }

    let dial_el, _ = slot.render(ui);

    let after_utc = slot.value();
    let after_off: i32 = if slot.home >= 0 && slot.home < slot.cities.len { slot.cities[slot.home].offset_minutes } else { -240 };
    let best_now = nearest_overlap(after_utc, after_off);
    let can_overlap = best_now != after_utc;
    let can_reset_now = after_utc != INITIAL_UTC || home_id(slot) != "nyc";
    let wc = working_count(after_utc);

    var summary: u8[>..] = [];
    if zh {
        format(summary, "4 个办公室中有 ", wc, " 个在工作时段");
    } else {
        format(summary, wc, " of 4 offices at work");
    }

    let ov_lbl = if zh { "寻找重叠时段" } else { "Find overlap" };
    let rs_lbl = if zh { "重置" } else { "Reset" };

    var ov_btn = kui::face(ui, "", ov_lbl, 36.0, rad, kui::Tone.Clear)
        .id_u64(overlap_id)
        .border_1()
        .border_color(p.line)
        .px_pad(12.0)
        .gap(7.0)
        .child(kui::glyph_icon(ui, kui::Glyph.Clock, 15.0, p.ink))
        .child(kui_ui::text_el(ui, ov_lbl).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap());
    if !can_overlap {
        ov_btn = ov_btn.opacity(0.42).tab_index(-1).disabled(true).cursor(kgpui::CursorStyle.Arrow);
    } else {
        ov_btn = ov_btn.hover_bg(p.hover);
    }

    var rs_btn = kui::face(ui, "", rs_lbl, 36.0, rad, kui::Tone.Clear)
        .id_u64(reset_id)
        .border_1()
        .border_color(p.line)
        .px_pad(12.0)
        .gap(7.0)
        .child(kui::glyph_icon(ui, kui::Glyph.Undo, 15.0, p.ink))
        .child(kui_ui::text_el(ui, rs_lbl).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap());
    if !can_reset_now {
        rs_btn = rs_btn.opacity(0.42).tab_index(-1).disabled(true).cursor(kgpui::CursorStyle.Arrow);
    } else {
        rs_btn = rs_btn.hover_bg(p.hover);
    }

    let max_w_px: f32 = if ui.viewport_w >= 720.0 { 768.0 } else { 570.0 };
    kui_ui::div(ui)
        .w_full()
        .max_w(max_w_px)
        .flex_col()
        .px_pad(if ui.viewport_w < 420.0 { 12.0 } else { 24.0 })
        .py_pad(24.0)
        .gap(28.0)
        .child(dial_el)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .flex_wrap()
                .items_center()
                .justify_between()
                .gap_x(14.0)
                .gap_y(10.0)
                .child(kui_ui::text_el(ui, summary).text_size(13.0).text_color(p.secondary))
                .child(
                    kui_ui::div(ui)
                        .flex_row()
                        .flex_wrap()
                        .gap(8.0)
                        .child(ov_btn)
                        .child(rs_btn),
                ),
        )
}
