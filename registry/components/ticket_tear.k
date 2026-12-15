// TicketTear — Perforated paper event ticket with draggable tear seam, ragged fiber edge, fall physics, and reset.
// Source-to-source pure-K port of KUI `components/ticket_tear.rs` and `extra_story/ticket_tear.rs`.

namespace kui_ticket_tear;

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
import primitives.direct_touch;

let OVERLAP: f32 = 5.0;
let NOTCH: f32 = 9.0;
let HOLE: f32 = 1.9;
let PITCH: f32 = 10.0;
let EDGE_STEP: f32 = 1.25;
let STUB_W: f32 = 96.0;
let TICKET_H: f32 = 214.0;
let FALL_SECS: f32 = 0.52;
let REDUCED_FALL_SECS: f32 = 0.16;

struct TicketFrame {
    front: f32 = 0.0,
    bend_x: f32 = 0.0,
    bend_y: f32 = 0.0,
    travel_x: f32 = 0.0,
    travel_y: f32 = 0.0,
    angle: f32 = 0.0,
    opacity: f32 = 1.0,
    detached: bool = false,
}

fn pull_distance(dx: f32, dy: f32) -> f32 {
    (0.55 * max(0.0, dx) + 0.85 * max(0.0, dy)) / 0.7
}

fn frame_falling(elapsed: f32, release_x: f32, release_y: f32, bend_x: f32, bend_y: f32, reduced: bool) -> TicketFrame {
    let dur = if reduced { REDUCED_FALL_SECS } else { FALL_SECS };
    let prog = kui_ui::clamp01(elapsed / dur);
    let op = (1.0 - prog) * (1.0 - prog);
    var tx: f32 = 0.0;
    var ty: f32 = 0.0;
    var ang: f32 = 0.0;
    if !reduced {
        let carry = 1.0 - exp(-6.5 * elapsed);
        let rx = kui_ui::clampf(release_x, 0.0, 1000.0);
        let ry = kui_ui::clampf(release_y, 0.0, 1100.0);
        tx = (18.0 + rx * 0.073) * carry;
        ty = 620.0 * elapsed * elapsed - 27.0 * elapsed + ry * 0.039 * carry;
        ang = (0.38 + rx * 0.0002) * carry;
    }
    TicketFrame {
        front: 1.0,
        bend_x: bend_x,
        bend_y: bend_y,
        travel_x: tx,
        travel_y: ty,
        angle: ang,
        opacity: op,
        detached: true,
    }
}

fn set_u8_64(dst: u8[..64]&, s: const u8[:]) {
    dst.resize(0);
    let n = min(s.len, 64);
    var i: i64 = 0;
    while i < n { dst.push(s[i]); i += 1; }
}

fn set_u8_96(dst: u8[..96]&, s: const u8[:]) {
    dst.resize(0);
    let n = min(s.len, 96);
    var i: i64 = 0;
    while i < n { dst.push(s[i]); i += 1; }
}

// Reusable host-rendered TicketTear state.
struct TicketTear {
    id_str: u8[..64] = [],
    label: u8[..96] = [],
    stub_width: f32 = 96.0,
    has_paper: bool = false,
    paper: kgpui::Hsla = kgpui::hsla(0.0, 0.0, 0.0, 0.0),
    // Phase: 0=Attached, 1=Ripping, 2=Falling, 3=Torn
    phase: i64 = 0,
    progress: f32 = 0.0,
    rip_from: f32 = 0.0,
    rip_secs: f32 = 0.30,
    phase_start: f64 = 0.0,
    release_vx: f32 = 0.0,
    release_vy: f32 = 0.0,
    fall_bend_x: f32 = 0.0,
    fall_bend_y: f32 = 0.0,
    fall_reduced: bool = false,
    bend_x: kui_ui::Slide = kui_ui::Slide {},
    bend_y: kui_ui::Slide = kui_ui::Slide {},
    // Active pull state
    pulling: bool = false,
    pull_start_x: f32 = 0.0,
    pull_start_y: f32 = 0.0,
    pull_last_x: f32 = 0.0,
    pull_last_y: f32 = 0.0,
    pull_last_secs: f64 = 0.0,
    pull_vx: f32 = 0.0,
    pull_vy: f32 = 0.0,
    pull_initial: f32 = 0.0,
    // Event tracking
    torn_events: i64 = 0,
    just_torn: bool = false,
}

