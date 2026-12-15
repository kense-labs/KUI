// MorphLoader — A compact status mark with interruptible, curved stroke transitions.
// Direct pure-K port of upstream KUI `registry/src/components/morph_loader.rs`
// and `apps/story/src/extra_story/loader.rs`.

namespace kui_morph_loader;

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
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;

let MORPH_SECONDS: f64 = 0.46;
let RESULT_SECONDS: f64 = 0.52;
let UPRIGHT_SECONDS: f64 = 0.60;
let STROKE_STAGGER: f64 = 0.035;
let REST_DELTA: f64 = 0.001;
let REST_SPEED: f64 = 0.01;
let TAU64: f64 = 6.283185307179586;

enum LoaderVariant {
    Dots,
    Bars,
    Ring,
    Square,
}

enum LoaderStatus {
    Loading,
    Success,
    Error,
}

struct Stroke {
    cx: f32 = 12.0,
    cy: f32 = 12.0,
    length: f32 = 0.01,
    angle: f32 = 0.0,
    bend: f32 = 0.0,
    width: f32 = 2.5,
    opacity: f32 = 1.0,
}

struct Spring {
    from: f64 = 0.0,
    target: f64 = 0.0,
    velocity: f64 = 0.0,
    started: f64 = 0.0,
    omega: f64 = 1.0,
}

fn spring_new(v: f64) -> Spring {
    Spring { from: v, target: v, velocity: 0.0, started: 0.0, omega: 1.0 }
}

fn spring_sample(sp: Spring, time: f64) -> f64, f64, bool {
    if time < sp.started {
        return sp.from, sp.velocity, true;
    }
    let t = time - sp.started;
    let delta = sp.from - sp.target;
    let k = sp.velocity + sp.omega * delta;
    let decay = exp(-sp.omega * t);
    let offset = (delta + k * t) * decay;
    let speed = (sp.velocity - sp.omega * k * t) * decay;
    let active = abs(offset) >= REST_DELTA || abs(speed) >= REST_SPEED;
    if active {
        return sp.target + offset, speed, true;
    }
    return sp.target, 0.0, false;
}

fn spring_aim(sp: Spring&, value: f64, time: f64, seconds: f64, delay: f64) {
    let pos, vel, _ = spring_sample(sp, time);
    sp.from = pos;
    sp.target = value;
    sp.velocity = vel;
    sp.started = time + delay;
    sp.omega = TAU64 / (1.2 * max(0.001, seconds));
}

fn cubic_eval(t: f64, a: f64, b: f64) -> f64 {
    let omt = 1.0 - t;
    3.0 * omt * omt * t * a + 3.0 * omt * t * t * b + t * t * t
}

fn bezier(progress: f64, x1: f64, y1: f64, x2: f64, y2: f64) -> f64 {
    if progress <= 0.0 { return 0.0; }
    if progress >= 1.0 { return 1.0; }
    var lo: f64 = 0.0;
    var hi: f64 = 1.0;
    var it: i64 = 0;
    while it < 24 {
        let mid = (lo + hi) * 0.5;
        if cubic_eval(mid, x1, x2) < progress {
            lo = mid;
        } else {
            hi = mid;
        }
        it += 1;
    }
    cubic_eval((lo + hi) * 0.5, y1, y2)
}

struct Fade {
    from: f64 = 0.0,
    target: f64 = 0.0,
    started: f64 = 0.0,
    seconds: f64 = 0.0,
}

fn fade_new(v: f64) -> Fade {
    Fade { from: v, target: v, started: 0.0, seconds: 0.0 }
}

fn fade_sample(fd: Fade, time: f64) -> f64, bool {
    if fd.seconds <= 0.0 {
        return fd.target, false;
    }
    let raw = (time - fd.started) / fd.seconds;
    let prog = if raw < 0.0 { 0.0 } else if raw > 1.0 { 1.0 } else { raw };
    let val = fd.from + (fd.target - fd.from) * bezier(prog, 0.22, 1.0, 0.36, 1.0);
    let act = prog < 1.0 && fd.from != fd.target;
    return val, act;
}

fn fade_aim(fd: Fade&, target: f64, time: f64, seconds: f64) {
    let cur, _ = fade_sample(fd, time);
    fd.from = cur;
    fd.target = target;
    fd.started = time;
    fd.seconds = seconds;
}

struct InkFade {
    from_r: f64 = 0.0,
    from_g: f64 = 0.0,
    from_b: f64 = 0.0,
    from_a: f64 = 1.0,
    to_r: f64 = 0.0,
    to_g: f64 = 0.0,
    to_b: f64 = 0.0,
    to_a: f64 = 1.0,
    started: f64 = 0.0,
    seconds: f64 = 0.0,
}

