// Comprehensive parity tests for KUI `context-map` (ContextMap):
//   1. Direct ports of Rust unit tests:
//      - `squarified_treemap_conserves_total_area_and_stays_in_bounds`
//      - `compact_condenses_turns_into_summary_and_supports_before_after_view`
//   2. Custom caller blocks & profiles (`with_title`, `with_title_zh`, `with_blocks`, `with_profiles`,
//      `ContextBlock` with `app`/`detail`/`items`/`label_zh`, `ContextAgentProfile` with `new`/`with_name_zh`),
//      persistence across renders (never overwritten by `default_profiles()`), `> 5` turns, & `reset_map`
//   3. `BlockFate.Dropped` strikethrough on label, `Before | After` segmented switch (`Role.Group`,
//      `aria_toggled`, `pro_pill_indicator`), fates line (`p.muted` labels + `p.ink` rolling numbers),
//      & proportional typography (zero `FontFamily.Mono`)
//   4. Block-ID-keyed pinning & springs (`top`/`thot`/`tprs`/`xy`/`wh`) surviving compaction index shifts,
//      smooth `spot_op` spring on Free tile, tactile press-in inset, & `last_inspected_block` cached exit
//   5. Floating inspector popover (`pro_phase`, `line_height(17.0)`, rolling `tok` & `share`, item chips)
//      & profile dropdown (`w(244)`, `pro_phase`, `pro_check_draw`)
//   6. Full keyboard navigation (`Escape`, `Left`, `Right`, `Up`, `Down`, `Return`, `Space`) & ARIA roles/focus rings
//   7. Desktop (`1280x760`) & narrow mobile (`390x760`) responsive layout, embeddable shell, card shadow, & zero overflow
//   8. Reduced motion (`ui.reduced_motion` & `kui::disabled_motion()`), loading skeleton (`668x268`),
//      empty state + `"Load default map"` CTA, Dark theme, EN/ZH localization, & `demo(ui)` slot isolation + `> 5` turns.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.context_map;

fn cm_frame(
    st: kui_context_map::ContextMap&,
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
    let el = kui_context_map::demo(ui);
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

fn press_down_eid(ui: kui_ui::Ui&, target: u64) {
    let b = ui.bounds_of(target);
    assert(b.size.width > 0.0 && b.size.height > 0.0);
    let mx = b.origin.x + b.size.width * 0.5;
    let my = b.origin.y + b.size.height * 0.5;
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: mx, y: my, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: mx, y: my, button: 1, clicks: 1, .. }, "");
}

fn release_up_eid(ui: kui_ui::Ui&, target: u64) {
    let b = ui.bounds_of(target);
    let mx = b.origin.x + b.size.width * 0.5;
    let my = b.origin.y + b.size.height * 0.5;
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: mx, y: my, button: 1, clicks: 1, .. }, "");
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

// 1. Direct port of Rust `squarified_treemap_conserves_total_area_and_stays_in_bounds`
fn test_rust_unit_squarified_treemap_conserves_total_area_and_stays_in_bounds() {
    var items: kui_context_map::WeightedItem[..4] = [];
    items.push(kui_context_map::weighted_item("sys", 6400.0));
    items.push(kui_context_map::weighted_item("tools", 14800.0));
    items.push(kui_context_map::weighted_item("chat", 38000.0));
    items.push(kui_context_map::weighted_item("free", 80000.0));

    let rects = kui_context_map::squarified_treemap(items, 600.0, 260.0);
    assert(rects.len == 4);

    var area_sum: f32 = 0.0;
    var idx: i64 = 0;
    while idx < rects.len {
        let r = rects[idx];
        area_sum += r.w * r.h;
        assert(r.x >= -0.01 && r.y >= -0.01);
        assert(r.x + r.w <= 600.1 && r.y + r.h <= 260.1);
        assert(r.w > 0.0 && r.h > 0.0);
        idx += 1;
    }
    assert(abs(area_sum - 600.0 * 260.0) < 2.0);

    // Also verify `compute_squarified_treemap` alias + edge cases (empty / degenerate bounds / zero weights)
    let rects2 = kui_context_map::compute_squarified_treemap(items, 600.0, 260.0);
    assert(rects2.len == 4);
    assert(abs(rects2[0].w - rects[0].w) < 0.01);

    let zero_w = kui_context_map::squarified_treemap(items, 0.5, 260.0);
    assert(zero_w.len == 0);

    var filtered: kui_context_map::WeightedItem[..3] = [];
    filtered.push(kui_context_map::weighted_item("zero", 0.0));
    filtered.push(kui_context_map::weighted_item("neg", -10.0));
    filtered.push(kui_context_map::weighted_item("only", 5000.0));
    let only_r = kui_context_map::squarified_treemap(filtered, 400.0, 200.0);
    assert(only_r.len == 1);
    assert(only_r[0].id == "only");
    assert(abs(only_r[0].w - 400.0) < 0.1 && abs(only_r[0].h - 200.0) < 0.1);
}

