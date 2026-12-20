// Shared layout, chrome, vector marks, animated reveal, and rolling value primitives for KUI form controls.
// Exact 1:1 port of KUI registry/src/primitives/form_chrome.rs.

namespace kui;

import std;
import engine.color;
import engine.geom;
import engine.draw;
import engine.path;
import engine.motion;
import engine.style;
import engine.text;
import engine.state;
import engine.element;
import foundation.theme;
import foundation.init;
import .control;
import .family;
import .glyph;

fn form_col(ui: kui_ui::Ui&, gap_px: f32 = 8.0) -> kui_ui::El {
    kui_ui::div(ui).flex_col().min_w_0().gap(gap_px)
}

fn form_row(ui: kui_ui::Ui&, gap_px: f32 = 8.0) -> kui_ui::El {
    kui_ui::div(ui).flex_row().items_center().min_w_0().gap(gap_px)
}

fn form_section(ui: kui_ui::Ui&, width: f32) -> kui_ui::El {
    let p = paint_get();
    form_col(ui, 8.0)
        .w(width)
        .max_w(max(1.0, ui.viewport_w))
        .text_size(14.0)
        .line_height(20.0)
        .text_color(p.ink)
}

fn form_panel(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = paint_get();
    let r = surface_radius();
    form_col(ui, 8.0)
        .p(8.0)
        .rounded(r)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
}

fn form_hint(ui: kui_ui::Ui&, text: const u8[:]) -> kui_ui::El {
    let p = paint_get();
    kui_ui::text_el(ui, text).text_size(12.0).line_height(17.0).text_color(p.faint)
}

fn form_section_title(ui: kui_ui::Ui&, text: const u8[:]) -> kui_ui::El {
    let p = paint_get();
    kui_ui::text_el(ui, text).text_size(13.0).font_medium().text_color(p.ink)
}

fn form_button(ui: kui_ui::Ui&, id: u64, label: const u8[:]) -> kui_ui::El {
    let p = paint_get();
    var el = face(ui, "", label, 32.0, surface_radius(), Tone.Clear)
        .id_u64(id)
        .px_pad(9.0)
        .hover_bg(p.hover);
    if label.len > 0 {
        el = el.text(label);
    }
    el
}

fn form_glyph(ui: kui_ui::Ui&, id: u64, label: const u8[:], g: Glyph) -> kui_ui::El {
    let p = paint_get();
    face(ui, "", label, 32.0, surface_radius(), Tone.Clear)
        .id_u64(id)
        .w(32.0)
        .hover_bg(p.hover)
        .child(glyph_icon(ui, g, 16.0, p.secondary))
}

fn form_field(ui: kui_ui::Ui&, id: u64, label: const u8[:]) -> kui_ui::El {
    let p = paint_get();
    let bcol = if ui.is_hovered(id) { p.faint } else { p.line };
    face(ui, "", label, 44.0, surface_radius(), Tone.Clear)
        .id_u64(id)
        .justify_between()
        .px_pad(12.0)
        .border_1()
        .border_color(bcol)
        .bg(p.panel)
}

// Calendar outline kept separate from the time-of-day glyph (16x16, 1.4px stroke).
fn calendar_mark(ui: kui_ui::Ui&, ink: kgpui::Hsla) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    pb.move_to(kui_ui::point(2.0, 4.0));
    pb.line_to(kui_ui::point(14.0, 4.0));
    pb.line_to(kui_ui::point(14.0, 14.0));
    pb.line_to(kui_ui::point(2.0, 14.0));
    pb.line_to(kui_ui::point(2.0, 4.0));
    pb.move_to(kui_ui::point(2.0, 7.0));
    pb.line_to(kui_ui::point(14.0, 7.0));
    pb.move_to(kui_ui::point(5.0, 2.0));
    pb.line_to(kui_ui::point(5.0, 5.0));
    pb.move_to(kui_ui::point(11.0, 2.0));
    pb.line_to(kui_ui::point(11.0, 5.0));
    pb.stroke_into(dl, 1.4, ink, true);
    kui_ui::canvas_el(ui, 16.0, 16.0, dl.vertices)
}

// The same panel stays mounted during exit. Its unclipped inner stack supplies the
// natural height even when the outer reveal is a single pixel tall.
struct FormReveal {
    spring: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    anchor: kui_ui::Bounds = kui_ui::Bounds {},
    panel_bounds: kui_ui::Bounds = kui_ui::Bounds {},
    visible: bool = false,
    above: bool = false,
    last_above: bool = false,
    alpha_start: f32 = 0.0,
    alpha: f32 = 0.0,
    fade: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    height: f32 = 0.0,
    anchor_id: u64 = 0,
    panel_id: u64 = 0,
    inner_id: u64 = 0,
    close_id: u64 = 0,
}

