namespace shaping;
import kgpui;
import kgpui.desktop;
import ui;
import std;
import math;

extern fn dictionary_breaks(text: const u8[:], flags: u8[:]) -> bool = "kg_dictionary_breaks";
extern fn make_font(bytes: const u8[:], size: f32) -> u64 = "kg_font_create";
extern fn resize_font(font: u64, size: f32) -> u64 = "kg_font_resize";
extern fn release(handle: u64) = "kg_text_release";
extern fn line_baseline(handle: u64, height: i64) -> f32 = "kg_line_baseline";
extern fn shape(font: u64, text: const u8[:], units: const i64[:], edges: f32[:], rtl: bool) -> u64 = "kg_shape";
extern fn raster(handle: u64, pixels: u8[:], width: i64, height: i64, x: i64, color: u32) -> bool = "kg_draw_line";

root struct Line {
    rtl:     bool,
    font:    u64, handle: u64, text: u8[>..<], edges: f32[>..<], pixels: u8[>..<],
    version: i64, left: i64, width: i64, height: i64, ink: u32,
}
fn baseline(line: Line&, height: f32) -> f32 {
    if !is_finite(height) || height <= 0 || height > 4096 { return -1; }
    line_baseline(line.handle, ceil(height) as i64)
}
fn dispose(line: Line&) {
    release(line.handle);
    release(line.font);
    line.handle = 0;
    line.font = 0;
    line.text.clear();
    line.edges.clear();
    line.pixels.clear();
}
fn measure(line: Line&, ctx: ui::Context, t: kgpui::TextLayout&, e: kgpui::Editor&, height: f32) -> bool {
    if line.font == 0 || e.text.len == 0 { return desktop::measure_text(ctx, t, e, 0, height); }
    let rtl = e.row_rtl(0);
    if line.handle == 0 || line.text != e.text || line.rtl != rtl {
        var edges: f32[>..<] = [];
        edges.resize((e.units.len - 1) * 2, 0);
        let handle = shape(line.font, e.text, e.units, edges, rtl);
        if handle == 0 { return false; }
        release(line.handle);
        line.handle = handle;
        line.rtl = rtl;
        line.text.clear();
        line.text.append(e.text);
        line.edges.clear();
        line.edges.append(edges);
        line.pixels.clear();
    }
    t.shape_line(e, line.edges, height)
}
// Replace a label at its original paint depth. Only rasterize the visible
// strip, including a small overhang for accents and italic glyphs.
fn draw_line(line: Line&, scene: kgpui::Scene&, index: i64, key: i64) -> bool {
    if line.font == 0 { return true; }
    if index < 0 || index >= scene.commands.len || key <= 0 { return false; }
    let cmd = scene.commands[index];
    match cmd.paint {
        Text t => { if line.handle == 0 || t.rtl != line.rtl || line.text != scene.bytes[t.start..t.start + t.length] { return false; } },
        _ => { return false; },
    }
    let r = cmd.rect;
    let left = floor(max(-4.0, cmd.clip.x - r.x)) as i64;
    let right = ceil(min(r.w + 4, cmd.clip.x + cmd.clip.w - r.x)) as i64;
    let w = right - left;
    let h = ceil(r.h) as i64;
    if w <= 0 { scene.commands[index].clip.w = 0; return true; }
    if w > 16384 || h <= 0 || h > 4096 { return false; }
    let color = (cmd.ink.r as u32) << 16 | (cmd.ink.g as u32) << 8 | cmd.ink.b;
    if line.pixels.len == 0 || line.left != left || line.width != w || line.height != h || line.ink != color {
        line.pixels.resize(w * h * 4, 0);
        if !raster(line.handle, line.pixels, w, h, left, color) { line.pixels.clear(); return false; }
        for i in w * h {
            let a: i64 = line.pixels[4 * i + 3];
            if a == 0 || a == 255 { continue; }
            for j in 3 {
                let k = 4 * i + j;
                line.pixels[k] = min(255, ((line.pixels[k] as i64) * 255 + a / 2) / a) as u8;
            }
        }
        line.version++;
        line.width = w;
        line.height = h;
        line.left = left;
        line.ink = color;
    }
    if !scene.image_rgba(cmd.clip, kgpui::Rect { r.x + left, r.y, w, h }, key, line.version, w, h, line.pixels) { return false; }
    let replacement = scene.commands.pop();
    scene.commands[index] = replacement;
    scene.commands[index].opacity = cmd.opacity;
    true
}
fn draw_labels(line: Line&, scene: kgpui::Scene&, key: i64) -> bool {
    if line.font == 0 { return true; }
    for i in scene.commands.len {
        match scene.commands[i].paint {
            Text => { if !line.draw_line(scene, i, key) { return false; } },
            _ => {},
        }
    }
    true
}