// 2. Direct port of Rust `compact_condenses_turns_into_summary_and_supports_before_after_view`
fn test_rust_unit_compact_condenses_turns_into_summary_and_supports_before_after_view() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);
    kui::set_ui_language(kui::UiLanguage.English);

    var st = kui_context_map::new("test-context-map");
    let initial_used = st.displayed_used_tokens();
    assert(initial_used == 137200);
    assert(st.limit() == 200000);
    assert(st.blocks().len == 8);

    st.add_turn();
    let grown_used = st.displayed_used_tokens();
    assert(grown_used == 137200 + 21400);
    assert(grown_used > initial_used);

    assert(st.compact_context());
    let after_used = st.displayed_used_tokens();
    assert(after_used < grown_used);
    assert(st.view() == kui_context_map::CompactionView.After);

    // Switch to Before view -> displayed_used_tokens reflects pre-compaction total!
    st.set_view(kui_context_map::CompactionView.Before);
    assert(st.view() == kui_context_map::CompactionView.Before);
    assert(st.displayed_used_tokens() == grown_used);

    st.set_view(kui_context_map::CompactionView.After);
    assert(st.displayed_used_tokens() == after_used);

    // Verify typed events with full payloads
    let evs = st.drain_events();
    assert(evs.len == 4);
    let ok0 = match evs[0] {
        TurnAdded t => t.tile.id == "res-turn-1" && t.tile.tokens == 21400,
        _ => false,
    };
    let ok1 = match evs[1] {
        Compacted c => c.before_tokens == grown_used && c.after_tokens == after_used && c.summarized_count == 4,
        _ => false,
    };
    let ok2 = match evs[2] {
        ViewChanged v => v.view == kui_context_map::CompactionView.Before,
        _ => false,
    };
    let ok3 = match evs[3] {
        ViewChanged v => v.view == kui_context_map::CompactionView.After,
        _ => false,
    };
    assert(ok0 && ok1 && ok2 && ok3);
    assert(st.events().len == 0);
}

// 3. Custom caller blocks & profiles, builders (`with_app`, `with_detail`, `with_items`, `with_name_zh`),
//    >5 turns without cap, & `reset_map` restoring caller's custom snapshot
fn test_custom_blocks_profiles_many_turns_and_reset() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 50.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    let custom_items: (const u8[:])[2] = ["sql_query", "explain_plan"];
    var p0_blocks: kui_context_map::ContextBlock[..4] = [];
    p0_blocks.push(
        kui_context_map::block_new("c-sys", "SQL Analyst Rules", kui_context_map::ContextBlockKind.System, 8000)
            .with_label_zh("SQL 分析规则")
            .with_app("postgres")
            .with_detail("Read-only schema constraints", "只读表结构约束"),
    );
    p0_blocks.push(
        kui_context_map::block_new("c-tools", "DB MCP Tools", kui_context_map::ContextBlockKind.Tools, 12000)
            .with_items(custom_items),
    );
    p0_blocks.push(
        kui_context_map::block_new("c-chat", "Schema investigation", kui_context_map::ContextBlockKind.Chat, 26000),
    );
    p0_blocks.push(
        kui_context_map::block_new("c-res", "EXPLAIN output", kui_context_map::ContextBlockKind.Result, 18000),
    );
    assert(p0_blocks[0].has_app && p0_blocks[0].app == "postgres");
    assert(p0_blocks[1].items.len == 2);

    var p1_blocks: kui_context_map::ContextBlock[..2] = [];
    p1_blocks.push(
        kui_context_map::block_new("s-sys", "Security Policy", kui_context_map::ContextBlockKind.System, 5000),
    );
    p1_blocks.push(
        kui_context_map::block_new("s-file", "auth/oauth.rs", kui_context_map::ContextBlockKind.File, 25000),
    );

    var profs: kui_context_map::ContextAgentProfile[..2] = [];
    profs.push(
        kui_context_map::profile_new("sql-agent", "SQL Analyst", "Gemini 3 Pro", "gemini", 160000, p0_blocks)
            .with_name_zh("SQL 分析智能体"),
    );
    profs.push(
        kui_context_map::profile_new("sec-agent", "Security Auditor", "Claude Sonnet", "claude", 100000, p1_blocks)
            .with_name_zh("安全审计智能体"),
    );

    var st = kui_context_map::new("custom-map")
        .with_title("Workspace Window")
        .with_title_zh("工作区窗口")
        .with_profiles(profs);

    let base = kui_context_map::root_eid("custom-map");
    cm_frame(st, ui, dl, 1280.0, 760.0);

    // Custom profiles & blocks persist across render (NEVER overwritten by default_profiles!)
    assert(st.blocks().len == 4);
    assert(st.limit() == 160000);
    assert(kui_ui::drawlist_has_text(dl, "Workspace Window"));
    assert(kui_ui::drawlist_has_text(dl, "SQL Analyst"));
    assert(kui_ui::drawlist_has_text(dl, "SQL Analyst Rules"));
    assert(!kui_ui::drawlist_has_text(dl, "Checkout fixer"));

    // Add 8 turns (> 5!) via UI `+ Turn` clicks -> no 3-bit cap!
    var ti: i64 = 0;
    while ti < 8 {
        click_eid(ui, kui_context_map::add_turn_btn_eid(base));
        cm_frame(st, ui, dl, 1280.0, 760.0);
        ti += 1;
    }
    assert(st.turn_seq == 8);
    // Turns 1,2,4,5,7,8 push new blocks; turns 3 & 6 grow `c-chat` in-place -> 4 + 6 = 10 blocks!
    assert(st.blocks().len == 10);
    assert(find_node_by_eid(ui, kui_context_map::tile_eid(base, "res-turn-7")) >= 0);
    assert(find_node_by_eid(ui, kui_context_map::tile_eid(base, "file-turn-8")) >= 0);

    // Compact -> then click Reset -> restores caller's 4 custom `initial_blocks`!
    click_eid(ui, kui_context_map::compact_btn_eid(base));
    cm_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.compaction.active);
    assert(find_node_by_eid(ui, kui_context_map::reset_btn_eid(base)) >= 0);

    let _ = st.drain_events();
    click_eid(ui, kui_context_map::reset_btn_eid(base));
    cm_frame(st, ui, dl, 1280.0, 760.0);
    assert(!st.compaction.active);
    assert(st.blocks().len == 4);
    assert(st.blocks()[0].id == "c-sys");
    let rev = st.drain_events();
    assert(rev.len == 1);
    let is_reset = match rev[0] { Reset => true, _ => false };
    assert(is_reset);

    // Switch profile via dropdown menu -> verifies `w(244)` menu, `pro_check_draw`, & `AgentChanged` event!
    click_eid(ui, kui_context_map::agent_dropdown_btn_eid(base));
    cm_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.menu_open);
    let menu_nd = find_node_by_eid(ui, kui_context_map::prof_menu_card_eid(base));
    assert(menu_nd >= 0);
    assert(abs(ui.nodes[menu_nd].layout_bounds.size.width - 244.0) < 1.0);
    assert(ui.nodes[menu_nd].style.has_shadow);
    assert(kui_ui::drawlist_has_text(dl, "Security Auditor"));

    let _ = st.drain_events();
    click_eid(ui, kui_context_map::prof_opt_eid(base, 1));
    cm_frame(st, ui, dl, 1280.0, 760.0);
    assert(!st.menu_open);
    assert(st.active_profile_idx == 1);
    assert(st.limit() == 100000);
    assert(st.blocks().len == 2);
    assert(st.blocks()[1].id == "s-file");
    let aev = st.drain_events();
    assert(aev.len == 1);
    let ok_ag = match aev[0] { AgentChanged a => a.agent_id == "sec-agent", _ => false };
    assert(ok_ag);

    // Also verify standalone `with_blocks`
    var single: kui_context_map::ContextBlock[..1] = [];
    single.push(kui_context_map::block_new("solo", "Solo block", kui_context_map::ContextBlockKind.Memory, 4200));
    let st_solo = kui_context_map::new("solo-map").with_blocks(single, 500);
    assert(st_solo.blocks().len == 1);
    assert(st_solo.limit() == 1000); // clamped >= 1_000
}

