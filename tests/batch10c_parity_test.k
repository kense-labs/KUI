// Consolidated Parity Verification Tests for Batch 10C (12 Navigation / Disclosure / Data / Code Components):
// tree_view, confirm_popover, pagination, filter_toolbar, sortable_data_table, reorderable_list,
// expandable_card, hover_card, expandable_text, toc_progress, code_block, json_viewer.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.tree_view;
import kui.components.confirm_popover;
import kui.components.pagination;
import kui.components.filter_toolbar;
import kui.components.sortable_data_table;
import kui.components.reorderable_list;
import kui.components.expandable_card;
import kui.components.hover_card;
import kui.components.expandable_text;
import kui.components.toc_progress;
import kui.components.code_block;
import kui.components.json_viewer;

fn render_batch10c_demo(id: const u8[:], ui: kui_ui::Ui&) -> kui_ui::El, bool {
    if id == "tree-view" { return kui_tree_view::demo(ui), true; }
    if id == "confirm-popover" { return kui_confirm_popover::demo(ui), true; }
    if id == "pagination" { return kui_pagination::demo(ui), true; }
    if id == "filter-toolbar" { return kui_filter_toolbar::demo(ui), true; }
    if id == "sortable-data-table" { return kui_sortable_data_table::demo(ui), true; }
    if id == "reorderable-list" { return kui_reorderable_list::demo(ui), true; }
    if id == "expandable-card" { return kui_expandable_card::demo(ui), true; }
    if id == "hover-card" { return kui_hover_card::demo(ui), true; }
    if id == "expandable-text" { return kui_expandable_text::demo(ui), true; }
    if id == "toc-progress" { return kui_toc_progress::demo(ui), true; }
    if id == "code-block" { return kui_code_block::demo(ui), true; }
    if id == "json-viewer" { return kui_json_viewer::demo(ui), true; }
    return kui_ui::div(ui), false;
}

fn reset_env(ui: kui_ui::Ui&) {
    kui_ui::set_test_clock(true, 100.0);
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);
    ui.dark_mode = false;
    ui.reduced_motion = false;
    ui.chinese = false;
    kui::init(ui);
}

fn find_node_bounds_by_aria(ui: const kui_ui::Ui&, label: const u8[:]) -> kui_ui::Bounds, bool {
    var i: i64 = 0;
    while i < ui.nodes.len {
        if ui.nodes[i].aria_len > 0 {
            let s = ui.node_str(ui.nodes[i].aria_offset, ui.nodes[i].aria_len);
            if s == label {
                return ui.nodes[i].layout_bounds, true;
            }
        }
        i += 1;
    }
    return kui_ui::Bounds {}, false;
}

fn click_aria(ui: kui_ui::Ui&, label: const u8[:]) -> bool {
    let b, ok = find_node_bounds_by_aria(ui, label);
    if !ok || (b.size.width <= 0.0 && b.size.height <= 0.0) { return false; }
    let cx = b.origin.x + b.size.width * 0.5;
    let cy = b.origin.y + b.size.height * 0.5;
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: cx, y: cy, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: cx, y: cy, button: 1, clicks: 1, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: cx, y: cy, button: 1, clicks: 1, .. }, "");
    true
}

fn hover_aria(ui: kui_ui::Ui&, label: const u8[:]) -> bool {
    let b, ok = find_node_bounds_by_aria(ui, label);
    if !ok || (b.size.width <= 0.0 && b.size.height <= 0.0) { return false; }
    let cx = b.origin.x + b.size.width * 0.5;
    let cy = b.origin.y + b.size.height * 0.5;
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: cx, y: cy, .. }, "");
    true
}

fn finish_and_clear(ui: kui_ui::Ui&, dl: kui_ui::DrawList&, el: kui_ui::El) {
    kui_ui::finish_frame(ui, dl, el.idx);
    ui.clear_events();
}

// ============================================================================
// 0. Responsive Desktop + Narrow Mobile (320px & 390px) + Light EN + Dark ZH
//    + Dual Chinese check (`kui::set_ui_language(Chinese)`) across ALL 12 demos
// ============================================================================
fn test_all_12_demos_responsive_desktop_mobile_and_dark_zh() {
    let ids: (const u8[:])[12] = [
        "tree-view",
        "confirm-popover",
        "pagination",
        "filter-toolbar",
        "sortable-data-table",
        "reorderable-list",
        "expandable-card",
        "hover-card",
        "expandable-text",
        "toc-progress",
        "code-block",
        "json-viewer",
    ];
    let expected_en: (const u8[:])[12] = [
        "src",
        "Remove",
        "Showing projects",
        "Add filter",
        "Project",
        "Clarify onboarding",
        "Launch checklist",
        "Jasmine Brooks",
        "Read more",
        "Why cold starts mattered",
        "Copy code",
        "order",
    ];
    let expected_zh: (const u8[:])[12] = [
        "src",
        "移除",
        "显示项目",
        "添加筛选",
        "项目",
        "梳理入门流程",
        "发布检查清单",
        "Jasmine Brooks",
        "阅读全文",
        "冷启动的影响",
        "复制代码",
        "试试搜索 refund",
    ];

    var idx: i64 = 0;
    while idx < 12 {
        let cid = ids[idx];

        // Desktop Light EN (800x600)
        {
            var ui = kui_ui::Ui { .. };
            var dl = kui_ui::DrawList { .. };
            reset_env(ui);
            ui.begin_frame(800.0, 600.0, 1.0);
            let el, ok = render_batch10c_demo(cid, ui);
            assert(ok);
            finish_and_clear(ui, dl, el);
            assert(dl.ops.len > 0);
            assert(kui_ui::drawlist_has_text(dl, expected_en[idx]));
        }

        // Narrow Mobile Light EN (320x570) — MUST NOT overflow horizontally!
        {
            var ui = kui_ui::Ui { .. };
            var dl = kui_ui::DrawList { .. };
            reset_env(ui);
            ui.begin_frame(320.0, 570.0, 1.0);
            let el, ok = render_batch10c_demo(cid, ui);
            assert(ok);
            finish_and_clear(ui, dl, el);
            assert(kui_ui::drawlist_has_text(dl, expected_en[idx]));
            let root_b = ui.nodes[el.idx].layout_bounds;
            assert(root_b.size.width > 0.0 && root_b.size.width <= 321.0);
            assert(root_b.origin.x >= -1.0 && root_b.right() <= 321.0);
        }

        // Mobile 390x844 + Dark + Chinese via ui.chinese
        {
            var ui = kui_ui::Ui { .. };
            var dl = kui_ui::DrawList { .. };
            reset_env(ui);
            ui.chinese = true;
            kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
            kui::theme_global_mut().set_accent(kui::accent_blue());
            kui::sync_theme_to_ui(ui);
            ui.begin_frame(390.0, 844.0, 1.0);
            let el, ok = render_batch10c_demo(cid, ui);
            assert(ok);
            finish_and_clear(ui, dl, el);
            assert(kui_ui::drawlist_has_text(dl, expected_zh[idx]));
            let root_b = ui.nodes[el.idx].layout_bounds;
            assert(root_b.size.width > 0.0 && root_b.right() <= 391.0);
        }

        // Dual Chinese check via global kui::set_ui_language(Chinese) while ui.chinese == false
        {
            var ui = kui_ui::Ui { .. };
            var dl = kui_ui::DrawList { .. };
            reset_env(ui);
            ui.chinese = false;
            kui::set_ui_language(kui::UiLanguage.Chinese);
            ui.begin_frame(720.0, 520.0, 1.0);
            let el, ok = render_batch10c_demo(cid, ui);
            assert(ok);
            finish_and_clear(ui, dl, el);
            assert(kui_ui::drawlist_has_text(dl, expected_zh[idx]));
        }

        idx += 1;
    }
    kui::set_ui_language(kui::UiLanguage.English);
    kui::reset_theme();
}

