// Comprehensive parity tests for KUI `handoff-swimlanes` (HandoffSwimlanes):
//   1. Direct port of Rust `swim_graph_places_parallel_branches_and_cuts_cycles_cleanly` + `swim_graph_layout` + dedup/implicit-after
//   2. Generic DAG downstream promotion (`approve_gate`, `reject_gate`, `advance_phase`, `replay`, `promote_downstream`) on default & custom multi-gate diamond DAGs + typed `HandoffSwimlanesEvent` / `drain_events()` + `with_approvals_enabled(false)`
//   3. Clickable gate caption pill (`92x18` `"Approve deploy"`), floating anchored `.overlay()` detail popover (`200..260px`, zero layout shift), `From`/`To` chains, multi-line detail, lane per-task status chips, blank-space non-dismiss, click-outside & `"Escape"` dismissal
//   4. Connected-chain hover & selection spotlight dimming (`collect_swim_chain`: `0.30` nodes, `0.22` edges), Task box 2-line wrap (`12px`), Skipped strikethrough, Active animated lane mark + `1.8s` sheen, Waiting `ProIcon.Clock`, Tool `pro_app_artwork`/`pro_app_tile`, custom lane color
//   5. Responsive layouts: Desktop (`1280x760`, `LANE_H=60`, `TASK_H=40`, `label_w=112`, zero overflow) & Mobile (`390x760`, `mark_only` `< 484px`, `label_w=30`, zero overflow including gate pill & popover)
//   6. Animations (`pro_phase`, `pro_view_transition`, `pro_rolling_value`, `pro_swap_label`, `pro_check_draw`, `Role.Status` announcement, auto-expiring `pro_timed_toast`) & reduced motion (`ui.reduced_motion` + `kui::disabled_motion()`)
//   7. Full keyboard navigation (`"Right"`, `"Left"`, `"Down"`, `"Up"`, `"Return"`, `"Space"`, `"Escape"`)
//   8. Loading (5 skeleton rows), Empty (`"Nothing to hand over yet"`), Dark theme, EN/ZH (`ui.chinese` & `UiLanguage.Chinese`), & session-isolated `demo(ui)` (`previews[16]`).

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.handoff_swimlanes;

fn swim_frame(
    sw: kui_handoff_swimlanes::HandoffSwimlanes&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = sw.render(ui);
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
    let el = kui_handoff_swimlanes::demo(ui);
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

fn move_away(ui: kui_ui::Ui&) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: 1.0, y: 1.0, .. }, "");
}

fn press_key(ui: kui_ui::Ui&, key_name: const u8[:]) {
    ui.push_event_key(
        kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyDown, .. },
        key_name,
    );
}

fn find_node_by_eid(ui: const kui_ui::Ui&, target: u64) -> i32 {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        if ui.nodes[idx].eid == target { return idx as i32; }
        idx += 1;
    }
    -1
}

fn dl_has_text(dl: const kui_ui::DrawList&, needle: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < dl.texts.len {
        let s = kui_ui::text_slice(dl, dl.texts[idx]);
        if s == needle { return true; }
        idx += 1;
    }
    false
}

fn dl_has_text_containing(dl: const kui_ui::DrawList&, needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    var idx: i64 = 0;
    while idx < dl.texts.len {
        let s = kui_ui::text_slice(dl, dl.texts[idx]);
        if s.len >= needle.len {
            var pos: i64 = 0;
            let lim = s.len - needle.len;
            while pos <= lim {
                var ok = true;
                var off: i64 = 0;
                while off < needle.len {
                    if s[pos + off] != needle[off] { ok = false; break; }
                    off += 1;
                }
                if ok { return true; }
                pos += 1;
            }
        }
        idx += 1;
    }
    false
}

fn dl_find_text_cmd(dl: const kui_ui::DrawList&, exact: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < dl.texts.len {
        if kui_ui::text_slice(dl, dl.texts[idx]) == exact { return idx; }
        idx += 1;
    }
    -1
}

fn assert_no_horizontal_overflow(ui: const kui_ui::Ui&, viewport_w: f32) {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let nd .= ui.nodes[idx];
        // Ignore the active sweeping gradient band clipped inside `overflow_hidden` task boxes and hidden 0x0 nodes
        let is_sheen_clipped = nd.style.has_gradient && nd.style.position == kui_ui::Position.Relative;
        let is_sheen_wrap = nd.style.position == kui_ui::Position.Absolute
            && nd.parent >= 0
            && ui.nodes[nd.parent].style.overflow_x == kui_ui::Overflow.Hidden;
        if !is_sheen_clipped && !is_sheen_wrap && nd.layout_bounds.size.width > 0.0 && nd.layout_bounds.size.height > 0.0 {
            let right_edge = nd.layout_bounds.origin.x + nd.layout_bounds.size.width;
            assert(nd.layout_bounds.origin.x >= -6.0);
            assert(right_edge <= viewport_w + 6.0);
        }
        idx += 1;
    }
}

fn find_task_status(sw: const kui_handoff_swimlanes::HandoffSwimlanes&, task_id: const u8[:]) -> kui_handoff_swimlanes::SwimTaskStatus, bool {
    let ts = sw.tasks();
    var idx: i64 = 0;
    while idx < ts.len {
        if ts[idx].id == task_id { return ts[idx].status, true; }
        idx += 1;
    }
    return kui_handoff_swimlanes::SwimTaskStatus.Queued, false;
}

