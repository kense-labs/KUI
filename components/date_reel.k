// DateReel — Select a civil date or time on momentum-driven cylindrical reels with 3-region lens mask.
// Source-to-source pure-K port of KUI `registry/src/components/date_reel.rs` & `extra_story/date_reel.rs`.

namespace kui_date_reel;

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
import foundation.init;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.form_dates;

let MAX_WIDTH: f32 = 520.0;
let HALF_ROWS: i32 = 5;
let WHEEL_ANGLE: f32 = 0.388;

enum DateReelMode {
    DateTime,
    Date,
    Time,
}

enum MinuteStep {
    One,
    Five,
    Ten,
    Fifteen,
    Thirty,
}

enum HourCycle {
    Twelve,
    TwentyFour,
}

enum DateReelLocale {
    English,
    Chinese,
}

enum ConfirmState {
    Idle,
    Pending,
    Success,
    Error,
}

enum DateReelEvent {
    None,
    Changed,
    ConfirmRequested,
}

enum Lane {
    Day,
    Month,
    Date,
    Year,
    Hour,
    Minute,
    Period,
}

fn lane_idx(l: Lane) -> i64 {
    match l {
        Day => 0,
        Month => 1,
        Date => 2,
        Year => 3,
        Hour => 4,
        Minute => 5,
        Period => 6,
    }
}

fn step_minutes(s: MinuteStep) -> i32 {
    match s {
        One => 1,
        Five => 5,
        Ten => 10,
        Fifteen => 15,
        Thirty => 30,
    }
}

struct CivilDateTime {
    date: kui::CivilDate = kui::CivilDate { year: 2026, month: 9, day: 24 },
    hour: i32 = 9,
    minute: i32 = 0,
}

fn at(d: kui::CivilDate, h: i32, m: i32) -> CivilDateTime {
    CivilDateTime { date: d, hour: max(0, min(23, h)), minute: max(0, min(59, m)) }
}

fn dt_eq(a: CivilDateTime, b: CivilDateTime) -> bool {
    kui::date_eq(a.date, b.date) && a.hour == b.hour && a.minute == b.minute
}

fn shift_year(d: kui::CivilDate, years: i32, forward: bool) -> kui::CivilDate {
    let y = max(1, min(9999, if forward { d.year + years } else { d.year - years }));
    let day = min(d.day, kui::days_in_month(y, d.month));
    kui::CivilDate { year: y, month: d.month, day: day }
}

fn clamp_date(d: kui::CivilDate, lo: kui::CivilDate, hi: kui::CivilDate) -> kui::CivilDate {
    if kui::date_cmp(d, lo) < 0 { return lo; }
    if kui::date_cmp(d, hi) > 0 { return hi; }
    d
}

fn rem_euclid_i32(a: i32, m: i32) -> i32 {
    let r = a % m;
    if r < 0 { r + m } else { r }
}

struct DateReelLabels {
    day: const u8[:] = "Day",
    month: const u8[:] = "Month",
    date: const u8[:] = "Date",
    year: const u8[:] = "Year",
    hour: const u8[:] = "Hour",
    minute: const u8[:] = "Minute",
    period: const u8[:] = "AM or PM",
    at_sep: const u8[:] = " at ",
    quick_picks: const u8[:] = "Quick picks",
    confirm: const u8[:] = "Schedule",
    pending: const u8[:] = "Scheduling",
    success: const u8[:] = "Scheduled",
    retry: const u8[:] = "Try again",
}

fn labels_for_locale(loc: DateReelLocale) -> DateReelLabels {
    if loc == DateReelLocale.Chinese {
        return DateReelLabels {
            day: "日期",
            month: "月份",
            date: "日",
            year: "年份",
            hour: "小时",
            minute: "分钟",
            period: "上午或下午",
            at_sep: " ",
            quick_picks: "快捷日期",
            confirm: "安排发送",
            pending: "正在安排",
            success: "已安排",
            retry: "重试",
        };
    }
    DateReelLabels {}
}

fn lane_label(l: Lane, w: DateReelLabels) -> const u8[:] {
    match l {
        Day => w.day,
        Month => w.month,
        Date => w.date,
        Year => w.year,
        Hour => w.hour,
        Minute => w.minute,
        Period => w.period,
    }
}

struct DateReelPreset {
    label: const u8[:] = "",
    value: CivilDateTime = CivilDateTime {},
}

fn preset_new(label: const u8[:], value: CivilDateTime) -> DateReelPreset {
    DateReelPreset { label: label, value: value }
}

// --- Range & Spin Physics (exact 1:1 port of date_reel.rs:233-405) ---

struct Range {
    last: i32 = 0,
    wraps: bool = false,
}

fn range_index(r: Range, raw: i32) -> i32 {
    if r.wraps { return rem_euclid_i32(raw, r.last + 1); }
    max(0, min(r.last, raw))
}

fn range_nearest(r: Range, position: f32, index: i32) -> f32 {
    if !r.wraps { return range_index(r, index) as f32; }
    let count = (r.last + 1) as f32;
    let idx = range_index(r, index) as f32;
    idx + round((position - idx) / count) * count
}

fn range_rubber(r: Range, position: f32) -> f32 {
    if r.wraps { return position; }
    let bound = kui_ui::clampf(position, 0.0, r.last);
    let beyond = position - bound;
    bound + beyond * 0.48 / (1.0 + abs(beyond) * 0.45)
}

enum TravelKind {
    None,
    Spring,
    Glide,
}

struct Spin {
    position: f32 = 0.0,
    target: f32 = 0.0,
    velocity: f32 = 0.0,
    delay: f32 = 0.0,
    travel: TravelKind = TravelKind.None,
    tr_start: f32 = 0.0,
    tr_vel: f32 = 0.0,
    tr_decay: f32 = 0.0,
    tr_end: f32 = 0.0,
    tr_elapsed: f32 = 0.0,
}

fn spin_reset(s: Spin&, target: f32) {
    s.position = target;
    s.target = target;
    s.velocity = 0.0;
    s.delay = 0.0;
    s.travel = TravelKind.None;
    s.tr_elapsed = 0.0;
}

fn spin_seek(s: Spin&, target: f32, delay: f32, immediate: bool) {
    if immediate || (abs(target - s.position) < 0.0005 && abs(s.velocity) < 0.001) {
        spin_reset(s, target);
        return;
    }
    s.target = target;
    s.delay = delay;
    s.travel = TravelKind.Spring;
    s.tr_start = s.position;
    s.tr_vel = s.velocity;
    s.tr_elapsed = 0.0;
}

fn spin_coast(s: Spin&, r: Range, speed: f32, immediate: bool) {
    let vel = kui_ui::clampf(speed, -70.0, 70.0);
    let raw_tgt = round(s.position + vel / 7.4);
    let tgt = if r.wraps { raw_tgt } else { kui_ui::clampf(raw_tgt, 0.0, r.last) };
    let delta = tgt - s.position;
    if !immediate && abs(vel) >= 2.6 && delta * vel > 0.0 && abs(delta) > 0.8 {
        let decay = abs(vel) / abs(delta);
        s.target = tgt;
        s.delay = 0.0;
        s.travel = TravelKind.Glide;
        s.tr_start = s.position;
        s.tr_vel = vel;
        s.tr_decay = decay;
        s.tr_end = log(abs(delta) / 0.46) / decay;
        s.tr_elapsed = 0.0;
    } else {
        let closest = if r.wraps { round(s.position) } else { kui_ui::clampf(round(s.position), 0.0, r.last) };
        spin_seek(s, closest, 0.0, immediate);
    }
}

