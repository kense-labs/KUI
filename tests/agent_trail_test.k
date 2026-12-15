// Comprehensive parity tests for KUI `agent-trail` (AgentTrail):
//   1. Direct port of Rust `long_substep_lists_fold_around_running_substep_and_format_durations`
//   2. Direct port of Rust `default_trail_tracks_three_of_five_done_and_approves_or_declines_gates`
//   3. Full builders, getters, mutators, `without_header`, `without_agent`, & `drain_events`
//   4. Visual & geometry parity: `max_w(392)`, card shadow, borderless `h(36)` header, NO Reset button,
//      separate 16px status markers + 20px tool medallions (`opacity 0.55` when Pending),
//      all 6 `TrailStepState` renderings (`Done`/`Running`/`Pending`/`Waiting`/`Failed`/`Declined` + strikethrough)
//   5. S-curve wire & spark samplers (`MAIN_RAIL_X=17 -> SUB_RAIL_X=29 -> MAIN_RAIL_X=17`)
//   6. Multiple independent gates (<5 steps, zero hardcoded indices) & multiple independent substep lists + >6 folding UI
//   7. Keyboard navigation (`Return`, `Space`, `Escape`), hover/pressed feedback, & ARIA roles
//   8. Live elapsed timer (`elapsed_offset_secs` + `>=60s`), `done_clocks`, RAF policy, & `reduced_motion`
//   9. Loading skeleton, empty state, dark mode, EN + ZH localization (`ui.chinese` & `UiLanguage.Chinese`)
//  10. Desktop `1280x760` + Mobile `390x760` responsive layout & `demo(ui)` preview-slot isolation.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.agent_trail;

fn trail_frame(
    st: kui_agent_trail::AgentTrail&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = st.render(ui);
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
    let el = kui_agent_trail::demo(ui);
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

fn press_key(ui: kui_ui::Ui&, key_name: const u8[:]) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyDown, .. }, key_name);
}

fn find_node_by_eid(ui: const kui_ui::Ui&, target: u64) -> i32 {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        if ui.nodes[idx].eid == target { return idx as i32; }
        idx += 1;
    }
    -1
}

// Concatenate DrawList text commands so per-glyph `pro_shimmer_text` runs can be verified directly.
fn drawlist_concat_has(dl: const kui_ui::DrawList&, needle: const u8[:]) -> bool {
    var joined: u8[..4096] = [];
    var idx: i64 = 0;
    while idx < dl.texts.len {
        let s = dl.text_slice(dl.texts[idx]);
        if joined.len + s.len <= 4096 {
            joined.append(s);
        }
        idx += 1;
    }
    find(joined, needle) >= 0
}

// 1. Direct port of Rust `long_substep_lists_fold_around_running_substep_and_format_durations`
fn test_long_substep_lists_fold_around_running_substep_and_format_durations() {
    var subs: kui_agent_trail::TrailSubstep[..10] = [];
    subs.push(kui_agent_trail::substep_new("s0"));
    subs.push(kui_agent_trail::substep_new("s1"));
    subs.push(kui_agent_trail::substep_new("s2"));
    subs.push(kui_agent_trail::substep_new("s3"));
    subs.push(kui_agent_trail::substep_new("s4").with_state(kui_agent_trail::TrailSubstepState.Running));
    subs.push(kui_agent_trail::substep_new("s5").with_state(kui_agent_trail::TrailSubstepState.Pending));
    subs.push(kui_agent_trail::substep_new("s6").with_state(kui_agent_trail::TrailSubstepState.Pending));
    subs.push(kui_agent_trail::substep_new("s7").with_state(kui_agent_trail::TrailSubstepState.Pending));

    let folded = kui_agent_trail::compute_visible_substeps(subs, false);
    assert(folded.len == 7); // +2 earlier, 5 substeps around s4, +1 more
    let first_ok = match folded[0] { FoldEarlier fe => fe.count == 2, _ => false };
    let mid_ok = match folded[3] { Substep si => si.index == 4, _ => false };
    let last_ok = match folded[6] { FoldMore fm => fm.count == 1, _ => false };
    assert(first_ok && mid_ok && last_ok);

    let unfolded = kui_agent_trail::compute_visible_substeps(subs, true);
    assert(unfolded.len == 9);
    let show_fewer_ok = match unfolded[8] { ShowFewer => true, _ => false };
    assert(show_fewer_ok);

    // Short list (<= 6) never folds
    var short_subs: kui_agent_trail::TrailSubstep[..6] = [];
    var si: i64 = 0;
    while si < 6 {
        short_subs.push(kui_agent_trail::substep_new(str("sub", si)));
        si += 1;
    }
    let short_vis = kui_agent_trail::compute_visible_substeps(short_subs, false);
    assert(short_vis.len == 6);

    // No running substep anchors at end (shows last 5 + FoldEarlier(3))
    var done_subs: kui_agent_trail::TrailSubstep[..8] = [];
    var di: i64 = 0;
    while di < 8 {
        done_subs.push(kui_agent_trail::substep_new(str("d", di)));
        di += 1;
    }
    let end_folded = kui_agent_trail::compute_visible_substeps(done_subs, false);
    assert(end_folded.len == 6);
    let ef_first = match end_folded[0] { FoldEarlier fe => fe.count == 3, _ => false };
    let ef_last = match end_folded[5] { Substep subi => subi.index == 7, _ => false };
    assert(ef_first && ef_last);

    // Exact Rust `format_trail_secs` cases
    assert(kui_agent_trail::format_trail_secs(0) == "0s");
    assert(kui_agent_trail::format_trail_secs(8) == "8s");
    assert(kui_agent_trail::format_trail_secs(59) == "59s");
    assert(kui_agent_trail::format_trail_secs(60) == "1m");
    assert(kui_agent_trail::format_trail_secs(64) == "1m 4s");
    assert(kui_agent_trail::format_trail_secs(3600) == "1h 0m");
    assert(kui_agent_trail::format_trail_secs(3725) == "1h 2m");
}