fn ink_fade_new(c: kgpui::Hsla) -> InkFade {
    let rg = kgpui::color_channels(c);
    InkFade {
        from_r: rg.r, from_g: rg.g, from_b: rg.b, from_a: rg.a,
        to_r: rg.r, to_g: rg.g, to_b: rg.b, to_a: rg.a,
        started: 0.0, seconds: 0.0,
    }
}

fn ink_fade_sample(inf: InkFade, time: f64) -> kgpui::Hsla, bool {
    var t: f64 = 1.0;
    var act = false;
    if inf.seconds > 0.0 {
        let raw = (time - inf.started) / inf.seconds;
        let prog = if raw < 0.0 { 0.0 } else if raw > 1.0 { 1.0 } else { raw };
        t = bezier(prog, 0.22, 1.0, 0.36, 1.0);
        let diff = abs(inf.from_r - inf.to_r) + abs(inf.from_g - inf.to_g) + abs(inf.from_b - inf.to_b) + abs(inf.from_a - inf.to_a);
        act = prog < 1.0 && diff > 0.0005;
    }
    let rr = (inf.from_r + (inf.to_r - inf.from_r) * t) as f32;
    let gg = (inf.from_g + (inf.to_g - inf.from_g) * t) as f32;
    let bb = (inf.from_b + (inf.to_b - inf.from_b) * t) as f32;
    let aa = (inf.from_a + (inf.to_a - inf.from_a) * t) as f32;
    let col = kgpui::QuadColor { r: rr, g: gg, b: bb, a: aa }.to_hsla();
    return col, act;
}

fn ink_fade_aim(inf: InkFade&, target: kgpui::Hsla, time: f64, seconds: f64) {
    let rg_to = kgpui::color_channels(target);
    if abs(inf.to_r - rg_to.r) < 0.0005
        && abs(inf.to_g - rg_to.g) < 0.0005
        && abs(inf.to_b - rg_to.b) < 0.0005
        && abs(inf.to_a - rg_to.a) < 0.0005
    {
        return;
    }
    let cur, _ = ink_fade_sample(inf, time);
    let rg_cur = kgpui::color_channels(cur);
    inf.from_r = rg_cur.r;
    inf.from_g = rg_cur.g;
    inf.from_b = rg_cur.b;
    inf.from_a = rg_cur.a;
    inf.to_r = rg_to.r;
    inf.to_g = rg_to.g;
    inf.to_b = rg_to.b;
    inf.to_a = rg_to.a;
    inf.started = time;
    inf.seconds = seconds;
}

fn make_line(ax: f32, ay: f32, bx: f32, by: f32, w: f32) -> Stroke {
    let dx = bx - ax;
    let dy = by - ay;
    let len = sqrt(dx * dx + dy * dy);
    let ang = atan2(dy, dx) * 57.2957795;
    Stroke {
        cx: (ax + bx) * 0.5,
        cy: (ay + by) * 0.5,
        length: len,
        angle: ang,
        bend: 0.0,
        width: w,
        opacity: 1.0,
    }
}

fn target_strokes(variant: LoaderVariant, status: LoaderStatus, w: f32) -> Stroke[4] {
    match status {
        Success => {
            return [
                make_line(5.0, 12.5, 7.6, 15.1, w),
                make_line(7.6, 15.1, 10.2, 17.7, w),
                make_line(10.2, 17.7, 14.6, 12.6, w),
                make_line(14.6, 12.6, 19.0, 7.5, w),
            ];
        },
        Error => {
            return [
                make_line(6.5, 6.5, 12.0, 12.0, w),
                make_line(12.0, 12.0, 17.5, 17.5, w),
                make_line(17.5, 6.5, 12.0, 12.0, w),
                make_line(12.0, 12.0, 6.5, 17.5, w),
            ];
        },
        Loading => {
            match variant {
                Dots => {
                    return [
                        Stroke { cx: 5.0, cy: 12.0, length: 0.01, angle: 0.0, bend: 0.0, width: 4.0, opacity: 1.0 },
                        Stroke { cx: 12.0, cy: 12.0, length: 0.01, angle: 0.0, bend: 0.0, width: 4.0, opacity: 1.0 },
                        Stroke { cx: 19.0, cy: 12.0, length: 0.01, angle: 0.0, bend: 0.0, width: 4.0, opacity: 1.0 },
                        Stroke { cx: 12.0, cy: 12.0, length: 0.01, angle: 0.0, bend: 0.0, width: 0.0, opacity: 0.0 },
                    ];
                },
                Bars => {
                    return [
                        make_line(4.5, 6.0, 4.5, 18.0, 3.0),
                        make_line(9.5, 6.0, 9.5, 18.0, 3.0),
                        make_line(14.5, 6.0, 14.5, 18.0, 3.0),
                        make_line(19.5, 6.0, 19.5, 18.0, 3.0),
                    ];
                },
                Ring => {
                    let c32: f32 = cos(32.0 * 0.017453292) as f32;
                    let s32: f32 = sin(32.0 * 0.017453292) as f32;
                    let cr: f32 = 8.5 * c32;
                    let arc_len: f32 = 17.0 * s32;
                    let b: f32 = 1.0 / 8.5;
                    let angs: f32[4] = [0.0, 90.0, 180.0, 270.0];
                    var out: Stroke[4] = [Stroke {}, Stroke {}, Stroke {}, Stroke {}];
                    var i: i64 = 0;
                    while i < 4 {
                        let dir: f32 = (angs[i] - 90.0) * 0.017453292;
                        out[i] = Stroke {
                            cx: 12.0 + cr * cos(dir),
                            cy: 12.0 + cr * sin(dir),
                            length: arc_len,
                            angle: angs[i],
                            bend: b,
                            width: w,
                            opacity: 1.0,
                        };
                        i += 1;
                    }
                    return out;
                },
                Square => {
                    return [
                        make_line(5.0, 5.0, 19.0, 5.0, w),
                        make_line(19.0, 5.0, 19.0, 19.0, w),
                        make_line(19.0, 19.0, 5.0, 19.0, w),
                        make_line(5.0, 19.0, 5.0, 5.0, w),
                    ];
                },
            }
        },
    }
}

