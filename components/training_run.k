// TrainingRun — Host-controlled fine-tuning monitor with dual train/validation vector loss chart,
// keyboard chart inspection (Left/Right/Shift±10/Home/End/Escape), segmented epoch progress bar,
// checkpoint feed, confirm-cancel & deploy flows, and scenario demo wrapper.
// Exact 1:1 pure-K port of KUI registry/src/components/training_run.rs
// and apps/story/src/extra_story/training_run.rs.

namespace kui_training_run;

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
import primitives.brand_mark;

enum TrainingRunStatus {
    Queued,
    Running,
    Paused,
    Completed,
    Failed,
    Cancelled,
}

struct TrainingLoss {
    step: i64 = 0,
    has_train: bool = false,
    train: f32 = 0.0,
    has_val: bool = false,
    validation: f32 = 0.0,
}

struct TrainingEvent {
    id: u8[..48] = [],
    label: u8[..96] = [],
    has_step: bool = false,
    step: i64 = 0,
}

enum TrainingRunAction {
    Pause,
    Resume,
    Cancel,
    Retry,
    Restart,
    Deploy,
}

struct TrainingRunRequest {
    valid: bool = false,
    id: u64 = 0,
    action: TrainingRunAction = TrainingRunAction.Pause,
}

struct TrainingRunSnapshot {
    status: TrainingRunStatus = TrainingRunStatus.Queued,
    name: u8[..64] = [],
    model: u8[..64] = [],
    details: u8[..96] = [],
    dataset: u8[..96] = [],
    step: i64 = 0,
    total_steps: i64 = 1860,
    epochs: i64 = 3,
    loss: TrainingLoss[..1024] = [],
    has_lr: bool = false,
    learning_rate: f64 = 0.0,
    elapsed_seconds: i64 = 0,
    has_eta: bool = false,
    eta_seconds: i64 = 0,
    events: TrainingEvent[..64] = [],
    has_error: bool = false,
    error: u8[..160] = [],
    has_endpoint: bool = false,
    endpoint: u8[..128] = [],
}

struct TrainingRun {
    snapshot: TrainingRunSnapshot = TrainingRunSnapshot { .. },
    allowed: TrainingRunAction[..8] = [],
    has_pending: bool = false,
    pending: TrainingRunRequest = TrainingRunRequest {},
    last_request: TrainingRunRequest = TrainingRunRequest {},
    request_id: u64 = 0,
    has_cancel_until: bool = false,
    cancel_armed_until: f64 = -10.0,
    has_failure: bool = false,
    failure: u8[..160] = [],
    has_inspected: bool = false,
    inspected: i64 = 0,
    ceiling: f32 = 2.0,
    simulated: bool = false,
    // Demo-only driver state
    demo_zh: bool = false,
    demo_failure_scenario: bool = false,
    demo_fail_deploy_once: bool = true,
    demo_last_tick_at: f64 = 0.0,
    demo_pending_id: u64 = 0,
    demo_pending_at: f64 = 0.0,
}

fn cpy48(dst: u8[..48]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 48);
    while i < n { dst.push(s[i]); i += 1; }
}
fn cpy64(dst: u8[..64]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 64);
    while i < n { dst.push(s[i]); i += 1; }
}
fn cpy96(dst: u8[..96]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 96);
    while i < n { dst.push(s[i]); i += 1; }
}
fn cpy128(dst: u8[..128]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 128);
    while i < n { dst.push(s[i]); i += 1; }
}
fn cpy160(dst: u8[..160]&, s: const u8[:]) {
    dst.resize(0);
    var i: i64 = 0;
    let n = min(s.len, 160);
    while i < n { dst.push(s[i]); i += 1; }
}

fn clone_snapshot(src: const TrainingRunSnapshot&) -> TrainingRunSnapshot {
    var out = TrainingRunSnapshot {
        status: src.status,
        step: src.step,
        total_steps: max(1, src.total_steps),
        epochs: max(1, src.epochs),
        has_lr: src.has_lr,
        learning_rate: src.learning_rate,
        elapsed_seconds: src.elapsed_seconds,
        has_eta: src.has_eta,
        eta_seconds: src.eta_seconds,
        has_error: src.has_error,
        has_endpoint: src.has_endpoint,
        ..
    };
    cpy64(out.name, src.name);
    cpy64(out.model, src.model);
    cpy96(out.details, src.details);
    cpy96(out.dataset, src.dataset);
    cpy160(out.error, src.error);
    cpy128(out.endpoint, src.endpoint);
    out.loss.resize(src.loss.len, TrainingLoss {});
    var i: i64 = 0;
    while i < src.loss.len { out.loss[i] = src.loss[i]; i += 1; }
    out.events.resize(src.events.len, TrainingEvent { .. });
    i = 0;
    while i < src.events.len { out.events[i] = src.events[i]; i += 1; }
    out
}

fn training_event_new(id: const u8[:], label: const u8[:], has_step: bool = false, step: i64 = 0) -> TrainingEvent {
    var ev = TrainingEvent { has_step: has_step, step: step, .. };
    cpy48(ev.id, id);
    cpy96(ev.label, label);
    ev
}

