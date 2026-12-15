// Comprehensive unit, layout, motion, responsive, and interaction parity tests for KUI Pro `agent-tree`:
//   1. Port of Rust test 1: `rollup_cost_accumulates_own_and_descendant_spend_accurately`
//      (7 nodes, $0.89 root / $0.32 researcher / $0.27 coder + NaN/neg cost guard + elapsed + avatar seeds)
//   2. Port of Rust test 2: `folding_branches_and_resolving_gates_mutate_tree_cleanly`
//      (toggle_branch, sorted CollapsedChanged events, resolve_agent Approve/Reject/Retry/Dismiss, drain_events)
//   3. Full builder & state API (with_title, with_root, with_default_collapsed, add_step_spend, loading, empty)
//   4. Arbitrary custom topologies: 2-col wide, 4-col auto-stacked, deep 4-level nesting + arbitrary node resolution
//   5. Complete Failed UI flow: header "N failed" chip/popover, click-outside close, modal red callout + Retry/Dismiss
//   6. Responsive Desktop (1280x760) & Narrow Mobile (390x760) layout + zero overflow + real measured connectors
//   7. Live ticking elapsed timer for Running vs static non-Running, reduced motion RAF gating & 3600s-safe toast expiry
//   8. Interactive fold/unfold, folded summary line, modal blank-click non-dismiss, keyboard (Return/Space/Escape/Arrows) & ARIA
//   9. Loading skeleton, Empty state (GitBranch / "No agent run active"), Dark mode, ZH (ui.chinese + UiLanguage) & demo(ui) isolation.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.agent_tree;

fn tree_frame(
    t: kui_agent_tree::AgentTree&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = t.render(ui);
    let root = kui_ui::div(ui).size_full().flex_col().child(el);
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
    let el = kui_agent_tree::demo(ui);
    let root = kui_ui::div(ui).size_full().flex_col().child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn find_node_idx(ui: const kui_ui::Ui&, eid: u64) -> i64 {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        if ui.nodes[idx].eid == eid { return idx; }
        idx += 1;
    }
    -1
}

fn has_node_eid(ui: const kui_ui::Ui&, eid: u64) -> bool {
    find_node_idx(ui, eid) >= 0
}

fn click_point(ui: kui_ui::Ui&, x: f32, y: f32) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x, y: y, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: x, y: y, button: 1, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: x, y: y, button: 1, .. }, "");
}

fn click_eid(ui: kui_ui::Ui&, eid: u64) {
    let b = ui.bounds_of(eid);
    assert(b.size.width > 0.5 && b.size.height > 0.5);
    click_point(ui, b.origin.x + b.size.width * 0.5, b.origin.y + b.size.height * 0.5);
}

fn hover_eid(ui: kui_ui::Ui&, eid: u64) {
    let b = ui.bounds_of(eid);
    assert(b.size.width > 0.5 && b.size.height > 0.5);
    ui.push_event_key(kui_ui::UiEvent {
        kind: kui_ui::UiEventKind.MouseMove,
        x: b.origin.x + b.size.width * 0.5,
        y: b.origin.y + b.size.height * 0.5,
        ..
    }, "");
}

fn press_key(ui: kui_ui::Ui&, name: const u8[:]) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyDown, .. }, name);
}

// 1. Direct port of Rust `rollup_cost_accumulates_own_and_descendant_spend_accurately`
fn test_rollup_cost_accumulates_own_and_descendant_spend_accurately() {
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);

    let root = kui_agent_tree::default_tree_root();
    assert(kui_agent_tree::count_tree_all(root) == 7);
    // 0.14 + (0.12 + 0.09 + 0.11) + 0.16 + (0.19 + 0.08) = 0.89
    assert(abs(kui_agent_tree::rollup_cost(root) - 0.89) < 0.000001);
    assert(abs(kui_agent_tree::rollup_cost_of(root, "researcher") - 0.32) < 0.000001);
    assert(abs(kui_agent_tree::rollup_cost_of(root, "writer") - 0.16) < 0.000001);
    assert(abs(kui_agent_tree::rollup_cost_of(root, "coder") - 0.27) < 0.000001);

    // Defensive cost sanitization (NaN / negative -> 0.0)
    let zero_f64: f64 = 0.0;
    let nan_f64: f64 = zero_f64 / zero_f64;
    let guard_node = kui_agent_tree::tree_agent_new("g", "Guard", "Check NaN", kui_agent_tree::TreeStatus.Done)
        .with_usage(nan_f64, -5);
    assert(guard_node.cost == 0.0 && guard_node.elapsed_secs == 0);
    let neg_node = kui_agent_tree::tree_agent_new("n", "Neg", "Check neg", kui_agent_tree::TreeStatus.Done)
        .with_usage(-0.5, 42);
    assert(neg_node.cost == 0.0 && neg_node.elapsed_secs == 42);

    // Elapsed formatting (h mm, m ss, s)
    assert(kui_agent_tree::format_elapsed(3665) == "1h 01m");
    assert(kui_agent_tree::format_elapsed(105) == "1m 45s");
    assert(kui_agent_tree::format_elapsed(64) == "1m 04s");
    assert(kui_agent_tree::format_elapsed(48) == "48s");

    // Avatar seed inference parity with Rust `tree_avatar_seed`
    assert(kui_agent_tree::tree_avatar_seed("Opus 5.5") == "claude");
    assert(kui_agent_tree::tree_avatar_seed("Sonnet 5.5") == "claude");
    assert(kui_agent_tree::tree_avatar_seed("Haiku 4.5") == "claude");
    assert(kui_agent_tree::tree_avatar_seed("Gemini 3.8 Pro") == "gemini");
    assert(kui_agent_tree::tree_avatar_seed("DeepSeek R1") == "deepseek");
    assert(kui_agent_tree::tree_avatar_seed("Mistral Large") == "mistral");
    assert(kui_agent_tree::tree_avatar_seed("Qwen 2.5") == "qwen");
    assert(kui_agent_tree::tree_avatar_seed("Llama 4") == "llama");
    assert(kui_agent_tree::tree_avatar_seed("Grok 3") == "grok");
    assert(kui_agent_tree::tree_avatar_seed("GPT-6 Sol") == "gpt");
    assert(kui_agent_tree::tree_avatar_seed("", "Researcher", "researcher") == "claude");
    assert(kui_agent_tree::tree_avatar_seed("", "Analyst", "analyst") == "gemini");
    assert(kui_agent_tree::tree_avatar_seed("", "Coder", "coder") == "gpt");
}

