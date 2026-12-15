// ImageCompare — Interactive before/after split comparison with chord swing, morphing pill handle,
// release velocity settle, edge bump, and full keyboard navigation.
// Source-to-source pure-K port of KUI `components/image_compare.rs` and `extra_story/media.rs`.

namespace kui_image_compare;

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

enum CompareOrientation {
    Horizontal,
    Vertical,
}

struct CompareChanged {
    changed: bool = false,
    value: f32 = 0.5,
}

fn is_finite_f32(v: f32) -> bool {
    v == v && abs(v) < 1e30
}

// Half length of the frame chord through the centre along a unit axis.
fn chord_half(width: f32, height: f32, dx: f32, dy: f32) -> f32 {
    let tx: f32 = if abs(dx) > 0.0001 { (width * 0.5) / abs(dx) } else { 1e20 };
    let ty: f32 = if abs(dy) > 0.0001 { (height * 0.5) / abs(dy) } else { 1e20 };
    min(tx, ty)
}

// Edge rubber-band so the handle thumb stays inside at both divider limits.
fn inset_handle(offset: f32, half: f32) -> f32 {
    let margin = min(half, 42.0);
    let threshold = half - margin;
    let abs_off = abs(offset);
    let travel = max(0.0, abs_off - threshold);
    let give = min(margin, 12.0 * travel / (12.0 + travel));
    let sgn: f32 = if offset < 0.0 { -1.0 } else if offset > 0.0 { 1.0 } else { 0.0 };
    sgn * (min(abs_off, threshold) + give)
}

struct ImageCompare {
    id_str: const u8[:] = "image-compare",
    label: const u8[:] = "Compare images",
    has_captions: bool = false,
    before_caption: const u8[:] = "",
    after_caption: const u8[:] = "",
    orientation: CompareOrientation = CompareOrientation.Horizontal,
    ratio: f32 = 1.5,
    value: f32 = 0.5,
    position: kui_ui::Slide = kui_ui::Slide {},
    handle_w: kui_ui::Slide = kui_ui::Slide {},
    handle_h: kui_ui::Slide = kui_ui::Slide {},
    swing: kui_ui::Slide = kui_ui::Slide {},
    bump: kui_ui::Slide = kui_ui::Slide {},
    bump_dir: f32 = 1.0,
    dragging: bool = false,
    hovered: bool = false,
    has_prev_move: bool = false,
    prev_move_val: f32 = 0.5,
    prev_move_t: f64 = 0.0,
    has_last_move: bool = false,
    last_move_val: f32 = 0.5,
    last_move_t: f64 = 0.0,
    changed: bool = false,
}

fn new(label: const u8[:] = "Compare images", id: const u8[:] = "image-compare") -> ImageCompare {
    ImageCompare {
        id_str: id,
        label: label,
        orientation: CompareOrientation.Horizontal,
        ratio: 1.5,
        value: 0.5,
        position: kui_ui::slide_new(0.5),
        handle_w: kui_ui::slide_new(40.0),
        handle_h: kui_ui::slide_new(40.0),
        swing: kui_ui::slide_new(0.0),
        bump: kui_ui::slide_new(0.0),
        bump_dir: 1.0,
        ..
    }
}

fn with_position(st: ImageCompare, val: f32) -> ImageCompare {
    let v = if is_finite_f32(val) { kui_ui::clamp01(val) } else { 0.5 };
    ImageCompare { value: v, position: kui_ui::slide_new(v), ..st }
}

fn with_ratio(st: ImageCompare, width_over_height: f32) -> ImageCompare {
    let r = if is_finite_f32(width_over_height) { kui_ui::clampf(width_over_height, 0.5, 3.0) } else { st.ratio };
    ImageCompare { ratio: r, ..st }
}

fn with_orientation(st: ImageCompare, ori: CompareOrientation) -> ImageCompare {
    let sw: f32 = if ori == CompareOrientation.Vertical { 1.0 } else { 0.0 };
    ImageCompare { orientation: ori, swing: kui_ui::slide_new(sw), ..st }
}

fn with_captions(st: ImageCompare, before: const u8[:], after: const u8[:]) -> ImageCompare {
    ImageCompare { has_captions: true, before_caption: before, after_caption: after, ..st }
}

fn orientation(st: const ImageCompare&) -> CompareOrientation { st.orientation }
fn position(st: const ImageCompare&) -> f32 { st.value }

fn set_orientation(st: ImageCompare&, ori: CompareOrientation, reduced: bool) {
    if st.orientation == ori { return; }
    st.orientation = ori;
    let target: f32 = if ori == CompareOrientation.Vertical { 1.0 } else { 0.0 };
    st.swing.duration(target, 0.45, reduced);
}

