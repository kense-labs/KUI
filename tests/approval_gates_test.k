// Comprehensive parity tests for KUI `approval-gates` (ApprovalGates):
//   1. Direct port of Rust `approval_gates_stack_advances_and_tracks_held_steps`
//   2. Reject-with-remaining-open-gates parity (never hides remaining open gates; summary prioritizes Waiting on you)
//   3. Live `Running` vs non-live `All clear` summary & cleared card states
//   4. Real inline `kui::Editor` edit/override flow (typing, `⌘↵` & `Return` submit, `Escape` cancel, Reject-with-note, expanded decided row note rendering)
//   5. Arbitrary 1 / 2 / 5-gate stacks, multi-file >8-line diffs, peeking stack rims, empty holds, & decided-section visibility
//   6. Desktop `1280x760` + Narrow Mobile `390x760` responsive layout (zero overflow, hidden inline task / decided agent & time)
//   7. Animations & timers: `reject_shake` (`0.28s, ±4px`), `deck_rise`, `pro_timed_toast` expiry & hover pause, RAF policy, & `reduced_motion`
//   8. Keyboard navigation (`Left`/`Right`, `Return`/`Space`, `Escape`, editor-focused isolation) & ARIA roles
//   9. Loading skeleton, empty state (`ProIcon.Shield`), dark mode, EN/ZH localization (`ui.chinese` & `UiLanguage.Chinese`), & `demo(ui)` preview-slot isolation.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.approval_gates;