// 2. Direct port of Rust `folding_branches_and_resolving_gates_mutate_tree_cleanly`
fn test_folding_branches_and_resolving_gates_mutate_tree_cleanly() {
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var tree = kui_agent_tree::new("tree-test");
    assert(!tree.is_branch_collapsed("researcher"));
    tree.toggle_branch("researcher");
    assert(tree.is_branch_collapsed("researcher"));
    tree.toggle_branch("coder");
    assert(tree.is_branch_collapsed("coder"));
    tree.toggle_branch("researcher");
    assert(!tree.is_branch_collapsed("researcher"));

    let before = tree.total_cost();
    assert(abs(before - 0.89) < 0.000001);
    tree.resolve_agent("writer", kui_agent_tree::TreeResolveAction.Approve);
    assert(tree.total_cost() > before);
    assert(abs(tree.total_cost() - 0.95) < 0.000001);

    let wi = tree.find_agent("writer");
    assert(wi >= 0);
    assert(tree.nodes[wi].status == kui_agent_tree::TreeStatus.Running);
    assert(!tree.nodes[wi].has_ask);
    assert(tree.toast_msg == "Approved Writer");

    // Verify drain_events yields sorted CollapsedChanged + Resolved and drains the queue
    let evs = tree.drain_events();
    assert(evs.len == 4);
    match evs[1] {
        CollapsedChanged ev => {
            assert(ev.collapsed.len == 2);
            // Lexicographical sort: "coder" before "researcher"
            assert(ev.collapsed[0] == "coder");
            assert(ev.collapsed[1] == "researcher");
        },
        _ => { assert(false); },
    }
    match evs[3] {
        Resolved ev => {
            assert(ev.agent_id == "writer");
            assert(ev.action == kui_agent_tree::TreeResolveAction.Approve);
        },
        _ => { assert(false); },
    }
    assert(tree.drain_events().len == 0);
}

// 3. Full builder API + `add_step_spend` cadence (scraper +0.07, coder spawn x2, coder +0.08)
fn test_builders_and_step_spend_cadence() {
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);

    let init_collapsed: (const u8[:])[1] = ["coder"];
    var tree = kui_agent_tree::new("tree-builders")
        .with_title("Release Train")
        .with_default_collapsed(init_collapsed)
        .with_loading(false)
        .with_empty(false);

    assert(tree.title_buf == "Release Train");
    assert(tree.is_branch_collapsed("coder"));
    assert(!tree.is_loading());
    assert(!tree.is_empty());
    assert(tree.node_count() == 7);

    // Tick 1 (odd): scraper += 0.07 ($0.89 -> $0.96)
    tree.add_step_spend();
    assert(tree.node_count() == 7);
    assert(abs(tree.total_cost() - 0.96) < 0.000001);

    // Tick 2 (even): coder spawns "sub-test-2" ($0.09 -> $1.05, 8 nodes)
    tree.add_step_spend();
    assert(tree.node_count() == 8);
    assert(tree.find_agent("sub-test-2") >= 0);
    assert(abs(tree.total_cost() - 1.05) < 0.000001);

    // Tick 3 (odd): scraper += 0.07 ($1.12)
    tree.add_step_spend();
    assert(abs(tree.total_cost() - 1.12) < 0.000001);

    // Tick 4 (even): coder spawns "sub-test-4" ($0.09 -> $1.21, 9 nodes; coder now has 3 children)
    tree.add_step_spend();
    assert(tree.node_count() == 9);
    assert(tree.find_agent("sub-test-4") >= 0);
    assert(abs(tree.total_cost() - 1.21) < 0.000001);

    // Tick 5 (odd): scraper += 0.07 ($1.28)
    tree.add_step_spend();
    // Tick 6 (even): coder already has 3 children -> adds $0.08 to coder instead of spawning ($1.36, still 9 nodes)
    tree.add_step_spend();
    assert(tree.node_count() == 9);
    assert(abs(tree.total_cost() - 1.36) < 0.000001);

    // Runtime loading / empty toggles
    tree.set_loading(true);
    assert(tree.is_loading());
    tree.set_loading(false);
    assert(!tree.is_loading());
    tree.set_empty(true);
    assert(tree.is_empty());
    tree.set_empty(false);
    assert(!tree.is_empty());
}