// 1. Direct port of Rust `swim_graph_places_parallel_branches_and_cuts_cycles_cleanly`
fn test_rust_unit_swim_graph_places_parallel_branches_and_cuts_cycles_cleanly() {
    var lanes: kui_handoff_swimlanes::SwimLane[..6] = [];
    lanes.push(kui_handoff_swimlanes::lane_new("you", "You").with_kind(kui_handoff_swimlanes::SwimLaneKind.Person));
    lanes.push(kui_handoff_swimlanes::lane_new("coder", "Coder"));
    lanes.push(kui_handoff_swimlanes::lane_new("writer", "Writer"));

    let end_after: (const u8[:])[1] = ["end"];
    let start_after: (const u8[:])[1] = ["start"];
    let join_after: (const u8[:])[2] = ["code", "docs"];

    var tasks: kui_handoff_swimlanes::SwimTask[..8] = [];
    tasks.push(
        kui_handoff_swimlanes::task_new("start", "you", "Start")
            .with_kind(kui_handoff_swimlanes::SwimTaskKind.Start)
            .with_status(kui_handoff_swimlanes::SwimTaskStatus.Done)
            .with_after(end_after), // deliberate cycle back-edge
    );
    tasks.push(
        kui_handoff_swimlanes::task_new("code", "coder", "Write fix")
            .with_after(start_after)
            .with_status(kui_handoff_swimlanes::SwimTaskStatus.Active),
    );
    tasks.push(
        kui_handoff_swimlanes::task_new("docs", "writer", "Write docs")
            .with_after(start_after)
            .with_status(kui_handoff_swimlanes::SwimTaskStatus.Active),
    );
    tasks.push(
        kui_handoff_swimlanes::task_new("ghost", "missing-lane", "Ignored"),
    );
    tasks.push(
        kui_handoff_swimlanes::task_new("code", "coder", "Duplicate id ignored"),
    );
    tasks.push(
        kui_handoff_swimlanes::task_new("end", "you", "Gate")
            .with_kind(kui_handoff_swimlanes::SwimTaskKind.Gate)
            .with_after(join_after)
            .with_status(kui_handoff_swimlanes::SwimTaskStatus.Waiting),
    );

    var graph = kui_handoff_swimlanes::build_swim_graph(lanes, tasks);
    assert(graph.nodes.len == 4);
    assert(graph.col_count == 3);

    let code_idx = kui_handoff_swimlanes::graph_find_by_id(graph, tasks, "code");
    let docs_idx = kui_handoff_swimlanes::graph_find_by_id(graph, tasks, "docs");
    let end_idx = kui_handoff_swimlanes::graph_find_by_id(graph, tasks, "end");
    let ghost_idx = kui_handoff_swimlanes::graph_find_by_id(graph, tasks, "ghost");
    assert(code_idx >= 0 && docs_idx >= 0 && end_idx >= 0 && ghost_idx < 0);

    let code_col = graph.nodes[code_idx].col;
    let docs_col = graph.nodes[docs_idx].col;
    let end_col = graph.nodes[end_idx].col;
    assert(code_col == docs_col);
    assert(end_col == code_col + 1);

    kui_handoff_swimlanes::layout_swim_columns(graph, tasks, 360.0, 30.0);
    var ni: i64 = 0;
    while ni < graph.nodes.len {
        assert(graph.nodes[ni].x_right <= 360.0);
        assert(graph.nodes[ni].x_left >= 30.0);
        ni += 1;
    }

    // Verify `swim_graph_layout` convenience API produces identical results
    let g2 = kui_handoff_swimlanes::swim_graph_layout(lanes, tasks, 360.0, 30.0);
    assert(g2.nodes.len == 4 && g2.col_count == 3);
    assert(abs(g2.nodes[end_idx].x_right - graph.nodes[end_idx].x_right) < 0.01);

    // Verify implicit linear predecessor chaining when `with_after` is omitted
    var lin_tasks: kui_handoff_swimlanes::SwimTask[..4] = [];
    lin_tasks.push(kui_handoff_swimlanes::task_new("t1", "you", "One"));
    lin_tasks.push(kui_handoff_swimlanes::task_new("t2", "coder", "Two"));
    lin_tasks.push(kui_handoff_swimlanes::task_new("t3", "writer", "Three"));
    let lin_g = kui_handoff_swimlanes::build_swim_graph(lanes, lin_tasks);
    assert(lin_g.nodes.len == 3 && lin_g.col_count == 3);
    assert(lin_g.nodes[0].col == 0 && lin_g.nodes[1].col == 1 && lin_g.nodes[2].col == 2);
}

