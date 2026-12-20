// MetricCard — Animated headline, rolling tabular figure, directional change indicator,
// comparison period, and 7D / 30D / 90D interactive range bar.
// Source-to-source pure-K port of KUI registry/src/components/metric_card.rs
// and apps/story/src/family_story/insights.rs.

namespace kui_metric_card;

import std;
import math;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.init;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.presentation;

struct ChangingEntry {
    text: u8[..128] = [],
    opacity: f32 = 1.0,
    offset: f32 = 0.0,
}

struct ChangingText {
    current: u8[..128] = [],
    previous: ChangingEntry[..6] = [],
    clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    direction: f32 = 1.0,
}

fn ct_new(value: const u8[:]) -> ChangingText {
    var cur: u8[..128] = [];
    let n = min(value.len, 128);
    if n > 0 { cur.append(value[0..n]); }
    ChangingText {
        current: cur,
        previous: [],
        clock: kui_ui::phase_clock_new(),
        direction: 1.0,
    }
}

fn ct_set(ct: ChangingText&, target: const u8[:], direction: f32, rm: bool) {
    let n = min(target.len, 128);
    if ct.current == target[0..n] { return; }
    let age = ct.clock.age(rm);
    let enter = kui_ui::ease(age / 0.24);
    let exit = kui_ui::standard_ease(age / 0.16);
    var kept: ChangingEntry[..6] = [];
    var idx: i64 = 0;
    while idx < ct.previous.len {
        var entry = ct.previous[idx];
        entry.opacity = entry.opacity * (1.0 - exit);
        entry.offset = entry.offset - 0.3 * ct.direction * exit;
        if entry.opacity > 0.01 && kept.len < 5 {
            kept.push(entry);
        }
        idx += 1;
    }
    if !rm && enter > 0.01 && kept.len < 6 {
        var old_entry = ChangingEntry {
            text: [],
            opacity: enter,
            offset: 0.3 * ct.direction * (1.0 - enter),
        };
        old_entry.text.append(ct.current);
        kept.push(old_entry);
    }
    ct.previous = kept;
    ct.current.resize(0);
    if n > 0 { ct.current.append(target[0..n]); }
    ct.direction = if direction < 0.0 { -1.0 } else { 1.0 };
    ct.clock.restart(rm);
}

fn ct_render(ct: ChangingText&, ui: kui_ui::Ui&, em: f32, col: kgpui::Hsla, nowrap: bool, rm: bool) -> kui_ui::El {
    let age, active = ct.clock.time(0.24, rm);
    if active { ui.request_animation_frame(); }
    let enter = kui_ui::ease(age / 0.24);
    let exit = kui_ui::standard_ease(age / 0.16);

    var cur_el = kui_ui::text_el(ui, ct.current).text_size(em).text_color(col);
    if nowrap { cur_el = cur_el.whitespace_nowrap(); }

    var body = kui_ui::div(ui)
        .relative()
        .child(
            kui_ui::div(ui)
                .relative()
                .top(em * 0.3 * ct.direction * (1.0 - enter))
                .opacity(enter)
                .child(cur_el)
        );
    if exit < 1.0 && ct.previous.len > 0 {
        var idx: i64 = 0;
        while idx < ct.previous.len {
            let prev = ct.previous[idx];
            var prev_el = kui_ui::text_el(ui, prev.text).text_size(em).text_color(col);
            if nowrap { prev_el = prev_el.whitespace_nowrap(); }
            body = body.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(0.0)
                    .top(em * (prev.offset - 0.3 * ct.direction * exit))
                    .opacity(prev.opacity * (1.0 - exit))
                    .child(prev_el)
            );
            idx += 1;
        }
    }
    body
}

fn format_delta(d: f32) -> u8[>..] {
    var out: u8[>..] = [];
    if d >= 0.0 { out.push('+'); } else { out.push('-'); }
    let d10 = round(abs(d) * 10.0) as i64;
    format(out, d10 / 10, ".", d10 % 10, "%");
    out
}

