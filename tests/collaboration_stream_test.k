// Comprehensive parity tests for KUI `collaboration-stream` (CollaborationStream):
//   1. Direct port of Rust `mention_parser_extracts_named_agents_and_falls_back_to_reply_sender` + `active_at_query`
//   2. Full Rust public API, builders (`with_*`), `with_composer(false)`, `with_max_height`, & `drain_events`
//   3. Real interactive `Editor` typing, disabled empty Send, `@` autocomplete (`Up`/`Down`/`Tab`/click),
//      dynamic `resolve_recipients`, multi-message sending, & question answered ONLY when actually replying to it
//   4. Arbitrary custom agents (all `StreamAgentTone`s + `"all"` Users icon), dynamic filter tabs,
//      dynamic per-message `pro_fold` payloads (including empty `app` fallback square dot), & custom attachments
//      (`Table` headers/rows, `Code`, `Document` with/without heading)
//   5. Centered scrim file preview modal overlay (`max_w(520)`, `max_h(280)` scroll), inner-click persistence,
//      & dismiss via close button, scrim click, and `Escape`
//   6. Filter tab `.opacity(0.30)` dimming across whole rows, `"Reply"` button on non-question messages,
//      & dynamic `"Replying to ..."` quote blocks
//   7. Desktop (`1280x760`) & narrow mobile (`390x760`) layout, scrollable feed, right-aligned `"you"` bubbles
//      (no shadow) vs agent bubbles (card shadow), & zero horizontal overflow
//   8. Animations (`request_animation_frame`, Live/Paused `pro_swap_label`, `pro_check_draw`, entrance slide,
//      `pro_timed_toast` expiry), `reduced_motion` / `disabled_motion`, & keyboard/ARIA checks
//   9. Loading skeleton, empty state (`ProIcon.Thread`), Dark theme, EN/ZH localization (`ui.chinese` & `UiLanguage`),
//      legacy `render(ui, cs)` overload, & `demo()` slot isolation.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.collaboration_stream;

fn stream_frame(
    cs: kui_collaboration_stream::CollaborationStream&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = cs.render(ui);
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
    let el = kui_collaboration_stream::demo(ui);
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

fn has_clipped_x_ancestor(ui: const kui_ui::Ui&, node_idx: i32) -> bool {
    var cur = ui.nodes[node_idx].parent;
    while cur >= 0 {
        if ui.nodes[cur].style.overflow_x != kui_ui::Overflow.Visible {
            return true;
        }
        cur = ui.nodes[cur].parent;
    }
    false
}

fn assert_no_horizontal_overflow(ui: const kui_ui::Ui&, viewport_w: f32) {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let nd .= ui.nodes[idx];
        if nd.layout_bounds.size.width > 0.0
            && nd.layout_bounds.size.height > 0.0
            && !has_clipped_x_ancestor(ui, idx as i32)
        {
            let right_edge = nd.layout_bounds.origin.x + nd.layout_bounds.size.width;
            assert(nd.layout_bounds.origin.x >= -2.5);
            assert(right_edge <= viewport_w + 2.5);
        }
        idx += 1;
    }
}

// 1. Direct port of Rust `mention_parser_extracts_named_agents_and_falls_back_to_reply_sender`
fn test_rust_unit_mention_parser_and_active_at_query() {
    var agents: kui_collaboration_stream::StreamAgent[..4] = [];
    agents.push(kui_collaboration_stream::agent_new("orch", "Orchestrator"));
    agents.push(kui_collaboration_stream::agent_new("research", "Researcher"));
    agents.push(kui_collaboration_stream::agent_new("writer", "Writer"));

    let named = kui_collaboration_stream::resolve_recipients(
        "Hey @Researcher and @Writer check Free tier",
        agents,
        "",
    );
    assert(named.len == 2);
    assert(named[0] == "research");
    assert(named[1] == "writer");

    // Matching by lowercase id also resolves cleanly
    let by_id = kui_collaboration_stream::resolve_recipients("Ping @orch now", agents, "");
    assert(by_id.len == 1 && by_id[0] == "orch");

    // Fallback to reply_sender when no @mention is present
    let reply_target = kui_collaboration_stream::resolve_recipients("Use $49 / seat", agents, "writer");
    assert(reply_target.len == 1 && reply_target[0] == "writer");

    // Fallback to ["all"] when neither @mention nor reply_sender
    let broadcast = kui_collaboration_stream::resolve_recipients("Ship by Friday", agents, "");
    assert(broadcast.len == 1 && broadcast[0] == "all");

    // active_at_query parity cases
    let ok1, q1 = kui_collaboration_stream::active_at_query("Hello @res");
    assert(ok1 && q1 == "res");

    let ok2, _ = kui_collaboration_stream::active_at_query("email@domain.com");
    assert(!ok2);

    let ok3, q3 = kui_collaboration_stream::active_at_query("@");
    assert(ok3 && q3 == "");

    let ok4, _ = kui_collaboration_stream::active_at_query("@Writer check pricing");
    assert(!ok4);

    let ok5, q5 = kui_collaboration_stream::active_at_query("Ping @WRIT\n");
    assert(ok5 && q5 == "writ");
}