// 2. Generic downstream promotion on default & custom multi-gate diamond DAGs + events
fn test_generic_downstream_promotion_and_events() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    // Part A: Default 6-lane, 8-task workflow
    var sw = kui_handoff_swimlanes::new("test-default");
    assert(sw.lanes().len == 6);
    assert(sw.tasks().len == 8);
    let done0, tot0 = sw.step_counts();
    assert(done0 == 3 && tot0 == 6);
    assert(sw.overall_status() == kui_handoff_swimlanes::SwimTaskStatus.Waiting);

    // Unknown task id returns false cleanly
    assert(!sw.approve_gate("nonexistent"));
    assert(!sw.reject_gate("nonexistent"));
    assert(!sw.advance_phase("nonexistent"));

    // Approve deploy gate -> approve=Done, docs=Done, deploy promoted to Active!
    assert(sw.approve_gate("approve"));
    let st_app, _ = find_task_status(sw, "approve");
    let st_docs, _ = find_task_status(sw, "docs");
    let st_dep, _ = find_task_status(sw, "deploy");
    assert(st_app == kui_handoff_swimlanes::SwimTaskStatus.Done);
    assert(st_docs == kui_handoff_swimlanes::SwimTaskStatus.Done);
    assert(st_dep == kui_handoff_swimlanes::SwimTaskStatus.Active);
    let done1, tot1 = sw.step_counts();
    assert(done1 == 5 && tot1 == 6);
    assert(sw.overall_status() == kui_handoff_swimlanes::SwimTaskStatus.Active);

    // Complete deploy -> deploy=Done, end promoted to Done, overall=Done!
    assert(sw.advance_phase("deploy"));
    let st_end, _ = find_task_status(sw, "end");
    assert(st_end == kui_handoff_swimlanes::SwimTaskStatus.Done);
    let done2, tot2 = sw.step_counts();
    assert(done2 == 6 && tot2 == 6);
    assert(sw.overall_status() == kui_handoff_swimlanes::SwimTaskStatus.Done);

    // Verify typed event payloads & drain_events()
    let evs = sw.drain_events();
    assert(evs.len == 4);
    let e0 = match evs[0] { Approve a => a.task_id == "approve", _ => false };
    let e1 = match evs[1] { Select s => !kui_handoff_swimlanes::selection_is_some(s.selection), _ => false };
    let e2 = match evs[2] { Advance a => a.task_id == "deploy", _ => false };
    let e3 = match evs[3] { Select s => !kui_handoff_swimlanes::selection_is_some(s.selection), _ => false };
    assert(e0 && e1 && e2 && e3);
    assert(sw.events().len == 0);

    // Replay restores initial state
    sw.replay();
    let done_r, _ = sw.step_counts();
    assert(done_r == 3 && sw.overall_status() == kui_handoff_swimlanes::SwimTaskStatus.Waiting);

    // Reject gate -> approve=Failed, deploy=Skipped, end=Skipped, overall=Failed
    assert(sw.reject_gate("approve"));
    let st_app_f, _ = find_task_status(sw, "approve");
    let st_dep_s, _ = find_task_status(sw, "deploy");
    let st_end_s, _ = find_task_status(sw, "end");
    assert(st_app_f == kui_handoff_swimlanes::SwimTaskStatus.Failed);
    assert(st_dep_s == kui_handoff_swimlanes::SwimTaskStatus.Skipped);
    assert(st_end_s == kui_handoff_swimlanes::SwimTaskStatus.Skipped);
    assert(sw.overall_status() == kui_handoff_swimlanes::SwimTaskStatus.Failed);

    // Retry failed gate -> approve=Waiting, deploy=Queued, end=Queued
    assert(sw.advance_phase("approve"));
    let st_app_w, _ = find_task_status(sw, "approve");
    let st_dep_q, _ = find_task_status(sw, "deploy");
    assert(st_app_w == kui_handoff_swimlanes::SwimTaskStatus.Waiting);
    assert(st_dep_q == kui_handoff_swimlanes::SwimTaskStatus.Queued);
    assert(sw.overall_status() == kui_handoff_swimlanes::SwimTaskStatus.Waiting);

    // Part B: Custom multi-gate diamond DAG (proves ZERO hardcoded 4-phase assumptions!)
    var c_lanes: kui_handoff_swimlanes::SwimLane[..4] = [];
    c_lanes.push(kui_handoff_swimlanes::lane_new("owner", "Lead").with_kind(kui_handoff_swimlanes::SwimLaneKind.Person));
    c_lanes.push(kui_handoff_swimlanes::lane_new("sec", "SecBot").with_tone(kui_handoff_swimlanes::SwimLaneTone.Amber));
    c_lanes.push(kui_handoff_swimlanes::lane_new("qa", "QABot").with_tone(kui_handoff_swimlanes::SwimLaneTone.Green));
    c_lanes.push(kui_handoff_swimlanes::lane_new("gh", "GitHub").with_kind(kui_handoff_swimlanes::SwimLaneKind.Tool).with_logo("github"));

    let p_ab: (const u8[:])[2] = ["scan", "bench"];
    let p_cd: (const u8[:])[2] = ["patch", "verify"];
    var c_tasks: kui_handoff_swimlanes::SwimTask[..9] = [];
    c_tasks.push(kui_handoff_swimlanes::task_new("s", "owner", "Kickoff").with_kind(kui_handoff_swimlanes::SwimTaskKind.Start).with_status(kui_handoff_swimlanes::SwimTaskStatus.Done).with_after_empty());
    c_tasks.push(kui_handoff_swimlanes::task_new("scan", "sec", "Run audit").with_status(kui_handoff_swimlanes::SwimTaskStatus.Done).with_after_one("s"));
    c_tasks.push(kui_handoff_swimlanes::task_new("bench", "qa", "Run bench").with_status(kui_handoff_swimlanes::SwimTaskStatus.Active).with_after_one("s"));
    c_tasks.push(kui_handoff_swimlanes::task_new("g1", "owner", "Gate 1").with_kind(kui_handoff_swimlanes::SwimTaskKind.Gate).with_status(kui_handoff_swimlanes::SwimTaskStatus.Queued).with_after(p_ab));
    c_tasks.push(kui_handoff_swimlanes::task_new("patch", "sec", "Apply patch").with_status(kui_handoff_swimlanes::SwimTaskStatus.Queued).with_after_one("g1"));
    c_tasks.push(kui_handoff_swimlanes::task_new("verify", "qa", "Verify fix").with_status(kui_handoff_swimlanes::SwimTaskStatus.Queued).with_after_one("g1"));
    c_tasks.push(kui_handoff_swimlanes::task_new("g2", "owner", "Gate 2").with_kind(kui_handoff_swimlanes::SwimTaskKind.Gate).with_status(kui_handoff_swimlanes::SwimTaskStatus.Queued).with_after(p_cd));
    c_tasks.push(kui_handoff_swimlanes::task_new("pub", "gh", "Publish release").with_status(kui_handoff_swimlanes::SwimTaskStatus.Queued).with_after_one("g2"));
    c_tasks.push(kui_handoff_swimlanes::task_new("fin", "owner", "Live").with_kind(kui_handoff_swimlanes::SwimTaskKind.End).with_status(kui_handoff_swimlanes::SwimTaskStatus.Queued).with_after_one("pub"));

    var custom = kui_handoff_swimlanes::new("custom-dag")
        .with_title("Security release train")
        .with_lanes(c_lanes)
        .with_tasks(c_tasks);

    // Completing `bench` promotes `g1` (Gate) to `Waiting`!
    assert(custom.advance_phase("bench"));
    let g1_st, _ = find_task_status(custom, "g1");
    assert(g1_st == kui_handoff_swimlanes::SwimTaskStatus.Waiting);

    // Approving `g1` promotes BOTH parallel tasks `patch` and `verify` to `Active`, while `g2` stays `Queued`!
    assert(custom.approve_gate("g1"));
    let p_st, _ = find_task_status(custom, "patch");
    let v_st, _ = find_task_status(custom, "verify");
    let g2_st0, _ = find_task_status(custom, "g2");
    assert(p_st == kui_handoff_swimlanes::SwimTaskStatus.Active);
    assert(v_st == kui_handoff_swimlanes::SwimTaskStatus.Active);
    assert(g2_st0 == kui_handoff_swimlanes::SwimTaskStatus.Queued);

    // Completing only `patch` keeps `g2` Queued until `verify` also finishes
    assert(custom.advance_phase("patch"));
    let g2_st1, _ = find_task_status(custom, "g2");
    assert(g2_st1 == kui_handoff_swimlanes::SwimTaskStatus.Queued);
    assert(custom.advance_phase("verify"));
    let g2_st2, _ = find_task_status(custom, "g2");
    assert(g2_st2 == kui_handoff_swimlanes::SwimTaskStatus.Waiting);

    // Rejecting `g2` fails `g2` and skips BOTH `pub` and `fin`
    assert(custom.reject_gate("g2"));
    let pub_st, _ = find_task_status(custom, "pub");
    let fin_st, _ = find_task_status(custom, "fin");
    assert(pub_st == kui_handoff_swimlanes::SwimTaskStatus.Skipped);
    assert(fin_st == kui_handoff_swimlanes::SwimTaskStatus.Skipped);
}

