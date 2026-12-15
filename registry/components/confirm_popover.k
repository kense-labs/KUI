// ConfirmPopover — Destructive action confirmation with optional typed-phrase match bar,
// ticketed host completion via resolve(ticket, ok), trigger-to-popover morph, 4-corner
// viewport flip, split-color progress face, Pending shimmer, error shake, and Retry recovery.
// Source-to-source pure-K port of KUI registry/src/components/confirm_popover.rs
// and apps/story/src/family_story/navigation.rs.

namespace kui_confirm_popover;

import std;
import math;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.text;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.editor;
import primitives.glyph;

enum State {
    Closed,
    Confirm,
    Pending,
    Failed,
    Done,
}

struct ConfirmRequested {
    ticket: u64 = 0,
    fired: bool = false,
}

struct ConfirmPopover {
    id_str: const u8[:] = "confirm",
    label: const u8[:] = "Delete",
    description: const u8[:] = "",
    phrase: const u8[:] = "",
    state: State = State.Closed,
    ticket: u64 = 0,
    presence: kui_ui::Slide = kui_ui::Slide {},
    fill: kui_ui::Slide = kui_ui::Slide {},
    busy: kui_ui::Slide = kui_ui::Slide {},
    status: kui_ui::PhaseClock = kui_ui::PhaseClock {},
    done_at: f64 = -1.0,
    measured_h: f32 = 0.0,
    return_focus: bool = false,
    editor: kui::Editor = kui::Editor { id: 0, .. },
}

fn new(
    id: const u8[:],
    label: const u8[:],
    description: const u8[:],
    phrase: const u8[:] = "",
) -> ConfirmPopover {
    let base = kui_ui::eid_hash(id);
    var ed = kui::editor_new(id, kui::InputMode.Single, "");
    ed.id = kui_ui::eid_child(base, "editor");
    ConfirmPopover {
        id_str: id,
        label: label,
        description: description,
        phrase: phrase,
        state: State.Closed,
        ticket: 0,
        presence: kui_ui::slide_new(0.0),
        fill: kui_ui::slide_new(0.0),
        busy: kui_ui::slide_new(0.0),
        status: kui_ui::phase_clock_new(),
        done_at: -1.0,
        measured_h: 0.0,
        return_focus: false,
        editor: ed,
    }
}

// Unicode scalar prefix match ratio matching Rust `typed.chars().zip(phrase.chars()).take_while(...)`.
fn prefix_match_ratio(typed: const u8[:], phrase: const u8[:]) -> f32 {
    if phrase.len == 0 { return 0.0; }
    var ti: i64 = 0;
    var pi: i64 = 0;
    var matched: i64 = 0;
    var total: i64 = 0;
    var matching = true;
    while pi < phrase.len {
        let pcp, pnxt = kui_ui::utf8_next(phrase, pi);
        pi = if pnxt > pi { pnxt } else { pi + 1 };
        total += 1;
        if matching && ti < typed.len {
            let tcp, tnxt = kui_ui::utf8_next(typed, ti);
            ti = if tnxt > ti { tnxt } else { ti + 1 };
            if tcp == pcp {
                matched += 1;
            } else {
                matching = false;
            }
        } else {
            matching = false;
        }
    }
    if total <= 0 { return 0.0; }
    (matched as f32) / total
}

fn resolve(cp: ConfirmPopover&, ui: kui_ui::Ui&, ticket: u64, ok: bool) {
    if cp.state != State.Pending || ticket != cp.ticket {
        return;
    }
    let rm = kui::disabled_motion() || ui.reduced_motion;
    cp.state = if ok { State.Done } else { State.Failed };
    if !ok {
        cp.editor.disabled = false;
    } else {
        cp.done_at = kui_ui::now_secs();
    }
    cp.status.restart(rm);
    ui.request_animation_frame();
}

fn hide(cp: ConfirmPopover&, ui: kui_ui::Ui&, rm: bool, keyboard: bool) {
    if cp.state != State.Pending {
        let base = kui_ui::eid_hash(cp.id_str);
        let trig_id = kui_ui::eid_child(base, "trigger");
        cp.state = State.Closed;
        cp.done_at = -1.0;
        cp.presence.duration(0.0, 0.16, rm);
        ui.set_focus(trig_id, keyboard);
    }
}

