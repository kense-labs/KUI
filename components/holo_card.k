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
let HOLO_TEX_W: i32 = 168;
let HOLO_TEX_H: i32 = 236;

// Cached RGBA8 buffer for the 3D-projected holographic card face so resting frames do zero pixel work.
var holo_tex_cache: u8[>..] = [];
var holo_cache_valid: bool = false;
var holo_cache_back: bool = false;
var holo_cache_yaw: f32 = 0.0;
var holo_cache_pitch: f32 = 0.0;
var holo_cache_lx: f32 = 0.0;
var holo_cache_ly: f32 = 0.0;
var holo_cache_tx: f32 = 0.0;
var holo_cache_sweep: f32 = 0.0;
var holo_cache_int: f32 = 0.0;
var holo_cache_rt: bool = false;
var holo_cache_w: f32 = 0.0;
var holo_cache_h: f32 = 0.0;
var holo_cache_r: f32 = 0.0;
var holo_cache_bx0: f32 = 0.0;
var holo_cache_by0: f32 = 0.0;
var holo_cache_bw: f32 = 0.0;
var holo_cache_bh: f32 = 0.0;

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

fn holo_clamp_u8(v: f32) -> u8 {
    let r = round(v * 255.0);
    if r <= 0.0 { return 0; }
    if r >= 255.0 { return 255; }
    r as u8
}

// Compute tight projected bounding box of the 3D card surface in local canvas coordinates.
fn projected_rect(surf: HoloSurface) -> f32, f32, f32, f32 {
    let p0 = project(surf, 0.0, 0.0);
    let p1 = project(surf, 1.0, 0.0);
    let p2 = project(surf, 0.0, 1.0);
    let p3 = project(surf, 1.0, 1.0);
    let min_x = min(min(p0.x, p1.x), min(p2.x, p3.x));
    let max_x = max(max(p0.x, p1.x), max(p2.x, p3.x));
    let min_y = min(min(p0.y, p1.y), min(p2.y, p3.y));
    let max_y = max(max(p0.y, p1.y), max(p2.y, p3.y));
    return min_x, min_y, max(1.0, max_x - min_x), max(1.0, max_y - min_y);
}

