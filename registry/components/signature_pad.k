// SignaturePad — Draw, undo, redo, replay, and export real SVG/PNG bytes with ink color, stroke weight,
// cubic-bezier sweep erase, and keyboard shortcuts.
// Source-to-source pure-K translation of KUI registry/src/components/signature_pad.rs and apps/story/src/extra_story/inputs.rs.

namespace kui_signature_pad;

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
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;

enum SignatureColor {
    Black,
    Blue,
    Violet,
}

enum SignatureWeight {
    Thin,
    Medium,
    Bold,
}

enum SignaturePngError {
    None,
    InvalidDimensions,
    AllocationFailed,
}

struct SignatureChanged {
    changed: bool = false,
    is_empty: bool = true,
}

struct SignaturePngExported {
    exported: bool = false,
    ok: bool = false,
    err: SignaturePngError = SignaturePngError.None,
    byte_len: i64 = 0,
    kb: i64 = 0,
}

struct StrokePt {
    x: f32 = 0.0,
    y: f32 = 0.0,
    pressure: f32 = 0.5,
}

struct StrokeSpan {
    start: i64 = 0,
    count: i64 = 0,
}

struct SignaturePad {
    id_str: const u8[:],
    label_en: const u8[:] = "Sign here",
    label_zh: const u8[:] = "请在这里签名",
    signer: const u8[:] = "",
    color: SignatureColor = SignatureColor.Black,
    weight: SignatureWeight = SignatureWeight.Medium,
    strokes: StrokeSpan[..128] = [],
    clearing: StrokeSpan[..128] = [],
    redo_stack: StrokeSpan[..128] = [],
    dragging: bool = false,
    disabled: bool = false,
    replaying: bool = false,
    replay_at: f64 = -10.0,
    sweeping: bool = false,
    sweep_at: f64 = -10.0,
    last_changed: SignatureChanged = SignatureChanged {},
    last_export: SignaturePngExported = SignaturePngExported {},
    points: StrokePt[>..] = [],
}

fn new(id: const u8[:] = "signature-pad", label: const u8[:] = "Sign here") -> SignaturePad {
    SignaturePad {
        id_str: id,
        label_en: label,
        label_zh: "请在这里签名",
        signer: "",
        color: SignatureColor.Black,
        weight: SignatureWeight.Medium,
        strokes: [],
        clearing: [],
        redo_stack: [],
        dragging: false,
        disabled: false,
        replaying: false,
        replay_at: -10.0,
        sweeping: false,
        sweep_at: -10.0,
        last_changed: SignatureChanged {},
        last_export: SignaturePngExported {},
        points: [],
    }
}

fn clone_signature_pad(sp: const SignaturePad&) -> SignaturePad {
    var out = SignaturePad {
        id_str: sp.id_str,
        label_en: sp.label_en,
        label_zh: sp.label_zh,
        signer: sp.signer,
        color: sp.color,
        weight: sp.weight,
        strokes: sp.strokes,
        clearing: sp.clearing,
        redo_stack: sp.redo_stack,
        dragging: sp.dragging,
        disabled: sp.disabled,
        replaying: sp.replaying,
        replay_at: sp.replay_at,
        sweeping: sp.sweeping,
        sweep_at: sp.sweep_at,
        last_changed: sp.last_changed,
        last_export: sp.last_export,
        points: [],
    };
    out.points.resize(sp.points.len, StrokePt {});
    var i: i64 = 0;
    while i < sp.points.len {
        out.points[i] = sp.points[i];
        i += 1;
    }
    out
}

fn with_signer(sp: SignaturePad, signer: const u8[:]) -> SignaturePad {
    var out = clone_signature_pad(sp);
    out.signer = signer;
    out
}

fn with_disabled(sp: SignaturePad, disabled: bool) -> SignaturePad {
    var out = clone_signature_pad(sp);
    out.disabled = disabled;
    out
}

fn is_empty(sp: const SignaturePad&) -> bool {
    sp.strokes.len == 0
}

fn stroke_count(sp: const SignaturePad&) -> i64 {
    sp.strokes.len
}

fn color_hsla(c: SignatureColor, dark: bool, ink: kgpui::Hsla) -> kgpui::Hsla {
    match c {
        Black => ink,
        Blue => if dark { kui_ui::rgb(0x8bb4ff) } else { kui_ui::rgb(0x245bc4) },
        Violet => if dark { kui_ui::rgb(0xbc9cff) } else { kui_ui::rgb(0x7142b6) },
    }
}

fn weight_scale(w: SignatureWeight) -> f32 {
    match w {
        Thin => 0.72,
        Medium => 1.0,
        Bold => 1.4,
    }
}

