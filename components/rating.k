// Rating — A roving radio rating with half steps, Lucide rounded stars, physical Pop wave, Oklab ColorFade, pointer scrubbing, and real Textarea follow-up.
// Source-to-source pure-K port of KUI registry/src/components/rating.rs & extra_story/selection_demos.rs.

namespace kui_rating;

import std;
import math;
import dictionary;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.draw;
import engine.path;
import engine.style;
import engine.state;
import engine.element;
import engine.text;
import foundation.tokens;
import foundation.theme;
import foundation.init;
import primitives.sizing;
import primitives.control;
import primitives.color_motion;
import primitives.family;
import primitives.editor;

struct RatingChanged {
    value: f32,
}

struct Rating {
    id_str: const u8[:],
    label_str: const u8[:],
    description_str: const u8[:] = "",
    empty_label_str: const u8[:] = "",
    name_str: const u8[:] = "",
    max_stars: i64 = 5,
    val: f32 = 0.0,
    half: bool = false,
    allow_clear: bool = true,
    show_value: bool = true,
    read_only: bool = false,
    is_disabled: bool = false,
    controlled: bool = false,
    sz: kui::Size = kui::Size.Md,
    last_emitted: f32 = 0.0,
    has_emitted: bool = false,
}

struct StarPop {
    spring: kui_ui::Slide = kui_ui::Slide {},
    armed: bool = false,
    at_secs: f64 = 0.0,
}

struct StarAnimSlot {
    fill: kui_ui::Slide = kui_ui::Slide {},
    kept: kui_ui::Slide = kui_ui::Slide {},
    lift: kui_ui::Slide = kui_ui::Slide {},
    pop: StarPop = StarPop {},
    ink_fill: kui::ColorFade = kui::ColorFade { from: kgpui::Hsla { .. }, to: kgpui::Hsla { .. }, at_secs: 0.0 },
    ink_stroke: kui::ColorFade = kui::ColorFade { from: kgpui::Hsla { .. }, to: kgpui::Hsla { .. }, at_secs: 0.0 },
    ink_init: bool = false,
}

struct RatingAnimState {
    initialized: bool = false,
    stars: StarAnimSlot[12] = [StarAnimSlot {}; 12],
    sweep_from: f32 = 0.0,
    sweep_to: f32 = 0.0,
    preview: f32 = -1.0,
    held_at: f32 = -1.0,
    pressed_star: i64 = -1,
    gesture_active: bool = false,
    gesture_last: f32 = 0.0,
    gesture_scrub: bool = false,
    suppress_until: f64 = -1.0,
    last_commit: f64 = -10.0,
    word_current: u8[..64] = [],
    word_prev: u8[..64] = [],
    word_dir: f32 = 1.0,
    word_clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
}

var g_rating_anim: dictionary<u64, RatingAnimState> = dictionary<u64, RatingAnimState> {};

fn normalize_value(rt: const Rating&, raw: f32) -> f32 {
    if !is_finite(raw) { return 0.0; }
    let step: f32 = if rt.half { 0.5 } else { 1.0 };
    let max_f = rt.max_stars as f32;
    let clamped = kui_ui::clampf(raw, 0.0, max_f);
    let snapped = round(clamped / step) * step;
    if snapped <= 0.0 { return 0.0; }
    kui_ui::clampf(snapped, step, max_f)
}

fn new(id: const u8[:], label: const u8[:], max_stars: i64 = 5, value: f32 = 0.0) -> Rating {
    let m = max(1, min(12, max_stars));
    var rt = Rating {
        id_str: id,
        label_str: label,
        description_str: "",
        empty_label_str: "",
        name_str: "",
        max_stars: m,
        val: 0.0,
        half: false,
        allow_clear: true,
        show_value: true,
        read_only: false,
        is_disabled: false,
        controlled: false,
        sz: kui::Size.Md,
        last_emitted: 0.0,
        has_emitted: false,
    };
    rt.val = if is_finite(value) { kui_ui::clampf(value, 0.0, m) } else { 0.0 };
    rt
}

fn with_half(rt: Rating, half: bool) -> Rating {
    var out = Rating { half: half, ..rt };
    out.val = normalize_value(out, out.val);
    out
}
fn with_size(rt: Rating, sz: kui::Size) -> Rating { Rating { sz: sz, ..rt } }
fn with_description(rt: Rating, d: const u8[:]) -> Rating { Rating { description_str: d, ..rt } }
fn with_read_only(rt: Rating, ro: bool) -> Rating { Rating { read_only: ro, ..rt } }
fn with_allow_clear(rt: Rating, allow: bool) -> Rating { Rating { allow_clear: allow, ..rt } }
fn with_show_value(rt: Rating, show: bool) -> Rating { Rating { show_value: show, ..rt } }
fn with_empty_label(rt: Rating, label: const u8[:]) -> Rating { Rating { empty_label_str: label, ..rt } }
fn with_disabled(rt: Rating, d: bool) -> Rating { Rating { is_disabled: d, ..rt } }
fn with_controlled(rt: Rating, c: bool) -> Rating { Rating { controlled: c, ..rt } }
fn with_name(rt: Rating, name: const u8[:]) -> Rating { Rating { name_str: name, ..rt } }

fn value(rt: const Rating&) -> f32 {
    normalize_value(rt, rt.val)
}

fn set_value(rt: Rating&, v: f32) {
    if !is_finite(v) { return; }
    rt.val = normalize_value(rt, v);
}

fn form_value(rt: const Rating&) -> const u8[:], f32 {
    return rt.name_str, normalize_value(rt, rt.val);
}

fn radio_index(rt: const Rating&, val: f32) -> i64 {
    let step: f32 = if rt.half { 0.5 } else { 1.0 };
    let v = max(step, normalize_value(rt, val));
    max(0, (round(v / step) as i64) - 1)
}

fn format_score_num(val: f32) -> u8[>..] {
    let v10 = round(val * 10.0) as i64;
    if (v10 % 10) == 0 {
        return str(v10 / 10);
    }
    str(v10 / 10, ".", abs(v10 % 10))
}

