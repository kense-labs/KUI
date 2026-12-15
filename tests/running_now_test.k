// Comprehensive parity tests for KUI `running-now` (RunningNow):
//   1. Direct 1:1 ports of BOTH Rust unit tests:
//      - `default_tasks_compute_expected_summary_and_progress`
//      - `completed_state_reports_full_progress_regardless_of_done_field`
//   2. Full reusable Rust API: custom dynamic tasks (> 5), `RunningNowAlign.Start/End`,
//      `header_chrome = false`, `State` alias, `render(m, ui)` & `render(ui, m)`, typed events
//   3. Trigger pill parity: `h(28)`, `rounded(6)`, 8px hollow circle (NOT 14px spinning canvas),
//      singular `"needs you"` vs plural `"need you"`, paused-only, all-done `"No tasks running"`,
//      `pro_rolling_value`, live dynamic `aria_label`, `aria_expanded`, `focus_ring`
//   4. Popover parity: `15px` `pro_progress_ring`, `max_h(292)` + `overflow_y_scroll()`, `shadow_lg`,
//      `.truncate()` on title/step/sub-steps, `pro_check_draw`, `pro_view_transition`,
//      `pro_fold` sub-steps, overlay `pro_timed_toast`, Reset button ONLY shown when `any_done`
//   5. Click interactions: trigger toggle, Pause/Resume/Open/row-expand/Open Tasks/Reset
//   6. Motion & reduced motion: `live_tick` STILL ticks under `ui.reduced_motion` and
//      `kui::disabled_motion()`, overlay toast expires cleanly under `rm`, `pro_popover_presence`,
//      `rn-stage-h` (`404 <-> 64`) spring, `0.34s` ring spring
//   7. Full keyboard navigation: `Up`/`Down`, `Return`/`Space`, `Escape`, `Role.Region`
//   8. `loading` skeleton & `empty` states (both header/popover and standalone `pro_empty_state`)
//   9. Responsive Desktop (`1280x760`), Mobile (`390x760`), Ultra-narrow (`< 380px`), Light/Dark, EN/ZH
//  10. Demo session isolation (`previews[16]` + `begin_demo`).

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.running_now;

