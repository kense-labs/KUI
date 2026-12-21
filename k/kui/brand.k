namespace kui;
import brand_data;
import kgpui;
import std;
import base64;

fn brand_index(name: const u8[:]) -> i64 {
    var lower: u8[>..<] = [];
    for c in name { lower.push(if c >= 'A' && c <= 'Z' { c + 32 } else { c }); }
    let value = trim(lower);
    for alias in brand_aliases {
        if value == alias.name || (alias.prefix && value.len >= alias.name.len && value[..alias.name.len] == alias.name) { return alias.index; }
    }
    -1
}
fn raster_brand_svg(mark: BrandData, dark: bool, side: i64, rgba: u8[>..<]&) -> bool {
    if mark.svg.len == 0 || !kgpui::raster_svg(rgba, mark.svg, side, side) { return false; }
    if mark.mono {
        let c = if mark.themed { kgpui::gray(if dark { 241 } else { 23 }) } else { mark.ink };
        for i in side * side {
            rgba[i * 4] = c.r;
            rgba[i * 4 + 1] = c.g;
            rgba[i * 4 + 2] = c.b;
        }
    }
    true
}

root struct BrandRaster { rgba: u8[>..<], index: i64 = -1, side: i64, dark: bool, version: i64 }
fn prepare_brand(cache: BrandRaster&, index: i64, dark: bool, side: i64) -> bool {
    if index < 0 || index >= brands.len || side <= 0 || side > 4096 { return false; }
    let mark = brands[index];
    let pixels = if mark.svg.len == 0 { 72 } else { side };
    let themed = dark && (mark.themed || mark.svg.len == 0);
    if cache.index == index && cache.side == pixels && cache.dark == themed { return true; }
    if mark.svg.len == 0 {
        var data: u8[>..] = [];
        if !base64::decode(data, if dark { kense_dark } else { kense_light }) { return false; }
        let w, h, ok = kgpui::decode_png(cache.rgba, data);
        if !ok || w != pixels || h != pixels { return false; }
    } else if !mark.raster_brand_svg(dark, pixels, cache.rgba) { return false; }
    cache.index = index;
    cache.side = pixels;
    cache.dark = themed;
    cache.version++;
    true
}
fn paint_brand(cache: BrandRaster&, scene: kgpui::Scene&, name: const u8[:], dark: bool, clip: kgpui::Rect, box: kgpui::Rect, key: i64, scale: f32 = 1) -> bool {
    let size = box.w * scale;
    if box.w != box.h || box.w <= 0 || key <= 0 || !(size > 0 && size <= 4096) { return false; }
    let side = max(1, (size + 0.5) as! i64);
    if !cache.prepare_brand(brand_index(name), dark, side) { return false; }
    scene.image_rgba(clip, box, key, cache.version, cache.side, cache.side, cache.rgba)
}
