// ResizablePanels — Horizontal split view with arbitrary N panes, draggable & keyboard-operable
// dividers, spring settle transitions, rubber-band snap-back, fling velocity projection,
// collapsible panes, rotated chevron handles, smooth grip fade, and full Splitter ARIA.
// Exact 1:1 pure-K port of KUI registry/src/components/resizable_panels.rs
// and apps/story/src/family_story/workspace.rs.

namespace kui_resizable_panels;

import std;
import math;
import engine.color;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;
import primitives.direct_touch;

const MAX_PANES: i64 = 8;

struct Pane {
    id: const u8[:],
    label: const u8[:],
    share: f32 = 1.0,
    min_px: f32 = 80.0,
    max_px: f32 = 100000.0,
    collapsible: bool = false,
    initially_collapsed: bool = false,
    content_idx: i32 = -1,
}

fn pane(id: const u8[:], label: const u8[:], share: f32 = 1.0) -> Pane {
    Pane {
        id: id,
        label: label,
        share: share,
        min_px: 80.0,
        max_px: 100000.0,
        collapsible: false,
        initially_collapsed: false,
        content_idx: -1,
    }
}

fn with_limits(p: Pane, min_px: f32, max_px: f32 = 100000.0) -> Pane {
    Pane { min_px: max(0.0, min_px), max_px: max(min_px, max_px), ..p }
}

fn with_collapsible(p: Pane, collapsible: bool = true) -> Pane {
    Pane { collapsible: collapsible, ..p }
}

fn with_initially_collapsed(p: Pane, collapsed: bool = true) -> Pane {
    Pane { collapsible: true, initially_collapsed: collapsed, ..p }
}

fn with_content(p: Pane, el: kui_ui::El) -> Pane {
    Pane { content_idx: el.idx, ..p }
}

struct LayoutChanged {
    percentages: f32[..8] = [],
    shares: f32[3] = [0.24, 0.46, 0.30],
    changed: bool = false,
}

struct Handle {
    index: i64 = 0,
    hovered: bool = false,
}

struct Drag {
    active: bool = false,
    index: i64 = -1,
    start_x: f32 = 0.0,
    moved: bool = false,
    original: f32[..8] = [],
    restore_snapshot: f32[..8] = [],
    tracker: kui::VelocityTracker = kui::VelocityTracker {},
    last_move_x: f32 = 0.0,
    last_move_time: f64 = -1.0,
    cancelled_eid: u64 = 0,
    has_rubber: bool = false,
    rubber_a: f32 = 0.0,
    rubber_b: f32 = 0.0,
}

struct ResizablePanels {
    id_str: const u8[:],
    label: const u8[:],
    pane_count: i64 = 0,
    shares: f32[..8] = [],
    initial_shares: f32[..8] = [],
    restore: f32[..8] = [],
    widths: kui_ui::Slide[..8] = [],
    hover_slides: kui_ui::Slide[..8] = [],
    drag: Drag = Drag {},
    pending_layout: bool = false,
    suppress_click_idx: i64 = -1,
    initialized: bool = false,
}

fn divider_id(id: const u8[:], idx: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash(id), "divider"), idx)
}

fn pane_id(id: const u8[:], idx: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash(id), "pane"), idx)
}

fn rubber(distance: f32) -> f32 {
    if distance <= 0.0 { return 0.0; }
    44.0 * distance * 0.55 / (44.0 + 0.55 * distance)
}

fn new(id: const u8[:] = "workspace-layout", label: const u8[:] = "Three panes") -> ResizablePanels {
    ResizablePanels {
        id_str: id,
        label: label,
        pane_count: 0,
        shares: [],
        initial_shares: [],
        restore: [],
        widths: [],
        hover_slides: [],
        drag: Drag {},
        pending_layout: false,
        suppress_click_idx: -1,
        initialized: false,
    }
}