fn rn_frame(
    m: kui_running_now::RunningNow&,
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

fn rn_demo_frame(
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = kui_running_now::demo(ui);
    let root = kui_ui::div(ui).w_full().min_h(h).flex_col().child(el);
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

fn node_aria_str(ui: const kui_ui::Ui&, node_idx: i32) -> const u8[:] {
    if node_idx < 0 || node_idx >= (ui.nodes.len as i32) { return ""; }
    let nd .= ui.nodes[node_idx];
    if nd.aria_len <= 0 { return ""; }
    ui.node_str(nd.aria_offset, nd.aria_len)
}

fn count_descendant_custom_tris_at_size(ui: const kui_ui::Ui&, root_idx: i32, target_sz: f32) -> i64 {
    if root_idx < 0 { return 0; }
    var count: i64 = 0;
    var stack: i32[..256] = [];
    stack.push(root_idx);
    while stack.len > 0 {
        let cur = stack[stack.len - 1];
        stack.resize(stack.len - 1);
        let nd .= ui.nodes[cur];
        if nd.payload == kui_ui::NodePayloadKind.CustomTris
            && abs(nd.layout_bounds.size.width - target_sz) < 0.2
            && abs(nd.layout_bounds.size.height - target_sz) < 0.2
        {
            count += 1;
        }
        var ch = nd.first_child;
        while ch >= 0 {
            if stack.len < 256 { stack.push(ch); }
            ch = ui.nodes[ch].next_sibling;
        }
    }
    count
}

fn count_descendant_hollow_rings_8px(ui: const kui_ui::Ui&, root_idx: i32) -> i64 {
    if root_idx < 0 { return 0; }
    var count: i64 = 0;
    var stack: i32[..128] = [];
    stack.push(root_idx);
    while stack.len > 0 {
        let cur = stack[stack.len - 1];
        stack.resize(stack.len - 1);
        let nd .= ui.nodes[cur];
        if nd.payload == kui_ui::NodePayloadKind.Container
            && abs(nd.layout_bounds.size.width - 8.0) < 0.2
            && abs(nd.layout_bounds.size.height - 8.0) < 0.2
            && nd.style.border_widths.top >= 1.9
        {
            count += 1;
        }
        var ch = nd.first_child;
        while ch >= 0 {
            if stack.len < 128 { stack.push(ch); }
            ch = ui.nodes[ch].next_sibling;
        }
    }
    count
}

fn assert_no_horizontal_overflow(ui: const kui_ui::Ui&, viewport_w: f32) {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let nd .= ui.nodes[idx];
        if nd.layout_bounds.size.width > 0.0 && nd.layout_bounds.size.height > 0.0 {
            let right_edge = nd.layout_bounds.origin.x + nd.layout_bounds.size.width;
            assert(nd.layout_bounds.origin.x >= -2.5);
            assert(right_edge <= viewport_w + 2.5);
        }
        idx += 1;
    }
}

// 1a. Direct 1:1 port of Rust test `default_tasks_compute_expected_summary_and_progress`
fn test_rust_unit_default_tasks_compute_expected_summary_and_progress() {
    let tasks = kui_running_now::default_running_tasks();
    assert(tasks.len == 5);
    var running: i64 = 0;
    var needs_you: i64 = 0;
    var paused: i64 = 0;
    var idx: i64 = 0;
    while idx < tasks.len {
        let st = tasks[idx].state;
        if st == kui_running_now::RunningTaskState.Running { running += 1; }
        if st == kui_running_now::RunningTaskState.NeedsYou { needs_you += 1; }
        if st == kui_running_now::RunningTaskState.Paused { paused += 1; }
        idx += 1;
    }
    assert(running == 3);
    assert(needs_you == 1);
    assert(paused == 1);
    assert(abs(kui_running_now::progress(tasks[0]) - 0.50) < 0.001);
    assert(kui_running_now::default_align() == kui_running_now::RunningNowAlign.End);

    // Also verify `RunningNow::summary_counts()` matches
    let rn = kui_running_now::new("unit-rn");
    let r_cnt, n_cnt, p_cnt = rn.summary_counts();
    assert(r_cnt == 3 && n_cnt == 1 && p_cnt == 1);
    assert(rn.is_open());
}

// 1b. Direct 1:1 port of Rust test `completed_state_reports_full_progress_regardless_of_done_field`
fn test_rust_unit_completed_state_reports_full_progress_regardless_of_done_field() {
    var tasks = kui_running_now::default_running_tasks();
    var first = tasks[0];
    assert(first.done < first.total);
    first.state = kui_running_now::RunningTaskState.Done;
    assert(abs(first.progress() - 1.0) < 0.0001);
}

// 2. Custom dynamic tasks (> 5), RunningNowAlign.Start vs End, header_chrome = false, and State compat
fn test_custom_dynamic_tasks_align_and_no_header_chrome() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui {};
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };

    // Build 7 custom tasks (proving NOT hardcoded 5 bitpacked tasks)
    var custom: kui_running_now::RunningTask[..8] = [];
    custom.resize(7, kui_running_now::RunningTask {});
    let sub_a: (const u8[:])[2] = ["Fetch schema", "Apply migrations"];
    custom[0] = kui_running_now::new("db-mig", "DB migration", "Apply migrations", 1, 2, kui_running_now::RunningTaskState.Running)
        .with_sub_steps(sub_a);
    custom[1] = kui_running_now::new("sec-1", "Approve IAM diff", "Review policy", 1, 3, kui_running_now::RunningTaskState.NeedsYou);
    custom[2] = kui_running_now::new("sec-2", "Approve billing cap", "Confirm limit", 0, 2, kui_running_now::RunningTaskState.NeedsYou);
    custom[3] = kui_running_now::new("build-1", "Compile WASM", "Linking module", 2, 4, kui_running_now::RunningTaskState.Running);
    custom[4] = kui_running_now::new("sync-1", "Sync CRM", "Waiting quota", 1, 5, kui_running_now::RunningTaskState.Paused);
    custom[5] = kui_running_now::new("lint-1", "Static audit", "Scanning AST", 3, 5, kui_running_now::RunningTaskState.Running);
    custom[6] = kui_running_now::new("idx-1", "Reindex search", "Uploading shards", 4, 5, kui_running_now::RunningTaskState.Running);

    // Test `RunningNowAlign.Start` + `header_chrome = true`
    var st_start: kui_running_now::State = kui_running_now::new("custom-start")
        .with_tasks(custom)
        .with_align(kui_running_now::RunningNowAlign.Start)
        .with_live_tick(false);
    let r_c, n_c, p_c = st_start.summary_counts();
    assert(r_c == 4 && n_c == 2 && p_c == 1);

    let base_start = kui_running_now::root_eid("custom-start");
    rn_frame(st_start, ui, dl, 1280.0, 760.0);

    // Plural "need you" (2 need you) + count "7" in popover header
    assert(ui_has_exact_text(ui, "need you"));
    assert(!ui_has_exact_text(ui, "needs you"));
    assert(ui_has_exact_text(ui, "7"));
    assert(ui_has_exact_text(ui, "DB migration"));
    assert(ui_has_exact_text(ui, "Reindex search"));

    // Popover aligned to Start edge of 720px header stage (left edge matches stage left!)
    let stage_b = ui.bounds_of(kui_running_now::stage_box_eid(base_start));
    let pop_b = ui.bounds_of(kui_running_now::popover_panel_eid(base_start));
    assert(abs(pop_b.origin.x - stage_b.origin.x) < 2.0);

    // Compare with `RunningNowAlign.End`: popover right edge matches stage right edge
    var st_end = kui_running_now::new("custom-end")
        .with_tasks(custom)
        .with_align(kui_running_now::RunningNowAlign.End)
        .with_live_tick(false);
    let base_end = kui_running_now::root_eid("custom-end");
    rn_frame(st_end, ui, dl, 1280.0, 760.0);
    let stage_b_end = ui.bounds_of(kui_running_now::stage_box_eid(base_end));
    let pop_b_end = ui.bounds_of(kui_running_now::popover_panel_eid(base_end));
    assert(abs((pop_b_end.origin.x + pop_b_end.size.width) - (stage_b_end.origin.x + stage_b_end.size.width)) < 2.0);

    // Test `header_chrome = false` + `RunningNowAlign.Start`
    var st_no_chrome = kui_running_now::new("no-chrome")
        .with_tasks(custom)
        .with_align(kui_running_now::RunningNowAlign.Start)
        .with_header_chrome(false)
        .with_live_tick(false);
    let base_nc = kui_running_now::root_eid("no-chrome");
    rn_frame(st_no_chrome, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_running_now::header_bar_eid(base_nc)) < 0);
    assert(!ui_has_exact_text(ui, "Kense"));
    let trig_b_nc = ui.bounds_of(kui_running_now::trig_eid(base_nc));
    let pop_b_nc = ui.bounds_of(kui_running_now::popover_panel_eid(base_nc));
    assert(abs(trig_b_nc.origin.x - pop_b_nc.origin.x) < 2.0);

    // Backwards-compatible `render(ui, st)` overload works cleanly
    ui.begin_frame(1280.0, 760.0);
    let alt_el = kui_running_now::render(ui, st_no_chrome);
    assert(alt_el.idx >= 0);
}