// One cache per desktop scene. Retain the previous frame's text and RGBA
// payloads. Moving a label without changing its clip does not change pixels.
struct Label {
    start:     i64, length: i64, version: i64, ink: kgpui::Color, width: f32, size: f32, left: bool, right: bool, ellipsis: bool, rtl: bool,
    clip_left: f32, clip_right: f32, dx: f32, w: i64, h: i64,
}
root struct Labels {
    font: u64, serial: i64, records: Label[>..<], data: u8[>..<],
}
fn dispose_labels(cache: Labels&) {
    release(cache.font);
    cache.font = 0;
    cache.records.clear();
    cache.data.clear();
}
fn matches(item: Label, data: const u8[:], text: const u8[:], cmd: kgpui::Command) -> bool {
    item.length == text.len && item.width == cmd.rect.w &&
        item.clip_left == cmd.clip.x - cmd.rect.x && item.clip_right == cmd.clip.x + cmd.clip.w - cmd.rect.x &&
        item.ink.r == cmd.ink.r && item.ink.g == cmd.ink.g && item.ink.b == cmd.ink.b &&
        data[item.start..item.start + item.length] == text
}
// Measure the complete candidate with the active font so ligatures and fallback
// glyphs affect the cut. Keep the original content as the cache key.
fn fit_label(line: Line&, ctx: ui::Context, layout: kgpui::TextLayout&, editor: kgpui::Editor&, height: f32, width: f32) -> bool {
    var candidate = kgpui::Editor { .. };
    candidate.set_direction(if editor.row_rtl(0) { kgpui::Direction.Rtl } else { kgpui::Direction.Ltr });
    var lo = 0;
    var hi = editor.boundaries.len - 1;
    while lo + 1 < hi {
        let mid = lo + (hi - lo) / 2;
        if !candidate.load_text(str(editor.text[..editor.boundaries[mid]], "…")) || !line.measure(ctx, layout, candidate, height) { return false; }
        if layout.width <= width { lo = mid; } else { hi = mid; }
    }
    candidate.load_text(str(editor.text[..editor.boundaries[lo]], "…")) && line.measure(ctx, layout, candidate, height)
}
fn prepare_labels(cache: Labels&, ctx: ui::Context, scene: kgpui::Scene&, base: i64) -> bool {
    if cache.font == 0 { return true; }
    if base <= 0 { return false; }
    var records: Label[>..<] = [];
    var data:    u8[>..<]    = [];
    var line = Line { font: cache.font, version: cache.serial, .. };
    var size: f32 = 0;
    defer { release(line.handle); if size > 0 { release(line.font); } }
    var layout = kgpui::TextLayout { .. };
    var editor = kgpui::Editor { .. };
    for i in scene.commands.len {
        let cmd = scene.commands[i];
        var at = 0;
        var n = 0;
        var em: f32 = 0; var left = false; var right = false; var weight = 0; var ellipsis = false; var rtl = false;
        match cmd.paint {
            Text t => { at = t.start; n = t.length; em = t.size; left = t.left; right = t.right; weight = t.weight; ellipsis = t.ellipsis; rtl = t.rtl; },
            _ => { continue; },
        }
        if n == 0 { continue; }
        let slot = records.len;
        let key = base + slot;
        let r = cmd.rect;
        let height: f32 = if em > 0 { ceil(em * 1.4) } else { 20 };
        let top = r.y + (r.h - height) / 2;
        let start = data.len;
        data.append(scene.bytes[at..at + n]);
        if slot < cache.records.len && cache.records[slot].rtl == rtl && cache.records[slot].left == left && cache.records[slot].right == right && cache.records[slot].ellipsis == ellipsis && cache.records[slot].size == em && cache.records[slot].matches(cache.data, data[start..], cmd) {
            var item = cache.records[slot];
            let pixels = item.start + n;
            let dest = kgpui::Rect { r.x + item.dx, top, item.w, item.h };
            data.append(cache.data[pixels..pixels + item.w * item.h * 4]);
            if !scene.image_rgba(cmd.clip, dest, key, item.version, item.w, item.h, data[start + n..]) { return false; }
            let image = scene.commands.pop();
            scene.commands[i] = image;
            scene.commands[i].opacity = cmd.opacity;
            item.start = start;
            records.push(item);
            continue;
        }
        if size != em {
            release(line.handle);
            line.handle = 0;
            if size > 0 { release(line.font); }
            size = em;
            line.font = if size > 0 { resize_font(cache.font, size) } else { cache.font };
            if line.font == 0 { return false; }
        }
        editor.set_direction(if rtl { kgpui::Direction.Rtl } else { kgpui::Direction.Ltr });
        if !editor.load_text(data[start..]) || !line.measure(ctx, layout, editor, height) { return false; }
        if ellipsis && layout.width > r.w {
            if !line.fit_label(ctx, layout, editor, height, r.w) { return false; }
            if layout.width > r.w { scene.commands[i].clip.w = 0; data.resize(start, 0); continue; }
            scene.commands[i].paint = kgpui::Paint.Text { scene.bytes.len, line.text.len, em, left, false, rtl, weight, right };
            scene.bytes.append(line.text);
        }
        scene.commands[i].rect = kgpui::Rect { r.x + kgpui::label_offset(r.w - layout.width, left, right), top, layout.width, height };
        if !line.draw_line(scene, i, key) { return false; }
        if scene.commands[i].clip.w <= 0 { data.resize(start, 0); continue; }
        records.push(Label { start, n, line.version, cmd.ink, r.w, em, left, right, ellipsis, rtl, cmd.clip.x - r.x, cmd.clip.x + cmd.clip.w - r.x, scene.commands[i].rect.x - r.x, line.width, line.height });
        data.append(line.pixels);
    }
    cache.serial = line.version;
    cache.records.clear();
    cache.records.append(records);
    cache.data.clear();
    cache.data.append(data);
    true
}

