// LiquidTabBar — Section tabs with an underdamped bounce morph lens, magnetic hover lean,
// filled/inverted active marks, rolling badge, and three label display modes.
// Exact 1:1 pure-K source-to-source port of KUI registry/src/components/liquid_tab_bar.rs
// and apps/story/src/extra_story/liquid_tabs.rs.

namespace kui_liquid_tab_bar;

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
import engine.text;
import foundation.theme;
import primitives.control;
import primitives.direct_touch;
import primitives.family;
import primitives.glyph;
import primitives.presentation;

let SLOT: f32 = 44.0;
let HEIGHT: f32 = 48.0;
let INSET: f32 = 4.0;
let GAP_PX: f32 = 2.0;
let TITLE_X: f32 = 40.0;
let LABEL_GAP: f32 = 10.0;
let MORPH_SECONDS: f32 = 0.42;
let BOUNCE: f32 = 0.16;
let DRAG_LOCK: f32 = 4.0;
let FLICK_SPEED: f32 = 360.0;

enum LiquidTabLabels {
    Active,
    Always,
    None,
}

enum LiquidTabIcon {
    Home,
    Bookmark,
    Inbox,
    Profile,
    Glyph,
}

struct LiquidTabItem {
    value: const u8[:],
    label: const u8[:],
    icon: LiquidTabIcon,
    glyph: kui::Glyph = kui::Glyph.Folder,
    badge: i64 = 0,
    badge_label: const u8[:] = "",
}

struct LiquidTabChanged {
    value: u8[..32] = [],
}

struct Span {
    left: f32 = 0.0,
    width: f32 = 44.0,
}

enum GestureAxis {
    Pending,
    Horizontal,
    Vertical,
}

struct Ink {
    track: kgpui::Hsla,
    rim: kgpui::Hsla,
    idle: kgpui::Hsla,
    lens: kgpui::Hsla,
    active: kgpui::Hsla,
    badge: kgpui::Hsla,
    focus: kgpui::Hsla,
}

struct LiquidTabBar {
    id_str: const u8[:] = "liquid-tabs",
    label: const u8[:] = "",
    value: u8[..32] = [],
    controlled: bool = false,
    labels: LiquidTabLabels = LiquidTabLabels.Active,
    roving: i64 = 0,
    // Drag / flick gesture state
    dragging: bool = false,
    axis: GestureAxis = GestureAxis.Pending,
    drag_start_x: f32 = 0.0,
    drag_start_y: f32 = 0.0,
    drag_lens_start: f32 = 0.0,
    drag_lens_x: f32 = 0.0,
    drag_consumed: bool = false,
    vel: kui::VelocityTracker = kui::VelocityTracker {},
    // Controlled events & diagnostics
    last_changed: u8[..32] = [],
    change_count: i64 = 0,
    lens_cx: f32 = 26.0,
    badge_rolls: kui::RollingNumber[8] = [kui::RollingNumber {}; 8],
    badge_init: bool[8] = [false, false, false, false, false, false, false, false],
}

fn s32(dst: u8[..32]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 32); while i < n { dst.push(s[i]); i += 1; } }

fn is_reduced(ui: const kui_ui::Ui&) -> bool {
    kui::disabled_motion() || ui.reduced_motion
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn liquid_tab_id(bar: const LiquidTabBar&, value: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(bar.id_str), str("tab-", value))
}

fn liquid_panel_id(bar: const LiquidTabBar&, value: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(bar.id_str), str("panel-", value))
}

fn set_value(bar: LiquidTabBar&, val: const u8[:]) {
    s32(bar.value, val);
}

fn set_labels(bar: LiquidTabBar&, labels: LiquidTabLabels) {
    bar.labels = labels;
}

fn liquid_tab_item(value: const u8[:], label: const u8[:], icon: LiquidTabIcon, badge: i64 = 0, badge_label: const u8[:] = "", g: kui::Glyph = kui::Glyph.Folder) -> LiquidTabItem {
    LiquidTabItem { value: value, label: label, icon: icon, glyph: g, badge: badge, badge_label: badge_label }
}

fn count_digits(n: i64) -> i64 {
    if n <= 0 { return 0; }
    var v = n;
    var d: i64 = 0;
    while v > 0 { d += 1; v = v / 10; }
    d
}

fn rubber_band(x: f32, lo: f32, hi: f32) -> f32 {
    if x < lo {
        let d = lo - x;
        return lo - d / (3.0 + d / 15.0);
    }
    if x > hi {
        let d = x - hi;
        return hi + d / (3.0 + d / 15.0);
    }
    x
}

