// Comprehensive parity tests for KUI Pro `flow-builder` (FlowBuilder):
//   1. Exact Rust unit test port (`insert_remove_branch_lift_and_undo_preserve_step_hierarchy`).
//   2. Multiple consecutive inserts in root & branch lanes (lead/intermediate/tail), including
//      inserting a new `Branch` template with real `True`/`Else` default paths and removing `research`.
//   3. Reorder Up/Down in root, Enterprise lane, and Self-serve lane + multi-level undo stack.
//   4. Live Test Run (pre-aged 760ms auto-run, 0.34s transit pulse, skipped dashed connectors +
//      strikethrough pill, dynamic Done footer, persistent finished status) & reduced-motion
//      immediate completion persistence (no frame-1 reset to Idle, no shimmer RAF loop).
//   5. Connector rail geometry (`+` centered directly ON vertical line), anchored 244px floating
//      template popover (icons + details, click-outside & Escape dismiss), spotlight dimming,
//      and zero idle status-pill phantom gap.
//   6. Full keyboard shortcuts (`Cmd/Ctrl+Z`, `Alt+Up/Down`, `Up/Down/Home/End`, `Backspace/Delete`,
//      `Escape`, `Return`/`Space`).
//   7. Controlled status map, 3-lane branch fork, all icon keys (`mail`, `database`, `http`, `globe`,
//      `webhook`, `flash`, `user`, `task`, seeded `Agent`), and fluent builders.
//   8. Desktop (`1280x760`) & Mobile (`390x760`) responsive layout with zero horizontal overflow.
//   9. Loading skeleton, empty state + `"Load onboarding flow"` CTA, dark mode + Chinese i18n,
//      and `preview_slot` session-isolated `demo(ui)`.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.flow_builder;

// --- Test Harness Helpers ---

fn fb_frame(
    fb: kui_flow_builder::FlowBuilder&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = fb.render(ui);
    let root = kui_ui::div(ui).size_full().flex_col().items_center().child(el);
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
    let el = kui_flow_builder::demo(ui);
    let root = kui_ui::div(ui).size_full().flex_col().items_center().child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn find_ui_node(ui: const kui_ui::Ui&, eid: u64) -> i64 {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        if ui.nodes[idx].eid == eid { return idx; }
        idx += 1;
    }
    -1
}

fn has_ui_eid(ui: const kui_ui::Ui&, eid: u64) -> bool {
    find_ui_node(ui, eid) >= 0
}

fn has_text_exact(ui: const kui_ui::Ui&, needle: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let node = ui.nodes[idx];
        if node.payload == kui_ui::NodePayloadKind.Text && node.data_len > 0 {
            let txt = ui.node_str(node.data_offset, node.data_len);
            if txt == needle { return true; }
        }
        idx += 1;
    }
    false
}

fn has_text_substr(ui: const kui_ui::Ui&, needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let node = ui.nodes[idx];
        if node.payload == kui_ui::NodePayloadKind.Text && node.data_len >= needle.len {
            let txt = ui.node_str(node.data_offset, node.data_len);
            var pos: i64 = 0;
            while pos + needle.len <= txt.len {
                var ok = true;
                var j: i64 = 0;
                while j < needle.len {
                    if txt[pos + j] != needle[j] { ok = false; break; }
                    j += 1;
                }
                if ok { return true; }
                pos += 1;
            }
        }
        idx += 1;
    }
    false
}

fn click_point(ui: kui_ui::Ui&, x: f32, y: f32) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x, y: y, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: x, y: y, button: 1, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: x, y: y, button: 1, .. }, "");
}

fn click_eid(ui: kui_ui::Ui&, eid: u64) -> bool {
    let b = ui.bounds_of(eid);
    if b.size.width <= 0.0 && b.size.height <= 0.0 { return false; }
    let c = kui_ui::center(b);
    click_point(ui, c.x, c.y);
    true
}

fn hover_eid(ui: kui_ui::Ui&, eid: u64) -> bool {
    let b = ui.bounds_of(eid);
    if b.size.width <= 0.0 && b.size.height <= 0.0 { return false; }
    let c = kui_ui::center(b);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: c.x, y: c.y, .. }, "");
    true
}

fn press_key(
    ui: kui_ui::Ui&,
    name: const u8[:],
    alt: bool = false,
    meta: bool = false,
    ctrl: bool = false,
) {
    ui.push_event_key(
        kui_ui::UiEvent {
            kind: kui_ui::UiEventKind.KeyDown,
            alt: alt,
            meta: meta,
            ctrl: ctrl,
            ..
        },
        name,
    );
}

fn reset_env(clock_s: f64 = 10.0) {
    kui::theme_global_mut().set_mode(kui::ThemeMode.Light);
    kui::theme_global_mut().reduced_motion = false;
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, clock_s);
}

fn steps_contain_id(steps_in: const kui_flow_builder::FlowStep[:], needle: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < steps_in.len {
        if steps_in[idx].id == needle { return true; }
        idx += 1;
    }
    false
}

// --- 1. Exact Rust Reference Unit Test (`flow_builder.rs:2638-2666`) ---

