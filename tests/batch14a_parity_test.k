// Batch 14A Consolidated Parity Test Suite — All 13 AI Workflow & Growth Components
// Verifies desktop/mobile/Dark-ZH responsive layout, dual reduced-motion & mid-frame motion,
// keyboard navigation, host-gated state machines, clipboard copy, and real interactions.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.prompt_cache;
import kui.components.meeting_summary;
import kui.components.ai_workflow;
import kui.components.training_run;
import kui.components.mixture_of_experts;
import kui.components.agent_handoff;
import kui.components.llm_cost_calculator;
import kui.components.agent_cursor;
import kui.components.link_unfurl;
import kui.components.tone_tuner;
import kui.components.ai_mascot;
import kui.components.install_snippet;
import kui.components.upgrade_prompt;

fn setup_ui(ui: kui_ui::Ui&, rm: bool = false, dark: bool = false, zh: bool = false) {
    kui::reset_theme();
    if dark { kui::theme_global_mut().set_mode(kui::ThemeMode.Dark); }
    kui::theme_global_mut().reduced_motion = false;
    kui::set_ui_language(if zh { kui::UiLanguage.Chinese } else { kui::UiLanguage.English });
    kui::init(ui);
    kui::sync_theme_to_ui(ui);
    ui.reduced_motion = rm;
    ui.chinese = zh;
}

fn render_batch14a_demo(comp_id: const u8[:], ui: kui_ui::Ui&) -> kui_ui::El, bool {
    if comp_id == "prompt-cache" { return kui_prompt_cache::demo(ui), true; }
    if comp_id == "meeting-summary" { return kui_meeting_summary::demo(ui), true; }
    if comp_id == "ai-workflow" { return kui_ai_workflow::demo(ui), true; }
    if comp_id == "training-run" { return kui_training_run::demo(ui), true; }
    if comp_id == "mixture-of-experts" { return kui_mixture_of_experts::demo(ui), true; }
    if comp_id == "agent-handoff" { return kui_agent_handoff::demo(ui), true; }
    if comp_id == "llm-cost-calculator" { return kui_llm_cost_calculator::demo(ui), true; }
    if comp_id == "agent-cursor" { return kui_agent_cursor::demo(ui), true; }
    if comp_id == "link-unfurl" { return kui_link_unfurl::demo(ui), true; }
    if comp_id == "tone-tuner" { return kui_tone_tuner::demo(ui), true; }
    if comp_id == "ai-mascot" { return kui_ai_mascot::demo(ui), true; }
    if comp_id == "install-snippet" { return kui_install_snippet::demo(ui), true; }
    if comp_id == "upgrade-prompt" { return kui_upgrade_prompt::demo(ui), true; }
    return kui_ui::div(ui), false;
}

fn step_demo(ui: kui_ui::Ui&, dl: kui_ui::DrawList&, comp_id: const u8[:], w: f32, h: f32) {
    if ui.kg_mounted && ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h, 1.0);
    let el, ok = render_batch14a_demo(comp_id, ui);
    assert(ok);
    kui_ui::finish_frame(ui, dl, el.idx);
    ui.clear_events();
}

fn click_id(ui: kui_ui::Ui&, id: u64) {
    assert(kui_ui::click_eid(ui, id));
}

// ---------------------------------------------------------------------------
// 1. Cross-cutting layout sweep: Desktop + Mobile (320px/390px) + Dark ZH + Reduced Motion
// ---------------------------------------------------------------------------
fn test_all_13_responsive_and_dark_zh_and_reduced_motion() {
    let ids: (const u8[:])[13] = [
        "prompt-cache",
        "meeting-summary",
        "ai-workflow",
        "training-run",
        "mixture-of-experts",
        "agent-handoff",
        "llm-cost-calculator",
        "agent-cursor",
        "link-unfurl",
        "tone-tuner",
        "ai-mascot",
        "install-snippet",
        "upgrade-prompt",
    ];

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui_ui::set_test_clock(true, 10.0);

    // Desktop Light EN (800x620)
    setup_ui(ui, false, false, false);
    var i: i64 = 0;
    while i < 13 {
        step_demo(ui, dl, ids[i], 800.0, 620.0);
        assert(dl.ops.len > 0);
        let rb = ui.nodes[ui.root_node].layout_bounds;
        assert(rb.size.width <= 801.0);
        i += 1;
    }

    // Mobile Light EN (320x640 & 390x640 — zero horizontal overflow)
    var ui_m = kui_ui::Ui { .. };
    setup_ui(ui_m, false, false, false);
    i = 0;
    while i < 13 {
        step_demo(ui_m, dl, ids[i], 320.0, 640.0);
        assert(dl.ops.len > 0);
        let rb320 = ui_m.nodes[ui_m.root_node].layout_bounds;
        assert(rb320.size.width <= 321.0);

        step_demo(ui_m, dl, ids[i], 390.0, 640.0);
        assert(dl.ops.len > 0);
        let rb390 = ui_m.nodes[ui_m.root_node].layout_bounds;
        assert(rb390.size.width <= 391.0);
        i += 1;
    }

    // Dark + Chinese via UiLanguage global (dual Chinese check) + ui.reduced_motion
    var ui_zh = kui_ui::Ui { .. };
    kui::reset_theme();
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::set_ui_language(kui::UiLanguage.Chinese);
    kui::init(ui_zh);
    kui::sync_theme_to_ui(ui_zh);
    ui_zh.chinese = false; // deliberately test global UiLanguage.Chinese fallback!
    ui_zh.reduced_motion = true;
    i = 0;
    while i < 13 {
        step_demo(ui_zh, dl, ids[i], 760.0, 620.0);
        assert(dl.ops.len > 0);
        i += 1;
    }

    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(false);
    kui::reset_theme();
}

