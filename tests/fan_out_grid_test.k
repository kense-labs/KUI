// Comprehensive parity tests for KUI `fan-out-grid` (FanOutGrid):
//   1. Direct ports of Rust unit tests:
//      - `counts_aggregate_spend_and_estimate_eta_after_three_completions`
//      - `retry_failed_requeues_failures_with_incremented_attempts`
//   2. Full stateful API & builders (`FanOutGrid` + `FanOutTask` + `FanOutGridEvent` payloads,
//      `set_tasks`, `set_now_ms`, `select_task`, `toggle_filter`, `retry_failed`, `drain_events`,
//      workers fallback `running + retrying`, finished ETA, empty result on retry)
//   3. Real pointer coordinate hit-testing on `matrix_box`:
//      - Exact `(row, col)` hover lifts cell & opens/glides floating `252px` `.overlay()` popover
//      - Exact `(row, col)` click pins/unpins THAT specific cell (never linear cycling)
//      - Floating popover does NOT shift panel layout height & does NOT occlude cells underneath
//      - Exact visual parity (proportional typography, card shadow, no Prev/Next/#N, no invented Reset)
//   4. Full 2D keyboard navigation (`Left`, `Right`, `Up`, `Down`, `Home`, `End`, `Return`/`Space`, `Escape`)
//      & ARIA (`Role.Group`, `aria_label`, `tab_index(0)`, focus rings)
//   5. Dynamic matrix geometry for variable task counts (`12`, `60`, `240`, `300`) & desktop (`1280x760`)
//      + narrow mobile (`390x760`) responsive layout with zero horizontal overflow
//   6. Legend filter tray (`pro_pill_indicator`, `pro_spring_f32` `0.45`/`1.0` dimming) & `pro_phase` Retry exit
//   7. Staggered cell entrance animation (`delay`, `scale`, `alpha`, RAF) & reduced motion
//      (`ui.reduced_motion` and `kui::disabled_motion()`)
//   8. Loading skeletons, empty state + `"Load sample batch"` CTA, Dark theme, EN/ZH localization
//      (via both `ui.chinese` and `kui::UiLanguage.Chinese`), & session-isolated `demo(ui)`.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.fan_out_grid;

