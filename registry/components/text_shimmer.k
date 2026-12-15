// TextShimmer — An activity label with a restrained moving highlight.
// Source-to-source pure-K port of KUI registry/src/components/text_shimmer.rs
// and apps/story/src/extra_story/media.rs.

namespace kui_text_shimmer;

import std;
import math;
import kgpui;
import engine.color;
import engine.motion;
import engine.style;
import engine.text;
import engine.state;
import engine.element;
import foundation.init;
import foundation.theme;
import primitives.control;
import primitives.family;

let FONT_PX: f32 = 16.0;
let BAND_EM: f32 = 2.2;

fn is_finite_f32(v: f32) -> bool {
    v == v && abs(v) < 1e30
}

fn animate(active: bool, visible: bool, in_view: bool, window_visible: bool, reduced: bool) -> bool {
    active && visible && in_view && window_visible && !reduced
}

// Source falloff stops, in units of the 2.2em band.
fn falloff(offset: f32) -> f32 {
    let sx: f32[7] = [-1.0, -0.5, -0.2, 0.0, 0.2, 0.5, 1.0];
    let sy: f32[7] = [0.0, 0.5, 0.9, 1.0, 0.9, 0.5, 0.0];
    if offset <= sx[0] || offset >= sx[6] {
        return 0.0;
    }
    var i: i64 = 0;
    while i < 6 {
        let start = sx[i];
        let end = sx[i + 1];
        if offset >= start && offset <= end {
            let span = max(0.0001, end - start);
            return sy[i] + (sy[i + 1] - sy[i]) * (offset - start) / span;
        }
        i += 1;
    }
    0.0
}

// Linear sweep after a 0.12s hold, then a pause of `0.32 * duration` parked at the left.
fn sweep_t(age: f32, duration: f32) -> f32 {
    let dur = max(0.1, duration);
    let time = age - 0.12;
    if time <= 0.0 { return 0.0; }
    let cycle = dur * 1.32;
    let local = time % cycle;
    if local < dur {
        local / dur
    } else {
        0.0
    }
}

fn glide_duration(duration: f32, t: f32) -> f32 {
    min(0.42, duration * max(0.0, 1.0 - t) * 0.5)
}

fn buf_eq(a: const u8[:], b: const u8[:]) -> bool {
    if a.len != b.len { return false; }
    var i: i64 = 0;
    while i < a.len {
        if a[i] != b[i] { return false; }
        i += 1;
    }
    true
}

struct TextShimmer {
    id_str: const u8[:] = "text-shimmer",
    font_size: f32 = 16.0,
    text: u8[..512] = [],
    previous: u8[..512] = [],
    exit_at: f64 = -1.0,
    label_at: f64 = -1.0,
    active: bool = true,
    visible: bool = true,
    in_view: bool = true,
    window_visible: bool = true,
    reduced: bool = false,
    duration_secs: f32 = 1.8,
    elapsed_secs: f64 = 0.0,
    since_secs: f64 = -1.0,
    width: kui_ui::Slide = kui_ui::Slide {},
    sized: bool = false,
    idle_at: f64 = -1.0,
    resume_at: f64 = -1.0,
    settle_from: f32 = 0.0,
    settle_seconds: f32 = 0.36,
    glide_from: f32 = 0.0,
    glide_seconds: f32 = 0.0,
}

fn new(text: const u8[:], id: const u8[:] = "text-shimmer", duration_secs: f32 = 1.8, font_size: f32 = 16.0) -> TextShimmer {
    var st = TextShimmer {
        id_str: id,
        font_size: if is_finite_f32(font_size) && font_size > 0.0 { font_size } else { FONT_PX },
        active: true,
        visible: true,
        in_view: true,
        window_visible: true,
        reduced: false,
        duration_secs: max(0.1, duration_secs),
        elapsed_secs: 0.0,
        since_secs: kui_ui::now_secs(),
        width: kui_ui::slide_new(0.0),
        sized: false,
        idle_at: -1.0,
        resume_at: -1.0,
        settle_from: 0.0,
        settle_seconds: 0.36,
        glide_from: 0.0,
        glide_seconds: 0.0,
        ..
    };
    let n = min(512, text.len);
    if n > 0 { st.text.append(text[0..n]); }
    st
}

fn with_duration(st: TextShimmer&, secs: f32) {
    if is_finite_f32(secs) {
        st.duration_secs = max(0.1, secs);
    }
}

