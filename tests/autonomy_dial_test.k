// Comprehensive parity tests for KUI `autonomy-dial` (AutonomyDial):
//   1. Direct port of Rust `asks_first_obeys_levels_pins_and_red_lines`
//   2. Direct port of Rust `autonomy_dial_partitions_and_toggles_locks`
//   3. Full Rust builders, caller initial state fidelity (no hardcoded init/mask), >8 actions & pinning >= index 6
//   4. Real `primitives/direct_touch.k` drag-scrubbing across all 3 stops + cancel + `pro_pill_indicator`
//   5. Red-line padlock click toast (`pro_timed_toast`), hover-pause, 2.60s auto-expiry, & Escape dismiss
//   6. Visual, icon, & detail parity: `max_w(408)`, card shadow, dark `#1c1c1f`/light `#fff`,
//      bare `pro_app_artwork(16.5)` + `pro_icon` fallback, `act.detail`, unlocked padlock hidden until row hover
//   7. Animations & reduced motion: `pro_fold`, `row_moves` ±14px glide, `pro_rolling_value`, RAF lifecycle, `reduced_motion`
//   8. Full keyboard navigation (`Left`, `Right`, `Up`, `Down`, `Return`, `Space`, `Escape`) & ARIA roles
//   9. Loading skeleton, empty state (`ProIcon.Sliders`, `"No agent actions configured"`), & empty-group placeholders
//  10. Responsive desktop (`1280x760`), mobile (`390x760`), narrow (`320x760`), EN/ZH (`ui.chinese` + `UiLanguage`), & `demo(ui)`.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.autonomy_dial;

fn dial_frame(
    ad: kui_autonomy_dial::AutonomyDial&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = ad.render(ui);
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
    let el = kui_autonomy_dial::demo(ui);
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

fn move_mouse_away(ui: kui_ui::Ui&) {
    ui.push_event_key(
        kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: 2.0, y: 2.0, .. },
        "",
    );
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

fn assert_no_horizontal_overflow(ui: const kui_ui::Ui&, viewport_w: f32) {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let node = ui.nodes[idx];
        if node.style.display != kui_ui::Display.None && !node.style.overlay_layer {
            let b = node.layout_bounds;
            if b.size.width > 0.5 && b.size.height > 0.5 {
                assert(b.origin.x >= -1.0);
                assert(b.origin.x + b.size.width <= viewport_w + 1.0);
            }
        }
        idx += 1;
    }
}

// 1. Direct port of Rust `asks_first_obeys_levels_pins_and_red_lines`
fn test_asks_first_obeys_levels_pins_and_red_lines() {
    let safe = kui_autonomy_dial::action_new("read", "Read docs", kui_autonomy_dial::AutonomyActionRisk.Safe);
    let risky = kui_autonomy_dial::new("send", "Send email", kui_autonomy_dial::AutonomyActionRisk.Risky);
    let red_line = kui_autonomy_dial::action_new("drop", "Drop table", kui_autonomy_dial::AutonomyActionRisk.Destructive)
        .with_red_line(true);
    let empty_pins: (const u8[:])[..4] = [];

    assert(kui_autonomy_dial::asks_first(safe, kui_autonomy_dial::AutonomyLevel.AlwaysAsk, empty_pins));
    assert(!kui_autonomy_dial::asks_first(safe, kui_autonomy_dial::AutonomyLevel.IfRisky, empty_pins));
    assert(kui_autonomy_dial::asks_first(risky, kui_autonomy_dial::AutonomyLevel.IfRisky, empty_pins));
    assert(!kui_autonomy_dial::asks_first(risky, kui_autonomy_dial::AutonomyLevel.FullAuto, empty_pins));
    assert(kui_autonomy_dial::asks_first(red_line, kui_autonomy_dial::AutonomyLevel.FullAuto, empty_pins));

    // Explicit pin overrides FullAuto even for Safe action
    let pinned_read: (const u8[:])[1] = ["read"];
    assert(kui_autonomy_dial::asks_first(safe, kui_autonomy_dial::AutonomyLevel.FullAuto, pinned_read));
    assert(!kui_autonomy_dial::asks_first(risky, kui_autonomy_dial::AutonomyLevel.FullAuto, pinned_read));
}