// 4. Arbitrary custom topologies: 2-col wide, 4-col auto-stacked, deep 4-level nesting + arbitrary node resolution
fn test_arbitrary_custom_topologies_and_deep_nesting() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;
    kui_ui::set_test_clock(true, 50.0);
    defer kui_ui::set_test_clock(false);

    // 4a. 2-column custom tree on desktop -> wide horizontal layout
    let tools_2: (const u8[:])[2] = ["GitHub", "Linear"];
    let b_left = kui_agent_tree::tree_agent_new("alpha", "Alpha", "Build API", kui_agent_tree::TreeStatus.Running)
        .with_model("Sonnet 5.5")
        .with_tools(tools_2)
        .with_usage(0.20, 30);
    let b_right = kui_agent_tree::tree_agent_new("beta", "Beta", "Await approval", kui_agent_tree::TreeStatus.Waiting)
        .with_model("GPT-6 Sol")
        .with_usage(0.15, 22)
        .with_ask("Ship database index migration?");
    let root_2 = kui_agent_tree::tree_agent_new("boss", "Boss", "Coordinate release", kui_agent_tree::TreeStatus.Running)
        .with_model("Opus 5.5")
        .with_usage(0.10, 45)
        .with_child(b_left)
        .with_child(b_right);

    var t2 = kui_agent_tree::new("tree-2col").with_title("2-Col Run").with_root(root_2);
    let base2 = kui_ui::eid_hash("tree-2col");
    tree_frame(t2, ui, dl, 1280.0, 760.0);
    tree_frame(t2, ui, dl, 1280.0, 760.0);

    let ba = ui.bounds_of(kui_agent_tree::node_card_eid(base2, "alpha"));
    let bb = ui.bounds_of(kui_agent_tree::node_card_eid(base2, "beta"));
    assert(ba.size.width == 220.0 && bb.size.width == 220.0);
    assert(abs(ba.origin.y - bb.origin.y) < 1.0); // side-by-side horizontally
    assert(bb.origin.x > ba.origin.x + 220.0);
    assert(kui_ui::drawlist_has_text(dl, "2-Col Run"));
    assert(dl.vertices.len > 0); // real measured connectors painted!

    // Approve arbitrary custom node "beta" (NOT hardcoded Writer!) -> adds $0.06 and dynamic toast "Approved Beta"
    click_eid(ui, kui_agent_tree::node_card_eid(base2, "beta"));
    tree_frame(t2, ui, dl, 1280.0, 760.0);
    assert(t2.selected_agent_id() == "beta");
    assert(kui_ui::drawlist_has_text(dl, "Ship database index migration?"));

    click_eid(ui, kui_agent_tree::tmodal_app_eid(base2));
    tree_frame(t2, ui, dl, 1280.0, 760.0);
    assert(abs(t2.total_cost() - 0.51) < 0.000001); // 0.10 + 0.20 + (0.15 + 0.06) = 0.51
    assert(kui_ui::drawlist_has_text(dl, "Approved Beta"));
    assert(!kui_ui::drawlist_has_text(dl, "Approved Writer"));

    // 4b. 4-column custom tree on wide desktop -> MUST stack vertically because root children > 3!
    let c0 = kui_agent_tree::tree_agent_new("c0", "Worker 0", "Task 0", kui_agent_tree::TreeStatus.Running);
    let c1 = kui_agent_tree::tree_agent_new("c1", "Worker 1", "Task 1", kui_agent_tree::TreeStatus.Queued);
    let c2 = kui_agent_tree::tree_agent_new("c2", "Worker 2", "Task 2", kui_agent_tree::TreeStatus.Done);
    let c3 = kui_agent_tree::tree_agent_new("c3", "Worker 3", "Task 3", kui_agent_tree::TreeStatus.Stopped);
    let kids4: kui_agent_tree::TreeAgent[4] = [c0, c1, c2, c3];
    let root_4 = kui_agent_tree::tree_agent_new("hub", "Hub", "Fan out 4 workers", kui_agent_tree::TreeStatus.Running)
        .with_children(kids4);

    var t4 = kui_agent_tree::new("tree-4col").with_root(root_4);
    let base4 = kui_ui::eid_hash("tree-4col");
    tree_frame(t4, ui, dl, 1280.0, 760.0);
    tree_frame(t4, ui, dl, 1280.0, 760.0);

    let b0 = ui.bounds_of(kui_agent_tree::node_card_eid(base4, "c0"));
    let b1 = ui.bounds_of(kui_agent_tree::node_card_eid(base4, "c1"));
    let b3 = ui.bounds_of(kui_agent_tree::node_card_eid(base4, "c3"));
    // Stacked full-width cards (NOT 220px horizontal columns)
    assert(b0.size.width > 600.0);
    assert(b1.origin.y > b0.origin.y + b0.size.height);
    assert(b3.origin.y > b1.origin.y);
    assert(abs(b0.origin.x - b3.origin.x) < 1.0);

    // 4c. Deep 4-level nesting (Root -> L1 -> L2 -> L3) with folding at L2 & deeply nested approval
    let l3 = kui_agent_tree::tree_agent_new("l3", "Leaf Gate", "Final approval check", kui_agent_tree::TreeStatus.Waiting)
        .with_usage(0.05, 10)
        .with_ask("Approve deep leaf?");
    let l2 = kui_agent_tree::tree_agent_new("l2", "Mid Runner", "Invoke leaf", kui_agent_tree::TreeStatus.Running)
        .with_usage(0.07, 20)
        .with_child(l3);
    let l1 = kui_agent_tree::tree_agent_new("l1", "Branch Lead", "Supervise mid", kui_agent_tree::TreeStatus.Running)
        .with_usage(0.08, 30)
        .with_child(l2);
    let root_deep = kui_agent_tree::tree_agent_new("r0", "Deep Root", "Orchestrate deep tree", kui_agent_tree::TreeStatus.Running)
        .with_usage(0.10, 40)
        .with_child(l1);

    var td = kui_agent_tree::new("tree-deep").with_root(root_deep);
    let based = kui_ui::eid_hash("tree-deep");
    assert(abs(td.total_cost() - 0.30) < 0.000001);
    tree_frame(td, ui, dl, 1280.0, 760.0);
    tree_frame(td, ui, dl, 1280.0, 760.0);
    assert(has_node_eid(ui, kui_agent_tree::node_card_eid(based, "l3")));

    // Fold L2 -> L3 hides and L2 summary line appears with "1 folded · 1 needs you"
    click_eid(ui, kui_agent_tree::node_fold_btn_eid(based, "l2"));
    tree_frame(td, ui, dl, 1280.0, 760.0);
    assert(td.is_branch_collapsed("l2"));
    assert(!has_node_eid(ui, kui_agent_tree::node_card_eid(based, "l3")));
    assert(kui_ui::drawlist_has_text(dl, "1 folded · 1 needs you"));

    // Unfold via folded summary line -> L3 reappears
    click_eid(ui, kui_agent_tree::node_folded_line_eid(based, "l2"));
    tree_frame(td, ui, dl, 1280.0, 760.0);
    assert(!td.is_branch_collapsed("l2"));
    assert(has_node_eid(ui, kui_agent_tree::node_card_eid(based, "l3")));
}