// Reusable MetricCard component matching Rust `registry/src/components/metric_card.rs`.
struct MetricCard {
    id_str: const u8[:] = "metric_card-article",
    label: u8[..128] = [],
    value: kui::RollingNumber = kui::RollingNumber {},
    change: ChangingText = ChangingText {},
    delta: f32 = 0.0,
    comparison: ChangingText = ChangingText {},
}

fn metric_card_new(
    label: const u8[:],
    value: f32,
    delta: f32,
    comparison: const u8[:],
    id_str: const u8[:] = "metric_card-article",
) -> MetricCard {
    var lbl: u8[..128] = [];
    let n = min(label.len, 128);
    if n > 0 { lbl.append(label[0..n]); }
    let dstr = format_delta(delta);
    MetricCard {
        id_str: id_str,
        label: lbl,
        value: kui::rolling_number_new(value, true),
        change: ct_new(dstr),
        delta: delta,
        comparison: ct_new(comparison),
    }
}

fn update_metric(mc: MetricCard&, value: f32, delta: f32, comparison: const u8[:], rm: bool = false) {
    mc.value.update(value, rm);
    let dir: f32 = if delta < mc.delta { -1.0 } else { 1.0 };
    let dstr = format_delta(delta);
    mc.change.ct_set(dstr, dir, rm);
    mc.delta = delta;
    mc.comparison.ct_set(comparison, dir, rm);
}

fn render_card(mc: MetricCard&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let radius = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let delta_color = if mc.delta >= 0.0 { p.success } else { p.danger };
    let card_w = min(300.0, max(1.0, ui.viewport_w - 24.0));

    kui_ui::div(ui)
        .id(mc.id_str)
        .role(kgpui::Role.Article)
        .aria_label(mc.label)
        .w(card_w)
        .max_w(300.0)
        .p(20.0)
        .gap(12.0)
        .flex_col()
        .rounded(radius)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .justify_between()
                .gap(8.0)
                .child(
                    kui_ui::text_el(ui, mc.label)
                        .text_size(15.0)
                        .line_height(20.0)
                        .font_semibold()
                        .text_color(p.ink)
                        .flex_1()
                        .min_w_0(),
                )
                .child(
                    kui_ui::div(ui)
                        .flex_none()
                        .px_pad(8.0)
                        .rounded(radius)
                        .bg(delta_color.opacity(0.10))
                        .child(mc.change.ct_render(ui, 12.0, delta_color, true, rm)),
                ),
        )
        .child(
            mc.value.render(ui, 38.0, p.ink)
                .font_semibold(),
        )
        .child(
            mc.comparison.ct_render(ui, 12.0, p.secondary, false, rm),
        )
}

// Legacy/demo State wrapper kept compatible with any direct callers.
struct State {
    id_str: const u8[:],
    period: i64 = 0,          // 0 = 7D, 1 = 30D, 2 = 90D
    prev_period: i64 = 0,
    has_switched: bool = false,
    card: MetricCard = MetricCard {},
    card_init: bool = false,
}

fn new(id: const u8[:] = "metric-card") -> State {
    State {
        id_str: id,
        period: 0,
        prev_period: 0,
        has_switched: false,
        card: MetricCard {},
        card_init: false,
    }
}

fn metric_value_for(idx: i64) -> f32 {
    if idx == 1 { return 8273.0; }
    if idx == 2 { return 21647.0; }
    2486.0
}

fn metric_delta_for(idx: i64) -> f32 {
    if idx == 1 { return 9.2; }
    if idx == 2 { return -2.6; }
    18.4
}

fn comparison_label(ui: const kui_ui::Ui&, idx: i64, switched: bool) -> u8[>..] {
    if !switched && idx == 0 {
        return str(kui::tr(ui, "Compared with the last 7 days", "与前 7 天比较"));
    }
    let days: i64 = if idx == 1 { 30 } else if idx == 2 { 90 } else { 7 };
    str(kui::tr(ui, "Previous", "此前"), " ", days, " ", kui::tr(ui, "days", "天"))
}

