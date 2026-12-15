// Comprehensive parity tests for KUI `tool-access-map` (ToolAccessMap):
//   1. Direct port of Rust unit test `tool_access_map_enforces_grants_and_replays_calls` + typed events
//   2. Symmetrical desktop layout (`max_w(720)`), uniform `h(46)` on all 9 tool cards, `row_pitch = 58`,
//      wire-to-card alignment, hub -> tool pulse direction, card pills/durations/`{n} ×`, no hub helper caption
//   3. Opening tool selects LATEST call (`calls.last()`), `@ ` prefix, monospace font, scroll overflow
//   4. Real `kui::Editor` editing inside `"INPUT (EDITABLE)"`: typing, clipboard Cmd+A/C/V, `Reset`,
//      `"Run modified"`, and `Cmd/Ctrl+Return` shortcut
//   5. Replay bug fixes: Back persists all replays (arbitrary >3 count), clones `selected_call` (not #0),
//      reduced motion replay completes immediately as `Done`, normal motion transitions `Running -> Done`
//   6. Hover spotlight & wire illumination springs (`hovered_tool_id`, `hovered_agent_hub`)
//   7. Keyboard navigation (`ArrowLeft`/`ArrowRight` cycles tabs, blocked in editor; `Escape` closes drawer)
//      + ARIA roles (`Group`, `TabList`, `Tab`, `ListBox`, `ListBoxOption`, `Status`) + `focus_ring`
//   8. Singular/plural `"1 call"` vs `"7 calls"`, custom builders, `with_loading`, `with_empty` + CTA restore
//   9. Responsive desktop (1280x760) vs mobile (390x760 `< 540` narrow vertical stack, compact header & drawer),
//      dark mode, and EN/ZH localization
//  10. Session-isolated `demo(ui)` (`previews[16]` + `begin_demo`) + backwards-compatible `State`/`new`/`render`

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.tool_access_map;

fn set_motion_reduced(reduced: bool) {
    kui::theme_global_mut().reduced_motion = reduced;
}

fn set_theme_dark(dark: bool) {
    kui::theme_global_mut().set_mode(if dark { kui::ThemeMode.Dark } else { kui::ThemeMode.Light });
}

fn tam_frame(
    m: kui_tool_access_map::ToolAccessMap&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = m.render(ui);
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
    let el = kui_tool_access_map::demo(ui);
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

fn hover_at(ui: kui_ui::Ui&, x: f32, y: f32) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x, y: y, .. }, "");
}

fn hover_eid(ui: kui_ui::Ui&, target: u64) {
    let b = ui.bounds_of(target);
    assert(b.size.width > 0.0 && b.size.height > 0.0);
    hover_at(ui, b.origin.x + b.size.width * 0.5, b.origin.y + b.size.height * 0.5);
}

fn press_key(ui: kui_ui::Ui&, key_name: const u8[:], meta_mod: bool = false, ctrl_mod: bool = false) {
    ui.push_event_key(
        kui_ui::UiEvent {
            kind: kui_ui::UiEventKind.KeyDown,
            meta: meta_mod,
            ctrl: ctrl_mod,
            ..
        },
        key_name,
    );
}

