// OutreachBranches — Branching channel curves fanning out to Gmail, Slack, and Notion tiles with traveling light comets.
// Source-to-source pure-K translation of upstream `registry/src/components/outreach_branches.rs`.

namespace kui_outreach_branches;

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
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.pro_icons;
import primitives.brand_mark;
import components.pro_chrome;

// ── Upstream Channel Specs & Comet Math ──────────────────────────────────────

struct OutreachChannel {
    id_str: const u8[:] = "",
    name: const u8[:] = "",
    accent_hex: u32 = 0xff8a96,
}

struct TileSpec {
    x: f32,
    y: f32,
    side: f32,
    rx: f32,
    id_str: const u8[:],
    name: const u8[:],
    accent_hex: u32,
}

fn default_outreach_channels() -> OutreachChannel[3] {
    [
        OutreachChannel { id_str: "gmail", name: "Gmail", accent_hex: 0xff8a96 },
        OutreachChannel { id_str: "slack", name: "Slack", accent_hex: 0xc8a8e5 },
        OutreachChannel { id_str: "notion", name: "Notion", accent_hex: 0x8e9dff },
    ]
}

fn tile_spec(b: i64) -> TileSpec {
    if b == 0 {
        return TileSpec { x: 44.0, y: 130.0, side: 56.0, rx: 12.0, id_str: "gmail", name: "Gmail", accent_hex: 0xff8a96 };
    }
    if b == 1 {
        return TileSpec { x: 128.0, y: 120.0, side: 64.0, rx: 14.0, id_str: "slack", name: "Slack", accent_hex: 0xc8a8e5 };
    }
    TileSpec { x: 220.0, y: 130.0, side: 56.0, rx: 12.0, id_str: "notion", name: "Notion", accent_hex: 0x8e9dff }
}

fn is_reduced(ui: const kui_ui::Ui&) -> bool {
    kui::disabled_motion() || ui.reduced_motion
}

// Evaluate `cubic-bezier(0.7, 0.0, 0.3, 1.0)` matching upstream pulse easing.
fn pulse_bezier(t_in: f32) -> f32 {
    let t = max(0.0, min(1.0, t_in));
    if t <= 0.0 || t >= 1.0 { return t; }
    var u = t;
    for _ in 0..7 {
        let inv = 1.0 - u;
        let x = 3.0 * inv * inv * u * 0.7 + 3.0 * inv * u * u * 0.3 + u * u * u;
        let dx = 3.0 * inv * inv * 0.7 + 6.0 * inv * u * (0.3 - 0.7) + 3.0 * u * u * 0.7;
        if abs(dx) < 1e-5 { break; }
        u = max(0.0, min(1.0, u - (x - t) / dx));
    }
    let inv = 1.0 - u;
    3.0 * inv * u * u + u * u * u
}

// Sample the horizontal 4-stop pulse gradient (`x` in `40..280`).
fn pulse_gradient_color(art_x: f32) -> kgpui::Hsla {
    let u = max(0.0, min(1.0, (art_x - 40.0) / 240.0));
    let c0 = kui_ui::rgb(0xff8a96);
    let c1 = kui_ui::rgb(0xffa77f);
    let c2 = kui_ui::rgb(0xb98ee5);
    let c3 = kui_ui::rgb(0x8e9dff);
    if u < 0.33 { return kui::pro_mix_color(c0, c1, u / 0.33); }
    if u < 0.66 { return kui::pro_mix_color(c1, c2, (u - 0.33) / 0.33); }
    kui::pro_mix_color(c2, c3, (u - 0.66) / 0.34)
}

fn center_edge_color(u_in: f32, dark: bool) -> kgpui::Hsla {
    let gray = if dark { kui_ui::rgb(0x3a3a3f) } else { kui_ui::rgb(0xe4e7ec) };
    let s1 = kui_ui::rgb(0xffb5bc);
    let s2 = kui_ui::rgb(0xffc5ab);
    let s3 = kui_ui::rgb(0xd5bbef);
    let s4 = kui_ui::rgb(0xb5c0ff);
    let u = max(0.0, min(1.0, u_in));
    if u < 0.18 { return kui::pro_mix_color(gray, s1, u / 0.18); }
    if u < 0.40 { return kui::pro_mix_color(s1, s2, (u - 0.18) / 0.22); }
    if u < 0.60 { return kui::pro_mix_color(s2, s3, (u - 0.40) / 0.20); }
    if u < 0.82 { return kui::pro_mix_color(s3, s4, (u - 0.60) / 0.22); }
    kui::pro_mix_color(s4, gray, (u - 0.82) / 0.18)
}

