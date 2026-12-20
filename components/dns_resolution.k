// DnsResolution — Interactive 6-stage isometric DNS lookup visualizer with quadratic arcs,
// constant-arc-length traveling packet + comet trail, elliptical TTL cache ring, and bilingual stage scrubber.
// Direct pure-K port of upstream KUI `registry/src/components/dns_resolution.rs`
// and `apps/story/src/extra_story/dns_resolution.rs`.

namespace kui_dns_resolution;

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
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;

// Upstream 16-second playback cue times.
const MARK_0: f32 = 0.0;
const MARK_1: f32 = 1.9;
const MARK_2: f32 = 4.1;
const MARK_3: f32 = 6.3;
const MARK_4: f32 = 8.4;
const MARK_5: f32 = 11.0;
const MARK_6: f32 = 16.0;
const ANSWER_T: f32 = 8.4;
const CONNECTED_T: f32 = 10.3;
const HIT_T: f32 = 12.1;
const CACHED_T: f32 = 12.8;
const EXPIRE_T: f32 = 14.9;
const TAU_F32: f32 = 6.2831853;
const PI_F32: f32 = 3.1415927;
const ROUTE_SAMPLES: i64 = 32;

enum DnsNodeKind {
    Browser,
    Resolver,
    Root,
    Tld,
    Authoritative,
}

fn node_kind_index(k: DnsNodeKind) -> i64 {
    match k {
        .Browser => 0,
        .Resolver => 1,
        .Root => 2,
        .Tld => 3,
        .Authoritative => 4,
    }
}

struct DnsNode {
    label: const u8[:] = "",
    meta: const u8[:] = "",
    detail: const u8[:] = "",
    has_icon: bool = false,
    icon: kui::Glyph = kui::Glyph.Globe,
    has_color: bool = false,
    color: kgpui::Hsla = kgpui::Hsla { .. },
    custom_mark: i32 = 0,
}

struct DnsResolutionOptions {
    domain: const u8[:] = "app.acme.dev",
    address: const u8[:] = "203.0.113.24",
    ttl: i64 = 300,
    lookup_ms: i64 = 84,
    cached_ms: i64 = 1,
    nodes: DnsNode[5] = [DnsNode {}, DnsNode {}, DnsNode {}, DnsNode {}, DnsNode {}],
    speed: f32 = 1.0,
    paused: bool = false,
    has_accent: bool = false,
    accent: kgpui::Hsla = kgpui::Hsla { .. },
    controls: bool = true,
    caption: bool = true,
    label: const u8[:] = "",
}

struct Snapshot {
    time: f32,
    stage: i64,
    expired: bool,
}

struct Platform {
    x: f32,
    y: f32,
    half: f32,
    depth: f32,
    label_y: f32,
}

struct DnsArc {
    sx: f32,
    sy: f32,
    cx: f32,
    cy: f32,
    ex: f32,
    ey: f32,
    lengths: f32[33] = [
        0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
        0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
        0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
    ],
}

struct DnsResolution {
    id_str: const u8[:] = "dns-resolution",
    options: DnsResolutionOptions = DnsResolutionOptions {},
    elapsed: f64 = 0.0,
    paused: bool = false,
    visible: bool = true,
    step: i64 = -1,
    hovered: i64 = -1,
    pace: kui_ui::Slide = kui_ui::Slide {},
    last_secs: f64 = -1.0,
    width: f32 = 0.0,
}

fn is_finite_f32(v: f32) -> bool {
    v == v && v > -1.0e30 && v < 1.0e30
}

fn sanitize_speed(raw: f32) -> f32 {
    if !is_finite_f32(raw) { return 1.0; }
    if raw < 0.0 { return 0.0; }
    raw
}

fn with_node(opts: DnsResolutionOptions&, kind: DnsNodeKind, node: DnsNode) {
    opts.nodes[node_kind_index(kind)] = node;
}

fn new_with_options(opts: DnsResolutionOptions, id: const u8[:] = "dns-resolution") -> DnsResolution {
    var clean = opts;
    clean.speed = sanitize_speed(opts.speed);
    let init_pace: f32 = if clean.paused { 0.0 } else { clean.speed };
    DnsResolution {
        id_str: id,
        options: clean,
        elapsed: if clean.paused { CACHED_T } else { 0.0 },
        paused: clean.paused,
        visible: true,
        step: -1,
        hovered: -1,
        pace: kui_ui::slide_new(init_pace),
        last_secs: -1.0,
        width: 0.0,
    }
}

fn new(id: const u8[:]) -> DnsResolution {
    new_with_options(DnsResolutionOptions {}, id)
}

fn with_id(dr: DnsResolution&, id: const u8[:]) {
    dr.id_str = id;
}

fn set_visible(dr: DnsResolution&, visible: bool) {
    if dr.visible != visible {
        dr.visible = visible;
        dr.last_secs = -1.0;
    }
}

fn set_speed(dr: DnsResolution&, raw: f32) {
    dr.options.speed = sanitize_speed(raw);
}

fn set_paused(dr: DnsResolution&, paused: bool) {
    dr.paused = paused;
    dr.options.paused = paused;
    if !paused {
        dr.step = -1;
    }
}

fn seek(dr: DnsResolution&, raw_stage: i64) {
    var stage = raw_stage;
    if stage < 0 { stage = 0; }
    if stage > 5 { stage = 5; }
    dr.step = stage;
    dr.elapsed = mark_at(stage);
    if dr.paused {
        dr.pace.reset(0.0);
    }
}

fn mark_at(i: i64) -> f32 {
    if i <= 0 { return MARK_0; }
    if i == 1 { return MARK_1; }
    if i == 2 { return MARK_2; }
    if i == 3 { return MARK_3; }
    if i == 4 { return MARK_4; }
    if i == 5 { return MARK_5; }
    MARK_6
}

fn clamp01(v: f32) -> f32 {
    if v < 0.0 { return 0.0; }
    if v > 1.0 { return 1.0; }
    v
}

fn snap_at(raw_t: f32) -> Snapshot {
    var t = raw_t;
    if !is_finite_f32(t) { t = 0.0; }
    while t >= MARK_6 { t = t - MARK_6; }
    while t < 0.0 { t = t + MARK_6; }
    var stg: i64 = 0;
    if t >= MARK_5 { stg = 5; }
    else if t >= MARK_4 { stg = 4; }
    else if t >= MARK_3 { stg = 3; }
    else if t >= MARK_2 { stg = 2; }
    else if t >= MARK_1 { stg = 1; }
    Snapshot {
        time: t,
        stage: stg,
        expired: t >= EXPIRE_T,
    }
}

fn snap_frac(sn: Snapshot, start: f32, end: f32) -> f32 {
    if end <= start { return 0.0; }
    clamp01((sn.time - start) / (end - start))
}

fn snap_ttl(sn: Snapshot) -> f32 {
    let f = snap_frac(sn, ANSWER_T, EXPIRE_T);
    if f <= 0.0 { return 1.0; }
    if f >= 1.0 { return 0.0; }
    let curved = pow(f as f64, 1.17) as f32;
    clamp01(1.0 - curved)
}