fn type_ascii(ui: kui_ui::Ui&, text: const u8[:]) {
    var idx: i64 = 0;
    while idx < text.len {
        ui.push_event_key(
            kui_ui::UiEvent {
                kind: kui_ui::UiEventKind.TextInput,
                codepoint: text[idx],
                ..
            },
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

fn has_text_exact(dl: const kui_ui::DrawList&, needle: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < dl.texts.len {
        if kui_ui::text_slice(dl, dl.texts[idx]) == needle { return true; }
        idx += 1;
    }
    false
}

fn has_text_substr(dl: const kui_ui::DrawList&, needle: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < dl.texts.len {
        let s = kui_ui::text_slice(dl, dl.texts[idx]);
        if needle.len <= s.len {
            var pos: i64 = 0;
            while pos + needle.len <= s.len {
                if s[pos..(pos + needle.len)] == needle { return true; }
                pos += 1;
            }
        }
        idx += 1;
    }
    false
}

// 1. Direct port of Rust unit test `tool_access_map_enforces_grants_and_replays_calls`
fn test_enforces_grants_and_replays_calls() {
    set_motion_reduced(false);
    var tam = kui_tool_access_map::new("test-tool-access-map");
    assert(tam.active_agent_id() == "coder");
    assert(!tam.has_open_tool());

    // Notion is "No access" for Coder, so opening it must be ignored.
    tam.open_tool("notion", true);
    assert(!tam.has_open_tool());

    // GitHub is granted to Coder (2 calls); opening succeeds, selects latest ("c2"),
    // and Replay appends a 3rd call!
    tam.open_tool("github", true);
    let open_id, is_open = tam.open_tool_id();
    assert(is_open && open_id == "github");
    let sel_id, has_sel = tam.selected_call_id();
    assert(has_sel && sel_id == "c2");

    let new_id, replayed = tam.replay_selected_call("{\n  \"action\": \"list_prs\"\n}", true);
    assert(replayed && new_id == "replay-1");
    assert(tam.current_tool_call_count("github") == 3);
    let rec3, ok3 = tam.agent_tool_call("coder", "github", 2);
    assert(ok3 && rec3.replay && rec3.input == "{\n  \"action\": \"list_prs\"\n}");

    // Switching agents closes the inspector and updates grants.
    tam.select_agent("writer");
    assert(tam.active_agent_id() == "writer");
    assert(!tam.has_open_tool());

    // Notion IS granted to Writer!
    tam.open_tool("notion", true);
    let open_w, is_open_w = tam.open_tool_id();
    assert(is_open_w && open_w == "notion");
    let w_sel, has_w_sel = tam.selected_call_id();
    assert(has_w_sel && w_sel == "w1");

    // Verify typed events emitted in exact Rust order (select_agent emits AgentChanged only)
    let evs = tam.drain_events();
    assert(evs.len == 4);
    assert(match evs[0] { ToolOpened ev => ev.has_tool && ev.tool_id == "github", _ => false });
    assert(match evs[1] {
        Replayed ev => ev.agent_id == "coder"
            && ev.tool_id == "github"
            && ev.source_call_id == "c2"
            && ev.new_call_id == "replay-1"
            && ev.input == "{\n  \"action\": \"list_prs\"\n}",
        _ => false,
    });
    assert(match evs[2] { AgentChanged ev => ev.agent_id == "writer", _ => false });
    assert(match evs[3] { ToolOpened ev => ev.has_tool && ev.tool_id == "notion", _ => false });
}

// 2. Symmetrical h(46) card geometry, row_pitch=58, hub->tool wire pulse direction, visual parity
fn test_desktop_geometry_cards_and_hub_to_tool_wires() {
    set_motion_reduced(false);
    kui::set_ui_language(kui::UiLanguage.English);
    set_theme_dark(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    var tam = kui_tool_access_map::new("tam-geo");
    let base = kui_tool_access_map::root_eid("tam-geo");

    tam_frame(tam, ui, dl, 1280.0, 760.0);
    tam_frame(tam, ui, dl, 1280.0, 760.0);

    // Root caps at max_w(720)
    let root_b = ui.bounds_of(base);
    assert(root_b.size.width <= 720.5 && root_b.size.width >= 719.0);

    // ALL 9 tool cards have uniform h(46.0) and w(138.0)!
    let left_ids: (const u8[:])[5] = ["github", "terminal", "stripe", "figma", "database"];
    let right_ids: (const u8[:])[4] = ["web", "notion", "slack", "hubspot"];

    var li: i64 = 0;
    var prev_ly: f32 = -1000.0;
    while li < 5 {
        let b = ui.bounds_of(kui_tool_access_map::tmap_tool_eid(base, left_ids[li]));
        assert(abs(b.size.height - 46.0) < 0.6);
        assert(abs(b.size.width - 138.0) < 0.6);
        if li > 0 {
            assert(abs((b.origin.y - prev_ly) - 58.0) < 0.6);
        }
        prev_ly = b.origin.y;
        li += 1;
    }

    var ri: i64 = 0;
    var prev_ry: f32 = -1000.0;
    while ri < 4 {
        let b = ui.bounds_of(kui_tool_access_map::tmap_tool_eid(base, right_ids[ri]));
        assert(abs(b.size.height - 46.0) < 0.6);
        assert(abs(b.size.width - 138.0) < 0.6);
        if ri > 0 {
            assert(abs((b.origin.y - prev_ry) - 58.0) < 0.6);
        }
        prev_ry = b.origin.y;
        ri += 1;
    }

    // Center hub sits horizontally between left & right rails (w = 206)
    let hub_b = ui.bounds_of(kui_tool_access_map::hub_agent_card_eid(base));
    let gh_b = ui.bounds_of(kui_tool_access_map::tmap_tool_eid(base, "github"));
    let web_b = ui.bounds_of(kui_tool_access_map::tmap_tool_eid(base, "web"));
    assert(abs(hub_b.size.width - 206.0) < 0.6);
    assert(gh_b.origin.x + gh_b.size.width < hub_b.origin.x);
    assert(hub_b.origin.x + hub_b.size.width < web_b.origin.x);

    // Right rail is vertically centered relative to left rail (symmetric alignment!)
    let left_mid_y = (ui.bounds_of(kui_tool_access_map::tmap_tool_eid(base, "github")).origin.y
        + ui.bounds_of(kui_tool_access_map::tmap_tool_eid(base, "database")).origin.y + 46.0) * 0.5;
    let right_mid_y = (ui.bounds_of(kui_tool_access_map::tmap_tool_eid(base, "web")).origin.y
        + ui.bounds_of(kui_tool_access_map::tmap_tool_eid(base, "hubspot")).origin.y + 46.0) * 0.5;
    assert(abs(left_mid_y - right_mid_y) < 1.0);

    // Wire canvas exists and spans map box
    let wires_b = ui.bounds_of(kui_tool_access_map::wires_canvas_eid(base));
    assert(wires_b.size.width >= 719.0 && wires_b.size.height >= 305.0);

    // Verify hub -> tool pulse comet travels FROM hub port TO tool port on BOTH left & right sides!
    // Left tool: hub_x = 257, tool_x = 138 (x decreases from hub to tool!)
    let lx0, _ = kui_tool_access_map::connector_pulse_point_h(257.0, 153.0, 138.0, 95.0, 8.0, 0.05);
    let lx1, _ = kui_tool_access_map::connector_pulse_point_h(257.0, 153.0, 138.0, 95.0, 8.0, 0.95);
    assert(lx0 > lx1);
    assert(lx0 > 240.0 && lx1 < 155.0);
    // Right tool: hub_x = 463, tool_x = 582 (x increases from hub to tool!)
    let rx0, _ = kui_tool_access_map::connector_pulse_point_h(463.0, 153.0, 582.0, 66.0, 8.0, 0.05);
    let rx1, _ = kui_tool_access_map::connector_pulse_point_h(463.0, 153.0, 582.0, 66.0, 8.0, 0.95);
    assert(rx0 < rx1);
    assert(rx0 < 480.0 && rx1 > 565.0);

    // Visual labels matching `b9_tool_access_map_rust_desk.png`
    assert(has_text_exact(dl, "Tool access"));
    assert(has_text_exact(dl, "1 running"));
    assert(has_text_exact(dl, "6 / 9 tools"));
    assert(has_text_exact(dl, "7 calls"));
    assert(has_text_exact(dl, "Last call 520ms"));
    assert(has_text_exact(dl, "Last call 730ms"));
    assert(has_text_exact(dl, "Last call 1.2s"));
    assert(has_text_exact(dl, "Running"));
    assert(has_text_exact(dl, "Failed"));
    assert(has_text_exact(dl, "Not used yet"));
    assert(has_text_exact(dl, "No access"));
    assert(has_text_exact(dl, "2 ×"));
    assert(has_text_exact(dl, "1 ×"));
    // No extra helper caption on Hub card
    assert(!has_text_substr(dl, "Click any connected tool"));

    // ARIA roles on root, tab list, tabs, and blocked tools
    let root_ni = find_node_by_eid(ui, base);
    assert(root_ni >= 0 && ui.nodes[root_ni].style.role == kgpui::Role.Group);
    assert(ui.nodes[root_ni].style.has_focus_ring);
    let tabs_ni = find_node_by_eid(ui, kui_tool_access_map::agent_tabs_eid(base));
    assert(tabs_ni >= 0 && ui.nodes[tabs_ni].style.role == kgpui::Role.TabList);
    let notion_ni = find_node_by_eid(ui, kui_tool_access_map::tmap_tool_eid(base, "notion"));
    assert(notion_ni >= 0 && ui.nodes[notion_ni].style.role == kgpui::Role.Status);
}

// 3. Opening tool selects latest call + real `kui::Editor` editing + Reset + Run modified + Cmd+Return + clipboard
fn test_real_editor_reset_run_modified_and_cmd_return() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);
    set_motion_reduced(false);
    kui::set_ui_language(kui::UiLanguage.English);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    var tam = kui_tool_access_map::new("tam-ed");
    let base = kui_tool_access_map::root_eid("tam-ed");

    tam_frame(tam, ui, dl, 1280.0, 760.0);

    // Click GitHub on map -> opens drawer selecting LATEST call ("c2", @ 0:34, NOT "c1"!)
    click_eid(ui, kui_tool_access_map::tmap_tool_eid(base, "github"));
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    // Advance past 220ms `pro_phase` drawer entrance animation
    kui_ui::set_test_clock(true, 100.30);
    tam_frame(tam, ui, dl, 1280.0, 760.0);

    let tid, is_open = tam.open_tool_id();
    assert(is_open && tid == "github");
    let cid, has_cid = tam.selected_call_id();
    assert(has_cid && cid == "c2");
    assert(has_text_exact(dl, "INPUT (EDITABLE)"));
    assert(has_text_exact(dl, "@ 0:34"));
    assert(has_text_exact(dl, "Replay"));
    assert(!has_text_exact(dl, "Reset"));
    assert(!has_text_exact(dl, "Run modified"));

    // Verify monospace font on input wrapper & scroll overflow on call list & output
    let wrap_ni = find_node_by_eid(ui, kui_tool_access_map::input_wrap_eid(base));
    assert(wrap_ni >= 0 && ui.nodes[wrap_ni].style.font_family == kui_ui::FontFamily.Mono);
    let list_ni = find_node_by_eid(ui, kui_tool_access_map::calls_list_eid(base));
    assert(list_ni >= 0 && ui.nodes[list_ni].style.overflow_y == kui_ui::Overflow.Scroll);
    assert(ui.nodes[list_ni].style.role == kgpui::Role.ListBox);
    let out_ni = find_node_by_eid(ui, kui_tool_access_map::out_scroll_eid(base));
    assert(out_ni >= 0 && ui.nodes[out_ni].style.overflow_y == kui_ui::Overflow.Scroll);

    // Verify seeded text in real `kui::Editor` matches c2's input
    let orig_c2 = kui::text_value(tam.input_editor);
    assert(orig_c2 == "{\n  \"action\": \"commit_files\",\n  \"files\": [\"app/pricing/page.tsx\", \"lib/stripe.ts\"]\n}");

    // Focus editor & edit text using real `kui::Editor` (Cmd+A, Backspace, type new JSON, Cmd+C clipboard)
    click_eid(ui, kui_tool_access_map::input_editor_eid(base));
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    assert(ui.is_focused(tam.input_editor.id));

    press_key(ui, "a", true, false);
    press_key(ui, "Backspace");
    type_ascii(ui, "{\"action\":\"list_prs\"}");
    press_key(ui, "c", true, false);
    tam_frame(tam, ui, dl, 1280.0, 760.0);

    assert(kui::text_value(tam.input_editor) == "{\"action\":\"list_prs\"}");
    assert(kui::clipboard_read(ui) == "{\"action\":\"list_prs\"}");
    assert(has_text_exact(dl, "Reset"));
    assert(has_text_exact(dl, "Run modified"));

    // Clicking Reset restores original c2 payload & hides Reset
    click_eid(ui, kui_tool_access_map::reset_in_eid(base));
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    assert(kui::text_value(tam.input_editor) == "{\n  \"action\": \"commit_files\",\n  \"files\": [\"app/pricing/page.tsx\", \"lib/stripe.ts\"]\n}");
    assert(!has_text_exact(dl, "Reset"));
    assert(has_text_exact(dl, "Replay"));

    // Edit again & click "Run modified" -> appends replay-1 with modified text!
    ui.set_focus(tam.input_editor.id, false);
    press_key(ui, "a", true, false);
    press_key(ui, "Backspace");
    type_ascii(ui, "{\"action\":\"open_pr\"}");
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    assert(has_text_exact(dl, "Run modified"));

    click_eid(ui, kui_tool_access_map::replay_btn_eid(base));
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    assert(tam.current_tool_call_count("github") == 3);
    let r1, ok_r1 = tam.agent_tool_call("coder", "github", 2);
    assert(ok_r1 && r1.id == "replay-1" && r1.replay && r1.input == "{\"action\":\"open_pr\"}");

    // Edit again & press Cmd+Return -> appends replay-2 with modified text!
    ui.set_focus(tam.input_editor.id, false);
    press_key(ui, "a", true, false);
    press_key(ui, "Backspace");
    type_ascii(ui, "{\"action\":\"merge_pr\"}");
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    press_key(ui, "Return", true, false);
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    assert(tam.current_tool_call_count("github") == 4);
    let r2, ok_r2 = tam.agent_tool_call("coder", "github", 3);
    assert(ok_r2 && r2.id == "replay-2" && r2.replay && r2.input == "{\"action\":\"merge_pr\"}");

    // Re-edit and verify Ctrl+Return also triggers replay
    ui.set_focus(tam.input_editor.id, false);
    press_key(ui, "a", false, true);
    press_key(ui, "Backspace");
    type_ascii(ui, "{\"action\":\"tag_release\"}");
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    press_key(ui, "Return", false, true);
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    assert(tam.current_tool_call_count("github") == 5);
    let r3, ok_r3 = tam.agent_tool_call("coder", "github", 4);
    assert(ok_r3 && r3.id == "replay-3" && r3.input == "{\"action\":\"tag_release\"}");
}

// 3b. Failed drawer (Database -> ERROR), Running drawer (Terminal -> c4), & Idle right-side tool (Web -> ActiveNow -> Used)
fn test_failed_running_and_idle_right_tool_lifecycle() {
    kui_ui::set_test_clock(true, 150.0);
    defer kui_ui::set_test_clock(false);
    set_motion_reduced(false);
    kui::set_ui_language(kui::UiLanguage.English);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    var tam = kui_tool_access_map::new("tam-life")
        .with_tools(kui_tool_access_map::default_tools())
        .with_agents(kui_tool_access_map::default_agents())
        .with_default_agent("coder");
    let base = kui_tool_access_map::root_eid("tam-life");

    tam_frame(tam, ui, dl, 1280.0, 760.0);

    // 1. Open Database (Failed) -> ERROR heading, error message, @ 0:46, 280ms
    click_eid(ui, kui_tool_access_map::tmap_tool_eid(base, "database"));
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    kui_ui::set_test_clock(true, 150.30);
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    assert(has_text_exact(dl, "ERROR"));
    assert(has_text_substr(dl, "ERROR 42501: permission denied"));
    assert(has_text_exact(dl, "@ 0:46"));
    assert(has_text_exact(dl, "280ms"));

    // 2. Back -> Open Terminal (ActiveNow) -> selects LATEST running call "c4" (@ 0:52)
    click_eid(ui, kui_tool_access_map::drawer_back_eid(base));
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    kui_ui::set_test_clock(true, 150.60);
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    click_eid(ui, kui_tool_access_map::tmap_tool_eid(base, "terminal"));
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    kui_ui::set_test_clock(true, 150.90);
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    let term_sel, has_term_sel = tam.selected_call_id();
    assert(has_term_sel && term_sel == "c4");
    assert(has_text_exact(dl, "@ 0:52"));

    // 3. Back -> Open right-side Idle tool ("web", 0 calls) -> empty call copy + fallback ping JSON + Replay upgrades to ActiveNow -> Used
    click_eid(ui, kui_tool_access_map::drawer_back_eid(base));
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    kui_ui::set_test_clock(true, 151.20);
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    click_eid(ui, kui_tool_access_map::tmap_tool_eid(base, "web"));
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    kui_ui::set_test_clock(true, 151.50);
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    assert(has_text_substr(dl, "Not called yet"));
    assert(has_text_exact(dl, "No output yet"));
    assert(kui::text_value(tam.input_editor) == "{\n  \"ping\": true\n}");

    // Replay right-side tool -> returns to map while still Running -> right card shows Running & 1 ×!
    click_eid(ui, kui_tool_access_map::replay_btn_eid(base));
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    assert(tam.current_tool_call_count("web") == 1);
    click_eid(ui, kui_tool_access_map::drawer_back_eid(base));
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    kui_ui::set_test_clock(true, 151.80);
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    assert(has_text_exact(dl, "2 running"));

    // After 0.85s -> right-side Web search settles to Used ("Last call 340ms")!
    kui_ui::set_test_clock(true, 152.60);
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    assert(has_text_exact(dl, "1 running"));
    assert(has_text_exact(dl, "Last call 340ms"));
}

// 4. Replay persistence across Back + reopen, clones selected_call (not #0!), arbitrary >3 count, & reduced motion
fn test_replay_persistence_selected_clone_and_reduced_motion() {
    kui_ui::set_test_clock(true, 200.0);
    defer kui_ui::set_test_clock(false);
    set_motion_reduced(false);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    var tam = kui_tool_access_map::new("tam-rep");
    let base = kui_tool_access_map::root_eid("tam-rep");

    tam_frame(tam, ui, dl, 1280.0, 760.0);

    // Open GitHub (selects latest "c2"), replay WITHOUT editing -> clones "c2" (NOT "c1"!)
    click_eid(ui, kui_tool_access_map::tmap_tool_eid(base, "github"));
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    kui_ui::set_test_clock(true, 200.30);
    tam_frame(tam, ui, dl, 1280.0, 760.0);

    click_eid(ui, kui_tool_access_map::replay_btn_eid(base));
    tam_frame(tam, ui, dl, 1280.0, 760.0);

    let rep_c2, ok_rep2 = tam.agent_tool_call("coder", "github", 2);
    assert(ok_rep2 && rep_c2.input == "{\n  \"action\": \"commit_files\",\n  \"files\": [\"app/pricing/page.tsx\", \"lib/stripe.ts\"]\n}");
    assert(rep_c2.status == kui_tool_access_map::AccessRunStatus.Running);
    // Shimmer renders individual letters/words; verify toast & running status
    assert(tam.has_pending_replay);
    assert(tam.has_toast);

    // Advance test clock >= 0.85s -> pending replay completes cleanly as Done (340ms)
    kui_ui::set_test_clock(true, 201.25);
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    let rep_done, ok_done = tam.agent_tool_call("coder", "github", 2);
    assert(ok_done && rep_done.status == kui_tool_access_map::AccessRunStatus.Done);
    assert(rep_done.has_duration_ms && rep_done.duration_ms == 340);
    assert(!tam.has_pending_replay);

    // Advance test clock past 2.60s -> overlay toast auto-dismisses
    kui_ui::set_test_clock(true, 203.20);
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    assert(!tam.has_toast);

    // Now select call #0 ("c1") explicitly and replay -> clones "c1"'s input!
    click_eid(ui, kui_tool_access_map::crow_eid(base, "c1"));
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    let sel_c1, has_c1 = tam.selected_call_id();
    assert(has_c1 && sel_c1 == "c1");
    click_eid(ui, kui_tool_access_map::replay_btn_eid(base));
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    let rep_c1, ok_rep1 = tam.agent_tool_call("coder", "github", 3);
    assert(ok_rep1 && rep_c1.input == "{\n  \"action\": \"create_branch\",\n  \"branch\": \"feat/pricing-checkout\"\n}");

    // Do 3 more replays (total 5 replays = 7 calls on GitHub, well above old cap of 3!)
    tam.replay_selected_call();
    tam.replay_selected_call();
    tam.replay_selected_call();
    assert(tam.current_tool_call_count("github") == 7);

    // CRITICAL BUG FIX: Click Back -> MUST NOT delete replayed calls!
    click_eid(ui, kui_tool_access_map::drawer_back_eid(base));
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    assert(!tam.has_open_tool());
    assert(tam.current_tool_call_count("github") == 7);

    // Advance past 160ms exit presence and reopen GitHub -> all 7 calls persist and latest ("replay-5") is selected!
    kui_ui::set_test_clock(true, 203.50);
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    click_eid(ui, kui_tool_access_map::tmap_tool_eid(base, "github"));
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    kui_ui::set_test_clock(true, 203.80);
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    assert(tam.has_open_tool());
    assert(tam.current_tool_call_count("github") == 7);
    let last_sel, has_last = tam.selected_call_id();
    assert(has_last && last_sel == "replay-5");

    // CRITICAL REDUCED-MOTION FIX: under `ui.reduced_motion = true`, replay completes IMMEDIATELY as Done!
    ui.reduced_motion = true;
    click_eid(ui, kui_tool_access_map::replay_btn_eid(base));
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    assert(tam.current_tool_call_count("github") == 8);
    let rm_rec, ok_rm = tam.agent_tool_call("coder", "github", 7);
    assert(ok_rm);
    assert(rm_rec.status == kui_tool_access_map::AccessRunStatus.Done);
    assert(rm_rec.has_duration_ms && rm_rec.duration_ms == 310);
    assert(!tam.has_pending_replay);
    // Output viewer immediately shows completed reduced-motion replay response (not "Waiting...")
    assert(has_text_substr(dl, "\"ok\": true"));
    // Also verify on Stripe (2 calls fit inside max_h(228) scrollbox without scrolling): "310ms" renders visibly!
    tam.close_tool();
    tam.open_tool("stripe", true);
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    click_eid(ui, kui_tool_access_map::replay_btn_eid(base));
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    assert(has_text_exact(dl, "310ms"));
}

// 5. Hover spotlight & hub wire illumination springs
fn test_hover_spotlight_and_hub_illumination() {
    set_motion_reduced(true);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    var tam = kui_tool_access_map::new("tam-hov");
    let base = kui_tool_access_map::root_eid("tam-hov");

    tam_frame(tam, ui, dl, 1280.0, 760.0);

    // Hover GitHub card -> hovered_tool_id == "github"; GitHub opacity 1.0, Stripe dimmed to 0.30, Notion to 0.22
    hover_eid(ui, kui_tool_access_map::tmap_tool_eid(base, "github"));
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    assert(tam.has_hovered_tool && tam.hovered_tool_id == "github");
    let gh_ni = find_node_by_eid(ui, kui_tool_access_map::tmap_tool_eid(base, "github"));
    let st_ni = find_node_by_eid(ui, kui_tool_access_map::tmap_tool_eid(base, "stripe"));
    let nt_ni = find_node_by_eid(ui, kui_tool_access_map::tmap_tool_eid(base, "notion"));
    assert(gh_ni >= 0 && abs(ui.nodes[gh_ni].style.opacity - 1.0) < 0.02);
    assert(st_ni >= 0 && abs(ui.nodes[st_ni].style.opacity - 0.30) < 0.02);
    assert(nt_ni >= 0 && abs(ui.nodes[nt_ni].style.opacity - 0.22) < 0.02);

    // Hover Hub card -> hovered_agent_hub == true; allowed tools at 1.0, blocked at 0.22
    hover_eid(ui, kui_tool_access_map::hub_agent_card_eid(base));
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    assert(tam.hovered_agent_hub && !tam.has_hovered_tool);
    let st_ni2 = find_node_by_eid(ui, kui_tool_access_map::tmap_tool_eid(base, "stripe"));
    let nt_ni2 = find_node_by_eid(ui, kui_tool_access_map::tmap_tool_eid(base, "notion"));
    assert(st_ni2 >= 0 && abs(ui.nodes[st_ni2].style.opacity - 1.0) < 0.02);
    assert(nt_ni2 >= 0 && abs(ui.nodes[nt_ni2].style.opacity - 0.22) < 0.02);

    set_motion_reduced(false);
}

// 6. Keyboard shortcuts: Left/Right cycle agent tabs (not in editor!), Escape closes drawer
fn test_keyboard_navigation_and_escape() {
    set_motion_reduced(true);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    var tam = kui_tool_access_map::new("tam-kbd");
    let base = kui_tool_access_map::root_eid("tam-kbd");

    tam_frame(tam, ui, dl, 1280.0, 760.0);
    assert(tam.active_agent_id() == "coder");

    // ArrowRight cycles: coder -> writer -> analyst -> researcher -> coder
    ui.set_focus(base, true);
    press_key(ui, "ArrowRight");
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    assert(tam.active_agent_id() == "writer");

    press_key(ui, "ArrowRight");
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    assert(tam.active_agent_id() == "analyst");

    // ArrowLeft cycles backward: analyst -> writer -> coder -> researcher
    press_key(ui, "ArrowLeft");
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    assert(tam.active_agent_id() == "writer");

    press_key(ui, "ArrowLeft");
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    assert(tam.active_agent_id() == "coder");

    // Open GitHub & focus editor -> ArrowLeft/ArrowRight MUST NOT switch agents!
    click_eid(ui, kui_tool_access_map::tmap_tool_eid(base, "github"));
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    assert(tam.has_open_tool());
    ui.set_focus(tam.input_editor.id, false);
    let cur_before = tam.input_editor.cursor;
    press_key(ui, "Left");
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    assert(tam.active_agent_id() == "coder");
    assert(tam.has_open_tool());
    assert(tam.input_editor.cursor < cur_before);

    // Escape while editor is focused closes drawer and restores focus to root
    press_key(ui, "Escape");
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    assert(!tam.has_open_tool());
    assert(ui.is_focused(base));

    set_motion_reduced(false);
}

// 7. Singular/plural "1 call", loading skeleton, empty state + CTA restore, custom builders
fn test_singular_call_loading_empty_and_builders() {
    set_motion_reduced(true);
    kui::set_ui_language(kui::UiLanguage.English);

    // Custom single-call agent -> verifies singular "1 call" (not "1 calls"!)
    var tools: kui_tool_access_map::AccessTool[2] = [
        kui_tool_access_map::access_tool_new("github", "GitHub", "Repo ops"),
        kui_tool_access_map::access_tool_new("slack", "Slack", "Team chat"),
    ];
    var one_call: kui_tool_access_map::ToolCallRecord[1] = [
        kui_tool_access_map::call_done("s1", "{\"ping\":1}", "{\"pong\":1}", "0:03", 180),
    ];
    var grants: kui_tool_access_map::AgentToolAccess[1] = [
        kui_tool_access_map::agent_tool_access_new("github", one_call),
    ];
    var agents: kui_tool_access_map::MapAgent[1] = [
        kui_tool_access_map::map_agent_new("solo", "Solo", "GPT-5.4", kui_tool_access_map::AccessRunStatus.Done, "Run one check")
            .with_tools(grants),
    ];

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    var custom = kui_tool_access_map::new("tam-custom")
        .with_title("Permissions")
        .with_tools(tools)
        .with_agents(agents)
        .with_default_agent("solo");

    tam_frame(custom, ui, dl, 1280.0, 760.0);
    assert(has_text_exact(dl, "Permissions"));
    assert(has_text_exact(dl, "1 / 2 tools"));
    assert(has_text_exact(dl, "1 call"));
    assert(!has_text_exact(dl, "1 calls"));

    // Loading state renders skeleton bars (no header text)
    var loading_map = kui_tool_access_map::new("tam-load").with_loading(true);
    tam_frame(loading_map, ui, dl, 1280.0, 760.0);
    assert(!has_text_exact(dl, "Tool access"));
    assert(dl.quads.len >= 3);

    // Empty state renders shield + "Load sample map" CTA; clicking CTA restores default map
    var empty_map = kui_tool_access_map::new("tam-empty").with_empty(true);
    let eb = kui_tool_access_map::root_eid("tam-empty");
    tam_frame(empty_map, ui, dl, 1280.0, 760.0);
    assert(has_text_exact(dl, "No agents or tools configured"));
    assert(has_text_exact(dl, "Load sample map"));

    click_eid(ui, kui_tool_access_map::restore_tam_eid(eb));
    tam_frame(empty_map, ui, dl, 1280.0, 760.0);
    assert(!empty_map.empty);
    assert(has_text_exact(dl, "Tool access"));
    assert(has_text_exact(dl, "7 calls"));

    set_motion_reduced(false);
}

// 8. Responsive mobile (< 540 narrow vertical stack), dark mode, & EN/ZH localization
fn test_responsive_mobile_dark_and_chinese() {
    set_motion_reduced(true);
    set_theme_dark(true);
    kui::set_ui_language(kui::UiLanguage.English);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    var tam = kui_tool_access_map::new("tam-mob");
    let base = kui_tool_access_map::root_eid("tam-mob");

    // Render at mobile 390x760 (< 540 narrow breakpoint)
    tam_frame(tam, ui, dl, 390.0, 760.0);
    tam_frame(tam, ui, dl, 390.0, 760.0);

    // Mobile header hides "6 / 9 tools" and compacts "1 running" to "1"
    assert(has_text_exact(dl, "Tool access"));
    assert(has_text_exact(dl, "1"));
    assert(!has_text_exact(dl, "1 running"));
    assert(!has_text_exact(dl, "6 / 9 tools"));
    assert(has_text_exact(dl, "7 calls"));

    // Hub sits ABOVE tool cards, and GitHub + Web search stack vertically full-width!
    let hub_b = ui.bounds_of(kui_tool_access_map::hub_agent_card_eid(base));
    let gh_b = ui.bounds_of(kui_tool_access_map::tmap_tool_eid(base, "github"));
    let web_b = ui.bounds_of(kui_tool_access_map::tmap_tool_eid(base, "web"));
    assert(hub_b.origin.y + hub_b.size.height <= gh_b.origin.y + 1.0);
    assert(gh_b.origin.y + gh_b.size.height <= web_b.origin.y + 1.0);
    assert(gh_b.size.width > 300.0 && web_b.size.width > 300.0);
    assert(abs(gh_b.size.height - 46.0) < 0.6);

    // Narrow drawer hides description and stacks call list above input editor
    click_eid(ui, kui_tool_access_map::tmap_tool_eid(base, "github"));
    tam_frame(tam, ui, dl, 390.0, 760.0);
    assert(!has_text_substr(dl, "Branches, pull requests"));
    let cl_b = ui.bounds_of(kui_tool_access_map::calls_list_eid(base));
    let ed_b = ui.bounds_of(kui_tool_access_map::input_wrap_eid(base));
    assert(cl_b.origin.y + cl_b.size.height <= ed_b.origin.y + 1.0);

    // Chinese localization
    ui.chinese = true;
    tam_frame(tam, ui, dl, 1280.0, 760.0);
    assert(has_text_exact(dl, "工具访问图谱"));
    assert(has_text_exact(dl, "编码代理"));
    assert(has_text_exact(dl, "输入参数（可编辑）"));
    assert(has_text_exact(dl, "重放调用"));

    set_theme_dark(false);
    set_motion_reduced(false);
}

// 9. Demo session isolation (`previews[16]` + `begin_demo`) & backwards-compatible `State` alias
fn test_demo_session_isolation_and_compat() {
    set_motion_reduced(true);
    kui::set_ui_language(kui::UiLanguage.English);

    var ui0 = kui_ui::Ui { .. };
    var dl0 = kui_ui::DrawList { .. };
    ui0.preview_slot = 0;
    demo_frame(ui0, dl0, 1280.0, 760.0);
    let base0 = kui_tool_access_map::root_eid("tool-access-map");

    var ui1 = kui_ui::Ui { .. };
    var dl1 = kui_ui::DrawList { .. };
    ui1.preview_slot = 1;
    demo_frame(ui1, dl1, 1280.0, 760.0);

    // Mutate slot 0 (switch to Writer) — slot 1 MUST remain on Coder!
    click_eid(ui0, kui_tool_access_map::atab_eid(base0, "writer"));
    demo_frame(ui0, dl0, 1280.0, 760.0);
    assert(has_text_substr(dl0, "Draft changelog"));

    demo_frame(ui1, dl1, 1280.0, 760.0);
    assert(has_text_substr(dl1, "Build the pricing page"));

    // Backwards-compatible `State` type alias + `new` + `render`
    var compat: kui_tool_access_map::State = kui_tool_access_map::new("tam-compat");
    var ui2 = kui_ui::Ui { .. };
    var dl2 = kui_ui::DrawList { .. };
    ui2.begin_frame(1280.0, 760.0);
    let el = kui_tool_access_map::render(compat, ui2);
    kui_ui::finish_frame(ui2, dl2, el.idx);
    assert(has_text_exact(dl2, "Tool access"));

    set_motion_reduced(false);
}

fn main() {
    test_enforces_grants_and_replays_calls();
    test_desktop_geometry_cards_and_hub_to_tool_wires();
    test_real_editor_reset_run_modified_and_cmd_return();
    test_failed_running_and_idle_right_tool_lifecycle();
    test_replay_persistence_selected_clone_and_reduced_motion();
    test_hover_spotlight_and_hub_illumination();
    test_keyboard_navigation_and_escape();
    test_singular_call_loading_empty_and_builders();
    test_responsive_mobile_dark_and_chinese();
    test_demo_session_isolation_and_compat();
}