fn eval_branch_pt(branch: i64, t: f32) -> f32, f32 {
    let x0: f32 = 160.0;
    let y0: f32 = 52.0;
    if branch == 1 {
        return x0, y0 + (120.0 - y0) * t;
    }
    let tx: f32 = if branch == 0 { 72.0 } else { 248.0 };
    let ty: f32 = 130.0;
    let inv = 1.0 - t;
    let bx = inv * inv * inv * x0 + 3.0 * inv * inv * t * 160.0 + 3.0 * inv * t * t * tx + t * t * t * tx;
    let by = inv * inv * inv * y0 + 3.0 * inv * inv * t * 86.0 + 3.0 * inv * t * t * 86.0 + t * t * t * ty;
    return bx, by;
}

// Fill half of a destination tile's rounded-rectangle perimeter from top-center to bottom-center.
fn fill_tile_half_pts(tile: TileSpec, left_half: bool, xs: f32[..48]&, ys: f32[..48]&) {
    xs.resize(0);
    ys.resize(0);
    let cx_mid = tile.x + tile.side * 0.5;
    let r = tile.rx;
    let pi_f = PI as f32;
    let hpi = pi_f * 0.5;
    xs.push(cx_mid);
    ys.push(tile.y);
    if left_half {
        for i in 1..7 {
            let u: f32 = i / 6.0;
            xs.push(cx_mid + (tile.x + r - cx_mid) * u);
            ys.push(tile.y);
        }
        for i in 1..9 {
            let a = -hpi - (i / 8.0) * hpi;
            xs.push(tile.x + r + r * cos(a));
            ys.push(tile.y + r + r * sin(a));
        }
        for i in 1..11 {
            let u: f32 = i / 10.0;
            xs.push(tile.x);
            ys.push(tile.y + r + (tile.side - 2.0 * r) * u);
        }
        for i in 1..9 {
            let a = pi_f - (i / 8.0) * hpi;
            xs.push(tile.x + r + r * cos(a));
            ys.push(tile.y + tile.side - r + r * sin(a));
        }
        for i in 1..7 {
            let u: f32 = i / 6.0;
            xs.push(tile.x + r + (cx_mid - (tile.x + r)) * u);
            ys.push(tile.y + tile.side);
        }
    } else {
        let rx_e = tile.x + tile.side;
        for i in 1..7 {
            let u: f32 = i / 6.0;
            xs.push(cx_mid + (rx_e - r - cx_mid) * u);
            ys.push(tile.y);
        }
        for i in 1..9 {
            let a = -hpi + (i / 8.0) * hpi;
            xs.push(rx_e - r + r * cos(a));
            ys.push(tile.y + r + r * sin(a));
        }
        for i in 1..11 {
            let u: f32 = i / 10.0;
            xs.push(rx_e);
            ys.push(tile.y + r + (tile.side - 2.0 * r) * u);
        }
        for i in 1..9 {
            let a = (i / 8.0) * hpi;
            xs.push(rx_e - r + r * cos(a));
            ys.push(tile.y + tile.side - r + r * sin(a));
        }
        for i in 1..7 {
            let u: f32 = i / 6.0;
            xs.push(rx_e - r + (cx_mid - (rx_e - r)) * u);
            ys.push(tile.y + tile.side);
        }
    }
}

// Paint a 4-layer tapered comet pulse along polyline `(xs, ys)` matching upstream `strokeDasharray` stack.
fn paint_comet_along(
    pb: kui_ui::PathBuilder&,
    dl: kui_ui::DrawList&,
    xs: const f32[:],
    ys: const f32[:],
    progress: f32,
    max_opacity: f32,
    stroke_w: f32,
    s: f32,
) {
    let n = xs.len;
    if n < 2 || max_opacity <= 0.004 { return; }
    var cum: f32[..64] = [];
    var total: f32 = 0.0;
    cum.push(0.0);
    var i: i64 = 1;
    while i < n {
        let dx = xs[i] - xs[i - 1];
        let dy = ys[i] - ys[i - 1];
        total += sqrt(dx * dx + dy * dy);
        cum.push(total);
        i += 1;
    }
    if total < 0.001 { return; }

    let head_pct = -18.0 + max(0.0, min(1.0, progress)) * 136.0;
    let dash_pcts: f32[4] = [36.0, 25.0, 15.0, 7.0];
    let rel_alphas: f32[4] = [0.18, 0.38, 0.70, 1.0];

    for li in 0..4 {
        let half = dash_pcts[li] * 0.5;
        let s0 = max(0.0, min(total, (head_pct - half) / 100.0 * total));
        let s1 = max(0.0, min(total, (head_pct + half) / 100.0 * total));
        if s1 - s0 <= 0.25 { continue; }
        let mid_s = (s0 + s1) * 0.5;
        var sample_x = xs[0];
        pb.reset();
        var started = false;
        var j: i64 = 0;
        while j < n - 1 {
            let a_s = cum[j];
            let b_s = cum[j + 1];
            if a_s <= mid_s && mid_s <= b_s {
                let u = max(0.0, min(1.0, (mid_s - a_s) / max(1e-5, b_s - a_s)));
                sample_x = xs[j] + (xs[j + 1] - xs[j]) * u;
            }
            if b_s <= s0 || a_s >= s1 {
                j += 1;
                continue;
            }
            let seg_len = max(1e-5, b_s - a_s);
            let u0 = max(0.0, min(1.0, (s0 - a_s) / seg_len));
            let u1 = max(0.0, min(1.0, (s1 - a_s) / seg_len));
            let p0 = kui_ui::point((xs[j] + (xs[j + 1] - xs[j]) * u0) * s, (ys[j] + (ys[j + 1] - ys[j]) * u0) * s);
            let p1 = kui_ui::point((xs[j] + (xs[j + 1] - xs[j]) * u1) * s, (ys[j] + (ys[j + 1] - ys[j]) * u1) * s);
            if !started { pb.move_to(p0); started = true; }
            pb.line_to(p1);
            j += 1;
        }
        if started {
            let col = pulse_gradient_color(sample_x).with_alpha(min(1.0, rel_alphas[li] * max_opacity));
            pb.stroke_into(dl, stroke_w, col);
        }
    }
}

