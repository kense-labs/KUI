// MultiRegionFailover — Isometric 3D region failover topology diagram, live health checks & 6-stage simulator.
// Direct pure-K port of upstream KUI `registry/src/components/multi_region_failover.rs`
// and `apps/story/src/extra_story/charts.rs` ("multi-region-failover").

namespace kui_multi_region_failover;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.path;
import engine.draw;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import foundation.init;
import primitives.control;
import primitives.family;

enum RegionHealth {
    Healthy,
    Degraded,
    Unhealthy,
    Recovering,
}

enum FailoverPhase {
    Balanced,
    Degraded,
    Shifting,
    Secondary,
    Recovering,
    Rebalancing,
}

fn phase_index(ph: FailoverPhase) -> i64 {
    match ph {
        Balanced => 0,
        Degraded => 1,
        Shifting => 2,
        Secondary => 3,
        Recovering => 4,
        Rebalancing => 5,
    }
}

fn phase_at(i: i64) -> FailoverPhase {
    if i <= 0 { return FailoverPhase.Balanced; }
    if i == 1 { return FailoverPhase.Degraded; }
    if i == 2 { return FailoverPhase.Shifting; }
    if i == 3 { return FailoverPhase.Secondary; }
    if i == 4 { return FailoverPhase.Recovering; }
    FailoverPhase.Rebalancing
}

struct FailoverSnapshot {
    phase: FailoverPhase = FailoverPhase.Balanced,
    primary: const u8[:] = "East region",
    secondary: const u8[:] = "West region",
    primary_health: RegionHealth = RegionHealth.Healthy,
    secondary_health: RegionHealth = RegionHealth.Healthy,
    primary_share: f32 = 0.5,
    requests_per_second: f32 = 0.0,
    failed_checks: i64 = 0,
    passed_checks: i64 = 0,
}

fn snapshot_new(primary: const u8[:], secondary: const u8[:]) -> FailoverSnapshot {
    FailoverSnapshot {
        phase: FailoverPhase.Balanced,
        primary: primary,
        secondary: secondary,
        primary_health: RegionHealth.Healthy,
        secondary_health: RegionHealth.Healthy,
        primary_share: 0.5,
        requests_per_second: 0.0,
        failed_checks: 0,
        passed_checks: 0,
    }
}

fn snapshot_share(s: FailoverSnapshot) -> f32 {
    if is_finite(s.primary_share) {
        return kui_ui::clamp01(s.primary_share);
    }
    0.0
}

fn snapshot_rate(s: FailoverSnapshot) -> f32 {
    if is_finite(s.requests_per_second) && s.requests_per_second > 0.0 {
        return s.requests_per_second;
    }
    0.0
}

struct FailoverRequest {
    id: i64 = 0,
    phase: FailoverPhase = FailoverPhase.Balanced,
    emitted: bool = false,
}

struct MultiRegionFailover {
    id_str: const u8[:],
    snapshot: FailoverSnapshot = FailoverSnapshot {},
    weight: kui_ui::Slide = kui_ui::Slide {},
    visible: bool = true,
    motion: bool = true,
    clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    next_id: i64 = 0,
    has_pending: bool = false,
    pending_id: i64 = 0,
    pending_phase: FailoverPhase = FailoverPhase.Balanced,
    has_failed: bool = false,
    failed_phase: FailoverPhase = FailoverPhase.Balanced,
    failed_message: u8[..128] = [],
    last_request: FailoverRequest = FailoverRequest {},
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn is_reduced(ui: const kui_ui::Ui&) -> bool {
    kui::disabled_motion() || ui.reduced_motion
}

fn key_activates(ui: const kui_ui::Ui&, eid: u64) -> bool {
    let key_act = ui.is_focused(eid)
        && (ui.key_pressed_named("Return")
            || ui.key_pressed_named("Enter")
            || ui.key_pressed_named("Space")
            || ui.key_pressed_named(" "));
    ui.was_clicked(eid) || (key_act && !ui.was_clicked_keyboard(eid))
}

fn eid_ci(p: u64, name: const u8[:], i: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_child(p, name), i)
}

