// Comprehensive layout, motion, ARIA, keyboard, and interaction unit tests for ExpandingSearch.
// Mirrors Rust KUI tests (`grouped_search_selects_a_recent_item_by_keyboard`) and verifies
// 1:1 source-level parity for generic host items, ranking/grouping, bold highlight_range,
// snappy row highlight, 0.16s icon fade, focus management, outside-click/blur, responsive widths,
// reduced_motion, and bilingual UiLanguage support.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.expanding_search;

fn click_at(ui: kui_ui::Ui&, x: f32, y: f32) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x, y: y, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: x, y: y, button: 1, clicks: 1, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: x, y: y, button: 1, clicks: 1, .. }, "");
}

fn find_node_by_eid(ui: const kui_ui::Ui&, eid: u64) -> i32 {
    var i: i64 = 0;
    while i < ui.nodes.len {
        if ui.nodes[i].eid == eid { return i as i32; }
        i += 1;
    }
    -1
}

fn find_svg_child_color(ui: const kui_ui::Ui&, row_node: i32) -> bool, kgpui::Hsla {
    if row_node < 0 { return false, kgpui::transparent_black(); }
    var stack: i32[..64] = [];
    stack.push(row_node);
    while stack.len > 0 {
        let cur = stack[stack.len - 1];
        stack.resize(stack.len - 1);
        if ui.nodes[cur].payload == kui_ui::NodePayloadKind.Svg {
            return true, ui.nodes[cur].svg_color;
        }
        var ch = ui.nodes[cur].first_child;
        while ch >= 0 {
            if stack.len < 64 { stack.push(ch); }
            ch = ui.nodes[ch].next_sibling;
        }
    }
    return false, kgpui::transparent_black();
}