fn set_position(st: ImageCompare&, val: f32, reduced: bool) {
    if !is_finite_f32(val) { return; }
    let v = kui_ui::clamp01(val);
    if abs(st.value - v) < 0.0001 { return; }
    st.value = v;
    if st.dragging {
        st.position.reset(v);
    } else {
        st.position.duration(v, 0.26, reduced);
    }
    st.changed = true;
}

fn track_move(st: ImageCompare&, val: f32, now: f64) {
    if st.has_last_move && (now - st.last_move_t) > 0.25 {
        st.has_prev_move = false;
        st.has_last_move = false;
    }
    st.has_prev_move = st.has_last_move;
    st.prev_move_val = st.last_move_val;
    st.prev_move_t = st.last_move_t;
    st.has_last_move = true;
    st.last_move_val = val;
    st.last_move_t = now;
}

fn settle_drag(st: ImageCompare&, now: f64, reduced: bool) {
    var vel: f32 = 0.0;
    if st.has_prev_move && st.has_last_move {
        let dt = (st.last_move_t - st.prev_move_t) as f32;
        if dt > 0.004 && ((now - st.last_move_t) as f32) < 0.15 {
            vel = kui_ui::clampf((st.last_move_val - st.prev_move_val) / dt, -4.0, 4.0);
        }
    }
    st.has_prev_move = false;
    st.has_last_move = false;
    st.position.release(st.value, vel, 0.30, reduced);
}

fn edge_bump(st: ImageCompare&, dir: f32, reduced: bool) {
    if reduced { return; }
    st.bump.reset(1.0);
    st.bump.duration(0.0, 0.24, false);
    st.bump_dir = dir;
}

fn pointer_value(ori: CompareOrientation, x: f32, y: f32, b: kui_ui::Bounds) -> f32 {
    let raw: f32 = if ori == CompareOrientation.Vertical {
        (y - b.origin.y) / max(1.0, b.size.height)
    } else {
        (x - b.origin.x) / max(1.0, b.size.width)
    };
    kui_ui::clamp01(raw)
}

fn render_divider_line(
    ui: kui_ui::Ui&,
    w: f32,
    h: f32,
    pivot_x: f32,
    pivot_y: f32,
    perp_x: f32,
    perp_y: f32,
    dark: bool,
    p: kui::Paint,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let overscan = w + h;
    let ax = pivot_x - perp_x * overscan;
    let ay = pivot_y - perp_y * overscan;
    let bx = pivot_x + perp_x * overscan;
    let by = pivot_y + perp_y * overscan;

    let line_col = if dark { p.ink } else { p.tray };
    let halo_col = kgpui::black().opacity(0.14);

    pb.move_to(kgpui::Point { x: ax, y: ay });
    pb.line_to(kgpui::Point { x: bx, y: by });
    pb.stroke_into(dl, 3.0, halo_col, false);

    pb.reset();
    pb.move_to(kgpui::Point { x: ax, y: ay });
    pb.line_to(kgpui::Point { x: bx, y: by });
    pb.stroke_into(dl, 2.0, line_col, false);

    kui_ui::canvas_el(ui, w, h, dl.vertices)
}

fn render_chevrons(
    ui: kui_ui::Ui&,
    hw: f32,
    hh: f32,
    theta: f32,
    col: kgpui::Hsla,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let cx = hw * 0.5;
    let cy = hh * 0.5;
    let ct = cos(theta);
    let st = sin(theta);
    let spread = kui_ui::clampf((max(hw, hh) - 40.0) / 4.0, 0.0, 4.0);

    // Left chevron: (-3.5, 4), (-7.5, 0), (-3.5, -4) shifted by -spread
    let lx0 = -3.5 - spread; let ly0: f32 = 4.0;
    let lx1 = -7.5 - spread; let ly1: f32 = 0.0;
    let lx2 = -3.5 - spread; let ly2: f32 = -4.0;
    pb.move_to(kgpui::Point { x: cx + lx0 * ct - ly0 * st, y: cy + lx0 * st + ly0 * ct });
    pb.line_to(kgpui::Point { x: cx + lx1 * ct - ly1 * st, y: cy + lx1 * st + ly1 * ct });
    pb.line_to(kgpui::Point { x: cx + lx2 * ct - ly2 * st, y: cy + lx2 * st + ly2 * ct });
    pb.stroke_into(dl, 1.75, col, true);

    // Right chevron: (3.5, 4), (7.5, 0), (3.5, -4) shifted by +spread
    let rx0 = 3.5 + spread; let ry0: f32 = 4.0;
    let rx1 = 7.5 + spread; let ry1: f32 = 0.0;
    let rx2 = 3.5 + spread; let ry2: f32 = -4.0;
    pb.reset();
    pb.move_to(kgpui::Point { x: cx + rx0 * ct - ry0 * st, y: cy + rx0 * st + ry0 * ct });
    pb.line_to(kgpui::Point { x: cx + rx1 * ct - ry1 * st, y: cy + rx1 * st + ry1 * ct });
    pb.line_to(kgpui::Point { x: cx + rx2 * ct - ry2 * st, y: cy + rx2 * st + ry2 * ct });
    pb.stroke_into(dl, 1.75, col, true);

    kui_ui::canvas_el(ui, hw, hh, dl.vertices)
}

