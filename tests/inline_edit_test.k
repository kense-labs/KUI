// Comprehensive layout, motion, interaction, and Rust-parity unit tests for KUI `inline-edit` (`InlineEdit`).
// Mirrors KUI registry/src/components/inline_edit.rs and apps/story/src/family_story/fields.rs.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.inline_edit;

fn step_ie(
    ie: kui_inline_edit::InlineEdit&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 720.0,
    h: f32 = 520.0,
) -> kui_inline_edit::SaveRequest {
    if ui.kg_mounted && ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el, req = ie.render(ui);
    let card = kui_ui::div(ui)
        .w(min(440.0, max(1.0, w - 32.0)))
        .p(24.0)
        .border_1().border_color(kui::paint_get().line)
        .flex_col()
        .child(el);
    let root = kui_ui::div(ui).size_full().flex_col().items_center().justify_center().child(card);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
    req
}

fn step_ie_with<V>(
    ie: kui_inline_edit::InlineEdit&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 720.0,
    h: f32 = 520.0,
) -> kui_inline_edit::SaveRequest {
    if ui.kg_mounted && ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el, req = ie.render_with(ui, V);
    let card = kui_ui::div(ui)
        .w(min(440.0, max(1.0, w - 32.0)))
        .p(24.0)
        .border_1().border_color(kui::paint_get().line)
        .flex_col()
        .child(el);
    let root = kui_ui::div(ui).size_full().flex_col().items_center().justify_center().child(card);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
    req
}

fn step_demo(
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 720.0,
    h: f32 = 520.0,
) {
    if ui.kg_mounted && ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = kui_inline_edit::demo(ui);
    let root = kui_ui::div(ui).size_full().flex_col().items_center().justify_center().child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn click_at(ui: kui_ui::Ui&, x: f32, y: f32) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x, y: y, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: x, y: y, button: 1, clicks: 1, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: x, y: y, button: 1, clicks: 1, .. }, "");
}

fn click_target(ui: kui_ui::Ui&, target: u64) {
    let b = ui.bounds_of(target);
    assert(b.size.width > 0.0 && b.size.height > 0.0);
    click_at(ui, b.origin.x + b.size.width * 0.5, b.origin.y + b.size.height * 0.5);
}

fn find_node_by_eid(ui: const kui_ui::Ui&, target: u64) -> i32 {
    var i: i64 = 0;
    while i < ui.nodes.len {
        if ui.nodes[i].eid == target { return i as i32; }
        i += 1;
    }
    -1
}

fn reset_globals(ui: kui_ui::Ui&) {
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);
    kui::init(ui);
    ui.chinese = false;
    ui.reduced_motion = false;
}

