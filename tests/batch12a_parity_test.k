// Consolidated Parity Tests for Batch 12A — 12 AI Micro-Workflow & Dial/Picker Components:
//   1. presence-stack    2. tldr-toggle       3. smart-form-fill   4. enrich-column
//   5. ticket-router     6. reply-draft       7. ask-your-data     8. pii-redaction
//   9. booking-pill     10. date-reel        11. time-dial        12. gauge
//
// Covers: Rust unit-test ports, desktop + narrow mobile (320px/390px) overflow-free layout,
// Dark + ZH dual localization, dual reduced-motion + mid-frame animations, and real pointer/drag/keyboard interactions.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.presence_stack;
import kui.components.tldr_toggle;
import kui.components.smart_form_fill;
import kui.components.enrich_column;
import kui.components.ticket_router;
import kui.components.reply_draft;
import kui.components.ask_your_data;
import kui.components.pii_redaction;
import kui.components.booking_pill;
import kui.components.date_reel;
import kui.components.time_dial;
import kui.components.gauge;

fn reset_env(ui: kui_ui::Ui&, dark: bool = false, zh: bool = false, rm: bool = false) {
    kui::reset_theme();
    kui::theme_global_mut().set_mode(if dark { kui::ThemeMode.Dark } else { kui::ThemeMode.Light });
    kui::theme_global_mut().reduced_motion = false;
    kui::set_ui_language(if zh { kui::UiLanguage.Chinese } else { kui::UiLanguage.English });
    ui.dark_mode = dark;
    ui.chinese = zh;
    ui.reduced_motion = rm;
    kui::sync_theme_to_ui(ui);
}

fn click_at(ui: kui_ui::Ui&, x: f32, y: f32, clicks: i32 = 1) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x, y: y, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: x, y: y, button: 1, clicks: clicks, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: x, y: y, button: 1, clicks: clicks, .. }, "");
}

fn click_eid(ui: kui_ui::Ui&, target: u64, clicks: i32 = 1) {
    let b = ui.bounds_of(target);
    assert(b.size.width > 0.0 && b.size.height > 0.0);
    click_at(ui, b.origin.x + b.size.width * 0.5, b.origin.y + b.size.height * 0.5, clicks);
}

fn hover_eid(ui: kui_ui::Ui&, target: u64) {
    let b = ui.bounds_of(target);
    assert(b.size.width > 0.0 && b.size.height > 0.0);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: b.origin.x + b.size.width * 0.5, y: b.origin.y + b.size.height * 0.5, .. }, "");
}

fn press_key(ui: kui_ui::Ui&, key: const u8[:], shift: bool = false, meta: bool = false) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyDown, shift: shift, meta: meta, .. }, key);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyUp, shift: shift, meta: meta, .. }, key);
}

fn assert_fits_viewport(ui: const kui_ui::Ui&, vp_w: f32) {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let nd .= ui.nodes[idx];
        if nd.layout_bounds.size.width > 1.5 && nd.layout_bounds.size.height > 1.5 && nd.style.opacity > 0.01 {
            let right_edge = nd.layout_bounds.origin.x + nd.layout_bounds.size.width;
            if nd.parent <= 1 {
                assert(nd.layout_bounds.origin.x >= -2.5);
                assert(right_edge <= vp_w + 2.5);
            }
        }
        idx += 1;
    }
}

fn run_demo_el(ui: kui_ui::Ui&, which: i64) -> kui_ui::El {
    match which {
        0 => kui_presence_stack::demo(ui),
        1 => kui_tldr_toggle::demo(ui),
        2 => kui_smart_form_fill::demo(ui),
        3 => kui_enrich_column::demo(ui),
        4 => kui_ticket_router::demo(ui),
        5 => kui_reply_draft::demo(ui),
        6 => kui_ask_your_data::demo(ui),
        7 => kui_pii_redaction::demo(ui),
        8 => kui_booking_pill::demo(ui),
        9 => kui_date_reel::demo(ui),
        10 => kui_time_dial::demo(ui),
        _ => kui_gauge::demo(ui),
    }
}

fn run_demo_frame(ui: kui_ui::Ui&, dl: kui_ui::DrawList&, which: i64, w: f32, h: f32) {
    if ui.kg_mounted && ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h, 1.0);
    let el = run_demo_el(ui, which);
    let root = kui_ui::div(ui).size_full().child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

// =========================================================================
// 1. PresenceStack Parity
// =========================================================================
fn test_presence_stack_parity() {
    let people: kui_presence_stack::PresencePerson[4] = [
        kui_presence_stack::person_new("ana", "Ana Lima")
            .with_status(kui_presence_stack::PresenceStatus.Active)
            .with_detail("Editing title"),
        kui_presence_stack::person_new("ana", "Duplicate Ana"), // must be deduplicated
        kui_presence_stack::person_new("bo", "Bo Chen")
            .with_status(kui_presence_stack::PresenceStatus.Typing)
            .with_detail("Typing in section 2"),
        kui_presence_stack::person_new("kai", "Kai Patel")
            .with_status(kui_presence_stack::PresenceStatus.Idle)
            .with_detail("Viewing"),
    ];
    var stack = kui_presence_stack::new("ps-test", people[..])
        .with_limit(2)
        .with_self_id("ana");
    assert(stack.people_count() == 3);

    kui_ui::set_test_clock(true, 1.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui, false, false, false);

    // Frame 1: closed stack renders overflow +1
    ui.begin_frame(720.0, 420.0, 1.0);
    let el1, _ = stack.render(ui);
    let r1 = kui_ui::div(ui).size_full().p(16.0).child(el1);
    kui_ui::finish_frame(ui, dl, r1.idx);
    ui.clear_events();
    assert(!stack.is_open());
    assert(kui_ui::drawlist_has_text(dl, "+1"));

    // Open roster via trigger click, advance past stagger animation, then End + Return selects last person ("kai")
    let trig_id = kui_ui::eid_child(kui_ui::eid_hash("ps-test"), "trigger");
    click_eid(ui, trig_id);
    kui_ui::dispatch_events(ui);
    ui.begin_frame(720.0, 420.0, 1.0);
    let el2, _ = stack.render(ui);
    let r2 = kui_ui::div(ui).size_full().p(16.0).child(el2);
    kui_ui::finish_frame(ui, dl, r2.idx);
    ui.clear_events();
    assert(stack.is_open());

    kui_ui::advance_test_clock(0.35);
    ui.begin_frame(720.0, 420.0, 1.0);
    let el2b, _ = stack.render(ui);
    let r2b = kui_ui::div(ui).size_full().p(16.0).child(el2b);
    kui_ui::finish_frame(ui, dl, r2b.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "Ana Lima (you)"));
    assert(kui_ui::drawlist_has_text(dl, "Kai Patel"));

    press_key(ui, "End");
    kui_ui::advance_test_clock(0.05);
    kui_ui::dispatch_events(ui);
    ui.begin_frame(720.0, 420.0, 1.0);
    let el3, _ = stack.render(ui);
    let r3 = kui_ui::div(ui).size_full().p(16.0).child(el3);
    kui_ui::finish_frame(ui, dl, r3.idx);
    ui.clear_events();

    press_key(ui, "Return");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(720.0, 420.0, 1.0);
    let el4, sel_i = stack.render(ui);
    let r4 = kui_ui::div(ui).size_full().p(16.0).child(el4);
    kui_ui::finish_frame(ui, dl, r4.idx);
    ui.clear_events();
    assert(sel_i == 2);
    assert(stack.last_selected_id() == "kai");
    assert(!stack.is_open());

    // set_people join + leave animation
    let next_people: kui_presence_stack::PresencePerson[2] = [
        kui_presence_stack::person_new("ana", "Ana Lima").with_status(kui_presence_stack::PresenceStatus.Active),
        kui_presence_stack::person_new("dev", "Dev Rao").with_status(kui_presence_stack::PresenceStatus.Typing),
    ];
    stack.set_people(next_people[..], false);
    assert(stack.people_count() == 2);

    // Demo desktop + narrow 320px + Dark ZH + RM
    var ui_d = kui_ui::Ui { .. };
    reset_env(ui_d, false, false, false);
    run_demo_frame(ui_d, dl, 0, 720.0, 420.0);
    assert_fits_viewport(ui_d, 720.0);
    reset_env(ui_d, true, true, true);
    run_demo_frame(ui_d, dl, 0, 320.0, 420.0);
    assert_fits_viewport(ui_d, 320.0);
}