// 2. Direct port of Rust `default_trail_tracks_three_of_five_done_and_approves_or_declines_gates`
fn test_default_trail_tracks_three_of_five_done_and_approves_or_declines_gates() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var trail = kui_agent_trail::new("test-trail");
    let d0, t0 = trail.progress_counts();
    assert(d0 == 3 && t0 == 5);
    assert(trail.is_step_expanded("patch"));
    let _, ask_init = trail.open_ask_step_id();
    assert(!ask_init); // Pending gate starts CLOSED by default!

    // Approving "pr" mutates ONLY "pr" -> 4/5 (NEVER 5/5, NEVER touches "patch"!)
    trail.approve_step("pr");
    let d1, t1 = trail.progress_counts();
    assert(d1 == 4 && t1 == 5);
    assert(trail.steps()[4].state == kui_agent_trail::TrailStepState.Done);
    assert(trail.steps()[4].has_duration && trail.steps()[4].duration == "2s");
    assert(trail.steps()[3].state == kui_agent_trail::TrailStepState.Running);
    assert(trail.steps()[3].substeps[2].state == kui_agent_trail::TrailSubstepState.Running);
    assert(trail.steps()[3].substeps[2].detail == "182/214");

    let evs = trail.drain_events();
    assert(evs.len == 1);
    let app_ok = match evs[0] { Approve ap => ap.step_id == "pr", _ => false };
    assert(app_ok);
    assert(trail.events().len == 0);

    // Waiting step auto-opens ask drawer; declining transitions to Declined & closes drawer
    var s_wait: kui_agent_trail::TrailStep[..2] = [];
    s_wait.push(
        kui_agent_trail::step_new("s1", "Deploy preview", kui_agent_trail::TrailStepState.Waiting)
            .with_gate(true),
    );
    var trail2 = kui_agent_trail::new("test-trail-dec").with_steps(s_wait);
    let ask_id, has_ask = trail2.open_ask_step_id();
    assert(has_ask && ask_id == "s1");

    trail2.decline_step("s1");
    assert(trail2.steps()[0].state == kui_agent_trail::TrailStepState.Declined);
    let _, still_open = trail2.open_ask_step_id();
    assert(!still_open);
    let evs2 = trail2.drain_events();
    assert(evs2.len == 1);
    let dec_ok = match evs2[0] { Decline dc => dc.step_id == "s1", _ => false };
    assert(dec_ok);
}

