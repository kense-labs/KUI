// RaceBarChart — Playable, scrubbable bar chart race with dynamic 1-2-5 axis ticks, spring row ranks, group legend, and row inspection.
// Source-to-source pure-K port of KUI registry/src/components/race_bar_chart.rs & extra_story/charts.rs.

namespace kui_race_bar_chart;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.text;
import engine.draw;
import engine.path;
import engine.state;
import engine.element;
import foundation.theme;
import foundation.init;
import primitives.control;
import primitives.family;
import primitives.glyph;
import primitives.direct_touch;

let SERIES_HEX: u32[4] = [0x55adff, 0x9c37be, 0xe66e00, 0x00a861];
let ROW_H: f32 = 36.0;
let BAR_H: f32 = 24.0;
let ROWS_TOP: f32 = 26.0;
let LABEL_W: f32 = 104.0;
let TICK_LABEL_W: f32 = 48.0;

// Demo dataset: 10 products x 12 months cumulative revenue (USD) — used ONLY by `demo(ui)`.
let DEMO_RACE_VALS: f32[120] = [
    14000.0, 30000.0, 52000.0, 86000.0, 138000.0, 208000.0, 296000.0, 400000.0, 520000.0, 658000.0, 814000.0, 992000.0,
    92000.0, 170000.0, 222000.0, 256000.0, 280000.0, 296000.0, 310000.0, 326000.0, 352000.0, 400000.0, 480000.0, 598000.0,
    66000.0, 128000.0, 186000.0, 240000.0, 291000.0, 339000.0, 385000.0, 435000.0, 492000.0, 560000.0, 638000.0, 728000.0,
    10000.0, 22000.0, 40000.0, 70000.0, 122000.0, 206000.0, 304000.0, 394000.0, 448000.0, 474000.0, 492000.0, 522000.0,
    44000.0, 86000.0, 130000.0, 171000.0, 213000.0, 253000.0, 291000.0, 331000.0, 373000.0, 418000.0, 470000.0, 540000.0,
    27000.0, 53000.0, 81000.0, 110000.0, 137000.0, 165000.0, 191000.0, 218000.0, 247000.0, 277000.0, 313000.0, 360000.0,
    18000.0, 38000.0, 59000.0, 79000.0, 101000.0, 122000.0, 144000.0, 168000.0, 194000.0, 222000.0, 253000.0, 287000.0,
    75000.0, 138000.0, 195000.0, 246000.0, 291000.0, 330000.0, 366000.0, 399000.0, 438000.0, 483000.0, 534000.0, 588000.0,
    10000.0, 21000.0, 34000.0, 50000.0, 67000.0, 85000.0, 104000.0, 121000.0, 137000.0, 153000.0, 171000.0, 194000.0,
    40000.0, 74000.0, 102000.0, 122000.0, 137000.0, 148000.0, 157000.0, 168000.0, 186000.0, 216000.0, 256000.0, 306000.0,
];
let DEMO_RACE_GROUP: i64[10] = [0, 2, 1, 3, 3, 3, 1, 0, 2, 2];

struct RaceEntry {
    id: const u8[:],
    label: const u8[:],
    group_idx: i64 = 0,
    value: f32 = 0.0,
}

fn entry_new(id: const u8[:], label: const u8[:], group_idx: i64 = 0, value: f32 = 0.0) -> RaceEntry {
    RaceEntry {
        id: id,
        label: label,
        group_idx: group_idx,
        value: if is_finite(value) && value >= 0.0 { value } else { 0.0 },
    }
}

struct RaceFrame {
    period: const u8[:] = "",
    values: f32[..24] = [],
}

fn frame_new(period: const u8[:], vals: const f32[:]) -> RaceFrame {
    var out: f32[..24] = [];
    var i: i64 = 0;
    while i < vals.len && i < 24 {
        let v = vals[i];
        out.push(if is_finite(v) && v >= 0.0 { v } else { 0.0 });
        i += 1;
    }
    RaceFrame { period: period, values: out }
}

fn frame_value(f: const RaceFrame&, idx: i64) -> f32 {
    if idx < 0 || idx >= f.values.len { return 0.0; }
    let v = f.values[idx];
    if !is_finite(v) || v < 0.0 { return 0.0; }
    v
}

struct RaceInspect {
    id: const u8[:] = "",
    value: f32 = 0.0,
    rank: i64 = 0,
}

struct RaceBarChart {
    id_str: const u8[:],
    label: const u8[:],
    meta: const u8[:] = "",
    prefix: const u8[:] = "",
    highlight_id: const u8[:] = "",
    highlight_idx: i64 = -1,
    bars: i64 = 8,
    position: f32 = 0.0,
    playing: bool = false,
    autoplay: bool = true,
    auto_started: bool = false,
    looping: bool = false,
    frame_duration: f32 = 1.4,
    hold: f32 = 0.0,
    selected_idx: i64 = -1,
    key_cursor: bool = false,
    dragging: bool = false,
    visible: bool = true,
    last_time: f64 = -1.0,
    has_inspect: bool = false,
    last_inspect: RaceInspect = RaceInspect {},
    frame_changed: bool = false,
    last_frame_idx: i64 = 0,
    playback_changed: bool = false,
}

fn new(id: const u8[:], label: const u8[:], meta: const u8[:] = "") -> RaceBarChart {
    RaceBarChart {
        id_str: id,
        label: label,
        meta: meta,
        prefix: "",
        highlight_id: "",
        highlight_idx: -1,
        bars: 8,
        position: 0.0,
        playing: false,
        autoplay: true,
        auto_started: false,
        looping: false,
        frame_duration: 1.4,
        hold: 0.0,
        selected_idx: -1,
        key_cursor: false,
        dragging: false,
        visible: true,
        last_time: -1.0,
        has_inspect: false,
        last_inspect: RaceInspect {},
        frame_changed: false,
        last_frame_idx: 0,
        playback_changed: false,
    }
}