fn with_font_size(st: TextShimmer&, size: f32) {
    if is_finite_f32(size) && size > 0.0 {
        st.font_size = size;
    }
}

fn with_active(st: TextShimmer&, active: bool) {
    st.active = active;
    if !active {
        st.since_secs = -1.0;
    } else if st.since_secs < 0.0 {
        st.since_secs = kui_ui::now_secs();
    }
}

fn update_clock(st: TextShimmer&, now: f64) {
    if st.since_secs >= 0.0 {
        let dt = now - st.since_secs;
        if dt > 0.0 { st.elapsed_secs += dt; }
        st.since_secs = -1.0;
    }
    if animate(st.active, st.visible, st.in_view, st.window_visible, st.reduced) {
        st.since_secs = now;
    }
}

fn age_secs(st: const TextShimmer&, now: f64) -> f32 {
    var extra: f64 = 0.0;
    if st.since_secs >= 0.0 && now > st.since_secs {
        extra = now - st.since_secs;
    }
    (st.elapsed_secs + extra) as f32
}

fn displayed_settle(st: const TextShimmer&, now: f64) -> f32 {
    if st.idle_at >= 0.0 {
        let dt = max(0.0, (now - st.idle_at) as f32);
        let u = kui_ui::standard_ease(kui_ui::clamp01(dt / max(0.001, st.settle_seconds)));
        return st.settle_from + (1.0 - st.settle_from) * u;
    }
    if st.resume_at >= 0.0 {
        let dt = max(0.0, (now - st.resume_at) as f32);
        let u = kui_ui::standard_ease(kui_ui::clamp01(dt / 0.24));
        return st.settle_from * (1.0 - u);
    }
    if st.active { 0.0 } else { 1.0 }
}

fn set_active(st: TextShimmer&, active: bool, reduced: bool) {
    if st.active == active { return; }
    let now = kui_ui::now_secs();
    let settle_now = st.displayed_settle(now);
    let t_now = sweep_t(st.age_secs(now), st.duration_secs);
    st.active = active;
    st.reduced = reduced;
    st.update_clock(now);
    st.settle_from = settle_now;
    if active {
        st.resume_at = now;
        st.idle_at = -1.0;
        st.glide_seconds = 0.0;
    } else {
        st.glide_from = if reduced { 0.0 } else { t_now };
        if reduced || !(t_now > 0.0 && t_now < 1.0) {
            st.glide_seconds = 0.0;
        } else {
            st.glide_seconds = glide_duration(st.duration_secs, t_now);
        }
        st.settle_seconds = if reduced { 0.12 } else { 0.36 };
        st.idle_at = now;
        st.resume_at = -1.0;
    }
}

fn set_visible(st: TextShimmer&, visible: bool) {
    if st.visible != visible {
        st.visible = visible;
        st.update_clock(kui_ui::now_secs());
    }
}

fn set_text(st: TextShimmer&, next_text: const u8[:]) {
    let n = min(512, next_text.len);
    if buf_eq(st.text, next_text[0..n]) { return; }
    st.previous.resize(0);
    if st.text.len > 0 { st.previous.append(st.text); }
    let now = kui_ui::now_secs();
    st.exit_at = now;
    st.text.resize(0);
    if n > 0 { st.text.append(next_text[0..n]); }
    st.label_at = now;
}

