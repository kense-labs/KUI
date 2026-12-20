// ImageGeneration — Host-controlled AI image studio with radial idle dot field, procedural artwork tiles,
// 4x4->8x8->16x16 progressive diffusion canvas, Upscale/Vary/Download/Retry actions, keyboard nav,
// Cmd/Ctrl+Return prompt submit, and model/aspect selectors.
// Exact 1:1 pure-K source-to-source port of KUI registry/src/components/image_generation.rs
// and apps/story/src/extra_story/image_generation.rs.

namespace kui_image_generation;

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
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.editor;
import primitives.brand_mark;
import components.pro_chrome;

struct GeneratedImage {
    id: u8[..32] = [],
    scene_idx: i64 = 0,
    alt_en: u8[..48] = [],
    alt_zh: u8[..48] = [],
    width: i64 = 1024,
    height: i64 = 1024,
    upscaled: bool = false,
    variant_seed: i64 = 0,
}

enum ImageGenerationEvent {
    None,
    Generate,
    Cancel,
    Select,
    Upscale,
    Download,
}

enum TileStatus {
    Empty,
    Running,
    Ready,
    Failed,
    Stopped,
    Upscaling,
}

enum TileOperation {
    Generate,
    Variation,
    Upscale,
}

struct Tile {
    status: TileStatus = TileStatus.Empty,
    operation: TileOperation = TileOperation.Generate,
    has_variation_of: bool = false,
    variation_of: u8[..32] = [],
    aspect: f32 = 1.0,
    requested_aspect: f32 = 1.0,
    ticket: u64 = 0,
    progress: f32 = 0.0,
    started_at: f64 = 0.0,
    will_fail: bool = false,
    visual: kui_ui::Slide = kui_ui::Slide {},
    has_image: bool = false,
    image: GeneratedImage = GeneratedImage { .. },
    error_en: u8[..64] = [],
    error_zh: u8[..64] = [],
}

struct ImageGeneration {
    initialized: bool = false,
    editor: kui::Editor = kui::Editor { .. },
    user_edited: bool = false,
    last_chinese: bool = false,
    model_idx: i64 = 0,
    aspect_idx: i64 = 0,
    tiles: Tile[4] = [Tile { .. }; 4],
    has_selected: bool = false,
    selected: i64 = 0,
    cursor: i64 = 0,
    serial: u64 = 0,
    fail_next: bool = false,
    downloaded_at: f64 = -10.0,
    last_event: ImageGenerationEvent = ImageGenerationEvent.None,
    event_ticket: u64 = 0,
    event_tile_idx: i64 = 0,
    event_image_id: u8[..32] = [],
}

fn set_u8_32(dst: u8[..32]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 32);
    while i < n { dst.push(s[i]); i += 1; }
}
fn set_u8_48(dst: u8[..48]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 48);
    while i < n { dst.push(s[i]); i += 1; }
}
fn set_u8_64(dst: u8[..64]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 64);
    while i < n { dst.push(s[i]); i += 1; }
}

fn image_ratio(w: i64, h: i64, fallback: f32) -> f32 {
    if w <= 0 || h <= 0 {
        return kui_ui::clampf(fallback, 0.2, 5.0);
    }
    kui_ui::clampf((w as f32) / h, 0.2, 5.0)
}

fn accepts_update(tile: const Tile&, ticket: u64) -> bool {
    (tile.status == TileStatus.Running || tile.status == TileStatus.Upscaling) && tile.ticket == ticket
}

fn prepare_tile(tile: Tile&, ticket: u64, has_var: bool, var_of: const u8[:], req_aspect: f32) {
    tile.ticket = ticket;
    tile.status = TileStatus.Running;
    tile.operation = if has_var { TileOperation.Variation } else { TileOperation.Generate };
    tile.has_variation_of = has_var;
    if has_var {
        set_u8_32(tile.variation_of, var_of);
    } else {
        tile.variation_of.resize(0);
        tile.has_image = false;
        tile.aspect = kui_ui::clampf(req_aspect, 0.2, 5.0);
    }
    tile.requested_aspect = kui_ui::clampf(req_aspect, 0.2, 5.0);
    tile.progress = 0.0;
    tile.visual.reset(0.0);
    tile.error_en.resize(0);
    tile.error_zh.resize(0);
}

fn stop_tile(tile: Tile&) {
    if tile.status == TileStatus.Running || tile.status == TileStatus.Upscaling {
        tile.status = if tile.has_image { TileStatus.Ready } else { TileStatus.Stopped };
    }
}

fn requested_ratio(idx: i64) -> f32 {
    if idx == 1 { return 4.0 / 5.0; }
    if idx == 2 { return 16.0 / 9.0; }
    1.0
}

fn default_prompt(ui: const kui_ui::Ui&) -> const u8[:] {
    kui::tr(
        ui,
        "Quiet interiors in soft morning light, with textured walls, oak, and warm shadows",
        "柔和晨光下的室内，带有纹理墙面、橡木与暖色阴影",
    )
}

fn suggestion_text(ui: const kui_ui::Ui&, idx: i64) -> const u8[:] {
    if idx == 0 { return kui::tr(ui, "Terracotta architecture under a clear blue sky", "蓝天下的赤陶建筑"); }
    if idx == 1 { return kui::tr(ui, "Glazed cups on a pale table in soft daylight", "柔光下浅色桌面上的釉色茶杯"); }
    kui::tr(ui, "A reading corner with oak and woven linen", "橡木与亚麻布布置的阅读角")
}

fn model_name(idx: i64) -> const u8[:] {
    let names: (const u8[:])[3] = ["GPT Image", "Gemini", "Grok"];
    names[max(0, min(2, idx))]
}

