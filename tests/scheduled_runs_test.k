// Comprehensive 1:1 parity tests for KUI `scheduled-runs` (ScheduledRuns):
//   1. Direct 1:1 ports of BOTH Rust unit tests:
//      - `packs_small_tasks_into_gaps_and_splits_oversized_tasks_respecting_min_piece`
//      - `manual_mode_returns_unbooked_tasks_to_stack_and_supports_interactive_add`
//      plus dynamic non-3x3 grids, custom limit/min_piece, and no-room overflow
//   2. CRITICAL BUG #1 & #2 verification: `can_drop` rejects past, full, 2-card, and
//      under-`min_piece` (`rem_cap < min_piece`, e.g. 90% used with min_piece=15) cells
//      BOTH visually (full responsive `-45deg` blocked hatch canvas, no drop glow)
//      AND on click (NEVER places `held_task` into rejected cells); accepts valid cells
//      with `hovered_slot` drop-target hover glow (`dglow`)
//   3. Exact Rust sample tasks (`"Harden webhook signature check"` / `"Generate OpenAPI 3.1 SDK types"`
//      / `"Shard analytics events table"`) and 4+ `Add task` clicks (NO reset bug!) + blue `> limit` badge
//   4. Inspector bar `{where_s}` placed day/session split breakdown (EN & ZH + `"Waiting in stack"`)
//      with `pro_popover_presence` enter/exit and close button
//   5. Agent crew filtering (`crew-dim` spring, label reveal, card dimming) + keyboard (`Escape`, `Left`/`Right`)
//   6. Manual placement + Auto rebalance + mode-switch toast/clock parity (Manual does NOT toast or restart pack)
//   7. Fly-in stagger (`dx=-16, dy=-5`, capped `0.45s`, skips past cells), `rm` (`disabled_motion || reduced_motion`),
//      and overlay `pro_timed_toast` expiry under `rm`
//   8. Visual & layout parity: `left_stack` `w(220) h(510)` `overflow_y_scroll`, cells `h(156)` `CARD_H=62`,
//      cell background polarity (past=transparent, future=well_bg), bordered uppercase day header pills
//      (`TUE 27`), grid card `display_detail` subtitle + `.truncate()`, `Role.Region/Group/TabList/Tab`,
//      `selected`, `focus_ring`, `loading` & `empty` states
//   9. Desktop (`1280x760`, Light & Dark) + Mobile (`390x760`, Dark, matching `b9_scheduled_runs_rust_mob.png`)
//  10. Demo session isolation (`previews[16]` + `begin_demo`) & backwards-compat exports.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.scheduled_runs;

fn srn_frame(
    m: kui_scheduled_runs::ScheduledRuns&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
    pad_x: f32 = 0.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = m.render(ui);
    var root = kui_ui::div(ui).w_full().min_h(h).flex_col();
    if pad_x > 0.0 {
        root = root.px_pad(pad_x);
    }
    root = root.child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn srn_demo_frame(
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = kui_scheduled_runs::demo(ui);
    let root = kui_ui::div(ui).w_full().min_h(h).flex_col().child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn click_at(ui: kui_ui::Ui&, x: f32, y: f32) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x, y: y, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: x, y: y, button: 1, clicks: 1, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: x, y: y, button: 1, clicks: 1, .. }, "");
}

fn hover_at(ui: kui_ui::Ui&, x: f32, y: f32) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x, y: y, .. }, "");
}

fn click_eid(ui: kui_ui::Ui&, target: u64) {
    let b = ui.bounds_of(target);
    assert(b.size.width > 0.0 && b.size.height > 0.0);
    click_at(ui, b.origin.x + b.size.width * 0.5, b.origin.y + b.size.height * 0.5);
}

fn click_cell_bottom_empty(ui: kui_ui::Ui&, target: u64) {
    let b = ui.bounds_of(target);
    assert(b.size.width > 0.0 && b.size.height > 0.0);
    // Target bottom padding below even a 2-card stack (4 + 62 + 4 + 62 = 132px < 148px of 156px cell)
    click_at(ui, b.origin.x + b.size.width * 0.5, b.origin.y + b.size.height - 8.0);
}

fn hover_cell_bottom_empty(ui: kui_ui::Ui&, target: u64) {
    let b = ui.bounds_of(target);
    assert(b.size.width > 0.0 && b.size.height > 0.0);
    hover_at(ui, b.origin.x + b.size.width * 0.5, b.origin.y + b.size.height - 8.0);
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

fn str_contains(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    if hay.len < needle.len { return false; }
    var i: i64 = 0;
    while i <= hay.len - needle.len {
        var ok = true;
        var j: i64 = 0;
        while j < needle.len {
            if hay[i + j] != needle[j] {
                ok = false;
                break;
            }
            j += 1;
        }
        if ok { return true; }
        i += 1;
    }
    false
}

fn ui_has_text(ui: const kui_ui::Ui&, needle: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let nd .= ui.nodes[idx];
        if nd.payload == kui_ui::NodePayloadKind.Text && nd.data_len > 0 {
            let txt = ui.node_str(nd.data_offset, nd.data_len);
            if str_contains(txt, needle) { return true; }
        }
        idx += 1;
    }
    false
}

fn ui_has_exact_text(ui: const kui_ui::Ui&, exact: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let nd .= ui.nodes[idx];
        if nd.payload == kui_ui::NodePayloadKind.Text && nd.data_len > 0 {
            if ui.node_str(nd.data_offset, nd.data_len) == exact { return true; }
        }
        idx += 1;
    }
    false
}