fn form_reveal_new(visible: bool = false, base_id: u64 = 0) -> FormReveal {
    let v: f32 = if visible { 1.0 } else { 0.0 };
    let bid = if base_id != 0 { base_id } else { kui_ui::eid_hash("form-reveal") };
    FormReveal {
        spring: kui_ui::slide_snappy(v),
        anchor: kui_ui::Bounds {},
        panel_bounds: kui_ui::Bounds {},
        visible: visible,
        above: false,
        last_above: false,
        alpha_start: v,
        alpha: v,
        fade: kui_ui::phase_clock_new(),
        height: 0.0,
        anchor_id: 0,
        panel_id: kui_ui::eid_child(bid, "panel"),
        inner_id: kui_ui::eid_child(bid, "inner"),
        close_id: kui_ui::eid_child(bid, "closing"),
    }
}

fn with_above(r: FormReveal) -> FormReveal {
    FormReveal { above: true, ..r }
}

fn prefer_above(r: FormReveal&, above: bool = true) {
    r.above = above;
}

fn at(r: FormReveal&, b: kui_ui::Bounds) {
    r.anchor = b;
}

fn bind_anchor(r: FormReveal&, anchor_id: u64) {
    r.anchor_id = anchor_id;
}

fn anchor_bounds(r: const FormReveal&) -> kui_ui::Bounds {
    r.anchor
}

fn contains(r: const FormReveal&, pos: kgpui::Point) -> bool {
    r.panel_bounds.contains(pos)
}

fn sync_bounds(r: FormReveal&, ui: kui_ui::Ui&) {
    if r.anchor_id != 0 {
        let ab = ui.bounds_of(r.anchor_id);
        if ab.size.width > 0.0 || ab.size.height > 0.0 {
            r.anchor = ab;
        }
    }
    if r.panel_id != 0 {
        let pb = ui.bounds_of(r.panel_id);
        if pb.size.width > 0.0 || pb.size.height > 0.0 {
            r.panel_bounds = pb;
        }
    }
    if r.inner_id != 0 {
        let ib = ui.bounds_of(r.inner_id);
        if ib.size.height > 1.0 {
            r.height = ib.size.height;
        }
    }
}

fn sample(r: FormReveal&, ui: kui_ui::Ui&, open: bool, enter: f32, exit: f32) -> f32 {
    r.sync_bounds(ui);
    let rm = disabled_motion() || ui.reduced_motion;
    if r.visible != open {
        r.alpha_start = r.alpha;
        r.visible = open;
        r.fade.restart(rm);
    }
    let dur: f32 = if open { 0.16 } else { 0.12 };
    let elapsed, fade_active = r.fade.time(dur, rm);
    let target: f32 = if open { 1.0 } else { 0.0 };
    let t = elapsed / dur;
    r.alpha = r.alpha_start + (target - r.alpha_start) * kui_ui::standard_ease(t);
    r.spring.duration(target, if open { enter } else { exit }, rm);
    let sp, sp_active = r.spring.value(rm);
    if fade_active || (sp_active && (open || r.alpha > 0.0)) {
        ui.request_animation_frame();
    }
    // Once the exit fade finishes, an invisible spring tail must not intercept
    // clicks on the field underneath it.
    if !open && r.alpha <= 0.0 {
        return 0.0;
    }
    kui_ui::clamp01(sp)
}

// Keep the backing surface alive independently of the faster exit of its contents.
fn range_progress(r: FormReveal&, ui: kui_ui::Ui&, open: bool) -> f32 {
    r.sync_bounds(ui);
    let rm = disabled_motion() || ui.reduced_motion;
    if r.visible != open {
        r.alpha_start = r.alpha;
        r.visible = open;
        r.fade.restart(rm);
    }
    let delay: f32 = if open { 0.07 } else { 0.0 };
    let dur: f32 = if open { 0.26 } else { 0.12 };
    let elapsed, fade_active = r.fade.time(delay + dur, rm);
    let t = kui_ui::clamp01((elapsed - delay) / dur);
    let target: f32 = if open { 1.0 } else { 0.0 };
    r.alpha = r.alpha_start + (target - r.alpha_start) * kui_ui::standard_ease(t);
    r.spring.duration(target, if open { 0.48 } else { 0.38 }, rm);
    let sp, sp_active = r.spring.value(rm);
    if fade_active || sp_active {
        ui.request_animation_frame();
    }
    kui_ui::clamp01(sp)
}

