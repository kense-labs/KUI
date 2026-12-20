// ResponseFeedback — Inline thumbs up/down rating bar with structured reason chips,
// multi-line optional note editor, spring expansion, CopyButton, and host-owned submission acknowledgement.
// Exact 1:1 pure-K source-to-source port of KUI registry/src/components/response_feedback.rs
// and apps/story/src/extra_story/feedback.rs.

namespace kui_response_feedback;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;
import primitives.clipboard;
import primitives.editor;
import primitives.brand_mark;
import components.pro_chrome;
import components.copy_button;

/// Whether a response was useful.
enum FeedbackRating {
    None,
    Positive,
    Negative,
}

/// A single submission. The host owns networking and reports its result.
struct FeedbackSubmission {
    message_id: u8[..48] = [],
    request_id: u64 = 0,
    rating: FeedbackRating = FeedbackRating.None,
    reason_mask: i64 = 0,
    reason_count: i64 = 0,
    reasons: (u8[..32])[3] = [[], [], []],
    note: u8[..256] = [],
}

enum ResponseFeedbackEvent {
    None,
    Submit,
    RatingChanged,
}

enum FeedbackPhase {
    Form,
    Pending,
    Failed,
    ThankYou,
}

/// Inline feedback form with explicit host acknowledgement and retry.
struct ResponseFeedback {
    initialized: bool = false,
    id_str: u8[..48] = [],
    message_id: u8[..48] = [],
    model_name: u8[..64] = [],
    response_body: u8[..512] = [],
    has_response: bool = false,
    rating: FeedbackRating = FeedbackRating.None,
    reason_mask: i64 = 0,
    reason_count: i64 = 0,
    reasons: (u8[..32])[3] = [[], [], []],
    editor: kui::Editor = kui::Editor { .. },
    copy_btn: kui_copy_button::CopyButton = kui_copy_button::CopyButton { id_str: "feedback-copy", .. },
    phase: FeedbackPhase = FeedbackPhase.Form,
    expanded: bool = false,
    expansion: kui_ui::Slide = kui_ui::Slide {},
    sequence: u64 = 0,
    submitted_at: f64 = -10.0,
    thank_you_at: f64 = -10.0,
    fail_next: bool = true,
    last_event: ResponseFeedbackEvent = ResponseFeedbackEvent.None,
    last_submission: FeedbackSubmission = FeedbackSubmission { .. },
}

fn set_u8_32(dst: u8[..32]&, s: const u8[:]) {
    dst.resize(0);
    let n = min(s.len, 32);
    var i: i64 = 0;
    while i < n { dst.push(s[i]); i += 1; }
}

fn set_u8_48(dst: u8[..48]&, s: const u8[:]) {
    dst.resize(0);
    let n = min(s.len, 48);
    var i: i64 = 0;
    while i < n { dst.push(s[i]); i += 1; }
}

fn set_u8_64(dst: u8[..64]&, s: const u8[:]) {
    dst.resize(0);
    let n = min(s.len, 64);
    var i: i64 = 0;
    while i < n { dst.push(s[i]); i += 1; }
}

fn set_u8_256(dst: u8[..256]&, s: const u8[:]) {
    dst.resize(0);
    let n = min(s.len, 256);
    var i: i64 = 0;
    while i < n { dst.push(s[i]); i += 1; }
}

fn set_u8_512(dst: u8[..512]&, s: const u8[:]) {
    dst.resize(0);
    let n = min(s.len, 512);
    var i: i64 = 0;
    while i < n { dst.push(s[i]); i += 1; }
}

fn has_bit(mask: i64, idx: i64) -> bool {
    let sh: i64 = if idx == 0 { 1 } else if idx == 1 { 2 } else { 4 };
    ((mask / sh) % 2) == 1
}

fn flip_bit(mask: i64, idx: i64) -> i64 {
    let sh: i64 = if idx == 0 { 1 } else if idx == 1 { 2 } else { 4 };
    if ((mask / sh) % 2) == 1 { mask - sh } else { mask + sh }
}