fn new_with_snapshot(id_str: const u8[:], snapshot: FailoverSnapshot) -> MultiRegionFailover {
    let sh = snapshot_share(snapshot);
    MultiRegionFailover {
        id_str: id_str,
        snapshot: snapshot,
        weight: kui_ui::slide_new(sh),
        visible: true,
        motion: true,
        clock: kui_ui::phase_clock_new(),
        next_id: 0,
        has_pending: false,
        pending_id: 0,
        pending_phase: FailoverPhase.Balanced,
        has_failed: false,
        failed_phase: FailoverPhase.Balanced,
        failed_message: [],
        last_request: FailoverRequest {},
    }
}

fn new(id_str: const u8[:]) -> MultiRegionFailover {
    var snap = snapshot_new("East region", "West region");
    snap.requests_per_second = 12000.0;
    new_with_snapshot(id_str, snap)
}

fn set_visible(f: MultiRegionFailover&, visible: bool) {
    if f.visible != visible {
        f.visible = visible;
        f.clock.restart(false);
    }
}

fn set_motion(f: MultiRegionFailover&, enabled: bool) {
    if f.motion != enabled {
        f.motion = enabled;
        f.clock.restart(false);
    }
}

fn set_snapshot(f: MultiRegionFailover&, snapshot: FailoverSnapshot, reduced: bool = false) {
    f.weight.duration(snapshot_share(snapshot), 0.6, reduced);
    f.snapshot = snapshot;
}

fn request_phase(f: MultiRegionFailover&, phase: FailoverPhase) {
    if f.has_pending || (f.snapshot.phase == phase && !f.has_failed) {
        return;
    }
    f.next_id = f.next_id + 1;
    f.has_failed = false;
    f.failed_message.resize(0);
    f.has_pending = true;
    f.pending_id = f.next_id;
    f.pending_phase = phase;
    f.last_request = FailoverRequest { id: f.next_id, phase: phase, emitted: true };
}

fn resolve_ok(f: MultiRegionFailover&, id: i64, snapshot: FailoverSnapshot, reduced: bool = false) {
    if !f.has_pending || f.pending_id != id { return; }
    f.has_pending = false;
    set_snapshot(f, snapshot, reduced);
}

fn resolve_err(f: MultiRegionFailover&, id: i64, message: const u8[:]) {
    if !f.has_pending || f.pending_id != id { return; }
    let ph = f.pending_phase;
    f.has_pending = false;
    f.has_failed = true;
    f.failed_phase = ph;
    f.failed_message.resize(0);
    let tk = min(message.len, 128);
    if tk > 0 { f.failed_message.append(message[0..tk]); }
}

fn health_label(ui: const kui_ui::Ui&, h: RegionHealth) -> const u8[:] {
    match h {
        Healthy => kui::tr(ui, "Healthy", "正常"),
        Degraded => kui::tr(ui, "Degraded", "性能下降"),
        Unhealthy => kui::tr(ui, "Unavailable", "不可用"),
        Recovering => kui::tr(ui, "Recovering", "恢复中"),
    }
}

fn phase_label(ui: const kui_ui::Ui&, i: i64) -> const u8[:] {
    match i {
        0 => kui::tr(ui, "Balanced", "均衡"),
        1 => kui::tr(ui, "Degraded", "降级"),
        2 => kui::tr(ui, "Fail over", "故障切换"),
        3 => kui::tr(ui, "One region", "单区域"),
        4 => kui::tr(ui, "Recover", "恢复"),
        _ => kui::tr(ui, "Rebalance", "重新均衡"),
    }
}

