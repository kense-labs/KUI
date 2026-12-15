// Comprehensive parity tests for KUI `delegate-board` (`DelegateBoard`):
//   1. Direct port of Rust unit tests:
//      - `busy_clock_and_earliest_free_agent_routing_are_accurate` (including `current_minutes` override)
//      - `manual_assign_unassign_and_auto_routing_work` (including typed `DelegateBoardEvent` payloads)
//   2. CRITICAL queue-order append (newly assigned tasks NEVER hijack running spinner slot!) & clean chip unassign
//   3. Real pointer drag-and-drop: unassigned card -> agent card (with live `TaskDragGhost` + drop preview)
//      and queued chip -> unassigned pile (drop highlight + unassignment)
//   4. `+N` overflow hover tooltip popover (`pro_phase` listing extra queued tasks & `~Xm`)
//   5. Full keyboard shortcuts (`1`–`4`, `Up`, `Down`, `Return`, `Space`, `Escape`), `1`–`4` shortcut badges, & focus rings
//   6. `>3` sample tasks (`MAX_TASKS = 32`), conditional Reset/`+ Task` visibility (`!has_unassigned`),
//      dismissible suggestion (no resurrection on unassign!), & scoped Auto switch immediate sync on Reset
//   7. Auto-route `0.92s` timing interval & `reduced_motion` / `disabled_motion` immediate drain
//   8. Custom agents/tasks/title/suggestion, optional `rate_per_min`, `agent_avatar` fallback (no provider),
//      loading skeletons (`228x280` + `460x280`) & empty state (`ProIcon.Users` + `"Load specialist team"` CTA)
//   9. Desktop (`1280x760`) & narrow mobile (`390x760`) responsive stacking with zero horizontal overflow,
//      embeddable `max_w(740)` card (no full-viewport backdrop), Dark theme, EN/ZH (`ui.chinese` & `UiLanguage`),
//      `render(ui, b)` overload, & `demo()` slot isolation.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.delegate_board;

fn board_frame(
    b: kui_delegate_board::DelegateBoard&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = b.render(ui);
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
    let el = kui_delegate_board::demo(ui);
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

fn move_mouse(ui: kui_ui::Ui&, x: f32, y: f32) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x, y: y, .. }, "");
}

fn hover_eid(ui: kui_ui::Ui&, target: u64) {
    let b = ui.bounds_of(target);
    assert(b.size.width > 0.0 && b.size.height > 0.0);
    move_mouse(ui, b.origin.x + b.size.width * 0.5, b.origin.y + b.size.height * 0.5);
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

fn has_clipped_x_ancestor(ui: const kui_ui::Ui&, node_idx: i32) -> bool {
    var cur = ui.nodes[node_idx].parent;
    while cur >= 0 {
        if ui.nodes[cur].style.overflow_x != kui_ui::Overflow.Visible {
            return true;
        }
        cur = ui.nodes[cur].parent;
    }
    false
}

fn assert_no_horizontal_overflow(ui: const kui_ui::Ui&, viewport_w: f32) {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let nd .= ui.nodes[idx];
        if nd.layout_bounds.size.width > 0.0
            && nd.layout_bounds.size.height > 0.0
            && !has_clipped_x_ancestor(ui, idx as i32)
        {
            let right_edge = nd.layout_bounds.origin.x + nd.layout_bounds.size.width;
            assert(nd.layout_bounds.origin.x >= -2.5);
            assert(right_edge <= viewport_w + 2.5);
        }
        idx += 1;
    }
}

// 1. Direct port of Rust `busy_clock_and_earliest_free_agent_routing_are_accurate`
fn test_busy_clock_and_earliest_free_agent_routing_are_accurate() {
    assert(kui_delegate_board::format_busy_clock(7, 57, 6) == "08:03");
    assert(kui_delegate_board::format_busy_clock(7, 57, 12) == "08:09");
    assert(kui_delegate_board::format_busy_clock(7, 57, 42) == "08:39");
    assert(kui_delegate_board::format_busy_clock(23, 55, 10) == "00:05");
    assert(kui_delegate_board::format_busy_clock(0, 0, 5) == "00:05");

    let agents = kui_delegate_board::default_agents();
    let tasks = kui_delegate_board::default_tasks();

    // Verify `agent_busy_minutes` exact calculations on defaults
    assert(kui_delegate_board::agent_busy_minutes(agents[0], tasks) == 6);  // researcher
    assert(kui_delegate_board::agent_busy_minutes(agents[1], tasks) == 12); // writer
    assert(kui_delegate_board::agent_busy_minutes(agents[2], tasks) == 22); // coder (8 + 14)
    assert(kui_delegate_board::agent_busy_minutes(agents[3], tasks) == 0);  // ops

    // Ops has 0 busy minutes so it frees up earliest
    let has_best, best_id = kui_delegate_board::earliest_free_agent_id(agents, tasks);
    assert(has_best && best_id == "ops");

    // Verify `agent.current_minutes` override is honored BOTH with assigned tasks and when empty!
    let custom_ag_override = kui_delegate_board::agent_new("a1", "Alpha").with_current_minutes(5);
    let custom_ag_plain = kui_delegate_board::agent_new("a2", "Beta");
    var custom_tasks: kui_delegate_board::DelegateTask[..4] = [];
    // Even with zero tasks, current_minutes override is returned
    assert(kui_delegate_board::agent_busy_minutes(custom_ag_override, custom_tasks) == 5);
    assert(kui_delegate_board::agent_busy_minutes(custom_ag_plain, custom_tasks) == 0);

    custom_tasks.push(kui_delegate_board::task_new("k1", "First", 30).with_agent("a1"));
    custom_tasks.push(kui_delegate_board::task_new("k2", "Second", 11).with_agent("a1"));
    custom_tasks.push(kui_delegate_board::task_new("k3", "Beta First", 19).with_agent("a2"));
    // a1 uses current_minutes (5) for first task + 11 for second = 16 (NOT 30 + 11 = 41!)
    assert(kui_delegate_board::agent_busy_minutes(custom_ag_override, custom_tasks) == 16);
    // a2 has no current_minutes override, so uses first task estimate (19)
    assert(kui_delegate_board::agent_busy_minutes(custom_ag_plain, custom_tasks) == 19);

    // Empty agent list returns false cleanly
    var no_agents: kui_delegate_board::DelegateAgent[..2] = [];
    let none_ok, _ = kui_delegate_board::earliest_free_agent_id(no_agents, custom_tasks);
    assert(!none_ok);
}

