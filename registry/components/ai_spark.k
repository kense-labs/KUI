// AiSpark — Optically sized eight-ray AI activity mark with interruptible state motion,
// Mark / Pill / Avatar variants, orbiting generation particles, and 6-step optical size ladder.
// Direct pure-K port of upstream KUI `registry/src/components/ai_spark.rs`
// and `apps/story/src/extra_story/spark.rs`.

namespace kui_ai_spark;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.path;
import engine.draw;
import engine.style;
import engine.state;
import engine.element;
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.color_motion;
import primitives.glyph;
import components.text_shimmer;

const TAU_F64: f64 = 6.283185307179586;
const PI_F64: f64 = 3.141592653589793;
const DEG2RAD_F64: f64 = 0.017453292519943295;
const LN_8: f64 = 2.0794415416798357;

enum SparkStatus {
    Idle,
    Thinking,
    Writing,
    Done,
    Error,
}

enum SparkVariant {
    Mark,
    Pill,
    Avatar,
}

enum SparkTone {
    Accent,
    Foreground,
    Muted,
    Inherit,
}

struct SparkRay {
    inner: f32 = 0.0,
    outer: f32 = 0.0,
    base: f32 = 0.0,
    tip: f32 = 0.0,
    dot: bool = false,
}

struct SparkGeometry {
    primary: SparkRay = SparkRay {},
    diagonal: SparkRay = SparkRay {},
    core: f32 = 0.0,
    tone: f32 = 0.5,
    particles: bool = false,
}

struct SparkMotion {
    status: SparkStatus = SparkStatus.Idle,
    twinkle: bool = true,
    from: f64[6] = [1.0, 0.0, 0.0, 0.0, 0.0, 0.0],
    to: i64 = 0,
    mix_start: f64 = 0.0,
    mix_duration: f64 = 0.0,
    time: f64 = 0.0,
    clock: f64 = 0.0,
    angle: f64 = 0.0,
    velocity: f64 = 0.0,
    has_target: bool = false,
    target: f64 = 0.0,
    glide_start: f64 = 0.0,
    glide_from: f64 = 0.0,
    glide_v0: f64 = 0.0,
    glide_distance: f64 = 0.0,
    glide_duration: f64 = 0.0,
    impulse_count: i64 = 0,
    impulse_kind: i64[8] = [0; 8],
    impulse_start: f64[8] = [0.0; 8],
}

fn status_idx(st: SparkStatus) -> i64 {
    match st {
        Idle => 0,
        Thinking => 1,
        Writing => 2,
        Done => 3,
        Error => 4,
    }
}

fn status_from_idx(i: i64) -> SparkStatus {
    if i == 1 { return SparkStatus.Thinking; }
    if i == 2 { return SparkStatus.Writing; }
    if i == 3 { return SparkStatus.Done; }
    if i == 4 { return SparkStatus.Error; }
    SparkStatus.Idle
}

fn status_busy(st: SparkStatus) -> bool {
    st == SparkStatus.Thinking || st == SparkStatus.Writing
}

fn source_idx(st: SparkStatus, twinkle: bool) -> i64 {
    if st == SparkStatus.Idle {
        return if twinkle { 0 } else { 1 };
    }
    status_idx(st) + 1
}

fn clamp01(v: f32) -> f32 {
    if v < 0.0 { return 0.0; }
    if v > 1.0 { return 1.0; }
    v
}

fn clamp01_f64(v: f64) -> f64 {
    if v < 0.0 { return 0.0; }
    if v > 1.0 { return 1.0; }
    v
}

fn frac_f64(x: f64) -> f64 {
    x - floor(x)
}

fn breath_f64(x: f64) -> f64 {
    0.5 - 0.5 * cos(TAU_F64 * x)
}

fn pulse_f64(x: f64, start: f64, width: f64) -> f64 {
    if x <= start || x >= start + width { return 0.0; }
    let s = sin(PI_F64 * (x - start) / width);
    s * s
}

fn heartbeat(x: f64) -> f64 {
    pulse_f64(x, 0.0, 0.20) + 0.62 * pulse_f64(x, 0.20, 0.22)
}

fn cubic_f64(x: f64) -> f64 {
    if x < 0.5 {
        return 4.0 * x * x * x;
    }
    let u = -2.0 * x + 2.0;
    1.0 - (u * u * u) * 0.5
}

fn label_exit_ease(x: f32) -> f32 {
    var lo: f32 = 0.0;
    var hi: f32 = 1.0;
    var k: i64 = 0;
    while k < 20 {
        let t = (lo + hi) * 0.5;
        let at = 3.0 * 0.58 * (1.0 - t) * t * t + t * t * t;
        if at < x { lo = t; } else { hi = t; }
        k += 1;
    }
    let t = (lo + hi) * 0.5;
    3.0 * (1.0 - t) * t * t + t * t * t
}

fn phase_offset(i: i64) -> f64 {
    if i == 0 { return 0.0; }
    if i == 1 { return 0.021; }
    if i == 2 { return -0.014; }
    if i == 3 { return 0.017; }
    if i == 4 { return -0.019; }
    if i == 5 { return 0.012; }
    if i == 6 { return 0.008; }
    -0.016
}

