// ProductGallery — Product gallery with thumbnail rail, spring hover loupe lens,
// swipeable photo track with rubber-band edges, color crossfade, gliding swatch/size rings,
// and shared-rect fullscreen viewer with click-to-zoom & pan.
// Source-to-source pure-K port of KUI `components/product_gallery.rs` and `extra_story/media.rs`.

namespace kui_product_gallery;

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
import foundation.init;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;

let THUMB_W: f32 = 64.0;
let THUMB_H: f32 = 80.0;
let THUMB_STEP: f32 = 88.0;
let STACK_RAIL_AT: f32 = 520.0;
let STACK_DETAILS_AT: f32 = 680.0;
let DETAILS_GAP: f32 = 24.0;
let SWATCH_SIZE: f32 = 32.0;
let SWATCH_STEP: f32 = 44.0;
let SIZE_W: f32 = 92.0;
let SIZE_H: f32 = 44.0;
let LENS_SIZE: f32 = 176.0;
let ZOOM: f32 = 2.4;
let FLICK: f32 = 360.0;
let TRACK_TIME: f32 = 0.6;
let GLIDE: f32 = 0.3;
let FADE_TIME: f32 = 0.24;
let VIEWER_OPEN: f32 = 0.3;
let VIEWER_CLOSE: f32 = 0.26;
let ZOOM_TIME: f32 = 0.42;

struct ProductColor {
    id: const u8[:] = "",
    label: const u8[:] = "",
    swatch: kgpui::Hsla = kgpui::Hsla { .. },
    photo_count: i64 = 1,
    sold_out: bool = false,
}

struct ProductSize {
    id: const u8[:] = "",
    label: const u8[:] = "",
    sold_out_mask: i64 = 0, // bitmask of color indices where sold out
}

struct State {
    id_str: const u8[:] = "kui-product-gallery",
    label: const u8[:] = "Product photos",
    title: const u8[:] = "",
    price: const u8[:] = "",
    price_note: const u8[:] = "",
    description: const u8[:] = "",
    show_header: bool = true,
    show_footer: bool = true,
    max_width: f32 = 940.0,
    color_idx: i64 = 0,
    photo_idx: i64 = 0,
    size_idx: i64 = -1,
    bag_count: i64 = 0,
    viewer_open: bool = false,
    zoom: bool = false,
    colors: ProductColor[..16] = [],
    sizes: ProductSize[..16] = [],
}

fn new(id: const u8[:] = "kui-product-gallery") -> State {
    State {
        id_str: id,
        label: "Product photos",
        title: "",
        price: "",
        price_note: "",
        description: "",
        show_header: true,
        show_footer: true,
        max_width: 940.0,
        color_idx: 0,
        photo_idx: 0,
        size_idx: -1,
        bag_count: 0,
        viewer_open: false,
        zoom: false,
        colors: [],
        sizes: [],
    }
}

// Exact port of Rust ProductGallery::stage_width
fn stage_width(width: f32) -> f32 {
    let media_width = if width > STACK_DETAILS_AT {
        (width - DETAILS_GAP) * 0.58
    } else {
        width
    };
    let rail_room = if width > STACK_RAIL_AT {
        THUMB_W + 12.0
    } else {
        0.0
    };
    max(1.0, media_width - rail_room)
}

// Exact port of Rust rubber_band(value, max)
fn rubber_band(value: f32, max_v: f32) -> f32 {
    if value < 0.0 {
        return max(-0.45, value * 0.35);
    }
    if value > max_v {
        return max_v + min(0.45, (value - max_v) * 0.35);
    }
    value
}

// Exact port of Rust landing(current, origin, speed, step)
fn landing(current: f32, origin: f32, speed: f32, step: f32) -> f32 {
    var landed = current - speed * 0.199 / max(1.0, step);
    if abs(speed) > FLICK {
        let direction: f32 = if speed < 0.0 { 1.0 } else { -1.0 };
        if (landed - origin) * direction < 1.0 {
            landed = origin + direction;
        }
    }
    round(landed)
}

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

fn photo_count_for_color(color_idx: i64) -> i64 {
    if color_idx == 0 { return 3; }
    if color_idx == 1 { return 2; }
    1
}

fn swatch_color(color_idx: i64) -> kgpui::Hsla {
    if color_idx == 1 { return kui_ui::rgb(0x365541); }
    if color_idx == 2 { return kui_ui::rgb(0x6b4631); }
    kui_ui::rgb(0xdccfbc)
}

fn color_label(ui: const kui_ui::Ui&, idx: i64) -> const u8[:] {
    if idx == 1 { return kui::tr(ui, "Forest", "森林绿"); }
    if idx == 2 { return kui::tr(ui, "Walnut", "胡桃"); }
    kui::tr(ui, "Oat", "燕麦")
}

fn size_label(ui: const kui_ui::Ui&, idx: i64) -> const u8[:] {
    if idx == 0 { return kui::tr(ui, "Twin", "单人"); }
    if idx == 1 { return kui::tr(ui, "Full", "双人"); }
    if idx == 2 { return kui::tr(ui, "Queen", "大床"); }
    if idx == 3 { return kui::tr(ui, "King", "特大"); }
    kui::tr(ui, "Cal king", "加长特大")
}

fn photo_alt(ui: const kui_ui::Ui&, color_idx: i64, photo_idx: i64) -> const u8[:] {
    if photo_idx == 0 { return kui::tr(ui, "Made bed", "铺好的床铺"); }
    if photo_idx == 1 { return kui::tr(ui, "Folded stack", "折叠布料"); }
    let _ = color_idx;
    kui::tr(ui, "Linen weave", "亚麻纹理")
}

fn is_size_sold_out(color_idx: i64, size_idx: i64) -> bool {
    if size_idx == 3 && color_idx == 1 { return true; }
    if size_idx == 4 && (color_idx == 0 || color_idx == 1) { return true; }
    false
}

fn st_color_count(st: const State&) -> i64 {
    if st.colors.len > 0 { return st.colors.len; }
    3
}

fn st_photo_count(st: const State&, cidx: i64) -> i64 {
    if st.colors.len > 0 && cidx >= 0 && cidx < st.colors.len {
        return max(1, st.colors[cidx].photo_count);
    }
    photo_count_for_color(cidx)
}

fn st_color_swatch(st: const State&, cidx: i64) -> kgpui::Hsla {
    if st.colors.len > 0 && cidx >= 0 && cidx < st.colors.len {
        return st.colors[cidx].swatch;
    }
    swatch_color(cidx)
}

fn st_color_label(st: const State&, ui: const kui_ui::Ui&, cidx: i64) -> const u8[:] {
    if st.colors.len > 0 && cidx >= 0 && cidx < st.colors.len {
        return st.colors[cidx].label;
    }
    color_label(ui, cidx)
}

fn st_size_count(st: const State&) -> i64 {
    if st.sizes.len > 0 { return st.sizes.len; }
    5
}

fn st_size_label(st: const State&, ui: const kui_ui::Ui&, sidx: i64) -> const u8[:] {
    if st.sizes.len > 0 && sidx >= 0 && sidx < st.sizes.len {
        return st.sizes[sidx].label;
    }
    size_label(ui, sidx)
}

