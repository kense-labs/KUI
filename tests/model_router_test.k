// Comprehensive parity tests for KUI `model-router` (ModelRouter):
//   1. Direct port of Rust `model_router_computes_blended_cost_reverts_and_deploys_versions`,
//      exact `f64` blended cost precision, & typed `ModelRouterEvent`s (`PolicyEdited`, `Reverted`, `Deployed`)
//   2. Arbitrary unnormalized strategy weights (default 1.0, negative clamp, zero even split),
//      custom 2-model / 5-model / 4-strategy / 1-model routers, custom title/env/version/color/live_policy
//   3. Floating `196px` `Role.ListBox` fallback picker popover ABOVE fallback bar (zero layout jump),
//      option selection + auto-swap, click-outside & `Escape` dismiss, & instance-scoped `fb-sw` switch IDs
//   4. Floating auto-expiring `pro_timed_toast` on Deploy (zero layout shift, hover-pause, 2.60s auto-expiry)
//   5. Keyboard handlers (`Left`/`Right` cycle strategies, `Escape` close picker, `Return`/`Space` activation)
//      & focus isolation
//   6. Desktop (`1280x760`), `compact` (`420x760`, `< 440px`), and `ultra_narrow` (`360x760` & `340x760`, `< 380px`)
//      responsive layouts, zero horizontal overflow, exact Rust geometry (`max_w 492`, `flow_h 144`, `34` curve segs,
//      `rrow h=32` & `mx(-4)`, hover provider tag, bare `14px` brand artwork, card shadow, ARIA roles)
//   7. Spring animations (`pro_spring_f32` shares / hover spotlight `0.30` / fallback disabled `0.42`,
//      `pro_pill_indicator`, `pro_rolling_value`, `pro_check_draw`, `pro_phase`) & reduced motion
//      (`ui.reduced_motion` and `kui::disabled_motion()`)
//   8. Loading skeletons (`with_loading`), empty state (`with_empty` & 0 models + `"Load sample router"` CTA),
//      Dark theme, EN + ZH localization (`ui.chinese` & `UiLanguage.Chinese`), & `demo(ui)` slot isolation.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.model_router;

fn router_frame(
    mr: kui_model_router::ModelRouter&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = mr.render(ui);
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
    let el = kui_model_router::demo(ui);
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
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: 2.0, y: 2.0, .. }, "");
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