fn render(
    st: ImageCompare&,
    ui: kui_ui::Ui&,
    stage_w: f32,
    before_el: kui_ui::El,
    after_el: kui_ui::El,
) -> kui_ui::El {
    let p = kui::paint_get();
    let dark = kui::theme_global().mode == kui::ThemeMode.Dark;
    let reduced = kui::disabled_motion() || ui.reduced_motion;
    let r_surf = kui::surface_radius();
    let now = kui_ui::now_secs();
    let stage_eid = kui_ui::eid_hash(st.id_str);
    let sb = ui.bounds_of(stage_eid);
    let stage_h = max(1.0, stage_w / st.ratio);

    st.changed = false;
    st.hovered = ui.is_hovered(stage_eid);
    let is_vert = st.orientation == CompareOrientation.Vertical;

    // Pointer drag + double-click reset within 0.08 of divider
    var ei: i64 = 0;
    while ei < ui.events.len {
        let uev = ui.events[ei];
        if uev.kind == kui_ui::UiEventKind.MouseDown && uev.button == 1 && sb.size.width > 1.0 && sb.size.height > 1.0 {
            if sb.contains(kui_ui::point(uev.x, uev.y)) {
                let pv = pointer_value(st.orientation, uev.x, uev.y, sb);
                if uev.clicks >= 2 && abs(pv - st.value) < 0.08 {
                    st.dragging = false;
                    st.set_position(0.5, reduced);
                } else {
                    st.dragging = true;
                    st.has_prev_move = false;
                    st.has_last_move = false;
                    ui.set_focus(stage_eid, false);
                    st.track_move(pv, now);
                    st.set_position(pv, reduced);
                }
            }
        } else if uev.kind == kui_ui::UiEventKind.MouseMove && st.dragging && sb.size.width > 1.0 && sb.size.height > 1.0 {
            let pv = pointer_value(st.orientation, uev.x, uev.y, sb);
            st.track_move(pv, now);
            st.set_position(pv, reduced);
        } else if (uev.kind == kui_ui::UiEventKind.MouseUp && uev.button == 1) || uev.cancelled {
            if st.dragging {
                st.dragging = false;
                st.settle_drag(now, reduced);
            }
        }
        ei += 1;
    }
    if !ui.mouse_down_left && st.dragging {
        st.dragging = false;
        st.settle_drag(now, reduced);
    }

    // Native K keyboard navigation when focused
    if ui.is_focused(stage_eid) {
        var kei: i64 = 0;
        while kei < ui.events.len {
            let uev = ui.events[kei];
            if uev.kind == kui_ui::UiEventKind.KeyDown && !uev.ctrl && !uev.alt && !uev.meta {
                let kname = ui.event_key_name(uev);
                let step: f32 = if uev.shift { 0.1 } else { 0.01 };
                var has_target = false;
                var raw_target = st.value;
                if !is_vert && kname == "Left" { raw_target = st.value - step; has_target = true; }
                else if !is_vert && kname == "Right" { raw_target = st.value + step; has_target = true; }
                else if is_vert && kname == "Up" { raw_target = st.value - step; has_target = true; }
                else if is_vert && kname == "Down" { raw_target = st.value + step; has_target = true; }
                else if kname == "PageUp" { raw_target = st.value - 0.1; has_target = true; }
                else if kname == "PageDown" { raw_target = st.value + 0.1; has_target = true; }
                else if kname == "Home" { raw_target = 1.0; has_target = true; }
                else if kname == "End" { raw_target = 0.0; has_target = true; }

                if has_target {
                    let clamped = kui_ui::clamp01(raw_target);
                    if abs(clamped - st.value) < 0.0001 {
                        st.edge_bump(if raw_target > st.value { 1.0 } else { -1.0 }, reduced);
                    } else {
                        st.set_position(clamped, reduced);
                    }
                }
            }
            kei += 1;
        }
    }

    // Handle pill morph targets (40x40 -> 56x36 horiz / 36x56 vert while dragging)
    let tgt_hw: f32 = if st.dragging { if is_vert { 36.0 } else { 56.0 } } else { 40.0 };
    let tgt_hh: f32 = if st.dragging { if is_vert { 56.0 } else { 36.0 } } else { 40.0 };
    st.handle_w.duration(tgt_hw, 0.42, reduced);
    st.handle_h.duration(tgt_hh, 0.42, reduced);

    let frac_raw, p_anim = st.position.value(reduced);
    let sw_raw, s_anim = st.swing.value(reduced);
    let hw_raw, hw_anim = st.handle_w.value(reduced);
    let hh_raw, hh_anim = st.handle_h.value(reduced);
    let bump_raw, b_anim = st.bump.value(reduced);
    if p_anim || s_anim || hw_anim || hh_anim || b_anim {
        ui.request_animation_frame();
    }

    let fraction = kui_ui::clamp01(frac_raw);
    let theta = kui_ui::clamp01(sw_raw) * 1.5707963;
    let dir_x = cos(theta);
    let dir_y = sin(theta);
    let perp_x = -dir_y;
    let perp_y = dir_x;
    let half = chord_half(stage_w, stage_h, dir_x, dir_y);
    let radius = (fraction - 0.5) * 2.0 * half;
    let pivot_x = stage_w * 0.5 + dir_x * radius;
    let pivot_y = stage_h * 0.5 + dir_y * radius;
    let bump_off = 6.0 * bump_raw * st.bump_dir;
    let handle_off = inset_handle(radius + bump_off, half);
    let handle_x = stage_w * 0.5 + dir_x * handle_off;
    let handle_y = stage_h * 0.5 + dir_y * handle_off;

    let hw = max(24.0, hw_raw);
    let hh = max(24.0, hh_raw);

    let line_el = render_divider_line(ui, stage_w, stage_h, pivot_x, pivot_y, perp_x, perp_y, dark, p);
    let chev_el = render_chevrons(ui, hw, hh, theta, p.ink);

    let thumb = kui_ui::div(ui)
        .absolute()
        .left(handle_x - hw * 0.5)
        .top(handle_y - hh * 0.5)
        .w(hw)
        .h(hh)
        .rounded_full()
        .bg(p.tray)
        .border_1()
        .border_color(if st.hovered || st.dragging { p.faint } else { p.line })
        .shadow(kui_ui::box_shadow(kgpui::black().opacity(0.22), kui_ui::point(0.0, 8.0), 22.0))
        .flex_row()
        .items_center()
        .justify_center()
        .child(chev_el);

    let clip_w = if is_vert { stage_w } else { stage_w * fraction };
    let clip_h = if is_vert { stage_h * fraction } else { stage_h };

    let pct_after = round(100.0 - st.value * 100.0) as i64;
    var aria_val: u8[..24] = [];
    format(aria_val, pct_after, "% after");

    let focused = ui.is_focused(stage_eid);
    let border_overlay = kui_ui::div(ui)
        .absolute()
        .inset_0()
        .rounded(r_surf)
        .border_1()
        .border_color(if focused { p.bright.opacity(0.55) } else { p.ink.opacity(0.08) });

    var stage = kui_ui::div(ui)
        .id_u64(stage_eid)
        .role(kgpui::Role.Slider)
        .aria_label(st.label)
        .aria_value(aria_val)
        .aria_min_numeric_value(0.0)
        .aria_max_numeric_value(100.0)
        .aria_numeric_value(st.value * 100.0)
        .tab_index(0)
        .relative()
        .w(stage_w)
        .h(stage_h)
        .rounded(r_surf)
        .overflow_hidden()
        .cursor(if is_vert { kgpui::CursorStyle.ResizeUpDown } else { kgpui::CursorStyle.ResizeLeftRight })
        .focus_ring(p.focus)
        .child(
            kui_ui::div(ui)
                .absolute().top(0.0).left(0.0).w(stage_w).h(stage_h)
                .child(after_el),
        )
        .child(
            kui_ui::div(ui)
                .absolute().top(0.0).left(0.0).w(clip_w).h(clip_h).overflow_hidden()
                .child(kui_ui::div(ui).w(stage_w).h(stage_h).child(before_el)),
        )
        .child(
            kui_ui::div(ui)
                .absolute().top(0.0).left(0.0).w(stage_w).h(stage_h)
                .child(line_el),
        )
        .child(thumb)
        .child(border_overlay);

    if st.has_captions {
        let before_w = kui::label_advance(st.before_caption, 12.0) + 20.0;
        let after_w = kui::label_advance(st.after_caption, 12.0) + 20.0;
        let span = if is_vert { stage_h } else { stage_w };
        let before_room = fraction * span - (12.0 + before_w + 8.0);
        let after_room = span - 12.0 - after_w - 8.0 - fraction * span;
        let before_alpha = kui_ui::clamp01(before_room / 28.0);
        let after_alpha = kui_ui::clamp01(after_room / 28.0);

        let before_badge = kui_ui::div(ui)
            .absolute().top(12.0).left(12.0)
            .px_pad(10.0).py_pad(3.0)
            .rounded_full()
            .bg(p.panel.opacity(0.74))
            .opacity(before_alpha)
            .child(
                kui_ui::text_el(ui, st.before_caption)
                    .text_size(12.0).line_height(17.0).font_medium().text_color(p.ink).whitespace_nowrap()
            );

        var after_badge = kui_ui::div(ui)
            .absolute()
            .px_pad(10.0).py_pad(3.0)
            .rounded_full()
            .bg(p.panel.opacity(0.74))
            .opacity(after_alpha)
            .child(
                kui_ui::text_el(ui, st.after_caption)
                    .text_size(12.0).line_height(17.0).font_medium().text_color(p.ink).whitespace_nowrap()
            );
        if is_vert {
            after_badge = after_badge.bottom(12.0).left(12.0);
        } else {
            after_badge = after_badge.top(12.0).right(12.0);
        }
        stage = stage.child(before_badge).child(after_badge);
    }

    stage
}

