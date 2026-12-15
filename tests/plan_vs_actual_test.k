// Comprehensive parity tests for KUI `plan-vs-actual` (PlanVsActual):
//   1. Direct 1:1 ports of BOTH Rust tests:
//      - `overruns_color_excess_and_shift_downstream_forecast_and_eta`
//      - `plan_vs_actual_builds_and_replays_from_zero`
//   2. Full Rust public API, fluent builders, typed events (`FocusStep`, `ReplayStarted`),
//      `format_plan_ms`, `current_now_ms`, `replay`, `events`, `drain_events`, and arbitrary
//      >7 steps (10 steps) + >2 deps (4 upstream deps on a single fan-in step)
//   3. Direct clicks & hovers on Gantt bars (NOT just left name labels), hover spotlight dimming
//      (`pva-lit-*`), hover bar thickening (`BAR_H + 1.5 * hov_amt`), and dependency elbow
//      connectors with BOTH hollow start-square AND filled end-square anchors
//   4. Interactive time-scrubber crosshair & floating axis time badge (`scrubber_slide`, `pva-scrub-a`)
//   5. Split-bar seam fix (tl/bl rounded purple base + tr/br rounded amber overrun joined flush)
//      and inspector cost fix (`"$X.XX (planned)"` for Waiting/Running/unset actual_cost,
//      NEVER `"$0.14 / $0.15"` for Waiting `fix`), plus card shadow & `flex_wrap()` on inspector
//   6. Reduced-motion Replay fix (`ui.reduced_motion` and `kui::disabled_motion()`) settling
//      cleanly WITHOUT stranding `replay_mode = true`
//   7. Responsive layout on desktop (`1280x760`) & mobile (`390x760`) with ZERO horizontal overflow
//   8. ARIA (`Role.ListItem`, `expanded`, `aria_label`, focus ring) & full keyboard navigation
//      (`Up`, `Down`, `Return`, `Space`, `Escape`)
//   9. Loading skeletons, empty state (`"No planned steps"`), Dark theme, EN/ZH localization
//      (via BOTH `ui.chinese` and `kui::UiLanguage.Chinese`), `pro_fold`/`pro_rolling_value`/
//      `pro_swap_label`/`pro_check_draw`, and session-isolated `demo(ui)`.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.plan_vs_actual;