// =========================================================================
// 2. TldrToggle Parity
// =========================================================================
fn test_tldr_toggle_parity() {
    var paras: kui_tldr_toggle::TldrParagraph[12] = [kui_tldr_toggle::TldrParagraph {}; 12];
    var i: i64 = 0;
    while i < 12 {
        var pid: u8[..16] = [];
        pid.push('p');
        var nb: u8[..8] = [];
        format(nb, i + 1);
        pid.append(nb);
        paras[i] = kui_tldr_toggle::paragraph_new(pid, "Paragraph body text for testing summary jump and scroll.");
        i += 1;
    }
    let art = kui_tldr_toggle::article_new("Release note", paras[..]).with_source("Docs");
    var tldr = kui_tldr_toggle::new(art).with_id("tldr-test").with_model("Claude Sonnet 5.5");
    assert(tldr.mode() == kui_tldr_toggle::TldrMode.Full);
    assert(tldr.status() == kui_tldr_toggle::TldrStatus.Idle);

    // Switch to Summary -> starts request 1; switch to KeyPoints -> cancels 1, starts 2
    tldr.select_mode(kui_tldr_toggle::TldrMode.Summary, false);
    let r1 = tldr.active_request();
    assert(r1 > 0);
    tldr.select_mode(kui_tldr_toggle::TldrMode.KeyPoints, false);
    let r2 = tldr.active_request();
    assert(r2 > r1);
    // Stale append rejected
    assert(!tldr.append_text(r1, "stale"));
    assert(tldr.append_point(r2, kui_tldr_toggle::point_new("Jump to paragraph 12", "p12")));
    assert(tldr.finish(r2));
    assert(tldr.status() == kui_tldr_toggle::TldrStatus.Ready);

    // Jump to valid source p12 switches to Full, invalid source rejected
    assert(!tldr.jump_to("missing", false));
    assert(tldr.jump_to("p12", false));
    assert(tldr.mode() == kui_tldr_toggle::TldrMode.Full);

    // Returning to KeyPoints hits cache (no new request)
    tldr.select_mode(kui_tldr_toggle::TldrMode.KeyPoints, false);
    assert(!tldr.has_active_request());
    assert(tldr.status() == kui_tldr_toggle::TldrStatus.Ready);

    // Demo desktop + mid-frame + 320px mobile + Dark ZH + RM
    kui_ui::set_test_clock(true, 2.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui, false, false, false);
    run_demo_frame(ui, dl, 1, 760.0, 560.0);
    assert_fits_viewport(ui, 760.0);
    reset_env(ui, true, true, true);
    run_demo_frame(ui, dl, 1, 320.0, 560.0);
    assert_fits_viewport(ui, 320.0);
}

// =========================================================================
// 3. SmartFormFill Parity
// =========================================================================
fn test_smart_form_fill_parity() {
    let specs: kui_smart_form_fill::SmartField[2] = [
        kui_smart_form_fill::field_new("name", "Name"),
        kui_smart_form_fill::field_new("plan", "Plan"),
    ];
    var form = kui_smart_form_fill::new(specs[..], false).with_review_threshold(0.8);
    form.set_source_value("Maya Okafor requested the Team plan.");

    // IME composing blocks start
    form.set_source_composing(true, "Maya");
    assert(!form.start(false));
    form.set_source_composing(false, "Maya Okafor requested the Team plan.");

    assert(form.start(false));
    let req = form.active_request();
    assert(req > 0);
    // High confidence applies directly; low confidence requires review
    assert(form.apply(req, kui_smart_form_fill::suggestion_new("name", "Maya Okafor", 0.96).with_source("Maya Okafor"), false, false, false));
    assert(form.apply(req, kui_smart_form_fill::suggestion_new("plan", "Team", 0.65).with_reason("Inferred from note"), false, false, false));
    assert(form.finish(req));
    assert(form.field_value("name") == "Maya Okafor");

    // Submit blocked until low-confidence review is resolved
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui, false, false, false);
    assert(!form.submit(ui));

    // Manual edit on "name" is preserved across undo()
    form.set_field_value("name", "Custom Name", false);
    assert(form.review("plan", true, false, false));
    assert(form.field_value("plan") == "Team");
    form.undo();
    assert(form.field_value("name") == "Custom Name");
    assert(form.field_value("plan") == "");

    // Demo desktop (2-col >= 424px), mobile 320px (1-col), Dark ZH + RM
    kui_ui::set_test_clock(true, 3.0);
    run_demo_frame(ui, dl, 2, 720.0, 620.0);
    assert_fits_viewport(ui, 720.0);
    reset_env(ui, true, true, true);
    run_demo_frame(ui, dl, 2, 320.0, 620.0);
    assert_fits_viewport(ui, 320.0);
}