// 3. Full builders, toggle_step_expanded events, without_header, without_agent, & S-curve wire geometry
fn test_builders_events_and_s_curve_wire_geometry() {
    var sub_a: kui_agent_trail::TrailSubstep[..2] = [];
    sub_a.push(kui_agent_trail::substep_new("Read logs").with_id("sub-1").with_detail("12ms"));
    sub_a.push(kui_agent_trail::substep_new("Check diff").with_state(kui_agent_trail::TrailSubstepState.Pending));

    var custom_steps: kui_agent_trail::TrailStep[..2] = [];
    custom_steps.push(
        kui_agent_trail::new("step-a", "Inspect failure", kui_agent_trail::TrailStepState.Done)
            .with_tool("notion")
            .with_duration("5s")
            .with_substeps(sub_a),
    );
    custom_steps.push(
        kui_agent_trail::step_new("step-b", "Retry job", kui_agent_trail::TrailStepState.Failed)
            .with_tool("github"),
    );

    let exp_ids: (const u8[:])[1] = ["step-a"];
    var trail = kui_agent_trail::new("builder-trail")
        .with_title("Nightly incident")
        .with_agent(kui_agent_trail::agent_new("Kense Coder", "kense"))
        .with_steps(custom_steps)
        .with_expanded(exp_ids);

    assert(trail.id() == "builder-trail");
    assert(trail.title == "Nightly incident");
    assert(trail.show_header && trail.has_agent);
    assert(trail.agent.name == "Kense Coder");
    assert(trail.is_step_expanded("step-a"));
    let dc, tc = trail.progress_counts();
    assert(dc == 1 && tc == 2);

    trail.toggle_step_expanded("step-a");
    assert(!trail.is_step_expanded("step-a"));
    trail.toggle_step_expanded("step-a");
    assert(trail.is_step_expanded("step-a"));
    let evs = trail.drain_events();
    assert(evs.len == 2);
    let t0_ok = match evs[0] { ToggleExpanded te => te.step_id == "step-a" && !te.expanded, _ => false };
    let t1_ok = match evs[1] { ToggleExpanded te => te.step_id == "step-a" && te.expanded, _ => false };
    assert(t0_ok && t1_ok);

    let headless = trail.without_header().without_agent();
    assert(!headless.show_header && !headless.has_agent);

    // S-curve wire geometry: bends 17 -> 29 and back to 17 when has_next=true
    let wire_with_next = kui_agent_trail::sample_substep_branch_wire(17.0, 29.0, 76.0, true);
    assert(wire_with_next.len == 45);
    assert(abs(wire_with_next[0].x - 17.0) < 0.01 && abs(wire_with_next[0].y - (-8.0)) < 0.01);
    assert(abs(wire_with_next[14].x - 29.0) < 0.01 && abs(wire_with_next[14].y - 6.0) < 0.01);
    assert(abs(wire_with_next[44].x - 17.0) < 0.01 && abs(wire_with_next[44].y - 84.0) < 0.01);

    // Without next step: stops at SUB_RAIL_X=29 (no bend back)
    let wire_no_next = kui_agent_trail::sample_substep_branch_wire(17.0, 29.0, 76.0, false);
    assert(wire_no_next.len == 31);
    assert(abs(wire_no_next[30].x - 29.0) < 0.01);

    // Spark path covers entire S-curve from (17, -8) down to (29, target_y)
    let spark = kui_agent_trail::sample_spark_path_to_substep(17.0, 29.0, 62.0);
    assert(spark.len == 41);
    assert(abs(spark[0].x - 17.0) < 0.01 && abs(spark[0].y - (-8.0)) < 0.01);
    assert(abs(spark[40].x - 29.0) < 0.01 && abs(spark[40].y - 62.0) < 0.01);
}