fn snap_alpha(sn: Snapshot) -> f32 {
    1.0 - snap_frac(sn, 15.62, 16.0)
}

fn append_str(buf: u8[..128]&, s: const u8[:]) {
    var i: i64 = 0;
    while i < s.len && buf.len < 128 {
        buf.push(s[i]);
        i += 1;
    }
}

fn append_str256(buf: u8[..256]&, s: const u8[:]) {
    var i: i64 = 0;
    while i < s.len && buf.len < 256 {
        buf.push(s[i]);
        i += 1;
    }
}

fn append_int(buf: u8[..128]&, v: i64) {
    var tmp: u8[..32] = [];
    format(tmp, v);
    append_str(buf, tmp);
}

fn append_int256(buf: u8[..256]&, v: i64) {
    var tmp: u8[..32] = [];
    format(tmp, v);
    append_str256(buf, tmp);
}

// Derive (tld, base) from domain, trimming trailing dots (e.g. "example.test." -> (".test", "example.test")).
fn domains(domain: const u8[:]) -> u8[..128], u8[..128] {
    var end = domain.len;
    while end > 0 && domain[end - 1] == '.' {
        end -= 1;
    }
    var last_dot: i64 = -1;
    var i: i64 = 0;
    while i < end {
        if domain[i] == '.' { last_dot = i; }
        i += 1;
    }
    var tld_buf: u8[..128] = [];
    var base_buf: u8[..128] = [];
    if last_dot <= 0 || last_dot + 1 >= end {
        append_str(tld_buf, ".dev");
        append_str(base_buf, "acme.dev");
        return tld_buf, base_buf;
    }
    var prev_dot: i64 = -1;
    i = 0;
    while i < last_dot {
        if domain[i] == '.' { prev_dot = i; }
        i += 1;
    }
    // tld: from last_dot to end (includes leading '.')
    i = last_dot;
    while i < end && tld_buf.len < 128 {
        tld_buf.push(domain[i]);
        i += 1;
    }
    // base: from prev_dot + 1 to end
    i = prev_dot + 1;
    while i < end && base_buf.len < 128 {
        base_buf.push(domain[i]);
        i += 1;
    }
    return tld_buf, base_buf;
}

fn platform_at(narrow: bool, i: i64) -> Platform {
    if narrow {
        if i == 0 { return Platform { x: 104.0, y: 122.0, half: 62.0, depth: 12.0, label_y: 38.0 }; }
        if i == 1 { return Platform { x: 112.0, y: 452.0, half: 70.0, depth: 18.0, label_y: 517.0 }; }
        if i == 2 { return Platform { x: 294.0, y: 104.0, half: 50.0, depth: 22.0, label_y: 163.0 }; }
        if i == 3 { return Platform { x: 294.0, y: 318.0, half: 50.0, depth: 22.0, label_y: 377.0 }; }
        return Platform { x: 294.0, y: 532.0, half: 50.0, depth: 22.0, label_y: 591.0 };
    }
    if i == 0 { return Platform { x: 160.0, y: 290.0, half: 74.0, depth: 14.0, label_y: 353.0 }; }
    if i == 1 { return Platform { x: 480.0, y: 290.0, half: 84.0, depth: 20.0, label_y: 364.0 }; }
    if i == 2 { return Platform { x: 850.0, y: 80.0, half: 58.0, depth: 26.0, label_y: 147.0 }; }
    if i == 3 { return Platform { x: 850.0, y: 272.0, half: 58.0, depth: 26.0, label_y: 339.0 }; }
    Platform { x: 850.0, y: 464.0, half: 58.0, depth: 26.0, label_y: 531.0 }
}

fn arc_raw_x(a: DnsArc, t: f32) -> f32 {
    let s = 1.0 - t;
    s * s * a.sx + 2.0 * s * t * a.cx + t * t * a.ex
}

fn arc_raw_y(a: DnsArc, t: f32) -> f32 {
    let s = 1.0 - t;
    s * s * a.sy + 2.0 * s * t * a.cy + t * t * a.ey
}

fn build_arc(sx: f32, sy: f32, cx: f32, cy: f32, ex: f32, ey: f32) -> DnsArc {
    var a = DnsArc { sx: sx, sy: sy, cx: cx, cy: cy, ex: ex, ey: ey };
    var prev_x = sx;
    var prev_y = sy;
    var acc: f32 = 0.0;
    a.lengths[0] = 0.0;
    var i: i64 = 1;
    while i <= ROUTE_SAMPLES {
        let t = (i as f32) / (ROUTE_SAMPLES);
        let px_pt = arc_raw_x(a, t);
        let py_pt = arc_raw_y(a, t);
        let dx = px_pt - prev_x;
        let dy = py_pt - prev_y;
        acc += sqrt((dx * dx + dy * dy) as f64) as f32;
        a.lengths[i] = acc;
        prev_x = px_pt;
        prev_y = py_pt;
        i += 1;
    }
    a
}

fn route_for(narrow: bool, i: i64) -> DnsArc {
    let n0 = platform_at(narrow, 0);
    let n1 = platform_at(narrow, 1);
    let rx = n1.x;
    let ry = n1.y - 12.0;
    if narrow {
        if i == 0 { return build_arc(n0.x, n0.y, 44.0, 251.0, rx, ry); }
        if i == 1 {
            let n2 = platform_at(true, 2);
            return build_arc(rx, ry, 163.0, 202.0, n2.x, n2.y);
        }
        if i == 2 {
            let n3 = platform_at(true, 3);
            return build_arc(rx, ry, 193.0, 303.0, n3.x, n3.y);
        }
        let n4 = platform_at(true, 4);
        return build_arc(rx, ry, 223.0, 446.0, n4.x, n4.y);
    }
    if i == 0 { return build_arc(n0.x, n0.y, 320.0, 166.0, rx, ry); }
    if i == 1 {
        let n2 = platform_at(false, 2);
        return build_arc(rx, ry, 625.0, 87.0, n2.x, n2.y);
    }
    if i == 2 {
        let n3 = platform_at(false, 3);
        return build_arc(rx, ry, 665.0, 171.0, n3.x, n3.y);
    }
    let n4 = platform_at(false, 4);
    build_arc(rx, ry, 689.0, 311.0, n4.x, n4.y)
}

// Constant-arc-length sampling via 32-step cumulative chord table.
fn route_at(a: DnsArc, raw_progress: f32) -> f32, f32 {
    let p = clamp01(raw_progress);
    let total = a.lengths[ROUTE_SAMPLES];
    if total <= 0.0001 {
        return arc_raw_x(a, p), arc_raw_y(a, p);
    }
    let target = p * total;
    var seg: i64 = 1;
    while seg < ROUTE_SAMPLES && a.lengths[seg] < target {
        seg += 1;
    }
    let l0 = a.lengths[seg - 1];
    let l1 = a.lengths[seg];
    let span = l1 - l0;
    let frac = if span > 0.0001 { (target - l0) / span } else { 0.0 };
    let t = (((seg - 1)) + frac) / (ROUTE_SAMPLES);
    return arc_raw_x(a, t), arc_raw_y(a, t);
}