fn step_demo(ui: kui_ui::Ui&, dl: kui_ui::DrawList&, w: f32 = 720.0, h: f32 = 420.0) {
    if ui.kg_mounted && ui.events.len > 0 {
        kui_ui::dispatch_events(ui);
    }
    ui.begin_frame(w, h, 1.0);
    let root = kui_ui::div(ui)
        .size_full()
        .flex_col().items_center().justify_start().pt(40.0)
        .child(kui_expanding_search::demo(ui));
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn step_control(
    es: kui_expanding_search::ExpandingSearch&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 720.0,
    h: f32 = 420.0,
) -> kui_expanding_search::SearchEvent {
    if ui.kg_mounted && ui.events.len > 0 {
        kui_ui::dispatch_events(ui);
    }
    ui.begin_frame(w, h, 1.0);
    let el, ev = es.render(ui);
    let root = kui_ui::div(ui)
        .size_full()
        .flex_col().items_center().justify_start().pt(40.0)
        .child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
    ev
}

// 1. Direct port of Rust `grouped_search_selects_a_recent_item_by_keyboard`.
fn test_grouped_search_selects_a_recent_item_by_keyboard() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);
    kui::init(ui);
    kui_ui::set_test_clock(true, 10.0);

    let trig = kui_expanding_search::open_id("find");
    let sh = kui_expanding_search::shell_id("find");
    let rel_row = kui_expanding_search::result_row_id("find", "release");
    let bill_row = kui_expanding_search::result_row_id("find", "billing");
    let cnt = kui_expanding_search::count_id("find");
    let p = kui::paint_get();

    // Initial closed frame
    step_demo(ui, dl);
    assert(abs(ui.bounds_of(sh).size.width - 42.0) < 0.5);
    assert(abs(ui.bounds_of(sh).size.height - 42.0) < 0.5);
    let sh_n0 = find_node_by_eid(ui, sh);
    assert(sh_n0 >= 0 && kui_ui::hsla_eq(ui.nodes[sh_n0].style.border_color, p.line));
    assert(find_node_by_eid(ui, rel_row) < 0);
    let trig_n = kui_ui::find_node_by_aria_label(ui, "Search projects and docs");
    assert(trig_n >= 0 && ui.nodes[trig_n].eid == trig);

    // Click trigger -> advance 330ms -> recent suggestions visible
    assert(kui_ui::click_eid(ui, trig));
    step_demo(ui, dl);
    kui_ui::advance_test_clock(0.33);
    step_demo(ui, dl);

    assert(find_node_by_eid(ui, rel_row) >= 0);
    assert(find_node_by_eid(ui, bill_row) >= 0);
    assert(abs(ui.bounds_of(rel_row).size.height - 48.0) < 0.5);
    assert(ui.bounds_of(sh).size.width > 320.0);
    assert(kui_ui::drawlist_has_text(dl, "Recent"));
    assert(kui_ui::drawlist_has_text(dl, "Release checklist"));
    assert(kui_ui::drawlist_has_text(dl, "Billing migration"));
    assert(kui_ui::drawlist_has_text(dl, "3 recent items"));

    // Open shell border is ALWAYS p.faint (NOT p.ink on focus), editor has Role.ComboBox,
    // leading search icon is non-interactive (no collapse button), footer has no extra pt(4.0).
    let sh_n1 = find_node_by_eid(ui, sh);
    assert(sh_n1 >= 0 && kui_ui::hsla_eq(ui.nodes[sh_n1].style.border_color, p.faint));
    assert(kui_ui::count_nodes_by_role(ui, kgpui::Role.ComboBox) == 1);
    assert(kui_ui::count_nodes_by_role(ui, kgpui::Role.ListBox) == 1);
    assert(kui_ui::count_nodes_by_role(ui, kgpui::Role.ListBoxOption) == 3);
    assert(kui_ui::count_nodes_by_role(ui, kgpui::Role.Button) == 0);
    let cnt_n = find_node_by_eid(ui, cnt);
    assert(cnt_n >= 0 && abs(ui.nodes[cnt_n].style.padding.top) < 0.01);

    // Result rows have NO tab_index(0) and NO extra rounded(r)
    let rel_n = find_node_by_eid(ui, rel_row);
    assert(rel_n >= 0);
    assert(ui.nodes[rel_n].style.tab_index == -1);
    assert(abs(ui.nodes[rel_n].style.corners.top_left) < 0.01);
    assert(!ui.nodes[rel_n].style.aria_active_descendant);

    // `down down enter` selects index 1 ("Billing migration")
    kui_ui::press_key(ui, "Down");
    kui_ui::press_key(ui, "Down");
    kui_ui::press_key(ui, "Return");
    step_demo(ui, dl);

    // Advance 680ms -> suggestions dismissed, notice shown, trigger refocused
    kui_ui::advance_test_clock(0.68);
    step_demo(ui, dl);
    assert(kui_ui::drawlist_has_text(dl, "Selected: Billing migration"));
    assert(find_node_by_eid(ui, rel_row) < 0);
    assert(ui.is_focused(trig));
    assert(abs(ui.bounds_of(sh).size.width - 42.0) < 1.0);

    // Re-opening clears the previous selection notice (matching Rust Expanded(true) => notice = "")
    assert(kui_ui::click_eid(ui, trig));
    step_demo(ui, dl);
    assert(!kui_ui::drawlist_has_text(dl, "Selected: Billing migration"));

    kui_ui::set_test_clock(false);
}

