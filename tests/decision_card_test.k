// Comprehensive parity tests for KUI `decision-card` (DecisionCard):
//   1. Direct port of Rust unit test `decision_card_cycles_three_variants_and_folds_cleanly`
//      plus typed `DecisionCardEvent` & `DecisionAnswer` payload verification
//   2. Custom decisions, full builders (`DecisionOption`/`DecisionFact`/`DecisionPrompt`),
//      empty-options `Approval` synthesis vs custom-options `Approval`, `allow_own`/`composer_chrome` toggles
//   3. Real interactive `kui::Editor` typing, editing, and submission in BOTH `"Other — type your own…"`
//      and the docked composer (including send button visibility/primary styling)
//   4. Full keyboard shortcuts (`1`–`5`, `Up`, `Down`, `Left`, `Right`, `Return`, `Space`, `Escape`)
//   5. Hover highlight accuracy (NEVER sticking option 0 highlighted when hovering other options)
//   6. Floating Mode/Model popovers (`pro_phase`, anchored, click-outside & `Escape` dismiss)
//      and floating `pro_timed_toast` (echoes actual `opt_id`/custom text, no layout shift, hover pause & expiry)
//   7. Desktop (`1280x760`) & narrow mobile (`390x760`, `tiles_as_rows` `< 420px`) responsive layout,
//      embeddable container check, proportional `0.58` Slider wireframe thumb, `h(86)` wireframe, `min_h(42)` rows
//   8. Animations (`pro_fold`, `pro_step_transition`, `pro_swap_label`, `pro_check_draw`, RAF lifecycle),
//      reduced motion (`ui.reduced_motion` & `disabled_motion`), loading skeletons, empty state,
//      Dark theme, EN/ZH localization (`ui.chinese` & `UiLanguage.Chinese`), and `demo(ui)` slot isolation.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.decision_card;

fn dc_frame(
    st: kui_decision_card::DecisionCard&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = st.render(ui);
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
    let el = kui_decision_card::demo(ui);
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

fn press_key(ui: kui_ui::Ui&, key_name: const u8[:], ctrl: bool = false, meta: bool = false) {
    ui.push_event_key(
        kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyDown, ctrl: ctrl, meta: meta, .. },
        key_name,
    );
}