// 5. Complete Failed UI flow: header "N failed" chip/popover, click-outside close, modal error callout + Retry/Dismiss
fn test_failed_ui_popover_modal_retry_and_dismiss() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;
    kui_ui::set_test_clock(true, 10.0);
    defer kui_ui::set_test_clock(false);

    let f1 = kui_agent_tree::tree_agent_new("sync-fail", "Stripe Sync", "Sync annual prices", kui_agent_tree::TreeStatus.Failed)
        .with_model("Sonnet 5.5")
        .with_usage(0.10, 25)
        .with_error("Stripe API 429 rate limit exceeded");
    let f2 = kui_agent_tree::tree_agent_new("dns-fail", "DNS Updater", "Publish CNAME", kui_agent_tree::TreeStatus.Failed)
        .with_model("Haiku 4.5")
        .with_usage(0.05, 14)
        .with_error("Cloudflare zone token expired");
    let root = kui_agent_tree::tree_agent_new("orch", "Launch Orch", "Deploy billing", kui_agent_tree::TreeStatus.Running)
        .with_model("Opus 5.5")
        .with_usage(0.15, 60)
        .with_child(f1)
        .with_child(f2);

    var tree = kui_agent_tree::new("tree-fail").with_root(root);
    let base = kui_ui::eid_hash("tree-fail");
    tree_frame(tree, ui, dl, 1280.0, 760.0);

    // Header shows "2 failed" chip
    assert(has_node_eid(ui, kui_agent_tree::hdr_fail_btn_eid(base)));
    assert(kui_ui::drawlist_has_text(dl, "2 failed"));

    // Click "2 failed" chip -> popover lists both errors
    click_eid(ui, kui_agent_tree::hdr_fail_btn_eid(base));
    tree_frame(tree, ui, dl, 1280.0, 760.0);
    assert(has_node_eid(ui, kui_agent_tree::hdr_pop_eid(base)));
    assert(kui_ui::drawlist_has_text(dl, "Stripe API 429 rate limit exceeded"));
    assert(kui_ui::drawlist_has_text(dl, "Cloudflare zone token expired"));

    // Click outside popover (on empty top-left corner of root) -> popover closes!
    click_point(ui, 24.0, 24.0);
    tree_frame(tree, ui, dl, 1280.0, 760.0);
    assert(tree.header_pop == kui_agent_tree::HeaderFilterPopover.None);
    assert(!has_node_eid(ui, kui_agent_tree::hdr_pop_eid(base)));

    // Re-open popover and click Dismiss on "dns-fail"
    click_eid(ui, kui_agent_tree::hdr_fail_btn_eid(base));
    tree_frame(tree, ui, dl, 1280.0, 760.0);
    click_eid(ui, kui_agent_tree::hpop_dis_eid(base, "dns-fail"));
    tree_frame(tree, ui, dl, 1280.0, 760.0);

    let d_idx = tree.find_agent("dns-fail");
    assert(d_idx >= 0 && tree.nodes[d_idx].status == kui_agent_tree::TreeStatus.Stopped);
    assert(!tree.nodes[d_idx].has_error);
    assert(kui_ui::drawlist_has_text(dl, "Dismissed DNS Updater"));
    assert(kui_ui::drawlist_has_text(dl, "1 failed"));

    // Open "sync-fail" modal -> shows red error callout + Dismiss/Retry; blank click does NOT close
    click_eid(ui, kui_agent_tree::node_card_eid(base, "sync-fail"));
    tree_frame(tree, ui, dl, 1280.0, 760.0);
    assert(has_node_eid(ui, kui_agent_tree::tmodal_dialog_eid(base)));
    assert(kui_ui::drawlist_has_text(dl, "Stripe API 429 rate limit exceeded"));
    let dlg_b = ui.bounds_of(kui_agent_tree::tmodal_dialog_eid(base));
    click_point(ui, dlg_b.origin.x + 12.0, dlg_b.origin.y + 80.0);
    tree_frame(tree, ui, dl, 1280.0, 760.0);
    assert(tree.selected_agent_id() == "sync-fail");

    // Click Retry -> status becomes Running, cost += $0.05, error cleared, toast "Retrying Stripe Sync"
    let cost_before = tree.total_cost();
    click_eid(ui, kui_agent_tree::tmodal_ret_eid(base));
    tree_frame(tree, ui, dl, 1280.0, 760.0);
    let s_idx = tree.find_agent("sync-fail");
    assert(s_idx >= 0 && tree.nodes[s_idx].status == kui_agent_tree::TreeStatus.Running);
    assert(!tree.nodes[s_idx].has_error);
    assert(abs(tree.total_cost() - (cost_before + 0.05)) < 0.000001);
    assert(kui_ui::drawlist_has_text(dl, "Retrying Stripe Sync"));
    assert(!has_node_eid(ui, kui_agent_tree::hdr_fail_btn_eid(base)));
}