fn ticket_new(id: const u8[:] = "ticket-tear") -> TicketTear {
    var id_b: u8[..64] = [];
    set_u8_64(id_b, id);
    TicketTear {
        id_str: id_b,
        label: [],
        stub_width: STUB_W,
        has_paper: false,
        paper: kgpui::hsla(0.0, 0.0, 0.0, 0.0),
        phase: 0,
        progress: 0.0,
        rip_from: 0.0,
        rip_secs: 0.30,
        phase_start: 0.0,
        release_vx: 0.0,
        release_vy: 0.0,
        fall_bend_x: 0.0,
        fall_bend_y: 0.0,
        fall_reduced: false,
        bend_x: kui_ui::slide_new(0.0),
        bend_y: kui_ui::slide_new(0.0),
        pulling: false,
        pull_start_x: 0.0,
        pull_start_y: 0.0,
        pull_last_x: 0.0,
        pull_last_y: 0.0,
        pull_last_secs: 0.0,
        pull_vx: 0.0,
        pull_vy: 0.0,
        pull_initial: 0.0,
        torn_events: 0,
        just_torn: false,
    }
}

fn with_label(t: TicketTear, label: const u8[:]) -> TicketTear {
    var out = t;
    set_u8_96(out.label, label);
    out
}

fn with_stub_width(t: TicketTear, w: f32) -> TicketTear {
    TicketTear { stub_width: max(24.0, w), ..t }
}

fn with_paper(t: TicketTear, paper: kgpui::Hsla) -> TicketTear {
    TicketTear { has_paper: true, paper: paper, ..t }
}

fn with_default_torn(t: TicketTear, torn: bool) -> TicketTear {
    TicketTear {
        phase: if torn { 3 } else { 0 },
        progress: if torn { 1.0 } else { 0.0 },
        ..t
    }
}

fn is_torn(t: const TicketTear&) -> bool {
    t.phase == 2 || t.phase == 3
}

fn detach_ticket(t: TicketTear&, rx: f32, ry: f32, emit: bool, reduced: bool) {
    if is_torn(t) { return; }
    let bx, _ = t.bend_x.value(reduced);
    let by, _ = t.bend_y.value(reduced);
    t.phase = 2;
    t.phase_start = kui_ui::now_secs();
    t.release_vx = rx;
    t.release_vy = ry;
    t.fall_bend_x = if reduced { 0.0 } else { bx };
    t.fall_bend_y = if reduced { 0.0 } else { by };
    t.fall_reduced = reduced;
    t.progress = 1.0;
    t.pulling = false;
    if emit {
        t.torn_events += 1;
        t.just_torn = true;
    }
}

fn finish_ticket(t: TicketTear&, rx: f32, ry: f32, emit: bool, reduced: bool) {
    if t.phase != 0 { return; }
    t.pulling = false;
    if reduced || t.progress >= 1.0 {
        detach_ticket(t, rx, ry, emit, reduced);
        return;
    }
    let speed = pull_distance(rx, ry);
    let secs = kui_ui::clampf(0.30 - 0.12 * t.progress - 0.00010 * speed, 0.11, 0.30);
    t.phase = 1;
    t.phase_start = kui_ui::now_secs();
    t.rip_from = t.progress;
    t.rip_secs = secs;
    t.release_vx = rx;
    t.release_vy = ry;
    if emit {
        t.just_torn = false;
    }
}

fn set_torn(t: TicketTear&, torn: bool, reduced: bool = false) {
    if torn {
        finish_ticket(t, 0.0, 0.0, false, reduced);
    } else {
        t.pulling = false;
        t.phase = 0;
        t.progress = 0.0;
        t.bend_x.reset(0.0);
        t.bend_y.reset(0.0);
        t.just_torn = false;
    }
}

fn cancel_pull(t: TicketTear&, reduced: bool) {
    if t.pulling {
        t.pulling = false;
        t.bend_x.duration(0.0, 0.31, reduced);
        t.bend_y.duration(0.0, 0.31, reduced);
    }
}