fn eval_pose(src: i64, t: f64) -> f32[35] {
    var out: f32[35] = [0.0; 35];
    var i: i64 = 0;
    while i < 8 {
        let even = (i % 2) == 0;
        let ph = phase_offset(i);
        var r0: f64 = 1.0;
        var r1: f64 = 1.0;
        var r2: f64 = 0.0;
        var r3: f64 = 1.0;
        if src == 0 || src == 1 {
            let a = if src == 0 && !even {
                pulse_f64(frac_f64(t / 6.4 - (i - 1.0) / 8.0 + ph), 0.0, 0.32)
            } else {
                0.0
            };
            r0 = 1.0 + 0.3 * a;
            r1 = 1.0 + 0.08 * a;
            r2 = a;
            r3 = 1.0;
        } else if src == 2 {
            let b = max(0.0, breath_f64(t / 1.9 - i / 8.0 + ph));
            let a = pow(b, 1.35);
            if even {
                r0 = 0.7 + 0.3 * a;
                r1 = 0.94 + 0.08 * a;
                r2 = -1.0 + 2.0 * a;
                r3 = 1.0;
            } else {
                r0 = 0.42 + 0.78 * a;
                r1 = 0.88 + 0.16 * a;
                r2 = -1.0 + 3.0 * a;
                r3 = 0.5 + 0.5 * a;
            }
        } else if src == 3 {
            let lag = if even { 0.0 } else { 0.17 };
            let a = heartbeat(frac_f64(t / 1.04 - lag - 0.045 * (i >> 1) + 0.3 * ph));
            if even {
                r0 = 0.7 + 0.32 * a;
                r1 = 0.96 + 0.08 * a;
                r2 = 0.8 * a;
                r3 = 1.0;
            } else {
                r0 = 0.55 + 0.65 * a;
                r1 = 0.92 + 0.12 * a;
                r2 = 2.5 * a;
                r3 = 0.6 + 0.4 * a;
            }
        } else if src == 4 {
            r0 = 1.0; r1 = 1.0; r2 = 0.0; r3 = 1.0;
        } else {
            if even {
                r0 = 0.56; r1 = 0.96; r2 = -1.0; r3 = 1.0;
            } else {
                r0 = 0.34; r1 = 0.90; r2 = -2.0; r3 = 0.45;
            }
        }
        out[4 * i] = r0 as f32;
        out[4 * i + 1] = r1 as f32;
        out[4 * i + 2] = r2 as f32;
        out[4 * i + 3] = r3 as f32;
        i += 1;
    }
    if src == 0 {
        out[32] = (1.0 + 0.018 * breath_f64(t / 6.4)) as f32;
        out[33] = (1.0 + 0.10 * breath_f64(t / 3.2)) as f32;
        out[34] = 0.0;
    } else if src == 1 || src == 4 {
        out[32] = 1.0;
        out[33] = 1.0;
        out[34] = 0.0;
    } else if src == 2 {
        out[32] = (0.965 + 0.03 * breath_f64(t / 4.0)) as f32;
        out[33] = (0.70 + 0.22 * breath_f64(t)) as f32;
        out[34] = 0.0;
    } else if src == 3 {
        out[32] = (0.975 + 0.035 * heartbeat(frac_f64(t / 1.04))) as f32;
        out[33] = (0.90 + 0.50 * heartbeat(frac_f64(t / 1.04 - 0.03))) as f32;
        out[34] = 1.0;
    } else {
        out[32] = 0.96;
        out[33] = 0.80;
        out[34] = 0.0;
    }
    out
}

fn motion_new(st: SparkStatus, twinkle: bool) -> SparkMotion {
    let to = source_idx(st, twinkle);
    var from: f64[6] = [0.0; 6];
    from[to] = 1.0;
    SparkMotion {
        status: st,
        twinkle: twinkle,
        from: from,
        to: to,
        mix_start: 0.0,
        mix_duration: 0.0,
        time: 0.0,
        clock: 0.0,
        angle: 0.0,
        velocity: 0.0,
        has_target: false,
        target: 0.0,
        glide_start: 0.0,
        glide_from: 0.0,
        glide_v0: 0.0,
        glide_distance: 0.0,
        glide_duration: 0.0,
        impulse_count: 0,
        impulse_kind: [0; 8],
        impulse_start: [0.0; 8],
    }
}

fn motion_progress(m: const SparkMotion&) -> f64 {
    if m.mix_duration <= 0.0 { return 1.0; }
    clamp01_f64((m.clock - m.mix_start) / m.mix_duration)
}

fn motion_weights(m: const SparkMotion&) -> f64[6] {
    let u = cubic_f64(motion_progress(m));
    var w: f64[6] = [0.0; 6];
    var i: i64 = 0;
    while i < 6 {
        w[i] = m.from[i] * (1.0 - u);
        i += 1;
    }
    w[m.to] += u;
    w
}

fn motion_retarget(m: SparkMotion&, st: SparkStatus, twinkle: bool, reduced: bool) {
    if m.status == st && m.twinkle == twinkle { return; }
    m.from = motion_weights(m);
    m.to = source_idx(st, twinkle);
    m.mix_start = m.clock;
    m.mix_duration = if reduced {
        0.20
    } else if st == SparkStatus.Writing {
        0.42
    } else if st == SparkStatus.Done {
        0.50
    } else {
        0.56
    };
    if m.status != st {
        m.has_target = false;
        if !reduced && (st == SparkStatus.Done || st == SparkStatus.Error) {
            if m.impulse_count < 8 {
                m.impulse_kind[m.impulse_count] = status_idx(st);
                m.impulse_start[m.impulse_count] = m.clock;
                m.impulse_count += 1;
            }
        }
    }
    m.status = st;
    m.twinkle = twinkle;
}

fn motion_active(m: const SparkMotion&, reduced: bool) -> bool {
    if motion_progress(m) < 1.0 || m.impulse_count > 0 { return true; }
    if reduced { return false; }
    if status_busy(m.status) { return true; }
    if m.status == SparkStatus.Idle && m.twinkle { return true; }
    if !m.has_target || abs(m.target - m.angle) > 0.00000001 { return true; }
    false
}