// 3. Clickable gate caption pill, floating anchored `.overlay()` popover, From/To chains, Lane chips, click-outside & Escape
fn test_gate_pill_floating_popover_chains_lane_chips_and_dismiss() {
    kui::reset_theme();
    kui_ui::set_test_clock(true, 200.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };
    var sw = kui_handoff_swimlanes::new("pop-test");
    let base = kui_handoff_swimlanes::root_eid("pop-test");

    swim_frame(sw, ui, dl, 1280.0, 760.0);
    swim_frame(sw, ui, dl, 1280.0, 760.0);

    // Replay button MUST NOT appear while run status is Waiting
    assert(find_node_by_eid(ui, kui_handoff_swimlanes::reset_btn_eid(base)) < 0);

    let stage_h_before = ui.bounds_of(kui_handoff_swimlanes::stage_eid(base)).size.height;
    let root_h_before = ui.bounds_of(base).size.height;
    assert(abs(stage_h_before - 360.0) < 1.0); // 6 lanes * 60px

    // Click the gate CAPTION PILL ("Approve deploy") — must open/select the gate!
    let pill_eid = kui_handoff_swimlanes::gate_pill_eid(base, "approve");
    let pill_b = ui.bounds_of(pill_eid);
    assert(abs(pill_b.size.width - 104.0) < 1.0);
    assert(abs(pill_b.size.height - 18.0) < 1.0);

    click_eid(ui, pill_eid);
    swim_frame(sw, ui, dl, 1280.0, 760.0);

    // Popover opened on "approve", is floating (.overlay()), width in 200..260, and ZERO layout jump!
    assert(kui_handoff_swimlanes::selection_eq(sw.selected(), kui_handoff_swimlanes::selection_task("approve")));
    let card_eid = kui_handoff_swimlanes::card_task_eid(base, "approve");
    let card_idx = find_node_by_eid(ui, card_eid);
    assert(card_idx >= 0);
    let card_b = ui.bounds_of(card_eid);
    assert(card_b.size.width >= 200.0 && card_b.size.width <= 260.0);
    assert(abs(ui.bounds_of(kui_handoff_swimlanes::stage_eid(base)).size.height - stage_h_before) < 0.5);
    assert(abs(ui.bounds_of(base).size.height - root_h_before) < 0.5);

    // Verify Task popover opens BELOW top-lane node ("approve") and shows From/To chains, full detail, Approve & Reject
    let app_b = ui.bounds_of(kui_handoff_swimlanes::node_btn_eid(base, "approve"));
    assert(card_b.origin.y >= app_b.origin.y + app_b.size.height - 2.0);
    assert(dl_has_text(dl, "From"));
    assert(dl_has_text(dl, "Review PR #482"));
    assert(dl_has_text(dl, "To"));
    assert(dl_has_text(dl, "Deploy to production"));
    assert(dl_has_text_containing(dl, "PR #482 passed automated review"));
    assert(dl_has_text(dl, "Approve"));
    assert(dl_has_text(dl, "Reject"));

    // Clicking blank area inside the open popover MUST keep it open!
    click_at(ui, card_b.origin.x + 12.0, card_b.origin.y + 42.0);
    swim_frame(sw, ui, dl, 1280.0, 760.0);
    assert(kui_handoff_swimlanes::selection_eq(sw.selected(), kui_handoff_swimlanes::selection_task("approve")));

    // Click Approve inside popover -> advances workflow, emits announcement & toast!
    click_eid(ui, kui_handoff_swimlanes::app_btn_eid(base, "approve"));
    swim_frame(sw, ui, dl, 1280.0, 760.0);
    assert(!kui_handoff_swimlanes::selection_is_some(sw.selected()));
    assert(find_node_by_eid(ui, kui_handoff_swimlanes::announce_eid(base)) >= 0);
    assert(find_node_by_eid(ui, kui_handoff_swimlanes::toast_eid(base)) >= 0);
    assert(dl_has_text(dl, "Approved handoff gate"));
    // Still Active (deploy), so Replay button still hidden
    assert(find_node_by_eid(ui, kui_handoff_swimlanes::reset_btn_eid(base)) < 0);

    // Click "deploy" node (bottom lane) -> opens popover ABOVE node showing BOTH predecessors & "Complete step"
    click_eid(ui, kui_handoff_swimlanes::node_btn_eid(base, "deploy"));
    swim_frame(sw, ui, dl, 1280.0, 760.0);
    let dep_b = ui.bounds_of(kui_handoff_swimlanes::node_btn_eid(base, "deploy"));
    let dep_card_b = ui.bounds_of(kui_handoff_swimlanes::card_task_eid(base, "deploy"));
    assert(dep_card_b.origin.y + dep_card_b.size.height <= dep_b.origin.y + 4.0);
    assert(dl_has_text(dl, "Approve deploy"));
    assert(dl_has_text(dl, "Draft the changelog"));
    assert(dl_has_text(dl, "Shipped"));
    assert(dl_has_text(dl, "Complete step"));

    // Click outside popover on empty stage background -> closes popover!
    let stage_b = ui.bounds_of(kui_handoff_swimlanes::stage_eid(base));
    click_at(ui, stage_b.origin.x + stage_b.size.width - 10.0, stage_b.origin.y + stage_b.size.height - 10.0);
    swim_frame(sw, ui, dl, 1280.0, 760.0);
    assert(!kui_handoff_swimlanes::selection_is_some(sw.selected()));

    // Click Lane header ("you") -> opens Lane detail popover with per-task status chips!
    click_eid(ui, kui_handoff_swimlanes::lane_btn_eid(base, "you"));
    swim_frame(sw, ui, dl, 1280.0, 760.0);
    assert(kui_handoff_swimlanes::selection_eq(sw.selected(), kui_handoff_swimlanes::selection_lane("you")));
    assert(find_node_by_eid(ui, kui_handoff_swimlanes::card_lane_eid(base, "you")) >= 0);
    assert(dl_has_text(dl, "Person"));
    assert(dl_has_text(dl, "Steps"));
    assert(dl_has_text(dl, "Completed"));
    assert(dl_has_text(dl, "Shipped"));

    // Press Escape -> closes lane popover!
    press_key(ui, "Escape");
    swim_frame(sw, ui, dl, 1280.0, 760.0);
    assert(!kui_handoff_swimlanes::selection_is_some(sw.selected()));

    // Complete deploy via UI click -> overall status becomes Done -> Replay button NOW appears!
    click_eid(ui, kui_handoff_swimlanes::node_btn_eid(base, "deploy"));
    swim_frame(sw, ui, dl, 1280.0, 760.0);
    click_eid(ui, kui_handoff_swimlanes::step_btn_eid(base, "deploy"));
    swim_frame(sw, ui, dl, 1280.0, 760.0);
    assert(sw.overall_status() == kui_handoff_swimlanes::SwimTaskStatus.Done);
    assert(find_node_by_eid(ui, kui_handoff_swimlanes::reset_btn_eid(base)) >= 0);
    assert(dl_has_text(dl, "Replay"));

    // Click Replay button -> resets to Waiting & hides Replay button
    click_eid(ui, kui_handoff_swimlanes::reset_btn_eid(base));
    swim_frame(sw, ui, dl, 1280.0, 760.0);
    assert(sw.overall_status() == kui_handoff_swimlanes::SwimTaskStatus.Waiting);
    assert(find_node_by_eid(ui, kui_handoff_swimlanes::reset_btn_eid(base)) < 0);

    // `with_approvals_enabled(false)` hides Approve / Reject buttons
    var ro = kui_handoff_swimlanes::new("ro-test")
        .with_approvals_enabled(false)
        .with_selected(kui_handoff_swimlanes::selection_task("approve"));
    swim_frame(ro, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_handoff_swimlanes::app_btn_eid(kui_handoff_swimlanes::root_eid("ro-test"), "approve")) < 0);
    assert(!dl_has_text(dl, "Approve"));
}