fn training_snapshot_new(name: const u8[:], model: const u8[:], total_steps: i64, epochs: i64) -> TrainingRunSnapshot {
    var snap = TrainingRunSnapshot {
        status: TrainingRunStatus.Queued,
        step: 0,
        total_steps: max(1, total_steps),
        epochs: max(1, epochs),
        ..
    };
    cpy64(snap.name, name);
    cpy64(snap.model, model);
    snap
}

fn new(snapshot: const TrainingRunSnapshot&) -> TrainingRun {
    var st = TrainingRun {
        ceiling: 2.0,
        simulated: false,
        ..
    };
    st.snapshot = clone_snapshot(snapshot);
    st
}

fn with_actions(st: TrainingRun, actions: const TrainingRunAction[:]) -> TrainingRun {
    var out = st;
    out.allowed.resize(actions.len, TrainingRunAction.Pause);
    var i: i64 = 0;
    while i < actions.len { out.allowed[i] = actions[i]; i += 1; }
    out
}

fn with_loss_ceiling(st: TrainingRun, value: f32) -> TrainingRun {
    if is_finite(value) && value > 0.0 {
        return TrainingRun { ceiling: value, ..st };
    }
    st
}

fn with_simulated(st: TrainingRun, simulated: bool) -> TrainingRun {
    TrainingRun { simulated: simulated, ..st }
}

fn set_snapshot(st: TrainingRun&, snapshot: const TrainingRunSnapshot&) {
    if st.snapshot.status != snapshot.status {
        st.has_cancel_until = false;
        st.cancel_armed_until = -10.0;
        st.has_pending = false;
    }
    if st.has_inspected && st.inspected >= snapshot.loss.len {
        st.has_inspected = false;
    }
    st.snapshot = clone_snapshot(snapshot);
}

fn resolve_ok(st: TrainingRun&, id: u64, snapshot: const TrainingRunSnapshot&) -> bool {
    if !st.has_pending || st.pending.id != id { return false; }
    st.has_pending = false;
    st.has_failure = false;
    st.failure.resize(0);
    set_snapshot(st, snapshot);
    true
}

fn resolve_err(st: TrainingRun&, id: u64, err_msg: const u8[:]) -> bool {
    if !st.has_pending || st.pending.id != id { return false; }
    st.has_pending = false;
    st.has_failure = true;
    cpy160(st.failure, err_msg);
    true
}

fn is_allowed(st: const TrainingRun&, a: TrainingRunAction) -> bool {
    var i: i64 = 0;
    while i < st.allowed.len {
        if st.allowed[i] == a { return true; }
        i += 1;
    }
    false
}

fn action_available(s: TrainingRunStatus, a: TrainingRunAction) -> bool {
    match a {
        Pause => s == TrainingRunStatus.Running,
        Resume => s == TrainingRunStatus.Paused,
        Cancel => s == TrainingRunStatus.Queued || s == TrainingRunStatus.Running || s == TrainingRunStatus.Paused,
        Retry => s == TrainingRunStatus.Failed,
        Restart => s == TrainingRunStatus.Failed || s == TrainingRunStatus.Completed || s == TrainingRunStatus.Cancelled,
        Deploy => s == TrainingRunStatus.Completed,
    }
}

fn request_action(st: TrainingRun&, a: TrainingRunAction, now: f64) -> TrainingRunRequest {
    if st.has_pending || !is_allowed(st, a) || !action_available(st.snapshot.status, a) {
        return TrainingRunRequest {};
    }
    if a == TrainingRunAction.Cancel {
        if !st.has_cancel_until || now >= st.cancel_armed_until {
            st.has_cancel_until = true;
            st.cancel_armed_until = now + 3.0;
            return TrainingRunRequest {};
        }
        st.has_cancel_until = false;
        st.cancel_armed_until = -10.0;
    }
    st.request_id += 1;
    let req = TrainingRunRequest { valid: true, id: st.request_id, action: a };
    st.has_pending = true;
    st.pending = req;
    st.last_request = req;
    st.has_failure = false;
    st.failure.resize(0);
    req
}

fn match_model_brand(name: const u8[:]) -> kui::BrandMark, bool {
    var lower: u8[..64] = [];
    var i: i64 = 0;
    while i < name.len && lower.len < 64 {
        let b = name[i];
        if b >= 'A' && b <= 'Z' { lower.push(b + 32); } else { lower.push(b); }
        i += 1;
    }
    if lower == "qwen" || (lower.len >= 5 && lower[0..5] == "qwen ") { return kui::BrandMark.Qwen, true; }
    if lower == "claude" || (lower.len >= 7 && lower[0..7] == "claude ") { return kui::BrandMark.Claude, true; }
    if lower == "openai" || (lower.len >= 4 && (lower[0..4] == "gpt-" || lower[0..4] == "gpt ")) { return kui::BrandMark.OpenAi, true; }
    if lower == "gemini" || (lower.len >= 7 && lower[0..7] == "gemini ") { return kui::BrandMark.Gemini, true; }
    if lower == "mistral" || (lower.len >= 8 && lower[0..8] == "mistral ") { return kui::BrandMark.Mistral, true; }
    if lower == "deepseek" || (lower.len >= 9 && lower[0..9] == "deepseek ") { return kui::BrandMark.DeepSeek, true; }
    if lower == "meta" || (lower.len >= 6 && lower[0..6] == "llama ") { return kui::BrandMark.Meta, true; }
    if lower == "xai" || (lower.len >= 5 && lower[0..5] == "grok ") { return kui::BrandMark.XAi, true; }
    return kui::BrandMark.Kense, false;
}

