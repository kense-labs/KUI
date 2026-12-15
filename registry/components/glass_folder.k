// GlassFolder — Translucent frosted-glass folder illustration whose pocket tips open on hover/focus/click.
// Source-to-source pure-K translation of upstream `registry/src/components/glass_folder.rs`.

namespace kui_glass_folder;

import std;
import math;
import engine.color;
import engine.geom;
import engine.motion;
import engine.draw;
import engine.path;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.pro_icons;
import components.pro_chrome;

// ── Geometry & Motion helpers matching upstream glass_folder.rs ───────────────

fn gf_lerp(a: f32, b: f32, t: f32) -> f32 {
    a + (b - a) * t
}

fn gf_clamp(v: f32, lo: f32, hi: f32) -> f32 {
    if v < lo { lo } else if v > hi { hi } else { v }
}

fn is_reduced(ui: const kui_ui::Ui&) -> bool {
    kui::disabled_motion() || ui.reduced_motion
}

fn slide_get(s: kui_ui::Slide&, ui: kui_ui::Ui&, reduced: bool) -> f32 {
    let v, act = s.value(reduced);
    if act { ui.request_animation_frame(); }
    v
}

// Pose `(tx, ty, deg_clockwise)` in `600 x 500` folder units for document `slot` of `count`.
fn document_pose(slot: i64, count: i64, open_t: f32) -> f32, f32, f32 {
    if count <= 0 {
        return 160.0, 66.0, 0.0;
    }
    if count == 1 {
        return gf_lerp(160.0, 164.0, open_t), gf_lerp(68.0, 52.0, open_t), gf_lerp(-3.0, -6.0, open_t);
    }
    if count == 2 {
        if slot == 0 {
            return gf_lerp(72.0, 60.0, open_t), gf_lerp(78.0, 66.0, open_t), gf_lerp(5.0, 8.5, open_t);
        }
        return gf_lerp(244.0, 254.0, open_t), gf_lerp(68.0, 54.0, open_t), gf_lerp(-4.0, -6.5, open_t);
    }
    if count == 3 {
        if slot == 0 {
            return gf_lerp(40.0, 32.0, open_t), gf_lerp(80.0, 70.0, open_t), gf_lerp(6.0, 9.0, open_t);
        }
        if slot == 1 {
            return gf_lerp(280.0, 286.0, open_t), gf_lerp(80.0, 76.0, open_t), gf_lerp(6.0, 5.0, open_t);
        }
        return gf_lerp(160.0, 166.0, open_t), gf_lerp(66.0, 52.0, open_t), gf_lerp(-4.0, -7.0, open_t);
    }
    let last: f32 = if count > 1 { count - 1 } else { 1 };
    let u = slot / last;
    let base_x = gf_lerp(26.0, 294.0, u);
    let fan_x = base_x + (u - 0.5) * 24.0 * open_t;
    let arch = abs(u - 0.5) * 2.0;
    let base_y = gf_lerp(64.0, 84.0, arch);
    let fan_y = base_y - gf_lerp(15.0, 6.0, arch) * open_t;
    let base_deg = if slot + 1 == count { -4.0 } else { gf_lerp(7.0, 4.0, u) };
    let fan_deg = base_deg + (if slot + 1 == count { -3.0 } else { 2.5 }) * open_t;
    return fan_x, fan_y, fan_deg;
}