// 1. Direct port of Rust `fields.rs::failed_inline_save_retries_original_draft_and_ignores_stale_ack`
//    tested against BOTH `demo(ui)` (with 450ms async host timer) and reusable host-driven `InlineEdit`.
fn test_failed_inline_save_retries_original_draft_and_ignores_stale_ack() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_globals(ui);
    kui_ui::set_test_clock(true, 10.0);

    // Part A: Story host `demo(ui)` flow matching Rust `FieldStory::new("inline-edit")`
    step_demo(ui, dl);
    let fail_id = kui_ui::eid_hash("fail");
    let name_trigger = kui_inline_edit::trigger_id(kui_inline_edit::demo_state_mut(ui).name);
    let retry_id = kui_inline_edit::retry_button_id(kui_inline_edit::demo_state_mut(ui).name);

    assert(kui_inline_edit::demo_state_mut(ui).name.saved() == "Atlas web app");
    let ph0: kui_inline_edit::InlinePhase = kui_inline_edit::demo_state_mut(ui).name.phase();
    assert(ph0 == kui_inline_edit::EditPhase.Idle);

    // Toggle "Fail the next save"
    click_target(ui, fail_id);
    step_demo(ui, dl);
    assert(kui_inline_edit::demo_state_mut(ui).fail_next);

    // Click "Project name" trigger -> enters Editing with select_all = true
    click_target(ui, name_trigger);
    step_demo(ui, dl);
    assert(kui_inline_edit::demo_state_mut(ui).name.phase() == kui_inline_edit::EditPhase.Editing);
    assert(kui_inline_edit::demo_state_mut(ui).name.editor.select_all);

    // Type "Polaris" + Enter -> transitions to Saving (rev 1)
    kui_ui::type_text(ui, "Polaris");
    kui_ui::press_key(ui, "Enter");
    step_demo(ui, dl);
    assert(kui_inline_edit::demo_state_mut(ui).name.phase() == kui_inline_edit::EditPhase.Saving);
    assert(!kui_inline_edit::demo_state_mut(ui).fail_next);
    assert(kui_inline_edit::demo_state_mut(ui).name.revision() == 1);

    // Still Saving at 300ms (< 450ms)
    kui_ui::advance_test_clock(0.30);
    step_demo(ui, dl);
    assert(kui_inline_edit::demo_state_mut(ui).name.phase() == kui_inline_edit::EditPhase.Saving);
    assert(kui_ui::drawlist_has_text(dl, "Polaris"));

    // After 550ms total -> fails with "Couldn’t save changes." and saved remains "Atlas web app"
    kui_ui::advance_test_clock(0.25);
    step_demo(ui, dl);
    assert(kui_inline_edit::demo_state_mut(ui).name.phase() == kui_inline_edit::EditPhase.Failed);
    assert(kui_inline_edit::demo_state_mut(ui).name.saved() == "Atlas web app");
    assert(kui_inline_edit::demo_state_mut(ui).name.draft() == "Polaris");
    assert(kui_ui::drawlist_has_text(dl, "Couldn’t save changes."));
    assert(kui_ui::drawlist_has_text(dl, "Retry"));

    // Click "Retry" -> Saving (rev 2)
    click_target(ui, retry_id);
    step_demo(ui, dl);
    assert(kui_inline_edit::demo_state_mut(ui).name.phase() == kui_inline_edit::EditPhase.Saving);
    assert(kui_inline_edit::demo_state_mut(ui).name.revision() == 2);

    // Stale ack for rev 1 MUST be ignored (phase stays Saving!)
    kui_inline_edit::demo_state_mut(ui).name.finish_err(1, "stale");
    assert(kui_inline_edit::demo_state_mut(ui).name.phase() == kui_inline_edit::EditPhase.Saving);
    assert(kui_inline_edit::demo_state_mut(ui).name.message().len == 0);
    kui_inline_edit::demo_state_mut(ui).name.finish_ok(1);
    assert(kui_inline_edit::demo_state_mut(ui).name.phase() == kui_inline_edit::EditPhase.Saving);

    // Advance 520ms -> rev 2 finishes OK -> saved becomes "Polaris" + notice updates
    kui_ui::advance_test_clock(0.52);
    step_demo(ui, dl);
    assert(kui_inline_edit::demo_state_mut(ui).name.phase() == kui_inline_edit::EditPhase.Saved);
    assert(kui_inline_edit::demo_state_mut(ui).name.saved() == "Polaris");
    assert(kui_ui::drawlist_has_text(dl, "Last edited by you just now"));

    // Click "Project name", type "scratch", press Escape -> saved still "Polaris" + trigger refocused
    click_target(ui, name_trigger);
    step_demo(ui, dl);
    assert(kui_inline_edit::demo_state_mut(ui).name.phase() == kui_inline_edit::EditPhase.Editing);
    kui_ui::type_text(ui, "scratch");
    kui_ui::press_key(ui, "Escape");
    step_demo(ui, dl);
    assert(kui_inline_edit::demo_state_mut(ui).name.phase() == kui_inline_edit::EditPhase.Idle);
    assert(kui_inline_edit::demo_state_mut(ui).name.saved() == "Polaris");
    assert(ui.is_focused(name_trigger));

    // Part B: Standalone host-driven InlineEdit API (explicit finish_err / finish_ok + SaveRequest.value)
    var ui2 = kui_ui::Ui { .. };
    var dl2 = kui_ui::DrawList { .. };
    reset_globals(ui2);
    var ie = kui_inline_edit::new("proj", "Project name", "Atlas web app")
        .require_non_empty("Give the project a name.");
    let trig = ie.trigger_id();
    let rbtn = ie.retry_button_id();

    let req0 = step_ie(ie, ui2, dl2);
    assert(!req0.submitted && req0.value.len == 0);

    click_target(ui2, trig);
    let req1 = step_ie(ie, ui2, dl2);
    assert(!req1.submitted && ie.phase() == kui_inline_edit::EditPhase.Editing);

    kui_ui::type_text(ui2, "Polaris");
    kui_ui::press_key(ui2, "Enter");
    let req2 = step_ie(ie, ui2, dl2);
    assert(req2.submitted && req2.revision == 1 && req2.value == "Polaris");
    assert(ie.phase() == kui_inline_edit::EditPhase.Saving);

    // Host fails rev 1
    ie.finish_err(1, "Network error");
    assert(ie.phase() == kui_inline_edit::EditPhase.Failed);
    assert(ie.saved() == "Atlas web app");
    let _ = step_ie(ie, ui2, dl2);

    // Click Retry -> rev 2 carries original draft "Polaris"
    click_target(ui2, rbtn);
    let req3 = step_ie(ie, ui2, dl2);
    assert(req3.submitted && req3.revision == 2 && req3.value == "Polaris");
    assert(ie.phase() == kui_inline_edit::EditPhase.Saving);

    // Stale rev 1 error ignored
    ie.finish_err(1, "stale");
    assert(ie.phase() == kui_inline_edit::EditPhase.Saving);

    // Host completes rev 2
    ie.finish_ok(2);
    assert(ie.phase() == kui_inline_edit::EditPhase.Saved);
    assert(ie.saved() == "Polaris");

    // Re-open, type "scratch", press Escape -> saved still "Polaris", trigger refocused
    let _ = step_ie(ie, ui2, dl2);
    click_target(ui2, trig);
    let _ = step_ie(ie, ui2, dl2);
    kui_ui::type_text(ui2, "scratch");
    kui_ui::press_key(ui2, "Escape");
    let _ = step_ie(ie, ui2, dl2);
    assert(ie.phase() == kui_inline_edit::EditPhase.Idle);
    assert(ie.saved() == "Polaris");
    assert(ui2.is_focused(trig));

    kui_ui::set_test_clock(false);
}