fn aspect_name(idx: i64) -> const u8[:] {
    let names: (const u8[:])[3] = ["1:1", "4:5", "16:9"];
    names[max(0, min(2, idx))]
}

fn aspect_dims(idx: i64) -> const u8[:] {
    if idx == 1 { return "1024 × 1280"; }
    if idx == 2 { return "1536 × 864"; }
    "1024 × 1024"
}

fn make_sample_image(ticket: u64, scene_idx: i64, upscaled: bool, vseed: i64) -> GeneratedImage {
    let ws: i64[4] = [338, 460, 460, 354];
    let hs: i64[4] = [460, 366, 313, 460];
    let k = scene_idx % 4;
    var img = GeneratedImage {
        scene_idx: k,
        width: if upscaled { ws[k] * 2 } else { ws[k] },
        height: if upscaled { hs[k] * 2 } else { hs[k] },
        upscaled: upscaled,
        variant_seed: vseed,
        ..
    };
    set_u8_32(img.id, str("sample-", ticket));
    set_u8_48(img.alt_en, "Sample image");
    set_u8_48(img.alt_zh, "样例图片");
    img
}

fn new() -> ImageGeneration {
    var st = ImageGeneration {
        initialized: true,
        editor: kui::editor_new("image-gen-prompt", kui::InputMode.Multi, ""),
        model_idx: 0,
        aspect_idx: 0,
        has_selected: false,
        selected: 0,
        cursor: 0,
        serial: 0,
        fail_next: false,
        downloaded_at: -10.0,
        ..
    };
    var i: i64 = 0;
    while i < 4 {
        st.tiles[i].visual = kui_ui::slide_new(0.0);
        i += 1;
    }
    st
}

fn set_prompt(st: ImageGeneration&, text: const u8[:]) {
    st.editor.set_text(text);
}

fn set_progress(st: ImageGeneration&, ticket: u64, prog: f32, rm: bool) -> bool {
    var i: i64 = 0;
    while i < 4 {
        if accepts_update(st.tiles[i], ticket) {
            let clamped = kui_ui::clamp01(prog);
            st.tiles[i].progress = clamped;
            st.tiles[i].visual.duration(clamped, 0.24, rm);
            return true;
        }
        i += 1;
    }
    false
}

fn finish(st: ImageGeneration&, ticket: u64, img: GeneratedImage, rm: bool) -> bool {
    var i: i64 = 0;
    while i < 4 {
        if accepts_update(st.tiles[i], ticket) {
            st.tiles[i].image = img;
            st.tiles[i].has_image = true;
            st.tiles[i].aspect = image_ratio(img.width, img.height, st.tiles[i].requested_aspect);
            st.tiles[i].status = TileStatus.Ready;
            st.tiles[i].progress = 1.0;
            st.tiles[i].visual.duration(1.0, 0.24, rm);
            return true;
        }
        i += 1;
    }
    false
}

fn fail(st: ImageGeneration&, ticket: u64, err_en: const u8[:], err_zh: const u8[:]) -> bool {
    var i: i64 = 0;
    while i < 4 {
        if accepts_update(st.tiles[i], ticket) {
            st.tiles[i].status = TileStatus.Failed;
            set_u8_64(st.tiles[i].error_en, err_en);
            set_u8_64(st.tiles[i].error_zh, err_zh);
            return true;
        }
        i += 1;
    }
    false
}