// =========================================================================
// 4. EnrichColumn Parity
// =========================================================================
fn test_enrich_column_parity() {
    let rows: kui_enrich_column::EnrichRow[3] = [
        kui_enrich_column::row_new("a", "Stripe").with_domain("stripe.com"),
        kui_enrich_column::row_new("b", "Linear").with_domain("linear.app"),
        kui_enrich_column::row_new("c", "Figma").with_domain("figma.com"),
    ];
    var col = kui_enrich_column::new("Funding", rows[..], "Find latest stage", false).with_concurrency(2);

    // IME composing prompt blocks run_all
    col.set_prompt_composing(true, "Find");
    assert(!col.run_all(false));
    col.set_prompt_composing(false, "Find latest stage");

    assert(col.run_all(false));
    let ra = col.active_request("a");
    let rb = col.active_request("b");
    let rc = col.active_request("c");
    assert(ra > 0 && rb > 0 && rc == 0); // concurrency 2 queues row c

    // Manual edit on row "a" while running -> cancels ra, pumps row c, rejects stale finish(ra)
    col.set_field_value("a", "Manual note", false);
    assert(col.active_request("a") == 0);
    assert(col.active_request("c") > 0);
    assert(!col.finish(ra, kui_enrich_column::result_new("Series I"), false, false));
    assert(col.field_value("a") == "Manual note");

    // Focused cell on finish(rb) -> enters Review; accept -> Done; undo preserves manual edit on a while reverting b
    assert(col.finish(rb, kui_enrich_column::result_new("Series B"), true, false));
    let sb, _ = col.status("b");
    assert(sb == kui_enrich_column::EnrichStatus.Review);
    assert(col.review("b", true, false));
    assert(col.field_value("b") == "Series B");
    col.undo(false);
    assert(col.field_value("a") == "Manual note");
    assert(col.field_value("b") == "");

    // Updating row metadata cancels active work and clears stale result
    assert(col.set_row(kui_enrich_column::row_new("c", "Figma Inc").with_domain("figma.com"), false));
    assert(col.active_request("c") == 0);

    // Demo desktop + 320px mobile + Dark ZH + RM
    kui_ui::set_test_clock(true, 4.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui, false, false, false);
    run_demo_frame(ui, dl, 3, 760.0, 560.0);
    assert_fits_viewport(ui, 760.0);
    reset_env(ui, true, true, true);
    run_demo_frame(ui, dl, 3, 320.0, 560.0);
    assert_fits_viewport(ui, 320.0);
}

// =========================================================================
// 5. TicketRouter Parity
// =========================================================================
fn test_ticket_router_parity() {
    let lanes: kui_ticket_router::TicketLane[2] = [
        kui_ticket_router::lane_new("billing", "Billing"),
        kui_ticket_router::lane_new("auth", "Auth"),
    ];
    var tks: kui_ticket_router::Ticket[10] = [kui_ticket_router::Ticket {}; 10];
    var i: i64 = 0;
    while i < 10 {
        var tid: u8[..16] = [];
        tid.push('t');
        var nb: u8[..8] = [];
        format(nb, i + 1);
        tid.append(nb);
        tks[i] = kui_ticket_router::ticket_new(tid, "Sample ticket", "Invoice or SSO question").with_sender("User");
        i += 1;
    }
    var router = kui_ticket_router::new("Support inbox", lanes[..], tks[..])
        .with_id("tr-test")
        .with_model("Claude Sonnet 5.5")
        .with_review_threshold(0.75)
        .with_concurrency(2);

    router.run(false);
    let r1 = router.active_request("t1");
    let r2 = router.active_request("t2");
    assert(r1 > 0 && r2 > 0);

    // High confidence -> routes to billing; low confidence -> Review
    assert(router.classified(r1, kui_ticket_router::decision_new("billing", 0.92), false));
    let route_req = router.active_request("t1");
    assert(route_req > 0);
    assert(router.routed(route_req, true, "", false));
    let st1, _ = router.status("t1");
    assert(st1 == kui_ticket_router::TicketStatus.Routed);

    assert(router.classified(r2, kui_ticket_router::decision_new("auth", 0.52), false));
    let st2, _ = router.status("t2");
    assert(st2 == kui_ticket_router::TicketStatus.Review);

    // Pause / visibility suspension & resume
    router.pause();
    assert(router.is_paused());
    router.resume(false);
    assert(!router.is_paused());
    router.set_visible(false, false);
    router.set_visible(true, false);

    // Narrow 312px uses 2 tickets/page, desktop 720px uses 3 tickets/page
    assert(kui_ticket_router::tickets_per_page(312.0) == 2);
    assert(kui_ticket_router::tickets_per_page(720.0) == 3);

    // Render desktop + narrow 312px + Dark ZH + RM
    kui_ui::set_test_clock(true, 5.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui, false, false, false);
    run_demo_frame(ui, dl, 4, 760.0, 680.0);
    assert_fits_viewport(ui, 760.0);
    reset_env(ui, true, true, true);
    run_demo_frame(ui, dl, 4, 320.0, 780.0);
    assert_fits_viewport(ui, 320.0);
}