fn fog_frame(
    g: kui_fan_out_grid::FanOutGrid&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = g.render(ui);
    let root = kui_ui::div(ui).size_full().pt(160.0).child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn fog_demo_frame(
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = kui_fan_out_grid::demo(ui);
    let root = kui_ui::div(ui).size_full().pt(160.0).child(el);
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

fn cell_center(
    ui: kui_ui::Ui&,
    grid_id: u64,
    task_count: i64,
    cell_idx: i64,
) -> f32, f32 {
    let gb = ui.bounds_of(grid_id);
    assert(gb.size.width > 10.0 && gb.size.height > 5.0);
    let m = kui_fan_out_grid::compute_matrix_metrics(gb.size.width, task_count);
    let col = cell_idx % m.cols;
    let row = cell_idx / m.cols;
    let cx = gb.origin.x + col * m.step_x + 5.75;
    let cy = gb.origin.y + row * m.step_y + 5.75;
    return cx, cy;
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

fn ui_count_canvas_verts(ui: const kui_ui::Ui&) -> i64 {
    var total: i64 = 0;
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let nd .= ui.nodes[idx];
        if nd.payload == kui_ui::NodePayloadKind.CustomTris {
            total += nd.tri_count;
        }
        idx += 1;
    }
    total
}

fn assert_no_mono_text(ui: const kui_ui::Ui&) {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let nd .= ui.nodes[idx];
        if nd.payload == kui_ui::NodePayloadKind.Text {
            assert(nd.style.font_family != kui_ui::FontFamily.Mono);
        }
        idx += 1;
    }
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

// 1. Direct port of Rust `counts_aggregate_spend_and_estimate_eta_after_three_completions`
fn test_rust_unit_counts_aggregate_spend_and_estimate_eta_after_three_completions() {
    var tasks: kui_fan_out_grid::FanOutTask[..8] = [];
    tasks.push(
        kui_fan_out_grid::new("t1", "a.io")
            .with_status(kui_fan_out_grid::FanOutStatus.Done)
            .with_timing(0, 2000)
            .with_cost(0.02),
    );
    tasks.push(
        kui_fan_out_grid::new("t2", "b.io")
            .with_status(kui_fan_out_grid::FanOutStatus.Done)
            .with_timing(0, 2000)
            .with_cost(0.02),
    );
    tasks.push(
        kui_fan_out_grid::new("t3", "c.io")
            .with_status(kui_fan_out_grid::FanOutStatus.Done)
            .with_timing(0, 2000)
            .with_cost(0.02),
    );
    tasks.push(
        kui_fan_out_grid::new("t4", "d.io")
            .with_status(kui_fan_out_grid::FanOutStatus.Running)
            .with_start_ms(2000)
            .with_cost(0.01),
    );
    tasks.push(
        kui_fan_out_grid::new("t5", "e.io")
            .with_status(kui_fan_out_grid::FanOutStatus.Queued),
    );

    let c = kui_fan_out_grid::compute_fan_out_counts(tasks, 2, 2500);
    assert(c.done == 3);
    assert(c.running == 1);
    assert(c.queued == 1);
    assert(c.retrying == 0);
    assert(c.failed == 0);
    assert(c.total == 5);
    assert(abs(c.total_cost - 0.07) < 0.000001);
    assert(c.has_eta);
    assert(c.eta_secs == 2);
    assert(!c.has_finished);

    // Fallback when `workers <= 0` (`None` in Rust) -> uses `running + retrying` (= 1)
    let c_auto = kui_fan_out_grid::compute_fan_out_counts(tasks, 0, 2500);
    assert(c_auto.has_eta);
    assert(c_auto.eta_secs == 4);

    // Fewer than 3 completions -> ETA stays estimating (`has_eta == false`)
    var two_done: kui_fan_out_grid::FanOutTask[..4] = [];
    two_done.push(tasks[0]);
    two_done.push(tasks[1]);
    two_done.push(tasks[3]);
    let c_early = kui_fan_out_grid::compute_fan_out_counts(two_done, 2, 2500);
    assert(!c_early.has_eta);
    assert(!c_early.has_finished);

    // All terminal -> `has_finished == true`, `finished_secs` uses `max(max_end_ms, now_ms)`
    var all_done: kui_fan_out_grid::FanOutTask[..3] = [];
    all_done.push(tasks[0]);
    all_done.push(tasks[1]);
    all_done.push(
        kui_fan_out_grid::new("t6", "f.io")
            .with_status(kui_fan_out_grid::FanOutStatus.Failed)
            .with_timing(500, 4600),
    );
    let c_fin = kui_fan_out_grid::compute_fan_out_counts(all_done, 4, 3000);
    assert(!c_fin.has_eta);
    assert(c_fin.has_finished);
    assert(c_fin.finished_secs == 5);
}

// 2. Direct port of Rust `retry_failed_requeues_failures_with_incremented_attempts`
fn test_rust_unit_retry_failed_requeues_failures_with_incremented_attempts() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var g = kui_fan_out_grid::new("test-fog");
    let before = g.counts();
    assert(before.total == 240);
    assert(before.failed == 5);
    assert(before.done == 138);
    assert(before.running == 19);
    assert(before.retrying == 6);
    assert(before.queued == 72);

    // Activate Failed filter before retrying so we verify retry clears Failed filter
    g.toggle_filter(kui_fan_out_grid::FanOutStatus.Failed);
    assert(g.has_filter && g.active_filter == kui_fan_out_grid::FanOutStatus.Failed);

    let retried = g.retry_failed();
    assert(retried.len == before.failed);
    assert(retried[0] == "lead-031");
    assert(!g.has_filter);

    let after = g.counts();
    assert(after.failed == 0);
    assert(after.running == before.running + before.failed);

    // Verify exact field mutations on retried task (`result` MUST remain empty, NOT `"Fetching LinkedIn..."`!)
    let tks = g.tasks();
    let first = tks[31];
    assert(first.id == "lead-031");
    assert(first.status == kui_fan_out_grid::FanOutStatus.Running);
    assert(first.attempts == 4);
    assert(first.has_start && first.start_ms == 19400);
    assert(!first.has_end);
    assert(!first.has_error);
    assert(!first.has_error_zh);
    assert(!first.has_result);
    assert(!first.has_result_zh);

    // Verify typed events emitted (`FilterChanged` then `Retry { ids }`)
    let evs = g.drain_events();
    assert(evs.len == 2);
    let ok0 = match evs[0] {
        FilterChanged f => f.has_status && f.status == kui_fan_out_grid::FanOutStatus.Failed,
        _ => false,
    };
    let ok1 = match evs[1] {
        Retry r => r.ids.len == 5 && r.ids[0] == "lead-031" && r.ids[4] == "lead-134",
        _ => false,
    };
    assert(ok0 && ok1);
    assert(g.events().len == 0);
}

// 3. Full public builders & stateful methods (`with_title`, `with_icon`, `with_tasks`, `set_tasks`, `select_task`, etc.)
fn test_builders_custom_tasks_and_methods() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 10.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var batch: kui_fan_out_grid::FanOutTask[..4] = [];
    batch.push(
        kui_fan_out_grid::task_new("job-a", "alpha.dev")
            .with_label_zh("阿尔法节点")
            .with_status(kui_fan_out_grid::FanOutStatus.Done)
            .with_worker("gpu-01")
            .with_timing(100, 1500)
            .with_cost(0.025)
            .with_attempts(2)
            .with_result("Indexed 420 symbols")
            .with_result_zh("已索引 420 个符号"),
    );
    batch.push(
        kui_fan_out_grid::task_new("job-b", "beta.dev")
            .with_status(kui_fan_out_grid::FanOutStatus.Failed)
            .with_worker("gpu-02")
            .with_start_ms(1200)
            .with_end_ms(2900)
            .with_cost(0.011)
            .with_attempts(3)
            .with_error("503 upstream_overloaded")
            .with_error_zh("503 上游过载"),
    );
    batch.push(
        kui_fan_out_grid::task_new("job-c", "gamma.dev")
            .with_status(kui_fan_out_grid::FanOutStatus.Running)
            .with_worker("gpu-03")
            .with_start_ms(2000),
    );

    var g = kui_fan_out_grid::new("custom-batch")
        .with_title_zh("代码索引")
        .with_title("Code index")
        .with_job_zh("索引 3 个仓库")
        .with_job("Index 3 repos")
        .with_icon("github")
        .with_tasks(batch)
        .with_workers(4)
        .with_now_ms(4500)
        .with_selected_id("job-a");

    let sel0, has_sel0 = g.selected_task();
    assert(has_sel0 && sel0.id == "job-a" && sel0.label == "alpha.dev");

    fog_frame(g, ui, dl);
    assert(ui_has_text(ui, "Code index"));
    assert(ui_has_text(ui, "Index 3 repos"));
    assert(ui_has_text(ui, "alpha.dev"));
    assert(ui_has_text(ui, "gpu-01"));
    assert(ui_has_text(ui, "attempt 2"));
    assert(ui_has_text(ui, "$0.025"));
    assert(ui_has_text(ui, "Indexed 420 symbols"));
    assert(ui_has_text(ui, "Pinned · click cell or Esc to release"));
    assert_no_mono_text(ui);

    // Verify custom `with_title_zh` / `with_job_zh` set before `with_title` / `with_job` renders in ZH!
    kui::set_ui_language(kui::UiLanguage.Chinese);
    fog_frame(g, ui, dl);
    assert(ui_has_text(ui, "代码索引"));
    assert(ui_has_text(ui, "索引 3 个仓库"));
    assert(ui_has_text(ui, "阿尔法节点"));
    assert(ui_has_text(ui, "已索引 420 个符号"));
    kui::set_ui_language(kui::UiLanguage.English);

    // `select_task` emits `Select` payload
    g.select_task("job-b");
    let sel1, has_sel1 = g.selected_task();
    assert(has_sel1 && sel1.id == "job-b");
    let evs = g.drain_events();
    assert(evs.len == 1);
    let ok_sel = match evs[0] {
        Select s => s.has_task && s.task.id == "job-b",
        _ => false,
    };
    assert(ok_sel);

    // `set_tasks` preserves existing pin when still present, clears pin when removed
    var subset: kui_fan_out_grid::FanOutTask[..2] = [];
    subset.push(batch[1]);
    subset.push(batch[2]);
    g.set_tasks(subset);
    let _, still_pinned = g.selected_task();
    assert(still_pinned);

    var subset2: kui_fan_out_grid::FanOutTask[..1] = [];
    subset2.push(batch[2]);
    g.set_tasks(subset2);
    let _, cleared_pin = g.selected_task();
    assert(!cleared_pin);

    g.set_now_ms(9000);
    assert(g.now_ms == 9000);
}