fn has_reason(st: const ResponseFeedback&, label: const u8[:]) -> bool {
    var i: i64 = 0;
    while i < st.reason_count {
        if st.reasons[i] == label { return true; }
        i += 1;
    }
    false
}

fn toggle_reason(st: ResponseFeedback&, idx: i64, label: const u8[:]) {
    st.reason_mask = flip_bit(st.reason_mask, idx);
    var found: i64 = -1;
    var i: i64 = 0;
    while i < st.reason_count {
        if st.reasons[i] == label { found = i; break; }
        i += 1;
    }
    if found >= 0 {
        var k = found;
        while k + 1 < st.reason_count {
            st.reasons[k] = st.reasons[k + 1];
            k += 1;
        }
        st.reason_count -= 1;
        st.reasons[st.reason_count].resize(0);
    } else if st.reason_count < 3 {
        set_u8_32(st.reasons[st.reason_count], label);
        st.reason_count += 1;
    }
}

fn thumb_down_svg() -> const u8[:] {
    // Exact 180-degree rotation of Glyph::Like on the 24x24 grid
    "<path d=\"M21 14 L17 14 L17 3 L21 3 L21 14 M17 13 L13 17 L12 21 L10 21 L9 19 L10 14 L4 14 L3 12 L5 4 L7 3 L13 3 L17 5\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>"
}

fn new(id: const u8[:], message_id: const u8[:]) -> ResponseFeedback {
    var st = ResponseFeedback {
        initialized: true,
        has_response: false,
        rating: FeedbackRating.None,
        reason_mask: 0,
        reason_count: 0,
        editor: kui::editor_new(str(id, "-note"), kui::InputMode.Multi, ""),
        copy_btn: kui_copy_button::icon_only(kui_copy_button::new("response-feedback-copy", "", "Copy answer")),
        phase: FeedbackPhase.Form,
        expanded: false,
        expansion: kui_ui::slide_new(0.0),
        sequence: 0,
        submitted_at: -10.0,
        thank_you_at: -10.0,
        fail_next: false,
        ..
    };
    set_u8_48(st.id_str, id);
    set_u8_48(st.message_id, message_id);
    st
}

fn with_response(st: ResponseFeedback&, model: const u8[:], text: const u8[:]) {
    set_u8_64(st.model_name, model);
    set_u8_512(st.response_body, text);
    st.has_response = model.len > 0 || text.len > 0;
}

fn rating(st: const ResponseFeedback&) -> FeedbackRating {
    st.rating
}

fn choose_rating(st: ResponseFeedback&, rating_in: FeedbackRating, rm: bool) {
    if st.phase == FeedbackPhase.Pending { return; }
    if st.rating == rating_in && st.expanded {
        st.expanded = false;
        st.expansion.duration(0.0, 0.24, rm);
    } else {
        if st.rating != rating_in {
            st.reason_mask = 0;
            st.reason_count = 0;
            st.reasons[0].resize(0);
            st.reasons[1].resize(0);
            st.reasons[2].resize(0);
        }
        st.rating = rating_in;
        st.phase = FeedbackPhase.Form;
        st.expanded = true;
        st.expansion.duration(1.0, 0.24, rm);
        st.last_event = ResponseFeedbackEvent.RatingChanged;
    }
}

fn submit_feedback(st: ResponseFeedback&, now: f64) {
    if st.rating == FeedbackRating.None { return; }
    if st.phase == FeedbackPhase.Pending { return; }
    st.sequence += 1;
    st.phase = FeedbackPhase.Pending;
    st.submitted_at = now;
    st.last_event = ResponseFeedbackEvent.Submit;
    set_u8_48(st.last_submission.message_id, st.message_id);
    st.last_submission.request_id = st.sequence;
    st.last_submission.rating = st.rating;
    st.last_submission.reason_mask = st.reason_mask;
    st.last_submission.reason_count = st.reason_count;
    var i: i64 = 0;
    while i < 3 {
        st.last_submission.reasons[i] = st.reasons[i];
        i += 1;
    }
    set_u8_256(st.last_submission.note, st.editor.value);
}