// Evaluate `(has_line, line_prog, has_wrap, wrap_prog, land_glow)` for one branch at `cycle_t`.
fn branch_phase_state(cycle_t: f32) -> bool, f32, bool, f32, f32 {
    let t = cycle_t - floor(cycle_t);
    var has_line = false;
    var lp: f32 = 0.0;
    if t <= 0.40 {
        has_line = true;
        lp = pulse_bezier(t / 0.40);
    }
    var has_wrap = false;
    var wp: f32 = 0.0;
    if t >= 0.233 && t <= 0.618 {
        has_wrap = true;
        wp = pulse_bezier((t - 0.233) / (0.618 - 0.233));
    }
    var glow: f32 = 0.0;
    if t >= 0.20 && t <= 0.72 {
        let u = (t - 0.20) / 0.52;
        glow = max(0.0, min(1.0, sin(u * PI)));
    }
    return has_line, lp, has_wrap, wp, glow;
}

fn slide_get(s: kui_ui::Slide&, ui: kui_ui::Ui&, reduced: bool) -> f32 {
    let v, act = s.value(reduced);
    if act { ui.request_animation_frame(); }
    v
}

// Bare multi-color channel SVG artwork directly inside destination tile (NO nested pro_app_tile box!)
fn render_channel_artwork(ui: kui_ui::Ui&, channel_id: const u8[:], width: f32, dark: bool) -> kui_ui::El {
    let ink = if dark { kui_ui::rgb(0xededef) } else { kui_ui::rgb(0x18181b) };
    let artwork = kui::pro_app_artwork(channel_id);
    if artwork.len > 0 {
        return kui_ui::svg_el(ui, artwork, width, 24.0, ink);
    }
    if channel_id == "notion" || channel_id == "Notion" {
        return kui::brand_mark_el(ui, kui::BrandMark.Notion, width, ink);
    }
    let bm, ok = kui::infer_app_brand(channel_id);
    if ok {
        return kui::brand_mark_el(ui, bm, width, ink);
    }
    kui::pro_icon(ui, kui::ProIcon.Sparkles, width * 0.72, ink)
}

// ── State & Builders ─────────────────────────────────────────────────────────

struct OutreachBranches {
    id_str: const u8[:] = "outreach-branches",
    label: const u8[:] = "",
    channels: OutreachChannel[3] = [
        OutreachChannel { id_str: "gmail", name: "Gmail", accent_hex: 0xff8a96 },
        OutreachChannel { id_str: "slack", name: "Slack", accent_hex: 0xc8a8e5 },
        OutreachChannel { id_str: "notion", name: "Notion", accent_hex: 0x8e9dff },
    ],
    height_opt: f32 = 0.0,
    loading: bool = false,
    empty: bool = false,
    playing: bool = true,
    focused_branch: i64 = -1,
    hovered_branch: i64 = -1,
    source_hovered: bool = false,
    tile_was_down: bool[3] = [false, false, false],
    apex_was_down: bool = false,
    event_triggered: i64 = -2, // -2 none, -1 all, 0..2 branch
    branch_illum: kui_ui::Slide[3] = [kui_ui::Slide {}, kui_ui::Slide {}, kui_ui::Slide {}],
    tile_press: kui_ui::Slide[3] = [kui_ui::Slide {}, kui_ui::Slide {}, kui_ui::Slide {}],
    apex_illum: kui_ui::Slide = kui_ui::Slide {},
    apex_press: kui_ui::Slide = kui_ui::Slide {},
    burst_at: f64[3] = [-10.0, -10.0, -10.0],
    started_at: f64 = 0.0,
    inited: bool = false,
}