// 4. Connected-chain spotlight dimming, Skipped strikethrough, 2-line task wrap, Waiting Clock, & Tool marks
fn test_spotlight_dimming_task_visuals_and_tool_marks() {
    kui::reset_theme();
    kui_ui::set_test_clock(true, 300.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };
    var sw = kui_handoff_swimlanes::new("spot-test");
    let base = kui_handoff_swimlanes::root_eid("spot-test");

    swim_frame(sw, ui, dl, 1280.0, 760.0);
    swim_frame(sw, ui, dl, 1280.0, 760.0);

    // Verify Task box title is 12px and NOT truncated (2-line wrap enabled!)
    let fix_txt_i = dl_find_text_cmd(dl, "Fix invoice rounding");
    assert(fix_txt_i >= 0);
    assert(abs(dl.texts[fix_txt_i].size - 12.0) < 0.01);
    assert(!dl.texts[fix_txt_i].truncate);

    // Hover "fix" -> chain {start, plan, fix, review, approve, deploy, end} = 1.0, parallel "docs" dims to 0.30!
    hover_eid(ui, kui_handoff_swimlanes::node_btn_eid(base, "fix"));
    swim_frame(sw, ui, dl, 1280.0, 760.0);
    let fix_ni = find_node_by_eid(ui, kui_handoff_swimlanes::node_btn_eid(base, "fix"));
    let rev_ni = find_node_by_eid(ui, kui_handoff_swimlanes::node_btn_eid(base, "review"));
    let docs_ni = find_node_by_eid(ui, kui_handoff_swimlanes::node_btn_eid(base, "docs"));
    assert(fix_ni >= 0 && rev_ni >= 0 && docs_ni >= 0);
    assert(ui.nodes[fix_ni].style.opacity > 0.95);
    assert(ui.nodes[rev_ni].style.opacity > 0.95);
    assert(abs(ui.nodes[docs_ni].style.opacity - 0.30) < 0.03);

    // Hover lane "writer" -> "docs" + direct pred "plan" + direct succ "deploy" stay lit; "review" dims to 0.30!
    hover_eid(ui, kui_handoff_swimlanes::lane_btn_eid(base, "writer"));
    swim_frame(sw, ui, dl, 1280.0, 760.0);
    let plan_ni = find_node_by_eid(ui, kui_handoff_swimlanes::node_btn_eid(base, "plan"));
    let docs_ni2 = find_node_by_eid(ui, kui_handoff_swimlanes::node_btn_eid(base, "docs"));
    let dep_ni2 = find_node_by_eid(ui, kui_handoff_swimlanes::node_btn_eid(base, "deploy"));
    let rev_ni2 = find_node_by_eid(ui, kui_handoff_swimlanes::node_btn_eid(base, "review"));
    assert(ui.nodes[plan_ni].style.opacity > 0.95);
    assert(ui.nodes[docs_ni2].style.opacity > 0.95);
    assert(ui.nodes[dep_ni2].style.opacity > 0.95);
    assert(abs(ui.nodes[rev_ni2].style.opacity - 0.30) < 0.03);

    move_away(ui);
    swim_frame(sw, ui, dl, 1280.0, 760.0);
    let rev_ni3 = find_node_by_eid(ui, kui_handoff_swimlanes::node_btn_eid(base, "review"));
    assert(ui.nodes[rev_ni3].style.opacity > 0.95);

    // Reject gate -> verify Skipped task "deploy" renders true strikethrough bar!
    assert(sw.reject_gate("approve"));
    swim_frame(sw, ui, dl, 1280.0, 760.0);
    let strike_ni = find_node_by_eid(ui, kui_handoff_swimlanes::task_strike_eid(base, "deploy"));
    assert(strike_ni >= 0);
    assert(ui.nodes[strike_ni].layout_bounds.size.width > 4.0);
    assert(abs(ui.nodes[strike_ni].layout_bounds.size.height - 1.0) < 0.2);

    // Custom Tool lanes (Stripe, GitHub, Slack) + Custom color Agent + Waiting Task (ProIcon.Clock)
    var t_lanes: kui_handoff_swimlanes::SwimLane[..4] = [];
    t_lanes.push(
        kui_handoff_swimlanes::lane_new("bot", "CustomBot")
            .with_color(kui_ui::rgb(0xe11d48)),
    );
    t_lanes.push(
        kui_handoff_swimlanes::lane_new("stripe", "Stripe")
            .with_kind(kui_handoff_swimlanes::SwimLaneKind.Tool)
            .with_logo("stripe"),
    );
    t_lanes.push(
        kui_handoff_swimlanes::lane_new("slack", "Slack")
            .with_kind(kui_handoff_swimlanes::SwimLaneKind.Tool)
            .with_logo("slack"),
    );
    t_lanes.push(
        kui_handoff_swimlanes::lane_new("gh", "GitHub")
            .with_kind(kui_handoff_swimlanes::SwimLaneKind.Tool)
            .with_logo("github"),
    );

    var t_tasks: kui_handoff_swimlanes::SwimTask[..4] = [];
    t_tasks.push(kui_handoff_swimlanes::task_new("w1", "bot", "Wait sign-off").with_status(kui_handoff_swimlanes::SwimTaskStatus.Waiting).with_after_empty());
    t_tasks.push(kui_handoff_swimlanes::task_new("w2", "stripe", "Charge card").with_status(kui_handoff_swimlanes::SwimTaskStatus.Active).with_after_one("w1"));
    t_tasks.push(kui_handoff_swimlanes::task_new("w3", "slack", "Notify ops").with_status(kui_handoff_swimlanes::SwimTaskStatus.Queued).with_after_one("w2"));
    t_tasks.push(kui_handoff_swimlanes::task_new("w4", "gh", "Tag release").with_status(kui_handoff_swimlanes::SwimTaskStatus.Queued).with_after_one("w3"));

    var sw_tools = kui_handoff_swimlanes::new("tool-marks").with_lanes(t_lanes).with_tasks(t_tasks);
    swim_frame(sw_tools, ui, dl, 1280.0, 760.0);
    // Verify custom tools render distinct brand/artwork SVGs (NOT hardcoded Vercel triangle!)
    var saw_stripe_or_slack = false;
    var saw_clock = false;
    var n_i: i64 = 0;
    while n_i < ui.nodes.len {
        if ui.nodes[n_i].payload == kui_ui::NodePayloadKind.Svg {
            let frag = ui.node_str(ui.nodes[n_i].data_offset, ui.nodes[n_i].data_len);
            if frag == kui::pro_app_artwork("stripe") || frag == kui::pro_app_artwork("slack") {
                saw_stripe_or_slack = true;
            }
            if frag == kui::pro_icon_svg(kui::ProIcon.Clock) {
                saw_clock = true;
            }
        }
        n_i += 1;
    }
    assert(saw_stripe_or_slack);
    assert(saw_clock);
}

