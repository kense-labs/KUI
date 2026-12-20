// PhotoExhibit — Responsive masonry gallery and a fullscreen keyboard/gesture-operated image viewer.
// Pure-K port of KUI registry/src/components/lightbox_gallery.rs + family_story/navigation.rs (12 Apollo 17 photographs).

namespace kui_lightbox_gallery;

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
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;

// Opacity-only Fade matching Rust primitives::nav::Fade (runs even under reduced motion).
struct Fade {
    from: f32 = 0.0,
    to: f32 = 0.0,
    start_secs: f64 = -1.0,
    seconds: f32 = 0.15,
}

fn fade_at(f: const Fade&) -> f32 {
    if f.start_secs < 0.0 { return 1.0; }
    let dt = (kui_ui::now_secs() - f.start_secs) as f32;
    if dt <= 0.0 { return 0.0; }
    min(1.0, dt / max(0.001, f.seconds))
}

fn fade_sample(f: const Fade&, t: f32) -> f32 {
    f.from + (f.to - f.from) * t
}

fn fade_set(f: Fade&, visible: bool, seconds: f32) {
    let target: f32 = if visible { 1.0 } else { 0.0 };
    if target == f.to { return; }
    f.from = fade_sample(f, fade_at(f));
    f.to = target;
    f.start_secs = kui_ui::now_secs();
    f.seconds = max(0.001, seconds);
}

fn fade_get(f: const Fade&, ui: kui_ui::Ui&) -> f32 {
    let t = fade_at(f);
    if t < 1.0 {
        ui.request_animation_frame();
    }
    kui_ui::clamp01(fade_sample(f, t))
}

fn sanitize_ratio(ratio: f32) -> f32 {
    if ratio != ratio || ratio <= 0.0 || ratio > 1000000.0 {
        return 1.0;
    }
    clamp(ratio, 0.25, 4.0)
}

struct GalleryPhoto {
    title_en: u8[..96] = [],
    title_zh: u8[..96] = [],
    caption: u8[..128] = [],
    ratio: f32 = 1.0,
    scene: i64 = 0,
}

fn photo_new(
    title_en: const u8[:],
    caption: const u8[:],
    ratio: f32,
    scene: i64 = 0,
    title_zh: const u8[:] = "",
) -> GalleryPhoto {
    var ten: u8[..96] = [];
    let n0 = min(title_en.len, 96);
    if n0 > 0 { ten.append(title_en[0..n0]); }
    let zh_src = if title_zh.len > 0 { title_zh } else { title_en };
    var tzh: u8[..96] = [];
    let n1 = min(zh_src.len, 96);
    if n1 > 0 { tzh.append(zh_src[0..n1]); }
    var cap: u8[..128] = [];
    let n2 = min(caption.len, 128);
    if n2 > 0 { cap.append(caption[0..n2]); }
    GalleryPhoto {
        title_en: ten,
        title_zh: tzh,
        caption: cap,
        ratio: sanitize_ratio(ratio),
        scene: scene,
    }
}

struct GallerySelection {
    active: i64 = -1,
}

struct PhotoExhibit {
    id_str: const u8[:],
    active: i64 = -1,
    closing: bool = false,
    show: kui_ui::Slide = kui_ui::Slide {},
    fade: Fade = Fade {},
    slide: kui_ui::Slide = kui_ui::Slide {},
    has_prev: bool = false,
    prev_idx: i64 = 0,
    prev_dir: f32 = 1.0,
    zoom: f32 = 1.0,
    offset_x: f32 = 0.0,
    offset_y: f32 = 0.0,
    dragging: bool = false,
    drag_start_x: f32 = 0.0,
    drag_start_y: f32 = 0.0,
    base_off_x: f32 = 0.0,
    base_off_y: f32 = 0.0,
    selection_changed: bool = false,
    last_selection: GallerySelection = GallerySelection {},
    photos: GalleryPhoto[>..],
}

