// GenerationStats (GenerationReadout) — Inspect token usage, throughput sparkline, latency, and cost.
// Direct 1:1 pure-K port of upstream KUI `registry/src/components/generation_stats.rs`
// and `apps/story/src/family_story/operations.rs` ("generation-stats").

namespace kui_generation_stats;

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
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;
import primitives.brand_mark;
import primitives.clipboard;
import primitives.ops_surface;

struct Metrics {
    first_token_ms: i64 = 0,
    duration_ms: i64 = 0,
    input_tokens: i64 = 0,
    output_tokens: i64 = 0,
    input_rate: f64 = 0.0,
    output_rate: f64 = 0.0,
    running: bool = false,
    samples: f32[..48] = [],
}

enum GenerationState {
    Waiting,
    Streaming,
    Done,
    Stopped,
    Failed,
}

enum ReadoutVariant {
    Card,
    Inline,
}

struct UsageBreakdown {
    cached_tokens: i64 = 0,
    reasoning_tokens: i64 = 0,
    cached_input_rate: f64 = 0.0,
}

struct RetryGeneration {}

struct GenerationReadout {
    id_str: const u8[:] = "generation-stats",
    model: u8[..64] = [],
    data: Metrics = Metrics {},
    details: bool = false,
    count: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    has_state: bool = false,
    state: GenerationState = GenerationState.Done,
    error_msg: u8[..128] = [],
    usage: UsageBreakdown = UsageBreakdown {},
    variant: ReadoutVariant = ReadoutVariant.Card,
    measured_width: f32 = 0.0,
    copied_state: i32 = 0, // 0 none, 1 copied, -1 failed
    clock_start: f64 = -1.0,
    details_open_prev: bool = false,
    details_fold: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    details_h: f32 = 144.0,
    err_open_prev: bool = false,
    err_fold: kui_ui::Slide = kui_ui::Slide { omega: 20.14 },
    err_h: f32 = 40.0,
}

fn is_zh(ui: const kui_ui::Ui&) -> bool {
    ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese
}

fn tr(ui: const kui_ui::Ui&, en: const u8[:], zh: const u8[:]) -> const u8[:] {
    if is_zh(ui) { zh } else { en }
}

fn new(id: const u8[:], model: const u8[:], data: Metrics) -> GenerationReadout {
    var m: u8[..64] = [];
    m.append(model[0..min(model.len, 64)]);
    var out = GenerationReadout {
        id_str: id,
        model: m,
        data: data,
        details: false,
        has_state: false,
        state: if data.running { GenerationState.Streaming } else { GenerationState.Done },
        variant: ReadoutVariant.Card,
        measured_width: 0.0,
        copied_state: 0,
        clock_start: kui_ui::now_secs(),
        details_open_prev: false,
        details_h: 144.0,
        err_open_prev: false,
        err_h: 40.0,
        ..
    };
    out.count.reset(data.output_tokens);
    out.details_fold.reset(0.0);
    out.err_fold.reset(0.0);
    out
}

fn with_variant(st: GenerationReadout, v: ReadoutVariant) -> GenerationReadout {
    var out = st;
    out.variant = v;
    out
}

fn set_model(st: GenerationReadout&, model: const u8[:]) {
    st.model.resize(0);
    st.model.append(model[0..min(model.len, 64)]);
}

fn set_state(st: GenerationReadout&, state: GenerationState, err: const u8[:] = "") {
    st.has_state = true;
    st.state = state;
    st.copied_state = 0;
    st.error_msg.resize(0);
    if state == GenerationState.Failed {
        st.error_msg.append(err[0..min(err.len, 128)]);
    }
}

fn set_usage(st: GenerationReadout&, usage: UsageBreakdown) {
    st.usage = usage;
}

fn set_metrics(st: GenerationReadout&, data: Metrics, rm: bool = false) {
    if data.output_tokens < st.data.output_tokens {
        st.count.reset(data.output_tokens);
    } else {
        st.count.duration(data.output_tokens, 0.10, rm);
    }
    st.data = data;
}

fn details_open(st: const GenerationReadout&) -> bool {
    st.details
}

fn int_to_str(v: i64) -> u8[..24] {
    var b: u8[..24] = [];
    format(b, v);
    b
}

fn fmt_usd4(val: f64) -> u8[..24] {
    let scaled = max(0, round((val * 10000.0) as f32) as i64);
    let whole = scaled / 10000;
    let frac = scaled % 10000;
    var out: u8[..24] = [];
    out.append("$");
    out.append(int_to_str(whole));
    out.append(".");
    if frac < 1000 { out.append("0"); }
    if frac < 100 { out.append("0"); }
    if frac < 10 { out.append("0"); }
    out.append(int_to_str(frac));
    out
}

fn fmt_usd2(val: f64) -> u8[..24] {
    let scaled = max(0, round((val * 100.0) as f32) as i64);
    let whole = scaled / 100;
    let frac = scaled % 100;
    var out: u8[..24] = [];
    out.append("$");
    out.append(int_to_str(whole));
    out.append(".");
    if frac < 10 { out.append("0"); }
    out.append(int_to_str(frac));
    out
}