fn draw_poly_quad(
    dl: kui_ui::DrawList&,
    x0: f32, y0: f32,
    x1: f32, y1: f32,
    x2: f32, y2: f32,
    x3: f32, y3: f32,
    fill_col: kgpui::Hsla,
    line_col: kgpui::Hsla,
) {
    var pf = kui_ui::PathBuilder { .. };
    pf.move_to(kgpui::Point { x: x0, y: y0 });
    pf.line_to(kgpui::Point { x: x1, y: y1 });
    pf.line_to(kgpui::Point { x: x2, y: y2 });
    pf.line_to(kgpui::Point { x: x3, y: y3 });
    pf.close();
    pf.fill_into(dl, fill_col);

    var po = kui_ui::PathBuilder { .. };
    po.move_to(kgpui::Point { x: x0, y: y0 });
    po.line_to(kgpui::Point { x: x1, y: y1 });
    po.line_to(kgpui::Point { x: x2, y: y2 });
    po.line_to(kgpui::Point { x: x3, y: y3 });
    po.close();
    po.stroke_into(dl, 1.0, line_col, true);
}

fn draw_iso_platform(
    dl: kui_ui::DrawList&,
    n: Platform,
    scale: f32,
    p: kui::Paint,
) {
    let fore = n.y + n.half * 0.5;
    let tx0 = n.x * scale;
    let ty0 = (n.y - n.half * 0.5) * scale;
    let tx1 = (n.x + n.half) * scale;
    let ty1 = n.y * scale;
    let tx2 = n.x * scale;
    let ty2 = fore * scale;
    let tx3 = (n.x - n.half) * scale;
    let ty3 = n.y * scale;

    let d_fore = (fore + n.depth) * scale;
    let d_side = (n.y + n.depth) * scale;
    let line = p.ink.opacity(0.20);

    draw_poly_quad(dl, tx3, ty3, tx2, ty2, tx2, d_fore, tx3, d_side, p.tray, line);
    draw_poly_quad(dl, tx2, ty2, tx1, ty1, tx1, d_side, tx2, d_fore, p.hover, line);
    draw_poly_quad(dl, tx0, ty0, tx1, ty1, tx2, ty2, tx3, ty3, p.panel, line);
}

fn draw_dot(dl: kui_ui::DrawList&, cx: f32, cy: f32, r: f32, col: kgpui::Hsla) {
    var pb = kui_ui::PathBuilder { .. };
    pb.add_circle(cx, cy, r, 14);
    pb.fill_into(dl, col);
}

fn step_short_label(ui: kui_ui::Ui&, i: i64, tld: const u8[:]) -> const u8[:] {
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    if i == 0 { return if zh { "查询" } else { "Ask" }; }
    if i == 1 { return if zh { "根" } else { "Root" }; }
    if i == 2 {
        if zh { return "顶级域"; }
        return tld;
    }
    if i == 3 { return if zh { "权威" } else { "Nameserver" }; }
    if i == 4 { return if zh { "应答" } else { "Answer" }; }
    if zh { "缓存" } else { "Cache" }
}

fn step_title(ui: kui_ui::Ui&, i: i64) -> const u8[:] {
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    if i == 0 { return if zh { "向解析器查询" } else { "Ask the resolver" }; }
    if i == 1 { return if zh { "根服务器" } else { "Root server" }; }
    if i == 2 { return if zh { "顶级域服务器" } else { "TLD server" }; }
    if i == 3 { return if zh { "权威域名服务器" } else { "Authoritative nameserver" }; }
    if i == 4 { return if zh { "应答并建立连接" } else { "Answer and connect" }; }
    if zh { "从缓存应答" } else { "Answered from cache" }
}

fn default_node_label(ui: kui_ui::Ui&, i: i64) -> const u8[:] {
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    if i == 0 { return if zh { "浏览器" } else { "Browser" }; }
    if i == 1 { return if zh { "解析器" } else { "Resolver" }; }
    if i == 2 { return if zh { "根服务器" } else { "Root server" }; }
    if i == 3 { return if zh { "顶级域服务器" } else { "TLD server" }; }
    if zh { "权威域名服务器" } else { "Nameserver" }
}

fn default_node_detail(ui: kui_ui::Ui&, i: i64) -> const u8[:] {
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    if i == 0 { return if zh { "需要地址才能建立连接" } else { "Needs an address before it can connect" }; }
    if i == 1 { return if zh { "查询并缓存应答" } else { "Finds and caches the answer" }; }
    if i == 2 { return if zh { "指向顶级域服务器" } else { "Points to top-level domain servers" }; }
    if i == 3 { return if zh { "指向权威域名服务器" } else { "Points to the authoritative nameserver" }; }
    if zh { "保存地址记录" } else { "Holds the address record" }
}

fn resolver_cloudflare_mark(ui: kui_ui::Ui&) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    let orange = kui_ui::rgb(0xf38020);
    var c1 = kui_ui::PathBuilder { .. };
    c1.add_circle(6.2, 8.2, 3.6, 16);
    c1.fill_into(dl, orange);
    var c2 = kui_ui::PathBuilder { .. };
    c2.add_circle(9.8, 7.6, 3.2, 16);
    c2.fill_into(dl, orange);
    var base = kui_ui::PathBuilder { .. };
    base.add_rounded_rect(2.4, 7.8, 10.8, 4.2, 2.0, 2.0);
    base.fill_into(dl, orange);
    kui_ui::canvas_el(ui, 15.0, 14.0, dl.vertices)
}

fn face_u64(ui: kui_ui::Ui&, eid: u64, name: const u8[:], height: f32, r: f32, t: kui::Tone) -> kui_ui::El {
    let p = kui::paint_get();
    let bg, fg = kui::tone_colors(p, t);
    let ring = kui::theme_global().tokens.colors.focus_outline;
    kui_ui::div(ui)
        .id_u64(eid)
        .aria_label(name)
        .role(kgpui::Role.Button)
        .tab_index(0)
        .h(height)
        .flex_none()
        .flex_row()
        .items_center()
        .justify_center()
        .gap(8.0)
        .rounded(r)
        .bg(bg)
        .text_color(fg)
        .text_size(14.0)
        .line_height(19.6)
        .font_medium()
        .whitespace_nowrap()
        .cursor_pointer()
        .focus_ring(ring)
}

fn key_activates(ui: const kui_ui::Ui&, eid: u64) -> bool {
    let key_act = ui.is_focused(eid) && (
        ui.key_pressed_named("Return")
            || ui.key_pressed_named("Enter")
            || ui.key_pressed_named("Space")
            || ui.key_pressed_named(" ")
    );
    ui.was_clicked(eid) || (key_act && !ui.was_clicked_keyboard(eid))
}

fn stage_height_for_width(width: f32) -> f32 {
    let w = max(180.0, width);
    let narrow = w < 640.0;
    let geo_w: f32 = if narrow { 390.0 } else { 1000.0 };
    let geo_h: f32 = if narrow { 676.0 } else { 612.0 };
    geo_h * (w / geo_w)
}