fn reveal_origin(ui: kui_ui::Ui&, origin_id: u64, parent_origin: kgpui::Point) -> f32, f32 {
    if parent_origin.x > -999999.0 {
        return parent_origin.x, parent_origin.y;
    }
    let ost = ui.states.get(origin_id);
    if ost != null {
        return ost.bounds.origin.x, ost.bounds.origin.y;
    }
    ui.request_animation_frame();
    return 0.0, 0.0;
}

// Position after layout so the trigger's hit target never moves when the popover appears.
fn form_reveal_popup(
    r: FormReveal&,
    ui: kui_ui::Ui&,
    child: kui_ui::El,
    t_in: f32,
    open: bool,
    width: f32,
    estimate: f32,
    travel: f32 = 8.0,
    parent_origin: kgpui::Point = kgpui::Point { x: -1000000.0, y: -1000000.0 },
) -> kui_ui::El {
    r.sync_bounds(ui);
    let b = r.anchor;
    let vw = ui.viewport_w;
    let vh = ui.viewport_h;
    let t = kui_ui::clamp01(t_in);

    let pid = if r.panel_id != 0 { r.panel_id } else { kui_ui::eid_hash("form-popover-viewport") };
    let scroll_id = kui_ui::eid_child(pid, "scroll");
    let close_id = if r.close_id != 0 { r.close_id } else { kui_ui::eid_child(pid, "closing") };
    let origin_id = kui_ui::eid_child(pid, "origin");
    let ox, oy = reveal_origin(ui, origin_id, parent_origin);

    let h = if r.panel_bounds.size.height > 1.0 { r.panel_bounds.size.height } else { estimate };
    let needed = min(h, 160.0);
    let fits_above = b.origin.y > needed + 14.0;
    let fits_below = vh - b.bottom() > needed + 14.0;
    let above = if r.above && fits_above {
        true
    } else if !r.above && fits_below {
        false
    } else {
        b.origin.y > vh - b.bottom()
    };
    r.last_above = above;

    let available = max(32.0, (if above { b.origin.y } else { vh - b.bottom() }) - 14.0);
    let raw_w = if width > 0.0 { width } else { b.size.width };
    let pop_w = min(raw_w, max(1.0, vw - 16.0));
    let x = min(max(8.0, b.origin.x), max(8.0, vw - 8.0 - pop_w));

    var face_el = kui_ui::div(ui)
        .id_u64(pid)
        .absolute()
        .overlay()
        .left(x - ox)
        .w(pop_w)
        .opacity(r.alpha)
        .child(
            kui_ui::div(ui)
                .id_u64(scroll_id)
                .w_full()
                .max_h(available)
                .overflow_y_scroll()
                .child(child)
        );
    if above {
        let anchor_y = min(vh - 8.0, b.origin.y - 6.0 + travel * (1.0 - t));
        face_el = face_el.bottom(oy - anchor_y);
    } else {
        let eff_h = min(h, available);
        let raw_y = b.bottom() + 6.0 - travel * (1.0 - t);
        let y = min(max(8.0, raw_y), max(8.0, vh - 8.0 - eff_h));
        face_el = face_el.top(y - oy);
    }
    if !open {
        face_el = face_el.child(
            kui_ui::div(ui)
                .id_u64(close_id)
                .absolute()
                .inset_0()
        );
    }
    kui_ui::div(ui)
        .id_u64(origin_id)
        .absolute()
        .left(0.0)
        .top(0.0)
        .size(0.0)
        .child(face_el)
}