fn render(cp: ConfirmPopover&, ui: kui_ui::Ui&) -> kui_ui::El, ConfirmRequested {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();
    let base = kui_ui::eid_hash(cp.id_str);
    let trig_id = kui_ui::eid_child(base, "trigger");
    let panel_id = kui_ui::eid_child(base, "confirm-panel");
    let shell_id = kui_ui::eid_child(base, "confirm-shell");
    let origin_id = kui_ui::eid_child(base, "confirm-origin");
    let phrase_box_id = kui_ui::eid_child(base, "confirm-phrase");
    let cancel_id = kui_ui::eid_child(base, "cancel");
    let accept_id = kui_ui::eid_child(base, "accept");
    let has_phrase = cp.phrase.len > 0;

    // Auto-close 900ms after Done (timer runs even under reduced motion, matching Rust).
    if cp.state == State.Done && cp.done_at >= 0.0 {
        if now - cp.done_at >= 0.90 {
            cp.return_focus = true;
            cp.state = State.Closed;
            cp.done_at = -1.0;
            cp.presence.duration(0.0, 0.16, rm);
        } else {
            ui.request_animation_frame();
        }
    }

    if cp.return_focus {
        cp.return_focus = false;
        let f = ui.focused_eid;
        if f == panel_id || f == cp.editor.id || f == accept_id || f == cancel_id {
            ui.set_focus(trig_id, ui.focus_visible);
        }
    }

    let trig_b = ui.bounds_of(trig_id);
    let panel_b = ui.bounds_of(panel_id);
    let shell_b = ui.bounds_of(shell_id);
    if panel_b.size.height > 1.0 {
        cp.measured_h = panel_b.size.height;
    }

    var req = ConfirmRequested {};
    let kb_act = ui.click_from_keyboard;

    // Trigger click opens popover
    if cp.state == State.Closed && ui.was_clicked(trig_id) {
        cp.state = State.Confirm;
        cp.done_at = -1.0;
        cp.presence.duration(1.0, 0.24, rm);
        cp.editor.disabled = false;
        cp.editor.set_text("");
        if has_phrase {
            ui.set_focus(cp.editor.id, kb_act);
        } else {
            ui.set_focus(accept_id, kb_act);
        }
    }

    cp.editor.disabled = cp.state == State.Pending || cp.state == State.Done;

    var submitted_ed = false;
    if cp.state == State.Confirm || cp.state == State.Failed {
        if has_phrase {
            // Clicking anywhere on phrase shell padding focuses the inner editor
            if ui.was_clicked(phrase_box_id) || (ui.mouse_down_in(ui.bounds_of(phrase_box_id)) && !cp.editor.disabled) {
                ui.set_focus(cp.editor.id, false);
            }
            let ed_ev = cp.editor.handle_input(ui);
            if ed_ev == kui::EditEvent.Submitted {
                submitted_ed = true;
            } else if ed_ev == kui::EditEvent.Cancelled {
                hide(cp, ui, rm, true);
            }
        }
        if cp.state == State.Confirm || cp.state == State.Failed {
            if ui.key_pressed_named("Escape") {
                hide(cp, ui, rm, true);
            } else if ui.was_clicked(cancel_id) {
                hide(cp, ui, rm, kb_act);
            } else if shell_b.size.width > 1.0 && ui.mouse_down_outside2(trig_b, shell_b) {
                hide(cp, ui, rm, false);
            }
        }
    } else if cp.state == State.Done {
        if ui.key_pressed_named("Escape") {
            hide(cp, ui, rm, true);
        } else if shell_b.size.width > 1.0 && ui.mouse_down_outside2(trig_b, shell_b) {
            hide(cp, ui, rm, false);
        }
    }

    let is_valid = !has_phrase || cp.editor.text_value() == cp.phrase;
    let enabled = (cp.state == State.Confirm || cp.state == State.Failed) && is_valid;

    if enabled && (ui.was_clicked(accept_id) || submitted_ed) {
        cp.ticket += 1;
        cp.state = State.Pending;
        cp.done_at = -1.0;
        cp.editor.disabled = true;
        ui.set_focus(panel_id, false);
        cp.status.restart(rm);
        req = ConfirmRequested { ticket: cp.ticket, fired: true };
        ui.request_animation_frame();
    }

    let is_open = cp.state != State.Closed;
    let a_raw, pres_act = cp.presence.value(rm);
    let a = kui_ui::clamp01(a_raw);
    if pres_act { ui.request_animation_frame(); }

    let trigger = kui_ui::div(ui)
        .id_u64(trig_id)
        .role(kgpui::Role.Button)
        .aria_label(cp.label)
        .expanded(is_open)
        .tab_index(0)
        .h(34.0)
        .px_pad(10.0)
        .flex_none()
        .rounded(r)
        .bg(p.panel)
        .hover_bg(p.hover)
        .active_bg(p.line)
        .border_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .justify_center()
        .gap(6.0)
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(
            kui_ui::text_el(ui, cp.label)
                .text_size(13.0)
                .text_color(p.danger)
                .whitespace_nowrap()
        );

    var root = kui_ui::div(ui)
        .id_u64(base)
        .relative()
        .flex_none()
        .child(trigger);

    if !is_open && a < 0.001 {
        return root, req;
    }

    let go_lbl = match cp.state {
        Pending => kui::tr(ui, "Working…", "处理中…"),
        Failed => kui::tr(ui, "Retry", "重试"),
        Done => kui::tr(ui, "Done", "已完成"),
        _ => kui::tr(ui, "Confirm", "确认"),
    };
    let cancel_lbl = kui::tr(ui, "Cancel", "取消");

    let is_busy = cp.state == State.Pending || cp.state == State.Done;
    cp.busy.duration(if is_busy { 1.0 } else { 0.0 }, 0.20, rm);
    let expand_raw, busy_act = cp.busy.value(rm);
    let expand = kui_ui::clamp01(expand_raw);
    if busy_act { ui.request_animation_frame(); }

    let target_shade: f32 = if cp.state == State.Pending {
        0.0
    } else if cp.state == State.Done || cp.state == State.Failed {
        1.0
    } else if has_phrase {
        prefix_match_ratio(cp.editor.text_value(), cp.phrase)
    } else {
        0.0
    };
    cp.fill.duration(target_shade, 0.20, rm);
    let shade_raw, fill_act = cp.fill.value(rm);
    let shade = kui_ui::clamp01(shade_raw);
    if fill_act { ui.request_animation_frame(); }

    let width = max(1.0, min(272.0, ui.viewport_w - 24.0));
    let row_w = max(1.0, width - 26.0);
    let normal_w = min(83.0, row_w);
    let accept_w = normal_w + (row_w - normal_w) * expand;
    let tint = if cp.state == State.Done { p.success } else { p.danger };

    var card = kui_ui::div(ui)
        .id_u64(panel_id)
        .role(kgpui::Role.Dialog)
        .aria_label(cp.label)
        .tab_index(-1)
        .w(width)
        .p(12.0)
        .flex_none()
        .flex_col()
        .gap(8.0)
        .opacity(kui_ui::clamp01((a - 0.3) / 0.7))
        .child(kui_ui::text_el(ui, cp.label).text_size(15.0).line_height(21.3).text_color(p.ink))
        .child(kui_ui::text_el(ui, cp.description).text_size(13.0).line_height(18.46).text_color(p.secondary));

    if has_phrase {
        let prompt_lbl = str(kui::tr(ui, "Type", "输入"), " ", cp.phrase);
        let focused = ui.is_focused(cp.editor.id) && !cp.editor.disabled;
        let line = kui::input_line(
            ui,
            cp.editor,
            "",
            13.0,
            30.0,
            p.ink,
            p.faint,
            p.focus.opacity(0.22),
        ).aria_label(kui::tr(ui, "Confirmation text", "确认文字"));
        var ph_box = kui_ui::div(ui)
            .id_u64(phrase_box_id)
            .aria_label("confirm-phrase-field")
            .w_full()
            .min_w_0()
            .h(32.0)
            .px_pad(12.0)
            .rounded(r)
            .border_1()
            .border_color(if focused { p.faint } else { p.line })
            .flex_row()
            .items_center()
            .child(line);
        if !cp.editor.disabled {
            ph_box = ph_box.cursor_text();
        }
        card = card
            .child(kui_ui::text_el(ui, prompt_lbl).text_size(12.0).line_height(17.04).text_color(p.secondary))
            .child(ph_box);
    }

    if cp.state == State.Failed {
        card = card.child(
            kui_ui::text_el(ui, kui::tr(ui, "The action failed. Try again.", "操作失败，请重试。"))
                .text_size(12.0)
                .line_height(17.04)
                .text_color(p.danger)
        );
    }

    // Dual-layer split-color caption: tinted base + clipped rounded full-width white caption
    var base_cap = kui_ui::div(ui)
        .w(accept_w)
        .h_full()
        .flex_none()
        .flex_row()
        .items_center()
        .justify_center()
        .gap(6.0);
    if cp.state == State.Done {
        base_cap = base_cap.child(kui::glyph_icon(ui, kui::Glyph.Check, 14.0, tint));
    }
    base_cap = base_cap.child(
        kui_ui::text_el(ui, go_lbl)
            .text_size(13.0)
            .text_color(tint)
            .whitespace_nowrap()
    );

    var white_cap = kui_ui::div(ui)
        .w(accept_w)
        .h_full()
        .flex_none()
        .flex_row()
        .items_center()
        .justify_center()
        .gap(6.0);
    if cp.state == State.Done {
        white_cap = white_cap.child(kui::glyph_icon(ui, kui::Glyph.Check, 14.0, kgpui::white()));
    }
    white_cap = white_cap.child(
        kui_ui::text_el(ui, go_lbl)
            .text_size(13.0)
            .text_color(kgpui::white())
            .whitespace_nowrap()
    );

    let fill_face = kui_ui::div(ui)
        .aria_label("confirm-fill-face")
        .w(accept_w)
        .h_full()
        .flex_none()
        .rounded(r)
        .bg(tint)
        .flex_row()
        .items_center()
        .justify_center()
        .child(white_cap);

    var accept_btn = kui_ui::div(ui)
        .id_u64(accept_id)
        .role(kgpui::Role.Button)
        .aria_label(go_lbl)
        .tab_index(if enabled { 0 } else { -1 })
        .disabled(!enabled)
        .relative()
        .w(accept_w)
        .h(34.0)
        .flex_none()
        .rounded(r)
        .overflow_hidden()
        .bg(tint.opacity(0.11))
        .flex_row()
        .items_center()
        .justify_center()
        .focus_ring(p.focus)
        .child(base_cap)
        .child(
            kui_ui::div(ui)
                .absolute()
                .top(0.0)
                .bottom(0.0)
                .left(0.0)
                .w(accept_w * shade)
                .overflow_hidden()
                .child(fill_face)
        );

    if cp.state == State.Pending && !rm {
        let age_s = cp.status.age(rm) / 1.15;
        let t_frac = age_s - floor(age_s as f64) as f32;
        ui.request_animation_frame();
        accept_btn = accept_btn.child(
            kui_ui::div(ui)
                .absolute()
                .left(accept_w * (t_frac * 1.4 - 0.36))
                .top(0.0)
                .bottom(0.0)
                .w(accept_w * 0.34)
                .bg_gradient(tint.opacity(0.0), tint.opacity(0.28), 0.0)
        );
    }

    if enabled {
        accept_btn = accept_btn.cursor_pointer().hover_bg(p.hover).active_bg(p.line);
    } else if cp.state == State.Confirm {
        accept_btn = accept_btn.opacity(0.70);
    }

    let show_cancel = cp.state != State.Pending && cp.state != State.Done;
    let cancel_wrap = kui_ui::div(ui)
        .w(80.0 * (1.0 - expand))
        .flex_none()
        .overflow_hidden()
        .opacity(1.0 - expand)
        .child(
            kui_ui::div(ui)
                .id_u64(cancel_id)
                .role(kgpui::Role.Button)
                .aria_label(cancel_lbl)
                .tab_index(if show_cancel { 0 } else { -1 })
                .w(72.0)
                .h(34.0)
                .px_pad(10.0)
                .flex_none()
                .rounded(r)
                .hover_bg(p.hover)
                .active_bg(p.line)
                .flex_row()
                .items_center()
                .justify_center()
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui_ui::text_el(ui, cancel_lbl).text_size(13.0).text_color(p.ink).whitespace_nowrap())
        );

    card = card.child(
        kui_ui::div(ui)
            .w_full()
            .flex_row()
            .items_center()
            .justify_end()
            .child(cancel_wrap)
            .child(accept_btn)
    );

    // Trigger-to-popover morph + 4-corner viewport flip + shake
    let natural = if cp.measured_h > 1.0 {
        cp.measured_h
    } else if has_phrase {
        200.0
    } else {
        140.0
    };
    let vw = ui.viewport_w;
    let vh = ui.viewport_h;
    let upward = trig_b.origin.y + natural > vh - 8.0 && trig_b.bottom() > natural;
    let right = trig_b.origin.x + trig_b.size.width * 0.5 > vw * 0.5;

    var shake: f32 = 0.0;
    if cp.state == State.Failed && !rm {
        let elapsed, s_act = cp.status.time(0.32, rm);
        if s_act {
            ui.request_animation_frame();
            let u = elapsed / 0.32;
            shake = (sin((u * 12.5663706) as f64) as f32) * (1.0 - u) * 4.0;
        }
    }

    let has_tb = trig_b.size.width > 0.0 || trig_b.size.height > 0.0;
    let shell_w = if has_tb { trig_b.size.width + (width - trig_b.size.width) * a } else { width };
    let shell_h = if has_tb { trig_b.size.height + (natural - trig_b.size.height) * a } else { natural };

    var ox: f32 = 0.0;
    var oy: f32 = 0.0;
    let ost = ui.states.get(origin_id);
    if ost != null {
        ox = ost.bounds.origin.x;
        oy = ost.bounds.origin.y;
    } else if has_tb {
        ox = trig_b.origin.x;
        oy = trig_b.origin.y;
    }

    let raw_x = if right { trig_b.right() - shell_w + shake } else { trig_b.origin.x + shake };
    let raw_y = if upward { trig_b.bottom() - shell_h } else { trig_b.origin.y };
    let pos_x = min(max(8.0, raw_x), max(8.0, vw - 8.0 - shell_w));
    let pos_y = min(max(8.0, raw_y), max(8.0, vh - 8.0 - shell_h));

    let shell = kui_ui::div(ui)
        .id_u64(shell_id)
        .overlay()
        .absolute()
        .left(pos_x - ox)
        .top(pos_y - oy)
        .w(shell_w)
        .h(shell_h)
        .rounded(r)
        .bg(p.panel)
        .text_color(p.ink)
        .border_1()
        .border_color(p.line)
        .shadow_lg()
        .overflow_hidden()
        .flex_col()
        .child(card);
    ui.nodes[shell.idx].style.stop_propagation = true;

    let origin_wrap = kui_ui::div(ui)
        .id_u64(origin_id)
        .absolute()
        .left(0.0)
        .top(0.0)
        .size(0.0)
        .child(shell);

    return root.child(origin_wrap), req;
}