fn spin_advance(s: Spin&, dt_in: f32) {
    var dt = dt_in;
    var iters: i64 = 0;
    while dt > 0.0 && iters < 4 {
        iters += 1;
        if s.delay > 0.0 {
            let wait = s.delay;
            s.delay = max(0.0, wait - dt);
            if wait >= dt { return; }
            dt = dt - wait;
        }
        if s.travel == TravelKind.Glide {
            let next = min(s.tr_elapsed + dt, s.tr_end);
            let damping = exp(-s.tr_decay * next);
            s.position = s.tr_start + s.tr_vel * (1.0 - damping) / s.tr_decay;
            s.velocity = s.tr_vel * damping;
            if next >= s.tr_end {
                let rem = max(0.0, s.tr_elapsed + dt - s.tr_end);
                spin_seek(s, s.target, 0.0, false);
                dt = rem;
            } else {
                s.tr_elapsed = next;
                return;
            }
        } else if s.travel == TravelKind.Spring {
            let el = s.tr_elapsed + dt;
            let offset = s.tr_start - s.target;
            let omega: f32 = 17.0;
            let carry = s.tr_vel + omega * offset;
            let decay = exp(-omega * el);
            s.position = s.target + (offset + carry * el) * decay;
            s.velocity = (s.tr_vel - omega * carry * el) * decay;
            if abs(s.position - s.target) < 0.009 && abs(s.velocity) < 0.09 {
                spin_reset(s, s.target);
            } else {
                s.tr_elapsed = el;
            }
            return;
        } else {
            return;
        }
    }
}

struct ReelDrag {
    active: bool = false,
    lane: Lane = Lane.Day,
    start_y: f32 = 0.0,
    origin: f32 = 0.0,
    prev_target: f32 = 0.0,
    prev_change: bool = false,
    last_y: f32 = 0.0,
    last_secs: f64 = 0.0,
    velocity: f32 = 0.0,
    row_h: f32 = 42.0,
    moved: bool = false,
}

struct DateReel {
    id_str: const u8[:] = "date-reel",
    mode: DateReelMode = DateReelMode.DateTime,
    hour_cycle: HourCycle = HourCycle.Twelve,
    minute_step: MinuteStep = MinuteStep.Five,
    locale: DateReelLocale = DateReelLocale.English,
    custom_locale: bool = false,
    has_custom_labels: bool = false,
    custom_labels: DateReelLabels = DateReelLabels {},
    has_title: bool = false,
    title: const u8[:] = "",
    has_label: bool = false,
    label: const u8[:] = "",
    has_accent: bool = false,
    accent: kgpui::Hsla = kgpui::Hsla { .. },
    start: CivilDateTime = CivilDateTime { date: kui::CivilDate { year: 2026, month: 9, day: 24 }, hour: 9, minute: 0 },
    has_today: bool = false,
    today_date: kui::CivilDate = kui::CivilDate { year: 2026, month: 9, day: 24 },
    has_min: bool = false,
    min_date: kui::CivilDate = kui::CivilDate { year: 2026, month: 8, day: 25 },
    has_max: bool = false,
    max_date: kui::CivilDate = kui::CivilDate { year: 2027, month: 9, day: 24 },
    controlled: bool = false,
    external: CivilDateTime = CivilDateTime {},
    committed: CivilDateTime = CivilDateTime {},
    pending_revert: bool = false,
    revert_target: CivilDateTime = CivilDateTime {},
    has_custom_presets: bool = false,
    custom_presets: DateReelPreset[..8] = [],
    intro: bool = true,
    entered: bool = false,
    paused: bool = false,
    visible: bool = true,
    speed: f32 = 1.0,
    spins: Spin[7] = [Spin {}; 7],
    drag: ReelDrag = ReelDrag {},
    user_change: bool = false,
    last_frame_valid: bool = false,
    last_frame_secs: f64 = 0.0,
    measured_w: f32 = 0.0,
    // Wheel remainder accumulation
    has_wheel_lane: bool = false,
    wheel_lane: Lane = Lane.Day,
    wheel_secs: f64 = 0.0,
    wheel_rem: f32 = 0.0,
    // Typeahead search (700ms window)
    has_search: bool = false,
    search_lane: Lane = Lane.Day,
    search_buf: u8[..16] = [],
    search_secs: f64 = 0.0,
    // Confirmation state
    confirm_enabled: bool = false,
    host_confirm: bool = false,
    confirm_state: ConfirmState = ConfirmState.Idle,
    confirm_epoch: u64 = 0,
    confirm_start_secs: f64 = 0.0,
    confirm_target: CivilDateTime = CivilDateTime {},
    error_buf: u8[..256] = [],
    has_error: bool = false,
    announce_buf: u8[..128] = [],
    has_announce: bool = false,
    // Event flags for callers
    changed_event: bool = false,
    confirm_event: bool = false,
}

fn today_of(r: const DateReel&) -> kui::CivilDate {
    let raw = if r.has_today { r.today_date } else { r.start.date };
    clamp_date(raw, kui::CivilDate { year: 1, month: 1, day: 1 }, kui::CivilDate { year: 9999, month: 12, day: 31 })
}

fn limits(r: const DateReel&) -> kui::CivilDate, kui::CivilDate {
    let t = today_of(r);
    let is_date = r.mode == DateReelMode.Date;
    let lo_raw = if r.has_min { r.min_date } else if is_date { shift_year(t, 100, false) } else { kui::add_days(t, -30) };
    let hi_raw = if r.has_max { r.max_date } else { shift_year(t, if is_date { 10 } else { 1 }, true) };
    let smin = kui::CivilDate { year: 1, month: 1, day: 1 };
    let smax = kui::CivilDate { year: 9999, month: 12, day: 31 };
    let lo = clamp_date(if kui::date_cmp(lo_raw, hi_raw) <= 0 { lo_raw } else { hi_raw }, smin, smax);
    let hi = clamp_date(if kui::date_cmp(lo_raw, hi_raw) <= 0 { hi_raw } else { lo_raw }, smin, smax);
    return lo, hi;
}

fn normalize(r: const DateReel&, v: CivilDateTime) -> CivilDateTime {
    let lo, hi = limits(r);
    if r.mode == DateReelMode.Date {
        return at(clamp_date(v.date, lo, hi), v.hour, v.minute);
    }
    let step = step_minutes(r.minute_step);
    let total = v.hour * 60 + ((v.minute + step / 2) / step) * step;
    let day = clamp_date(kui::add_days(v.date, total / 1440), lo, hi);
    let final_m = if kui::date_eq(day, hi) && kui::date_cmp(v.date, hi) >= 0 && total >= 1440 {
        1440 - step
    } else {
        total % 1440
    };
    at(day, final_m / 60, final_m % 60)
}

fn active_lanes(r: const DateReel&) -> Lane[..4] {
    var out: Lane[..4] = [];
    if r.mode == DateReelMode.Date {
        out.push(Lane.Month);
        out.push(Lane.Date);
        out.push(Lane.Year);
        return out;
    }
    if r.mode == DateReelMode.DateTime {
        out.push(Lane.Day);
    }
    out.push(Lane.Hour);
    out.push(Lane.Minute);
    if r.hour_cycle == HourCycle.Twelve {
        out.push(Lane.Period);
    }
    out
}

