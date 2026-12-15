// Toast — Transient announcement with stroke-revealed check mark, hover-paused timeout, swipe-to-dismiss, and dismiss.
// Source-to-source pure-K port of KUI registry/src/components/toast.rs & family_story/insights.rs.

namespace kui_toast;

import std;
import math;
import engine.color;
import engine.geom;
import engine.draw;
import engine.path;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;

enum ToastEvent {
    None,
    Action,
    Dismissed,
}

struct Toast {
    id_str: const u8[:],
    message: const u8[:],
    description: const u8[:] = "",
    action: const u8[:] = "",
    shown: bool = true,
    in_stack: bool = false,
    stack_front: bool = true,
    timeout_secs: f32 = 0.0,
    paused: bool = false,
    retriggered: bool = false,
    // Horizontal drag-to-dismiss state
    dragging: bool = false,
    drag_offset_x: f32 = 0.0,
    drag_start_s: f64 = 0.0,
    last_tick_s: f64 = -1.0,
    remaining_s: f32 = 0.0,
    timer_armed: bool = false,
}

fn new(id: const u8[:] = "toast", message: const u8[:] = "") -> Toast {
    Toast {
        id_str: id,
        message: message,
        description: "",
        action: "",
        shown: true,
        in_stack: false,
        stack_front: true,
        timeout_secs: 0.0,
        paused: false,
        retriggered: false,
        dragging: false,
        drag_offset_x: 0.0,
        drag_start_s: 0.0,
        last_tick_s: -1.0,
        remaining_s: 0.0,
        timer_armed: false,
    }
}

fn with_description(t: Toast, desc: const u8[:]) -> Toast {
    Toast { description: desc, ..t }
}

fn with_action(t: Toast, label: const u8[:]) -> Toast {
    Toast { action: label, ..t }
}

fn with_timeout(t: Toast, secs: f32) -> Toast {
    let s = max(0.0, secs);
    Toast { timeout_secs: s, remaining_s: s, timer_armed: s > 0.0, ..t }
}

fn with_stack_chrome(t: Toast, front: bool) -> Toast {
    Toast { in_stack: true, stack_front: front, ..t }
}

fn show(t: Toast&, message: const u8[:], action: const u8[:] = "", timeout_secs: f32 = 5.0) {
    t.message = message;
    t.action = action;
    t.timeout_secs = max(0.0, timeout_secs);
    t.remaining_s = t.timeout_secs;
    t.timer_armed = t.timeout_secs > 0.0;
    t.last_tick_s = kui_ui::now_secs();
    t.shown = true;
    t.dragging = false;
    t.retriggered = true;
}

fn set_stack_chrome(t: Toast&, front: bool) {
    t.in_stack = true;
    t.stack_front = front;
}

fn set_stack_paused(t: Toast&, paused: bool) {
    t.paused = paused;
}

// Animated vector check stroke matching upstream `transformed(Glyph::Check, 16., p.success, ..., check)`.
fn check_reveal_canvas(ui: kui_ui::Ui&, size_px: f32, reveal: f32, color: kgpui::Hsla) -> kui_ui::El {
    let f = kui_ui::clamp01(reveal);
    var dl = kui_ui::DrawList { .. };
    if f > 0.01 {
        var pb = kui_ui::PathBuilder { .. };
        let s = size_px / 24.0;
        let p0x = 3.0 * s;
        let p0y = 12.0 * s;
        let p1x = 9.0 * s;
        let p1y = 18.0 * s;
        let p2x = 21.0 * s;
        let p2y = 5.0 * s;
        pb.move_to(kui_ui::point(p0x, p0y));
        let knee: f32 = 0.34;
        if f <= knee {
            let u = f / knee;
            pb.line_to(kui_ui::point(p0x + (p1x - p0x) * u, p0y + (p1y - p0y) * u));
        } else {
            pb.line_to(kui_ui::point(p1x, p1y));
            let u = (f - knee) / (1.0 - knee);
            pb.line_to(kui_ui::point(p1x + (p2x - p1x) * u, p1y + (p2y - p1y) * u));
        }
        pb.stroke_into(dl, max(1.4, 1.8 * s), color, true);
    }
    kui_ui::canvas_el(ui, size_px, size_px, dl.vertices)
}