fn test_insert_remove_branch_lift_and_undo_preserve_step_hierarchy() {
    reset_env(10.0);
    var fb = kui_flow_builder::new("test-flb");

    assert(fb.total_step_count() == 8);
    assert(!fb.can_undo());
    assert(fb.is_running());

    // Insert a step after New signup (`Root(1)`)
    fb.insert_step_at(
        kui_flow_builder::insert_root(1),
        kui_flow_builder::step_new("extra", kui_flow_builder::FlowStepKind.Action, "Verify domain"),
    );
    assert(fb.total_step_count() == 9);
    assert(fb.steps().len == 4);
    assert(fb.steps()[1].id == "extra");
    assert(fb.can_undo());
    assert(fb.selected_id() == "extra");
    assert(!fb.is_running());

    // Removing the Branch ("company-size") lifts its first path ("enterprise": 2 steps) into root!
    assert(fb.remove_step("company-size"));
    // 9 total - 1 branch - 3 self-serve steps = 5 steps remaining
    assert(kui_flow_builder::count_flow_steps(fb.steps()) == 5);
    assert(fb.steps().len == 5);
    assert(steps_contain_id(fb.steps(), "crm-deal"));
    assert(steps_contain_id(fb.steps(), "slack-ae"));
    assert(!steps_contain_id(fb.steps(), "company-size"));

    // Undo restores the full 9-step tree including the branch
    assert(fb.undo());
    assert(fb.total_step_count() == 9);
    assert(steps_contain_id(fb.steps(), "company-size"));
    assert(fb.can_undo());

    // Second undo restores the original 8-step tree
    assert(fb.undo());
    assert(fb.total_step_count() == 8);
    assert(!steps_contain_id(fb.steps(), "extra"));
    assert(!fb.can_undo());
    assert(!fb.undo());

    // Verify typed events emitted
    let evs = fb.drain_events();
    assert(evs.len >= 6);
    assert(fb.events().len == 0);
}

// --- 2. Multiple Consecutive Inserts in Root & Branch Lanes + Inserting New Branch + Removing `research` ---