fn stroke_field(s: Stroke, f: i64) -> f64 {
    if f == 0 { return s.cx as f64; }
    if f == 1 { return s.cy as f64; }
    if f == 2 { return s.length as f64; }
    if f == 3 { return s.angle as f64; }
    if f == 4 { return s.bend as f64; }
    if f == 5 { return s.width as f64; }
    s.opacity
}

fn smooth_step64(v: f64) -> f64 {
    let t = if v < 0.0 { 0.0 } else if v > 1.0 { 1.0 } else { v };
    t * t * (3.0 - 2.0 * t)
}

fn square_turn64(t: f64) -> f64 {
    let turns = t / 0.9;
    let fl = floor(turns);
    let fr = turns - fl;
    (fl + smooth_step64(min(1.0, fr / 0.8))) * 90.0
}

fn upright(angle: f64) -> f64 {
    360.0 * ceil((angle - 1.0) / 360.0)
}

struct LoaderMotion {
    fields: Spring[28] = [
        Spring {}, Spring {}, Spring {}, Spring {}, Spring {}, Spring {}, Spring {},
        Spring {}, Spring {}, Spring {}, Spring {}, Spring {}, Spring {}, Spring {},
        Spring {}, Spring {}, Spring {}, Spring {}, Spring {}, Spring {}, Spring {},
        Spring {}, Spring {}, Spring {}, Spring {}, Spring {}, Spring {}, Spring {},
    ],
    rotation: Spring = Spring {},
    loop_mix: Fade = Fade {},
    time: f64 = 0.0,
    loop_time: f64 = 0.0,
    pop_started: f64 = -1.0,
    variant: LoaderVariant = LoaderVariant.Dots,
    status: LoaderStatus = LoaderStatus.Loading,
    width: f32 = 2.5,
    last_wall: f64 = -1.0,
    ink: InkFade = InkFade {},
    ink_init: bool = false,
}

struct Drawing {
    strokes: Stroke[4] = [Stroke {}, Stroke {}, Stroke {}, Stroke {}],
    rotation: f64 = 0.0,
    scale: f64 = 1.0,
    active: bool = false,
}

fn motion_new(variant: LoaderVariant, status: LoaderStatus, width: f32) -> LoaderMotion {
    var m = LoaderMotion {
        rotation: spring_new(0.0),
        loop_mix: fade_new(if status == LoaderStatus.Loading { 1.0 } else { 0.0 }),
        time: 0.0,
        loop_time: 0.0,
        pop_started: -1.0,
        variant: variant,
        status: status,
        width: width,
        last_wall: -1.0,
        ink: InkFade {},
        ink_init: false,
    };
    let ts = target_strokes(variant, status, width);
    var i: i64 = 0;
    while i < 4 {
        var f: i64 = 0;
        while f < 7 {
            m.fields[i * 7 + f] = spring_new(stroke_field(ts[i], f));
            f += 1;
        }
        i += 1;
    }
    m
}

fn motion_snap(m: LoaderMotion&) {
    let ts = target_strokes(m.variant, m.status, m.width);
    var i: i64 = 0;
    while i < 4 {
        var f: i64 = 0;
        while f < 7 {
            m.fields[i * 7 + f] = spring_new(stroke_field(ts[i], f));
            f += 1;
        }
        i += 1;
    }
    m.rotation = spring_new(0.0);
    m.loop_mix = fade_new(if m.status == LoaderStatus.Loading { 1.0 } else { 0.0 });
    m.pop_started = -1.0;
}

