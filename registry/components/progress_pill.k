// ProgressPill — Slim floating agent progress pill with twinkling 3x3 pixel mark, step shimmer, and drifting under-glow.
// Source-to-source pure-K translation of upstream `registry/src/components/progress_pill.rs`.

namespace kui_progress_pill;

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
import components.pro_chrome;

// ── Upstream Step Evaluation & Pixel Mark Helpers ────────────────────────────

struct PillSnapshot {
    step_index: i64,
    done: bool,
    ratio: f32,
}

fn is_reduced(ui: const kui_ui::Ui&) -> bool {
    kui::disabled_motion() || ui.reduced_motion
}

fn default_step_label(ui: const kui_ui::Ui&, idx: i64) -> const u8[:] {
    if idx == 0 { return kui::tr(ui, "Read 24 sources", "阅读 24 份来源资料"); }
    if idx == 1 { return kui::tr(ui, "Pull the numbers", "提取核心指标数据"); }
    kui::tr(ui, "Draft the report", "撰写分析报告初稿")
}

fn evaluate_pill_snapshot(
    step_count: i64,
    initial_step: i64,
    hold_ms: i64,
    playing: bool,
    reduced_motion: bool,
    elapsed_ms: f64,
) -> PillSnapshot {
    let n = if step_count < 1 { 1 } else { step_count };
    let clamped_init = if initial_step >= n { n - 1 } else { initial_step };
    let ticks_tbl: f32[4] = [4.0, 11.0, 9.0, 6.0];

    if !playing || reduced_motion || hold_ms <= 0 {
        let tick_cap = ticks_tbl[clamped_init % 4] + 2.0;
        let sub = max(0.0, min(0.92, 1.0 / tick_cap));
        let ratio = min(0.97, (clamped_init + sub) / n);
        return PillSnapshot { step_index: clamped_init, done: false, ratio: ratio };
    }

    let step_dur: f64 = if hold_ms < 400 { 400.0 } else { hold_ms };
    let done_dur: f64 = step_dur * 0.8;
    let total_cycle: f64 = step_dur * n + done_dur;
    let raw = elapsed_ms + clamped_init * step_dur;
    let shifted = raw - floor(raw / total_cycle) * total_cycle;
    let active_span = step_dur * n;

    if shifted >= active_span {
        return PillSnapshot { step_index: n - 1, done: true, ratio: 1.0 };
    }
    var idx = floor(shifted / step_dur) as i64;
    if idx >= n { idx = n - 1; }
    let within_ms = max(0.0, shifted - idx * step_dur);
    let ticks = 1.0 + (floor(within_ms / 250.0) as f32);
    let cap = ticks_tbl[idx % 4] + 2.0;
    let sub = min(1.0, ticks / cap);
    let ratio = min(0.97, (idx + sub) / n);
    PillSnapshot { step_index: idx, done: false, ratio: ratio }
}

fn slide_get(s: kui_ui::Slide&, ui: kui_ui::Ui&, reduced: bool) -> f32 {
    let v, act = s.value(reduced);
    if act { ui.request_animation_frame(); }
    v
}

fn push_i64_str(buf: u8[..48]&, v: i64) {
    var n = v;
    if n < 0 { buf.push('-'); n = -n; }
    if n == 0 { buf.push('0'); return; }
    var rev: u8[..16] = [];
    while n > 0 {
        rev.push((48 + (n % 10)) as u8);
        n = n / 10;
    }
    var i = rev.len - 1;
    while i >= 0 { buf.push(rev[i]); i -= 1; }
}

