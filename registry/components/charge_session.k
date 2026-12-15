// A simulated charge session with a direct-manipulation limit and power curve.
// Direct pure-K port of upstream KUI `registry/src/components/charge_session.rs`
// and `apps/story/src/extra_story/charge_session.rs`.

namespace kui_charge_session;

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
import primitives.glyph;
import primitives.currency;
import primitives.direct_touch;

let BATTERY_LEFT: f32 = 244.0;
let BATTERY_WIDTH: f32 = 728.0;
let BASELINE: f32 = 0.96;
let PACKETS: i64 = 18;

enum ChargeSessionState {
    Charging,
    Stopped,
    Complete,
}

enum ChargeSessionEventKind {
    None,
    StateChanged,
    LimitChanged,
}

struct ChargeSessionDetail {
    charge: f64 = 34.0,
    energy: f64 = 0.0,
    cost: f64 = 0.0,
    limit: f64 = 80.0,
}

struct ChargeSessionOptions {
    title: u8[..96] = [],
    location: u8[..128] = [],
    capacity: f64 = 77.0,
    max_power: f64 = 150.0,
    start_charge: f64 = 34.0,
    default_limit: f64 = 80.0,
    min_limit: f64 = 50.0,
    taper_at: f64 = 50.0,
    rate: f64 = 0.42,
    currency: u8[..8] = [],
    locale: u8[..16] = [],
    speed: f64 = 1.0,
    paused: bool = false,
    has_accent: bool = false,
    accent: kgpui::Hsla = kgpui::hsla(0.0, 0.0, 0.0, 0.0),
    label: u8[..96] = [],
}

fn clamp_finite(value: f64, fallback: f64, lo: f64, hi: f64) -> f64 {
    if is_finite(value) { max(lo, min(hi, value)) } else { fallback }
}

fn validate_options(opt: ChargeSessionOptions&) {
    opt.capacity = clamp_finite(opt.capacity, 77.0, 0.001, 1000000000.0);
    opt.max_power = clamp_finite(opt.max_power, 150.0, 0.001, 1000000000.0);
    opt.start_charge = clamp_finite(opt.start_charge, 34.0, 0.0, 100.0);
    opt.min_limit = clamp_finite(opt.min_limit, 50.0, 0.0, 100.0);
    opt.default_limit = clamp_finite(opt.default_limit, 80.0, opt.min_limit, 100.0);
    opt.default_limit = max(opt.min_limit, min(100.0, opt.default_limit));
    opt.taper_at = clamp_finite(opt.taper_at, 50.0, 0.0, 100.0);
    opt.rate = clamp_finite(opt.rate, 0.42, 0.0, 1000000000.0);
    opt.speed = clamp_finite(opt.speed, 1.0, 0.0, 1000000.0);
}

fn default_options(title: const u8[:], location: const u8[:]) -> ChargeSessionOptions {
    var t: u8[..96] = [];
    t.append(title[0..min(title.len, 96)]);
    var l: u8[..128] = [];
    l.append(location[0..min(location.len, 128)]);
    var cur: u8[..8] = [];
    cur.append("USD");
    var loc: u8[..16] = [];
    loc.append("en-US");
    ChargeSessionOptions {
        title: t,
        location: l,
        capacity: 77.0,
        max_power: 150.0,
        start_charge: 34.0,
        default_limit: 80.0,
        min_limit: 50.0,
        taper_at: 50.0,
        rate: 0.42,
        currency: cur,
        locale: loc,
        speed: 1.0,
        paused: false,
        has_accent: false,
        accent: kgpui::hsla(0.0, 0.0, 0.0, 0.0),
        label: [],
    }
}

fn taper_sample(idx: i64) -> f64 {
    let tbl: f64[11] = [1.0, 0.8877, 0.7316, 0.5795, 0.4471, 0.3398, 0.2566, 0.1947, 0.1504, 0.1193, 0.0984];
    var i = idx;
    if i < 0 { i = 0; }
    if i > 10 { i = 10; }
    tbl[i]
}

fn taper_tangent(i: i64) -> f64 {
    let l = taper_sample(i) - taper_sample(i - 1);
    let r = taper_sample(i + 1) - taper_sample(i);
    if abs(l + r) < 0.0000001 { return 0.0; }
    2.0 * l * r / (l + r)
}

fn power_at(opt: const ChargeSessionOptions&, charge: f64) -> f64 {
    let knee = opt.taper_at;
    let denom = max(0.0001, min(10.0, knee));
    let ramp = max(0.0, min(1.0, charge / denom));
    var frac: f64 = 1.0;
    if charge < knee {
        frac = 0.62 + 0.38 * ramp * ramp * (3.0 - 2.0 * ramp);
    } else if knee >= 100.0 {
        frac = 1.0;
    } else {
        let index = max(0.0, min(10.0, (charge - knee) * 10.0 / (100.0 - knee)));
        let i: i64 = min(9, floor(index) as i64);
        let t = index - i;
        let a = taper_sample(i);
        let b = taper_sample(i + 1);
        let d = b - a;
        let from_t: f64 = if i == 0 { 0.0 } else { taper_tangent(i) };
        let to_t: f64 = if i == 9 { d } else { taper_tangent(i + 1) };
        frac = a + t * (from_t + t * (3.0 * d - 2.0 * from_t - to_t + t * (from_t + to_t - 2.0 * d)));
    }
    opt.max_power * frac
}

fn eta_seconds(opt: const ChargeSessionOptions&, charge: f64, limit: f64) -> f64 {
    let step = max(0.0, limit - charge) / 48.0;
    if step <= 0.0 { return 0.0; }
    var hours: f64 = 0.0;
    var i: i64 = 0;
    while i < 48 {
        let pw = max(0.1, power_at(opt, charge + (i + 0.5) * step));
        hours += 1.0 / pw;
        i += 1;
    }
    hours * step * opt.capacity * 36.0
}