fn gates_frame(
    ag: kui_approval_gates::ApprovalGates&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = ag.render(ui);
    let root = kui_ui::div(ui).size_full().child(el);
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
    let el = kui_approval_gates::demo(ui);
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

fn hover_eid(ui: kui_ui::Ui&, target: u64) {
    let b = ui.bounds_of(target);
    assert(b.size.width > 0.0 && b.size.height > 0.0);
    ui.push_event_key(
        kui_ui::UiEvent {
            kind: kui_ui::UiEventKind.MouseMove,
            x: b.origin.x + b.size.width * 0.5,
            y: b.origin.y + b.size.height * 0.5,
            ..
        },
        "",
    );
}

fn press_key(ui: kui_ui::Ui&, key_name: const u8[:], meta: bool = false, shift: bool = false) {
    ui.push_event_key(
        kui_ui::UiEvent {
            kind: kui_ui::UiEventKind.KeyDown,
            meta: meta,
            shift: shift,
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

fn assert_no_horizontal_overflow(ui: const kui_ui::Ui&, max_w: f32) {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let b = ui.nodes[idx].layout_bounds;
        if b.size.width > 0.0 && b.size.height > 0.0 {
            assert(b.origin.x >= -1.0);
            assert(b.origin.x + b.size.width <= max_w + 1.0);
        }
        idx += 1;
    }
}

// 1. Direct port of Rust `approval_gates_stack_advances_and_tracks_held_steps`
fn test_approval_gates_stack_advances_and_tracks_held_steps() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);

    var ag = kui_approval_gates::new("test-approval-gates");
    assert(ag.id() == "test-approval-gates");
    assert(ag.open_count() == 2);
    assert(ag.decided_count() == 1);
    assert(ag.held_step_count() == 3);

    ag.decide("prices", kui_approval_gates::GateDecision.Edited, true, "Set Team to $22/seat");
    assert(ag.open_count() == 1);
    assert(ag.decided_count() == 2);
    assert(ag.held_step_count() == 1);
    // File gate records `note` without overwriting `input` (matches Rust L543-548)
    assert(ag.gates()[1].status == kui_approval_gates::GateStatus.Edited);
    assert(ag.gates()[1].has_note && ag.gates()[1].note == "Set Team to $22/seat");
    assert(!ag.gates()[1].has_input);

    ag.decide("email-trials", kui_approval_gates::GateDecision.Rejected, false, "");
    assert(ag.open_count() == 0);
    assert(ag.decided_count() == 3);
    assert(ag.held_step_count() == 0);

    ag.reset();
    assert(ag.open_count() == 2);
    assert(ag.decided_count() == 1);
    assert(ag.held_step_count() == 3);
    assert(ag.gates()[1].status == kui_approval_gates::GateStatus.Open);
    assert(!ag.gates()[1].has_note);

    let evs = ag.drain_events();
    assert(evs.len == 3);
    let ev0_ok = match evs[0] {
        Decided dec => dec.id == "prices"
            && dec.decision == kui_approval_gates::GateDecision.Edited
            && dec.has_value
            && dec.value == "Set Team to $22/seat",
        _ => false,
    };
    let ev1_ok = match evs[1] {
        Decided dec => dec.id == "email-trials"
            && dec.decision == kui_approval_gates::GateDecision.Rejected
            && !dec.has_value,
        _ => false,
    };
    let ev2_ok = match evs[2] {
        Reset => true,
        _ => false,
    };
    assert(ev0_ok && ev1_ok && ev2_ok);
    assert(ag.events().len == 0);

    let custom = kui_approval_gates::gate_new(
        "deploy",
        "Ops",
        kui_approval_gates::GateKind.Tool,
        "Deploy release",
        "Touches prod",
    )
        .with_status(kui_approval_gates::GateStatus.Open);
    assert(custom.status == kui_approval_gates::GateStatus.Open);
    assert(custom.at == "just now");
}

// 2. Rejecting one gate keeps remaining open gates visible & summary prioritizes `Waiting on you`
fn test_reject_with_remaining_open_gates_and_summary_priority() {
    kui_ui::set_test_clock(true, 200.0);
    defer kui_ui::set_test_clock(false);
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);
    ui.reduced_motion = true;

    var ag = kui_approval_gates::new("rej-stack");
    let base = kui_ui::eid_hash("rej-stack");

    // Frame 0: 2 open gates, 1 decided -> Replay hidden (`decided_len == 1`), pager shows "1 of 2"
    gates_frame(ag, ui, dl);
    assert(kui_ui::drawlist_has_text(dl, "Waiting on you"));
    assert(kui_ui::drawlist_has_text(dl, "Paused – 3 steps wait on 2 gates"));
    assert(kui_ui::drawlist_has_text(dl, "Change prices in pricing.ts"));
    assert(kui_ui::drawlist_has_text(dl, "Holds 2 steps: "));
    assert(kui_ui::drawlist_has_text(dl, "1 of 2"));
    assert(find_node_by_eid(ui, kui_approval_gates::top_reset_eid(base)) < 0);

    // Click Reject on first open gate (`prices`)
    click_eid(ui, kui_approval_gates::reject_btn_eid(base));
    gates_frame(ag, ui, dl);

    assert(ag.open_count() == 1);
    assert(ag.decided_count() == 2);
    assert(ag.held_step_count() == 1);
    // Remaining open gate MUST STILL be visible!
    assert(kui_ui::drawlist_has_text(dl, "Email 1,284 trial users"));
    // Summary MUST prioritize remaining open gates over `any_rejected`!
    assert(kui_ui::drawlist_has_text(dl, "Waiting on you"));
    assert(!kui_ui::drawlist_has_text(dl, "Stopped at rejected gate"));
    // Singular grammar for 1 step / 1 gate
    assert(kui_ui::drawlist_has_text(dl, "Paused – 1 step wait on 1 gate"));
    assert(kui_ui::drawlist_has_text(dl, "Holds 1 step: "));
    // Replay button now appears (`decided_len == 2 > 1`); pager hides (`open_len == 1`)
    assert(find_node_by_eid(ui, kui_approval_gates::top_reset_eid(base)) >= 0);
    assert(find_node_by_eid(ui, kui_approval_gates::prev_gate_eid(base)) < 0);
    assert(find_node_by_eid(ui, kui_approval_gates::next_gate_eid(base)) < 0);
    // Decided section includes rejected gate with "Stopped the run"
    assert(kui_ui::drawlist_has_text(dl, "Stopped the run"));

    // Now approve the remaining open gate (`email-trials`) -> 0 open gates, `any_rejected == true`
    click_eid(ui, kui_approval_gates::approve_btn_eid(base));
    gates_frame(ag, ui, dl);

    assert(ag.open_count() == 0);
    assert(ag.decided_count() == 3);
    assert(kui_ui::drawlist_has_text(dl, "Stopped"));
    assert(kui_ui::drawlist_has_text(dl, "Stopped at rejected gate"));
    assert(kui_ui::drawlist_has_text(dl, "Run stopped at rejected gate"));
    assert(kui_ui::drawlist_has_text(dl, "Replay stack"));

    // Click Replay stack -> restores 2 open gates
    click_eid(ui, kui_approval_gates::empty_replay_eid(base));
    gates_frame(ag, ui, dl);
    assert(ag.open_count() == 2);
    assert(kui_ui::drawlist_has_text(dl, "Change prices in pricing.ts"));
}

// 3. `live == true` ("Running") vs `live == false` ("All clear") when all gates approve cleanly
fn test_live_running_and_non_live_all_clear() {
    kui_ui::set_test_clock(true, 300.0);
    defer kui_ui::set_test_clock(false);
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);
    ui.reduced_motion = true;

    // Live = true
    var ag_live = kui_approval_gates::new("live-run").with_live(true);
    let base1 = kui_ui::eid_hash("live-run");
    gates_frame(ag_live, ui, dl);
    click_eid(ui, kui_approval_gates::approve_btn_eid(base1));
    gates_frame(ag_live, ui, dl);
    click_eid(ui, kui_approval_gates::approve_btn_eid(base1));
    gates_frame(ag_live, ui, dl);
    assert(ag_live.open_count() == 0);
    assert(kui_ui::drawlist_has_text(dl, "Running"));
    assert(kui_ui::drawlist_has_text(dl, "Running – no gates blocking"));
    assert(kui_ui::drawlist_has_text(dl, "All approval gates cleared"));

    // Live = false
    var ag_done = kui_approval_gates::new("done-run").with_live(false);
    let base2 = kui_ui::eid_hash("done-run");
    gates_frame(ag_done, ui, dl);
    click_eid(ui, kui_approval_gates::approve_btn_eid(base2));
    gates_frame(ag_done, ui, dl);
    click_eid(ui, kui_approval_gates::approve_btn_eid(base2));
    gates_frame(ag_done, ui, dl);
    assert(ag_done.open_count() == 0);
    assert(kui_ui::drawlist_has_text(dl, "All clear"));
    assert(kui_ui::drawlist_has_text(dl, "Completed – all gates decided"));
    assert(kui_ui::drawlist_has_text(dl, "All approval gates cleared"));
}