fn dl_has_text(dl: const kui_ui::DrawList&, needle: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < dl.texts.len {
        if kui_ui::text_slice(dl, dl.texts[idx]) == needle { return true; }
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

fn assert_no_horizontal_overflow(ui: const kui_ui::Ui&, viewport_w: f32) {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let nd .= ui.nodes[idx];
        if nd.layout_bounds.size.width > 0.0 && nd.layout_bounds.size.height > 0.0 {
            let right_edge = nd.layout_bounds.origin.x + nd.layout_bounds.size.width;
            assert(nd.layout_bounds.origin.x >= -6.0);
            assert(right_edge <= viewport_w + 6.0);
        }
        idx += 1;
    }
}

// 1. Direct port of Rust `model_router_computes_blended_cost_reverts_and_deploys_versions`
fn test_rust_unit_model_router_computes_blended_cost_reverts_and_deploys_versions() {
    kui::reset_theme();
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var mr = kui_model_router::new("test-model-router");
    assert(mr.id() == "test-model-router");
    assert(mr.title() == "Model router");
    assert(mr.environment() == "chat-prod");
    assert(mr.version() == 14);
    assert(!mr.has_unsaved_changes());
    assert(mr.models().len == 4);
    assert(mr.strategies().len == 3);

    // Exact f64 blended cost ordering and precision
    let bal_cost = mr.blended_cost_for("balanced");
    let cost_cost = mr.blended_cost_for("cost");
    let qual_cost = mr.blended_cost_for("quality");
    assert(cost_cost < bal_cost);
    assert(qual_cost > bal_cost);
    assert(abs(cost_cost - 0.002154) < 0.0000001);
    assert(abs(bal_cost - 0.004634) < 0.0000001);
    assert(abs(qual_cost - 0.008822) < 0.0000001);

    // Deploy when clean is a no-op returning false
    assert(!mr.deploy());
    assert(mr.version() == 14);
    assert(mr.events().len == 0);

    // Select cost -> dirty + PolicyEdited
    assert(mr.select_strategy("cost"));
    assert(mr.has_unsaved_changes());
    // Re-selecting same strategy or unknown strategy is a no-op
    assert(!mr.select_strategy("cost"));
    assert(!mr.select_strategy("nonexistent"));

    // Revert -> clean + Reverted
    assert(mr.revert());
    assert(!mr.has_unsaved_changes());
    assert(!mr.revert());

    // Select quality + swap fallback from="gpt" (when to is already "gpt")
    assert(mr.select_strategy("quality"));
    mr.set_fallback_models("gpt", "");
    assert(mr.draft_policy.fallback.from_model == "gpt");
    assert(mr.draft_policy.fallback.to_model == "opus");
    assert(mr.draft_policy.fallback.from_model != mr.draft_policy.fallback.to_model);

    // Selecting to="gpt" swaps again cleanly
    mr.set_fallback_models("", "gpt");
    assert(mr.draft_policy.fallback.from_model == "opus");
    assert(mr.draft_policy.fallback.to_model == "gpt");

    // Toggle fallback enabled
    assert(mr.set_fallback_enabled(false));
    assert(!mr.draft_policy.fallback.enabled);
    assert(!mr.set_fallback_enabled(false));

    // Deploy -> version increments to 15, clean, toast set, Deployed event emitted
    assert(mr.deploy());
    assert(mr.version() == 15);
    assert(!mr.has_unsaved_changes());
    assert(mr.has_toast);
    assert(mr.toast_msg == "Deployed Policy v15 to chat-prod");

    // Verify all typed events via drain_events()
    let evs = mr.drain_events();
    assert(evs.len == 7);
    let e0 = match evs[0] { PolicyEdited pe => pe.policy.strategy_id == "cost", _ => false };
    let e1 = match evs[1] { Reverted rv => rv.policy.strategy_id == "balanced", _ => false };
    let e2 = match evs[2] { PolicyEdited pe => pe.policy.strategy_id == "quality", _ => false };
    let e3 = match evs[3] { PolicyEdited pe => pe.policy.fallback.from_model == "gpt" && pe.policy.fallback.to_model == "opus", _ => false };
    let e4 = match evs[4] { PolicyEdited pe => pe.policy.fallback.from_model == "opus" && pe.policy.fallback.to_model == "gpt", _ => false };
    let e5 = match evs[5] { PolicyEdited pe => !pe.policy.fallback.enabled, _ => false };
    let e6 = match evs[6] { Deployed dp => dp.version == 15 && dp.policy.strategy_id == "quality" && !dp.policy.fallback.enabled, _ => false };
    assert(e0 && e1 && e2 && e3 && e4 && e5 && e6);
    assert(mr.events().len == 0);
}

// 2. Arbitrary unnormalized weights & custom 2-model, 5-model, 4-strategy, and 1-model routers
fn test_arbitrary_weights_and_custom_routers() {
    kui::reset_theme();
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    // 5-model, 4-strategy router with unnormalized weights, negative clamp, missing default 1.0, all-zero even split
    var five_models: kui_model_router::RouterModel[..16] = [];
    five_models.push(kui_model_router::model_new("m1", "Alpha Pro", "AlphaLabs", "claude", 1.80, 0.0100).with_color(kui_ui::rgb(0xef4444)));
    five_models.push(kui_model_router::model_new("m2", "Beta Fast", "BetaAI", "gpt", 0.90, 0.0040));
    five_models.push(kui_model_router::model_new("m3", "Gamma Mini", "GammaCorp", "gemini", 0.50, 0.0010));
    five_models.push(kui_model_router::model_new("m4", "Delta Nano", "DeltaOrg", "grok", 0.40, 0.0005));
    five_models.push(kui_model_router::model_new("m5", "Epsilon Edge", "EpsNet", "custom-brand", 0.30, 0.0025));

    var four_strats: kui_model_router::RouterStrategy[..12] = [];
    // Unnormalized: m1=2, m2=3, m3=4, m4=-5(clamped to 0), m5=missing(defaults to 1.0) => sum = 10 => [20, 30, 40, 0, 10]
    four_strats.push(
        kui_model_router::strategy_empty("unnorm", "Unnorm")
            .with_share("m1", 2.0)
            .with_share("m2", 3.0)
            .with_share("m3", 4.0)
            .with_share("m4", -5.0),
    );
    // All-zero weights -> even split 20% each
    four_strats.push(
        kui_model_router::strategy_empty("zeros", "Even")
            .with_share("m1", 0.0)
            .with_share("m2", 0.0)
            .with_share("m3", 0.0)
            .with_share("m4", 0.0)
            .with_share("m5", 0.0),
    );
    four_strats.push(
        kui_model_router::strategy_empty("heavy", "Heavy")
            .with_share("m1", 80.0)
            .with_share("m2", 5.0)
            .with_share("m3", 5.0)
            .with_share("m4", 5.0)
            .with_share("m5", 5.0),
    );
    four_strats.push(
        kui_model_router::strategy_empty("eco", "Eco")
            .with_share("m1", 1.0)
            .with_share("m2", 1.0)
            .with_share("m3", 1.0)
            .with_share("m4", 7.0)
            .with_share("m5", 0.0),
    );

    var mr5 = kui_model_router::new("custom-5m")
        .with_title("Edge gateway")
        .with_environment("eu-staging")
        .with_version(7)
        .with_models(five_models)
        .with_strategies(four_strats);

    assert(mr5.title() == "Edge gateway");
    assert(mr5.environment() == "eu-staging");
    assert(mr5.version() == 7);
    assert(mr5.live_policy.strategy_id == "unnorm");
    assert(!mr5.has_unsaved_changes());
    assert(mr5.draft_policy.fallback.from_model == "m1");
    assert(mr5.draft_policy.fallback.to_model == "m2");

    let sh_unnorm = mr5.normalized_shares("unnorm");
    assert(sh_unnorm.len == 5);
    assert(abs(sh_unnorm[0] - 20.0) < 0.01);
    assert(abs(sh_unnorm[1] - 30.0) < 0.01);
    assert(abs(sh_unnorm[2] - 40.0) < 0.01);
    assert(abs(sh_unnorm[3] - 0.0) < 0.01);
    assert(abs(sh_unnorm[4] - 10.0) < 0.01);

    // Blended cost: 0.20*0.01 + 0.30*0.004 + 0.40*0.001 + 0.0*0.0005 + 0.10*0.0025 = 0.00385
    assert(abs(mr5.blended_cost_for("unnorm") - 0.00385) < 0.000001);

    let sh_even = mr5.normalized_shares("zeros");
    assert(sh_even.len == 5);
    assert(abs(sh_even[0] - 20.0) < 0.01 && abs(sh_even[4] - 20.0) < 0.01);

    // Render 5-model, 4-strategy router and verify all 5 models + 4 tabs + custom env + dynamic flow_h (5*30+24 = 174)
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);
    router_frame(mr5, ui, dl, 1280.0, 760.0);
    assert(dl_has_text(dl, "Edge gateway"));
    assert(dl_has_text(dl, "eu-staging"));
    assert(dl_has_text(dl, "Alpha Pro"));
    assert(dl_has_text(dl, "Epsilon Edge"));
    assert(dl_has_text(dl, "Unnorm"));
    assert(dl_has_text(dl, "Eco"));
    assert(dl_has_text(dl, "Policy v7 · Live on eu-staging"));

    let base5 = kui_model_router::router_base_eid("custom-5m");
    let flow5_b = ui.bounds_of(kui_model_router::flow_stage_eid(base5));
    assert(abs(flow5_b.size.height - 174.0) < 0.5);

    // 2-model custom router with explicit live_policy
    var two_models: kui_model_router::RouterModel[..16] = [];
    two_models.push(kui_model_router::model_new("fast", "Fast 1", "FastCo", "gemini", 0.45, 0.0010));
    two_models.push(kui_model_router::model_new("smart", "Smart 2", "SmartCo", "claude", 1.95, 0.0090));
    var two_strats: kui_model_router::RouterStrategy[..12] = [];
    two_strats.push(kui_model_router::strategy_empty("a", "Speed").with_share("fast", 3.0).with_share("smart", 1.0));
    two_strats.push(kui_model_router::strategy_empty("b", "Depth").with_share("fast", 1.0).with_share("smart", 3.0));
    var mr2 = kui_model_router::new("custom-2m")
        .with_models(two_models)
        .with_strategies(two_strats)
        .with_live_policy(kui_model_router::policy_new("b", kui_model_router::fallback_rule_new(true, "smart", "fast")));
    assert(mr2.live_policy.strategy_id == "b");
    assert(mr2.draft_policy.fallback.from_model == "smart");
    assert(mr2.draft_policy.fallback.to_model == "fast");
    let sh2 = mr2.normalized_shares("a");
    assert(abs(sh2[0] - 75.0) < 0.01 && abs(sh2[1] - 25.0) < 0.01);
    router_frame(mr2, ui, dl, 1280.0, 760.0);
    // 2*30+24 = 84 -> clamped to min 96!
    let base2 = kui_model_router::router_base_eid("custom-2m");
    assert(abs(ui.bounds_of(kui_model_router::flow_stage_eid(base2)).size.height - 96.0) < 0.5);

    // 1-model router hides fallback bar cleanly
    var one_model: kui_model_router::RouterModel[..16] = [];
    one_model.push(kui_model_router::model_new("solo", "Solo Model", "SoloInc", "gpt", 0.80, 0.0030));
    var mr1 = kui_model_router::new("custom-1m").with_models(one_model);
    router_frame(mr1, ui, dl, 1280.0, 760.0);
    let base1 = kui_model_router::router_base_eid("custom-1m");
    assert(find_node_by_eid(ui, kui_model_router::fb_bar_eid(base1)) < 0);
}