fn start_pull(t: TicketTear&, x: f32, y: f32) {
    if t.phase != 0 || t.pulling { return; }
    t.pulling = true;
    t.pull_start_x = x;
    t.pull_start_y = y;
    t.pull_last_x = x;
    t.pull_last_y = y;
    t.pull_last_secs = kui_ui::now_secs();
    t.pull_vx = 0.0;
    t.pull_vy = 0.0;
    t.pull_initial = t.progress;
}

fn move_pull(t: TicketTear&, x: f32, y: f32, height: f32, reduced: bool) {
    if !t.pulling || t.phase != 0 { return; }
    let now = kui_ui::now_secs();
    if x != t.pull_last_x || y != t.pull_last_y {
        let elapsed = max(0.008, (now - t.pull_last_secs) as f32);
        t.pull_vx = (x - t.pull_last_x) / elapsed;
        t.pull_vy = (y - t.pull_last_y) / elapsed;
        t.pull_last_x = x;
        t.pull_last_y = y;
        t.pull_last_secs = now;
    }
    let dx = x - t.pull_start_x;
    let dy = y - t.pull_start_y;
    let h = max(1.0, height);
    let cand = kui_ui::clampf(t.pull_initial + pull_distance(dx, dy) / h, t.progress, 1.0);
    t.progress = cand;
    t.bend_x.duration(kui_ui::clampf(dx, 0.0, 84.0), 0.22, reduced);
    t.bend_y.duration(kui_ui::clampf(dy, 0.0, 88.0), 0.22, reduced);
    if t.progress >= 1.0 {
        let vx = t.pull_vx;
        let vy = t.pull_vy;
        finish_ticket(t, vx, vy, true, reduced);
    }
}

fn release_pull(t: TicketTear&, height: f32, reduced: bool) {
    if !t.pulling { return; }
    let now = kui_ui::now_secs();
    let fresh = (now - t.pull_last_secs) < 0.082;
    let traveled = (t.progress - t.pull_initial) * max(1.0, height);
    if t.progress >= 0.83 || (fresh && traveled >= 12.0 && pull_distance(t.pull_vx, t.pull_vy) >= 620.0) {
        let vx = t.pull_vx;
        let vy = t.pull_vy;
        finish_ticket(t, vx, vy, true, reduced);
    } else {
        cancel_pull(t, reduced);
    }
}

// Backwards-compatible State wrapper
struct State {
    id_str: const u8[:],
    torn: bool = false,
}

fn new(id: const u8[:] = "kui-ticket-tear") -> State {
    State { id_str: id, torn: false }
}

fn rem_euclid_f32(a: f32, b: f32) -> f32 {
    let m = a - floor(a / b) * b;
    if m < 0.0 { m + b } else { m }
}

fn seam_cutout(y: f32, height: f32) -> f32 {
    let ny = min(y, height - y);
    if ny < NOTCH {
        return sqrt(max(0.0, NOTCH * NOTCH - ny * ny));
    }
    let hole_y = rem_euclid_f32(y - height * 0.5 + 0.5 * PITCH, PITCH) - 0.5 * PITCH;
    if abs(hole_y) < HOLE {
        return sqrt(max(0.0, HOLE * HOLE - hole_y * hole_y));
    }
    0.0
}

fn rag_offset(y: f32, height: f32, front: f32, reduced: bool) -> f32 {
    if reduced { return 0.0; }
    let n: u32 = max(0.0, floor(y / EDGE_STEP + 0.5)) as u32;
    let hash: u32 = n * 1664525 + 1013904223;
    let mixed: u32 = (hash ^ (hash >> 15)) & 255;
    let noise: f32 = mixed / 127.5 - 1.0;
    let to_hole = rem_euclid_f32(y - height * 0.5 + 0.5 * PITCH, PITCH) - 0.5 * PITCH;
    let hole_atten = min(1.0, abs(to_hole) / 4.0);
    let ramp = kui_ui::clamp01((front - y) / 9.0);
    (1.55 * sin(y * 1.09) + 1.35 * noise) * hole_atten * ramp
}

fn outer_inset(y: f32, height: f32, rad: f32) -> f32 {
    let edge = min(y, height - y);
    let d = max(0.0, rad - edge);
    rad - sqrt(max(0.0, rad * rad - d * d))
}