// 2. Real interactive Editor typing, disabled empty Send, @mention autocomplete (Up/Down/Tab/click),
//    multi-message sending, dynamic resolve_recipients, & strict question answered tracking
fn test_real_editor_mentions_multi_send_and_question_answering() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 10.0);
    defer kui_ui::set_test_clock(false);

    var cs = kui_collaboration_stream::new("composer-stream");
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    let base = kui_collaboration_stream::root_eid("composer-stream");

    assert(cs.messages().len == 5);
    assert(!cs.is_question_answered("m4"));
    assert(kui_ui::drawlist_has_text(dl, "Question for you"));
    assert(kui_ui::drawlist_has_text(dl, "to everyone"));

    // Send button MUST be disabled when draft is empty; clicking it must NOT append any fake message!
    let send_node = find_node_by_eid(ui, kui_collaboration_stream::send_msg_btn_eid(base));
    assert(send_node >= 0 && ui.nodes[send_node].style.disabled);
    click_eid(ui, kui_collaboration_stream::send_msg_btn_eid(base));
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(cs.messages().len == 5);
    assert(!cs.is_question_answered("m4"));
    assert(!kui_ui::drawlist_has_text(dl, "Talk to sales"));

    // Focus composer Editor and type "@res" -> triggers floating @mention autocomplete popover!
    click_eid(ui, kui_collaboration_stream::composer_editor_hit_eid(base));
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(ui.is_focused(kui_collaboration_stream::composer_editor_eid(base)));

    type_ascii(ui, "Hey @res");
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(kui::text_value(cs.editor) == "Hey @res");
    let menu_node = find_node_by_eid(ui, kui_collaboration_stream::mention_menu_eid(base));
    assert(menu_node >= 0);
    assert(ui.nodes[menu_node].style.role == kgpui::Role.ListBox);
    // Filtered to Researcher only (Orchestrator & Writer not shown)
    assert(find_node_by_eid(ui, kui_collaboration_stream::mopt_eid(base, "research")) >= 0);
    assert(find_node_by_eid(ui, kui_collaboration_stream::mopt_eid(base, "orch")) < 0);
    assert(find_node_by_eid(ui, kui_collaboration_stream::mopt_eid(base, "writer")) < 0);

    // Press Tab to accept autocomplete -> inserts "@Researcher " and keeps Editor focused!
    press_key(ui, "Tab");
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(kui::text_value(cs.editor) == "Hey @Researcher ");
    assert(ui.is_focused(kui_collaboration_stream::composer_editor_eid(base)));
    // Recipient summary updates dynamically to "to Researcher"
    kui_ui::advance_test_clock(0.22);
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "to Researcher"));
    // Send button is now enabled
    let send_node2 = find_node_by_eid(ui, kui_collaboration_stream::send_msg_btn_eid(base));
    assert(send_node2 >= 0 && !ui.nodes[send_node2].style.disabled);

    // Finish typing first arbitrary message and press Return to send
    type_ascii(ui, "double-check Figma viewer limits");
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    press_key(ui, "Return");
    stream_frame(cs, ui, dl, 1280.0, 760.0);

    assert(kui::text_value(cs.editor) == "");
    assert(cs.messages().len == 6);
    assert(cs.messages()[5].from == "you");
    assert(cs.messages()[5].to == "research");
    assert(cs.messages()[5].kind == kui_collaboration_stream::StreamMessageKind.Ask);
    assert(cs.messages()[5].text == "Hey @Researcher double-check Figma viewer limits");
    // Unrelated message MUST NOT mark m4 as answered!
    assert(!cs.is_question_answered("m4"));
    assert(kui_ui::drawlist_has_text(dl, "Question for you"));
    assert(cs.has_toast && cs.toast_msg == "Sent to collaboration stream");

    // Open mention menu via "@" button, use Down arrow + Return to pick Researcher (2nd item), then send 2nd message via Send button!
    click_eid(ui, kui_collaboration_stream::at_mention_btn_eid(base));
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_collaboration_stream::mopt_eid(base, "orch")) >= 0);
    assert(find_node_by_eid(ui, kui_collaboration_stream::mopt_eid(base, "research")) >= 0);
    assert(find_node_by_eid(ui, kui_collaboration_stream::mopt_eid(base, "writer")) >= 0);

    // Click "@Orchestrator" option directly
    click_eid(ui, kui_collaboration_stream::mopt_eid(base, "orch"));
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(kui::text_value(cs.editor) == "@Orchestrator ");

    // Click "Answer" on m4 -> opens reply banner targeting m4 & focuses Editor
    click_eid(ui, kui_collaboration_stream::rpl_btn_eid(base, "m4"));
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(cs.replying_to_id() == "m4");
    kui_ui::advance_test_clock(0.30);
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Answering Writer:"));

    // Clear draft & type actual answer to Writer's question, submit via Send button
    kui::set_text(cs.editor, "Use transparent $49 / seat");
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.22);
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "to Writer"));
    click_eid(ui, kui_collaboration_stream::send_msg_btn_eid(base));
    stream_frame(cs, ui, dl, 1280.0, 760.0);

    // Now 7 messages total (multi-send works!), m4 IS answered, and reply quote renders!
    assert(cs.messages().len == 7);
    assert(cs.messages()[6].kind == kui_collaboration_stream::StreamMessageKind.Reply);
    assert(cs.messages()[6].to == "writer");
    assert(cs.messages()[6].has_reply_to && cs.messages()[6].reply_to == "m4");
    assert(cs.is_question_answered("m4"));
    assert(cs.replying_to_id() == "");

    // Advance clock past 0.012s + check draw + entrance slide -> "Answered" badge visible & reply quote node present!
    kui_ui::advance_test_clock(0.35);
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Answered"));
    assert(ui.states.get(kui_collaboration_stream::ans_chk_eid(base, "m4")) != null);
    assert(find_node_by_eid(ui, kui_collaboration_stream::quote_eid(base, "u-102")) >= 0);

    // Scroll the 484px feed down with MouseWheel -> newly appended reply quote becomes visible in drawlist!
    let scb = ui.bounds_of(kui_collaboration_stream::stream_scroll_eid(base));
    ui.push_event_key(
        kui_ui::UiEvent {
            kind: kui_ui::UiEventKind.MouseMove,
            x: scb.origin.x + scb.size.width * 0.5,
            y: scb.origin.y + scb.size.height * 0.5,
            ..
        },
        "",
    );
    ui.push_event_key(
        kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseWheel, dy: -20.0, .. },
        "",
    );
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Replying to Writer"));
    assert(kui_ui::drawlist_has_text(dl, "Use transparent $49 / seat"));

    // Verify drained Send events match both submissions exactly!
    let evs = cs.drain_events();
    assert(evs.len == 2);
    let ok_ev0 = match evs[0] {
        Send s => s.text == "Hey @Researcher double-check Figma viewer limits" && s.to.len == 1 && s.to[0] == "research" && !s.has_reply_to,
        _ => false,
    };
    let ok_ev1 = match evs[1] {
        Send s => s.text == "Use transparent $49 / seat" && s.to.len == 1 && s.to[0] == "writer" && s.has_reply_to && s.reply_to == "m4",
        _ => false,
    };
    assert(ok_ev0 && ok_ev1);
    assert(cs.events().len == 0);

    // Test Up/Down keyboard navigation + Escape closing mention menu & reply banner
    click_eid(ui, kui_collaboration_stream::composer_editor_hit_eid(base));
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    type_ascii(ui, "@");
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(cs.mention_cursor == 0);
    press_key(ui, "Down");
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(cs.mention_cursor == 1);
    press_key(ui, "Up");
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(cs.mention_cursor == 0);
    press_key(ui, "Up");
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(cs.mention_cursor == 2);
    // Return after arrow navigation picks Writer (index 2)
    press_key(ui, "Return");
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(kui::text_value(cs.editor) == "@Writer ");

    // Multi-recipient @mention updates to_summary ("to Researcher, Writer") and emits both targets in Send!
    type_ascii(ui, "and @Researcher sync on CTA");
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.22);
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "to Researcher, Writer"));
    press_key(ui, "Return");
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    let multi_evs = cs.drain_events();
    assert(multi_evs.len == 1);
    let ok_multi = match multi_evs[0] {
        Send s => s.to.len == 2 && s.to[0] == "research" && s.to[1] == "writer",
        _ => false,
    };
    assert(ok_multi);

    // Escape closes active @mention popover without clearing draft, and second Escape cancels reply banner!
    click_eid(ui, kui_collaboration_stream::composer_editor_hit_eid(base));
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    type_ascii(ui, "@");
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_collaboration_stream::mention_menu_eid(base)) >= 0);
    press_key(ui, "Escape");
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.20);
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_collaboration_stream::mention_menu_eid(base)) < 0);
    assert(kui::text_value(cs.editor) == "@");

    cs.start_reply("m3");
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(cs.replying_to_id() == "m3");
    press_key(ui, "Escape");
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(cs.replying_to_id() == "");
}