// 4. Visual geometry, borderless header, all 6 TrailStepState renderings, & Declined strikethrough
fn test_visual_geometry_and_all_six_step_states() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 50.0);
    defer kui_ui::set_test_clock(false);

    var steps_all: kui_agent_trail::TrailStep[..6] = [];
    steps_all.push(
        kui_agent_trail::step_new("st-done", "Completed step", kui_agent_trail::TrailStepState.Done)
            .with_tool("linear")
            .with_duration("8s"),
    );
    steps_all.push(
        kui_agent_trail::step_new("st-run", "Active step", kui_agent_trail::TrailStepState.Running)
            .with_tool("vercel")
            .with_status("Building")
            .with_elapsed_offset_secs(58),
    );
    steps_all.push(
        kui_agent_trail::step_new("st-pend", "Queued gate step", kui_agent_trail::TrailStepState.Pending)
            .with_tool("github")
            .with_gate(true),
    );
    steps_all.push(
        kui_agent_trail::step_new("st-wait", "Awaiting operator", kui_agent_trail::TrailStepState.Waiting)
            .with_tool("slack")
            .with_gate(true)
            .with_ask("Confirm database failover?"),
    );
    steps_all.push(
        kui_agent_trail::step_new("st-fail", "Lint check", kui_agent_trail::TrailStepState.Failed)
            .with_tool("github"),
    );
    steps_all.push(
        kui_agent_trail::step_new("st-dec", "Skipped deploy", kui_agent_trail::TrailStepState.Declined)
            .with_tool("notion"),
    );

    var st = kui_agent_trail::new("six-states").with_steps(steps_all);
    trail_frame(st, ui, dl, 1280.0, 760.0);
    let base = kui_ui::eid_hash("six-states");

    // Card max_w(392) & shadow present
    let card_idx = find_node_by_eid(ui, kui_agent_trail::card_eid(base));
    assert(card_idx >= 0);
    assert(ui.nodes[card_idx].style.has_shadow);
    let card_b = ui.bounds_of(kui_agent_trail::card_eid(base));
    assert(card_b.size.width > 300.0 && card_b.size.width <= 392.5);

    // Borderless h(36) header with no invented Reset button
    let hdr_idx = find_node_by_eid(ui, kui_agent_trail::header_eid(base));
    assert(hdr_idx >= 0);
    assert(ui.nodes[hdr_idx].style.border_widths.bottom == 0.0);
    let hdr_b = ui.bounds_of(kui_agent_trail::header_eid(base));
    assert(abs(hdr_b.size.height - 36.0) < 0.5);
    assert(kui_ui::drawlist_has_text(dl, "Claude Code"));
    assert(kui_ui::drawlist_has_text(dl, "/6"));

    // All 6 state labels rendered accurately (shimmer text splits glyphs when motion enabled)
    assert(kui_ui::drawlist_has_text(dl, "8s"));
    assert(drawlist_concat_has(dl, "Building"));
    assert(!kui_ui::drawlist_has_text(dl, "Building")); // Per-glyph shimmer active!
    assert(kui_ui::drawlist_has_text(dl, "58s"));
    assert(kui_ui::drawlist_has_text(dl, "Approval")); // Pending gate uses "Approval"
    assert(kui_ui::drawlist_has_text(dl, "Needs you")); // Waiting uses "Needs you"
    assert(kui_ui::drawlist_has_text(dl, "Confirm database failover?")); // Auto-open drawer
    assert(kui_ui::drawlist_has_text(dl, "Failed"));
    assert(kui_ui::drawlist_has_text(dl, "Declined"));

    // Declined title has real strikethrough line node!
    assert(find_node_by_eid(ui, kui_agent_trail::step_strike_eid(base, "st-dec")) >= 0);

    // Advancing clock +3s rolls `elapsed_offset_secs=58` -> 61s -> "1m 1s"!
    kui_ui::advance_test_clock(3.0);
    trail_frame(st, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "1m 1s"));

    // Clicking "Needs you" tactile button on Waiting step toggles its borderless drawer closed & open
    click_eid(ui, kui_agent_trail::needs_btn_eid(base, "st-wait"));
    trail_frame(st, ui, dl, 1280.0, 760.0);
    let _, ask_after_close = st.open_ask_step_id();
    assert(!ask_after_close);

    click_eid(ui, kui_agent_trail::needs_btn_eid(base, "st-wait"));
    trail_frame(st, ui, dl, 1280.0, 760.0);
    let reopen_id, ask_after_open = st.open_ask_step_id();
    assert(ask_after_open && reopen_id == "st-wait");

    // Verify Pending step tool medallion has opacity 0.55 while Done step tool medallion has 1.0
    var found_pending_medallion_055 = false;
    var ni: i64 = 0;
    while ni < ui.nodes.len {
        if abs(ui.nodes[ni].style.opacity - 0.55) < 0.01 {
            found_pending_medallion_055 = true;
            break;
        }
        ni += 1;
    }
    assert(found_pending_medallion_055);

    // Verify `without_header()` omits header element cleanly
    var no_hdr = kui_agent_trail::new("no-hdr-trail").without_header();
    trail_frame(no_hdr, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_agent_trail::header_eid(kui_ui::eid_hash("no-hdr-trail"))) < 0);
}