fn with_meta(rc: RaceBarChart, meta: const u8[:]) -> RaceBarChart { RaceBarChart { meta: meta, ..rc } }
fn with_value_prefix(rc: RaceBarChart, prefix: const u8[:]) -> RaceBarChart { RaceBarChart { prefix: prefix, ..rc } }
fn with_bars(rc: RaceBarChart, bars: i64) -> RaceBarChart { RaceBarChart { bars: max(1, min(24, bars)), ..rc } }
fn with_highlight(rc: RaceBarChart, id: const u8[:]) -> RaceBarChart { RaceBarChart { highlight_id: id, ..rc } }
fn with_frame_duration(rc: RaceBarChart, secs: f32) -> RaceBarChart {
    let d = if is_finite(secs) && secs > 0.0 { max(0.1, min(60.0, secs)) } else { 1.4 };
    RaceBarChart { frame_duration: d, ..rc }
}
fn with_autoplay(rc: RaceBarChart, auto: bool) -> RaceBarChart { RaceBarChart { autoplay: auto, auto_started: !auto, ..rc } }
fn with_looping(rc: RaceBarChart, lp: bool) -> RaceBarChart { RaceBarChart { looping: lp, ..rc } }
fn set_visible(rc: RaceBarChart&, vis: bool) { rc.visible = vis; }

fn set_playing(rc: RaceBarChart&, playing: bool, frame_count: i64, rm: bool) {
    rc.auto_started = true;
    let nxt = playing && frame_count > 1 && !rm;
    if rc.playing != nxt {
        rc.playing = nxt;
        rc.last_time = kui_ui::now_secs();
        rc.playback_changed = true;
    }
}

fn set_frame(rc: RaceBarChart&, idx: i64, frame_count: i64, rm: bool) {
    if frame_count <= 0 { return; }
    set_playing(rc, false, frame_count, rm);
    let clamped = max(0, min(frame_count - 1, idx));
    rc.position = clamped;
    rc.hold = 0.0;
    rc.frame_changed = true;
    rc.last_frame_idx = clamped;
}

fn group_tone(group_idx: i64, dark: bool) -> kgpui::Hsla {
    let raw = kui_ui::rgb(SERIES_HEX[((group_idx % 4) + 4) % 4]);
    if dark { raw.blend(kgpui::hsla(0.0, 0.0, 1.0, 0.16)) } else { raw }
}

fn compact_money(value: f32, prefix: const u8[:]) -> u8[>..] {
    let v: f64 = if is_finite(value) && value >= 0.0 { value } else { 0.0 };
    if v >= 1000000000.0 {
        let b100 = round((v / 1000000000.0) * 100.0) as i64;
        let whole = b100 / 100;
        let frac = b100 % 100;
        if frac == 0 { return str(prefix, whole, "B"); }
        if frac % 10 == 0 { return str(prefix, whole, ".", frac / 10, "B"); }
        if frac < 10 { return str(prefix, whole, ".0", frac, "B"); }
        return str(prefix, whole, ".", frac, "B");
    }
    if v >= 1000000.0 {
        let m100 = round((v / 1000000.0) * 100.0) as i64;
        let whole = m100 / 100;
        let frac = m100 % 100;
        if frac == 0 { return str(prefix, whole, "M"); }
        if frac % 10 == 0 { return str(prefix, whole, ".", frac / 10, "M"); }
        if frac < 10 { return str(prefix, whole, ".0", frac, "M"); }
        return str(prefix, whole, ".", frac, "M");
    }
    if v >= 1000.0 {
        return str(prefix, round(v / 1000.0) as i64, "K");
    }
    str(prefix, round(v) as i64)
}

fn nice_step(raw: f32) -> f32 {
    if !is_finite(raw) || raw <= 0.0 { return 1.0; }
    let exp_v: f32 = floor(log10(raw));
    let ten: f32 = 10.0;
    let base = pow(ten, exp_v);
    let scaled = raw / base;
    let mult: f32 = if scaled <= 1.0 { 1.0 } else if scaled <= 2.0 { 2.0 } else if scaled <= 5.0 { 5.0 } else { 10.0 };
    mult * base
}

fn interpolate_values(frames: const RaceFrame[:], n_entries: i64, at: f32) -> f32[>..] {
    var vals: f32[>..] = [];
    if frames.len == 0 {
        var i: i64 = 0;
        while i < n_entries {
            vals.push(0.0);
            i += 1;
        }
        return vals;
    }
    let f0 = min(frames.len - 1, max(0, floor(at) as i64));
    let f1 = min(frames.len - 1, f0 + 1);
    let t = kui_ui::clamp01(at - (f0)) as f64;
    var i: i64 = 0;
    while i < n_entries {
        let a = frame_value(frames[f0], i) as f64;
        let b = frame_value(frames[f1], i) as f64;
        let v = max(0.0, a + (b - a) * t) as f32;
        vals.push(v);
        i += 1;
    }
    vals
}

fn intersects_viewport(b: kui_ui::Bounds, vp_w: f32, vp_h: f32) -> bool {
    b.size.width > 0.0
        && b.size.height > 0.0
        && b.origin.x < vp_w
        && b.origin.y < vp_h
        && b.origin.x + b.size.width > 0.0
        && b.origin.y + b.size.height > 0.0
}

