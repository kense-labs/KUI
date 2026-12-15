// AvatarUpload — Local avatar preview and normalized crop with zoom, pan, and ticketed upload boundary.
// Source-to-source pure-K translation of KUI registry/src/components/avatar_upload.rs and apps/story/src/family_story/forms.rs.

namespace kui_avatar_upload;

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
import primitives.form_chrome;
import primitives.form_files;
import primitives.glyph;

struct AvatarCrop {
    zoom: f32 = 1.0,
    x: f32 = 0.0,
    y: f32 = 0.0,
}

enum AvatarEventKind {
    None,
    Upload,
    Removed,
}

struct AvatarEvent {
    kind: AvatarEventKind = AvatarEventKind.None,
    ticket: i64 = 0,
    crop: AvatarCrop = AvatarCrop {},
}

struct Photo {
    preset_id: i64 = 0, // 0..2 studio sample portraits
    name: const u8[:] = "studio-1.png",
    bytes: i64 = 48000,
    crop: AvatarCrop = AvatarCrop {},
}

struct AvatarUpload {
    id_str: const u8[:],
    name: const u8[:] = "Jordan Reyes",
    has_current: bool = false,
    current: Photo = Photo {},
    has_draft: bool = false,
    draft: Photo = Photo {},
    uploading: bool = false,
    ticket: i64 = 0,
    error_code: i64 = 0, // 0 none, 1 >5MB, 2 bad format, 3 custom error
    error_msg: u8[..96] = [],
    progress_slide: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    size_slide: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    inset_slide: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    saved_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    drag_active: bool = false,
    drag_origin_x: f32 = 0.0,
    drag_origin_y: f32 = 0.0,
    drag_crop_x: f32 = 0.0,
    drag_crop_y: f32 = 0.0,
    last_event: AvatarEvent = AvatarEvent {},
}

let LIMIT_BYTES: i64 = 5 * 1024 * 1024;

fn photo_id(id: const u8[:]) -> u64 { kui_ui::eid_child(kui_ui::eid_hash(id), "photo") }
fn replace_id(id: const u8[:]) -> u64 { kui_ui::eid_child(kui_ui::eid_hash(id), "replace") }
fn remove_id(id: const u8[:]) -> u64 { kui_ui::eid_child(kui_ui::eid_hash(id), "remove") }
fn zoom_out_id(id: const u8[:]) -> u64 { kui_ui::eid_child(kui_ui::eid_hash(id), "out") }
fn zoom_in_id(id: const u8[:]) -> u64 { kui_ui::eid_child(kui_ui::eid_hash(id), "in") }
fn save_id(id: const u8[:]) -> u64 { kui_ui::eid_child(kui_ui::eid_hash(id), "save") }
fn cancel_id(id: const u8[:]) -> u64 { kui_ui::eid_child(kui_ui::eid_hash(id), "cancel") }

fn new(id: const u8[:], name: const u8[:]) -> AvatarUpload {
    AvatarUpload {
        id_str: id,
        name: name,
        has_current: false,
        current: Photo {},
        has_draft: false,
        draft: Photo {},
        uploading: false,
        ticket: 0,
        error_code: 0,
        error_msg: [],
        progress_slide: kui_ui::slide_snappy(0.0),
        size_slide: kui_ui::slide_snappy(88.0),
        inset_slide: kui_ui::slide_snappy(0.0),
        saved_clock: kui_ui::phase_clock_new(),
        drag_active: false,
        drag_origin_x: 0.0,
        drag_origin_y: 0.0,
        drag_crop_x: 0.0,
        drag_crop_y: 0.0,
        last_event: AvatarEvent {},
    }
}

fn extract_initials(name: const u8[:]) -> u8[..16] {
    var out: u8[..16] = [];
    var count: i64 = 0;
    var in_word = false;
    var off: i64 = 0;
    while off < name.len && count < 2 {
        let cp, nxt = kui_ui::utf8_next(name, off);
        let step = max(off + 1, nxt);
        let is_ws = cp == 32 || cp == 9 || cp == 10 || cp == 13;
        if is_ws {
            in_word = false;
        } else if !in_word {
            in_word = true;
            if out.len + (step - off) <= 16 {
                out.append(name[off..step]);
                count += 1;
            }
        }
        off = step;
    }
    if out.len == 0 {
        out.append("＋");
    }
    out
}