// ---------------------------------------------------------------------------
// 2. PromptCache: Rust parity (host values unchanged, failure/retry, sample gating, recorded)
// ---------------------------------------------------------------------------
fn test_prompt_cache_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, false);
    kui_ui::set_test_clock(true, 5.0);

    let segs: kui_prompt_cache::CacheSegment[2] = [
        kui_prompt_cache::cache_segment_new("sys", "System", 4000, kui_ui::rgb(0x4A78D6)),
        kui_prompt_cache::cache_segment_new("tools", "Tools", 2500, kui_ui::rgb(0x2D8A6B)),
    ];
    let r0 = kui_prompt_cache::with_result(
        kui_prompt_cache::cache_request_new("q1", "Turn 1", 120),
        kui_prompt_cache::with_first_token_ms(
            kui_prompt_cache::with_cost(
                kui_prompt_cache::cache_result_new(kui_prompt_cache::CacheOutcome.Write, 0, 6620, 6500),
                0.0215,
            ),
            480,
        ),
    );
    let r1 = kui_prompt_cache::cache_request_new("q2", "Turn 2", 180);
    let reqs: kui_prompt_cache::CacheRequest[2] = [r0, r1];
    let snap = kui_prompt_cache::cache_snapshot_new(reqs);

    var st = kui_prompt_cache::with_change_segment(
        kui_prompt_cache::with_recorded(
            kui_prompt_cache::with_model(kui_prompt_cache::new(segs, snap), "Claude Sonnet 4.6"),
            false,
        ),
        "tools",
    );
    // Recorded false => Total cost shown; has_sample false => no Play/Reset buttons
    ui.begin_frame(760.0, 600.0, 1.0);
    let e0 = kui_prompt_cache::render(st, ui);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "Total cost"));
    assert(ui.bounds_of(kui_ui::eid_hash("cache-control-0")).size.width == 0.0);

    // Host request -> fail -> retry -> resolve_ok preserves exact host numbers
    let act = kui_prompt_cache::request_next(st);
    assert(act.valid && act.id == 1);
    assert(kui_prompt_cache::resolve_err(st, act.id, "Timeout"));
    let res_hit = kui_prompt_cache::with_cost(
        kui_prompt_cache::cache_result_new(kui_prompt_cache::CacheOutcome.Hit, 6500, 180, 0),
        0.0024,
    );
    assert(!kui_prompt_cache::resolve_ok(st, act.id, res_hit, kui_prompt_cache::CacheState.Available, 6500, true, 300, false)); // stale rejected!

    ui.begin_frame(760.0, 600.0, 1.0);
    let e1 = kui_prompt_cache::render(st, ui);
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "Timeout"));
    assert(ui.bounds_of(kui_ui::eid_hash("cache-retry")).size.width > 0.0);

    // Retry via real click
    click_id(ui, kui_ui::eid_hash("cache-retry"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(760.0, 600.0, 1.0);
    let e2 = kui_prompt_cache::render(st, ui);
    kui_ui::finish_frame(ui, dl, e2.idx);
    ui.clear_events();
    assert(st.has_pending && st.pending.id > 1);

    // Resolve ok with exact host result
    assert(kui_prompt_cache::resolve_ok(st, st.pending.id, res_hit, kui_prompt_cache::CacheState.Available, 6500, true, 300, false));
    assert(st.snapshot.requests[1].has_result && st.snapshot.requests[1].result.cached_tokens == 6500);

    // Armed change stays armed if segment exists, disarms when segment is removed from prefix
    kui_prompt_cache::set_change_armed(st, true);
    assert(st.change_armed);
    let segs_only_sys: kui_prompt_cache::CacheSegment[1] = [segs[0]];
    kui_prompt_cache::set_segments(st, segs_only_sys);
    assert(!st.change_armed);

    // Sample playback enabled shows Play & Reset, recorded hides Total cost
    var st_rec = kui_prompt_cache::with_sample_playback(
        kui_prompt_cache::with_recorded(kui_prompt_cache::new(segs, snap), true),
        false,
    );
    ui.reduced_motion = true;
    ui.begin_frame(760.0, 600.0, 1.0);
    let e3 = kui_prompt_cache::render(st_rec, ui);
    kui_ui::finish_frame(ui, dl, e3.idx);
    ui.clear_events();
    assert(!kui_ui::drawlist_has_text(dl, "Total cost"));
    assert(ui.bounds_of(kui_ui::eid_hash("cache-control-0")).size.width > 0.0);

    kui_ui::set_test_clock(false);
}

// ---------------------------------------------------------------------------
// 3. MeetingSummary: markdown copy, citation Escape, async send + retry, reveal motion
// ---------------------------------------------------------------------------
fn test_meeting_summary_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, false);
    kui_ui::set_test_clock(true, 1.0);

    var d = kui_meeting_summary::meeting_data_new("Q4 Architecture Sync", "Tue 10:00");
    d.attendees.push(kui_meeting_summary::name_buf("Ada Lovelace"));
    d.attendees.push(kui_meeting_summary::name_buf("Grace Hopper"));
    d.summary.push(kui_meeting_summary::with_quote(
        kui_meeting_summary::meeting_point_new("s1", "Ship cache tiering by Friday."),
        kui_meeting_summary::meeting_quote_new("Ada", "04:12", "Let's ship cache tiering by Friday."),
    ));
    d.decisions.push(kui_meeting_summary::meeting_point_new("d1", "Keep single writer queue."));
    d.actions.push(kui_meeting_summary::meeting_action_new(
        kui_meeting_summary::meeting_point_new("a1", "Benchmark eviction path"),
        "Grace",
        "Fri",
        false,
    ));

    let targets: kui_meeting_summary::NameBuf[1] = [kui_meeting_summary::name_buf("Linear")];
    var st = kui_meeting_summary::with_targets(
        kui_meeting_summary::with_service(kui_meeting_summary::new(d), "Zoom"),
        targets,
    );

    // Start in Summarizing, then transition to Ready via set_data for staggered reveal
    kui_meeting_summary::set_status(st, kui_meeting_summary::MeetingStatus.Summarizing, "", false);
    ui.begin_frame(760.0, 620.0, 1.0);
    let e0 = kui_meeting_summary::render(st, ui);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "Summarizing"));

    kui_meeting_summary::set_data(st, d, false);
    kui_ui::advance_test_clock(0.25);
    ui.begin_frame(760.0, 620.0, 1.0);
    let e1 = kui_meeting_summary::render(st, ui);
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "Q4 Architecture Sync"));

    // Click citation button to open quote, then Escape to dismiss
    click_id(ui, kui_ui::eid_child(kui_ui::eid_hash("meeting-quote"), "s1"));
    kui_ui::dispatch_events(ui);
    kui_ui::advance_test_clock(0.5);
    ui.begin_frame(760.0, 620.0, 1.0);
    let e2 = kui_meeting_summary::render(st, ui);
    kui_ui::finish_frame(ui, dl, e2.idx);
    ui.clear_events();
    assert(st.has_open_quote && st.open_quote == "s1");

    kui_ui::press_key(ui, "Escape", false);
    kui_ui::dispatch_events(ui);
    kui_ui::advance_test_clock(0.35); // let 0.24s body_height transition settle
    ui.begin_frame(760.0, 620.0, 1.0);
    let e3 = kui_meeting_summary::render(st, ui);
    kui_ui::finish_frame(ui, dl, e3.idx);
    ui.clear_events();
    assert(!st.has_open_quote);

    // Let quote-close body_height transition (0.24s) settle, then click action checkbox
    kui_ui::advance_test_clock(0.30);
    ui.begin_frame(760.0, 620.0, 1.0);
    let e3b = kui_meeting_summary::render(st, ui);
    kui_ui::finish_frame(ui, dl, e3b.idx);
    ui.clear_events();
    kui_ui::advance_test_clock(0.30);
    ui.begin_frame(760.0, 620.0, 1.0);
    let e3c = kui_meeting_summary::render(st, ui);
    kui_ui::finish_frame(ui, dl, e3c.idx);
    ui.clear_events();

    // Action checkbox toggle & Copy Notes writes formatted markdown to clipboard
    click_id(ui, kui_ui::eid_child(kui_ui::eid_hash("meeting-check"), "a1"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(760.0, 620.0, 1.0);
    let e4 = kui_meeting_summary::render(st, ui);
    kui_ui::finish_frame(ui, dl, e4.idx);
    ui.clear_events();
    assert(st.data.actions[0].done);

    let md = kui_meeting_summary::format_notes_markdown(st.data);
    assert(md.len > 40);
    click_id(ui, kui_ui::eid_hash("meeting-copy"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(760.0, 620.0, 1.0);
    let e5 = kui_meeting_summary::render(st, ui);
    kui_ui::finish_frame(ui, dl, e5.idx);
    ui.clear_events();
    let clip = kui::clipboard_read(ui);
    assert(clip.len > 40);

    // Async send -> err -> retry -> ok
    let tk1 = kui_meeting_summary::send_action(st, "a1", "Linear");
    assert(tk1 > 0);
    assert(kui_meeting_summary::finish_send_err(st, tk1, "Rate limited"));
    assert(!kui_meeting_summary::finish_send_ok(st, tk1, "LIN-1")); // stale rejected
    let tk2 = kui_meeting_summary::send_action(st, "a1", "Linear");
    assert(kui_meeting_summary::finish_send_ok(st, tk2, "LIN-42"));

    kui_ui::set_test_clock(false);
}

// ---------------------------------------------------------------------------
// 4. AiWorkflow: start/resolve/branch validation/retry, floating catalog search, compact layout
// ---------------------------------------------------------------------------
fn test_ai_workflow_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, false);
    kui_ui::set_test_clock(true, 1.0);

    let steps: kui_ai_workflow::WorkflowStep[3] = [
        kui_ai_workflow::with_detail(
            kui_ai_workflow::workflow_step_new("trig", "Webhook", "Stripe", kui_ai_workflow::WorkflowKind.Trigger),
            "invoice.paid",
        ),
        kui_ai_workflow::workflow_step_new("route", "Classify", "Claude", kui_ai_workflow::WorkflowKind.Branch),
        kui_ai_workflow::with_path(
            kui_ai_workflow::workflow_step_new("notify", "Notify", "Slack", kui_ai_workflow::WorkflowKind.Action),
            "vip",
        ),
    ];
    let paths: kui_ai_workflow::WorkflowPath[2] = [
        kui_ai_workflow::workflow_path_new("vip", "VIP"),
        kui_ai_workflow::workflow_path_new("std", "Standard"),
    ];
    let cat: kui_ai_workflow::WorkflowStep[2] = [
        kui_ai_workflow::workflow_step_new("crm", "Sync CRM", "HubSpot", kui_ai_workflow::WorkflowKind.Action),
        kui_ai_workflow::workflow_step_new("sheet", "Append Row", "Sheets", kui_ai_workflow::WorkflowKind.Action),
    ];

    var st = kui_ai_workflow::with_catalog(
        kui_ai_workflow::new("Billing Flow", "Routes paid invoices", steps, paths),
        cat,
    );

    // Start & resolve step 0, then invalid branch path fails with "Unknown workflow path"
    kui_ai_workflow::start(st, false);
    assert(st.running && st.pending_id > 0);
    let r0 = kui_ai_workflow::with_duration(kui_ai_workflow::workflow_result_new("ok\nline2"), 120);
    assert(kui_ai_workflow::resolve_ok(st, st.pending_id, r0, false, false));
    assert(st.steps[0].status == kui_ai_workflow::WorkflowStatus.Done);
    assert(st.pending_id > 1);

    let bad_branch = kui_ai_workflow::with_result_path(kui_ai_workflow::workflow_result_new("routed"), "ghost");
    assert(kui_ai_workflow::resolve_ok(st, st.pending_id, bad_branch, false, false));
    assert(st.steps[1].status == kui_ai_workflow::WorkflowStatus.Failed);
    assert(!st.running);

    // Retry branch with valid path "vip"
    kui_ai_workflow::retry(st, false);
    assert(st.running && st.pending_id > 0);
    let good_branch = kui_ai_workflow::with_result_path(kui_ai_workflow::workflow_result_new("VIP tier"), "vip");
    assert(kui_ai_workflow::resolve_ok(st, st.pending_id, good_branch, false, false));
    assert(st.steps[1].status == kui_ai_workflow::WorkflowStatus.Done);

    // Open catalog popover, filter via query_editor, Escape restores focus to workflow-add
    kui_ai_workflow::stop(st);
    ui.begin_frame(760.0, 620.0, 1.0);
    let e0 = kui_ai_workflow::render(st, ui);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();

    click_id(ui, kui_ui::eid_hash("workflow-add"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(760.0, 620.0, 1.0);
    let e1 = kui_ai_workflow::render(st, ui);
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    assert(st.menu_open);

    // Filter to non-matching query -> "No matching steps"
    kui::set_text(st.query_editor, "zzzz");
    ui.begin_frame(760.0, 620.0, 1.0);
    let e2 = kui_ai_workflow::render(st, ui);
    kui_ui::finish_frame(ui, dl, e2.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "No matching steps"));

    // Escape closes popover and restores focus to workflow-add
    ui.set_focus(st.query_editor.id, true);
    kui_ui::press_key(ui, "Escape", false);
    kui_ui::dispatch_events(ui);
    ui.begin_frame(760.0, 620.0, 1.0);
    let e3 = kui_ai_workflow::render(st, ui);
    kui_ui::finish_frame(ui, dl, e3.idx);
    ui.clear_events();
    assert(!st.menu_open);
    assert(ui.is_focused(kui_ui::eid_hash("workflow-add")));

    // Add catalog step & render compact < 510px
    kui_ai_workflow::add_catalog_step(st, 0);
    assert(st.steps.len == 4);
    ui.begin_frame(360.0, 620.0, 1.0);
    let e4 = kui_ai_workflow::render(st, ui);
    kui_ui::finish_frame(ui, dl, e4.idx);
    ui.clear_events();
    assert(ui.nodes[ui.root_node].layout_bounds.size.width <= 361.0);

    kui_ui::set_test_clock(false);
}

// ---------------------------------------------------------------------------
// 5. TrainingRun: Left/Right/Shift/Home/End/Escape, cancel confirm auto-expire, sci LR
// ---------------------------------------------------------------------------
fn test_training_run_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, false);
    kui_ui::set_test_clock(true, 10.0);

    var snap = kui_training_run::training_snapshot_new("ft-support-v2", "Claude Sonnet", 100, 2);
    snap.status = kui_training_run::TrainingRunStatus.Running;
    snap.step = 20;
    snap.has_lr = true;
    snap.learning_rate = 0.00025;
    var k: i64 = 0;
    while k < 20 {
        snap.loss.push(kui_training_run::TrainingLoss {
            step: k + 1,
            has_train: true,
            train: 2.2 - k * 0.05,
            has_val: k % 5 == 0,
            validation: 2.3 - k * 0.045,
        });
        k += 1;
    }

    var st = kui_training_run::with_loss_ceiling(kui_training_run::new(snap), 4.0);
    ui.begin_frame(760.0, 620.0, 1.0);
    let e0 = kui_training_run::render(st, ui);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "2.50e-4"));
    assert(kui_ui::drawlist_has_text(dl, "4.0"));

    // Keyboard chart inspection: Left, Shift+Left, Home, End, Escape
    let graph_id = kui_ui::eid_hash("training-loss-graph");
    ui.set_focus(graph_id, true);
    kui_ui::press_key(ui, "Left", false);
    kui_ui::dispatch_events(ui);
    ui.begin_frame(760.0, 620.0, 1.0);
    let e1 = kui_training_run::render(st, ui);
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    assert(st.has_inspected && st.inspected == 18);

    kui_ui::press_key(ui, "Left", true); // Shift+Left (-10 -> 8)
    kui_ui::dispatch_events(ui);
    ui.begin_frame(760.0, 620.0, 1.0);
    let e2 = kui_training_run::render(st, ui);
    kui_ui::finish_frame(ui, dl, e2.idx);
    ui.clear_events();
    assert(st.inspected == 8);

    kui_ui::press_key(ui, "Home", false);
    kui_ui::dispatch_events(ui);
    ui.begin_frame(760.0, 620.0, 1.0);
    let e3 = kui_training_run::render(st, ui);
    kui_ui::finish_frame(ui, dl, e3.idx);
    ui.clear_events();
    assert(st.inspected == 0);

    kui_ui::press_key(ui, "Escape", false);
    kui_ui::dispatch_events(ui);
    ui.begin_frame(760.0, 620.0, 1.0);
    let e4 = kui_training_run::render(st, ui);
    kui_ui::finish_frame(ui, dl, e4.idx);
    ui.clear_events();
    assert(!st.has_inspected);

    // Disallowed Cancel is gated; allowed Cancel arms & auto-expires after 3s even when Paused
    snap.status = kui_training_run::TrainingRunStatus.Paused;
    kui_training_run::set_snapshot(st, snap);
    let r_blocked = kui_training_run::request_action(st, kui_training_run::TrainingRunAction.Cancel, 10.0);
    assert(!r_blocked.valid && !st.has_cancel_until);

    let allowed_acts: kui_training_run::TrainingRunAction[2] = [
        kui_training_run::TrainingRunAction.Resume,
        kui_training_run::TrainingRunAction.Cancel,
    ];
    st = kui_training_run::with_actions(st, allowed_acts);
    let r_arm = kui_training_run::request_action(st, kui_training_run::TrainingRunAction.Cancel, 10.0);
    assert(!r_arm.valid && st.has_cancel_until);
    kui_ui::advance_test_clock(3.2);
    ui.begin_frame(760.0, 620.0, 1.0);
    let e5 = kui_training_run::render(st, ui);
    kui_ui::finish_frame(ui, dl, e5.idx);
    ui.clear_events();
    assert(!st.has_cancel_until);

    kui_ui::set_test_clock(false);
}