fn morph_sample(from_v: f32, to_v: f32, speed: f32, age: f32, rm: bool) -> f32, f32, bool {
    if age >= MORPH_SECONDS || rm {
        return to_v, 0.0, false;
    }
    let ratio: f32 = 1.0 - BOUNCE;
    let sine = sqrt(1.0 - ratio * ratio);
    let decay = log(ratio / (0.001 * sine)) / MORPH_SECONDS;
    let freq = decay * sine / ratio;
    let offset = from_v - to_v;
    let b = (speed + decay * offset) / freq;
    let ang = freq * age;
    let s = sin(ang);
    let c = cos(ang);
    let wave = offset * c + b * s;
    let env = exp(-decay * age);
    let val = to_v + env * wave;
    let vel = env * (freq * (b * c - offset * s) - decay * wave);
    return val, vel, true;
}

// Drive a Morph persisted in RetainedState (primary_slide.inner.from = from, primary_slide.to = to, primary_slide.inner.velocity = speed, clock = start)
fn step_morph(ui: kui_ui::Ui&, eid: u64, target: f32, rm: bool) -> f32, bool {
    let st .= ui.state_of(eid);
    if !st.initialized {
        st.initialized = true;
        st.primary_slide.inner.from = target;
        st.primary_slide.to = target;
        st.primary_slide.inner.velocity = 0.0;
        st.clock.stop();
        return target, false;
    }
    let age = st.clock.age(rm);
    let cur, spd, _ = morph_sample(st.primary_slide.inner.from, st.primary_slide.to, st.primary_slide.inner.velocity, age, rm);
    if abs(target - st.primary_slide.to) > 0.001 {
        if rm {
            st.primary_slide.inner.from = target;
            st.primary_slide.to = target;
            st.primary_slide.inner.velocity = 0.0;
            st.clock.stop();
            return target, false;
        }
        st.primary_slide.inner.from = cur;
        st.primary_slide.to = target;
        st.primary_slide.inner.velocity = spd;
        st.clock.restart(rm);
        return cur, true;
    }
    let v, _, moving = morph_sample(st.primary_slide.inner.from, st.primary_slide.to, st.primary_slide.inner.velocity, age, rm);
    return v, moving;
}

fn ink_new() -> Ink {
    let dark = kui::theme_global().mode == kui::ThemeMode.Dark;
    if dark {
        return Ink {
            track: kui_ui::rgb(0x242424),
            rim: kui_ui::rgb(0x222222),
            idle: kui_ui::rgb(0xb5b5b5),
            lens: kui_ui::rgb(0xf2f2f2),
            active: kui_ui::rgb(0x141414),
            badge: kui_ui::rgb(0xf2f2f2),
            focus: kui_ui::rgb(0xe1e1e1).opacity(0.72),
        };
    }
    Ink {
        track: kui_ui::rgb(0xf8f8f8),
        rim: kui_ui::rgb(0xf3f3f3),
        idle: kui_ui::rgb(0x575757),
        lens: kui_ui::rgb(0x0b0b0b),
        active: kui_ui::rgb(0xffffff),
        badge: kui_ui::rgb(0x0b0b0b),
        focus: kui_ui::rgb(0x1f1f1f).opacity(0.72),
    }
}

fn badge_width(digits: i64) -> f32 {
    10.0 + 7.0 * digits
}

fn caption_clearance(digits: i64) -> f32 {
    if digits <= 0 { return 0.0; }
    25.0 + badge_width(digits) + 4.0 - TITLE_X
}