fn set_photo(av: AvatarUpload&, preset_id: i64, name: const u8[:], bytes: i64) {
    av.has_current = true;
    av.current = Photo {
        preset_id: preset_id,
        name: name,
        bytes: bytes,
        crop: AvatarCrop { zoom: 1.0, x: 0.0, y: 0.0 },
    };
}

fn select_photo(av: AvatarUpload&, preset_id: i64, name: const u8[:], bytes: i64, valid_image: bool) {
    if av.uploading { return; }
    av.error_code = 0;
    av.error_msg.resize(0);
    if bytes > LIMIT_BYTES {
        av.error_code = 1;
        return;
    }
    if !valid_image {
        av.error_code = 2;
        return;
    }
    av.has_draft = true;
    av.draft = Photo {
        preset_id: preset_id,
        name: name,
        bytes: bytes,
        crop: AvatarCrop { zoom: 1.0, x: 0.0, y: 0.0 },
    };
}

fn select_sample(av: AvatarUpload&, preset: i64, bytes: i64, valid_image: bool) {
    let fname = if preset == 0 { "studio-1.png" } else if preset == 1 { "studio-2.png" } else { "studio-3.png" };
    av.select_photo(preset, fname, bytes, valid_image);
}

fn report(av: AvatarUpload&, ticket: i64, progress: f32, rm: bool = false) {
    if av.uploading && av.ticket == ticket {
        av.progress_slide.duration(kui_ui::clamp01(progress), 0.16, rm);
    }
}

fn finish(av: AvatarUpload&, ticket: i64, ok: bool, err_msg: const u8[:] = "", rm: bool = false) {
    if !av.uploading || av.ticket != ticket { return; }
    av.uploading = false;
    if ok {
        av.current = av.draft;
        av.has_current = true;
        av.has_draft = false;
        av.saved_clock.restart(rm);
        av.error_code = 0;
        av.error_msg.resize(0);
    } else {
        av.error_code = 3;
        av.error_msg.resize(0);
        let n = min(96, err_msg.len);
        if n > 0 { av.error_msg.append(err_msg[0..n]); }
    }
}

fn zoom_draft(av: AvatarUpload&, delta: f32) {
    if !av.has_draft { return; }
    av.draft.crop.zoom = clamp(av.draft.crop.zoom + delta, 1.0, 3.0);
    let lim = (av.draft.crop.zoom - 1.0) * 0.5;
    av.draft.crop.x = clamp(av.draft.crop.x, -lim, lim);
    av.draft.crop.y = clamp(av.draft.crop.y, -lim, lim);
}