fn draw_iso_cube(dl: kui_ui::DrawList&, cx: f32, cy: f32, width: f32, tint: kgpui::Hsla, p: kui::Paint) {
    let nx = cx;                let ny = cy - 0.25 * width;
    let wx = cx - 0.5 * width;  let wy = cy;
    let sx = cx;                let sy = cy + 0.25 * width;
    let ex = cx + 0.5 * width;  let ey = cy;
    let bwx = cx - 0.5 * width; let bwy = cy + 0.24 * width;
    let bsx = cx;               let bsy = cy + 0.49 * width;
    let bex = cx + 0.5 * width; let bey = cy + 0.24 * width;
    let stroke_c = p.line.blend(tint.opacity(0.36));

    // Left face
    var f1 = kui_ui::PathBuilder { .. };
    f1.move_to(kgpui::Point { x: wx, y: wy });
    f1.line_to(kgpui::Point { x: sx, y: sy });
    f1.line_to(kgpui::Point { x: bsx, y: bsy });
    f1.line_to(kgpui::Point { x: bwx, y: bwy });
    f1.close();
    f1.fill_into(dl, p.tray.blend(tint.opacity(0.16)));
    f1.stroke_into(dl, 1.0, stroke_c, true);

    // Right face
    var f2 = kui_ui::PathBuilder { .. };
    f2.move_to(kgpui::Point { x: sx, y: sy });
    f2.line_to(kgpui::Point { x: ex, y: ey });
    f2.line_to(kgpui::Point { x: bex, y: bey });
    f2.line_to(kgpui::Point { x: bsx, y: bsy });
    f2.close();
    f2.fill_into(dl, p.panel.blend(tint.opacity(0.23)));
    f2.stroke_into(dl, 1.0, stroke_c, true);

    // Top face
    var f3 = kui_ui::PathBuilder { .. };
    f3.move_to(kgpui::Point { x: nx, y: ny });
    f3.line_to(kgpui::Point { x: ex, y: ey });
    f3.line_to(kgpui::Point { x: sx, y: sy });
    f3.line_to(kgpui::Point { x: wx, y: wy });
    f3.close();
    f3.fill_into(dl, p.panel.blend(tint.opacity(0.08)));
    f3.stroke_into(dl, 1.0, stroke_c, true);

    // Center beacon dot (r = 3.4 exact Rust radius)
    var dot = kui_ui::PathBuilder { .. };
    dot.add_circle(cx, cy, 3.4, 12);
    dot.fill_into(dl, tint);
}

fn draw_curve_edge(
    dl: kui_ui::DrawList&,
    ax: f32, ay: f32,
    bx: f32, by: f32,
    color: kgpui::Hsla,
    line_c: kgpui::Hsla,
    moving: bool,
    age: f32,
) {
    var pb = kui_ui::PathBuilder { .. };
    var i: i64 = 0;
    while i <= 36 {
        let t = (i as f32) / 36.0;
        let f = t * t * (3.0 - 2.0 * t);
        let qx = ax + (bx - ax) * t;
        let qy = ay + (by - ay) * f;
        if i == 0 {
            pb.move_to(kgpui::Point { x: qx, y: qy });
        } else {
            pb.line_to(kgpui::Point { x: qx, y: qy });
        }
        i += 1;
    }
    pb.stroke_into(dl, 1.5, line_c.blend(color.opacity(0.45)), true);

    if moving {
        i = 0;
        while i < 5 {
            let raw = age * 0.24 + (i) / 5.0;
            let t = raw - floor(raw);
            let f = t * t * (3.0 - 2.0 * t);
            let qx = ax + (bx - ax) * t;
            let qy = ay + (by - ay) * f;
            var dot = kui_ui::PathBuilder { .. };
            dot.add_circle(qx, qy, 2.5, 12);
            dot.fill_into(dl, color);
            i += 1;
        }
    }
}

