// ControlCenter — Workspace quick settings panel with Focus sessions & circular duration dial,
// Notifications & channel switches, Presenting toggle, and 28-segment elastic Volume & Text Size meters.
// Source-to-source pure-K port of KUI registry/src/components/control_center.rs
// and apps/story/src/extra_story/control_center.rs.

namespace kui_control_center;

import std;
import math;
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

let PANEL_W: f32 = 360.0;
let PANEL_H: f32 = 396.0;
let SEGMENTS: i64 = 28;

enum DetailKind {
    None,
    Focus,
    Notifications,
}

enum CcMark {
    Headphones,
    Monitor,
    Speaker,
    TypeMark,
    GlyphIcon,
}

struct FocusMode {
    id: const u8[:] = "",
    label: const u8[:] = "",
    glyph: kui::Glyph = kui::Glyph.Lock,
    description: const u8[:] = "",
    default_minutes: i64 = 50,
}

struct NotificationChannel {
    id: const u8[:] = "",
    label: const u8[:] = "",
    description: const u8[:] = "",
    default_on: bool = true,
}

struct FocusPerson {
    name: const u8[:] = "",
    color_a: u32 = 0xd539a3,
    color_b: u32 = 0xb9dc6c,
}

struct FocusSession {
    mode: const u8[:] = "",
    minutes: i64 = 0,
    active: bool = false,
}

struct BoxRect {
    x: f32 = 0.0,
    y: f32 = 0.0,
    w: f32 = 0.0,
    h: f32 = 0.0,
}

fn box_mix(a: BoxRect, b: BoxRect, t: f32) -> BoxRect {
    BoxRect {
        x: a.x + (b.x - a.x) * t,
        y: a.y + (b.y - a.y) * t,
        w: a.w + (b.w - a.w) * t,
        h: a.h + (b.h - a.h) * t,
    }
}

fn rubber(val: f32, lo: f32, hi: f32, span: f32) -> f32 {
    let edge = kui_ui::clampf(val, lo, hi);
    let delta = val - edge;
    edge + delta * 0.42 / (1.0 + abs(delta) / max(0.001, span))
}

fn snap_minutes(raw: f32) -> i64 {
    var snapped = (round(raw / 5.0) as i64) * 5;
    if snapped < 5 { snapped = 5; }
    if snapped > 120 { snapped = 120; }
    snapped
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn is_reduced(ui: const kui_ui::Ui&) -> bool {
    kui::disabled_motion() || ui.reduced_motion
}

fn focus_mode_for(ui: const kui_ui::Ui&, idx: i64) -> FocusMode {
    if idx == 1 {
        return FocusMode {
            id: "meetings",
            label: kui::tr(ui, "Meetings", "会议"),
            glyph: kui::Glyph.Clock,
            description: kui::tr(ui, "Chat is held, calendar alerts stay on", "暂停聊天提醒，保留日历通知"),
            default_minutes: 30,
        };
    }
    if idx == 2 {
        return FocusMode {
            id: "rest",
            label: kui::tr(ui, "Wind down", "休息"),
            glyph: kui::Glyph.Moon,
            description: kui::tr(ui, "Everything waits until tomorrow morning", "通知延后到明天早上"),
            default_minutes: 90,
        };
    }
    FocusMode {
        id: "deep",
        label: kui::tr(ui, "Deep work", "深度工作"),
        glyph: kui::Glyph.Lock,
        description: kui::tr(ui, "Only mentions from your team get through", "只接收团队成员的提及"),
        default_minutes: 50,
    }
}

fn channel_for(ui: const kui_ui::Ui&, idx: i64) -> NotificationChannel {
    if idx == 0 {
        return NotificationChannel {
            id: "mentions",
            label: kui::tr(ui, "Mentions", "提及"),
            description: kui::tr(ui, "When someone tags you", "有人提及时提醒"),
            default_on: true,
        };
    }
    if idx == 1 {
        return NotificationChannel {
            id: "dm",
            label: kui::tr(ui, "Direct messages", "私信"),
            description: kui::tr(ui, "One to one and small groups", "一对一与小组对话"),
            default_on: true,
        };
    }
    NotificationChannel {
        id: "deploys",
        label: kui::tr(ui, "Deploy alerts", "部署提醒"),
        description: kui::tr(ui, "Failed builds on main", "主分支构建失败时提醒"),
        default_on: false,
    }
}

fn format_end_time(ui: const kui_ui::Ui&, minutes: i64) -> u8[>..] {
    // Deterministic local clock display offset from 2:00 PM baseline + minutes
    let total_min = 14 * 60 + minutes;
    let h24 = (total_min / 60) % 24;
    let m = total_min % 60;
    var out: u8[>..] = [];
    if is_zh(ui) {
        if h24 < 10 { out.push('0'); }
        format(out, h24, ":");
        if m < 10 { out.push('0'); }
        format(out, m);
    } else {
        let pm = h24 >= 12;
        var h12 = h24 % 12;
        if h12 == 0 { h12 = 12; }
        format(out, h12, ":");
        if m < 10 { out.push('0'); }
        format(out, m, if pm { " PM" } else { " AM" });
    }
    out
}

fn render_chevron_right(ui: kui_ui::Ui&, side: f32, ink: kgpui::Hsla) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let sc = side / 16.0;
    pb.move_to(kgpui::Point { x: 6.0 * sc, y: 3.5 * sc });
    pb.line_to(kgpui::Point { x: 10.5 * sc, y: 8.0 * sc });
    pb.line_to(kgpui::Point { x: 6.0 * sc, y: 12.5 * sc });
    pb.stroke_into(dl, max(1.2, 1.5 * sc), ink, true);
    kui_ui::canvas_el(ui, side, side, dl.vertices)
}

fn render_cc_mark(ui: kui_ui::Ui&, kind: CcMark, g: kui::Glyph, side: f32, ink: kgpui::Hsla) -> kui_ui::El {
    if kind == CcMark.GlyphIcon {
        return kui::glyph_icon(ui, g, side, ink);
    }
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let sc = side / 24.0;
    let sw = max(1.1, 1.45 * sc);

    if kind == CcMark.Headphones {
        // Rust control_center.rs: cubic y=0.5 headband + crisp ear cup rects
        pb.move_to(kgpui::Point { x: 3.0 * sc, y: 16.0 * sc });
        pb.line_to(kgpui::Point { x: 3.0 * sc, y: 11.5 * sc });
        pb.cubic_to(
            kgpui::Point { x: 3.0 * sc, y: 0.5 * sc },
            kgpui::Point { x: 21.0 * sc, y: 0.5 * sc },
            kgpui::Point { x: 21.0 * sc, y: 11.5 * sc },
        );
        pb.line_to(kgpui::Point { x: 21.0 * sc, y: 16.0 * sc });
        pb.stroke_into(dl, sw, ink, true);
        pb.reset(); pb.add_rounded_rect(3.0 * sc, 13.0 * sc, 5.0 * sc, 7.0 * sc, 0.4 * sc, 0.4 * sc); pb.stroke_into(dl, sw, ink, true);
        pb.reset(); pb.add_rounded_rect(16.0 * sc, 13.0 * sc, 5.0 * sc, 7.0 * sc, 0.4 * sc, 0.4 * sc); pb.stroke_into(dl, sw, ink, true);
    } else if kind == CcMark.Monitor {
        pb.move_to(kgpui::Point { x: 3.0 * sc, y: 4.0 * sc });
        pb.line_to(kgpui::Point { x: 21.0 * sc, y: 4.0 * sc });
        pb.line_to(kgpui::Point { x: 20.0 * sc, y: 15.0 * sc });
        pb.line_to(kgpui::Point { x: 4.0 * sc, y: 15.0 * sc });
        pb.close();
        pb.move_to(kgpui::Point { x: 12.0 * sc, y: 15.0 * sc }); pb.line_to(kgpui::Point { x: 12.0 * sc, y: 21.0 * sc });
        pb.move_to(kgpui::Point { x: 12.0 * sc, y: 16.0 * sc }); pb.line_to(kgpui::Point { x: 6.0 * sc, y: 21.0 * sc });
        pb.move_to(kgpui::Point { x: 12.0 * sc, y: 16.0 * sc }); pb.line_to(kgpui::Point { x: 18.0 * sc, y: 21.0 * sc });
        pb.stroke_into(dl, sw, ink, true);
    } else if kind == CcMark.Speaker {
        pb.move_to(kgpui::Point { x: 3.0 * sc, y: 9.0 * sc });
        pb.line_to(kgpui::Point { x: 7.0 * sc, y: 9.0 * sc });
        pb.line_to(kgpui::Point { x: 12.0 * sc, y: 4.0 * sc });
        pb.line_to(kgpui::Point { x: 12.0 * sc, y: 20.0 * sc });
        pb.line_to(kgpui::Point { x: 7.0 * sc, y: 15.0 * sc });
        pb.line_to(kgpui::Point { x: 3.0 * sc, y: 15.0 * sc });
        pb.close();
        pb.stroke_into(dl, sw, ink, true);
        pb.reset();
        pb.move_to(kgpui::Point { x: 15.5 * sc, y: 8.5 * sc });
        pb.cubic_to(
            kgpui::Point { x: 17.8 * sc, y: 10.5 * sc },
            kgpui::Point { x: 17.8 * sc, y: 13.5 * sc },
            kgpui::Point { x: 15.5 * sc, y: 15.5 * sc },
        );
        pb.stroke_into(dl, sw, ink, true);
        pb.reset();
        pb.move_to(kgpui::Point { x: 18.5 * sc, y: 5.5 * sc });
        pb.cubic_to(
            kgpui::Point { x: 22.0 * sc, y: 9.2 * sc },
            kgpui::Point { x: 22.0 * sc, y: 14.8 * sc },
            kgpui::Point { x: 18.5 * sc, y: 18.5 * sc },
        );
        pb.stroke_into(dl, sw, ink, true);
    } else {
        // TypeMark ("T")
        pb.move_to(kgpui::Point { x: 4.0 * sc, y: 8.0 * sc });
        pb.line_to(kgpui::Point { x: 4.0 * sc, y: 4.0 * sc });
        pb.line_to(kgpui::Point { x: 20.0 * sc, y: 4.0 * sc });
        pb.line_to(kgpui::Point { x: 20.0 * sc, y: 8.0 * sc });
        pb.move_to(kgpui::Point { x: 12.0 * sc, y: 4.0 * sc }); pb.line_to(kgpui::Point { x: 12.0 * sc, y: 21.0 * sc });
        pb.move_to(kgpui::Point { x: 8.0 * sc, y: 21.0 * sc }); pb.line_to(kgpui::Point { x: 16.0 * sc, y: 21.0 * sc });
        pb.stroke_into(dl, sw, ink, true);
    }
    kui_ui::canvas_el(ui, side, side, dl.vertices)
}

