// Comprehensive parity tests for KUI `run-controls` (RunControls):
//   1. Direct port of Rust `split_stream_words_preserves_paragraph_breaks_and_word_indices`
//   2. Direct port of Rust `defaults_use_act_mode_and_ask_first_posture`
//   3. Default story visual & layout parity (`b9_run_controls_rust_desk.png`):
//      `max_w(520)`, `pro_card_shadow`, `max_h(340)` scroll log, prompt bubble `relative(0.84)` + `rounded_br(4)`,
//      inline steer pill before `"Three"`, inline 7x14 block caret right after last streamed word,
//      real `kui::Editor` composer (no fake static buttons), `Role.Region` / `RadioButton` / `aria_expanded`
//   4. Real `kui::Editor` typing + `Return` mid-run steer (multiple arbitrary dynamic steers) +
//      `Alt+Return` (`Option+Return`) queueing (arbitrary dynamic queue) + `Idle`/`Done` new turn send
//   5. `Escape` stop + Stopped (`p.faint` 2x14) & Error (`p.red_ink` 2x14) cut markers + exact-word
//      `Resume` + `simulate_error` + `Retry from here` + `Retry` (word 0) + `Dismiss` + typed events
//   6. Running queued message sends THAT queued message's actual text (both `Idle` & `Done`) + unqueue
//   7. Floating `.overlay()` permission popover (`zero height jump`, floats above trigger, `shadow_lg`,
//      outside-click dismissal, `Escape` closes popover without stopping run) + `Chat`/`Act` `ArrowLeft`/`ArrowRight`
//   8. Streaming advances to `Done` under reduced motion (NEVER frozen!) + overlay `pro_timed_toast` auto-dismiss
//   9. `with_loading`, `with_empty`, custom builders, dark mode, & EN/ZH bilingual rendering
//  10. Responsive desktop (1280x760) vs mobile (390x760 `compact < 420`) + session-isolated `demo(ui)`
//      + backwards-compatible `render_run_controls(ui, id_name)`

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.run_controls;

fn rc_frame(
    rc: kui_run_controls::RunControls&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
    stage_pad_x: f32 = 0.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = rc.render(ui);
    var root = kui_ui::div(ui).size_full();
    if stage_pad_x > 0.0 {
        root = root.px_pad(stage_pad_x);
    }
    root = root.child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn demo_frame(
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = kui_run_controls::demo(ui);
    let root = kui_ui::div(ui).size_full().child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn click_at(ui: kui_ui::Ui&, x: f32, y: f32) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x, y: y, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: x, y: y, button: 1, clicks: 1, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: x, y: y, button: 1, clicks: 1, .. }, "");
}

fn click_eid(ui: kui_ui::Ui&, target: u64) {
    let b = ui.bounds_of(target);
    assert(b.size.width > 0.0 && b.size.height > 0.0);
    click_at(ui, b.origin.x + b.size.width * 0.5, b.origin.y + b.size.height * 0.5);
}

fn press_key(ui: kui_ui::Ui&, key_name: const u8[:], alt_mod: bool = false) {
    ui.push_event_key(
        kui_ui::UiEvent {
            kind: kui_ui::UiEventKind.KeyDown,
            alt: alt_mod,
            ..
        },
        key_name,
    );
}

fn type_ascii(ui: kui_ui::Ui&, text: const u8[:]) {
    var idx: i64 = 0;
    while idx < text.len {
        ui.push_event_key(
            kui_ui::UiEvent {
                kind: kui_ui::UiEventKind.TextInput,
                codepoint: text[idx],
                ..
            },
            "",
        );
        idx += 1;
    }
}

fn find_node_by_eid(ui: const kui_ui::Ui&, target: u64) -> i32 {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        if ui.nodes[idx].eid == target { return idx as i32; }
        idx += 1;
    }
    -1
}

fn find_text_cmd_exact(dl: const kui_ui::DrawList&, needle: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < dl.texts.len {
        let s = kui_ui::text_slice(dl, dl.texts[idx]);
        if s == needle { return idx; }
        idx += 1;
    }
    -1
}

fn has_text_exact(dl: const kui_ui::DrawList&, needle: const u8[:]) -> bool {
    find_text_cmd_exact(dl, needle) >= 0
}

fn has_text_substr(dl: const kui_ui::DrawList&, needle: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < dl.texts.len {
        let s = kui_ui::text_slice(dl, dl.texts[idx]);
        if needle.len <= s.len {
            var pos: i64 = 0;
            while pos + needle.len <= s.len {
                if s[pos..(pos + needle.len)] == needle { return true; }
                pos += 1;
            }
        }
        idx += 1;
    }
    false
}

// 1. Direct port of Rust unit test `split_stream_words_preserves_paragraph_breaks_and_word_indices`
fn test_split_stream_words_preserves_paragraph_breaks_and_word_indices() {
    let words = kui_run_controls::split_stream_words(kui_run_controls::default_answer_text());
    assert(words.len > 70);
    assert(words[0] == "Day");
    assert(words[33] == "Ladra.");
    assert(words[34] == "\n\n");
    assert(words[35] == "Three");

    var has_para_break = false;
    var idx: i64 = 0;
    while idx < words.len {
        if words[idx] == "\n\n" {
            has_para_break = true;
            break;
        }
        idx += 1;
    }
    assert(has_para_break);
}