// 3. Floating 196px fallback picker popover above bar, click-outside, Escape, & scoped switch IDs
fn test_floating_picker_popover_and_scoped_switches() {
    kui::reset_theme();
    kui::theme_global_mut().reduced_motion = true;
    defer { kui::theme_global_mut().reduced_motion = false; }
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var mr = kui_model_router::new("picker-router");
    let base = kui_model_router::router_base_eid("picker-router");
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);

    // Closed baseline
    router_frame(mr, ui, dl, 1280.0, 760.0);
    let fb_before = ui.bounds_of(kui_model_router::fb_bar_eid(base));
    let foot_before = ui.bounds_of(kui_model_router::mr_footer_eid(base));
    let card_before = ui.bounds_of(kui_model_router::card_frame_eid(base));
    assert(find_node_by_eid(ui, kui_model_router::fb_menu_eid(base)) < 0);

    // Click pick-from -> floating 196px Role.ListBox popover opens ABOVE fallback bar with ZERO layout jump!
    click_eid(ui, kui_model_router::pick_from_eid(base));
    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert(mr.open_picker == kui_model_router::OpenPicker.From);

    let menu_idx = find_node_by_eid(ui, kui_model_router::fb_menu_eid(base));
    assert(menu_idx >= 0);
    assert(ui.nodes[menu_idx].style.role == kgpui::Role.ListBox);
    assert(ui.nodes[menu_idx].style.has_shadow);

    let menu_b = ui.bounds_of(kui_model_router::fb_menu_eid(base));
    let fb_open = ui.bounds_of(kui_model_router::fb_bar_eid(base));
    let foot_open = ui.bounds_of(kui_model_router::mr_footer_eid(base));
    let card_open = ui.bounds_of(kui_model_router::card_frame_eid(base));

    // Exact width 196px, positioned STRICTLY ABOVE fallback bar, ZERO layout jump!
    assert(abs(menu_b.size.width - 196.0) < 0.5);
    assert(menu_b.origin.y + menu_b.size.height <= fb_open.origin.y + 0.5);
    assert(abs(fb_open.origin.y - fb_before.origin.y) < 0.1);
    assert(abs(foot_open.origin.y - foot_before.origin.y) < 0.1);
    assert(abs(card_open.size.height - card_before.size.height) < 0.1);

    // Option role is ListBoxOption & selected matches "opus"
    let opus_opt_idx = find_node_by_eid(ui, kui_model_router::fb_opt_eid(base, "opus"));
    let flash_opt_idx = find_node_by_eid(ui, kui_model_router::fb_opt_eid(base, "flash"));
    assert(opus_opt_idx >= 0 && flash_opt_idx >= 0);
    assert(ui.nodes[opus_opt_idx].style.role == kgpui::Role.ListBoxOption);
    assert(ui.nodes[opus_opt_idx].style.selected);
    assert(!ui.nodes[flash_opt_idx].style.selected);

    // Clicking pick-from while already open toggles it closed
    click_eid(ui, kui_model_router::pick_from_eid(base));
    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert(mr.open_picker == kui_model_router::OpenPicker.None);

    // Re-open From picker, verify clicking inside menu padding (not outside) keeps it open
    click_eid(ui, kui_model_router::pick_from_eid(base));
    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert(mr.open_picker == kui_model_router::OpenPicker.From);
    let menu_pad_b = ui.bounds_of(kui_model_router::fb_menu_eid(base));
    click_at(ui, menu_pad_b.origin.x + 1.5, menu_pad_b.origin.y + 1.5);
    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert(mr.open_picker == kui_model_router::OpenPicker.From);

    // Clicking option "gpt" selects it as `from` and auto-swaps `to` to "opus", then closes popover
    click_eid(ui, kui_model_router::fb_opt_eid(base, "gpt"));
    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert(mr.open_picker == kui_model_router::OpenPicker.None);
    assert(mr.draft_policy.fallback.from_model == "gpt");
    assert(mr.draft_policy.fallback.to_model == "opus");
    assert(mr.has_unsaved_changes());

    // Open To picker, click outside at (12, 12) -> dismisses cleanly!
    click_eid(ui, kui_model_router::pick_to_eid(base));
    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert(mr.open_picker == kui_model_router::OpenPicker.To);
    click_at(ui, 12.0, 12.0);
    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert(mr.open_picker == kui_model_router::OpenPicker.None);
    assert(find_node_by_eid(ui, kui_model_router::fb_menu_eid(base)) < 0);

    // Open From picker again, press Escape -> dismisses cleanly!
    click_eid(ui, kui_model_router::pick_from_eid(base));
    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert(mr.open_picker == kui_model_router::OpenPicker.From);
    press_key(ui, "Escape");
    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert(mr.open_picker == kui_model_router::OpenPicker.None);

    // Scoped switch IDs: two independent ModelRouter instances never collide!
    var mr_a = kui_model_router::new("router-alpha");
    var mr_b = kui_model_router::new("router-beta");
    let base_a = kui_model_router::router_base_eid("router-alpha");
    let base_b = kui_model_router::router_base_eid("router-beta");
    assert(kui_model_router::fb_sw_eid(base_a) != kui_model_router::fb_sw_eid(base_b));

    var ui2 = kui_ui::Ui { .. };
    var dl2 = kui_ui::DrawList { .. };
    kui::init(ui2);
    ui2.begin_frame(1280.0, 760.0);
    let dual = kui_ui::div(ui2).size_full().flex_row().gap(16.0).child(mr_a.render(ui2)).child(mr_b.render(ui2));
    kui_ui::finish_frame(ui2, dl2, dual.idx);
    ui2.clear_events();

    click_eid(ui2, kui_model_router::fb_sw_eid(base_a));
    kui_ui::dispatch_events(ui2);
    ui2.begin_frame(1280.0, 760.0);
    let dual2 = kui_ui::div(ui2).size_full().flex_row().gap(16.0).child(mr_a.render(ui2)).child(mr_b.render(ui2));
    kui_ui::finish_frame(ui2, dl2, dual2.idx);
    ui2.clear_events();

    assert(!mr_a.draft_policy.fallback.enabled);
    assert(mr_b.draft_policy.fallback.enabled);
}