fn init_panes(rp: ResizablePanels&, panes: const Pane[:]) {
    let n = min(panes.len, MAX_PANES);
    rp.pane_count = n;
    rp.shares.resize(n, 0.0);
    rp.initial_shares.resize(n, 0.0);
    rp.restore.resize(n, 0.0);
    rp.widths.resize(n, kui_ui::Slide {});
    rp.hover_slides.resize(max(0, n - 1), kui_ui::Slide {});

    var total: f32 = 0.0;
    var i: i64 = 0;
    while i < n {
        if !panes[i].initially_collapsed {
            total += max(0.01, panes[i].share);
        }
        i += 1;
    }
    var raw_total: f32 = 0.0;
    i = 0;
    while i < n {
        raw_total += max(0.01, panes[i].share);
        i += 1;
    }
    if total <= 0.0 { total = max(1.0, raw_total); }
    if raw_total <= 0.0 { raw_total = 1.0; }

    i = 0;
    while i < n {
        let base_sh = max(0.01, panes[i].share) / raw_total;
        let active_sh = if panes[i].initially_collapsed { 0.0 } else { max(0.01, panes[i].share) / total };
        rp.shares[i] = active_sh;
        rp.initial_shares[i] = active_sh;
        rp.restore[i] = base_sh;
        rp.widths[i] = kui_ui::slide_new(0.0);
        i += 1;
    }
    var hi: i64 = 0;
    while hi < rp.hover_slides.len {
        rp.hover_slides[hi] = kui_ui::slide_snappy(0.0);
        hi += 1;
    }
    rp.drag = Drag {};
    rp.pending_layout = false;
    rp.suppress_click_idx = -1;
    rp.initialized = false;
}

fn with_panes(id: const u8[:], label: const u8[:], panes: const Pane[:]) -> ResizablePanels {
    var rp = new(id, label);
    rp.init_panes(panes);
    rp
}

fn reset_layout(rp: ResizablePanels&) {
    if rp.initial_shares.len != rp.shares.len { return; }
    var i: i64 = 0;
    while i < rp.shares.len {
        rp.shares[i] = rp.initial_shares[i];
        i += 1;
    }
    rp.drag.active = false;
    rp.drag.has_rubber = false;
    rp.drag.index = -1;
    rp.pending_layout = true;
}

fn share_of(rp: const ResizablePanels&, idx: i64) -> f32 {
    if idx >= 0 && idx < rp.shares.len { return rp.shares[idx]; }
    0.0
}

fn build_layout_event(rp: const ResizablePanels&, changed: bool) -> LayoutChanged {
    var ev = LayoutChanged { changed: changed, .. };
    ev.percentages.resize(rp.shares.len, 0.0);
    var i: i64 = 0;
    while i < rp.shares.len {
        ev.percentages[i] = rp.shares[i] * 100.0;
        if i < 3 { ev.shares[i] = rp.shares[i]; }
        i += 1;
    }
    ev
}

fn copy_f32_arr(dst: f32[..8]&, src: const f32[:]) {
    let n = min(src.len, MAX_PANES);
    dst.resize(n, 0.0);
    var i: i64 = 0;
    while i < n {
        dst[i] = src[i];
        i += 1;
    }
}

fn compute_floor_scale(panes: const Pane[:], shares: const f32[:], avail_w: f32) -> f32 {
    var sum_min: f32 = 0.0;
    var i: i64 = 0;
    while i < panes.len && i < shares.len {
        if shares[i] > 0.001 {
            sum_min += panes[i].min_px;
        }
        i += 1;
    }
    if sum_min > avail_w && sum_min > 0.0 {
        return avail_w / sum_min;
    }
    1.0
}

fn pair_bounds(
    panes: const Pane[:],
    a_i: i64,
    b_i: i64,
    pair_px: f32,
    floor_scale: f32,
) -> f32, f32, f32, f32 {
    let fl_a = panes[a_i].min_px * floor_scale;
    let fl_b = panes[b_i].min_px * floor_scale;
    let cl_a = max(fl_a, panes[a_i].max_px);
    let cl_b = max(fl_b, panes[b_i].max_px);
    let lo = kui_ui::clampf(max(fl_a, pair_px - cl_b), 0.0, pair_px);
    let hi = kui_ui::clampf(min(cl_a, pair_px - fl_b), lo, pair_px);
    return lo, hi, fl_a, fl_b;
}