fn diagram_canvas(
    ui: kui_ui::Ui&,
    w: f32,
    h: f32,
    narrow: bool,
    weight: f32,
    h0: RegionHealth,
    h1: RegionHealth,
    moving: bool,
    age: f32,
    p: kui::Paint,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    let ux = (if narrow { 0.50 } else { 0.08 }) * w;
    let uy = (if narrow { 0.17 } else { 0.50 }) * h;
    let bx = (if narrow { 0.50 } else { 0.36 }) * w;
    let by = (if narrow { 0.43 } else { 0.50 }) * h;
    let ax = (if narrow { 0.25 } else { 0.78 }) * w;
    let ay = (if narrow { 0.76 } else { 0.25 }) * h;
    let zx = (if narrow { 0.75 } else { 0.78 }) * w;
    let zy = (if narrow { 0.76 } else { 0.75 }) * h;

    // Exact Rust: all 3 edges draw 5 moving dots (using p.line when inactive)
    draw_curve_edge(dl, ux, uy, bx, by, p.bright, p.line, moving, age);
    draw_curve_edge(dl, bx, by, ax, ay, if weight > 0.01 { p.bright } else { p.line }, p.line, moving, age);
    draw_curve_edge(dl, bx, by, zx, zy, if weight < 0.99 { p.bright } else { p.line }, p.line, moving, age);

    let c0 = match h0 {
        Unhealthy => p.danger,
        Degraded => p.faint,
        Recovering => p.faint,
        Healthy => p.success,
    };
    let c1 = match h1 {
        Unhealthy => p.danger,
        Degraded => p.faint,
        Recovering => p.faint,
        Healthy => p.success,
    };

    let fp_small = kui_ui::clampf(w * 0.23, 48.0, 140.0);
    let fp_large = kui_ui::clampf(w * 0.32, 48.0, 140.0);
    draw_iso_cube(dl, ux, uy, fp_small, p.bright, p);
    draw_iso_cube(dl, bx, by, fp_small, p.bright, p);
    draw_iso_cube(dl, ax, ay, fp_large, c0, p);
    draw_iso_cube(dl, zx, zy, fp_large, c1, p);

    kui_ui::canvas_el(ui, w, h, dl.vertices)
}

fn split_side(
    ui: kui_ui::Ui&,
    name: const u8[:],
    percent: f32,
    rate: f32,
    is_end: bool,
    compact: bool,
    p: kui::Paint,
) -> kui_ui::El {
    let pct_s = str(round(percent) as i64, "%");
    let rps_s = str(round(rate) as i64, "/s");
    let lbl_el = kui_ui::div(ui)
        .min_w(0.0)
        .truncate()
        .child(kui_ui::text_el(ui, name).text_size(14.0).line_height(20.0).text_color(p.secondary).whitespace_nowrap());
    let pct_el = kui_ui::div(ui)
        .min_w(32.0)
        .flex_none()
        .child(kui_ui::text_el(ui, pct_s).text_size(14.0).line_height(20.0).font_medium().text_color(p.ink).whitespace_nowrap());
    let rps_el = kui_ui::text_el(ui, rps_s)
        .flex_none()
        .text_size(12.0)
        .line_height(18.0)
        .text_color(p.faint)
        .whitespace_nowrap();

    var metrics = kui_ui::div(ui).flex_row().items_center().gap(6.0);
    if is_end && !compact {
        metrics = metrics.child(rps_el).child(pct_el);
    } else {
        metrics = metrics.child(pct_el).child(rps_el);
    }

    var wrap = kui_ui::div(ui).flex_1().min_w(0.0).gap(if compact { 2.0 } else { 8.0 });
    if compact {
        wrap = wrap.flex_col();
        if is_end { wrap = wrap.items_end(); }
        wrap = wrap.child(lbl_el).child(metrics);
    } else {
        wrap = wrap.flex_row().items_end();
        if is_end {
            wrap = wrap.justify_end().child(metrics).child(lbl_el);
        } else {
            wrap = wrap.child(lbl_el).child(metrics);
        }
    }
    wrap
}

