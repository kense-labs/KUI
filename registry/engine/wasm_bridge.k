// KUI Engine — Browser WebAssembly Bridge + Official `kgpui.browser` Presenter.
// Serializes DrawList (emitted from official `kgpui::Tree` layout) into compact JSON frames
// for the interactive browser Canvas2D host (`apps/web/www/kui_host.js`), and also supports
// direct official `browser::present(ui.kg_scene)` protocol emission.

namespace kui_ui;

import std;
import math;
import json;
import base64;
import kgpui;
import kgpui.browser;
import .color;
import .geom;
import .style;
import .draw;
import .state;
import .layout;

fn emit_rgba_json(out: u8[>..]&, c: kgpui::Hsla) {
    let rg = kgpui::color_channels(c);
    let r = (clamp01(rg.r) * 255.0 + 0.5) as! i64;
    let g = (clamp01(rg.g) * 255.0 + 0.5) as! i64;
    let b = (clamp01(rg.b) * 255.0 + 0.5) as! i64;
    format(out, "\"rgba(", r, ",", g, ",", b, ",", rg.a, ")\"");
}

fn emit_v_rgba_json(out: u8[>..]&, r: f32, g: f32, b: f32, a: f32) {
    let ri = (clamp01(r) * 255.0 + 0.5) as! i64;
    let gi = (clamp01(g) * 255.0 + 0.5) as! i64;
    let bi = (clamp01(b) * 255.0 + 0.5) as! i64;
    let a1000 = (clamp01(a) * 1000.0 + 0.5) as! i64;
    if a1000 >= 1000 {
        format(out, "\"rgba(", ri, ",", gi, ",", bi, ",1)\"");
    } else if a1000 <= 0 {
        format(out, "\"rgba(", ri, ",", gi, ",", bi, ",0)\"");
    } else {
        let d0 = a1000 / 100;
        let d1 = (a1000 / 10) % 10;
        let d2 = a1000 % 10;
        format(out, "\"rgba(", ri, ",", gi, ",", bi, ",0.", d0, d1, d2, ")\"");
    }
}

fn same_v_color(a: PathVertex, b: PathVertex) -> bool {
    abs(a.r - b.r) <= 0.004 && abs(a.g - b.g) <= 0.004 && abs(a.b - b.b) <= 0.004 && abs(a.a - b.a) <= 0.004
}

fn push_i16_le(buf: u8[>..]&, v: f32) {
    var q = round(v * 8.0) as! i64;
    if q < -32768 { q = -32768; }
    if q > 32767 { q = 32767; }
    let u = q as! u32;
    buf.push((u & 255) as! u8);
    buf.push(((u >> 8) & 255) as! u8);
}

fn push_i16_le_16(buf: u8[>..]&, v: f32) {
    var q = round(v * 16.0) as! i64;
    if q < -32768 { q = -32768; }
    if q > 32767 { q = 32767; }
    let u = q as! u32;
    buf.push((u & 255) as! u8);
    buf.push(((u >> 8) & 255) as! u8);
}

// Emit official `kgpui.browser` wire protocol directly from `kg_scene`.
fn present_kgpui_browser(ui: Ui&, scale: f32 = 1.0) -> bool {
    if !paint_kgpui_scene(ui, scale) { return false; }
    browser::present(kg_scene);
    true
}

