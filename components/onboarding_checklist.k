// Expand tasks and update completion independently of the disclosure state.
// Direct pure-K port of upstream KUI `registry/src/components/onboarding_checklist.rs`
// and `apps/story/src/family_story/insights.rs` ("onboarding-checklist").

namespace kui_onboarding_checklist;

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
import engine.text;
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;

struct ChecklistItem {
    title: u8[..128] = [],
    description: u8[..256] = [],
    action: u8[..64] = [],
    done: bool = false,
}

struct TaskChanged {
    index: i64 = -1,
    done: bool = false,
}

fn item(title: const u8[:], description: const u8[:], action: const u8[:], done: bool = false) -> ChecklistItem {
    var t: u8[..128] = [];
    let tn = min(title.len, 128);
    if tn > 0 { t.append(title[0..tn]); }
    var d: u8[..256] = [];
    let dn = min(description.len, 256);
    if dn > 0 { d.append(description[0..dn]); }
    var a: u8[..64] = [];
    let an = min(action.len, 64);
    if an > 0 { a.append(action[0..an]); }
    return ChecklistItem { title: t, description: d, action: a, done: done };
}

struct SetupChecklist {
    id: u8[..96],
    heading: u8[..160],
    tasks: ChecklistItem[>..],
}

fn new(id: const u8[:], heading: const u8[:], tasks: const ChecklistItem[:]) -> SetupChecklist {
    var cid: u8[..96] = [];
    let cn = min(id.len, 96);
    if cn > 0 { cid.append(id[0..cn]); }
    var h: u8[..160] = [];
    let hn = min(heading.len, 160);
    if hn > 0 { h.append(heading[0..hn]); }
    var dst: ChecklistItem[>..] = [];
    dst.resize(tasks.len, ChecklistItem {});
    var i: i64 = 0;
    while i < tasks.len {
        dst[i] = tasks[i];
        i += 1;
    }
    return SetupChecklist { id: cid, heading: h, tasks: dst };
}

// Exact Rust glyph::countdown_ring (r = 9.375/24 * s, sw = 2.625/24 * s, 64 segs, track ink 0.22).
fn countdown_ring_exact(ui: kui_ui::Ui&, side: f32, fraction: f32, ink: kgpui::Hsla) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let cx = side * 0.5;
    let cy = side * 0.5;
    let r = (9.375 / 24.0) * side;
    let sw = (2.625 / 24.0) * side;
    pb.add_circle(cx, cy, r, 64);
    pb.stroke_into(dl, sw, ink.opacity(0.22), true);
    let f = kui_ui::clamp01(fraction);
    if f > 0.002 {
        pb.reset();
        let a0 = -(PI as f32) * 0.5;
        pb.add_arc(cx, cy, r, a0, a0 + f * TAU, 64);
        pb.stroke_into(dl, sw, ink, true);
    }
    kui_ui::canvas_el(ui, side, side, dl.vertices)
}

// Exact Rust nav::Fold height-clipping + -6*(1-a) slide + opacity wrapper.
fn fold_wrap(
    ui: kui_ui::Ui&,
    measure_eid: u64,
    frac: f32,
    estimate: f32,
    child_el: kui_ui::El,
) -> kui_ui::El {
    let a = kui_ui::clamp01(frac);
    var measured = estimate;
    let prev_b = ui.bounds_of(measure_eid);
    {
        let mst .= ui.state_of(measure_eid);
        if prev_b.size.height > 0.5 {
            mst.float_val = prev_b.size.height;
        }
        if mst.float_val > 0.5 {
            measured = mst.float_val;
        }
    }
    var outer = kui_ui::div(ui).w_full().flex_col().flex_none();
    if a < 0.999 {
        outer = outer.h(measured * a).overflow_hidden();
    }
    outer.child(
        kui_ui::div(ui)
            .id_u64(measure_eid)
            .w_full()
            .relative()
            .top(-6.0 * (1.0 - a))
            .opacity(a)
            .flex_col()
            .flex_none()
            .child(child_el)
    )
}

