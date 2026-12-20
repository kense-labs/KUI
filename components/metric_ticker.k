// MetricTicker — Host-driven live metrics strip with clipped rolling digits,
// directional polarity chips, optional marquee mode, and hover/click/keyboard inspection panel.
// Source-to-source pure-K port of KUI registry/src/components/metric_ticker.rs
// and apps/story/src/extra_story/charts.rs.

namespace kui_metric_ticker;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.draw;
import engine.path;
import engine.text;
import engine.state;
import engine.element;
import foundation.init;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;

enum TickerDelta {
    Percent,
    Absolute,
}

enum TickerGood {
    Up,
    Down,
}

struct TickerMetric {
    id: u8[..48] = [],
    label: u8[..64] = [],
    value: f64 = 0.0,
    prefix: u8[..16] = [],
    suffix: u8[..16] = [],
    decimals: i64 = 0,
    delta: TickerDelta = TickerDelta.Percent,
    good: TickerGood = TickerGood.Up,
    history: f64[..24] = [],
    caption: u8[..128] = [],
}

fn sbuf48(s: const u8[:]) -> u8[..48] {
    var b: u8[..48] = [];
    let tk = min(s.len, 48);
    if tk > 0 { b.append(s[0..tk]); }
    b
}

fn sbuf64(s: const u8[:]) -> u8[..64] {
    var b: u8[..64] = [];
    let tk = min(s.len, 64);
    if tk > 0 { b.append(s[0..tk]); }
    b
}

fn sbuf16(s: const u8[:]) -> u8[..16] {
    var b: u8[..16] = [];
    let tk = min(s.len, 16);
    if tk > 0 { b.append(s[0..tk]); }
    b
}

fn sbuf128(s: const u8[:]) -> u8[..128] {
    var b: u8[..128] = [];
    let tk = min(s.len, 128);
    if tk > 0 { b.append(s[0..tk]); }
    b
}

fn metric_new(id: const u8[:], label: const u8[:], value: f64) -> TickerMetric {
    TickerMetric {
        id: sbuf48(id),
        label: sbuf64(label),
        value: value,
        prefix: [],
        suffix: [],
        decimals: 0,
        delta: TickerDelta.Percent,
        good: TickerGood.Up,
        history: [],
        caption: [],
    }
}

fn with_format(m: TickerMetric, prefix: const u8[:], suffix: const u8[:], decimals: i64) -> TickerMetric {
    TickerMetric {
        prefix: sbuf16(prefix),
        suffix: sbuf16(suffix),
        decimals: max(0, min(6, decimals)),
        ..m
    }
}

fn with_change(m: TickerMetric, delta: TickerDelta, good: TickerGood) -> TickerMetric {
    TickerMetric { delta: delta, good: good, ..m }
}

fn with_history(m: TickerMetric, hist: const f64[:]) -> TickerMetric {
    var out: f64[..24] = [];
    let start = if hist.len > 24 { hist.len - 24 } else { 0 };
    var i = start;
    while i < hist.len {
        if is_finite(hist[i]) && out.len < 24 {
            out.push(hist[i]);
        }
        i += 1;
    }
    TickerMetric { history: out, ..m }
}

fn with_caption(m: TickerMetric, caption: const u8[:]) -> TickerMetric {
    TickerMetric { caption: sbuf128(caption), ..m }
}

struct TickerInspect {
    id: u8[..64] = [],
    value: f64 = 0.0,
    emitted: bool = false,
}

struct TickerEntry {
    metric: TickerMetric = TickerMetric {},
    has_previous: bool = false,
    previous: f64 = 0.0,
    history: f64[..24] = [],
    flash: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    roll_shown: u8[..48] = [],
    roll_prev: u8[..48] = [],
    roll_val: f64 = 0.0,
    roll_has_shown: bool = false,
    roll_dir: f32 = 1.0,
    roll_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
}