// 2. Keyboard Enter / Return / Space on resting trigger enters Editing WITHOUT same-frame submit!
fn test_keyboard_enter_opens_without_same_frame_submit() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_globals(ui);

    var ie = kui_inline_edit::new("kbd-name", "Project name", "Atlas");
    let trig = ie.trigger_id();
    let ed_id = ie.editor_id();
    let _ = step_ie(ie, ui, dl);

    // Enter opens Editing without immediately submitting on the same frame
    ui.set_focus(trig, true);
    kui_ui::press_key(ui, "Enter");
    let req_open = step_ie(ie, ui, dl);
    assert(!req_open.submitted);
    assert(ie.phase() == kui_inline_edit::EditPhase.Editing);
    assert(ui.is_focused(ed_id));
    assert(ie.editor.select_all);
    assert(ie.editor.text_value() == "Atlas");

    // Next frame: typing replaces selection and Enter submits cleanly
    kui_ui::type_text(ui, "Nova");
    kui_ui::press_key(ui, "Enter");
    let req_sub = step_ie(ie, ui, dl);
    assert(req_sub.submitted && req_sub.value == "Nova");
    assert(ie.phase() == kui_inline_edit::EditPhase.Saving);
    assert(ui.is_focused(trig));
    ie.finish_ok(req_sub.revision);
    let _ = step_ie(ie, ui, dl);

    // Return opens Editing without same-frame submit
    ui.set_focus(trig, true);
    kui_ui::press_key(ui, "Return");
    let req_ret = step_ie(ie, ui, dl);
    assert(!req_ret.submitted);
    assert(ie.phase() == kui_inline_edit::EditPhase.Editing);
    assert(ui.is_focused(ed_id));
    kui_ui::press_key(ui, "Escape");
    let _ = step_ie(ie, ui, dl);
    assert(ie.phase() == kui_inline_edit::EditPhase.Idle);

    // Space (even with trailing TextInput(' ') in the same frame) opens Editing without wiping text!
    ui.set_focus(trig, true);
    kui_ui::press_key(ui, "Space");
    kui_ui::type_text(ui, " ");
    let req_sp = step_ie(ie, ui, dl);
    assert(!req_sp.submitted);
    assert(ie.phase() == kui_inline_edit::EditPhase.Editing);
    assert(ie.editor.text_value() == "Nova");
    assert(ie.editor.select_all);
}

// 3. Multiline Shift+Enter inserts newline while plain Enter submits; height shapes to clamped wrapped rows.
fn test_multiline_shift_enter_plain_enter_and_row_heights() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_globals(ui);

    var ie = kui_inline_edit::new("desc", "Description", "Short note").multiline();
    let trig = ie.trigger_id();
    let shell_id = kui_ui::eid_child(kui_ui::eid_hash("desc"), "shell");

    let _ = step_ie(ie, ui, dl);
    click_target(ui, trig);
    let _ = step_ie(ie, ui, dl);
    assert(ie.phase() == kui_inline_edit::EditPhase.Editing);
    // 1 line clamps to min 2 rows -> 2 * 21 + 8 = 50px
    assert(abs(ui.bounds_of(shell_id).size.height - 50.0) < 0.5);

    // Type "  Line 1", Shift+Enter, "Line 2", Shift+Return, "Line 3  "
    kui_ui::type_text(ui, "  Line 1");
    kui_ui::press_key(ui, "Enter", true);
    kui_ui::type_text(ui, "Line 2");
    kui_ui::press_key(ui, "Return", true);
    kui_ui::type_text(ui, "Line 3  ");
    let req_nl = step_ie(ie, ui, dl);
    assert(!req_nl.submitted);
    assert(ie.phase() == kui_inline_edit::EditPhase.Editing);
    assert(ie.editor.text_value() == "  Line 1\nLine 2\nLine 3  ");
    // 3 explicit rows -> 3 * 21 + 8 = 71px
    assert(abs(ui.bounds_of(shell_id).size.height - 71.0) < 0.5);

    // Plain Enter submits, trimming outer whitespace while preserving internal newlines
    kui_ui::press_key(ui, "Enter");
    let req_sub = step_ie(ie, ui, dl);
    assert(req_sub.submitted);
    assert(req_sub.value == "Line 1\nLine 2\nLine 3");
    assert(ie.phase() == kui_inline_edit::EditPhase.Saving);
    assert(ui.is_focused(trig));
    ie.finish_ok(req_sub.revision);
    let _ = step_ie(ie, ui, dl);
    assert(ie.saved() == "Line 1\nLine 2\nLine 3");

    // Max row clamp at 9 rows -> 9 * 21 + 8 = 197px
    click_target(ui, trig);
    let _ = step_ie(ie, ui, dl);
    kui_ui::type_text(ui, "1");
    var nl_i: i64 = 0;
    while nl_i < 11 {
        kui_ui::press_key(ui, "Return", true);
        kui_ui::type_text(ui, "x");
        nl_i += 1;
    }
    let _ = step_ie(ie, ui, dl);
    assert(ie.phase() == kui_inline_edit::EditPhase.Editing);
    assert(abs(ui.bounds_of(shell_id).size.height - 197.0) < 0.5);
}

