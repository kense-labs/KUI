// Comprehensive parity tests for KUI `context-compaction` (ContextCompaction):
//   1. Direct ports of Rust unit tests:
//      - `token_formatter_renders_compact_units`
//      - `compaction_preserves_system_tools_and_active_file_while_saving_tokens`
//   2. Custom caller entries, builders, empty model omission, 1-decimal rolling `used_fmt`,
//      sequential `summary-1` / `summary-2` compaction, `> 6` turns, & `reset_context` snapshot fidelity
//   3. Single-drawer exclusivity, non-expandable row cursor/click behavior, & two-way responsive
//      interactive meter <-> row hover cross-highlighting
//   4. Desktop (`1280x760`) & narrow mobile (`390x760`) responsive layout, embeddable card shell,
//      `max_w(490)`, `p(16)`, `h(29)` rows, `ml(-4)` overlapping app tiles, strikethrough `"was X"`, & zero overflow
//   5. Animations (`pro_shimmer_text` sweep, `pro_fold` drawers & `ret-squeeze`, `pro_rolling_value`,
//      `pro_check_draw`, `pro_swap_label`, `reset_pres`, RAF) & `reduced_motion` (`ui.reduced_motion` & `disabled_motion`)
//   6. Full keyboard navigation (`Up`, `Down`, `Home`, `End`, `Return`, `Space`, `Escape`) & ARIA roles/labels/focus rings
//   7. Loading skeleton, empty state + CTA reload, Dark theme, EN/ZH localization (`ui.chinese` & `UiLanguage.Chinese`),
//      and `demo(ui)` slot isolation.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.context_compaction;

fn cc_frame(
    st: kui_context_compaction::ContextCompaction&,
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
    let el = kui_context_compaction::demo(ui);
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

// 1. Direct port of Rust `token_formatter_renders_compact_units`
fn test_rust_unit_token_formatter_renders_compact_units() {
    assert(kui_context_compaction::format_tokens_compact(400) == "400");
    assert(kui_context_compaction::format_tokens_compact(3200) == "3.2K");
    assert(kui_context_compaction::format_tokens_compact(200000) == "200K");

    assert(kui_context_compaction::format_tokens_compact(0) == "0");
    assert(kui_context_compaction::format_tokens_compact(-50) == "0");
    assert(kui_context_compaction::format_tokens_compact(999) == "999");
    assert(kui_context_compaction::format_tokens_compact(1000) == "1K");
    assert(kui_context_compaction::format_tokens_compact(1400) == "1.4K");
    assert(kui_context_compaction::format_tokens_compact(160000) == "160K");
    assert(kui_context_compaction::format_tokens_compact(164800) == "164.8K");
}

// 2. Direct port of Rust `compaction_preserves_system_tools_and_active_file_while_saving_tokens`
fn test_rust_unit_compaction_preserves_system_tools_and_active_file_while_saving_tokens() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);
    kui::set_ui_language(kui::UiLanguage.English);

    var st = kui_context_compaction::new("test-compaction");
    let before = st.used_tokens();
    assert(before == 164800);
    assert(st.compactable_ids().len == 5);

    assert(st.finish_compaction());
    let after = st.used_tokens();
    assert(after < 45000);
    assert(after == 38737);

    let ents = st.entries();
    assert(ents.len == 4);
    assert(ents[0].kind == kui_context_compaction::ContextEntryKind.System);
    assert(ents[1].kind == kui_context_compaction::ContextEntryKind.Tools);
    assert(ents[2].kind == kui_context_compaction::ContextEntryKind.Summary);
    assert(ents[2].id == "summary-1");
    assert(ents[2].has_before && ents[2].before_tokens == 133400);
    assert(ents[2].tokens == 7337);
    assert(ents[2].archived.len == 5);
    assert(ents[ents.len - 1].id == "f-active");

    st.append_sample_turn();
    assert(st.used_tokens() > after);

    // Verify typed events emitted with full payloads
    let evs = st.drain_events();
    assert(evs.len == 2);
    let ok0 = match evs[0] {
        Compacted c => c.summary_id == "summary-1" && c.before_tokens == 133400 && c.after_tokens == 7337 && c.count == 5,
        _ => false,
    };
    let ok1 = match evs[1] {
        TurnAppended t => t.entry.id == "turn-tool-1" && t.entry.tokens == 24600,
        _ => false,
    };
    assert(ok0 && ok1);
    assert(st.events().len == 0);
}