fn status_text(ui: const kui_ui::Ui&, s: TrainingRunStatus) -> const u8[:] {
    match s {
        Queued => kui::tr(ui, "Queued", "排队中"),
        Running => kui::tr(ui, "Training", "训练中"),
        Paused => kui::tr(ui, "Paused", "已暂停"),
        Completed => kui::tr(ui, "Completed", "已完成"),
        Failed => kui::tr(ui, "Failed", "失败"),
        Cancelled => kui::tr(ui, "Cancelled", "已取消"),
    }
}

fn format_dur(s: i64) -> u8[..24] {
    var out: u8[..24] = [];
    let clamped = max(0, s);
    let txt = if clamped >= 60 { str(clamped / 60, "m ", clamped % 60, "s") } else { str(clamped, "s") };
    var i: i64 = 0;
    while i < min(txt.len, 24) { out.push(txt[i]); i += 1; }
    out
}

fn format_fixed1(val: f32) -> u8[..16] {
    var out: u8[..16] = [];
    if !is_finite(val) { out.append("0.0"); return out; }
    let sc = round(max(0.0, val) * 10.0) as i64;
    let txt = str(sc / 10, ".", sc % 10);
    var i: i64 = 0;
    while i < min(txt.len, 16) { out.push(txt[i]); i += 1; }
    out
}

fn format_loss3(has_val: bool, val: f32) -> u8[..16] {
    var out: u8[..16] = [];
    if !has_val || !is_finite(val) {
        out.append("—");
        return out;
    }
    let sc = round(max(0.0, val) * 1000.0) as i64;
    let w = sc / 1000;
    let f = sc % 1000;
    let zp = if f < 10 { "00" } else if f < 100 { "0" } else { "" };
    let txt = str(w, ".", zp, f);
    var i: i64 = 0;
    while i < min(txt.len, 16) { out.push(txt[i]); i += 1; }
    out
}

fn format_sci2(has_lr: bool, lr: f64) -> u8[..24] {
    var out: u8[..24] = [];
    if !has_lr || !is_finite(lr) {
        out.append("—");
        return out;
    }
    if lr == 0.0 {
        out.append("0.00e0");
        return out;
    }
    var v = abs(lr);
    var exp10: i64 = 0;
    while v >= 10.0 && exp10 < 300 { v /= 10.0; exp10 += 1; }
    while v < 1.0 && exp10 > -300 { v *= 10.0; exp10 -= 1; }
    var sc = round(v * 100.0) as i64;
    if sc >= 1000 { sc /= 10; exp10 += 1; }
    let whole = sc / 100;
    let frac = sc % 100;
    let fpad = if frac < 10 { "0" } else { "" };
    let sign = if lr < 0.0 { "-" } else { "" };
    let txt = str(sign, whole, ".", fpad, frac, "e", exp10);
    var i: i64 = 0;
    while i < min(txt.len, 24) { out.push(txt[i]); i += 1; }
    out
}

fn is_shift_key(ui: const kui_ui::Ui&, key_name: const u8[:]) -> bool, bool {
    var i: i64 = 0;
    while i < ui.events.len {
        let ev = ui.events[i];
        if ev.kind == kui_ui::UiEventKind.KeyDown && ui.event_key_name(ev) == key_name {
            return true, ev.shift;
        }
        i += 1;
    }
    return false, false;
}