fn safe_pressure(pressure: f32) -> f32 {
    if is_finite(pressure) { kui_ui::clamp01(pressure) } else { 0.5 }
}

fn ink_width(pressure: f32, scale: f32 = 1.0) -> f32 {
    (1.0 + 2.0 * safe_pressure(pressure)) * scale
}

fn begin_sample(sp: SignaturePad&, nx: f32, ny: f32, pressure: f32 = 0.5) {
    if sp.disabled || sp.strokes.len >= 128 { return; }
    sp.dragging = true;
    sp.replaying = false;
    sp.sweeping = false;
    sp.clearing.resize(0);
    sp.redo_stack.resize(0);
    let active_end: i64 = if sp.strokes.len > 0 {
        let last = sp.strokes[sp.strokes.len - 1];
        last.start + last.count
    } else {
        0
    };
    sp.points.resize(active_end);
    let start_i = sp.points.len;
    sp.points.push(StrokePt { x: kui_ui::clamp01(nx), y: kui_ui::clamp01(ny), pressure: safe_pressure(pressure) });
    sp.strokes.push(StrokeSpan { start: start_i, count: 1 });
}

fn append_sample(sp: SignaturePad&, nx: f32, ny: f32, pressure: f32 = 0.5) {
    if !sp.dragging || sp.strokes.len == 0 { return; }
    let cx = kui_ui::clamp01(nx);
    let cy = kui_ui::clamp01(ny);
    let last_i = sp.strokes.len - 1;
    let spn = sp.strokes[last_i];
    if spn.count > 0 {
        let prev = sp.points[spn.start + spn.count - 1];
        if cx == prev.x && cy == prev.y { return; }
    }
    sp.points.push(StrokePt { x: cx, y: cy, pressure: safe_pressure(pressure) });
    sp.strokes[last_i].count += 1;
}

fn end_sample(sp: SignaturePad&) {
    sp.dragging = false;
}

fn pad_undo(sp: SignaturePad&) {
    if sp.strokes.len == 0 || sp.redo_stack.len >= 128 { return; }
    sp.replaying = false;
    let last = sp.strokes[sp.strokes.len - 1];
    sp.strokes.resize(sp.strokes.len - 1);
    sp.redo_stack.push(last);
}

fn pad_redo(sp: SignaturePad&) {
    if sp.redo_stack.len == 0 || sp.strokes.len >= 128 { return; }
    sp.replaying = false;
    let last = sp.redo_stack[sp.redo_stack.len - 1];
    sp.redo_stack.resize(sp.redo_stack.len - 1);
    sp.strokes.push(last);
}

fn pad_clear(sp: SignaturePad&, rm: bool, now: f64) {
    if sp.strokes.len == 0 { return; }
    sp.replaying = false;
    if !rm {
        sp.clearing.resize(0);
        var i: i64 = 0;
        while i < sp.strokes.len {
            sp.clearing.push(sp.strokes[i]);
            i += 1;
        }
        sp.sweeping = true;
        sp.sweep_at = now;
    } else {
        sp.clearing.resize(0);
        sp.points.resize(0);
        sp.sweeping = false;
    }
    sp.strokes.resize(0);
    sp.redo_stack.resize(0);
}

fn replay(sp: SignaturePad&, rm: bool, now: f64) {
    if sp.strokes.len == 0 { return; }
    if rm {
        sp.replaying = false;
    } else {
        sp.replaying = true;
        sp.replay_at = now;
    }
}

// --- Real SVG export matching signature_pad.rs `svg_for_strokes` ---

fn append_fixed2(out: u8[>..]&, v: f32) {
    let scaled = round((v as f64) * 100.0) as i64;
    if scaled < 0 { out.push('-'); }
    let mag = abs(scaled);
    let ip = mag / 100;
    let fp = mag % 100;
    format(out, ip);
    out.push('.');
    out.push(('0' + (fp / 10)) as u8);
    out.push(('0' + (fp % 10)) as u8);
}

