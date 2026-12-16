// TiltCard — Three-dimensional perspective card with pointer-tracking glare, metallic EMV chip,
// finish switching, angle locking, and underdamped spring recovery.
// Source-to-source pure-K port of KUI registry/src/components/tilt_card.rs
// and apps/story/src/extra_story/affect_pro.rs.

namespace kui_tilt_card;

import std;
import math;
import engine.color;
import engine.geom;
import engine.draw;
import engine.path;
import engine.motion;
import engine.style;
import engine.text;
import engine.state;
import engine.element;
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;
import components.pro_chrome;

let DEFAULT_WIDTH: f32 = 340.0;
let DEFAULT_HEIGHT: f32 = 214.0;
let DEFAULT_MAX_TILT: f32 = 10.0;
let DEFAULT_SCALE: f32 = 1.02;
let DEFAULT_PERSPECTIVE: f32 = 900.0;
let DEFAULT_RADIUS: f32 = 20.0;

struct CardFinish {
    c0: u32,
    c1: u32,
    tier: const u8[:],
    name_en: const u8[:],
    name_zh: const u8[:],
}

fn card_finish(idx: i64) -> CardFinish {
    let k = ((idx % 4) + 4) % 4;
    if k == 0 { return CardFinish { c0: 0x2d6bff, c1: 0x794cff, tier: "Pro", name_en: "Indigo", name_zh: "靛蓝" }; }
    if k == 1 { return CardFinish { c0: 0x18181b, c1: 0x3f3f46, tier: "Black", name_en: "Carbon", name_zh: "黑曜" }; }
    if k == 2 { return CardFinish { c0: 0x059669, c1: 0x0284c7, tier: "Mint", name_en: "Emerald", name_zh: "翡翠" }; }
    CardFinish { c0: 0xe11d48, c1: 0x9333ea, tier: "Studio", name_en: "Quartz", name_zh: "玫紫" }
}

fn hex_to_rgb01(hex: u32) -> f32[3] {
    [
        ((hex >> 16) & 255) / 255.0,
        ((hex >> 8) & 255) / 255.0,
        (hex & 255) / 255.0,
    ]
}

// Reusable TiltCard configuration matching Rust TiltCard builder API.
struct TiltCard {
    id_str: const u8[:] = "tilt-card-view",
    max_tilt: f32 = DEFAULT_MAX_TILT,
    glare: bool = true,
    scale: f32 = DEFAULT_SCALE,
    perspective: f32 = DEFAULT_PERSPECTIVE,
    radius: f32 = DEFAULT_RADIUS,
    width: f32 = DEFAULT_WIDTH,
    height: f32 = DEFAULT_HEIGHT,
}

fn tilt_card_new(id: const u8[:] = "tilt-card-view") -> TiltCard {
    TiltCard { id_str: id, .. }
}

fn with_max_tilt(tc: TiltCard, deg: f32) -> TiltCard {
    var out = tc;
    out.max_tilt = kui_ui::clampf(deg, 0.0, 35.0);
    out
}

fn with_glare(tc: TiltCard, on: bool) -> TiltCard {
    var out = tc;
    out.glare = on;
    out
}

fn with_scale(tc: TiltCard, sc: f32) -> TiltCard {
    var out = tc;
    out.scale = kui_ui::clampf(sc, 0.90, 1.25);
    out
}

fn with_perspective(tc: TiltCard, persp: f32) -> TiltCard {
    var out = tc;
    out.perspective = kui_ui::clampf(persp, 220.0, 4000.0);
    out
}

fn with_radius(tc: TiltCard, r: f32) -> TiltCard {
    var out = tc;
    out.radius = max(0.0, r);
    out
}

fn with_size(tc: TiltCard, w: f32, h: f32) -> TiltCard {
    var out = tc;
    if w > 40.0 { out.width = w; }
    if h > 40.0 { out.height = h; }
    out
}

fn with_width(tc: TiltCard, w: f32) -> TiltCard {
    var out = tc;
    if w > 40.0 { out.width = w; }
    out
}

fn with_height(tc: TiltCard, h: f32) -> TiltCard {
    var out = tc;
    if h > 40.0 { out.height = h; }
    out
}

// Analytic second-order spring supporting snappy hover tracking (zeta = 0.90)
// and soft-overshoot release recovery (zeta = 0.56).
struct TiltSpring {
    from: f32 = 0.0,
    target: f32 = 0.0,
    velocity: f32 = 0.0,
    start_secs: f64 = -1.0,
    omega: f32 = 11.2,
    damping: f32 = 0.56,
}

fn tilt_spring_new(rest: f32) -> TiltSpring {
    TiltSpring { from: rest, target: rest, velocity: 0.0, start_secs: -1.0, omega: 11.2, damping: 0.56 }
}

fn tilt_spring_reset(s: TiltSpring&, v: f32) {
    s.from = v;
    s.target = v;
    s.velocity = 0.0;
    s.start_secs = -1.0;
}

fn tilt_spring_sample(s: TiltSpring, now: f64) -> f32, f32, bool {
    if s.start_secs < 0.0 {
        return s.target, 0.0, false;
    }
    let t = max(0.0, (now - s.start_secs) as f32);
    let zeta = kui_ui::clampf(s.damping, 0.15, 0.995);
    let decay = s.omega * zeta;
    let freq = s.omega * sqrt(1.0 - zeta * zeta);
    let a = s.from - s.target;
    let b = (s.velocity + decay * a) / max(0.0001, freq);
    let sn = sin(t * freq);
    let cs = cos(t * freq);
    let env = exp(-decay * t);
    let wave = a * cs + b * sn;
    let delta = env * wave;
    let vel = env * (freq * (-a * sn + b * cs) - decay * wave);
    if (abs(delta) < 0.0008 && abs(vel) < 0.01) || t > 1.35 {
        return s.target, 0.0, false;
    }
    return s.target + delta, vel, true;
}

fn tilt_spring_retarget(s: TiltSpring&, target: f32, omega: f32, damping: f32, now: f64) {
    if abs(s.target - target) < 0.0004 && abs(s.omega - omega) < 0.05 && abs(s.damping - damping) < 0.02 {
        return;
    }
    let pos, vel, _ = tilt_spring_sample(s, now);
    s.from = pos;
    s.velocity = vel;
    s.target = target;
    s.omega = omega;
    s.damping = damping;
    s.start_secs = now;
}

// Three-dimensional pinhole projection of the card plane in normalized 0.0..=1.0 coordinates.
struct TiltSurface {
    ox: f32,
    oy: f32,
    w: f32,
    h: f32,
    radius: f32,
    sx: f32,
    cx: f32,
    sy: f32,
    cy: f32,
    scale: f32,
    lift_px: f32,
    perspective: f32,
}