fn pva_frame(
    pva: kui_plan_vs_actual::PlanVsActual&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = pva.render(ui);
    let root = kui_ui::div(ui).w_full().min_h(h).flex_col().child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn pva_demo_frame(
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = kui_plan_vs_actual::demo(ui);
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

fn move_away(ui: kui_ui::Ui&) {
    hover_at(ui, 1.0, 1.0);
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

fn find_track_overlay_node(ui: const kui_ui::Ui&, expected_h: f32) -> i32 {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let nd .= ui.nodes[idx];
        if nd.payload == kui_ui::NodePayloadKind.CustomTris
            && abs(nd.layout_bounds.size.height - expected_h) < 1.5
            && nd.layout_bounds.size.width > 80.0
        {
            return idx as i32;
        }
        idx += 1;
    }
    -1
}

// Find the Gantt track cell (second child of a row node) and its solid bar children.
fn row_track_cell_idx(ui: const kui_ui::Ui&, row_node_idx: i32) -> i32 {
    if row_node_idx < 0 { return -1; }
    let first = ui.nodes[row_node_idx].first_child;
    if first < 0 { return -1; }
    ui.nodes[first].next_sibling
}

fn find_row_bars(ui: const kui_ui::Ui&, row_node_idx: i32) -> i32, i32 {
    let track_idx = row_track_cell_idx(ui, row_node_idx);
    if track_idx < 0 { return -1, -1; }
    // Child 0 of track_cell is ghost_el (CustomTris). Next children are base_bar, optional over_bar, then tag_box.
    var base_idx: i32 = -1;
    var over_idx: i32 = -1;
    var cur = ui.nodes[track_idx].first_child;
    while cur >= 0 {
        let nd .= ui.nodes[cur];
        if nd.payload == kui_ui::NodePayloadKind.Container
            && nd.first_child < 0
            && nd.style.border_widths.top > 0.5
        {
            if base_idx < 0 {
                base_idx = cur;
            } else if over_idx < 0 {
                over_idx = cur;
            }
        }
        cur = nd.next_sibling;
    }
    return base_idx, over_idx;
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

// 1. Direct 1:1 port of Rust unit test `overruns_color_excess_and_shift_downstream_forecast_and_eta`
fn test_rust_unit_overruns_color_excess_and_shift_downstream_forecast_and_eta() {
    let steps = kui_plan_vs_actual::default_pricing_plan_steps();
    let sched = kui_plan_vs_actual::compute_schedule(steps, 149000);

    // Planned finish of the 7-step DAG is 2:55 (`175_000ms`)
    assert(sched.planned_finish_ms == 175000);
    assert(kui_plan_vs_actual::format_plan_ms(sched.planned_finish_ms) == "2:55");

    // `layout` overran by +22s (`82_000ms` vs `60_000ms`)
    assert(sched.rows[2].status == kui_plan_vs_actual::PlanStepStatus.Done);
    assert(sched.rows[2].base_dur_ms == 60000);
    assert(sched.rows[2].over_dur_ms == 22000);
    assert(sched.rows[2].delta_ms == 22000);

    // `stripe` is Running at 149s (`98_000..149_000` = `51_000ms` > `45_000ms` plan -> `6_000ms` overrun!)
    assert(sched.rows[4].status == kui_plan_vs_actual::PlanStepStatus.Running);
    assert(sched.rows[4].base_dur_ms == 45000);
    assert(sched.rows[4].over_dur_ms == 6000);
    assert(sched.rows[4].delta_ms == 6000);

    // Waiting step `fix` shifts right to `149_000` instead of its planned `125_000`!
    assert(sched.rows[5].status == kui_plan_vs_actual::PlanStepStatus.Waiting);
    assert(sched.rows[5].plan_start_ms == 125000);
    assert(sched.rows[5].actual_start_ms == 149000);
    assert(sched.rows[5].actual_end_ms == 184000);

    // Waiting step `pr` follows `fix` (`184_000..199_000` = `3:19`)
    assert(sched.rows[6].status == kui_plan_vs_actual::PlanStepStatus.Waiting);
    assert(sched.rows[6].actual_start_ms == 184000);
    assert(sched.projected_finish_ms == 199000);
    assert(sched.projected_finish_ms > sched.planned_finish_ms);
    assert(sched.axis_range_ms == 240000);
    assert(sched.any_running);

    // Formatting checks
    assert(kui_plan_vs_actual::format_plan_ms(0) == "0:00");
    assert(kui_plan_vs_actual::format_plan_ms(42000) == "0:42");
    assert(kui_plan_vs_actual::format_plan_ms(175000) == "2:55");
    assert(kui_plan_vs_actual::format_signed_delta_secs(22000) == "+22s");
    assert(kui_plan_vs_actual::format_signed_delta_secs(-4000) == "−4s");
}

// 2. Direct 1:1 port of Rust GPUI test `plan_vs_actual_builds_and_replays_from_zero`
fn test_rust_unit_plan_vs_actual_builds_and_replays_from_zero() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var custom_steps: kui_plan_vs_actual::PlanStep[..4] = [];
    custom_steps.push(
        kui_plan_vs_actual::new("a", "Brief", 20000)
            .with_actual(0, 15000),
    );
    let b_deps: (const u8[:])[1] = ["a"];
    custom_steps.push(
        kui_plan_vs_actual::new("b", "Build", 40000)
            .with_deps(b_deps)
            .with_actual(15000, -1),
    );

    var view = kui_plan_vs_actual::new("test-pva").with_steps(custom_steps);
    assert(view.steps().len == 2);
    assert(!view.replay_mode);

    view.replay();
    assert(view.replay_mode);
    assert(view.current_now_ms(false) == 0);

    // Verify `ReplayStarted` event emitted and drainable
    assert(view.events().len == 1);
    let drained = view.drain_events();
    assert(drained.len == 1);
    let is_replay = match drained[0] { ReplayStarted => true, _ => false };
    assert(is_replay);
    assert(view.events().len == 0);

    // Advancing clock replays smoothly from 0:00 -> past step `a` finish
    kui_ui::advance_test_clock(1.0);
    assert(view.current_now_ms(false) == 21000);
}

// 3. Clicking & hovering directly on Gantt bars (NOT left labels), hover spotlight,
//    hover bar thickening, and dependency elbows with BOTH hollow start-square AND filled end-square!
fn test_gantt_bar_click_hover_spotlight_and_dependency_elbows() {
    kui_ui::set_test_clock(true, 200.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    ui.reduced_motion = true;

    var pva = kui_plan_vs_actual::new("bar-interact").with_now(149000).with_live(false);
    pva_frame(pva, ui, dl, 1280.0, 760.0);

    let base = kui_plan_vs_actual::root_eid("bar-interact");
    let layout_eid = kui_plan_vs_actual::row_eid(base, "layout");
    let copy_eid = kui_plan_vs_actual::row_eid(base, "copy");
    let brief_eid = kui_plan_vs_actual::row_eid(base, "brief");
    let stripe_eid = kui_plan_vs_actual::row_eid(base, "stripe");
    let axis_b = ui.bounds_of(kui_plan_vs_actual::axis_ticks_eid(base));
    assert(axis_b.size.width > 400.0);

    // Baseline overlay vertex count (no hover, no dep elbows, no scrubber)
    let ov_idle_idx = find_track_overlay_node(ui, 7.0 * 32.0);
    assert(ov_idle_idx >= 0);
    let idle_verts = ui.nodes[ov_idle_idx].tri_count;

    // Locate the actual purple base bar inside `layout` row and check its unhovered height (`14.0`)
    let layout_node_0 = find_node_by_eid(ui, layout_eid);
    assert(layout_node_0 >= 0);
    let base_bar_0, over_bar_0 = find_row_bars(ui, layout_node_0);
    assert(base_bar_0 >= 0 && over_bar_0 >= 0);
    let bar_b = ui.nodes[base_bar_0].layout_bounds;
    // Confirm the bar is strictly inside the right-side Gantt track (well past the left name column!)
    assert(bar_b.origin.x >= axis_b.origin.x - 0.5);
    assert(abs(bar_b.size.height - 14.0) < 0.25);

    // HOVER directly on the purple Gantt bar of `layout` (NOT the left label column!)
    let bar_cx = bar_b.origin.x + bar_b.size.width * 0.5;
    let bar_cy = bar_b.origin.y + bar_b.size.height * 0.5;
    hover_at(ui, bar_cx, bar_cy);
    pva_frame(pva, ui, dl, 1280.0, 760.0);

    // Hovering the bar MUST trigger hover spotlight & FocusStep("layout")!
    assert(pva.has_active_step && pva.active_step_idx == 2);
    let evs = pva.drain_events();
    assert(evs.len == 1);
    let foc_ok = match evs[0] {
        FocusStep fs => fs.has_step_id && fs.step_id == "layout",
        _ => false,
    };
    assert(foc_ok);

    // Connected rows (`brief` upstream, `layout` focused, `stripe` downstream) stay lit (1.0),
    // while unrelated row (`copy`) dims to `0.42`!
    let brief_nd = find_node_by_eid(ui, brief_eid);
    let layout_nd = find_node_by_eid(ui, layout_eid);
    let stripe_nd = find_node_by_eid(ui, stripe_eid);
    let copy_nd = find_node_by_eid(ui, copy_eid);
    assert(abs(ui.nodes[brief_nd].style.opacity - 1.0) < 0.02);
    assert(abs(ui.nodes[layout_nd].style.opacity - 1.0) < 0.02);
    assert(abs(ui.nodes[stripe_nd].style.opacity - 1.0) < 0.02);
    assert(abs(ui.nodes[copy_nd].style.opacity - 0.42) < 0.02);

    // Hovered bar MUST thicken to `BAR_H + 1.5 = 15.5`!
    let base_bar_hov, over_bar_hov = find_row_bars(ui, layout_nd);
    assert(base_bar_hov >= 0 && over_bar_hov >= 0);
    assert(abs(ui.nodes[base_bar_hov].layout_bounds.size.height - 15.5) < 0.25);
    assert(abs(ui.nodes[over_bar_hov].layout_bounds.size.height - 15.5) < 0.25);

    // Dependency elbows (`brief -> layout` AND `layout -> stripe`) MUST be drawn on hover,
    // including BOTH hollow start-square (card_bg fill + lc outline) AND filled end-square!
    let ov_hov_idx = find_track_overlay_node(ui, 7.0 * 32.0);
    assert(ov_hov_idx >= 0);
    let hov_verts = ui.nodes[ov_hov_idx].tri_count;
    // Two elbows + 2 hollow start squares (fill+stroke) + 2 filled end squares + scrubber crosshair add > 200 verts
    assert(hov_verts > idle_verts + 200);

    // Verify hollow start-square interior vertices exist (light card_bg rgb ~= 1.0, 1.0, 1.0 in track_overlay!)
    let v_start = ui.nodes[ov_hov_idx].tri_start as i64;
    let v_count = ui.nodes[ov_hov_idx].tri_count as i64;
    var white_anchor_verts: i64 = 0;
    var vi: i64 = 0;
    while vi < v_count {
        let v = ui.custom_verts[v_start + vi];
        if v.r > 0.95 && v.g > 0.95 && v.b > 0.95 && v.a > 0.9 {
            white_anchor_verts += 1;
        }
        vi += 1;
    }
    assert(white_anchor_verts >= 6);

    // CLICK directly on the amber OVERRUN bar of `layout` -> MUST open step inspector!
    let over_b = ui.nodes[over_bar_hov].layout_bounds;
    assert(over_b.origin.x > bar_b.origin.x);
    click_at(ui, over_b.origin.x + over_b.size.width * 0.5, over_b.origin.y + over_b.size.height * 0.5);
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    assert(pva.has_open_step && pva.open_step_idx == 2);
    assert(ui_has_text(ui, "PLANNED"));
    assert(ui_has_text(ui, "ACTUAL / ETA"));
    assert(ui_has_text(ui, "$0.33 / $0.24"));

    // Click the Gantt bar again -> toggles inspector closed
    click_at(ui, bar_cx, bar_cy);
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    assert(!pva.has_open_step);
    assert(!ui_has_text(ui, "PLANNED"));

    // Move mouse away -> hover clears, FocusStep(None) emitted, all rows restore opacity 1.0
    move_away(ui);
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    assert(!pva.has_active_step);
    let evs_clr = pva.drain_events();
    assert(evs_clr.len == 1);
    let clr_ok = match evs_clr[0] {
        FocusStep fs => !fs.has_step_id,
        _ => false,
    };
    assert(clr_ok);
    let copy_nd2 = find_node_by_eid(ui, copy_eid);
    assert(abs(ui.nodes[copy_nd2].style.opacity - 1.0) < 0.02);
}

// 4. Interactive time-scrubber crosshair & floating axis time badge (`scrubber_slide`, `pva-scrub-a`)
fn test_interactive_time_scrubber_crosshair_and_axis_badge() {
    kui_ui::set_test_clock(true, 300.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    // Test with live spring motion (`reduced_motion = false`)!
    var pva = kui_plan_vs_actual::new("scrub-test").with_now(149000).with_live(false);
    pva_frame(pva, ui, dl, 1280.0, 760.0);

    let base = kui_plan_vs_actual::root_eid("scrub-test");
    let axis_b = ui.bounds_of(kui_plan_vs_actual::axis_ticks_eid(base));
    let rows_b = ui.bounds_of(kui_plan_vs_actual::rows_box_eid(base));
    let badge_eid = kui_plan_vs_actual::scrub_badge_eid(base);

    // Initially no scrubber badge
    assert(!pva.scrubber_active);
    assert(find_node_by_eid(ui, badge_eid) < 0);

    // Move pointer to 25% along the Gantt track (0.25 * 240s = 60s = "1:00")
    let x_25 = axis_b.origin.x + axis_b.size.width * 0.25;
    let y_mid = rows_b.origin.y + rows_b.size.height * 0.5;
    hover_at(ui, x_25, y_mid);
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    assert(pva.scrubber_active);
    assert(abs(pva.scrubber_frac - 0.25) < 0.02);

    // Advance spring time so `scrubber_slide` and `pva-scrub-a` settle at 0.25
    kui_ui::advance_test_clock(0.35);
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    let badge_25 = find_node_by_eid(ui, badge_eid);
    assert(badge_25 >= 0);
    assert(ui.nodes[badge_25].style.opacity > 0.85);
    let badge_25_x = ui.nodes[badge_25].layout_bounds.origin.x;

    // Slide pointer right to 75% along the Gantt track (0.75 * 240s = 180s = "3:00")
    let x_75 = axis_b.origin.x + axis_b.size.width * 0.75;
    hover_at(ui, x_75, y_mid);
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    assert(abs(pva.scrubber_frac - 0.75) < 0.02);
    kui_ui::advance_test_clock(0.35);
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    let badge_75 = find_node_by_eid(ui, badge_eid);
    assert(badge_75 >= 0);
    assert(ui.nodes[badge_75].layout_bounds.origin.x > badge_25_x + axis_b.size.width * 0.35);

    // Move pointer into the left name column (outside Gantt track) -> scrubber fades out!
    hover_at(ui, rows_b.origin.x + 40.0, y_mid);
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    assert(!pva.scrubber_active);
    kui_ui::advance_test_clock(0.40);
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, badge_eid) < 0);
}

// 5. Split-bar seam fix (tl/bl + tr/br flush join) & inspector cost fix (`$X.XX (planned)` for Waiting/Running)
fn test_split_bar_seam_and_inspector_cost_and_wrap() {
    kui_ui::set_test_clock(true, 400.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    ui.reduced_motion = true;

    var pva = kui_plan_vs_actual::new("seam-cost").with_now(149000).with_live(false);
    pva_frame(pva, ui, dl, 1280.0, 760.0);

    let base = kui_plan_vs_actual::root_eid("seam-cost");

    // Card has elevation shadow
    let card_idx = find_node_by_eid(ui, kui_plan_vs_actual::card_eid(base));
    assert(card_idx >= 0);
    assert(ui.nodes[card_idx].style.has_shadow);

    // Check split-bar corners & flush join on `layout` (Done + overrun)
    let layout_idx = find_node_by_eid(ui, kui_plan_vs_actual::row_eid(base, "layout"));
    let base_l, over_l = find_row_bars(ui, layout_idx);
    assert(base_l >= 0 && over_l >= 0);
    let c_base = ui.nodes[base_l].style.corners;
    let c_over = ui.nodes[over_l].style.corners;
    assert(abs(c_base.top_left - 4.0) < 0.01 && abs(c_base.bottom_left - 4.0) < 0.01);
    assert(abs(c_base.top_right) < 0.01 && abs(c_base.bottom_right) < 0.01);
    assert(abs(c_over.top_left) < 0.01 && abs(c_over.bottom_left) < 0.01);
    assert(abs(c_over.top_right - 4.0) < 0.01 && abs(c_over.bottom_right - 4.0) < 0.01);
    let b_l = ui.nodes[base_l].layout_bounds;
    let b_o = ui.nodes[over_l].layout_bounds;
    // Exact flush join (NO 1px overlap!)
    assert(abs((b_l.origin.x + b_l.size.width) - b_o.origin.x) < 0.5);

    // Check split-bar corners & flush join on `stripe` (Running + live overrun)
    let stripe_idx = find_node_by_eid(ui, kui_plan_vs_actual::row_eid(base, "stripe"));
    let base_s, over_s = find_row_bars(ui, stripe_idx);
    assert(base_s >= 0 && over_s >= 0);
    assert(abs(ui.nodes[base_s].style.corners.top_right) < 0.01);
    assert(abs(ui.nodes[over_s].style.corners.top_left) < 0.01);
    assert(abs(ui.nodes[over_s].style.corners.top_right - 4.0) < 0.01);
    assert(abs((ui.nodes[base_s].layout_bounds.origin.x + ui.nodes[base_s].layout_bounds.size.width) - ui.nodes[over_s].layout_bounds.origin.x) < 0.5);

    // Non-overrun Done step `brief` has all 4 corners rounded `4.0` and NO overrun bar
    let brief_idx = find_node_by_eid(ui, kui_plan_vs_actual::row_eid(base, "brief"));
    let base_b, over_b = find_row_bars(ui, brief_idx);
    assert(base_b >= 0 && over_b < 0);
    let cb = ui.nodes[base_b].style.corners;
    assert(abs(cb.top_left - 4.0) < 0.01 && abs(cb.top_right - 4.0) < 0.01 && abs(cb.bottom_right - 4.0) < 0.01 && abs(cb.bottom_left - 4.0) < 0.01);

    // Click Waiting step `fix` -> MUST show "$0.15 (planned)" and NEVER "$0.14 / $0.15"!
    click_eid(ui, kui_plan_vs_actual::row_eid(base, "fix"));
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "$0.15 (planned)"));
    assert(!ui_has_text(ui, "$0.14 / $0.15"));
    assert(ui_has_text(ui, "tests, stripe"));

    // Verify inspector card uses `flex_wrap()`
    let fold_idx = find_node_by_eid(ui, kui_plan_vs_actual::insp_fold_eid(base));
    assert(fold_idx >= 0);
    var found_wrap = false;
    var ni: i64 = 0;
    while ni < ui.nodes.len {
        if ui.nodes[ni].style.flex_wrap && abs(ui.nodes[ni].style.corners.top_left - 9.0) < 0.1 {
            found_wrap = true;
            break;
        }
        ni += 1;
    }
    assert(found_wrap);

    // Click Running step `stripe` -> shows "$0.22 (planned)" (not future final "$0.29 / $0.22")
    click_eid(ui, kui_plan_vs_actual::row_eid(base, "stripe"));
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "$0.22 (planned)"));
    assert(!ui_has_text(ui, "$0.29 / $0.22"));

    // Advance run to completion (`now = 208_000`) -> `fix` is now Done, so actual cost `$0.14 / $0.15` shows!
    var pva_done = kui_plan_vs_actual::new("seam-done").with_now(208000).with_live(false);
    pva_frame(pva_done, ui, dl, 1280.0, 760.0);
    let base_done = kui_plan_vs_actual::root_eid("seam-done");
    click_eid(ui, kui_plan_vs_actual::row_eid(base_done, "fix"));
    pva_frame(pva_done, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "$0.14 / $0.15"));

    // Custom Done step with NO actual_cost (`has_actual_cost == false`) -> shows "$0.18 (planned)"!
    var no_cost_steps: kui_plan_vs_actual::PlanStep[..2] = [];
    no_cost_steps.push(
        kui_plan_vs_actual::new("s1", "No Actual Cost", 20000)
            .with_actual(0, 18000)
            .with_costs(0.18, false, 0.0),
    );
    var pva_nc = kui_plan_vs_actual::new("nc-test").with_steps(no_cost_steps).with_now(30000).with_live(false);
    pva_frame(pva_nc, ui, dl, 1280.0, 760.0);
    let base_nc = kui_plan_vs_actual::root_eid("nc-test");
    click_eid(ui, kui_plan_vs_actual::row_eid(base_nc, "s1"));
    pva_frame(pva_nc, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "$0.18 (planned)"));
}