// 4. Real pointer coordinate hover, exact cell click-to-pin, floating 252px popover & X/Y glide
fn test_real_pointer_hit_testing_floating_popover_and_glide() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui::theme_global_mut().reduced_motion = false;
    kui_ui::set_test_clock(true, 20.0);
    defer kui_ui::set_test_clock(false);

    var g = kui_fan_out_grid::new("ptr-fog");
    let base = kui_fan_out_grid::root_eid("ptr-fog");
    let eid_panel = kui_fan_out_grid::panel_eid(base);
    let eid_grid = kui_fan_out_grid::grid_eid(base);
    let eid_tip = kui_fan_out_grid::tip_card_eid(base);

    // Initial frame to establish layout bounds
    kui_ui::advance_test_clock(1.0);
    fog_frame(g, ui, dl, 1280.0, 760.0);
    let panel_h_closed = ui.bounds_of(eid_panel).size.height;
    assert(panel_h_closed > 100.0);
    assert(find_node_by_eid(ui, eid_tip) < 0);

    // Verify card shadow is attached to panel
    let panel_ni = find_node_by_eid(ui, eid_panel);
    assert(panel_ni >= 0 && ui.nodes[panel_ni].style.has_shadow);

    // Hover exact cell #31 (row 0, col 31 -> Failed `notion.so #1`)
    let x31, y31 = cell_center(ui, eid_grid, 240, 31);
    hover_at(ui, x31, y31);
    kui_ui::advance_test_clock(0.02);
    fog_frame(g, ui, dl, 1280.0, 760.0);
    assert(g.has_hovered && g.hovered_idx == 31);
    assert(!g.has_pinned);

    // Advance so popover opens clearly
    kui_ui::advance_test_clock(0.25);
    fog_frame(g, ui, dl, 1280.0, 760.0);
    let tip_ni = find_node_by_eid(ui, eid_tip);
    assert(tip_ni >= 0);
    assert(ui.nodes[tip_ni].style.overlay_layer);
    assert(abs(ui.nodes[tip_ni].layout_bounds.size.width - 252.0) < 0.5);
    // Floating overlay MUST NOT shift panel height!
    assert(abs(ui.bounds_of(eid_panel).size.height - panel_h_closed) < 0.5);
    assert(ui_has_text(ui, "notion.so #1"));
    assert(ui_has_text(ui, "429 rate_limit_exceeded"));
    // Hover-only must NOT show pin hint or invented Prev/Next/#N!
    assert(!ui_has_text(ui, "Pinned · click cell or Esc to release"));
    assert(!ui_has_text(ui, "#32"));

    let tip_x_at_31 = ui.nodes[tip_ni].layout_bounds.origin.x;
    let tip_y_at_31 = ui.nodes[tip_ni].layout_bounds.origin.y;

    // Move hover across grid to cell #146 (row 3, col 26 -> Running `vercel.com #6`)
    // Verify smooth X/Y Slide glide (mid-flight position strictly between start & end!)
    let x146, y146 = cell_center(ui, eid_grid, 240, 146);
    hover_at(ui, x146, y146);
    kui_ui::advance_test_clock(0.016);
    fog_frame(g, ui, dl, 1280.0, 760.0);
    assert(g.has_hovered && g.hovered_idx == 146);
    assert(ui_has_text(ui, "vercel.com #6"));
    assert(ui_has_text(ui, "Fetching LinkedIn"));

    kui_ui::advance_test_clock(0.045);
    fog_frame(g, ui, dl, 1280.0, 760.0);
    let tip_ni_mid = find_node_by_eid(ui, eid_tip);
    assert(tip_ni_mid >= 0);
    let mid_x = ui.nodes[tip_ni_mid].layout_bounds.origin.x;
    let mid_y = ui.nodes[tip_ni_mid].layout_bounds.origin.y;
    assert(ui.needs_redraw);

    kui_ui::advance_test_clock(0.35);
    fog_frame(g, ui, dl, 1280.0, 760.0);
    let tip_ni_end = find_node_by_eid(ui, eid_tip);
    let end_x = ui.nodes[tip_ni_end].layout_bounds.origin.x;
    let end_y = ui.nodes[tip_ni_end].layout_bounds.origin.y;
    // Cell 146 (col 26, row 3) is left and lower than cell 31 (col 31, row 0)
    assert(end_x < tip_x_at_31 - 10.0);
    assert(end_y > tip_y_at_31 + 20.0);
    assert(mid_x < tip_x_at_31 && mid_x > end_x);
    assert(mid_y > tip_y_at_31 && mid_y < end_y);

    // Hover & click cell #66 (row 1, col 26 — directly underneath cell #146's open popover!)
    let x66, y66 = cell_center(ui, eid_grid, 240, 66);
    hover_at(ui, x66, y66);
    kui_ui::advance_test_clock(0.02);
    fog_frame(g, ui, dl, 1280.0, 760.0);
    assert(g.has_hovered && g.hovered_idx == 66);

    // Press Escape while pointer rests stationary on cell #66 -> popover stays closed across subsequent frames!
    press_key(ui, "Escape");
    kui_ui::advance_test_clock(0.02);
    fog_frame(g, ui, dl, 1280.0, 760.0);
    assert(!g.has_hovered);
    kui_ui::advance_test_clock(0.25);
    fog_frame(g, ui, dl, 1280.0, 760.0);
    assert(!g.has_hovered);
    assert(find_node_by_eid(ui, eid_tip) < 0);

    // Click exact cell #108 (row 2, col 28 -> Retrying `clerk.com #4`) to pin THAT exact cell
    let x108, y108 = cell_center(ui, eid_grid, 240, 108);
    click_at(ui, x108, y108);
    kui_ui::advance_test_clock(0.02);
    fog_frame(g, ui, dl, 1280.0, 760.0);
    let pin108, has_pin108 = g.selected_task();
    assert(has_pin108 && pin108.id == "lead-108");
    assert(ui_has_text(ui, "clerk.com #4"));
    assert(ui_has_text(ui, "WHOIS socket timeout"));
    assert(ui_has_text(ui, "Pinned · click cell or Esc to release"));

    // Move mouse away -> pinned inspector stays open on #108!
    move_away(ui);
    kui_ui::advance_test_clock(0.05);
    fog_frame(g, ui, dl, 1280.0, 760.0);
    assert(!g.has_hovered);
    assert(ui_has_text(ui, "clerk.com #4"));
    assert(ui_has_text(ui, "Pinned · click cell or Esc to release"));

    // Click cell #0 (row 0, col 0 -> `linear.app`) -> pins #0 directly (NOT sequential #109!)
    let x0, y0 = cell_center(ui, eid_grid, 240, 0);
    click_at(ui, x0, y0);
    kui_ui::advance_test_clock(0.02);
    fog_frame(g, ui, dl, 1280.0, 760.0);
    let pin0, has_pin0 = g.selected_task();
    assert(has_pin0 && pin0.id == "lead-000");
    assert(ui_has_text(ui, "linear.app"));

    // Click cell #0 again -> unpins!
    click_at(ui, x0, y0);
    kui_ui::advance_test_clock(0.02);
    fog_frame(g, ui, dl, 1280.0, 760.0);
    let _, still_pin0 = g.selected_task();
    assert(!still_pin0);

    // Move mouse away and let popover close via `pro_phase` exit
    move_away(ui);
    kui_ui::advance_test_clock(0.06);
    fog_frame(g, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, eid_tip) >= 0); // Still fading out smoothly
    kui_ui::advance_test_clock(0.25);
    fog_frame(g, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, eid_tip) < 0); // Fully exited
    assert_no_mono_text(ui);
}