fn from_photos(id: const u8[:], photos: const GalleryPhoto[:]) -> PhotoExhibit {
    var list: GalleryPhoto[>..] = [];
    list.resize(photos.len, GalleryPhoto {});
    var i: i64 = 0;
    while i < photos.len {
        var ph = photos[i];
        ph.ratio = sanitize_ratio(ph.ratio);
        list[i] = ph;
        i += 1;
    }
    PhotoExhibit {
        id_str: id,
        active: -1,
        closing: false,
        show: kui_ui::slide_new(0.0),
        fade: Fade {},
        slide: kui_ui::slide_new(1.0),
        has_prev: false,
        prev_idx: 0,
        prev_dir: 1.0,
        zoom: 1.0,
        offset_x: 0.0,
        offset_y: 0.0,
        dragging: false,
        drag_start_x: 0.0,
        drag_start_y: 0.0,
        base_off_x: 0.0,
        base_off_y: 0.0,
        selection_changed: false,
        last_selection: GallerySelection { active: -1 },
        photos: list,
    }
}

fn new(id: const u8[:] = "lightbox-gallery") -> PhotoExhibit {
    // Exact 12 upstream NASA Apollo 17 photographs from family_story/navigation.rs
    let defaults: GalleryPhoto[12] = [
        photo_new("Panorama I", "NASA · Apollo 17 · jsc2004e52772", 1.509, 0, "月面全景一"),
        photo_new("Ejecta experiment", "NASA · Apollo 17 · S72-37257", 0.801, 1, "溅射物实验"),
        photo_new("Panorama II", "NASA · Apollo 17 · jsc2004e52775", 1.000, 2, "月面全景二"),
        photo_new("Panorama III", "NASA · Apollo 17 · jsc2004e52777", 1.374, 3, "月面全景三"),
        photo_new("Panorama IV", "NASA · Apollo 17 · jsc2004e52776", 0.668, 4, "月面全景四"),
        photo_new("Lunar surface", "NASA · Apollo 17 · 9312448", 0.668, 5, "月球表面"),
        photo_new("Sampling the boulder", "NASA · Apollo 17 · 7035876", 0.751, 6, "巨石采样"),
        photo_new("Lunar traverse", "NASA · Apollo 17 · 7036672", 1.509, 7, "月面行走"),
        photo_new("At the lunar module", "NASA · Apollo 17 · as17-134-20481", 1.509, 8, "登月舱旁"),
        photo_new("Orange soil at Shorty crater", "NASA · Apollo 17 · as17-137-20989", 0.668, 9, "短坑的橙色月壤"),
        photo_new("Command module over Taurus–Littrow", "NASA · Apollo 17 · as17-147-22465", 1.779, 10, "金牛–利特罗上空的指令舱"),
        photo_new("Beside the rover", "NASA · Apollo 17 · as17-134-20476", 0.668, 11, "月球车旁"),
    ];
    from_photos(id, defaults)
}

fn tile_eid(base: u64, idx: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_child(base, "photo"), idx)
}

fn viewer_eid(base: u64) -> u64 {
    kui_ui::eid_child(base, "viewer")
}

fn action_eid(base: u64, idx: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_child(base, "action"), idx)
}

fn open(ex: PhotoExhibit&, ui: kui_ui::Ui&, idx: i64) {
    let n = ex.photos.len;
    if idx < 0 || idx >= n { return; }
    let still = kui::disabled_motion() || ui.reduced_motion;
    ex.active = idx;
    ex.has_prev = false;
    ex.fade.fade_set(true, 0.15);
    ex.closing = false;
    ex.zoom = 1.0;
    ex.offset_x = 0.0;
    ex.offset_y = 0.0;
    ex.dragging = false;
    ex.show.duration(1.0, 0.32, still);
    let base = kui_ui::eid_hash(ex.id_str);
    ui.set_focus(viewer_eid(base), true);
    ex.selection_changed = true;
    ex.last_selection = GallerySelection { active: idx };
    ui.request_animation_frame();
}

fn close(ex: PhotoExhibit&, ui: kui_ui::Ui&) {
    if ex.active < 0 { return; }
    let still = kui::disabled_motion() || ui.reduced_motion;
    let idx = ex.active;
    ex.closing = true;
    ex.fade.fade_set(false, 0.10);
    ex.dragging = false;
    ex.zoom = 1.0;
    ex.offset_x = 0.0;
    ex.offset_y = 0.0;
    ex.show.duration(0.0, 0.22, still);
    let base = kui_ui::eid_hash(ex.id_str);
    ui.set_focus(tile_eid(base, idx), true);
    ex.selection_changed = true;
    ex.last_selection = GallerySelection { active: -1 };
    ui.request_animation_frame();
}