// 3. Trigger pill parity: dimensions, 8px hollow ring, singular/plural, paused-only, all-done, live aria
fn test_trigger_pill_states_dimensions_and_live_aria() {
    kui_ui::set_test_clock(true, 200.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui {};
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };

    // (A) Default state: 3 running · 1 needs you (singular!)
    var rn = kui_running_now::new("pill-parity").with_live_tick(false);
    let base = kui_running_now::root_eid("pill-parity");
    rn_frame(rn, ui, dl, 1280.0, 760.0);

    let trig_idx = find_node_by_eid(ui, kui_running_now::trig_eid(base));
    assert(trig_idx >= 0);
    let trig_nd .= ui.nodes[trig_idx];
    assert(abs(trig_nd.layout_bounds.size.height - 28.0) < 0.5);
    assert(abs(trig_nd.style.corners.top_left - 6.0) < 0.1);
    assert(trig_nd.style.role == kgpui::Role.Button);
    assert(trig_nd.style.expanded);
    assert(trig_nd.style.has_focus_ring);
    assert(trig_nd.style.has_shadow);

    // Trigger has 8px hollow circle indicator, NOT 14px spinning canvas arc
    assert(count_descendant_hollow_rings_8px(ui, trig_idx) == 1);
    assert(count_descendant_custom_tris_at_size(ui, trig_idx, 14.0) == 0);

    // Singular "needs you" and live dynamic aria_label
    assert(ui_has_exact_text(ui, "running"));
    assert(ui_has_exact_text(ui, "needs you"));
    let aria_1 = node_aria_str(ui, trig_idx);
    assert(str_contains(aria_1, "Background tasks: 3 running, 1 need you"));

    // (B) Paused-only state
    var paused_only: kui_running_now::RunningTask[..2] = [];
    paused_only.resize(2, kui_running_now::RunningTask {});
    paused_only[0] = kui_running_now::new("p1", "Job A", "Waiting", 1, 3, kui_running_now::RunningTaskState.Paused);
    paused_only[1] = kui_running_now::new("p2", "Job B", "Waiting", 2, 4, kui_running_now::RunningTaskState.Paused);
    var rn_p = kui_running_now::new("pill-paused").with_tasks(paused_only).with_live_tick(false);
    rn_frame(rn_p, ui, dl, 1280.0, 760.0);
    assert(ui_has_exact_text(ui, "paused"));
    assert(!ui_has_exact_text(ui, "All done"));
    let p_trig_idx = find_node_by_eid(ui, kui_running_now::trig_eid(kui_running_now::root_eid("pill-paused")));
    assert(count_descendant_hollow_rings_8px(ui, p_trig_idx) == 1);

    // (C) All Done state: hollow ring + "No tasks running" (NOT Check + "All done"!)
    var all_done: kui_running_now::RunningTask[..2] = [];
    all_done.resize(2, kui_running_now::RunningTask {});
    all_done[0] = kui_running_now::new("d1", "Done A", "Completed", 4, 4, kui_running_now::RunningTaskState.Done);
    all_done[1] = kui_running_now::new("d2", "Done B", "Completed", 3, 3, kui_running_now::RunningTaskState.Done);
    var rn_d = kui_running_now::new("pill-done").with_tasks(all_done).with_live_tick(false);
    rn_frame(rn_d, ui, dl, 1280.0, 760.0);
    assert(ui_has_exact_text(ui, "No tasks running"));
    assert(!ui_has_exact_text(ui, "All done"));
    let d_trig_idx = find_node_by_eid(ui, kui_running_now::trig_eid(kui_running_now::root_eid("pill-done")));
    assert(count_descendant_hollow_rings_8px(ui, d_trig_idx) == 1);

    // Chinese all-done pill text
    ui.chinese = true;
    rn_frame(rn_d, ui, dl, 1280.0, 760.0);
    assert(ui_has_exact_text(ui, "暂无运行任务"));
    assert(!ui_has_exact_text(ui, "全部完成"));
}