fn render(t: Toast&, ui: kui_ui::Ui&) -> kui_ui::El, ToastEvent {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;

    let base = kui_ui::eid_hash(t.id_str);
    let surf_id = kui_ui::eid_child(base, "surface");
    let act_id = kui_ui::eid_child(base, "action");
    let close_id = kui_ui::eid_child(base, "close");
    let drag_id = kui_ui::eid_child(base, "drag");

    let now_s = kui_ui::now_secs();
    var ev = ToastEvent.None;

    if t.shown && t.action.len > 0 && ui.was_clicked(act_id) {
        t.shown = false;
        t.dragging = false;
        ev = ToastEvent.Action;
    } else if t.shown && ui.was_clicked(close_id) {
        t.shown = false;
        t.dragging = false;
        ev = ToastEvent.Dismissed;
    }

    // Horizontal swipe-to-dismiss matching toast.rs (threshold 80px or flick velocity >= 480px/s)
    var x_off: f32 = 0.0;
    var x_anim = false;
    {
        let xs .= ui.state_of(drag_id);
        if !xs.initialized {
            xs.initialized = true;
            xs.primary_slide.reset(0.0);
        }
        if t.retriggered {
            xs.primary_slide.reset(0.0);
            t.dragging = false;
        }
        if t.shown && !rm {
            let surf_b = ui.bounds_of(surf_id);
            let act_b = ui.bounds_of(act_id);
            let close_b = ui.bounds_of(close_id);
            var ei: i64 = 0;
            while ei < ui.events.len {
                let uev = ui.events[ei];
                if uev.kind == kui_ui::UiEventKind.MouseDown && uev.button == 1 {
                    let pt = kui_ui::point(uev.x, uev.y);
                    if surf_b.contains(pt) && !act_b.contains(pt) && !close_b.contains(pt) {
                        let cur_x, _ = xs.primary_slide.value(rm);
                        t.dragging = true;
                        t.drag_offset_x = uev.x - cur_x;
                        t.drag_start_s = now_s;
                    }
                } else if uev.kind == kui_ui::UiEventKind.MouseMove && t.dragging {
                    xs.primary_slide.reset(uev.x - t.drag_offset_x);
                } else if (uev.kind == kui_ui::UiEventKind.MouseUp && uev.button == 1) || uev.cancelled {
                    if t.dragging {
                        t.dragging = false;
                        let cur_x, _ = xs.primary_slide.value(rm);
                        let dt_drag = max(0.016, (now_s - t.drag_start_s) as f32);
                        if !uev.cancelled && (abs(cur_x) >= 80.0 || (abs(cur_x) > 1.0 && abs(cur_x / dt_drag) >= 480.0)) {
                            let sgn: f32 = if cur_x >= 0.0 { 1.0 } else { -1.0 };
                            xs.primary_slide.duration(sgn * 428.0, 0.30, rm);
                            t.shown = false;
                            ev = ToastEvent.Dismissed;
                        } else {
                            xs.primary_slide.duration(0.0, 0.26, rm);
                        }
                    }
                }
                ei += 1;
            }
        } else if t.dragging {
            t.dragging = false;
            xs.primary_slide.duration(0.0, 0.26, rm);
        }
        let xv, xa = xs.primary_slide.value(rm);
        x_off = xv;
        x_anim = xa;
    }

    let hovered = ui.is_hovered(surf_id) || ui.is_hovered(act_id) || ui.is_hovered(close_id);
    let paused = t.paused || hovered || t.dragging;

    var y_off: f32 = 0.0;
    var opacity: f32 = if t.shown { 1.0 } else { 0.0 };
    var check_t: f32 = if t.shown { 1.0 } else { 0.0 };
    var motion_anim = x_anim;
    var timer_active = false;

    {
        let st .= ui.state_of(base);
        if !st.initialized {
            st.initialized = true;
            st.bool_val = t.shown;
            st.primary_slide = kui_ui::slide_snappy(if t.shown { 0.0 } else { 16.0 });
            st.secondary_slide = kui_ui::slide_new(if t.shown { 1.0 } else { 0.0 });
            st.float_val = t.timeout_secs;
            st.float_val2 = now_s as f32;
            if t.shown && t.timeout_secs > 0.0 {
                t.remaining_s = t.timeout_secs;
                t.timer_armed = true;
                t.last_tick_s = now_s;
            }
        }
        if t.retriggered {
            t.retriggered = false;
            st.bool_val = true;
            st.primary_slide.reset(16.0);
            st.secondary_slide.reset(0.0);
            st.clock.restart(rm);
            st.float_val = t.timeout_secs;
            st.float_val2 = now_s as f32;
            t.remaining_s = t.timeout_secs;
            t.timer_armed = t.timeout_secs > 0.0;
            t.last_tick_s = now_s;
        } else if t.shown != st.bool_val {
            st.bool_val = t.shown;
            if t.shown {
                st.primary_slide.reset(16.0);
                st.clock.restart(rm);
                st.float_val = t.timeout_secs;
                st.float_val2 = now_s as f32;
                t.remaining_s = t.timeout_secs;
                t.timer_armed = t.timeout_secs > 0.0;
                t.last_tick_s = now_s;
            }
        }

        // Hover-paused countdown timer when timeout_secs > 0 (runs even under reduced motion!)
        let dt_f64 = if t.last_tick_s >= 0.0 { max(0.0, now_s - t.last_tick_s) } else { 0.0 };
        let dt: f32 = dt_f64 as f32;
        t.last_tick_s = now_s;
        st.float_val2 = now_s as f32;
        if t.shown && t.timeout_secs > 0.0 {
            if !t.timer_armed {
                t.timer_armed = true;
                t.remaining_s = if st.float_val > 0.0 { st.float_val } else { t.timeout_secs };
            }
            if !paused {
                let rem = max(0.0, t.remaining_s - dt);
                t.remaining_s = rem;
                st.float_val = rem;
                if rem <= 0.0 {
                    t.shown = false;
                    t.timer_armed = false;
                    st.bool_val = false;
                    ev = ToastEvent.Dismissed;
                } else {
                    timer_active = true;
                }
            }
        }

        st.primary_slide.duration(if t.shown { 0.0 } else { 8.0 }, if t.shown { 0.42 } else { 0.18 }, rm);
        st.secondary_slide.duration(if t.shown { 1.0 } else { 0.0 }, if t.shown { 0.24 } else { 0.18 }, rm);
        let yv, ya = st.primary_slide.value(rm);
        let ov, oa = st.secondary_slide.value(rm);
        let age, ca = st.clock.time(0.36, rm);
        y_off = yv;
        opacity = kui_ui::clamp01(ov);
        check_t = if rm || st.clock.start_secs < 0.0 {
            if t.shown { 1.0 } else { 0.0 }
        } else {
            kui_ui::ease((age - 0.12) / 0.24)
        };
        if ya || oa || ca { motion_anim = true; }
    }
    if timer_active || (motion_anim && !rm) { ui.request_animation_frame(); }

    let max_toast_w = min(360.0, max(240.0, ui.viewport_w - 16.0));
    var root = kui_ui::div(ui)
        .id_u64(base)
        .w_full().max_w(max_toast_w)
        .flex_col();

    if t.shown || opacity > 0.001 {
        var text_col = kui_ui::div(ui).flex_1().min_w(0.0).flex_col().gap(4.0)
            .child(kui_ui::text_el(ui, t.message).text_size(14.0).font_medium().text_color(p.ink));
        if t.description.len > 0 {
            text_col = text_col.child(
                kui_ui::text_el(ui, t.description).text_size(12.0).line_height(17.0).text_color(p.secondary)
            );
        }

        var row = kui_ui::div(ui)
            .id_u64(surf_id)
            .role(kgpui::Role.Status)
            .aria_label(t.message)
            .relative().top(y_off).left(x_off).opacity(opacity)
            .w_full().min_h(76.0).max_w(max_toast_w)
            .bg(p.panel).rounded(r)
            .border_1().border_color(p.line)
            .flex_row().items_center().gap(8.0);

        if t.in_stack {
            row = row.pt(12.0).pr(12.0).pb(12.0).pl(16.0);
        } else {
            row = row.p(16.0);
        }
        if t.in_stack && t.stack_front {
            row = row.shadow_lg();
        } else {
            row = row.shadow_sm();
        }

        row = row
            .child(
                kui_ui::div(ui)
                    .size(28.0).flex_none().rounded_full()
                    .bg(p.success.opacity(0.12))
                    .flex_row().items_center().justify_center()
                    .child(check_reveal_canvas(ui, 16.0, check_t, p.success))
            )
            .child(text_col);

        if t.action.len > 0 {
            row = row.child(
                kui_ui::div(ui)
                    .id_u64(act_id)
                    .role(kgpui::Role.Button)
                    .aria_label(t.action)
                    .tab_index(0)
                    .flex_none().h(32.0).px_pad(10.0).rounded(r)
                    .bg(p.panel).hover_bg(p.hover)
                    .border_1().border_color(p.line)
                    .flex_row().items_center().justify_center()
                    .cursor_pointer().focus_ring(p.focus)
                    .child(kui_ui::text_el(ui, t.action).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap())
            );
        }

        let dismiss_lbl = kui::tr(ui, "Dismiss", "关闭");
        row = row.child(
            kui_ui::div(ui)
                .id_u64(close_id)
                .role(kgpui::Role.Button)
                .aria_label(dismiss_lbl)
                .tab_index(0)
                .flex_none().size(28.0).rounded(8.0)
                .hover_bg(p.tray)
                .flex_row().items_center().justify_center()
                .cursor_pointer().focus_ring(p.focus)
                .child(kui::glyph_icon(ui, kui::Glyph.Close, 14.0, p.secondary))
        );

        root = root.child(row);
    }

    return root, ev;
}