// 4. Real inline `kui::Editor`: typing, `Escape` cancel, `⌘↵` & `Return` submit, & expanded decided note
fn test_real_inline_editor_edit_submit_cancel_and_decided_note() {
    kui_ui::set_test_clock(true, 400.0);
    defer kui_ui::set_test_clock(false);
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);
    ui.reduced_motion = true;

    var ag = kui_approval_gates::new("ed-gates");
    let base = kui_ui::eid_hash("ed-gates");
    let ed_id = kui_approval_gates::payload_editor_eid(base);

    gates_frame(ag, ui, dl);
    assert(!ag.is_editing());

    // Click Edit on `prices` -> opens REAL editor seeded with non-Del diff lines (NEVER hardcoded override!)
    click_eid(ui, kui_approval_gates::edit_btn_eid(base));
    gates_frame(ag, ui, dl);
    assert(ag.is_editing());
    assert(ag.editing_gate_id() == "prices");
    assert(ui.is_focused(ed_id));
    assert(kui_ui::drawlist_has_text(dl, "Cancel"));
    assert(kui_ui::drawlist_has_text(dl, "Approve changes"));
    assert(kui_ui::drawlist_has_text(dl, "EDIT BEFORE APPROVING"));
    assert(!kui_ui::drawlist_has_text(dl, "Override: Keep existing trial cohorts"));
    assert(find(kui::text_value(ag.payload_editor), "seat: 12") >= 0);

    // Press Escape -> cancels editing & restores focus to root
    press_key(ui, "Escape");
    gates_frame(ag, ui, dl);
    assert(!ag.is_editing());
    assert(ag.open_count() == 2);
    assert(ui.is_focused(base));

    // Re-open Edit, select all (Cmd+A), type custom override, and submit via `⌘↵` (meta+Return)
    click_eid(ui, kui_approval_gates::edit_btn_eid(base));
    gates_frame(ag, ui, dl);
    assert(ag.is_editing() && ui.is_focused(ed_id));

    press_key(ui, "a", true, false);
    type_ascii(ui, "Cap Pro at $11/seat");
    gates_frame(ag, ui, dl);
    assert(kui::text_value(ag.payload_editor) == "Cap Pro at $11/seat");
    assert(kui_ui::drawlist_has_text(dl, "Cap Pro at $11/seat"));

    press_key(ui, "Return", true, false);
    gates_frame(ag, ui, dl);
    assert(!ag.is_editing());
    assert(ag.open_count() == 1);
    assert(ag.gates()[1].status == kui_approval_gates::GateStatus.Edited);
    assert(ag.gates()[1].has_note && ag.gates()[1].note == "Cap Pro at $11/seat");
    assert(!ag.gates()[1].has_input);

    // Click decided row `prices` -> expands panel showing reason + saved edited note!
    click_eid(ui, kui_approval_gates::dec_row_eid(base, "prices"));
    gates_frame(ag, ui, dl);
    assert(ag.is_decided_expanded("prices"));
    assert(kui_ui::drawlist_has_text(dl, "Changes what customers pay from Monday"));
    assert(kui_ui::drawlist_has_text(dl, "Cap Pro at $11/seat"));

    // Next open gate (`email-trials`, Message kind): Edit + type + plain `Return` submit!
    click_eid(ui, kui_approval_gates::edit_btn_eid(base));
    gates_frame(ag, ui, dl);
    assert(ag.is_editing() && ag.editing_gate_id() == "email-trials");
    assert(find(kui::text_value(ag.payload_editor), "active-trials@segment.kense.dev") >= 0);

    press_key(ui, "a", true, false);
    type_ascii(ui, "Delay announcement 24h");
    press_key(ui, "Return", false, false);
    gates_frame(ag, ui, dl);

    assert(!ag.is_editing());
    assert(ag.open_count() == 0);
    assert(ag.gates()[2].status == kui_approval_gates::GateStatus.Edited);
    assert(ag.gates()[2].has_note && ag.gates()[2].note == "Delay announcement 24h");
    // Non-File gate updates `input` too (matches Rust L544-546)
    assert(ag.gates()[2].has_input && ag.gates()[2].input == "Delay announcement 24h");

    // Expand `email-trials` decided row -> note renders
    click_eid(ui, kui_approval_gates::dec_row_eid(base, "email-trials"));
    gates_frame(ag, ui, dl);
    assert(kui_ui::drawlist_has_text(dl, "Delay announcement 24h"));

    // Reset, click Edit, type note, and click "Approve changes" button directly
    click_eid(ui, kui_approval_gates::empty_replay_eid(base));
    gates_frame(ag, ui, dl);
    click_eid(ui, kui_approval_gates::edit_btn_eid(base));
    gates_frame(ag, ui, dl);
    press_key(ui, "a", true, false);
    type_ascii(ui, "Roll out Monday 09:00 UTC");
    gates_frame(ag, ui, dl);
    click_eid(ui, kui_approval_gates::approve_btn_eid(base));
    gates_frame(ag, ui, dl);
    assert(ag.gates()[1].status == kui_approval_gates::GateStatus.Edited);
    assert(ag.gates()[1].has_note && ag.gates()[1].note == "Roll out Monday 09:00 UTC");

    // Reject while editing attaches trimmed note to rejected gate (matches Rust L1533-1541)
    click_eid(ui, kui_approval_gates::top_reset_eid(base));
    gates_frame(ag, ui, dl);
    click_eid(ui, kui_approval_gates::edit_btn_eid(base));
    gates_frame(ag, ui, dl);
    press_key(ui, "a", true, false);
    type_ascii(ui, "Wait for legal sign-off");
    gates_frame(ag, ui, dl);
    click_eid(ui, kui_approval_gates::reject_btn_eid(base));
    gates_frame(ag, ui, dl);
    assert(ag.gates()[1].status == kui_approval_gates::GateStatus.Rejected);
    assert(ag.gates()[1].has_note && ag.gates()[1].note == "Wait for legal sign-off");
}