// 2. Direct port of Rust `manual_assign_unassign_and_auto_routing_work` + Event payloads
fn test_manual_assign_unassign_and_auto_routing_work() {
    kui::reset_theme();
    kui_ui::set_test_clock(true, 10.0);
    defer kui_ui::set_test_clock(false);

    var b = kui_delegate_board::new("test-delegate-board");
    assert(b.unassigned_count() == 4);
    assert(b.mode() == kui_delegate_board::DelegateMode.Manual);

    assert(b.assign_task("t-flaky", "coder"));
    assert(b.unassigned_count() == 3);
    // Assigning to same agent is a no-op returning false
    assert(!b.assign_task("t-flaky", "coder"));

    // Unassigning returns task back to Unassigned pile (at end of tasks list)
    assert(b.assign_task("t-flaky", ""));
    assert(b.unassigned_count() == 4);

    // Routing next auto picks `ops` (0m busy) for first unassigned task (`t-churn`!)
    assert(b.route_next_auto());
    let tasks_after = b.tasks();
    let churn_idx = kui_delegate_board::find_task_idx(tasks_after, "t-churn");
    assert(churn_idx >= 0);
    assert(tasks_after[churn_idx].has_agent_id && tasks_after[churn_idx].agent_id == "ops");

    // Next auto picks `researcher` (6m busy < writer 12m < ops 15m < coder 22m) for `t-pricing`
    assert(b.route_next_auto());
    let tasks_after2 = b.tasks();
    let pricing_idx = kui_delegate_board::find_task_idx(tasks_after2, "t-pricing");
    assert(pricing_idx >= 0);
    assert(tasks_after2[pricing_idx].has_agent_id && tasks_after2[pricing_idx].agent_id == "researcher");

    // Verify drained events carry exact payloads in order
    let evs = b.drain_events();
    assert(evs.len == 4);
    match evs[0] {
        Assigned a => { assert(a.task_id == "t-flaky" && a.has_agent_id && a.agent_id == "coder"); },
        _ => { assert(false); },
    }
    match evs[1] {
        Assigned a => { assert(a.task_id == "t-flaky" && !a.has_agent_id && a.agent_id == ""); },
        _ => { assert(false); },
    }
    match evs[2] {
        Assigned a => { assert(a.task_id == "t-churn" && a.has_agent_id && a.agent_id == "ops"); },
        _ => { assert(false); },
    }
    match evs[3] {
        Assigned a => { assert(a.task_id == "t-pricing" && a.has_agent_id && a.agent_id == "researcher"); },
        _ => { assert(false); },
    }
    assert(b.drain_events().len == 0);
}