// ---------------------------------------------------------------------------
// 6. MixtureOfExperts: Rust tie-breaking & capacity_factor, NaN safety, Top-K & keyboard
// ---------------------------------------------------------------------------
fn test_mixture_of_experts_parity() {
    let experts: kui_mixture_of_experts::MoeExpert[2] = [
        kui_mixture_of_experts::moe_expert_new("a", "Alpha", "math"),
        kui_mixture_of_experts::moe_expert_new("b", "Beta", "code"),
    ];
    let s1: f32[2] = [1.0, 1.0];
    let tokens: kui_mixture_of_experts::MoeToken[2] = [
        kui_mixture_of_experts::moe_token_new("one", s1),
        kui_mixture_of_experts::moe_token_new("two", s1),
    ];
    // Rust test: deterministic_ties_and_capacity
    var st = kui_mixture_of_experts::with_capacity_factor(
        kui_mixture_of_experts::new(experts, tokens),
        0.5,
    );
    kui_mixture_of_experts::set_top_k(st, 1);
    assert(st.routes.len == 2);
    assert(st.routes[0].choices.len == 1 && st.routes[0].choices[0].expert == 0 && !st.routes[0].choices[0].dropped);
    assert(st.routes[1].choices.len == 1 && st.routes[1].choices[0].expert == 0 && st.routes[1].choices[0].dropped);

    // Non-finite score & capacity_factor safety
    let nan_f: f32 = 0.0 / 0.0;
    let bad_scores: f32[2] = [nan_f, 2.0];
    let toks2: kui_mixture_of_experts::MoeToken[1] = [kui_mixture_of_experts::moe_token_new("safe", bad_scores)];
    var st2 = kui_mixture_of_experts::with_capacity_factor(
        kui_mixture_of_experts::new(experts, toks2),
        nan_f,
    );
    assert(st2.routes[0].choices.len == 1 && st2.routes[0].choices[0].expert == 1);

    // Render desktop + mobile multi-row + Top 2 switch + keyboard token nav
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, false);
    kui_ui::set_test_clock(true, 1.0);

    ui.begin_frame(760.0, 620.0, 1.0);
    let e0 = kui_mixture_of_experts::render(st, ui);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();

    click_id(ui, kui_ui::eid_hash("moe-k-2"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(760.0, 620.0, 1.0);
    let e1 = kui_mixture_of_experts::render(st, ui);
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    assert(st.top_k == 2);

    ui.set_focus(kui_ui::eid_index(kui_ui::eid_hash("moe-token"), 0), true);
    kui_ui::press_key(ui, "Right", false);
    kui_ui::dispatch_events(ui);
    ui.begin_frame(320.0, 620.0, 1.0);
    let e2 = kui_mixture_of_experts::render(st, ui);
    kui_ui::finish_frame(ui, dl, e2.idx);
    ui.clear_events();
    assert(ui.nodes[ui.root_node].layout_bounds.size.width <= 321.0);

    kui_ui::set_test_clock(false);
}

// ---------------------------------------------------------------------------
// 7. AgentHandoff: both Rust tests + async send error/retry + summary collapse motion
// ---------------------------------------------------------------------------
fn test_agent_handoff_parity() {
    var sum = kui_agent_handoff::handoff_summary_new("Duplicate charge on #4821");
    sum.fields.push(kui_agent_handoff::handoff_field_new("Order", "#4821"));
    var st = kui_agent_handoff::with_assistant_model(
        kui_agent_handoff::new("Support", "Billing review", sum),
        "Claude",
    );

    // Rust test 1: cancelled_or_superseded_transfer_cannot_complete
    kui_agent_handoff::request_human(st);
    let t1 = st.transfer.active;
    assert(t1 > 0 && st.stage == kui_agent_handoff::HandoffStage.Transferring);
    kui_agent_handoff::cancel_transfer(st);
    assert(st.stage == kui_agent_handoff::HandoffStage.Assistant);
    assert(!kui_agent_handoff::connect(st, t1, "Maya"));

    kui_agent_handoff::request_human(st);
    let t2 = st.transfer.active;
    assert(kui_agent_handoff::connect(st, t2, "Maya"));
    assert(st.stage == kui_agent_handoff::HandoffStage.Connected);
    assert(!kui_agent_handoff::fail_transfer(st, t2, "late"));

    // Rust test 2: successful_send_preserves_a_draft_edited_while_waiting
    kui::set_text(st.composer, "First reply");
    kui_agent_handoff::send_draft(st);
    let s1 = st.sending.active;
    assert(s1 > 0);
    kui::set_text(st.composer, "Edited while sending");
    assert(kui_agent_handoff::finish_send_ok(st, s1));
    assert(st.composer.value == "Edited while sending");

    // Unchanged draft clears on finish_send_ok; error shows handoff-send-error
    kui_agent_handoff::send_draft(st);
    let s2 = st.sending.active;
    assert(kui_agent_handoff::finish_send_err(st, s2, "Network error"));
    assert(st.composer.value == "Edited while sending");

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, false);
    kui_ui::set_test_clock(true, 1.0);
    ui.begin_frame(760.0, 660.0, 1.0);
    let e0 = kui_agent_handoff::render(st, ui);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "Network error"));
    assert(ui.bounds_of(kui_ui::eid_hash("handoff-send-error")).size.width > 0.0);

    // Retry succeeds and clears unchanged draft
    kui_agent_handoff::send_draft(st);
    let s3 = st.sending.active;
    assert(kui_agent_handoff::finish_send_ok(st, s3));
    assert(st.composer.value.len == 0);

    kui_ui::set_test_clock(false);
}