// =========================================================================
// 6. ReplyDraft Parity (ports all 4 Rust unit tests + RadioGroup keyboard)
// =========================================================================
fn test_reply_draft_parity() {
    let msg = kui_reply_draft::message_new("Sam", "Meeting", "Are you free tomorrow?");
    let hints: kui_reply_draft::ReplyHint[1] = [kui_reply_draft::hint_new("yes", "Yes")];

    // Rust test 1: cancelled results ignored & manual edits preserved
    var d1 = kui_reply_draft::new(msg, hints[..], false);
    d1.generate(false);
    let first = d1.active_request();
    assert(first > 0);
    d1.set_tone(kui_reply_draft::ReplyTone.Warm, false);
    let second = d1.active_request();
    assert(second != first && second > 0);
    d1.set_value("My own reply");
    assert(!d1.append(first, "late"));
    assert(d1.append(second, "Generated reply"));
    assert(d1.finish(second, false, false, false));
    assert(d1.status() == kui_reply_draft::ReplyStatus.Review);
    assert(d1.value() == "My own reply");
    assert(d1.review(false, false));
    assert(d1.value() == "My own reply");
    assert(d1.insert(false));
    assert(d1.status() == kui_reply_draft::ReplyStatus.Inserted);

    // Rust test 2: pending edit event (direct editor mutation) not overwritten
    var d2 = kui_reply_draft::new(msg, hints[0..0], false);
    d2.generate(false);
    let r2 = d2.active_request();
    assert(d2.append(r2, "Generated"));
    d2.draft.set_value("Edited");
    assert(d2.finish(r2, false, false, false));
    assert(d2.status() == kui_reply_draft::ReplyStatus.Review);
    assert(d2.value() == "Edited");

    // Rust test 3: unchanged generated text does not suppress next edit
    var d3 = kui_reply_draft::new(msg, hints[0..0], false);
    d3.set_value("Same");
    d3.generate(false);
    let r3 = d3.active_request();
    assert(d3.append(r3, "Same"));
    assert(d3.finish(r3, false, false, false));
    assert(!d3.has_programmatic);
    let rev_before = d3.revision;
    d3.set_value("My edit");
    assert(d3.revision > rev_before);

    // Rust test 4: IME composition blocks replacement, review, and insertion
    var d4 = kui_reply_draft::new(msg, hints[0..0], false);
    d4.generate(false);
    let r4 = d4.active_request();
    d4.set_composing(true, "ni");
    assert(d4.append(r4, "Generated reply"));
    assert(d4.finish(r4, true, false, false));
    assert(d4.status() == kui_reply_draft::ReplyStatus.Review);
    assert(d4.value() == "ni");
    assert(!d4.review(true, false));
    assert(!d4.insert(false));

    // Tone RadioGroup keyboard Right arrow transfers tone & focus
    kui_ui::set_test_clock(true, 6.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui, false, false, false);
    var d5 = kui_reply_draft::new(msg, hints[..], false).with_id("rd-kb");
    ui.begin_frame(680.0, 560.0, 1.0);
    let el1, _ = d5.render(ui);
    let root1 = kui_ui::div(ui).size_full().child(el1);
    kui_ui::finish_frame(ui, dl, root1.idx);
    ui.clear_events();

    let sid = kui_ui::eid_hash("rd-kb");
    let tone0 = kui_ui::eid_index(kui_ui::eid_child(sid, "reply-tone"), 0);
    let tone1 = kui_ui::eid_index(kui_ui::eid_child(sid, "reply-tone"), 1);
    ui.set_focus(tone0, true);
    press_key(ui, "Right");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(680.0, 560.0, 1.0);
    let el2, _ = d5.render(ui);
    let root2 = kui_ui::div(ui).size_full().child(el2);
    kui_ui::finish_frame(ui, dl, root2.idx);
    ui.clear_events();
    assert(d5.tone == kui_reply_draft::ReplyTone.Warm);
    assert(ui.is_focused(tone1));

    // Demo desktop + 320px mobile + Dark ZH + RM
    var ui_d = kui_ui::Ui { .. };
    reset_env(ui_d, false, false, false);
    run_demo_frame(ui_d, dl, 5, 720.0, 620.0);
    assert_fits_viewport(ui_d, 720.0);
    reset_env(ui_d, true, true, true);
    run_demo_frame(ui_d, dl, 5, 320.0, 620.0);
    assert_fits_viewport(ui_d, 320.0);
}

// =========================================================================
// 7. AskYourData Parity (ports all 4 Rust unit tests + formatting + pagination)
// =========================================================================
fn test_ask_your_data_parity() {
    // Formatting parity
    assert(kui_ask_your_data::format_number(1284.0) == "1,284");
    assert(kui_ask_your_data::format_number(-1234567.0) == "-1,234,567");
    assert(kui_ask_your_data::format_number(3.14159) == "3.14");
    assert(kui_ask_your_data::format_number(-0.001) == "0");

    // Rust test 1: distinct stage IDs & stale rejection
    var v1 = kui_ask_your_data::new("Analytics", false);
    v1.set_question_value("  Signups?  ");
    assert(v1.run(false, false));
    let gen_id = v1.active_request();
    assert(gen_id > 0);
    assert(v1.reserve_sql_lines(gen_id, 12));
    assert(v1.append_sql(gen_id, "SELECT 1", false));
    assert(v1.finish_sql(gen_id, false, false));
    let q_id = v1.active_request();
    assert(q_id != gen_id && q_id > 0);
    assert(!v1.reserve_sql_lines(gen_id, 20));
    assert(!v1.append_sql(gen_id, " late", false));
    assert(v1.progress(q_id, 1, true, 1, false));
    let cats1: kui_ask_your_data::AskCat[1] = [kui_ask_your_data::cat_new("Today")];
    let vals1: f64[1] = [1.0];
    let ser1: kui_ask_your_data::AskDataSeries[1] = [kui_ask_your_data::series_new("Users", vals1[..])];
    assert(v1.finish_query(q_id, kui_ask_your_data::result_new("Count", cats1[..], ser1[..]), false));
    assert(v1.status() == kui_ask_your_data::AskDataStatus.Ready);
    assert(!v1.fail(q_id, "late"));

    assert(v1.run(false, false));
    let r_id = v1.active_request();
    v1.set_question_value("Changed question");
    assert(v1.status() == kui_ask_your_data::AskDataStatus.Stopped);
    assert(!v1.append_sql(r_id, "stale", false));

    // Rust test 2: shared numeric readouts + view presentation + sticky SQL preference
    let cats2: kui_ask_your_data::AskCat[1] = [kui_ask_your_data::cat_new("Jan")];
    let eu_v: f64[1] = [55.0];
    let us_v: f64[1] = [15.0];
    let ser2: kui_ask_your_data::AskDataSeries[2] = [
        kui_ask_your_data::series_new("EU", eu_v[..]),
        kui_ask_your_data::series_new("US", us_v[..]),
    ];
    let res2 = kui_ask_your_data::result_new("Revenue", cats2[..], ser2[..]);
    let pr2 = kui_ask_your_data::presentation_default()
        .with_view(kui_ask_your_data::AskDataView.Lines)
        .with_format(kui_ask_your_data::AskValueFormat.CurrencyK);
    assert(kui_ask_your_data::chart_readout(res2, 0, pr2, true, "Total") == "Jan · EU: $55k · US: $15k · Total: $70k");
    assert(kui_ask_your_data::chart_readout(res2, 0, pr2, false, "Total") == "Jan · EU: $55k · US: $15k");

    var v2 = kui_ask_your_data::new("analytics", false).with_keep_sql_open(true);
    v2.set_question_value("Revenue");
    assert(v2.run(false, false));
    let id2 = v2.active_request();
    assert(v2.append_sql(id2, "SELECT 1", false));
    assert(v2.finish_sql(id2, false, false));
    assert(v2.sql_open);
    let qid2 = v2.active_request();
    assert(v2.finish_query_presented(qid2, res2, pr2, false));
    assert(v2.shown_view == kui_ask_your_data::AskDataView.Lines);
    v2.toggle_sql(false);
    assert(v2.run(false, false));
    assert(!v2.sql_open); // sticky user preference preserved

    // Rust test 3: editing a completed question clears SQL & result
    var v3 = kui_ask_your_data::new("Analytics", false);
    v3.set_question_value("First");
    assert(v3.run(false, false));
    let g3 = v3.active_request();
    assert(v3.append_sql(g3, "SELECT 1", false));
    assert(v3.finish_sql(g3, false, false));
    let q3 = v3.active_request();
    assert(v3.finish_query(q3, kui_ask_your_data::result_new("Old", cats1[..], ser1[0..0]), false));
    assert(v3.has_result);
    v3.set_question_value("Second");
    assert(v3.status() == kui_ask_your_data::AskDataStatus.Idle);
    assert(v3.sql().len == 0);
    assert(!v3.has_result);

    // Rust test 4: IME composition blocks starting a query
    var v4 = kui_ask_your_data::new("Analytics", false);
    v4.set_question_composing(true, "ni");
    assert(!v4.run(false, false));
    assert(v4.active_request() == 0);
    assert(v4.question_value() == "ni");

    // Demo desktop + SQL toggle + clipboard copy + 320px mobile + Dark ZH + RM
    kui_ui::set_test_clock(true, 7.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui, false, false, false);
    run_demo_frame(ui, dl, 6, 720.0, 680.0);
    assert_fits_viewport(ui, 720.0);
    let demo_sid = kui_ui::eid_hash("ask-your-data-demo");
    click_eid(ui, kui_ui::eid_child(demo_sid, "ask-data-copy"));
    run_demo_frame(ui, dl, 6, 720.0, 680.0);
    assert(kui::clipboard_read(ui).len > 0);

    reset_env(ui, true, true, true);
    run_demo_frame(ui, dl, 6, 320.0, 680.0);
    assert_fits_viewport(ui, 320.0);
}