// 5. Responsive Desktop (`1280x760`) & Mobile (`390x760`, `mark_only` `< 484px`) with ZERO overflow
fn test_responsive_desktop_and_mobile_zero_overflow() {
    kui::reset_theme();
    kui_ui::set_test_clock(true, 400.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };
    var sw = kui_handoff_swimlanes::new("resp-test");
    let base = kui_handoff_swimlanes::root_eid("resp-test");

    // Desktop 1280x760
    swim_frame(sw, ui, dl, 1280.0, 760.0);
    swim_frame(sw, ui, dl, 1280.0, 760.0);
    assert_no_horizontal_overflow(ui, 1280.0);
    let lane_desk = ui.bounds_of(kui_handoff_swimlanes::lane_btn_eid(base, "planner"));
    let task_desk = ui.bounds_of(kui_handoff_swimlanes::node_btn_eid(base, "plan"));
    assert(abs(lane_desk.size.width - 112.0) < 1.0);
    assert(abs(lane_desk.size.height - 56.0) < 1.0); // LANE_H - 4 = 56
    assert(abs(task_desk.size.height - 40.0) < 1.0); // TASK_H = 40
    assert(dl_has_text(dl, "Planner"));
    assert(dl_has_text(dl, "Splits the work"));

    // Mobile 390x760 -> switches to `mark_only` (`label_w = 30`), ZERO horizontal overflow!
    swim_frame(sw, ui, dl, 390.0, 760.0);
    swim_frame(sw, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);
    let lane_mob = ui.bounds_of(kui_handoff_swimlanes::lane_btn_eid(base, "planner"));
    assert(abs(lane_mob.size.width - 30.0) < 1.0);
    assert(!dl_has_text(dl, "Splits the work"));

    // Open popover on mobile 390x760 -> popover clamps inside viewport with ZERO overflow!
    click_eid(ui, kui_handoff_swimlanes::gate_pill_eid(base, "approve"));
    swim_frame(sw, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);
    let mob_card_b = ui.bounds_of(kui_handoff_swimlanes::card_task_eid(base, "approve"));
    assert(mob_card_b.size.width >= 200.0 && mob_card_b.size.width <= 260.0);
    assert(mob_card_b.origin.x >= 0.0 && mob_card_b.origin.x + mob_card_b.size.width <= 390.0);

    // Mobile 390x760 inside AffectProStage 16px horizontal padding (358px container) -> ZERO overflow!
    ui.begin_frame(390.0, 760.0);
    let padded = kui_ui::div(ui).size_full().px_pad(16.0).child(sw.render(ui));
    kui_ui::finish_frame(ui, dl, padded.idx);
    ui.clear_events();
    ui.begin_frame(390.0, 760.0);
    let padded2 = kui_ui::div(ui).size_full().px_pad(16.0).child(sw.render(ui));
    kui_ui::finish_frame(ui, dl, padded2.idx);
    ui.clear_events();
    assert_no_horizontal_overflow(ui, 390.0);
}

