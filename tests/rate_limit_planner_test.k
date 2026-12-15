// Comprehensive parity tests for KUI `rate-limit-planner` (RateLimitPlanner):
//   1. Direct 1:1 port of Rust unit test `default_overlap_exceeds_ceiling_and_spread_out_eliminates_overflow`
//   2. Full Rust public API, fluent builders, `compute_load_summary`, `format_clock_hhmm`,
//      custom dynamic runs/limits/buffers/start_hour, >7 arbitrary dynamic runs (no 7-slot cap or
//      resurrection bug), and typed events (`RunsChanged`, `SelectedChanged`, `SpreadOut`)
//   3. Real mouse bar dragging (`cursor_ew_resize`, 10-minute snap, `0.01s` drag spring vs `0.38s`
//      settle, pinned run stays anchored, bar click keeps selection while who-pill click toggles off)
//   4. Real chart hover scrubbing + crosshair + floating `pro_popover_presence` tooltip (hiding
//      Peak callout during hover and restoring it on leave)
//   5. Real lane hover spotlight (`hovered_id`, smooth opacity dimming, selected-run curve overlay,
//      remove button appearing on hover/select for movable runs and clicking to remove)
//   6. Keyboard navigation (`Left`/`Right` ±15m, `Shift+Left`/`Shift+Right` ±60m, `Backspace`/`Delete`
//      remove; pinned run ignores shifts & deletes)
//   7. `add_run`, `remove_run`, and `spread_out` guard (`runs.len < 2` is a no-op with no toast/events)
//   8. Loading skeleton state & Empty state (`"No scheduled agent runs"` + `"Load 4-agent schedule"` CTA)
//   9. Reduced motion (`ui.reduced_motion` + `kui::disabled_motion()`) & overlay `pro_timed_toast`
//      (ZERO card height push, STILL expires after 2.60s under reduced motion)
//  10. Visual parity: vertical linear-gradient Gouraud area fill, fine red `-45deg` overflow hatching,
//      `pro_card_shadow`, `Role.Group`/`Role.Button`/ARIA/`focus_ring`, Dark mode, EN & ZH localization
//  11. Responsive layout on Desktop (`1280x760`) & Mobile (`390x760`) with ZERO horizontal overflow
//  12. Session-isolated `demo(ui)` (`previews[16]` + `begin_demo`) & `render_rate_limit_planner`

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.rate_limit_planner;

fn rlp_frame(
    planner: kui_rate_limit_planner::RateLimitPlanner&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = planner.render(ui);
    let root = kui_ui::div(ui).w_full().min_h(h).flex_col().child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn rlp_demo_frame(
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = kui_rate_limit_planner::demo(ui);
    let root = kui_ui::div(ui).w_full().min_h(h).flex_col().child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn hover_at(ui: kui_ui::Ui&, x: f32, y: f32) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x, y: y, .. }, "");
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

fn press_key(ui: kui_ui::Ui&, key_name: const u8[:], shift: bool = false) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyDown, shift: shift, .. }, key_name);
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

