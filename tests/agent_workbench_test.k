// Comprehensive parity tests for KUI Pro `agent-workbench` (AgentWorkbench):
//   1. Direct port of Rust unit test `agent_workbench_tracks_steps_inspection_and_done_state`
//   2. Full Rust public API: all 11 builders, queries, mutations, typed events, custom arbitrary
//      steps/files/tools, >4 files (+N more) & >4 tools (+N more tools), zero hardcoded indices
//   3. Desktop (1280x760), Mobile (390x760), and boxed (<720px) responsive stacked layouts,
//      zero horizontal overflow, exact SVG artwork (MAC_FOLDER, EXCEL, WORD, PDF, Google apps),
//      user speech bubble, dynamic wire geometry & hollow ports for 1..4+ tools
//   4. Live 2.65s auto-advance timer, pause while inspecting, and reduced-motion (zero RAF spin)
//   5. Hover spotlight, click-to-inspect (Agent/WorkLog, File, Tool), popover facts & matching
//      "For this request" steps, click-inside persistence, close button, click-outside & Escape
//      dismiss, keyboard Return/Space activation
//   6. Loading state (6 skeleton bars), Empty state + "Load sample run" same-frame restore,
//      Dark/Light mode, EN/ZH localization (ui.chinese & UiLanguage.Chinese), demo(ui) isolation

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.agent_workbench;

fn wb_frame(
    wb: kui_agent_workbench::AgentWorkbench&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = wb.render(ui);
    let root = kui_ui::div(ui).size_full().flex_col().child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn wb_boxed_frame(
    wb: kui_agent_workbench::AgentWorkbench&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    box_w: f32,
    vp_w: f32 = 1280.0,
    vp_h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(vp_w, vp_h);
    let el = wb.render(ui);
    let root = kui_ui::div(ui).size_full().flex_col().items_start()
        .child(kui_ui::div(ui).w(box_w).flex_col().child(el));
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
    let el = kui_agent_workbench::demo(ui);
    let root = kui_ui::div(ui).size_full().flex_col().child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn click_eid(ui: kui_ui::Ui&, id: u64) {
    let b = ui.bounds_of(id);
    assert(b.size.width > 0.5 && b.size.height > 0.5);
    let cx = b.origin.x + b.size.width * 0.5;
    let cy = b.origin.y + b.size.height * 0.5;
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: cx, y: cy, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: cx, y: cy, button: 1, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: cx, y: cy, button: 1, .. }, "");
}

fn click_xy(ui: kui_ui::Ui&, x: f32, y: f32) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x, y: y, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: x, y: y, button: 1, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: x, y: y, button: 1, .. }, "");
}

fn hover_eid(ui: kui_ui::Ui&, id: u64) {
    let b = ui.bounds_of(id);
    assert(b.size.width > 0.5 && b.size.height > 0.5);
    let cx = b.origin.x + b.size.width * 0.5;
    let cy = b.origin.y + b.size.height * 0.5;
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: cx, y: cy, .. }, "");
}

fn press_key(ui: kui_ui::Ui&, name: const u8[:]) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyDown, .. }, name);
}

fn count_text_exact(ui: const kui_ui::Ui&, needle: const u8[:]) -> i64 {
    var hits: i64 = 0;
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        if ui.nodes[idx].payload == kui_ui::NodePayloadKind.Text && ui.nodes[idx].data_len > 0 {
            let txt = ui.node_str(ui.nodes[idx].data_offset, ui.nodes[idx].data_len);
            if txt == needle { hits += 1; }
        }
        idx += 1;
    }
    hits
}

fn has_text_exact(ui: const kui_ui::Ui&, needle: const u8[:]) -> bool {
    count_text_exact(ui, needle) > 0
}

fn has_svg_containing(ui: const kui_ui::Ui&, needle: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        if ui.nodes[idx].payload == kui_ui::NodePayloadKind.Svg && ui.nodes[idx].data_len > 0 {
            let frag = ui.node_str(ui.nodes[idx].data_offset, ui.nodes[idx].data_len);
            if find(frag, needle) >= 0 { return true; }
        }
        idx += 1;
    }
    false
}

fn count_large_canvases(ui: const kui_ui::Ui&, min_w: f32) -> i64 {
    var hits: i64 = 0;
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        if ui.nodes[idx].payload == kui_ui::NodePayloadKind.CustomTris
            && ui.nodes[idx].tri_count > 0
            && ui.nodes[idx].layout_bounds.size.width >= min_w
        {
            hits += 1;
        }
        idx += 1;
    }
    hits
}