struct MetricTicker {
    id_str: const u8[:] = "metric-ticker",
    label: const u8[:] = "",
    selected: i64 = -1,
    last_selected: i64 = -1,
    pinned: bool = false,
    repeated: bool = false,
    hovered: bool = false,
    visible: bool = true,
    was_focused: bool = false,
    marquee: bool = false,
    inline_deltas: bool = true,
    scroll_x: f32 = 0.0,
    last_scroll_secs: f64 = -1.0,
    panel_x: kui_ui::Slide = kui_ui::Slide {},
    panel_reveal: kui_ui::Slide = kui_ui::Slide {},
    speed_slide: kui_ui::Slide = kui_ui::Slide {},
    last_inspect: TickerInspect = TickerInspect {},
    entries: TickerEntry[..64] = [],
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

fn format_grouped_core(val: f64, decimals: i64) -> u8[>..] {
    var out: u8[>..] = [];
    let dec = max(0, min(6, decimals));
    let a = if is_finite(val) { abs(val) } else { 0.0 };
    var scale: f64 = 1.0;
    var k: i64 = 0;
    while k < dec {
        scale *= 10.0;
        k += 1;
    }
    let whole_f = floor(a);
    let rem = a - whole_f;
    var frac_i = round(rem * scale) as i64;
    let div_i = scale as i64;
    var carry: f64 = 0.0;
    if dec == 0 {
        if rem >= 0.5 { carry = 1.0; }
        frac_i = 0;
    } else if frac_i >= div_i {
        frac_i -= div_i;
        carry = 1.0;
    }
    let whole = (whole_f + carry) as i64;

    var wbuf: u8[>..] = [];
    format(wbuf, whole);
    var i: i64 = 0;
    while i < wbuf.len {
        if i > 0 && ((wbuf.len - i) % 3) == 0 { out.push(','); }
        out.push(wbuf[i]);
        i += 1;
    }
    if dec > 0 {
        out.push('.');
        var fbuf: u8[>..] = [];
        format(fbuf, frac_i);
        var zpad = dec - fbuf.len;
        while zpad > 0 {
            out.push('0');
            zpad -= 1;
        }
        out.append(fbuf);
    }
    out
}

fn format_fixed1(v: f64) -> u8[>..] {
    var out: u8[>..] = [];
    if !is_finite(v) {
        out.append("0.0");
        return out;
    }
    if v < 0.0 { out.push('-'); }
    let n = round(abs(v) * 10.0) as i64;
    format(out, n / 10, ".", n % 10);
    out
}

fn display_value(metric: TickerMetric) -> u8[>..] {
    var out: u8[>..] = [];
    out.append(metric.prefix);
    if metric.value < 0.0 { out.append("−"); }
    out.append(format_grouped_core(metric.value, metric.decimals));
    out.append(metric.suffix);
    out
}

// Exact port of Rust change_text(previous, metric) -> (arrow, amount, good)
fn change_text(has_prev: bool, previous: f64, metric: TickerMetric) -> const u8[:], u8[>..], bool {
    var amt: u8[>..] = [];
    if !has_prev || (previous == 0.0 && metric.delta == TickerDelta.Percent) {
        amt.append("—");
        return "→", amt, true;
    }
    let diff = metric.value - previous;
    let good = if metric.good == TickerGood.Up { diff >= 0.0 } else { diff <= 0.0 };
    let arrow: const u8[:] = if diff > 0.0 {
        "↑"
    } else if diff < 0.0 {
        "↓"
    } else {
        "→"
    };
    var val: f64 = 0.0;
    if metric.delta == TickerDelta.Percent {
        if previous != 0.0 {
            val = abs(diff / abs(previous) * 100.0);
        }
        amt = format_fixed1(val);
        amt.append("%");
    } else {
        val = abs(diff);
        amt = format_fixed1(val);
        if metric.suffix == "%" {
            amt.append(" pts");
        } else {
            amt.append(metric.suffix);
        }
    }
    return arrow, amt, good;
}

fn new_ticker(
    id: const u8[:],
    label: const u8[:],
    metrics: const TickerMetric[:],
    reduced: bool = false,
) -> MetricTicker {
    var mt = MetricTicker {
        id_str: id,
        label: label,
        selected: -1,
        last_selected: -1,
        pinned: false,
        repeated: false,
        hovered: false,
        visible: true,
        was_focused: false,
        marquee: false,
        inline_deltas: true,
        scroll_x: 0.0,
        last_scroll_secs: -1.0,
        panel_x: kui_ui::slide_new(0.0),
        panel_reveal: kui_ui::slide_new(0.0),
        speed_slide: kui_ui::slide_new(0.0),
        last_inspect: TickerInspect {},
        entries: [],
    };
    mt.set_metrics(metrics, reduced);
    mt
}

fn new(id: const u8[:] = "metric-ticker") -> MetricTicker {
    MetricTicker {
        id_str: id,
        label: "",
        selected: -1,
        last_selected: -1,
        pinned: false,
        repeated: false,
        hovered: false,
        visible: true,
        was_focused: false,
        marquee: false,
        inline_deltas: true,
        scroll_x: 0.0,
        last_scroll_secs: -1.0,
        panel_x: kui_ui::slide_new(0.0),
        panel_reveal: kui_ui::slide_new(0.0),
        speed_slide: kui_ui::slide_new(0.0),
        last_inspect: TickerInspect {},
        entries: [],
    }
}

fn with_marquee(mt: MetricTicker, on: bool) -> MetricTicker {
    MetricTicker { marquee: on, ..mt }
}

fn with_inline_deltas(mt: MetricTicker, enabled: bool) -> MetricTicker {
    MetricTicker { inline_deltas: enabled, ..mt }
}

fn set_visible(mt: MetricTicker&, visible: bool) {
    if mt.visible != visible {
        mt.visible = visible;
        mt.last_scroll_secs = -1.0;
    }
}

fn set_metrics(mt: MetricTicker&, metrics: const TickerMetric[:], reduced: bool = false) {
    var sel_id: u8[..64] = [];
    if mt.selected >= 0 && mt.selected < mt.entries.len {
        let sid = mt.entries[mt.selected].metric.id;
        let take = min(sid.len, 64);
        if take > 0 { sel_id.append(sid[0..take]); }
    }

    var old_entries: TickerEntry[>..] = [];
    var old_used: i64[>..] = [];
    old_entries.resize(mt.entries.len, TickerEntry {});
    var oi: i64 = 0;
    while oi < mt.entries.len {
        old_entries[oi] = mt.entries[oi];
        old_used.push(0);
        oi += 1;
    }

    var next_entries: TickerEntry[>..] = [];
    var mi: i64 = 0;
    while mi < metrics.len {
        let m = metrics[mi];
        if !is_finite(m.value) {
            mi += 1;
            continue;
        }
        // Filter finite history from host metric
        var clean_hist: f64[..24] = [];
        var hi: i64 = 0;
        while hi < m.history.len {
            if is_finite(m.history[hi]) && clean_hist.len < 24 {
                clean_hist.push(m.history[hi]);
            }
            hi += 1;
        }

        // Find matching prior entry by ID
        var found: i64 = -1;
        oi = 0;
        while oi < old_entries.len {
            if old_used[oi] == 0 && old_entries[oi].metric.id == m.id {
                found = oi;
                old_used[oi] = 1;
                break;
            }
            oi += 1;
        }

        if found >= 0 {
            var ent = old_entries[found];
            if ent.metric.value != m.value {
                ent.has_previous = true;
                ent.previous = ent.metric.value;
                ent.flash.restart(reduced);
            }
            if clean_hist.len == 0 {
                if ent.history.len == 0 || ent.history[ent.history.len - 1] != m.value {
                    if ent.history.len >= 24 {
                        var shift: i64 = 1;
                        while shift < ent.history.len {
                            ent.history[shift - 1] = ent.history[shift];
                            shift += 1;
                        }
                        ent.history[ent.history.len - 1] = m.value;
                    } else {
                        ent.history.push(m.value);
                    }
                }
            } else {
                ent.history = clean_hist;
            }
            if ent.metric.prefix != m.prefix || ent.metric.suffix != m.suffix || ent.metric.decimals != m.decimals {
                ent.roll_has_shown = false;
                ent.roll_clock.stop();
            }
            ent.metric = m;
            let idx_n = next_entries.len;
            next_entries.resize(idx_n + 1, TickerEntry {});
            next_entries[idx_n] = ent;
        } else {
            var h_init = clean_hist;
            if h_init.len == 0 {
                h_init.push(m.value);
            }
            let idx_n = next_entries.len;
            next_entries.resize(idx_n + 1, TickerEntry {});
            next_entries[idx_n] = TickerEntry {
                metric: m,
                has_previous: false,
                previous: 0.0,
                history: h_init,
                flash: kui_ui::phase_clock_new(),
                roll_shown: [],
                roll_prev: [],
                roll_val: m.value,
                roll_has_shown: false,
                roll_dir: 1.0,
                roll_clock: kui_ui::phase_clock_new(),
            };
        }
        mi += 1;
    }

    mt.entries.clear();
    var k: i64 = 0;
    while k < next_entries.len && k < 64 {
        mt.entries.push(next_entries[k]);
        k += 1;
    }

    mt.selected = -1;
    if sel_id.len > 0 {
        k = 0;
        while k < mt.entries.len {
            if mt.entries[k].metric.id == sel_id {
                mt.selected = k;
                break;
            }
            k += 1;
        }
    }
    if mt.selected < 0 {
        mt.pinned = false;
    }
}

fn select_entry(mt: MetricTicker&, idx: i64, reduced: bool) {
    if mt.selected == idx { return; }
    let was_open = mt.selected >= 0;
    mt.selected = idx;
    if idx >= 0 {
        mt.last_selected = idx;
    }
    if idx >= 0 && !was_open {
        mt.panel_reveal.reset(0.0);
        mt.panel_reveal.duration(1.0, 0.42, reduced);
    }
    if idx >= 0 && idx < mt.entries.len {
        var ins = TickerInspect { value: mt.entries[idx].metric.value, emitted: true, .. };
        let id_s = mt.entries[idx].metric.id;
        let take = min(id_s.len, 64);
        if take > 0 { ins.id.append(id_s[0..take]); }
        mt.last_inspect = ins;
    }
}

fn render_delta_chip(
    ui: kui_ui::Ui&,
    arrow: const u8[:],
    amount: const u8[:],
    good: bool,
    age: f32,
    p: kui::Paint,
) -> kui_ui::El {
    let tone = if good { p.success } else { p.danger };
    let wash: f32 = if good { 0.14 } else { 0.13 };
    let flash = age < 1.6;
    let enter = max(0.0, (0.3 - min(age, 0.3)) / 0.3);
    let offset: f32 = if arrow == "↑" {
        enter * 3.0
    } else if arrow == "↓" {
        -enter * 3.0
    } else {
        0.0
    };
    let txt_col = if flash { tone } else { p.faint.blend(tone.opacity(0.7)) };

    var inner = kui_ui::div(ui)
        .flex_row()
        .items_center()
        .gap(2.0)
        .pt(1.0)
        .pb(1.0)
        .pl(4.0)
        .pr(6.0)
        .rounded(8.0)
        .child(
            kui_ui::text_el(ui, arrow)
                .mt(offset)
                .text_size(11.0)
                .line_height(16.0)
                .font_medium()
                .text_color(txt_col)
                .whitespace_nowrap(),
        )
        .child(
            kui_ui::text_el(ui, amount)
                .text_size(11.0)
                .line_height(16.0)
                .font_medium()
                .text_color(txt_col)
                .whitespace_nowrap(),
        );
    if flash {
        inner = inner.bg(tone.opacity(wash));
    }

    var wrap = kui_ui::div(ui).relative().flex_none().child(inner);
    if flash && age < 0.45 {
        let t = age / 0.45;
        let grow = 1.0 + t * 5.0;
        let r_ring = 8.0 + t * 5.0;
        wrap = wrap.child(
            kui_ui::div(ui)
                .absolute()
                .left(-grow)
                .right(-grow)
                .top(-grow)
                .bottom(-grow)
                .rounded(r_ring)
                .border_1()
                .border_color(tone.opacity((1.0 - t) * 0.9)),
        );
        ui.request_animation_frame();
    }
    wrap
}

fn char_width_for(ch: u8, digit_w: f32, comma_w: f32, dot_w: f32, font_size: f32) -> f32 {
    if ch == ' ' { return 0.0; }
    if ch >= '0' && ch <= '9' { return digit_w; }
    if ch == ',' { return comma_w; }
    if ch == '.' { return dot_w; }
    var s: u8[1] = [ch];
    ceil(kui_ui::measure_text_width(s, font_size, kui_ui::FontFamily.Sans, kui_ui::FontWeight.SemiBold))
}

fn render_clipped_roll(
    ui: kui_ui::Ui&,
    entry: TickerEntry&,
    font_size: f32,
    line_h: f32,
    visible: bool,
    reduced: bool,
    p: kui::Paint,
) -> kui_ui::El {
    let m = entry.metric;
    let cur_core = format_grouped_core(m.value, m.decimals);
    if entry.roll_has_shown {
        if entry.roll_shown != cur_core {
            entry.roll_prev = entry.roll_shown;
            entry.roll_dir = if m.value >= entry.roll_val { 1.0 } else { -1.0 };
            entry.roll_shown.resize(0);
            let tk = min(cur_core.len, 48);
            if tk > 0 { entry.roll_shown.append(cur_core[0..tk]); }
            entry.roll_val = m.value;
            if visible && !reduced {
                entry.roll_clock.restart(false);
            }
        }
    } else {
        entry.roll_shown.resize(0);
        entry.roll_prev.resize(0);
        let tk = min(cur_core.len, 48);
        if tk > 0 {
            entry.roll_shown.append(cur_core[0..tk]);
            entry.roll_prev.append(cur_core[0..tk]);
        }
        entry.roll_val = m.value;
        entry.roll_dir = 1.0;
        entry.roll_has_shown = true;
    }

    let dur: f32 = 0.24;
    var roll_act = false;
    var elapsed: f32 = dur;
    if visible && !reduced {
        let ev, act = entry.roll_clock.time(dur, false);
        elapsed = ev;
        roll_act = act;
        if act { ui.request_animation_frame(); }
    }
    let animating = roll_act && elapsed < dur && !reduced;
    let roll_t: f32 = if animating { kui_ui::ease(kui_ui::clamp01(elapsed / dur)) } else { 1.0 };

    let digit_w = ceil(kui_ui::measure_text_width("0", font_size, kui_ui::FontFamily.Sans, kui_ui::FontWeight.SemiBold));
    let comma_w = ceil(kui_ui::measure_text_width(",", font_size, kui_ui::FontFamily.Sans, kui_ui::FontWeight.SemiBold));
    let dot_w = ceil(kui_ui::measure_text_width(".", font_size, kui_ui::FontFamily.Sans, kui_ui::FontWeight.SemiBold));

    var row = kui_ui::div(ui)
        .h(line_h)
        .overflow_hidden()
        .flex_row()
        .items_center();

    if m.prefix.len > 0 {
        row = row.child(
            kui_ui::text_el(ui, m.prefix)
                .flex_none()
                .text_size(font_size)
                .line_height(line_h)
                .font_semibold()
                .whitespace_nowrap()
                .text_color(p.ink),
        );
    }
    if m.value < 0.0 {
        row = row.child(
            kui_ui::text_el(ui, "−")
                .flex_none()
                .text_size(font_size)
                .line_height(line_h)
                .font_semibold()
                .whitespace_nowrap()
                .text_color(p.ink),
        );
    }

    let prev_len = entry.roll_prev.len;
    let next_len = cur_core.len;
    let slots = if animating { max(prev_len, next_len) } else { next_len };
    let prev_pad = slots - prev_len;
    let next_pad = slots - next_len;

    if !animating {
        row = row.child(
            kui_ui::text_el(ui, cur_core)
                .flex_none()
                .text_size(font_size)
                .line_height(line_h)
                .font_semibold()
                .whitespace_nowrap()
                .text_color(p.ink),
        );
    } else {
        var si: i64 = 0;
        while si < slots {
            let p_ch: u8 = if si < prev_pad { ' ' } else { entry.roll_prev[si - prev_pad] };
            let n_ch: u8 = if si < next_pad { ' ' } else { cur_core[si - next_pad] };
            let wp = char_width_for(p_ch, digit_w, comma_w, dot_w, font_size);
            let wn = char_width_for(n_ch, digit_w, comma_w, dot_w, font_size);

            if p_ch == n_ch {
                if n_ch != ' ' {
                    var ch_s: u8[1] = [n_ch];
                    row = row.child(
                        kui_ui::div(ui)
                            .flex_none()
                            .w(wn)
                            .h(line_h)
                            .overflow_hidden()
                            .child(
                                kui_ui::text_el(ui, ch_s)
                                    .text_size(font_size)
                                    .line_height(line_h)
                                    .font_semibold()
                                    .text_color(p.ink),
                            ),
                    );
                }
            } else {
                let cw = max(0.5, wp + (wn - wp) * roll_t);
                var slot = kui_ui::div(ui)
                    .relative()
                    .flex_none()
                    .w(cw)
                    .h(line_h)
                    .overflow_hidden();
                if p_ch != ' ' {
                    var ps: u8[1] = [p_ch];
                    slot = slot.child(
                        kui_ui::div(ui)
                            .absolute()
                            .left(0.0)
                            .top(-entry.roll_dir * line_h * roll_t)
                            .w(wp)
                            .h(line_h)
                            .opacity(kui_ui::clamp01(1.0 - roll_t * 1.15))
                            .child(
                                kui_ui::text_el(ui, ps)
                                    .text_size(font_size)
                                    .line_height(line_h)
                                    .font_semibold()
                                    .text_color(p.ink),
                            ),
                    );
                }
                if n_ch != ' ' {
                    var ns: u8[1] = [n_ch];
                    slot = slot.child(
                        kui_ui::div(ui)
                            .absolute()
                            .left(0.0)
                            .top(entry.roll_dir * line_h * (1.0 - roll_t))
                            .w(wn)
                            .h(line_h)
                            .opacity(kui_ui::clamp01(roll_t))
                            .child(
                                kui_ui::text_el(ui, ns)
                                    .text_size(font_size)
                                    .line_height(line_h)
                                    .font_semibold()
                                    .text_color(p.ink),
                            ),
                    );
                }
                row = row.child(slot);
            }
            si += 1;
        }
    }

    if m.suffix.len > 0 {
        row = row.child(
            kui_ui::text_el(ui, m.suffix)
                .flex_none()
                .text_size(font_size)
                .line_height(line_h)
                .font_medium()
                .whitespace_nowrap()
                .text_color(p.secondary),
        );
    }

    row
}

fn render_sparkline_canvas(
    ui: kui_ui::Ui&,
    values: const f64[:],
    w_px: f32,
    h_px: f32,
    reveal: f32,
    stroke_col: kgpui::Hsla,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let n = values.len;
    if n < 2 { return kui_ui::canvas_el(ui, w_px, h_px, dl.vertices); }

    var lo = values[0];
    var hi = values[0];
    var vi: i64 = 1;
    while vi < n {
        if values[vi] < lo { lo = values[vi]; }
        if values[vi] > hi { hi = values[vi]; }
        vi += 1;
    }
    let spread = max(0.00001, hi - lo);
    let dx = w_px / ((n - 1));

    var pts: kgpui::Point[>..] = [];
    vi = 0;
    while vi < n {
        let px_x = (vi) * dx;
        let px_y = h_px - (((values[vi] - lo) / spread) as f32) * h_px;
        pts.push(kgpui::Point { x: px_x, y: px_y });
        vi += 1;
    }

    let prog = ((n - 1)) * kui_ui::clamp01(reveal);
    let limit = min(n - 1, floor(prog) as i64);
    var vis: kgpui::Point[>..] = [];
    vi = 0;
    while vi <= limit {
        vis.push(pts[vi]);
        vi += 1;
    }
    if limit + 1 < n {
        let a = pts[limit];
        let b = pts[limit + 1];
        let ft = prog - (limit);
        vis.push(kgpui::Point { x: a.x + (b.x - a.x) * ft, y: a.y + (b.y - a.y) * ft });
    }

    if vis.len >= 2 {
        // Vertical gradient area fill (0.14 at curve fading smoothly to 0 at bottom; no terminal dot)
        let bands: i64 = 4;
        var bi: i64 = 0;
        while bi < bands {
            let f0 = (bi as f32) / (bands);
            let f1 = ((bi + 1) as f32) / (bands);
            let band_alpha = 0.14 * (1.0 - (f0 + f1) * 0.5);
            pb.reset();
            pb.move_to(kgpui::Point { x: vis[0].x, y: vis[0].y + (h_px - vis[0].y) * f0 });
            vi = 1;
            while vi < vis.len {
                pb.line_to(kgpui::Point { x: vis[vi].x, y: vis[vi].y + (h_px - vis[vi].y) * f0 });
                vi += 1;
            }
            vi = vis.len - 1;
            while vi >= 0 {
                pb.line_to(kgpui::Point { x: vis[vi].x, y: vis[vi].y + (h_px - vis[vi].y) * f1 });
                vi -= 1;
            }
            pb.close();
            pb.fill_into(dl, stroke_col.opacity(band_alpha));
            bi += 1;
        }

        // Crisp 1.75px stroke curve (exact Rust width)
        pb.reset();
        pb.move_to(vis[0]);
        vi = 1;
        while vi < vis.len {
            pb.line_to(vis[vi]);
            vi += 1;
        }
        pb.stroke_into(dl, 1.75, stroke_col, true);
    }

    kui_ui::canvas_el(ui, w_px, h_px, dl.vertices)
}

fn render(mt: MetricTicker&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let radius = kui::surface_radius();
    let reduced = is_reduced(ui);
    let zh = is_zh(ui);
    let base = kui_ui::eid_hash(mt.id_str);
    let strip_eid = kui_ui::eid_child(base, "metric-ticker");
    let shell_eid = kui_ui::eid_child(base, "ticker-shell");

    mt.last_inspect.emitted = false;
    let total = mt.entries.len;

    // Focus tracking (Tab restores last_selected or 0; blur clears if not pinned & not hovered)
    let focused = ui.is_focused(strip_eid);
    if focused && !mt.was_focused && mt.selected < 0 && total > 0 {
        let restore = if mt.last_selected >= 0 && mt.last_selected < total { mt.last_selected } else { 0 };
        mt.select_entry(restore, reduced);
    }
    if !focused && mt.was_focused && !mt.pinned && !mt.hovered {
        mt.select_entry(-1, reduced);
    }
    mt.was_focused = focused;

    // Click outside shell unpins (on_mouse_down_out)
    let shell_b = ui.bounds_of(shell_eid);
    if mt.pinned && shell_b.size.width > 1.0 && ui.mouse_down_outside(shell_b) {
        mt.pinned = false;
        mt.select_entry(-1, reduced);
    }

    // Keyboard navigation ONLY when strip is focused (native K key names!)
    if focused && total > 0 {
        let cur_i = if mt.selected >= 0 && mt.selected < total { mt.selected } else { 0 };
        if ui.key_pressed_named("Right") {
            mt.select_entry((cur_i + 1) % total, reduced);
        } else if ui.key_pressed_named("Left") {
            mt.select_entry((cur_i + total - 1) % total, reduced);
        } else if ui.key_pressed_named("Home") {
            mt.select_entry(0, reduced);
        } else if ui.key_pressed_named("End") {
            mt.select_entry(total - 1, reduced);
        } else if ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space") || ui.key_pressed_named(" ") {
            mt.pinned = !mt.pinned;
            if mt.pinned {
                mt.select_entry(cur_i, reduced);
            } else {
                mt.select_entry(-1, reduced);
            }
        } else if ui.key_pressed_named("Escape") {
            mt.pinned = false;
            mt.select_entry(-1, reduced);
        }
    }

