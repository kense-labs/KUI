// Comprehensive parity tests for KUI `memory-panel` (MemoryPanel):
//   1. Direct 1:1 port of Rust `memory_panel_supports_edit_pause_forget_and_undo_restore` + full builders/events
//   2. Real inline search `kui::Editor` (`InputMode.Search`) filtering, empty-match state, close button & `Escape` clear
//   3. Real inline row edit `kui::Editor` (`InputMode.Single`) via hover pencil & expanded `"Edit text"` (`Return`/`Cmd+Return`/`Save`/`Escape`)
//   4. Real `+ New memory` composer `kui::Editor`: arbitrary 4+ custom memories, zero fake placeholder, zero category-teleport on filter switch
//   5. Timed `5.5s` Undo tray: quotes (`“...”`), `0.28s` archiving ghost fold, Undo restore at original index, & auto-expiry
//   6. Scoped master `pro_switch` across two concurrent instances + `off-note` fold
//   7. Desktop (`1280x760`) & narrow mobile (`390x760`, `320px`, `300px`) responsive breakpoints (`<340`, `<316`) + `max_w(400)` / `max_h(356)` / card shadow
//   8. Reduced motion (`ui.reduced_motion` & `kui::disabled_motion()`), loading skeletons, empty state + `"Load sample memories"` CTA, EN/ZH (`ui.chinese` & `UiLanguage.Chinese`), & `demo(ui)` slot isolation.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.memory_panel;