fn has_speech_bubble_corners(ui: const kui_ui::Ui&) -> bool {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let c = ui.nodes[idx].style.corners;
        if abs(c.top_left - 4.0) < 0.1 && abs(c.top_right - 10.0) < 0.1 && abs(c.bottom_right - 10.0) < 0.1 {
            return true;
        }
        idx += 1;
    }
    false
}

fn find_node_idx(ui: const kui_ui::Ui&, eid: u64) -> i64 {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        if ui.nodes[idx].eid == eid { return idx; }
        idx += 1;
    }
    -1
}

// 1. Direct port of Rust unit test `agent_workbench_tracks_steps_inspection_and_done_state`.
fn test_agent_workbench_tracks_steps_inspection_and_done_state() {
    kui_ui::set_test_clock(true, 1.0);
    defer kui_ui::set_test_clock(false);

    var wb = kui_agent_workbench::new("test-agent-workbench");
    assert(!wb.is_done());
    let vis0 = wb.visible_steps();
    assert(vis0.len == 2);
    assert(vis0[0].running);
    assert(vis0[0].id == "s2");
    assert(!vis0[1].running);
    assert(vis0[1].id == "s1");
    assert(wb.user.presence == kui::ProPresence.Hidden);

    // Inspect tool "gmail" -> emits TargetInspected(Tool("gmail")).
    wb.inspect(kui_agent_workbench::target_tool("gmail"));
    assert(kui_agent_workbench::target_matches_tool(wb.inspected_target(), "gmail"));

    // Toggling the same target closes it -> emits TargetInspected(None).
    wb.inspect(kui_agent_workbench::target_tool("gmail"));
    assert(kui_agent_workbench::target_is_none(wb.inspected_target()));

    // Advance through remaining 4 transitions (s3, s4, s5, done) -> Done.
    var adv: i64 = 0;
    while adv < 4 {
        wb.advance_demo_step();
        adv += 1;
    }
    assert(wb.is_done());
    let vis_done = wb.visible_steps();
    assert(vis_done.len == 3);
    assert(vis_done[0].id == "s5" && !vis_done[0].running);
    assert(vis_done[1].id == "s4" && !vis_done[1].running);
    assert(vis_done[2].id == "s3" && !vis_done[2].running);

    // Reset returns to step 1 (not done).
    wb.reset();
    assert(!wb.is_done());
    assert(wb.visible_steps().len == 2);

    // Live toggle emits LiveToggled only when changed.
    wb.set_live(false);
    wb.set_live(false);
    wb.set_live(true);

    // Verify full typed event stream via drain_events().
    let evs = wb.drain_events();
    assert(evs.len == 9);
    let ok0 = match evs[0] { TargetInspected ti => kui_agent_workbench::target_matches_tool(ti.target, "gmail"), _ => false };
    let ok1 = match evs[1] { TargetInspected ti => kui_agent_workbench::target_is_none(ti.target), _ => false };
    let ok2 = match evs[2] { StepAdvanced sa => sa.index == 2 && sa.step_id == "s3", _ => false };
    let ok3 = match evs[3] { StepAdvanced sa => sa.index == 3 && sa.step_id == "s4", _ => false };
    let ok4 = match evs[4] { StepAdvanced sa => sa.index == 4 && sa.step_id == "s5", _ => false };
    let ok5 = match evs[5] { StepAdvanced sa => sa.index == 5 && sa.step_id == "done", _ => false };
    let ok6 = match evs[6] { Reset => true, _ => false };
    let ok7 = match evs[7] { LiveToggled lt => !lt.live, _ => false };
    let ok8 = match evs[8] { LiveToggled lt => lt.live, _ => false };
    assert(ok0 && ok1 && ok2 && ok3 && ok4 && ok5 && ok6 && ok7 && ok8);
    assert(wb.events().len == 0);

    // Controlled workbench with custom tool & single completed step.
    var tools: kui_agent_workbench::WorkbenchTool[>..] = [];
    tools.push(kui_agent_workbench::tool_new("slack", "Slack", "Post · #ops"));
    var steps: kui_agent_workbench::WorkbenchStep[>..] = [];
    steps.push(kui_agent_workbench::step_new("a", "Posted deploy summary", "slack").with_running(false));

    let controlled = kui_agent_workbench::new("controlled-wb")
        .with_tools(tools)
        .with_steps(steps)
        .with_done(true);
    assert(controlled.is_done());
    assert(!controlled.live);
    let cvis = controlled.visible_steps();
    assert(cvis.len == 1);
    assert(!cvis[0].running);
    assert(cvis[0].text == "Posted deploy summary");
}