fn render_story_pane_content(
    ui: kui_ui::Ui&,
    idx: i64,
    label_txt: const u8[:],
    width_px: f32,
    is_edge: bool,
) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let px_lbl = str(round(width_px) as i64, " px");

    var body = kui_ui::div(ui)
        .size_full()
        .p(16.0)
        .flex_col()
        .child(kui_ui::text_el(ui, label_txt).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap())
        .child(kui_ui::text_el(ui, px_lbl).text_size(12.0).text_color(p.faint).whitespace_nowrap());

    if is_edge {
        body = body.bg(p.stage);
        if idx == 0 { body = body.rounded_tl(r).rounded_bl(r); }
        else { body = body.rounded_tr(r).rounded_br(r); }
    }

    var skel = kui_ui::div(ui).mt(16.0).w_full().flex_col().gap(8.0);
    if idx == 0 {
        let fracs: f32[3] = [0.70, 0.52, 0.64];
        var fi: i64 = 0;
        while fi < 3 {
            skel = skel.child(kui_ui::div(ui).w_pct(fracs[fi]).h(8.0).rounded(r).bg(p.ink.opacity(0.10)));
            fi += 1;
        }
    } else if idx == 1 {
        let fracs: f32[4] = [0.88, 0.76, 0.82, 0.54];
        var fi: i64 = 0;
        while fi < 4 {
            skel = skel.child(kui_ui::div(ui).w_pct(fracs[fi]).h(8.0).rounded(r).bg(p.ink.opacity(0.10)));
            fi += 1;
        }
    } else {
        let fracs: f32[3] = [0.62, 0.80, 0.46];
        var fi: i64 = 0;
        while fi < 3 {
            skel = skel.child(kui_ui::div(ui).w_pct(fracs[fi]).h(8.0).rounded(r).bg(p.ink.opacity(0.10)));
            fi += 1;
        }
    }
    body.child(skel)
}