// 4. Single-line whitespace collapse & unchanged no-op submit.
fn test_single_line_whitespace_collapse() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_globals(ui);

    var ie = kui_inline_edit::new("ws", "Project name", "Atlas web app");
    let trig = ie.trigger_id();
    let _ = step_ie(ie, ui, dl);

    // Submitting same text with extra internal/outer spaces collapses to equal -> Idle (no SaveRequest)
    click_target(ui, trig);
    let _ = step_ie(ie, ui, dl);
    kui_ui::type_text(ui, "   Atlas   web   app  ");
    kui_ui::press_key(ui, "Enter");
    let req_same = step_ie(ie, ui, dl);
    assert(!req_same.submitted);
    assert(ie.phase() == kui_inline_edit::EditPhase.Idle);
    assert(ie.revision() == 0);

    // Submitting new text with runs of spaces/tabs collapses internal runs to single spaces
    click_target(ui, trig);
    let _ = step_ie(ie, ui, dl);
    kui_ui::type_text(ui, "  North   Star    Labs  ");
    kui_ui::press_key(ui, "Enter");
    let req_new = step_ie(ie, ui, dl);
    assert(req_new.submitted);
    assert(req_new.value == "North Star Labs");
    assert(ie.phase() == kui_inline_edit::EditPhase.Saving);
    // Resting aria_label shows "{label}: {displayed}" with pending draft
    let trig_ni = find_node_by_eid(ui, trig);
    assert(trig_ni >= 0);
    let aria = ui.node_str(ui.nodes[trig_ni].aria_offset, ui.nodes[trig_ni].aria_len);
    assert(aria == "Project name: North Star Labs");
}

fn min_three_chars(trimmed: const u8[:]) -> const u8[:] {
    if trimmed.len == 0 { return "Name cannot be blank."; }
    if trimmed.len < 3 { return "Use at least 3 characters."; }
    ""
}

// 5. Persisted empty validation error, custom validator hook, and host `fail_validation`.
fn test_persisted_validation_error_and_validators() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_globals(ui);

    var ie = kui_inline_edit::new("val-field", "Project name", "Atlas")
        .require_non_empty("Give the project a name.");
    let trig = ie.trigger_id();
    let shell_id = kui_ui::eid_child(kui_ui::eid_hash("val-field"), "shell");
    let msg_id = ie.message_id();
    let p = kui::paint_get();

    let _ = step_ie(ie, ui, dl);
    click_target(ui, trig);
    let _ = step_ie(ie, ui, dl);

    // Clear all (select_all is true) + Enter -> validation fails
    kui_ui::press_key(ui, "Backspace");
    kui_ui::press_key(ui, "Enter");
    let req_bad = step_ie(ie, ui, dl);
    assert(!req_bad.submitted);
    assert(ie.phase() == kui_inline_edit::EditPhase.Editing);
    assert(ie.message() == "Give the project a name.");
    assert(kui_ui::drawlist_has_text(dl, "Give the project a name."));

    // Next frame with NO input: validation error MUST persist (not vanish!)
    let req_next = step_ie(ie, ui, dl);
    assert(!req_next.submitted);
    assert(ie.phase() == kui_inline_edit::EditPhase.Editing);
    assert(ie.message() == "Give the project a name.");
    assert(kui_ui::drawlist_has_text(dl, "Give the project a name."));
    let msg_ni = find_node_by_eid(ui, msg_id);
    assert(msg_ni >= 0 && ui.nodes[msg_ni].style.role == kgpui::Role.Alert);
    assert(abs(ui.nodes[msg_ni].style.gap_x - 6.0) < 0.01);
    let sh_ni = find_node_by_eid(ui, shell_id);
    assert(sh_ni >= 0 && kui_ui::hsla_eq(ui.nodes[sh_ni].style.border_color, p.danger));

    // Typing valid text clears the persisted validation error immediately
    kui_ui::type_text(ui, "Z");
    let _ = step_ie(ie, ui, dl);
    assert(ie.message().len == 0);
    let sh_ni2 = find_node_by_eid(ui, shell_id);
    assert(sh_ni2 >= 0 && kui_ui::hsla_eq(ui.nodes[sh_ni2].style.border_color, p.ink));

    // Custom validator via render_with
    var custom = kui_inline_edit::new("custom", "Slug", "atlas");
    let c_trig = custom.trigger_id();
    let _ = step_ie_with(custom, ui, dl, 720.0, 520.0, min_three_chars);
    click_target(ui, c_trig);
    let _ = step_ie_with(custom, ui, dl, 720.0, 520.0, min_three_chars);
    kui_ui::type_text(ui, "ab");
    kui_ui::press_key(ui, "Enter");
    let creq = step_ie_with(custom, ui, dl, 720.0, 520.0, min_three_chars);
    assert(!creq.submitted && custom.message() == "Use at least 3 characters.");
    // Persists across idle frame
    let _ = step_ie_with(custom, ui, dl, 720.0, 520.0, min_three_chars);
    assert(custom.message() == "Use at least 3 characters.");
    // Adding 3rd char clears error
    kui_ui::type_text(ui, "c");
    let _ = step_ie_with(custom, ui, dl, 720.0, 520.0, min_three_chars);
    assert(custom.message().len == 0);

    // Host-driven fail_validation(msg) after submit reverts Saving -> Editing and persists
    kui_ui::press_key(ui, "Enter");
    let creq2 = step_ie_with(custom, ui, dl, 720.0, 520.0, min_three_chars);
    assert(creq2.submitted && custom.phase() == kui_inline_edit::EditPhase.Saving);
    custom.fail_validation("Slug already taken.");
    assert(custom.phase() == kui_inline_edit::EditPhase.Editing);
    assert(custom.message() == "Slug already taken.");
    let _ = step_ie_with(custom, ui, dl, 720.0, 520.0, min_three_chars);
    assert(custom.message() == "Slug already taken.");
}