fn type_ascii(ui: kui_ui::Ui&, text: const u8[:]) {
    var idx: i64 = 0;
    while idx < text.len {
        let ch = text[idx] as u32;
        ui.push_event_key(
            kui_ui::UiEvent { kind: kui_ui::UiEventKind.TextInput, codepoint: ch, .. },
            "",
        );
        idx += 1;
    }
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

fn is_decided_opt(ev: kui_decision_card::DecisionCardEvent, want_id: const u8[:], want_opt: const u8[:]) -> bool {
    match ev {
        Decided dec => {
            if dec.id != want_id { return false; }
            match dec.answer {
                Option opt => opt.id == want_opt,
                _ => false,
            }
        },
        _ => false,
    }
}

fn is_decided_approve(ev: kui_decision_card::DecisionCardEvent, want_id: const u8[:]) -> bool {
    match ev {
        Decided dec => {
            if dec.id != want_id { return false; }
            match dec.answer {
                Approve => true,
                _ => false,
            }
        },
        _ => false,
    }
}

fn is_decided_decline(ev: kui_decision_card::DecisionCardEvent, want_id: const u8[:]) -> bool {
    match ev {
        Decided dec => {
            if dec.id != want_id { return false; }
            match dec.answer {
                Decline => true,
                _ => false,
            }
        },
        _ => false,
    }
}

fn is_decided_custom(ev: kui_decision_card::DecisionCardEvent, want_id: const u8[:], want_text: const u8[:]) -> bool {
    match ev {
        Decided dec => {
            if dec.id != want_id { return false; }
            match dec.answer {
                Custom c => c.text == want_text,
                _ => false,
            }
        },
        _ => false,
    }
}

// 1. Direct port of Rust `decision_card_cycles_three_variants_and_folds_cleanly`
fn test_rust_unit_decision_card_cycles_three_variants_and_folds_cleanly() {
    kui_ui::set_test_clock(true, 10.0);
    defer kui_ui::set_test_clock(false);
    kui::set_ui_language(kui::UiLanguage.English);

    var card = kui_decision_card::new("test-decision-card");
    assert(card.remaining_count() == 3);
    assert(!card.is_folded());

    card.set_folded(true);
    assert(card.is_folded());
    card.set_folded(false);
    assert(!card.is_folded());

    card.submit_answer(kui_decision_card::answer_option("kafka"));
    assert(card.remaining_count() == 2);

    card.submit_answer(kui_decision_card::answer_option("columns"));
    assert(card.remaining_count() == 1);

    card.submit_answer(kui_decision_card::answer_approve());
    assert(card.remaining_count() == 0);

    card.reset();
    assert(card.remaining_count() == 3);

    let p = kui_decision_card::prompt_new("q1", "Task", "Question?")
        .with_kind(kui_decision_card::DecisionKind.Pick);
    assert(p.kind == kui_decision_card::DecisionKind.Pick);

    // Verify all 6 typed events with exact payloads were emitted and drained cleanly
    let evs = card.drain_events();
    assert(evs.len == 6);
    assert(match evs[0] { FoldedChanged fc => fc.folded == true, _ => false });
    assert(match evs[1] { FoldedChanged fc => fc.folded == false, _ => false });
    assert(is_decided_opt(evs[2], "queue", "kafka"));
    assert(is_decided_opt(evs[3], "layout", "columns"));
    assert(is_decided_approve(evs[4], "deploy"));
    assert(match evs[5] { Reset => true, _ => false });
    assert(card.events().len == 0);
}

// 2. Custom decisions, builders, empty-options Approval synthesis vs custom Approval options, feature flags
fn test_custom_decisions_builders_and_approval_synthesis() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 20.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    // 2a. Empty-options Approval synthesizes Approve/Decline in both EN and ZH
    var facts: kui_decision_card::DecisionFact[..2] = [];
    facts.push(kui_decision_card::fact_new("Cluster", "eu-west-1 · 4 nodes"));
    facts.push(kui_decision_card::fact_new("Window", "Zero-downtime rolling"));
    let empty_approval = kui_decision_card::prompt_new("ship-eu", "EU rollout", "Promote billing-api v3.1?")
        .with_kind(kui_decision_card::DecisionKind.Approval)
        .with_facts(facts);

    let synth_en = kui_decision_card::effective_options(empty_approval, false);
    assert(synth_en.len == 2);
    assert(synth_en[0].id == "approve" && synth_en[0].title == "Approve" && synth_en[0].recommended);
    assert(synth_en[1].id == "decline" && synth_en[1].title == "Decline" && !synth_en[1].recommended);

    let synth_zh = kui_decision_card::effective_options(empty_approval, true);
    assert(synth_zh.len == 2);
    assert(synth_zh[0].title == "批准发布" && synth_zh[1].title == "暂缓发布");

    // 2b. Custom-options Approval keeps caller options and emits Option(id) instead of hardcoded Approve/Decline
    var custom_app_opts: kui_decision_card::DecisionOption[..2] = [];
    custom_app_opts.push(
        kui_decision_card::option_new("canary", "Canary 10%")
            .with_summary("Send 10% traffic first")
            .with_recommended(true),
    );
    custom_app_opts.push(
        kui_decision_card::option_new("abort", "Abort rollout")
            .with_summary("Cancel deployment pipeline"),
    );
    let custom_approval = kui_decision_card::prompt_new("ship-canary", "Canary gate", "How should we proceed?")
        .with_kind(kui_decision_card::DecisionKind.Approval)
        .with_options(custom_app_opts)
        .with_facts(facts);

    let kept = kui_decision_card::effective_options(custom_approval, false);
    assert(kept.len == 2 && kept[0].id == "canary" && kept[1].id == "abort");

    var queue: kui_decision_card::DecisionPrompt[..2] = [];
    queue.push(empty_approval);
    queue.push(custom_approval);

    var card = kui_decision_card::new("custom-dc")
        .with_decisions(queue)
        .with_folded(true)
        .with_allow_own(false)
        .with_composer_chrome(false);

    let base = kui_decision_card::root_eid("custom-dc");
    dc_frame(card, ui, dl, 1280.0, 760.0);

    // Custom decisions NEVER overwritten by default_decisions()!
    assert(card.remaining_count() == 2);
    assert(card.decisions[0].id == "ship-eu");
    assert(card.is_folded());
    assert(kui_ui::drawlist_has_text(dl, "2 decisions waiting"));
    assert(!kui_ui::drawlist_has_text(dl, "Which queue should the ingest service use?"));

    // composer_chrome == false omits composer box and orchestrator header
    assert(find_node_by_eid(ui, kui_decision_card::composer_box_eid(base)) < 0);
    assert(find_node_by_eid(ui, kui_decision_card::mode_trigger_eid(base)) < 0);

    // Unfold via Show button -> renders custom EU rollout facts, synthesized Approve/Decline, NO own row
    click_eid(ui, kui_decision_card::show_folded_btn_eid(base));
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(!card.is_folded());
    assert(kui_ui::drawlist_has_text(dl, "EU rollout"));
    assert(kui_ui::drawlist_has_text(dl, "Promote billing-api v3.1?"));
    assert(kui_ui::drawlist_has_text(dl, "eu-west-1 · 4 nodes"));
    assert(kui_ui::drawlist_has_text(dl, "Approve"));
    assert(kui_ui::drawlist_has_text(dl, "Decline"));
    assert(find_node_by_eid(ui, kui_decision_card::own_editor_eid(base)) < 0);

    // Click option 0 on empty-options Approval -> emits Approve and toast "Approved release"
    let _ = card.drain_events();
    click_eid(ui, kui_decision_card::opt_row_eid(base, 0));
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(card.remaining_count() == 1);
    assert(kui_ui::drawlist_has_text(dl, "Approved release"));
    let ev0 = card.drain_events();
    assert(ev0.len == 1);
    assert(is_decided_approve(ev0[0], "ship-eu"));

    // Click option 0 on custom-options Approval -> emits Option("canary") and toast "Answered: canary"
    click_eid(ui, kui_decision_card::opt_row_eid(base, 0));
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(card.remaining_count() == 0);
    assert(kui_ui::drawlist_has_text(dl, "Answered: canary"));
    let ev1 = card.drain_events();
    assert(ev1.len == 1);
    assert(is_decided_opt(ev1[0], "ship-canary", "canary"));
}

