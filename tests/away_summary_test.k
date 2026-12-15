// Comprehensive parity tests for KUI `away-summary` (AwaySummary):
//   1. Direct port of Rust `away_summary_sorts_by_priority_resolves_in_place_and_folds`
//   2. Full Rust public API, builders, priority sorting, `time_style` (Duration & Clock, no invented toggle), & `drain_events`
//   3. Real interactive multi-message `Editor` typing, `Return` & Send-button submission, slide/fade entrances, & Escape blur
//   4. Arbitrary custom items (ZERO hardcoded indices), custom `action` override, `""` hidden action, & guarded `extra_n` (`<= limit` vs `> limit`)
//   5. `with_thread_chrome(false)` vs `true` isolation
//   6. Desktop (`1280x760`) & narrow mobile (`390x760`) responsive layout, card shadows, ghost buttons, `h(48)` rows, & zero overflow
//   7. Animations (`request_animation_frame`, `pro_fold`, `pro_rolling_value`, `pro_check_draw`), `reduced_motion`, & `pro_timed_toast` expiry + `item.title`
//   8. Keyboard navigation (`Escape`, `Return`, `Space`) & ARIA roles/labels
//   9. Loading skeleton, empty state (`ProIcon.Clock`), Dark theme, EN/ZH localization (`ui.chinese` & `UiLanguage.Chinese`), & `demo()` isolation.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.away_summary;

fn away_frame(
    aw: kui_away_summary::AwaySummary&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = aw.render(ui);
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
    let el = kui_away_summary::demo(ui);
    let root = kui_ui::div(ui).size_full().child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn click_at(ui: kui_ui::Ui&, x: f32, y: f32) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x, y: y, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: x, y: y, button: 1, clicks: 1, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: x, y: y, button: 1, clicks: 1, .. }, "");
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

fn click_eid(ui: kui_ui::Ui&, target: u64) {
    let b = ui.bounds_of(target);
    assert(b.size.width > 0.0 && b.size.height > 0.0);
    click_at(ui, b.origin.x + b.size.width * 0.5, b.origin.y + b.size.height * 0.5);
}

fn type_ascii(ui: kui_ui::Ui&, text: const u8[:]) {
    var idx: i64 = 0;
    while idx < text.len {
        ui.push_event_key(
            kui_ui::UiEvent { kind: kui_ui::UiEventKind.TextInput, codepoint: text[idx], .. },
            "",
        );
        idx += 1;
    }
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

// 1. Direct port of Rust `away_summary_sorts_by_priority_resolves_in_place_and_folds`
fn test_rust_unit_away_summary_sorts_by_priority_resolves_in_place_and_folds() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);
    kui::set_ui_language(kui::UiLanguage.English);

    var s = kui_away_summary::new("test-away-summary")
        .with_time_style(kui_away_summary::AwayTimeStyle.Duration)
        .with_since_duration("1h 20m");

    let n0, f0, d0 = s.counts();
    assert(n0 == 1 && f0 == 1 && d0 == 6);
    assert(!s.is_collapsed());

    s.trigger_action("weekly-report");
    let n1, f1, d1 = s.counts();
    assert(n1 == 0 && f1 == 1 && d1 == 7);
    assert(s.items()[0].id == "weekly-report");
    assert(s.items()[0].kind == kui_away_summary::AwayItemKind.Done);

    s.trigger_action("billing-sync");
    let n2, f2, d2 = s.counts();
    assert(n2 == 0 && f2 == 0 && d2 == 8);
    assert(s.items()[1].id == "billing-sync");
    assert(s.items()[1].kind == kui_away_summary::AwayItemKind.Done);

    s.set_collapsed(true, true);
    assert(s.is_collapsed());
    s.set_collapsed(false, false);
    assert(!s.is_collapsed());

    // Verify drained events match exact Rust sequence:
    // ActionTriggered(weekly-report, NeedsYou), ActionTriggered(billing-sync, Failed),
    // Dismissed, CollapsedChanged(true), CollapsedChanged(false)
    let evs = s.drain_events();
    assert(evs.len == 5);
    let ok0 = match evs[0] {
        ActionTriggered a => a.id == "weekly-report" && a.kind == kui_away_summary::AwayItemKind.NeedsYou,
        _ => false,
    };
    let ok1 = match evs[1] {
        ActionTriggered a => a.id == "billing-sync" && a.kind == kui_away_summary::AwayItemKind.Failed,
        _ => false,
    };
    let ok2 = match evs[2] { Dismissed => true, _ => false };
    let ok3 = match evs[3] { CollapsedChanged c => c.collapsed, _ => false };
    let ok4 = match evs[4] { CollapsedChanged c => !c.collapsed, _ => false };
    assert(ok0 && ok1 && ok2 && ok3 && ok4);
    assert(s.events().len == 0);

    let custom = kui_away_summary::item_new("task-1", "Sync docs", kui_away_summary::AwayItemKind.Done)
        .with_detail("Done");
    assert(custom.kind == kui_away_summary::AwayItemKind.Done);
    assert(custom.has_detail && custom.detail == "Done");

    // Verify stable priority sorting (`NeedsYou` -> `Failed` -> `Done`)
    var unsorted: kui_away_summary::AwayItem[..6] = [];
    unsorted.push(kui_away_summary::item_new("d1", "Done first", kui_away_summary::AwayItemKind.Done));
    unsorted.push(kui_away_summary::item_new("f1", "Fail first", kui_away_summary::AwayItemKind.Failed));
    unsorted.push(kui_away_summary::item_new("n1", "Need first", kui_away_summary::AwayItemKind.NeedsYou));
    unsorted.push(kui_away_summary::item_new("d2", "Done second", kui_away_summary::AwayItemKind.Done));
    unsorted.push(kui_away_summary::item_new("n2", "Need second", kui_away_summary::AwayItemKind.NeedsYou));
    unsorted.push(kui_away_summary::item_new("f2", "Fail second", kui_away_summary::AwayItemKind.Failed));
    let sorted = kui_away_summary::sort_items_by_priority(unsorted);
    assert(sorted.len == 6);
    assert(sorted[0].id == "n1");
    assert(sorted[1].id == "n2");
    assert(sorted[2].id == "f1");
    assert(sorted[3].id == "f2");
    assert(sorted[4].id == "d1");
    assert(sorted[5].id == "d2");
}