// 3x3 mirrored twinkling pixel agent mark backed directly by `kui::agent_pixel_cells(seed)`!
fn render_circular_pixel_mark(
    ui: kui_ui::Ui&,
    seed: const u8[:],
    mark_color: kgpui::Hsla,
    tile_bg: kgpui::Hsla,
    working: bool,
    reduced: bool,
    elapsed_ms: f32,
) -> kui_ui::El {
    let cells = kui::agent_pixel_cells(seed);
    let wave_ms: f32[9] = [0.0, 140.0, 280.0, 140.0, 280.0, 420.0, 280.0, 420.0, 560.0];
    let sq: f32 = 3.75;
    let gap: f32 = 1.9;
    let tau_f = TAU as f32;

    var grid = kui_ui::div(ui).flex_col().gap(gap);
    for r in 0..3 {
        var row_el = kui_ui::div(ui).flex_row().items_center().gap(gap);
        for c in 0..3 {
            let i = r * 3 + c;
            let on = cells[i];
            var alpha: f32 = if on { 1.0 } else { 0.0 };
            if working && !reduced {
                let phase = ((elapsed_ms + wave_ms[i]) / 1200.0) * tau_f;
                let wave = 0.60 + 0.40 * cos(phase);
                alpha = if on { wave } else { 0.16 * wave };
            }
            row_el = row_el.child(
                kui_ui::div(ui)
                    .size(sq)
                    .rounded(0.95)
                    .bg(mark_color.with_alpha(mark_color.a * alpha))
            );
        }
        grid = grid.child(row_el);
    }

    kui_ui::div(ui)
        .size(48.0)
        .flex_none()
        .rounded_full()
        .bg(tile_bg)
        .flex_row()
        .items_center()
        .justify_center()
        .child(grid)
}

let PP_CAP_TEX_W: i32 = 240;
let PP_CAP_TEX_H: i32 = 72;
var pp_cap_tex: u8[69120] = [0; 69120];

fn pp_clamp_u8(v: f32) -> u8 {
    let c = kui_ui::clamp01(v) * 255.0 + 0.5;
    if c <= 0.0 { return 0; }
    if c >= 255.0 { return 255; }
    c as u8
}

fn pp_left_capsule_sdf(x: f32, y: f32, h: f32) -> f32 {
    let r = h * 0.5;
    let ax = r - x;
    let ay = abs(y - r);
    if ax > 0.0 {
        sqrt(ax * ax + ay * ay) - r
    } else {
        ay - r
    }
}

// Paint the `68px` capsule card whose right `135px` tail smoothly fades to transparency with ZERO seam.
fn render_fading_capsule(
    ui: kui_ui::Ui&,
    w: f32,
    h: f32,
    card_bg: kgpui::Hsla,
    border_col: kgpui::Hsla,
    shadow_col: kgpui::Hsla,
) -> kui_ui::El {
    let r = h * 0.5;
    let fade_w = max(1.0, min(135.0, w * 0.35));
    let solid_w = max(r + 8.0, w - fade_w);
    let out_h = h + 6.0;
    let aa = max(1.0, max(w / (PP_CAP_TEX_W as f32), out_h / (PP_CAP_TEX_H as f32))) * 0.95;

    let bg_rgba = kui_ui::to_rgba(card_bg);
    let bd_rgba = kui_ui::to_rgba(border_col);
    let sh_rgba = kui_ui::to_rgba(shadow_col);

    var py: i32 = 0;
    while py < PP_CAP_TEX_H {
        let y = (py + 0.5) * (out_h / (PP_CAP_TEX_H as f32));
        var px: i32 = 0;
        while px < PP_CAP_TEX_W {
            let x = (px + 0.5) * (w / (PP_CAP_TEX_W as f32));
            let idx = ((py as i64) * (PP_CAP_TEX_W as i64) + (px as i64)) * 4;
            let fade: f32 = if x <= solid_w {
                1.0
            } else {
                let u = kui_ui::clamp01((x - solid_w) / fade_w);
                (1.0 - u) * (1.0 - u)
            };
            if fade <= 0.002 {
                pp_cap_tex[idx] = 0;
                pp_cap_tex[idx + 1] = 0;
                pp_cap_tex[idx + 2] = 0;
                pp_cap_tex[idx + 3] = 0;
                px += 1;
                continue;
            }

            let sh_sd = pp_left_capsule_sdf(x - 1.0, y - 3.5, h);
            let sh_fall = kui_ui::clamp01(1.0 - max(0.0, sh_sd) / 5.5);
            let sa0 = sh_rgba.a * sh_fall * sh_fall;
            var pr = sh_rgba.r * sa0;
            var pg = sh_rgba.g * sa0;
            var pb_c = sh_rgba.b * sa0;
            var pa = sa0;

            let sd = pp_left_capsule_sdf(x, y, h);
            let body_cov = kui_ui::clamp01(0.5 - sd / aa);
            let sa1 = bg_rgba.a * body_cov;
            if sa1 > 0.0005 {
                let inv1 = 1.0 - sa1;
                pr = bg_rgba.r * sa1 + pr * inv1;
                pg = bg_rgba.g * sa1 + pg * inv1;
                pb_c = bg_rgba.b * sa1 + pb_c * inv1;
                pa = sa1 + pa * inv1;
            }

            let bdr_cov = kui_ui::clamp01(1.0 - abs(sd + 0.55) / max(0.75, aa * 0.78)) * body_cov;
            let sa2 = bd_rgba.a * bdr_cov;
            if sa2 > 0.0005 {
                let inv2 = 1.0 - sa2;
                pr = bd_rgba.r * sa2 + pr * inv2;
                pg = bd_rgba.g * sa2 + pg * inv2;
                pb_c = bd_rgba.b * sa2 + pb_c * inv2;
                pa = sa2 + pa * inv2;
            }

            let out_a = pa * fade;
            if out_a <= 0.002 {
                pp_cap_tex[idx] = 0;
                pp_cap_tex[idx + 1] = 0;
                pp_cap_tex[idx + 2] = 0;
                pp_cap_tex[idx + 3] = 0;
            } else {
                let inv_pa = 1.0 / max(0.0001, pa);
                pp_cap_tex[idx] = pp_clamp_u8(pr * inv_pa);
                pp_cap_tex[idx + 1] = pp_clamp_u8(pg * inv_pa);
                pp_cap_tex[idx + 2] = pp_clamp_u8(pb_c * inv_pa);
                pp_cap_tex[idx + 3] = pp_clamp_u8(out_a);
            }
            px += 1;
        }
        py += 1;
    }

    kui_ui::raster_el(ui, w, out_h, PP_CAP_TEX_W, PP_CAP_TEX_H, pp_cap_tex).absolute().left(0.0).top(0.0)
}