// 6. Animations (RAF, sweeping sheen, auto-expiring toast) & reduced motion (`ui.reduced_motion` + `disabled_motion()`)
fn test_animations_toast_expiry_and_reduced_motion() {
    kui::reset_theme();
    kui_ui::set_test_clock(true, 500.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    var sw = kui_handoff_swimlanes::new("anim-test");
    let base = kui_handoff_swimlanes::root_eid("anim-test");

    // Motion enabled: Waiting/Active requests RAF and sweeps gradient sheen across Active task "docs"
    swim_frame(sw, ui, dl, 1280.0, 760.0);
    kui_ui::set_test_clock(true, 500.9); // mid-sweep of 1.80s sheen cycle
    swim_frame(sw, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);
    var saw_gradient_sheen = false;
    var sheen_x0: f32 = -9999.0;
    var q_i: i64 = 0;
    while q_i < dl.quads.len {
        if dl.quads[q_i].has_gradient {
            saw_gradient_sheen = true;
            sheen_x0 = dl.quads[q_i].rect.origin.x;
            break;
        }
        q_i += 1;
    }
    assert(saw_gradient_sheen);
    // Advance clock slightly -> sheen sweeps rightward!
    kui_ui::set_test_clock(true, 501.1);
    swim_frame(sw, ui, dl, 1280.0, 760.0);
    var sheen_x1: f32 = -9999.0;
    var q2: i64 = 0;
    while q2 < dl.quads.len {
        if dl.quads[q2].has_gradient {
            sheen_x1 = dl.quads[q2].rect.origin.x;
            break;
        }
        q2 += 1;
    }
    assert(sheen_x1 > sheen_x0 + 5.0);

    // Fire toast via approve_gate, verify visible at +0.5s and auto-expires past +2.6s!
    assert(sw.approve_gate("approve"));
    kui_ui::set_test_clock(true, 501.6);
    swim_frame(sw, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_handoff_swimlanes::toast_eid(base)) >= 0);

    kui_ui::set_test_clock(true, 504.3);
    swim_frame(sw, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_handoff_swimlanes::toast_eid(base)) < 0);

    // Reduced motion via `ui.reduced_motion = true` at mid-sweep timestamp: ZERO continuous RAF & NO sheen gradient!
    kui_ui::set_test_clock(true, 504.5); // (4.5 / 1.8) = 2.5 -> sheen_phase = 0.5
    ui.reduced_motion = true;
    swim_frame(sw, ui, dl, 1280.0, 760.0);
    swim_frame(sw, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);
    var grad_rm = false;
    var r_i: i64 = 0;
    while r_i < dl.quads.len {
        if dl.quads[r_i].has_gradient { grad_rm = true; break; }
        r_i += 1;
    }
    assert(!grad_rm);

    // Reduced motion via global `kui::disabled_motion()`: ZERO continuous RAF!
    ui.reduced_motion = false;
    kui::theme_global_mut().reduced_motion = true;
    defer { kui::theme_global_mut().reduced_motion = false; }
    swim_frame(sw, ui, dl, 1280.0, 760.0);
    swim_frame(sw, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);
}