// 4. Popover layout parity, 15px progress rings, max_h(292)+scroll, shadow_lg, truncate, and Reset `any_done` gate
fn test_popover_visual_parity_and_reset_any_done_gate() {
    kui_ui::set_test_clock(true, 300.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui {};
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };

    var rn = kui_running_now::new("pop-parity").with_live_tick(false);
    let base = kui_running_now::root_eid("pop-parity");
    rn_frame(rn, ui, dl, 1280.0, 760.0);

    // Popover panel has width 348, shadow_lg, border, scroll list max_h(292) + Overflow.Scroll
    let pop_idx = find_node_by_eid(ui, kui_running_now::popover_panel_eid(base));
    assert(pop_idx >= 0);
    assert(abs(ui.nodes[pop_idx].layout_bounds.size.width - 348.0) < 0.5);
    assert(ui.nodes[pop_idx].style.has_shadow);

    let scroll_idx = find_node_by_eid(ui, kui_running_now::list_scroll_eid(base));
    assert(scroll_idx >= 0);
    assert(abs(ui.nodes[scroll_idx].style.max_height - 292.0) < 0.5);
    assert(ui.nodes[scroll_idx].style.overflow_y == kui_ui::Overflow.Scroll);
    // Scroll container clips at 292px while rows keep natural 52px height (no vertical squashing)
    assert(ui.nodes[scroll_idx].layout_bounds.size.height <= 292.5);
    let r1_idx = find_node_by_eid(ui, kui_running_now::row_eid(base, "refund"));
    assert(r1_idx >= 0 && abs(ui.nodes[r1_idx].layout_bounds.size.height - 52.0) < 0.5);
    // Task title, step text, and sub-step text nodes all have `.truncate()` enabled
    var trunc_title = false;
    var trunc_step = false;
    var trunc_sub = false;
    var ni: i64 = 0;
    while ni < ui.nodes.len {
        let nd .= ui.nodes[ni];
        if nd.payload == kui_ui::NodePayloadKind.Text && nd.data_len > 0 {
            let txt = ui.node_str(nd.data_offset, nd.data_len);
            if txt == "Refund review" && nd.style.truncate { trunc_title = true; }
            if txt == "Approve a $240 refund to Northwind" && nd.style.truncate { trunc_step = true; }
            if txt == "Parsed 184 source docs" && nd.style.truncate { trunc_sub = true; }
        }
        ni += 1;
    }
    assert(trunc_title && trunc_step && trunc_sub);

    // All 5 task rows render 15px progress rings (NOT 18px!)
    assert(count_descendant_custom_tris_at_size(ui, scroll_idx, 15.0) == 5);
    assert(count_descendant_custom_tris_at_size(ui, scroll_idx, 18.0) == 0);

    // Completed sub-steps on default expanded "ingest" use 12px pro_check_draw
    let fold_idx = find_node_by_eid(ui, kui_running_now::sub_fold_eid(base, "ingest"));
    assert(fold_idx >= 0);
    assert(count_descendant_custom_tris_at_size(ui, fold_idx, 12.0) == 2);

    // Reset button is NOT shown initially (no task is Done)
    assert(find_node_by_eid(ui, kui_running_now::reset_btn_eid(base)) < 0);

    // Pausing a task (non-default state, still no Done task) MUST NOT show Reset button!
    rn.pause_task("ingest");
    rn_frame(rn, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_running_now::reset_btn_eid(base)) < 0);

    // Resolving a NeedsYou blocker (non-default state, still no Done task) MUST NOT show Reset button!
    rn.open_task("refund");
    rn_frame(rn, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_running_now::reset_btn_eid(base)) < 0);

    // Once at least one task becomes Done, Reset button APPEARS and `pro_check_draw` (14px) renders!
    rn.tasks[0].state = kui_running_now::RunningTaskState.Done;
    rn.tasks[0].done = rn.tasks[0].total;
    rn_frame(rn, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_running_now::reset_btn_eid(base)) >= 0);
    assert(ui_has_exact_text(ui, "Reset"));
    let scroll_idx_after = find_node_by_eid(ui, kui_running_now::list_scroll_eid(base));
    assert(scroll_idx_after >= 0);
    assert(count_descendant_custom_tris_at_size(ui, scroll_idx_after, 14.0) == 1);

    // Clicking Reset restores default 5 tasks and hides Reset button again
    click_eid(ui, kui_running_now::reset_btn_eid(base));
    rn_frame(rn, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_running_now::reset_btn_eid(base)) < 0);
    let r_c, n_c, p_c = rn.summary_counts();
    assert(r_c == 3 && n_c == 1 && p_c == 1);
}