// Build the exact `600 x 500` back folder silhouette with smoothstep top-left tab ramp (`r = 38`).
fn build_folder_back_path(pb: kui_ui::PathBuilder&, ox: f32, oy: f32, sc: f32, y_shift: f32 = 0.0, inset: f32 = 0.0) {
    pb.reset();
    let r = max(6.0, 38.0 - inset);
    let x0 = inset;
    let x1 = 600.0 - inset;
    let y0 = inset + y_shift;
    let y_sh = 38.0 + inset + y_shift;
    let y1 = 500.0 - inset + y_shift;

    pb.move_to(kui_ui::point(ox + (x0 + r) * sc, oy + y0 * sc));
    pb.line_to(kui_ui::point(ox + 176.0 * sc, oy + y0 * sc));
    for i in 1..15 {
        let s: f32 = i / 14.0;
        let fx = 176.0 + 70.0 * s;
        let fy = y0 + (y_sh - y0) * s * s * (3.0 - 2.0 * s);
        pb.line_to(kui_ui::point(ox + fx * sc, oy + fy * sc));
    }
    pb.line_to(kui_ui::point(ox + (x1 - r) * sc, oy + y_sh * sc));
    pb.quad_to(kui_ui::point(ox + x1 * sc, oy + y_sh * sc), kui_ui::point(ox + x1 * sc, oy + (y_sh + r) * sc));
    pb.line_to(kui_ui::point(ox + x1 * sc, oy + (y1 - r) * sc));
    pb.quad_to(kui_ui::point(ox + x1 * sc, oy + y1 * sc), kui_ui::point(ox + (x1 - r) * sc, oy + y1 * sc));
    pb.line_to(kui_ui::point(ox + (x0 + r) * sc, oy + y1 * sc));
    pb.quad_to(kui_ui::point(ox + x0 * sc, oy + y1 * sc), kui_ui::point(ox + x0 * sc, oy + (y1 - r) * sc));
    pb.line_to(kui_ui::point(ox + x0 * sc, oy + (y0 + r) * sc));
    pb.quad_to(kui_ui::point(ox + x0 * sc, oy + y0 * sc), kui_ui::point(ox + (x0 + r) * sc, oy + y0 * sc));
    pb.close();
}

// Build a rotated rounded rectangle clipped linearly at y <= 496 without distorting angled edges.
fn build_rotated_round_rect(
    pb: kui_ui::PathBuilder&,
    ox: f32,
    oy: f32,
    sc: f32,
    pivot_x: f32,
    pivot_y: f32,
    cos_r: f32,
    sin_r: f32,
    lx0: f32,
    ly0: f32,
    lx1: f32,
    ly1: f32,
    rad: f32,
) {
    pb.reset();
    let r = min(rad, min((lx1 - lx0) * 0.5, (ly1 - ly0) * 0.5));
    let pi_f = PI as f32;
    let n_arc: i64 = 5;
    let cxs: f32[4] = [lx1 - r, lx1 - r, lx0 + r, lx0 + r];
    let cys: f32[4] = [ly0 + r, ly1 - r, ly1 - r, ly0 + r];
    let a0s: f32[4] = [-pi_f * 0.5, 0.0, pi_f * 0.5, pi_f];

    // Collect polygon points, then Sutherland-Hodgman clip against fy <= 496.0
    var pxs: f32[..32] = [];
    var pys: f32[..32] = [];
    for ci in 0..4 {
        for si in 0..(n_arc + 1) {
            let ang = a0s[ci] + pi_f * 0.5 * (si / (n_arc as f32));
            let dx = cxs[ci] + cos(ang) * r - 140.0;
            let dy = cys[ci] + sin(ang) * r - 175.0;
            pxs.push(pivot_x + dx * cos_r - dy * sin_r);
            pys.push(pivot_y + dx * sin_r + dy * cos_r);
        }
    }
    let y_max: f32 = 496.0;
    var first = true;
    let n = pxs.len;
    var i: i64 = 0;
    while i < n {
        let j = (i + 1) % n;
        let ax = pxs[i]; let ay = pys[i];
        let bx = pxs[j]; let by = pys[j];
        let a_in = ay <= y_max;
        let b_in = by <= y_max;
        if a_in {
            let pt = kui_ui::point(ox + ax * sc, oy + ay * sc);
            if first { pb.move_to(pt); first = false; } else { pb.line_to(pt); }
        }
        if a_in != b_in {
            let t = (y_max - ay) / (by - ay);
            let ix = ax + (bx - ax) * t;
            let pt = kui_ui::point(ox + ix * sc, oy + y_max * sc);
            if first { pb.move_to(pt); first = false; } else { pb.line_to(pt); }
        }
        i += 1;
    }
    if !first { pb.close(); }
}