// 3. Real interactive Editor typing & submission in BOTH "Other" row AND docked composer
fn test_real_editor_typing_and_submission_other_and_composer() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 30.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var card = kui_decision_card::new("editor-dc");
    let base = kui_decision_card::root_eid("editor-dc");
    let own_ed = kui_decision_card::own_editor_eid(base);
    let own_send = kui_decision_card::own_send_btn_eid(base);
    let comp_ed = kui_decision_card::composer_editor_eid(base);
    let comp_send = kui_decision_card::composer_send_eid(base);

    dc_frame(card, ui, dl, 1280.0, 760.0);

    // Initially empty: own-send-btn MUST NOT be rendered!
    assert(find_node_by_eid(ui, own_ed) >= 0);
    assert(find_node_by_eid(ui, own_send) < 0);
    assert(find_node_by_eid(ui, comp_ed) >= 0);
    assert(find_node_by_eid(ui, comp_send) >= 0);

    // Verify composer send button is MUTED (not primary) when empty, and clicking empty composer does nothing
    let p = kui::pro_palette();
    let cs_idx0 = find_node_by_eid(ui, comp_send);
    let cs_face0 = ui.nodes[cs_idx0].first_child;
    assert(cs_face0 >= 0);
    assert(abs(ui.nodes[cs_face0].style.bg.a - p.chip.a) < 0.05);

    click_eid(ui, comp_send);
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(card.events().len == 0);
    assert(!card.has_toast);

    // Focus "Other" editor by clicking it, type real text + Backspace edit
    click_eid(ui, own_ed);
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(ui.is_focused(own_ed));
    assert(card.own_focused);
    // While own_focused is true, option 0 highlight MUST clear
    let opt0_idx = find_node_by_eid(ui, kui_decision_card::opt_row_eid(base, 0));
    assert(opt0_idx >= 0 && !ui.nodes[opt0_idx].style.selected);

    type_ascii(ui, "Use NATSx");
    press_key(ui, "Backspace");
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(kui::text_value(card.own_editor) == "Use NATS");
    assert(kui_ui::drawlist_has_text(dl, "Use NATS"));
    // Non-empty own text reveals own-send-btn!
    assert(find_node_by_eid(ui, own_send) >= 0);

    // Submit "Other" via Return key -> emits Custom("Use NATS"), clears editor, advances queue, shows toast
    press_key(ui, "Return");
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(card.remaining_count() == 2);
    assert(kui::text_value(card.own_editor).len == 0);
    assert(find_node_by_eid(ui, own_send) < 0);
    assert(ui.is_focused(base));
    assert(kui_ui::drawlist_has_text(dl, "Sent: Use NATS"));
    let evs1 = card.drain_events();
    assert(evs1.len == 1);
    assert(is_decided_custom(evs1[0], "queue", "Use NATS"));

    // Now type into "Other" on Decision 1 (Pick) and submit via clicking `own-send-btn`
    click_eid(ui, own_ed);
    dc_frame(card, ui, dl, 1280.0, 760.0);
    type_ascii(ui, "Two-tier toggle");
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, own_send) >= 0);

    click_eid(ui, own_send);
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(card.remaining_count() == 1);
    assert(kui::text_value(card.own_editor).len == 0);
    assert(kui_ui::drawlist_has_text(dl, "Sent: Two-tier toggle"));
    let evs2 = card.drain_events();
    assert(evs2.len == 1);
    assert(is_decided_custom(evs2[0], "layout", "Two-tier toggle"));

    // Now test real interactive docked composer Editor!
    click_eid(ui, comp_ed);
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(ui.is_focused(comp_ed));
    assert(card.composer_focused);

    type_ascii(ui, "Benchmark p99 first");
    // Multiline Return inserts newline instead of submitting
    press_key(ui, "Return");
    type_ascii(ui, "and attach flamegraph");
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(kui::text_value(card.composer_editor) == "Benchmark p99 first\nand attach flamegraph");
    assert(kui_ui::drawlist_has_text(dl, "Benchmark p99 first"));
    assert(kui_ui::drawlist_has_text(dl, "and attach flamegraph"));

    // Composer send button MUST now have `bg(p.primary)`!
    let cs_idx1 = find_node_by_eid(ui, comp_send);
    let cs_face1 = ui.nodes[cs_idx1].first_child;
    assert(cs_face1 >= 0);
    assert(abs(ui.nodes[cs_face1].style.bg.l - p.primary.l) < 0.08);
    assert(abs(ui.nodes[cs_face1].style.bg.a - p.primary.a) < 0.08);

    // Click composer-send -> emits ComposerSubmitted with real text, clears editor, shows toast, returns muted
    click_eid(ui, comp_send);
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(kui::text_value(card.composer_editor).len == 0);
    assert(kui_ui::drawlist_has_text(dl, "Message sent to orchestrator"));
    let evs3 = card.drain_events();
    assert(evs3.len == 1);
    assert(match evs3[0] {
        ComposerSubmitted cs => cs.text == "Benchmark p99 first\nand attach flamegraph",
        _ => false,
    });
    let cs_idx2 = find_node_by_eid(ui, comp_send);
    let cs_face2 = ui.nodes[cs_idx2].first_child;
    assert(abs(ui.nodes[cs_face2].style.bg.a - p.chip.a) < 0.05);

    // Also test Cmd/Ctrl+Return shortcut in composer
    click_eid(ui, comp_ed);
    dc_frame(card, ui, dl, 1280.0, 760.0);
    type_ascii(ui, "Hold staging");
    dc_frame(card, ui, dl, 1280.0, 760.0);
    press_key(ui, "Return", true, false);
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(kui::text_value(card.composer_editor).len == 0);
    let evs4 = card.drain_events();
    assert(evs4.len == 1);
    assert(match evs4[0] {
        ComposerSubmitted cs => cs.text == "Hold staging",
        _ => false,
    });
}