// 5. Arbitrary 1 / 2 / 5-gate stacks, multi-file >8-line diffs, peeking rims, & empty holds
fn test_arbitrary_stacks_multi_file_diffs_and_peeking_rims() {
    kui_ui::set_test_clock(true, 500.0);
    defer kui_ui::set_test_clock(false);
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);
    ui.reduced_motion = true;

    // 5a. Single open gate with NO holds and NO decided gates
    var one_list: kui_approval_gates::ApprovalGate[..1] = [];
    one_list.push(
        kui_approval_gates::gate_new(
            "solo",
            "Ops",
            kui_approval_gates::GateKind.Tool,
            "Flush CDN cache",
            "Purges edge assets globally",
        )
            .with_input("fastly purge --all"),
    );
    var ag1 = kui_approval_gates::new("solo-stack")
        .without_task()
        .with_gates(one_list);
    let base1 = kui_ui::eid_hash("solo-stack");
    gates_frame(ag1, ui, dl);

    assert(ag1.open_count() == 1 && ag1.decided_count() == 0 && ag1.held_step_count() == 0);
    // Decided section hidden when `decided_len == 0`
    assert(!kui_ui::drawlist_has_text(dl, "DECIDED\x00"));
    assert(find_node_by_eid(ui, kui_approval_gates::dec_row_eid(base1, "solo")) < 0);
    // Holds row omits "Holds 0 steps:"
    assert(!kui_ui::drawlist_has_text(dl, "Holds 0"));
    // Pager & peeking rims hidden for 1 gate
    assert(find_node_by_eid(ui, kui_approval_gates::prev_gate_eid(base1)) < 0);
    assert(find_node_by_eid(ui, kui_approval_gates::peek_eid(base1, 1)) < 0);

    // 5a-2. Two-gate stack: shows "1 of 2" and exactly 1 peeking rim (`peek-1` present, `peek-2` absent)
    var two_list: kui_approval_gates::ApprovalGate[..2] = [];
    two_list.push(
        kui_approval_gates::gate_new("t1", "Coder", kui_approval_gates::GateKind.Tool, "Run linter", "Checks formatting")
            .with_input("pnpm lint"),
    );
    two_list.push(
        kui_approval_gates::gate_new("t2", "Ops", kui_approval_gates::GateKind.Tool, "Tag release", "Creates v2.4 git tag")
            .with_input("git tag v2.4"),
    );
    var ag2 = kui_approval_gates::new("two-stack").with_gates(two_list);
    let base2 = kui_ui::eid_hash("two-stack");
    gates_frame(ag2, ui, dl);
    assert(ag2.open_count() == 2 && ag2.decided_count() == 0);
    assert(kui_ui::drawlist_has_text(dl, "1 of 2"));
    assert(find_node_by_eid(ui, kui_approval_gates::peek_eid(base2, 1)) >= 0);
    assert(find_node_by_eid(ui, kui_approval_gates::peek_eid(base2, 2)) < 0);
    click_eid(ui, kui_approval_gates::next_gate_eid(base2));
    gates_frame(ag2, ui, dl);
    assert(kui_ui::drawlist_has_text(dl, "2 of 2"));
    assert(kui_ui::drawlist_has_text(dl, "Tag release"));

    // 5b. 5-gate stack with multi-file diff (>8 lines across 2 files!)
    let df1 = kui_approval_gates::file_diff("src/billing/plans.ts")
        .with_line(kui_approval_gates::diff_context("export const TIERS = {"))
        .with_line(kui_approval_gates::diff_del("  starter: 5,"))
        .with_line(kui_approval_gates::diff_add("  starter: 7,"))
        .with_line(kui_approval_gates::diff_del("  pro: 10,"))
        .with_line(kui_approval_gates::diff_add("  pro: 12,"))
        .with_line(kui_approval_gates::diff_context("};"));
    let df2 = kui_approval_gates::file_diff("src/billing/checkout.ts")
        .with_line(kui_approval_gates::diff_context("export function subtotal(n: number) {"))
        .with_line(kui_approval_gates::diff_del("  return n * 10;"))
        .with_line(kui_approval_gates::diff_add("  return n * 12;"))
        .with_line(kui_approval_gates::diff_add("  // updated Q2 pricing"))
        .with_line(kui_approval_gates::diff_context("}"));

    var five_list: kui_approval_gates::ApprovalGate[..5] = [];
    five_list.push(
        kui_approval_gates::gate_new("g1", "Coder", kui_approval_gates::GateKind.File, "Update billing plans", "Two-file patch")
            .with_file_diff(df1)
            .with_file_diff(df2)
            .with_hold("Deploy API"),
    );
    five_list.push(
        kui_approval_gates::gate_new("g2", "Ops", kui_approval_gates::GateKind.Tool, "Rotate webhook secret", "Touches prod vault")
            .with_input("vault kv rotate stripe/webhook")
            .with_hold("Restart workers"),
    );
    five_list.push(
        kui_approval_gates::gate_new("g3", "Writer", kui_approval_gates::GateKind.Message, "Publish changelog", "Public blog post")
            .with_input("POST /api/changelog"),
    );
    five_list.push(
        kui_approval_gates::gate_new("g4", "Claude Reviewer", kui_approval_gates::GateKind.Agent, "Spawn security auditor", "Sub-agent run")
            .with_input("audit --scope billing"),
    );
    five_list.push(
        kui_approval_gates::gate_new("g5", "Deployer", kui_approval_gates::GateKind.Tool, "Promote canary 100%", "Final rollout")
            .with_input("kubectl rollout promote"),
    );

    var ag5 = kui_approval_gates::new("five-stack")
        .with_title("Release approvals")
        .with_task_text("Ship v2.4 billing")
        .with_gates(five_list);
    let base5 = kui_ui::eid_hash("five-stack");
    gates_frame(ag5, ui, dl);

    assert(ag5.open_count() == 5 && ag5.decided_count() == 0);
    assert(kui_ui::drawlist_has_text(dl, "1 of 5"));
    // Both diff files render inside scrollable `max_h(176)` container; scrolling down reveals line 11 (`updated Q2 pricing`)
    let diff_b = ui.bounds_of(kui_approval_gates::active_diff_eid(base5));
    assert(diff_b.size.height > 100.0 && diff_b.size.height <= 176.5);
    assert(kui_ui::drawlist_has_text(dl, "src/billing/plans.ts"));
    assert(kui_ui::drawlist_has_text(dl, "src/billing/checkout.ts"));
    ui.push_event_key(
        kui_ui::UiEvent {
            kind: kui_ui::UiEventKind.MouseMove,
            x: diff_b.origin.x + diff_b.size.width * 0.5,
            y: diff_b.origin.y + diff_b.size.height * 0.5,
            ..
        },
        "",
    );
    ui.push_event_key(
        kui_ui::UiEvent {
            kind: kui_ui::UiEventKind.MouseWheel,
            dy: -6.0,
            ..
        },
        "",
    );
    gates_frame(ag5, ui, dl);
    assert(kui_ui::drawlist_has_text(dl, "updated Q2 pricing"));

    // Both peeking rims (k=1 inset 12px, k=2 inset 24px) rendered behind front card!
    let pk1_idx = find_node_by_eid(ui, kui_approval_gates::peek_eid(base5, 1));
    let pk2_idx = find_node_by_eid(ui, kui_approval_gates::peek_eid(base5, 2));
    let fc_idx = find_node_by_eid(ui, kui_approval_gates::front_card_eid(base5));
    assert(pk1_idx >= 0 && pk2_idx >= 0 && fc_idx >= 0);
    let b_pk1 = ui.nodes[pk1_idx].layout_bounds;
    let b_pk2 = ui.nodes[pk2_idx].layout_bounds;
    let b_fc = ui.nodes[fc_idx].layout_bounds;
    assert(b_pk1.origin.x > b_fc.origin.x + 10.0);
    assert(b_pk2.origin.x > b_pk1.origin.x + 10.0);
    assert(b_pk2.origin.y < b_pk1.origin.y);
    assert(b_pk1.origin.y < b_fc.origin.y);

    // Click exposed 9px top rim of peeking rim 2 -> jumps directly to gate index 2 ("3 of 5")
    click_at(ui, b_pk2.origin.x + b_pk2.size.width * 0.5, b_pk2.origin.y + 4.0);
    gates_frame(ag5, ui, dl);
    assert(ag5.open_cursor() == 2);
    assert(kui_ui::drawlist_has_text(dl, "3 of 5"));
    assert(kui_ui::drawlist_has_text(dl, "Publish changelog"));

    // Click exposed 9px top rim of peeking rim 1 -> advances to gate index 3 ("4 of 5")
    let b_pk1_next = ui.bounds_of(kui_approval_gates::peek_eid(base5, 1));
    click_at(ui, b_pk1_next.origin.x + b_pk1_next.size.width * 0.5, b_pk1_next.origin.y + 4.0);
    gates_frame(ag5, ui, dl);
    assert(ag5.open_cursor() == 3);
    assert(kui_ui::drawlist_has_text(dl, "4 of 5"));
    assert(kui_ui::drawlist_has_text(dl, "Spawn security auditor"));

    // Approve all 5 gates and expand gate #5 (index 4!) in decided list
    var step_i: i64 = 0;
    while step_i < 5 {
        click_eid(ui, kui_approval_gates::approve_btn_eid(base5));
        gates_frame(ag5, ui, dl);
        step_i += 1;
    }
    assert(ag5.open_count() == 0 && ag5.decided_count() == 5);
    click_eid(ui, kui_approval_gates::dec_row_eid(base5, "g5"));
    gates_frame(ag5, ui, dl);
    assert(ag5.is_decided_expanded("g5"));
    assert(kui_ui::drawlist_has_text(dl, "Final rollout"));
    assert(kui_ui::drawlist_has_text(dl, "kubectl rollout promote"));
}