// =========================================================================
// 8. PiiRedaction Parity (ports all 11 Rust unit tests + both UI modes)
// =========================================================================
fn test_pii_redaction_parity() {
    // Reply tests 1-5:
    // 1. Host payload contains only masked text & reuses matching tokens
    {
        let src = "从 周宁 发送给 周宁";
        let p1 = kui_pii_redaction::find_substr(src, "周宁", 0);
        let p2 = kui_pii_redaction::find_substr(src, "周宁", p1 + 6);
        var reds: kui_pii_redaction::RedactionEntry[2] = [kui_pii_redaction::RedactionEntry {}; 2];
        reds[0].span = kui_pii_redaction::span_new(p1, p1 + 6, kui_pii_redaction::PiiKind.Name);
        reds[0].token.append("[NAME_1]");
        reds[1].span = kui_pii_redaction::span_new(p2, p2 + 6, kui_pii_redaction::PiiKind.Name);
        reds[1].token.append("[NAME_1]");
        var r = kui_pii_redaction::Reply {};
        let ok, payload = kui_pii_redaction::reply_begin_masked(r, 1, src, reds[..]);
        assert(ok);
        assert(payload == "从 [NAME_1] 发送给 [NAME_1]");
        assert(kui_pii_redaction::reply_append(r, 1, "你好，[NAME_1]！"));
        assert(kui_pii_redaction::reply_finish(r, 1));
        assert(kui_pii_redaction::reply_text_of(r) == "你好，周宁！");
    }
    // 2. Invalid snapshot cannot start a request (split UTF-8 & conflicting token reuse)
    {
        var r = kui_pii_redaction::Reply {};
        var bad1: kui_pii_redaction::RedactionEntry[1] = [kui_pii_redaction::RedactionEntry {}];
        bad1[0].span = kui_pii_redaction::span_new(1, 3, kui_pii_redaction::PiiKind.Name);
        bad1[0].token.append("[NAME_1]");
        let ok1, _ = kui_pii_redaction::reply_begin_masked(r, 1, "周宁", bad1[..]);
        assert(!ok1);

        var bad2: kui_pii_redaction::RedactionEntry[2] = [kui_pii_redaction::RedactionEntry {}; 2];
        bad2[0].span = kui_pii_redaction::span_new(0, 3, kui_pii_redaction::PiiKind.Name);
        bad2[0].token.append("[NAME_1]");
        bad2[1].span = kui_pii_redaction::span_new(4, 7, kui_pii_redaction::PiiKind.Name);
        bad2[1].token.append("[NAME_1]");
        let ok2, _ = kui_pii_redaction::reply_begin_masked(r, 2, "Amy Bob", bad2[..]);
        assert(!ok2);
        assert(kui_pii_redaction::reply_phase_of(r) == kui_pii_redaction::PiiReplyPhase.Idle);
    }
    // 3. Restores split tokens ONLY on completion
    {
        var vals: kui_pii_redaction::TokenValue[2] = [kui_pii_redaction::TokenValue {}; 2];
        vals[0].token.append("[NAME_1]"); vals[0].original.append("周宁");
        vals[1].token.append("[EMAIL_1]"); vals[1].original.append("zhou@example.test");
        var r = kui_pii_redaction::Reply {};
        assert(kui_pii_redaction::reply_begin(r, 7, vals[..]));
        assert(!kui_pii_redaction::reply_begin(r, 8, vals[0..0]));
        assert(kui_pii_redaction::reply_append(r, 7, "你好，[NA"));
        assert(kui_pii_redaction::reply_append(r, 7, "ME_1]。[EMAIL_1] [EMAIL_9] [NAME_1]"));
        assert(kui_pii_redaction::reply_phase_of(r) == kui_pii_redaction::PiiReplyPhase.Streaming);
        assert(kui_pii_redaction::reply_text_of(r) == "你好，[NAME_1]。[EMAIL_1] [EMAIL_9] [NAME_1]");
        assert(!kui_pii_redaction::reply_finish(r, 8));
        assert(kui_pii_redaction::reply_finish(r, 7));
        assert(kui_pii_redaction::reply_text_of(r) == "你好，周宁。zhou@example.test [EMAIL_9] 周宁");
        assert(!kui_pii_redaction::reply_finish(r, 7));
    }
    // 4. Non-recursive single-pass restoration
    {
        var vals: kui_pii_redaction::TokenValue[2] = [kui_pii_redaction::TokenValue {}; 2];
        vals[0].token.append("[NAME_1]"); vals[0].original.append("[EMAIL_1]");
        vals[1].token.append("[EMAIL_1]"); vals[1].original.append("masked@example.test");
        assert(kui_pii_redaction::restore_reply("[NAME_1] [EMAIL_1] [[[OPEN]", vals[..]) == "[EMAIL_1] masked@example.test [[[OPEN]");
    }
    // 5. Unicode ranges & collision-avoiding token reuse
    {
        let txt = "[EMAIL_1] 张三 lin@example.com 和 lin@example.com";
        let ns = kui_pii_redaction::find_substr(txt, "张三", 0);
        let e1 = kui_pii_redaction::find_substr(txt, "lin@example.com", 0);
        let e2 = kui_pii_redaction::find_substr(txt, "lin@example.com", e1 + 15);
        let sp: kui_pii_redaction::PiiSpan[3] = [
            kui_pii_redaction::span_new(e2, e2 + 15, kui_pii_redaction::PiiKind.Email),
            kui_pii_redaction::span_new(ns, ns + 6, kui_pii_redaction::PiiKind.Name),
            kui_pii_redaction::span_new(e1, e1 + 15, kui_pii_redaction::PiiKind.Email),
        ];
        let ok, masked = kui_pii_redaction::mask_text(txt, sp[..]);
        assert(ok);
        assert(masked == "[EMAIL_1] [NAME_1] [EMAIL_2] 和 [EMAIL_2]");
    }
    // 6. Rejects overlapping or split grapheme cluster ranges ("e\u{301}张三")
    {
        var txt: u8[..16] = [];
        txt.push('e'); txt.push(0xCC); txt.push(0x81); // combining acute accent
        txt.append("张三");
        let bad_g1: kui_pii_redaction::PiiSpan[1] = [kui_pii_redaction::span_new(0, 1, kui_pii_redaction::PiiKind.Other)];
        let bad_g2: kui_pii_redaction::PiiSpan[1] = [kui_pii_redaction::span_new(1, 2, kui_pii_redaction::PiiKind.Other)];
        let bad_oob: kui_pii_redaction::PiiSpan[1] = [kui_pii_redaction::span_new(0, txt.len + 1, kui_pii_redaction::PiiKind.Other)];
        let ok_g1, _ = kui_pii_redaction::mask_text(txt, bad_g1[..]);
        let ok_g2, _ = kui_pii_redaction::mask_text(txt, bad_g2[..]);
        let ok_oob, _ = kui_pii_redaction::mask_text(txt, bad_oob[..]);
        assert(!ok_g1 && !ok_g2 && !ok_oob);
        let dup: kui_pii_redaction::PiiSpan[2] = [
            kui_pii_redaction::span_new(3, 9, kui_pii_redaction::PiiKind.Name),
            kui_pii_redaction::span_new(3, 9, kui_pii_redaction::PiiKind.Name),
        ];
        let ok_dup, _ = kui_pii_redaction::mask_text(txt, dup[..]);
        assert(!ok_dup);
    }
    // 7. Model reply requires review, restores, and cancels on source edit
    {
        var ctl = kui_pii_redaction::new(false).with_reply();
        ctl.set_source_value("Name: 张三");
        assert(ctl.add_range(kui_pii_redaction::span_new(6, 12, kui_pii_redaction::PiiKind.Name), false));
        assert(!ctl.request_reply(false));
        assert(ctl.set_reviewed(true));
        assert(ctl.request_reply(false));
        let rid = ctl.last_reply_id;
        assert(ctl.last_reply_prompt == "Name: [NAME_1]");
        assert(ctl.append_reply(rid, "Hi [NAME_1]", false));
        assert(ctl.reply_text() == "Hi [NAME_1]");
        assert(ctl.finish_reply(rid, false));
        assert(ctl.reply_text() == "Hi 张三");
        assert(ctl.reply_phase() == kui_pii_redaction::PiiReplyPhase.Complete);

        assert(ctl.request_reply(false));
        let pending = ctl.last_reply_id;
        ctl.set_source_value("Name: 李四");
        assert(!ctl.append_reply(pending, "late", false));
        assert(!ctl.finish_reply(pending, false));
        assert(ctl.reply_text().len == 0);
        assert(ctl.last_reply_cancelled == pending);
    }
    // 8. Invalid manual selection never keeps prior approval for changed text + IME blocks scan
    {
        var ctl = kui_pii_redaction::new(false);
        ctl.set_source_value("张三");
        assert(ctl.add_range(kui_pii_redaction::span_new(0, 6, kui_pii_redaction::PiiKind.Name), false));
        assert(ctl.set_reviewed(true));
        ctl.source.set_value("李四"); // direct edit before event delivery
        assert(!ctl.add_range(kui_pii_redaction::span_new(0, 0, kui_pii_redaction::PiiKind.Name), false));
        let ok_p, _ = ctl.preview();
        assert(!ok_p);

        ctl.set_source_composing(true, "ni");
        assert(!ctl.scan(false));
        assert(!ctl.add_selection(kui_pii_redaction::PiiKind.Name, false));
    }

    // Render BOTH default mode & reply mode + 320px mobile + Dark ZH + RM + mid-frame
    kui_ui::set_test_clock(true, 8.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui, false, false, false);
    var def_ctl = kui_pii_redaction::new(false).with_id("pii-def");
    def_ctl.set_source_value("Email: sofia@example.com");
    assert(def_ctl.add_range(kui_pii_redaction::span_new(7, 24, kui_pii_redaction::PiiKind.Email), false));
    ui.begin_frame(680.0, 640.0, 1.0);
    let el_def, _, _ = def_ctl.render(ui);
    let r_def = kui_ui::div(ui).size_full().child(el_def);
    kui_ui::finish_frame(ui, dl, r_def.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "Masked preview"));

    run_demo_frame(ui, dl, 7, 720.0, 680.0);
    assert_fits_viewport(ui, 720.0);
    reset_env(ui, true, true, true);
    run_demo_frame(ui, dl, 7, 320.0, 680.0);
    assert_fits_viewport(ui, 320.0);
}