    // Hover & click handling on metric cells (and marquee duplicates)
    var any_cell_hovered = false;
    var hovered_idx: i64 = -1;
    var hovered_rep = false;
    var ci: i64 = 0;
    while ci < total {
        let cell_eid = kui_ui::eid_index(kui_ui::eid_child(base, "ticker-metric"), ci);
        let dup_eid = kui_ui::eid_index(kui_ui::eid_child(base, "ticker-repeat"), ci);
        if ui.is_hovered(cell_eid) {
            any_cell_hovered = true;
            hovered_idx = ci;
            hovered_rep = false;
        } else if ui.is_hovered(dup_eid) {
            any_cell_hovered = true;
            hovered_idx = ci;
            hovered_rep = true;
        }
        if ui.was_clicked(cell_eid) {
            mt.repeated = false;
            if mt.pinned && mt.selected == ci {
                mt.pinned = false;
                mt.select_entry(-1, reduced);
            } else {
                mt.pinned = true;
                mt.select_entry(ci, reduced);
            }
        } else if ui.was_clicked(dup_eid) {
            mt.repeated = true;
            if mt.pinned && mt.selected == ci {
                mt.pinned = false;
                mt.select_entry(-1, reduced);
            } else {
                mt.pinned = true;
                mt.select_entry(ci, reduced);
            }
        }
        ci += 1;
    }