// 2. Direct port of Rust `autonomy_dial_partitions_and_toggles_locks`
fn test_autonomy_dial_partitions_and_toggles_locks() {
    kui_ui::set_test_clock(true, 10.0);
    defer kui_ui::set_test_clock(false);

    var dial = kui_autonomy_dial::new("test-autonomy-dial");

    // Default is FullAuto with "spend" pinned -> (5 auto, 1 ask)
    assert(dial.level() == kui_autonomy_dial::AutonomyLevel.FullAuto);
    assert(dial.is_pinned("spend"));
    assert(!dial.is_pinned("read"));
    let a0, q0 = dial.partition_counts();
    assert(a0 == 5 && q0 == 1);

    dial.set_level(kui_autonomy_dial::AutonomyLevel.IfRisky);
    let a1, q1 = dial.partition_counts();
    assert(a1 == 2 && q1 == 4);

    dial.set_level(kui_autonomy_dial::AutonomyLevel.AlwaysAsk);
    let a2, q2 = dial.partition_counts();
    assert(a2 == 0 && q2 == 6);

    dial.set_level(kui_autonomy_dial::AutonomyLevel.FullAuto);
    dial.toggle_pin("spend");
    assert(!dial.is_pinned("spend"));
    let a3, q3 = dial.partition_counts();
    assert(a3 == 6 && q3 == 0);

    // Events emitted cleanly in exact order
    let evs = dial.drain_events();
    assert(evs.len == 4);
    let e0_ok = match evs[0] { LevelChanged lc => lc.level == kui_autonomy_dial::AutonomyLevel.IfRisky, _ => false };
    let e1_ok = match evs[1] { LevelChanged lc => lc.level == kui_autonomy_dial::AutonomyLevel.AlwaysAsk, _ => false };
    let e2_ok = match evs[2] { LevelChanged lc => lc.level == kui_autonomy_dial::AutonomyLevel.FullAuto, _ => false };
    let e3_ok = match evs[3] { PinnedChanged pc => pc.action_id == "spend" && !pc.locked && pc.pinned.len == 0, _ => false };
    assert(e0_ok && e1_ok && e2_ok && e3_ok);
    assert(dial.events().len == 0);

    // Setting same level is a no-op (zero duplicate event)
    dial.set_level(kui_autonomy_dial::AutonomyLevel.FullAuto);
    assert(dial.events().len == 0);

    // Pinning multiple actions emits sorted pinned list
    dial.toggle_pin("send");
    dial.toggle_pin("crm");
    let evs2 = dial.drain_events();
    assert(evs2.len == 2);
    let sorted_ok = match evs2[1] {
        PinnedChanged pc => pc.action_id == "crm" && pc.locked && pc.pinned.len == 2 && pc.pinned[0].id == "crm" && pc.pinned[1].id == "send",
        _ => false,
    };
    assert(sorted_ok);
}

// 3. Initial state fidelity & >8 actions pinning without bitmask truncation
fn test_custom_init_and_many_actions_no_mask_truncation() {
    kui_ui::set_test_clock(true, 20.0);
    defer kui_ui::set_test_clock(false);
    kui::reset_theme();

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);

    var acts: kui_autonomy_dial::AutonomyAction[..10] = [];
    var idx: i64 = 0;
    while idx < 10 {
        let aid = str("act", idx);
        let lbl = str("Custom action ", idx);
        let risk = if idx < 4 {
            kui_autonomy_dial::AutonomyActionRisk.Safe
        } else if idx < 7 {
            kui_autonomy_dial::AutonomyActionRisk.Risky
        } else {
            kui_autonomy_dial::AutonomyActionRisk.Destructive
        };
        acts.push(
            kui_autonomy_dial::action_new(aid, lbl, risk)
                .with_icon(kui::ProIcon.Terminal)
                .with_detail(str("Detail ", idx)),
        );
        idx += 1;
    }

    let init_pins: (const u8[:])[3] = ["act0", "act7", "act9"];
    var dial = kui_autonomy_dial::new("many-dial")
        .with_title("Ops agent")
        .with_subtitle("Custom 10-action suite")
        .with_level(kui_autonomy_dial::AutonomyLevel.FullAuto)
        .with_actions(acts)
        .with_pinned(init_pins);

    assert(dial.id() == "many-dial");
    assert(dial.actions().len == 10);
    assert(dial.is_pinned("act0") && dial.is_pinned("act7") && dial.is_pinned("act9"));
    assert(!dial.is_pinned("act6") && !dial.is_pinned("act8"));

    // Render frame 1: caller's initial level & pins MUST NOT be overwritten!
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    assert(dial.level() == kui_autonomy_dial::AutonomyLevel.FullAuto);
    assert(dial.is_pinned("act7") && dial.is_pinned("act9"));
    let a0, q0 = dial.partition_counts();
    assert(a0 == 7 && q0 == 3);
    assert(kui_ui::drawlist_has_text(dl, "Ops agent"));
    assert(kui_ui::drawlist_has_text(dl, "Custom action 9"));
    assert(kui_ui::drawlist_has_text(dl, "Detail 9"));

    // Click padlock on action index 8 ("act8" -> beyond 6-bit mask!)
    let base = kui_ui::eid_hash("many-dial");
    click_eid(ui, kui_autonomy_dial::pin_btn_eid(base, false, "act8"));
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    assert(dial.is_pinned("act8"));
    assert(dial.is_pinned("act7") && dial.is_pinned("act9"));
    let a1, q1 = dial.partition_counts();
    assert(a1 == 6 && q1 == 4);

    // Unlock action index 9 ("act9") via UI click in ask group
    click_eid(ui, kui_autonomy_dial::pin_btn_eid(base, true, "act9"));
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    assert(!dial.is_pinned("act9"));
    assert(dial.is_pinned("act7") && dial.is_pinned("act8"));
    let a2, q2 = dial.partition_counts();
    assert(a2 == 7 && q2 == 3);

    // Caller starting at AlwaysAsk keeps AlwaysAsk on render
    var ask_dial = kui_autonomy_dial::new("ask-start")
        .with_level(kui_autonomy_dial::AutonomyLevel.AlwaysAsk);
    dial_frame(ask_dial, ui, dl, 1280.0, 760.0);
    assert(ask_dial.level() == kui_autonomy_dial::AutonomyLevel.AlwaysAsk);
    assert(kui_ui::drawlist_has_text(dl, "Nothing runs without asking"));
}