// 2. Arbitrary custom data (>4 files, >4 tools, non-zero file/tool step targets, zero hardcoded indices).
fn test_custom_data_overflow_and_zero_hardcoded_indices() {
    kui_ui::set_test_clock(true, 2.0);
    defer kui_ui::set_test_clock(false);
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);
    ui.reduced_motion = true;

    var files: kui_agent_workbench::WorkbenchFile[>..] = [];
    files.push(kui_agent_workbench::file_new("f0", "readme.txt", "4 KB"));
    files.push(kui_agent_workbench::file_new("f1", "metrics.csv", "18 KB"));
    files.push(kui_agent_workbench::file_new("f2", "design-spec.docx", "9 pages"));
    files.push(kui_agent_workbench::file_new("f3", "audit.pdf", "22 pages"));
    files.push(kui_agent_workbench::file_new("f4", "notes.md", "2 KB"));
    files.push(kui_agent_workbench::file_new("f5", "budget.xls", "91 KB"));

    var tools: kui_agent_workbench::WorkbenchTool[>..] = [];
    tools.push(kui_agent_workbench::tool_new("gh", "GitHub", "Read PRs").with_last("Merged #402", "1h ago"));
    tools.push(kui_agent_workbench::tool_new("slk", "Slack", "Post · #release").with_last("Notified on-call", "3h ago"));
    tools.push(kui_agent_workbench::tool_new("str", "Stripe", "Read invoices"));
    tools.push(kui_agent_workbench::tool_new("fig", "Figma", "Read frames"));
    tools.push(kui_agent_workbench::tool_new("hs", "HubSpot", "Read CRM"));

    // Arbitrary steps: f1 completed (index 1, NOT 0), slk calling (index 1), f2 explicitly reading via with_reading!
    var steps: kui_agent_workbench::WorkbenchStep[>..] = [];
    steps.push(kui_agent_workbench::step_new("c1", "Scanned metrics.csv", "files").with_file_id("f1").with_running(false));
    steps.push(kui_agent_workbench::step_new("c2", "Drafting #release update", "slk").with_running(true));

    var wb = kui_agent_workbench::new("custom-ov")
        .with_title("Release Desk")
        .with_user(kui_agent_workbench::user_new("Nora Lin", "Summarize release readiness and notify #release.").with_presence(kui::ProPresence.Online))
        .with_agent(kui_agent_workbench::agent_new("custom-bot", "Release Bot").with_subtitle("Production workspace"))
        .with_files(files)
        .with_tools(tools)
        .with_steps(steps)
        .with_reading("f2");

    wb_frame(wb, ui, dl, 1280.0, 760.0);
    wb_frame(wb, ui, dl, 1280.0, 760.0);

    // >4 files: 3 rows shown + "+3 more" + header "6 files", preserving ALL meta strings (never overwritten!)
    assert(has_text_exact(ui, "6 files"));
    assert(has_text_exact(ui, "+3 more"));
    assert(has_text_exact(ui, "4 KB"));
    assert(has_text_exact(ui, "18 KB"));
    assert(has_text_exact(ui, "9 pages"));
    assert(!has_text_exact(ui, "audit.pdf"));
    assert(!has_text_exact(ui, "Reading"));
    assert(!has_text_exact(ui, "Read"));

    // >4 tools: 3 shown + 4th "+2 more tools" overflow card!
    assert(has_text_exact(ui, "GitHub"));
    assert(has_text_exact(ui, "Slack"));
    assert(has_text_exact(ui, "Stripe"));
    assert(has_text_exact(ui, "+2 more tools"));
    assert(!has_text_exact(ui, "Figma"));
    assert(has_text_exact(ui, "Nothing yet")); // Stripe has empty `last`

    // Slack is Calling with live step text; GitHub & Stripe are Ready (derived purely from step.at == "slk")
    assert(count_text_exact(ui, "Calling") == 1);
    assert(count_text_exact(ui, "Ready") == 2);
    assert(count_text_exact(ui, "Drafting #release update") == 2); // Work log + Slack card
    assert(has_text_exact(ui, "Working"));

    // Verify dynamic wires connect to all 4 tool cards (including overflow card)!
    let base = kui_ui::eid_hash("custom-ov");
    let ov_b = ui.bounds_of(kui_agent_workbench::tool_overflow_eid(base));
    assert(ov_b.size.width > 100.0 && ov_b.size.height > 40.0);
    assert(count_large_canvases(ui, 600.0) == 2); // wires_bg + ports_fg

    // Verify exact boundary: 4 files shows all 4 (NO "+N more"), 4 tools shows all 4 (NO overflow card)
    var four_files: kui_agent_workbench::WorkbenchFile[>..] = [];
    four_files.push(kui_agent_workbench::file_new("a", "a.xlsx", "1 KB"));
    four_files.push(kui_agent_workbench::file_new("b", "b.docx", "2 KB"));
    four_files.push(kui_agent_workbench::file_new("c", "c.pdf", "3 KB"));
    four_files.push(kui_agent_workbench::file_new("d", "d.txt", "4 KB"));
    var four_tools: kui_agent_workbench::WorkbenchTool[>..] = [];
    four_tools.push(kui_agent_workbench::tool_new("t1", "Gmail", "s1"));
    four_tools.push(kui_agent_workbench::tool_new("t2", "Slack", "s2"));
    four_tools.push(kui_agent_workbench::tool_new("t3", "Stripe", "s3"));
    four_tools.push(kui_agent_workbench::tool_new("t4", "Figma", "s4"));
    var wb_four = kui_agent_workbench::new("four-wb").with_files(four_files).with_tools(four_tools);
    wb_frame(wb_four, ui, dl, 1280.0, 760.0);
    wb_frame(wb_four, ui, dl, 1280.0, 760.0);
    assert(has_text_exact(ui, "d.txt"));
    assert(!has_text_exact(ui, "+1 more"));
    assert(has_text_exact(ui, "Figma"));
    assert(!has_text_exact(ui, "+1 more tools"));
    assert(count_large_canvases(ui, 600.0) == 2);

    // Verify Chinese overflow labels for >4 files & >4 tools
    ui.chinese = true;
    wb_frame(wb, ui, dl, 1280.0, 760.0);
    assert(has_text_exact(ui, "6 个文件"));
    assert(has_text_exact(ui, "另外 3 个文件"));
    assert(has_text_exact(ui, "另外 2 个工具"));
    ui.chinese = false;

    // Verify 1-file singular label & empty steps "Waiting for a request" + "Ready" status pill.
    var one_file: kui_agent_workbench::WorkbenchFile[>..] = [];
    one_file.push(kui_agent_workbench::file_new("solo", "summary.pdf", "2 pages"));
    var one_tool: kui_agent_workbench::WorkbenchTool[>..] = [];
    one_tool.push(kui_agent_workbench::tool_new("mail", "Gmail", "Read"));
    var no_steps: kui_agent_workbench::WorkbenchStep[>..] = [];

    var wb_idle = kui_agent_workbench::new("idle-wb")
        .with_files(one_file)
        .with_tools(one_tool)
        .with_steps(no_steps)
        .with_reading("", false);
    wb_frame(wb_idle, ui, dl, 1280.0, 760.0);
    wb_frame(wb_idle, ui, dl, 1280.0, 760.0);
    assert(has_text_exact(ui, "1 file"));
    assert(has_text_exact(ui, "Waiting for a request"));
    assert(count_text_exact(ui, "Ready") == 2); // Agent pill + Gmail pill
    // Single tool card width in desktop mode is 258px (total_cards < 3)
    let solo_b = ui.bounds_of(kui_agent_workbench::tool_hit_eid(kui_ui::eid_hash("idle-wb"), "mail"));
    assert(abs(solo_b.size.width - 258.0) < 2.0);
}