fn find_descendant_custom_tris(ui: const kui_ui::Ui&, root_idx: i32) -> i32 {
    if root_idx < 0 { return -1; }
    var stack: i32[..256] = [];
    stack.resize(1, 0);
    stack[0] = root_idx;
    while stack.len > 0 {
        let cur = stack[stack.len - 1];
        stack.resize(stack.len - 1, 0);
        let nd .= ui.nodes[cur];
        if nd.payload == kui_ui::NodePayloadKind.CustomTris {
            return cur;
        }
        var ch = nd.first_child;
        while ch >= 0 {
            if stack.len < 256 {
                let n = stack.len + 1;
                stack.resize(n, 0);
                stack[n - 1] = ch;
            }
            ch = ui.nodes[ch].next_sibling;
        }
    }
    -1
}

// 1. Direct 1:1 port of Rust test `packs_small_tasks_into_gaps_and_splits_oversized_tasks_respecting_min_piece`
//    plus dynamic non-3x3 grid and min_piece remainder balancing verification
fn test_rust_unit_packs_small_tasks_into_gaps_and_splits_oversized_tasks_respecting_min_piece() {
    var tasks: kui_scheduled_runs::ScheduledTask[..8] = [];
    tasks.resize(3, kui_scheduled_runs::ScheduledTask {});
    tasks[0] = kui_scheduled_runs::task_new("booked", "Booked", "Codex", "openai", 40)
        .with_booked_at(kui_scheduled_runs::slot_new(0, 0));
    tasks[1] = kui_scheduled_runs::task_new("big", "Migrate OAuth", "Claude Code", "claude", 140);
    tasks[2] = kui_scheduled_runs::task_new("small", "Quick fix", "Gemini CLI", "gemini", 20);

    let wp = kui_scheduled_runs::plan_week(
        tasks,
        2,
        2,
        kui_scheduled_runs::slot_new(0, 0),
        100,
        15,
        kui_scheduled_runs::ScheduleMode.Auto,
    );
    assert(wp.unscheduled_ids.len == 0);
    assert(wp.no_room_ids.len == 0);

    // "big" (140%) splits into 60% in (0,0) + 80% in (0,1), and "small" (20%) packs into (0,1)
    var big_parts: kui_scheduled_runs::ScheduledPart[..8] = [];
    var small_found = false;
    var small_part = kui_scheduled_runs::ScheduledPart {};
    var pi: i64 = 0;
    while pi < wp.parts.len {
        let pt = wp.parts[pi];
        if kui_scheduled_runs::bytes_eq(pt.task_id, "big") {
            let n = big_parts.len + 1;
            big_parts.resize(n, kui_scheduled_runs::ScheduledPart {});
            big_parts[n - 1] = pt;
        }
        if kui_scheduled_runs::bytes_eq(pt.task_id, "small") {
            small_found = true;
            small_part = pt;
        }
        pi += 1;
    }
    assert(big_parts.len == 2);
    assert(kui_scheduled_runs::slot_eq(big_parts[0].slot, kui_scheduled_runs::slot_new(0, 0)));
    assert(big_parts[0].usage == 60);
    assert(big_parts[0].part == 1 && big_parts[0].parts == 2);
    assert(kui_scheduled_runs::slot_eq(big_parts[1].slot, kui_scheduled_runs::slot_new(0, 1)));
    assert(big_parts[1].usage == 80);
    assert(big_parts[1].part == 2 && big_parts[1].parts == 2);

    assert(small_found);
    assert(kui_scheduled_runs::slot_eq(small_part.slot, kui_scheduled_runs::slot_new(0, 1)));
    assert(small_part.usage == 20);

    // Dynamic 5-day x 4-session grid with custom limit=120 & min_piece=25
    // Verify `rem - take < min_piece` adjustment: 130% across two empty 120% slots splits as 105% + 25% (NOT 120% + 10%!)
    var dyn_tasks: kui_scheduled_runs::ScheduledTask[..4] = [];
    dyn_tasks.resize(1, kui_scheduled_runs::ScheduledTask {});
    dyn_tasks[0] = kui_scheduled_runs::task_new("adj", "Adjusted split", "Claude Code", "claude", 130);
    let dyn_wp = kui_scheduled_runs::plan_week(
        dyn_tasks,
        5,
        4,
        kui_scheduled_runs::slot_new(1, 2),
        120,
        25,
        kui_scheduled_runs::ScheduleMode.Auto,
    );
    assert(dyn_wp.parts.len == 2);
    assert(kui_scheduled_runs::slot_eq(dyn_wp.parts[0].slot, kui_scheduled_runs::slot_new(1, 2)));
    assert(dyn_wp.parts[0].usage == 105);
    assert(kui_scheduled_runs::slot_eq(dyn_wp.parts[1].slot, kui_scheduled_runs::slot_new(1, 3)));
    assert(dyn_wp.parts[1].usage == 25);

    // Zero-day edge case leaves all tasks unscheduled without panic
    let zero_wp = kui_scheduled_runs::plan_week(
        tasks,
        0,
        3,
        kui_scheduled_runs::slot_new(0, 0),
        100,
        15,
        kui_scheduled_runs::ScheduleMode.Auto,
    );
    assert(zero_wp.parts.len == 0);
    assert(zero_wp.unscheduled_ids.len == 3);
}

// 2. Direct 1:1 port of Rust test `manual_mode_returns_unbooked_tasks_to_stack_and_supports_interactive_add`
fn test_rust_unit_manual_mode_returns_unbooked_tasks_to_stack_and_supports_interactive_add() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var srn = kui_scheduled_runs::new("test-srn");
    let auto_plan = srn.plan();
    assert(auto_plan.unscheduled_ids.len == 0);
    assert(srn.mode() == kui_scheduled_runs::ScheduleMode.Auto);

    // Switching to Manual returns 7 unbooked tasks to the stack while keeping 2 booked tasks placed
    srn.set_mode(kui_scheduled_runs::ScheduleMode.Manual, true);
    let manual_plan = srn.plan();
    assert(manual_plan.unscheduled_ids.len == 7);
    assert(manual_plan.parts.len == 2);
    // Mode switch to Manual MUST NOT show toast!
    assert(!srn.has_toast);

    // Back to Auto + adding a new sample task packs it cleanly
    srn.set_mode(kui_scheduled_runs::ScheduleMode.Auto, true);
    let before_n = srn.tasks().len;
    srn.add_sample_task(false, true);
    assert(srn.tasks().len == before_n + 1);
    assert(srn.plan().unscheduled_ids.len == 0);
}

