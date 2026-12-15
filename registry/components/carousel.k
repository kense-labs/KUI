// Carousel — Centered scaled slide viewport with velocity drag/flick, indicator pills,
// hover/focus-pausing rotation, and native keyboard navigation.
// Source-to-source pure-K port of KUI `components/carousel.rs` and `extra_story/media.rs`.

namespace kui_carousel;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.draw;
import engine.path;
import engine.state;
import engine.element;
import foundation.init;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;

let SLIDE_GAP: f32 = 16.0;

struct CarouselSlide {
    name: const u8[:] = "",
    has_detail: bool = false,
    detail: const u8[:] = "",
    has_price: bool = false,
    price: const u8[:] = "",
    art_id: i64 = -1,
}

fn slide_new(name: const u8[:], art_id: i64 = -1) -> CarouselSlide {
    CarouselSlide { name: name, art_id: art_id, .. }
}

fn slide_with_detail(s: CarouselSlide, detail: const u8[:]) -> CarouselSlide {
    CarouselSlide { has_detail: true, detail: detail, ..s }
}

fn slide_with_price(s: CarouselSlide, price: const u8[:]) -> CarouselSlide {
    CarouselSlide { has_price: true, price: price, ..s }
}

struct CarouselChanged {
    changed: bool = false,
    index: i64 = 0,
}

// One slide is 80% of the carousel by default, never wider than 340px.
fn slide_width(container: f32, has_fixed: bool, fixed: f32) -> f32 {
    if has_fixed { return max(1.0, fixed); }
    kui_ui::clampf(container * 0.8, 1.0, 340.0)
}

fn slide_step(container: f32, has_fixed: bool, fixed: f32) -> f32 {
    slide_width(container, has_fixed, fixed) + SLIDE_GAP
}

// Height of a slide caption: 20px title row, 1px gap, 16.8px detail row.
fn caption_height(has_detail: bool) -> f32 {
    if has_detail { 37.8 } else { 20.0 }
}

struct Carousel {
    id_str: const u8[:] = "carousel",
    label: const u8[:] = "Carousel",
    previous_label: const u8[:] = "Previous slide",
    next_label: const u8[:] = "Next slide",
    start_label: const u8[:] = "Start slide rotation",
    pause_label: const u8[:] = "Pause slide rotation",
    has_slide_fixed: bool = false,
    slide_fixed: f32 = 256.0,
    has_interval: bool = false,
    interval_secs: f32 = 5.0,
    rotating: bool = false,
    drain_from: f64 = -1.0,
    frozen: f32 = 0.0,
    hold: bool = false,
    index: i64 = 0,
    prev_index: i64 = 0,
    position: kui_ui::Slide = kui_ui::Slide {},
    dot_in: kui_ui::Slide = kui_ui::Slide {},
    dot_out: kui_ui::Slide = kui_ui::Slide {},
    dragging: bool = false,
    drag_start_x: f32 = 0.0,
    drag_origin: f32 = 0.0,
    drag_last_x: f32 = 0.0,
    drag_last_time: f64 = 0.0,
    drag_speed: f32 = 0.0,
    drag_moved: bool = false,
    changed: bool = false,
    slides: CarouselSlide[>..] = [],
}

fn new(label: const u8[:] = "Carousel", id: const u8[:] = "carousel") -> Carousel {
    Carousel {
        id_str: id,
        label: label,
        position: kui_ui::slide_new(0.0),
        dot_in: kui_ui::slide_new(22.0),
        dot_out: kui_ui::slide_new(6.0),
        ..
    }
}

fn add_slide(c: Carousel&, s: CarouselSlide) {
    c.slides.push(s);
}

fn with_index(c: Carousel&, idx: i64) {
    let max_i = max(0, c.slides.len - 1);
    let clamped = clamp(idx, 0, max_i);
    c.index = clamped;
    c.prev_index = clamped;
    c.position.reset(clamped);
}

fn with_action_labels(c: Carousel&, prev_lbl: const u8[:], next_lbl: const u8[:]) {
    c.previous_label = prev_lbl;
    c.next_label = next_lbl;
}