// 4. Real `direct_touch` drag-scrub across all 3 stops + cancel + `pro_pill_indicator`
fn test_direct_touch_drag_scrub_and_pill_indicator() {
    kui_ui::set_test_clock(true, 30.0);
    defer kui_ui::set_test_clock(false);
    kui::reset_theme();

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);

    var dial = kui_autonomy_dial::new("scrub-dial");
    let base = kui_ui::eid_hash("scrub-dial");
    let bar_eid = kui_autonomy_dial::seg_bar_eid(base);

    // Warm up 2 frames so seg_bar bounds and pill indicator settle
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.05);
    dial_frame(dial, ui, dl, 1280.0, 760.0);

    let bar_node = find_node_by_eid(ui, bar_eid);
    assert(bar_node >= 0);
    assert(ui.nodes[bar_node].style.cursor == kgpui::CursorStyle.ResizeLeftRight);
    let sb = ui.bounds_of(bar_eid);
    assert(sb.size.width > 120.0 && sb.size.height > 20.0);

    let cy = sb.origin.y + sb.size.height * 0.5;
    let x_left = sb.origin.x + sb.size.width * 0.15;
    let x_mid = sb.origin.x + sb.size.width * 0.50;
    let x_right = sb.origin.x + sb.size.width * 0.85;

    // Step 1: MouseDown on left stop -> immediate AlwaysAsk + scrub active
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x_left, y: cy, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: x_left, y: cy, button: 1, clicks: 1, .. }, "");
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    assert(dial.scrub_active);
    assert(dial.level() == kui_autonomy_dial::AutonomyLevel.AlwaysAsk);
    assert(ui.needs_redraw); // scrubbing + pill/fold animations active

    // Step 2: Drag right across middle stop -> continuously updates to IfRisky
    kui_ui::advance_test_clock(0.04);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x_mid, y: cy, .. }, "");
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    assert(dial.scrub_active);
    assert(dial.suppress_seg_click);
    assert(dial.level() == kui_autonomy_dial::AutonomyLevel.IfRisky);

    // Step 3: Drag further right into FullAuto and release
    kui_ui::advance_test_clock(0.04);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x_right, y: cy, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: x_right, y: cy, button: 1, clicks: 1, .. }, "");
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    assert(!dial.scrub_active);
    assert(dial.level() == kui_autonomy_dial::AutonomyLevel.FullAuto);
    assert(dial.last_release_velocity > 0.0); // VelocityTracker tracked rightward velocity

    // Verify 3 distinct LevelChanged transitions (FullAuto -> AlwaysAsk -> IfRisky -> FullAuto)
    let evs = dial.drain_events();
    assert(evs.len == 3);

    // Step 4: Drag cancel via `ev.cancelled` reverts to initial level
    kui_ui::advance_test_clock(0.05);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: x_mid, y: cy, button: 1, clicks: 1, .. }, "");
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    assert(dial.scrub_active);
    assert(dial.level() == kui_autonomy_dial::AutonomyLevel.IfRisky);

    kui_ui::advance_test_clock(0.03);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: x_left, y: cy, button: 1, clicks: 1, cancelled: true, .. }, "");
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    assert(!dial.scrub_active);
    assert(dial.level() == kui_autonomy_dial::AutonomyLevel.FullAuto);

    // Step 5: Drag cancel via Escape key reverts to initial level
    kui_ui::advance_test_clock(0.05);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: x_left, y: cy, button: 1, clicks: 1, .. }, "");
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    assert(dial.scrub_active && dial.level() == kui_autonomy_dial::AutonomyLevel.AlwaysAsk);

    press_key(ui, "Escape");
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    assert(!dial.scrub_active);
    assert(dial.level() == kui_autonomy_dial::AutonomyLevel.FullAuto);
}

