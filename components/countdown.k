// Countdown — A deadline display driven by a monotonic clock, supporting large display reels and compact inline pills,
// 1s-aligned tick scheduling, visibility sleeping, one-shot CountdownFinished, and Role.Timer accessibility.
// Source-to-source pure-K port of KUI `registry/src/components/countdown.rs` & `apps/story/src/extra_story/inputs.rs`.

namespace kui_countdown;

import std;
import math;
import dictionary;
import kgpui;
import engine.color;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;

enum CountdownVariant {
    Large,
    Compact,
}

struct CountdownFinished {}

struct Countdown {
    id: u8[..96],
    label: u8[..128],
    complete_label: u8[..128],
    has_custom_complete: bool = false,
    variant: CountdownVariant,
    initial_secs: f64,
}

struct PairReelState {
    initialized: bool = false,
    shown: i64 = 0,
    previous: i64 = 0,
    slide: kui_ui::Slide = kui_ui::Slide {},
}

struct CountdownRuntime {
    initialized: bool = false,
    deadline_secs: f64 = 0.0,
    last_second: i64 = -1,
    visible: bool = true,
    finished: bool = false,
    finish_count: i64 = 0,
    epoch: i64 = 0,
    transition: kui_ui::Slide = kui_ui::Slide {},
    reels: PairReelState[4] = [PairReelState {}; 4],
}

var g_cd_rt: dictionary<u64, CountdownRuntime> = dictionary<u64, CountdownRuntime> {};

fn new(id: const u8[:], label: const u8[:], duration_secs: f64) -> Countdown {
    var cid: u8[..96] = [];
    let cn = min(id.len, 96);
    if cn > 0 { cid.append(id[0..cn]); }
    var lbl: u8[..128] = [];
    let ln = min(label.len, 128);
    if ln > 0 { lbl.append(label[0..ln]); }
    var comp: u8[..128] = [];
    return Countdown {
        id: cid,
        label: lbl,
        complete_label: comp,
        has_custom_complete: false,
        variant: CountdownVariant.Large,
        initial_secs: max(0.0, duration_secs),
    };
}

fn with_variant(c: Countdown, v: CountdownVariant) -> Countdown {
    var out = c;
    out.variant = v;
    return out;
}

fn with_complete_label(c: Countdown, label: const u8[:]) -> Countdown {
    var out = c;
    var s: u8[..128] = [];
    let n = min(label.len, 128);
    if n > 0 { s.append(label[0..n]); }
    out.complete_label = s;
    out.has_custom_complete = true;
    return out;
}

fn ensure_runtime(c: const Countdown&, ui: kui_ui::Ui&) -> CountdownRuntime& {
    let key = kui_ui::eid_index(kui_ui::eid_hash(c.id), ui.kg_session_id);
    let rt .= g_cd_rt.get_or_insert(key, CountdownRuntime { .. });
    if !rt.initialized {
        let now = kui_ui::now_secs();
        rt.initialized = true;
        rt.deadline_secs = now + max(0.0, c.initial_secs);
        rt.last_second = -1;
        rt.visible = true;
        rt.finished = c.initial_secs <= 0.0;
        rt.finish_count = 0;
        rt.epoch = 1;
        rt.transition = kui_ui::slide_new(if rt.finished { 1.0 } else { 0.0 });
    }
    return rt;
}

fn reset(c: const Countdown&, ui: kui_ui::Ui&, duration_secs: f64) {
    let rt .= ensure_runtime(c, ui);
    let now = kui_ui::now_secs();
    rt.deadline_secs = now + max(0.0, duration_secs);
    rt.last_second = -1;
    rt.finished = false;
    rt.epoch += 1;
    rt.transition.reset(0.0);
}

fn remaining(c: const Countdown&, ui: kui_ui::Ui&) -> f64 {
    let rt .= ensure_runtime(c, ui);
    let rem = rt.deadline_secs - kui_ui::now_secs();
    if rem <= 0.0 { 0.0 } else { rem }
}

fn set_visible(c: const Countdown&, ui: kui_ui::Ui&, visible: bool) {
    let rt .= ensure_runtime(c, ui);
    if rt.visible == visible { return; }
    rt.visible = visible;
    let rem = rt.deadline_secs - kui_ui::now_secs();
    if !rt.finished && rem <= 0.0 {
        rt.finished = true;
        rt.finish_count += 1;
        if visible {
            let rm = kui::disabled_motion() || ui.reduced_motion;
            rt.transition.duration(1.0, 0.24, rm);
        } else {
            rt.transition.reset(1.0);
        }
    }
    if visible {
        rt.epoch += 1;
    }
}