// Exact vector marks matching upstream liquid_tab_bar.rs `paint_mark` (both outline & filled active!)
fn render_liquid_mark(ui: kui_ui::Ui&, icon: LiquidTabIcon, color: kgpui::Hsla, filled: bool, g: kui::Glyph = kui::Glyph.Folder) -> kui_ui::El {
    if icon == LiquidTabIcon.Glyph {
        return kui::glyph_icon(ui, g, 20.0, color);
    }
    let sc: f32 = 20.0 / 24.0;
    let sw: f32 = 1.75 * sc;
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };

    match icon {
        Home => {
            pb.move_to(kui_ui::point(3.0 * sc, 10.0 * sc));
            pb.line_to(kui_ui::point(10.7 * sc, 2.9 * sc));
            pb.quad_to(kui_ui::point(12.0 * sc, 1.7 * sc), kui_ui::point(13.3 * sc, 2.9 * sc));
            pb.line_to(kui_ui::point(21.0 * sc, 10.0 * sc));
            pb.line_to(kui_ui::point(21.0 * sc, 19.0 * sc));
            pb.quad_to(kui_ui::point(21.0 * sc, 21.0 * sc), kui_ui::point(19.0 * sc, 21.0 * sc));
            pb.line_to(kui_ui::point(5.0 * sc, 21.0 * sc));
            pb.quad_to(kui_ui::point(3.0 * sc, 21.0 * sc), kui_ui::point(3.0 * sc, 19.0 * sc));
            pb.close();
            if filled { pb.fill_into(dl, color); }
            pb.stroke_into(dl, sw, color, true);
            if !filled {
                pb.reset();
                pb.move_to(kui_ui::point(9.0 * sc, 21.0 * sc));
                pb.line_to(kui_ui::point(9.0 * sc, 13.0 * sc));
                pb.quad_to(kui_ui::point(9.0 * sc, 12.0 * sc), kui_ui::point(10.0 * sc, 12.0 * sc));
                pb.line_to(kui_ui::point(14.0 * sc, 12.0 * sc));
                pb.quad_to(kui_ui::point(15.0 * sc, 12.0 * sc), kui_ui::point(15.0 * sc, 13.0 * sc));
                pb.line_to(kui_ui::point(15.0 * sc, 21.0 * sc));
                pb.stroke_into(dl, sw, color, true);
            }
        },
        Bookmark => {
            pb.move_to(kui_ui::point(5.0 * sc, 5.0 * sc));
            pb.quad_to(kui_ui::point(5.0 * sc, 3.0 * sc), kui_ui::point(7.0 * sc, 3.0 * sc));
            pb.line_to(kui_ui::point(17.0 * sc, 3.0 * sc));
            pb.quad_to(kui_ui::point(19.0 * sc, 3.0 * sc), kui_ui::point(19.0 * sc, 5.0 * sc));
            pb.line_to(kui_ui::point(19.0 * sc, 19.8 * sc));
            pb.quad_to(kui_ui::point(19.0 * sc, 21.4 * sc), kui_ui::point(17.5 * sc, 20.7 * sc));
            pb.line_to(kui_ui::point(12.0 * sc, 17.6 * sc));
            pb.line_to(kui_ui::point(6.5 * sc, 20.7 * sc));
            pb.quad_to(kui_ui::point(5.0 * sc, 21.4 * sc), kui_ui::point(5.0 * sc, 19.8 * sc));
            pb.close();
            if filled { pb.fill_into(dl, color); }
            pb.stroke_into(dl, sw, color, true);
        },
        Inbox => {
            pb.move_to(kui_ui::point(4.1 * sc, 17.0 * sc));
            pb.cubic_to(kui_ui::point(1.8 * sc, 13.8 * sc), kui_ui::point(1.6 * sc, 9.2 * sc), kui_ui::point(4.0 * sc, 6.0 * sc));
            pb.cubic_to(kui_ui::point(9.9 * sc, -2.5 * sc), kui_ui::point(22.2 * sc, 2.7 * sc), kui_ui::point(21.9 * sc, 11.9 * sc));
            pb.cubic_to(kui_ui::point(22.1 * sc, 19.8 * sc), kui_ui::point(14.8 * sc, 24.4 * sc), kui_ui::point(7.4 * sc, 21.0 * sc));
            pb.line_to(kui_ui::point(3.0 * sc, 22.0 * sc));
            pb.quad_to(kui_ui::point(1.8 * sc, 22.2 * sc), kui_ui::point(2.2 * sc, 20.8 * sc));
            pb.close();
            if filled { pb.fill_into(dl, color); }
            pb.stroke_into(dl, sw, color, true);
        },
        Profile => {
            pb.add_circle(12.0 * sc, 7.0 * sc, 4.0 * sc, 22);
            if filled { pb.fill_into(dl, color); }
            pb.stroke_into(dl, sw, color, true);
            pb.reset();
            pb.move_to(kui_ui::point(5.0 * sc, 21.0 * sc));
            pb.line_to(kui_ui::point(5.0 * sc, 19.0 * sc));
            pb.quad_to(kui_ui::point(5.0 * sc, 15.0 * sc), kui_ui::point(9.0 * sc, 15.0 * sc));
            pb.line_to(kui_ui::point(15.0 * sc, 15.0 * sc));
            pb.quad_to(kui_ui::point(19.0 * sc, 15.0 * sc), kui_ui::point(19.0 * sc, 19.0 * sc));
            pb.line_to(kui_ui::point(19.0 * sc, 21.0 * sc));
            if filled {
                pb.close();
                pb.fill_into(dl, color);
            }
            pb.stroke_into(dl, sw, color, true);
        },
        _ => {},
    }
    kui_ui::canvas_el(ui, 20.0, 20.0, dl.vertices)
}