// 5. Red-line padlock click toast, hover-pause, expiry, & Escape dismiss
fn test_red_line_padlock_toast_and_expiry() {
    kui_ui::set_test_clock(true, 50.0);
    defer kui_ui::set_test_clock(false);
    kui::reset_theme();

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);

    var acts: kui_autonomy_dial::AutonomyAction[..2] = [];
    acts.push(
        kui_autonomy_dial::action_new("read", "Read docs", kui_autonomy_dial::AutonomyActionRisk.Safe)
            .with_app("notion"),
    );
    acts.push(
        kui_autonomy_dial::action_new("wire", "Wire funds", kui_autonomy_dial::AutonomyActionRisk.Destructive)
            .with_app("stripe")
            .with_red_line(true),
    );
    var dial = kui_autonomy_dial::new("redline-dial")
        .with_level(kui_autonomy_dial::AutonomyLevel.FullAuto)
        .with_actions(acts);
    let base = kui_ui::eid_hash("redline-dial");

    dial_frame(dial, ui, dl, 1280.0, 760.0);
    assert(!dial.has_active_toast());
    let a0, q0 = dial.partition_counts();
    assert(a0 == 1 && q0 == 1);

    // Click red-line padlock -> stays locked, no PinnedChanged event, toast appears & eases in!
    click_eid(ui, kui_autonomy_dial::pin_btn_eid(base, true, "wire"));
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    assert(dial.has_active_toast());
    assert(dial.events().len == 0);
    assert(ui.needs_redraw);

    // Advance 0.12s so pro_timed_toast eases in from opacity 0 -> visible
    kui_ui::advance_test_clock(0.12);
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Red-line policy: this action always asks first"));

    // Hover the toast -> timer pauses across 3.0s elapsed
    hover_eid(ui, kui_autonomy_dial::toast_eid(base));
    kui_ui::advance_test_clock(0.15);
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(3.0);
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    assert(dial.has_active_toast());
    assert(kui_ui::drawlist_has_text(dl, "Red-line policy: this action always asks first"));

    // Unhover and advance past 2.60s active lifetime -> toast auto-expires!
    move_mouse_away(ui);
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(2.65);
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    assert(!dial.has_active_toast());
    assert(!kui_ui::drawlist_has_text(dl, "Red-line policy: this action always asks first"));

    // Trigger again in ZH and verify Chinese red-line toast, then dismiss with Escape
    ui.chinese = true;
    click_eid(ui, kui_autonomy_dial::pin_btn_eid(base, true, "wire"));
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    assert(dial.has_active_toast());
    kui_ui::advance_test_clock(0.12);
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "红线安全策略：此操作必须始终询问确认"));
    press_key(ui, "Escape");
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    assert(!dial.has_active_toast());
    ui.chinese = false;
}