// Render crisp procedural architectural interior artwork matching the 4 KUI room samples.
fn render_artwork_canvas(ui: kui_ui::Ui&, w: f32, h: f32, img: GeneratedImage) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let idx = img.scene_idx % 4;
    let shift = ((img.variant_seed % 3) as f32) * 0.04;

    let wall = if idx == 0 { kui_ui::rgb(0xe8dfd3) }
        else if idx == 1 { kui_ui::rgb(0xdccbb8) }
        else if idx == 2 { kui_ui::rgb(0xe4e0d8) }
        else { kui_ui::rgb(0xd8c8b6) };
    let floor_c = if idx == 0 { kui_ui::rgb(0xc6a98a) }
        else if idx == 1 { kui_ui::rgb(0x9e7d5d) }
        else if idx == 2 { kui_ui::rgb(0xb89f82) }
        else { kui_ui::rgb(0x8e6f52) };
    let sun_c = if idx == 0 { kui_ui::rgb(0xfaf3e4) }
        else if idx == 1 { kui_ui::rgb(0xf5e5cc) }
        else if idx == 2 { kui_ui::rgb(0xf7f4ec) }
        else { kui_ui::rgb(0xf2dfc4) };
    let accent = if idx == 0 { kui_ui::rgb(0xb86a4c) }
        else if idx == 1 { kui_ui::rgb(0x526b5c) }
        else if idx == 2 { kui_ui::rgb(0x7c5c43) }
        else { kui_ui::rgb(0x9a5b44) };
    let shadow_c = kui_ui::rgb(0x3a2d22).opacity(0.16);

    pb.add_rect(0.0, 0.0, w, h);
    pb.fill_into(dl, wall);

    pb.reset();
    pb.move_to(kui_ui::point(w * (0.14 + shift), 0.0));
    pb.line_to(kui_ui::point(w * (0.68 + shift), 0.0));
    pb.line_to(kui_ui::point(w * (0.86 + shift), h * 0.72));
    pb.line_to(kui_ui::point(w * (0.32 + shift), h * 0.72));
    pb.close();
    pb.fill_into(dl, sun_c.opacity(0.52));

    let arch_x = w * (0.18 + shift * 0.5);
    let arch_w = w * 0.34;
    let arch_top = h * 0.14;
    let arch_bot = h * 0.66;
    pb.reset();
    pb.add_rounded_rect(arch_x, arch_top, arch_w, arch_bot - arch_top, arch_w * 0.5, arch_w * 0.5);
    pb.fill_into(dl, shadow_c);
    pb.reset();
    pb.add_rounded_rect(arch_x + 5.0, arch_top + 5.0, arch_w - 10.0, arch_bot - arch_top - 10.0, (arch_w - 10.0) * 0.5, (arch_w - 10.0) * 0.5);
    pb.fill_into(dl, sun_c.opacity(0.85));

    let fy = h * 0.68;
    pb.reset();
    pb.add_rect(0.0, fy, w, h - fy);
    pb.fill_into(dl, floor_c);

    pb.reset();
    pb.add_rect(0.0, fy, w, 3.0);
    pb.fill_into(dl, shadow_c);

    let tx = w * (0.48 - shift * 0.4);
    let tw = w * 0.38;
    let ty = h * 0.57;
    pb.reset();
    pb.add_rounded_rect(tx, ty, tw, h * 0.045, 2.0, 2.0);
    pb.fill_into(dl, kui_ui::rgb(0x7d5d3f));
    pb.reset();
    pb.add_rect(tx + tw * 0.12, ty + h * 0.045, max(3.0, w * 0.025), h * 0.24);
    pb.add_rect(tx + tw * 0.84, ty + h * 0.045, max(3.0, w * 0.025), h * 0.24);
    pb.fill_into(dl, kui_ui::rgb(0x694c33));

    let vx = tx + tw * 0.46;
    let vy = ty - h * 0.11;
    pb.reset();
    pb.add_ellipse(vx, vy + h * 0.06, w * 0.048, h * 0.055, 20);
    pb.fill_into(dl, accent);
    pb.reset();
    pb.add_rounded_rect(vx - w * 0.02, vy - h * 0.015, w * 0.04, h * 0.04, 2.0, 2.0);
    pb.fill_into(dl, accent);

    if idx == 1 || idx == 3 {
        pb.reset();
        pb.add_rounded_rect(w * 0.62, h * 0.16, w * 0.22, h * 0.28, 2.0, 2.0);
        pb.fill_into(dl, kui_ui::rgb(0xf5f0e6));
        pb.stroke_into(dl, 2.0, kui_ui::rgb(0x6e563f), true);
        pb.reset();
        pb.add_circle(w * 0.73, h * 0.30, min(w, h) * 0.055, 18);
        pb.fill_into(dl, accent.opacity(0.8));
    }

    pb.reset();
    pb.move_to(kui_ui::point(w * 0.24, fy));
    pb.line_to(kui_ui::point(w * 0.62, fy));
    pb.line_to(kui_ui::point(w * 0.78, h));
    pb.line_to(kui_ui::point(w * 0.36, h));
    pb.close();
    pb.fill_into(dl, sun_c.opacity(0.28));

    kui_ui::canvas_el(ui, w, h, dl.vertices)
}

// Radial dot-field canvas for Empty / Idle state (8px grid, diameter 1.25 + strength * 3.0)
fn render_idle_dot_canvas(ui: kui_ui::Ui&, side: f32, p: kui::Paint) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let cx = side * 0.5;
    let cy = side * 0.5;
    let max_r = max(1.0, side * 0.48);
    var y: f32 = 4.0;
    while y < side - 2.0 {
        var x: f32 = 4.0;
        while x < side - 2.0 {
            let dx = x - cx;
            let dy = y - cy;
            let dist = sqrt(dx * dx + dy * dy);
            let strength = kui_ui::clamp01(1.0 - dist / max_r);
            let diam = 1.25 + strength * 3.0;
            let alpha = 0.14 + strength * 0.40;
            pb.reset();
            pb.add_circle(x, y, diam * 0.5, 8);
            pb.fill_into(dl, p.secondary.opacity(alpha));
            x += 8.0;
        }
        y += 8.0;
    }
    kui_ui::canvas_el(ui, side, side, dl.vertices)
}

fn start_one_tile(st: ImageGeneration&, idx: i64, is_variation: bool, now: f64) {
    if idx < 0 || idx >= 4 { return; }
    st.serial += 1;
    let ticket = st.serial;
    let ratio = requested_ratio(st.aspect_idx);
    let fail_this = (is_variation || idx == 1) && st.fail_next;
    if fail_this { st.fail_next = false; }

    var var_of: u8[..32] = [];
    if is_variation && st.tiles[idx].has_image {
        set_u8_32(var_of, st.tiles[idx].image.id);
    }
    prepare_tile(st.tiles[idx], ticket, is_variation, var_of, ratio);
    st.tiles[idx].started_at = now;
    st.tiles[idx].will_fail = fail_this;
    st.event_ticket = ticket;
    st.event_tile_idx = idx;
    st.last_event = ImageGenerationEvent.Generate;
}

fn generate_all(st: ImageGeneration&, now: f64) {
    if st.editor.value.len == 0 { return; }
    st.has_selected = false;
    var i: i64 = 0;
    while i < 4 {
        start_one_tile(st, i, false, now);
        i += 1;
    }
}

fn stop_all(st: ImageGeneration&) {
    var i: i64 = 0;
    while i < 4 {
        if st.tiles[i].status == TileStatus.Running || st.tiles[i].status == TileStatus.Upscaling {
            st.event_ticket = st.tiles[i].ticket;
            stop_tile(st.tiles[i]);
            st.last_event = ImageGenerationEvent.Cancel;
        }
        i += 1;
    }
}

