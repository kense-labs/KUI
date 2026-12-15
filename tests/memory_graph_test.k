// Comprehensive parity tests for KUI `memory-graph` (MemoryGraph):
//   1. Direct 1:1 port of Rust GPUI unit test:
//      - `memory_graph_toggles_forgets_and_adds_files_and_tools` (including `with_replaces` + `sync_outdated` + typed events)
//   2. Critical bug-fix verification:
//      - Connecting Stripe FIRST and toggling Stripe directly by ID with 0-frame lag (no bitmask mismatch!)
//      - Instance-scoped switch IDs (`base` + node ID) — zero cross-instance collisions
//      - All 3 sample files (`tokens-freeze.pdf`, `q1-roadmap.xlsx`, `voice-guide.docx`) + `>6` `"+N more · click to cycle"` pagination
//      - Live cycling skips disabled memories/tools, falls back to `"Recalling N memories"` & subtitle, and pauses while any overlay is open
//   3. Visual & motion parity:
//      - Connected-path hover spotlight (`related` / `replaces` / `via` dimming to `0.30` sprung) + outer-left dashed arcs (amber/blue)
//      - Gradient Floor 1.0s rising bottom `linear_gradient` wash on initial/learned/connected/cycled cards (and suppressed under reduced motion)
//      - Real vector SVG artwork (`CHAT_BUBBLE_SVG`, `EXCEL_SVG`, `WORD_SVG`, `PDF_SVG`, Gmail, Notion `.md`, Globe Link, `with_app`)
//      - Anchored `272px` floating `.overlay()` popovers (`shadow_lg()`, zero layout jump, click-outside & `Escape` dismiss, `Up`/`Down`/`Return`/`Space`)
//      - Auto-expiring floating `.overlay()` `pro_timed_toast` on forget/add/connect
//   4. Responsive desktop (`1280x760`, `STAGE_H=564`, `CARD_H=74`, `AGENT_H=100`, `AGENT_W=220`, `CARD_W=168..208`, no `486px` clip)
//      & stacked mobile (`390x760`, zero horizontal overflow across all states)
//   5. Loading skeletons, empty state + `"Load sample graph"` CTA, reduced motion (`ui.reduced_motion` & `kui::disabled_motion()`),
//      Dark theme, EN/ZH localization (`ui.chinese` & `kui::UiLanguage.Chinese`), and session-isolated `demo(ui)`.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.memory_graph;

fn mg_frame(
    mg: kui_memory_graph::MemoryGraph&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = mg.render(ui);
    let root = kui_ui::div(ui).w_full().min_h(h).flex_col().child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn mg_demo_frame(
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = kui_memory_graph::demo(ui);
    let root = kui_ui::div(ui).w_full().min_h(h).flex_col().child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn hover_at(ui: kui_ui::Ui&, x: f32, y: f32) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x, y: y, .. }, "");
}

fn hover_eid(ui: kui_ui::Ui&, target: u64) {
    let b = ui.bounds_of(target);
    assert(b.size.width > 0.0 && b.size.height > 0.0);
    hover_at(ui, b.origin.x + b.size.width * 0.5, b.origin.y + b.size.height * 0.5);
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

fn move_away(ui: kui_ui::Ui&) {
    hover_at(ui, 1.0, 1.0);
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

fn str_contains(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    if hay.len < needle.len { return false; }
    var i: i64 = 0;
    while i <= hay.len - needle.len {
        var ok = true;
        var j: i64 = 0;
        while j < needle.len {
            if hay[i + j] != needle[j] {
                ok = false;
                break;
            }
            j += 1;
        }
        if ok { return true; }
        i += 1;
    }
    false
}

fn ui_has_text(ui: const kui_ui::Ui&, needle: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let nd .= ui.nodes[idx];
        if nd.payload == kui_ui::NodePayloadKind.Text && nd.data_len > 0 {
            let txt = ui.node_str(nd.data_offset, nd.data_len);
            if str_contains(txt, needle) { return true; }
        }
        idx += 1;
    }
    false
}

fn ui_has_aria(ui: const kui_ui::Ui&, needle: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let nd .= ui.nodes[idx];
        if nd.aria_len > 0 {
            let txt = ui.node_str(nd.aria_offset, nd.aria_len);
            if str_contains(txt, needle) { return true; }
        }
        idx += 1;
    }
    false
}

fn ui_count_text_descendants(ui: const kui_ui::Ui&, ancestor_idx: i32) -> i64 {
    var cnt: i64 = 0;
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        if ui.nodes[idx].payload == kui_ui::NodePayloadKind.Text {
            var cur = ui.nodes[idx].parent;
            while cur >= 0 && cur < ui.nodes.len {
                if cur == ancestor_idx {
                    cnt += 1;
                    break;
                }
                cur = ui.nodes[cur].parent;
            }
        }
        idx += 1;
    }
    cnt
}

fn ui_count_svg_nodes(ui: const kui_ui::Ui&) -> i64 {
    var cnt: i64 = 0;
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        if ui.nodes[idx].payload == kui_ui::NodePayloadKind.Svg {
            cnt += 1;
        }
        idx += 1;
    }
    cnt
}

fn ui_has_svg_containing(ui: const kui_ui::Ui&, needle: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let nd .= ui.nodes[idx];
        if nd.payload == kui_ui::NodePayloadKind.Svg && nd.data_len > 0 {
            let frag = ui.node_str(nd.data_offset, nd.data_len);
            if str_contains(frag, needle) { return true; }
        }
        idx += 1;
    }
    false
}