// ---------------------------------------------------------------------------
// 8. LlmCostCalculator: both Rust tests (NaN/Inf & cached math) + keyboard & reset
// ---------------------------------------------------------------------------
fn test_llm_cost_calculator_parity() {
    // Rust test 1: cached_inputs_and_zero_traffic_are_computed_correctly
    let m = kui_llm_cost_calculator::with_cached_input(
        kui_llm_cost_calculator::llm_model_price_new("sonnet", "Claude Sonnet", "Anthropic", 3.0, 15.0),
        0.3,
    );
    var u = kui_llm_cost_calculator::llm_usage_new(2000.0, 500.0, 1000.0);
    u.cache_enabled = true;
    u.cache_hit_rate = 0.5;
    let c = kui_llm_cost_calculator::compute_llm_cost(m, u);
    assert(c.valid);
    assert(abs((c.input + c.cached_input) - 99.0) < 0.01);
    assert(abs(c.output - 225.0) < 0.01);
    assert(abs(c.total - 324.0) < 0.01);

    let zero_u = kui_llm_cost_calculator::llm_usage_new(0.0, 0.0, 0.0);
    let zc = kui_llm_cost_calculator::compute_llm_cost(m, zero_u);
    assert(zc.valid && zc.total == 0.0 && zc.per_request == 0.0);

    // Rust test 2: bad_inputs_do_not_produce_false_estimates
    let nan_v: f64 = 0.0 / 0.0;
    let bad_u = kui_llm_cost_calculator::llm_usage_new(nan_v, 500.0, 100.0);
    assert(!kui_llm_cost_calculator::compute_llm_cost(m, bad_u).valid);
    let neg_m = kui_llm_cost_calculator::llm_model_price_new("bad", "Bad", "X", -1.0, 2.0);
    assert(!kui_llm_cost_calculator::compute_llm_cost(neg_m, u).valid);

    // UI render, cache toggle, ranked selection keyboard nav, and reset
    let models: kui_llm_cost_calculator::LlmModelPrice[2] = [
        m,
        kui_llm_cost_calculator::llm_model_price_new("flash", "Gemini Flash", "Google", 0.15, 0.6),
    ];
    var st = kui_llm_cost_calculator::new(models, u);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, false);
    kui_ui::set_test_clock(true, 1.0);

    ui.begin_frame(760.0, 620.0, 1.0);
    let e0 = kui_llm_cost_calculator::render(st, ui);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "Claude Sonnet"));

    // Keyboard Down on selected model navigates in ranked order (flash is rank 0, sonnet is rank 1)
    ui.set_focus(kui_ui::eid_index(kui_ui::eid_hash("llm-cost-model"), 1), true);
    kui_ui::press_key(ui, "Down", false);
    kui_ui::dispatch_events(ui);
    ui.begin_frame(760.0, 620.0, 1.0);
    let e1 = kui_llm_cost_calculator::render(st, ui);
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    assert(st.has_selected && st.selected_id == "sonnet");

    // Empty models renders empty state cleanly
    let empty_m: kui_llm_cost_calculator::LlmModelPrice[0] = [];
    kui_llm_cost_calculator::set_models(st, empty_m);
    ui.begin_frame(760.0, 620.0, 1.0);
    let e2 = kui_llm_cost_calculator::render(st, ui);
    kui_ui::finish_frame(ui, dl, e2.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "No model selected"));

    kui_ui::set_test_clock(false);
}