fn motion_advance(m: SparkMotion&, dt_raw: f64, speed: f64, reduced: bool) {
    let dt = max(0.0, min(1.0 / 30.0, dt_raw));
    m.clock += dt;
    if !reduced {
        m.time += dt * speed;
    }
    // Retain impulses younger than 0.7s
    var dst: i64 = 0;
    var k: i64 = 0;
    while k < m.impulse_count {
        if m.clock - m.impulse_start[k] < 0.7 {
            m.impulse_kind[dst] = m.impulse_kind[k];
            m.impulse_start[dst] = m.impulse_start[k];
            dst += 1;
        }
        k += 1;
    }
    m.impulse_count = dst;

    if reduced {
        m.velocity = 0.0;
        m.angle = 90.0 * floor(m.angle / 90.0 + 0.5);
        m.target = m.angle;
        m.has_target = true;
        return;
    }

    if status_busy(m.status) {
        m.has_target = false;
        let spin: f64 = if m.status == SparkStatus.Thinking { 26.0 } else { 46.0 };
        m.velocity += (spin * speed - m.velocity) * (1.0 - exp(-3.0 * dt));
        m.angle += m.velocity * dt;
        if m.angle >= 360.0 { m.angle -= 360.0; }
    } else {
        if !m.has_target {
            let v0 = max(0.0, m.velocity);
            let target = 90.0 * ceil((m.angle + 0.2 * v0) / 90.0 - 0.000001);
            let dist = target - m.angle;
            m.target = target;
            m.has_target = true;
            m.glide_start = m.clock;
            m.glide_from = m.angle;
            m.glide_v0 = v0;
            m.glide_distance = dist;
            let raw_dur = if v0 > 0.5 { 3.0 * dist / v0 } else { 1.2 };
            m.glide_duration = max(0.6, min(1.8, raw_dur));
        }
        let t = m.clock - m.glide_start;
        if m.glide_distance < 0.01 || t >= m.glide_duration {
            m.angle = m.target;
            m.velocity = 0.0;
        } else {
            let d = m.glide_distance;
            let v0 = m.glide_v0;
            let dur = m.glide_duration;
            let a = (3.0 * d - 2.0 * v0 * dur) / (dur * dur);
            let b = (v0 * dur - 2.0 * d) / (dur * dur * dur);
            m.angle = m.glide_from + v0 * t + a * t * t + b * t * t * t;
            m.velocity = v0 + 2.0 * a * t + 3.0 * b * t * t;
        }
    }

    if !motion_active(m, false) {
        var rem = m.angle - floor(m.angle / 360.0) * 360.0;
        if rem < 0.0 { rem += 360.0; }
        m.angle = rem;
        m.target = m.angle;
        m.has_target = true;
    }
}

fn motion_drawing(m: const SparkMotion&, reduced: bool) -> f32[35], f64 {
    var out: f32[35] = [0.0; 35];
    let t = if reduced { 0.0 } else { m.time };
    let weights = motion_weights(m);
    var src: i64 = 0;
    while src < 6 {
        let w = weights[src];
        if w > 0.0 {
            let p = eval_pose(src, t);
            var j: i64 = 0;
            while j < 35 {
                out[j] += (p[j] * w) as f32;
                j += 1;
            }
        }
        src += 1;
    }
    var shake: f64 = 0.0;
    if !reduced {
        var k: i64 = 0;
        while k < m.impulse_count {
            let it = m.clock - m.impulse_start[k];
            if m.impulse_kind[k] == 4 {
                if it >= 0.0 && it < 0.46 {
                    let decay = 1.0 - it / 0.46;
                    shake += 3.2 * sin(TAU_F64 * it / 0.15) * decay * decay;
                }
            } else {
                var g: f64 = 0.0;
                if it >= 0.0 && it < 0.68 {
                    if it < 0.17 {
                        let u = 1.0 - it / 0.17;
                        g = 1.0 - u * u * u;
                    } else {
                        g = 1.0 - cubic_f64((it - 0.17) / 0.51);
                    }
                }
                if g > 0.0 {
                    var i: i64 = 0;
                    while i < 8 {
                        let even = (i % 2) == 0;
                        out[4 * i] *= (1.0 - (if even { 0.12 } else { 0.20 }) * g) as f32;
                        out[4 * i + 2] -= ((if even { 2.4 } else { 3.0 }) * g) as f32;
                        i += 1;
                    }
                    out[32] *= (1.0 - 0.045 * g) as f32;
                    out[33] *= (1.0 + 0.35 * g) as f32;
                }
            }
            k += 1;
        }
    }
    return out, shake;
}

fn optical_h(side: f32) -> f32 {
    let s = max(1.0, side as f64);
    clamp01((log(s / 12.0) / LN_8) as f32)
}

fn lerp_f32(a: f32, b: f32, t: f32) -> f32 {
    a + (b - a) * t
}

fn spark_geometry(side: f32) -> SparkGeometry {
    let h = optical_h(side);
    let primary = SparkRay {
        inner: lerp_f32(11.0, 13.5, h),
        outer: lerp_f32(41.5, 44.0, h),
        base: lerp_f32(8.4, 5.6, h),
        tip: lerp_f32(3.9, 1.8, h),
        dot: false,
    };
    let diagonal = if side < 18.0 {
        SparkRay {
            inner: 27.0,
            outer: 27.0,
            base: 5.6 + (5.0 - 5.6) * clamp01((side - 12.0) / 6.0),
            tip: 0.0,
            dot: true,
        }
    } else {
        SparkRay {
            inner: lerp_f32(23.5, 22.0, h),
            outer: lerp_f32(32.0, 36.0, h),
            base: lerp_f32(4.9, 3.7, h),
            tip: lerp_f32(2.3, 1.4, h),
            dot: false,
        }
    };
    let core: f32 = if side >= 28.0 { lerp_f32(2.6, 3.4, h) } else { 0.0 };
    SparkGeometry {
        primary: primary,
        diagonal: diagonal,
        core: core,
        tone: lerp_f32(0.66, 0.50, h),
        particles: side >= 40.0,
    }
}

fn draw_tapered_ray(
    dl: kui_ui::DrawList&,
    ray: SparkRay,
    angle_deg: f64,
    cx: f32,
    cy: f32,
    unit: f32,
    color: kgpui::Hsla,
) {
    let rad = angle_deg * DEG2RAD_F64;
    let sn = sin(rad) as f32;
    let cs = cos(rad) as f32;

    let dist = ray.outer - ray.inner;
    let a = max(0.0, ray.base);
    let b = max(0.0, ray.tip);

    if ray.dot || dist <= a - b + 0.001 {
        let rx = cx - (-ray.inner) * sn * unit;
        let ry = cy + (-ray.inner) * cs * unit;
        var dot = kui_ui::PathBuilder { .. };
        dot.add_circle(rx, ry, max(0.5, a * unit), 14);
        dot.fill_into(dl, color);
        return;
    }

    let s = clamp01((a - b) / max(0.01, dist));
    let c = sqrt(max(0.0, 1.0 - s * s));
    let bx = a * c;
    let by = -ray.inner - a * s;
    let tx = b * c;
    let ty = -ray.outer - b * s;

    let p0x = cx + (bx * cs - by * sn) * unit;
    let p0y = cy + (bx * sn + by * cs) * unit;
    let p1x = cx + (tx * cs - ty * sn) * unit;
    let p1y = cy + (tx * sn + ty * cs) * unit;
    let p2x = cx + (-tx * cs - ty * sn) * unit;
    let p2y = cy + (-tx * sn + ty * cs) * unit;
    let p3x = cx + (-bx * cs - by * sn) * unit;
    let p3y = cy + (-bx * sn + by * cs) * unit;

    var poly = kui_ui::PathBuilder { .. };
    poly.move_to(kgpui::Point { x: p0x, y: p0y });
    poly.line_to(kgpui::Point { x: p1x, y: p1y });
    poly.line_to(kgpui::Point { x: p2x, y: p2y });
    poly.line_to(kgpui::Point { x: p3x, y: p3y });
    poly.close();
    poly.fill_into(dl, color);

    let base_cx = cx - (-ray.inner) * sn * unit;
    let base_cy = cy + (-ray.inner) * cs * unit;
    var bc = kui_ui::PathBuilder { .. };
    bc.add_circle(base_cx, base_cy, max(0.4, a * unit), 12);
    bc.fill_into(dl, color);

    let tip_cx = cx - (-ray.outer) * sn * unit;
    let tip_cy = cy + (-ray.outer) * cs * unit;
    var tc = kui_ui::PathBuilder { .. };
    tc.add_circle(tip_cx, tip_cy, max(0.35, b * unit), 12);
    tc.fill_into(dl, color);
}