fn complete_feedback(st: ResponseFeedback&, request_id: u64, success: bool, now: f64) {
    if st.phase != FeedbackPhase.Pending || request_id != st.sequence { return; }
    if success {
        st.phase = FeedbackPhase.ThankYou;
        st.thank_you_at = now;
    } else {
        st.phase = FeedbackPhase.Failed;
    }
}

fn init_feedback(st: ResponseFeedback&, id: const u8[:], message_id: const u8[:], model: const u8[:]) {
    if st.initialized { return; }
    st = new(id, message_id);
    set_u8_64(st.model_name, model);
    st.has_response = model.len > 0;
    st.fail_next = true;
}

fn render(st: ResponseFeedback&, ui: kui_ui::Ui&, response_text: const u8[:]) -> kui_ui::El {
    let p = kui::paint_get();
    let radius = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let now = kui_ui::now_secs();
    let base = kui_ui::eid_hash(st.id_str);
    st.last_event = ResponseFeedbackEvent.None;

    let body_copy = if response_text.len > 0 { response_text } else { st.response_body };

    // Thank-you auto-collapse (1.6s) belongs to the component itself; host owns submit completion!
    if st.phase == FeedbackPhase.ThankYou && st.expanded {
        if now - st.thank_you_at >= 1.6 {
            st.expanded = false;
            st.expansion.duration(0.0, 0.24, rm);
        } else {
            ui.request_animation_frame();
        }
    }

    let pos_id = kui_ui::eid_child(base, "positive");
    let neg_id = kui_ui::eid_child(base, "negative");
    let first_reason_id = kui_ui::eid_index(base, 20);

    var kb_activated = false;
    if ui.is_focused(pos_id) || ui.is_focused(neg_id) {
        if ui.key_pressed_named("Return") || ui.key_pressed_named("Space") {
            kb_activated = true;
        }
    }

    if ui.was_clicked(pos_id) {
        choose_rating(st, FeedbackRating.Positive, rm);
        if kb_activated && st.expanded { ui.set_focus(first_reason_id, false); }
    }
    if ui.was_clicked(neg_id) {
        choose_rating(st, FeedbackRating.Negative, rm);
        if kb_activated && st.expanded { ui.set_focus(first_reason_id, false); }
    }

    // Handle reason chip toggles & submit button click
    if st.expanded && st.phase != FeedbackPhase.ThankYou {
        let positive = st.rating == FeedbackRating.Positive;
        var idx: i64 = 0;
        while idx < 3 {
            let chip_lbl = if positive {
                if idx == 0 { kui::tr(ui, "Accurate", "准确") }
                else if idx == 1 { kui::tr(ui, "Clear", "清晰") }
                else { kui::tr(ui, "Useful", "有用") }
            } else {
                if idx == 0 { kui::tr(ui, "Inaccurate", "不准确") }
                else if idx == 1 { kui::tr(ui, "Incomplete", "不完整") }
                else { kui::tr(ui, "Unsafe", "不安全") }
            };
            let rid = kui_ui::eid_index(base, 20 + idx);
            if ui.was_clicked(rid) && st.phase != FeedbackPhase.Pending {
                toggle_reason(st, idx, chip_lbl);
            }
            idx += 1;
        }
        let submit_id = kui_ui::eid_hash("submit-feedback");
        let submit_child_id = kui_ui::eid_child(base, "submit-feedback");
        if ui.was_clicked(submit_id) || ui.was_clicked(submit_child_id) {
            submit_feedback(st, now);
        }
        let note_id = st.editor.id;
        if ui.was_clicked(note_id) {
            ui.set_focus(note_id, false);
        }
        let _ = st.editor.handle_input(ui);
    }

    let raw_h, h_anim = st.expansion.value(rm);
    if h_anim { ui.request_animation_frame(); }
    let height = kui_ui::clamp01(raw_h);

    // Action bar: CopyButton + Thumbs Up + Thumbs Down (Tone::Clear — transparent even when active)
    var actions = kui_ui::div(ui).flex_row().items_center().gap(2.0);
    if st.has_response {
        let copy_id = str(st.id_str, "-copy");
        var cb = st.copy_btn;
        cb.id_str = copy_id;
        cb.text = body_copy;
        cb.label_str = kui::tr(ui, "Copy answer", "复制回答");
        cb.is_icon_only = true;
        let copy_el, _ = kui_copy_button::render_result(cb, ui);
        st.copy_btn.result = cb.result;
        st.copy_btn.previous = cb.previous;
        st.copy_btn.clock = cb.clock;
        st.copy_btn.reset_at = cb.reset_at;
        st.copy_btn.busy = cb.busy;
        st.copy_btn.epoch = cb.epoch;
        actions = actions.child(copy_el);
    }

    let pos_active = st.rating == FeedbackRating.Positive;
    let pos_lbl = kui::tr(ui, "Good response", "回答有帮助");
    actions = actions.child(
        kui_ui::div(ui)
            .id_u64(pos_id)
            .role(kgpui::Role.Button)
            .aria_label(pos_lbl)
            .aria_toggled(if pos_active { kgpui::Toggled.True } else { kgpui::Toggled.False })
            .tab_index(0)
            .selected(pos_active)
            .size(36.0)
            .flex_none()
            .rounded(8.0)
            .bg(kgpui::transparent_black())
            .hover_bg(p.tray)
            .flex_row()
            .items_center()
            .justify_center()
            .cursor_pointer()
            .focus_ring(p.focus)
            .child(kui::glyph_icon(ui, kui::Glyph.Like, 16.0, if pos_active { p.ink } else { p.secondary }))
    );

    let neg_active = st.rating == FeedbackRating.Negative;
    let neg_lbl = kui::tr(ui, "Bad response", "回答没有帮助");
    actions = actions.child(
        kui_ui::div(ui)
            .id_u64(neg_id)
            .role(kgpui::Role.Button)
            .aria_label(neg_lbl)
            .aria_toggled(if neg_active { kgpui::Toggled.True } else { kgpui::Toggled.False })
            .tab_index(0)
            .selected(neg_active)
            .size(36.0)
            .flex_none()
            .rounded(8.0)
            .bg(kgpui::transparent_black())
            .hover_bg(p.tray)
            .flex_row()
            .items_center()
            .justify_center()
            .cursor_pointer()
            .focus_ring(p.focus)
            .child(kui_ui::svg_el(ui, thumb_down_svg(), 16.0, 24.0, if neg_active { p.ink } else { p.secondary }))
    );

    // Collapsible feedback drawer (max_h 270 * height)
    var panel = kui_ui::div(ui)
        .w_full()
        .overflow_hidden()
        .max_h(270.0 * height)
        .opacity(height);

    if height > 0.01 || st.expanded {
        var body = kui_ui::div(ui).w_full().flex_col().gap(12.0).p(12.0);
        if st.phase == FeedbackPhase.ThankYou {
            body = body.child(
                kui_ui::div(ui)
                    .w_full()
                    .min_h(32.0)
                    .pl(24.0)
                    .flex_row()
                    .items_center()
                    .child(
                        kui_ui::text_el(ui, kui::tr(ui, "Thank you for your feedback", "感谢你的反馈"))
                            .text_size(14.0)
                            .line_height(20.0)
                            .font_medium()
                            .text_color(p.ink)
                    )
            );
        } else {
            let positive = st.rating == FeedbackRating.Positive;
            let prompt = if positive {
                kui::tr(ui, "What was helpful?", "哪些地方有帮助？")
            } else {
                kui::tr(ui, "What could be better?", "哪些地方需要改进？")
            };
            body = body.child(kui_ui::text_el(ui, prompt).text_size(14.0).font_medium().text_color(p.ink));

            var chips = kui_ui::div(ui).w_full().flex_row().flex_wrap().gap(8.0);
            var idx: i64 = 0;
            while idx < 3 {
                let chip_lbl = if positive {
                    if idx == 0 { kui::tr(ui, "Accurate", "准确") }
                    else if idx == 1 { kui::tr(ui, "Clear", "清晰") }
                    else { kui::tr(ui, "Useful", "有用") }
                } else {
                    if idx == 0 { kui::tr(ui, "Inaccurate", "不准确") }
                    else if idx == 1 { kui::tr(ui, "Incomplete", "不完整") }
                    else { kui::tr(ui, "Unsafe", "不安全") }
                };
                let sel = has_bit(st.reason_mask, idx) || has_reason(st, chip_lbl);
                let rid = kui_ui::eid_index(base, 20 + idx);
                let hov = ui.is_hovered(rid);
                let chip_border = if sel { p.ink } else if hov { p.faint } else { p.line };
                let chip_bg = if sel { p.ink } else if hov { p.tray } else { p.panel };
                let chip_fg = if sel { p.inverse } else if hov { p.ink } else { p.secondary };
                chips = chips.child(
                    kui_ui::div(ui)
                        .id_u64(rid)
                        .role(kgpui::Role.Button)
                        .aria_label(chip_lbl)
                        .aria_toggled(if sel { kgpui::Toggled.True } else { kgpui::Toggled.False })
                        .tab_index(0)
                        .selected(sel)
                        .h(32.0)
                        .px_pad(12.0)
                        .flex_none()
                        .rounded(8.0)
                        .border_1()
                        .border_color(chip_border)
                        .bg(chip_bg)
                        .flex_row()
                        .items_center()
                        .justify_center()
                        .cursor_pointer()
                        .focus_ring(p.focus)
                        .child(kui_ui::text_el(ui, chip_lbl).text_size(12.0).line_height(16.0).font_medium().text_color(chip_fg).whitespace_nowrap())
                );
                idx += 1;
            }
            body = body.child(chips);

            // Multi-line note editor with real caret & selection (14px)
            let focused = ui.is_focused(st.editor.id);
            let placeholder = kui::tr(ui, "Optional note", "补充说明（可选）");
            var note_box = kui_ui::div(ui)
                .id_u64(st.editor.id)
                .role(kgpui::Role.MultilineTextInput)
                .aria_label(placeholder)
                .tab_index(0)
                .relative()
                .w_full()
                .min_h(72.0)
                .h(72.0)
                .px_pad(12.0)
                .py_pad(8.0)
                .rounded(8.0)
                .border_1()
                .border_color(if ui.is_focus_visible(st.editor.id) { p.focus } else { p.line })
                .bg(p.panel)
                .overflow_y_scroll()
                .flex_col()
                .cursor_text();

            if st.editor.value.len == 0 {
                var ph = kui_ui::div(ui).w_full().min_h(20.0).flex_row().items_center();
                if focused {
                    ph = ph.child(kui_ui::div(ui).w(1.2).h(17.0).bg(p.ink).flex_none()
                        .opacity(kui::editor_caret_opacity(ui, st.editor.id, st.editor.cursor, st.editor.value.len)));
                }
                ph = ph.child(kui_ui::text_el(ui, placeholder).relative().left(if focused { 3.0 } else { 0.0 }).text_size(14.0).line_height(20.0).text_color(p.faint));
                note_box = note_box.child(ph);
            } else {
                if focused && st.editor.select_all {
                    note_box = note_box.child(kui_ui::div(ui).absolute().inset_0().rounded(6.0).bg(p.bright.opacity(0.16)));
                }
                let val = st.editor.value;
                let cur = min(val.len, max(0, st.editor.cursor));
                var row = kui_ui::div(ui).relative().w_full().min_h(20.0).flex_col();
                row = row.child(kui_ui::text_el(ui, val).w_full().text_size(14.0).line_height(20.0).text_color(p.ink));
                if focused && !st.editor.select_all {
                    let cx = kui_ui::measure_text_width(val[0..cur], 14.0);
                    row = row.child(kui_ui::div(ui).absolute().top(1.5).left(cx).w(1.2).h(17.0).bg(p.ink)
                        .opacity(kui::editor_caret_opacity(ui, st.editor.id, st.editor.cursor, st.editor.value.len)));
                }
                note_box = note_box.child(row);
            }
            body = body.child(note_box);

            if st.phase == FeedbackPhase.Failed {
                body = body.child(
                    kui_ui::text_el(ui, kui::tr(ui, "Could not send. Please retry.", "发送失败，请重试。"))
                        .text_size(14.0)
                        .text_color(p.danger)
                );
            }

            let submit_lbl = match st.phase {
                Pending => kui::tr(ui, "Sending…", "发送中…"),
                Failed => kui::tr(ui, "Try again", "重试"),
                _ => kui::tr(ui, "Submit", "提交"),
            };
            body = body.child(
                kui::face(ui, "submit-feedback", submit_lbl, 32.0, radius, kui::Tone.Primary)
                    .w_full()
                    .px_pad(12.0)
                    .hover_bg(kui::primary_hover(p, 0.12))
                    .text(submit_lbl)
            );
        }
        panel = panel.child(body);
    }

    var root_el = kui_ui::div(ui)
        .id_u64(base)
        .flex_col()
        .w_full()
        .max_w(600.0);

    if st.has_response {
        let bm, has_bm = kui::infer_app_brand(st.model_name);
        var hdr = kui_ui::div(ui).w_full().flex_row().items_center().gap(8.0);
        if has_bm {
            hdr = hdr.child(kui::brand_mark_el(ui, bm, 16.0, p.ink));
        }
        hdr = hdr.child(kui_ui::text_el(ui, st.model_name).text_size(14.0).font_medium().text_color(p.ink));

        root_el = root_el
            .p(16.0)
            .gap(10.0)
            .bg(p.panel)
            .rounded(radius)
            .border_1()
            .border_color(p.line)
            .child(hdr)
            .child(kui_ui::text_el(ui, body_copy).text_size(14.0).line_height(22.0).text_color(p.ink));
    }

    root_el.child(actions).child(panel)
}