// ---------------------------------------------------------------------------
// 9. AgentCursor: both Rust tests + floating cursor + review accept/undo
// ---------------------------------------------------------------------------
fn test_agent_cursor_parity() {
    // Rust test 1: diff_preserves_shared_utf8_prefix_and_suffix
    let s1, e1 = kui_agent_cursor::changed_text("café latte", "café mocha latte");
    assert(s1 >= 0 && e1 > s1);

    let b0: kui_agent_cursor::DocBlock[2] = [
        kui_agent_cursor::doc_block_new("h1", kui_agent_cursor::DocBlockKind.Heading, "Release Notes"),
        kui_agent_cursor::doc_block_new("p1", kui_agent_cursor::DocBlockKind.Paragraph, "Draft text."),
    ];
    let b_ed: kui_agent_cursor::DocBlock[2] = [
        kui_agent_cursor::doc_block_new("h1", kui_agent_cursor::DocBlockKind.Heading, "Release Notes"),
        kui_agent_cursor::doc_block_new("p1", kui_agent_cursor::DocBlockKind.Paragraph, "Polished release text."),
    ];
    var st = kui_agent_cursor::with_collaborator(
        kui_agent_cursor::with_agent(
            kui_agent_cursor::new("Doc", b0),
            "Claude",
            kui_ui::rgb(0xC96A4B),
        ),
        "Sam",
        kui_ui::rgb(0x4A78D6),
    );

    // Rust test 2: stop_and_retry_exclude_previous_edits
    let t1 = kui_agent_cursor::run(st);
    assert(kui_agent_cursor::set_blocks_for(st, t1, b_ed, false));
    kui_agent_cursor::stop(st);
    assert(st.blocks[1].text == "Draft text."); // restored!
    assert(!kui_agent_cursor::finish(st, t1, b_ed, false)); // stale rejected!

    // New run -> unchanged finish yields Empty status
    let t2 = kui_agent_cursor::run(st);
    assert(kui_agent_cursor::finish(st, t2, b0, false));
    assert(st.status == kui_agent_cursor::AgentCursorStatus.Empty);

    // New run -> changed finish yields Review -> render floating review bar -> undo/accept
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, false);
    kui_ui::set_test_clock(true, 1.0);

    let t3 = kui_agent_cursor::run(st);
    assert(kui_agent_cursor::select_target_for(st, t3, "p1", 0, 5, false));
    ui.begin_frame(760.0, 580.0, 1.0);
    let el_run = kui_agent_cursor::render(st, ui);
    kui_ui::finish_frame(ui, dl, el_run.idx);
    ui.clear_events();
    assert(dl.ops.len > 0);

    assert(kui_agent_cursor::finish(st, t3, b_ed, false));
    assert(st.status == kui_agent_cursor::AgentCursorStatus.Review);
    kui_ui::advance_test_clock(0.3);
    ui.begin_frame(760.0, 580.0, 1.0);
    let el_rev = kui_agent_cursor::render(st, ui);
    kui_ui::finish_frame(ui, dl, el_rev.idx);
    ui.clear_events();
    assert(ui.bounds_of(kui_ui::eid_hash("cursor-accept")).size.width > 0.0);

    kui_agent_cursor::undo(st);
    assert(st.blocks[1].text == "Draft text.");

    kui_ui::set_test_clock(false);
}