// 5. Full click interactions: Pause, Resume, Open blocker, row expand/collapse, Open Tasks, trigger toggle + events
fn test_click_interactions_and_typed_events() {
    kui_ui::set_test_clock(true, 400.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui {};
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };

    var rn = kui_running_now::new("clicks").with_live_tick(false);
    let base = kui_running_now::root_eid("clicks");
    rn_frame(rn, ui, dl, 1280.0, 760.0);

    // Pause "ingest" via Pause icon button
    click_eid(ui, kui_running_now::pause_btn_eid(base, "ingest"));
    rn_frame(rn, ui, dl, 1280.0, 760.0);
    assert(rn.tasks[0].state == kui_running_now::RunningTaskState.Paused);
    let r1, n1, p1 = rn.summary_counts();
    assert(r1 == 2 && n1 == 1 && p1 == 2);

    // Resume "ingest" via Resume icon button
    click_eid(ui, kui_running_now::resume_btn_eid(base, "ingest"));
    rn_frame(rn, ui, dl, 1280.0, 760.0);
    assert(rn.tasks[0].state == kui_running_now::RunningTaskState.Running);

    // Collapse "ingest" by clicking its row
    click_eid(ui, kui_running_now::row_eid(base, "ingest"));
    rn_frame(rn, ui, dl, 1280.0, 760.0);
    assert(!rn.has_expanded_task);
    assert(find_node_by_eid(ui, kui_running_now::sub_fold_eid(base, "ingest")) < 0);

    // Click "Open" on "refund" (NeedsYou -> Running, done 1 -> 2, step -> "Issue Stripe credit", toast shown!)
    click_eid(ui, kui_running_now::open_btn_eid(base, "refund"));
    rn_frame(rn, ui, dl, 1280.0, 760.0);
    assert(rn.tasks[1].state == kui_running_now::RunningTaskState.Running);
    assert(rn.tasks[1].done == 2);
    assert(rn.tasks[1].step == "Issue Stripe credit");
    assert(rn.has_expanded_task && rn.expanded_task_id == "refund");
    assert(ui_has_text(ui, "Opened blocker & resumed task"));

    // Overlay toast is absolute + overlay_layer and MUST NOT shift layout height when appearing/disappearing!
    let toast_idx = find_node_by_eid(ui, kui_running_now::toast_eid(base));
    assert(toast_idx >= 0);
    assert(ui.nodes[toast_idx].style.position == kui_ui::Position.Absolute);
    assert(ui.nodes[toast_idx].style.overlay_layer);
    let root_h_with_toast = ui.bounds_of(base).size.height;
    kui_ui::advance_test_clock(3.0);
    rn_frame(rn, ui, dl, 1280.0, 760.0);
    assert(!rn.has_toast);
    let root_h_without_toast = ui.bounds_of(base).size.height;
    assert(abs(root_h_with_toast - root_h_without_toast) < 0.5);

    // Click "Open Tasks" footer button -> overlay toast appears with zero height shift & emits OpenedAll
    click_eid(ui, kui_running_now::open_all_eid(base));
    rn_frame(rn, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "Opened Tasks workspace"));
    assert(abs(ui.bounds_of(base).size.height - root_h_without_toast) < 0.5);

    // Click trigger pill -> closes popover
    click_eid(ui, kui_running_now::trig_eid(base));
    rn_frame(rn, ui, dl, 1280.0, 760.0);
    assert(!rn.is_open());
    assert(find_node_by_eid(ui, kui_running_now::popover_panel_eid(base)) < 0);
    let trig_idx = find_node_by_eid(ui, kui_running_now::trig_eid(base));
    assert(!ui.nodes[trig_idx].style.expanded);

    // Verify all emitted typed events in exact order
    let evs = rn.drain_events();
    assert(evs.len == 6);
    match evs[0] { Paused ev => { assert(ev.id == "ingest"); }, _ => { assert(false); } }
    match evs[1] { Resumed ev => { assert(ev.id == "ingest"); }, _ => { assert(false); } }
    match evs[2] { OpenedTask ev => { assert(ev.id == "ingest"); }, _ => { assert(false); } }
    match evs[3] { OpenedTask ev => { assert(ev.id == "refund"); }, _ => { assert(false); } }
    match evs[4] { OpenedAll => {}, _ => { assert(false); } }
    match evs[5] { OpenChanged ev => { assert(!ev.open); }, _ => { assert(false); } }
    assert(rn.events().len == 0);
}