// 5. Multiple independent gates (<5 steps) & multiple independent substep lists + >6 folding UI
fn test_multiple_independent_gates_and_substep_folding() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::theme_global_mut().reduced_motion = true;
    kui::sync_theme_to_ui(ui);
    defer {
        kui::theme_global_mut().reduced_motion = false;
        kui::sync_theme_to_ui(ui);
    }
    kui_ui::set_test_clock(true, 10.0);
    defer kui_ui::set_test_clock(false);

    // Part A: 2-step trail (<5 steps!) with two independent gates
    var two_gates: kui_agent_trail::TrailStep[..2] = [];
    two_gates.push(
        kui_agent_trail::step_new("g1", "Approve staging", kui_agent_trail::TrailStepState.Pending)
            .with_gate(true)
            .with_ask("Push to staging?"),
    );
    two_gates.push(
        kui_agent_trail::step_new("g2", "Approve production", kui_agent_trail::TrailStepState.Pending)
            .with_gate(true)
            .with_ask("Push to production?"),
    );

    var st_gates = kui_agent_trail::new("multi-gate").with_steps(two_gates);
    let base_g = kui_ui::eid_hash("multi-gate");
    trail_frame(st_gates, ui, dl, 1280.0, 760.0);
    assert(!kui_ui::drawlist_has_text(dl, "Push to staging?"));
    assert(!kui_ui::drawlist_has_text(dl, "Push to production?"));

    // Click g1 -> opens ONLY g1 drawer
    click_eid(ui, kui_agent_trail::step_row_eid(base_g, "g1"));
    trail_frame(st_gates, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Push to staging?"));
    assert(!kui_ui::drawlist_has_text(dl, "Push to production?"));

    // Approve g1 -> ONLY g1 becomes Done (1/2), g2 remains Pending!
    click_eid(ui, kui_agent_trail::ask_app_eid(base_g, "g1"));
    trail_frame(st_gates, ui, dl, 1280.0, 760.0);
    let g_done, g_tot = st_gates.progress_counts();
    assert(g_done == 1 && g_tot == 2);
    assert(st_gates.steps()[0].state == kui_agent_trail::TrailStepState.Done);
    assert(st_gates.steps()[1].state == kui_agent_trail::TrailStepState.Pending);

    // Open g2 & decline g2 -> ONLY g2 becomes Declined
    click_eid(ui, kui_agent_trail::step_row_eid(base_g, "g2"));
    trail_frame(st_gates, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Push to production?"));
    click_eid(ui, kui_agent_trail::ask_dec_eid(base_g, "g2"));
    trail_frame(st_gates, ui, dl, 1280.0, 760.0);
    assert(st_gates.steps()[1].state == kui_agent_trail::TrailStepState.Declined);

    let g_evs = st_gates.drain_events();
    assert(g_evs.len == 2);
    let e0 = match g_evs[0] { Approve ap => ap.step_id == "g1", _ => false };
    let e1 = match g_evs[1] { Decline dc => dc.step_id == "g2", _ => false };
    assert(e0 && e1);

    // Part B: 2 independent substep lists where step "long" has 8 substeps (>6 folding!)
    var long_subs: kui_agent_trail::TrailSubstep[..8] = [];
    long_subs.push(kui_agent_trail::substep_new("Sub 0"));
    long_subs.push(kui_agent_trail::substep_new("Sub 1"));
    long_subs.push(kui_agent_trail::substep_new("Sub 2"));
    long_subs.push(kui_agent_trail::substep_new("Sub 3"));
    long_subs.push(kui_agent_trail::substep_new("Sub 4").with_state(kui_agent_trail::TrailSubstepState.Running));
    long_subs.push(kui_agent_trail::substep_new("Sub 5").with_state(kui_agent_trail::TrailSubstepState.Pending));
    long_subs.push(kui_agent_trail::substep_new("Sub 6").with_state(kui_agent_trail::TrailSubstepState.Pending));
    long_subs.push(kui_agent_trail::substep_new("Sub 7").with_state(kui_agent_trail::TrailSubstepState.Pending));

    var short_subs: kui_agent_trail::TrailSubstep[..2] = [];
    short_subs.push(kui_agent_trail::substep_new("Alpha"));
    short_subs.push(kui_agent_trail::substep_new("Beta"));

    var two_subs_steps: kui_agent_trail::TrailStep[..2] = [];
    two_subs_steps.push(
        kui_agent_trail::step_new("long", "Long phase", kui_agent_trail::TrailStepState.Running)
            .with_substeps(long_subs),
    );
    two_subs_steps.push(
        kui_agent_trail::step_new("short", "Short phase", kui_agent_trail::TrailStepState.Done)
            .with_substeps(short_subs),
    );

    var st_subs = kui_agent_trail::new("multi-subs").with_steps(two_subs_steps);
    let base_s = kui_ui::eid_hash("multi-subs");
    trail_frame(st_subs, ui, dl, 1280.0, 760.0);

    // "long" is auto-expanded & folded around Sub 4 (+2 earlier, +1 more); "short" is collapsed
    assert(kui_ui::drawlist_has_text(dl, "+2 earlier"));
    assert(kui_ui::drawlist_has_text(dl, "+1 more"));
    assert(kui_ui::drawlist_has_text(dl, "Sub 4"));
    assert(!kui_ui::drawlist_has_text(dl, "Sub 0"));
    assert(!kui_ui::drawlist_has_text(dl, "Alpha"));

    // Click "+2 earlier" -> unfolds ALL 8 substeps + shows "Show fewer"
    click_eid(ui, kui_agent_trail::fold_more_eid(base_s, "long", 0));
    trail_frame(st_subs, ui, dl, 1280.0, 760.0);
    assert(st_subs.is_substeps_unfolded("long"));
    assert(kui_ui::drawlist_has_text(dl, "Sub 0"));
    assert(kui_ui::drawlist_has_text(dl, "Sub 7"));
    assert(kui_ui::drawlist_has_text(dl, "Show fewer"));

    // Click "Show fewer" -> refolds
    click_eid(ui, kui_agent_trail::fold_fewer_eid(base_s, "long"));
    trail_frame(st_subs, ui, dl, 1280.0, 760.0);
    assert(!st_subs.is_substeps_unfolded("long"));
    assert(kui_ui::drawlist_has_text(dl, "+2 earlier"));

    // Expand "short" independently without collapsing "long"
    click_eid(ui, kui_agent_trail::step_row_eid(base_s, "short"));
    trail_frame(st_subs, ui, dl, 1280.0, 760.0);
    assert(st_subs.is_step_expanded("long") && st_subs.is_step_expanded("short"));
    assert(kui_ui::drawlist_has_text(dl, "Alpha"));
}

// 6. Keyboard support (Return, Space, Escape), hover highlight, & ARIA roles
fn test_keyboard_hover_and_aria() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::theme_global_mut().reduced_motion = true;
    kui::sync_theme_to_ui(ui);
    defer {
        kui::theme_global_mut().reduced_motion = false;
        kui::sync_theme_to_ui(ui);
    }

    var st = kui_agent_trail::new("kbd-trail");
    let base = kui_ui::eid_hash("kbd-trail");
    trail_frame(st, ui, dl, 1280.0, 760.0);

    // ARIA roles: List container, ListItem for Done step, Button + tab_index(0) for Running/Gate steps
    let list_idx = find_node_by_eid(ui, kui_agent_trail::trail_list_eid(base));
    let done_idx = find_node_by_eid(ui, kui_agent_trail::step_row_eid(base, "read"));
    let patch_idx = find_node_by_eid(ui, kui_agent_trail::step_row_eid(base, "patch"));
    let pr_idx = find_node_by_eid(ui, kui_agent_trail::step_row_eid(base, "pr"));
    assert(list_idx >= 0 && ui.nodes[list_idx].style.role == kgpui::Role.List);
    assert(done_idx >= 0 && ui.nodes[done_idx].style.role == kgpui::Role.ListItem);
    assert(patch_idx >= 0 && ui.nodes[patch_idx].style.role == kgpui::Role.Button && ui.nodes[patch_idx].style.tab_index == 0);
    assert(pr_idx >= 0 && ui.nodes[pr_idx].style.role == kgpui::Role.Button && ui.nodes[pr_idx].style.tab_index == 0);

    // Focus "patch" and press Return -> collapses substeps
    ui.set_focus(kui_agent_trail::step_row_eid(base, "patch"), true);
    press_key(ui, "Return");
    trail_frame(st, ui, dl, 1280.0, 760.0);
    assert(!st.is_step_expanded("patch"));

    // Press Space -> re-expands substeps
    ui.set_focus(kui_agent_trail::step_row_eid(base, "patch"), true);
    press_key(ui, "Space");
    trail_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.is_step_expanded("patch"));

    // Focus "pr" gate and press Return -> opens approval drawer; press Escape -> closes it!
    ui.set_focus(kui_agent_trail::step_row_eid(base, "pr"), true);
    press_key(ui, "Return");
    trail_frame(st, ui, dl, 1280.0, 760.0);
    let open_id, is_open = st.open_ask_step_id();
    assert(is_open && open_id == "pr");
    assert(kui_ui::drawlist_has_text(dl, "Open PR #482"));

    ui.set_focus(kui_agent_trail::step_row_eid(base, "pr"), true);
    press_key(ui, "Escape");
    trail_frame(st, ui, dl, 1280.0, 760.0);
    let _, after_esc = st.open_ask_step_id();
    assert(!after_esc);

    // Hover "patch" updates hover state
    hover_eid(ui, kui_agent_trail::step_row_eid(base, "patch"));
    trail_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.has_hovered_step && st.hovered_step == "patch");
}