fn st_size_sold_out(st: const State&, cidx: i64, sidx: i64) -> bool {
    if st.sizes.len > 0 && sidx >= 0 && sidx < st.sizes.len {
        if cidx < 0 || cidx >= 60 { return false; }
        return (st.sizes[sidx].sold_out_mask & (1 << cidx)) != 0;
    }
    is_size_sold_out(cidx, sidx)
}

fn paint_linen_photo_color(dl: kui_ui::DrawList&, base: kgpui::Hsla, photo_idx: i64, w: f32, h: f32) {
    var pb = kui_ui::PathBuilder { .. };
    let light = kui_ui::mix_color(base, kui_ui::rgb(0xfbf8f2), 0.24);
    let mid = kui_ui::mix_color(base, kui_ui::rgb(0x231f1b), 0.14);
    let deep = kui_ui::mix_color(base, kui_ui::rgb(0x181512), 0.34);

    if photo_idx == 0 {
        fill_r(dl, pb, 0.0, 0.0, w, h * 0.44, kui_ui::rgb(0xe8e2d8));
        fill_r(dl, pb, 0.0, h * 0.44, w, h * 0.56, kui_ui::rgb(0xc6b8a6));
        fill_rr(dl, pb, w * 0.08, h * 0.16, w * 0.84, h * 0.28, 6.0, kui_ui::rgb(0x8c6745));
        fill_r(dl, pb, w * 0.10, h * 0.21, w * 0.80, 2.0, kui_ui::rgba(0x4b321b44));
        fill_r(dl, pb, w * 0.10, h * 0.29, w * 0.80, 2.0, kui_ui::rgba(0x4b321b44));
        fill_rr(dl, pb, w * 0.13, h * 0.26, w * 0.35, h * 0.19, 14.0, kui_ui::rgb(0xf2ece2));
        fill_rr(dl, pb, w * 0.52, h * 0.26, w * 0.35, h * 0.19, 14.0, kui_ui::rgb(0xf2ece2));
        var pi: i64 = 0;
        while pi < 5 {
            let py = h * (0.29 + pi * 0.028);
            fill_r(dl, pb, w * 0.15, py, w * 0.31, 1.5, base.opacity(0.38));
            fill_r(dl, pb, w * 0.54, py, w * 0.31, 1.5, base.opacity(0.38));
            pi += 1;
        }
        fill_rr(dl, pb, w * 0.05, h * 0.41, w * 0.90, h * 0.54, 14.0, base);
        fill_rr(dl, pb, w * 0.05, h * 0.41, w * 0.90, h * 0.13, 12.0, light);
        fill_rr(dl, pb, w * 0.08, h * 0.58, w * 0.84, h * 0.06, 8.0, mid.opacity(0.36));
        fill_rr(dl, pb, w * 0.10, h * 0.72, w * 0.80, h * 0.08, 10.0, deep.opacity(0.24));
        pb.reset();
        pb.move_to(kgpui::Point { x: w * 0.58, y: 0.0 });
        pb.line_to(kgpui::Point { x: w, y: 0.0 });
        pb.line_to(kgpui::Point { x: w * 0.78, y: h });
        pb.line_to(kgpui::Point { x: w * 0.24, y: h });
        pb.close();
        pb.fill_into(dl, kui_ui::rgba(0xfff7e424));
    } else if photo_idx == 1 {
        fill_r(dl, pb, 0.0, 0.0, w, h, kui_ui::rgb(0xe5dfd6));
        fill_rr(dl, pb, w * 0.12, h * 0.76, w * 0.76, h * 0.08, 20.0, kui_ui::rgba(0x30271f28));
        fill_rr(dl, pb, w * 0.13, h * 0.55, w * 0.74, h * 0.22, 16.0, deep);
        fill_rr(dl, pb, w * 0.15, h * 0.39, w * 0.70, h * 0.20, 15.0, mid);
        fill_rr(dl, pb, w * 0.17, h * 0.24, w * 0.66, h * 0.19, 14.0, base);
        fill_rr(dl, pb, w * 0.20, h * 0.26, w * 0.60, h * 0.07, 10.0, light.opacity(0.75));
        fill_r(dl, pb, w * 0.45, h * 0.23, w * 0.10, h * 0.55, kui_ui::rgba(0xf4efe6cc));
        fill_rr(dl, pb, w * 0.41, h * 0.46, w * 0.18, h * 0.06, 6.0, kui_ui::rgb(0xf7f3ec));
    } else {
        fill_r(dl, pb, 0.0, 0.0, w, h, base);
        let step_px = kui_ui::clampf(w / 22.0, 4.0, 14.0);
        let v_cnt = (w / step_px) as i64 + 1;
        var gi: i64 = 0;
        while gi < v_cnt {
            let pos = gi * step_px;
            let col_v = if (gi % 2) == 0 { light.opacity(0.35) } else { mid.opacity(0.28) };
            fill_r(dl, pb, pos, 0.0, step_px * 0.42, h, col_v);
            gi += 1;
        }
        let h_cnt = (h / step_px) as i64 + 1;
        var gj: i64 = 0;
        while gj < h_cnt {
            let pos = gj * step_px;
            let col_h = if (gj % 2) == 0 { light.opacity(0.28) } else { deep.opacity(0.20) };
            fill_r(dl, pb, 0.0, pos, w, step_px * 0.42, col_h);
            gj += 1;
        }
        pb.reset();
        pb.move_to(kgpui::Point { x: 0.0, y: 0.0 });
        pb.line_to(kgpui::Point { x: w * 0.72, y: 0.0 });
        pb.line_to(kgpui::Point { x: w * 0.25, y: h });
        pb.line_to(kgpui::Point { x: 0.0, y: h });
        pb.close();
        pb.fill_into(dl, kui_ui::rgba(0xfff9ec22));
    }
}

fn paint_linen_photo(dl: kui_ui::DrawList&, color_idx: i64, photo_idx: i64, w: f32, h: f32) {
    paint_linen_photo_color(dl, swatch_color(color_idx), photo_idx, w, h);
}

fn render_photo_canvas_color(ui: kui_ui::Ui&, base: kgpui::Hsla, photo_idx: i64, w: f32, h: f32) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    paint_linen_photo_color(dl, base, photo_idx, w, h);
    kui_ui::canvas_el(ui, w, h, dl.vertices)
}

fn render_photo_canvas(ui: kui_ui::Ui&, color_idx: i64, photo_idx: i64, w: f32, h: f32) -> kui_ui::El {
    render_photo_canvas_color(ui, swatch_color(color_idx), photo_idx, w, h)
}

fn mouse_down_pos_in(ui: const kui_ui::Ui&, b: kui_ui::Bounds) -> f32, f32, bool {
    var i: i64 = 0;
    while i < ui.events.len {
        let ev = ui.events[i];
        if ev.kind == kui_ui::UiEventKind.MouseDown && b.contains(kui_ui::point(ev.x, ev.y)) {
            return ev.x, ev.y, true;
        }
        i += 1;
    }
    return 0.0, 0.0, false;
}

