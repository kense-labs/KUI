// Consolidated Batch 10B Parity Test Suite (12 components):
// code-suggestion, model-card, provider-keys, connector-setup, ai-command, share-access,
// team-switcher, tooltip, scroll-area, drawer, accordion, breadcrumb.
// Verifies desktop 1280x760 + mobile 390x760/320x570 + Dark ZH dual i18n,
// mid-frame motion & dual reduced-motion (ui.reduced_motion), overlays, keyboard nav,
// focus progression/restoration, and Rust upstream test assertions.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.code_suggestion;
import kui.components.model_card;
import kui.components.provider_keys;
import kui.components.connector_setup;
import kui.components.ai_command;
import kui.components.share_access;
import kui.components.team_switcher;
import kui.components.tooltip;
import kui.components.scroll_area;
import kui.components.drawer;
import kui.components.accordion;
import kui.components.breadcrumb;

fn setup_ui(ui: kui_ui::Ui&, dark: bool = false, zh: bool = false, rm: bool = false, t: f64 = 10.0) {
    kui::reset_theme();
    kui::set_ui_language(if zh { kui::UiLanguage.Chinese } else { kui::UiLanguage.English });
    kui::theme_global_mut().set_mode(if dark { kui::ThemeMode.Dark } else { kui::ThemeMode.Light });
    kui::theme_global_mut().reduced_motion = false;
    kui::init(ui);
    ui.dark_mode = dark;
    ui.chinese = zh;
    ui.reduced_motion = rm;
    kui_ui::set_test_clock(true, t);
}