// 6. Desktop `1280x760` + Narrow Mobile `390x760` responsive layout & visual geometry parity
fn test_desktop_and_narrow_mobile_responsive_geometry() {
    kui_ui::set_test_clock(true, 600.0);
    defer kui_ui::set_test_clock(false);
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);
    ui.reduced_motion = true;

    var ag = kui_approval_gates::new("resp-gates");
    let base = kui_ui::eid_hash("resp-gates");

    // Desktop 1280x760
    gates_frame(ag, ui, dl, 1280.0, 760.0);
    let col_b = ui.bounds_of(kui_approval_gates::col_eid(base));
    let fc_idx = find_node_by_eid(ui, kui_approval_gates::front_card_eid(base));
    assert(fc_idx >= 0);
    let fc_b = ui.nodes[fc_idx].layout_bounds;
    assert(col_b.size.width > 555.0 && col_b.size.width <= 560.5);
    assert(fc_b.size.height >= 261.5);
    assert(dl.shadows.len > 0);
    // Border on front card is neutral `line_strong` (saturation == 0), NOT amber!
    assert(ui.nodes[fc_idx].style.border_color.s < 0.05);
    // Desktop shows inline task & decided row timestamp
    assert(kui_ui::drawlist_has_text(dl, "Launch the new pricing page"));
    assert(kui_ui::drawlist_has_text(dl, "· 6m ago"));
    assert_no_horizontal_overflow(ui, 1280.0);

    // Expand Full context -> numbered "1.", "2." items appear
    click_eid(ui, kui_approval_gates::ctx_btn_eid(base));
    gates_frame(ag, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "1."));
    assert(kui_ui::drawlist_has_text(dl, "2."));
    assert(kui_ui::drawlist_has_text(dl, "Compared seat pricing across Linear"));

    // Narrow mobile 390x760 (`cw < 500` -> narrow mode)
    gates_frame(ag, ui, dl, 390.0, 760.0);
    gates_frame(ag, ui, dl, 390.0, 760.0);
    let mob_col = ui.bounds_of(kui_approval_gates::col_eid(base));
    assert(mob_col.size.width > 300.0 && mob_col.size.width <= 360.0);
    // Inline task & decided row timestamp hidden in narrow mode!
    assert(!kui_ui::drawlist_has_text(dl, "Launch the new pricing page"));
    assert(!kui_ui::drawlist_has_text(dl, "· 6m ago"));
    assert_no_horizontal_overflow(ui, 390.0);
}