// 3. Arbitrary custom agents (4 custom agents, all tones, "all" recipient), dynamic tabs,
//    custom attachments (Table/Code/Document), fallback square dot payload item, & non-question "Reply"
fn test_custom_agents_attachments_payloads_and_reply_quotes() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 40.0);
    defer kui_ui::set_test_clock(false);

    var custom_agents: kui_collaboration_stream::StreamAgent[..4] = [];
    custom_agents.push(
        kui_collaboration_stream::agent_new("planner", "Planner")
            .with_model("Claude Opus 4.6")
            .with_tone(kui_collaboration_stream::StreamAgentTone.Blue),
    );
    custom_agents.push(
        kui_collaboration_stream::agent_new("qa", "Verifier")
            .with_model("Gemini 2.5 Pro")
            .with_tone(kui_collaboration_stream::StreamAgentTone.Green),
    );
    custom_agents.push(
        kui_collaboration_stream::agent_new("ops", "ReleaseOps")
            .with_model("GPT-5")
            .with_tone(kui_collaboration_stream::StreamAgentTone.Amber),
    );
    custom_agents.push(
        kui_collaboration_stream::agent_new("sec", "Auditor")
            .with_tone(kui_collaboration_stream::StreamAgentTone.Purple),
    );

    let custom_hdrs = kui_collaboration_stream::table_headers("Region", "Latency", "Status");
    var custom_rows: kui_collaboration_stream::StreamTableRow[..2] = [];
    custom_rows.push(kui_collaboration_stream::table_row("us-east-1", "14 ms", "Healthy"));
    custom_rows.push(kui_collaboration_stream::table_row("eu-west-1", "22 ms", "Healthy"));

    var msg1_atts: kui_collaboration_stream::StreamAttachment[..4] = [];
    msg1_atts.push(kui_collaboration_stream::attachment_table("regions.csv", "2 rows · CSV", custom_hdrs, custom_rows));
    msg1_atts.push(kui_collaboration_stream::attachment_code("canary.json", "JSON", "{\n  \"canary\": 10\n}"));
    msg1_atts.push(kui_collaboration_stream::attachment_document("runbook.md", "Runbook", "Canary Rollout", "Step 1: Verify health\nStep 2: Shift 10% traffic"));
    msg1_atts.push(kui_collaboration_stream::attachment_document("notes.txt", "", "", "Plain prose without heading"));

    var facts: kui_collaboration_stream::StreamPayloadFact[..2] = [];
    facts.push(kui_collaboration_stream::payload_fact("REGION", "global"));
    facts.push(kui_collaboration_stream::payload_fact("CHECKS", "18 / 18"));

    var items: kui_collaboration_stream::StreamPayloadItem[..2] = [];
    // Empty `app: ""` triggers fallback square dot tile!
    items.push(kui_collaboration_stream::payload_item("", "Internal Canary", "Zero errors across 18 probes"));
    items.push(kui_collaboration_stream::payload_item("stripe", "Stripe Webhook", "p99 42ms"));

    var custom_msgs: kui_collaboration_stream::StreamMessage[..2] = [];
    custom_msgs.push(
        kui_collaboration_stream::message_new(
            "c1",
            "qa",
            "all",
            kui_collaboration_stream::StreamMessageKind.Share,
            "All canary regions green across the board.",
        )
        .with_at("09:10")
        .with_attachments(msg1_atts)
        .with_details(kui_collaboration_stream::payload_new(facts, items)),
    );
    custom_msgs.push(
        kui_collaboration_stream::message_new(
            "c2",
            "ops",
            "sec",
            kui_collaboration_stream::StreamMessageKind.Handoff,
            "Ready for final security audit sign-off.",
        )
        .with_at("09:12")
        .with_reply_to("c1"),
    );

    var cs = kui_collaboration_stream::new("custom-stream")
        .with_title("Release War Room")
        .with_task("Ship v2.4 canary")
        .with_agents(custom_agents)
        .with_messages(custom_msgs)
        .with_max_height(360.0);

    stream_frame(cs, ui, dl, 1280.0, 760.0);
    let base = kui_collaboration_stream::root_eid("custom-stream");

    // Dynamic tabs rendered for ALL 4 custom agents (plus Everyone & You = 6 tabs)
    assert(find_node_by_eid(ui, kui_collaboration_stream::ptab_eid(base, "everyone")) >= 0);
    assert(find_node_by_eid(ui, kui_collaboration_stream::ptab_eid(base, "you")) >= 0);
    assert(find_node_by_eid(ui, kui_collaboration_stream::ptab_eid(base, "planner")) >= 0);
    assert(find_node_by_eid(ui, kui_collaboration_stream::ptab_eid(base, "qa")) >= 0);
    assert(find_node_by_eid(ui, kui_collaboration_stream::ptab_eid(base, "ops")) >= 0);
    assert(find_node_by_eid(ui, kui_collaboration_stream::ptab_eid(base, "sec")) >= 0);
    assert(find_node_by_eid(ui, kui_collaboration_stream::ptab_eid(base, "orch")) < 0);

    // Custom title ARIA & dynamic names ("Verifier -> Everyone", "ReleaseOps -> Auditor")
    let root_n = find_node_by_eid(ui, base);
    assert(root_n >= 0 && ui.nodes[root_n].style.role == kgpui::Role.Group);
    assert(kui_ui::drawlist_has_text(dl, "Verifier"));
    assert(kui_ui::drawlist_has_text(dl, "ReleaseOps"));
    assert(kui_ui::drawlist_has_text(dl, "Auditor"));
    // Non-question messages render "Reply" button AND c2 renders quote of c1 ("Replying to Verifier")!
    assert(find_node_by_eid(ui, kui_collaboration_stream::rpl_btn_eid(base, "c1")) >= 0);
    assert(find_node_by_eid(ui, kui_collaboration_stream::rpl_btn_eid(base, "c2")) >= 0);
    assert(kui_ui::drawlist_has_text(dl, "Reply"));
    assert(kui_ui::drawlist_has_text(dl, "Replying to Verifier"));
    assert(find_node_by_eid(ui, kui_collaboration_stream::quote_eid(base, "c2")) >= 0);

    // Toggle payload card dynamically on "c1" (index 0, NOT hardcoded index 2/3!)
    click_eid(ui, kui_collaboration_stream::pld_btn_eid(base, "c1"));
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.35);
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "REGION"));
    assert(kui_ui::drawlist_has_text(dl, "Internal Canary"));
    assert(kui_ui::drawlist_has_text(dl, "Stripe Webhook"));

    let pld_evs = cs.drain_events();
    assert(pld_evs.len == 1);
    let ok_pld = match pld_evs[0] { PayloadToggled pt => pt.message_id == "c1" && pt.open, _ => false };
    assert(ok_pld);

    // Click custom Table attachment "regions.csv" -> opens centered scrim modal with custom headers/rows (NO hardcoded Linear/Notion!)
    click_eid(ui, kui_collaboration_stream::file_chip_eid(base, "c1", 0));
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.25);
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(cs.has_open_preview());
    assert(find_node_by_eid(ui, kui_collaboration_stream::file_preview_scrim_eid(base)) >= 0);
    assert(find_node_by_eid(ui, kui_collaboration_stream::file_preview_win_eid(base)) >= 0);
    assert(kui_ui::drawlist_has_text(dl, "regions.csv"));
    assert(kui_ui::drawlist_has_text(dl, "us-east-1"));
    assert(kui_ui::drawlist_has_text(dl, "eu-west-1"));
    assert(!kui_ui::drawlist_has_text(dl, "pricing-table.csv"));

    // Clicking inside the modal window must NOT close it!
    click_eid(ui, kui_collaboration_stream::file_preview_win_eid(base));
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(cs.has_open_preview());

    // Pressing Escape dismisses the modal cleanly
    press_key(ui, "Escape");
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(!cs.has_open_preview());
    kui_ui::advance_test_clock(0.25);
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_collaboration_stream::file_preview_scrim_eid(base)) < 0);

    // Click custom Code attachment "canary.json" -> opens modal, then click scrim corner to dismiss!
    click_eid(ui, kui_collaboration_stream::file_chip_eid(base, "c1", 1));
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.25);
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(cs.has_open_preview());
    assert(kui_ui::drawlist_has_text(dl, "\"canary\": 10"));

    // Click scrim outer edge (top-left of scrim, outside centered modal window) -> closes modal!
    let sb = ui.bounds_of(kui_collaboration_stream::file_preview_scrim_eid(base));
    click_at(ui, sb.origin.x + 6.0, sb.origin.y + 6.0);
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(!cs.has_open_preview());
    kui_ui::advance_test_clock(0.25);
    stream_frame(cs, ui, dl, 1280.0, 760.0);

    // Click custom Document attachment "runbook.md" -> verifies custom heading + multiline body, dismiss via Close button!
    click_eid(ui, kui_collaboration_stream::file_chip_eid(base, "c1", 2));
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.25);
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(cs.has_open_preview());
    assert(kui_ui::drawlist_has_text(dl, "Canary Rollout"));
    assert(kui_ui::drawlist_has_text(dl, "Step 2: Shift 10% traffic"));

    click_eid(ui, kui_collaboration_stream::close_preview_eid(base));
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(!cs.has_open_preview());

    // Open heading-less document attachment "notes.txt"
    click_eid(ui, kui_collaboration_stream::file_chip_eid(base, "c1", 3));
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.25);
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(cs.has_open_preview());
    assert(kui_ui::drawlist_has_text(dl, "Plain prose without heading"));
    press_key(ui, "Escape");
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(!cs.has_open_preview());

    let prev_evs = cs.drain_events();
    assert(prev_evs.len == 8);
    let ok_open0 = match prev_evs[0] { PreviewChanged pc => pc.has_label && pc.label == "regions.csv", _ => false };
    let ok_close0 = match prev_evs[1] { PreviewChanged pc => !pc.has_label, _ => false };
    let ok_open2 = match prev_evs[4] { PreviewChanged pc => pc.has_label && pc.label == "runbook.md", _ => false };
    let ok_close2 = match prev_evs[5] { PreviewChanged pc => !pc.has_label, _ => false };
    assert(ok_open0 && ok_close0 && ok_open2 && ok_close2);

    // Clicking "Reply" on non-question message "c1" opens non-amber "Replying to Verifier:" banner!
    click_eid(ui, kui_collaboration_stream::rpl_btn_eid(base, "c1"));
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.30);
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(cs.replying_to_id() == "c1");
    assert(kui_ui::drawlist_has_text(dl, "Replying to Verifier:"));
    // Cancel reply via close button
    click_eid(ui, kui_collaboration_stream::clear_reply_eid(base));
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(cs.replying_to_id() == "");
}