fn test_consecutive_inserts_root_branch_nested_branch_and_remove_research() {
    reset_env(10.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    var fb = kui_flow_builder::new("flb-ins").with_height(1200.0);
    fb.stop_test_run();
    let base = kui_ui::eid_hash("flb-ins");

    fb_frame(fb, ui, dl, 1280.0, 1400.0);
    assert(fb.total_step_count() == 8);

    // 1. Insert via root-1 '+' button -> anchored popover -> template 1 (Slack)
    assert(click_eid(ui, kui_flow_builder::plus_eid(base, "root-1")));
    fb_frame(fb, ui, dl, 1280.0, 1400.0);
    assert(has_ui_eid(ui, kui_flow_builder::menu_eid(base, "root-1")));
    assert(has_text_exact(ui, "Send Slack message"));
    assert(has_text_exact(ui, "Slack · #growth-feed"));
    assert(click_eid(ui, kui_flow_builder::tpl_eid(base, "root-1", 1)));
    fb_frame(fb, ui, dl, 1280.0, 1400.0);
    assert(fb.total_step_count() == 9);
    assert(fb.steps()[1].title == "Send Slack message");
    assert(!has_ui_eid(ui, kui_flow_builder::menu_eid(base, "root-1")));

    // 2. Second consecutive insert at root-2 (NO overwrite of previous step!)
    assert(click_eid(ui, kui_flow_builder::plus_eid(base, "root-2")));
    fb_frame(fb, ui, dl, 1280.0, 1400.0);
    assert(click_eid(ui, kui_flow_builder::tpl_eid(base, "root-2", 2)));
    fb_frame(fb, ui, dl, 1280.0, 1400.0);
    assert(fb.total_step_count() == 10);
    assert(fb.steps()[1].title == "Send Slack message");
    assert(fb.steps()[2].title == "Send email");

    // 3. Branch lead '+' (`bstart-company-size-0`) inserts at index 0 of Enterprise lane!
    assert(click_eid(ui, kui_flow_builder::plus_eid(base, "bstart-company-size-0")));
    fb_frame(fb, ui, dl, 1280.0, 1400.0);
    assert(has_ui_eid(ui, kui_flow_builder::menu_eid(base, "bstart-company-size-0")));
    assert(click_eid(ui, kui_flow_builder::tpl_eid(base, "bstart-company-size-0", 3)));
    fb_frame(fb, ui, dl, 1280.0, 1400.0);
    assert(fb.total_step_count() == 11);
    let ent_after_lead = fb.steps()[4].paths[0].steps();
    assert(ent_after_lead.len == 3);
    assert(ent_after_lead[0].title == "Wait 24 hours");
    assert(ent_after_lead[1].id == "crm-deal");

    // 4. Branch intermediate '+' (`br-company-size-0-1`) & branch tail '+' (`btail-company-size-0`) work!
    assert(click_eid(ui, kui_flow_builder::plus_eid(base, "br-company-size-0-1")));
    fb_frame(fb, ui, dl, 1280.0, 1400.0);
    assert(click_eid(ui, kui_flow_builder::tpl_eid(base, "br-company-size-0-1", 0)));
    fb_frame(fb, ui, dl, 1280.0, 1400.0);
    assert(fb.total_step_count() == 12);

    assert(click_eid(ui, kui_flow_builder::plus_eid(base, "btail-company-size-0")));
    fb_frame(fb, ui, dl, 1280.0, 1400.0);
    assert(click_eid(ui, kui_flow_builder::tpl_eid(base, "btail-company-size-0", 1)));
    fb_frame(fb, ui, dl, 1280.0, 1400.0);
    assert(fb.total_step_count() == 13);

    // 5. Insert a NEW Branch (`tpl 4`) into Self-serve branch via `bstart-company-size-1`!
    // Must create real `True` (`Notify channel`) + `Else` (`Log event`) paths (+3 steps total -> 16)!
    assert(click_eid(ui, kui_flow_builder::plus_eid(base, "bstart-company-size-1")));
    fb_frame(fb, ui, dl, 1280.0, 1400.0);
    assert(click_eid(ui, kui_flow_builder::tpl_eid(base, "bstart-company-size-1", 4)));
    fb_frame(fb, ui, dl, 1280.0, 1400.0);
    assert(fb.total_step_count() == 16);
    let ss_steps = fb.steps()[4].paths[1].steps();
    assert(ss_steps[0].kind == kui_flow_builder::FlowStepKind.Branch);
    assert(ss_steps[0].paths.len == 2);
    assert(ss_steps[0].paths[0].label == "True");
    assert(ss_steps[0].paths[1].label == "Else");
    let nested_branch_id = ss_steps[0].id;
    assert(ss_steps[0].paths[0].steps()[0].title == "Notify channel");
    assert(ss_steps[0].paths[1].steps()[0].title == "Log event");

    // Removing the nested branch lifts `Notify channel` into Self-serve lane (16 - 1 branch - 1 Else child = 14)
    assert(fb.remove_step(nested_branch_id));
    assert(fb.total_step_count() == 14);
    let ss_after_lift = fb.steps()[4].paths[1].steps();
    assert(ss_after_lift[0].title == "Notify channel");

    // 6. Select & remove `research` via floating card action overlay (`rm-research`) — previously broken!
    fb_frame(fb, ui, dl, 1280.0, 1400.0);
    assert(click_eid(ui, kui_flow_builder::card_eid(base, "research")));
    fb_frame(fb, ui, dl, 1280.0, 1400.0);
    assert(fb.selected_id() == "research");
    assert(has_ui_eid(ui, kui_flow_builder::rm_eid(base, "research")));
    assert(click_eid(ui, kui_flow_builder::rm_eid(base, "research")));
    fb_frame(fb, ui, dl, 1280.0, 1400.0);
    assert(fb.total_step_count() == 13);
    assert(!steps_contain_id(fb.steps(), "research"));
    // Verify toast appears on remove and auto-dismisses after 2.60s!
    assert(has_ui_eid(ui, kui_flow_builder::toast_eid(base)));
    kui_ui::set_test_clock(true, 13.0);
    fb_frame(fb, ui, dl, 1280.0, 1400.0);
    assert(!has_ui_eid(ui, kui_flow_builder::toast_eid(base)));

    // 7. Root tail '+' (`root-tail`) appears when root does not end in a Branch and inserts cleanly!
    assert(fb.remove_step("company-size"));
    let count_before_tail = fb.total_step_count();
    fb_frame(fb, ui, dl, 1280.0, 1400.0);
    assert(click_eid(ui, kui_flow_builder::plus_eid(base, "root-tail")));
    fb_frame(fb, ui, dl, 1280.0, 1400.0);
    assert(click_eid(ui, kui_flow_builder::tpl_eid(base, "root-tail", 2)));
    fb_frame(fb, ui, dl, 1280.0, 1400.0);
    assert(fb.total_step_count() == count_before_tail + 1);
}

// --- 3. Reorder Up/Down in Root & Both Branch Lanes + Multi-Level Undo Stack ---

fn test_reorder_root_and_branches_plus_multilevel_undo() {
    reset_env(10.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    var fb = kui_flow_builder::new("flb-reord");
    fb.stop_test_run();
    let base = kui_ui::eid_hash("flb-reord");

    // Trigger at root[0] cannot move up or down
    assert(!fb.move_step("signup", -1));
    assert(!fb.move_step("signup", 1));
    // research at root[1] cannot swap above Trigger at root[0]
    assert(!fb.move_step("research", -1));
    // research CAN swap down past company-size (root[1] <-> root[2])
    assert(fb.move_step("research", 1));
    assert(fb.steps()[1].id == "company-size");
    assert(fb.steps()[2].id == "research");

    // Reorder inside Enterprise lane via floating card Up button on `slack-ae`
    // (scroll the default 428px canvas down so `slack-ae` is in view!)
    fb_frame(fb, ui, dl);
    let cv_c = kui_ui::center(ui.bounds_of(kui_flow_builder::canvas_eid(base)));
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: cv_c.x, y: cv_c.y, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseWheel, x: cv_c.x, y: cv_c.y, dy: -220.0, .. }, "");
    fb_frame(fb, ui, dl);
    assert(click_eid(ui, kui_flow_builder::card_eid(base, "slack-ae")));
    fb_frame(fb, ui, dl);
    assert(has_ui_eid(ui, kui_flow_builder::up_eid(base, "slack-ae")));
    assert(click_eid(ui, kui_flow_builder::up_eid(base, "slack-ae")));
    fb_frame(fb, ui, dl);
    let ent = fb.steps()[1].paths[0].steps();
    assert(ent[0].id == "slack-ae");
    assert(ent[1].id == "crm-deal");

    // Reorder inside Self-serve lane (`wait-2d` moves down past `quickstart`)
    assert(fb.move_step("wait-2d", 1));
    let ss = fb.steps()[1].paths[1].steps();
    assert(ss[0].id == "welcome-mail");
    assert(ss[1].id == "quickstart");
    assert(ss[2].id == "wait-2d");

    // Undo pops ONE edit at a time (NOT clearing all edits at once!)
    assert(fb.can_undo());
    // Undo #1 -> reverses Self-serve move; Enterprise & Root edits stay intact
    assert(fb.undo());
    let ss_u1 = fb.steps()[1].paths[1].steps();
    assert(ss_u1[1].id == "wait-2d");
    assert(ss_u1[2].id == "quickstart");
    assert(fb.steps()[1].paths[0].steps()[0].id == "slack-ae");
    assert(fb.can_undo());

    // Undo #2 -> reverses Enterprise move; Root edit stays intact
    assert(fb.undo());
    assert(fb.steps()[1].paths[0].steps()[0].id == "crm-deal");
    assert(fb.steps()[1].id == "company-size");
    assert(fb.can_undo());

    // Undo #3 -> reverses Root move via UI Undo button
    fb_frame(fb, ui, dl);
    assert(has_ui_eid(ui, kui_flow_builder::undo_btn_eid(base)));
    assert(click_eid(ui, kui_flow_builder::undo_btn_eid(base)));
    fb_frame(fb, ui, dl);
    assert(fb.steps()[1].id == "research");
    assert(fb.steps()[2].id == "company-size");
    assert(!fb.can_undo());
}