fn paint_spark_pose(
    ui: kui_ui::Ui&,
    side: f32,
    pose: f32[35],
    angle: f64,
    shake_x: f64,
    t_anim: f64,
    ink: kgpui::Hsla,
) -> kui_ui::El {
    let geo = spark_geometry(side);
    var dl = kui_ui::DrawList { .. };

    let overall = pose[32];
    let core_mul = pose[33];
    let part_alpha = pose[34];

    let unit = (side / 100.0) * overall;
    let cx = side * 0.5 + (shake_x as f32) * (side / 100.0);
    let cy = side * 0.5;

    var i: i64 = 0;
    while i < 8 {
        let even = (i % 2) == 0;
        let len_m = max(0.0, pose[4 * i]);
        let wid_m = pose[4 * i + 1];
        let in_shift = pose[4 * i + 2];
        let op_m = pose[4 * i + 3];

        let base_ray = if even { geo.primary } else { geo.diagonal };
        let inner_v = base_ray.inner + in_shift;
        let dot_scale: f32 = if base_ray.dot { 0.72 + 0.28 * min(1.3, len_m) } else { 1.0 };
        let ray = SparkRay {
            inner: inner_v,
            outer: inner_v + (base_ray.outer - base_ray.inner) * len_m,
            base: base_ray.base * wid_m * dot_scale,
            tip: base_ray.tip * wid_m,
            dot: base_ray.dot,
        };
        let ray_alpha = clamp01(op_m * (if even { 1.0 } else { geo.tone }));
        draw_tapered_ray(dl, ray, angle + i * 45.0, cx, cy, unit, ink.opacity(ray_alpha));
        i += 1;
    }

    if geo.core > 0.0 {
        let cr = geo.core * max(0.0, core_mul) * unit;
        if cr > 0.2 {
            var core_pb = kui_ui::PathBuilder { .. };
            core_pb.add_circle(cx, cy, cr, 14);
            core_pb.fill_into(dl, ink.opacity(geo.tone));
        }
    }

    if geo.particles && part_alpha >= 0.01 {
        var pi: i64 = 0;
        while pi < 2 {
            let deg = if pi == 0 { 30.0 + 360.0 * t_anim / 2.6 } else { 210.0 + 360.0 * t_anim / 3.9 };
            let rad = deg * DEG2RAD_F64;
            let px_pt = cx + 47.5 * (sin(rad) as f32) * unit;
            let py_pt = cy - 47.5 * (cos(rad) as f32) * unit;
            let pop = part_alpha * (0.55 + 0.45 * breath_f64(t_anim / 1.3 + 0.5 * pi)) * (if pi == 0 { 0.80 } else { geo.tone as f64 });
            let pr = (if pi == 0 { 1.9 } else { 1.3 }) * (0.5 + 0.5 * part_alpha) * unit;
            var pp = kui_ui::PathBuilder { .. };
            pp.add_circle(px_pt, py_pt, max(0.5, pr), 12);
            pp.fill_into(dl, ink.opacity(clamp01(pop as f32)));
            pi += 1;
        }
    }

    kui_ui::canvas_el(ui, side, side, dl.vertices)
}

struct AiSpark {
    id_str: const u8[:] = "ai-spark",
    size: f32 = 24.0,
    custom_size: bool = false,
    variant: SparkVariant = SparkVariant.Mark,
    tone: SparkTone = SparkTone.Accent,
    has_color: bool = false,
    color: kgpui::Hsla = kgpui::hsla(0.0, 0.0, 0.0, 0.0),
    status: SparkStatus = SparkStatus.Idle,
    twinkle: bool = true,
    speed: f32 = 1.0,
    paused: bool = false,
    visible: bool = true,
    auto_play: bool = true,
    auto_started: f64 = 0.0,
    announce: bool = true,
    decorative: bool = false,
    aria_override: const u8[:] = "",
    label_override: const u8[:] = "",
    motion: SparkMotion = SparkMotion {},
    last_secs: f64 = -1.0,
    has_ink_fade: bool = false,
    ink_fade: kui::ColorFade = kui::ColorFade { from: kgpui::hsla(0.0, 0.0, 0.0, 0.0), to: kgpui::hsla(0.0, 0.0, 0.0, 0.0), at_secs: 0.0 },
    has_bg_fade: bool = false,
    bg_fade: kui::ColorFade = kui::ColorFade { from: kgpui::hsla(0.0, 0.0, 0.0, 0.0), to: kgpui::hsla(0.0, 0.0, 0.0, 0.0), at_secs: 0.0 },
    shimmer: kui_text_shimmer::TextShimmer = kui_text_shimmer::TextShimmer {},
    shimmer_inited: bool = false,
    prev_label: u8[..48] = [],
    cur_label: u8[..48] = [],
    label_at: f64 = -1.0,
    label_width: kui_ui::Slide = kui_ui::Slide {},
    label_sized: bool = false,
}