// 6. Visual parity: card max_w(408), shadow, dark/light card_bg, icons/fallback, detail, padlock hover fade
fn test_visual_icons_detail_and_padlock_hover_visibility() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);
    kui::reset_theme();

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);

    var acts: kui_autonomy_dial::AutonomyAction[..4] = [];
    acts.push(
        kui_autonomy_dial::action_new("fallback_act", "Run custom script", kui_autonomy_dial::AutonomyActionRisk.Safe)
            .with_icon(kui::ProIcon.Code)
            .with_detail("Sandboxed runner"),
    );
    acts.push(
        kui_autonomy_dial::action_new("drive_act", "Delete files", kui_autonomy_dial::AutonomyActionRisk.Destructive)
            .with_app("google-drive")
            .with_detail("Moves to trash"),
    );
    acts.push(
        kui_autonomy_dial::action_new("crm_act", "Update CRM records", kui_autonomy_dial::AutonomyActionRisk.Risky)
            .with_app("hubspot"),
    );
    acts.push(
        kui_autonomy_dial::action_new("spend_act", "Spend money", kui_autonomy_dial::AutonomyActionRisk.Destructive)
            .with_app("stripe"),
    );

    let init_pins: (const u8[:])[1] = ["spend_act"];
    var dial = kui_autonomy_dial::new("vis-dial")
        .with_actions(acts)
        .with_pinned(init_pins);
    let base = kui_ui::eid_hash("vis-dial");

    // Light mode desktop frame
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    let c_idx = find_node_by_eid(ui, kui_autonomy_dial::card_eid(base));
    assert(c_idx >= 0);
    assert(ui.nodes[c_idx].style.max_width == 408.0);
    assert(ui.nodes[c_idx].style.has_shadow);
    assert(kui_ui::hsla_eq(ui.nodes[c_idx].style.bg, kui_ui::rgb(0xffffff)));
    assert(ui.nodes[c_idx].layout_bounds.size.width <= 408.5);
    assert(kui_ui::drawlist_has_text(dl, "Sandboxed runner"));
    assert(kui_ui::drawlist_has_text(dl, "Moves to trash"));
    assert(kui_ui::drawlist_has_text(dl, "Risky"));
    assert(kui_ui::drawlist_has_text(dl, "Destructive"));
    assert(dl.vertices.len > 100); // vector icons + SVGs rendered

    // Unlocked padlock at rest has opacity == 0.0; locked padlock has opacity == 1.0
    let unlocked_pin_eid = kui_autonomy_dial::pin_btn_eid(base, false, "fallback_act");
    let locked_pin_eid = kui_autonomy_dial::pin_btn_eid(base, true, "spend_act");
    let u_node = find_node_by_eid(ui, unlocked_pin_eid);
    let l_node = find_node_by_eid(ui, locked_pin_eid);
    assert(u_node >= 0 && l_node >= 0);
    assert(ui.nodes[u_node].style.opacity < 0.01);
    assert(ui.nodes[l_node].style.opacity > 0.99);

    // Hover the unlocked row -> padlock fades visible via hov_t!
    hover_eid(ui, kui_autonomy_dial::row_item_eid(base, false, "fallback_act"));
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.30);
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    let u_hov_node = find_node_by_eid(ui, unlocked_pin_eid);
    assert(u_hov_node >= 0 && ui.nodes[u_hov_node].style.opacity > 0.80);

    // Dark mode card_bg `#1c1c1f` & shadow
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    ui.dark_mode = true;
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    let dark_c = find_node_by_eid(ui, kui_autonomy_dial::card_eid(base));
    assert(dark_c >= 0 && ui.nodes[dark_c].style.has_shadow);
    assert(kui_ui::hsla_eq(ui.nodes[dark_c].style.bg, kui_ui::rgb(0x1c1c1f)));
    kui::reset_theme();
}