fn find_chart_canvas_tri_count(ui: const kui_ui::Ui&, chart_eid: u64) -> i32 {
    let c_idx = find_node_by_eid(ui, chart_eid);
    if c_idx < 0 { return 0; }
    var cur = ui.nodes[c_idx].first_child;
    while cur >= 0 {
        let nd .= ui.nodes[cur];
        if nd.payload == kui_ui::NodePayloadKind.CustomTris {
            return nd.tri_count;
        }
        cur = nd.next_sibling;
    }
    0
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

// 1. Direct 1:1 port of Rust unit test `default_overlap_exceeds_ceiling_and_spread_out_eliminates_overflow`
fn test_rust_unit_default_overlap_exceeds_ceiling_and_spread_out_eliminates_overflow() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var planner = kui_rate_limit_planner::new("test-rlp");
    let before = planner.summary();
    assert(before.health == kui_rate_limit_planner::LimitHealth.Over);
    assert(before.peak_tpm > planner.limit());
    // Verify exact default peak matches Rust screenshot (~146k at 12:20, ~33M total tokens)
    assert(kui_rate_limit_planner::format_clock_hhmm(before.peak_min) == "12:20");
    assert(kui_rate_limit_planner::format_k(before.peak_tpm) == "146k");
    assert(round(before.total_tokens / 1000000.0) as i64 == 33);

    // Pinned run ("Inbox triage" at 08:00) stays anchored while overlapping runs separate
    planner.spread_out();
    assert(planner.runs()[0].start_min == 8 * 60);
    let after = planner.summary();
    assert(after.health == kui_rate_limit_planner::LimitHealth.Under);
    assert(after.peak_tpm < planner.limit() * 0.80);
    assert(kui_rate_limit_planner::format_clock_hhmm(11 * 60 + 30) == "11:30");
    assert(kui_rate_limit_planner::format_clock_hhmm(-60) == "23:00");
    assert(kui_rate_limit_planner::format_clock_hhmm(0) == "00:00");
    assert(kui_rate_limit_planner::format_clock_hhmm(1440) == "00:00");

    // Verify SpreadOut + RunsChanged events were emitted
    let evs = planner.drain_events();
    assert(evs.len == 2);
    let is_spread = match evs[0] { SpreadOut _ => true, _ => false };
    let is_changed = match evs[1] { RunsChanged _ => true, _ => false };
    assert(is_spread);
    assert(is_changed);
    assert(planner.events().len == 0);
}

// 2. Custom dynamic runs, limits, buffers, start_hour, builders, Close health, and >7 dynamic runs
fn test_custom_dynamic_runs_limits_and_arbitrary_add_remove() {
    kui_ui::set_test_clock(true, 110.0);
    defer kui_ui::set_test_clock(false);

    var custom_runs: kui_rate_limit_planner::PlannedRun[..4] = [];
    custom_runs.resize(2, kui_rate_limit_planner::PlannedRun {});
    custom_runs[0] = kui_rate_limit_planner::new("alpha", "Alpha batch", 9 * 60, 85000.0)
        .with_name_zh("阿尔法批处理")
        .with_rise_min(30.0)
        .with_half_life_min(60.0)
        .with_color_idx(4)
        .with_pinned_running(true);
    custom_runs[1] = kui_rate_limit_planner::new("beta", "Beta sync", 17 * 60, 42000.0)
        .with_rise_min(40.0)
        .with_half_life_min(50.0)
        .with_color_idx(5);

    // Visual span clamping & load curve sanity
    assert(abs(kui_rate_limit_planner::visual_span_min(custom_runs[0]) - (30.0 + 60.0 * 2.1)) < 0.01);
    assert(abs(kui_rate_limit_planner::load_at_minute(custom_runs[0], 9 * 60 + 30) - 85000.0) < 1.0);
    assert(abs(kui_rate_limit_planner::load_at_minute(custom_runs[0], 9 * 60 + 90) - 42500.0) < 5.0);

    var planner = kui_rate_limit_planner::new("custom-rlp")
        .with_title("Org TPM budget")
        .with_title_zh("组织 TPM 预算")
        .with_limit(100000.0)
        .with_buffer(0.75)
        .with_start_hour(0)
        .with_runs(custom_runs)
        .with_selected("beta");

    assert(planner.runs().len == 2);
    assert(planner.limit() == 100000.0);
    assert(planner.buffer == 0.75);
    assert(planner.start_hour == 0);
    assert(planner.has_selected && planner.selected_id == "beta");

    // 85k peak with 100k limit & 75% buffer -> Close!
    let s_close = planner.summary();
    assert(s_close.health == kui_rate_limit_planner::LimitHealth.Close);

    // Add 10 dynamic runs (>7 runs!) -> no 7-slot cap and next_seq increments cleanly without resurrection
    var k: i64 = 0;
    while k < 10 {
        planner.add_run();
        k += 1;
    }
    assert(planner.runs().len == 12);
    assert(planner.runs()[2].id == "run-11");
    assert(planner.runs()[2].name == "Churn signals");
    assert(planner.runs()[3].id == "run-12");
    assert(planner.runs()[3].name == "Nightly evals");
    assert(planner.runs()[4].id == "run-13");
    assert(planner.runs()[4].name == "Docs sync");
    assert(planner.runs()[11].id == "run-20");

    // Remove run-11 and add again -> must get run-21, NOT resurrect run-11!
    assert(planner.remove_run("run-11"));
    assert(planner.runs().len == 11);
    assert(!planner.remove_run("non-existent"));
    planner.add_run();
    assert(planner.runs().len == 12);
    assert(planner.runs()[11].id == "run-21");
}