fn fmt_f64_6(val: f64) -> u8[..32] {
    let neg = val < 0.0;
    let av = if neg { -val } else { val };
    let scaled = round((av * 1000000.0) as f32) as i64;
    let whole = scaled / 1000000;
    let frac = scaled % 1000000;
    var out: u8[..32] = [];
    if neg { out.append("-"); }
    out.append(int_to_str(whole));
    out.append(".");
    if frac < 100000 { out.append("0"); }
    if frac < 10000 { out.append("0"); }
    if frac < 1000 { out.append("0"); }
    if frac < 100 { out.append("0"); }
    if frac < 10 { out.append("0"); }
    out.append(int_to_str(frac));
    out
}

fn fmt_f32_2(val: f32) -> u8[..24] {
    let neg = val < 0.0;
    let av = if neg { -val } else { val };
    let scaled = round(av * 100.0) as i64;
    let whole = scaled / 100;
    let frac = scaled % 100;
    var out: u8[..24] = [];
    if neg { out.append("-"); }
    out.append(int_to_str(whole));
    out.append(".");
    if frac < 10 { out.append("0"); }
    out.append(int_to_str(frac));
    out
}

fn fmt_secs2(ms: i64) -> u8[..24] {
    let scaled = max(0, round((ms as f32) / 10.0) as i64);
    let whole = scaled / 100;
    let frac = scaled % 100;
    var out: u8[..24] = [];
    out.append(int_to_str(whole));
    out.append(".");
    if frac < 10 { out.append("0"); }
    out.append(int_to_str(frac));
    out.append("s");
    out
}

fn fmt_ms(ms: i64) -> u8[..24] {
    var out: u8[..24] = [];
    if ms <= 0 {
        out.append("—");
    } else {
        out.append(int_to_str(ms));
        out.append("ms");
    }
    out
}

fn ascii_lower(b: u8) -> u8 {
    if b >= 65 && b <= 90 { b + 32 } else { b }
}

fn contains_icase(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 || needle.len > hay.len { return false; }
    var i: i64 = 0;
    while i + needle.len <= hay.len {
        var ok = true;
        var j: i64 = 0;
        while j < needle.len {
            if ascii_lower(hay[i + j]) != ascii_lower(needle[j]) {
                ok = false;
                break;
            }
            j += 1;
        }
        if ok { return true; }
        i += 1;
    }
    false
}

fn match_model_brand(model: const u8[:]) -> kui::BrandMark, bool {
    if contains_icase(model, "claude") || contains_icase(model, "anthropic") { return kui::BrandMark.Claude, true; }
    if contains_icase(model, "gpt") || contains_icase(model, "openai") || contains_icase(model, "o1") || contains_icase(model, "o3") || contains_icase(model, "o4") { return kui::BrandMark.OpenAi, true; }
    if contains_icase(model, "gemini") { return kui::BrandMark.Gemini, true; }
    if contains_icase(model, "mistral") { return kui::BrandMark.Mistral, true; }
    if contains_icase(model, "deepseek") { return kui::BrandMark.DeepSeek, true; }
    if contains_icase(model, "llama") || contains_icase(model, "meta") { return kui::BrandMark.Meta, true; }
    if contains_icase(model, "qwen") { return kui::BrandMark.Qwen, true; }
    if contains_icase(model, "grok") || contains_icase(model, "xai") { return kui::BrandMark.XAi, true; }
    if contains_icase(model, "kense") { return kui::BrandMark.Kense, true; }
    return kui::BrandMark.Kense, false;
}

fn is_valid_sample(v: f32) -> bool {
    // Exclude NaN and infinities and negatives
    v >= 0.0 && v < 1e20 && (v == v)
}

fn format_stats_json(
    model: const u8[:],
    d: const Metrics&,
    usage: const UsageBreakdown&,
    cost: f64,
    has_speed: bool,
    speed: f32,
) -> u8[..512] {
    var out: u8[..512] = [];
    out.append("{\"model\":\"");
    var i: i64 = 0;
    while i < model.len && out.len < 440 {
        let c = model[i];
        if c == '"' || c == '\\' {
            out.push('\\');
            out.push(c);
        } else if c >= 32 {
            out.push(c);
        }
        i += 1;
    }
    let cached = min(usage.cached_tokens, d.input_tokens);
    out.append("\",\"first_token_ms\":");
    out.append(int_to_str(d.first_token_ms));
    out.append(",\"duration_ms\":");
    out.append(int_to_str(d.duration_ms));
    out.append(",\"input_tokens\":");
    out.append(int_to_str(d.input_tokens));
    out.append(",\"cached_input_tokens\":");
    out.append(int_to_str(cached));
    out.append(",\"output_tokens\":");
    out.append(int_to_str(d.output_tokens));
    out.append(",\"reasoning_tokens\":");
    out.append(int_to_str(usage.reasoning_tokens));
    out.append(",\"tokens_per_second\":");
    if has_speed {
        out.append(fmt_f32_2(speed));
    } else {
        out.append("null");
    }
    out.append(",\"cost_usd\":");
    out.append(fmt_f64_6(cost));
    out.append("}");
    out
}