fn lane_range(r: const DateReel&, l: Lane) -> Range {
    let lo, hi = limits(r);
    match l {
        Day => Range { last: (kui::civil_serial(hi) - kui::civil_serial(lo)) as i32, wraps: false },
        Month => Range { last: 11, wraps: true },
        Date => Range { last: 30, wraps: true },
        Year => Range { last: hi.year - lo.year, wraps: false },
        Hour => Range { last: if r.hour_cycle == HourCycle.Twelve { 11 } else { 23 }, wraps: true },
        Minute => Range { last: 60 / step_minutes(r.minute_step) - 1, wraps: true },
        Period => Range { last: 1, wraps: false },
    }
}

fn indices_for(r: const DateReel&, v: CivilDateTime) -> i32[7] {
    let lo, _ = limits(r);
    let h_mod: i32 = if r.hour_cycle == HourCycle.Twelve { 12 } else { 24 };
    [
        (kui::civil_serial(v.date) - kui::civil_serial(lo)) as i32,
        v.date.month - 1,
        v.date.day - 1,
        v.date.year - lo.year,
        v.hour % h_mod,
        v.minute / step_minutes(r.minute_step),
        v.hour / 12,
    ]
}

fn reset_reel(r: DateReel&) {
    let v = normalize(r, r.start);
    r.committed = v;
    r.external = v;
    let idxs = indices_for(r, v);
    var i: i64 = 0;
    while i < 7 {
        spin_reset(r.spins[i], idxs[i]);
        i += 1;
    }
}

fn new() -> DateReel {
    var r = DateReel {};
    reset_reel(r);
    r
}

fn with_id(r: DateReel, id: const u8[:]) -> DateReel { DateReel { id_str: id, ..r } }
fn with_mode(r: DateReel, mode: DateReelMode) -> DateReel {
    var out = DateReel { mode: mode, ..r };
    reset_reel(out);
    out
}
fn with_default_value(r: DateReel, v: CivilDateTime) -> DateReel {
    var out = DateReel { start: v, ..r };
    reset_reel(out);
    out
}
fn with_value(r: DateReel, v: CivilDateTime) -> DateReel {
    var out = DateReel { start: v, controlled: true, ..r };
    reset_reel(out);
    out
}
fn with_today(r: DateReel, t: kui::CivilDate) -> DateReel {
    var out = DateReel { has_today: true, today_date: t, ..r };
    reset_reel(out);
    out
}
fn with_min_date(r: DateReel, d: kui::CivilDate) -> DateReel {
    var out = DateReel { has_min: true, min_date: d, ..r };
    reset_reel(out);
    out
}
fn with_max_date(r: DateReel, d: kui::CivilDate) -> DateReel {
    var out = DateReel { has_max: true, max_date: d, ..r };
    reset_reel(out);
    out
}
fn with_minute_step(r: DateReel, step: MinuteStep) -> DateReel {
    var out = DateReel { minute_step: step, ..r };
    reset_reel(out);
    out
}
fn with_hour_cycle(r: DateReel, cycle: HourCycle) -> DateReel {
    var out = DateReel { hour_cycle: cycle, ..r };
    reset_reel(out);
    out
}
fn with_locale(r: DateReel, loc: DateReelLocale) -> DateReel {
    DateReel { locale: loc, custom_locale: true, ..r }
}
fn with_labels(r: DateReel, lbls: DateReelLabels) -> DateReel {
    DateReel { has_custom_labels: true, custom_labels: lbls, ..r }
}
fn with_presets(r: DateReel, ps: const DateReelPreset[:]) -> DateReel {
    var out = r;
    out.has_custom_presets = true;
    out.custom_presets.resize(0);
    let n = min(ps.len, 8);
    var i: i64 = 0;
    while i < n { out.custom_presets.push(ps[i]); i += 1; }
    out
}
fn with_title(r: DateReel, t: const u8[:]) -> DateReel { DateReel { has_title: true, title: t, ..r } }
fn with_label(r: DateReel, l: const u8[:]) -> DateReel { DateReel { has_label: true, label: l, ..r } }
fn with_intro(r: DateReel, enabled: bool) -> DateReel { DateReel { intro: enabled, ..r } }
fn with_speed(r: DateReel, spd: f32) -> DateReel { DateReel { speed: max(0.05, min(10.0, spd)), ..r } }
fn with_paused(r: DateReel, paused: bool) -> DateReel { DateReel { paused: paused, ..r } }
fn with_accent(r: DateReel, col: kgpui::Hsla) -> DateReel { DateReel { has_accent: true, accent: col, ..r } }
fn with_confirm(r: DateReel, host_driven: bool = false) -> DateReel {
    DateReel { confirm_enabled: true, host_confirm: host_driven, ..r }
}

fn value(r: const DateReel&) -> CivilDateTime { r.committed }
fn confirm_state(r: const DateReel&) -> ConfirmState { r.confirm_state }
fn error_text(r: const DateReel&) -> const u8[:] { if r.has_error { r.error_buf } else { "" } }
fn set_paused(r: DateReel&, paused: bool) { r.paused = paused; }
fn set_visible(r: DateReel&, vis: bool) { r.visible = vis; }

fn is_immediate(r: const DateReel&, rm: bool) -> bool {
    r.paused || rm || kui::disabled_motion()
}

fn invalidate_result(r: DateReel&) {
    if r.confirm_state != ConfirmState.Pending {
        r.confirm_state = ConfirmState.Idle;
        r.has_error = false;
        r.error_buf.resize(0);
    }
}

fn retarget(r: DateReel&, val: CivilDateTime, stagger: bool, immediate: bool, intro: bool) {
    let idxs = indices_for(r, val);
    let lanes = active_lanes(r);
    var i: i64 = 0;
    while i < lanes.len {
        let l = lanes[i];
        let li = lane_idx(l);
        let rng = lane_range(r, l);
        let end = range_nearest(rng, r.spins[li].position, idxs[li]);
        if intro {
            spin_reset(r.spins[li], range_rubber(rng, end - 2.0 - i * 0.75));
        }
        if abs(r.spins[li].target - end) > 0.001 || immediate {
            spin_seek(r.spins[li], end, if stagger { (i as f32) * 0.044 } else { 0.0 }, immediate);
        }
        i += 1;
    }
}

fn set_value(r: DateReel&, val: CivilDateTime, rm: bool = false) {
    let v = normalize(r, val);
    r.drag.active = false;
    r.external = v;
    r.committed = v;
    r.user_change = false;
    r.pending_revert = false;
    invalidate_result(r);
    retarget(r, v, true, is_immediate(r, rm), false);
}

fn set_today(r: DateReel&, today: kui::CivilDate, rm: bool = false) {
    let old_min, _ = limits(r);
    r.has_today = true;
    r.today_date = today;
    let new_min, _ = limits(r);
    let day_off = (kui::civil_serial(old_min) - kui::civil_serial(new_min)) as f32;
    let yr_off = (old_min.year - new_min.year) as f32;
    spin_reset(r.spins[0], r.spins[0].position + day_off);
    spin_reset(r.spins[3], r.spins[3].position + yr_off);
    set_value(r, r.committed, rm);
}