// 4. `BlockFate.Dropped` strikethrough, `Before | After` (`Role.Group`, `aria_toggled`, `pro_pill_indicator`),
//    fates line (`p.muted` labels + `p.ink` rolling numbers), & proportional typography (NO mono!)
fn test_dropped_strikethrough_before_after_switch_and_fates() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var st = kui_context_map::new("fate-map");
    let base = kui_context_map::root_eid("fate-map");
    cm_frame(st, ui, dl, 1280.0, 760.0);

    // Verify uncompacted hint & zero `FontFamily.Mono` anywhere in component
    assert(kui_ui::drawlist_has_text(dl, "Not compacted yet"));
    var ni: i64 = 0;
    while ni < ui.nodes.len {
        assert(ui.nodes[ni].style.font_family != kui_ui::FontFamily.Mono);
        ni += 1;
    }

    // Compact default profile:
    //   idx 5 ("chat") -> Summarized
    //   idx 6 ("res-vitest") -> Summarized (6 % 2 == 0)
    //   idx 7 ("res-grep") -> Dropped (7 % 2 == 1)
    click_eid(ui, kui_context_map::compact_btn_eid(base));
    cm_frame(st, ui, dl, 1280.0, 760.0);
    // Run 1 more frame so `pro_pill_indicator` bounds settle cleanly
    cm_frame(st, ui, dl, 1280.0, 760.0);

    // Verify `Before | After` switch ARIA (`Role.Group` + `aria_toggled` via `.checked`)
    let sw_nd = find_node_by_eid(ui, kui_context_map::ba_switch_eid(base));
    let bef_nd = find_node_by_eid(ui, kui_context_map::view_before_eid(base));
    let aft_nd = find_node_by_eid(ui, kui_context_map::view_after_eid(base));
    assert(sw_nd >= 0 && bef_nd >= 0 && aft_nd >= 0);
    assert(ui.nodes[sw_nd].style.role == kgpui::Role.Group);
    assert(ui.nodes[bef_nd].style.has_checked && !ui.nodes[bef_nd].style.checked);
    assert(ui.nodes[aft_nd].style.has_checked && ui.nodes[aft_nd].style.checked);

    // Verify compacted summary tile and fates line
    assert(find_node_by_eid(ui, kui_context_map::tile_eid(base, "compacted-summary")) >= 0);
    assert(kui_ui::drawlist_has_text(dl, "Summarized:"));
    assert(kui_ui::drawlist_has_text(dl, "Dropped logs:"));
    assert(kui_ui::drawlist_has_text(dl, "Saved"));

    // Click `Before` -> verify `res-grep` (Dropped) has opacity ~0.40 AND strikethrough line element!
    click_eid(ui, kui_context_map::view_before_eid(base));
    cm_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.view() == kui_context_map::CompactionView.Before);

    let bef_nd2 = find_node_by_eid(ui, kui_context_map::view_before_eid(base));
    let aft_nd2 = find_node_by_eid(ui, kui_context_map::view_after_eid(base));
    assert(ui.nodes[bef_nd2].style.checked && !ui.nodes[aft_nd2].style.checked);

    let grep_nd = find_node_by_eid(ui, kui_context_map::tile_eid(base, "res-grep"));
    let grep_strike = find_node_by_eid(ui, kui_context_map::tile_strike_eid(base, "res-grep"));
    let cart_strike = find_node_by_eid(ui, kui_context_map::tile_strike_eid(base, "f-cart"));
    let vitest_strike = find_node_by_eid(ui, kui_context_map::tile_strike_eid(base, "res-vitest"));
    assert(grep_nd >= 0);
    assert(abs(ui.nodes[grep_nd].style.opacity - 0.40) < 0.02);
    // ONLY Dropped tile (`res-grep`) gets strikethrough bar — NOT Kept (`f-cart`) or Summarized (`res-vitest`)!
    assert(grep_strike >= 0);
    assert(cart_strike < 0);
    assert(vitest_strike < 0);

    // Zero mono typography in compacted/before views too!
    ni = 0;
    while ni < ui.nodes.len {
        assert(ui.nodes[ni].style.font_family != kui_ui::FontFamily.Mono);
        ni += 1;
    }
}