fn svg_for_strokes(strokes: const StrokeSpan[:], pts: const StrokePt[:], width_in: u32, height_in: u32) -> u8[>..] {
    let w: u32 = if width_in < 1 { 1 } else { width_in };
    let h: u32 = if height_in < 1 { 1 } else { height_in };
    let wf: f32 = w;
    let hf: f32 = h;
    var out: u8[>..] = [];
    format(
        out,
        "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 ",
        w, " ", h,
        "\" width=\"", w, "\" height=\"", h,
        "\"><g fill=\"none\" stroke=\"currentColor\" stroke-width=\"2\" stroke-linecap=\"round\" stroke-linejoin=\"round\">",
    );
    var si: i64 = 0;
    while si < strokes.len {
        let spn = strokes[si];
        if spn.count == 1 {
            let pt = pts[spn.start];
            out.append("<path stroke-width=\"");
            append_fixed2(out, ink_width(pt.pressure, 1.0));
            out.append("\" d=\"M ");
            append_fixed2(out, pt.x * wf);
            out.push(' ');
            append_fixed2(out, pt.y * hf);
            out.append(" l .01 0\"/>");
        } else if spn.count >= 2 {
            var k: i64 = 0;
            while k + 1 < spn.count {
                let a = pts[spn.start + k];
                let b = pts[spn.start + k + 1];
                let x0 = a.x * wf;
                let y0 = a.y * hf;
                let x1 = b.x * wf;
                let y1 = b.y * hf;
                let sw = (ink_width(a.pressure, 1.0) + ink_width(b.pressure, 1.0)) * 0.5;
                out.append("<path stroke-width=\"");
                append_fixed2(out, sw);
                out.append("\" d=\"M ");
                append_fixed2(out, x0);
                out.push(' ');
                append_fixed2(out, y0);
                out.append(" Q ");
                append_fixed2(out, x0);
                out.push(' ');
                append_fixed2(out, y0);
                out.push(' ');
                append_fixed2(out, (x0 + x1) * 0.5);
                out.push(' ');
                append_fixed2(out, (y0 + y1) * 0.5);
                out.append(" L ");
                append_fixed2(out, x1);
                out.push(' ');
                append_fixed2(out, y1);
                out.append("\"/>");
                k += 1;
            }
        }
        si += 1;
    }
    out.append("</g></svg>");
    out
}

fn to_svg(sp: const SignaturePad&, width: u32, height: u32) -> u8[>..] {
    svg_for_strokes(sp.strokes, sp.points, width, height)
}

// --- Real PNG encoder matching signature_pad.rs `png_for_strokes` ---

fn push_be32(out: u8[>..]&, v: u32) {
    out.push(((v >> 24) & 0xFF) as u8);
    out.push(((v >> 16) & 0xFF) as u8);
    out.push(((v >> 8) & 0xFF) as u8);
    out.push((v & 0xFF) as u8);
}

fn push_png_chunk(out: u8[>..]&, kind: const u8[:], bytes: const u8[:]) {
    push_be32(out, bytes.len as u32);
    out.append(kind);
    out.append(bytes);
    var crc: u32 = 0xFFFFFFFF;
    var ki: i64 = 0;
    while ki < kind.len {
        crc ^= kind[ki];
        var bit: i32 = 0;
        while bit < 8 {
            let mask: u32 = if (crc & 1) != 0 { 0xEDB88320 } else { 0 };
            crc = (crc >> 1) ^ mask;
            bit += 1;
        }
        ki += 1;
    }
    var bi: i64 = 0;
    while bi < bytes.len {
        crc ^= bytes[bi];
        var bit: i32 = 0;
        while bit < 8 {
            let mask: u32 = if (crc & 1) != 0 { 0xEDB88320 } else { 0 };
            crc = (crc >> 1) ^ mask;
            bit += 1;
        }
        bi += 1;
    }
    push_be32(out, ~crc);
}

fn dab_pixel(pixels: u8[>..]&, stride: i64, width: i64, height: i64, cx: f32, cy: f32, radius: f32) {
    let xmin = max(0, floor(cx - radius - 1.0) as i64);
    let xmax = min(width - 1, ceil(cx + radius + 1.0) as i64);
    let ymin = max(0, floor(cy - radius - 1.0) as i64);
    let ymax = min(height - 1, ceil(cy + radius + 1.0) as i64);
    var py = ymin;
    while py <= ymax {
        var px = xmin;
        while px <= xmax {
            let dx = px + 0.5 - cx;
            let dy = py + 0.5 - cy;
            let cov = kui_ui::clamp01(radius + 0.5 - sqrt(dx * dx + dy * dy));
            let a_u8 = round(cov * 255.0) as u8;
            let idx = py * stride + 1 + px * 4 + 3;
            if a_u8 > pixels[idx] { pixels[idx] = a_u8; }
            px += 1;
        }
        py += 1;
    }
}