fn render(st: TextShimmer&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let reduced = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();
    let eid = kui_ui::eid_hash(st.id_str);

    // Viewport intersection check with 64px margin (matching text_shimmer.rs:333-348).
    let b = ui.bounds_of(eid);
    if b.size.width > 0.0 || b.size.height > 0.0 {
        let margin: f32 = 64.0;
        let vis = b.origin.x < ui.viewport_w + margin
            && b.origin.y < ui.viewport_h + margin
            && (b.origin.x + b.size.width) > -margin
            && (b.origin.y + b.size.height) > -margin;
        if st.in_view != vis {
            st.in_view = vis;
            st.update_clock(now);
        }
    }

    if st.reduced != reduced {
        st.reduced = reduced;
        st.update_clock(now);
    }

    let running = animate(st.active, st.visible, st.in_view, st.window_visible, reduced);
    let age = st.age_secs(now);
    let settle = st.displayed_settle(now);

    var t: f32 = 0.0;
    if reduced {
        t = 0.0;
    } else if st.idle_at >= 0.0 {
        let idle = max(0.0, (now - st.idle_at) as f32);
        if st.glide_seconds > 0.0 {
            let u = kui_ui::ease(kui_ui::clamp01(idle / st.glide_seconds));
            t = st.glide_from + (1.0 - st.glide_from) * u;
        } else {
            t = st.glide_from;
        }
    } else if st.active {
        t = sweep_t(age, st.duration_secs);
    }

    // Label swap rise/fade animations.
    var label_rise: f32 = 1.0;
    var label_fade: f32 = 1.0;
    var label_anim = false;
    if st.label_at >= 0.0 {
        let lage = max(0.0, (now - st.label_at) as f32);
        let ldur: f32 = if reduced { 0.12 } else { 0.24 };
        if reduced {
            label_rise = 1.0;
            label_fade = kui_ui::standard_ease(kui_ui::clamp01(lage / 0.12));
        } else {
            let u = kui_ui::ease(kui_ui::clamp01(lage / 0.24));
            label_rise = u;
            label_fade = u;
        }
        if lage < ldur { label_anim = true; }
    }

    var exit_active = false;
    var exit_leave: f32 = 1.0;
    if st.exit_at >= 0.0 && st.previous.len > 0 {
        let eage = max(0.0, (now - st.exit_at) as f32);
        if eage < 0.16 && !reduced {
            exit_active = true;
            exit_leave = kui_ui::standard_ease(kui_ui::clamp01(eage / 0.16));
        }
    }

    let settling = (st.idle_at >= 0.0 && ((now - st.idle_at) as f32) < max(st.settle_seconds, st.glide_seconds))
        || (st.resume_at >= 0.0 && ((now - st.resume_at) as f32) < 0.24)
        || label_anim
        || exit_active;

    let target_w = kui_ui::measure_text_width(st.text, st.font_size, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Regular);
    if !st.sized || reduced {
        st.width.reset(target_w);
        st.sized = true;
    } else if abs(st.width.to - target_w) > 0.5 {
        st.width.duration(target_w, 0.42, reduced);
    }
    let w_val, w_act = st.width.value(reduced);
    let width = max(w_val, target_w);

    if running || settling || w_act {
        ui.request_animation_frame();
    }

    let band = BAND_EM * st.font_size;
    let peak = t * target_w + (2.0 * t - 1.0) * band;
    let base_col = p.faint.blend(p.ink.opacity(0.12));
    let rest_col = base_col.blend(p.ink.opacity(settle));
    let line_h = st.font_size * 1.4;

    var inner = kui_ui::div(ui)
        .flex_row()
        .items_center()
        .flex_none();

    var pos: i64 = 0;
    var cur_x: f32 = 0.0;
    while pos < st.text.len {
        var nxt = kgpui::next_grapheme(st.text, pos);
        if nxt <= pos { nxt = pos + 1; }
        let g_slice = st.text[pos..nxt];
        let cw = kui_ui::measure_text_width(g_slice, st.font_size, kui_ui::FontFamily.Sans, kui_ui::FontWeight.Regular);
        let mid_x = cur_x + cw * 0.5;
        let offset = (mid_x - peak) / max(1.0, band);
        let strength = falloff(offset);
        let col = rest_col.blend(p.ink.opacity(strength));
        if g_slice.len == 1 && g_slice[0] == ' ' {
            inner = inner.child(kui_ui::div(ui).w(cw).h(1.0).flex_none());
        } else {
            inner = inner.child(
                kui_ui::text_el(ui, g_slice)
                    .text_size(st.font_size)
                    .line_height(line_h)
                    .text_color(col)
                    .whitespace_nowrap()
            );
        }
        cur_x += cw;
        pos = nxt;
    }

    var row = kui_ui::div(ui)
        .id_u64(eid)
        .role(kgpui::Role.Label)
        .aria_label(st.text)
        .w(width)
        .relative()
        .top(0.3 * st.font_size * (1.0 - label_rise))
        .opacity(label_fade)
        .flex_none()
        .child(inner);

    if exit_active {
        row = row.child(
            kui_ui::div(ui)
                .absolute()
                .top(-0.24 * st.font_size * exit_leave)
                .left(0.0)
                .opacity(1.0 - exit_leave)
                .child(
                    kui_ui::text_el(ui, st.previous)
                        .text_size(st.font_size)
                        .line_height(line_h)
                        .text_color(p.secondary)
                        .whitespace_nowrap()
                )
        );
    }
    row
}