// 28-segment elastic meter bar matching control_center.rs `paint_meter`.
fn render_meter_canvas(ui: kui_ui::Ui&, w_px: f32, h_px: f32, level: f32, held: f32, ink: kgpui::Hsla) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let scale = 1.0 + 0.14 * kui_ui::clamp01(held);
    let edge = level - kui_ui::clamp01(level);
    let shift = kui_ui::clampf(w_px * edge * 0.46, -13.0, 13.0);
    let gap: f32 = 3.0;
    let seg_w = max(2.0, (w_px - gap * (SEGMENTS - 1)) / SEGMENTS);
    let seg_h = min(h_px, (h_px - 4.0) * scale);
    let sy = (h_px - seg_h) * 0.5;
    let fill_x = shift + w_px * kui_ui::clamp01(level);
    let track_col = ink.opacity(0.11);

    for i in 0..SEGMENTS {
        let sx = shift + i * (seg_w + gap);
        pb.reset();
        pb.add_rounded_rect(sx, sy, seg_w, seg_h, 2.0, 2.0);
        pb.fill_into(dl, track_col);
        if fill_x >= sx + seg_w {
            pb.reset();
            pb.add_rounded_rect(sx, sy, seg_w, seg_h, 2.0, 2.0);
            pb.fill_into(dl, ink);
        } else if fill_x > sx {
            let pw = fill_x - sx;
            let rr = min(2.0, pw * 0.5);
            pb.reset();
            pb.add_rounded_rect(sx, sy, pw, seg_h, rr, rr);
            pb.fill_into(dl, ink);
        }
    }
    kui_ui::canvas_el(ui, w_px, h_px, dl.vertices)
}

// Circular 24-tick focus duration dial matching control_center.rs `paint_dial`.
fn render_dial_canvas(ui: kui_ui::Ui&, side: f32, minutes: f32, tile_bg: kgpui::Hsla, ink: kgpui::Hsla, sec: kgpui::Hsla) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let cx = side * 0.5;
    let cy = side * 0.5;
    let rad = side * 0.472;

    // Track ring
    pb.add_circle(cx, cy, rad - 1.5, 64);
    pb.stroke_into(dl, 3.0, ink.opacity(0.10), true);

    // 24 radial ticks (major every 6)
    for i in 0..24 {
        let theta: f32 = (i / 24.0) * TAU - PI * 0.5;
        let inner = rad - (if (i % 6) == 0 { 15.0 } else { 11.0 });
        pb.reset();
        pb.move_to(kgpui::Point { x: cx + cos(theta) * (rad - 5.0), y: cy + sin(theta) * (rad - 5.0) });
        pb.line_to(kgpui::Point { x: cx + cos(theta) * inner, y: cy + sin(theta) * inner });
        pb.stroke_into(dl, 1.3, ink.opacity(0.28), true);
    }

    // Active progress arc starting from 12 o'clock (96 segments)
    let prog = kui_ui::clampf(minutes, 0.0, 120.0) / 120.0;
    let a0 = -(PI as f32) * 0.5;
    let a1 = a0 + prog * TAU;
    if prog > 0.005 {
        pb.reset();
        pb.add_arc(cx, cy, rad - 1.5, a0, a1, max(8, round(prog * 96.0) as i64));
        pb.stroke_into(dl, 3.3, sec, true);
    }

    // Draggable thumb knob on rim (radius - 1.5, 3.0px stroke)
    let knob_ang = a0 + (minutes / 120.0) * TAU;
    let kx = cx + cos(knob_ang) * (rad - 1.5);
    let ky = cy + sin(knob_ang) * (rad - 1.5);
    pb.reset(); pb.add_circle(kx, ky, 7.5, 20); pb.fill_into(dl, tile_bg);
    pb.reset(); pb.add_circle(kx, ky, 7.5, 20); pb.stroke_into(dl, 3.0, sec, true);

    kui_ui::canvas_el(ui, side, side, dl.vertices)
}

struct State {
    id_str: const u8[:] = "workspace-quick-settings",
    label: const u8[:] = "",
    focus_active: bool = false,
    focus_mode: i64 = 0,       // 0=deep, 1=meetings, 2=rest
    focus_minutes: i64 = 50,
    draft_mode: i64 = 0,
    draft_minutes: i64 = 50,
    notifications: bool = true,
    ch_mask: i64 = 3,          // bit 0: mentions=1, bit 1: dm=1, bit 2: deploys=0
    presenting: bool = false,
    volume: i64 = 64,          // 0..100
    text_size: i64 = 100,      // 85..130 step 5
    detail: DetailKind = DetailKind.None,
    shown: DetailKind = DetailKind.None,
    reveal: kui_ui::Slide = kui_ui::Slide {},
    vol_slide: kui_ui::Slide = kui_ui::Slide {},
    txt_slide: kui_ui::Slide = kui_ui::Slide {},
    vol_held: kui_ui::Slide = kui_ui::Slide {},
    txt_held: kui_ui::Slide = kui_ui::Slide {},
    dial_slide: kui_ui::Slide = kui_ui::Slide {},
    mode_lens: kui_ui::Slide = kui_ui::Slide {},
    tile0_slide: kui_ui::Slide = kui_ui::Slide {},
    tile1_slide: kui_ui::Slide = kui_ui::Slide {},
    tile2_slide: kui_ui::Slide = kui_ui::Slide {},
    // Drag state: 0=none, 1=vol, 2=txt, 3=dial
    drag_kind: i64 = 0,
    drag_moved: bool = false,
    drag_start_x: f32 = 0.0,
    drag_start_y: f32 = 0.0,
    drag_origin_val: f32 = 0.0,
    dial_prev_angle: f32 = 0.0,
    dial_raw_minutes: f32 = 50.0,
    dial_initial_minutes: i64 = 50,
    // Session expiry epoch tracking (seconds on monotonic clock; <= 0 means no timer)
    session_expires_at: f64 = -1.0,
    // Optional custom data (when empty, built-in localized defaults are used)
    custom_modes: FocusMode[..8] = [],
    custom_channels: NotificationChannel[..12] = [],
    custom_people: FocusPerson[..12] = [],
    use_custom_people: bool = false,
    disable_focus: bool = false,
    // Modal fade under reduced motion
    fade_slide: kui_ui::Slide = kui_ui::Slide {},
}

fn new(id: const u8[:] = "workspace-quick-settings") -> State {
    State {
        id_str: id,
        label: "",
        focus_active: false,
        focus_mode: 0,
        focus_minutes: 50,
        draft_mode: 0,
        draft_minutes: 50,
        notifications: true,
        ch_mask: 3,
        presenting: false,
        volume: 64,
        text_size: 100,
        detail: DetailKind.None,
        shown: DetailKind.None,
        reveal: kui_ui::slide_new(0.0),
        vol_slide: kui_ui::slide_snappy(0.64),
        txt_slide: kui_ui::slide_snappy((100.0 - 85.0) / 45.0),
        vol_held: kui_ui::slide_snappy(0.0),
        txt_held: kui_ui::slide_snappy(0.0),
        dial_slide: kui_ui::slide_new(50.0),
        mode_lens: kui_ui::slide_snappy(0.0),
        tile0_slide: kui_ui::slide_snappy(0.0),
        tile1_slide: kui_ui::slide_snappy(1.0),
        tile2_slide: kui_ui::slide_snappy(0.0),
        fade_slide: kui_ui::slide_snappy(0.0),
        ..
    }
}

fn with_label(st: State, lbl: const u8[:]) -> State {
    var out = st;
    out.label = lbl;
    out
}

fn with_default_volume(st: State, vol: i64) -> State {
    var out = st;
    var v = vol;
    if v < 0 { v = 0; }
    if v > 100 { v = 100; }
    out.volume = v;
    out.vol_slide = kui_ui::slide_snappy(v / 100.0);
    out
}

fn with_default_text_size(st: State, pct: i64) -> State {
    var out = st;
    var v = pct;
    if v < 85 { v = 85; }
    if v > 130 { v = 130; }
    let step_i = round(((v - 85) as f32) / 5.0) as i64;
    out.text_size = 85 + step_i * 5;
    out.txt_slide = kui_ui::slide_snappy(step_i / 9.0);
    out
}