fn is_done(c: const Countdown&, ui: kui_ui::Ui&) -> bool {
    let rt .= ensure_runtime(c, ui);
    rt.finished || (rt.deadline_secs - kui_ui::now_secs()) <= 0.0
}

fn finish_count(c: const Countdown&, ui: kui_ui::Ui&) -> i64 {
    let rt .= ensure_runtime(c, ui);
    rt.finish_count
}

fn tick_epoch(c: const Countdown&, ui: kui_ui::Ui&) -> i64 {
    let rt .= ensure_runtime(c, ui);
    rt.epoch
}

// Advance visibility-aware clock and return true ONLY on the one-shot transition to finished.
fn poll_clock(c: const Countdown&, ui: kui_ui::Ui&) -> bool {
    let rt .= ensure_runtime(c, ui);
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let rem = rt.deadline_secs - kui_ui::now_secs();
    if rem <= 0.0 {
        if !rt.finished {
            rt.finished = true;
            rt.finish_count += 1;
            rt.epoch += 1;
            if rt.visible {
                rt.transition.duration(1.0, 0.24, rm);
            } else {
                rt.transition.reset(1.0);
            }
            return true;
        }
        return false;
    }
    if rt.visible {
        let secs = ceil(rem) as i64;
        if rt.last_second != secs {
            rt.last_second = secs;
            rt.epoch += 1;
        }
    }
    false
}

fn digit_char(d: i64) -> u8[>..] {
    var s: u8[>..] = [];
    var v = d % 10;
    if v < 0 { v = 0; }
    format(s, v);
    return s;
}

fn render_pair_reel(
    ui: kui_ui::Ui&,
    reel: PairReelState&,
    value: i64,
    font_size: f32,
    line_h: f32,
    ink: kgpui::Hsla,
    reduced: bool,
) -> kui_ui::El, bool {
    var clamped = value;
    if clamped < 0 { clamped = 0; }
    if clamped > 99 { clamped = 99; }

    if !reel.initialized {
        reel.initialized = true;
        reel.shown = clamped;
        reel.previous = clamped;
        reel.slide = kui_ui::slide_new(1.0);
    } else if reel.shown != clamped {
        reel.previous = reel.shown;
        reel.shown = clamped;
        reel.slide.reset(0.0);
        reel.slide.duration(1.0, 0.26, reduced);
    }
    let tv, act = reel.slide.value(reduced);
    let travel = kui_ui::clamp01(tv);

    let cell_w = max(font_size * 0.58, ceil(kui::label_advance("0", font_size)));
    let d0_cur = clamped / 10;
    let d1_cur = clamped % 10;
    let d0_prev = reel.previous / 10;
    let d1_prev = reel.previous % 10;

    var row_el = kui_ui::div(ui)
        .flex_row()
        .items_center()
        .h(line_h)
        .overflow_hidden();

    var i: i64 = 0;
    while i < 2 {
        let cur_d = if i == 0 { d0_cur } else { d1_cur };
        let prev_d = if i == 0 { d0_prev } else { d1_prev };
        let cur_s = digit_char(cur_d);
        if travel >= 0.999 || cur_d == prev_d {
            row_el = row_el.child(
                kui_ui::div(ui)
                    .w(cell_w)
                    .h(line_h)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(
                        kui_ui::text_el(ui, cur_s)
                            .text_size(font_size)
                            .line_height(line_h)
                            .font_medium()
                            .text_color(ink)
                            .whitespace_nowrap(),
                    ),
            );
        } else {
            let prev_s = digit_char(prev_d);
            // Vertical travel distance matches Rust `font_size` (40px Large, 14px Compact)
            row_el = row_el.child(
                kui_ui::div(ui)
                    .relative()
                    .w(cell_w)
                    .h(line_h)
                    .overflow_hidden()
                    .child(
                        kui_ui::div(ui)
                            .absolute()
                            .left(0.0)
                            .right(0.0)
                            .top(-travel * font_size)
                            .h(line_h)
                            .opacity(1.0 - travel)
                            .flex_row()
                            .items_center()
                            .justify_center()
                            .child(
                                kui_ui::text_el(ui, prev_s)
                                    .text_size(font_size)
                                    .line_height(line_h)
                                    .font_medium()
                                    .text_color(ink)
                                    .whitespace_nowrap(),
                            ),
                    )
                    .child(
                        kui_ui::div(ui)
                            .absolute()
                            .left(0.0)
                            .right(0.0)
                            .top((1.0 - travel) * font_size)
                            .h(line_h)
                            .opacity(travel)
                            .flex_row()
                            .items_center()
                            .justify_center()
                            .child(
                                kui_ui::text_el(ui, cur_s)
                                    .text_size(font_size)
                                    .line_height(line_h)
                                    .font_medium()
                                    .text_color(ink)
                                    .whitespace_nowrap(),
                            ),
                    ),
            );
        }
        i += 1;
    }
    return row_el, act;
}