fn render(st: TrainingRun&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let _rm = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();
    let base = kui_ui::eid_hash("training-run");
    let graph_id = kui_ui::eid_hash("training-loss-graph");
    let act_base = kui_ui::eid_hash("training-action");

    st.last_request = TrainingRunRequest {};

    // Auto-expire cancel confirmation after 3s even while Paused or Queued
    if st.has_cancel_until {
        if now >= st.cancel_armed_until {
            st.has_cancel_until = false;
            st.cancel_armed_until = -10.0;
        } else {
            ui.request_animation_frame();
        }
    }

    // Action button clicks & keyboard Return/Space activation
    let all_actions: TrainingRunAction[6] = [
        TrainingRunAction.Pause,
        TrainingRunAction.Resume,
        TrainingRunAction.Cancel,
        TrainingRunAction.Retry,
        TrainingRunAction.Restart,
        TrainingRunAction.Deploy,
    ];
    var ai: i64 = 0;
    while ai < 6 {
        let act = all_actions[ai];
        let aid = kui_ui::eid_index(act_base, ai);
        let activated = ui.was_clicked(aid)
            || (ui.is_focused(aid) && (ui.key_pressed_named("Return") || ui.key_pressed_named("Space")));
        if activated {
            let _ = request_action(st, act, now);
            if st.has_cancel_until { ui.request_animation_frame(); }
        }
        ai += 1;
    }

    // Keyboard chart inspection with native K key names ("Left", "Right", "Home", "End", "Escape") + Shift ±10
    if ui.was_clicked(graph_id) { ui.set_focus(graph_id, false); }
    if ui.is_focused(graph_id) && st.snapshot.loss.len > 0 {
        let n = st.snapshot.loss.len;
        let cur = if st.has_inspected { min(n - 1, max(0, st.inspected)) } else { n - 1 };
        let l_hit, l_shift = is_shift_key(ui, "Left");
        let r_hit, r_shift = is_shift_key(ui, "Right");
        if l_hit {
            st.has_inspected = true;
            st.inspected = max(0, cur - (if l_shift { 10 } else { 1 }));
        } else if r_hit {
            st.has_inspected = true;
            st.inspected = min(n - 1, cur + (if r_shift { 10 } else { 1 }));
        } else if ui.key_pressed_named("Home") {
            st.has_inspected = true;
            st.inspected = 0;
        } else if ui.key_pressed_named("End") {
            st.has_inspected = true;
            st.inspected = n - 1;
        } else if ui.key_pressed_named("Escape") {
            st.has_inspected = false;
        }
    }

    let dark = kui::theme_global().mode == kui::ThemeMode.Dark || ui.dark_mode;
    let train_col = if dark { kui_ui::rgb(0x60a5fa) } else { kui_ui::rgb(0x2563eb) };
    let val_col = if dark { kui_ui::rgb(0xc084fc) } else { kui_ui::rgb(0x9333ea) };

    // Selected / latest train & validation values
    var cur_step = st.snapshot.step;
    var has_ct = false;
    var cur_train: f32 = 0.0;
    var has_cv = false;
    var cur_val: f32 = 0.0;
    if st.snapshot.loss.len > 0 {
        if st.has_inspected && st.inspected < st.snapshot.loss.len {
            let sm = st.snapshot.loss[st.inspected];
            cur_step = sm.step;
            has_ct = sm.has_train && is_finite(sm.train);
            cur_train = sm.train;
            has_cv = sm.has_val && is_finite(sm.validation);
            cur_val = sm.validation;
        } else {
            let last = st.snapshot.loss[st.snapshot.loss.len - 1];
            cur_step = last.step;
            var k = st.snapshot.loss.len - 1;
            while k >= 0 {
                if !has_ct && st.snapshot.loss[k].has_train && is_finite(st.snapshot.loss[k].train) {
                    has_ct = true;
                    cur_train = st.snapshot.loss[k].train;
                }
                if !has_cv && st.snapshot.loss[k].has_val && is_finite(st.snapshot.loss[k].validation) {
                    has_cv = true;
                    cur_val = st.snapshot.loss[k].validation;
                }
                if has_ct && has_cv { break; }
                k -= 1;
            }
        }
    }

    let total = max(1, st.snapshot.total_steps);
    let total_f = total as f32;
    let tr_str = format_loss3(has_ct, cur_train);
    let val_str = format_loss3(has_cv, cur_val);
    let chart_aria = str(
        kui::tr(ui, "Step", "步骤"), " ", cur_step, " / ", total, ", ",
        kui::tr(ui, "Train", "训练"), " ", tr_str, ", ",
        kui::tr(ui, "Validation", "验证"), " ", val_str,
    );

    // Responsive graph width (matches measured width or fits cleanly inside 320px/390px viewports)
    let pad_x: f32 = if ui.viewport_w < 380.0 { 14.0 } else { 20.0 };
    let measured_gw = ui.bounds_of(graph_id).size.width;
    let gw = if measured_gw > 40.0 { measured_gw } else { min(482.0, max(200.0, ui.viewport_w - pad_x * 2.0 - 24.0)) };
    let gh: f32 = 190.0;
    let ox: f32 = 32.0;
    let oy: f32 = 12.0;
    let pw = max(20.0, gw - 44.0);
    let ph = max(20.0, gh - 28.0);

    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };

    // 3 horizontal grid lines (ceiling, ceiling/2, 0.0)
    let lvls: f32[3] = [0.0, 0.5, 1.0];
    var li: i64 = 0;
    while li < 3 {
        let gy = oy + ph * lvls[li];
        pb.reset();
        pb.add_rect(ox, gy, pw, 1.0);
        pb.fill_into(dl, p.line);
        li += 1;
    }

    // Decimated polylines (stride = ceil(len / 500))
    let n_loss = st.snapshot.loss.len;
    let stride = max(1, (n_loss + 499) / 500);

    pb.reset();
    var started_t = false;
    var i: i64 = 0;
    while i < n_loss {
        if (i % stride) == 0 || i + 1 == n_loss {
            let sm = st.snapshot.loss[i];
            if sm.has_train && is_finite(sm.train) {
                let x = ox + pw * (min(sm.step, total) / total_f);
                let y = oy + ph * (1.0 - kui_ui::clamp01(sm.train / st.ceiling));
                if started_t { pb.line_to(kui_ui::point(x, y)); } else { pb.move_to(kui_ui::point(x, y)); started_t = true; }
            }
        }
        i += 1;
    }
    if started_t { pb.stroke_into(dl, 2.0, train_col, true); }

    pb.reset();
    var started_v = false;
    i = 0;
    while i < n_loss {
        if (i % stride) == 0 || i + 1 == n_loss {
            let sm = st.snapshot.loss[i];
            if sm.has_val && is_finite(sm.validation) {
                let x = ox + pw * (min(sm.step, total) / total_f);
                let y = oy + ph * (1.0 - kui_ui::clamp01(sm.validation / st.ceiling));
                if started_v { pb.line_to(kui_ui::point(x, y)); } else { pb.move_to(kui_ui::point(x, y)); started_v = true; }
            }
        }
        i += 1;
    }
    if started_v { pb.stroke_into(dl, 2.0, val_col, true); }

    let y_top = format_fixed1(st.ceiling);
    let y_mid = format_fixed1(st.ceiling * 0.5);

    var graph = kui_ui::div(ui)
        .id_u64(graph_id)
        .role(kgpui::Role.Group)
        .aria_label(chart_aria)
        .tab_index(0)
        .w_full()
        .h(gh)
        .relative()
        .rounded(r)
        .focus_ring(p.focus)
        .child(kui_ui::canvas_el(ui, gw, gh, dl.vertices))
        .child(kui_ui::div(ui).absolute().left(0.0).top(3.0).child(kui_ui::text_el(ui, y_top).text_size(12.0).text_color(p.secondary)))
        .child(kui_ui::div(ui).absolute().left(0.0).top(gh * 0.5 - 10.0).child(kui_ui::text_el(ui, y_mid).text_size(12.0).text_color(p.secondary)))
        .child(kui_ui::div(ui).absolute().left(0.0).bottom(7.0).child(kui_ui::text_el(ui, "0.0").text_size(12.0).text_color(p.secondary)));

    if n_loss == 0 {
        let wait_msg = if st.snapshot.status == TrainingRunStatus.Queued {
            kui::tr(ui, "Waiting for GPUs", "等待 GPU 资源")
        } else {
            kui::tr(ui, "Waiting for training samples", "等待训练样本")
        };
        graph = graph.child(
            kui_ui::div(ui).absolute().inset_0().flex_row().items_center().justify_center()
                .child(kui_ui::text_el(ui, wait_msg).text_size(12.0).text_color(p.secondary))
        );
    }

    // Epochs segmented bar (clamped 1..=20, labels only when <= 4)
    let progress = kui_ui::clamp01(min(st.snapshot.step, total) / total_f);
    let epoch_count = max(1, min(20, st.snapshot.epochs));
    var epochs_row = kui_ui::div(ui).w_full().flex_row().gap(4.0);
    var ei: i64 = 0;
    while ei < epoch_count {
        let part = kui_ui::clamp01(progress * epoch_count - ei);
        var col = kui_ui::div(ui)
            .flex_1()
            .min_w(0.0)
            .flex_col()
            .gap(4.0)
            .child(
                kui_ui::div(ui).w_full().h(4.0).rounded(2.0).bg(p.line).overflow_hidden()
                    .child(kui_ui::div(ui).h_full().w_pct(part).rounded(2.0).bg(train_col))
            );
        if epoch_count <= 4 {
            col = col.child(kui_ui::text_el(ui, str(kui::tr(ui, "Epoch", "轮次"), " ", ei + 1)).text_size(12.0).text_color(p.secondary).whitespace_nowrap());
        }
        epochs_row = epochs_row.child(col);
        ei += 1;
    }

    // Stats row
    let cur_epoch = ceil(progress * max(1, st.snapshot.epochs)) as i64;
    let lr_txt = format_sci2(st.snapshot.has_lr, st.snapshot.learning_rate);
    let el_txt = format_dur(st.snapshot.elapsed_seconds);
    let eta_txt: u8[..24] = if st.snapshot.has_eta { format_dur(st.snapshot.eta_seconds) } else { [] };
    let eta_disp: const u8[:] = if st.snapshot.has_eta { eta_txt } else { "—" };

    let stats_row = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .flex_wrap()
        .gap(16.0)
        .child(
            kui_ui::div(ui).flex_col().gap(2.0)
                .child(kui_ui::text_el(ui, kui::tr(ui, "Epoch", "轮次")).text_size(12.0).text_color(p.secondary))
                .child(kui_ui::text_el(ui, str(cur_epoch, " / ", st.snapshot.epochs)).text_size(14.0).text_color(p.ink))
        )
        .child(
            kui_ui::div(ui).flex_col().gap(2.0)
                .child(kui_ui::text_el(ui, kui::tr(ui, "Learning rate", "学习率")).text_size(12.0).text_color(p.secondary))
                .child(kui_ui::text_el(ui, lr_txt).text_size(14.0).text_color(p.ink))
        )
        .child(
            kui_ui::div(ui).flex_col().gap(2.0)
                .child(kui_ui::text_el(ui, kui::tr(ui, "Elapsed", "已用时间")).text_size(12.0).text_color(p.secondary))
                .child(kui_ui::text_el(ui, el_txt).text_size(14.0).text_color(p.ink))
        )
        .child(
            kui_ui::div(ui).flex_col().gap(2.0)
                .child(kui_ui::text_el(ui, kui::tr(ui, "ETA", "预计剩余")).text_size(12.0).text_color(p.secondary))
                .child(kui_ui::text_el(ui, eta_disp).text_size(14.0).text_color(p.ink))
        );

    // Events feed (latest 3 reversed, min_h 68, h 32 per row)
    var events_col = kui_ui::div(ui).w_full().min_h(68.0).flex_col().gap(0.0);
    if st.snapshot.events.len == 0 {
        events_col = events_col.child(
            kui_ui::div(ui).pt(8.0).child(
                kui_ui::text_el(ui, kui::tr(ui, "Evals and checkpoints show here", "在此显示评估和检查点")).text_size(12.0).text_color(p.secondary)
            )
        );
    } else {
        var shown: i64 = 0;
        var k = st.snapshot.events.len - 1;
        while k >= 0 && shown < 3 {
            let ev = st.snapshot.events[k];
            let txt = if ev.has_step { str(ev.label, " · ", ev.step) } else { str(ev.label) };
            events_col = events_col.child(
                kui_ui::div(ui).h(32.0).flex_row().items_center()
                    .child(kui_ui::text_el(ui, txt).text_size(12.0).text_color(p.secondary))
            );
            shown += 1;
            k -= 1;
        }
    }

    // Actions row
    let cancel_armed = st.has_cancel_until && now < st.cancel_armed_until;
    var actions_row = kui_ui::div(ui).flex_row().flex_wrap().gap(8.0);
    ai = 0;
    while ai < 6 {
        let act = all_actions[ai];
        if is_allowed(st, act) && action_available(st.snapshot.status, act) {
            let lbl = match act {
                Pause => kui::tr(ui, "Pause", "暂停"),
                Resume => kui::tr(ui, "Resume", "继续"),
                Cancel => if cancel_armed { kui::tr(ui, "Confirm cancel", "确认取消") } else { kui::tr(ui, "Cancel", "取消") },
                Retry => kui::tr(ui, "Retry", "重试"),
                Restart => kui::tr(ui, "Run again", "重新运行"),
                Deploy => kui::tr(ui, "Deploy", "部署"),
            };
            let is_danger = act == TrainingRunAction.Cancel && cancel_armed;
            let is_primary = act == TrainingRunAction.Resume || act == TrainingRunAction.Retry || act == TrainingRunAction.Deploy;
            var btn = kui_ui::div(ui)
                .id_u64(kui_ui::eid_index(act_base, ai))
                .role(kgpui::Role.Button)
                .aria_label(lbl)
                .tab_index(0)
                .h(32.0)
                .px_pad(10.0)
                .flex_none()
                .rounded(8.0)
                .bg(if is_primary { p.bright } else { p.panel })
                .hover_bg(if is_primary { kui::primary_hover(p, 0.12) } else { p.hover })
                .when(is_danger) { it.border_1().border_color(p.danger.opacity(0.42)) }
                .opacity(if st.has_pending { 0.5 } else { 1.0 })
                .flex_row()
                .items_center()
                .justify_center()
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui_ui::text_el(ui, lbl).text_size(14.0).font_medium().text_color(if is_primary { p.inverse } else { p.ink }).whitespace_nowrap());
            actions_row = actions_row.child(btn);
        }
        ai += 1;
    }

    // Header
    let bm, has_bm = match_model_brand(st.snapshot.model);
    var hdr_left = kui_ui::div(ui).flex_1().min_w(0.0).flex_row().items_center().gap(10.0);
    if has_bm { hdr_left = hdr_left.child(kui::brand_mark_el(ui, bm, 24.0, p.ink)); }
    let sub_txt = if st.snapshot.details.len > 0 {
        str(st.snapshot.model, " · ", st.snapshot.details)
    } else {
        str(st.snapshot.model)
    };
    hdr_left = hdr_left.child(
        kui_ui::div(ui).flex_1().min_w(0.0).flex_col().gap(2.0)
            .child(kui_ui::text_el(ui, st.snapshot.name).text_size(15.0).line_height(20.0).font_semibold().text_color(p.ink).truncate())
            .child(kui_ui::text_el(ui, sub_txt).text_size(12.0).text_color(p.secondary).truncate())
    );

    // Legend row
    let leg_row = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(
            kui_ui::div(ui).flex_row().items_center().gap(8.0)
                .child(kui_ui::div(ui).w(12.0).h(2.0).rounded_full().bg(train_col))
                .child(kui_ui::text_el(ui, str(kui::tr(ui, "Train", "训练"), " ", tr_str)).text_size(12.0).text_color(p.secondary).whitespace_nowrap())
        )
        .child(
            kui_ui::div(ui).flex_row().items_center().gap(8.0)
                .child(kui_ui::div(ui).w(12.0).h(2.0).rounded_full().bg(val_col))
                .child(kui_ui::text_el(ui, str(kui::tr(ui, "Validation", "验证"), " ", val_str)).text_size(12.0).text_color(p.secondary).whitespace_nowrap())
        )
        .child(kui_ui::text_el(ui, str(kui::tr(ui, "Step", "步骤"), " ", cur_step, " / ", total)).text_size(12.0).text_color(p.secondary).whitespace_nowrap());

    var card = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .w_full()
        .max_w(522.0)
        .pt(20.0)
        .px_pad(pad_x)
        .pb(16.0)
        .rounded(r)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(16.0)
        .child(
            kui_ui::div(ui).w_full().min_h(40.0).flex_row().items_center().justify_between().gap(12.0)
                .child(hdr_left)
                .child(kui_ui::text_el(ui, status_text(ui, st.snapshot.status)).text_size(12.0).text_color(p.secondary).whitespace_nowrap())
        )
        .child(leg_row)
        .child(graph)
        .child(epochs_row)
        .child(stats_row)
        .child(events_col);

    if st.snapshot.has_error && st.snapshot.error.len > 0 {
        card = card.child(kui_ui::text_el(ui, st.snapshot.error).text_size(13.0).text_color(p.danger));
    }
    if st.snapshot.has_endpoint && st.snapshot.endpoint.len > 0 {
        card = card.child(kui_ui::text_el(ui, str(kui::tr(ui, "Endpoint", "端点"), " ", st.snapshot.endpoint)).text_size(12.0).text_color(p.secondary));
    }
    if st.has_failure && st.failure.len > 0 {
        card = card.child(kui_ui::text_el(ui, st.failure).text_size(13.0).text_color(p.danger));
    }
    if st.has_pending {
        card = card.child(kui_ui::text_el(ui, kui::tr(ui, "Waiting for host confirmation…", "等待宿主确认…")).text_size(12.0).text_color(p.secondary));
    }

    var foot_row = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(8.0)
        .pt(12.0)
        .border_t_1()
        .border_color(p.line);
    if st.snapshot.dataset.len > 0 {
        foot_row = foot_row.child(kui_ui::text_el(ui, st.snapshot.dataset).text_size(12.0).text_color(p.secondary));
    }
    foot_row = foot_row.child(actions_row);
    card = card.child(foot_row);

    if st.simulated {
        card = card.child(kui_ui::text_el(ui, kui::tr(ui, "Simulated training data", "模拟训练数据")).text_size(12.0).text_color(p.secondary));
    }

    card
}