fn upscale_selected(st: ImageGeneration&, now: f64) {
    if !st.has_selected { return; }
    let i = st.selected;
    if !st.tiles[i].has_image { return; }
    st.serial += 1;
    st.tiles[i].ticket = st.serial;
    st.tiles[i].status = TileStatus.Upscaling;
    st.tiles[i].operation = TileOperation.Upscale;
    st.tiles[i].has_variation_of = false;
    st.tiles[i].requested_aspect = st.tiles[i].aspect;
    st.tiles[i].progress = 0.0;
    st.tiles[i].started_at = now;
    st.tiles[i].will_fail = false;
    st.tiles[i].visual.reset(0.0);
    st.event_ticket = st.serial;
    st.event_tile_idx = i;
    set_u8_32(st.event_image_id, st.tiles[i].image.id);
    st.last_event = ImageGenerationEvent.Upscale;
}

fn init_image_gen(st: ImageGeneration&, ui: const kui_ui::Ui&) {
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    if !st.initialized {
        st = new();
        st.editor.set_text(default_prompt(ui));
        st.last_chinese = is_zh;
        generate_all(st, kui_ui::now_secs());
    } else if !st.user_edited && st.last_chinese != is_zh {
        st.editor.set_text(default_prompt(ui));
        st.last_chinese = is_zh;
    }
}

fn all_tiles_empty(st: const ImageGeneration&) -> bool {
    var i: i64 = 0;
    while i < 4 {
        if st.tiles[i].status != TileStatus.Empty { return false; }
        i += 1;
    }
    true
}

fn any_tile_busy(st: const ImageGeneration&) -> bool {
    var i: i64 = 0;
    while i < 4 {
        if st.tiles[i].status == TileStatus.Running || st.tiles[i].status == TileStatus.Upscaling {
            return true;
        }
        i += 1;
    }
    false
}