// 4. Full keyboard shortcuts (`1`–`5`, `Up`, `Down`, `Left`, `Right`, `Return`, `Space`, `Escape`)
fn test_keyboard_shortcuts_full_coverage() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 40.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var card = kui_decision_card::new("kbd-dc");
    let base = kui_decision_card::root_eid("kbd-dc");
    let own_ed = kui_decision_card::own_editor_eid(base);
    dc_frame(card, ui, dl, 1280.0, 760.0);

    // Focus root card with keyboard
    ui.set_focus(base, true);
    dc_frame(card, ui, dl, 1280.0, 760.0);

    // Up/Down navigation across 4 Choice options and into "Other" editor
    assert(card.highlighted_opt == 0);
    press_key(ui, "Down");
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(card.highlighted_opt == 1);

    press_key(ui, "Down");
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(card.highlighted_opt == 2);

    press_key(ui, "Up");
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(card.highlighted_opt == 1);

    press_key(ui, "Down");
    dc_frame(card, ui, dl, 1280.0, 760.0);
    press_key(ui, "Down");
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(card.highlighted_opt == 3);

    // Down past last option focuses `own_editor`
    press_key(ui, "Down");
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(ui.is_focused(own_ed) && card.own_focused);

    // Escape in `own_editor` blurs back to root card (does NOT fold!)
    press_key(ui, "Escape");
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(ui.is_focused(base) && !card.own_focused && !card.is_folded());

    // Digit `5` (`n + 1` for 4-option Choice) focuses `own_editor`
    press_key(ui, "5");
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(ui.is_focused(own_ed) && card.own_focused);
    press_key(ui, "Escape");
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(ui.is_focused(base));

    // Left / Right page cycling with wrap-around
    let _ = card.drain_events();
    press_key(ui, "Right");
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(card.cursor == 1 && card.highlighted_opt == 0);
    assert(kui_ui::drawlist_has_text(dl, "2 / 3"));

    press_key(ui, "Left");
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(card.cursor == 0);
    assert(kui_ui::drawlist_has_text(dl, "1 / 3"));

    press_key(ui, "Left");
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(card.cursor == 2);
    assert(kui_ui::drawlist_has_text(dl, "3 / 3"));

    press_key(ui, "Right");
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(card.cursor == 0);
    let page_evs = card.drain_events();
    assert(page_evs.len == 4);
    assert(match page_evs[0] { PageChanged pc => pc.index == 1, _ => false });
    assert(match page_evs[2] { PageChanged pc => pc.index == 2, _ => false });

    // Escape folds the expanded card; Space unfolds; Escape folds; Return unfolds
    press_key(ui, "Escape");
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(card.is_folded());

    press_key(ui, "Space");
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(!card.is_folded());

    press_key(ui, "Escape");
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(card.is_folded());

    press_key(ui, "Return");
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(!card.is_folded());

    // Digit `2` picks option 1 ("sqs") directly
    let _ = card.drain_events();
    press_key(ui, "2");
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(card.remaining_count() == 2);
    assert(kui_ui::drawlist_has_text(dl, "Answered: sqs"));
    let d1 = card.drain_events();
    assert(d1.len == 1);
    assert(is_decided_opt(d1[0], "queue", "sqs"));

    // On Pick (layout): Down to option 1 ("matrix"), then Return to confirm
    press_key(ui, "Down");
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(card.highlighted_opt == 1);
    press_key(ui, "Return");
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(card.remaining_count() == 1);
    assert(kui_ui::drawlist_has_text(dl, "Answered: matrix"));
    let d2 = card.drain_events();
    assert(d2.len == 1);
    assert(is_decided_opt(d2[0], "layout", "matrix"));

    // On Approval (deploy): Digit `2` submits Decline
    press_key(ui, "2");
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(card.remaining_count() == 0);
    assert(kui_ui::drawlist_has_text(dl, "Declined release"));
    assert(kui_ui::drawlist_has_text(dl, "All 3 decisions answered"));
    let d3 = card.drain_events();
    assert(d3.len == 1);
    assert(is_decided_decline(d3[0], "deploy"));

    // Click Replay button -> restores all 3 decisions
    click_eid(ui, kui_decision_card::reset_btn_eid(base));
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(card.remaining_count() == 3);
    assert(kui_ui::drawlist_has_text(dl, "Three tasks wait on you"));
}