fn moment(r: const DateReel&, goals: bool) -> CivilDateTime {
    let lo, hi = limits(r);
    let pick = fn_pick_idx(r, goals);
    var day = r.committed.date;
    if r.mode == DateReelMode.DateTime {
        day = kui::add_days(lo, pick[0]);
    } else if r.mode == DateReelMode.Date {
        let yr = lo.year + pick[3];
        let mo = pick[1] + 1;
        let d = min(pick[2] + 1, kui::days_in_month(yr, mo));
        day = clamp_date(kui::CivilDate { year: yr, month: mo, day: d }, lo, hi);
    }
    if r.mode == DateReelMode.Date {
        return at(day, r.committed.hour, r.committed.minute);
    }
    var hr = pick[4];
    if r.hour_cycle == HourCycle.Twelve {
        hr += pick[6] * 12;
    }
    at(day, hr, pick[5] * step_minutes(r.minute_step))
}

fn fn_pick_idx(r: const DateReel&, goals: bool) -> i32[7] {
    var out: i32[7] = [0, 0, 0, 0, 0, 0, 0];
    let ls: Lane[7] = [Lane.Day, Lane.Month, Lane.Date, Lane.Year, Lane.Hour, Lane.Minute, Lane.Period];
    var i: i64 = 0;
    while i < 7 {
        let sp = r.spins[i];
        let v = if goals { sp.target } else { sp.position };
        out[i] = range_index(lane_range(r, ls[i]), round(v) as i32);
        i += 1;
    }
    out
}

fn any_traveling(r: const DateReel&) -> bool {
    var i: i64 = 0;
    while i < 7 {
        if r.spins[i].travel != TravelKind.None { return true; }
        i += 1;
    }
    false
}

fn aim(r: DateReel&, l: Lane, next: f32, rm: bool) {
    let rng = lane_range(r, l);
    let tgt = if rng.wraps { next } else { kui_ui::clampf(next, 0.0, rng.last) };
    spin_seek(r.spins[lane_idx(l)], tgt, 0.0, is_immediate(r, rm));
    r.user_change = true;
    invalidate_result(r);
}

fn words_of(r: const DateReel&, zh: bool) -> DateReelLabels {
    if r.has_custom_labels { return r.custom_labels; }
    let loc = if r.custom_locale { r.locale } else if zh { DateReelLocale.Chinese } else { DateReelLocale.English };
    labels_for_locale(loc)
}

fn is_zh_locale(r: const DateReel&, zh_ui: bool) -> bool {
    if r.custom_locale { return r.locale == DateReelLocale.Chinese; }
    zh_ui
}

fn entry(r: const DateReel&, l: Lane, index: i32, active: CivilDateTime, zh_ui: bool = false) -> u8[>..], bool {
    let zh = is_zh_locale(r, zh_ui);
    let lo, hi = limits(r);
    let invalid_date = l == Lane.Date && (index + 1) > kui::days_in_month(active.date.year, active.date.month);
    var avail = true;
    var out: u8[>..] = [];
    if l == Lane.Day {
        let d = kui::add_days(lo, index);
        if kui::date_eq(d, today_of(r)) {
            out.append(if zh { "今天" } else { "Today" });
        } else if zh {
            let sw: (const u8[:])[7] = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"];
            format(out, sw[kui::weekday_sun0(d)], " ", d.month, "月", d.day, "日");
        } else {
            let sw: (const u8[:])[7] = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
            format(out, sw[kui::weekday_sun0(d)], ", ", kui::month_abbr(d.month), " ", d.day);
        }
    } else if l == Lane.Month {
        let first = kui::CivilDate { year: active.date.year, month: index + 1, day: 1 };
        let end = kui::CivilDate { year: active.date.year, month: index + 1, day: kui::days_in_month(active.date.year, index + 1) };
        avail = kui::date_cmp(first, hi) <= 0 && kui::date_cmp(end, lo) >= 0;
        out.append(kui::month_name(index + 1, zh));
    } else if l == Lane.Date {
        if invalid_date {
            avail = false;
        } else {
            let d = kui::CivilDate { year: active.date.year, month: active.date.month, day: index + 1 };
            avail = kui::date_cmp(d, lo) >= 0 && kui::date_cmp(d, hi) <= 0;
        }
        format(out, index + 1);
    } else if l == Lane.Year {
        format(out, lo.year + index);
    } else if l == Lane.Hour {
        if r.hour_cycle == HourCycle.Twelve {
            format(out, if index == 0 { 12 } else { index });
        } else {
            if index < 10 { out.push('0'); }
            format(out, index);
        }
    } else if l == Lane.Minute {
        let m = index * step_minutes(r.minute_step);
        if m < 10 { out.push('0'); }
        format(out, m);
    } else {
        if zh { out.append(if index == 0 { "上午" } else { "下午" }); }
        else { out.append(if index == 0 { "AM" } else { "PM" }); }
    }
    return out, avail;
}

fn full_date(r: const DateReel&, v: CivilDateTime, zh_ui: bool = false) -> u8[>..] {
    let zh = is_zh_locale(r, zh_ui);
    var out: u8[>..] = [];
    let wd = kui::weekday_sun0(v.date);
    if zh {
        let wz: (const u8[:])[7] = ["星期日", "星期一", "星期二", "星期三", "星期四", "星期五", "星期六"];
        format(out, v.date.year, "年", v.date.month, "月", v.date.day, "日 ", wz[wd]);
    } else {
        let we: (const u8[:])[7] = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"];
        format(out, we[wd], ", ", kui::month_name(v.date.month, false), " ", v.date.day, ", ", v.date.year);
    }
    out
}

fn summary(r: const DateReel&, v: CivilDateTime, zh_ui: bool = false) -> u8[>..] {
    let zh = is_zh_locale(r, zh_ui);
    let delta = kui::civil_serial(v.date) - kui::civil_serial(today_of(r));
    let wd = kui::weekday_sun0(v.date);
    var day: u8[>..] = [];
    if r.mode != DateReelMode.Time {
        if zh {
            let wz: (const u8[:])[7] = ["星期日", "星期一", "星期二", "星期三", "星期四", "星期五", "星期六"];
            if delta == -1 { day.append("昨天"); }
            else if delta == 0 { day.append("今天"); }
            else if delta == 1 { day.append("明天"); }
            else if delta >= 2 && delta <= 6 { day.append(wz[wd]); }
            else if delta >= 7 && delta <= 30 { format(day, delta, " 天后"); }
            else { format(day, v.date.year, "年", v.date.month, "月", v.date.day, "日"); }
        } else {
            let we: (const u8[:])[7] = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"];
            if delta == -1 { day.append("Yesterday"); }
            else if delta == 0 { day.append("Today"); }
            else if delta == 1 { day.append("Tomorrow"); }
            else if delta >= 2 && delta <= 6 { day.append(we[wd]); }
            else if delta >= 7 && delta <= 30 { format(day, "In ", delta, " days"); }
            else { format(day, kui::month_abbr(v.date.month), " ", v.date.day, ", ", v.date.year); }
        }
    }
    if r.mode == DateReelMode.Date { return day; }
    var tm: u8[>..] = [];
    if r.hour_cycle == HourCycle.TwentyFour {
        if v.hour < 10 { tm.push('0'); }
        format(tm, v.hour, ":");
        if v.minute < 10 { tm.push('0'); }
        format(tm, v.minute);
    } else if zh {
        let pm = v.hour >= 12;
        let h12 = if (v.hour % 12) == 0 { 12 } else { v.hour % 12 };
        format(tm, if pm { "下午" } else { "上午" }, h12, ":");
        if v.minute < 10 { tm.push('0'); }
        format(tm, v.minute);
    } else {
        let pm = v.hour >= 12;
        let h12 = if (v.hour % 12) == 0 { 12 } else { v.hour % 12 };
        format(tm, h12, ":");
        if v.minute < 10 { tm.push('0'); }
        format(tm, v.minute, if pm { " PM" } else { " AM" });
    }
    if day.len == 0 {
        day.append(tm);
        return day;
    }
    day.append(words_of(r, zh_ui).at_sep);
    day.append(tm);
    day
}