    let strip_hov = ui.is_hovered(strip_eid) || ui.is_hovered(shell_eid) || any_cell_hovered;
    mt.hovered = strip_hov;
    if any_cell_hovered && !mt.pinned && hovered_idx >= 0 {
        mt.repeated = hovered_rep;
        mt.select_entry(hovered_idx, reduced);
    }
    if !strip_hov && !mt.pinned && !focused && mt.selected >= 0 {
        mt.select_entry(-1, reduced);
    }

    // Responsive width measurement & desktop breakpoint (exact Rust formula)
    let measured = ui.bounds_of(strip_eid);
    let width: f32 = if measured.size.width > 1.0 {
        measured.size.width
    } else {
        kui_ui::clampf(ui.viewport_w - 40.0, 1.0, 520.0)
    };
    let count = max(1, total);
    let desktop = width >= 476.0 || (measured.size.width <= 1.0 && ui.viewport_w >= 520.0);
    let min_marquee_w: f32 = if mt.inline_deltas { 180.0 } else { 156.0 };
    let cell_width = max(min_marquee_w, width / (count));
    let content_width = cell_width * (total);
    let repeat = mt.marquee && desktop && !reduced && content_width > width + 1.0;
    let moving = mt.visible && repeat;

    // Marquee speed easing (32px/s, 0.5s Slide, pauses on hover/selection)
    let target_speed: f32 = if moving && !mt.hovered && mt.selected < 0 { 32.0 } else { 0.0 };
    mt.speed_slide.duration(target_speed, 0.5, reduced);
    var cur_speed: f32 = 0.0;
    if moving {
        let sp, sp_act = mt.speed_slide.value(reduced);
        cur_speed = sp;
        if sp_act { ui.request_animation_frame(); }
    } else {
        mt.speed_slide.reset(0.0);
    }
    let now = kui_ui::now_secs();
    if moving && cur_speed > 0.01 {
        if mt.last_scroll_secs >= 0.0 {
            let dt = kui_ui::clampf((now - mt.last_scroll_secs) as f32, 0.0, 0.05);
            mt.scroll_x = mt.scroll_x + dt * cur_speed;
            if mt.scroll_x >= content_width {
                mt.scroll_x = mt.scroll_x - content_width;
            }
        }
        mt.last_scroll_secs = now;
        ui.request_animation_frame();
    } else {
        mt.last_scroll_secs = now;
    }