fn step(ex: PhotoExhibit&, ui: kui_ui::Ui&, delta: i64) {
    let n = ex.photos.len;
    if ex.active < 0 || n <= 1 { return; }
    let cur = ex.active;
    var next = (cur + delta) % n;
    if next < 0 { next += n; }
    if next == cur { return; }
    let still = kui::disabled_motion() || ui.reduced_motion;
    let sv, _ = ex.slide.value(still);
    let start: f32 = if ex.has_prev && ex.prev_idx == next { 1.0 - kui_ui::clamp01(sv) } else { 0.0 };
    open(ex, ui, next);
    ex.has_prev = true;
    ex.prev_idx = cur;
    ex.prev_dir = if delta < 0 { -1.0 } else { 1.0 };
    ex.slide.reset(start);
    ex.slide.duration(1.0, 0.30, still);
    ui.request_animation_frame();
}

fn pinch_zoom(ex: PhotoExhibit&, delta: f32) {
    ex.zoom = clamp(ex.zoom * (1.0 + delta), 1.0, 4.0);
    if ex.zoom <= 1.001 {
        ex.zoom = 1.0;
        ex.offset_x = 0.0;
        ex.offset_y = 0.0;
    }
}

// Backwards-compatible helpers
fn open_photo(ex: PhotoExhibit&, idx: i64) {
    if idx < 0 || idx >= ex.photos.len { return; }
    ex.active = idx;
    ex.closing = false;
    ex.has_prev = false;
    ex.fade.fade_set(true, 0.15);
    ex.show.reset(1.0);
    ex.zoom = 1.0;
    ex.offset_x = 0.0;
    ex.offset_y = 0.0;
    ex.dragging = false;
    ex.selection_changed = true;
    ex.last_selection = GallerySelection { active: idx };
}

fn close_photo(ex: PhotoExhibit&) {
    ex.active = -1;
    ex.closing = false;
    ex.fade.fade_set(false, 0.10);
    ex.show.reset(0.0);
    ex.zoom = 1.0;
    ex.offset_x = 0.0;
    ex.offset_y = 0.0;
    ex.dragging = false;
    ex.selection_changed = true;
    ex.last_selection = GallerySelection { active: -1 };
}