fn render_sparkline(ui: kui_ui::Ui&, raw_samples: const f32[:], stroke_c: kgpui::Hsla) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let w_px: f32 = 56.0;
    let h_px: f32 = 20.0;

    var samples: f32[..48] = [];
    let start_i = if raw_samples.len > 48 { raw_samples.len - 48 } else { 0 };
    var si: i64 = start_i;
    while si < raw_samples.len {
        let v = raw_samples[si];
        if is_valid_sample(v) {
            samples.push(v);
        }
        si += 1;
    }

    let n = samples.len;
    if n >= 2 {
        var mn: f32 = samples[0];
        var mx: f32 = samples[0];
        var k: i64 = 1;
        while k < n {
            if samples[k] < mn { mn = samples[k]; }
            if samples[k] > mx { mx = samples[k]; }
            k += 1;
        }
        let span = max(1.0, mx - mn);
        var last_p = kui_ui::point(0.0, 0.0);
        var i: i64 = 0;
        while i < n {
            let b = samples[max(0, i - 1)];
            let a = samples[min(n - 1, i + 1)];
            let v = b * 0.25 + samples[i] * 0.5 + a * 0.25;
            let px_x = 1.0 + (w_px - 2.0) * i / (n - 1);
            let px_y = 2.0 + (h_px - 4.0) * (1.0 - (v - mn) / span);
            let pt = kui_ui::point(px_x, px_y);
            if i == 0 {
                pb.move_to(pt);
            } else {
                let mx_x = (last_p.x + pt.x) * 0.5;
                pb.cubic_to(kui_ui::point(mx_x, last_p.y), kui_ui::point(mx_x, pt.y), pt);
            }
            last_p = pt;
            i += 1;
        }
        pb.stroke_into(dl, 1.25, stroke_c, true);
    }
    kui_ui::canvas_el(ui, w_px, h_px, dl.vertices).flex_shrink(1.0)
}

fn details_btn_id(id_str: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id_str), "details")
}

fn copy_btn_id(id_str: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id_str), "copy")
}

fn retry_btn_id(id_str: const u8[:]) -> u64 {
    kui_ui::eid_child(kui_ui::eid_hash(id_str), "retry-generation")
}