fn surface_new(ox: f32, oy: f32, w: f32, h: f32, radius: f32, rx_rad: f32, ry_rad: f32, scale: f32, lift_px: f32, perspective: f32) -> TiltSurface {
    TiltSurface {
        ox: ox,
        oy: oy,
        w: w,
        h: h,
        radius: radius,
        sx: sin(rx_rad),
        cx: cos(rx_rad),
        sy: sin(ry_rad),
        cy: cos(ry_rad),
        scale: scale,
        lift_px: lift_px,
        perspective: max(180.0, perspective),
    }
}

fn surface_project(s: TiltSurface, u: f32, v: f32) -> kgpui::Point {
    let x = s.w * s.scale * (u - 0.5);
    let y = s.h * s.scale * (v - 0.5);
    let z1 = -x * s.sy;
    let y2 = y * s.cx - z1 * s.sx;
    let z2 = y * s.sx + z1 * s.cx;
    let persp = s.perspective / max(40.0, s.perspective - z2);
    kui_ui::point(s.ox + s.w * 0.5 + x * s.cy * persp, s.oy + s.h * 0.5 + y2 * persp - s.lift_px)
}

fn surface_clip_rounded(s: TiltSurface, u_in: f32, v_in: f32) -> f32, f32 {
    let rx = min(0.48, max(0.0, s.radius) / max(1.0, s.w));
    let ry = min(0.48, max(0.0, s.radius) / max(1.0, s.h));
    let u = kui_ui::clamp01(u_in);
    let v = kui_ui::clamp01(v_in);
    if rx <= 0.0001 || ry <= 0.0001 { return u, v; }
    let cu = kui_ui::clampf(u, rx, 1.0 - rx);
    let cv = kui_ui::clampf(v, ry, 1.0 - ry);
    let dx = (u - cu) / rx;
    let dy = (v - cv) / ry;
    let l = max(1.0, sqrt(dx * dx + dy * dy));
    return cu + (u - cu) / l, cv + (v - cv) / l;
}

fn add_projected_rrect(pb: kui_ui::PathBuilder&, s: TiltSurface, u0: f32, v0: f32, u1: f32, v1: f32, ru_in: f32, rv_in: f32, steps: i64) {
    let ru = max(0.0, min(ru_in, (u1 - u0) * 0.49));
    let rv = max(0.0, min(rv_in, (v1 - v0) * 0.49));
    let cus: f32[4] = [u1 - ru, u1 - ru, u0 + ru, u0 + ru];
    let cvs: f32[4] = [v0 + rv, v1 - rv, v1 - rv, v0 + rv];
    var first = true;
    for idx in 0..4 {
        for step in 0..(steps + 1) {
            let ang = ((idx - 1) + step / (steps as f32)) * (PI * 0.5);
            let pt = surface_project(s, cus[idx] + cos(ang) * ru, cvs[idx] + sin(ang) * rv);
            if first { pb.move_to(pt); first = false; } else { pb.line_to(pt); }
        }
    }
    pb.close();
}

fn fill_projected_cell(
    dl: kui_ui::DrawList&,
    pb: kui_ui::PathBuilder&,
    s: TiltSurface,
    u0: f32,
    v0: f32,
    u1: f32,
    v1: f32,
    col: kgpui::Hsla,
) {
    let cu0, cv0 = surface_clip_rounded(s, u0, v0);
    let cu1, cv1 = surface_clip_rounded(s, u1, v0);
    let cu2, cv2 = surface_clip_rounded(s, u1, v1);
    let cu3, cv3 = surface_clip_rounded(s, u0, v1);
    pb.reset();
    pb.move_to(surface_project(s, cu0, cv0));
    pb.line_to(surface_project(s, cu1, cv1));
    pb.line_to(surface_project(s, cu2, cv2));
    pb.line_to(surface_project(s, cu3, cv3));
    pb.close();
    pb.fill_into(dl, col);
}

// Smooth anti-aliased RGBA texture cache for TiltCard 3D perspective face (eliminates blocky 10x8 grid banding).
let TILT_TEX_W: i32 = 220;
let TILT_TEX_H: i32 = 140;
var tilt_tex_cache: u8[123200] = [0; 123200];

fn tilt_clamp_u8(v: f32) -> u8 {
    let clamped = kui_ui::clamp01(v) * 255.0 + 0.5;
    if clamped <= 0.0 { return 0; }
    if clamped >= 255.0 { return 255; }
    clamped as u8
}