fn render(dr: DnsResolution&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let accent = if dr.options.has_accent { dr.options.accent } else { p.bright };
    let radius = kui::theme_global().tokens.radius.md;
    let reduced = kui::disabled_motion() || ui.reduced_motion;
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let root_id = kui_ui::eid_hash(dr.id_str);
    let scene_id = kui_ui::eid_child(root_id, "dns-scene");
    let play_id = kui_ui::eid_child(root_id, "dns-playback");
    let now = kui_ui::now_secs();

    // Measure actual width from previous frame layout or viewport.
    let prev_b = ui.bounds_of(scene_id);
    var width: f32 = dr.width;
    if prev_b.size.width > 1.0 {
        width = prev_b.size.width;
    } else if width <= 1.0 {
        width = min(ui.viewport_w, 1000.0);
    }
    if width < 180.0 { width = 180.0; }
    dr.width = width;
    let narrow = width < 640.0;
    let geo_w: f32 = if narrow { 390.0 } else { 1000.0 };
    let geo_h: f32 = if narrow { 676.0 } else { 612.0 };
    let scale = width / geo_w;
    let stage_w = width;
    let stage_h = geo_h * scale;

    // Handle hover across the 5 node boxes.
    var cur_hovered: i64 = -1;
    var hi: i64 = 0;
    while hi < 5 {
        let nid = kui_ui::eid_index(kui_ui::eid_child(root_id, "dns-node"), hi);
        if ui.is_hovered(nid) {
            cur_hovered = hi;
        }
        hi += 1;
    }
    dr.hovered = cur_hovered;

    // Handle playback toggle and step scrubber clicks + keyboard navigation.
    if !reduced && dr.options.controls {
        if key_activates(ui, play_id) {
            set_paused(dr, !dr.paused);
        }
    }
    if dr.options.controls {
        var si: i64 = 0;
        while si < 6 {
            let sid = kui_ui::eid_index(kui_ui::eid_child(root_id, "dns-step"), si);
            if key_activates(ui, sid) {
                seek(dr, si);
            }
            if ui.is_focused(sid) {
                var nav_next: i64 = -1;
                if ui.key_pressed_named("Left") { nav_next = if si > 0 { si - 1 } else { 0 }; }
                else if ui.key_pressed_named("Right") { nav_next = if si < 5 { si + 1 } else { 5 }; }
                else if ui.key_pressed_named("Home") { nav_next = 0; }
                else if ui.key_pressed_named("End") { nav_next = 5; }
                if nav_next >= 0 {
                    seek(dr, nav_next);
                    let target_sid = kui_ui::eid_index(kui_ui::eid_child(root_id, "dns-step"), nav_next);
                    ui.set_focus(target_sid);
                    break;
                }
            }
            si += 1;
        }
    }

    // Pace Slide and elapsed advancement.
    let spd = sanitize_speed(dr.options.speed);
    let pace_target: f32 = if dr.paused || reduced || !dr.visible {
        0.0
    } else if dr.hovered >= 0 {
        spd * 0.55
    } else {
        spd
    };
    dr.pace.duration(pace_target, 0.25, reduced);
    let pace_val, pace_active = dr.pace.value(reduced);

    let moving = dr.visible && !reduced && (!dr.paused || pace_val > 0.001 || pace_active);
    if moving {
        if dr.last_secs < 0.0 {
            dr.last_secs = now;
        } else {
            let raw_dt = now - dr.last_secs;
            dr.last_secs = now;
            if raw_dt > 0.0 {
                let dt = if raw_dt > 0.10 { 0.10 } else { raw_dt };
                var next_e = dr.elapsed + dt * (pace_val);
                while next_e >= (MARK_6) { next_e -= MARK_6; }
                while next_e < 0.0 { next_e += MARK_6; }
                dr.elapsed = next_e;
            }
        }
        ui.request_animation_frame();
    } else {
        dr.last_secs = now;
    }

    let eff_time: f32 = if reduced {
        if dr.step >= 0 {
            (mark_at(dr.step) + mark_at(dr.step + 1)) * 0.5
        } else {
            CACHED_T
        }
    } else {
        dr.elapsed as f32
    };

    let frame = snap_at(eff_time);
    let stage = frame.stage;
    let alpha = snap_alpha(frame);
    let tld_buf, base_buf = domains(dr.options.domain);

    // Determine active packet (hidden under reduced motion).
    var pkt_active = false;
    var pkt_route: i64 = 0;
    var pkt_prog: f32 = 0.0;
    var pkt_rev = false;
    let pkt_ans = stage >= 4;
    if !reduced {
        if stage == 0 {
            pkt_active = true;
            pkt_route = 0;
            let raw_f = snap_frac(frame, 0.0, MARK_1 - 0.16);
            pkt_prog = (1.0 - cos(PI_F32 * raw_f)) * 0.5;
        } else if stage >= 1 && stage <= 3 {
            pkt_active = true;
            pkt_route = stage;
            let tt = snap_frac(frame, mark_at(stage), mark_at(stage + 1) - 0.15);
            let tri = 1.0 - abs(2.0 * tt - 1.0);
            pkt_rev = tt >= 0.5;
            pkt_prog = (1.0 - cos(PI_F32 * tri)) * 0.5;
        } else if stage == 4 {
            pkt_active = true;
            pkt_route = 0;
            let raw_f = 1.0 - snap_frac(frame, ANSWER_T + 0.14, CONNECTED_T);
            pkt_rev = true;
            pkt_prog = (1.0 - cos(PI_F32 * raw_f)) * 0.5;
        } else if frame.time >= MARK_5 + 0.14 && frame.time < CACHED_T {
            pkt_active = true;
            pkt_route = 0;
            let tt = snap_frac(frame, MARK_5 + 0.14, CACHED_T);
            let tri = 1.0 - abs(2.0 * tt - 1.0);
            pkt_rev = tt >= 0.5;
            pkt_prog = (1.0 - cos(PI_F32 * tri)) * 0.5;
        }
    }

    var dl = kui_ui::DrawList { .. };

    // 1. Dashed floor shadows connecting platforms.
    var ri: i64 = 0;
    while ri < 4 {
        let na = platform_at(narrow, if ri == 0 { 0 } else { 1 });
        let nz = platform_at(narrow, if ri == 0 { 1 } else { ri + 1 });
        var j: i64 = 0;
        while j < 24 {
            let t0 = (j as f32) / 24.0;
            let t1 = ((j + 1) as f32) / 24.0;
            let fx0 = (na.x + (nz.x - na.x) * t0) * scale;
            let fy0 = (na.y + na.depth + (nz.y + nz.depth - na.y - na.depth) * t0) * scale;
            let fx1 = (na.x + (nz.x - na.x) * t1) * scale;
            let fy1 = (na.y + na.depth + (nz.y + nz.depth - na.y - na.depth) * t1) * scale;
            var g = kui_ui::PathBuilder { .. };
            g.move_to(kgpui::Point { x: fx0, y: fy0 });
            g.line_to(kgpui::Point { x: fx1, y: fy1 });
            g.stroke_into(dl, 1.0, p.ink.opacity(0.07), false);
            j += 2;
        }
        ri += 1;
    }

    // 2. Isometric 3D platforms in painter's back-to-front order [2, 3, 0, 1, 4].
    var ord: i64 = 0;
    while ord < 5 {
        let ni: i64 = if ord == 0 { 2 } else if ord == 1 { 3 } else if ord == 2 { 0 } else if ord == 3 { 1 } else { 4 };
        let n = platform_at(narrow, ni);
        draw_iso_platform(dl, n, scale, p);

        if ni == 1 {
            // Double-stacked Resolver cache deck + elliptical TTL ring (1.0px strokes).
            let upper = Platform { x: n.x, y: n.y - 12.0, half: n.half * 0.58, depth: 12.0, label_y: n.label_y };
            draw_iso_platform(dl, upper, scale, p);
            let rcx = n.x * scale;
            let rcy = (n.y - 12.0) * scale;
            let rx_r = 30.0 * scale;
            let ry_r = 15.0 * scale;

            var ring_bg = kui_ui::PathBuilder { .. };
            var k: i64 = 0;
            while k <= 32 {
                let ang = TAU_F32 * (k) / 32.0 - TAU_F32 * 0.25;
                let px_pt = rcx + cos(ang) * rx_r;
                let py_pt = rcy + sin(ang) * ry_r;
                if k == 0 { ring_bg.move_to(kgpui::Point { x: px_pt, y: py_pt }); }
                else { ring_bg.line_to(kgpui::Point { x: px_pt, y: py_pt }); }
                k += 1;
            }
            ring_bg.stroke_into(dl, 1.0, p.ink.opacity(0.11), true);

            if frame.time >= ANSWER_T {
                let ttl_f = snap_ttl(frame);
                if ttl_f > 0.01 {
                    var ring_fg = kui_ui::PathBuilder { .. };
                    let segs = max(2, floor(ttl_f * 32.0 + 0.5) as i64);
                    var m: i64 = 0;
                    while m <= segs {
                        let ang = TAU_F32 * ttl_f * (m) / (segs) - TAU_F32 * 0.25;
                        let px_pt = rcx + cos(ang) * rx_r;
                        let py_pt = rcy + sin(ang) * ry_r;
                        if m == 0 { ring_fg.move_to(kgpui::Point { x: px_pt, y: py_pt }); }
                        else { ring_fg.line_to(kgpui::Point { x: px_pt, y: py_pt }); }
                        m += 1;
                    }
                    ring_fg.stroke_into(dl, 1.0, accent.opacity(alpha), true);
                }
            }
        } else if ni == 0 {
            let line_cnt: i64 = if frame.time >= CONNECTED_T { 5 } else { 3 };
            let line_op: f32 = if frame.time >= CONNECTED_T { 0.16 } else { 0.09 };
            var j: i64 = 0;
            while j < line_cnt {
                let shift = (j) * n.half * 0.14;
                var ln = kui_ui::PathBuilder { .. };
                ln.move_to(kgpui::Point { x: (n.x - n.half * 0.13 - shift) * scale, y: (n.y - n.half * 0.33 + shift * 0.5) * scale });
                ln.line_to(kgpui::Point { x: (n.x + n.half * 0.64 - shift) * scale, y: (n.y + n.half * 0.055 + shift * 0.5) * scale });
                ln.stroke_into(dl, 1.0, p.ink.opacity(line_op), true);
                j += 1;
            }
        } else {
            draw_dot(dl, (n.x + n.half * 0.8) * scale, (n.y + n.depth * 0.58) * scale, 1.5, p.ink.opacity(0.24));
        }
        ord += 1;
    }

    // 3. Elevated quadratic Bezier arcs (1.0px stroke) + terminal port dots.
    var ai: i64 = 0;
    while ai < 4 {
        let a = route_for(narrow, ai);
        var pb = kui_ui::PathBuilder { .. };
        pb.move_to(kgpui::Point { x: a.sx * scale, y: a.sy * scale });
        pb.quad_to(
            kgpui::Point { x: a.cx * scale, y: a.cy * scale },
            kgpui::Point { x: a.ex * scale, y: a.ey * scale },
        );
        let arc_col = if stage > ai {
            accent.opacity(0.36 * alpha)
        } else if stage == ai && pkt_active {
            accent.opacity(0.55)
        } else {
            p.ink.opacity(0.20)
        };
        pb.stroke_into(dl, 1.0, arc_col, true);

        let port_x = if ai == 0 { a.sx * scale } else { a.ex * scale };
        let port_y = if ai == 0 { a.sy * scale } else { a.ey * scale };
        draw_dot(dl, port_x, port_y, 2.4, p.ink.opacity(0.30));
        draw_dot(dl, port_x, port_y, 1.1, p.panel);
        ai += 1;
    }

    // 4. Traveling packet with constant-arc-length 5-dot comet trail (delta 0.009, (6-i)*0.1) & floor shadow.
    var pkt_x: f32 = 0.0;
    var pkt_y: f32 = 0.0;
    if pkt_active {
        let a = route_for(narrow, pkt_route);
        let raw_x, raw_y = route_at(a, pkt_prog);
        pkt_x = raw_x * scale;
        pkt_y = raw_y * scale;
        let floor_y = a.sy + (a.ey - a.sy) * pkt_prog + 25.0;
        let sh_r = max(1.4, min(3.8, 3.8 - abs(floor_y - raw_y) * 0.02));
        draw_dot(dl, pkt_x, floor_y * scale, sh_r, p.ink.opacity(0.14));

        var ti: i64 = 5;
        while ti >= 1 {
            let dir: f32 = if pkt_rev { 1.0 } else { -1.0 };
            let tp = clamp01(pkt_prog + (ti) * 0.009 * dir);
            let tx_raw, ty_raw = route_at(a, tp);
            draw_dot(dl, tx_raw * scale, ty_raw * scale, 2.2, accent.opacity(((6 - ti)) * 0.10));
            ti -= 1;
        }
        draw_dot(dl, pkt_x, pkt_y, 3.5, accent);
    }

    // Compute label positions (for node boxes & packet tag collision-fade).
    let label_w: f32 = if narrow { min(176.0, stage_w * 0.46) } else { 196.0 };
    var label_lefts: f32[5] = [0.0, 0.0, 0.0, 0.0, 0.0];
    var label_tops: f32[5] = [0.0, 0.0, 0.0, 0.0, 0.0];
    var li: i64 = 0;
    while li < 5 {
        let n = platform_at(narrow, li);
        label_lefts[li] = max(0.0, min(n.x * scale - label_w * 0.5, stage_w - label_w));
        var ly = n.label_y * scale;
        if narrow && li == 0 {
            let plat_top = (n.y - n.half * 0.5) * scale;
            ly = min(ly, max(0.0, plat_top - 58.0));
        }
        label_tops[li] = ly;
        li += 1;
    }

    // Build rich accessible scene label.
    var scene_aria: u8[..256] = [];
    if dr.options.label.len > 0 {
        append_str256(scene_aria, dr.options.label);
    } else {
        append_str256(scene_aria, if zh { "DNS 解析：" } else { "DNS resolution for " });
        append_str256(scene_aria, dr.options.domain);
        append_str256(scene_aria, " → ");
        append_str256(scene_aria, dr.options.address);
        append_str256(scene_aria, " · ");
        append_str256(scene_aria, step_title(ui, stage));
    }

    var scene = kui_ui::div(ui)
        .id_u64(scene_id)
        .role(kgpui::Role.Image)
        .aria_label(scene_aria)
        .relative().w_full().h(stage_h).flex_none()
        .child(
            kui_ui::div(ui).absolute().left(0.0).top(0.0)
                .child(kui_ui::canvas_el(ui, stage_w, stage_h, dl.vertices))
        );

    // Pre-format dynamic node status strings.
    var s0_buf: u8[..128] = [];
    if frame.time >= CACHED_T {
        append_str(s0_buf, if zh { "连接耗时 " } else { "Connected in " });
        append_int(s0_buf, dr.options.cached_ms);
        append_str(s0_buf, " ms");
    } else if frame.time >= CONNECTED_T {
        append_str(s0_buf, if zh { "连接耗时 " } else { "Connected in " });
        append_int(s0_buf, dr.options.lookup_ms);
        append_str(s0_buf, " ms");
    } else {
        let ms = floor((dr.options.lookup_ms) * snap_frac(frame, 0.36, 9.6) + 0.5) as i64;
        append_str(s0_buf, if zh { "解析中 " } else { "Resolving " });
        append_int(s0_buf, ms);
        append_str(s0_buf, " ms");
    }

    var s1_buf: u8[..128] = [];
    if frame.time >= EXPIRE_T { append_str(s1_buf, if zh { "已过期" } else { "Expired" }); }
    else if frame.time >= HIT_T { append_str(s1_buf, if zh { "命中缓存" } else { "Cache hit" }); }
    else if frame.time >= ANSWER_T { append_str(s1_buf, if zh { "应答已缓存" } else { "Answer cached" }); }
    else if frame.time >= MARK_3 { append_str(s1_buf, if zh { "查询权威服务器" } else { "Asking nameserver" }); }
    else if frame.time >= MARK_2 {
        append_str(s1_buf, if zh { "查询 " } else { "Asking " });
        append_str(s1_buf, tld_buf);
    }
    else if frame.time >= MARK_1 + 0.06 { append_str(s1_buf, if zh { "查询根服务器" } else { "Asking root" }); }
    else if frame.time >= 1.7 { append_str(s1_buf, if zh { "尚未缓存" } else { "Not cached" }); }
    else { append_str(s1_buf, if zh { "等待" } else { "Waiting" }); }

    var s2_buf: u8[..128] = [];
    if stage >= 2 {
        append_str(s2_buf, if zh { "转向 " } else { "Try " });
        append_str(s2_buf, tld_buf);
    } else {
        append_str(s2_buf, if zh { "查询中" } else { "Looking up" });
    }

    var ns_meta_buf: u8[..128] = [];
    append_str(ns_meta_buf, "ns1.");
    append_str(ns_meta_buf, base_buf);

    var tld_meta_buf: u8[..128] = [];
    append_str(tld_meta_buf, tld_buf);
    append_str(tld_meta_buf, " registry");

    var s3_buf: u8[..128] = [];
    if stage >= 3 {
        append_str(s3_buf, if zh { "转向 " } else { "Try " });
        append_str(s3_buf, ns_meta_buf);
    } else {
        append_str(s3_buf, if zh { "查询中" } else { "Looking up" });
    }

    var s4_buf: u8[..128] = [];
    if stage >= 4 {
        append_str(s4_buf, dr.options.address);
    } else {
        append_str(s4_buf, if zh { "查询中" } else { "Looking up" });
    }

    let show_meta = narrow || width >= 720.0;

    // 5. Render the 5 interactive node hit boxes, readouts & Resolver cache card.
    var ni: i64 = 0;
    while ni < 5 {
        let n = platform_at(narrow, ni);
        let cfg = dr.options.nodes[ni];
        let nid = kui_ui::eid_index(kui_ui::eid_child(root_id, "dns-node"), ni);
        let is_hov = dr.hovered == ni;
        let show_status = ni < 2 || stage >= ni - 1;
        let ready = if ni == 0 {
            frame.time >= CONNECTED_T
        } else if ni == 1 {
            frame.time >= ANSWER_T && !frame.expired
        } else if ni == 4 {
            stage >= 4
        } else {
            false
        };

        let def_meta: const u8[:] = if ni == 0 {
            dr.options.domain
        } else if ni == 1 {
            "1.1.1.1"
        } else if ni == 2 {
            "a.root-servers.net"
        } else if ni == 3 {
            tld_meta_buf
        } else {
            ns_meta_buf
        };
        let meta_txt: const u8[:] = if cfg.meta.len > 0 { cfg.meta } else { def_meta };
        let title_txt: const u8[:] = if cfg.label.len > 0 { cfg.label } else { default_node_label(ui, ni) };
        let detail_txt: const u8[:] = if cfg.detail.len > 0 { cfg.detail } else { default_node_detail(ui, ni) };
        let node_col = if cfg.has_color { cfg.color } else { accent };

        let stat_txt: const u8[:] = if ni == 0 {
            s0_buf
        } else if ni == 1 {
            s1_buf
        } else if ni == 2 {
            s2_buf
        } else if ni == 3 {
            s3_buf
        } else {
            s4_buf
        };

        var title_row = kui_ui::div(ui).flex().items_center().justify_center().gap(4.0);
        if cfg.custom_mark == 1 {
            title_row = title_row.child(resolver_cloudflare_mark(ui));
        } else if cfg.has_icon {
            title_row = title_row.child(kui::glyph_icon(ui, cfg.icon, 13.0, if cfg.has_color { cfg.color } else { p.secondary }));
        }
        title_row = title_row.child(
            kui_ui::div(ui)
                .text_size(13.0).line_height(17.0).font_medium()
                .text_color(if is_hov { node_col } else { p.ink })
                .whitespace_nowrap()
                .text(title_txt)
        );

        let plat_top = (n.y - n.half * 0.5) * scale;
        let box_top = min(plat_top, label_tops[ni]);
        let pad_top = max(0.0, label_tops[ni] - box_top);

        var col = kui_ui::div(ui)
            .id_u64(nid)
            .absolute().left(label_lefts[ni]).top(box_top).w(label_w)
            .pt(pad_top)
            .flex().flex_col().items_center().gap(2.0);

        if is_hov {
            col = col.child(
                kui_ui::div(ui)
                    .absolute().left(0.0).right(0.0).top(-13.0)
                    .flex().justify_center()
                    .child(
                        kui_ui::div(ui)
                            .text_size(10.0).line_height(13.0)
                            .text_color(p.secondary).text_center()
                            .whitespace_nowrap()
                            .text(detail_txt)
                    )
            );
        }

        col = col.child(title_row);

        if show_meta {
            col = col.child(
                kui_ui::div(ui)
                    .text_size(11.0).line_height(14.0).font_mono()
                    .text_color(p.secondary).whitespace_nowrap()
                    .text(meta_txt)
            );
        }

        if show_status {
            col = col.child(
                kui_ui::div(ui)
                    .flex().items_center().gap(4.0)
                    .px_pad(6.0).h(18.0)
                    .rounded(6.0).border_1()
                    .border_color(if ready { p.success.opacity(0.45) } else { p.line })
                    .bg(p.panel)
                    .child(kui_ui::div(ui).w(4.5).h(4.5).flex_none().rounded(999.0).bg(if ready { p.success } else { p.faint.opacity(0.65) }))
                    .child(
                        kui_ui::div(ui)
                            .text_size(10.5).line_height(14.0)
                            .text_color(if ready { p.ink } else { p.secondary })
                            .whitespace_nowrap()
                            .text(stat_txt)
                    )
            );
        }

        // Resolver cache entry card when answer is cached (stage >= 4).
        if ni == 1 && frame.time >= ANSWER_T {
            var ttl_buf: u8[..128] = [];
            if frame.expired {
                append_str(ttl_buf, if zh { "已过期" } else { "Expired" });
            } else {
                append_str(ttl_buf, "TTL ");
                let rem_s = ceil((dr.options.ttl as f64) * (snap_ttl(frame))) as i64;
                append_int(ttl_buf, rem_s);
                append_str(ttl_buf, " s");
            }
            var a_rec_buf: u8[..128] = [];
            append_str(a_rec_buf, "A ");
            append_str(a_rec_buf, dr.options.address);

            let card_w: f32 = if narrow { 152.0 } else { 184.0 };
            col = col.child(
                kui_ui::div(ui)
                    .mt(5.0).w(card_w).px_pad(8.0).py_pad(5.0)
                    .rounded(8.0).border_1().border_color(p.line)
                    .bg(p.panel).opacity(alpha)
                    .flex().flex_col().gap(2.0)
                    .child(
                        kui_ui::div(ui)
                            .text_size(10.5).line_height(13.0)
                            .text_color(p.secondary).truncate()
                            .text(dr.options.domain)
                    )
                    .child(
                        kui_ui::div(ui)
                            .w_full().flex().items_center().justify_between().gap(4.0)
                            .child(
                                kui_ui::div(ui)
                                    .text_size(10.5).font_mono().font_medium()
                                    .text_color(p.ink).whitespace_nowrap()
                                    .text(a_rec_buf)
                            )
                            .child(
                                kui_ui::div(ui)
                                    .text_size(10.5).font_mono()
                                    .text_color(p.secondary)
                                    .whitespace_nowrap()
                                    .text(ttl_buf)
                            )
                    )
            );
        }

        scene = scene.child(col);
        ni += 1;
    }

    // 6. Floating DNS record packet tag with collision-fade against all 5 node label rects.
    if pkt_active {
        var rec_buf: u8[..128] = [];
        if pkt_ans && pkt_rev {
            append_str(rec_buf, "A ");
            append_str(rec_buf, dr.options.address);
        } else if pkt_rev && pkt_route == 1 {
            append_str(rec_buf, "NS ");
            append_str(rec_buf, tld_buf);
        } else if pkt_rev && pkt_route == 2 {
            append_str(rec_buf, "NS ");
            append_str(rec_buf, ns_meta_buf);
        } else if pkt_rev && pkt_route == 3 {
            append_str(rec_buf, "A ");
            append_str(rec_buf, dr.options.address);
        } else {
            append_str(rec_buf, "A? ");
            append_str(rec_buf, dr.options.domain);
        }

        let tag_w = max(92.0, min(142.0, stage_w * 0.37));
        let tag_h: f32 = 22.0;
        let tag_x = max(4.0, min(pkt_x - tag_w * 0.5, stage_w - tag_w - 4.0));
        let y_off: f32 = if narrow && pkt_route == 0 { 11.0 } else { -31.0 };
        let tag_y = max(4.0, min(pkt_y + y_off, stage_h - tag_h - 4.0));

        // Collision fade against all 5 node label rects.
        var tag_alpha: f32 = 1.0;
        var ci: i64 = 0;
        while ci < 5 {
            let lx0 = label_lefts[ci];
            let lx1 = lx0 + label_w;
            let ly0 = label_tops[ci];
            let lh: f32 = if ci == 1 && frame.time >= ANSWER_T { 122.0 } else { 56.0 };
            let ly1 = ly0 + lh;

            let dx: f32 = if tag_x + tag_w < lx0 {
                lx0 - (tag_x + tag_w)
            } else if tag_x > lx1 {
                tag_x - lx1
            } else {
                0.0
            };
            let dy: f32 = if tag_y + tag_h < ly0 {
                ly0 - (tag_y + tag_h)
            } else if tag_y > ly1 {
                tag_y - ly1
            } else {
                0.0
            };
            let clear = clamp01(max(dx, dy) / 7.0);
            if clear < tag_alpha { tag_alpha = clear; }
            ci += 1;
        }

        if tag_alpha > 0.02 {
            scene = scene.child(
                kui_ui::div(ui)
                    .absolute().left(tag_x).top(tag_y).w(tag_w).h(tag_h)
                    .px_pad(7.0).rounded(6.0).border_1().border_color(p.line)
                    .bg(p.panel).opacity(tag_alpha)
                    .flex().items_center().justify_center()
                    .child(
                        kui_ui::div(ui)
                            .text_size(11.0).line_height(14.0).font_medium()
                            .text_color(p.ink).truncate()
                            .text(rec_buf)
                    )
            );
        }
    }

    var root = kui_ui::div(ui)
        .id_u64(root_id)
        .w_full().min_w(0.0)
        .flex().flex_col().items_center().gap(10.0)
        .text_color(p.ink)
        .child(scene);

    // 7. Interactive 6-stage scrubber + play/pause control.
    if dr.options.controls {
        var play_btn = face_u64(
            ui,
            play_id,
            if dr.paused { if zh { "播放" } else { "Play" } } else { if zh { "暂停" } else { "Pause" } },
            32.0,
            16.0,
            kui::Tone.Surface,
        )
            .w(32.0).h(32.0).flex_none().rounded(999.0)
            .border_1().border_color(p.line)
            .aria_toggled(if dr.paused { kgpui::Toggled.True } else { kgpui::Toggled.False })
            .child(kui::glyph_icon(ui, if dr.paused { kui::Glyph.Play } else { kui::Glyph.Pause }, 14.0, p.secondary));
        if reduced {
            play_btn = play_btn.opacity(0.5).tab_index(-1);
        }

        var step_row = kui_ui::div(ui)
            .id_u64(kui_ui::eid_child(root_id, "dns-steps"))
            .role(kgpui::Role.Group)
            .aria_label(if zh { "解析阶段" } else { "Resolution stages" })
            .flex().flex_1().min_w(0.0).items_center().gap(6.0);

        var si: i64 = 0;
        while si < 6 {
            let sid = kui_ui::eid_index(kui_ui::eid_child(root_id, "dns-step"), si);
            let active = stage == si;
            let done = stage > si;
            let fill_frac: f32 = if done {
                1.0
            } else if active {
                snap_frac(frame, mark_at(si), mark_at(si + 1))
            } else {
                0.0
            };

            var step_aria: u8[..128] = [];
            append_str(step_aria, if zh { "第 " } else { "Step " });
            append_int(step_aria, si + 1);
            append_str(step_aria, "/6 · ");
            append_str(step_aria, step_title(ui, si));

            var btn = face_u64(ui, sid, step_aria, 44.0, radius, kui::Tone.Clear)
                .flex_1().min_w(0.0).h(44.0)
                .flex().flex_col().items_center().justify_center().gap(5.0)
                .aria_toggled(if active { kgpui::Toggled.True } else { kgpui::Toggled.False });

            if !narrow {
                btn = btn.child(
                    kui_ui::div(ui)
                        .text_size(12.0).line_height(15.0)
                        .text_color(if active { p.ink } else { p.faint })
                        .whitespace_nowrap().truncate()
                        .text(step_short_label(ui, si, tld_buf))
                );
            }

            btn = btn.child(
                kui_ui::div(ui)
                    .w_full().h(2.0).rounded(999.0).bg(p.line).overflow_hidden()
                    .child(kui_ui::div(ui).h_full().w_pct(fill_frac).rounded(999.0).bg(accent))
            );
            step_row = step_row.child(btn);
            si += 1;
        }

        root = root.child(
            kui_ui::div(ui)
                .w_full().max_w(640.0)
                .flex().items_center().gap(10.0)
                .child(play_btn)
                .child(step_row)
        );
    }

    // 8. Bilingual active stage narration caption.
    if dr.options.caption {
        var cap_buf: u8[..256] = [];
        if stage == 0 {
            if zh {
                append_str256(cap_buf, "浏览器询问解析器 ");
                append_str256(cap_buf, dr.options.domain);
                append_str256(cap_buf, " 的地址。缓存里还没有，于是解析器开始向层级树查询。");
            } else {
                append_str256(cap_buf, "The browser asks the resolver for ");
                append_str256(cap_buf, dr.options.domain);
                append_str256(cap_buf, ". Nothing is cached yet, so the resolver walks the hierarchy.");
            }
        } else if stage == 1 {
            if zh {
                append_str256(cap_buf, "根服务器不知道这个地址，但它知道谁负责 ");
                append_str256(cap_buf, tld_buf);
                append_str256(cap_buf, " 域名，返回了指向顶级域服务器的记录。");
            } else {
                append_str256(cap_buf, "A root server does not hold the address, but it knows who runs ");
                append_str256(cap_buf, tld_buf);
                append_str256(cap_buf, " and refers the resolver there.");
            }
        } else if stage == 2 {
            if zh {
                append_str256(cap_buf, tld_buf);
                append_str256(cap_buf, " 顶级域服务器查到了 ");
                append_str256(cap_buf, base_buf);
                append_str256(cap_buf, " 的权威域名服务器，将解析器指向 ");
                append_str256(cap_buf, ns_meta_buf);
                append_str256(cap_buf, "。");
            } else {
                append_str256(cap_buf, "The ");
                append_str256(cap_buf, tld_buf);
                append_str256(cap_buf, " TLD server knows which nameserver speaks for ");
                append_str256(cap_buf, base_buf);
                append_str256(cap_buf, " and points to ");
                append_str256(cap_buf, ns_meta_buf);
                append_str256(cap_buf, ".");
            }
        } else if stage == 3 {
            if zh {
                append_str256(cap_buf, "权威域名服务器保存着域名的实际记录，将地址 ");
                append_str256(cap_buf, dr.options.address);
                append_str256(cap_buf, " 与 TTL ");
                append_int256(cap_buf, dr.options.ttl);
                append_str256(cap_buf, " 秒一起返回。");
            } else {
                append_str256(cap_buf, "The authoritative nameserver holds the record and returns ");
                append_str256(cap_buf, dr.options.address);
                append_str256(cap_buf, " with a ");
                append_int256(cap_buf, dr.options.ttl);
                append_str256(cap_buf, "-second TTL.");
            }
        } else if stage == 4 {
            if zh {
                append_str256(cap_buf, "解析器缓存这条应答，并在 ");
                append_int256(cap_buf, dr.options.lookup_ms);
                append_str256(cap_buf, " ms 后返回给浏览器。现在浏览器可以直接连向 ");
                append_str256(cap_buf, dr.options.address);
                append_str256(cap_buf, "。");
            } else {
                append_str256(cap_buf, "The resolver caches the answer and hands it back in ");
                append_int256(cap_buf, dr.options.lookup_ms);
                append_str256(cap_buf, " ms. The browser can now connect to ");
                append_str256(cap_buf, dr.options.address);
                append_str256(cap_buf, ".");
            }
        } else {
            if zh {
                append_str256(cap_buf, "下一次查询直接命中缓存，耗时仅 ");
                append_int256(cap_buf, dr.options.cached_ms);
                append_str256(cap_buf, " ms，不再经过上级服务器，直到 TTL 到期重新查询。");
            } else {
                append_str256(cap_buf, "The next lookup hits the cache in ");
                append_int256(cap_buf, dr.options.cached_ms);
                append_str256(cap_buf, " ms without touching the hierarchy, until the TTL expires.");
            }
        }

        root = root.child(
            kui_ui::div(ui)
                .w_full().max_w(640.0).min_h(66.0)
                .flex().flex_col().gap(2.0)
                .child(
                    kui_ui::div(ui)
                        .text_size(13.0).line_height(18.0).font_medium()
                        .text_color(p.ink)
                        .text(step_title(ui, stage))
                )
                .child(
                    kui_ui::div(ui)
                        .text_size(13.0).line_height(18.0)
                        .text_color(p.secondary)
                        .text(cap_buf)
                )
        );
    }

    root
}