// --- Demo artwork & story chrome (lives strictly in demo(), never in reusable render()) ---

fn fill_r(dl: kui_ui::DrawList&, pb: kui_ui::PathBuilder&, x: f32, y: f32, w: f32, h: f32, col: kgpui::Hsla) {
    pb.reset();
    pb.add_rect(x, y, w, h);
    pb.fill_into(dl, col);
}

fn fill_rr(dl: kui_ui::DrawList&, pb: kui_ui::PathBuilder&, x: f32, y: f32, w: f32, h: f32, r: f32, col: kgpui::Hsla) {
    pb.reset();
    pb.add_rounded_rect(x, y, w, h, r, r);
    pb.fill_into(dl, col);
}

fn paint_living_room(dl: kui_ui::DrawList&, w: f32, h: f32, graded: bool) {
    var pb = kui_ui::PathBuilder { .. };
    let wall_top = if graded { kui_ui::rgb(0x414f43) } else { kui_ui::rgb(0x5d6569) };
    let wall_bot = if graded { kui_ui::rgb(0x2d3a31) } else { kui_ui::rgb(0x4e565a) };
    let floor_col = if graded { kui_ui::rgb(0x8a6443) } else { kui_ui::rgb(0x6e6a64) };
    let floor_plank = if graded { kui_ui::rgb(0x6d4c30) } else { kui_ui::rgb(0x5c5954) };
    let window_sky = if graded { kui_ui::rgb(0xf8ddb2) } else { kui_ui::rgb(0xcbd3d9) };
    let window_frame = if graded { kui_ui::rgb(0xe8dfd1) } else { kui_ui::rgb(0xbec2c4) };
    let sofa_base = if graded { kui_ui::rgb(0xc88d59) } else { kui_ui::rgb(0x88817a) };
    let sofa_shadow = if graded { kui_ui::rgb(0x9a6539) } else { kui_ui::rgb(0x6c6762) };
    let cushion_a = if graded { kui_ui::rgb(0xd86f49) } else { kui_ui::rgb(0x91837d) };
    let cushion_b = if graded { kui_ui::rgb(0xe8c996) } else { kui_ui::rgb(0xa8a59f) };
    let rug_col = if graded { kui_ui::rgb(0xddd0ba) } else { kui_ui::rgb(0x9e9d9a) };
    let rug_stripe = if graded { kui_ui::rgb(0xb69c79) } else { kui_ui::rgb(0x878784) };
    let plant_leaf = if graded { kui_ui::rgb(0x3b6e44) } else { kui_ui::rgb(0x5c6960) };
    let pot_col = if graded { kui_ui::rgb(0xb86242) } else { kui_ui::rgb(0x7c7470) };
    let lamp_glow = if graded { kui_ui::rgba(0xffd99388) } else { kui_ui::rgba(0xd9dfe436) };
    let lamp_shade = if graded { kui_ui::rgb(0xf5e5c8) } else { kui_ui::rgb(0xc0c4c7) };

    let horizon = h * 0.68;
    var wi: i64 = 0;
    while wi < 8 {
        let t = wi / 7.0;
        let band_y = horizon * (wi / 8.0);
        let band_h = horizon / 8.0 + 1.0;
        fill_r(dl, pb, 0.0, band_y, w, band_h, kui_ui::mix_color(wall_top, wall_bot, t));
        wi += 1;
    }
    fill_r(dl, pb, 0.0, horizon - 10.0, w, 10.0, kui_ui::mix_color(wall_bot, window_frame, 0.25));
    fill_r(dl, pb, 0.0, horizon, w, h - horizon, floor_col);
    var fi: i64 = 1;
    while fi < 6 {
        let py = horizon + (h - horizon) * (fi / 6.0);
        fill_r(dl, pb, 0.0, py, w, 1.5, floor_plank.opacity(0.45));
        fi += 1;
    }

    let wx = w * 0.07; let wy = h * 0.10; let ww = w * 0.22; let wh = h * 0.48;
    fill_rr(dl, pb, wx - 4.0, wy - 4.0, ww + 8.0, wh + 8.0, 3.0, window_frame);
    fill_r(dl, pb, wx, wy, ww, wh, window_sky);
    if graded { fill_r(dl, pb, wx, wy + wh * 0.55, ww, wh * 0.45, kui_ui::rgb(0xf5c886)); }
    fill_r(dl, pb, wx + ww * 0.5 - 2.0, wy, 4.0, wh, window_frame);
    fill_r(dl, pb, wx, wy + wh * 0.48 - 2.0, ww, 4.0, window_frame);

    let beam_col = if graded { kui_ui::rgba(0xffe1a638) } else { kui_ui::rgba(0xd9e1e816) };
    pb.reset();
    pb.move_to(kgpui::Point { x: wx + ww, y: wy + 8.0 });
    pb.line_to(kgpui::Point { x: w * 0.68, y: horizon + (h - horizon) * 0.62 });
    pb.line_to(kgpui::Point { x: w * 0.34, y: h });
    pb.line_to(kgpui::Point { x: wx, y: wy + wh });
    pb.close();
    pb.fill_into(dl, beam_col);

    let ax = w * 0.42; let ay = h * 0.13; let aw = w * 0.24; let ah = h * 0.26;
    fill_rr(dl, pb, ax - 4.0, ay - 4.0, aw + 8.0, ah + 8.0, 2.0, kui_ui::rgb(0x28231f));
    fill_r(dl, pb, ax, ay, aw, ah, if graded { kui_ui::rgb(0xf2e7d5) } else { kui_ui::rgb(0xbcc0c2) });
    fill_rr(dl, pb, ax + aw * 0.16, ay + ah * 0.18, aw * 0.44, ah * 0.64, aw * 0.22, if graded { kui_ui::rgb(0xc66b47) } else { kui_ui::rgb(0x888380) });
    fill_rr(dl, pb, ax + aw * 0.48, ay + ah * 0.38, aw * 0.36, ah * 0.44, 4.0, if graded { kui_ui::rgb(0x2e4c44) } else { kui_ui::rgb(0x646c69) });

    let rx = w * 0.24; let ry = horizon + (h - horizon) * 0.18; let rw = w * 0.54; let rh = (h - horizon) * 0.62;
    fill_rr(dl, pb, rx, ry, rw, rh, 6.0, rug_col);
    fill_r(dl, pb, rx + 14.0, ry + 10.0, rw - 28.0, 4.0, rug_stripe);
    fill_r(dl, pb, rx + 14.0, ry + rh - 14.0, rw - 28.0, 4.0, rug_stripe);

    let sx = w * 0.33; let sy = horizon - h * 0.20; let sw = w * 0.42; let sh = h * 0.26;
    fill_r(dl, pb, sx + 14.0, sy + sh - 4.0, 5.0, 18.0, kui_ui::rgb(0x2f251e));
    fill_r(dl, pb, sx + sw - 19.0, sy + sh - 4.0, 5.0, 18.0, kui_ui::rgb(0x2f251e));
    fill_rr(dl, pb, sx + 8.0, sy, sw - 16.0, sh * 0.68, 10.0, sofa_shadow);
    fill_rr(dl, pb, sx + 10.0, sy + sh * 0.42, (sw - 24.0) * 0.5, sh * 0.38, 7.0, sofa_base);
    fill_rr(dl, pb, sx + sw * 0.5 + 2.0, sy + sh * 0.42, (sw - 24.0) * 0.5, sh * 0.38, 7.0, sofa_base);
    fill_rr(dl, pb, sx, sy + sh * 0.26, 18.0, sh * 0.62, 7.0, sofa_base);
    fill_rr(dl, pb, sx + sw - 18.0, sy + sh * 0.26, 18.0, sh * 0.62, 7.0, sofa_base);
    fill_rr(dl, pb, sx + 4.0, sy + sh * 0.72, sw - 8.0, sh * 0.22, 4.0, sofa_shadow);
    fill_rr(dl, pb, sx + 20.0, sy + sh * 0.22, 28.0, 26.0, 6.0, cushion_a);
    fill_rr(dl, pb, sx + sw - 52.0, sy + sh * 0.24, 30.0, 24.0, 6.0, cushion_b);

    let tx = w * 0.43; let ty = horizon + (h - horizon) * 0.22; let tw = w * 0.22; let th = h * 0.08;
    fill_r(dl, pb, tx + tw * 0.24, ty + th * 0.7, 4.0, 22.0, kui_ui::rgb(0x3a2a1e));
    fill_r(dl, pb, tx + tw * 0.72, ty + th * 0.7, 4.0, 22.0, kui_ui::rgb(0x3a2a1e));
    fill_rr(dl, pb, tx, ty, tw, th, th * 0.45, if graded { kui_ui::rgb(0x6d472c) } else { kui_ui::rgb(0x5b5550) });
    fill_rr(dl, pb, tx + tw * 0.58, ty - 9.0, 12.0, 11.0, 2.0, if graded { kui_ui::rgb(0xe8dfd0) } else { kui_ui::rgb(0xb8bcbd) });

    let px = w * 0.83; let py = horizon - h * 0.03;
    fill_rr(dl, pb, px - 16.0, py, 32.0, 34.0, 5.0, pot_col);
    fill_r(dl, pb, px - 2.0, py - 46.0, 4.0, 48.0, kui_ui::rgb(0x4b3b2d));
    fill_rr(dl, pb, px - 28.0, py - 58.0, 26.0, 18.0, 9.0, plant_leaf);
    fill_rr(dl, pb, px + 2.0, py - 66.0, 28.0, 20.0, 10.0, plant_leaf);
    fill_rr(dl, pb, px - 18.0, py - 84.0, 30.0, 22.0, 11.0, kui_ui::mix_color(plant_leaf, window_sky, 0.14));

    let lx = w * 0.26; let ly = h * 0.24;
    fill_rr(dl, pb, lx - 34.0, ly - 16.0, 68.0, 68.0, 34.0, lamp_glow);
    fill_r(dl, pb, lx - 1.5, ly + 22.0, 3.0, horizon - ly + 6.0, if graded { kui_ui::rgb(0xc39c58) } else { kui_ui::rgb(0x888b8d) });
    fill_rr(dl, pb, lx - 14.0, horizon + 26.0, 28.0, 6.0, 3.0, if graded { kui_ui::rgb(0xa98445) } else { kui_ui::rgb(0x747779) });
    pb.reset();
    pb.move_to(kgpui::Point { x: lx - 14.0, y: ly });
    pb.line_to(kgpui::Point { x: lx + 14.0, y: ly });
    pb.line_to(kgpui::Point { x: lx + 22.0, y: ly + 24.0 });
    pb.line_to(kgpui::Point { x: lx - 22.0, y: ly + 24.0 });
    pb.close();
    pb.fill_into(dl, lamp_shade);
}