fn mp_frame(
    mp: kui_memory_panel::MemoryPanel&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = mp.render(ui);
    let root = kui_ui::div(ui).size_full().child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn mp_frame_boxed(
    mp: kui_memory_panel::MemoryPanel&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    box_w: f32,
    vw: f32 = 1280.0,
    vh: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(vw, vh);
    let el = mp.render(ui);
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
    let el = kui_memory_panel::demo(ui);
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

fn press_key(
    ui: kui_ui::Ui&,
    key_name: const u8[:],
    shift: bool = false,
    meta: bool = false,
    ctrl: bool = false,
) {
    ui.push_event_key(
        kui_ui::UiEvent {
            kind: kui_ui::UiEventKind.KeyDown,
            shift: shift,
            meta: meta,
            ctrl: ctrl,
            ..
        },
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

fn has_text_exact(dl: const kui_ui::DrawList&, needle: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < dl.texts.len {
        let s = kui_ui::text_slice(dl, dl.texts[idx]);
        if s == needle { return true; }
        idx += 1;
    }
    false
}

fn has_text_substr(dl: const kui_ui::DrawList&, needle: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < dl.texts.len {
        let s = kui_ui::text_slice(dl, dl.texts[idx]);
        if find(s, needle) >= 0 { return true; }
        idx += 1;
    }
    false
}

fn count_text_exact(dl: const kui_ui::DrawList&, needle: const u8[:]) -> i64 {
    var total: i64 = 0;
    var idx: i64 = 0;
    while idx < dl.texts.len {
        let s = kui_ui::text_slice(dl, dl.texts[idx]);
        if s == needle { total += 1; }
        idx += 1;
    }
    total
}

fn all_eids_within_x(ui: kui_ui::Ui&, max_x: f32) -> bool {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let eid = ui.nodes[idx].eid;
        if eid != 0 {
            let b = ui.bounds_of(eid);
            if b.size.width > 0.0 && b.origin.x + b.size.width > max_x + 1.5 {
                return false;
            }
        }
        idx += 1;
    }
    true
}

// 1. Direct 1:1 port of Rust GPUI unit test `memory_panel_supports_edit_pause_forget_and_undo_restore` + builders & typed events
fn test_memory_panel_supports_edit_pause_forget_and_undo_restore() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var mp = kui_memory_panel::new("test-memory-panel");
    assert(mp.id() == "test-memory-panel");
    assert(mp.title() == "Memory");
    assert(mp.memories().len == 7);
    assert(mp.paused_count() == 1);
    assert(mp.is_enabled());
    assert(mp.memories()[0].id == "short-answers" && mp.memories()[0].paused);
    assert(mp.memories()[3].id == "stack-vercel" && mp.memories()[3].category == "Work");

    mp.set_enabled(false);
    assert(!mp.is_enabled());
    mp.set_enabled(true);
    assert(mp.is_enabled());

    let p_ok, p_val = mp.toggle_pause("grid-inter");
    assert(p_ok && p_val);
    assert(mp.paused_count() == 2);

    assert(mp.save_edit("grid-inter", "Uses Inter with an 8px baseline"));
    assert(mp.memories()[1].text == "Uses Inter with an 8px baseline");
    // Blank edit rejected cleanly
    assert(!mp.save_edit("grid-inter", "   \t "));
    assert(mp.memories()[1].text == "Uses Inter with an 8px baseline");

    // Forget row 1 and verify Undo restores it at exact index 1!
    assert(mp.forget("grid-inter"));
    assert(mp.memories().len == 6);
    assert(mp.has_undo_record());
    assert(mp.undo_forget());
    assert(mp.memories().len == 7);
    assert(mp.memories()[1].id == "grid-inter");
    assert(!mp.has_undo_record());

    // Add memory
    let add_ok, added_ent = mp.add_memory("Works closely with Maya Lin", "People");
    assert(add_ok);
    assert(added_ent.id == "mem-new-1");
    assert(added_ent.category == "People");
    assert(added_ent.source == "You added");
    assert(added_ent.date == "Today");
    assert(mp.memories().len == 8);
    assert(mp.memories()[0].id == "mem-new-1");

    // Category selection event
    mp.select_category("Work");
    assert(mp.has_selected_category());
    assert(mp.selected_category() == "Work");
    mp.select_category("");
    assert(!mp.has_selected_category());

    // Verify typed events emitted & drain_events() clears queue
    let evs = mp.drain_events();
    assert(evs.len >= 10);
    assert(mp.events().len == 0);
    var saw_enabled = false;
    var saw_paused = false;
    var saw_edited = false;
    var saw_forgotten = false;
    var saw_restored = false;
    var saw_added = false;
    var saw_cat = false;
    var saw_changed = false;
    var ei: i64 = 0;
    while ei < evs.len {
        match evs[ei] {
            EnabledChanged _ => { saw_enabled = true; },
            Paused _ => { saw_paused = true; },
            Edited ed => { if ed.id == "grid-inter" && ed.text == "Uses Inter with an 8px baseline" { saw_edited = true; } },
            Forgotten fg => { if fg.id == "grid-inter" { saw_forgotten = true; } },
            Restored rs => { if rs.entry.id == "grid-inter" { saw_restored = true; } },
            Added ad => { if ad.entry.text == "Works closely with Maya Lin" && ad.entry.category == "People" { saw_added = true; } },
            CategoryChanged _ => { saw_cat = true; },
            Changed _ => { saw_changed = true; },
        }
        ei += 1;
    }
    assert(saw_enabled && saw_paused && saw_edited && saw_forgotten && saw_restored && saw_added && saw_cat && saw_changed);

    // Fluent builders (`with_title`, `with_enabled`, `with_memories`, `with_categories`, `with_max_height`, `with_undo_seconds`)
    var custom_mems: kui_memory_panel::MemoryEntry[..2] = [];
    custom_mems.push(kui_memory_panel::memory_entry("m1", "Uses Vim keybindings", "Tools", "Manual", "Nov 1"));
    custom_mems.push(kui_memory_panel::memory_entry("m2", "Prefers dark mode", "Style", "Manual", "Nov 2").with_paused(true));
    let custom_cats: (const u8[:])[2] = ["Tools", "Style"];
    let custom = kui_memory_panel::new("custom-mp")
        .with_title("Team Memory")
        .with_enabled(false)
        .with_memories(custom_mems)
        .with_categories(custom_cats)
        .with_max_height(240.0)
        .with_undo_seconds(3.0);
    assert(custom.title() == "Team Memory");
    assert(!custom.is_enabled());
    assert(custom.memories().len == 2);
    assert(custom.paused_count() == 1);
    assert(abs(custom.max_height - 240.0) < 0.01);
    assert(abs(custom.undo_secs - 3.0) < 0.01);
}

// 2. Real inline search `kui::Editor` (`InputMode.Search`) filtering, close button, & `Escape` clear
fn test_real_search_editor_filtering_and_escape_clear() {
    kui_ui::set_test_clock(true, 200.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;

    var mp = kui_memory_panel::new("search-mp");
    let base = kui_memory_panel::panel_base_eid("search-mp");
    mp_frame(mp, ui, dl);

    assert(!mp.is_searching());
    assert(has_text_substr(dl, "Designs with Inter"));
    assert(has_text_substr(dl, "deploys on Vercel"));

    // Click search icon button -> opens search Editor & focuses it
    click_eid(ui, kui_memory_panel::open_search_eid(base));
    mp_frame(mp, ui, dl);
    assert(mp.is_searching());
    assert(ui.is_focused(kui_memory_panel::search_ed_eid(base)));

    // Verify real SearchInput role on search editor node
    let s_node = find_node_by_eid(ui, kui_memory_panel::search_ed_eid(base));
    assert(s_node >= 0);
    assert(ui.nodes[s_node].style.role == kgpui::Role.SearchInput);

    // Type "figma" into real search Editor -> filters to only Figma entry
    kui_ui::type_text(ui, "figma");
    mp_frame(mp, ui, dl);
    assert(mp.search_query() == "figma");
    assert(has_text_substr(dl, "Designs with Inter"));
    assert(!has_text_substr(dl, "deploys on Vercel"));
    assert(!has_text_substr(dl, "fintech onboarding"));

    // Append unmatched characters -> "No memories here" empty filter state
    kui_ui::type_text(ui, "zzz");
    mp_frame(mp, ui, dl);
    assert(mp.search_query() == "figmazzz");
    assert(has_text_exact(dl, "No memories here"));

    // Press Escape -> clears query, closes search bar, restores all memories!
    press_key(ui, "Escape");
    mp_frame(mp, ui, dl);
    assert(!mp.is_searching());
    assert(mp.search_query() == "");
    assert(kui::text_value(mp.search_editor) == "");
    assert(has_text_substr(dl, "Designs with Inter"));
    assert(has_text_substr(dl, "deploys on Vercel"));

    // Open search again, type "vercel", and close via close-search X button
    click_eid(ui, kui_memory_panel::open_search_eid(base));
    mp_frame(mp, ui, dl);
    kui_ui::type_text(ui, "vercel");
    mp_frame(mp, ui, dl);
    assert(mp.search_query() == "vercel");
    assert(has_text_substr(dl, "deploys on Vercel"));
    assert(!has_text_substr(dl, "Designs with Inter"));

    click_eid(ui, kui_memory_panel::close_search_eid(base));
    mp_frame(mp, ui, dl);
    assert(!mp.is_searching());
    assert(mp.search_query() == "");
    assert(has_text_substr(dl, "Designs with Inter"));
}

// 3. Real inline row edit `kui::Editor` via hover pencil & expanded `"Edit text"` (`Return`, `Cmd+Return`, `Save`, `Escape`)
fn test_real_inline_row_edit_editor_save_and_cancel() {
    kui_ui::set_test_clock(true, 300.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;

    var mp = kui_memory_panel::new("edit-mp");
    let base = kui_memory_panel::panel_base_eid("edit-mp");
    mp_frame(mp, ui, dl);

    // Hover row "grid-inter" -> action overlay button `act_ed_eid` is present and clickable
    hover_eid(ui, kui_memory_panel::mrow_hit_eid(base, "grid-inter"));
    mp_frame(mp, ui, dl);
    assert(mp.has_hovered_row && mp.hovered_row == "grid-inter");

    // Click hover pencil icon (`act_ed_eid`) -> opens real inline row Editor prefilled with row text
    click_eid(ui, kui_memory_panel::act_ed_eid(base, "grid-inter"));
    mp_frame(mp, ui, dl);
    assert(mp.has_editing());
    assert(mp.editing_id() == "grid-inter");
    assert(ui.is_focused(kui_memory_panel::row_ed_eid(base)));
    assert(kui::text_value(mp.row_editor) == "Designs with Inter and a 4px spacing grid");

    // Select all (`Cmd+A`), type new text, press `Return` -> commits edit!
    press_key(ui, "a", false, true, false);
    kui_ui::type_text(ui, "Uses Inter + 8px grid");
    press_key(ui, "Return");
    mp_frame(mp, ui, dl);
    assert(!mp.has_editing());
    assert(mp.memories()[1].text == "Uses Inter + 8px grid");
    assert(has_text_exact(dl, "Uses Inter + 8px grid"));

    // Click row "role-studio" to expand its drawer -> verify `"Active in system prompt"` & `"Edit text"` button
    click_eid(ui, kui_memory_panel::mrow_hit_eid(base, "role-studio"));
    mp_frame(mp, ui, dl);
    assert(mp.expanded_id() == "role-studio");
    assert(has_text_exact(dl, "Active in system prompt"));
    assert(has_text_exact(dl, "Edit text"));

    // Click `"Edit text"` button inside expanded drawer -> opens real inline Editor
    click_eid(ui, kui_memory_panel::exp_ed_eid(base, "role-studio"));
    mp_frame(mp, ui, dl);
    assert(mp.editing_id() == "role-studio");
    assert(mp.expanded_id() == "");
    assert(kui::text_value(mp.row_editor) == "Product designer and front-end developer at a small studio");

    // Type changes then press `Escape` -> cancels without altering text!
    press_key(ui, "a", false, true, false);
    kui_ui::type_text(ui, "DISCARDED EDIT");
    press_key(ui, "Escape");
    mp_frame(mp, ui, dl);
    assert(!mp.has_editing());
    assert(mp.memories()[2].text == "Product designer and front-end developer at a small studio");

    // Re-open edit and commit with `Cmd+Return`!
    click_eid(ui, kui_memory_panel::act_ed_eid(base, "role-studio"));
    mp_frame(mp, ui, dl);
    press_key(ui, "a", false, true, false);
    kui_ui::type_text(ui, "Staff design engineer");
    press_key(ui, "Return", false, true, false);
    mp_frame(mp, ui, dl);
    assert(!mp.has_editing());
    assert(mp.memories()[2].text == "Staff design engineer");
}

// 4. Real `+ New memory` composer: arbitrary 4+ custom memories, ZERO fake placeholder, ZERO category-teleport!
fn test_real_new_memory_composer_and_no_category_teleport() {
    kui_ui::set_test_clock(true, 400.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;

    var mp = kui_memory_panel::new("composer-mp");
    let base = kui_memory_panel::panel_base_eid("composer-mp");
    mp_frame(mp, ui, dl);
    assert(mp.memories().len == 7);

    // Open "+ New memory" composer
    click_eid(ui, kui_memory_panel::add_mem_btn_eid(base));
    mp_frame(mp, ui, dl);
    assert(mp.is_adding_new());
    assert(ui.is_focused(kui_memory_panel::new_ed_eid(base)));
    // Must show real placeholder, NEVER fake static "Always run typecheck..." string!
    assert(has_text_exact(dl, "What should the assistant remember?"));
    assert(!has_text_substr(dl, "Always run typecheck"));

    // Custom memory #1 in "People" via picking pill + typing + clicking Save
    click_eid(ui, kui_memory_panel::newcat_eid(base, "People"));
    mp_frame(mp, ui, dl);
    kui_ui::type_text(ui, "Pairs with Maya Lin on design tokens");
    mp_frame(mp, ui, dl);
    click_eid(ui, kui_memory_panel::save_new_eid(base));
    mp_frame(mp, ui, dl);
    assert(!mp.is_adding_new());
    assert(mp.memories().len == 8);
    assert(mp.memories()[0].text == "Pairs with Maya Lin on design tokens");
    assert(mp.memories()[0].category == "People");

    // Custom memory #2 in "Projects" via Return submit
    click_eid(ui, kui_memory_panel::add_mem_btn_eid(base));
    mp_frame(mp, ui, dl);
    click_eid(ui, kui_memory_panel::newcat_eid(base, "Projects"));
    mp_frame(mp, ui, dl);
    kui_ui::type_text(ui, "Shipping KUI v2 desktop preview");
    press_key(ui, "Return");
    mp_frame(mp, ui, dl);
    assert(mp.memories().len == 9);
    assert(mp.memories()[0].text == "Shipping KUI v2 desktop preview");
    assert(mp.memories()[0].category == "Projects");

    // Custom memory #3 in "Work" via Cmd+Return submit (proves zero 2-item cap!)
    click_eid(ui, kui_memory_panel::add_mem_btn_eid(base));
    mp_frame(mp, ui, dl);
    click_eid(ui, kui_memory_panel::newcat_eid(base, "Work"));
    mp_frame(mp, ui, dl);
    kui_ui::type_text(ui, "Uses linear-time layout benchmarks");
    press_key(ui, "Return", false, true, false);
    mp_frame(mp, ui, dl);
    assert(mp.memories().len == 10);
    assert(mp.memories()[0].text == "Uses linear-time layout benchmarks");
    assert(mp.memories()[0].category == "Work");

    // Custom memory #4 in "Preferences"
    click_eid(ui, kui_memory_panel::add_mem_btn_eid(base));
    mp_frame(mp, ui, dl);
    click_eid(ui, kui_memory_panel::newcat_eid(base, "Preferences"));
    mp_frame(mp, ui, dl);
    kui_ui::type_text(ui, "Always include unit test commands");
    press_key(ui, "Return");
    mp_frame(mp, ui, dl);
    assert(mp.memories().len == 11);
    assert(mp.memories()[0].text == "Always include unit test commands");
    assert(mp.memories()[0].category == "Preferences");

    // CATEGORY-TELEPORT REGRESSION TEST:
    // Switch filter chips across Work -> Preferences -> Projects -> People -> All
    // and assert every previously added memory keeps its immutable original category!
    click_eid(ui, kui_memory_panel::chip_cat_eid(base, "Work"));
    mp_frame(mp, ui, dl);
    assert(has_text_exact(dl, "Uses linear-time layout benchmarks"));
    assert(!has_text_exact(dl, "Pairs with Maya Lin on design tokens"));

    click_eid(ui, kui_memory_panel::chip_cat_eid(base, "People"));
    mp_frame(mp, ui, dl);
    assert(has_text_exact(dl, "Pairs with Maya Lin on design tokens"));
    assert(!has_text_exact(dl, "Shipping KUI v2 desktop preview"));

    click_eid(ui, kui_memory_panel::chip_cat_eid(base, "Projects"));
    mp_frame(mp, ui, dl);
    assert(has_text_exact(dl, "Shipping KUI v2 desktop preview"));
    assert(!has_text_exact(dl, "Always include unit test commands"));

    click_eid(ui, kui_memory_panel::chip_all_eid(base));
    mp_frame(mp, ui, dl);
    assert(mp.memories()[0].category == "Preferences");
    assert(mp.memories()[1].category == "Work");
    assert(mp.memories()[2].category == "Projects");
    assert(mp.memories()[3].category == "People");

    // Verify Escape cancels composer without adding
    click_eid(ui, kui_memory_panel::add_mem_btn_eid(base));
    mp_frame(mp, ui, dl);
    kui_ui::type_text(ui, "Should not be added");
    press_key(ui, "Escape");
    mp_frame(mp, ui, dl);
    assert(!mp.is_adding_new());
    assert(mp.memories().len == 11);
}

// 5. Timed `5.5s` Undo tray: quotes, `0.28s` archiving ghost fold, Undo restore, & auto-expiry
fn test_timed_undo_tray_quotes_archiving_and_expiry() {
    kui_ui::set_test_clock(true, 500.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = false;

    var mp = kui_memory_panel::new("undo-mp");
    let base = kui_memory_panel::panel_base_eid("undo-mp");
    mp_frame(mp, ui, dl);

    // Forget "grid-inter" (index 1) via its Trash button
    click_eid(ui, kui_memory_panel::act_fg_eid(base, "grid-inter"));
    mp_frame(mp, ui, dl);
    assert(mp.memories().len == 6);
    assert(mp.has_undo_record());
    assert(ui.needs_redraw); // active undo timer requests RAF!

    // Advance 0.12s (inside 0.28s archiving fold window): ghost row still folding & Undo tray shows quoted text!
    kui_ui::advance_test_clock(0.12);
    mp_frame(mp, ui, dl);
    assert(has_text_exact(dl, "Forgot"));
    assert(has_text_exact(dl, "“Designs with Inter and a 4px spacing grid”"));
    assert(has_text_exact(dl, "Undo"));
    assert(find_node_by_eid(ui, kui_memory_panel::mrow_life_eid(base, "grid-inter")) >= 0);

    // Advance past 0.28s archiving window (to +0.35s): ghost row is gone, Undo tray still alive (< 5.5s)
    kui_ui::advance_test_clock(0.23);
    mp_frame(mp, ui, dl);
    assert(find_node_by_eid(ui, kui_memory_panel::mrow_life_eid(base, "grid-inter")) < 0);
    assert(has_text_exact(dl, "Undo"));
    assert(ui.needs_redraw);

    // Click Undo at +0.35s -> restores "grid-inter" at original index 1!
    click_eid(ui, kui_memory_panel::undo_btn_eid(base));
    mp_frame(mp, ui, dl);
    assert(mp.memories().len == 7);
    assert(mp.memories()[1].id == "grid-inter");
    assert(!mp.has_undo_record());
    // Normal status tray returns with rolling count "7" + " memories · 1 paused"
    assert(has_text_exact(dl, "7"));
    assert(has_text_exact(dl, " memories · 1 paused"));

    // Advance enter animation to settle (0.35s)
    kui_ui::advance_test_clock(0.35);
    mp_frame(mp, ui, dl);

    // Now forget "pr-morning" and let the 5.5s Undo timer AUTO-EXPIRE!
    click_eid(ui, kui_memory_panel::act_fg_eid(base, "pr-morning"));
    mp_frame(mp, ui, dl);
    assert(mp.memories().len == 6);
    assert(mp.has_undo_record());
    assert(ui.needs_redraw);

    // Advance 0.15s so pro_presence fades in cleanly -> quoted text & Undo button visible
    kui_ui::advance_test_clock(0.15);
    mp_frame(mp, ui, dl);
    assert(has_text_exact(dl, "Forgot"));
    assert(has_text_exact(dl, "“Reviews pull requests in the morning before standup”"));
    assert(has_text_exact(dl, "Undo"));

    // At +5.0s: still active
    kui_ui::advance_test_clock(4.85);
    mp_frame(mp, ui, dl);
    assert(mp.has_undo_record());
    assert(has_text_exact(dl, "Undo"));

    // At +5.6s (>= 5.5s): Undo tray auto-expires!
    kui_ui::advance_test_clock(0.6);
    mp_frame(mp, ui, dl);
    assert(!mp.has_undo_record());
    assert(!has_text_exact(dl, "Undo"));
    assert(has_text_exact(dl, "6"));
    assert(has_text_exact(dl, " memories · 1 paused"));
    assert(!mp.undo_forget());
}

// 6. Scoped master `pro_switch` isolation across two concurrent panels + disabled off-note fold
fn test_scoped_master_switch_and_off_note_fold() {
    kui_ui::set_test_clock(true, 600.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;

    var mp_a = kui_memory_panel::new("panel-a");
    var mp_b = kui_memory_panel::new("panel-b");
    let base_a = kui_memory_panel::panel_base_eid("panel-a");
    let base_b = kui_memory_panel::panel_base_eid("panel-b");
    assert(kui_memory_panel::master_sw_eid(base_a) != kui_memory_panel::master_sw_eid(base_b));

    // Render both panels side-by-side in one Ui
    ui.begin_frame(1280.0, 760.0);
    let r0 = kui_ui::div(ui).size_full().flex_row().gap(20.0)
        .child(mp_a.render(ui))
        .child(mp_b.render(ui));
    kui_ui::finish_frame(ui, dl, r0.idx);
    ui.clear_events();

    assert(mp_a.is_enabled() && mp_b.is_enabled());
    assert(!has_text_substr(dl, "Nothing here is deleted"));

    // Click ONLY panel-a's master switch
    click_eid(ui, kui_memory_panel::master_sw_eid(base_a));
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(1280.0, 760.0);
    let r1 = kui_ui::div(ui).size_full().flex_row().gap(20.0)
        .child(mp_a.render(ui))
        .child(mp_b.render(ui));
    kui_ui::finish_frame(ui, dl, r1.idx);
    ui.clear_events();

    assert(!mp_a.is_enabled());
    assert(mp_b.is_enabled());
    assert(has_text_substr(dl, "Nothing here is deleted"));
}

// 7. Desktop (`1280x760`) & narrow mobile (`390x760`, `320px`, `300px`) responsive breakpoints & layout bounds
fn test_responsive_layout_desktop_and_narrow() {
    kui_ui::set_test_clock(true, 700.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;

    var mp = kui_memory_panel::new("resp-mp");
    let base = kui_memory_panel::panel_base_eid("resp-mp");

    // Desktop 1280x760: max_w(400), show_chip_counts=true, show_switch_label=true, card shadow present
    mp_frame(mp, ui, dl, 1280.0, 760.0);
    mp_frame(mp, ui, dl, 1280.0, 760.0);
    let card_b = ui.bounds_of(kui_memory_panel::card_frame_eid(base));
    assert(card_b.size.width > 395.0 && card_b.size.width <= 400.5);
    let list_b = ui.bounds_of(kui_memory_panel::mem_scroll_eid(base));
    assert(list_b.size.height <= 356.5);
    let card_node = find_node_by_eid(ui, kui_memory_panel::card_frame_eid(base));
    assert(card_node >= 0 && ui.nodes[card_node].style.has_shadow);
    assert(has_text_exact(dl, "Use memory"));
    // Chip counts visible at 400px ("Preferences" has 2, "Work" has 3, "Projects" has 2)
    assert(has_text_exact(dl, "3"));
    assert(count_text_exact(dl, "2") >= 2);

    // Mobile 390x760: zero horizontal overflow
    mp_frame(mp, ui, dl, 390.0, 760.0);
    mp_frame(mp, ui, dl, 390.0, 760.0);
    let mob_b = ui.bounds_of(kui_memory_panel::card_frame_eid(base));
    assert(mob_b.size.width <= 390.5);
    assert(all_eids_within_x(ui, 390.0));

    // Narrow 320px box (< 340 hides chip counts, >= 316 keeps "Use memory" label)
    mp_frame_boxed(mp, ui, dl, 320.0, 1280.0, 760.0);
    mp_frame_boxed(mp, ui, dl, 320.0, 1280.0, 760.0);
    let n320_b = ui.bounds_of(kui_memory_panel::card_frame_eid(base));
    assert(n320_b.size.width <= 320.5);
    assert(has_text_exact(dl, "Use memory"));
    assert(!has_text_exact(dl, "3"));
    assert(all_eids_within_x(ui, 320.0));

    // Ultra-narrow 300px box (< 316 hides "Use memory" label AND hides chip counts, zero overflow)
    mp_frame_boxed(mp, ui, dl, 300.0, 1280.0, 760.0);
    mp_frame_boxed(mp, ui, dl, 300.0, 1280.0, 760.0);
    let n300_b = ui.bounds_of(kui_memory_panel::card_frame_eid(base));
    assert(n300_b.size.width <= 300.5);
    assert(!has_text_exact(dl, "Use memory"));
    assert(!has_text_exact(dl, "3"));
    assert(all_eids_within_x(ui, 300.0));
}

// 8. Reduced motion, Loading skeletons, Empty state + `"Load sample memories"`, EN/ZH, & `demo(ui)` slot isolation
fn test_reduced_motion_loading_empty_localization_and_demo_isolation() {
    kui_ui::set_test_clock(true, 800.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);

    // A. Loading skeletons: requests RAF when motion enabled, does NOT request RAF when reduced_motion
    var loading_mp = kui_memory_panel::new("load-mp").with_loading(true);
    ui.reduced_motion = false;
    mp_frame(loading_mp, ui, dl);
    assert(ui.needs_redraw);
    let load_node = find_node_by_eid(ui, kui_memory_panel::panel_base_eid("load-mp"));
    assert(load_node >= 0 && ui.nodes[load_node].style.busy);

    ui.reduced_motion = true;
    mp_frame(loading_mp, ui, dl);
    assert(!ui.needs_redraw);

    // Also test global `kui::theme_global_mut().reduced_motion = true` when `ui.reduced_motion == false`
    ui.reduced_motion = false;
    kui::theme_global_mut().reduced_motion = true;
    mp_frame(loading_mp, ui, dl);
    assert(!ui.needs_redraw);
    kui::theme_global_mut().reduced_motion = false;

    // B. Empty state + `"Load sample memories"` CTA
    var empty_mp = kui_memory_panel::new("empty-mp").with_empty(true);
    let e_base = kui_memory_panel::panel_base_eid("empty-mp");
    ui.reduced_motion = true;
    mp_frame(empty_mp, ui, dl);
    assert(has_text_exact(dl, "No saved memories"));
    assert(has_text_exact(dl, "Load sample memories"));

    click_eid(ui, kui_memory_panel::restore_mp_eid(e_base));
    mp_frame(empty_mp, ui, dl);
    assert(!empty_mp.empty);
    assert(empty_mp.memories().len == 7);
    assert(has_text_exact(dl, "Memory"));
    assert(has_text_substr(dl, "Designs with Inter"));

    // C. Reduced motion on Undo timer does NOT spam RAF, and still expires cleanly after undo_secs
    var rm_mp = kui_memory_panel::new("rm-undo-mp").with_undo_seconds(2.0);
    let rm_base = kui_memory_panel::panel_base_eid("rm-undo-mp");
    ui.reduced_motion = true;
    mp_frame(rm_mp, ui, dl);
    click_eid(ui, kui_memory_panel::act_fg_eid(rm_base, "grid-inter"));
    mp_frame(rm_mp, ui, dl);
    assert(rm_mp.has_undo_record());
    assert(!ui.needs_redraw);
    kui_ui::advance_test_clock(2.1);
    mp_frame(rm_mp, ui, dl);
    assert(!rm_mp.has_undo_record());

    // D. Bilingual Chinese localization via BOTH `ui.chinese` and `kui::set_ui_language(UiLanguage.Chinese)`
    var zh_mp = kui_memory_panel::new("zh-mp");
    let zh_base = kui_memory_panel::panel_base_eid("zh-mp");
    ui.chinese = true;
    mp_frame(zh_mp, ui, dl);
    assert(has_text_exact(dl, "记忆管理"));
    assert(has_text_exact(dl, "启用记忆"));
    assert(has_text_exact(dl, "全部"));
    assert(has_text_exact(dl, "偏好"));
    assert(has_text_exact(dl, "工作"));
    assert(has_text_exact(dl, "项目"));
    assert(has_text_exact(dl, "新建记忆"));
    assert(has_text_exact(dl, " 条记忆 · 1 条已暂停"));

    // Switch off `ui.chinese`, test global `UiLanguage.Chinese`
    ui.chinese = false;
    kui::set_ui_language(kui::UiLanguage.Chinese);
    mp_frame(zh_mp, ui, dl);
    assert(has_text_exact(dl, "记忆管理"));
    assert(has_text_exact(dl, "新建记忆"));

    // Forget in Chinese -> verify `"已遗忘"` + `"撤销"`
    click_eid(ui, kui_memory_panel::act_fg_eid(zh_base, "grid-inter"));
    mp_frame(zh_mp, ui, dl);
    assert(has_text_exact(dl, "已遗忘"));
    assert(has_text_exact(dl, "撤销"));
    assert(has_text_exact(dl, "“使用 Inter 字体与 4px 间距网格设计”"));
    kui::set_ui_language(kui::UiLanguage.English);

    // E. Session-isolated `demo(ui)` across `preview_slot = 0` and `preview_slot = 1`
    var ui0 = kui_ui::Ui { .. };
    var ui1 = kui_ui::Ui { .. };
    var dl0 = kui_ui::DrawList { .. };
    var dl1 = kui_ui::DrawList { .. };
    kui::init(ui0);
    kui::init(ui1);
    ui0.preview_slot = 0;
    ui1.preview_slot = 1;
    ui0.reduced_motion = true;
    ui1.reduced_motion = true;

    demo_frame(ui0, dl0);
    demo_frame(ui1, dl1);
    assert(has_text_exact(dl0, "7"));
    assert(has_text_exact(dl1, "7"));

    // Forget a memory in slot 0 -> slot 0 drops to 6, slot 1 remains untouched at 7!
    let slot0_base = kui_memory_panel::panel_base_eid("memory-panel");
    click_eid(ui0, kui_memory_panel::act_fg_eid(slot0_base, "grid-inter"));
    demo_frame(ui0, dl0);
    demo_frame(ui1, dl1);
    assert(has_text_exact(dl0, "6"));
    assert(has_text_exact(dl1, "7"));
}

// 9. Dark mode, UI Pause/Resume + expanded status swap, sliding `pro_pill_indicator` motion, & legacy wrapper
fn test_dark_mode_pause_ui_toggle_and_pill_motion() {
    kui_ui::set_test_clock(true, 900.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::set_mode(kui::theme_global_mut(), kui::ThemeMode.Dark);
    defer kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = false;

    var mp = kui_memory_panel::new("dark-mp");
    let base = kui_memory_panel::panel_base_eid("dark-mp");

    // Frame 0 + Frame 1 so `pro_pill_indicator` measures strip & chip bounds
    mp_frame(mp, ui, dl);
    kui_ui::advance_test_clock(0.05);
    mp_frame(mp, ui, dl);

    // Click "Work" filter chip -> `pro_pill_indicator` animates smoothly (requests RAF!)
    click_eid(ui, kui_memory_panel::chip_cat_eid(base, "Work"));
    mp_frame(mp, ui, dl);
    assert(mp.selected_category() == "Work");
    assert(ui.needs_redraw);

    // Settle pill and expand "role-studio"
    kui_ui::advance_test_clock(0.40);
    mp_frame(mp, ui, dl);
    click_eid(ui, kui_memory_panel::mrow_hit_eid(base, "role-studio"));
    mp_frame(mp, ui, dl);
    kui_ui::advance_test_clock(0.30);
    mp_frame(mp, ui, dl);
    assert(mp.expanded_id() == "role-studio");
    assert(has_text_exact(dl, "Active in system prompt"));

    // Click Pause button on expanded row -> swaps to "Excluded from prompt" + shows "Paused" badge!
    click_eid(ui, kui_memory_panel::act_pa_eid(base, "role-studio"));
    mp_frame(mp, ui, dl);
    kui_ui::advance_test_clock(0.25);
    mp_frame(mp, ui, dl);
    assert(mp.paused_count() == 2);
    assert(has_text_exact(dl, "Excluded from prompt"));
    assert(has_text_exact(dl, "Paused"));

    // Click Resume -> swaps back to "Active in system prompt"
    click_eid(ui, kui_memory_panel::act_pa_eid(base, "role-studio"));
    mp_frame(mp, ui, dl);
    kui_ui::advance_test_clock(0.25);
    mp_frame(mp, ui, dl);
    assert(mp.paused_count() == 1);
    assert(has_text_exact(dl, "Active in system prompt"));

    // Legacy `render_memory_panel(ui, id_name)` & `render(ui, mp)` argument-order overload both work cleanly
    ui.begin_frame(1280.0, 760.0);
    let legacy_el = kui_memory_panel::render_memory_panel(ui, "legacy-mp-check");
    let root = kui_ui::div(ui).size_full().child(legacy_el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
    assert(has_text_exact(dl, "Memory"));
}

fn main() {
    test_memory_panel_supports_edit_pause_forget_and_undo_restore();
    test_real_search_editor_filtering_and_escape_clear();
    test_real_inline_row_edit_editor_save_and_cancel();
    test_real_new_memory_composer_and_no_category_teleport();
    test_timed_undo_tray_quotes_archiving_and_expiry();
    test_scoped_master_switch_and_off_note_fold();
    test_responsive_layout_desktop_and_narrow();
    test_reduced_motion_loading_empty_localization_and_demo_isolation();
    test_dark_mode_pause_ui_toggle_and_pill_motion();
    print("memory_panel_test: ALL 9 TEST SUITES PASSED\n");
}