// 5. Full 2D keyboard navigation (`Left`, `Right`, `Up`, `Down`, `Home`, `End`, `Return`/`Space`, `Escape`) & ARIA
fn test_2d_keyboard_navigation_and_aria() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 30.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var g = kui_fan_out_grid::new("kb-fog");
    let base = kui_fan_out_grid::root_eid("kb-fog");
    let eid_grid = kui_fan_out_grid::grid_eid(base);
    let eid_legend = kui_fan_out_grid::legend_eid(base);

    fog_frame(g, ui, dl, 1280.0, 760.0);

    // Verify ARIA roles, labels, tab_index, and focus rings
    let grid_ni = find_node_by_eid(ui, eid_grid);
    let leg_ni = find_node_by_eid(ui, eid_legend);
    assert(grid_ni >= 0 && leg_ni >= 0);
    assert(ui.nodes[grid_ni].style.role == kgpui::Role.Group);
    assert(ui.nodes[grid_ni].aria_len > 0);
    assert(ui.nodes[grid_ni].style.tab_index == 0);
    assert(ui.nodes[grid_ni].style.has_focus_ring);
    assert(ui.nodes[leg_ni].style.role == kgpui::Role.Group);
    assert(ui.nodes[leg_ni].aria_len > 0);

    let cols = kui_fan_out_grid::compute_matrix_metrics(ui.bounds_of(eid_grid).size.width, 240).cols;
    assert(cols == 40);

    // Focus grid via keyboard
    ui.set_focus(eid_grid, true);

    // Right (+1): 0 -> 1
    press_key(ui, "Right");
    fog_frame(g, ui, dl, 1280.0, 760.0);
    assert(g.has_focused && g.focused_idx == 1);
    assert(ui_has_text(ui, "stripe.com"));

    // Down (+cols): 1 -> 41
    press_key(ui, "Down");
    fog_frame(g, ui, dl, 1280.0, 760.0);
    assert(g.focused_idx == 1 + cols);

    // Left (-1): 41 -> 40
    press_key(ui, "Left");
    fog_frame(g, ui, dl, 1280.0, 760.0);
    assert(g.focused_idx == cols);

    // Up (-cols): 40 -> 0
    press_key(ui, "Up");
    fog_frame(g, ui, dl, 1280.0, 760.0);
    assert(g.focused_idx == 0);

    // Clamping at 0 on Up/Left
    press_key(ui, "Left");
    fog_frame(g, ui, dl, 1280.0, 760.0);
    assert(g.focused_idx == 0);

    // End -> 239 (`ramp.com #9`)
    press_key(ui, "End");
    fog_frame(g, ui, dl, 1280.0, 760.0);
    assert(g.focused_idx == 239);
    assert(ui_has_text(ui, "ramp.com #9"));

    // Clamping at 239 on Right/Down
    press_key(ui, "Down");
    fog_frame(g, ui, dl, 1280.0, 760.0);
    assert(g.focused_idx == 239);

    // Home -> 0
    press_key(ui, "Home");
    fog_frame(g, ui, dl, 1280.0, 760.0);
    assert(g.focused_idx == 0);

    // Return pins cell 0
    press_key(ui, "Return");
    fog_frame(g, ui, dl, 1280.0, 760.0);
    let pk0, has_pk0 = g.selected_task();
    assert(has_pk0 && pk0.id == "lead-000");
    assert(ui_has_text(ui, "Pinned · click cell or Esc to release"));

    // Space unpins cell 0
    press_key(ui, "Space");
    fog_frame(g, ui, dl, 1280.0, 760.0);
    let _, has_pk1 = g.selected_task();
    assert(!has_pk1);

    // Pin again with Return, then release via Escape
    press_key(ui, "Return");
    fog_frame(g, ui, dl, 1280.0, 760.0);
    assert(g.has_pinned);

    press_key(ui, "Escape");
    fog_frame(g, ui, dl, 1280.0, 760.0);
    assert(!g.has_pinned);
    assert(!g.has_focused);
    assert(!g.has_hovered);
    assert(find_node_by_eid(ui, kui_fan_out_grid::tip_card_eid(base)) < 0);
}

