// ImageReveal — Single-image progressive diffusion reveal component + 2x2 story with Queued/Live/Done/Error modes.
// Source-to-source pure-K port of KUI `components/image_reveal.rs` and `extra_story/image_reveal.rs`.

namespace kui_image_reveal;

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

let STEPS: i64 = 30;
let LEAD_IN_SECS: f32 = 0.40;
let STEP_SECS: f32 = 0.153;
let TOTAL_SECS: f32 = 4.99;

enum RevealStatus {
    Queued,
    Generating,
    Done,
    Error,
}

enum ImageRevealEvent {
    None,
    Retry,
}

enum Mode {
    Live,
    Queued,
    Done,
    Error,
}

struct State {
    id_str: const u8[:],
    mode: Mode = Mode.Live,
}

fn new(id: const u8[:] = "kui-image-reveal") -> State {
    State {
        id_str: id,
        mode: Mode.Live,
    }
}

fn accepts_update(current_run: u64, status: RevealStatus, incoming_run: u64) -> bool {
    (status == RevealStatus.Queued || status == RevealStatus.Generating) && current_run == incoming_run
}

struct ImageReveal {
    id_str: const u8[:] = "image-reveal",
    label: u8[..64] = [],
    aspect: f32 = 1.0,
    has_steps: bool = false,
    steps: i64 = 30,
    run: u64 = 0,
    status: RevealStatus = RevealStatus.Queued,
    has_source: bool = false,
    scene_idx: i64 = 0,
    error_msg: u8[..96] = [],
    progress_val: f32 = 0.0,
    progress_slide: kui_ui::Slide = kui_ui::Slide {},
    visible: bool = true,
    last_event: ImageRevealEvent = ImageRevealEvent.None,
}

fn set_u8_64(dst: u8[..64]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 64);
    while i < n { dst.push(s[i]); i += 1; }
}

fn set_u8_96(dst: u8[..96]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 96);
    while i < n { dst.push(s[i]); i += 1; }
}

fn reveal_new(label: const u8[:], aspect: f32 = 1.0) -> ImageReveal {
    var ir = ImageReveal {
        id_str: "image-reveal",
        aspect: if is_finite(aspect) { kui_ui::clampf(aspect, 0.2, 5.0) } else { 1.0 },
        has_steps: false,
        steps: 30,
        run: 0,
        status: RevealStatus.Queued,
        has_source: false,
        scene_idx: 0,
        progress_val: 0.0,
        progress_slide: kui_ui::slide_new(0.0),
        visible: true,
        last_event: ImageRevealEvent.None,
        ..
    };
    set_u8_64(ir.label, label);
    ir
}

fn with_id(ir: ImageReveal, id: const u8[:]) -> ImageReveal {
    ImageReveal { id_str: id, ..ir }
}

fn with_steps(ir: ImageReveal, steps: i64) -> ImageReveal {
    ImageReveal { has_steps: true, steps: max(1, steps), ..ir }
}

fn reveal_status(ir: const ImageReveal&) -> RevealStatus {
    ir.status
}

fn begin(ir: ImageReveal&, run: u64) {
    ir.run = run;
    ir.status = RevealStatus.Queued;
    ir.has_source = false;
    ir.error_msg.resize(0);
    ir.progress_val = 0.0;
    ir.progress_slide.reset(0.0);
}

fn set_preview(ir: ImageReveal&, run: u64, scene_idx: i64) -> bool {
    if !accepts_update(ir.run, ir.status, run) { return false; }
    ir.has_source = true;
    ir.scene_idx = scene_idx;
    if ir.status == RevealStatus.Queued {
        ir.status = RevealStatus.Generating;
    }
    true
}

fn set_progress(ir: ImageReveal&, run: u64, progress: f32, rm: bool) -> bool {
    if !accepts_update(ir.run, ir.status, run) { return false; }
    let p = kui_ui::clamp01(progress);
    ir.status = RevealStatus.Generating;
    ir.progress_val = p;
    ir.progress_slide.duration(p, 0.16, rm);
    true
}