fn with_rotation_labels(c: Carousel&, start_lbl: const u8[:], pause_lbl: const u8[:]) {
    c.start_label = start_lbl;
    c.pause_label = pause_lbl;
}

fn with_slide_width(c: Carousel&, width: f32) {
    c.has_slide_fixed = true;
    c.slide_fixed = max(1.0, width);
}

fn with_interval(c: Carousel&, secs: f32) {
    c.has_interval = true;
    c.interval_secs = max(0.5, secs);
}

fn autoplay(c: Carousel&) {
    if c.has_interval {
        c.rotating = true;
        c.frozen = 0.0;
        c.drain_from = kui_ui::now_secs();
    }
}

fn index(c: const Carousel&) -> i64 { c.index }
fn is_rotating(c: const Carousel&) -> bool { c.rotating }

fn restart_drain(c: Carousel&, now: f64) {
    c.frozen = 0.0;
    if c.rotating && !c.hold {
        c.drain_from = now;
    } else {
        c.drain_from = -1.0;
    }
}

fn drain_progress(c: const Carousel&, now: f64) -> f32 {
    if !c.has_interval || !c.rotating { return 0.0; }
    if c.hold || c.drain_from < 0.0 { return c.frozen; }
    let elapsed = max(0.0, (now - c.drain_from) as f32);
    kui_ui::clamp01(elapsed / max(0.5, c.interval_secs))
}

fn set_hold(c: Carousel&, hold: bool, now: f64) {
    if hold == c.hold { return; }
    if hold {
        c.frozen = drain_progress(c, now);
        c.drain_from = -1.0;
    } else if c.has_interval && c.rotating {
        c.drain_from = now - (c.frozen * c.interval_secs);
    }
    c.hold = hold;
}

fn set_index(c: Carousel&, idx: i64, reduced: bool) {
    if c.slides.len == 0 { return; }
    let target = clamp(idx, 0, c.slides.len - 1);
    c.dragging = false;
    if target != c.index {
        c.prev_index = c.index;
        c.dot_in.reset(6.0);
        c.dot_out.reset(22.0);
        c.dot_in.duration(22.0, 0.30, reduced);
        c.dot_out.duration(6.0, 0.30, reduced);
        c.position.duration(target, 0.75, reduced);
        c.index = target;
        c.restart_drain(kui_ui::now_secs());
        c.changed = true;
    }
}

fn set_rotating(c: Carousel&, rotating: bool) {
    if rotating && !c.has_interval { return; }
    if c.rotating == rotating { return; }
    c.rotating = rotating;
    if rotating {
        c.frozen = 0.0;
        c.drain_from = if c.hold { -1.0 } else { kui_ui::now_secs() };
    } else {
        c.frozen = 0.0;
        c.drain_from = -1.0;
    }
}

fn render_arrow_glyph(ui: kui_ui::Ui&, left_dir: bool, col: kgpui::Hsla) -> kui_ui::El {
    // Exact Glyph.Arrow (viewBox 24: M5 12 L19 12 M13 6 L19 12 L13 18), rotated PI for left
    if !left_dir {
        return kui::glyph_icon(ui, kui::Glyph.Arrow, 16.0, col);
    }
    let rev_svg: const u8[:] = "<path d=\"M19 12 L5 12 M11 18 L5 12 L11 6\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>";
    kui_ui::svg_el(ui, rev_svg, 16.0, 24.0, col)
}

// --- Demo product vector artwork (used only by art_id >= 0) ---

fn fill_r(dl: kui_ui::DrawList&, pb: kui_ui::PathBuilder&, x: f32, y: f32, w: f32, h: f32, col: kgpui::Hsla) {
    pb.reset();
    pb.add_rect(x, y, w, h);
    pb.fill_into(dl, col);
}

fn fill_rr(dl: kui_ui::DrawList&, pb: kui_ui::PathBuilder&, x: f32, y: f32, w: f32, h: f32, r: f32, col: kgpui::Hsla) {
    pb.reset();
    pb.add_rounded_rect(x, y, w, h, r, r);
    pb.fill_into(dl, col);
}