fn commit(r: DateReel&, rm: bool, zh_ui: bool = false) {
    if r.drag.active || any_traveling(r) || !r.user_change { return; }
    let next = moment(r, true);
    retarget(r, next, false, is_immediate(r, rm), false);
    if any_traveling(r) { return; }
    r.user_change = false;
    if dt_eq(next, r.committed) { return; }
    r.committed = next;
    let sum = summary(r, next, zh_ui);
    r.announce_buf.resize(0);
    let n = min(sum.len, 128);
    if n > 0 { r.announce_buf.append(sum[0..n]); }
    r.has_announce = true;
    r.changed_event = true;
    if r.controlled {
        r.pending_revert = true;
        r.revert_target = next;
    }
}

fn activate_preset(r: DateReel&, val: CivilDateTime, rm: bool) {
    r.drag.active = false;
    r.user_change = true;
    invalidate_result(r);
    retarget(r, val, true, is_immediate(r, rm), false);
}

fn schedule(r: DateReel&) -> bool {
    if !r.confirm_enabled { return false; }
    if r.confirm_state == ConfirmState.Pending || r.confirm_state == ConfirmState.Success { return false; }
    if r.drag.active || any_traveling(r) { return false; }
    r.confirm_state = ConfirmState.Pending;
    r.confirm_epoch += 1;
    r.confirm_start_secs = kui_ui::now_secs();
    r.confirm_target = r.committed;
    r.has_error = false;
    r.error_buf.resize(0);
    if r.host_confirm {
        r.confirm_event = true;
    }
    true
}

fn finish_confirm(r: DateReel&, ok: bool, err_msg: const u8[:], zh_ui: bool = false) -> bool {
    if r.confirm_state != ConfirmState.Pending { return false; }
    if !dt_eq(r.confirm_target, r.committed) {
        r.confirm_state = ConfirmState.Idle;
        r.has_error = false;
        r.error_buf.resize(0);
        return false;
    }
    let w = words_of(r, zh_ui);
    if ok {
        r.confirm_state = ConfirmState.Success;
        r.announce_buf.resize(0);
        let n = min(w.success.len, 128);
        if n > 0 { r.announce_buf.append(w.success[0..n]); }
        r.has_announce = true;
    } else {
        r.confirm_state = ConfirmState.Error;
        r.error_buf.resize(0);
        let en = min(err_msg.len, 256);
        if en > 0 { r.error_buf.append(err_msg[0..en]); }
        r.has_error = en > 0;
        r.announce_buf.resize(0);
        let an = min(err_msg.len, 128);
        if an > 0 { r.announce_buf.append(err_msg[0..an]); }
        r.has_announce = an > 0;
    }
    true
}

fn to_lower_ascii(b: u8) -> u8 {
    if b >= 'A' && b <= 'Z' { return b + 32; }
    b
}

fn str_eq_lower(s: const u8[:], q: const u8[:], strip_zero: bool) -> bool {
    var start: i64 = 0;
    if strip_zero {
        while start + 1 < s.len && s[start] == '0' { start += 1; }
    }
    let rem = s.len - start;
    if rem != q.len { return false; }
    var i: i64 = 0;
    while i < rem {
        if to_lower_ascii(s[start + i]) != to_lower_ascii(q[i]) { return false; }
        i += 1;
    }
    true
}

fn str_starts_lower(s: const u8[:], q: const u8[:]) -> bool {
    if s.len < q.len { return false; }
    var i: i64 = 0;
    while i < q.len {
        if to_lower_ascii(s[i]) != to_lower_ascii(q[i]) { return false; }
        i += 1;
    }
    true
}

fn find_match(r: const DateReel&, l: Lane, query: const u8[:], rng: Range, current: f32, zh_ui: bool) -> f32, bool {
    if query.len == 0 { return 0.0, false; }
    if l == Lane.Year {
        let lo, _ = limits(r);
        let lower = lo.year;
        let upper = lower + rng.last;
        var parsed: i64 = 0;
        var i: i64 = 0;
        while i < query.len {
            let ch = query[i];
            if ch < '0' || ch > '9' { return 0.0, false; }
            parsed = parsed * 10 + (ch - '0');
            i += 1;
        }
        if parsed >= lower && parsed <= upper {
            return (parsed - lower) as f32, true;
        }
        if query.len > 6 { return 0.0, false; }
        let scales: i64[6] = [1, 10, 100, 1000, 10000, 100000];
        var si: i64 = 0;
        while si < 6 {
            let sc = scales[si];
            let lo_y = parsed * sc;
            let hi_y = lo_y + sc - 1;
            if lo_y <= upper && hi_y >= lower {
                let best = max(lo_y, lower);
                return (best - lower) as f32, true;
            }
            si += 1;
        }
        return 0.0, false;
    }
    let active = moment(r, true);
    let lim = if l == Lane.Day { min(rng.last, 732) } else { rng.last };
    var idx: i32 = 0;
    while idx <= lim {
        let txt, _ = entry(r, l, idx, active, zh_ui);
        if str_eq_lower(txt, query, false) || str_eq_lower(txt, query, true) {
            return range_nearest(rng, current, idx), true;
        }
        idx += 1;
    }
    idx = 0;
    while idx <= lim {
        let txt, _ = entry(r, l, idx, active, zh_ui);
        if str_starts_lower(txt, query) {
            return range_nearest(rng, current, idx), true;
        }
        idx += 1;
    }
    return 0.0, false;
}

fn lane_page_size(r: const DateReel&, l: Lane) -> f32 {
    match l {
        Day => 7.0,
        Date => 7.0,
        Month => 3.0,
        Year => 10.0,
        Hour => if r.hour_cycle == HourCycle.Twelve { 3.0 } else { 6.0 },
        Minute => max(1.0, round(15.0 / (step_minutes(r.minute_step) as f32))),
        Period => 1.0,
    }
}

fn build_quick_picks(r: const DateReel&, zh_ui: bool) -> DateReelPreset[..8] {
    var out: DateReelPreset[..8] = [];
    if r.has_custom_presets {
        var i: i64 = 0;
        while i < r.custom_presets.len {
            out.push(preset_new(r.custom_presets[i].label, normalize(r, r.custom_presets[i].value)));
            i += 1;
        }
        return out;
    }
    if r.mode != DateReelMode.DateTime { return out; }
    let zh = is_zh_locale(r, zh_ui);
    let today = today_of(r);
    let mon0 = (kui::weekday_sun0(today) + 6) % 7;
    let next_mon = 7 - mon0;
    out.push(preset_new(if zh { "今晚" } else { "This evening" }, normalize(r, at(today, 18, 0))));
    out.push(preset_new(if zh { "明天" } else { "Tomorrow" }, normalize(r, at(kui::add_days(today, 1), 9, 0))));
    out.push(preset_new(if zh { "周一" } else { "Monday" }, normalize(r, at(kui::add_days(today, next_mon), 9, 0))));
    out
}

