// RealtimeStream: host-driven live series with ring buffer, frozen snapshot, vertical gradient fill, rolling readout, anomaly bounce, and keyboard hold.
// Source-to-source pure-K translation of upstream `registry/src/components/realtime_stream.rs`
// and `apps/story/src/extra_story/charts.rs`.

namespace kui_realtime_stream;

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
import components.animated_counter;

const GRAPH_HEIGHT: f32 = 200.0;
const PLOT_TOP: f32 = 14.0;
const PLOT_BOTTOM: f32 = 24.0;
const AXIS_GUTTER: f32 = 48.0;
const EDGE_HISTORY: i64 = 8;
const MAX_CAP: i64 = 128;

struct StreamReading {
    label: const u8[:] = "",
    tick: i64 = 0,
    value: f32 = 0.0,
    anomaly: const u8[:] = "",
}

fn reading_new(label: const u8[:], value: f32, anomaly: const u8[:] = "") -> StreamReading {
    StreamReading { label: label, tick: 0, value: value, anomaly: anomaly }
}

struct LiveInspect {
    label: const u8[:] = "",
    value: f32 = 0.0,
    anomaly: const u8[:] = "",
}

struct RealtimeStream {
    id: const u8[:],
    title: const u8[:],
    subtitle: const u8[:] = "",
    unit: const u8[:] = "",
    has_series_color: bool = false,
    series_color: kgpui::Hsla = kgpui::Hsla { .. },
    window_ms: i64 = 0, // <= 0 uses reading labels; > 0 uses relative time ticks
    interval_ms: i64 = 350,
    capacity: i64 = 60,
    visible: bool = true,
    pinned: bool = false,
    hovering: bool = false,
    keyboard_hold: bool = false,
    was_graph_focused: bool = false,
    frozen_tick: i64 = 60,
    selected: i64 = -1,

    // Live ring buffer & left-edge overscan history
    readings: StreamReading[..128] = [],
    leading: f32[..8] = [],
    evictions: i64 = 0,

    // Frozen snapshot while paused / hovering / keyboard-held
    is_frozen: bool = false,
    frozen_readings: StreamReading[..128] = [],
    frozen_leading: f32[..8] = [],
    frozen_offset: f32 = 0.0,
    frozen_has_axis: bool = false,
    frozen_axis_min: f32 = 0.0,
    frozen_axis_max: f32 = 1.0,
    frozen_marker_age: f32 = 0.4,
    frozen_evictions: i64 = 0,

    // Motion state
    shift: kui_ui::Slide = kui_ui::Slide {},
    axis_min: kui_ui::Slide = kui_ui::Slide {},
    axis_max: kui_ui::Slide = kui_ui::Slide {},
    axis_initialized: bool = false,
    axis_scale: f64 = 1.0,
    marker: kui_ui::PhaseClock = kui_ui::PhaseClock {},

    has_inspect: bool = false,
    last_inspect: LiveInspect = LiveInspect {},
}

fn new(
    id: const u8[:],
    title: const u8[:],
    subtitle: const u8[:] = "",
    unit: const u8[:] = "",
    series_color: kgpui::Hsla = kgpui::transparent_black(),
) -> RealtimeStream {
    let has_c = !series_color.is_transparent();
    RealtimeStream {
        id: id,
        title: title,
        subtitle: subtitle,
        unit: unit,
        has_series_color: has_c,
        series_color: series_color,
        window_ms: 0,
        interval_ms: 350,
        capacity: 60,
        visible: true,
        pinned: false,
        hovering: false,
        keyboard_hold: false,
        was_graph_focused: false,
        frozen_tick: 60,
        selected: -1,
        readings: [],
        leading: [],
        evictions: 0,
        is_frozen: false,
        frozen_readings: [],
        frozen_leading: [],
        frozen_offset: 0.0,
        frozen_has_axis: false,
        frozen_axis_min: 0.0,
        frozen_axis_max: 1.0,
        frozen_marker_age: 0.4,
        frozen_evictions: 0,
        shift: kui_ui::slide_new(0.0),
        axis_min: kui_ui::slide_new(0.0),
        axis_max: kui_ui::slide_new(1.0),
        axis_initialized: false,
        axis_scale: 1.0,
        marker: kui_ui::phase_clock_new(),
        has_inspect: false,
        last_inspect: LiveInspect {},
    }
}

fn with_capacity(rs: RealtimeStream, cap: i64) -> RealtimeStream {
    RealtimeStream { capacity: max(2, min(MAX_CAP, cap)), ..rs }
}
fn with_unit(rs: RealtimeStream, unit: const u8[:]) -> RealtimeStream { RealtimeStream { unit: unit, ..rs } }
fn with_subtitle(rs: RealtimeStream, sub: const u8[:]) -> RealtimeStream { RealtimeStream { subtitle: sub, ..rs } }
fn with_series_color(rs: RealtimeStream, col: kgpui::Hsla) -> RealtimeStream {
    RealtimeStream { has_series_color: true, series_color: col, ..rs }
}
fn with_timing(rs: RealtimeStream, window_ms_in: i64, interval_ms_in: i64) -> RealtimeStream {
    let iv = max(1, interval_ms_in);
    let win = max(iv, window_ms_in);
    let cap = max(2, min(MAX_CAP, (win / iv) + 1));
    RealtimeStream { window_ms: win, interval_ms: iv, capacity: cap, ..rs }
}
fn set_visible(rs: RealtimeStream&, vis: bool) {
    if rs.visible != vis {
        rs.visible = vis;
        rs.shift.reset(0.0);
    }
}