// 7. Animations (`pro_fold`, `row_moves` ±14px glide, `pro_rolling_value`) & Reduced Motion
fn test_animations_row_glide_and_reduced_motion() {
    kui_ui::set_test_clock(true, 200.0);
    defer kui_ui::set_test_clock(false);
    kui::reset_theme();

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);

    var dial = kui_autonomy_dial::new("anim-dial");
    let base = kui_ui::eid_hash("anim-dial");

    // Settle initial frames
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.6);
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw); // idle dial requests ZERO animation frames

    // Switch FullAuto -> IfRisky: "crm", "send", "delete" glide into ask group with negative dy (-14 -> 0),
    // outgoing auto rows fold via pro_fold, and pro_pill_indicator stretches mid-flight!
    let seg_bar_n0 = find_node_by_eid(ui, kui_autonomy_dial::seg_bar_eid(base));
    let seg_full_b = ui.bounds_of(kui_autonomy_dial::seg_level_eid(base, kui_autonomy_dial::AutonomyLevel.FullAuto));
    assert(seg_bar_n0 >= 0 && seg_full_b.size.width > 80.0);

    click_eid(ui, kui_autonomy_dial::seg_level_eid(base, kui_autonomy_dial::AutonomyLevel.IfRisky));
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);
    kui_ui::advance_test_clock(0.06);
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    let ask_send_node = find_node_by_eid(ui, kui_autonomy_dial::row_item_eid(base, true, "send"));
    assert(ask_send_node >= 0);
    assert(ui.nodes[ask_send_node].style.inset_top < -1.0); // gliding down from -14px toward 0px

    // Outgoing auto row is mid-fold (still mounted during 0.24s collapse with opacity < 1.0)
    let auto_send_fold = find_node_by_eid(ui, kui_autonomy_dial::auto_fold_eid(base, "send"));
    assert(auto_send_fold >= 0);
    let auto_fold_parent = ui.nodes[auto_send_fold].parent;
    assert(auto_fold_parent >= 0 && ui.nodes[auto_fold_parent].style.opacity > 0.05 && ui.nodes[auto_fold_parent].style.opacity < 0.99);

    // Liquid stretch pill indicator is wider than one segment mid-flight (leading edge leads trailing edge)
    let bar_mid = find_node_by_eid(ui, kui_autonomy_dial::seg_bar_eid(base));
    assert(bar_mid >= 0);
    let pill_node = ui.nodes[bar_mid].first_child;
    assert(pill_node >= 0 && ui.nodes[pill_node].layout_bounds.size.width > seg_full_b.size.width + 1.0);

    // Advance past animation duration -> settles cleanly to 0px and stops RAF
    kui_ui::advance_test_clock(1.0);
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.5);
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    let settled_node = find_node_by_eid(ui, kui_autonomy_dial::row_item_eid(base, true, "send"));
    assert(settled_node >= 0 && abs(ui.nodes[settled_node].style.inset_top) < 0.05);
    assert(!ui.needs_redraw);

    // Switch back IfRisky -> FullAuto: "send" glides up from +14px -> 0px in auto group
    click_eid(ui, kui_autonomy_dial::seg_level_eid(base, kui_autonomy_dial::AutonomyLevel.FullAuto));
    kui_ui::advance_test_clock(0.02);
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.02);
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    let auto_send_node = find_node_by_eid(ui, kui_autonomy_dial::row_item_eid(base, false, "send"));
    assert(auto_send_node >= 0 && ui.nodes[auto_send_node].style.inset_top > 1.0);

    // Reduced motion (`ui.reduced_motion = true`) snaps immediately with dy == 0 and no trailing RAF
    ui.reduced_motion = true;
    kui_ui::advance_test_clock(1.0);
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    click_eid(ui, kui_autonomy_dial::seg_level_eid(base, kui_autonomy_dial::AutonomyLevel.AlwaysAsk));
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    let rm_node = find_node_by_eid(ui, kui_autonomy_dial::row_item_eid(base, true, "read"));
    assert(rm_node >= 0 && abs(ui.nodes[rm_node].style.inset_top) < 0.01);
    assert(!ui.needs_redraw);

    // Theme-level `disabled_motion()` also snaps immediately
    ui.reduced_motion = false;
    kui::theme_global_mut().reduced_motion = true;
    assert(kui::disabled_motion());
    click_eid(ui, kui_autonomy_dial::seg_level_eid(base, kui_autonomy_dial::AutonomyLevel.FullAuto));
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    let rm_node2 = find_node_by_eid(ui, kui_autonomy_dial::row_item_eid(base, false, "read"));
    assert(rm_node2 >= 0 && abs(ui.nodes[rm_node2].style.inset_top) < 0.01);
    assert(!ui.needs_redraw);
    kui::reset_theme();
}

// 8. Full keyboard navigation (`Left`, `Right`, `Up`, `Down`, `Return`, `Space`, `Escape`) & ARIA roles
fn test_keyboard_navigation_and_aria_roles() {
    kui_ui::set_test_clock(true, 300.0);
    defer kui_ui::set_test_clock(false);
    kui::reset_theme();

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);
    ui.reduced_motion = true;

    var dial = kui_autonomy_dial::new("kb-dial");
    let base = kui_ui::eid_hash("kb-dial");
    dial_frame(dial, ui, dl, 1280.0, 760.0);

    // Verify ARIA roles & roving tab_index
    let root_n = find_node_by_eid(ui, base);
    let bar_n = find_node_by_eid(ui, kui_autonomy_dial::seg_bar_eid(base));
    let seg0_n = find_node_by_eid(ui, kui_autonomy_dial::seg_level_eid(base, kui_autonomy_dial::AutonomyLevel.AlwaysAsk));
    let seg2_n = find_node_by_eid(ui, kui_autonomy_dial::seg_level_eid(base, kui_autonomy_dial::AutonomyLevel.FullAuto));
    let pin_n = find_node_by_eid(ui, kui_autonomy_dial::pin_btn_eid(base, true, "spend"));
    assert(root_n >= 0 && ui.nodes[root_n].style.role == kgpui::Role.Group);
    assert(bar_n >= 0 && ui.nodes[bar_n].style.role == kgpui::Role.RadioGroup);
    assert(seg0_n >= 0 && ui.nodes[seg0_n].style.role == kgpui::Role.RadioButton && ui.nodes[seg0_n].style.tab_index == -1 && !ui.nodes[seg0_n].style.checked);
    assert(seg2_n >= 0 && ui.nodes[seg2_n].style.role == kgpui::Role.RadioButton && ui.nodes[seg2_n].style.tab_index == 0 && ui.nodes[seg2_n].style.checked);
    assert(pin_n >= 0 && ui.nodes[pin_n].style.role == kgpui::Role.Button && ui.nodes[pin_n].style.tab_index == 0);

    // Focus root -> Left / Up / Right / Down cycle stops cleanly and clamp at ends
    ui.set_focus(base, true);
    press_key(ui, "Left");
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    assert(dial.level() == kui_autonomy_dial::AutonomyLevel.IfRisky);

    press_key(ui, "Up");
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    assert(dial.level() == kui_autonomy_dial::AutonomyLevel.AlwaysAsk);

    // Clamped at AlwaysAsk
    press_key(ui, "Left");
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    assert(dial.level() == kui_autonomy_dial::AutonomyLevel.AlwaysAsk);

    press_key(ui, "Right");
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    assert(dial.level() == kui_autonomy_dial::AutonomyLevel.IfRisky);

    press_key(ui, "Down");
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    assert(dial.level() == kui_autonomy_dial::AutonomyLevel.FullAuto);

    // Focus padlock on "spend" (ask group) -> Return unlocks & preserves focus on new auto pin eid!
    let spend_ask_pin = kui_autonomy_dial::pin_btn_eid(base, true, "spend");
    let spend_auto_pin = kui_autonomy_dial::pin_btn_eid(base, false, "spend");
    ui.set_focus(spend_ask_pin, true);
    press_key(ui, "Return");
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    assert(!dial.is_pinned("spend"));
    assert(ui.is_focused(spend_auto_pin));
    assert(kui_ui::drawlist_has_text(dl, "Everything runs automatically"));

    // Space re-locks "spend" from focused auto pin!
    press_key(ui, "Space");
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    assert(dial.is_pinned("spend"));
    assert(ui.is_focused(spend_ask_pin));

    // Escape clears focus
    press_key(ui, "Escape");
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    assert(ui.focused_eid == 0);
}