// 3. CRITICAL BUG #1 & #2: `can_drop` rejects past, full, 2-card, AND under-`min_piece` (`90%` used with `min_piece=15`)
//    cells BOTH visually (responsive `-45deg` blocked hatch, no drop glow) AND on click!
fn test_can_drop_rejects_full_blocked_and_under_min_piece_visually_and_on_click() {
    kui_ui::set_test_clock(true, 200.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui {};
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };

    var days: kui_scheduled_runs::ScheduleDay[..4] = [];
    days.resize(2, kui_scheduled_runs::ScheduleDay {});
    days[0] = kui_scheduled_runs::day_new("Tue", "27");
    days[1] = kui_scheduled_runs::day_new("Wed", "28");
    let sessions: (const u8[:])[3] = ["07:00", "12:00", "17:00"];

    var tasks: kui_scheduled_runs::ScheduledTask[..8] = [];
    tasks.resize(6, kui_scheduled_runs::ScheduledTask {});
    // (0,0) past slot (< now (0,1))
    tasks[0] = kui_scheduled_runs::task_new("past-t", "Past job", "Gemini CLI", "gemini", 50)
        .with_booked_at(kui_scheduled_runs::slot_new(0, 0));
    // (0,1) 1 card at 90% -> rem_cap = 10 < min_piece = 15 (OLD BUG: used_sum < 100 WRONGLY allowed drop!)
    tasks[1] = kui_scheduled_runs::task_new("tight-t", "Tight 90% job", "Codex", "openai", 90)
        .with_booked_at(kui_scheduled_runs::slot_new(0, 1));
    // (0,2) 1 card at 100% -> rem_cap = 0
    tasks[2] = kui_scheduled_runs::task_new("full-t", "Full 100% job", "Claude Code", "claude", 100)
        .with_booked_at(kui_scheduled_runs::slot_new(0, 2));
    // (1,0) 2 cards at 20% + 20% = 40% -> card_cnt = 2 == MAX_CARDS_PER_SESSION
    tasks[3] = kui_scheduled_runs::task_new("pair-a", "Pair A", "Codex", "openai", 20)
        .with_booked_at(kui_scheduled_runs::slot_new(1, 0));
    tasks[4] = kui_scheduled_runs::task_new("pair-b", "Pair B", "Gemini CLI", "gemini", 20)
        .with_booked_at(kui_scheduled_runs::slot_new(1, 0));
    // Unbooked task in stack (Manual mode)
    tasks[5] = kui_scheduled_runs::task_new("drop-me", "Task to place", "Claude Code", "claude", 35);

    var srn = kui_scheduled_runs::new("drop-bug-test")
        .with_days(days)
        .with_sessions(sessions)
        .with_now(kui_scheduled_runs::slot_new(0, 1))
        .with_limit(100)
        .with_min_piece(15)
        .with_mode(kui_scheduled_runs::ScheduleMode.Manual)
        .with_tasks(tasks);

    let base = kui_scheduled_runs::root_eid("drop-bug-test");

    // Verify `can_drop_in_slot` logic directly
    let wp0 = srn.plan();
    assert(!kui_scheduled_runs::can_drop_in_slot(srn, wp0, kui_scheduled_runs::slot_new(0, 0))); // past
    assert(!kui_scheduled_runs::can_drop_in_slot(srn, wp0, kui_scheduled_runs::slot_new(0, 1))); // 90% -> rem=10 < 15!
    assert(!kui_scheduled_runs::can_drop_in_slot(srn, wp0, kui_scheduled_runs::slot_new(0, 2))); // 100% full
    assert(!kui_scheduled_runs::can_drop_in_slot(srn, wp0, kui_scheduled_runs::slot_new(1, 0))); // 2 cards full
    assert(kui_scheduled_runs::can_drop_in_slot(srn, wp0, kui_scheduled_runs::slot_new(1, 1)));  // empty -> valid
    assert(kui_scheduled_runs::can_drop_in_slot(srn, wp0, kui_scheduled_runs::slot_new(1, 2)));  // empty -> valid

    // Frame 0: render and click stack card "drop-me" to hold it
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    click_eid(ui, kui_scheduled_runs::stack_card_eid(base, "drop-me"));
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(srn.has_held_task && kui_scheduled_runs::bytes_eq(srn.held_task_id, "drop-me"));

    // Frame 2: verify visual blocked hatch canvas on ALL 4 blocked cells (with full responsive cell width!),
    // and NO hatch canvas on the 2 droppable cells!
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    let tight_cell_eid = kui_scheduled_runs::cell_eid(base, 0, 1);
    let tight_cell_node = find_node_by_eid(ui, tight_cell_eid);
    assert(tight_cell_node >= 0);
    let tight_hatch_idx = find_descendant_custom_tris(ui, tight_cell_node);
    assert(tight_hatch_idx >= 0);
    let tight_cell_b = ui.bounds_of(tight_cell_eid);
    let tight_hatch_b = ui.nodes[tight_hatch_idx].layout_bounds;
    // Blocked hatch matches full responsive cell width (NOT undersized fixed 160x128!)
    assert(abs(tight_hatch_b.size.width - tight_cell_b.size.width) < 2.0);
    assert(abs(tight_hatch_b.size.height - tight_cell_b.size.height) < 2.0);
    assert(tight_cell_b.size.width > 200.0); // 2-day grid cell is ~270px wide on 816px board!

    let past_hatch_idx = find_descendant_custom_tris(ui, find_node_by_eid(ui, kui_scheduled_runs::cell_eid(base, 0, 0)));
    let full_hatch_idx = find_descendant_custom_tris(ui, find_node_by_eid(ui, kui_scheduled_runs::cell_eid(base, 0, 2)));
    let pair_hatch_idx = find_descendant_custom_tris(ui, find_node_by_eid(ui, kui_scheduled_runs::cell_eid(base, 1, 0)));
    assert(past_hatch_idx >= 0 && full_hatch_idx >= 0 && pair_hatch_idx >= 0);

    let open1_eid = kui_scheduled_runs::cell_eid(base, 1, 1);
    let open2_eid = kui_scheduled_runs::cell_eid(base, 1, 2);
    assert(find_descendant_custom_tris(ui, find_node_by_eid(ui, open1_eid)) < 0);
    assert(find_descendant_custom_tris(ui, find_node_by_eid(ui, open2_eid)) < 0);

    // Click ALL 4 blocked cells — NONE of them may place `held_task` (CRITICAL BUG #2)!
    click_cell_bottom_empty(ui, kui_scheduled_runs::cell_eid(base, 0, 0)); // past
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(srn.has_held_task && !srn.tasks[5].has_booked_at);

    click_cell_bottom_empty(ui, tight_cell_eid); // 90% used (< 100%, but rem_cap 10 < min_piece 15!)
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(srn.has_held_task && !srn.tasks[5].has_booked_at);

    click_cell_bottom_empty(ui, kui_scheduled_runs::cell_eid(base, 0, 2)); // 100% full
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(srn.has_held_task && !srn.tasks[5].has_booked_at);

    click_cell_bottom_empty(ui, kui_scheduled_runs::cell_eid(base, 1, 0)); // 2 cards
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(srn.has_held_task && kui_scheduled_runs::bytes_eq(srn.held_task_id, "drop-me") && !srn.tasks[5].has_booked_at);

    // Hover droppable cell (1,2) -> `hovered_slot` activates and glow increases over non-hovered (1,1)
    hover_cell_bottom_empty(ui, open2_eid);
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(srn.has_hovered_slot && kui_scheduled_runs::slot_eq(srn.hovered_slot, kui_scheduled_runs::slot_new(1, 2)));
    let n1 = find_node_by_eid(ui, open1_eid);
    let n2 = find_node_by_eid(ui, open2_eid);
    assert(ui.nodes[n2].style.border_color.a > ui.nodes[n1].style.border_color.a);

    // Click droppable cell (1,2) -> places task cleanly!
    srn.clear_events();
    click_cell_bottom_empty(ui, open2_eid);
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(!srn.has_held_task);
    assert(srn.tasks[5].has_booked_at);
    assert(kui_scheduled_runs::slot_eq(srn.tasks[5].booked_at, kui_scheduled_runs::slot_new(1, 2)));
    assert(srn.event_count() == 2); // TaskPlaced + Scheduled
}