// 2. Direct port of Rust unit test `defaults_use_act_mode_and_ask_first_posture`
fn test_defaults_use_act_mode_and_ask_first_posture() {
    assert(kui_run_controls::default_mode() == kui_run_controls::RunMode.Act);
    assert(kui_run_controls::default_permission() == kui_run_controls::RunPermission.AskFirst);
    assert(kui_run_controls::default_status() == kui_run_controls::RunControlStatus.Running);

    let rc = kui_run_controls::new("defaults-check");
    assert(rc.mode() == kui_run_controls::RunMode.Act);
    assert(rc.permission() == kui_run_controls::RunPermission.AskFirst);
    assert(rc.status() == kui_run_controls::RunControlStatus.Running);
    assert(rc.word_cursor() == 52);
    assert(rc.word_count() > 70);
    assert(rc.steers().len == 1);
    assert(rc.steers()[0].word_index == 35);
    assert(rc.steers()[0].text == "Keep it to three days");
    assert(rc.queue().len == 1);
    assert(rc.queue()[0].id == "q1");
    assert(rc.queue()[0].text == "Add a packing list for March weather");
}

// 3. Default story visual & layout parity (matches b9_run_controls_rust_desk.png)
fn test_default_story_visual_and_inline_caret_parity() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);

    var rc = kui_run_controls::new("run-controls");
    let base = kui_run_controls::rc_base_eid("run-controls");

    // Advance 0.7s -> cursor reaches 57 ("Grilled cuttlefish █"), matching b9_run_controls_rust_desk.png!
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    var tick: i64 = 0;
    while tick < 7 {
        kui_ui::advance_test_clock(0.10);
        rc_frame(rc, ui, dl, 1280.0, 760.0);
        tick += 1;
    }
    assert(rc.word_cursor() == 57);
    assert(rc.status() == kui_run_controls::RunControlStatus.Running);

    // Root Role.Region & aria_label
    let root_idx = find_node_by_eid(ui, base);
    assert(root_idx >= 0);
    assert(ui.nodes[root_idx].style.role == kgpui::Role.Region);
    assert(ui.node_str(ui.nodes[root_idx].aria_offset, ui.nodes[root_idx].aria_len) == "Trip planner run");

    // Outer card: max_w(520.0), pro_card_shadow
    let card_b = ui.bounds_of(kui_run_controls::outer_card_eid(base));
    assert(card_b.size.width > 500.0 && card_b.size.width <= 520.5);
    let card_idx = find_node_by_eid(ui, kui_run_controls::outer_card_eid(base));
    assert(card_idx >= 0 && ui.nodes[card_idx].style.has_shadow);

    // Log container: max_h(340.0) + overflow_y_scroll
    let log_idx = find_node_by_eid(ui, kui_run_controls::conv_log_scroll_eid(base));
    assert(log_idx >= 0);
    assert(abs(ui.nodes[log_idx].style.max_height - 340.0) < 0.01);
    assert(ui.nodes[log_idx].style.overflow_y == kui_ui::Overflow.Scroll);

    // Prompt bubble: rounded_br(4.0), rounded_tl(14.0), max_w <= 84% of inner log width
    let pb_idx = find_node_by_eid(ui, kui_run_controls::prompt_bubble_eid(base));
    assert(pb_idx >= 0);
    assert(abs(ui.nodes[pb_idx].style.corners.top_left - 14.0) < 0.01);
    assert(abs(ui.nodes[pb_idx].style.corners.bottom_right - 4.0) < 0.01);
    let pb_b = ui.bounds_of(kui_run_controls::prompt_bubble_eid(base));
    assert(pb_b.size.width <= (520.0 - 32.0) * 0.84 + 1.5);

    // Inline steer pill "Keep it to three days" sits INLINE on the same line right before "Three"!
    let steer_ti = find_text_cmd_exact(dl, "Keep it to three days");
    let three_ti = find_text_cmd_exact(dl, "Three");
    assert(steer_ti >= 0 && three_ti >= 0);
    assert(abs(dl.texts[steer_ti].y - dl.texts[three_ti].y) <= 5.0);
    assert(dl.texts[three_ti].x > dl.texts[steer_ti].x + 80.0);

    // Inline 7x14 block caret sits directly after "cuttlefish" (NOT floating on far right edge!)
    let cuttle_ti = find_text_cmd_exact(dl, "cuttlefish");
    assert(cuttle_ti >= 0);
    let caret_b = ui.bounds_of(kui_run_controls::caret_eid(base));
    assert(abs(caret_b.size.width - 7.0) < 0.5);
    assert(abs(caret_b.size.height - 14.0) < 0.5);
    let cuttle_x = dl.texts[cuttle_ti].x;
    let cuttle_cy = dl.texts[cuttle_ti].y + dl.texts[cuttle_ti].line_height * 0.5;
    let caret_cy = caret_b.origin.y + caret_b.size.height * 0.5;
    assert(caret_b.origin.x > cuttle_x + 35.0);
    assert(caret_b.origin.x < cuttle_x + 95.0);
    assert(caret_b.origin.x < card_b.origin.x + card_b.size.width * 0.72);
    assert(abs(caret_cy - cuttle_cy) <= 4.0);

    // Composer has real TextInput editor & NO fake Steer / Queue buttons when draft is empty
    let ed_idx = find_node_by_eid(ui, kui_run_controls::editor_eid(base));
    assert(ed_idx >= 0);
    assert(ui.nodes[ed_idx].style.role == kgpui::Role.TextInput);
    assert(has_text_exact(dl, "Steer the agent, or queue what's next…"));
    assert(!has_text_exact(dl, "Steer"));
    assert(!has_text_substr(dl, "Queue  ⌥↵"));
    assert(!has_text_exact(dl, "Simulate drop"));

    // Chat / Act RadioButtons + aria_toggled + Ask first + 44% + Esc to stop
    let chat_idx = find_node_by_eid(ui, kui_run_controls::mode_chat_eid(base));
    let act_idx = find_node_by_eid(ui, kui_run_controls::mode_act_eid(base));
    assert(chat_idx >= 0 && act_idx >= 0);
    assert(ui.nodes[chat_idx].style.role == kgpui::Role.RadioButton);
    assert(ui.nodes[act_idx].style.role == kgpui::Role.RadioButton);
    assert(!ui.nodes[chat_idx].style.checked && ui.nodes[act_idx].style.checked);
    assert(has_text_exact(dl, "Trip planner"));
    assert(has_text_exact(dl, "Writing · steered"));
    assert(has_text_exact(dl, "Ask first"));
    assert(has_text_exact(dl, "44%"));
    assert(has_text_exact(dl, "Esc"));
    assert(has_text_exact(dl, "to stop"));
    assert(has_text_exact(dl, "Add a packing list for March weather"));
    assert(has_text_exact(dl, "Next"));
}