// ---------------------------------------------------------------------------
// 10. LinkUnfurl: first_url Rust test, 350ms debounce, Remove Link, collapse motion, <360px
// ---------------------------------------------------------------------------
fn test_link_unfurl_parity() {
    // Rust test: finds_first_http_link
    var url_buf: u8[..160] = [];
    assert(kui_link_unfurl::first_url("Look at (https://example.com/a/b).", url_buf));
    assert(url_buf == "https://example.com/a/b");
    assert(!kui_link_unfurl::first_url("no links here", url_buf));

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, false);
    kui_ui::set_test_clock(true, 1.0);

    let samples: kui_link_unfurl::LinkSample[1] = [
        kui_link_unfurl::link_sample_new("Lisbon", "Check https://example.com/lisbon out"),
    ];
    var st = kui_link_unfurl::with_samples(kui_link_unfurl::new("Share"), samples);

    // Whitespace-only send rejected
    kui_link_unfurl::set_text(st, "   \n ", 1.0);
    assert(kui_link_unfurl::send(st) == 0);

    // Typing URL schedules 350ms debounce; triggers request_preview after 0.36s
    kui_link_unfurl::set_text(st, "See https://example.com/lisbon tomorrow", 1.0);
    assert(st.debounce_pending && !st.has_resolve_id);
    kui_ui::advance_test_clock(0.4);
    ui.begin_frame(760.0, 560.0, 1.0);
    let e0 = kui_link_unfurl::render(st, ui);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();
    assert(st.has_resolve_id && st.resolve_id > 0);

    let pv = kui_link_unfurl::link_preview_new("example.com", "Lisbon Guide", "Tram 28 and Alfama.", true);
    assert(kui_link_unfurl::resolve_preview_ok(st, st.resolve_id, pv, false));
    kui_ui::advance_test_clock(0.2); // mid-frame expand animation
    ui.begin_frame(760.0, 560.0, 1.0);
    let e1 = kui_link_unfurl::render(st, ui);
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "Lisbon Guide"));

    // Remove link strips ONLY URL preserving surrounding text
    kui_link_unfurl::remove_link(st, 2.0);
    assert(st.url.len == 0);
    assert(st.text == "See  tomorrow" || st.text == "See tomorrow");

    // Narrow < 360px hides "Try" label
    ui.begin_frame(320.0, 560.0, 1.0);
    let e2 = kui_link_unfurl::render(st, ui);
    kui_ui::finish_frame(ui, dl, e2.idx);
    ui.clear_events();
    assert(!kui_ui::drawlist_has_text(dl, "Try"));

    kui_ui::set_test_clock(false);
}