// 2. Custom host items: proves zero hardcoded catalog data, default End/limit=6,
// title/keywords-only matching (NOT detail or id), ranking + catalog group order preservation.
fn test_custom_host_items_filtering_and_grouping() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::theme_global_mut().reduced_motion = true;
    kui::init(ui);

    let items: kui_expanding_search::SearchItem[5] = [
        kui_expanding_search::search_item("rb-deploy", "Zero-downtime deploy")
            .description("Runbooks", "SRE · DetailSecretOnly", kui::Glyph.Book)
            .keywords("rollout canary edge"),
        kui_expanding_search::search_item("rb-alpha", "Cluster alpha check")
            .description("Runbooks", "SRE · Health", kui::Glyph.Book)
            .keywords("nodes health"),
        kui_expanding_search::search_item("svc-alpha", "Alpha gateway")
            .description("Services", "Edge · Active", kui::Glyph.Globe)
            .keywords("proxy ingress"),
        kui_expanding_search::search_item("svc-auth", "Auth broker")
            .description("Services", "Security · Core", kui::Glyph.Lock)
            .keywords("oauth token alpha"),
        kui_expanding_search::search_item("met-p99", "Latency P99")
            .description("Metrics", "Telemetry · Live", kui::Glyph.Clock)
            .keywords("slo latency"),
    ];
    let recents: (const u8[:])[2] = ["met-p99", "rb-deploy"];

    var es = kui_expanding_search::new("custom-find", "Jump to resource", items)
        .with_suggestions(recents);

    // Default anchor is End, default limit is 6, default width is 360
    assert(es.anchor == kui_expanding_search::SearchAnchor.End);
    assert(es.limit == 6);
    assert(abs(es.width - 360.0) < 0.1);

    let trig = kui_expanding_search::open_id("custom-find");
    let _ = step_control(es, ui, dl);

    // Open -> emits Expanded(true), shows only custom suggestions (zero story items!)
    assert(kui_ui::click_eid(ui, trig));
    let ev_open = step_control(es, ui, dl);
    assert(ev_open.kind == kui_expanding_search::SearchEventKind.Expanded && ev_open.expanded);
    assert(es.is_open());
    assert(es.result_count() == 2);
    assert(es.active_index() == -1);
    assert(kui_ui::drawlist_has_text(dl, "Latency P99"));
    assert(kui_ui::drawlist_has_text(dl, "Zero-downtime deploy"));
    assert(!kui_ui::drawlist_has_text(dl, "Billing migration"));
    assert(!kui_ui::drawlist_has_text(dl, "Release checklist"));

    // Matching against detail-only text yields NO results (title + keywords ONLY!)
    kui_ui::type_text(ui, "DetailSecretOnly");
    let _ = step_control(es, ui, dl);
    assert(es.result_count() == 0);
    assert(es.active_index() == -1);
    assert(kui_ui::drawlist_has_text(dl, "No results"));
    assert(kui_ui::drawlist_has_text(dl, "0 results"));

    // Clear and test id-only text yields NO results
    assert(kui_ui::click_eid(ui, kui_expanding_search::clear_id("custom-find")));
    let _ = step_control(es, ui, dl);
    kui_ui::type_text(ui, "rb-deploy");
    let _ = step_control(es, ui, dl);
    assert(es.result_count() == 0);

    // Clear and search "ALPHA":
    // - "Alpha gateway" (Services, rank 0 prefix)
    // - "Cluster alpha check" (Runbooks, rank 1 title contains)
    // - "Auth broker" (Services, rank 2 keyword contains)
    // Catalog group order MUST place "Runbooks" BEFORE "Services", and within "Services"
    // rank 0 ("Alpha gateway") BEFORE rank 2 ("Auth broker")!
    assert(kui_ui::click_eid(ui, kui_expanding_search::clear_id("custom-find")));
    let _ = step_control(es, ui, dl);
    kui_ui::type_text(ui, "ALPHA");
    let _ = step_control(es, ui, dl);
    assert(es.result_count() == 3);
    assert(es.active_index() == 0);
    assert(es.items[es.results[0]].id[..] == "rb-alpha");
    assert(es.items[es.results[1]].id[..] == "svc-alpha");
    assert(es.items[es.results[2]].id[..] == "svc-auth");
    assert(kui_ui::drawlist_has_text(dl, "Runbooks"));
    assert(kui_ui::drawlist_has_text(dl, "Services"));
    assert(kui_ui::drawlist_has_text(dl, "3 results"));

    // Active row 0 has aria_active_descendant = true; row 1 has false
    let r0_n = find_node_by_eid(ui, kui_expanding_search::result_row_id("custom-find", "rb-alpha"));
    let r1_n = find_node_by_eid(ui, kui_expanding_search::result_row_id("custom-find", "svc-alpha"));
    assert(r0_n >= 0 && ui.nodes[r0_n].style.aria_active_descendant);
    assert(r1_n >= 0 && !ui.nodes[r1_n].style.aria_active_descendant);

    // Press Down then Enter -> emits Selected with selected_id == "svc-alpha"
    kui_ui::press_key(ui, "Down");
    let _ = step_control(es, ui, dl);
    assert(es.active_index() == 1);
    kui_ui::press_key(ui, "Enter");
    let ev_sel = step_control(es, ui, dl);
    assert(ev_sel.kind == kui_expanding_search::SearchEventKind.Selected);
    assert(!ev_sel.expanded);
    assert(ev_sel.selected_id[..] == "svc-alpha");
    assert(!es.is_open());
    assert(ui.is_focused(trig));
}

