// Gauge — Accessible 270-degree circular meter with viewport reveal, smooth Slide transitions, rounded caps, and semantic thresholds.
// Source-to-source pure-K port of KUI registry/src/components/gauge.rs & extra_story/charts.rs.

namespace kui_gauge;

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
import foundation.init;
import primitives.control;
import primitives.family;

enum GaugeTone {
    Accent,
    Success,
    Warning,
    Danger,
}

fn g_cpy64(dst: u8[..64]&, src: const u8[:]) { dst.resize(0); let n = min(src.len, 64); if n > 0 { dst.append(src[0..n]); } }

struct GaugeThreshold {
    from: f32 = 0.0,
    label: u8[..64] = [],
    tone: GaugeTone = GaugeTone.Accent,
}

fn threshold_new(from: f32, label: const u8[:], tone: GaugeTone) -> GaugeThreshold {
    var t = GaugeThreshold { from: from, tone: tone, .. };
    g_cpy64(t.label, label);
    t
}

struct Gauge {
    id_str: u8[..64] = [],
    label: u8[..64] = [],
    detail: u8[..64] = [],
    min_val: f32 = 0.0,
    max_val: f32 = 100.0,
    value: f32 = 0.0,
    tone: GaugeTone = GaugeTone.Accent,
    size: f32 = 176.0,
    thresholds: GaugeThreshold[..16] = [],
    displayed: kui_ui::Slide = kui_ui::Slide {},
    started: bool = false,
    filled: bool = false,
    visible: bool = true,
    measured_w: f32 = 0.0,
    measured_h: f32 = 0.0,
    prev_half_visible: bool = false,
}

fn new(id: const u8[:], label: const u8[:], value: f32) -> Gauge {
    var g = Gauge {
        min_val: 0.0,
        max_val: 100.0,
        value: if is_finite(value) { value } else { 0.0 },
        tone: GaugeTone.Accent,
        size: 176.0,
        displayed: kui_ui::slide_new(0.0),
        started: false,
        filled: false,
        visible: true,
        ..
    };
    g_cpy64(g.id_str, id);
    g_cpy64(g.label, label);
    g
}

fn with_range(g: Gauge, lo: f32, hi: f32) -> Gauge {
    if is_finite(lo) && is_finite(hi) && hi > lo {
        return Gauge { min_val: lo, max_val: hi, ..g };
    }
    g
}

fn with_detail(g: Gauge, detail: const u8[:]) -> Gauge {
    var out = g;
    g_cpy64(out.detail, detail);
    out
}

fn with_tone(g: Gauge, tone: GaugeTone) -> Gauge {
    Gauge { tone: tone, ..g }
}

fn with_thresholds(g: Gauge, thresholds: const GaugeThreshold[:]) -> Gauge {
    var out = g;
    out.thresholds.resize(0);
    let n = min(thresholds.len, 16);
    var i: i64 = 0;
    while i < n {
        out.thresholds.push(thresholds[i]);
        i += 1;
    }
    out
}

fn value(g: const Gauge&) -> f32 {
    g.value
}

fn set_visible(g: Gauge&, visible: bool) {
    if g.visible != visible {
        g.visible = visible;
    }
}

fn gauge_fraction(g: const Gauge&) -> f32 {
    kui_ui::clamp01((g.value - g.min_val) / max(0.0001, g.max_val - g.min_val))
}

fn set_value(g: Gauge&, v: f32, rm: bool = false) {
    if !is_finite(v) { return; }
    g.value = v;
    if g.started {
        g.displayed.duration(g.gauge_fraction(), 0.42, rm || kui::disabled_motion());
    }
}

fn half_visible(b: kui_ui::Bounds, vw: f32, vh: f32) -> bool {
    let w = b.size.width;
    let h = b.size.height;
    if w <= 0.0 || h <= 0.0 { return false; }
    let x = b.origin.x;
    let y = b.origin.y;
    let vis_w = max(0.0, min(x + w, vw) - max(0.0, x));
    let vis_h = max(0.0, min(y + h, vh) - max(0.0, y));
    vis_w * vis_h >= w * h * 0.5
}

fn tone_color(p: kui::Paint, tone: GaugeTone) -> kgpui::Hsla {
    match tone {
        Accent => p.bright,
        Success => p.success,
        Warning => kui_ui::rgb(0xd49522),
        Danger => p.danger,
    }
}