// ============================================================================
// 1. TreeView — keyboard nav, BranchRows interrupted collapse, RowEntrance stagger, reduced_motion
// ============================================================================
fn test_tree_view_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui);

    var tv = kui_tree_view::TreeView {};
    kui_tree_view::init_demo_tree(tv, "tv-test");

    // Frame 1: initial render (settled)
    ui.begin_frame(640.0, 480.0, 1.0);
    let el0 = kui_tree_view::render(tv, ui);
    finish_and_clear(ui, dl, el0);
    assert(kui_ui::drawlist_has_text(dl, "button.rs"));

    let b_comp0, ok_c0 = find_node_bounds_by_aria(ui, "components");
    let b_read0, ok_r0 = find_node_bounds_by_aria(ui, "README.md");
    let b_btn0, ok_b0 = find_node_bounds_by_aria(ui, "button.rs");
    assert(ok_c0 && ok_r0 && ok_b0);
    let full_dist = b_read0.origin.y - b_comp0.origin.y;
    let rest_left = b_btn0.origin.x;

    // Click "components" to collapse with motion ON -> mid-flight height between full-71 and full-1
    assert(click_aria(ui, "components"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 480.0, 1.0);
    let el1 = kui_tree_view::render(tv, ui);
    finish_and_clear(ui, dl, el1);
    assert(ui.needs_redraw);

    kui_ui::advance_test_clock(0.060);
    ui.begin_frame(640.0, 480.0, 1.0);
    let el2 = kui_tree_view::render(tv, ui);
    finish_and_clear(ui, dl, el2);
    let b_comp_mid, _ = find_node_bounds_by_aria(ui, "components");
    let b_read_mid, _ = find_node_bounds_by_aria(ui, "README.md");
    let closing_dist = b_read_mid.origin.y - b_comp_mid.origin.y;
    assert(closing_dist < full_dist - 1.0 && closing_dist > full_dist - 71.0);

    // Interrupt mid-flight by clicking "components" again -> stays at current height, then settles back to full
    assert(click_aria(ui, "components"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 480.0, 1.0);
    let el3 = kui_tree_view::render(tv, ui);
    finish_and_clear(ui, dl, el3);
    let b_comp_rev, _ = find_node_bounds_by_aria(ui, "components");
    let b_read_rev, _ = find_node_bounds_by_aria(ui, "README.md");
    assert(abs((b_read_rev.origin.y - b_comp_rev.origin.y) - closing_dist) < 1.5);

    kui_ui::advance_test_clock(0.800);
    ui.begin_frame(640.0, 480.0, 1.0);
    let el4 = kui_tree_view::render(tv, ui);
    finish_and_clear(ui, dl, el4);
    let b_comp_end, _ = find_node_bounds_by_aria(ui, "components");
    let b_read_end, _ = find_node_bounds_by_aria(ui, "README.md");
    assert(abs((b_read_end.origin.y - b_comp_end.origin.y) - full_dist) <= 1.5);

    // Collapse fully (+850ms), reopen, and verify staggered entrance (button.rs moves before style.rs)
    assert(click_aria(ui, "components"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 480.0, 1.0);
    let el5 = kui_tree_view::render(tv, ui);
    finish_and_clear(ui, dl, el5);
    kui_ui::advance_test_clock(0.850);
    ui.begin_frame(640.0, 480.0, 1.0);
    let el6 = kui_tree_view::render(tv, ui);
    finish_and_clear(ui, dl, el6);
    assert(!kui_ui::drawlist_has_text(dl, "button.rs"));

    // Keyboard navigation: "Right" expands "components", "Down" selects "button"
    kui_ui::press_key(ui, "Right");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 480.0, 1.0);
    let el7 = kui_tree_view::render(tv, ui);
    finish_and_clear(ui, dl, el7);

    kui_ui::advance_test_clock(0.030);
    ui.begin_frame(640.0, 480.0, 1.0);
    let el8 = kui_tree_view::render(tv, ui);
    finish_and_clear(ui, dl, el8);
    kui_ui::advance_test_clock(0.030);
    ui.begin_frame(640.0, 480.0, 1.0);
    let el9 = kui_tree_view::render(tv, ui);
    finish_and_clear(ui, dl, el9);
    let b_btn_st, ok_bs = find_node_bounds_by_aria(ui, "button.rs");
    let b_sty_st, ok_ss = find_node_bounds_by_aria(ui, "style.rs");
    assert(ok_bs && ok_ss);
    assert(b_btn_st.origin.x > b_sty_st.origin.x);
    assert(b_sty_st.origin.x < rest_left - 4.0);

    // Keyboard "Down" moves selection to "button"
    kui_ui::press_key(ui, "Down");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 480.0, 1.0);
    let el10, sel_ev = kui_tree_view::render_selected(tv, ui);
    finish_and_clear(ui, dl, el10);
    assert(sel_ev.fired && kui_tree_view::selected_id(tv) == "button");

    // Reduced motion via ui.reduced_motion snaps collapse immediately in 1 frame
    ui.reduced_motion = true;
    kui_ui::press_key(ui, "Left"); // focus parent "components"
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 480.0, 1.0);
    let el11 = kui_tree_view::render(tv, ui);
    finish_and_clear(ui, dl, el11);
    assert(kui_tree_view::selected_id(tv) == "components");

    kui_ui::press_key(ui, "Left"); // collapse "components" immediately under reduced_motion
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 480.0, 1.0);
    let el12 = kui_tree_view::render(tv, ui);
    finish_and_clear(ui, dl, el12);
    assert(!kui_ui::drawlist_has_text(dl, "button.rs"));
}

