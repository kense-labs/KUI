// DotGrid — Pointer-reactive dot field with per-dot damped springs and FIFO click ripples.
// Source-to-source pure-K port of KUI `components/dot_grid.rs` and `extra_story/dot_grid.rs`.

namespace kui_dot_grid;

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
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;

let RIPPLE_SPEED: f32 = 620.0;
let RIPPLE_LIFETIME: f32 = 1.5;
let RIPPLE_LIMIT: i64 = 6;
let MAX_DOTS: f32 = 14400.0;
let DOT_EPSILON: f32 = 0.015;

fn is_finite_f32(v: f32) -> bool {
    v == v && abs(v) < 1e30
}

fn norm_val(v: f32, lo: f32, hi: f32, def_v: f32) -> f32 {
    if is_finite_f32(v) { kui_ui::clampf(v, lo, hi) } else { def_v }
}

struct DotGridOptions {
    gap: f32 = 22.0,
    dot_size: f32 = 1.4,
    radius: f32 = 150.0,
    strength: f32 = 16.0,
    ripple: bool = true,
    fade: bool = true,
    has_color: bool = false,
    color: kgpui::Hsla = kgpui::Hsla { .. },
    has_active_color: bool = false,
    active_color: kgpui::Hsla = kgpui::Hsla { .. },
}

fn default_options() -> DotGridOptions {
    DotGridOptions {
        gap: 22.0,
        dot_size: 1.4,
        radius: 150.0,
        strength: 16.0,
        ripple: true,
        fade: true,
        has_color: false,
        color: kgpui::Hsla { .. },
        has_active_color: false,
        active_color: kgpui::Hsla { .. },
    }
}

fn normalized(opts: DotGridOptions) -> DotGridOptions {
    DotGridOptions {
        gap: norm_val(opts.gap, 4.0, 256.0, 22.0),
        dot_size: norm_val(opts.dot_size, 0.0, 32.0, 1.4),
        radius: norm_val(opts.radius, 0.0, 1024.0, 150.0),
        strength: norm_val(opts.strength, 0.0, 128.0, 16.0),
        ripple: opts.ripple,
        fade: opts.fade,
        has_color: opts.has_color,
        color: opts.color,
        has_active_color: opts.has_active_color,
        active_color: opts.active_color,
    }
}

struct Position {
    x: f32 = 0.0,
    y: f32 = 0.0,
}

fn pos_diff_len(a: Position, b: Position) -> f32 {
    let dx = a.x - b.x;
    let dy = a.y - b.y;
    sqrt(dx * dx + dy * dy)
}

struct Spring {
    value: f32 = 0.0,
    velocity: f32 = 0.0,
}

struct Coefficients {
    xx: f32,
    xv: f32,
    vx: f32,
    vv: f32,
}

fn coefficients_for_dt(dt: f32) -> Coefficients {
    let omega: f32 = 24.0;
    let damping: f32 = 0.58;
    let falloff = omega * damping;
    let osc = omega * sqrt(1.0 - damping * damping);
    let decay = exp(-falloff * dt);
    let s = sin(osc * dt);
    let c = cos(osc * dt);
    let skew = s * falloff / osc;
    Coefficients {
        xx: decay * (c + skew),
        xv: decay * s / osc,
        vx: -decay * omega * omega * s / osc,
        vv: decay * (c - skew),
    }
}

fn spring_step(sp: Spring&, target: f32, coef: Coefficients) -> bool {
    let err = sp.value - target;
    if abs(err) < DOT_EPSILON && abs(sp.velocity) < 0.12 {
        sp.value = target;
        sp.velocity = 0.0;
        return false;
    }
    let next_v = target + coef.xx * err + coef.xv * sp.velocity;
    let next_vel = coef.vx * err + coef.vv * sp.velocity;
    sp.value = next_v;
    sp.velocity = next_vel;
    true
}

struct Dot {
    center: Position = Position {},
    edge: f32 = 1.0,
    x: Spring = Spring {},
    y: Spring = Spring {},
    heat: Spring = Spring {},
}

struct Wave {
    center: Position = Position {},
    start: f32 = 0.0,
}

fn smooth(t_in: f32) -> f32 {
    let t = kui_ui::clamp01(t_in);
    t * t * (3.0 - 2.0 * t)
}

fn lens_strength(ratio: f32) -> f32 {
    if ratio <= 0.0 || ratio >= 1.0 { return 0.0; }
    let third: f32 = 1.0 / 3.0;
    if ratio < third {
        smooth(ratio * 3.0)
    } else {
        1.0 - smooth((ratio - third) * 1.5)
    }
}