fn motion_retarget(m: LoaderMotion&, variant: LoaderVariant, status: LoaderStatus) {
    m.variant = variant;
    m.status = status;
    let is_result = status != LoaderStatus.Loading;
    let ts = target_strokes(variant, status, m.width);
    let dur = if is_result { RESULT_SECONDS } else { MORPH_SECONDS };
    var i: i64 = 0;
    while i < 4 {
        let delay = if is_result { STROKE_STAGGER * i } else { 0.0 };
        var f: i64 = 0;
        while f < 7 {
            var val = stroke_field(ts[i], f);
            if f == 3 {
                let cur_a, _, _ = spring_sample(m.fields[i * 7 + 3], m.time);
                let cur_b, _, _ = spring_sample(m.fields[i * 7 + 4], m.time);
                let period: f64 = if ts[i].bend == 0.0 && abs(cur_b) < 0.004 { 180.0 } else { 360.0 };
                val += floor(((cur_a - val) / period) + 0.5) * period;
            }
            spring_aim(m.fields[i * 7 + f], val, m.time, dur, delay);
            f += 1;
        }
        i += 1;
    }
    fade_aim(m.loop_mix, if is_result { 0.0 } else { 1.0 }, m.time, if is_result { 0.18 } else { 0.24 });
    if is_result {
        let cur_rot, _, _ = spring_sample(m.rotation, m.time);
        spring_aim(m.rotation, upright(cur_rot), m.time, UPRIGHT_SECONDS, 0.0);
        m.pop_started = m.time;
    } else {
        m.pop_started = -1.0;
    }
}

fn motion_advance(m: LoaderMotion&, seconds: f64) {
    m.time += seconds;
    let running = m.status == LoaderStatus.Loading;
    let mix, _ = fade_sample(m.loop_mix, m.time);
    if !running && mix < 0.001 { return; }
    let delta = min(0.064, max(0.0, seconds));
    let previous = m.loop_time;
    m.loop_time += delta * (if running { 1.0 } else { mix });
    if running {
        let cur_r, _, turning = spring_sample(m.rotation, m.time);
        match m.variant {
            Ring => {
                m.rotation = spring_new(cur_r + 330.0 * delta * mix);
            },
            Square => {
                m.rotation = spring_new(cur_r + (square_turn64(m.loop_time) - square_turn64(previous)) * mix);
            },
            _ => {
                let rem = cur_r - floor(cur_r / 360.0) * 360.0;
                if rem > 0.01 && !turning {
                    spring_aim(m.rotation, upright(cur_r), m.time, UPRIGHT_SECONDS, 0.0);
                }
            },
        }
    }
}

fn motion_drawing(m: const LoaderMotion&, reduced: bool) -> Drawing {
    if reduced {
        return Drawing {
            strokes: target_strokes(m.variant, m.status, m.width),
            rotation: 0.0,
            scale: 1.0,
            active: false,
        };
    }
    var active = m.status == LoaderStatus.Loading;
    var out: Stroke[4] = [Stroke {}, Stroke {}, Stroke {}, Stroke {}];
    let mix, fading = fade_sample(m.loop_mix, m.time);
    if fading { active = true; }
    let pi64: f64 = 3.141592653589793;

    var i: i64 = 0;
    while i < 4 {
        let v0, _, a0 = spring_sample(m.fields[i * 7 + 0], m.time);
        let v1, _, a1 = spring_sample(m.fields[i * 7 + 1], m.time);
        let v2, _, a2 = spring_sample(m.fields[i * 7 + 2], m.time);
        let v3, _, a3 = spring_sample(m.fields[i * 7 + 3], m.time);
        let v4, _, a4 = spring_sample(m.fields[i * 7 + 4], m.time);
        let v5, _, a5 = spring_sample(m.fields[i * 7 + 5], m.time);
        let v6, _, a6 = spring_sample(m.fields[i * 7 + 6], m.time);
        if a0 || a1 || a2 || a3 || a4 || a5 || a6 { active = true; }

        var cy_v = v1;
        var len_v = v2;
        var wid_v = v5;

        if m.status == LoaderStatus.Loading {
            match m.variant {
                Dots => {
                    if i < 3 {
                        let wv = max(0.0, sin((m.loop_time / 0.9) * TAU64 - 0.8 * i));
                        cy_v -= 3.2 * wv * mix;
                        wid_v += 0.6 * wv * mix;
                    }
                },
                Bars => {
                    let wv = 0.5 + 0.5 * sin((m.loop_time / 0.95) * TAU64 - 0.7 * i);
                    len_v -= 7.5 * (1.0 - wv) * mix;
                },
                Ring => {
                    let wv = sin(m.loop_time * TAU64 / 1.4);
                    len_v -= 3.2 * (0.5 + 0.5 * wv) * mix;
                },
                Square => {
                    let fr = (m.loop_time / 0.9) - floor(m.loop_time / 0.9);
                    let wv = sin(smooth_step64(min(1.0, fr / 0.8)) * pi64);
                    len_v -= 8.0 * wv * mix;
                },
            }
        }
        out[i] = Stroke {
            cx: v0 as f32,
            cy: cy_v as f32,
            length: len_v as f32,
            angle: v3 as f32,
            bend: v4 as f32,
            width: wid_v as f32,
            opacity: v6 as f32,
        };
        i += 1;
    }

    let rot, _, turning = spring_sample(m.rotation, m.time);
    if turning { active = true; }

    var sc: f64 = 1.0;
    if m.pop_started >= 0.0 {
        let phase = (m.time - m.pop_started) / 0.42;
        if phase < 1.0 { active = true; }
        if phase < 0.35 {
            let p0 = if phase < 0.0 { 0.0 } else { phase / 0.35 };
            sc = 1.0 + 0.14 * bezier(p0, 0.0, 0.0, 0.58, 1.0);
        } else {
            let p1 = min(1.0, (phase - 0.35) / 0.65);
            sc = 1.14 - 0.14 * bezier(p1, 0.42, 0.0, 0.58, 1.0);
        }
    }

    Drawing { strokes: out, rotation: rot, scale: sc, active: active }
}