fn flap_transform(
    x: f32,
    y: f32,
    seam: f32,
    width: f32,
    height: f32,
    front: f32,
    bend_x: f32,
    bend_y: f32,
    travel_x: f32,
    travel_y: f32,
    angle: f32,
) -> f32, f32 {
    let w = if front > 0.01 { kui_ui::clamp01(1.0 - y / front) } else { 0.0 };
    let fold = (bend_x + bend_y) * 0.0013 * w;
    let bx = x + w * bend_x * 0.37 - (x - seam) * fold;
    let by = y + w * bend_y * 0.31 + (x - seam) * fold * 0.5;
    let px = (seam + width) * 0.5;
    let py = height * 0.5;
    let dx = bx - px;
    let dy = by - py;
    let ca = cos(angle);
    let sa = sin(angle);
    return px + dx * ca - dy * sa + travel_x, py + dx * sa + dy * ca + travel_y;
}

fn render_ticket_paper(
    ui: kui_ui::Ui&,
    w: f32,
    h: f32,
    stub_w: f32,
    radius: f32,
    front_frac: f32,
    bend_x: f32,
    bend_y: f32,
    travel_x: f32,
    travel_y: f32,
    angle: f32,
    stub_opacity: f32,
    detached: bool,
    reduced: bool,
    paper: kgpui::Hsla,
    stub_paper: kgpui::Hsla,
    stage_bg: kgpui::Hsla,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let rad = min(radius, min(w * 0.25, h * 0.5));
    let seam = max(0.0, w - stub_w);
    let front = kui_ui::clampf(front_frac * h, 0.0, h);

    // Soft layered paper drop shadow approximating blur(18) offset(0, 6) black@0.12
    let sh_w = if detached { seam } else { w };
    pb.add_rounded_rect(-4.0, 2.0, sh_w + 8.0, h + 10.0, rad + 4.0, rad + 4.0);
    pb.fill_into(dl, kgpui::black().opacity(0.04));
    pb.reset();
    pb.add_rounded_rect(-1.0, 4.0, sh_w + 2.0, h + 4.0, rad + 1.0, rad + 1.0);
    pb.fill_into(dl, kgpui::black().opacity(0.06));
    pb.reset();
    pb.add_rounded_rect(0.0, 6.0, sh_w, h, rad, rad);
    pb.fill_into(dl, kgpui::black().opacity(0.05));

    // Main body polygon (EDGE_STEP = 1.25)
    let steps: i64 = max(1, (ceil(h / EDGE_STEP)) as i64);
    pb.reset();
    pb.move_to(kgpui::Point { x: outer_inset(0.0, h, rad), y: 0.0 });
    var si: i64 = 0;
    while si <= steps {
        let y = h * si / steps;
        let cut = seam_cutout(y, h);
        var rx = seam;
        if y > front || front < 0.01 {
            rx = min(seam - OVERLAP, seam - cut);
        } else {
            let edge = seam + rag_offset(y, h, front, reduced);
            rx = if cut > 0.0 && seam - cut < edge { seam - cut } else { edge };
        }
        pb.line_to(kgpui::Point { x: rx, y: y });
        si += 1;
    }
    var bi: i64 = steps;
    while bi >= 0 {
        let y = h * bi / steps;
        pb.line_to(kgpui::Point { x: outer_inset(y, h, rad), y: y });
        bi -= 1;
    }
    pb.close();
    pb.fill_into(dl, paper);

    // Intact lower stub with perforation pinholes
    if front < h - 0.01 && stub_opacity > 0.01 {
        let y_start = max(0.0, front - 1.0);
        let sub_steps: i64 = max(1, (ceil((h - y_start) / EDGE_STEP)) as i64);
        pb.reset();
        var ki: i64 = 0;
        while ki <= sub_steps {
            let y = y_start + (h - y_start) * ki / sub_steps;
            let rx = w - outer_inset(y, h, rad);
            if ki == 0 { pb.move_to(kgpui::Point { x: rx, y: y }); }
            else { pb.line_to(kgpui::Point { x: rx, y: y }); }
            ki += 1;
        }
        var kr: i64 = sub_steps;
        while kr >= 0 {
            let y = y_start + (h - y_start) * kr / sub_steps;
            let ny = min(y, h - y);
            let lx = if ny < NOTCH { max(seam - OVERLAP, seam + seam_cutout(y, h)) } else { seam - OVERLAP };
            pb.line_to(kgpui::Point { x: lx, y: y });
            kr -= 1;
        }
        pb.close();
        pb.fill_into(dl, stub_paper);

        let center_y = h * 0.5;
        let half_cnt = floor((center_y - NOTCH - HOLE) / PITCH) as i64;
        let first_y = center_y - half_cnt * PITCH;
        var py = first_y;
        while py < h - NOTCH {
            if py > max(front + HOLE, NOTCH) {
                pb.reset();
                pb.add_circle(seam, py, HOLE, 12);
                pb.fill_into(dl, stage_bg);
            }
            py += PITCH;
        }
    }

    // Detached/bending upper flap
    if front > 0.01 && stub_opacity > 0.01 {
        let f_steps: i64 = max(1, (ceil(front / EDGE_STEP)) as i64);
        pb.reset();
        var fi: i64 = 0;
        while fi <= f_steps {
            let y = front * fi / f_steps;
            let rx = w - outer_inset(y, h, rad);
            let tx, ty = flap_transform(rx, y, seam, w, h, front, bend_x, bend_y, travel_x, travel_y, angle);
            if fi == 0 { pb.move_to(kgpui::Point { x: tx, y: ty }); }
            else { pb.line_to(kgpui::Point { x: tx, y: ty }); }
            fi += 1;
        }
        var fr: i64 = f_steps;
        while fr >= 0 {
            let y = front * fr / f_steps;
            let cut = seam_cutout(y, h);
            let edge = seam + rag_offset(y, h, front, reduced);
            let lx = if cut > 0.0 && seam + cut > edge { seam + cut } else { edge };
            let tx, ty = flap_transform(lx, y, seam, w, h, front, bend_x, bend_y, travel_x, travel_y, angle);
            pb.line_to(kgpui::Point { x: tx, y: ty });
            fr -= 1;
        }
        pb.close();
        pb.fill_into(dl, stub_paper.opacity(stub_opacity));
    }

    // Torn paper fibers along ripped seam
    if front > NOTCH && !reduced {
        let fiber_col = paper.blend(stub_paper.opacity(0.33));
        var fy = NOTCH + 3.7;
        var idx_f: i64 = 1;
        while fy < front - 1.0 {
            if seam_cutout(fy, h) < 0.05 {
                let fx = seam + rag_offset(fy, h, front, reduced);
                pb.reset();
                pb.move_to(kgpui::Point { x: fx - 0.7, y: fy });
                pb.line_to(kgpui::Point { x: fx + 1.8 + (idx_f % 3) * 0.35, y: fy - 0.75 });
                pb.stroke_into(dl, 0.6, fiber_col);
            }
            fy += 3.7;
            idx_f += 1;
        }
    }

    kui_ui::canvas_el(ui, w, h, dl.vertices)
}