// 6. Live tick MUST still advance under reduced motion + toast MUST auto-expire under reduced motion + springs animate under normal motion
fn test_live_tick_and_toast_expiry_under_reduced_motion_and_springs() {
    kui_ui::set_test_clock(true, 500.0);
    defer kui_ui::set_test_clock(false);

    // (A) Reduced motion (`ui.reduced_motion = true` AND global `theme_global_mut().reduced_motion = true`):
    //     live_tick MUST still advance every 4.2s and toast MUST still expire at >= 2.60s!
    kui::theme_global_mut().reduced_motion = true;
    defer { kui::theme_global_mut().reduced_motion = false; }

    var ui = kui_ui::Ui {};
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };

    var single: kui_running_now::RunningTask[..1] = [];
    single.resize(1, kui_running_now::RunningTask {});
    let sub_s: (const u8[:])[3] = ["Step zero", "Step one", "Final step"];
    single[0] = kui_running_now::new("solo", "Solo job", "Step one", 1, 3, kui_running_now::RunningTaskState.Running)
        .with_sub_steps(sub_s);

    var rn = kui_running_now::new("rm-tick").with_tasks(single).with_live_tick(true);
    let base = kui_running_now::root_eid("rm-tick");

    // Frame 0 at t=500.0 -> requests RAF because live_tick is true!
    rn_frame(rn, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);
    assert(rn.tasks[0].done == 1);

    // Advance 4.3s -> t=504.3 -> MUST tick even under reduced motion (`done: 1 -> 2`, `step -> "Final step"`)
    kui_ui::advance_test_clock(4.3);
    rn_frame(rn, ui, dl, 1280.0, 760.0);
    assert(rn.tasks[0].done == 2);
    assert(rn.tasks[0].step == "Final step");
    assert(rn.tasks[0].state == kui_running_now::RunningTaskState.Running);

    // Advance another 4.3s -> t=508.6 -> transitions to Done (`done == 3`, `step == "Completed"`, Reset button shown!)
    kui_ui::advance_test_clock(4.3);
    rn_frame(rn, ui, dl, 1280.0, 760.0);
    assert(rn.tasks[0].done == 3);
    assert(rn.tasks[0].state == kui_running_now::RunningTaskState.Done);
    assert(rn.tasks[0].step == "Completed");
    assert(find_node_by_eid(ui, kui_running_now::reset_btn_eid(base)) >= 0);

    // Trigger toast under reduced motion -> visible at +1.0s, requests RAF, expires cleanly at +2.7s!
    rn.open_all_tasks(false);
    rn_frame(rn, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "Opened Tasks workspace"));
    assert(ui.needs_redraw);

    kui_ui::advance_test_clock(1.0);
    rn_frame(rn, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "Opened Tasks workspace"));
    assert(ui.needs_redraw);

    kui_ui::advance_test_clock(1.7);
    rn_frame(rn, ui, dl, 1280.0, 760.0);
    assert(!ui_has_text(ui, "Opened Tasks workspace"));
    assert(!rn.has_toast);

    // (B) Normal motion: verify `pro_popover_presence` exit animation and `rn-stage-h` spring (`404 <-> 64`)
    kui::theme_global_mut().reduced_motion = false;
    var ui2 = kui_ui::Ui {};
    ui2.reduced_motion = false;
    var rn2 = kui_running_now::new("motion-rn").with_live_tick(false);
    let base2 = kui_running_now::root_eid("motion-rn");

    rn_frame(rn2, ui2, dl, 1280.0, 760.0);
    let stage_open_h = ui2.nodes[find_node_by_eid(ui2, kui_running_now::stage_box_eid(base2))].style.min_height;
    assert(abs(stage_open_h - 404.0) < 0.5);

    // Close popover: mid-exit (t + 0.05s) popover is STILL mounted with intermediate opacity and stage_min_h is between 64 and 404!
    rn2.set_open(false);
    rn_frame(rn2, ui2, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.05);
    rn_frame(rn2, ui2, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui2, kui_running_now::popover_panel_eid(base2)) >= 0);
    let mid_h = ui2.nodes[find_node_by_eid(ui2, kui_running_now::stage_box_eid(base2))].style.min_height;
    assert(mid_h > 64.5 && mid_h < 403.5);
    assert(ui2.needs_redraw);

    // After full settle (+1.0s), popover unmounts and stage_min_h settles at 64.0
    kui_ui::advance_test_clock(1.0);
    rn_frame(rn2, ui2, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui2, kui_running_now::popover_panel_eid(base2)) < 0);
    let settled_h = ui2.nodes[find_node_by_eid(ui2, kui_running_now::stage_box_eid(base2))].style.min_height;
    assert(abs(settled_h - 64.0) < 0.5);

    // Re-open, advance ring target via open_task("refund"), verify 0.34s ring spring & pro_fold animate
    rn2.set_open(true);
    kui_ui::advance_test_clock(0.5);
    rn_frame(rn2, ui2, dl, 1280.0, 760.0);
    rn2.open_task("refund");
    rn_frame(rn2, ui2, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.08);
    rn_frame(rn2, ui2, dl, 1280.0, 760.0);
    assert(ui2.needs_redraw);
    let ring_st .= ui2.state_of(kui_running_now::ring_eid(base2, "refund"));
    let ring_v, ring_moving = ring_st.primary_slide.value(false);
    assert(ring_moving);
    assert(ring_v > 0.33 && ring_v < 0.67);
}

// 7. Full keyboard navigation (`Up`/`Down`/`Return`/`Space`/`Escape`) & Region ARIA
fn test_keyboard_navigation_and_region_aria() {
    kui_ui::set_test_clock(true, 600.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui {};
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };

    var rn = kui_running_now::new("kbd-rn").with_live_tick(false);
    let base = kui_running_now::root_eid("kbd-rn");
    rn_frame(rn, ui, dl, 1280.0, 760.0);

    // Root ARIA: Role.Region + aria_label
    let root_idx = find_node_by_eid(ui, base);
    assert(root_idx >= 0);
    assert(ui.nodes[root_idx].style.role == kgpui::Role.Region);
    assert(str_contains(node_aria_str(ui, root_idx), "Running now status"));

    // Focus trigger pill & press Escape -> closes popover
    ui.set_focus(kui_running_now::trig_eid(base), true);
    press_key(ui, "Escape");
    rn_frame(rn, ui, dl, 1280.0, 760.0);
    assert(!rn.is_open());

    // Press Down while closed -> opens popover & highlights row 0 ("ingest")
    press_key(ui, "ArrowDown");
    rn_frame(rn, ui, dl, 1280.0, 760.0);
    assert(rn.is_open());
    assert(rn.has_highlighted_row && rn.highlighted_row == 0);

    // Press Up from row 0 -> wraps to last row (4: "leads")
    press_key(ui, "ArrowUp");
    rn_frame(rn, ui, dl, 1280.0, 760.0);
    assert(rn.has_highlighted_row && rn.highlighted_row == 4);

    // Press Down from row 4 -> wraps to 0; Down again -> row 1 ("refund", NeedsYou)
    press_key(ui, "ArrowDown");
    rn_frame(rn, ui, dl, 1280.0, 760.0);
    assert(rn.highlighted_row == 0);
    press_key(ui, "ArrowDown");
    rn_frame(rn, ui, dl, 1280.0, 760.0);
    assert(rn.highlighted_row == 1);

    // Press Return while row 1 is highlighted -> activates open_task("refund"), resolves NeedsYou!
    press_key(ui, "Return");
    rn_frame(rn, ui, dl, 1280.0, 760.0);
    assert(rn.is_open());
    assert(rn.tasks[1].state == kui_running_now::RunningTaskState.Running);
    assert(rn.tasks[1].done == 2);
    assert(rn.has_expanded_task && rn.expanded_task_id == "refund");

    // Press Escape -> closes popover; then Space while closed (no highlighted row effect) -> re-opens!
    press_key(ui, "Escape");
    rn_frame(rn, ui, dl, 1280.0, 760.0);
    assert(!rn.is_open());

    press_key(ui, "Space");
    rn_frame(rn, ui, dl, 1280.0, 760.0);
    assert(rn.is_open());

    // Focus root directly (`base`) + Escape closes, Up opens at last row (4), Return expands row 4
    ui.set_focus(base, true);
    press_key(ui, "Escape");
    rn_frame(rn, ui, dl, 1280.0, 760.0);
    assert(!rn.is_open());

    press_key(ui, "ArrowUp");
    rn_frame(rn, ui, dl, 1280.0, 760.0);
    assert(rn.is_open());
    assert(rn.has_highlighted_row && rn.highlighted_row == 4);

    press_key(ui, "Return");
    rn_frame(rn, ui, dl, 1280.0, 760.0);
    assert(rn.has_expanded_task && rn.expanded_task_id == "leads");
}

