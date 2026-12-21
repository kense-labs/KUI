namespace kui;
import kgpui;
import pro_data;
import math;
import std;

// The registry viewBox is 24x24 with round line caps and joins.
fn pro_mask(icon: ProIcon, mask: kgpui::StrokeMask&, side: i64) -> bool {
    if !mask.reset(side, side) { return false; }
    let range = icon.pro_range();
    let scale: f32 = side / 24.0;
    var path = kgpui::SvgPath { .. };
    for i in range.start..range.start + range.count {
        let part = pro_strokes[i];
        if !path.svg_path(part.data, scale, kgpui::Point { .. }, 0.2) || !mask.stroke_svg(path, part.width * scale) { return false; }
    }
    true
}
// Retain one tinted raster with the owning widget. The scene image key is
// stable for its lifetime. Colour changes reuse coverage and advance the
// texture version. Size or icon changes also recompute the path geometry.
root struct ProRaster {
    rgba: u8[>..<], side: i64, geometry: i64, ink: kgpui::Color, version: i64,
}
fn paint_cached(cache: ProRaster&, icon: ProIcon, scene: kgpui::Scene&, clip: kgpui::Rect, box: kgpui::Rect, ink: kgpui::Color, key: i64, scale: f32 = 1) -> bool {
    let pixels = ceil(box.w * scale);
    if key <= 0 || box.w != box.h || box.w <= 0 || !is_finite(pixels) || pixels < 1 || pixels > 4096 { return false; }
    let side = pixels as i64;
    let id = icon.pro_range().start + 1;
    let dirty = cache.side != side || cache.geometry != id;
    if dirty {
        var mask = kgpui::StrokeMask { .. };
        if !icon.pro_mask(mask, side) { return false; }
        mask.tint(ink);
        cache.rgba.clear();
        cache.rgba.append(mask.rgba);
        cache.side = side;
        cache.geometry = id;
    } else if cache.ink.r != ink.r || cache.ink.g != ink.g || cache.ink.b != ink.b {
        for i in side * side {
            cache.rgba[4 * i] = ink.r;
            cache.rgba[4 * i + 1] = ink.g;
            cache.rgba[4 * i + 2] = ink.b;
        }
    } else {
        return scene.image_rgba(clip, box, key, cache.version, side, side, cache.rgba);
    }
    cache.ink = ink;
    cache.version++;
    scene.image_rgba(clip, box, key, cache.version, side, side, cache.rgba)
}