fn render_product_art(ui: kui_ui::Ui&, art_id: i64, s: f32, p: kui::Paint) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    if art_id == 0 {
        fill_r(dl, pb, 0.0, 0.0, s, s * 0.70, kui_ui::rgb(0xe6dfd4));
        fill_r(dl, pb, 0.0, s * 0.70, s, s * 0.30, kui_ui::rgb(0xcbbca9));
        fill_rr(dl, pb, s * 0.22, s * 0.77, s * 0.56, s * 0.09, s * 0.045, kui_ui::rgba(0x4a392a2e));
        let oak = kui_ui::rgb(0xa37547);
        let oak_dark = kui_ui::rgb(0x7c5531);
        fill_rr(dl, pb, s * 0.28, s * 0.28, s * 0.44, s * 0.16, 6.0, oak);
        fill_r(dl, pb, s * 0.29, s * 0.28, s * 0.05, s * 0.52, oak_dark);
        fill_r(dl, pb, s * 0.66, s * 0.28, s * 0.05, s * 0.52, oak_dark);
        fill_rr(dl, pb, s * 0.22, s * 0.48, s * 0.56, s * 0.045, 4.0, oak);
        fill_rr(dl, pb, s * 0.26, s * 0.55, s * 0.48, s * 0.11, 5.0, kui_ui::rgb(0xd8c39f));
        var wi: i64 = 0;
        while wi < 6 {
            let x = s * (0.30 + wi * 0.07);
            fill_r(dl, pb, x, s * 0.56, 1.5, s * 0.09, kui_ui::rgba(0x8c704844));
            wi += 1;
        }
        fill_r(dl, pb, s * 0.25, s * 0.52, s * 0.05, s * 0.30, oak);
        fill_r(dl, pb, s * 0.70, s * 0.52, s * 0.05, s * 0.30, oak);
    } else if art_id == 1 {
        fill_r(dl, pb, 0.0, 0.0, s, s * 0.72, kui_ui::rgb(0x2a292b));
        fill_r(dl, pb, 0.0, s * 0.72, s, s * 0.28, kui_ui::rgb(0x413c38));
        fill_rr(dl, pb, s * 0.12, s * 0.08, s * 0.76, s * 0.76, s * 0.38, kui_ui::rgba(0xffdfb020));
        fill_rr(dl, pb, s * 0.22, s * 0.16, s * 0.56, s * 0.56, s * 0.28, kui_ui::rgba(0xffe9c234));
        fill_rr(dl, pb, s * 0.35, s * 0.60, s * 0.30, s * 0.18, 6.0, kui_ui::rgb(0xc7baaa));
        fill_r(dl, pb, s * 0.42, s * 0.56, s * 0.16, s * 0.045, kui_ui::rgb(0xb89352));
        fill_rr(dl, pb, s * 0.28, s * 0.21, s * 0.44, s * 0.37, s * 0.22, kui_ui::rgb(0xfbf5e8));
        fill_rr(dl, pb, s * 0.33, s * 0.25, s * 0.16, s * 0.12, s * 0.06, kui_ui::rgba(0xffffffc8));
    } else if art_id == 2 {
        fill_r(dl, pb, 0.0, 0.0, s, s, kui_ui::rgb(0xd8d2c8));
        fill_rr(dl, pb, s * 0.16, s * 0.24, s * 0.68, s * 0.54, 12.0, kui_ui::rgb(0xcabca7));
        fill_rr(dl, pb, s * 0.18, s * 0.32, s * 0.64, s * 0.42, 10.0, kui_ui::rgb(0xdccfbc));
        fill_rr(dl, pb, s * 0.20, s * 0.42, s * 0.60, s * 0.30, 8.0, kui_ui::rgb(0xe7ddcd));
        fill_r(dl, pb, s * 0.20, s * 0.41, s * 0.60, 2.0, kui_ui::rgba(0x7c6d5938));
        fill_r(dl, pb, s * 0.20, s * 0.55, s * 0.60, 2.0, kui_ui::rgba(0x7c6d5928));
        var fi: i64 = 0;
        while fi < 14 {
            let x = s * (0.22 + fi * 0.042);
            fill_r(dl, pb, x, s * 0.72, 2.0, s * 0.08, kui_ui::rgb(0xb8aa95));
            fi += 1;
        }
    } else if art_id == 3 {
        fill_r(dl, pb, 0.0, 0.0, s, s * 0.74, kui_ui::rgb(0xdde4e6));
        fill_r(dl, pb, 0.0, s * 0.74, s, s * 0.26, kui_ui::rgb(0xc6cfd1));
        fill_rr(dl, pb, s * 0.33, s * 0.76, s * 0.34, s * 0.06, s * 0.03, kui_ui::rgba(0x28384226));
        fill_rr(dl, pb, s * 0.41, s * 0.20, s * 0.18, s * 0.18, 6.0, kui_ui::rgba(0x9fb8c4aa));
        fill_rr(dl, pb, s * 0.33, s * 0.34, s * 0.34, s * 0.44, 18.0, kui_ui::rgba(0x88aab8aa));
        fill_rr(dl, pb, s * 0.35, s * 0.50, s * 0.30, s * 0.26, 14.0, kui_ui::rgba(0x6c96a89a));
        var ri: i64 = 0;
        while ri < 6 {
            let rx = s * (0.37 + ri * 0.048);
            fill_r(dl, pb, rx, s * 0.37, 2.0, s * 0.38, kui_ui::rgba(0xffffff78));
            ri += 1;
        }
        fill_rr(dl, pb, s * 0.40, s * 0.18, s * 0.20, s * 0.04, 3.0, kui_ui::rgba(0xffffffb8));
    } else if art_id == 4 {
        fill_r(dl, pb, 0.0, 0.0, s, s, kui_ui::rgb(0xe4dfd7));
        fill_rr(dl, pb, s * 0.15, s * 0.15, s * 0.70, s * 0.70, 3.0, kui_ui::rgb(0x4b3b2e));
        fill_r(dl, pb, s * 0.18, s * 0.18, s * 0.64, s * 0.64, kui_ui::rgb(0xf6f3ee));
        let ax = s * 0.24; let ay = s * 0.24; let aw = s * 0.52; let ah = s * 0.52;
        fill_r(dl, pb, ax, ay, aw, ah * 0.36, kui_ui::rgb(0x3a4a6b));
        fill_r(dl, pb, ax, ay + ah * 0.36, aw, ah * 0.22, kui_ui::rgb(0xc98b78));
        fill_r(dl, pb, ax, ay + ah * 0.52, aw, ah * 0.08, kui_ui::rgb(0xe8bd98));
        fill_r(dl, pb, ax, ay + ah * 0.60, aw, ah * 0.40, kui_ui::rgb(0x28384d));
        fill_r(dl, pb, ax + aw * 0.30, ay + ah * 0.64, aw * 0.40, 2.5, kui_ui::rgba(0xf4cfa888));
        fill_r(dl, pb, ax + aw * 0.36, ay + ah * 0.71, aw * 0.28, 2.0, kui_ui::rgba(0xf4cfa855));
    } else {
        // Generic clean surface placeholder for caller-supplied slides
        fill_r(dl, pb, 0.0, 0.0, s, s, p.tray);
    }
    kui_ui::canvas_el(ui, s, s, dl.vertices)
}