struct DnsDemoState {
    elapsed: f64 = 0.0,
    paused: bool = false,
    visible: bool = true,
    step: i64 = -1,
    hovered: i64 = -1,
    pace: kui_ui::Slide = kui_ui::Slide {},
    last_secs: f64 = -1.0,
    width: f32 = 0.0,
    initialized: bool = false,
}

var demo_dr: DnsDemoState = DnsDemoState {};

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    var opts = DnsResolutionOptions {};
    with_node(opts, DnsNodeKind.Resolver, DnsNode { custom_mark: 1 });
    var dr = new_with_options(opts, "dns-resolution");
    if demo_dr.initialized {
        dr.elapsed = demo_dr.elapsed;
        dr.paused = demo_dr.paused;
        dr.visible = demo_dr.visible;
        dr.step = demo_dr.step;
        dr.hovered = demo_dr.hovered;
        dr.pace = demo_dr.pace;
        dr.last_secs = demo_dr.last_secs;
        dr.width = demo_dr.width;
    }
    let rendered = render(dr, ui);
    demo_dr.initialized = true;
    demo_dr.elapsed = dr.elapsed;
    demo_dr.paused = dr.paused;
    demo_dr.visible = dr.visible;
    demo_dr.step = dr.step;
    demo_dr.hovered = dr.hovered;
    demo_dr.pace = dr.pace;
    demo_dr.last_secs = dr.last_secs;
    demo_dr.width = dr.width;
    let narrow = ui.viewport_w < 640.0;
    kui_ui::div(ui)
        .w_full().min_w(0.0)
        .px_pad(if narrow { 16.0 } else { 24.0 })
        .py_pad(44.0)
        .flex().justify_center()
        .child(
            kui_ui::div(ui)
                .w_full().min_w(0.0)
                .max_w(if narrow { 544.0 } else { 1000.0 })
                .child(rendered)
        )
}