fn render(st: GenerationReadout&, ui: kui_ui::Ui&) -> kui_ui::El, bool {
    let p = kui::paint_get();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let radius_md = kui::theme_global().tokens.radius.md;
    let base = kui_ui::eid_hash(st.id_str);
    let head_wrap_id = kui_ui::eid_child(base, "head-wrap");
    let details_id = details_btn_id(st.id_str);
    let copy_id = copy_btn_id(st.id_str);
    let retry_id = retry_btn_id(st.id_str);
    let status_swap_id = kui_ui::eid_child(base, "generation-status");
    let details_inner_id = kui_ui::eid_child(base, "details-inner");
    let err_inner_id = kui_ui::eid_child(base, "err-inner");

    if st.clock_start < 0.0 {
        st.clock_start = kui_ui::now_secs();
    }

    let state = if st.has_state {
        st.state
    } else if st.data.running {
        GenerationState.Streaming
    } else {
        GenerationState.Done
    };

    var retry_emitted = false;
    if ui.was_clicked(details_id) {
        st.details = !st.details;
    }
    if ui.was_clicked(retry_id) && state == GenerationState.Failed {
        retry_emitted = true;
    }

    // Measure panel width from header wrapper (matches Rust on_children_prepainted)
    let hw_w = ui.bounds_of(head_wrap_id).size.width;
    if hw_w > 1.0 {
        st.measured_width = hw_w + 32.0;
    }
    let width = if st.measured_width > 1.0 { st.measured_width } else { ui.viewport_w - 40.0 };
    let narrow = width < 440.0;
    let grid_wide = width >= 600.0;
    let inline = st.variant == ReadoutVariant.Inline;
    let pending = state == GenerationState.Waiting || state == GenerationState.Streaming;

    let out_f, count_moving = st.count.value(rm);
    if count_moving { ui.request_animation_frame(); }
    let output = max(0, round(out_f) as i64);

    let d = st.data;
    let cached = min(st.usage.cached_tokens, d.input_tokens);
    let uncached = max(0, d.input_tokens - cached);
    let cost: f64 = (uncached * d.input_rate
        + cached * st.usage.cached_input_rate
        + output * d.output_rate) / 1000000.0;

    let sampling_ms = max(0, d.duration_ms - d.first_token_ms);
    let has_avg_speed = sampling_ms > 0;
    let avg_speed: f32 = if has_avg_speed { d.output_tokens * 1000.0 / sampling_ms } else { 0.0 };
    var has_speed = has_avg_speed;
    var speed = avg_speed;
    if state == GenerationState.Streaming {
        var si = d.samples.len - 1;
        while si >= 0 {
            if is_valid_sample(d.samples[si]) {
                has_speed = true;
                speed = d.samples[si];
                break;
            }
            si -= 1;
        }
    }

    // Copy stats JSON via clipboard feedback
    let copy_clicked = ui.was_clicked(copy_id);
    if copy_clicked || ui.clipboard_owner == copy_id {
        let json_buf = format_stats_json(st.model, d, st.usage, cost, has_speed, speed);
        let fb = kui::copy_feedback(ui, copy_id, json_buf, copy_clicked);
        if fb != 0 {
            st.copied_state = fb;
        }
    }

    // Folds: Details (144px, 0.26s) & Error (40px, 0.26s)
    let det_target: f32 = if st.details { 1.0 } else { 0.0 };
    if st.details_open_prev != st.details {
        st.details_open_prev = st.details;
        st.details_fold.duration(det_target, 0.26, rm);
    }
    let det_amt_raw, det_moving = st.details_fold.value(rm);
    let det_amt = kui_ui::clamp01(det_amt_raw);
    if det_moving { ui.request_animation_frame(); }
    let details_mounted = st.details || det_amt > 0.001;
    let dh_m = ui.bounds_of(details_inner_id).size.height;
    if dh_m > 0.5 { st.details_h = dh_m; }

    let has_error = state == GenerationState.Failed;
    let err_target: f32 = if has_error { 1.0 } else { 0.0 };
    if st.err_open_prev != has_error {
        st.err_open_prev = has_error;
        st.err_fold.duration(err_target, 0.26, rm);
    }
    let err_amt_raw, err_moving = st.err_fold.value(rm);
    let err_amt = kui_ui::clamp01(err_amt_raw);
    if err_moving { ui.request_animation_frame(); }
    let err_mounted = has_error || err_amt > 0.001;
    let eh_m = ui.bounds_of(err_inner_id).size.height;
    if eh_m > 0.5 { st.err_h = eh_m; }

    // Metrics strings
    let m_ttft = fmt_ms(if state == GenerationState.Waiting { d.duration_ms } else { d.first_token_ms });
    var m_spd: u8[..24] = [];
    if has_speed {
        m_spd.append(int_to_str(round(speed) as i64));
        m_spd.append(" tok/s");
    } else {
        m_spd.append("—");
    }
    let m_out = int_to_str(output);
    let m_cost = fmt_usd4(cost);

    let l0 = tr(ui, "First token", "首个词元");
    let l1 = tr(ui, "Speed", "速度");
    let l2 = tr(ui, "Output tokens", "输出词元");
    let l3 = tr(ui, "Cost", "费用");

    // Status line & icon
    let status_ink = match state {
        Done => p.success,
        Failed => p.danger,
        _ => p.secondary,
    };
    var status_buf: u8[..64] = [];
    match state {
        Waiting => { status_buf.append(tr(ui, "Waiting", "等待首个词元")); },
        Streaming => { status_buf.append(tr(ui, "Streaming", "生成中")); },
        Done => {
            status_buf.append(tr(ui, "Done in", "已完成"));
            status_buf.append(" ");
            status_buf.append(fmt_secs2(d.duration_ms));
        },
        Stopped => {
            status_buf.append(tr(ui, "Stopped at", "已停止"));
            status_buf.append(" ");
            status_buf.append(fmt_secs2(d.duration_ms));
        },
        Failed => { status_buf.append(tr(ui, "Failed", "失败")); },
    }

    let status_icon = if pending {
        if !rm { ui.request_animation_frame(); }
        let phase = if rm { 0.0 } else { ((kui_ui::now_secs() - st.clock_start) as f32) * 1.25 };
        kui::glyph_spinner(ui, 12.0, phase, status_ink)
    } else {
        let g = match state {
            Done => kui::Glyph.Check,
            Stopped => kui::Glyph.Pause,
            Failed => kui::Glyph.Alert,
            _ => kui::Glyph.Clock,
        };
        kui::glyph_icon(ui, g, 12.0, status_ink)
    };

    let mbm, has_mbm = match_model_brand(st.model);
    let model_icon = if has_mbm {
        kui::brand_mark_el(ui, mbm, 16.0, p.ink)
    } else {
        kui::glyph_icon(ui, kui::Glyph.Monitor, 16.0, p.secondary)
    };

    let det_chevron = if st.details { kui::Glyph.Up } else { kui::Glyph.Down };
    let det_lbl = tr(ui, "Details", "详细信息");
    let details_control = if narrow {
        kui::ops_action(ui, details_id, det_lbl, false)
            .size(30.0)
            .expanded(st.details)
            .child(kui::glyph_icon(ui, det_chevron, 16.0, p.secondary))
    } else {
        kui::ops_text_action(ui, details_id, det_lbl, false)
            .gap(4.0)
            .expanded(st.details)
            .child(kui::glyph_icon(ui, det_chevron, 12.0, p.secondary))
    };

    let head = kui_ui::div(ui)
        .id_u64(head_wrap_id)
        .w_full()
        .min_w(0.0)
        .flex_row()
        .items_center()
        .gap(7.0)
        .child(model_icon)
        .child(kui_ui::text_el(ui, st.model).min_w(0.0).text_size(13.0).line_height(18.0).font_semibold().text_color(p.ink).truncate())
        .child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(4.0)
                .flex_none()
                .child(status_icon)
                .child(kui::ops_swap_label(ui, status_swap_id, status_buf, 12.0, p.secondary, 17.0, false))
        )
        .child(kui_ui::div(ui).flex_1())
        .child(details_control);

    // Metrics content: Card 4/2-column grid vs Inline wrapped notes
    var metrics_content = kui_ui::div(ui).w_full();
    if inline {
        var s0: u8[..64] = []; s0.append(l0); s0.append(": "); s0.append(m_ttft);
        var s1: u8[..64] = []; s1.append(l1); s1.append(": "); s1.append(m_spd);
        var s2: u8[..64] = []; s2.append(l2); s2.append(": "); s2.append(m_out);
        var s3: u8[..64] = []; s3.append(l3); s3.append(": "); s3.append(m_cost);
        metrics_content = kui_ui::div(ui)
            .w_full()
            .flex_row()
            .flex_wrap()
            .items_center()
            .gap(8.0)
            .child(kui::ops_note(ui, s0))
            .child(kui::ops_note(ui, s1))
            .child(kui::ops_note(ui, s2))
            .child(kui::ops_note(ui, s3));
    } else {
        let cell0 = kui_ui::div(ui).flex_1().min_w(0.0).flex_col().gap(2.0)
            .child(kui::ops_note(ui, l0))
            .child(kui_ui::text_el(ui, m_ttft).text_size(16.0).line_height(24.0).text_color(p.ink).whitespace_nowrap());

        let cell1 = kui_ui::div(ui).flex_1().min_w(0.0).pl(16.0).border_l_1().border_color(p.line).flex_col().gap(2.0)
            .child(kui::ops_note(ui, l1))
            .child(
                kui_ui::div(ui).flex_row().items_center().gap(4.0).min_w(0.0)
                    .child(kui_ui::text_el(ui, m_spd).min_w(70.0).flex_none().text_size(16.0).line_height(24.0).text_color(p.ink).whitespace_nowrap())
                    .child(render_sparkline(ui, d.samples, p.ink))
            );

        let cell2 = kui_ui::div(ui).flex_1().min_w(0.0).when(grid_wide) { it.pl(16.0).border_l_1().border_color(p.line) }.flex_col().gap(2.0)
            .child(kui::ops_note(ui, l2))
            .child(kui_ui::text_el(ui, m_out).text_size(16.0).line_height(24.0).text_color(p.ink).whitespace_nowrap());

        let cell3 = kui_ui::div(ui).flex_1().min_w(0.0).pl(16.0).border_l_1().border_color(p.line).flex_col().gap(2.0)
            .child(kui::ops_note(ui, l3))
            .child(kui_ui::text_el(ui, m_cost).text_size(16.0).line_height(24.0).text_color(p.ink).whitespace_nowrap());

        if grid_wide {
            metrics_content = kui_ui::div(ui).w_full().flex_row().items_stretch().gap(0.0)
                .child(cell0).child(cell1).child(cell2).child(cell3);
        } else {
            metrics_content = kui_ui::div(ui).w_full().flex_col().gap(13.0)
                .child(kui_ui::div(ui).w_full().flex_row().items_stretch().gap(0.0).child(cell0).child(cell1))
                .child(kui_ui::div(ui).w_full().flex_row().items_stretch().gap(0.0).child(cell2).child(cell3));
        }
    }

    var aria: u8[..96] = [];
    aria.append(st.model);
    aria.append(" ");
    aria.append(tr(ui, "stats", "统计"));

    var card = kui_ui::div(ui)
        .id_u64(base)
        .role(kgpui::Role.Group)
        .aria_label(aria)
        .w_full()
        .max_w(760.0)
        .p(if inline { 0.0 } else { 16.0 })
        .rounded(radius_md)
        .bg(if inline { kgpui::transparent_black() } else { p.panel })
        .when(!inline) { it.border_1().border_color(p.line) }
        .flex_col()
        .gap(12.0)
        .child(head)
        .child(metrics_content);

    // Failed error fold
    if err_mounted {
        var retry_btn = kui::ops_text_action(ui, retry_id, tr(ui, "Retry", "重试"), false);
        if !has_error {
            retry_btn = retry_btn.tab_index(-1).cursor(kgpui::CursorStyle.Arrow);
        }
        let err_inner = kui_ui::div(ui)
            .id_u64(err_inner_id)
            .w_full()
            .flex_row()
            .items_center()
            .justify_between()
            .gap(8.0)
            .child(kui::ops_note(ui, st.error_msg).text_color(p.danger).flex_1())
            .child(retry_btn);
        card = card.child(
            kui_ui::div(ui)
                .mt(-12.0 * (1.0 - err_amt))
                .w_full()
                .flex_none()
                .when(err_amt < 0.999) { it.h(st.err_h * err_amt).overflow_hidden() }
                .opacity(err_amt)
                .child(err_inner)
        );
    }

    // Details breakdown fold
    if details_mounted {
        let first_share = kui_ui::clamp01(min(d.first_token_ms, d.duration_ms) / max(1.0, d.duration_ms as f32));
        var lat_ft: u8[..48] = [];
        lat_ft.append(tr(ui, "First token", "首个词元"));
        lat_ft.append(" ");
        lat_ft.append(fmt_ms(d.first_token_ms));

        var lat_gen: u8[..48] = [];
        lat_gen.append(tr(ui, "Generation", "生成"));
        lat_gen.append(" ");
        lat_gen.append(fmt_ms(sampling_ms));

        var lat_tot: u8[..48] = [];
        lat_tot.append(tr(ui, "Total", "总计"));
        lat_tot.append(" ");
        lat_tot.append(fmt_ms(d.duration_ms));

        var tot_lbl: u8[..64] = [];
        tot_lbl.append(tr(ui, "Total", "总计"));
        tot_lbl.append(" · ");
        tot_lbl.append(m_cost);

        let copy_lbl = if st.copied_state > 0 {
            tr(ui, "Copied", "已复制")
        } else if st.copied_state < 0 {
            tr(ui, "Copy failed", "复制失败")
        } else {
            tr(ui, "Copy stats", "复制统计")
        };

        var b_rows = kui_ui::div(ui).w_full().flex_col().gap(8.0)
            .child(
                kui_ui::div(ui).w_full().flex_row().items_center().justify_between().gap(8.0)
                    .child(kui::ops_note(ui, tr(ui, "Tokens", "词元")).flex_1())
                    .when(!narrow) { it.child(kui_ui::div(ui).w(90.0).flex_none().child(kui::ops_note(ui, tr(ui, "Rate / 1M", "每百万费率")).whitespace_nowrap())) }
                    .child(kui_ui::div(ui).w(64.0).flex_none().flex_row().justify_end().child(kui::ops_note(ui, tr(ui, "Cost", "费用")).whitespace_nowrap()))
            );

        // Input row
        var in_lbl: u8[..48] = [];
        in_lbl.append(tr(ui, "Input", "输入"));
        in_lbl.append("  ");
        in_lbl.append(int_to_str(uncached));
        b_rows = b_rows.child(
            kui_ui::div(ui).w_full().flex_row().items_center().justify_between().gap(8.0)
                .child(kui::ops_note(ui, in_lbl).flex_1())
                .when(!narrow) { it.child(kui_ui::div(ui).w(90.0).flex_none().child(kui::ops_note(ui, fmt_usd2(d.input_rate)).whitespace_nowrap())) }
                .child(kui_ui::div(ui).w(64.0).flex_none().flex_row().justify_end().child(kui::ops_note(ui, fmt_usd4(uncached * d.input_rate / 1000000.0)).whitespace_nowrap()))
        );

        // Cached input row
        if cached > 0 {
            var ca_lbl: u8[..48] = [];
            ca_lbl.append(tr(ui, "Cached input", "缓存输入"));
            ca_lbl.append("  ");
            ca_lbl.append(int_to_str(cached));
            b_rows = b_rows.child(
                kui_ui::div(ui).w_full().flex_row().items_center().justify_between().gap(8.0)
                    .child(kui::ops_note(ui, ca_lbl).flex_1())
                    .when(!narrow) { it.child(kui_ui::div(ui).w(90.0).flex_none().child(kui::ops_note(ui, fmt_usd2(st.usage.cached_input_rate)).whitespace_nowrap())) }
                    .child(kui_ui::div(ui).w(64.0).flex_none().flex_row().justify_end().child(kui::ops_note(ui, fmt_usd4(cached * st.usage.cached_input_rate / 1000000.0)).whitespace_nowrap()))
            );
        }

        // Output row
        var out_lbl: u8[..48] = [];
        out_lbl.append(tr(ui, "Output", "输出"));
        out_lbl.append("  ");
        out_lbl.append(int_to_str(output));
        b_rows = b_rows.child(
            kui_ui::div(ui).w_full().flex_row().items_center().justify_between().gap(8.0)
                .child(kui::ops_note(ui, out_lbl).flex_1())
                .when(!narrow) { it.child(kui_ui::div(ui).w(90.0).flex_none().child(kui::ops_note(ui, fmt_usd2(d.output_rate)).whitespace_nowrap())) }
                .child(kui_ui::div(ui).w(64.0).flex_none().flex_row().justify_end().child(kui::ops_note(ui, fmt_usd4(output * d.output_rate / 1000000.0)).whitespace_nowrap()))
        );

        // Reasoning row
        if st.usage.reasoning_tokens > 0 {
            var rs_lbl: u8[..48] = [];
            rs_lbl.append(tr(ui, "Reasoning", "推理"));
            rs_lbl.append("  ");
            rs_lbl.append(int_to_str(st.usage.reasoning_tokens));
            b_rows = b_rows.child(
                kui_ui::div(ui).w_full().flex_row().items_center().justify_between().gap(8.0)
                    .child(kui::ops_note(ui, rs_lbl).flex_1())
                    .when(!narrow) { it.child(kui_ui::div(ui).w(90.0).flex_none().child(kui::ops_note(ui, "$0.00").whitespace_nowrap())) }
                    .child(kui_ui::div(ui).w(64.0).flex_none().flex_row().justify_end().child(kui::ops_note(ui, "$0.0000").whitespace_nowrap()))
            );
        }

        let breakdown = kui_ui::div(ui)
            .id_u64(details_inner_id)
            .w_full()
            .flex_col()
            .gap(8.0)
            .child(kui::ops_divider(ui))
            .child(kui::ops_note(ui, tr(ui, "Latency", "延迟")))
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .h(6.0)
                    .rounded_full()
                    .overflow_hidden()
                    .bg(p.hover)
                    .flex_row()
                    .child(kui_ui::div(ui).h_full().w_pct(first_share).bg(p.secondary))
                    .child(kui_ui::div(ui).h_full().w_pct(1.0 - first_share).bg(p.bright.opacity(0.68)))
            )
            .child(
                kui_ui::div(ui).w_full().flex_row().flex_wrap().items_center().justify_between().gap(8.0)
                    .child(kui::ops_note(ui, lat_ft))
                    .child(kui::ops_note(ui, lat_gen))
                    .child(kui::ops_note(ui, lat_tot))
            )
            .child(kui::ops_divider(ui))
            .child(b_rows)
            .child(kui::ops_divider(ui))
            .child(
                kui_ui::div(ui).w_full().flex_row().items_center().justify_between().gap(8.0)
                    .child(kui::ops_title(ui, tot_lbl))
                    .child(kui::ops_text_action(ui, copy_id, copy_lbl, false))
            );

        card = card.child(
            kui_ui::div(ui)
                .mt(-12.0 * (1.0 - det_amt))
                .w_full()
                .flex_none()
                .when(det_amt < 0.999) { it.h(st.details_h * det_amt).overflow_hidden() }
                .opacity(det_amt)
                .child(breakdown)
        );
    }

    return card, retry_emitted;
}