fn new(id: const u8[:]) -> AiSpark {
    let now = kui_ui::now_secs();
    AiSpark {
        id_str: id,
        size: 24.0,
        custom_size: false,
        variant: SparkVariant.Mark,
        tone: SparkTone.Accent,
        has_color: false,
        color: kgpui::hsla(0.0, 0.0, 0.0, 0.0),
        status: SparkStatus.Idle,
        twinkle: true,
        speed: 1.0,
        paused: false,
        visible: true,
        auto_play: true,
        auto_started: now,
        announce: true,
        decorative: false,
        aria_override: "",
        label_override: "",
        motion: motion_new(SparkStatus.Idle, true),
        last_secs: now,
        has_ink_fade: false,
        ink_fade: kui::ColorFade { from: kgpui::hsla(0.0, 0.0, 0.0, 0.0), to: kgpui::hsla(0.0, 0.0, 0.0, 0.0), at_secs: 0.0 },
        has_bg_fade: false,
        bg_fade: kui::ColorFade { from: kgpui::hsla(0.0, 0.0, 0.0, 0.0), to: kgpui::hsla(0.0, 0.0, 0.0, 0.0), at_secs: 0.0 },
        shimmer: kui_text_shimmer::TextShimmer {},
        shimmer_inited: false,
        prev_label: [],
        cur_label: [],
        label_at: -1.0,
        label_width: kui_ui::slide_new(0.0),
        label_sized: false,
    }
}

fn with_size(sp: AiSpark, px_size: f32) -> AiSpark {
    AiSpark { size: max(8.0, px_size), custom_size: true, ..sp }
}

fn with_variant(sp: AiSpark, v: SparkVariant) -> AiSpark {
    let def_sz: f32 = match v {
        Mark => 24.0,
        Pill => 16.0,
        Avatar => 32.0,
    };
    AiSpark {
        variant: v,
        size: if sp.custom_size { sp.size } else { def_sz },
        ..sp
    }
}

fn with_status(sp: AiSpark, st: SparkStatus) -> AiSpark {
    AiSpark {
        status: st,
        auto_play: false,
        motion: motion_new(st, sp.twinkle),
        ..sp
    }
}

fn with_tone(sp: AiSpark, t: SparkTone) -> AiSpark {
    AiSpark { tone: t, ..sp }
}

fn with_color(sp: AiSpark, c: kgpui::Hsla) -> AiSpark {
    AiSpark { has_color: true, color: c, ..sp }
}

fn with_speed(sp: AiSpark, s: f32) -> AiSpark {
    AiSpark { speed: max(0.0, s), ..sp }
}

fn with_twinkle(sp: AiSpark, tw: bool) -> AiSpark {
    AiSpark { twinkle: tw, motion: motion_new(sp.status, tw), ..sp }
}

fn with_paused(sp: AiSpark, p: bool) -> AiSpark {
    AiSpark { paused: p, ..sp }
}

fn with_announce(sp: AiSpark, a: bool) -> AiSpark {
    AiSpark { announce: a, ..sp }
}

fn with_aria_label(sp: AiSpark, lbl: const u8[:]) -> AiSpark {
    AiSpark { aria_override: lbl, ..sp }
}

fn with_label(sp: AiSpark, lbl: const u8[:]) -> AiSpark {
    AiSpark { label_override: lbl, ..sp }
}

fn decorative(sp: AiSpark, dec: bool) -> AiSpark {
    AiSpark { decorative: dec, ..sp }
}

fn set_status(sp: AiSpark&, st: SparkStatus, reduced: bool = false) {
    sp.auto_play = false;
    sp.status = st;
    motion_retarget(sp.motion, st, sp.twinkle, reduced);
}

fn set_auto_play(sp: AiSpark&, on: bool) {
    sp.auto_play = on;
    sp.auto_started = kui_ui::now_secs();
}

fn set_paused(sp: AiSpark&, paused: bool) {
    sp.paused = paused;
    sp.last_secs = kui_ui::now_secs();
}

fn set_visible(sp: AiSpark&, visible: bool) {
    sp.visible = visible;
    sp.last_secs = kui_ui::now_secs();
}

fn set_twinkle(sp: AiSpark&, tw: bool, reduced: bool = false) {
    sp.twinkle = tw;
    motion_retarget(sp.motion, sp.status, tw, reduced);
}

fn set_speed(sp: AiSpark&, s: f32) {
    sp.speed = max(0.0, s);
}

fn is_auto_playing(sp: const AiSpark&) -> bool {
    sp.auto_play
}

fn pill_status_label(ui: const kui_ui::Ui&, st_idx: i64) -> const u8[:] {
    if st_idx == 1 { return kui::tr(ui, "Thinking", "思考中"); }
    if st_idx == 2 { return kui::tr(ui, "Writing", "生成中"); }
    if st_idx == 3 { return kui::tr(ui, "Done", "完成"); }
    if st_idx == 4 { return kui::tr(ui, "Couldn't finish", "未能完成"); }
    kui::tr(ui, "Ready", "就绪")
}

fn status_aria_label(ui: const kui_ui::Ui&, st_idx: i64) -> const u8[:] {
    if st_idx == 1 { return kui::tr(ui, "AI is thinking", "智能助手正在思考"); }
    if st_idx == 2 { return kui::tr(ui, "AI is writing", "智能助手正在生成"); }
    if st_idx == 3 { return kui::tr(ui, "AI finished", "智能助手已完成"); }
    if st_idx == 4 { return kui::tr(ui, "AI couldn't finish", "智能助手未能完成"); }
    kui::tr(ui, "AI ready", "智能助手已就绪")
}

fn state_tab_label(ui: const kui_ui::Ui&, st_idx: i64) -> const u8[:] {
    if st_idx == 1 { return kui::tr(ui, "Thinking", "思考"); }
    if st_idx == 2 { return kui::tr(ui, "Writing", "生成"); }
    if st_idx == 3 { return kui::tr(ui, "Done", "完成"); }
    if st_idx == 4 { return kui::tr(ui, "Error", "失败"); }
    kui::tr(ui, "Idle", "空闲")
}

fn copy_label48(dst: u8[..48]&, s: const u8[:]) {
    dst.resize(0);
    let n = min(s.len, 48);
    var i: i64 = 0;
    while i < n { dst.push(s[i]); i += 1; }
}