// 3. CRITICAL Queue-Order Append (never hijacking running spinner slot!) & Clean Queued Chip Unassign
fn test_queue_order_append_and_clean_chip_unassign() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 20.0);
    defer kui_ui::set_test_clock(false);

    var b = kui_delegate_board::new("queue-order-board");
    let base = kui_delegate_board::root_eid("queue-order-board");
    board_frame(b, ui, dl, 1280.0, 760.0);

    // Initial suggestion preview on Coder: +$1.20 and +20m until 08:39, total spend $2.16
    assert(kui_ui::drawlist_has_text(dl, "$2.16"));
    assert(kui_ui::drawlist_has_text(dl, "+$1.20"));
    assert(kui_ui::drawlist_has_text(dl, "+20m until 08:39"));
    assert(find_node_by_eid(ui, kui_delegate_board::qchip_eid(base, "c-auth")) < 0);
    assert(find_node_by_eid(ui, kui_delegate_board::qchip_eid(base, "c-stripe")) >= 0);

    // Click full Coder card (even near its bottom-right area) to accept suggestion `t-flaky -> coder`
    let coder_bounds = ui.bounds_of(kui_delegate_board::agent_row_eid(base, "coder"));
    assert(coder_bounds.size.width > 200.0 && coder_bounds.size.height > 60.0);
    click_at(ui, coder_bounds.origin.x + coder_bounds.size.width - 14.0, coder_bounds.origin.y + coder_bounds.size.height - 10.0);
    board_frame(b, ui, dl, 1280.0, 760.0);

    // Verify `t-flaky` was APPENDED after `c-auth` and `c-stripe`, NEVER hijacking `q_idx == 0`!
    let coder_tasks = kui_delegate_board::collect_agent_task_indices(b.tasks(), "coder");
    assert(coder_tasks.len == 3);
    assert(b.tasks()[coder_tasks[0]].id == "c-auth");
    assert(b.tasks()[coder_tasks[1]].id == "c-stripe");
    assert(b.tasks()[coder_tasks[2]].id == "t-flaky");

    // Running chip `c-auth` is NOT a clickable qchip; `c-stripe` and `t-flaky` ARE clickable qchips!
    assert(find_node_by_eid(ui, kui_delegate_board::qchip_eid(base, "c-auth")) < 0);
    assert(find_node_by_eid(ui, kui_delegate_board::qchip_eid(base, "c-stripe")) >= 0);
    assert(find_node_by_eid(ui, kui_delegate_board::qchip_eid(base, "t-flaky")) >= 0);
    assert(!b.has_suggestion);

    // Click queued chip `t-flaky` -> cleanly unassigns WITHOUT picking it and WITHOUT resurrecting suggestion!
    click_eid(ui, kui_delegate_board::qchip_eid(base, "t-flaky"));
    board_frame(b, ui, dl, 1280.0, 760.0);
    assert(b.unassigned_count() == 4);
    assert(!b.has_picked_task);
    assert(!b.has_suggestion);
    assert(find_node_by_eid(ui, kui_delegate_board::utask_eid(base, "t-flaky")) >= 0);
    // Suggestion preview `+$1.20` must NOT resurrect!
    kui_ui::advance_test_clock(0.35);
    board_frame(b, ui, dl, 1280.0, 760.0);
    assert(!kui_ui::drawlist_has_text(dl, "+$1.20"));
}

// 4. Real Pointer Drag-and-Drop (Unassigned Card -> Agent Card, Queued Chip -> Unassigned Pile)
fn test_pointer_drag_and_drop_assign_and_unassign() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 30.0);
    defer kui_ui::set_test_clock(false);

    var b = kui_delegate_board::new("dnd-board");
    let base = kui_delegate_board::root_eid("dnd-board");
    board_frame(b, ui, dl, 1280.0, 760.0);

    let churn_box = ui.bounds_of(kui_delegate_board::utask_eid(base, "t-churn"));
    let writer_box = ui.bounds_of(kui_delegate_board::agent_row_eid(base, "writer"));
    let pile_box = ui.bounds_of(kui_delegate_board::unassigned_pile_eid(base));
    assert(churn_box.size.width > 100.0 && writer_box.size.width > 100.0 && pile_box.size.width > 100.0);

    let sx = churn_box.origin.x + churn_box.size.width * 0.5;
    let sy = churn_box.origin.y + churn_box.size.height * 0.5;
    let tx = writer_box.origin.x + writer_box.size.width * 0.5;
    let ty = writer_box.origin.y + writer_box.size.height * 0.5;

    // Frame A: MouseDown on `t-churn`
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: sx, y: sy, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: sx, y: sy, button: 1, clicks: 1, .. }, "");
    board_frame(b, ui, dl, 1280.0, 760.0);
    assert(b.drag.active && !b.drag.dragging);
    assert(find_node_by_eid(ui, kui_delegate_board::drag_ghost_eid(base)) < 0);

    // Frame B: Drag over Writer -> live floating ghost + Writer drop highlight & timeline preview!
    move_mouse(ui, tx, ty);
    board_frame(b, ui, dl, 1280.0, 760.0);
    assert(b.drag.dragging);
    assert(b.drag.over_agent_idx == 1);
    let ghost_idx = find_node_by_eid(ui, kui_delegate_board::drag_ghost_eid(base));
    assert(ghost_idx >= 0);
    assert(kui_ui::drawlist_has_text(dl, "~15m"));
    assert(kui_ui::drawlist_has_text(dl, "+$0.45"));
    let writer_nd = find_node_by_eid(ui, kui_delegate_board::agent_row_eid(base, "writer"));
    assert(writer_nd >= 0 && ui.nodes[writer_nd].style.selected);
    // Advance past 180ms `pro_swap_label` glide so updated badge renders at full opacity
    kui_ui::advance_test_clock(0.22);
    board_frame(b, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "+15m until 08:24"));

    // Frame C: Release MouseUp over Writer -> drops & assigns `t-churn` to Writer after `w-notes`!
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: tx, y: ty, button: 1, clicks: 1, .. }, "");
    board_frame(b, ui, dl, 1280.0, 760.0);
    assert(!b.drag.active && !b.drag.dragging);
    assert(find_node_by_eid(ui, kui_delegate_board::drag_ghost_eid(base)) < 0);
    assert(b.unassigned_count() == 3);
    let writer_tasks = kui_delegate_board::collect_agent_task_indices(b.tasks(), "writer");
    assert(writer_tasks.len == 2);
    assert(b.tasks()[writer_tasks[0]].id == "w-notes");
    assert(b.tasks()[writer_tasks[1]].id == "t-churn");

    // Now drag queued chip `qchip-t-churn` back onto the Unassigned pile!
    let qchip_box = ui.bounds_of(kui_delegate_board::qchip_eid(base, "t-churn"));
    assert(qchip_box.size.width > 30.0 && qchip_box.size.height > 15.0);
    let qx = qchip_box.origin.x + qchip_box.size.width * 0.5;
    let qy = qchip_box.origin.y + qchip_box.size.height * 0.5;
    let px = pile_box.origin.x + pile_box.size.width * 0.5;
    let py = pile_box.origin.y + pile_box.size.height * 0.5;

    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: qx, y: qy, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: qx, y: qy, button: 1, clicks: 1, .. }, "");
    board_frame(b, ui, dl, 1280.0, 760.0);

    move_mouse(ui, px, py);
    board_frame(b, ui, dl, 1280.0, 760.0);
    assert(b.drag.dragging && b.drag.over_pile);
    assert(find_node_by_eid(ui, kui_delegate_board::drag_ghost_eid(base)) >= 0);
    let pile_nd = find_node_by_eid(ui, kui_delegate_board::unassigned_pile_eid(base));
    assert(pile_nd >= 0 && ui.nodes[pile_nd].style.border_widths.top == 1.0);

    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: px, y: py, button: 1, clicks: 1, .. }, "");
    board_frame(b, ui, dl, 1280.0, 760.0);
    assert(!b.drag.dragging);
    assert(b.unassigned_count() == 4);
    let ci = kui_delegate_board::find_task_idx(b.tasks(), "t-churn");
    assert(ci >= 0 && !b.tasks()[ci].has_agent_id);

    // Also drag queued chip `c-stripe` directly from Coder to Researcher -> appends after `r-scan`!
    let stripe_box = ui.bounds_of(kui_delegate_board::qchip_eid(base, "c-stripe"));
    let res_box = ui.bounds_of(kui_delegate_board::agent_row_eid(base, "researcher"));
    let csx = stripe_box.origin.x + stripe_box.size.width * 0.5;
    let csy = stripe_box.origin.y + stripe_box.size.height * 0.5;
    let rx = res_box.origin.x + res_box.size.width * 0.5;
    let ry = res_box.origin.y + res_box.size.height * 0.5;

    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: csx, y: csy, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: csx, y: csy, button: 1, clicks: 1, .. }, "");
    board_frame(b, ui, dl, 1280.0, 760.0);
    move_mouse(ui, rx, ry);
    board_frame(b, ui, dl, 1280.0, 760.0);
    assert(b.drag.dragging && b.drag.over_agent_idx == 0);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: rx, y: ry, button: 1, clicks: 1, .. }, "");
    board_frame(b, ui, dl, 1280.0, 760.0);
    let res_tasks = kui_delegate_board::collect_agent_task_indices(b.tasks(), "researcher");
    assert(res_tasks.len == 2);
    assert(b.tasks()[res_tasks[0]].id == "r-scan");
    assert(b.tasks()[res_tasks[1]].id == "c-stripe");
}