fn draw_ring_arc(dl: kui_ui::DrawList&, pb: kui_ui::PathBuilder&, w: f32, h: f32, frac: f32, color: kgpui::Hsla) {
    let sz = min(w, h / 0.9);
    if sz <= 0.0 { return; }
    let cx = w * 0.5;
    let cy = sz * 0.5;
    let radius = sz * 0.42;
    let start: f32 = -1.25 * (PI as f32);
    let span: f32 = 1.5 * (PI as f32) * kui_ui::clamp01(frac);
    let stroke_w = sz * 0.09;
    let segs = max(8, ceil(72.0 * kui_ui::clamp01(frac)) as i64);
    pb.reset();
    pb.add_arc(cx, cy, radius, start, start + span, segs);
    pb.stroke_into(dl, stroke_w, color, true);
}

fn render_with_thresholds(g: Gauge&, ui: kui_ui::Ui&, thresholds: const GaugeThreshold[:]) -> kui_ui::El {
    let p = kui::paint_get();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let eid = kui_ui::eid_hash(g.id_str);
    let target_frac = g.gauge_fraction();

    let measured = ui.bounds_of(eid);
    let is_hv = half_visible(measured, ui.viewport_w, ui.viewport_h);
    let visible = g.visible && is_hv;

    if measured.size.width <= 0.0 {
        if g.visible { ui.request_animation_frame(); }
    } else if measured.size.width != g.measured_w || measured.size.height != g.measured_h || is_hv != g.prev_half_visible {
        g.measured_w = measured.size.width;
        g.measured_h = measured.size.height;
        g.prev_half_visible = is_hv;
        ui.request_animation_frame();
    }

    if !g.started && visible {
        g.started = true;
        g.displayed.duration(target_frac, 0.768, rm);
    } else if g.started && abs(g.displayed.to - target_frac) > 0.0001 {
        g.displayed.duration(target_frac, 0.42, rm);
    }

    let pv, active = g.displayed.value(rm);
    if visible && active {
        ui.request_animation_frame();
    }
    if g.started && visible && !active {
        g.filled = true;
    }

    let progress = kui_ui::clamp01(pv);
    let current = g.min_val + progress * (g.max_val - g.min_val);

    var resolved_tone = g.tone;
    var best_idx: i64 = -1;
    var best_from: f32 = -1e30;
    var ti: i64 = 0;
    while ti < thresholds.len {
        let b = thresholds[ti];
        if is_finite(b.from) && b.from <= current && b.from >= best_from {
            best_from = b.from;
            resolved_tone = b.tone;
            best_idx = ti;
        }
        ti += 1;
    }

    let status_lbl: const u8[:] = if best_idx >= 0 { thresholds[best_idx].label } else { "" };
    let color = tone_color(p, resolved_tone);
    let fallback_w = min(g.size, max(1.0, ui.viewport_w - 32.0));
    let w = if measured.size.width > 0.0 { measured.size.width } else { fallback_w };
    let h = w * 0.9;

    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    draw_ring_arc(dl, pb, w, h, 1.0, color.opacity(0.13));
    if progress > 0.001 {
        draw_ring_arc(dl, pb, w, h, progress, color);
    }

    let disp_pct = round(progress * 100.0) as i64;
    let target_pct = round(target_frac * 100.0) as i64;
    let clamped_val = kui_ui::clampf(g.value, g.min_val, g.max_val);

    var aria_buf: u8[>..] = [];
    if status_lbl.len > 0 {
        format(aria_buf, g.label, ": ", target_pct, "%, ", status_lbl);
    } else {
        format(aria_buf, g.label, ": ", target_pct, "%");
    }

    var readout_col = kui_ui::div(ui)
        .absolute()
        .top(0.0)
        .left(0.0)
        .w_full()
        .h(w)
        .flex_col()
        .items_center()
        .justify_center()
        .gap(4.0)
        .child(
            kui_ui::div(ui)
                .flex_row()
                .items_end()
                .justify_center()
                .child(
                    kui_ui::text_el(ui, str(disp_pct))
                        .text_size(w * 30.0 / 176.0)
                        .line_height(w * 30.0 / 176.0)
                        .font_medium()
                        .text_color(p.ink)
                        .whitespace_nowrap(),
                )
                .child(
                    kui_ui::text_el(ui, "%")
                        .ml(1.0)
                        .text_size(w * 15.0 / 176.0)
                        .line_height(w * 18.0 / 176.0)
                        .font_weight(kui_ui::FontWeight.Regular)
                        .text_color(p.secondary)
                        .whitespace_nowrap(),
                ),
        );
    if g.filled && status_lbl.len > 0 {
        readout_col = readout_col.child(
            kui_ui::text_el(ui, status_lbl)
                .min_w(100.0)
                .text_size(12.0)
                .line_height(17.0)
                .font_medium()
                .text_color(color)
                .text_center()
                .whitespace_nowrap(),
        );
    }

    let meter = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Meter)
        .aria_label(aria_buf)
        .aria_min_numeric_value(g.min_val)
        .aria_max_numeric_value(g.max_val)
        .aria_numeric_value(clamped_val)
        .relative()
        .w_full()
        .max_w(g.size)
        .h(h)
        .child(kui_ui::canvas_el(ui, w, h, dl.vertices))
        .child(readout_col);

    var caption = kui_ui::div(ui)
        .flex_col()
        .items_center()
        .gap(3.0)
        .child(
            kui_ui::text_el(ui, g.label)
                .text_size(14.0)
                .line_height(20.0)
                .font_medium()
                .text_color(p.ink)
                .whitespace_nowrap(),
        );
    if g.detail.len > 0 {
        caption = caption.child(
            kui_ui::text_el(ui, g.detail)
                .text_size(12.0)
                .line_height(17.0)
                .text_color(p.faint)
                .whitespace_nowrap(),
        );
    }

    kui_ui::div(ui)
        .w(fallback_w)
        .max_w(g.size)
        .flex_shrink(1.0)
        .min_w_0()
        .flex_col()
        .items_center()
        .gap(10.0)
        .child(meter)
        .child(caption)
}

