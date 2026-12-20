// ModelTraining — Interactive neural-network forward/backprop visualizer, exponential loss curve & evaluation bar.
// Direct pure-K port of upstream KUI `registry/src/components/model_training.rs`
// and `apps/story/src/extra_story/charts.rs` ("model-training").

namespace kui_model_training;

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
import primitives.glyph;

const DURATION: f32 = 21.0;

struct TrainingConfig {
    class0: const u8[:] = "Positive",
    class1: const u8[:] = "Negative",
    samples: i64 = 12800,
    held_out: i64 = 1600,
    batch_size: i64 = 32,
    epochs: i64 = 12,
    loss_from: f32 = 0.69,
    loss_to: f32 = 0.08,
    accuracy: f32 = 94.2,
    target: f32 = 90.0,
}

struct TrainingStepChanged {
    step: i64 = 0,
    emitted: bool = false,
}

struct TrainingPlaybackChanged {
    paused: bool = false,
    emitted: bool = false,
}

struct ModelTraining {
    id_str: const u8[:],
    config: TrainingConfig,
    elapsed: f32 = 0.0,
    selected: i64 = -1,
    paused: bool = false,
    visible: bool = true,
    hovered: bool = false,
    speed: f32 = 1.0,
    hover_speed: kui_ui::Slide = kui_ui::Slide {},
    last_secs: f64 = -1.0,
    last_step_changed: TrainingStepChanged = TrainingStepChanged {},
    last_playback_changed: TrainingPlaybackChanged = TrainingPlaybackChanged {},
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

fn int_to_str(v: i64) -> u8[..24] {
    var b: u8[..24] = [];
    format(b, v);
    b
}

fn fmt_2dp(v: f32) -> u8[..24] {
    var b: u8[..24] = [];
    let safe_v = if is_finite(v) { v } else { 0.0 };
    if safe_v < 0.0 { b.push('-'); }
    let hundredths = round(abs(safe_v) * 100.0) as i64;
    let whole = hundredths / 100;
    let frac = hundredths - whole * 100;
    format(b, whole, ".", frac / 10, frac % 10);
    b
}

fn fmt_1dp_pct(v: f32) -> u8[..24] {
    var b: u8[..24] = [];
    let safe_v = if is_finite(v) { max(0.0, v) } else { 0.0 };
    let tenths = round(safe_v * 10.0) as i64;
    let whole = tenths / 10;
    let frac = tenths - whole * 10;
    format(b, whole, ".", frac, "%");
    b
}

fn eid_ci(p: u64, name: const u8[:], i: i64) -> u64 {
    kui_ui::eid_index(kui_ui::eid_child(p, name), i)
}

fn new(id_str: const u8[:]) -> ModelTraining {
    ModelTraining {
        id_str: id_str,
        config: TrainingConfig {},
        elapsed: 0.0,
        selected: -1,
        paused: false,
        visible: true,
        hovered: false,
        speed: 1.0,
        hover_speed: kui_ui::slide_new(1.0),
        last_secs: -1.0,
        last_step_changed: TrainingStepChanged {},
        last_playback_changed: TrainingPlaybackChanged {},
    }
}

fn new_with_config(id_str: const u8[:], config: TrainingConfig) -> ModelTraining {
    ModelTraining { config: config, ..new(id_str) }
}

fn with_speed(m: ModelTraining, speed: f32) -> ModelTraining {
    let sp: f32 = if is_finite(speed) { kui_ui::clampf(speed, 0.0, 4.0) } else { 1.0 };
    ModelTraining { speed: sp, ..m }
}

fn set_visible(m: ModelTraining&, visible: bool) {
    if m.visible != visible {
        m.visible = visible;
        m.last_secs = -1.0;
    }
}

fn set_paused(m: ModelTraining&, paused: bool) {
    if m.paused != paused {
        m.paused = paused;
        m.last_secs = -1.0;
        m.last_playback_changed = TrainingPlaybackChanged { paused: paused, emitted: true };
    }
}

fn stage_bound(i: i64) -> f32 {
    match i {
        0 => 0.0,
        1 => 0.16,
        2 => 0.32,
        3 => 0.48,
        4 => 0.82,
        _ => 1.0,
    }
}

fn set_step(m: ModelTraining&, step_in: i64) {
    let step = max(0, min(4, step_in));
    m.selected = step;
    let s0 = stage_bound(step);
    let s1 = stage_bound(step + 1);
    m.elapsed = (s0 + (s1 - s0) * 0.75) * DURATION;
    set_paused(m, true);
    m.last_step_changed = TrainingStepChanged { step: step, emitted: true };
}

fn set_config(m: ModelTraining&, config: TrainingConfig) {
    m.config = config;
    m.elapsed = 0.0;
    m.selected = -1;
    m.last_secs = -1.0;
}

fn segment(t: f32) -> i64 {
    if t < 0.16 { return 0; }
    if t < 0.32 { return 1; }
    if t < 0.48 { return 2; }
    if t < 0.82 { return 3; }
    4
}

fn stage_name(ui: const kui_ui::Ui&, s: i64) -> const u8[:] {
    match s {
        0 => kui::tr(ui, "Batch", "批次"),
        1 => kui::tr(ui, "Forward pass", "前向传播"),
        2 => kui::tr(ui, "Backprop", "反向传播"),
        3 => kui::tr(ui, "Epochs", "训练轮次"),
        _ => kui::tr(ui, "Evaluate", "评估"),
    }
}

fn stage_caption_base(ui: const kui_ui::Ui&, s: i64) -> const u8[:] {
    match s {
        0 => kui::tr(ui, "A batch enters the input layer.", "一批样本进入输入层。"),
        1 => kui::tr(ui, "Signals flow through the network to a prediction.", "信号穿过网络并生成预测。"),
        2 => kui::tr(ui, "The error travels back and adjusts connections.", "误差反向传播并调整连接。"),
        3 => kui::tr(ui, "Repeated batches reduce the loss.", "重复训练批次使损失下降。"),
        _ => kui::tr(ui, "A held-out set checks the trained model.", "使用留出样本评估训练后的模型。"),
    }
}

fn network_canvas(
    ui: kui_ui::Ui&,
    w: f32,
    h: f32,
    t: f32,
    stage: i64,
    learned: f32,
    p: kui::Paint,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    let left: f32 = 17.0;
    let right = max(left + 1.0, w - 17.0);
    let layers: i64[4] = [3, 4, 4, 2];

    var layer: i64 = 0;
    while layer < 3 {
        let x0 = left + (right - left) * (layer) / 3.0;
        let x1 = left + (right - left) * ((layer + 1)) / 3.0;
        let c0 = layers[layer];
        let c1 = layers[layer + 1];
        var i: i64 = 0;
        while i < c0 {
            let y0 = h * 0.5 + ((i) - ((c0 - 1)) * 0.5) * 43.0;
            var j: i64 = 0;
            while j < c1 {
                let y1 = h * 0.5 + ((j) - ((c1 - 1)) * 0.5) * 43.0;
                let strong = ((i * 3 + j * 7 + layer) % 4) == 0;
                let lw: f32 = if strong { 1.0 + learned * 1.5 } else { 1.0 };
                let ec = if strong {
                    p.line.blend(p.bright.opacity(learned * 0.55))
                } else {
                    p.line
                };
                let bend = (x1 - x0) * 0.46;
                var pb = kui_ui::PathBuilder { .. };
                pb.move_to(kgpui::Point { x: x0, y: y0 });
                pb.cubic_to(
                    kgpui::Point { x: x0 + bend, y: y0 },
                    kgpui::Point { x: x1 - bend, y: y1 },
                    kgpui::Point { x: x1, y: y1 },
                );
                pb.stroke_into(dl, lw, ec, true);

                if t >= 0.16 && t < 0.82 {
                    let raw = t * 15.0 + (layer) * 0.19 + (i) * 0.07 + (j) * 0.03;
                    var phase = raw - floor(raw);
                    if stage == 2 { phase = 1.0 - phase; }
                    let inv = 1.0 - phase;
                    let fx = phase * phase * phase
                        + 3.0 * (inv * inv * phase * 0.46 + inv * phase * phase * 0.54);
                    let fy = phase * phase * (3.0 - 2.0 * phase);
                    let qx = x0 + (x1 - x0) * fx;
                    let qy = y0 + (y1 - y0) * fy;
                    var dot = kui_ui::PathBuilder { .. };
                    dot.add_circle(qx, qy, 2.2, 12);
                    dot.fill_into(dl, if stage == 2 { p.danger.opacity(0.8) } else { p.bright.opacity(0.8) });
                }
                j += 1;
            }
            i += 1;
        }
        layer += 1;
    }

    layer = 0;
    while layer < 4 {
        let nx = left + (right - left) * (layer) / 3.0;
        let cnt = layers[layer];
        var i: i64 = 0;
        while i < cnt {
            let ny = h * 0.5 + ((i) - ((cnt - 1)) * 0.5) * 43.0;
            var ring = kui_ui::PathBuilder { .. };
            ring.add_circle(nx, ny, 7.0, 18);
            ring.fill_into(dl, p.faint.opacity(0.40));

            var mid = kui_ui::PathBuilder { .. };
            mid.add_circle(nx, ny, 6.0, 18);
            mid.fill_into(dl, p.panel);

            var core = kui_ui::PathBuilder { .. };
            core.add_circle(nx, ny, if layer == 3 { 4.5 } else { 4.0 }, 16);
            core.fill_into(dl, if t >= 0.16 { p.bright.opacity(0.85) } else { p.panel });
            i += 1;
        }
        layer += 1;
    }

    kui_ui::canvas_el(ui, w, h, dl.vertices)
}

// Exact Rust loss chart: ONLY the 1.75px curve (no gridlines, no endpoint dot, nothing at learned == 0)
fn loss_canvas(ui: kui_ui::Ui&, w: f32, h: f32, learned: f32, p: kui::Paint) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    let steps = ceil(48.0 * learned) as i64;
    if steps >= 1 && learned > 0.0 {
        let denom = 1.0 - exp(-3.0);
        var pb = kui_ui::PathBuilder { .. };
        var i: i64 = 0;
        while i <= steps {
            var f: f32 = (i) / 48.0;
            if f > learned { f = learned; }
            let ratio: f32 = ((1.0 - exp(-3.0 * (f as f64))) / denom) as f32;
            let x: f32 = f * w;
            let y: f32 = 8.0 + ratio * (h - 16.0);
            if i == 0 {
                pb.move_to(kgpui::Point { x: x, y: y });
            } else {
                pb.line_to(kgpui::Point { x: x, y: y });
            }
            i += 1;
        }
        pb.stroke_into(dl, 1.75, p.bright, true);
    }
    kui_ui::canvas_el(ui, w, h, dl.vertices)
}