// 6. Responsive Desktop (1280x760) & Mobile (390x760) layout + zero overflow + no opaque page backdrop
fn test_responsive_desktop_and_mobile_layout() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;
    kui_ui::set_test_clock(true, 10.0);
    defer kui_ui::set_test_clock(false);

    var tree = kui_agent_tree::new("tree-resp");
    let base = kui_ui::eid_hash("tree-resp");

    // Desktop 1280x760 -> wide 3-column layout with 220px cards
    tree_frame(tree, ui, dl, 1280.0, 760.0);
    tree_frame(tree, ui, dl, 1280.0, 760.0);

    // Root container must remain transparent (not forced opaque p.page backdrop!)
    let root_nidx = find_node_idx(ui, base);
    assert(root_nidx >= 0);
    assert(ui.nodes[root_nidx].style.bg.a < 0.01);
    assert(ui.nodes[root_nidx].style.role == kgpui::Role.Region);

    let b_orch = ui.bounds_of(kui_agent_tree::node_card_eid(base, "orchestrator"));
    let b_res = ui.bounds_of(kui_agent_tree::node_card_eid(base, "researcher"));
    let b_wri = ui.bounds_of(kui_agent_tree::node_card_eid(base, "writer"));
    let b_cod = ui.bounds_of(kui_agent_tree::node_card_eid(base, "coder"));
    assert(b_orch.size.width == 220.0);
    assert(b_res.size.width == 220.0 && b_wri.size.width == 220.0 && b_cod.size.width == 220.0);
    assert(abs(b_res.origin.y - b_wri.origin.y) < 1.0 && abs(b_wri.origin.y - b_cod.origin.y) < 1.0);
    assert(b_res.origin.x < b_wri.origin.x && b_wri.origin.x < b_cod.origin.x);
    assert(b_cod.origin.x + b_cod.size.width <= 1280.0);
    assert(dl.vertices.len > 0); // connectors drawn

    // Narrow mobile 390x760 -> switches cleanly to vertical stacked layout with ZERO horizontal overflow!
    tree_frame(tree, ui, dl, 390.0, 760.0);
    tree_frame(tree, ui, dl, 390.0, 760.0);

    let m_orch = ui.bounds_of(kui_agent_tree::node_card_eid(base, "orchestrator"));
    let m_res = ui.bounds_of(kui_agent_tree::node_card_eid(base, "researcher"));
    let m_scr = ui.bounds_of(kui_agent_tree::node_card_eid(base, "scraper"));
    let m_wri = ui.bounds_of(kui_agent_tree::node_card_eid(base, "writer"));
    let m_cod = ui.bounds_of(kui_agent_tree::node_card_eid(base, "coder"));

    assert(m_orch.origin.x >= 11.0 && m_orch.origin.x + m_orch.size.width <= 390.5);
    assert(m_res.origin.x >= m_orch.origin.x + 27.0 && m_res.origin.x + m_res.size.width <= 390.5);
    assert(m_scr.origin.x >= m_res.origin.x + 29.0 && m_scr.origin.x + m_scr.size.width <= 390.5);
    assert(m_wri.origin.x + m_wri.size.width <= 390.5);
    assert(m_cod.origin.x + m_cod.size.width <= 390.5);
    // Vertical stacking order preserved
    assert(m_orch.origin.y < m_res.origin.y);
    assert(m_res.origin.y < m_scr.origin.y);
    assert(m_scr.origin.y < m_wri.origin.y);
    assert(m_wri.origin.y < m_cod.origin.y);
}