fn render(sp: AiSpark&, ui: kui_ui::Ui&) -> kui_ui::El {
    let theme = kui::theme_global();
    let colors = theme.tokens.colors;
    let r = kui::surface_radius();
    let reduced = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();

    // Auto-play 4-state cycle [1600, 2800, 3600, 2000]ms when host hasn't set status
    if sp.auto_play && sp.visible && !sp.paused {
        let cur_i = status_idx(sp.status);
        let dur: f64 = if cur_i == 0 { 1.6 } else if cur_i == 1 { 2.8 } else if cur_i == 2 { 3.6 } else { 2.0 };
        if now - sp.auto_started >= dur {
            let next_st = status_from_idx((cur_i + 1) % 4);
            sp.status = next_st;
            sp.auto_started = now;
            motion_retarget(sp.motion, next_st, sp.twinkle, reduced);
        }
    }

    // Sync motion target if caller mutated sp.status directly
    if sp.motion.status != sp.status || sp.motion.twinkle != sp.twinkle {
        motion_retarget(sp.motion, sp.status, sp.twinkle, reduced);
    }

    // Advance interruptible motion engine
    if sp.last_secs < 0.0 {
        sp.last_secs = now;
    }
    if sp.visible && !sp.paused {
        let dt = max(0.0, now - sp.last_secs);
        sp.last_secs = now;
        if dt > 0.0 && motion_active(sp.motion, reduced) {
            motion_advance(sp.motion, dt, sp.speed, reduced);
        }
    } else {
        sp.last_secs = now;
    }

    let st_idx = status_idx(sp.status);
    let fade_secs: f32 = if reduced { 0.16 } else { 0.32 };

    let base_ink = if sp.has_color {
        sp.color
    } else {
        match sp.tone {
            Accent => colors.accent,
            Foreground => colors.foreground,
            Muted => colors.text_muted,
            Inherit => colors.foreground,
        }
    };
    let target_ink = if st_idx == 4 {
        kui::oklab_mix(colors.text_muted, colors.danger, 0.72)
    } else {
        base_ink
    };

    if !sp.has_ink_fade {
        sp.ink_fade = kui::ColorFade { from: target_ink, to: target_ink, at_secs: now };
        sp.has_ink_fade = true;
    }
    let ink, ink_anim = kui::fade_retarget(sp.ink_fade, target_ink, now, fade_secs);

    let pose, shake = motion_drawing(sp.motion, reduced);
    var needs_raf = sp.visible && !sp.paused && (motion_active(sp.motion, reduced) || ink_anim || sp.auto_play);

    let aria_txt = if sp.aria_override.len > 0 { sp.aria_override } else { status_aria_label(ui, st_idx) };

    var out_el = kui_ui::div(ui);
    match sp.variant {
        Avatar => {
            let side = floor(sp.size * 0.56 + 0.5);
            let mix_amt: f64 = if st_idx == 4 { 0.07 } else { 0.08 };
            let target_bg = kui::oklab_mix(colors.surface, if st_idx == 4 { colors.danger } else { base_ink }, mix_amt);
            if !sp.has_bg_fade {
                sp.bg_fade = kui::ColorFade { from: target_bg, to: target_bg, at_secs: now };
                sp.has_bg_fade = true;
            }
            let bg_tint, bg_anim = kui::fade_retarget(sp.bg_fade, target_bg, now, fade_secs);
            if bg_anim && sp.visible { needs_raf = true; }
            out_el = kui_ui::div(ui)
                .id(sp.id_str)
                .w(sp.size).h(sp.size).flex_none()
                .rounded(r).border_1().border_color(colors.border).bg(bg_tint)
                .flex_row().items_center().justify_center()
                .child(paint_spark_pose(ui, side, pose, sp.motion.angle, shake, sp.motion.time, ink));
        },
        Pill => {
            let side = sp.size;
            let lbl = if sp.label_override.len > 0 { sp.label_override } else { pill_status_label(ui, st_idx) };
            let busy = status_busy(sp.status);

            if sp.cur_label != lbl {
                if sp.cur_label.len > 0 {
                    sp.prev_label = sp.cur_label;
                    sp.label_at = now;
                }
                copy_label48(sp.cur_label, lbl);
            }
            let target_w = max(24.0, kui_ui::measure_text_width(lbl, 13.0, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Regular) + 2.0);
            if !sp.label_sized {
                sp.label_width.reset(target_w);
                sp.label_sized = true;
            } else {
                sp.label_width.duration(target_w, 0.24, reduced);
            }
            let lw, lw_anim = sp.label_width.value(reduced);
            if lw_anim { needs_raf = true; }

            if !sp.shimmer_inited {
                sp.shimmer = kui_text_shimmer::new(lbl, sp.id_str, 1.8, 13.0);
                sp.shimmer.active = busy;
                sp.shimmer_inited = true;
            } else {
                sp.shimmer.text = lbl;
                kui_text_shimmer::set_active(sp.shimmer, busy, reduced);
            }
            sp.shimmer.visible = sp.visible && !sp.paused;

            let trans_age = if sp.label_at >= 0.0 { max(0.0, (now - sp.label_at) as f32) } else { 1.0 };
            let enter_dur: f32 = if reduced { 0.10 } else { 0.16 };
            let enter_u = kui_ui::standard_ease(clamp01(trans_age / enter_dur));
            let exit_u = label_exit_ease(clamp01(trans_age / 0.10));
            if sp.label_at >= 0.0 && trans_age < enter_dur {
                needs_raf = true;
            } else if sp.label_at >= 0.0 && trans_age >= enter_dur {
                sp.label_at = -1.0;
                sp.prev_label.resize(0);
            }

            let cur_lbl_el = if busy && !reduced {
                kui_text_shimmer::render(sp.shimmer, ui)
            } else {
                kui_ui::text_el(ui, lbl).text_size(13.0).line_height(18.0).text_color(colors.text_secondary).whitespace_nowrap()
            };

            var lbl_slot = kui_ui::div(ui)
                .relative()
                .w(max(1.0, lw))
                .h(18.0)
                .flex_none()
                .overflow_hidden()
                .flex_row()
                .items_center();
            if sp.prev_label.len > 0 && trans_age < 0.10 {
                lbl_slot = lbl_slot.child(
                    kui_ui::text_el(ui, sp.prev_label)
                        .absolute().left(0.0).top(0.0)
                        .text_size(13.0).line_height(18.0)
                        .text_color(colors.text_secondary.opacity(1.0 - exit_u))
                        .whitespace_nowrap()
                );
            }
            lbl_slot = lbl_slot.child(
                kui_ui::div(ui)
                    .relative()
                    .top(if reduced { 0.0 } else { 2.0 * (1.0 - enter_u) })
                    .opacity(enter_u)
                    .child(cur_lbl_el)
            );

            out_el = kui_ui::div(ui)
                .id(sp.id_str)
                .h(28.0).pl(7.0).pr(12.0).flex_none()
                .rounded(r).border_1().border_color(colors.border).bg(colors.surface)
                .flex_row().items_center().gap(8.0)
                .child(paint_spark_pose(ui, side, pose, sp.motion.angle, shake, sp.motion.time, ink))
                .child(lbl_slot);
        },
        Mark => {
            out_el = kui_ui::div(ui)
                .id(sp.id_str)
                .w(sp.size).h(sp.size).flex_none()
                .flex_row().items_center().justify_center()
                .child(paint_spark_pose(ui, sp.size, pose, sp.motion.angle, shake, sp.motion.time, ink));
        },
    }

    if needs_raf {
        ui.request_animation_frame();
    }

    if !sp.decorative {
        out_el = out_el
            .role(if sp.announce { kgpui::Role.Status } else { kgpui::Role.Image })
            .aria_label(aria_txt);
    }
    out_el
}