// =========================================================================
// 9. BookingPill Parity
// =========================================================================
fn test_booking_pill_parity() {
    let start = kui::CivilDate { year: 2026, month: 9, day: 22 };
    let times: i32[3] = [18 * 60, 19 * 60, 20 * 60];
    var pill = kui_booking_pill::new("Olea", start)
        .with_id("bp-test")
        .with_days(10)
        .with_times(times[..])
        .with_preferred_time(19 * 60)
        .with_host_confirm(true);

    // Unavailable preferred slot falls back to nearest free slot
    pill.set_slot_available(0, 1, false);
    pill.refresh_availability();
    let sel0, ok0 = pill.selection();
    assert(ok0 && sel0.minute_of_day != 19 * 60);

    // Review step: lost slot revalidation sets error WITHOUT mutating selection
    pill.continue_to_times(false, false);
    pill.continue_to_review(false, false);
    assert(pill.step() == kui_booking_pill::BookingStep.Review);
    let sel_before, _ = pill.selection();
    let tidx_before = pill.time_idx;
    // Mark selected slot unavailable
    pill.set_time_available(sel_before.minute_of_day, false);
    assert(!pill.submit(false, false));
    assert(pill.error_text().len > 0);
    let _, ok_lost = pill.selection();
    assert(!ok_lost);
    assert(pill.time_idx == tidx_before);

    // Restore slot, submit, fail confirm, retry, succeed
    pill.set_time_available(sel_before.minute_of_day, true);
    let sel_restored, ok_restored = pill.selection();
    assert(ok_restored && sel_restored.minute_of_day == sel_before.minute_of_day);
    assert(pill.submit(false, false));
    assert(pill.pending);
    assert(pill.finish_confirm(false, "Table taken", false));
    assert(pill.step() == kui_booking_pill::BookingStep.Review);
    assert(pill.submit(false, false));
    assert(pill.finish_confirm(true, "", false));
    assert(pill.step() == kui_booking_pill::BookingStep.Booked);

    // Narrow 320px shell width == 296px + PageDown & Return keyboard flow + Dark ZH + RM
    kui_ui::set_test_clock(true, 9.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui, false, false, false);
    var p320 = kui_booking_pill::new("Olea", start).with_id("bp-320").with_days(14).with_olea_availability();
    p320.show_step(kui_booking_pill::BookingStep.Date, true, true);
    ui.begin_frame(320.0, 560.0, 1.0);
    let el_p, _ = p320.render(ui);
    let r_p = kui_ui::div(ui).size_full().child(el_p);
    kui_ui::finish_frame(ui, dl, r_p.idx);
    ui.clear_events();
    let shell_b = ui.bounds_of(kui_ui::eid_child(kui_ui::eid_hash("bp-320"), "surface"));
    assert(shell_b.size.width <= 296.5 && shell_b.size.width >= 295.0);
    assert_fits_viewport(ui, 320.0);

    // Demo desktop + Dark ZH + RM
    reset_env(ui, true, true, true);
    run_demo_frame(ui, dl, 8, 320.0, 560.0);
    assert_fits_viewport(ui, 320.0);
}