fn finish(ir: ImageReveal&, run: u64, scene_idx: i64, rm: bool) -> bool {
    if !accepts_update(ir.run, ir.status, run) { return false; }
    ir.has_source = true;
    ir.scene_idx = scene_idx;
    ir.status = RevealStatus.Done;
    ir.progress_val = 1.0;
    ir.progress_slide.duration(1.0, 0.16, rm);
    true
}

fn fail(ir: ImageReveal&, run: u64, message: const u8[:]) -> bool {
    if !accepts_update(ir.run, ir.status, run) { return false; }
    ir.status = RevealStatus.Error;
    set_u8_96(ir.error_msg, message);
    true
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

fn tile_name(ui: const kui_ui::Ui&, idx: i64) -> const u8[:] {
    if idx == 0 { return kui::tr(ui, "A quiet room", "安静的房间"); }
    if idx == 1 { return kui::tr(ui, "A family drawing room", "家庭起居室"); }
    if idx == 2 { return kui::tr(ui, "The Pantheon in Rome", "罗马万神庙"); }
    kui::tr(ui, "The interior of a church", "教堂内部")
}

fn mode_label(ui: const kui_ui::Ui&, idx: i64) -> const u8[:] {
    if idx == 0 { return kui::tr(ui, "Live", "实时"); }
    if idx == 1 { return kui::tr(ui, "Queued", "排队中"); }
    if idx == 2 { return kui::tr(ui, "Done", "已完成"); }
    kui::tr(ui, "Error", "失败")
}

fn paint_interior_scene(dl: kui_ui::DrawList&, pb: kui_ui::PathBuilder&, tile: i64, w: f32, h: f32, alpha: f32) {
    let a = kui_ui::clamp01(alpha);
    if a <= 0.001 { return; }
    let idx = tile % 4;
    if idx == 0 {
        fill_r(dl, pb, 0.0, 0.0, w, h * 0.72, kui_ui::rgb(0xdfd5c6).opacity(a));
        fill_r(dl, pb, 0.0, h * 0.72, w, h * 0.28, kui_ui::rgb(0xa48563).opacity(a));
        let wx = w * 0.56;
        let wy = h * 0.16;
        let ww = w * 0.28;
        let wh = h * 0.46;
        fill_rr(dl, pb, wx, wy, ww, wh, ww * 0.48, kui_ui::rgb(0xfbf1de).opacity(a));
        fill_r(dl, pb, wx, wy + wh * 0.45, ww, wh * 0.55, kui_ui::rgb(0xfbf1de).opacity(a));
        fill_r(dl, pb, wx + ww * 0.5 - 1.5, wy, 3.0, wh, kui_ui::rgb(0xcabaa5).opacity(a));
        fill_r(dl, pb, wx, wy + wh * 0.55, ww, 3.0, kui_ui::rgb(0xcabaa5).opacity(a));
        pb.reset();
        pb.move_to(kgpui::Point { x: wx, y: wy + wh });
        pb.line_to(kgpui::Point { x: wx + ww, y: wy + wh });
        pb.line_to(kgpui::Point { x: w * 0.44, y: h });
        pb.line_to(kgpui::Point { x: w * 0.10, y: h });
        pb.close();
        pb.fill_into(dl, kui_ui::rgb(0xfff4d6).opacity(0.27 * a));
        fill_rr(dl, pb, w * 0.14, h * 0.64, w * 0.46, h * 0.06, 2.0, kui_ui::rgb(0x7c593c).opacity(a));
        fill_r(dl, pb, w * 0.18, h * 0.70, 5.0, h * 0.12, kui_ui::rgb(0x5c402a).opacity(a));
        fill_r(dl, pb, w * 0.52, h * 0.70, 5.0, h * 0.12, kui_ui::rgb(0x5c402a).opacity(a));
        fill_rr(dl, pb, w * 0.22, h * 0.52, w * 0.09, h * 0.12, 8.0, kui_ui::rgb(0xc8beae).opacity(a));
    } else if idx == 1 {
        fill_r(dl, pb, 0.0, 0.0, w, h * 0.70, kui_ui::rgb(0x576359).opacity(a));
        fill_r(dl, pb, 0.0, h * 0.70, w, h * 0.30, kui_ui::rgb(0x7e5a3c).opacity(a));
        let fx = w * 0.30;
        let fw = w * 0.40;
        fill_rr(dl, pb, fx, h * 0.44, fw, h * 0.26, 2.0, kui_ui::rgb(0xe3dad0).opacity(a));
        fill_rr(dl, pb, fx + fw * 0.20, h * 0.52, fw * 0.60, h * 0.18, 4.0, kui_ui::rgb(0x282320).opacity(a));
        fill_rr(dl, pb, fx + fw * 0.38, h * 0.61, fw * 0.24, h * 0.08, 6.0, kui_ui::rgb(0xe88d42).opacity(a));
        fill_rr(dl, pb, fx + fw * 0.18, h * 0.12, fw * 0.64, h * 0.30, fw * 0.30, kui_ui::rgb(0xc8a462).opacity(a));
        fill_rr(dl, pb, fx + fw * 0.22, h * 0.15, fw * 0.56, h * 0.26, fw * 0.26, kui_ui::rgb(0xcfd4cf).opacity(a));
        fill_rr(dl, pb, w * 0.14, h * 0.76, w * 0.72, h * 0.18, 4.0, kui_ui::rgb(0x9b4f3d).opacity(a));
        fill_rr(dl, pb, w * 0.07, h * 0.54, w * 0.20, h * 0.22, 8.0, kui_ui::rgb(0xc69664).opacity(a));
        fill_rr(dl, pb, w * 0.73, h * 0.54, w * 0.20, h * 0.22, 8.0, kui_ui::rgb(0xc69664).opacity(a));
    } else if idx == 2 {
        fill_r(dl, pb, 0.0, 0.0, w, h, kui_ui::rgb(0x3a322b).opacity(a));
        fill_rr(dl, pb, -w * 0.10, -h * 0.18, w * 1.20, h * 0.76, w * 0.55, kui_ui::rgb(0x5b4d3f).opacity(a));
        fill_rr(dl, pb, w * 0.04, -h * 0.06, w * 0.92, h * 0.56, w * 0.44, kui_ui::rgb(0x705f4f).opacity(a));
        fill_rr(dl, pb, w * 0.38, h * 0.06, w * 0.24, h * 0.10, w * 0.05, kui_ui::rgb(0xf8ecd2).opacity(a));
        pb.reset();
        pb.move_to(kgpui::Point { x: w * 0.39, y: h * 0.14 });
        pb.line_to(kgpui::Point { x: w * 0.61, y: h * 0.14 });
        pb.line_to(kgpui::Point { x: w * 0.88, y: h * 0.86 });
        pb.line_to(kgpui::Point { x: w * 0.54, y: h * 0.86 });
        pb.close();
        pb.fill_into(dl, kui_ui::rgb(0xffe9bc).opacity(0.26 * a));
        fill_r(dl, pb, 0.0, h * 0.74, w, h * 0.26, kui_ui::rgb(0xc5b299).opacity(a));
        var ci: i64 = 0;
        while ci < 5 {
            let cx = w * (0.10 + ci * 0.19);
            fill_r(dl, pb, cx, h * 0.46, w * 0.06, h * 0.29, kui_ui::rgb(0xb89f82).opacity(a));
            ci += 1;
        }
    } else {
        fill_r(dl, pb, 0.0, 0.0, w, h, kui_ui::rgb(0x2c2b30).opacity(a));
        fill_r(dl, pb, w * 0.16, h * 0.08, w * 0.68, h * 0.68, kui_ui::rgb(0x47454c).opacity(a));
        fill_rr(dl, pb, w * 0.37, h * 0.16, w * 0.26, h * 0.26, w * 0.13, kui_ui::rgb(0xd8a86a).opacity(a));
        fill_rr(dl, pb, w * 0.41, h * 0.20, w * 0.18, h * 0.18, w * 0.09, kui_ui::rgb(0x7099c4).opacity(a));
        fill_rr(dl, pb, w * 0.46, h * 0.25, w * 0.08, h * 0.08, w * 0.04, kui_ui::rgb(0xf8e1a6).opacity(a));
        fill_rr(dl, pb, w * 0.35, h * 0.46, w * 0.10, h * 0.24, w * 0.05, kui_ui::rgb(0xc6985e).opacity(a));
        fill_rr(dl, pb, w * 0.55, h * 0.46, w * 0.10, h * 0.24, w * 0.05, kui_ui::rgb(0xc6985e).opacity(a));
        fill_r(dl, pb, 0.0, h * 0.74, w, h * 0.26, kui_ui::rgb(0x888178).opacity(a));
        fill_r(dl, pb, w * 0.08, h * 0.77, w * 0.32, h * 0.05, kui_ui::rgb(0x463428).opacity(a));
        fill_r(dl, pb, w * 0.60, h * 0.77, w * 0.32, h * 0.05, kui_ui::rgb(0x463428).opacity(a));
        fill_r(dl, pb, w * 0.06, h * 0.86, w * 0.35, h * 0.06, kui_ui::rgb(0x3a2a20).opacity(a));
        fill_r(dl, pb, w * 0.59, h * 0.86, w * 0.35, h * 0.06, kui_ui::rgb(0x3a2a20).opacity(a));
    }
}

fn render_noise_canvas(ui: kui_ui::Ui&, w: f32, h: f32, progress: f32) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let hues: u32[5] = [0x7b8fa5, 0xc4a387, 0x7c8c78, 0x4d5968, 0xb2a9ae];
    let edge = h * progress;
    let cell = max(7.0, w / 32.0);
    var y: f32 = 0.0;
    var row: u32 = 0;
    while y < h {
        let reveal = kui_ui::clamp01((y - edge) / 20.0 + 0.3);
        if reveal > 0.0 {
            var x: f32 = 0.0;
            var col: u32 = 0;
            while x < w {
                let h0: u32 = col * 1511307 + row * 979733;
                let rot: u32 = (h0 << 11) | (h0 >> 21);
                let h1: u32 = (h0 ^ rot) * 2654435761;
                let sample = ((h1 & 255) as f32) / 255.0;
                let shade = hues[((h1 >> 8) % 5) as i64];
                let col_c = kui_ui::rgb(shade).opacity(reveal * (1.0 - progress) * (0.18 + sample * 0.54));
                fill_r(dl, pb, x, y, cell + 0.4, cell + 0.4, col_c);
                x += cell;
                col += 1;
            }
        }
        y += cell;
        row += 1;
    }
    kui_ui::canvas_el(ui, w, h, dl.vertices)
}