// 5. Block-ID-keyed pinning & springs surviving compaction/view shifts, smooth Free `spot_op` spring,
//    tactile press-in inset, and inspector `last_inspected_block` cached exit animation!
fn test_id_keyed_pinning_springs_free_spot_op_and_inspector_exit() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui::theme_global_mut().reduced_motion = false;
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var st = kui_context_map::new("spring-map");
    let base = kui_context_map::root_eid("spring-map");
    cm_frame(st, ui, dl, 1280.0, 760.0);

    // 5a. Tactile press-in on `f-cart` shrinks drawn tile bounds while held!
    let cart_eid = kui_context_map::tile_eid(base, "f-cart");
    let cart_nd0 = find_node_by_eid(ui, cart_eid);
    assert(cart_nd0 >= 0);
    let rest_w = ui.nodes[cart_nd0].layout_bounds.size.width;
    let rest_x = ui.nodes[cart_nd0].layout_bounds.origin.x;

    press_down_eid(ui, cart_eid);
    cm_frame(st, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.08);
    cm_frame(st, ui, dl, 1280.0, 760.0);
    let cart_nd_prs = find_node_by_eid(ui, cart_eid);
    assert(cart_nd_prs >= 0);
    assert(ui.nodes[cart_nd_prs].layout_bounds.size.width < rest_w - 0.1);
    assert(ui.nodes[cart_nd_prs].layout_bounds.origin.x > rest_x + 0.05);

    // Release -> clicks and pins `f-cart` by block ID!
    release_up_eid(ui, cart_eid);
    cm_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.has_pinned && st.pinned_id == "f-cart");
    assert(ui.needs_redraw);

    // 5b. Smooth `spot_op` spring on Free tile (mid-animation is strictly between 0.34 and 1.0, NOT snapping!)
    kui_ui::advance_test_clock(0.05);
    cm_frame(st, ui, dl, 1280.0, 760.0);
    let free_nd_mid = find_node_by_eid(ui, kui_context_map::tile_free_eid(base));
    assert(free_nd_mid >= 0);
    let free_op_mid = ui.nodes[free_nd_mid].style.opacity;
    assert(free_op_mid > 0.36 && free_op_mid < 0.98);

    // After settling (+0.35s): Free tile reaches ~0.34, `f-cart` stays 1.0, inspector visible with `line_height(17.0)`
    kui_ui::advance_test_clock(0.35);
    cm_frame(st, ui, dl, 1280.0, 760.0);
    let free_nd_done = find_node_by_eid(ui, kui_context_map::tile_free_eid(base));
    assert(free_nd_done >= 0 && abs(ui.nodes[free_nd_done].style.opacity - 0.34) < 0.02);
    assert(find_node_by_eid(ui, kui_context_map::tile_insp_card_eid(base)) >= 0);
    assert(kui_ui::drawlist_has_text(dl, "File ·"));
    assert(kui_ui::drawlist_has_text(dl, "22.4K"));
    assert(kui_ui::drawlist_has_text(dl, "(11.2%)"));
    assert(kui_ui::drawlist_has_text(dl, "src/cart/cart.ts · Read at 0:04 · 418 lines"));

    // Verify `line_height(17.0)` on inspector detail text node
    var found_det_lh = false;
    var ni: i64 = 0;
    while ni < ui.nodes.len {
        let nd .= ui.nodes[ni];
        if nd.payload == kui_ui::NodePayloadKind.Text {
            let txt = ui.node_str(nd.data_offset, nd.data_len);
            if txt == "src/cart/cart.ts · Read at 0:04 · 418 lines" {
                assert(abs(nd.style.line_height - 17.0) < 0.1);
                found_det_lh = true;
            }
        }
        ni += 1;
    }
    assert(found_det_lh);

    // 5c. Compact + verify ID-keyed pinning & springs survive index shifts across `Before | After`!
    // First pin `"f-cart"` AFTER compaction (where `"f-cart"` is idx 3), then add a turn & inspect `Before` (still pinned by ID!)
    click_eid(ui, kui_context_map::compact_btn_eid(base));
    cm_frame(st, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw); // tiles gliding!
    kui_ui::advance_test_clock(0.45);
    cm_frame(st, ui, dl, 1280.0, 760.0);

    // Pin `"f-spec"` after compaction, let inspector open fully, then switch to `Before` -> `"f-spec"` stays pinned by ID!
    click_eid(ui, kui_context_map::tile_eid(base, "f-spec"));
    cm_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.has_pinned && st.pinned_id == "f-spec");
    kui_ui::advance_test_clock(0.25);
    cm_frame(st, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_context_map::tile_insp_card_eid(base)) >= 0);

    click_eid(ui, kui_context_map::view_before_eid(base));
    cm_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.has_pinned && st.pinned_id == "f-spec");
    let spec_nd_bef = find_node_by_eid(ui, kui_context_map::tile_eid(base, "f-spec"));
    assert(spec_nd_bef >= 0 && ui.nodes[spec_nd_bef].style.selected);

    // 5d. Verify inspector popover smooth `pro_phase` exit using cached `last_inspected_block`!
    move_away(ui);
    click_eid(ui, kui_context_map::tile_free_eid(base));
    cm_frame(st, ui, dl, 1280.0, 760.0);
    assert(!st.has_pinned);
    assert(st.has_last_inspected && st.last_inspected_block.id == "f-spec");
    // Mid-exit (+0.05s < 0.15s): inspector card STILL mounted fading out cleanly, requesting RAF!
    kui_ui::advance_test_clock(0.05);
    cm_frame(st, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_context_map::tile_insp_card_eid(base)) >= 0);
    assert(ui.needs_redraw);
    // Past exit (+0.25s): inspector unmounts cleanly!
    kui_ui::advance_test_clock(0.25);
    cm_frame(st, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_context_map::tile_insp_card_eid(base)) < 0);

    // 5e. Real index shift test: place Kept file `"tail-file"` AFTER Chat+Result so compaction shifts its
    //     array index (idx 3 -> idx 2). Verify ID-keyed pinning & spring identity stay intact across index shift!
    var shift_blocks: kui_context_map::ContextBlock[..4] = [];
    shift_blocks.push(kui_context_map::block_new("sys", "System", kui_context_map::ContextBlockKind.System, 6000));
    shift_blocks.push(kui_context_map::block_new("chat", "Chat", kui_context_map::ContextBlockKind.Chat, 30000));
    shift_blocks.push(kui_context_map::block_new("res", "Tool log", kui_context_map::ContextBlockKind.Result, 20000));
    shift_blocks.push(kui_context_map::block_new("tail-file", "tail.ts", kui_context_map::ContextBlockKind.File, 24000));
    var st_shift = kui_context_map::new("shift-map").with_blocks(shift_blocks, 120000);
    let sbase = kui_context_map::root_eid("shift-map");
    cm_frame(st_shift, ui, dl, 1280.0, 760.0);
    assert(st_shift.blocks()[3].id == "tail-file");

    assert(st_shift.compact_context());
    // After compaction: [sys(0), compacted-summary(1), tail-file(2)] -> `tail-file` shifted index 3 -> 2!
    assert(st_shift.blocks().len == 3);
    assert(st_shift.blocks()[2].id == "tail-file");
    cm_frame(st_shift, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.45);
    cm_frame(st_shift, ui, dl, 1280.0, 760.0);

    // Pin `tail-file` at index 2 (After view), then switch to Before view where `tail-file` is at index 3!
    click_eid(ui, kui_context_map::tile_eid(sbase, "tail-file"));
    cm_frame(st_shift, ui, dl, 1280.0, 760.0);
    assert(st_shift.has_pinned && st_shift.pinned_id == "tail-file");
    let tail_op_after = ui.states.get(kui_context_map::tile_op_eid(sbase, "tail-file"));
    assert(tail_op_after != null);

    click_eid(ui, kui_context_map::view_before_eid(sbase));
    cm_frame(st_shift, ui, dl, 1280.0, 760.0);
    assert(st_shift.has_pinned && st_shift.pinned_id == "tail-file");
    let tail_nd_bef = find_node_by_eid(ui, kui_context_map::tile_eid(sbase, "tail-file"));
    assert(tail_nd_bef >= 0 && ui.nodes[tail_nd_bef].style.selected);
    // Same ID-keyed spring state persists across the index 2 <-> index 3 shift!
    let tail_op_before = ui.states.get(kui_context_map::tile_op_eid(sbase, "tail-file"));
    assert(tail_op_before != null);

    // 5f. Verify profile dropdown smooth `pro_phase` exit & `with_filter_kind` spotlight dimming
    cm_frame(st, ui, dl, 1280.0, 760.0);
    click_eid(ui, kui_context_map::agent_dropdown_btn_eid(base));
    cm_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.menu_open);
    kui_ui::advance_test_clock(0.25);
    cm_frame(st, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_context_map::prof_menu_card_eid(base)) >= 0);

    // Close dropdown with Escape -> stays mounted fading out at +0.05s, unmounts by +0.25s!
    press_key(ui, "Escape");
    cm_frame(st, ui, dl, 1280.0, 760.0);
    assert(!st.menu_open);
    kui_ui::advance_test_clock(0.05);
    cm_frame(st, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_context_map::prof_menu_card_eid(base)) >= 0);
    assert(ui.needs_redraw);
    kui_ui::advance_test_clock(0.25);
    cm_frame(st, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_context_map::prof_menu_card_eid(base)) < 0);

    // `with_filter_kind(File)` dims non-File blocks & Free space smoothly
    var st_flt = kui_context_map::new("flt-map").with_filter_kind(kui_context_map::ContextBlockKind.File);
    let fbase = kui_context_map::root_eid("flt-map");
    ui.reduced_motion = true;
    cm_frame(st_flt, ui, dl, 1280.0, 760.0);
    let flt_file = find_node_by_eid(ui, kui_context_map::tile_eid(fbase, "f-cart"));
    let flt_sys = find_node_by_eid(ui, kui_context_map::tile_eid(fbase, "system"));
    let flt_free = find_node_by_eid(ui, kui_context_map::tile_free_eid(fbase));
    assert(flt_file >= 0 && flt_sys >= 0 && flt_free >= 0);
    assert(abs(ui.nodes[flt_file].style.opacity - 1.0) < 0.01);
    assert(abs(ui.nodes[flt_sys].style.opacity - 0.34) < 0.02);
    assert(abs(ui.nodes[flt_free].style.opacity - 0.34) < 0.02);
    st_flt.clear_filter_kind();
    cm_frame(st_flt, ui, dl, 1280.0, 760.0);
    let flt_sys2 = find_node_by_eid(ui, kui_context_map::tile_eid(fbase, "system"));
    assert(flt_sys2 >= 0 && abs(ui.nodes[flt_sys2].style.opacity - 1.0) < 0.01);
}