// 5. `+N` Overflow Hover Tooltip Popover (`pro_phase`)
fn test_overflow_hover_popover() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 40.0);
    defer kui_ui::set_test_clock(false);

    var b = kui_delegate_board::new("overflow-board");
    let base = kui_delegate_board::root_eid("overflow-board");
    // Assign 3 more tasks to Coder (already has c-auth + c-stripe -> total 5 -> 3 visible + `+2`)
    assert(b.assign_task("t-flaky", "coder"));
    assert(b.assign_task("t-churn", "coder"));
    assert(b.assign_task("t-pricing", "coder"));
    board_frame(b, ui, dl, 1280.0, 760.0);

    let more_id = kui_delegate_board::more_eid(base, "coder");
    assert(find_node_by_eid(ui, more_id) >= 0);
    assert(kui_ui::drawlist_has_text(dl, "+2"));
    assert(find_node_by_eid(ui, kui_delegate_board::more_popover_card_eid(base, "coder")) < 0);

    // Hover `+2` -> popover enters via `pro_phase` and lists both extra tasks (`Summarize churn calls ~15m`, `Update pricing page ~10m`)
    hover_eid(ui, more_id);
    board_frame(b, ui, dl, 1280.0, 760.0);
    assert(b.has_hovered_overflow && b.hovered_overflow_agent == "coder");
    assert(find_node_by_eid(ui, kui_delegate_board::more_popover_card_eid(base, "coder")) >= 0);
    assert(ui.needs_redraw);
    kui_ui::advance_test_clock(0.22);
    board_frame(b, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Summarize churn calls"));
    assert(kui_ui::drawlist_has_text(dl, "~15m"));
    assert(kui_ui::drawlist_has_text(dl, "Update pricing page"));
    assert(kui_ui::drawlist_has_text(dl, "~10m"));

    // Move pointer away -> popover fades out cleanly
    move_mouse(ui, 10.0, 10.0);
    board_frame(b, ui, dl, 1280.0, 760.0);
    assert(!b.has_hovered_overflow);
    kui_ui::advance_test_clock(0.25);
    board_frame(b, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_delegate_board::more_popover_card_eid(base, "coder")) < 0);

    // Narrow mobile 390x760: hovering `+2` keeps popover inside viewport with zero horizontal overflow
    board_frame(b, ui, dl, 390.0, 760.0);
    hover_eid(ui, more_id);
    board_frame(b, ui, dl, 390.0, 760.0);
    kui_ui::advance_test_clock(0.22);
    board_frame(b, ui, dl, 390.0, 760.0);
    assert(find_node_by_eid(ui, kui_delegate_board::more_popover_card_eid(base, "coder")) >= 0);
    assert_no_horizontal_overflow(ui, 390.0);
}