// 3. Custom caller entries, builders, empty model omission, 1-decimal rolling `used_fmt`,
//    sequential `summary-1` / `summary-2` compaction, `> 6` turns, & custom reset snapshot
fn test_custom_entries_sequential_summaries_many_turns_and_reset() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 20.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    let custom_apps: (const u8[:])[2] = ["notion", "slack"];
    var custom: kui_context_compaction::ContextEntry[..5] = [];
    custom.push(
        kui_context_compaction::entry_new("c-sys", kui_context_compaction::ContextEntryKind.System, "Billing policy", 5000)
            .with_label_zh("计费策略"),
    );
    custom.push(
        kui_context_compaction::entry_new("c-tools", kui_context_compaction::ContextEntryKind.Tools, "8 billing tools", 10000)
            .with_apps(custom_apps, 6),
    );
    custom.push(
        kui_context_compaction::entry_new("c-user", kui_context_compaction::ContextEntryKind.User, "Audit invoice #901", 80000),
    );
    custom.push(
        kui_context_compaction::entry_new("c-tool", kui_context_compaction::ContextEntryKind.ToolResult, "query_ledger · Q4", 50000),
    );
    custom.push(
        kui_context_compaction::entry_new("c-file", kui_context_compaction::ContextEntryKind.File, "src/billing/invoice.ts", 20000),
    );
    // Total = 165,000 -> tests 1-decimal rolling `165.0K` (NEVER dropping `.0` to `165K`!)

    var st = kui_context_compaction::new("custom-ctx")
        .with_title("Invoice audit")
        .with_model("")
        .with_limit(200000)
        .with_threshold(0.75)
        .with_entries(custom);

    cc_frame(st, ui, dl, 1280.0, 760.0);
    let base = kui_context_compaction::root_eid("custom-ctx");

    // Verify custom entries persisted across render (NEVER reset to default_entries!)
    assert(st.entries().len == 5);
    assert(st.entries()[0].id == "c-sys");
    assert(kui_ui::drawlist_has_text(dl, "Invoice audit"));
    assert(kui_ui::drawlist_has_text(dl, "Billing policy"));
    assert(kui_ui::drawlist_has_text(dl, "src/billing/invoice.ts"));
    assert(!kui_ui::drawlist_has_text(dl, "Fix the cart total"));

    // Empty model omits model chip completely!
    assert(find_node_by_eid(ui, kui_context_compaction::model_chip_eid(base)) < 0);

    // 1-decimal rolling `used_fmt` preserves `.0` (`165.0K`)!
    assert(kui_ui::drawlist_has_text(dl, "165.0K"));
    assert(kui_ui::drawlist_has_text(dl, "of 200K"));
    assert(kui_ui::drawlist_has_text(dl, "35K left · compacts at 150K"));
    // No summary yet -> Reset button must NOT be present!
    assert(find_node_by_eid(ui, kui_context_compaction::reset_btn_eid(base)) < 0);

    // Append 8 turns (> 6!) via UI `+ Turn` clicks and verify Reset STILL hidden without summary
    var t_idx: i64 = 0;
    while t_idx < 8 {
        click_eid(ui, kui_context_compaction::add_turn_btn_eid(base));
        cc_frame(st, ui, dl, 1280.0, 760.0);
        t_idx += 1;
    }
    assert(st.entries().len == 13);
    assert(st.turn_seq == 8);
    assert(find_node_by_eid(ui, kui_context_compaction::reset_btn_eid(base)) < 0);

    // First compaction -> produces `summary-1` and reveals `Reset`
    click_eid(ui, kui_context_compaction::compact_btn_eid(base));
    cc_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.summary_seq == 1);
    assert(find_node_by_eid(ui, kui_context_compaction::row_eid(base, "summary-1")) >= 0);
    assert(find_node_by_eid(ui, kui_context_compaction::reset_btn_eid(base)) >= 0);

    // Append 3 more turns -> second compaction produces `summary-2` WITHOUT overwriting `summary-1`!
    click_eid(ui, kui_context_compaction::add_turn_btn_eid(base));
    cc_frame(st, ui, dl, 1280.0, 760.0);
    click_eid(ui, kui_context_compaction::add_turn_btn_eid(base));
    cc_frame(st, ui, dl, 1280.0, 760.0);
    click_eid(ui, kui_context_compaction::add_turn_btn_eid(base));
    cc_frame(st, ui, dl, 1280.0, 760.0);

    click_eid(ui, kui_context_compaction::compact_btn_eid(base));
    cc_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.summary_seq == 2);
    assert(find_node_by_eid(ui, kui_context_compaction::row_eid(base, "summary-1")) >= 0);
    assert(find_node_by_eid(ui, kui_context_compaction::row_eid(base, "summary-2")) >= 0);
    assert(st.has_expanded && st.expanded_id == "summary-2");

    // Click Reset -> restores caller's custom `initial_entries` (5 items, `c-sys`..`c-file`), hides Reset!
    let _ = st.drain_events();
    click_eid(ui, kui_context_compaction::reset_btn_eid(base));
    cc_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.entries().len == 5);
    assert(st.entries()[0].id == "c-sys");
    assert(st.entries()[4].id == "c-file");
    assert(st.used_tokens() == 165000);
    assert(find_node_by_eid(ui, kui_context_compaction::reset_btn_eid(base)) < 0);
    let rev = st.drain_events();
    assert(rev.len == 1);
    let is_reset = match rev[0] { Reset => true, _ => false };
    assert(is_reset);

    // Verify `with_summary_origin` builder works standalone
    var arch: kui_context_compaction::ArchivedItem[..2] = [];
    arch.push(kui_context_compaction::archived_item("old turn 1", 12000));
    arch.push(kui_context_compaction::archived_item("old turn 2", 8000));
    let sum_e = kui_context_compaction::entry_new("s0", kui_context_compaction::ContextEntryKind.Summary, "Manual summary", 1500)
        .with_summary_origin(20000, arch);
    assert(sum_e.has_before && sum_e.before_tokens == 20000 && sum_e.archived.len == 2);
}