struct ChargeSession {
    id_str: const u8[:] = "charge-session",
    options: ChargeSessionOptions = ChargeSessionOptions {},
    session_state: ChargeSessionState = ChargeSessionState.Charging,
    charge: f64 = 34.0,
    limit: f64 = 80.0,
    availability: f64 = 1.0,
    travel: f64 = 0.0,
    last_secs: f64 = -1.0,
    visible: bool = true,
    // Tentative drag state (commits once on release)
    drag_surface: i64 = 0, // 0=none, 1=pack, 2=curve
    drag_active: bool = false,
    drag_touch: bool = false,
    drag_origin_x: f32 = 0.0,
    drag_origin_y: f32 = 0.0,
    drag_offset_x: f32 = 0.0,
    drag_limit: f64 = 80.0,
    drag_bounds: kui_ui::Bounds = kui_ui::Bounds {},
    // Event output for host inspection
    last_event: ChargeSessionEventKind = ChargeSessionEventKind.None,
    limit_events: i64 = 0,
    state_events: i64 = 0,
    announcement: u8[..128] = [],
}

fn new(opt_in: ChargeSessionOptions) -> ChargeSession {
    var opt = opt_in;
    validate_options(opt);
    let init_state = if opt.start_charge >= opt.default_limit {
        ChargeSessionState.Complete
    } else {
        ChargeSessionState.Charging
    };
    ChargeSession {
        id_str: "charge-session",
        options: opt,
        session_state: init_state,
        charge: opt.start_charge,
        limit: opt.default_limit,
        availability: if init_state == ChargeSessionState.Charging { 1.0 } else { 0.0 },
        travel: 0.0,
        last_secs: kui_ui::now_secs(),
        visible: true,
        drag_surface: 0,
        drag_active: false,
        drag_touch: false,
        drag_origin_x: 0.0,
        drag_origin_y: 0.0,
        drag_offset_x: 0.0,
        drag_limit: opt.default_limit,
        drag_bounds: kui_ui::Bounds {},
        last_event: ChargeSessionEventKind.None,
        limit_events: 0,
        state_events: 0,
        announcement: [],
    }
}

fn with_id(cs: ChargeSession, id: const u8[:]) -> ChargeSession {
    ChargeSession { id_str: id, ..cs }
}

fn with_visibility(cs: ChargeSession, visible: bool) -> ChargeSession {
    ChargeSession { visible: visible, ..cs }
}

fn set_paused(cs: ChargeSession&, paused: bool) {
    cs.options.paused = paused;
    cs.last_secs = kui_ui::now_secs();
}

fn state(cs: const ChargeSession&) -> ChargeSessionState {
    cs.session_state
}

fn detail(cs: const ChargeSession&) -> ChargeSessionDetail {
    let energy = max(0.0, cs.charge - cs.options.start_charge) / 100.0 * cs.options.capacity;
    ChargeSessionDetail {
        charge: cs.charge,
        energy: energy,
        cost: energy * cs.options.rate,
        limit: cs.limit,
    }
}

fn current_power(cs: const ChargeSession&) -> f64 {
    power_at(cs.options, cs.charge) * cs.availability
}

fn settle_limit(cs: ChargeSession&, raw_limit: f64) -> bool {
    let clamped = max(cs.options.min_limit, min(100.0, floor(raw_limit + 0.5)));
    if abs(clamped - cs.limit) < 0.0001 {
        return false;
    }
    let old_state = cs.session_state;
    cs.limit = clamped;
    if cs.session_state == ChargeSessionState.Charging && cs.charge >= cs.limit {
        cs.session_state = ChargeSessionState.Complete;
    } else if cs.session_state == ChargeSessionState.Complete && cs.charge < cs.limit {
        cs.session_state = ChargeSessionState.Charging;
    }
    cs.last_event = ChargeSessionEventKind.LimitChanged;
    cs.limit_events += 1;
    if cs.session_state != old_state {
        cs.state_events += 1;
    }
    true
}

fn activate(cs: ChargeSession&) {
    let old_state = cs.session_state;
    if cs.session_state == ChargeSessionState.Charging {
        cs.session_state = ChargeSessionState.Stopped;
    } else if cs.session_state == ChargeSessionState.Stopped {
        cs.session_state = if cs.charge >= cs.limit { ChargeSessionState.Complete } else { ChargeSessionState.Charging };
    } else {
        cs.charge = cs.options.start_charge;
        cs.availability = 0.0;
        cs.travel = 0.0;
        cs.session_state = if cs.options.start_charge >= cs.limit { ChargeSessionState.Complete } else { ChargeSessionState.Charging };
    }
    if cs.session_state != old_state {
        cs.last_event = ChargeSessionEventKind.StateChanged;
        cs.state_events += 1;
    }
}

fn advance(cs: ChargeSession&, dt_raw: f64) {
    let dt = max(0.0, min(0.10, dt_raw));
    if dt <= 0.0 { return; }
    let old_state = cs.session_state;
    let target: f64 = if cs.session_state == ChargeSessionState.Charging { 1.0 } else { 0.0 };
    let tc: f64 = if cs.session_state == ChargeSessionState.Charging { 0.52 } else { 0.43 };
    cs.availability = target + (cs.availability - target) * exp(-dt / tc);
    if abs(target - cs.availability) < 0.005 {
        cs.availability = target;
    }
    if cs.availability > 0.0 {
        let rel_p = power_at(cs.options, cs.charge) / cs.options.max_power;
        cs.travel += dt * (0.55 + rel_p * 0.45) * cs.availability;
        let period = 100.0 / 0.57;
        cs.travel = cs.travel - floor(cs.travel / period) * period;
    }
    if cs.session_state == ChargeSessionState.Charging {
        let energy = current_power(cs) * dt * 40.0 * cs.options.speed / 3600.0;
        cs.charge = min(cs.limit, cs.charge + (energy / cs.options.capacity) * 100.0);
        if cs.charge >= cs.limit {
            cs.session_state = ChargeSessionState.Complete;
        }
    }
    if cs.session_state != old_state {
        cs.last_event = ChargeSessionEventKind.StateChanged;
        cs.state_events += 1;
    }
}

fn surface_limit(surface: i64, bounds: kui_ui::Bounds, x: f32) -> f64 {
    let w = max(1.0, bounds.size.width);
    let u = (x - bounds.origin.x) / w;
    let pct: f64 = if surface == 1 {
        ((u * 1000.0 - BATTERY_LEFT) / BATTERY_WIDTH) * 100.0
    } else {
        (u as f64) * 100.0
    };
    floor(pct + 0.5)
}