var g_cp0: ConfirmPopover = ConfirmPopover {};
var g_cp1: ConfirmPopover = ConfirmPopover {};
var g_cp_fail: bool = false;
var g_cp_removed0: bool = false;
var g_cp_removed1: bool = false;
var g_cp_notice: i64 = 0;
var g_cp_pend_at0: f64 = -1.0;
var g_cp_pend_at1: f64 = -1.0;
var g_cp_pend_tk0: u64 = 0;
var g_cp_pend_tk1: u64 = 0;
var g_cp_pend_ok0: bool = true;
var g_cp_pend_ok1: bool = true;
var g_cp_rem_at0: f64 = -1.0;
var g_cp_rem_at1: f64 = -1.0;

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let now = kui_ui::now_secs();
    let sid = kui_ui::eid_hash("demo:confirm-popover");
    let opt_id = kui_ui::eid_child(sid, "failure");

    let lbl0 = kui::tr(ui, "Remove", "移除");
    let desc0 = kui::tr(ui, "Remove Jordan’s access to this workspace?", "移除乔丹访问此工作区的权限？");
    let lbl1 = kui::tr(ui, "Delete", "删除");
    let desc1 = kui::tr(ui, "This will delete the project and its deployment history.", "这将删除项目及其部署记录。");

    if ui.begin_demo("demo:confirm-popover", true) {
        g_cp0 = new("cp-remove", lbl0, desc0, "");
        g_cp1 = new("cp-delete", lbl1, desc1, "Atlas");
        g_cp_fail = false;
        g_cp_removed0 = false;
        g_cp_removed1 = false;
        g_cp_notice = 0;
        g_cp_pend_at0 = -1.0;
        g_cp_pend_at1 = -1.0;
        g_cp_pend_tk0 = 0;
        g_cp_pend_tk1 = 0;
        g_cp_pend_ok0 = true;
        g_cp_pend_ok1 = true;
        g_cp_rem_at0 = -1.0;
        g_cp_rem_at1 = -1.0;
    }
    g_cp0.label = lbl0;
    g_cp0.description = desc0;
    g_cp1.label = lbl1;
    g_cp1.description = desc1;

    // Advance host demo timers (640ms request resolution, +1100ms row removal; runs even under reduced motion)
    if g_cp_pend_at0 >= 0.0 {
        if now >= g_cp_pend_at0 {
            g_cp_pend_at0 = -1.0;
            g_cp0.resolve(ui, g_cp_pend_tk0, g_cp_pend_ok0);
            g_cp_notice = if g_cp_pend_ok0 { 1 } else { 2 };
            if g_cp_pend_ok0 { g_cp_rem_at0 = now + 1.10; }
        } else {
            ui.request_animation_frame();
        }
    }
    if g_cp_pend_at1 >= 0.0 {
        if now >= g_cp_pend_at1 {
            g_cp_pend_at1 = -1.0;
            g_cp1.resolve(ui, g_cp_pend_tk1, g_cp_pend_ok1);
            g_cp_notice = if g_cp_pend_ok1 { 1 } else { 2 };
            if g_cp_pend_ok1 { g_cp_rem_at1 = now + 1.10; }
        } else {
            ui.request_animation_frame();
        }
    }
    if g_cp_rem_at0 >= 0.0 {
        if now >= g_cp_rem_at0 {
            g_cp_rem_at0 = -1.0;
            g_cp_removed0 = true;
        } else {
            ui.request_animation_frame();
        }
    }
    if g_cp_rem_at1 >= 0.0 {
        if now >= g_cp_rem_at1 {
            g_cp_rem_at1 = -1.0;
            g_cp_removed1 = true;
        } else {
            ui.request_animation_frame();
        }
    }

    if ui.was_clicked(opt_id) {
        if g_cp_removed0 || g_cp_removed1 {
            g_cp_removed0 = false;
            g_cp_removed1 = false;
            g_cp_notice = 0;
        } else {
            g_cp_fail = !g_cp_fail;
        }
    }

    let was0 = g_cp0.state != State.Closed;
    let was1 = g_cp1.state != State.Closed;
    let el0, req0 = g_cp0.render(ui);
    let el1, req1 = g_cp1.render(ui);

    if req0.fired {
        g_cp_pend_tk0 = req0.ticket;
        g_cp_pend_ok0 = !g_cp_fail;
        g_cp_fail = false;
        g_cp_pend_at0 = now + 0.64;
        ui.request_animation_frame();
    }
    if req1.fired {
        g_cp_pend_tk1 = req1.ticket;
        g_cp_pend_ok1 = !g_cp_fail;
        g_cp_fail = false;
        g_cp_pend_at1 = now + 0.64;
        ui.request_animation_frame();
    }
    let rm = kui::disabled_motion() || ui.reduced_motion;
    if !was0 && g_cp0.state != State.Closed && g_cp1.state != State.Pending {
        g_cp1.state = State.Closed;
        g_cp1.presence.duration(0.0, 0.16, rm);
    } else if !was1 && g_cp1.state != State.Closed && g_cp0.state != State.Pending {
        g_cp0.state = State.Closed;
        g_cp0.presence.duration(0.0, 0.16, rm);
    }

    let w_cap = max(1.0, min(480.0, ui.viewport_w - 24.0));
    var card = kui_ui::div(ui)
        .w(w_cap)
        .p(12.0)
        .rounded(r)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(8.0)
        .child(kui_ui::text_el(ui, kui::tr(ui, "Atlas settings", "Atlas 设置")).text_size(16.0).text_color(p.ink));

    if !g_cp_removed0 {
        card = card.child(
            kui_ui::div(ui)
                .w_full()
                .py_pad(8.0)
                .flex_row()
                .items_center()
                .gap(8.0)
                .child(
                    kui_ui::div(ui)
                        .size(26.0)
                        .flex_none()
                        .rounded_full()
                        .bg(kui_ui::rgb(0xad666f))
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .child(kui_ui::text_el(ui, "JR").text_size(10.0).text_color(kgpui::white()).whitespace_nowrap())
                )
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .flex_col()
                        .child(kui_ui::text_el(ui, kui::tr(ui, "Jordan Reyes", "乔丹·雷耶斯")).text_size(14.0).text_color(p.ink))
                        .child(kui_ui::text_el(ui, "Editor · jordan@example.com").text_size(12.0).text_color(p.secondary).truncate())
                )
                .child(el0)
        );
    }
    if !g_cp_removed1 {
        card = card.child(
            kui_ui::div(ui)
                .w_full()
                .py_pad(8.0)
                .flex_row()
                .items_center()
                .gap(8.0)
                .child(
                    kui_ui::div(ui)
                        .flex_1()
                        .min_w_0()
                        .flex_col()
                        .child(kui_ui::text_el(ui, kui::tr(ui, "Delete project", "删除项目")).text_size(14.0).text_color(p.ink))
                        .child(kui_ui::text_el(ui, kui::tr(ui, "14 deployments and 3 environments", "14 次部署和 3 个环境")).text_size(12.0).text_color(p.secondary).truncate())
                )
                .child(el1)
        );
    }

    let opt_lbl = if g_cp_removed0 || g_cp_removed1 {
        kui::tr(ui, "Reset example", "重置示例")
    } else {
        kui::tr(ui, "Fail the next attempt", "下次请求模拟失败")
    };
    let notice_txt = if g_cp_notice == 1 {
        kui::tr(ui, "Changes saved", "已保存更改")
    } else if g_cp_notice == 2 {
        kui::tr(ui, "Request failed. You can retry.", "请求失败，可以重试。")
    } else {
        kui::tr(ui, "Nothing has changed yet", "尚未发生更改")
    };

    let footer = kui_ui::div(ui)
        .w(w_cap)
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(12.0)
        .child(
            kui_ui::div(ui)
                .id_u64(opt_id)
                .role(kgpui::Role.Button)
                .aria_label(opt_lbl)
                .tab_index(0)
                .h(34.0)
                .px_pad(10.0)
                .flex_none()
                .rounded(r)
                .hover_bg(p.hover)
                .active_bg(p.line)
                .flex_row()
                .items_center()
                .gap(6.0)
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui_ui::text_el(ui, if g_cp_fail { "☑" } else { "□" }).text_size(13.0).text_color(p.ink).whitespace_nowrap())
                .child(kui_ui::text_el(ui, opt_lbl).text_size(13.0).text_color(p.ink).whitespace_nowrap())
        )
        .child(kui_ui::text_el(ui, notice_txt).text_size(12.0).text_color(p.secondary));

    kui_ui::div(ui)
        .w(w_cap)
        .flex_col()
        .items_center()
        .gap(12.0)
        .child(card)
        .child(footer)
}