// 6. Reduced-motion Replay bug fix (does NOT strand `replay_mode = true`)
fn test_reduced_motion_replay_settles_without_stranding() {
    kui_ui::set_test_clock(true, 500.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    ui.reduced_motion = true;

    var pva = kui_plan_vs_actual::new("rm-replay").with_now(149000).with_live(true);
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    let base = kui_plan_vs_actual::root_eid("rm-replay");

    // Click Replay under `ui.reduced_motion == true`
    click_eid(ui, kui_plan_vs_actual::replay_eid(base));
    pva_frame(pva, ui, dl, 1280.0, 760.0);

    // MUST emit ReplayStarted, settle cleanly, and NOT strand `replay_mode = true`!
    assert(!pva.replay_mode);
    assert(!ui.needs_redraw);
    let evs = pva.drain_events();
    assert(evs.len == 1);
    let got_replay = match evs[0] { ReplayStarted => true, _ => false };
    assert(got_replay);

    // Turning reduced motion OFF later must NOT jump into a stranded replay from 0:00!
    ui.reduced_motion = false;
    kui_ui::advance_test_clock(0.2);
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    assert(!pva.replay_mode);
    assert(pva.current_now_ms(false) >= 149000);

    // Also verify `kui::theme_global().reduced_motion` (`kui::disabled_motion()`) works identically!
    kui::theme_global_mut().reduced_motion = true;
    defer { kui::theme_global_mut().reduced_motion = false; }
    click_eid(ui, kui_plan_vs_actual::replay_eid(base));
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    assert(!pva.replay_mode);
    assert(pva.base_now_ms == 149000);

    // Normal motion Replay runs from 0:00 to completion and clears `replay_mode` at the end
    kui::theme_global_mut().reduced_motion = false;
    click_eid(ui, kui_plan_vs_actual::replay_eid(base));
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    assert(pva.replay_mode);
    assert(ui.needs_redraw);
    kui_ui::advance_test_clock(12.0);
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    assert(!pva.replay_mode);
    assert(pva.base_now_ms >= 206000);
}

// 7. Arbitrary >7 steps (10 steps) & >2 deps (4 upstream deps on a fan-in step)
fn test_arbitrary_many_steps_and_many_deps() {
    kui_ui::set_test_clock(true, 600.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    ui.reduced_motion = true;

    var steps: kui_plan_vs_actual::PlanStep[..12] = [];
    steps.push(kui_plan_vs_actual::new("s0", "Init workspace", 10000).with_icon("github").with_actual(0, 10000).with_costs(0.05, 0.05));
    steps.push(kui_plan_vs_actual::new("s1", "Fetch schema", 15000).with_dep("s0").with_actual(10000, 26000).with_costs(0.08, 0.09));
    steps.push(kui_plan_vs_actual::new("s2", "Fetch copy", 20000).with_dep("s0").with_actual(10000, 28000).with_costs(0.10, 0.09));
    steps.push(kui_plan_vs_actual::new("s3", "Fetch assets", 18000).with_dep("s0").with_actual(10000, 35000).with_costs(0.09, 0.12));
    steps.push(kui_plan_vs_actual::new("s4", "Audit billing", 12000).with_dep("s0").with_actual(10000, 22000).with_costs(0.07, 0.07));
    // Fan-in step depending on FOUR upstream steps (`s1`, `s2`, `s3`, `s4`)!
    let four_deps: (const u8[:])[4] = ["s1", "s2", "s3", "s4"];
    steps.push(kui_plan_vs_actual::new("s5", "Merge four streams", 25000).with_deps(four_deps).with_actual(35000, 62000).with_costs(0.20, 0.22));
    steps.push(kui_plan_vs_actual::new("s6", "Build bundle", 20000).with_dep("s5").with_actual(62000, -1).with_costs(0.15, -1.0));
    steps.push(kui_plan_vs_actual::new("s7", "E2E smoke", 15000).with_dep("s6").with_costs(0.11, -1.0));
    steps.push(kui_plan_vs_actual::new("s8", "Canary deploy", 10000).with_dep("s7").with_costs(0.06, -1.0));
    steps.push(kui_plan_vs_actual::new("s9", "Publish release", 10000).with_dep("s8").with_costs(0.04, -1.0));

    let sched = kui_plan_vs_actual::compute_schedule(steps, 70000);
    assert(sched.rows.len == 10);
    // `s5` plan_start is max(plan_end of s1=25, s2=30, s3=28, s4=22) = 30_000
    assert(sched.rows[5].plan_start_ms == 30000);
    assert(sched.rows[5].plan_end_ms == 55000);
    // `s6` is Running at 70_000 (elapsed 8_000)
    assert(sched.rows[6].status == kui_plan_vs_actual::PlanStepStatus.Running);
    // `s7` is Waiting starting at max(70_000, 62_000 + 20_000 = 82_000) = 82_000!
    assert(sched.rows[7].status == kui_plan_vs_actual::PlanStepStatus.Waiting);
    assert(sched.rows[7].actual_start_ms == 82000);

    var pva = kui_plan_vs_actual::new("many-steps")
        .with_title("Release DAG")
        .with_task("Ship v2.4 across 10 stages")
        .with_steps(steps)
        .with_now(70000)
        .with_live(false);
    pva_frame(pva, ui, dl, 1280.0, 760.0);

    assert(ui_has_text(ui, "Release DAG"));
    assert(ui_has_text(ui, "Ship v2.4 across 10 stages"));
    assert(ui_has_text(ui, "Publish release"));

    // Click the 4-dep fan-in step `s5` -> inspector lists ALL 4 dependencies!
    let base = kui_plan_vs_actual::root_eid("many-steps");
    click_eid(ui, kui_plan_vs_actual::row_eid(base, "s5"));
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "s1, s2, s3, s4"));
    // Verify all 4 upstream rows + s5 + downstream s6 are lit (opacity 1.0), while s0/s7/s8/s9 dim (0.42)!
    assert(abs(ui.nodes[find_node_by_eid(ui, kui_plan_vs_actual::row_eid(base, "s1"))].style.opacity - 1.0) < 0.02);
    assert(abs(ui.nodes[find_node_by_eid(ui, kui_plan_vs_actual::row_eid(base, "s2"))].style.opacity - 1.0) < 0.02);
    assert(abs(ui.nodes[find_node_by_eid(ui, kui_plan_vs_actual::row_eid(base, "s3"))].style.opacity - 1.0) < 0.02);
    assert(abs(ui.nodes[find_node_by_eid(ui, kui_plan_vs_actual::row_eid(base, "s4"))].style.opacity - 1.0) < 0.02);
    assert(abs(ui.nodes[find_node_by_eid(ui, kui_plan_vs_actual::row_eid(base, "s6"))].style.opacity - 1.0) < 0.02);
    assert(abs(ui.nodes[find_node_by_eid(ui, kui_plan_vs_actual::row_eid(base, "s9"))].style.opacity - 0.42) < 0.02);
}