fn png_for_strokes(strokes: const StrokeSpan[:], pts: const StrokePt[:], width: u32, height: u32) -> u8[>..], SignaturePngError {
    var png: u8[>..] = [];
    let area: u64 = (width as u64) * height;
    if width == 0 || height == 0 || width > 2048 || height > 2048 || area > 4194304 {
        return png, SignaturePngError.InvalidDimensions;
    }
    let w_i64: i64 = width;
    let h_i64: i64 = height;
    let stride: i64 = w_i64 * 4 + 1;
    let size: i64 = stride * h_i64;
    var pixels: u8[>..] = [];
    pixels.resize(size, 0);

    let wf: f32 = width;
    let hf: f32 = height;
    var si: i64 = 0;
    while si < strokes.len {
        let spn = strokes[si];
        if spn.count > 0 {
            let p0 = pts[spn.start];
            dab_pixel(pixels, stride, w_i64, h_i64, p0.x * wf, p0.y * hf, ink_width(p0.pressure, 1.0) * 0.5);
        }
        var k: i64 = 0;
        while k + 1 < spn.count {
            let a = pts[spn.start + k];
            let b = pts[spn.start + k + 1];
            let x0 = a.x * wf;
            let y0 = a.y * hf;
            let x1 = b.x * wf;
            let y1 = b.y * hf;
            let dist = sqrt((x1 - x0) * (x1 - x0) + (y1 - y0) * (y1 - y0));
            let steps = max(1, ceil(dist * 2.0) as i64);
            let wa = ink_width(a.pressure, 1.0);
            let wb = ink_width(b.pressure, 1.0);
            var step: i64 = 1;
            while step <= steps {
                let t: f32 = (step as f32) / steps;
                dab_pixel(pixels, stride, w_i64, h_i64, x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, (wa + (wb - wa) * t) * 0.5);
                step += 1;
            }
            k += 1;
        }
        si += 1;
    }

    var zlib: u8[>..] = [];
    zlib.push(0x78);
    zlib.push(0x01);
    var pos: i64 = 0;
    while pos < pixels.len {
        let rem = pixels.len - pos;
        let blen: i64 = if rem > 65535 { 65535 } else { rem };
        let is_final: u8 = if pos + blen >= pixels.len { 1 } else { 0 };
        zlib.push(is_final);
        let lu: u32 = blen as u32;
        let nlu: u32 = (~lu) & 0xFFFF;
        zlib.push((lu & 0xFF) as u8);
        zlib.push(((lu >> 8) & 0xFF) as u8);
        zlib.push((nlu & 0xFF) as u8);
        zlib.push(((nlu >> 8) & 0xFF) as u8);
        zlib.append(pixels[pos..(pos + blen)]);
        pos += blen;
    }
    var adler_a: u32 = 1;
    var adler_b: u32 = 0;
    var pi: i64 = 0;
    while pi < pixels.len {
        adler_a = (adler_a + pixels[pi]) % 65521;
        adler_b = (adler_b + adler_a) % 65521;
        pi += 1;
    }
    push_be32(zlib, (adler_b << 16) | adler_a);

    png.push(0x89);
    png.push('P');
    png.push('N');
    png.push('G');
    png.push(0x0D);
    png.push(0x0A);
    png.push(0x1A);
    png.push(0x0A);

    var ihdr: u8[>..] = [];
    push_be32(ihdr, width);
    push_be32(ihdr, height);
    ihdr.push(8);
    ihdr.push(6);
    ihdr.push(0);
    ihdr.push(0);
    ihdr.push(0);
    push_png_chunk(png, "IHDR", ihdr);
    push_png_chunk(png, "IDAT", zlib);
    var iend: u8[>..] = [];
    push_png_chunk(png, "IEND", iend);

    return png, SignaturePngError.None;
}

fn to_png(sp: const SignaturePad&, width: u32, height: u32) -> u8[>..], SignaturePngError {
    png_for_strokes(sp.strokes, sp.points, width, height)
}