fn word_for_opt(rt: const Rating&, ui: const kui_ui::Ui&, val: f32) -> const u8[:], bool {
    let v10 = round(val * 10.0) as i64;
    if (v10 % 10) != 0 || val < 1.0 { return "", false; }
    if rt.max_stars == 5 && !rt.half {
        let idx = (v10 / 10) - 1;
        if idx == 0 { return kui::tr(ui, "Poor", "很差"), true; }
        if idx == 1 { return kui::tr(ui, "Fair", "欠佳"), true; }
        if idx == 2 { return kui::tr(ui, "Good", "一般"), true; }
        if idx == 3 { return kui::tr(ui, "Great", "很好"), true; }
        if idx == 4 { return kui::tr(ui, "Excellent", "非常棒"), true; }
    }
    return "", false;
}

fn numeric_text(rt: const Rating&, ui: const kui_ui::Ui&, val: f32) -> u8[>..] {
    let num = format_score_num(val);
    str(num, " ", kui::tr(ui, "out of", "/"), " ", rt.max_stars)
}

fn text_for(rt: const Rating&, ui: const kui_ui::Ui&, val: f32) -> u8[>..] {
    if val <= 0.0 {
        if rt.empty_label_str.len > 0 { return str(rt.empty_label_str); }
        return str(kui::tr(ui, "Not rated", "未评分"));
    }
    let w, ok = word_for_opt(rt, ui, val);
    if ok { return str(w); }
    numeric_text(rt, ui, val)
}

fn spoken_label(rt: const Rating&, ui: const kui_ui::Ui&, val: f32) -> u8[>..] {
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let num = format_score_num(val);
    let w, ok = word_for_opt(rt, ui, val);
    var out: u8[>..] = [];
    if ok {
        out.append(w);
        out.append(", ");
    }
    if zh {
        format(out, num, " / ", rt.max_stars, " 星");
    } else {
        format(out, num, " of ", rt.max_stars, " stars");
    }
    out
}

// Clip a triangle list to x <= clip_x (exact fractional star fill mask).
fn append_clipped_tris_x(dst: kui_ui::DrawList&, src: const kui_ui::PathVertex[:], clip_x: f32) {
    var i: i64 = 0;
    while i + 2 < src.len {
        var poly_x: f32[4] = [0.0; 4];
        var poly_y: f32[4] = [0.0; 4];
        let v0 = src[i];
        let v1 = src[i + 1];
        let v2 = src[i + 2];
        let vr = v0.r;
        let vg = v0.g;
        let vb = v0.b;
        let va = v0.a;
        let in_x: f32[3] = [v0.x, v1.x, v2.x];
        let in_y: f32[3] = [v0.y, v1.y, v2.y];
        var out_n: i64 = 0;
        var j: i64 = 0;
        while j < 3 {
            let ax = in_x[j];
            let ay = in_y[j];
            let nj = (j + 1) % 3;
            let bx = in_x[nj];
            let by = in_y[nj];
            let a_in = ax <= clip_x;
            let b_in = bx <= clip_x;
            if a_in && b_in {
                if out_n < 4 { poly_x[out_n] = bx; poly_y[out_n] = by; out_n += 1; }
            } else if a_in && !b_in {
                let dx = bx - ax;
                let t: f32 = if abs(dx) > 0.00001 { (clip_x - ax) / dx } else { 0.0 };
                if out_n < 4 { poly_x[out_n] = clip_x; poly_y[out_n] = ay + (by - ay) * t; out_n += 1; }
            } else if !a_in && b_in {
                let dx = bx - ax;
                let t: f32 = if abs(dx) > 0.00001 { (clip_x - ax) / dx } else { 0.0 };
                if out_n < 4 { poly_x[out_n] = clip_x; poly_y[out_n] = ay + (by - ay) * t; out_n += 1; }
                if out_n < 4 { poly_x[out_n] = bx; poly_y[out_n] = by; out_n += 1; }
            }
            j += 1;
        }
        if out_n >= 3 {
            dst.vertices.push(kui_ui::PathVertex { x: poly_x[0], y: poly_y[0], r: vr, g: vg, b: vb, a: va });
            dst.vertices.push(kui_ui::PathVertex { x: poly_x[1], y: poly_y[1], r: vr, g: vg, b: vb, a: va });
            dst.vertices.push(kui_ui::PathVertex { x: poly_x[2], y: poly_y[2], r: vr, g: vg, b: vb, a: va });
        }
        if out_n == 4 {
            dst.vertices.push(kui_ui::PathVertex { x: poly_x[0], y: poly_y[0], r: vr, g: vg, b: vb, a: va });
            dst.vertices.push(kui_ui::PathVertex { x: poly_x[2], y: poly_y[2], r: vr, g: vg, b: vb, a: va });
            dst.vertices.push(kui_ui::PathVertex { x: poly_x[3], y: poly_y[3], r: vr, g: vg, b: vb, a: va });
        }
        i += 3;
    }
}

// Build Lucide rounded 5-point star on 24x24 grid (exact rating.rs:473-513).
fn build_lucide_star(pb: kui_ui::PathBuilder&, side: f32, scale: f32) {
    let unit = (side / 24.0) * scale;
    let cx = side * 0.5;
    let cy = side * 0.5;
    pb.reset();
    pb.move_to(kui_ui::point(cx + (11.525 - 12.0) * unit, cy + (2.295 - 12.0) * unit));
    let xs: f32[19] = [
        12.475, 14.785, 16.38, 21.546, 21.84, 18.104, 17.493, 18.375, 17.604, 12.986,
        11.013, 6.396, 5.626, 6.507, 5.896, 2.16, 2.454, 7.619, 9.216,
    ];
    let ys: f32[19] = [
        2.295, 6.974, 8.134, 8.89, 9.794, 13.432, 15.31, 20.45, 21.01, 18.582,
        18.582, 21.01, 20.45, 15.311, 13.432, 9.795, 8.889, 8.134, 6.974,
    ];
    let rs: f32[19] = [
        0.53, 0.0, 2.123, 0.0, 0.53, 0.0, 2.123, 0.0, 0.53, 0.0,
        2.122, 0.0, 0.53, 0.0, 2.122, 0.0, 0.53, 0.0, 2.122,
    ];
    let sw: bool[19] = [
        true, false, false, false, true, false, false, false, true, false,
        false, false, true, false, false, false, true, false, false,
    ];
    var i: i64 = 0;
    while i < 19 {
        let pt = kui_ui::point(cx + (xs[i] - 12.0) * unit, cy + (ys[i] - 12.0) * unit);
        if rs[i] == 0.0 {
            pb.line_to(pt);
        } else {
            let rad = rs[i] * unit;
            pb.svg_arc_to(rad, rad, 0.0, false, sw[i], pt);
        }
        i += 1;
    }
    pb.close();
}