fn dataset_card(
    ui: kui_ui::Ui&,
    title_str: const u8[:],
    count: i64,
    held_out: bool,
    compact: bool,
    p: kui::Paint,
    rad: f32,
) -> kui_ui::El {
    let sub = str(count, " ", kui::tr(ui, "samples", "条样本"));
    var box_el = kui_ui::div(ui)
        .w(74.0)
        .max_w(74.0)
        .h(46.0)
        .p(8.0)
        .flex_col()
        .gap(5.0)
        .rounded(rad)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .child(kui_ui::div(ui).w_pct(0.74).h(2.0).rounded_full().bg(p.faint.opacity(0.55)))
        .child(kui_ui::div(ui).w_pct(1.0).h(2.0).rounded_full().bg(p.faint.opacity(0.55)))
        .child(kui_ui::div(ui).w_pct(0.58).h(2.0).rounded_full().bg(p.faint.opacity(0.55)));
    if held_out {
        box_el = box_el.border_dashed();
    }

    var col = kui_ui::div(ui)
        .flex_col()
        .gap(4.0)
        .child(box_el)
        .child(kui_ui::text_el(ui, title_str).text_size(13.0).font_medium().text_color(p.ink))
        .child(kui_ui::text_el(ui, sub).text_size(12.0).line_height(17.0).text_color(p.secondary));
    if compact {
        col = col.flex_1().min_w(0.0);
    }
    col
}