fn render(g: Gauge&, ui: kui_ui::Ui&) -> kui_ui::El {
    let ts: GaugeThreshold[..16] = g.thresholds;
    render_with_thresholds(g, ui, ts)
}

struct GaugeDemoSlot {
    step: i64 = 0,
    g0: Gauge = Gauge {},
    g1: Gauge = Gauge {},
    g2: Gauge = Gauge {},
}

var demo_slots: GaugeDemoSlot[24] = [GaugeDemoSlot {}; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let rad = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let slot .= demo_slots[ui.preview_slot];

    let v_storage: f32[3] = [68.0, 37.0, 91.0];
    let v_avail: f32[3] = [96.0, 81.0, 99.0];
    let v_cpu: f32[3] = [42.0, 74.0, 23.0];

    if ui.begin_demo("demo:gauge", true) {
        slot.step = 0;
        slot.g0 = new("gauge-storage", if zh { "存储空间" } else { "Storage" }, v_storage[0])
            .with_detail(if zh { "已使用的容量" } else { "Used capacity" })
            .with_tone(GaugeTone.Accent);
        slot.g1 = new("gauge-availability", if zh { "可用性" } else { "Availability" }, v_avail[0])
            .with_detail(if zh { "过去 30 天" } else { "Last 30 days" })
            .with_tone(GaugeTone.Success);
        slot.g2 = new("gauge-processor", if zh { "处理器" } else { "Processor" }, v_cpu[0])
            .with_detail(if zh { "当前负载" } else { "Current load" })
            .with_tone(GaugeTone.Warning);
    }

    let sid = kui_ui::eid_hash("demo:gauge");
    let btn_id = kui_ui::eid_child(sid, "change-values");
    if ui.was_clicked(btn_id) {
        slot.step = (slot.step + 1) % 3;
        slot.g0.set_value(v_storage[slot.step], rm);
        slot.g1.set_value(v_avail[slot.step], rm);
        slot.g2.set_value(v_cpu[slot.step], rm);
    }

    let meters_row = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_center()
        .gap(28.0)
        .child(slot.g0.render(ui))
        .child(slot.g1.render(ui))
        .child(slot.g2.render(ui));

    let btn_lbl = if zh { "切换数值" } else { "Change values" };
    let btn = kui_ui::div(ui)
        .id_u64(btn_id)
        .role(kgpui::Role.Button)
        .aria_label(btn_lbl)
        .tab_index(0)
        .focus_ring(p.focus)
        .flex_none()
        .h(36.0)
        .px_pad(14.0)
        .rounded(rad)
        .bg(p.panel)
        .hover_bg(p.hover)
        .border_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .justify_center()
        .cursor_pointer()
        .child(
            kui_ui::text_el(ui, btn_lbl)
                .text_size(13.5)
                .font_medium()
                .text_color(p.ink)
                .whitespace_nowrap(),
        );

    kui_ui::div(ui)
        .w_full()
        .p(20.0)
        .flex_col()
        .items_center()
        .justify_center()
        .gap(28.0)
        .child(meters_row)
        .child(btn)
}