fn cable_pt(t: f32) -> f32, f32 {
    let u = 1.0 - t;
    let a = u * u * u;
    let b = 3.0 * t * u * u;
    let c = 3.0 * t * t * u;
    let d = t * t * t;
    return 84.0 * a + 140.0 * b + 168.0 * c + 212.0 * d, 176.0 * a + 238.0 * b + 120.0 * c + 120.0 * d;
}

fn fmt_1dp(v: f64) -> u8[>..] {
    var out: u8[>..] = [];
    let tenths: i64 = (max(0.0, v) * 10.0 + 0.5) as i64;
    format(out, tenths / 10, ".", tenths % 10);
    out
}

fn fmt_time_label(ui: const kui_ui::Ui&, seconds: f64) -> u8[>..] {
    var out: u8[>..] = [];
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let mins: i64 = if seconds > 0.0 { max(1, (seconds / 60.0 + 0.5) as i64) } else { 0 };
    if mins == 0 {
        out.append(kui::tr(ui, "Done", "已完成"));
    } else if mins < 60 {
        format(out, mins, " ", kui::tr(ui, "min", "分钟"));
    } else {
        let hrs = mins / 60;
        let rem = mins % 60;
        if zh {
            if rem < 10 { format(out, hrs, " 小时 0", rem, " 分钟"); }
            else { format(out, hrs, " 小时 ", rem, " 分钟"); }
        } else {
            if rem < 10 { format(out, hrs, " h 0", rem, " min"); }
            else { format(out, hrs, " h ", rem, " min"); }
        }
    }
    out
}

fn paint_bolt_mark(ui: kui_ui::Ui&, ink: kgpui::Hsla) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    pb.move_to(kgpui::Point { x: 9.0, y: 1.0 });
    pb.line_to(kgpui::Point { x: 3.0, y: 8.5 });
    pb.line_to(kgpui::Point { x: 7.0, y: 8.5 });
    pb.line_to(kgpui::Point { x: 6.5, y: 14.5 });
    pb.line_to(kgpui::Point { x: 13.0, y: 6.0 });
    pb.line_to(kgpui::Point { x: 9.0, y: 6.0 });
    pb.line_to(kgpui::Point { x: 9.0, y: 1.0 });
    pb.stroke_into(dl, 1.2, ink, true);
    kui_ui::canvas_el(ui, 16.0, 16.0, dl.vertices)
}