fn render_panes(
    rp: ResizablePanels&,
    ui: kui_ui::Ui&,
    panes: const Pane[:],
    fallback_w: f32 = 518.0,
) -> kui_ui::El, LayoutChanged {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash(rp.id_str);

    let n = min(panes.len, MAX_PANES);
    if n == 0 {
        return kui_ui::div(ui).id_u64(base).size_full(), LayoutChanged {};
    }
    if rp.pane_count != n || rp.shares.len != n {
        rp.init_panes(panes);
    }

    let root_b = ui.bounds_of(base);
    let container_w = if root_b.size.width > 1.0 { root_b.size.width } else { max(1.0, fallback_w) };
    // Exact width math: subtract (n - 1) 1px dividers so sum(panes) + dividers == container_w.
    let divider_total: f32 = max(0, n - 1);
    let avail_w = max(1.0, container_w - divider_total);
    let floor_scale = compute_floor_scale(panes, rp.shares, avail_w);

    rp.suppress_click_idx = -1;
    if rp.drag.cancelled_eid != 0 && ui.dragging_eid != rp.drag.cancelled_eid {
        rp.drag.cancelled_eid = 0;
    }

    // 1. Active drag lifecycle: Escape cancel, live drag update, or mouse-up release + fling/snap-back.
    if rp.drag.active && rp.drag.index >= 0 && rp.drag.index + 1 < n {
        let di = rp.drag.index;
        let did = divider_id(rp.id_str, di);
        let a_i = di;
        let b_i = di + 1;
        let orig_a = rp.drag.original[a_i] * avail_w;
        let orig_b = rp.drag.original[b_i] * avail_w;
        let pair_px = orig_a + orig_b;
        let lo, hi, _, fl_b = pair_bounds(panes, a_i, b_i, pair_px, floor_scale);

        if ui.key_pressed_named("Escape") {
            copy_f32_arr(rp.shares, rp.drag.original);
            copy_f32_arr(rp.restore, rp.drag.restore_snapshot);
            let _ = kui::end_drag(rp.drag.tracker);
            rp.drag.cancelled_eid = did;
            ui.dragging_eid = 0;
            rp.drag.active = false;
            rp.drag.has_rubber = false;
            rp.drag.index = -1;
        } else if ui.dragging_eid == did {
            let dx = ui.mouse_pos.x - rp.drag.start_x;
            if abs(dx) > 2.0 { rp.drag.moved = true; }
            if abs(ui.mouse_pos.x - rp.drag.last_move_x) > 0.5 {
                rp.drag.last_move_x = ui.mouse_pos.x;
                rp.drag.last_move_time = kui_ui::now_secs();
            }
            kui::update_drag(rp.drag.tracker, ui.mouse_pos.x);
            if rp.drag.moved {
                let raw = orig_a + dx;
                if panes[a_i].collapsible && raw < lo - 36.0 {
                    if rp.drag.original[a_i] > 0.001 {
                        rp.restore[a_i] = rp.drag.original[a_i];
                    }
                    rp.shares[a_i] = 0.0;
                    rp.shares[b_i] = pair_px / avail_w;
                    rp.drag.has_rubber = false;
                } else if panes[b_i].collapsible && raw > hi + 36.0 {
                    if rp.drag.original[b_i] > 0.001 {
                        rp.restore[b_i] = rp.drag.original[b_i];
                    }
                    rp.shares[a_i] = pair_px / avail_w;
                    rp.shares[b_i] = 0.0;
                    rp.drag.has_rubber = false;
                } else if raw < lo {
                    // Rubber-band visual only: keep committed share clamped at >= lo so mouse-up snaps back!
                    let vis_a = kui_ui::clampf(lo - rubber(lo - raw), 0.0, pair_px);
                    rp.drag.has_rubber = true;
                    rp.drag.rubber_a = vis_a;
                    rp.drag.rubber_b = pair_px - vis_a;
                    rp.shares[a_i] = lo / avail_w;
                    rp.shares[b_i] = (pair_px - lo) / avail_w;
                } else if raw > hi {
                    let vis_a = kui_ui::clampf(hi + rubber(raw - hi), 0.0, pair_px);
                    rp.drag.has_rubber = true;
                    rp.drag.rubber_a = vis_a;
                    rp.drag.rubber_b = pair_px - vis_a;
                    rp.shares[a_i] = hi / avail_w;
                    rp.shares[b_i] = (pair_px - hi) / avail_w;
                } else {
                    rp.drag.has_rubber = false;
                    rp.shares[a_i] = raw / avail_w;
                    rp.shares[b_i] = (pair_px - raw) / avail_w;
                }
            }
        } else {
            // Mouse released: commit 80ms fling projection & snap back out of rubber-band zone.
            var vel = kui::end_drag(rp.drag.tracker);
            if rp.drag.last_move_time >= 0.0 && (kui_ui::now_secs() - rp.drag.last_move_time) > 0.08 {
                vel = 0.0;
            }
            if rp.drag.moved {
                let dx = ui.mouse_pos.x - rp.drag.start_x;
                let fling = kui_ui::clampf(vel * 0.075, -150.0, 150.0);
                let proj = orig_a + dx + fling;
                let col_a = max(lo * 0.5, 40.0);
                let col_b = max(fl_b * 0.5, 40.0);
                var final_a = kui_ui::clampf(proj, lo, hi);
                if panes[a_i].collapsible && proj < col_a && proj < lo {
                    if orig_a > 0.1 {
                        rp.restore[a_i] = max(rp.drag.original[a_i], lo / avail_w);
                    }
                    final_a = 0.0;
                } else if panes[b_i].collapsible && (pair_px - proj) < col_b && proj > hi {
                    if orig_b > 0.1 {
                        rp.restore[b_i] = max(rp.drag.original[b_i], fl_b / avail_w);
                    }
                    final_a = pair_px;
                }
                rp.shares[a_i] = final_a / avail_w;
                rp.shares[b_i] = (pair_px - final_a) / avail_w;
                rp.pending_layout = true;
                rp.suppress_click_idx = di;
            }
            rp.drag.active = false;
            rp.drag.has_rubber = false;
            rp.drag.index = -1;
        }
    }

    // 2. Per-divider start drag, double-click reset, collapsed-only click restore, and keyboard controls.
    var di: i64 = 0;
    while di + 1 < n {
        let did = divider_id(rp.id_str, di);
        let a_i = di;
        let b_i = di + 1;
        let pair_px = (rp.shares[a_i] + rp.shares[b_i]) * avail_w;
        let lo, hi, _, fl_b = pair_bounds(panes, a_i, b_i, pair_px, floor_scale);

        if !rp.drag.active && ui.dragging_eid == did && rp.drag.cancelled_eid != did {
            rp.drag.active = true;
            rp.drag.index = di;
            rp.drag.start_x = ui.drag_start.x;
            rp.drag.moved = false;
            rp.drag.has_rubber = false;
            copy_f32_arr(rp.drag.original, rp.shares);
            copy_f32_arr(rp.drag.restore_snapshot, rp.restore);
            rp.drag.last_move_x = ui.mouse_pos.x;
            rp.drag.last_move_time = kui_ui::now_secs();
            kui::begin_drag(rp.drag.tracker, ui.mouse_pos.x);
            let dx = ui.mouse_pos.x - rp.drag.start_x;
            if abs(dx) > 2.0 {
                rp.drag.moved = true;
                let orig_a = rp.drag.original[a_i] * avail_w;
                let raw = orig_a + dx;
                if raw >= lo && raw <= hi {
                    rp.shares[a_i] = raw / avail_w;
                    rp.shares[b_i] = (pair_px - raw) / avail_w;
                }
            }
        } else if ui.double_clicked_eid == did {
            rp.reset_layout();
            rp.suppress_click_idx = di;
        } else if ui.was_clicked_pointer(did) && di != rp.suppress_click_idx {
            // Plain click ONLY restores an already-collapsed adjacent pane (never collapses an open pane).
            if rp.shares[a_i] <= 0.001 && panes[a_i].collapsible {
                let rest = kui_ui::clampf(rp.restore[a_i] * avail_w, lo, hi);
                rp.shares[a_i] = rest / avail_w;
                rp.shares[b_i] = (pair_px - rest) / avail_w;
                rp.pending_layout = true;
            } else if rp.shares[b_i] <= 0.001 && panes[b_i].collapsible {
                let rest_b = kui_ui::clampf(rp.restore[b_i] * avail_w, fl_b, max(fl_b, pair_px - lo));
                rp.shares[b_i] = rest_b / avail_w;
                rp.shares[a_i] = (pair_px - rest_b) / avail_w;
                rp.pending_layout = true;
            }
            ui.set_focus(did, false);
        } else if !rp.drag.active && ui.is_focused(did) {
            let cur_a = rp.shares[a_i] * avail_w;
            var enter_pressed = false;
            var left_pressed = false;
            var right_pressed = false;
            var home_pressed = false;
            var end_pressed = false;
            var shift_held = false;
            var ei: i64 = 0;
            while ei < ui.events.len {
                let item = ui.events[ei];
                if item.kind == kui_ui::UiEventKind.KeyDown {
                    let kn = ui.event_key_name(item);
                    if kn == "Return" || kn == "Enter" { enter_pressed = true; }
                    else if kn == "Left" { left_pressed = true; shift_held = item.shift; }
                    else if kn == "Right" { right_pressed = true; shift_held = item.shift; }
                    else if kn == "Home" { home_pressed = true; }
                    else if kn == "End" { end_pressed = true; }
                }
                ei += 1;
            }

            if enter_pressed {
                // Enter toggles collapse/restore on the collapsible adjacent pane.
                if panes[a_i].collapsible {
                    if rp.shares[a_i] <= 0.001 {
                        let rest = kui_ui::clampf(rp.restore[a_i] * avail_w, lo, hi);
                        rp.shares[a_i] = rest / avail_w;
                        rp.shares[b_i] = (pair_px - rest) / avail_w;
                    } else {
                        rp.restore[a_i] = rp.shares[a_i];
                        rp.shares[a_i] = 0.0;
                        rp.shares[b_i] = pair_px / avail_w;
                    }
                    rp.pending_layout = true;
                } else if panes[b_i].collapsible {
                    if rp.shares[b_i] <= 0.001 {
                        let rest_b = kui_ui::clampf(rp.restore[b_i] * avail_w, fl_b, max(fl_b, pair_px - lo));
                        rp.shares[b_i] = rest_b / avail_w;
                        rp.shares[a_i] = (pair_px - rest_b) / avail_w;
                    } else {
                        rp.restore[b_i] = rp.shares[b_i];
                        rp.shares[b_i] = 0.0;
                        rp.shares[a_i] = pair_px / avail_w;
                    }
                    rp.pending_layout = true;
                }
            } else {
                let step: f32 = if shift_held { 64.0 } else { 16.0 };
                var next_a = cur_a;
                if left_pressed {
                    if cur_a <= 0.1 {
                        next_a = 0.0;
                    } else if cur_a <= lo + 0.5 && panes[a_i].collapsible {
                        next_a = 0.0;
                    } else {
                        next_a = kui_ui::clampf(cur_a - step, lo, hi);
                    }
                } else if right_pressed {
                    if cur_a >= pair_px - 0.1 {
                        next_a = pair_px;
                    } else if cur_a <= 0.1 {
                        next_a = lo;
                    } else if cur_a >= hi - 0.5 && panes[b_i].collapsible {
                        next_a = pair_px;
                    } else {
                        next_a = kui_ui::clampf(cur_a + step, lo, hi);
                    }
                } else if home_pressed {
                    next_a = lo;
                } else if end_pressed {
                    next_a = hi;
                }

                if abs(next_a - cur_a) > 0.1 {
                    if next_a <= 0.01 && rp.shares[a_i] > 0.001 { rp.restore[a_i] = rp.shares[a_i]; }
                    if next_a >= pair_px - 0.01 && rp.shares[b_i] > 0.001 { rp.restore[b_i] = rp.shares[b_i]; }
                    rp.shares[a_i] = next_a / avail_w;
                    rp.shares[b_i] = (pair_px - next_a) / avail_w;
                    rp.pending_layout = true;
                }
            }
        }
        di += 1;
    }

    // 3. Spring smooth animated pane widths (0.32s settle; instant during drag or rubber-band).
    var anim_w: f32[..8] = [];
    anim_w.resize(n, 0.0);
    var anim_active = false;
    var widths_settled = true;
    var pi: i64 = 0;
    while pi < n {
        var target = rp.shares[pi] * avail_w;
        if rp.drag.active && rp.drag.has_rubber {
            if pi == rp.drag.index { target = rp.drag.rubber_a; }
            else if pi == rp.drag.index + 1 { target = rp.drag.rubber_b; }
        }
        if !rp.initialized {
            rp.widths[pi].reset(target);
        } else if rp.drag.active {
            rp.widths[pi].reset(target);
        } else {
            rp.widths[pi].duration(target, 0.32, rm);
        }
        let w_raw, wa = rp.widths[pi].value(rm);
        anim_w[pi] = max(0.0, w_raw);
        if wa {
            anim_active = true;
            widths_settled = false;
        }
        pi += 1;
    }
    rp.initialized = true;

    // Emit LayoutChanged once after animation settles and drag is inactive.
    var ev = build_layout_event(rp, false);
    if rp.pending_layout && !rp.drag.active && widths_settled {
        rp.pending_layout = false;
        ev = build_layout_event(rp, true);
    }

    // 4. Build pane boxes + 1px divider seams.
    var group = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(rp.label)
        .relative()
        .size_full()
        .overflow_hidden()
        .flex_row();

    var offset_x: f32 = 0.0;
    var grip_x: f32[..8] = [];
    grip_x.resize(max(0, n - 1), 0.0);

    var gi: i64 = 0;
    while gi < n {
        let w_i = anim_w[gi];
        var pane_box = kui_ui::div(ui)
            .id_u64(pane_id(rp.id_str, gi))
            .flex_none()
            .w(w_i)
            .h_full()
            .overflow_hidden();
        if w_i > 0.1 {
            let eff_min = panes[gi].min_px * floor_scale;
            let content_w = max(w_i, eff_min);
            let op = kui_ui::clamp01(w_i / max(1.0, eff_min));
            let inner_el = if panes[gi].content_idx >= 0 {
                kui_ui::El { idx: panes[gi].content_idx, ui: ui }
            } else {
                render_story_pane_content(ui, gi, panes[gi].label, w_i, gi == 0 || gi == n - 1)
            };
            pane_box = pane_box.child(
                kui_ui::div(ui)
                    .w(content_w)
                    .h_full()
                    .opacity(op)
                    .child(inner_el)
            );
        }
        group = group.child(pane_box);
        offset_x += w_i;

        if gi + 1 < n {
            grip_x[gi] = offset_x;
            let collapsed = rp.shares[gi] <= 0.001 || rp.shares[gi + 1] <= 0.001;
            var line_el = kui_ui::div(ui).w(1.0).h_full().flex_none();
            if !collapsed { line_el = line_el.bg(p.line); }
            group = group.child(line_el);
            offset_x += 1.0;
        }
        gi += 1;
    }

    // 5. Floating divider hit targets, smooth hover grip pills (0.0 -> 1.0), rotated chevron restore handles, and Splitter ARIA.
    let half_pi: f32 = (PI as f32) * 0.5;
    var hi_i: i64 = 0;
    while hi_i + 1 < n {
        let did = divider_id(rp.id_str, hi_i);
        let collapsed = rp.shares[hi_i] <= 0.001 || rp.shares[hi_i + 1] <= 0.001;
        let active = (rp.drag.active && rp.drag.index == hi_i) || ui.is_hovered(did) || ui.is_focused(did);

        rp.hover_slides[hi_i].duration(if active { 1.0 } else { 0.0 }, 0.16, rm);
        let h_raw, h_act = rp.hover_slides[hi_i].value(rm);
        if h_act { anim_active = true; }
        let strength = kui_ui::clamp01(h_raw);

        let outer: f32 = if collapsed { 30.0 } else { 6.0 };
        let hit_w = 1.0 + 2.0 * outer;
        let left_pos = kui_ui::clampf(grip_x[hi_i] - outer, 0.0, max(0.0, container_w - hit_w));

        let pct = round(kui_ui::clampf(rp.shares[hi_i] * 100.0, 0.0, 100.0));
        let pct_txt = str(pct as i64, "%");

        var grip = kui_ui::div(ui)
            .id_u64(did)
            .role(kgpui::Role.Splitter)
            .aria_label(panes[hi_i].label)
            .aria_min_numeric_value(0.0)
            .aria_max_numeric_value(100.0)
            .aria_numeric_value(pct)
            .aria_value(pct_txt)
            .tab_index(0)
            .absolute()
            .top(0.0)
            .bottom(0.0)
            .left(left_pos)
            .w(hit_w)
            .flex_row()
            .items_center()
            .justify_center()
            .cursor_ew_resize()
            .focus_ring(p.focus);

        if collapsed {
            let is_left_collapsed = rp.shares[hi_i] <= 0.001;
            let shift_x: f32 = if is_left_collapsed { 12.0 } else { -12.0 };
            let angle: f32 = if is_left_collapsed { -half_pi } else { half_pi };
            grip = grip.child(
                kui_ui::div(ui)
                    .relative()
                    .left(shift_x)
                    .w(18.0)
                    .h(40.0)
                    .rounded(r)
                    .bg(p.panel)
                    .border_1()
                    .border_color(p.line)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(kui::glyph_chevron_rotated(ui, 12.0, p.ink, angle))
            );
        } else {
            let bar_h = 19.0 + 13.0 * strength;
            grip = grip.child(
                kui_ui::div(ui)
                    .w(4.0)
                    .h(bar_h)
                    .rounded_full()
                    .bg(p.secondary)
                    .opacity(strength)
            );
        }
        group = group.child(grip);
        hi_i += 1;
    }

    if anim_active { ui.request_animation_frame(); }

    return group, ev;
}