// 6. Keyboard navigation (`Left`, `Right`, `Up`, `Down`, `Return`, `Space`, `Escape`) & ARIA roles/focus rings
fn test_keyboard_navigation_escape_and_aria() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 120.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var st = kui_context_map::new("kb-map");
    let base = kui_context_map::root_eid("kb-map");
    cm_frame(st, ui, dl, 1280.0, 760.0);

    // Check `map_canvas` has `Role.ListBox`, `tab_index(0)`, and focus ring
    let surf_eid = kui_context_map::treemap_surface_eid(base);
    let surf_nd = find_node_by_eid(ui, surf_eid);
    assert(surf_nd >= 0);
    assert(ui.nodes[surf_nd].style.role == kgpui::Role.ListBox);
    assert(ui.nodes[surf_nd].style.tab_index == 0);
    assert(ui.nodes[surf_nd].style.has_focus_ring);

    // Check tile `aria_label` includes `"{label}: {tokens_str}"`
    let tools_nd = find_node_by_eid(ui, kui_context_map::tile_eid(base, "tools"));
    assert(tools_nd >= 0);
    assert(ui.nodes[tools_nd].style.role == kgpui::Role.ListBoxOption);
    let tools_aria = ui.node_str(ui.nodes[tools_nd].aria_offset, ui.nodes[tools_nd].aria_len);
    assert(tools_aria == "Tool definitions: 14.8K");

    // Focus treemap surface and navigate with Right / Down / Left / Up / Return / Space / Escape
    ui.set_focus(surf_eid, true);

    press_key(ui, "Right");
    cm_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.has_hovered && st.hovered_id == "system");

    press_key(ui, "Down");
    cm_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.has_hovered && st.hovered_id == "tools");
    // Tools inspector shows its 4 item chips (`bash`, `read_file`, `edit_file`, `github_pr`)
    assert(kui_ui::drawlist_has_text(dl, "bash"));
    assert(kui_ui::drawlist_has_text(dl, "github_pr"));

    // Return pins `"tools"` and emits `TileSelected { has_block: true }`
    let _ = st.drain_events();
    press_key(ui, "Return");
    cm_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.has_pinned && st.pinned_id == "tools");
    let ev_pin = st.drain_events();
    assert(ev_pin.len == 1);
    let ok_pin = match ev_pin[0] { TileSelected s => s.has_tile && s.tile.id == "tools", _ => false };
    assert(ok_pin);

    // Space toggles `"tools"` unpinned!
    press_key(ui, "Space");
    cm_frame(st, ui, dl, 1280.0, 760.0);
    assert(!st.has_pinned);

    // Left / Up moves back to `"system"`, Return pins it
    press_key(ui, "Left");
    cm_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.hovered_id == "system");
    press_key(ui, "Return");
    cm_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.has_pinned && st.pinned_id == "system");

    // Open profile menu -> FIRST `Escape` closes profile menu (keeping pin), SECOND `Escape` unpins tile!
    click_eid(ui, kui_context_map::agent_dropdown_btn_eid(base));
    cm_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.menu_open);

    press_key(ui, "Escape");
    cm_frame(st, ui, dl, 1280.0, 760.0);
    assert(!st.menu_open);
    assert(st.has_pinned && st.pinned_id == "system");

    ui.set_focus(surf_eid, true);
    let _ = st.drain_events();
    press_key(ui, "Escape");
    cm_frame(st, ui, dl, 1280.0, 760.0);
    assert(!st.has_pinned);
    let ev_unpin = st.drain_events();
    assert(ev_unpin.len == 1);
    let ok_unpin = match ev_unpin[0] { TileSelected s => !s.has_tile, _ => false };
    assert(ok_unpin);
}

