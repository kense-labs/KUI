// ToastStack — Host-controlled notification stack composing real `Toast` entries with
// collapsed depth tucking, hover/focus expansion, hover-paused timeouts, swipe-to-dismiss, and Escape.
// Source-to-source pure-K port of KUI registry/src/components/toast_stack.rs & extra_story/media.rs.

namespace kui_toast_stack;

import std;
import math;
import kgpui;
import engine.color;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;
import components.toast;

struct ToastId {
    value: u64 = 0,
}

struct StackToastEvent {
    has_event: bool = false,
    id: ToastId = ToastId {},
    event: kui_toast::ToastEvent = kui_toast::ToastEvent.None,
}

struct StackEntry {
    id: ToastId = ToastId {},
    id_buf: u8[..40] = [],
    msg_buf: u8[..160] = [],
    act_buf: u8[..48] = [],
    toast: kui_toast::Toast = kui_toast::Toast { id_str: "", message: "", .. },
}

struct ToastStack {
    id_str: const u8[:] = "toast-stack",
    label: const u8[:] = "Notifications",
    next_id: u64 = 0,
    limit: i64 = 12,
    expanded: kui_ui::Slide = kui_ui::Slide {},
    is_expanded: bool = false,
    hovered: bool = false,
    focused: bool = false,
    last_event: StackToastEvent = StackToastEvent {},
    entries: StackEntry[>..] = [],
}

fn new(label: const u8[:] = "Notifications", id: const u8[:] = "toast-stack") -> ToastStack {
    ToastStack {
        id_str: id,
        label: label,
        next_id: 0,
        limit: 12,
        expanded: kui_ui::slide_new(0.0),
        is_expanded: false,
        hovered: false,
        focused: false,
        ..
    }
}

fn with_limit(st: ToastStack&, lim: i64) {
    st.limit = max(1, lim);
}

fn count(st: const ToastStack&) -> i64 { st.entries.len }
fn is_empty(st: const ToastStack&) -> bool { st.entries.len == 0 }

fn stack_span(count: i64, expanded: f32) -> f32 {
    if count <= 0 { return 0.0; }
    let n: f32 = count;
    let collapsed = 76.0 + 14.0 * (n - 1.0);
    let open = 76.0 * n + 12.0 * (n - 1.0);
    collapsed + (open - collapsed) * expanded
}

fn fill_capped160(dst: u8[..160]&, src: const u8[:]) {
    dst.resize(0);
    let n = min(160, src.len);
    if n > 0 { dst.append(src[0..n]); }
}

fn fill_capped48(dst: u8[..48]&, src: const u8[:]) {
    dst.resize(0);
    let n = min(48, src.len);
    if n > 0 { dst.append(src[0..n]); }
}

fn remove_entry_at(entries: StackEntry[>..]&, idx: i64) {
    if idx < 0 || idx >= entries.len { return; }
    var i = idx;
    while i + 1 < entries.len {
        entries[i] = entries[i + 1];
        i += 1;
    }
    entries.resize(entries.len - 1, StackEntry {});
}

fn push(
    st: ToastStack&,
    message: const u8[:],
    action: const u8[:] = "",
    timeout_secs: f32 = 5.0,
) -> ToastId {
    st.next_id += 1;
    let tid = ToastId { value: st.next_id };
    if st.entries.len >= st.limit {
        remove_entry_at(st.entries, 0);
    }
    var entry = StackEntry { id: tid, .. };
    format(entry.id_buf, st.id_str, "-t-", tid.value);
    fill_capped160(entry.msg_buf, message);
    fill_capped48(entry.act_buf, action);
    entry.toast = kui_toast::new("", "");
    entry.toast.set_stack_chrome(true);
    entry.toast.set_stack_paused(st.is_expanded);
    entry.toast.show("", "", timeout_secs);
    st.entries.push(entry);
    tid
}

fn update(
    st: ToastStack&,
    id: ToastId,
    message: const u8[:],
    action: const u8[:] = "",
    timeout_secs: f32 = 5.0,
) -> bool {
    var i: i64 = 0;
    while i < st.entries.len {
        if st.entries[i].id.value == id.value {
            fill_capped160(st.entries[i].msg_buf, message);
            fill_capped48(st.entries[i].act_buf, action);
            st.entries[i].toast.show("", "", timeout_secs);
            return true;
        }
        i += 1;
    }
    false
}