// Build the foreshortened front pocket polygon (`y_top = lerp(108, 124, open_t)`, flaring by `9.5 * open_t` at top).
fn build_front_pocket_path(
    pb: kui_ui::PathBuilder&,
    ox: f32,
    oy: f32,
    sc: f32,
    open_t: f32,
    v0: f32 = 0.0,
    v1: f32 = 1.0,
    inset: f32 = 0.0,
) {
    pb.reset();
    let y_top = gf_lerp(108.0, 124.0, open_t);
    let y_bot: f32 = 500.0;
    let r_top = gf_lerp(38.0, 18.0, open_t);
    let r_bot: f32 = 38.0;

    let fy0 = y_top + (y_bot - y_top) * v0 + inset;
    let fy1 = y_top + (y_bot - y_top) * v1 - inset;
    let flare0 = 9.5 * open_t * (1.0 - v0);
    let flare1 = 9.5 * open_t * (1.0 - v1);
    let xl0 = -flare0 + inset;
    let xr0 = 600.0 + flare0 - inset;
    let xl1 = -flare1 + inset;
    let xr1 = 600.0 + flare1 - inset;

    let rt = if v0 <= 0.01 { max(4.0, r_top - inset) } else { 0.0 };
    let rb = if v1 >= 0.99 { max(4.0, r_bot - inset) } else { 0.0 };

    pb.move_to(kui_ui::point(ox + (xl0 + rt) * sc, oy + fy0 * sc));
    pb.line_to(kui_ui::point(ox + (xr0 - rt) * sc, oy + fy0 * sc));
    if rt > 0.5 {
        let xr_rt = 600.0 + 9.5 * open_t * (1.0 - (v0 + rt / (y_bot - y_top))) - inset;
        pb.quad_to(kui_ui::point(ox + xr0 * sc, oy + fy0 * sc), kui_ui::point(ox + xr_rt * sc, oy + (fy0 + rt) * sc));
    }
    if rb > 0.5 {
        let xr_rb = 600.0 + 9.5 * open_t * (1.0 - (v1 - rb / (y_bot - y_top))) - inset;
        pb.line_to(kui_ui::point(ox + xr_rb * sc, oy + (fy1 - rb) * sc));
        pb.quad_to(kui_ui::point(ox + xr1 * sc, oy + fy1 * sc), kui_ui::point(ox + (xr1 - rb) * sc, oy + fy1 * sc));
        pb.line_to(kui_ui::point(ox + (xl1 + rb) * sc, oy + fy1 * sc));
        let xl_rb = -9.5 * open_t * (1.0 - (v1 - rb / (y_bot - y_top))) + inset;
        pb.quad_to(kui_ui::point(ox + xl1 * sc, oy + fy1 * sc), kui_ui::point(ox + xl_rb * sc, oy + (fy1 - rb) * sc));
    } else {
        pb.line_to(kui_ui::point(ox + xr1 * sc, oy + fy1 * sc));
        pb.line_to(kui_ui::point(ox + xl1 * sc, oy + fy1 * sc));
    }
    if rt > 0.5 {
        let xl_rt = -9.5 * open_t * (1.0 - (v0 + rt / (y_bot - y_top))) + inset;
        pb.line_to(kui_ui::point(ox + xl_rt * sc, oy + (fy0 + rt) * sc));
        pb.quad_to(kui_ui::point(ox + xl0 * sc, oy + fy0 * sc), kui_ui::point(ox + (xl0 + rt) * sc, oy + fy0 * sc));
    } else {
        pb.line_to(kui_ui::point(ox + xl0 * sc, oy + fy0 * sc));
    }
    pb.close();
}

// ── State & Builders ─────────────────────────────────────────────────────────

struct FolderDoc {
    text: u8[..64] = [],
}

struct GlassFolder {
    id_str: const u8[:] = "glass-folder",
    label: const u8[:] = "",
    has_color: bool = false,
    color: kgpui::Hsla = kgpui::Hsla { .. },
    doc_count: i64 = 3,
    documents: FolderDoc[..5] = [],
    width_opt: f32 = 0.0,
    height_opt: f32 = 0.0,
    loading: bool = false,
    empty: bool = false,
    hovered: bool = false,
    pinned_open: bool = false,
    key_pressed: bool = false,
    event_open_changed: bool = false,
    hover_slide: kui_ui::Slide = kui_ui::Slide {},
    open_slide: kui_ui::Slide = kui_ui::Slide {},
    press_slide: kui_ui::Slide = kui_ui::Slide {},
    tilt_x: kui_ui::Slide = kui_ui::Slide {},
    tilt_y: kui_ui::Slide = kui_ui::Slide {},
    inited: bool = false,
}

fn new(id: const u8[:] = "glass-folder") -> GlassFolder {
    GlassFolder {
        id_str: id,
        doc_count: 3,
        hover_slide: kui_ui::slide_new(0.0),
        open_slide: kui_ui::slide_new(0.0),
        press_slide: kui_ui::slide_snappy(0.0),
        tilt_x: kui_ui::slide_snappy(0.0),
        tilt_y: kui_ui::slide_snappy(0.0),
        inited: true,
        ..
    }
}