fn with_modes(st: State, modes: const FocusMode[:]) -> State {
    var out = st;
    let n = min(8, modes.len);
    out.custom_modes.resize(n, FocusMode {});
    var i: i64 = 0;
    while i < n {
        out.custom_modes[i] = modes[i];
        i += 1;
    }
    out.disable_focus = n == 0;
    if n > 0 {
        out.focus_minutes = modes[0].default_minutes;
        out.draft_minutes = modes[0].default_minutes;
        out.dial_slide = kui_ui::slide_new(modes[0].default_minutes);
    }
    out
}

fn with_channels(st: State, channels: const NotificationChannel[:]) -> State {
    var out = st;
    let n = min(12, channels.len);
    out.custom_channels.resize(n, NotificationChannel {});
    var mask: i64 = 0;
    var i: i64 = 0;
    while i < n {
        out.custom_channels[i] = channels[i];
        if channels[i].default_on { mask |= (1 << i); }
        i += 1;
    }
    out.ch_mask = mask;
    out
}

fn with_people(st: State, people: const FocusPerson[:]) -> State {
    var out = st;
    let n = min(12, people.len);
    out.custom_people.resize(n, FocusPerson {});
    var i: i64 = 0;
    while i < n {
        out.custom_people[i] = people[i];
        i += 1;
    }
    out.use_custom_people = true;
    out
}

fn mode_count(st: const State&) -> i64 {
    if st.disable_focus { return 0; }
    if st.custom_modes.len > 0 { return st.custom_modes.len; }
    3
}

fn get_mode(st: const State&, ui: const kui_ui::Ui&, idx: i64) -> FocusMode {
    if st.custom_modes.len > 0 {
        var k = idx;
        if k < 0 { k = 0; }
        if k >= st.custom_modes.len { k = st.custom_modes.len - 1; }
        return st.custom_modes[k];
    }
    focus_mode_for(ui, idx)
}

fn channel_count(st: const State&) -> i64 {
    if st.custom_channels.len > 0 { return st.custom_channels.len; }
    3
}

fn get_channel(st: const State&, ui: const kui_ui::Ui&, idx: i64) -> NotificationChannel {
    if st.custom_channels.len > 0 {
        var k = idx;
        if k < 0 { k = 0; }
        if k >= st.custom_channels.len { k = st.custom_channels.len - 1; }
        return st.custom_channels[k];
    }
    channel_for(ui, idx)
}

fn render_badge(ui: kui_ui::Ui&, kind: CcMark, g: kui::Glyph, on_t: f32, shell: kgpui::Hsla, p: kui::Paint) -> kui_ui::El {
    let t = kui_ui::clamp01(on_t);
    let bg = shell.blend(p.ink.opacity(0.78 * t));
    let fg = p.ink.blend(p.inverse.opacity(t));
    kui_ui::div(ui)
        .flex_none()
        .size(36.0)
        .rounded_full()
        .bg(bg)
        .flex_row()
        .items_center()
        .justify_center()
        .child(render_cc_mark(ui, kind, g, 18.0, fg))
}

fn render_switch(ui: kui_ui::Ui&, eid: u64, label: const u8[:], checked: bool, sel_bg: kgpui::Hsla, p: kui::Paint, reduced: bool) -> kui_ui::El {
    let sw_st .= ui.state_of(kui_ui::eid_child(eid, "sw-anim"));
    let target: f32 = if checked { 1.0 } else { 0.0 };
    if !sw_st.initialized {
        sw_st.initialized = true;
        sw_st.primary_slide.reset(target);
    } else {
        sw_st.primary_slide.duration(target, 0.22, reduced);
    }
    let pos_raw, act = sw_st.primary_slide.value(reduced);
    if act { ui.request_animation_frame(); }
    let pos = kui_ui::clamp01(pos_raw);

    kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Switch)
        .aria_label(label)
        .aria_toggled(if checked { kgpui::Toggled.True } else { kgpui::Toggled.False })
        .checked(checked)
        .tab_index(0)
        .focus_ring(p.focus)
        .relative()
        .flex_none()
        .w(40.0)
        .h(24.0)
        .rounded_full()
        .bg(sel_bg.blend(p.ink.opacity(pos)))
        .cursor_pointer()
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(3.0 + 16.0 * pos)
                .top(3.0)
                .size(18.0)
                .rounded_full()
                .bg(p.ink.blend(p.inverse.opacity(pos))),
        )
}

fn key_step_value(ui: const kui_ui::Ui&, cur: i64, lo: i64, hi: i64, step: i64, big_step: i64) -> i64, bool {
    var next = cur;
    var hit = false;
    if ui.key_pressed_named("Left") || ui.key_pressed_named("Down") {
        next = cur - step;
        hit = true;
    } else if ui.key_pressed_named("Right") || ui.key_pressed_named("Up") {
        next = cur + step;
        hit = true;
    } else if ui.key_pressed_named("PageDown") {
        next = cur - big_step;
        hit = true;
    } else if ui.key_pressed_named("PageUp") {
        next = cur + big_step;
        hit = true;
    } else if ui.key_pressed_named("Home") {
        next = lo;
        hit = true;
    } else if ui.key_pressed_named("End") {
        next = hi;
        hit = true;
    }
    if next < lo { next = lo; }
    if next > hi { next = hi; }
    return next, hit;
}

fn layout_tile(width: f32, narrow: bool, idx: i64) -> BoxRect {
    let inset: f32 = if narrow { 8.0 } else { 11.0 };
    let inner_w = width - inset * 2.0;
    if idx == 0 {
        return BoxRect { x: inset, y: 11.0, w: inner_w, h: 84.0 };
    }
    let side = (inner_w - 8.0) * 0.5;
    BoxRect {
        x: inset + (if idx == 1 { 0.0 } else { side + 8.0 }),
        y: 103.0,
        w: side,
        h: 104.0,
    }
}

fn layout_meter(width: f32, narrow: bool, idx: i64) -> BoxRect {
    let mx: f32 = if narrow { 13.0 } else { 17.0 };
    BoxRect {
        x: mx,
        y: 232.0 + idx * 71.6,
        w: width - 2.0 * mx,
        h: 60.0,
    }
}

fn layout_detail(width: f32) -> BoxRect {
    BoxRect { x: 9.0, y: 9.0, w: width - 18.0, h: PANEL_H - 18.0 }
}

