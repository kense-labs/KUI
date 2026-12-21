namespace kui;
import kgpui;
import math;
import std;
import theme;

struct Wheel {
    target: i64, position: kgpui::Slide, omega: f32, width: kgpui::Transition,
}
root struct AnimatedCounter {
    value:      f64, decimals: i64, label: u8[>..<], prefix: u8[>..<], suffix: u8[>..<],
    size:       f32  = 30, line_height: f32 = 1, feather: f32 = 0.16, wheel_seconds: f32 = 0.4,
    accessible: bool = true, visible: bool = true, animate_on_view: bool, revealed: bool,
    started:    bool, wheels: Wheel[>..<],
}
fn wheel_target(previous: i64, digit: i64, upward: bool) -> i64 {
    let delta = digit - previous % 10;
    if upward { return previous + (delta + 10) % 10; }
    previous - (20 - delta) % 10
}
fn raw_counter(value: f64, decimals: i64) -> u8[>..] {
    let d = clamp(decimals, 0, 6);
    let x = if is_finite(value) { abs(value) } else { 0.0 };
    var out: u8[>..] = [];
    format_flt(out, x, d);
    // std rounds ties up. At a true decimal tie x * 2^d is a half
    // integer. Multiplication by 5^d preserves the lower integer's parity
    // because 5^d = 1 mod 4. Correct only ties with an even lower neighbor.
    let y = x * (1 << d);
    if y < 4503599627370496.0 && y - floor(y) == 0.5 && (y as! i64) % 2 == 0 {
        out[out.len - 1] -= 1;
    }
    out
}
fn description(c: AnimatedCounter&) -> u8[>..] {
    var out: u8[>..] = [];
    if !c.accessible { return out; }
    if c.label.len > 0 { out.append(c.label); out.append(": "); }
    out.append(c.prefix);
    if c.value < 0 && is_finite(c.value) { out.append("−"); }
    let raw = raw_counter(c.value, c.decimals);
    let d = clamp(c.decimals, 0, 6);
    let whole = raw.len - (if d > 0 { d + 1 } else { 0 });
    for i in raw.len {
        if i > 0 && i < whole && (whole - i) % 3 == 0 { out.push(','); }
        out.push(raw[i]);
    }
    out.append(c.suffix);
    out
}
fn update_digits(c: AnimatedCounter&, up: bool, now: i64, reduced: bool) {
    if !is_finite(c.value) { c.value = 0; }
    c.decimals = clamp(c.decimals, 0, 6);
    let raw = raw_counter(c.value, c.decimals);
    let count = raw.len - (if c.decimals > 0 { 1 } else { 0 });
    let first = !c.started;
    c.started = true;
    let omega: f32 = 5.236 / max(0.001, c.wheel_seconds);
    while c.wheels.len < count {
        let width = kgpui::Transition { slide: kgpui::Slide { if first { 1 } else { 0 }, 0, now - 2000 }, target: first };
        c.wheels.push(Wheel { 0, kgpui::Slide { .. }, omega, width });
    }
    for i in c.wheels.len {
        var w = c.wheels[i];
        w.width.retarget(i < count, 5.236 / 0.42, now, reduced);
        if i < count {
            let skip = if c.decimals > 0 && i >= c.decimals { 1 } else { 0 };
            let digit: i64 = raw[raw.len - 1 - i - skip] - '0';
            if first {
                w.target = if c.animate_on_view && !c.revealed { 0 } else { digit };
                w.position = kgpui::Slide { w.target, 0, now - 2000 };
            } else {
                if abs(w.target) > 10000 {
                    let shift = (w.target / 10) * 10;
                    w.target -= shift;
                    w.position.from -= shift;
                }
                let target = wheel_target(w.target, digit, up);
                if target != w.target || reduced {
                    let v = w.position.sample(w.target, w.omega, now, reduced);
                    w.position = kgpui::Slide { v.value, v.speed, if reduced { now - 2000 } else { now } };
                    w.target = target;
                    w.omega = omega;
                }
            }
        }
        c.wheels[i] = w;
    }
}
fn set_value(c: AnimatedCounter&, value: f64, now: i64, reduced: bool = false) {
    if !is_finite(value) || value == c.value { return; }
    let up = value > c.value;
    c.value = value;
    if c.animate_on_view && !c.revealed { c.started = false; }
    else { c.update_digits(up, now, reduced); }
}
fn observe_counter(c: AnimatedCounter&, portion: f32, now: i64, reduced: bool) {
    if !c.started { c.update_digits(true, now, reduced); }
    if !c.animate_on_view || c.revealed || !c.visible || portion < 0.6 { return; }
    c.revealed = true;
    let raw = raw_counter(c.value, c.decimals);
    for i in c.wheels.len {
        let skip = if c.decimals > 0 && i >= c.decimals { 1 } else { 0 };
        if i + skip >= raw.len { continue; }
        let delay = min(250, (c.wheels.len - 1 - i) * 35);
        c.wheels[i].target = raw[raw.len - 1 - i - skip] - '0';
        c.wheels[i].position = kgpui::Slide { 0, 0, if reduced { now - 2000 } else { now + delay } };
        c.wheels[i].omega = 5.236 / 0.48;
    }
}