fn paint_pack_canvas(
    ui: kui_ui::Ui&,
    w_px: f32,
    h_px: f32,
    p: kui::Paint,
    accent: kgpui::Hsla,
    charge_frac: f32,
    limit_frac: f32,
    avail: f32,
    travel: f32,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let sx = w_px / 1000.0;
    let sy = h_px / 240.0;

    // Charger pillar on left (12, 28, 72, 184) with subtle metallic blend
    pb.reset();
    pb.add_rounded_rect(12.0 * sx, 28.0 * sy, 72.0 * sx, 184.0 * sy, 16.0 * sx, 16.0 * sx);
    pb.fill_into(dl, p.hover.blend(p.panel.blend(p.faint.opacity(0.3)).opacity(0.45)));
    pb.stroke_into(dl, 1.0, p.line, true);

    // Pillar screen (28, 46, 40, 24)
    pb.reset();
    pb.add_rounded_rect(28.0 * sx, 46.0 * sy, 40.0 * sx, 24.0 * sy, 6.0 * sx, 6.0 * sx);
    pb.fill_into(dl, p.panel);

    // Pillar LED strip (44, 96, 8, 56)
    pb.reset();
    pb.add_rounded_rect(44.0 * sx, 96.0 * sy, 8.0 * sx, 56.0 * sy, 4.0 * sx, 4.0 * sx);
    pb.fill_into(dl, accent.opacity(0.25 + 0.65 * avail));

    // Cubic bezier charging cable (outer + inner stroke)
    var cable_xs: f32[33] = [0.0; 33];
    var cable_ys: f32[33] = [0.0; 33];
    var cable_lens: f32[33] = [0.0; 33];
    var ci: i64 = 0;
    while ci < 33 {
        let cx0, cy0 = cable_pt(ci / 32.0);
        cable_xs[ci] = cx0;
        cable_ys[ci] = cy0;
        if ci > 0 {
            let dx = cx0 - cable_xs[ci - 1];
            let dy = cy0 - cable_ys[ci - 1];
            cable_lens[ci] = cable_lens[ci - 1] + sqrt(dx * dx + dy * dy);
        }
        ci += 1;
    }
    pb.reset();
    ci = 0;
    while ci < 33 {
        let pt = kgpui::Point { x: cable_xs[ci] * sx, y: cable_ys[ci] * sy };
        if ci == 0 { pb.move_to(pt); } else { pb.line_to(pt); }
        ci += 1;
    }
    pb.stroke_into(dl, max(2.0, 13.0 * sx), p.line, false);
    pb.stroke_into(dl, max(1.0, 6.0 * sx), p.faint.opacity(0.24 + 0.26 * avail), false);

    // Cable boots (72, 166, 18, 20) & (210, 96, 42, 48) with 8*s radius
    pb.reset();
    pb.add_rounded_rect(72.0 * sx, 166.0 * sy, 18.0 * sx, 20.0 * sy, 8.0 * sx, 8.0 * sx);
    pb.fill_into(dl, p.panel);
    pb.stroke_into(dl, 1.0, p.line, true);

    pb.reset();
    pb.add_rounded_rect(210.0 * sx, 96.0 * sy, 42.0 * sx, 48.0 * sy, 8.0 * sx, 8.0 * sx);
    pb.fill_into(dl, p.panel);
    pb.stroke_into(dl, 1.0, p.line, true);

    // Battery outer shell (232, 20, 752, 200) — radius 45*s
    pb.reset();
    pb.add_rounded_rect(232.0 * sx, 20.0 * sy, 752.0 * sx, 200.0 * sy, 45.0 * sx, 45.0 * sx);
    pb.fill_into(dl, p.stage);
    pb.stroke_into(dl, 1.0, p.faint.opacity(0.36), true);

    // Battery inner well (244, 32, 728, 176) — radius 33*s
    let cell_x = BATTERY_LEFT * sx;
    let cell_y = 32.0 * sy;
    let cell_w = BATTERY_WIDTH * sx;
    let cell_h = 176.0 * sy;
    let cell_r = 33.0 * sx;
    pb.reset();
    pb.add_rounded_rect(cell_x, cell_y, cell_w, cell_h, cell_r, cell_r);
    pb.fill_into(dl, p.tray.blend(p.faint.opacity(0.15)));

    // Charge fill clipped at BATTERY_WIDTH * charge_frac (rounded left, square front unless near 100%)
    let cf = kui_ui::clamp01(charge_frac);
    if cf > 0.002 {
        let fill_w = cell_w * cf;
        let fill_col = accent.opacity(0.84);
        if cf >= 0.995 {
            pb.reset();
            pb.add_rounded_rect(cell_x, cell_y, fill_w, cell_h, cell_r, cell_r);
            pb.fill_into(dl, fill_col);
        } else {
            // Left rounded cap + flat vertical right edge at cell_x + fill_w
            let rx = min(cell_r, fill_w);
            let ry = min(cell_r, cell_h * 0.5);
            let steps: i64 = 8;
            pb.reset();
            pb.move_to(kgpui::Point { x: cell_x + fill_w, y: cell_y });
            pb.line_to(kgpui::Point { x: cell_x + rx, y: cell_y });
            // Top-left corner arc
            var si: i64 = 1;
            while si <= steps {
                let a: f32 = 1.5707963 + 1.5707963 * si / steps;
                pb.line_to(kgpui::Point { x: cell_x + rx + cos(a) * rx, y: cell_y + ry - sin(a) * ry });
                si += 1;
            }
            pb.line_to(kgpui::Point { x: cell_x, y: cell_y + cell_h - ry });
            // Bottom-left corner arc
            si = 1;
            while si <= steps {
                let a: f32 = 3.1415926 + 1.5707963 * si / steps;
                pb.line_to(kgpui::Point { x: cell_x + rx + cos(a) * rx, y: cell_y + cell_h - ry - sin(a) * ry });
                si += 1;
            }
            pb.line_to(kgpui::Point { x: cell_x + fill_w, y: cell_y + cell_h });
            pb.close();
            pb.fill_into(dl, fill_col);
        }
    }

    // 10% cell divider ticks
    var ti: i64 = 1;
    while ti < 10 {
        let tx = (BATTERY_LEFT + BATTERY_WIDTH * (ti * 0.1)) * sx;
        pb.reset();
        pb.move_to(kgpui::Point { x: tx, y: 36.0 * sy });
        pb.line_to(kgpui::Point { x: tx, y: 204.0 * sy });
        pb.stroke_into(dl, 1.0, p.line.opacity(0.34), false);
        ti += 1;
    }

    // Energy packets flowing along cable into battery front
    if avail > 0.01 {
        let front = BATTERY_LEFT + BATTERY_WIDTH * cf;
        let total_cable = cable_lens[32];
        let total_len = total_cable + max(0.0, front - 212.0);
        let alpha = sqrt(avail);
        let r_pkt = kui_ui::clampf(4.6 * sx, 1.6, 4.5);

        var pi: i64 = 0;
        while pi < PACKETS {
            let raw_ph = travel * 0.57 + pi / PACKETS;
            let ph = raw_ph - floor(raw_ph);
            let base_p: f32 = 1.0 - ph;
            let exp_p: f32 = 1.28;
            let dist = (1.0 - pow(base_p, exp_p)) * total_len;
            var px_n: f32 = 212.0;
            var py_n: f32 = 120.0;
            if dist < total_cable {
                var seg: i64 = 1;
                while seg < 32 && cable_lens[seg] < dist { seg += 1; }
                let l0 = cable_lens[seg - 1];
                let l1 = cable_lens[seg];
                let u: f32 = if l1 > l0 { (dist - l0) / (l1 - l0) } else { 0.0 };
                px_n = cable_xs[seg - 1] + (cable_xs[seg] - cable_xs[seg - 1]) * u;
                py_n = cable_ys[seg - 1] + (cable_ys[seg] - cable_ys[seg - 1]) * u;
            } else {
                px_n = 212.0 + dist - total_cable;
                py_n = 120.0;
            }
            let fade = min(1.0, ph * 12.0) * min(1.0, (1.0 - ph) * 11.0);
            let col = if px_n > BATTERY_LEFT { p.panel } else { accent };
            pb.reset();
            pb.add_circle(px_n * sx, py_n * sy, r_pkt, 10);
            pb.fill_into(dl, col.opacity(alpha * fade));
            pi += 1;
        }
    }

    // Limit line (solid stem above + dashed line through pack)
    let lim_x = (BATTERY_LEFT + BATTERY_WIDTH * kui_ui::clamp01(limit_frac)) * sx;
    pb.reset();
    pb.move_to(kgpui::Point { x: lim_x, y: 0.0 });
    pb.line_to(kgpui::Point { x: lim_x, y: 20.0 * sy });
    pb.stroke_into(dl, 1.0, p.secondary.opacity(0.65), false);

    var yy: f32 = 26.0;
    while yy < 220.0 {
        pb.reset();
        pb.move_to(kgpui::Point { x: lim_x, y: yy * sy });
        pb.line_to(kgpui::Point { x: lim_x, y: (yy + 5.0) * sy });
        pb.stroke_into(dl, 1.0, p.secondary.opacity(0.70), false);
        yy += 10.0;
    }

    kui_ui::canvas_el(ui, w_px, h_px, dl.vertices)
}