// 2. Real multi-message `Editor` typing, Return & Send-button submission, entrances, & Escape blur
fn test_real_editor_multi_message_typing_and_submission() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 10.0);
    defer kui_ui::set_test_clock(false);

    var aw = kui_away_summary::new("composer-away");
    away_frame(aw, ui, dl, 1280.0, 760.0);
    let base = kui_away_summary::root_eid("composer-away");

    assert(kui_ui::drawlist_has_text(dl, "Reply to the agent…"));
    assert(aw.replies().len == 0);

    // Click empty Send button -> does NOT append any fake/hardcoded reply!
    click_eid(ui, kui_away_summary::thread_send_btn_eid(base));
    away_frame(aw, ui, dl, 1280.0, 760.0);
    assert(aw.replies().len == 0);
    assert(!kui_ui::drawlist_has_text(dl, "production canary"));

    // Focus composer Editor by clicking input slot
    click_eid(ui, kui_away_summary::reply_editor_hit_eid(base));
    away_frame(aw, ui, dl, 1280.0, 760.0);
    assert(ui.is_focused(kui_away_summary::reply_editor_eid(base)));
    assert(aw.editor_focused);

    // Type arbitrary first message and submit via Return
    type_ascii(ui, "Ship staging once billing passes");
    away_frame(aw, ui, dl, 1280.0, 760.0);
    assert(kui::text_value(aw.reply_editor) == "Ship staging once billing passes");
    assert(kui_ui::drawlist_has_text(dl, "Ship staging once billing passes"));

    press_key(ui, "Return");
    away_frame(aw, ui, dl, 1280.0, 760.0);
    assert(kui::text_value(aw.reply_editor) == "");
    assert(aw.replies().len == 1);
    assert(aw.replies()[0].message == "Ship staging once billing passes");
    assert(kui_ui::drawlist_has_text(dl, "Ship staging once billing passes"));
    // Reply entrance animation should be active right after push
    let r0_node = find_node_by_eid(ui, kui_away_summary::reply_bubble_eid(base, 0));
    assert(r0_node >= 0);
    assert(ui.nodes[r0_node].style.opacity < 0.99);
    assert(ui.needs_redraw);

    // Advance clock past 0.24s entrance -> reply settles to full opacity & top = 0
    kui_ui::advance_test_clock(0.35);
    away_frame(aw, ui, dl, 1280.0, 760.0);
    let r0_settled = find_node_by_eid(ui, kui_away_summary::reply_bubble_eid(base, 0));
    assert(r0_settled >= 0);
    assert(abs(ui.nodes[r0_settled].style.opacity - 1.0) < 0.01);
    assert(abs(ui.nodes[r0_settled].style.inset_top) < 0.1);

    // Type arbitrary second message and submit via Send button
    type_ascii(ui, "Also notify finance in Slack");
    away_frame(aw, ui, dl, 1280.0, 760.0);
    assert(kui::text_value(aw.reply_editor) == "Also notify finance in Slack");

    click_eid(ui, kui_away_summary::thread_send_btn_eid(base));
    away_frame(aw, ui, dl, 1280.0, 760.0);
    assert(kui::text_value(aw.reply_editor) == "");
    assert(aw.replies().len == 2);
    assert(aw.replies()[0].message == "Ship staging once billing passes");
    assert(aw.replies()[1].message == "Also notify finance in Slack");
    assert(kui_ui::drawlist_has_text(dl, "Ship staging once billing passes"));
    assert(kui_ui::drawlist_has_text(dl, "Also notify finance in Slack"));

    // Verify ThreadReplySent events for both messages
    let evs = aw.drain_events();
    assert(evs.len == 2);
    let ok_r0 = match evs[0] { ThreadReplySent m => m.message == "Ship staging once billing passes", _ => false };
    let ok_r1 = match evs[1] { ThreadReplySent m => m.message == "Also notify finance in Slack", _ => false };
    assert(ok_r0 && ok_r1);

    // Whitespace-only input must NOT append a third reply
    click_eid(ui, kui_away_summary::reply_editor_hit_eid(base));
    away_frame(aw, ui, dl, 1280.0, 760.0);
    type_ascii(ui, "   ");
    away_frame(aw, ui, dl, 1280.0, 760.0);
    press_key(ui, "Return");
    away_frame(aw, ui, dl, 1280.0, 760.0);
    assert(aw.replies().len == 2);

    // Escape while editor is focused blurs editor WITHOUT folding the card!
    assert(ui.is_focused(kui_away_summary::reply_editor_eid(base)));
    press_key(ui, "Escape");
    away_frame(aw, ui, dl, 1280.0, 760.0);
    assert(!aw.is_collapsed());
    assert(!aw.editor_focused);
}