var preview_states: ResponseFeedback[24] = [ResponseFeedback { .. }; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot_idx = if ui.preview_slot >= 0 && ui.preview_slot < 24 { ui.preview_slot } else { 0 };
    let g_demo .= preview_states[slot_idx];
    if kui_ui::begin_demo(ui, "demo:response_feedback:session", true) || !g_demo.initialized {
        g_demo = ResponseFeedback { .. };
        init_feedback(g_demo, "example-feedback", "example-message", "Claude Sonnet 5.5");
    }
    let answer = kui::tr(
        ui,
        "To prepare the release, verify the build in staging and run the checkout smoke test. Then publish the changelog and keep an eye on the first deployment.",
        "发布前，先在预发布环境验证构建并测试结账流程。然后发布更新日志，留意首次部署的运行情况。",
    );
    with_response(g_demo, "Claude Sonnet 5.5", answer);

    // Host-side simulated async submission (550ms; first fails keeping draft, second succeeds)
    let now = kui_ui::now_secs();
    if g_demo.phase == FeedbackPhase.Pending {
        if now - g_demo.submitted_at >= 0.55 {
            let fail = g_demo.fail_next;
            g_demo.fail_next = false;
            complete_feedback(g_demo, g_demo.sequence, !fail, now);
        } else {
            ui.request_animation_frame();
        }
    }

    let view = render(g_demo, ui, answer);
    if g_demo.phase == FeedbackPhase.Pending {
        ui.request_animation_frame();
    }

    kui_ui::div(ui)
        .w_full()
        .max_w(522.0)
        .flex_col()
        .child(view)
}