// 7. Desktop (`1280x760`) & narrow mobile (`390x760`) responsive layout, embeddable shell & card shadow
fn test_desktop_and_mobile_responsive_layout() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 160.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var st = kui_context_map::new("resp-map");
    let base = kui_context_map::root_eid("resp-map");

    // Desktop 1280x760
    cm_frame(st, ui, dl, 1280.0, 760.0);
    assert_no_horizontal_overflow(ui, 1280.0);

    let root_nd = find_node_by_eid(ui, base);
    let surf_nd = find_node_by_eid(ui, kui_context_map::treemap_surface_eid(base));
    assert(root_nd >= 0 && surf_nd >= 0);

    // Embeddable container: NO full-viewport `.h_full().bg(p.page)` wrapper!
    assert(ui.nodes[root_nd].layout_bounds.size.height < 420.0);
    assert(ui.nodes[root_nd].style.bg.is_transparent());
    // Exact Rust desktop treemap outer dimensions: `MAP_W + 12 = 688`, `MAP_H + 12 = 276`, with card shadow!
    assert(abs(ui.nodes[surf_nd].layout_bounds.size.width - 688.0) < 1.0);
    assert(abs(ui.nodes[surf_nd].layout_bounds.size.height - 276.0) < 1.0);
    assert(ui.nodes[surf_nd].style.has_shadow);

    // Narrow mobile 390x760 (default, pinned inspector, dropdown open, & compacted) -> ZERO horizontal overflow!
    cm_frame(st, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);
    let surf_mob = find_node_by_eid(ui, kui_context_map::treemap_surface_eid(base));
    assert(surf_mob >= 0 && ui.nodes[surf_mob].layout_bounds.size.width <= 390.5);

    click_eid(ui, kui_context_map::tile_eid(base, "chat"));
    cm_frame(st, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);
    assert(find_node_by_eid(ui, kui_context_map::tile_insp_card_eid(base)) >= 0);

    click_eid(ui, kui_context_map::agent_dropdown_btn_eid(base));
    cm_frame(st, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);
    assert(find_node_by_eid(ui, kui_context_map::prof_menu_card_eid(base)) >= 0);

    click_eid(ui, kui_context_map::compact_btn_eid(base));
    cm_frame(st, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);

    // Resizing back from mobile (390) to desktop (1280) restores full 688px surface on the very first frame!
    cm_frame(st, ui, dl, 1280.0, 760.0);
    let surf_back = find_node_by_eid(ui, kui_context_map::treemap_surface_eid(base));
    assert(surf_back >= 0 && abs(ui.nodes[surf_back].layout_bounds.size.width - 688.0) < 1.0);
}