// 4. Single-drawer exclusivity, non-expandable row cursor/click behavior, & two-way meter <-> row hover sync
fn test_single_drawer_exclusivity_and_two_way_meter_row_hover() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 40.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var st = kui_context_compaction::new("hover-ctx");
    cc_frame(st, ui, dl, 1280.0, 760.0);
    let base = kui_context_compaction::root_eid("hover-ctx");

    // Verify meter ARIA (`Role.Image`) and row rich `aria_label`
    let meter_nd = find_node_by_eid(ui, kui_context_compaction::meter_eid(base));
    assert(meter_nd >= 0);
    assert(ui.nodes[meter_nd].style.role == kgpui::Role.Image);
    let meter_aria = ui.node_str(ui.nodes[meter_nd].aria_offset, ui.nodes[meter_nd].aria_len);
    assert(meter_aria == "164.8K / 200K tokens");

    let tr1_nd = find_node_by_eid(ui, kui_context_compaction::row_eid(base, "tr1"));
    assert(tr1_nd >= 0);
    let tr1_aria = ui.node_str(ui.nodes[tr1_nd].aria_offset, ui.nodes[tr1_nd].aria_len);
    assert(tr1_aria == "Tool result: search_code · cart total & tax rounding, 48.2K tokens");

    // Cursor check: ONLY expandable rows (`tools`) have `PointingHand`, NOT `sys` or `tr1`!
    let sys_nd = find_node_by_eid(ui, kui_context_compaction::row_eid(base, "sys"));
    let tools_nd = find_node_by_eid(ui, kui_context_compaction::row_eid(base, "tools"));
    assert(sys_nd >= 0 && tools_nd >= 0);
    assert(ui.nodes[sys_nd].style.cursor != kgpui::CursorStyle.PointingHand);
    assert(ui.nodes[tr1_nd].style.cursor != kgpui::CursorStyle.PointingHand);
    assert(ui.nodes[tools_nd].style.cursor == kgpui::CursorStyle.PointingHand);

    // Direction 1: Hover meter slice `bar-seg-f-active` -> highlights BOTH slice AND row `ctx-row-f-active`, dims others!
    hover_eid(ui, kui_context_compaction::bar_seg_eid(base, "f-active"));
    cc_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.has_hovered && st.hovered_id == "f-active");
    let fa_row = find_node_by_eid(ui, kui_context_compaction::row_eid(base, "f-active"));
    let fa_seg = find_node_by_eid(ui, kui_context_compaction::bar_seg_eid(base, "f-active"));
    let tr1_seg = find_node_by_eid(ui, kui_context_compaction::bar_seg_eid(base, "tr1"));
    assert(fa_row >= 0 && fa_seg >= 0 && tr1_seg >= 0);
    assert(ui.nodes[fa_row].style.selected);
    assert(abs(ui.nodes[fa_seg].style.opacity - 1.0) < 0.01);
    assert(abs(ui.nodes[tr1_seg].style.opacity - 0.35) < 0.02);

    // Move mouse away -> hover clears and all slices return to full opacity
    move_away(ui);
    cc_frame(st, ui, dl, 1280.0, 760.0);
    assert(!st.has_hovered);
    let tr1_seg_rest = find_node_by_eid(ui, kui_context_compaction::bar_seg_eid(base, "tr1"));
    assert(tr1_seg_rest >= 0 && abs(ui.nodes[tr1_seg_rest].style.opacity - 1.0) < 0.01);

    // Direction 2: Hover entry row `ctx-row-tr1` -> highlights `bar-seg-tr1` and dims `bar-seg-tr2`!
    hover_eid(ui, kui_context_compaction::row_eid(base, "tr1"));
    cc_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.has_hovered && st.hovered_id == "tr1");
    assert(st.focused_idx == 4);
    let seg_tr1_hot = find_node_by_eid(ui, kui_context_compaction::bar_seg_eid(base, "tr1"));
    let seg_tr2_dim = find_node_by_eid(ui, kui_context_compaction::bar_seg_eid(base, "tr2"));
    assert(seg_tr1_hot >= 0 && seg_tr2_dim >= 0);
    assert(abs(ui.nodes[seg_tr1_hot].style.opacity - 1.0) < 0.01);
    assert(abs(ui.nodes[seg_tr2_dim].style.opacity - 0.35) < 0.02);

    // Compact -> opens Summary drawer automatically (`expanded_id == "summary-1"`)
    click_eid(ui, kui_context_compaction::compact_btn_eid(base));
    cc_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.has_expanded && st.expanded_id == "summary-1");
    assert(find_node_by_eid(ui, kui_context_compaction::sum_drawer_eid(base, "summary-1")) >= 0);
    assert(find_node_by_eid(ui, kui_context_compaction::apps_drawer_eid(base, "tools")) < 0);
    assert(kui_ui::drawlist_has_text(dl, "Compacted turns (133.4K → 7.3K)"));

    // Click Tools row -> opens Tools drawer AND EXCLUSIVELY closes Summary drawer!
    click_eid(ui, kui_context_compaction::row_eid(base, "tools"));
    cc_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.has_expanded && st.expanded_id == "tools");
    assert(find_node_by_eid(ui, kui_context_compaction::apps_drawer_eid(base, "tools")) >= 0);
    assert(find_node_by_eid(ui, kui_context_compaction::sum_drawer_eid(base, "summary-1")) < 0);
    assert(kui_ui::drawlist_has_text(dl, "+11 built-in tools"));

    // Click non-expandable `sys` row -> does NOT alter `expanded_id`!
    click_eid(ui, kui_context_compaction::row_eid(base, "sys"));
    cc_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.has_expanded && st.expanded_id == "tools");

    // Click Tools row again -> closes drawer cleanly!
    click_eid(ui, kui_context_compaction::row_eid(base, "tools"));
    cc_frame(st, ui, dl, 1280.0, 760.0);
    assert(!st.has_expanded);
    assert(find_node_by_eid(ui, kui_context_compaction::apps_drawer_eid(base, "tools")) < 0);
}