// Bespoke vector photography of Apollo 17 Taurus-Littrow lunar scenes
fn paint_apollo_photo(ui: kui_ui::Ui&, scene: i64, w: f32, h: f32) -> kui_ui::El {
    let pw = max(1.0, w);
    let ph = max(1.0, h);
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };

    // Deep lunar vacuum sky
    let sky_c = if scene == 10 { kui_ui::rgb(0x06080f) } else { kui_ui::rgb(0x0a0b0e) };
    pb.reset();
    pb.add_rect(0.0, 0.0, pw, ph);
    pb.fill_into(dl, sky_c);

    // Subtle stars + camera reseau crosses (+)
    for s in 0..8 {
        let sx = pw * (0.09 + ((s * 37 + scene * 19) % 83) / 100.0);
        let sy = ph * (0.07 + ((s * 23 + scene * 11) % 34) / 100.0);
        pb.reset();
        pb.add_circle(sx, sy, 1.0, 8);
        pb.fill_into(dl, kgpui::white().opacity(0.45));
    }

    // Earth orb or sun flare in sky for selected frames
    if scene == 0 || scene == 2 || scene == 8 || scene == 10 {
        let ex = pw * (if scene == 10 { 0.72 } else { 0.24 + (scene % 3) * 0.24 });
        let ey = ph * 0.20;
        let er = min(pw, ph) * (if scene == 10 { 0.09 } else { 0.055 });
        let orb_col = if scene == 8 { kui_ui::rgb(0xfef3c7) } else { kui_ui::rgb(0x60a5fa) };
        pb.reset();
        pb.add_circle(ex, ey, er * 1.9, 20);
        pb.fill_into(dl, orb_col.opacity(0.16));
        pb.reset();
        pb.add_circle(ex, ey, er, 20);
        pb.fill_into(dl, orb_col.opacity(0.88));
        if scene != 8 {
            pb.reset();
            pb.add_circle(ex - er * 0.22, ey - er * 0.12, er * 0.45, 14);
            pb.fill_into(dl, kgpui::white().opacity(0.65));
        }
    }

    // Horizon & distant Taurus-Littrow massifs
    let horizon_y = ph * (if scene == 10 { 0.62 } else if scene == 9 { 0.34 } else { 0.44 + (scene % 3) * 0.04 });
    let massif_c = if scene == 9 { kui_ui::rgb(0x4a433d) } else { kui_ui::rgb(0x52525b) };
    let regolith_mid = if scene == 9 { kui_ui::rgb(0x8c7f73) } else { kui_ui::rgb(0x9ca3af) };
    let regolith_near = if scene == 9 { kui_ui::rgb(0xd97706) } else { kui_ui::rgb(0xd4d4d8) };

    pb.reset();
    pb.move_to(kui_ui::point(0.0, ph));
    for k in 0..13 {
        let u: f32 = k / 12.0;
        let ph_ang: f32 = scene * 1.3;
        let ridge = horizon_y - ph * (0.12 * abs(sin(u * 3.1 + ph_ang)) + 0.04 * cos(u * 8.0 + ph_ang));
        pb.line_to(kui_ui::point(u * pw, ridge));
    }
    pb.line_to(kui_ui::point(pw, ph));
    pb.close();
    pb.fill_into(dl, massif_c);

    // Sunlit lunar plain
    pb.reset();
    pb.move_to(kui_ui::point(0.0, ph));
    for k in 0..13 {
        let u: f32 = k / 12.0;
        let ph_ang: f32 = scene * 0.9 + 0.5;
        let y = horizon_y + ph * (0.07 + 0.04 * sin(u * 4.5 + ph_ang));
        pb.line_to(kui_ui::point(u * pw, y));
    }
    pb.line_to(kui_ui::point(pw, ph));
    pb.close();
    pb.fill_into(dl, regolith_mid);

    // Foreground regolith / Shorty crater orange soil patch / craters
    pb.reset();
    pb.move_to(kui_ui::point(0.0, ph));
    for k in 0..11 {
        let u: f32 = k / 10.0;
        let y = ph * (0.76 - 0.05 * cos(u * 5.2 + scene));
        pb.line_to(kui_ui::point(u * pw, y));
    }
    pb.line_to(kui_ui::point(pw, ph));
    pb.close();
    pb.fill_into(dl, if scene == 9 { kui_ui::rgb(0xb45309).opacity(0.88) } else { regolith_near.opacity(0.85) });

    // Crater ellipses & dark shadows
    for c in 0..3 {
        let cx = pw * (0.20 + ((c * 29 + scene * 17) % 64) / 100.0);
        let cy = horizon_y + ph * (0.18 + c * 0.11);
        let cr = min(pw, ph) * (0.04 + (c % 2) * 0.025);
        pb.reset();
        pb.add_circle(cx, cy, cr, 16);
        pb.fill_into(dl, kui_ui::rgb(0x27272a).opacity(0.55));
        pb.reset();
        pb.add_circle(cx + cr * 0.25, cy + cr * 0.15, cr * 0.72, 14);
        pb.fill_into(dl, regolith_near.opacity(0.45));
    }

    if scene == 8 {
        let lx = pw * 0.56;
        let ly = horizon_y + ph * 0.06;
        let ls = min(pw, ph) * 0.22;
        pb.reset();
        pb.add_rect(lx - ls * 0.55, ly - ls * 0.4, ls * 1.1, ls * 0.65);
        pb.fill_into(dl, kui_ui::rgb(0xd97706));
        pb.reset();
        pb.add_rect(lx - ls * 0.42, ly - ls * 0.95, ls * 0.84, ls * 0.55);
        pb.fill_into(dl, kui_ui::rgb(0xe5e7eb));
        pb.reset();
        pb.move_to(kui_ui::point(lx - ls * 0.5, ly + ls * 0.2));
        pb.line_to(kui_ui::point(lx - ls * 0.85, ly + ls * 0.75));
        pb.move_to(kui_ui::point(lx + ls * 0.5, ly + ls * 0.2));
        pb.line_to(kui_ui::point(lx + ls * 0.85, ly + ls * 0.75));
        pb.stroke_into(dl, 2.0, kui_ui::rgb(0xfbbf24));
    } else if scene == 6 {
        pb.reset();
        pb.move_to(kui_ui::point(pw * 0.24, ph * 0.78));
        pb.line_to(kui_ui::point(pw * 0.34, ph * 0.36));
        pb.line_to(kui_ui::point(pw * 0.74, ph * 0.40));
        pb.line_to(kui_ui::point(pw * 0.82, ph * 0.78));
        pb.close();
        pb.fill_into(dl, kui_ui::rgb(0x71717a));
    } else if scene == 10 {
        let cx = pw * 0.38;
        let cy = ph * 0.32;
        let sz = min(pw, ph) * 0.14;
        pb.reset();
        pb.add_rect(cx - sz, cy - sz * 0.45, sz * 1.3, sz * 0.9);
        pb.fill_into(dl, kui_ui::rgb(0xd4d4d8));
        pb.reset();
        pb.move_to(kui_ui::point(cx + sz * 0.3, cy - sz * 0.45));
        pb.line_to(kui_ui::point(cx + sz * 1.1, cy));
        pb.line_to(kui_ui::point(cx + sz * 0.3, cy + sz * 0.45));
        pb.close();
        pb.fill_into(dl, kui_ui::rgb(0xf4f4f5));
    } else if scene == 11 || scene == 7 {
        let rx = pw * 0.52;
        let ry = ph * 0.66;
        let rs = min(pw, ph) * 0.18;
        pb.reset();
        pb.add_rect(rx - rs, ry - rs * 0.25, rs * 1.8, rs * 0.35);
        pb.fill_into(dl, kui_ui::rgb(0xe5e7eb));
        pb.reset();
        pb.add_circle(rx - rs * 0.65, ry + rs * 0.22, rs * 0.24, 14);
        pb.fill_into(dl, kui_ui::rgb(0x3f3f46));
        pb.reset();
        pb.add_circle(rx + rs * 0.55, ry + rs * 0.22, rs * 0.24, 14);
        pb.fill_into(dl, kui_ui::rgb(0x3f3f46));
        pb.reset();
        pb.move_to(kui_ui::point(rx + rs * 0.4, ry - rs * 0.25));
        pb.line_to(kui_ui::point(rx + rs * 0.6, ry - rs * 0.85));
        pb.stroke_into(dl, 1.8, kui_ui::rgb(0xfbbf24));
    }

    let mx = pw * 0.5;
    let my = ph * 0.5;
    pb.reset();
    pb.move_to(kui_ui::point(mx - 4.0, my));
    pb.line_to(kui_ui::point(mx + 4.0, my));
    pb.move_to(kui_ui::point(mx, my - 4.0));
    pb.line_to(kui_ui::point(mx, my + 4.0));
    pb.stroke_into(dl, 0.9, kgpui::black().opacity(0.42));

    kui_ui::canvas_el(ui, pw, ph, dl.vertices)
}