fn render(m: ModelTraining&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let reduced = is_reduced(ui);
    let compact = ui.viewport_w < 470.0;
    let sid = kui_ui::eid_hash(m.id_str);
    let diagram_eid = kui_ui::eid_child(sid, "training-diagram");
    let loss_eid = kui_ui::eid_child(sid, "training-loss-chart");
    let play_id = kui_ui::eid_child(sid, "training-playback");
    let now = kui_ui::now_secs();

    m.last_step_changed.emitted = false;
    m.last_playback_changed.emitted = false;

    // Click & keyboard handlers on playback and 5 steps
    if key_activates(ui, play_id) {
        set_paused(m, !m.paused);
        if !m.paused { m.selected = -1; }
    }
    var si: i64 = 0;
    while si < 5 {
        let st_id = eid_ci(sid, "training-step", si);
        if key_activates(ui, st_id) {
            set_step(m, si);
        }
        si += 1;
    }

    // Advance playback clock with hover_speed Slide & request_animation_frame!
    let running = m.visible && !m.paused && m.speed > 0.0 && !reduced;
    let target_hs: f32 = if m.hovered { 0.35 } else { 1.0 };
    m.hover_speed.duration(target_hs, 0.5, reduced);
    let hs_val, hs_act = m.hover_speed.value(reduced);
    if running {
        if m.last_secs >= 0.0 {
            let delta = kui_ui::clampf((now - m.last_secs) as f32, 0.0, 0.1);
            m.elapsed = m.elapsed + delta * m.speed * hs_val;
            while m.elapsed >= DURATION { m.elapsed = m.elapsed - DURATION; }
            m.selected = -1;
        }
        m.last_secs = now;
        ui.request_animation_frame();
    } else {
        m.last_secs = now;
        if hs_act && !reduced { ui.request_animation_frame(); }
    }

    // Under reduced motion with no manual selection, lock t = 1.0 (matches Rust)
    let t: f32 = if reduced && m.selected < 0 {
        1.0
    } else {
        kui_ui::clamp01(m.elapsed / DURATION)
    };
    let stage = if m.selected >= 0 { m.selected } else { segment(t) };
    let learned = kui_ui::clamp01((t - 0.32) / (0.82 - 0.32));
    let epoch = round(learned * (m.config.epochs)) as i64;
    let l_start: f32 = if is_finite(m.config.loss_from) { m.config.loss_from } else { 0.69 };
    let l_end: f32 = if is_finite(m.config.loss_to) { m.config.loss_to } else { 0.08 };
    let loss = (l_start)
        + ((l_end - l_start)) * (1.0 - exp(-3.0 * (learned as f64))) / (1.0 - exp(-3.0));
    let evaluation = max(0.0, t - 0.82) / (1.0 - 0.82);
    let accuracy: f32 = if is_finite(m.config.accuracy) { kui_ui::clampf(m.config.accuracy, 0.0, 100.0) } else { 0.0 };
    let target: f32 = if is_finite(m.config.target) { kui_ui::clampf(m.config.target, 0.0, 100.0) } else { 0.0 };
    let eval_acc = accuracy * evaluation;

    let eval_status: const u8[:] = if evaluation <= 0.0 {
        kui::tr(ui, "Waiting", "等待")
    } else if evaluation < 0.98 {
        kui::tr(ui, "Running", "评估中")
    } else if accuracy >= target {
        kui::tr(ui, "Passed", "已达标")
    } else {
        kui::tr(ui, "Below target", "未达标")
    };

    let eval_fg = if evaluation <= 0.0 { p.secondary } else if evaluation < 0.98 { p.bright } else { p.success };
    let eval_bg = if evaluation <= 0.0 { p.tray } else if evaluation < 0.98 { p.bright.opacity(0.09) } else { p.success.opacity(0.10) };
    let eval_edge = if evaluation <= 0.0 { p.line } else if evaluation < 0.98 { p.bright.opacity(0.28) } else { p.success.opacity(0.30) };

    let loss_buf = fmt_2dp(loss as f32);
    let epoch_buf = str(epoch, " / ", m.config.epochs);
    let acc_buf = fmt_1dp_pct(eval_acc);

    let root_pad_x: f32 = if compact { 8.0 } else { 16.0 };
    let avail_w = max(200.0, min(552.0, ui.viewport_w) - root_pad_x * 2.0);
    let diag_b = ui.bounds_of(diagram_eid);
    let net_w: f32 = if diag_b.size.width > 10.0 {
        diag_b.size.width
    } else if compact {
        avail_w
    } else {
        max(160.0, avail_w - 112.0)
    };
    let loss_b = ui.bounds_of(loss_eid);
    let loss_w: f32 = if loss_b.size.width > 10.0 { loss_b.size.width } else { avail_w };

    // Datasets container (horizontal in compact, vertical 100px col on desktop)
    var datasets_el = kui_ui::div(ui);
    if compact {
        datasets_el = datasets_el.flex_row().w_full().gap(16.0);
    } else {
        datasets_el = datasets_el.flex_col().w(100.0).flex_none().gap(24.0);
    }
    datasets_el = datasets_el
        .child(dataset_card(ui, kui::tr(ui, "Training set", "训练集"), m.config.samples, false, compact, p, rad))
        .child(dataset_card(ui, kui::tr(ui, "Held-out set", "留出集"), m.config.held_out, true, compact, p, rad));

    let diag_aria = str(
        kui::tr(ui, "Illustrative model training", "模型训练示意"),
        ". ",
        kui::tr(ui, "Stage", "阶段"),
        ": ",
        stage_name(ui, stage),
        ". ",
        kui::tr(ui, "Loss", "损失"),
        ": ",
        loss_buf,
        ". ",
        kui::tr(ui, "Epoch", "轮次"),
        ": ",
        epoch_buf,
        ". ",
        kui::tr(ui, "Evaluation", "评估"),
        ": ",
        eval_status,
        " ",
        acc_buf,
    );

    let net_col = kui_ui::div(ui)
        .flex_1()
        .w_full()
        .min_w(0.0)
        .flex_col()
        .gap(0.0)
        .child(
            kui_ui::div(ui)
                .id_u64(diagram_eid)
                .role(kgpui::Role.Image)
                .aria_label(diag_aria)
                .w_full()
                .min_w(0.0)
                .h(210.0)
                .child(network_canvas(ui, net_w, 210.0, t, stage, learned, p)),
        )
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_row()
                .justify_between()
                .px_pad(4.0)
                .child(kui_ui::text_el(ui, kui::tr(ui, "Input", "输入")).text_size(12.0).line_height(17.0).text_color(p.secondary))
                .child(kui_ui::text_el(ui, kui::tr(ui, "Hidden", "隐藏")).text_size(12.0).line_height(17.0).text_color(p.secondary))
                .child(kui_ui::text_el(ui, kui::tr(ui, "Hidden", "隐藏")).text_size(12.0).line_height(17.0).text_color(p.secondary))
                .child(kui_ui::text_el(ui, kui::tr(ui, "Output", "输出")).text_size(12.0).line_height(17.0).text_color(p.secondary)),
        );

    var top_sec = kui_ui::div(ui).w_full().items_center().gap(12.0);
    if compact {
        top_sec = top_sec.flex_col();
    } else {
        top_sec = top_sec.flex_row();
    }
    top_sec = top_sec.child(datasets_el).child(net_col);

    // Class probability bars (using config.class0 / config.class1!)
    let p_pos = 0.5 + 0.42 * learned;
    let p_neg = 0.5 - 0.42 * learned;
    let pos_lbl = str(m.config.class0, " ", round(p_pos * 100.0) as i64, "%");
    let neg_lbl = str(m.config.class1, " ", round(p_neg * 100.0) as i64, "%");

    let class_bars = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .flex_wrap()
        .gap(12.0)
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w(110.0)
                .flex_col()
                .gap(4.0)
                .child(kui_ui::text_el(ui, pos_lbl).text_size(12.0).line_height(17.0).text_color(p.secondary))
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .h(4.0)
                        .rounded(2.0)
                        .bg(p.line)
                        .child(kui_ui::div(ui).h_full().w_pct(p_pos).rounded(2.0).bg(p.bright)),
                ),
        )
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w(110.0)
                .flex_col()
                .gap(4.0)
                .child(kui_ui::text_el(ui, neg_lbl).text_size(12.0).line_height(17.0).text_color(p.secondary))
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .h(4.0)
                        .rounded(2.0)
                        .bg(p.line)
                        .child(kui_ui::div(ui).h_full().w_pct(p_neg).rounded(2.0).bg(p.bright)),
                ),
        );

    // 5-stage progress scrubber (h=44, hides stage names in compact, fill always p.faint)
    var steps_row = kui_ui::div(ui)
        .flex_row()
        .gap(8.0)
        .flex_1()
        .min_w(0.0);
    si = 0;
    while si < 5 {
        let cur = stage == si;
        let s_name = stage_name(ui, si);
        let num_s = int_to_str(si + 1);
        let s_aria = str(si + 1, " ", s_name);

        var lbl_row = kui_ui::div(ui)
            .flex_row()
            .items_center()
            .gap(6.0)
            .child(
                kui_ui::text_el(ui, num_s)
                    .flex_none()
                    .text_size(12.0)
                    .line_height(15.6)
                    .font_medium()
                    .text_color(if cur { p.bright } else { p.faint }),
            );
        if !compact {
            lbl_row = lbl_row.child(
                kui_ui::div(ui)
                    .flex_1()
                    .min_w(0.0)
                    .truncate()
                    .child(
                        kui_ui::text_el(ui, s_name)
                            .text_size(12.0)
                            .line_height(15.6)
                            .font_medium()
                            .text_color(if cur { p.ink } else { p.faint })
                            .whitespace_nowrap(),
                    ),
            );
        }

        steps_row = steps_row.child(
            kui_ui::div(ui)
                .id_u64(eid_ci(sid, "training-step", si))
                .role(kgpui::Role.Button)
                .aria_label(s_aria)
                .aria_toggled(if cur { kgpui::Toggled.True } else { kgpui::Toggled.False })
                .tab_index(0)
                .flex_1()
                .min_w(0.0)
                .h(44.0)
                .flex_col()
                .justify_center()
                .gap(7.0)
                .cursor_pointer()
                .child(lbl_row)
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .h(2.0)
                        .rounded_full()
                        .bg(p.line)
                        .child(kui_ui::div(ui).h_full().w_pct(if si <= stage { 1.0 } else { 0.0 }).rounded_full().bg(p.faint)),
                ),
        );
        si += 1;
    }

    let play_lbl = if m.paused { kui::tr(ui, "Play", "播放") } else { kui::tr(ui, "Pause", "暂停") };
    let play_btn = kui_ui::div(ui)
        .id_u64(play_id)
        .role(kgpui::Role.Button)
        .aria_label(play_lbl)
        .aria_toggled(if m.paused { kgpui::Toggled.True } else { kgpui::Toggled.False })
        .tab_index(0)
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
        .child(kui::glyph_icon(ui, if m.paused { kui::Glyph.Play } else { kui::Glyph.Pause }, 15.0, p.secondary));

    let caption_txt = if stage == 0 {
        str(m.config.batch_size, " ", stage_caption_base(ui, 0))
    } else {
        str(stage_caption_base(ui, stage))
    };

    // Borderless root matching Rust ModelTraining::render
    kui_ui::div(ui)
        .id_u64(kui_ui::eid_child(sid, "model-training"))
        .role(kgpui::Role.Group)
        .aria_label(kui::tr(ui, "Illustrative model training", "模型训练示意"))
        .w_full()
        .max_w(552.0)
        .px_pad(root_pad_x)
        .py_pad(30.0)
        .flex_col()
        .gap(24.0)
        .child(top_sec)
        .child(
            kui_ui::div(ui)
                .flex_row()
                .gap(16.0)
                .w_full()
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w(0.0)
                        .flex_col()
                        .gap(2.0)
                        .child(kui_ui::text_el(ui, kui::tr(ui, "Loss", "损失")).text_size(12.0).line_height(20.0).text_color(p.secondary))
                        .child(kui_ui::text_el(ui, loss_buf).text_size(24.0).line_height(27.6).font_medium().text_color(p.ink)),
                )
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w(0.0)
                        .flex_col()
                        .gap(2.0)
                        .child(kui_ui::text_el(ui, kui::tr(ui, "Epoch", "轮次")).text_size(12.0).line_height(20.0).text_color(p.secondary))
                        .child(kui_ui::text_el(ui, epoch_buf).text_size(24.0).line_height(27.6).font_medium().text_color(p.ink)),
                ),
        )
        .child(
            kui_ui::div(ui)
                .id_u64(loss_eid)
                .role(kgpui::Role.Image)
                .aria_label(str(kui::tr(ui, "Loss", "损失"), " ", fmt_2dp(l_start), " → ", loss_buf))
                .w_full()
                .h(112.0)
                .child(loss_canvas(ui, loss_w, 112.0, learned, p)),
        )
        .child(
            kui_ui::div(ui)
                .pt(16.0)
                .border_t_1()
                .border_color(p.line)
                .flex_row()
                .items_center()
                .gap(12.0)
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w(0.0)
                        .child(kui_ui::text_el(ui, kui::tr(ui, "Evaluation", "评估")).text_size(14.0).line_height(20.0).font_medium().text_color(p.ink)),
                )
                .child(
                    kui_ui::div(ui)
                        .flex_none()
                        .px_pad(7.0)
                        .py_pad(1.0)
                        .rounded(8.0)
                        .border_1()
                        .border_color(eval_edge)
                        .bg(eval_bg)
                        .child(kui_ui::text_el(ui, eval_status).text_size(12.0).line_height(16.2).font_medium().text_color(eval_fg).whitespace_nowrap()),
                )
                .child(
                    kui_ui::div(ui)
                        .flex_none()
                        .min_w(54.0)
                        .text_right()
                        .child(kui_ui::text_el(ui, acc_buf).text_size(14.0).line_height(20.0).font_medium().text_color(p.ink)),
                ),
        )
        .child(class_bars)
        .child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(12.0)
                .w_full()
                .child(play_btn)
                .child(steps_row),
        )
        .child(
            kui_ui::text_el(ui, caption_txt)
                .text_size(12.0)
                .line_height(17.0)
                .text_color(p.secondary),
        )
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("model-training-demo");
    var cfg = TrainingConfig {
        class0: kui::tr(ui, "Positive", "正向"),
        class1: kui::tr(ui, "Negative", "负向"),
        ..
    };
    var m = new_with_config("model-training-demo", cfg);

    {
        let st .= ui.state_of(sid);
        if !st.initialized {
            st.initialized = true;
            st.float_val = 0.0;
            st.int_val = -1;
            st.bool_val = false;
            st.clock.start_secs = -1.0;
            st.primary_slide = kui_ui::slide_new(1.0);
        } else {
            m.elapsed = st.float_val;
            m.selected = st.int_val;
            m.paused = st.bool_val;
            m.last_secs = st.clock.start_secs;
            m.hover_speed = st.primary_slide;
        }
    }

    let out = render(m, ui);

    {
        let st .= ui.state_of(sid);
        st.float_val = m.elapsed;
        st.int_val = m.selected;
        st.bool_val = m.paused;
        st.clock.start_secs = m.last_secs;
        st.primary_slide = m.hover_speed;
    }

    out
}