// Rasterize the smooth 3D-projected card face (front/back gradients, rainbow foil,
// silky radial specular gleam, and exact rounded-rect SDF anti-aliasing with zero corner bleed).
fn ensure_holo_raster(
    surf: HoloSurface,
    yaw: f32,
    pitch: f32,
    back_visible: bool,
    light_x: f32,
    light_y: f32,
    tilt_x: f32,
    sweep: f32,
    intensity: f32,
    reduced_transparency: bool,
) -> f32, f32, f32, f32 {
    let p_min_x, p_min_y, p_w, p_h = projected_rect(surf);
    let bx0 = p_min_x - 2.0;
    let by0 = p_min_y - 2.0;
    let bw = p_w + 4.0;
    let bh = p_h + 4.0;

    if holo_cache_valid
        && holo_cache_back == back_visible
        && holo_cache_rt == reduced_transparency
        && abs(holo_cache_yaw - yaw) < 0.0005
        && abs(holo_cache_pitch - pitch) < 0.0005
        && abs(holo_cache_lx - light_x) < 0.0005
        && abs(holo_cache_ly - light_y) < 0.0005
        && abs(holo_cache_tx - tilt_x) < 0.0005
        && abs(holo_cache_sweep - sweep) < 0.0005
        && abs(holo_cache_int - intensity) < 0.0005
        && abs(holo_cache_w - surf.w) < 0.05
        && abs(holo_cache_h - surf.h) < 0.05
        && abs(holo_cache_r - surf.radius) < 0.05
    {
        return bx0, by0, bw, bh;
    }

    let tw = HOLO_TEX_W;
    let th = HOLO_TEX_H;
    let total = (tw as i64) * th * 4;
    holo_tex_cache.resize(total, 0);

    let scx = surf.pad_x + surf.w * 0.5;
    let scy = surf.pad_y + surf.h * 0.5 - surf.lift;
    let sy = surf.sin_y;
    let cy = surf.cos_y;
    let sx = surf.sin_x;
    let cx = surf.cos_x;
    let P = PERSPECTIVE;
    let W = max(1.0, surf.w);
    let H = max(1.0, surf.h);
    let inv_w = 1.0 / W;
    let inv_h = 1.0 / H;
    let rad = min(surf.radius, min(W, H) * 0.5);
    let hx = W * 0.5 - rad;
    let hy = H * 0.5 - rad;
    let aa = max(1.0, max(bw / tw, bh / th)) * 1.05;

    // Precompute gradient directions (exact CSS/GPUI linear_gradient angle convention)
    let deg119: f32 = 119.0;
    let r119 = radians(deg119);
    let dx119 = sin(r119);
    let dy119 = -cos(r119);
    let inv_l119 = 1.0 / max(1.0, abs(dx119) * W + abs(dy119) * H);

    let deg145: f32 = 145.0;
    let r145 = radians(deg145);
    let dx145 = sin(r145);
    let dy145 = -cos(r145);
    let inv_l145 = 1.0 / max(1.0, abs(dx145) * W + abs(dy145) * H);

    let deg20: f32 = 20.0;
    let r20 = radians(deg20);
    let dx20 = sin(r20);
    let dy20 = -cos(r20);
    let inv_l20 = 1.0 / max(1.0, abs(dx20) * W + abs(dy20) * H);

    // Precompute holographic foil & specular parameters
    let shine = min(1.0, 0.35 + 0.44 * (abs(light_x) + abs(light_y)) + sweep * 0.45) * intensity;
    let light_u = kui_ui::clamp01(0.5 + light_x * 0.48 + sweep * tilt_x * 0.14);
    let light_v = kui_ui::clamp01(0.5 + light_y * 0.48);
    let do_foil = intensity > 0.0 && !reduced_transparency;

    let deg_f: f32 = 118.0 + light_x * 30.0;
    let rf = radians(deg_f);
    let dxf = sin(rf);
    let dyf = -cos(rf);
    let inv_lf = 1.0 / max(1.0, abs(dxf) * W + abs(dyf) * H);
    let hue_raw = 0.78 + light_x * 0.22 + light_y * 0.16 + sweep * 0.33;
    let hue = hue_raw - floor(hue_raw);
    let hue2 = (hue + 0.43) - floor(hue + 0.43);
    let fc0 = kui_ui::to_rgba(kui_ui::hsla(hue, 0.62, 0.77, 0.18 * shine));
    let fc1 = kui_ui::to_rgba(kui_ui::hsla(hue2, 0.64, 0.74, 0.22 * shine));

    let p_cy = P * cy;
    let p_cx = P * cx;
    let sy_cx = sy * cx;
    let p_sy_sx = P * sy * sx;

    var py: i32 = 0;
    while py < th {
        let screen_y = by0 + (py + 0.5) * (bh / th);
        let y_rel = screen_y - scy;
        let a21 = p_sy_sx - y_rel * sy_cx;
        let a22 = p_cx + y_rel * sx;
        var px: i32 = 0;
        while px < tw {
            let screen_x = bx0 + (px + 0.5) * (bw / tw);
            let x_rel = screen_x - scx;
            let a11 = p_cy - x_rel * sy_cx;
            let a12 = x_rel * sx;
            let det = a11 * a22 - a12 * a21;
            let idx = ((py as i64) * tw + px) * 4;
            if abs(det) < 0.001 {
                holo_tex_cache[idx] = 0;
                holo_tex_cache[idx + 1] = 0;
                holo_tex_cache[idx + 2] = 0;
                holo_tex_cache[idx + 3] = 0;
                px += 1;
                continue;
            }
            let inv_det = P / det;
            let x = (x_rel * a22 - y_rel * a12) * inv_det;
            let y = (a11 * y_rel - a21 * x_rel) * inv_det;

            // Exact rounded-rectangle SDF in card pixel coordinates
            let ax = abs(x) - hx;
            let ay = abs(y) - hy;
            let qx = max(0.0, ax);
            let qy = max(0.0, ay);
            let sd = sqrt(qx * qx + qy * qy) + min(0.0, max(ax, ay)) - rad;
            let cov = kui_ui::clamp01(0.5 - sd / aa);
            if cov <= 0.001 {
                holo_tex_cache[idx] = 0;
                holo_tex_cache[idx + 1] = 0;
                holo_tex_cache[idx + 2] = 0;
                holo_tex_cache[idx + 3] = 0;
                px += 1;
                continue;
            }

            let u = kui_ui::clamp01(x * inv_w + 0.5);
            let v = kui_ui::clamp01(y * inv_h + 0.5);
            var r: f32 = 0.0;
            var g: f32 = 0.0;
            var b: f32 = 0.0;

            if !back_visible {
                // Layer 1: 90 deg green (#7adf8f) -> sage (#9ab9b1)
                r = 0.47843 + (0.60392 - 0.47843) * u;
                g = 0.87451 + (0.72549 - 0.87451) * u;
                b = 0.56078 + (0.69412 - 0.56078) * u;

                // Layer 2: 119 deg magenta wash (#e270dc, 0 @ 0.34 -> 1 @ 0.78)
                let g119 = 0.5 + (x * dx119 + y * dy119) * inv_l119;
                let ma = kui_ui::clamp01((g119 - 0.34) / 0.44);
                if ma > 0.001 {
                    let ima = 1.0 - ma;
                    r = r * ima + 0.88627 * ma;
                    g = g * ima + 0.43922 * ma;
                    b = b * ima + 0.86275 * ma;
                }

                // Layer 3: 180 deg dark bottom vignette (#111111 @ 0 at 0.35 -> #101011 @ 1 at 0.67)
                let da = kui_ui::clamp01((v - 0.35) / 0.32);
                if da > 0.001 {
                    let ida = 1.0 - da;
                    r = r * ida + 0.06275 * da;
                    g = g * ida + 0.06275 * da;
                    b = b * ida + 0.06667 * da;
                }
            } else {
                // Back Layer 1: 145 deg obsidian (#141414 -> #0e0f10)
                let t145 = kui_ui::clamp01(0.5 + (x * dx145 + y * dy145) * inv_l145);
                r = 0.07843 + (0.05490 - 0.07843) * t145;
                g = 0.07843 + (0.05882 - 0.07843) * t145;
                b = 0.07843 + (0.06275 - 0.07843) * t145;

                // Back Layer 2: 20 deg subtle sage wash (#52704f @ 0.10 -> 0 @ 0.62)
                let g20 = 0.5 + (x * dx20 + y * dy20) * inv_l20;
                let sa = 0.10 * (1.0 - kui_ui::clamp01(g20 / 0.62));
                if sa > 0.0005 {
                    let isa = 1.0 - sa;
                    r = r * isa + 0.32157 * sa;
                    g = g * isa + 0.43922 * sa;
                    b = b * isa + 0.30980 * sa;
                }
            }

            // Holographic rainbow foil wash (118 + 30*light_x deg)
            if do_foil {
                let tf = kui_ui::clamp01(0.5 + (x * dxf + y * dyf) * inv_lf);
                let inv_tf = 1.0 - tf;
                let fa = fc0.a * inv_tf + fc1.a * tf;
                if fa > 0.0005 {
                    let fr = (fc0.r * fc0.a * inv_tf + fc1.r * fc1.a * tf) / fa;
                    let fg = (fc0.g * fc0.a * inv_tf + fc1.g * fc1.a * tf) / fa;
                    let fb = (fc0.b * fc0.a * inv_tf + fc1.b * fc1.a * tf) / fa;
                    let ifa = 1.0 - fa;
                    r = r * ifa + fr * fa;
                    g = g * ifa + fg * fa;
                    b = b * ifa + fb * fa;
                }
            }

            // Smooth elliptical specular gleam matching Rust's 7 concentric shine ovals
            if intensity > 0.0 {
                let du = u - light_u;
                let dv = (v - light_v) / 0.78;
                let ed = sqrt(du * du + dv * dv) / 0.532;
                if ed < 1.0 {
                    let fall = 1.0 - ed;
                    let ga = shine * 0.125 * fall * (0.65 + 0.35 * fall);
                    let iga = 1.0 - ga;
                    r = r * iga + ga;
                    g = g * iga + ga;
                    b = b * iga + ga;
                }
            }

            // Crisp hairline inner rim for subtle edge definition on dark surfaces
            if sd > -1.35 && sd <= 0.0 {
                let rim = 0.09 * (1.0 - (-sd) / 1.35);
                let irim = 1.0 - rim;
                r = r * irim + rim;
                g = g * irim + rim;
                b = b * irim + rim;
            }

            holo_tex_cache[idx] = holo_clamp_u8(r);
            holo_tex_cache[idx + 1] = holo_clamp_u8(g);
            holo_tex_cache[idx + 2] = holo_clamp_u8(b);
            holo_tex_cache[idx + 3] = holo_clamp_u8(cov);
            px += 1;
        }
        py += 1;
    }

    holo_cache_valid = true;
    holo_cache_back = back_visible;
    holo_cache_yaw = yaw;
    holo_cache_pitch = pitch;
    holo_cache_lx = light_x;
    holo_cache_ly = light_y;
    holo_cache_tx = tilt_x;
    holo_cache_sweep = sweep;
    holo_cache_int = intensity;
    holo_cache_rt = reduced_transparency;
    holo_cache_w = surf.w;
    holo_cache_h = surf.h;
    holo_cache_r = surf.radius;
    holo_cache_bx0 = bx0;
    holo_cache_by0 = by0;
    holo_cache_bw = bw;
    holo_cache_bh = bh;
    return bx0, by0, bw, bh;
}