fn dismiss(st: ToastStack&, id: ToastId) -> bool {
    var i: i64 = 0;
    while i < st.entries.len {
        if st.entries[i].id.value == id.value {
            remove_entry_at(st.entries, i);
            st.last_event = StackToastEvent {
                has_event: true,
                id: id,
                event: kui_toast::ToastEvent.Dismissed,
            };
            return true;
        }
        i += 1;
    }
    false
}

fn clear(st: ToastStack&) {
    st.entries.resize(0, StackEntry {});
}

fn sync_expanded(st: ToastStack&, rm: bool) {
    let want = st.hovered || st.focused;
    if st.is_expanded == want { return; }
    st.is_expanded = want;
    st.expanded.duration(if want { 1.0 } else { 0.0 }, 0.42, rm);
    var i: i64 = 0;
    while i < st.entries.len {
        st.entries[i].toast.set_stack_paused(want);
        i += 1;
    }
}

fn render_stack(st: ToastStack&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let stack_id = kui_ui::eid_hash(st.id_str);
    st.last_event = StackToastEvent {};

    // Detect hover & focus across stack container and all visible child Toast controls.
    let sb = ui.bounds_of(stack_id);
    var hov = ui.is_hovered(stack_id) || (sb.size.width > 0.0 && sb.size.height > 0.0 && sb.contains(ui.mouse_pos));
    var foc = ui.is_focused(stack_id);

    let vis_n_pre = min(st.entries.len, 3);
    var pi: i64 = 0;
    while pi < vis_n_pre {
        let e_idx = st.entries.len - 1 - pi;
        let t_base = kui_ui::eid_hash(st.entries[e_idx].id_buf);
        let t_surf = kui_ui::eid_child(t_base, "surface");
        let t_act = kui_ui::eid_child(t_base, "action");
        let t_close = kui_ui::eid_child(t_base, "close");
        if ui.is_hovered(t_base) || ui.is_hovered(t_surf) || ui.is_hovered(t_act) || ui.is_hovered(t_close) {
            hov = true;
        }
        if ui.is_focused(t_base) || ui.is_focused(t_surf) || ui.is_focused(t_act) || ui.is_focused(t_close) {
            foc = true;
        }
        pi += 1;
    }
    st.hovered = hov;
    st.focused = foc;
    st.sync_expanded(rm);

    // Escape dismisses newest toast when stack or any child is focused (or Escape while non-empty & focused).
    if foc && st.entries.len > 0 && ui.key_pressed_named("Escape") {
        let newest_id = st.entries[st.entries.len - 1].id;
        st.dismiss(newest_id);
    }

    let exp_raw, exp_anim = st.expanded.value(rm);
    let expanded = kui_ui::clamp01(exp_raw);
    if exp_anim && !rm { ui.request_animation_frame(); }

    // Render top `n = min(len, 3)` visible toasts via `kui_toast::render`, collecting events.
    let n = min(st.entries.len, 3);
    var rendered_els: kui_ui::El[..3] = [];
    var rendered_depths: i64[..3] = [];
    var dismissed_ids: u64[..3] = [];
    var dismissed_evs: kui_toast::ToastEvent[..3] = [];

    // Render back-to-front (depth = n-1 down to 0)
    var rev: i64 = n - 1;
    while rev >= 0 {
        let depth = rev;
        let e_idx = st.entries.len - 1 - depth;
        let front = depth == 0 || expanded > 0.5;
        // Render via local copy and copy back only scalar fields so `st.entries`
        // never retains self-referential slices.
        var tmp_toast = st.entries[e_idx].toast;
        tmp_toast.id_str = st.entries[e_idx].id_buf;
        tmp_toast.message = st.entries[e_idx].msg_buf;
        tmp_toast.action = st.entries[e_idx].act_buf;
        tmp_toast.set_stack_chrome(front);
        tmp_toast.set_stack_paused(st.is_expanded);

        let t_el, t_ev = tmp_toast.render(ui);
        st.entries[e_idx].toast.shown = tmp_toast.shown;
        st.entries[e_idx].toast.in_stack = tmp_toast.in_stack;
        st.entries[e_idx].toast.stack_front = tmp_toast.stack_front;
        st.entries[e_idx].toast.timeout_secs = tmp_toast.timeout_secs;
        st.entries[e_idx].toast.paused = tmp_toast.paused;
        st.entries[e_idx].toast.retriggered = tmp_toast.retriggered;
        st.entries[e_idx].toast.dragging = tmp_toast.dragging;
        st.entries[e_idx].toast.drag_offset_x = tmp_toast.drag_offset_x;
        st.entries[e_idx].toast.drag_start_s = tmp_toast.drag_start_s;
        st.entries[e_idx].toast.last_tick_s = tmp_toast.last_tick_s;
        st.entries[e_idx].toast.remaining_s = tmp_toast.remaining_s;
        st.entries[e_idx].toast.timer_armed = tmp_toast.timer_armed;
        if t_ev != kui_toast::ToastEvent.None {
            if dismissed_ids.len < 3 {
                dismissed_ids.push(st.entries[e_idx].id.value);
                dismissed_evs.push(t_ev);
            }
        } else {
            rendered_els.push(t_el);
            rendered_depths.push(depth);
        }
        rev -= 1;
    }

    // Remove dismissed / actioned entries by stable ID
    var di: i64 = 0;
    while di < dismissed_ids.len {
        let target_id = dismissed_ids[di];
        var fi: i64 = 0;
        while fi < st.entries.len {
            if st.entries[fi].id.value == target_id {
                remove_entry_at(st.entries, fi);
                st.last_event = StackToastEvent {
                    has_event: true,
                    id: ToastId { value: target_id },
                    event: dismissed_evs[di],
                };
                break;
            }
            fi += 1;
        }
        di += 1;
    }

    let final_n = min(st.entries.len, 3);
    let height = stack_span(final_n, expanded);
    let stack_w = min(360.0, max(240.0, ui.viewport_w - 40.0));

    var stack = kui_ui::div(ui)
        .id_u64(stack_id)
        .role(kgpui::Role.Region)
        .aria_label(st.label)
        .tab_index(0)
        .relative()
        .w(stack_w)
        .max_w(360.0)
        .h(height)
        .text_color(p.ink)
        .focus_ring(p.focus);

    var ri: i64 = 0;
    while ri < rendered_els.len {
        let depth = rendered_depths[ri];
        let tuck: f32 = 1.0 - expanded;
        let scale: f32 = 1.0 - 0.05 * depth * tuck;
        let bottom_px: f32 = depth * (14.0 * tuck + (76.0 + 12.0) * expanded);
        let inset_px: f32 = (1.0 - scale) * 0.5 * stack_w;
        stack = stack.child(
            kui_ui::div(ui)
                .absolute()
                .bottom(bottom_px)
                .left(inset_px)
                .right(inset_px)
                .child(rendered_els[ri])
        );
        ri += 1;
    }

    stack
}