struct DemoSlot {
    inited: bool = false,
    cur_idx: i64 = 0,
    playing: bool = true,
    cycle_start: f64 = 0.0,
    thumb_slide: kui_ui::Slide = kui_ui::Slide {},
    hero: AiSpark = AiSpark {},
    avatar: AiSpark = AiSpark {},
    pill_acc: AiSpark = AiSpark {},
    pill_fg: AiSpark = AiSpark {},
    ladder: AiSpark[6] = [AiSpark {}; 6],
}

var demo_slots: DemoSlot[8] = [DemoSlot {}; 8];

fn init_demo_slot(ds: DemoSlot&) {
    let now = kui_ui::now_secs();
    ds.inited = true;
    ds.cur_idx = 0; // Starts at Idle matching extra_story/spark.rs
    ds.playing = true;
    ds.cycle_start = now;
    ds.thumb_slide = kui_ui::slide_new(0.0);
    ds.hero = new("spark-main").with_size(120.0).with_status(SparkStatus.Idle);
    ds.avatar = new("spark-avatar").with_variant(SparkVariant.Avatar).with_status(SparkStatus.Idle).with_announce(false);
    ds.pill_acc = new("spark-label").with_variant(SparkVariant.Pill).with_status(SparkStatus.Idle).with_announce(false);
    ds.pill_fg = new("spark-foreground").with_variant(SparkVariant.Pill).with_tone(SparkTone.Foreground).with_status(SparkStatus.Idle).with_announce(false);
    let szs: f32[6] = [12.0, 16.0, 20.0, 24.0, 32.0, 48.0];
    let sids: (const u8[:])[6] = ["spark-sz-0", "spark-sz-1", "spark-sz-2", "spark-sz-3", "spark-sz-4", "spark-sz-5"];
    var li: i64 = 0;
    while li < 6 {
        ds.ladder[li] = new(sids[li]).with_size(szs[li]).with_status(SparkStatus.Idle).with_announce(false);
        li += 1;
    }
}