// 7. Animations: `reject_shake` (`0.28s, ±4px`), `deck_rise`, `pro_timed_toast` expiry & hover pause, RAF & `reduced_motion`
fn test_animations_shake_rise_toast_expiry_and_reduced_motion() {
    kui_ui::set_test_clock(true, 1000.0);
    defer kui_ui::set_test_clock(false);
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    ui.reduced_motion = false;
    kui::init(ui);

    var ag = kui_approval_gates::new("anim-gates");
    let base = kui_ui::eid_hash("anim-gates");
    gates_frame(ag, ui, dl);
    // Open gates present + motion enabled -> RAF requested
    assert(ui.needs_redraw);
    let rest_x = ui.bounds_of(kui_approval_gates::front_card_eid(base)).origin.x;

    // Click Reject -> triggers reject_shake + deck_rise + timed toast
    click_eid(ui, kui_approval_gates::reject_btn_eid(base));
    gates_frame(ag, ui, dl);
    assert(ui.needs_redraw);
    // Right after decide, `deck_rise` starts lifted (`opacity < 0.95`)
    let fc_rise_idx = find_node_by_eid(ui, kui_approval_gates::front_card_eid(base));
    assert(fc_rise_idx >= 0 && ui.nodes[fc_rise_idx].style.opacity < 0.95);

    // At +0.035s (u = 0.125 -> sin(pi/2) = +1.0 -> +3.5px)
    kui_ui::advance_test_clock(0.035);
    gates_frame(ag, ui, dl);
    let shake_pos_x = ui.bounds_of(kui_approval_gates::front_card_eid(base)).origin.x;
    assert(shake_pos_x > rest_x + 2.0);
    assert(kui_ui::drawlist_has_text(dl, "Gate rejected · dependent steps held"));

    // At +0.105s total (u = 0.375 -> sin(3pi/2) = -1.0 -> -2.5px)
    kui_ui::advance_test_clock(0.070);
    gates_frame(ag, ui, dl);
    let shake_neg_x = ui.bounds_of(kui_approval_gates::front_card_eid(base)).origin.x;
    assert(shake_neg_x < rest_x - 1.5);

    // At +0.35s total -> shake & deck_rise settled back to rest_x, toast still visible
    kui_ui::advance_test_clock(0.245);
    gates_frame(ag, ui, dl);
    let settled_x = ui.bounds_of(kui_approval_gates::front_card_eid(base)).origin.x;
    assert(abs(settled_x - rest_x) < 0.2);
    assert(kui_ui::drawlist_has_text(dl, "Gate rejected · dependent steps held"));

    // Hover over toast for 1.5s -> pauses toast expiry timer
    hover_eid(ui, kui_approval_gates::toast_eid(base));
    gates_frame(ag, ui, dl);
    kui_ui::advance_test_clock(1.50);
    gates_frame(ag, ui, dl);
    assert(kui_ui::drawlist_has_text(dl, "Gate rejected · dependent steps held"));

    // Move mouse away & advance past 2.60s active lifetime -> toast MUST expire!
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: 10.0, y: 10.0, .. }, "");
    gates_frame(ag, ui, dl);
    kui_ui::advance_test_clock(2.60);
    gates_frame(ag, ui, dl);
    assert(!kui_ui::drawlist_has_text(dl, "Gate rejected · dependent steps held"));

    // Reduced motion: zero shake, instant settle, no continuous RAF when idle
    ui.reduced_motion = true;
    var ag_rm = kui_approval_gates::new("rm-gates").with_live(false);
    let base_rm = kui_ui::eid_hash("rm-gates");
    gates_frame(ag_rm, ui, dl);
    assert(!ui.needs_redraw);
    let rm_rest_x = ui.bounds_of(kui_approval_gates::front_card_eid(base_rm)).origin.x;
    click_eid(ui, kui_approval_gates::reject_btn_eid(base_rm));
    gates_frame(ag_rm, ui, dl);
    kui_ui::advance_test_clock(0.035);
    gates_frame(ag_rm, ui, dl);
    let rm_after_x = ui.bounds_of(kui_approval_gates::front_card_eid(base_rm)).origin.x;
    assert(abs(rm_after_x - rm_rest_x) < 0.1);
}