var preview_states: TrainingRun[24] = [TrainingRun { .. }; 24];

fn demo_has_event(snap: const TrainingRunSnapshot&, id: const u8[:]) -> bool {
    var i: i64 = 0;
    while i < snap.events.len {
        if snap.events[i].id == id { return true; }
        i += 1;
    }
    false
}

fn demo_step_once(st: TrainingRun&, ui: const kui_ui::Ui&) {
    if st.snapshot.status != TrainingRunStatus.Running { return; }
    st.snapshot.step = min(st.snapshot.total_steps, st.snapshot.step + 40);
    st.snapshot.elapsed_seconds += 1;
    st.snapshot.has_eta = true;
    st.snapshot.eta_seconds = (st.snapshot.total_steps - st.snapshot.step) / 40;
    let prog = st.snapshot.step / max(1.0, st.snapshot.total_steps as f32);
    let lv = 1.5 * exp(-3.2 * prog) + 0.1;
    let step = st.snapshot.step;
    let has_v = (step % 160) == 0;
    st.snapshot.loss.push(TrainingLoss {
        step: step,
        has_train: true,
        train: lv,
        has_val: has_v,
        validation: lv + 0.08,
    });
    if (step % 400) == 0 {
        st.snapshot.events.push(training_event_new(str("checkpoint-", step), kui::tr(ui, "Simulated checkpoint", "模拟检查点"), true, step));
    }
    if st.demo_failure_scenario && step >= 720 && !demo_has_event(st.snapshot, "oom") {
        st.snapshot.status = TrainingRunStatus.Failed;
        st.snapshot.has_error = true;
        cpy160(st.snapshot.error, kui::tr(ui, "Worker ran out of memory at step 720. Reduce batch size or retry.", "工作节点在第 720 步显存不足。请减小批次大小或重试。"));
        st.snapshot.events.push(training_event_new("oom", kui::tr(ui, "Out of memory", "显存不足"), true, step));
    } else if st.snapshot.step >= st.snapshot.total_steps {
        st.snapshot.status = TrainingRunStatus.Completed;
        st.snapshot.eta_seconds = 0;
        st.snapshot.events.push(training_event_new("done", kui::tr(ui, "Simulation completed", "模拟运行已完成"), false, 0));
    }
}