// 4. Exact Rust sample tasks + 4+ `Add task` clicks (NO reset bug!) + blue badge for `usage > limit`
fn test_add_sample_task_exact_rust_titles_and_no_fourth_click_reset() {
    kui_ui::set_test_clock(true, 300.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui {};
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };

    var srn = kui_scheduled_runs::new("add-test");
    let base = kui_scheduled_runs::root_eid("add-test");
    let add_eid = kui_scheduled_runs::add_task_eid(base);

    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(srn.tasks().len == 9);
    assert(ui_has_exact_text(ui, "9 tasks"));

    // 1st click: "Harden webhook signature check" (35%)
    click_eid(ui, add_eid);
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(srn.tasks().len == 10);
    assert(kui_scheduled_runs::bytes_eq(srn.tasks()[9].title, "Harden webhook signature check"));
    assert(kui_scheduled_runs::bytes_eq(srn.tasks()[9].detail, "Replay attack window & clock skew tests"));
    assert(srn.tasks()[9].usage == 35);
    assert(ui_has_text(ui, "Harden webhook signature check"));

    // 2nd click: "Generate OpenAPI 3.1 SDK types" (45%)
    click_eid(ui, add_eid);
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(srn.tasks().len == 11);
    assert(kui_scheduled_runs::bytes_eq(srn.tasks()[10].title, "Generate OpenAPI 3.1 SDK types"));
    assert(kui_scheduled_runs::bytes_eq(srn.tasks()[10].detail, "Regenerate Rust & TypeScript client bindings"));
    assert(srn.tasks()[10].usage == 45);

    // 3rd click: "Shard analytics events table" (125%)
    click_eid(ui, add_eid);
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(srn.tasks().len == 12);
    assert(kui_scheduled_runs::bytes_eq(srn.tasks()[11].title, "Shard analytics events table"));
    assert(srn.tasks()[11].usage == 125);

    // 4th click: MUST keep adding (task count = 13, NO reset to 9!)
    click_eid(ui, add_eid);
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(srn.tasks().len == 13);
    assert(kui_scheduled_runs::bytes_eq(srn.tasks()[12].id, "task-24"));
    assert(kui_scheduled_runs::bytes_eq(srn.tasks()[12].title, "Harden webhook signature check"));

    // 5th click: task count = 14, and by now week is full so overflow stays in stack with "No room"
    click_eid(ui, add_eid);
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(srn.tasks().len == 14);
    assert(ui_has_exact_text(ui, "14 tasks"));
    assert(srn.plan().no_room_ids.len > 0);
    assert(ui_has_text(ui, "No room left in this week's sessions"));

    // Switch to Manual so 140% & 155% & 125% tasks appear in stack with blue `> 100%` usage badges & `pro_card_shadow`
    srn.set_mode(kui_scheduled_runs::ScheduleMode.Manual, true);
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(ui_has_exact_text(ui, "140%"));
    assert(ui_has_exact_text(ui, "155%"));
    assert(ui_has_exact_text(ui, "125%"));

    // Verify stack card has `pro_card_shadow` AND `> limit` badge uses `p.blue` while `<= limit` uses `p.text`
    let p_cur = kui::pro_palette();
    let oauth_stk = find_node_by_eid(ui, kui_scheduled_runs::stack_card_eid(base, "oauth"));
    assert(oauth_stk >= 0);
    let oauth_wrap = ui.nodes[oauth_stk].parent;
    assert(ui.nodes[oauth_wrap].style.has_shadow);
    var found_blue_140 = false;
    var found_neutral_40 = false;
    var ni: i64 = 0;
    while ni < ui.nodes.len {
        let nd .= ui.nodes[ni];
        if nd.payload == kui_ui::NodePayloadKind.Text && nd.data_len > 0 {
            let txt = ui.node_str(nd.data_offset, nd.data_len);
            if txt == "140%" && abs(nd.style.text_color.h - p_cur.blue.h) < 0.02 && nd.style.text_color.s > 0.5 {
                found_blue_140 = true;
            }
            if txt == "40%" && nd.style.text_color.s < 0.1 {
                found_neutral_40 = true;
            }
        }
        ni += 1;
    }
    assert(found_blue_140 && found_neutral_40);
}