// Vector-rendered circular studio portrait artwork matching upstream studio-1..3 sample photos
fn render_studio_portrait(ui: kui_ui::Ui&, preset: i64, side: f32, crop: AvatarCrop, inset: f32) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let scale = 1.0 - 0.10 * inset;
    let draw_s = side * scale;
    let cx = side * 0.5 + crop.x * draw_s;
    let cy = side * 0.5 + crop.y * draw_s;
    let z = crop.zoom * scale;

    let bg_col = match preset {
        0 => kui_ui::rgb(0xdfeaf7),
        1 => kui_ui::rgb(0xf6e4d6),
        _ => kui_ui::rgb(0xdff2e9),
    };
    let accent_col = match preset {
        0 => kui_ui::rgb(0x4b74b2),
        1 => kui_ui::rgb(0xc66d43),
        _ => kui_ui::rgb(0x2e856e),
    };
    let coat_col = match preset {
        0 => kui_ui::rgb(0x223047),
        1 => kui_ui::rgb(0x3a2a24),
        _ => kui_ui::rgb(0x1f3632),
    };
    let skin_col = match preset {
        0 => kui_ui::rgb(0xe8be9e),
        1 => kui_ui::rgb(0xd49b76),
        _ => kui_ui::rgb(0xf0ccb0),
    };
    let hair_col = match preset {
        0 => kui_ui::rgb(0x241d1a),
        1 => kui_ui::rgb(0x1b1716),
        _ => kui_ui::rgb(0x523726),
    };

    pb.add_circle(side * 0.5, side * 0.5, side * 0.5 * scale, 36);
    pb.fill_into(dl, bg_col);

    pb.reset();
    pb.add_circle(cx - side * 0.16 * z, cy - side * 0.18 * z, side * 0.34 * z, 28);
    pb.fill_into(dl, accent_col.opacity(0.18));

    pb.reset();
    pb.add_circle(cx, cy + side * 0.44 * z, side * 0.36 * z, 32);
    pb.fill_into(dl, coat_col);

    pb.reset();
    pb.move_to(kui_ui::point(cx - side * 0.09 * z, cy + side * 0.14 * z));
    pb.line_to(kui_ui::point(cx, cy + side * 0.25 * z));
    pb.line_to(kui_ui::point(cx + side * 0.09 * z, cy + side * 0.14 * z));
    pb.close();
    pb.fill_into(dl, accent_col);

    pb.reset();
    pb.add_rect(cx - side * 0.065 * z, cy + side * 0.06 * z, side * 0.13 * z, side * 0.12 * z);
    pb.fill_into(dl, skin_col);

    pb.reset();
    pb.add_circle(cx, cy - side * 0.10 * z, side * 0.195 * z, 28);
    pb.fill_into(dl, hair_col);

    pb.reset();
    pb.add_circle(cx, cy - side * 0.06 * z, side * 0.165 * z, 28);
    pb.fill_into(dl, skin_col);

    pb.reset();
    pb.add_arc(cx, cy - side * 0.11 * z, side * 0.175 * z, -PI * 0.95, -PI * 0.08, 18);
    pb.close();
    pb.fill_into(dl, hair_col);

    pb.reset();
    pb.add_circle(cx - side * 0.055 * z, cy - side * 0.07 * z, max(1.1, side * 0.015 * z), 10);
    pb.fill_into(dl, hair_col);
    pb.reset();
    pb.add_circle(cx + side * 0.055 * z, cy - side * 0.07 * z, max(1.1, side * 0.015 * z), 10);
    pb.fill_into(dl, hair_col);

    kui_ui::canvas_el(ui, side, side, dl.vertices)
}

fn avatar_progress_ring(ui: kui_ui::Ui&, side: f32, progress: f32, ink: kgpui::Hsla) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let cx = side * 0.5;
    let cy = side * 0.5;
    let rad = side * 0.5 - 2.0;
    let p = kui_ui::clamp01(progress);
    if p > 0.005 {
        let a0 = -PI * 0.5;
        pb.add_arc(cx, cy, rad, a0, a0 + p * TAU, 64);
        pb.stroke_into(dl, 2.0, ink, true);
    }
    kui_ui::canvas_el(ui, side, side, dl.vertices)
}