fn build_demo_run(ui: const kui_ui::Ui&, failure: bool, preseed: i64, now: f64, is_zh: bool) -> TrainingRun {
    var snap = training_snapshot_new("support-triage-v3", "Qwen 3.8 Max", 1860, 3);
    cpy96(snap.details, "LoRA r16 · 8× H200");
    cpy96(snap.dataset, kui::tr(ui, "support-tickets-42k.jsonl", "support-tickets-42k.jsonl"));
    snap.status = TrainingRunStatus.Running;
    snap.has_lr = true;
    snap.learning_rate = 0.0002;
    snap.has_eta = true;
    snap.eta_seconds = 46;
    snap.events.push(training_event_new("start", kui::tr(ui, "Training started", "训练已开始")));

    let acts: TrainingRunAction[6] = [
        TrainingRunAction.Pause,
        TrainingRunAction.Resume,
        TrainingRunAction.Cancel,
        TrainingRunAction.Retry,
        TrainingRunAction.Restart,
        TrainingRunAction.Deploy,
    ];
    var st = new(snap)
        .with_actions(acts)
        .with_loss_ceiling(2.0)
        .with_simulated(true);
    st.demo_zh = is_zh;
    st.demo_failure_scenario = failure;
    st.demo_fail_deploy_once = true;
    st.demo_last_tick_at = now;
    var k: i64 = 0;
    while k < preseed {
        if st.snapshot.status != TrainingRunStatus.Running { break; }
        demo_step_once(st, ui);
        k += 1;
    }
    st
}