fn default_story_panes(ui: const kui_ui::Ui&) -> Pane[3] {
    [
        pane("sidebar", kui::tr(ui, "Sidebar", "侧栏"), 0.24).with_limits(80.0).with_collapsible(true),
        pane("content", kui::tr(ui, "Content", "内容"), 0.46).with_limits(120.0),
        pane("details", kui::tr(ui, "Details", "详情"), 0.30).with_limits(80.0).with_collapsible(true),
    ]
}

// Backwards-compatible framed 3-pane helper.
fn render(rp: ResizablePanels&, ui: kui_ui::Ui&, frame_w: f32, frame_h: f32) -> kui_ui::El, LayoutChanged {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let panes = default_story_panes(ui);
    let inner, ev = rp.render_panes(ui, panes, max(1.0, frame_w - 4.0));
    let shell = kui_ui::div(ui)
        .w(frame_w)
        .max_w(522.0)
        .h(frame_h)
        .p(1.0)
        .rounded(r)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .overflow_hidden()
        .child(inner);
    return shell, ev;
}

var demo_slots: ResizablePanels[24] = [
    ResizablePanels { id_str: "workspace-layout", label: "Three panes", .. };
    24
];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let sid = kui_ui::eid_hash("demo:resizable-panels");
    let slot_idx = if ui.preview_slot >= 0 && ui.preview_slot < 24 { ui.preview_slot } else { 0 };
    let slot .= demo_slots[slot_idx];

    let panes = default_story_panes(ui);
    let lbl = kui::tr(ui, "Three panes", "三个面板");
    var need_init = false;
    {
        let rs .= ui.state_of(sid);
        if !rs.initialized {
            rs.initialized = true;
            need_init = true;
        }
    }
    if need_init {
        slot = with_panes("workspace-layout", lbl, panes);
    }
    slot.label = lbl;

    let frame_w = min(522.0, max(1.0, ui.viewport_w - 32.0));
    let inner, _ = slot.render_panes(ui, panes, max(1.0, frame_w - 4.0));

    kui_ui::div(ui)
        .w(frame_w)
        .max_w(522.0)
        .h(320.0)
        .p(1.0)
        .rounded(r)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .overflow_hidden()
        .child(inner)
}
