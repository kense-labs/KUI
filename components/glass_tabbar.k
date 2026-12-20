// GlassTabBar — Floating frosted-glass section navigation with scroll-driven compact collapse,
// detached circular action bubble, and spring-stretched refractive selection lens.
// Exact 1:1 pure-K source-to-source port of KUI registry/src/components/glass_tabbar.rs
// and apps/story/src/extra_story/glass_tabs.rs.

namespace kui_glass_tabbar;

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
import foundation.theme;
import primitives.control;
import primitives.direct_touch;
import primitives.family;
import primitives.glyph;

let SMOOTH: f32 = 0.40;
let INSET: f32 = 4.0;
let ACTION_GAP: f32 = 10.0;
let DRAG_THRESHOLD: f32 = 4.0;
let SCROLL_THRESHOLD: f32 = 8.0;

enum GlassTabIcon {
    Home,
    Explore,
    Saved,
    Profile,
    Search,
    Glyph,
}

struct GlassTabBarItem {
    value: const u8[:],
    label: const u8[:],
    icon: GlassTabIcon,
    glyph: kui::Glyph = kui::Glyph.Search,
    badge: const u8[:] = "",
    badge_label: const u8[:] = "",
}

struct GlassTabBarValueChanged {
    value: u8[..32] = [],
}

struct GlassTabBarCompactChanged {
    compact: bool = false,
}

struct GlassTabBackdrop {
    scroll_y: f32 = 0.0,
    feed_height: f32 = 1518.0,
}

struct Layout {
    slot: f32 = 78.0,
    height: f32 = 62.0,
    track: f32 = 320.0,
    action: f32 = 62.0,
    count: i64 = 4,
    rtl: bool = false,
}

enum Axis {
    Pending,
    Horizontal,
    Vertical,
}

struct Drag {
    active: bool = false,
    from: i64 = 0,
    index: f32 = 0.0,
    axis: Axis = Axis.Pending,
    start_x: f32 = 0.0,
    start_y: f32 = 0.0,
    last_y: f32 = 0.0,
    suppress_click: bool = false,
}

struct Palette {
    dark: bool,
    solid: bool,
    contrast: bool,
    ink: kgpui::Hsla,
    selected: kgpui::Hsla,
    focus: kgpui::Hsla,
}

struct MotionFrame {
    compact: f32,
    lens_index: f32,
    lens_alpha: f32,
    action: f32,
    lift: f32,
    stretch: f32,
}

struct GlassTabBar {
    id_str: const u8[:] = "glass-tabbar",
    label: const u8[:] = "Main",
    value: u8[..32] = [],
    controlled_value: bool = false,
    controlled_compact: bool = false,
    roving: i64 = 0,
    compact: bool = false,
    collapse_on_scroll: bool = true,
    solid: bool = false,
    increased_contrast: bool = false,
    drag: Drag = Drag {},
    press: kui_ui::Slide = kui_ui::Slide {},
    scroll_y: f32 = 0.0,
    scroll_anchor: f32 = 0.0,
    scroll_last: f32 = 0.0,
    scroll_req_compact: i64 = -1, // -1 none, 0 false, 1 true
    // Events & live diagnostics
    last_value_event: u8[..32] = [],
    value_events: i64 = 0,
    compact_events: bool[..16] = [],
    lens_pos: f32 = 0.0,
    compact_pos: f32 = 0.0,
}

fn s32(dst: u8[..32]&, s: const u8[:]) { dst.resize(0); var i: i64 = 0; let n = min(s.len, 32); while i < n { dst.push(s[i]); i += 1; } }