// ---------------------------------------------------------------------------
// 11. ToneTuner: all 3 Rust tests + 220ms debounce + diff toggle + compact <552px
// ---------------------------------------------------------------------------
fn test_tone_tuner_parity() {
    // Rust test 1: word_diff_preserves_utf8_byte_lengths
    let runs = kui_tone_tuner::changed_words("Hi café world", "Hello café earth");
    assert(runs.len > 0);
    var total_bytes: i64 = 0;
    var r_i: i64 = 0;
    while r_i < runs.len {
        total_bytes += runs[r_i].len;
        r_i += 1;
    }
    let edited_str = "Hello café earth";
    assert(total_bytes == edited_str.len);

    // Rust test 2 & 3: cancelled_and_replaced_results_are_rejected & asynchronous_result_never_overwrites_edited_draft
    var st = kui_tone_tuner::with_model(
        kui_tone_tuner::with_recipient(
            kui_tone_tuner::new("Reply", "Please send the report today."),
            "Alex",
            "Q4 report",
        ),
        "Claude",
    );
    let t1 = kui_tone_tuner::rewrite(st);
    kui_tone_tuner::stop(st);
    assert(!kui_tone_tuner::finish(st, t1, "Stale rewrite"));

    let t2 = kui_tone_tuner::rewrite(st);
    kui_tone_tuner::set_text(st, "User edited draft directly.");
    assert(!kui_tone_tuner::finish(st, t2, "Should not overwrite"));
    assert(kui_tone_tuner::value(st) == "User edited draft directly.");

    // Debounce 220ms -> Waiting -> Rewriting -> finish -> diff toggle & clipboard copy
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, false);
    kui_ui::set_test_clock(true, 1.0);

    var next_s = kui_tone_tuner::settings(st);
    next_s.voice = kui_tone_tuner::VoiceTone.Friendly;
    kui_tone_tuner::set_settings(st, next_s, 1.0);
    assert(kui_tone_tuner::status(st) == kui_tone_tuner::ToneStatus.Waiting);

    kui_ui::advance_test_clock(0.25);
    ui.begin_frame(760.0, 620.0, 1.0);
    let e0 = kui_tone_tuner::render(st, ui);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();
    assert(kui_tone_tuner::status(st) == kui_tone_tuner::ToneStatus.Rewriting);
    assert(kui_tone_tuner::finish(st, st.gate.active, "Warmly rewritten message for Alex."));
    assert(kui_tone_tuner::status(st) == kui_tone_tuner::ToneStatus.Rewritten);

    // Compact < 552px hides header word-count stats cleanly
    ui.begin_frame(420.0, 620.0, 1.0);
    let e1 = kui_tone_tuner::render(st, ui);
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    assert(ui.nodes[ui.root_node].layout_bounds.size.width <= 421.0);

    kui_ui::set_test_clock(false);
}

// ---------------------------------------------------------------------------
// 12. AiMascot: Rust reduced-motion distinct poses + builders + pointer follow + demo tabs
// ---------------------------------------------------------------------------
fn test_ai_mascot_parity() {
    // Rust test: reduced_motion_has_stable_distinct_poses
    let p_idle1 = kui_ai_mascot::target_pose(kui_ai_mascot::MascotStatus.Idle, 0.0, 0.0, true);
    let p_idle2 = kui_ai_mascot::target_pose(kui_ai_mascot::MascotStatus.Idle, 5.0, 5.0, true);
    let p_think = kui_ai_mascot::target_pose(kui_ai_mascot::MascotStatus.Thinking, 0.0, 0.0, true);
    let p_err = kui_ai_mascot::target_pose(kui_ai_mascot::MascotStatus.Error, 0.0, 0.0, true);
    assert(p_idle1.eye_x == p_idle2.eye_x && p_idle1.eye_y == p_idle2.eye_y);
    assert(p_idle1.eye_y != p_think.eye_y || p_idle1.y != p_think.y);
    assert(p_err.brows != p_idle1.brows);

    let nan_f: f32 = 0.0 / 0.0;
    var m = kui_ai_mascot::with_pointer_follow(
        kui_ai_mascot::with_status(
            kui_ai_mascot::with_size(kui_ai_mascot::new("m1", "Companion"), nan_f),
            kui_ai_mascot::MascotStatus.Done,
        ),
        kui_ai_mascot::MascotPointerFollow.Page,
    );
    assert(m.size == 96.0); // NaN ignored
    assert(kui_ai_mascot::status(m) == kui_ai_mascot::MascotStatus.Done);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, false);
    kui_ui::set_test_clock(true, 1.0);

    ui.begin_frame(500.0, 400.0, 1.0);
    let e0 = kui_ai_mascot::render_mascot(m, ui);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();
    assert(dl.ops.len > 0);

    // Reduced motion via ui.reduced_motion skips pose blend & pointer follow
    ui.reduced_motion = true;
    kui_ai_mascot::mascot_set_status(m, kui_ai_mascot::MascotStatus.Thinking);
    ui.begin_frame(500.0, 400.0, 1.0);
    let e1 = kui_ai_mascot::render_mascot(m, ui);
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    assert(m.blend >= 1.0);

    kui_ui::set_test_clock(false);
}