    let col_est: f32 = if repeat {
        cell_width
    } else if desktop {
        width / (count)
    } else {
        width * 0.5
    };
    let tight_col = col_est < 122.0;
    let font_size: f32 = if tight_col { 15.5 } else { 18.0 };
    let line_h: f32 = if tight_col { 21.0 } else { 24.0 };
    let cell_px: f32 = if tight_col { 9.0 } else { 14.0 };
    let label_size: f32 = if tight_col { 11.0 } else { 12.0 };
    let label_lh: f32 = if tight_col { 14.5 } else { 16.5 };
    let last_row = if total > 0 { (total - 1) / 2 } else { 0 };

    // Build metric cells strip
    var cells_row = kui_ui::div(ui).flex_row();
    if repeat {
        cells_row = cells_row.relative().left(-mt.scroll_x).w(content_width * 2.0);
    } else {
        cells_row = cells_row.w_full();
        if !desktop { cells_row = cells_row.flex_wrap(); }
    }

    ci = 0;
    while ci < total {
        let cell_eid = kui_ui::eid_index(kui_ui::eid_child(base, "ticker-metric"), ci);
        let is_sel = mt.selected == ci;
        let arrow, amount, good = change_text(mt.entries[ci].has_previous, mt.entries[ci].previous, mt.entries[ci].metric);
        let change_str = if amount == "—" { str("—") } else { str(arrow, " ", amount) };
        var flash_age: f32 = 1.6;
        if mt.visible && mt.inline_deltas && !reduced {
            let fa, fact = mt.entries[ci].flash.time(1.6, false);
            flash_age = fa;
            if fact { ui.request_animation_frame(); }
        }
        let counter_el = render_clipped_roll(ui, mt.entries[ci], font_size, line_h, mt.visible, reduced, p);
        let m_lbl = mt.entries[ci].metric.label;
        let aria_s = str(m_lbl, " · ", display_value(mt.entries[ci].metric), " · ", change_str);
        let odd_trailing = !desktop && (total % 2) == 1 && ci + 1 == total;

        var val_row = kui_ui::div(ui)
            .min_w_0()
            .flex_row()
            .flex_wrap()
            .items_center()
            .gap_x(6.0)
            .gap_y(2.0)
            .child(counter_el);
        if mt.inline_deltas {
            val_row = val_row.child(render_delta_chip(ui, arrow, amount, good, flash_age, p));
        }

        var cell = kui_ui::div(ui)
            .id_u64(cell_eid)
            .role(kgpui::Role.Button)
            .aria_label(aria_s)
            .expanded(is_sel)
            .aria_active_descendant(is_sel)
            .tab_index(-1)
            .relative()
            .px_pad(cell_px)
            .pt(10.0)
            .pb(11.0)
            .flex_col()
            .justify_between()
            .gap(6.0)
            .overflow_hidden()
            .cursor_pointer()
            .bg(if is_sel && !mt.repeated { p.tray } else { kgpui::transparent_black() })
            .hover_bg(p.tray);

        if repeat {
            cell = cell.flex_none().w(cell_width - 8.0).m(4.0).rounded(radius);
        } else if desktop {
            cell = cell.flex_1().min_w_0();
        } else if odd_trailing {
            cell = cell.w_full().min_w_0();
        } else {
            cell = cell.w_pct(0.5).min_w_0();
        }
        if !repeat && !desktop && (ci / 2) < last_row {
            cell = cell.border_b_1().border_color(p.line);
        }
        if !repeat && !desktop && (ci % 2) == 0 && ci + 1 < total {
            cell = cell.border_r_1().border_color(p.line);
        }

        cell = cell
            .child(
                kui_ui::text_el(ui, m_lbl)
                    .min_w_0()
                    .text_size(label_size)
                    .line_height(label_lh)
                    .text_color(p.faint)
                    .truncate(),
            )
            .child(val_row);

        if (repeat || desktop) && ci + 1 < total {
            cell = cell.child(
                kui_ui::div(ui)
                    .absolute()
                    .right(0.0)
                    .top(12.0)
                    .bottom(12.0)
                    .w(1.0)
                    .bg(p.line),
            );
        }
        cells_row = cells_row.child(cell);
        ci += 1;
    }