struct Field {
    width: f32 = 0.0,
    height: f32 = 0.0,
    gap: f32 = 0.0,
    has_pointer: bool = false,
    pointer: Position = Position {},
    lens: Position = Position {},
    lens_weight: f32 = 0.0,
    has_press: bool = false,
    press: Position = Position {},
    waves: Wave[..6] = [],
    time: f32 = 0.0,
    has_last: bool = false,
    last_secs: f64 = 0.0,
    moving: bool = false,
    reduced: bool = false,
    dots: Dot[>..] = [],
}

fn field_resize(f: Field&, w: f32, h: f32, gap_in: f32) {
    let rebuild = abs(f.width - w) > 0.25 || abs(f.height - h) > 0.25 || abs(f.gap - gap_in) > 0.001;
    if !rebuild { return; }
    f.width = w;
    f.height = h;
    f.gap = gap_in;
    if f.has_pointer || f.waves.len > 0 { f.moving = true; }
    f.dots.resize(0);
    if w <= 0.0 || h <= 0.0 { return; }

    let spacing = max(gap_in, max(sqrt(w * h / MAX_DOTS), max(w / 240.0, h / 240.0)));
    let cols = (floor(w / spacing) as i64) + 1;
    let rows = (floor(h / spacing) as i64) + 1;
    let left = (w - spacing * (cols - 1)) * 0.5;
    let top = (h - spacing * (rows - 1)) * 0.5;

    var row: i64 = 0;
    while row < rows {
        let y = top + row * spacing;
        let fy = smooth(min(y, h - y) / max(1.0, h * 0.25));
        var col: i64 = 0;
        while col < cols {
            let x = left + col * spacing;
            let fx = smooth(min(x, w - x) / max(1.0, w * 0.23));
            f.dots.push(Dot {
                center: Position { x: x, y: y },
                edge: 0.38 + fx * fy * 0.62,
                x: Spring {},
                y: Spring {},
                heat: Spring {},
            });
            col += 1;
        }
        row += 1;
    }
}

fn field_set_pointer(f: Field&, has_ptr: bool, pos: Position) -> bool {
    if f.has_pointer == has_ptr && (!has_ptr || (abs(f.pointer.x - pos.x) < 0.001 && abs(f.pointer.y - pos.y) < 0.001)) {
        return false;
    }
    if !f.has_pointer && f.lens_weight == 0.0 && has_ptr {
        f.lens = pos;
    }
    f.has_pointer = has_ptr;
    f.pointer = pos;
    f.moving = true;
    true
}

fn field_ripple(f: Field&, center: Position, enabled: bool) -> bool {
    if !enabled || f.reduced { return false; }
    if f.waves.len >= RIPPLE_LIMIT {
        // FIFO drop oldest
        var wi: i64 = 0;
        while wi + 1 < f.waves.len {
            f.waves[wi] = f.waves[wi + 1];
            wi += 1;
        }
        f.waves[f.waves.len - 1] = Wave { center: center, start: f.time };
    } else {
        f.waves.push(Wave { center: center, start: f.time });
    }
    f.moving = true;
    true
}