// ---------------------------------------------------------------------------
// Story / Showcase Demo (matches KUI apps/story/src/family_story/operations.rs)
// ---------------------------------------------------------------------------

struct RunSpec {
    model: const u8[:],
    ttft: i64,
    duration: i64,
    target_out: i64,
    input_tokens: i64,
    input_rate: f64,
    output_rate: f64,
}

fn demo_spec(index: i64) -> RunSpec {
    match index % 4 {
        0 => RunSpec { model: "Claude Sonnet 5.5", ttft: 420, duration: 3640, target_out: 284, input_tokens: 1147, input_rate: 3.0,  output_rate: 15.0 },
        1 => RunSpec { model: "GPT-6.1 Sol",       ttft: 550, duration: 4590, target_out: 336, input_tokens: 1370, input_rate: 4.0,  output_rate: 18.0 },
        2 => RunSpec { model: "Gemini 3.8 Flash",  ttft: 260, duration: 2960, target_out: 642, input_tokens: 1640, input_rate: 0.45, output_rate: 2.75 },
        _ => RunSpec { model: "Mistral Large 4",   ttft: 380, duration: 3290, target_out: 244, input_tokens: 1024, input_rate: 2.0,  output_rate: 7.0  },
    }
}

fn demo_metrics(index: i64, elapsed_ms: i64) -> Metrics {
    let sp = demo_spec(index);
    let span = max(1, sp.duration - sp.ttft);
    let stream_ms = max(0, elapsed_ms - sp.ttft);
    let frac = kui_ui::clamp01((stream_ms as f32) / span);
    let out_tok = round(sp.target_out * frac) as i64;
    let base_speed = (sp.target_out as f32) * 1000.0 / span;
    let n_samples = min(48, if stream_ms > 0 { (stream_ms + 159) / 160 } else { 0 });
    var smps: f32[..48] = [];
    var i: i64 = 0;
    while i < n_samples {
        let v = base_speed * (1.0 + 0.08 * sin((i as f32) * 0.41) + 0.02 * sin((i as f32) * 0.74));
        smps.push(v);
        i += 1;
    }
    Metrics {
        first_token_ms: if elapsed_ms >= sp.ttft { sp.ttft } else { 0 },
        duration_ms: min(elapsed_ms, sp.duration),
        input_tokens: sp.input_tokens,
        output_tokens: out_tok,
        input_rate: sp.input_rate,
        output_rate: sp.output_rate,
        running: elapsed_ms < sp.duration,
        samples: smps,
    }
}