// 9. Loading skeleton & Empty states (EN & ZH)
fn test_loading_and_empty_states() {
    kui_ui::set_test_clock(true, 400.0);
    defer kui_ui::set_test_clock(false);
    kui::reset_theme();

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);

    // Loading state
    var loading_dial = kui_autonomy_dial::new("load-dial").with_loading(true);
    let lbase = kui_ui::eid_hash("load-dial");
    assert(loading_dial.is_loading());
    dial_frame(loading_dial, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_autonomy_dial::loading_eid(lbase)) >= 0);
    assert(ui.needs_redraw);
    assert_no_horizontal_overflow(ui, 1280.0);
    dial_frame(loading_dial, ui, dl, 320.0, 760.0);
    assert_no_horizontal_overflow(ui, 320.0);

    // Empty state via `with_empty(true)`
    var empty_dial = kui_autonomy_dial::new("empty-dial").with_empty(true);
    let ebase = kui_ui::eid_hash("empty-dial");
    assert(empty_dial.is_empty());
    dial_frame(empty_dial, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_autonomy_dial::empty_eid(ebase)) >= 0);
    assert(kui_ui::drawlist_has_text(dl, "No agent actions configured"));

    // Empty state via empty actions slice in ZH
    let no_acts: kui_autonomy_dial::AutonomyAction[..1] = [];
    var zero_dial = kui_autonomy_dial::new("zero-dial").with_actions(no_acts);
    ui.chinese = true;
    dial_frame(zero_dial, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "暂未配置智能体动作"));
    ui.chinese = false;
}