// 3. `highlight_range` unit checks + bold `FontWeight.Bold` spans in DrawList.
fn test_highlight_range_and_bold_match_rendering() {
    let ok1, s1, e1 = kui_expanding_search::highlight_range("Billing migration", "MIG");
    assert(ok1 && s1 == 8 && e1 == 11);

    let ok2, s2, e2 = kui_expanding_search::highlight_range("计费迁移", "迁移");
    assert(ok2 && s2 == 6 && e2 == 12);

    let ok3, _, _ = kui_expanding_search::highlight_range("Billing migration", "");
    assert(!ok3);

    let ok4, _, _ = kui_expanding_search::highlight_range("Billing migration", "xyz");
    assert(!ok4);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::theme_global_mut().reduced_motion = true;
    kui::init(ui);

    let items: kui_expanding_search::SearchItem[2] = [
        kui_expanding_search::search_item("bill", "Billing migration")
            .description("Projects", "Payments", kui::Glyph.FolderKanban)
            .keywords("payments"),
        kui_expanding_search::search_item("lim", "API rate limits")
            .description("Docs", "Platform", kui::Glyph.FileText)
            .keywords("throttle"),
    ];
    var es = kui_expanding_search::new("hl-find", "Search", items);
    let _ = step_control(es, ui, dl);
    assert(kui_ui::click_eid(ui, kui_expanding_search::open_id("hl-find")));
    let _ = step_control(es, ui, dl);

    kui_ui::type_text(ui, "MIG");
    let _ = step_control(es, ui, dl);
    assert(es.result_count() == 1);
    assert(kui_ui::drawlist_has_text(dl, "1 result"));

    var found_bold_mig = false;
    var found_prefix = false;
    var found_suffix = false;
    var ti: i64 = 0;
    while ti < dl.texts.len {
        let cmd = dl.texts[ti];
        let txt = dl.text_slice(cmd);
        if txt == "mig" && cmd.weight == kui_ui::FontWeight.Bold {
            found_bold_mig = true;
        } else if txt == "Billing " && cmd.weight != kui_ui::FontWeight.Bold {
            found_prefix = true;
        } else if txt == "ration" && cmd.weight != kui_ui::FontWeight.Bold {
            found_suffix = true;
        }
        ti += 1;
    }
    assert(found_bold_mig && found_prefix && found_suffix);
}