// Draw 3-layer Lucide star: base ColorFade + kept (0.30 warning) + fill (warning) clipped smoothly.
fn star_canvas(
    ui: kui_ui::Ui&,
    side: f32,
    scale: f32,
    fill_frac: f32,
    kept_frac: f32,
    base_fill: kgpui::Hsla,
    base_stroke: kgpui::Hsla,
    warn: kgpui::Hsla,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let sw = 1.75 * (side / 24.0) * scale;
    build_lucide_star(pb, side, scale);

    if base_fill.a > 0.005 {
        pb.fill_into(dl, base_fill);
    }
    if base_stroke.a > 0.005 {
        pb.stroke_into(dl, sw, base_stroke, true);
    }

    let left_edge = side * 0.5 - side * scale * 0.5;
    let kf = kui_ui::clamp01(kept_frac);
    if kf > 0.001 {
        let kcol = warn.opacity(0.30);
        if kf >= 0.999 {
            pb.fill_into(dl, kcol);
            pb.stroke_into(dl, sw, kcol, true);
        } else {
            var tmp = kui_ui::DrawList { .. };
            pb.fill_into(tmp, kcol);
            pb.stroke_into(tmp, sw, kcol, true);
            append_clipped_tris_x(dl, tmp.vertices, left_edge + side * scale * kf);
        }
    }

    let ff = kui_ui::clamp01(fill_frac);
    if ff > 0.001 {
        if ff >= 0.999 {
            pb.fill_into(dl, warn);
            pb.stroke_into(dl, sw, warn, true);
        } else {
            var tmp = kui_ui::DrawList { .. };
            pb.fill_into(tmp, warn);
            pb.stroke_into(tmp, sw, warn, true);
            append_clipped_tris_x(dl, tmp.vertices, left_edge + side * scale * ff);
        }
    }

    kui_ui::canvas_el(ui, side, side, dl.vertices)
}

fn pop_arm(pop: StarPop&, delay: f32, now: f64, rm: bool) {
    if rm {
        pop.armed = false;
        pop.spring.reset(1.0);
        return;
    }
    let cur, _ = pop.spring.value(false);
    pop.spring.reset(cur);
    pop.armed = true;
    pop.at_secs = now + delay;
}

fn pop_get(pop: StarPop&, now: f64, rm: bool) -> f32, bool {
    if rm {
        pop.armed = false;
        pop.spring.reset(1.0);
        return 1.0, false;
    }
    var active = false;
    if pop.armed {
        if now >= pop.at_secs {
            pop.armed = false;
            pop.spring.release(1.0, 9.0, 0.26, false);
            active = true;
        } else {
            active = true;
        }
    }
    let v, sa = pop.spring.value(false);
    return v, active || sa;
}

fn commit_rating(
    rt: Rating&,
    st: RatingAnimState&,
    chosen_in: f32,
    toggle: bool,
    now: f64,
    rm: bool,
) -> bool {
    let step: f32 = if rt.half { 0.5 } else { 1.0 };
    let current = normalize_value(rt, rt.val);
    var chosen = normalize_value(rt, chosen_in);
    if toggle && rt.allow_clear && abs(chosen - current) < 0.01 {
        chosen = 0.0;
    }
    if !rt.allow_clear {
        chosen = kui_ui::clampf(chosen, step, rt.max_stars);
    }
    if st.preview >= 0.0 {
        st.held_at = st.preview;
        st.preview = -1.0;
    }
    let wave = (now - st.last_commit) > 0.26;
    st.last_commit = now;
    if chosen > 0.0 {
        let peak = min(rt.max_stars, ceil(chosen) as i64);
        var i: i64 = 0;
        while i < peak {
            if wave || i + 1 == peak {
                pop_arm(st.stars[i].pop, if wave { i * 0.035 } else { 0.0 }, now, rm);
            }
            i += 1;
        }
    }
    if abs(chosen - current) > 0.001 {
        if !rt.controlled {
            rt.val = chosen;
        }
        rt.last_emitted = chosen;
        rt.has_emitted = true;
        return true;
    }
    false
}

fn value_at_x(rt: const Rating&, ui: kui_ui::Ui&, base: u64, mx: f32) -> f32 {
    var i: i64 = 0;
    while i < rt.max_stars {
        let cell_id = kui_ui::eid_index(kui_ui::eid_child(base, "cell"), i);
        let b = ui.bounds_of(cell_id);
        if b.size.width > 1.0 {
            if i == 0 && mx < b.origin.x - b.size.width * 0.5 {
                if rt.allow_clear { return 0.0; }
                return if rt.half { 0.5 } else { 1.0 };
            }
            if mx <= b.origin.x + b.size.width + 1.0 || i + 1 == rt.max_stars {
                if rt.half && mx < b.origin.x + b.size.width * 0.5 {
                    return (i as f32) + 0.5;
                }
                return (i + 1) as f32;
            }
        }
        i += 1;
    }
    normalize_value(rt, rt.val)
}

fn copy_word64(dst: u8[..64]&, src: const u8[:]) {
    var tmp: u8[..64] = [];
    let n = min(src.len, 64);
    if n > 0 { tmp.append(src[0..n]); }
    dst = tmp;
}

fn split_words(s: const u8[:], starts: i64[>..]&, ends: i64[>..]&) {
    starts.resize(0);
    ends.resize(0);
    if s.len == 0 { return; }
    var start: i64 = 0;
    var prev_space = (s[0] == ' ');
    var i: i64 = 1;
    while i < s.len {
        let sp = (s[i] == ' ');
        if sp != prev_space {
            starts.push(start);
            ends.push(i);
            start = i;
            prev_space = sp;
        }
        i += 1;
    }
    starts.push(start);
    ends.push(s.len);
}