fn render(av: AvatarUpload&, ui: kui_ui::Ui&) -> kui_ui::El, AvatarEvent {
    let p = kui::paint_get();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash(av.id_str);
    let pid = photo_id(av.id_str);
    let rep_id = replace_id(av.id_str);
    let rem_id = remove_id(av.id_str);
    let out_id = zoom_out_id(av.id_str);
    let in_id = zoom_in_id(av.id_str);
    let sv_id = save_id(av.id_str);
    let cn_id = cancel_id(av.id_str);

    // Fix zero-defaulted slide if constructed via struct literal
    if av.size_slide.to < 1.0 {
        av.size_slide.reset(88.0);
    }

    var ev = AvatarEvent {};

    // Interactive handlers
    if !av.uploading {
        if !av.has_draft {
            if ui.was_clicked(rem_id) && av.has_current {
                av.has_current = false;
                av.error_code = 0;
                av.error_msg.resize(0);
                ev = AvatarEvent { kind: AvatarEventKind.Removed, ticket: av.ticket, crop: AvatarCrop {} };
            }
        } else {
            if ui.was_clicked(out_id) { av.zoom_draft(-0.2); }
            if ui.was_clicked(in_id) { av.zoom_draft(0.2); }
            if ui.was_clicked(sv_id) {
                av.ticket += 1;
                av.error_code = 0;
                av.error_msg.resize(0);
                av.uploading = true;
                av.progress_slide.reset(0.0);
                ev = AvatarEvent { kind: AvatarEventKind.Upload, ticket: av.ticket, crop: av.draft.crop };
                ui.request_animation_frame();
            }
            if ui.was_clicked(cn_id) {
                av.has_draft = false;
                av.error_code = 0;
                av.error_msg.resize(0);
            }
            // Drag pan divided by measured avatar bounds width
            if ui.is_pressed(pid) && ui.mouse_down_left {
                let pb = ui.bounds_of(pid);
                let bw = max(1.0, if pb.size.width > 1.0 { pb.size.width } else { 184.0 });
                if !av.drag_active {
                    av.drag_active = true;
                    av.drag_origin_x = ui.mouse_pos.x;
                    av.drag_origin_y = ui.mouse_pos.y;
                    av.drag_crop_x = av.draft.crop.x;
                    av.drag_crop_y = av.draft.crop.y;
                } else {
                    let lim = (av.draft.crop.zoom - 1.0) * 0.5;
                    av.draft.crop.x = clamp(av.drag_crop_x + (ui.mouse_pos.x - av.drag_origin_x) / bw, -lim, lim);
                    av.draft.crop.y = clamp(av.drag_crop_y + (ui.mouse_pos.y - av.drag_origin_y) / bw, -lim, lim);
                }
            } else {
                av.drag_active = false;
            }
        }
    }

    let target_side: f32 = if av.has_draft && !av.uploading { 184.0 } else { 88.0 };
    av.size_slide.duration(target_side, 0.40, rm);
    let side_v, side_anim = av.size_slide.value(rm);
    if side_anim { ui.request_animation_frame(); }
    let side = clamp(side_v, 88.0, 184.0);

    av.inset_slide.duration(if av.uploading { 1.0 } else { 0.0 }, 0.26, rm);
    let inset_v, inset_anim = av.inset_slide.value(rm);
    if inset_anim { ui.request_animation_frame(); }
    let inset = kui_ui::clamp01(inset_v);

    let prog_v, prog_anim = av.progress_slide.value(rm);
    if prog_anim { ui.request_animation_frame(); }
    let progress = kui_ui::clamp01(prog_v);

    let saved_t, saved_active = av.saved_clock.time(0.48, rm);
    if saved_active { ui.request_animation_frame(); }
    let saved = kui_ui::standard_ease(saved_t / 0.48);

    var inner = kui_ui::div(ui)
        .size(side)
        .relative()
        .rounded_full()
        .overflow_hidden()
        .bg(p.hover)
        .flex_row()
        .items_center()
        .justify_center();

    if av.has_draft {
        inner = inner.child(render_studio_portrait(ui, av.draft.preset_id, side, av.draft.crop, inset));
    } else if av.has_current {
        inner = inner.child(render_studio_portrait(ui, av.current.preset_id, side, av.current.crop, inset));
    } else {
        inner = inner.child(kui_ui::text_el(ui, extract_initials(av.name)).text_size(14.0).text_color(p.ink));
    }

    if av.uploading || inset > 0.0 {
        inner = inner.child(
            kui_ui::div(ui)
                .absolute()
                .inset_0()
                .rounded_full()
                .bg(kgpui::black().opacity(0.38 * inset))
                .child(avatar_progress_ring(ui, side, progress, p.bright.opacity(inset)))
        );
    }

    var photo_wrap = kui_ui::div(ui)
        .id_u64(pid)
        .role(kgpui::Role.Button)
        .aria_label(kui::tr(ui, "Change profile photo", "更换头像"))
        .tab_index(0)
        .relative()
        .flex_none()
        .rounded_full()
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(inner);
    if saved < 1.0 {
        photo_wrap = photo_wrap.child(
            kui_ui::div(ui)
                .absolute()
                .left(-side * 0.06 * saved)
                .top(-side * 0.06 * saved)
                .size(side * (1.0 + 0.12 * saved))
                .rounded_full()
                .border_2()
                .border_color(p.success.opacity(1.0 - saved))
        );
    }

    var details = kui::form_col(ui, 8.0)
        .flex_1()
        .min_w(160.0)
        .child(kui_ui::text_el(ui, kui::tr(ui, "Profile photo", "个人头像")).text_size(14.0).line_height(20.0).text_color(p.ink))
        .child(kui::form_hint(ui, kui::tr(ui, "PNG, JPG or WebP, up to 5 MB", "PNG、JPG 或 WebP，最大 5 MB")));

    if !av.has_draft {
        let rep_lbl = if av.has_current {
            kui::tr(ui, "Replace photo", "更换照片")
        } else {
            kui::tr(ui, "Choose photo", "选择照片")
        };
        var actions = kui::form_row(ui, 8.0)
            .flex_wrap()
            .child(
                kui::form_button(ui, rep_id, rep_lbl)
                    .border_1()
                    .border_color(p.line)
            );
        if av.has_current {
            actions = actions.child(kui::form_button(ui, rem_id, kui::tr(ui, "Remove", "移除")));
        }
        details = details.child(actions);
    } else if av.uploading {
        let pct = (progress * 100.0) as i64;
        details = details.child(kui::form_hint(ui, str(kui::tr(ui, "Uploading", "上传中"), " ", pct, "%")));
    } else {
        let save_lbl = if av.error_code == 0 { kui::tr(ui, "Save", "保存") } else { kui::tr(ui, "Retry", "重试") };
        details = details.child(
            kui::form_row(ui, 8.0)
                .flex_wrap()
                .child(kui::form_glyph(ui, out_id, kui::tr(ui, "Zoom out", "缩小"), kui::Glyph.Minus))
                .child(kui::form_glyph(ui, in_id, kui::tr(ui, "Zoom in", "放大"), kui::Glyph.Plus))
                .child(kui::form_button(ui, sv_id, save_lbl))
                .child(kui::form_button(ui, cn_id, kui::tr(ui, "Cancel", "取消")))
        );
    }

    var sec = kui::form_section(ui, 470.0)
        .w_full()
        .max_w(470.0)
        .id_u64(base)
        .child(
            kui::form_row(ui, 8.0)
                .w_full()
                .flex_wrap()
                .child(photo_wrap)
                .child(details)
        );

    if av.error_code != 0 {
        let err_txt: const u8[:] = if av.error_code == 1 {
            kui::tr(ui, "Image must be smaller than 5 MB", "图片不能超过 5 MB")
        } else if av.error_code == 2 {
            kui::tr(ui, "Choose a PNG, JPG or WebP image", "请选择 PNG、JPG 或 WebP 图片")
        } else if av.error_msg.len > 0 {
            av.error_msg
        } else {
            kui::tr(ui, "Connection lost", "连接中断")
        };
        sec = sec.child(
            kui::form_row(ui, 8.0)
                .child(kui::glyph_icon(ui, kui::Glyph.Alert, 14.0, p.danger))
                .child(kui::form_hint(ui, err_txt).text_color(p.danger))
        );
    }

    av.last_event = ev;
    return sec, ev;
}