fn with_label(st: GlassFolder, lbl: const u8[:]) -> GlassFolder {
    var out = st;
    out.label = lbl;
    out
}

fn with_color(st: GlassFolder, col: kgpui::Hsla) -> GlassFolder {
    var out = st;
    out.has_color = true;
    out.color = col;
    out
}

fn set_color(st: GlassFolder&, col: kgpui::Hsla) {
    st.has_color = true;
    st.color = col;
}

fn with_document_count(st: GlassFolder, n: i64) -> GlassFolder {
    var out = st;
    var c = n;
    if c < 0 { c = 0; }
    if c > 5 { c = 5; }
    out.doc_count = c;
    out
}

fn with_documents(st: GlassFolder, docs: const (const u8[:])[:]) -> GlassFolder {
    var out = st;
    let n = min(5, docs.len);
    out.documents.resize(n, FolderDoc {});
    var i: i64 = 0;
    while i < n {
        let src = docs[i];
        let m = min(64, src.len);
        out.documents[i].text.resize(m, 0);
        var j: i64 = 0;
        while j < m {
            out.documents[i].text[j] = src[j];
            j += 1;
        }
        i += 1;
    }
    out.doc_count = out.documents.len;
    out
}

fn with_open(st: GlassFolder, open: bool) -> GlassFolder {
    var out = st;
    out.pinned_open = open;
    out.open_slide.reset(if open { 1.0 } else { 0.0 });
    out
}

fn is_open(st: const GlassFolder&) -> bool {
    st.pinned_open
}

fn set_open(st: GlassFolder&, open: bool, ui: kui_ui::Ui&) {
    if st.pinned_open == open { return; }
    st.pinned_open = open;
    st.event_open_changed = true;
    st.open_slide.duration(if open { 1.0 } else { 0.0 }, 0.48, is_reduced(ui));
    ui.request_animation_frame();
}

fn with_width(st: GlassFolder, w: f32) -> GlassFolder {
    var out = st;
    out.width_opt = max(0.0, w);
    out
}

fn with_height(st: GlassFolder, h: f32) -> GlassFolder {
    var out = st;
    out.height_opt = max(0.0, h);
    out
}

fn with_loading(st: GlassFolder, on: bool) -> GlassFolder {
    var out = st;
    out.loading = on;
    out
}

fn with_empty(st: GlassFolder, on: bool) -> GlassFolder {
    var out = st;
    out.empty = on;
    out
}

fn ensure_init(st: GlassFolder&) {
    if !st.inited {
        st.doc_count = 3;
        st.hovered = false;
        st.pinned_open = false;
        st.hover_slide = kui_ui::slide_new(0.0);
        st.open_slide = kui_ui::slide_new(0.0);
        st.press_slide = kui_ui::slide_snappy(0.0);
        st.tilt_x = kui_ui::slide_snappy(0.0);
        st.tilt_y = kui_ui::slide_snappy(0.0);
        st.inited = true;
    }
}