// 6. Keyboard Shortcuts (`1`–`4`, `Up`, `Down`, `Return`, `Space`, `Escape`), Shortcut Badges & Focus Rings
fn test_keyboard_shortcuts_badges_and_focus_rings() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 50.0);
    defer kui_ui::set_test_clock(false);

    var b = kui_delegate_board::new("kbd-board");
    let base = kui_delegate_board::root_eid("kbd-board");
    board_frame(b, ui, dl, 1280.0, 760.0);

    // Before picking a task, shortcut badges 1..4 are NOT shown
    assert(find_node_by_eid(ui, kui_delegate_board::shortcut_badge_eid(base, 0)) < 0);
    // Focus rings exist on interactive cards and auto switch
    let ut_nd = find_node_by_eid(ui, kui_delegate_board::utask_eid(base, "t-pricing"));
    let ag_nd = find_node_by_eid(ui, kui_delegate_board::agent_row_eid(base, "researcher"));
    let sw_nd = find_node_by_eid(ui, kui_delegate_board::auto_switch_eid(base));
    assert(ut_nd >= 0 && ui.nodes[ut_nd].style.has_focus_ring);
    assert(ag_nd >= 0 && ui.nodes[ag_nd].style.has_focus_ring);
    assert(sw_nd >= 0 && ui.nodes[sw_nd].style.has_focus_ring);

    // Click `t-pricing` to pick it -> badges 1..4 appear, hovered_agent_idx starts at 0
    click_eid(ui, kui_delegate_board::utask_eid(base, "t-pricing"));
    board_frame(b, ui, dl, 1280.0, 760.0);
    assert(b.has_picked_task && b.picked_task_id == "t-pricing");
    assert(b.hovered_agent_idx == 0);
    assert(find_node_by_eid(ui, kui_delegate_board::shortcut_badge_eid(base, 0)) >= 0);
    assert(find_node_by_eid(ui, kui_delegate_board::shortcut_badge_eid(base, 3)) >= 0);
    assert(kui_ui::drawlist_has_text(dl, "Drag onto an agent, click an agent card, or press 1–4"));

    // Down -> 1 (Writer), Up -> 0 (Researcher), Up -> 3 (Ops wrap)
    press_key(ui, "Down");
    board_frame(b, ui, dl, 1280.0, 760.0);
    assert(b.hovered_agent_idx == 1);
    press_key(ui, "Up");
    board_frame(b, ui, dl, 1280.0, 760.0);
    assert(b.hovered_agent_idx == 0);
    press_key(ui, "Up");
    board_frame(b, ui, dl, 1280.0, 760.0);
    assert(b.hovered_agent_idx == 3);

    // Return assigns `t-pricing` to Ops (idx 3) and advances picked_task_id to `t-flaky`
    press_key(ui, "Return");
    board_frame(b, ui, dl, 1280.0, 760.0);
    let p_idx = kui_delegate_board::find_task_idx(b.tasks(), "t-pricing");
    assert(p_idx >= 0 && b.tasks()[p_idx].has_agent_id && b.tasks()[p_idx].agent_id == "ops");
    assert(b.has_picked_task && b.picked_task_id == "t-flaky");

    // Space assigns `t-flaky` to Ops (idx 3) and advances picked_task_id to `t-churn`
    press_key(ui, "Space");
    board_frame(b, ui, dl, 1280.0, 760.0);
    let f_idx = kui_delegate_board::find_task_idx(b.tasks(), "t-flaky");
    assert(f_idx >= 0 && b.tasks()[f_idx].has_agent_id && b.tasks()[f_idx].agent_id == "ops");
    assert(b.has_picked_task && b.picked_task_id == "t-churn");

    // Digit `2` assigns `t-churn` directly to Writer (idx 1) and advances picked_task_id to `t-crm`
    press_key(ui, "2");
    board_frame(b, ui, dl, 1280.0, 760.0);
    let c_idx = kui_delegate_board::find_task_idx(b.tasks(), "t-churn");
    assert(c_idx >= 0 && b.tasks()[c_idx].has_agent_id && b.tasks()[c_idx].agent_id == "writer");
    assert(b.has_picked_task && b.picked_task_id == "t-crm");

    // Escape clears pick, hides shortcut badges, clears suggestion
    press_key(ui, "Escape");
    board_frame(b, ui, dl, 1280.0, 760.0);
    assert(!b.has_picked_task);
    assert(!b.has_suggestion);
    assert(find_node_by_eid(ui, kui_delegate_board::shortcut_badge_eid(base, 0)) < 0);
}