struct DemoAvatarSlot {
    av: AvatarUpload = AvatarUpload { id_str: "avatar-upload", .. },
    fail_next: bool = false,
    upload_ticket: i64 = 0,
    upload_started_at: f64 = -1.0,
}

var preview_states: DemoAvatarSlot[24] = [DemoAvatarSlot {}; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = clamp(ui.preview_slot, 0, 23);
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();
    let ds .= preview_states[slot];

    var dk: u8[..48] = [];
    format(dk, "demo:avatar_upload:s", slot);
    if kui_ui::begin_demo(ui, dk, true) {
        ds.av = new("avatar-upload", "Jordan Reyes");
        ds.av.set_photo(0, "studio-1.png", 48000);
        ds.fail_next = false;
        ds.upload_ticket = 0;
        ds.upload_started_at = -1.0;
    }

    let p = kui::paint_get();
    let r = kui::surface_radius();

    // Advance demo-only simulated upload (5 * 145ms = 0.725s)
    if ds.av.uploading && ds.upload_ticket == ds.av.ticket && ds.upload_started_at >= 0.0 {
        let frac = if rm { 1.0 } else { kui_ui::clamp01(((now - ds.upload_started_at) / 0.725) as f32) };
        ds.av.report(ds.upload_ticket, frac, rm);
        if frac >= 1.0 {
            let should_fail = ds.fail_next;
            ds.fail_next = false;
            ds.upload_started_at = -1.0;
            ds.av.finish(ds.upload_ticket, !should_fail, kui::tr(ui, "Connection lost", "连接中断"), rm);
        } else {
            ui.request_animation_frame();
        }
    }

    // Demo-only click on photo/replace cycles sample photos
    if !ds.av.uploading && !ds.av.has_draft {
        if ui.was_clicked(photo_id(ds.av.id_str)) || ui.was_clicked(replace_id(ds.av.id_str)) {
            let next_p = if ds.av.has_current { (ds.av.current.preset_id + 1) % 3 } else { 0 };
            ds.av.select_sample(next_p, 48000, true);
        }
    }

    var si: i64 = 0;
    while si < 3 {
        let sid = kui_ui::eid_index(kui_ui::eid_hash("av-sample-photo"), si);
        if ui.was_clicked(sid) { ds.av.select_sample(si, 48000, true); }
        si += 1;
    }
    let big_id = kui_ui::eid_hash("av-12mb");
    let pdf_id = kui_ui::eid_hash("av-pdf");
    let fail_id = kui_ui::eid_hash("av-fail-next");
    if ui.was_clicked(big_id) { ds.av.select_sample(0, 12000000, true); }
    if ui.was_clicked(pdf_id) { ds.av.select_sample(0, 8, false); }
    if ui.was_clicked(fail_id) { ds.fail_next = !ds.fail_next; }

    let widget, ev = ds.av.render(ui);
    if ev.kind == AvatarEventKind.Upload {
        ds.upload_ticket = ev.ticket;
        ds.upload_started_at = now;
        ui.request_animation_frame();
    }

    var sample_bar = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(5.0);
    var pi: i64 = 0;
    while pi < 3 {
        let sid = kui_ui::eid_index(kui_ui::eid_hash("av-sample-photo"), pi);
        let aria = str(kui::tr(ui, "Photo", "照片"), " ", pi + 1);
        sample_bar = sample_bar.child(
            kui_ui::div(ui)
                .id_u64(sid)
                .role(kgpui::Role.Button)
                .aria_label(aria)
                .tab_index(0)
                .flex_none()
                .size(30.0)
                .rounded_full()
                .overflow_hidden()
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(render_studio_portrait(ui, pi, 30.0, AvatarCrop {}, 0.0))
        );
        pi += 1;
    }
    sample_bar = sample_bar
        .child(kui::form_button(ui, big_id, kui::tr(ui, "12 MB photo", "12 MB 照片")))
        .child(kui::form_button(ui, pdf_id, kui::tr(ui, "PDF file", "PDF 文件")))
        .child(
            kui::form_button(ui, fail_id, kui::tr(ui, "Fail next upload", "下次上传失败"))
                .when(ds.fail_next) { it.bg(p.hover) }
        );

    let card = kui_ui::div(ui)
        .w_full()
        .max_w(500.0)
        .p(16.0)
        .gap(10.0)
        .rounded(r)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .child(kui_ui::text_el(ui, kui::tr(ui, "Profile", "个人资料")).text_size(18.0).font_semibold().text_color(p.ink))
        .child(kui::form_hint(ui, kui::tr(ui, "Click or drop a photo on the avatar. Uploads are simulated.", "点击头像或拖入图片。此示例模拟上传。")))
        .child(widget)
        .child(kui::form_hint(ui, kui::tr(ui, "Sample photos and failure cases", "样例照片和错误示例")))
        .child(sample_bar);

    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .justify_center()
        .child(card)
}