fn fill_tilt_card_raster(
    s: TiltSurface,
    c0: kgpui::Hsla,
    c1: kgpui::Hsla,
    locked: bool,
) -> f32, f32, f32, f32 {
    let p00 = surface_project(s, 0.0, 0.0);
    let p10 = surface_project(s, 1.0, 0.0);
    let p11 = surface_project(s, 1.0, 1.0);
    let p01 = surface_project(s, 0.0, 1.0);
    let margin_px: f32 = 3.0;
    let bx0 = min(min(p00.x, p10.x), min(p11.x, p01.x)) - margin_px;
    let by0 = min(min(p00.y, p10.y), min(p11.y, p01.y)) - margin_px;
    let bx1 = max(max(p00.x, p10.x), max(p11.x, p01.x)) + margin_px;
    let by1 = max(max(p00.y, p10.y), max(p11.y, p01.y)) + margin_px;
    let bw = max(4.0, bx1 - bx0);
    let bh = max(4.0, by1 - by0);

    let scx = s.ox + s.w * 0.5;
    let scy = s.oy + s.h * 0.5 - s.lift_px;
    let P = s.perspective;
    let p_cy = P * s.cy;
    let p_cx = P * s.cx;
    let sy_cx = s.sy * s.cx;
    let p_sy_sx = P * s.sy * s.sx;
    let inv_sc = 1.0 / max(0.001, s.scale);
    let inv_w = 1.0 / max(1.0, s.w);
    let inv_h = 1.0 / max(1.0, s.h);
    let rad = min(s.radius, min(s.w, s.h) * 0.5);
    let hx = s.w * 0.5 - rad;
    let hy = s.h * 0.5 - rad;
    let aa = max(1.0, max(bw / (TILT_TEX_W as f32), bh / (TILT_TEX_H as f32))) * 1.1;

    let rg0 = kui_ui::to_rgba(c0);
    let rg1 = kui_ui::to_rgba(c1);
    let sheen_rgba = kui_ui::to_rgba(kgpui::hsla(216.0 / 360.0, 1.0, 0.72, 1.0));
    let sheen_mul: f32 = if locked { 0.22 } else { 0.15 };

    var py: i32 = 0;
    while py < TILT_TEX_H {
        let screen_y = by0 + (py + 0.5) * (bh / (TILT_TEX_H as f32));
        let y_rel = screen_y - scy;
        let a21 = p_sy_sx - y_rel * sy_cx;
        let a22 = p_cx + y_rel * s.sx;
        var px: i32 = 0;
        while px < TILT_TEX_W {
            let screen_x = bx0 + (px + 0.5) * (bw / (TILT_TEX_W as f32));
            let x_rel = screen_x - scx;
            let a11 = p_cy - x_rel * sy_cx;
            let a12 = x_rel * s.sx;
            let det = a11 * a22 - a12 * a21;
            let idx = ((py as i64) * (TILT_TEX_W as i64) + (px as i64)) * 4;
            if abs(det) < 0.001 {
                tilt_tex_cache[idx] = 0;
                tilt_tex_cache[idx + 1] = 0;
                tilt_tex_cache[idx + 2] = 0;
                tilt_tex_cache[idx + 3] = 0;
                px += 1;
                continue;
            }
            let inv_det = P / det;
            let x = (x_rel * a22 - y_rel * a12) * inv_det * inv_sc;
            let y = (a11 * y_rel - a21 * x_rel) * inv_det * inv_sc;

            let ax = abs(x) - hx;
            let ay = abs(y) - hy;
            let qx = max(0.0, ax);
            let qy = max(0.0, ay);
            let sd = sqrt(qx * qx + qy * qy) + min(0.0, max(ax, ay)) - rad;
            let cov = kui_ui::clamp01(0.5 - sd / aa);
            if cov <= 0.001 {
                tilt_tex_cache[idx] = 0;
                tilt_tex_cache[idx + 1] = 0;
                tilt_tex_cache[idx + 2] = 0;
                tilt_tex_cache[idx + 3] = 0;
                px += 1;
                continue;
            }

            let u = kui_ui::clamp01(x * inv_w + 0.5);
            let v = kui_ui::clamp01(y * inv_h + 0.5);

            // Smooth 135-deg diagonal finish gradient
            let diag_t = kui_ui::clamp01(0.5 + (u - 0.5) * 0.7071 + (v - 0.5) * 0.7071);
            var r = rg0.r + (rg1.r - rg0.r) * diag_t;
            var g = rg0.g + (rg1.g - rg0.g) * diag_t;
            var b = rg0.b + (rg1.b - rg0.b) * diag_t;

            // Smooth 155-deg top-left luminous sheen
            let sheen_t = kui_ui::clamp01(1.0 - (u * 0.4226 + v * 0.9063) * 1.35);
            if sheen_t > 0.004 {
                let sa = sheen_t * sheen_t * sheen_mul;
                let isa = 1.0 - sa;
                r = r * isa + sheen_rgba.r * sa;
                g = g * isa + sheen_rgba.g * sa;
                b = b * isa + sheen_rgba.b * sa;
            }

            // Subtle crisp specular inner bevel
            if sd > -1.4 && sd <= 0.0 {
                let rim = (if locked { 0.24 } else { 0.14 }) * (1.0 - (-sd) / 1.4);
                let irim = 1.0 - rim;
                r = r * irim + rim;
                g = g * irim + rim;
                b = b * irim + rim;
            }

            tilt_tex_cache[idx] = tilt_clamp_u8(r);
            tilt_tex_cache[idx + 1] = tilt_clamp_u8(g);
            tilt_tex_cache[idx + 2] = tilt_clamp_u8(b);
            tilt_tex_cache[idx + 3] = tilt_clamp_u8(cov);
            px += 1;
        }
        py += 1;
    }
    return bx0, by0, bw, bh;
}

// Base card face (painted UNDER typography): soft native box_shadow, smooth inverse-homography 3D raster,
// crisp vector contactless waves, and metallic gold EMV chip.
fn paint_card_base_canvas(
    ui: kui_ui::Ui&,
    s: TiltSurface,
    cw: f32,
    ch: f32,
    c0: kgpui::Hsla,
    c1: kgpui::Hsla,
    nx: f32,
    ny: f32,
    shadow_t: f32,
    locked: bool,
    dark: bool,
) -> kui_ui::El {
    let bx0, by0, bw, bh = fill_tilt_card_raster(s, c0, c1, locked);
    let sh_dx = -nx * 10.0 * shadow_t;
    let sh_dy = (8.0 + 12.0 * shadow_t) - ny * 6.0 * shadow_t;
    let sh_alpha = if dark { 0.42 + 0.14 * shadow_t } else { 0.16 + 0.08 * shadow_t };
    let sh_blur = 22.0 + 10.0 * shadow_t;

    var dl = kui_ui::DrawList { record_vec: true, .. };
    var pb = kui_ui::PathBuilder { .. };

    // 3. Contactless wave icon on top-right (viewBox 0..24, 20x20px at (296, 22))
    let icon_u0 = (DEFAULT_WIDTH - 44.0) / DEFAULT_WIDTH;
    let icon_v0 = 22.0 / DEFAULT_HEIGHT;
    let icon_su = 20.0 / DEFAULT_WIDTH;
    let icon_sv = 20.0 / DEFAULT_HEIGHT;
    let arc_cx: f32[3] = [3.138, 4.174, 5.217];
    let arc_r: f32[3] = [7.0, 10.5, 14.0];
    let arc_ha: f32[3] = [0.6982, 0.7297, 0.7458];
    pb.reset();
    for ai in 0..3 {
        for step in 0..13 {
            let frac = step / 12.0;
            let a = -arc_ha[ai] + 2.0 * arc_ha[ai] * frac;
            let xs = arc_cx[ai] + arc_r[ai] * cos(a);
            let ys = 12.0 + arc_r[ai] * sin(a);
            let pt = surface_project(s, icon_u0 + (xs / 24.0) * icon_su, icon_v0 + (ys / 24.0) * icon_sv);
            if step == 0 { pb.move_to(pt); } else { pb.line_to(pt); }
        }
    }
    pb.stroke_into(dl, 1.75 * s.scale, kgpui::hsla(0.0, 0.0, 1.0, 0.86), true);

    // 4. Gold metallic EMV chip with smooth gradient (#f4df9e -> #c79c49) at (24, 78, 40x30)
    let chip_u0 = 24.0 / DEFAULT_WIDTH;
    let chip_v0 = 78.0 / DEFAULT_HEIGHT;
    let chip_u1 = 64.0 / DEFAULT_WIDTH;
    let chip_v1 = 108.0 / DEFAULT_HEIGHT;
    let chip_ru = 6.0 / DEFAULT_WIDTH;
    let chip_rv = 6.0 / DEFAULT_HEIGHT;
    let gold_hi = kui_ui::rgb(0xf4df9e);
    let gold_lo = kui_ui::rgb(0xc79c49);
    pb.reset();
    add_projected_rrect(pb, s, chip_u0, chip_v0, chip_u1, chip_v1, chip_ru, chip_rv, 6);
    pb.fill_into(dl, kui_ui::mix_color(gold_hi, gold_lo, 0.42));
    pb.reset();
    add_projected_rrect(pb, s, chip_u0, chip_v0, chip_u1, chip_v1, chip_ru, chip_rv, 6);
    pb.stroke_into(dl, 0.9, kgpui::hsla(38.0 / 360.0, 0.62, 0.24, 0.42), true);

    let cu1 = chip_u0 + (chip_u1 - chip_u0) * 0.335;
    let cu2 = chip_u0 + (chip_u1 - chip_u0) * 0.665;
    let cv1 = chip_v0 + (chip_v1 - chip_v0) * 0.34;
    let cv2 = chip_v0 + (chip_v1 - chip_v0) * 0.66;
    let w_ua: f32[6] = [cu1, cu2, chip_u0 + 0.003, chip_u0 + 0.003, cu2, cu2];
    let w_va: f32[6] = [chip_v0 + 0.004, chip_v0 + 0.004, cv1, cv2, cv1, cv2];
    let w_ub: f32[6] = [cu1, cu2, cu1, cu1, chip_u1 - 0.003, chip_u1 - 0.003];
    let w_vb: f32[6] = [chip_v1 - 0.004, chip_v1 - 0.004, cv1, cv2, cv1, cv2];
    pb.reset();
    for wi in 0..6 {
        pb.move_to(surface_project(s, w_ua[wi], w_va[wi]));
        pb.line_to(surface_project(s, w_ub[wi], w_vb[wi]));
    }
    pb.stroke_into(dl, 0.85 * s.scale, kgpui::hsla(38.0 / 360.0, 0.58, 0.22, 0.36), true);

    kui_ui::div(ui)
        .relative()
        .w(cw)
        .h(ch)
        // Soft native drop shadow underneath projected card
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(bx0 + 4.0)
                .top(by0 + 4.0)
                .w(max(4.0, bw - 8.0))
                .h(max(4.0, bh - 8.0))
                .rounded(s.radius)
                .shadow(kui_ui::box_shadow(kgpui::black().opacity(sh_alpha), kui_ui::point(sh_dx, sh_dy), sh_blur, -2.0))
        )
        // Smooth inverse-homography anti-aliased 3D card face
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(bx0)
                .top(by0)
                .w(bw)
                .h(bh)
                .child(kui_ui::raster_el(ui, bw, bh, TILT_TEX_W, TILT_TEX_H, tilt_tex_cache))
        )
        // Crisp vector contactless icon + EMV chip
        .child(kui_ui::canvas_dl_el(ui, cw, ch, dl).absolute().left(0.0).top(0.0))
}