// Grow a single 44px field into the measured panel without moving its layout slot.
fn form_reveal_over_trigger(
    r: FormReveal&,
    ui: kui_ui::Ui&,
    child: kui_ui::El,
    t_in: f32,
    open: bool,
    open_width: f32,
    moving_label_idx: i32 = -1,
    parent_origin: kgpui::Point = kgpui::Point { x: -1000000.0, y: -1000000.0 },
) -> kui_ui::El {
    r.sync_bounds(ui);
    let b = r.anchor;
    let vw = ui.viewport_w;
    let vh = ui.viewport_h;
    let t = kui_ui::clamp01(t_in);

    let pid = if r.panel_id != 0 { r.panel_id } else { kui_ui::eid_hash("date-range-surface") };
    let scroll_id = kui_ui::eid_child(pid, "range-panel-scroll");
    let inner_id = if r.inner_id != 0 { r.inner_id } else { kui_ui::eid_child(pid, "inner") };
    let close_id = if r.close_id != 0 { r.close_id } else { kui_ui::eid_child(pid, "closing") };
    let origin_id = kui_ui::eid_child(pid, "origin");
    let ox, oy = reveal_origin(ui, origin_id, parent_origin);

    let avail_w = max(1.0, vw - 16.0);
    let avail_h = max(1.0, vh - 16.0);
    let width = min(open_width, avail_w);
    let target_left = kui_ui::clampf(b.origin.x, 8.0, max(8.0, vw - width - 8.0));
    let left_x = b.origin.x + (target_left - b.origin.x) * t;
    let full_height = if r.height > 1.0 { r.height + 2.0 } else { 400.0 };
    let cur_w = b.size.width + (width - b.size.width) * t;
    let cur_h = b.size.height + (min(full_height, avail_h) - b.size.height) * t;
    let top_y = min(max(8.0, b.origin.y), max(8.0, vh - 8.0 - cur_h));

    let p = paint_get();
    let backing: f32 = if open { 1.0 } else { min(1.0, t * 6.0) };
    var shell = kui_ui::div(ui)
        .id_u64(pid)
        .absolute()
        .overlay()
        .left(left_x - ox)
        .top(top_y - oy)
        .overflow_hidden()
        .rounded(surface_radius())
        .border_1()
        .border_color(p.line.opacity(backing))
        .bg(p.panel.opacity(backing))
        .w(cur_w)
        .h(cur_h);
    if open || r.alpha > 0.0 {
        shell = shell.child(
            kui_ui::div(ui)
                .id_u64(scroll_id)
                .absolute()
                .left(0.0)
                .top(0.0)
                .w(max(1.0, width - 2.0))
                .max_h(max(1.0, avail_h - 2.0))
                .overflow_y_scroll()
                .opacity(r.alpha)
                .child(
                    kui_ui::div(ui)
                        .id_u64(inner_id)
                        .flex_none()
                        .min_w_0()
                        .child(child)
                )
        );
    }
    if moving_label_idx >= 0 {
        shell = shell.child(kui_ui::El { idx: moving_label_idx, ui: ui });
    }
    if !open {
        shell = shell.child(
            kui_ui::div(ui)
                .id_u64(close_id)
                .absolute()
                .inset_0()
        );
    }
    kui_ui::div(ui)
        .id_u64(origin_id)
        .absolute()
        .left(0.0)
        .top(0.0)
        .size(0.0)
        .child(shell)
}

fn form_reveal_wrap(
    r: FormReveal&,
    ui: kui_ui::Ui&,
    child: kui_ui::El,
    t_in: f32,
    open: bool,
    initial_height: f32,
    lift: f32,
) -> kui_ui::El {
    r.sync_bounds(ui);
    let t = kui_ui::clamp01(t_in);
    let inner_id = if r.inner_id != 0 { r.inner_id } else { kui_ui::eid_hash("form-reveal-inner") };
    let close_id = if r.close_id != 0 { r.close_id } else { kui_ui::eid_hash("closing-surface") };
    let h = if r.height > 1.0 { r.height } else { initial_height };
    var box = kui_ui::div(ui)
        .relative()
        .flex_col()
        .min_w_0()
        .overflow_hidden();
    if t < 0.9999 {
        box = box
            .h(h * t)
            .opacity(r.alpha)
            .top(-lift * (1.0 - t));
    }
    box = box.child(
        kui_ui::div(ui)
            .id_u64(inner_id)
            .flex_none()
            .min_w_0()
            .child(child)
    );
    if !open {
        box = box.child(
            kui_ui::div(ui)
                .id_u64(close_id)
                .absolute()
                .inset_0()
        );
    }
    box
}

// A fixed baseline and a moving copy for changing digits. Shared character
// positions stay put while the changed places roll in the direction of change.
struct RollingValue {
    has_shown: bool = false,
    shown: u8[..128] = [],
    previous: u8[..128] = [],
    direction: f32 = 1.0,
    clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
}

fn rolling_value_new() -> RollingValue {
    RollingValue {
        has_shown: false,
        shown: [],
        previous: [],
        direction: 1.0,
        clock: kui_ui::phase_clock_new(),
    }
}

fn rolling_copy(dst: u8[..128]&, src: const u8[:]) {
    dst.resize(0);
    let n = min(src.len, 128);
    if n > 0 { dst.append(src[0..n]); }
}