// 5. Inspector `{where_s}` split breakdown (EN & ZH + Waiting in stack) & `pro_popover_presence` close
fn test_inspector_split_breakdown_and_popover_presence() {
    kui_ui::set_test_clock(true, 400.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui {};
    ui.reduced_motion = false;
    var dl = kui_ui::DrawList { .. };

    var srn = kui_scheduled_runs::new("insp-test");
    let base = kui_scheduled_runs::root_eid("insp-test");
    kui_ui::set_test_clock(true, 402.0); // let initial pack settle
    srn_frame(srn, ui, dl, 1280.0, 760.0);

    // Click "Migrate auth to OAuth 2.1" part 1/2 in Tue 12:00 (0, 1)
    let oauth_chip = kui_scheduled_runs::chip_eid(base, "oauth", 0, 1, 1);
    click_eid(ui, oauth_chip);
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    kui_ui::set_test_clock(true, 402.30);
    srn_frame(srn, ui, dl, 1280.0, 760.0);

    // Inspector bar shows exact `{agent} ({icon}) · {usage}% → {where_s}` split breakdown!
    assert(ui_has_text(ui, "Claude Code (claude) · 140% → Tue 12:00 (60%) + Tue 17:00 (80%)"));

    // Verify Chinese localized inspector split breakdown
    ui.chinese = true;
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "周二 12:00 (60%) + 周二 17:00 (80%)"));
    ui.chinese = false;
    srn_frame(srn, ui, dl, 1280.0, 760.0);

    // Close inspector via close icon button -> animates out smoothly (`pro_popover_presence` 0.15s)
    click_eid(ui, kui_scheduled_runs::close_insp_eid(base));
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(!srn.has_inspected_task && !srn.has_held_task);
    // Mid-exit (+0.05s): still mounted while fading out (pres_amt > 0.003)
    kui_ui::set_test_clock(true, 402.35);
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_scheduled_runs::insp_bar_eid(base)) >= 0);
    // After exit (+0.30s): cleanly unmounted
    kui_ui::set_test_clock(true, 402.60);
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_scheduled_runs::insp_bar_eid(base)) < 0);

    // In Manual mode, clicking an unscheduled stack card shows "Waiting in stack"
    srn.set_mode(kui_scheduled_runs::ScheduleMode.Manual, true);
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    click_eid(ui, kui_scheduled_runs::stack_card_eid(base, "oauth"));
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    kui_ui::set_test_clock(true, 402.90);
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "Waiting in stack"));
}

// 6. Agent filtering (`crew-dim` spring), manual placement + Auto rebalance, keyboard Escape & ArrowLeft/Right
fn test_agent_filter_manual_rebalance_and_keyboard() {
    kui_ui::set_test_clock(true, 500.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui {};
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };

    var srn = kui_scheduled_runs::new("inter-test");
    let base = kui_scheduled_runs::root_eid("inter-test");
    srn_frame(srn, ui, dl, 1280.0, 760.0);

    // Click Claude Code crew filter chip
    click_eid(ui, kui_scheduled_runs::crew_eid(base, "Claude Code"));
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(srn.has_agent_filter && kui_scheduled_runs::bytes_eq(srn.agent_filter, "Claude Code"));
    assert(ui_has_exact_text(ui, "Claude Code"));

    // Escape clears agent filter
    press_key(ui, "Escape");
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(!srn.has_agent_filter);
    assert(!ui_has_exact_text(ui, "Claude Code"));

    // Click Auto tab to give it focus, then press ArrowRight -> switches to Manual (no toast & pack_clock NOT restarted!)
    let pack_before_manual = srn.pack_clock.start_secs;
    kui_ui::set_test_clock(true, 505.0);
    click_eid(ui, kui_scheduled_runs::mode_auto_eid(base));
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    press_key(ui, "ArrowRight");
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(srn.mode() == kui_scheduled_runs::ScheduleMode.Manual);
    assert(!srn.has_toast);
    assert(abs(srn.pack_clock.start_secs - pack_before_manual) < 0.001);
    assert(srn.plan().unscheduled_ids.len == 7);
    // ArrowLeft while tab focused returns to Auto (still no toast), then click Manual for manual placement test
    click_eid(ui, kui_scheduled_runs::mode_manual_eid(base));
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    press_key(ui, "ArrowLeft");
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(srn.mode() == kui_scheduled_runs::ScheduleMode.Auto);
    assert(!srn.has_toast);
    click_eid(ui, kui_scheduled_runs::mode_manual_eid(base));
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(srn.mode() == kui_scheduled_runs::ScheduleMode.Manual);

    // Manually place "flaky" (40%) into Thu 12:00 (2, 1)
    click_eid(ui, kui_scheduled_runs::stack_card_eid(base, "flaky"));
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    click_cell_bottom_empty(ui, kui_scheduled_runs::cell_eid(base, 2, 1));
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(srn.tasks()[5].has_booked_at);
    assert(kui_scheduled_runs::slot_eq(srn.tasks()[5].booked_at, kui_scheduled_runs::slot_new(2, 1)));

    // Click Rebalance -> returns to Auto, clears manual override on task[5], shows overlay toast
    let board_h_before = ui.bounds_of(kui_scheduled_runs::board_box_eid(base)).size.height;
    click_eid(ui, kui_scheduled_runs::rebalance_eid(base));
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(srn.mode() == kui_scheduled_runs::ScheduleMode.Auto);
    assert(!srn.tasks()[5].has_booked_at);
    assert(srn.has_toast);
    assert(ui_has_text(ui, "Rebalanced tasks across session quotas"));
    // Overlay toast MUST NOT push board height!
    let board_h_after = ui.bounds_of(kui_scheduled_runs::board_box_eid(base)).size.height;
    assert(abs(board_h_after - board_h_before) < 1.0);
}