fn render(f: MultiRegionFailover&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let reduced = is_reduced(ui);
    let sid = kui_ui::eid_hash(f.id_str);
    let diag_eid = kui_ui::eid_child(sid, "failover-diagram");
    let steps_eid = kui_ui::eid_child(sid, "failover-steps");
    let retry_id = kui_ui::eid_child(sid, "failover-retry");
    let motion_id = kui_ui::eid_child(sid, "failover-motion");

    f.last_request.emitted = false;
    let busy = f.has_pending;
    let cur_phase_idx = phase_index(f.snapshot.phase);

    // Handle keyboard navigation on #failover-steps
    if ui.is_focused(steps_eid) && !busy {
        var next_i: i64 = -1;
        if ui.key_pressed_named("Left") { next_i = max(0, cur_phase_idx - 1); }
        else if ui.key_pressed_named("Right") { next_i = min(5, cur_phase_idx + 1); }
        else if ui.key_pressed_named("Home") { next_i = 0; }
        else if ui.key_pressed_named("End") { next_i = 5; }
        if next_i >= 0 {
            request_phase(f, phase_at(next_i));
        }
    }

    // Handle clicks & keyboard activation on 6 phase steps, Retry, and Motion toggle
    var si: i64 = 0;
    while si < 6 {
        let step_id = eid_ci(sid, "failover-step", si);
        if key_activates(ui, step_id) {
            request_phase(f, phase_at(si));
        }
        si += 1;
    }
    if key_activates(ui, retry_id) && f.has_failed {
        request_phase(f, f.failed_phase);
    }
    if !reduced && key_activates(ui, motion_id) {
        set_motion(f, !f.motion);
    }

    // Weight spring (0.6s) + flow animation clock (with request_animation_frame!)
    let snap = f.snapshot;
    let w_val, w_act = f.weight.value(reduced);
    let weight = kui_ui::clamp01(w_val);
    let moving = f.visible && f.motion && !reduced;
    var age: f32 = 0.0;
    if moving {
        if f.clock.start_secs < 0.0 {
            f.clock.restart(false);
        }
        age = f.clock.age(false);
        ui.request_animation_frame();
    } else if w_act && f.visible {
        ui.request_animation_frame();
    }

    let rate = snapshot_rate(snap);
    let failed_c = max(0, min(3, snap.failed_checks));
    let passed_c = max(0, min(3, snap.passed_checks));
    let h0_str = health_label(ui, snap.primary_health);
    let h1_str = health_label(ui, snap.secondary_health);

    let diag_b = ui.bounds_of(diag_eid);
    let fallback_w = min(1048.0, max(200.0, ui.viewport_w - 48.0));
    let stage_w: f32 = if diag_b.size.width > 1.0 { diag_b.size.width } else { fallback_w };
    let narrow = stage_w > 0.0 && stage_w < 640.0;
    let compact = stage_w > 0.0 && stage_w < 440.0;
    let stage_h: f32 = if narrow {
        kui_ui::clampf(stage_w * 1.46, 370.0, 790.0)
    } else if stage_w > 1.0 {
        stage_w * 0.62
    } else {
        460.0
    };

    let diag_aria = str(
        phase_label(ui, cur_phase_idx),
        ": ",
        snap.primary,
        " ",
        round(weight * 100.0) as i64,
        "% ",
        h0_str,
        ", ",
        snap.secondary,
        " ",
        round((1.0 - weight) * 100.0) as i64,
        "% ",
        h1_str,
        ". ",
        kui::tr(ui, "Failed checks", "失败检查"),
        " ",
        failed_c,
        " / 3. ",
        kui::tr(ui, "Passed checks", "通过检查"),
        " ",
        passed_c,
        " / 3.",
    );

    let diagram = kui_ui::div(ui)
        .id_u64(diag_eid)
        .role(kgpui::Role.Image)
        .aria_label(diag_aria)
        .relative()
        .w_full()
        .h(stage_h)
        .child(diagram_canvas(ui, stage_w, stage_h, narrow, weight, snap.primary_health, snap.secondary_health, moving, age, p))
        .child(
            kui_ui::div(ui)
                .absolute()
                .left((if narrow { 0.25 } else { 0.01 }) * stage_w)
                .w((if narrow { 0.50 } else { 0.14 }) * stage_w)
                .top((if narrow { 0.05 } else { 0.66 }) * stage_h)
                .flex_row()
                .justify_center()
                .child(kui_ui::text_el(ui, kui::tr(ui, "Users", "用户")).text_size(12.0).line_height(17.0).text_color(p.secondary)),
        )
        .child(
            kui_ui::div(ui)
                .absolute()
                .left((if narrow { 0.25 } else { 0.22 }) * stage_w)
                .w((if narrow { 0.50 } else { 0.28 }) * stage_w)
                .top((if narrow { 0.54 } else { 0.66 }) * stage_h)
                .flex_row()
                .justify_center()
                .child(kui_ui::text_el(ui, kui::tr(ui, "Balancer", "负载均衡")).text_size(12.0).line_height(17.0).text_color(p.secondary)),
        )
        .child(
            kui_ui::div(ui)
                .absolute()
                .left((if narrow { 0.01 } else { 0.56 }) * stage_w)
                .w((if narrow { 0.48 } else { 0.44 }) * stage_w)
                .top((if narrow { 0.89 } else { 0.44 }) * stage_h)
                .flex_col()
                .items_center()
                .child(kui_ui::text_el(ui, snap.primary).text_size(12.0).line_height(17.0).text_color(p.secondary).truncate())
                .child(kui_ui::text_el(ui, h0_str).text_size(12.0).line_height(17.0).text_color(p.secondary).truncate()),
        )
        .child(
            kui_ui::div(ui)
                .absolute()
                .left((if narrow { 0.51 } else { 0.56 }) * stage_w)
                .w((if narrow { 0.48 } else { 0.44 }) * stage_w)
                .top((if narrow { 0.89 } else { 0.91 }) * stage_h)
                .flex_col()
                .items_center()
                .child(kui_ui::text_el(ui, snap.secondary).text_size(12.0).line_height(17.0).text_color(p.secondary).truncate())
                .child(kui_ui::text_el(ui, h1_str).text_size(12.0).line_height(17.0).text_color(p.secondary).truncate()),
        );

    let checks_buf = str(
        kui::tr(ui, "Failed checks", "失败检查"),
        " ",
        failed_c,
        "/3 · ",
        kui::tr(ui, "Passed checks", "通过检查"),
        " ",
        passed_c,
        "/3",
    );

    // 6-stage interactive step buttons (borderless Tone::Clear h=44, pt=10 matching Rust)
    var steps_row = kui_ui::div(ui)
        .id_u64(steps_eid)
        .role(kgpui::Role.Group)
        .aria_label(kui::tr(ui, "Failover stages", "故障切换阶段"))
        .tab_index(0)
        .flex_row()
        .flex_wrap()
        .gap(6.0)
        .w_full();
    si = 0;
    while si < 6 {
        let cur = cur_phase_idx == si;
        let slbl = str(si + 1, " ", phase_label(ui, si));
        steps_row = steps_row.child(
            kui_ui::div(ui)
                .id_u64(eid_ci(sid, "failover-step", si))
                .role(kgpui::Role.Button)
                .aria_label(slbl)
                .aria_toggled(if cur { kgpui::Toggled.True } else { kgpui::Toggled.False })
                .tab_index(0)
                .flex_1()
                .min_w(64.0)
                .h(44.0)
                .pt(10.0)
                .flex_col()
                .items_start()
                .justify_start()
                .opacity(if busy { 0.5 } else { 1.0 })
                .cursor_pointer()
                .child(
                    kui_ui::text_el(ui, slbl)
                        .text_size(12.0)
                        .line_height(15.6)
                        .text_color(if cur { p.ink } else { p.faint })
                        .whitespace_nowrap(),
                ),
        );
        si += 1;
    }

    var card = kui_ui::div(ui)
        .w_full()
        .max_w(1080.0)
        .p(16.0)
        .rounded(rad)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(12.0)
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "Multi-region failover", "多区域故障切换"))
                .text_size(15.0)
                .line_height(20.0)
                .font_semibold()
                .text_color(p.ink),
        )
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "Host-provided region status", "区域状态由宿主提供"))
                .text_size(12.0)
                .line_height(17.0)
                .text_color(p.secondary),
        )
        .child(diagram)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .justify_between()
                .gap(8.0)
                .child(split_side(ui, snap.primary, weight * 100.0, rate * weight, false, compact, p))
                .child(split_side(ui, snap.secondary, (1.0 - weight) * 100.0, rate * (1.0 - weight), true, compact, p)),
        )
        .child(
            kui_ui::div(ui)
                .w(min(184.0, stage_w))
                .h(4.0)
                .rounded(2.0)
                .bg(p.line)
                .child(kui_ui::div(ui).h_full().w_pct(weight).rounded(2.0).bg(p.bright)),
        )
        .child(
            kui_ui::text_el(ui, checks_buf)
                .text_size(12.0)
                .line_height(17.0)
                .text_color(p.secondary),
        )
        .child(steps_row);

    // Motion toggle at bottom below steps, hidden when reduced motion
    if !reduced {
        let motion_lbl = if f.motion {
            kui::tr(ui, "Pause flow", "暂停流动")
        } else {
            kui::tr(ui, "Resume flow", "继续流动")
        };
        card = card.child(
            kui_ui::div(ui)
                .id_u64(motion_id)
                .role(kgpui::Role.Button)
                .aria_label(motion_lbl)
                .aria_toggled(if f.motion { kgpui::Toggled.True } else { kgpui::Toggled.False })
                .tab_index(0)
                .mt(2.0)
                .size(36.0)
                .flex_none()
                .rounded_full()
                .border_1()
                .border_color(p.line)
                .hover_bg(p.tray)
                .flex_row()
                .items_center()
                .justify_center()
                .cursor_pointer()
                .child(kui_ui::text_el(ui, if f.motion { "❚❚" } else { "▶" }).text_size(12.0).text_color(p.secondary)),
        );
    }

    if busy {
        card = card.child(
            kui_ui::text_el(ui, kui::tr(ui, "Waiting for host confirmation…", "等待宿主确认…"))
                .text_size(12.0)
                .line_height(17.0)
                .text_color(p.secondary),
        );
    }

    if f.has_failed {
        let err_msg: const u8[:] = if f.failed_message.len > 0 {
            f.failed_message
        } else {
            kui::tr(ui, "Simulated failure — retry to continue", "模拟失败，可重试继续")
        };
        card = card.child(
            kui_ui::div(ui)
                .flex_row()
                .flex_wrap()
                .items_center()
                .gap(8.0)
                .child(kui_ui::text_el(ui, err_msg).text_size(14.0).text_color(p.danger))
                .child(
                    kui_ui::div(ui)
                        .id_u64(retry_id)
                        .role(kgpui::Role.Button)
                        .aria_label(kui::tr(ui, "Retry", "重试"))
                        .tab_index(0)
                        .h(36.0)
                        .px_pad(10.0)
                        .rounded(rad)
                        .border_1()
                        .border_color(p.line)
                        .bg(p.panel)
                        .hover_bg(p.hover)
                        .flex_row()
                        .items_center()
                        .cursor_pointer()
                        .child(kui_ui::text_el(ui, kui::tr(ui, "Retry", "重试")).text_size(14.0).font_medium().text_color(p.ink)),
                ),
        );
    }

    card
}