// 6. Dynamic matrix geometry for variable task counts (`12`, `60`, `240`, `300`) & desktop + mobile (`390x760`)
fn test_dynamic_matrix_variable_counts_and_responsive_mobile() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 40.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    // Metric assertions across variable counts & widths
    let m12 = kui_fan_out_grid::compute_matrix_metrics(578.0, 12);
    assert(m12.cols == 40 && m12.rows == 1);
    assert(abs(m12.step_x - 14.5) < 0.01); // single row does NOT stretch across 578px
    assert(abs(m12.height - 11.5) < 0.01);

    let m60 = kui_fan_out_grid::compute_matrix_metrics(578.0, 60);
    assert(m60.cols == 40 && m60.rows == 2);
    assert(m60.step_x > 14.5);
    assert(abs(m60.height - 26.0) < 0.01);

    let m240 = kui_fan_out_grid::compute_matrix_metrics(578.0, 240);
    assert(m240.cols == 40 && m240.rows == 6);
    assert(abs(m240.height - 84.0) < 0.01);

    let m300 = kui_fan_out_grid::compute_matrix_metrics(578.0, 300);
    assert(m300.cols == 40 && m300.rows == 8);
    assert(abs(m300.height - 113.0) < 0.01);

    // Narrow mobile 390px -> grid_w = 360px -> 25 cols, 10 rows for 240 tasks
    let m_mob = kui_fan_out_grid::compute_matrix_metrics(360.0, 240);
    assert(m_mob.cols == 25 && m_mob.rows == 10);

    // Render 12-task, 60-task, and 300-task batches cleanly
    var tasks12: kui_fan_out_grid::FanOutTask[..12] = [];
    var i12: i64 = 0;
    while i12 < 12 {
        var tid: u8[..24] = [];
        format(tid, "s-", i12);
        var lbl: u8[..24] = [];
        format(lbl, "svc-", i12, ".io");
        tasks12.push(kui_fan_out_grid::new(tid, lbl).with_status(kui_fan_out_grid::FanOutStatus.Done));
        i12 += 1;
    }
    var g12 = kui_fan_out_grid::new("grid-12").with_tasks(tasks12);
    fog_frame(g12, ui, dl, 1280.0, 760.0);
    let b12 = ui.bounds_of(kui_fan_out_grid::grid_eid(kui_fan_out_grid::root_eid("grid-12")));
    assert(abs(b12.size.height - 11.5) < 0.5);
    assert_no_horizontal_overflow(ui, 1280.0);

    // Click cell #7 on 12-task grid and verify exact hit
    let x7, y7 = cell_center(ui, kui_fan_out_grid::grid_eid(kui_fan_out_grid::root_eid("grid-12")), 12, 7);
    click_at(ui, x7, y7);
    fog_frame(g12, ui, dl, 1280.0, 760.0);
    let s7, has_s7 = g12.selected_task();
    assert(has_s7 && s7.id == "s-7");

    // 60-task grid
    var tasks60: kui_fan_out_grid::FanOutTask[..60] = [];
    var i60: i64 = 0;
    while i60 < 60 {
        var tid: u8[..24] = [];
        format(tid, "m-", i60);
        tasks60.push(kui_fan_out_grid::new(tid, tid).with_status(kui_fan_out_grid::FanOutStatus.Running));
        i60 += 1;
    }
    var g60 = kui_fan_out_grid::new("grid-60").with_tasks(tasks60);
    fog_frame(g60, ui, dl, 1280.0, 760.0);
    let b60 = ui.bounds_of(kui_fan_out_grid::grid_eid(kui_fan_out_grid::root_eid("grid-60")));
    assert(abs(b60.size.height - 26.0) < 0.5);

    // 300-task grid
    var tasks300: kui_fan_out_grid::FanOutTask[..300] = [];
    var i300: i64 = 0;
    while i300 < 300 {
        var tid: u8[..24] = [];
        format(tid, "b-", i300);
        tasks300.push(kui_fan_out_grid::new(tid, tid).with_status(kui_fan_out_grid::FanOutStatus.Done));
        i300 += 1;
    }
    var g300 = kui_fan_out_grid::new("grid-300").with_tasks(tasks300);
    fog_frame(g300, ui, dl, 1280.0, 760.0);
    let b300 = ui.bounds_of(kui_fan_out_grid::grid_eid(kui_fan_out_grid::root_eid("grid-300")));
    assert(abs(b300.size.height - 113.0) < 0.5);

    // Default 240-task grid on Desktop (1280x760) then resized to narrow Mobile (390x760)
    var g240 = kui_fan_out_grid::new("resp-fog");
    let base = kui_fan_out_grid::root_eid("resp-fog");
    let eid_grid = kui_fan_out_grid::grid_eid(base);
    fog_frame(g240, ui, dl, 1280.0, 760.0);
    assert(abs(ui.bounds_of(eid_grid).size.height - 84.0) < 0.5);
    assert_no_horizontal_overflow(ui, 1280.0);

    // Resize to mobile 390x760 -> adapts to 25 cols x 10 rows with ZERO horizontal overflow!
    fog_frame(g240, ui, dl, 390.0, 760.0);
    fog_frame(g240, ui, dl, 390.0, 760.0);
    let mob_b = ui.bounds_of(eid_grid);
    assert(mob_b.size.width <= 364.0);
    assert(mob_b.size.height > 130.0); // 10 rows = 142px
    assert_no_horizontal_overflow(ui, 390.0);

    // Real pointer hit-testing on narrow 390px mobile viewport: click cell #52 (row 2, col 2)
    let xm, ym = cell_center(ui, eid_grid, 240, 52);
    click_at(ui, xm, ym);
    fog_frame(g240, ui, dl, 390.0, 760.0);
    let mob_sel, has_mob_sel = g240.selected_task();
    assert(has_mob_sel && mob_sel.id == "lead-052");
    assert_no_horizontal_overflow(ui, 390.0);
}