// 7. Fly-in stagger (`dx=-16, dy=-5`, capped `0.45s`, skips past cells), `rm`, and toast expiry under `rm`
fn test_fly_in_stagger_reduced_motion_and_toast_expiry() {
    kui_ui::set_test_clock(true, 600.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui {};
    ui.reduced_motion = false;
    var dl = kui_ui::DrawList { .. };

    var srn = kui_scheduled_runs::new("motion-test");
    let base = kui_scheduled_runs::root_eid("motion-test");

    // Advance 60ms into fly-in: past card (metrics at 0,0) skips fly-in; later future cards have dx < 0, dy < 0
    kui_ui::set_test_clock(true, 600.06);
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);

    let past_chip_node = find_node_by_eid(ui, kui_scheduled_runs::chip_eid(base, "metrics", 0, 0, 1));
    assert(past_chip_node >= 0);
    let past_wrap = ui.nodes[past_chip_node].parent;
    assert(abs(ui.nodes[past_wrap].style.inset_left) < 0.01);
    assert(abs(ui.nodes[past_wrap].style.inset_top) < 0.01);

    // Late future card ("audit" at Thu 07:00 = 2,0): delay = min(idx * 0.055, 0.45) > 0.06 -> fly_t == 0 -> dx == -16, dy == -5!
    let late_chip_node = find_node_by_eid(ui, kui_scheduled_runs::chip_eid(base, "audit", 2, 0, 1));
    assert(late_chip_node >= 0);
    let late_wrap = ui.nodes[late_chip_node].parent;
    assert(abs(ui.nodes[late_wrap].style.inset_left - (-16.0)) < 0.1);
    assert(abs(ui.nodes[late_wrap].style.inset_top - (-5.0)) < 0.1);

    // Settled after 0.90s (> 0.85s pack window): dx == 0, dy == 0
    kui_ui::set_test_clock(true, 600.95);
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    let late_settled_node = find_node_by_eid(ui, kui_scheduled_runs::chip_eid(base, "audit", 2, 0, 1));
    let late_settled_wrap = ui.nodes[late_settled_node].parent;
    assert(abs(ui.nodes[late_settled_wrap].style.inset_left) < 0.01);
    assert(abs(ui.nodes[late_settled_wrap].style.inset_top) < 0.01);

    // Under reduced motion (`ui.reduced_motion = true`): immediate settle AND toast STILL expires after 2.60s!
    ui.reduced_motion = true;
    srn.rebalance(false, true);
    assert(srn.has_toast);
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(srn.has_toast);
    let late_rm_node = find_node_by_eid(ui, kui_scheduled_runs::chip_eid(base, "audit", 2, 0, 1));
    let late_rm_wrap = ui.nodes[late_rm_node].parent;
    assert(abs(ui.nodes[late_rm_wrap].style.inset_left) < 0.01);
    assert(abs(ui.nodes[late_rm_wrap].style.inset_top) < 0.01);

    // Advance 1.0s under `rm`: toast still visible and keeps requesting RAF so it can auto-expire!
    kui_ui::set_test_clock(true, 601.95);
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(srn.has_toast);
    assert(ui.needs_redraw);

    // Advance past 2.60s under `rm`: toast expires cleanly!
    kui_ui::set_test_clock(true, 603.70);
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(!srn.has_toast);
    assert(find_node_by_eid(ui, kui_scheduled_runs::toast_eid(base)) < 0);

    // Also verify global `kui::disabled_motion()` (`theme.reduced_motion = true`) with `ui.reduced_motion = false`
    let prev_rm = kui::theme_global().reduced_motion;
    defer kui::theme_global_mut().reduced_motion = prev_rm;
    ui.reduced_motion = false;
    kui::theme_global_mut().reduced_motion = true;
    kui_ui::set_test_clock(true, 610.0);
    srn.rebalance(false, true);
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(srn.has_toast);
    let late_gm_node = find_node_by_eid(ui, kui_scheduled_runs::chip_eid(base, "audit", 2, 0, 1));
    let late_gm_wrap = ui.nodes[late_gm_node].parent;
    assert(abs(ui.nodes[late_gm_wrap].style.inset_left) < 0.01);
    kui_ui::set_test_clock(true, 613.0);
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(!srn.has_toast);
    kui::theme_global_mut().reduced_motion = false;

    // Verify `pro_pill_indicator` & `crew-dim` spring animate mid-flight when motion is enabled
    kui_ui::set_test_clock(true, 620.0);
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    srn.toggle_agent_filter("Claude Code");
    srn.set_mode(kui_scheduled_runs::ScheduleMode.Manual, false);
    // Frame 1 at 620.0 starts the 0.22s spring from 1.0 -> 0.52
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);
    // Frame 2 at 620.06 (+60ms) is mid-spring between 0.52 and 1.0
    kui_ui::set_test_clock(true, 620.06);
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);
    let gem_chip = find_node_by_eid(ui, kui_scheduled_runs::crew_eid(base, "Gemini CLI"));
    assert(gem_chip >= 0);
    let gem_wrap = ui.nodes[gem_chip].parent;
    // Mid-spring opacity between 0.52 and 1.0
    assert(ui.nodes[gem_wrap].style.opacity > 0.52 && ui.nodes[gem_wrap].style.opacity < 1.0);
    kui_ui::set_test_clock(true, 621.0);
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    let gem_settled = ui.nodes[find_node_by_eid(ui, kui_scheduled_runs::crew_eid(base, "Gemini CLI"))].parent;
    assert(abs(ui.nodes[gem_settled].style.opacity - 0.52) < 0.02);
}