var g_toast_demo: Toast = Toast { id_str: "toast-demo", message: "Draft saved", .. };
var g_toast_undone: bool = false;

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let sid = kui_ui::eid_hash("demo:toast");
    let trig_id = kui_ui::eid_child(sid, "save-draft");

    if ui.begin_demo("demo:toast", false) {
        g_toast_demo = new("toast-demo", "Draft saved");
        g_toast_demo.shown = true;
        g_toast_demo.timeout_secs = 0.0;
        g_toast_undone = false;
    }

    let msg = kui::tr(ui, "Draft saved", "草稿已保存");
    g_toast_demo.message = msg;
    g_toast_demo.description = kui::tr(ui, "Your work is ready to continue later.", "草稿已保存，可稍后继续。");

    if ui.was_clicked(trig_id) {
        g_toast_undone = false;
        g_toast_demo.show(msg, "", 5.0);
    }

    let toast_el, ev = g_toast_demo.render(ui);
    if ev == ToastEvent.Action {
        g_toast_undone = true;
    }

    let save_lbl = kui::tr(ui, "Save a draft", "保存草稿");
    var root = kui_ui::div(ui)
        .w_full().max_w(min(380.0, max(260.0, ui.viewport_w - 16.0)))
        .flex_col().items_center().gap(16.0)
        .child(
            kui_ui::div(ui)
                .w_full().min_h(92.0)
                .flex_col().items_center().justify_center()
                .child(toast_el)
        )
        .child(
            kui_ui::div(ui)
                .id_u64(trig_id)
                .role(kgpui::Role.Button)
                .aria_label(save_lbl)
                .tab_index(0)
                .h(34.0).px_pad(14.0).rounded(r)
                .bg(p.panel).hover_bg(p.hover)
                .border_1().border_color(p.line)
                .flex_row().items_center().justify_center()
                .cursor_pointer().focus_ring(p.focus)
                .child(kui_ui::text_el(ui, save_lbl).text_size(14.0).font_medium().text_color(p.ink).whitespace_nowrap())
        );

    if g_toast_undone {
        root = root.child(
            kui_ui::text_el(ui, kui::tr(ui, "Save undone", "已撤销保存"))
                .text_size(12.0).text_color(p.secondary)
        );
    }

    root
}