fn ui_canvas_verts_for(ui: const kui_ui::Ui&, target: u64) -> i64 {
    let ni = find_node_by_eid(ui, target);
    if ni < 0 { return 0; }
    let nd .= ui.nodes[ni];
    if nd.payload == kui_ui::NodePayloadKind.CustomTris { return nd.tri_count; }
    0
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

fn has_overlay_ancestor(ui: const kui_ui::Ui&, node_idx: i32) -> bool {
    var cur = node_idx;
    while cur >= 0 && cur < ui.nodes.len {
        if ui.nodes[cur].style.overlay_layer { return true; }
        cur = ui.nodes[cur].parent;
    }
    false
}

// 1. Direct port of Rust unit test: `memory_graph_toggles_forgets_and_adds_files_and_tools`
fn test_rust_unit_memory_graph_toggles_forgets_and_adds_files_and_tools() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);
    kui::set_ui_language(kui::UiLanguage.English);

    var mg = kui_memory_graph::new("test-memory-graph");
    assert(mg.memory_count() == 4);
    assert(mg.tool_count() == 5);

    mg.set_overlay(kui_memory_graph::overlay_add_menu());
    assert(kui_memory_graph::overlay_eq(mg.active_overlay(), kui_memory_graph::overlay_add_menu()));

    mg.add_sample_file();
    assert(mg.memory_count() == 5);
    assert(!kui_memory_graph::overlay_is_some(mg.active_overlay()));
    assert(mg.memories[0].id == "m-learned-1");
    assert(mg.memories[0].artifact.name == "tokens-freeze.pdf");

    assert(mg.connect_catalog_tool("slack"));
    assert(mg.tool_count() == 6);
    assert(!mg.connect_catalog_tool("slack"));

    let enabled_figma, found_figma = mg.toggle_node(kui_memory_graph::MemoryNodeKind.Tool, "figma");
    assert(found_figma && !enabled_figma);
    let _, found_missing = mg.toggle_node(kui_memory_graph::MemoryNodeKind.Tool, "does-not-exist");
    assert(!found_missing);

    assert(mg.forget_memory("m1"));
    assert(mg.memory_count() == 4);
    assert(!mg.forget_memory("m1"));

    // Verify typed events emitted in exact chronological order
    let evs = mg.drain_events();
    assert(evs.len == 5);
    let ok0 = match evs[0] {
        OverlayChanged oc => kui_memory_graph::overlay_eq(oc.overlay, kui_memory_graph::overlay_add_menu()),
        _ => false,
    };
    let ok1 = match evs[1] {
        FileAdded fa => fa.memory_id == "m-learned-1" && fa.file_name == "tokens-freeze.pdf",
        _ => false,
    };
    let ok2 = match evs[2] {
        ToolConnected tc => tc.id == "slack",
        _ => false,
    };
    let ok3 = match evs[3] {
        Toggled tg => tg.kind == kui_memory_graph::MemoryNodeKind.Tool && tg.id == "figma" && !tg.enabled,
        _ => false,
    };
    let ok4 = match evs[4] {
        MemoryForgotten mf => mf.id == "m1",
        _ => false,
    };
    assert(ok0 && ok1 && ok2 && ok3 && ok4);
    assert(mg.events().len == 0);

    // Superseding memory marks replaced node as outdated via `sync_outdated`
    let old = kui_memory_graph::new(
        "old",
        "Ships Nov 28",
        "Initial plan",
        kui_memory_graph::file("plan.md"),
    );
    let newer = kui_memory_graph::new(
        "new",
        "Ships Dec 4",
        "Updated plan",
        kui_memory_graph::file("plan.md"),
    )
    .with_replaces("old");
    var pair: kui_memory_graph::MemoryNode[..4] = [];
    pair.push(old);
    pair.push(newer);
    var sup = kui_memory_graph::new("sup-mg").with_memories(pair);
    assert(sup.memories.len == 2);
    assert(sup.memories[0].outdated);
    assert(!sup.memories[1].outdated);
}