struct DemoState {
    readout: GenerationReadout = GenerationReadout {},
    selected: i64 = 0,
    cycling: bool = true,
    playing: bool = false,
    dwelling: bool = false,
    failed_mistral: bool = false,
    sim_ms: i64 = 0,
    last_tick: f64 = -1.0,
    dwell_accum: f64 = 0.0,
}

var preview_states: DemoState[24] = [DemoState {}; 24];

fn demo_start_run(ds: DemoState&, index: i64, cycling: bool, rm: bool) {
    let sp = demo_spec(index);
    ds.selected = index % 4;
    ds.cycling = cycling;
    ds.readout.set_model(sp.model);
    ds.readout.set_usage(UsageBreakdown {
        cached_tokens: if ds.selected == 0 { 0 } else { sp.input_tokens / 6 },
        reasoning_tokens: 0,
        cached_input_rate: sp.input_rate * 0.1,
    });
    if rm {
        ds.sim_ms = sp.duration;
        ds.playing = false;
        ds.dwelling = false;
        ds.readout.set_metrics(demo_metrics(ds.selected, sp.duration), true);
        ds.readout.set_state(GenerationState.Done);
    } else {
        ds.sim_ms = 0;
        ds.playing = true;
        ds.dwelling = false;
        ds.dwell_accum = 0.0;
        ds.last_tick = kui_ui::now_secs();
        ds.readout.set_metrics(demo_metrics(ds.selected, 0), false);
        ds.readout.set_state(GenerationState.Waiting);
    }
}