// 3. Arbitrary custom items (NO hardcoded indices!), custom action override, hidden `""` action, guarded `extra_n`
fn test_custom_items_arbitrary_ids_actions_and_guarded_overflow() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 50.0);
    defer kui_ui::set_test_clock(false);

    // Case A: 4 custom items with limit = 5 (items.len <= limit -> NO "Show 0 more" / "Show -1 more"!)
    var custom_items: kui_away_summary::AwayItem[..4] = [];
    custom_items.push(
        kui_away_summary::item_new("quiet-note", "Silent background check", kui_away_summary::AwayItemKind.Done)
            .with_detail("Completed silently")
            .with_action(""),
    );
    custom_items.push(
        kui_away_summary::item_new("db-backup", "Database snapshot", kui_away_summary::AwayItemKind.Failed)
            .with_detail("S3 timeout on region us-east-1")
            .with_action("Re-run"),
    );
    custom_items.push(
        kui_away_summary::item_new("prod-deploy", "Production deploy", kui_away_summary::AwayItemKind.NeedsYou)
            .with_detail("Approve canary rollout?")
            .with_action("Decide"),
    );
    custom_items.push(
        kui_away_summary::item_new("second-gate", "Budget signoff", kui_away_summary::AwayItemKind.NeedsYou)
            .with_detail("Increase cap by $200?"),
    );

    var aw = kui_away_summary::new("custom-away")
        .with_items(custom_items)
        .with_limit(5)
        .with_time_style(kui_away_summary::AwayTimeStyle.Clock)
        .with_since_clock("10:15");

    away_frame(aw, ui, dl, 1280.0, 760.0);
    let base = kui_away_summary::root_eid("custom-away");

    // Priority sorted order: prod-deploy (NeedsYou), second-gate (NeedsYou), db-backup (Failed), quiet-note (Done)
    assert(aw.items()[0].id == "prod-deploy");
    assert(aw.items()[1].id == "second-gate");
    assert(aw.items()[2].id == "db-backup");
    assert(aw.items()[3].id == "quiet-note");

    // Clock time style honored ("since 10:15")
    assert(kui_ui::drawlist_has_text(dl, "since 10:15"));
    assert(!kui_ui::drawlist_has_text(dl, "2h 14m"));

    // Guarded overflow: items.len (4) <= limit (5) -> NO Show more button at all!
    assert(find_node_by_eid(ui, kui_away_summary::show_more_btn_eid(base)) < 0);
    assert(!kui_ui::drawlist_has_text(dl, "Show 0 more"));
    assert(!kui_ui::drawlist_has_text(dl, "Show -1 more"));

    // Custom action overrides honored: "Decide", "Re-run", default "Approve", and hidden "" on quiet-note!
    assert(kui_ui::drawlist_has_text(dl, "Decide"));
    assert(kui_ui::drawlist_has_text(dl, "Re-run"));
    assert(kui_ui::drawlist_has_text(dl, "Approve"));
    assert(find_node_by_eid(ui, kui_away_summary::act_btn_eid(base, "prod-deploy")) >= 0);
    assert(find_node_by_eid(ui, kui_away_summary::act_btn_eid(base, "db-backup")) >= 0);
    assert(find_node_by_eid(ui, kui_away_summary::act_btn_eid(base, "quiet-note")) < 0);

    // Click action on `second-gate` (index 1, NeedsYou — NOT index 0!) -> resolves ONLY `second-gate` in place!
    click_eid(ui, kui_away_summary::act_btn_eid(base, "second-gate"));
    away_frame(aw, ui, dl, 1280.0, 760.0);
    assert(aw.items()[0].kind == kui_away_summary::AwayItemKind.NeedsYou);
    assert(aw.items()[1].kind == kui_away_summary::AwayItemKind.Done);
    assert(aw.items()[2].kind == kui_away_summary::AwayItemKind.Failed);
    let n1, f1, d1 = aw.counts();
    assert(n1 == 1 && f1 == 1 && d1 == 2);

    // Click action on `db-backup` (index 2, Failed — NOT index 1!) -> resolves in place, custom "Re-run" resets to default "View"!
    click_eid(ui, kui_away_summary::act_btn_eid(base, "db-backup"));
    away_frame(aw, ui, dl, 1280.0, 760.0);
    assert(aw.items()[2].kind == kui_away_summary::AwayItemKind.Done);
    assert(!aw.items()[2].has_action);
    // `pro_swap_label` starts its 180ms crossfade on the click frame (requests RAF)
    assert(ui.needs_redraw);
    kui_ui::advance_test_clock(0.22);
    away_frame(aw, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "View"));
    let n2, f2, d2 = aw.counts();
    assert(n2 == 1 && f2 == 0 && d2 == 3);

    // Click action on `db-backup` again (now Done) -> View toast includes item.title ("Opened: Database snapshot")!
    click_eid(ui, kui_away_summary::act_btn_eid(base, "db-backup"));
    away_frame(aw, ui, dl, 1280.0, 760.0);
    assert(aw.has_toast && aw.toast_msg == "Opened: Database snapshot");
    kui_ui::advance_test_clock(0.12);
    away_frame(aw, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Opened: Database snapshot"));

    // Case B: items.len == limit exact boundary (4 items, limit = 4 -> extra_n == 0, NO "Show 0 more"!)
    var aw_eq = kui_away_summary::new("exact-limit-away")
        .with_items(custom_items)
        .with_limit(4);
    away_frame(aw_eq, ui, dl, 1280.0, 760.0);
    let eq_base = kui_away_summary::root_eid("exact-limit-away");
    assert(find_node_by_eid(ui, kui_away_summary::show_more_btn_eid(eq_base)) < 0);
    assert(!kui_ui::drawlist_has_text(dl, "Show 0 more"));
    assert(kui_ui::drawlist_has_text(dl, "Silent background check"));

    // Case C: items.len > limit (4 items, limit = 2 -> "Show 2 more" -> click -> "Show less")
    var aw_ov = kui_away_summary::new("overflow-away")
        .with_items(custom_items)
        .with_limit(2);
    away_frame(aw_ov, ui, dl, 1280.0, 760.0);
    let ov_base = kui_away_summary::root_eid("overflow-away");
    assert(kui_ui::drawlist_has_text(dl, "Show 2 more"));
    assert(!kui_ui::drawlist_has_text(dl, "Database snapshot"));

    click_eid(ui, kui_away_summary::show_more_btn_eid(ov_base));
    away_frame(aw_ov, ui, dl, 1280.0, 760.0);
    assert(aw_ov.is_show_all());
    assert(ui.needs_redraw);
    kui_ui::advance_test_clock(0.60);
    away_frame(aw_ov, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Show less"));
    assert(kui_ui::drawlist_has_text(dl, "Database snapshot"));
    assert(kui_ui::drawlist_has_text(dl, "Silent background check"));

    let ov_evs = aw_ov.drain_events();
    assert(ov_evs.len == 1);
    let ok_sm = match ov_evs[0] { ShowMoreToggled sm => sm.show_all, _ => false };
    assert(ok_sm);
}

// 4. `with_thread_chrome(false)` hides surrounding thread messages & composer completely
fn test_thread_chrome_false_hides_messages_and_composer() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 10.0);
    defer kui_ui::set_test_clock(false);

    var aw = kui_away_summary::new("bare-away").with_thread_chrome(false);
    away_frame(aw, ui, dl, 1280.0, 760.0);
    let base = kui_away_summary::root_eid("bare-away");

    assert(kui_ui::drawlist_has_text(dl, "While you were away"));
    assert(!kui_ui::drawlist_has_text(dl, "Get ingest onto staging today"));
    assert(!kui_ui::drawlist_has_text(dl, "Reply to the agent…"));
    assert(find_node_by_eid(ui, kui_away_summary::composer_eid(base)) < 0);
    assert(find_node_by_eid(ui, kui_away_summary::thread_send_btn_eid(base)) < 0);

    // Folding & reopening still work cleanly with `thread_chrome = false`
    click_eid(ui, kui_away_summary::got_it_btn_eid(base));
    away_frame(aw, ui, dl, 1280.0, 760.0);
    assert(aw.is_collapsed());
    kui_ui::advance_test_clock(0.60);
    away_frame(aw, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "You were away 2h 14m · 8 updates, 1 needs you"));
    assert(find_node_by_eid(ui, kui_away_summary::divider_open_btn_eid(base)) >= 0);

    click_eid(ui, kui_away_summary::divider_open_btn_eid(base));
    away_frame(aw, ui, dl, 1280.0, 760.0);
    assert(!aw.is_collapsed());
    kui_ui::advance_test_clock(0.60);
    away_frame(aw, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "While you were away"));
}