// Overlay glare + outer rim canvas painted AFTER DOM text (proper specular Z-order!).
fn paint_card_glare_canvas(
    ui: kui_ui::Ui&,
    s: TiltSurface,
    cw: f32,
    ch: f32,
    gx: f32,
    gy: f32,
    glare_a: f32,
    locked: bool,
    dark: bool,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { record_vec: true, .. };
    var pb = kui_ui::PathBuilder { .. };
    let ru = min(0.48, s.radius / max(1.0, s.w));
    let rv = min(0.48, s.radius / max(1.0, s.h));

    // Crisp outer specular hairline border
    pb.reset();
    add_projected_rrect(pb, s, 0.0, 0.0, 1.0, 1.0, ru, rv, 10);
    pb.stroke_into(dl, if locked { 1.35 } else { 1.0 }, kgpui::hsla(0.0, 0.0, 1.0, if locked { 0.34 } else { 0.18 }), true);

    var wrap = kui_ui::div(ui).relative().w(cw).h(ch);
    let ga = kui_ui::clamp01(glare_a);
    if ga > 0.004 {
        let gp = surface_project(s, gx, gy);
        let peak = (if dark { 0.19 } else { 0.24 }) * ga;
        let rx = s.w * 0.42;
        let ry = s.h * 0.56;
        wrap = wrap.child(
            kui_ui::radial_glow_el(ui, rx * 2.0, ry * 2.0, kgpui::white().opacity(peak), true)
                .absolute()
                .left(gp.x - rx)
                .top(gp.y - ry)
        );
    }
    wrap.child(kui_ui::canvas_dl_el(ui, cw, ch, dl).absolute().left(0.0).top(0.0))
}

struct TiltLiveState {
    nx: TiltSpring = TiltSpring {},
    ny: TiltSpring = TiltSpring {},
    active: TiltSpring = TiltSpring {},
    gx: kui_ui::Slide = kui_ui::Slide {},
    gy: kui_ui::Slide = kui_ui::Slide {},
    glare_alpha: kui_ui::Slide = kui_ui::Slide {},
    press_slide: kui_ui::Slide = kui_ui::Slide {},
    pulse_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    accent_idx: i64 = 0,
    c0_r: kui_ui::Slide = kui_ui::Slide {},
    c0_g: kui_ui::Slide = kui_ui::Slide {},
    c0_b: kui_ui::Slide = kui_ui::Slide {},
    c1_r: kui_ui::Slide = kui_ui::Slide {},
    c1_g: kui_ui::Slide = kui_ui::Slide {},
    c1_b: kui_ui::Slide = kui_ui::Slide {},
    locked: bool = false,
    lock_nx: f32 = 0.48,
    lock_ny: f32 = -0.34,
    last_u: f32 = 0.68,
    last_v: f32 = 0.34,
    hovered: bool = false,
}

fn live_new() -> TiltLiveState {
    let f = card_finish(0);
    let r0 = hex_to_rgb01(f.c0);
    let r1 = hex_to_rgb01(f.c1);
    TiltLiveState {
        nx: tilt_spring_new(0.0),
        ny: tilt_spring_new(0.0),
        active: tilt_spring_new(0.0),
        gx: kui_ui::slide_snappy(0.5),
        gy: kui_ui::slide_snappy(0.5),
        glare_alpha: kui_ui::slide_new(0.0),
        press_slide: kui_ui::slide_snappy(0.0),
        pulse_clock: kui_ui::phase_clock_new(),
        accent_idx: 0,
        c0_r: kui_ui::slide_new(r0[0]),
        c0_g: kui_ui::slide_new(r0[1]),
        c0_b: kui_ui::slide_new(r0[2]),
        c1_r: kui_ui::slide_new(r1[0]),
        c1_g: kui_ui::slide_new(r1[1]),
        c1_b: kui_ui::slide_new(r1[2]),
        locked: false,
        lock_nx: 0.48,
        lock_ny: -0.34,
        last_u: 0.68,
        last_v: 0.34,
        hovered: false,
    }
}

fn set_accent(s: TiltLiveState&, idx: i64, reduced: bool) {
    let clamped = ((idx % 4) + 4) % 4;
    s.accent_idx = clamped;
    let f = card_finish(clamped);
    let r0 = hex_to_rgb01(f.c0);
    let r1 = hex_to_rgb01(f.c1);
    if reduced {
        s.c0_r.reset(r0[0]); s.c0_g.reset(r0[1]); s.c0_b.reset(r0[2]);
        s.c1_r.reset(r1[0]); s.c1_g.reset(r1[1]); s.c1_b.reset(r1[2]);
    } else {
        s.c0_r.duration(r0[0], 0.34, false); s.c0_g.duration(r0[1], 0.34, false); s.c0_b.duration(r0[2], 0.34, false);
        s.c1_r.duration(r1[0], 0.34, false); s.c1_g.duration(r1[1], 0.34, false); s.c1_b.duration(r1[2], 0.34, false);
        s.pulse_clock.restart(false);
        s.gx.reset(0.16); s.gy.reset(0.24);
        s.gx.duration(0.84, 0.38, false);
        s.gy.duration(0.68, 0.38, false);
        s.glare_alpha.duration(1.0, 0.22, false);
    }
}