fn render_signature_canvas(
    ui: kui_ui::Ui&,
    w_px: f32,
    h_px: f32,
    strokes: const StrokeSpan[:],
    pts: const StrokePt[:],
    ink_color: kgpui::Hsla,
    w_scale: f32,
    baseline_col: kgpui::Hsla,
    sweep_x_norm: f32,
    sweeping: bool,
    replay_limit: i64,
    ink_sweep: kgpui::Hsla,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };

    // Dashed baseline at 72% (1.5px stroke matching Rust)
    let y_base = h_px * 0.72;
    let x_start = w_px * 0.07;
    let x_end = w_px * 0.93;
    var x = x_start;
    while x < x_end {
        let next = min(x + 5.0, x_end);
        pb.reset();
        pb.move_to(kui_ui::point(x, y_base));
        pb.line_to(kui_ui::point(next, y_base));
        pb.stroke_into(dl, 1.5, baseline_col.opacity(0.65), true);
        x += 9.0;
    }

    // Strokes with quadratic smoothing, pressure width, and smooth sweep clipping
    var pts_drawn: i64 = 0;
    var si: i64 = 0;
    while si < strokes.len {
        let spn = strokes[si];
        if spn.count == 1 {
            if replay_limit >= 0 && pts_drawn >= replay_limit { break; }
            let pt = pts[spn.start];
            if !sweeping || pt.x >= sweep_x_norm {
                pb.reset();
                pb.add_circle(pt.x * w_px, pt.y * h_px, ink_width(pt.pressure, w_scale) * 0.5, 10);
                pb.fill_into(dl, ink_color);
            }
            pts_drawn += 1;
        } else if spn.count >= 2 {
            var k: i64 = 0;
            while k + 1 < spn.count {
                if replay_limit >= 0 && pts_drawn >= replay_limit { break; }
                let a = pts[spn.start + k];
                let b = pts[spn.start + k + 1];
                pts_drawn += 1;
                var ax = a.x;
                var ay = a.y;
                var bx = b.x;
                var by = b.y;
                var draw_seg = true;
                if sweeping {
                    if ax < sweep_x_norm && bx < sweep_x_norm {
                        draw_seg = false;
                    } else if ax < sweep_x_norm && bx >= sweep_x_norm {
                        let t = (sweep_x_norm - ax) / max(0.00001, bx - ax);
                        ax = sweep_x_norm;
                        ay = ay + (by - ay) * t;
                    } else if bx < sweep_x_norm && ax >= sweep_x_norm {
                        let t = (sweep_x_norm - bx) / max(0.00001, ax - bx);
                        bx = sweep_x_norm;
                        by = by + (ay - by) * t;
                    }
                }
                if draw_seg {
                    let x0 = ax * w_px;
                    let y0 = ay * h_px;
                    let x1 = bx * w_px;
                    let y1 = by * h_px;
                    let mx = (x0 + x1) * 0.5;
                    let my = (y0 + y1) * 0.5;
                    let sw = (ink_width(a.pressure, w_scale) + ink_width(b.pressure, w_scale)) * 0.5;
                    pb.reset();
                    pb.move_to(kui_ui::point(x0, y0));
                    pb.quad_to(kui_ui::point(x0, y0), kui_ui::point(mx, my));
                    pb.line_to(kui_ui::point(x1, y1));
                    pb.stroke_into(dl, sw, ink_color, true);
                }
                k += 1;
            }
        }
        si += 1;
    }

    if sweeping {
        let sx = sweep_x_norm * w_px;
        pb.reset();
        pb.add_rect(sx - 1.0, h_px * 0.08, 2.0, h_px * 0.84);
        pb.fill_into(dl, ink_sweep.opacity(0.5));
    }

    kui_ui::canvas_el(ui, w_px, h_px, dl.vertices)
}