// 3. `spread_out` guard when `runs.len < 2` (0 or 1 runs -> no-op, no toast, no events)
fn test_spread_out_guard_for_fewer_than_two_runs() {
    kui_ui::set_test_clock(true, 120.0);
    defer kui_ui::set_test_clock(false);

    var one_run: kui_rate_limit_planner::PlannedRun[..2] = [];
    one_run.resize(1, kui_rate_limit_planner::PlannedRun {});
    one_run[0] = kui_rate_limit_planner::new("solo", "Solo job", 10 * 60, 140000.0);

    var p1 = kui_rate_limit_planner::new("guard-one").with_runs(one_run);
    p1.spread_out();
    assert(p1.runs()[0].start_min == 10 * 60);
    assert(!p1.toast_active);
    assert(p1.events().len == 0);

    var p0 = kui_rate_limit_planner::new("guard-zero").with_empty(true);
    p0.spread_out();
    assert(p0.runs().len == 0);
    assert(!p0.toast_active);
    assert(p0.events().len == 0);
}

// 4. Real mouse bar dragging (`cursor_ew_resize`, 10-min snap, `0.01s` dragging spring vs `0.38s` settle,
//    pinned run stays anchored, bar click keeps selected, who-pill toggles selection)
fn test_mouse_bar_drag_10min_snap_and_selection_rules() {
    kui_ui::set_test_clock(true, 200.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    ui.reduced_motion = false;

    var planner = kui_rate_limit_planner::new("drag-rlp");
    rlp_frame(planner, ui, dl, 1280.0, 760.0);

    let base = kui_rate_limit_planner::root_eid("drag-rlp");
    let bar_res = kui_rate_limit_planner::bar_eid(base, "research");
    let bar_tri = kui_rate_limit_planner::bar_eid(base, "triage");
    let who_res = kui_rate_limit_planner::who_btn_eid(base, "research");
    let chart_b = ui.bounds_of(kui_rate_limit_planner::chart_hit_eid(base));
    assert(chart_b.size.width > 400.0);

    // Movable bar has ResizeLeftRight cursor (`cursor_ew_resize`); pinned bar does not
    let res_node = find_node_by_eid(ui, bar_res);
    let tri_node = find_node_by_eid(ui, bar_tri);
    assert(res_node >= 0 && tri_node >= 0);
    assert(ui.nodes[res_node].style.cursor == kgpui::CursorStyle.ResizeLeftRight);
    assert(ui.nodes[tri_node].style.cursor != kgpui::CursorStyle.ResizeLeftRight);

    // Frame 2: MouseDown on `research` bar -> selects it & starts drag
    let res_b = ui.bounds_of(bar_res);
    let start_x = res_b.origin.x + res_b.size.width * 0.5;
    let start_y = res_b.origin.y + res_b.size.height * 0.5;
    let init_start = planner.runs()[1].start_min; // 11:00 = 660
    assert(init_start == 660);

    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: start_x, y: start_y, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: start_x, y: start_y, button: 1, clicks: 1, .. }, "");
    rlp_frame(planner, ui, dl, 1280.0, 760.0);

    assert(planner.has_selected && planner.selected_id == "research");
    assert(planner.drag_active && planner.drag_run_idx == 1);

    // Frame 3: Drag right by ~2.5 hours (+150m -> should snap to 10-minute multiple)
    let dx_2h30 = (152.0 / 1440.0) * chart_b.size.width;
    kui_ui::advance_test_clock(0.016);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: start_x + dx_2h30, y: start_y, .. }, "");
    rlp_frame(planner, ui, dl, 1280.0, 760.0);

    let dragged_start = planner.runs()[1].start_min;
    assert(dragged_start > init_start);
    assert((dragged_start % 10) == 0); // 10-minute snap!
    assert(dragged_start == 660 + 150); // 13:30 = 810
    // While actively dragging (0.01s spring), bar tracks target closely after 16ms
    kui_ui::advance_test_clock(0.02);
    rlp_frame(planner, ui, dl, 1280.0, 760.0);
    let dragged_bar_x = ui.bounds_of(bar_res).origin.x;
    assert(dragged_bar_x > res_b.origin.x + dx_2h30 * 0.85);

    // Frame 4: Release mouse -> drag ends, selection stays on `research`
    kui_ui::advance_test_clock(0.016);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: start_x + dx_2h30, y: start_y, button: 1, clicks: 1, .. }, "");
    rlp_frame(planner, ui, dl, 1280.0, 760.0);
    assert(!planner.drag_active);
    assert(planner.has_selected && planner.selected_id == "research");

    // Clicking the ALREADY selected bar again must KEEP it selected (never toggle off!)
    kui_ui::advance_test_clock(0.5);
    rlp_frame(planner, ui, dl, 1280.0, 760.0);
    click_eid(ui, bar_res);
    rlp_frame(planner, ui, dl, 1280.0, 760.0);
    assert(planner.has_selected && planner.selected_id == "research");

    // Clicking `who_pill` of selected run toggles selection OFF
    click_eid(ui, who_res);
    rlp_frame(planner, ui, dl, 1280.0, 760.0);
    assert(!planner.has_selected);

    // Attempting to drag pinned `triage` bar selects it but NEVER moves it
    let tri_b = ui.bounds_of(bar_tri);
    let tx = tri_b.origin.x + tri_b.size.width * 0.5;
    let ty = tri_b.origin.y + tri_b.size.height * 0.5;
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: tx, y: ty, button: 1, clicks: 1, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: tx + 120.0, y: ty, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: tx + 120.0, y: ty, button: 1, clicks: 1, .. }, "");
    rlp_frame(planner, ui, dl, 1280.0, 760.0);
    assert(planner.has_selected && planner.selected_id == "triage");
    assert(planner.runs()[0].start_min == 8 * 60);
    assert(!planner.drag_active);
}