// 8. Loading skeleton & Empty states (popover empty + standalone pro_empty_state)
fn test_loading_and_empty_states() {
    kui_ui::set_test_clock(true, 700.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui {};
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };

    // (A) Loading skeleton
    var rn_load = kui_running_now::new("rn-load").with_loading(true);
    let base_l = kui_running_now::root_eid("rn-load");
    rn_frame(rn_load, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, base_l) >= 0);
    assert(find_node_by_eid(ui, kui_running_now::trig_eid(base_l)) < 0);
    assert(!ui_has_text(ui, "Ingest pipeline"));

    // (B) Empty with header chrome + open popover -> "No tasks running" in pill & "No background tasks right now." in popover
    var rn_empty_pop = kui_running_now::new("rn-empty-pop").with_empty(true).with_open(true);
    rn_frame(rn_empty_pop, ui, dl, 1280.0, 760.0);
    assert(ui_has_exact_text(ui, "No tasks running"));
    assert(ui_has_exact_text(ui, "No background tasks right now."));
    assert(ui_has_exact_text(ui, "0"));
    assert(!ui_has_text(ui, "Ingest pipeline"));

    // (C) Empty standalone (`empty && !header_chrome && !open`) -> pro_empty_state
    var rn_empty_standalone = kui_running_now::new("rn-empty-sa")
        .with_empty(true)
        .with_header_chrome(false)
        .with_open(false);
    rn_frame(rn_empty_standalone, ui, dl, 1280.0, 760.0);
    assert(ui_has_exact_text(ui, "No tasks running"));
    assert(ui_has_exact_text(ui, "Background agent jobs appear here."));

    // Chinese empty standalone
    ui.chinese = true;
    rn_frame(rn_empty_standalone, ui, dl, 1280.0, 760.0);
    assert(ui_has_exact_text(ui, "暂无运行任务"));
    assert(ui_has_exact_text(ui, "后台智能体作业将汇总在此。"));
}