fn struck_label(ui: kui_ui::Ui&, text: const u8[:], col: kgpui::Hsla, strike: bool) -> kui_ui::El {
    var box = kui_ui::div(ui)
        .relative()
        .flex_row()
        .items_center()
        .child(
            kui_ui::text_el(ui, text)
                .text_size(14.0)
                .line_height(19.6)
                .font_medium()
                .text_color(col)
        );
    if strike {
        box = box.child(
            kui_ui::div(ui)
                .absolute()
                .left(0.0)
                .top(9.5)
                .w_full()
                .h(1.0)
                .bg(col)
        );
    }
    box
}

fn render_with_event(ctrl: const SetupChecklist&, ui: kui_ui::Ui&) -> kui_ui::El, bool, TaskChanged {
    let p = kui::paint_get();
    let r_surf = kui::surface_radius();
    let reduced = kui::disabled_motion() || ui.reduced_motion;
    let n = ctrl.tasks.len;

    let root_eid = kui_ui::eid_hash(ctrl.id);
    let fold_btn_eid = kui_ui::eid_child(root_eid, "fold");
    let arch_btn_eid = kui_ui::eid_child(root_eid, "completed");

    var body_open = true;
    var expanded: i64 = -1;
    {
        let st .= ui.state_of(root_eid);
        if !st.initialized {
            st.initialized = true;
            st.bool_val = true;
            var init_exp: i64 = -1;
            var init_done: i64 = 0;
            var i: i64 = 0;
            while i < n {
                if ctrl.tasks[i].done {
                    init_done += 1;
                } else if init_exp < 0 {
                    init_exp = i;
                }
                i += 1;
            }
            st.int_val = init_exp;
            let init_ratio: f32 = if n > 0 { (init_done as f32) / n } else { 0.0 };
            st.primary_slide = kui_ui::slide_new(init_ratio);
            st.secondary_slide = kui_ui::slide_new(1.0);
        }
        body_open = st.bool_val;
        expanded = st.int_val;
    }

    if ui.was_clicked(fold_btn_eid) {
        body_open = !body_open;
        {
            let st .= ui.state_of(root_eid);
            st.bool_val = body_open;
            st.secondary_slide.duration(if body_open { 1.0 } else { 0.0 }, if body_open { 0.4 } else { 0.34 }, reduced);
        }
        ui.request_animation_frame();
    }

    var done_flags: bool[>..] = [];
    var settled_flags: bool[>..] = [];
    var ri: i64 = 0;
    while ri < n {
        let teid = kui_ui::eid_index(kui_ui::eid_child(root_eid, "task-state"), ri);
        var is_done = ctrl.tasks[ri].done;
        var is_settled = ctrl.tasks[ri].done;
        {
            let st .= ui.state_of(teid);
            if !st.initialized {
                st.initialized = true;
                st.bool_val = is_done;
                st.int_val = if is_done { 1 } else { 0 };
                st.primary_slide = kui_ui::slide_new(if is_done { 1.0 } else { 0.0 });
                st.secondary_slide = kui_ui::slide_new(if expanded == ri { 1.0 } else { 0.0 });
                st.hover_slide = kui_ui::slide_new(if is_done { 0.0 } else { 1.0 });
            } else {
                is_done = st.bool_val;
                is_settled = st.int_val != 0;
            }
        }
        done_flags.push(is_done);
        settled_flags.push(is_settled);
        ri += 1;
    }

    var toggled_idx: i64 = -1;
    var toggled_to = false;
    var exp_changed = false;
    var ci: i64 = 0;
    while ci < n {
        let cmp_eid = kui_ui::eid_index(kui_ui::eid_child(root_eid, "complete"), ci);
        let exp_eid = kui_ui::eid_index(kui_ui::eid_child(root_eid, "explain"), ci);
        let fin_eid = kui_ui::eid_index(kui_ui::eid_child(root_eid, "finish"), ci);
        let undo_eid = kui_ui::eid_index(kui_ui::eid_child(root_eid, "undo"), ci);

        if ui.was_clicked(cmp_eid) || ui.was_clicked(undo_eid) {
            toggled_idx = ci;
            toggled_to = !done_flags[ci];
        } else if ui.was_clicked(fin_eid) && !done_flags[ci] {
            toggled_idx = ci;
            toggled_to = true;
        } else if ui.was_clicked(exp_eid) {
            expanded = if expanded == ci { -1 } else { ci };
            exp_changed = true;
        }
        ci += 1;
    }

    var emitted = false;
    var ev = TaskChanged {};
    if toggled_idx >= 0 {
        emitted = true;
        ev = TaskChanged { index: toggled_idx, done: toggled_to };
        done_flags[toggled_idx] = toggled_to;
        if !toggled_to {
            settled_flags[toggled_idx] = false;
            expanded = toggled_idx;
            exp_changed = true;
        }
        let teid = kui_ui::eid_index(kui_ui::eid_child(root_eid, "task-state"), toggled_idx);
        {
            let st .= ui.state_of(teid);
            st.bool_val = toggled_to;
            st.primary_slide.duration(if toggled_to { 1.0 } else { 0.0 }, 0.26, reduced);
            if toggled_to {
                st.clock.restart(false);
            } else {
                st.int_val = 0;
                st.hover_slide.duration(1.0, 0.4, reduced);
            }
        }
        ui.request_animation_frame();
    }

    // Rust waits 720ms before archiving completed rows even when reduced motion is enabled.
    var si: i64 = 0;
    while si < n {
        if done_flags[si] && !settled_flags[si] {
            let teid = kui_ui::eid_index(kui_ui::eid_child(root_eid, "task-state"), si);
            {
                let st .= ui.state_of(teid);
                let elapsed = st.clock.age(false);
                if elapsed >= 0.72 {
                    st.int_val = 1;
                    st.hover_slide.duration(0.0, 0.32, reduced);
                    settled_flags[si] = true;
                    if expanded == si {
                        var next_open: i64 = -1;
                        var nj: i64 = 0;
                        while nj < n {
                            if !done_flags[nj] && next_open < 0 { next_open = nj; }
                            nj += 1;
                        }
                        expanded = next_open;
                        exp_changed = true;
                    }
                    ui.request_animation_frame();
                } else {
                    ui.request_animation_frame();
                }
            }
        }
        si += 1;
    }

    if exp_changed {
        var ei: i64 = 0;
        while ei < n {
            let teid = kui_ui::eid_index(kui_ui::eid_child(root_eid, "task-state"), ei);
            let is_open = expanded == ei;
            {
                let st .= ui.state_of(teid);
                st.secondary_slide.duration(if is_open { 1.0 } else { 0.0 }, if is_open { 0.4 } else { 0.32 }, reduced);
            }
            ei += 1;
        }
        ui.request_animation_frame();
    }

    var done_count: i64 = 0;
    var archived_count: i64 = 0;
    var di: i64 = 0;
    while di < n {
        if done_flags[di] { done_count += 1; }
        if settled_flags[di] { archived_count += 1; }
        di += 1;
    }
    let ratio_target: f32 = if n > 0 { (done_count as f32) / n } else { 0.0 };

    var ratio_shown: f32 = ratio_target;
    var body_frac: f32 = 1.0;
    {
        let st .= ui.state_of(root_eid);
        st.int_val = expanded;
        if abs(st.primary_slide.to - ratio_target) > 0.001 {
            st.primary_slide.duration(ratio_target, 0.42, reduced);
        }
        let rv, r_act = st.primary_slide.value(reduced);
        ratio_shown = kui_ui::clamp01(rv);
        if r_act { ui.request_animation_frame(); }
        let bv, b_act = st.secondary_slide.value(reduced);
        body_frac = kui_ui::clamp01(bv);
        if b_act { ui.request_animation_frame(); }
    }

    var archive_open = false;
    var archive_frac: f32 = 0.0;
    {
        let st .= ui.state_of(arch_btn_eid);
        if !st.initialized {
            st.initialized = true;
            st.bool_val = false;
            st.primary_slide = kui_ui::slide_new(0.0);
        }
        if ui.was_clicked(arch_btn_eid) {
            st.bool_val = !st.bool_val;
            st.primary_slide.duration(if st.bool_val { 1.0 } else { 0.0 }, if st.bool_val { 0.4 } else { 0.32 }, reduced);
            ui.request_animation_frame();
        }
        archive_open = st.bool_val;
        let av, a_act = st.primary_slide.value(reduced);
        archive_frac = kui_ui::clamp01(av);
        if a_act { ui.request_animation_frame(); }
    }

    var prog_txt: u8[>..] = [];
    format(prog_txt, done_count, "/", n, " ", kui::tr(ui, "complete", "已完成"));

    let fold_label = if body_open { kui::tr(ui, "Hide", "收起") } else { kui::tr(ui, "Show", "显示") };
    var fold_btn = kui_ui::div(ui)
        .id_u64(fold_btn_eid)
        .role(kgpui::Role.Button)
        .aria_label(fold_label)
        .expanded(body_open)
        .tab_index(0)
        .flex_none()
        .h(34.0)
        .px_pad(12.0)
        .rounded(r_surf)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .hover_bg(p.hover)
        .cursor_pointer()
        .focus_ring(p.focus)
        .flex_row()
        .items_center()
        .justify_center()
        .child(
            kui_ui::text_el(ui, fold_label)
                .text_size(14.0)
                .line_height(19.6)
                .font_medium()
                .text_color(p.ink)
                .whitespace_nowrap()
        );
    if ui.control_pressed(fold_btn_eid) { fold_btn = fold_btn.opacity(0.74); }

    let top_header = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(
            kui_ui::div(ui)
                .flex_1()
                .min_w(0.0)
                .flex_row()
                .items_center()
                .gap(8.0)
                .child(
                    kui_ui::div(ui)
                        .flex_none()
                        .child(countdown_ring_exact(ui, 36.0, ratio_shown, p.ink))
                )
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w(0.0)
                        .flex_col()
                        .child(
                            kui_ui::text_el(ui, ctrl.heading)
                                .text_size(15.0)
                                .line_height(20.0)
                                .font_semibold()
                                .text_color(p.ink)
                        )
                        .child(
                            kui_ui::text_el(ui, prog_txt)
                                .text_size(12.0)
                                .line_height(17.0)
                                .text_color(p.secondary)
                        )
                )
        )
        .child(fold_btn);

    var card = kui_ui::div(ui)
        .id(ctrl.id)
        .w_full()
        .max_w(450.0)
        .p(16.0)
        .rounded(r_surf)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .flex_col()
        .gap(0.0)
        .child(top_header);

    if body_open || body_frac > 0.001 {
        var items = kui_ui::div(ui)
            .w_full()
            .pt(8.0)
            .flex_col()
            .gap(0.0);

        var ti: i64 = 0;
        while ti < n {
            let teid = kui_ui::eid_index(kui_ui::eid_child(root_eid, "task-state"), ti);
            var comp_f: f32 = 0.0;
            var det_f: f32 = 0.0;
            var list_f: f32 = 1.0;
            {
                let st .= ui.state_of(teid);
                let cv, c_act = st.primary_slide.value(reduced);
                let dv, d_act = st.secondary_slide.value(reduced);
                let lv, l_act = st.hover_slide.value(reduced);
                comp_f = kui_ui::clamp01(cv);
                det_f = kui_ui::clamp01(dv);
                list_f = kui_ui::clamp01(lv);
                if c_act || d_act || l_act { ui.request_animation_frame(); }
            }
            if settled_flags[ti] && list_f < 0.001 {
                ti += 1;
                continue;
            }

            let cmp_eid = kui_ui::eid_index(kui_ui::eid_child(root_eid, "complete"), ti);
            let exp_eid = kui_ui::eid_index(kui_ui::eid_child(root_eid, "explain"), ti);
            let fin_eid = kui_ui::eid_index(kui_ui::eid_child(root_eid, "finish"), ti);

            let box_sz = 12.0 + 8.0 * comp_f;
            var mark = kui_ui::div(ui)
                .relative()
                .flex_none()
                .size(20.0)
                .rounded(r_surf)
                .border_1()
                .border_color(p.line)
                .flex_row()
                .items_center()
                .justify_center()
                .child(
                    kui_ui::div(ui)
                        .absolute()
                        .left((20.0 - box_sz) * 0.5)
                        .top((20.0 - box_sz) * 0.5)
                        .size(box_sz)
                        .rounded(r_surf)
                        .bg(p.ink.opacity(comp_f))
                );
            if comp_f > 0.001 {
                mark = mark.child(
                    kui_ui::div(ui)
                        .relative()
                        .child(kui::glyph_reveal(ui, kui::Glyph.Check, 14.0, p.neutral_inverse, comp_f))
                );
            }

            let is_done = done_flags[ti];
            var cmp_btn = kui_ui::div(ui)
                .id_u64(cmp_eid)
                .role(kgpui::Role.Button)
                .aria_label(ctrl.tasks[ti].title)
                .tab_index(0)
                .flex_none()
                .size(34.0)
                .rounded(r_surf)
                .bg(p.panel)
                .hover_bg(p.hover)
                .cursor_pointer()
                .focus_ring(p.focus)
                .flex_row()
                .items_center()
                .justify_center()
                .child(mark);
            if ui.control_pressed(cmp_eid) { cmp_btn = cmp_btn.opacity(0.74); }

            var exp_btn = kui_ui::div(ui)
                .id_u64(exp_eid)
                .role(kgpui::Role.Button)
                .aria_label(ctrl.tasks[ti].title)
                .expanded(expanded == ti)
                .tab_index(0)
                .flex_1()
                .min_w(0.0)
                .h(34.0)
                .px_pad(12.0)
                .rounded(r_surf)
                .bg(p.panel)
                .hover_bg(p.hover)
                .cursor_pointer()
                .focus_ring(p.focus)
                .flex_row()
                .items_center()
                .child(struck_label(ui, ctrl.tasks[ti].title, if is_done { p.secondary } else { p.ink }, is_done));
            if ui.control_pressed(exp_eid) { exp_btn = exp_btn.opacity(0.74); }

            let row_hdr = kui_ui::div(ui)
                .w_full()
                .flex_row()
                .items_center()
                .gap(8.0)
                .child(cmp_btn)
                .child(exp_btn);

            var task_block = kui_ui::div(ui)
                .w_full()
                .flex_col()
                .child(row_hdr);

            if expanded == ti || det_f > 0.001 {
                var act_btn = kui_ui::div(ui)
                    .id_u64(fin_eid)
                    .role(kgpui::Role.Button)
                    .aria_label(ctrl.tasks[ti].action)
                    .tab_index(0)
                    .flex_none()
                    .h(34.0)
                    .px_pad(12.0)
                    .rounded(r_surf)
                    .border_1()
                    .border_color(p.line)
                    .bg(p.panel)
                    .hover_bg(p.hover)
                    .cursor_pointer()
                    .focus_ring(p.focus)
                    .flex_row()
                    .items_center()
                    .justify_center()
                    .child(
                        kui_ui::text_el(ui, ctrl.tasks[ti].action)
                            .text_size(14.0)
                            .line_height(19.6)
                            .font_medium()
                            .text_color(p.ink)
                            .whitespace_nowrap()
                    );
                if ui.control_pressed(fin_eid) { act_btn = act_btn.opacity(0.74); }

                let det_body = kui_ui::div(ui)
                    .ml(16.0)
                    .pl(16.0)
                    .py_pad(4.0)
                    .flex_col()
                    .items_start()
                    .gap(8.0)
                    .child(
                        kui_ui::text_el(ui, ctrl.tasks[ti].description)
                            .text_size(12.0)
                            .line_height(17.0)
                            .text_color(p.secondary)
                    )
                    .child(act_btn);
                let det_meas = kui_ui::eid_index(kui_ui::eid_child(root_eid, "det-meas"), ti);
                task_block = task_block.child(fold_wrap(ui, det_meas, det_f, 68.0, det_body));
            }

            let list_meas = kui_ui::eid_index(kui_ui::eid_child(root_eid, "list-meas"), ti);
            items = items.child(fold_wrap(ui, list_meas, list_f, 42.0, task_block));
            ti += 1;
        }

        if archived_count > 0 {
            var arch_lbl: u8[>..] = [];
            format(arch_lbl, archived_count, " ", kui::tr(ui, "completed", "项已完成"));

            var arch_btn = kui_ui::div(ui)
                .id_u64(arch_btn_eid)
                .role(kgpui::Role.Button)
                .aria_label(arch_lbl)
                .expanded(archive_open)
                .tab_index(0)
                .w_full()
                .h(34.0)
                .px_pad(12.0)
                .rounded(r_surf)
                .bg(p.panel)
                .hover_bg(p.hover)
                .cursor_pointer()
                .focus_ring(p.focus)
                .flex_row()
                .items_center()
                .justify_start()
                .child(
                    kui_ui::text_el(ui, arch_lbl)
                        .text_size(14.0)
                        .line_height(19.6)
                        .font_medium()
                        .text_color(p.ink)
                );
            if ui.control_pressed(arch_btn_eid) { arch_btn = arch_btn.opacity(0.74); }
            items = items.child(arch_btn);

            if archive_open || archive_frac > 0.001 {
                var arch_list = kui_ui::div(ui)
                    .w_full()
                    .flex_col();
                var ai: i64 = 0;
                while ai < n {
                    if settled_flags[ai] {
                        let ueid = kui_ui::eid_index(kui_ui::eid_child(root_eid, "undo"), ai);
                        var ubtn = kui_ui::div(ui)
                            .id_u64(ueid)
                            .role(kgpui::Role.Button)
                            .aria_label(ctrl.tasks[ai].title)
                            .tab_index(0)
                            .w_full()
                            .h(34.0)
                            .px_pad(12.0)
                            .rounded(r_surf)
                            .bg(p.panel)
                            .hover_bg(p.hover)
                            .cursor_pointer()
                            .focus_ring(p.focus)
                            .flex_row()
                            .items_center()
                            .justify_start()
                            .child(struck_label(ui, ctrl.tasks[ai].title, p.ink, true));
                        if ui.control_pressed(ueid) { ubtn = ubtn.opacity(0.74); }
                        arch_list = arch_list.child(ubtn);
                    }
                    ai += 1;
                }
                let arch_meas = kui_ui::eid_child(root_eid, "arch-meas");
                items = items.child(fold_wrap(ui, arch_meas, archive_frac, 42.0, arch_list));
            }
        }

        let body_meas = kui_ui::eid_child(root_eid, "body-meas");
        card = card.child(fold_wrap(ui, body_meas, body_frac, 260.0, items));
    }

    return card, emitted, ev;
}