    // Marquee duplicate cells
    if repeat {
        ci = 0;
        while ci < total {
            let dup_eid = kui_ui::eid_index(kui_ui::eid_child(base, "ticker-repeat"), ci);
            let is_sel = mt.selected == ci && mt.repeated;
            let arrow, amount, good = change_text(mt.entries[ci].has_previous, mt.entries[ci].previous, mt.entries[ci].metric);
            let m_lbl = mt.entries[ci].metric.label;
            let disp_s = display_value(mt.entries[ci].metric);

            var dup_val = kui_ui::div(ui)
                .min_w_0()
                .flex_row()
                .flex_wrap()
                .items_center()
                .gap_x(6.0)
                .gap_y(2.0)
                .child(
                    kui_ui::text_el(ui, disp_s)
                        .text_size(font_size)
                        .line_height(line_h)
                        .font_semibold()
                        .text_color(p.ink)
                        .whitespace_nowrap(),
                );
            if mt.inline_deltas {
                dup_val = dup_val.child(render_delta_chip(ui, arrow, amount, good, 1.6, p));
            }
            cells_row = cells_row.child(
                kui_ui::div(ui)
                    .id_u64(dup_eid)
                    .flex_none()
                    .relative()
                    .w(cell_width - 8.0)
                    .m(4.0)
                    .px_pad(cell_px)
                    .pt(10.0)
                    .pb(11.0)
                    .rounded(radius)
                    .flex_col()
                    .justify_between()
                    .gap(6.0)
                    .overflow_hidden()
                    .cursor_pointer()
                    .bg(if is_sel { p.tray } else { kgpui::transparent_black() })
                    .hover_bg(p.tray)
                    .child(kui_ui::text_el(ui, m_lbl).min_w_0().text_size(label_size).line_height(label_lh).text_color(p.faint).truncate())
                    .child(dup_val)
                    .child(kui_ui::div(ui).absolute().right(0.0).top(12.0).bottom(12.0).w(1.0).bg(p.line)),
            );
            ci += 1;
        }
    }

    var strip = kui_ui::div(ui)
        .id_u64(strip_eid)
        .role(kgpui::Role.Group)
        .tab_index(0)
        .aria_label(mt.label)
        .relative()
        .w_full()
        .rounded(radius)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .overflow_hidden()
        .child(cells_row);

    // 24px marquee edge gradient feathers
    if repeat {
        strip = strip
            .child(
                kui_ui::div(ui)
                    .absolute()
                    .left(0.0)
                    .top(0.0)
                    .bottom(0.0)
                    .w(24.0)
                    .bg_gradient(p.panel.opacity(0.95), p.panel.opacity(0.0), 1.5707963),
            )
            .child(
                kui_ui::div(ui)
                    .absolute()
                    .right(0.0)
                    .top(0.0)
                    .bottom(0.0)
                    .w(24.0)
                    .bg_gradient(p.panel.opacity(0.0), p.panel.opacity(0.95), 1.5707963),
            );
    }