// 8. Keyboard navigation (`Left`/`Right`, `Return`/`Space`, editor isolation) & ARIA roles
fn test_keyboard_navigation_and_aria_roles() {
    kui_ui::set_test_clock(true, 1200.0);
    defer kui_ui::set_test_clock(false);
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);
    ui.reduced_motion = true;

    var ag = kui_approval_gates::new("kb-gates");
    let base = kui_ui::eid_hash("kb-gates");
    gates_frame(ag, ui, dl);

    // Root Group ARIA role & tab_index
    let root_idx = find_node_by_eid(ui, base);
    assert(root_idx >= 0);
    assert(ui.nodes[root_idx].style.role == kgpui::Role.Group);
    assert(ui.nodes[root_idx].style.tab_index == 0);

    // Focus root & press Right -> switches from open index 0 -> 1
    ui.set_focus(base, true);
    press_key(ui, "Right");
    gates_frame(ag, ui, dl);
    assert(ag.open_cursor() == 1);
    assert(kui_ui::drawlist_has_text(dl, "Email 1,284 trial users"));
    assert(kui_ui::drawlist_has_text(dl, "2 of 2"));

    // Press Left -> switches back to open index 0
    press_key(ui, "Left");
    gates_frame(ag, ui, dl);
    assert(ag.open_cursor() == 0);
    assert(kui_ui::drawlist_has_text(dl, "Change prices in pricing.ts"));
    assert(kui_ui::drawlist_has_text(dl, "1 of 2"));

    let evs = ag.drain_events();
    assert(evs.len == 2);
    let ch0 = match evs[0] { ActiveGateChanged c => c.index == 1, _ => false };
    let ch1 = match evs[1] { ActiveGateChanged c => c.index == 0, _ => false };
    assert(ch0 && ch1);

    // While editor is focused, Left/Right MUST move caret and NOT cycle open gates!
    click_eid(ui, kui_approval_gates::edit_btn_eid(base));
    gates_frame(ag, ui, dl);
    assert(ag.is_editing() && ui.is_focused(kui_approval_gates::payload_editor_eid(base)));
    let cur_before = ag.payload_editor.cursor;
    press_key(ui, "Left");
    gates_frame(ag, ui, dl);
    assert(ag.open_cursor() == 0);
    assert(ag.payload_editor.cursor < cur_before);

    // Escape closes editor; Space on focused context button expands context
    press_key(ui, "Escape");
    gates_frame(ag, ui, dl);
    ui.set_focus(kui_approval_gates::ctx_btn_eid(base), true);
    press_key(ui, "Space");
    gates_frame(ag, ui, dl);
    assert(ag.context_open);
    assert(kui_ui::drawlist_has_text(dl, "Verified Stripe live-mode price IDs"));

    // Return on focused decided row toggles expansion
    ui.set_focus(kui_approval_gates::dec_row_eid(base, "migrate"), true);
    press_key(ui, "Return");
    gates_frame(ag, ui, dl);
    assert(ag.is_decided_expanded("migrate"));
    assert(kui_ui::drawlist_has_text(dl, "pnpm prisma migrate deploy"));
}