fn render(st: ImageGeneration&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();
    let base = kui_ui::eid_hash("image-generation");
    let grid_id = kui_ui::eid_hash("image-grid");
    st.last_event = ImageGenerationEvent.None;

    let any_busy = any_tile_busy(st);

    // Handle prompt editor interactions (including Cmd/Ctrl+Return submit!)
    if ui.was_clicked(st.editor.id) { ui.set_focus(st.editor.id, false); }
    let ed_ev = st.editor.handle_input(ui, false, true);
    if ed_ev == kui::EditEvent.Changed {
        st.user_edited = true;
    } else if ed_ev == kui::EditEvent.Submitted && !any_busy {
        generate_all(st, now);
    }

    var mi: i64 = 0;
    while mi < 3 {
        if ui.was_clicked(kui_ui::eid_index(base, 10 + mi)) { st.model_idx = mi; }
        mi += 1;
    }
    var ai: i64 = 0;
    while ai < 3 {
        if ui.was_clicked(kui_ui::eid_index(base, 20 + ai)) { st.aspect_idx = ai; }
        ai += 1;
    }
    let gen_id = kui_ui::eid_hash("image-generate");
    if ui.was_clicked(gen_id) {
        if any_busy { stop_all(st); } else { generate_all(st, now); }
    }

    let primary = if st.has_selected { st.selected } else { st.cursor };
    let primary_tile_id = kui_ui::eid_index(base, 40 + primary);

    // Keyboard navigation on #image-grid or active tile: Escape / Return / Space / Left / Up / Right / Down
    let grid_focused = ui.is_focused(grid_id) || ui.is_focused(primary_tile_id);
    if grid_focused && !all_tiles_empty(st) {
        var ev_i: i64 = 0;
        while ev_i < ui.events.len {
            let ev = ui.events[ev_i];
            if ev.kind == kui_ui::UiEventKind.KeyDown {
                let k = ui.event_key_name(ev);
                if k == "Escape" && st.has_selected {
                    st.has_selected = false;
                    ui.focused_eid = grid_id;
                    st.last_event = ImageGenerationEvent.Select;
                } else if k == "Return" || k == "Space" {
                    let cur = st.cursor;
                    if st.tiles[cur].status == TileStatus.Ready {
                        if st.has_selected && st.selected == cur {
                            st.has_selected = false;
                        } else {
                            st.has_selected = true;
                            st.selected = cur;
                        }
                        st.last_event = ImageGenerationEvent.Select;
                    }
                } else if k == "Left" || k == "Up" {
                    st.cursor = max(0, st.cursor - 1);
                    if st.has_selected && st.tiles[st.cursor].status == TileStatus.Ready {
                        st.selected = st.cursor;
                    }
                } else if k == "Right" || k == "Down" {
                    st.cursor = min(3, st.cursor + 1);
                    if st.has_selected && st.tiles[st.cursor].status == TileStatus.Ready {
                        st.selected = st.cursor;
                    }
                }
            }
            ev_i += 1;
        }
    }

    if ui.was_clicked(primary_tile_id) && st.tiles[primary].status == TileStatus.Ready {
        if st.has_selected && st.selected == primary {
            st.has_selected = false;
        } else {
            st.has_selected = true;
            st.selected = primary;
        }
        st.last_event = ImageGenerationEvent.Select;
    }

    var ti: i64 = 0;
    while ti < 4 {
        let thumb_id = kui_ui::eid_index(base, 60 + ti);
        if ui.was_clicked(thumb_id) {
            st.cursor = ti;
            if st.tiles[ti].status == TileStatus.Ready {
                st.has_selected = true;
                st.selected = ti;
            } else {
                st.has_selected = false;
            }
            st.last_event = ImageGenerationEvent.Select;
        }
        let retry_id = kui_ui::eid_index(base, 80 + ti);
        if ui.was_clicked(retry_id) && st.tiles[ti].status == TileStatus.Failed {
            if st.tiles[ti].operation == TileOperation.Upscale {
                st.has_selected = true;
                st.selected = ti;
                upscale_selected(st, now);
            } else {
                start_one_tile(st, ti, st.tiles[ti].has_variation_of, now);
            }
        }
        let restore_id = kui_ui::eid_index(base, 90 + ti);
        if ui.was_clicked(restore_id) && st.tiles[ti].status == TileStatus.Failed && st.tiles[ti].has_image {
            st.tiles[ti].status = TileStatus.Ready;
            st.tiles[ti].error_en.resize(0);
            st.tiles[ti].error_zh.resize(0);
        }
        ti += 1;
    }

    let up_id = kui_ui::eid_hash("image-upscale");
    if ui.was_clicked(up_id) { upscale_selected(st, now); }
    let vary_id = kui_ui::eid_hash("image-vary");
    if ui.was_clicked(vary_id) && st.has_selected {
        let idx = st.selected;
        st.has_selected = false;
        start_one_tile(st, idx, true, now);
    }
    let dl_id = kui_ui::eid_hash("image-download");
    if ui.was_clicked(dl_id) && st.has_selected {
        st.downloaded_at = now;
        set_u8_32(st.event_image_id, st.tiles[st.selected].image.id);
        st.last_event = ImageGenerationEvent.Download;
    }
    var si: i64 = 0;
    while si < 3 {
        let sid = kui_ui::eid_index(base, 110 + si);
        if ui.was_clicked(sid) {
            st.editor.set_text(suggestion_text(ui, si));
            st.user_edited = true;
        }
        si += 1;
    }

    let measured_w = ui.bounds_of(base).size.width;
    let card_w = if measured_w > 1.0 { measured_w } else { min(522.0, max(240.0, ui.viewport_w - 24.0)) };
    let side = min(440.0, max(200.0, card_w - 34.0));
    let is_idle = all_tiles_empty(st);

    var stage_el = kui_ui::div(ui);
    if is_idle {
        // Complete #image-idle state with radial dot-field canvas, dimension label, and clickable suggestions
        var sug_list = kui_ui::div(ui).w_full().flex_col().items_center().gap(6.0);
        si = 0;
        while si < 3 {
            let stxt = suggestion_text(ui, si);
            let sid = kui_ui::eid_index(base, 110 + si);
            sug_list = sug_list.child(
                kui_ui::div(ui)
                    .id_u64(sid)
                    .role(kgpui::Role.Button)
                    .aria_label(stxt)
                    .tab_index(0)
                    .focus_ring(p.focus)
                    .px_pad(10.0)
                    .py_pad(6.0)
                    .rounded(r)
                    .border_1()
                    .border_color(p.line)
                    .bg(p.panel.opacity(0.88))
                    .hover_bg(p.hover)
                    .cursor_pointer()
                    .child(kui_ui::text_el(ui, stxt).text_size(12.0).text_color(p.secondary))
            );
            si += 1;
        }

        stage_el = kui_ui::div(ui)
            .id("image-idle")
            .relative()
            .w(side)
            .h(side)
            .rounded(r)
            .border_1()
            .border_color(p.line)
            .bg(p.tray)
            .overflow_hidden()
            .child(kui_ui::div(ui).absolute().inset_0().child(render_idle_dot_canvas(ui, side, p)))
            .child(
                kui_ui::div(ui)
                    .absolute()
                    .top(10.0)
                    .right(12.0)
                    .child(kui_ui::text_el(ui, aspect_dims(st.aspect_idx)).text_size(12.0).text_color(p.faint).whitespace_nowrap())
            )
            .child(
                kui_ui::div(ui)
                    .absolute()
                    .inset_0()
                    .p(16.0)
                    .flex_col()
                    .items_center()
                    .justify_center()
                    .gap(12.0)
                    .child(
                        kui_ui::text_el(ui, kui::tr(ui, "Describe an image, then generate", "描述画面，然后点击生成"))
                            .text_size(14.0)
                            .font_medium()
                            .text_color(p.ink)
                    )
                    .child(sug_list)
            );
    } else {
        let cur_primary = if st.has_selected { st.selected } else { st.cursor };
        let tile = st.tiles[cur_primary];
        let raw_prog, p_anim = st.tiles[cur_primary].visual.value(rm);
        if p_anim { ui.request_animation_frame(); }
        let prog = kui_ui::clamp01(raw_prog);

        let tile_h = min(520.0, max(120.0, side / kui_ui::clampf(tile.aspect, 0.2, 5.0)));
        let tile_status_lbl = match tile.status {
            Empty => kui::tr(ui, "Waiting", "等待生成"),
            Running => kui::tr(ui, "Generating", "生成中"),
            Ready => kui::tr(ui, "Image ready", "图片已生成"),
            Failed => kui::tr(ui, "Failed", "生成失败"),
            Stopped => kui::tr(ui, "Stopped", "已停止"),
            Upscaling => kui::tr(ui, "Upscaling", "放大中"),
        };

        let cur_tile_eid = kui_ui::eid_index(base, 40 + cur_primary);
        let tile_selected = st.has_selected && st.selected == cur_primary;
        let tile_border = if tile_selected {
            p.bright
        } else if tile.status == TileStatus.Ready && ui.is_hovered(cur_tile_eid) {
            p.ink.opacity(0.24)
        } else {
            p.ink.opacity(0.07)
        };

        var tile_view = kui_ui::div(ui)
            .id_u64(cur_tile_eid)
            .role(kgpui::Role.Button)
            .aria_label(str(tile_status_lbl, " ", cur_primary + 1))
            .tab_index(0)
            .focus_ring(p.focus)
            .w(side)
            .h(tile_h)
            .relative()
            .overflow_hidden()
            .rounded(r)
            .border(if tile_selected { 2.0 } else { 1.0 })
            .border_color(tile_border)
            .bg(p.tray)
            .cursor_pointer();

        if tile.has_image {
            tile_view = tile_view.child(render_artwork_canvas(ui, side, tile_h, tile.image));
        }
        if tile.status == TileStatus.Running || tile.status == TileStatus.Upscaling {
            if tile.status == TileStatus.Running {
                let cells: i64 = if prog < 0.33 { 4 } else if prog < 0.66 { 8 } else { 16 };
                var ddl = kui_ui::DrawList { .. };
                var dpb = kui_ui::PathBuilder { .. };
                let cw = side / cells;
                let ch = tile_h / cells;
                var gy: i64 = 0;
                while gy < cells {
                    var gx: i64 = 0;
                    while gx < cells {
                        let hash = (gx * 37 + gy * 53 + cur_primary * 17) % 13;
                        let alpha = 0.025 + hash * 0.004;
                        let col = p.tray.blend(p.bright.opacity(alpha));
                        dpb.reset();
                        dpb.add_rect(gx * cw, gy * ch, cw + 0.5, ch + 0.5);
                        dpb.fill_into(ddl, col);
                        gx += 1;
                    }
                    gy += 1;
                }
                tile_view = tile_view.child(kui_ui::div(ui).absolute().inset_0().child(kui_ui::canvas_el(ui, side, tile_h, ddl.vertices)));
            } else {
                tile_view = tile_view.child(kui_ui::div(ui).absolute().inset_0().bg(p.panel.opacity(0.35 * (1.0 - prog))));
            }
            let pct_i = (prog * 100.0 + 0.5) as i64;
            tile_view = tile_view.child(
                kui_ui::div(ui)
                    .absolute()
                    .bottom(8.0)
                    .left(8.0)
                    .h(24.0)
                    .pl(5.0)
                    .pr(8.0)
                    .rounded_full()
                    .bg(kgpui::black().opacity(0.50))
                    .flex_row()
                    .items_center()
                    .child(kui_ui::text_el(ui, str(tile_status_lbl, " ", pct_i, "%")).text_size(12.0).text_color(kgpui::white()).whitespace_nowrap())
            );
        } else if tile.status == TileStatus.Failed {
            let err_s = kui::tr(ui, tile.error_en, tile.error_zh);
            var fail_box = kui_ui::div(ui)
                .absolute()
                .inset_0()
                .bg(p.panel.opacity(0.88))
                .flex_col()
                .items_center()
                .justify_center()
                .gap(8.0)
                .child(kui_ui::text_el(ui, str(tile_status_lbl, " · ", err_s)).text_size(13.0).text_color(p.danger))
                .child(
                    kui_ui::div(ui)
                        .id_u64(kui_ui::eid_index(base, 80 + cur_primary))
                        .role(kgpui::Role.Button)
                        .aria_label(kui::tr(ui, "Retry", "重试"))
                        .tab_index(0)
                        .focus_ring(p.focus)
                        .h(32.0)
                        .px_pad(12.0)
                        .rounded(8.0)
                        .bg(p.panel)
                        .border_1()
                        .border_color(p.line)
                        .hover_bg(p.panel.opacity(0.55))
                        .flex_row()
                        .items_center()
                        .cursor_pointer()
                        .child(kui_ui::text_el(ui, kui::tr(ui, "Retry", "重试")).text_size(14.0).line_height(20.0).text_color(p.ink).whitespace_nowrap())
                );
            if tile.has_image {
                fail_box = fail_box.child(
                    kui_ui::div(ui)
                        .id_u64(kui_ui::eid_index(base, 90 + cur_primary))
                        .role(kgpui::Role.Button)
                        .aria_label(kui::tr(ui, "Restore original", "恢复原图"))
                        .tab_index(0)
                        .focus_ring(p.focus)
                        .h(32.0)
                        .px_pad(12.0)
                        .rounded(8.0)
                        .bg(p.panel)
                        .border_1()
                        .border_color(p.line)
                        .hover_bg(p.panel.opacity(0.55))
                        .flex_row()
                        .items_center()
                        .cursor_pointer()
                        .child(kui_ui::text_el(ui, kui::tr(ui, "Restore original", "恢复原图")).text_size(14.0).line_height(20.0).text_color(p.ink).whitespace_nowrap())
                );
            }
            tile_view = tile_view.child(fail_box);
        } else if tile.status != TileStatus.Ready {
            tile_view = tile_view.child(
                kui_ui::div(ui)
                    .absolute()
                    .inset_0()
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(kui_ui::text_el(ui, tile_status_lbl).text_size(13.0).text_color(p.secondary))
            );
        }

        // 4 Thumbnail selector strip
        var thumbs = kui_ui::div(ui).w(side).flex_row().flex_wrap().items_center().gap(6.0);
        ti = 0;
        while ti < 4 {
            let is_cur = ti == cur_primary;
            let t_lbl = str(kui::tr(ui, "Image", "图片"), " ", ti + 1);
            let t_content = if st.tiles[ti].has_image {
                render_artwork_canvas(ui, 44.0, 44.0, st.tiles[ti].image)
            } else {
                kui_ui::text_el(ui, str(ti + 1)).text_size(12.0).text_color(p.secondary)
            };
            thumbs = thumbs.child(
                kui_ui::div(ui)
                    .id_u64(kui_ui::eid_index(base, 60 + ti))
                    .role(kgpui::Role.Button)
                    .aria_label(t_lbl)
                    .tab_index(0)
                    .selected(is_cur)
                    .size(44.0)
                    .flex_none()
                    .overflow_hidden()
                    .rounded(r)
                    .border_1()
                    .border_color(if is_cur { p.ink } else { p.line })
                    .bg(p.tray)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .cursor_pointer()
                    .focus_ring(p.focus)
                    .child(t_content)
            );
            ti += 1;
        }

        stage_el = kui_ui::div(ui)
            .id_u64(grid_id)
            .tab_index(0)
            .flex_col()
            .items_center()
            .gap(10.0)
            .child(tile_view)
            .child(thumbs);
    }

    // Actions row: Upscale / Vary / Download whenever the *selected* tile itself is Ready
    var actions = kui_ui::div(ui).w_full().flex_row().flex_wrap().items_center().gap(8.0);
    let can_act = st.has_selected && st.tiles[st.selected].status == TileStatus.Ready;
    let dl_recent = (now - st.downloaded_at) < 1.8;
    if dl_recent { ui.request_animation_frame(); }
    let dl_lbl = if dl_recent { kui::tr(ui, "Downloaded", "已下载") } else { kui::tr(ui, "Download", "下载") };
    if can_act {
        let act_ids: u64[3] = [up_id, vary_id, dl_id];
        var act_i: i64 = 0;
        while act_i < 3 {
            let lbl = if act_i == 0 { kui::tr(ui, "Upscale", "放大") } else if act_i == 1 { kui::tr(ui, "Vary", "生成变体") } else { dl_lbl };
            actions = actions.child(
                kui_ui::div(ui)
                    .id_u64(act_ids[act_i])
                    .role(kgpui::Role.Button)
                    .aria_label(lbl)
                    .tab_index(0)
                    .h(32.0)
                    .px_pad(10.0)
                    .flex_none()
                    .rounded(8.0)
                    .bg(p.panel)
                    .border_1()
                    .border_color(p.line)
                    .hover_bg(p.panel.opacity(0.55))
                    .flex_row()
                    .items_center()
                    .cursor_pointer()
                    .focus_ring(p.focus)
                    .child(kui_ui::text_el(ui, lbl).text_size(14.0).line_height(20.0).font_medium().text_color(p.ink).whitespace_nowrap())
            );
            act_i += 1;
        }
    } else if any_busy {
        var act_i: i64 = 0;
        while act_i < 3 {
            let lbl = if act_i == 0 { kui::tr(ui, "Upscale", "放大") } else if act_i == 1 { kui::tr(ui, "Vary", "生成变体") } else { kui::tr(ui, "Download", "下载") };
            actions = actions.child(
                kui_ui::div(ui)
                    .h(32.0)
                    .px_pad(10.0)
                    .flex_none()
                    .rounded(r)
                    .bg(p.tray)
                    .opacity(0.45)
                    .flex_row()
                    .items_center()
                    .child(kui_ui::text_el(ui, lbl).text_size(14.0).line_height(20.0).text_color(p.secondary).whitespace_nowrap())
            );
            act_i += 1;
        }
    }

    // Prompt editor box with real caret & selection (h=76, p=12, 14px, line_height=20)
    let ed_focused = ui.is_focused(st.editor.id);
    let ph = kui::tr(ui, "Describe the image you want", "描述你想要的图片");
    var prompt_box = kui_ui::div(ui)
        .id_u64(st.editor.id)
        .role(kgpui::Role.MultilineTextInput)
        .aria_label(kui::tr(ui, "Image prompt", "图片描述"))
        .tab_index(0)
        .relative()
        .w_full()
        .h(76.0)
        .p(12.0)
        .rounded(r)
        .border_1()
        .border_color(if ui.is_focus_visible(st.editor.id) { p.focus } else { p.line })
        .bg(p.tray)
        .overflow_y_scroll()
        .flex_col()
        .cursor_text();

    if st.editor.value.len == 0 {
        var ph_row = kui_ui::div(ui).w_full().min_h(20.0).flex_row().items_center();
        if ed_focused {
            ph_row = ph_row.child(kui_ui::div(ui).w(1.2).h(17.0).bg(p.ink).flex_none()
                .opacity(kui::editor_caret_opacity(ui, st.editor.id, st.editor.cursor, st.editor.value.len)));
        }
        ph_row = ph_row.child(kui_ui::text_el(ui, ph).relative().left(if ed_focused { 3.0 } else { 0.0 }).text_size(14.0).line_height(20.0).text_color(p.faint));
        prompt_box = prompt_box.child(ph_row);
    } else {
        if ed_focused && st.editor.select_all {
            prompt_box = prompt_box.child(kui_ui::div(ui).absolute().inset_0().rounded(6.0).bg(p.bright.opacity(0.16)));
        }
        let val = st.editor.value;
        let cur = min(val.len, max(0, st.editor.cursor));
        var row = kui_ui::div(ui).relative().w_full().min_h(20.0).flex_col();
        row = row.child(kui_ui::text_el(ui, val).w_full().text_size(14.0).line_height(20.0).text_color(p.ink));
        if ed_focused && !st.editor.select_all {
            let cx = kui_ui::measure_text_width(val[0..cur], 14.0);
            row = row.child(kui_ui::div(ui).absolute().top(1.5).left(cx).w(1.2).h(17.0).bg(p.ink)
                .opacity(kui::editor_caret_opacity(ui, st.editor.id, st.editor.cursor, st.editor.value.len)));
        }
        prompt_box = prompt_box.child(row);
    }

    // Model + aspect + Generate options row
    var options = kui_ui::div(ui).w_full().flex_row().flex_wrap().items_center().gap(6.0);
    mi = 0;
    while mi < 3 {
        let mname = model_name(mi);
        let active = st.model_idx == mi;
        let bm, has_bm = kui::infer_app_brand(mname);
        var pill = kui_ui::div(ui)
            .id_u64(kui_ui::eid_index(base, 10 + mi))
            .role(kgpui::Role.Button)
            .aria_label(mname)
            .tab_index(0)
            .selected(active)
            .h(32.0)
            .px_pad(9.0)
            .flex_none()
            .rounded(8.0)
            .bg(if active { p.panel } else { kgpui::transparent_black() })
            .hover_bg(if active { p.panel } else { p.panel.opacity(0.55) })
            .when(active) { it.border_1().border_color(p.line) }
            .flex_row()
            .items_center()
            .gap(5.0)
            .cursor_pointer()
            .focus_ring(p.focus);
        if has_bm { pill = pill.child(kui::brand_mark_el(ui, bm, 15.0, if active { p.ink } else { p.secondary })); }
        pill = pill.child(kui_ui::text_el(ui, mname).text_size(14.0).line_height(20.0).text_color(if active { p.ink } else { p.secondary }).whitespace_nowrap());
        options = options.child(pill);
        mi += 1;
    }
    ai = 0;
    while ai < 3 {
        let aname = aspect_name(ai);
        let active = st.aspect_idx == ai;
        options = options.child(
            kui_ui::div(ui)
                .id_u64(kui_ui::eid_index(base, 20 + ai))
                .role(kgpui::Role.Button)
                .aria_label(aname)
                .tab_index(0)
                .selected(active)
                .h(32.0)
                .px_pad(8.0)
                .flex_none()
                .rounded(8.0)
                .bg(if active { p.panel } else { kgpui::transparent_black() })
                .hover_bg(if active { p.panel } else { p.panel.opacity(0.55) })
                .when(active) { it.border_1().border_color(p.line) }
                .flex_row()
                .items_center()
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui_ui::text_el(ui, aname).text_size(14.0).line_height(20.0).text_color(if active { p.ink } else { p.secondary }).whitespace_nowrap())
        );
        ai += 1;
    }
    let gen_lbl = if any_busy { kui::tr(ui, "Stop", "停止") } else { kui::tr(ui, "Generate", "生成") };
    options = options.child(
        kui_ui::div(ui)
            .id_u64(gen_id)
            .role(kgpui::Role.Button)
            .aria_label(gen_lbl)
            .tab_index(0)
            .h(32.0)
            .px_pad(12.0)
            .flex_none()
            .rounded(8.0)
            .bg(p.bright)
            .hover_bg(kui::primary_hover(p, 0.12))
            .flex_row()
            .items_center()
            .cursor_pointer()
            .focus_ring(p.focus)
            .child(kui_ui::text_el(ui, gen_lbl).text_size(14.0).line_height(20.0).font_medium().text_color(p.inverse).whitespace_nowrap())
    );

    kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(kui::tr(ui, "Image generation", "图片生成"))
        .w_full()
        .max_w(522.0)
        .p(16.0)
        .rounded(r)
        .border_1()
        .border_color(if ed_focused { p.line.blend(p.ink.opacity(0.22)) } else { p.line })
        .bg(p.panel)
        .flex_col()
        .items_center()
        .gap(12.0)
        .child(stage_el)
        .child(actions)
        .child(prompt_box)
        .child(options)
}