fn prepare_dictionary(e: kgpui::Editor&) {
    if !e.needs_dictionary() { return; }
    var flags: u8[>..<] = [];
    flags.resize(e.units[e.units.len - 1] + 1, 0);
    if !dictionary_breaks(e.text, flags) { flags.clear(); }
    assert(e.set_dictionary_breaks(flags));
}

// The platform API takes line-local UTF-16 offsets. Keep global editor
// boundaries intact, including the slots for line terminators.
fn row_edges(font: u64, e: kgpui::Editor&, rows: const kgpui::TextLine[:], edges: f32[>..<]&) -> bool {
    prepare_dictionary(e);
    edges.clear();
    edges.resize(2 * (e.units.len - 1), 0);
    var runs: kgpui::HostRun[>..<] = [];
    measure_changed(font, e, rows, [], edges, runs)
}
// During one layout operation the string and font stay fixed. Identical
// ranges can retain their row-local coordinates even when other rows move.
fn measure_changed(font: u64, e: kgpui::Editor&, rows: const kgpui::TextLine[:],
                   previous: const kgpui::TextLine[:], edges: f32[>..<]&, runs: kgpui::HostRun[>..<]&) -> bool {
    var offsets: i64[>..<] = [];
    e.host_runs(rows, runs);
    var old = 0;
    var at = 0;
    for r in rows.len {
        let row = rows[r];
        if at < runs.len && runs[at].row == r {
            while at < runs.len && runs[at].row == r { at++; }
            continue;
        }
        if row.end == row.start { continue; }
        while old < previous.len && previous[old].start < row.start { old++; }
        if old < previous.len && previous[old].start == row.start && previous[old].end == row.end { continue; }
        offsets.clear();
        for i in row.start..row.end + 1 { offsets.push(e.units[i] - e.units[row.start]); }
        let ref_id = shape(font, e.text[e.boundaries[row.start]..e.boundaries[row.end]], offsets, edges[2 * row.start..2 * row.end], e.row_rtl(row.start));
        if ref_id == 0 { return false; }
        release(ref_id);
    }
    var data:     u8[>..<]  = [];
    var measured: f32[>..<] = [];
    for run in runs {
        run.run_text(e, data);
        offsets.clear();
        offsets.push(0);
        for i in run.start..run.end + 1 { offsets.push(1 + e.units[i] - e.units[run.start]); }
        measured.clear();
        measured.resize(2 * (offsets.len - 1), 0);
        let handle = shape(font, data, offsets, measured, run.rtl);
        if handle == 0 { return false; }
        release(handle);
        for i in 2 * run.start..2 * run.end { edges[i] = measured[2 + i - 2 * run.start]; }
    }
    e.place_runs(rows, runs, edges);
    true
}
fn measure_rows(cache: Labels&, ctx: ui::Context, t: kgpui::TextLayout&, e: kgpui::Editor&, wrap: f32, height: f32) -> bool {
    if cache.font == 0 { return desktop::measure_text(ctx, t, e, wrap, height); }
    var rows:  kgpui::TextLine[>..<] = [];
    var edges: f32[>..<]             = [];
    var runs:  kgpui::HostRun[>..<]  = [];
    prepare_dictionary(e);
    if !e.plan_rows(edges, 0, rows) { return false; }
    edges.resize(2 * (e.units.len - 1), 0);
    if !measure_changed(cache.font, e, rows, [], edges, runs) { return false; }
    if wrap != 0 {
        var previous: kgpui::TextLine[>..<] = [];
        previous.append(rows);
        if !e.plan_rows(edges, wrap, rows) { return false; }
        loop {
            if !measure_changed(cache.font, e, rows, previous, edges, runs) { return false; }
            previous.clear();
            previous.append(rows);
            let change = e.refine_rows(edges, wrap, rows);
            if change < 0 { return false; }
            if change == 0 { break; }
        }
    }
    if !t.shape_rows(e, rows, edges, height, wrap) { return false; }
    t.runs.append(runs);
    true
}