var g_primary: TextShimmer = TextShimmer {};
var g_secondary: TextShimmer = TextShimmer {};
var g_shimmer_session: i64 = -1;

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let radius = kui::surface_radius();
    let reduced = kui::disabled_motion() || ui.reduced_motion;
    let sid = kui_ui::eid_hash("demo:text-shimmer");
    let toggle_id = kui_ui::eid_hash("shimmer-toggle");

    let primary_txt = kui::tr(ui, "Generating summary", "正在生成摘要");
    let secondary_txt = kui::tr(ui, "Syncing 24 files", "正在同步 24 个文件");
    let fresh = ui.begin_demo("demo:text-shimmer:session", false) || g_shimmer_session != ui.kg_session_id;

    if fresh {
        g_primary = new(primary_txt, "text-shimmer-primary", 1.8, 14.0);
        g_secondary = new(secondary_txt, "text-shimmer-secondary", 2.2, 13.5);
        g_shimmer_session = ui.kg_session_id;
    } else {
        g_primary.set_text(primary_txt);
        g_secondary.set_text(secondary_txt);
    }

    var is_active = true;
    {
        let r .= ui.state_of(sid);
        if r.initialized {
            is_active = !r.bool_val;
        }
    }

    if ui.was_clicked(toggle_id) {
        is_active = !is_active;
        g_primary.set_active(is_active, reduced);
        g_secondary.set_active(is_active, reduced);
    }

    let primary_el = g_primary.render(ui);
    let secondary_el = g_secondary.render(ui);

    {
        let r .= ui.state_of(sid);
        r.initialized = true;
        r.bool_val = !is_active;
    }

    let toggle_label = if is_active {
        kui::tr(ui, "Pause", "暂停")
    } else {
        kui::tr(ui, "Resume", "继续")
    };

    let toggle_btn = kui::face(ui, "shimmer-toggle", toggle_label, 28.0, radius, kui::Tone.Surface)
        .px_pad(10.0)
        .border_1()
        .border_color(p.line)
        .child(
            kui_ui::text_el(ui, toggle_label)
                .text_size(12.0)
                .font_medium()
                .text_color(p.ink)
                .whitespace_nowrap()
        );

    let header = kui_ui::div(ui)
        .w_full()
        .px_pad(18.0)
        .py_pad(12.0)
        .border_b_1()
        .border_color(p.line)
        .bg(p.panel.blend(p.stage.opacity(0.3)))
        .flex_row()
        .items_center()
        .justify_between()
        .gap(10.0)
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "Workspace tasks", "工作区任务"))
                .text_size(13.0)
                .font_medium()
                .text_color(p.ink)
                .whitespace_nowrap()
        )
        .child(toggle_btn);

    let row1 = kui_ui::div(ui)
        .w_full()
        .px_pad(18.0)
        .py_pad(15.0)
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(10.0)
        .child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(10.0)
                .child(kui_ui::div(ui).size(7.0).flex_none().rounded_full().bg(if is_active { p.success } else { p.faint }))
                .child(primary_el)
        )
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "Q3 planning notes · 18 pages", "Q3 规划笔记 · 18 页"))
                .text_size(12.5)
                .text_color(p.faint)
                .whitespace_nowrap()
        );

    let row2 = kui_ui::div(ui)
        .w_full()
        .px_pad(18.0)
        .py_pad(14.0)
        .border_t_1()
        .border_color(p.line)
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(10.0)
        .child(
            kui_ui::div(ui)
                .flex_row()
                .items_center()
                .gap(10.0)
                .child(kui_ui::div(ui).size(7.0).flex_none().rounded_full().bg(p.ink.opacity(0.35)))
                .child(secondary_el)
        )
        .child(
            kui_ui::text_el(ui, kui::tr(ui, "Brand assets", "品牌素材"))
                .text_size(12.5)
                .text_color(p.faint)
                .whitespace_nowrap()
        );

    let card = kui_ui::div(ui)
        .w_full()
        .max_w(480.0)
        .rounded(radius)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .overflow_hidden()
        .flex_col()
        .child(header)
        .child(row1)
        .child(row2);

    kui_ui::div(ui)
        .w_full()
        .min_h(520.0)
        .p(20.0)
        .bg(p.stage)
        .flex_col()
        .items_center()
        .justify_center()
        .child(card)
}