// ── State & Builders ─────────────────────────────────────────────────────────

struct ProgressPill {
    id_str: const u8[:] = "progress-pill",
    title: const u8[:] = "",
    agent_name: const u8[:] = "",
    agent_seed: const u8[:] = "analyst",
    custom_steps: (const u8[:])[..16] = [],
    controlled_progress: bool = false,
    progress_val: f32 = 0.36,
    show_step_count: bool = true,
    loading: bool = false,
    empty: bool = false,
    playing: bool = true,
    user_paused: bool = false,
    paused_elapsed_ms: f64 = 0.0,
    hovered: bool = false,
    was_down: bool = false,
    event_step_changed: bool = false,
    hover_slide: kui_ui::Slide = kui_ui::Slide {},
    press_slide: kui_ui::Slide = kui_ui::Slide {},
    bar_slide: kui_ui::Slide = kui_ui::Slide {},
    step: i64 = 1,
    hold_ms: i64 = 2600,
    started_at: f64 = 0.0,
    step_entered_at: f64 = 0.0,
    last_step: i64 = 1,
    last_done: bool = false,
    inited: bool = false,
}

fn new(id: const u8[:] = "progress-pill") -> ProgressPill {
    let now = kui_ui::now_secs();
    ProgressPill {
        id_str: id,
        agent_seed: "analyst",
        hover_slide: kui_ui::slide_new(0.0),
        press_slide: kui_ui::slide_snappy(0.0),
        bar_slide: kui_ui::slide_new(0.36),
        step: 1,
        hold_ms: 2600,
        started_at: now,
        step_entered_at: now,
        last_step: 1,
        inited: true,
        ..
    }
}

fn with_title(st: ProgressPill, title: const u8[:]) -> ProgressPill {
    var out = st;
    out.title = title;
    out
}

fn with_name(st: ProgressPill, name: const u8[:]) -> ProgressPill {
    var out = st;
    out.agent_name = name;
    out
}