// 5. Desktop (1280x760) & Narrow Mobile (390x760) responsive layout, shadows, row geometry, & ghost styling
fn test_desktop_and_narrow_mobile_layout_and_visuals() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 20.0);
    defer kui_ui::set_test_clock(false);

    var aw = kui_away_summary::new("layout-away");
    away_frame(aw, ui, dl, 1280.0, 760.0);
    let base = kui_away_summary::root_eid("layout-away");

    // Desktop geometry: card & composer shadows present, `·` separators present, `h(48)` row height
    assert(dl.shadows.len >= 2);
    assert(kui_ui::drawlist_has_text(dl, "·"));
    assert_no_horizontal_overflow(ui, 1280.0);

    let card_b = ui.bounds_of(kui_away_summary::card_eid(base));
    assert(card_b.size.width > 500.0 && card_b.size.width <= 601.0);
    let hdr_desktop = ui.bounds_of(kui_away_summary::card_hdr_eid(base));
    let row0_b = ui.bounds_of(kui_away_summary::row_eid(base, "weekly-report"));
    assert(abs(row0_b.size.height - 48.0) < 0.5);

    // Failed & Done buttons are borderless ghost buttons at rest (zero border child face)
    let retry_btn_idx = find_node_by_eid(ui, kui_away_summary::act_btn_eid(base, "billing-sync"));
    assert(retry_btn_idx >= 0);
    assert(ui.nodes[retry_btn_idx].child_count == 1);

    // NeedsYou button has card_bg + border face child at rest (2 children: face + content)
    let approve_btn_idx = find_node_by_eid(ui, kui_away_summary::act_btn_eid(base, "weekly-report"));
    assert(approve_btn_idx >= 0);
    assert(ui.nodes[approve_btn_idx].child_count == 2);

    // Hovering a row or its action button smoothly applies row hover wash
    hover_eid(ui, kui_away_summary::act_btn_eid(base, "billing-sync"));
    away_frame(aw, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.20);
    away_frame(aw, ui, dl, 1280.0, 760.0);
    let row_hov_idx = find_node_by_eid(ui, kui_away_summary::row_eid(base, "billing-sync"));
    assert(row_hov_idx >= 0 && ui.nodes[row_hov_idx].style.bg.a > 0.01);
    move_away(ui);
    away_frame(aw, ui, dl, 1280.0, 760.0);

    // Narrow mobile (390x760): header stacks vertically (taller header) & ZERO horizontal overflow!
    away_frame(aw, ui, dl, 390.0, 760.0);
    away_frame(aw, ui, dl, 390.0, 760.0);
    assert(aw.measured_width < 460.0);
    let hdr_narrow = ui.bounds_of(kui_away_summary::card_hdr_eid(base));
    assert(hdr_narrow.size.height > hdr_desktop.size.height + 6.0);
    assert_no_horizontal_overflow(ui, 390.0);

    // Folded divider on narrow mobile: transparent at rest (1 child), zero overflow, `p.chip` on hover
    aw.set_collapsed(true, true);
    away_frame(aw, ui, dl, 390.0, 760.0);
    kui_ui::advance_test_clock(0.60);
    away_frame(aw, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);
    let div_btn_rest = find_node_by_eid(ui, kui_away_summary::divider_open_btn_eid(base));
    assert(div_btn_rest >= 0);
    assert(ui.nodes[div_btn_rest].child_count == 1);

    // Hover divider pill -> blends to `p.chip` face child
    hover_eid(ui, kui_away_summary::divider_open_btn_eid(base));
    away_frame(aw, ui, dl, 390.0, 760.0);
    kui_ui::advance_test_clock(0.20);
    away_frame(aw, ui, dl, 390.0, 760.0);
    let div_btn_hov = find_node_by_eid(ui, kui_away_summary::divider_open_btn_eid(base));
    assert(div_btn_hov >= 0);
    assert(ui.nodes[div_btn_hov].child_count == 2);
}