// 4. Real Editor typing + Return mid-run steer + Alt+Return queueing + Idle new turn send
fn test_real_editor_steer_queue_and_idle_send() {
    kui_ui::set_test_clock(true, 200.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;

    var rc = kui_run_controls::new("editor-flow");
    let base = kui_run_controls::rc_base_eid("editor-flow");
    rc_frame(rc, ui, dl, 1280.0, 760.0);

    // Focus real editor by clicking it, type a custom steer
    click_eid(ui, kui_run_controls::editor_eid(base));
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(ui.is_focused(kui_run_controls::editor_eid(base)));

    type_ascii(ui, "Prioritize seafood tascas");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.draft() == "Prioritize seafood tascas");
    // While Running with non-empty draft: inline `Queue  ⌥↵` button & active round Send/Steer appear!
    assert(has_text_exact(dl, "Queue  ⌥↵"));
    assert(find_node_by_eid(ui, kui_run_controls::round_send_btn_eid(base)) >= 0);
    assert(find_node_by_eid(ui, kui_run_controls::round_stop_btn_eid(base)) < 0);

    // Press Return -> steers at EXACT current word_cursor, splices steer words, clears editor!
    let cursor_at_steer1 = rc.word_cursor();
    let count_before_steer = rc.word_count();
    let ctx_before = rc.context_used();
    press_key(ui, "Return");
    rc_frame(rc, ui, dl, 1280.0, 760.0);

    assert(rc.draft() == "");
    assert(rc.steers().len == 2);
    assert(rc.steers()[1].word_index == cursor_at_steer1);
    assert(rc.steers()[1].text == "Prioritize seafood tascas");
    assert(rc.word_count() > count_before_steer + 10);
    assert(rc.context_used() > ctx_before + 0.03);
    assert(has_text_exact(dl, "Prioritize seafood tascas"));

    // Advance stream & inject a 2nd dynamic steer via clicking round Send/Steer button
    kui_ui::advance_test_clock(0.10);
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.10);
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    let cursor_at_steer2 = rc.word_cursor();
    assert(cursor_at_steer2 > cursor_at_steer1);

    ui.set_focus(kui_run_controls::editor_eid(base), false);
    type_ascii(ui, "Add sunset miradouro");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    click_eid(ui, kui_run_controls::round_send_btn_eid(base));
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.steers().len == 3);
    assert(rc.steers()[2].word_index == cursor_at_steer2);
    assert(rc.steers()[2].text == "Add sunset miradouro");

    // Type custom follow-up & press Alt+Return (Option+Return) -> queues without steering!
    ui.set_focus(kui_run_controls::editor_eid(base), false);
    type_ascii(ui, "Book train to Sintra");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    press_key(ui, "Return", true);
    rc_frame(rc, ui, dl, 1280.0, 760.0);

    assert(rc.draft() == "");
    assert(rc.steers().len == 3); // NOT steered!
    assert(rc.queue().len == 2);
    assert(rc.queue()[1].id == "q-2");
    assert(rc.queue()[1].text == "Book train to Sintra");
    assert(has_text_exact(dl, "Book train to Sintra"));
    assert(has_text_exact(dl, "#2"));

    // Queue a 3rd & 4th message (testing arbitrary dynamic queue count & inline `Queue  ⌥↵` click!)
    ui.set_focus(kui_run_controls::editor_eid(base), false);
    type_ascii(ui, "Reserve Belcanto dinner");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    click_eid(ui, kui_run_controls::inline_queue_btn_eid(base));
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.queue().len == 3);
    assert(rc.queue()[2].text == "Reserve Belcanto dinner");
    assert(has_text_exact(dl, "#3"));

    ui.set_focus(kui_run_controls::editor_eid(base), false);
    type_ascii(ui, "Check tram 28 timings");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    press_key(ui, "Return", true);
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.queue().len == 4);
    assert(has_text_exact(dl, "#4"));

    // Dismiss to Idle with empty queue -> round Send button disabled (opacity 0.24) & no-op on click
    rc.dismiss_turn();
    rc.remove_queued("q1");
    rc.remove_queued("q-2");
    rc.remove_queued("q-3");
    rc.remove_queued("q-4");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.status() == kui_run_controls::RunControlStatus.Idle);
    assert(rc.queue().len == 0);
    let send_idx = find_node_by_eid(ui, kui_run_controls::round_send_btn_eid(base));
    assert(send_idx >= 0);
    assert(ui.nodes[send_idx].style.disabled);
    assert(abs(ui.nodes[send_idx].style.opacity - 0.24) < 0.01);
    click_eid(ui, kui_run_controls::round_send_btn_eid(base));
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.status() == kui_run_controls::RunControlStatus.Idle); // NOT wrongly restarted!

    // Type a brand-new prompt in Idle & press Return -> starts new Running turn with typed prompt!
    ui.set_focus(kui_run_controls::editor_eid(base), false);
    type_ascii(ui, "Plan 48 hours in Porto");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(has_text_exact(dl, "Plan 48 hours in Porto"));
    let _ = rc.drain_events();
    press_key(ui, "Return");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.status() == kui_run_controls::RunControlStatus.Running);
    assert(rc.prompt() == "Plan 48 hours in Porto");
    assert(rc.steers().len == 0);
    assert(rc.draft() == "");
    let evs = rc.drain_events();
    assert(evs.len == 1);
    assert(match evs[0] { Sent s => s.text == "Plan 48 hours in Porto", _ => false });
}