fn field_step(f: Field&, now: f64, opts: DotGridOptions, reduced: bool, visible: bool) -> bool {
    if f.reduced != reduced {
        f.reduced = reduced;
        f.moving = true;
    }
    if !visible {
        f.has_last = false;
        return false;
    }
    if !f.moving {
        return false;
    }
    let elapsed: f32 = if f.has_last {
        max(0.0, (now - f.last_secs) as f32)
    } else {
        1.0 / 60.0
    };
    f.has_last = true;
    f.last_secs = now;
    let dt = min(elapsed, 0.05);

    if reduced {
        f.waves.resize(0);
        let inv_rad = 1.0 / max(0.01, opts.radius);
        var di: i64 = 0;
        while di < f.dots.len {
            f.dots[di].x = Spring {};
            f.dots[di].y = Spring {};
            var h_val: f32 = 0.0;
            if f.has_pointer {
                h_val = lens_strength(pos_diff_len(f.dots[di].center, f.pointer) * inv_rad);
            }
            f.dots[di].heat = Spring { value: h_val, velocity: 0.0 };
            di += 1;
        }
        f.has_last = false;
        f.moving = false;
        return false;
    }

    if !opts.ripple {
        f.waves.resize(0);
    }
    f.time += elapsed;

    // Pop expired ripples from front
    var drop_n: i64 = 0;
    while drop_n < f.waves.len && (f.time - f.waves[drop_n].start) >= RIPPLE_LIFETIME {
        drop_n += 1;
    }
    if drop_n > 0 {
        var keep_i: i64 = 0;
        while keep_i + drop_n < f.waves.len {
            f.waves[keep_i] = f.waves[keep_i + drop_n];
            keep_i += 1;
        }
        f.waves.resize(f.waves.len - drop_n);
    }

    let weight: f32 = if f.has_pointer { 1.0 } else { 0.0 };
    f.lens_weight += (weight - f.lens_weight) * (1.0 - exp(-15.0 * dt));
    if abs(f.lens_weight - weight) < 0.003 { f.lens_weight = weight; }

    var trailing = false;
    if f.has_pointer {
        let alpha = 1.0 - exp(-20.0 * dt);
        f.lens.x += (f.pointer.x - f.lens.x) * alpha;
        f.lens.y += (f.pointer.y - f.lens.y) * alpha;
        if pos_diff_len(f.lens, f.pointer) < 0.08 {
            f.lens = f.pointer;
        }
        trailing = abs(f.lens.x - f.pointer.x) > 0.001 || abs(f.lens.y - f.pointer.y) > 0.001;
    }

    let coef = coefficients_for_dt(dt);
    var moving = trailing || f.lens_weight != weight || f.waves.len > 0;

    var w_cx: f32[6] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0];
    var w_cy: f32[6] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0];
    var w_ring: f32[6] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0];
    var w_life: f32[6] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0];
    let wn = f.waves.len;
    var wi: i64 = 0;
    while wi < wn {
        let age = f.time - f.waves[wi].start;
        let rem = max(0.0, 1.0 - age / RIPPLE_LIFETIME);
        w_cx[wi] = f.waves[wi].center.x;
        w_cy[wi] = f.waves[wi].center.y;
        w_ring[wi] = age * RIPPLE_SPEED;
        w_life[wi] = rem * rem;
        wi += 1;
    }

    let pi: f32 = 3.14159265;
    var di: i64 = 0;
    while di < f.dots.len {
        let bx = f.dots[di].center.x;
        let by = f.dots[di].center.y;
        var tx: f32 = 0.0;
        var ty: f32 = 0.0;
        var theat: f32 = 0.0;

        if f.lens_weight > 0.0 && opts.radius > 0.0 {
            let vx = bx - f.lens.x;
            let vy = by - f.lens.y;
            if abs(vx) < opts.radius && abs(vy) < opts.radius {
                let d = sqrt(vx * vx + vy * vy);
                if d > 0.01 {
                    theat = lens_strength(d / opts.radius) * f.lens_weight;
                    let push = opts.strength * theat / d;
                    tx += vx * push;
                    ty += vy * push;
                }
            }
        }

        var wj: i64 = 0;
        while wj < wn {
            let vx = bx - w_cx[wj];
            let vy = by - w_cy[wj];
            let lim = w_ring[wj] + 54.0;
            if abs(vx) <= lim && abs(vy) <= lim {
                let d = sqrt(vx * vx + vy * vy);
                let delta = (d - w_ring[wj]) / 54.0;
                if abs(delta) < 1.0 && d > 0.01 {
                    let env = (1.0 - smooth(abs(delta))) * w_life[wj];
                    let off = sin(delta * pi) * env * opts.strength * 0.95 / d;
                    tx += vx * off;
                    ty += vy * off;
                    theat += env * 0.84;
                }
            }
            wj += 1;
        }

        if spring_step(f.dots[di].x, tx, coef) { moving = true; }
        if spring_step(f.dots[di].y, ty, coef) { moving = true; }
        if spring_step(f.dots[di].heat, min(1.0, theat), coef) { moving = true; }
        di += 1;
    }

    f.moving = moving;
    if f.waves.len == 0 { f.time = 0.0; }
    if !moving { f.has_last = false; }
    moving
}

struct DotGrid {
    id_str: const u8[:] = "kui-dot-grid",
    options: DotGridOptions = DotGridOptions {},
    visible: bool = true,
    field: Field = Field {},
}

fn new(id: const u8[:] = "kui-dot-grid") -> DotGrid {
    DotGrid {
        id_str: id,
        options: default_options(),
        field: Field {},
        visible: true,
    }
}

fn with_id(dg: DotGrid&, id: const u8[:]) { dg.id_str = id; }