fn render_race_frames(
    rc: RaceBarChart&,
    ui: kui_ui::Ui&,
    entries_in: const RaceEntry[:],
    frames: const RaceFrame[:],
    group_labels: const (const u8[:])[:],
) -> kui_ui::El {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let dark = kui::theme_global().mode == kui::ThemeMode.Dark;
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let base = kui_ui::eid_hash(rc.id_str);
    let chart_id = kui_ui::eid_child(base, "chart");
    let play_id = kui_ui::eid_child(base, "play");
    let track_id = kui_ui::eid_child(base, "track");
    let anim_id = kui_ui::eid_child(base, "anim");
    let row_anim_base = kui_ui::eid_child(base, "row-anim");

    rc.frame_changed = false;
    rc.playback_changed = false;

    let frame_count = frames.len;
    let max_pos: f32 = if frame_count > 1 { (frame_count - 1) } else { 0.0 };
    let n = entries_in.len;
    let cut = min(max(1, min(24, rc.bars)), n);

    let cb = ui.bounds_of(chart_id);
    let has_bounds = cb.size.width > 10.0 && cb.size.height > 10.0;
    let on_screen = rc.visible && (!has_bounds || intersects_viewport(cb, ui.viewport_w, ui.viewport_h));

    // Autoplay on first visible frame
    if rc.autoplay && !rc.auto_started && on_screen && frame_count > 1 {
        rc.auto_started = true;
        if !rm {
            rc.playing = true;
            rc.last_time = kui_ui::now_secs();
        }
    }

    // Play/Pause/Replay button (reduced motion steps +1 frame wrapping to 0!)
    let play_key = ui.is_focused(play_id)
        && (ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space") || ui.key_pressed_named(" "));
    if ui.was_clicked(play_id) || (play_key && !ui.was_clicked_keyboard(play_id)) {
        if frame_count > 1 {
            if rm {
                let cur_i = round(rc.position) as i64;
                let nxt_i = if cur_i >= frame_count - 1 { 0 } else { cur_i + 1 };
                set_frame(rc, nxt_i, frame_count, rm);
            } else {
                if !rc.playing && rc.position >= max_pos - 0.01 {
                    rc.position = 0.0;
                    rc.hold = 0.0;
                    rc.frame_changed = true;
                    rc.last_frame_idx = 0;
                }
                set_playing(rc, !rc.playing, frame_count, rm);
            }
        }
    }

    // Timeline scrubbing (pointer click/drag + release snap to nearest integer frame)
    let tb = ui.bounds_of(track_id);
    let scrubbing_now = tb.size.width > 10.0
        && frame_count > 1
        && (ui.was_clicked(track_id) || (ui.is_pressed(track_id) && ui.mouse_down_left));
    if scrubbing_now {
        let frac = kui_ui::clamp01((ui.mouse_pos.x - tb.origin.x) / tb.size.width);
        let old_i = round(rc.position) as i64;
        var next_p = frac * max_pos;
        if rm { next_p = round(next_p); }
        rc.position = next_p;
        set_playing(rc, false, frame_count, rm);
        rc.dragging = ui.mouse_down_left;
        let new_i = round(rc.position) as i64;
        if new_i != old_i {
            rc.frame_changed = true;
            rc.last_frame_idx = new_i;
        }
    } else if rc.dragging && !ui.mouse_down_left {
        rc.dragging = false;
        let snapped = round(rc.position) as i64;
        if abs(rc.position - (snapped)) > 0.001 {
            set_frame(rc, snapped, frame_count, rm);
        }
    }

    // Keyboard on `race-timeline`
    if ui.is_focused(track_id) && frame_count > 1 {
        let cur_i = round(rc.position) as i64;
        if ui.key_pressed_named("Left") || ui.key_pressed_named("ArrowLeft") || ui.key_pressed_named("Down") || ui.key_pressed_named("ArrowDown") {
            set_frame(rc, max(0, cur_i - 1), frame_count, rm);
        } else if ui.key_pressed_named("Right") || ui.key_pressed_named("ArrowRight") || ui.key_pressed_named("Up") || ui.key_pressed_named("ArrowUp") {
            set_frame(rc, min(frame_count - 1, cur_i + 1), frame_count, rm);
        } else if ui.key_pressed_named("Home") {
            set_frame(rc, 0, frame_count, rm);
        } else if ui.key_pressed_named("End") {
            set_frame(rc, frame_count - 1, frame_count, rm);
        } else if ui.key_pressed_named("Space") || ui.key_pressed_named(" ") || ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") {
            if rm {
                set_frame(rc, if cur_i >= frame_count - 1 { 0 } else { cur_i + 1 }, frame_count, rm);
            } else {
                if !rc.playing && rc.position >= max_pos - 0.01 { rc.position = 0.0; rc.hold = 0.0; }
                set_playing(rc, !rc.playing, frame_count, rm);
            }
        }
    }

    // Advance playback clock with end-of-race hold (0.9 * frame_duration)
    let now_s = kui_ui::now_secs();
    if rc.last_time < 0.0 { rc.last_time = now_s; }
    let dt = kui_ui::clampf((now_s - rc.last_time) as f32, 0.0, 0.25);
    rc.last_time = now_s;
    var moving = false;

    if rc.playing && !rm && frame_count > 1 && on_screen {
        if rc.position >= max_pos {
            rc.hold += dt;
            if rc.hold >= 0.9 * rc.frame_duration {
                rc.hold = 0.0;
                if rc.looping {
                    rc.position = 0.0;
                    rc.frame_changed = true;
                    rc.last_frame_idx = 0;
                } else {
                    set_playing(rc, false, frame_count, rm);
                }
            }
            moving = true;
        } else {
            let old_i = round(rc.position) as i64;
            rc.position = min(max_pos, rc.position + dt / max(0.1, rc.frame_duration));
            let new_i = round(rc.position) as i64;
            if new_i != old_i {
                rc.frame_changed = true;
                rc.last_frame_idx = new_i;
            }
            moving = true;
        }
    }
    rc.position = kui_ui::clampf(rc.position, 0.0, max_pos);

    // Playhead spring (glides smoothly on set_frame & replay, instant while playing/dragging)
    var shown_pos: f32 = rc.position;
    var word_p: f32 = 1.0;
    var word_dir: f32 = 1.0;
    {
        let ast .= ui.state_of(anim_id);
        let cur_idx = min(max(0, frame_count - 1), max(0, round(rc.position) as i64));
        if !ast.initialized {
            ast.initialized = true;
            ast.primary_slide.reset(rc.position);
            ast.secondary_slide.reset(1.0);
            ast.int_val = cur_idx;
            ast.float_val = 1.0;
        } else {
            if rc.playing || rc.dragging {
                ast.primary_slide.reset(rc.position);
            } else {
                ast.primary_slide.duration(rc.position, 0.42, rm);
            }
            if ast.int_val != cur_idx {
                ast.float_val = if cur_idx >= ast.int_val { 1.0 } else { -1.0 };
                ast.int_val = cur_idx;
                ast.secondary_slide.reset(0.0);
                ast.secondary_slide.duration(1.0, 0.16, rm);
            }
        }
        let sp, spm = ast.primary_slide.value(rm);
        let wp, wpm = ast.secondary_slide.value(rm);
        shown_pos = kui_ui::clampf(sp, 0.0, max_pos);
        word_p = kui_ui::clamp01(wp);
        word_dir = ast.float_val;
        if spm || wpm { moving = true; }
    }

    let cur_frame_idx = if frame_count > 0 { min(frame_count - 1, max(0, round(shown_pos) as i64)) } else { 0 };

    // Interpolate values from caller frames (or fallback to entries_in[i].value when frames empty)
    var vals: f32[>..] = [];
    if frame_count > 0 {
        vals = interpolate_values(frames, n, shown_pos);
    } else {
        var ei: i64 = 0;
        while ei < n {
            let v = entries_in[ei].value;
            vals.push(if is_finite(v) && v >= 0.0 { v } else { 0.0 });
            ei += 1;
        }
    }

    var order: i64[>..] = [];
    var total: f32 = 0.0;
    var oi: i64 = 0;
    while oi < n {
        order.push(oi);
        total += vals[oi];
        oi += 1;
    }
    var sa: i64 = 0;
    while sa < n {
        var sb = sa + 1;
        while sb < n {
            if vals[order[sb]] > vals[order[sa]] || (vals[order[sb]] == vals[order[sa]] && order[sb] < order[sa]) {
                let tmp = order[sa];
                order[sa] = order[sb];
                order[sb] = tmp;
            }
            sb += 1;
        }
        sa += 1;
    }

    // Keyboard on `race-chart`
    if ui.is_focused(chart_id) && n > 0 {
        let cur_i = round(rc.position) as i64;
        if ui.key_pressed_named("Left") || ui.key_pressed_named("ArrowLeft") {
            if frame_count > 1 { set_frame(rc, max(0, cur_i - 1), frame_count, rm); }
        } else if ui.key_pressed_named("Right") || ui.key_pressed_named("ArrowRight") {
            if frame_count > 1 { set_frame(rc, min(frame_count - 1, cur_i + 1), frame_count, rm); }
        } else if ui.key_pressed_named("Home") {
            if frame_count > 1 { set_frame(rc, 0, frame_count, rm); }
        } else if ui.key_pressed_named("End") {
            if frame_count > 1 { set_frame(rc, frame_count - 1, frame_count, rm); }
        } else if ui.key_pressed_named("Up") || ui.key_pressed_named("ArrowUp") {
            var cur_r: i64 = -1;
            var rk: i64 = 0;
            while rk < cut { if order[rk] == rc.selected_idx { cur_r = rk; break; } rk += 1; }
            let nxt_r = if cur_r < 0 { 0 } else { max(0, cur_r - 1) };
            rc.selected_idx = order[nxt_r];
            rc.key_cursor = true;
        } else if ui.key_pressed_named("Down") || ui.key_pressed_named("ArrowDown") {
            var cur_r: i64 = -1;
            var rk: i64 = 0;
            while rk < cut { if order[rk] == rc.selected_idx { cur_r = rk; break; } rk += 1; }
            let nxt_r = if cur_r < 0 { 0 } else { min(cut - 1, cur_r + 1) };
            rc.selected_idx = order[nxt_r];
            rc.key_cursor = true;
        } else if ui.key_pressed_named("Escape") {
            rc.selected_idx = -1;
            rc.key_cursor = false;
        } else if ui.key_pressed_named("Space") || ui.key_pressed_named(" ") || ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") {
            if frame_count > 1 {
                if rm {
                    set_frame(rc, if cur_i >= frame_count - 1 { 0 } else { cur_i + 1 }, frame_count, rm);
                } else {
                    if !rc.playing && rc.position >= max_pos - 0.01 { rc.position = 0.0; rc.hold = 0.0; }
                    set_playing(rc, !rc.playing, frame_count, rm);
                }
            }
        }
    }

    var axis_max: f32 = 1.0;
    var vi_m: i64 = 0;
    while vi_m < n {
        if vals[vi_m] > axis_max { axis_max = vals[vi_m]; }
        vi_m += 1;
    }

    let card_pad: f32 = if ui.viewport_w < 420.0 { 16.0 } else { 24.0 };
    let fallback_w = min(720.0 - card_pad * 2.0, max(160.0, ui.viewport_w - card_pad * 2.0 - 2.0));
    let chart_w: f32 = if has_bounds { min(fallback_w, cb.size.width) } else { fallback_w };
    let narrow_bars = chart_w < 400.0;
    let bar_left: f32 = if narrow_bars { 0.0 } else { LABEL_W + 12.0 };
    let tail_room: f32 = if narrow_bars { 56.0 } else { 64.0 };
    let plot_w = max(80.0, chart_w - bar_left - tail_room);
    let chart_h = ROWS_TOP + (cut) * ROW_H + 6.0;

    let tick_count = max(1.0, min(5.0, floor(plot_w / (TICK_LABEL_W + 12.0))));
    let step = nice_step(axis_max / tick_count);

    // Tick step crossfade
    var tick_fade: f32 = 1.0;
    {
        let tst .= ui.state_of(kui_ui::eid_child(base, "tick"));
        if !tst.initialized {
            tst.initialized = true;
            tst.float_val = step;
            tst.primary_slide.reset(1.0);
        } else if abs(tst.float_val - step) > 0.0001 {
            tst.float_val = step;
            tst.primary_slide.reset(0.0);
            tst.primary_slide.duration(1.0, 0.16, rm);
        }
        let tf, tfm = tst.primary_slide.value(rm);
        tick_fade = kui_ui::clamp01(tf);
        if tfm { moving = true; }
    }

    // Per-row rank spring (0.50s) & cut visibility fade (0.26s)
    var rank_y: f32[>..] = [];
    var row_vis: f32[>..] = [];
    rank_y.resize(n, 0.0);
    row_vis.resize(n, 0.0);
    var rk_i: i64 = 0;
    while rk_i < n {
        let item_idx = order[rk_i];
        let in_cut: f32 = if rk_i < cut { 1.0 } else { 0.0 };
        let key_h = kui_ui::eid_hash(entries_in[item_idx].id);
        let reid = kui_ui::eid_index(row_anim_base, key_h as i64);
        var ry = rk_i as f32;
        var rv = in_cut;
        {
            let rst .= ui.state_of(reid);
            if !rst.initialized {
                rst.initialized = true;
                rst.primary_slide.reset(rk_i);
                rst.secondary_slide.reset(in_cut);
            } else {
                rst.primary_slide.duration(rk_i, 0.50, rm);
                rst.secondary_slide.duration(in_cut, 0.26, rm);
            }
            let r_v, r_m = rst.primary_slide.value(rm);
            let s_v, s_m = rst.secondary_slide.value(rm);
            ry = r_v;
            rv = kui_ui::clamp01(s_v);
            if r_m || s_m { moving = true; }
        }
        rank_y[item_idx] = ry;
        row_vis[item_idx] = rv;
        rk_i += 1;
    }

    if moving && on_screen {
        ui.request_animation_frame();
    }

    // Hover & click detection on rows
    var hovered_row: i64 = -1;
    var hr_i: i64 = 0;
    while hr_i < cut {
        let item_idx = order[hr_i];
        let rid = kui_ui::eid_index(kui_ui::eid_child(base, "row"), item_idx);
        if ui.is_hovered(rid) {
            hovered_row = item_idx;
            if ui.has_mouse_move() { rc.key_cursor = false; }
        }
        if ui.was_clicked(rid) {
            rc.selected_idx = if rc.selected_idx == item_idx { -1 } else { item_idx };
            rc.key_cursor = false;
        }
        hr_i += 1;
    }
    if rc.selected_idx >= n { rc.selected_idx = -1; }
    let inspect_idx = if hovered_row >= 0 { hovered_row } else { rc.selected_idx };

    if inspect_idx >= 0 && inspect_idx < n {
        var place: i64 = 1;
        var pl_i: i64 = 0;
        while pl_i < n { if order[pl_i] == inspect_idx { place = pl_i + 1; break; } pl_i += 1; }
        rc.has_inspect = true;
        rc.last_inspect = RaceInspect { id: entries_in[inspect_idx].id, value: vals[inspect_idx], rank: place };
    }

    let chart_aria: u8[>..] = if is_zh {
        str(rc.label, "。使用左右键切换时间点，上下键检查条形，空格播放或暂停")
    } else {
        str(rc.label, ". Use Left and Right to step periods, Up and Down to inspect bars, Space to play or pause")
    };

    var chart = kui_ui::div(ui)
        .id_u64(chart_id)
        .role(kgpui::Role.Group)
        .aria_label(chart_aria)
        .tab_index(0)
        .focus_ring(p.focus)
        .relative()
        .w_full()
        .h(chart_h)
        .overflow_hidden()
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(bar_left)
                .top(ROWS_TOP)
                .w(1.0)
                .h((cut) * ROW_H)
                .bg(p.faint),
        );

    // Dynamic 1-2-5 vertical ticks (loops 1..=12, edge fade, overlap guard < 52px)
    var last_tick_x: f32 = -1000.0;
    var ti: i64 = 1;
    while ti <= 12 {
        let tick = step * (ti);
        if tick >= axis_max * 0.99 { break; }
        let x = bar_left + (tick / axis_max) * plot_w;
        let edge_fade = kui_ui::clamp01((bar_left + plot_w - x) / 14.0);
        if edge_fade > 0.01 && (x - last_tick_x) >= 52.0 {
            last_tick_x = x;
            let op = edge_fade * tick_fade;
            chart = chart
                .child(
                    kui_ui::div(ui)
                        .absolute()
                        .left(x)
                        .top(ROWS_TOP)
                        .w(1.0)
                        .h((cut) * ROW_H)
                        .bg(p.line.opacity(op)),
                )
                .child(
                    kui_ui::div(ui)
                        .absolute()
                        .left(max(bar_left, min(chart_w - TICK_LABEL_W, x - TICK_LABEL_W * 0.5)))
                        .top(2.0)
                        .w(TICK_LABEL_W)
                        .opacity(op)
                        .flex_row()
                        .justify_center()
                        .child(
                            kui_ui::text_el(ui, compact_money(tick, rc.prefix))
                                .text_size(12.0)
                                .text_color(p.faint)
                                .whitespace_nowrap(),
                        ),
                );
        }
        ti += 1;
    }

    // Paint bars in REVERSE order (leaders on top during overtakes!)
    var rev_rank: i64 = cut - 1;
    while rev_rank >= 0 {
        let idx = order[rev_rank];
        let ent = entries_in[idx];
        let v = vals[idx];
        let is_sel = inspect_idx == idx;
        let dim = inspect_idx >= 0 && !is_sel;
        let is_hi = (rc.highlight_id.len > 0 && ent.id == rc.highlight_id) || (rc.highlight_idx >= 0 && idx == rc.highlight_idx);
        let bar_tone = group_tone(ent.group_idx, dark);
        let alpha_mix: f32 = if is_sel {
            if dark { 0.68 } else { 0.60 }
        } else if dark {
            0.50
        } else {
            0.40
        };
        let wash = p.panel.blend(bar_tone.opacity(alpha_mix));
        let bar_px = max(2.0, (v / axis_max) * plot_w);
        let row_y = ROWS_TOP + rank_y[idx] * ROW_H;
        let vis_a = row_vis[idx];
        let row_op = vis_a * (if dim { 0.55 } else { 1.0 });
        let rid = kui_ui::eid_index(kui_ui::eid_child(base, "row"), idx);

        var bar_el = kui_ui::div(ui)
            .absolute()
            .left(bar_left)
            .top(6.0)
            .w(bar_px)
            .h(BAR_H)
            .rounded_tr(4.0)
            .rounded_br(4.0)
            .bg(wash)
            .overflow_hidden()
            .child(
                kui_ui::div(ui)
                    .absolute()
                    .right(0.0)
                    .top(0.0)
                    .bottom(0.0)
                    .w(3.0)
                    .bg(bar_tone),
            );
        if narrow_bars {
            bar_el = bar_el.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(8.0)
                    .right(6.0)
                    .top(0.0)
                    .h(BAR_H)
                    .flex_row()
                    .items_center()
                    .overflow_hidden()
                    .child(
                        kui_ui::text_el(ui, ent.label)
                            .text_size(12.5)
                            .font_weight(if is_hi || is_sel { kui_ui::FontWeight.Medium } else { kui_ui::FontWeight.Regular })
                            .text_color(p.ink)
                            .truncate(),
                    ),
            );
        }

        let val_x = if narrow_bars {
            min(chart_w - tail_room, max(bar_left + bar_px + 8.0, bar_left + 124.0))
        } else {
            min(chart_w - tail_room, bar_left + bar_px + 8.0)
        };

        var row_div = kui_ui::div(ui)
            .id_u64(rid)
            .role(kgpui::Role.Button)
            .aria_label(str(ent.label, ": ", compact_money(v, rc.prefix)))
            .absolute()
            .left(0.0)
            .top(row_y)
            .w(chart_w)
            .h(ROW_H)
            .opacity(row_op)
            .cursor_pointer();
        if !narrow_bars {
            row_div = row_div.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(0.0)
                    .top(0.0)
                    .w(LABEL_W)
                    .h(ROW_H)
                    .flex_row()
                    .items_center()
                    .justify_end()
                    .child(
                        kui_ui::text_el(ui, ent.label)
                            .text_size(13.0)
                            .font_weight(if is_hi || is_sel { kui_ui::FontWeight.Medium } else { kui_ui::FontWeight.Regular })
                            .text_color(if is_hi || is_sel { p.ink } else { p.secondary })
                            .truncate(),
                    ),
            );
        }
        row_div = row_div
            .child(bar_el)
            .child(
                kui_ui::div(ui)
                    .absolute()
                    .left(val_x)
                    .top(0.0)
                    .h(ROW_H)
                    .flex_row()
                    .items_center()
                    .child(
                        kui_ui::text_el(ui, compact_money(v, rc.prefix))
                            .text_size(13.0)
                            .font_weight(if is_hi || is_sel { kui_ui::FontWeight.Medium } else { kui_ui::FontWeight.Regular })
                            .text_color(if is_hi || is_sel { p.ink } else { p.ink.opacity(0.90) })
                            .whitespace_nowrap(),
                    ),
            );
        chart = chart.child(row_div);
        rev_rank -= 1;
    }

    // Floating inspection tooltip
    if inspect_idx >= 0 && inspect_idx < n {
        var place: i64 = 1;
        var pl: i64 = 0;
        while pl < n { if order[pl] == inspect_idx { place = pl + 1; break; } pl += 1; }
        let tip_y = max(ROWS_TOP, min(max(ROWS_TOP, chart_h - 84.0), ROWS_TOP + ((place - 1)) * ROW_H));
        let tip_x = min(max(8.0, chart_w - 176.0), bar_left + 14.0);
        chart = chart.child(
            kui_ui::div(ui)
                .absolute()
                .left(tip_x)
                .top(tip_y)
                .min_w(150.0)
                .max_w(240.0)
                .px_pad(12.0)
                .py_pad(10.0)
                .rounded(14.0)
                .bg(p.tray)
                .border_1()
                .border_color(p.line)
                .shadow_lg()
                .flex_col()
                .gap(2.0)
                .child(kui_ui::text_el(ui, entries_in[inspect_idx].label).text_size(12.0).text_color(p.secondary).whitespace_nowrap())
                .child(kui_ui::text_el(ui, compact_money(vals[inspect_idx], rc.prefix)).text_size(16.0).font_medium().text_color(p.ink).whitespace_nowrap())
                .child(kui_ui::text_el(ui, str(kui::tr(ui, "Rank ", "排名 "), place, " / ", n)).text_size(12.0).text_color(p.faint).whitespace_nowrap()),
        );
    }

    // Visually hidden screen-reader table (`race-readings`)
    var sr_table = kui_ui::div(ui)
        .id_u64(kui_ui::eid_child(base, "race-readings"))
        .role(kgpui::Role.Table)
        .aria_label(rc.label)
        .absolute()
        .left(0.0)
        .top(0.0)
        .w(1.0)
        .h(1.0)
        .overflow_hidden()
        .opacity(0.0);
    var sri: i64 = 0;
    while sri < cut {
        let idx = order[sri];
        sr_table = sr_table.child(
            kui_ui::div(ui)
                .role(kgpui::Role.Row)
                .aria_label(str("#", sri + 1, " ", entries_in[idx].label, ": ", compact_money(vals[idx], rc.prefix))),
        );
        sri += 1;
    }
    chart = chart.child(sr_table);

    // Header
    var header = kui_ui::div(ui)
        .flex_col()
        .gap(2.0)
        .child(kui_ui::text_el(ui, rc.label).text_size(16.0).font_medium().text_color(p.ink).truncate());
    if rc.meta.len > 0 {
        header = header.child(kui_ui::text_el(ui, rc.meta).text_size(13.0).text_color(p.faint).truncate());
    }

    let period_txt = if frame_count > 0 { frames[cur_frame_idx].period } else { "" };
    let period_size: f32 = if chart_w < 480.0 { 24.0 } else { 30.0 };
    let word_off: f32 = (1.0 - word_p) * 5.0 * word_dir;
    let period_head = kui_ui::div(ui)
        .w_full()
        .h(42.0)
        .flex_row()
        .items_center()
        .justify_between()
        .gap(12.0)
        .child(
            kui_ui::div(ui)
                .relative()
                .h(36.0)
                .flex_1()
                .min_w(0.0)
                .overflow_hidden()
                .flex_row()
                .items_center()
                .child(
                    kui_ui::text_el(ui, period_txt)
                        .top(word_off)
                        .opacity(word_p)
                        .text_size(period_size)
                        .line_height(36.0)
                        .font_medium()
                        .text_color(p.ink)
                        .truncate(),
                ),
        )
        .child(
            kui_ui::text_el(ui, str(kui::tr(ui, "Total ", "总计 "), compact_money(total, rc.prefix)))
                .flex_none()
                .text_size(13.0)
                .text_color(p.faint)
                .whitespace_nowrap(),
        );

    var card = kui_ui::div(ui)
        .w_full()
        .max_w(720.0)
        .p(card_pad)
        .rounded(rad)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(20.0)
        .child(header)
        .child(period_head)
        .child(chart);

    // Legend hidden when group_labels empty
    if group_labels.len > 0 {
        var legend = kui_ui::div(ui).w_full().flex_row().flex_wrap().gap_x(16.0).gap_y(6.0);
        var gi: i64 = 0;
        while gi < group_labels.len {
            let tone = group_tone(gi, dark);
            legend = legend.child(
                kui_ui::div(ui)
                    .flex_none()
                    .flex_row()
                    .items_center()
                    .gap(7.0)
                    .child(
                        kui_ui::div(ui)
                            .relative()
                            .size(10.0)
                            .rounded_tr(3.0)
                            .rounded_br(3.0)
                            .bg(p.panel.blend(tone.opacity(if dark { 0.50 } else { 0.40 })))
                            .overflow_hidden()
                            .flex_none()
                            .child(kui_ui::div(ui).absolute().right(0.0).top(0.0).bottom(0.0).w(2.0).bg(tone)),
                    )
                    .child(kui_ui::text_el(ui, group_labels[gi]).text_size(12.0).text_color(p.secondary).whitespace_nowrap()),
            );
            gi += 1;
        }
        card = card.child(legend);
    }

    // Play/Pause/Replay button (using primitives::glyph) + 36px scrubber with 2px dots & 16px thumb + first/last hints
    if frame_count > 1 {
        let end_idx = frame_count - 1;
        let progress_frac = kui_ui::clamp01(shown_pos / (end_idx));
        let play_glyph = if rc.playing {
            kui::Glyph.Pause
        } else if cur_frame_idx >= end_idx {
            kui::Glyph.Undo
        } else {
            kui::Glyph.Play
        };
        let play_lbl = if rc.playing {
            kui::tr(ui, "Pause", "暂停")
        } else if cur_frame_idx >= end_idx {
            kui::tr(ui, "Replay", "重新播放")
        } else {
            kui::tr(ui, "Play", "播放")
        };

        let track_w_est = if tb.size.width > 10.0 { tb.size.width } else { max(120.0, chart_w - 48.0) };
        var scrubber = kui_ui::div(ui)
            .id_u64(track_id)
            .role(kgpui::Role.Slider)
            .aria_label(kui::tr(ui, "Timeline", "时间线"))
            .aria_value(period_txt)
            .tab_index(0)
            .focus_ring(p.focus)
            .relative()
            .w_full()
            .h(36.0)
            .cursor_pointer()
            .child(
                kui_ui::div(ui)
                    .absolute()
                    .left(0.0)
                    .right(0.0)
                    .top(16.0)
                    .h(4.0)
                    .rounded(2.0)
                    .bg(p.hover)
                    .child(
                        kui_ui::div(ui)
                            .h_full()
                            .w_pct(progress_frac)
                            .rounded(2.0)
                            .bg(p.panel.blend(p.ink.opacity(0.55))),
                    ),
            );
        // 2px dots at every frame
        var di: i64 = 0;
        while di < frame_count {
            let fx = ((di as f32) / (end_idx)) * track_w_est;
            scrubber = scrubber.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(max(0.0, min(track_w_est - 2.0, fx - 1.0)))
                    .top(17.0)
                    .size(2.0)
                    .rounded_full()
                    .bg(p.ink.opacity(0.32)),
            );
            di += 1;
        }
        // 16px circular thumb with shadow_sm
        scrubber = scrubber.child(
            kui_ui::div(ui)
                .absolute()
                .left(max(0.0, min(track_w_est - 16.0, progress_frac * track_w_est - 8.0)))
                .top(10.0)
                .size(16.0)
                .rounded_full()
                .bg(p.panel)
                .border_1()
                .border_color(p.line)
                .shadow_sm(),
        );

        let end_hints = kui_ui::div(ui)
            .w_full()
            .flex_row()
            .items_center()
            .justify_between()
            .child(kui_ui::text_el(ui, frames[0].period).text_size(11.5).text_color(p.faint).whitespace_nowrap())
            .child(kui_ui::text_el(ui, frames[end_idx].period).text_size(11.5).text_color(p.faint).whitespace_nowrap());

        let controls = kui_ui::div(ui)
            .w_full()
            .flex_row()
            .items_center()
            .gap(12.0)
            .child(
                kui_ui::div(ui)
                    .id_u64(play_id)
                    .role(kgpui::Role.Button)
                    .aria_label(play_lbl)
                    .tab_index(0)
                    .focus_ring(p.focus)
                    .flex_none()
                    .size(36.0)
                    .rounded_full()
                    .bg(p.panel)
                    .hover_bg(p.tray)
                    .border_1()
                    .border_color(p.line)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .cursor_pointer()
                    .child(kui::glyph_icon(ui, play_glyph, 16.0, p.ink)),
            )
            .child(
                kui_ui::div(ui)
                    .flex_1()
                    .min_w(0.0)
                    .flex_col()
                    .child(scrubber)
                    .child(end_hints),
            );
        card = card.child(controls);
    }

    card
}