// 5. Hover highlight accuracy (NEVER keep option 0 stuck highlighted when hovering other options!)
fn test_hover_highlight_accuracy_rows_and_tiles() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 50.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var card = kui_decision_card::new("hover-dc");
    let base = kui_decision_card::root_eid("hover-dc");
    dc_frame(card, ui, dl, 1280.0, 760.0);

    // Initially option 0 is highlighted, options 1..3 are NOT
    assert(ui.nodes[find_node_by_eid(ui, kui_decision_card::opt_row_eid(base, 0))].style.selected);
    assert(!ui.nodes[find_node_by_eid(ui, kui_decision_card::opt_row_eid(base, 2))].style.selected);

    // Hover option 2 -> option 2 becomes highlighted, option 0 MUST NOT remain highlighted!
    hover_eid(ui, kui_decision_card::opt_row_eid(base, 2));
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(card.highlighted_opt == 2);
    assert(!ui.nodes[find_node_by_eid(ui, kui_decision_card::opt_row_eid(base, 0))].style.selected);
    assert(!ui.nodes[find_node_by_eid(ui, kui_decision_card::opt_row_eid(base, 1))].style.selected);
    assert(ui.nodes[find_node_by_eid(ui, kui_decision_card::opt_row_eid(base, 2))].style.selected);
    assert(!ui.nodes[find_node_by_eid(ui, kui_decision_card::opt_row_eid(base, 3))].style.selected);

    // Hover option 3 -> option 3 highlighted, option 0 & 2 NOT highlighted
    hover_eid(ui, kui_decision_card::opt_row_eid(base, 3));
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(card.highlighted_opt == 3);
    assert(!ui.nodes[find_node_by_eid(ui, kui_decision_card::opt_row_eid(base, 0))].style.selected);
    assert(!ui.nodes[find_node_by_eid(ui, kui_decision_card::opt_row_eid(base, 2))].style.selected);
    assert(ui.nodes[find_node_by_eid(ui, kui_decision_card::opt_row_eid(base, 3))].style.selected);

    // Page to Decision 1 (Pick wireframe tiles) -> hover tile 2 -> tile 0 MUST NOT remain highlighted!
    click_eid(ui, kui_decision_card::next_btn_eid(base));
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(card.cursor == 1 && card.highlighted_opt == 0);
    assert(ui.nodes[find_node_by_eid(ui, kui_decision_card::opt_tile_eid(base, 0))].style.selected);

    hover_eid(ui, kui_decision_card::opt_tile_eid(base, 2));
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(card.highlighted_opt == 2);
    assert(!ui.nodes[find_node_by_eid(ui, kui_decision_card::opt_tile_eid(base, 0))].style.selected);
    assert(!ui.nodes[find_node_by_eid(ui, kui_decision_card::opt_tile_eid(base, 1))].style.selected);
    assert(ui.nodes[find_node_by_eid(ui, kui_decision_card::opt_tile_eid(base, 2))].style.selected);
}