fn set_options(dg: DotGrid&, opts: DotGridOptions) {
    dg.options = normalized(opts);
}

fn set_visible(dg: DotGrid&, visible: bool) {
    dg.visible = visible;
}

fn render_field(dg: DotGrid&, ui: kui_ui::Ui&, w: f32, h: f32, has_overlay: bool, overlay: kui_ui::El, overlay_eid: u64 = 0) -> kui_ui::El {
    let theme = kui::theme_global();
    let reduced = kui::disabled_motion() || ui.reduced_motion;
    let opts = normalized(dg.options);
    let now = kui_ui::now_secs();
    let field_eid = kui_ui::eid_hash(dg.id_str);
    let fb = ui.bounds_of(field_eid);
    let ov_b = if overlay_eid != 0 { ui.bounds_of(overlay_eid) } else { kui_ui::Bounds {} };

    // Handle pointer move, exit, and 8px tap-vs-drag ripple trigger.
    if fb.size.width > 1.0 && fb.size.height > 1.0 {
        var ei: i64 = 0;
        while ei < ui.events.len {
            let uev = ui.events[ei];
            let pt = kui_ui::point(uev.x, uev.y);
            let inside = fb.contains(pt);
            let in_ov = overlay_eid != 0 && ov_b.size.width > 0.0 && ov_b.contains(pt);
            let local = Position { x: uev.x - fb.origin.x, y: uev.y - fb.origin.y };
            if uev.kind == kui_ui::UiEventKind.MouseMove {
                dg.field.field_set_pointer(inside, local);
            } else if uev.kind == kui_ui::UiEventKind.MouseDown && uev.button == 1 {
                if inside && !in_ov {
                    dg.field.has_press = true;
                    dg.field.press = local;
                    dg.field.field_set_pointer(true, local);
                } else {
                    dg.field.has_press = false;
                }
            } else if (uev.kind == kui_ui::UiEventKind.MouseUp && uev.button == 1) || uev.cancelled {
                if !uev.cancelled && dg.field.has_press && inside && !in_ov {
                    if pos_diff_len(dg.field.press, local) <= 8.0 {
                        dg.field.field_ripple(local, opts.ripple);
                    }
                }
                dg.field.has_press = false;
            }
            ei += 1;
        }
        // If pointer moved outside field bounds without MouseMove event in this frame
        if dg.field.has_pointer && !fb.contains(ui.mouse_pos) {
            dg.field.field_set_pointer(false, Position {});
        }
    }

    dg.field.field_resize(w, h, opts.gap);
    let moving = dg.field.field_step(now, opts, reduced, dg.visible);
    if moving {
        ui.request_animation_frame();
    }

    let rest_col = if opts.has_color { opts.color } else { theme.tokens.colors.border_strong };
    let active_col = if opts.has_active_color { opts.active_color } else { theme.tokens.colors.accent };

    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    var di: i64 = 0;
    while di < dg.field.dots.len {
        let dot = dg.field.dots[di];
        let heat = kui_ui::clamp01(dot.heat.value);
        let growth: f32 = if reduced { 0.0 } else { heat * 0.48 };
        let rad = opts.dot_size * (1.0 + growth);
        if rad > 0.0 {
            let edge: f32 = if opts.fade { dot.edge } else { 1.0 };
            let alpha = kui_ui::clamp01(edge * (0.75 + 0.23 * heat));
            let col = if heat > 0.0 { rest_col.blend(active_col.opacity(heat * 0.76)) } else { rest_col };
            pb.reset();
            pb.add_circle(dot.center.x + dot.x.value, dot.center.y + dot.y.value, rad, 8);
            pb.fill_into(dl, col.opacity(alpha));
        }
        di += 1;
    }

    let canvas_view = kui_ui::canvas_el(ui, w, h, dl.vertices);
    var root = kui_ui::div(ui)
        .id_u64(field_eid)
        .relative()
        .w(w)
        .h(h)
        .overflow_hidden()
        .child(
            kui_ui::div(ui)
                .absolute()
                .top(0.0)
                .left(0.0)
                .w(w)
                .h(h)
                .child(canvas_view),
        );

    if has_overlay {
        root = root.child(
            kui_ui::div(ui)
                .absolute()
                .inset_0()
                .size_full()
                .flex_col()
                .justify_end()
                .items_center()
                .pb(20.0)
                .child(overlay),
        );
    }
    root
}