// 4. Floating auto-expiring Deploy toast (zero layout shift, hover-pause, auto-expiry)
fn test_deploy_floating_toast_auto_expiry() {
    kui::reset_theme();
    kui_ui::set_test_clock(true, 200.0);
    defer kui_ui::set_test_clock(false);

    var mr = kui_model_router::new("toast-router").with_environment("us-prod");
    let base = kui_model_router::router_base_eid("toast-router");
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);

    router_frame(mr, ui, dl, 1280.0, 760.0);
    let card_h_before = ui.bounds_of(kui_model_router::card_frame_eid(base)).size.height;

    // Click Cost tab -> Deploy policy button becomes active
    click_eid(ui, kui_model_router::stab_eid(base, "cost"));
    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert(mr.has_unsaved_changes());
    assert(dl_has_text(dl, "Unsaved changes · Policy v14"));
    assert(dl_has_text(dl, "Revert"));

    // Click Deploy policy -> floating toast fades in over 0.22s with ZERO card height change!
    click_eid(ui, kui_model_router::deploy_btn_eid(base));
    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert(mr.version() == 15);
    assert(!mr.has_unsaved_changes());
    assert(dl_has_text(dl, "Policy v15 · Live on us-prod"));
    let card_h_toast = ui.bounds_of(kui_model_router::card_frame_eid(base)).size.height;
    assert(abs(card_h_toast - card_h_before) < 0.5);

    // Advance 0.25s so toast completes entry fade-in -> toast text visible & still zero layout shift
    kui_ui::advance_test_clock(0.25);
    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert(dl_has_text(dl, "Deployed Policy v15 to us-prod"));
    assert(abs(ui.bounds_of(kui_model_router::card_frame_eid(base)).size.height - card_h_before) < 0.5);

    // Still visible at +1.50s (total 1.75s < 2.60s)
    kui_ui::advance_test_clock(1.50);
    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert(dl_has_text(dl, "Deployed Policy v15 to us-prod"));

    // Hovering pauses auto-expiry even past 2.60s
    hover_eid(ui, kui_model_router::toast_eid(base));
    router_frame(mr, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(2.00);
    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert(dl_has_text(dl, "Deployed Policy v15 to us-prod"));

    // Moving mouse away and advancing past remaining ~0.85s auto-dismisses the toast!
    move_away(ui);
    router_frame(mr, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(1.10);
    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert(!dl_has_text(dl, "Deployed Policy v15 to us-prod"));
}

// 5. Keyboard navigation (`Left`, `Right`, `Escape`, `Return`, `Space`) & focus isolation
fn test_keyboard_navigation_and_activation() {
    kui::reset_theme();
    kui::theme_global_mut().reduced_motion = true;
    defer { kui::theme_global_mut().reduced_motion = false; }
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var mr = kui_model_router::new("kbd-router");
    let base = kui_model_router::router_base_eid("kbd-router");
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);

    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert(mr.draft_policy.strategy_id == "balanced");

    // Focus isolation: unfocused router ignores Left/Right
    press_key(ui, "Right");
    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert(mr.draft_policy.strategy_id == "balanced");

    // Focus router root -> Right cycles Balanced -> Quality -> Cost -> Balanced
    ui.set_focus(base, true);
    press_key(ui, "Right");
    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert(mr.draft_policy.strategy_id == "quality");

    press_key(ui, "Right");
    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert(mr.draft_policy.strategy_id == "cost");

    press_key(ui, "Left");
    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert(mr.draft_policy.strategy_id == "quality");

    // Focusing active strategy tab and pressing Left moves both strategy & focus to Balanced
    ui.set_focus(kui_model_router::stab_eid(base, "quality"), true);
    press_key(ui, "Left");
    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert(mr.draft_policy.strategy_id == "balanced");
    assert(ui.focused_eid == kui_model_router::stab_eid(base, "balanced"));

    // Return / Space activates focused fallback switch
    ui.set_focus(kui_model_router::fb_sw_eid(base), true);
    press_key(ui, "Space");
    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert(!mr.draft_policy.fallback.enabled);

    // Return on focused pick-from opens popover; Left/Right do NOT cycle strategies while picker is open!
    ui.set_focus(kui_model_router::pick_from_eid(base), true);
    press_key(ui, "Return");
    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert(mr.open_picker == kui_model_router::OpenPicker.From);

    press_key(ui, "Right");
    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert(mr.draft_policy.strategy_id == "balanced");
    assert(mr.open_picker == kui_model_router::OpenPicker.From);

    // Escape closes picker
    press_key(ui, "Escape");
    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert(mr.open_picker == kui_model_router::OpenPicker.None);

    // Return on focused Revert button reverts draft cleanly
    ui.set_focus(kui_model_router::revert_btn_eid(base), true);
    press_key(ui, "Return");
    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert(!mr.has_unsaved_changes());
    assert(mr.draft_policy.fallback.enabled);
}