// 6. Blur & outside-click auto-submit, Cancel precedence (single-frame & split two-frame), Save button, & set_saved.
fn test_blur_outside_click_cancel_and_set_saved() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_globals(ui);

    var ie = kui_inline_edit::new("blur-test", "Project name", "Atlas");
    let trig = ie.trigger_id();
    let save_id = ie.save_button_id();
    let cancel_id = ie.cancel_button_id();
    let _ = step_ie(ie, ui, dl);

    // A. Click outside auto-submits WITHOUT stealing focus back to trigger
    click_target(ui, trig);
    let _ = step_ie(ie, ui, dl);
    kui_ui::type_text(ui, "Orion");
    let _ = step_ie(ie, ui, dl);
    click_at(ui, 8.0, 8.0);
    let req_out = step_ie(ie, ui, dl);
    assert(req_out.submitted && req_out.value == "Orion");
    assert(ie.phase() == kui_inline_edit::EditPhase.Saving);
    assert(!ui.is_focused(trig));
    ie.finish_ok(req_out.revision);
    let _ = step_ie(ie, ui, dl);
    assert(ie.saved() == "Orion");

    // B. Focus blur (`ui.clear_focus()`) auto-submits via EditEvent.Blurred
    click_target(ui, trig);
    let _ = step_ie(ie, ui, dl);
    kui_ui::type_text(ui, "Vega");
    let _ = step_ie(ie, ui, dl);
    ui.clear_focus();
    let req_blur = step_ie(ie, ui, dl);
    assert(req_blur.submitted && req_blur.value == "Vega");
    assert(ie.phase() == kui_inline_edit::EditPhase.Saving);
    ie.finish_ok(req_blur.revision);
    let _ = step_ie(ie, ui, dl);
    assert(ie.saved() == "Vega");

    // C. Single-frame Cancel button click cancels (NOT auto-submitted by blur) and restores focus to trigger
    click_target(ui, trig);
    let _ = step_ie(ie, ui, dl);
    kui_ui::type_text(ui, "ShouldNotSave");
    let _ = step_ie(ie, ui, dl);
    click_target(ui, cancel_id);
    let req_can = step_ie(ie, ui, dl);
    assert(!req_can.submitted);
    assert(ie.phase() == kui_inline_edit::EditPhase.Idle);
    assert(ie.saved() == "Vega");
    assert(ui.is_focused(trig));

    // D. Two-frame split Cancel click (MouseDown frame 1 -> MouseUp frame 2) must NOT submit on frame 1!
    click_target(ui, trig);
    let _ = step_ie(ie, ui, dl);
    kui_ui::type_text(ui, "SplitCancel");
    let _ = step_ie(ie, ui, dl);
    let cb = ui.bounds_of(cancel_id);
    let cx = cb.origin.x + cb.size.width * 0.5;
    let cy = cb.origin.y + cb.size.height * 0.5;
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: cx, y: cy, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: cx, y: cy, button: 1, clicks: 1, .. }, "");
    let req_half = step_ie(ie, ui, dl);
    assert(!req_half.submitted && ie.phase() == kui_inline_edit::EditPhase.Editing);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: cx, y: cy, button: 1, clicks: 1, .. }, "");
    let req_done = step_ie(ie, ui, dl);
    assert(!req_done.submitted && ie.phase() == kui_inline_edit::EditPhase.Idle);
    assert(ie.saved() == "Vega" && ui.is_focused(trig));

    // E. Save button click submits AND restores focus to trigger
    click_target(ui, trig);
    let _ = step_ie(ie, ui, dl);
    kui_ui::type_text(ui, "Lyra");
    let _ = step_ie(ie, ui, dl);
    click_target(ui, save_id);
    let req_save = step_ie(ie, ui, dl);
    assert(req_save.submitted && req_save.value == "Lyra");
    assert(ie.phase() == kui_inline_edit::EditPhase.Saving);
    assert(ui.is_focused(trig));

    // F. set_saved() while Saving invalidates the in-flight revision and resets phase to Idle
    let stale_rev = req_save.revision;
    ie.set_saved("ExternalUpdate");
    assert(ie.saved() == "ExternalUpdate");
    assert(ie.phase() == kui_inline_edit::EditPhase.Idle);
    assert(ie.revision() == stale_rev + 1);
    ie.finish_ok(stale_rev);
    assert(ie.saved() == "ExternalUpdate");
}

