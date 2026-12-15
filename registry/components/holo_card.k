// HoloCard — A two-sided 5:7 holographic collectible membership card with 900px 3D perspective,
// pointer-driven tilt & iridescent foil/glitter illumination, and reversible Y-axis flip.
// Source-to-source pure-K port of KUI registry/src/components/holo_card.rs
// and apps/story/src/extra_story/holo_card.rs.

namespace kui_holo_card;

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
import primitives.brand_mark;

let PERSPECTIVE: f32 = 900.0;
let CARD_W: f32 = 290.0;
let CARD_H: f32 = 406.0;
let MAX_TILT_DEG: f32 = 14.0;

fn is_reduced(ui: const kui_ui::Ui&) -> bool {
    kui::disabled_motion() || ui.reduced_motion
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

// Analytic underdamped spring matching holo_card.rs `Spring`.
struct UnderdampedSpring {
    from: f32 = 0.0,
    target: f32 = 0.0,
    velocity: f32 = 0.0,
    start_secs: f64 = -1.0,
    omega: f32 = 16.0,
    damping: f32 = 0.72,
}

fn spring_new(omega: f32, damping: f32) -> UnderdampedSpring {
    UnderdampedSpring { from: 0.0, target: 0.0, velocity: 0.0, start_secs: -1.0, omega: omega, damping: damping }
}

fn spring_reset(s: UnderdampedSpring&, v: f32) {
    s.from = v;
    s.target = v;
    s.velocity = 0.0;
    s.start_secs = -1.0;
}

fn spring_sample(s: UnderdampedSpring, now: f64) -> f32, f32, bool {
    if s.start_secs < 0.0 {
        return s.target, 0.0, false;
    }
    var t = (now - s.start_secs) as f32;
    if t < 0.0 { t = 0.0; }
    let decay = s.omega * s.damping;
    let freq = s.omega * sqrt(max(0.0001, 1.0 - s.damping * s.damping));
    let a = s.from - s.target;
    let b = (s.velocity + decay * a) / freq;
    let sv = sin(t * freq);
    let cv = cos(t * freq);
    let env = exp(-decay * t);
    let wave = a * cv + b * sv;
    let delta = env * wave;
    let vel = env * (freq * (-a * sv + b * cv) - decay * wave);
    if (abs(delta) < 0.001 && abs(vel) < 0.012) || t > 1.4 {
        return s.target, 0.0, false;
    }
    return s.target + delta, vel, true;
}

fn spring_set(s: UnderdampedSpring&, target: f32, now: f64) {
    if abs(s.target - target) < 0.0001 { return; }
    let pos, vel, _ = spring_sample(s, now);
    s.from = pos;
    s.velocity = vel;
    s.target = target;
    s.start_secs = now;
}

// 3D perspective surface projection in local [0, 1] x [0, 1] card coordinates.
struct HoloSurface {
    w: f32,
    h: f32,
    pad_x: f32,
    pad_y: f32,
    radius: f32,
    sin_y: f32,
    cos_y: f32,
    sin_x: f32,
    cos_x: f32,
    lift: f32,
}

fn holo_surface(w: f32, h: f32, pad_x: f32, pad_y: f32, radius: f32, yaw: f32, pitch: f32, lift: f32) -> HoloSurface {
    HoloSurface {
        w: w,
        h: h,
        pad_x: pad_x,
        pad_y: pad_y,
        radius: radius,
        sin_y: sin(yaw),
        cos_y: cos(yaw),
        sin_x: sin(pitch),
        cos_x: cos(pitch),
        lift: lift,
    }
}

fn project(surf: HoloSurface, u: f32, v: f32) -> kgpui::Point {
    let x = surf.w * (u - 0.5);
    let y = surf.h * (v - 0.5);
    let z = -x * surf.sin_y;
    let depth = y * surf.sin_x + z * surf.cos_x;
    let persp = PERSPECTIVE / max(1.0, PERSPECTIVE - depth);
    kgpui::Point {
        x: surf.pad_x + surf.w * 0.5 + x * surf.cos_y * persp,
        y: surf.pad_y + surf.h * 0.5 + (y * surf.cos_x - z * surf.sin_x) * persp - surf.lift,
    }
}

fn clip_uv(surf: HoloSurface, u_in: f32, v_in: f32) -> f32, f32 {
    let rx = min(0.5, surf.radius / max(1.0, surf.w));
    let ry = min(0.5, surf.radius / max(1.0, surf.h));
    let u = kui_ui::clamp01(u_in);
    let v = kui_ui::clamp01(v_in);
    if rx <= 0.0001 || ry <= 0.0001 { return u, v; }
    let cx = kui_ui::clampf(u, rx, 1.0 - rx);
    let cy = kui_ui::clampf(v, ry, 1.0 - ry);
    let du = (u - cx) / rx;
    let dv = (v - cy) / ry;
    let len = max(1.0, sqrt(du * du + dv * dv));
    return cx + (u - cx) / len, cy + (v - cy) / len;
}

fn trace_card_outline(pb: kui_ui::PathBuilder&, surf: HoloSurface) {
    let rx = min(0.5, surf.radius / max(1.0, surf.w));
    let ry = min(0.5, surf.radius / max(1.0, surf.h));
    let cx: f32[4] = [1.0 - rx, 1.0 - rx, rx, rx];
    let cy: f32[4] = [ry, 1.0 - ry, 1.0 - ry, ry];
    var first = true;
    for ci in 0..4 {
        // 0..=8 (9 points per corner) matching holo_card.rs
        for step in 0..9 {
            let a: f32 = ((ci - 1.0) + step / 8.0) * PI * 0.5;
            let pt = project(surf, cx[ci] + cos(a) * rx, cy[ci] + sin(a) * ry);
            if first { pb.move_to(pt); first = false; } else { pb.line_to(pt); }
        }
    }
    pb.close();
}

fn fill_projected_band(
    dl: kui_ui::DrawList&,
    pb: kui_ui::PathBuilder&,
    surf: HoloSurface,
    u0: f32,
    v0: f32,
    u1: f32,
    v1: f32,
    col: kgpui::Hsla,
) {
    let cu0, cv0 = clip_uv(surf, u0, v0);
    let cu1, cv1 = clip_uv(surf, u1, v0);
    let cu2, cv2 = clip_uv(surf, u1, v1);
    let cu3, cv3 = clip_uv(surf, u0, v1);
    pb.reset();
    pb.move_to(project(surf, cu0, cv0));
    pb.line_to(project(surf, cu1, cv1));
    pb.line_to(project(surf, cu2, cv2));
    pb.line_to(project(surf, cu3, cv3));
    pb.close();
    pb.fill_into(dl, col);
}

// Fill an angled linear gradient across the 3D-projected rounded card surface.
fn fill_projected_angled_gradient(
    dl: kui_ui::DrawList&,
    pb: kui_ui::PathBuilder&,
    surf: HoloSurface,
    angle_deg: f32,
    c0: kgpui::Hsla,
    c1: kgpui::Hsla,
    steps: i64,
) {
    let rad = radians(angle_deg);
    let dx = sin(rad);
    let dy = -cos(rad);
    let cols = steps;
    let rows = steps;
    var r: i64 = 0;
    while r < rows {
        let v0 = r / (rows * 1.0);
        let v1 = (r + 1) / (rows * 1.0);
        let vm = (v0 + v1) * 0.5;
        var c: i64 = 0;
        while c < cols {
            let u0 = c / (cols * 1.0);
            let u1 = (c + 1) / (cols * 1.0);
            let um = (u0 + u1) * 0.5;
            let t = kui_ui::clamp01(0.5 + (um - 0.5) * dx + (vm - 0.5) * dy);
            let col = kui_ui::mix_color(c0, c1, t);
            if col.a > 0.003 {
                fill_projected_band(dl, pb, surf, u0, v0, u1, v1, col);
            }
            c += 1;
        }
        r += 1;
    }
}

// Render the 3D-projected front or back card face + shadow + iridescent foil + 126 glitter flecks + specular gleam.
fn render_holo_canvas(
    ui: kui_ui::Ui&,
    surf: HoloSurface,
    total_w: f32,
    total_h: f32,
    back_visible: bool,
    light_x: f32,
    light_y: f32,
    tilt_x: f32,
    tilt_y: f32,
    sweep: f32,
    intensity: f32,
    reduced_motion: bool,
    reduced_transparency: bool,
    show_focus_ring: bool,
    focus_col: kgpui::Hsla,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let p = kui::paint_get();

    // 1. Soft multi-ring perspective drop shadow shifting opposite to tilt
    let sh_dx = -tilt_x * 12.0;
    let sh_dy = 13.0 - tilt_y * 10.0 + surf.lift;
    for si in 0..5 {
        let frac = (5 - si) as f32;
        let expand = frac * 4.2;
        let alpha = 0.025 + (si as f32) * 0.028;
        var sh_surf = surf;
        sh_surf.pad_x += sh_dx - expand;
        sh_surf.pad_y += sh_dy - expand;
        sh_surf.w += expand * 2.0;
        sh_surf.h += expand * 2.0;
        pb.reset();
        trace_card_outline(pb, sh_surf);
        pb.fill_into(dl, kgpui::black().opacity(alpha));
    }

    // Solid panel base under translucent washes
    pb.reset();
    trace_card_outline(pb, surf);
    pb.fill_into(dl, p.panel);

    // 2. Base face fill (exact upstream extra_story/holo_card.rs artwork)
    if !back_visible {
        pb.reset();
        trace_card_outline(pb, surf);
        pb.fill_into(dl, kui_ui::rgb(0x88cba0));

        let cols = 10;
        let c_left = kui_ui::rgb(0x7adf8f);
        let c_right = kui_ui::rgb(0x9ab9b1);
        for ci in 0..cols {
            let u0 = (ci as f32) / cols;
            let u1 = ((ci + 1) as f32) / cols;
            let col = kui_ui::mix_color(c_left, c_right, (u0 + u1) * 0.5);
            fill_projected_band(dl, pb, surf, u0, 0.0, u1, 0.72, col);
        }

        // 119 deg magenta iridescent wash (#e270dc ramping cleanly to 1.0 across top-right)
        let mag = kui_ui::rgb(0xe270dc);
        fill_projected_angled_gradient(dl, pb, surf, 119.0, mag.opacity(0.0), mag.opacity(0.92), 6);

        // Dark bottom vignette (#111111 @ 0.0 at v=0.35 -> #101011 @ 1.0 at v=0.67..1.0)
        let dark_base = kui_ui::rgb(0x101011);
        let v_steps = 12;
        for vi in 0..v_steps {
            let v0 = 0.34 + ((vi as f32) / v_steps) * 0.66;
            let v1 = 0.34 + (((vi + 1) as f32) / v_steps) * 0.66;
            let vm = (v0 + v1) * 0.5;
            let a = kui_ui::clamp01((vm - 0.35) / 0.32);
            fill_projected_band(dl, pb, surf, 0.0, v0, 1.0, v1, dark_base.opacity(a));
        }

        // "Pro" pill capsule (32 points, top-right)
        pb.reset();
        for pi in 0..32 {
            let ang = ((pi as f32) / 32.0) * TAU;
            let cx_p = if cos(ang) >= 0.0 { 259.5 } else { 241.5 };
            let pt = project(surf, (cx_p + cos(ang) * 10.5) / CARD_W, (32.0 + sin(ang) * 10.5) / CARD_H);
            if pi == 0 { pb.move_to(pt); } else { pb.line_to(pt); }
        }
        pb.close();
        pb.fill_into(dl, kui_ui::rgb(0xf6f4f7).opacity(0.92));

        // 1.0px horizontal divider rule at y = 335 / 406
        pb.reset();
        pb.move_to(project(surf, 20.0 / CARD_W, 334.5 / CARD_H));
        pb.line_to(project(surf, 270.0 / CARD_W, 334.5 / CARD_H));
        pb.line_to(project(surf, 270.0 / CARD_W, 335.5 / CARD_H));
        pb.line_to(project(surf, 20.0 / CARD_W, 335.5 / CARD_H));
        pb.close();
        pb.fill_into(dl, kgpui::white().opacity(0.15));
    } else {
        // Back face: 145 deg obsidian (#141414 -> #0e0f10) + 20 deg subtle sage tint (#52704f @ 0.10)
        fill_projected_angled_gradient(dl, pb, surf, 145.0, kui_ui::rgb(0x141414), kui_ui::rgb(0x0e0f10), 6);
        fill_projected_angled_gradient(dl, pb, surf, 20.0, kui_ui::rgb(0x52704f).opacity(0.10), kui_ui::rgb(0x52704f).opacity(0.0), 6);
    }

    // 3. Holographic Illumination: 118+30x deg rainbow foil + 126 glitter flecks + 7 concentric specular ovals
    if intensity > 0.0 {
        let shine = min(1.0, 0.35 + 0.44 * (abs(light_x) + abs(light_y)) + sweep * 0.45) * intensity;
        let cx = kui_ui::clamp01(0.5 + light_x * 0.48 + sweep * tilt_x * 0.14);
        let cy = kui_ui::clamp01(0.5 + light_y * 0.48);

        if !reduced_transparency {
            let hue_raw = 0.78 + light_x * 0.22 + light_y * 0.16 + sweep * 0.33;
            let hue = hue_raw - floor(hue_raw);
            let hue2 = (hue + 0.43) - floor(hue + 0.43);
            fill_projected_angled_gradient(
                dl,
                pb,
                surf,
                118.0 + light_x * 30.0,
                kui_ui::hsla(hue, 0.62, 0.77, 0.18 * shine),
                kui_ui::hsla(hue2, 0.64, 0.74, 0.22 * shine),
                6,
            );
        }

        // 126 holographic diamond glitter flecks near light center (cx, cy)
        if !reduced_motion && !reduced_transparency {
            let fl_col = kgpui::white().opacity(shine * 0.42);
            for i in 0..126 {
                let u = ((i * 69 + 17) % 131) / 131.0 - tilt_x * 0.02;
                let v = ((i * 41 + 39) % 137) / 137.0 - tilt_y * 0.02;
                let dist = sqrt((u - cx) * (u - cx) + (v - cy) * (v - cy));
                if dist < 0.33 && u > 0.025 && u < 0.975 && v > 0.025 && v < 0.975 {
                    let ctr = project(surf, u, v);
                    let rad = (1.0 - dist / 0.33) * (0.55 + (i % 3) * 0.22);
                    pb.reset();
                    pb.move_to(kgpui::Point { x: ctr.x - rad, y: ctr.y });
                    pb.line_to(kgpui::Point { x: ctr.x, y: ctr.y - rad });
                    pb.line_to(kgpui::Point { x: ctr.x + rad, y: ctr.y });
                    pb.line_to(kgpui::Point { x: ctr.x, y: ctr.y + rad });
                    pb.close();
                    pb.fill_into(dl, fl_col);
                }
            }
        }

        // 7 concentric specular gleam ovals (0.019 opacity matching holo_card.rs)
        let gleam_col = kgpui::white().opacity(shine * 0.019);
        for gi in 0..7 {
            let ring = (7 - gi) as f32;
            let rad = ring * 0.076;
            pb.reset();
            for j in 0..24 {
                let ang = ((j as f32) / 24.0) * TAU;
                let cu, cv = clip_uv(surf, cx + rad * cos(ang), cy + rad * sin(ang) * 0.78);
                let pt = project(surf, cu, cv);
                if j == 0 { pb.move_to(pt); } else { pb.line_to(pt); }
            }
            pb.close();
            pb.fill_into(dl, gleam_col);
        }
    }

    // 3D projected 2px keyboard focus ring when keyboard-focused
    if show_focus_ring {
        pb.reset();
        trace_card_outline(pb, surf);
        pb.stroke_into(dl, 2.0, focus_col, true);
    }

    kui_ui::canvas_el(ui, total_w, total_h, dl.vertices)
}

struct State {
    id_str: const u8[:] = "membership-card",
    label: const u8[:] = "",
    width_px: f32 = CARD_W,
    max_tilt: f32 = MAX_TILT_DEG,
    intensity: f32 = 1.0,
    has_back: bool = true,
    reduced_transparency: bool = false,
    controlled: bool = false,
    flipped: bool = false,
    event_emitted: bool = false,
    event_flipped: bool = false,
    device_tilt_x: f32 = 0.0,
    device_tilt_y: f32 = 0.0,
    has_device_tilt: bool = false,
    turn: UnderdampedSpring = UnderdampedSpring {},
    tilt_x: UnderdampedSpring = UnderdampedSpring {},
    tilt_y: UnderdampedSpring = UnderdampedSpring {},
    light_x: kui_ui::Slide = kui_ui::Slide {},
    light_y: kui_ui::Slide = kui_ui::Slide {},
    lift: kui_ui::Slide = kui_ui::Slide {},
    fade: kui_ui::Slide = kui_ui::Slide {},
}

fn new(id: const u8[:] = "membership-card") -> State {
    State {
        id_str: id,
        label: "",
        width_px: CARD_W,
        max_tilt: MAX_TILT_DEG,
        intensity: 1.0,
        has_back: true,
        reduced_transparency: false,
        controlled: false,
        flipped: false,
        turn: spring_new(16.0, 0.72),
        tilt_x: spring_new(22.0, 0.76),
        tilt_y: spring_new(22.0, 0.76),
        light_x: kui_ui::slide_new(0.0),
        light_y: kui_ui::slide_new(0.0),
        lift: kui_ui::slide_snappy(0.0),
        fade: kui_ui::slide_snappy(0.0),
        ..
    }
}

fn with_width(st: State, w: f32) -> State {
    var out = st;
    if w > 40.0 { out.width_px = w; }
    out
}

fn with_max_tilt(st: State, deg: f32) -> State {
    var out = st;
    out.max_tilt = kui_ui::clampf(deg, 0.0, 45.0);
    out
}

fn with_intensity(st: State, v: f32) -> State {
    var out = st;
    out.intensity = kui_ui::clamp01(v);
    out
}

fn with_back(st: State, enabled: bool) -> State {
    var out = st;
    out.has_back = enabled;
    out
}

fn with_reduced_transparency(st: State, enabled: bool) -> State {
    var out = st;
    out.reduced_transparency = enabled;
    out
}

fn with_label(st: State, lbl: const u8[:]) -> State {
    var out = st;
    out.label = lbl;
    out
}

fn with_default_flipped(st: State, flipped: bool) -> State {
    var out = st;
    out.flipped = flipped;
    out.turn.spring_reset(if flipped { PI as f32 } else { 0.0 });
    out.fade.reset(if flipped { 1.0 } else { 0.0 });
    out
}

fn with_flipped(st: State, flipped: bool) -> State {
    var out = with_default_flipped(st, flipped);
    out.controlled = true;
    out
}

fn is_flipped(st: const State&) -> bool {
    st.flipped
}

fn set_flipped(st: State&, flipped: bool, ui: kui_ui::Ui&, dir_in: f32 = 1.0) {
    if !st.has_back || st.flipped == flipped { return; }
    let now = kui_ui::now_secs();
    let reduced = is_reduced(ui);
    st.flipped = flipped;
    let dir: f32 = if dir_in < 0.0 { -1.0 } else { 1.0 };
    let next_turn = st.turn.target + dir * PI;
    if reduced {
        st.turn.spring_reset(next_turn);
        st.fade.duration(if flipped { 1.0 } else { 0.0 }, 0.18, false);
    } else {
        st.turn.spring_set(next_turn, now);
        st.fade.reset(if flipped { 1.0 } else { 0.0 });
    }
    ui.request_animation_frame();
}

fn set_device_tilt(st: State&, x: f32, y: f32) {
    st.device_tilt_x = kui_ui::clampf(x, -1.0, 1.0);
    st.device_tilt_y = kui_ui::clampf(y, -1.0, 1.0);
    st.has_device_tilt = true;
}

fn render(st: State&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let reduced = is_reduced(ui);
    let _zh = is_zh(ui);
    let radius = kui::surface_radius();
    let now = kui_ui::now_secs();
    let base = kui_ui::eid_hash(st.id_str);
    let card_eid = kui_ui::eid_child(base, "card");
    st.event_emitted = false;

    let pad_x: f32 = 34.0;
    let pad_y: f32 = 28.0;
    let max_h = max(240.0, ui.viewport_h - 56.0);
    let max_w = max(200.0, ui.viewport_w - 40.0);
    let target_w = min(st.width_px, max_w);
    let scale = min(target_w / CARD_W, max_h / CARD_H);
    let w_px = CARD_W * scale;
    let h_px = CARD_H * scale;
    let total_w = w_px + pad_x * 2.0;
    let total_h = h_px + pad_y * 2.0;

    // Exact card hitbox (w_px x h_px, NOT inflated by pad_x/pad_y!)
    let b = ui.bounds_of(card_eid);
    let kb_flip = ui.is_focused(card_eid) && (ui.key_pressed_named("Return") || ui.key_pressed_named("Space"));
    let ptr_flip = ui.was_clicked_pointer(card_eid);
    let generic_flip = ui.was_clicked(card_eid) && !ptr_flip;
    if st.has_back && (ptr_flip || kb_flip || generic_flip) {
        let next_flipped = !st.flipped;
        st.event_emitted = true;
        st.event_flipped = next_flipped;
        if !st.controlled {
            var dir: f32 = 1.0;
            if ptr_flip && b.size.width > 1.0 {
                if ui.mouse_pos.x < b.origin.x + b.size.width * 0.5 { dir = -1.0; }
            } else if st.tilt_x.target < -0.05 {
                dir = -1.0;
            }
            st.set_flipped(next_flipped, ui, dir);
        }
    }

    // Real-time pointer tracking strictly inside exact card bounds
    let inside = b.size.width > 1.0 && b.size.height > 1.0
        && ui.mouse_pos.x >= b.origin.x && ui.mouse_pos.x <= b.origin.x + b.size.width
        && ui.mouse_pos.y >= b.origin.y && ui.mouse_pos.y <= b.origin.y + b.size.height;
    if reduced {
        st.tilt_x.spring_reset(0.0);
        st.tilt_y.spring_reset(0.0);
        st.light_x.reset(0.0);
        st.light_y.reset(0.0);
        st.lift.reset(0.0);
    } else if inside {
        let nx = kui_ui::clampf(2.0 * (ui.mouse_pos.x - (b.origin.x + b.size.width * 0.5)) / b.size.width, -1.0, 1.0);
        let ny = kui_ui::clampf(2.0 * (ui.mouse_pos.y - (b.origin.y + b.size.height * 0.5)) / b.size.height, -1.0, 1.0);
        st.tilt_x.spring_set(nx, now);
        st.tilt_y.spring_set(ny, now);
        if abs(st.light_x.to - nx) > 0.002 { st.light_x.duration(nx, 0.44, false); }
        if abs(st.light_y.to - ny) > 0.002 { st.light_y.duration(ny, 0.44, false); }
        if abs(st.lift.to - 1.0) > 0.002 { st.lift.set(1.0, false); }
    } else if st.has_device_tilt {
        st.tilt_x.spring_set(st.device_tilt_x, now);
        st.tilt_y.spring_set(st.device_tilt_y, now);
        if abs(st.light_x.to - st.device_tilt_x) > 0.002 { st.light_x.duration(st.device_tilt_x, 0.44, false); }
        if abs(st.light_y.to - st.device_tilt_y) > 0.002 { st.light_y.duration(st.device_tilt_y, 0.44, false); }
        if abs(st.lift.to) > 0.002 { st.lift.set(0.0, false); }
    } else {
        st.tilt_x.spring_set(0.0, now);
        st.tilt_y.spring_set(0.0, now);
        if abs(st.light_x.to) > 0.002 { st.light_x.duration(0.0, 0.44, false); }
        if abs(st.light_y.to) > 0.002 { st.light_y.duration(0.0, 0.44, false); }
        if abs(st.lift.to) > 0.002 { st.lift.set(0.0, false); }
    }

    var angle: f32 = 0.0;
    var spin_act = false;
    if st.has_back {
        let ang_v, _, act_v = spring_sample(st.turn, now);
        angle = ang_v;
        spin_act = act_v;
    }
    let tx_raw, _, tx_act = spring_sample(st.tilt_x, now);
    let ty_raw, _, ty_act = spring_sample(st.tilt_y, now);
    let lx_raw, lx_act = st.light_x.value(reduced);
    let ly_raw, ly_act = st.light_y.value(reduced);
    let lift_raw, lift_act = st.lift.value(reduced);
    let fade_val, fade_act = st.fade.value(false);
    if (!reduced && (spin_act || tx_act || ty_act || lx_act || ly_act || lift_act)) || (reduced && fade_act) {
        ui.request_animation_frame();
    }

    let tx = if reduced { 0.0 } else { tx_raw };
    let ty = if reduced { 0.0 } else { ty_raw };
    let lx = if reduced { 0.0 } else { lx_raw };
    let ly = if reduced { 0.0 } else { ly_raw };
    let lift = if reduced { 0.0 } else { 4.0 * lift_raw };
    let turn = if reduced { 0.0 } else { angle };

    let raw_yaw = turn + radians(tx * st.max_tilt);
    let pitch = radians(-ty * st.max_tilt);
    let back_visible = if !st.has_back { false } else if reduced { fade_val >= 0.5 } else { cos(raw_yaw) < 0.0 };
    let yaw = if back_visible && !reduced { raw_yaw - PI } else { raw_yaw };
    let sweep = if reduced { 0.0 } else { abs(sin(angle)) };

    // Canvas is centered over card_eid with (-pad_x, -pad_y) overflow so hitbox matches exact w_px x h_px
    let surf = holo_surface(w_px, h_px, pad_x, pad_y, radius, yaw, pitch, lift);
    let focus_vis = ui.is_focus_visible(card_eid);
    let face_canvas = render_holo_canvas(
        ui,
        surf,
        total_w,
        total_h,
        back_visible,
        lx,
        ly,
        tx,
        ty,
        sweep,
        st.intensity,
        reduced,
        st.reduced_transparency,
        focus_vis,
        p.focus,
    );

    // Face opacity: reduced-motion crossfade around 0.5 or ElementFace (|cos|*3).min(1)
    let face_vis = if reduced {
        kui_ui::clamp01(abs(fade_val - 0.5) * 2.0)
    } else {
        kui_ui::clamp01(abs(cos(yaw)) * 3.0)
    };

    let aria = if st.label.len > 0 {
        st.label
    } else if back_visible {
        kui::tr(ui, "KUI member since March 2023", "KUI 创始成员，2023 年 3 月加入")
    } else {
        kui::tr(
            ui,
            "Leon Zhu, design lead. Member since 2023. Shipped 148 projects.",
            "Leon Zhu，设计负责人。2023 年加入，已交付 148 个项目。",
        )
    };

    var root = kui_ui::div(ui)
        .id_u64(card_eid)
        .role(if st.has_back { kgpui::Role.Button } else { kgpui::Role.Group })
        .aria_label(aria)
        .relative()
        .w(w_px)
        .h(h_px)
        .flex_none()
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(-pad_x)
                .top(-pad_y)
                .w(total_w)
                .h(total_h)
                .child(face_canvas),
        );

    if st.has_back {
        root = root
            .aria_toggled(if st.flipped { kgpui::Toggled.True } else { kgpui::Toggled.False })
            .aria_description(kui::tr(ui, "Click or press Enter to flip card", "点击或按回车翻转卡片"))
            .tab_index(0)
            .cursor_pointer();
    }

    if face_vis > 0.02 {
        if !back_visible {
            let p_mark = project(surf, 20.0 / CARD_W, 20.0 / CARD_H);
            let p_pro = project(surf, 236.0 / CARD_W, 22.0 / CARD_H);
            let p_name = project(surf, 20.0 / CARD_W, 266.0 / CARD_H);
            let p_role = project(surf, 20.0 / CARD_W, 301.0 / CARD_H);
            let p_m1 = project(surf, 20.0 / CARD_W, 348.0 / CARD_H);
            let p_m2 = project(surf, 151.0 / CARD_W, 348.0 / CARD_H);

            root = root
                .child(
                    kui_ui::div(ui)
                        .absolute()
                        .left(p_mark.x - pad_x)
                        .top(p_mark.y - pad_y)
                        .opacity(face_vis)
                        .child(kui::brand_mark_el(ui, kui::BrandMark.Kense, 24.0 * scale, kgpui::white())),
                )
                .child(
                    kui_ui::div(ui)
                        .absolute()
                        .left(p_pro.x - pad_x)
                        .top(p_pro.y - pad_y)
                        .w(30.0 * scale)
                        .h(20.0 * scale)
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .opacity(face_vis)
                        .child(
                            kui_ui::text_el(ui, "Pro")
                                .text_size(11.0 * scale)
                                .font_medium()
                                .whitespace_nowrap()
                                .text_color(kui_ui::rgb(0x202020)),
                        ),
                )
                .child(
                    kui_ui::div(ui)
                        .absolute()
                        .left(p_name.x - pad_x)
                        .top(p_name.y - pad_y)
                        .opacity(face_vis)
                        .child(
                            kui_ui::text_el(ui, "Leon Zhu")
                                .text_size(28.0 * scale)
                                .line_height(32.0 * scale)
                                .font_medium()
                                .whitespace_nowrap()
                                .text_color(kgpui::white()),
                        ),
                )
                .child(
                    kui_ui::div(ui)
                        .absolute()
                        .left(p_role.x - pad_x)
                        .top(p_role.y - pad_y)
                        .opacity(face_vis)
                        .child(
                            kui_ui::text_el(ui, kui::tr(ui, "Design lead", "设计负责人"))
                                .text_size(14.0 * scale)
                                .line_height(19.0 * scale)
                                .whitespace_nowrap()
                                .text_color(kui_ui::rgb(0xc1c1c1)),
                        ),
                )
                .child(
                    kui_ui::div(ui)
                        .absolute()
                        .left(p_m1.x - pad_x)
                        .top(p_m1.y - pad_y)
                        .flex_col()
                        .gap(2.0)
                        .opacity(face_vis)
                        .child(
                            kui_ui::text_el(ui, kui::tr(ui, "Member since", "加入时间"))
                                .text_size(12.0 * scale)
                                .whitespace_nowrap()
                                .text_color(kui_ui::rgb(0xa3a3a3)),
                        )
                        .child(
                            kui_ui::text_el(ui, "2023")
                                .text_size(14.0 * scale)
                                .font_medium()
                                .whitespace_nowrap()
                                .text_color(kgpui::white()),
                        ),
                )
                .child(
                    kui_ui::div(ui)
                        .absolute()
                        .left(p_m2.x - pad_x)
                        .top(p_m2.y - pad_y)
                        .flex_col()
                        .gap(2.0)
                        .opacity(face_vis)
                        .child(
                            kui_ui::text_el(ui, kui::tr(ui, "Shipped", "已交付"))
                                .text_size(12.0 * scale)
                                .whitespace_nowrap()
                                .text_color(kui_ui::rgb(0xa3a3a3)),
                        )
                        .child(
                            kui_ui::text_el(ui, "148")
                                .text_size(14.0 * scale)
                                .font_medium()
                                .whitespace_nowrap()
                                .text_color(kgpui::white()),
                        ),
                );
        } else {
            let p_mark = project(surf, 109.0 / CARD_W, 126.0 / CARD_H);
            let p_title = project(surf, 0.5, 221.0 / CARD_H);
            let p_sub = project(surf, 0.5, 260.0 / CARD_H);
            let p_url = project(surf, 0.5, 369.0 / CARD_H);
            let band_w = max(120.0, w_px * abs(cos(yaw)) * 0.88);

            root = root
                .child(
                    kui_ui::div(ui)
                        .absolute()
                        .left(p_mark.x - pad_x)
                        .top(p_mark.y - pad_y)
                        .opacity(face_vis)
                        .child(kui::brand_mark_el(ui, kui::BrandMark.Kense, 72.0 * scale, kgpui::white())),
                )
                .child(
                    kui_ui::div(ui)
                        .absolute()
                        .left(p_title.x - pad_x - band_w * 0.5)
                        .top(p_title.y - pad_y)
                        .w(band_w)
                        .flex_row()
                        .justify_center()
                        .opacity(face_vis)
                        .child(
                            kui_ui::text_el(ui, "KUI Pro")
                                .text_size(28.0 * scale)
                                .line_height(32.0 * scale)
                                .font_medium()
                                .text_center()
                                .whitespace_nowrap()
                                .text_color(kgpui::white()),
                        ),
                )
                .child(
                    kui_ui::div(ui)
                        .absolute()
                        .left(p_sub.x - pad_x - band_w * 0.5)
                        .top(p_sub.y - pad_y)
                        .w(band_w)
                        .flex_row()
                        .justify_center()
                        .opacity(face_vis)
                        .child(
                            kui_ui::text_el(ui, kui::tr(ui, "Founding member, March 2023", "创始成员 · 2023 年 3 月"))
                                .text_size(14.0 * scale)
                                .text_center()
                                .whitespace_nowrap()
                                .text_color(kui_ui::rgb(0xbdbac3)),
                        ),
                )
                .child(
                    kui_ui::div(ui)
                        .absolute()
                        .left(p_url.x - pad_x - band_w * 0.5)
                        .top(p_url.y - pad_y)
                        .w(band_w)
                        .flex_row()
                        .justify_center()
                        .opacity(face_vis)
                        .child(
                            kui_ui::text_el(ui, "kense-labs.github.io/kui")
                                .text_size(12.0 * scale)
                                .text_center()
                                .whitespace_nowrap()
                                .text_color(kui_ui::rgb(0xaca9b4)),
                        ),
                );
        }
    }

    root
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid_turn = kui_ui::eid_hash("demo:holo_card:turn");
    let sid_tx = kui_ui::eid_hash("demo:holo_card:tx");
    let sid_ty = kui_ui::eid_hash("demo:holo_card:ty");
    let sid_light = kui_ui::eid_hash("demo:holo_card:light");
    var st = new("membership-card");
    {
        let r .= ui.state_of(sid_turn);
        if r.initialized {
            st.flipped = r.bool_val;
            st.turn.from = r.float_val;
            st.turn.target = r.float_val2;
            st.turn.velocity = r.scroll_x;
            st.turn.start_secs = r.clock.start_secs;
            st.lift = r.hover_slide;
            st.fade = r.press_slide;
        }
    }
    {
        let rx .= ui.state_of(sid_tx);
        if rx.initialized {
            st.tilt_x.from = rx.float_val;
            st.tilt_x.target = rx.float_val2;
            st.tilt_x.velocity = rx.scroll_x;
            st.tilt_x.start_secs = rx.clock.start_secs;
        }
    }
    {
        let ry .= ui.state_of(sid_ty);
        if ry.initialized {
            st.tilt_y.from = ry.float_val;
            st.tilt_y.target = ry.float_val2;
            st.tilt_y.velocity = ry.scroll_x;
            st.tilt_y.start_secs = ry.clock.start_secs;
        }
    }
    {
        let rl .= ui.state_of(sid_light);
        if rl.initialized {
            st.light_x = rl.primary_slide;
            st.light_y = rl.secondary_slide;
        }
    }
    let el = st.render(ui);
    {
        let r .= ui.state_of(sid_turn);
        r.initialized = true;
        r.bool_val = st.flipped;
        r.float_val = st.turn.from;
        r.float_val2 = st.turn.target;
        r.scroll_x = st.turn.velocity;
        r.clock.start_secs = st.turn.start_secs;
        r.hover_slide = st.lift;
        r.press_slide = st.fade;
    }
    {
        let rx .= ui.state_of(sid_tx);
        rx.initialized = true;
        rx.float_val = st.tilt_x.from;
        rx.float_val2 = st.tilt_x.target;
        rx.scroll_x = st.tilt_x.velocity;
        rx.clock.start_secs = st.tilt_x.start_secs;
    }
    {
        let ry .= ui.state_of(sid_ty);
        ry.initialized = true;
        ry.float_val = st.tilt_y.from;
        ry.float_val2 = st.tilt_y.target;
        ry.scroll_x = st.tilt_y.velocity;
        ry.clock.start_secs = st.tilt_y.start_secs;
    }
    {
        let rl .= ui.state_of(sid_light);
        rl.initialized = true;
        rl.primary_slide = st.light_x;
        rl.secondary_slide = st.light_y;
    }
    el
}