// 2. CRITICAL BUG FIX: Connect Stripe FIRST, toggle Stripe accurately with 0-frame lag + scoped switch IDs
fn test_connect_stripe_first_toggle_zero_lag_and_scoped_switches() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 20.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var mg = kui_memory_graph::new("mg-stripe").with_live(false);
    let base = kui_memory_graph::root_eid("mg-stripe");

    // Frame 1: initial desktop render
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(mg.tool_count() == 5);
    assert(ui_has_text(ui, "5 tools"));

    // Click central Agent card -> opens AddMenu floating popover
    click_eid(ui, kui_memory_graph::agent_btn_eid(base));
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(kui_memory_graph::overlay_eq(mg.active_overlay(), kui_memory_graph::overlay_add_menu()));
    assert(ui_has_text(ui, "Connect a tool"));
    assert(ui_has_text(ui, "Stripe"));
    assert(ui_has_text(ui, "Read · Subscriptions"));

    // Connect Stripe FIRST (so Stripe lands at tools[5], BEFORE Slack/Drive!)
    click_eid(ui, kui_memory_graph::cat_row_eid(base, "stripe"));
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(mg.tool_count() == 6);
    assert(mg.tools[5].id == "stripe");
    assert(!mg.tools[5].disabled);
    assert(ui_has_text(ui, "6 tools"));
    assert(ui_has_text(ui, "Connected Stripe"));

    // Click Stripe card on the ring -> opens Tool("stripe") floating popover
    click_eid(ui, kui_memory_graph::tool_card_eid(base, "stripe"));
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(kui_memory_graph::overlay_eq(mg.active_overlay(), kui_memory_graph::overlay_tool("stripe")));
    let sw_eid = kui_memory_graph::tool_sw_eid(base, "stripe");
    let sw_before = find_node_by_eid(ui, sw_eid);
    assert(sw_before >= 0 && ui.nodes[sw_before].style.checked);

    // Toggle Stripe switch -> MUST update Stripe (NOT Slack!) with 0-frame lag on the EXACT click frame!
    click_eid(ui, sw_eid);
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(mg.tools[5].id == "stripe" && mg.tools[5].disabled);
    // Verify 0-frame lag: switch checked == false, card opacity == 0.38, and "Off" label appear IMMEDIATELY on this frame!
    let sw_after = find_node_by_eid(ui, sw_eid);
    assert(sw_after >= 0 && !ui.nodes[sw_after].style.checked);
    let stripe_card_idx = find_node_by_eid(ui, kui_memory_graph::tool_card_eid(base, "stripe"));
    assert(stripe_card_idx >= 0 && abs(ui.nodes[stripe_card_idx].style.opacity - 0.38) < 0.02);
    assert(ui_has_text(ui, "Off"));

    // Toggle Stripe back ON -> 0-frame lag back to enabled (opacity 1.0)
    click_eid(ui, sw_eid);
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(!mg.tools[5].disabled);
    let sw_on = find_node_by_eid(ui, sw_eid);
    assert(sw_on >= 0 && ui.nodes[sw_on].style.checked);
    let stripe_card_on = find_node_by_eid(ui, kui_memory_graph::tool_card_eid(base, "stripe"));
    assert(stripe_card_on >= 0 && abs(ui.nodes[stripe_card_on].style.opacity - 1.0) < 0.02);

    // Instance-scoped switch IDs: two independent graphs must NEVER collide
    let base_a = kui_memory_graph::root_eid("mg-inst-a");
    let base_b = kui_memory_graph::root_eid("mg-inst-b");
    assert(kui_memory_graph::mem_sw_eid(base_a, "m1") != kui_memory_graph::mem_sw_eid(base_b, "m1"));
    assert(kui_memory_graph::tool_sw_eid(base_a, "figma") != kui_memory_graph::tool_sw_eid(base_b, "figma"));
    assert(kui_memory_graph::mem_sw_eid(base_a, "m1") != kui_memory_graph::mem_sw_eid(base_a, "m2"));

    var mg_a = kui_memory_graph::new("mg-inst-a").with_live(false);
    var mg_b = kui_memory_graph::new("mg-inst-b").with_live(false);
    mg_a.set_overlay(kui_memory_graph::overlay_memory("m1"));
    mg_b.set_overlay(kui_memory_graph::overlay_memory("m1"));

    // Render both side-by-side in one Ui, click mg_a's switch -> only mg_a toggles!
    ui.begin_frame(1600.0, 760.0);
    let el_a = mg_a.render(ui);
    let el_b = mg_b.render(ui);
    let both = kui_ui::div(ui).w_full().flex_col().gap(16.0).child(el_a).child(el_b);
    kui_ui::finish_frame(ui, dl, both.idx);
    ui.clear_events();

    click_eid(ui, kui_memory_graph::mem_sw_eid(base_a, "m1"));
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(1600.0, 760.0);
    let el_a2 = mg_a.render(ui);
    let el_b2 = mg_b.render(ui);
    let both2 = kui_ui::div(ui).w_full().flex_col().gap(16.0).child(el_a2).child(el_b2);
    kui_ui::finish_frame(ui, dl, both2.idx);
    ui.clear_events();

    assert(mg_a.memories[0].disabled);
    assert(!mg_b.memories[0].disabled);
}

// 3. All 3 sample files (`tokens-freeze.pdf`, `q1-roadmap.xlsx`, `voice-guide.docx`) & `>6` pagination
fn test_all_three_sample_files_and_pagination_cycling() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 40.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var mg = kui_memory_graph::new("mg-pages").with_live(false);
    let base = kui_memory_graph::root_eid("mg-pages");

    // Add all 3 distinct sample files via the AddMenu dropzone UI
    var step_f: i64 = 0;
    while step_f < 3 {
        mg_frame(mg, ui, dl, 1280.0, 760.0);
        click_eid(ui, kui_memory_graph::agent_btn_eid(base));
        mg_frame(mg, ui, dl, 1280.0, 760.0);
        click_eid(ui, kui_memory_graph::add_drop_file_eid(base));
        mg_frame(mg, ui, dl, 1280.0, 760.0);
        step_f += 1;
    }

    assert(mg.memory_count() == 7);
    assert(mg.memories[0].artifact.name == "voice-guide.docx");
    assert(mg.memories[1].artifact.name == "q1-roadmap.xlsx");
    assert(mg.memories[2].artifact.name == "tokens-freeze.pdf");
    assert(ui_has_text(ui, "7 memories"));
    // Because memories.len == 7 (> 6), page 0 displays 5 cards + "+2 more · click to cycle" card!
    assert(ui_has_text(ui, "+2 more · click to cycle"));
    assert(ui_has_text(ui, "Copy tone stays crisp and direct"));
    assert(ui_has_text(ui, "Enterprise SSO launches in Q1"));
    assert(ui_has_text(ui, "Design system tokens freeze Nov 28"));
    assert(!ui_has_text(ui, "Q4 design budget €48k"));

    // Click "+2 more · click to cycle" -> advances mem_page and brings m3 & m4 onto the ring!
    click_eid(ui, kui_memory_graph::mem_more_eid(base));
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(mg.mem_page == 1);
    assert(ui_has_text(ui, "Redesign ships Dec 4"));
    assert(ui_has_text(ui, "Q4 design budget €48k"));
    assert(ui_has_text(ui, "+2 more · click to cycle"));
}