fn render(c: Carousel&, ui: kui_ui::Ui&, container_w: f32) -> kui_ui::El {
    let p = kui::paint_get();
    let reduced = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();
    let sid = kui_ui::eid_hash(c.id_str);
    let stage_eid = kui_ui::eid_child(sid, "viewport");
    let rot_eid = kui_ui::eid_child(sid, "rotation");
    let prev_eid = kui_ui::eid_child(sid, "previous");
    let next_eid = kui_ui::eid_child(sid, "next");
    let dot_base = kui_ui::eid_child(sid, "dot");
    let card_base = kui_ui::eid_child(sid, "card");

    c.changed = false;
    let slide_count = c.slides.len;
    let width = max(1.0, container_w);
    let eff_fixed = if c.has_slide_fixed { min(c.slide_fixed, max(1.0, width - 24.0)) } else { c.slide_fixed };
    let sw = slide_width(width, c.has_slide_fixed, eff_fixed);
    let step = sw + SLIDE_GAP;

    var has_detail = false;
    var di: i64 = 0;
    while di < slide_count {
        if c.slides[di].has_detail { has_detail = true; break; }
        di += 1;
    }
    let cap_h = caption_height(has_detail);
    let stage_h = sw + 12.0 + cap_h;

    let sb = ui.bounds_of(stage_eid);
    let stage_hovered = ui.is_hovered(stage_eid) || (sb.size.width > 0.0 && sb.contains(ui.mouse_pos));

    // Check if focus is anywhere inside the carousel
    var focused_in = ui.is_focused(stage_eid) || ui.is_focused(rot_eid) || ui.is_focused(prev_eid) || ui.is_focused(next_eid);
    if !focused_in {
        var fi: i64 = 0;
        while fi < slide_count {
            if ui.is_focused(kui_ui::eid_index(dot_base, fi)) { focused_in = true; break; }
            fi += 1;
        }
    }

    // Pointer drag & flick physics matching carousel.rs:293-369
    var ei: i64 = 0;
    while ei < ui.events.len {
        let uev = ui.events[ei];
        if uev.kind == kui_ui::UiEventKind.MouseDown && uev.button == 1 && sb.size.width > 1.0 && slide_count > 0 {
            if sb.contains(kui_ui::point(uev.x, uev.y)) {
                ui.set_focus(stage_eid, false);
                let cur_p, _ = c.position.value(reduced);
                c.dragging = true;
                c.drag_start_x = uev.x;
                c.drag_origin = cur_p;
                c.drag_last_x = uev.x;
                c.drag_last_time = now;
                c.drag_speed = 0.0;
                c.drag_moved = false;
            }
        } else if uev.kind == kui_ui::UiEventKind.MouseMove && c.dragging && slide_count > 0 {
            let elapsed = max(0.001, (now - c.drag_last_time) as f32);
            c.drag_speed = (uev.x - c.drag_last_x) / elapsed;
            c.drag_last_x = uev.x;
            c.drag_last_time = now;
            if abs(uev.x - c.drag_start_x) > 4.0 { c.drag_moved = true; }
            let val = kui_ui::clampf(c.drag_origin - (uev.x - c.drag_start_x) / step, 0.0, slide_count - 1);
            c.position.reset(val);
        } else if (uev.kind == kui_ui::UiEventKind.MouseUp && uev.button == 1) || uev.cancelled {
            if c.dragging && slide_count > 0 {
                c.dragging = false;
                let cur_p, _ = c.position.value(reduced);
                let speed: f32 = if ((now - c.drag_last_time) as f32) > 0.12 { 0.0 } else { c.drag_speed };
                let carry = speed * 0.199 / step;
                var landed = cur_p - carry;
                if !uev.cancelled && abs(speed) > 360.0 {
                    let dir: f32 = if speed < 0.0 { 1.0 } else { -1.0 };
                    if (landed - c.drag_origin) * dir < 1.0 {
                        landed = c.drag_origin + dir;
                    }
                }
                let raw_t: i64 = if uev.cancelled { c.index } else { max(0, round(landed) as i64) };
                let clamped = clamp(raw_t, 0, slide_count - 1);
                let did_change = clamped != c.index;
                c.dot_in.reset(6.0);
                c.dot_out.reset(22.0);
                c.dot_in.duration(22.0, 0.30, reduced);
                c.dot_out.duration(6.0, 0.30, reduced);
                c.position.release(clamped, -(speed / step), 0.75, reduced);
                if did_change {
                    c.prev_index = c.index;
                    c.index = clamped;
                    c.changed = true;
                }
                c.restart_drain(now);
            }
        }
        ei += 1;
    }
    if !ui.mouse_down_left && c.dragging {
        c.dragging = false;
        c.position.duration(c.index, 0.75, reduced);
    }

    // Button & indicator clicks (suppress card click if user just dragged!)
    var req_idx: i64 = -1;
    var ci: i64 = 0;
    while ci < slide_count {
        if ui.was_clicked(kui_ui::eid_index(dot_base, ci)) { req_idx = ci; }
        if !c.drag_moved && ui.was_clicked(kui_ui::eid_index(card_base, ci)) { req_idx = ci; }
        ci += 1;
    }
    if !c.dragging { c.drag_moved = false; }

    if c.has_interval && ui.was_clicked(rot_eid) {
        c.set_rotating(!c.rotating);
    }
    if req_idx >= 0 {
        c.set_index(req_idx, reduced);
    } else if ui.was_clicked(prev_eid) && c.index > 0 {
        c.set_index(c.index - 1, reduced);
    } else if ui.was_clicked(next_eid) && c.index + 1 < slide_count {
        c.set_index(c.index + 1, reduced);
    } else if focused_in && slide_count > 0 {
        // Native K keyboard navigation: Left, Right, Home, End
        var kei: i64 = 0;
        while kei < ui.events.len {
            let uev = ui.events[kei];
            if uev.kind == kui_ui::UiEventKind.KeyDown && !uev.ctrl && !uev.alt && !uev.meta {
                let kname = ui.event_key_name(uev);
                if kname == "Left" { c.set_index(max(0, c.index - 1), reduced); }
                else if kname == "Right" { c.set_index(min(slide_count - 1, c.index + 1), reduced); }
                else if kname == "Home" { c.set_index(0, reduced); }
                else if kname == "End" { c.set_index(slide_count - 1, reduced); }
            }
            kei += 1;
        }
    }

    // Hover/focus pause & freeze on auto-rotation timer
    let hold = stage_hovered || c.dragging || focused_in;
    c.set_hold(hold, now);
    var drain = drain_progress(c, now);
    var needs_raf = false;
    if c.has_interval && c.rotating && !c.hold && slide_count > 1 {
        if drain >= 1.0 {
            let nxt = (c.index + 1) % slide_count;
            c.set_index(nxt, reduced);
            drain = 0.0;
        }
        needs_raf = true;
    }

    let center, pos_a = c.position.value(reduced);
    let dot_active, da_a = c.dot_in.value(reduced);
    let dot_old, do_a = c.dot_out.value(reduced);
    if pos_a || da_a || do_a { needs_raf = true; }
    if needs_raf { ui.request_animation_frame(); }

    var viewport = kui_ui::div(ui)
        .id_u64(stage_eid)
        .aria_label(kui::tr(ui, "Slides", "幻灯片"))
        .tab_index(0)
        .relative()
        .w(width)
        .h(stage_h)
        .overflow_hidden()
        .cursor(if c.dragging { kgpui::CursorStyle.ClosedHand } else { kgpui::CursorStyle.OpenHand })
        .focus_ring(p.focus);

    var si: i64 = 0;
    while si < slide_count {
        let delta = si - center;
        if abs(delta) <= 2.6 {
            let prog = kui_ui::clamp01(abs(delta));
            let sc = 1.0 - 0.1 * prog;
            let op = 1.0 - 0.5 * prog;
            let card_w = sw * sc;
            let card_h = stage_h * sc;
            let card_x = width * 0.5 + delta * step - card_w * 0.5;
            let card_y = (stage_h - card_h) * 0.5;
            let name_sz = 14.0 * sc;
            let det_sz = 12.0 * sc;
            let sl = c.slides[si];

            var title_row = kui_ui::div(ui)
                .w_full()
                .h(20.0 * sc)
                .flex_row()
                .items_end()
                .justify_between()
                .gap(12.0 * sc)
                .child(
                    kui_ui::div(ui)
                        .flex_1().min_w_0().truncate()
                        .child(
                            kui_ui::text_el(ui, sl.name)
                                .text_size(name_sz).line_height(15.4 * sc)
                                .font_medium().text_color(p.ink).whitespace_nowrap()
                        ),
                );
            if sl.has_price {
                title_row = title_row.child(
                    kui_ui::text_el(ui, sl.price)
                        .text_size(name_sz).line_height(15.4 * sc)
                        .text_color(p.ink).whitespace_nowrap().flex_none()
                );
            }

            var caption = kui_ui::div(ui)
                .w(card_w)
                .h(cap_h * sc)
                .px_pad(4.0 * sc)
                .overflow_hidden()
                .flex_col()
                .gap(1.0)
                .child(title_row);

            if sl.has_detail {
                caption = caption.child(
                    kui_ui::div(ui)
                        .w_full().truncate()
                        .child(
                            kui_ui::text_el(ui, sl.detail)
                                .text_size(det_sz).line_height(16.8 * sc)
                                .text_color(p.faint).whitespace_nowrap()
                        ),
                );
            }

            let card = kui_ui::div(ui)
                .id_u64(kui_ui::eid_index(card_base, si))
                .absolute()
                .left(card_x)
                .top(card_y)
                .w(card_w)
                .h(card_h)
                .opacity(op)
                .flex_col()
                .gap(12.0 * sc)
                .child(
                    kui_ui::div(ui)
                        .w(card_w)
                        .h(card_w)
                        .rounded(8.0)
                        .overflow_hidden()
                        .child(render_product_art(ui, sl.art_id, card_w, p)),
                )
                .child(caption);

            viewport = viewport.child(card);
        }
        si += 1;
    }

    var indicators = kui_ui::div(ui)
        .role(kgpui::Role.TabList)
        .aria_label(kui::tr(ui, "Choose a slide", "选择幻灯片"))
        .flex_row()
        .items_center();

    var ii: i64 = 0;
    while ii < slide_count {
        let is_active = ii == c.index;
        let is_old = ii == c.prev_index && ii != c.index;
        let dot_w = if is_active { dot_active } else if is_old { dot_old } else { 6.0 };
        let deid = kui_ui::eid_index(dot_base, ii);
        let d_hov = ui.is_hovered(deid);
        let dot_bg = if is_active { p.ink } else if d_hov { p.secondary } else { p.hover };

        var pill = kui_ui::div(ui)
            .relative()
            .h(6.0)
            .w(dot_w)
            .rounded_full()
            .overflow_hidden()
            .bg(dot_bg);

        if is_active && drain > 0.002 {
            pill = pill.child(
                kui_ui::div(ui)
                    .absolute().top(0.0).right(0.0).h(6.0).w(dot_w * drain).bg(p.hover),
            );
        }

        var ind_lbl: u8[>..] = [];
        format(ind_lbl, c.slides[ii].name, ", ", ii + 1, " / ", slide_count);

        indicators = indicators.child(
            kui_ui::div(ui)
                .id_u64(deid)
                .role(kgpui::Role.Tab)
                .aria_label(ind_lbl)
                .selected(is_active)
                .tab_index(if is_active { 0 } else { -1 })
                .h(36.0)
                .px_pad(5.0)
                .flex_row()
                .items_center()
                .justify_center()
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(pill),
        );
        ii += 1;
    }

    var left_grp = kui_ui::div(ui).flex_row().items_center().gap(8.0);
    if c.has_interval {
        let rot_lbl = if c.rotating { c.pause_label } else { c.start_label };
        let rot_btn = kui_ui::div(ui)
            .id_u64(rot_eid)
            .role(kgpui::Role.Button)
            .aria_label(rot_lbl)
            .tab_index(0)
            .size(36.0)
            .rounded_full()
            .border_1().border_color(p.line)
            .bg(if ui.is_hovered(rot_eid) { p.tray } else { p.panel })
            .flex_row().items_center().justify_center().flex_none()
            .cursor_pointer().focus_ring(p.focus)
            .child(kui::glyph_icon(
                ui,
                if c.rotating { kui::Glyph.Pause } else { kui::Glyph.Play },
                16.0,
                p.ink,
            ));
        left_grp = left_grp.child(rot_btn);
    }
    left_grp = left_grp.child(indicators);

    let at_start = c.index <= 0;
    let at_end = c.index + 1 >= slide_count;
    let prev_btn = kui_ui::div(ui)
        .id_u64(prev_eid)
        .role(kgpui::Role.Button)
        .aria_label(c.previous_label)
        .tab_index(0)
        .size(36.0)
        .rounded_full()
        .border_1().border_color(p.line)
        .bg(if ui.is_hovered(prev_eid) && !at_start { p.tray } else { p.panel })
        .opacity(if at_start { 0.5 } else { 1.0 })
        .flex_row().items_center().justify_center().flex_none()
        .cursor_pointer().focus_ring(p.focus)
        .child(render_arrow_glyph(ui, true, if at_start { p.faint } else { p.ink }));

    let next_btn = kui_ui::div(ui)
        .id_u64(next_eid)
        .role(kgpui::Role.Button)
        .aria_label(c.next_label)
        .tab_index(0)
        .size(36.0)
        .rounded_full()
        .border_1().border_color(p.line)
        .bg(if ui.is_hovered(next_eid) && !at_end { p.tray } else { p.panel })
        .opacity(if at_end { 0.5 } else { 1.0 })
        .flex_row().items_center().justify_center().flex_none()
        .cursor_pointer().focus_ring(p.focus)
        .child(render_arrow_glyph(ui, false, if at_end { p.faint } else { p.ink }));

    let bar_pad = kui_ui::clampf((width - sw) * 0.5, 0.0, 240.0);
    let controls = kui_ui::div(ui)
        .w(width)
        .px_pad(bar_pad)
        .flex_row()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(left_grp)
        .child(
            kui_ui::div(ui)
                .flex_row().items_center().gap(8.0).flex_none()
                .child(prev_btn)
                .child(next_btn),
        );

    kui_ui::div(ui)
        .id_u64(sid)
        .role(kgpui::Role.Region)
        .aria_label(c.label)
        .w(width)
        .flex_col()
        .gap(16.0)
        .child(viewport)
        .child(controls)
}