fn render_progress_ring(ui: kui_ui::Ui&, progress: f32, p: kui::Paint) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let pi: f32 = 3.14159265;
    // Track ring: r=5.5, 1.5px stroke, p.ink@0.16
    pb.add_circle(7.0, 7.0, 5.5, 24);
    pb.stroke_into(dl, 1.5, p.ink.opacity(0.16), true);
    if progress > 0.001 {
        pb.reset();
        pb.add_arc(7.0, 7.0, 5.5, -pi * 0.5, -pi * 0.5 + kui_ui::clamp01(progress) * pi * 2.0, 24);
        pb.stroke_into(dl, 1.5, p.ink, true);
    }
    kui_ui::canvas_el(ui, 14.0, 14.0, dl.vertices)
}

// Single-image reusable ImageReveal renderer matching `components/image_reveal.rs`!
fn render_reveal(ir: ImageReveal&, ui: kui_ui::Ui&, w_px: f32) -> kui_ui::El {
    let p = kui::paint_get();
    let radius = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    ir.last_event = ImageRevealEvent.None;

    let root_eid = kui_ui::eid_hash(ir.id_str);
    let retry_eid = kui_ui::eid_child(root_eid, "reveal-retry");
    if ir.status == RevealStatus.Error && ui.was_clicked(retry_eid) {
        ir.last_event = ImageRevealEvent.Retry;
    }

    let raw_p, p_anim = ir.progress_slide.value(rm);
    if p_anim && ir.visible {
        ui.request_animation_frame();
    }
    let progress = if rm { ir.progress_val } else { kui_ui::clamp01(raw_p) };

    let name = match ir.status {
        Queued => kui::tr(ui, "Queued", "排队中"),
        Generating => kui::tr(ui, "Generating image", "正在生成图片"),
        Done => kui::tr(ui, "Image ready", "图片已生成"),
        Error => kui::tr(ui, "Generation failed", "生成失败"),
    };

    let width = kui_ui::clampf(w_px, 80.0, 560.0);
    let height = kui_ui::clampf(width / max(0.2, ir.aspect), 80.0, 600.0);

    var visual = kui_ui::div(ui)
        .id_u64(kui_ui::eid_child(root_eid, "reveal-image"))
        .role(kgpui::Role.Image)
        .aria_label(str(name, " · ", ir.label))
        .absolute()
        .inset_0()
        .overflow_hidden();

    if ir.has_source {
        if progress >= 0.999 {
            var dl = kui_ui::DrawList { .. };
            var pb = kui_ui::PathBuilder { .. };
            paint_interior_scene(dl, pb, ir.scene_idx, width, height, 1.0);
            visual = visual.child(kui_ui::canvas_el(ui, width, height, dl.vertices));
        } else {
            // 0.35 base opacity + 5 feathered horizontal reveal bands (sharp@1.0 + 4x feather/4 at 0.86, 0.64, 0.40, 0.16)
            var base_dl = kui_ui::DrawList { .. };
            var base_pb = kui_ui::PathBuilder { .. };
            paint_interior_scene(base_dl, base_pb, ir.scene_idx, width, height, 0.35);
            visual = visual.child(kui_ui::canvas_el(ui, width, height, base_dl.vertices));

            let front = height * progress;
            let feather = min(18.0, front);
            let sharp = front - feather;
            let band_tops: f32[5] = [0.0, sharp, sharp + feather * 0.25, sharp + feather * 0.50, sharp + feather * 0.75];
            let band_hs: f32[5] = [sharp, feather * 0.25, feather * 0.25, feather * 0.25, feather * 0.25];
            let band_ops: f32[5] = [1.0, 0.86, 0.64, 0.40, 0.16];
            var bi: i64 = 0;
            while bi < 5 {
                if band_hs[bi] > 0.1 {
                    var bdl = kui_ui::DrawList { .. };
                    var bpb = kui_ui::PathBuilder { .. };
                    paint_interior_scene(bdl, bpb, ir.scene_idx, width, height, band_ops[bi]);
                    visual = visual.child(
                        kui_ui::div(ui)
                            .absolute()
                            .top(band_tops[bi])
                            .left(0.0)
                            .w(width)
                            .h(band_hs[bi])
                            .overflow_hidden()
                            .child(
                                kui_ui::div(ui)
                                    .absolute()
                                    .top(-band_tops[bi])
                                    .left(0.0)
                                    .w(width)
                                    .h(height)
                                    .child(kui_ui::canvas_el(ui, width, height, bdl.vertices))
                            )
                    );
                }
                bi += 1;
            }
        }
    }

    // Deterministic noise canvas ONLY when Generating && progress < 0.9
    if ir.status == RevealStatus.Generating && progress < 0.9 {
        visual = visual.child(
            kui_ui::div(ui)
                .absolute()
                .inset_0()
                .child(render_noise_canvas(ui, width, height, progress))
        );
    }

    var frame = kui_ui::div(ui)
        .id_u64(root_eid)
        .role(kgpui::Role.Group)
        .aria_label(ir.label)
        .relative()
        .w(width)
        .h(height)
        .max_w(560.0)
        .min_h(80.0)
        .max_h(600.0)
        .rounded(radius)
        .overflow_hidden()
        .bg(p.tray)
        .child(visual);

    if ir.status == RevealStatus.Error {
        let retry_lbl = kui::tr(ui, "Retry", "重试");
        let err_txt = if ir.error_msg.len > 0 { ir.error_msg } else { kui::tr(ui, "Sample failed", "样例生成失败") };
        frame = frame.child(
            kui_ui::div(ui)
                .absolute()
                .inset_0()
                .rounded(radius)
                .bg(p.panel.opacity(0.85))
                .flex_col()
                .items_center()
                .justify_center()
                .gap(12.0)
                .p(12.0)
                .child(
                    kui_ui::text_el(ui, err_txt)
                        .id("reveal-error")
                        .role(kgpui::Role.Alert)
                        .text_size(13.0)
                        .text_color(p.danger)
                )
                .child(
                    kui::face(ui, "reveal-retry", retry_lbl, 32.0, 8.0, kui::Tone.Surface)
                        .id_u64(retry_eid)
                        .px_pad(8.0)
                        .border_1()
                        .border_color(p.line)
                        .text(retry_lbl)
                )
        );
    } else {
        var pill_txt: u8[>..] = [];
        if ir.status == RevealStatus.Generating {
            if ir.has_steps {
                let count = floor(progress * ir.steps + 0.5) as i64;
                if width < 300.0 {
                    format(pill_txt, count, " / ", ir.steps);
                } else {
                    format(pill_txt, name, " · ", count, " / ", ir.steps);
                }
            } else {
                let pct = floor(progress * 100.0 + 0.5) as i64;
                format(pill_txt, name, " · ", pct, "%");
            }
        } else {
            pill_txt.append(name);
        }

        frame = frame.child(
            kui_ui::div(ui)
                .absolute()
                .bottom(12.0)
                .left(12.0)
                .h(28.0)
                .pl(7.0)
                .pr(11.2)
                .gap(8.0)
                .rounded_full()
                .border_1()
                .border_color(p.ink.opacity(0.08))
                .bg(p.panel.opacity(0.72))
                .flex_row()
                .items_center()
                .child(render_progress_ring(ui, progress, p))
                .child(
                    kui_ui::text_el(ui, pill_txt)
                        .text_size(13.0)
                        .text_color(p.ink)
                        .whitespace_nowrap()
                )
        );
    }
    frame
}