fn current_offset(rs: RealtimeStream&, rm: bool) -> f32 {
    if rs.is_frozen { return rs.frozen_offset; }
    let v, _ = rs.shift.value(rm);
    kui_ui::clampf(v, 0.0, rs.leading.len)
}

fn push(rs: RealtimeStream&, reading: StreamReading, rm: bool = false) {
    if !is_finite(reading.value) { return; }
    if rs.visible && !rs.is_frozen && reading.anomaly.len > 0 {
        rs.marker.restart(rm);
    }
    if rs.readings.len < MAX_CAP {
        rs.readings.push(reading);
    }
    if rs.readings.len > rs.capacity {
        let evicted_val = rs.readings[0].value;
        var i: i64 = 1;
        while i < rs.readings.len {
            rs.readings[i - 1] = rs.readings[i];
            i += 1;
        }
        rs.readings.resize(rs.readings.len - 1, StreamReading {});
        if rs.leading.len >= EDGE_HISTORY {
            var li: i64 = 1;
            while li < rs.leading.len {
                rs.leading[li - 1] = rs.leading[li];
                li += 1;
            }
            rs.leading.resize(rs.leading.len - 1, 0.0);
        }
        rs.leading.push(evicted_val);
        rs.evictions += 1;
        if rs.visible && !rs.is_frozen {
            rs.shift.translate(1.0);
            rs.shift.duration(0.0, (rs.interval_ms) / 1000.0, rm);
        }
    }
}

fn freeze_stream(rs: RealtimeStream&, want_freeze: bool, rm: bool) {
    if want_freeze && !rs.is_frozen {
        let off = current_offset(rs, rm);
        rs.frozen_readings.resize(rs.readings.len, StreamReading {});
        var i: i64 = 0;
        while i < rs.readings.len {
            rs.frozen_readings[i] = rs.readings[i];
            i += 1;
        }
        rs.frozen_leading.resize(rs.leading.len, 0.0);
        var li: i64 = 0;
        while li < rs.leading.len {
            rs.frozen_leading[li] = rs.leading[li];
            li += 1;
        }
        rs.frozen_offset = off;
        rs.frozen_has_axis = rs.axis_initialized;
        if rs.axis_initialized {
            let mn, _ = rs.axis_min.value(rm);
            let mx, _ = rs.axis_max.value(rm);
            rs.frozen_axis_min = mn;
            rs.frozen_axis_max = mx;
        }
        rs.frozen_marker_age = min(0.40, rs.marker.age(rm));
        rs.frozen_evictions = rs.evictions;
        rs.is_frozen = true;
    } else if !want_freeze && rs.is_frozen {
        rs.is_frozen = false;
        rs.selected = -1;
        let delta = max(0, rs.evictions - rs.frozen_evictions) as f32;
        rs.shift.reset(min(rs.leading.len as f32, rs.frozen_offset + delta));
        rs.shift.duration(0.0, 0.45, rm);
        if rs.frozen_has_axis {
            rs.axis_min.reset(rs.frozen_axis_min);
            rs.axis_max.reset(rs.frozen_axis_max);
        }
    }
}

fn set_paused(rs: RealtimeStream&, paused: bool, rm: bool = false) {
    if rs.pinned == paused { return; }
    rs.pinned = paused;
    freeze_stream(rs, rs.pinned || rs.hovering || rs.keyboard_hold, rm);
}

fn plot_width(width: f32) -> f32 {
    max(1.0, width - AXIS_GUTTER)
}

fn last_visible_index(len: i64, offset: f32) -> i64 {
    if len <= 0 { return 0; }
    max(0, min(len - 1, floor(((len - 1)) - offset) as i64))
}

fn reading_index(bounds: kui_ui::Bounds, x: f32, len: i64, offset: f32) -> i64 {
    if len <= 1 { return 0; }
    let frac = kui_ui::clamp01((x - bounds.origin.x) / plot_width(bounds.size.width));
    let last_vis = last_visible_index(len, offset);
    let raw = round(frac * ((len - 1)) - offset) as i64;
    max(0, min(last_vis, raw))
}

// Extreme-value normalization so [-f32::MAX, f32::MAX] produces finite [-1.0, 1.0].
fn axis_scale(data: const StreamReading[:]) -> f64 {
    var extent: f64 = 1.0;
    var i: i64 = 0;
    while i < data.len {
        let a = abs(data[i].value as f64);
        if is_finite(a) && a > extent { extent = a; }
        i += 1;
    }
    if extent < 1e30 { return 1.0; }
    3.4028234663852886e38
}

fn normalized(val: f32, scale: f64) -> f32 {
    ((val) / scale) as f32
}