fn render_photo_media(ui: kui_ui::Ui&, ph: const GalleryPhoto&, w: f32, h: f32) -> kui_ui::El {
    paint_apollo_photo(ui, ph.scene, w, h)
}

fn render(ex: PhotoExhibit&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let still = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash(ex.id_str);
    let v_id = viewer_eid(base);
    let prev_id = action_eid(base, 0);
    let next_id = action_eid(base, 1);
    let zoom_id = action_eid(base, 2);
    let close_id = action_eid(base, 3);
    ex.selection_changed = false;

    let n = ex.photos.len;

    // Tile clicks when viewer is closed (or re-opening)
    if ex.active < 0 || ex.closing {
        var ti: i64 = 0;
        while ti < n {
            if ui.was_clicked(tile_eid(base, ti)) {
                open(ex, ui, ti);
                break;
            }
            ti += 1;
        }
    }

    // Active fullscreen viewer interactions (native K key names, dialog focus trap, gestures, pinch zoom)
    if ex.active >= 0 && !ex.closing {
        let clicked_prev = ui.was_clicked(prev_id);
        let clicked_next = ui.was_clicked(next_id);
        let clicked_zoom = ui.was_clicked(zoom_id);
        let clicked_close = ui.was_clicked(close_id);

        if clicked_prev || ui.key_pressed_named("Left") {
            step(ex, ui, -1);
        } else if clicked_next || ui.key_pressed_named("Right") {
            step(ex, ui, 1);
        } else if clicked_zoom {
            ex.zoom = if ex.zoom > 1.0 { 1.0 } else { 2.0 };
            ex.offset_x = 0.0;
            ex.offset_y = 0.0;
            ui.request_animation_frame();
        } else if clicked_close || ui.key_pressed_named("Escape") {
            close(ex, ui);
        } else {
            // Tab / Shift+Tab dialog focus trap (lightbox_gallery.rs:305-314)
            var tab_hit = false;
            var tab_shift = false;
            var ei: i64 = 0;
            while ei < ui.events.len {
                let ev = ui.events[ei];
                if ev.kind == kui_ui::UiEventKind.KeyDown && ui.event_key_name(ev) == "Tab" {
                    tab_hit = true;
                    tab_shift = ev.shift;
                } else if ev.kind == kui_ui::UiEventKind.MouseWheel && (ev.ctrl || ev.meta) {
                    pinch_zoom(ex, -ev.dy * 0.01);
                    ui.request_animation_frame();
                }
                ei += 1;
            }
            if tab_hit {
                // kgpui::dispatch already advanced focus on Tab; trap it inside the viewer dialog.
                let in_dialog = ui.focused_eid == v_id
                    || ui.focused_eid == prev_id
                    || ui.focused_eid == next_id
                    || ui.focused_eid == zoom_id
                    || ui.focused_eid == close_id;
                if !in_dialog {
                    ui.set_focus(if tab_shift { close_id } else { v_id }, true);
                }
            }

            // Fullscreen viewer drag / pan / swipe gesture handling
            let over_action = ui.pressed_eid == prev_id || ui.pressed_eid == next_id
                || ui.pressed_eid == zoom_id || ui.pressed_eid == close_id;
            if ex.dragging {
                if ui.mouse_down_left {
                    ex.offset_x = ex.base_off_x + (ui.mouse_pos.x - ex.drag_start_x);
                    ex.offset_y = ex.base_off_y + (ui.mouse_pos.y - ex.drag_start_y);
                    ui.request_animation_frame();
                } else {
                    let dx = ui.mouse_pos.x - ex.drag_start_x;
                    let dy = ui.mouse_pos.y - ex.drag_start_y;
                    ex.dragging = false;
                    if ex.zoom <= 1.01 {
                        if abs(dy) > 70.0 && abs(dy) > abs(dx) {
                            close(ex, ui);
                        } else if abs(dx) > 45.0 {
                            step(ex, ui, if dx > 0.0 { -1 } else { 1 });
                        }
                        ex.offset_x = 0.0;
                        ex.offset_y = 0.0;
                        ui.request_animation_frame();
                    }
                }
            } else if ui.mouse_down_left && !over_action && (ui.pressed_eid == v_id || ui.pressed_eid == 0) {
                var md_hit = false;
                var mi: i64 = 0;
                while mi < ui.events.len {
                    if ui.events[mi].kind == kui_ui::UiEventKind.MouseDown {
                        md_hit = true;
                        break;
                    }
                    mi += 1;
                }
                if md_hit {
                    ex.dragging = true;
                    ex.drag_start_x = ui.mouse_pos.x;
                    ex.drag_start_y = ui.mouse_pos.y;
                    ex.base_off_x = ex.offset_x;
                    ex.base_off_y = ex.offset_y;
                }
            }
        }
    }

    // Responsive 2- or 3-column masonry matching Rust fit(w, 522.) = min(vw - 24, 522).max(1)
    let width: f32 = max(1.0, min(522.0, ui.viewport_w - 24.0));
    let cols: i64 = if width < 340.0 { 2 } else { 3 };
    let col_w: f32 = max(1.0, (width - 8.0 * (cols - 1)) / cols);

    var heights: f32[3] = [0.0, 0.0, 0.0];
    var col_assign: i64[>..] = [];
    col_assign.resize(n, 0);
    var ai: i64 = 0;
    while ai < n {
        var best_c: i64 = 0;
        for c in 1..cols {
            if heights[c] < heights[best_c] { best_c = c; }
        }
        col_assign[ai] = best_c;
        let ratio = sanitize_ratio(ex.photos[ai].ratio);
        heights[best_c] = heights[best_c] + (col_w / ratio) + 8.0;
        ai += 1;
    }

    var grid = kui_ui::div(ui)
        .w(width)
        .flex_row()
        .items_start()
        .gap(8.0);

    for c in 0..cols {
        var stack = kui_ui::div(ui).w(col_w).flex_col().gap(8.0);
        var pi: i64 = 0;
        while pi < n {
            if col_assign[pi] == c {
                let ratio = sanitize_ratio(ex.photos[pi].ratio);
                let tile_h = col_w / ratio;
                let tid = tile_eid(base, pi);
                let title = kui::tr(ui, ex.photos[pi].title_en, ex.photos[pi].title_zh);

                // Exact Rust tiles: no border, no bottom caption overlay
                stack = stack.child(
                    kui_ui::div(ui)
                        .id_u64(tid)
                        .role(kgpui::Role.Button)
                        .aria_label(title)
                        .tab_index(0)
                        .relative()
                        .w(col_w)
                        .h(tile_h)
                        .rounded(r)
                        .bg(p.hover)
                        .overflow_hidden()
                        .cursor_pointer()
                        .focus_ring(p.focus)
                        .child(render_photo_media(ui, ex.photos[pi], col_w, tile_h))
                );
            }
            pi += 1;
        }
        grid = grid.child(stack);
    }

    var root = kui_ui::div(ui)
        .id_u64(base)
        .relative()
        .w(width)
        .flex_col()
        .child(grid);

    if ex.active < 0 || ex.active >= n {
        return root;
    }

    let geom_raw, geom_act = ex.show.value(still);
    if geom_act { ui.request_animation_frame(); }
    let geometry = kui_ui::clamp01(geom_raw);
    let fade = ex.fade.fade_get(ui);
    let a: f32 = if still { 1.0 } else { geometry };

    if ex.closing && geometry < 0.002 && (!still || fade < 0.001) {
        ex.active = -1;
        ex.closing = false;
        return root;
    }

    let cur = ex.active;
    let vp_w = max(1.0, ui.viewport_w);
    let vp_h = max(1.0, ui.viewport_h);
    let usable = max(1.0, vp_h - 108.0);
    let ratio = sanitize_ratio(ex.photos[cur].ratio);
    let ww = max(1.0, min(vp_w - 20.0, usable * ratio)) * ex.zoom;
    let hh = ww / ratio;
    let end_x = (vp_w - ww) * 0.5;
    let end_y = (vp_h - hh) * 0.5;

    let start_b = ui.bounds_of(tile_eid(base, cur));
    let has_start = start_b.size.width > 1.0 && start_b.size.height > 1.0;
    let sx = if has_start { start_b.origin.x } else { end_x };
    let sy = if has_start { start_b.origin.y } else { end_y };
    let sw = if has_start { start_b.size.width } else { ww };
    let sh = if has_start { start_b.size.height } else { hh };

    let tr_raw, tr_act = ex.slide.value(still);
    if tr_act { ui.request_animation_frame(); }
    let travel = kui_ui::clamp01(tr_raw);
    if travel >= 0.999 {
        ex.has_prev = false;
    }
    let dir: f32 = if ex.has_prev { ex.prev_dir } else { 0.0 };

    let ox = sx + (end_x - sx) * a + ex.offset_x + (if still { 0.0 } else { vp_w * dir * (1.0 - travel) });
    let oy = sy + (end_y - sy) * a + ex.offset_y;
    let cur_w = sw + (ww - sw) * a;
    let cur_h = sh + (hh - sh) * a;

    let v_title = kui::tr(ui, ex.photos[cur].title_en, ex.photos[cur].title_zh);

    let photo_el = kui_ui::div(ui)
        .absolute()
        .left(ox)
        .top(oy)
        .w(cur_w)
        .h(cur_h)
        .overflow_hidden()
        .rounded(r)
        .opacity(if still { fade } else { 1.0 })
        .child(render_photo_media(ui, ex.photos[cur], cur_w, cur_h));

    // Exact Rust floating top-right bar (always Glyph.ZoomIn for Zoom button)
    let bar = kui_ui::div(ui)
        .absolute()
        .top(8.0)
        .right(8.0)
        .flex_none()
        .flex_row()
        .items_center()
        .rounded(r)
        .bg(p.panel)
        .opacity(a)
        .child(
            kui_ui::div(ui)
                .id_u64(prev_id)
                .role(kgpui::Role.Button)
                .aria_label(kui::tr(ui, "Previous", "上一张"))
                .tab_index(0)
                .size(32.0)
                .flex_row().items_center().justify_center()
                .cursor_pointer().hover_bg(p.hover).focus_ring(p.focus)
                .child(kui::glyph_icon(ui, kui::Glyph.Undo, 16.0, p.ink))
        )
        .child(
            kui_ui::div(ui)
                .id_u64(next_id)
                .role(kgpui::Role.Button)
                .aria_label(kui::tr(ui, "Next", "下一张"))
                .tab_index(0)
                .size(32.0)
                .flex_row().items_center().justify_center()
                .cursor_pointer().hover_bg(p.hover).focus_ring(p.focus)
                .child(kui::glyph_icon(ui, kui::Glyph.Arrow, 16.0, p.ink))
        )
        .child(
            kui_ui::div(ui)
                .id_u64(zoom_id)
                .role(kgpui::Role.Button)
                .aria_label(kui::tr(ui, "Zoom", "缩放"))
                .tab_index(0)
                .size(32.0)
                .flex_row().items_center().justify_center()
                .cursor_pointer().hover_bg(p.hover).focus_ring(p.focus)
                .child(kui::glyph_icon(ui, kui::Glyph.ZoomIn, 16.0, p.ink))
        )
        .child(
            kui_ui::div(ui)
                .id_u64(close_id)
                .role(kgpui::Role.Button)
                .aria_label(kui::tr(ui, "Close", "关闭"))
                .tab_index(0)
                .size(32.0)
                .flex_row().items_center().justify_center()
                .cursor_pointer().hover_bg(p.hover).focus_ring(p.focus)
                .child(kui::glyph_icon(ui, kui::Glyph.Close, 16.0, p.ink))
        );

    let root_b = ui.bounds_of(base);
    let local_left = if root_b.size.width > 0.0 { -root_b.origin.x } else { 0.0 };
    let local_top = if root_b.size.height > 0.0 { -root_b.origin.y } else { 0.0 };

    var layer = kui_ui::div(ui)
        .id_u64(v_id)
        .role(kgpui::Role.Dialog)
        .aria_label(v_title)
        .tab_index(0)
        .overlay()
        .absolute()
        .left(local_left)
        .top(local_top)
        .w(vp_w)
        .h(vp_h)
        .overflow_hidden()
        .bg(kgpui::black().opacity(0.93 * (if still { fade } else { a })));

    if ex.has_prev && !still && ex.prev_idx >= 0 && ex.prev_idx < n {
        let old_ratio = sanitize_ratio(ex.photos[ex.prev_idx].ratio);
        let old_ww = max(1.0, min(vp_w - 20.0, usable * old_ratio));
        let old_hh = old_ww / old_ratio;
        layer = layer.child(
            kui_ui::div(ui)
                .absolute()
                .left((vp_w - old_ww) * 0.5 - vp_w * travel * ex.prev_dir)
                .top((vp_h - old_hh) * 0.5)
                .w(old_ww)
                .h(old_hh)
                .rounded(r)
                .overflow_hidden()
                .child(render_photo_media(ui, ex.photos[ex.prev_idx], old_ww, old_hh))
        );
    }

    layer = layer
        .child(photo_el)
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(12.0)
                .bottom(8.0)
                .flex_col()
                .gap(4.0)
                .opacity(a)
                .child(kui_ui::text_el(ui, v_title).text_size(15.0).text_color(kgpui::white()))
                .child(kui_ui::text_el(ui, ex.photos[cur].caption).text_size(12.0).text_color(kgpui::white().opacity(0.75)))
        )
        .child(bar);

    root.child(layer)
}

var g_ex: PhotoExhibit = PhotoExhibit {
    id_str: "demo-lightbox-gallery",
    photos: [],
    ..
};
var g_ex_owner: i64 = -1;

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("demo:lightbox-gallery");
    var need_init = false;
    {
        let st .= ui.state_of(sid);
        if !st.initialized || g_ex_owner != ui.kg_session_id {
            st.initialized = true;
            need_init = true;
        }
    }
    if need_init {
        g_ex = new("demo-lightbox-gallery");
        g_ex_owner = ui.kg_session_id;
    }
    render(g_ex, ui)
}