// 6. Animations, RAF lifecycle, `reduced_motion`, & `pro_timed_toast` hover pause + 2.60s expiry
fn test_animations_reduced_motion_and_toast_expiry() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var aw = kui_away_summary::new("anim-away");
    away_frame(aw, ui, dl, 1280.0, 760.0);
    let base = kui_away_summary::root_eid("anim-away");

    // Expanded with active NeedsYou item -> breathing halo requests animation frame
    assert(ui.needs_redraw);

    // Verify global `kui::disabled_motion()` also freezes NeedsYou halo (0 idle RAF!)
    kui::theme_global_mut().reduced_motion = true;
    away_frame(aw, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);
    kui::theme_global_mut().reduced_motion = false;

    // Verify `pro_fold` mid-animation interpolation when folding card -> divider
    click_eid(ui, kui_away_summary::got_it_btn_eid(base));
    away_frame(aw, ui, dl, 1280.0, 760.0);
    assert(aw.is_collapsed());
    kui_ui::advance_test_clock(0.08);
    away_frame(aw, ui, dl, 1280.0, 760.0);
    // Mid-flight: BOTH divider and exiting card are mounted & animating!
    assert(find_node_by_eid(ui, kui_away_summary::divider_open_btn_eid(base)) >= 0);
    assert(find_node_by_eid(ui, kui_away_summary::card_eid(base)) >= 0);
    assert(ui.needs_redraw);
    // Re-expand and settle before testing reduced_motion snap
    aw.set_collapsed(false, false);
    away_frame(aw, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.60);
    away_frame(aw, ui, dl, 1280.0, 760.0);

    // Reduced motion (`ui.reduced_motion`) freezes NeedsYou halo -> 0 idle RAF!
    ui.reduced_motion = true;
    away_frame(aw, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);

    // With reduced_motion, folding snaps in 1 frame (expanded card unmounts immediately)
    click_eid(ui, kui_away_summary::got_it_btn_eid(base));
    away_frame(aw, ui, dl, 1280.0, 760.0);
    assert(aw.is_collapsed());
    assert(find_node_by_eid(ui, kui_away_summary::card_eid(base)) < 0);
    assert(find_node_by_eid(ui, kui_away_summary::divider_open_btn_eid(base)) >= 0);
    assert(!ui.needs_redraw);

    // Reopen & re-enable motion to test toast hover pause and 2.60s expiry
    ui.reduced_motion = false;
    aw.set_collapsed(false, false);
    away_frame(aw, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.60);
    away_frame(aw, ui, dl, 1280.0, 760.0);

    // Resolve NeedsYou & Failed so no NeedsYou pulse remains, then trigger View on Done item
    aw.trigger_action("weekly-report");
    aw.trigger_action("billing-sync");
    away_frame(aw, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.60);
    away_frame(aw, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.60);
    away_frame(aw, ui, dl, 1280.0, 760.0);

    // Trigger View on "ingest-pipeline" -> toast shows "Opened: Ingest pipeline"
    aw.trigger_action("ingest-pipeline");
    away_frame(aw, ui, dl, 1280.0, 760.0);
    assert(aw.has_toast);
    assert(ui.needs_redraw);
    kui_ui::advance_test_clock(0.15);
    away_frame(aw, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Opened: Ingest pipeline"));

    // Hover toast at +1.0s and hold for 2.5s -> paused while hovered, still visible!
    kui_ui::advance_test_clock(0.85);
    away_frame(aw, ui, dl, 1280.0, 760.0);
    hover_eid(ui, kui_away_summary::toast_eid(base));
    away_frame(aw, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(2.5);
    away_frame(aw, ui, dl, 1280.0, 760.0);
    assert(aw.has_toast);
    assert(kui_ui::drawlist_has_text(dl, "Opened: Ingest pipeline"));

    // Move mouse away and advance another 2.0s (effective age ~3.0s >= 2.60s) -> toast expires!
    move_away(ui);
    away_frame(aw, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(2.0);
    away_frame(aw, ui, dl, 1280.0, 760.0);
    assert(!aw.has_toast);
    assert(!kui_ui::drawlist_has_text(dl, "Opened: Ingest pipeline"));

    // Next settled frame with 0 NeedsYou, 0 active folds, 0 toast -> 0 idle RAF!
    kui_ui::advance_test_clock(0.40);
    away_frame(aw, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);
}

// 7. Keyboard navigation (`Escape`, `Return`, `Space`) & ARIA roles/attributes
fn test_keyboard_navigation_and_aria() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    ui.reduced_motion = true;
    kui_ui::set_test_clock(true, 10.0);
    defer kui_ui::set_test_clock(false);

    var aw = kui_away_summary::new("kbd-away");
    away_frame(aw, ui, dl, 1280.0, 760.0);
    let base = kui_away_summary::root_eid("kbd-away");

    // Verify ARIA roles & tab indices
    let root_idx = find_node_by_eid(ui, base);
    assert(root_idx >= 0);
    assert(ui.nodes[root_idx].style.role == kgpui::Role.Region);
    assert(ui.nodes[root_idx].style.tab_index == 0);
    let got_idx = find_node_by_eid(ui, kui_away_summary::got_it_btn_eid(base));
    assert(got_idx >= 0);
    assert(ui.nodes[got_idx].style.role == kgpui::Role.Button);
    assert(ui.nodes[got_idx].style.tab_index == 0);

    // Focus row action button & activate with Space
    ui.set_focus(kui_away_summary::act_btn_eid(base, "weekly-report"), true);
    press_key(ui, "Space");
    away_frame(aw, ui, dl, 1280.0, 760.0);
    let n1, f1, d1 = aw.counts();
    assert(n1 == 0 && f1 == 1 && d1 == 7);

    // Focus Show 3 more & activate with Space
    ui.set_focus(kui_away_summary::show_more_btn_eid(base), true);
    press_key(ui, "Space");
    away_frame(aw, ui, dl, 1280.0, 760.0);
    assert(aw.is_show_all());

    // Focus root region & press Escape -> folds into divider!
    ui.set_focus(base, true);
    press_key(ui, "Escape");
    away_frame(aw, ui, dl, 1280.0, 760.0);
    assert(aw.is_collapsed());

    // Focus divider pill & press Return -> reopens card!
    ui.set_focus(kui_away_summary::divider_open_btn_eid(base), true);
    press_key(ui, "Return");
    away_frame(aw, ui, dl, 1280.0, 760.0);
    assert(!aw.is_collapsed());

    // Focus "Got it" & press Return -> folds card!
    ui.set_focus(kui_away_summary::got_it_btn_eid(base), true);
    press_key(ui, "Return");
    away_frame(aw, ui, dl, 1280.0, 760.0);
    assert(aw.is_collapsed());
}

// 8. Loading skeleton, empty state, Dark theme, EN/ZH bilingual, & `demo()` slot isolation
fn test_loading_empty_bilingual_dark_and_demo_isolation() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 10.0);
    defer kui_ui::set_test_clock(false);
    defer kui::set_ui_language(kui::UiLanguage.English);

    // Loading state: busy region + shimmer RAF
    var aw_load = kui_away_summary::new("load-away").with_loading(true);
    away_frame(aw_load, ui, dl, 1280.0, 760.0);
    let load_base = kui_away_summary::root_eid("load-away");
    let load_root = find_node_by_eid(ui, load_base);
    assert(load_root >= 0 && ui.nodes[load_root].style.busy);
    assert(find_node_by_eid(ui, kui_away_summary::loading_eid(load_base)) >= 0);
    assert(ui.needs_redraw);
    assert_no_horizontal_overflow(ui, 1280.0);

    // Loading on narrow mobile 390x760 -> zero overflow!
    away_frame(aw_load, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);

    // Empty state (EN & ZH)
    var aw_empty = kui_away_summary::new("empty-away").with_empty(true);
    away_frame(aw_empty, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Nothing happened while you were away"));
    assert(kui_ui::drawlist_has_text(dl, "Completed tasks, retries, and questions waiting on you"));

    // Empty via empty items slice (0 items) in Chinese via `kui::set_ui_language`
    kui::set_ui_language(kui::UiLanguage.Chinese);
    var empty_slice: kui_away_summary::AwayItem[..1] = [];
    var aw_empty_zh = kui_away_summary::new("empty-zh").with_items(empty_slice);
    away_frame(aw_empty_zh, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "离线期间暂无新动态"));

    // Full ZH rendering via `ui.chinese = true` + Dark mode + Clock time style
    kui::set_ui_language(kui::UiLanguage.English);
    kui::set_mode(kui::theme_global_mut(), kui::ThemeMode.Dark);
    kui::sync_theme_to_ui(ui);
    ui.chinese = true;
    var aw_zh = kui_away_summary::new("zh-away")
        .with_time_style(kui_away_summary::AwayTimeStyle.Clock)
        .with_since_clock("9:40");
    away_frame(aw_zh, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "你离开期间的进展"));
    assert(kui_ui::drawlist_has_text(dl, "自 9:40 起"));
    assert(kui_ui::drawlist_has_text(dl, "待确认"));
    assert(kui_ui::drawlist_has_text(dl, "失败"));
    assert(kui_ui::drawlist_has_text(dl, "已完成"));
    assert(kui_ui::drawlist_has_text(dl, "每周运营简报"));
    assert(kui_ui::drawlist_has_text(dl, "Stripe 账单同步"));
    assert(kui_ui::drawlist_has_text(dl, "展开其余 3 项"));
    assert(kui_ui::drawlist_has_text(dl, "知道了"));
    assert(kui_ui::drawlist_has_text(dl, "回复智能体…"));

    // Folded ZH divider copy
    aw_zh.set_collapsed(true, true);
    away_frame(aw_zh, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.60);
    away_frame(aw_zh, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "离开 自 9:40 起 · 8 项动态，1 项待你处理"));

    // Legacy `render(ui, aw)` overload compatibility check
    ui.chinese = false;
    kui::reset_theme();
    ui.dark_mode = false;
    var aw_leg = kui_away_summary::new("legacy-order");
    ui.begin_frame(1280.0, 760.0);
    let leg_el = kui_away_summary::render(ui, aw_leg);
    let leg_root = kui_ui::div(ui).size_full().child(leg_el);
    kui_ui::finish_frame(ui, dl, leg_root.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "While you were away"));

    // Verify initial `with_collapsed(true)` starts folded cleanly in one-line divider state
    var aw_init_fold = kui_away_summary::new("init-folded-away").with_collapsed(true);
    away_frame(aw_init_fold, ui, dl, 1280.0, 760.0);
    let init_fold_base = kui_away_summary::root_eid("init-folded-away");
    assert(aw_init_fold.is_collapsed());
    assert(find_node_by_eid(ui, kui_away_summary::divider_open_btn_eid(init_fold_base)) >= 0);
    assert(find_node_by_eid(ui, kui_away_summary::card_eid(init_fold_base)) < 0);
    assert(kui_ui::drawlist_has_text(dl, "You were away 2h 14m · 8 updates, 1 needs you"));

    // Session-isolated `demo(ui)` across preview slots 0 and 1
    var ui0 = kui_ui::Ui { .. };
    var ui1 = kui_ui::Ui { .. };
    kui::init(ui0);
    kui::init(ui1);
    ui0.preview_slot = 0;
    ui1.preview_slot = 1;
    ui0.reduced_motion = true;
    ui1.reduced_motion = true;

    demo_frame(ui0, dl, 1280.0, 760.0);
    demo_frame(ui1, dl, 1280.0, 760.0);
    let slot0_base = kui_away_summary::root_eid("away-summary");
    click_eid(ui0, kui_away_summary::got_it_btn_eid(slot0_base));
    demo_frame(ui0, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "You were away 2h 14m · 8 updates, 1 needs you"));

    // Slot 1 remains expanded and untouched!
    demo_frame(ui1, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "While you were away"));
    assert(kui_ui::drawlist_has_text(dl, "Show 3 more"));
}

fn main() {
    test_rust_unit_away_summary_sorts_by_priority_resolves_in_place_and_folds();
    test_real_editor_multi_message_typing_and_submission();
    test_custom_items_arbitrary_ids_actions_and_guarded_overflow();
    test_thread_chrome_false_hides_messages_and_composer();
    test_desktop_and_narrow_mobile_layout_and_visuals();
    test_animations_reduced_motion_and_toast_expiry();
    test_keyboard_navigation_and_aria();
    test_loading_empty_bilingual_dark_and_demo_isolation();
}