fn render(ctrl: const SetupChecklist&, ui: kui_ui::Ui&) -> kui_ui::El {
    let el, _, _ = render_with_event(ctrl, ui);
    el
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    // Exact Rust insights.rs:732-765 task descriptions
    var tasks: ChecklistItem[>..] = [];
    tasks.push(item(
        kui::tr(ui, "Invite your team", "邀请团队"),
        kui::tr(ui, "Send invitations to your teammates.", "向同事发送邀请。"),
        kui::tr(ui, "Send invites", "发送邀请"),
        false,
    ));
    tasks.push(item(
        kui::tr(ui, "Connect your repository", "连接仓库"),
        kui::tr(ui, "Select the repository for this workspace.", "选择工作区使用的仓库。"),
        kui::tr(ui, "Connect", "连接"),
        false,
    ));
    tasks.push(item(
        kui::tr(ui, "Enable two-factor sign-in", "启用双重验证"),
        kui::tr(ui, "Add a second way to verify your identity.", "添加第二种身份验证方式。"),
        kui::tr(ui, "Enable", "启用"),
        false,
    ));
    tasks.push(item(
        kui::tr(ui, "Create a workspace", "创建工作区"),
        kui::tr(ui, "Choose a name.", "填写名称。"),
        kui::tr(ui, "Create", "创建"),
        true,
    ));

    let cl = new(
        "onboarding-checklist-demo",
        kui::tr(ui, "Set up Northwind", "配置 Northwind"),
        tasks,
    );
    return kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .child(render(cl, ui));
}