// 6. Desktop (1280x760), compact (420x760), ultra_narrow (360x760 & 340x760) + Rust geometry & hover provider
fn test_responsive_breakpoints_geometry_and_hover_provider() {
    kui::reset_theme();
    kui::theme_global_mut().reduced_motion = true;
    defer { kui::theme_global_mut().reduced_motion = false; }
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    // Verify exact 34-segment (35-point) curve sampler
    let curve = kui_model_router::sample_route_curve(6.0, 72.0, 80.0, 170.0, 290.0, 27.0);
    assert(curve.len == 35);
    assert(abs(curve[0].x - 6.0) < 0.01 && abs(curve[0].y - 72.0) < 0.01);
    assert(abs(curve[34].x - 290.0) < 0.01 && abs(curve[34].y - 27.0) < 0.01);

    var mr = kui_model_router::new("resp-router");
    let base = kui_model_router::router_base_eid("resp-router");
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);

    // --- Desktop (1280x760) ---
    router_frame(mr, ui, dl, 1280.0, 760.0);
    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert_no_horizontal_overflow(ui, 1280.0);

    let card_idx = find_node_by_eid(ui, kui_model_router::card_frame_eid(base));
    let root_idx = find_node_by_eid(ui, base);
    let tbl_idx = find_node_by_eid(ui, kui_model_router::routes_tbl_eid(base));
    let head_idx = find_node_by_eid(ui, kui_model_router::r_head_eid(base));
    let opus_row_idx = find_node_by_eid(ui, kui_model_router::rrow_eid(base, "opus"));
    let tabs_idx = find_node_by_eid(ui, kui_model_router::strat_tabs_eid(base));
    let foot_idx = find_node_by_eid(ui, kui_model_router::mr_footer_eid(base));
    assert(card_idx >= 0 && root_idx >= 0 && tbl_idx >= 0 && head_idx >= 0 && opus_row_idx >= 0 && tabs_idx >= 0 && foot_idx >= 0);

    // Exact ARIA roles & card geometry
    assert(ui.nodes[root_idx].style.role == kgpui::Role.Group);
    assert(ui.nodes[tabs_idx].style.role == kgpui::Role.TabList);
    assert(ui.nodes[tbl_idx].style.role == kgpui::Role.Table);
    assert(ui.nodes[head_idx].style.role == kgpui::Role.Row);
    assert(ui.nodes[opus_row_idx].style.role == kgpui::Role.Row);
    assert(ui.nodes[foot_idx].style.role == kgpui::Role.Status);

    // No outer max_h/overflow scroll clip!
    assert(ui.nodes[root_idx].style.overflow_y != kui_ui::Overflow.Scroll);
    assert(ui.nodes[card_idx].style.has_shadow);
    assert(abs(ui.bounds_of(kui_model_router::card_frame_eid(base)).size.width - 492.0) < 0.5);
    assert(abs(ui.bounds_of(kui_model_router::flow_stage_eid(base)).size.height - 144.0) < 0.5);

    // Table row h=32 and mx(-4) symmetrical bleed vs header
    let head_b = ui.bounds_of(kui_model_router::r_head_eid(base));
    let row_b = ui.bounds_of(kui_model_router::rrow_eid(base, "opus"));
    assert(abs(row_b.size.height - 32.0) < 0.5);
    assert(abs((head_b.origin.x - row_b.origin.x) - 4.0) < 0.5);
    assert(abs((row_b.size.width - head_b.size.width) - 8.0) < 0.5);

    // Ribbon label width on desktop = 150px
    let flbl_b = ui.bounds_of(kui_model_router::flbl_eid(base, "opus"));
    assert(abs(flbl_b.size.width - 150.0) < 0.5);

    // Desktop shows p95 column, default blended cost "$0.0046", horizontal summary row, bare 14px artwork, and NOT provider tag until hovered
    assert(dl_has_text(dl, "p95"));
    assert(dl_has_text(dl, "2.16 s"));
    assert(dl_has_text(dl, "$0.0046"));
    assert(!dl_has_text(dl, "Anthropic"));

    // Verify bare 14px brand artwork (direct SVG node inside flbl-opus, NOT wrapped in a bordered 16px tile)
    let flbl_opus_idx = find_node_by_eid(ui, kui_model_router::flbl_eid(base, "opus"));
    assert(flbl_opus_idx >= 0);
    let first_flbl_child = ui.nodes[flbl_opus_idx].first_child;
    assert(first_flbl_child >= 0);
    assert(ui.nodes[first_flbl_child].payload == kui_ui::NodePayloadKind.Svg);
    assert(abs(ui.nodes[first_flbl_child].layout_bounds.size.width - 14.0) < 0.5);

    // Desktop summary row is horizontal: strategy tabs sit to the right of blended cost on same band
    let desktop_tabs_b = ui.bounds_of(kui_model_router::strat_tabs_eid(base));
    let desktop_card_b = ui.bounds_of(kui_model_router::card_frame_eid(base));
    assert(desktop_tabs_b.origin.x > desktop_card_b.origin.x + 160.0);

    // Hover Opus row -> provider tag "Anthropic" appears!
    hover_eid(ui, kui_model_router::rrow_eid(base, "opus"));
    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert(dl_has_text(dl, "Anthropic"));
    let gpt_row_i = find_node_by_eid(ui, kui_model_router::rrow_eid(base, "gpt"));
    assert(abs(ui.nodes[gpt_row_i].style.opacity - 0.30) < 0.02);

    // Hover GPT ribbon label (`flbl-gpt`) -> reveals "OpenAI" provider tag & dims Opus row!
    hover_eid(ui, kui_model_router::flbl_eid(base, "gpt"));
    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert(dl_has_text(dl, "OpenAI"));
    let opus_dim_i = find_node_by_eid(ui, kui_model_router::rrow_eid(base, "opus"));
    assert(abs(ui.nodes[opus_dim_i].style.opacity - 0.30) < 0.02);

    // --- Compact breakpoint (420x760, card_w < 440, >= 380) ---
    router_frame(mr, ui, dl, 420.0, 760.0);
    router_frame(mr, ui, dl, 420.0, 760.0);
    assert_no_horizontal_overflow(ui, 420.0);
    // Summary row stacks vertically: strategy tabs sit near left edge of card, below cost readout!
    let compact_tabs_b = ui.bounds_of(kui_model_router::strat_tabs_eid(base));
    let compact_card_b = ui.bounds_of(kui_model_router::card_frame_eid(base));
    assert(compact_tabs_b.origin.x < compact_card_b.origin.x + 40.0);
    assert(compact_tabs_b.origin.y > desktop_tabs_b.origin.y + 20.0);
    // p95 column & hover provider tag hidden; ribbon label stays 150px; picker still shows model name
    assert(!dl_has_text(dl, "p95"));
    assert(!dl_has_text(dl, "2.16 s"));
    assert(!dl_has_text(dl, "OpenAI"));
    assert(abs(ui.bounds_of(kui_model_router::flbl_eid(base, "opus")).size.width - 150.0) < 0.5);
    let pick_from_compact = ui.bounds_of(kui_model_router::pick_from_eid(base));
    assert(pick_from_compact.size.width > 70.0);

    // --- Ultra-narrow breakpoint (360x760, card_w < 380) ---
    move_away(ui);
    router_frame(mr, ui, dl, 360.0, 760.0);
    router_frame(mr, ui, dl, 360.0, 760.0);
    assert_no_horizontal_overflow(ui, 360.0);
    assert(!dl_has_text(dl, "p95"));
    // label_col_w shrinks to 118px and picker buttons hide model names!
    assert(abs(ui.bounds_of(kui_model_router::flbl_eid(base, "opus")).size.width - 118.0) < 0.5);
    let pick_from_ultra = ui.bounds_of(kui_model_router::pick_from_eid(base));
    assert(pick_from_ultra.size.width < 58.0);

    // --- Very narrow mobile (340x760) + open floating picker: zero horizontal overflow! ---
    router_frame(mr, ui, dl, 340.0, 760.0);
    router_frame(mr, ui, dl, 340.0, 760.0);
    assert_no_horizontal_overflow(ui, 340.0);
    click_eid(ui, kui_model_router::pick_from_eid(base));
    router_frame(mr, ui, dl, 340.0, 760.0);
    assert_no_horizontal_overflow(ui, 340.0);
}