// 4. Live cycling skips disabled items, falls back to "Recalling N memories", & pauses while overlay open
fn test_live_cycling_skips_disabled_fallbacks_and_pauses_when_overlay_open() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui::theme_global_mut().reduced_motion = false;
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);
    defer { kui::theme_global_mut().reduced_motion = false; }

    var mg = kui_memory_graph::new("mg-cycle");
    let base = kui_memory_graph::root_eid("mg-cycle");

    // Step 0: default "Using Figma" (rendered via `pro_shimmer_text` per-glyph shimmer when !reduced_motion!)
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(mg.cycle_step == 0);
    assert(ui_has_aria(ui, "Using Figma"));
    // Verify `pro_shimmer_text` split the busy status line into multiple glyph text nodes inside the agent card!
    let ag_idx = find_node_by_eid(ui, kui_memory_graph::agent_btn_eid(base));
    assert(ag_idx >= 0 && ui_count_text_descendants(ui, ag_idx) >= 10);

    // Open an overlay and advance clock by 10 seconds -> live cycling MUST PAUSE!
    mg.set_overlay(kui_memory_graph::overlay_add_menu());
    kui_ui::advance_test_clock(10.0);
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(mg.cycle_step == 0);

    // Close overlay and advance -> resumes cycling to step 1 ("Using Linear")
    mg.set_overlay(kui_memory_graph::overlay_none());
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(mg.cycle_step == 1);
    assert(ui_has_aria(ui, "Using Linear"));

    // Disable Figma and return to step 0 -> MUST skip disabled Figma and pick next enabled tool ("GitHub")!
    let _, ok_dis = mg.toggle_node(kui_memory_graph::MemoryNodeKind.Tool, "figma");
    assert(ok_dis);
    mg.cycle_step = 0;
    mg.cycle_started = kui_ui::now_secs();
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(!ui_has_aria(ui, "Using Figma"));
    assert(ui_has_aria(ui, "Using GitHub"));

    // Disable ALL tools -> status line MUST fall back to "Recalling 1 memory" (step 0) / "Recalling 2 memories" (step 1)!
    let _, _ = mg.toggle_node(kui_memory_graph::MemoryNodeKind.Tool, "github");
    let _, _ = mg.toggle_node(kui_memory_graph::MemoryNodeKind.Tool, "linear");
    let _, _ = mg.toggle_node(kui_memory_graph::MemoryNodeKind.Tool, "notion");
    let _, _ = mg.toggle_node(kui_memory_graph::MemoryNodeKind.Tool, "vercel");
    mg.cycle_step = 0;
    mg.cycle_started = kui_ui::now_secs();
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(ui_has_aria(ui, "Recalling 1 memory"));

    mg.cycle_step = 1;
    mg.cycle_started = kui_ui::now_secs();
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(ui_has_aria(ui, "Recalling 2 memories"));

    // Disable ALL memories too -> falls back to idle agent subtitle ("Personal assistant", plain text, no shimmer)
    let _, _ = mg.toggle_node(kui_memory_graph::MemoryNodeKind.Memory, "m1");
    let _, _ = mg.toggle_node(kui_memory_graph::MemoryNodeKind.Memory, "m2");
    let _, _ = mg.toggle_node(kui_memory_graph::MemoryNodeKind.Memory, "m3");
    let _, _ = mg.toggle_node(kui_memory_graph::MemoryNodeKind.Memory, "m4");
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "Personal assistant"));

    // Controlled `with_using` & `with_recalling` also skip disabled items
    let u_ids: (const u8[:])[1] = ["github"];
    let r_ids: (const u8[:])[2] = ["m1", "m2"];
    var mg_ctrl = kui_memory_graph::new("mg-ctrl")
        .with_using(u_ids)
        .with_recalling(r_ids);
    assert(!mg_ctrl.live);
    let _, _ = mg_ctrl.toggle_node(kui_memory_graph::MemoryNodeKind.Tool, "github");
    mg_frame(mg_ctrl, ui, dl, 1280.0, 760.0);
    assert(ui_has_aria(ui, "Recalling 2 memories"));
    let _ = base;
}