// 4. Filter tab opacity dimming (.opacity(0.30)), desktop & narrow mobile (390x760) layout,
//    scrollable feed max_h(484), right-aligned "you" bubble (no shadow) vs agent bubble (shadow),
//    and `with_composer(false)`
fn test_filter_dimming_layout_responsive_and_composer_disabled() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 20.0);
    defer kui_ui::set_test_clock(false);

    var cs = kui_collaboration_stream::new("layout-stream");
    // Render 2 frames so pro_pill_indicator measures tab bounds
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    let base = kui_collaboration_stream::root_eid("layout-stream");

    // Verify scrollable feed has max_h == 484.0 and overflow_y == Scroll
    let scroll_n = find_node_by_eid(ui, kui_collaboration_stream::stream_scroll_eid(base));
    assert(scroll_n >= 0);
    assert(abs(ui.nodes[scroll_n].style.max_height - 484.0) < 0.1);
    assert(ui.nodes[scroll_n].style.overflow_y == kui_ui::Overflow.Scroll);

    // Verify "you" message (m1) is right-aligned & has NO shadow, while agent bubble (m3) is left-aligned & HAS shadow!
    let b1_n = find_node_by_eid(ui, kui_collaboration_stream::bubble_eid(base, "m1"));
    let b3_n = find_node_by_eid(ui, kui_collaboration_stream::bubble_eid(base, "m3"));
    assert(b1_n >= 0 && b3_n >= 0);
    assert(!ui.nodes[b1_n].style.has_shadow);
    assert(ui.nodes[b3_n].style.has_shadow);
    assert(ui.nodes[b1_n].layout_bounds.origin.x > ui.nodes[b3_n].layout_bounds.origin.x + 100.0);
    assert_no_horizontal_overflow(ui, 1280.0);

    // Verify ARIA roles on TabList & Tab
    let tablist_n = find_node_by_eid(ui, kui_collaboration_stream::agent_tabs_eid(base));
    let tab_writer_n = find_node_by_eid(ui, kui_collaboration_stream::ptab_eid(base, "writer"));
    assert(tablist_n >= 0 && ui.nodes[tablist_n].style.role == kgpui::Role.TabList);
    assert(tab_writer_n >= 0 && ui.nodes[tab_writer_n].style.role == kgpui::Role.Tab);
    assert(!ui.nodes[tab_writer_n].style.selected);

    // Click "Writer" tab -> dims non-Writer messages (m1, m2, m5) via .opacity(0.30); keeps m3 & m4 at 1.0!
    click_eid(ui, kui_collaboration_stream::ptab_eid(base, "writer"));
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(cs.focus_agent() == "writer");
    let tab_writer_sel = find_node_by_eid(ui, kui_collaboration_stream::ptab_eid(base, "writer"));
    assert(tab_writer_sel >= 0 && ui.nodes[tab_writer_sel].style.selected);

    let r1 = find_node_by_eid(ui, kui_collaboration_stream::msg_row_eid(base, "m1"));
    let r2 = find_node_by_eid(ui, kui_collaboration_stream::msg_row_eid(base, "m2"));
    let r3 = find_node_by_eid(ui, kui_collaboration_stream::msg_row_eid(base, "m3"));
    let r4 = find_node_by_eid(ui, kui_collaboration_stream::msg_row_eid(base, "m4"));
    let r5 = find_node_by_eid(ui, kui_collaboration_stream::msg_row_eid(base, "m5"));
    assert(r1 >= 0 && r2 >= 0 && r3 >= 0 && r4 >= 0 && r5 >= 0);
    assert(abs(ui.nodes[r1].style.opacity - 0.30) < 0.02);
    assert(abs(ui.nodes[r2].style.opacity - 0.30) < 0.02);
    assert(abs(ui.nodes[r3].style.opacity - 1.0) < 0.02);
    assert(abs(ui.nodes[r4].style.opacity - 1.0) < 0.02);
    assert(abs(ui.nodes[r5].style.opacity - 0.30) < 0.02);

    let tab_evs = cs.drain_events();
    assert(tab_evs.len == 1);
    let ok_f = match tab_evs[0] { FocusAgentChanged fc => fc.has_agent && fc.agent_id == "writer", _ => false };
    assert(ok_f);

    // Narrow mobile viewport (390x760): tabs, headers, attachments, & payload facts wrap cleanly with ZERO overflow!
    cs.toggle_payload("m3");
    kui_ui::advance_test_clock(0.40);
    stream_frame(cs, ui, dl, 390.0, 760.0);
    kui_ui::advance_test_clock(0.35);
    stream_frame(cs, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);

    // Also test modal preview at narrow 390x760: zero horizontal overflow!
    click_eid(ui, kui_collaboration_stream::file_chip_eid(base, "m3", 0));
    kui_ui::advance_test_clock(0.25);
    stream_frame(cs, ui, dl, 390.0, 760.0);
    assert(cs.has_open_preview());
    assert_no_horizontal_overflow(ui, 390.0);

    // with_composer(false) hides composer, mention button, AND Reply/Answer buttons!
    var ro = kui_collaboration_stream::new("readonly-stream")
        .with_composer(false)
        .with_focus_agent("orch")
        .with_max_height(150.0); // clamps to min 200.0
    assert(abs(ro.max_height() - 200.0) < 0.1);
    assert(ro.focus_agent() == "orch");
    stream_frame(ro, ui, dl, 1280.0, 760.0);
    let ro_base = kui_collaboration_stream::root_eid("readonly-stream");
    assert(find_node_by_eid(ui, kui_collaboration_stream::composer_box_eid(ro_base)) < 0);
    assert(find_node_by_eid(ui, kui_collaboration_stream::rpl_btn_eid(ro_base, "m4")) < 0);
}