// --- 4. Live Test Run, 0.34s Transit Pulse, Persistence & Reduced-Motion Fix ---

fn test_live_run_persistence_and_reduced_motion_completion() {
    reset_env(10.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    var fb = kui_flow_builder::new("flb-run");
    let base = kui_ui::eid_hash("flb-run");

    // Initial pre-aged auto-run (760ms elapsed):
    // signup [0.0..0.6] Done; transit to research [0.6..0.94] active at 0.76s!
    fb_frame(fb, ui, dl);
    assert(fb.is_running());
    assert(has_text_exact(ui, "Stop"));
    assert(has_text_exact(ui, "Passed"));
    assert(has_text_exact(ui, "0.6s"));
    assert(ui.needs_redraw);

    // '+' connector button MUST be disabled during live run
    let _ = click_eid(ui, kui_flow_builder::plus_eid(base, "root-1"));
    fb_frame(fb, ui, dl);
    assert(!has_ui_eid(ui, kui_flow_builder::menu_eid(base, "root-1")));

    // Advance into research Running (elapsed = 1.46s: research is [0.94..2.14])
    kui_ui::set_test_clock(true, 10.70);
    fb_frame(fb, ui, dl);
    assert(fb.is_running());
    assert(has_text_exact(ui, "Running"));

    // Advance past total run duration (total_s = 0.6 + 0.34 + 1.2 + 0.34 + 0.5 + 0.34 + 0.7 + 0.34 + 0.6 = 4.96s)
    kui_ui::set_test_clock(true, 16.0);
    fb_frame(fb, ui, dl);
    assert(!fb.is_running());
    assert(has_text_exact(ui, "Test run"));
    assert(has_text_substr(ui, "Completed 5 steps in 5.0s"));
    assert(has_text_exact(ui, "Skipped"));
    // Skipped branch pill gets strikethrough line!
    assert(has_ui_eid(ui, kui_flow_builder::path_strike_eid(base, "self-serve")));

    // Advance +10 seconds later: Passed / Skipped status & dynamic summary MUST PERSIST (never wipe after 2.4s!)
    kui_ui::set_test_clock(true, 26.0);
    fb_frame(fb, ui, dl);
    assert(!fb.is_running());
    assert(has_text_exact(ui, "Passed"));
    assert(has_text_exact(ui, "Skipped"));
    assert(has_text_substr(ui, "Passed 5 steps · 3.6s"));

    // Check TestRunCompleted event was emitted
    let evs = fb.drain_events();
    var saw_completed = false;
    var ei: i64 = 0;
    while ei < evs.len {
        match evs[ei] {
            TestRunCompleted => { saw_completed = true; },
            _ => {},
        }
        ei += 1;
    }
    assert(saw_completed);

    // Stop mid-run test
    kui_ui::set_test_clock(true, 30.0);
    assert(click_eid(ui, kui_flow_builder::run_btn_eid(base)));
    fb_frame(fb, ui, dl);
    assert(fb.is_running());
    assert(click_eid(ui, kui_flow_builder::run_btn_eid(base)));
    fb_frame(fb, ui, dl);
    assert(!fb.is_running());
    let stop_evs = fb.drain_events();
    var saw_stopped = false;
    var si: i64 = 0;
    while si < stop_evs.len {
        match stop_evs[si] {
            TestRunStopped => { saw_stopped = true; },
            _ => {},
        }
        si += 1;
    }
    assert(saw_stopped);

    // CRITICAL REDUCED-MOTION TEST:
    // Under ui.reduced_motion == true, clicking Test run MUST immediately settle to completed
    // Passed/Skipped states and PERSIST on subsequent frames (NOT reset back to Idle!)
    var ui_rm = kui_ui::Ui { reduced_motion: true, .. };
    var dl_rm = kui_ui::DrawList { .. };
    var fb_rm = kui_flow_builder::new("flb-rm");
    fb_rm.stop_test_run();
    let base_rm = kui_ui::eid_hash("flb-rm");

    fb_frame(fb_rm, ui_rm, dl_rm);
    assert(!has_text_exact(ui_rm, "Passed"));
    assert(!has_text_exact(ui_rm, "Skipped"));

    assert(click_eid(ui_rm, kui_flow_builder::run_btn_eid(base_rm)));
    fb_frame(fb_rm, ui_rm, dl_rm);
    assert(!fb_rm.is_running());
    assert(has_text_exact(ui_rm, "Passed"));
    assert(has_text_exact(ui_rm, "Skipped"));
    assert(has_text_substr(ui_rm, "Completed 5 steps"));

    // Next frame under reduced motion MUST keep Passed/Skipped persisted and NOT spin RAF!
    kui_ui::set_test_clock(true, 40.0);
    fb_frame(fb_rm, ui_rm, dl_rm);
    assert(has_text_exact(ui_rm, "Passed"));
    assert(has_text_exact(ui_rm, "Skipped"));
    assert(has_text_substr(ui_rm, "Passed 5 steps"));
    assert(!ui_rm.needs_redraw);

    // Also verify global `kui::theme_global_mut().reduced_motion = true` (kui::disabled_motion())
    // settles Test Run cleanly AND stops shimmer RAF on a controlled `Running` step!
    kui::theme_global_mut().reduced_motion = true;
    var ui_grm = kui_ui::Ui { .. };
    var dl_grm = kui_ui::DrawList { .. };
    var fb_grm = kui_flow_builder::new("flb-grm")
        .with_step_status("research", kui_flow_builder::FlowRunStatus.Running);
    fb_frame(fb_grm, ui_grm, dl_grm);
    fb_frame(fb_grm, ui_grm, dl_grm);
    assert(has_text_exact(ui_grm, "Running"));
    assert(!ui_grm.needs_redraw);
    kui::theme_global_mut().reduced_motion = false;
}

// --- 5. Connector Geometry, Anchored Popover Dismiss, Spotlight Dimming & Zero Idle Pill Gap ---

fn test_connector_alignment_popover_dismiss_and_spotlight() {
    reset_env(10.0);
    var ui = kui_ui::Ui { reduced_motion: true, .. };
    var dl = kui_ui::DrawList { .. };
    var fb = kui_flow_builder::new("flb-geo").with_height(800.0);
    fb.stop_test_run();
    let base = kui_ui::eid_hash("flb-geo");

    fb_frame(fb, ui, dl, 1280.0, 1000.0);

    // Connector '+' button MUST be centered directly ON the step card vertical centerline!
    let signup_b = ui.bounds_of(kui_flow_builder::card_eid(base, "signup"));
    let plus1_b = ui.bounds_of(kui_flow_builder::plus_eid(base, "root-1"));
    let signup_cx = signup_b.origin.x + signup_b.size.width * 0.5;
    let plus1_cx = plus1_b.origin.x + plus1_b.size.width * 0.5;
    assert(abs(signup_cx - plus1_cx) < 1.5);
    assert(abs(plus1_b.size.width - 18.0) < 1.0);
    assert(abs(plus1_b.size.height - 18.0) < 1.0);

    // Open anchored 244px floating template popover
    assert(click_eid(ui, kui_flow_builder::plus_eid(base, "root-1")));
    fb_frame(fb, ui, dl, 1280.0, 1000.0);
    let menu_b = ui.bounds_of(kui_flow_builder::menu_eid(base, "root-1"));
    assert(abs(menu_b.size.width - 244.0) < 1.5);
    assert(menu_b.size.height > 150.0);

    // Click outside dismisses popover
    click_point(ui, 10.0, 10.0);
    fb_frame(fb, ui, dl, 1280.0, 1000.0);
    assert(!has_ui_eid(ui, kui_flow_builder::menu_eid(base, "root-1")));

    // Reopen popover -> Escape dismisses popover
    assert(click_eid(ui, kui_flow_builder::plus_eid(base, "root-1")));
    fb_frame(fb, ui, dl, 1280.0, 1000.0);
    assert(has_ui_eid(ui, kui_flow_builder::menu_eid(base, "root-1")));
    press_key(ui, "Escape");
    fb_frame(fb, ui, dl, 1280.0, 1000.0);
    assert(!has_ui_eid(ui, kui_flow_builder::menu_eid(base, "root-1")));

    // Spotlight dimming: selecting `crm-deal` lights trunk + Enterprise lane, dims Self-serve steps to 0.34
    assert(click_eid(ui, kui_flow_builder::card_eid(base, "crm-deal")));
    fb_frame(fb, ui, dl, 1280.0, 1000.0);
    assert(fb.selected_id() == "crm-deal");
    let crm_node_idx = find_ui_node(ui, kui_flow_builder::card_eid(base, "crm-deal"));
    let wel_node_idx = find_ui_node(ui, kui_flow_builder::card_eid(base, "welcome-mail"));
    assert(crm_node_idx >= 0 && wel_node_idx >= 0);
    // Parent wrapper of card_btn carries the spotlight opacity
    let crm_wrap = ui.nodes[crm_node_idx].parent;
    let wel_wrap = ui.nodes[wel_node_idx].parent;
    assert(crm_wrap >= 0 && wel_wrap >= 0);
    assert(ui.nodes[crm_wrap].style.opacity > 0.95);
    assert(abs(ui.nodes[wel_wrap].style.opacity - 0.34) < 0.05);

    // Hovering a step also activates spotlight dimming
    fb.clear_selection();
    fb_frame(fb, ui, dl, 1280.0, 1000.0);
    assert(hover_eid(ui, kui_flow_builder::card_eid(base, "welcome-mail")));
    fb_frame(fb, ui, dl, 1280.0, 1000.0);
    let crm_wrap2 = ui.nodes[find_ui_node(ui, kui_flow_builder::card_eid(base, "crm-deal"))].parent;
    let wel_wrap2 = ui.nodes[find_ui_node(ui, kui_flow_builder::card_eid(base, "welcome-mail"))].parent;
    assert(ui.nodes[wel_wrap2].style.opacity > 0.95);
    assert(abs(ui.nodes[crm_wrap2].style.opacity - 0.34) < 0.05);

    // Idle non-branch step (`signup`) shows "–" duration and does NOT render any 0x0 idle status pill
    assert(has_text_exact(ui, "–"));
    assert(has_text_exact(ui, "If / else"));
    // Verify zero 0x0 phantom child inside `signup` header row:
    let signup_card_idx = find_ui_node(ui, kui_flow_builder::card_eid(base, "signup"));
    assert(signup_card_idx >= 0);
    // card_btn -> inner -> card_body -> content_col -> head_row (must have exactly 2 children: icon + title/detail!)
    let inner_idx = ui.nodes[signup_card_idx].first_child;
    let body_idx = ui.nodes[inner_idx].first_child;
    let col_idx = ui.nodes[body_idx].first_child;
    let head_idx = ui.nodes[col_idx].first_child;
    assert(ui.nodes[head_idx].child_count == 2);
}

// --- 6. Keyboard Shortcuts (`Cmd/Ctrl+Z`, `Alt+Up/Down`, `Up/Down/Home/End`, `Delete`, `Escape`, `Return`) ---

fn test_keyboard_shortcuts() {
    reset_env(10.0);
    var ui = kui_ui::Ui { reduced_motion: true, .. };
    var dl = kui_ui::DrawList { .. };
    var fb = kui_flow_builder::new("flb-kb");
    fb.stop_test_run();
    let base = kui_ui::eid_hash("flb-kb");

    fb_frame(fb, ui, dl);

    // Down selects first step (`signup`), Down again selects `research`
    press_key(ui, "Down");
    fb_frame(fb, ui, dl);
    assert(fb.selected_id() == "signup");

    press_key(ui, "Down");
    fb_frame(fb, ui, dl);
    assert(fb.selected_id() == "research");

    // End jumps to last step (`quickstart`), Home jumps to `signup`
    press_key(ui, "End");
    fb_frame(fb, ui, dl);
    assert(fb.selected_id() == "quickstart");

    press_key(ui, "Home");
    fb_frame(fb, ui, dl);
    assert(fb.selected_id() == "signup");

    // Navigate to `crm-deal` (index 3 in flat: signup, research, company-size, crm-deal)
    press_key(ui, "Down");
    fb_frame(fb, ui, dl);
    press_key(ui, "Down");
    fb_frame(fb, ui, dl);
    press_key(ui, "Down");
    fb_frame(fb, ui, dl);
    assert(fb.selected_id() == "crm-deal");

    // Alt+Down moves `crm-deal` below `slack-ae`
    press_key(ui, "Down", true, false, false);
    fb_frame(fb, ui, dl);
    assert(fb.steps()[2].paths[0].steps()[0].id == "slack-ae");
    assert(fb.steps()[2].paths[0].steps()[1].id == "crm-deal");

    // Alt+Up moves `crm-deal` back above `slack-ae`
    press_key(ui, "Up", true, false, false);
    fb_frame(fb, ui, dl);
    assert(fb.steps()[2].paths[0].steps()[0].id == "crm-deal");

    // Delete removes `crm-deal`
    press_key(ui, "Delete");
    fb_frame(fb, ui, dl);
    assert(fb.total_step_count() == 7);

    // Cmd+Z restores `crm-deal` (1 step popped)
    press_key(ui, "z", false, true, false);
    fb_frame(fb, ui, dl);
    assert(fb.total_step_count() == 8);
    assert(fb.can_undo());

    // Ctrl+Z pops the Alt+Up edit
    press_key(ui, "z", false, false, true);
    fb_frame(fb, ui, dl);
    assert(fb.steps()[2].paths[0].steps()[0].id == "slack-ae");

    // Escape clears selection
    press_key(ui, "Escape");
    fb_frame(fb, ui, dl);
    assert(!fb.has_selected());

    // Return on focused Test run button triggers a test run (settles immediately under reduced_motion)
    ui.set_focus(kui_flow_builder::run_btn_eid(base), true);
    press_key(ui, "Return");
    fb_frame(fb, ui, dl);
    assert(has_text_exact(ui, "Passed"));

    // Backspace removes selected step; Space activates focused Undo button!
    fb.select_step("research");
    fb_frame(fb, ui, dl);
    press_key(ui, "Backspace");
    fb_frame(fb, ui, dl);
    assert(fb.total_step_count() == 7);
    ui.set_focus(kui_flow_builder::undo_btn_eid(base), true);
    press_key(ui, "Space");
    fb_frame(fb, ui, dl);
    assert(fb.total_step_count() == 8);
}

// --- 7. Controlled Status Map, 3-Lane Branch & All Icon Keys ---

fn test_controlled_status_three_lanes_and_all_icons() {
    reset_env(10.0);
    var ui = kui_ui::Ui { reduced_motion: true, .. };
    var dl = kui_ui::DrawList { .. };

    var p0_steps: kui_flow_builder::FlowStep[..2] = [];
    p0_steps.push(
        kui_flow_builder::new("db-write", kui_flow_builder::FlowStepKind.Action, "Write audit")
            .with_icon("database")
            .with_detail("Postgres")
            .with_note("Appends row"),
    );
    var p1_steps: kui_flow_builder::FlowStep[..2] = [];
    p1_steps.push(
        kui_flow_builder::new("http-call", kui_flow_builder::FlowStepKind.Action, "Call webhook")
            .with_icon("http")
            .with_detail("POST /events")
            .with_note("Notifies downstream"),
    );
    var p2_steps: kui_flow_builder::FlowStep[..2] = [];
    p2_steps.push(
        kui_flow_builder::new("mail-user", kui_flow_builder::FlowStepKind.Action, "Email owner")
            .with_icon("mail")
            .with_detail("SMTP")
            .with_note("Sends alert"),
    );

    var three_paths: kui_flow_builder::FlowBranchPath[..3] = [];
    three_paths.push(kui_flow_builder::new("gold", "Gold").with_steps(p0_steps));
    three_paths.push(kui_flow_builder::new("silver", "Silver").with_steps(p1_steps));
    three_paths.push(kui_flow_builder::new("bronze", "Bronze").with_steps(p2_steps));

    var custom_steps: kui_flow_builder::FlowStep[..6] = [];
    custom_steps.push(
        kui_flow_builder::step_new("hook", kui_flow_builder::FlowStepKind.Trigger, "Webhook received")
            .with_icon("webhook")
            .with_detail("POST /hook"),
    );
    custom_steps.push(
        kui_flow_builder::step_new("assign", kui_flow_builder::FlowStepKind.Action, "Assign owner")
            .with_icon("user")
            .with_detail("Routing"),
    );
    custom_steps.push(
        kui_flow_builder::step_new("todo", kui_flow_builder::FlowStepKind.Action, "Create checklist")
            .with_icon("task")
            .with_detail("Ops"),
    );
    custom_steps.push(
        kui_flow_builder::step_new("tier", kui_flow_builder::FlowStepKind.Branch, "Account tier")
            .with_detail("plan")
            .with_paths(three_paths),
    );

    var statuses: kui_flow_builder::FlowStatusEntry[..4] = [];
    statuses.push(kui_flow_builder::status_entry_new("hook", kui_flow_builder::FlowRunStatus.Done));
    statuses.push(kui_flow_builder::status_entry_new("assign", kui_flow_builder::FlowRunStatus.Running));
    statuses.push(kui_flow_builder::status_entry_new("todo", kui_flow_builder::FlowRunStatus.Failed));
    statuses.push(kui_flow_builder::status_entry_new("bronze", kui_flow_builder::FlowRunStatus.Skipped));

    var fb = kui_flow_builder::new("flb-custom")
        .with_name("Tier routing")
        .with_name_zh("分层路由")
        .with_steps(custom_steps)
        .with_status(statuses)
        .with_selected("assign")
        .with_height(360.0);

    assert(fb.total_step_count() == 7);
    assert(fb.selected_id() == "assign");
    assert(!fb.is_running());

    fb_frame(fb, ui, dl);
    assert(has_text_exact(ui, "Tier routing"));
    assert(has_text_exact(ui, "7 steps"));
    assert(has_text_exact(ui, "Gold"));
    assert(has_text_exact(ui, "Silver"));
    assert(has_text_exact(ui, "Bronze"));
    assert(has_text_exact(ui, "Passed"));
    assert(has_text_exact(ui, "Running"));
    assert(has_text_exact(ui, "Failed"));
    assert(has_ui_eid(ui, kui_flow_builder::path_strike_eid(kui_ui::eid_hash("flb-custom"), "bronze")));
}

// --- 8. Desktop (1280x760) & Mobile (390x760) Responsive Layout (Zero Horizontal Overflow!) ---

fn test_desktop_and_mobile_responsive_layout() {
    reset_env(10.0);
    var ui = kui_ui::Ui { reduced_motion: true, .. };
    var dl = kui_ui::DrawList { .. };
    var fb = kui_flow_builder::new("flb-resp");
    fb.stop_test_run();
    let base = kui_ui::eid_hash("flb-resp");

    // Desktop 1280x760: exact 256x88 step cards, 428px canvas, side-by-side Enterprise & Self-serve lanes
    fb_frame(fb, ui, dl, 1280.0, 760.0);
    let canvas_b = ui.bounds_of(kui_flow_builder::canvas_eid(base));
    assert(abs(canvas_b.size.height - 428.0) < 1.5);
    assert(canvas_b.size.width <= 621.0);
    let card_b = ui.bounds_of(kui_flow_builder::card_eid(base, "signup"));
    assert(abs(card_b.size.width - 256.0) < 1.5);
    assert(abs(card_b.size.height - 88.0) < 1.5);

    let ent_b = ui.bounds_of(kui_flow_builder::card_eid(base, "crm-deal"));
    let ss_b = ui.bounds_of(kui_flow_builder::card_eid(base, "welcome-mail"));
    // Side-by-side on desktop: Self-serve sits to the right of Enterprise!
    assert(ss_b.origin.x > ent_b.origin.x + 200.0);

    // Mobile 390x760: branch lanes stack cleanly vertically with ZERO horizontal overflow!
    fb_frame(fb, ui, dl, 390.0, 760.0);
    fb_frame(fb, ui, dl, 390.0, 760.0);
    let mob_outer = ui.bounds_of(kui_flow_builder::outer_eid(base));
    assert(mob_outer.size.width <= 390.5);
    let mob_ent = ui.bounds_of(kui_flow_builder::card_eid(base, "crm-deal"));
    let mob_ss = ui.bounds_of(kui_flow_builder::card_eid(base, "welcome-mail"));
    assert(mob_ent.origin.x >= -0.5 && mob_ent.origin.x + mob_ent.size.width <= 390.5);
    assert(mob_ss.origin.x >= -0.5 && mob_ss.origin.x + mob_ss.size.width <= 390.5);
    // Stacked vertically on mobile: Self-serve sits below Enterprise!
    assert(mob_ss.origin.y > mob_ent.origin.y + 80.0);

    // Anchored 244px template popover also stays within [0, 390] on mobile!
    assert(click_eid(ui, kui_flow_builder::plus_eid(base, "root-1")));
    fb_frame(fb, ui, dl, 390.0, 760.0);
    let mob_menu = ui.bounds_of(kui_flow_builder::menu_eid(base, "root-1"));
    assert(mob_menu.origin.x >= -0.5);
    assert(mob_menu.origin.x + mob_menu.size.width <= 390.5);
}

// --- 9. Loading, Empty + CTA, Dark Mode + Chinese i18n & Session-Isolated `demo(ui)` ---

fn test_loading_empty_cta_dark_zh_and_demo_isolation() {
    reset_env(10.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };

    // Loading skeleton
    var fb_load = kui_flow_builder::new("flb-load").with_loading(true);
    fb_frame(fb_load, ui, dl);
    assert(has_ui_eid(ui, kui_flow_builder::loading_eid(kui_ui::eid_hash("flb-load"))));
    assert(ui.needs_redraw);

    ui.reduced_motion = true;
    fb_frame(fb_load, ui, dl);
    assert(!ui.needs_redraw);

    // Empty state + "Load onboarding flow" CTA
    var fb_emp = kui_flow_builder::new("flb-emp").with_empty(true);
    let emp_base = kui_ui::eid_hash("flb-emp");
    assert(fb_emp.total_step_count() == 0);
    fb_frame(fb_emp, ui, dl);
    assert(has_ui_eid(ui, kui_flow_builder::empty_eid(emp_base)));
    assert(has_text_exact(ui, "Start with a trigger"));
    assert(has_text_exact(ui, "Load onboarding flow"));
    assert(click_eid(ui, kui_flow_builder::add_trigger_eid(emp_base)));
    fb_frame(fb_emp, ui, dl);
    assert(fb_emp.total_step_count() == 8);
    assert(has_text_exact(ui, "New signup"));

    // Dark mode + Chinese localization (`ui.chinese` and `UiLanguage.Chinese`)
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::set_ui_language(kui::UiLanguage.Chinese);
    ui.dark_mode = true;
    ui.chinese = false; // Verify global `UiLanguage.Chinese` alone activates ZH!
    fb_frame(fb_emp, ui, dl);
    assert(has_text_exact(ui, "新注册用户自动引导"));
    assert(has_text_exact(ui, "测试运行"));
    assert(has_text_exact(ui, "新用户注册"));
    assert(has_text_exact(ui, "企业客户"));
    assert(has_text_exact(ui, "自助团队"));

    kui::set_ui_language(kui::UiLanguage.English);
    ui.chinese = true; // Verify `ui.chinese` alone also activates ZH!
    fb_frame(fb_emp, ui, dl);
    assert(has_text_exact(ui, "新注册用户自动引导"));

    // Session-isolated `demo(ui)` across preview slots 0 and 1
    reset_env(10.0);
    var ui0 = kui_ui::Ui { reduced_motion: true, preview_slot: 0, .. };
    var ui1 = kui_ui::Ui { reduced_motion: true, preview_slot: 1, .. };
    var dl0 = kui_ui::DrawList { .. };
    var dl1 = kui_ui::DrawList { .. };

    demo_frame(ui0, dl0);
    demo_frame(ui1, dl1);
    let b0 = kui_ui::eid_hash("flow-builder");
    let b1 = kui_ui::eid_hash("flow-builder-1");
    assert(has_ui_eid(ui0, kui_flow_builder::card_eid(b0, "signup")));
    assert(has_ui_eid(ui1, kui_flow_builder::card_eid(b1, "signup")));

    // Mutate slot 0 by removing `research` via UI; slot 1 stays untouched at 8 steps!
    assert(click_eid(ui0, kui_flow_builder::card_eid(b0, "research")));
    demo_frame(ui0, dl0);
    assert(click_eid(ui0, kui_flow_builder::rm_eid(b0, "research")));
    demo_frame(ui0, dl0);
    assert(!has_ui_eid(ui0, kui_flow_builder::card_eid(b0, "research")));
    assert(has_text_exact(ui0, "7 steps"));

    demo_frame(ui1, dl1);
    assert(has_ui_eid(ui1, kui_flow_builder::card_eid(b1, "research")));
    assert(has_text_exact(ui1, "8 steps"));
}

fn main() {
    test_insert_remove_branch_lift_and_undo_preserve_step_hierarchy();
    test_consecutive_inserts_root_branch_nested_branch_and_remove_research();
    test_reorder_root_and_branches_plus_multilevel_undo();
    test_live_run_persistence_and_reduced_motion_completion();
    test_connector_alignment_popover_dismiss_and_spotlight();
    test_keyboard_shortcuts();
    test_controlled_status_three_lanes_and_all_icons();
    test_desktop_and_mobile_responsive_layout();
    test_loading_empty_cta_dark_zh_and_demo_isolation();
}