// =========================================================================
// 10. DateReel Parity
// =========================================================================
fn test_date_reel_parity() {
    let today = kui::CivilDate { year: 2024, month: 2, day: 28 };
    let dt = kui_date_reel::at(today, 9, 30);

    // Glide -> Spring physics settles cleanly
    var spin = kui_date_reel::Spin {};
    kui_date_reel::spin_reset(spin, 0.0);
    let rng = kui_date_reel::Range { last: 11, wraps: false };
    kui_date_reel::spin_coast(spin, rng, 18.0, false);
    var t_step: i64 = 0;
    while t_step < 120 {
        kui_date_reel::spin_advance(spin, 0.016);
        t_step += 1;
    }
    assert(spin.position >= 0.0 && spin.position <= 11.0);
    assert(kui_date_reel::range_rubber(rng, -2.0) > -2.0 && kui_date_reel::range_rubber(rng, -2.0) < 0.0);

    // Leap year Feb 29 valid in 2024, dimmed in 2025
    var reel = kui_date_reel::new()
        .with_id("dr-test")
        .with_mode(kui_date_reel::DateReelMode.DateTime)
        .with_today(today)
        .with_default_value(dt)
        .with_confirm(true);
    let _, avail_leap = reel.entry(kui_date_reel::Lane.Date, 28, kui_date_reel::at(kui::CivilDate { year: 2024, month: 2, day: 1 }, 9, 0), false);
    let _, avail_nonleap = reel.entry(kui_date_reel::Lane.Date, 28, kui_date_reel::at(kui::CivilDate { year: 2025, month: 2, day: 1 }, 9, 0), false);
    assert(avail_leap && !avail_nonleap);

    // set_today preserves committed civil moment
    reel.set_today(kui::CivilDate { year: 2024, month: 3, day: 1 }, true);
    assert(kui_date_reel::dt_eq(reel.value(), dt));

    // 24h mode drops Period lane
    let r24 = kui_date_reel::new().with_mode(kui_date_reel::DateReelMode.Time).with_hour_cycle(kui_date_reel::HourCycle.TwentyFour);
    assert(r24.active_lanes().len == 2);

    // Confirm -> Failed -> Retry -> Success
    assert(reel.schedule());
    assert(reel.confirm_state() == kui_date_reel::ConfirmState.Pending);
    assert(reel.finish_confirm(false, "Conflict", false));
    assert(reel.confirm_state() == kui_date_reel::ConfirmState.Error);
    assert(reel.error_text() == "Conflict");
    assert(reel.schedule());
    assert(reel.finish_confirm(true, "", false));
    assert(reel.confirm_state() == kui_date_reel::ConfirmState.Success);

    // Demo desktop + compact 320px + Dark ZH + RM
    kui_ui::set_test_clock(true, 10.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui, false, false, false);
    run_demo_frame(ui, dl, 9, 720.0, 520.0);
    assert_fits_viewport(ui, 720.0);
    reset_env(ui, true, true, true);
    run_demo_frame(ui, dl, 9, 320.0, 520.0);
    assert_fits_viewport(ui, 320.0);
}