fn with_agent(st: ProgressPill, seed: const u8[:]) -> ProgressPill {
    var out = st;
    out.agent_seed = seed;
    out
}

fn with_steps(st: ProgressPill, steps: const (const u8[:])[:]) -> ProgressPill {
    var out = st;
    let n = min(16, steps.len);
    out.custom_steps.resize(n, "");
    var i: i64 = 0;
    while i < n {
        out.custom_steps[i] = steps[i];
        i += 1;
    }
    if n > 0 && out.step >= n { out.step = 0; }
    out
}

fn with_playing(st: ProgressPill, on: bool) -> ProgressPill {
    var out = st;
    out.playing = on;
    out
}

fn with_step(st: ProgressPill, idx: i64) -> ProgressPill {
    var out = st;
    out.step = max(0, idx);
    out.last_step = out.step;
    out
}

fn with_hold_ms(st: ProgressPill, ms: i64) -> ProgressPill {
    var out = st;
    out.hold_ms = if ms < 400 { 400 } else { ms };
    out
}

fn with_progress(st: ProgressPill, frac: f32) -> ProgressPill {
    var out = st;
    out.controlled_progress = true;
    out.progress_val = kui_ui::clamp01(frac);
    out.bar_slide.reset(out.progress_val);
    out
}

fn set_progress(st: ProgressPill&, frac: f32, ui: kui_ui::Ui&) {
    st.controlled_progress = true;
    st.progress_val = kui_ui::clamp01(frac);
    st.bar_slide.duration(st.progress_val, 0.36, is_reduced(ui));
    ui.request_animation_frame();
}

fn with_show_step_count(st: ProgressPill, show: bool) -> ProgressPill {
    var out = st;
    out.show_step_count = show;
    out
}

fn with_loading(st: ProgressPill, on: bool) -> ProgressPill {
    var out = st;
    out.loading = on;
    out
}

fn with_empty(st: ProgressPill, on: bool) -> ProgressPill {
    var out = st;
    out.empty = on;
    out
}

fn step_count_of(st: const ProgressPill&) -> i64 {
    if st.custom_steps.len > 0 { return st.custom_steps.len; }
    3
}

fn advance_step(st: ProgressPill&, ui: kui_ui::Ui&) {
    let now = kui_ui::now_secs();
    let n = step_count_of(st);
    st.step = (st.step + 1) % n;
    st.paused_elapsed_ms = 0.0;
    st.started_at = now;
    st.step_entered_at = now;
    st.event_step_changed = true;
    ui.request_animation_frame();
}

fn ensure_init(st: ProgressPill&, now: f64) {
    if !st.inited {
        st.agent_seed = "analyst";
        st.started_at = now;
        st.step_entered_at = now;
        st.bar_slide = kui_ui::slide_new(0.36);
        st.hover_slide = kui_ui::slide_new(0.0);
        st.press_slide = kui_ui::slide_snappy(0.0);
        st.inited = true;
    }
}

fn toggle_or_replay(st: ProgressPill&, is_done: bool, now: f64) {
    if is_done {
        st.step = 0;
        st.paused_elapsed_ms = 0.0;
        st.started_at = now;
        st.step_entered_at = now;
        st.playing = true;
        st.user_paused = false;
        st.event_step_changed = true;
    } else if st.playing {
        st.paused_elapsed_ms += (now - st.started_at) * 1000.0;
        st.playing = false;
        st.user_paused = true;
    } else {
        st.started_at = now;
        st.playing = true;
        st.user_paused = false;
    }
}