fn render_ticket(
    tt: TicketTear&,
    ui: kui_ui::Ui&,
    ticket_w: f32,
    ticket_h: f32,
    body_el: kui_ui::El,
    stub_el: kui_ui::El,
) -> kui_ui::El {
    let p = kui::paint_get();
    let dark = kui::theme_global().mode == kui::ThemeMode.Dark;
    let radius = kui::surface_radius();
    let reduced = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();
    tt.just_torn = false;

    let sid = kui_ui::eid_hash(tt.id_str);
    let stub_eid = kui_ui::eid_child(sid, "ticket-stub");

    let paper = if tt.has_paper { tt.paper } else if dark { kui_ui::rgb(0x2a2a2a) } else { kui_ui::rgb(0xffffff) };
    let stub_paper = if dark { kui_ui::rgb(0xbebebe) } else { kui_ui::rgb(0x363636) };
    let stub_text = if dark { kui_ui::rgb(0x141414) } else { kui_ui::rgb(0xffffff) };
    let eff_stub_w = min(tt.stub_width, max(24.0, ticket_w - 24.0));

    // Handle keyboard events on #ticket-stub (Return/Space detaches once; Escape cancels pull; mouse clicks do NOT auto-tear!)
    if ui.is_focused(stub_eid) && tt.phase == 0 {
        var ev_i: i64 = 0;
        while ev_i < ui.events.len {
            let ev = ui.events[ev_i];
            if ev.kind == kui_ui::UiEventKind.KeyDown {
                let k = ui.event_key_name(ev);
                if k == "Return" || k == "Space" {
                    if !reduced {
                        tt.bend_x.duration(26.0, 0.24, false);
                        tt.bend_y.duration(34.0, 0.24, false);
                    }
                    finish_ticket(tt, 0.0, 0.0, true, reduced);
                } else if k == "Escape" {
                    cancel_pull(tt, reduced);
                }
            }
            ev_i += 1;
        }
    }

    // Handle pointer drag on stub
    if tt.phase == 0 {
        let over_stub = ui.is_hovered(stub_eid) || ui.dragging_eid == stub_eid;
        if ui.mouse_down_left && (over_stub || tt.pulling) {
            if !tt.pulling {
                ui.focused_eid = stub_eid;
                start_pull(tt, ui.mouse_pos.x, ui.mouse_pos.y);
            } else {
                move_pull(tt, ui.mouse_pos.x, ui.mouse_pos.y, ticket_h, reduced);
            }
        } else if tt.pulling {
            move_pull(tt, ui.mouse_pos.x, ui.mouse_pos.y, ticket_h, reduced);
            release_pull(tt, ticket_h, reduced);
        }
    }

    // Advance phase state machine and compute frame
    var frame = TicketFrame {};
    var needs_raf = false;

    if tt.phase == 1 {
        let elapsed = max(0.0, (now - tt.phase_start) as f32);
        let t = kui_ui::clamp01(elapsed / max(0.001, tt.rip_secs));
        let prog = tt.rip_from + (1.0 - tt.rip_from) * (0.35 * t + 0.65 * t * t * t);
        tt.progress = prog;
        if t >= 1.0 {
            let vx = tt.release_vx;
            let vy = tt.release_vy;
            detach_ticket(tt, vx, vy, true, reduced);
        }
        needs_raf = true;
    }

    if tt.phase == 2 {
        let elapsed = max(0.0, (now - tt.phase_start) as f32);
        frame = frame_falling(elapsed, tt.release_vx, tt.release_vy, tt.fall_bend_x, tt.fall_bend_y, tt.fall_reduced);
        let dur = if tt.fall_reduced { REDUCED_FALL_SECS } else { FALL_SECS };
        if elapsed >= dur || frame.opacity <= 0.001 {
            tt.phase = 3;
            frame.opacity = 0.0;
        } else {
            needs_raf = true;
        }
    } else if tt.phase == 3 {
        frame = frame_falling(1.0, 0.0, 0.0, 0.0, 0.0, true);
        frame.opacity = 0.0;
    } else {
        var bx: f32 = 0.0;
        var by: f32 = 0.0;
        if !reduced {
            let bvx, ax = tt.bend_x.value(false);
            let bvy, ay = tt.bend_y.value(false);
            bx = bvx;
            by = bvy;
            if ax || ay { needs_raf = true; }
        }
        frame = TicketFrame {
            front: tt.progress,
            bend_x: bx,
            bend_y: by,
            travel_x: 0.0,
            travel_y: 0.0,
            angle: 0.0,
            opacity: 1.0,
            detached: false,
        };
    }

    if needs_raf {
        ui.request_animation_frame();
    }

    let paper_canvas = render_ticket_paper(
        ui, ticket_w, ticket_h, eff_stub_w, radius,
        frame.front, frame.bend_x, frame.bend_y, frame.travel_x, frame.travel_y,
        frame.angle, frame.opacity, frame.detached, reduced,
        paper, stub_paper, p.stage,
    );

    let seam = max(0.0, ticket_w - eff_stub_w);
    let front_px = frame.front * ticket_h;
    let cx = (ticket_w + seam) * 0.5;
    let cy = ticket_h * 0.5;
    var off_x: f32 = 0.0;
    var off_y: f32 = 0.0;
    if frame.detached || front_px > cy {
        let fx, fy = flap_transform(cx, cy, seam, ticket_w, ticket_h, front_px, frame.bend_x, frame.bend_y, frame.travel_x, frame.travel_y, frame.angle);
        off_x = fx - cx;
        off_y = fy - cy;
    }

    let stub_aria = if tt.label.len > 0 { tt.label } else { kui::tr(ui, "Tear off stub", "撕下票根") };
    var root = kui_ui::div(ui)
        .id_u64(sid)
        .relative()
        .w(ticket_w)
        .h(ticket_h)
        .child(kui_ui::div(ui).absolute().top(0.0).left(0.0).w(ticket_w).h(ticket_h).child(paper_canvas))
        .child(body_el);

    if frame.opacity > 0.01 {
        var stub_layer = kui_ui::div(ui)
            .id_u64(stub_eid)
            .role(kgpui::Role.Button)
            .aria_label(stub_aria)
            .tab_index(if tt.phase == 0 { 0 } else { -1 })
            .focus_ring(kui_ui::rgb(0x719bf7))
            .absolute()
            .top(off_y)
            .right(-off_x)
            .w(eff_stub_w)
            .h(ticket_h)
            .opacity(frame.opacity)
            .text_color(stub_text)
            .child(stub_el);
        if tt.phase == 0 {
            stub_layer = stub_layer.cursor_pointer();
        }
        root = root.child(stub_layer);
    }

    if is_torn(tt) {
        root = root.child(
            kui_ui::div(ui)
                .id("ticket-status")
                .role(kgpui::Role.Status)
                .aria_label(kui::tr(ui, "Stub torn off", "票根已撕下"))
                .size(0.0)
        );
    }
    root
}