// 7. `>3` Sample Tasks (`MAX_TASKS = 32`), Conditional Reset/`+ Task`, Dismissible Suggestion, & Scoped Switch Reset Sync
fn test_sample_tasks_above_three_dismissible_suggestion_and_scoped_switch_reset() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    ui.reduced_motion = true;
    kui_ui::set_test_clock(true, 60.0);
    defer kui_ui::set_test_clock(false);

    var b = kui_delegate_board::new("board-alpha");
    let base = kui_delegate_board::root_eid("board-alpha");
    let other_base = kui_delegate_board::root_eid("board-beta");
    // Switch IDs are strictly scoped by board id
    assert(kui_delegate_board::auto_switch_eid(base) != kui_delegate_board::auto_switch_eid(other_base));

    board_frame(b, ui, dl, 1280.0, 760.0);

    // When unassigned tasks exist, Reset and `+ Task` MUST NOT be shown (1:1 Rust `!has_unassigned`)
    assert(find_node_by_eid(ui, kui_delegate_board::reset_board_btn_eid(base)) < 0);
    assert(find_node_by_eid(ui, kui_delegate_board::add_task_btn_eid(base)) < 0);

    // Dismiss suggestion by clicking `t-flaky` twice
    click_eid(ui, kui_delegate_board::utask_eid(base, "t-flaky"));
    board_frame(b, ui, dl, 1280.0, 760.0);
    assert(b.has_picked_task);
    click_eid(ui, kui_delegate_board::utask_eid(base, "t-flaky"));
    board_frame(b, ui, dl, 1280.0, 760.0);
    assert(!b.has_picked_task && !b.has_suggestion);
    assert(!kui_ui::drawlist_has_text(dl, "+$1.20"));

    // Toggle Auto under reduced_motion -> routes all 4 unassigned tasks immediately!
    click_eid(ui, kui_delegate_board::auto_switch_eid(base));
    board_frame(b, ui, dl, 1280.0, 760.0);
    assert(b.mode() == kui_delegate_board::DelegateMode.Auto);
    assert(b.unassigned_count() == 0);
    assert(kui_ui::drawlist_has_text(dl, "All tasks handed off"));
    // NOW Reset & `+ Task` appear!
    assert(find_node_by_eid(ui, kui_delegate_board::reset_board_btn_eid(base)) >= 0);
    assert(find_node_by_eid(ui, kui_delegate_board::add_task_btn_eid(base)) >= 0);
    let sw_on = find_node_by_eid(ui, kui_delegate_board::auto_switch_eid(base));
    assert(sw_on >= 0 && ui.nodes[sw_on].style.checked);

    // Click `+ Task` 5 times (>3!) verifying cap of 3 is lifted
    let _ = b.drain_events();
    var added: i64 = 0;
    while added < 5 {
        click_eid(ui, kui_delegate_board::add_task_btn_eid(base));
        board_frame(b, ui, dl, 1280.0, 760.0);
        added += 1;
    }
    assert(b.tasks().len == 13); // 8 initial + 5 added
    let add_evs = b.drain_events();
    var task_added_cnt: i64 = 0;
    var ei: i64 = 0;
    while ei < add_evs.len {
        match add_evs[ei] {
            TaskAdded _ => { task_added_cnt += 1; },
            _ => {},
        }
        ei += 1;
    }
    assert(task_added_cnt == 5);

    // Click Reset -> restores 8 initial tasks, Manual mode, AND Auto switch syncs to `checked == false` ON THE SAME FRAME!
    click_eid(ui, kui_delegate_board::reset_board_btn_eid(base));
    board_frame(b, ui, dl, 1280.0, 760.0);
    assert(b.tasks().len == 8);
    assert(b.unassigned_count() == 4);
    assert(b.mode() == kui_delegate_board::DelegateMode.Manual);
    let sw_off = find_node_by_eid(ui, kui_delegate_board::auto_switch_eid(base));
    assert(sw_off >= 0 && !ui.nodes[sw_off].style.checked);
    assert(b.has_suggestion);
    let reset_evs = b.drain_events();
    assert(reset_evs.len == 1);
    match reset_evs[0] {
        Reset => {},
        _ => { assert(false); },
    }
}

// 8. Auto-Route `0.92s` Interval & Reduced Motion Timing
fn test_auto_route_interval_092_and_reduced_motion() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var b = kui_delegate_board::new("auto-timer-board");
    let base = kui_delegate_board::root_eid("auto-timer-board");
    board_frame(b, ui, dl, 1280.0, 760.0);

    // Toggle Auto at t=100.0 (motion enabled)
    click_eid(ui, kui_delegate_board::auto_switch_eid(base));
    board_frame(b, ui, dl, 1280.0, 760.0);
    assert(b.mode() == kui_delegate_board::DelegateMode.Auto);
    assert(b.unassigned_count() == 4);
    assert(ui.needs_redraw);
    assert(kui_ui::drawlist_has_text(dl, "Auto-routing tasks to whichever agent frees up earliest…"));

    // At +0.86s (< 0.92s), must NOT route early!
    kui_ui::advance_test_clock(0.86);
    board_frame(b, ui, dl, 1280.0, 760.0);
    assert(b.unassigned_count() == 4);

    // At +0.92s total -> routes 1st task (`t-flaky` -> `ops`)
    kui_ui::advance_test_clock(0.06);
    board_frame(b, ui, dl, 1280.0, 760.0);
    assert(b.unassigned_count() == 3);
    let fl_idx = kui_delegate_board::find_task_idx(b.tasks(), "t-flaky");
    assert(fl_idx >= 0 && b.tasks()[fl_idx].agent_id == "ops");

    // Next +0.92s -> routes 2nd task (`t-churn` -> `researcher`)
    kui_ui::advance_test_clock(0.92);
    board_frame(b, ui, dl, 1280.0, 760.0);
    assert(b.unassigned_count() == 2);
    let ch_idx = kui_delegate_board::find_task_idx(b.tasks(), "t-churn");
    assert(ch_idx >= 0 && b.tasks()[ch_idx].agent_id == "researcher");

    // Enabling reduced_motion drains remaining 2 tasks immediately on next frame!
    ui.reduced_motion = true;
    board_frame(b, ui, dl, 1280.0, 760.0);
    assert(b.unassigned_count() == 0);
}