fn request_tab(bar: LiquidTabBar&, val: const u8[:]) -> bool {
    s32(bar.last_changed, val);
    bar.change_count += 1;
    if !bar.controlled {
        s32(bar.value, val);
    }
    true
}

fn render_bar(
    bar: LiquidTabBar&,
    ui: kui_ui::Ui&,
    tabs: const LiquidTabItem[:],
) -> kui_ui::El, bool {
    let ink = ink_new();
    let rm = is_reduced(ui);
    let rtl = ui.rtl || kui::ui_direction() == kui::UiDirection.Rtl;
    let base = kui_ui::eid_hash(bar.id_str);
    let lens_cx_eid = kui_ui::eid_child(base, "lens-cx");
    let lens_w_eid = kui_ui::eid_child(base, "lens-w");
    let lift_eid = kui_ui::eid_child(base, "drag-lift");
    var changed = false;

    if tabs.len == 0 {
        return kui_ui::div(ui).id_u64(base), false;
    }

    var sel_idx: i64 = 0;
    var i: i64 = 0;
    while i < tabs.len {
        if tabs[i].value == bar.value { sel_idx = i; }
        i += 1;
    }

    // Compute per-slot morphing caption widths (keyed by tab value!)
    var target_widths: f32[>..] = [];
    var widths: f32[>..] = [];
    var anim_active = false;
    i = 0;
    while i < tabs.len {
        let is_open = bar.labels == LiquidTabLabels.Always || (bar.labels == LiquidTabLabels.Active && sel_idx == i);
        let digits = count_digits(tabs[i].badge);
        let extra: f32 = if is_open {
            let cw = ceil(kui_ui::measure_text_width(tabs[i].label, 14.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Medium));
            cw + caption_clearance(digits) + LABEL_GAP
        } else {
            0.0
        };
        target_widths.push(SLOT + extra);
        let wid = kui_ui::eid_child(base, str("cw-", tabs[i].value));
        let cur_extra, moving = step_morph(ui, wid, extra, rm);
        if moving { anim_active = true; }
        widths.push(SLOT + max(0.0, cur_extra));
        i += 1;
    }

    // Layout live spans & target spans
    var spans: Span[>..] = [];
    var end_x: f32 = INSET;
    i = 0;
    while i < tabs.len {
        spans.push(Span { left: end_x, width: widths[i] });
        end_x += widths[i] + GAP_PX;
        i += 1;
    }
    let full_w = max(INSET * 2.0, end_x - GAP_PX + INSET);

    var targets: Span[>..] = [];
    var tend_x: f32 = INSET;
    i = 0;
    while i < tabs.len {
        targets.push(Span { left: tend_x, width: target_widths[i] });
        tend_x += target_widths[i] + GAP_PX;
        i += 1;
    }

    // Handle drag & flick gesture on bar
    let bar_b = ui.bounds_of(base);
    let min_cx = spans[0].left + spans[0].width * 0.5;
    let max_cx = spans[tabs.len - 1].left + spans[tabs.len - 1].width * 0.5;
    var ev_i: i64 = 0;
    while ev_i < ui.events.len {
        let ev = ui.events[ev_i];
        if ev.kind == kui_ui::UiEventKind.MouseDown && ev.button == 1 && bar_b.size.width > 0.0 && bar_b.contains(kui_ui::point(ev.x, ev.y)) {
            bar.dragging = true;
            bar.axis = GestureAxis.Pending;
            bar.drag_start_x = ev.x;
            bar.drag_start_y = ev.y;
            bar.drag_lens_start = bar.lens_cx;
            bar.drag_lens_x = bar.lens_cx;
            bar.drag_consumed = false;
            kui::begin_drag(bar.vel, ev.x);
        } else if ev.kind == kui_ui::UiEventKind.MouseMove && bar.dragging {
            let dx = ev.x - bar.drag_start_x;
            let dy = ev.y - bar.drag_start_y;
            if bar.axis == GestureAxis.Pending {
                if abs(dy) >= DRAG_LOCK && abs(dy) > abs(dx) {
                    bar.axis = GestureAxis.Vertical;
                    bar.dragging = false;
                } else if abs(dx) >= DRAG_LOCK {
                    bar.axis = GestureAxis.Horizontal;
                }
            }
            if bar.axis == GestureAxis.Horizontal {
                kui::update_drag(bar.vel, ev.x);
                bar.drag_lens_x = rubber_band(bar.drag_lens_start + dx, min_cx, max_cx);
            }
        } else if ev.kind == kui_ui::UiEventKind.MouseUp && bar.dragging {
            let was_h = bar.axis == GestureAxis.Horizontal;
            let cancelled = ev.cancelled;
            let vx = kui_ui::clampf(kui::end_drag(bar.vel), -2200.0, 2200.0);
            bar.dragging = false;
            bar.axis = GestureAxis.Pending;
            if was_h && !cancelled {
                bar.drag_consumed = true;
                let proj = bar.drag_lens_x + vx * 0.14;
                var best_idx = sel_idx;
                var best_d: f32 = 999999.0;
                var ti: i64 = 0;
                while ti < tabs.len {
                    let cx = spans[ti].left + spans[ti].width * 0.5;
                    let d = abs(proj - cx);
                    if d < best_d { best_d = d; best_idx = ti; }
                    ti += 1;
                }
                if best_idx == sel_idx && abs(vx) >= FLICK_SPEED {
                    if vx > 0.0 && sel_idx + 1 < tabs.len { best_idx = sel_idx + 1; }
                    else if vx < 0.0 && sel_idx > 0 { best_idx = sel_idx - 1; }
                }
                if best_idx != sel_idx {
                    bar.roving = best_idx;
                    if request_tab(bar, tabs[best_idx].value) {
                        changed = true;
                        if !bar.controlled { sel_idx = best_idx; }
                    }
                }
            }
        }
        ev_i += 1;
    }
    if bar.dragging && ui.key_pressed_named("Escape") {
        bar.dragging = false;
        bar.axis = GestureAxis.Pending;
        bar.drag_consumed = true;
    }

    // Handle tab clicks & keyboard Left/Right/Home/End/Return/Space (moves focus + RTL-aware!)
    let key_next = if rtl { "Left" } else { "Right" };
    let key_prev = if rtl { "Right" } else { "Left" };
    var hovered_idx: i64 = -1;
    i = 0;
    while i < tabs.len {
        let tid = kui_ui::eid_child(base, str("tab-", tabs[i].value));
        if ui.is_hovered(tid) { hovered_idx = i; }
        if ui.was_clicked(tid) && !bar.drag_consumed {
            bar.roving = i;
            if sel_idx != i {
                if request_tab(bar, tabs[i].value) {
                    changed = true;
                    if !bar.controlled { sel_idx = i; }
                }
            }
            ui.set_focus(tid, false);
        }
        if ui.is_focused(tid) && tabs.len > 1 {
            var next_i: i64 = -1;
            if ui.key_pressed_named(key_next) { next_i = (i + 1) % tabs.len; }
            else if ui.key_pressed_named(key_prev) { next_i = (i + tabs.len - 1) % tabs.len; }
            else if ui.key_pressed_named("Home") { next_i = 0; }
            else if ui.key_pressed_named("End") { next_i = tabs.len - 1; }
            else if ui.key_pressed_named("Return") || ui.key_pressed_named("Space") { next_i = i; }
            if next_i >= 0 {
                bar.roving = next_i;
                let new_tid = kui_ui::eid_child(base, str("tab-", tabs[next_i].value));
                ui.set_focus(new_tid, true);
                if next_i != sel_idx {
                    if request_tab(bar, tabs[next_i].value) {
                        changed = true;
                        if !bar.controlled { sel_idx = next_i; }
                    }
                }
                break;
            }
        }
        i += 1;
    }
    bar.drag_consumed = false;

    // Magnetic hover lean (±3px toward hovered neighbor) + underdamped lens Morph
    let tgt = targets[sel_idx];
    let tgt_cx = tgt.left + tgt.width * 0.5;
    var lean: f32 = 0.0;
    if hovered_idx >= 0 && hovered_idx != sel_idx && !rm && !bar.dragging {
        let h_cx = targets[hovered_idx].left + targets[hovered_idx].width * 0.5;
        lean = if h_cx > tgt_cx { 3.0 } else { -3.0 };
    }
    let is_h_drag = bar.dragging && bar.axis == GestureAxis.Horizontal;
    let lens_cx_raw, m_cx = step_morph(ui, lens_cx_eid, if is_h_drag { bar.drag_lens_x } else { tgt_cx + lean }, rm || is_h_drag);
    let lens_cx = if is_h_drag { bar.drag_lens_x } else { lens_cx_raw };
    bar.lens_cx = lens_cx;
    let lens_w_raw, m_w = step_morph(ui, lens_w_eid, tgt.width, rm);
    let lift_val, m_lift = step_morph(ui, lift_eid, if is_h_drag { 1.0 } else { 0.0 }, rm);
    if m_cx || m_w || m_lift { anim_active = true; }
    let lens_w = max(SLOT - 2.0, lens_w_raw);
    let drag_lift = kui_ui::clamp01(lift_val);
    let lens_h = 40.0 - 2.5 * drag_lift;
    let lens_top = INSET + (40.0 - lens_h) * 0.5;

    if anim_active { ui.request_animation_frame(); }

    let lens_left = lens_cx - lens_w * 0.5;

    // Build base idle slot layer AND scissored inverted layer inside moving lens capsule!
    var base_layer = kui_ui::div(ui).relative().w(full_w).h(HEIGHT).flex_none();
    var lens_inner = kui_ui::div(ui).absolute().left(-lens_left).top(-lens_top).w(full_w).h(HEIGHT);

    i = 0;
    while i < tabs.len {
        let item = tabs[i];
        let sp = spans[i];
        let is_sel = sel_idx == i;
        let tid = kui_ui::eid_child(base, str("tab-", item.value));
        let digits = count_digits(item.badge);
        let clearance = caption_clearance(digits);
        let show_caption = bar.labels == LiquidTabLabels.Always || (bar.labels == LiquidTabLabels.Active && is_sel);
        let room = sp.width - (TITLE_X + clearance) - 4.0;
        let arrived = abs(lens_cx - (sp.left + sp.width * 0.5)) <= 5.0 || bar.labels == LiquidTabLabels.Always || rm;
        let cap_alpha = if show_caption && room > 6.0 { kui_ui::clamp01(room / 24.0) * (if arrived { 1.0 } else { 0.45 }) } else { 0.0 };

        var aria_name: u8[>..] = [];
        aria_name.append(item.label);
        if item.badge > 0 {
            aria_name.append(", ");
            if item.badge_label.len > 0 { aria_name.append(item.badge_label); }
            else { aria_name.append(str(item.badge, " ", kui::tr(ui, "notifications", "条通知"))); }
        }

        // Update rolling badge digit wheel
        if i < 8 && item.badge > 0 {
            if !bar.badge_init[i] {
                bar.badge_rolls[i] = kui::rolling_number_new(item.badge, false);
                bar.badge_init[i] = true;
            }
            bar.badge_rolls[i].update(item.badge, rm);
        }

        // Base idle slot (interactive target)
        var slot_el = kui_ui::div(ui)
            .id_u64(tid)
            .role(kgpui::Role.Tab)
            .aria_label(aria_name)
            .selected(is_sel)
            .tab_index(if bar.roving == i { 0 } else { -1 })
            .absolute().left(sp.left).top(INSET).w(sp.width).h(40.0)
            .rounded_full().overflow_hidden().cursor_pointer().focus_ring(ink.focus)
            .child(
                kui_ui::div(ui).absolute().left(12.0).top(10.0).size(20.0)
                    .child(render_liquid_mark(ui, item.icon, ink.idle, false, item.glyph))
            );
        if item.badge > 0 {
            let bw = badge_width(digits);
            let b_el = if i < 8 { bar.badge_rolls[i].render(ui, 11.0, ink.active).font_medium() }
                else { kui_ui::text_el(ui, str(item.badge)).text_size(11.0).font_medium().text_color(ink.active).whitespace_nowrap() };
            slot_el = slot_el.child(
                kui_ui::div(ui).absolute().left(23.0).top(3.0).w(bw + 4.0).h(20.0).rounded_full().bg(ink.track)
                    .flex_row().items_center().justify_center()
                    .child(kui_ui::div(ui).w(bw).h(16.0).rounded_full().bg(ink.badge).flex_row().items_center().justify_center().child(b_el))
            );
        }
        if cap_alpha > 0.01 {
            slot_el = slot_el.child(
                kui_ui::div(ui).absolute().left(TITLE_X + clearance).top(0.0).bottom(0.0)
                    .flex_row().items_center().opacity(cap_alpha)
                    .child(kui_ui::text_el(ui, item.label).text_size(14.0).font_medium().text_color(ink.idle).whitespace_nowrap())
            );
        }
        base_layer = base_layer.child(slot_el);

        // Inverted active mirror inside the scissored liquid lens capsule
        var inv_slot = kui_ui::div(ui)
            .absolute().left(sp.left).top(INSET).w(sp.width).h(40.0).overflow_hidden()
            .child(
                kui_ui::div(ui).absolute().left(12.0).top(10.0).size(20.0)
                    .child(render_liquid_mark(ui, item.icon, ink.active, true, item.glyph))
            );
        if item.badge > 0 {
            let bw = badge_width(digits);
            inv_slot = inv_slot.child(
                kui_ui::div(ui).absolute().left(23.0).top(3.0).w(bw + 4.0).h(20.0).rounded_full().bg(ink.lens)
                    .flex_row().items_center().justify_center()
                    .child(
                        kui_ui::div(ui).w(bw).h(16.0).rounded_full().bg(ink.active).flex_row().items_center().justify_center()
                            .child(kui_ui::text_el(ui, str(item.badge)).text_size(11.0).font_medium().text_color(ink.lens).whitespace_nowrap())
                    )
            );
        }
        if cap_alpha > 0.01 {
            inv_slot = inv_slot.child(
                kui_ui::div(ui).absolute().left(TITLE_X + clearance).top(0.0).bottom(0.0)
                    .flex_row().items_center().opacity(cap_alpha)
                    .child(kui_ui::text_el(ui, item.label).text_size(14.0).font_medium().text_color(ink.active).whitespace_nowrap())
            );
        }
        lens_inner = lens_inner.child(inv_slot);
        i += 1;
    }

    // Scissored lens capsule layered on top of base slots
    let lens_capsule = kui_ui::div(ui)
        .id_u64(kui_ui::eid_child(base, "liquid-lens"))
        .absolute().left(lens_left).top(lens_top).w(lens_w).h(lens_h)
        .rounded_full().bg(ink.lens).overflow_hidden()
        .child(lens_inner);

    let track = kui_ui::div(ui).relative().w(full_w).h(HEIGHT).flex_none()
        .child(base_layer)
        .child(lens_capsule);

    // Inset shadow rim (no border_1 so home.left - outer.left == 4.0 exact!)
    let rim_sh = kui_ui::box_shadow(ink.rim, kui_ui::point(0.0, 0.0), 0.0, 1.0, true);
    let root = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.TabList)
        .aria_label(if bar.label.len > 0 { bar.label } else { kui::tr(ui, "Sections", "栏目") })
        .relative()
        .w(min(full_w, ui.viewport_w))
        .h(HEIGHT)
        .flex_none()
        .rounded_full()
        .bg(ink.track)
        .shadow(rim_sh)
        .overflow_hidden()
        .child(kui_ui::div(ui).id("liquid-tab-scroll").w_full().h(HEIGHT).overflow_x_scroll().child(track));

    return root, changed;
}