// --- Story demo simulation host (matching charts.rs) ---

fn demo_snapshot_for(ui: const kui_ui::Ui&, phase_idx: i64) -> FailoverSnapshot {
    let prim = kui::tr(ui, "East region", "东部区域");
    let sec = kui::tr(ui, "West region", "西部区域");
    var s = snapshot_new(prim, sec);
    s.requests_per_second = 12000.0;
    match phase_idx {
        1 => {
            s.phase = FailoverPhase.Degraded;
            s.primary_health = RegionHealth.Degraded;
            s.primary_share = 0.50;
            s.failed_checks = 1;
        },
        2 => {
            s.phase = FailoverPhase.Shifting;
            s.primary_health = RegionHealth.Unhealthy;
            s.primary_share = 0.15;
            s.failed_checks = 3;
        },
        3 => {
            s.phase = FailoverPhase.Secondary;
            s.primary_health = RegionHealth.Unhealthy;
            s.primary_share = 0.0;
            s.failed_checks = 3;
        },
        4 => {
            s.phase = FailoverPhase.Recovering;
            s.primary_health = RegionHealth.Recovering;
            s.primary_share = 0.0;
            s.passed_checks = 2;
        },
        5 => {
            s.phase = FailoverPhase.Rebalancing;
            s.primary_health = RegionHealth.Recovering;
            s.primary_share = 0.38;
            s.passed_checks = 3;
        },
        _ => {
            s.phase = FailoverPhase.Balanced;
            s.primary_health = RegionHealth.Healthy;
            s.primary_share = 0.50;
        },
    }
    s
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("multi-region-failover-demo");
    let reduced = is_reduced(ui);
    let now = kui_ui::now_secs();

    var phase_idx: i64 = 0;
    var failed_once = false;
    var motion = true;
    var pending_phase: i64 = -1;
    var failed_phase: i64 = -1;
    var pending_start: f64 = -1.0;
    var weight = kui_ui::slide_new(0.5);
    var flow_clock = kui_ui::phase_clock_new();

    {
        let st .= ui.state_of(sid);
        if !st.initialized {
            st.initialized = true;
            st.int_val = 0;
            st.bool_val = true;
            st.float_val = -1.0;
            st.float_val2 = -1.0;
            st.clock.start_secs = -1.0;
            st.clock2.start_secs = -1.0;
            st.primary_slide = kui_ui::slide_new(0.5);
        } else {
            phase_idx = st.int_val & 7;
            failed_once = (st.int_val & 8) != 0;
            motion = st.bool_val;
            pending_phase = st.float_val as i64;
            failed_phase = st.float_val2 as i64;
            pending_start = st.clock.start_secs;
            flow_clock = st.clock2;
            weight = st.primary_slide;
        }
    }

    var f = new_with_snapshot("multi-region-failover-demo", demo_snapshot_for(ui, phase_idx));
    f.weight = weight;
    f.motion = motion;
    f.clock = flow_clock;
    if pending_phase >= 0 {
        f.has_pending = true;
        f.pending_id = 1;
        f.pending_phase = phase_at(pending_phase);
    }
    if failed_phase >= 0 {
        f.has_failed = true;
        f.failed_phase = phase_at(failed_phase);
        let msg = kui::tr(ui, "Simulated failure — retry to continue", "模拟失败，可重试继续");
        f.failed_message.append(msg);
    }

    // Advance 0.45s simulated host confirmation in demo()
    if f.has_pending && pending_start >= 0.0 {
        if now - pending_start >= 0.45 {
            let tgt = phase_index(f.pending_phase);
            pending_start = -1.0;
            if tgt == 2 && !failed_once {
                failed_once = true;
                resolve_err(f, f.pending_id, kui::tr(ui, "Simulated failure — retry to continue", "模拟失败，可重试继续"));
            } else {
                phase_idx = tgt;
                resolve_ok(f, f.pending_id, demo_snapshot_for(ui, tgt), reduced);
            }
        } else {
            ui.request_animation_frame();
        }
    }

    let out = render(f, ui);

    // If user requested a new phase during render(), start the 0.45s host timer!
    if f.last_request.emitted {
        pending_start = now;
        ui.request_animation_frame();
    }

    {
        let st .= ui.state_of(sid);
        var packed = phase_index(f.snapshot.phase) & 7;
        if failed_once { packed = packed | 8; }
        st.int_val = packed;
        st.bool_val = f.motion;
        st.float_val = if f.has_pending { phase_index(f.pending_phase) } else { -1.0 };
        st.float_val2 = if f.has_failed { phase_index(f.failed_phase) } else { -1.0 };
        st.clock.start_secs = pending_start;
        st.clock2 = f.clock;
        st.primary_slide = f.weight;
    }

    out
}