// 7. Real caret positioning, selection highlight, 23px single-line width formula, Save hover_bg, & demo state retention.
fn test_caret_selection_metrics_and_demo_retention() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_globals(ui);

    var ie = kui_inline_edit::new("title", "Project name", "Atlas");
    let trig = ie.trigger_id();
    let ed_id = ie.editor_id();
    let shell_id = kui_ui::eid_child(kui_ui::eid_hash("title"), "shell");
    let save_id = ie.save_button_id();
    let p = kui::paint_get();

    let _ = step_ie(ie, ui, dl);
    click_target(ui, trig);
    let _ = step_ie(ie, ui, dl);

    // Single-line editor width uses measured formula (NOT flex_1 ~326px!), height == 36px, font == 23px
    let vw720: f32 = 720.0;
    let expected_w = min(max(110.0, kui::label_advance("Atlas", 23.0) + 20.0), max(60.0, min(vw720, 440.0) - 118.0));
    let sh_b = ui.bounds_of(shell_id);
    assert(abs(sh_b.size.height - 36.0) < 0.5);
    assert(abs(sh_b.size.width - expected_w) < 0.5);
    assert(sh_b.size.width < 200.0);

    // Save button hover_bg uses p.hover
    let save_ni = find_node_by_eid(ui, save_id);
    assert(save_ni >= 0 && ui.nodes[save_ni].has_hover_bg);
    assert(kui_ui::hsla_eq(ui.nodes[save_ni].hover_bg, p.hover));

    // While select_all == true, selection highlight child exists (first child of editor node, before text)
    let ed_ni = find_node_by_eid(ui, ed_id);
    assert(ed_ni >= 0);
    assert(ui.nodes[ed_ni].child_count == 2); // [selection_overlay, text_el]
    let sel_idx = ui.nodes[ed_ni].first_child;
    assert(!ui.nodes[sel_idx].style.bg.is_transparent());
    let txt_idx = ui.nodes[sel_idx].next_sibling;
    assert(abs(ui.nodes[txt_idx].style.text_size - 23.0) < 0.01);

    // Move caret with Left (cursor=0), Right x3 (cursor=3), End (cursor=5) -> real caret moves horizontally!
    kui_ui::press_key(ui, "Left");
    let _ = step_ie(ie, ui, dl);
    assert(!ie.editor.select_all && ie.editor.cursor == 0);
    let ed_ni0 = find_node_by_eid(ui, ed_id);
    let caret0 = ui.nodes[ed_ni0].last_child;
    let x0 = ui.nodes[caret0].layout_bounds.origin.x;

    kui_ui::press_key(ui, "Right");
    kui_ui::press_key(ui, "Right");
    kui_ui::press_key(ui, "Right");
    let _ = step_ie(ie, ui, dl);
    assert(ie.editor.cursor == 3);
    let ed_ni3 = find_node_by_eid(ui, ed_id);
    let caret3 = ui.nodes[ed_ni3].last_child;
    let x3 = ui.nodes[caret3].layout_bounds.origin.x;

    kui_ui::press_key(ui, "End");
    let _ = step_ie(ie, ui, dl);
    assert(ie.editor.cursor == 5);
    let ed_ni5 = find_node_by_eid(ui, ed_id);
    let caret5 = ui.nodes[ed_ni5].last_child;
    let x5 = ui.nodes[caret5].layout_bounds.origin.x;

    assert(x3 > x0 + 15.0);
    assert(x5 > x3 + 12.0);

    // Demo retains select_all and cursor across consecutive frames (never wiped by set_text)
    var dui = kui_ui::Ui { .. };
    var ddl = kui_ui::DrawList { .. };
    reset_globals(dui);
    step_demo(dui, ddl);
    let d_trig = kui_inline_edit::trigger_id(kui_inline_edit::demo_state_mut(dui).name);
    click_target(dui, d_trig);
    step_demo(dui, ddl);
    assert(kui_inline_edit::demo_state_mut(dui).name.editor.select_all);
    // Idle frame must keep select_all == true!
    step_demo(dui, ddl);
    assert(kui_inline_edit::demo_state_mut(dui).name.editor.select_all);
    // Move cursor to 0 and step idle frame -> cursor stays 0!
    kui_ui::press_key(dui, "Left");
    step_demo(dui, ddl);
    assert(kui_inline_edit::demo_state_mut(dui).name.editor.cursor == 0);
    step_demo(dui, ddl);
    assert(kui_inline_edit::demo_state_mut(dui).name.editor.cursor == 0);
}