// 3. Desktop (1280x760), Mobile (390x760), and boxed (<720px) responsive layout + exact artwork.
fn test_desktop_mobile_responsive_layout_and_artwork() {
    kui_ui::set_test_clock(true, 1.0);
    defer kui_ui::set_test_clock(false);
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);
    ui.reduced_motion = true;

    var wb = kui_agent_workbench::new("resp-wb");
    let base = kui_ui::eid_hash("resp-wb");

    // Desktop 1280x760 (2 frames so wires/ports measure exact card bounds)
    wb_frame(wb, ui, dl, 1280.0, 760.0);
    wb_frame(wb, ui, dl, 1280.0, 760.0);

    // NO invented top bar controls ("Next step", "Reset", "1 / 5")
    assert(!has_text_exact(ui, "Next step"));
    assert(!has_text_exact(ui, "Reset"));
    assert(!has_text_exact(ui, "1 / 5"));

    let sb = ui.bounds_of(kui_agent_workbench::stage_eid(base));
    let ub = ui.bounds_of(kui_agent_workbench::user_card_eid(base));
    let ab = ui.bounds_of(kui_agent_workbench::agent_hit_eid(base));
    let fb = ui.bounds_of(kui_agent_workbench::files_card_eid(base));
    let t0b = ui.bounds_of(kui_agent_workbench::tool_hit_eid(base, "gmail"));
    let t1b = ui.bounds_of(kui_agent_workbench::tool_hit_eid(base, "calendar"));
    let t2b = ui.bounds_of(kui_agent_workbench::tool_hit_eid(base, "drive"));

    assert(sb.size.width <= 1080.5 && sb.size.width >= 1000.0);
    // Horizontal side-by-side layout with flex weights 1.0 : 1.38 : 1.08
    assert(ub.right() < ab.left());
    assert(ab.right() < fb.left());
    assert(ab.size.width > fb.size.width && fb.size.width > ub.size.width);
    // Tools arranged horizontally below Agent
    assert(t0b.top() > ab.bottom() + 20.0);
    assert(t0b.right() < t1b.left());
    assert(t1b.right() < t2b.left());
    assert(t2b.right() <= 1280.5);

    // Exact SVG artwork: MAC_FOLDER, EXCEL, WORD, PDF, Gmail, Google Calendar, Google Drive
    assert(has_svg_containing(ui, "#6DC4F7")); // MAC_FOLDER_SVG
    assert(has_svg_containing(ui, "#107C41")); // EXCEL_FILE_SVG
    assert(has_svg_containing(ui, "#185ABD")); // WORD_FILE_SVG
    assert(has_svg_containing(ui, "#B30B00")); // PDF_FILE_SVG
    assert(has_svg_containing(ui, "#EA4335")); // Gmail / Calendar red
    assert(has_svg_containing(ui, "#1A73E8")); // Google Calendar blue
    assert(has_svg_containing(ui, "#00AC47")); // Google Drive green
    assert(dl.vertices.len > 200);
    assert(has_speech_bubble_corners(ui));

    // Verify each raw SVG triangulates cleanly into non-empty vector vertices
    var svg_dl = kui_ui::DrawList { .. };
    let icon_rect = kui_ui::bounds(0.0, 0.0, 32.0, 32.0);
    kui_ui::render_svg_fragment(svg_dl, kui_agent_workbench::MAC_FOLDER_SVG, icon_rect, 32.0, kgpui::white());
    let v_folder = svg_dl.vertices.len;
    assert(v_folder > 0);
    kui_ui::render_svg_fragment(svg_dl, kui_agent_workbench::EXCEL_FILE_SVG, icon_rect, 32.0, kgpui::white());
    let v_excel = svg_dl.vertices.len - v_folder;
    assert(v_excel > 0);
    kui_ui::render_svg_fragment(svg_dl, kui_agent_workbench::WORD_FILE_SVG, icon_rect, 32.0, kgpui::white());
    let v_word = svg_dl.vertices.len - v_folder - v_excel;
    assert(v_word > 0);
    kui_ui::render_svg_fragment(svg_dl, kui_agent_workbench::PDF_FILE_SVG, icon_rect, 24.0, kgpui::white());
    let v_pdf = svg_dl.vertices.len - v_folder - v_excel - v_word;
    assert(v_pdf > 0);

    // Dynamic wires & hollow ports rendered on desktop (both wires_bg and ports_fg)
    assert(count_large_canvases(ui, 600.0) == 2);

    // When a popover is open on desktop, foreground hollow ports hide so they never overlap popover
    wb.inspect(kui_agent_workbench::target_agent());
    wb_frame(wb, ui, dl, 1280.0, 760.0);
    assert(count_large_canvases(ui, 600.0) == 1);
    wb.inspect(kui_agent_workbench::target_none());
    wb_frame(wb, ui, dl, 1280.0, 760.0);
    assert(count_large_canvases(ui, 600.0) == 2);

    // Mobile 390x760 -> switches immediately to stacked vertical mode, hiding wires/ports, zero overflow
    wb_frame(wb, ui, dl, 390.0, 760.0);
    let m_ub = ui.bounds_of(kui_agent_workbench::user_card_eid(base));
    let m_ab = ui.bounds_of(kui_agent_workbench::agent_hit_eid(base));
    let m_fb = ui.bounds_of(kui_agent_workbench::files_card_eid(base));
    let m_t0 = ui.bounds_of(kui_agent_workbench::tool_hit_eid(base, "gmail"));
    let m_t1 = ui.bounds_of(kui_agent_workbench::tool_hit_eid(base, "calendar"));

    assert(m_ub.bottom() < m_ab.top());
    assert(m_ab.bottom() < m_fb.top());
    assert(m_fb.bottom() < m_t0.top());
    assert(m_t0.bottom() < m_t1.top());
    assert(m_ub.right() <= 390.5);
    assert(m_ab.right() <= 390.5);
    assert(m_fb.right() <= 390.5);
    assert(m_t0.right() <= 390.5);
    assert(m_t1.right() <= 390.5);
    // Wires/ports completely hidden in stacked mode (zero large stage canvases)
    assert(count_large_canvases(ui, 100.0) == 0);

    // Boxed 640px container inside 1280x760 viewport -> stacks once measured width < 720
    var wb_box = kui_agent_workbench::new("boxed-wb");
    let bbase = kui_ui::eid_hash("boxed-wb");
    wb_boxed_frame(wb_box, ui, dl, 640.0, 1280.0, 760.0);
    wb_boxed_frame(wb_box, ui, dl, 640.0, 1280.0, 760.0);
    let b_ub = ui.bounds_of(kui_agent_workbench::user_card_eid(bbase));
    let b_ab = ui.bounds_of(kui_agent_workbench::agent_hit_eid(bbase));
    assert(b_ub.bottom() < b_ab.top());
    assert(b_ab.right() <= 640.5);
}