// 9. Responsive Desktop (1280x760), Mobile (390x760 & padded ultra-narrow < 380px), Dark/Light, EN/ZH
fn test_responsive_desktop_mobile_ultra_narrow_and_themes() {
    kui_ui::set_test_clock(true, 800.0);
    defer kui_ui::set_test_clock(false);
    defer { kui::theme_global_mut().set_mode(kui::ThemeMode.Light); }

    var ui = kui_ui::Ui {};
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };

    var rn = kui_running_now::new("resp-rn").with_live_tick(false);
    let base = kui_running_now::root_eid("resp-rn");

    // (A) Desktop 1280x760 Light: full pill labels, popover width 348px, zero overflow
    kui::theme_global_mut().set_mode(kui::ThemeMode.Light);
    ui.dark_mode = false;
    rn_frame(rn, ui, dl, 1280.0, 760.0);
    rn_frame(rn, ui, dl, 1280.0, 760.0);
    assert(ui_has_exact_text(ui, "running"));
    assert(ui_has_exact_text(ui, "needs you"));
    assert(abs(ui.bounds_of(kui_running_now::popover_panel_eid(base)).size.width - 348.0) < 0.5);
    assert_no_horizontal_overflow(ui, 1280.0);

    // (B) Mobile 390x760 padded 16px each side (358px < 380px ultra-narrow, matching AffectProStage!) in Dark theme
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    ui.dark_mode = true;
    rn_frame(rn, ui, dl, 390.0, 760.0, 16.0);
    rn_frame(rn, ui, dl, 390.0, 760.0, 16.0);
    assert(rn.measured_width < 380.0);
    // Compact ultra-narrow pill omits words "running" and "needs you" when both > 0 (matching b9_running_now_rust_mob.png!)
    assert(!ui_has_exact_text(ui, "running"));
    assert(!ui_has_exact_text(ui, "needs you"));
    assert(ui_has_exact_text(ui, "3"));
    assert(ui_has_exact_text(ui, "1"));
    let mob_pop_w = ui.bounds_of(kui_running_now::popover_panel_eid(base)).size.width;
    assert(mob_pop_w >= 260.0 && mob_pop_w <= 340.0);
    assert_no_horizontal_overflow(ui, 390.0);

    // (C) Unpadded mobile 390x760 (width 390 >= 380): full pill labels, popover width 348px, zero overflow
    rn_frame(rn, ui, dl, 390.0, 760.0, 0.0);
    rn_frame(rn, ui, dl, 390.0, 760.0, 0.0);
    assert(ui_has_exact_text(ui, "running"));
    assert(ui_has_exact_text(ui, "needs you"));
    assert(abs(ui.bounds_of(kui_running_now::popover_panel_eid(base)).size.width - 348.0) < 0.5);
    assert_no_horizontal_overflow(ui, 390.0);

    // (D) Direct ultra-narrow viewport 340x760: popover clamped to 340 - 24 = 316px, compact pill, zero overflow
    rn_frame(rn, ui, dl, 340.0, 760.0, 0.0);
    rn_frame(rn, ui, dl, 340.0, 760.0, 0.0);
    assert(!ui_has_exact_text(ui, "running"));
    assert(!ui_has_exact_text(ui, "needs you"));
    assert(abs(ui.bounds_of(kui_running_now::popover_panel_eid(base)).size.width - 316.0) < 1.0);
    assert_no_horizontal_overflow(ui, 340.0);

    // (E) Extreme narrow 280x760: popover clamped at minimum 260px, zero overflow
    rn_frame(rn, ui, dl, 280.0, 760.0, 0.0);
    rn_frame(rn, ui, dl, 280.0, 760.0, 0.0);
    assert(abs(ui.bounds_of(kui_running_now::popover_panel_eid(base)).size.width - 260.0) < 1.0);
    assert_no_horizontal_overflow(ui, 280.0);

    // (F) Chinese localization via global `UiLanguage.Chinese` on Desktop
    kui::set_ui_language(kui::UiLanguage.Chinese);
    defer kui::set_ui_language(kui::UiLanguage.English);
    rn_frame(rn, ui, dl, 1280.0, 760.0, 0.0);
    assert(ui_has_exact_text(ui, "智能体"));
    assert(ui_has_exact_text(ui, "运行中"));
    assert(ui_has_exact_text(ui, "待你处理"));
    assert(ui_has_exact_text(ui, "后台智能体任务"));
    assert(ui_has_exact_text(ui, "打开全部任务"));
}

// 10. Demo session isolation (`previews[16]` + `begin_demo`)
fn test_demo_session_isolation() {
    kui_ui::set_test_clock(true, 900.0);
    defer kui_ui::set_test_clock(false);

    var ui_a = kui_ui::Ui {};
    ui_a.reduced_motion = true;
    ui_a.preview_slot = 0;

    var ui_b = kui_ui::Ui {};
    ui_b.reduced_motion = true;
    ui_b.preview_slot = 1;

    var dl = kui_ui::DrawList { .. };

    rn_demo_frame(ui_a, dl, 1280.0, 760.0);
    rn_demo_frame(ui_b, dl, 1280.0, 760.0);

    let base_a = kui_running_now::root_eid("running-now");
    let base_b = kui_running_now::root_eid("running-now-1");

    // Both start open
    assert(find_node_by_eid(ui_a, kui_running_now::popover_panel_eid(base_a)) >= 0);
    assert(find_node_by_eid(ui_b, kui_running_now::popover_panel_eid(base_b)) >= 0);

    // Close slot 0 -> slot 1 stays open!
    click_eid(ui_a, kui_running_now::trig_eid(base_a));
    rn_demo_frame(ui_a, dl, 1280.0, 760.0);
    rn_demo_frame(ui_b, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui_a, kui_running_now::popover_panel_eid(base_a)) < 0);
    assert(find_node_by_eid(ui_b, kui_running_now::popover_panel_eid(base_b)) >= 0);

    // Fresh Ui on slot 0 re-initializes cleanly via `begin_demo` (starts open again!)
    var ui_a_fresh = kui_ui::Ui {};
    ui_a_fresh.reduced_motion = true;
    ui_a_fresh.preview_slot = 0;
    rn_demo_frame(ui_a_fresh, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui_a_fresh, kui_running_now::popover_panel_eid(base_a)) >= 0);
}

fn main() {
    test_rust_unit_default_tasks_compute_expected_summary_and_progress();
    test_rust_unit_completed_state_reports_full_progress_regardless_of_done_field();
    test_custom_dynamic_tasks_align_and_no_header_chrome();
    test_trigger_pill_states_dimensions_and_live_aria();
    test_popover_visual_parity_and_reset_any_done_gate();
    test_click_interactions_and_typed_events();
    test_live_tick_and_toast_expiry_under_reduced_motion_and_springs();
    test_keyboard_navigation_and_region_aria();
    test_loading_and_empty_states();
    test_responsive_desktop_mobile_ultra_narrow_and_themes();
    test_demo_session_isolation();
    print("running_now_test: all 11 parity tests passed!\n");
}