fn is_reduced(ui: const kui_ui::Ui&) -> bool {
    kui::disabled_motion() || ui.reduced_motion
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn glass_tab_item(value: const u8[:], label: const u8[:], icon: GlassTabIcon, badge: const u8[:] = "", badge_label: const u8[:] = "", g: kui::Glyph = kui::Glyph.Search) -> GlassTabBarItem {
    let clean_badge: const u8[:] = if badge == "0" { "" } else { badge };
    GlassTabBarItem { value: value, label: label, icon: icon, glyph: g, badge: clean_badge, badge_label: badge_label }
}

fn is_compact(bar: const GlassTabBar&) -> bool { bar.compact }

fn set_value(bar: GlassTabBar&, val: const u8[:]) {
    s32(bar.value, val);
}

fn set_compact(bar: GlassTabBar&, compact: bool) {
    bar.compact = compact;
    bar.scroll_req_compact = if compact { 1 } else { 0 };
}

fn request_value(bar: GlassTabBar&, val: const u8[:]) -> bool {
    if bar.value == val { return false; }
    s32(bar.last_value_event, val);
    bar.value_events += 1;
    if !bar.controlled_value {
        s32(bar.value, val);
    }
    true
}

fn request_compact(bar: GlassTabBar&, next: bool) {
    let code: i64 = if next { 1 } else { 0 };
    if bar.compact == next && (bar.scroll_req_compact == code || !bar.controlled_compact) { return; }
    if bar.controlled_compact && bar.scroll_req_compact == code { return; }
    bar.scroll_req_compact = code;
    if bar.compact_events.len < 16 { bar.compact_events.push(next); }
    if !bar.controlled_compact {
        bar.compact = next;
    }
}

fn observe_scroll_offset(bar: GlassTabBar&, offset: f32) {
    if !bar.collapse_on_scroll { return; }
    let prev = bar.scroll_last;
    bar.scroll_last = offset;
    if offset <= 0.5 {
        bar.scroll_anchor = 0.0;
        request_compact(bar, false);
        return;
    }
    let dir_change = (offset > prev && prev < bar.scroll_anchor) || (offset < prev && prev > bar.scroll_anchor);
    if dir_change { bar.scroll_anchor = prev; }
    let delta = offset - bar.scroll_anchor;
    if delta >= SCROLL_THRESHOLD {
        bar.scroll_anchor = offset;
        request_compact(bar, true);
    } else if delta <= -SCROLL_THRESHOLD {
        bar.scroll_anchor = offset;
        request_compact(bar, false);
    }
}

fn compute_layout(width: f32, count: i64, has_action: bool, compact: f32, rtl: bool) -> Layout {
    let h = 62.0 - 14.0 * compact;
    let bubble: f32 = if has_action { min(h, width) } else { 0.0 };
    let cnt = max(1, count) as f32;
    let act_norm: f32 = if has_action { 62.0 + ACTION_GAP } else { 0.0 };
    let act_small: f32 = if has_action { 48.0 + ACTION_GAP } else { 0.0 };
    let normal = min(78.0, max(0.0, width - act_norm - 2.0 * INSET) / cnt);
    let small = min(48.0, max(0.0, width - act_small - 2.0 * INSET) / cnt);
    let slot = normal + (small - normal) * compact;
    let track: f32 = if count == 0 { 0.0 } else { slot * count + 2.0 * INSET };
    Layout {
        slot: slot,
        height: h,
        track: track,
        action: bubble,
        count: count,
        rtl: rtl,
    }
}

fn layout_gap(l: Layout) -> f32 {
    if l.track > 0.0 && l.action > 0.0 { ACTION_GAP } else { 0.0 }
}

fn layout_width(l: Layout) -> f32 {
    l.track + layout_gap(l) + l.action
}

fn track_left(l: Layout) -> f32 {
    if l.rtl { l.action + layout_gap(l) } else { 0.0 }
}

fn action_left(l: Layout) -> f32 {
    if l.rtl { 0.0 } else { l.track + layout_gap(l) }
}

fn slot_center(l: Layout, idx: f32) -> f32 {
    let i = if l.rtl { l.count - 1.0 - idx } else { idx };
    track_left(l) + INSET + (i + 0.5) * l.slot
}

fn palette_new(solid: bool, contrast: bool) -> Palette {
    let theme = kui::theme_global();
    let dark = theme.mode == kui::ThemeMode.Dark;
    let sel_base = kui_ui::rgb(if dark { 0xf2f2f2 } else { 0x0b0b0b });
    let idle = kui_ui::rgb(if dark { 0xf5f5f5 } else { 0x161616 });
    let accent = theme.accent.for_mode(theme.mode);
    let ink_a: f32 = if contrast { 1.0 } else if dark { 0.86 } else { 0.88 };
    Palette {
        dark: dark,
        solid: solid,
        contrast: contrast,
        ink: idle.opacity(ink_a),
        selected: if accent.is_transparent() { sel_base } else { accent },
        focus: theme.tokens.colors.focus_outline,
    }
}

// Exact vector icons matching glass_tabbar.rs `paint_icon`
fn render_glass_icon(ui: kui_ui::Ui&, mark: GlassTabIcon, sz: f32, color: kgpui::Hsla, g: kui::Glyph = kui::Glyph.Search) -> kui_ui::El {
    if mark == GlassTabIcon.Glyph {
        return kui::glyph_icon(ui, g, sz, color);
    }
    let sc = sz / 24.0;
    let sw = max(1.3, 1.8 * sc);
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    match mark {
        Home => {
            pb.move_to(kui_ui::point(3.0 * sc, 9.6 * sc));
            pb.line_to(kui_ui::point(11.0 * sc, 2.8 * sc));
            pb.quad_to(kui_ui::point(12.0 * sc, 2.0 * sc), kui_ui::point(13.0 * sc, 2.8 * sc));
            pb.line_to(kui_ui::point(21.0 * sc, 9.6 * sc));
            pb.line_to(kui_ui::point(21.0 * sc, 20.0 * sc));
            pb.quad_to(kui_ui::point(21.0 * sc, 21.5 * sc), kui_ui::point(19.5 * sc, 21.5 * sc));
            pb.line_to(kui_ui::point(4.5 * sc, 21.5 * sc));
            pb.quad_to(kui_ui::point(3.0 * sc, 21.5 * sc), kui_ui::point(3.0 * sc, 20.0 * sc));
            pb.close();
            pb.move_to(kui_ui::point(9.0 * sc, 21.5 * sc));
            pb.line_to(kui_ui::point(9.0 * sc, 12.0 * sc));
            pb.line_to(kui_ui::point(15.0 * sc, 12.0 * sc));
            pb.line_to(kui_ui::point(15.0 * sc, 21.5 * sc));
        },
        Explore => {
            pb.add_circle(12.0 * sc, 12.0 * sc, 10.0 * sc, 28);
            pb.move_to(kui_ui::point(15.7 * sc, 8.3 * sc));
            pb.line_to(kui_ui::point(13.5 * sc, 13.5 * sc));
            pb.line_to(kui_ui::point(8.3 * sc, 15.7 * sc));
            pb.line_to(kui_ui::point(10.5 * sc, 10.5 * sc));
            pb.close();
        },
        Saved => {
            pb.move_to(kui_ui::point(5.0 * sc, 5.0 * sc));
            pb.quad_to(kui_ui::point(5.0 * sc, 3.0 * sc), kui_ui::point(7.0 * sc, 3.0 * sc));
            pb.line_to(kui_ui::point(17.0 * sc, 3.0 * sc));
            pb.quad_to(kui_ui::point(19.0 * sc, 3.0 * sc), kui_ui::point(19.0 * sc, 5.0 * sc));
            pb.line_to(kui_ui::point(19.0 * sc, 21.0 * sc));
            pb.line_to(kui_ui::point(12.0 * sc, 17.0 * sc));
            pb.line_to(kui_ui::point(5.0 * sc, 21.0 * sc));
            pb.close();
        },
        Profile => {
            pb.add_circle(12.0 * sc, 7.0 * sc, 4.0 * sc, 22);
            pb.move_to(kui_ui::point(4.0 * sc, 22.0 * sc));
            pb.cubic_to(kui_ui::point(4.0 * sc, 11.5 * sc), kui_ui::point(20.0 * sc, 11.5 * sc), kui_ui::point(20.0 * sc, 22.0 * sc));
        },
        Search => {
            pb.add_circle(10.5 * sc, 10.5 * sc, 7.5 * sc, 24);
            pb.move_to(kui_ui::point(16.2 * sc, 16.2 * sc));
            pb.line_to(kui_ui::point(21.0 * sc, 21.0 * sc));
        },
        _ => {},
    }
    pb.stroke_into(dl, sw, color, true);
    kui_ui::canvas_el(ui, sz, sz, dl.vertices)
}

fn glass_capsule_el(ui: kui_ui::Ui&, left_x: f32, w: f32, h: f32, p: Palette) -> kui_ui::El {
    let tint = kui_ui::rgb(if p.dark { 0x191919 } else { 0xfcfcfc });
    let edge = if p.dark { kgpui::white() } else { kgpui::black() };
    let alpha: f32 = if p.solid { 1.0 } else if p.contrast { 0.80 } else if p.dark { 0.58 } else { 0.56 };
    let border_a: f32 = if p.contrast { 0.30 } else { 0.07 };
    let sh1 = if p.dark {
        kui_ui::box_shadow(kgpui::black().opacity(0.58), kui_ui::point(0.0, 10.0), 28.0, -8.0)
    } else {
        kui_ui::box_shadow(kgpui::black().opacity(0.24), kui_ui::point(0.0, 8.0), 26.0, -8.0)
    };
    let sh2 = kui_ui::box_shadow(kgpui::black().opacity(if p.dark { 0.32 } else { 0.10 }), kui_ui::point(0.0, 2.0), 6.0, 0.0);
    let in1 = kui_ui::box_shadow(kgpui::white().opacity(if p.dark { 0.24 } else { 0.78 }), kui_ui::point(0.0, 1.0), 1.0, 0.0, true);
    let in2 = kui_ui::box_shadow(kgpui::black().opacity(if p.dark { 0.25 } else { 0.06 }), kui_ui::point(0.0, -1.0), 1.5, 0.0, true);

    kui_ui::div(ui)
        .absolute()
        .left(left_x)
        .top(0.0)
        .w(w)
        .h(h)
        .rounded_full()
        .bg(tint.opacity(alpha))
        .border(0.5)
        .border_color(edge.opacity(border_a))
        .shadow(sh1)
        .shadow(sh2)
        .shadow(in1)
        .shadow(in2)
        .overflow_hidden()
}

fn glass_lens_el(ui: kui_ui::Ui&, x: f32, y: f32, w: f32, h: f32, p: Palette, alpha: f32, lift: f32) -> kui_ui::El {
    let shade = if p.dark { kgpui::white() } else { kgpui::black() };
    let amount: f32 = if p.contrast { 0.24 } else if p.dark { 0.13 } else { 0.07 };
    let fill_c = shade.opacity(alpha * amount * (1.0 - 0.53 * lift));
    let rim_c = kgpui::white().opacity(alpha * ((if p.dark { 0.10 } else { 0.45 }) + 0.32 * lift));

    kui_ui::div(ui)
        .absolute()
        .left(x)
        .top(y)
        .w(w)
        .h(h)
        .rounded_full()
        .bg(fill_c)
        .border(0.5)
        .border_color(rim_c)
}

fn render_bar(
    bar: GlassTabBar&,
    ui: kui_ui::Ui&,
    items: const GlassTabBarItem[:],
    action_item: GlassTabBarItem,
    has_action: bool,
    avail_w: f32,
) -> kui_ui::El, bool {
    let p = palette_new(bar.solid, bar.increased_contrast);
    let rm = is_reduced(ui);
    let rtl = ui.rtl || kui::ui_direction() == kui::UiDirection.Rtl;
    let base = kui_ui::eid_hash(bar.id_str);
    let lens_eid = kui_ui::eid_child(base, "lens");
    let act_eid = kui_ui::eid_child(base, "act-fill");
    var changed = false;

    let total_slots = items.len + (if has_action { 1 } else { 0 });

    // Determine currently selected index
    var sel_idx: i64 = -1;
    var i: i64 = 0;
    while i < items.len {
        if items[i].value == bar.value { sel_idx = i; }
        i += 1;
    }
    if has_action && action_item.value == bar.value {
        sel_idx = items.len;
    }

    // Handle draggable lens & vertical touch scroll passthrough on main track
    let bar_b = ui.bounds_of(base);
    let pre_l = compute_layout(avail_w, items.len, has_action, if bar.compact { 1.0 } else { 0.0 }, rtl);
    var ev_i: i64 = 0;
    while ev_i < ui.events.len {
        let ev = ui.events[ev_i];
        if ev.kind == kui_ui::UiEventKind.MouseDown && ev.button == 1 && bar_b.size.width > 0.0 && bar_b.contains(kui_ui::point(ev.x, ev.y)) {
            let local_x = ev.x - bar_b.origin.x;
            let tr_l = track_left(pre_l);
            if local_x >= tr_l && local_x <= tr_l + pre_l.track && items.len > 0 {
                let raw_idx = (local_x - tr_l - INSET) / max(1.0, pre_l.slot);
                let idx_f = kui_ui::clampf(raw_idx, 0.0, items.len - 1);
                let from_i = max(0, min(items.len - 1, floor(idx_f) as i64));
                bar.drag = Drag {
                    active: true,
                    from: from_i,
                    index: if sel_idx >= 0 && sel_idx < items.len { sel_idx } else { idx_f },
                    axis: Axis.Pending,
                    start_x: ev.x,
                    start_y: ev.y,
                    last_y: ev.y,
                    suppress_click: false,
                };
                bar.press.duration(1.0, 0.16, rm);
            }
        } else if ev.kind == kui_ui::UiEventKind.MouseMove && bar.drag.active {
            let dx = ev.x - bar.drag.start_x;
            let dy = ev.y - bar.drag.start_y;
            if bar.drag.axis == Axis.Pending {
                if abs(dy) >= DRAG_THRESHOLD && abs(dy) > abs(dx) {
                    bar.drag.axis = Axis.Vertical;
                } else if abs(dx) >= DRAG_THRESHOLD {
                    bar.drag.axis = Axis.Horizontal;
                }
            }
            if bar.drag.axis == Axis.Horizontal && items.len > 0 {
                let tr_l = track_left(pre_l);
                let local_x = ev.x - bar_b.origin.x;
                var raw_f = (local_x - tr_l - INSET - pre_l.slot * 0.5) / max(1.0, pre_l.slot);
                if rtl { raw_f = (items.len - 1) - raw_f; }
                bar.drag.index = kui_ui::clampf(raw_f, 0.0, items.len - 1);
            } else if bar.drag.axis == Axis.Vertical {
                let step_dy = ev.y - bar.drag.last_y;
                bar.drag.last_y = ev.y;
                bar.scroll_y = kui_ui::clampf(bar.scroll_y - step_dy, 0.0, 960.0);
                observe_scroll_offset(bar, bar.scroll_y);
            }
        } else if ev.kind == kui_ui::UiEventKind.MouseUp && bar.drag.active {
            let axis = bar.drag.axis;
            let cancelled = ev.cancelled;
            let target_i = max(0, min(max(0, items.len - 1), round(bar.drag.index) as i64));
            bar.drag.active = false;
            bar.drag.axis = Axis.Pending;
            bar.press.duration(0.0, 0.18, rm);
            if axis == Axis.Horizontal {
                bar.drag.suppress_click = true;
                if !cancelled && items.len > 0 {
                    bar.roving = target_i;
                    if request_value(bar, items[target_i].value) {
                        changed = true;
                        if !bar.controlled_value { sel_idx = target_i; }
                    }
                }
            } else if axis == Axis.Vertical {
                bar.drag.suppress_click = true;
            }
        }
        ev_i += 1;
    }
    if bar.drag.active && ui.key_pressed_named("Escape") {
        bar.drag.active = false;
        bar.drag.axis = Axis.Pending;
        bar.drag.suppress_click = true;
        bar.press.duration(0.0, 0.18, rm);
    }

    // Handle click (grow=false: keeps compact!) & keyboard navigation (moves focus, RTL-aware, Return/Space re-expands!)
    let key_next = if rtl { "Left" } else { "Right" };
    let key_prev = if rtl { "Right" } else { "Left" };
    i = 0;
    while i < total_slots {
        let is_act = has_action && i == items.len;
        let val = if is_act { action_item.value } else { items[i].value };
        let tid = kui_ui::eid_child(base, str("tab-", val));
        if ui.was_clicked(tid) && !bar.drag.suppress_click {
            bar.roving = i;
            if request_value(bar, val) {
                changed = true;
                if !bar.controlled_value { sel_idx = i; }
            }
            // Clicking preserves compact mode (grow = false)!
            ui.set_focus(tid, false);
        }
        if ui.is_focused(tid) && total_slots > 1 {
            var next_i: i64 = -1;
            var grow = false;
            if ui.key_pressed_named(key_next) { next_i = (i + 1) % total_slots; }
            else if ui.key_pressed_named(key_prev) { next_i = (i + total_slots - 1) % total_slots; }
            else if ui.key_pressed_named("Home") { next_i = 0; }
            else if ui.key_pressed_named("End") { next_i = total_slots - 1; }
            else if ui.key_pressed_named("Return") || ui.key_pressed_named("Space") {
                next_i = i;
                grow = true;
            }
            if next_i >= 0 {
                let nval = if has_action && next_i == items.len { action_item.value } else { items[next_i].value };
                let ntid = kui_ui::eid_child(base, str("tab-", nval));
                bar.roving = next_i;
                ui.set_focus(ntid, true);
                if request_value(bar, nval) {
                    changed = true;
                    if !bar.controlled_value { sel_idx = next_i; }
                }
                if grow { request_compact(bar, false); }
                break;
            }
        }
        i += 1;
    }
    bar.drag.suppress_click = false;

    // Sample springs: lens index, compact factor, lens opacity, action fill, press lift
    let in_main = sel_idx >= 0 && sel_idx < items.len;
    let in_act = has_action && sel_idx == items.len;
    let is_h_drag = bar.drag.active && bar.drag.axis == Axis.Horizontal;
    let lens_target: f32 = if is_h_drag { bar.drag.index } else if in_main { sel_idx } else { 0.0 };
    let compact_target: f32 = if bar.compact { 1.0 } else { 0.0 };
    let op_target: f32 = if in_main || is_h_drag { 1.0 } else { 0.0 };
    let act_target: f32 = if in_act && !is_h_drag { 1.0 } else { 0.0 };

    var lens_pos: f32 = lens_target;
    var lens_speed: f32 = 0.0;
    var compact_val: f32 = compact_target;
    var lens_alpha: f32 = op_target;
    var act_fill: f32 = act_target;
    var anim_active = false;

    let press_val, press_act = bar.press.value(rm);
    if press_act { anim_active = true; }

    {
        let st .= ui.state_of(lens_eid);
        if !st.initialized {
            st.initialized = true;
            st.primary_slide.reset(lens_target);
            st.secondary_slide.reset(compact_target);
        } else {
            if is_h_drag { st.primary_slide.reset(bar.drag.index); }
            else if in_main { st.primary_slide.duration(lens_target, SMOOTH, rm); }
            st.secondary_slide.duration(compact_target, SMOOTH, rm);
        }
        let pos, spd, run = st.primary_slide.sample(kui_ui::now_secs());
        if rm {
            lens_pos = st.primary_slide.to;
            lens_speed = 0.0;
        } else {
            lens_pos = pos;
            lens_speed = spd;
            if run { anim_active = true; }
        }
        let cv, ca = st.secondary_slide.value(rm);
        compact_val = kui_ui::clamp01(cv);
        if ca { anim_active = true; }
    }
    bar.lens_pos = lens_pos;
    bar.compact_pos = compact_val;
    {
        let ast .= ui.state_of(act_eid);
        if !ast.initialized {
            ast.initialized = true;
            ast.primary_slide.reset(op_target);
            ast.secondary_slide.reset(act_target);
        } else {
            ast.primary_slide.duration(op_target, 0.18, rm);
            ast.secondary_slide.duration(act_target, 0.18, rm);
        }
        let ov, oa = ast.primary_slide.value(rm);
        let av, aa = ast.secondary_slide.value(rm);
        lens_alpha = kui_ui::clamp01(ov);
        act_fill = kui_ui::clamp01(av);
        if oa || aa { anim_active = true; }
    }
    if anim_active { ui.request_animation_frame(); }

    let travel = if rm { 0.0 } else { kui_ui::clamp01(abs(lens_speed) / 13.0) };
    let lift_v = if rm { 0.0 } else { max(travel, kui_ui::clamp01(press_val)) };
    let stretch_v = if rm { 0.0 } else { max(travel, if is_h_drag { 0.56 } else { 0.0 }) };
    let motion = MotionFrame {
        compact: compact_val,
        lens_index: lens_pos,
        lens_alpha: lens_alpha,
        action: act_fill,
        lift: lift_v,
        stretch: stretch_v,
    };

    let l = compute_layout(avail_w, items.len, has_action, motion.compact, rtl);
    let total_w = layout_width(l);

    var tabs_wrap = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.TabList)
        .aria_label(bar.label)
        .relative()
        .w(total_w)
        .h(l.height)
        .flex_none();

    // Main track frosted glass capsule + refractive gliding lens
    if l.track > 0.0 {
        tabs_wrap = tabs_wrap.child(glass_capsule_el(ui, track_left(l), l.track, l.height, p));
        if motion.lens_alpha > 0.002 {
            let lw = l.slot * (1.0 + 0.15 * motion.stretch);
            let lh = l.height - 2.0 * INSET + 6.0 * motion.lift;
            let cx = slot_center(l, motion.lens_index);
            let ly = (l.height - lh) * 0.5 - 3.0 * motion.lift;
            tabs_wrap = tabs_wrap.child(glass_lens_el(ui, cx - lw * 0.5, ly, lw, lh, p, motion.lens_alpha, motion.lift));
        }
    }
    // Detached circular Search action glass bubble
    if l.action > 0.0 {
        let ax = action_left(l);
        tabs_wrap = tabs_wrap.child(glass_capsule_el(ui, ax, l.action, l.height, p));
        if motion.action > 0.002 {
            tabs_wrap = tabs_wrap.child(glass_lens_el(ui, ax + INSET, INSET, l.action - 2.0 * INSET, l.height - 2.0 * INSET, p, motion.action, 0.0));
        }
    }

    // Render all main slots + action bubble slot
    for i in 0..total_slots {
        let is_act = has_action && i == items.len;
        let item = if is_act { action_item } else { items[i] };
        let tid = kui_ui::eid_child(base, str("tab-", item.value));
        let slot_w = if is_act { l.action } else { l.slot };
        let slot_left = if is_act { action_left(l) } else { slot_center(l, i) - slot_w * 0.5 };
        let strength = if is_act {
            motion.action
        } else {
            motion.lens_alpha * kui_ui::clamp01(1.0 - abs(motion.lens_index - i))
        };
        let ink = p.ink.blend(p.selected.opacity(strength));
        let icon_sz = 22.0 * (1.0 + 0.10 * strength * motion.lift);
        let icon_y = if is_act { l.height * 0.5 } else { 23.0 + motion.compact };

        var aria_name: u8[>..] = [];
        aria_name.append(item.label);
        if item.badge.len > 0 {
            aria_name.append(", ");
            if item.badge_label.len > 0 {
                aria_name.append(item.badge_label);
            } else {
                aria_name.append(str(item.badge, " ", kui::tr(ui, "new", "条新消息")));
            }
        }

        var tab_btn = kui_ui::div(ui)
            .id_u64(tid)
            .role(kgpui::Role.Tab)
            .aria_label(aria_name)
            .selected(sel_idx == i)
            .tab_index(if bar.roving == i { 0 } else { -1 })
            .absolute()
            .left(slot_left)
            .top(0.0)
            .w(slot_w)
            .h(l.height)
            .rounded_full()
            .cursor_pointer()
            .focus_ring(p.focus)
            .child(
                kui_ui::div(ui)
                    .absolute()
                    .left((slot_w - icon_sz) * 0.5)
                    .top(icon_y - icon_sz * 0.5)
                    .size(icon_sz)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(render_glass_icon(ui, item.icon, icon_sz, ink, item.glyph))
            );

        if item.badge.len > 0 {
            let dot_c = kui_ui::rgb(if p.dark { 0xbebebe } else { 0x373737 });
            let rim_c = kui_ui::rgb(if p.dark { 0x191919 } else { 0xfcfcfc });
            let badge_fg = if p.dark { kgpui::black() } else { kgpui::white() };
            let badge_in_sh = kui_ui::box_shadow(rim_c.opacity(if p.dark { 0.65 } else { 0.72 }), kui_ui::point(0.0, 0.0), 0.0, 1.5, true);
            tab_btn = tab_btn.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(slot_w * 0.5 + 3.0)
                    .top(icon_y - 18.0)
                    .min_w(16.0)
                    .h(16.0)
                    .px_pad(4.0)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .rounded_full()
                    .bg(dot_c)
                    .shadow(badge_in_sh)
                    .child(kui_ui::text_el(ui, item.badge).text_size(10.0).text_color(badge_fg).whitespace_nowrap())
            );
        }

        if !is_act && motion.compact < 0.995 {
            tab_btn = tab_btn.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(2.0)
                    .right(2.0)
                    .top(37.0 + 5.0 * motion.compact)
                    .h(16.0)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .opacity(1.0 - kui_ui::ease(motion.compact))
                    .child(kui_ui::text_el(ui, item.label).text_size(12.0).text_color(ink).whitespace_nowrap())
            );
        }

        tabs_wrap = tabs_wrap.child(tab_btn);
    }

    let root = kui_ui::div(ui)
        .id_u64(kui_ui::eid_child(base, "nav"))
        .role(kgpui::Role.Navigation)
        .aria_label(bar.label)
        .w_full()
        .h(l.height)
        .flex_row()
        .justify_center()
        .child(tabs_wrap);

    return root, changed;
}