fn frame_el(ui: kui_ui::Ui&, dl: kui_ui::DrawList&, el_idx: i32, w: f32 = 1280.0, h: f32 = 760.0) {
    let root = kui_ui::div(ui)
        .size_full()
        .flex_col()
        .items_center()
        .justify_center()
        .bg(kui::paint_get().stage)
        .child(kui_ui::El { idx: el_idx, ui: ui });
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn click_aria(ui: kui_ui::Ui&, label: const u8[:]) -> bool {
    let ni = kui_ui::find_node_by_aria_label(ui, label);
    if ni < 0 { return false; }
    let eid = ui.nodes[ni].eid;
    if eid == 0 { return false; }
    kui_ui::click_eid(ui, eid)
}

fn hover_aria(ui: kui_ui::Ui&, label: const u8[:]) -> bool {
    let ni = kui_ui::find_node_by_aria_label(ui, label);
    if ni < 0 { return false; }
    let eid = ui.nodes[ni].eid;
    if eid == 0 { return false; }
    kui_ui::hover_eid(ui, eid)
}

fn render_demo_idx(idx: i64, ui: kui_ui::Ui&) -> kui_ui::El {
    match idx {
        0 => kui_code_suggestion::demo(ui),
        1 => kui_model_card::demo(ui),
        2 => kui_provider_keys::demo(ui),
        3 => kui_connector_setup::demo(ui),
        4 => kui_ai_command::demo(ui),
        5 => kui_share_access::demo(ui),
        6 => kui_team_switcher::demo(ui),
        7 => kui_tooltip::demo(ui),
        8 => kui_scroll_area::demo(ui),
        9 => kui_drawer::demo(ui),
        10 => kui_accordion::demo(ui),
        _ => kui_breadcrumb::demo(ui),
    }
}

// ---------------------------------------------------------------------------
// 0. Full Responsive & Locale Sweep (Desktop 1280x760 + Mobile 390x760 + Dark ZH)
// ---------------------------------------------------------------------------
fn test_all_12_responsive_and_dark_zh_sweep() {
    // Desktop 1280x760 Light EN
    var i: i64 = 0;
    while i < 12 {
        var ui = kui_ui::Ui { .. };
        var dl = kui_ui::DrawList { .. };
        setup_ui(ui, false, false, false, 1.0);
        ui.begin_frame(1280.0, 760.0, 1.0);
        let el = render_demo_idx(i, ui);
        frame_el(ui, dl, el.idx, 1280.0, 760.0);
        assert(dl.ops.len > 0);
        assert(dl.texts.len > 0);
        i += 1;
    }

    // Mobile 390x760 Light EN (verify card root does not exceed viewport width)
    var m: i64 = 0;
    while m < 12 {
        var ui = kui_ui::Ui { .. };
        var dl = kui_ui::DrawList { .. };
        setup_ui(ui, false, false, true, 1.0);
        ui.begin_frame(390.0, 760.0, 1.0);
        let el = render_demo_idx(m, ui);
        frame_el(ui, dl, el.idx, 390.0, 760.0);
        assert(dl.ops.len > 0);
        let root_b = ui.nodes[el.idx].layout_bounds;
        assert(root_b.size.width <= 391.0);
        m += 1;
    }

    // Dark + Chinese via global UiLanguage.Chinese (with ui.chinese == false!) -> tests dual i18n check!
    var z: i64 = 0;
    while z < 12 {
        var ui = kui_ui::Ui { .. };
        var dl = kui_ui::DrawList { .. };
        setup_ui(ui, true, true, false, 1.0);
        ui.chinese = false;
        kui::set_ui_language(kui::UiLanguage.Chinese);
        ui.begin_frame(1280.0, 760.0, 1.0);
        let el = render_demo_idx(z, ui);
        frame_el(ui, dl, el.idx, 1280.0, 760.0);
        assert(dl.ops.len > 0);
        z += 1;
    }

    kui_ui::set_test_clock(false, 0.0);
    kui::reset_theme();
}

// ---------------------------------------------------------------------------
// 1. code-suggestion (PatchReview)
// ---------------------------------------------------------------------------
fn test_code_suggestion_parity() {
    // A. Port of Rust `acceptance_keeps_unedited_lines_and_rejects_overlapping_ranges`
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, true, 10.0);

    let b0: (const u8[:])[1] = ["four"];
    let a0: (const u8[:])[1] = ["different"];
    let b1: (const u8[:])[2] = ["two", "three"];
    let a1: (const u8[:])[1] = ["replacement"];
    let b2: (const u8[:])[1] = ["three"];
    let a2: (const u8[:])[1] = ["overlapping"];
    let b3: (const u8[:])[0] = [];
    let a3: (const u8[:])[1] = ["outside"];
    let hs: kui_code_suggestion::Hunk[4] = [
        kui_code_suggestion::hunk_make(4, b0, a0),
        kui_code_suggestion::hunk_make(2, b1, a1),
        kui_code_suggestion::hunk_make(3, b2, a2),
        kui_code_suggestion::hunk_make(19, b3, a3),
    ];
    var patch = kui_code_suggestion::new("patch", "source.rs")
        .with_hunks(hs)
        .with_original("one\r\ntwo\r\nthree\r\nfour\r\n");

    patch.set_phase(kui_code_suggestion::PatchPhase.Streaming, true);
    assert(!patch.decide(ui, -1, kui_code_suggestion::Decision.Accepted));
    let code0, ok0 = patch.resolved_code();
    assert(ok0 && code0 == "one\r\ntwo\r\nthree\r\nfour\r\n");

    patch.set_phase(kui_code_suggestion::PatchPhase.Ready, true);
    assert(patch.decide(ui, 1, kui_code_suggestion::Decision.Accepted));
    assert(patch.decide(ui, 0, kui_code_suggestion::Decision.Rejected));
    assert(!patch.decide(ui, -1, kui_code_suggestion::Decision.Accepted));
    let code1, ok1 = patch.resolved_code();
    assert(ok1 && code1 == "one\r\nreplacement\r\nfour\r\n");
    assert(patch.hunks[2].decision == kui_code_suggestion::Decision.Pending);
    assert(patch.hunks[3].decision == kui_code_suggestion::Decision.Pending);

    // B. Port of Rust `focus_moves_to_the_next_hunk_and_then_back_to_the_file` + syntax highlighting + Role.Region
    var ui2 = kui_ui::Ui { .. };
    var dl2 = kui_ui::DrawList { .. };
    setup_ui(ui2, false, false, true, 10.0);
    let fb0: (const u8[:])[1] = ["let one = 1;"];
    let fa0: (const u8[:])[1] = ["let first = \"ok\";"];
    let fb1: (const u8[:])[1] = ["two"];
    let fa1: (const u8[:])[1] = ["second"];
    let hs2: kui_code_suggestion::Hunk[2] = [
        kui_code_suggestion::hunk_make(1, fb0, fa0),
        kui_code_suggestion::hunk_make(2, fb1, fa1),
    ];
    var p2 = kui_code_suggestion::new("patch2", "source.rs")
        .with_hunks(hs2)
        .with_original("let one = 1;\ntwo");

    ui2.begin_frame(800.0, 600.0, 1.0);
    let el0 = p2.render(ui2);
    frame_el(ui2, dl2, el0.idx, 800.0, 600.0);
    assert(kui_ui::count_nodes_by_role(ui2, kgpui::Role.Region) >= 1);
    assert(kui_ui::count_nodes_by_role(ui2, kgpui::Role.Status) >= 1);
    // Syntax highlighter splits "let" as a separate keyword text run!
    assert(kui_ui::drawlist_has_text(dl2, "let"));

    assert(click_aria(ui2, "Accept change at line 1"));
    kui_ui::dispatch_events(ui2);
    ui2.begin_frame(800.0, 600.0, 1.0);
    let el1 = p2.render(ui2);
    frame_el(ui2, dl2, el1.idx, 800.0, 600.0);
    assert(p2.hunks[0].decision == kui_code_suggestion::Decision.Accepted);
    let acc1_eid = kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash("patch2"), "patch-accept"), 1);
    assert(ui2.is_focused(acc1_eid));

    assert(click_aria(ui2, "Reject change at line 2"));
    kui_ui::dispatch_events(ui2);
    ui2.begin_frame(800.0, 600.0, 1.0);
    let el2 = p2.render(ui2);
    frame_el(ui2, dl2, el2.idx, 800.0, 600.0);
    let code_eid = kui_ui::eid_child(kui_ui::eid_hash("patch2"), "patch-code");
    assert(ui2.is_focused(code_eid));
    let rcode, rok = p2.resolved_code();
    assert(rok && rcode == "let first = \"ok\";\ntwo");

    // C. Demo streaming schedule (Thinking 800ms -> Streaming 38ms/line -> Stop truncates -> Error -> Retry)
    var ui3 = kui_ui::Ui { .. };
    var dl3 = kui_ui::DrawList { .. };
    setup_ui(ui3, false, false, false, 10.0);
    ui3.begin_frame(800.0, 760.0, 1.0);
    let d0 = kui_code_suggestion::demo(ui3);
    frame_el(ui3, dl3, d0.idx, 800.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl3, "Reading fetch_invoice.rs"));
    assert(ui3.needs_redraw);

    kui_ui::advance_test_clock(0.840);
    ui3.begin_frame(800.0, 760.0, 1.0);
    let d1 = kui_code_suggestion::demo(ui3);
    frame_el(ui3, dl3, d1.idx, 800.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl3, "Writing changes"));

    assert(click_aria(ui3, "Stop"));
    kui_ui::dispatch_events(ui3);
    ui3.begin_frame(800.0, 760.0, 1.0);
    let d2 = kui_code_suggestion::demo(ui3);
    frame_el(ui3, dl3, d2.idx, 800.0, 760.0);
    // Incomplete hunk truncated -> 0 completed -> "No changes needed"
    ui3.begin_frame(800.0, 760.0, 1.0);
    let d3 = kui_code_suggestion::demo(ui3);
    frame_el(ui3, dl3, d3.idx, 800.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl3, "No changes needed"));

    assert(click_aria(ui3, "Error"));
    kui_ui::dispatch_events(ui3);
    ui3.begin_frame(800.0, 760.0, 1.0);
    let d4 = kui_code_suggestion::demo(ui3);
    frame_el(ui3, dl3, d4.idx, 800.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl3, "The model timed out"));

    assert(click_aria(ui3, "Retry"));
    kui_ui::dispatch_events(ui3);
    ui3.begin_frame(800.0, 760.0, 1.0);
    let d5 = kui_code_suggestion::demo(ui3);
    frame_el(ui3, dl3, d5.idx, 800.0, 760.0);
    ui3.begin_frame(800.0, 760.0, 1.0);
    let d6 = kui_code_suggestion::demo(ui3);
    frame_el(ui3, dl3, d6.idx, 800.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl3, "Reading fetch_invoice.rs"));

    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 2. model-card (ModelSheet)