// 7. Smooth springs (`pro_spring_f32`), rolling numbers, `pro_pill_indicator`, & reduced motion
fn test_animations_and_reduced_motion() {
    kui::reset_theme();
    kui_ui::set_test_clock(true, 50.0);
    defer kui_ui::set_test_clock(false);

    var mr = kui_model_router::new("anim-router");
    let base = kui_model_router::router_base_eid("anim-router");
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);

    // Frame 1: motion active -> requests RAF for traveling light streaks
    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);
    let verts_animated = dl.vertices.len;
    assert(verts_animated > 200);

    // Hover Opus -> mid-flight spring opacity on GPT is strictly between 0.30 and 1.0!
    hover_eid(ui, kui_model_router::rrow_eid(base, "opus"));
    kui_ui::advance_test_clock(0.06);
    router_frame(mr, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.06);
    router_frame(mr, ui, dl, 1280.0, 760.0);
    let gpt_mid = find_node_by_eid(ui, kui_model_router::rrow_eid(base, "gpt"));
    assert(gpt_mid >= 0);
    let mid_op = ui.nodes[gpt_mid].style.opacity;
    assert(mid_op > 0.31 && mid_op < 0.99);

    // After settling (0.50s), opacity converges to 0.30
    kui_ui::advance_test_clock(0.50);
    router_frame(mr, ui, dl, 1280.0, 760.0);
    let gpt_end = find_node_by_eid(ui, kui_model_router::rrow_eid(base, "gpt"));
    assert(abs(ui.nodes[gpt_end].style.opacity - 0.30) < 0.02);

    // Disable fallback -> fallback controls opacity springs smoothly toward 0.42
    move_away(ui);
    click_eid(ui, kui_model_router::fb_sw_eid(base));
    kui_ui::advance_test_clock(0.05);
    router_frame(mr, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.05);
    router_frame(mr, ui, dl, 1280.0, 760.0);
    let fb_op_mid = kui::pro_spring_f32(ui, kui_model_router::fb_on_op_eid(base), 0.42, 0.20);
    assert(fb_op_mid > 0.43 && fb_op_mid < 0.99);

    // Switch to Cost -> sliding pro_pill_indicator, rolling delta badge & blended cost animate smoothly
    let cost_tab_x = ui.bounds_of(kui_model_router::stab_eid(base, "cost")).origin.x;
    let bal_tab_x = ui.bounds_of(kui_model_router::stab_eid(base, "balanced")).origin.x;
    assert(cost_tab_x < bal_tab_x);
    click_eid(ui, kui_model_router::stab_eid(base, "cost"));
    kui_ui::advance_test_clock(0.08);
    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert(dl_has_text_containing(dl, "% vs live"));
    let tabs_mid_idx = find_node_by_eid(ui, kui_model_router::strat_tabs_eid(base));
    let pill_mid_idx = ui.nodes[tabs_mid_idx].first_child;
    assert(pill_mid_idx >= 0);
    let pill_mid_x = ui.nodes[pill_mid_idx].layout_bounds.origin.x;
    assert(pill_mid_x >= cost_tab_x - 0.5 && pill_mid_x <= bal_tab_x + 0.5);

    kui_ui::advance_test_clock(0.50);
    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert(dl_has_text(dl, "-54% vs live"));
    assert(dl_has_text(dl, "$0.0022"));
    let tabs_end_idx = find_node_by_eid(ui, kui_model_router::strat_tabs_eid(base));
    let pill_end_idx = ui.nodes[tabs_end_idx].first_child;
    assert(abs(ui.nodes[pill_end_idx].layout_bounds.origin.x - cost_tab_x) < 1.0);

    // Compare vertex count in identical settled Cost state: animated (with streaks) vs reduced_motion (no streaks)
    let verts_cost_animated = dl.vertices.len;
    assert(verts_cost_animated > 200);

    // Reduced motion via ui.reduced_motion: snaps immediately & omits traveling streaks & stops RAF once settled!
    ui.reduced_motion = true;
    kui_ui::advance_test_clock(0.60);
    router_frame(mr, ui, dl, 1280.0, 760.0);
    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);
    let verts_reduced = dl.vertices.len;
    assert(verts_reduced < verts_cost_animated);

    // Reduced motion via kui::disabled_motion()
    ui.reduced_motion = false;
    kui::theme_global_mut().reduced_motion = true;
    defer { kui::theme_global_mut().reduced_motion = false; }
    router_frame(mr, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);
}