fn render(sp: SignaturePad&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();
    let base = kui_ui::eid_hash(sp.id_str);
    let area_id = kui_ui::eid_child(base, "signature-pad-area");
    let undo_id = kui_ui::eid_child(base, "signature-undo");
    let redo_id = kui_ui::eid_child(base, "signature-redo");
    let replay_id = kui_ui::eid_child(base, "signature-replay");
    let clear_id = kui_ui::eid_child(base, "signature-clear");
    let png_id = kui_ui::eid_child(base, "signature-png");

    sp.last_changed = SignatureChanged { changed: false, is_empty: sp.strokes.len == 0 };
    sp.last_export = SignaturePngExported {};

    let prev_stroke_count = sp.strokes.len;

    // Color swatch clicks
    let colors: SignatureColor[3] = [SignatureColor.Black, SignatureColor.Blue, SignatureColor.Violet];
    for i in 0..3 {
        let cid = kui_ui::eid_index(kui_ui::eid_child(base, "sig-color"), i);
        if !sp.disabled && ui.was_clicked(cid) { sp.color = colors[i]; }
    }
    // Weight clicks
    let weights: SignatureWeight[3] = [SignatureWeight.Thin, SignatureWeight.Medium, SignatureWeight.Bold];
    for i in 0..3 {
        let wid = kui_ui::eid_index(kui_ui::eid_child(base, "sig-weight"), i);
        if !sp.disabled && ui.was_clicked(wid) { sp.weight = weights[i]; }
    }

    if !sp.disabled {
        if ui.was_clicked(undo_id) { sp.pad_undo(); }
        if ui.was_clicked(redo_id) { sp.pad_redo(); }
        if ui.was_clicked(replay_id) && sp.strokes.len > 0 {
            sp.replay(rm, now);
            if sp.replaying { ui.request_animation_frame(); }
        }
        if ui.was_clicked(clear_id) {
            sp.pad_clear(rm, now);
            if sp.sweeping { ui.request_animation_frame(); }
        }
        if ui.was_clicked(png_id) {
            let png_bytes, perr = sp.to_png(600, 260);
            if perr == SignaturePngError.None {
                let kb = max(1, (png_bytes.len + 1023) / 1024);
                sp.last_export = SignaturePngExported {
                    exported: true,
                    ok: true,
                    err: SignaturePngError.None,
                    byte_len: png_bytes.len,
                    kb: kb,
                };
            } else {
                sp.last_export = SignaturePngExported {
                    exported: true,
                    ok: false,
                    err: perr,
                    byte_len: 0,
                    kb: 0,
                };
            }
        }

        // Keyboard shortcuts when signature area is focused (Cmd/Ctrl+Z, Cmd/Ctrl+Shift+Z, Backspace/Delete)
        if ui.is_focused(area_id) {
            var ki: i64 = 0;
            while ki < ui.events.len {
                let kev = ui.events[ki];
                if kev.kind == kui_ui::UiEventKind.KeyDown {
                    let k = ui.event_key_name(kev);
                    if (kev.meta || kev.ctrl) && (k == "z" || k == "Z") {
                        if kev.shift { sp.pad_redo(); }
                        else { sp.pad_undo(); }
                    } else if k == "Backspace" || k == "Delete" {
                        sp.pad_clear(rm, now);
                        if sp.sweeping { ui.request_animation_frame(); }
                    }
                }
                ki += 1;
            }
        }

        // Real pointer-drawn strokes via events (handles Down, Move, and appends final point on Up)
        let area_b = ui.bounds_of(area_id);
        let can_draw = area_b.size.width > 10.0 && area_b.size.height > 10.0;
        if can_draw {
            var ei: i64 = 0;
            while ei < ui.events.len {
                let uev = ui.events[ei];
                let nx = kui_ui::clamp01((uev.x - area_b.origin.x) / area_b.size.width);
                let ny = kui_ui::clamp01((uev.y - area_b.origin.y) / area_b.size.height);
                if uev.kind == kui_ui::UiEventKind.MouseDown && uev.button == 1 {
                    if area_b.contains(kui_ui::point(uev.x, uev.y)) {
                        ui.set_focus(area_id, false);
                        sp.begin_sample(nx, ny, 0.5);
                    }
                } else if uev.kind == kui_ui::UiEventKind.MouseMove && sp.dragging {
                    var pr: f32 = 0.5;
                    if sp.strokes.len > 0 {
                        let spn = sp.strokes[sp.strokes.len - 1];
                        if spn.count > 0 {
                            let prev = sp.points[spn.start + spn.count - 1];
                            let dist = sqrt((nx - prev.x) * (nx - prev.x) + (ny - prev.y) * (ny - prev.y));
                            pr = clamp(0.75 - dist * 6.0, 0.25, 0.78);
                        }
                    }
                    sp.append_sample(nx, ny, pr);
                } else if (uev.kind == kui_ui::UiEventKind.MouseUp && uev.button == 1) || uev.cancelled {
                    if sp.dragging {
                        if !uev.cancelled { sp.append_sample(nx, ny, 0.5); }
                        sp.end_sample();
                    }
                }
                ei += 1;
            }
        }
    }

    if sp.strokes.len != prev_stroke_count {
        sp.last_changed = SignatureChanged { changed: true, is_empty: sp.strokes.len == 0 };
    }

    // Sweep (cubic-bezier(0.65, 0, 0.35, 1) over 0.56s) & replay (1.6s, immediate under rm)
    var sweep_t: f32 = 1.0;
    if sp.sweeping {
        if rm {
            sp.sweeping = false;
            sp.clearing.resize(0);
            if sp.strokes.len == 0 { sp.points.resize(0); }
            sweep_t = 1.0;
        } else {
            let elapsed = (now - sp.sweep_at) as f32;
            if elapsed >= 0.56 {
                sp.sweeping = false;
                sp.clearing.resize(0);
                if sp.strokes.len == 0 { sp.points.resize(0); }
                sweep_t = 1.0;
            } else {
                sweep_t = kui_ui::cubic_bezier(kui_ui::clamp01(elapsed / 0.56), 0.65, 0.0, 0.35, 1.0);
                ui.request_animation_frame();
            }
        }
    }

    var replay_limit: i64 = -1;
    if sp.replaying {
        if rm {
            sp.replaying = false;
        } else {
            let elapsed = (now - sp.replay_at) as f32;
            if elapsed >= 1.6 {
                sp.replaying = false;
            } else {
                var tot: i64 = 0;
                var si: i64 = 0;
                while si < sp.strokes.len { tot += sp.strokes[si].count; si += 1; }
                replay_limit = max(1, (tot * kui_ui::clamp01(elapsed / 1.6)) as i64);
                ui.request_animation_frame();
            }
        }
    }

    // Preserve exact 600:260 aspect ratio at all widths (no clamping distortion on narrow mobile!)
    let canvas_w: f32 = min(560.0, max(260.0, ui.viewport_w - 32.0));
    let canvas_h: f32 = canvas_w * (260.0 / 600.0);
    let ink_col = color_hsla(sp.color, ui.dark_mode, p.ink);
    let w_sc = weight_scale(sp.weight);

    let canvas_el = if sp.sweeping {
        render_signature_canvas(ui, canvas_w, canvas_h, sp.clearing, sp.points, ink_col, w_sc, p.faint, sweep_t, true, -1, p.ink)
    } else {
        render_signature_canvas(ui, canvas_w, canvas_h, sp.strokes, sp.points, ink_col, w_sc, p.faint, 0.0, false, replay_limit, p.ink)
    };

    let lbl = kui::tr(ui, sp.label_en, sp.label_zh);
    var surface = kui_ui::div(ui)
        .id_u64(area_id)
        .role(kgpui::Role.Image)
        .aria_label(lbl)
        .tab_index(if sp.disabled { -1 } else { 0 })
        .disabled(sp.disabled)
        .relative()
        .w(canvas_w)
        .h(canvas_h)
        .rounded(r)
        .border_1()
        .border_color(if sp.dragging { p.faint } else { p.line })
        .bg(p.panel)
        .overflow_hidden()
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(canvas_el)
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(canvas_w * 0.07)
                .top(canvas_h * 0.72 - 22.0)
                .child(kui::glyph_icon(ui, kui::Glyph.Close, 12.0, p.faint))
        );

    if sp.signer.len > 0 {
        surface = surface.child(
            kui_ui::div(ui)
                .absolute()
                .left(canvas_w * 0.07)
                .top(canvas_h * 0.72 + 8.0)
                .child(kui_ui::text_el(ui, sp.signer).text_size(12.0).text_color(p.faint))
        );
    }

    if sp.strokes.len == 0 && !sp.sweeping {
        surface = surface.child(
            kui_ui::div(ui)
                .absolute()
                .left(0.0)
                .right(0.0)
                .top(canvas_h * 0.72 - 34.0)
                .flex_row()
                .justify_center()
                .child(kui_ui::text_el(ui, lbl).text_size(16.0).text_color(p.faint))
        );
    }

    // Ink color swatches (size 36, dot 16, focus ring)
    let color_en: const u8[:][3] = ["Black ink", "Blue ink", "Violet ink"];
    let color_zh: const u8[:][3] = ["黑色墨水", "蓝色墨水", "紫色墨水"];
    var color_group = kui_ui::div(ui).flex_row().items_center().gap(2.0);
    for i in 0..3 {
        let cid = kui_ui::eid_index(kui_ui::eid_child(base, "sig-color"), i);
        let active = sp.color == colors[i];
        let swatch = color_hsla(colors[i], ui.dark_mode, p.ink);
        var btn = kui_ui::div(ui)
            .id_u64(cid)
            .role(kgpui::Role.Button)
            .aria_label(kui::tr(ui, color_en[i], color_zh[i]))
            .tab_index(if sp.disabled { -1 } else { 0 })
            .flex_none()
            .size(36.0)
            .rounded_full()
            .bg(if active { p.hover } else { kgpui::transparent_black() })
            .hover_bg(p.hover)
            .cursor_pointer()
            .focus_ring(p.focus)
            .flex_row()
            .items_center()
            .justify_center()
            .child(kui_ui::div(ui).size(16.0).rounded_full().bg(swatch));
        if active { btn = btn.border_1().border_color(p.line); }
        color_group = color_group.child(btn);
    }

    // Stroke weight buttons (size 36, focus ring)
    let weight_en: const u8[:][3] = ["Thin stroke", "Medium stroke", "Bold stroke"];
    let weight_zh: const u8[:][3] = ["细笔触", "中笔触", "粗笔触"];
    let dot_sz: f32[3] = [5.4, 7.6, 10.4];
    var weight_group = kui_ui::div(ui).flex_row().items_center().gap(2.0);
    for i in 0..3 {
        let wid = kui_ui::eid_index(kui_ui::eid_child(base, "sig-weight"), i);
        let active = sp.weight == weights[i];
        var btn = kui_ui::div(ui)
            .id_u64(wid)
            .role(kgpui::Role.Button)
            .aria_label(kui::tr(ui, weight_en[i], weight_zh[i]))
            .tab_index(if sp.disabled { -1 } else { 0 })
            .flex_none()
            .size(36.0)
            .rounded_full()
            .bg(if active { p.hover } else { kgpui::transparent_black() })
            .hover_bg(p.hover)
            .cursor_pointer()
            .focus_ring(p.focus)
            .flex_row()
            .items_center()
            .justify_center()
            .child(kui_ui::div(ui).size(dot_sz[i]).rounded_full().bg(p.ink));
        if active { btn = btn.border_1().border_color(p.line); }
        weight_group = weight_group.child(btn);
    }

    let undo_lbl = kui::tr(ui, "Undo", "撤销");
    let redo_lbl = kui::tr(ui, "Redo", "重做");
    let replay_lbl = kui::tr(ui, "Replay", "回放");
    let clear_lbl = kui::tr(ui, "Clear", "清除");
    let png_lbl = kui::tr(ui, "Export PNG", "导出 PNG");

    let actions = kui_ui::div(ui)
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(6.0)
        .child(
            kui_ui::div(ui)
                .id_u64(undo_id).role(kgpui::Role.Button).aria_label(undo_lbl).tab_index(if sp.disabled { -1 } else { 0 })
                .h(36.0).min_w(76.0).px_pad(12.0).rounded(r).hover_bg(p.hover).cursor_pointer().focus_ring(p.focus)
                .flex_row().items_center().justify_center()
                .child(kui_ui::text_el(ui, undo_lbl).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap())
        )
        .child(
            kui_ui::div(ui)
                .id_u64(redo_id).role(kgpui::Role.Button).aria_label(redo_lbl).tab_index(if sp.disabled { -1 } else { 0 })
                .h(36.0).min_w(76.0).px_pad(12.0).rounded(r).hover_bg(p.hover).cursor_pointer().focus_ring(p.focus)
                .flex_row().items_center().justify_center()
                .child(kui_ui::text_el(ui, redo_lbl).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap())
        )
        .child(
            kui_ui::div(ui)
                .id_u64(replay_id).role(kgpui::Role.Button).aria_label(replay_lbl).tab_index(if sp.disabled { -1 } else { 0 })
                .h(36.0).min_w(76.0).px_pad(12.0).rounded(r).hover_bg(p.hover).cursor_pointer().focus_ring(p.focus)
                .flex_row().items_center().justify_center()
                .child(kui_ui::text_el(ui, replay_lbl).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap())
        )
        .child(
            kui_ui::div(ui)
                .id_u64(clear_id).role(kgpui::Role.Button).aria_label(clear_lbl).tab_index(if sp.disabled { -1 } else { 0 })
                .h(36.0).min_w(76.0).px_pad(12.0).rounded(r).hover_bg(p.hover).cursor_pointer().focus_ring(p.focus)
                .flex_row().items_center().justify_center()
                .child(kui_ui::text_el(ui, clear_lbl).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap())
        )
        .child(
            kui_ui::div(ui)
                .id_u64(png_id).role(kgpui::Role.Button).aria_label(png_lbl).tab_index(if sp.disabled { -1 } else { 0 })
                .h(36.0).min_w(76.0).px_pad(12.0).rounded(r).border_1().border_color(p.line).hover_bg(p.hover).cursor_pointer().focus_ring(p.focus)
                .flex_row().items_center().justify_center()
                .child(kui_ui::text_el(ui, png_lbl).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap())
        );

    let toolbar = kui_ui::div(ui)
        .w(canvas_w)
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(6.0)
                .child(color_group)
                .child(kui_ui::div(ui).w(1.0).h(20.0).bg(p.line))
                .child(weight_group)
        )
        .child(actions);

    var root = kui_ui::div(ui)
        .id_u64(base)
        .w(canvas_w)
        .flex_col()
        .gap(10.0)
        .child(surface)
        .child(toolbar);

    if sp.disabled {
        root = root.opacity(0.5);
    }
    root
}