    // Detail panel animation (panel_x + panel_reveal with animated height reveal)
    let panel_w: f32 = min(248.0, width);
    let desired_x: f32 = if mt.selected >= 0 && mt.selected < total {
        let slot_x: f32 = if repeat {
            (mt.selected) * cell_width + (if mt.repeated { content_width } else { 0.0 }) - mt.scroll_x
        } else if desktop {
            (mt.selected) * (width / (count))
        } else {
            ((mt.selected % 2)) * (width * 0.5)
        };
        kui_ui::clampf(slot_x, 0.0, max(0.0, width - panel_w))
    } else {
        0.0
    };
    mt.panel_x.duration(desired_x, 0.42, reduced);
    let px_off, px_act = mt.panel_x.value(reduced);
    let rev_raw, rev_act = mt.panel_reveal.value(reduced);
    let reveal = kui_ui::clamp01(rev_raw);
    if mt.visible && (px_act || rev_act) { ui.request_animation_frame(); }

    var shell = kui_ui::div(ui)
        .id_u64(shell_eid)
        .relative()
        .w_full()
        .flex_col()
        .gap(8.0)
        .child(strip);

    if mt.selected >= 0 && mt.selected < total {
        let ent = mt.entries[mt.selected];
        let h_len = ent.history.len;
        var lo: f64 = 0.0;
        var hi: f64 = 0.0;
        if h_len > 0 {
            lo = ent.history[0];
            hi = ent.history[0];
            var hi_i: i64 = 1;
            while hi_i < h_len {
                if ent.history[hi_i] < lo { lo = ent.history[hi_i]; }
                if ent.history[hi_i] > hi { hi = ent.history[hi_i]; }
                hi_i += 1;
            }
        }
        let cap_s = if ent.metric.caption.len > 0 {
            str(ent.metric.caption)
        } else if zh {
            str("近 ", h_len, " 次更新")
        } else {
            str("Last ", h_len, " updates")
        };
        let trend_lbl = if h_len >= 2 && ent.history[h_len - 1] < ent.history[0] {
            kui::tr(ui, "Trending down", "趋势下降")
        } else {
            kui::tr(ui, "Trending up", "趋势上升")
        };
        let low_str = str(kui::tr(ui, "Low", "最低"), " ", format_fixed1(lo));
        let high_str = str(kui::tr(ui, "High", "最高"), " ", format_fixed1(hi));
        let open_ease = kui_ui::ease(reveal);

        var detail = kui_ui::div(ui)
            .w(panel_w)
            .max_w(width)
            .px_pad(14.0)
            .py_pad(12.0)
            .gap(8.0)
            .flex_col()
            .rounded(radius)
            .bg(p.tray)
            .border_1()
            .border_color(p.line)
            .shadow_lg()
            .opacity(0.01 + 0.99 * open_ease);
        if open_ease < 1.0 {
            detail = detail.h(58.0 + 106.0 * open_ease).overflow_hidden();
        }
        detail = detail
            .child(
                kui_ui::div(ui)
                    .flex_row()
                    .items_center()
                    .justify_between()
                    .gap(8.0)
                    .child(kui_ui::text_el(ui, cap_s).text_size(12.0).line_height(17.0).text_color(p.secondary))
                    .child(kui_ui::text_el(ui, trend_lbl).text_size(12.0).line_height(17.0).text_color(p.secondary)),
            )
            .child(
                kui_ui::text_el(ui, ent.metric.label)
                    .text_size(15.0)
                    .line_height(20.0)
                    .font_semibold()
                    .text_color(p.ink),
            )
            .child(render_sparkline_canvas(ui, ent.history, max(20.0, panel_w - 28.0), 56.0, reveal, p.bright))
            .child(
                kui_ui::div(ui)
                    .flex_row()
                    .items_center()
                    .justify_between()
                    .child(kui_ui::text_el(ui, low_str).text_size(12.0).line_height(17.0).text_color(p.secondary))
                    .child(kui_ui::text_el(ui, high_str).text_size(12.0).line_height(17.0).text_color(p.secondary)),
            );

        shell = shell.child(
            kui_ui::div(ui)
                .w_full()
                .pl(kui_ui::clampf(px_off, 0.0, max(0.0, width - panel_w)))
                .flex_row()
                .child(detail),
        );
    }

    shell
}

// --- Story demo helpers (matching charts.rs Content::Ticker) ---

fn demo_metric_val(idx: i64, step: i64) -> f64 {
    let wave = sin((step) * 0.71);
    if idx == 0 { return 84210.0 + wave * 1250.0; }
    if idx == 1 { return 1284.0 + wave * 180.0; }
    if idx == 2 { return 18.4 + wave * 0.32; }
    if idx == 3 { return 182.0 + wave * 12.0; }
    0.6 + wave * 0.08
}