fn demo_apply_pending(st: TrainingRun&, ui: const kui_ui::Ui&, now: f64) {
    if !st.has_pending { return; }
    let req = st.pending;
    if req.action == TrainingRunAction.Deploy && st.demo_fail_deploy_once {
        st.demo_fail_deploy_once = false;
        let _ = resolve_err(st, req.id, kui::tr(ui, "Endpoint quota reached. Retry deployment.", "端点配额已满，请重试部署。"));
        return;
    }
    var next_snap = clone_snapshot(st.snapshot);
    match req.action {
        Pause => { next_snap.status = TrainingRunStatus.Paused; },
        Resume => { next_snap.status = TrainingRunStatus.Running; st.demo_last_tick_at = now; },
        Cancel => { next_snap.status = TrainingRunStatus.Cancelled; },
        Retry => { next_snap.status = TrainingRunStatus.Running; next_snap.has_error = false; next_snap.error.resize(0); st.demo_last_tick_at = now; },
        Restart => {
            let fresh = build_demo_run(ui, st.demo_failure_scenario, 0, now, st.demo_zh);
            next_snap = fresh.snapshot;
            st.demo_last_tick_at = now;
        },
        Deploy => {
            next_snap.has_endpoint = true;
            cpy128(next_snap.endpoint, "https://api.example.test/v1/models/support-triage-v3");
        },
    }
    let _ = resolve_ok(st, req.id, next_snap);
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let g_demo .= preview_states[ui.preview_slot];
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let now = kui_ui::now_secs();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let is_zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let scen_base = kui_ui::eid_hash("tr-demo-scen");

    if kui_ui::begin_demo(ui, "demo:training_run:session") || g_demo.demo_zh != is_zh {
        g_demo = build_demo_run(ui, false, 22, now, is_zh);
    }

    var sc: i64 = 0;
    while sc < 2 {
        if ui.was_clicked(kui_ui::eid_index(scen_base, sc)) {
            g_demo = build_demo_run(ui, sc == 1, if sc == 1 { 15 } else { 22 }, now, is_zh);
        }
        sc += 1;
    }

    // Resolve simulated 280ms host action
    if g_demo.has_pending {
        if g_demo.demo_pending_id != g_demo.pending.id {
            g_demo.demo_pending_id = g_demo.pending.id;
            g_demo.demo_pending_at = now;
        }
        if rm || (now - g_demo.demo_pending_at) >= 0.28 {
            demo_apply_pending(g_demo, ui, now);
            g_demo.demo_pending_id = 0;
        } else {
            ui.request_animation_frame();
        }
    }

    // Live simulation tick every 600ms while Running (ticks even under reduced motion, matching Rust)
    if g_demo.snapshot.status == TrainingRunStatus.Running && !g_demo.has_pending {
        if now - g_demo.demo_last_tick_at >= 0.60 {
            g_demo.demo_last_tick_at = now;
            demo_step_once(g_demo, ui);
        }
        ui.request_animation_frame();
    }

    let card = render(g_demo, ui);
    if g_demo.has_pending && g_demo.demo_pending_id != g_demo.pending.id {
        g_demo.demo_pending_id = g_demo.pending.id;
        g_demo.demo_pending_at = now;
        ui.request_animation_frame();
    }

    var scen_row = kui_ui::div(ui).flex_row().flex_wrap().justify_center().gap(6.0);
    sc = 0;
    while sc < 2 {
        let lbl = if sc == 0 { kui::tr(ui, "Healthy run", "正常训练") } else { kui::tr(ui, "Out of memory", "显存不足") };
        let active = g_demo.demo_failure_scenario == (sc == 1);
        scen_row = scen_row.child(
            kui_ui::div(ui)
                .id_u64(kui_ui::eid_index(scen_base, sc))
                .role(kgpui::Role.Button)
                .aria_label(lbl)
                .tab_index(0)
                .selected(active)
                .h(30.0)
                .px_pad(11.0)
                .flex_none()
                .rounded(r)
                .bg(if active { p.bright } else { p.panel })
                .border_1()
                .border_color(if active { p.bright } else { p.line })
                .hover_bg(if active { kui::primary_hover(p, 0.12) } else { p.hover })
                .flex_row()
                .items_center()
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui_ui::text_el(ui, lbl).text_size(12.5).font_medium().text_color(if active { p.inverse } else { p.ink }).whitespace_nowrap())
        );
        sc += 1;
    }

    kui_ui::div(ui)
        .w_full()
        .p(if ui.viewport_w < 540.0 { 8.0 } else { 14.0 })
        .flex_col()
        .items_center()
        .justify_center()
        .gap(12.0)
        .child(scen_row)
        .child(card)
}