fn toggle_lock(s: TiltLiveState&, reduced: bool, now: f64) {
    if s.locked {
        s.locked = false;
        if !s.hovered {
            if reduced {
                tilt_spring_reset(s.nx, 0.0);
                tilt_spring_reset(s.ny, 0.0);
                tilt_spring_reset(s.active, 0.0);
                s.glare_alpha.reset(0.0);
            } else {
                tilt_spring_retarget(s.nx, 0.0, 11.2, 0.56, now);
                tilt_spring_retarget(s.ny, 0.0, 11.2, 0.56, now);
                tilt_spring_retarget(s.active, 0.0, 11.2, 0.58, now);
                s.gx.duration(0.5, 0.50, false);
                s.gy.duration(0.5, 0.50, false);
                s.glare_alpha.duration(0.0, 0.40, false);
            }
        }
    } else {
        var lnx = (s.last_u - 0.5) * 2.0;
        var lny = (s.last_v - 0.5) * 2.0;
        if abs(lnx) < 0.08 && abs(lny) < 0.08 {
            lnx = 0.48;
            lny = -0.34;
        }
        s.locked = true;
        s.lock_nx = lnx;
        s.lock_ny = lny;
        if !reduced {
            tilt_spring_retarget(s.nx, lnx, 22.0, 0.78, now);
            tilt_spring_retarget(s.ny, lny, 22.0, 0.78, now);
            tilt_spring_retarget(s.active, 1.0, 20.0, 0.76, now);
            s.gx.duration(kui_ui::clampf(0.5 + lnx * 0.36, 0.08, 0.92), 0.24, false);
            s.gy.duration(kui_ui::clampf(0.5 + lny * 0.36, 0.08, 0.92), 0.24, false);
            s.glare_alpha.duration(0.88, 0.26, false);
            s.pulse_clock.restart(false);
        }
    }
}

fn nudge_angle(s: TiltLiveState&, dx: f32, dy: f32, reduced: bool, now: f64) {
    if !s.locked {
        s.locked = true;
        s.lock_nx = 0.0;
        s.lock_ny = 0.0;
    }
    s.lock_nx = kui_ui::clampf(s.lock_nx + dx, -1.0, 1.0);
    s.lock_ny = kui_ui::clampf(s.lock_ny + dy, -1.0, 1.0);
    s.last_u = kui_ui::clamp01(0.5 + s.lock_nx * 0.5);
    s.last_v = kui_ui::clamp01(0.5 + s.lock_ny * 0.5);
    if !reduced {
        tilt_spring_retarget(s.nx, s.lock_nx, 22.0, 0.78, now);
        tilt_spring_retarget(s.ny, s.lock_ny, 22.0, 0.78, now);
        tilt_spring_retarget(s.active, 1.0, 20.0, 0.76, now);
        s.gx.duration(kui_ui::clampf(0.5 + s.lock_nx * 0.36, 0.08, 0.92), 0.22, false);
        s.gy.duration(kui_ui::clampf(0.5 + s.lock_ny * 0.36, 0.08, 0.92), 0.22, false);
        s.glare_alpha.duration(0.88, 0.24, false);
    }
}