fn render(dg: DotGrid&, ui: kui_ui::Ui&, w: f32 = 528.0, h: f32 = 420.0) -> kui_ui::El {
    render_field(dg, ui, w, h, false, kui_ui::div(ui), 0)
}

fn gap_for_density(idx: i64) -> f32 {
    if idx == 0 { return 14.0; }
    if idx == 2 { return 32.0; }
    22.0
}

fn density_label(ui: const kui_ui::Ui&, idx: i64) -> const u8[:] {
    if idx == 0 { return kui::tr(ui, "Dense", "紧密"); }
    if idx == 2 { return kui::tr(ui, "Loose", "疏朗"); }
    kui::tr(ui, "Default", "默认")
}

var g_dot_grid: DotGrid = DotGrid {};
var g_dot_grid_session: i64 = -1;

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let radius = kui::theme_global().tokens.radius.md;
    let sid = kui_ui::eid_hash("demo:dot-grid");
    let dock_eid = kui_ui::eid_hash("dot-grid-density");
    let dens_base = kui_ui::eid_hash("dot-density");

    let fresh = ui.begin_demo("demo:dot-grid:session", false) || g_dot_grid_session != ui.kg_session_id;
    if fresh {
        g_dot_grid = new("kui-dot-grid-demo");
        g_dot_grid_session = ui.kg_session_id;
    }

    var selected_density: i64 = 1;
    {
        let r .= ui.state_of(sid);
        if r.initialized {
            selected_density = clamp(r.int_val, 0, 2);
        }
    }

    var di: i64 = 0;
    while di < 3 {
        if ui.was_clicked(kui_ui::eid_index(dens_base, di)) {
            selected_density = di;
        }
        di += 1;
    }
    var opts = default_options();
    opts.gap = gap_for_density(selected_density);
    g_dot_grid.set_options(opts);

    {
        let r .= ui.state_of(sid);
        r.initialized = true;
        r.int_val = selected_density;
    }

    let narrow = ui.viewport_w < 480.0;
    let pad_x: f32 = if narrow { 12.0 } else { 22.0 };
    let frame_w = kui_ui::clampf(ui.viewport_w - pad_x * 2.0 - 2.0, 240.0, 526.0);
    let frame_h: f32 = if narrow { 380.0 } else { 420.0 };

    var density_bar = kui_ui::div(ui)
        .id_u64(dock_eid)
        .role(kgpui::Role.Group)
        .aria_label(kui::tr(ui, "Density", "点阵密度"))
        .h(36.0)
        .w(234.0)
        .flex_row()
        .items_center()
        .p(2.0)
        .rounded(radius)
        .border_1()
        .border_color(p.line)
        .bg(p.panel.opacity(0.8));

    var bi: i64 = 0;
    while bi < 3 {
        let sel = selected_density == bi;
        let beid = kui_ui::eid_index(dens_base, bi);
        let b_hov = ui.is_hovered(beid);
        let lbl = density_label(ui, bi);
        let text_col = if sel || b_hov { p.ink } else { p.secondary };
        let bdr_col = if sel { p.line } else { kgpui::transparent_black() };
        let btn = kui_ui::div(ui)
            .id_u64(beid)
            .role(kgpui::Role.Button)
            .aria_label(lbl)
            .aria_toggled(if sel { kgpui::Toggled.True } else { kgpui::Toggled.False })
            .selected(sel)
            .tab_index(0)
            .w(76.0)
            .h(30.0)
            .rounded(radius)
            .border_1()
            .border_color(bdr_col)
            .bg(kgpui::transparent_black())
            .flex_row()
            .items_center()
            .justify_center()
            .cursor_pointer()
            .focus_ring(p.focus)
            .child(
                kui_ui::text_el(ui, lbl)
                    .text_size(14.0)
                    .text_color(text_col)
                    .whitespace_nowrap()
            );
        density_bar = density_bar.child(btn);
        bi += 1;
    }

    let field_el = render_field(g_dot_grid, ui, frame_w, frame_h, true, density_bar, dock_eid);

    let frame_card = kui_ui::div(ui)
        .w(frame_w + 2.0)
        .h(frame_h + 2.0)
        .bg(p.panel)
        .rounded(radius)
        .border_1()
        .border_color(p.line)
        .overflow_hidden()
        .child(field_el);

    kui_ui::div(ui)
        .w_full()
        .min_h(444.0)
        .max_w(572.0)
        .px_pad(pad_x)
        .py_pad(12.0)
        .flex_row()
        .justify_center()
        .child(frame_card)
}