// 7. Live ticking elapsed timer, reduced motion RAF gating & 3600s-boundary toast expiry
fn test_live_ticking_reduced_motion_and_toast_expiry() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 3599.0);
    defer kui_ui::set_test_clock(false);

    var tree = kui_agent_tree::new("tree-time");
    let base = kui_ui::eid_hash("tree-time");

    // Motion ON: Running nodes request RAF every frame & elapsed clock ticks live
    ui.reduced_motion = false;
    tree_frame(tree, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);
    assert(kui_ui::drawlist_has_text(dl, "1m 45s")); // orchestrator base 105s (Running)
    assert(kui_ui::drawlist_has_text(dl, "48s"));    // scraper base 48s (Done)

    // Advance 5 seconds across the 3600s hour boundary (3599 -> 3604)
    kui_ui::advance_test_clock(5.0);
    tree_frame(tree, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);
    assert(kui_ui::drawlist_has_text(dl, "1m 50s")); // Running orchestrator ticked +5s!
    assert(kui_ui::drawlist_has_text(dl, "48s"));    // Done scraper stayed at 48s!
    assert(kui_ui::drawlist_has_text(dl, "1m 18s")); // Waiting writer stayed at 78s!

    // Toast crossing 3600s boundary (set at 3599.5, check at 3601.5 = +2.0s visible, 3602.5 = +3.0s expired)
    kui_ui::set_test_clock(true, 3599.5);
    tree.resolve_agent("writer", kui_agent_tree::TreeResolveAction.Approve);
    kui_ui::set_test_clock(true, 3601.5);
    tree_frame(tree, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Approved Writer"));

    kui_ui::set_test_clock(true, 3602.5);
    tree_frame(tree, ui, dl, 1280.0, 760.0);
    assert(!kui_ui::drawlist_has_text(dl, "Approved Writer"));

    // Reduced motion gates RAF cleanly once bounds are settled
    ui.reduced_motion = true;
    tree_frame(tree, ui, dl, 1280.0, 760.0);
    tree_frame(tree, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);

    // Theme-level `disabled_motion()` also gates RAF even if `ui.reduced_motion == false`
    ui.reduced_motion = false;
    kui::theme_global_mut().reduced_motion = true;
    tree_frame(tree, ui, dl, 1280.0, 760.0);
    tree_frame(tree, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);
    kui::reset_theme();
}

// 8. Interactive fold/unfold, hover spotlight, modal scrim/close, keyboard nav (Return/Space/Escape/Arrows) & ARIA
fn test_interactions_keyboard_and_aria() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;
    kui_ui::set_test_clock(true, 10.0);
    defer kui_ui::set_test_clock(false);

    var tree = kui_agent_tree::new("tree-kbd");
    let base = kui_ui::eid_hash("tree-kbd");
    tree_frame(tree, ui, dl, 1280.0, 760.0);

    // Verify ARIA roles: Region, Tree, TreeItem, Status
    let stage_n = find_node_idx(ui, kui_agent_tree::tree_stage_eid(base));
    let orch_n = find_node_idx(ui, kui_agent_tree::node_card_eid(base, "orchestrator"));
    let sr_n = find_node_idx(ui, kui_agent_tree::sr_tree_eid(base));
    assert(stage_n >= 0 && ui.nodes[stage_n].style.role == kgpui::Role.Tree);
    assert(orch_n >= 0 && ui.nodes[orch_n].style.role == kgpui::Role.TreeItem);
    assert(sr_n >= 0 && ui.nodes[sr_n].style.role == kgpui::Role.Status);

    // Hover researcher -> spotlight updates `hovered_id`
    hover_eid(ui, kui_agent_tree::node_card_eid(base, "researcher"));
    tree_frame(tree, ui, dl, 1280.0, 760.0);
    assert(tree.has_hovered && tree.hovered_id == "researcher");

    // Click fold button inside researcher card -> folds WITHOUT opening modal!
    click_eid(ui, kui_agent_tree::node_fold_btn_eid(base, "researcher"));
    tree_frame(tree, ui, dl, 1280.0, 760.0);
    assert(tree.is_branch_collapsed("researcher"));
    assert(tree.selected_agent_id().len == 0);
    assert(kui_ui::drawlist_has_text(dl, "2 folded · 1 running"));
    assert(kui_ui::drawlist_has_text(dl, "$0.20"));

    // Keyboard: focus folded summary line and press Space -> unfolds branch
    ui.set_focus(kui_agent_tree::node_folded_line_eid(base, "researcher"), true);
    press_key(ui, "Space");
    tree_frame(tree, ui, dl, 1280.0, 760.0);
    assert(!tree.is_branch_collapsed("researcher"));

    // Keyboard: arrow Right from root -> researcher -> Return opens modal -> Escape closes modal & restores focus
    ui.set_focus(kui_agent_tree::node_card_eid(base, "orchestrator"), true);
    press_key(ui, "Right");
    tree_frame(tree, ui, dl, 1280.0, 760.0);
    assert(ui.is_focused(kui_agent_tree::node_card_eid(base, "researcher")));

    press_key(ui, "Return");
    tree_frame(tree, ui, dl, 1280.0, 760.0);
    assert(tree.selected_agent_id() == "researcher");
    assert(has_node_eid(ui, kui_agent_tree::tmodal_dialog_eid(base)));

    // Modal fold button toggles branch directly from inside dialog
    click_eid(ui, kui_agent_tree::tmodal_fold_eid(base));
    tree_frame(tree, ui, dl, 1280.0, 760.0);
    assert(tree.is_branch_collapsed("researcher"));
    assert(kui_ui::drawlist_has_text(dl, "Unfold branch"));

    // Escape closes modal and returns focus to root
    press_key(ui, "Escape");
    tree_frame(tree, ui, dl, 1280.0, 760.0);
    assert(tree.selected_agent_id().len == 0);
    assert(ui.is_focused(base));
}