fn rolling_value_label(rv: RollingValue&, ui: kui_ui::Ui&, next: const u8[:], direction: f32) -> kui_ui::El {
    let rm = disabled_motion() || ui.reduced_motion;
    if !rv.has_shown {
        rv.has_shown = true;
        rolling_copy(rv.shown, next);
    } else if rv.shown[0..rv.shown.len] != next {
        rolling_copy(rv.previous, rv.shown);
        rolling_copy(rv.shown, next);
        rv.direction = direction;
        rv.clock.restart(rm);
    }
    let elapsed, active = rv.clock.time(0.24, rm);
    if active {
        ui.request_animation_frame();
    }
    if elapsed >= 0.24 {
        return kui_ui::div(ui).child(kui_ui::text_el(ui, next).whitespace_nowrap());
    }
    let in_t = kui_ui::ease(elapsed / 0.24);
    let out_t = kui_ui::standard_ease(elapsed / 0.14);

    var a_start: i64[..128] = [];
    var a_end: i64[..128] = [];
    var ai: i64 = 0;
    while ai < rv.previous.len && a_start.len < 128 {
        let _, nxt = kui_ui::utf8_next(rv.previous, ai);
        a_start.push(ai);
        a_end.push(nxt);
        ai = nxt;
    }
    var b_start: i64[..128] = [];
    var b_end: i64[..128] = [];
    var bi: i64 = 0;
    while bi < next.len && b_start.len < 128 {
        let _, nxt = kui_ui::utf8_next(next, bi);
        b_start.push(bi);
        b_end.push(nxt);
        bi = nxt;
    }

    let count = max(a_start.len, b_start.len);
    var row = kui_ui::div(ui).flex_row().items_center().h(20.0).overflow_hidden();
    var idx: i64 = 0;
    while idx < count {
        let prev_ch: const u8[:] = if idx < a_start.len { rv.previous[a_start[idx]..a_end[idx]] } else { "" };
        let next_ch: const u8[:] = if idx < b_start.len { next[b_start[idx]..b_end[idx]] } else { "" };
        if prev_ch == next_ch {
            row = row.child(kui_ui::div(ui).child(kui_ui::text_el(ui, next_ch).whitespace_nowrap()));
            idx += 1;
            continue;
        }
        let w_prev = if prev_ch.len > 0 { label_advance(prev_ch, 14.0) } else { 0.0 };
        let w_next = if next_ch.len > 0 { label_advance(next_ch, 14.0) } else { 0.0 };
        let w_cur = w_prev * (1.0 - in_t) + w_next * in_t;
        var slot = kui_ui::div(ui)
            .relative()
            .w(w_cur)
            .h(20.0);
        if prev_ch.len > 0 {
            slot = slot.child(
                kui_ui::div(ui)
                    .absolute()
                    .top(-6.0 * rv.direction * out_t)
                    .opacity(1.0 - out_t)
                    .child(kui_ui::text_el(ui, prev_ch).whitespace_nowrap())
            );
        }
        if next_ch.len > 0 {
            slot = slot.child(
                kui_ui::div(ui)
                    .absolute()
                    .top(6.0 * rv.direction * (1.0 - in_t))
                    .opacity(in_t)
                    .child(kui_ui::text_el(ui, next_ch).whitespace_nowrap())
            );
        }
        row = row.child(slot);
        idx += 1;
    }
    row
}

fn check_stroke_vertex(x: f32, y: f32, dx: f32, dy: f32, mixed: f32, side: f32) -> kgpui::Point {
    kui_ui::point((x + (dx - x) * mixed) * side, (y + (dy - y) * mixed) * side)
}

// Trace the two check segments in order. Mixed state interpolates both vertices
// into a horizontal dash without replacing the glyph midway.
fn check_stroke(ui: kui_ui::Ui&, amount: f32, mixed: f32, side: f32, ink: kgpui::Hsla) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    if amount > 0.0 {
        let p0 = check_stroke_vertex(0.14, 0.52, 0.18, 0.5, mixed, side);
        let p1 = check_stroke_vertex(0.42, 0.77, 0.50, 0.5, mixed, side);
        let p2 = check_stroke_vertex(0.87, 0.24, 0.82, 0.5, mixed, side);
        var pb = kui_ui::PathBuilder { .. };
        pb.move_to(p0);
        let end0 = kui_ui::clamp01(amount / 0.35);
        if end0 > 0.0 {
            pb.line_to(kui_ui::point(p0.x + (p1.x - p0.x) * end0, p0.y + (p1.y - p0.y) * end0));
        }
        let end1 = kui_ui::clamp01((amount - 0.35) / 0.65);
        if end1 > 0.0 {
            pb.line_to(kui_ui::point(p1.x + (p2.x - p1.x) * end1, p1.y + (p2.y - p1.y) * end1));
        }
        pb.stroke_into(dl, 1.65, ink, true);
    }
    kui_ui::canvas_el(ui, side, side, dl.vertices)
}