// 5. Escape stop + Stopped/Error cut markers + exact-word Resume + simulate_error + Retry + Dismiss
fn test_escape_stop_cut_markers_resume_error_retry_dismiss() {
    kui_ui::set_test_clock(true, 300.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;

    var rc = kui_run_controls::new("lifecycle-rc");
    let base = kui_run_controls::rc_base_eid("lifecycle-rc");
    rc_frame(rc, ui, dl, 1280.0, 760.0);

    // Advance a bit so cursor > 52
    kui_ui::advance_test_clock(0.10);
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.10);
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    let stopped_cursor = rc.word_cursor();
    assert(stopped_cursor > 52);

    // Focus root & press Escape -> stops at exact word_cursor!
    ui.set_focus(base, true);
    press_key(ui, "Escape");
    rc_frame(rc, ui, dl, 1280.0, 760.0);

    assert(rc.status() == kui_run_controls::RunControlStatus.Stopped);
    assert(rc.word_cursor() == stopped_cursor);
    assert(has_text_substr(dl, "Stopped at "));
    assert(has_text_exact(dl, "Resume"));
    assert(has_text_exact(dl, "Retry"));
    assert(has_text_exact(dl, "Dismiss"));

    // Verify Stopped cut marker (2x14, p.faint) directly after last streamed word!
    let cut_idx_stop = find_node_by_eid(ui, kui_run_controls::cut_marker_eid(base));
    assert(cut_idx_stop >= 0);
    let cut_b_stop = ui.bounds_of(kui_run_controls::cut_marker_eid(base));
    assert(abs(cut_b_stop.size.width - 2.0) < 0.5);
    assert(abs(cut_b_stop.size.height - 14.0) < 0.5);
    let pal = kui::pro_palette();
    assert(abs(ui.nodes[cut_idx_stop].style.bg.a - pal.faint.a) < 0.02);

    // Click Resume -> picks up from EXACT stopped_cursor!
    click_eid(ui, kui_run_controls::act_resume_eid(base));
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.status() == kui_run_controls::RunControlStatus.Running);
    assert(rc.word_cursor() == stopped_cursor);

    // Advance further, then simulate_error() -> Error state with p.red_ink 2x14 cut marker!
    kui_ui::advance_test_clock(0.10);
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.10);
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    let err_cursor = rc.word_cursor();
    assert(err_cursor > stopped_cursor);

    rc.simulate_error();
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.status() == kui_run_controls::RunControlStatus.Error);
    assert(rc.word_cursor() == err_cursor);
    assert(has_text_exact(dl, "Connection dropped"));
    assert(has_text_exact(dl, "Stream connection dropped while generating Day 2"));
    assert(has_text_exact(dl, "Retry from here"));
    assert(has_text_exact(dl, "Dismiss"));

    let cut_idx_err = find_node_by_eid(ui, kui_run_controls::cut_marker_eid(base));
    assert(cut_idx_err >= 0);
    let cut_b_err = ui.bounds_of(kui_run_controls::cut_marker_eid(base));
    assert(abs(cut_b_err.size.width - 2.0) < 0.5);
    assert(abs(cut_b_err.size.height - 14.0) < 0.5);
    assert(abs(ui.nodes[cut_idx_err].style.bg.h - pal.red_ink.h) < 0.02);

    // Click Retry from here -> retries from exact err_cursor!
    click_eid(ui, kui_run_controls::act_retry_err_eid(base));
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.status() == kui_run_controls::RunControlStatus.Running);
    assert(rc.word_cursor() == err_cursor);

    // Click round Stop button -> Stopped, then click Retry -> restarts from word 0!
    click_eid(ui, kui_run_controls::round_stop_btn_eid(base));
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.status() == kui_run_controls::RunControlStatus.Stopped);

    click_eid(ui, kui_run_controls::act_retry_stop_eid(base));
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.status() == kui_run_controls::RunControlStatus.Running);
    assert(rc.word_cursor() == 0);

    // Stop again & click Dismiss -> Idle
    rc.stop_run();
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    click_eid(ui, kui_run_controls::act_dismiss_stop_eid(base));
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.status() == kui_run_controls::RunControlStatus.Idle);
    assert(!rc.has_prompt());
    assert(has_text_exact(dl, "Send a prompt below—or try one of your queued messages."));

    // Also verify Escape WHILE editor is focused: stops when Running, blurs to root when not Running
    rc.send_new_turn("Check Sintra palace tickets");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    ui.set_focus(kui_run_controls::editor_eid(base), false);
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(ui.is_focused(kui_run_controls::editor_eid(base)));
    press_key(ui, "Escape");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.status() == kui_run_controls::RunControlStatus.Stopped);
    // Second Escape while editor focused & Stopped blurs editor back to root `base`
    press_key(ui, "Escape");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(ui.is_focused(base));

    // Verify complete typed event sequence (first 7 + Sent + Stopped)
    let evs = rc.drain_events();
    assert(evs.len == 9);
    assert(match evs[0] { Stopped s => s.word_index == stopped_cursor, _ => false });
    assert(match evs[1] { Resumed r => r.word_index == stopped_cursor, _ => false });
    assert(match evs[2] { Retried rt => rt.from_word == err_cursor, _ => false });
    assert(match evs[3] { Stopped s => s.word_index == err_cursor, _ => false });
    assert(match evs[4] { Retried rt => rt.from_word == 0, _ => false });
    assert(match evs[5] { Stopped s => s.word_index == 0, _ => false });
    assert(match evs[6] { Dismissed => true, _ => false });
    assert(match evs[7] { Sent sn => sn.text == "Check Sintra palace tickets", _ => false });
    assert(match evs[8] { Stopped => true, _ => false });
}