fn render_scene_el(ui: kui_ui::Ui&, w: f32, h: f32, graded: bool) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    paint_living_room(dl, w, h, graded);
    kui_ui::canvas_el(ui, w, h, dl.vertices)
}

fn rotate_ccw_icon(ui: kui_ui::Ui&, ink: kgpui::Hsla) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    var first = true;
    var deg: f32 = 170.0;
    while deg >= -80.5 {
        let a = deg * 0.017453292;
        let pt = kgpui::Point { x: 8.0 + 6.0 * cos(a), y: 8.0 + 6.0 * sin(a) };
        if first { pb.move_to(pt); first = false; } else { pb.line_to(pt); }
        deg -= 10.0;
    }
    pb.stroke_into(dl, 1.75, ink, true);
    pb.reset();
    pb.move_to(kgpui::Point { x: 2.0, y: 9.0 });
    pb.line_to(kgpui::Point { x: 2.0, y: 4.5 });
    pb.line_to(kgpui::Point { x: 6.5, y: 4.5 });
    pb.stroke_into(dl, 1.75, ink, true);
    kui_ui::canvas_el(ui, 16.0, 16.0, dl.vertices)
}

var g_compare: ImageCompare = ImageCompare {};
var g_compare_session: i64 = -1;

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r_surf = kui::surface_radius();
    let reduced = kui::disabled_motion() || ui.reduced_motion;
    let orient_h_eid = kui_ui::eid_hash("compare-orient-h");
    let orient_v_eid = kui_ui::eid_hash("compare-orient-v");
    let center_eid = kui_ui::eid_hash("compare-center");

    let fresh = ui.begin_demo("demo:image-compare:session", false) || g_compare_session != ui.kg_session_id;
    if fresh {
        g_compare = new("Living room, raw and graded", "image-compare");
        g_compare_session = ui.kg_session_id;
    }
    g_compare.label = kui::tr(ui, "Living room, raw and graded", "客厅，原图与成片对比");
    g_compare.has_captions = true;
    g_compare.before_caption = kui::tr(ui, "Before", "之前");
    g_compare.after_caption = kui::tr(ui, "After", "之后");

    if ui.was_clicked(orient_h_eid) { g_compare.set_orientation(CompareOrientation.Horizontal, reduced); }
    if ui.was_clicked(orient_v_eid) { g_compare.set_orientation(CompareOrientation.Vertical, reduced); }
    if ui.was_clicked(center_eid) { g_compare.set_position(0.5, reduced); }

    let stage_w = kui_ui::clampf(ui.viewport_w - 40.0, 240.0, 540.0);
    let stage_h = stage_w / g_compare.ratio;
    let before_el = render_scene_el(ui, stage_w, stage_h, false);
    let after_el = render_scene_el(ui, stage_w, stage_h, true);
    let stage = g_compare.render(ui, stage_w, before_el, after_el);

    let is_vert = g_compare.orientation == CompareOrientation.Vertical;
    let seg_h = kui_ui::div(ui)
        .id_u64(orient_h_eid)
        .role(kgpui::Role.Button)
        .aria_label(kui::tr(ui, "Side by side", "并排对比"))
        .aria_toggled(if !is_vert { kgpui::Toggled.True } else { kgpui::Toggled.False })
        .selected(!is_vert)
        .tab_index(0)
        .h(28.0).px_pad(10.0).rounded(r_surf)
        .bg(if !is_vert { p.panel } else { kgpui::transparent_black() })
        .border_1().border_color(if !is_vert { p.line } else { kgpui::transparent_black() })
        .flex_row().items_center().justify_center()
        .cursor_pointer().focus_ring(p.focus)
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "Side by side", "并排对比"))
                .text_size(12.0)
                .font_weight(if !is_vert { kui_ui::FontWeight.Medium } else { kui_ui::FontWeight.Regular })
                .text_color(if !is_vert { p.ink } else { p.secondary })
                .whitespace_nowrap()
        );

    let seg_v = kui_ui::div(ui)
        .id_u64(orient_v_eid)
        .role(kgpui::Role.Button)
        .aria_label(kui::tr(ui, "Stacked", "上下对比"))
        .aria_toggled(if is_vert { kgpui::Toggled.True } else { kgpui::Toggled.False })
        .selected(is_vert)
        .tab_index(0)
        .h(28.0).px_pad(10.0).rounded(r_surf)
        .bg(if is_vert { p.panel } else { kgpui::transparent_black() })
        .border_1().border_color(if is_vert { p.line } else { kgpui::transparent_black() })
        .flex_row().items_center().justify_center()
        .cursor_pointer().focus_ring(p.focus)
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "Stacked", "上下对比"))
                .text_size(12.0)
                .font_weight(if is_vert { kui_ui::FontWeight.Medium } else { kui_ui::FontWeight.Regular })
                .text_color(if is_vert { p.ink } else { p.secondary })
                .whitespace_nowrap()
        );

    let orient_ctrl = kui_ui::div(ui)
        .h(34.0).p(2.0).rounded(r_surf)
        .bg(p.tray).border_1().border_color(p.line)
        .flex_row().items_center().gap(2.0).flex_none()
        .child(seg_h).child(seg_v);

    let center_lbl = kui::tr(ui, "Center", "居中");
    let center_btn = kui::face(ui, "compare-center", center_lbl, 44.0, r_surf, kui::Tone.Surface)
        .px_pad(12.0).gap(6.0)
        .border_1().border_color(p.line)
        .hover_bg(p.hover)
        .child(rotate_ccw_icon(ui, p.ink))
        .child(kui_ui::text_el(ui, center_lbl).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap());

    let bar = kui_ui::div(ui)
        .w(stage_w)
        .flex_row().flex_wrap().items_center().justify_between()
        .gap_x(16.0).gap_y(12.0)
        .child(
            kui_ui::div(ui).flex_col().gap(2.0)
                .child(kui_ui::text_el(ui, kui::tr(ui, "Living room", "客厅")).text_size(14.0).font_medium().text_color(p.ink))
                .child(kui_ui::text_el(ui, kui::tr(ui, "Raw capture and final grade", "原始拍摄与最终调色")).text_size(12.0).text_color(p.faint))
        )
        .child(
            kui_ui::div(ui).flex_row().flex_wrap().items_center().gap(8.0)
                .child(orient_ctrl)
                .child(center_btn)
        );

    kui_ui::div(ui)
        .w_full()
        .min_h(520.0)
        .p(20.0)
        .bg(p.stage)
        .text_color(p.ink)
        .flex_col()
        .items_center()
        .justify_center()
        .child(
            kui_ui::div(ui)
                .w(stage_w)
                .flex_col()
                .gap(12.0)
                .child(stage)
                .child(bar),
        )
}