// 4. Clear button keeps focus & is not a tab stop; cursor preserved across demo re-renders;
// backspacing to empty resets active_row = -1; Up/Down wrap; Escape restores focus.
fn test_clear_cursor_preservation_wrapping_and_escape() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::theme_global_mut().reduced_motion = true;
    kui::init(ui);

    let trig = kui_expanding_search::open_id("find");
    let clr = kui_expanding_search::clear_id("find");
    let ed_id = kui_ui::eid_hash("find-ed");

    step_demo(ui, dl);
    assert(kui_ui::click_eid(ui, trig));
    step_demo(ui, dl);
    assert(ui.is_focused(ed_id));

    // Type "rate", move cursor left once, re-render with no events -> cursor MUST NOT be wiped!
    kui_ui::type_text(ui, "rate");
    step_demo(ui, dl);
    assert(kui_ui::drawlist_has_text(dl, "API ") && kui_ui::drawlist_has_text(dl, " limits"));
    assert(find_node_by_eid(ui, kui_expanding_search::result_row_id("find", "limits")) >= 0);

    // Clear button exists and has tab_index(-1) (not a tab stop!)
    let clr_n = find_node_by_eid(ui, clr);
    assert(clr_n >= 0 && ui.nodes[clr_n].style.tab_index == -1);
    var ti: i64 = 0;
    while ti < ui.tab_stops.len {
        assert(ui.tab_stops[ti] != clr);
        ti += 1;
    }

    kui_ui::press_key(ui, "Left");
    step_demo(ui, dl);
    // Idle re-render via demo() must preserve cursor via set_text_if_changed
    step_demo(ui, dl);
    kui_ui::type_text(ui, "X");
    step_demo(ui, dl);
    assert(kui_ui::drawlist_has_text(dl, "ratXe"));

    // Click Clear button -> clears text, keeps editor focused, resets to recent suggestions
    assert(kui_ui::click_eid(ui, clr));
    step_demo(ui, dl);
    assert(ui.is_focused(ed_id));
    assert(find_node_by_eid(ui, clr) < 0);
    assert(kui_ui::drawlist_has_text(dl, "3 recent items"));

    // Up from active_row == -1 wraps to last recent item (index 2: "pricing")
    kui_ui::press_key(ui, "Up");
    step_demo(ui, dl);
    let pr_n = find_node_by_eid(ui, kui_expanding_search::result_row_id("find", "pricing"));
    assert(pr_n >= 0 && ui.nodes[pr_n].style.aria_active_descendant);

    // Down wraps from last (2) back to first (0: "release")
    kui_ui::press_key(ui, "Down");
    step_demo(ui, dl);
    let rel_n = find_node_by_eid(ui, kui_expanding_search::result_row_id("find", "release"));
    assert(rel_n >= 0 && ui.nodes[rel_n].style.aria_active_descendant);

    // Type "b" then Backspace -> back to empty, active_row resets to -1!
    kui_ui::type_text(ui, "b");
    step_demo(ui, dl);
    let bill_n = find_node_by_eid(ui, kui_expanding_search::result_row_id("find", "billing"));
    assert(bill_n >= 0 && ui.nodes[bill_n].style.aria_active_descendant);
    kui_ui::press_key(ui, "Backspace");
    step_demo(ui, dl);
    let rel_after = find_node_by_eid(ui, kui_expanding_search::result_row_id("find", "release"));
    assert(rel_after >= 0 && !ui.nodes[rel_after].style.aria_active_descendant);

    // Escape collapses and restores focus to trigger open_id
    kui_ui::press_key(ui, "Escape");
    step_demo(ui, dl);
    assert(ui.is_focused(trig));
    assert(find_node_by_eid(ui, kui_expanding_search::results_id("find")) < 0);
}