// Persistent per-eid motion store
var g_motions: dictionary<u64, LoaderMotion> = dictionary<u64, LoaderMotion> {};

fn variant_from_int(v: i64) -> LoaderVariant {
    if v == 1 { return LoaderVariant.Bars; }
    if v == 2 { return LoaderVariant.Ring; }
    if v == 3 { return LoaderVariant.Square; }
    LoaderVariant.Dots
}

fn status_from_int(s: i64) -> LoaderStatus {
    if s == 1 { return LoaderStatus.Success; }
    if s == 2 { return LoaderStatus.Error; }
    LoaderStatus.Loading
}

fn paint_morph_canvas(
    ui: kui_ui::Ui&,
    side: f32,
    strokes: Stroke[4],
    rotation_deg: f32,
    scale: f32,
    ink: kgpui::Hsla,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let unit = side / 24.0;
    let r_rad = rotation_deg * 0.017453292;
    let r_sin = sin(r_rad);
    let r_cos = cos(r_rad);

    var i: i64 = 0;
    while i < 4 {
        let st = strokes[i];
        let col = ink.opacity(kui_ui::clamp01(st.opacity));
        let w = max(0.0, st.width) * unit * scale;
        if w <= 0.01 || col.a <= 0.005 { i += 1; continue; }

        let half = max(0.01, st.length) * 0.5;
        let s_rad = st.angle * 0.017453292;
        let s_sin = sin(s_rad);
        let s_cos = cos(s_rad);

        let fx0 = (st.cx - s_cos * half - 12.0) * scale;
        let fy0 = (st.cy - s_sin * half - 12.0) * scale;
        let tx0 = (st.cx + s_cos * half - 12.0) * scale;
        let ty0 = (st.cy + s_sin * half - 12.0) * scale;

        let p_from = kgpui::Point { x: (12.0 + fx0 * r_cos - fy0 * r_sin) * unit, y: (12.0 + fx0 * r_sin + fy0 * r_cos) * unit };
        let p_to = kgpui::Point { x: (12.0 + tx0 * r_cos - ty0 * r_sin) * unit, y: (12.0 + tx0 * r_sin + ty0 * r_cos) * unit };

        pb.reset();
        pb.move_to(p_from);
        if abs(st.bend) >= 0.004 && st.length > 0.2 {
            // Exact outward convex circular arc matching curvature bend = 1/R
            let rad = 1.0 / abs(st.bend);
            let chord = st.length;
            let dist_c = sqrt(max(0.0, rad * rad - half * half));
            let sign_b: f32 = if st.bend > 0.0 { 1.0 } else { -1.0 };
            // Outward normal: (s_sin * sign_b, -s_cos * sign_b) bends outward away from (12, 12)
            let nx = s_sin * sign_b;
            let ny = -s_cos * sign_b;
            let segs: i64 = 12;
            var k: i64 = 1;
            while k <= segs {
                let u: f32 = (k as f32) / segs;
                let s_off = (u - 0.5) * chord;
                let h_off = max(0.0, sqrt(max(0.0, rad * rad - s_off * s_off)) - dist_c);
                let gx = (st.cx + s_cos * s_off + nx * h_off - 12.0) * scale;
                let gy = (st.cy + s_sin * s_off + ny * h_off - 12.0) * scale;
                pb.line_to(kgpui::Point {
                    x: (12.0 + gx * r_cos - gy * r_sin) * unit,
                    y: (12.0 + gx * r_sin + gy * r_cos) * unit,
                });
                k += 1;
            }
        } else {
            pb.line_to(p_to);
        }
        pb.stroke_into(dl, w, col, false);

        // Rounded endcaps
        let cap_r = w * 0.5;
        pb.reset();
        pb.add_circle(p_from.x, p_from.y, cap_r, 12);
        pb.fill_into(dl, col);
        pb.reset();
        pb.add_circle(p_to.x, p_to.y, cap_r, 12);
        pb.fill_into(dl, col);
        i += 1;
    }

    kui_ui::canvas_el(ui, side, side, dl.vertices)
}