// Feed backdrop matching upstream extra_story/glass_tabs.rs (`feed_image`)
fn build_feed_backdrop(ui: kui_ui::Ui&, feed_w: f32, dark: bool) -> kui_ui::El {
    let neutral = kui_ui::rgb(if dark { 0x282828 } else { 0xe9e9e9 });
    let acc0 = kui_ui::rgb(if dark { 0x3f4c50 } else { 0xc7d8d9 });
    let acc1 = kui_ui::rgb(if dark { 0x4b3d4b } else { 0xe0d1e2 });

    let wides: bool[14] = [true, false, true, true, false, true, false, true, false, true, true, false, true, true];
    let talls: bool[14] = [true, false, false, false, true, false, true, true, false, false, true, false, false, true];

    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let sx = feed_w / 420.0;
    var y: f32 = 34.0;
    for i in 0..14 {
        let cw: f32 = (if wides[i] { 364.0 } else { 226.0 }) * sx;
        let ch: f32 = if talls[i] { 132.0 } else { 64.0 };
        let cx: f32 = if wides[i] || (i % 2) == 0 { 28.0 * sx } else { (392.0 * sx) - cw };
        let col = if i == 6 || i == 8 || i == 2 { acc0 }
            else if i == 7 || i == 10 || i == 13 || i == 4 { acc1 }
            else { neutral };
        pb.reset();
        pb.add_rounded_rect(cx, y, cw, ch, 8.0, 8.0);
        pb.fill_into(dl, col);
        y += ch + 12.0;
    }
    let total_h = max(1518.0, y + 96.0);
    kui_ui::canvas_el(ui, feed_w, total_h, dl.vertices)
}