// 5. Outside click collapse, blur-when-empty collapse, blur-when-nonempty stays open,
// and two-frame MouseDown+MouseUp row click does not spuriously blur-collapse.
fn test_outside_click_blur_and_row_pointer_click() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::theme_global_mut().reduced_motion = true;
    kui::init(ui);

    let items: kui_expanding_search::SearchItem[2] = [
        kui_expanding_search::search_item("one", "First item")
            .description("Group", "Detail 1", kui::Glyph.FileText)
            .keywords("one"),
        kui_expanding_search::search_item("two", "Second item")
            .description("Group", "Detail 2", kui::Glyph.FileText)
            .keywords("two"),
    ];
    let recents: (const u8[:])[2] = ["one", "two"];
    var es = kui_expanding_search::new("blur-test", "Find", items)
        .with_suggestions(recents);

    let trig = kui_expanding_search::open_id("blur-test");
    let ext_id = kui_ui::eid_hash("external-btn");

    // Helper frame with an external sibling button
    fn step_with_ext(
        s: kui_expanding_search::ExpandingSearch&,
        u: kui_ui::Ui&,
        d: kui_ui::DrawList&,
    ) -> kui_expanding_search::SearchEvent {
        if u.kg_mounted && u.events.len > 0 { kui_ui::dispatch_events(u); }
        u.begin_frame(720.0, 420.0, 1.0);
        let search_el, ev = s.render(u);
        let ext_btn = kui_ui::div(u)
            .id_u64(ext_id).role(kgpui::Role.Button).tab_index(0)
            .w(80.0).h(32.0).child(kui_ui::text_el(u, "Other"));
        let root = kui_ui::div(u)
            .size_full().flex_col().items_center().pt(40.0).gap(16.0)
            .child(search_el)
            .child(ext_btn);
        kui_ui::finish_frame(u, d, root.idx);
        u.clear_events();
        ev
    }

    let _ = step_with_ext(es, ui, dl);

    // A) Empty query + blur to external button -> collapses cleanly without stealing focus
    assert(kui_ui::click_eid(ui, trig));
    let _ = step_with_ext(es, ui, dl);
    assert(es.is_open());
    ui.set_focus(ext_id, true);
    let ev_blur = step_with_ext(es, ui, dl);
    assert(!es.is_open());
    assert(ev_blur.kind == kui_expanding_search::SearchEventKind.Expanded && !ev_blur.expanded);
    assert(ui.is_focused(ext_id));

    // B) Non-empty query + blur -> stays OPEN (matches Rust EditEvent::Blurred guard)
    assert(kui_ui::click_eid(ui, trig));
    let _ = step_with_ext(es, ui, dl);
    kui_ui::type_text(ui, "First");
    let _ = step_with_ext(es, ui, dl);
    ui.set_focus(ext_id, true);
    let _ = step_with_ext(es, ui, dl);
    assert(es.is_open());

    // C) Click outside both shell and dropdown panel -> collapses even with non-empty query!
    click_at(ui, 4.0, 4.0);
    let ev_out = step_with_ext(es, ui, dl);
    assert(!es.is_open());
    assert(ev_out.kind == kui_expanding_search::SearchEventKind.Expanded && !ev_out.expanded);
    assert(!ui.is_focused(trig));

    // D) Two-frame pointer click on a recent row (MouseDown frame 1, MouseUp frame 2)
    // while query is empty MUST NOT collapse on MouseDown, and selects on MouseUp!
    assert(kui_ui::click_eid(ui, trig));
    let _ = step_with_ext(es, ui, dl);
    let row2 = kui_expanding_search::result_row_id("blur-test", "two");
    let row2_c = kui_ui::center(ui.bounds_of(row2));
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: row2_c.x, y: row2_c.y, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: row2_c.x, y: row2_c.y, button: 1, clicks: 1, .. }, "");
    let _ = step_with_ext(es, ui, dl);
    assert(es.is_open());
    assert(ui.is_focused(es.editor.id));

    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: row2_c.x, y: row2_c.y, button: 1, clicks: 1, .. }, "");
    let ev_pick = step_with_ext(es, ui, dl);
    assert(ev_pick.kind == kui_expanding_search::SearchEventKind.Selected);
    assert(ev_pick.selected_id[..] == "two");
    assert(!es.is_open());
    assert(ui.is_focused(trig));
}