// 5. Animations, Live/Paused toggle, pro_timed_toast expiry, & reduced_motion / disabled_motion
fn test_animations_live_toggle_toast_expiry_and_reduced_motion() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var cs = kui_collaboration_stream::new("anim-stream");
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    let base = kui_collaboration_stream::root_eid("anim-stream");

    // Live + typing schedules animation frames
    assert(cs.is_live());
    assert(ui.needs_redraw);
    assert(kui_ui::drawlist_has_text(dl, "Live"));

    // Toggle Live -> Paused
    click_eid(ui, kui_collaboration_stream::live_toggle_eid(base));
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(!cs.is_live());
    kui_ui::advance_test_clock(0.25);
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Paused"));

    // Send a message to trigger timed toast -> toast visible, hover pauses, expires after 2.60s
    kui::set_text(cs.editor, "Ship it!");
    cs.submit_composer_lang(false, false);
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.25);
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(cs.has_toast);
    assert(kui_ui::drawlist_has_text(dl, "Sent to collaboration stream"));

    // Hover toast while advancing 2.5s -> stays visible because hover pauses timer!
    hover_eid(ui, kui_collaboration_stream::toast_eid(base));
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(2.50);
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(cs.has_toast);

    // Move mouse away and advance 2.70s -> toast auto-dismisses!
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: 5.0, y: 5.0, .. }, "");
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(2.70);
    stream_frame(cs, ui, dl, 1280.0, 760.0);
    assert(!cs.has_toast);

    // Reduced motion (`ui.reduced_motion` AND global `kui::disabled_motion()`) suppresses continuous RAF!
    var rm_ui = kui_ui::Ui { .. };
    var rm_dl = kui_ui::DrawList { .. };
    kui::init(rm_ui);
    rm_ui.reduced_motion = true;
    var cs_rm = kui_collaboration_stream::new("rm-stream").with_live(true);
    // Frame 1 lays out tab bounds for pro_pill_indicator; Frame 2 settles completely with needs_redraw == false!
    stream_frame(cs_rm, rm_ui, rm_dl, 1280.0, 760.0);
    stream_frame(cs_rm, rm_ui, rm_dl, 1280.0, 760.0);
    assert(!rm_ui.needs_redraw);

    rm_ui.reduced_motion = false;
    kui::theme_global_mut().reduced_motion = true;
    defer { kui::theme_global_mut().reduced_motion = false; }
    stream_frame(cs_rm, rm_ui, rm_dl, 1280.0, 760.0);
    assert(!rm_ui.needs_redraw);
}