// 5. Connected-path hover spotlight (`related`/`replaces`/`via` dimming to 0.30) + outer-left dashed arcs
fn test_spotlight_dimming_and_superseding_related_arcs() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 50.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var mg = kui_memory_graph::new("mg-spot").with_live(false);
    let base = kui_memory_graph::root_eid("mg-spot");

    // Frame 1: rest state -> all cards at 1.0, baseline wire vertex count
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    let verts_rest = ui_canvas_verts_for(ui, kui_memory_graph::wires_canvas_eid(base));
    assert(verts_rest > 100);
    let m1_rest = find_node_by_eid(ui, kui_memory_graph::mem_card_eid(base, "m1"));
    assert(m1_rest >= 0 && abs(ui.nodes[m1_rest].style.opacity - 1.0) < 0.01);

    // Hover m3 (related to m2 & m4, via "notion") -> m2/m3/m4 & notion stay 1.0, m1 & github dim to 0.30,
    // and outer-left dashed relationship arcs add vertices to the wire canvas!
    hover_eid(ui, kui_memory_graph::mem_card_eid(base, "m3"));
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    let verts_hov_m3 = ui_canvas_verts_for(ui, kui_memory_graph::wires_canvas_eid(base));
    assert(verts_hov_m3 > verts_rest);
    let m1_dim = find_node_by_eid(ui, kui_memory_graph::mem_card_eid(base, "m1"));
    let m2_lit = find_node_by_eid(ui, kui_memory_graph::mem_card_eid(base, "m2"));
    let m4_lit = find_node_by_eid(ui, kui_memory_graph::mem_card_eid(base, "m4"));
    let notion_lit = find_node_by_eid(ui, kui_memory_graph::tool_card_eid(base, "notion"));
    let github_dim = find_node_by_eid(ui, kui_memory_graph::tool_card_eid(base, "github"));
    assert(m1_dim >= 0 && abs(ui.nodes[m1_dim].style.opacity - 0.30) < 0.02);
    assert(m2_lit >= 0 && abs(ui.nodes[m2_lit].style.opacity - 1.0) < 0.02);
    assert(m4_lit >= 0 && abs(ui.nodes[m4_lit].style.opacity - 1.0) < 0.02);
    assert(notion_lit >= 0 && abs(ui.nodes[notion_lit].style.opacity - 1.0) < 0.02);
    assert(github_dim >= 0 && abs(ui.nodes[github_dim].style.opacity - 0.30) < 0.02);

    // Hover tool "notion" -> lights notion AND m3 (via "notion"), dims m1/m2/m4/github
    hover_eid(ui, kui_memory_graph::tool_card_eid(base, "notion"));
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    let m3_via_lit = find_node_by_eid(ui, kui_memory_graph::mem_card_eid(base, "m3"));
    let m2_via_dim = find_node_by_eid(ui, kui_memory_graph::mem_card_eid(base, "m2"));
    assert(m3_via_lit >= 0 && abs(ui.nodes[m3_via_lit].style.opacity - 1.0) < 0.02);
    assert(m2_via_dim >= 0 && abs(ui.nodes[m2_via_dim].style.opacity - 0.30) < 0.02);

    // Superseding memory: amber dashed arc + "Outdated" chip in Memory detail popover
    var sup_mems: kui_memory_graph::MemoryNode[..4] = [];
    sup_mems.push(kui_memory_graph::new("old-plan", "Ships Nov 28", "Initial spec", kui_memory_graph::file("plan.md")));
    sup_mems.push(
        kui_memory_graph::new("new-plan", "Ships Dec 4", "Revised spec", kui_memory_graph::file("plan.md"))
            .with_replaces("old-plan"),
    );
    var mg_sup = kui_memory_graph::new("mg-sup").with_memories(sup_mems).with_live(false);
    let sbase = kui_memory_graph::root_eid("mg-sup");
    move_away(ui);
    mg_frame(mg_sup, ui, dl, 1280.0, 760.0);
    let sup_verts_rest = ui_canvas_verts_for(ui, kui_memory_graph::wires_canvas_eid(sbase));

    click_eid(ui, kui_memory_graph::mem_card_eid(sbase, "old-plan"));
    mg_frame(mg_sup, ui, dl, 1280.0, 760.0);
    let sup_verts_open = ui_canvas_verts_for(ui, kui_memory_graph::wires_canvas_eid(sbase));
    assert(sup_verts_open > sup_verts_rest);
    assert(ui_has_text(ui, "Outdated"));
    assert(ui_has_text(ui, "Direct context"));
    assert(ui_has_text(ui, "plan.md"));
}

// 6. Gradient Floor 1.0s rising bottom linear_gradient wash & Reduced Motion suppression
fn test_gradient_floor_wash_and_reduced_motion() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::theme_global_mut().reduced_motion = false;
    kui_ui::set_test_clock(true, 10.0);
    defer kui_ui::set_test_clock(false);
    defer { kui::theme_global_mut().reduced_motion = false; }

    var mg = kui_memory_graph::new("mg-wash");
    let base = kui_memory_graph::root_eid("mg-wash");

    // Advance 0.25s (peak of 1.0s Gradient Floor wash on initial "linear" card!)
    kui_ui::advance_test_clock(0.25);
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    let w_lin = find_node_by_eid(ui, kui_memory_graph::tool_wash_eid(base, "linear"));
    assert(w_lin >= 0);
    assert(ui.nodes[w_lin].style.has_gradient);
    assert(ui.nodes[w_lin].style.bg.a > 0.20);
    assert(ui.needs_redraw);

    // After 1.05s, initial wash fades out completely
    kui_ui::advance_test_clock(0.85);
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_memory_graph::tool_wash_eid(base, "linear")) < 0);

    // Adding a sample file triggers a fresh 1.0s Gradient Floor wash on the new memory card!
    mg.add_sample_file();
    kui_ui::advance_test_clock(0.25);
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    let w_mem = find_node_by_eid(ui, kui_memory_graph::mem_wash_eid(base, "m-learned-1"));
    assert(w_mem >= 0 && ui.nodes[w_mem].style.has_gradient && ui.nodes[w_mem].style.bg.a > 0.20);

    // Connecting a catalog tool triggers a fresh 1.0s Gradient Floor wash on the newly connected tool!
    assert(mg.connect_catalog_tool("stripe"));
    kui_ui::advance_test_clock(0.25);
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    let w_stripe = find_node_by_eid(ui, kui_memory_graph::tool_wash_eid(base, "stripe"));
    assert(w_stripe >= 0 && ui.nodes[w_stripe].style.has_gradient && ui.nodes[w_stripe].style.bg.a > 0.20);

    // Live cycle step advance (3.4s) triggers a Gradient Floor wash on the newly cycled card!
    kui_ui::advance_test_clock(3.5);
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.25);
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    let w_cycled = find_node_by_eid(ui, kui_memory_graph::mem_wash_eid(base, "m-learned-1"));
    assert(w_cycled >= 0 && ui.nodes[w_cycled].style.has_gradient && ui.nodes[w_cycled].style.bg.a > 0.20);

    // Reduced motion (`ui.reduced_motion` and `kui::disabled_motion()`) suppresses wash & stops live RAF
    ui.reduced_motion = true;
    mg = mg.with_live(true);
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_memory_graph::mem_wash_eid(base, "m-learned-1")) < 0);

    ui.reduced_motion = false;
    kui::theme_global_mut().reduced_motion = true;
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_memory_graph::mem_wash_eid(base, "m-learned-1")) < 0);
    // Live cycling does NOT advance under disabled_motion
    let step_before = mg.cycle_step;
    kui_ui::advance_test_clock(10.0);
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(mg.cycle_step == step_before);
}