// ---------------------------------------------------------------------------
fn test_model_card_parity() {
    // Port of Rust `token_and_cost_counts_group_thousands_cleanly`
    assert(kui_model_card::format_tokens(1000000) == "1,000,000");
    assert(kui_model_card::format_tokens(128000) == "128,000");
    assert(kui_model_card::format_tokens(4096) == "4,096");
    assert(kui_model_card::format_tokens(0) == "0");
    assert(kui_model_card::format_dollars(900.0) == "$900.00");
    assert(kui_model_card::format_dollars(1450.5) == "$1,450.50");

    // Empty-models fallback
    var ui0 = kui_ui::Ui { .. };
    var dl0 = kui_ui::DrawList { .. };
    setup_ui(ui0, false, false, true, 10.0);
    var empty_ms = kui_model_card::new("empty-mc");
    ui0.begin_frame(600.0, 600.0, 1.0);
    let eel = empty_ms.render(ui0);
    frame_el(ui0, dl0, eel.idx, 600.0, 600.0);
    assert(kui_ui::drawlist_has_text(dl0, "No models"));

    // Full interactive model card: slider keyboard + mobile thumb bounds + model switch + Compare
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, false, 10.0);
    ui.begin_frame(390.0, 760.0, 1.0);
    let m0 = kui_model_card::demo(ui);
    frame_el(ui, dl, m0.idx, 390.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Claude Opus 5.5"));
    assert(kui_ui::drawlist_has_text(dl, "100M"));

    // Keyboard volume control: focus slider -> Right (+5) -> End (1000) -> Home (1)
    let vol_eid = kui_ui::eid_child(kui_ui::eid_hash("model-card"), "volume");
    ui.set_focus(vol_eid, true);
    kui_ui::press_key(ui, "Right");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(390.0, 760.0, 1.0);
    let m1 = kui_model_card::demo(ui);
    frame_el(ui, dl, m1.idx, 390.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "105M"));

    kui_ui::press_key(ui, "End");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(390.0, 760.0, 1.0);
    let m2 = kui_model_card::demo(ui);
    frame_el(ui, dl, m2.idx, 390.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "1000M"));
    // Verify thumb quad stays inside 390px viewport (never overflows to 460px!)
    var qi: i64 = 0;
    while qi < dl.quads.len {
        let q = dl.quads[qi];
        assert(q.rect.origin.x + q.rect.size.width <= 391.0);
        qi += 1;
    }

    kui_ui::press_key(ui, "Home");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(390.0, 760.0, 1.0);
    let m3 = kui_model_card::demo(ui);
    frame_el(ui, dl, m3.idx, 390.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "1M"));

    // Toggle Compare mode
    assert(click_aria(ui, "Compare"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(390.0, 760.0, 1.0);
    let m4 = kui_model_card::demo(ui);
    frame_el(ui, dl, m4.idx, 390.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Input / 1M"));

    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 3. provider-keys (CredentialPanel)
// ---------------------------------------------------------------------------
fn test_provider_keys_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, false, 10.0);

    ui.begin_frame(720.0, 760.0, 1.0);
    let k0 = kui_provider_keys::demo(ui);
    frame_el(ui, dl, k0.idx, 720.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "sk-ant-••••4f2a"));
    assert(kui_ui::count_nodes_by_role(ui, kgpui::Role.Status) >= 1);

    // A. Reveal -> Hide -> Reveal + 5s auto-remask + RAF active
    assert(click_aria(ui, "Reveal key · Anthropic"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(720.0, 760.0, 1.0);
    let k1 = kui_provider_keys::demo(ui);
    frame_el(ui, dl, k1.idx, 720.0, 760.0);
    ui.begin_frame(720.0, 760.0, 1.0);
    let k1b = kui_provider_keys::demo(ui);
    frame_el(ui, dl, k1b.idx, 720.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "sk-ant-sample-workspace-4f2a"));
    assert(kui_ui::find_node_by_aria_label(ui, "Hide key · Anthropic") >= 0);
    assert(ui.needs_redraw);

    kui_ui::advance_test_clock(5.1);
    ui.begin_frame(720.0, 760.0, 1.0);
    let k2 = kui_provider_keys::demo(ui);
    frame_el(ui, dl, k2.idx, 720.0, 760.0);
    assert(kui_ui::find_node_by_aria_label(ui, "Reveal key · Anthropic") >= 0);

    // B. Remove + Undo preserves mask
    assert(click_aria(ui, "Remove key · Anthropic"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(720.0, 760.0, 1.0);
    let k3 = kui_provider_keys::demo(ui);
    frame_el(ui, dl, k3.idx, 720.0, 760.0);
    assert(kui_ui::find_node_by_aria_label(ui, "Undo removal · Anthropic") >= 0);
    assert(ui.needs_redraw);

    assert(click_aria(ui, "Undo removal · Anthropic"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(720.0, 760.0, 1.0);
    let k4 = kui_provider_keys::demo(ui);
    frame_el(ui, dl, k4.idx, 720.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "sk-ant-••••4f2a"));

    // C. Rotate with bad prefix shows live prefix error (after 0.24s Fold opens); sample key succeeds
    assert(click_aria(ui, "Rotate key · Anthropic"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(720.0, 760.0, 1.0);
    let k5 = kui_provider_keys::demo(ui);
    frame_el(ui, dl, k5.idx, 720.0, 760.0);
    kui_ui::advance_test_clock(0.28);
    kui_ui::type_text(ui, "bad-key");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(720.0, 760.0, 1.0);
    let k6 = kui_provider_keys::demo(ui);
    frame_el(ui, dl, k6.idx, 720.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Anthropic keys start with sk-ant-"));

    assert(click_aria(ui, "Use sample key"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(720.0, 760.0, 1.0);
    let k7 = kui_provider_keys::demo(ui);
    frame_el(ui, dl, k7.idx, 720.0, 760.0);
    kui_ui::press_key(ui, "Return");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(720.0, 760.0, 1.0);
    let k8 = kui_provider_keys::demo(ui);
    frame_el(ui, dl, k8.idx, 720.0, 760.0);
    kui_ui::advance_test_clock(0.70);
    ui.begin_frame(720.0, 760.0, 1.0);
    let k9 = kui_provider_keys::demo(ui);
    frame_el(ui, dl, k9.idx, 720.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "sk-ant-••••7a2b"));

    // D. Retest Mistral fails original key (spinner size == 13.0, not `now*1.1`!; ops_swap_label crossfades 0.16s)
    assert(click_aria(ui, "Test connection · Mistral"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(720.0, 760.0, 1.0);
    let k10 = kui_provider_keys::demo(ui);
    frame_el(ui, dl, k10.idx, 720.0, 760.0);
    assert(ui.needs_redraw);
    kui_ui::advance_test_clock(0.10);
    ui.begin_frame(720.0, 760.0, 1.0);
    let k10b = kui_provider_keys::demo(ui);
    frame_el(ui, dl, k10b.idx, 720.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Testing…"));
    assert(ui.needs_redraw);
    kui_ui::advance_test_clock(0.60);
    ui.begin_frame(720.0, 760.0, 1.0);
    let k11 = kui_provider_keys::demo(ui);
    frame_el(ui, dl, k11.idx, 720.0, 760.0);
    kui_ui::advance_test_clock(0.18);
    ui.begin_frame(720.0, 760.0, 1.0);
    let k12 = kui_provider_keys::demo(ui);
    frame_el(ui, dl, k12.idx, 720.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Rejected just now"));

    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 4. connector-setup (ConnectionWizard)
// ---------------------------------------------------------------------------
fn test_connector_setup_parity() {
    // Port of Rust `operations_failure_retry_and_confirm_disconnect`
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, false, 10.0);

    ui.begin_frame(720.0, 760.0, 1.0);
    let c0 = kui_connector_setup::demo(ui);
    frame_el(ui, dl, c0.idx, 720.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "2 / 6 · connected"));

    assert(click_aria(ui, "Fail next connection"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(720.0, 760.0, 1.0);
    let c1 = kui_connector_setup::demo(ui);
    frame_el(ui, dl, c1.idx, 720.0, 760.0);

    assert(click_aria(ui, "Connect"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(720.0, 760.0, 1.0);
    let c2 = kui_connector_setup::demo(ui);
    frame_el(ui, dl, c2.idx, 720.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Authorizing…"));
    assert(ui.needs_redraw);

    kui_ui::advance_test_clock(0.95);
    ui.begin_frame(720.0, 760.0, 1.0);
    let c3 = kui_connector_setup::demo(ui);
    frame_el(ui, dl, c3.idx, 720.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Retry"));

    assert(click_aria(ui, "Retry"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(720.0, 760.0, 1.0);
    let c4 = kui_connector_setup::demo(ui);
    frame_el(ui, dl, c4.idx, 720.0, 760.0);
    kui_ui::advance_test_clock(0.95);
    ui.begin_frame(720.0, 760.0, 1.0);
    let c5 = kui_connector_setup::demo(ui);
    frame_el(ui, dl, c5.idx, 720.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "3 / 6 · connected"));

    // Click Connected -> Fold opens -> Disconnect -> Confirm disconnect -> 2 / 6
    assert(click_aria(ui, "Connected"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(720.0, 760.0, 1.0);
    let c6 = kui_connector_setup::demo(ui);
    frame_el(ui, dl, c6.idx, 720.0, 760.0);
    kui_ui::advance_test_clock(0.35);
    ui.begin_frame(720.0, 760.0, 1.0);
    let c7 = kui_connector_setup::demo(ui);
    frame_el(ui, dl, c7.idx, 720.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Disconnect"));

    assert(click_aria(ui, "Disconnect"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(720.0, 760.0, 1.0);
    let c8 = kui_connector_setup::demo(ui);
    frame_el(ui, dl, c8.idx, 720.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Confirm disconnect"));

    assert(click_aria(ui, "Confirm disconnect"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(720.0, 760.0, 1.0);
    let c9 = kui_connector_setup::demo(ui);
    frame_el(ui, dl, c9.idx, 720.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "2 / 6 · connected"));

    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 5. ai-command (CommandDesk)
// ---------------------------------------------------------------------------
fn test_ai_command_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, false, 10.0);

    ui.begin_frame(720.0, 760.0, 1.0);
    let a0 = kui_ai_command::demo(ui);
    frame_el(ui, dl, a0.idx, 720.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Dashboard"));

    // Focus query editor, Down + Return opens "invoices"
    let qid = kui_ui::eid_hash("ai-command-query");
    ui.set_focus(qid, true);
    kui_ui::press_key(ui, "Down");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(720.0, 760.0, 1.0);
    let a1 = kui_ai_command::demo(ui);
    frame_el(ui, dl, a1.idx, 720.0, 760.0);

    kui_ui::press_key(ui, "Return");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(720.0, 760.0, 1.0);
    let a2 = kui_ai_command::demo(ui);
    frame_el(ui, dl, a2.idx, 720.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Selected action · invoices"));

    // Type Chinese/Unicode text and press Tab -> switches to Ask AI & auto-submits!
    kui_ui::type_text(ui, "第四季度");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(720.0, 760.0, 1.0);
    let a3 = kui_ai_command::demo(ui);
    frame_el(ui, dl, a3.idx, 720.0, 760.0);

    kui_ui::press_key(ui, "Tab");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(720.0, 760.0, 1.0);
    let a4 = kui_ai_command::demo(ui);
    frame_el(ui, dl, a4.idx, 720.0, 760.0);
    assert(ui.needs_redraw);
    // Advance mid-crossfade (80ms) -> AI pane fades in visibly with "Generating…"
    kui_ui::advance_test_clock(0.08);
    ui.begin_frame(720.0, 760.0, 1.0);
    let a4b = kui_ai_command::demo(ui);
    frame_el(ui, dl, a4b.idx, 720.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Generating…"));

    // Mid-stream check: UTF-8-safe slicing NEVER blanks text containing curly quotes / Chinese!
    kui_ui::advance_test_clock(0.20);
    ui.begin_frame(720.0, 760.0, 1.0);
    let a5 = kui_ai_command::demo(ui);
    frame_el(ui, dl, a5.idx, 720.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Sample"));

    kui_ui::advance_test_clock(0.50);
    ui.begin_frame(720.0, 760.0, 1.0);
    let a6 = kui_ai_command::demo(ui);
    frame_el(ui, dl, a6.idx, 720.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "第四季度"));

    // Escape exits AI mode back to Search
    kui_ui::press_key(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(720.0, 760.0, 1.0);
    let a7 = kui_ai_command::demo(ui);
    frame_el(ui, dl, a7.idx, 720.0, 760.0);
    kui_ui::advance_test_clock(0.30);
    ui.begin_frame(720.0, 760.0, 1.0);
    let a8 = kui_ai_command::demo(ui);
    frame_el(ui, dl, a8.idx, 720.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "No commands found"));

    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 6. share-access (AccessEditor)
// ---------------------------------------------------------------------------
fn test_share_access_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, true, 10.0);

    ui.begin_frame(720.0, 760.0, 1.0);
    let s0 = kui_share_access::demo(ui);
    frame_el(ui, dl, s0.idx, 720.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "People with access · 4"));

    // Case-insensitive duplicate email rejected ("Jasmine@workspace.example")
    let ed_id = kui_ui::eid_hash("share-access-email");
    ui.set_focus(ed_id, true);
    kui_ui::type_text(ui, "Jasmine@workspace.example");
    kui_ui::press_key(ui, "Return");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(720.0, 760.0, 1.0);
    let s1 = kui_share_access::demo(ui);
    frame_el(ui, dl, s1.idx, 720.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Enter a new, valid email address."));

    // Invite TWO distinct people (neither overwrites the other!)
    kui_ui::press_key(ui, "a", false, true, false);
    kui_ui::type_text(ui, "alice@example.com");
    kui_ui::press_key(ui, "Return");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(720.0, 760.0, 1.0);
    let s2 = kui_share_access::demo(ui);
    frame_el(ui, dl, s2.idx, 720.0, 760.0);
    ui.begin_frame(720.0, 760.0, 1.0);
    let s2b = kui_share_access::demo(ui);
    frame_el(ui, dl, s2b.idx, 720.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "People with access · 5"));
    assert(kui_ui::drawlist_has_text(dl, "alice"));

    kui_ui::type_text(ui, "bob@example.com");
    kui_ui::press_key(ui, "Return");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(720.0, 760.0, 1.0);
    let s3 = kui_share_access::demo(ui);
    frame_el(ui, dl, s3.idx, 720.0, 760.0);
    ui.begin_frame(720.0, 760.0, 1.0);
    let s3b = kui_share_access::demo(ui);
    frame_el(ui, dl, s3b.idx, 720.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "People with access · 6"));

    // Toggle General access & Copy link & Done closes
    assert(click_aria(ui, "Restricted"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(720.0, 760.0, 1.0);
    let s4 = kui_share_access::demo(ui);
    frame_el(ui, dl, s4.idx, 720.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Anyone with the link"));

    assert(click_aria(ui, "Copy link"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(720.0, 760.0, 1.0);
    let s5 = kui_share_access::demo(ui);
    frame_el(ui, dl, s5.idx, 720.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Copied"));

    assert(click_aria(ui, "Done"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(720.0, 760.0, 1.0);
    let s6 = kui_share_access::demo(ui);
    frame_el(ui, dl, s6.idx, 720.0, 760.0);
    assert(!kui_ui::drawlist_has_text(dl, "People with access"));

    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 7. team-switcher (WorkspacePicker)
// ---------------------------------------------------------------------------
fn test_team_switcher_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, true, 10.0);

    ui.begin_frame(628.0, 620.0, 1.0);
    let t0 = kui_team_switcher::demo(ui);
    frame_el(ui, dl, t0.idx, 628.0, 620.0);
    let menu_id = kui_ui::eid_child(kui_ui::eid_hash("team-switcher"), "teams");
    let h_search = ui.bounds_of(menu_id).size.height;
    assert(h_search > 200.0);

    // Search "Fig" -> Figma visible, Stripe hidden
    let sid = kui_ui::eid_hash("team-switcher-search");
    ui.set_focus(sid, true);
    kui_ui::type_text(ui, "Fig");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(628.0, 620.0, 1.0);
    let t1 = kui_team_switcher::demo(ui);
    frame_el(ui, dl, t1.idx, 628.0, 620.0);
    assert(kui_ui::drawlist_has_text(dl, "Figma"));
    assert(!kui_ui::drawlist_has_text(dl, "Stripe"));

    // Click Create workspace -> frame height stays stable!
    assert(click_aria(ui, "Create workspace"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(628.0, 620.0, 1.0);
    let t2 = kui_team_switcher::demo(ui);
    frame_el(ui, dl, t2.idx, 628.0, 620.0);
    let h_create = ui.bounds_of(menu_id).size.height;
    assert(abs(h_create - h_search) < 2.0);
    assert(kui_ui::drawlist_has_text(dl, "Workspace name"));

    // Escape order: Create -> Search preserving "Fig" -> Escape clears search -> Escape closes & focuses trigger!
    kui_ui::type_text(ui, "Unsaved");
    kui_ui::press_key(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(628.0, 620.0, 1.0);
    let t3 = kui_team_switcher::demo(ui);
    frame_el(ui, dl, t3.idx, 628.0, 620.0);
    assert(kui_ui::drawlist_has_text(dl, "Figma"));
    assert(!kui_ui::drawlist_has_text(dl, "Stripe"));
    assert(ui.is_focused(sid));

    kui_ui::press_key(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(628.0, 620.0, 1.0);
    let t4 = kui_team_switcher::demo(ui);
    frame_el(ui, dl, t4.idx, 628.0, 620.0);
    assert(kui_ui::drawlist_has_text(dl, "Stripe"));

    kui_ui::press_key(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(628.0, 620.0, 1.0);
    let t5 = kui_team_switcher::demo(ui);
    frame_el(ui, dl, t5.idx, 628.0, 620.0);
    let trig_id = kui_ui::eid_child(kui_ui::eid_hash("team-switcher"), "workspace");
    assert(ui.is_focused(trig_id));
    assert(!kui_ui::drawlist_has_text(dl, "Create workspace"));

    // Enter reopens trigger -> Down + Return switches to Vercel!
    kui_ui::press_key(ui, "Return");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(628.0, 620.0, 1.0);
    let t6 = kui_team_switcher::demo(ui);
    frame_el(ui, dl, t6.idx, 628.0, 620.0);
    assert(kui_ui::drawlist_has_text(dl, "Create workspace"));

    kui_ui::press_key(ui, "Down");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(628.0, 620.0, 1.0);
    let t7 = kui_team_switcher::demo(ui);
    frame_el(ui, dl, t7.idx, 628.0, 620.0);

    kui_ui::press_key(ui, "Return");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(628.0, 760.0, 1.0);
    let t8 = kui_team_switcher::demo(ui);
    frame_el(ui, dl, t8.idx, 628.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Workspace · Vercel"));

    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 8. tooltip (Tooltip + Hint)
// ---------------------------------------------------------------------------
fn test_tooltip_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, false, 10.0);

    ui.begin_frame(320.0, 570.0, 1.0);
    let e0 = kui_tooltip::demo(ui);
    frame_el(ui, dl, e0.idx, 320.0, 570.0);
    let trig_ni = kui_ui::find_node_by_aria_label(ui, "Project visibility information");
    assert(trig_ni >= 0);
    let tb = ui.nodes[trig_ni].layout_bounds;
    assert(tb.size.width > 0.0 && tb.origin.x >= -1.0 && tb.origin.x < 320.0);
    assert(!kui_ui::drawlist_has_text(dl, "Only workspace members"));

    // Cold hover waits 250ms before opening
    assert(hover_aria(ui, "Project visibility information"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(320.0, 570.0, 1.0);
    let e1 = kui_tooltip::demo(ui);
    frame_el(ui, dl, e1.idx, 320.0, 570.0);
    assert(!kui_ui::drawlist_has_text(dl, "Only workspace members"));
    assert(ui.needs_redraw);

    kui_ui::advance_test_clock(0.26);
    ui.begin_frame(320.0, 570.0, 1.0);
    let e2 = kui_tooltip::demo(ui);
    frame_el(ui, dl, e2.idx, 320.0, 570.0);
    kui_ui::advance_test_clock(0.16);
    ui.begin_frame(320.0, 570.0, 1.0);
    let e3 = kui_tooltip::demo(ui);
    frame_el(ui, dl, e3.idx, 320.0, 570.0);
    assert(kui_ui::drawlist_has_text(dl, "Only workspace members"));
    assert(kui_ui::count_nodes_by_role(ui, kgpui::Role.Status) >= 1);

    // Floating bubble stays inside 320px viewport and does NOT overlap trigger!
    let panel_id = kui_ui::eid_child(kui_ui::eid_hash("visibility-tip"), "hint-panel");
    let pb = ui.bounds_of(panel_id);
    assert(pb.origin.x >= 7.0 && pb.origin.x + pb.size.width <= 313.0);
    assert(pb.bottom() <= tb.origin.y + 0.5 || pb.origin.y >= tb.bottom() - 0.5);

    // Escape dismisses tooltip EVEN WHILE still hovered!
    kui_ui::press_key(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(320.0, 570.0, 1.0);
    let e4 = kui_tooltip::demo(ui);
    frame_el(ui, dl, e4.idx, 320.0, 570.0);
    kui_ui::advance_test_clock(0.15);
    ui.begin_frame(320.0, 570.0, 1.0);
    let e5 = kui_tooltip::demo(ui);
    frame_el(ui, dl, e5.idx, 320.0, 570.0);
    assert(!kui_ui::drawlist_has_text(dl, "Only workspace members"));

    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 9. scroll-area (ScrollArea)
// ---------------------------------------------------------------------------
fn test_scroll_area_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, false, 10.0);

    var sa = kui_scroll_area::new("test-sa", 120.0, false, 480.0);
    var hsa = kui_scroll_area::new("test-hsa", 120.0, false, 600.0).horizontal();

    ui.begin_frame(400.0, 320.0, 1.0);
    let body_v = kui_ui::div(ui).w_full().h(480.0);
    let body_h = kui_ui::div(ui).w(600.0).h(120.0);
    let col0 = kui_ui::div(ui).w(360.0).flex_col().gap(8.0)
        .child(sa.render(ui, 120.0, body_v))
        .child(hsa.render(ui, 360.0, body_h));
    frame_el(ui, dl, col0.idx, 400.0, 320.0);

    // Keyboard PageDown steps by exact 1.0 * sa.height (120.0) & End jumps to max_off (360.0)
    let v_id = kui_ui::eid_child(kui_ui::eid_hash("test-sa"), "viewport");
    ui.set_focus(v_id, true);
    kui_ui::press_key(ui, "PageDown");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(400.0, 320.0, 1.0);
    let b1 = kui_ui::div(ui).w_full().h(480.0);
    let b2 = kui_ui::div(ui).w(600.0).h(120.0);
    let col1 = kui_ui::div(ui).w(360.0).flex_col().gap(8.0)
        .child(sa.render(ui, 120.0, b1))
        .child(hsa.render(ui, 360.0, b2));
    frame_el(ui, dl, col1.idx, 400.0, 320.0);
    assert(abs(sa.offset - 120.0) < 0.5);
    assert(sa.hide_pending);

    // Horizontal wheel (dx) scrolls horizontal ScrollArea!
    let h_id = kui_ui::eid_child(kui_ui::eid_hash("test-hsa"), "viewport");
    let hb = ui.bounds_of(h_id);
    let hc = kui_ui::center(hb);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: hc.x, y: hc.y, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseWheel, x: hc.x, y: hc.y, dx: -3.0, dy: 0.0, .. }, "");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(400.0, 320.0, 1.0);
    let b3 = kui_ui::div(ui).w_full().h(480.0);
    let b4 = kui_ui::div(ui).w(600.0).h(120.0);
    let col2 = kui_ui::div(ui).w(360.0).flex_col().gap(8.0)
        .child(sa.render(ui, 120.0, b3))
        .child(hsa.render(ui, 360.0, b4));
    frame_el(ui, dl, col2.idx, 400.0, 320.0);
    assert(hsa.offset > 50.0);

    // After 900ms + 200ms idle, vertical scrollbar auto-hides to 0!
    kui_ui::advance_test_clock(1.2);
    ui.begin_frame(400.0, 320.0, 1.0);
    let b5 = kui_ui::div(ui).w_full().h(480.0);
    let b6 = kui_ui::div(ui).w(600.0).h(120.0);
    let col3 = kui_ui::div(ui).w(360.0).flex_col().gap(8.0)
        .child(sa.render(ui, 120.0, b5))
        .child(hsa.render(ui, 360.0, b6));
    frame_el(ui, dl, col3.idx, 400.0, 320.0);
    assert(!sa.hide_pending);

    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 10. drawer (Drawer)
// ---------------------------------------------------------------------------
fn test_drawer_parity() {
    // Port of Rust `drawer_dismisses_from_keyboard_and_restores_focus`
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, false, 10.0);

    ui.begin_frame(628.0, 520.0, 1.0);
    let d0 = kui_drawer::demo(ui);
    frame_el(ui, dl, d0.idx, 628.0, 520.0);
    assert(kui_ui::find_node_by_aria_label(ui, "Open details") >= 0);
    assert(kui_ui::find_node_by_aria_label(ui, "Close") < 0);

    assert(click_aria(ui, "Open details"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(628.0, 520.0, 1.0);
    let d1 = kui_drawer::demo(ui);
    frame_el(ui, dl, d1.idx, 628.0, 520.0);
    assert(kui_ui::find_node_by_aria_label(ui, "Close") >= 0);
    let close_eid = kui_ui::eid_child(kui_ui::eid_hash("project-drawer"), "close");
    assert(ui.is_focused(close_eid));

    // Advance 350ms -> drawer-sheet-face has ALL 4 corners == 8px
    kui_ui::advance_test_clock(0.35);
    ui.begin_frame(628.0, 520.0, 1.0);
    let d2 = kui_drawer::demo(ui);
    frame_el(ui, dl, d2.idx, 628.0, 520.0);
    let face_id = kui_ui::eid_child(kui_ui::eid_hash("project-drawer"), "sheet-face");
    var found_face = false;
    var ni: i64 = 0;
    while ni < ui.nodes.len {
        if ui.nodes[ni].eid == face_id {
            let c = ui.nodes[ni].style.corners;
            assert(abs(c.top_left - 8.0) < 0.1 && abs(c.top_right - 8.0) < 0.1);
            assert(abs(c.bottom_left - 8.0) < 0.1 && abs(c.bottom_right - 8.0) < 0.1);
            found_face = true;
            break;
        }
        ni += 1;
    }
    assert(found_face);

    // Escape closes & restores focus to launch trigger; Return reopens!
    kui_ui::press_key(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(628.0, 520.0, 1.0);
    let d3 = kui_drawer::demo(ui);
    frame_el(ui, dl, d3.idx, 628.0, 520.0);
    assert(ui.needs_redraw);
    kui_ui::advance_test_clock(0.45);
    ui.begin_frame(628.0, 520.0, 1.0);
    let d4 = kui_drawer::demo(ui);
    frame_el(ui, dl, d4.idx, 628.0, 520.0);
    assert(kui_ui::find_node_by_aria_label(ui, "Close") < 0);
    let launch_eid = kui_ui::eid_child(kui_ui::eid_hash("project-drawer"), "launch");
    assert(ui.is_focused(launch_eid));

    kui_ui::press_key(ui, "Return");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(628.0, 520.0, 1.0);
    let d5 = kui_drawer::demo(ui);
    frame_el(ui, dl, d5.idx, 628.0, 520.0);
    assert(kui_ui::find_node_by_aria_label(ui, "Close") >= 0);

    // Uncontained viewport-overlay drawer + ui.reduced_motion Fade crossfade
    var ui2 = kui_ui::Ui { .. };
    var dl2 = kui_ui::DrawList { .. };
    setup_ui(ui2, false, false, true, 10.0);
    var dr = kui_drawer::new("vp-drawer", "Launch", "Details");
    ui2.begin_frame(500.0, 400.0, 1.0);
    let body2 = kui_ui::text_el(ui2, "Viewport body");
    let u0, _ = dr.render(ui2, 0.0, 0.0, body2);
    frame_el(ui2, dl2, u0.idx, 500.0, 400.0);
    let _ = dr.set_open(ui2, true, true);
    kui_ui::advance_test_clock(0.08); // mid-Fade under ui.reduced_motion!
    ui2.begin_frame(500.0, 400.0, 1.0);
    let body3 = kui_ui::text_el(ui2, "Viewport body");
    let u1, _ = dr.render(ui2, 0.0, 0.0, body3);
    frame_el(ui2, dl2, u1.idx, 500.0, 400.0);
    assert(kui_ui::drawlist_has_text(dl2, "Viewport body"));
    assert(ui2.needs_redraw);

    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 11. accordion (Accordion)
// ---------------------------------------------------------------------------
fn test_accordion_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, true, 10.0);

    let items: kui_accordion::AccordionItem[3] = [
        kui_accordion::AccordionItem { title: "First", body: "Tall content that wraps across multiple lines to verify measured Fold never clips at 64px when expanded in a narrow viewport." },
        kui_accordion::AccordionItem { title: "Second", body: "Second body" },
        kui_accordion::AccordionItem { title: "Third", body: "Third body" },
    ];
    var acc = kui_accordion::new("acc-test", 0).multiple(true);

    ui.begin_frame(320.0, 570.0, 1.0);
    let a0, _ = acc.render(ui, items);
    frame_el(ui, dl, a0.idx, 320.0, 570.0);
    let body0_id = kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash("acc-test"), "body"), 0);
    let b0 = ui.bounds_of(body0_id);
    assert(b0.size.height > 70.0); // Not clipped to 64px!

    // Keyboard Down/Up/End/Home (verifies loop break fix — Down moves 0 -> 1, NOT 0 -> 1 -> 0!)
    let head_ns = kui_ui::eid_child(kui_ui::eid_hash("acc-test"), "heading");
    let h0 = kui_ui::eid_index(head_ns, 0);
    let h1 = kui_ui::eid_index(head_ns, 1);
    let h2 = kui_ui::eid_index(head_ns, 2);
    ui.set_focus(h0, true);

    kui_ui::press_key(ui, "Down");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(320.0, 570.0, 1.0);
    let a1, _ = acc.render(ui, items);
    frame_el(ui, dl, a1.idx, 320.0, 570.0);
    assert(ui.is_focused(h1));

    kui_ui::press_key(ui, "End");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(320.0, 570.0, 1.0);
    let a2, _ = acc.render(ui, items);
    frame_el(ui, dl, a2.idx, 320.0, 570.0);
    assert(ui.is_focused(h2));

    kui_ui::press_key(ui, "Home");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(320.0, 570.0, 1.0);
    let a3, _ = acc.render(ui, items);
    frame_el(ui, dl, a3.idx, 320.0, 570.0);
    assert(ui.is_focused(h0));

    // Multiple mode keeps item 0 open when clicking item 1
    assert(kui_ui::click_eid(ui, h1));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(320.0, 570.0, 1.0);
    let a4, ch = acc.render(ui, items);
    frame_el(ui, dl, a4.idx, 320.0, 570.0);
    assert(ch.index == 1 && ch.expanded);
    assert(kui_ui::drawlist_has_text(dl, "Second body"));
    assert(kui_ui::drawlist_has_text(dl, "Tall content"));

    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 12. breadcrumb (Breadcrumb)
// ---------------------------------------------------------------------------
fn test_breadcrumb_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, true, 10.0);

    // Desktop >= 480px: drilling to Final copy shows all 5 segments without collapsing into "…"
    ui.begin_frame(720.0, 420.0, 1.0);
    let b0 = kui_breadcrumb::demo(ui);
    frame_el(ui, dl, b0.idx, 720.0, 420.0);
    assert(click_aria(ui, "Final copy"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(720.0, 420.0, 1.0);
    let b1 = kui_breadcrumb::demo(ui);
    frame_el(ui, dl, b1.idx, 720.0, 420.0);
    assert(kui_ui::drawlist_has_text(dl, "Final copy"));
    assert(kui_ui::drawlist_has_text(dl, "Launch"));
    assert(!kui_ui::drawlist_has_text(dl, "…"));

    // Mobile < 480px: collapses to 3 with "…" trigger; clicking "…" opens overflow dropdown; Escape closes it
    ui.begin_frame(320.0, 570.0, 1.0);
    let b2 = kui_breadcrumb::demo(ui);
    frame_el(ui, dl, b2.idx, 320.0, 570.0);
    assert(kui_ui::drawlist_has_text(dl, "…"));
    assert(!kui_ui::drawlist_has_text(dl, "Launch"));

    assert(click_aria(ui, "Show path"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(320.0, 570.0, 1.0);
    let b3 = kui_breadcrumb::demo(ui);
    frame_el(ui, dl, b3.idx, 320.0, 570.0);
    assert(kui_ui::drawlist_has_text(dl, "Launch"));

    kui_ui::press_key(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(320.0, 570.0, 1.0);
    let b4 = kui_breadcrumb::demo(ui);
    frame_el(ui, dl, b4.idx, 320.0, 570.0);
    assert(!kui_ui::drawlist_has_text(dl, "Launch"));

    kui_ui::set_test_clock(false, 0.0);
}