var g_sp: SignaturePad = SignaturePad { id_str: "signature-pad", .. };
var g_export_state: i64 = 0; // 0=none, 1=ok, 2=failed
var g_export_kb: i64 = 0;

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    if ui.begin_demo("demo:signature-pad", false) {
        g_sp = new("signature-pad", "Sign here").with_signer("Emma Collins");
        g_export_state = 0;
        g_export_kb = 0;
    }

    let pad_el = g_sp.render(ui);
    if g_sp.last_export.exported {
        if g_sp.last_export.ok {
            g_export_state = 1;
            g_export_kb = g_sp.last_export.kb;
        } else {
            g_export_state = 2;
        }
    }

    var wrap = kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .justify_center()
        .gap(8.0)
        .child(pad_el);

    if g_export_state == 1 {
        let status_txt = str(
            kui::tr(ui, "PNG prepared; host can save the bytes", "PNG 已生成；宿主可保存文件"),
            " · ",
            g_export_kb,
            " KB",
        );
        wrap = wrap.child(kui_ui::text_el(ui, status_txt).text_size(12.0).text_color(p.secondary));
    } else if g_export_state == 2 {
        wrap = wrap.child(
            kui_ui::text_el(
                ui,
                kui::tr(ui, "PNG export failed; your signature is unchanged", "PNG 导出失败，笔迹仍保留"),
            ).text_size(12.0).text_color(p.danger)
        );
    }

    wrap
}