// 7. Real Vector SVG Artwork (Chat, Excel, Word, PDF, Email/Gmail, Markdown/Notion, Link/Globe, with_app)
fn test_real_vector_artifact_svgs() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 10.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var mems: kui_memory_graph::MemoryNode[..8] = [];
    mems.push(kui_memory_graph::new("a1", "Chat fact", "Thread", kui_memory_graph::chat("Chat · Feedback")));
    mems.push(kui_memory_graph::new("a2", "Sheet fact", "Finance", kui_memory_graph::file("budget.xlsx")));
    mems.push(kui_memory_graph::new("a3", "Word fact", "Doc", kui_memory_graph::file("kickoff.docx")));
    mems.push(kui_memory_graph::new("a4", "PDF fact", "Spec", kui_memory_graph::file("profile.pdf")));
    mems.push(kui_memory_graph::new("a5", "Email fact", "Inbox", kui_memory_graph::email("Q4 thread")));
    mems.push(kui_memory_graph::new("a6", "Link fact", "Wiki", kui_memory_graph::link("docs.lumen.design")));

    var mg = kui_memory_graph::new("mg-art").with_memories(mems).with_live(false);
    mg_frame(mg, ui, dl, 1280.0, 760.0);

    // Must contain real multi-path vector SVG artwork — NEVER downgraded 1-letter "X"/"W"/"P" boxes!
    assert(ui_count_svg_nodes(ui) >= 12);
    assert(ui_has_svg_containing(ui, "#00A1FF")); // CHAT_BUBBLE_SVG
    assert(ui_has_svg_containing(ui, "#185C37")); // EXCEL_SVG
    assert(ui_has_svg_containing(ui, "#41A5EE")); // WORD_SVG
    assert(ui_has_svg_containing(ui, "#B30B00")); // PDF_SVG
    assert(ui_has_svg_containing(ui, "#EA4335")); // Gmail Email artwork
    assert(ui_has_svg_containing(ui, "M21 15H3")); // Globe Link icon

    // Also verify `.md` Notion artwork and `.with_app("slack")` override
    var mems2: kui_memory_graph::MemoryNode[..4] = [];
    mems2.push(kui_memory_graph::new("b1", "Markdown note", "Wiki", kui_memory_graph::file("guide.md")));
    mems2.push(kui_memory_graph::new("b2", "Slack override", "Channel", kui_memory_graph::file("notes.txt").with_app("slack")));
    var mg2 = kui_memory_graph::new("mg-art2").with_memories(mems2).with_live(false);
    mg_frame(mg2, ui, dl, 1280.0, 760.0);
    assert(ui_has_svg_containing(ui, "Notion"));
    assert(ui_has_svg_containing(ui, "#E01E5A")); // Slack artwork override
}