struct DemoSlot {
    inited: bool = false,
    mode_idx: i64 = 0,
    run_serial: u64 = 1,
    start_secs: f64 = 0.0,
    tile2_retrying: bool = false,
    tile2_start: f64 = 0.0,
    tiles: ImageReveal[4] = [ImageReveal {}; 4],
}

var demo_slots: DemoSlot[8] = [DemoSlot {}; 8];

fn init_demo_tiles(ds: DemoSlot&, ui: const kui_ui::Ui&, rm: bool) {
    let ids: (const u8[:])[4] = ["reveal-tile-0", "reveal-tile-1", "reveal-tile-2", "reveal-tile-3"];
    let now = kui_ui::now_secs();
    ds.inited = true;
    ds.mode_idx = 0;
    ds.run_serial += 1;
    ds.start_secs = now;
    ds.tile2_retrying = false;
    var i: i64 = 0;
    while i < 4 {
        ds.tiles[i] = reveal_new(tile_name(ui, i), 1.0).with_id(ids[i]).with_steps(STEPS);
        ds.tiles[i].begin(ds.run_serial);
        if rm {
            let _ = ds.tiles[i].finish(ds.run_serial, i, true);
        }
        i += 1;
    }
}

fn render_story(ds: DemoSlot&, ui: kui_ui::Ui&, id_str: const u8[:]) -> kui_ui::El {
    let p = kui::paint_get();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();
    let sid = kui_ui::eid_hash(id_str);
    let restart_eid = kui_ui::eid_child(sid, "restart");
    let mode_base = kui_ui::eid_child(sid, "mode");

    var clicked_mode: i64 = -1;
    var mi: i64 = 0;
    while mi < 4 {
        if ui.was_clicked(kui_ui::eid_index(mode_base, mi)) {
            clicked_mode = mi;
        }
        mi += 1;
    }
    let clicked_restart = ui.was_clicked(restart_eid);

    if clicked_restart {
        ds.mode_idx = 0;
        ds.run_serial += 1;
        ds.start_secs = now;
        ds.tile2_retrying = false;
        var i: i64 = 0;
        while i < 4 {
            ds.tiles[i].begin(ds.run_serial);
            if rm { let _ = ds.tiles[i].finish(ds.run_serial, i, true); }
            i += 1;
        }
    } else if clicked_mode >= 0 {
        ds.mode_idx = clicked_mode;
        ds.run_serial += 1;
        ds.start_secs = now;
        ds.tile2_retrying = false;
        var i: i64 = 0;
        while i < 4 {
            ds.tiles[i].begin(ds.run_serial);
            if clicked_mode == 2 {
                let _ = ds.tiles[i].finish(ds.run_serial, i, true);
            } else if clicked_mode == 3 {
                if i == 2 {
                    let _ = ds.tiles[i].set_preview(ds.run_serial, i);
                    let _ = ds.tiles[i].set_progress(ds.run_serial, 0.38, true);
                    let _ = ds.tiles[i].fail(ds.run_serial, kui::tr(ui, "Sample failed", "样例生成失败"));
                } else {
                    let _ = ds.tiles[i].finish(ds.run_serial, i, true);
                }
            } else if clicked_mode == 0 && rm {
                let _ = ds.tiles[i].finish(ds.run_serial, i, true);
            }
            i += 1;
        }
    }

    // Drive shared zero-stagger clock in Live mode (Queued 400ms -> 30 x 153ms steps -> Done)
    if ds.mode_idx == 0 && !rm {
        let elapsed = max(0.0, (now - ds.start_secs) as f32);
        if elapsed < LEAD_IN_SECS {
            ui.request_animation_frame();
        } else if elapsed >= TOTAL_SECS {
            var i: i64 = 0;
            while i < 4 {
                let _ = ds.tiles[i].finish(ds.run_serial, i, rm);
                i += 1;
            }
        } else {
            let st_f = (elapsed - LEAD_IN_SECS) / STEP_SECS;
            let step_i = kui_ui::clampf(floor(st_f) + 1.0, 1.0, STEPS);
            let prog = step_i / STEPS;
            var i: i64 = 0;
            while i < 4 {
                let _ = ds.tiles[i].set_preview(ds.run_serial, i);
                let _ = ds.tiles[i].set_progress(ds.run_serial, prog, rm);
                i += 1;
            }
            ui.request_animation_frame();
        }
    } else if ds.mode_idx == 3 && ds.tile2_retrying {
        if rm {
            let _ = ds.tiles[2].finish(ds.run_serial, 2, true);
            ds.tile2_retrying = false;
        } else {
            let elapsed = max(0.0, (now - ds.tile2_start) as f32);
            if elapsed < LEAD_IN_SECS {
                ui.request_animation_frame();
            } else if elapsed >= TOTAL_SECS {
                let _ = ds.tiles[2].finish(ds.run_serial, 2, rm);
                ds.tile2_retrying = false;
            } else {
                let st_f = (elapsed - LEAD_IN_SECS) / STEP_SECS;
                let step_i = kui_ui::clampf(floor(st_f) + 1.0, 1.0, STEPS);
                let prog = step_i / STEPS;
                let _ = ds.tiles[2].set_preview(ds.run_serial, 2);
                let _ = ds.tiles[2].set_progress(ds.run_serial, prog, rm);
                ui.request_animation_frame();
            }
        }
    }

    // Keep localized tile labels updated
    var ti: i64 = 0;
    while ti < 4 {
        set_u8_64(ds.tiles[ti].label, tile_name(ui, ti));
        ti += 1;
    }

    let container_w = kui_ui::clampf(ui.viewport_w - 32.0, 240.0, 522.0);
    let tile_size = (container_w - 8.0) * 0.5;

    var grid = kui_ui::div(ui).w(container_w).flex_col().gap(8.0);
    var row_i: i64 = 0;
    while row_i < 2 {
        var row_el = kui_ui::div(ui).w(container_w).flex_row().gap(8.0);
        var col_i: i64 = 0;
        while col_i < 2 {
            let idx = row_i * 2 + col_i;
            let el = render_reveal(ds.tiles[idx], ui, tile_size);
            if idx == 2 && ds.tiles[2].last_event == ImageRevealEvent.Retry {
                ds.run_serial += 1;
                ds.tile2_retrying = true;
                ds.tile2_start = now;
                ds.tiles[2].begin(ds.run_serial);
                if rm {
                    let _ = ds.tiles[2].finish(ds.run_serial, 2, true);
                    ds.tile2_retrying = false;
                } else {
                    ui.request_animation_frame();
                }
            }
            row_el = row_el.child(el);
            col_i += 1;
        }
        grid = grid.child(row_el);
        row_i += 1;
    }

    var controls = kui_ui::div(ui).w(container_w).flex_row().flex_wrap().gap(4.0).justify_center();
    var ci: i64 = 0;
    while ci < 4 {
        let is_act = ds.mode_idx == ci;
        let ceid = kui_ui::eid_index(mode_base, ci);
        let mlbl = mode_label(ui, ci);
        controls = controls.child(
            kui_ui::div(ui)
                .id_u64(ceid)
                .role(kgpui::Role.Button)
                .aria_label(mlbl)
                .aria_toggled(if is_act { kgpui::Toggled.True } else { kgpui::Toggled.False })
                .selected(is_act)
                .tab_index(0)
                .focus_ring(p.focus)
                .h(32.0)
                .px_pad(12.0)
                .rounded(8.0)
                .bg(if is_act { p.bright } else if ui.is_hovered(ceid) { p.hover } else { kgpui::transparent_black() })
                .flex_row()
                .items_center()
                .justify_center()
                .flex_none()
                .cursor_pointer()
                .child(kui_ui::text_el(ui, mlbl).text_size(13.0).font_medium().text_color(if is_act { p.inverse } else { p.ink }).whitespace_nowrap())
        );
        ci += 1;
    }

    let restart_lbl = kui::tr(ui, "Generate again", "重新生成");
    let header = kui_ui::div(ui)
        .w(container_w)
        .flex_row()
        .flex_wrap()
        .justify_between()
        .items_center()
        .gap(8.0)
        .child(
            kui_ui::div(ui)
                .flex_col()
                .gap(2.0)
                .child(kui_ui::text_el(ui, kui::tr(ui, "Quiet interiors", "静谧室内")).text_size(14.0).font_medium().text_color(p.ink))
                .child(
                    kui_ui::text_el(
                        ui,
                        kui::tr(ui, "30 steps · 4 images · Local simulation", "30 步 · 4 张图片 · 本地模拟"),
                    ).text_size(12.0).text_color(p.secondary)
                )
        )
        .child(
            kui_ui::div(ui)
                .id_u64(restart_eid)
                .role(kgpui::Role.Button)
                .aria_label(restart_lbl)
                .tab_index(0)
                .focus_ring(p.focus)
                .h(32.0)
                .px_pad(12.0)
                .rounded(8.0)
                .border_1()
                .border_color(p.line)
                .bg(if ui.is_hovered(restart_eid) { p.hover } else { p.panel })
                .flex_row()
                .items_center()
                .justify_center()
                .flex_none()
                .cursor_pointer()
                .child(kui_ui::text_el(ui, restart_lbl).text_size(13.0).font_medium().text_color(p.ink).whitespace_nowrap())
        );

    kui_ui::div(ui)
        .w_full()
        .min_h(540.0)
        .p(16.0)
        .bg(p.stage)
        .text_color(p.ink)
        .flex_row()
        .items_center()
        .justify_center()
        .child(
            kui_ui::div(ui)
                .w(container_w)
                .flex_col()
                .gap(12.0)
                .child(header)
                .child(grid)
                .child(controls)
        )
}

fn render(st: State&, ui: kui_ui::Ui&) -> kui_ui::El {
    let slot_idx = if ui.preview_slot >= 0 && ui.preview_slot < 8 { ui.preview_slot } else { 0 };
    let ds .= demo_slots[slot_idx];
    let rm = kui::disabled_motion() || ui.reduced_motion;
    if !ds.inited {
        init_demo_tiles(ds, ui, rm);
    }
    let out = render_story(ds, ui, st.id_str);
    if ds.mode_idx == 1 { st.mode = Mode.Queued; }
    else if ds.mode_idx == 2 { st.mode = Mode.Done; }
    else if ds.mode_idx == 3 { st.mode = Mode.Error; }
    else { st.mode = Mode.Live; }
    out
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot_idx = if ui.preview_slot >= 0 && ui.preview_slot < 8 { ui.preview_slot } else { 0 };
    let ds .= demo_slots[slot_idx];
    let rm = kui::disabled_motion() || ui.reduced_motion;
    if kui_ui::begin_demo(ui, "image-reveal", true) || !ds.inited {
        init_demo_tiles(ds, ui, rm);
    }
    render_story(ds, ui, "kui-image-reveal-demo")
}