// 10. Desktop (`1280x760`), Mobile (`390x760`), Narrow (`320x760`), EN/ZH, & `demo(ui)` isolation
fn test_responsive_viewports_localization_and_demo_isolation() {
    kui_ui::set_test_clock(true, 500.0);
    defer kui_ui::set_test_clock(false);
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);

    var acts: kui_autonomy_dial::AutonomyAction[..3] = [];
    acts.push(
        kui_autonomy_dial::action_new("read", "Read files and docs", kui_autonomy_dial::AutonomyActionRisk.Safe)
            .with_app("notion")
            .with_detail("Workspace knowledge base"),
    );
    acts.push(
        kui_autonomy_dial::action_new("send", "Send emails", kui_autonomy_dial::AutonomyActionRisk.Risky)
            .with_app("gmail")
            .with_detail("External recipients"),
    );
    acts.push(
        kui_autonomy_dial::action_new("spend", "Spend money", kui_autonomy_dial::AutonomyActionRisk.Destructive)
            .with_app("stripe")
            .with_detail("Up to $500"),
    );

    var dial = kui_autonomy_dial::new("resp-dial").with_actions(acts);
    let base = kui_ui::eid_hash("resp-dial");

    // Desktop 1280x760: detail shown, zero overflow (2 frames so pro_pill_indicator measures & settles)
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    dial_frame(dial, ui, dl, 1280.0, 760.0);
    assert_no_horizontal_overflow(ui, 1280.0);
    assert(kui_ui::drawlist_has_text(dl, "Workspace knowledge base"));
    assert(kui_ui::drawlist_has_text(dl, "Up to $500"));

    // Mobile 390x760: fits cleanly (`cw = 358 >= 340`), zero overflow after reflow
    dial_frame(dial, ui, dl, 390.0, 760.0);
    kui_ui::advance_test_clock(0.4);
    dial_frame(dial, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);
    assert(kui_ui::drawlist_has_text(dl, "Sales agent"));

    // Narrow 320x760 (`cw = 288 < 340`): hides `act.detail`, tightens segment padding, zero overflow!
    dial_frame(dial, ui, dl, 320.0, 760.0);
    kui_ui::advance_test_clock(0.4);
    dial_frame(dial, ui, dl, 320.0, 760.0);
    assert_no_horizontal_overflow(ui, 320.0);
    assert(!kui_ui::drawlist_has_text(dl, "Workspace knowledge base"));
    assert(!kui_ui::drawlist_has_text(dl, "Up to $500"));
    let narrow_seg = find_node_by_eid(ui, kui_autonomy_dial::seg_level_eid(base, kui_autonomy_dial::AutonomyLevel.IfRisky));
    assert(narrow_seg >= 0 && ui.nodes[narrow_seg].style.padding.left <= 5.0);

    // ZH localization via `kui::set_ui_language(UiLanguage.Chinese)` on narrow 320px & desktop
    kui::set_ui_language(kui::UiLanguage.Chinese);
    dial_frame(dial, ui, dl, 320.0, 760.0);
    dial_frame(dial, ui, dl, 320.0, 760.0);
    assert_no_horizontal_overflow(ui, 320.0);
    assert(kui_ui::drawlist_has_text(dl, "销售智能体"));
    assert(kui_ui::drawlist_has_text(dl, "每次询问"));
    assert(kui_ui::drawlist_has_text(dl, "有风险时询问"));
    assert(kui_ui::drawlist_has_text(dl, "全自动"));
    assert(kui_ui::drawlist_has_text(dl, "自主运行"));
    assert(kui_ui::drawlist_has_text(dl, "先询问你"));
    assert(kui_ui::drawlist_has_text(dl, "读取文档与知识库"));
    assert(kui_ui::drawlist_has_text(dl, "执行资金扣款"));
    kui::set_ui_language(kui::UiLanguage.English);

    // Legacy `populate_default_dial` + `render(ui, ad)` overload compatibility
    var legacy_dial = kui_autonomy_dial::AutonomyDial {};
    kui_autonomy_dial::populate_default_dial(legacy_dial);
    let la, lq = legacy_dial.partition_counts();
    assert(la == 5 && lq == 1);
    ui.begin_frame(1280.0, 760.0);
    let legacy_el = kui_autonomy_dial::render(ui, legacy_dial);
    let legacy_root = kui_ui::div(ui).size_full().child(legacy_el);
    kui_ui::finish_frame(ui, dl, legacy_root.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "Sales agent"));

    // `demo(ui)` preview-slot isolation (slot 0 vs slot 1)
    var ui0 = kui_ui::Ui { .. };
    var ui1 = kui_ui::Ui { .. };
    kui::init(ui0);
    kui::init(ui1);
    ui0.preview_slot = 0;
    ui1.preview_slot = 1;
    ui0.reduced_motion = true;
    ui1.reduced_motion = true;

    demo_frame(ui0, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Sales agent"));
    let slot0_base = kui_ui::eid_hash("autonomy-dial");
    click_eid(ui0, kui_autonomy_dial::seg_level_eid(slot0_base, kui_autonomy_dial::AutonomyLevel.AlwaysAsk));
    demo_frame(ui0, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Nothing runs without asking"));

    // Slot 1 remains completely isolated at default FullAuto
    demo_frame(ui1, dl, 1280.0, 760.0);
    assert(!kui_ui::drawlist_has_text(dl, "Nothing runs without asking"));
    assert(kui_ui::drawlist_has_text(dl, "Read files and docs"));
}

fn main() {
    test_asks_first_obeys_levels_pins_and_red_lines();
    test_autonomy_dial_partitions_and_toggles_locks();
    test_custom_init_and_many_actions_no_mask_truncation();
    test_direct_touch_drag_scrub_and_pill_indicator();
    test_red_line_padlock_toast_and_expiry();
    test_visual_icons_detail_and_padlock_hover_visibility();
    test_animations_row_glide_and_reduced_motion();
    test_keyboard_navigation_and_aria_roles();
    test_loading_and_empty_states();
    test_responsive_viewports_localization_and_demo_isolation();
    print("autonomy_dial_test: PASS\n");
}