// Crisp vector overlay: Pro pill capsule, 1px divider, 126 glitter flecks, and 2px focus ring.
fn render_holo_overlay(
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
    var dl = kui_ui::DrawList { record_vec: true, .. };
    var pb = kui_ui::PathBuilder { .. };

    if !back_visible {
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
    }

    // 126 holographic diamond glitter flecks near light center (cx, cy)
    if intensity > 0.0 && !reduced_motion && !reduced_transparency {
        let shine = min(1.0, 0.35 + 0.44 * (abs(light_x) + abs(light_y)) + sweep * 0.45) * intensity;
        let cx = kui_ui::clamp01(0.5 + light_x * 0.48 + sweep * tilt_x * 0.14);
        let cy = kui_ui::clamp01(0.5 + light_y * 0.48);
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

    // 3D projected 2px keyboard focus ring when keyboard-focused
    if show_focus_ring {
        pb.reset();
        trace_card_outline(pb, surf);
        pb.stroke_into(dl, 2.0, focus_col, true);
    }

    kui_ui::canvas_dl_el(ui, total_w, total_h, dl)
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
    let p_min_x, p_min_y, p_w, p_h = projected_rect(surf);
    let sh = kui_ui::box_shadow(
        kgpui::black().opacity(0.24),
        kui_ui::point(-tx * 12.0, 13.0 - ty * 10.0 + lift),
        25.0,
        0.0,
    );
    let visible_face = abs(cos(yaw)) > 0.025;
    let face_overlay = render_holo_overlay(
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
                .left(p_min_x - pad_x)
                .top(p_min_y - pad_y)
                .w(p_w)
                .h(p_h)
                .rounded(radius)
                .shadow(sh),
        );

    if visible_face {
        let bx0, by0, bw, bh = ensure_holo_raster(
            surf,
            yaw,
            pitch,
            back_visible,
            lx,
            ly,
            tx,
            sweep,
            st.intensity,
            st.reduced_transparency,
        );
        root = root.child(
            kui_ui::div(ui)
                .absolute()
                .left(bx0 - pad_x)
                .top(by0 - pad_y)
                .w(bw)
                .h(bh)
                .child(kui_ui::raster_el(ui, bw, bh, HOLO_TEX_W, HOLO_TEX_H, holo_tex_cache)),
        );
    }

    root = root.child(
        kui_ui::div(ui)
            .absolute()
            .left(-pad_x)
            .top(-pad_y)
            .w(total_w)
            .h(total_h)
            .child(face_overlay),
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
            let p_pro = project(surf, 250.5 / CARD_W, 32.0 / CARD_H);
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
                        .left(p_pro.x - pad_x - 19.5 * scale)
                        .top(p_pro.y - pad_y - 10.5 * scale)
                        .w(39.0 * scale)
                        .h(21.0 * scale)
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