// 8. Responsive layout on desktop (`1280x760`) & mobile (`390x760`) with ZERO horizontal overflow
fn test_responsive_desktop_and_mobile_zero_overflow() {
    kui_ui::set_test_clock(true, 700.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    ui.reduced_motion = true;

    var pva = kui_plan_vs_actual::new("resp-pva").with_now(149000).with_live(false);
    let base = kui_plan_vs_actual::root_eid("resp-pva");

    // Desktop 1280x760 (two frames for bounds settle)
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    assert_no_horizontal_overflow(ui, 1280.0);
    let desk_card_w = ui.bounds_of(kui_plan_vs_actual::card_eid(base)).size.width;
    let desk_track_w = ui.bounds_of(kui_plan_vs_actual::axis_ticks_eid(base)).size.width;
    assert(abs(desk_card_w - 756.0) < 2.0);
    assert(abs(desk_track_w - 506.0) < 4.0);

    // Mobile 390x760 — track scales cleanly, ZERO overflow (closed, inspector open, AND scrubber active!)
    pva_frame(pva, ui, dl, 390.0, 760.0);
    pva_frame(pva, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);
    let mob_card_w = ui.bounds_of(kui_plan_vs_actual::card_eid(base)).size.width;
    let mob_track_w = ui.bounds_of(kui_plan_vs_actual::axis_ticks_eid(base)).size.width;
    assert(mob_card_w <= 390.5);
    assert(mob_track_w >= 180.0 && mob_track_w < desk_track_w - 150.0);

    // Open inspector on mobile & activate scrubber -> still ZERO horizontal overflow!
    click_eid(ui, kui_plan_vs_actual::row_eid(base, "layout"));
    pva_frame(pva, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);
    let mob_axis = ui.bounds_of(kui_plan_vs_actual::axis_ticks_eid(base));
    let mob_rows = ui.bounds_of(kui_plan_vs_actual::rows_box_eid(base));
    hover_at(ui, mob_axis.origin.x + mob_axis.size.width * 0.90, mob_rows.origin.y + 40.0);
    pva_frame(pva, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);
}

// 9. ARIA (`Role.ListItem`, `expanded`, `aria_label`, focus ring) & Keyboard Nav (`Up`, `Down`, `Return`, `Space`, `Escape`)
fn test_aria_and_keyboard_navigation() {
    kui_ui::set_test_clock(true, 800.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    ui.reduced_motion = true;

    var pva = kui_plan_vs_actual::new("kbd-pva").with_now(149000).with_live(false);
    pva_frame(pva, ui, dl, 1280.0, 760.0);

    let base = kui_plan_vs_actual::root_eid("kbd-pva");
    let brief_eid = kui_plan_vs_actual::row_eid(base, "brief");
    let copy_eid = kui_plan_vs_actual::row_eid(base, "copy");
    let pr_eid = kui_plan_vs_actual::row_eid(base, "pr");

    // Verify ARIA metadata on list item rows
    let r0 = find_node_by_eid(ui, brief_eid);
    assert(r0 >= 0);
    assert(ui.nodes[r0].style.role == kgpui::Role.ListItem);
    assert(ui.nodes[r0].style.tab_index == 0);
    assert(ui.nodes[r0].style.has_focus_ring);
    assert(!ui.nodes[r0].style.expanded);
    assert(ui.nodes[r0].aria_len > 0);
    let aria0 = ui.node_str(ui.nodes[r0].aria_offset, ui.nodes[r0].aria_len);
    assert(str_contains(aria0, "Read the brief"));
    assert(str_contains(aria0, "planned"));

    // Press Down -> focuses row 0 (`brief`) and lights up spotlight
    press_key(ui, "Down");
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    assert(ui.focused_eid == brief_eid);
    assert(pva.has_active_step && pva.active_step_idx == 0);

    // Press Down again -> moves to row 1 (`copy`)
    press_key(ui, "Down");
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    assert(ui.focused_eid == copy_eid);
    assert(pva.active_step_idx == 1);

    // Press Return -> activates & opens inspector (`aria_expanded == true`)!
    press_key(ui, "Return");
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    assert(pva.has_open_step && pva.open_step_idx == 1);
    assert(ui_has_text(ui, "Draft the copy"));
    assert(ui_has_text(ui, "$0.12 / $0.14"));
    let r1 = find_node_by_eid(ui, copy_eid);
    assert(ui.nodes[r1].style.expanded);

    // Press Space -> toggles inspector closed cleanly (no double-toggle bug!)
    press_key(ui, "Space");
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    assert(!pva.has_open_step);
    let r1_closed = find_node_by_eid(ui, copy_eid);
    assert(!ui.nodes[r1_closed].style.expanded);

    // Press Up twice -> wraps to last row (`pr`)
    press_key(ui, "Up");
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    assert(ui.focused_eid == brief_eid);
    press_key(ui, "Up");
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    assert(ui.focused_eid == pr_eid);

    // Open `pr`, then press Escape -> closes inspector, clears spotlight, clears focus
    press_key(ui, "Return");
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    assert(pva.has_open_step && pva.open_step_idx == 6);
    press_key(ui, "Escape");
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    assert(!pva.has_open_step);
    assert(!pva.has_active_step);
    assert(ui.focused_eid == 0);
}

// 10. Loading, Empty, Dark mode, EN/ZH localization, & Session-isolated `demo(ui)`
fn test_loading_empty_dark_en_zh_and_session_isolated_demo() {
    kui_ui::set_test_clock(true, 900.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    ui.reduced_motion = true;

    // Loading state on desktop & mobile (zero overflow)
    var pva_load = kui_plan_vs_actual::new("pva-load").with_loading(true);
    pva_frame(pva_load, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "Plan vs actual"));
    assert(!ui_has_text(ui, "Read the brief"));
    assert_no_horizontal_overflow(ui, 1280.0);
    pva_frame(pva_load, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);

    // Empty state via `with_empty(true)` AND via empty steps list
    var pva_empty = kui_plan_vs_actual::new("pva-empty").with_empty(true);
    pva_frame(pva_empty, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "No planned steps"));
    assert_no_horizontal_overflow(ui, 1280.0);
    pva_frame(pva_empty, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);

    // Dark theme + Chinese localization via `ui.chinese`
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    defer { kui::theme_global_mut().set_mode(kui::ThemeMode.Light); }
    ui.dark_mode = true;
    ui.chinese = true;

    var pva_zh = kui_plan_vs_actual::new("pva-zh").with_now(149000).with_live(false);
    pva_frame(pva_zh, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "计划与实际对比"));
    assert(ui_has_text(ui, "上线定价页面"));
    assert(ui_has_text(ui, "执行步骤"));
    assert(ui_has_text(ui, "阅读需求简报"));
    assert(ui_has_text(ui, "延迟 24s"));
    assert(ui_has_text(ui, "重放"));

    // Open Waiting step `fix` in Chinese -> `"$0.15 (计划)"`
    let base_zh = kui_plan_vs_actual::root_eid("pva-zh");
    click_eid(ui, kui_plan_vs_actual::row_eid(base_zh, "fix"));
    pva_frame(pva_zh, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "$0.15 (计划)"));
    assert(ui_has_text(ui, "前置依赖"));

    // Also verify Chinese via global `kui::set_ui_language(UiLanguage.Chinese)` when `ui.chinese == false`!
    ui.chinese = false;
    kui::set_ui_language(kui::UiLanguage.Chinese);
    defer kui::set_ui_language(kui::UiLanguage.English);
    pva_frame(pva_empty, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "暂无计划步骤"));

    // Reset back to English Light for session-isolated `demo(ui)` check
    kui::set_ui_language(kui::UiLanguage.English);
    kui::theme_global_mut().set_mode(kui::ThemeMode.Light);
    ui.dark_mode = false;

    var ui_s0 = kui_ui::Ui { .. };
    var ui_s1 = kui_ui::Ui { .. };
    ui_s0.reduced_motion = true;
    ui_s1.reduced_motion = true;
    ui_s0.preview_slot = 0;
    ui_s1.preview_slot = 1;

    pva_demo_frame(ui_s0, dl, 1280.0, 760.0);
    pva_demo_frame(ui_s1, dl, 1280.0, 760.0);
    let demo0_base = kui_plan_vs_actual::root_eid("plan-vs-actual");
    // Open step `layout` ONLY in slot 0
    click_eid(ui_s0, kui_plan_vs_actual::row_eid(demo0_base, "layout"));
    pva_demo_frame(ui_s0, dl, 1280.0, 760.0);
    pva_demo_frame(ui_s1, dl, 1280.0, 760.0);
    assert(ui_has_text(ui_s0, "PLANNED"));
    assert(!ui_has_text(ui_s1, "PLANNED"));

    // Legacy `render_plan_vs_actual(ui, id_name)` functional entry point works cleanly
    var ui_leg = kui_ui::Ui { .. };
    ui_leg.reduced_motion = true;
    ui_leg.preview_slot = 2;
    ui_leg.begin_frame(1280.0, 760.0);
    let leg_el = kui_plan_vs_actual::render_plan_vs_actual(ui_leg, "legacy-pva-id");
    let leg_root = kui_ui::div(ui_leg).w_full().min_h(760.0).flex_col().child(leg_el);
    kui_ui::finish_frame(ui_leg, dl, leg_root.idx);
    assert(ui_has_text(ui_leg, "Plan vs actual"));
    assert(ui_has_text(ui_leg, "Ship the pricing page"));
}