// 9. Loading skeleton, Empty state (GitBranch / "No agent run active"), Dark mode, Chinese & Session-isolated demo(ui)
fn test_loading_empty_i18n_dark_and_demo_isolation() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 10.0);
    defer kui_ui::set_test_clock(false);

    // Loading state
    var t_load = kui_agent_tree::new("tree-load").with_loading(true);
    let base_l = kui_ui::eid_hash("tree-load");
    ui.reduced_motion = false;
    tree_frame(t_load, ui, dl, 900.0, 600.0);
    assert(has_node_eid(ui, kui_agent_tree::loading_eid(base_l)));
    assert(ui.needs_redraw);
    let load_root_n = find_node_idx(ui, base_l);
    assert(load_root_n >= 0 && ui.nodes[load_root_n].style.busy);

    ui.reduced_motion = true;
    tree_frame(t_load, ui, dl, 900.0, 600.0);
    assert(!ui.needs_redraw);

    // Empty state via `with_empty(true)` and via `without_root()`
    var t_emp = kui_agent_tree::new("tree-emp").with_empty(true);
    let base_e = kui_ui::eid_hash("tree-emp");
    tree_frame(t_emp, ui, dl, 900.0, 600.0);
    assert(has_node_eid(ui, kui_agent_tree::empty_eid(base_e)));
    assert(kui_ui::drawlist_has_text(dl, "No agent run active"));

    var t_noroot = kui_agent_tree::new("tree-noroot").without_root();
    assert(t_noroot.is_empty());
    tree_frame(t_noroot, ui, dl, 900.0, 600.0);
    assert(kui_ui::drawlist_has_text(dl, "No agent run active"));

    // Dark mode + Chinese via `kui::set_ui_language(Chinese)` (even with `ui.chinese == false`)
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::sync_theme_to_ui(ui);
    kui::set_ui_language(kui::UiLanguage.Chinese);
    ui.chinese = false;
    tree_frame(t_emp, ui, dl, 900.0, 600.0);
    assert(kui_ui::drawlist_has_text(dl, "暂无运行中的智能体树"));

    var t_zh = kui_agent_tree::new("tree-zh");
    tree_frame(t_zh, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "智能体层级树"));
    assert(kui_ui::drawlist_has_text(dl, "主控编排器"));
    assert(kui_ui::drawlist_has_text(dl, "文案撰写员"));
    assert(kui_ui::drawlist_has_text(dl, "待确认"));

    // Resolve writer in Chinese -> localized toast (advance 0.25s so toast slide-in settles with motion on)
    t_zh.resolve_agent("writer", kui_agent_tree::TreeResolveAction.Approve, ui);
    assert(t_zh.toast_msg == "已批准 文案撰写员");
    kui_ui::advance_test_clock(0.25);
    tree_frame(t_zh, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "已批准 文案撰写员"));

    // Reset language and verify session-isolated `demo(ui)` across 2 preview slots
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);
    var ui_a = kui_ui::Ui { .. };
    var ui_b = kui_ui::Ui { .. };
    kui::init(ui_a);
    kui::init(ui_b);
    ui_a.reduced_motion = true;
    ui_b.reduced_motion = true;
    ui_a.preview_slot = 1;
    ui_b.preview_slot = 2;

    demo_frame(ui_a, dl, 1280.0, 760.0);
    demo_frame(ui_b, dl, 1280.0, 760.0);

    // Fold researcher in slot 1 only
    let base_s1 = kui_ui::eid_hash("agent-tree-1");
    let base_s2 = kui_ui::eid_hash("agent-tree-2");
    click_eid(ui_a, kui_agent_tree::node_fold_btn_eid(base_s1, "researcher"));
    demo_frame(ui_a, dl, 1280.0, 760.0);
    assert(!has_node_eid(ui_a, kui_agent_tree::node_card_eid(base_s1, "scraper")));

    // Slot 2 remains completely unfolded & unaffected!
    demo_frame(ui_b, dl, 1280.0, 760.0);
    assert(has_node_eid(ui_b, kui_agent_tree::node_card_eid(base_s2, "scraper")));

    // Step spend button works inside demo(ui)
    click_eid(ui_b, kui_agent_tree::step_spend_btn_eid(base_s2));
    demo_frame(ui_b, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "$0.96"));
}