fn paint_curve_canvas(
    ui: kui_ui::Ui&,
    w_px: f32,
    h_px: f32,
    opt: const ChargeSessionOptions&,
    p: kui::Paint,
    accent: kgpui::Hsla,
    charge_frac: f32,
    limit_frac: f32,
    avail: f32,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };

    // Grid lines
    let y_mid_val = BASELINE - (244.0 / 300.0) * ((power_at(opt, 50.0) / opt.max_power) as f32);
    let ys: f32[3] = [min(0.55, y_mid_val), 0.55, BASELINE];
    var yi: i64 = 0;
    while yi < 3 {
        pb.reset();
        pb.move_to(kgpui::Point { x: 0.0, y: ys[yi] * h_px });
        pb.line_to(kgpui::Point { x: w_px, y: ys[yi] * h_px });
        pb.stroke_into(dl, 1.0, p.line, false);
        yi += 1;
    }

    // Beyond-limit shaded area
    let lx = kui_ui::clamp01(limit_frac) * w_px;
    if lx < w_px {
        pb.reset();
        pb.add_rect(lx, 0.0, w_px - lx, h_px * BASELINE);
        pb.fill_into(dl, p.faint.opacity(0.065));
    }

    // Full power curve outline (100 segments)
    pb.reset();
    var fi: i64 = 0;
    while fi <= 100 {
        let u: f32 = fi / 100.0;
        let cy = BASELINE - (244.0 / 300.0) * ((power_at(opt, (u as f64) * 100.0) / opt.max_power) as f32);
        let pt = kgpui::Point { x: u * w_px, y: cy * h_px };
        if fi == 0 { pb.move_to(pt); } else { pb.line_to(pt); }
        fi += 1;
    }
    pb.stroke_into(dl, 1.0, p.faint.opacity(0.46), false);

    // Traveled area fill & highlighted stroke (64 segments)
    let start_f: f32 = (opt.start_charge / 100.0) as f32;
    let cf = kui_ui::clamp01(charge_frac);
    if cf > start_f + 0.002 {
        pb.reset();
        pb.move_to(kgpui::Point { x: start_f * w_px, y: BASELINE * h_px });
        var ti: i64 = 0;
        while ti <= 64 {
            let u: f32 = start_f + (cf - start_f) * (ti / 64.0);
            let cy = BASELINE - (244.0 / 300.0) * ((power_at(opt, (u as f64) * 100.0) / opt.max_power) as f32);
            pb.line_to(kgpui::Point { x: u * w_px, y: cy * h_px });
            ti += 1;
        }
        pb.line_to(kgpui::Point { x: cf * w_px, y: BASELINE * h_px });
        pb.close();
        pb.fill_into(dl, accent.opacity(0.14));

        pb.reset();
        ti = 0;
        while ti <= 64 {
            let u: f32 = start_f + (cf - start_f) * (ti / 64.0);
            let cy = BASELINE - (244.0 / 300.0) * ((power_at(opt, (u as f64) * 100.0) / opt.max_power) as f32);
            let pt = kgpui::Point { x: u * w_px, y: cy * h_px };
            if ti == 0 { pb.move_to(pt); } else { pb.line_to(pt); }
            ti += 1;
        }
        pb.stroke_into(dl, 1.65, accent.opacity(0.85), false);
    }

    // Dashed vertical limit marker
    var dy: f32 = 0.0;
    let max_y = h_px * BASELINE;
    while dy < max_y {
        pb.reset();
        pb.move_to(kgpui::Point { x: lx, y: dy });
        pb.line_to(kgpui::Point { x: lx, y: min(max_y, dy + 4.0) });
        pb.stroke_into(dl, 1.0, p.faint.opacity(0.70), false);
        dy += 8.0;
    }

    // Current operating dot (r=4.0, 1px border)
    let cur_cy = BASELINE - (244.0 / 300.0) * ((power_at(opt, (cf as f64) * 100.0) / opt.max_power) as f32);
    let dot_y = (BASELINE + (cur_cy - BASELINE) * avail) * h_px;
    let dot_x = cf * w_px;
    pb.reset();
    pb.add_circle(dot_x, dot_y, 4.0, 16);
    pb.fill_into(dl, accent);
    pb.stroke_into(dl, 1.0, p.panel, true);

    kui_ui::canvas_el(ui, w_px, h_px, dl.vertices)
}