// 8. Anchored 272px Floating `.overlay()` Popovers, Details, Click-Outside, Keyboard & Auto-Expiring Toast
fn test_floating_popovers_keyboard_and_timed_toast() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var mg = kui_memory_graph::new("mg-pop").with_live(false);
    let base = kui_memory_graph::root_eid("mg-pop");

    // Baseline stage/root geometry without popover
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    let root_h_closed = ui.bounds_of(base).size.height;
    let stage_h_closed = ui.bounds_of(kui_memory_graph::stage_eid(base)).size.height;
    assert(abs(stage_h_closed - 564.0) < 1.0);
    assert(root_h_closed > 570.0); // Zero 486px clipping!

    // Click m3 -> anchored 272px floating `.overlay()` popover with shadow_lg(), "Via notion", filename & ZERO layout jump
    click_eid(ui, kui_memory_graph::mem_card_eid(base, "m3"));
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(kui_memory_graph::overlay_eq(mg.active_overlay(), kui_memory_graph::overlay_memory("m3")));
    let pop_idx = find_node_by_eid(ui, kui_memory_graph::pop_card_eid(base));
    assert(pop_idx >= 0);
    assert(has_overlay_ancestor(ui, pop_idx));
    assert(ui.nodes[pop_idx].style.has_shadow);
    let pop_b = ui.bounds_of(kui_memory_graph::pop_card_eid(base));
    assert(abs(pop_b.size.width - 272.0) < 1.0);
    // Floating overlay causes ZERO root height increase (NOT an inline bottom drawer!)
    assert(abs(ui.bounds_of(base).size.height - root_h_closed) < 0.5);
    assert(ui_has_text(ui, "Via notion"));
    assert(ui_has_text(ui, "kickoff-notes.docx"));
    assert(ui_has_text(ui, "Use this memory"));
    assert(ui_has_text(ui, "Forget"));

    // Click m1 (currently recalled in cycle_step 0) -> shows "Recalled" chip & "Direct context" footer
    click_eid(ui, kui_memory_graph::mem_card_eid(base, "m1"));
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "Recalled"));
    assert(ui_has_text(ui, "Direct context"));

    // Toggle m1 switch OFF -> 0-frame lag: "Recalled" disappears, "Off" chip appears, card opacity -> 0.38!
    click_eid(ui, kui_memory_graph::mem_sw_eid(base, "m1"));
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(mg.memories[0].disabled);
    assert(!ui_has_text(ui, "Recalled"));
    assert(ui_has_text(ui, "Off"));
    let m1_off_idx = find_node_by_eid(ui, kui_memory_graph::mem_card_eid(base, "m1"));
    assert(m1_off_idx >= 0 && abs(ui.nodes[m1_off_idx].style.opacity - 0.38) < 0.02);

    // Toggle m1 back ON -> "Recalled" reappears immediately on same frame!
    click_eid(ui, kui_memory_graph::mem_sw_eid(base, "m1"));
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(!mg.memories[0].disabled);
    assert(ui_has_text(ui, "Recalled"));

    // Click-outside on empty stage area -> dismisses floating popover cleanly!
    click_at(ui, 1200.0, 24.0);
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(!kui_memory_graph::overlay_is_some(mg.active_overlay()));

    // Open Figma tool popover -> shows "In use" chip & anchored to the left of the Figma card
    click_eid(ui, kui_memory_graph::tool_card_eid(base, "figma"));
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(kui_memory_graph::overlay_eq(mg.active_overlay(), kui_memory_graph::overlay_tool("figma")));
    assert(ui_has_text(ui, "In use"));
    assert(ui_has_text(ui, "Allow tool access"));
    assert(ui_has_text(ui, "9 calls · In use"));
    let figma_b = ui.bounds_of(kui_memory_graph::tool_card_eid(base, "figma"));
    let pop_tool_b = ui.bounds_of(kui_memory_graph::pop_card_eid(base));
    assert(pop_tool_b.origin.x < figma_b.origin.x);

    // Keyboard `Escape` dismisses open popover and returns focus to root
    press_key(ui, "Escape");
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(!kui_memory_graph::overlay_is_some(mg.active_overlay()));
    assert(ui.focused_eid == base);

    // Keyboard `Down` / `Up` cycle focus across cards (`figma -> vercel -> figma -> vercel -> agent -> m1`);
    // `Return` & `Space` activate the focused card!
    press_key(ui, "Down");
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(ui.focused_eid == kui_memory_graph::tool_card_eid(base, "vercel"));

    press_key(ui, "Up");
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(ui.focused_eid == kui_memory_graph::tool_card_eid(base, "figma"));

    press_key(ui, "Down");
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    press_key(ui, "Down");
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(ui.focused_eid == kui_memory_graph::agent_btn_eid(base));

    press_key(ui, "Space");
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(kui_memory_graph::overlay_eq(mg.active_overlay(), kui_memory_graph::overlay_add_menu()));

    press_key(ui, "Escape");
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(!kui_memory_graph::overlay_is_some(mg.active_overlay()));

    press_key(ui, "Down");
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(ui.focused_eid == kui_memory_graph::mem_card_eid(base, "m1"));

    press_key(ui, "Return");
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(kui_memory_graph::overlay_eq(mg.active_overlay(), kui_memory_graph::overlay_memory("m1")));

    // Click "Forget" inside m1 popover -> removes m1, closes overlay, shows auto-expiring floating toast!
    click_eid(ui, kui_memory_graph::mem_forget_eid(base, "m1"));
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(mg.memory_count() == 3);
    assert(!kui_memory_graph::overlay_is_some(mg.active_overlay()));
    assert(mg.has_toast);
    assert(ui_has_text(ui, "Memory forgotten"));
    let toast_idx = find_node_by_eid(ui, kui_memory_graph::toast_eid(base));
    assert(toast_idx >= 0 && ui.nodes[toast_idx].style.overlay_layer);

    // Toast auto-expires cleanly after 2.65s
    move_away(ui);
    kui_ui::advance_test_clock(2.65);
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    assert(!mg.has_toast);
    assert(!ui_has_text(ui, "Memory forgotten"));
}