var g_toast_stack: ToastStack = ToastStack {};
var g_toast_stack_session: i64 = -1;
var g_release_seq: i64 = 1;

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let zh = ui.chinese || kui::ui_language() == kui::UiLanguage.Chinese;
    let sid = kui_ui::eid_hash("demo:toast-stack");
    let pub_id = kui_ui::eid_child(sid, "publish");
    let up_id = kui_ui::eid_child(sid, "upload");
    let inv_id = kui_ui::eid_child(sid, "invite");
    let clr_id = kui_ui::eid_child(sid, "dismiss-all");

    let fresh = ui.begin_demo("demo:toast-stack:session", false) || g_toast_stack_session != ui.kg_session_id;
    if fresh {
        g_toast_stack = new(kui::tr(ui, "Notifications", "通知"), "toast-stack");
        g_release_seq = 1;
        let init_msg = kui::tr(ui, "Release v2.4.0 published to production", "版本 v2.4.0 已发布至生产环境");
        let _ = g_toast_stack.push(init_msg, kui::tr(ui, "View", "查看"), 0.0);
        g_toast_stack_session = ui.kg_session_id;
    }
    g_toast_stack.label = kui::tr(ui, "Notifications", "通知");

    if ui.was_clicked(pub_id) {
        var msg_b: u8[>..] = [];
        if zh {
            format(msg_b, "版本 v2.4.", g_release_seq, " 已发布至生产环境");
        } else {
            format(msg_b, "Release v2.4.", g_release_seq, " published to production");
        }
        g_release_seq += 1;
        let _ = g_toast_stack.push(msg_b, kui::tr(ui, "View", "查看"), 5.0);
    } else if ui.was_clicked(up_id) {
        let _ = g_toast_stack.push(
            kui::tr(ui, "14 brand assets uploaded to CDN", "14 个品牌素材已上传至 CDN"),
            kui::tr(ui, "Open", "打开"),
            5.0,
        );
    } else if ui.was_clicked(inv_id) {
        let _ = g_toast_stack.push(
            kui::tr(ui, "Invitation sent to Maya Chen", "已向 Maya Chen 发送工作区邀请"),
            kui::tr(ui, "Undo", "撤销"),
            5.0,
        );
    } else if ui.was_clicked(clr_id) {
        g_toast_stack.clear();
    }

    let stack_el = g_toast_stack.render_stack(ui);
    let active_count = g_toast_stack.count();

    var badge_txt: u8[>..] = [];
    if zh {
        format(badge_txt, active_count, " 条活动通知");
    } else {
        format(badge_txt, active_count, " active");
    }

    let pub_lbl = kui::tr(ui, "Publish release", "发布版本");
    let up_lbl = kui::tr(ui, "Upload assets", "上传素材");
    let inv_lbl = kui::tr(ui, "Invite teammate", "邀请成员");
    let clr_lbl = kui::tr(ui, "Dismiss all", "全部关闭");

    let desk_card = kui_ui::div(ui)
        .w_full().max_w(468.0).p(18.0)
        .rounded(r).border_1().border_color(p.line).bg(p.panel)
        .flex_col().gap(14.0)
        .child(
            kui_ui::div(ui)
                .w_full().flex_row().items_center().justify_between().gap(8.0)
                .child(
                    kui_ui::div(ui).flex_1().min_w(0.0).flex_col().gap(2.0)
                        .child(kui_ui::text_el(ui, kui::tr(ui, "Release desk", "发布工作台")).text_size(15.0).font_semibold().text_color(p.ink))
                        .child(kui_ui::text_el(ui, kui::tr(ui, "Hover the stack below to expand and pause timers.", "悬停下方通知堆叠以展开并暂停自动关闭。")).text_size(12.5).text_color(p.secondary))
                )
                .child(
                    kui_ui::div(ui).flex_none().px_pad(8.0).py_pad(2.0).rounded_full().bg(p.stage)
                        .child(kui_ui::text_el(ui, badge_txt).text_size(11.5).text_color(p.secondary).whitespace_nowrap())
                )
        )
        .child(
            kui_ui::div(ui)
                .w_full().flex_row().flex_wrap().items_center().gap(8.0)
                .child(
                    kui_ui::div(ui)
                        .id_u64(pub_id).role(kgpui::Role.Button).aria_label(pub_lbl).tab_index(0)
                        .h(32.0).px_pad(12.0).rounded(r)
                        .bg(p.bright).hover_bg(kui::primary_hover(p, 0.12))
                        .flex_row().items_center().justify_center()
                        .cursor_pointer().focus_ring(p.focus)
                        .child(kui_ui::text_el(ui, pub_lbl).text_size(12.5).font_medium().text_color(p.inverse).whitespace_nowrap())
                )
                .child(
                    kui_ui::div(ui)
                        .id_u64(up_id).role(kgpui::Role.Button).aria_label(up_lbl).tab_index(0)
                        .h(32.0).px_pad(11.0).rounded(r)
                        .bg(p.panel).hover_bg(p.hover).border_1().border_color(p.line)
                        .flex_row().items_center().justify_center()
                        .cursor_pointer().focus_ring(p.focus)
                        .child(kui_ui::text_el(ui, up_lbl).text_size(12.5).font_medium().text_color(p.ink).whitespace_nowrap())
                )
                .child(
                    kui_ui::div(ui)
                        .id_u64(inv_id).role(kgpui::Role.Button).aria_label(inv_lbl).tab_index(0)
                        .h(32.0).px_pad(11.0).rounded(r)
                        .bg(p.panel).hover_bg(p.hover).border_1().border_color(p.line)
                        .flex_row().items_center().justify_center()
                        .cursor_pointer().focus_ring(p.focus)
                        .child(kui_ui::text_el(ui, inv_lbl).text_size(12.5).font_medium().text_color(p.ink).whitespace_nowrap())
                )
                .child(
                    kui_ui::div(ui)
                        .id_u64(clr_id).role(kgpui::Role.Button).aria_label(clr_lbl).tab_index(0)
                        .h(32.0).px_pad(10.0).rounded(r).hover_bg(p.hover)
                        .flex_row().items_center().justify_center()
                        .cursor_pointer().focus_ring(p.focus)
                        .child(kui_ui::text_el(ui, clr_lbl).text_size(12.5).text_color(p.secondary).whitespace_nowrap())
                )
        );

    kui_ui::div(ui)
        .w_full()
        .min_h(520.0)
        .p(20.0)
        .bg(p.stage)
        .flex_col()
        .items_center()
        .justify_center()
        .gap(24.0)
        .child(desk_card)
        .child(
            kui_ui::div(ui)
                .w_full().max_w(468.0).min_h(108.0)
                .flex_row().items_end().justify_center()
                .child(stack_el)
        )
}