fn new(id: const u8[:] = "outreach-branches") -> OutreachBranches {
    OutreachBranches {
        id_str: id,
        channels: default_outreach_channels(),
        branch_illum: [kui_ui::slide_snappy(0.0), kui_ui::slide_snappy(0.0), kui_ui::slide_snappy(0.0)],
        tile_press: [kui_ui::slide_snappy(0.0), kui_ui::slide_snappy(0.0), kui_ui::slide_snappy(0.0)],
        apex_illum: kui_ui::slide_snappy(0.0),
        apex_press: kui_ui::slide_snappy(0.0),
        started_at: kui_ui::now_secs(),
        inited: true,
        ..
    }
}

fn with_label(st: OutreachBranches, lbl: const u8[:]) -> OutreachBranches {
    var out = st;
    out.label = lbl;
    out
}

fn with_channels(st: OutreachBranches, chs: OutreachChannel[3]) -> OutreachBranches {
    var out = st;
    out.channels = chs;
    out
}

fn with_playing(st: OutreachBranches, on: bool) -> OutreachBranches {
    var out = st;
    out.playing = on;
    out
}

fn with_focused_branch(st: OutreachBranches, b: i64) -> OutreachBranches {
    var out = st;
    out.focused_branch = if b >= 0 && b < 3 { b } else { -1 };
    out
}

fn with_height(st: OutreachBranches, h: f32) -> OutreachBranches {
    var out = st;
    out.height_opt = max(0.0, h);
    out
}

fn with_loading(st: OutreachBranches, on: bool) -> OutreachBranches {
    var out = st;
    out.loading = on;
    out
}

fn with_empty(st: OutreachBranches, on: bool) -> OutreachBranches {
    var out = st;
    out.empty = on;
    out
}

fn trigger_branch(st: OutreachBranches&, b: i64, ui: kui_ui::Ui&) {
    if b < 0 || b >= 3 { return; }
    st.burst_at[b] = kui_ui::now_secs();
    st.focused_branch = if st.focused_branch == b { -1 } else { b };
    st.event_triggered = b;
    ui.request_animation_frame();
}

fn trigger_all(st: OutreachBranches&, ui: kui_ui::Ui&) {
    let now = kui_ui::now_secs();
    st.burst_at[0] = now;
    st.burst_at[1] = now;
    st.burst_at[2] = now;
    st.focused_branch = -1;
    st.event_triggered = -1;
    ui.request_animation_frame();
}

fn ensure_init(st: OutreachBranches&, now: f64) {
    if !st.inited {
        st.channels = default_outreach_channels();
        st.branch_illum = [kui_ui::slide_snappy(0.0), kui_ui::slide_snappy(0.0), kui_ui::slide_snappy(0.0)];
        st.tile_press = [kui_ui::slide_snappy(0.0), kui_ui::slide_snappy(0.0), kui_ui::slide_snappy(0.0)];
        st.apex_illum = kui_ui::slide_snappy(0.0);
        st.apex_press = kui_ui::slide_snappy(0.0);
        st.started_at = now;
        st.inited = true;
    }
}