// 8. Visual & layout parity, A11y roles/aria_selected/focus_ring, loading & empty states, Desktop & Mobile 390x760
fn test_visual_layout_a11y_loading_empty_desktop_and_mobile() {
    kui_ui::set_test_clock(true, 700.0);
    defer kui_ui::set_test_clock(false);
    let prev_mode = kui::theme_global().mode;
    defer kui::theme_global_mut().set_mode(prev_mode);

    var ui = kui_ui::Ui {};
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };

    // (A) Loading skeleton state
    var srn_load = kui_scheduled_runs::new("load-srn").with_loading(true);
    ui.reduced_motion = false;
    srn_frame(srn_load, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);
    assert(!ui_has_exact_text(ui, "To schedule"));
    ui.reduced_motion = true;

    // (B) Empty state + clicking "Load weekly backlog" populates 9 tasks
    var srn_empty = kui_scheduled_runs::new("empty-srn").with_empty(true);
    let empty_base = kui_scheduled_runs::root_eid("empty-srn");
    assert(srn_empty.tasks().len == 0);
    srn_frame(srn_empty, ui, dl, 1280.0, 760.0);
    assert(ui_has_exact_text(ui, "No agent tasks queued this week"));
    assert(ui_has_exact_text(ui, "Load weekly backlog"));
    click_eid(ui, kui_scheduled_runs::load_week_eid(empty_base));
    srn_frame(srn_empty, ui, dl, 1280.0, 760.0);
    assert(!srn_empty.empty && srn_empty.tasks().len == 9);
    assert(ui_has_exact_text(ui, "Everything's scheduled"));

    // (C) Desktop 1280x760 Light theme visual parity check
    kui::theme_global_mut().set_mode(kui::ThemeMode.Light);
    ui.dark_mode = false;
    var srn = kui_scheduled_runs::new("desk-srn");
    let base = kui_scheduled_runs::root_eid("desk-srn");
    srn_frame(srn, ui, dl, 1280.0, 760.0);
    srn_frame(srn, ui, dl, 1280.0, 760.0);

    // Exact geometry: left_stack 220x510 with overflow_y_scroll & pro_check_draw 18px; cells 156px; cards 62px
    let ls_b = ui.bounds_of(kui_scheduled_runs::left_stack_eid(base));
    assert(abs(ls_b.size.width - 220.0) < 0.5);
    assert(abs(ls_b.size.height - 510.0) < 0.5);
    let scroll_node = find_node_by_eid(ui, kui_scheduled_runs::stack_scroll_eid(base));
    assert(scroll_node >= 0 && ui.nodes[scroll_node].style.overflow_y == kui_ui::Overflow.Scroll);
    let chk_canvas = find_descendant_custom_tris(ui, scroll_node);
    assert(chk_canvas >= 0);
    assert(abs(ui.nodes[chk_canvas].layout_bounds.size.width - 18.0) < 0.5);

    // Verify custom title/note builders
    var custom_hdr = kui_scheduled_runs::new("hdr-srn")
        .with_title("Sprint 42")
        .with_title_zh("第 42 迭代")
        .with_note("4-hour blocks")
        .with_note_zh("4 小时配额块");
    srn_frame(custom_hdr, ui, dl, 1280.0, 760.0);
    assert(ui_has_exact_text(ui, "Sprint 42") && ui_has_exact_text(ui, "4-hour blocks"));
    ui.chinese = true;
    srn_frame(custom_hdr, ui, dl, 1280.0, 760.0);
    assert(ui_has_exact_text(ui, "第 42 迭代") && ui_has_exact_text(ui, "4 小时配额块"));
    ui.chinese = false;
    srn_frame(srn, ui, dl, 1280.0, 760.0);

    let past_cell_eid = kui_scheduled_runs::cell_eid(base, 0, 0);
    let future_cell_eid = kui_scheduled_runs::cell_eid(base, 2, 1);
    assert(abs(ui.bounds_of(past_cell_eid).size.height - 156.0) < 0.5);
    assert(abs(ui.bounds_of(future_cell_eid).size.height - 156.0) < 0.5);

    let chip_b = ui.bounds_of(kui_scheduled_runs::chip_eid(base, "triage", 0, 1, 1));
    assert(abs(chip_b.size.height - 62.0) < 0.5);

    // Cell background parity: past cell = transparent_black, future cell = well_bg (alpha > 0)
    let past_node = find_node_by_eid(ui, past_cell_eid);
    let future_node = find_node_by_eid(ui, future_cell_eid);
    assert(ui.nodes[past_node].style.bg.a < 0.001);
    assert(ui.nodes[future_node].style.bg.a > 0.01);

    // Day header bordered pills with uppercase TUE / WED / THU
    let dh0 = find_node_by_eid(ui, kui_scheduled_runs::day_hdr_eid(base, 0));
    assert(dh0 >= 0);
    assert(ui.nodes[dh0].style.border_widths.top >= 1.0);
    assert(abs(ui.nodes[dh0].layout_bounds.size.height - 26.0) < 0.5);
    assert(ui_has_exact_text(ui, "TUE"));
    assert(ui_has_exact_text(ui, "27"));
    assert(ui_has_exact_text(ui, "WED"));
    assert(ui_has_exact_text(ui, "28"));
    assert(ui_has_exact_text(ui, "THU"));
    assert(ui_has_exact_text(ui, "29"));

    // Grid card subtitle shows `display_detail` (NOT just agent name)
    assert(ui_has_text(ui, "Compiled retention & MRR cohorts"));
    assert(ui_has_text(ui, "Move every login to PKCE & preserve refresh tokens"));
    assert(ui_has_text(ui, "Verify 8 P0 regressions before freeze"));

    // A11y roles, aria_selected, and focus_ring
    let root_node = find_node_by_eid(ui, base);
    let crew_node = find_node_by_eid(ui, kui_scheduled_runs::crew_group_eid(base));
    let modes_node = find_node_by_eid(ui, kui_scheduled_runs::modes_eid(base));
    let auto_node = find_node_by_eid(ui, kui_scheduled_runs::mode_auto_eid(base));
    let manual_node = find_node_by_eid(ui, kui_scheduled_runs::mode_manual_eid(base));
    assert(ui.nodes[root_node].style.role == kgpui::Role.Region);
    assert(ui.nodes[crew_node].style.role == kgpui::Role.Group);
    assert(ui.nodes[modes_node].style.role == kgpui::Role.TabList);
    assert(ui.nodes[auto_node].style.role == kgpui::Role.Tab && ui.nodes[auto_node].style.selected);
    assert(ui.nodes[manual_node].style.role == kgpui::Role.Tab && !ui.nodes[manual_node].style.selected);
    assert(ui.nodes[auto_node].style.has_focus_ring && ui.nodes[manual_node].style.has_focus_ring);

    // (D) Mobile 390x760 Dark theme matching `b9_scheduled_runs_rust_mob.png` (16px stage padding)
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    ui.dark_mode = true;
    srn_frame(srn, ui, dl, 390.0, 760.0, 16.0);
    srn_frame(srn, ui, dl, 390.0, 760.0, 16.0);

    // Top bar wraps onto multiple rows (Auto tab sits below title row)
    let auto_mob_b = ui.bounds_of(kui_scheduled_runs::mode_auto_eid(base));
    let add_mob_b = ui.bounds_of(kui_scheduled_runs::add_task_eid(base));
    assert(auto_mob_b.origin.y > add_mob_b.origin.y);
    // Left stack stays 220x510 on left, week_col starts to its right with gap 12px and min_w 136px cells
    let ls_mob_b = ui.bounds_of(kui_scheduled_runs::left_stack_eid(base));
    let wc_mob_b = ui.bounds_of(kui_scheduled_runs::week_col_eid(base));
    assert(abs(ls_mob_b.size.width - 220.0) < 0.5);
    assert(abs(ls_mob_b.size.height - 510.0) < 0.5);
    assert(wc_mob_b.origin.x >= ls_mob_b.origin.x + ls_mob_b.size.width + 10.0);
    assert(ui.bounds_of(past_cell_eid).size.width >= 135.5);
}