// 4. Live 2.65s auto-advance timer, pause while inspecting, and reduced motion (zero RAF spin).
fn test_live_auto_advance_timer_and_reduced_motion() {
    kui_ui::set_test_clock(true, 10.0);
    defer kui_ui::set_test_clock(false);
    kui::reset_theme();
    kui::theme_global_mut().reduced_motion = false;

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);
    ui.reduced_motion = false;

    var wb = kui_agent_workbench::new("live-wb");
    wb_frame(wb, ui, dl, 1280.0, 760.0);
    assert(wb.demo_phase == 1);
    assert(ui.needs_redraw);

    // +2.0s (< 2.65s): does not advance yet
    kui_ui::advance_test_clock(2.0);
    wb_frame(wb, ui, dl, 1280.0, 760.0);
    assert(wb.demo_phase == 1);

    // +0.7s (total 2.7s >= 2.65s): advances to phase 2 (calendar)
    kui_ui::advance_test_clock(0.7);
    wb_frame(wb, ui, dl, 1280.0, 760.0);
    assert(wb.demo_phase == 2);
    let evs = wb.drain_events();
    assert(evs.len == 1);
    let adv_ok = match evs[0] { StepAdvanced sa => sa.index == 2 && sa.step_id == "s3", _ => false };
    assert(adv_ok);

    // Opening a popover pauses auto-advance even after +6.0s
    wb.inspect(kui_agent_workbench::target_agent());
    kui_ui::advance_test_clock(6.0);
    wb_frame(wb, ui, dl, 1280.0, 760.0);
    assert(wb.demo_phase == 2);

    // Closing popover allows auto-advance on elapsed >= 2.65s
    wb.inspect(kui_agent_workbench::target_none());
    wb_frame(wb, ui, dl, 1280.0, 760.0);
    assert(wb.demo_phase == 3);

    // Reduced motion: does NOT auto-advance and stops requesting RAF after bounds settle!
    var ui_rm = kui_ui::Ui { .. };
    kui::init(ui_rm);
    ui_rm.reduced_motion = true;
    var wb_rm = kui_agent_workbench::new("rm-wb");
    wb_frame(wb_rm, ui_rm, dl, 1280.0, 760.0); // frame 1 settles bounds
    wb_frame(wb_rm, ui_rm, dl, 1280.0, 760.0); // frame 2 has bounds -> zero RAF spin!
    assert(!ui_rm.needs_redraw);
    kui_ui::advance_test_clock(10.0);
    wb_frame(wb_rm, ui_rm, dl, 1280.0, 760.0);
    assert(wb_rm.demo_phase == 1);
    assert(!ui_rm.needs_redraw);

    // Global disabled_motion() also halts timer and RAF spin
    kui::theme_global_mut().reduced_motion = true;
    defer { kui::theme_global_mut().reduced_motion = false; };
    var ui_dm = kui_ui::Ui { .. };
    kui::init(ui_dm);
    ui_dm.reduced_motion = false;
    var wb_dm = kui_agent_workbench::new("dm-wb");
    wb_frame(wb_dm, ui_dm, dl, 1280.0, 760.0);
    wb_frame(wb_dm, ui_dm, dl, 1280.0, 760.0);
    assert(!ui_dm.needs_redraw);
    kui_ui::advance_test_clock(5.0);
    wb_frame(wb_dm, ui_dm, dl, 1280.0, 760.0);
    assert(wb_dm.demo_phase == 1);
    assert(!ui_dm.needs_redraw);
}