fn render(st: GlassFolder&, ui: kui_ui::Ui&) -> kui_ui::El {
    ensure_init(st);
    let p = kui::pro_palette();
    let dark = kui::theme_global().mode == kui::ThemeMode.Dark;
    let reduced = is_reduced(ui);
    let _zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let base = kui_ui::eid_hash(st.id_str);
    let stage_id = kui_ui::eid_child(base, "stage");
    st.event_open_changed = false;

    if st.loading {
        let phase = if reduced { 0.0 } else {
            let f = (kui_ui::now_secs() as f32) / 1.4;
            ui.request_animation_frame();
            f - floor(f)
        };
        return kui_ui::div(ui)
            .id_u64(stage_id)
            .w_full()
            .h(if st.height_opt > 10.0 { st.height_opt } else { 240.0 })
            .flex_col()
            .items_center()
            .justify_center()
            .gap(12.0)
            .child(kui::pro_skeleton_bar_shimmer(ui, 156.0, 126.0, 16.0, phase))
            .child(kui::pro_skeleton_bar_shimmer(ui, 112.0, 12.0, 6.0, phase));
    }

    if st.empty {
        return kui_ui::div(ui)
            .id_u64(stage_id)
            .w_full()
            .h(if st.height_opt > 10.0 { st.height_opt } else { 240.0 })
            .flex_col()
            .items_center()
            .justify_center()
            .child(kui::pro_empty_state(
                ui,
                kui::ProIcon.Folder,
                kui::tr(ui, "Empty folder", "空文件夹"),
                kui::tr(ui, "Add documents to preview them inside.", "添加文档即可在此预览。"),
            ));
    }

    // Responsive 3:2 stage measurement (fits 320px/390px mobile AND shrinks cleanly on resize)
    let hb = ui.bounds_of(stage_id);
    let vp_cap = max(220.0, ui.viewport_w - 24.0);
    let avail_w = if st.width_opt > 20.0 {
        min(st.width_opt, vp_cap)
    } else if hb.size.width > 20.0 {
        min(hb.size.width, vp_cap)
    } else {
        min(420.0, vp_cap)
    };
    let stage_w = min(420.0, max(220.0, avail_w));
    let stage_h = if st.height_opt > 20.0 { st.height_opt } else { round(stage_w * (2.0 / 3.0)) };

    let is_hov = ui.is_hovered(stage_id);
    let focused = ui.is_focused(stage_id);
    if is_hov != st.hovered {
        st.hovered = is_hov;
        if !is_hov {
            if abs(st.tilt_x.to) > 0.002 { st.tilt_x.duration(0.0, 0.36, reduced); }
            if abs(st.tilt_y.to) > 0.002 { st.tilt_y.duration(0.0, 0.36, reduced); }
        }
    }

    if is_hov && hb.size.width > 4.0 && hb.size.height > 4.0 {
        let nx = gf_clamp(((ui.mouse_pos.x - hb.origin.x) / hb.size.width - 0.5) * 2.0, -1.0, 1.0);
        let ny = gf_clamp(((ui.mouse_pos.y - hb.origin.y) / hb.size.height - 0.5) * 2.0, -1.0, 1.0);
        if abs(st.tilt_x.to - nx) > 0.002 { st.tilt_x.duration(nx, 0.18, reduced); }
        if abs(st.tilt_y.to - ny) > 0.002 { st.tilt_y.duration(ny, 0.18, reduced); }
    }

    // Focus-guarded keyboard toggle (`Return` / `Space`) with press feedback
    if focused {
        var ev_i: i64 = 0;
        while ev_i < ui.events.len {
            let ev = ui.events[ev_i];
            if ev.kind == kui_ui::UiEventKind.KeyDown {
                let kn = ui.event_key_name(ev);
                if kn == "Return" || kn == "Space" {
                    st.key_pressed = true;
                    st.pinned_open = !st.pinned_open;
                    st.event_open_changed = true;
                }
            } else if ev.kind == kui_ui::UiEventKind.KeyUp {
                let kn = ui.event_key_name(ev);
                if kn == "Return" || kn == "Space" {
                    st.key_pressed = false;
                }
            }
            ev_i += 1;
        }
    } else {
        st.key_pressed = false;
    }

    if ui.was_clicked(stage_id) && !ui.click_from_keyboard {
        st.pinned_open = !st.pinned_open;
        st.event_open_changed = true;
    }

    let is_down = ui.is_pressed(stage_id) || st.key_pressed;
    let press_tgt: f32 = if is_down { 1.0 } else { 0.0 };
    if abs(st.press_slide.to - press_tgt) > 0.002 {
        st.press_slide.duration(press_tgt, if is_down { 0.08 } else { 0.14 }, reduced);
    }

    // Focus-peek parity: hover OR (focused && !pinned_open) triggers 30% peek
    let target_peek: f32 = if st.hovered || (focused && !st.pinned_open) { 1.0 } else { 0.0 };
    let target_open: f32 = if st.pinned_open { 1.0 } else { 0.0 };
    if abs(st.hover_slide.to - target_peek) > 0.002 {
        st.hover_slide.duration(target_peek, 0.24, reduced);
    }
    if abs(st.open_slide.to - target_open) > 0.002 {
        st.open_slide.duration(target_open, 0.48, reduced);
    }

    let hover_t = if reduced { target_peek } else { gf_clamp(slide_get(st.hover_slide, ui, reduced), 0.0, 1.0) };
    let full_open_t = if reduced { target_open } else { gf_clamp(slide_get(st.open_slide, ui, reduced), 0.0, 1.0) };
    let press_t = if reduced { 0.0 } else { gf_clamp(slide_get(st.press_slide, ui, reduced), 0.0, 1.0) };
    let cur_tx = if reduced { 0.0 } else { gf_clamp(slide_get(st.tilt_x, ui, reduced), -1.0, 1.0) };
    let cur_ty = if reduced { 0.0 } else { gf_clamp(slide_get(st.tilt_y, ui, reduced), -1.0, 1.0) };

    let open_t = gf_clamp(full_open_t + 0.30 * hover_t * (1.0 - full_open_t), 0.0, 1.0);

    // Exact Rust folder scale: fit_w * 0.31 (~130.2px at 420x280)
    let fit_w = min(stage_w, stage_h * 1.5);
    let icon_scale = gf_lerp(1.0, 1.03, open_t);
    let press_scale = 1.0 - 0.026 * press_t;
    let folder_w = (fit_w * 0.31) * icon_scale * press_scale;
    let sc = folder_w / 600.0;
    let folder_h = 500.0 * sc;
    let par_dx = cur_tx * 5.5;
    let par_dy = cur_ty * 3.8 - hover_t * 2.2 + press_t * 1.8;
    let ox = (stage_w - folder_w) * 0.5 + par_dx;
    let oy = (stage_h - folder_h) * 0.5 + par_dy;

    let back_c = if st.has_color {
        st.color
    } else if dark {
        kui_ui::rgb(0x3e8fc7)
    } else {
        kui_ui::rgb(0x5bb7ea)
    };
    let sh_c = if dark { kgpui::black() } else { kui_ui::rgb(0x3c82b4) };
    let paper_top_c = if dark { kui_ui::rgb(0x2c2f38) } else { kui_ui::rgb(0xfbfdff) };
    let paper_bot_c = if dark { kui_ui::rgb(0x23262f) } else { kui_ui::rgb(0xe2eaf3) };
    let paper_stroke_rgb = if dark { kgpui::white() } else { kui_ui::rgb(0x1a3d61) };
    let line_c = if dark { kui_ui::rgb(0xe0f0ff).with_alpha(0.27) } else { kui_ui::rgb(0x14385c).with_alpha(0.19) };
    let doc_sh_c = if dark { kgpui::black().with_alpha(0.14) } else { kui_ui::rgb(0x001e3c).with_alpha(0.08) };
    let glass_top_c = if st.has_color {
        kui::pro_mix_color(st.color, kgpui::white(), 0.32)
    } else if dark {
        kui_ui::rgb(0x5eb8e8)
    } else {
        kui_ui::rgb(0x88d6f8)
    };
    let glass_bot_c = if st.has_color {
        kui::pro_mix_color(st.color, kgpui::black(), 0.22)
    } else if dark {
        kui_ui::rgb(0x2c80bc)
    } else {
        kui_ui::rgb(0x44a8dc)
    };
    let depth_c = if dark { kui_ui::rgb(0x001226) } else { kui_ui::rgb(0x00284b) };

    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };

    // 1) Soft multi-pass ambient drop shadow under the back folder silhouette
    let sh_passes: i64 = 5;
    for sp in 0..sh_passes {
        let frac: f32 = sp / ((sh_passes - 1) as f32);
        let spread = 2.0 + frac * 14.0;
        let y_drop = 8.0 + frac * 22.0;
        let a_sh = (if dark { 0.14 } else { 0.085 }) * (1.0 - frac * 0.68);
        build_folder_back_path(pb, ox, oy, sc, y_drop, -spread);
        pb.fill_into(dl, sh_c.with_alpha(a_sh));
    }

    // 2) Back folder silhouette + inner top highlight rim
    build_folder_back_path(pb, ox, oy, sc, 0.0, 0.0);
    pb.fill_into(dl, back_c);

    pb.reset();
    pb.move_to(kui_ui::point(ox + 38.0 * sc, oy + 2.5 * sc));
    pb.line_to(kui_ui::point(ox + 176.0 * sc, oy + 2.5 * sc));
    for i in 1..15 {
        let s: f32 = i / 14.0;
        let fx = 176.0 + 70.0 * s;
        let fy = 2.5 + 38.0 * s * s * (3.0 - 2.0 * s);
        pb.line_to(kui_ui::point(ox + fx * sc, oy + fy * sc));
    }
    pb.line_to(kui_ui::point(ox + 562.0 * sc, oy + 40.5 * sc));
    pb.stroke_into(dl, 1.5, kgpui::white().with_alpha(if dark { 0.42 } else { 0.64 }));

    // 3) Angled paper documents with smooth shading & exact upstream DOC_LINES
    let doc_ly: f32[7] = [87.0, 115.0, 143.0, 171.0, 199.0, 227.0, 255.0];
    let doc_lw: f32[7] = [78.0, 180.0, 140.0, 175.0, 126.0, 168.0, 110.0];
    let count = st.doc_count;
    let pi_f = PI as f32;

    var slot: i64 = 0;
    while slot < count {
        let is_front = slot + 1 == count;
        let base_tx, base_ty, deg = document_pose(slot, count, open_t);
        let denom: f32 = if count > 1 { count - 1 } else { 1.0 };
        let depth_factor = 0.65 + 0.35 * (slot / denom);
        let tx = base_tx + cur_tx * 9.5 * depth_factor;
        let ty = base_ty + cur_ty * 6.0 * depth_factor;
        let rad = (deg + cur_tx * 1.4 * depth_factor) * (pi_f / 180.0);
        let sin_r = sin(rad);
        let cos_r = cos(rad);
        let pivot_x = tx + 140.0;
        let pivot_y = ty + 175.0;

        build_rotated_round_rect(pb, ox, oy, sc, pivot_x, pivot_y + 3.2, cos_r, sin_r, 0.0, 0.0, 280.0, 350.0, 19.4);
        pb.fill_into(dl, doc_sh_c);

        build_rotated_round_rect(pb, ox, oy, sc, pivot_x, pivot_y, cos_r, sin_r, 0.6, 0.6, 279.4, 349.4, 19.4);
        pb.fill_into(dl, paper_top_c);

        // Smooth 4-band vertical shading gradient on paper sheet
        for pb_i in 0..4 {
            let y0 = 110.0 + (pb_i as f32) * 59.8;
            let y1 = y0 + 60.5;
            let pa = ((pb_i + 1) as f32) / 4.0 * 0.55;
            build_rotated_round_rect(pb, ox, oy, sc, pivot_x, pivot_y, cos_r, sin_r, 0.6, y0, 279.4, min(349.4, y1), 6.0);
            pb.fill_into(dl, paper_bot_c.with_alpha(pa));
        }

        for li in 0..7 {
            let ly = doc_ly[li];
            let lw = doc_lw[li];
            build_rotated_round_rect(pb, ox, oy, sc, pivot_x, pivot_y, cos_r, sin_r, 30.0, ly, 30.0 + lw, ly + 8.5, 4.25);
            pb.fill_into(dl, line_c);
        }

        let stroke_a = if dark {
            if is_front { 0.24 } else { 0.15 }
        } else {
            if is_front { 0.15 } else { 0.10 }
        };
        build_rotated_round_rect(pb, ox, oy, sc, pivot_x, pivot_y, cos_r, sin_r, 0.6, 0.6, 279.4, 349.4, 19.4);
        pb.stroke_into(dl, 1.0, paper_stroke_rgb.with_alpha(stroke_a));
        slot += 1;
    }

    // 4) Frosted translucent front glass pocket (calibrated Rust 0.37..0.47 / 0.38..0.45 opacity, no heavy extra veil!)
    let bands: i64 = 8;
    for bi in 0..bands {
        let bv0: f32 = bi / (bands as f32);
        let bv1: f32 = (bi + 1) / (bands as f32);
        let mid_v = (bv0 + bv1) * 0.5;
        let g_col = kui::pro_mix_color(glass_top_c, glass_bot_c, mid_v);
        let g_a = gf_lerp(if dark { 0.38 } else { 0.37 }, if dark { 0.45 } else { 0.47 }, mid_v);
        build_front_pocket_path(pb, ox, oy, sc, open_t, bv0, bv1, 0.0);
        pb.fill_into(dl, g_col.with_alpha(g_a));
    }

    let depth_v0 = if dark { 0.72 } else { 0.76 };
    for di in 0..3 {
        let dv0 = depth_v0 + (1.0 - depth_v0) * (di / 3.0);
        let dv1 = depth_v0 + (1.0 - depth_v0) * ((di + 1) / 3.0);
        let dv_mid = (di + 0.5) / 3.0;
        let da = dv_mid * (if dark { 0.28 } else { 0.20 });
        build_front_pocket_path(pb, ox, oy, sc, open_t, dv0, dv1, 0.0);
        pb.fill_into(dl, depth_c.with_alpha(da));
    }

    build_front_pocket_path(pb, ox, oy, sc, open_t, 0.0, 1.0, 0.8);
    pb.stroke_into(dl, 1.1, kgpui::white().with_alpha(if dark { 0.18 } else { 0.30 }));

    let y_p_top = gf_lerp(108.0, 124.0, open_t);
    let r_p_top = gf_lerp(38.0, 18.0, open_t);
    let flare_top = 9.5 * open_t;
    pb.reset();
    pb.move_to(kui_ui::point(ox + (-flare_top + r_p_top * 0.85) * sc, oy + (y_p_top + 1.4) * sc));
    pb.line_to(kui_ui::point(ox + (600.0 + flare_top - r_p_top * 0.85) * sc, oy + (y_p_top + 1.4) * sc));
    pb.stroke_into(dl, 1.35, kgpui::white().with_alpha(if dark { 0.50 } else { 0.72 }));

    let a11y = if st.label.len > 0 {
        st.label
    } else {
        kui::tr(
            ui,
            "Blue folder holding three documents behind a frosted front pocket",
            "磨砂玻璃前袋中收纳三份文档的蓝色文件夹插画",
        )
    };

    var root = kui_ui::div(ui)
        .id_u64(stage_id)
        .role(kgpui::Role.Button)
        .aria_label(a11y)
        .aria_toggled(if st.pinned_open { kgpui::Toggled.True } else { kgpui::Toggled.False })
        .tab_index(0)
        .focus_ring(p.focus)
        .rounded(14.0)
        .w(stage_w)
        .h(stage_h)
        .relative()
        .overflow_hidden()
        .cursor_pointer()
        .child(kui_ui::canvas_el(ui, stage_w, stage_h, dl.vertices));

    // Named document caption chips along bottom when open_t > 0.05
    if st.documents.len > 0 && open_t > 0.05 {
        var chips = kui_ui::div(ui)
            .absolute()
            .left(12.0)
            .right(12.0)
            .bottom(10.0)
            .flex_row()
            .flex_wrap()
            .items_center()
            .justify_center()
            .gap(6.0)
            .opacity(gf_clamp((open_t - 0.05) / 0.45, 0.0, 1.0));
        var di2: i64 = 0;
        while di2 < st.documents.len {
            chips = chips.child(
                kui_ui::div(ui)
                    .px_pad(8.0)
                    .py_pad(2.5)
                    .rounded_full()
                    .bg(p.chip)
                    .border_1()
                    .border_color(p.line)
                    .child(kui_ui::text_el(ui, st.documents[di2].text[..]).text_size(11.0).text_color(p.ink).whitespace_nowrap())
            );
            di2 += 1;
        }
        root = root.child(chips);
    }

    root
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid0 = kui_ui::eid_hash("demo:glass_folder:main");
    let sid1 = kui_ui::eid_hash("demo:glass_folder:tilt");
    var st = new("glass-folder");
    {
        let r0 .= ui.state_of(sid0);
        if r0.initialized {
            st.pinned_open = (r0.int_val & 1) != 0;
            st.hovered = ((r0.int_val >> 1) & 1) != 0;
            st.key_pressed = ((r0.int_val >> 2) & 1) != 0;
            st.hover_slide = r0.hover_slide;
            st.open_slide = r0.primary_slide;
            st.press_slide = r0.press_slide;
        }
    }
    {
        let r1 .= ui.state_of(sid1);
        if r1.initialized {
            st.tilt_x = r1.primary_slide;
            st.tilt_y = r1.secondary_slide;
        }
    }
    let folder_el = render(st, ui);
    {
        let r0 .= ui.state_of(sid0);
        r0.initialized = true;
        r0.int_val = (if st.pinned_open { 1 } else { 0 })
            | (if st.hovered { 2 } else { 0 })
            | (if st.key_pressed { 4 } else { 0 });
        r0.hover_slide = st.hover_slide;
        r0.primary_slide = st.open_slide;
        r0.press_slide = st.press_slide;
    }
    {
        let r1 .= ui.state_of(sid1);
        r1.initialized = true;
        r1.primary_slide = st.tilt_x;
        r1.secondary_slide = st.tilt_y;
    }

    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .justify_center()
        .p(16.0)
        .child(folder_el)
}