fn render_showcase(s: TiltLiveState&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let dark = p.dark;
    let reduced = kui::disabled_motion() || ui.reduced_motion;
    let _zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let now = kui_ui::now_secs();
    let base = kui_ui::eid_hash("tilt-card");
    let card_id = kui_ui::eid_child(base, "membership-card");
    let lock_id = kui_ui::eid_child(base, "lock-angle");

    // Exact card bounds (card_w x card_h — NOT inflated by pad_m!)
    let cb = ui.bounds_of(card_id);
    let over = cb.size.width > 4.0 && cb.size.height > 4.0
        && ui.mouse_pos.x >= cb.origin.x && ui.mouse_pos.x <= cb.origin.x + cb.size.width
        && ui.mouse_pos.y >= cb.origin.y && ui.mouse_pos.y <= cb.origin.y + cb.size.height;
    if over {
        let u = kui_ui::clamp01((ui.mouse_pos.x - cb.origin.x) / cb.size.width);
        let v = kui_ui::clamp01((ui.mouse_pos.y - cb.origin.y) / cb.size.height);
        s.last_u = u;
        s.last_v = v;
        s.hovered = true;
        if !reduced {
            let nx_t = if s.locked { s.lock_nx * 0.65 + (u - 0.5) * 0.70 } else { (u - 0.5) * 2.0 };
            let ny_t = if s.locked { s.lock_ny * 0.65 + (v - 0.5) * 0.70 } else { (v - 0.5) * 2.0 };
            tilt_spring_retarget(s.nx, nx_t, 24.0, 0.90, now);
            tilt_spring_retarget(s.ny, ny_t, 24.0, 0.90, now);
            tilt_spring_retarget(s.active, 1.0, 22.0, 0.88, now);
            if abs(s.gx.to - u) > 0.002 { s.gx.duration(u, 0.16, false); }
            if abs(s.gy.to - v) > 0.002 { s.gy.duration(v, 0.16, false); }
            if abs(s.glare_alpha.to - 1.0) > 0.002 { s.glare_alpha.duration(1.0, 0.40, false); }
        }
    } else if s.hovered {
        s.hovered = false;
        if !reduced {
            if s.locked {
                tilt_spring_retarget(s.nx, s.lock_nx, 14.0, 0.72, now);
                tilt_spring_retarget(s.ny, s.lock_ny, 14.0, 0.72, now);
                tilt_spring_retarget(s.active, 0.92, 14.0, 0.74, now);
                s.gx.duration(kui_ui::clampf(0.5 + s.lock_nx * 0.36, 0.08, 0.92), 0.36, false);
                s.gy.duration(kui_ui::clampf(0.5 + s.lock_ny * 0.36, 0.08, 0.92), 0.36, false);
                s.glare_alpha.duration(0.72, 0.36, false);
            } else {
                tilt_spring_retarget(s.nx, 0.0, 11.2, 0.56, now);
                tilt_spring_retarget(s.ny, 0.0, 11.2, 0.56, now);
                tilt_spring_retarget(s.active, 0.0, 11.2, 0.58, now);
                s.gx.duration(0.5, 0.50, false);
                s.gy.duration(0.5, 0.50, false);
                s.glare_alpha.duration(0.0, 0.40, false);
            }
        }
    }

    // Tactile press spring (0.08s down / 0.14s up)
    let is_down = ui.is_pressed(card_id);
    let press_target: f32 = if is_down { 1.0 } else { 0.0 };
    if abs(s.press_slide.to - press_target) > 0.002 {
        s.press_slide.duration(press_target, if is_down { 0.08 } else { 0.14 }, reduced);
    }

    // Instant reaction on MouseDown inside card bounds (plus synthetic click_id support)
    var md_card = false;
    var md_x: f32 = ui.mouse_pos.x;
    var md_y: f32 = ui.mouse_pos.y;
    var ev_i: i64 = 0;
    while ev_i < ui.events.len {
        let ev = ui.events[ev_i];
        if ev.kind == kui_ui::UiEventKind.MouseDown && ev.button == 1 && cb.size.width > 4.0 && cb.contains(kui_ui::point(ev.x, ev.y)) {
            md_card = true;
            md_x = ev.x;
            md_y = ev.y;
        }
        ev_i += 1;
    }

    if md_card || (ui.was_clicked(card_id) && !ui.click_from_keyboard) {
        if cb.size.width > 4.0 && cb.size.height > 4.0 {
            let px = if md_card { md_x } else { ui.mouse_pos.x };
            let py = if md_card { md_y } else { ui.mouse_pos.y };
            let u = kui_ui::clamp01((px - cb.origin.x) / cb.size.width);
            let v = kui_ui::clamp01((py - cb.origin.y) / cb.size.height);
            s.last_u = u;
            s.last_v = v;
            // Exact EMV chip coordinates on 340x214: (24..64, 78..108) -> u in 0.04..0.23, v in 0.32..0.55
            if u >= 0.04 && u <= 0.23 && v >= 0.32 && v <= 0.55 {
                set_accent(s, s.accent_idx + 1, reduced);
            } else {
                toggle_lock(s, reduced, now);
            }
        } else {
            toggle_lock(s, reduced, now);
        }
    }
    if ui.was_clicked(lock_id) {
        toggle_lock(s, reduced, now);
    }
    for idx in 0..4 {
        if ui.was_clicked(kui_ui::eid_index(kui_ui::eid_child(base, "finish"), idx)) {
            set_accent(s, idx, reduced);
        }
    }

    // Focus-scoped keyboard controls on card (Left/Right/Up/Down nudge ±0.35, Return/Space/t finish cycle, Escape unlock)
    if ui.is_focused(card_id) {
        if ui.key_pressed_named("Left") { nudge_angle(s, -0.35, 0.0, reduced, now); }
        else if ui.key_pressed_named("Right") { nudge_angle(s, 0.35, 0.0, reduced, now); }
        else if ui.key_pressed_named("Up") { nudge_angle(s, 0.0, -0.35, reduced, now); }
        else if ui.key_pressed_named("Down") { nudge_angle(s, 0.0, 0.35, reduced, now); }
        else if ui.key_pressed_named("Return") || ui.key_pressed_named("Space") || ui.key_pressed_named("t") {
            set_accent(s, s.accent_idx + 1, reduced);
        } else if ui.key_pressed_named("Escape") && s.locked {
            toggle_lock(s, reduced, now);
        }
    } else if ui.is_focused(lock_id) && ui.key_pressed_named("Escape") && s.locked {
        toggle_lock(s, reduced, now);
    }

    let nx_v, _, nx_a = tilt_spring_sample(s.nx, now);
    let ny_v, _, ny_a = tilt_spring_sample(s.ny, now);
    let act_v, _, act_a = tilt_spring_sample(s.active, now);
    let gx_v, gx_a = s.gx.value(reduced);
    let gy_v, gy_a = s.gy.value(reduced);
    let gl_v, gl_a = s.glare_alpha.value(reduced);
    let press_v, press_a = s.press_slide.value(reduced);
    let pulse_age, pulse_a = s.pulse_clock.time(0.45, reduced);
    let pulse_u = kui_ui::clamp01(pulse_age / 0.45);
    let pulse_b: f32 = if pulse_u < 1.0 && !reduced { sin(pulse_u * PI) * 0.45 } else { 0.0 };

    let c0r, a0 = s.c0_r.value(reduced);
    let c0g, a1 = s.c0_g.value(reduced);
    let c0b, a2 = s.c0_b.value(reduced);
    let c1r, a3 = s.c1_r.value(reduced);
    let c1g, a4 = s.c1_g.value(reduced);
    let c1b, a5 = s.c1_b.value(reduced);
    if !reduced && (nx_a || ny_a || act_a || gx_a || gy_a || gl_a || press_a || pulse_a || a0 || a1 || a2 || a3 || a4 || a5) {
        ui.request_animation_frame();
    }

    let c0 = kui_ui::rgba_to_hsla(kgpui::QuadColor { r: kui_ui::clamp01(c0r), g: kui_ui::clamp01(c0g), b: kui_ui::clamp01(c0b), a: 1.0 });
    let c1 = kui_ui::rgba_to_hsla(kgpui::QuadColor { r: kui_ui::clamp01(c1r), g: kui_ui::clamp01(c1g), b: kui_ui::clamp01(c1b), a: 1.0 });

    let focus_vis = ui.is_focus_visible(card_id);
    let press_t = if reduced { 0.0 } else { kui_ui::clamp01(press_v) };
    let nx: f32 = if reduced { 0.0 } else { nx_v };
    let ny: f32 = if reduced { 0.0 } else { ny_v };
    let active_t = kui_ui::clampf(act_v, 0.0, 1.3);
    let glare_eff: f32 = if reduced { 0.0 } else { kui_ui::clamp01(gl_v + pulse_b) };
    let rx_rad = (-ny * DEFAULT_MAX_TILT) * (PI / 180.0);
    let ry_rad = (nx * DEFAULT_MAX_TILT) * (PI / 180.0);
    let cur_scale: f32 = if reduced { 1.0 } else { 1.0 + (DEFAULT_SCALE - 1.0) * active_t + 0.012 * pulse_b - 0.018 * press_t };
    let lift_px: f32 = if reduced { if focus_vis { 4.0 } else { 0.0 } } else { (if focus_vis { 4.0 } else { 2.0 * active_t }) - 1.6 * press_t };
    let base_shadow_t: f32 = if focus_vis || (reduced && s.hovered) { 1.0 } else { kui_ui::clamp01(active_t) };
    let shadow_t = kui_ui::clamp01(base_shadow_t - 0.25 * press_t);

    // Responsive card sizing for 320px/390px mobile without overflow
    let card_w = min(DEFAULT_WIDTH, max(240.0, ui.viewport_w - 40.0));
    let sc = card_w / DEFAULT_WIDTH;
    let card_h = DEFAULT_HEIGHT * sc;
    let pad_m: f32 = 20.0;
    let cw = card_w + pad_m * 2.0;
    let ch = card_h + pad_m * 2.0;
    let surf = surface_new(pad_m, pad_m, card_w, card_h, DEFAULT_RADIUS * sc, rx_rad, ry_rad, cur_scale, lift_px, DEFAULT_PERSPECTIVE);
    let fin = card_finish(s.accent_idx);

    let pt_brand = surface_project(surf, 24.0 / DEFAULT_WIDTH, 22.0 / DEFAULT_HEIGHT);
    let pt_num = surface_project(surf, 24.0 / DEFAULT_WIDTH, 122.0 / DEFAULT_HEIGHT);
    let pt_mlbl = surface_project(surf, 24.0 / DEFAULT_WIDTH, 155.0 / DEFAULT_HEIGHT);
    let pt_mval = surface_project(surf, 24.0 / DEFAULT_WIDTH, 173.0 / DEFAULT_HEIGHT);
    let pt_slbl = surface_project(surf, 130.0 / DEFAULT_WIDTH, 155.0 / DEFAULT_HEIGHT);
    let pt_sval = surface_project(surf, 130.0 / DEFAULT_WIDTH, 173.0 / DEFAULT_HEIGHT);

    // Exact hitbox card_w x card_h; canvases overflow by (-pad_m, -pad_m); glare overlay AFTER DOM text!
    let card_stage = kui_ui::div(ui)
        .id_u64(card_id)
        .role(kgpui::Role.Button)
        .aria_label(kui::tr(ui, "KUI membership card", "KUI 会员卡"))
        .tab_index(0)
        .relative()
        .w(card_w)
        .h(card_h)
        .max_w(DEFAULT_WIDTH)
        .flex_none()
        .cursor_pointer()
        .focus_ring(p.focus)
        // Base card canvas + dual dynamic shadows UNDER typography
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(-pad_m)
                .top(-pad_m)
                .w(cw)
                .h(ch)
                .child(paint_card_base_canvas(ui, surf, cw, ch, c0, c1, nx, ny, shadow_t, s.locked, dark))
        )
        // Projected typography lockup ("KUI Pro" / "KUI Black" / etc.)
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(pt_brand.x - pad_m)
                .top(pt_brand.y - pad_m)
                .flex_row()
                .items_center()
                .gap(5.0)
                .child(kui_ui::text_el(ui, "KUI").text_size(15.0 * sc * cur_scale).font_semibold().text_color(kgpui::white()).whitespace_nowrap())
                .child(kui_ui::text_el(ui, fin.tier).text_size(15.0 * sc * cur_scale).font_medium().text_color(kgpui::hsla(0.0, 0.0, 1.0, 0.78)).whitespace_nowrap())
        )
        // Masked card number
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(pt_num.x - pad_m)
                .top(pt_num.y - pad_m)
                .child(kui_ui::text_el(ui, "••••  ••••  ••••  4821").text_size(16.5 * sc * cur_scale).font_medium().text_color(kgpui::hsla(0.0, 0.0, 1.0, 0.95)).whitespace_nowrap())
        )
        // Bottom metadata columns
        .child(
            kui_ui::div(ui).absolute().left(pt_mlbl.x - pad_m).top(pt_mlbl.y - pad_m)
                .child(kui_ui::text_el(ui, kui::tr(ui, "MEMBER", "持卡会员")).text_size(10.0 * sc * cur_scale).font_medium().text_color(kgpui::hsla(0.0, 0.0, 1.0, 0.62)).whitespace_nowrap())
        )
        .child(
            kui_ui::div(ui).absolute().left(pt_mval.x - pad_m).top(pt_mval.y - pad_m)
                .child(kui_ui::text_el(ui, "Leon Zhu").text_size(13.0 * sc * cur_scale).font_medium().text_color(kgpui::white()).whitespace_nowrap())
        )
        .child(
            kui_ui::div(ui).absolute().left(pt_slbl.x - pad_m).top(pt_slbl.y - pad_m)
                .child(kui_ui::text_el(ui, kui::tr(ui, "SINCE", "加入时间")).text_size(10.0 * sc * cur_scale).font_medium().text_color(kgpui::hsla(0.0, 0.0, 1.0, 0.62)).whitespace_nowrap())
        )
        .child(
            kui_ui::div(ui).absolute().left(pt_sval.x - pad_m).top(pt_sval.y - pad_m)
                .child(kui_ui::text_el(ui, "10/26").text_size(13.0 * sc * cur_scale).font_medium().text_color(kgpui::white()).whitespace_nowrap())
        )
        // Overlay specular glare + rim canvas AFTER typography (proper Z-order!)
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(-pad_m)
                .top(-pad_m)
                .w(cw)
                .h(ch)
                .child(paint_card_glare_canvas(ui, surf, cw, ch, kui_ui::clamp01(gx_v), kui_ui::clamp01(gy_v), glare_eff, s.locked, dark))
        );

    // Finish switcher strip + Lock angle button (mt 22 matching Rust)
    var finish_strip = kui_ui::div(ui).mt(22.0).w_full().flex_row().flex_wrap().items_center().justify_center().gap(6.0);
    for idx in 0..4 {
        let cf = card_finish(idx);
        let sel = idx == s.accent_idx;
        let lbl = kui::tr(ui, cf.name_en, cf.name_zh);
        finish_strip = finish_strip.child(
            kui_ui::div(ui)
                .id_u64(kui_ui::eid_index(kui_ui::eid_child(base, "finish"), idx))
                .role(kgpui::Role.Button)
                .aria_label(lbl)
                .tab_index(0)
                .selected(sel)
                .h(24.0)
                .px_pad(9.0)
                .flex_none()
                .rounded_full()
                .bg(if sel { p.chip } else { kgpui::transparent_black() })
                .hover_bg(p.hover)
                .border_1()
                .border_color(if sel { p.line_strong } else { p.line })
                .flex_row()
                .items_center()
                .gap(5.0)
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui_ui::div(ui).size(7.0).flex_none().rounded_full().bg(kui_ui::rgb(cf.c0)))
                .child(
                    kui_ui::text_el(ui, lbl)
                        .text_size(11.5)
                        .font_weight(if sel { kui_ui::FontWeight.Medium } else { kui_ui::FontWeight.Regular })
                        .text_color(if sel { p.ink } else { p.muted })
                        .whitespace_nowrap()
                )
        );
    }

    let lock_lbl = if s.locked {
        kui::tr(ui, "Angle locked", "角度已锁定")
    } else {
        kui::tr(ui, "Lock angle", "锁定角度")
    };
    finish_strip = finish_strip.child(
        kui_ui::div(ui)
            .id_u64(lock_id)
            .role(kgpui::Role.Button)
            .aria_label(lock_lbl)
            .tab_index(0)
            .selected(s.locked)
            .h(24.0)
            .px_pad(10.0)
            .flex_none()
            .rounded_full()
            .bg(if s.locked { p.chip } else { kgpui::transparent_black() })
            .hover_bg(p.hover)
            .border_1()
            .border_color(if s.locked { p.line_strong } else { p.line })
            .flex_row()
            .items_center()
            .cursor_pointer()
            .focus_ring(p.focus)
            .child(kui::pro_swap_label(ui, kui_ui::eid_child(base, "lock-lbl"), lock_lbl, 11.5, if s.locked { p.ink } else { p.muted }, true))
    );

    let hint_text = if s.locked {
        kui::tr(
            ui,
            "Angle locked · click card or press Esc to spring back",
            "角度已锁定 · 点击卡片或按 Esc 弹性复位",
        )
    } else {
        kui::tr(
            ui,
            "Move pointer to tilt · click card to lock · tap chip to switch finish",
            "移动指针体验 3D 倾斜 · 点击卡片锁定角度 · 点击芯片切换材质",
        )
    };

    let hint_el = if ui.viewport_w < 460.0 {
        kui_ui::text_el(ui, hint_text).text_size(12.0).text_color(kui_ui::rgb(0x8f8f8f)).text_center()
    } else {
        kui::pro_swap_label(ui, kui_ui::eid_child(base, "caption-swap"), hint_text, 12.5, kui_ui::rgb(0x8f8f8f), false)
    };
    let pad_x = if ui.viewport_w < 400.0 { 12.0 } else { 24.0 };
    // Transparent root (no baked showcase stage background!)
    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .px_pad(pad_x)
        .py_pad(32.0)
        .flex_col()
        .items_center()
        .justify_center()
        .child(card_stage)
        .child(finish_strip)
        .child(
            kui_ui::div(ui)
                .mt(12.0)
                .w_full()
                .flex_row()
                .items_center()
                .justify_center()
                .child(hint_el)
        )
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid0 = kui_ui::eid_hash("demo:tilt_card:main");
    let sid1 = kui_ui::eid_hash("demo:tilt_card:nx");
    let sid2 = kui_ui::eid_hash("demo:tilt_card:ny");
    let sid3 = kui_ui::eid_hash("demo:tilt_card:act");
    let sid4 = kui_ui::eid_hash("demo:tilt_card:glare");
    let sid5 = kui_ui::eid_hash("demo:tilt_card:c0");
    let sid6 = kui_ui::eid_hash("demo:tilt_card:c1");
    var s = live_new();
    {
        let r0 .= ui.state_of(sid0);
        if r0.initialized {
            s.accent_idx = r0.int_val & 3;
            s.locked = ((r0.int_val >> 2) & 1) != 0;
            s.hovered = ((r0.int_val >> 3) & 1) != 0;
            s.lock_nx = r0.float_val;
            s.lock_ny = r0.float_val2;
            s.last_u = r0.scroll_x;
            s.last_v = r0.scroll_y;
            s.pulse_clock = r0.clock;
            s.press_slide = r0.press_slide;
        }
    }
    {
        let r1 .= ui.state_of(sid1);
        if r1.initialized {
            s.nx.from = r1.float_val;
            s.nx.target = r1.float_val2;
            s.nx.velocity = r1.scroll_x;
            s.nx.omega = r1.scroll_y;
            s.nx.damping = r1.primary_slide.to;
            s.nx.start_secs = r1.clock.start_secs;
        }
    }
    {
        let r2 .= ui.state_of(sid2);
        if r2.initialized {
            s.ny.from = r2.float_val;
            s.ny.target = r2.float_val2;
            s.ny.velocity = r2.scroll_x;
            s.ny.omega = r2.scroll_y;
            s.ny.damping = r2.primary_slide.to;
            s.ny.start_secs = r2.clock.start_secs;
        }
    }
    {
        let r3 .= ui.state_of(sid3);
        if r3.initialized {
            s.active.from = r3.float_val;
            s.active.target = r3.float_val2;
            s.active.velocity = r3.scroll_x;
            s.active.omega = r3.scroll_y;
            s.active.damping = r3.primary_slide.to;
            s.active.start_secs = r3.clock.start_secs;
        }
    }
    {
        let r4 .= ui.state_of(sid4);
        if r4.initialized {
            s.gx = r4.primary_slide;
            s.gy = r4.secondary_slide;
            s.glare_alpha = r4.hover_slide;
        }
    }
    {
        let r5 .= ui.state_of(sid5);
        if r5.initialized {
            s.c0_r = r5.primary_slide;
            s.c0_g = r5.secondary_slide;
            s.c0_b = r5.hover_slide;
        }
    }
    {
        let r6 .= ui.state_of(sid6);
        if r6.initialized {
            s.c1_r = r6.primary_slide;
            s.c1_g = r6.secondary_slide;
            s.c1_b = r6.hover_slide;
        }
    }
    let el = render_showcase(s, ui);
    {
        let r0 .= ui.state_of(sid0);
        r0.initialized = true;
        r0.int_val = (s.accent_idx & 3) | (if s.locked { 4 } else { 0 }) | (if s.hovered { 8 } else { 0 });
        r0.float_val = s.lock_nx;
        r0.float_val2 = s.lock_ny;
        r0.scroll_x = s.last_u;
        r0.scroll_y = s.last_v;
        r0.clock = s.pulse_clock;
        r0.press_slide = s.press_slide;
    }
    {
        let r1 .= ui.state_of(sid1);
        r1.initialized = true;
        r1.float_val = s.nx.from;
        r1.float_val2 = s.nx.target;
        r1.scroll_x = s.nx.velocity;
        r1.scroll_y = s.nx.omega;
        r1.primary_slide.to = s.nx.damping;
        r1.clock.start_secs = s.nx.start_secs;
    }
    {
        let r2 .= ui.state_of(sid2);
        r2.initialized = true;
        r2.float_val = s.ny.from;
        r2.float_val2 = s.ny.target;
        r2.scroll_x = s.ny.velocity;
        r2.scroll_y = s.ny.omega;
        r2.primary_slide.to = s.ny.damping;
        r2.clock.start_secs = s.ny.start_secs;
    }
    {
        let r3 .= ui.state_of(sid3);
        r3.initialized = true;
        r3.float_val = s.active.from;
        r3.float_val2 = s.active.target;
        r3.scroll_x = s.active.velocity;
        r3.scroll_y = s.active.omega;
        r3.primary_slide.to = s.active.damping;
        r3.clock.start_secs = s.active.start_secs;
    }
    {
        let r4 .= ui.state_of(sid4);
        r4.initialized = true;
        r4.primary_slide = s.gx;
        r4.secondary_slide = s.gy;
        r4.hover_slide = s.glare_alpha;
    }
    {
        let r5 .= ui.state_of(sid5);
        r5.initialized = true;
        r5.primary_slide = s.c0_r;
        r5.secondary_slide = s.c0_g;
        r5.hover_slide = s.c0_b;
    }
    {
        let r6 .= ui.state_of(sid6);
        r6.initialized = true;
        r6.primary_slide = s.c1_r;
        r6.secondary_slide = s.c1_g;
        r6.hover_slide = s.c1_b;
    }
    el
}