// 7. Keyboard navigation (`Right`, `Left`, `Down`, `Up`, `Return`, `Space`, `Escape`)
fn test_keyboard_navigation() {
    kui::reset_theme();
    kui_ui::set_test_clock(true, 600.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };
    var sw = kui_handoff_swimlanes::new("kb-test");
    let base = kui_handoff_swimlanes::root_eid("kb-test");

    swim_frame(sw, ui, dl, 1280.0, 760.0);

    // Press Right -> focuses first node ("start")
    press_key(ui, "Right");
    swim_frame(sw, ui, dl, 1280.0, 760.0);
    assert(ui.focused_eid == kui_handoff_swimlanes::node_btn_eid(base, "start"));

    // Press Right again -> moves to column 1 ("plan")
    press_key(ui, "Right");
    swim_frame(sw, ui, dl, 1280.0, 760.0);
    assert(ui.focused_eid == kui_handoff_swimlanes::node_btn_eid(base, "plan"));

    // Press Return -> opens "plan" detail popover!
    press_key(ui, "Return");
    swim_frame(sw, ui, dl, 1280.0, 760.0);
    assert(kui_handoff_swimlanes::selection_eq(sw.selected(), kui_handoff_swimlanes::selection_task("plan")));

    // Press Left while open -> switches popover back to "start"
    press_key(ui, "Left");
    swim_frame(sw, ui, dl, 1280.0, 760.0);
    assert(kui_handoff_swimlanes::selection_eq(sw.selected(), kui_handoff_swimlanes::selection_task("start")));

    // Press Down -> steps vertically to lane 1 ("plan")
    press_key(ui, "Down");
    swim_frame(sw, ui, dl, 1280.0, 760.0);
    assert(kui_handoff_swimlanes::selection_eq(sw.selected(), kui_handoff_swimlanes::selection_task("plan")));

    // Press Up -> steps vertically back to lane 0 ("start")
    press_key(ui, "Up");
    swim_frame(sw, ui, dl, 1280.0, 760.0);
    assert(kui_handoff_swimlanes::selection_eq(sw.selected(), kui_handoff_swimlanes::selection_task("start")));

    // Press Space -> toggles "start" popover closed
    press_key(ui, "Space");
    swim_frame(sw, ui, dl, 1280.0, 760.0);
    assert(!kui_handoff_swimlanes::selection_is_some(sw.selected()));

    // Open again via Return, then dismiss via Escape
    press_key(ui, "Return");
    swim_frame(sw, ui, dl, 1280.0, 760.0);
    assert(kui_handoff_swimlanes::selection_is_some(sw.selected()));
    press_key(ui, "Escape");
    swim_frame(sw, ui, dl, 1280.0, 760.0);
    assert(!kui_handoff_swimlanes::selection_is_some(sw.selected()));
}

// 8. Loading (5 skeleton rows), Empty, Dark theme, EN/ZH localization, & Session-Isolated `demo(ui)`
fn test_loading_empty_dark_locale_and_demo_slots() {
    kui::reset_theme();
    kui_ui::set_test_clock(true, 700.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };

    // Loading state: 5 skeleton rows, requests RAF when motion enabled, silent under reduced motion
    var sw_load = kui_handoff_swimlanes::new("load-test").with_loading(true);
    swim_frame(sw_load, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_handoff_swimlanes::loading_eid(kui_handoff_swimlanes::root_eid("load-test"))) >= 0);
    assert(ui.needs_redraw);
    var skel_row_cnt: i64 = 0;
    var ni: i64 = 0;
    while ni < ui.nodes.len {
        if abs(ui.nodes[ni].layout_bounds.size.height - 56.0) < 0.5 && ui.nodes[ni].style.border_widths.top > 0.5 {
            skel_row_cnt += 1;
        }
        ni += 1;
    }
    assert(skel_row_cnt == 5);

    ui.reduced_motion = true;
    swim_frame(sw_load, ui, dl, 390.0, 760.0);
    assert(!ui.needs_redraw);
    assert_no_horizontal_overflow(ui, 390.0);

    // Empty state (EN & ZH)
    var sw_empty = kui_handoff_swimlanes::new("empty-test").with_empty(true);
    swim_frame(sw_empty, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_handoff_swimlanes::empty_eid(kui_handoff_swimlanes::root_eid("empty-test"))) >= 0);
    assert(dl_has_text(dl, "Nothing to hand over yet"));

    ui.chinese = true;
    swim_frame(sw_empty, ui, dl, 1280.0, 760.0);
    assert(dl_has_text(dl, "暂无泳道交接步骤"));
    ui.chinese = false;

    // Dark theme + Chinese localization via global `kui::set_ui_language(UiLanguage.Chinese)`
    kui::theme_global_mut().mode = kui::ThemeMode.Dark;
    kui::set_ui_language(kui::UiLanguage.Chinese);
    defer {
        kui::reset_theme();
        kui::set_ui_language(kui::UiLanguage.English);
    }
    var sw_zh = kui_handoff_swimlanes::new("zh-dark")
        .with_selected(kui_handoff_swimlanes::selection_task("approve"));
    swim_frame(sw_zh, ui, dl, 1280.0, 760.0);
    assert(dl_has_text(dl, "发布账单精度修复"));
    assert(dl_has_text(dl, "规划智能体"));
    assert(dl_has_text(dl, "待你确认"));
    assert(dl_has_text(dl, "来自"));
    assert(dl_has_text(dl, "移交"));
    assert(dl_has_text(dl, "批准"));
    assert(dl_has_text(dl, "拒绝"));

    // Session-isolated `demo(ui)` across preview slots 0 and 1
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);
    var ui_a = kui_ui::Ui { .. };
    ui_a.reduced_motion = true;
    ui_a.preview_slot = 0;
    var ui_b = kui_ui::Ui { .. };
    ui_b.reduced_motion = true;
    ui_b.preview_slot = 1;

    demo_frame(ui_a, dl, 1280.0, 760.0);
    demo_frame(ui_b, dl, 1280.0, 760.0);

    // Mutate slot 0 by clicking Approve deploy pill -> slot 1 remains completely unaffected!
    let base_a = kui_handoff_swimlanes::root_eid("handoff-swimlanes");
    click_eid(ui_a, kui_handoff_swimlanes::gate_pill_eid(base_a, "approve"));
    demo_frame(ui_a, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui_a, kui_handoff_swimlanes::card_task_eid(base_a, "approve")) >= 0);

    let base_b = kui_handoff_swimlanes::root_eid("handoff-swimlanes-1");
    demo_frame(ui_b, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui_b, kui_handoff_swimlanes::card_task_eid(base_b, "approve")) < 0);
}

fn main() {
    test_rust_unit_swim_graph_places_parallel_branches_and_cuts_cycles_cleanly();
    test_generic_downstream_promotion_and_events();
    test_gate_pill_floating_popover_chains_lane_chips_and_dismiss();
    test_spotlight_dimming_task_visuals_and_tool_marks();
    test_responsive_desktop_and_mobile_zero_overflow();
    test_animations_toast_expiry_and_reduced_motion();
    test_keyboard_navigation();
    test_loading_empty_dark_locale_and_demo_slots();
    print("handoff_swimlanes_test: ALL 8 TESTS PASSED\n");
}