var g_carousel: Carousel = Carousel {};
var g_carousel_session: i64 = -1;

fn populate_demo_slides(c: Carousel&, ui: const kui_ui::Ui&) {
    c.slides.resize(0);
    c.add_slide(slide_new(kui::tr(ui, "Oak lounge chair", "橡木休闲椅"), 0)
        .slide_with_detail(kui::tr(ui, "Woven seat on a solid oak frame", "编织坐面，实心橡木框架"))
        .slide_with_price("$1,450"));
    c.add_slide(slide_new(kui::tr(ui, "Opal table lamp", "乳白台灯"), 1)
        .slide_with_detail(kui::tr(ui, "Hand-blown glass shade, dimmable", "手工吹制玻璃灯罩，可调光"))
        .slide_with_price("$640"));
    c.add_slide(slide_new(kui::tr(ui, "Stonewashed linen throw", "石洗亚麻毯"), 2)
        .slide_with_detail(kui::tr(ui, "Oat, 130 × 180 cm", "燕麦色，130 × 180 厘米"))
        .slide_with_price("$180"));
    c.add_slide(slide_new(kui::tr(ui, "Ribbed glass carafe", "棱纹玻璃水瓶"), 3)
        .slide_with_detail(kui::tr(ui, "Mouth-blown, holds 1 liter", "人工吹制，容量 1 升"))
        .slide_with_price("$95"));
    c.add_slide(slide_new(kui::tr(ui, "Sea at dusk", "暮色海景"), 4)
        .slide_with_detail(kui::tr(ui, "Giclée print on cotton rag, 50 × 50 cm", "棉浆艺术微喷，50 × 50 厘米"))
        .slide_with_price("$220"));
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let fresh = ui.begin_demo("demo:carousel:session", false) || g_carousel_session != ui.kg_session_id;
    if fresh {
        g_carousel = new(kui::tr(ui, "Furniture and objects", "家具与器物"), "kui-carousel-demo");
        populate_demo_slides(g_carousel, ui);
        g_carousel.with_index(1);
        g_carousel.with_slide_width(256.0);
        g_carousel.with_interval(5.0);
        g_carousel_session = ui.kg_session_id;
    } else {
        populate_demo_slides(g_carousel, ui);
    }
    g_carousel.label = kui::tr(ui, "Furniture and objects", "家具与器物");
    g_carousel.with_action_labels(kui::tr(ui, "Previous slide", "上一张"), kui::tr(ui, "Next slide", "下一张"));
    g_carousel.with_rotation_labels(kui::tr(ui, "Start slide rotation", "开始轮播"), kui::tr(ui, "Pause slide rotation", "暂停轮播"));

    let width = kui_ui::clampf(ui.viewport_w - 40.0, 260.0, 720.0);
    let body = g_carousel.render(ui, width);

    kui_ui::div(ui)
        .w_full()
        .min_h(520.0)
        .p(20.0)
        .bg(p.stage)
        .text_color(p.ink)
        .flex_col()
        .items_center()
        .justify_center()
        .child(body)
}