// 9. Loading skeleton, empty state, dark mode, EN/ZH localization, & `demo(ui)` preview slots
fn test_loading_empty_dark_zh_and_demo_slots() {
    kui_ui::set_test_clock(true, 1400.0);
    defer kui_ui::set_test_clock(false);
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);

    // Loading state
    var ag_load = kui_approval_gates::new("load-gates").with_loading(true);
    gates_frame(ag_load, ui, dl, 390.0, 760.0);
    assert(ui.needs_redraw);
    assert(dl.quads.len >= 2);
    assert_no_horizontal_overflow(ui, 390.0);

    // Empty state (EN)
    var ag_emp = kui_approval_gates::new("emp-gates").with_empty(true);
    gates_frame(ag_emp, ui, dl);
    assert(kui_ui::drawlist_has_text(dl, "No approval gates in this run"));
    assert(dl.vertices.len > 0); // ProIcon.Shield SVG rendered

    // Empty state (ZH via global UiLanguage)
    kui::set_ui_language(kui::UiLanguage.Chinese);
    gates_frame(ag_emp, ui, dl);
    assert(kui_ui::drawlist_has_text(dl, "本次运行暂无审批关卡"));

    // Full stack in Dark Mode + Chinese (`ui.chinese` and `UiLanguage.Chinese`)
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::sync_theme_to_ui(ui);
    ui.chinese = true;
    ui.reduced_motion = true;
    var ag_zh = kui_approval_gates::new("zh-gates");
    gates_frame(ag_zh, ui, dl);
    assert(kui_ui::drawlist_has_text(dl, "运行审批关卡"));
    assert(kui_ui::drawlist_has_text(dl, "上线新版定价页面"));
    assert(kui_ui::drawlist_has_text(dl, "等待你审批"));
    assert(kui_ui::drawlist_has_text(dl, "待你处理"));
    assert(kui_ui::drawlist_has_text(dl, "已决定"));
    assert(kui_ui::drawlist_has_text(dl, "修改 pricing.ts 中的套餐单价"));
    assert(kui_ui::drawlist_has_text(dl, "阻塞中"));
    assert(kui_ui::drawlist_has_text(dl, "完整上下文"));
    assert(kui_ui::drawlist_has_text(dl, "修改后批准"));
    assert(kui_ui::drawlist_has_text(dl, "拒绝"));
    assert(kui_ui::drawlist_has_text(dl, "批准"));
    assert(kui_ui::drawlist_has_text(dl, "1 / 2"));
    assert(kui_ui::drawlist_has_text(dl, "已决定记录"));

    // Reset theme/language and verify `demo(ui)` preview-slot isolation
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);
    var ui0 = kui_ui::Ui { .. };
    var ui1 = kui_ui::Ui { .. };
    var dl0 = kui_ui::DrawList { .. };
    var dl1 = kui_ui::DrawList { .. };
    kui::init(ui0);
    kui::init(ui1);
    ui0.reduced_motion = true;
    ui1.reduced_motion = true;
    ui0.preview_slot = 0;
    ui1.preview_slot = 1;

    demo_frame(ui0, dl0);
    demo_frame(ui1, dl1);
    assert(kui_ui::drawlist_has_text(dl0, "Change prices in pricing.ts"));
    assert(kui_ui::drawlist_has_text(dl1, "Change prices in pricing.ts"));

    // Mutate slot 0 -> slot 1 stays untouched
    let b0 = kui_ui::eid_hash("approval-gates");
    click_eid(ui0, kui_approval_gates::approve_btn_eid(b0));
    demo_frame(ui0, dl0);
    demo_frame(ui1, dl1);
    assert(kui_ui::drawlist_has_text(dl0, "Email 1,284 trial users"));
    assert(kui_ui::drawlist_has_text(dl1, "Change prices in pricing.ts"));
}