fn compute_axis_bounds(data: const StreamReading[:]) -> f32, f32, f64 {
    let scale = axis_scale(data);
    let n = data.len;
    if n == 0 { return 0.0, 1.0, scale; }
    var vmin: f32 = 0.0;
    var vmax: f32 = -1e38;
    var all_non_neg = true;
    var i: i64 = 0;
    while i < n {
        let nv = normalized(data[i].value, scale);
        if nv < vmin { vmin = nv; }
        if nv > vmax { vmax = nv; }
        if data[i].value < 0.0 { all_non_neg = false; }
        i += 1;
    }
    if scale > 1.0 {
        return max(-1.0, vmin), min(1.0, vmax), scale;
    }
    let span = max(0.000001, max(vmax - vmin, 0.1 * abs(vmax)));
    let exp_y: f32 = floor(log10(span / 3.0));
    let ten: f32 = 10.0;
    let step_y = pow(ten, exp_y);
    var lo = floor((vmin - 0.08 * span) / step_y) * step_y;
    let hi = ceil((vmax + 0.08 * span) / step_y) * step_y;
    if all_non_neg && lo < 0.0 { lo = 0.0; }
    return lo, max(lo + 0.000001, hi), scale;
}

fn format_grouped_int(value: i64) -> u8[>..] {
    let neg = value < 0;
    let mag = abs(value);
    let sign = if neg { "−" } else { "" };
    if mag >= 1000000 {
        let m = mag / 1000000;
        let rem = mag % 1000000;
        let t = rem / 1000;
        let u = rem % 1000;
        let tpad = if t < 10 { "00" } else if t < 100 { "0" } else { "" };
        let upad = if u < 10 { "00" } else if u < 100 { "0" } else { "" };
        return str(sign, m, ",", tpad, t, ",", upad, u);
    }
    if mag >= 1000 {
        let t = mag / 1000;
        let u = mag % 1000;
        let upad = if u < 10 { "00" } else if u < 100 { "0" } else { "" };
        return str(sign, t, ",", upad, u);
    }
    str(sign, mag)
}

fn format_sci(v: f64) -> u8[>..] {
    if !is_finite(v) || v == 0.0 { return str("0"); }
    let neg = v < 0.0;
    let a = abs(v);
    let e_i = floor(log10(a)) as i64;
    let mant = a / pow(10.0, e_i as f64);
    let m10 = round(mant * 10.0) as i64;
    let sign = if neg { "−" } else { "" };
    str(sign, m10 / 10, ".", m10 % 10, "e", e_i)
}

fn format_tick_val(v: f64) -> u8[>..] {
    if abs(v) >= 1000000.0 { return format_sci(v); }
    str(round(v) as i64)
}

fn format_one_dec(v: f32) -> u8[>..] {
    let safe_v: f32 = if is_finite(v) { v } else { 0.0 };
    let scaled = round(safe_v * 10.0) as i64;
    let sign = if scaled < 0 { "−" } else { "" };
    let mag = abs(scaled);
    str(sign, mag / 10, ".", mag % 10)
}

fn format_mm_ss(secs_total: i64) -> u8[>..] {
    let s = max(0, secs_total);
    let mins = (s / 60) % 60;
    let secs = s % 60;
    let mp = if mins < 10 { "0" } else { "" };
    let sp = if secs < 10 { "0" } else { "" };
    str(mp, mins, ":", sp, secs)
}

fn demo_sample_for_tick(tick: i64) -> StreamReading {
    let x: f32 = tick;
    let base: f32 = 125.0 + sin(x * 0.054) * 29.0 + sin(x * 1.49) * 5.0;
    StreamReading {
        label: "",
        tick: tick,
        value: base,
        anomaly: "",
    }
}