// 6. Motion tests: spring expansion, 0.16s continuous standard_ease icon fade (NOT instant snap),
// snappy highlight slide reset on filter change, ui.reduced_motion immediate settle,
// and UiLanguage.Chinese global check.
fn test_motion_icon_fade_reduced_motion_and_chinese_locale() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);
    kui::init(ui);
    kui_ui::set_test_clock(true, 20.0);

    let items: kui_expanding_search::SearchItem[2] = [
        kui_expanding_search::search_item("a", "Alpha doc")
            .description("Docs", "First", kui::Glyph.FileText)
            .keywords("alpha"),
        kui_expanding_search::search_item("b", "Beta doc")
            .description("Docs", "Second", kui::Glyph.FileText)
            .keywords("beta"),
    ];
    let recents: (const u8[:])[2] = ["a", "b"];
    var es = kui_expanding_search::new("mot", "Search", items).with_suggestions(recents);
    let trig = kui_expanding_search::open_id("mot");
    let sh = kui_expanding_search::shell_id("mot");
    let row_a = kui_expanding_search::result_row_id("mot", "a");
    let row_b = kui_expanding_search::result_row_id("mot", "b");
    let p = kui::paint_get();

    let _ = step_control(es, ui, dl);
    assert(kui_ui::click_eid(ui, trig));
    let _ = step_control(es, ui, dl);
    // At t = 0 right after click, spring has not moved yet
    assert(abs(ui.bounds_of(sh).size.width - 42.0) < 0.5);

    // At t = +100ms, width is mid-flight strictly between 42 and 360
    kui_ui::advance_test_clock(0.10);
    let _ = step_control(es, ui, dl);
    let mid_w = ui.bounds_of(sh).size.width;
    assert(mid_w > 60.0 && mid_w < 340.0);

    // Settle open at +700ms (total 800ms)
    kui_ui::advance_test_clock(0.70);
    let _ = step_control(es, ui, dl);
    assert(abs(ui.bounds_of(sh).size.width - 360.0) < 1.0);

    // Activate row 0 via Down: check continuous 0.16s icon fade (NOT instant snap!)
    kui_ui::press_key(ui, "Down");
    let _ = step_control(es, ui, dl);
    let ok_t0, col_t0 = find_svg_child_color(ui, find_node_by_eid(ui, row_a));
    assert(ok_t0 && kui_ui::hsla_eq(col_t0, p.faint));

    // At +0.05s (< 0.16s), icon color is strictly between p.faint and p.ink
    kui_ui::advance_test_clock(0.05);
    let _ = step_control(es, ui, dl);
    let ok_mid, col_mid = find_svg_child_color(ui, find_node_by_eid(ui, row_a));
    assert(ok_mid && !kui_ui::hsla_eq(col_mid, p.faint) && !kui_ui::hsla_eq(col_mid, p.ink));

    // At +0.20s (> 0.16s), icon color has settled to p.ink
    kui_ui::advance_test_clock(0.20);
    let _ = step_control(es, ui, dl);
    let ok_end, col_end = find_svg_child_color(ui, find_node_by_eid(ui, row_a));
    assert(ok_end && kui_ui::hsla_eq(col_end, p.ink));

    // Retarget to row 1 (Down) -> row 0 starts fading back from p.ink and row 1 fades up from p.faint
    kui_ui::press_key(ui, "Down");
    let _ = step_control(es, ui, dl);
    kui_ui::advance_test_clock(0.05);
    let _ = step_control(es, ui, dl);
    let ok_a2, col_a2 = find_svg_child_color(ui, find_node_by_eid(ui, row_a));
    let ok_b2, col_b2 = find_svg_child_color(ui, find_node_by_eid(ui, row_b));
    assert(ok_a2 && !kui_ui::hsla_eq(col_a2, p.faint) && !kui_ui::hsla_eq(col_a2, p.ink));
    assert(ok_b2 && !kui_ui::hsla_eq(col_b2, p.faint) && !kui_ui::hsla_eq(col_b2, p.ink));

    // Hovering row 0 activates it; subsequent keyboard Down with stationary mouse moves to row 1
    // without hover overriding keyboard!
    assert(kui_ui::hover_eid(ui, row_a));
    let _ = step_control(es, ui, dl);
    assert(es.active_index() == 0);
    kui_ui::press_key(ui, "Down");
    let _ = step_control(es, ui, dl);
    assert(es.active_index() == 1);

    // Filter change resets high slide to 0.0 then retargets to row_y(0) = 38.0
    kui_ui::type_text(ui, "a");
    let _ = step_control(es, ui, dl);
    assert(abs(es.high.inner.from) < 0.01 && abs(es.high.to - 38.0) < 0.01);

    // Test ui.reduced_motion = true (while global theme reduced_motion is still false!)
    assert(!kui::disabled_motion());
    ui.reduced_motion = true;
    kui_ui::press_key(ui, "Escape");
    let _ = step_control(es, ui, dl);
    // Immediate settle on same frame: collapsed width == 42.0 and results panel gone!
    assert(abs(ui.bounds_of(sh).size.width - 42.0) < 0.5);
    assert(find_node_by_eid(ui, kui_expanding_search::results_id("mot")) < 0);

    // Re-open with ui.reduced_motion = true -> immediate full width on frame 1!
    assert(kui_ui::click_eid(ui, trig));
    let _ = step_control(es, ui, dl);
    assert(abs(ui.bounds_of(sh).size.width - 360.0) < 0.5);

    // Test kui::ui_language() == Chinese even when ui.chinese == false
    ui.chinese = false;
    kui::set_ui_language(kui::UiLanguage.Chinese);
    let _ = step_control(es, ui, dl);
    assert(kui_ui::drawlist_has_text(dl, "最近"));
    assert(kui_ui::drawlist_has_text(dl, "2 项最近使用"));

    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(false);
}