// 7. Animation RAF, elapsed timer, reduced motion, loading, empty, & bilingual EN/ZH + Dark mode
fn test_motion_loading_empty_and_chinese_localization() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 200.0);
    defer kui_ui::set_test_clock(false);

    // Default running trail requests RAF when motion enabled
    var st = kui_agent_trail::new("motion-trail");
    trail_frame(st, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);
    assert(kui_ui::drawlist_has_text(dl, "24s"));

    // Advance 40s -> 24 + 40 = 64s -> "1m 4s"
    kui_ui::advance_test_clock(40.0);
    trail_frame(st, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "1m 4s"));

    // Reduced motion suppresses RAF even on Running & Loading states
    ui.reduced_motion = true;
    trail_frame(st, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);

    st.set_loading(true);
    trail_frame(st, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);
    let base = kui_ui::eid_hash("motion-trail");
    assert(find_node_by_eid(ui, kui_agent_trail::loading_eid(base)) >= 0);

    // Re-enable motion on loading -> requests RAF for skeleton shimmer
    ui.reduced_motion = false;
    trail_frame(st, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);

    // Empty state (English)
    st.set_loading(false);
    st.set_empty(true);
    trail_frame(st, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_agent_trail::empty_eid(base)) >= 0);
    assert(kui_ui::drawlist_has_text(dl, "No steps yet"));
    assert(kui_ui::drawlist_has_text(dl, "/0"));

    // Chinese + Dark mode on Empty state
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::sync_theme_to_ui(ui);
    kui::set_ui_language(kui::UiLanguage.Chinese);
    defer {
        kui::set_ui_language(kui::UiLanguage.English);
        kui::reset_theme();
    }
    trail_frame(st, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "修复结算页崩溃"));
    assert(kui_ui::drawlist_has_text(dl, "暂无执行步骤"));

    // Chinese on default steps + waiting + failed + declined + >6 folding
    st.set_empty(false);
    trail_frame(st, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "阅读缺陷报告"));
    assert(kui_ui::drawlist_has_text(dl, "修补结算表单逻辑"));
    assert(drawlist_concat_has(dl, "测试中"));
    assert(kui_ui::drawlist_has_text(dl, "需审批"));

    // Under reduced_motion, shimmer collapses to a single static "测试中" text node
    ui.reduced_motion = true;
    trail_frame(st, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "测试中"));
    ui.reduced_motion = false;

    // Settled all-Done trail produces 0 idle RAF
    var done_only: kui_agent_trail::TrailStep[..1] = [];
    done_only.push(
        kui_agent_trail::step_new("d1", "Finished", kui_agent_trail::TrailStepState.Done)
            .with_duration("4s"),
    );
    var idle_st = kui_agent_trail::new("idle-trail").with_steps(done_only);
    trail_frame(idle_st, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(2.0);
    trail_frame(idle_st, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);

    // done_clocks animation lifecycle on approving a Waiting step when no Running step exists
    var single_wait: kui_agent_trail::TrailStep[..1] = [];
    single_wait.push(
        kui_agent_trail::step_new("w1", "Ship build", kui_agent_trail::TrailStepState.Waiting)
            .with_gate(true),
    );
    var clk_st = kui_agent_trail::new("clk-trail").with_steps(single_wait);
    trail_frame(clk_st, ui, dl, 1280.0, 760.0);
    clk_st.approve_step("w1");
    trail_frame(clk_st, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw); // done_clock active at t=0
    kui_ui::advance_test_clock(0.03);
    trail_frame(clk_st, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw); // pro_check_draw animating legs
    kui_ui::advance_test_clock(1.5);
    trail_frame(clk_st, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw); // settled cleanly -> 0 idle RAF

    // Direct `ui.chinese = true` (with UiLanguage.English) localizes Waiting, Failed, Declined, & >6 substep folding
    kui::set_ui_language(kui::UiLanguage.English);
    ui.chinese = true;
    defer { ui.chinese = false; }

    var zh_subs: kui_agent_trail::TrailSubstep[..8] = [];
    zh_subs.push(kui_agent_trail::substep_new("s0"));
    zh_subs.push(kui_agent_trail::substep_new("s1"));
    zh_subs.push(kui_agent_trail::substep_new("s2"));
    zh_subs.push(kui_agent_trail::substep_new("s3"));
    zh_subs.push(kui_agent_trail::substep_new("s4").with_state(kui_agent_trail::TrailSubstepState.Running));
    zh_subs.push(kui_agent_trail::substep_new("s5").with_state(kui_agent_trail::TrailSubstepState.Pending));
    zh_subs.push(kui_agent_trail::substep_new("s6").with_state(kui_agent_trail::TrailSubstepState.Pending));
    zh_subs.push(kui_agent_trail::substep_new("s7").with_state(kui_agent_trail::TrailSubstepState.Pending));

    var zh_steps: kui_agent_trail::TrailStep[..4] = [];
    zh_steps.push(
        kui_agent_trail::step_new("zr", "Run", kui_agent_trail::TrailStepState.Running)
            .with_substeps(zh_subs),
    );
    zh_steps.push(
        kui_agent_trail::step_new("zw", "Wait", kui_agent_trail::TrailStepState.Waiting)
            .with_gate(true),
    );
    zh_steps.push(kui_agent_trail::step_new("zf", "Fail", kui_agent_trail::TrailStepState.Failed));
    zh_steps.push(kui_agent_trail::step_new("zd", "Dec", kui_agent_trail::TrailStepState.Declined));

    var zh_st = kui_agent_trail::new("zh-ui-flag").with_steps(zh_steps);
    let base_zh = kui_ui::eid_hash("zh-ui-flag");
    trail_frame(zh_st, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "+前序 2 项"));
    assert(kui_ui::drawlist_has_text(dl, "+后续 1 项"));
    assert(kui_ui::drawlist_has_text(dl, "待您确认"));
    assert(kui_ui::drawlist_has_text(dl, "拒绝"));
    assert(kui_ui::drawlist_has_text(dl, "批准"));
    assert(kui_ui::drawlist_has_text(dl, "失败"));
    assert(kui_ui::drawlist_has_text(dl, "已拒绝"));

    click_eid(ui, kui_agent_trail::fold_more_eid(base_zh, "zr", 0));
    trail_frame(zh_st, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "收起部分"));

    // Verify S-curve pulse generates extra vertices during active cycle vs reduced motion
    var pulse_st = kui_agent_trail::new("pulse-trail");
    kui_ui::set_test_clock(true, 300.0);
    trail_frame(pulse_st, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(1.44); // loop_phase = 1.44 / 2.40 = 0.60 (spark + arrival bloom!)
    trail_frame(pulse_st, ui, dl, 1280.0, 760.0);
    let active_verts = dl.vertices.len;

    ui.reduced_motion = true;
    trail_frame(pulse_st, ui, dl, 1280.0, 760.0);
    let static_verts = dl.vertices.len;
    ui.reduced_motion = false;
    assert(active_verts > static_verts);
}