fn render(st: OutreachBranches&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let dark = kui::theme_global().mode == kui::ThemeMode.Dark;
    let reduced = is_reduced(ui);
    let _zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let now = kui_ui::now_secs();
    ensure_init(st, now);
    st.event_triggered = -2;

    let base = kui_ui::eid_hash(st.id_str);
    let apex_id = kui_ui::eid_child(base, "apex-trigger");

    if st.loading {
        let phase = if reduced { 0.0 } else {
            let f = (now as f32) / 1.4;
            ui.request_animation_frame();
            f - floor(f)
        };
        return kui_ui::div(ui)
            .id_u64(base)
            .w_full()
            .h(if st.height_opt > 20.0 { st.height_opt } else { 260.0 })
            .flex_col()
            .items_center()
            .justify_center()
            .gap(16.0)
            .child(kui::pro_skeleton_bar_shimmer(ui, 2.0, 64.0, 1.0, phase))
            .child(
                kui_ui::div(ui)
                    .flex_row()
                    .items_center()
                    .gap(20.0)
                    .child(kui::pro_skeleton_bar_shimmer(ui, 68.0, 68.0, 14.0, phase))
                    .child(kui::pro_skeleton_bar_shimmer(ui, 78.0, 78.0, 16.0, phase))
                    .child(kui::pro_skeleton_bar_shimmer(ui, 68.0, 68.0, 14.0, phase))
            );
    }

    if st.empty {
        return kui_ui::div(ui)
            .id_u64(base)
            .w_full()
            .h(if st.height_opt > 20.0 { st.height_opt } else { 240.0 })
            .flex_col()
            .items_center()
            .justify_center()
            .child(kui::pro_empty_state(
                ui,
                kui::ProIcon.GitBranch,
                kui::tr(ui, "No outreach channels", "暂无外联渠道"),
                kui::tr(ui, "Connect destinations to route messages.", "连接目标渠道以启用分支路由。"),
            ));
    }

    // Interactions on apex trigger & 3 destination tiles
    st.source_hovered = ui.is_hovered(apex_id);
    let apex_down = ui.is_pressed(apex_id);
    if apex_down != st.apex_was_down {
        st.apex_was_down = apex_down;
        st.apex_press.duration(if apex_down { 1.0 } else { 0.0 }, if apex_down { 0.08 } else { 0.14 }, reduced);
    }
    var ptr_clicked = false;
    if ui.was_clicked(apex_id) {
        trigger_all(st, ui);
        ptr_clicked = true;
    }

    var new_hov: i64 = -1;
    var any_child_focused = ui.is_focused(apex_id);
    for b in 0..3 {
        let tid = kui_ui::eid_index(base, 20 + b);
        if ui.is_focused(tid) { any_child_focused = true; }
        if ui.is_hovered(tid) {
            new_hov = b;
            if st.hovered_branch != b {
                st.burst_at[b] = now;
            }
        }
        let t_down = ui.is_pressed(tid);
        if t_down != st.tile_was_down[b] {
            st.tile_was_down[b] = t_down;
            st.tile_press[b].duration(if t_down { 1.0 } else { 0.0 }, if t_down { 0.08 } else { 0.14 }, reduced);
        }
        if ui.was_clicked(tid) {
            trigger_branch(st, b, ui);
            ptr_clicked = true;
        }
    }
    st.hovered_branch = new_hov;

    // Focus-guarded keyboard controls with native K key names (`Right`/`Down`/`Left`/`Up`/`Return`/`Space`/`Escape`)
    if ui.is_focused(base) || any_child_focused {
        if ui.key_pressed_named("Right") || ui.key_pressed_named("Down") {
            let next = if st.focused_branch < 0 { 0 } else { (st.focused_branch + 1) % 3 };
            st.focused_branch = next;
            st.burst_at[next] = now;
            st.event_triggered = next;
        } else if ui.key_pressed_named("Left") || ui.key_pressed_named("Up") {
            let prev = if st.focused_branch < 0 { 2 } else { (st.focused_branch + 2) % 3 };
            st.focused_branch = prev;
            st.burst_at[prev] = now;
            st.event_triggered = prev;
        } else if !ptr_clicked && (ui.key_pressed_named("Return") || ui.key_pressed_named("Space")) {
            if st.focused_branch >= 0 {
                trigger_branch(st, st.focused_branch, ui);
            } else {
                trigger_all(st, ui);
            }
        } else if ui.key_pressed_named("Escape") {
            st.focused_branch = -1;
        }
    }

    // Evaluate staggered & burst light pulse phases
    let loop_secs: f32 = 4.2;
    let staggers: f32[3] = [0.6, 0.0, 1.2];
    let elapsed = (now - st.started_at) as f32;
    let animate_loop = st.playing && !reduced;

    var has_lines: bool[3] = [false, false, false];
    var line_progs: f32[3] = [0.0, 0.0, 0.0];
    var has_wraps: bool[3] = [false, false, false];
    var wrap_progs: f32[3] = [0.0, 0.0, 0.0];
    var land_glows: f32[3] = [0.0, 0.0, 0.0];
    var any_burst = false;

    for b in 0..3 {
        let b_age = (now - st.burst_at[b]) as f32;
        if b_age >= 0.0 && b_age < 2.6 && !reduced {
            any_burst = true;
            let hl, lp, hw, wp, gl = branch_phase_state(b_age / loop_secs);
            has_lines[b] = hl; line_progs[b] = lp;
            has_wraps[b] = hw; wrap_progs[b] = wp;
            land_glows[b] = gl;
        } else if animate_loop {
            let shifted = (elapsed - staggers[b]) / loop_secs;
            if shifted >= 0.0 {
                let hl, lp, hw, wp, gl = branch_phase_state(shifted);
                has_lines[b] = hl; line_progs[b] = lp;
                has_wraps[b] = hw; wrap_progs[b] = wp;
                land_glows[b] = gl;
            }
        }
    }

    if animate_loop || any_burst { ui.request_animation_frame(); }

    let active_focus = if st.hovered_branch >= 0 { st.hovered_branch } else { st.focused_branch };
    var illums: f32[3] = [0.0, 0.0, 0.0];
    var downs: f32[3] = [0.0, 0.0, 0.0];
    for b in 0..3 {
        let b_age = (now - st.burst_at[b]) as f32;
        let has_b = b_age < 2.6 && b_age >= 0.0;
        let tgt: f32 = if st.hovered_branch == b || st.source_hovered {
            1.0
        } else if st.focused_branch == b {
            0.85
        } else if has_b {
            0.65
        } else {
            0.0
        };
        if abs(st.branch_illum[b].to - tgt) > 0.002 {
            st.branch_illum[b].duration(tgt, 0.18, reduced);
        }
        illums[b] = max(0.0, min(1.0, slide_get(st.branch_illum[b], ui, reduced)));
        downs[b] = max(0.0, min(1.0, slide_get(st.tile_press[b], ui, reduced)));
    }
    let apex_tgt: f32 = if st.source_hovered { 1.0 } else { 0.0 };
    if abs(st.apex_illum.to - apex_tgt) > 0.002 {
        st.apex_illum.duration(apex_tgt, 0.18, reduced);
    }
    let apex_illum_v = max(0.0, min(1.0, slide_get(st.apex_illum, ui, reduced)));
    let apex_down_v = max(0.0, min(1.0, slide_get(st.apex_press, ui, reduced)));

    // Responsive measured scaling (`resolved_h = clamp(w * 2/3, 220, 420)`) — zero overflow at 320px/390px!
    let mb = ui.bounds_of(base);
    let vp_cap = max(240.0, ui.viewport_w - 16.0);
    let avail_w = if mb.size.width > 40.0 { min(mb.size.width, vp_cap) } else { vp_cap };
    let resolved_h = if st.height_opt > 20.0 { st.height_opt } else { kui_ui::clampf(avail_w * (2.0 / 3.0), 220.0, 420.0) };
    let s = min(avail_w / 320.0, resolved_h / 240.0);
    let stage_w = 320.0 * s;
    let stage_h = 240.0 * s;

    // ── Vector Canvas: 3 branching curves + apex halo + center pastel rim + 4-layer comets & tile wraps ──
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let base_line_col = if dark { kgpui::white().with_alpha(0.16) } else { kgpui::hsla(220.0 / 360.0, 0.13, 0.46, 0.22) };

    for b in 0..3 {
        let ch = st.channels[b];
        let illum = illums[b];
        let dim: f32 = if active_focus >= 0 && active_focus != b && illum < 0.05 { 0.48 } else { 1.0 };
        let sw = max(1.0, (1.2 + 0.9 * illum) * s);
        pb.reset();
        for k in 0..45 {
            let ax, ay = eval_branch_pt(b, k / 44.0);
            let pt = kui_ui::point(ax * s, ay * s);
            if k == 0 { pb.move_to(pt); } else { pb.line_to(pt); }
        }
        let acc = kui_ui::rgb(ch.accent_hex);
        let lit_col = kui::pro_mix_color(base_line_col.with_alpha(base_line_col.a * dim), acc.with_alpha(if dark { 0.68 } else { 0.78 }), illum * 0.85);
        pb.stroke_into(dl, sw, lit_col);
    }

    // Source apex node glow — ONLY visible when hovered or pressed (matching Rust!)
    if apex_illum_v > 0.01 || apex_down_v > 0.01 {
        let apex_r = (3.2 + 2.8 * apex_illum_v - 0.8 * apex_down_v) * s;
        pb.reset();
        pb.add_circle(160.0 * s, 52.0 * s, apex_r, 16);
        pb.fill_into(dl, kui_ui::rgb(0xb98ee5).with_alpha(min(0.65, 0.42 * apex_illum_v + 0.22 * apex_down_v)));
    }

    // Center Slack tile bottom pastel rim highlight
    let pi_f = PI as f32;
    let hpi = pi_f * 0.5;
    var rim_x: f32[..32] = [];
    var rim_y: f32[..32] = [];
    for k in 0..9 {
        let a = pi_f - (k / 8.0) * hpi;
        rim_x.push(142.0 + 14.0 * cos(a));
        rim_y.push(170.0 + 14.0 * sin(a));
    }
    for k in 1..11 {
        rim_x.push(142.0 + 36.0 * (k / 10.0));
        rim_y.push(184.0);
    }
    for k in 1..9 {
        let a = hpi - (k / 8.0) * hpi;
        rim_x.push(178.0 + 14.0 * cos(a));
        rim_y.push(170.0 + 14.0 * sin(a));
    }
    var ri: i64 = 0;
    while ri < rim_x.len - 1 {
        let u = ((rim_x[ri] + rim_x[ri + 1]) * 0.5 - 128.0) / 64.0;
        pb.reset();
        pb.move_to(kui_ui::point(rim_x[ri] * s, rim_y[ri] * s));
        pb.line_to(kui_ui::point(rim_x[ri + 1] * s, rim_y[ri + 1] * s));
        pb.stroke_into(dl, max(0.85, 0.9 * s), center_edge_color(u, dark));
        ri += 1;
    }

    // Flowing 4-layer colored comet pulses along branches and wrapping tile perimeters (Rust stroke/opacity)
    var b_xs: f32[..52] = [];
    var b_ys: f32[..52] = [];
    var l_xs: f32[..48] = [];
    var l_ys: f32[..48] = [];
    var r_xs: f32[..48] = [];
    var r_ys: f32[..48] = [];
    for b in 0..3 {
        let focus_sc: f32 = if active_focus >= 0 && active_focus != b { 0.35 } else { 1.0 };
        if has_lines[b] {
            b_xs.resize(0);
            b_ys.resize(0);
            for k in 0..49 {
                let ax, ay = eval_branch_pt(b, k / 48.0);
                b_xs.push(ax);
                b_ys.push(ay);
            }
            paint_comet_along(pb, dl, b_xs[..], b_ys[..], line_progs[b], 0.82 * focus_sc, max(1.0, 1.15 * s), s);
        }
        if has_wraps[b] {
            let spec = tile_spec(b);
            fill_tile_half_pts(spec, true, l_xs, l_ys);
            fill_tile_half_pts(spec, false, r_xs, r_ys);
            paint_comet_along(pb, dl, l_xs[..], l_ys[..], wrap_progs[b], 0.52 * focus_sc, max(0.9, 0.95 * s), s);
            paint_comet_along(pb, dl, r_xs[..], r_ys[..], wrap_progs[b], 0.52 * focus_sc, max(0.9, 0.95 * s), s);
        }
    }

    // ── Compose Art Stage: Under-Glows -> 3 App Tiles -> Canvas Overlay (Comets & Rim ON TOP!) -> Apex ──
    let tile_bg = p.logo_tile;
    let tile_border = if dark { kgpui::white().with_alpha(0.09) } else { kui_ui::rgb(0xe4e7ec) };
    let sliver_col = if dark { kui_ui::rgb(0x1a1a1c) } else { kui_ui::rgb(0xeaecef) };
    let shadow_col = if dark { kgpui::black().with_alpha(0.40) } else { kgpui::black().with_alpha(0.06) };

    var art_stage = kui_ui::div(ui).relative().w(stage_w).h(stage_h).flex_none();

    // Ambient center Slack pastel under-glow
    let cg_a = min(1.0, (if dark { 0.48 } else { 0.62 }) + 0.22 * land_glows[1]);
    art_stage = art_stage
        .child(kui_ui::radial_glow_el(ui, 120.0 * s, 56.0 * s, kui_ui::rgb(0xffa0ab).with_alpha(cg_a * 0.65)).absolute().left(110.0 * s - 60.0 * s).top(180.0 * s - 28.0 * s))
        .child(kui_ui::radial_glow_el(ui, 130.0 * s, 60.0 * s, kui_ui::rgb(0xc8a8e5).with_alpha(cg_a * 0.72)).absolute().left(160.0 * s - 65.0 * s).top(184.0 * s - 30.0 * s))
        .child(kui_ui::radial_glow_el(ui, 120.0 * s, 56.0 * s, kui_ui::rgb(0xa8b5ff).with_alpha(cg_a * 0.65)).absolute().left(210.0 * s - 60.0 * s).top(180.0 * s - 28.0 * s));

    // Landing blooms on left and right tiles
    for bi in 0..2 {
        let b: i64 = if bi == 0 { 0 } else { 2 };
        let bloom = land_glows[b] + (if active_focus == b { 0.45 } else { 0.0 });
        if bloom > 0.02 {
            let spec = tile_spec(b);
            let ch = st.channels[b];
            let gw = 104.0 * s;
            let gh = 48.0 * s;
            let cx_a = spec.x + spec.side * 0.5;
            let cy_a = spec.y + spec.side;
            art_stage = art_stage.child(
                kui_ui::radial_glow_el(ui, gw, gh, kui_ui::rgb(ch.accent_hex).with_alpha(min(0.68, bloom * (if dark { 0.48 } else { 0.62 }))))
                    .absolute()
                    .left(cx_a * s - gw * 0.5)
                    .top(cy_a * s - gh * 0.45)
            );
        }
    }

    // Three tactile destination tiles (mounted BEFORE canvas layer so comets & rim paint ON TOP!)
    for b in 0..3 {
        let spec = tile_spec(b);
        let ch = st.channels[b];
        let illum = illums[b];
        let down = downs[b];
        let lift = (-2.0 * illum * (1.0 - down) + 1.6 * down) * s;
        let press_inset = 1.1 * down * s;
        let tx = spec.x * s + press_inset;
        let ty = spec.y * s + lift + press_inset;
        let t_side = max(16.0, spec.side * s - press_inset * 2.0);
        let t_rx = spec.rx * s;
        // Exact Rust mark width: b==1 ? 28.0 : 30.0 (previously swapped!)
        let mark_w = (if b == 1 { 28.0 } else { 30.0 }) * s * (1.0 - 0.06 * down);
        let border_mix = min(1.0, land_glows[b] * 0.75 + illum * 0.72 + down * 0.35);
        let border_c = kui::pro_mix_color(tile_border, kui_ui::rgb(ch.accent_hex).with_alpha(if dark { 0.60 } else { 0.80 }), border_mix);
        let tid = kui_ui::eid_index(base, 20 + b);

        // Soft drop shadow
        art_stage = art_stage.child(
            kui_ui::div(ui)
                .absolute()
                .left(tx + 1.0 * s)
                .top(ty + (3.0 - 1.2 * down) * s)
                .size(max(4.0, t_side - 2.0 * s))
                .rounded(t_rx)
                .bg(shadow_col)
        );

        // Tile body with inner bevel lip + BARE multi-color app SVG (no double-boxed pro_app_tile!)
        art_stage = art_stage.child(
            kui_ui::div(ui)
                .id_u64(tid)
                .role(kgpui::Role.Button)
                .aria_label(ch.name)
                .tab_index(0)
                .focus_ring(p.focus)
                .absolute()
                .left(tx)
                .top(ty)
                .size(t_side)
                .rounded(t_rx)
                .bg(sliver_col)
                .border_1()
                .border_color(border_c)
                .overflow_hidden()
                .cursor_pointer()
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .h(max(1.0, t_side - (2.4 - 1.4 * down) * s))
                        .rounded(max(2.0, t_rx - 0.8 * s))
                        .bg(tile_bg)
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .child(render_channel_artwork(ui, ch.id_str, mark_w, dark))
                )
        );
    }

    // Curves, center pastel rim & perimeter-wrapping comets painted AFTER tiles (Rust Z-order!)
    art_stage = art_stage.child(kui_ui::canvas_el(ui, stage_w, stage_h, dl.vertices).absolute().left(0.0).top(0.0));

    // Source apex trigger button at `(160, 52)`
    let apex_hit = max(20.0, 24.0 * s);
    art_stage = art_stage.child(
        kui_ui::div(ui)
            .id_u64(apex_id)
            .role(kgpui::Role.Button)
            .aria_label(kui::tr(ui, "Send pulse to all channels", "向所有渠道发送脉冲"))
            .tab_index(0)
            .focus_ring(p.focus)
            .absolute()
            .left(160.0 * s - apex_hit * 0.5)
            .top(52.0 * s - apex_hit * 0.5)
            .size(apex_hit)
            .rounded_full()
            .cursor_pointer()
    );

    let a11y = if st.label.len > 0 {
        st.label
    } else {
        kui::tr(
            ui,
            "Lines branching out to Gmail, Slack and Notion tiles",
            "分支连接至 Gmail、Slack 与 Notion 卡片的动态流向插画",
        )
    };

    kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Image)
        .aria_label(a11y)
        .tab_index(0)
        .focus_ring(p.focus)
        .rounded(14.0)
        .w_full()
        .min_h(stage_h)
        .flex_row()
        .items_center()
        .justify_center()
        .child(art_stage)
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid0 = kui_ui::eid_hash("demo:outreach_branches:main");
    let sid1 = kui_ui::eid_hash("demo:outreach_branches:illum");
    let sid2 = kui_ui::eid_hash("demo:outreach_branches:burst");
    var st = new("outreach-branches");
    {
        let r0 .= ui.state_of(sid0);
        if r0.initialized {
            st.playing = (r0.int_val & 1) != 0;
            st.focused_branch = ((r0.int_val >> 1) & 7) - 1;
            st.hovered_branch = ((r0.int_val >> 4) & 7) - 1;
            st.source_hovered = ((r0.int_val >> 7) & 1) != 0;
            st.started_at = r0.clock.start_secs;
            st.apex_illum = r0.primary_slide;
            st.apex_press = r0.secondary_slide;
        }
    }
    {
        let r1 .= ui.state_of(sid1);
        if r1.initialized {
            st.branch_illum[0] = r1.primary_slide;
            st.branch_illum[1] = r1.secondary_slide;
            st.branch_illum[2] = r1.hover_slide;
        }
    }
    {
        let r2 .= ui.state_of(sid2);
        if r2.initialized {
            st.burst_at[0] = r2.float_val;
            st.burst_at[1] = r2.float_val2;
            st.burst_at[2] = r2.clock.start_secs;
            st.tile_press[0] = r2.primary_slide;
            st.tile_press[1] = r2.secondary_slide;
            st.tile_press[2] = r2.press_slide;
        }
    }
    let out_el = render(st, ui);
    {
        let r0 .= ui.state_of(sid0);
        r0.initialized = true;
        r0.int_val = (if st.playing { 1 } else { 0 })
            | (((st.focused_branch + 1) & 7) << 1)
            | (((st.hovered_branch + 1) & 7) << 4)
            | (if st.source_hovered { 1 << 7 } else { 0 });
        r0.clock.start_secs = st.started_at;
        r0.primary_slide = st.apex_illum;
        r0.secondary_slide = st.apex_press;
    }
    {
        let r1 .= ui.state_of(sid1);
        r1.initialized = true;
        r1.primary_slide = st.branch_illum[0];
        r1.secondary_slide = st.branch_illum[1];
        r1.hover_slide = st.branch_illum[2];
    }
    {
        let r2 .= ui.state_of(sid2);
        r2.initialized = true;
        r2.float_val = st.burst_at[0] as f32;
        r2.float_val2 = st.burst_at[1] as f32;
        r2.clock.start_secs = st.burst_at[2];
        r2.primary_slide = st.tile_press[0];
        r2.secondary_slide = st.tile_press[1];
        r2.press_slide = st.tile_press[2];
    }

    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .justify_center()
        .p(12.0)
        .child(out_el)
}