fn render(st: State&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r_surf = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;

    let sid = kui_ui::eid_hash(st.id_str);
    let stage_eid = kui_ui::eid_child(sid, "stage");
    let add_eid = kui_ui::eid_child(sid, "add");
    let viewer_close_eid = kui_ui::eid_child(sid, "vclose");
    let viewer_photo_eid = kui_ui::eid_child(sid, "vphoto");
    let viewer_bg_eid = kui_ui::eid_child(sid, "vbg");
    let viewer_anim_eid = kui_ui::eid_child(sid, "vanim");
    let fade_anim_eid = kui_ui::eid_child(sid, "fanim");
    let lens_anim_eid = kui_ui::eid_child(sid, "lanim");
    let drag_eid = kui_ui::eid_child(sid, "drag");
    let drag_vel_eid = kui_ui::eid_child(sid, "dragv");
    let color_base = kui_ui::eid_child(sid, "col");
    let thumb_base = kui_ui::eid_child(sid, "thumb");
    let size_base = kui_ui::eid_child(sid, "sz");

    let ccount = st_color_count(st);
    let scount = st_size_count(st);

    // Responsive layout computation matching Rust exactly
    let edge_pad = kui_ui::clampf(ui.viewport_w * 0.087, 16.0, 54.0);
    let total_w = min(st.max_width, max(1.0, ui.viewport_w - edge_pad * 2.0));
    let wide = total_w > STACK_DETAILS_AT;
    let vertical_rail = total_w > STACK_RAIL_AT;
    let stage_w = stage_width(total_w);
    let stage_h = stage_w / 0.8;
    let details_w = if wide { max(1.0, (total_w - DETAILS_GAP) * 0.42) } else { total_w };

    // Read persistent state first
    var color_idx: i64 = st.color_idx;
    var photo_idx: i64 = st.photo_idx;
    var size_idx: i64 = st.size_idx;
    var bag_count: i64 = st.bag_count;
    var viewer_open = st.viewer_open;
    var zoom_on = st.zoom;
    var prev_color_idx: i64 = -1;
    var prev_photo_idx: i64 = 0;

    {
        let r .= ui.state_of(sid);
        if !r.initialized {
            r.initialized = true;
            r.int_val = st.color_idx;
            r.float_val = st.photo_idx;
            r.float_val2 = st.size_idx;
            r.scroll_x = st.bag_count;
            r.bool_val = st.viewer_open;
            r.primary_slide = kui_ui::slide_new(st.photo_idx);
            r.secondary_slide = kui_ui::slide_new(st.photo_idx);
            r.hover_slide = kui_ui::slide_new(st.color_idx);
            r.press_slide = kui_ui::slide_new(if st.size_idx >= 0 { st.size_idx as f32 } else { -1.0 });
        }
        color_idx = r.int_val;
        photo_idx = r.float_val as i64;
        size_idx = r.float_val2 as i64;
        bag_count = r.scroll_x as i64;
        viewer_open = r.bool_val;
    }
    {
        let va .= ui.state_of(viewer_anim_eid);
        if !va.initialized {
            va.initialized = true;
            va.bool_val = zoom_on;
            va.primary_slide = kui_ui::slide_new(if viewer_open { 1.0 } else { 0.0 });
            va.secondary_slide = kui_ui::slide_new(if zoom_on { ZOOM } else { 1.0 });
            va.float_val = ui.viewport_w * 0.5;
            va.float_val2 = ui.viewport_h * 0.5;
        }
        zoom_on = va.bool_val;
    }
    {
        let fa .= ui.state_of(fade_anim_eid);
        if !fa.initialized {
            fa.initialized = true;
            fa.int_val = -1;
            fa.primary_slide = kui_ui::slide_new(1.0);
        }
        prev_color_idx = fa.int_val;
        prev_photo_idx = fa.float_val as i64;
    }

    let pcount = st_photo_count(st, color_idx);

    // Collect clicks
    var clicked_color: i64 = -1;
    var ci: i64 = 0;
    while ci < ccount {
        if ui.was_clicked(kui_ui::eid_index(color_base, ci)) { clicked_color = ci; }
        ci += 1;
    }
    var clicked_thumb: i64 = -1;
    var ti: i64 = 0;
    while ti < pcount {
        if ui.was_clicked(kui_ui::eid_index(thumb_base, ti)) { clicked_thumb = ti; }
        ti += 1;
    }
    var clicked_size: i64 = -1;
    var si: i64 = 0;
    while si < scount {
        if ui.was_clicked(kui_ui::eid_index(size_base, si)) { clicked_size = si; }
        si += 1;
    }
    let clicked_add = ui.was_clicked(add_eid);
    let clicked_stage_raw = ui.was_clicked(stage_eid);
    let clicked_v_photo = ui.was_clicked(viewer_photo_eid);
    let clicked_v_close = ui.was_clicked(viewer_close_eid);
    let clicked_v_bg = ui.was_clicked(viewer_bg_eid);

    // Keyboard navigation across stage, rail, colors, sizes, and fullscreen viewer
    var req_color: i64 = clicked_color;
    var req_photo: i64 = clicked_thumb;
    var req_size: i64 = clicked_size;
    var open_viewer_req = false;
    var close_viewer_req = false;
    var toggle_zoom_req = false;

    if viewer_open {
        // Viewer keyboard & clicks
        if ui.key_pressed_named("Escape") {
            if zoom_on {
                toggle_zoom_req = true;
            } else {
                close_viewer_req = true;
            }
        } else if ui.key_pressed_named("Left") {
            req_photo = max(0, photo_idx - 1);
        } else if ui.key_pressed_named("Right") {
            req_photo = min(pcount - 1, photo_idx + 1);
        } else if ui.key_pressed_named("Tab") {
            if ui.is_focused(viewer_close_eid) {
                ui.set_focus(viewer_photo_eid, true);
            } else {
                ui.set_focus(viewer_close_eid, true);
            }
        }
        if clicked_v_close {
            close_viewer_req = true;
        } else if clicked_v_photo {
            toggle_zoom_req = true;
        } else if clicked_v_bg {
            let vpb = ui.bounds_of(viewer_photo_eid);
            if !ui.mouse_down_in(vpb) {
                close_viewer_req = true;
            }
        }
    } else {
        // Check focused group for keyboard navigation
        if ui.is_focused(stage_eid) {
            if ui.key_pressed_named("Left") { req_photo = max(0, photo_idx - 1); }
            else if ui.key_pressed_named("Right") { req_photo = min(pcount - 1, photo_idx + 1); }
            else if ui.key_pressed_named("Return") || ui.key_pressed_named("Space") { open_viewer_req = true; }
        }
        // Rail keyboard
        var rail_focused = false;
        ti = 0;
        while ti < pcount {
            if ui.is_focused(kui_ui::eid_index(thumb_base, ti)) { rail_focused = true; break; }
            ti += 1;
        }
        if rail_focused {
            var next_t: i64 = -1;
            if ui.key_pressed_named("Left") || ui.key_pressed_named("Up") { next_t = max(0, photo_idx - 1); }
            else if ui.key_pressed_named("Right") || ui.key_pressed_named("Down") { next_t = min(pcount - 1, photo_idx + 1); }
            else if ui.key_pressed_named("Home") { next_t = 0; }
            else if ui.key_pressed_named("End") { next_t = pcount - 1; }
            if next_t >= 0 {
                req_photo = next_t;
                ui.set_focus(kui_ui::eid_index(thumb_base, next_t), true);
            }
        }
        // Colors keyboard
        var col_focused = false;
        ci = 0;
        while ci < ccount {
            if ui.is_focused(kui_ui::eid_index(color_base, ci)) { col_focused = true; break; }
            ci += 1;
        }
        if col_focused {
            var next_c: i64 = -1;
            if ui.key_pressed_named("Left") || ui.key_pressed_named("Up") { next_c = max(0, color_idx - 1); }
            else if ui.key_pressed_named("Right") || ui.key_pressed_named("Down") { next_c = min(ccount - 1, color_idx + 1); }
            else if ui.key_pressed_named("Home") { next_c = 0; }
            else if ui.key_pressed_named("End") { next_c = ccount - 1; }
            if next_c >= 0 {
                req_color = next_c;
                ui.set_focus(kui_ui::eid_index(color_base, next_c), true);
            }
        }
        // Sizes keyboard — skips sold-out sizes!
        var sz_focused = false;
        si = 0;
        while si < scount {
            if ui.is_focused(kui_ui::eid_index(size_base, si)) { sz_focused = true; break; }
            si += 1;
        }
        if sz_focused && scount > 0 {
            let cur_sz = if size_idx >= 0 { size_idx } else { 0 };
            var target_s: i64 = -1;
            var forward = true;
            if ui.key_pressed_named("Left") || ui.key_pressed_named("Up") {
                target_s = max(0, cur_sz - 1);
                forward = false;
            } else if ui.key_pressed_named("Right") || ui.key_pressed_named("Down") {
                target_s = min(scount - 1, cur_sz + 1);
                forward = true;
            } else if ui.key_pressed_named("Home") {
                target_s = 0;
                forward = true;
            } else if ui.key_pressed_named("End") {
                target_s = scount - 1;
                forward = false;
            }
            if target_s >= 0 {
                while target_s >= 0 && target_s < scount && st_size_sold_out(st, color_idx, target_s) {
                    if forward {
                        if target_s + 1 >= scount { break; }
                        target_s += 1;
                    } else {
                        if target_s == 0 { break; }
                        target_s -= 1;
                    }
                }
                if target_s >= 0 && target_s < scount && !st_size_sold_out(st, color_idx, target_s) {
                    req_size = target_s;
                    ui.set_focus(kui_ui::eid_index(size_base, target_s), true);
                }
            }
        }
    }

    // Stage swipe / drag physics (3px threshold separates drag from click-to-open-viewer)
    let sb = ui.bounds_of(stage_eid);
    var is_dragging = false;
    var suppress_stage_click = false;
    var d_flag: i64 = 0;
    var d_start_x: f32 = 0.0;
    var d_orig_t: f32 = 0.0;
    var dv_last_x: f32 = 0.0;
    var dv_speed: f32 = 0.0;
    var dv_last_t: f64 = 0.0;
    {
        let dst .= ui.state_of(drag_eid);
        is_dragging = dst.bool_val;
        d_flag = dst.int_val;
        d_start_x = dst.float_val;
        d_orig_t = dst.float_val2;
    }
    {
        let dvst .= ui.state_of(drag_vel_eid);
        dv_last_x = dvst.float_val;
        dv_speed = dvst.float_val2;
        dv_last_t = dvst.clock.start_secs;
    }
    let md_x, _, md_hit = mouse_down_pos_in(ui, sb);
    if !viewer_open && !is_dragging && pcount > 1 && md_hit {
        var cur_t: f32 = 0.0;
        {
            let r .= ui.state_of(sid);
            let tv0, _ = r.primary_slide.value(rm);
            cur_t = tv0;
        }
        is_dragging = true;
        d_flag = 0;
        d_start_x = md_x;
        d_orig_t = cur_t;
        dv_last_x = md_x;
        dv_speed = 0.0;
        dv_last_t = kui_ui::now_secs();
    }
    if is_dragging {
        var released = !ui.mouse_down_left;
        var live_rb_set = false;
        var live_rb_val: f32 = 0.0;
        var ei: i64 = 0;
        while ei < ui.events.len {
            let uev = ui.events[ei];
            if uev.kind == kui_ui::UiEventKind.MouseMove {
                let now_t = kui_ui::now_secs();
                let dt = max(0.001, (now_t - dv_last_t) as f32);
                dv_speed = (uev.x - dv_last_x) / dt;
                dv_last_x = uev.x;
                dv_last_t = now_t;
                let dx = uev.x - d_start_x;
                if abs(dx) >= 3.0 { d_flag = 1; }
                if d_flag != 0 && !rm {
                    let raw_pos = d_orig_t - dx / max(1.0, stage_w);
                    live_rb_val = rubber_band(raw_pos, pcount - 1);
                    live_rb_set = true;
                }
            } else if uev.kind == kui_ui::UiEventKind.MouseUp {
                released = true;
            }
            ei += 1;
        }
        if live_rb_set {
            let r .= ui.state_of(sid);
            r.primary_slide.reset(live_rb_val);
        }
        if released {
            is_dragging = false;
            if d_flag != 0 {
                suppress_stage_click = true;
                let r .= ui.state_of(sid);
                let cur_t, _ = r.primary_slide.value(rm);
                let raw_land = if rm {
                    let dx_total = dv_last_x - d_start_x;
                    if dx_total <= -40.0 { d_orig_t + 1.0 } else if dx_total >= 40.0 { d_orig_t - 1.0 } else { d_orig_t }
                } else {
                    landing(cur_t, d_orig_t, dv_speed, stage_w)
                };
                let landed_idx = kui_ui::clampf(raw_land, 0.0, pcount - 1) as i64;
                r.float_val = landed_idx;
                if rm {
                    r.primary_slide.reset(landed_idx);
                    r.secondary_slide.reset(landed_idx);
                } else {
                    r.primary_slide.release(landed_idx, -(dv_speed / max(1.0, stage_w)), TRACK_TIME, false);
                    r.secondary_slide.duration(landed_idx, GLIDE, false);
                }
            }
        }
    }
    {
        let dst .= ui.state_of(drag_eid);
        dst.bool_val = is_dragging;
        dst.int_val = d_flag;
        dst.float_val = d_start_x;
        dst.float_val2 = d_orig_t;
    }
    {
        let dvst .= ui.state_of(drag_vel_eid);
        dvst.float_val = dv_last_x;
        dvst.float_val2 = dv_speed;
        dvst.clock.start_secs = dv_last_t;
    }

    if clicked_stage_raw && !suppress_stage_click && !viewer_open {
        open_viewer_req = true;
    }

    // Apply state transitions and sample slides
    var track_pos: f32 = 0.0;
    var rail_pos: f32 = 0.0;
    var swatch_pos: f32 = 0.0;
    var size_pos: f32 = -1.0;
    var fade_val: f32 = 1.0;
    var viewer_t: f32 = 0.0;
    var zoom_val: f32 = 1.0;
    var needs_raf = false;

    var color_switched = false;
    var old_col_for_fade: i64 = -1;
    var old_ph_for_fade: f32 = 0.0;
    var viewer_ev_mode: i64 = 0; // 1=open, 2=close, 3=toggle_zoom
    {
        let r .= ui.state_of(sid);
        if req_color >= 0 && req_color < ccount && req_color != r.int_val {
            color_switched = true;
            old_col_for_fade = r.int_val;
            old_ph_for_fade = r.float_val;

            r.int_val = req_color;
            r.float_val = 0.0;
            r.primary_slide.reset(0.0);
            r.secondary_slide.reset(0.0);
            r.hover_slide.duration(req_color, GLIDE, rm);
            let cur_sz = r.float_val2 as i64;
            if cur_sz >= 0 && st_size_sold_out(st, req_color, cur_sz) {
                r.float_val2 = -1.0;
            }
        }

        let cur_pcount = st_photo_count(st, r.int_val);
        if req_photo >= 0 && req_photo < cur_pcount {
            r.float_val = req_photo;
            r.primary_slide.duration(req_photo, TRACK_TIME, rm);
            r.secondary_slide.duration(req_photo, GLIDE, rm);
        }

        if req_size >= 0 && req_size < scount && !st_size_sold_out(st, r.int_val, req_size) {
            let prev_sz = r.float_val2 as i64;
            r.float_val2 = req_size;
            if prev_sz < 0 {
                r.press_slide.reset(req_size);
            } else {
                r.press_slide.duration(req_size, GLIDE, rm);
            }
        }

        if clicked_add { r.scroll_x += 1.0; }

        if open_viewer_req && !r.bool_val {
            r.bool_val = true;
            viewer_ev_mode = 1;
        } else if close_viewer_req && r.bool_val {
            r.bool_val = false;
            viewer_ev_mode = 2;
        } else if toggle_zoom_req && r.bool_val {
            viewer_ev_mode = 3;
        }

        color_idx = r.int_val;
        photo_idx = r.float_val as i64;
        size_idx = r.float_val2 as i64;
        bag_count = r.scroll_x as i64;
        viewer_open = r.bool_val;

        let tv, ta = r.primary_slide.value(rm);
        let rv, ra = r.secondary_slide.value(rm);
        let swv, swa = r.hover_slide.value(rm);
        let szv, sza = r.press_slide.value(rm);
        track_pos = tv;
        rail_pos = rv;
        swatch_pos = swv;
        size_pos = szv;
        if ta || ra || swa || sza { needs_raf = true; }
    }

    if color_switched {
        let fa .= ui.state_of(fade_anim_eid);
        fa.int_val = old_col_for_fade;
        fa.float_val = old_ph_for_fade;
        fa.primary_slide.reset(0.0);
        fa.primary_slide.duration(1.0, FADE_TIME, rm);
    }
    if viewer_ev_mode == 1 {
        {
            let va .= ui.state_of(viewer_anim_eid);
            va.bool_val = false;
            va.primary_slide.duration(1.0, VIEWER_OPEN, rm);
            va.secondary_slide.reset(1.0);
        }
        ui.set_focus(viewer_close_eid, true);
    } else if viewer_ev_mode == 2 {
        {
            let va .= ui.state_of(viewer_anim_eid);
            va.bool_val = false;
            va.primary_slide.duration(0.0, VIEWER_CLOSE, rm);
            va.secondary_slide.duration(1.0, ZOOM_TIME, rm);
        }
        ui.set_focus(stage_eid, true);
    } else if viewer_ev_mode == 3 {
        let va .= ui.state_of(viewer_anim_eid);
        va.bool_val = !va.bool_val;
        va.secondary_slide.duration(if va.bool_val { ZOOM } else { 1.0 }, ZOOM_TIME, rm);
    }

    {
        let fa .= ui.state_of(fade_anim_eid);
        let fv, fa_act = fa.primary_slide.value(rm);
        fade_val = kui_ui::clamp01(fv);
        if !fa_act && fade_val >= 0.999 { fa.int_val = -1; }
        prev_color_idx = fa.int_val;
        prev_photo_idx = fa.float_val as i64;
        if fa_act { needs_raf = true; }
    }

    var viewer_cursor_x: f32 = ui.viewport_w * 0.5;
    var viewer_cursor_y: f32 = ui.viewport_h * 0.5;
    {
        let va .= ui.state_of(viewer_anim_eid);
        zoom_on = va.bool_val;
        if viewer_open && zoom_on && ui.has_mouse_move() {
            va.float_val = ui.mouse_pos.x;
            va.float_val2 = ui.mouse_pos.y;
        }
        viewer_cursor_x = va.float_val;
        viewer_cursor_y = va.float_val2;
        let vt, vta = va.primary_slide.value(rm);
        let zv, zva = va.secondary_slide.value(rm);
        viewer_t = kui_ui::clamp01(vt);
        zoom_val = max(1.0, zv);
        if vta || zva { needs_raf = true; }
    }

    // Hover lens spring tracking (release velocity clamped [-900, 900], 0.16s)
    let cur_pcount = st_photo_count(st, color_idx);
    let stage_hovered = ui.is_hovered(stage_eid) && !viewer_open && !is_dragging;
    var lens_cx: f32 = ui.mouse_pos.x;
    var lens_cy: f32 = ui.mouse_pos.y;
    {
        let la .= ui.state_of(lens_anim_eid);
        if stage_hovered {
            if !la.bool_val {
                la.bool_val = true;
                la.primary_slide.reset(ui.mouse_pos.x);
                la.secondary_slide.reset(ui.mouse_pos.y);
            } else {
                let prev_x, _ = la.primary_slide.value(rm);
                let prev_y, _ = la.secondary_slide.value(rm);
                let vx = kui_ui::clampf((ui.mouse_pos.x - prev_x) * 30.0, -900.0, 900.0);
                let vy = kui_ui::clampf((ui.mouse_pos.y - prev_y) * 30.0, -900.0, 900.0);
                la.primary_slide.release(ui.mouse_pos.x, vx, 0.16, rm);
                la.secondary_slide.release(ui.mouse_pos.y, vy, 0.16, rm);
            }
            let lx_v, lxa = la.primary_slide.value(rm);
            let ly_v, lya = la.secondary_slide.value(rm);
            lens_cx = lx_v;
            lens_cy = ly_v;
            if lxa || lya { needs_raf = true; }
        } else {
            la.bool_val = false;
        }
    }

    if needs_raf {
        ui.request_animation_frame();
    }

    st.color_idx = color_idx;
    st.photo_idx = photo_idx;
    st.size_idx = size_idx;
    st.bag_count = bag_count;
    st.viewer_open = viewer_open;
    st.zoom = zoom_on;

    let active_swatch = st_color_swatch(st, color_idx);

    var slides_row = kui_ui::div(ui).flex().w(stage_w * cur_pcount).h(stage_h);
    var pi: i64 = 0;
    while pi < cur_pcount {
        slides_row = slides_row.child(
            kui_ui::div(ui)
                .w(stage_w)
                .h(stage_h)
                .flex_none()
                .child(render_photo_canvas_color(ui, active_swatch, pi, stage_w, stage_h)),
        );
        pi += 1;
    }

    var stage_inner = kui_ui::div(ui)
        .id_u64(stage_eid)
        .role(kgpui::Role.Button)
        .aria_label(kui::tr(ui, st.label, "商品图片"))
        .tab_index(0)
        .focus_ring(p.focus)
        .relative()
        .w(stage_w)
        .h(stage_h)
        .bg(p.panel)
        .rounded(r_surf)
        .overflow_hidden()
        .cursor_pointer();

    if prev_color_idx >= 0 && fade_val < 0.999 {
        let prev_swatch = st_color_swatch(st, prev_color_idx);
        stage_inner = stage_inner.child(
            kui_ui::div(ui)
                .absolute().inset_0()
                .child(render_photo_canvas_color(ui, prev_swatch, prev_photo_idx, stage_w, stage_h))
        );
    }

    stage_inner = stage_inner.child(
        kui_ui::div(ui)
            .absolute()
            .top(0.0)
            .left(-track_pos * stage_w)
            .w(stage_w * cur_pcount)
            .h(stage_h)
            .opacity(fade_val)
            .child(slides_row),
    );

    if stage_hovered && sb.size.width > 1.0 && sb.size.height > 1.0 {
        let lx = kui_ui::clampf(lens_cx - sb.origin.x - LENS_SIZE * 0.5, 0.0, max(0.0, stage_w - LENS_SIZE));
        let ly = kui_ui::clampf(lens_cy - sb.origin.y - LENS_SIZE * 0.5, 0.0, max(0.0, stage_h - LENS_SIZE));
        let rel_x = kui_ui::clamp01((lens_cx - sb.origin.x) / max(1.0, stage_w));
        let rel_y = kui_ui::clamp01((lens_cy - sb.origin.y) / max(1.0, stage_h));
        let zw = stage_w * ZOOM;
        let zh = stage_h * ZOOM;
        let loupe = kui_ui::div(ui)
            .absolute()
            .left(lx)
            .top(ly)
            .size(LENS_SIZE)
            .rounded_full()
            .overflow_hidden()
            .bg(p.panel)
            .child(
                kui_ui::div(ui)
                    .absolute()
                    .left(LENS_SIZE * 0.5 - zw * rel_x)
                    .top(LENS_SIZE * 0.5 - zh * rel_y)
                    .w(zw)
                    .h(zh)
                    .child(render_photo_canvas_color(ui, active_swatch, photo_idx, zw, zh)),
            );
        stage_inner = stage_inner.child(loupe);
    }

    // Thumbnail rail
    var rail = kui_ui::div(ui)
        .role(kgpui::Role.TabList)
        .aria_label(kui::tr(ui, "Photos", "照片"))
        .relative()
        .flex()
        .gap(8.0)
        .flex_none();
    if vertical_rail {
        rail = rail.flex_col().w(THUMB_W);
    } else {
        rail = rail.flex_row().w_full().p(2.0).overflow_x_scroll();
    }

    var rti: i64 = 0;
    while rti < cur_pcount {
        let teid = kui_ui::eid_index(thumb_base, rti);
        let sel = rti == photo_idx;
        var alt_buf: u8[>..] = [];
        if ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese {
            format(alt_buf, "第 ", rti + 1, " 张：", photo_alt(ui, color_idx, rti));
        } else {
            format(alt_buf, "Photo ", rti + 1, ": ", photo_alt(ui, color_idx, rti));
        }
        rail = rail.child(
            kui_ui::div(ui)
                .id_u64(teid)
                .role(kgpui::Role.Tab)
                .aria_label(alt_buf)
                .selected(sel)
                .tab_index(if sel { 0 } else { -1 })
                .focus_ring(p.focus)
                .w(THUMB_W)
                .h(THUMB_H)
                .flex_none()
                .rounded(r_surf)
                .overflow_hidden()
                .opacity(if sel || ui.is_hovered(teid) { 1.0 } else { 0.64 })
                .cursor_pointer()
                .child(render_photo_canvas_color(ui, active_swatch, rti, THUMB_W, THUMB_H)),
        );
        rti += 1;
    }

    let ring_left = if vertical_rail { -2.0 } else { rail_pos * (THUMB_W + 8.0) };
    let ring_top = if vertical_rail { rail_pos * THUMB_STEP - 2.0 } else { 0.0 };
    rail = rail.child(
        kui_ui::div(ui)
            .absolute()
            .left(ring_left)
            .top(ring_top)
            .w(THUMB_W + 4.0)
            .h(THUMB_H + 4.0)
            .rounded(r_surf + 2.0)
            .border_2()
            .border_color(p.ink),
    );

    let media_block = if vertical_rail {
        kui_ui::div(ui).flex().gap(12.0).flex_none().child(rail).child(stage_inner)
    } else {
        kui_ui::div(ui).flex().flex_col().gap(12.0).flex_none().w(stage_w).child(stage_inner).child(rail)
    };

    var details = kui_ui::div(ui)
        .w(details_w)
        .min_w_0()
        .flex()
        .flex_col()
        .gap(16.0);

    if st.show_header {
        var bag_buf: u8[>..] = [];
        format(bag_buf, bag_count);
        let bag_pill = kui_ui::div(ui)
            .h(32.0)
            .px_pad(10.0)
            .rounded(r_surf)
            .border_1()
            .border_color(p.line)
            .bg(p.panel)
            .flex()
            .items_center()
            .gap(6.0)
            .flex_none()
            .child(kui::glyph_icon(ui, kui::Glyph.Bag, 16.0, p.secondary))
            .child(
                kui_ui::div(ui)
                    .text_size(13.0)
                    .font_medium()
                    .text_color(p.ink)
                    .whitespace_nowrap()
                    .child(kui_ui::text_el(ui, bag_buf)),
            );

        let title_str = if st.title.len > 0 { st.title } else { kui::tr(ui, "Washed linen duvet set", "水洗亚麻被套组") };
        let price_str = if st.price.len > 0 { st.price } else { "$248" };
        let note_str = if st.price_note.len > 0 { st.price_note } else { kui::tr(ui, "From $188 · queen shown", "单件 $188 · 展示为大床") };
        let copy_str = if st.description.len > 0 {
            st.description
        } else {
            kui::tr(
                ui,
                "Stonewashed European flax that softens with every wash. Hover the photo to look closer.",
                "石洗欧洲亚麻，越洗越柔。把指针移到图片上可以细看纹理。",
            )
        };

        let header_block = kui_ui::div(ui)
            .w_full()
            .flex()
            .flex_col()
            .gap(10.0)
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .flex()
                    .items_start()
                    .justify_between()
                    .gap(10.0)
                    .child(
                        kui_ui::div(ui)
                            .flex_1()
                            .min_w_0()
                            .text_size(28.0)
                            .line_height(30.8)
                            .font_medium()
                            .text_color(p.ink)
                            .child(kui_ui::text_el(ui, title_str)),
                    )
                    .child(bag_pill),
            )
            .child(
                kui_ui::div(ui)
                    .flex()
                    .items_center()
                    .gap(10.0)
                    .child(kui_ui::div(ui).text_size(22.0).line_height(30.8).font_medium().text_color(p.ink).child(kui_ui::text_el(ui, price_str)))
                    .child(kui_ui::div(ui).text_size(14.0).line_height(19.6).text_color(p.faint).child(kui_ui::text_el(ui, note_str))),
            )
            .child(
                kui_ui::div(ui)
                    .max_w(468.0)
                    .text_size(14.0)
                    .line_height(19.6)
                    .text_color(p.secondary)
                    .child(kui_ui::text_el(ui, copy_str)),
            );
        details = details.child(header_block);
    }

    // Color picker
    var swatches = kui_ui::div(ui).role(kgpui::Role.RadioGroup).relative().flex().gap(12.0);
    var swi: i64 = 0;
    while swi < ccount {
        let sweid = kui_ui::eid_index(color_base, swi);
        let csel = swi == color_idx;
        swatches = swatches.child(
            kui_ui::div(ui)
                .id_u64(sweid)
                .role(kgpui::Role.RadioButton)
                .aria_label(st_color_label(st, ui, swi))
                .checked(csel)
                .tab_index(if csel { 0 } else { -1 })
                .focus_ring(p.focus)
                .size(SWATCH_SIZE)
                .rounded_full()
                .bg(st_color_swatch(st, swi))
                .border_1()
                .border_color(p.line)
                .cursor_pointer(),
        );
        swi += 1;
    }
    swatches = swatches.child(
        kui_ui::div(ui)
            .absolute()
            .left(swatch_pos * SWATCH_STEP - 2.0)
            .top(-2.0)
            .size(SWATCH_SIZE + 4.0)
            .rounded_full()
            .border_2()
            .border_color(p.ink),
    );

    let color_picker = kui_ui::div(ui)
        .flex()
        .flex_col()
        .gap(10.0)
        .child(
            kui_ui::div(ui)
                .flex()
                .items_center()
                .gap(8.0)
                .text_size(14.0)
                .line_height(19.6)
                .child(kui_ui::div(ui).text_color(p.secondary).child(kui_ui::text_el(ui, kui::tr(ui, "Color", "颜色"))))
                .child(kui_ui::div(ui).font_medium().text_color(p.ink).child(kui_ui::text_el(ui, st_color_label(st, ui, color_idx)))),
        )
        .child(swatches);

    // Size picker matching Rust measurement & wrapping exact formula
    let size_val_str = if size_idx >= 0 && size_idx < scount {
        st_size_label(st, ui, size_idx)
    } else {
        kui::tr(ui, "Select a size", "选择尺码")
    };
    let size_gap: f32 = if details_w < 420.0 { 3.0 } else { 6.0 };
    var naturals: f32[>..] = [];
    var natural_sum: f32 = 0.0;
    var szi: i64 = 0;
    while szi < scount {
        let lbl = st_size_label(st, ui, szi);
        let nw = kui_ui::clampf(kui_ui::measure_text_width(lbl, 14.0) + 5.0, 34.0, max(34.0, details_w));
        naturals.push(nw);
        natural_sum += nw;
        szi += 1;
    }
    let total_gaps = max(0, scount - 1) * size_gap;
    let wrap = natural_sum + total_gaps > details_w + 0.5;
    let mobile_wrap = wrap || ui.viewport_w < 460.0;
    let target_row = max(natural_sum, floor(details_w) - 1.0 - total_gaps);
    let extra: f32 = if wrap || scount == 0 { 0.0 } else { max(0.0, target_row - natural_sum) / scount };

    var slot_widths: f32[>..] = [];
    var slot_lefts: f32[>..] = [];
    var cur_x: f32 = 0.0;
    szi = 0;
    while szi < scount {
        let sw = min(details_w, min(SIZE_W, floor(naturals[szi] + extra)));
        slot_widths.push(sw);
        slot_lefts.push(cur_x);
        cur_x += sw + size_gap;
        szi += 1;
    }

    var sizes_row = kui_ui::div(ui).role(kgpui::Role.RadioGroup).relative().flex().gap(size_gap);
    if mobile_wrap {
        sizes_row = sizes_row.flex_wrap();
    }

    let clamped_sp = kui_ui::clampf(size_pos, 0.0, max(0.0, (scount - 1) as f32));
    if !wrap && size_idx >= 0 && scount > 0 {
        let i0 = min(scount - 1, max(0, floor(clamped_sp) as i64));
        let i1 = min(scount - 1, i0 + 1);
        let frac = kui_ui::clamp01(clamped_sp - i0);
        let fl = slot_lefts[i0] + (slot_lefts[i1] - slot_lefts[i0]) * frac;
        let fw = slot_widths[i0] + (slot_widths[i1] - slot_widths[i0]) * frac;
        sizes_row = sizes_row.child(
            kui_ui::div(ui)
                .absolute()
                .left(fl)
                .top(0.0)
                .w(fw)
                .h(SIZE_H)
                .rounded(r_surf)
                .bg(p.ink),
        );
    }

    szi = 0;
    while szi < scount {
        let szeid = kui_ui::eid_index(size_base, szi);
        let unavail = st_size_sold_out(st, color_idx, szi);
        let sel = size_idx == szi;
        let highlighted = if wrap { sel } else { size_idx >= 0 && abs(clamped_sp - szi) < 0.5 };
        let tcol = if unavail { p.faint } else if highlighted { p.neutral_inverse } else { p.ink };
        let slbl = st_size_label(st, ui, szi);
        let sw_this = slot_widths[szi];
        let is_tab_stop = (size_idx >= 0 && sel) || (size_idx < 0 && szi == 0 && !unavail);
        var sbtn = kui_ui::div(ui)
            .id_u64(szeid)
            .role(kgpui::Role.RadioButton)
            .aria_label(slbl)
            .checked(sel)
            .disabled(unavail)
            .tab_index(if unavail { -1 } else if is_tab_stop { 0 } else { -1 })
            .focus_ring(p.focus)
            .relative()
            .w(sw_this)
            .h(SIZE_H)
            .flex_none()
            .rounded(r_surf)
            .border_1()
            .border_color(if sel { p.ink } else { p.line })
            .flex()
            .items_center()
            .justify_center()
            .text_size(14.0)
            .font_medium()
            .text_color(tcol)
            .whitespace_nowrap()
            .child(kui_ui::text_el(ui, slbl));
        if wrap && sel {
            sbtn = sbtn.bg(p.ink);
        }
        if !unavail {
            sbtn = sbtn.cursor_pointer();
        } else {
            sbtn = sbtn.opacity(0.45).child(
                kui_ui::div(ui)
                    .absolute()
                    .top(SIZE_H * 0.5)
                    .left(6.0)
                    .w(max(1.0, sw_this - 12.0))
                    .h(1.0)
                    .bg(p.faint),
            );
        }
        sizes_row = sizes_row.child(sbtn);
        szi += 1;
    }

    let size_picker = kui_ui::div(ui)
        .flex()
        .flex_col()
        .gap(10.0)
        .child(
            kui_ui::div(ui)
                .flex()
                .items_center()
                .gap(8.0)
                .text_size(14.0)
                .line_height(19.6)
                .child(kui_ui::div(ui).text_color(p.secondary).child(kui_ui::text_el(ui, kui::tr(ui, "Size", "尺码"))))
                .child(kui_ui::div(ui).font_medium().text_color(p.ink).child(kui_ui::text_el(ui, size_val_str))),
        )
        .child(sizes_row);

    details = details.child(color_picker).child(size_picker);

    if st.show_footer {
        let add_lbl = kui::tr(ui, "Add to bag", "加入购物袋");
        let add_btn = kui_ui::div(ui)
            .id_u64(add_eid)
            .role(kgpui::Role.Button)
            .aria_label(add_lbl)
            .tab_index(0)
            .focus_ring(p.focus)
            .w_full()
            .h(50.0)
            .rounded(r_surf)
            .bg(if ui.is_hovered(add_eid) { kui::primary_hover(p, 0.12) } else { p.bright })
            .flex()
            .items_center()
            .justify_center()
            .cursor_pointer()
            .text_size(16.0)
            .font_medium()
            .text_color(p.inverse)
            .whitespace_nowrap()
            .child(kui_ui::text_el(ui, add_lbl));
        details = details.child(add_btn);

        let sold_out_note: const u8[:] = if color_idx == 0 {
            kui::tr(ui, "Sold out in oat: Cal king", "燕麦色缺货：加长特大")
        } else if color_idx == 1 {
            kui::tr(ui, "Sold out in forest: King, Cal king", "森林绿色缺货：特大、加长特大")
        } else {
            ""
        };
        if sold_out_note.len > 0 {
            details = details.child(
                kui_ui::div(ui)
                    .text_size(12.0)
                    .text_color(p.faint)
                    .child(kui_ui::text_el(ui, sold_out_note)),
            );
        }
    }

    var body = kui_ui::div(ui)
        .w(total_w)
        .max_w(total_w)
        .flex()
        .gap(DETAILS_GAP)
        .child(media_block)
        .child(details);
    if wide {
        body = body.flex_row().items_start();
    } else {
        body = body.flex_col();
    }

    var root = kui_ui::div(ui)
        .relative()
        .w_full()
        .p(edge_pad)
        .bg(p.stage)
        .text_color(p.ink)
        .flex()
        .justify_center()
        .child(body);

    // Fullscreen viewer with shared-rect morph & click-to-zoom / pan
    if viewer_open || viewer_t > 0.001 {
        let vw_win = max(1.0, ui.viewport_w);
        let vh_win = max(1.0, ui.viewport_h);
        let v_pad: f32 = if vh_win < 640.0 { 12.0 } else { 48.0 };
        let full_w = min(max(1.0, vw_win - v_pad * 2.0), max(1.0 / 0.8, vh_win - v_pad * 2.0) * 0.8);
        let full_h = full_w / 0.8;

        let bx = if sb.size.width > 1.0 { sb.origin.x } else { (vw_win - stage_w) * 0.5 };
        let by = if sb.size.height > 1.0 { sb.origin.y } else { (vh_win - stage_h) * 0.5 };
        let bw = if sb.size.width > 1.0 { sb.size.width } else { stage_w };
        let bh = if sb.size.height > 1.0 { sb.size.height } else { stage_h };

        let v_left = bx + ((vw_win - full_w) * 0.5 - bx) * viewer_t;
        let v_top = by + ((vh_win - full_h) * 0.5 - by) * viewer_t;
        let fw = bw + (full_w - bw) * viewer_t;
        let fh = bh + (full_h - bh) * viewer_t;

        let overflow_x = max(0.0, fw * zoom_val - fw);
        let overflow_y = max(0.0, fh * zoom_val - fh);
        let pan_x = overflow_x * (0.5 - kui_ui::clamp01((viewer_cursor_x - v_left) / max(1.0, fw)));
        let pan_y = overflow_y * (0.5 - kui_ui::clamp01((viewer_cursor_y - v_top) / max(1.0, fh)));

        var cnt_buf: u8[>..] = [];
        format(cnt_buf, photo_idx + 1, " / ", cur_pcount);

        let hint_str = if zoom_on {
            kui::tr(ui, "Move to pan, click to zoom out", "移动查看，点击缩小")
        } else {
            kui::tr(ui, "Click the photo to zoom", "点击图片放大")
        };

        let frame = kui_ui::div(ui)
            .absolute()
            .left(v_left)
            .top(v_top)
            .w(fw)
            .h(fh)
            .rounded(r_surf)
            .overflow_hidden()
            .opacity(max(0.04, viewer_t))
            .child(
                kui_ui::div(ui)
                    .relative()
                    .left(pan_x)
                    .top(pan_y)
                    .w(fw * zoom_val)
                    .h(fh * zoom_val)
                    .child(render_photo_canvas_color(ui, active_swatch, photo_idx, fw * zoom_val, fh * zoom_val)),
            );

        let photo_hit = kui_ui::div(ui)
            .id_u64(viewer_photo_eid)
            .role(kgpui::Role.Button)
            .aria_label(kui::tr(ui, "Toggle zoom", "切换缩放"))
            .tab_index(0)
            .focus_ring(p.focus)
            .cursor_pointer()
            .absolute()
            .left(v_left)
            .top(v_top)
            .w(fw)
            .h(fh);

        let counter = kui_ui::div(ui)
            .absolute()
            .top(v_top + 20.0)
            .left(v_left + 24.0)
            .text_size(14.0)
            .line_height(20.0)
            .font_medium()
            .text_color(p.ink)
            .opacity(viewer_t)
            .child(kui_ui::text_el(ui, cnt_buf));

        let hint = kui_ui::div(ui)
            .absolute()
            .top(v_top + fh - 32.0)
            .left(v_left)
            .w(fw)
            .flex()
            .justify_center()
            .text_size(12.0)
            .line_height(16.0)
            .text_color(p.faint)
            .opacity(viewer_t)
            .child(kui_ui::text_el(ui, hint_str));

        let close_btn = kui_ui::div(ui)
            .id_u64(viewer_close_eid)
            .role(kgpui::Role.Button)
            .aria_label(kui::tr(ui, "Close", "关闭"))
            .tab_index(0)
            .focus_ring(p.focus)
            .absolute()
            .top(v_top + 12.0)
            .left(v_left + fw - 52.0)
            .size(36.0)
            .rounded_full()
            .bg(p.panel)
            .hover_bg(p.tray)
            .border_1()
            .border_color(p.line)
            .opacity(viewer_t)
            .flex()
            .items_center()
            .justify_center()
            .cursor_pointer()
            .child(kui::glyph_icon(ui, kui::Glyph.Close, 16.0, p.ink));

        let viewer_overlay = kui_ui::div(ui)
            .id_u64(viewer_bg_eid)
            .overlay()
            .role(kgpui::Role.Dialog)
            .aria_label(kui::tr(ui, st.label, "商品图片"))
            .absolute()
            .inset_0()
            .bg(p.stage.opacity(0.94 * viewer_t))
            .overflow_hidden()
            .child(frame)
            .child(photo_hit)
            .child(counter)
            .child(hint)
            .child(close_btn);
        root = root.child(viewer_overlay);
    }

    root
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    var st = new("kui-product-gallery-demo");
    st.max_width = 824.0;
    render(st, ui)
}