// Backward-compatible wrapper when caller passes single-frame entries + month labels.
fn render_race(
    rc: RaceBarChart&,
    ui: kui_ui::Ui&,
    entries_in: const RaceEntry[:],
    month_labels: const (const u8[:])[:],
    group_labels: const (const u8[:])[:],
) -> kui_ui::El {
    var frames: RaceFrame[>..] = [];
    var mi: i64 = 0;
    while mi < month_labels.len {
        var vals: f32[>..] = [];
        var ei: i64 = 0;
        while ei < entries_in.len {
            vals.push(entries_in[ei].value);
            ei += 1;
        }
        frames.push(frame_new(month_labels[mi], vals));
        mi += 1;
    }
    render_race_frames(rc, ui, entries_in, frames, group_labels)
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("demo:race-bar-chart");
    var rc = new(
        "race-bar-chart-demo",
        kui::tr(ui, "Revenue by product", "产品收入"),
        kui::tr(ui, "Year to date, 2025", "2025 年至今"),
    ).with_value_prefix("$").with_highlight("chair").with_bars(8).with_autoplay(true);
    {
        let r .= ui.state_of(sid);
        if r.initialized {
            rc.position = r.float_val;
            rc.hold = r.float_val2;
            rc.playing = r.bool_val;
            rc.selected_idx = (r.int_val & 63) - 1;
            rc.auto_started = ((r.int_val >> 6) & 1) != 0;
            rc.dragging = ((r.int_val >> 7) & 1) != 0;
            rc.key_cursor = ((r.int_val >> 8) & 1) != 0;
            rc.last_time = r.clock.start_secs;
        }
    }

    let entries: RaceEntry[10] = [
        entry_new("chair", kui::tr(ui, "Oak lounge chair", "橡木休闲椅"), DEMO_RACE_GROUP[0], 0.0),
        entry_new("throw", kui::tr(ui, "Linen throw", "亚麻毯"), DEMO_RACE_GROUP[1], 0.0),
        entry_new("lamp", kui::tr(ui, "Mushroom lamp", "蘑菇台灯"), DEMO_RACE_GROUP[2], 0.0),
        entry_new("carafe", kui::tr(ui, "Glass carafe", "玻璃水瓶"), DEMO_RACE_GROUP[3], 0.0),
        entry_new("cups", kui::tr(ui, "Stoneware cups", "陶土杯"), DEMO_RACE_GROUP[4], 0.0),
        entry_new("bowls", kui::tr(ui, "Stacked bowls", "叠放碗"), DEMO_RACE_GROUP[5], 0.0),
        entry_new("ceramic", kui::tr(ui, "Ceramic lamp", "陶瓷台灯"), DEMO_RACE_GROUP[6], 0.0),
        entry_new("sideboard", kui::tr(ui, "Walnut sideboard", "胡桃木边柜"), DEMO_RACE_GROUP[7], 0.0),
        entry_new("pillow", kui::tr(ui, "Striped pillow", "条纹抱枕"), DEMO_RACE_GROUP[8], 0.0),
        entry_new("rug", kui::tr(ui, "Wool rug", "羊毛地毯"), DEMO_RACE_GROUP[9], 0.0),
    ];
    let months: (const u8[:])[12] = [
        kui::tr(ui, "January", "一月"),
        kui::tr(ui, "February", "二月"),
        kui::tr(ui, "March", "三月"),
        kui::tr(ui, "April", "四月"),
        kui::tr(ui, "May", "五月"),
        kui::tr(ui, "June", "六月"),
        kui::tr(ui, "July", "七月"),
        kui::tr(ui, "August", "八月"),
        kui::tr(ui, "September", "九月"),
        kui::tr(ui, "October", "十月"),
        kui::tr(ui, "November", "十一月"),
        kui::tr(ui, "December", "十二月"),
    ];
    let groups: (const u8[:])[4] = [
        kui::tr(ui, "Furniture", "家具"),
        kui::tr(ui, "Lighting", "灯具"),
        kui::tr(ui, "Textiles", "纺织品"),
        kui::tr(ui, "Tableware", "餐具"),
    ];

    var frames: RaceFrame[>..] = [];
    var m: i64 = 0;
    while m < 12 {
        var fv: f32[>..] = [];
        var e_i: i64 = 0;
        while e_i < 10 {
            fv.push(DEMO_RACE_VALS[e_i * 12 + m]);
            e_i += 1;
        }
        frames.push(frame_new(months[m], fv));
        m += 1;
    }

    let el = render_race_frames(rc, ui, entries, frames, groups);
    {
        let r .= ui.state_of(sid);
        r.initialized = true;
        r.float_val = rc.position;
        r.float_val2 = rc.hold;
        r.bool_val = rc.playing;
        r.clock.start_secs = rc.last_time;
        r.int_val = ((rc.selected_idx + 1) & 63)
            | (if rc.auto_started { 1 << 6 } else { 0 })
            | (if rc.dragging { 1 << 7 } else { 0 })
            | (if rc.key_cursor { 1 << 8 } else { 0 });
    }
    el
}