// 9. Custom Agents/Tasks/Title/Suggestion, Optional `rate_per_min`, `agent_avatar` Fallback, Loading & Empty States
fn test_custom_data_loading_and_empty_states() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 120.0);
    defer kui_ui::set_test_clock(false);

    // Custom agents WITHOUT provider (exercises `agent_avatar` fallback) and WITHOUT `rate_per_min`
    var custom_agents: kui_delegate_board::DelegateAgent[..4] = [];
    custom_agents.push(
        kui_delegate_board::agent_new("qa", "QA Sentinel")
            .with_model("Sentinel-1")
            .with_current_minutes(4),
    );
    custom_agents.push(
        kui_delegate_board::agent_new("sec", "SecBot")
            .with_model("Audit-v2")
            .with_rate(0.05),
    );
    var custom_tasks: kui_delegate_board::DelegateTask[..4] = [];
    custom_tasks.push(kui_delegate_board::task_new("ct-1", "Verify OAuth PKCE", 12));
    custom_tasks.push(kui_delegate_board::task_new("ct-2", "Smoke test webhooks", 7).with_agent("qa"));

    var cb = kui_delegate_board::new("custom-board")
        .with_title("Release Dispatch")
        .with_agents(custom_agents)
        .with_tasks(custom_tasks)
        .with_suggestion(kui_delegate_board::suggestion_new("ct-1", "sec"));

    board_frame(cb, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Release Dispatch"));
    assert(kui_ui::drawlist_has_text(dl, "QA Sentinel"));
    assert(kui_ui::drawlist_has_text(dl, "SecBot"));
    assert(kui_ui::drawlist_has_text(dl, "Verify OAuth PKCE"));
    assert(kui_ui::drawlist_has_text(dl, "Smoke test webhooks"));
    assert(kui_ui::drawlist_has_text(dl, "+$0.60")); // 12 * 0.05
    assert(!kui_ui::drawlist_has_text(dl, "Researcher")); // NEVER overwritten by defaults!
    assert(kui_delegate_board::agent_busy_minutes(cb.agents()[0], cb.tasks()) == 4); // honors current_minutes=4

    // Loading state: renders 228x280 + 460x280 skeleton bars with header visible
    var lb = kui_delegate_board::new("loading-board").with_loading(true);
    let lbase = kui_delegate_board::root_eid("loading-board");
    board_frame(lb, ui, dl, 1280.0, 760.0);
    let lnode = find_node_by_eid(ui, kui_delegate_board::loading_eid(lbase));
    assert(lnode >= 0);
    let sk0 = ui.nodes[lnode].first_child;
    assert(sk0 >= 0);
    let sk1 = ui.nodes[sk0].next_sibling;
    assert(sk1 >= 0);
    assert(abs(ui.nodes[sk0].layout_bounds.size.width - 228.0) < 1.0);
    assert(abs(ui.nodes[sk0].layout_bounds.size.height - 280.0) < 1.0);
    assert(abs(ui.nodes[sk1].layout_bounds.size.width - 460.0) < 1.0);
    assert(abs(ui.nodes[sk1].layout_bounds.size.height - 280.0) < 1.0);
    assert(kui_ui::drawlist_has_text(dl, "Delegate"));
    assert(!kui_ui::drawlist_has_text(dl, "Unassigned"));
    assert(ui.needs_redraw);
    assert_no_horizontal_overflow(ui, 1280.0);
    // Loading state on mobile 390x760 has zero overflow
    board_frame(lb, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);

    // Empty state via empty agents slice (`with_agents([])`) also shows empty CTA
    var zero_agents: kui_delegate_board::DelegateAgent[..2] = [];
    var zb = kui_delegate_board::new("zero-agents-board").with_agents(zero_agents);
    let zbase = kui_delegate_board::root_eid("zero-agents-board");
    board_frame(zb, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_delegate_board::empty_eid(zbase)) >= 0);
    assert(kui_ui::drawlist_has_text(dl, "No agents available"));

    // Empty state: renders `ProIcon.Users`, `"No agents available"`, `"Load specialist team"` CTA
    var eb = kui_delegate_board::new("empty-board").with_empty(true);
    let ebase = kui_delegate_board::root_eid("empty-board");
    board_frame(eb, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_delegate_board::empty_eid(ebase)) >= 0);
    assert(kui_ui::drawlist_has_text(dl, "No agents available"));
    assert(kui_ui::drawlist_has_text(dl, "Load specialist team"));

    // Clicking `"Load specialist team"` populates default team & exits empty state!
    click_eid(ui, kui_delegate_board::seed_delegate_eid(ebase));
    board_frame(eb, ui, dl, 1280.0, 760.0);
    assert(!eb.empty);
    assert(eb.agents().len == 4);
    assert(eb.tasks().len == 8);
    assert(kui_ui::drawlist_has_text(dl, "Researcher"));
    assert(kui_ui::drawlist_has_text(dl, "Fix flaky checkout test"));
}