fn demo_replay_id() -> u64 { kui_ui::eid_hash("demo:generation-stats:replay") }
fn demo_next_id() -> u64 { kui_ui::eid_hash("demo:generation-stats:next") }

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = clamp(ui.preview_slot, 0, 23);
    var dk: u8[..48] = [];
    format(dk, "demo:generation_stats:s", slot);
    let reset = kui_ui::begin_demo(ui, dk, true);
    let ds .= preview_states[slot];
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let p = kui::paint_get();
    let r_surf = kui::surface_radius();

    if reset {
        let sp0 = demo_spec(0);
        ds.readout = new("generation-stats", sp0.model, demo_metrics(0, sp0.duration));
        ds.failed_mistral = false;
        demo_start_run(ds, 0, true, rm);
    }

    if ui.was_clicked(demo_replay_id()) {
        demo_start_run(ds, ds.selected, false, rm);
    }
    if ui.was_clicked(demo_next_id()) {
        demo_start_run(ds, (ds.selected + 1) % 4, false, rm);
    }

    // Advance playback / dwell timers when motion enabled
    if !rm {
        let now = kui_ui::now_secs();
        let dt = max(0.0, now - ds.last_tick);
        if ds.playing {
            let sp = demo_spec(ds.selected);
            if dt >= 0.08 {
                let steps = max(1, (dt / 0.08) as i64);
                ds.last_tick = now;
                let prev = ds.sim_ms;
                ds.sim_ms = min(sp.duration, ds.sim_ms + steps * 80);
                let fail = ds.selected == 3 && ds.sim_ms >= 1500 && !ds.failed_mistral;
                ds.readout.set_metrics(demo_metrics(ds.selected, ds.sim_ms), false);
                if fail {
                    ds.failed_mistral = true;
                    ds.playing = false;
                    ds.dwelling = false;
                    ds.readout.set_state(GenerationState.Failed, tr(ui, "The sample response timed out.", "样例响应超时。"));
                } else if ds.sim_ms >= sp.duration {
                    ds.playing = false;
                    ds.readout.set_state(GenerationState.Done);
                    if ds.cycling {
                        ds.dwelling = true;
                        ds.dwell_accum = 0.0;
                    }
                } else if prev < sp.ttft && ds.sim_ms >= sp.ttft {
                    ds.readout.set_state(GenerationState.Streaming);
                }
            }
            if ds.playing { ui.request_animation_frame(); }
        } else if ds.dwelling && ds.cycling {
            ds.last_tick = now;
            if !ds.readout.details_open() {
                ds.dwell_accum += dt;
            }
            if ds.dwell_accum >= 1.6 {
                demo_start_run(ds, (ds.selected + 1) % 4, true, false);
            }
            ui.request_animation_frame();
        }
    }

    let card_el, retried = ds.readout.render(ui);
    if retried {
        demo_start_run(ds, ds.selected, true, rm);
        ui.request_animation_frame();
    }

    let opts = kui_ui::div(ui)
        .w_full()
        .max_w(760.0)
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_center()
        .gap(8.0)
        .child(
            kui_ui::div(ui)
                .id_u64(demo_replay_id())
                .role(kgpui::Role.Button)
                .aria_label(tr(ui, "Replay generation", "重播生成过程"))
                .tab_index(0)
                .h(30.0)
                .px_pad(11.0)
                .flex_none()
                .rounded(r_surf)
                .bg(p.panel)
                .hover_bg(p.hover)
                .border_1()
                .border_color(p.line)
                .flex_row()
                .items_center()
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui_ui::text_el(ui, tr(ui, "Replay generation", "重播生成过程")).text_size(12.0).text_color(p.ink).whitespace_nowrap())
        )
        .child(
            kui_ui::div(ui)
                .id_u64(demo_next_id())
                .role(kgpui::Role.Button)
                .aria_label(tr(ui, "Next sample model", "下一个样例模型"))
                .tab_index(0)
                .h(30.0)
                .px_pad(11.0)
                .flex_none()
                .rounded(r_surf)
                .bg(p.panel)
                .hover_bg(p.hover)
                .border_1()
                .border_color(p.line)
                .flex_row()
                .items_center()
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui_ui::text_el(ui, tr(ui, "Next sample model", "下一个样例模型")).text_size(12.0).text_color(p.ink).whitespace_nowrap())
        );

    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .gap(10.0)
        .child(card_el)
        .child(opts)
}