// 10. Root fold/unfold, header Waiting popover Reject, muted Stopped opacity (0.60) & spotlight dimming (0.32)
fn test_root_fold_waiting_reject_and_spotlight_dimming() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);
    kui::init(ui);
    ui.reduced_motion = true;
    kui_ui::set_test_clock(true, 10.0);
    defer kui_ui::set_test_clock(false);

    var tree = kui_agent_tree::new("tree-spot");
    let base = kui_ui::eid_hash("tree-spot");
    tree_frame(tree, ui, dl, 1280.0, 760.0);

    // Hover "coder" -> connected chain (orchestrator, coder, checkout-sub) stays 1.0; unrelated researcher/writer dim to 0.32
    hover_eid(ui, kui_agent_tree::node_card_eid(base, "coder"));
    tree_frame(tree, ui, dl, 1280.0, 760.0);
    let n_orch = find_node_idx(ui, kui_agent_tree::node_card_eid(base, "orchestrator"));
    let n_coder = find_node_idx(ui, kui_agent_tree::node_card_eid(base, "coder"));
    let n_sub = find_node_idx(ui, kui_agent_tree::node_card_eid(base, "checkout-sub"));
    let n_res = find_node_idx(ui, kui_agent_tree::node_card_eid(base, "researcher"));
    let n_wri = find_node_idx(ui, kui_agent_tree::node_card_eid(base, "writer"));
    assert(n_orch >= 0 && abs(ui.nodes[n_orch].style.opacity - 1.0) < 0.01);
    assert(n_coder >= 0 && abs(ui.nodes[n_coder].style.opacity - 1.0) < 0.01);
    assert(n_sub >= 0 && abs(ui.nodes[n_sub].style.opacity - 1.0) < 0.01);
    assert(n_res >= 0 && abs(ui.nodes[n_res].style.opacity - 0.32) < 0.01);
    assert(n_wri >= 0 && abs(ui.nodes[n_wri].style.opacity - 0.32) < 0.01);

    // Move mouse away and open header Waiting popover -> click Reject on Writer
    click_eid(ui, kui_agent_tree::hdr_wait_btn_eid(base));
    tree_frame(tree, ui, dl, 1280.0, 760.0);
    assert(has_node_eid(ui, kui_agent_tree::hdr_pop_eid(base)));
    click_eid(ui, kui_agent_tree::hpop_rej_eid(base, "writer"));
    tree_frame(tree, ui, dl, 1280.0, 760.0);

    // Writer is Stopped with unchanged total cost ($0.89), muted opacity 0.60, "Rejected Writer" toast, no wait chip
    let wi = tree.find_agent("writer");
    assert(wi >= 0 && tree.nodes[wi].status == kui_agent_tree::TreeStatus.Stopped);
    assert(abs(tree.total_cost() - 0.89) < 0.000001);
    assert(kui_ui::drawlist_has_text(dl, "Rejected Writer"));
    assert(!has_node_eid(ui, kui_agent_tree::hdr_wait_btn_eid(base)));
    let n_wri_stopped = find_node_idx(ui, kui_agent_tree::node_card_eid(base, "writer"));
    assert(n_wri_stopped >= 0 && abs(ui.nodes[n_wri_stopped].style.opacity - 0.60) < 0.01);

    // Fold the root orchestrator -> hides all 6 descendants and shows folded summary line "$0.75"
    click_eid(ui, kui_agent_tree::node_fold_btn_eid(base, "orchestrator"));
    tree_frame(tree, ui, dl, 1280.0, 760.0);
    assert(tree.is_branch_collapsed("orchestrator"));
    assert(!has_node_eid(ui, kui_agent_tree::node_card_eid(base, "researcher")));
    assert(!has_node_eid(ui, kui_agent_tree::node_card_eid(base, "coder")));
    assert(kui_ui::drawlist_has_text(dl, "6 folded · 4 running"));
    assert(kui_ui::drawlist_has_text(dl, "$0.75"));

    // Click root's folded summary line -> unfolds all descendants back
    click_eid(ui, kui_agent_tree::node_folded_line_eid(base, "orchestrator"));
    tree_frame(tree, ui, dl, 1280.0, 760.0);
    assert(!tree.is_branch_collapsed("orchestrator"));
    assert(has_node_eid(ui, kui_agent_tree::node_card_eid(base, "researcher")));
    assert(has_node_eid(ui, kui_agent_tree::node_card_eid(base, "coder")));
}