fn paint_readout_word(
    ui: kui_ui::Ui&,
    layer: kui_ui::El,
    word: const u8[:],
    x: f32,
    y: f32,
    alpha: f32,
    blur: f32,
    ink: kgpui::Hsla,
) -> kui_ui::El {
    if alpha < 0.001 || word.len == 0 { return layer; }
    let taps: i64 = if blur > 0.22 { 5 } else { 1 };
    let dx: f32[5] = [0.0, -0.7, 0.7, 0.0, 0.0];
    let dy: f32[5] = [0.0, 0.0, 0.0, -0.7, 0.7];
    let tap_a = alpha / (if taps == 5 { 4.3 } else { 1.0 });
    var out = layer;
    var j: i64 = 0;
    while j < taps {
        out = out.child(
            kui_ui::text_el(ui, word)
                .absolute()
                .left(x + dx[j] * blur)
                .top(y + dy[j] * blur)
                .text_size(14.0)
                .line_height(19.6)
                .text_color(ink.opacity(tap_a))
                .whitespace_nowrap(),
        );
        j += 1;
    }
    out
}

fn render(rt: Rating&, ui: kui_ui::Ui&) -> kui_ui::El, bool {
    let colors = kui::theme_global().tokens.colors;
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();
    let base = kui_ui::eid_hash(rt.id_str);
    let anim_key = kui_ui::eid_index(base, ui.kg_session_id);
    let interactive = !rt.is_disabled && !rt.read_only;
    let step: f32 = if rt.half { 0.5 } else { 1.0 };
    let radio_count: i64 = if rt.half { rt.max_stars * 2 } else { rt.max_stars };
    var changed = false;
    rt.has_emitted = false;

    let cell_px: f32 = match rt.sz { Sm => 28.0, Md => 36.0, Lg => 44.0 };
    let glyph_px: f32 = match rt.sz { Sm => 18.0, Md => 24.0, Lg => 30.0 };

    let st .= g_rating_anim.get_or_insert(anim_key, RatingAnimState { .. });
    let cur_init = normalize_value(rt, rt.val);
    if !st.initialized {
        st.initialized = true;
        var si: i64 = 0;
        while si < 12 {
            st.stars[si].fill = kui_ui::slide_new(kui_ui::clamp01(cur_init - si));
            st.stars[si].kept = kui_ui::slide_new(kui_ui::clamp01(cur_init - si));
            st.stars[si].lift = kui_ui::slide_new(1.0);
            st.stars[si].pop = StarPop { spring: kui_ui::slide_snappy(1.0), armed: false, at_secs: 0.0 };
            st.stars[si].ink_init = false;
            si += 1;
        }
        st.sweep_from = cur_init;
        st.sweep_to = cur_init;
        st.preview = -1.0;
        st.held_at = -1.0;
        st.pressed_star = -1;
        st.word_clock = kui_ui::phase_clock_new();
    }

    // Handle pointer clicks, hover, scrubbing, and keyboard on roving radio stops
    if interactive {
        var any_hovered = ui.is_hovered(base);
        var focused_radio: i64 = -1;
        var ri: i64 = 0;
        while ri < radio_count {
            let rid = kui_ui::eid_index(base, ri);
            let own: f32 = (ri + 1) * step;
            if ui.is_hovered(rid) { any_hovered = true; }
            if ui.is_focused(rid) { focused_radio = ri; }
            if ui.was_clicked_pointer(rid) {
                if st.suppress_until < 0.0 || now >= st.suppress_until {
                    ui.set_focus(rid, false);
                    if commit_rating(rt, st, own, true, now, rm) { changed = true; }
                }
            }
            ri += 1;
        }

        // Pointer scrub gesture across star cells
        let stars_bounds = ui.bounds_of(base);
        var saw_down = false;
        var saw_up = false;
        var saw_cancel = false;
        var ev_x = ui.mouse_pos.x;
        var ei: i64 = 0;
        while ei < ui.events.len {
            let ev = ui.events[ei];
            if ev.kind == kui_ui::UiEventKind.MouseDown && stars_bounds.size.width > 1.0 && stars_bounds.contains(kui_ui::point(ev.x, ev.y)) {
                saw_down = true;
                ev_x = ev.x;
            } else if ev.kind == kui_ui::UiEventKind.MouseUp {
                saw_up = true;
                saw_cancel = ev.cancelled;
                ev_x = ev.x;
            }
            ei += 1;
        }
        if saw_down {
            let at = value_at_x(rt, ui, base, ev_x);
            st.gesture_active = true;
            st.gesture_last = at;
            st.gesture_scrub = false;
            st.pressed_star = min(rt.max_stars - 1, max(0, (ceil(max(1.0, at)) as i64) - 1));
        } else if st.gesture_active && ui.mouse_down_left {
            let at = value_at_x(rt, ui, base, ui.mouse_pos.x);
            if abs(at - st.gesture_last) > 0.001 {
                st.gesture_scrub = true;
                st.gesture_last = at;
            }
            st.pressed_star = min(rt.max_stars - 1, max(0, (ceil(max(1.0, at)) as i64) - 1));
            if st.gesture_scrub { st.preview = at; }
        }
        if st.gesture_active && (saw_up || !ui.mouse_down_left) {
            let was_scrub = st.gesture_scrub;
            st.gesture_active = false;
            st.gesture_scrub = false;
            st.pressed_star = -1;
            if !saw_cancel && was_scrub {
                let at = value_at_x(rt, ui, base, ev_x);
                st.suppress_until = now + 0.50;
                if commit_rating(rt, st, at, false, now, rm) { changed = true; }
                st.held_at = at;
                let next_r = radio_index(rt, at);
                ui.set_focus(kui_ui::eid_index(base, next_r), false);
            } else if saw_cancel {
                st.preview = -1.0;
            }
        } else if !st.gesture_active {
            if any_hovered && stars_bounds.size.width > 1.0 {
                let at = value_at_x(rt, ui, base, ui.mouse_pos.x);
                if st.held_at < 0.0 || abs(st.held_at - at) > 0.001 {
                    st.held_at = -1.0;
                    st.preview = at;
                }
            } else if !any_hovered {
                st.held_at = -1.0;
                st.pressed_star = -1;
                st.preview = -1.0;
            }
        }

        // Keyboard navigation on focused radio stop (exact rating.rs:374-402)
        if focused_radio >= 0 {
            let own = (focused_radio + 1) * step;
            let current = normalize_value(rt, rt.val);
            var key_handled = false;
            var next_val = current;
            if ui.key_pressed_named("Left") || ui.key_pressed_named("Down") {
                next_val = current - step;
                key_handled = true;
            } else if ui.key_pressed_named("Right") || ui.key_pressed_named("Up") {
                next_val = current + step;
                key_handled = true;
            } else if ui.key_pressed_named("Home") {
                next_val = step;
                key_handled = true;
            } else if ui.key_pressed_named("End") {
                next_val = rt.max_stars;
                key_handled = true;
            } else if ui.key_pressed_named("Return") || ui.key_pressed_named("Enter") || ui.key_pressed_named("Space") || ui.key_pressed_named(" ") {
                next_val = own;
                key_handled = true;
            } else if (ui.key_pressed_named("Backspace") || ui.key_pressed_named("Delete")) && rt.allow_clear {
                next_val = 0.0;
                key_handled = true;
            } else {
                // Digit keys 1..9
                var di: i64 = 0;
                while di < ui.events.len {
                    let ev = ui.events[di];
                    if ev.kind == kui_ui::UiEventKind.KeyDown {
                        let kn = ui.event_key_name(ev);
                        if kn.len == 1 && kn[0] >= '1' && kn[0] <= '9' {
                            let dig = (kn[0] - '0') as i64;
                            if dig <= rt.max_stars {
                                next_val = dig;
                                key_handled = true;
                                break;
                            }
                        }
                    }
                    di += 1;
                }
            }
            if key_handled {
                let chosen: f32 = if next_val <= 0.0 { 0.0 } else { kui_ui::clampf(next_val, step, rt.max_stars) };
                if commit_rating(rt, st, chosen, false, now, rm) { changed = true; }
                let target_r = radio_index(rt, chosen);
                ui.set_focus(kui_ui::eid_index(base, target_r), true);
            }
        }
    }

    let current = normalize_value(rt, rt.val);
    let target = if st.preview >= 0.0 { st.preview } else { current };
    if abs(st.sweep_to - target) > 0.001 {
        st.sweep_from = st.sweep_to;
        st.sweep_to = target;
    }
    let dir: f32 = if st.sweep_to >= st.sweep_from { 1.0 } else { -1.0 };
    let rated = target > 0.0;
    let active_radio = radio_index(rt, current);
    let flush_margin = (glyph_px - cell_px) * 0.5;

    let ro_aria: u8[>..] = if rt.read_only {
        let score = if current > 0.0 { numeric_text(rt, ui, current) } else { text_for(rt, ui, current) };
        str(rt.label_str, ": ", score)
    } else {
        str(rt.label_str)
    };

    var stars = kui_ui::div(ui)
        .id_u64(base)
        .role(if rt.read_only { kgpui::Role.Image } else { kgpui::Role.RadioGroup })
        .aria_label(ro_aria)
        .when(!rt.read_only && rt.description_str.len > 0) { it.aria_description(rt.description_str) }
        .relative()
        .flex_none()
        .flex_row()
        .items_center()
        .gap(2.0)
        .ml(flush_margin)
        .mr(flush_margin);

    var need_anim = false;
    let fade_dur: f32 = if rm { 0.0 } else { 0.24 };
    var si: i64 = 0;
    while si < rt.max_stars {
        let fill_goal = kui_ui::clamp01(target - si);
        let kept_goal = kui_ui::clamp01(current - si);
        let order: i64 = if st.sweep_to > st.sweep_from {
            si - (floor(st.sweep_from) as i64)
        } else {
            (ceil(st.sweep_from) as i64) - 1 - si
        };
        let delay: f32 = max(0, order) * 0.035;
        st.stars[si].fill.delayed(fill_goal, 0.26, delay, rm);
        st.stars[si].kept.duration(kept_goal, 0.40, rm);
        let fill_v, fa = st.stars[si].fill.value(rm);
        let kept_v, ka = st.stars[si].kept.value(rm);

        let is_pressed = interactive && st.pressed_star == si;
        let lift_goal: f32 = if is_pressed && !rm {
            0.86
        } else if rated && fill_goal == 0.0 {
            0.90
        } else {
            1.0
        };
        st.stars[si].lift.duration(lift_goal, 0.26, rm);
        let lift_v, la = st.stars[si].lift.value(rm);
        let pop_v, pa = pop_get(st.stars[si].pop, now, rm);
        let scale = kui_ui::clampf(lift_v * pop_v, 0.70, 1.30);

        let base_fill_tgt = if rated { colors.border } else { kgpui::transparent_black() };
        let base_stroke_tgt = if rated { colors.border } else { colors.border_strong };
        if !st.stars[si].ink_init {
            st.stars[si].ink_fill = kui::ColorFade { from: base_fill_tgt, to: base_fill_tgt, at_secs: now };
            st.stars[si].ink_stroke = kui::ColorFade { from: base_stroke_tgt, to: base_stroke_tgt, at_secs: now };
            st.stars[si].ink_init = true;
        }
        let bf_col, bfa = kui::fade_retarget(st.stars[si].ink_fill, base_fill_tgt, now, fade_dur);
        let bs_col, bsa = kui::fade_retarget(st.stars[si].ink_stroke, base_stroke_tgt, now, fade_dur);
        if fa || ka || la || pa || bfa || bsa { need_anim = true; }

        let cell_id = kui_ui::eid_index(kui_ui::eid_child(base, "cell"), si);
        var cell = kui_ui::div(ui)
            .id_u64(cell_id)
            .relative()
            .flex_none()
            .size(cell_px)
            .flex_row()
            .items_center()
            .justify_center()
            .child(star_canvas(ui, glyph_px, scale, fill_v, kept_v, bf_col, bs_col, colors.warning));

        // Mount RadioButton stops ONLY when NOT read_only (exact rating.rs:713-774)
        if !rt.read_only {
            if rt.half {
                var h_idx: i64 = 0;
                while h_idx < 2 {
                    let own = (si as f32) + (if h_idx == 0 { 0.5 } else { 1.0 });
                    let r_idx = si * 2 + h_idx;
                    let rid = kui_ui::eid_index(base, r_idx);
                    var hit = kui_ui::div(ui)
                        .id_u64(rid)
                        .role(kgpui::Role.RadioButton)
                        .aria_label(spoken_label(rt, ui, own))
                        .checked(abs(current - own) < 0.01)
                        .tab_index(if interactive && r_idx == active_radio { 0 } else { -1 })
                        .absolute()
                        .top(0.0)
                        .bottom(0.0)
                        .left(if h_idx == 0 { 0.0 } else { cell_px * 0.5 })
                        .w(cell_px * 0.5)
                        .rounded(r)
                        .focus_ring(colors.focus_outline);
                    if interactive { hit = hit.cursor_pointer(); }
                    cell = cell.child(hit);
                    h_idx += 1;
                }
            } else {
                let own = (si + 1) as f32;
                let rid = kui_ui::eid_index(base, si);
                var hit = kui_ui::div(ui)
                    .id_u64(rid)
                    .role(kgpui::Role.RadioButton)
                    .aria_label(spoken_label(rt, ui, own))
                    .checked(abs(current - own) < 0.01)
                    .tab_index(if interactive && si == active_radio { 0 } else { -1 })
                    .absolute()
                    .inset_0()
                    .rounded(r)
                    .focus_ring(colors.focus_outline);
                if interactive { hit = hit.cursor_pointer(); }
                cell = cell.child(hit);
            }
        }
        stars = stars.child(cell);
        si += 1;
    }

    var row = kui_ui::div(ui)
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap_x(8.0)
        .gap_y(2.0)
        .when(rt.is_disabled) { it.opacity(0.5) }
        .child(stars);

    if rt.show_value {
        let word_txt = text_for(rt, ui, target);
        if st.word_current.len == 0 {
            copy_word64(st.word_current, word_txt);
            copy_word64(st.word_prev, word_txt);
        } else if st.word_current != word_txt {
            copy_word64(st.word_prev, st.word_current);
            copy_word64(st.word_current, word_txt);
            st.word_dir = dir;
            st.word_clock.restart(rm);
        }
        let wage, wact = st.word_clock.time(0.24, rm);
        if wact { need_anim = true; }
        let enter = if rm { 1.0 } else { kui_ui::ease(kui_ui::clamp01(wage / 0.24)) };
        let exit = if rm { 1.0 } else { kui_ui::standard_ease(kui_ui::clamp01(wage / 0.12)) };

        // Fixed reserved width = max over 0..=steps (exact rating.rs:916-919)
        var max_w: f32 = 0.0;
        var wi: i64 = 0;
        while wi <= radio_count {
            let cand = text_for(rt, ui, wi * step);
            let cw = kui_ui::measure_text_width(cand, 14.0);
            if cw > max_w { max_w = cw; }
            wi += 1;
        }

        let ink = if target <= 0.0 { colors.text_muted } else { colors.text_secondary };
        var new_s: i64[>..] = [];
        var new_e: i64[>..] = [];
        var old_s: i64[>..] = [];
        var old_e: i64[>..] = [];
        split_words(st.word_current, new_s, new_e);
        split_words(st.word_prev, old_s, old_e);

        var readout = kui_ui::div(ui)
            .relative()
            .w(ceil(max_w + 2.0))
            .h(19.6)
            .flex_none();

        var x: f32 = 0.0;
        var ni: i64 = 0;
        while ni < new_s.len {
            let nw = st.word_current[new_s[ni]..new_e[ni]];
            let same = ni < old_s.len && st.word_prev[old_s[ni]..old_e[ni]] == nw;
            if same {
                readout = paint_readout_word(ui, readout, nw, x, 0.0, 1.0, 0.0, ink);
            } else {
                readout = paint_readout_word(
                    ui,
                    readout,
                    nw,
                    x,
                    (1.0 - enter) * 4.2 * st.word_dir,
                    enter,
                    (1.0 - enter) * 4.0,
                    ink,
                );
            }
            x += kui_ui::measure_text_width(nw, 14.0);
            ni += 1;
        }
        if exit < 1.0 {
            x = 0.0;
            var oi: i64 = 0;
            while oi < old_s.len {
                let ow = st.word_prev[old_s[oi]..old_e[oi]];
                let same = oi < new_s.len && st.word_current[new_s[oi]..new_e[oi]] == ow;
                if !same {
                    readout = paint_readout_word(
                        ui,
                        readout,
                        ow,
                        x,
                        -exit * 3.5 * st.word_dir,
                        1.0 - exit,
                        exit * 2.0,
                        ink,
                    );
                }
                x += kui_ui::measure_text_width(ow, 14.0);
                oi += 1;
            }
        }
        row = row.child(readout);
    }

    if need_anim { ui.request_animation_frame(); }

    var root = kui_ui::div(ui).flex_col().gap(6.0);
    if rt.label_str.len > 0 {
        root = root.child(
            kui_ui::text_el(ui, rt.label_str)
                .text_size(14.0)
                .line_height(19.6)
                .font_medium()
                .text_color(colors.foreground),
        );
    }
    root = root.child(row);
    if rt.description_str.len > 0 {
        root = root.child(
            kui_ui::text_el(ui, rt.description_str)
                .text_size(12.0)
                .line_height(16.8)
                .text_color(colors.text_muted),
        );
    }
    return root, changed;
}