// 5. Desktop (`1280x760`) & narrow mobile (`390x760`) layout, embeddable card, visuals & zero overflow
fn test_desktop_and_mobile_responsive_layout_and_visuals() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 60.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var st = kui_context_compaction::new("resp-ctx");

    // Desktop 1280x760
    cc_frame(st, ui, dl, 1280.0, 760.0);
    assert_no_horizontal_overflow(ui, 1280.0);
    let base = kui_context_compaction::root_eid("resp-ctx");

    let root_nd = find_node_by_eid(ui, base);
    let card_nd = find_node_by_eid(ui, kui_context_compaction::card_eid(base));
    let meter_nd = find_node_by_eid(ui, kui_context_compaction::meter_eid(base));
    let row0_nd = find_node_by_eid(ui, kui_context_compaction::row_eid(base, "sys"));
    assert(root_nd >= 0 && card_nd >= 0 && meter_nd >= 0 && row0_nd >= 0);

    // Embeddable card: does NOT wrap in full-viewport page background (`h < 760`), card `<= 490`, shadow set!
    assert(ui.nodes[root_nd].layout_bounds.size.height < 500.0);
    assert(ui.nodes[root_nd].style.bg.is_transparent());
    assert(abs(ui.nodes[card_nd].layout_bounds.size.width - 490.0) < 1.0);
    assert(ui.nodes[card_nd].style.has_shadow);
    assert(abs(ui.nodes[row0_nd].layout_bounds.size.height - 29.0) < 0.5);

    // Verify non-mono typography on pct & tok_text (no FontFamily.Mono anywhere in component)
    var ni: i64 = 0;
    while ni < ui.nodes.len {
        assert(ui.nodes[ni].style.font_family != kui_ui::FontFamily.Mono);
        ni += 1;
    }

    let meter_b_desktop = ui.nodes[meter_nd].layout_bounds;
    let meter_w_desktop = meter_b_desktop.size.width;
    assert(meter_w_desktop > 440.0 && meter_w_desktop <= 460.0);

    // Proportional slice widths: tr1 (48.2K) > 2x f-active (18.4K) > 4x sys (3.2K)
    let seg_tr1_nd = find_node_by_eid(ui, kui_context_compaction::bar_seg_eid(base, "tr1"));
    let seg_fa_nd = find_node_by_eid(ui, kui_context_compaction::bar_seg_eid(base, "f-active"));
    let seg_sys_nd = find_node_by_eid(ui, kui_context_compaction::bar_seg_eid(base, "sys"));
    assert(seg_tr1_nd >= 0 && seg_fa_nd >= 0 && seg_sys_nd >= 0);
    let w_tr1 = ui.nodes[seg_tr1_nd].layout_bounds.size.width;
    let w_fa = ui.nodes[seg_fa_nd].layout_bounds.size.width;
    let w_sys = ui.nodes[seg_sys_nd].layout_bounds.size.width;
    assert(w_tr1 > w_fa * 2.0 && w_fa > w_sys * 4.0);

    // Dashed amber threshold canvas sits at `meter.x + meter.w * 0.80` on desktop!
    var dash_found_d = false;
    var di: i64 = 0;
    while di < ui.nodes.len {
        let nd .= ui.nodes[di];
        if nd.payload == kui_ui::NodePayloadKind.CustomTris
            && abs(nd.layout_bounds.size.width - 3.0) < 0.2
            && abs(nd.layout_bounds.size.height - 14.0) < 0.2
        {
            let cx = nd.layout_bounds.origin.x + 1.5;
            let expected_x = meter_b_desktop.origin.x + meter_w_desktop * 0.80;
            assert(abs(cx - expected_x) < 1.5);
            dash_found_d = true;
            break;
        }
        di += 1;
    }
    assert(dash_found_d);

    // Entry rows bleed symmetrically `-6px` left & right (`row0.w == meter_w + 12`)
    let row0_b = ui.nodes[row0_nd].layout_bounds;
    assert(abs(row0_b.origin.x - (meter_b_desktop.origin.x - 6.0)) < 1.0);
    assert(abs(row0_b.size.width - (meter_w_desktop + 12.0)) < 1.5);

    // Append 8 turns (16 entries total) -> entry list expands freely (NOT clamped to 268px!)
    var ti: i64 = 0;
    while ti < 8 {
        st.append_sample_turn();
        ti += 1;
    }
    cc_frame(st, ui, dl, 1280.0, 760.0);
    let lb_nd = find_node_by_eid(ui, kui_context_compaction::listbox_eid(base));
    assert(lb_nd >= 0);
    assert(ui.nodes[lb_nd].layout_bounds.size.height > 400.0);

    // Narrow mobile 390x760: meter & dashed threshold mark scale responsively, ZERO horizontal overflow!
    st.reset_context();
    cc_frame(st, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);
    let card_mob = find_node_by_eid(ui, kui_context_compaction::card_eid(base));
    let meter_mob = find_node_by_eid(ui, kui_context_compaction::meter_eid(base));
    assert(card_mob >= 0 && meter_mob >= 0);
    assert(ui.nodes[card_mob].layout_bounds.size.width <= 390.5);
    let meter_b_mobile = ui.nodes[meter_mob].layout_bounds;
    let meter_w_mobile = meter_b_mobile.size.width;
    assert(meter_w_mobile > 320.0 && meter_w_mobile <= 360.0);
    assert(meter_w_mobile < meter_w_desktop - 80.0);

    var dash_found_m = false;
    var mi: i64 = 0;
    while mi < ui.nodes.len {
        let nd .= ui.nodes[mi];
        if nd.payload == kui_ui::NodePayloadKind.CustomTris
            && abs(nd.layout_bounds.size.width - 3.0) < 0.2
            && abs(nd.layout_bounds.size.height - 14.0) < 0.2
        {
            let cx = nd.layout_bounds.origin.x + 1.5;
            let expected_x = meter_b_mobile.origin.x + meter_w_mobile * 0.80;
            assert(abs(cx - expected_x) < 1.5);
            dash_found_m = true;
            break;
        }
        mi += 1;
    }
    assert(dash_found_m);

    // Also test mobile after compaction (expanded Summary drawer + `"was 133.4K"` + Reset button)
    assert(st.finish_compaction());
    cc_frame(st, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);
    assert(kui_ui::drawlist_has_text(dl, "was"));
    assert(kui_ui::drawlist_has_text(dl, "133.4K"));
}