fn render(cs: ChargeSession&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r_surf = kui::surface_radius();
    let reduced = kui::disabled_motion() || ui.reduced_motion;
    let now_s = kui_ui::now_secs();
    cs.last_event = ChargeSessionEventKind.None;

    let root_eid = kui_ui::eid_hash(cs.id_str);
    let pack_eid = kui_ui::eid_hash("charge-pack");
    let limit_eid = kui_ui::eid_hash("charge-limit");
    let curve_eid = kui_ui::eid_hash("charge-curve");
    let act_eid = kui_ui::eid_hash("charge-session-action");

    // Advance simulation clock
    if cs.last_secs < 0.0 {
        cs.last_secs = now_s;
    }
    if !cs.options.paused && cs.visible {
        if reduced {
            cs.availability = if cs.session_state == ChargeSessionState.Charging { 1.0 } else { 0.0 };
            cs.last_secs = now_s;
        } else {
            let dt = min(0.10, max(0.0, now_s - cs.last_secs));
            cs.last_secs = now_s;
            if dt > 0.0 {
                cs.advance(dt);
            }
            if cs.session_state == ChargeSessionState.Charging || cs.availability > 0.001 {
                ui.request_animation_frame();
            }
        }
    } else {
        cs.last_secs = now_s;
    }

    // Action button click
    if ui.was_clicked(act_eid) {
        cs.activate();
        if cs.session_state == ChargeSessionState.Charging && !reduced && !cs.options.paused {
            ui.request_animation_frame();
        }
    }

    // Keyboard support on #charge-limit slider
    if ui.is_focused(limit_eid) {
        var ev_i: i64 = 0;
        while ev_i < ui.events.len {
            let ev = ui.events[ev_i];
            if ev.kind == kui_ui::UiEventKind.KeyDown {
                let k = ui.event_key_name(ev);
                let jump: f64 = if ev.shift { 10.0 } else { 1.0 };
                let cur = cs.limit;
                var handled = true;
                var target = cur;
                if k == "Left" || k == "Down" {
                    target = cur - jump;
                } else if k == "Right" || k == "Up" {
                    target = cur + jump;
                } else if k == "PageUp" {
                    target = cur + 10.0;
                } else if k == "PageDown" {
                    target = cur - 10.0;
                } else if k == "Home" {
                    target = cs.options.min_limit;
                } else if k == "End" {
                    target = 100.0;
                } else if k == "Escape" && cs.drag_surface != 0 {
                    cs.drag_surface = 0;
                    cs.drag_active = false;
                    handled = false;
                } else {
                    handled = false;
                }
                if handled {
                    cs.settle_limit(target);
                }
            }
            ev_i += 1;
        }
    }

    // Pointer / drag handling on pack, handle, and curve (tentative during drag, commits once on release)
    let over_pack = ui.is_hovered(pack_eid) || ui.is_hovered(limit_eid);
    let over_curve = ui.is_hovered(curve_eid);
    let drag_eid = ui.dragging_eid;
    let dragging_here = ui.mouse_down_left && (
        drag_eid == pack_eid || drag_eid == limit_eid || drag_eid == curve_eid || cs.drag_surface != 0
    );

    if dragging_here {
        if cs.drag_surface == 0 {
            let surf: i64 = if drag_eid == curve_eid || (drag_eid == 0 && over_curve) { 2 } else if drag_eid == pack_eid || drag_eid == limit_eid || over_pack { 1 } else { 0 };
            if surf != 0 {
                let b = ui.bounds_of(if surf == 1 { pack_eid } else { curve_eid });
                if b.size.width > 1.0 {
                    cs.drag_surface = surf;
                    cs.drag_bounds = b;
                    cs.drag_origin_x = ui.mouse_pos.x;
                    cs.drag_origin_y = ui.mouse_pos.y;
                    cs.drag_offset_x = 0.0;
                    if surf == 1 {
                        // Pill-grab offset when clicking inside top handle band
                        let rel_y = ui.mouse_pos.y - b.origin.y;
                        if rel_y >= 0.0 && rel_y <= 48.0 {
                            let handle_x = b.origin.x + b.size.width * (BATTERY_LEFT + BATTERY_WIDTH * ((cs.limit / 100.0) as f32)) / 1000.0;
                            if abs(ui.mouse_pos.x - handle_x) <= 34.0 {
                                cs.drag_offset_x = ui.mouse_pos.x - handle_x;
                            }
                        }
                    }
                    cs.drag_active = true;
                    cs.drag_limit = max(cs.options.min_limit, min(100.0, surface_limit(surf, b, ui.mouse_pos.x - cs.drag_offset_x)));
                    ui.focused_eid = limit_eid;
                }
            }
        } else {
            let dx = abs(ui.mouse_pos.x - cs.drag_origin_x);
            let dy = abs(ui.mouse_pos.y - cs.drag_origin_y);
            if !cs.drag_active {
                if dy > 5.0 && dy > dx {
                    cs.drag_surface = 0;
                    cs.drag_active = false;
                } else if dx >= 5.0 {
                    cs.drag_active = true;
                }
            }
            if cs.drag_active {
                cs.drag_limit = max(cs.options.min_limit, min(100.0, surface_limit(cs.drag_surface, cs.drag_bounds, ui.mouse_pos.x - cs.drag_offset_x)));
            }
        }
    } else if cs.drag_surface != 0 {
        let was_active = cs.drag_active;
        let committed = cs.drag_limit;
        cs.drag_surface = 0;
        cs.drag_active = false;
        if was_active {
            cs.settle_limit(committed);
        }
    }

    let eff_limit = if cs.drag_surface != 0 && cs.drag_active { cs.drag_limit } else { cs.limit };
    let det = cs.detail();
    let power = current_power(cs);
    let eta_s = eta_seconds(cs.options, det.charge, eff_limit);

    let state_word = match cs.session_state {
        Charging => kui::tr(ui, "Charging", "正在充电"),
        Stopped => kui::tr(ui, "Stopped", "已停止"),
        Complete => kui::tr(ui, "Charged to limit", "已达充电上限"),
    };
    let action_word = match cs.session_state {
        Charging => kui::tr(ui, "Stop charging", "停止充电"),
        Stopped => kui::tr(ui, "Resume charging", "继续充电"),
        Complete => kui::tr(ui, "Start new session", "开始新会话"),
    };

    var time_val: u8[>..] = [];
    if cs.session_state == ChargeSessionState.Charging {
        time_val.append(fmt_time_label(ui, eta_s));
    } else if cs.session_state == ChargeSessionState.Stopped {
        time_val.append(kui::tr(ui, "Paused", "已暂停"));
    } else {
        time_val.append(kui::tr(ui, "Done", "已完成"));
    }

    var spoken: u8[>..] = [];
    if cs.session_state == ChargeSessionState.Charging && eta_s > 0.0 {
        format(spoken, kui::tr(ui, "Charge limit", "充电上限"), " ", (eff_limit + 0.5) as i64, "%, ", kui::tr(ui, "about", "约剩"), " ", time_val);
    } else {
        format(spoken, kui::tr(ui, "Charge limit", "充电上限"), " ", (eff_limit + 0.5) as i64, "%");
    }

    let measured_w = ui.bounds_of(root_eid).size.width;
    let card_w = if measured_w > 1.0 {
        kui_ui::clampf(measured_w, 210.0, 761.0)
    } else {
        kui_ui::clampf(ui.viewport_w - 24.0, 210.0, 761.0)
    };
    let narrow = card_w < 420.0;
    let side_by_side = card_w >= 480.0;
    let compact_stats = card_w < 580.0;
    let pad_px: f32 = if narrow { 16.0 } else if card_w < 560.0 { 20.0 } else { 32.0 };
    let inner_w = max(120.0, card_w - pad_px * 2.0 - 2.0);
    let pack_h = inner_w * 0.24;
    let accent = if cs.options.has_accent { cs.options.accent } else { p.bright };
    let chg_frac = (det.charge / 100.0) as f32;
    let lim_frac = (eff_limit / 100.0) as f32;

    var chg_pct_str: u8[>..] = [];
    format(chg_pct_str, (det.charge + 0.5) as i64, "%");
    var lim_pct_str: u8[>..] = [];
    format(lim_pct_str, (eff_limit + 0.5) as i64, "%");

    let state_icon = match cs.session_state {
        Charging => paint_bolt_mark(ui, p.secondary),
        Stopped => kui::glyph_icon(ui, kui::Glyph.Pause, 16.0, p.secondary),
        Complete => kui::glyph_icon(ui, kui::Glyph.Check, 16.0, p.secondary),
    };

    let header_h: f32 = if card_w >= 600.0 { 94.0 } else if side_by_side { 80.0 } else { 72.0 };
    let pct_sz: f32 = if card_w >= 600.0 { 72.0 } else if side_by_side { 56.0 } else { 44.0 };
    let pct_lh: f32 = if card_w >= 600.0 { 72.0 } else if side_by_side { 58.0 } else { 46.0 };

    var title_col = kui_ui::div(ui)
        .flex_1()
        .min_w_0()
        .flex_col()
        .child(
            kui_ui::text_el(ui, cs.options.title)
                .id("charge-title")
                .role(kgpui::Role.Heading)
                .text_size(16.0)
                .line_height(19.0)
                .font_medium()
                .text_color(p.ink)
        );
    if cs.options.location.len > 0 {
        title_col = title_col.child(
            kui_ui::text_el(ui, cs.options.location)
                .text_size(14.0)
                .line_height(19.0)
                .text_color(p.secondary)
        );
    }

    let header = kui_ui::div(ui)
        .w_full()
        .h(header_h)
        .flex_row()
        .items_start()
        .justify_between()
        .gap(12.0)
        .child(title_col)
        .child(
            kui_ui::div(ui)
                .flex_none()
                .flex_col()
                .items_end()
                .child(
                    kui_ui::text_el(ui, chg_pct_str)
                        .text_size(pct_sz)
                        .line_height(pct_lh)
                        .text_color(p.ink)
                        .whitespace_nowrap()
                )
                .child(
                    kui_ui::div(ui)
                        .flex_row()
                        .items_center()
                        .gap(4.0)
                        .child(state_icon)
                        .child(kui_ui::text_el(ui, state_word).text_size(14.0).text_color(p.secondary).whitespace_nowrap())
                )
        );

    let lim_x = kui_ui::clampf(inner_w * (BATTERY_LEFT + BATTERY_WIDTH * lim_frac) / 1000.0, 0.0, inner_w);
    let badge_left = kui_ui::clampf(lim_x - 32.0, 0.0, max(0.0, inner_w - 64.0));
    let drag_live = cs.drag_surface != 0 && cs.drag_active;
    let helper_copy = kui::tr(
        ui,
        "Drag across the pack or the curve to set the charge limit.",
        "拖动电池或曲线可设置上限。",
    );

    let pack_stage = kui_ui::div(ui)
        .id_u64(pack_eid)
        .relative()
        .w_full()
        .h(pack_h + 58.0)
        .flex_none()
        .cursor_ew_resize()
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(0.0)
                .top(58.0)
                .child(paint_pack_canvas(ui, inner_w, pack_h, p, accent, chg_frac, lim_frac, cs.availability as f32, cs.travel as f32))
        )
        .child(
            kui_ui::div(ui)
                .absolute()
                .left(lim_x)
                .top(if drag_live { 25.0 } else { 28.0 })
                .w(1.0)
                .h(if drag_live { 33.0 } else { 30.0 })
                .bg(p.secondary.opacity(0.63))
        )
        .child(
            kui_ui::div(ui)
                .id_u64(limit_eid)
                .role(kgpui::Role.Slider)
                .aria_label(kui::tr(ui, "Charge limit", "充电上限"))
                .aria_value(spoken)
                .aria_numeric_value(eff_limit)
                .aria_min_numeric_value(cs.options.min_limit)
                .aria_max_numeric_value(100.0)
                .aria_numeric_value_step(1.0)
                .aria_description(helper_copy)
                .tab_index(0)
                .focus_ring(p.focus)
                .absolute()
                .left(badge_left)
                .top(if drag_live { -3.0 } else { 0.0 })
                .w(64.0)
                .h(44.0)
                .rounded(r_surf)
                .flex_row()
                .items_center()
                .justify_center()
                .child(
                    kui_ui::div(ui)
                        .h(26.0)
                        .px_pad(9.0)
                        .rounded(r_surf)
                        .border_1()
                        .border_color(p.faint.opacity(0.42))
                        .bg(p.stage)
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .child(kui_ui::text_el(ui, lim_pct_str).text_size(12.0).font_medium().text_color(p.ink).whitespace_nowrap())
                )
        );

    // Charge curve plot + 2x2 readouts
    let mid_gap: f32 = if card_w < 560.0 { 16.0 } else { 24.0 };
    let plot_w = if side_by_side { max(120.0, (inner_w - mid_gap) * 0.545) } else { inner_w };
    let plot_h: f32 = if side_by_side { 163.0 } else { 170.0 };

    var curve_sub: u8[>..] = [];
    format(curve_sub, (power + 0.5) as i64, " kW ", kui::tr(ui, "at", "·"), " ", (det.charge + 0.5) as i64, "%");
    var max_kw_str: u8[>..] = [];
    format(max_kw_str, (cs.options.max_power + 0.5) as i64, " kW");

    let plot_box = kui_ui::div(ui)
        .flex_1()
        .min_w_0()
        .flex_col()
        .gap(8.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .justify_between()
                .gap(6.0)
                .child(kui_ui::text_el(ui, kui::tr(ui, "Charge curve", "充电曲线")).text_size(14.0).text_color(p.ink))
                .child(kui_ui::text_el(ui, curve_sub).text_size(14.0).text_color(p.faint).whitespace_nowrap())
        )
        .child(
            kui_ui::div(ui)
                .id_u64(curve_eid)
                .relative()
                .w_full()
                .h(plot_h)
                .cursor_ew_resize()
                .child(paint_curve_canvas(ui, plot_w, plot_h, cs.options, p, accent, chg_frac, lim_frac, cs.availability as f32))
                .child(
                    kui_ui::div(ui)
                        .absolute()
                        .left(0.0)
                        .top(0.0)
                        .child(kui_ui::text_el(ui, max_kw_str).text_size(12.0).text_color(p.faint))
                )
        )
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .justify_between()
                .child(kui_ui::text_el(ui, "0%").text_size(12.0).text_color(p.faint))
                .child(kui_ui::text_el(ui, "50%").text_size(12.0).text_color(p.faint))
                .child(kui_ui::text_el(ui, "100%").text_size(12.0).text_color(p.faint))
        );

    var r0_val: u8[>..] = [];
    format(r0_val, (power + 0.5) as i64, " kW");
    var r1_val: u8[>..] = [];
    format(r1_val, fmt_1dp(det.energy), " kWh");
    var r2_lbl: u8[>..] = [];
    format(r2_lbl, kui::tr(ui, "Time to", "充至"), " ", (eff_limit + 0.5) as i64, "%");
    let r3_val = kui::format_money(det.cost, cs.options.currency, cs.options.locale);

    let val_sz: f32 = if compact_stats { 17.0 } else { 22.0 };
    let cell_px: f32 = if compact_stats { 12.0 } else { 16.0 };

    let cell00 = kui_ui::div(ui).flex_1().min_w_0().px_pad(cell_px).py_pad(10.0).border_b_1().border_r_1().border_color(p.line).flex_col().justify_center().gap(2.0).overflow_hidden()
        .child(kui_ui::text_el(ui, kui::tr(ui, "Power", "功率")).text_size(12.0).text_color(p.faint).whitespace_nowrap())
        .child(kui_ui::text_el(ui, r0_val).text_size(val_sz).text_color(p.ink).whitespace_nowrap());
    let cell01 = kui_ui::div(ui).flex_1().min_w_0().px_pad(cell_px).py_pad(10.0).border_b_1().border_color(p.line).flex_col().justify_center().gap(2.0).overflow_hidden()
        .child(kui_ui::text_el(ui, kui::tr(ui, "Energy added", "已充电量")).text_size(12.0).text_color(p.faint).whitespace_nowrap())
        .child(kui_ui::text_el(ui, r1_val).text_size(val_sz).text_color(p.ink).whitespace_nowrap());
    let cell10 = kui_ui::div(ui).flex_1().min_w_0().px_pad(cell_px).py_pad(10.0).border_r_1().border_color(p.line).flex_col().justify_center().gap(2.0).overflow_hidden()
        .child(kui_ui::text_el(ui, r2_lbl).text_size(12.0).text_color(p.faint).whitespace_nowrap())
        .child(kui_ui::text_el(ui, time_val).text_size(val_sz).text_color(p.ink).whitespace_nowrap());
    let cell11 = kui_ui::div(ui).flex_1().min_w_0().px_pad(cell_px).py_pad(10.0).flex_col().justify_center().gap(2.0).overflow_hidden()
        .child(kui_ui::text_el(ui, kui::tr(ui, "Cost", "费用")).text_size(12.0).text_color(p.faint).whitespace_nowrap())
        .child(kui_ui::text_el(ui, r3_val).text_size(val_sz).text_color(p.ink).whitespace_nowrap());

    var stats_box = kui_ui::div(ui)
        .rounded(r_surf)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .child(kui_ui::div(ui).flex_1().flex_row().child(cell00).child(cell01))
        .child(kui_ui::div(ui).flex_1().flex_row().child(cell10).child(cell11));
    if side_by_side {
        stats_box = stats_box.flex_none().w_pct(0.455).h(213.0);
    } else {
        stats_box = stats_box.w_full().h(154.0);
    }

    var mid_row = if side_by_side {
        kui_ui::div(ui).w_full().mt(24.0).flex_row().gap(mid_gap)
    } else {
        kui_ui::div(ui).w_full().mt(24.0).flex_col().gap(mid_gap)
    };
    mid_row = mid_row.child(plot_box).child(stats_box);

    let btn_tone = if cs.session_state == ChargeSessionState.Charging { kui::Tone.Surface } else { kui::Tone.Primary };
    let btn_ink = if cs.session_state == ChargeSessionState.Charging { p.ink } else { p.inverse };
    let btn_icon = match cs.session_state {
        Charging => kui_ui::div(ui).flex_none().size(10.0).rounded(1.0).border_1().border_color(btn_ink),
        Stopped => paint_bolt_mark(ui, btn_ink),
        Complete => kui::glyph_icon(ui, kui::Glyph.Undo, 14.0, btn_ink),
    };

    var act_btn = kui::face(ui, "charge-session-action", action_word, 44.0, r_surf, btn_tone)
        .px_pad(16.0)
        .border_1()
        .border_color(if cs.session_state == ChargeSessionState.Charging { p.faint.opacity(0.38) } else { kui_ui::transparent_black() })
        .opacity(if ui.is_hovered(act_eid) { 0.87 } else { 1.0 })
        .child(btn_icon)
        .child(kui_ui::text_el(ui, action_word).text_size(14.0).font_medium().text_color(btn_ink).whitespace_nowrap());
    if narrow {
        act_btn = act_btn.w_full();
    } else {
        act_btn = act_btn.w(182.0);
    }

    var footer = if narrow {
        kui_ui::div(ui).w_full().mt(16.0).pt(16.0).border_t_1().border_color(p.line).flex_col().gap(12.0)
    } else {
        kui_ui::div(ui).w_full().mt(24.0).pt(16.0).border_t_1().border_color(p.line).flex_row().items_center().justify_between().gap(16.0)
    };
    footer = footer
        .child(kui_ui::text_el(ui, helper_copy).flex_1().min_w_0().text_size(14.0).text_color(p.faint))
        .child(act_btn);

    let root_label = if cs.options.label.len > 0 { cs.options.label } else { cs.options.title };

    let card = kui_ui::div(ui)
        .id_u64(root_eid)
        .role(kgpui::Role.Group)
        .aria_label(root_label)
        .w_full()
        .max_w(761.0)
        .p(pad_px)
        .rounded(r_surf)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .flex_col()
        .child(header)
        .child(pack_stage)
        .child(mid_row)
        .child(footer)
        .child(
            kui_ui::div(ui)
                .id("charge-announcement")
                .role(kgpui::Role.Status)
                .aria_label(spoken)
                .size(0.0)
        );

    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .child(card)
}

struct DemoSlot {
    inited: bool = false,
    session: ChargeSession = ChargeSession {},
}

var demo_slots: DemoSlot[8] = [DemoSlot {}; 8];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot_idx = if ui.preview_slot >= 0 && ui.preview_slot < 8 { ui.preview_slot } else { 0 };
    let ds .= demo_slots[slot_idx];
    let title = kui::tr(ui, "Fast charger 4", "4 号快充桩");
    let loc = kui::tr(ui, "Harbor Street hub, 150 kW", "港湾街充电站 · 150 kW");

    if kui_ui::begin_demo(ui, "charge-session", true) || !ds.inited {
        ds.inited = true;
        ds.session = new(default_options(title, loc)).with_id("charge-session");
    } else {
        ds.session.options.title.resize(0);
        ds.session.options.title.append(title[0..min(title.len, 96)]);
        ds.session.options.location.resize(0);
        ds.session.options.location.append(loc[0..min(loc.len, 128)]);
    }
    render(ds.session, ui)
}