// Persistent session-scoped demo state (exact selection_demos.rs RatingDemo)
struct RatingDemoState {
    initialized: bool = false,
    rating_val: f32 = 0.0,
    // band: -1=None, 0=High(>3), 1=Low(<=3)
    band: i64 = -1,
    pending_band: i64 = -1,
    pending_at: f64 = -1.0,
    // mode: 0=Auto, 1=Note, 2=Skipped, 3=Sent
    mode: i64 = 0,
    shown: i64 = 0,
    outgoing: i64 = 0,
    clock: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    height_slide: kui_ui::Slide = kui_ui::Slide {},
    entry_y: kui_ui::Slide = kui_ui::Slide {},
    entry_started: bool = false,
    focus_note: bool = false,
    focus_edit: bool = false,
    editor: kui::Editor = kui::Editor { id: 0, .. },
}

var g_rating_demo: RatingDemoState[24] = [RatingDemoState { .. }; 24];

fn has_non_ws(s: const u8[:]) -> bool {
    var i: i64 = 0;
    while i < s.len {
        let ch = s[i];
        if ch != ' ' && ch != '\t' && ch != '\n' && ch != '\r' { return true; }
        i += 1;
    }
    false
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let colors = kui::theme_global().tokens.colors;
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();
    let sid = kui_ui::eid_hash("demo:rating");
    let add_note_id = kui_ui::eid_child(sid, "add-note");
    let skip_id = kui_ui::eid_child(sid, "skip");
    let send_id = kui_ui::eid_child(sid, "send");
    let edit_id = kui_ui::eid_child(sid, "edit");
    let follow_box_id = kui_ui::eid_child(sid, "follow-body");

    let ds .= g_rating_demo[ui.preview_slot];
    if ui.begin_demo("demo:rating", false) { ds.initialized = false; }
    if !ds.initialized {
        ds.initialized = true;
        ds.rating_val = 0.0;
        ds.band = -1;
        ds.pending_band = -1;
        ds.pending_at = -1.0;
        ds.mode = 0;
        ds.shown = 0;
        ds.outgoing = 0;
        ds.clock = kui_ui::phase_clock_new();
        ds.height_slide = kui_ui::slide_new(0.0);
        ds.entry_y = kui_ui::slide_new(-8.0);
        ds.entry_started = false;
        ds.editor = kui::editor_new("rating-note", kui::InputMode.Multi, "");
    }

    var rt = new(
        "handoff-rating",
        kui::tr(ui, "How was the handoff?", "这次交接体验如何？"),
        5,
        ds.rating_val,
    );
    let rating_el, ch = rt.render(ui);
    if ch {
        ds.rating_val = rt.val;
        ds.pending_band = -1;
        ds.pending_at = -1.0;
        if ds.rating_val <= 0.0 {
            ds.band = -1;
            ds.mode = 0;
            var empty_ed: u8[..256] = [];
            ds.editor.value = empty_ed;
            ds.editor.cursor = 0;
            ds.editor.select_all = false;
        } else {
            ds.pending_band = if ds.rating_val <= 3.0 { 1 } else { 0 };
            ds.pending_at = now + 0.24;
            ui.request_animation_frame();
        }
    }

    // 240ms debounce timer (exact selection_demos.rs:190-200)
    if ds.pending_band >= 0 {
        if now >= ds.pending_at {
            ds.band = ds.pending_band;
            ds.pending_band = -1;
            ds.pending_at = -1.0;
        } else {
            ui.request_animation_frame();
        }
    }

    // Process real multiline Editor input
    let _ = kui::edit_input(ds.editor, ui);
    let has_draft = has_non_ws(kui::text_value(ds.editor));

    if ui.was_clicked(add_note_id) || ui.was_clicked(edit_id) {
        ds.mode = 1;
        ds.focus_note = true;
    }
    if ui.was_clicked(skip_id) {
        ds.mode = 2;
    }
    if ui.was_clicked(send_id) && has_draft {
        ds.mode = 3;
        ds.focus_edit = true;
    }

    // Determine follow-up state: 0=None, 1=Thanks, 2=Note, 3=Sent
    let follow_kind: i64 = if ds.band < 0 {
        0
    } else if ds.mode == 3 {
        3
    } else if ds.mode == 1 {
        2
    } else if ds.mode == 2 {
        1
    } else if ds.band == 1 || has_draft {
        2
    } else {
        1
    };

    if follow_kind != ds.shown {
        ds.outgoing = ds.shown;
        ds.shown = follow_kind;
        ds.clock.restart(rm);
        ds.entry_y.reset(-8.0);
        ds.entry_started = false;
    }

    if follow_kind == 2 && ds.focus_note {
        ui.set_focus(ds.editor.id, true);
        ds.focus_note = false;
    }
    if follow_kind == 3 && ds.focus_edit {
        ui.set_focus(edit_id, true);
        ds.focus_edit = false;
    }

    let f_age, f_anim = ds.clock.time(0.46, rm);
    if follow_kind != 0 && !ds.entry_started && (rm || f_age >= 0.06) {
        ds.entry_started = true;
        ds.entry_y.duration(0.0, 0.40, rm);
    }
    let ey, ey_anim = ds.entry_y.value(rm);
    let measured_h = ui.bounds_of(follow_box_id).size.height;
    let target_h: f32 = if follow_kind == 0 {
        0.0
    } else if measured_h > 4.0 {
        measured_h
    } else if follow_kind == 2 {
        176.0
    } else {
        68.0
    };
    ds.height_slide.duration(target_h, 0.40, rm);
    let anim_h, h_anim = ds.height_slide.value(rm);
    if f_anim || ey_anim || h_anim { ui.request_animation_frame(); }

    let enter_alpha = if rm {
        kui_ui::standard_ease(kui_ui::clamp01(f_age / 0.12))
    } else {
        kui_ui::ease(kui_ui::clamp01((f_age - 0.06) / 0.24))
    };

    // Neutral initials Avatar("Emma Collins", 28) matching selection_demos.rs
    let emma_av = kui_ui::div(ui)
        .flex_none()
        .size(28.0)
        .rounded_full()
        .bg(p.hover)
        .flex_row()
        .items_center()
        .justify_center()
        .child(
            kui_ui::text_el(ui, "EC")
                .text_size(11.0)
                .font_medium()
                .text_color(p.ink),
        );

    let handoff_rest = kui::tr(ui, " handed off the checkout specs", " 已交接结账页面规格");
    let header_line = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .items_center()
        .gap(8.0)
        .child(emma_av)
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w_0()
                .flex_row()
                .flex_wrap()
                .items_center()
                .child(
                    kui_ui::text_el(ui, "Emma Collins")
                        .text_size(12.0)
                        .line_height(16.8)
                        .font_medium()
                        .text_color(colors.foreground),
                )
                .child(
                    kui_ui::text_el(ui, handoff_rest)
                        .text_size(12.0)
                        .line_height(16.8)
                        .text_color(colors.text_muted),
                ),
        );

    var card = kui_ui::div(ui)
        .w_full()
        .max_w(420.0)
        .rounded(r)
        .border_1()
        .border_color(colors.border)
        .bg(colors.surface)
        .pt(18.0)
        .px_pad(20.0)
        .pb(20.0)
        .flex_col()
        .gap(14.0)
        .child(header_line)
        .child(rating_el);

    if follow_kind != 0 {
        var inner = kui_ui::div(ui)
            .id_u64(follow_box_id)
            .w_full()
            .relative()
            .pt(31.0)
            .px_pad(4.0)
            .pb(4.0)
            .child(
                kui_ui::div(ui)
                    .absolute()
                    .top(16.0)
                    .left(0.0)
                    .right(0.0)
                    .h(1.0)
                    .bg(colors.border),
            );

        if follow_kind == 1 {
            inner = inner.child(
                kui_ui::div(ui)
                    .w_full()
                    .flex_row()
                    .flex_wrap()
                    .items_center()
                    .justify_between()
                    .gap(10.0)
                    .child(
                        kui_ui::text_el(ui, kui::tr(ui, "Thanks, Emma will see your rating", "谢谢，Emma 会看到你的评分"))
                            .text_size(13.0)
                            .text_color(colors.foreground),
                    )
                    .child(
                        kui_ui::div(ui)
                            .id_u64(add_note_id)
                            .role(kgpui::Role.Button)
                            .aria_label(kui::tr(ui, "Add a note", "补充说明"))
                            .tab_index(0)
                            .flex_none()
                            .h(32.0)
                            .px_pad(10.0)
                            .rounded(r)
                            .hover_bg(p.hover)
                            .cursor_pointer()
                            .focus_ring(colors.focus_outline)
                            .flex_row()
                            .items_center()
                            .child(
                                kui_ui::text_el(ui, kui::tr(ui, "Add a note", "补充说明"))
                                    .text_size(13.0)
                                    .font_medium()
                                    .text_color(colors.text_secondary)
                                    .whitespace_nowrap(),
                            ),
                    ),
            );
        } else if follow_kind == 2 {
            let prompt = if ds.mode == 0 {
                kui::tr(ui, "What would have made it smoother?", "哪些地方可以更顺畅？")
            } else {
                kui::tr(ui, "Anything Emma should know?", "还有什么想告诉 Emma？")
            };
            let placeholder = kui::tr(ui, "Missing states, unclear specs, timing", "缺失状态、规格不清或时间安排");
            let focused_ed = ui.is_focused(ds.editor.id);
            let editor_box = kui_ui::div(ui)
                .w_full()
                .p(10.0)
                .rounded(r)
                .bg(colors.surface)
                .border_1()
                .border_color(if ui.is_focus_visible(ds.editor.id) { colors.focus_outline } else { colors.border })
                .child(
                    kui::input_multi(
                        ui,
                        ds.editor,
                        placeholder,
                        13.0,
                        19.0,
                        54.0,
                        120.0,
                        colors.foreground,
                        colors.text_muted,
                        colors.accent.opacity(0.22),
                    ),
                );

            inner = inner.child(
                kui_ui::div(ui)
                    .w_full()
                    .flex_col()
                    .gap(10.0)
                    .child(
                        kui_ui::text_el(ui, prompt)
                            .text_size(13.0)
                            .font_medium()
                            .text_color(colors.foreground),
                    )
                    .child(editor_box)
                    .child(
                        kui_ui::div(ui)
                            .w_full()
                            .flex_row()
                            .items_center()
                            .justify_end()
                            .gap(8.0)
                            .child(
                                kui_ui::div(ui)
                                    .id_u64(skip_id)
                                    .role(kgpui::Role.Button)
                                    .aria_label(kui::tr(ui, "Not now", "暂不填写"))
                                    .tab_index(0)
                                    .flex_none()
                                    .h(32.0)
                                    .px_pad(10.0)
                                    .rounded(r)
                                    .hover_bg(p.hover)
                                    .cursor_pointer()
                                    .focus_ring(colors.focus_outline)
                                    .flex_row()
                                    .items_center()
                                    .child(
                                        kui_ui::text_el(ui, kui::tr(ui, "Not now", "暂不填写"))
                                            .text_size(13.0)
                                            .font_medium()
                                            .text_color(colors.text_secondary)
                                            .whitespace_nowrap(),
                                    ),
                            )
                            .child(
                                kui_ui::div(ui)
                                    .id_u64(send_id)
                                    .role(kgpui::Role.Button)
                                    .aria_label(kui::tr(ui, "Send note", "发送说明"))
                                    .disabled(!has_draft)
                                    .tab_index(if has_draft { 0 } else { -1 })
                                    .flex_none()
                                    .h(32.0)
                                    .px_pad(12.0)
                                    .rounded(r)
                                    .bg(colors.accent)
                                    .opacity(if has_draft { 1.0 } else { 0.45 })
                                    .cursor_pointer()
                                    .focus_ring(colors.focus_outline)
                                    .flex_row()
                                    .items_center()
                                    .child(
                                        kui_ui::text_el(ui, kui::tr(ui, "Send note", "发送说明"))
                                            .text_size(13.0)
                                            .font_medium()
                                            .text_color(colors.accent_foreground)
                                            .whitespace_nowrap(),
                                    ),
                            ),
                    ),
            );
        } else if follow_kind == 3 {
            inner = inner.child(
                kui_ui::div(ui)
                    .w_full()
                    .flex_row()
                    .flex_wrap()
                    .items_center()
                    .justify_between()
                    .gap(10.0)
                    .child(
                        kui_ui::div(ui)
                            .role(kgpui::Role.Status)
                            .child(
                                kui_ui::text_el(ui, kui::tr(ui, "Note sent to Emma", "说明已发送给 Emma"))
                                    .text_size(13.0)
                                    .font_medium()
                                    .text_color(colors.foreground),
                            ),
                    )
                    .child(
                        kui_ui::div(ui)
                            .id_u64(edit_id)
                            .role(kgpui::Role.Button)
                            .aria_label(kui::tr(ui, "Edit note", "编辑说明"))
                            .tab_index(0)
                            .flex_none()
                            .h(32.0)
                            .px_pad(10.0)
                            .rounded(r)
                            .hover_bg(p.hover)
                            .cursor_pointer()
                            .focus_ring(colors.focus_outline)
                            .flex_row()
                            .items_center()
                            .child(
                                kui_ui::text_el(ui, kui::tr(ui, "Edit note", "编辑说明"))
                                    .text_size(13.0)
                                    .font_medium()
                                    .text_color(colors.text_secondary)
                                    .whitespace_nowrap(),
                            ),
                    ),
            );
        }

        card = card.child(
            kui_ui::div(ui)
                .w_full()
                .h(max(0.0, anim_h))
                .overflow_hidden()
                .child(
                    kui_ui::div(ui)
                        .w_full()
                        .relative()
                        .top(if rm { 0.0 } else { ey })
                        .opacity(if rm { 1.0 } else { enter_alpha })
                        .child(inner),
                ),
        );
    }

    kui_ui::div(ui)
        .w_full()
        .max_w(420.0)
        .min_h(376.0)
        .p(20.0)
        .flex_col()
        .items_start()
        .child(card)
}