// 5. Hover spotlight, click inspection, popover facts + "For this request", outside click & keyboard.
fn test_hover_click_popover_outside_dismiss_and_keyboard() {
    kui_ui::set_test_clock(true, 1.0);
    defer kui_ui::set_test_clock(false);
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);
    ui.reduced_motion = true;

    var wb = kui_agent_workbench::new("int-wb");
    let base = kui_ui::eid_hash("int-wb");
    wb_frame(wb, ui, dl, 1280.0, 760.0);
    wb_frame(wb, ui, dl, 1280.0, 760.0);

    // Hover spotlight across User, Agent/WorkLog, Files, and Tool cards
    hover_eid(ui, kui_agent_workbench::user_card_eid(base));
    wb_frame(wb, ui, dl, 1280.0, 760.0);
    assert(wb.hovered_link == "user");

    hover_eid(ui, kui_agent_workbench::work_log_eid(base));
    wb_frame(wb, ui, dl, 1280.0, 760.0);
    assert(wb.hovered_link == "agent");

    hover_eid(ui, kui_agent_workbench::files_card_eid(base));
    wb_frame(wb, ui, dl, 1280.0, 760.0);
    assert(wb.hovered_link == "files");

    hover_eid(ui, kui_agent_workbench::tool_hit_eid(base, "calendar"));
    wb_frame(wb, ui, dl, 1280.0, 760.0);
    assert(wb.hovered_link == "calendar");

    // Click inside WorkLog opens Agent popover with facts & "For this request" steps
    click_eid(ui, kui_agent_workbench::work_log_eid(base));
    wb_frame(wb, ui, dl, 1280.0, 760.0);
    assert(kui_agent_workbench::target_is_agent(wb.inspected_target()));
    assert(has_text_exact(ui, "Claude Sonnet 4.5"));
    assert(has_text_exact(ui, "Ask before external sends"));
    assert(has_text_exact(ui, "For this request"));
    assert(count_text_exact(ui, "Reading budget-q4.xlsx") >= 2); // Work log + Popover

    // Clicking inside popover body does NOT dismiss it
    let pop_b = ui.bounds_of(kui_agent_workbench::info_pop_eid(base));
    assert(pop_b.size.width > 100.0 && pop_b.size.height > 80.0);
    click_xy(ui, pop_b.origin.x + 20.0, pop_b.origin.y + pop_b.size.height - 14.0);
    wb_frame(wb, ui, dl, 1280.0, 760.0);
    assert(kui_agent_workbench::target_is_agent(wb.inspected_target()));

    // Clicking close button dismisses popover
    click_eid(ui, kui_agent_workbench::pop_close_eid(base));
    wb_frame(wb, ui, dl, 1280.0, 760.0);
    assert(kui_agent_workbench::target_is_none(wb.inspected_target()));

    // Click File row "budget" -> opens File popover with Reading badge & Excel facts
    click_eid(ui, kui_agent_workbench::file_row_eid(base, "budget"));
    wb_frame(wb, ui, dl, 1280.0, 760.0);
    assert(kui_agent_workbench::target_matches_file(wb.inspected_target(), "budget"));
    assert(has_text_exact(ui, "Reading"));
    assert(has_text_exact(ui, "Excel workbook"));
    assert(has_text_exact(ui, "Summary, Headcount, Runway"));

    // Click Tool "gmail" -> switches popover to Gmail (untouched at phase 1 -> "Not touched yet in this run")
    click_eid(ui, kui_agent_workbench::tool_hit_eid(base, "gmail"));
    wb_frame(wb, ui, dl, 1280.0, 760.0);
    assert(kui_agent_workbench::target_matches_tool(wb.inspected_target(), "gmail"));
    assert(has_text_exact(ui, "60 sends / hr"));
    assert(has_text_exact(ui, "Not touched yet in this run"));

    // Click outside on empty background (5, 5) dismisses popover cleanly
    click_xy(ui, 5.0, 5.0);
    wb_frame(wb, ui, dl, 1280.0, 760.0);
    assert(kui_agent_workbench::target_is_none(wb.inspected_target()));

    // Keyboard activation (Return / Space) opens focused tool popover, Escape dismisses & restores focus to root
    let cal_eid = kui_agent_workbench::tool_hit_eid(base, "calendar");
    ui.set_focus(cal_eid, true);
    press_key(ui, "Return");
    wb_frame(wb, ui, dl, 1280.0, 760.0);
    assert(kui_agent_workbench::target_matches_tool(wb.inspected_target(), "calendar"));

    press_key(ui, "Escape");
    wb_frame(wb, ui, dl, 1280.0, 760.0);
    assert(kui_agent_workbench::target_is_none(wb.inspected_target()));
    assert(ui.focused_eid == base);

    // Space also toggles focused agent card
    ui.set_focus(kui_agent_workbench::agent_hit_eid(base), true);
    press_key(ui, "Space");
    wb_frame(wb, ui, dl, 1280.0, 760.0);
    assert(kui_agent_workbench::target_is_agent(wb.inspected_target()));
    assert(find_node_idx(ui, kui_agent_workbench::info_pop_eid(base)) >= 0);
}