// 6. Shimmer sweep animation, `SHIMMER_PHASE_SECS` transition, `ret-squeeze` fold, RAF, & reduced motion
fn test_animations_shimmer_sweep_fold_and_reduced_motion() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui::theme_global_mut().reduced_motion = false;
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var st = kui_context_compaction::new("anim-ctx");
    cc_frame(st, ui, dl, 1280.0, 760.0);
    let base = kui_context_compaction::root_eid("anim-ctx");

    // Start compaction with normal motion -> enters 0.78s shimmer phase!
    click_eid(ui, kui_context_compaction::compact_btn_eid(base));
    cc_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.compacting);
    assert(st.compacting_ids.len == 5);
    assert(ui.needs_redraw);
    assert(find_node_by_eid(ui, kui_context_compaction::compacting_pill_eid(base)) >= 0);
    assert(kui_ui::drawlist_has_text(dl, "Compacting"));
    // Non-compactable rows stay plain single text; compactable rows use per-codepoint `pro_shimmer_text` sweep
    assert(kui_ui::drawlist_has_text(dl, "System prompt"));
    assert(kui_ui::drawlist_has_text(dl, "src/cart/cart.ts"));
    assert(!kui_ui::drawlist_has_text(dl, "src/cart/pricing_legacy.ts"));
    // Verify `CompactStarted` emitted with 5 target ids
    let ev_start = st.drain_events();
    assert(ev_start.len == 1);
    let ok_start = match ev_start[0] { CompactStarted s => s.ids.len == 5, _ => false };
    assert(ok_start);

    // Mid-shimmer (0.35s < 0.78s): `pro_swap_label` settled to `"Compacting…"`, still compacting & requesting RAF
    kui_ui::advance_test_clock(0.35);
    cc_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.compacting);
    assert(ui.needs_redraw);
    assert(kui_ui::drawlist_has_text(dl, "Compacting…"));

    // Past 0.78s -> transitions smoothly to folded summary + active `ret-squeeze` & rolling numbers!
    kui_ui::advance_test_clock(0.50);
    cc_frame(st, ui, dl, 1280.0, 760.0);
    assert(!st.compacting);
    assert(st.summary_seq == 1);
    assert(st.retired_entries.len == 5);
    assert(find_node_by_eid(ui, kui_context_compaction::row_eid(base, "summary-1")) >= 0);
    assert(find_node_by_eid(ui, kui_context_compaction::ret_squeeze_eid(base, "summary-1")) >= 0);
    assert(ui.needs_redraw);

    // Mid-roll (+0.10s): rolling `used-k-num` is animating (not yet snapped to final `38.7K`!)
    kui_ui::advance_test_clock(0.10);
    cc_frame(st, ui, dl, 1280.0, 760.0);
    assert(!kui_ui::drawlist_has_text(dl, "38.7K"));
    assert(!kui_ui::drawlist_has_text(dl, "164.8K"));

    // Advance +0.40s -> `ret-squeeze` collapses to 0 and unmounts, rolling numbers settle to `38.7K` & `19%`!
    kui_ui::advance_test_clock(0.40);
    cc_frame(st, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_context_compaction::ret_squeeze_eid(base, "summary-1")) < 0);
    assert(kui_ui::drawlist_has_text(dl, "38.7K"));
    assert(kui_ui::drawlist_has_text(dl, "19%"));

    // Test smooth `pro_fold` on Tools drawer open/close
    click_eid(ui, kui_context_compaction::row_eid(base, "tools"));
    cc_frame(st, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_context_compaction::apps_drawer_eid(base, "tools")) >= 0);
    assert(ui.needs_redraw);
    kui_ui::advance_test_clock(0.35);
    cc_frame(st, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "+11 built-in tools"));

    // Test smooth `reset_pres` fade-out when resetting under normal motion
    click_eid(ui, kui_context_compaction::reset_btn_eid(base));
    cc_frame(st, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);
    kui_ui::advance_test_clock(0.30);
    cc_frame(st, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_context_compaction::reset_btn_eid(base)) < 0);

    // Now test `ui.reduced_motion = true`: compaction completes IMMEDIATELY on click (no shimmer delay)!
    st.reset_context();
    let _ = st.drain_events();
    ui.reduced_motion = true;
    cc_frame(st, ui, dl, 1280.0, 760.0);

    click_eid(ui, kui_context_compaction::compact_btn_eid(base));
    cc_frame(st, ui, dl, 1280.0, 760.0);
    assert(!st.compacting);
    assert(st.summary_seq == 2);
    assert(find_node_by_eid(ui, kui_context_compaction::ret_squeeze_eid(base, "summary-2")) < 0);
    let ev_rm = st.drain_events();
    assert(ev_rm.len == 2);

    // Also test global `kui::disabled_motion()` via `theme_global_mut().reduced_motion` with `ui.reduced_motion = false`
    ui.reduced_motion = false;
    kui::theme_global_mut().reduced_motion = true;
    defer { kui::theme_global_mut().reduced_motion = false; }
    st.reset_context();
    let _ = st.drain_events();
    cc_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.start_compact(ui));
    assert(!st.compacting);
    assert(st.summary_seq == 3);
}

