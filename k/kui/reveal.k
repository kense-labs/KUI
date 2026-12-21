namespace kui;
import kgpui;
import theme;
import math;
import std;

enum RevealStatus { Queued, Generating, Done, Error }
root struct ImageReveal {
    cached_w:       i64, cached_h: i64, cached_progress: f32 = -1,
    cached_surface: kgpui::Color, cached_tray: kgpui::Color,
    label:          u8[>..<], message: u8[>..<], source: u8[>..<], pixels: u8[>..<],
    status:         RevealStatus = RevealStatus.Queued, run: u64, aspect: f32 = 1, steps: u32,
    width:          i64, height: i64, slide: kgpui::Slide, target: f32, version: i64,
}
fn init_reveal(s: ImageReveal&, label: const u8[:], aspect: f32, steps: u32 = 0) {
    s.label.clear();
    s.label.append(label);
    s.aspect = if is_finite(aspect) { clamp(aspect, 0.2, 5.0) } else { 1.0 };
    s.steps = steps;
    s.begin_reveal(0);
}
fn begin_reveal(s: ImageReveal&, run: u64) {
    s.run = run;
    s.cached_progress = -1;
    s.status = RevealStatus.Queued;
    s.slide = kgpui::Slide { .. };
    s.target = 0;
    s.source.clear();
    s.message.clear();
}
fn accepts_reveal(current: u64, run: u64, status: RevealStatus) -> bool {
    if current != run { return false; }
    match status { Queued => true, Generating => true, _ => false }
}
fn set_preview(s: ImageReveal&, run: u64, rgba: const u8[:], width: i64, height: i64) -> bool {
    if !accepts_reveal(s.run, run, s.status) || width <= 0 || height <= 0 || width > rgba.len / 4 / height || rgba.len != width * height * 4 { return false; }
    s.cached_progress = -1;
    s.width = width;
    s.height = height;
    s.source.clear();
    s.source.append(rgba);
    true
}
fn reveal_sample(s: ImageReveal&, now: i64, reduced: bool = false) -> kgpui::Sample {
    s.slide.sample(s.target, 5.236 / 0.16, now, reduced)
}
fn set_progress(s: ImageReveal&, run: u64, progress: f32, now: i64, reduced: bool = false) -> bool {
    if !accepts_reveal(s.run, run, s.status) { return false; }
    let value = if is_finite(progress) { clamp(progress, 0.0, 1.0) } else { 0.0 };
    match s.status { Queued => { s.cached_progress = -1; }, _ => {}, }
    s.status = RevealStatus.Generating;
    if value != s.target || reduced {
        let sample = s.reveal_sample(now, reduced);
        s.slide = if reduced { kgpui::Slide { value, 0, now } } else { kgpui::Slide { sample.value, sample.speed, now } };
        s.target = value;
    }
    true
}
fn finish_reveal(s: ImageReveal&, run: u64, rgba: const u8[:], width: i64, height: i64, now: i64, reduced: bool = false) -> bool {
    if !s.set_preview(run, rgba, width, height) || !s.set_progress(run, 1, now, reduced) { return false; }
    s.status = RevealStatus.Done;
    true
}
fn fail_reveal(s: ImageReveal&, run: u64, message: const u8[:]) -> bool {
    if !accepts_reveal(s.run, run, s.status) { return false; }
    s.message.clear();
    s.message.append(message);
    s.cached_progress = -1;
    s.status = RevealStatus.Error;
    true
}
fn reveal_style(s: ImageReveal&) -> kgpui::Style {
    kgpui::Style { aspect_ratio: s.aspect, cross_fraction: 1, cross_max: 560, maximum: 600, minimum: 80, clip: true, .. }
}
fn retry_rect(r: kgpui::Rect) -> kgpui::Rect {
    kgpui::Rect { r.x + (r.w - 76) / 2, r.y + r.h / 2, 76, 32 }
}
fn reveal_error(s: ImageReveal&) -> bool { match s.status { Error => true, _ => false } }
fn reveal_hash(x: i64, y: i64) -> u32 {
    let v = (x * 1511307 + y * 979733) as u64;
    let rotated = ((v << 11) | (v >> 21)) & 0xffffffff;
    (((v ^ rotated) * 2654435761) & 0xffffffff) as u32
}
fn ring(scene: kgpui::Scene&, mask: kgpui::Rect, r: kgpui::Rect, ink: kgpui::Color, progress: f32) {
    var points = [kgpui::Point { .. }; 25];
    for i in 25 {
        let a = 2 * PI * progress * i / 24 - PI / 2;
        points[i] = kgpui::Point { 5.5 * cos(a), 5.5 * sin(a) };
    }
    scene.path(mask, r, ink, points, 1.5);
}
// Match the five clipped layers used by the registry. The feather is
// at most 18 logical pixels, with the full preview underneath.
fn reveal_opacity(y: f32, h: f32, progress: f32) -> f32 {
    if progress >= 0.999 { return 1; }
    let front = h * progress;
    if y >= front { return 0; }
    let feather = min(18.0, front);
    let d = front - y;
    if d >= feather { 1.0 } else if d > 0.75 * feather { 0.86 } else if d > feather / 2 { 0.64 }
    else if d > feather / 4 { 0.40 } else { 0.16 }
}
fn reveal_pixels(s: ImageReveal&, w: i64, h: i64, progress: f32, theme: Theme) {
    let noise = match s.status { Generating => progress < 0.9, _ => false };
    let cell: f32 = max(7.0, w / 32.0);
    let shades = [0x7b8fa5, 0xc4a387, 0x7c8c78, 0x4d5968, 0xb2a9ae];
    let scale: f32 = if s.source.len == 0 { 1.0 } else { max(w / (s.width as f32), h / (s.height as f32)) };
    let tray = [theme.muted.r, theme.muted.g, theme.muted.b];
    let cover = [theme.surface.r, theme.surface.g, theme.surface.b];
    let error = s.reveal_error();
    s.pixels.resize(w * h * 4, 0);
    for y in h {
        let front = reveal_opacity(y + 0.5, h, progress);
        let sy = if s.source.len > 0 { clamp(((y + 0.5 - h * 0.5) / scale + s.height * 0.5) as! i64, 0, s.height - 1) } else { 0 };
        let row = (y / cell) as! i64;
        let fade = clamp((row * cell - h * progress) / 20 + 0.3, 0.0, 1.0);
        var column = -1;
        var tint = 0;
        var alpha: f32 = 0;
        for x in w {
            let dst = (y * w + x) * 4;
            let dx = max(0.0, 8 - min(x + 0.5, w - x - 0.5));
            let dy = max(0.0, 8 - min(y + 0.5, h - y - 0.5));
            if dx * dx + dy * dy > 64 { s.pixels[dst + 3] = 0; continue; }
            if noise && (x / cell) as! i64 != column {
                column = (x / cell) as! i64;
                let hash = reveal_hash(column, row);
                tint = shades[((hash >> 8) % 5) as i64];
                alpha = fade * (1 - progress) * (0.18 + (hash & 255) * (0.54 / 255));
            }
            var src = 0;
            var opacity: f32 = 0;
            if s.source.len > 0 {
                let sx = clamp(((x + 0.5 - w * 0.5) / scale + s.width * 0.5) as! i64, 0, s.width - 1);
                src = (sy * s.width + sx) * 4;
                let a: f32 = s.source[src + 3] / 255.0;
                opacity = if progress >= 0.999 { a } else { a * front + a * 0.35 * (1 - a * front) };
            }
            for c in 3 {
                var v: f32 = tray[c];
                if opacity > 0 { v += (s.source[src + c] - v) * opacity; }
                if noise { v += (((tint >> ((2 - c) * 8)) & 255) - v) * alpha; }
                if error { v += (cover[c] - v) * 0.85; }
                s.pixels[dst + c] = clamp(v + 0.5, 0.0, 255.0) as! u8;
            }
            s.pixels[dst + 3] = 255;
        }
    }
}
fn same_ink(a: kgpui::Color, b: kgpui::Color) -> bool {
    a.r == b.r && a.g == b.g && a.b == b.b
}
fn paint_reveal(s: ImageReveal&, scene: kgpui::Scene&, r: kgpui::Rect, mask: kgpui::Rect, theme: Theme, key: i64, now: i64, reduced: bool = false) -> bool {
    if !is_finite(r.w) || !is_finite(r.h) || r.w > 4096 || r.h > 4096 || key <= 0 { return false; }
    let clip = kgpui::intersection(r, mask);
    if clip.w <= 0 || clip.h <= 0 { return true; }
    let p = clamp(s.reveal_sample(now, reduced).value, 0.0, 1.0);
    let w = ceil(r.w) as i64;
    let h = ceil(r.h) as i64;
    if s.cached_w != w || s.cached_h != h || s.cached_progress != p ||
        !same_ink(s.cached_surface, theme.surface) || !same_ink(s.cached_tray, theme.muted) {
        s.reveal_pixels(w, h, p, theme);
        s.version++;
        s.cached_w = w;
        s.cached_h = h;
        s.cached_progress = p;
        s.cached_surface = theme.surface;
        s.cached_tray = theme.muted;
    }
    if !scene.image_rgba(clip, r, key, s.version, w, h, s.pixels) { return false; }
    if s.reveal_error() {
        let retry = retry_rect(r);
        scene.label(clip, kgpui::Rect { r.x, retry.y - 32, r.w, 20 }, theme.danger, s.message);
        scene.draw(clip, retry, theme.surface, kgpui::Paint.Fill { 8 });
        scene.draw(clip, retry, theme.border, kgpui::Paint.Stroke { 8, 1 });
        scene.label(clip, retry, theme.foreground, "Retry");
        return true;
    }
    var text: u8[>..<] = [];
    match s.status {
        Done => text.append("Image ready"),
        Generating => {
            if s.steps > 0 {
                if r.w >= 300 { text.append("Generating image · "); }
                text.append(str(round(p * s.steps) as i64, " / ", s.steps));
            } else { text.append(str("Generating image · ", round(p * 100) as i64, "%")); }
        },
        _ => text.append("Queued"),
    }
    let badge = kgpui::Rect { r.x + 12, r.y + r.h - 40, min(r.w - 24, 40 + text.len * 7.5), 28 };
    if badge.w < 32 { return true; }
    scene.draw(clip, badge, theme.surface, kgpui::Paint.Fill { 14 });
    let dot = kgpui::Rect { badge.x + 7, badge.y + 7, 14, 14 };
    ring(scene, clip, dot, theme.border, 1);
    if p > 0 { ring(scene, clip, dot, theme.foreground, p); }
    scene.label(clip, kgpui::Rect { badge.x + 26, badge.y, badge.w - 32, 28 }, theme.foreground, text);
    true
}