// 8. Spinner rotation (5 turns/s), Saved checkmark fade (0.2s in, 1.6s total), & reduced_motion preserves 450ms async Saving!
fn test_motion_spinner_saved_check_and_reduced_motion_async() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_globals(ui);
    kui_ui::set_test_clock(true, 1.0);

    var ie = kui_inline_edit::new("mot", "Project name", "Atlas");
    let trig = ie.trigger_id();
    let _ = step_ie(ie, ui, dl);
    click_target(ui, trig);
    let _ = step_ie(ie, ui, dl);
    kui_ui::type_text(ui, "Nova");
    kui_ui::press_key(ui, "Enter");
    let req = step_ie(ie, ui, dl);
    assert(req.submitted && ie.phase() == kui_inline_edit::EditPhase.Saving);

    // Spinner geometry at t=0.0 vs t=0.05 (0.25 turn at 5 turns/s) vs t=0.20 (1.0 full turn)
    assert(dl.vertices.len > 10);
    let v0_x = dl.vertices[0].x;
    let v0_y = dl.vertices[0].y;

    kui_ui::advance_test_clock(0.05);
    let _ = step_ie(ie, ui, dl);
    let v1_x = dl.vertices[0].x;
    let v1_y = dl.vertices[0].y;
    assert(abs(v1_x - v0_x) + abs(v1_y - v0_y) > 0.5);

    kui_ui::advance_test_clock(0.15); // total 0.20s == 1.0 turn at 5 turns/s
    let _ = step_ie(ie, ui, dl);
    let v2_x = dl.vertices[0].x;
    let v2_y = dl.vertices[0].y;
    assert(abs(v2_x - v0_x) < 0.05 && abs(v2_y - v0_y) < 0.05);

    // Saved checkmark fades in over 0.2s and stays visible until 1.6s
    ie.finish_ok(req.revision);
    kui_ui::advance_test_clock(0.10);
    let _ = step_ie(ie, ui, dl);
    let trig_ni1 = find_node_by_eid(ui, trig);
    let check_wrap1 = ui.nodes[trig_ni1].last_child;
    assert(abs(ui.nodes[check_wrap1].style.opacity - 0.5) < 0.05);

    kui_ui::advance_test_clock(0.15); // 0.25s -> full opacity 1.0
    let _ = step_ie(ie, ui, dl);
    let trig_ni2 = find_node_by_eid(ui, trig);
    let check_wrap2 = ui.nodes[trig_ni2].last_child;
    assert(abs(ui.nodes[check_wrap2].style.opacity - 1.0) < 0.01);

    kui_ui::advance_test_clock(1.40); // 1.65s >= 1.6s -> back to resting hover pencil
    let _ = step_ie(ie, ui, dl);
    let trig_ni3 = find_node_by_eid(ui, trig);
    let pen_wrap_hov = ui.nodes[trig_ni3].last_child;
    // Mouse is still over trigger from earlier click -> pencil shows on hover (opacity 1.0)
    assert(abs(ui.nodes[pen_wrap_hov].style.opacity - 1.0) < 0.01);
    // Moving pointer away hides resting pencil (opacity 0.0)
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: 0.0, y: 0.0, .. }, "");
    let _ = step_ie(ie, ui, dl);
    let trig_ni4 = find_node_by_eid(ui, trig);
    let pen_wrap_rest = ui.nodes[trig_ni4].last_child;
    assert(abs(ui.nodes[pen_wrap_rest].style.opacity - 0.0) < 0.01);

    // Reduced motion MUST NOT skip the 450ms async save delay in demo()!
    var rm_ui = kui_ui::Ui { .. };
    var rm_dl = kui_ui::DrawList { .. };
    reset_globals(rm_ui);
    rm_ui.reduced_motion = true;
    kui::theme_global_mut().reduced_motion = true;
    kui_ui::set_test_clock(true, 50.0);

    step_demo(rm_ui, rm_dl);
    let d_trig = kui_inline_edit::trigger_id(kui_inline_edit::demo_state_mut(rm_ui).name);
    click_target(rm_ui, d_trig);
    step_demo(rm_ui, rm_dl);
    kui_ui::type_text(rm_ui, "Polaris");
    kui_ui::press_key(rm_ui, "Enter");
    step_demo(rm_ui, rm_dl);
    assert(kui_inline_edit::demo_state_mut(rm_ui).name.phase() == kui_inline_edit::EditPhase.Saving);

    // At 250ms (< 450ms): MUST STILL be Saving under reduced_motion!
    kui_ui::advance_test_clock(0.25);
    step_demo(rm_ui, rm_dl);
    assert(kui_inline_edit::demo_state_mut(rm_ui).name.phase() == kui_inline_edit::EditPhase.Saving);
    assert(kui_inline_edit::demo_state_mut(rm_ui).name.saved() == "Atlas web app");

    // At 460ms (>= 450ms): resolves cleanly to Saved & "Polaris"
    kui_ui::advance_test_clock(0.21);
    step_demo(rm_ui, rm_dl);
    assert(kui_inline_edit::demo_state_mut(rm_ui).name.phase() == kui_inline_edit::EditPhase.Saved);
    assert(kui_inline_edit::demo_state_mut(rm_ui).name.saved() == "Polaris");
    assert(kui_ui::drawlist_has_text(rm_dl, "Last edited by you just now"));

    kui_ui::set_test_clock(false);
    kui::reset_theme();
}