// 6. Loading skeleton, empty state (ProIcon.Thread), Dark theme, EN/ZH localization,
//    legacy render(ui, cs) overload, & demo() slot isolation
fn test_loading_empty_dark_bilingual_and_demo_isolation() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 50.0);
    defer kui_ui::set_test_clock(false);

    // Loading state on desktop & narrow mobile (zero overflow)
    var cs_load = kui_collaboration_stream::new("load-stream").with_loading(true);
    stream_frame(cs_load, ui, dl, 1280.0, 760.0);
    let load_base = kui_collaboration_stream::root_eid("load-stream");
    assert(find_node_by_eid(ui, kui_collaboration_stream::loading_eid(load_base)) >= 0);
    assert(ui.needs_redraw);
    stream_frame(cs_load, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);

    // Empty state renders ProIcon.Thread + "No inter-agent messages yet" while preserving top bar
    var cs_empty = kui_collaboration_stream::new("empty-stream").with_empty(true);
    stream_frame(cs_empty, ui, dl, 1280.0, 760.0);
    let empty_base = kui_collaboration_stream::root_eid("empty-stream");
    assert(find_node_by_eid(ui, kui_collaboration_stream::empty_eid(empty_base)) >= 0);
    assert(find_node_by_eid(ui, kui_collaboration_stream::agent_tabs_eid(empty_base)) >= 0);
    assert(kui_ui::drawlist_has_text(dl, "No inter-agent messages yet"));

    // Dark theme + Chinese localization via `ui.chinese` and `UiLanguage.Chinese`
    kui::set_mode(kui::theme_global_mut(), kui::ThemeMode.Dark);
    kui::sync_theme_to_ui(ui);
    defer kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.Chinese);
    defer kui::set_ui_language(kui::UiLanguage.English);

    var cs_zh = kui_collaboration_stream::new("zh-stream");
    stream_frame(cs_zh, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "全员"));
    assert(kui_ui::drawlist_has_text(dl, "实时"));
    assert(kui_ui::drawlist_has_text(dl, "任务移交"));
    assert(kui_ui::drawlist_has_text(dl, "向你提问"));
    assert(kui_ui::drawlist_has_text(dl, "发送给全员"));

    // Empty state in ZH via `ui.chinese = true` (even with global UiLanguage.English)
    kui::set_ui_language(kui::UiLanguage.English);
    ui.chinese = true;
    stream_frame(cs_empty, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "暂无智能体协作消息"));
    ui.chinese = false;

    // Legacy `render(ui, cs)` overload + `populate_default_stream` compatibility
    var legacy_cs = kui_collaboration_stream::CollaborationStream {};
    kui_collaboration_stream::populate_default_stream(legacy_cs);
    ui.begin_frame(1280.0, 760.0);
    let legacy_el = kui_collaboration_stream::render(ui, legacy_cs);
    let legacy_root = kui_ui::div(ui).size_full().child(legacy_el);
    kui_ui::finish_frame(ui, dl, legacy_root.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "Orchestrator"));

    // Session-isolated `demo(ui)` across preview slots 0 and 1
    var ui0 = kui_ui::Ui { preview_slot: 0, .. };
    var ui1 = kui_ui::Ui { preview_slot: 1, .. };
    var dl0 = kui_ui::DrawList { .. };
    var dl1 = kui_ui::DrawList { .. };
    kui::init(ui0);
    kui::init(ui1);
    demo_frame(ui0, dl0, 1280.0, 760.0);
    demo_frame(ui1, dl1, 1280.0, 760.0);

    let b0 = kui_collaboration_stream::root_eid("collaboration-stream");
    click_eid(ui0, kui_collaboration_stream::live_toggle_eid(b0));
    demo_frame(ui0, dl0, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.25);
    demo_frame(ui0, dl0, 1280.0, 760.0);
    demo_frame(ui1, dl1, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl0, "Paused"));
    assert(kui_ui::drawlist_has_text(dl1, "Live"));
}

fn main() {
    test_rust_unit_mention_parser_and_active_at_query();
    test_real_editor_mentions_multi_send_and_question_answering();
    test_custom_agents_attachments_payloads_and_reply_quotes();
    test_filter_dimming_layout_responsive_and_composer_disabled();
    test_animations_live_toggle_toast_expiry_and_reduced_motion();
    test_loading_empty_dark_bilingual_and_demo_isolation();
}