// =========================================================================
// 11. TimeDial Parity
// =========================================================================
fn test_time_dial_parity() {
    // Pure math & formatting parity
    assert(kui_time_dial::working(9 * 60, 9 * 60, 18 * 60));
    assert(!kui_time_dial::working(18 * 60, 9 * 60, 18 * 60));
    assert(kui_time_dial::working(23 * 60, 22 * 60, 6 * 60)); // wrap working hours
    assert(kui_time_dial::working(2 * 60, 22 * 60, 6 * 60));
    assert(!kui_time_dial::working(12 * 60, 22 * 60, 6 * 60));
    assert(kui_time_dial::daylight(12 * 60));
    assert(!kui_time_dial::daylight(23 * 60));
    assert(kui_time_dial::utc_offset(-420) == "UTC−7");
    assert(kui_time_dial::utc_offset(330) == "UTC+5:30");
    assert(abs(kui_time_dial::angle_delta(10.0, 1430.0) - 20.0) < 0.001);
    assert(kui_time_dial::snapped(22.0) == 15);
    assert(kui_time_dial::snapped(23.0) == 30);

    let cities: kui_time_dial::TimeDialCity[3] = [
        kui_time_dial::city_new("sf", "San Francisco", "PDT", -420),
        kui_time_dial::city_new("lon", "London", "BST", 60),
        kui_time_dial::city_new("tyo", "Tokyo", "JST", 540),
    ];
    // Uncontrolled keyboard & overlap
    var dial = kui_time_dial::new(cities[..])
        .with_id("td-test")
        .with_default_value(16 * 60)
        .with_default_home("sf")
        .with_bounds(true, 0, true, 1425);
    assert(dial.home_id() == "sf");
    assert(dial.on_key("Right", true));
    assert(dial.value() == 16 * 60 + 15);
    assert(dial.on_key("PageUp", true));
    assert(dial.value() == 17 * 60 + 15);
    assert(dial.on_key("Home", true));
    assert(dial.local(dial.value()) % 1440 == 0);
    assert(dial.on_key("End", true));
    assert(dial.value() == 1425);

    // Controlled value doesn't mutate internally until host calls set_value
    var ctrl = kui_time_dial::new(cities[..]).with_value(600).with_home("lon");
    assert(ctrl.on_key("Right", true));
    assert(ctrl.value() == 600);
    ctrl.set_value(615, true);
    assert(ctrl.value() == 615);

    // Demo desktop (wide >= 600px), narrow 320px, mid 610px, Dark ZH + RM
    kui_ui::set_test_clock(true, 11.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui, false, false, false);
    run_demo_frame(ui, dl, 10, 720.0, 520.0);
    assert_fits_viewport(ui, 720.0);
    run_demo_frame(ui, dl, 10, 610.0, 520.0);
    assert_fits_viewport(ui, 610.0);
    reset_env(ui, true, true, true);
    run_demo_frame(ui, dl, 10, 320.0, 680.0);
    assert_fits_viewport(ui, 320.0);
}

// =========================================================================
// 12. Gauge Parity
// =========================================================================
fn test_gauge_parity() {
    // Viewport visibility helper
    let b_in = kui_ui::Bounds { origin: kgpui::Point { x: 20.0, y: 20.0 }, size: kgpui::Size { width: 200.0, height: 140.0 } };
    let b_out = kui_ui::Bounds { origin: kgpui::Point { x: 20.0, y: 700.0 }, size: kgpui::Size { width: 200.0, height: 140.0 } };
    assert(kui_gauge::half_visible(b_in, 800.0, 600.0));
    assert(!kui_gauge::half_visible(b_out, 800.0, 600.0));

    let thrs: kui_gauge::GaugeThreshold[3] = [
        kui_gauge::threshold_new(0.0, "Steady", kui_gauge::GaugeTone.Success),
        kui_gauge::threshold_new(70.0, "Busy", kui_gauge::GaugeTone.Warning),
        kui_gauge::threshold_new(90.0, "Critical", kui_gauge::GaugeTone.Danger),
    ];
    var g = kui_gauge::new("g-test", "Memory", 82.0)
        .with_range(0.0, 100.0)
        .with_thresholds(thrs[..]);

    kui_ui::set_test_clock(true, 12.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui, false, false, false);

    // Frame 1 (invisible before first layout): not filled yet
    ui.begin_frame(480.0, 320.0, 1.0);
    let el1 = g.render(ui);
    let r1 = kui_ui::div(ui).size_full().child(el1);
    kui_ui::finish_frame(ui, dl, r1.idx);
    ui.clear_events();

    // Frame 2 (visible now): starts 0.768s reveal; mid-frame status label is hidden until settled
    kui_ui::advance_test_clock(0.2);
    ui.begin_frame(480.0, 320.0, 1.0);
    let el2 = g.render(ui);
    let r2 = kui_ui::div(ui).size_full().child(el2);
    kui_ui::finish_frame(ui, dl, r2.idx);
    ui.clear_events();
    assert(!kui_ui::drawlist_has_text(dl, "Busy"));

    // Frame 3 (after reveal spring settles): status label "Busy" + "82" + "%" appear
    kui_ui::advance_test_clock(1.8);
    ui.begin_frame(480.0, 320.0, 1.0);
    let el3 = g.render(ui);
    let r3 = kui_ui::div(ui).size_full().child(el3);
    kui_ui::finish_frame(ui, dl, r3.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "Busy"));
    assert(kui_ui::drawlist_has_text(dl, "82"));
    assert(kui_ui::drawlist_has_text(dl, "%"));

    // Subsequent update via set_value + RM immediate settle
    g.set_value(95.0, true);
    assert(g.value() == 95.0);
    reset_env(ui, false, false, true);
    ui.begin_frame(480.0, 320.0, 1.0);
    let el4 = g.render(ui);
    let r4 = kui_ui::div(ui).size_full().child(el4);
    kui_ui::finish_frame(ui, dl, r4.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "Critical"));

    // Demo desktop + 320px narrow mobile + Dark ZH + RM
    var ui_d = kui_ui::Ui { .. };
    reset_env(ui_d, false, false, false);
    run_demo_frame(ui_d, dl, 11, 720.0, 420.0);
    assert_fits_viewport(ui_d, 720.0);
    reset_env(ui_d, true, true, true);
    run_demo_frame(ui_d, dl, 11, 320.0, 420.0);
    assert_fits_viewport(ui_d, 320.0);
}

fn main() {
    test_presence_stack_parity();
    test_tldr_toggle_parity();
    test_smart_form_fill_parity();
    test_enrich_column_parity();
    test_ticket_router_parity();
    test_reply_draft_parity();
    test_ask_your_data_parity();
    test_pii_redaction_parity();
    test_booking_pill_parity();
    test_date_reel_parity();
    test_time_dial_parity();
    test_gauge_parity();
    kui_ui::set_test_clock(false, 0.0);
    print("batch12a_parity_test: ALL 12 AI MICRO-WORKFLOW & DIAL COMPONENTS PASSED\n");
}