// 7. Anchor geometry (Start / Center / End) and narrow mobile viewports (320px, 240px).
fn test_anchors_and_narrow_mobile_widths() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);
    kui::theme_global_mut().reduced_motion = true;
    kui::init(ui);

    let items: kui_expanding_search::SearchItem[1] = [
        kui_expanding_search::search_item("x", "Item X")
            .description("G", "Detail", kui::Glyph.FileText),
    ];

    // Check Start, Center, End closed trigger X positions inside 360px root
    var es_start = kui_expanding_search::new("a-start", "Search", items)
        .with_layout(kui_expanding_search::SearchAnchor.Start, 360.0, 4);
    let _ = step_control(es_start, ui, dl, 720.0, 420.0);
    let r_start = ui.bounds_of(kui_expanding_search::base_id("a-start"));
    let s_start = ui.bounds_of(kui_expanding_search::shell_id("a-start"));
    assert(abs(s_start.origin.x - r_start.origin.x) < 1.0);

    var es_center = kui_expanding_search::new("a-center", "Search", items)
        .with_layout(kui_expanding_search::SearchAnchor.Center, 360.0, 4);
    let _ = step_control(es_center, ui, dl, 720.0, 420.0);
    let r_center = ui.bounds_of(kui_expanding_search::base_id("a-center"));
    let s_center = ui.bounds_of(kui_expanding_search::shell_id("a-center"));
    assert(abs((s_center.origin.x - r_center.origin.x) - (360.0 - 42.0) * 0.5) < 1.0);

    var es_end = kui_expanding_search::new("a-end", "Search", items)
        .with_layout(kui_expanding_search::SearchAnchor.End, 360.0, 4);
    let _ = step_control(es_end, ui, dl, 720.0, 420.0);
    let r_end = ui.bounds_of(kui_expanding_search::base_id("a-end"));
    let s_end = ui.bounds_of(kui_expanding_search::shell_id("a-end"));
    assert(abs((s_end.origin.x - r_end.origin.x) - (360.0 - 42.0)) < 1.0);

    // Narrow mobile viewports on demo(): 320px -> 288px, 240px -> 208px (zero overflow!)
    var ui_mob = kui_ui::Ui { .. };
    var dl_mob = kui_ui::DrawList { .. };
    kui::init(ui_mob);
    let trig = kui_expanding_search::open_id("find");
    let sh = kui_expanding_search::shell_id("find");
    let res = kui_expanding_search::results_id("find");

    step_demo(ui_mob, dl_mob, 320.0, 420.0);
    assert(kui_ui::click_eid(ui_mob, trig));
    step_demo(ui_mob, dl_mob, 320.0, 420.0);
    let b320_sh = ui_mob.bounds_of(sh);
    let b320_res = ui_mob.bounds_of(res);
    assert(abs(b320_sh.size.width - 288.0) < 0.5);
    assert(abs(b320_res.size.width - 288.0) < 0.5);
    assert(b320_sh.origin.x >= 0.0 && b320_sh.origin.x + b320_sh.size.width <= 320.5);
    assert(b320_res.origin.x >= 0.0 && b320_res.origin.x + b320_res.size.width <= 320.5);

    // Ultra-narrow 240px viewport (< 272px): must clamp to 208px and NEVER overflow!
    step_demo(ui_mob, dl_mob, 240.0, 420.0);
    let b240_sh = ui_mob.bounds_of(sh);
    let b240_res = ui_mob.bounds_of(res);
    assert(abs(b240_sh.size.width - 208.0) < 0.5);
    assert(abs(b240_res.size.width - 208.0) < 0.5);
    assert(b240_sh.origin.x >= 0.0 && b240_sh.origin.x + b240_sh.size.width <= 240.5);
    assert(b240_res.origin.x >= 0.0 && b240_res.origin.x + b240_res.size.width <= 240.5);
}