// 7. Legend filter buttons (`pro_pill_indicator`, `pro_spring_f32` dim) & `pro_phase` Retry button (NO Reset!)
fn test_legend_filters_and_retry_presence() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui::theme_global_mut().reduced_motion = false;
    kui_ui::set_test_clock(true, 50.0);
    defer kui_ui::set_test_clock(false);

    var g = kui_fan_out_grid::new("flt-fog");
    let base = kui_fan_out_grid::root_eid("flt-fog");
    let eid_flt_done = kui_fan_out_grid::filter_eid(base, kui_fan_out_grid::FanOutStatus.Done);
    let eid_flt_fail = kui_fan_out_grid::filter_eid(base, kui_fan_out_grid::FanOutStatus.Failed);
    let eid_retry = kui_fan_out_grid::retry_btn_eid(base);

    kui_ui::advance_test_clock(1.0);
    fog_frame(g, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "Retry 5 failed"));
    assert(!ui_has_text(ui, "Reset"));

    // Click Failed filter button
    click_eid(ui, eid_flt_fail);
    kui_ui::advance_test_clock(0.02);
    fog_frame(g, ui, dl, 1280.0, 760.0);
    assert(g.has_filter && g.active_filter == kui_fan_out_grid::FanOutStatus.Failed);

    // Advance spring -> verify `aria_toggled` (`checked`) on Failed button & dimmed opacity on Done wrapper
    kui_ui::advance_test_clock(0.35);
    fog_frame(g, ui, dl, 1280.0, 760.0);
    let fail_ni = find_node_by_eid(ui, eid_flt_fail);
    let done_ni = find_node_by_eid(ui, eid_flt_done);
    assert(fail_ni >= 0 && done_ni >= 0);
    assert(ui.nodes[fail_ni].style.has_checked && ui.nodes[fail_ni].style.checked);
    assert(ui.nodes[done_ni].style.has_checked && !ui.nodes[done_ni].style.checked);
    let done_wrap = ui.nodes[done_ni].parent;
    assert(done_wrap >= 0 && abs(ui.nodes[done_wrap].style.opacity - 0.45) < 0.05);

    // Click Retry button -> retries 5 failed tasks, clears Failed filter, smoothly fades out Retry button, NO Reset!
    click_eid(ui, eid_retry);
    kui_ui::advance_test_clock(0.02);
    fog_frame(g, ui, dl, 1280.0, 760.0);
    assert(g.counts().failed == 0);
    assert(!g.has_filter);
    assert(!ui_has_text(ui, "Reset"));

    // Mid-exit at +0.06s: Retry button is still fading out (`pro_phase` 0.16s exit)
    kui_ui::advance_test_clock(0.06);
    fog_frame(g, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, eid_retry) >= 0);

    // After exit completes: Retry button unmounted cleanly, still NO invented Reset button
    kui_ui::advance_test_clock(0.25);
    fog_frame(g, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, eid_retry) < 0);
    assert(!ui_has_text(ui, "Reset"));
}