// 9. Demo session isolation (`previews[16]` + `begin_demo`) & backwards-compat exports
fn test_demo_session_isolation_and_backwards_compat() {
    kui_ui::set_test_clock(true, 800.0);
    defer kui_ui::set_test_clock(false);

    var ui0 = kui_ui::Ui {};
    ui0.reduced_motion = true;
    ui0.preview_slot = 0;
    var dl0 = kui_ui::DrawList { .. };

    var ui1 = kui_ui::Ui {};
    ui1.reduced_motion = true;
    ui1.preview_slot = 1;
    var dl1 = kui_ui::DrawList { .. };

    // Initialize both demo sessions independently
    srn_demo_frame(ui0, dl0, 1280.0, 760.0);
    srn_demo_frame(ui1, dl1, 1280.0, 760.0);
    assert(ui_has_exact_text(ui0, "9 tasks"));
    assert(ui_has_exact_text(ui1, "9 tasks"));

    // Mutate slot 0: switch to Manual and add a task
    let base0 = kui_scheduled_runs::root_eid("scheduled-runs");
    click_eid(ui0, kui_scheduled_runs::mode_manual_eid(base0));
    srn_demo_frame(ui0, dl0, 1280.0, 760.0);
    click_eid(ui0, kui_scheduled_runs::add_task_eid(base0));
    srn_demo_frame(ui0, dl0, 1280.0, 760.0);
    assert(ui_has_exact_text(ui0, "10 tasks"));
    assert(!ui_has_exact_text(ui0, "Everything's scheduled"));

    // Slot 1 MUST remain completely isolated (still Auto with 9 tasks, everything scheduled!)
    srn_demo_frame(ui1, dl1, 1280.0, 760.0);
    assert(ui_has_exact_text(ui1, "9 tasks"));
    assert(ui_has_exact_text(ui1, "Everything's scheduled"));

    // Verify backwards-compatible State alias, TaskSpec, PlacedPart, and both render overloads
    var compat_st: kui_scheduled_runs::State = kui_scheduled_runs::new("compat-srn");
    let _ts = kui_scheduled_runs::TaskSpec { title_en: "Legacy", usage: 25, .. };
    let _pp = kui_scheduled_runs::PlacedPart { task_idx: 0, slot: 1, usage: 25, .. };
    assert(_ts.usage == 25 && _pp.usage == 25);
    ui0.begin_frame(1280.0, 760.0);
    let el_a = kui_scheduled_runs::render(compat_st, ui0);
    let el_b = kui_scheduled_runs::render(ui0, compat_st);
    assert(el_a.idx >= 0 && el_b.idx >= 0);
}