// 5. Real chart hover scrubbing + crosshair + floating `pro_popover_presence` tooltip
//    (hiding Peak callout during hover and restoring it when pointer leaves)
fn test_chart_hover_scrub_popover_and_peak_callout_hide() {
    kui_ui::set_test_clock(true, 300.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    ui.reduced_motion = true;

    var planner = kui_rate_limit_planner::new("scrub-rlp");
    rlp_frame(planner, ui, dl, 1280.0, 760.0);

    let base = kui_rate_limit_planner::root_eid("scrub-rlp");
    let chart_eid = kui_rate_limit_planner::chart_hit_eid(base);
    let tip_eid = kui_rate_limit_planner::hov_tip_eid(base);
    let peak_eid = kui_rate_limit_planner::peak_callout_eid(base);

    // Initially: Peak callout is visible, hover tooltip is absent
    assert(find_node_by_eid(ui, peak_eid) >= 0);
    assert(find_node_by_eid(ui, tip_eid) < 0);
    let base_tris = find_chart_canvas_tri_count(ui, chart_eid);
    assert(base_tris > 100);

    // Hover near 12:00 (25% across 06:00..06:00 chart)
    let cb = ui.bounds_of(chart_eid);
    hover_at(ui, cb.origin.x + cb.size.width * 0.25, cb.origin.y + cb.size.height * 0.5);
    rlp_frame(planner, ui, dl, 1280.0, 760.0);

    assert(planner.has_hover_chart_frac);
    assert(abs(planner.hover_chart_frac - 0.25) < 0.02);
    // Peak callout MUST hide while hovering chart; floating popover tooltip MUST appear!
    assert(find_node_by_eid(ui, peak_eid) < 0);
    assert(find_node_by_eid(ui, tip_eid) >= 0);
    assert(ui_has_text(ui, "12:00 · "));
    // Crosshair + dot added vertices to chart canvas
    let scrub_tris = find_chart_canvas_tri_count(ui, chart_eid);
    assert(scrub_tris > base_tris);

    // Move away -> tooltip hides and Peak callout reappears
    hover_at(ui, 2.0, 2.0);
    rlp_frame(planner, ui, dl, 1280.0, 760.0);
    assert(!planner.has_hover_chart_frac);
    assert(find_node_by_eid(ui, peak_eid) >= 0);
    assert(find_node_by_eid(ui, tip_eid) < 0);
}

// 6. Real lane hover spotlight (`hovered_id`, opacity dimming, selected-run curve, remove button)
fn test_lane_hover_spotlight_and_remove_button() {
    kui_ui::set_test_clock(true, 400.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    ui.reduced_motion = true;

    var planner = kui_rate_limit_planner::new("spot-rlp");
    rlp_frame(planner, ui, dl, 1280.0, 760.0);

    let base = kui_rate_limit_planner::root_eid("spot-rlp");
    let chart_eid = kui_rate_limit_planner::chart_hit_eid(base);
    let lane_res = kui_rate_limit_planner::lane_eid(base, "research");
    let lane_rep = kui_rate_limit_planner::lane_eid(base, "report");
    let rm_res = kui_rate_limit_planner::rm_eid(base, "research");
    let rm_tri = kui_rate_limit_planner::rm_eid(base, "triage");

    let base_tris = find_chart_canvas_tri_count(ui, chart_eid);
    assert(find_node_by_eid(ui, rm_res) < 0);

    // Hover `research` lane -> spotlight dims `report` to 0.58, paints single-run curve, reveals `rm` button
    let res_lb = ui.bounds_of(lane_res);
    hover_at(ui, res_lb.origin.x + 24.0, res_lb.origin.y + res_lb.size.height * 0.5);
    rlp_frame(planner, ui, dl, 1280.0, 760.0);

    assert(planner.has_hovered && planner.hovered_id == "research");
    let res_ni = find_node_by_eid(ui, lane_res);
    let rep_ni = find_node_by_eid(ui, lane_rep);
    assert(res_ni >= 0 && rep_ni >= 0);
    assert(ui.nodes[res_ni].style.opacity > 0.98);
    assert(abs(ui.nodes[rep_ni].style.opacity - 0.58) < 0.02);
    assert(find_node_by_eid(ui, rm_res) >= 0);
    assert(find_node_by_eid(ui, rm_tri) < 0); // Pinned run never shows remove button
    assert(find_chart_canvas_tri_count(ui, chart_eid) > base_tris);

    // Click remove button on `research` -> removes run!
    click_eid(ui, rm_res);
    rlp_frame(planner, ui, dl, 1280.0, 760.0);
    assert(planner.runs().len == 3);
    assert(kui_rate_limit_planner::find_run_index(planner.runs(), "research") < 0);
}

// 7. Keyboard navigation (`Left`/`Right` ±15m, `Shift+Left`/`Shift+Right` ±60m, `Backspace`/`Delete` remove)
fn test_keyboard_navigation_nudge_shift_and_delete() {
    kui_ui::set_test_clock(true, 500.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    ui.reduced_motion = true;

    var planner = kui_rate_limit_planner::new("kbd-rlp");
    rlp_frame(planner, ui, dl, 1280.0, 760.0);

    let base = kui_rate_limit_planner::root_eid("kbd-rlp");
    let bar_rep = kui_rate_limit_planner::bar_eid(base, "report");
    let bar_tri = kui_rate_limit_planner::bar_eid(base, "triage");

    // Focus `report` bar (starts at 11:30 = 690)
    ui.set_focus(bar_rep, true);
    press_key(ui, "ArrowRight", false);
    rlp_frame(planner, ui, dl, 1280.0, 760.0);
    assert(planner.runs()[2].start_min == 705); // +15m

    press_key(ui, "ArrowLeft", false);
    rlp_frame(planner, ui, dl, 1280.0, 760.0);
    assert(planner.runs()[2].start_min == 690); // -15m

    // Shift + ArrowRight -> +60m
    press_key(ui, "ArrowRight", true);
    rlp_frame(planner, ui, dl, 1280.0, 760.0);
    assert(planner.runs()[2].start_min == 750); // 12:30

    // Shift + ArrowLeft -> -60m
    press_key(ui, "Left", true);
    rlp_frame(planner, ui, dl, 1280.0, 760.0);
    assert(planner.runs()[2].start_min == 690); // 11:30

    // Delete removes movable `report`
    press_key(ui, "Delete", false);
    rlp_frame(planner, ui, dl, 1280.0, 760.0);
    assert(planner.runs().len == 3);
    assert(kui_rate_limit_planner::find_run_index(planner.runs(), "report") < 0);

    // Focus pinned `triage` -> Left, Right, Backspace all ignored!
    ui.set_focus(bar_tri, true);
    press_key(ui, "ArrowRight", true);
    press_key(ui, "Backspace", false);
    rlp_frame(planner, ui, dl, 1280.0, 760.0);
    assert(planner.runs().len == 3);
    assert(planner.runs()[0].start_min == 8 * 60);

    // Backspace removes movable `review`
    let bar_rev = kui_rate_limit_planner::bar_eid(base, "review");
    ui.set_focus(bar_rev, true);
    press_key(ui, "Backspace", false);
    rlp_frame(planner, ui, dl, 1280.0, 760.0);
    assert(planner.runs().len == 2);
}

// 8. Loading skeleton state & Empty state ("Load 4-agent schedule" CTA)
fn test_loading_skeleton_and_empty_state_cta() {
    kui_ui::set_test_clock(true, 600.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    ui.reduced_motion = false;

    // Loading state: renders shimmer bars, requests RAF, zero horizontal overflow on desktop & mobile
    var loading_p = kui_rate_limit_planner::new("load-rlp").with_loading(true);
    rlp_frame(loading_p, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);
    assert(!ui_has_text(ui, "Rate limit"));
    assert_no_horizontal_overflow(ui, 1280.0);

    rlp_frame(loading_p, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);

    // Empty state: renders empty copy + "Load 4-agent schedule" CTA; clicking CTA loads 4 runs
    var empty_p = kui_rate_limit_planner::new("empty-rlp").with_empty(true);
    rlp_frame(empty_p, ui, dl, 1280.0, 760.0);
    assert(empty_p.runs().len == 0);
    assert(ui_has_text(ui, "No scheduled agent runs"));
    assert(ui_has_text(ui, "Load 4-agent schedule"));
    assert_no_horizontal_overflow(ui, 1280.0);

    let base = kui_rate_limit_planner::root_eid("empty-rlp");
    click_eid(ui, kui_rate_limit_planner::load_runs_eid(base));
    rlp_frame(empty_p, ui, dl, 1280.0, 760.0);
    assert(!empty_p.empty);
    assert(empty_p.runs().len == 4);
    assert(ui_has_text(ui, "Rate limit"));
    assert(ui_has_text(ui, "Inbox triage"));
}

// 9. Reduced motion + overlay `pro_timed_toast` (NO card height push, STILL expires under reduced motion!)
fn test_reduced_motion_and_overlay_toast_expiry() {
    kui_ui::set_test_clock(true, 700.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    ui.reduced_motion = true;

    var planner = kui_rate_limit_planner::new("toast-rlp");
    rlp_frame(planner, ui, dl, 1280.0, 760.0);

    let base = kui_rate_limit_planner::root_eid("toast-rlp");
    let card_b_before = ui.bounds_of(kui_rate_limit_planner::card_eid(base));
    let spread_id = kui_rate_limit_planner::spread_eid(base);

    // Click Spread out button -> overlay toast appears, card height does NOT grow!
    click_eid(ui, spread_id);
    rlp_frame(planner, ui, dl, 1280.0, 760.0);
    assert(planner.toast_active);
    assert(ui_has_text(ui, "Spread runs — peak lowered to"));
    assert(ui_has_text(ui, "Under limit"));
    let card_b_toast = ui.bounds_of(kui_rate_limit_planner::card_eid(base));
    assert(abs(card_b_toast.size.height - card_b_before.size.height) < 1.0);
    // Toast still requests animation frames to expire even under `ui.reduced_motion = true`!
    assert(ui.needs_redraw);

    // Advance 1.5s -> still visible
    kui_ui::advance_test_clock(1.5);
    rlp_frame(planner, ui, dl, 1280.0, 760.0);
    assert(planner.toast_active);
    assert(ui_has_text(ui, "Spread runs — peak lowered to"));

    // Advance past 2.60s -> expires cleanly under reduced motion!
    kui_ui::advance_test_clock(1.3);
    rlp_frame(planner, ui, dl, 1280.0, 760.0);
    assert(!planner.toast_active);
    assert(!ui_has_text(ui, "Spread runs — peak lowered to"));

    // Also verify global `kui::disabled_motion()` (`Theme.reduced_motion = true`) with `ui.reduced_motion = false`
    ui.reduced_motion = false;
    kui::theme_global_mut().reduced_motion = true;
    defer { kui::theme_global_mut().reduced_motion = false; }

    var p2 = kui_rate_limit_planner::new("toast-dm-rlp");
    rlp_frame(p2, ui, dl, 1280.0, 760.0);
    p2.spread_out();
    rlp_frame(p2, ui, dl, 1280.0, 760.0);
    assert(p2.toast_active);
    assert(ui.needs_redraw);
    kui_ui::advance_test_clock(2.7);
    rlp_frame(p2, ui, dl, 1280.0, 760.0);
    assert(!p2.toast_active);
}

// 10. Visual, ARIA, shadow, Dark theme, EN/ZH localization, Desktop (1280x760) & Mobile (390x760) responsive layout
fn test_visual_aria_dark_zh_and_responsive_desktop_mobile() {
    kui_ui::set_test_clock(true, 800.0);
    defer kui_ui::set_test_clock(false);
    defer kui::set_ui_language(kui::UiLanguage.English);
    defer kui::theme_global_mut().set_mode(kui::ThemeMode.Light);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    ui.reduced_motion = true;

    var planner = kui_rate_limit_planner::new("resp-rlp");
    let base = kui_rate_limit_planner::root_eid("resp-rlp");

    // Desktop 1280x760 Light
    rlp_frame(planner, ui, dl, 1280.0, 760.0);
    assert_no_horizontal_overflow(ui, 1280.0);
    let card_ni = find_node_by_eid(ui, kui_rate_limit_planner::card_eid(base));
    assert(card_ni >= 0);
    assert(ui.nodes[card_ni].style.has_shadow);
    assert(abs(ui.nodes[card_ni].layout_bounds.size.width - 760.0) < 2.0);
    // Check Role.Group on lanes & focus_ring on buttons
    let lanes_ni = find_node_by_eid(ui, kui_rate_limit_planner::lanes_eid(base));
    assert(lanes_ni >= 0);
    assert(ui.nodes[lanes_ni].style.has_explicit_role && ui.nodes[lanes_ni].style.role == kgpui::Role.Group);
    let spread_ni = find_node_by_eid(ui, kui_rate_limit_planner::spread_eid(base));
    assert(spread_ni >= 0 && ui.nodes[spread_ni].style.has_focus_ring);
    // All 8 ticks present on desktop
    assert(ui_has_text(ui, "06:00"));
    assert(ui_has_text(ui, "09:00"));
    assert(ui_has_text(ui, "03:00"));
    // Default copy matches Rust 1:1
    assert(ui_has_text(ui, "Over limit"));
    assert(ui_has_text(ui, "peak 122%"));
    assert(ui_has_text(ui, "drag a bar or click Spread out"));

    // Overflow hatching triangles drop dramatically after Spread out eliminates overflow!
    let tris_over = find_chart_canvas_tri_count(ui, kui_rate_limit_planner::chart_hit_eid(base));
    planner.spread_out();
    rlp_frame(planner, ui, dl, 1280.0, 760.0);
    let tris_under = find_chart_canvas_tri_count(ui, kui_rate_limit_planner::chart_hit_eid(base));
    assert(tris_over > tris_under + 40);

    // Mobile 390x760 Dark + Chinese (via global UiLanguage.Chinese) + far-right bar boundary check
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::set_ui_language(kui::UiLanguage.Chinese);
    ui.dark_mode = true;
    var mob_planner = kui_rate_limit_planner::new("mob-rlp");
    mob_planner.add_run();
    // Place added run near extreme right edge (05:50 -> off = 1430m) to verify zero mobile overflow
    let _ = mob_planner.shift_run("run-11", 1400);
    rlp_frame(mob_planner, ui, dl, 390.0, 760.0);
    rlp_frame(mob_planner, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);
    assert(ui_has_text(ui, "速率限额规划"));
    assert(ui_has_text(ui, "超出限额"));
    assert(ui_has_text(ui, "一键错峰"));
    assert(ui_has_text(ui, "收件箱分流"));
    let mob_card_b = ui.bounds_of(kui_rate_limit_planner::card_eid(kui_rate_limit_planner::root_eid("mob-rlp")));
    assert(mob_card_b.size.width <= 390.5);
}

// 11. Session-isolated `demo(ui)` (`previews[16]` + `begin_demo`) & `render_rate_limit_planner`
fn test_demo_session_isolation_and_compat_entrypoint() {
    kui_ui::set_test_clock(true, 900.0);
    defer kui_ui::set_test_clock(false);

    var ui0 = kui_ui::Ui { .. };
    var ui1 = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    ui0.reduced_motion = true;
    ui1.reduced_motion = true;
    ui0.preview_slot = 0;
    ui1.preview_slot = 1;

    rlp_demo_frame(ui0, dl, 1280.0, 760.0);
    rlp_demo_frame(ui1, dl, 1280.0, 760.0);

    // Click Spread out in slot 0 -> slot 0 becomes Under limit, slot 1 stays Over limit!
    let base0 = kui_rate_limit_planner::root_eid("rate-limit-planner");
    click_eid(ui0, kui_rate_limit_planner::spread_eid(base0));
    rlp_demo_frame(ui0, dl, 1280.0, 760.0);
    assert(ui_has_text(ui0, "Under limit"));

    rlp_demo_frame(ui1, dl, 1280.0, 760.0);
    assert(ui_has_text(ui1, "Over limit"));

    // Backwards-compatible functional entry point `render_rate_limit_planner(ui, id_name)`
    var ui2 = kui_ui::Ui { .. };
    ui2.reduced_motion = true;
    ui2.preview_slot = 2;
    ui2.begin_frame(1280.0, 760.0);
    let el2 = kui_rate_limit_planner::render_rate_limit_planner(ui2, "compat-rlp");
    let root2 = kui_ui::div(ui2).w_full().min_h(760.0).flex_col().child(el2);
    kui_ui::finish_frame(ui2, dl, root2.idx);
    ui2.clear_events();
    assert(ui_has_text(ui2, "Rate limit"));
    assert(ui_has_text(ui2, "Over limit"));
}

fn main() {
    test_rust_unit_default_overlap_exceeds_ceiling_and_spread_out_eliminates_overflow();
    test_custom_dynamic_runs_limits_and_arbitrary_add_remove();
    test_spread_out_guard_for_fewer_than_two_runs();
    test_mouse_bar_drag_10min_snap_and_selection_rules();
    test_chart_hover_scrub_popover_and_peak_callout_hide();
    test_lane_hover_spotlight_and_remove_button();
    test_keyboard_navigation_nudge_shift_and_delete();
    test_loading_skeleton_and_empty_state_cta();
    test_reduced_motion_and_overlay_toast_expiry();
    test_visual_aria_dark_zh_and_responsive_desktop_mobile();
    test_demo_session_isolation_and_compat_entrypoint();
    print("rate_limit_planner_test: ALL 11 TESTS PASSED\n");
}