struct MorphLoader {
    id: u8[..64],
    size: f32 = 24.0,
    stroke_width: f32 = 2.5,
    tone: bool = true,
    decorative: bool = false,
    visible: bool = true,
    has_base_color: bool = false,
    base_color: kgpui::Hsla = kgpui::Hsla { .. },
    variant: LoaderVariant = LoaderVariant.Dots,
    status: LoaderStatus = LoaderStatus.Loading,
    label_loading: const u8[:] = "",
    label_success: const u8[:] = "",
    label_error: const u8[:] = "",
}

fn new(id: const u8[:], size: f32 = 24.0, variant: LoaderVariant = LoaderVariant.Dots, status: LoaderStatus = LoaderStatus.Loading) -> MorphLoader {
    var mid: u8[..64] = [];
    mid.append(id);
    MorphLoader {
        id: mid,
        size: if size != size || size <= 0.0 { 24.0 } else { max(8.0, size) },
        stroke_width: 2.5,
        tone: true,
        decorative: false,
        visible: true,
        has_base_color: false,
        base_color: kgpui::Hsla { .. },
        variant: variant,
        status: status,
        label_loading: "",
        label_success: "",
        label_error: "",
    }
}

fn set_status(ml: MorphLoader&, next: LoaderStatus) {
    ml.status = next;
}

fn set_variant(ml: MorphLoader&, next: LoaderVariant) {
    ml.variant = next;
}

fn with_tone(ml: MorphLoader, tone: bool) -> MorphLoader {
    var out = ml;
    out.tone = tone;
    out
}

fn with_decorative(ml: MorphLoader, dec: bool) -> MorphLoader {
    var out = ml;
    out.decorative = dec;
    out
}

fn with_base_color(ml: MorphLoader, col: kgpui::Hsla) -> MorphLoader {
    var out = ml;
    out.has_base_color = true;
    out.base_color = col;
    out
}