// 7. Keyboard navigation (`Up`, `Down`, `Home`, `End`, `Return`, `Space`, `Escape`) & ARIA focus ring
fn test_keyboard_navigation_and_aria() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 120.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var st = kui_context_compaction::new("kb-ctx");
    cc_frame(st, ui, dl, 1280.0, 760.0);
    let base = kui_context_compaction::root_eid("kb-ctx");
    let lb_eid = kui_context_compaction::listbox_eid(base);

    let lb_nd = find_node_by_eid(ui, lb_eid);
    assert(lb_nd >= 0);
    assert(ui.nodes[lb_nd].style.role == kgpui::Role.ListBox);
    assert(ui.nodes[lb_nd].style.tab_index == 0);
    assert(ui.nodes[lb_nd].style.has_focus_ring);

    // Focus the entry listbox via keyboard
    ui.set_focus(lb_eid, true);

    // Down: moves from 0 -> 1 (`"tools"`)
    press_key(ui, "Down");
    cc_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.focused_idx == 1);
    assert(st.has_hovered && st.hovered_id == "tools");

    // Return: expands `"tools"` drawer
    press_key(ui, "Return");
    cc_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.has_expanded && st.expanded_id == "tools");
    assert(find_node_by_eid(ui, kui_context_compaction::apps_drawer_eid(base, "tools")) >= 0);

    // Space: toggles `"tools"` drawer closed
    press_key(ui, "Space");
    cc_frame(st, ui, dl, 1280.0, 760.0);
    assert(!st.has_expanded);
    assert(find_node_by_eid(ui, kui_context_compaction::apps_drawer_eid(base, "tools")) < 0);

    // Return again to open, then Escape to close!
    press_key(ui, "Return");
    cc_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.has_expanded && st.expanded_id == "tools");
    press_key(ui, "Escape");
    cc_frame(st, ui, dl, 1280.0, 760.0);
    assert(!st.has_expanded);

    // End -> last entry (`7`, `"f-active"`), Up -> `6` (`"tr2"`), Home -> `0` (`"sys"`)
    press_key(ui, "End");
    cc_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.focused_idx == 7 && st.hovered_id == "f-active");

    press_key(ui, "Up");
    cc_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.focused_idx == 6 && st.hovered_id == "tr2");

    press_key(ui, "Home");
    cc_frame(st, ui, dl, 1280.0, 760.0);
    assert(st.focused_idx == 0 && st.hovered_id == "sys");
}