// 8. Staggered cell entrance animation & reduced motion (`ui.reduced_motion` and `kui::disabled_motion()`)
fn test_staggered_entrance_and_reduced_motion() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui::theme_global_mut().reduced_motion = false;
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);
    defer { kui::theme_global_mut().reduced_motion = false; }

    // Mount with live motion enabled
    var g = kui_fan_out_grid::new("anim-fog");
    kui_ui::advance_test_clock(0.02);
    fog_frame(g, ui, dl, 1280.0, 760.0);
    let verts_early = ui_count_canvas_verts(ui);
    assert(ui.needs_redraw);

    // At +0.85s, all 240 staggered cells have entered -> significantly more vertices than at 0.02s!
    kui_ui::advance_test_clock(0.83);
    fog_frame(g, ui, dl, 1280.0, 760.0);
    let verts_full = ui_count_canvas_verts(ui);
    assert(verts_full > verts_early * 3);

    // Settled all-Done batch stops requesting RAF after 0.90s
    var done_batch: kui_fan_out_grid::FanOutTask[..4] = [];
    done_batch.push(kui_fan_out_grid::new("d1", "a.io").with_status(kui_fan_out_grid::FanOutStatus.Done).with_timing(0, 1000));
    done_batch.push(kui_fan_out_grid::new("d2", "b.io").with_status(kui_fan_out_grid::FanOutStatus.Done).with_timing(0, 1000));
    var g_done = kui_fan_out_grid::new("done-fog").with_tasks(done_batch);
    kui_ui::advance_test_clock(1.5);
    fog_frame(g_done, ui, dl, 1280.0, 760.0);
    fog_frame(g_done, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);

    // Reduced motion via `ui.reduced_motion = true`: all 240 cells appear immediately at t = 0.0s, no RAF!
    ui.reduced_motion = true;
    var g_rm = kui_fan_out_grid::new("rm-fog");
    fog_frame(g_rm, ui, dl, 1280.0, 760.0);
    fog_frame(g_rm, ui, dl, 1280.0, 760.0);
    let verts_rm = ui_count_canvas_verts(ui);
    assert(verts_rm > verts_early * 3);
    assert(!ui.needs_redraw);

    // Reduced motion via global `kui::set_disabled_motion(true)` also suppresses RAF!
    ui.reduced_motion = false;
    kui::theme_global_mut().reduced_motion = true;
    var g_dm = kui_fan_out_grid::new("dm-fog");
    fog_frame(g_dm, ui, dl, 1280.0, 760.0);
    fog_frame(g_dm, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);
}