// Serialize a complete DrawList to a JSON frame packet for browser Web/WASM preview hosts.
fn drawlist_to_json(dl: const DrawList&, out: u8[>..]&) {
    format(out, "{\"w\":", dl.viewport_w, ",\"h\":", dl.viewport_h, ",\"clear\":");
    emit_rgba_json(out, dl.clear_color);
    out.append(",\"ops\":[");
    for i in 0..dl.ops.len {
        if i > 0 { out.push(','); }
        let op = dl.ops[i];
        match op.kind {
            ClipPush => {
                format(out, "{\"k\":\"cp\",\"x\":", op.clip.origin.x, ",\"y\":", op.clip.origin.y,
                       ",\"w\":", op.clip.size.width, ",\"h\":", op.clip.size.height);
                if op.clip_radii.top_left > 0.1 || op.clip_radii.top_right > 0.1 ||
                   op.clip_radii.bottom_right > 0.1 || op.clip_radii.bottom_left > 0.1 {
                    format(out, ",\"r\":[", op.clip_radii.top_left, ",", op.clip_radii.top_right, ",",
                           op.clip_radii.bottom_right, ",", op.clip_radii.bottom_left, "]");
                }
                out.push('}');
            },
            ClipPop => {
                out.append("{\"k\":\"cx\"}");
            },
            RadialGlow => {
                let g = dl.glows[op.index];
                format(out, "{\"k\":\"rg\",\"cx\":", g.cx, ",\"cy\":", g.cy,
                       ",\"rx\":", g.rx, ",\"ry\":", g.ry, ",\"c\":");
                emit_rgba_json(out, g.color.opacity(g.opacity));
                if g.compact_falloff { out.append(",\"compact\":1"); }
                out.push('}');
            },
            Shadow => {
                let s = dl.shadows[op.index];
                format(out, "{\"k\":\"sh\",\"x\":", s.rect.origin.x, ",\"y\":", s.rect.origin.y,
                       ",\"w\":", s.rect.size.width, ",\"h\":", s.rect.size.height,
                       ",\"r\":[", s.corners.top_left, ",", s.corners.top_right, ",",
                       s.corners.bottom_right, ",", s.corners.bottom_left, "]",
                       ",\"ox\":", s.shadow.offset.x, ",\"oy\":", s.shadow.offset.y,
                       ",\"blur\":", s.shadow.blur_radius, ",\"c\":");
                emit_rgba_json(out, shadow_color_hsla(s.shadow).opacity(s.opacity));
                out.push('}');
            },
            Quad => {
                let q = dl.quads[op.index];
                format(out, "{\"k\":\"q\",\"x\":", q.rect.origin.x, ",\"y\":", q.rect.origin.y,
                       ",\"w\":", q.rect.size.width, ",\"h\":", q.rect.size.height,
                       ",\"r\":[", q.corners.top_left, ",", q.corners.top_right, ",",
                       q.corners.bottom_right, ",", q.corners.bottom_left, "],\"bg\":");
                emit_rgba_json(out, q.fill.opacity(q.opacity));
                if q.has_gradient {
                    out.append(",\"bg2\":");
                    emit_rgba_json(out, q.fill_end.opacity(q.opacity));
                    format(out, ",\"ga\":", q.gradient_angle);
                    if q.smooth_gradient { out.append(",\"smooth\":1"); }
                }
                format(out, ",\"bw\":[", q.border_widths.top, ",", q.border_widths.right, ",",
                       q.border_widths.bottom, ",", q.border_widths.left, "],\"bc\":");
                emit_rgba_json(out, q.border_color.opacity(q.opacity));
                out.push('}');
            },
            Raster => {
                let b = dl.rasters[op.index];
                format(out,"{\"k\":\"rgba\",\"x\":",b.rect.origin.x,",\"y\":",b.rect.origin.y,
                    ",\"w\":",b.rect.size.width,",\"h\":",b.rect.size.height,",\"cols\":",b.width,
                    ",\"rows\":",b.height,",\"alpha\":",b.opacity,",\"data\":\"");
                let size = (b.width as i64)*b.height*4;
                base64::encode(out,dl.pixels[b.offset..b.offset+size]);
                out.append("\"}");
            },
            TriRange => {
                let tr = dl.tri_ranges[op.index];
                let vc = tr.vertex_count as i64;
                var can_pack = vc >= 3 && (vc % 3) == 0;
                var vi: i64 = 0;
                while can_pack && vi + 2 < vc {
                    let base_i: i64 = tr.first_vertex;
                    let v0 = dl.vertices[base_i + vi];
                    let v1 = dl.vertices[base_i + vi + 1];
                    let v2 = dl.vertices[base_i + vi + 2];
                    if !same_v_color(v0, v1) || !same_v_color(v0, v2) ||
                       abs(v0.x) > 4000.0 || abs(v0.y) > 4000.0 ||
                       abs(v1.x) > 4000.0 || abs(v1.y) > 4000.0 ||
                       abs(v2.x) > 4000.0 || abs(v2.y) > 4000.0 {
                        can_pack = false;
                        break;
                    }
                    vi += 3;
                }
                if can_pack {
                    var raw: u8[>..] = [];
                    var k: i64 = 0;
                    var emitted_run = false;
                    let base_i: i64 = tr.first_vertex;
                    while k + 2 < vc {
                        let base_v = dl.vertices[base_i + k];
                        raw.resize(0);
                        while k + 2 < vc {
                            let v0 = dl.vertices[base_i + k];
                            if raw.len > 0 && !same_v_color(base_v, v0) { break; }
                            let v1 = dl.vertices[base_i + k + 1];
                            let v2 = dl.vertices[base_i + k + 2];
                            push_i16_le(raw, v0.x); push_i16_le(raw, v0.y);
                            push_i16_le(raw, v1.x); push_i16_le(raw, v1.y);
                            push_i16_le(raw, v2.x); push_i16_le(raw, v2.y);
                            k += 3;
                        }
                        if emitted_run { out.push(','); }
                        emitted_run = true;
                        out.append("{\"k\":\"tb\",\"c\":");
                        emit_v_rgba_json(out, base_v.r, base_v.g, base_v.b, base_v.a);
                        out.append(",\"d\":\"");
                        base64::encode(out, raw);
                        out.append("\"}");
                    }
                } else {
                    out.append("{\"k\":\"tr\",\"v\":[");
                    for k in 0..tr.vertex_count {
                        if k > 0 { out.push(','); }
                        let v = dl.vertices[(tr.first_vertex + k) as i64];
                        format(out, v.x, ",", v.y, ",", v.r, ",", v.g, ",", v.b, ",", v.a);
                    }
                    out.append("]}");
                }
            },
            VecPath => {
                let vp = dl.vec_paths[op.index];
                var can_pack = true;
                for si in 0..vp.sub_count {
                    let sub = dl.vp_subs[(vp.sub_start + si) as i64];
                    for pi in 0..sub.pt_count {
                        let p_off = ((sub.pt_start + pi) as i64) * 2;
                        if abs(dl.vp_pts[p_off]) > 2000.0 || abs(dl.vp_pts[p_off + 1]) > 2000.0 {
                            can_pack = false;
                            break;
                        }
                    }
                    if !can_pack { break; }
                }
                if can_pack {
                    out.append("{\"k\":\"vp\",\"c\":");
                } else {
                    out.append("{\"k\":\"vpf\",\"c\":");
                }
                emit_rgba_json(out, vp.color);
                if vp.stroke_width > 0.0 {
                    format(out, ",\"w\":", vp.stroke_width);
                    if vp.round_caps { out.append(",\"rc\":1"); }
                }
                out.append(",\"s\":[");
                for si in 0..vp.sub_count {
                    if si > 0 { out.push(','); }
                    let sub = dl.vp_subs[(vp.sub_start + si) as i64];
                    format(out, sub.pt_count, ",", if sub.closed { 1 } else { 0 });
                }
                if can_pack {
                    var raw: u8[>..] = [];
                    for si in 0..vp.sub_count {
                        let sub = dl.vp_subs[(vp.sub_start + si) as i64];
                        for pi in 0..sub.pt_count {
                            let p_off = ((sub.pt_start + pi) as i64) * 2;
                            push_i16_le_16(raw, dl.vp_pts[p_off]);
                            push_i16_le_16(raw, dl.vp_pts[p_off + 1]);
                        }
                    }
                    out.append("],\"d\":\"");
                    base64::encode(out, raw);
                    out.append("\"}");
                } else {
                    out.append("],\"p\":[");
                    var first_pt = true;
                    for si in 0..vp.sub_count {
                        let sub = dl.vp_subs[(vp.sub_start + si) as i64];
                        for pi in 0..sub.pt_count {
                            let p_off = ((sub.pt_start + pi) as i64) * 2;
                            if !first_pt { out.push(','); }
                            first_pt = false;
                            format(out, dl.vp_pts[p_off], ",", dl.vp_pts[p_off + 1]);
                        }
                    }
                    out.append("]}");
                }
            },
            Text => {
                let t = dl.texts[op.index];
                let s = dl.text_slice(t);
                let wt = match t.weight { Regular => 400, Medium => 500, SemiBold => 600, Bold => 700 };
                let mono = match t.family { Mono => 1, _ => 0 };
                let al = match t.align { Left => 0, Center => 1, Right => 2 };
                let nw = if t.nowrap { 1 } else { 0 };
                let tr = if t.truncate { 1 } else { 0 };
                format(out, "{\"k\":\"t\",\"x\":", t.x, ",\"y\":", t.y,
                       ",\"mw\":", t.max_width, ",\"sz\":", t.size, ",\"lh\":", t.line_height,
                       ",\"wt\":", wt, ",\"mo\":", mono, ",\"al\":", al,
                       ",\"nw\":", nw, ",\"tr\":", tr, ",\"c\":");
                emit_rgba_json(out, t.color);
                out.append(",\"s\":");
                if kgpui::valid_utf8(s) {
                    json::format_string(out, s);
                } else {
                    var clean: u8[>..] = [];
                    var ci: i64 = 0;
                    while ci < s.len {
                        let b = s[ci];
                        if b < 0x80 {
                            clean.push(b);
                            ci += 1;
                        } else if (b & 0xE0) == 0xC0 && ci + 1 < s.len && (s[ci + 1] & 0xC0) == 0x80 {
                            clean.push(b); clean.push(s[ci + 1]);
                            ci += 2;
                        } else if (b & 0xF0) == 0xE0 && ci + 2 < s.len && (s[ci + 1] & 0xC0) == 0x80 && (s[ci + 2] & 0xC0) == 0x80 {
                            clean.push(b); clean.push(s[ci + 1]); clean.push(s[ci + 2]);
                            ci += 3;
                        } else if (b & 0xF8) == 0xF0 && ci + 3 < s.len && (s[ci + 1] & 0xC0) == 0x80 && (s[ci + 2] & 0xC0) == 0x80 && (s[ci + 3] & 0xC0) == 0x80 {
                            clean.push(b); clean.push(s[ci + 1]); clean.push(s[ci + 2]); clean.push(s[ci + 3]);
                            ci += 4;
                        } else {
                            ci += 1;
                        }
                    }
                    json::format_string(out, clean);
                }
                out.push('}');
            },
        }
    }
    out.append("]}");
}