var preview_states: ImageGeneration[24] = [ImageGeneration { .. }; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot_idx = if ui.preview_slot >= 0 && ui.preview_slot < 24 { ui.preview_slot } else { 0 };
    let g_demo .= preview_states[slot_idx];
    if kui_ui::begin_demo(ui, "demo:image_generation:session", true) {
        g_demo = ImageGeneration { .. };
    }
    init_image_gen(g_demo, ui);

    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();

    let fail_id = kui_ui::eid_hash("image-example-fail");
    if ui.was_clicked(fail_id) { g_demo.fail_next = !g_demo.fail_next; }

    // Host-owned 4-step 960ms diffusion simulator matching extra_story/image_generation.rs
    var sim_busy = false;
    var i: i64 = 0;
    while i < 4 {
        if g_demo.tiles[i].status == TileStatus.Running || g_demo.tiles[i].status == TileStatus.Upscaling {
            let elapsed = max(0.0, now - g_demo.tiles[i].started_at) as f32;
            let step = floor(elapsed / 0.24) + 1.0;
            let frac = kui_ui::clamp01(step / 4.0);
            let tkt = g_demo.tiles[i].ticket;
            let _ = set_progress(g_demo, tkt, frac, rm);
            if elapsed >= 0.96 || rm {
                if g_demo.tiles[i].will_fail {
                    let _ = fail(g_demo, tkt, "Sample failure — retry", "样例失败，请重试");
                } else {
                    let is_up = g_demo.tiles[i].status == TileStatus.Upscaling;
                    let vseed = if g_demo.tiles[i].operation == TileOperation.Variation { g_demo.tiles[i].image.variant_seed + 1 } else { 0 };
                    let img = make_sample_image(tkt, i, is_up, vseed);
                    let _ = finish(g_demo, tkt, img, rm);
                }
            } else {
                sim_busy = true;
            }
        }
        i += 1;
    }
    if sim_busy { ui.request_animation_frame(); }

    let card = render(g_demo, ui);
    if any_tile_busy(g_demo) { ui.request_animation_frame(); }

    let fail_lbl = kui::tr(ui, "Fail one image", "模拟一张图片失败");
    let fail_toggle = kui_ui::div(ui)
        .id_u64(fail_id)
        .role(kgpui::Role.Switch)
        .aria_label(fail_lbl)
        .tab_index(0)
        .checked(g_demo.fail_next)
        .h(30.0)
        .px_pad(10.0)
        .flex_none()
        .rounded(r)
        .bg(if g_demo.fail_next { p.panel } else { kgpui::transparent_black() })
        .when(g_demo.fail_next) { it.border_1().border_color(p.line) }
        .hover_bg(p.hover)
        .flex_row()
        .items_center()
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(kui_ui::text_el(ui, fail_lbl).text_size(12.5).text_color(if g_demo.fail_next { p.ink } else { p.secondary }).whitespace_nowrap());

    kui_ui::div(ui)
        .w_full()
        .p(12.0)
        .flex_col()
        .items_center()
        .justify_center()
        .gap(8.0)
        .child(card)
        .child(fail_toggle)
}