struct DemoSlot {
    inited: bool = false,
    ticket: TicketTear = TicketTear {},
}

var demo_slots: DemoSlot[8] = [DemoSlot {}; 8];

fn render_story_with_ticket(tt: TicketTear&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let radius = kui::surface_radius();
    let reduced = kui::disabled_motion() || ui.reduced_motion;
    let sid = kui_ui::eid_hash(tt.id_str);
    let fresh_eid = kui_ui::eid_child(sid, "fresh");

    if ui.was_clicked(fresh_eid) && is_torn(tt) {
        set_torn(tt, false, reduced);
    }

    let outer_pad = 16.0 + 24.0 * kui_ui::clamp01((ui.viewport_w - 320.0) / 70.0);
    let ticket_w = kui_ui::clampf(ui.viewport_w - outer_pad * 2.0, 260.0, 390.0);
    let narrow = ticket_w < 325.0;
    let inset: f32 = if narrow { 16.0 } else { 24.0 };
    let body_w = ticket_w - tt.stub_width + OVERLAP;

    var dash_dl = kui_ui::DrawList { .. };
    var dash_pb = kui_ui::PathBuilder { .. };
    let rule_col = kui_ui::mix_color(p.line, p.secondary, 0.25);
    let rule_w = max(16.0, body_w - inset * 2.0);
    var dx: f32 = 0.0;
    while dx < rule_w {
        dash_pb.reset();
        dash_pb.add_rect(dx, 0.0, 2.0, 1.0);
        dash_pb.fill_into(dash_dl, rule_col);
        dx += 4.0;
    }

    let body_content = kui_ui::div(ui)
        .w(body_w)
        .h(TICKET_H)
        .px_pad(inset)
        .py_pad(20.0)
        .flex_col()
        .text_color(p.ink)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .justify_between()
                .gap(4.0)
                .child(kui_ui::text_el(ui, "K").text_size(19.0).font_bold().text_color(p.secondary))
                .child(kui_ui::text_el(ui, kui::tr(ui, "Oct 14, 2026", "2026年10月14日")).text_size(12.0).text_color(p.secondary).whitespace_nowrap()),
        )
        .child(
            kui_ui::text_el(ui, "Kense ’26")
                .mt(18.0)
                .text_size(if narrow { 24.0 } else { 36.0 })
                .line_height(if narrow { 28.0 } else { 39.6 })
                .font_medium()
                .text_color(p.ink)
                .whitespace_nowrap(),
        )
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "Teatro Tivoli, Lisbon", "里斯本 · 蒂沃利剧院"))
                .mt(2.0)
                .text_size(14.0)
                .text_color(p.secondary)
                .whitespace_nowrap(),
        )
        .child(kui_ui::div(ui).mt(16.0).w(rule_w).h(1.0).child(kui_ui::canvas_el(ui, rule_w, 1.0, dash_dl.vertices)))
        .child(
            kui_ui::div(ui)
                .mt(12.0)
                .flex_row()
                .gap(if narrow { 16.0 } else { 24.0 })
                .child(
                    kui_ui::div(ui)
                        .flex_col()
                        .gap(1.0)
                        .child(kui_ui::text_el(ui, kui::tr(ui, "Guest", "来宾")).text_size(12.0).text_color(p.secondary))
                        .child(kui_ui::text_el(ui, kui::tr(ui, "Avery Chen", "陈清禾")).text_size(14.0).text_color(p.ink)),
                )
                .child(
                    kui_ui::div(ui)
                        .flex_col()
                        .gap(1.0)
                        .child(kui_ui::text_el(ui, kui::tr(ui, "Doors", "入场")).text_size(12.0).text_color(p.secondary))
                        .child(kui_ui::text_el(ui, "18:30").text_size(14.0).text_color(p.ink)),
                ),
        );

    let stub_content = kui_ui::div(ui)
        .w_full()
        .h_full()
        .pl(12.0)
        .pr(8.0)
        .flex_col()
        .items_center()
        .justify_center()
        .gap(6.0)
        .child(kui_ui::text_el(ui, kui::tr(ui, "Admit one", "限一人入场")).text_size(12.0).opacity(0.78).mb(4.0).whitespace_nowrap())
        .child(kui_ui::text_el(ui, kui::tr(ui, "Row F", "F 排")).text_size(18.0).font_medium().whitespace_nowrap())
        .child(kui_ui::text_el(ui, kui::tr(ui, "Seat 12", "12 号")).text_size(18.0).font_medium().whitespace_nowrap());

    set_u8_96(tt.label, kui::tr(ui, "Tear off stub to check in", "撕下票根以签到"));
    let ticket_box = render_ticket(tt, ui, ticket_w, TICKET_H, body_content, stub_content);

    let torn = is_torn(tt);
    let fresh_lbl = kui::tr(ui, "New ticket", "换一张票");
    let fresh_btn = kui_ui::div(ui)
        .id_u64(fresh_eid)
        .role(kgpui::Role.Button)
        .aria_label(fresh_lbl)
        .tab_index(if torn { 0 } else { -1 })
        .disabled(!torn)
        .focus_ring(p.focus)
        .h(36.0)
        .px_pad(12.0)
        .rounded(radius)
        .border_1()
        .border_color(p.line)
        .bg(if ui.is_hovered(fresh_eid) && torn { p.hover } else { p.panel })
        .opacity(if torn { 1.0 } else { 0.45 })
        .flex_row()
        .items_center()
        .gap(8.0)
        .cursor_pointer()
        .child(kui::glyph_icon(ui, kui::Glyph.Undo, 16.0, p.secondary))
        .child(kui_ui::text_el(ui, fresh_lbl).text_size(14.0).text_color(p.ink).whitespace_nowrap());

    kui_ui::div(ui)
        .w_full()
        .px_pad(outer_pad)
        .pt(outer_pad)
        .pb(72.0)
        .bg(p.stage)
        .text_color(p.ink)
        .flex_row()
        .justify_center()
        .child(
            kui_ui::div(ui)
                .w(ticket_w)
                .flex_col()
                .gap(16.0)
                .child(ticket_box)
                .child(kui_ui::div(ui).w(ticket_w).flex_row().justify_end().child(fresh_btn)),
        )
}

fn render(st: State&, ui: kui_ui::Ui&) -> kui_ui::El {
    let slot_idx = if ui.preview_slot >= 0 && ui.preview_slot < 8 { ui.preview_slot } else { 0 };
    let ds .= demo_slots[slot_idx];
    if !ds.inited || ds.ticket.id_str != st.id_str {
        ds.inited = true;
        ds.ticket = ticket_new(st.id_str).with_default_torn(st.torn);
    }
    let out = render_story_with_ticket(ds.ticket, ui);
    st.torn = is_torn(ds.ticket);
    out
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot_idx = if ui.preview_slot >= 0 && ui.preview_slot < 8 { ui.preview_slot } else { 0 };
    let ds .= demo_slots[slot_idx];
    if kui_ui::begin_demo(ui, "ticket-tear", true) || !ds.inited {
        ds.inited = true;
        ds.ticket = ticket_new("kui-ticket-tear-demo");
    }
    render_story_with_ticket(ds.ticket, ui)
}