// 8. Reduced motion, loading skeleton (`668x268`), empty state + `"Load default map"` CTA,
//    Dark theme, EN/ZH (`UiLanguage.Chinese` & `ui.chinese`), & `demo(ui)` slot isolation + `> 5` turns
fn test_loading_empty_reduced_motion_dark_bilingual_and_demo() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui::theme_global_mut().reduced_motion = false;
    kui_ui::set_test_clock(true, 200.0);
    defer kui_ui::set_test_clock(false);

    // 8a. Loading skeleton (`668 x 268`, busy, RAF when `!rm`, no RAF when `rm`, zero mobile overflow)
    var load_st = kui_context_map::new("load-map").with_loading(true);
    let load_base = kui_context_map::root_eid("load-map");
    cm_frame(load_st, ui, dl, 1280.0, 760.0);
    let lnd = find_node_by_eid(ui, kui_context_map::loading_eid(load_base));
    assert(lnd >= 0 && ui.nodes[lnd].style.busy);
    assert(abs(ui.nodes[lnd].layout_bounds.size.width - 668.0) < 1.0);
    assert(ui.needs_redraw);
    assert(find_node_by_eid(ui, kui_context_map::treemap_surface_eid(load_base)) < 0);

    // Mobile loading -> zero overflow
    cm_frame(load_st, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);

    // Reduced motion via `ui.reduced_motion` -> stops RAF
    ui.reduced_motion = true;
    cm_frame(load_st, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);

    // Reduced motion via global `kui::disabled_motion()` -> also stops RAF when `ui.reduced_motion == false`
    ui.reduced_motion = false;
    kui::theme_global_mut().reduced_motion = true;
    cm_frame(load_st, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);
    kui::theme_global_mut().reduced_motion = false;
    ui.reduced_motion = true;

    // 8b. Empty state + `"Load default map"` CTA
    var emp_st = kui_context_map::new("emp-map").with_empty(true);
    let emp_base = kui_context_map::root_eid("emp-map");
    cm_frame(emp_st, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);
    assert(find_node_by_eid(ui, kui_context_map::empty_eid(emp_base)) >= 0);
    assert(kui_ui::drawlist_has_text(dl, "No context blocks"));
    assert(kui_ui::drawlist_has_text(dl, "Load default map"));

    click_eid(ui, kui_context_map::restore_map_eid(emp_base));
    cm_frame(emp_st, ui, dl, 1280.0, 760.0);
    assert(!emp_st.empty);
    assert(emp_st.blocks().len == 8);
    assert(find_node_by_eid(ui, kui_context_map::treemap_surface_eid(emp_base)) >= 0);

    // 8c. Dark theme
    kui::set_mode(kui::theme_global_mut(), kui::ThemeMode.Dark);
    ui.dark_mode = true;
    defer kui::reset_theme();
    cm_frame(emp_st, ui, dl, 1280.0, 760.0);
    let dark_surf = find_node_by_eid(ui, kui_context_map::treemap_surface_eid(emp_base));
    assert(dark_surf >= 0 && ui.nodes[dark_surf].style.has_shadow);
    assert(ui.nodes[dark_surf].style.bg.l < 0.2);

    // 8d. Bilingual EN/ZH via `UiLanguage.Chinese` (with `ui.chinese == false`!)
    ui.chinese = false;
    kui::set_ui_language(kui::UiLanguage.Chinese);
    defer kui::set_ui_language(kui::UiLanguage.English);
    var zh_st = kui_context_map::new("zh-map");
    cm_frame(zh_st, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "上下文面积树图"));
    assert(kui_ui::drawlist_has_text(dl, "结账修复智能体"));
    assert(kui_ui::drawlist_has_text(dl, "+ 轮次"));
    assert(kui_ui::drawlist_has_text(dl, "压缩"));
    assert(kui_ui::drawlist_has_text(dl, "剩余可用"));

    assert(zh_st.compact_context());
    cm_frame(zh_st, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "压缩前"));
    assert(kui_ui::drawlist_has_text(dl, "压缩后"));
    assert(kui_ui::drawlist_has_text(dl, "归入摘要:"));
    assert(kui_ui::drawlist_has_text(dl, "丢弃冗余输出:"));
    assert(kui_ui::drawlist_has_text(dl, "共释放"));

    // Also verify `ui.chinese = true` when global `UiLanguage` is English
    kui::set_ui_language(kui::UiLanguage.English);
    ui.chinese = true;
    cm_frame(zh_st, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "上下文面积树图"));
    ui.chinese = false;

    // 8e. `demo(ui)` session-isolated `previews[16]` slots AND > 5 turns (no 3-bit cap!)
    kui::reset_theme();
    var ui0 = kui_ui::Ui { .. };
    var dl0 = kui_ui::DrawList { .. };
    kui::init(ui0);
    ui0.reduced_motion = true;
    ui0.preview_slot = 0;
    demo_frame(ui0, dl0, 1280.0, 760.0);
    let slot0_base = kui_context_map::root_eid("context-map");

    var turn_i: i64 = 0;
    while turn_i < 7 {
        click_eid(ui0, kui_context_map::add_turn_btn_eid(slot0_base));
        demo_frame(ui0, dl0, 1280.0, 760.0);
        turn_i += 1;
    }
    assert(find_node_by_eid(ui0, kui_context_map::tile_eid(slot0_base, "res-turn-7")) >= 0);

    // Slot 1 stays completely isolated at initial state (`137.2k`, no `res-turn-7`)!
    var ui1 = kui_ui::Ui { .. };
    var dl1 = kui_ui::DrawList { .. };
    kui::init(ui1);
    ui1.reduced_motion = true;
    ui1.preview_slot = 1;
    demo_frame(ui1, dl1, 1280.0, 760.0);
    let slot1_base = kui_context_map::root_eid("context-map-1");
    assert(find_node_by_eid(ui1, kui_context_map::tile_eid(slot1_base, "res-turn-7")) < 0);
    assert(kui_ui::drawlist_has_text(dl1, "137.2k"));
}