fn apply_demo_status(ds: DemoSlot&, idx: i64, reduced: bool) {
    let st = status_from_idx(idx);
    ds.cur_idx = idx;
    ds.thumb_slide.duration(idx, 0.42, reduced);
    ds.hero.set_status(st, reduced);
    ds.avatar.set_status(st, reduced);
    ds.pill_acc.set_status(st, reduced);
    ds.pill_fg.set_status(st, reduced);
    var li: i64 = 0;
    while li < 6 {
        ds.ladder[li].set_status(st, reduced);
        li += 1;
    }
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let reduced = kui::disabled_motion() || ui.reduced_motion;
    let demo_id = kui_ui::eid_hash("ai_spark_demo");
    let now = kui_ui::now_secs();
    let slot_idx = if ui.preview_slot >= 0 && ui.preview_slot < 8 { ui.preview_slot } else { 0 };
    let ds .= demo_slots[slot_idx];

    if kui_ui::begin_demo(ui, "ai-spark", true) || !ds.inited {
        init_demo_slot(ds);
    }

    // Handle state button clicks & keyboard nav (Left/Up/Right/Down/Home/End/Return/Space)
    var chosen: i64 = -1;
    var si: i64 = 0;
    while si < 5 {
        let sid = kui_ui::eid_index(kui_ui::eid_child(demo_id, "st"), si);
        if ui.was_clicked(sid) {
            chosen = si;
        }
        if ui.is_focused(sid) {
            var ei: i64 = 0;
            while ei < ui.events.len {
                let ev = ui.events[ei];
                if ev.kind == kui_ui::UiEventKind.KeyDown {
                    let k = ui.event_key_name(ev);
                    if k == "Left" || k == "Up" {
                        let nxt = (si + 4) % 5;
                        chosen = nxt;
                        ui.focused_eid = kui_ui::eid_index(kui_ui::eid_child(demo_id, "st"), nxt);
                    } else if k == "Right" || k == "Down" {
                        let nxt = (si + 1) % 5;
                        chosen = nxt;
                        ui.focused_eid = kui_ui::eid_index(kui_ui::eid_child(demo_id, "st"), nxt);
                    } else if k == "Home" {
                        chosen = 0;
                        ui.focused_eid = kui_ui::eid_index(kui_ui::eid_child(demo_id, "st"), 0);
                    } else if k == "End" {
                        chosen = 4;
                        ui.focused_eid = kui_ui::eid_index(kui_ui::eid_child(demo_id, "st"), 4);
                    } else if k == "Return" || k == "Space" {
                        chosen = si;
                    }
                }
                ei += 1;
            }
        }
        si += 1;
    }

    let play_id = kui_ui::eid_child(demo_id, "playthrough");
    let play_clicked = ui.was_clicked(play_id);

    if chosen >= 0 {
        ds.playing = false;
        ds.cycle_start = now;
        apply_demo_status(ds, chosen, reduced);
    } else if play_clicked {
        ds.playing = !ds.playing;
        ds.cycle_start = now;
    } else if ds.playing {
        let delays: f64[5] = [1.8, 2.8, 3.6, 2.2, 0.6];
        let delay = delays[ds.cur_idx];
        if now - ds.cycle_start >= delay {
            let next_i = if ds.cur_idx == 4 { 0 } else { (ds.cur_idx + 1) % 4 };
            ds.cycle_start = now;
            apply_demo_status(ds, next_i, reduced);
        } else {
            ui.request_animation_frame();
        }
    }

    let thumb_pos, thumb_anim = ds.thumb_slide.value(reduced);
    if thumb_anim { ui.request_animation_frame(); }

    let narrow = ui.viewport_w <= 440.0;
    let hero_el = render(ds.hero, ui);

    // Responsive state switcher track (never overflows 320px/390px)
    let avail_track = max(220.0, min(540.0, ui.viewport_w - (if narrow { 48.0 } else { 88.0 })));
    let seg_btn_w = if narrow { max(48.0, floor((avail_track - 8.0) / 5.0)) } else { 76.0 };
    let seg_w = seg_btn_w * 5.0 + 6.0;

    var seg = kui_ui::div(ui)
        .role(kgpui::Role.RadioGroup)
        .aria_label(kui::tr(ui, "Spark state", "状态"))
        .relative().w(seg_w).h(38.0).flex_none()
        .p(3.0).rounded(r).border_1().border_color(p.line).bg(p.panel)
        .flex_row().items_center()
        .child(
            kui_ui::div(ui)
                .absolute().top(3.0).left(3.0 + thumb_pos * seg_btn_w)
                .w(seg_btn_w).h(30.0)
                .rounded(max(4.0, r - 2.0)).bg(p.tray)
        );

    si = 0;
    while si < 5 {
        let sid = kui_ui::eid_index(kui_ui::eid_child(demo_id, "st"), si);
        let on = si == ds.cur_idx;
        let lbl = state_tab_label(ui, si);
        let btn = kui_ui::div(ui)
            .id_u64(sid)
            .role(kgpui::Role.RadioButton)
            .aria_label(lbl)
            .aria_toggled(if on { kgpui::Toggled.True } else { kgpui::Toggled.False })
            .tab_index(if on { 0 } else { -1 })
            .focus_ring(p.focus)
            .cursor_pointer()
            .w(seg_btn_w).h(30.0).flex_none()
            .flex_row().items_center().justify_center()
            .text_size(if narrow { 11.5 } else { 12.5 }).whitespace_nowrap()
            .font_weight(if on { kui_ui::FontWeight.Medium } else { kui_ui::FontWeight.Regular })
            .text_color(if on { p.ink } else { p.secondary })
            .text(lbl);
        seg = seg.child(btn);
        si += 1;
    }

    let play_lbl = if ds.playing { kui::tr(ui, "Pause", "暂停") } else { kui::tr(ui, "Play through", "自动播放") };
    let play_btn = kui_ui::div(ui)
        .id_u64(play_id)
        .role(kgpui::Role.Button)
        .aria_label(play_lbl)
        .tab_index(0)
        .focus_ring(p.focus)
        .cursor_pointer()
        .h(32.0).px_pad(10.0).flex_none()
        .rounded(r)
        .bg(if ui.is_hovered(play_id) { p.hover } else { kgpui::transparent_black() })
        .flex_row().items_center().justify_center()
        .text_size(13.0).font_medium().whitespace_nowrap().text_color(p.secondary)
        .text(play_lbl);

    // Composed variants row
    var variants_row = kui_ui::div(ui)
        .w_full().py_pad(14.0).px_pad(if narrow { 12.0 } else { 24.0 })
        .border_t_1().border_color(p.line)
        .flex_row().flex_wrap().items_center().gap(12.0);
    if narrow {
        variants_row = variants_row.justify_center();
    } else {
        variants_row = variants_row.justify_between();
    }
    variants_row = variants_row
        .child(
            kui_ui::div(ui).flex_row().items_center().gap(8.0)
                .child(render(ds.avatar, ui))
                .child(render(ds.pill_acc, ui))
        )
        .child(render(ds.pill_fg, ui));

    // Optical size ladder (12, 16, 20, 24, 32, 48)
    var ladder = kui_ui::div(ui)
        .w_full().px_pad(if narrow { 12.0 } else { 24.0 }).pt(14.0).pb(16.0)
        .border_t_1().border_color(p.line)
        .flex_row().flex_wrap().items_end().justify_between().gap(8.0);
    let lbls: (const u8[:])[6] = ["12", "16", "20", "24", "32", "48"];
    var li: i64 = 0;
    while li < 6 {
        let mark_box = kui_ui::div(ui)
            .h(48.0).flex_row().items_center().justify_center()
            .child(render(ds.ladder[li], ui));
        let col = kui_ui::div(ui)
            .min_w(32.0).flex_col().items_center().gap(6.0)
            .child(mark_box)
            .child(kui_ui::text_el(ui, lbls[li]).text_size(12.0).line_height(16.0).text_color(p.faint));
        ladder = ladder.child(col);
        li += 1;
    }

    let card = kui_ui::div(ui)
        .w_full().max_w(580.0)
        .rounded(r).border_1().border_color(p.line).bg(p.panel)
        .overflow_hidden()
        .flex_col()
        .child(
            kui_ui::div(ui)
                .w_full().h(if narrow { 200.0 } else { 240.0 })
                .flex_row().items_center().justify_center()
                .child(hero_el)
        )
        .child(
            kui_ui::div(ui)
                .w_full().px_pad(if narrow { 12.0 } else { 16.0 }).pb(18.0)
                .flex_row().flex_wrap().items_center().justify_center().gap(10.0)
                .child(seg)
                .child(play_btn)
        )
        .child(variants_row)
        .child(ladder);

    kui_ui::div(ui)
        .w_full().min_h(520.0).p(if narrow { 12.0 } else { 20.0 })
        .bg(p.stage)
        .flex_row().items_center().justify_center()
        .child(card)
}