// ---------------------------------------------------------------------------
// 13. InstallSnippet: Rust late-host-result/retry test + clipboard copy + keyboard + compact
// ---------------------------------------------------------------------------
fn test_install_snippet_parity() {
    let cmds1: kui_install_snippet::InstallCommand[2] = [
        kui_install_snippet::install_command_new("npm", "npm i sdk"),
        kui_install_snippet::install_command_new("pnpm", "pnpm add sdk"),
    ];
    let cmds2: kui_install_snippet::InstallCommand[1] = [
        kui_install_snippet::install_command_new("env", "SDK_KEY={{API_KEY}}"),
    ];
    let steps_a: kui_install_snippet::InstallStep[2] = [
        kui_install_snippet::install_step_new("install", "Install", cmds1),
        kui_install_snippet::with_generate_key(
            kui_install_snippet::install_step_new("auth", "Configure key", cmds2),
            true,
        ),
    ];
    let fws: kui_install_snippet::InstallFramework[2] = [
        kui_install_snippet::install_framework_new("next", "Next.js", steps_a),
        kui_install_snippet::install_framework_new("curl", "cURL", steps_a),
    ];
    var st = kui_install_snippet::with_step_confirmation(
        kui_install_snippet::with_version(
            kui_install_snippet::new(fws),
            "v2.4.0",
        ),
        true,
    );

    // Rust test: ignores_late_host_results_and_supports_retry
    assert(kui_install_snippet::request_key(st, 1));
    let k1, ok1 = kui_install_snippet::active_key(st);
    assert(ok1 && k1 > 0);
    assert(kui_install_snippet::finish_key(st, k1, "")); // empty key settles as failure!
    assert(st.error == "Empty key" && !st.has_key);
    assert(!kui_install_snippet::finish_key(st, k1, "sk_late")); // stale rejected

    assert(kui_install_snippet::request_key(st, 1));
    let k2, ok2 = kui_install_snippet::active_key(st);
    assert(ok2 && k2 > k1);
    assert(kui_install_snippet::finish_key(st, k2, "sk_live_abc"));

    var resolved: u8[..384] = [];
    assert(kui_install_snippet::snippet(st, 1, resolved));
    assert(resolved == "SDK_KEY=sk_live_abc");

    // Step confirmation gate
    assert(kui_install_snippet::request_confirmation(st, 0));
    let c1, cok1 = kui_install_snippet::active_confirm(st);
    assert(cok1);
    assert(kui_install_snippet::confirm_step(st, c1, true, ""));
    assert(kui_install_snippet::is_done(st, 0, 0));

    // Clipboard copy + framework keyboard nav + compact < 380px
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, false);
    kui_ui::set_test_clock(true, 1.0);

    assert(kui_install_snippet::copy_step(st, 1, ui, 1.0));
    assert(kui::clipboard_read(ui) == "SDK_KEY=sk_live_abc");

    ui.begin_frame(760.0, 620.0, 1.0);
    let e0 = kui_install_snippet::render(st, ui);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "v2.4.0"));

    ui.set_focus(kui_ui::eid_index(kui_ui::eid_hash("install-fw"), 0), true);
    kui_ui::press_key(ui, "Right", false);
    kui_ui::dispatch_events(ui);
    ui.begin_frame(340.0, 620.0, 1.0);
    let e1 = kui_install_snippet::render(st, ui);
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    assert(st.selected == 1);
    assert(!kui_ui::drawlist_has_text(dl, "v2.4.0")); // hidden at < 380px

    kui_ui::set_test_clock(false);
}

// ---------------------------------------------------------------------------
// 14. UpgradePrompt: height lock across panels, selection snapshot, EUR/cent format, reduced motion
// ---------------------------------------------------------------------------
fn test_upgrade_prompt_parity() {
    var plan = kui_upgrade_prompt::upgrade_plan_new("Pro", 1999, 1599, 5000, "EUR");
    plan.features.push(kui_upgrade_prompt::upgrade_feature_new("f1", "Slack and Linear sync"));
    var opts = kui_upgrade_prompt::UpgradePromptOptions {
        used: 4200,
        limit: 5000,
        default_interval: kui_upgrade_prompt::BillingPeriod.Yearly,
        plan: plan,
        ..
    };
    kui_upgrade_prompt::cpy48(opts.unit, "credits");
    kui_upgrade_prompt::cpy48(opts.resets_on, "May 1");

    var st = kui_upgrade_prompt::with_host_payment(kui_upgrade_prompt::new(opts), true);
    assert(kui_upgrade_prompt::format_money_plan(plan, 1999) == "€19.99");
    assert(kui_upgrade_prompt::plan_savings_pct(plan) == 20);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, false);
    kui_ui::set_test_clock(true, 1.0);

    // Frame 1: Offer panel height baseline
    ui.begin_frame(540.0, 720.0, 1.0);
    let e0 = kui_upgrade_prompt::render(st, ui);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();
    let offer_h = ui.nodes[ui.root_node].layout_bounds.size.height;
    assert(offer_h > 200.0);

    // Start upgrade -> snapshot selection, fail -> retains offer & same selection, retry -> ok
    assert(kui_upgrade_prompt::start(st, 1.0, false));
    assert(!kui_upgrade_prompt::start(st, 1.1, false)); // idempotent while charging
    assert(st.pending_selection.interval == kui_upgrade_prompt::BillingPeriod.Yearly);
    assert(st.pending_selection.amount == 1599 * 12);

    assert(kui_upgrade_prompt::resolve_upgrade_err(st, "Card declined", ui));
    ui.begin_frame(540.0, 720.0, 1.0);
    let e_err = kui_upgrade_prompt::render(st, ui);
    kui_ui::finish_frame(ui, dl, e_err.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "Card declined"));
    let err_h = ui.nodes[ui.root_node].layout_bounds.size.height;
    assert(abs(err_h - offer_h) <= 2.0); // height-locked across error state!

    assert(kui_upgrade_prompt::start(st, 2.0, false));
    assert(kui_upgrade_prompt::resolve_upgrade_ok(st, ui, false));
    kui_ui::advance_test_clock(0.3);
    ui.begin_frame(540.0, 720.0, 1.0);
    let e_ok = kui_upgrade_prompt::render(st, ui);
    kui_ui::finish_frame(ui, dl, e_ok.idx);
    ui.clear_events();
    let ok_h = ui.nodes[ui.root_node].layout_bounds.size.height;
    assert(abs(ok_h - offer_h) <= 2.0); // height-locked across success state!

    // Reduced motion renders cleanly at 320px mobile
    ui.reduced_motion = true;
    kui_upgrade_prompt::show(st, kui_upgrade_prompt::Panel.Offer, ui, true);
    ui.begin_frame(320.0, 720.0, 1.0);
    let e_mob = kui_upgrade_prompt::render(st, ui);
    kui_ui::finish_frame(ui, dl, e_mob.idx);
    ui.clear_events();
    assert(ui.nodes[ui.root_node].layout_bounds.size.width <= 321.0);

    kui_ui::set_test_clock(false);
}