// 6. Running queued message sends THAT queued message's actual text (both Idle & Done)
fn test_running_queued_message_uses_actual_queued_text() {
    kui_ui::set_test_clock(true, 400.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;

    var q_list: kui_run_controls::RunQueuedMessage[..2] = [];
    q_list.resize(2, kui_run_controls::RunQueuedMessage {});
    q_list[0] = kui_run_controls::queued_message_new("q-a", "Pack waterproof shell for Sintra");
    q_list[1] = kui_run_controls::queued_message_new("q-b", "Compare ferries across Tagus");

    var rc = kui_run_controls::new("queue-exec")
        .with_status(kui_run_controls::RunControlStatus.Done)
        .with_queue(q_list);
    let base = kui_run_controls::rc_base_eid("queue-exec");

    rc_frame(rc, ui, dl, 1280.0, 760.0);
    // Full 99-word Lisbon answer exceeds `max_h(340.0)` log container -> scroll down via real MouseWheel!
    let log_b = ui.bounds_of(kui_run_controls::conv_log_scroll_eid(base));
    assert(log_b.size.height <= 340.5);
    let lx = log_b.origin.x + log_b.size.width * 0.5;
    let ly = log_b.origin.y + log_b.size.height * 0.5;
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: lx, y: ly, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseWheel, x: lx, y: ly, dy: -8.0, .. }, "");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(has_text_exact(dl, "Send Next queued"));
    assert(has_text_exact(dl, "Pack waterproof shell for Sintra"));
    assert(has_text_exact(dl, "Compare ferries across Tagus"));

    // Click "Send Next queued" from Done -> sends "Pack waterproof shell for Sintra" (NOT Lisbon!)
    click_eid(ui, kui_run_controls::act_run_next_eid(base));
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.status() == kui_run_controls::RunControlStatus.Running);
    assert(rc.prompt() == "Pack waterproof shell for Sintra");
    assert(rc.queue().len == 1);
    assert(rc.queue()[0].text == "Compare ferries across Tagus");
    assert(has_text_exact(dl, "Pack waterproof shell for Sintra"));

    // Dismiss to Idle, then click "Run queued message" -> sends "Compare ferries across Tagus"!
    rc.dismiss_turn();
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(has_text_exact(dl, "Run queued message"));

    click_eid(ui, kui_run_controls::idle_run_queued_eid(base));
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.status() == kui_run_controls::RunControlStatus.Running);
    assert(rc.prompt() == "Compare ferries across Tagus");
    assert(rc.queue().len == 0);
    assert(has_text_exact(dl, "Compare ferries across Tagus"));

    // Queue a fresh item & click its unqueue close button -> removes it and emits Unqueued
    rc.queue_message("Find pastéis de nata near Belém", true);
    let _ = rc.drain_events();
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.queue().len == 1);
    let qid = rc.queue()[0].id;
    click_eid(ui, kui_run_controls::unq_eid(base, qid));
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.queue().len == 0);
    let uq_evs = rc.drain_events();
    assert(uq_evs.len == 1);
    assert(match uq_evs[0] { Unqueued u => u.id == qid, _ => false });
}