fn render(r: DateReel&, ui: kui_ui::Ui&) -> kui_ui::El, DateReelEvent {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh_ui = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let zh = is_zh_locale(r, zh_ui);
    let immediate = is_immediate(r, rm);

    r.changed_event = false;
    r.confirm_event = false;

    // Controlled-mode revert on next frame if host didn't update external via set_value
    if r.pending_revert {
        r.pending_revert = false;
        if !dt_eq(r.external, r.revert_target) && dt_eq(r.committed, r.revert_target) && !r.user_change {
            set_value(r, r.external, rm);
        }
    }

    // Built-in 740ms confirm timer when not host-driven
    if r.confirm_state == ConfirmState.Pending && !r.host_confirm {
        let el = kui_ui::now_secs() - r.confirm_start_secs;
        if el >= 0.74 {
            let _ = finish_confirm(r, true, "", zh_ui);
        } else {
            ui.request_animation_frame();
        }
    }

    let base = kui_ui::eid_hash(r.id_str);
    let confirm_id = kui_ui::eid_child(base, "confirm");
    let root_b = ui.bounds_of(base);
    if root_b.size.width > 1.0 && abs(root_b.size.width - r.measured_w) > 0.5 {
        r.measured_w = root_b.size.width;
        ui.request_animation_frame();
    }
    let width_raw = if r.measured_w > 1.0 { min(r.measured_w, min(ui.viewport_w, MAX_WIDTH)) } else { min(ui.viewport_w, MAX_WIDTH) };
    let width = max(200.0, width_raw);
    let compact = width < 480.0;
    let row_h: f32 = if compact { 36.0 } else { 42.0 };
    let font_sz: f32 = if compact { 18.0 } else { 22.0 };
    let inset: f32 = if compact { 16.0 } else { 24.0 };
    let height = row_h * 5.6;
    let width_factor = kui_ui::clampf((width - inset * 2.0) / 263.0, 0.55, 1.0);

    // Trigger intro spin once visible
    if r.visible && !r.entered {
        r.entered = true;
        if r.intro && !immediate {
            retarget(r, r.committed, true, false, true);
        }
    }

    // Advance spin physics
    let now = kui_ui::now_secs();
    if r.visible {
        var dt: f32 = 0.0;
        if r.last_frame_valid {
            dt = min(2.0, min(0.05, max(0.0, (now - r.last_frame_secs) as f32)) * r.speed);
        }
        r.last_frame_secs = now;
        r.last_frame_valid = true;
        var si: i64 = 0;
        while si < 7 {
            if r.spins[si].travel != TravelKind.None && immediate {
                spin_reset(r.spins[si], r.spins[si].target);
            } else {
                spin_advance(r.spins[si], dt);
            }
            si += 1;
        }
    } else {
        r.last_frame_valid = false;
    }

    // Handle interactions: presets, confirm, lane keyboard/wheel/drag
    let lanes = active_lanes(r);
    let picks = build_quick_picks(r, zh_ui);

    var pi: i64 = 0;
    while pi < picks.len {
        let pid = kui_ui::eid_index(kui_ui::eid_child(base, "preset"), pi);
        if ui.was_clicked(pid) {
            activate_preset(r, picks[pi].value, rm);
        }
        pi += 1;
    }

    if r.confirm_enabled && ui.was_clicked(confirm_id) {
        let _ = schedule(r);
    }

    // Lane keyboard, wheel, pointer drag/tap
    var li_k: i64 = 0;
    while li_k < lanes.len {
        let l = lanes[li_k];
        let lid = kui_ui::eid_index(kui_ui::eid_child(base, "lane"), lane_idx(l));
        let lb = ui.bounds_of(lid);

        if ui.is_focused(lid) {
            let rng = lane_range(r, l);
            let page = lane_page_size(r, l);
            var ev_i: i64 = 0;
            while ev_i < ui.events.len {
                let ev = ui.events[ev_i];
                if ev.kind == kui_ui::UiEventKind.KeyDown {
                    let cur = r.spins[lane_idx(l)].target;
                    let kn = ui.event_key_name(ev);
                    if kn == "Up" { aim(r, l, cur - 1.0, rm); }
                    else if kn == "Down" { aim(r, l, cur + 1.0, rm); }
                    else if kn == "PageUp" { aim(r, l, cur - page, rm); }
                    else if kn == "PageDown" { aim(r, l, cur + page, rm); }
                    else if kn == "Home" { aim(r, l, range_nearest(rng, cur, 0), rm); }
                    else if kn == "End" { aim(r, l, range_nearest(rng, cur, rng.last), rm); }
                    else if kn == "Left" {
                        let adj = max(0, li_k - 1);
                        ui.set_focus(kui_ui::eid_index(kui_ui::eid_child(base, "lane"), lane_idx(lanes[adj])), true);
                    } else if kn == "Right" {
                        let adj = min(lanes.len - 1, li_k + 1);
                        ui.set_focus(kui_ui::eid_index(kui_ui::eid_child(base, "lane"), lane_idx(lanes[adj])), true);
                    } else if !ev.ctrl && !ev.meta && kn.len == 1 {
                        let ch = kn[0];
                        let is_alnum = (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || (ch >= '0' && ch <= '9');
                        if is_alnum {
                            let lc = to_lower_ascii(ch);
                            if !r.has_search || r.search_lane != l || (now - r.search_secs) > 0.70 {
                                r.search_buf.resize(0);
                            }
                            if r.search_buf.len < 16 { r.search_buf.push(lc); }
                            let hit, found = find_match(r, l, r.search_buf, rng, cur, zh_ui);
                            if found {
                                aim(r, l, hit, rm);
                            } else {
                                r.search_buf.resize(0);
                                r.search_buf.push(lc);
                                let hit2, found2 = find_match(r, l, r.search_buf, rng, cur, zh_ui);
                                if found2 { aim(r, l, hit2, rm); }
                            }
                            r.has_search = true;
                            r.search_lane = l;
                            r.search_secs = now;
                        }
                    }
                }
                ev_i += 1;
            }
        }

        // Mouse wheel & pointer drag on this lane
        var ev_j: i64 = 0;
        while ev_j < ui.events.len {
            let ev = ui.events[ev_j];
            let pt = kui_ui::point(ev.x, ev.y);
            if ev.kind == kui_ui::UiEventKind.MouseWheel && !r.drag.active && !ev.ctrl && !ev.meta && lb.contains(pt) {
                let delta = -ev.dy;
                if abs(delta) >= 0.01 {
                    if !r.has_wheel_lane || r.wheel_lane != l || (now - r.wheel_secs) > 0.15 {
                        r.wheel_rem = 0.0;
                    }
                    r.has_wheel_lane = true;
                    r.wheel_lane = l;
                    r.wheel_secs = now;
                    r.wheel_rem += delta;
                    let rows = kui_ui::clampf(round(r.wheel_rem), -9.0, 9.0);
                    if abs(rows) >= 1.0 {
                        r.wheel_rem -= rows;
                        aim(r, l, r.spins[lane_idx(l)].target + rows, rm);
                    }
                }
            } else if ev.kind == kui_ui::UiEventKind.MouseDown && ev.button == 1 && !r.drag.active && lb.contains(pt) {
                let lix = lane_idx(l);
                let orig = r.spins[lix].position;
                let prev_t = r.spins[lix].target;
                spin_reset(r.spins[lix], orig);
                r.drag = ReelDrag {
                    active: true,
                    lane: l,
                    start_y: ev.y,
                    origin: orig,
                    prev_target: prev_t,
                    prev_change: r.user_change,
                    last_y: ev.y,
                    last_secs: now,
                    velocity: 0.0,
                    row_h: row_h,
                    moved: false,
                };
                ui.set_focus(lid, false);
                invalidate_result(r);
            } else if ev.kind == kui_ui::UiEventKind.MouseMove && r.drag.active && r.drag.lane == l {
                if abs(ev.y - r.drag.start_y) > 3.0 { r.drag.moved = true; }
                if r.drag.moved {
                    let pos = r.drag.origin + (r.drag.start_y - ev.y) / r.drag.row_h;
                    spin_reset(r.spins[lane_idx(l)], range_rubber(lane_range(r, l), pos));
                    let dt_m = (now - r.drag.last_secs) as f32;
                    if dt_m > 0.0001 {
                        let sample = (r.drag.last_y - ev.y) / r.drag.row_h / dt_m;
                        r.drag.velocity = if dt_m > 0.09 { sample } else { r.drag.velocity * 0.32 + sample * 0.68 };
                    }
                    r.drag.last_y = ev.y;
                    r.drag.last_secs = now;
                }
            } else if ev.kind == kui_ui::UiEventKind.MouseUp && ev.button == 1 && r.drag.active && r.drag.lane == l {
                let cancelled = ev.cancelled;
                if !cancelled && abs(ev.y - r.drag.last_y) > 0.1 && r.drag.moved {
                    let pos = r.drag.origin + (r.drag.start_y - ev.y) / r.drag.row_h;
                    spin_reset(r.spins[lane_idx(l)], range_rubber(lane_range(r, l), pos));
                }
                let was_moved = r.drag.moved;
                let orig = r.drag.origin;
                let prev_t = r.drag.prev_target;
                let prev_ch = r.drag.prev_change;
                let vel = r.drag.velocity;
                let age = (now - r.drag.last_secs) as f32;
                let dr_h = r.drag.row_h;
                r.drag.active = false;
                if cancelled {
                    spin_seek(r.spins[lane_idx(l)], prev_t, 0.0, immediate);
                    r.user_change = prev_ch;
                } else if !was_moved {
                    let cy = lb.origin.y + lb.size.height * 0.5;
                    let off = ev.y - cy;
                    let ang = asin(kui_ui::clampf(off * WHEEL_ANGLE / max(1.0, dr_h), -1.0, 1.0));
                    aim(r, l, round(orig + ang / WHEEL_ANGLE), rm);
                } else {
                    let spd = vel * kui_ui::clamp01(1.0 - age / 0.10);
                    spin_coast(r.spins[lane_idx(l)], lane_range(r, l), spd, immediate);
                    r.user_change = true;
                }
            }
            ev_j += 1;
        }
        li_k += 1;
    }

    // Commit if settled
    commit(r, rm, zh_ui);
    if r.visible && any_traveling(r) {
        ui.request_animation_frame();
    } else {
        r.last_frame_valid = false;
    }

    let accent = if r.has_accent { r.accent } else { p.bright };
    let words = words_of(r, zh_ui);
    let active = moment(r, false);
    let comm_idxs = indices_for(r, r.committed);

    // Header
    var header = kui_ui::div(ui).flex_col().gap(2.0).px_pad(4.0);
    if r.has_title && r.title.len > 0 {
        header = header.child(kui_ui::text_el(ui, r.title).text_size(14.0).line_height(16.0).text_color(p.secondary));
    }
    header = header.child(kui_ui::text_el(ui, summary(r, active, zh_ui)).text_size(22.0).line_height(31.0).font_medium().text_color(p.ink));
    if r.mode == DateReelMode.DateTime {
        header = header.child(kui_ui::text_el(ui, full_date(r, active, zh_ui)).text_size(14.0).line_height(19.0).text_color(p.secondary));
    }

    // Reels with exact cylindrical projection + 3-region lens clip split
    let lens_fill = p.panel.blend(p.ink.opacity(0.045));
    let lens_top = (height - row_h) * 0.5;
    let lens_bottom = lens_top + row_h;
    let center_y = height * 0.5;
    let pad_x: f32 = if compact { 8.0 } else { 12.0 };

    var reels_el = kui_ui::div(ui)
        .relative()
        .h(height)
        .w_full()
        .flex_row()
        .justify_center()
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(0.0)
                .right(0.0)
                .top(lens_top)
                .h(row_h)
                .rounded(rad)
                .bg(lens_fill)
                .border_1()
                .border_color(p.line),
        );

    var li_r: i64 = 0;
    while li_r < lanes.len {
        let l = lanes[li_r];
        let lix = lane_idx(l);
        let rng = lane_range(r, l);
        let pos = r.spins[lix].position;
        let selected = range_index(rng, comm_idxs[lix]);
        let lid = kui_ui::eid_index(kui_ui::eid_child(base, "lane"), lix);
        let sel_txt, _ = entry(r, l, selected, r.committed, zh_ui);
        let active_col = if ui.is_focused(lid) { accent } else { p.ink };
        let align_right = l == Lane.Day || l == Lane.Month;

        let base_w: f32 = match l {
            Day => if compact { if zh { 145.0 } else { 128.0 } } else { 161.0 },
            Month => if compact { 107.0 } else { 131.0 },
            Year => if compact { 70.0 } else { 86.0 },
            Period => if compact { if zh { 44.0 } else { 47.0 } } else { 59.0 },
            _ => if compact { if zh { 36.0 } else { 39.0 } } else { 52.0 },
        };
        let col_w = base_w * width_factor;

        // 3 clip bands: top dim, center lens active medium, bottom dim
        var top_band = kui_ui::div(ui).absolute().left(0.0).top(0.0).w(col_w).h(lens_top).overflow_hidden();
        var mid_band = kui_ui::div(ui).absolute().left(0.0).top(lens_top).w(col_w).h(row_h).overflow_hidden();
        var bot_band = kui_ui::div(ui).absolute().left(0.0).top(lens_bottom).w(col_w).h(height - lens_bottom).overflow_hidden();

        let center_idx = round(pos) as i32;
        var off_i: i32 = -HALF_ROWS;
        while off_i <= HALF_ROWS {
            let raw = center_idx + off_i;
            if rng.wraps || (raw >= 0 && raw <= rng.last) {
                let offset = raw - pos;
                let angle = offset * WHEEL_ANGLE;
                if abs(angle) < (PI as f32) * 0.5 {
                    let y_scale = cos(angle);
                    let y = center_y + row_h * (sin(angle) / WHEEL_ANGLE);
                    let sz = round(font_sz * y_scale * 2.0) * 0.5;
                    let x_scale = 0.8 + 0.2 * y_scale;
                    let vis_lin = kui_ui::clamp01((y_scale - 0.55) / 0.45);
                    let vis: f32 = pow(vis_lin, 1.45 as f32);
                    let txt, avail = entry(r, l, range_index(rng, raw), active, zh_ui);
                    let en_op: f32 = if avail { 1.0 } else { 0.32 };
                    let dim_col = p.ink.opacity(0.66 * vis * en_op);
                    let lens_col = active_col.opacity(en_op);

                    let tw_reg = kui_ui::measure_text_width(txt, sz);
                    let tw_med = kui_ui::measure_text_width(txt, sz, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Medium);
                    let shift = if align_right { (1.0 - x_scale) * pad_x } else { 0.0 };
                    let x_reg = (if align_right { col_w - pad_x - tw_reg } else { (col_w - tw_reg) * 0.5 }) + shift;
                    let x_med = (if align_right { col_w - pad_x - tw_med } else { (col_w - tw_med) * 0.5 }) + shift;

                    if y - sz * 0.6 <= lens_top && y + sz * 0.6 >= 0.0 && dim_col.a >= 0.01 {
                        top_band = top_band.child(
                            kui_ui::text_el(ui, txt)
                                .absolute()
                                .left(x_reg)
                                .top(y - sz * 0.5)
                                .text_size(sz)
                                .line_height(sz)
                                .text_color(dim_col)
                                .whitespace_nowrap(),
                        );
                    }
                    if y + sz * 0.6 >= lens_top && y - sz * 0.6 <= lens_bottom && lens_col.a >= 0.01 {
                        mid_band = mid_band.child(
                            kui_ui::text_el(ui, txt)
                                .absolute()
                                .left(x_med)
                                .top(y - lens_top - sz * 0.5)
                                .text_size(sz)
                                .line_height(sz)
                                .font_medium()
                                .text_color(lens_col)
                                .whitespace_nowrap(),
                        );
                    }
                    if y + sz * 0.6 >= lens_bottom && y - sz * 0.6 <= height && dim_col.a >= 0.01 {
                        bot_band = bot_band.child(
                            kui_ui::text_el(ui, txt)
                                .absolute()
                                .left(x_reg)
                                .top(y - lens_bottom - sz * 0.5)
                                .text_size(sz)
                                .line_height(sz)
                                .text_color(dim_col)
                                .whitespace_nowrap(),
                        );
                    }
                }
            }
            off_i += 1;
        }

        let col_el = kui_ui::div(ui)
            .id_u64(lid)
            .relative()
            .w(col_w)
            .h_full()
            .flex_none()
            .rounded(rad)
            .border_1()
            .border_color(kgpui::transparent_black())
            .focus_ring(p.focus)
            .role(kgpui::Role.SpinButton)
            .aria_label(lane_label(l, words))
            .aria_min_numeric_value(0.0)
            .aria_max_numeric_value(rng.last)
            .aria_numeric_value(selected)
            .aria_value(sel_txt)
            .tab_index(0)
            .cursor_pointer()
            .child(top_band)
            .child(mid_band)
            .child(bot_band);

        reels_el = reels_el.child(col_el);
        li_r += 1;
    }

    var face = kui_ui::div(ui)
        .w_full()
        .max_w(MAX_WIDTH)
        .relative()
        .flex_col()
        .gap(16.0)
        .p(inset)
        .rounded(rad)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .text_color(p.ink)
        .child(header)
        .child(reels_el);

    // Footer (presets + optional confirm)
    if picks.len > 0 || r.confirm_enabled {
        var foot = kui_ui::div(ui)
            .w_full()
            .gap(if compact { 10.0 } else { 8.0 })
            .border_t_1()
            .border_color(p.line)
            .pt(16.0);
        if compact { foot = foot.flex_col(); }
        else { foot = foot.flex_row().justify_between().items_center(); }

        if picks.len > 0 {
            var chips = kui_ui::div(ui)
                .id_u64(kui_ui::eid_child(base, "presets"))
                .role(kgpui::Role.Group)
                .aria_label(words.quick_picks)
                .flex_row()
                .flex_wrap()
                .gap(8.0);
            var qi: i64 = 0;
            while qi < picks.len {
                let matched = dt_eq(r.committed, picks[qi].value);
                let pid = kui_ui::eid_index(kui_ui::eid_child(base, "preset"), qi);
                chips = chips.child(
                    kui::face(ui, "", picks[qi].label, 36.0, rad, kui::Tone.Clear)
                        .id_u64(pid)
                        .px_pad(if compact { 8.0 } else { 12.0 })
                        .border_1()
                        .border_color(if matched { accent.opacity(0.5) } else { p.line })
                        .bg(if matched { accent.opacity(0.1) } else { kgpui::transparent_black() })
                        .hover_bg(p.hover)
                        .font_weight(kui_ui::FontWeight.Regular)
                        .text_color(if matched { accent } else { p.secondary })
                        .aria_toggled(if matched { kgpui::Toggled.True } else { kgpui::Toggled.False })
                        .text(picks[qi].label),
                );
                qi += 1;
            }
            foot = foot.child(chips);
        }

        if r.confirm_enabled {
            let moving = r.drag.active || any_traveling(r);
            let busy = moving || r.confirm_state == ConfirmState.Pending || r.confirm_state == ConfirmState.Success;
            let btn_txt = match r.confirm_state {
                Idle => words.confirm,
                Pending => words.pending,
                Success => words.success,
                Error => words.retry,
            };
            let max_lbl_w = max(
                max(kui::label_advance(words.confirm, 14.0), kui::label_advance(words.pending, 14.0)),
                max(kui::label_advance(words.success, 14.0), kui::label_advance(words.retry, 14.0)),
            );
            var cbtn = kui::face(ui, "", btn_txt, if compact { 44.0 } else { 36.0 }, rad, kui::Tone.Primary)
                .id_u64(confirm_id)
                .bg(if busy && r.confirm_state != ConfirmState.Success { p.bright.opacity(0.64) } else { p.bright })
                .text(btn_txt);
            if compact { cbtn = cbtn.w_full(); }
            else { cbtn = cbtn.w(max(127.4, max_lbl_w + 36.0)); }
            if busy { cbtn = cbtn.cursor_not_allowed(); }
            foot = foot.child(cbtn);
        }

        face = face.child(foot);
    }

    if r.has_error {
        face = face.child(kui_ui::text_el(ui, r.error_buf).text_size(12.0).text_color(p.danger));
    }
    if r.has_announce {
        face = face.child(
            kui_ui::div(ui)
                .id_u64(kui_ui::eid_child(base, "status"))
                .absolute()
                .size(0.0)
                .role(kgpui::Role.Status)
                .aria_label(r.announce_buf),
        );
    }

    let group_lbl = if r.has_label { r.label } else if zh { "日期和时间" } else { "Date and time" };
    let root = kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .max_w(MAX_WIDTH)
        .role(kgpui::Role.Group)
        .aria_label(group_lbl)
        .child(face);

    let ev_out = if r.confirm_event {
        DateReelEvent.ConfirmRequested
    } else if r.changed_event {
        DateReelEvent.Changed
    } else {
        DateReelEvent.None
    };
    return root, ev_out;
}

var demo_reels: DateReel[24] = [DateReel {}; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let slot .= demo_reels[ui.preview_slot];
    if ui.begin_demo("demo:date-reel", true) {
        let today = kui::CivilDate { year: 2026, month: 9, day: 24 };
        let start = at(kui::add_days(today, 1), 9, 0);
        slot = DateReel {};
        slot.id_str = "kui-date-reel";
        slot.has_today = true;
        slot.today_date = today;
        slot.start = start;
        slot.has_title = true;
        slot.title = if zh { "稍后发送" } else { "Send later" };
        slot.locale = if zh { DateReelLocale.Chinese } else { DateReelLocale.English };
        slot.custom_locale = true;
        slot.confirm_enabled = false;
        reset_reel(slot);
    }
    let el, _ = slot.render(ui);
    kui_ui::div(ui)
        .w_full()
        .max_w(544.0)
        .px_pad(12.0)
        .py_pad(30.0)
        .flex_row()
        .justify_center()
        .child(el)
}