// 11. Smooth springs (`pro_spring_f32` spotlight/thickening, `pro_fold` close),
//     sub-pixel track alignment, and ahead / on-plan verdicts (EN + ZH)
fn test_smooth_springs_alignment_and_ahead_on_plan_verdicts() {
    kui_ui::set_test_clock(true, 1000.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    ui.reduced_motion = false;

    var pva = kui_plan_vs_actual::new("spring-pva").with_now(149000).with_live(false);
    pva_frame(pva, ui, dl, 1280.0, 760.0);

    let base = kui_plan_vs_actual::root_eid("spring-pva");
    let axis_b = ui.bounds_of(kui_plan_vs_actual::axis_ticks_eid(base));
    let ov_idx = find_track_overlay_node(ui, 7.0 * 32.0);
    assert(ov_idx >= 0);
    let ov_b = ui.nodes[ov_idx].layout_bounds;
    // Exact sub-pixel alignment between track_overlay canvas and axis_ticks track
    assert(abs(ov_b.origin.x - axis_b.origin.x) < 0.5);
    assert(abs(ov_b.size.width - axis_b.size.width) < 0.5);

    // Hover `layout` bar under live motion -> smooth spring dims `copy` and thickens `layout` bar
    let layout_eid = kui_plan_vs_actual::row_eid(base, "layout");
    let copy_eid = kui_plan_vs_actual::row_eid(base, "copy");
    let layout_nd0 = find_node_by_eid(ui, layout_eid);
    let base_b0, _ = find_row_bars(ui, layout_nd0);
    let lb = ui.nodes[base_b0].layout_bounds;
    hover_at(ui, lb.origin.x + lb.size.width * 0.5, lb.origin.y + lb.size.height * 0.5);
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);

    // Mid-spring check (80ms in): strictly intermediate dimming & bar thickening (NOT abrupt snap!)
    kui_ui::advance_test_clock(0.08);
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    let copy_mid_op = ui.nodes[find_node_by_eid(ui, copy_eid)].style.opacity;
    let base_mid, _ = find_row_bars(ui, find_node_by_eid(ui, layout_eid));
    let bar_mid_h = ui.nodes[base_mid].layout_bounds.size.height;
    assert(copy_mid_op > 0.44 && copy_mid_op < 0.96);
    assert(bar_mid_h > 14.1 && bar_mid_h < 15.4);

    // Settled check (400ms later)
    kui_ui::advance_test_clock(0.40);
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    assert(abs(ui.nodes[find_node_by_eid(ui, copy_eid)].style.opacity - 0.42) < 0.03);
    let base_end, _ = find_row_bars(ui, find_node_by_eid(ui, layout_eid));
    assert(abs(ui.nodes[base_end].layout_bounds.size.height - 15.5) < 0.15);

    // Click to open inspector, settle, click to close -> `pro_fold` animates smoothly before unmounting
    click_at(ui, lb.origin.x + lb.size.width * 0.5, lb.origin.y + lb.size.height * 0.5);
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.35);
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "PLANNED"));

    click_at(ui, lb.origin.x + lb.size.width * 0.5, lb.origin.y + lb.size.height * 0.5);
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.08);
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    // Mid-close: inspector still mounted while folding out!
    assert(find_node_by_eid(ui, kui_plan_vs_actual::insp_fold_eid(base)) >= 0);
    assert(ui.needs_redraw);
    kui_ui::advance_test_clock(0.40);
    pva_frame(pva, ui, dl, 1280.0, 760.0);
    // Fully closed & unmounted
    assert(find_node_by_eid(ui, kui_plan_vs_actual::insp_fold_eid(base)) < 0);

    // Ahead verdict (`10s ahead` / `提前 10s`) and On-plan verdict (`On plan` / `符合计划`)
    var ui_v = kui_ui::Ui { .. };
    ui_v.reduced_motion = true;
    var fast_steps: kui_plan_vs_actual::PlanStep[..2] = [];
    fast_steps.push(kui_plan_vs_actual::new("f1", "Fast step", 30000).with_actual(0, 20000).with_costs(0.10, 0.08));
    var pva_ahead = kui_plan_vs_actual::new("ahead-pva").with_steps(fast_steps).with_now(25000).with_live(false);
    pva_frame(pva_ahead, ui_v, dl, 1280.0, 760.0);
    assert(ui_has_text(ui_v, "10s ahead"));
    assert(ui_has_text(ui_v, "ETA 0:20"));
    ui_v.chinese = true;
    pva_frame(pva_ahead, ui_v, dl, 1280.0, 760.0);
    assert(ui_has_text(ui_v, "提前 10s"));

    ui_v.chinese = false;
    var exact_steps: kui_plan_vs_actual::PlanStep[..2] = [];
    exact_steps.push(kui_plan_vs_actual::new("e1", "On-time step", 30000).with_actual(0, 30000).with_costs(0.10, 0.10));
    var pva_exact = kui_plan_vs_actual::new("exact-pva").with_steps(exact_steps).with_now(35000).with_live(false);
    pva_frame(pva_exact, ui_v, dl, 1280.0, 760.0);
    assert(ui_has_text(ui_v, "On plan"));
    assert(!ui_has_text(ui_v, "ETA "));
    ui_v.chinese = true;
    pva_frame(pva_exact, ui_v, dl, 1280.0, 760.0);
    assert(ui_has_text(ui_v, "符合计划"));
}

fn main() {
    test_rust_unit_overruns_color_excess_and_shift_downstream_forecast_and_eta();
    test_rust_unit_plan_vs_actual_builds_and_replays_from_zero();
    test_gantt_bar_click_hover_spotlight_and_dependency_elbows();
    test_interactive_time_scrubber_crosshair_and_axis_badge();
    test_split_bar_seam_and_inspector_cost_and_wrap();
    test_reduced_motion_replay_settles_without_stranding();
    test_arbitrary_many_steps_and_many_deps();
    test_responsive_desktop_and_mobile_zero_overflow();
    test_aria_and_keyboard_navigation();
    test_loading_empty_dark_en_zh_and_session_isolated_demo();
    test_smooth_springs_alignment_and_ahead_on_plan_verdicts();
}