// 7. Floating `.overlay()` permission popover (zero height jump + outside click/Escape) & Chat/Act keys
fn test_floating_permission_popover_and_mode_keyboard_nav() {
    kui_ui::set_test_clock(true, 500.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;

    var rc = kui_run_controls::new("popover-rc");
    let base = kui_run_controls::rc_base_eid("popover-rc");

    rc_frame(rc, ui, dl, 1280.0, 760.0);
    rc_frame(rc, ui, dl, 1280.0, 760.0);

    let card_h_closed = ui.bounds_of(kui_run_controls::outer_card_eid(base)).size.height;
    let tray_h_closed = ui.bounds_of(kui_run_controls::composer_tray_eid(base)).size.height;
    assert(card_h_closed > 350.0);
    assert(tray_h_closed > 80.0);
    assert(!rc.is_perm_menu_open());

    // Open floating permission popover
    click_eid(ui, kui_run_controls::perm_trigger_eid(base));
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.is_perm_menu_open());
    assert(has_text_exact(dl, "Auto-edit"));
    assert(has_text_exact(dl, "Full access"));

    // Verify aria_expanded == true on trigger
    let trig_idx = find_node_by_eid(ui, kui_run_controls::perm_trigger_eid(base));
    assert(trig_idx >= 0 && ui.nodes[trig_idx].style.expanded);

    // ZERO layout height jump on both outer card AND composer tray!
    let card_h_open = ui.bounds_of(kui_run_controls::outer_card_eid(base)).size.height;
    let tray_h_open = ui.bounds_of(kui_run_controls::composer_tray_eid(base)).size.height;
    assert(abs(card_h_open - card_h_closed) < 0.5);
    assert(abs(tray_h_open - tray_h_closed) < 0.5);

    // Popover floats ABOVE trigger button with shadow_lg
    let trig_b = ui.bounds_of(kui_run_controls::perm_trigger_eid(base));
    let panel_b = ui.bounds_of(kui_run_controls::perm_menu_panel_eid(base));
    assert(panel_b.size.width >= 260.0 && panel_b.size.height > 100.0);
    assert(panel_b.origin.y + panel_b.size.height <= trig_b.origin.y + 1.0);
    let panel_idx = find_node_by_eid(ui, kui_run_controls::perm_menu_panel_eid(base));
    assert(panel_idx >= 0 && ui.nodes[panel_idx].style.has_shadow);

    // Outside click dismisses floating popover!
    click_at(ui, 12.0, 12.0);
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(!rc.is_perm_menu_open());
    assert(!has_text_exact(dl, "Auto-edit"));

    // Re-open popover, press Escape -> closes popover WITHOUT stopping the running stream!
    click_eid(ui, kui_run_controls::perm_trigger_eid(base));
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.is_perm_menu_open());
    assert(rc.status() == kui_run_controls::RunControlStatus.Running);

    press_key(ui, "Escape");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(!rc.is_perm_menu_open());
    assert(rc.status() == kui_run_controls::RunControlStatus.Running);

    // Re-open popover & click "Full access" -> updates permission & emits PermissionChanged
    click_eid(ui, kui_run_controls::perm_trigger_eid(base));
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    let _ = rc.drain_events();
    click_eid(ui, kui_run_controls::perm_opt_eid(base, kui_run_controls::RunPermission.FullAccess));
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(!rc.is_perm_menu_open());
    assert(rc.permission() == kui_run_controls::RunPermission.FullAccess);
    assert(has_text_exact(dl, "Full access"));
    let p_evs = rc.drain_events();
    assert(p_evs.len == 1);
    assert(match p_evs[0] { PermissionChanged pc => pc.permission == kui_run_controls::RunPermission.FullAccess, _ => false });

    // ArrowLeft / ArrowRight on Chat / Act (when editor is NOT focused)
    ui.set_focus(kui_run_controls::mode_act_eid(base), true);
    press_key(ui, "ArrowLeft");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.mode() == kui_run_controls::RunMode.Chat);
    // Permission trigger disabled & dimmed in Chat mode
    let trig_chat_idx = find_node_by_eid(ui, kui_run_controls::perm_trigger_eid(base));
    assert(trig_chat_idx >= 0 && ui.nodes[trig_chat_idx].style.disabled);
    assert(abs(ui.nodes[trig_chat_idx].style.opacity - 0.45) < 0.02);

    press_key(ui, "ArrowRight");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.mode() == kui_run_controls::RunMode.Act);
    let m_evs = rc.drain_events();
    assert(m_evs.len == 2);
    assert(match m_evs[0] { ModeChanged mc => mc.mode == kui_run_controls::RunMode.Chat, _ => false });
    assert(match m_evs[1] { ModeChanged mc => mc.mode == kui_run_controls::RunMode.Act, _ => false });
}