fn render(st: State&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let reduced = is_reduced(ui);
    let zh = is_zh(ui);
    let radius = kui::surface_radius();
    let shell_bg = p.stage.blend(p.panel.opacity(0.46));
    let tile_bg = p.stage;
    let selected_bg = p.hover;
    let lens_bg = shell_bg.blend(p.panel.opacity(0.50));

    let now = kui_ui::now_secs();
    // Session expiry timer check: clears committed session once when elapsed
    if st.focus_active && st.session_expires_at > 0.0 {
        if now >= st.session_expires_at {
            st.focus_active = false;
            st.session_expires_at = -1.0;
            ui.request_animation_frame();
        }
    }

    let base = kui_ui::eid_hash(st.id_str);
    let tile0_eid = kui_ui::eid_child(base, "tile-0");
    let tile1_eid = kui_ui::eid_child(base, "tile-1");
    let tile2_eid = kui_ui::eid_child(base, "tile-2");
    let chev0_eid = kui_ui::eid_child(base, "chev-0");
    let chev1_eid = kui_ui::eid_child(base, "chev-1");
    let meter0_eid = kui_ui::eid_child(base, "meter-0");
    let meter1_eid = kui_ui::eid_child(base, "meter-1");
    let scrim_eid = kui_ui::eid_child(base, "center-scrim");
    let close_eid = kui_ui::eid_child(base, "center-close");
    let dial_eid = kui_ui::eid_child(base, "center-dial");
    let commit_eid = kui_ui::eid_child(base, "center-commit");
    let end_eid = kui_ui::eid_child(base, "center-end");
    let sw_all_eid = kui_ui::eid_child(base, "sw-all");

    let n_modes = mode_count(st);
    let n_channels = channel_count(st);

    // Check pointer button events in this frame
    var mouse_down_ev = false;
    var mouse_up_ev = false;
    var mouse_cancelled = false;
    var down_x: f32 = ui.mouse_pos.x;
    var down_y: f32 = ui.mouse_pos.y;
    var tab_pressed = false;
    var shift_tab = false;
    var ev_i: i64 = 0;
    while ev_i < ui.events.len {
        let ev = ui.events[ev_i];
        if ev.kind == kui_ui::UiEventKind.MouseDown && ev.button == 1 {
            mouse_down_ev = true;
            down_x = ev.x;
            down_y = ev.y;
        } else if ev.kind == kui_ui::UiEventKind.MouseUp && ev.button == 1 {
            mouse_up_ev = true;
            if ev.cancelled { mouse_cancelled = true; }
        } else if ev.kind == kui_ui::UiEventKind.KeyDown {
            let kn = ui.event_key_name(ev);
            if kn == "Tab" {
                tab_pressed = true;
                shift_tab = ev.shift;
            }
        }
        ev_i += 1;
    }

    // Process detail panel interactions when open
    if st.detail != DetailKind.None {
        let dismiss_req = ui.was_clicked(close_eid) || ui.was_clicked(scrim_eid) || ui.key_pressed_named("Escape");
        if dismiss_req {
            let restore_eid = if st.detail == DetailKind.Focus { chev0_eid } else { chev1_eid };
            st.detail = DetailKind.None;
            st.drag_kind = 0;
            st.reveal.duration(0.0, 0.34, reduced);
            st.fade_slide.duration(0.0, 0.16, false);
            ui.set_focus(restore_eid, true);
            ui.request_animation_frame();
        } else if tab_pressed {
            // Focus trap inside active detail dialog
            var stops: u64[..16] = [];
            stops.push(close_eid);
            if st.detail == DetailKind.Focus {
                if n_modes > 0 {
                    stops.push(kui_ui::eid_index(kui_ui::eid_child(base, "center-mode"), st.draft_mode));
                }
                stops.push(dial_eid);
                if st.focus_active { stops.push(end_eid); }
                stops.push(commit_eid);
            } else {
                stops.push(sw_all_eid);
                var ci: i64 = 0;
                while ci < n_channels && stops.len < 16 {
                    stops.push(kui_ui::eid_index(kui_ui::eid_child(base, "sw-ch"), ci));
                    ci += 1;
                }
            }
            var cur_idx: i64 = -1;
            var si: i64 = 0;
            while si < stops.len {
                if ui.focused_eid == stops[si] { cur_idx = si; }
                si += 1;
            }
            if stops.len > 0 {
                var next_idx: i64 = 0;
                if cur_idx < 0 {
                    next_idx = if shift_tab { stops.len - 1 } else { 0 };
                } else if shift_tab {
                    next_idx = if cur_idx == 0 { stops.len - 1 } else { cur_idx - 1 };
                } else {
                    next_idx = (cur_idx + 1) % stops.len;
                }
                ui.set_focus(stops[next_idx], true);
            }
        }

        if st.detail == DetailKind.Focus {
            // Mode selection via click or keyboard radio arrows
            var focused_mode: i64 = -1;
            var mi: i64 = 0;
            while mi < n_modes {
                let meid = kui_ui::eid_index(kui_ui::eid_child(base, "center-mode"), mi);
                if ui.is_focused(meid) { focused_mode = mi; }
                if ui.was_clicked(meid) && st.draft_mode != mi {
                    st.draft_mode = mi;
                    st.draft_minutes = get_mode(st, ui, mi).default_minutes;
                    st.dial_raw_minutes = st.draft_minutes;
                    st.dial_slide.set(st.draft_minutes, reduced);
                    st.mode_lens.set(mi, reduced);
                    ui.request_animation_frame();
                }
                mi += 1;
            }
            if focused_mode >= 0 && n_modes > 1 {
                var new_m = focused_mode;
                if ui.key_pressed_named("Right") || ui.key_pressed_named("Down") {
                    new_m = (focused_mode + 1) % n_modes;
                } else if ui.key_pressed_named("Left") || ui.key_pressed_named("Up") {
                    new_m = (focused_mode + n_modes - 1) % n_modes;
                } else if ui.key_pressed_named("Home") {
                    new_m = 0;
                } else if ui.key_pressed_named("End") {
                    new_m = n_modes - 1;
                }
                if new_m != focused_mode {
                    st.draft_mode = new_m;
                    st.draft_minutes = get_mode(st, ui, new_m).default_minutes;
                    st.dial_raw_minutes = st.draft_minutes;
                    st.dial_slide.set(st.draft_minutes, reduced);
                    st.mode_lens.set(new_m, reduced);
                    ui.set_focus(kui_ui::eid_index(kui_ui::eid_child(base, "center-mode"), new_m), true);
                    ui.request_animation_frame();
                }
            }

            // Dial keyboard stepping (Left/Down -5, Right/Up +5, PageDown -15, PageUp +15, Home 5, End 120)
            if ui.is_focused(dial_eid) {
                let d_next, d_hit = key_step_value(ui, st.draft_minutes, 5, 120, 5, 15);
                if d_hit {
                    st.draft_minutes = snap_minutes(d_next);
                    st.dial_raw_minutes = st.draft_minutes;
                    st.dial_slide.set(st.draft_minutes, reduced);
                    ui.request_animation_frame();
                }
            }

            // Relative non-wrapping dial pointer drag with rubber overscroll & cancel restoration
            let db = ui.bounds_of(dial_eid);
            if db.size.width > 10.0 {
                let cx = db.origin.x + db.size.width * 0.5;
                let cy = db.origin.y + db.size.height * 0.5;
                if mouse_down_ev && db.contains(kui_ui::point(down_x, down_y)) {
                    let dx = down_x - cx;
                    let dy = down_y - cy;
                    if sqrt(dx * dx + dy * dy) >= 14.0 {
                        var ang = atan2(dy, dx) + (PI as f32) * 0.5;
                        if ang < 0.0 { ang += TAU; }
                        st.drag_kind = 3;
                        st.drag_moved = false;
                        st.drag_start_x = down_x;
                        st.drag_start_y = down_y;
                        st.dial_prev_angle = ang;
                        st.dial_initial_minutes = st.draft_minutes;
                        st.dial_raw_minutes = st.draft_minutes;
                    }
                }
                if st.drag_kind == 3 {
                    if ui.mouse_down_left && !mouse_up_ev {
                        let moved_dist = sqrt((ui.mouse_pos.x - st.drag_start_x) * (ui.mouse_pos.x - st.drag_start_x)
                            + (ui.mouse_pos.y - st.drag_start_y) * (ui.mouse_pos.y - st.drag_start_y));
                        if moved_dist >= 4.0 { st.drag_moved = true; }
                        if st.drag_moved {
                            let dx = ui.mouse_pos.x - cx;
                            let dy = ui.mouse_pos.y - cy;
                            if sqrt(dx * dx + dy * dy) >= 14.0 {
                                var ang = atan2(dy, dx) + (PI as f32) * 0.5;
                                if ang < 0.0 { ang += TAU; }
                                var delta = ang - st.dial_prev_angle;
                                if delta > PI { delta -= TAU; }
                                if delta < -PI { delta += TAU; }
                                st.dial_prev_angle = ang;
                                st.dial_raw_minutes = kui_ui::clampf(
                                    st.dial_raw_minutes + (delta / TAU) * 120.0,
                                    -45.0,
                                    165.0,
                                );
                                let vis = rubber(st.dial_raw_minutes, 5.0, 120.0, 22.0);
                                st.draft_minutes = snap_minutes(st.dial_raw_minutes);
                                st.dial_slide.reset(vis);
                                ui.request_animation_frame();
                            }
                        }
                    } else {
                        if mouse_cancelled {
                            st.draft_minutes = st.dial_initial_minutes;
                            st.dial_raw_minutes = st.draft_minutes;
                        } else if !st.drag_moved {
                            // Simple click on rim jumps to angle
                            let dx = ui.mouse_pos.x - cx;
                            let dy = ui.mouse_pos.y - cy;
                            if sqrt(dx * dx + dy * dy) >= 14.0 {
                                var ang = atan2(dy, dx) + (PI as f32) * 0.5;
                                if ang < 0.0 { ang += TAU; }
                                st.draft_minutes = snap_minutes((ang / TAU) * 120.0);
                                st.dial_raw_minutes = st.draft_minutes;
                            }
                        }
                        st.dial_slide.duration(st.draft_minutes, 0.29, reduced);
                        st.drag_kind = 0;
                        ui.request_animation_frame();
                    }
                }
            }

            if ui.was_clicked(commit_eid) {
                st.focus_active = true;
                st.focus_mode = st.draft_mode;
                st.focus_minutes = st.draft_minutes;
                st.session_expires_at = now + st.focus_minutes * 60.0;
                st.detail = DetailKind.None;
                st.drag_kind = 0;
                st.reveal.duration(0.0, 0.34, reduced);
                st.fade_slide.duration(0.0, 0.16, false);
                ui.set_focus(chev0_eid, true);
                ui.request_animation_frame();
            }
            if st.focus_active && ui.was_clicked(end_eid) {
                st.focus_active = false;
                st.session_expires_at = -1.0;
                st.detail = DetailKind.None;
                st.drag_kind = 0;
                st.reveal.duration(0.0, 0.34, reduced);
                st.fade_slide.duration(0.0, 0.16, false);
                ui.set_focus(chev0_eid, true);
                ui.request_animation_frame();
            }
        } else if st.detail == DetailKind.Notifications {
            if ui.was_clicked(sw_all_eid) {
                st.notifications = !st.notifications;
                ui.request_animation_frame();
            }
            var ci: i64 = 0;
            while ci < n_channels {
                let ceid = kui_ui::eid_index(kui_ui::eid_child(base, "sw-ch"), ci);
                if ui.was_clicked(ceid) {
                    if ci < 60 { st.ch_mask ^= (1 << ci); }
                    ui.request_animation_frame();
                }
                ci += 1;
            }
        }
    } else {
        // Main panel interactions (chevrons first so they don't also toggle the tile)
        if !st.disable_focus && n_modes > 0 && ui.was_clicked(chev0_eid) {
            st.draft_mode = if st.focus_active { st.focus_mode } else { 0 };
            st.draft_minutes = if st.focus_active { st.focus_minutes } else { get_mode(st, ui, 0).default_minutes };
            st.dial_raw_minutes = st.draft_minutes;
            st.dial_slide.reset(st.draft_minutes);
            st.mode_lens.reset(st.draft_mode);
            st.detail = DetailKind.Focus;
            st.shown = DetailKind.Focus;
            st.reveal.duration(1.0, 0.36, reduced);
            st.fade_slide.duration(1.0, 0.16, false);
            ui.set_focus(close_eid, true);
            ui.request_animation_frame();
        } else if ui.was_clicked(chev1_eid) {
            st.detail = DetailKind.Notifications;
            st.shown = DetailKind.Notifications;
            st.reveal.duration(1.0, 0.36, reduced);
            st.fade_slide.duration(1.0, 0.16, false);
            ui.set_focus(close_eid, true);
            ui.request_animation_frame();
        } else if !st.disable_focus && n_modes > 0 && ui.was_clicked(tile0_eid) {
            st.focus_active = !st.focus_active;
            if st.focus_active {
                st.focus_mode = 0;
                st.focus_minutes = get_mode(st, ui, 0).default_minutes;
                st.session_expires_at = now + st.focus_minutes * 60.0;
            } else {
                st.session_expires_at = -1.0;
            }
            ui.request_animation_frame();
        } else if ui.was_clicked(tile1_eid) {
            st.notifications = !st.notifications;
            ui.request_animation_frame();
        } else if ui.was_clicked(tile2_eid) {
            st.presenting = !st.presenting;
            ui.request_animation_frame();
        }

        // Keyboard stepping for Volume (0..100, step 5, page 20) & Text Size (85..130, step 5, page 20)
        if ui.is_focused(meter0_eid) {
            let v_next, v_hit = key_step_value(ui, st.volume, 0, 100, 5, 20);
            if v_hit {
                st.volume = v_next;
                st.vol_slide.set(st.volume / 100.0, reduced);
                ui.request_animation_frame();
            }
        }
        if ui.is_focused(meter1_eid) {
            let t_next, t_hit = key_step_value(ui, st.text_size, 85, 130, 5, 20);
            if t_hit {
                let step_i = round(((t_next - 85) as f32) / 5.0) as i64;
                st.text_size = 85 + step_i * 5;
                st.txt_slide.set(step_i / 9.0, reduced);
                ui.request_animation_frame();
            }
        }

        // Meter pointer drag preserving grab offset + 4px threshold + rubber overscroll + 0.29s release
        let mb0 = ui.bounds_of(meter0_eid);
        let mb1 = ui.bounds_of(meter1_eid);
        if mouse_down_ev {
            if mb0.size.width > 4.0 && mb0.contains(kui_ui::point(down_x, down_y)) {
                st.drag_kind = 1;
                st.drag_moved = false;
                st.drag_start_x = down_x;
                st.drag_start_y = down_y;
                st.drag_origin_val = st.volume / 100.0;
                st.vol_held.duration(1.0, 0.16, reduced);
                ui.request_animation_frame();
            } else if mb1.size.width > 4.0 && mb1.contains(kui_ui::point(down_x, down_y)) {
                st.drag_kind = 2;
                st.drag_moved = false;
                st.drag_start_x = down_x;
                st.drag_start_y = down_y;
                st.drag_origin_val = (st.text_size - 85) / 45.0;
                st.txt_held.duration(1.0, 0.16, reduced);
                ui.request_animation_frame();
            }
        }

        if st.drag_kind == 1 && mb0.size.width > 4.0 {
            if ui.mouse_down_left && !mouse_up_ev {
                let dx = ui.mouse_pos.x - st.drag_start_x;
                if abs(dx) >= 4.0 { st.drag_moved = true; }
                if st.drag_moved {
                    let raw = st.drag_origin_val + dx / mb0.size.width;
                    let vis = rubber(raw, 0.0, 1.0, 0.30);
                    st.volume = round(kui_ui::clamp01(raw) * 100.0) as i64;
                    st.vol_slide.reset(vis);
                    ui.request_animation_frame();
                }
            } else {
                if !st.drag_moved && !mouse_cancelled {
                    let frac = kui_ui::clamp01((ui.mouse_pos.x - mb0.origin.x) / mb0.size.width);
                    st.volume = round(frac * 100.0) as i64;
                }
                st.vol_slide.duration(st.volume / 100.0, 0.29, reduced);
                st.vol_held.duration(0.0, 0.24, reduced);
                st.drag_kind = 0;
                ui.request_animation_frame();
            }
        } else if st.drag_kind == 2 && mb1.size.width > 4.0 {
            if ui.mouse_down_left && !mouse_up_ev {
                let dx = ui.mouse_pos.x - st.drag_start_x;
                if abs(dx) >= 4.0 { st.drag_moved = true; }
                if st.drag_moved {
                    let raw = st.drag_origin_val + dx / mb1.size.width;
                    let vis = rubber(raw, 0.0, 1.0, 0.30);
                    let step_i = round(kui_ui::clamp01(raw) * 9.0) as i64;
                    st.text_size = 85 + step_i * 5;
                    st.txt_slide.reset(vis);
                    ui.request_animation_frame();
                }
            } else {
                if !st.drag_moved && !mouse_cancelled {
                    let frac = kui_ui::clamp01((ui.mouse_pos.x - mb1.origin.x) / mb1.size.width);
                    let step_i = round(frac * 9.0) as i64;
                    st.text_size = 85 + step_i * 5;
                }
                st.txt_slide.duration((st.text_size - 85) / 45.0, 0.29, reduced);
                st.txt_held.duration(0.0, 0.24, reduced);
                st.drag_kind = 0;
                ui.request_animation_frame();
            }
        } else {
            // Handle synthetic direct clicks in tests (click_id without MouseDown bounds hit)
            if ui.was_clicked(meter0_eid) && mb0.size.width > 4.0 {
                let frac = kui_ui::clamp01((ui.mouse_pos.x - mb0.origin.x) / mb0.size.width);
                st.volume = round(frac * 100.0) as i64;
                st.vol_slide.duration(frac, 0.29, reduced);
                ui.request_animation_frame();
            }
            if ui.was_clicked(meter1_eid) && mb1.size.width > 4.0 {
                let frac = kui_ui::clamp01((ui.mouse_pos.x - mb1.origin.x) / mb1.size.width);
                let step_i = round(frac * 9.0) as i64;
                st.text_size = 85 + step_i * 5;
                st.txt_slide.duration(step_i / 9.0, 0.29, reduced);
                ui.request_animation_frame();
            }
        }
    }

    // Tile selection slides
    st.tile0_slide.duration(if st.focus_active { 1.0 } else { 0.0 }, 0.22, reduced);
    st.tile1_slide.duration(if st.notifications { 1.0 } else { 0.0 }, 0.22, reduced);
    st.tile2_slide.duration(if st.presenting { 1.0 } else { 0.0 }, 0.22, reduced);

    let rev_raw, rev_act = st.reveal.value(reduced);
    let fade_raw, fade_act = st.fade_slide.value(false);
    let vol_lvl, vol_act = st.vol_slide.value(reduced);
    let txt_lvl, txt_act = st.txt_slide.value(reduced);
    let vol_h, vh_act = st.vol_held.value(reduced);
    let txt_h, th_act = st.txt_held.value(reduced);
    let dial_val, dial_act = st.dial_slide.value(reduced);
    let lens_val, lens_act = st.mode_lens.value(reduced);
    let t0_val, t0_act = st.tile0_slide.value(reduced);
    let t1_val, t1_act = st.tile1_slide.value(reduced);
    let t2_val, t2_act = st.tile2_slide.value(reduced);
    if rev_act || fade_act || vol_act || txt_act || vh_act || th_act || dial_act || lens_act || t0_act || t1_act || t2_act {
        ui.request_animation_frame();
    }

    let show = kui_ui::clamp01(if reduced { fade_raw } else { rev_raw });
    if st.detail == DetailKind.None && show <= 0.001 {
        st.shown = DetailKind.None;
    }

    // Responsive width (narrow breakpoint < 360px; fits cleanly on 320px/390px mobile without overflow)
    let width = min(PANEL_W, max(280.0, ui.viewport_w - 32.0));
    let narrow = width < 360.0;
    let r_tile0 = layout_tile(width, narrow, 0);
    let r_tile1 = layout_tile(width, narrow, 1);
    let r_tile2 = layout_tile(width, narrow, 2);
    let r_meter0 = layout_meter(width, narrow, 0);
    let r_meter1 = layout_meter(width, narrow, 1);
    let main_enabled = st.detail == DetailKind.None;

    // Tile 0: Focus
    let active_mode = get_mode(st, ui, st.focus_mode);
    let focus_title = if st.focus_active { active_mode.label } else { kui::tr(ui, "Focus", "专注") };
    let focus_sub: u8[>..] = if st.focus_active {
        str(kui::tr(ui, "Until", "持续至"), " ", format_end_time(ui, st.focus_minutes))
    } else {
        str(kui::tr(ui, "Off", "关闭"))
    };
    let focus_aria: u8[>..] = str(focus_title, " ", focus_sub);
    let focus_badge = if st.focus_active {
        render_badge(ui, CcMark.GlyphIcon, active_mode.glyph, t0_val, shell_bg, p)
    } else {
        render_badge(ui, CcMark.Headphones, kui::Glyph.Bell, t0_val, shell_bg, p)
    };
    let focus_enabled = main_enabled && !st.disable_focus && n_modes > 0;

    var tile0 = kui_ui::div(ui)
        .absolute()
        .left(r_tile0.x)
        .top(r_tile0.y)
        .w(r_tile0.w)
        .h(r_tile0.h)
        .rounded(radius)
        .bg(tile_bg.blend(selected_bg.opacity(kui_ui::clamp01(t0_val))))
        .child(
            kui_ui::div(ui)
                .id_u64(tile0_eid)
                .role(kgpui::Role.Button)
                .aria_label(focus_aria)
                .aria_toggled(if st.focus_active { kgpui::Toggled.True } else { kgpui::Toggled.False })
                .disabled(!focus_enabled)
                .tab_index(if focus_enabled { 0 } else { -1 })
                .focus_ring(p.focus)
                .absolute()
                .inset_0()
                .px_pad(14.0)
                .pr(38.0)
                .rounded(radius)
                .hover_bg(p.ink.opacity(0.04))
                .flex_row()
                .items_center()
                .gap(12.0)
                .cursor_pointer()
                .child(focus_badge)
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .flex_col()
                        .gap(2.0)
                        .child(kui_ui::text_el(ui, focus_title).text_size(14.0).text_color(p.ink).truncate())
                        .child(kui_ui::text_el(ui, focus_sub).text_size(12.0).text_color(p.secondary).truncate()),
                ),
        );
    if focus_enabled {
        tile0 = tile0.child(
            kui_ui::div(ui)
                .id_u64(chev0_eid)
                .role(kgpui::Role.Button)
                .aria_label(kui::tr(ui, "Focus session settings", "专注会话设置"))
                .expanded(st.detail == DetailKind.Focus)
                .tab_index(0)
                .focus_ring(p.focus)
                .absolute()
                .top(26.0)
                .right(14.0)
                .size(32.0)
                .rounded_full()
                .hover_bg(p.ink.opacity(0.09))
                .flex_row()
                .items_center()
                .justify_center()
                .cursor_pointer()
                .child(render_chevron_right(ui, 14.0, p.secondary)),
        );
    }

    // Tile 1: Notifications
    var on_ch: i64 = 0;
    var ci_cnt: i64 = 0;
    while ci_cnt < n_channels {
        if ci_cnt < 60 && ((st.ch_mask >> ci_cnt) & 1) != 0 { on_ch += 1; }
        ci_cnt += 1;
    }
    let notif_title = kui::tr(ui, "Notifications", "通知");
    let notif_sub: u8[>..] = if st.notifications {
        if zh { str(on_ch, " / ", n_channels, " 个频道") } else { str(on_ch, " of ", n_channels, " channels") }
    } else {
        str(kui::tr(ui, "Paused", "已暂停"))
    };
    let notif_aria: u8[>..] = str(notif_title, " ", notif_sub);

    var tile1 = kui_ui::div(ui)
        .absolute()
        .left(r_tile1.x)
        .top(r_tile1.y)
        .w(r_tile1.w)
        .h(r_tile1.h)
        .rounded(radius)
        .bg(tile_bg.blend(selected_bg.opacity(kui_ui::clamp01(t1_val))))
        .child(
            kui_ui::div(ui)
                .id_u64(tile1_eid)
                .role(kgpui::Role.Button)
                .aria_label(notif_aria)
                .aria_toggled(if st.notifications { kgpui::Toggled.True } else { kgpui::Toggled.False })
                .tab_index(if main_enabled { 0 } else { -1 })
                .focus_ring(p.focus)
                .absolute()
                .inset_0()
                .px_pad(14.0)
                .pt(12.0)
                .rounded(radius)
                .hover_bg(p.ink.opacity(0.04))
                .flex_col()
                .gap(7.0)
                .cursor_pointer()
                .child(render_badge(ui, CcMark.GlyphIcon, kui::Glyph.Bell, t1_val, shell_bg, p))
                .child(
                    kui_ui::div(ui)
                        .flex_col()
                        .gap(2.0)
                        .child(kui_ui::text_el(ui, notif_title).text_size(14.0).text_color(p.ink).truncate())
                        .child(kui_ui::text_el(ui, notif_sub).text_size(12.0).text_color(p.secondary).truncate()),
                ),
        );
    if main_enabled {
        tile1 = tile1.child(
            kui_ui::div(ui)
                .id_u64(chev1_eid)
                .role(kgpui::Role.Button)
                .aria_label(kui::tr(ui, "Notification channels", "通知频道"))
                .expanded(st.detail == DetailKind.Notifications)
                .tab_index(0)
                .focus_ring(p.focus)
                .absolute()
                .top(8.0)
                .right(8.0)
                .size(32.0)
                .rounded_full()
                .hover_bg(p.ink.opacity(0.09))
                .flex_row()
                .items_center()
                .justify_center()
                .cursor_pointer()
                .child(render_chevron_right(ui, 14.0, p.secondary)),
        );
    }

    // Tile 2: Presenting
    let pres_title = kui::tr(ui, "Presenting", "演示");
    let pres_sub = if st.presenting { kui::tr(ui, "Previews hidden", "已隐藏预览") } else { kui::tr(ui, "Off", "关闭") };
    let pres_aria: u8[>..] = str(pres_title, " ", pres_sub);
    let tile2 = kui_ui::div(ui)
        .id_u64(tile2_eid)
        .role(kgpui::Role.Button)
        .aria_label(pres_aria)
        .aria_toggled(if st.presenting { kgpui::Toggled.True } else { kgpui::Toggled.False })
        .tab_index(if main_enabled { 0 } else { -1 })
        .focus_ring(p.focus)
        .absolute()
        .left(r_tile2.x)
        .top(r_tile2.y)
        .w(r_tile2.w)
        .h(r_tile2.h)
        .px_pad(14.0)
        .pt(12.0)
        .rounded(radius)
        .bg(tile_bg.blend(selected_bg.opacity(kui_ui::clamp01(t2_val))))
        .hover_bg(p.ink.opacity(0.04))
        .flex_col()
        .gap(7.0)
        .cursor_pointer()
        .child(render_badge(ui, CcMark.Monitor, kui::Glyph.Monitor, t2_val, shell_bg, p))
        .child(
            kui_ui::div(ui)
                .flex_col()
                .gap(2.0)
                .child(kui_ui::text_el(ui, pres_title).text_size(14.0).text_color(p.ink).truncate())
                .child(kui_ui::text_el(ui, pres_sub).text_size(12.0).text_color(p.secondary).truncate()),
        );

    // Two 28-segment elastic meters (chrome 20 + gap 10 + track 30 = 60)
    let vol_pct = str(st.volume, "%");
    let txt_pct = str(st.text_size, "%");
    let sample_sz = 14.0 * (85.0 + 45.0 * kui_ui::clamp01(txt_lvl)) / 100.0;

    let meter0 = kui_ui::div(ui)
        .absolute()
        .left(r_meter0.x)
        .top(r_meter0.y)
        .w(r_meter0.w)
        .h(r_meter0.h)
        .flex_col()
        .gap(10.0)
        .child(
            kui_ui::div(ui)
                .h(20.0)
                .flex_row()
                .items_center()
                .gap(7.0)
                .child(render_cc_mark(ui, CcMark.Speaker, kui::Glyph.Bell, 16.0, p.secondary))
                .child(kui_ui::text_el(ui, kui::tr(ui, "Alert volume", "提示音量")).text_size(14.0).text_color(p.ink).flex_1().min_w_0().truncate())
                .child(kui_ui::text_el(ui, vol_pct).flex_none().w(39.0).text_right().text_size(12.0).whitespace_nowrap().text_color(p.secondary)),
        )
        .child(
            kui_ui::div(ui)
                .id_u64(meter0_eid)
                .role(kgpui::Role.Slider)
                .aria_label(kui::tr(ui, "Alert volume", "提示音量"))
                .aria_numeric_value(st.volume)
                .aria_min_numeric_value(0.0)
                .aria_max_numeric_value(100.0)
                .aria_numeric_value_step(5.0)
                .aria_value(vol_pct)
                .tab_index(if main_enabled { 0 } else { -1 })
                .focus_ring(p.focus)
                .w(r_meter0.w)
                .h(30.0)
                .cursor_pointer()
                .child(render_meter_canvas(ui, r_meter0.w, 30.0, vol_lvl, if reduced { 0.0 } else { vol_h }, p.ink)),
        );

    let meter1 = kui_ui::div(ui)
        .absolute()
        .left(r_meter1.x)
        .top(r_meter1.y)
        .w(r_meter1.w)
        .h(r_meter1.h)
        .flex_col()
        .gap(10.0)
        .child(
            kui_ui::div(ui)
                .h(20.0)
                .flex_row()
                .items_center()
                .gap(7.0)
                .child(render_cc_mark(ui, CcMark.TypeMark, kui::Glyph.Edit, 16.0, p.secondary))
                .child(kui_ui::text_el(ui, kui::tr(ui, "Text size", "文字大小")).text_size(14.0).text_color(p.ink).flex_1().min_w_0().truncate())
                .child(kui_ui::text_el(ui, "Aa").flex_none().w(27.0).text_right().text_size(sample_sz).line_height(20.0).text_color(p.ink))
                .child(kui_ui::text_el(ui, txt_pct).flex_none().w(39.0).text_right().text_size(12.0).whitespace_nowrap().text_color(p.secondary)),
        )
        .child(
            kui_ui::div(ui)
                .id_u64(meter1_eid)
                .role(kgpui::Role.Slider)
                .aria_label(kui::tr(ui, "Text size", "文字大小"))
                .aria_numeric_value(st.text_size)
                .aria_min_numeric_value(85.0)
                .aria_max_numeric_value(130.0)
                .aria_numeric_value_step(5.0)
                .aria_value(txt_pct)
                .tab_index(if main_enabled { 0 } else { -1 })
                .focus_ring(p.focus)
                .w(r_meter1.w)
                .h(30.0)
                .cursor_pointer()
                .child(render_meter_canvas(ui, r_meter1.w, 30.0, txt_lvl, if reduced { 0.0 } else { txt_h }, p.ink)),
        );

    let main_grid = kui_ui::div(ui)
        .relative()
        .size_full()
        .opacity(max(0.0, 1.0 - 0.82 * show))
        .child(tile0)
        .child(tile1)
        .child(tile2)
        .child(meter0)
        .child(meter1);

    let root_label = if st.label.len > 0 { st.label } else { kui::tr(ui, "Workspace quick settings", "工作区快捷设置") };
    let shell_shadow = kui_ui::box_shadow(kgpui::black().opacity(0.14), kgpui::Point { x: 0.0, y: 9.0 }, 24.0);

    var shell = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(root_label)
        .relative()
        .w(width)
        .h(PANEL_H)
        .rounded(radius)
        .bg(shell_bg)
        .border_1()
        .border_color(p.ink.opacity(0.06))
        .shadow(shell_shadow)
        .overflow_hidden()
        .child(main_grid);

    // Detail surface (Focus or Notifications) morphing from source tile rect to detail rect
    if st.shown != DetailKind.None && (st.detail != DetailKind.None || show > 0.001) {
        let is_focus = st.shown == DetailKind.Focus;
        let det_title = if is_focus { kui::tr(ui, "Focus", "专注") } else { kui::tr(ui, "Notifications", "通知") };
        let target_rect = layout_detail(width);
        let source_rect = if is_focus { r_tile0 } else { r_tile1 };
        let morph_rect = if reduced { target_rect } else { box_mix(source_rect, target_rect, show) };
        let det_w = target_rect.w;
        let content_alpha = if reduced { show } else { kui_ui::ease(kui_ui::clamp01((show - 0.27) / 0.73)) };
        let src_sel = if is_focus { t0_val } else { t1_val };
        let det_bg = tile_bg.blend(selected_bg.opacity(kui_ui::clamp01(src_sel) * (1.0 - show)));

        // Clickable scrim behind the detail dialog
        shell = shell.child(
            kui_ui::div(ui)
                .id_u64(scrim_eid)
                .absolute()
                .inset_0()
                .bg(kgpui::transparent_black()),
        );

        var det_inner = kui_ui::div(ui)
            .size_full()
            .opacity(content_alpha)
            .flex_col()
            .p(14.0)
            .gap(10.0)
            .child(
                kui_ui::div(ui)
                    .h(36.0)
                    .flex_none()
                    .flex_row()
                    .items_center()
                    .gap(10.0)
                    .child(render_badge(
                        ui,
                        if is_focus { CcMark.Headphones } else { CcMark.GlyphIcon },
                        kui::Glyph.Bell,
                        1.0,
                        shell_bg,
                        p,
                    ))
                    .child(kui_ui::text_el(ui, det_title).text_size(14.0).text_color(p.ink).flex_1().min_w_0())
                    .child(
                        kui_ui::div(ui)
                            .id_u64(close_eid)
                            .role(kgpui::Role.Button)
                            .aria_label(kui::tr(ui, "Close", "关闭"))
                            .tab_index(0)
                            .focus_ring(p.focus)
                            .size(32.0)
                            .flex_none()
                            .rounded_full()
                            .bg(shell_bg)
                            .hover_bg(selected_bg)
                            .flex_row()
                            .items_center()
                            .justify_center()
                            .cursor_pointer()
                            .child(kui::glyph_icon(ui, kui::Glyph.Close, 14.0, p.ink)),
                    ),
            );

        if is_focus {
            let cur_draft_mode = get_mode(st, ui, st.draft_mode);
            let seg_inner_w = det_w - 34.0;
            let seg_w = if n_modes > 0 { seg_inner_w / n_modes } else { seg_inner_w };
            var modes_bar = kui_ui::div(ui)
                .role(kgpui::Role.RadioGroup)
                .aria_label(kui::tr(ui, "Focus mode", "专注模式"))
                .relative()
                .w_full()
                .h(36.0)
                .p(3.0)
                .rounded_full()
                .bg(selected_bg.opacity(0.75))
                .flex_row()
                .items_center()
                .child(
                    kui_ui::div(ui)
                        .absolute()
                        .left(3.0 + kui_ui::clampf(lens_val, 0.0, max(0.0, (n_modes - 1) as f32)) * seg_w)
                        .top(3.0)
                        .w(seg_w)
                        .h(30.0)
                        .rounded_full()
                        .bg(lens_bg),
                );
            var mi2: i64 = 0;
            while mi2 < n_modes {
                let m = get_mode(st, ui, mi2);
                let meid = kui_ui::eid_index(kui_ui::eid_child(base, "center-mode"), mi2);
                let chosen = mi2 == st.draft_mode;
                modes_bar = modes_bar.child(
                    kui_ui::div(ui)
                        .id_u64(meid)
                        .role(kgpui::Role.RadioButton)
                        .aria_label(m.label)
                        .checked(chosen)
                        .tab_index(if chosen { 0 } else { -1 })
                        .focus_ring(p.focus)
                        .flex_1()
                        .min_w_0()
                        .h(30.0)
                        .rounded_full()
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .cursor_pointer()
                        .child(
                            kui_ui::text_el(ui, m.label)
                                .text_size(12.0)
                                .whitespace_nowrap()
                                .text_color(if chosen { p.ink } else { p.secondary }),
                        ),
                );
                mi2 += 1;
            }

            let dial_side: f32 = if narrow { 150.0 } else { 164.0 };
            let min_str = str(st.draft_minutes);
            let until_str = str(kui::tr(ui, "Until", "持续至"), " ", format_end_time(ui, st.draft_minutes));
            let dial_val_str = str(st.draft_minutes, " ", kui::tr(ui, "min", "分钟"));
            let dial_el = kui_ui::div(ui)
                .id_u64(dial_eid)
                .role(kgpui::Role.Slider)
                .aria_label(kui::tr(ui, "Session length", "会话时长"))
                .aria_numeric_value(st.draft_minutes)
                .aria_min_numeric_value(5.0)
                .aria_max_numeric_value(120.0)
                .aria_numeric_value_step(5.0)
                .aria_value(dial_val_str)
                .tab_index(0)
                .focus_ring(p.focus)
                .relative()
                .size(dial_side)
                .flex_none()
                .rounded_full()
                .flex_col()
                .items_center()
                .justify_center()
                .cursor_pointer()
                .child(
                    kui_ui::div(ui)
                        .absolute()
                        .inset_0()
                        .child(render_dial_canvas(ui, dial_side, dial_val, tile_bg, p.ink, p.secondary)),
                )
                .child(
                    kui_ui::div(ui)
                        .flex_row()
                        .items_end()
                        .gap(4.0)
                        .child(kui_ui::text_el(ui, min_str).text_size(36.0).line_height(38.0).text_color(p.ink))
                        .child(kui_ui::text_el(ui, kui::tr(ui, "min", "分钟")).text_size(14.0).pb(2.0).text_color(p.secondary)),
                )
                .child(kui_ui::text_el(ui, until_str).text_size(12.0).line_height(18.0).text_color(p.secondary));

            var btns = kui_ui::div(ui).w_full().flex_row().gap(8.0);
            if st.focus_active {
                let end_lbl = kui::tr(ui, "End session", "结束会话");
                btns = btns.child(
                    kui_ui::div(ui)
                        .id_u64(end_eid)
                        .role(kgpui::Role.Button)
                        .aria_label(end_lbl)
                        .tab_index(0)
                        .focus_ring(p.focus)
                        .flex_1()
                        .min_w_0()
                        .h(38.0)
                        .rounded_full()
                        .bg(shell_bg)
                        .hover_bg(selected_bg)
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .cursor_pointer()
                        .child(kui_ui::text_el(ui, end_lbl).text_size(13.5).whitespace_nowrap().text_color(p.ink)),
                );
            }
            let commit_lbl = if st.focus_active {
                kui::tr(ui, "Update session", "更新会话")
            } else {
                kui::tr(ui, "Start session", "开始会话")
            };
            btns = btns.child(
                kui_ui::div(ui)
                    .id_u64(commit_eid)
                    .role(kgpui::Role.Button)
                    .aria_label(commit_lbl)
                    .tab_index(0)
                    .focus_ring(p.focus)
                    .flex_1()
                    .min_w_0()
                    .h(38.0)
                    .rounded_full()
                    .bg(p.ink)
                    .hover_bg(p.secondary)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .cursor_pointer()
                    .child(kui_ui::text_el(ui, commit_lbl).text_size(13.5).whitespace_nowrap().text_color(p.inverse)),
            );

            det_inner = det_inner
                .child(modes_bar)
                .child(
                    kui_ui::text_el(ui, cur_draft_mode.description)
                        .text_size(12.0)
                        .text_center()
                        .text_color(p.secondary),
                )
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .w_full()
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .child(dial_el),
                )
                .child(btns);
        } else {
            // Notifications detail sheet
            let master_sub = if st.notifications {
                kui::tr(ui, "Delivered as they arrive", "收到后立即提醒")
            } else {
                kui::tr(ui, "Paused until you resume", "暂停至手动恢复")
            };
            let master_lbl = kui::tr(ui, "All notifications", "全部通知");
            det_inner = det_inner
                .child(
                    kui_ui::div(ui)
                        .h(46.0)
                        .flex_none()
                        .flex_row()
                        .items_center()
                        .gap(8.0)
                        .child(
                            kui_ui::div(ui)
                                .flex_1()
                                .min_w_0()
                                .flex_col()
                                .gap(1.0)
                                .child(kui_ui::text_el(ui, master_lbl).text_size(14.0).line_height(18.0).text_color(p.ink).truncate())
                                .child(kui_ui::text_el(ui, master_sub).text_size(12.0).line_height(16.0).text_color(p.secondary).truncate()),
                        )
                        .child(render_switch(ui, sw_all_eid, master_lbl, st.notifications, selected_bg, p, reduced)),
                )
                .child(kui_ui::div(ui).w_full().h(1.0).flex_none().bg(p.ink.opacity(0.045)));

            var ch_col = kui_ui::div(ui)
                .id_u64(kui_ui::eid_child(base, "center-channel-list"))
                .flex_1()
                .min_h(0.0)
                .w_full()
                .overflow_y_scroll()
                .flex_col();
            var ci2: i64 = 0;
            while ci2 < n_channels {
                let ch = get_channel(st, ui, ci2);
                let ceid = kui_ui::eid_index(kui_ui::eid_child(base, "sw-ch"), ci2);
                let on = ci2 < 60 && ((st.ch_mask >> ci2) & 1) != 0;
                ch_col = ch_col.child(
                    kui_ui::div(ui)
                        .h(50.0)
                        .flex_none()
                        .flex_row()
                        .items_center()
                        .gap(8.0)
                        .child(
                            kui_ui::div(ui)
                                .flex_1()
                                .min_w_0()
                                .flex_col()
                                .gap(1.0)
                                .child(kui_ui::text_el(ui, ch.label).text_size(14.0).line_height(18.0).text_color(p.ink).truncate())
                                .child(kui_ui::text_el(ui, ch.description).text_size(12.0).line_height(16.0).text_color(p.secondary).truncate()),
                        )
                        .child(render_switch(ui, ceid, ch.label, on, selected_bg, p, reduced)),
                );
                ci2 += 1;
            }

            det_inner = det_inner.child(ch_col);

            // Allowed people footer (omitted when custom people is explicitly empty)
            let p_count: i64 = if st.use_custom_people { st.custom_people.len } else { 3 };
            if p_count > 0 {
                let av_a: u32[3] = [0xd539a3, 0x665bf4, 0x8ad2d1];
                let av_b: u32[3] = [0xb9dc6c, 0x7ccaf3, 0xe2ec83];
                let def_names: (const u8[:])[3] = ["Emily", "Tyler", "Ryan"];
                var av_row = kui_ui::div(ui).flex_none().flex_row().items_center();
                var names_buf: u8[>..] = [];
                let shown_p = min(3, p_count);
                var pi: i64 = 0;
                while pi < shown_p {
                    let ca = if st.use_custom_people { st.custom_people[pi].color_a } else { av_a[pi] };
                    let cb = if st.use_custom_people { st.custom_people[pi].color_b } else { av_b[pi] };
                    let pname = if st.use_custom_people { st.custom_people[pi].name } else { def_names[pi] };
                    if pi > 0 { names_buf.append(", "); }
                    names_buf.append(pname);
                    var dot = kui_ui::div(ui)
                        .size(27.0)
                        .flex_none()
                        .rounded_full()
                        .border_1()
                        .border_color(tile_bg)
                        .bg_gradient(kui_ui::rgb(ca), kui_ui::rgb(cb), 0.8);
                    if pi > 0 { dot = dot.ml(-6.0); }
                    av_row = av_row.child(dot);
                    pi += 1;
                }
                if p_count > 3 {
                    format(names_buf, " +", p_count - 3);
                }
                let people_lbl: u8[>..] = if zh {
                    str(names_buf, " 可在专注期间联系你")
                } else {
                    str(names_buf, " can reach you during focus")
                };
                det_inner = det_inner.child(
                    kui_ui::div(ui)
                        .pt(8.0)
                        .flex_none()
                        .border_t_1()
                        .border_color(p.ink.opacity(0.045))
                        .flex_row()
                        .items_center()
                        .gap(9.0)
                        .child(av_row)
                        .child(
                            kui_ui::text_el(ui, people_lbl)
                                .flex_1()
                                .min_w_0()
                                .text_size(12.0)
                                .line_height(16.0)
                                .text_color(p.secondary),
                        ),
                );
            }
        }

        let det_box = kui_ui::div(ui)
            .id_u64(kui_ui::eid_child(base, "center-detail"))
            .role(kgpui::Role.Dialog)
            .aria_label(det_title)
            .absolute()
            .left(morph_rect.x)
            .top(morph_rect.y)
            .w(morph_rect.w)
            .h(morph_rect.h)
            .rounded(radius)
            .bg(det_bg)
            .overflow_hidden()
            .child(det_inner);

        shell = shell.child(det_box);
    }

    shell
}