fn render(c: const Countdown&, ui: kui_ui::Ui&) -> kui_ui::El, bool {
    let p = kui::paint_get();
    let r_surf = kui::surface_radius();
    let reduced = kui::disabled_motion() || ui.reduced_motion;

    let just_finished = poll_clock(c, ui);
    let rt .= ensure_runtime(c, ui);
    let rem = max(0.0, rt.deadline_secs - kui_ui::now_secs());
    let seconds: i64 = if rem <= 0.0 { 0 } else { ceil(rem) as i64 };
    let done = rt.finished || seconds == 0;

    let _, trans_act = rt.transition.value(reduced);
    var need_anim = trans_act;

    let complete_txt: const u8[:] = if c.has_custom_complete {
        c.complete_label
    } else {
        kui::tr(ui, "Live now", "现已发布")
    };

    // Exact Role.Timer aria_label (countdown.rs:254-272)
    let aria_txt: u8[>..] = if done {
        str(c.label, ": ", complete_txt)
    } else if seconds >= 60 {
        str(
            c.label, ": ",
            kui::tr(ui, "remaining", "剩余"), " ",
            seconds / 60, " ",
            kui::tr(ui, "minutes", "分钟"),
        )
    } else {
        str(
            c.label, ": ",
            kui::tr(ui, "remaining", "剩余"), " ",
            seconds, " ",
            kui::tr(ui, "seconds", "秒"),
        )
    };

    let d_val = seconds / 86400;
    let h_val = (seconds / 3600) % 24;
    let m_val = (seconds / 60) % 60;
    let s_val = seconds % 60;

    let is_compact = match c.variant {
        Compact => true,
        Large => false,
    };

    if is_compact {
        let bdr = if done { p.success.opacity(0.35) } else { p.line };
        let bg = if done { p.panel.blend(p.success.opacity(0.09)) } else { p.panel };
        let fg = if done { p.success } else { p.ink };
        var pill = kui_ui::div(ui)
            .id(c.id)
            .role(kgpui::Role.Timer)
            .aria_label(aria_txt)
            .min_h(32.0)
            .px_pad(12.0)
            .rounded(r_surf)
            .border_1()
            .border_color(bdr)
            .bg(bg)
            .flex_row()
            .items_center()
            .gap(5.6);
        if done {
            pill = pill
                .child(kui_ui::div(ui).flex_none().size(8.0).rounded_full().bg(p.success))
                .child(
                    kui_ui::text_el(ui, complete_txt)
                        .text_size(14.0)
                        .line_height(18.2)
                        .font_medium()
                        .text_color(fg)
                        .whitespace_nowrap(),
                );
        } else {
            var row_el = kui_ui::div(ui).flex_row().gap(6.0);
            ui.nodes[row_el.idx].style.align_items = kui_ui::Align.Baseline;
            if d_val > 0 {
                let dr, da = render_pair_reel(ui, rt.reels[0], d_val, 14.0, 18.2, fg, reduced);
                if da { need_anim = true; }
                var g0 = kui_ui::div(ui).flex_row().gap(1.0)
                    .child(dr)
                    .child(kui_ui::text_el(ui, kui::tr(ui, "d", "天")).text_size(14.0).line_height(18.2).text_color(p.faint));
                ui.nodes[g0.idx].style.align_items = kui_ui::Align.Baseline;
                row_el = row_el.child(g0);
            }
            let hr, ha = render_pair_reel(ui, rt.reels[1], h_val, 14.0, 18.2, fg, reduced);
            let mr, ma = render_pair_reel(ui, rt.reels[2], m_val, 14.0, 18.2, fg, reduced);
            let sr_el, sa = render_pair_reel(ui, rt.reels[3], s_val, 14.0, 18.2, fg, reduced);
            if ha || ma || sa { need_anim = true; }
            var g1 = kui_ui::div(ui).flex_row().gap(1.0).child(hr)
                .child(kui_ui::text_el(ui, kui::tr(ui, "h", "时")).text_size(14.0).line_height(18.2).text_color(p.faint));
            var g2 = kui_ui::div(ui).flex_row().gap(1.0).child(mr)
                .child(kui_ui::text_el(ui, kui::tr(ui, "m", "分")).text_size(14.0).line_height(18.2).text_color(p.faint));
            var g3 = kui_ui::div(ui).flex_row().gap(1.0).child(sr_el)
                .child(kui_ui::text_el(ui, kui::tr(ui, "s", "秒")).text_size(14.0).line_height(18.2).text_color(p.faint));
            ui.nodes[g1.idx].style.align_items = kui_ui::Align.Baseline;
            ui.nodes[g2.idx].style.align_items = kui_ui::Align.Baseline;
            ui.nodes[g3.idx].style.align_items = kui_ui::Align.Baseline;
            row_el = row_el.child(g1).child(g2).child(g3);
            pill = pill.child(row_el);
        }
        if need_anim && rt.visible { ui.request_animation_frame(); }
        return pill, just_finished;
    }

    var root = kui_ui::div(ui)
        .id(c.id)
        .role(kgpui::Role.Timer)
        .aria_label(aria_txt)
        .flex_row()
        .items_start()
        .justify_center();

    if done {
        root = root
            .gap(14.4)
            .items_center()
            .child(kui_ui::div(ui).flex_none().size(11.0).rounded_full().bg(p.success))
            .child(
                kui_ui::text_el(ui, complete_txt)
                    .text_size(36.0)
                    .line_height(39.6)
                    .font_medium()
                    .text_color(p.ink),
            );
    } else {
        let vals: i64[4] = [d_val, h_val, m_val, s_val];
        let units_en: const u8[:][4] = ["Days", "Hours", "Minutes", "Seconds"];
        let units_zh: const u8[:][4] = ["天", "时", "分", "秒"];

        var i: i64 = 0;
        while i < 4 {
            if i > 0 {
                root = root.child(
                    kui_ui::div(ui)
                        .relative()
                        .top(-2.4)
                        .px_pad(4.8)
                        .h(40.0)
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .child(
                            kui_ui::text_el(ui, ":")
                                .text_size(40.0)
                                .line_height(40.0)
                                .text_color(p.faint.opacity(0.6))
                                .whitespace_nowrap(),
                        ),
                );
            }
            let reel_el, reel_act = render_pair_reel(ui, rt.reels[i], vals[i], 40.0, 40.0, p.ink, reduced);
            if reel_act { need_anim = true; }
            root = root.child(
                kui_ui::div(ui)
                    .flex_col()
                    .items_center()
                    .gap(6.0)
                    .child(reel_el)
                    .child(
                        kui_ui::text_el(ui, kui::tr(ui, units_en[i], units_zh[i]))
                            .text_size(12.0)
                            .line_height(12.0)
                            .text_color(p.faint)
                            .whitespace_nowrap(),
                    ),
            );
            i += 1;
        }
    }

    if need_anim && rt.visible { ui.request_animation_frame(); }
    return root, just_finished;
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r_surf = kui::surface_radius();

    let cd_id = "countdown";
    let skip_id = "countdown-skip";
    let reset_id = "countdown-reset";
    let skip_eid = kui_ui::eid_hash(skip_id);
    let reset_eid = kui_ui::eid_hash(reset_id);

    let cd = with_complete_label(
        new(cd_id, kui::tr(ui, "KUI 2.0 keynote", "KUI 2.0 主题演讲"), 95.0),
        kui::tr(ui, "Stream is live", "直播已开始"),
    );

    if ui.was_clicked(skip_eid) {
        reset(cd, ui, 5.0);
    }
    if ui.was_clicked(reset_eid) {
        reset(cd, ui, 95.0);
    }

    let cd_el, _ = render(cd, ui);

    let sched_times: const u8[:][3] = ["10:00 AM", "10:35 AM", "11:00 AM"];
    let sched_en: const u8[:][3] = [
        "Keynote",
        "Design systems deep dive",
        "Live Q&A with the team",
    ];
    let sched_zh: const u8[:][3] = [
        "主题演讲",
        "设计系统深度解析",
        "团队实时问答",
    ];
    let sched_durs: const u8[:][3] = ["35 min", "25 min", "20 min"];

    // Schedule rows with divider ONLY on i > 0 (exact inputs.rs:2967-3005)
    var sched_box = kui_ui::div(ui).w_full().flex_col();
    var i: i64 = 0;
    while i < 3 {
        var row = kui_ui::div(ui)
            .w_full()
            .py_pad(9.0)
            .flex_row()
            .items_center()
            .gap(12.0)
            .child(
                kui_ui::text_el(ui, sched_times[i])
                    .flex_none()
                    .w(66.0)
                    .text_size(12.0)
                    .text_color(p.faint)
                    .whitespace_nowrap(),
            )
            .child(
                kui_ui::text_el(ui, kui::tr(ui, sched_en[i], sched_zh[i]))
                    .flex_1()
                    .min_w_0()
                    .text_size(13.0)
                    .font_medium()
                    .text_color(p.ink),
            )
            .child(
                kui_ui::text_el(ui, sched_durs[i])
                    .flex_none()
                    .text_size(12.0)
                    .text_color(p.secondary)
                    .whitespace_nowrap(),
            );
        if i > 0 { row = row.border_t_1().border_color(p.line); }
        sched_box = sched_box.child(row);
        i += 1;
    }

    let skip_lbl = kui::tr(ui, "Preview final 5s", "预览最后 5 秒");
    let reset_lbl = kui::tr(ui, "Reset timer", "重置倒计时");
    let skip_hov = ui.is_hovered(skip_eid);
    let reset_hov = ui.is_hovered(reset_eid);

    let btn_skip = kui_ui::div(ui)
        .id(skip_id)
        .role(kgpui::Role.Button)
        .aria_label(skip_lbl)
        .tab_index(0)
        .flex_none()
        .h(32.0)
        .px_pad(10.0)
        .rounded(r_surf)
        .border_1()
        .border_color(p.line)
        .bg(if skip_hov { p.hover } else { kgpui::transparent_black() })
        .hover_bg(p.hover)
        .cursor_pointer()
        .focus_ring(p.focus)
        .flex_row()
        .items_center()
        .child(
            kui_ui::text_el(ui, skip_lbl)
                .text_size(12.0)
                .font_medium()
                .text_color(if skip_hov { p.ink } else { p.secondary })
                .whitespace_nowrap(),
        );

    let btn_reset = kui_ui::div(ui)
        .id(reset_id)
        .role(kgpui::Role.Button)
        .aria_label(reset_lbl)
        .tab_index(0)
        .flex_none()
        .h(32.0)
        .px_pad(10.0)
        .rounded(r_surf)
        .border_1()
        .border_color(p.line)
        .bg(if reset_hov { p.hover } else { kgpui::transparent_black() })
        .hover_bg(p.hover)
        .cursor_pointer()
        .focus_ring(p.focus)
        .flex_row()
        .items_center()
        .child(
            kui_ui::text_el(ui, reset_lbl)
                .text_size(12.0)
                .font_medium()
                .text_color(if reset_hov { p.ink } else { p.secondary })
                .whitespace_nowrap(),
        );

    // Recessed stage box wrapping countdown (exact inputs.rs:2954-2965)
    let stage_box = kui_ui::div(ui)
        .w_full()
        .py_pad(18.0)
        .px_pad(12.0)
        .rounded(r_surf)
        .border_1()
        .border_color(p.line.opacity(0.75))
        .bg(p.stage.opacity(0.55))
        .flex_row()
        .justify_center()
        .child(cd_el);

    let card = kui_ui::div(ui)
        .w_full()
        .max_w(500.0)
        .p(22.0)
        .rounded(r_surf)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .flex_col()
        .items_start()
        .gap(18.0)
        .child(
            kui_ui::div(ui)
                .w_full()
                .flex_col()
                .items_start()
                .gap(4.0)
                .child(
                    kui_ui::div(ui)
                        .flex_row()
                        .items_center()
                        .gap(6.0)
                        .child(kui_ui::div(ui).flex_none().size(6.0).rounded_full().bg(p.success))
                        .child(
                            kui_ui::text_el(
                                ui,
                                kui::tr(
                                    ui,
                                    "Tue, Dec 1 · 10:00 AM PT · Streamed online",
                                    "12 月 1 日周二 · 10:00 PT · 线上直播",
                                ),
                            )
                            .text_size(12.0)
                            .text_color(p.secondary),
                        ),
                )
                .child(
                    kui_ui::text_el(ui, kui::tr(ui, "KUI 2.0 keynote", "KUI 2.0 主题演讲"))
                        .text_size(18.0)
                        .font_semibold()
                        .text_color(p.ink),
                ),
        )
        .child(stage_box)
        .child(sched_box)
        .child(
            kui_ui::div(ui)
                .w_full()
                .pt(4.0)
                .flex_row()
                .flex_wrap()
                .items_center()
                .justify_between()
                .gap(8.0)
                .child(btn_skip)
                .child(btn_reset),
        );

    return kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .child(card);
}