// 8. Streaming advances under reduced motion (NEVER frozen!) + overlay pro_timed_toast
fn test_reduced_motion_streaming_and_overlay_toast() {
    kui_ui::set_test_clock(true, 600.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;
    kui::theme_global_mut().reduced_motion = true;
    defer { kui::theme_global_mut().reduced_motion = false; }

    var rc = kui_run_controls::new("rm-rc");
    let base = kui_run_controls::rc_base_eid("rm-rc");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    let start_cursor = rc.word_cursor();

    // Advance test clock under reduced motion -> MUST stream all the way to Done!
    var step: i64 = 0;
    while step < 80 && rc.status() == kui_run_controls::RunControlStatus.Running {
        kui_ui::advance_test_clock(0.10);
        rc_frame(rc, ui, dl, 1280.0, 760.0);
        step += 1;
    }
    assert(rc.word_cursor() > start_cursor);
    assert(rc.word_cursor() == rc.word_count());
    assert(rc.status() == kui_run_controls::RunControlStatus.Done);
    assert(has_text_exact(dl, "Done in 0:14"));

    // Overlay `pro_timed_toast` does NOT shift outer card height and auto-dismisses after 2.6s even under rm
    let card_b_before = ui.bounds_of(kui_run_controls::outer_card_eid(base));
    rc.show_toast("Checkpoint saved");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(has_text_exact(dl, "Checkpoint saved"));
    let card_b_toast = ui.bounds_of(kui_run_controls::outer_card_eid(base));
    assert(abs(card_b_toast.size.height - card_b_before.size.height) < 0.5);
    assert(abs(card_b_toast.origin.y - card_b_before.origin.y) < 0.5);

    kui_ui::advance_test_clock(2.70);
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(!has_text_exact(dl, "Checkpoint saved"));
}

// 9. Loading skeleton, empty state, custom builders, dark mode, & EN/ZH bilingual
fn test_loading_empty_custom_builders_dark_and_zh() {
    kui_ui::set_test_clock(true, 700.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;

    // Loading state
    var load_rc = kui_run_controls::new("load-rc").with_loading(true);
    let load_base = kui_run_controls::rc_base_eid("load-rc");
    rc_frame(load_rc, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_run_controls::loading_eid(load_base)) >= 0);
    assert(!has_text_exact(dl, "Trip planner"));

    // Empty state EN & ZH
    var empty_rc = kui_run_controls::new("empty-rc").with_empty(true);
    let empty_base = kui_run_controls::rc_base_eid("empty-rc");
    rc_frame(empty_rc, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_run_controls::empty_eid(empty_base)) >= 0);
    assert(has_text_exact(dl, "Ready when you are"));

    ui.chinese = true;
    rc_frame(empty_rc, ui, dl, 1280.0, 760.0);
    assert(has_text_exact(dl, "智能体已就绪"));
    ui.chinese = false;

    // Custom builders + high context warning (>= 0.80) + Dark mode + UiLanguage.Chinese
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::sync_theme_to_ui(ui);
    kui::set_ui_language(kui::UiLanguage.Chinese);
    defer {
        kui::set_ui_language(kui::UiLanguage.English);
        kui::reset_theme();
    }

    var custom = kui_run_controls::new("custom-rc")
        .with_agent("ops-runner", "Deploy bot")
        .with_prompt("Roll out v2.4 canary")
        .with_answer("Deploying canary pods across us-east.\n\nAll health probes green.")
        .with_status(kui_run_controls::RunControlStatus.Done)
        .with_mode(kui_run_controls::RunMode.Act)
        .with_permission(kui_run_controls::RunPermission.AutoEdits)
        .with_context_used(0.86);

    rc_frame(custom, ui, dl, 1280.0, 760.0);
    assert(has_text_exact(dl, "Deploy bot"));
    assert(has_text_exact(dl, "Roll out v2.4 canary"));
    assert(has_text_exact(dl, "自动编辑"));
    assert(has_text_exact(dl, "对话"));
    assert(has_text_exact(dl, "执行"));
    assert(has_text_exact(dl, "86%"));
    let pct_ti = find_text_cmd_exact(dl, "86%");
    assert(pct_ti >= 0);
    let dark_pal = kui::pro_palette();
    assert(abs(dl.texts[pct_ti].color.h - dark_pal.orange.h) < 0.02);

    // Blank answer edge case transitions cleanly to Done without out-of-bounds
    var blank_rc = kui_run_controls::new("blank-rc").with_answer("");
    assert(blank_rc.word_count() == 0);
    assert(blank_rc.word_cursor() == 0);
    rc_frame(blank_rc, ui, dl, 1280.0, 760.0);
    assert(blank_rc.status() == kui_run_controls::RunControlStatus.Done);
}