// Advances measured by the host with the same face and em as the scene.
struct CounterMetrics { zero: f32, comma: f32, dot: f32, minus: f32, prefix: f32, suffix: f32, label: f32 }
fn counter_size(c: AnimatedCounter&) -> f32 {
    if is_finite(c.size) { clamp(c.size, 10.0, 96.0) } else { 30.0 }
}
fn paint_counter(c: AnimatedCounter&, scene: kgpui::Scene&, bounds: kgpui::Rect, mask: kgpui::Rect, m: CounterMetrics, t: Theme, now: i64, reduced: bool) -> bool {
    let clip = kgpui::intersection(bounds, mask);
    if clip.w <= 0 || clip.h <= 0 { return false; }
    c.observe_counter((clip.w * clip.h) / (bounds.w * bounds.h), now, reduced);
    let em = c.counter_size();
    let h = em * c.line_height;
    let feather = em * c.feather;
    var x = bounds.x;
    var y = bounds.y;
    if c.label.len > 0 {
        scene.label(clip, kgpui::Rect { x, y, m.label, 16.8 }, t.secondary, c.label, 12);
        y += 24.8;
    }
    if c.prefix.len > 0 { scene.label(clip, kgpui::Rect { x, y, m.prefix, h }, t.foreground, c.prefix, em); x += m.prefix; }
    if c.value < 0 { scene.label(clip, kgpui::Rect { x, y, m.minus, h }, t.foreground, "−", em); x += m.minus; }
    var moving = false;
    for j in c.wheels.len {
        let i = c.wheels.len - j - 1;
        let w = c.wheels[i];
        let width = w.width.transition_sample(5.236 / 0.42, now, reduced);
        moving = moving || width.active;
        let a = clamp(width.value, 0.0, 1.0);
        if a < 0.001 { continue; }
        let v = w.position.sample(w.target, w.omega, now, reduced);
        moving = moving || v.active;
        let first = floor(v.value) as i64;
        let column = kgpui::intersection(clip, kgpui::Rect { x, y - feather, m.zero * a, h + feather * 2 });
        for k in 2 {
            let offset = first + k - v.value;
            let opacity = 1 - abs(offset);
            if opacity < 0.001 { continue; }
            let digit = ((first + k) % 10 + 10) % 10;
            let ink = kgpui::gray(round(t.surface.r + (t.foreground.r - t.surface.r as f32) * opacity * a) as u8);
            scene.label(column, kgpui::Rect { x, y + offset * h, m.zero, h }, ink, "0123456789"[digit..digit + 1], em);
        }
        x += m.zero * a;
        let point = i == c.decimals && i > 0;
        if point || (i > c.decimals && (i - c.decimals) % 3 == 0) {
            let width = if point { m.dot } else { m.comma };
            let ink = kgpui::gray(round(t.surface.r + (t.foreground.r - t.surface.r as f32) * a) as u8);
            let area = kgpui::intersection(clip, kgpui::Rect { x, y - feather, width * a, h + 2 * feather });
            scene.label(area, kgpui::Rect { x, y, width, h }, ink, if point { "." } else { "," }, em);
            x += width * a;
        }
    }
    if c.suffix.len > 0 { scene.label(clip, kgpui::Rect { x, y, m.suffix, h }, t.foreground, c.suffix, em); }
    c.visible && moving
}