// 9. Loading skeletons, empty state + `"Load sample batch"`, Dark theme, EN/ZH, & session-isolated `demo(ui)`
fn test_loading_empty_dark_locale_and_demo_isolation() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui::theme_global_mut().reduced_motion = false;
    kui_ui::set_test_clock(true, 200.0);
    defer kui_ui::set_test_clock(false);
    defer kui::set_ui_language(kui::UiLanguage.English);
    defer kui::reset_theme();

    // Loading state on desktop + mobile (390x760)
    var g_load = kui_fan_out_grid::new("load-fog").with_loading(true);
    let load_eid = kui_fan_out_grid::loading_eid(kui_fan_out_grid::root_eid("load-fog"));
    fog_frame(g_load, ui, dl, 1280.0, 760.0);
    let load_ni = find_node_by_eid(ui, load_eid);
    assert(load_ni >= 0 && ui.nodes[load_ni].style.busy);
    assert(ui.needs_redraw);
    assert_no_horizontal_overflow(ui, 1280.0);

    fog_frame(g_load, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);

    // Empty state + clicking `"Load sample batch"` CTA restores 240 tasks
    var empty_slice: kui_fan_out_grid::FanOutTask[..1] = [];
    var g_empty = kui_fan_out_grid::new("empty-fog").with_tasks(empty_slice).with_empty(true);
    let empty_base = kui_fan_out_grid::root_eid("empty-fog");
    let cta_eid = kui_fan_out_grid::empty_load_eid(empty_base);
    ui.reduced_motion = true;
    fog_frame(g_empty, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "No fan-out tasks queued"));
    assert(ui_has_text(ui, "Load sample batch"));

    click_eid(ui, cta_eid);
    fog_frame(g_empty, ui, dl, 1280.0, 760.0);
    assert(!g_empty.empty);
    assert(g_empty.tasks().len == 240);
    assert(ui_has_text(ui, "Enrich 240 leads"));

    // Chinese localization via global `UiLanguage.Chinese` (with `ui.chinese == false`!) + Dark theme
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    ui.dark_mode = true;
    ui.chinese = false;
    kui::set_ui_language(kui::UiLanguage.Chinese);
    g_empty.select_task("lead-031");
    fog_frame(g_empty, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "并发扇出"));
    assert(ui_has_text(ui, "补全 240 条线索"));
    assert(ui_has_text(ui, "重试 5 个失败项"));
    assert(ui_has_text(ui, "剩余约 "));
    assert(ui_has_text(ui, "上游富化接口连续 3 次返回 429 速率限制错误"));
    assert(ui_has_text(ui, "已固定 · 点击单元格或按 Esc 取消"));
    assert(ui_has_text(ui, "第 3 次尝试"));

    // Session-isolated `demo(ui)` across `preview_slot = 0` and `preview_slot = 1`
    kui::theme_global_mut().set_mode(kui::ThemeMode.Light);
    kui::set_ui_language(kui::UiLanguage.English);
    var ui_a = kui_ui::Ui { .. };
    var ui_b = kui_ui::Ui { .. };
    kui::init(ui_a);
    kui::init(ui_b);
    ui_a.reduced_motion = true;
    ui_b.reduced_motion = true;
    ui_a.preview_slot = 0;
    ui_b.preview_slot = 1;

    fog_demo_frame(ui_a, dl, 1280.0, 760.0);
    fog_demo_frame(ui_b, dl, 1280.0, 760.0);
    assert(ui_has_text(ui_a, "Retry 5 failed"));
    assert(ui_has_text(ui_b, "Retry 5 failed"));

    // Click Retry in preview slot 0 -> slot 0 clears failures, slot 1 remains untouched!
    let retry0 = kui_fan_out_grid::retry_btn_eid(kui_fan_out_grid::root_eid("fan-out-grid"));
    click_eid(ui_a, retry0);
    fog_demo_frame(ui_a, dl, 1280.0, 760.0);
    fog_demo_frame(ui_b, dl, 1280.0, 760.0);
    assert(!ui_has_text(ui_a, "Retry 5 failed"));
    assert(ui_has_text(ui_b, "Retry 5 failed"));
}

fn main() {
    test_rust_unit_counts_aggregate_spend_and_estimate_eta_after_three_completions();
    test_rust_unit_retry_failed_requeues_failures_with_incremented_attempts();
    test_builders_custom_tasks_and_methods();
    test_real_pointer_hit_testing_floating_popover_and_glide();
    test_2d_keyboard_navigation_and_aria();
    test_dynamic_matrix_variable_counts_and_responsive_mobile();
    test_legend_filters_and_retry_presence();
    test_staggered_entrance_and_reduced_motion();
    test_loading_empty_dark_locale_and_demo_isolation();
    print("fan_out_grid_test: all 9 suites passed");
}