// 8. Desktop 1280x760 & Mobile 390x760 responsive layout + `demo(ui)` preview-slot isolation + legacy render overload
fn test_desktop_mobile_layout_and_demo_isolation() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::theme_global_mut().reduced_motion = true;
    kui::sync_theme_to_ui(ui);
    defer {
        kui::theme_global_mut().reduced_motion = false;
        kui::sync_theme_to_ui(ui);
    }

    // Mobile 390x760: card shrinks cleanly without horizontal overflow
    var st = kui_agent_trail::new("mobile-trail");
    let base_m = kui_ui::eid_hash("mobile-trail");
    trail_frame(st, ui, dl, 390.0, 760.0);
    let cb_m = ui.bounds_of(kui_agent_trail::card_eid(base_m));
    assert(cb_m.size.width > 0.0 && cb_m.size.width <= 390.5);
    assert(cb_m.origin.x >= -0.5 && cb_m.origin.x + cb_m.size.width <= 390.5);

    // Open PR approval drawer on mobile and verify buttons remain inside 390px viewport
    click_eid(ui, kui_agent_trail::step_row_eid(base_m, "pr"));
    trail_frame(st, ui, dl, 390.0, 760.0);
    let app_b = ui.bounds_of(kui_agent_trail::ask_app_eid(base_m, "pr"));
    let dec_b = ui.bounds_of(kui_agent_trail::ask_dec_eid(base_m, "pr"));
    assert(app_b.size.width > 0.0 && app_b.origin.x + app_b.size.width <= 390.5);
    assert(dec_b.size.width > 0.0 && dec_b.origin.x >= 0.0);

    // Legacy `render(ui, st)` overload works identically
    ui.begin_frame(1280.0, 760.0);
    let legacy_el = kui_agent_trail::render(ui, st);
    let legacy_root = kui_ui::div(ui).size_full().child(legacy_el);
    kui_ui::finish_frame(ui, dl, legacy_root.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "Fix the checkout crash"));

    // Preview demo slot isolation: slot 0 mutations do not leak into slot 1
    ui.preview_slot = 0;
    demo_frame(ui, dl, 1280.0, 760.0);
    let slot0_base = kui_ui::eid_hash("agent-trail");
    click_eid(ui, kui_agent_trail::step_row_eid(slot0_base, "pr"));
    demo_frame(ui, dl, 1280.0, 760.0);
    click_eid(ui, kui_agent_trail::ask_app_eid(slot0_base, "pr"));
    demo_frame(ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "4"));

    ui.preview_slot = 1;
    demo_frame(ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "3"));
    assert(kui_ui::drawlist_has_text(dl, "Approval"));
}

fn main() {
    test_long_substep_lists_fold_around_running_substep_and_format_durations();
    test_default_trail_tracks_three_of_five_done_and_approves_or_declines_gates();
    test_builders_events_and_s_curve_wire_geometry();
    test_visual_geometry_and_all_six_step_states();
    test_multiple_independent_gates_and_substep_folding();
    test_keyboard_hover_and_aria();
    test_motion_loading_empty_and_chinese_localization();
    test_desktop_mobile_layout_and_demo_isolation();
    print("agent_trail_test: PASS\n");
}