fn render(st: ProgressPill&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::pro_palette();
    let dark = kui::theme_global().mode == kui::ThemeMode.Dark;
    let reduced = is_reduced(ui);
    let _zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let now = kui_ui::now_secs();
    ensure_init(st, now);
    st.event_step_changed = false;

    let base = kui_ui::eid_hash(st.id_str);
    let card_id = kui_ui::eid_child(base, "pill-card");

    if st.loading {
        let phase = if reduced { 0.0 } else {
            let f = (now as f32) / 1.4;
            ui.request_animation_frame();
            f - floor(f)
        };
        let sk_w = min(360.0, max(260.0, ui.viewport_w - 32.0));
        return kui_ui::div(ui)
            .id_u64(base)
            .w_full()
            .min_h(120.0)
            .flex_row()
            .items_center()
            .justify_center()
            .child(kui::pro_skeleton_bar_shimmer(ui, sk_w, 68.0, 34.0, phase));
    }

    if st.empty {
        return kui_ui::div(ui)
            .id_u64(base)
            .w_full()
            .min_h(140.0)
            .flex_row()
            .items_center()
            .justify_center()
            .child(kui::pro_empty_state(
                ui,
                kui::ProIcon.Sparkles,
                kui::tr(ui, "No active task", "暂无进行中的任务"),
                kui::tr(ui, "Start a run to monitor live progress.", "启动任务后即可实时追踪进度。"),
            ));
    }

    let live_delta_ms: f64 = if st.playing { (now - st.started_at) * 1000.0 } else { 0.0 };
    let elapsed_ms = st.paused_elapsed_ms + live_delta_ms;
    let elapsed_secs = elapsed_ms / 1000.0;

    let step_count = step_count_of(st);
    let eval_playing = st.playing || st.user_paused;
    var snap = evaluate_pill_snapshot(step_count, st.step, st.hold_ms, eval_playing, reduced, elapsed_ms);
    if st.controlled_progress {
        snap.ratio = st.progress_val;
        snap.done = st.progress_val >= 0.999;
    }

    if st.last_step != snap.step_index || st.last_done != snap.done {
        st.last_step = snap.step_index;
        st.last_done = snap.done;
        st.step_entered_at = now;
        st.event_step_changed = true;
    }

    // Interactions: hover expands detail badge, click toggles/replays, focus-guarded native K keys
    st.hovered = ui.is_hovered(card_id);
    let down_now = ui.is_pressed(card_id);
    if down_now != st.was_down {
        st.was_down = down_now;
        st.press_slide.duration(if down_now { 1.0 } else { 0.0 }, if down_now { 0.08 } else { 0.14 }, reduced);
    }
    if ui.was_clicked(card_id) && !ui.click_from_keyboard {
        toggle_or_replay(st, snap.done, now);
    }
    if ui.is_focused(base) || ui.is_focused(card_id) {
        if ui.key_pressed_named("Space") || ui.key_pressed_named("Return") {
            toggle_or_replay(st, snap.done, now);
        } else if ui.key_pressed_named("Right") || ui.key_pressed_named("n") {
            advance_step(st, ui);
        }
    }

    let hov_tgt: f32 = if st.hovered { 1.0 } else { 0.0 };
    if abs(st.hover_slide.to - hov_tgt) > 0.002 {
        st.hover_slide.duration(hov_tgt, if st.hovered { 0.22 } else { 0.26 }, reduced);
    }
    if abs(st.bar_slide.to - snap.ratio) > 0.002 {
        st.bar_slide.duration(snap.ratio, if reduced { 0.001 } else { 0.48 }, reduced);
    }
    let hov_t = max(0.0, min(1.0, slide_get(st.hover_slide, ui, reduced)));
    let down_t = max(0.0, min(1.0, slide_get(st.press_slide, ui, reduced)));
    let sprung_ratio = max(0.0, min(1.0, slide_get(st.bar_slide, ui, reduced)));

    let live_motion = st.playing && !reduced;
    if live_motion { ui.request_animation_frame(); }

    let title_str = if st.title.len > 0 { st.title } else { kui::tr(ui, "Q3 revenue report", "Q3 营收分析报告") };
    let agent_name = if st.agent_name.len > 0 { st.agent_name } else { kui::tr(ui, "Analyst", "分析师") };
    let step_label = if snap.done {
        kui::tr(ui, "Report ready", "报告已就绪")
    } else if st.custom_steps.len > 0 {
        let si = if snap.step_index < st.custom_steps.len { snap.step_index } else { st.custom_steps.len - 1 };
        st.custom_steps[si]
    } else {
        default_step_label(ui, snap.step_index)
    };

    let pct_int = (sprung_ratio * 100.0 + 0.5) as i64;
    var pct_buf: u8[..48] = [];
    push_i64_str(pct_buf, pct_int);
    pct_buf.push('%');

    let shown_step = min(step_count, snap.step_index + 1);
    let state_badge = if snap.done {
        kui::tr(ui, "Replay", "重播")
    } else if !st.playing {
        kui::tr(ui, "Paused", "已暂停")
    } else {
        kui::tr(ui, "Live", "运行中")
    };
    var detail_buf: u8[..48] = [];
    if st.show_step_count {
        push_i64_str(detail_buf, shown_step);
        detail_buf.push('/');
        push_i64_str(detail_buf, step_count);
        detail_buf.append(" · ");
    }
    detail_buf.append(state_badge);

    var agent_prefix: u8[..48] = [];
    agent_prefix.append(agent_name);
    agent_prefix.append(" ·");

    // Color tokens matching upstream
    let card_bg = if dark { kui_ui::rgb(0x161618) } else { kgpui::white() };
    let border_col = if dark { kgpui::white().with_alpha(0.10) } else { kgpui::black().with_alpha(0.08) };
    let shadow_col = if dark { kgpui::black().with_alpha(0.42) } else { kgpui::black().with_alpha(0.055) };
    let ink_col = if dark { kgpui::white().with_alpha(0.88) } else { kgpui::black().with_alpha(0.84) };
    let pct_col = if dark { kgpui::white().with_alpha(0.64) } else { kgpui::black().with_alpha(0.62) };
    let muted_col = if dark { kgpui::white().with_alpha(0.40) } else { kgpui::black().with_alpha(0.40) };
    let tile_bg = if dark { kgpui::white().with_alpha(0.05) } else { kgpui::black().with_alpha(0.035) };
    let mark_col = if dark { kgpui::hsla(218.0 / 360.0, 1.0, 0.65, 0.85) } else { kgpui::hsla(215.0 / 360.0, 1.0, 0.44, 0.78) };
    let track_col = if dark { kgpui::white().with_alpha(0.08) } else { kgpui::black().with_alpha(0.06) };
    let fill_col = if dark { kgpui::white().with_alpha(0.82) } else { kgpui::black().with_alpha(0.78) };
    let sheen_on_fill = if dark { kgpui::black().with_alpha(0.42) } else { kgpui::white().with_alpha(0.72) };
    let glint_on_track = if dark { kgpui::white().with_alpha(0.16) } else { kgpui::black().with_alpha(0.12) };

    // Step entrance animation (`420ms` upward micro-glide + fade)
    let step_age = (now - st.step_entered_at) as f32;
    let enter_t: f32 = if reduced || elapsed_secs < 0.08 {
        1.0
    } else {
        kui::pro_ease(max(0.0, min(1.0, step_age / 0.42)))
    };
    let step_dy = 5.0 * (1.0 - enter_t);

    // Responsive pill & bar widths (fits 320px/390px mobile without overflow)
    let pill_w = min(452.0, max(280.0, ui.viewport_w - 24.0));
    let content_w = min(210.0 + 38.0 * hov_t, max(160.0, pill_w - 92.0));
    let bar_h = 4.0 + 1.5 * hov_t;

    var bar_dl = kui_ui::DrawList { .. };
    var bar_pb = kui_ui::PathBuilder { .. };
    let br = bar_h * 0.5;
    bar_pb.add_rounded_rect(0.0, 0.0, content_w, bar_h, br, br);
    bar_pb.fill_into(bar_dl, track_col);

    let fill_w = max(0.0, min(content_w, content_w * sprung_ratio));
    if fill_w > 1.0 {
        bar_pb.reset();
        bar_pb.add_rounded_rect(0.0, 0.0, fill_w, bar_h, br, br);
        bar_pb.fill_into(bar_dl, fill_col);
    }

    if live_motion && !snap.done {
        let sp = (elapsed_secs as f32) / 1.8 - floor((elapsed_secs as f32) / 1.8);
        let sheen_w: f32 = 72.0;
        let center_x = -sheen_w * 0.5 + sp * (content_w + sheen_w);
        let segs: i64 = 12;
        let seg_w = sheen_w / segs;
        for k in 0..segs {
            let u: f32 = (k + 0.5) / segs;
            let bell = sin(u * PI);
            let b2 = bell * bell;
            let sx0 = max(0.0, center_x - sheen_w * 0.5 + k * seg_w);
            let sx1 = min(content_w, sx0 + seg_w + 0.3);
            if sx1 <= sx0 + 0.2 { continue; }
            let mid = (sx0 + sx1) * 0.5;
            let scol = if mid <= fill_w {
                sheen_on_fill.with_alpha(sheen_on_fill.a * b2)
            } else {
                glint_on_track.with_alpha(glint_on_track.a * b2)
            };
            bar_pb.reset();
            bar_pb.add_rect(sx0, 0.0, sx1 - sx0, bar_h);
            bar_pb.fill_into(bar_dl, scol);
        }
    }

    // Header right readout (+ smooth max_w(88*hov_t) hover badge with pro_swap_label)
    var readout_row = kui_ui::div(ui).flex_none().flex_row().items_center().gap(6.0 * hov_t);
    if hov_t > 0.02 {
        readout_row = readout_row.child(
            kui_ui::div(ui)
                .h(18.0)
                .max_w(88.0 * hov_t)
                .overflow_hidden()
                .px_pad(5.5 * hov_t)
                .rounded_full()
                .bg(tile_bg)
                .opacity(hov_t)
                .flex_row()
                .items_center()
                .child(kui::pro_swap_label(ui, kui_ui::eid_child(base, "detail-badge"), detail_buf[..], 10.0, muted_col, true))
        );
    }
    readout_row = readout_row.child(
        kui_ui::text_el(ui, pct_buf[..]).text_size(11.5).line_height(18.0).font_medium().text_color(pct_col).whitespace_nowrap()
    );

    // Step label: real pro_shimmer_text wave while active, clean static text when done/paused/reduced
    let step_el = if live_motion && !snap.done {
        kui::pro_shimmer_text(ui, kui_ui::eid_child(base, "step-shimmer"), step_label, pct_col, ink_col, 11.5, 17.0)
    } else {
        kui_ui::text_el(ui, step_label).text_size(11.5).line_height(17.0).text_color(pct_col).whitespace_nowrap()
    };

    let card_lift_y = -1.8 * hov_t * (1.0 - down_t) + 1.5 * down_t;
    let pill_card = kui_ui::div(ui)
        .id_u64(card_id)
        .role(kgpui::Role.Button)
        .aria_label(title_str)
        .tab_index(0)
        .focus_ring(p.focus)
        .rounded(34.0)
        .relative()
        .top(card_lift_y)
        .w(pill_w)
        .h(68.0)
        .pl(10.0 + 1.2 * down_t)
        .pr(20.0)
        .flex_row()
        .items_center()
        .gap(12.0)
        .cursor_pointer()
        .child(render_fading_capsule(ui, pill_w, 68.0, card_bg, border_col, shadow_col))
        .child(render_circular_pixel_mark(ui, st.agent_seed, mark_col, tile_bg, !snap.done && st.playing, reduced, elapsed_ms as f32))
        .child(
            kui_ui::div(ui)
                .relative()
                .w(content_w)
                .flex_none()
                .flex_col()
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .flex_row()
                        .items_center()
                        .justify_between()
                        .gap(8.0)
                        .child(
                            kui_ui::div(ui)
                                .flex_1()
                                .min_w(0.0)
                                .overflow_hidden()
                                .child(
                                    kui_ui::text_el(ui, title_str)
                                        .text_size(13.0)
                                        .line_height(18.0)
                                        .font_medium()
                                        .text_color(ink_col)
                                        .whitespace_nowrap()
                                        .truncate()
                                )
                        )
                        .child(readout_row)
                )
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .h(17.0)
                        .overflow_hidden()
                        .flex_row()
                        .items_center()
                        .gap(4.0)
                        .child(kui_ui::text_el(ui, agent_prefix[..]).text_size(11.5).line_height(17.0).text_color(muted_col).whitespace_nowrap())
                        .child(
                            kui_ui::div(ui)
                                .relative()
                                .top(step_dy)
                                .opacity(enter_t)
                                .child(step_el)
                        )
                )
                .child(
                    kui_ui::div(ui)
                        .mt(7.0)
                        .w_full()
                        .h(bar_h)
                        .child(kui_ui::canvas_el(ui, content_w, bar_h, bar_dl.vertices))
                )
        );

    // Drifting blue-purple-pink atmospheric glow beneath the capsule
    let drift_x: f32 = if live_motion {
        6.0 - 6.0 * cos(((elapsed_secs as f32) / 9.0) * PI)
    } else {
        0.0
    };
    let g_op = min(0.88, (if dark { 0.48 } else { 0.62 }) + 0.14 * hov_t);
    let c_blue = if dark { kui_ui::rgb(0x4fb0fe) } else { kui_ui::rgb(0x0190fe) };
    let c_purple = if dark { kui_ui::rgb(0xb98af0) } else { kui_ui::rgb(0xa651f0) };
    let c_pink = if dark { kui_ui::rgb(0xf06db5) } else { kui_ui::rgb(0xee3e9e) };

    let g_sc = pill_w / 452.0;
    let stack = kui_ui::div(ui)
        .relative()
        .w(pill_w)
        .pt(20.0)
        .pb(48.0)
        .child(kui_ui::radial_glow_el(ui, 160.0 * g_sc, 68.0, c_blue.with_alpha(g_op * 0.68)).absolute().left(16.0 * g_sc + drift_x).top(56.0))
        .child(kui_ui::radial_glow_el(ui, 170.0 * g_sc, 68.0, c_purple.with_alpha(g_op * 0.64)).absolute().left(104.0 * g_sc + drift_x).top(54.0))
        .child(kui_ui::radial_glow_el(ui, 155.0 * g_sc, 64.0, c_pink.with_alpha(g_op * 0.60)).absolute().left(198.0 * g_sc + drift_x).top(52.0))
        .child(pill_card);

    kui_ui::div(ui)
        .id_u64(base)
        .tab_index(0)
        .focus_ring(p.focus)
        .w_full()
        .min_h(168.0)
        .flex_row()
        .items_center()
        .justify_center()
        .overflow_hidden()
        .child(stack)
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid0 = kui_ui::eid_hash("demo:progress_pill:main");
    let sid1 = kui_ui::eid_hash("demo:progress_pill:time");
    var st = new("progress-pill");
    {
        let r0 .= ui.state_of(sid0);
        if r0.initialized {
            let v = r0.int_val;
            st.playing = (v & 1) != 0;
            st.user_paused = ((v >> 1) & 1) != 0;
            st.hovered = ((v >> 2) & 1) != 0;
            st.last_done = ((v >> 3) & 1) != 0;
            st.step = (v >> 4) & 15;
            st.last_step = (v >> 8) & 15;
            st.hover_slide = r0.hover_slide;
            st.press_slide = r0.press_slide;
            st.bar_slide = r0.primary_slide;
            st.paused_elapsed_ms = r0.float_val;
        }
    }
    {
        let r1 .= ui.state_of(sid1);
        if r1.initialized {
            st.started_at = r1.clock.start_secs;
            st.step_entered_at = r1.clock2.start_secs;
        }
    }
    let pill_el = render(st, ui);
    {
        let r0 .= ui.state_of(sid0);
        r0.initialized = true;
        r0.int_val = (if st.playing { 1 } else { 0 })
            | (if st.user_paused { 2 } else { 0 })
            | (if st.hovered { 4 } else { 0 })
            | (if st.last_done { 8 } else { 0 })
            | ((st.step & 15) << 4)
            | ((st.last_step & 15) << 8);
        r0.hover_slide = st.hover_slide;
        r0.press_slide = st.press_slide;
        r0.primary_slide = st.bar_slide;
        r0.float_val = st.paused_elapsed_ms as f32;
    }
    {
        let r1 .= ui.state_of(sid1);
        r1.initialized = true;
        r1.clock.start_secs = st.started_at;
        r1.clock2.start_secs = st.step_entered_at;
    }

    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .justify_center()
        .p(12.0)
        .child(pill_el)
}