// Pure host-driven renderer consuming `rs.readings` / `rs.frozen_readings` (NO synthetic data inside!).
fn render_stream_live(rs: RealtimeStream&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let dark = kui::theme_global().mode == kui::ThemeMode.Dark;
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let base = kui_ui::eid_hash(rs.id);
    let graph_id = kui_ui::eid_child(base, "graph");
    let status_id = kui_ui::eid_child(base, "status");

    // Status button toggle (click + Return/Space)
    let status_key = ui.is_focused(status_id) && !ui.was_clicked_keyboard(status_id)
        && (ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space") || ui.key_pressed_named(" "));
    if ui.was_clicked(status_id) || status_key {
        rs.keyboard_hold = false;
        set_paused(rs, !rs.pinned, rm);
    }

    // Hover & focus-in / focus-out freeze management
    let hovering = ui.is_hovered(graph_id);
    if hovering != rs.hovering {
        rs.hovering = hovering;
        freeze_stream(rs, rs.pinned || rs.hovering || rs.keyboard_hold, rm);
    }

    let focused_graph = ui.is_focused(graph_id);
    if focused_graph && !rs.was_graph_focused {
        rs.was_graph_focused = true;
        let cur_n = if rs.is_frozen { rs.frozen_readings.len } else { rs.readings.len };
        if cur_n > 0 {
            rs.keyboard_hold = true;
            freeze_stream(rs, true, rm);
            let off_now = current_offset(rs, rm);
            rs.selected = last_visible_index(cur_n, off_now);
        }
    } else if !focused_graph && rs.was_graph_focused {
        rs.was_graph_focused = false;
        rs.keyboard_hold = false;
        freeze_stream(rs, rs.pinned || rs.hovering, rm);
    }

    // Keyboard navigation on `realtime-stream` plot
    if focused_graph {
        let cur_n = if rs.is_frozen { rs.frozen_readings.len } else { rs.readings.len };
        let last_vis = last_visible_index(cur_n, current_offset(rs, rm));
        if ui.key_pressed_named("Space") || ui.key_pressed_named(" ") || ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") {
            rs.keyboard_hold = false;
            set_paused(rs, !rs.pinned, rm);
        } else if ui.key_pressed_named("Escape") {
            rs.pinned = false;
            rs.keyboard_hold = false;
            rs.selected = -1;
            freeze_stream(rs, rs.hovering, rm);
        } else if cur_n > 0 {
            var nav_handled = false;
            var next_sel = if rs.selected >= 0 { rs.selected } else { last_vis };
            if ui.key_pressed_named("Left") || ui.key_pressed_named("ArrowLeft") {
                next_sel = max(0, next_sel - 1);
                nav_handled = true;
            } else if ui.key_pressed_named("Right") || ui.key_pressed_named("ArrowRight") {
                next_sel = min(last_vis, next_sel + 1);
                nav_handled = true;
            } else if ui.key_pressed_named("PageUp") {
                next_sel = max(0, next_sel - 10);
                nav_handled = true;
            } else if ui.key_pressed_named("PageDown") {
                next_sel = min(last_vis, next_sel + 10);
                nav_handled = true;
            } else if ui.key_pressed_named("Home") {
                next_sel = 0;
                nav_handled = true;
            } else if ui.key_pressed_named("End") {
                next_sel = last_vis;
                nav_handled = true;
            }
            if nav_handled {
                rs.keyboard_hold = true;
                freeze_stream(rs, true, rm);
                rs.selected = next_sel;
            }
        }
    }

    // Active data view (frozen snapshot or live buffer)
    var data: StreamReading[>..] = [];
    var lead: f32[>..] = [];
    if rs.is_frozen {
        var i: i64 = 0;
        while i < rs.frozen_readings.len { data.push(rs.frozen_readings[i]); i += 1; }
        var li: i64 = 0;
        while li < rs.frozen_leading.len { lead.push(rs.frozen_leading[li]); li += 1; }
    } else {
        var i: i64 = 0;
        while i < rs.readings.len { data.push(rs.readings[i]); i += 1; }
        var li: i64 = 0;
        while li < rs.leading.len { lead.push(rs.leading[li]); li += 1; }
    }
    let count = data.len;

    // Responsive graph width & compact breakpoint (< 250 graph or < 330 viewport)
    let card_pad: f32 = if ui.viewport_w < 420.0 { 16.0 } else { 24.0 };
    let grect = ui.bounds_of(graph_id);
    let has_bounds = grect.size.width > 10.0;
    let max_gw = min(560.0 - card_pad * 2.0, max(160.0, ui.viewport_w - card_pad * 2.0 - 2.0));
    let gw: f32 = if has_bounds { min(max_gw, grect.size.width) } else { max_gw };
    let pw = plot_width(gw);
    let compact = gw < 250.0 || ui.viewport_w < 330.0;

    // Smooth shift phase & axis springs
    var moving = false;
    var phase: f32 = 0.0;
    if rs.is_frozen {
        phase = rs.frozen_offset;
    } else if rs.visible {
        let sv, sm = rs.shift.value(rm);
        phase = kui_ui::clampf(sv, 0.0, lead.len);
        if sm { moving = true; }
    }

    let tgt_min, tgt_max, scale = compute_axis_bounds(data);
    if !rs.axis_initialized || scale != rs.axis_scale {
        rs.axis_min.reset(tgt_min);
        rs.axis_max.reset(tgt_max);
        rs.axis_initialized = true;
        rs.axis_scale = scale;
    } else if !rs.is_frozen {
        rs.axis_min.duration(tgt_min, 0.45, rm);
        rs.axis_max.duration(tgt_max, 0.45, rm);
    }

    var y_min = tgt_min;
    var y_max = tgt_max;
    if rs.is_frozen && rs.frozen_has_axis {
        y_min = rs.frozen_axis_min;
        y_max = rs.frozen_axis_max;
    } else if rs.visible {
        let mn, mnm = rs.axis_min.value(rm);
        let mx, mxm = rs.axis_max.value(rm);
        y_min = mn;
        y_max = mx;
        if mnm || mxm { moving = true; }
    }
    let y_span = max(0.000001, y_max - y_min);

    let marker_age: f32 = if rs.is_frozen { rs.frozen_marker_age } else { rs.marker.age(rm) };
    if !rs.is_frozen && marker_age < 0.40 && !rm { moving = true; }

    // CRITICAL FIX: always request animation frame while live & visible (or animating)!
    if rs.visible && ((!rs.is_frozen && !rm) || moving) {
        ui.request_animation_frame();
    }

    // Hover / pointer scrubbing along plot
    if hovering && has_bounds && count > 0 {
        rs.selected = reading_index(grect, ui.mouse_pos.x, count, phase);
    } else if !rs.pinned && !rs.keyboard_hold {
        rs.selected = -1;
    }

    if rs.selected >= 0 && rs.selected < count {
        rs.has_inspect = true;
        rs.last_inspect = LiveInspect {
            label: data[rs.selected].label,
            value: data[rs.selected].value,
            anomaly: data[rs.selected].anomaly,
        };
    }

    let s_col = if rs.has_series_color {
        rs.series_color
    } else if dark {
        kui_ui::rgb(0x38bdf8)
    } else {
        kui_ui::rgb(0x2563eb)
    };

    let plot_h = GRAPH_HEIGHT - PLOT_TOP - PLOT_BOTTOM;
    let base_y = GRAPH_HEIGHT - PLOT_BOTTOM;
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };

    // 3 horizontal gridlines
    var g: i64 = 0;
    while g <= 2 {
        let gy = PLOT_TOP + plot_h * (1.0 - (g) / 2.0);
        pb.reset();
        pb.move_to(kgpui::Point { x: 0.0, y: gy });
        pb.line_to(kgpui::Point { x: pw, y: gy });
        pb.stroke_into(dl, 1.0, p.line, false);
        g += 1;
    }

    // Build curve points (including left-edge overscan from `lead` up to ceil(phase))
    if count >= 2 {
        let step_px = pw / ((count - 1));
        let extra = min(lead.len, ceil(phase) as i64);
        var curve_x: f32[>..] = [];
        var curve_y: f32[>..] = [];
        var ex_i = extra;
        while ex_i > 0 {
            let lv = normalized(lead[lead.len - ex_i], scale);
            let sx = (-(ex_i as f32) + phase) * step_px;
            let sy = PLOT_TOP + (1.0 - (lv - y_min) / y_span) * plot_h;
            curve_x.push(sx);
            curve_y.push(sy);
            ex_i -= 1;
        }
        var ci: i64 = 0;
        while ci < count {
            let nv = normalized(data[ci].value, scale);
            let sx = ((ci) + phase) * step_px;
            let sy = PLOT_TOP + (1.0 - (nv - y_min) / y_span) * plot_h;
            curve_x.push(sx);
            curve_y.push(sy);
            ci += 1;
        }

        // True vertical linear gradient area fill: s_col@(0.24 dark / 0.16 light) -> s_col@0.0 at base_y!
        let top_a: f32 = if dark { 0.24 } else { 0.16 };
        let top_rgba = kgpui::color_channels(s_col.opacity(top_a));
        let bot_rgba = kgpui::color_channels(s_col.opacity(0.0));
        let start_v = dl.begin_tris();
        var gi_t: i64 = 0;
        while gi_t + 1 < curve_x.len {
            let x0 = curve_x[gi_t];
            let y0 = curve_y[gi_t];
            let x1 = curve_x[gi_t + 1];
            let y1 = curve_y[gi_t + 1];
            // Vertex-interpolated gradient quad (2 triangles)
            dl.vertices.push(kui_ui::PathVertex { x: x0, y: y0, r: top_rgba.r, g: top_rgba.g, b: top_rgba.b, a: top_rgba.a });
            dl.vertices.push(kui_ui::PathVertex { x: x1, y: y1, r: top_rgba.r, g: top_rgba.g, b: top_rgba.b, a: top_rgba.a });
            dl.vertices.push(kui_ui::PathVertex { x: x1, y: base_y, r: bot_rgba.r, g: bot_rgba.g, b: bot_rgba.b, a: bot_rgba.a });

            dl.vertices.push(kui_ui::PathVertex { x: x0, y: y0, r: top_rgba.r, g: top_rgba.g, b: top_rgba.b, a: top_rgba.a });
            dl.vertices.push(kui_ui::PathVertex { x: x1, y: base_y, r: bot_rgba.r, g: bot_rgba.g, b: bot_rgba.b, a: bot_rgba.a });
            dl.vertices.push(kui_ui::PathVertex { x: x0, y: base_y, r: bot_rgba.r, g: bot_rgba.g, b: bot_rgba.b, a: bot_rgba.a });
            gi_t += 1;
        }
        dl.end_tris(start_v);

        // Soft glow under stroke + crisp 2.0px stroke
        pb.reset();
        var si_p: i64 = 0;
        while si_p < curve_x.len {
            if si_p == 0 { pb.move_to(kgpui::Point { x: curve_x[si_p], y: curve_y[si_p] }); }
            else { pb.line_to(kgpui::Point { x: curve_x[si_p], y: curve_y[si_p] }); }
            si_p += 1;
        }
        pb.stroke_into(dl, 4.5, s_col.opacity(if dark { 0.16 } else { 0.10 }), true);
        pb.stroke_into(dl, 2.0, s_col, true);

        // Anomaly spike dots with arrival bounce: r = 3*(t + 0.3*sin(PI*t))
        var ai_d: i64 = 0;
        while ai_d < count {
            if data[ai_d].anomaly.len > 0 {
                let sx = ((ai_d) + phase) * step_px;
                let nv = normalized(data[ai_d].value, scale);
                let sy = PLOT_TOP + (1.0 - (nv - y_min) / y_span) * plot_h;
                let is_latest = ai_d == count - 1;
                let mt = kui_ui::clamp01(marker_age / 0.40);
                let r_dot: f32 = if is_latest && mt < 1.0 { 3.0 * (mt + 0.3 * sin((PI) * mt)) } else { 3.2 };
                pb.reset();
                pb.add_circle(sx, sy, max(0.5, r_dot), 12);
                pb.fill_into(dl, p.danger);
            }
            ai_d += 1;
        }

        // Live tip dot when running
        if rs.selected < 0 && !rs.is_frozen {
            let last_i = last_visible_index(count, phase);
            let tx = min(pw, ((last_i) + phase) * step_px);
            let tip_y = PLOT_TOP + (1.0 - (normalized(data[last_i].value, scale) - y_min) / y_span) * plot_h;
            pb.reset();
            pb.add_circle(tx, tip_y, 5.5, 16);
            pb.fill_into(dl, s_col.opacity(0.22));
            pb.reset();
            pb.add_circle(tx, tip_y, 3.0, 14);
            pb.fill_into(dl, s_col);
        }

        // Active crosshair (starts at y = 0!) & ringed marker
        if rs.selected >= 0 && rs.selected < count {
            let ax = max(0.0, min(pw, ((rs.selected) + phase) * step_px));
            let ay = PLOT_TOP + (1.0 - (normalized(data[rs.selected].value, scale) - y_min) / y_span) * plot_h;
            pb.reset();
            pb.move_to(kgpui::Point { x: ax, y: 0.0 });
            pb.line_to(kgpui::Point { x: ax, y: base_y });
            pb.stroke_into(dl, 1.0, p.ink.opacity(0.50), false);

            pb.reset();
            pb.add_circle(ax, ay, 6.0, 16);
            pb.fill_into(dl, p.panel);
            pb.reset();
            pb.add_circle(ax, ay, 4.0, 14);
            pb.fill_into(dl, s_col);
        }
    }

    // Clipped plot canvas container (`pw x (GRAPH_HEIGHT + 1)`) so overscan samples mask cleanly
    let masked_canvas = kui_ui::div(ui)
        .absolute()
        .left(0.0)
        .top(0.0)
        .w(pw)
        .h(GRAPH_HEIGHT + 1.0)
        .overflow_hidden()
        .child(kui_ui::canvas_el(ui, pw, GRAPH_HEIGHT, dl.vertices));

    let graph_aria: u8[>..] = if is_zh {
        str(rs.title, "。悬停或聚焦暂停，使用左右方向键检查读数，空格切换暂停")
    } else {
        str(rs.title, ". Hover or focus to pause, use Left and Right to inspect readings, Space to toggle pause")
    };

    var graph = kui_ui::div(ui)
        .id_u64(graph_id)
        .role(kgpui::Role.Figure)
        .aria_label(graph_aria)
        .tab_index(0)
        .focus_ring(p.focus)
        .relative()
        .w_full()
        .h(GRAPH_HEIGHT)
        .overflow_hidden()
        .child(masked_canvas);

    // Right-hand Y-axis tick labels (scientific notation when >= 1e6)
    g = 0;
    while g <= 2 {
        let tv = ((y_min + y_span * (g) / 2.0)) * scale;
        let gy = PLOT_TOP + plot_h * (1.0 - (g) / 2.0) - 6.0;
        graph = graph.child(
            kui_ui::div(ui)
                .absolute()
                .left(pw + 8.0)
                .top(gy)
                .child(kui_ui::text_el(ui, format_tick_val(tv)).text_size(10.0).text_color(p.secondary).whitespace_nowrap()),
        );
        g += 1;
    }

    // Anomaly spike labels above spikes
    if count >= 2 {
        let step_px = pw / ((count - 1));
        var last_tag_r: f32 = -12.0;
        var ai_l: i64 = 0;
        while ai_l < count {
            if data[ai_l].anomaly.len > 0 {
                let sx = ((ai_l) + phase) * step_px;
                if sx >= 0.0 && sx <= pw {
                    let sy = PLOT_TOP + (1.0 - (normalized(data[ai_l].value, scale) - y_min) / y_span) * plot_h;
                    let tw = kui_ui::measure_text_width(data[ai_l].anomaly, 10.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Medium);
                    let tx = max(0.0, min(max(0.0, pw - tw), sx - tw * 0.5));
                    if tx >= last_tag_r + 8.0 {
                        graph = graph.child(
                            kui_ui::div(ui)
                                .absolute()
                                .left(tx)
                                .top(max(0.0, sy - 18.0))
                                .child(kui_ui::text_el(ui, data[ai_l].anomaly).text_size(10.0).font_medium().text_color(p.danger).whitespace_nowrap()),
                        );
                        last_tag_r = tx + tw;
                    }
                }
            }
            ai_l += 1;
        }
    }

    // X-axis labels: relative time when window_ms > 0, or 3 slots from reading.label (0, mid, last) when window_ms <= 0
    if rs.window_ms > 0 {
        let win_s = max(3, rs.window_ms / 1000);
        var xi: i64 = 0;
        while xi < 4 {
            let lbl: u8[>..] = if xi == 3 {
                str(kui::tr(ui, "now", "现在"))
            } else {
                let sec_ago = win_s - (win_s * xi) / 3;
                str("−", sec_ago, "s")
            };
            let mw = kui_ui::measure_text_width(lbl, 10.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Regular);
            let anchor = (xi as f32) / 3.0;
            let lx = anchor * max(0.0, pw - mw);
            graph = graph.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(lx)
                    .top(GRAPH_HEIGHT - PLOT_BOTTOM + 4.0)
                    .child(kui_ui::text_el(ui, lbl).text_size(10.0).text_color(p.secondary).whitespace_nowrap()),
            );
            xi += 1;
        }
    } else if count > 0 {
        let slots: i64[3] = [0, count / 2, count - 1];
        var si_x: i64 = 0;
        while si_x < 3 {
            let idx = slots[si_x];
            let lbl: u8[>..] = if data[idx].label.len > 0 { str(data[idx].label) } else { format_mm_ss(data[idx].tick / 2) };
            let mw = kui_ui::measure_text_width(lbl, 10.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Regular);
            let anchor = (si_x as f32) / 2.0;
            let lx = anchor * max(0.0, pw - mw);
            graph = graph.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(lx)
                    .top(GRAPH_HEIGHT - PLOT_BOTTOM + 4.0)
                    .child(kui_ui::text_el(ui, lbl).text_size(10.0).text_color(p.secondary).whitespace_nowrap()),
            );
            si_x += 1;
        }
    }

    // Hover / keyboard tooltip (`min_w 120, gap 1, 14px/18.2px & 12px/15.6px`)
    if rs.selected >= 0 && rs.selected < count && count >= 2 {
        let pt = data[rs.selected];
        let step_px = pw / ((count - 1));
        let ax = max(0.0, min(pw, ((rs.selected) + phase) * step_px));
        let ay = PLOT_TOP + (1.0 - (normalized(pt.value, scale) - y_min) / y_span) * plot_h;
        let tip_w: f32 = 120.0;
        let tip_l = if ax + 14.0 + tip_w > pw { max(0.0, ax - 14.0 - tip_w) } else { ax + 14.0 };
        let tip_t = if ay < 56.0 { ay + 14.0 } else { max(0.0, ay - 56.0) };
        let lbl_str: u8[>..] = if pt.label.len > 0 { str(pt.label) } else { format_mm_ss(pt.tick / 2) };
        graph = graph.child(
            kui_ui::div(ui)
                .absolute()
                .left(tip_l)
                .top(tip_t)
                .min_w(tip_w)
                .px_pad(12.0)
                .py_pad(8.0)
                .flex_col()
                .gap(1.0)
                .rounded(rad)
                .bg(p.panel)
                .border_1()
                .border_color(p.line)
                .shadow_lg()
                .child(kui_ui::text_el(ui, str(format_one_dec(pt.value), rs.unit)).text_size(14.0).line_height(18.2).font_medium().text_color(p.ink).whitespace_nowrap())
                .child(kui_ui::text_el(ui, lbl_str).text_size(12.0).line_height(15.6).text_color(p.faint).whitespace_nowrap()),
        );
    }

    // Hidden screen-reader table (`live-readings`, latest 20 readings)
    if count > 0 {
        var sr_table = kui_ui::div(ui)
            .id_u64(kui_ui::eid_child(base, "live-readings"))
            .role(kgpui::Role.Table)
            .aria_label(rs.title)
            .absolute()
            .left(0.0)
            .top(0.0)
            .w(1.0)
            .h(1.0)
            .overflow_hidden()
            .opacity(0.0);
        let start_sr = max(0, count - 20);
        var sri = start_sr;
        while sri < count {
            let lbl_sr: u8[>..] = if data[sri].label.len > 0 { str(data[sri].label) } else { format_mm_ss(data[sri].tick / 2) };
            sr_table = sr_table.child(
                kui_ui::div(ui)
                    .role(kgpui::Role.Row)
                    .aria_label(str(lbl_sr, ": ", format_one_dec(data[sri].value), rs.unit)),
            );
            sri += 1;
        }
        graph = graph.child(sr_table);
    }

    // Big numeric readout (`44px/48px SEMIBOLD Role.Label` rolling counter, sci notation when > 1e12)
    let last_vis_i = last_visible_index(count, phase);
    let cur_idx = if rs.selected >= 0 && rs.selected < count { rs.selected } else { last_vis_i };
    let cur_val: f64 = if count > 0 { data[cur_idx].value } else { 0.0 };

    let readout_num = if abs(cur_val) > 1e12 {
        kui_ui::text_el(ui, format_sci(cur_val))
            .role(kgpui::Role.Label)
            .text_size(44.0)
            .line_height(48.0)
            .font_semibold()
            .text_color(p.ink)
            .whitespace_nowrap()
    } else {
        var cnt = kui_animated_counter::new("rs-big", round(cur_val))
            .with_decimals(0)
            .with_size(44.0)
            .with_wheel_duration(0.24)
            .with_wheel_style(48.0 / 44.0, 0.14, kui_ui::FontWeight.SemiBold)
            .with_accessibility(true);
        cnt.set_visible(rs.visible);
        kui_animated_counter::render_u64(cnt, ui, kui_ui::eid_child(base, "big-cnt"))
    };

    let readout_box = kui_ui::div(ui)
        .flex_row()
        .items_end()
        .gap(6.0)
        .child(readout_num)
        .when(rs.unit.len > 0) {
            it.child(
                kui_ui::div(ui)
                    .pb(5.0)
                    .child(kui_ui::text_el(ui, rs.unit).text_size(14.0).text_color(p.secondary).whitespace_nowrap()),
            )
        };

    // Live / Paused status pill (`14px MEDIUM aria_toggled(rs.pinned)`)
    let status_lbl = if rs.is_frozen {
        kui::tr(ui, "Paused", "已暂停")
    } else {
        kui::tr(ui, "Live", "实时")
    };
    let status_hov = ui.is_hovered(status_id);

    var status_icon = kui_ui::div(ui).w(8.0).h(8.0).flex_none();
    if rs.is_frozen {
        status_icon = status_icon
            .flex_row()
            .items_center()
            .justify_between()
            .child(kui_ui::div(ui).w(3.0).h(8.0).bg(p.secondary))
            .child(kui_ui::div(ui).w(3.0).h(8.0).bg(p.secondary));
    } else {
        status_icon = status_icon.rounded_full().bg(s_col);
    }

    let status_btn = kui_ui::div(ui)
        .id_u64(status_id)
        .role(kgpui::Role.Button)
        .aria_label(status_lbl)
        .aria_toggled(if rs.pinned { kgpui::Toggled.True } else { kgpui::Toggled.False })
        .tab_index(0)
        .focus_ring(p.focus)
        .flex_none()
        .h(32.0)
        .pl(10.0)
        .pr(12.0)
        .rounded(rad)
        .border_1()
        .border_color(p.line)
        .hover_bg(p.tray)
        .flex_row()
        .items_center()
        .gap(8.0)
        .cursor_pointer()
        .child(status_icon)
        .child(
            kui_ui::text_el(ui, status_lbl)
                .text_size(14.0)
                .font_medium()
                .text_color(if status_hov { p.ink } else { p.secondary })
                .whitespace_nowrap(),
        );

    var title_col = kui_ui::div(ui)
        .flex_1()
        .min_w(0.0)
        .flex_col()
        .gap(2.0)
        .child(kui_ui::text_el(ui, rs.title).text_size(15.0).line_height(20.0).font_semibold().text_color(p.ink).truncate());
    if rs.subtitle.len > 0 {
        title_col = title_col.child(kui_ui::text_el(ui, rs.subtitle).text_size(12.0).text_color(p.secondary).truncate());
    }

    // Compact layout (< 250px graph or < 330px viewport) moves status pill up to title row!
    var card = kui_ui::div(ui)
        .w_full()
        .max_w(560.0)
        .p(card_pad)
        .rounded(rad)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(12.0);

    if compact {
        card = card
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .flex_row()
                    .items_center()
                    .justify_between()
                    .gap(8.0)
                    .child(title_col)
                    .child(status_btn),
            )
            .child(readout_box)
            .child(graph);
    } else {
        card = card
            .child(title_col)
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .flex_row()
                    .items_center()
                    .justify_between()
                    .gap(12.0)
                    .child(readout_box)
                    .child(status_btn),
            )
            .child(graph);
    }
    card
}