var preview_bars: GlassTabBar[24] = [GlassTabBar {}; 24];

// Upstream extra_story/glass_tabs.rs demo:
// Scrollable architectural card feed behind the floating frosted GlassTabBar + compact scroll collapse.
fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let dark = kui::theme_global().mode == kui::ThemeMode.Dark;
    let sid = kui_ui::eid_hash("demo:glass-tabbar");
    let feed_eid = kui_ui::eid_child(sid, "feed");

    let bar .= preview_bars[ui.preview_slot];
    if kui_ui::begin_demo(ui, "demo:glass_tabbar:session") {
        bar = GlassTabBar { id_str: "glass-demo", collapse_on_scroll: true };
        set_value(bar, "home");
    }
    if bar.value.len == 0 { set_value(bar, "home"); }
    bar.label = kui::tr(ui, "Main", "主要导航");

    let items: GlassTabBarItem[4] = [
        glass_tab_item("home", kui::tr(ui, "Home", "首页"), GlassTabIcon.Home),
        glass_tab_item("explore", kui::tr(ui, "Explore", "探索"), GlassTabIcon.Explore),
        glass_tab_item("saved", kui::tr(ui, "Saved", "收藏"), GlassTabIcon.Saved, "3"),
        glass_tab_item("profile", kui::tr(ui, "Profile", "我的"), GlassTabIcon.Profile),
    ];
    let action_item = glass_tab_item("search", kui::tr(ui, "Search", "搜索"), GlassTabIcon.Search);

    // Handle scroll wheel over the feed viewport to trigger compact collapse / re-expand
    let feed_w = min(420.0, max(288.0, ui.viewport_w - 32.0));
    let feed_h = min(666.0, max(360.0, ui.viewport_h - 32.0));
    let max_scroll: f32 = 852.0;
    let wheel = ui.wheel_delta_y();
    let feed_bounds = ui.bounds_of(feed_eid);
    if abs(wheel) > 0.01 && kui_ui::contains(feed_bounds, ui.mouse_pos) {
        bar.scroll_y = kui_ui::clampf(bar.scroll_y - wheel * 28.0, 0.0, max_scroll);
        observe_scroll_offset(bar, bar.scroll_y);
    }

    let bar_el, _ = render_bar(bar, ui, items, action_item, true, feed_w - 24.0);
    let feed_bg = kui_ui::rgb(if dark { 0x242424 } else { 0xf4f4f4 });

    let stage = kui_ui::div(ui)
        .id_u64(feed_eid)
        .relative()
        .w(feed_w)
        .h(feed_h)
        .rounded(18.0)
        .bg(feed_bg)
        .border_1()
        .border_color(p.line)
        .overflow_hidden()
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(0.0)
                .top(-bar.scroll_y)
                .w(feed_w)
                .child(build_feed_backdrop(ui, feed_w, dark))
        )
        .child(
            kui_ui::div(ui)
                .absolute()
                .bottom(22.0)
                .left(12.0)
                .right(12.0)
                .child(bar_el)
        );

    kui_ui::div(ui)
        .size_full()
        .flex_col()
        .items_center()
        .justify_center()
        .p(16.0)
        .child(stage)
}