// Upstream extra_story/liquid_tabs.rs exact demo:
// Home / Saved / Inbox (badge 2) / Profile + directional TabPanel + 3 label display mode pills.
var preview_bars: LiquidTabBar[24] = [LiquidTabBar {}; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let dark = kui::theme_global().mode == kui::ThemeMode.Dark;
    let rm = is_reduced(ui);
    let narrow = ui.viewport_w < 420.0;
    let sid = kui_ui::eid_hash("demo:liquid-tab-bar");

    let bar .= preview_bars[ui.preview_slot];
    if kui_ui::begin_demo(ui, "demo:liquid_tab_bar:session") {
        bar = LiquidTabBar { id_str: "sections-example", labels: LiquidTabLabels.Active };
        set_value(bar, "home");
    }
    if bar.value.len == 0 { set_value(bar, "home"); }

    var mode_idx: i64 = match bar.labels { .Always => 1, .None => 2, _ => 0 };
    var prev_sel_idx: i64 = 0;
    {
        let st .= ui.state_of(sid);
        if st.initialized { prev_sel_idx = st.int_val & 3; }
    }
    if narrow && mode_idx == 1 { mode_idx = 0; }

    // Handle label mode switcher clicks + keyboard Return/Space
    for m in 0..3 {
        let meid = kui_ui::eid_child(sid, str("mode-", m));
        if ui.was_clicked(meid) || (ui.is_focused(meid) && (ui.key_pressed_named("Return") || ui.key_pressed_named("Space"))) {
            mode_idx = m;
        }
    }

    bar.labels = if mode_idx == 1 { LiquidTabLabels.Always } else if mode_idx == 2 { LiquidTabLabels.None } else { LiquidTabLabels.Active };
    bar.label = kui::tr(ui, "Sections", "栏目");

    let tabs: LiquidTabItem[4] = [
        liquid_tab_item("home", kui::tr(ui, "Home", "首页"), LiquidTabIcon.Home),
        liquid_tab_item("saved", kui::tr(ui, "Saved", "收藏"), LiquidTabIcon.Bookmark),
        liquid_tab_item("inbox", kui::tr(ui, "Inbox", "收件箱"), LiquidTabIcon.Inbox, 2, kui::tr(ui, "2 unread", "2 条未读")),
        liquid_tab_item("profile", kui::tr(ui, "Profile", "我的"), LiquidTabIcon.Profile),
    ];

    var old_sel: i64 = 0;
    for i in 0..4 { if tabs[i].value == bar.value { old_sel = i; } }
    let bar_el, changed = render_bar(bar, ui, tabs);
    var sel_idx: i64 = 0;
    for i in 0..4 { if tabs[i].value == bar.value { sel_idx = i; } }

    // Leaving-text crossfade (0..0.10s out, 0.10..0.26s in)
    var panel_alpha: f32 = 1.0;
    var panel_y: f32 = 0.0;
    var leaving_alpha: f32 = 0.0;
    {
        let st .= ui.state_of(sid);
        if changed {
            prev_sel_idx = old_sel;
            st.clock.restart(rm);
        }
        let t, active = st.clock.time(0.26, rm);
        if active {
            ui.request_animation_frame();
            if t < 0.10 {
                leaving_alpha = 1.0 - kui_ui::standard_ease(t / 0.10);
                panel_alpha = 0.0;
            } else {
                let a = kui_ui::ease((t - 0.10) / 0.16);
                panel_alpha = a;
                panel_y = 4.0 * (1.0 - a);
            }
        }
        st.initialized = true;
        st.int_val = prev_sel_idx & 3;
    }

    let notes: const u8[:][4] = [
        kui::tr(ui, "Your feed", "你的动态"),
        kui::tr(ui, "3 saved places", "3 个收藏地点"),
        kui::tr(ui, "2 unread messages", "2 条未读消息"),
        kui::tr(ui, "Your profile", "你的个人资料"),
    ];
    let active_section = tabs[sel_idx].label;
    let active_note = notes[sel_idx];

    var panel = kui_ui::div(ui)
        .id_u64(liquid_panel_id(bar, tabs[sel_idx].value))
        .role(kgpui::Role.TabPanel)
        .aria_label(active_section)
        .relative()
        .h(22.0)
        .flex_row()
        .items_center()
        .justify_center()
        .child(
            kui_ui::div(ui)
                .relative()
                .top(panel_y)
                .opacity(panel_alpha)
                .child(kui_ui::text_el(ui, active_note).text_size(14.0).text_color(p.secondary))
        );
    if leaving_alpha > 0.01 && prev_sel_idx != sel_idx {
        panel = panel.child(
            kui_ui::div(ui).absolute().inset_0().flex_row().items_center().justify_center().opacity(leaving_alpha)
                .child(kui_ui::text_el(ui, notes[prev_sel_idx]).text_size(14.0).text_color(p.secondary))
        );
    }

    let mode_labels: const u8[:][3] = [
        kui::tr(ui, "Active label", "当前标签"),
        kui::tr(ui, "All labels", "全部标签"),
        kui::tr(ui, "Icons only", "仅图标"),
    ];
    var modes = kui_ui::div(ui)
        .id_u64(kui_ui::eid_child(sid, "liquid-label-modes"))
        .role(kgpui::Role.Group)
        .aria_label(kui::tr(ui, "Tab labels", "标签显示"))
        .h(44.0)
        .p(3.0)
        .flex_row()
        .items_center()
        .gap(2.0)
        .rounded_full()
        .border_1()
        .border_color(p.line)
        .bg(p.stage);

    for m in 0..3 {
        if narrow && m == 1 { continue; }
        let is_m = mode_idx == m;
        let meid = kui_ui::eid_child(sid, str("mode-", m));
        var pill = kui_ui::div(ui)
            .id_u64(meid)
            .role(kgpui::Role.Button)
            .aria_label(mode_labels[m])
            .selected(is_m)
            .tab_index(0)
            .h(36.0)
            .px_pad(12.0)
            .flex_none()
            .flex_row()
            .items_center()
            .justify_center()
            .rounded_full()
            .cursor_pointer()
            .focus_ring(p.focus)
            .child(
                kui_ui::text_el(ui, mode_labels[m])
                    .text_size(14.0)
                    .text_color(if is_m { p.ink } else { p.secondary })
                    .whitespace_nowrap()
            );
        if is_m {
            pill = pill.bg(if dark { kui_ui::rgb(0x181818) } else { kui_ui::rgb(0xffffff) });
        } else {
            pill = pill.hover_bg(p.hover);
        }
        modes = modes.child(pill);
    }

    kui_ui::div(ui)
        .size_full()
        .flex_col()
        .items_center()
        .justify_center()
        .gap(16.0)
        .p(16.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .max_w(522.0)
                .h(200.0)
                .flex_col()
                .items_center()
                .justify_center()
                .gap(16.0)
                .child(bar_el)
                .child(panel)
        )
        .child(modes)
}