// 10. Desktop (`1280x760`) & Mobile (`390x760`) Responsive Layout, Embeddable Card, Dark Theme, EN/ZH & `demo()` Isolation
fn test_responsive_layout_dark_en_zh_and_demo_isolation() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 150.0);
    defer kui_ui::set_test_clock(false);

    var b = kui_delegate_board::new("resp-board");
    let base = kui_delegate_board::root_eid("resp-board");

    // Desktop 1280x760: embeddable card max_w(740), side-by-side layout, zero horizontal overflow
    board_frame(b, ui, dl, 1280.0, 760.0);
    let card_b = ui.bounds_of(kui_delegate_board::card_eid(base));
    let pile_b = ui.bounds_of(kui_delegate_board::unassigned_pile_eid(base));
    let ag0_b = ui.bounds_of(kui_delegate_board::agent_row_eid(base, "researcher"));
    assert(card_b.size.width <= 740.5 && card_b.size.width >= 735.0);
    // Embeddable container does NOT fill entire viewport height like a full-page backdrop
    assert(card_b.size.height < 720.0);
    assert(abs(pile_b.size.width - 236.0) < 1.5);
    assert(ag0_b.origin.x > pile_b.origin.x + pile_b.size.width - 1.0);
    assert_no_horizontal_overflow(ui, 1280.0);

    // Narrow mobile 390x760: vertical stack (agents below pile) with ZERO horizontal overflow!
    board_frame(b, ui, dl, 390.0, 760.0);
    let m_pile = ui.bounds_of(kui_delegate_board::unassigned_pile_eid(base));
    let m_ag0 = ui.bounds_of(kui_delegate_board::agent_row_eid(base, "researcher"));
    assert(m_ag0.origin.y >= m_pile.origin.y + m_pile.size.height - 1.0);
    assert_no_horizontal_overflow(ui, 390.0);

    // Chinese via `UiLanguage.Chinese` global (with `ui.chinese == false`!) + Dark theme on mobile 390x760
    kui::set_ui_language(kui::UiLanguage.Chinese);
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::sync_theme_to_ui(ui);
    board_frame(b, ui, dl, 390.0, 760.0);
    kui_ui::advance_test_clock(0.22);
    board_frame(b, ui, dl, 390.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "任务委派看板"));
    assert(kui_ui::drawlist_has_text(dl, "待分配"));
    assert(kui_ui::drawlist_has_text(dl, "智能体队列"));
    assert(kui_ui::drawlist_has_text(dl, "自动指派"));
    assert(kui_ui::drawlist_has_text(dl, "研究智能体"));
    assert(kui_ui::drawlist_has_text(dl, "修复偶发失败的结账单测"));
    assert(kui_ui::drawlist_has_text(dl, "忙至 08:03"));
    assert_no_horizontal_overflow(ui, 390.0);

    // Chinese via `ui.chinese = true` (with `UiLanguage.English`) on desktop 1280x760
    kui::set_ui_language(kui::UiLanguage.English);
    ui.chinese = true;
    board_frame(b, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "任务委派看板"));
    assert(kui_ui::drawlist_has_text(dl, "队列预计费用"));
    assert(kui_ui::drawlist_has_text(dl, "空闲"));
    assert_no_horizontal_overflow(ui, 1280.0);

    // Reset theme/language and verify `render(ui, b)` compatibility overload
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);
    ui.chinese = false;
    kui::sync_theme_to_ui(ui);
    ui.begin_frame(1280.0, 760.0);
    let alt_el = kui_delegate_board::render(ui, b);
    let root = kui_ui::div(ui).size_full().child(alt_el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "Delegate"));

    // Verify `demo(ui)` preview slot isolation across two Ui sessions
    var ui_a = kui_ui::Ui { .. };
    var ui_b = kui_ui::Ui { .. };
    kui::init(ui_a);
    kui::init(ui_b);
    ui_a.preview_slot = 1;
    ui_b.preview_slot = 2;
    ui_a.reduced_motion = true;
    ui_b.reduced_motion = true;

    demo_frame(ui_a, dl, 1280.0, 760.0);
    demo_frame(ui_b, dl, 1280.0, 760.0);
    let slot1_base = kui_delegate_board::root_eid("delegate-board-1");
    click_eid(ui_a, kui_delegate_board::auto_switch_eid(slot1_base));
    demo_frame(ui_a, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "All tasks handed off"));

    // Slot 2 stays untouched in Manual mode with 4 unassigned tasks!
    demo_frame(ui_b, dl, 1280.0, 760.0);
    assert(!kui_ui::drawlist_has_text(dl, "All tasks handed off"));
    assert(kui_ui::drawlist_has_text(dl, "Fix flaky checkout test"));
}