// Backward-compatible wrapper (seeds readings if empty for legacy callers, then renders live).
fn render_stream(rs: RealtimeStream&, ui: kui_ui::Ui&) -> kui_ui::El {
    let rm = kui::disabled_motion() || ui.reduced_motion;
    if rs.readings.len == 0 {
        let now_s = kui_ui::now_secs();
        let live_tick = floor(60.0 + now_s * 2.0) as i64;
        let end_tick = if rs.pinned { rs.frozen_tick } else { live_tick };
        let count = min(rs.capacity, 61);
        var i: i64 = 0;
        while i < count {
            let tk = end_tick - (count - 1) + i;
            rs.readings.push(demo_sample_for_tick(tk));
            i += 1;
        }
        rs.frozen_tick = end_tick;
    }
    if rs.pinned && !rs.is_frozen {
        freeze_stream(rs, true, rm);
    }
    render_stream_live(rs, ui)
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("demo:realtime-stream");
    let rm = kui::disabled_motion() || ui.reduced_motion;
    var rs = new(
        "realtime-stream-demo",
        kui::tr(ui, "Checkout API", "结账 API"),
        kui::tr(ui, "p95 latency · last 30s", "p95 延迟 · 近 30 秒"),
        " ms",
        kui_ui::rgb(0x3296d1),
    ).with_timing(30000, 500);

    var live_tick = floor(60.0 + kui_ui::now_secs() * 2.0) as i64;
    {
        let r .= ui.state_of(sid);
        if r.initialized {
            rs.pinned = r.bool_val;
            rs.frozen_tick = r.int_val & 1048575;
            rs.selected = ((r.int_val >> 20) & 127) - 1;
            rs.keyboard_hold = ((r.int_val >> 27) & 1) != 0;
            rs.was_graph_focused = ((r.int_val >> 28) & 1) != 0;
            rs.hovering = ((r.int_val >> 29) & 1) != 0;
        } else {
            rs.frozen_tick = live_tick;
        }
    }

    // Feed host stream readings up to live_tick (frozen snapshot keeps frozen_tick when paused/hovering/held)
    let end_tick = if rs.pinned || rs.hovering || rs.keyboard_hold { rs.frozen_tick } else { live_tick };
    if !(rs.pinned || rs.hovering || rs.keyboard_hold) { rs.frozen_tick = live_tick; }
    var i: i64 = 0;
    while i < 61 {
        rs.readings.push(demo_sample_for_tick(end_tick - 60 + i));
        i += 1;
    }
    if rs.pinned || rs.hovering || rs.keyboard_hold {
        freeze_stream(rs, true, rm);
    }

    let el = render_stream_live(rs, ui);
    {
        let r .= ui.state_of(sid);
        r.initialized = true;
        r.bool_val = rs.pinned;
        r.int_val = (rs.frozen_tick & 1048575)
            | (((rs.selected + 1) & 127) << 20)
            | (if rs.keyboard_hold { 1 << 27 } else { 0 })
            | (if rs.was_graph_focused { 1 << 28 } else { 0 })
            | (if rs.hovering { 1 << 29 } else { 0 });
    }
    el
}