// 8. Loading skeletons, empty state + "Load sample router" CTA, Dark mode, EN/ZH, & `demo(ui)` isolation
fn test_loading_empty_localization_and_demo_isolation() {
    kui::reset_theme();
    kui_ui::set_test_clock(true, 100.0);
    defer {
        kui::reset_theme();
        kui::set_ui_language(kui::UiLanguage.English);
        kui_ui::set_test_clock(false);
    }

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);

    // Loading state
    var mr_load = kui_model_router::new("load-router").with_loading(true);
    let base_l = kui_model_router::router_base_eid("load-router");
    router_frame(mr_load, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_model_router::loading_eid(base_l)) >= 0);
    assert(ui.needs_redraw);
    assert(!dl_has_text(dl, "Model router"));

    // Empty state + "Load sample router" CTA restores default 4 models immediately
    var mr_emp = kui_model_router::new("empty-router").with_empty(true);
    let base_e = kui_model_router::router_base_eid("empty-router");
    router_frame(mr_emp, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_model_router::empty_eid(base_e)) >= 0);
    assert(dl_has_text(dl, "No models to route to"));
    assert(dl_has_text(dl, "Load sample router"));

    click_eid(ui, kui_model_router::restore_mr_eid(base_e));
    router_frame(mr_emp, ui, dl, 1280.0, 760.0);
    assert(!mr_emp.empty);
    assert(mr_emp.models().len == 4);
    assert(dl_has_text(dl, "Model router"));
    assert(dl_has_text(dl, "Claude Opus 5.5"));

    // Chinese localization via `kui::set_ui_language(UiLanguage.Chinese)` + Dark theme
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::sync_theme_to_ui(ui);
    kui::set_ui_language(kui::UiLanguage.Chinese);
    router_frame(mr_emp, ui, dl, 1280.0, 760.0);
    assert(dl_has_text(dl, "模型流量路由器"));
    assert(dl_has_text(dl, "混合推理成本"));
    assert(dl_has_text(dl, "当前线上策略"));
    assert(dl_has_text(dl, "成本优先"));
    assert(dl_has_text(dl, "均衡"));
    assert(dl_has_text(dl, "质量优先"));
    assert(dl_has_text(dl, "路由分布"));
    assert(dl_has_text(dl, "流量占比"));
    assert(dl_has_text(dl, "自动回退"));
    assert(dl_has_text(dl, "发布策略"));
    assert(dl_has_text(dl, "策略 v14 · 已在 chat-prod 生效"));

    // Switch strategy & deploy in ZH -> Chinese delta badge & Chinese toast!
    click_eid(ui, kui_model_router::stab_eid(base_e, "quality"));
    kui_ui::advance_test_clock(0.50);
    router_frame(mr_emp, ui, dl, 1280.0, 760.0);
    assert(dl_has_text(dl, "+90% 对比线上"));
    assert(dl_has_text(dl, "有未发布更改 · 对比 v14"));
    assert(dl_has_text(dl, "还原"));
    click_eid(ui, kui_model_router::deploy_btn_eid(base_e));
    router_frame(mr_emp, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.25);
    router_frame(mr_emp, ui, dl, 1280.0, 760.0);
    assert(dl_has_text(dl, "已发布策略 v15 至 chat-prod"));

    // Also verify `ui.chinese = true` when global UiLanguage is English
    kui::set_ui_language(kui::UiLanguage.English);
    var mr_zh_emp = kui_model_router::new("zh-empty").with_empty(true);
    ui.chinese = true;
    router_frame(mr_zh_emp, ui, dl, 1280.0, 760.0);
    assert(dl_has_text(dl, "暂无可路由模型"));
    assert(dl_has_text(dl, "加载示例路由"));

    // Session-isolated `demo(ui)` across preview slots
    kui::reset_theme();
    var ui_s1 = kui_ui::Ui { .. };
    var ui_s2 = kui_ui::Ui { .. };
    var dl_s = kui_ui::DrawList { .. };
    kui::init(ui_s1);
    kui::init(ui_s2);
    ui_s1.preview_slot = 1;
    ui_s2.preview_slot = 2;
    ui_s1.reduced_motion = true;
    ui_s2.reduced_motion = true;

    demo_frame(ui_s1, dl_s, 1280.0, 760.0);
    demo_frame(ui_s2, dl_s, 1280.0, 760.0);

    let b1 = kui_model_router::router_base_eid("model-router-1");
    click_eid(ui_s1, kui_model_router::stab_eid(b1, "cost"));
    demo_frame(ui_s1, dl_s, 1280.0, 760.0);
    assert(dl_has_text(dl_s, "Unsaved changes · Policy v14"));

    // Slot 2 remains cleanly at Live policy v14!
    demo_frame(ui_s2, dl_s, 1280.0, 760.0);
    assert(dl_has_text(dl_s, "Policy v14 · Live on chat-prod"));
}