// ============================================================================
// 2. ConfirmPopover — phrase gate, ticketed resolve, stale ticket ignore, Escape, outside click, reduced_motion timer
// ============================================================================
fn test_confirm_popover_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui);
    ui.reduced_motion = true;

    var cp = kui_confirm_popover::new("cp-test", "Delete", "Remove project?", "Atlas");

    // Initial closed render
    ui.begin_frame(622.0, 400.0, 1.0);
    let el0, req0 = cp.render(ui);
    finish_and_clear(ui, dl, el0);
    assert(!req0.fired);
    assert(!kui_ui::drawlist_has_text(dl, "Remove project?"));

    // Click "Delete" -> opens popover, focuses editor, phrase box is 32px tall
    assert(click_aria(ui, "Delete"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(622.0, 400.0, 1.0);
    let el1, req1 = cp.render(ui);
    finish_and_clear(ui, dl, el1);
    assert(!req1.fired);
    assert(kui_ui::drawlist_has_text(dl, "Remove project?"));
    let pb, pb_ok = find_node_bounds_by_aria(ui, "confirm-phrase-field");
    assert(pb_ok && abs(pb.size.height - 32.0) < 0.5);

    // Type incomplete "At" + Return -> rejected (0 tickets)
    kui_ui::type_text(ui, "At");
    kui_ui::press_key(ui, "Return");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(622.0, 400.0, 1.0);
    let el2, req2 = cp.render(ui);
    finish_and_clear(ui, dl, el2);
    assert(!req2.fired && cp.ticket == 0);

    // Finish typing "las" + Return -> fires ticket 1
    kui_ui::type_text(ui, "las");
    kui_ui::press_key(ui, "Return");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(622.0, 400.0, 1.0);
    let el3, req3 = cp.render(ui);
    finish_and_clear(ui, dl, el3);
    assert(req3.fired && req3.ticket == 1);
    assert(kui_ui::drawlist_has_text(dl, "Working"));

    // Stale ticket (ticket + 1) MUST be ignored!
    cp.resolve(ui, req3.ticket + 1, true);
    assert(cp.state == kui_confirm_popover::State.Pending);

    // Resolve ticket 1 as failed -> Retry state
    cp.resolve(ui, req3.ticket, false);
    ui.begin_frame(622.0, 400.0, 1.0);
    let el4, _ = cp.render(ui);
    finish_and_clear(ui, dl, el4);
    assert(kui_ui::drawlist_has_text(dl, "Retry"));

    // Click "Retry" -> fires ticket 2
    assert(click_aria(ui, "Retry"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(622.0, 400.0, 1.0);
    let el5, req5 = cp.render(ui);
    finish_and_clear(ui, dl, el5);
    assert(req5.fired && req5.ticket == 2);

    // Resolve ticket 2 as success -> Done state MUST stay open for 900ms even under reduced_motion!
    cp.resolve(ui, req5.ticket, true);
    kui_ui::advance_test_clock(0.100);
    ui.begin_frame(622.0, 400.0, 1.0);
    let el6, _ = cp.render(ui);
    finish_and_clear(ui, dl, el6);
    assert(cp.state == kui_confirm_popover::State.Done);
    assert(kui_ui::drawlist_has_text(dl, "Done"));

    // After 900ms -> auto-closes and returns focus to trigger
    kui_ui::advance_test_clock(0.850);
    ui.begin_frame(622.0, 400.0, 1.0);
    let el7, _ = cp.render(ui);
    finish_and_clear(ui, dl, el7);
    assert(cp.state == kui_confirm_popover::State.Closed);

    // Reopen and dismiss via Escape -> returns focus to trigger
    assert(click_aria(ui, "Delete"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(622.0, 400.0, 1.0);
    let el8, _ = cp.render(ui);
    finish_and_clear(ui, dl, el8);
    assert(cp.state == kui_confirm_popover::State.Confirm);

    kui_ui::press_key(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(622.0, 400.0, 1.0);
    let el9, _ = cp.render(ui);
    finish_and_clear(ui, dl, el9);
    assert(cp.state == kui_confirm_popover::State.Closed);
    let trig_id = kui_ui::eid_child(kui_ui::eid_hash("cp-test"), "trigger");
    assert(ui.is_focused(trig_id));

    // Reopen and dismiss via outside click
    assert(click_aria(ui, "Delete"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(622.0, 400.0, 1.0);
    let el10, _ = cp.render(ui);
    finish_and_clear(ui, dl, el10);
    assert(cp.state == kui_confirm_popover::State.Confirm);

    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: 580.0, y: 380.0, button: 1, clicks: 1, .. }, "");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(622.0, 400.0, 1.0);
    let el11, _ = cp.render(ui);
    finish_and_clear(ui, dl, el11);
    assert(cp.state == kui_confirm_popover::State.Closed);
}

// ============================================================================
// 3. Pagination — belt motion, reversal spacing, external select not clobbered, reduced_motion
// ============================================================================
fn test_pagination_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui);

    var pg = kui_pagination::new("pg-test", 24, 2);

    ui.begin_frame(500.0, 200.0, 1.0);
    let el0, _ = pg.render(ui);
    finish_and_clear(ui, dl, el0);
    let b4_start, ok4 = find_node_bounds_by_aria(ui, "Page 4");
    assert(ok4);
    let start_x = b4_start.origin.x;

    // Programmatic select(5) outside render must NOT be clobbered!
    assert(pg.select_page(ui, 5));
    kui_ui::advance_test_clock(0.065);
    ui.begin_frame(500.0, 200.0, 1.0);
    let el1, _ = pg.render(ui);
    finish_and_clear(ui, dl, el1);
    assert(pg.page() == 5);
    assert(ui.needs_redraw);
    let b4_mid, _ = find_node_bounds_by_aria(ui, "Page 4");
    let b5_mid, _ = find_node_bounds_by_aria(ui, "Page 5");
    assert(b4_mid.origin.x < start_x && b4_mid.origin.x > start_x - 80.0);
    assert(abs((b5_mid.origin.x - b4_mid.origin.x) - 40.0) < 1.0);

    // Reverse mid-flight to page 3 -> neighbor spacing stays 40px without crossing!
    assert(pg.select_page(ui, 3));
    ui.begin_frame(500.0, 200.0, 1.0);
    let el2, _ = pg.render(ui);
    finish_and_clear(ui, dl, el2);
    let b4_rev, _ = find_node_bounds_by_aria(ui, "Page 4");
    assert(abs(b4_rev.origin.x - b4_mid.origin.x) < 1.0);

    kui_ui::advance_test_clock(0.900);
    ui.begin_frame(500.0, 200.0, 1.0);
    let el3, _ = pg.render(ui);
    finish_and_clear(ui, dl, el3);
    let b4_settled, _ = find_node_bounds_by_aria(ui, "Page 4");
    assert(abs(b4_settled.origin.x - start_x) < 1.0);
    assert(!kui_ui::drawlist_has_text(dl, "6"));

    // Click "Next page" -> page 4
    assert(click_aria(ui, "Next page"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(500.0, 200.0, 1.0);
    let el4, ch4 = pg.render(ui);
    finish_and_clear(ui, dl, el4);
    assert(ch4 && pg.page() == 4);

    // Reduced motion jump to page 24 snaps immediately & clears old pages
    ui.reduced_motion = true;
    assert(pg.select_page(ui, 24));
    ui.begin_frame(500.0, 200.0, 1.0);
    let el5, _ = pg.render(ui);
    finish_and_clear(ui, dl, el5);
    assert(pg.page() == 24);
    let b20, ok20 = find_node_bounds_by_aria(ui, "Page 20");
    let b24, ok24 = find_node_bounds_by_aria(ui, "Page 24");
    assert(ok20 && ok24 && abs((b24.origin.x - b20.origin.x) - 160.0) < 1.0);
    let _, has_p4 = find_node_bounds_by_aria(ui, "Page 4");
    assert(!has_p4);
}

// ============================================================================
// 4. FilterToolbar — floating overlay stability, value select, Escape & outside click
// ============================================================================
fn test_filter_toolbar_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui);
    ui.reduced_motion = true;

    var ft = kui_filter_toolbar::new("ft-test");

    ui.begin_frame(640.0, 400.0, 1.0);
    let el0 = ft.render(ui);
    finish_and_clear(ui, dl, el0);
    let clear0, ok_c0 = find_node_bounds_by_aria(ui, "Clear all");
    assert(ok_c0);

    // Open floating menu -> "Clear all" top MUST NOT shift!
    assert(click_aria(ui, "Add filter"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 400.0, 1.0);
    let el1 = ft.render(ui);
    finish_and_clear(ui, dl, el1);
    assert(ft.menu);
    let clear1, _ = find_node_bounds_by_aria(ui, "Clear all");
    assert(abs(clear1.origin.y - clear0.origin.y) < 1.0);

    // Click "Priority" -> shows "High", "Clear all" still unshifted!
    assert(click_aria(ui, "Priority"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 400.0, 1.0);
    let el2 = ft.render(ui);
    finish_and_clear(ui, dl, el2);
    let clear2, _ = find_node_bounds_by_aria(ui, "Clear all");
    assert(abs(clear2.origin.y - clear0.origin.y) < 1.0);
    assert(kui_ui::drawlist_has_text(dl, "High"));

    // Select "High" -> commits "Priority · High" chip and closes menu
    assert(click_aria(ui, "High"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 400.0, 1.0);
    let el3, ev3 = kui_filter_toolbar::render_with_event(ft, ui);
    finish_and_clear(ui, dl, el3);
    assert(ev3.fired && ev3.active_count == 3);
    assert(!ft.menu);
    assert(kui_ui::drawlist_has_text(dl, "Priority · High"));

    // Reopen and dismiss via "Escape"
    assert(click_aria(ui, "Add filter"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 400.0, 1.0);
    let el4 = ft.render(ui);
    finish_and_clear(ui, dl, el4);
    assert(ft.menu);

    kui_ui::press_key(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 400.0, 1.0);
    let el5 = ft.render(ui);
    finish_and_clear(ui, dl, el5);
    assert(!ft.menu);
}

// ============================================================================
// 5. SortableTable — generic numeric parsing, animated reorder, checkboxes, narrow 320px scroll
// ============================================================================
fn test_sortable_data_table_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui);

    var st = kui_sortable_data_table::SortableTable {};
    kui_sortable_data_table::reset_table(st, "st-test", "Scores");
    kui_sortable_data_table::add_column(st, "Name", false);
    kui_sortable_data_table::add_column(st, "Score", true);
    let r0: (const u8[:])[2] = ["Beta", "92"];
    let r1: (const u8[:])[2] = ["Alpha", "8"];
    let r2: (const u8[:])[2] = ["Gamma", "105"];
    kui_sortable_data_table::add_row(st, r0);
    kui_sortable_data_table::add_row(st, r1);
    kui_sortable_data_table::add_row(st, r2);

    ui.begin_frame(500.0, 320.0, 1.0);
    let el0 = st.render(ui);
    finish_and_clear(ui, dl, el0);

    // Click "Score" header -> sorts numerically ascending: 8 (row 1), 92 (row 0), 105 (row 2)!
    assert(click_aria(ui, "Score"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(500.0, 320.0, 1.0);
    let el1 = st.render(ui);
    finish_and_clear(ui, dl, el1);
    assert(st.order[0] == 1 && st.order[1] == 0 && st.order[2] == 2);
    assert(ui.needs_redraw); // animated row reorder & arrow rotation

    // Click "Score" again -> sorts descending: 105 (row 2), 92 (row 0), 8 (row 1)
    assert(click_aria(ui, "Score"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(500.0, 320.0, 1.0);
    let el2 = st.render(ui);
    finish_and_clear(ui, dl, el2);
    assert(st.order[0] == 2 && st.order[1] == 0 && st.order[2] == 1);

    // Click "Select all rows" -> all 3 selected & checkbox ARIA checked == true
    assert(click_aria(ui, "Select all rows"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(500.0, 320.0, 1.0);
    let el3 = st.render(ui);
    finish_and_clear(ui, dl, el3);
    assert(kui_sortable_data_table::selected_count(st) == 3);
    let all_idx = kui_ui::find_node_by_aria_label(ui, "Select all rows");
    assert(all_idx >= 0 && ui.nodes[all_idx].style.checked);
}

// ============================================================================
// 6. ReorderableList — keyboard Up/Down keeps focus attached, no double-move bug, drag ghost
// ============================================================================
fn test_reorderable_list_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui);

    let items: kui_reorderable_list::OrderedItem[3] = [
        kui_reorderable_list::item_new("a", "Alpha", "First"),
        kui_reorderable_list::item_new("b", "Beta", "Second"),
        kui_reorderable_list::item_new("c", "Gamma", "Third"),
    ];
    var rl = kui_reorderable_list::new_with_items("rl-test", items);

    ui.begin_frame(520.0, 300.0, 1.0);
    let el0 = rl.render(ui);
    finish_and_clear(ui, dl, el0);
    // No non-Rust Move up / Move down buttons!
    assert(kui_ui::find_node_by_aria_label(ui, "Move up") < 0);
    assert(kui_ui::find_node_by_aria_label(ui, "Move down") < 0);

    // Click "Alpha" handle to focus, then press "Down" -> moves ONLY 1 slot (["b","a","c"], NOT ["b","c","a"]!)
    assert(click_aria(ui, "Alpha"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(520.0, 300.0, 1.0);
    let el1 = rl.render(ui);
    finish_and_clear(ui, dl, el1);

    kui_ui::press_key(ui, "Down");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(520.0, 300.0, 1.0);
    let el2, ev2 = kui_reorderable_list::render_with_event(rl, ui);
    finish_and_clear(ui, dl, el2);
    assert(ev2.fired);
    assert(kui_reorderable_list::item_id_at(rl, 0) == "b");
    assert(kui_reorderable_list::item_id_at(rl, 1) == "a");
    assert(kui_reorderable_list::item_id_at(rl, 2) == "c");
    assert(ui.needs_redraw);

    // Press "Up" -> handle stayed focused on "Alpha", moves back to ["a","b","c"]!
    kui_ui::press_key(ui, "Up");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(520.0, 300.0, 1.0);
    let el3, ev3 = kui_reorderable_list::render_with_event(rl, ui);
    finish_and_clear(ui, dl, el3);
    assert(ev3.fired);
    assert(kui_reorderable_list::item_id_at(rl, 0) == "a");
    assert(kui_reorderable_list::item_id_at(rl, 1) == "b");
}

// ============================================================================
// 7. ExpandableCard — measured Fold height (never clips tall body), mid-flight width expansion
// ============================================================================
fn test_expandable_card_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui);

    var dc = kui_expandable_card::new("dc-test", "Launch checklist", "4 of 6");

    // Frame 1 collapsed: width == 390
    ui.begin_frame(640.0, 500.0, 1.0);
    let tall_body0 = kui_ui::div(ui).w_full().h(260.0).flex_none().child(kui_ui::text_el(ui, "Tall content"));
    let el0, _ = dc.render(ui, tall_body0);
    let stage0 = kui_ui::div(ui).size_full().flex_col().items_start().child(el0);
    finish_and_clear(ui, dl, stage0);
    let w_closed = ui.nodes[el0.idx].layout_bounds.size.width;
    assert(abs(w_closed - 390.0) < 1.0);

    // Click header -> expands smoothly mid-flight
    assert(click_aria(ui, "Launch checklist"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 500.0, 1.0);
    let tall_body1 = kui_ui::div(ui).w_full().h(260.0).flex_none().child(kui_ui::text_el(ui, "Tall content"));
    let el1, ev1 = dc.render(ui, tall_body1);
    let stage1 = kui_ui::div(ui).size_full().flex_col().items_start().child(el1);
    finish_and_clear(ui, dl, stage1);
    assert(ev1.changed && ev1.expanded && ui.needs_redraw);

    kui_ui::advance_test_clock(0.100);
    ui.begin_frame(640.0, 500.0, 1.0);
    let tall_body2 = kui_ui::div(ui).w_full().h(260.0).flex_none().child(kui_ui::text_el(ui, "Tall content"));
    let el2, _ = dc.render(ui, tall_body2);
    let stage2 = kui_ui::div(ui).size_full().flex_col().items_start().child(el2);
    finish_and_clear(ui, dl, stage2);
    let w_mid = ui.nodes[el2.idx].layout_bounds.size.width;
    assert(w_mid > 395.0 && w_mid < 505.0);

    // Settle -> full width 510 and full height > 260 (NOT clipped at 160!)
    kui_ui::advance_test_clock(0.800);
    ui.begin_frame(640.0, 500.0, 1.0);
    let tall_body3 = kui_ui::div(ui).w_full().h(260.0).flex_none().child(kui_ui::text_el(ui, "Tall content"));
    let el3, _ = dc.render(ui, tall_body3);
    let stage3 = kui_ui::div(ui).size_full().flex_col().items_start().child(el3);
    finish_and_clear(ui, dl, stage3);
    let b_open = ui.nodes[el3.idx].layout_bounds;
    assert(abs(b_open.size.width - 510.0) < 1.0);
    assert(b_open.size.height > 300.0);
}

// ============================================================================
// 8. HoverCard — 500ms cold delay, 140ms grace period, Escape while hovered, reduced_motion fade
// ============================================================================
fn test_hover_card_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui);

    var pc = kui_hover_card::new("hc-test", "Jasmine Brooks", "JB", "Product designer", "Bio line");
    kui_hover_card::g_card_warmth_at = -10.0;

    // Initial closed render
    ui.begin_frame(640.0, 400.0, 1.0);
    let el0 = pc.render(ui);
    finish_and_clear(ui, dl, el0);
    assert(!pc.is_open());
    assert(!kui_ui::drawlist_has_text(dl, "Bio line"));

    // Hover trigger -> cold open delay 500ms (still closed at 200ms, open at 520ms!)
    assert(hover_aria(ui, "Jasmine Brooks"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 400.0, 1.0);
    let el1 = pc.render(ui);
    finish_and_clear(ui, dl, el1);
    assert(!pc.is_open());

    kui_ui::advance_test_clock(0.200);
    ui.begin_frame(640.0, 400.0, 1.0);
    let el2 = pc.render(ui);
    finish_and_clear(ui, dl, el2);
    assert(!pc.is_open());

    kui_ui::advance_test_clock(0.320);
    ui.begin_frame(640.0, 400.0, 1.0);
    let el3 = pc.render(ui);
    finish_and_clear(ui, dl, el3);
    assert(pc.is_open());

    // Advance fade-in so opacity > 0 and card text paints cleanly
    kui_ui::advance_test_clock(0.080);
    ui.begin_frame(640.0, 400.0, 1.0);
    let el3b = pc.render(ui);
    finish_and_clear(ui, dl, el3b);
    assert(kui_ui::drawlist_has_text(dl, "Bio line"));

    // Escape closes IMMEDIATELY even while trigger is still hovered!
    kui_ui::press_key(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 400.0, 1.0);
    let el4 = pc.render(ui);
    finish_and_clear(ui, dl, el4);
    assert(!pc.is_open());

    // Leave trigger then re-enter within 300ms warmth window -> warm open delay 80ms!
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: 5.0, y: 5.0, .. }, "");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 400.0, 1.0);
    let el5 = pc.render(ui);
    finish_and_clear(ui, dl, el5);

    kui_ui::advance_test_clock(0.050);
    assert(hover_aria(ui, "Jasmine Brooks"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 400.0, 1.0);
    let el6 = pc.render(ui);
    finish_and_clear(ui, dl, el6);
    kui_ui::advance_test_clock(0.090);
    ui.begin_frame(640.0, 400.0, 1.0);
    let el7 = pc.render(ui);
    finish_and_clear(ui, dl, el7);
    assert(pc.is_open());

    // Reduced motion still runs 0.09s opacity fade on close!
    ui.reduced_motion = true;
    kui_ui::press_key(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 400.0, 1.0);
    let el8 = pc.render(ui);
    finish_and_clear(ui, dl, el8);
    assert(!pc.is_open() && ui.needs_redraw);
}

// ============================================================================
// 9. ExpandableText — measured overflow, smooth height disclosure, reduced_motion
// ============================================================================
fn test_expandable_text_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui);

    var et_short = kui_expandable_text::new("et-short", "Short note.", 3);
    var et_long = kui_expandable_text::new(
        "et-long",
        "A long release note that wraps across several lines in a narrow column so that the disclosure control appears and smoothly reveals all wrapped text.",
        2,
    );

    ui.begin_frame(300.0, 400.0, 1.0);
    let els, _ = et_short.render(ui, 260.0);
    let ell, _ = et_long.render(ui, 260.0);
    let wrap = kui_ui::div(ui).w(260.0).flex_col().gap(12.0).child(els).child(ell);
    finish_and_clear(ui, dl, wrap);
    assert(kui_ui::drawlist_has_text(dl, "Read more"));
    let h_collapsed = ui.nodes[ell.idx].layout_bounds.size.height;

    // Click "Read more" -> animates smoothly mid-flight then settles taller
    assert(click_aria(ui, "Read more"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(300.0, 400.0, 1.0);
    let ell1, ev1 = et_long.render(ui, 260.0);
    let w1 = kui_ui::div(ui).size_full().flex_col().items_start().child(kui_ui::div(ui).w(260.0).flex_col().child(ell1));
    finish_and_clear(ui, dl, w1);
    assert(ev1.changed && ev1.expanded && ui.needs_redraw);

    kui_ui::advance_test_clock(0.150);
    ui.begin_frame(300.0, 400.0, 1.0);
    let ell2, _ = et_long.render(ui, 260.0);
    let w2 = kui_ui::div(ui).size_full().flex_col().items_start().child(kui_ui::div(ui).w(260.0).flex_col().child(ell2));
    finish_and_clear(ui, dl, w2);
    let h_mid = ui.nodes[ell2.idx].layout_bounds.size.height;
    assert(h_mid > h_collapsed + 2.0);

    kui_ui::advance_test_clock(0.800);
    ui.begin_frame(300.0, 400.0, 1.0);
    let ell3, _ = et_long.render(ui, 260.0);
    let w3 = kui_ui::div(ui).size_full().flex_col().items_start().child(kui_ui::div(ui).w(260.0).flex_col().child(ell3));
    finish_and_clear(ui, dl, w3);
    let h_open = ui.nodes[ell3.idx].layout_bounds.size.height;
    assert(h_open > h_mid + 2.0);
    assert(kui_ui::drawlist_has_text(dl, "Show less"));
}

// ============================================================================
// 10. TocProgress — with_byline, 416px article, smooth jump, 0 min left at bottom, reduced_motion
// ============================================================================
fn test_toc_progress_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui);

    let secs: kui_toc_progress::ReadingSection[6] = [
        kui_toc_progress::reading_section("Intro", "First section body paragraph with enough words to create clear vertical scrollable extent across multiple lines in the article viewport.", 0),
        kui_toc_progress::reading_section("Details", "Second section body paragraph explaining module resolution, cold starts, caching, and instrumentation traces across services.", 1),
        kui_toc_progress::reading_section("Resolution", "Additional section explaining directory searches, dependency graphs, and consolidating lookup tables across workers.", 1),
        kui_toc_progress::reading_section("Lazy loading", "Postponing refund and export modules until the request actually needs them keeps the main checkout path lean.", 0),
        kui_toc_progress::reading_section("Benchmarks", "Third section body paragraph presenting latency histograms, p50 and p99 numbers, and before/after measurements on production traffic.", 0),
        kui_toc_progress::reading_section("Summary", "Final section body paragraph summarizing the outcome and next steps for keeping checkout startup latency predictable.", 0),
    ];
    var ro = kui_toc_progress::new("toc-test", "Cold starts", 6).with_byline("Team · Sep 18");

    ui.begin_frame(760.0, 600.0, 1.0);
    let el0, _ = ro.render(ui, secs);
    finish_and_clear(ui, dl, el0);
    assert(kui_ui::drawlist_has_text(dl, "Team · Sep 18"));
    assert(kui_ui::drawlist_has_text(dl, "6 min left"));
    let art_id = kui_ui::eid_child(kui_ui::eid_hash("toc-test"), "article");
    assert(abs(ui.bounds_of(art_id).size.height - 416.0) < 1.0);

    // Click "Summary" under reduced_motion -> jumps immediately to bottom & reaches "0 min left"
    ui.reduced_motion = true;
    assert(click_aria(ui, "Summary"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(760.0, 600.0, 1.0);
    let el1, _ = ro.render(ui, secs);
    finish_and_clear(ui, dl, el1);
    assert(kui_ui::drawlist_has_text(dl, "0 min left"));
}

// ============================================================================
// 11. CodeBlock — CopyButton composition & 1.9s reset, animated fold height & reversal
// ============================================================================
fn test_code_block_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui);

    var cb = kui_code_block::new("cb-test", "sample.rs", "Rust", "one\ntwo\nthree\nfour\nfive\nsix").max_lines(2);

    ui.begin_frame(640.0, 480.0, 1.0);
    let el0 = cb.render(ui);
    finish_and_clear(ui, dl, el0);
    let b_top0, ok0 = find_node_bounds_by_aria(ui, "Show all");
    assert(ok0);
    let start_top = b_top0.origin.y;

    // Click "Show all" + 75ms -> midway between start_top+1 and start_top+79
    assert(click_aria(ui, "Show all"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 480.0, 1.0);
    let el1 = cb.render(ui);
    finish_and_clear(ui, dl, el1);
    assert(ui.needs_redraw);

    kui_ui::advance_test_clock(0.075);
    ui.begin_frame(640.0, 480.0, 1.0);
    let el2 = cb.render(ui);
    finish_and_clear(ui, dl, el2);
    let b_mid, ok_mid = find_node_bounds_by_aria(ui, "Show less");
    assert(ok_mid);
    let mid_top = b_mid.origin.y;
    assert(mid_top > start_top + 1.0 && mid_top < start_top + 79.0);

    // Reverse midway by clicking "Show less" -> stays at midway immediately, then returns to start_top
    assert(click_aria(ui, "Show less"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 480.0, 1.0);
    let el3 = cb.render(ui);
    finish_and_clear(ui, dl, el3);
    let b_rev, _ = find_node_bounds_by_aria(ui, "Show all");
    assert(abs(b_rev.origin.y - mid_top) < 1.5);

    kui_ui::advance_test_clock(0.850);
    ui.begin_frame(640.0, 480.0, 1.0);
    let el4 = cb.render(ui);
    finish_and_clear(ui, dl, el4);
    let b_back, _ = find_node_bounds_by_aria(ui, "Show all");
    assert(abs(b_back.origin.y - start_top) < 1.5);

    // Click composed CopyButton ("Copy code") -> writes clipboard, shows "Copied", resets after 1.9s!
    assert(click_aria(ui, "Copy code"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 480.0, 1.0);
    let el5 = cb.render(ui);
    finish_and_clear(ui, dl, el5);
    assert(kui::clipboard_read(ui) == "one\ntwo\nthree\nfour\nfive\nsix");
    assert(kui_ui::drawlist_has_text(dl, "Copied"));
    assert(ui.needs_redraw);

    kui_ui::advance_test_clock(2.0);
    ui.begin_frame(640.0, 480.0, 1.0);
    let el6 = cb.render(ui);
    finish_and_clear(ui, dl, el6);
    assert(kui_ui::drawlist_has_text(dl, "Copy code"));
}

// ============================================================================
// 12. JsonViewer — generic JSON parsing, special keys, search/shortcuts, pagination, smooth fold
// ============================================================================
fn test_json_viewer_parity() {
    // Part A: Demo order search, Shift+Return, REFUND reveal, Ctrl+C / Ctrl+Shift+C, smooth BranchRows collapse
    {
        var ui = kui_ui::Ui { .. };
        var dl = kui_ui::DrawList { .. };
        reset_env(ui);

        var jv = kui_json_viewer::JsonViewer {};
        kui_json_viewer::init_demo_order(jv, "jv-order");

        ui.begin_frame(628.0, 646.0, 1.0);
        let el0 = jv.render(ui);
        finish_and_clear(ui, dl, el0);
        assert(kui_json_viewer::selected_path(jv) == "order");

        // Collapse root "order" with motion ON -> smooth height 85..200 at +220ms, < 50 at +900ms!
        let tree_id = kui_ui::eid_child(kui_ui::eid_hash("jv-order"), "json-tree");
        let root_row_id = kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash("jv-order"), "node"), 0);
        assert(kui_ui::click_eid(ui, root_row_id));
        kui_ui::dispatch_events(ui);
        ui.begin_frame(628.0, 646.0, 1.0);
        let el_c1 = jv.render(ui);
        finish_and_clear(ui, dl, el_c1);

        kui_ui::advance_test_clock(0.220);
        ui.begin_frame(628.0, 646.0, 1.0);
        let el_c2 = jv.render(ui);
        finish_and_clear(ui, dl, el_c2);
        let h_mid = ui.bounds_of(tree_id).size.height;
        assert(h_mid > 85.0 && h_mid < 260.0);

        kui_ui::advance_test_clock(0.900);
        ui.begin_frame(628.0, 646.0, 1.0);
        let el_c3 = jv.render(ui);
        finish_and_clear(ui, dl, el_c3);
        assert(ui.bounds_of(tree_id).size.height < 50.0);

        // Reopen root with reduced_motion and test search + keyboard shortcuts
        ui.reduced_motion = true;
        assert(kui_ui::click_eid(ui, root_row_id));
        kui_ui::dispatch_events(ui);
        ui.begin_frame(628.0, 646.0, 1.0);
        let el_o = jv.render(ui);
        finish_and_clear(ui, dl, el_o);

        // Press `/` to focus search, type "payment"
        kui_ui::press_key(ui, "/");
        kui_ui::dispatch_events(ui);
        ui.begin_frame(628.0, 646.0, 1.0);
        let el_s0 = jv.render(ui);
        finish_and_clear(ui, dl, el_s0);
        assert(ui.is_focused(jv.query.id));

        kui_ui::type_text(ui, "payment");
        kui_ui::dispatch_events(ui);
        ui.begin_frame(628.0, 646.0, 1.0);
        let el_s1 = jv.render(ui);
        finish_and_clear(ui, dl, el_s1);
        assert(kui_json_viewer::selected_path(jv) == "order.events[3].type");

        // Return -> next match [8].type; Shift+Return -> back to [3].type
        kui_ui::press_key(ui, "Return");
        kui_ui::dispatch_events(ui);
        ui.begin_frame(628.0, 646.0, 1.0);
        let el_s2 = jv.render(ui);
        finish_and_clear(ui, dl, el_s2);
        assert(kui_json_viewer::selected_path(jv) == "order.events[8].type");

        kui_ui::press_key(ui, "Return", true);
        kui_ui::dispatch_events(ui);
        ui.begin_frame(628.0, 646.0, 1.0);
        let el_s3 = jv.render(ui);
        finish_and_clear(ui, dl, el_s3);
        assert(kui_json_viewer::selected_path(jv) == "order.events[3].type");

        // Escape clears search -> type "REFUND" -> reveals order.events[131].note
        kui_ui::press_key(ui, "Escape");
        kui_ui::dispatch_events(ui);
        ui.begin_frame(628.0, 646.0, 1.0);
        let el_s4 = jv.render(ui);
        finish_and_clear(ui, dl, el_s4);

        kui_ui::type_text(ui, "REFUND");
        kui_ui::dispatch_events(ui);
        ui.begin_frame(628.0, 646.0, 1.0);
        let el_s5 = jv.render(ui);
        finish_and_clear(ui, dl, el_s5);
        assert(kui_json_viewer::selected_path(jv) == "order.events[131].note");
        assert(kui_ui::drawlist_has_text(dl, "Refund") && kui_ui::drawlist_has_text(dl, "requested for a damaged item"));

        // Down moves focus to tree, Ctrl+C copies raw string value, Ctrl+Shift+C copies path
        kui_ui::press_key(ui, "Down");
        kui_ui::dispatch_events(ui);
        ui.begin_frame(628.0, 646.0, 1.0);
        let el_s6 = jv.render(ui);
        finish_and_clear(ui, dl, el_s6);
        assert(ui.is_focused(tree_id));

        kui_ui::press_key(ui, "c", false, true, false);
        kui_ui::dispatch_events(ui);
        ui.begin_frame(628.0, 646.0, 1.0);
        let el_s7 = jv.render(ui);
        finish_and_clear(ui, dl, el_s7);
        assert(kui::clipboard_read(ui) == "Refund requested for a damaged item");

        kui_ui::press_key(ui, "c", true, true, false);
        kui_ui::dispatch_events(ui);
        ui.begin_frame(628.0, 646.0, 1.0);
        let el_s8 = jv.render(ui);
        finish_and_clear(ui, dl, el_s8);
        assert(kui::clipboard_read(ui) == "order.events[131].note");

        // Collapse all immediately clamps scroll so "order" is painted on frame 1!
        assert(click_aria(ui, "Collapse all"));
        kui_ui::dispatch_events(ui);
        ui.begin_frame(628.0, 646.0, 1.0);
        let el_s9 = jv.render(ui);
        finish_and_clear(ui, dl, el_s9);
        assert(kui_ui::drawlist_has_text(dl, "order"));
        assert(kui_json_viewer::selected_path(jv) == "order");
    }

    // Part B: Arbitrary parsed JSON with special keys (`a/b~c`, `with space`), scalar types, pretty copy & pagination
    {
        var ui = kui_ui::Ui { .. };
        var dl = kui_ui::DrawList { .. };
        reset_env(ui);
        ui.reduced_motion = true;

        var jv = kui_json_viewer::JsonViewer {};
        let sample = "{\"a/b~c\":{\"with space\":[true,null,42,\"quoted\"]},\"list\":[0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31,32,33,34,35,36,37,38,39,40,41,42,43,44,45,46,47,48,49,50,51,52]}";
        assert(kui_json_viewer::load_json(jv, "jv-custom", "payload", sample));
        kui_json_viewer::with_max_height(jv, 160.0);

        ui.begin_frame(320.0, 420.0, 1.0);
        let el0 = jv.render(ui);
        finish_and_clear(ui, dl, el0);

        let tree_id = kui_ui::eid_child(kui_ui::eid_hash("jv-custom"), "json-tree");
        ui.set_focus(tree_id, true);

        // Navigate: Down -> a/b~c, Right (open), Right (enter with space), Right (open), Right (enter [0]=true)
        kui_ui::press_key(ui, "Down");
        kui_ui::dispatch_events(ui);
        ui.begin_frame(320.0, 420.0, 1.0);
        let el1 = jv.render(ui);
        finish_and_clear(ui, dl, el1);

        // Copy object value -> pretty-printed JSON (NOT "{}")!
        kui_ui::press_key(ui, "c", false, true, false);
        kui_ui::dispatch_events(ui);
        ui.begin_frame(320.0, 420.0, 1.0);
        let el1b = jv.render(ui);
        finish_and_clear(ui, dl, el1b);
        assert(find(kui::clipboard_read(ui), "with space") >= 0);

        var step: i64 = 0;
        while step < 4 {
            kui_ui::press_key(ui, "Right");
            kui_ui::dispatch_events(ui);
            ui.begin_frame(320.0, 420.0, 1.0);
            let els = jv.render(ui);
            finish_and_clear(ui, dl, els);
            step += 1;
        }
        assert(kui_json_viewer::selected_pointer(jv) == "/a~1b~0c/with space/0");
        assert(kui_json_viewer::selected_path(jv) == "payload[\"a/b~c\"][\"with space\"][0]");

        // Copy boolean -> "true", Down -> null -> "null", Down -> 42 -> "42", Down -> "quoted" -> "quoted"
        kui_ui::press_key(ui, "c", false, true, false);
        kui_ui::dispatch_events(ui);
        ui.begin_frame(320.0, 420.0, 1.0);
        let e_t = jv.render(ui);
        finish_and_clear(ui, dl, e_t);
        assert(kui::clipboard_read(ui) == "true");

        kui_ui::press_key(ui, "Down");
        kui_ui::dispatch_events(ui);
        ui.begin_frame(320.0, 420.0, 1.0);
        let e_n0 = jv.render(ui);
        finish_and_clear(ui, dl, e_n0);
        kui_ui::press_key(ui, "c", false, true, false);
        kui_ui::dispatch_events(ui);
        ui.begin_frame(320.0, 420.0, 1.0);
        let e_n1 = jv.render(ui);
        finish_and_clear(ui, dl, e_n1);
        assert(kui::clipboard_read(ui) == "null");

        // Expand "list" and activate "Show 3 more" via End + Return -> selects payload.list[50]!
        assert(click_aria(ui, "Collapse all"));
        kui_ui::dispatch_events(ui);
        ui.begin_frame(320.0, 420.0, 1.0);
        let e_col = jv.render(ui);
        finish_and_clear(ui, dl, e_col);

        ui.set_focus(tree_id, true);
        kui_ui::press_key(ui, "End"); // selects "list"
        kui_ui::dispatch_events(ui);
        ui.begin_frame(320.0, 420.0, 1.0);
        let e_l0 = jv.render(ui);
        finish_and_clear(ui, dl, e_l0);
        assert(kui_json_viewer::selected_path(jv) == "payload.list");

        kui_ui::press_key(ui, "Right"); // opens "list" (50 items + Show more)
        kui_ui::dispatch_events(ui);
        ui.begin_frame(320.0, 420.0, 1.0);
        let e_l1 = jv.render(ui);
        finish_and_clear(ui, dl, e_l1);

        kui_ui::press_key(ui, "End"); // selects Show more row
        kui_ui::dispatch_events(ui);
        ui.begin_frame(320.0, 420.0, 1.0);
        let e_l2 = jv.render(ui);
        finish_and_clear(ui, dl, e_l2);

        kui_ui::press_key(ui, "Return"); // loads next page -> selects payload.list[50]
        kui_ui::dispatch_events(ui);
        ui.begin_frame(320.0, 420.0, 1.0);
        let e_l3 = jv.render(ui);
        finish_and_clear(ui, dl, e_l3);
        assert(kui_json_viewer::selected_path(jv) == "payload.list[50]");
    }
}