// 9. Desktop & narrow mobile (320px / 280px) layout, resting row hugging + hover pencil, Retry 14px face, & EN/ZH localization.
fn test_desktop_mobile_layout_hover_and_bilingual() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_globals(ui);
    kui_ui::set_test_clock(true, 100.0);

    // Desktop 720x520
    step_demo(ui, dl, 720.0, 520.0);
    let card_ni = kui_ui::find_node_by_id(ui, "inline-edit-card");
    let notice_ni = kui_ui::find_node_by_id(ui, "inline-edit-notice");
    assert(card_ni >= 0 && notice_ni >= 0);
    assert(abs(ui.nodes[card_ni].layout_bounds.size.width - 440.0) < 0.5);
    assert(abs(ui.nodes[card_ni].style.padding.bottom - 32.0) < 0.01);
    // Notice is a direct child of card (outside border_t div) with mt(-10.0)
    assert(ui.nodes[notice_ni].parent == card_ni);
    assert(abs(ui.nodes[notice_ni].style.margin.top - (-10.0)) < 0.01);

    // Resting title row hugs text (width < 260px inside 390px card), px=2, gap=5, aria_label="{label}: {displayed}"
    let name_trig = kui_inline_edit::trigger_id(kui_inline_edit::demo_state_mut(ui).name);
    let trig_ni = find_node_by_eid(ui, name_trig);
    assert(trig_ni >= 0);
    let trig_b = ui.bounds_of(name_trig);
    assert(trig_b.size.width > 120.0 && trig_b.size.width < 260.0);
    assert(abs(ui.nodes[trig_ni].style.padding.left - 2.0) < 0.01);
    assert(abs(ui.nodes[trig_ni].style.gap_x - 5.0) < 0.01);
    let aria_en = ui.node_str(ui.nodes[trig_ni].aria_offset, ui.nodes[trig_ni].aria_len);
    assert(aria_en == "Project name: Atlas web app");

    // Pencil icon opacity 0.0 at rest -> 1.0 on hover with ZERO layout shift
    let pen_rest = ui.nodes[trig_ni].last_child;
    assert(abs(ui.nodes[pen_rest].style.opacity - 0.0) < 0.01);
    assert(kui_ui::hover_eid(ui, name_trig));
    step_demo(ui, dl, 720.0, 520.0);
    let trig_ni_hov = find_node_by_eid(ui, name_trig);
    let pen_hov = ui.nodes[trig_ni_hov].last_child;
    assert(abs(ui.nodes[pen_hov].style.opacity - 1.0) < 0.01);
    assert(abs(ui.bounds_of(name_trig).size.width - trig_b.size.width) < 0.05);

    // Check Retry button uses 14.0px face() style when Failed
    let fail_id = kui_ui::eid_hash("fail");
    click_target(ui, fail_id);
    step_demo(ui, dl, 720.0, 520.0);
    click_target(ui, name_trig);
    step_demo(ui, dl, 720.0, 520.0);
    kui_ui::type_text(ui, "Temp");
    kui_ui::press_key(ui, "Enter");
    step_demo(ui, dl, 720.0, 520.0);
    kui_ui::advance_test_clock(0.50);
    step_demo(ui, dl, 720.0, 520.0);
    let retry_id = kui_inline_edit::retry_button_id(kui_inline_edit::demo_state_mut(ui).name);
    let retry_ni = find_node_by_eid(ui, retry_id);
    assert(retry_ni >= 0);
    assert(abs(ui.nodes[retry_ni].layout_bounds.size.height - 24.0) < 0.5);
    assert(abs(ui.nodes[retry_ni].style.text_size - 14.0) < 0.01);

    // Narrow mobile 320px & ultra-narrow 280px (below old 312px overflow threshold!)
    let widths: f32[2] = [320.0, 280.0];
    var wi: i64 = 0;
    while wi < widths.len {
        let vw = widths[wi];
        var mui = kui_ui::Ui { .. };
        var mdl = kui_ui::DrawList { .. };
        reset_globals(mui);

        step_demo(mui, mdl, vw, 560.0);
        let mc_ni = kui_ui::find_node_by_id(mui, "inline-edit-card");
        assert(mc_ni >= 0);
        let card_b = mui.nodes[mc_ni].layout_bounds;
        assert(abs(card_b.size.width - (vw - 32.0)) < 0.5);
        let card_right = card_b.origin.x + card_b.size.width;

        // Open single-line Project name editing with a very long string -> buttons stay inside card!
        let m_name_trig = kui_inline_edit::trigger_id(kui_inline_edit::demo_state_mut(mui).name);
        let m_cancel_id = kui_inline_edit::cancel_button_id(kui_inline_edit::demo_state_mut(mui).name);
        click_target(mui, m_name_trig);
        step_demo(mui, mdl, vw, 560.0);
        kui_ui::type_text(mui, "Very Long Project Title That Must Clamp Cleanly");
        step_demo(mui, mdl, vw, 560.0);
        let cancel_b = mui.bounds_of(m_cancel_id);
        assert(cancel_b.size.width == 28.0);
        assert(cancel_b.origin.x + cancel_b.size.width <= card_right - 20.0);

        // Cancel and open multiline Description -> buttons stay inside card!
        click_target(mui, m_cancel_id);
        step_demo(mui, mdl, vw, 560.0);
        let m_desc_trig = kui_inline_edit::trigger_id(kui_inline_edit::demo_state_mut(mui).desc);
        let m_desc_cancel = kui_inline_edit::cancel_button_id(kui_inline_edit::demo_state_mut(mui).desc);
        click_target(mui, m_desc_trig);
        step_demo(mui, mdl, vw, 560.0);
        let dc_b = mui.bounds_of(m_desc_cancel);
        assert(dc_b.size.width == 28.0);
        assert(dc_b.origin.x + dc_b.size.width <= card_right - 20.0);
        wi += 1;
    }

    // Chinese localization via BOTH ui.chinese and kui::UiLanguage.Chinese
    var zui = kui_ui::Ui { .. };
    var zdl = kui_ui::DrawList { .. };
    reset_globals(zui);
    kui::set_ui_language(kui::UiLanguage.Chinese);
    step_demo(zui, zdl, 720.0, 520.0);
    assert(kui_ui::drawlist_has_text(zdl, "项目名称"));
    assert(kui_ui::drawlist_has_text(zdl, "Atlas 网页应用"));
    assert(kui_ui::drawlist_has_text(zdl, "描述"));
    assert(kui_ui::drawlist_has_text(zdl, "下次保存失败"));
    assert(kui_ui::drawlist_has_text(zdl, "上次编辑：Emma Collins，9 月 15 日星期一"));

    // Trigger empty validation in Chinese
    let z_trig = kui_inline_edit::trigger_id(kui_inline_edit::demo_state_mut(zui).name);
    click_target(zui, z_trig);
    step_demo(zui, zdl, 720.0, 520.0);
    kui_ui::press_key(zui, "Backspace");
    kui_ui::press_key(zui, "Enter");
    step_demo(zui, zdl, 720.0, 520.0);
    assert(kui_ui::drawlist_has_text(zdl, "请填写项目名称。"));

    // Switch back to English via global and enable via ui.chinese
    kui::set_ui_language(kui::UiLanguage.English);
    var zui2 = kui_ui::Ui { .. };
    var zdl2 = kui_ui::DrawList { .. };
    reset_globals(zui2);
    zui2.chinese = true;
    step_demo(zui2, zdl2, 720.0, 520.0);
    assert(kui_ui::drawlist_has_text(zdl2, "项目名称"));
    assert(kui_ui::drawlist_has_text(zdl2, "Atlas 网页应用"));

    kui_ui::set_test_clock(false);
    kui::reset_theme();
}