fn render(st: State&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let radius = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash(st.id_str);
    let periods: const u8[:][3] = ["7D", "30D", "90D"];
    let heading = kui::tr(ui, "Weekly active users", "每周活跃用户");

    if !st.card_init {
        let comp0 = comparison_label(ui, st.period, st.has_switched);
        st.card = metric_card_new(
            heading,
            metric_value_for(st.period),
            metric_delta_for(st.period),
            comp0,
            "metric_card-article",
        );
        st.card_init = true;
    } else if st.card.label != heading {
        st.card.label.resize(0);
        st.card.label.append(heading);
        let comp_cur = comparison_label(ui, st.period, st.has_switched);
        st.card.comparison.current.resize(0);
        st.card.comparison.current.append(comp_cur);
    }

    var next_period = st.period;
    for i in 0..3 {
        let opt_eid = kui_ui::eid_index(kui_ui::eid_child(base, "demo-option"), i);
        if ui.was_clicked(opt_eid) {
            next_period = i;
        }
        if ui.is_focused(opt_eid) {
            if ui.key_pressed_named("Right") {
                next_period = (i + 1) % 3;
                ui.set_focus(kui_ui::eid_index(kui_ui::eid_child(base, "demo-option"), next_period), true);
            } else if ui.key_pressed_named("Left") {
                next_period = (i + 2) % 3;
                ui.set_focus(kui_ui::eid_index(kui_ui::eid_child(base, "demo-option"), next_period), true);
            }
        }
    }

    if next_period != st.period {
        st.prev_period = st.period;
        st.period = next_period;
        st.has_switched = true;
        let comp = comparison_label(ui, next_period, true);
        st.card.update_metric(metric_value_for(next_period), metric_delta_for(next_period), comp, rm);
        ui.request_animation_frame();
    }

    let card = st.card.render_card(ui);

    // 7D / 30D / 90D range bar below the card (exact insights.rs:264-321 toolbar)
    var toolbar = kui_ui::div(ui)
        .id_u64(kui_ui::eid_child(base, "range-toolbar"))
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_center()
        .gap(4.0)
        .p(3.0)
        .rounded(radius)
        .bg(p.tray);

    for i in 0..3 {
        let opt_eid = kui_ui::eid_index(kui_ui::eid_child(base, "demo-option"), i);
        let active = st.period == i;
        var btn = kui_ui::div(ui)
            .id_u64(opt_eid)
            .role(kgpui::Role.Button)
            .aria_label(periods[i])
            .selected(active)
            .tab_index(0)
            .flex_none()
            .h(34.0)
            .px_pad(12.0)
            .rounded(radius)
            .bg(if active { p.panel } else { kgpui::transparent_black() })
            .hover_bg(p.hover)
            .flex_row()
            .items_center()
            .justify_center()
            .cursor_pointer()
            .focus_ring(p.focus)
            .child(
                kui_ui::text_el(ui, periods[i])
                    .text_size(13.0)
                    .line_height(19.6)
                    .font_medium()
                    .whitespace_nowrap()
                    .text_color(p.ink),
            );
        if ui.control_pressed(opt_eid) {
            btn = btn.opacity(0.74);
        }
        toolbar = toolbar.child(btn);
    }

    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .gap(12.0)
        .child(card)
        .child(toolbar)
}

var g_demo_state: State = State { id_str: "metric-card", .. };
var g_demo_owner: i64 = -1;

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let sid = kui_ui::eid_hash("demo:metric_card");
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    var need_reset = false;
    {
        let r .= ui.state_of(sid);
        if !r.initialized || g_demo_owner != ui.kg_session_id {
            r.initialized = true;
            r.bool_val = zh;
            need_reset = true;
        } else if r.bool_val != zh {
            r.bool_val = zh;
        }
    }
    if need_reset {
        g_demo_state = new("metric-card");
        g_demo_owner = ui.kg_session_id;
    }
    g_demo_state.render(ui)
}