fn render(ml: const MorphLoader&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let reduced = kui::disabled_motion() || ui.reduced_motion;
    let eid = kui_ui::eid_hash(ml.id);
    let now = kui_ui::now_secs();

    let base_ink = if ml.has_base_color { ml.base_color } else { p.ink };
    let target_ink = if !ml.tone {
        base_ink
    } else {
        match ml.status {
            Loading => base_ink,
            Success => p.success,
            Error => p.danger,
        }
    };

    var draw_res = Drawing {};
    var cur_ink = target_ink;
    var needs_raf = false;

    {
        var m0 = motion_new(ml.variant, ml.status, ml.stroke_width);
        m0.last_wall = now;
        m0.ink = ink_fade_new(target_ink);
        m0.ink_init = true;
        let m .= g_motions.get_or_insert(eid, m0);
        if m.last_wall < 0.0 { m.last_wall = now; }
        let dt = max(0.0, now - m.last_wall);
        m.last_wall = now;

        if !reduced && ml.visible {
            motion_advance(m, dt);
        }

        if m.status != ml.status || m.variant != ml.variant || abs(m.width - ml.stroke_width) > 0.01 {
            m.width = ml.stroke_width;
            if reduced {
                m.variant = ml.variant;
                m.status = ml.status;
                motion_snap(m);
            } else if m.status == ml.status && m.status != LoaderStatus.Loading {
                // Changing variant while in result state stores variant without interrupting result!
                m.variant = ml.variant;
            } else {
                motion_retarget(m, ml.variant, ml.status);
            }
        }

        if !m.ink_init {
            m.ink = ink_fade_new(target_ink);
            m.ink_init = true;
        } else {
            ink_fade_aim(m.ink, target_ink, m.time, if reduced { 0.12 } else { 0.24 });
        }

        draw_res = motion_drawing(m, reduced);
        let ik, ik_act = ink_fade_sample(m.ink, m.time);
        cur_ink = ik;
        if (draw_res.active || ik_act) && ml.visible && !reduced {
            needs_raf = true;
        } else if ik_act && ml.visible && reduced {
            needs_raf = true;
        }
    }

    if needs_raf {
        ui.request_animation_frame();
    }

    let status_lbl: const u8[:] = match ml.status {
        Loading => if ml.label_loading.len > 0 { ml.label_loading } else { kui::tr(ui, "Loading", "加载中") },
        Success => if ml.label_success.len > 0 { ml.label_success } else { kui::tr(ui, "Done", "已完成") },
        Error => if ml.label_error.len > 0 { ml.label_error } else { kui::tr(ui, "Failed", "失败") },
    };

    var el = kui_ui::div(ui)
        .id(ml.id)
        .flex_none()
        .size(ml.size)
        .child(paint_morph_canvas(ui, ml.size, draw_res.strokes, draw_res.rotation as f32, draw_res.scale as f32, cur_ink));

    if !ml.decorative {
        el = el.role(kgpui::Role.Status).aria_label(status_lbl);
    }
    el
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r_surf = kui::surface_radius();
    let reduced = kui::disabled_motion() || ui.reduced_motion;
    let state_eid = kui_ui::eid_hash("morph-loader-demo-state");
    let pill_eid = kui_ui::eid_hash("morph-loader-demo-pill");

    let sh_ids: (const u8[:])[4] = ["loader-dots", "loader-bars", "loader-ring", "loader-square"];
    let sh_en: (const u8[:])[4] = ["Dots", "Bars", "Ring", "Square"];
    let sh_zh: (const u8[:])[4] = ["圆点", "竖条", "圆环", "方形"];
    let suc_eid = kui_ui::eid_hash("loader-success");
    let fail_eid = kui_ui::eid_hash("loader-fail");

    let key_act = ui.key_pressed_named("Return") || ui.key_pressed_named("Space");
    var sel_var: i64 = 0;
    var cur_stat: i64 = 0;
    var pending_focus_eid: u64 = 0;

    {
        let st .= ui.state_of(state_eid);
        if !st.initialized {
            st.initialized = true;
            st.int_val = 0;
            st.float_val = 0.0;
        }
        sel_var = st.int_val;
        cur_stat = (st.float_val + 0.5) as i64;

        // Shape option clicks + roving radio keyboard navigation
        var focused_sh: i64 = -1;
        var i: i64 = 0;
        while i < 4 {
            let seid = kui_ui::eid_hash(sh_ids[i]);
            if ui.is_focused(seid) { focused_sh = i; }
            if ui.was_clicked(seid) || (key_act && ui.is_focused(seid)) {
                sel_var = i;
                cur_stat = 0;
                st.clock.stop();
            }
            i += 1;
        }
        if focused_sh >= 0 {
            var next_v: i64 = -1;
            if ui.key_pressed_named("Right") || ui.key_pressed_named("Down") { next_v = (focused_sh + 1) % 4; }
            else if ui.key_pressed_named("Left") || ui.key_pressed_named("Up") { next_v = (focused_sh + 3) % 4; }
            else if ui.key_pressed_named("Home") { next_v = 0; }
            else if ui.key_pressed_named("End") { next_v = 3; }
            if next_v >= 0 {
                sel_var = next_v;
                cur_stat = 0;
                st.clock.stop();
                pending_focus_eid = kui_ui::eid_hash(sh_ids[next_v]);
            }
        }

        if cur_stat == 0 {
            if ui.was_clicked(suc_eid) || (key_act && ui.is_focused(suc_eid)) {
                cur_stat = 1;
                st.clock.restart(false);
            } else if ui.was_clicked(fail_eid) || (key_act && ui.is_focused(fail_eid)) {
                cur_stat = 2;
                st.clock.restart(false);
            }
        } else {
            let age = st.clock.age(false);
            if age >= 1.7 {
                cur_stat = 0;
                st.clock.stop();
            } else {
                // Always schedule frames until 1.7s auto-reset fires, even under reduced motion!
                ui.request_animation_frame();
            }
        }
        st.int_val = sel_var;
        st.float_val = cur_stat;
    }

    if pending_focus_eid != 0 {
        ui.set_focus(pending_focus_eid, true);
    }

    let accent = kui::theme_global().tokens.colors.accent;
    let loader = new("morph-loader", 72.0, variant_from_int(sel_var), status_from_int(cur_stat))
        .with_base_color(accent);
    let loader_el = render(loader, ui);

    // Narrow-width adaptation (vw <= 420) + gliding p.tray capsule (0.42s)
    let narrow = ui.viewport_w <= 420.0;
    let opt_pad: f32 = if narrow { 10.0 } else { 12.0 };
    let opt_min_w: f32 = if narrow { 0.0 } else { 60.0 };
    var opt_xs: f32[4] = [0.0, 0.0, 0.0, 0.0];
    var opt_ws: f32[4] = [0.0, 0.0, 0.0, 0.0];
    var cur_x: f32 = 2.0;
    var oi: i64 = 0;
    while oi < 4 {
        let lbl = kui::tr(ui, sh_en[oi], sh_zh[oi]);
        let ow = max(opt_min_w, kui_ui::measure_text_width(lbl, 14.0) + opt_pad * 2.0);
        opt_xs[oi] = cur_x;
        opt_ws[oi] = ow;
        cur_x += ow;
        oi += 1;
    }

    var cap_x = opt_xs[sel_var];
    var cap_w = opt_ws[sel_var];
    {
        let ps .= ui.state_of(pill_eid);
        if !ps.initialized {
            ps.initialized = true;
            ps.primary_slide = kui_ui::slide_new(cap_x);
            ps.secondary_slide = kui_ui::slide_new(cap_w);
        }
        ps.primary_slide.duration(cap_x, 0.42, reduced);
        ps.secondary_slide.duration(cap_w, 0.42, reduced);
        let px_v, px_a = ps.primary_slide.value(reduced);
        let pw_v, pw_a = ps.secondary_slide.value(reduced);
        cap_x = px_v;
        cap_w = pw_v;
        if px_a || pw_a { ui.request_animation_frame(); }
    }

    var shapes = kui_ui::div(ui)
        .role(kgpui::Role.RadioGroup)
        .aria_label(kui::tr(ui, "Loader shape", "加载形态"))
        .relative()
        .flex_none()
        .h(36.0)
        .p(2.0)
        .rounded(r_surf)
        .border_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(cap_x)
                .top(2.0)
                .w(cap_w)
                .h(30.0)
                .rounded(r_surf)
                .bg(p.tray)
        );

    oi = 0;
    while oi < 4 {
        let seid = kui_ui::eid_hash(sh_ids[oi]);
        let is_sel = sel_var == oi;
        let lbl = kui::tr(ui, sh_en[oi], sh_zh[oi]);
        shapes = shapes.child(
            kui_ui::div(ui)
                .id(sh_ids[oi])
                .role(kgpui::Role.RadioButton)
                .aria_label(lbl)
                .aria_toggled(if is_sel { kgpui::Toggled.True } else { kgpui::Toggled.False })
                .tab_index(if is_sel { 0 } else { -1 })
                .focus_ring(p.focus)
                .flex_none()
                .w(opt_ws[oi])
                .h(30.0)
                .rounded(r_surf)
                .bg(if !is_sel && ui.is_hovered(seid) { p.hover } else { kgpui::transparent_black() })
                .cursor_pointer()
                .flex_row()
                .items_center()
                .justify_center()
                .child(
                    kui_ui::text_el(ui, lbl)
                        .text_size(14.0)
                        .text_color(if is_sel { p.ink } else { p.secondary })
                        .whitespace_nowrap()
                )
        );
        oi += 1;
    }

    let enabled = cur_stat == 0;
    let suc_lbl = kui::tr(ui, "Succeed", "成功");
    let fail_lbl = kui::tr(ui, "Fail", "失败");

    var suc_btn = kui_ui::div(ui)
        .id_u64(suc_eid)
        .role(kgpui::Role.Button)
        .aria_label(suc_lbl)
        .disabled(!enabled)
        .tab_index(if enabled { 0 } else { -1 })
        .focus_ring(p.focus)
        .flex_none()
        .h(36.0)
        .px_pad(14.0)
        .rounded(r_surf)
        .border_1()
        .border_color(p.line)
        .bg(if enabled && ui.is_hovered(suc_eid) { p.hover } else { kgpui::transparent_black() })
        .opacity(if enabled { 1.0 } else { 0.45 })
        .flex_row()
        .items_center()
        .child(kui_ui::text_el(ui, suc_lbl).text_size(14.0).text_color(p.ink).whitespace_nowrap());
    if enabled { suc_btn = suc_btn.cursor_pointer(); }

    var fail_btn = kui_ui::div(ui)
        .id_u64(fail_eid)
        .role(kgpui::Role.Button)
        .aria_label(fail_lbl)
        .disabled(!enabled)
        .tab_index(if enabled { 0 } else { -1 })
        .focus_ring(p.focus)
        .flex_none()
        .h(36.0)
        .px_pad(14.0)
        .rounded(r_surf)
        .border_1()
        .border_color(p.line)
        .bg(if enabled && ui.is_hovered(fail_eid) { p.hover } else { kgpui::transparent_black() })
        .opacity(if enabled { 1.0 } else { 0.45 })
        .flex_row()
        .items_center()
        .child(kui_ui::text_el(ui, fail_lbl).text_size(14.0).text_color(p.ink).whitespace_nowrap());
    if enabled { fail_btn = fail_btn.cursor_pointer(); }

    let actions = kui_ui::div(ui)
        .flex_none()
        .flex_row()
        .items_center()
        .gap(8.0)
        .child(suc_btn)
        .child(fail_btn);

    kui_ui::div(ui)
        .w_full()
        .min_h(520.0)
        .p(20.0)
        .bg(p.stage)
        .flex_col()
        .items_center()
        .justify_center()
        .gap(20.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .max_w(480.0)
                .h(220.0)
                .flex_row()
                .items_center()
                .justify_center()
                .child(loader_el)
        )
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .flex_wrap()
                .items_center()
                .justify_center()
                .gap(10.0)
                .child(shapes)
                .child(actions)
        )
}