fn detail_to_i64(d: DetailKind) -> i64 {
    match d {
        None => 0,
        Focus => 1,
        Notifications => 2,
    }
}

fn detail_from_i64(v: i64) -> DetailKind {
    if v == 1 { return DetailKind.Focus; }
    if v == 2 { return DetailKind.Notifications; }
    DetailKind.None
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("demo:control_center");
    let sid2 = kui_ui::eid_hash("demo:control_center:slides");
    let sid3 = kui_ui::eid_hash("demo:control_center:dial");
    let sid4 = kui_ui::eid_hash("demo:control_center:tiles");
    let sid5 = kui_ui::eid_hash("demo:control_center:drag");
    var st = new("workspace-quick-settings");
    {
        let r .= ui.state_of(sid);
        if r.initialized {
            let v = r.int_val;
            st.focus_active = (v & 1) != 0;
            st.focus_mode = (v >> 1) & 3;
            st.focus_minutes = (v >> 3) & 255;
            st.draft_mode = (v >> 11) & 3;
            st.draft_minutes = (v >> 13) & 255;
            st.notifications = ((v >> 21) & 1) != 0;
            st.ch_mask = (v >> 22) & 7;
            st.presenting = ((v >> 25) & 1) != 0;
            st.volume = (v >> 26) & 127;
            st.text_size = 85 + (((v >> 33) & 15) * 5);
            st.detail = detail_from_i64((v >> 37) & 3);
            st.shown = detail_from_i64((v >> 39) & 3);
            st.reveal = r.primary_slide;
            st.fade_slide = r.secondary_slide;
            st.session_expires_at = r.clock.start_secs;
        }
    }
    {
        let r2 .= ui.state_of(sid2);
        if r2.initialized {
            st.vol_slide = r2.primary_slide;
            st.txt_slide = r2.secondary_slide;
            st.vol_held = r2.hover_slide;
            st.txt_held = r2.press_slide;
        }
    }
    {
        let r3 .= ui.state_of(sid3);
        if r3.initialized {
            st.dial_slide = r3.primary_slide;
            st.mode_lens = r3.secondary_slide;
            st.dial_prev_angle = r3.float_val;
            st.dial_raw_minutes = r3.float_val2;
            st.dial_initial_minutes = r3.int_val;
        }
    }
    {
        let r4 .= ui.state_of(sid4);
        if r4.initialized {
            st.tile0_slide = r4.primary_slide;
            st.tile1_slide = r4.secondary_slide;
            st.tile2_slide = r4.hover_slide;
        }
    }
    {
        let r5 .= ui.state_of(sid5);
        if r5.initialized {
            st.drag_kind = r5.int_val;
            st.drag_moved = r5.bool_val;
            st.drag_start_x = r5.float_val;
            st.drag_start_y = r5.float_val2;
            st.drag_origin_val = r5.scroll_x;
        }
    }
    let el = st.render(ui);
    {
        let r .= ui.state_of(sid);
        r.initialized = true;
        let txt_step = ((st.text_size - 85) / 5) & 15;
        r.int_val = (if st.focus_active { 1 } else { 0 })
            | ((st.focus_mode & 3) << 1)
            | ((st.focus_minutes & 255) << 3)
            | ((st.draft_mode & 3) << 11)
            | ((st.draft_minutes & 255) << 13)
            | (if st.notifications { 1 << 21 } else { 0 })
            | ((st.ch_mask & 7) << 22)
            | (if st.presenting { 1 << 25 } else { 0 })
            | ((st.volume & 127) << 26)
            | (txt_step << 33)
            | ((detail_to_i64(st.detail) & 3) << 37)
            | ((detail_to_i64(st.shown) & 3) << 39);
        r.primary_slide = st.reveal;
        r.secondary_slide = st.fade_slide;
        r.clock.start_secs = st.session_expires_at;
    }
    {
        let r2 .= ui.state_of(sid2);
        r2.initialized = true;
        r2.primary_slide = st.vol_slide;
        r2.secondary_slide = st.txt_slide;
        r2.hover_slide = st.vol_held;
        r2.press_slide = st.txt_held;
    }
    {
        let r3 .= ui.state_of(sid3);
        r3.initialized = true;
        r3.primary_slide = st.dial_slide;
        r3.secondary_slide = st.mode_lens;
        r3.float_val = st.dial_prev_angle;
        r3.float_val2 = st.dial_raw_minutes;
        r3.int_val = st.dial_initial_minutes;
    }
    {
        let r4 .= ui.state_of(sid4);
        r4.initialized = true;
        r4.primary_slide = st.tile0_slide;
        r4.secondary_slide = st.tile1_slide;
        r4.hover_slide = st.tile2_slide;
    }
    {
        let r5 .= ui.state_of(sid5);
        r5.initialized = true;
        r5.int_val = st.drag_kind;
        r5.bool_val = st.drag_moved;
        r5.float_val = st.drag_start_x;
        r5.float_val2 = st.drag_start_y;
        r5.scroll_x = st.drag_origin_val;
    }
    el
}