// 9. Responsive Desktop (`1280x760`) & Stacked Mobile (`390x760`), Loading, Empty + Restore, Dark & EN/ZH, Session-Isolated Demo
fn test_responsive_loading_empty_localization_and_session_demo() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 10.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    // --- Desktop dimensions (`1280x760`) ---
    var mg = kui_memory_graph::new("mg-resp").with_live(false);
    let base = kui_memory_graph::root_eid("mg-resp");
    mg_frame(mg, ui, dl, 1280.0, 760.0);
    mg_frame(mg, ui, dl, 1280.0, 760.0); // settled after width measure
    let ag_b = ui.bounds_of(kui_memory_graph::agent_btn_eid(base));
    let m1_b = ui.bounds_of(kui_memory_graph::mem_card_eid(base, "m1"));
    let gh_b = ui.bounds_of(kui_memory_graph::tool_card_eid(base, "github"));
    assert(abs(ag_b.size.width - 220.0) < 1.0 && abs(ag_b.size.height - 100.0) < 1.0);
    assert(m1_b.size.width >= 167.5 && m1_b.size.width <= 208.5 && abs(m1_b.size.height - 74.0) < 1.0);
    assert(gh_b.size.width >= 167.5 && gh_b.size.width <= 208.5 && abs(gh_b.size.height - 74.0) < 1.0);
    assert(m1_b.origin.x < ag_b.origin.x && ag_b.origin.x < gh_b.origin.x);
    assert_no_horizontal_overflow(ui, 1280.0);

    // --- Stacked Mobile (`390x760`) — zero horizontal overflow across resting & open-popover states! ---
    mg_frame(mg, ui, dl, 390.0, 760.0);
    assert(ui_has_text(ui, "Memories"));
    assert(ui_has_text(ui, "Connected tools"));
    assert_no_horizontal_overflow(ui, 390.0);

    click_eid(ui, kui_memory_graph::agent_btn_eid(base));
    mg_frame(mg, ui, dl, 390.0, 760.0);
    assert(ui_has_text(ui, "Add to Assistant"));
    assert_no_horizontal_overflow(ui, 390.0);

    // --- Loading skeleton state (desktop + mobile) ---
    var mg_load = kui_memory_graph::new("mg-load").with_loading(true);
    mg_frame(mg_load, ui, dl, 1280.0, 760.0);
    assert(!ui_has_text(ui, "What Assistant knows and can reach"));
    assert_no_horizontal_overflow(ui, 1280.0);
    mg_frame(mg_load, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);

    // --- Empty state + "Load sample graph" CTA ---
    var mg_empty = kui_memory_graph::new("mg-empty").with_empty(true);
    let ebase = kui_memory_graph::root_eid("mg-empty");
    mg_frame(mg_empty, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "No memories or tools yet"));
    assert(ui_has_text(ui, "Load sample graph"));
    assert_no_horizontal_overflow(ui, 1280.0);

    click_eid(ui, kui_memory_graph::restore_mg_eid(ebase));
    mg_frame(mg_empty, ui, dl, 1280.0, 760.0);
    assert(!mg_empty.empty);
    assert(mg_empty.memory_count() == 4);
    assert(mg_empty.tool_count() == 5);
    assert(ui_has_text(ui, "What Assistant knows and can reach"));

    // --- Dark Theme + Chinese Localization (via BOTH `ui.chinese` and `kui::UiLanguage.Chinese`) ---
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::sync_theme_to_ui(ui);
    ui.chinese = true;
    var mg_zh = kui_memory_graph::new("mg-zh").with_live(false);
    mg_zh.set_overlay(kui_memory_graph::overlay_add_menu());
    mg_frame(mg_zh, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "智能助手的记忆与可触达工具"));
    assert(ui_has_text(ui, "4 条记忆"));
    assert(ui_has_text(ui, "5 个工具"));
    assert(ui_has_text(ui, "为智能助手添加知识或工具"));
    assert(ui_has_text(ui, "连接外部工具"));
    assert(ui_has_text(ui, "读取与发送 · #design-ops"));

    ui.chinese = false;
    kui::set_ui_language(kui::UiLanguage.Chinese);
    mg_frame(mg_zh, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "智能助手的记忆与可触达工具"));
    assert(ui_has_text(ui, "偏好简短直接的回答"));
    kui::set_ui_language(kui::UiLanguage.English);
    kui::reset_theme();
    kui::sync_theme_to_ui(ui);

    // --- Session-isolated `demo(ui)` across preview slots 0 and 1 ---
    var ui_s0 = kui_ui::Ui { .. };
    var ui_s1 = kui_ui::Ui { .. };
    kui::init(ui_s0);
    kui::init(ui_s1);
    ui_s0.preview_slot = 0;
    ui_s1.preview_slot = 1;
    ui_s0.reduced_motion = true;
    ui_s1.reduced_motion = true;

    mg_demo_frame(ui_s0, dl, 1280.0, 760.0);
    mg_demo_frame(ui_s1, dl, 1280.0, 760.0);
    assert(ui_has_text(ui_s0, "4 memories"));
    assert(ui_has_text(ui_s1, "4 memories"));

    // Open AddMenu & add a sample file in slot 0 ONLY -> slot 1 stays cleanly isolated at 4 memories!
    let dbase0 = kui_memory_graph::root_eid("memory-graph");
    click_eid(ui_s0, kui_memory_graph::agent_btn_eid(dbase0));
    mg_demo_frame(ui_s0, dl, 1280.0, 760.0);
    click_eid(ui_s0, kui_memory_graph::add_drop_file_eid(dbase0));
    mg_demo_frame(ui_s0, dl, 1280.0, 760.0);
    mg_demo_frame(ui_s1, dl, 1280.0, 760.0);
    assert(ui_has_text(ui_s0, "5 memories"));
    assert(ui_has_text(ui_s1, "4 memories"));

    // --- Custom builders (`with_title`, `with_agent`, `with_tools`, `with_catalog`) & empty catalog state ---
    var custom_tools: kui_memory_graph::MemoryTool[..4] = [];
    custom_tools.push(kui_memory_graph::new("acme", "Acme Bot", "Admin", "prod").with_app("AcmeCustom").with_calls(42).with_last("Synced", "5m ago"));
    var custom_cat: kui_memory_graph::MemoryTool[..4] = [];
    custom_cat.push(kui_memory_graph::new("jira", "Jira", "Read", "ENG"));
    var mg_custom = kui_memory_graph::new("mg-custom")
        .with_title("Team Knowledge")
        .with_agent(kui_memory_graph::new("ops-bot", "Ops Agent", "On-call helper"))
        .with_tools(custom_tools)
        .with_catalog(custom_cat)
        .with_live(false);
    assert(mg_custom.tool_count() == 1);
    assert(mg_custom.connect_catalog_tool("jira"));
    assert(mg_custom.tool_count() == 2);
    mg_custom.set_overlay(kui_memory_graph::overlay_add_menu());
    mg_frame(mg_custom, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "Team Knowledge"));
    assert(ui_has_text(ui, "Ops Agent"));
    assert(ui_has_text(ui, "Acme Bot"));
    assert(ui_has_text(ui, "All catalog tools connected"));
}