// 10. Desktop (1280x760) vs Mobile (390x760 `compact < 420`) + Demo session isolation + compat entrypoint
fn test_responsive_and_demo_session_isolation() {
    kui_ui::set_test_clock(true, 800.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;

    // Desktop 1280x760 -> compact == false (shows "Ask first" label & "44%" text)
    var rc = kui_run_controls::new("resp-rc");
    let base = kui_run_controls::rc_base_eid("resp-rc");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(has_text_exact(dl, "Trip planner"));
    assert(has_text_exact(dl, "Writing · steered"));
    assert(has_text_exact(dl, "Ask first"));
    assert(has_text_exact(dl, "44%"));
    let card_d = ui.bounds_of(kui_run_controls::outer_card_eid(base));
    assert(card_d.size.width > 500.0 && card_d.size.width <= 520.5);

    // Mobile 390x760 (matches b9_run_controls_rust_mob.png!) -> compact == true (< 420):
    // hides "Ask first" label & hides "44%" text, keeps icons & fits within viewport!
    rc_frame(rc, ui, dl, 390.0, 760.0, 16.0);
    rc_frame(rc, ui, dl, 390.0, 760.0, 16.0);
    assert(!has_text_exact(dl, "Ask first"));
    assert(!has_text_exact(dl, "44%"));
    assert(has_text_exact(dl, "Chat"));
    assert(has_text_exact(dl, "Act"));
    let card_m = ui.bounds_of(kui_run_controls::outer_card_eid(base));
    assert(card_m.size.width <= 358.5);
    // Floating permission popover works on compact mobile without clipping off-screen or shifting height!
    let mob_h_before = card_m.size.height;
    click_eid(ui, kui_run_controls::perm_trigger_eid(base));
    rc_frame(rc, ui, dl, 390.0, 760.0, 16.0);
    assert(rc.is_perm_menu_open());
    let mob_panel_b = ui.bounds_of(kui_run_controls::perm_menu_panel_eid(base));
    assert(mob_panel_b.origin.x >= 0.0 && mob_panel_b.origin.x + mob_panel_b.size.width <= 390.5);
    assert(abs(ui.bounds_of(kui_run_controls::outer_card_eid(base)).size.height - mob_h_before) < 0.5);
    click_eid(ui, kui_run_controls::perm_opt_eid(base, kui_run_controls::RunPermission.AutoEdits));
    rc_frame(rc, ui, dl, 390.0, 760.0, 16.0);
    assert(!rc.is_perm_menu_open());
    assert(rc.permission() == kui_run_controls::RunPermission.AutoEdits);

    // Also test direct 390x760 without stage padding
    rc_frame(rc, ui, dl, 390.0, 760.0, 0.0);
    rc_frame(rc, ui, dl, 390.0, 760.0, 0.0);
    assert(!has_text_exact(dl, "Ask first"));
    assert(!has_text_exact(dl, "44%"));
    let card_390 = ui.bounds_of(kui_run_controls::outer_card_eid(base));
    assert(card_390.size.width <= 390.5);

    // Session-isolated demo(ui) across preview_slot 0 and 1
    var ui0 = kui_ui::Ui { .. };
    var ui1 = kui_ui::Ui { .. };
    var dl0 = kui_ui::DrawList { .. };
    var dl1 = kui_ui::DrawList { .. };
    kui::init(ui0);
    kui::init(ui1);
    ui0.preview_slot = 0;
    ui1.preview_slot = 1;
    ui0.reduced_motion = true;
    ui1.reduced_motion = true;

    demo_frame(ui0, dl0, 1280.0, 760.0);
    demo_frame(ui1, dl1, 1280.0, 760.0);
    assert(has_text_exact(dl0, "Writing · steered"));
    assert(has_text_exact(dl1, "Writing · steered"));

    // Stop slot 0 via round Stop button -> slot 1 stays Running!
    let base0 = kui_run_controls::rc_base_eid("run-controls");
    click_eid(ui0, kui_run_controls::round_stop_btn_eid(base0));
    demo_frame(ui0, dl0, 1280.0, 760.0);
    demo_frame(ui1, dl1, 1280.0, 760.0);
    assert(has_text_exact(dl0, "Resume"));
    assert(has_text_exact(dl1, "Writing · steered"));

    // Backwards-compatible `render_run_controls(ui, id_name)` works cleanly
    var ui_leg = kui_ui::Ui { .. };
    var dl_leg = kui_ui::DrawList { .. };
    kui::init(ui_leg);
    ui_leg.preview_slot = 2;
    ui_leg.begin_frame(1280.0, 760.0);
    let leg_el = kui_run_controls::render_run_controls(ui_leg, "legacy-rc");
    let leg_root = kui_ui::div(ui_leg).size_full().child(leg_el);
    kui_ui::finish_frame(ui_leg, dl_leg, leg_root.idx);
    assert(has_text_exact(dl_leg, "Trip planner"));
    assert(has_text_exact(dl_leg, "Ask first"));
}

fn main() {
    test_split_stream_words_preserves_paragraph_breaks_and_word_indices();
    test_defaults_use_act_mode_and_ask_first_posture();
    test_default_story_visual_and_inline_caret_parity();
    test_real_editor_steer_queue_and_idle_send();
    test_escape_stop_cut_markers_resume_error_retry_dismiss();
    test_running_queued_message_uses_actual_queued_text();
    test_floating_permission_popover_and_mode_keyboard_nav();
    test_reduced_motion_streaming_and_overlay_toast();
    test_loading_empty_custom_builders_dark_and_zh();
    test_responsive_and_demo_session_isolation();
    print("run_controls_test: ALL 10 TESTS PASSED\n");
}