fn demo_metrics_for(ui: const kui_ui::Ui&, step: i64) -> TickerMetric[5] {
    var h0: f64[..24] = [];
    var h1: f64[..24] = [];
    var h2: f64[..24] = [];
    var h3: f64[..24] = [];
    var h4: f64[..24] = [];
    let start = step - 13;
    var k: i64 = 0;
    while k < 14 {
        h0.push(demo_metric_val(0, start + k));
        h1.push(demo_metric_val(1, start + k));
        h2.push(demo_metric_val(2, start + k));
        h3.push(demo_metric_val(3, start + k));
        h4.push(demo_metric_val(4, start + k));
        k += 1;
    }
    [
        metric_new("revenue", kui::tr(ui, "Monthly recurring revenue", "月度经常性收入"), demo_metric_val(0, step))
            .with_format("$", "", 0)
            .with_history(h0)
            .with_caption(kui::tr(ui, "Last 30 days", "最近 30 天")),
        metric_new("active", kui::tr(ui, "Active now", "当前活跃"), demo_metric_val(1, step))
            .with_history(h1)
            .with_caption(kui::tr(ui, "Active sessions", "活跃会话")),
        metric_new("conversion", kui::tr(ui, "Trial conversion", "试用转化率"), demo_metric_val(2, step))
            .with_format("", "%", 1)
            .with_change(TickerDelta.Absolute, TickerGood.Up)
            .with_history(h2)
            .with_caption(kui::tr(ui, "Recent trials", "近期试用")),
        metric_new("latency", kui::tr(ui, "API latency", "接口延迟"), demo_metric_val(3, step))
            .with_format("", " ms", 0)
            .with_change(TickerDelta.Absolute, TickerGood.Down)
            .with_history(h3)
            .with_caption(kui::tr(ui, "95th percentile", "第 95 百分位")),
        metric_new("error", kui::tr(ui, "Error rate", "错误率"), demo_metric_val(4, step))
            .with_format("", "%", 2)
            .with_change(TickerDelta.Absolute, TickerGood.Down)
            .with_history(h4)
            .with_caption(kui::tr(ui, "Failed requests", "失败的请求")),
    ]
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let radius = kui::surface_radius();
    let reduced = is_reduced(ui);
    let sid = kui_ui::eid_hash("demo:metric_ticker");
    let sid_t = kui_ui::eid_hash("demo:metric_ticker:time");
    let pause_eid = kui_ui::eid_hash("ticker-pause");

    var selected: i64 = -1;
    var last_selected: i64 = -1;
    var pinned = false;
    var paused = false;
    var was_focused = false;
    var step: i64 = 0;
    var last_step_secs: f64 = -1.0;
    var panel_x = kui_ui::slide_new(0.0);
    var panel_reveal = kui_ui::slide_new(0.0);
    var roll_clock = kui_ui::phase_clock_new();

    {
        let r .= ui.state_of(sid);
        if r.initialized {
            selected = (r.int_val & 15) - 1;
            pinned = ((r.int_val >> 4) & 1) != 0;
            paused = ((r.int_val >> 5) & 1) != 0;
            was_focused = ((r.int_val >> 6) & 1) != 0;
            last_selected = ((r.int_val >> 7) & 15) - 1;
            step = r.int_val >> 11;
            panel_x = r.primary_slide;
            panel_reveal = r.secondary_slide;
            roll_clock = r.clock;
        }
    }
    {
        let rt .= ui.state_of(sid_t);
        if rt.initialized {
            last_step_secs = rt.clock.start_secs;
        }
    }

    if key_activates(ui, pause_eid) {
        paused = !paused;
        if !paused {
            last_step_secs = kui_ui::now_secs();
            ui.request_animation_frame();
        }
    }

    let now = kui_ui::now_secs();
    if last_step_secs < 0.0 { last_step_secs = now; }
    var ticked = false;
    if !paused && !reduced {
        if now - last_step_secs >= 1.5 {
            step += 1;
            last_step_secs = now;
            roll_clock.restart(false);
            ticked = true;
        }
        ui.request_animation_frame();
    }

    let prev_metrics = demo_metrics_for(ui, if step > 0 { step - 1 } else { 0 });
    let cur_metrics = demo_metrics_for(ui, step);
    var mt = new_ticker("metric-ticker", kui::tr(ui, "Product health", "产品概况"), prev_metrics, reduced)
        .with_inline_deltas(false);
    mt.set_metrics(cur_metrics, reduced);
    mt.selected = selected;
    mt.last_selected = last_selected;
    mt.pinned = pinned;
    mt.was_focused = was_focused;
    mt.panel_x = panel_x;
    mt.panel_reveal = panel_reveal;

    // Restore roll clock across demo frames when ticking
    var ei: i64 = 0;
    while ei < mt.entries.len {
        let pm = prev_metrics[ei];
        let prev_core = format_grouped_core(pm.value, pm.decimals);
        mt.entries[ei].roll_prev.resize(0);
        let tk = min(prev_core.len, 48);
        if tk > 0 { mt.entries[ei].roll_prev.append(prev_core[0..tk]); }
        mt.entries[ei].roll_val = pm.value;
        mt.entries[ei].roll_dir = if cur_metrics[ei].value >= pm.value { 1.0 } else { -1.0 };
        mt.entries[ei].roll_clock = roll_clock;
        if !ticked {
            let cur_core = format_grouped_core(cur_metrics[ei].value, cur_metrics[ei].decimals);
            mt.entries[ei].roll_shown.resize(0);
            let tk2 = min(cur_core.len, 48);
            if tk2 > 0 { mt.entries[ei].roll_shown.append(cur_core[0..tk2]); }
            mt.entries[ei].roll_has_shown = true;
        }
        ei += 1;
    }

    let ticker_el = mt.render(ui);

    {
        let r .= ui.state_of(sid);
        r.initialized = true;
        r.int_val = ((mt.selected + 1) & 15)
            | (if mt.pinned { 1 << 4 } else { 0 })
            | (if paused { 1 << 5 } else { 0 })
            | (if mt.was_focused { 1 << 6 } else { 0 })
            | (((mt.last_selected + 1) & 15) << 7)
            | (step << 11);
        r.primary_slide = mt.panel_x;
        r.secondary_slide = mt.panel_reveal;
        r.clock = roll_clock;
    }
    {
        let rt .= ui.state_of(sid_t);
        rt.initialized = true;
        rt.clock.start_secs = last_step_secs;
    }

    // Story wrapper header ("Product health" + Pause/Resume) with max_w(520.0) matching charts.rs
    let pause_lbl = if paused {
        kui::tr(ui, "Resume stream", "继续数据")
    } else {
        kui::tr(ui, "Pause stream", "暂停数据")
    };
    let header = kui_ui::div(ui)
        .w_full()
        .max_w(520.0)
        .flex_row()
        .items_center()
        .justify_between()
        .gap(12.0)
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "Product health", "产品概况"))
                .text_size(14.0)
                .font_medium()
                .text_color(p.ink),
        )
        .child(
            kui_ui::div(ui)
                .id_u64(pause_eid)
                .role(kgpui::Role.Button)
                .aria_label(pause_lbl)
                .tab_index(0)
                .flex_none()
                .h(34.0)
                .px_pad(12.0)
                .rounded(radius)
                .bg(p.panel)
                .hover_bg(p.hover)
                .border_1()
                .border_color(p.line)
                .flex_row()
                .items_center()
                .gap(6.0)
                .cursor_pointer()
                .child(kui::glyph_icon(
                    ui,
                    if paused { kui::Glyph.Play } else { kui::Glyph.Pause },
                    13.0,
                    p.secondary,
                ))
                .child(
                    kui_ui::text_el(ui, pause_lbl)
                        .text_size(13.0)
                        .font_medium()
                        .whitespace_nowrap()
                        .text_color(p.ink),
                ),
        );

    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .gap(12.0)
        .child(header)
        .child(
            kui_ui::div(ui)
                .w_full()
                .max_w(520.0)
                .child(ticker_el),
        )
}