// 6. Loading skeleton, Empty state + "Load sample run", Dark/Light, EN/ZH i18n, & demo(ui) isolation.
fn test_loading_empty_localization_theme_and_demo_isolation() {
    kui_ui::set_test_clock(true, 1.0);
    defer kui_ui::set_test_clock(false);
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);
    ui.reduced_motion = true;

    // Loading state renders 6 skeleton bars and respects reduced motion
    var wb_load = kui_agent_workbench::new("load-wb").with_loading(true);
    wb_frame(wb_load, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);
    assert(!has_text_exact(ui, "Ryan Brooks"));
    assert(dl.quads.len >= 6);
    // Loading state at 390px stacks without horizontal overflow
    wb_frame(wb_load, ui, dl, 390.0, 760.0);
    assert(ui.bounds_of(kui_agent_workbench::stage_eid(kui_ui::eid_hash("load-wb"))).right() <= 390.5);

    // Empty state via with_empty(true) AND clicking "Load sample run" restores live workbench same-frame!
    var wb_empty = kui_agent_workbench::new("empty-wb").with_empty(true);
    let ebase = kui_ui::eid_hash("empty-wb");
    wb_frame(wb_empty, ui, dl, 1280.0, 760.0);
    assert(has_text_exact(ui, "No active workbench"));
    assert(has_text_exact(ui, "Load sample run"));
    click_eid(ui, kui_agent_workbench::restore_demo_eid(ebase));
    wb_frame(wb_empty, ui, dl, 1280.0, 760.0);
    assert(!wb_empty.empty);
    assert(wb_empty.files.len == 3 && wb_empty.tools.len == 3);
    assert(has_text_exact(ui, "Ryan Brooks"));
    assert(has_text_exact(ui, "Uploaded files"));

    // Empty state also triggers when both files and tools are empty
    var no_files: kui_agent_workbench::WorkbenchFile[>..] = [];
    var no_tools: kui_agent_workbench::WorkbenchTool[>..] = [];
    var wb_zero = kui_agent_workbench::new("zero-wb").with_files(no_files).with_tools(no_tools);
    wb_frame(wb_zero, ui, dl, 1280.0, 760.0);
    assert(has_text_exact(ui, "No active workbench"));

    // Chinese localization via UiLanguage.Chinese AND Dark mode
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::set_ui_language(kui::UiLanguage.Chinese);
    defer kui::set_ui_language(kui::UiLanguage.English);
    defer kui::reset_theme();
    ui.dark_mode = true;

    var wb_zh = kui_agent_workbench::new("zh-wb");
    wb_zh.inspect(kui_agent_workbench::target_agent());
    wb_frame(wb_zh, ui, dl, 1280.0, 760.0);
    assert(has_text_exact(ui, "智能助手"));
    assert(has_text_exact(ui, "运行于你的 Google 账户"));
    assert(has_text_exact(ui, "已上传文件"));
    assert(has_text_exact(ui, "3 个文件"));
    assert(has_text_exact(ui, "运行中"));
    assert(has_text_exact(ui, "本次请求记录"));
    assert(has_text_exact(ui, "正在读取 budget-q4.xlsx"));

    // Chinese localization via ui.chinese flag when global language is English
    kui::set_ui_language(kui::UiLanguage.English);
    ui.chinese = true;
    var wb_zh_empty = kui_agent_workbench::new("zh-empty-wb").with_empty(true);
    wb_frame(wb_zh_empty, ui, dl, 1280.0, 760.0);
    assert(has_text_exact(ui, "暂无活动工作台"));
    assert(has_text_exact(ui, "加载示例运行"));

    // Session-isolated demo(ui) across preview slots 0 and 1 + backwards-compatible render(ui, wb)
    ui.chinese = false;
    ui.dark_mode = false;
    kui::reset_theme();

    var ui0 = kui_ui::Ui { .. };
    var ui1 = kui_ui::Ui { .. };
    kui::init(ui0);
    kui::init(ui1);
    ui0.reduced_motion = true;
    ui1.reduced_motion = true;
    ui0.preview_slot = 0;
    ui1.preview_slot = 1;

    demo_frame(ui0, dl, 1280.0, 760.0);
    demo_frame(ui1, dl, 1280.0, 760.0);
    // Inspect Agent in slot 0 only; slot 1 remains unaffected
    click_eid(ui0, kui_agent_workbench::agent_hit_eid(kui_ui::eid_hash("agent-workbench")));
    demo_frame(ui0, dl, 1280.0, 760.0);
    demo_frame(ui1, dl, 1280.0, 760.0);
    assert(has_text_exact(ui0, "For this request"));
    assert(!has_text_exact(ui1, "For this request"));

    // Backwards-compatible render(ui, wb) overload
    var compat_wb = kui_agent_workbench::AgentWorkbench {};
    kui_agent_workbench::populate_default_workbench(compat_wb);
    ui0.begin_frame(1280.0, 760.0);
    let cel = kui_agent_workbench::render(ui0, compat_wb);
    let croot = kui_ui::div(ui0).size_full().flex_col().child(cel);
    kui_ui::finish_frame(ui0, dl, croot.idx);
    ui0.clear_events();
    assert(has_text_exact(ui0, "Ryan Brooks"));
}