// 8. Loading skeleton, Empty state + CTA reload, Dark theme, EN/ZH (`ui.chinese` & `UiLanguage`), & `demo()` isolation
fn test_loading_empty_dark_bilingual_and_demo_isolation() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui::theme_global_mut().reduced_motion = false;
    kui_ui::set_test_clock(true, 200.0);
    defer kui_ui::set_test_clock(false);

    // Loading state: skeleton bars, busy flag, RAF when `!rm`, no RAF when `rm`, zero mobile overflow
    var loading_st = kui_context_compaction::new("load-ctx").with_loading(true);
    let load_base = kui_context_compaction::root_eid("load-ctx");
    cc_frame(loading_st, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);
    let lnd = find_node_by_eid(ui, kui_context_compaction::loading_eid(load_base));
    assert(lnd >= 0 && ui.nodes[lnd].style.busy);
    assert(ui.needs_redraw);
    assert(find_node_by_eid(ui, kui_context_compaction::meter_eid(load_base)) < 0);

    ui.reduced_motion = true;
    cc_frame(loading_st, ui, dl, 390.0, 760.0);
    assert(!ui.needs_redraw);

    // Empty state + `"Load session context"` CTA reload
    var empty_st = kui_context_compaction::new("empty-ctx").with_empty(true);
    let emp_base = kui_context_compaction::root_eid("empty-ctx");
    cc_frame(empty_st, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);
    assert(find_node_by_eid(ui, kui_context_compaction::empty_eid(emp_base)) >= 0);
    assert(kui_ui::drawlist_has_text(dl, "Empty context window"));
    assert(kui_ui::drawlist_has_text(dl, "Load session context"));

    click_eid(ui, kui_context_compaction::seed_ctx_eid(emp_base));
    cc_frame(empty_st, ui, dl, 1280.0, 760.0);
    assert(!empty_st.empty);
    assert(empty_st.entries().len == 8);
    assert(find_node_by_eid(ui, kui_context_compaction::meter_eid(emp_base)) >= 0);

    // Dark theme check
    kui::set_mode(kui::theme_global_mut(), kui::ThemeMode.Dark);
    ui.dark_mode = true;
    defer kui::reset_theme();
    cc_frame(empty_st, ui, dl, 1280.0, 760.0);
    let dark_card = find_node_by_eid(ui, kui_context_compaction::card_eid(emp_base));
    assert(dark_card >= 0);
    assert(ui.nodes[dark_card].style.has_shadow);
    assert(ui.nodes[dark_card].style.bg.l < 0.2);

    // Chinese localization via `UiLanguage.Chinese` (with `ui.chinese == false`!)
    ui.chinese = false;
    kui::set_ui_language(kui::UiLanguage.Chinese);
    defer kui::set_ui_language(kui::UiLanguage.English);
    var zh_st = kui_context_compaction::new("zh-ctx");
    cc_frame(zh_st, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "修复购物车分币舍入误差"));
    assert(kui_ui::drawlist_has_text(dl, "临近阈值"));
    assert(kui_ui::drawlist_has_text(dl, "剩余 35.2K · 160K 自动压缩"));
    assert(kui_ui::drawlist_has_text(dl, "14 项工具定义"));
    assert(kui_ui::drawlist_has_text(dl, "立即压缩"));

    assert(zh_st.finish_compaction());
    cc_frame(zh_st, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "已压缩摘要 · 合并 5 条记录"));
    assert(kui_ui::drawlist_has_text(dl, "已归档条目 (133.4K → 7.3K)"));
    assert(kui_ui::drawlist_has_text(dl, "还原"));
    assert(kui_ui::drawlist_has_text(dl, "原"));

    // Also verify `ui.chinese = true` when global `UiLanguage` is English
    kui::set_ui_language(kui::UiLanguage.English);
    ui.chinese = true;
    cc_frame(zh_st, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "修复购物车分币舍入误差"));
    ui.chinese = false;

    // `demo(ui)` preview slot isolation (`slot 0` vs `slot 1`)
    kui::reset_theme();
    var ui0 = kui_ui::Ui { .. };
    var dl0 = kui_ui::DrawList { .. };
    kui::init(ui0);
    ui0.reduced_motion = true;
    ui0.preview_slot = 0;
    demo_frame(ui0, dl0, 1280.0, 760.0);
    let slot0_base = kui_context_compaction::root_eid("context-compaction");
    click_eid(ui0, kui_context_compaction::compact_btn_eid(slot0_base));
    demo_frame(ui0, dl0, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl0, "Compacted summary · 5 entries"));

    var ui1 = kui_ui::Ui { .. };
    var dl1 = kui_ui::DrawList { .. };
    kui::init(ui1);
    ui1.reduced_motion = true;
    ui1.preview_slot = 1;
    demo_frame(ui1, dl1, 1280.0, 760.0);
    assert(!kui_ui::drawlist_has_text(dl1, "Compacted summary"));
    assert(kui_ui::drawlist_has_text(dl1, "164.8K"));
}