// 6. Floating Mode/Model popovers (click-outside & Escape) + floating toast echo, no layout shift & expiry
fn test_floating_popovers_and_timed_toast_lifecycle() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var card = kui_decision_card::new("pop-dc");
    let base = kui_decision_card::root_eid("pop-dc");
    let mode_trig = kui_decision_card::mode_trigger_eid(base);
    let mode_menu = kui_decision_card::mode_menu_eid(base);
    let model_trig = kui_decision_card::model_trigger_eid(base);
    let model_menu = kui_decision_card::model_menu_eid(base);
    let comp_box = kui_decision_card::composer_box_eid(base);

    dc_frame(card, ui, dl, 1280.0, 760.0);
    let comp_y_before = ui.bounds_of(comp_box).origin.y;
    let mode_y_before = ui.bounds_of(mode_trig).origin.y;
    assert(find_node_by_eid(ui, mode_menu) < 0);
    assert(find_node_by_eid(ui, model_menu) < 0);

    // Open Mode popover -> floats above trigger without shifting composer layout
    click_eid(ui, mode_trig);
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(card.mode_menu_open);
    let mm_idx = find_node_by_eid(ui, mode_menu);
    assert(mm_idx >= 0);
    assert(abs(ui.bounds_of(comp_box).origin.y - comp_y_before) < 0.5);
    assert(ui.bounds_of(mode_menu).origin.y + ui.bounds_of(mode_menu).size.height <= ui.bounds_of(mode_trig).origin.y + 1.0);

    // Escape closes Mode popover WITHOUT folding the decision card!
    press_key(ui, "Escape");
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(!card.mode_menu_open);
    assert(!card.is_folded());
    assert(find_node_by_eid(ui, mode_menu) < 0);

    // Reopen Mode popover -> click outside at (10, 10) dismisses it cleanly!
    click_eid(ui, mode_trig);
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(card.mode_menu_open);
    click_at(ui, 10.0, 10.0);
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(!card.mode_menu_open);
    assert(find_node_by_eid(ui, mode_menu) < 0);

    // Reopen Mode popover -> select "Auto-edit safe" (index 1)
    click_eid(ui, mode_trig);
    dc_frame(card, ui, dl, 1280.0, 760.0);
    click_eid(ui, kui_decision_card::mode_opt_eid(base, 1));
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(!card.mode_menu_open && card.composer_mode_idx == 1);
    assert(kui_ui::drawlist_has_text(dl, "Auto-edit safe"));

    // Open Model popover -> select "Gemini 3.1 Pro" (index 2)
    click_eid(ui, model_trig);
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(card.model_menu_open && !card.mode_menu_open);
    assert(find_node_by_eid(ui, model_menu) >= 0);
    click_eid(ui, kui_decision_card::model_opt_eid(base, 2));
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(!card.model_menu_open && card.composer_model_idx == 2);
    assert(kui_ui::drawlist_has_text(dl, "Gemini 3.1 Pro"));

    // Trigger floating toast via clicking option 0 ("kafka")
    click_eid(ui, kui_decision_card::opt_row_eid(base, 0));
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Answered: kafka"));
    let t_eid = kui_decision_card::toast_eid(base);
    let t_idx = find_node_by_eid(ui, t_eid);
    assert(t_idx >= 0 && ui.nodes[t_idx].style.overlay_layer);

    // Reopen Mode popover while toast is active: Mode popover stays anchored right above Mode trigger!
    click_eid(ui, mode_trig);
    dc_frame(card, ui, dl, 1280.0, 760.0);
    let m_trig_y = ui.bounds_of(mode_trig).origin.y;
    let m_menu_b = ui.bounds_of(mode_menu);
    let gap_trig_to_menu = m_trig_y - (m_menu_b.origin.y + m_menu_b.size.height);
    assert(gap_trig_to_menu >= 2.0 && gap_trig_to_menu <= 12.0);
    let _ = mode_y_before;

    // Hover toast -> pauses expiry timer even across +3.0s
    hover_eid(ui, t_eid);
    dc_frame(card, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(3.0);
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Answered: kafka"));

    // Move away -> toast expires cleanly after 2.60s!
    move_away(ui);
    dc_frame(card, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(2.70);
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(!kui_ui::drawlist_has_text(dl, "Answered: kafka"));
}

// 7. Desktop (1280x760) & Mobile (390x760, tiles_as_rows < 420px) responsive layout & proportional Slider thumb
fn test_desktop_mobile_responsive_layout_and_proportional_slider_thumb() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 60.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var card = kui_decision_card::new("resp-dc");
    let base = kui_decision_card::root_eid("resp-dc");

    // Desktop 1280x760: embeddable root (NOT full-viewport height or p.page bg!), max_w(600), row min_h >= 42
    dc_frame(card, ui, dl, 1280.0, 760.0);
    let root_idx = find_node_by_eid(ui, base);
    assert(root_idx >= 0);
    assert(ui.nodes[root_idx].style.bg.is_transparent());
    assert(ui.nodes[root_idx].layout_bounds.size.height < 700.0);
    let ws_b = ui.bounds_of(kui_decision_card::width_sensor_eid(base));
    assert(abs(ws_b.size.width - 600.0) < 1.0);
    let row0_b = ui.bounds_of(kui_decision_card::opt_row_eid(base, 0));
    assert(row0_b.size.height >= 42.0);
    assert_no_horizontal_overflow(ui, 1280.0);

    // Folded bar has rounded(14) and card shadow
    card.set_folded(true);
    dc_frame(card, ui, dl, 1280.0, 760.0);
    let f_idx = find_node_by_eid(ui, kui_decision_card::folded_dock_eid(base));
    assert(f_idx >= 0);
    assert(abs(ui.nodes[f_idx].style.corners.top_left - 14.0) < 0.1);
    assert(ui.nodes[f_idx].style.has_shadow);
    card.set_folded(false);

    // Navigate to Decision 1 (Pick wireframe tiles) at desktop 1280x760
    card.step_page(1);
    dc_frame(card, ui, dl, 1280.0, 760.0);
    let t0 = ui.bounds_of(kui_decision_card::opt_tile_eid(base, 0));
    let t1 = ui.bounds_of(kui_decision_card::opt_tile_eid(base, 1));
    let t2 = ui.bounds_of(kui_decision_card::opt_tile_eid(base, 2));
    assert(t0.size.width > 120.0 && t1.size.width > 120.0 && t2.size.width > 120.0);
    assert(t0.origin.x < t1.origin.x && t1.origin.x < t2.origin.x);
    assert(abs(t0.origin.y - t2.origin.y) < 1.0);
    assert_no_horizontal_overflow(ui, 1280.0);

    // Verify wireframe preview box height is 86.0px (matching `decision_card.rs:991`)
    var found_wf86 = false;
    var wi: i64 = 0;
    while wi < ui.nodes.len {
        if abs(ui.nodes[wi].layout_bounds.size.height - 86.0) < 0.2
            && abs(ui.nodes[wi].style.corners.top_left - 7.0) < 0.1
        {
            found_wf86 = true;
            break;
        }
        wi += 1;
    }
    assert(found_wf86);

    // Verify wireframe Slider thumb is positioned proportionally at 0.58 * track_width (NOT hardcoded 62px!)
    // Locate the 10x10 rounded-full thumb with border 2.0 and its 5.0-tall track ancestor
    var found_slider_desktop = false;
    var desktop_track_w: f32 = 0.0;
    var desktop_thumb_rel: f32 = 0.0;
    var ni: i64 = 0;
    while ni < ui.nodes.len {
        let nd .= ui.nodes[ni];
        if abs(nd.layout_bounds.size.width - 10.0) < 0.2
            && abs(nd.layout_bounds.size.height - 10.0) < 0.2
            && abs(nd.style.border_widths.top - 2.0) < 0.1
            && nd.parent >= 0
        {
            let ov = ui.nodes[nd.parent];
            if ov.parent >= 0 {
                let trk = ui.nodes[ov.parent];
                if abs(trk.layout_bounds.size.height - 5.0) < 0.2 && trk.layout_bounds.size.width > 40.0 {
                    desktop_track_w = trk.layout_bounds.size.width;
                    desktop_thumb_rel = (nd.layout_bounds.origin.x - trk.layout_bounds.origin.x) / desktop_track_w;
                    found_slider_desktop = true;
                    break;
                }
            }
        }
        ni += 1;
    }
    assert(found_slider_desktop);
    assert(abs(desktop_thumb_rel - 0.58) < 0.02);

    // Resize to narrow desktop 460x760 (still >= 420px -> tiles, smaller track width!) -> thumb MUST stay at 0.58!
    dc_frame(card, ui, dl, 460.0, 760.0);
    assert_no_horizontal_overflow(ui, 460.0);
    var found_slider_mid = false;
    var mid_track_w: f32 = 0.0;
    var mid_thumb_rel: f32 = 0.0;
    ni = 0;
    while ni < ui.nodes.len {
        let nd .= ui.nodes[ni];
        if abs(nd.layout_bounds.size.width - 10.0) < 0.2
            && abs(nd.layout_bounds.size.height - 10.0) < 0.2
            && abs(nd.style.border_widths.top - 2.0) < 0.1
            && nd.parent >= 0
        {
            let ov = ui.nodes[nd.parent];
            if ov.parent >= 0 {
                let trk = ui.nodes[ov.parent];
                if abs(trk.layout_bounds.size.height - 5.0) < 0.2 && trk.layout_bounds.size.width > 40.0 {
                    mid_track_w = trk.layout_bounds.size.width;
                    mid_thumb_rel = (nd.layout_bounds.origin.x - trk.layout_bounds.origin.x) / mid_track_w;
                    found_slider_mid = true;
                    break;
                }
            }
        }
        ni += 1;
    }
    assert(found_slider_mid);
    assert(mid_track_w < desktop_track_w - 20.0);
    assert(abs(mid_thumb_rel - 0.58) < 0.02);

    // Mobile 390x760 (< 420px): Pick tiles MUST collapse to vertical rows (`opt-0/1/2`, NO `tile-*`), zero overflow!
    dc_frame(card, ui, dl, 390.0, 760.0);
    assert(find_node_by_eid(ui, kui_decision_card::opt_tile_eid(base, 0)) < 0);
    assert(find_node_by_eid(ui, kui_decision_card::opt_row_eid(base, 0)) >= 0);
    assert(find_node_by_eid(ui, kui_decision_card::opt_row_eid(base, 1)) >= 0);
    assert(find_node_by_eid(ui, kui_decision_card::opt_row_eid(base, 2)) >= 0);
    assert_no_horizontal_overflow(ui, 390.0);

    // Check Choice, Approval, folded, and open Mode/Model popovers at mobile 390x760 -> zero overflow!
    card.step_page(-1);
    dc_frame(card, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);

    card.step_page(2);
    dc_frame(card, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);

    click_eid(ui, kui_decision_card::mode_trigger_eid(base));
    dc_frame(card, ui, dl, 390.0, 760.0);
    assert(card.mode_menu_open);
    assert_no_horizontal_overflow(ui, 390.0);

    click_eid(ui, kui_decision_card::model_trigger_eid(base));
    dc_frame(card, ui, dl, 390.0, 760.0);
    assert(card.model_menu_open);
    assert_no_horizontal_overflow(ui, 390.0);
}

// 8. Animations, reduced motion, loading skeletons, empty state, Dark theme, EN/ZH & demo slot isolation
fn test_motion_loading_empty_theme_i18n_and_demo() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui::theme_global_mut().reduced_motion = false;
    ui.reduced_motion = false;
    kui_ui::set_test_clock(true, 200.0);
    defer {
        kui_ui::set_test_clock(false);
        kui::theme_global_mut().reduced_motion = false;
        kui::set_ui_language(kui::UiLanguage.English);
        kui::reset_theme();
    }

    var card = kui_decision_card::new("anim-dc");
    let base = kui_decision_card::root_eid("anim-dc");

    // Active decisions with motion enabled request RAF
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);

    // Fold mid-flight animation: at +80ms both folded-dock and open-dock are in-flight (0 < opacity < 1)
    card.set_folded(true);
    dc_frame(card, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.08);
    dc_frame(card, ui, dl, 1280.0, 760.0);
    let f_node = find_node_by_eid(ui, kui_decision_card::folded_dock_eid(base));
    let o_node = find_node_by_eid(ui, kui_decision_card::open_dock_eid(base));
    assert(f_node >= 0 && o_node >= 0);
    let f_wrap = ui.nodes[f_node].parent;
    let o_wrap = ui.nodes[o_node].parent;
    assert(ui.nodes[f_wrap].style.opacity > 0.05 && ui.nodes[f_wrap].style.opacity < 0.99);
    assert(ui.nodes[o_wrap].style.opacity > 0.01 && ui.nodes[o_wrap].style.opacity < 0.95);

    // Settled (+1.0s): open-dock completely gone, folded-dock opacity == 1.0
    kui_ui::advance_test_clock(1.0);
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_decision_card::open_dock_eid(base)) < 0);
    assert(find_node_by_eid(ui, kui_decision_card::folded_dock_eid(base)) >= 0);

    // Answer all 3 decisions and settle (+3.0s) -> RAF stops cleanly (no infinite idle spin!)
    card.set_folded(false);
    card.submit_answer(kui_decision_card::answer_option("kafka"));
    card.submit_answer(kui_decision_card::answer_option("columns"));
    card.submit_answer(kui_decision_card::answer_approve());
    dc_frame(card, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(3.0);
    dc_frame(card, ui, dl, 1280.0, 760.0);
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);

    // Reduced motion via BOTH `ui.reduced_motion` and `kui::set_disabled_motion(true)` snaps instantaneously
    card.reset();
    ui.reduced_motion = true;
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);
    card.set_folded(true);
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_decision_card::open_dock_eid(base)) < 0);
    assert(find_node_by_eid(ui, kui_decision_card::folded_dock_eid(base)) >= 0);
    assert(!ui.needs_redraw);

    ui.reduced_motion = false;
    kui::theme_global_mut().reduced_motion = true;
    card.set_folded(false);
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_decision_card::folded_dock_eid(base)) < 0);
    assert(find_node_by_eid(ui, kui_decision_card::open_dock_eid(base)) >= 0);
    assert(!ui.needs_redraw);
    kui::theme_global_mut().reduced_motion = false;
    ui.reduced_motion = true;

    // Loading state (`600x220` + `600x96` on desktop, responsive zero-overflow on mobile 390)
    var load_card = kui_decision_card::new("load-dc").with_loading(true);
    let load_base = kui_decision_card::root_eid("load-dc");
    dc_frame(load_card, ui, dl, 1280.0, 760.0);
    let l_idx = find_node_by_eid(ui, kui_decision_card::loading_eid(load_base));
    assert(l_idx >= 0 && ui.nodes[l_idx].style.busy);
    let sk0 = ui.nodes[l_idx].first_child;
    let sk1 = ui.nodes[sk0].next_sibling;
    assert(abs(ui.nodes[sk0].layout_bounds.size.width - 600.0) < 1.0);
    assert(abs(ui.nodes[sk0].layout_bounds.size.height - 220.0) < 1.0);
    assert(abs(ui.nodes[sk1].layout_bounds.size.width - 600.0) < 1.0);
    assert(abs(ui.nodes[sk1].layout_bounds.size.height - 96.0) < 1.0);
    dc_frame(load_card, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);

    // Empty state (EN & ZH)
    var empty_card = kui_decision_card::new("empty-dc").with_empty(true);
    let empty_base = kui_decision_card::root_eid("empty-dc");
    dc_frame(empty_card, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_decision_card::empty_eid(empty_base)) >= 0);
    assert(kui_ui::drawlist_has_text(dl, "No open decisions"));

    // Localization via global `kui::set_ui_language(Chinese)` even when `ui.chinese == false`!
    ui.chinese = false;
    kui::set_ui_language(kui::UiLanguage.Chinese);
    dc_frame(empty_card, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "暂无待回答问题"));

    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "待你拍板"));
    assert(kui_ui::drawlist_has_text(dl, "数据采集流水线"));
    assert(kui_ui::drawlist_has_text(dl, "数据采集服务应当采用哪种消息队列？"));
    assert(kui_ui::drawlist_has_text(dl, "推荐"));
    assert(kui_ui::drawlist_has_text(dl, "稍后"));
    assert(kui_ui::drawlist_has_text(dl, "操作前询问"));
    assert(kui_ui::drawlist_has_text(dl, "其他 — 输入你自己的指令…"));
    assert(kui_ui::drawlist_has_text(dl, "继续追问或向运行中的智能体发送新指令…"));

    // Localization via `ui.chinese = true` when global is English
    kui::set_ui_language(kui::UiLanguage.English);
    ui.chinese = true;
    card.step_page(2);
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "生产环境发布"));
    assert(kui_ui::drawlist_has_text(dl, "批准发布"));
    assert(kui_ui::drawlist_has_text(dl, "暂缓发布"));
    ui.chinese = false;

    // Dark theme renders cleanly with dark surfaces
    kui::set_mode(kui::theme_global_mut(), kui::ThemeMode.Dark);
    ui.dark_mode = true;
    dc_frame(card, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Production release"));
    assert_no_horizontal_overflow(ui, 1280.0);
    kui::set_mode(kui::theme_global_mut(), kui::ThemeMode.Light);
    ui.dark_mode = false;

    // Session-isolated `demo(ui)` across preview slots 0 and 1
    var ui0 = kui_ui::Ui { .. };
    var ui1 = kui_ui::Ui { .. };
    var dl0 = kui_ui::DrawList { .. };
    var dl1 = kui_ui::DrawList { .. };
    kui::init(ui0);
    kui::init(ui1);
    ui0.reduced_motion = true;
    ui1.reduced_motion = true;
    ui0.preview_slot = 0;
    ui1.preview_slot = 1;

    demo_frame(ui0, dl0, 1280.0, 760.0);
    demo_frame(ui1, dl1, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl0, "Which queue should the ingest service use?"));
    assert(kui_ui::drawlist_has_text(dl1, "Which queue should the ingest service use?"));

    // Fold slot 0 only; slot 1 MUST stay expanded!
    let base0 = kui_decision_card::root_eid("decision-card");
    click_eid(ui0, kui_decision_card::later_btn_eid(base0));
    demo_frame(ui0, dl0, 1280.0, 760.0);
    demo_frame(ui1, dl1, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl0, "3 decisions waiting"));
    assert(kui_ui::drawlist_has_text(dl1, "Which queue should the ingest service use?"));
}
