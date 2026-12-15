// Comprehensive parity test suite for Batch 9B (9 components):
// dialog, popover, tabs, combobox, select, resizable-panels, empty-state, checkbox, multi-select.
// Verifies desktop + mobile + Dark ZH layout, reduced motion (`ui.reduced_motion`),
// ARIA semantics, and real keyboard/pointer interactions ported from Rust KUI tests.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.dialog;
import kui.components.popover;
import kui.components.tabs;
import kui.components.combobox;
import kui.components.select;
import kui.components.resizable_panels;
import kui.components.empty_state;
import kui.components.checkbox;
import kui.components.multi_select;

fn click_at(ui: kui_ui::Ui&, x: f32, y: f32) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x, y: y, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: x, y: y, button: 1, clicks: 1, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: x, y: y, button: 1, clicks: 1, .. }, "");
}

fn find_sem_idx(id: u64) -> i64 {
    let target = id as i64;
    var i: i64 = 0;
    while i < kui_ui::kg_semantics.nodes.len {
        if kui_ui::kg_semantics.nodes[i].id == target { return i; }
        i += 1;
    }
    -1
}

fn find_quad_at(dl: const kui_ui::DrawList&, b: kui_ui::Bounds) -> kui_ui::QuadCmd, bool {
    var i: i64 = 0;
    while i < dl.quads.len {
        let q = dl.quads[i];
        if abs(q.rect.origin.x - b.origin.x) < 1.0
            && abs(q.rect.origin.y - b.origin.y) < 1.0
            && abs(q.rect.size.width - b.size.width) < 1.0
            && abs(q.rect.size.height - b.size.height) < 1.0
        {
            return q, true;
        }
        i += 1;
    }
    return kui_ui::QuadCmd { .. }, false;
}

// ============================================================================
// 1. Dialog — Modal focus trap, 440px bordered header + Close, scrim, restore
// ============================================================================
fn test_dialog_modal_focus_trap_scrim_and_restore() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);
    kui::init(ui);
    kui_ui::set_test_clock(true, 10.0);

    var dlg = kui_dialog::new("review", "Review changes", "Publish workspace")
        .with_description("Your team will see these changes immediately.")
        .with_cancel("Keep editing")
        .with_confirm("Publish now");
    var last_ev = kui_dialog::SurfaceEvent.None;

    let trig_id = kui_dialog::trigger_id("review");
    let panel_id = kui_dialog::panel_id("review");
    let dismiss_id = kui_dialog::dismiss_id("review");
    let cancel_id = kui_dialog::cancel_id("review");
    let accept_id = kui_dialog::accept_id("review");
    let backdrop_id = kui_dialog::backdrop_id("review");
    let body_btn_id = kui_ui::eid_hash("dlg-body-link");

    fn render_modal(u: kui_ui::Ui&) -> kui_ui::El {
        let body_el = kui_ui::div(u)
            .id_u64(body_btn_id)
            .role(kgpui::Role.Button)
            .aria_label("Inspect diff")
            .tab_index(0)
            .h(32.0)
            .px_pad(10.0)
            .flex_row()
            .items_center()
            .text("Inspect diff");
        let dlg_el, ev = dlg.render_with_body(u, body_el);
        last_ev = ev;
        kui_ui::div(u)
            .size_full()
            .flex_col()
            .items_center()
            .justify_center()
            .gap(12.0)
            .child(kui_ui::div(u).id("outside-btn").role(kgpui::Role.Button).tab_index(0).h(32.0).px_pad(8.0).text("Outside"))
            .child(dlg_el)
    }

    // Initial closed render: 34px trigger, dialog hidden
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_modal);
    assert(!dlg.is_open());
    assert(abs(ui.bounds_of(trig_id).size.height - 34.0) < 0.5);
    assert(!kui_ui::drawlist_has_text(dl, "Publish workspace"));

    // Click trigger -> opens modal, emits Opened, focuses dismiss (×) button
    assert(kui_ui::click_eid(ui, trig_id));
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_modal);
    assert(dlg.is_open() && last_ev == kui_dialog::SurfaceEvent.Opened);
    assert(ui.is_focused(dismiss_id));

    kui_ui::advance_test_clock(0.60);
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_modal);
    assert(abs(ui.bounds_of(panel_id).size.width - 440.0) < 1.0);
    assert(abs(ui.bounds_of(backdrop_id).size.width - 760.0) < 1.0);
    assert(abs(ui.bounds_of(backdrop_id).size.height - 520.0) < 1.0);
    assert(kui_ui::find_node_by_aria_label(ui, "Close") >= 0);

    // Focus trap: Shift+Tab from first (dismiss) wraps to last (accept); Tab cycles inside modal only
    kui_ui::press_key(ui, "Tab", true);
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_modal);
    assert(ui.is_focused(accept_id));

    kui_ui::press_key(ui, "Tab", false);
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_modal);
    assert(ui.is_focused(dismiss_id));

    kui_ui::press_key(ui, "Tab", false);
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_modal);
    assert(ui.is_focused(body_btn_id));

    kui_ui::press_key(ui, "Tab", false);
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_modal);
    assert(ui.is_focused(cancel_id));

    kui_ui::press_key(ui, "Tab", false);
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_modal);
    assert(ui.is_focused(accept_id));

    // Escape closes modal & restores focus to trigger
    kui_ui::press_key(ui, "Escape");
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_modal);
    assert(!dlg.is_open() && last_ev == kui_dialog::SurfaceEvent.Closed);
    assert(ui.is_focused(trig_id));

    // Reduced motion (`ui.reduced_motion` only): open & confirm settle immediately with zero clock advance
    kui_ui::advance_test_clock(0.60);
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_modal);
    ui.reduced_motion = true;
    assert(kui_ui::click_eid(ui, trig_id));
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_modal);
    assert(dlg.is_open() && abs(ui.bounds_of(panel_id).size.width - 440.0) < 1.0);
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_modal);
    assert(!ui.needs_redraw);
    assert(kui_ui::click_eid(ui, accept_id));
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_modal);
    assert(!dlg.is_open() && last_ev == kui_dialog::SurfaceEvent.Confirmed && !kui_ui::drawlist_has_text(dl, "Publish workspace"));
    assert(ui.is_focused(trig_id));
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_modal);
    assert(!ui.needs_redraw);

    // Desktop + Mobile + Dark ZH demo checks
    var dui = kui_ui::Ui { .. };
    var ddl = kui_ui::DrawList { .. };
    kui::init(dui);
    fn render_dlg_demo(u: kui_ui::Ui&) -> kui_ui::El {
        kui_ui::div(u).size_full().flex_col().items_center().justify_center().child(kui_dialog::demo(u))
    }
    kui_ui::step_frame(dui, ddl, 760.0, 520.0, render_dlg_demo);
    assert(kui_ui::drawlist_has_text(ddl, "Review changes"));

    // Mobile 320px: trigger and opened modal both stay within 320px viewport
    assert(kui_ui::click_eid(dui, trig_id));
    kui_ui::step_frame(dui, ddl, 320.0, 568.0, render_dlg_demo);
    kui_ui::advance_test_clock(0.60);
    kui_ui::step_frame(dui, ddl, 320.0, 568.0, render_dlg_demo);
    let mob_panel = dui.bounds_of(panel_id);
    assert(mob_panel.size.width <= 289.0 && mob_panel.origin.x >= 0.0);

    // Dark ZH
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::sync_theme_to_ui(dui);
    dui.chinese = true;
    kui_ui::step_frame(dui, ddl, 760.0, 520.0, render_dlg_demo);
    assert(kui_ui::drawlist_has_text(ddl, "发布工作区") && kui_ui::find_node_by_aria_label(dui, "关闭") >= 0);

    kui::reset_theme();
    kui_ui::set_test_clock(false);
}

// ============================================================================
// 2. Popover — Anchored 256px card, outside click, auto-flip, keyboard reopen
// ============================================================================
fn test_popover_outside_click_auto_flip_and_focus_restore() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);
    kui::init(ui);
    kui_ui::set_test_clock(true, 20.0);

    // Default popover has no icon and no cancel button
    var bare = kui_popover::new("bare", "Info", "Title");
    assert(!bare.has_icon && bare.cancel_label.len == 0 && bare.confirm_label.len == 0);

    var pop = kui_popover::new("why", "Why this status?", "Ready for review")
        .with_icon(kui::Glyph.HelpCircle)
        .with_description("All required checks passed.")
        .with_cancel("Got it");
    var last_ev = kui_popover::SurfaceEvent.None;
    var top_offset: f32 = 30.0;

    let trig_id = kui_popover::trigger_id("why");
    let panel_id = kui_popover::panel_id("why");

    fn render_pop(u: kui_ui::Ui&) -> kui_ui::El {
        let el, ev = pop.render(u);
        last_ev = ev;
        kui_ui::div(u).size_full().flex_col().items_start().pl(40.0).pt(top_offset).child(el)
    }

    // Click trigger -> opens 256px card below trigger & focuses panel
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_pop);
    assert(kui_ui::click_eid(ui, trig_id));
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_pop);
    assert(pop.is_open() && last_ev == kui_popover::SurfaceEvent.Opened);
    assert(ui.is_focused(panel_id));

    kui_ui::advance_test_clock(0.60);
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_pop);
    let pb = ui.bounds_of(panel_id);
    assert(abs(pb.size.width - 256.0) < 1.0);
    assert(kui_ui::drawlist_has_text(dl, "Got it"));

    // Click outside dismisses & restores focus to trigger
    click_at(ui, 2.0, 500.0);
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_pop);
    assert(!pop.is_open() && last_ev == kui_popover::SurfaceEvent.Closed);
    assert(ui.is_focused(trig_id));

    // Reopen from keyboard Return on focused trigger, then Escape restores focus
    kui_ui::advance_test_clock(0.60);
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_pop);
    kui_ui::press_key(ui, "Return");
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_pop);
    assert(pop.is_open() && last_ev == kui_popover::SurfaceEvent.Opened);

    kui_ui::press_key(ui, "Escape");
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_pop);
    assert(!pop.is_open() && ui.is_focused(trig_id));

    // Near bottom of viewport -> auto-flips ABOVE trigger with reduced motion settling immediately (zero clock advance)
    kui_ui::advance_test_clock(0.60);
    ui.reduced_motion = true;
    top_offset = 440.0;
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_pop);
    assert(kui_ui::click_eid(ui, trig_id));
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_pop);
    assert(pop.is_open() && pop.surface.last_above && abs(ui.bounds_of(panel_id).size.width - 256.0) < 1.0);
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_pop);
    assert(ui.bounds_of(panel_id).bottom() <= ui.bounds_of(trig_id).origin.y);
    assert(!ui.needs_redraw);

    // Desktop + Mobile + Dark ZH demo checks
    var dui = kui_ui::Ui { .. };
    var ddl = kui_ui::DrawList { .. };
    kui::init(dui);
    fn render_pop_demo(u: kui_ui::Ui&) -> kui_ui::El {
        kui_ui::div(u).size_full().flex_col().items_center().justify_center().child(kui_popover::demo(u))
    }
    kui_ui::step_frame(dui, ddl, 760.0, 520.0, render_pop_demo);
    assert(kui_ui::drawlist_has_text(ddl, "Why this status?"));
    assert(kui_ui::click_eid(dui, trig_id));
    kui_ui::step_frame(dui, ddl, 320.0, 568.0, render_pop_demo);
    kui_ui::advance_test_clock(0.60);
    kui_ui::step_frame(dui, ddl, 320.0, 568.0, render_pop_demo);
    assert(dui.bounds_of(panel_id).size.width <= 257.0);

    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::sync_theme_to_ui(dui);
    dui.chinese = true;
    kui_ui::step_frame(dui, ddl, 760.0, 520.0, render_pop_demo);
    assert(kui_ui::drawlist_has_text(ddl, "可供评审") && kui_ui::drawlist_has_text(ddl, "知道了"));

    kui::reset_theme();
    kui_ui::set_test_clock(false);
}

// ============================================================================
// 3. Tabs — Keyboard focus movement, preserved editor draft/selection, chevrons
// ============================================================================
fn test_tabs_keyboard_focus_overflow_chevrons_and_preserved_editor_state() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);
    kui::init(ui);
    kui_ui::set_test_clock(true, 30.0);

    var tabs = kui_tabs::new("doc-tabs", "Document tabs", 0);
    var ed = kui::editor_new("draft-ed", kui::InputMode.Single, "Write here");
    var last_changed = false;
    var last_val: u8[..64] = [];

    fn render_doc_tabs(u: kui_ui::Ui&) -> kui_ui::El {
        let p = kui::paint_get();
        if tabs.selected == 0 {
            let _ = ed.handle_input(u);
        }
        let ed_el = kui::input_line(u, ed, "Write here", 14.0, 36.0, p.ink, p.faint, p.focus.opacity(0.2));
        let pages: kui_tabs::TabPage[3] = [
            kui_tabs::tab_page("edit", "Edit").with_body(ed_el),
            kui_tabs::tab_page("preview", "Preview", "Preview body"),
            kui_tabs::tab_page("locked", "Locked", "Disabled").with_disabled(true),
        ];
        let el, ev = tabs.render(u, pages);
        last_changed = ev.changed;
        last_val.resize(0);
        if ev.value.len > 0 { last_val.append(ev.value); }
        kui_ui::div(u).size_full().flex_col().items_center().p(16.0).child(el)
    }

    let edit_tid = kui_tabs::tab_id("doc-tabs", "edit");
    let preview_tid = kui_tabs::tab_id("doc-tabs", "preview");

    // 1. Mount editor in tab 0, type "draft", preserve select_all & cursor across tab switch
    kui_ui::step_frame(ui, dl, 600.0, 300.0, render_doc_tabs);
    ui.set_focus(ed.id, true);
    kui_ui::type_text(ui, "draft");
    kui_ui::step_frame(ui, dl, 600.0, 300.0, render_doc_tabs);
    assert(ed.text_value() == "draft");
    ed.cursor = 5;
    ed.select_all = true;

    // 2. Click "Preview" -> value becomes "preview"
    assert(kui_ui::click_eid(ui, preview_tid));
    kui_ui::step_frame(ui, dl, 600.0, 300.0, render_doc_tabs);
    assert(last_changed && last_val[..] == "preview");
    assert(ui.is_focused(preview_tid));

    // 3. Press Left arrow -> moves BOTH selection AND visible focus back to "edit" (skipping disabled "locked")
    kui_ui::press_key(ui, "Left");
    kui_ui::step_frame(ui, dl, 600.0, 300.0, render_doc_tabs);
    assert(last_changed && last_val[..] == "edit");
    assert(ui.is_focus_visible(edit_tid));

    // 4. Focus editor and type "drawn" -> replaces preserved select_all selection -> "drawn"!
    assert(ed.text_value() == "draft" && ed.select_all);
    ui.set_focus(ed.id, true);
    kui_ui::type_text(ui, "drawn");
    kui_ui::step_frame(ui, dl, 600.0, 300.0, render_doc_tabs);
    assert(ed.text_value() == "drawn");

    // 5. Overflow test: narrow 210px container -> rotated chevron buttons (non-tab-stop), scroll persists!
    var oui = kui_ui::Ui { .. };
    var odl = kui_ui::DrawList { .. };
    kui::init(oui);
    var otabs = kui_tabs::new("many-tabs", "Many views", 0);

    fn render_overflow_tabs(u: kui_ui::Ui&) -> kui_ui::El {
        let pages: kui_tabs::TabPage[5] = [
            kui_tabs::tab_page("t0", "Overview", "0"),
            kui_tabs::tab_page("t1", "Activity", "1"),
            kui_tabs::tab_page("t2", "Settings", "2"),
            kui_tabs::tab_page("t3", "Security", "3"),
            kui_tabs::tab_page("t4", "Billing", "4"),
        ];
        let el, _ = otabs.render(u, pages);
        kui_ui::div(u).w(210.0).h(200.0).flex_col().child(el)
    }

    let r_edge = kui_tabs::right_edge_id("many-tabs");
    let l_edge = kui_tabs::left_edge_id("many-tabs");
    kui_ui::step_frame(oui, odl, 400.0, 200.0, render_overflow_tabs);
    kui_ui::step_frame(oui, odl, 400.0, 200.0, render_overflow_tabs);
    let r_ni = kui_ui::find_node_by_aria_label(oui, "Scroll right");
    assert(r_ni >= 0 && oui.nodes[r_ni].style.tab_index == -1);
    assert(odl.vertices.len > 0); // rotated chevron canvas vertices!

    // Click right scroll arrow -> scrolls right AND stays scrolled on subsequent frames!
    assert(kui_ui::click_eid(oui, r_edge));
    kui_ui::step_frame(oui, odl, 400.0, 200.0, render_overflow_tabs);
    let scrolled_x = otabs.scroll_x;
    assert(scrolled_x > 50.0);
    kui_ui::step_frame(oui, odl, 400.0, 200.0, render_overflow_tabs);
    assert(abs(otabs.scroll_x - scrolled_x) < 1.0);
    assert(kui_ui::find_node_by_aria_label(oui, "Scroll left") >= 0);
    let _ = l_edge;

    // 6. Reduced motion settles tab switch immediately with zero clock advance
    ui.reduced_motion = true;
    ui.set_focus(edit_tid, true);
    kui_ui::press_key(ui, "Right");
    kui_ui::step_frame(ui, dl, 600.0, 300.0, render_doc_tabs);
    assert(last_val[..] == "preview");
    kui_ui::step_frame(ui, dl, 600.0, 300.0, render_doc_tabs);
    assert(!ui.needs_redraw);

    // 7. Desktop + Mobile + Dark ZH demo checks
    var dui = kui_ui::Ui { .. };
    var ddl = kui_ui::DrawList { .. };
    kui::init(dui);
    fn render_tabs_demo(u: kui_ui::Ui&) -> kui_ui::El {
        kui_ui::div(u).size_full().flex_col().items_center().justify_center().child(kui_tabs::demo(u))
    }
    kui_ui::step_frame(dui, ddl, 760.0, 520.0, render_tabs_demo);
    assert(kui_ui::drawlist_has_text(ddl, "Overview"));
    kui_ui::step_frame(dui, ddl, 320.0, 568.0, render_tabs_demo);
    assert(dui.bounds_of(kui_tabs::strip_id("views")).size.width <= 289.0);
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::sync_theme_to_ui(dui);
    dui.chinese = true;
    kui_ui::step_frame(dui, ddl, 760.0, 520.0, render_tabs_demo);
    assert(kui_ui::drawlist_has_text(ddl, "概览") && kui_ui::drawlist_has_text(ddl, "动态"));

    kui::reset_theme();
    kui_ui::set_test_clock(false);
}

// ============================================================================
// 4. Combobox — Keyword & Chinese search, Escape restore, Clear, disabled skip
// ============================================================================
fn test_combobox_keyword_chinese_search_clear_and_escape_restore() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);
    kui::init(ui);
    kui_ui::set_test_clock(true, 40.0);

    let options: kui::PickerOption[3] = [
        kui::picker_option("fast", "Swift").with_keywords("quick"),
        kui::picker_option("offline", "Offline").with_disabled(true),
        kui::picker_option("deep", "Reasoning").with_keywords("think 推理"),
    ];
    var cb = kui_combobox::new("model", "Model").with_value(options, "fast");
    var last_changed = false;
    var last_has_val = false;
    var last_val: u8[..64] = [];

    let trig_id = kui_combobox::trigger_id("model");
    let ed_id = kui_combobox::editor_id("model");
    let clear_id = kui_combobox::clear_id("model");

    fn render_cb(u: kui_ui::Ui&) -> kui_ui::El {
        let el, ev = cb.render(u, options);
        last_changed = ev.changed;
        last_has_val = ev.has_value;
        last_val.resize(0);
        if ev.value.len > 0 { last_val.append(ev.value); }
        kui_ui::div(u).size_full().flex_col().items_start().p(24.0).child(kui_ui::div(u).w(320.0).child(el))
    }

    // Initial render
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_cb);
    let v0, ok0 = cb.value(options);
    assert(ok0 && v0 == "fast" && !cb.is_open());

    // Click trigger -> opens popup & focuses editor
    assert(kui_ui::click_eid(ui, trig_id));
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_cb);
    assert(cb.is_open() && ui.is_focused(ed_id));

    // Type English keyword "think" -> filters to "Reasoning" and hides "Swift"
    kui_ui::type_text(ui, "think");
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_cb);
    kui_ui::advance_test_clock(0.40);
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_cb);
    assert(kui_ui::drawlist_has_text(dl, "Reasoning"));
    assert(!kui_ui::drawlist_has_text(dl, "Swift"));

    // Escape cancels search, restores value "fast", and keeps editor focused
    kui_ui::press_key(ui, "Escape");
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_cb);
    let v1, ok1 = cb.value(options);
    assert(!cb.is_open() && ok1 && v1 == "fast" && ui.is_focused(ed_id));

    // Type Chinese keyword "推理" while focused -> reopens & filters to "Reasoning"
    kui_ui::type_text(ui, "推理");
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_cb);
    assert(cb.is_open() && kui_ui::drawlist_has_text(dl, "Reasoning"));

    // Down + Return commits "deep"
    kui_ui::press_key(ui, "Down");
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_cb);
    kui_ui::press_key(ui, "Return");
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_cb);
    let v2, ok2 = cb.value(options);
    assert(!cb.is_open() && ok2 && v2 == "deep" && last_changed && last_val[..] == "deep");

    // Clear button clears selection
    assert(kui_ui::click_eid(ui, clear_id));
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_cb);
    let _, ok3 = cb.value(options);
    assert(!ok3 && last_changed && !last_has_val);

    // Reduced motion + outside click settles immediately with zero clock advance
    ui.reduced_motion = true;
    click_at(ui, 700.0, 480.0);
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_cb);
    assert(!cb.is_open());
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_cb);
    assert(!ui.needs_redraw);

    // Desktop + Mobile + Dark ZH demo checks
    var dui = kui_ui::Ui { .. };
    var ddl = kui_ui::DrawList { .. };
    kui::init(dui);
    fn render_cb_demo(u: kui_ui::Ui&) -> kui_ui::El {
        kui_ui::div(u).size_full().flex_col().items_center().justify_center().child(kui_combobox::demo(u))
    }
    kui_ui::step_frame(dui, ddl, 760.0, 520.0, render_cb_demo);
    assert(kui_ui::drawlist_has_text(ddl, "Owner") && kui_ui::drawlist_has_text(ddl, "Emma Collins"));
    kui_ui::step_frame(dui, ddl, 320.0, 568.0, render_cb_demo);
    assert(dui.bounds_of(kui_combobox::trigger_id("owner")).size.width <= 289.0);
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::sync_theme_to_ui(dui);
    dui.chinese = true;
    kui_ui::step_frame(dui, ddl, 760.0, 520.0, render_cb_demo);
    assert(kui_ui::drawlist_has_text(ddl, "负责人") && kui_ui::drawlist_has_text(ddl, "艾玛·柯林斯"));

    kui::reset_theme();
    kui_ui::set_test_clock(false);
}

// ============================================================================
// 5. Select — Skips disabled, single-press Space/Return, type-ahead, ARIA
// ============================================================================
fn test_select_skips_disabled_typeahead_outside_click_and_no_same_frame_bug() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);
    kui::init(ui);
    kui_ui::set_test_clock(true, 50.0);

    let options: kui::PickerOption[3] = [
        kui::picker_option("fast", "Swift"),
        kui::picker_option("offline", "Offline").with_disabled(true),
        kui::picker_option("deep", "Reasoning"),
    ];
    var sel = kui_select::new("engine", "Model")
        .with_description("Choose an inference engine.")
        .with_value(options, "fast");
    var last_changed = false;
    var last_val: u8[..64] = [];

    let trig_id = kui_select::trigger_id("engine");

    fn render_sel(u: kui_ui::Ui&) -> kui_ui::El {
        let el, ev = sel.render(u, options);
        last_changed = ev.changed;
        last_val.resize(0);
        if ev.value.len > 0 { last_val.append(ev.value); }
        kui_ui::div(u).size_full().flex_col().items_start().p(24.0).child(kui_ui::div(u).w(320.0).child(el))
    }

    // Initial render + ARIA value & description check
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_sel);
    let si = find_sem_idx(trig_id);
    assert(si >= 0);
    let sn = kui_ui::kg_semantics.nodes[si];
    assert(kui_ui::kg_semantics.bytes[sn.value..sn.end] == "Swift");
    assert(kui_ui::kg_semantics.bytes[sn.end..sn.help_end] == "Choose an inference engine.");

    // Focus trigger -> Space opens popup (NO same-frame close bug!) -> Down skips disabled "Offline" -> Return commits "deep"!
    ui.set_focus(trig_id, true);
    kui_ui::press_key(ui, "Space");
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_sel);
    assert(sel.is_open());

    kui_ui::press_key(ui, "Down");
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_sel);
    assert(sel.picker.active_row == 2); // skipped disabled index 1!

    kui_ui::press_key(ui, "Return");
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_sel);
    let v1, ok1 = sel.value(options);
    assert(!sel.is_open() && ok1 && v1 == "deep" && last_changed && last_val[..] == "deep");

    // Return on closed trigger opens WITHOUT committing on the same frame
    kui_ui::advance_test_clock(0.60);
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_sel);
    kui_ui::press_key(ui, "Return");
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_sel);
    assert(sel.is_open());

    // Outside click dismisses
    click_at(ui, 700.0, 480.0);
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_sel);
    assert(!sel.is_open());

    // Type-ahead on closed focused select ("s" -> "Swift") + reduced motion settles immediately
    ui.reduced_motion = true;
    ui.set_focus(trig_id, true);
    kui_ui::type_text(ui, "s");
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_sel);
    let v2, ok2 = sel.value(options);
    assert(ok2 && v2 == "fast");
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_sel);
    assert(!ui.needs_redraw);

    // Desktop + Mobile + Dark ZH demo checks
    var dui = kui_ui::Ui { .. };
    var ddl = kui_ui::DrawList { .. };
    kui::init(dui);
    fn render_sel_demo(u: kui_ui::Ui&) -> kui_ui::El {
        kui_ui::div(u).size_full().flex_col().items_center().justify_center().child(kui_select::demo(u))
    }
    kui_ui::step_frame(dui, ddl, 760.0, 520.0, render_sel_demo);
    assert(kui_ui::drawlist_has_text(ddl, "Team") && kui_ui::drawlist_has_text(ddl, "Design"));
    kui_ui::step_frame(dui, ddl, 320.0, 568.0, render_sel_demo);
    assert(dui.bounds_of(kui_select::trigger_id("team")).size.width <= 289.0);
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::sync_theme_to_ui(dui);
    dui.chinese = true;
    kui_ui::step_frame(dui, ddl, 760.0, 520.0, render_sel_demo);
    assert(kui_ui::drawlist_has_text(ddl, "团队") && kui_ui::drawlist_has_text(ddl, "设计"));

    kui::reset_theme();
    kui_ui::set_test_clock(false);
}

// ============================================================================
// 6. ResizablePanels — 2px math, drag, rubber-band snap-back, Enter collapse/restore, ARIA
// ============================================================================
fn test_resizable_panels_width_math_drag_rubber_band_enter_collapse_and_aria() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);
    kui::init(ui);
    kui_ui::set_test_clock(true, 60.0);

    var rp = kui_resizable_panels::new("ws-split", "Workspace layout");
    var last_ev = kui_resizable_panels::LayoutChanged {};
    var layout_emits: i64 = 0;
    var right_btn_hits: i64 = 0;

    let div0_id = kui_resizable_panels::divider_id("ws-split", 0);
    let pane0_id = kui_resizable_panels::pane_id("ws-split", 0);
    let pane1_id = kui_resizable_panels::pane_id("ws-split", 1);
    let pane2_id = kui_resizable_panels::pane_id("ws-split", 2);
    let edit_btn_id = kui_ui::eid_hash("pane-right-edit");

    fn render_rp(u: kui_ui::Ui&) -> kui_ui::El {
        if u.was_clicked(edit_btn_id) { right_btn_hits += 1; }
        let right_content = kui_ui::div(u).size_full().p(12.0).flex_col().child(
            kui_ui::div(u).id_u64(edit_btn_id).role(kgpui::Role.Button).tab_index(0).h(32.0).px_pad(10.0)
                .flex_row().items_center().text("Edit document")
        );
        let panes: kui_resizable_panels::Pane[3] = [
            kui_resizable_panels::pane("files", "Sidebar", 0.24).with_limits(80.0).with_collapsible(true),
            kui_resizable_panels::pane("main", "Content", 0.46).with_limits(120.0),
            kui_resizable_panels::pane("details", "Details", 0.30).with_limits(80.0).with_collapsible(true).with_content(right_content),
        ];
        let inner, ev = rp.render_panes(u, panes, 518.0);
        if ev.changed {
            layout_emits += 1;
            last_ev = ev;
        }
        kui_ui::div(u).size_full().flex_col().items_center().justify_center().child(
            kui_ui::div(u).w(522.0).h(320.0).p(1.0).border_1().border_color(kui::paint_get().line).child(inner)
        )
    }

    // 1. Exact 2px divider width math: pane0 + pane1 + pane2 + 2 dividers == 518.0!
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_rp);
    let w0 = ui.bounds_of(pane0_id).size.width;
    let w1 = ui.bounds_of(pane1_id).size.width;
    let w2 = ui.bounds_of(pane2_id).size.width;
    assert(abs((w0 + w1 + w2 + 2.0) - 518.0) < 0.5);

    // 2. Verify Splitter numeric ARIA attributes in official kgpui::Semantics
    let si = find_sem_idx(div0_id);
    assert(si >= 0);
    let sn = kui_ui::kg_semantics.nodes[si];
    assert(sn.aria.has_min && abs(sn.aria.minimum - 0.0) < 0.01);
    assert(sn.aria.has_max && abs(sn.aria.maximum - 100.0) < 0.01);
    assert(sn.aria.has_number && abs(sn.aria.number - 24.0) < 1.0);
    assert(kui_ui::kg_semantics.bytes[sn.value..sn.end] == "24%");

    // 3. Verify grip pill is invisible (opacity 0.0) at rest
    let div0_ni = kui_ui::find_node_by_id(ui, "");
    let _ = div0_ni;
    var grip_ni: i32 = -1;
    var ni: i64 = 0;
    while ni < ui.nodes.len {
        if ui.nodes[ni].eid == div0_id { grip_ni = ni as i32; break; }
        ni += 1;
    }
    assert(grip_ni >= 0 && ui.nodes[grip_ni].first_child >= 0);
    assert(ui.nodes[ui.nodes[grip_ni].first_child].style.opacity < 0.01);

    // 4. Drag divider 0 right by +60px -> release -> settles & emits LayoutChanged once!
    let d0_center = kui_ui::center(ui.bounds_of(div0_id));
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: d0_center.x, y: d0_center.y, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: d0_center.x, y: d0_center.y, button: 1, clicks: 1, .. }, "");
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_rp);
    kui_ui::advance_test_clock(0.05);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: d0_center.x + 60.0, y: d0_center.y, .. }, "");
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_rp);
    kui_ui::advance_test_clock(0.20); // hold still before release so fling vel ~ 0
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: d0_center.x + 60.0, y: d0_center.y, .. }, "");
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_rp);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: d0_center.x + 60.0, y: d0_center.y, button: 1, clicks: 1, .. }, "");
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_rp);
    kui_ui::advance_test_clock(0.80);
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_rp);
    let dragged_w0 = ui.bounds_of(pane0_id).size.width;
    assert(abs(dragged_w0 - (w0 + 60.0)) < 6.0);
    assert(layout_emits == 1 && last_ev.changed && last_ev.percentages.len == 3);

    // 5. Click custom button inside right pane ("Edit document") -> hits cleanly!
    assert(kui_ui::click_eid(ui, edit_btn_id));
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_rp);
    assert(right_btn_hits == 1);

    // 6. Plain click on open divider 0 focuses WITHOUT collapsing pane 0!
    assert(kui_ui::click_eid(ui, div0_id));
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_rp);
    assert(ui.is_focused(div0_id));
    assert(rp.share_of(0) > 0.20);

    // 7. Enter collapses pane 0 (< 2px) with rotated chevron handle; Enter again restores to dragged_w0!
    kui_ui::press_key(ui, "Return");
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_rp);
    kui_ui::advance_test_clock(0.80);
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_rp);
    assert(ui.bounds_of(pane0_id).size.width < 2.0);
    assert(dl.vertices.len > 0); // rotated Glyph.Down chevron handle!

    kui_ui::press_key(ui, "Return");
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_rp);
    kui_ui::advance_test_clock(0.80);
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_rp);
    assert(abs(ui.bounds_of(pane0_id).size.width - dragged_w0) < 3.0);

    // 8. Shift+Left moves by 64px!
    let before_shift = rp.share_of(0) * 516.0;
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyDown, shift: true, .. }, "Left");
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_rp);
    let after_shift = rp.share_of(0) * 516.0;
    assert(abs((before_shift - after_shift) - 64.0) < 1.5);

    // 9. Rubber-band drag below min_px (to ~60px) snaps cleanly back to >= 80px on mouse-up!
    kui_ui::advance_test_clock(0.80);
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_rp);
    let rb_start = kui_ui::center(ui.bounds_of(div0_id));
    let cur_w0 = ui.bounds_of(pane0_id).size.width;
    let delta_to_60 = 60.0 - cur_w0; // enters rubber-band (60 < 80, > 80 - 36)
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: rb_start.x, y: rb_start.y, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: rb_start.x, y: rb_start.y, button: 1, clicks: 1, .. }, "");
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_rp);
    kui_ui::advance_test_clock(0.05);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: rb_start.x + delta_to_60, y: rb_start.y, .. }, "");
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_rp);
    assert(ui.bounds_of(pane0_id).size.width < 80.0); // rubber-banded below min while dragging!
    kui_ui::advance_test_clock(0.20);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: rb_start.x + delta_to_60, y: rb_start.y, .. }, "");
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_rp);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: rb_start.x + delta_to_60, y: rb_start.y, button: 1, clicks: 1, .. }, "");
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_rp);
    kui_ui::advance_test_clock(0.80);
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_rp);
    assert(ui.bounds_of(pane0_id).size.width >= 79.5); // snapped cleanly back to min_px = 80!

    // 10. Escape during drag cancels and restores original shares; reset_layout + reduced_motion settles in 1 frame
    let esc_start = kui_ui::center(ui.bounds_of(div0_id));
    let pre_esc_share = rp.share_of(0);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: esc_start.x, y: esc_start.y, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: esc_start.x, y: esc_start.y, button: 1, clicks: 1, .. }, "");
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_rp);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: esc_start.x + 80.0, y: esc_start.y, .. }, "");
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_rp);
    assert(rp.share_of(0) > pre_esc_share + 0.05);
    kui_ui::press_key(ui, "Escape");
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_rp);
    assert(abs(rp.share_of(0) - pre_esc_share) < 0.002);

    ui.reduced_motion = true;
    rp.reset_layout();
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_rp);
    assert(abs(rp.share_of(0) - 0.24) < 0.002 && !ui.needs_redraw);

    // 11. Desktop + Mobile + Dark ZH demo checks
    var dui = kui_ui::Ui { .. };
    var ddl = kui_ui::DrawList { .. };
    kui::init(dui);
    fn render_rp_demo(u: kui_ui::Ui&) -> kui_ui::El {
        kui_ui::div(u).size_full().flex_col().items_center().justify_center().child(kui_resizable_panels::demo(u))
    }
    kui_ui::step_frame(dui, ddl, 760.0, 520.0, render_rp_demo);
    assert(kui_ui::drawlist_has_text(ddl, "Sidebar") && kui_ui::drawlist_has_text(ddl, "Content"));
    kui_ui::step_frame(dui, ddl, 320.0, 568.0, render_rp_demo);
    assert(dui.bounds_of(kui_ui::eid_hash("workspace-layout")).size.width <= 288.0);
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::sync_theme_to_ui(dui);
    dui.chinese = true;
    kui_ui::step_frame(dui, ddl, 760.0, 520.0, render_rp_demo);
    assert(kui_ui::drawlist_has_text(ddl, "侧栏") && kui_ui::drawlist_has_text(ddl, "详情"));

    kui::reset_theme();
    kui_ui::set_test_clock(false);
}

// ============================================================================
// 7. EmptyState — Reusable API, EmptyAction emission, height slide, demo toggle
// ============================================================================
fn test_empty_state_reusable_api_copy_height_slide_and_demo_toggle() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);
    kui::init(ui);
    kui_ui::set_test_clock(true, 70.0);

    var es = kui_empty_state::new(
        "inbox-empty",
        kui_empty_state::content("No messages", "Short note.")
            .with_icon(kui::Glyph.ClosedFolder)
            .with_action("Compose"),
    );
    var last_ev = kui_empty_state::EmptyAction.None;
    let act_id = kui_empty_state::action_id("inbox-empty");

    fn render_es(u: kui_ui::Ui&) -> kui_ui::El {
        let el, ev = es.render(u);
        last_ev = ev;
        kui_ui::div(u).size_full().flex_col().items_center().justify_center().child(
            kui_ui::div(u).w(266.0).child(el)
        )
    }

    // Reusable component displays custom copy (NOT hardcoded story copy!)
    kui_ui::step_frame(ui, dl, 520.0, 360.0, render_es);
    assert(kui_ui::drawlist_has_text(dl, "No messages") && kui_ui::drawlist_has_text(dl, "Compose"));
    assert(!kui_ui::drawlist_has_text(dl, "No saved views"));

    // Clicking emits EmptyAction.Triggered without mutating content inside render()
    assert(kui_ui::click_eid(ui, act_id));
    kui_ui::step_frame(ui, dl, 520.0, 360.0, render_es);
    assert(last_ev == kui_empty_state::EmptyAction.Triggered);
    assert(kui_ui::drawlist_has_text(dl, "No messages"));

    // Host updates content via set_content -> smooth height slide + icon/copy replacement
    es.set_content(
        kui_empty_state::content(
            "Draft ready",
            "This longer replacement description wraps across multiple lines so the action button glides smoothly.",
        )
        .with_icon(kui::Glyph.FolderCheck)
        .with_secondary_action("Discard"),
    );
    kui_ui::step_frame(ui, dl, 520.0, 360.0, render_es);
    assert(ui.needs_redraw);
    kui_ui::advance_test_clock(0.35);
    kui_ui::step_frame(ui, dl, 520.0, 360.0, render_es);
    assert(kui_ui::drawlist_has_text(dl, "Draft ready") && kui_ui::drawlist_has_text(dl, "Discard"));

    // Reduced motion settles set_content in 1 frame
    ui.reduced_motion = true;
    es.set_content(
        kui_empty_state::content("Archived", "Cleared.").with_action("Restore"),
        true,
    );
    kui_ui::step_frame(ui, dl, 520.0, 360.0, render_es);
    assert(kui_ui::drawlist_has_text(dl, "Archived") && !ui.needs_redraw);

    // Demo toggle ("Create view" <-> "Undo") + Mobile + Dark ZH via UiLanguage
    var dui = kui_ui::Ui { .. };
    var ddl = kui_ui::DrawList { .. };
    kui::init(dui);
    fn render_es_demo(u: kui_ui::Ui&) -> kui_ui::El {
        kui_ui::div(u).size_full().flex_col().items_center().justify_center().child(kui_empty_state::demo(u))
    }
    let demo_act = kui_empty_state::action_id("saved-views");
    kui_ui::step_frame(dui, ddl, 760.0, 520.0, render_es_demo);
    assert(kui_ui::drawlist_has_text(ddl, "Create view"));
    assert(kui_ui::click_eid(dui, demo_act));
    kui_ui::step_frame(dui, ddl, 760.0, 520.0, render_es_demo);
    kui_ui::advance_test_clock(0.35);
    kui_ui::step_frame(dui, ddl, 760.0, 520.0, render_es_demo);
    assert(kui_ui::drawlist_has_text(ddl, "Undo"));

    // Mobile 320px + Dark ZH via kui::set_ui_language(Chinese)
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::sync_theme_to_ui(dui);
    kui::set_ui_language(kui::UiLanguage.Chinese);
    kui_ui::step_frame(dui, ddl, 320.0, 568.0, render_es_demo);
    assert(kui_ui::drawlist_has_text(ddl, "视图已创建") && kui_ui::drawlist_has_text(ddl, "撤销"));
    assert(dui.bounds_of(kui_ui::eid_hash("saved-views")).size.width <= 267.0);

    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(false);
}

// ============================================================================
// 8. Checkbox — Mixed ARIA (`Toggled.Mixed`), check_stroke, set_value sync
// ============================================================================
fn test_checkbox_mixed_aria_form_chrome_stroke_and_single_source_of_truth() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);
    kui::init(ui);
    kui_ui::set_test_clock(true, 80.0);

    var cb = kui_checkbox::new("select-all", "Select all items", kui_checkbox::CheckValue.Mixed)
        .with_description("Some items are selected.");
    var last_ch = false;
    let eid = kui_ui::eid_hash("select-all");

    fn render_cb(u: kui_ui::Ui&) -> kui_ui::El {
        let el, ch = cb.render(u);
        last_ch = ch;
        kui_ui::div(u).size_full().flex_col().items_center().justify_center().child(el)
    }

    // Mixed emits official kgpui::Toggled.Mixed (checked == 2) and check_stroke vertices
    kui_ui::step_frame(ui, dl, 520.0, 200.0, render_cb);
    assert(cb.value() == kui_checkbox::CheckValue.Mixed && cb.is_mixed() && !cb.is_checked());
    let si0 = find_sem_idx(eid);
    assert(si0 >= 0 && kui_ui::kg_semantics.nodes[si0].checked == 2);
    assert(dl.vertices.len > 0);

    // Click Mixed -> On (checked == 1)
    assert(kui_ui::click_eid(ui, eid));
    kui_ui::step_frame(ui, dl, 520.0, 200.0, render_cb);
    assert(last_ch && cb.value() == kui_checkbox::CheckValue.On && cb.is_checked());
    let si1 = find_sem_idx(eid);
    assert(si1 >= 0 && kui_ui::kg_semantics.nodes[si1].checked == 1);

    // Click On -> Off (checked == 0)
    assert(kui_ui::click_eid(ui, eid));
    kui_ui::step_frame(ui, dl, 520.0, 200.0, render_cb);
    assert(last_ch && cb.value() == kui_checkbox::CheckValue.Off);
    let si2 = find_sem_idx(eid);
    assert(si2 >= 0 && kui_ui::kg_semantics.nodes[si2].checked == 0);

    // set_value(Mixed) with ui.reduced_motion settles in 1 frame with exact ARIA Mixed
    ui.reduced_motion = true;
    cb.set_value(kui_checkbox::CheckValue.Mixed);
    kui_ui::step_frame(ui, dl, 520.0, 200.0, render_cb);
    assert(cb.value() == kui_checkbox::CheckValue.Mixed && !ui.needs_redraw);
    let si3 = find_sem_idx(eid);
    assert(si3 >= 0 && kui_ui::kg_semantics.nodes[si3].checked == 2);

    // Desktop + Mobile + Dark ZH demo checks
    var dui = kui_ui::Ui { .. };
    var ddl = kui_ui::DrawList { .. };
    kui::init(dui);
    fn render_cb_demo(u: kui_ui::Ui&) -> kui_ui::El {
        kui_ui::div(u).size_full().flex_col().items_center().justify_center().child(kui_checkbox::demo(u))
    }
    kui_ui::step_frame(dui, ddl, 760.0, 520.0, render_cb_demo);
    assert(kui_ui::drawlist_has_text(ddl, "Include archived projects"));
    kui_ui::step_frame(dui, ddl, 320.0, 568.0, render_cb_demo);
    assert(dui.bounds_of(kui_ui::eid_hash("checkbox-archived")).size.width <= 305.0);
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::sync_theme_to_ui(dui);
    dui.chinese = true;
    kui_ui::step_frame(dui, ddl, 760.0, 520.0, render_cb_demo);
    assert(kui_ui::drawlist_has_text(ddl, "包含归档项目"));

    kui::reset_theme();
    kui_ui::set_test_clock(false);
}

// ============================================================================
// 9. MultiSelect — 8px chips, dynamic wrap, absolute placeholder, popup keys
// ============================================================================
fn test_multi_select_eight_pixel_chips_wrap_placeholder_overlay_and_interactions() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);
    kui::init(ui);
    kui_ui::set_test_clock(true, 90.0);

    let items: kui::FormOption[5] = [
        kui::form_option("type", "Typography"),
        kui::form_option("motion", "Motion"),
        kui::form_option("layout", "Layout").with_disabled(true),
        kui::form_option("color", "Color"),
        kui::form_option("accessibility", "Accessibility"),
    ];

    // 1. Port of Rust `selected_chips_keep_real_eight_pixel_edges_and_fit_the_trigger` (240px width!)
    let init_3: (const u8[:])[3] = ["type", "motion", "accessibility"];
    var ms = kui_multi_select::new("areas", "Focus areas");
    let _ = ms.with_selected(items, init_3);
    var last_changed = false;

    let anchor_id = kui_multi_select::anchor_id("areas");
    let trig_id = kui_multi_select::trigger_id("areas");
    let chip0_id = kui_multi_select::chip_id("areas", 0);
    let chip1_id = kui_multi_select::chip_id("areas", 1);
    let chip4_id = kui_multi_select::chip_id("areas", 4);

    fn render_ms(u: kui_ui::Ui&) -> kui_ui::El {
        let el, ev = ms.render(u, items);
        last_changed = ev.changed;
        kui_ui::div(u).size_full().flex_col().items_start().child(el)
    }

    kui_ui::step_frame(ui, dl, 240.0, 420.0, render_ms);
    let anchor_b = ui.bounds_of(anchor_id);
    let c0 = ui.bounds_of(chip0_id);
    let c1 = ui.bounds_of(chip1_id);
    let c4 = ui.bounds_of(chip4_id);

    // Every chip is 24px tall, width in (16..=144], fits inside trigger, 3rd wraps below 1st!
    assert(abs(c0.size.height - 24.0) < 0.5 && c0.size.width > 16.0 && c0.size.width <= 144.5);
    assert(abs(c1.size.height - 24.0) < 0.5 && c1.size.width > 16.0 && c1.size.width <= 144.5);
    assert(abs(c4.size.height - 24.0) < 0.5 && c4.size.width > 16.0 && c4.size.width <= 144.5);
    assert(c4.origin.y >= c0.bottom() + 2.0);
    assert(anchor_b.size.height > 54.0); // grew dynamically for 2 wrapped chip rows!

    // All 4 corner radii of every chip quad == 8.0px!
    let q0, ok_q0 = find_quad_at(dl, c0);
    let q1, ok_q1 = find_quad_at(dl, c1);
    let q4, ok_q4 = find_quad_at(dl, c4);
    assert(ok_q0 && ok_q1 && ok_q4);
    assert(abs(q0.corners.top_left - 8.0) < 0.1 && abs(q0.corners.bottom_right - 8.0) < 0.1);
    assert(abs(q1.corners.top_left - 8.0) < 0.1 && abs(q1.corners.top_right - 8.0) < 0.1);
    assert(abs(q4.corners.bottom_left - 8.0) < 0.1 && abs(q4.corners.bottom_right - 8.0) < 0.1);

    // 2. Port of Rust `clearing_the_last_chip_reveals_the_placeholder_without_pushing_the_chip`
    let only_type: (const u8[:])[1] = ["type"];
    ms.set_selected(items, only_type);
    kui_ui::step_frame(ui, dl, 400.0, 420.0, render_ms);
    let before_clear = ui.bounds_of(chip0_id);
    assert(before_clear.size.width > 16.0);

    assert(ms.clear());
    kui_ui::step_frame(ui, dl, 400.0, 420.0, render_ms);
    kui_ui::advance_test_clock(0.075);
    kui_ui::step_frame(ui, dl, 400.0, 420.0, render_ms);
    let mid_clear = ui.bounds_of(chip0_id);
    assert(abs(mid_clear.origin.x - before_clear.origin.x) < 0.5);
    assert(abs(mid_clear.origin.y - before_clear.origin.y) < 0.5);

    kui_ui::advance_test_clock(1.50);
    kui_ui::step_frame(ui, dl, 400.0, 420.0, render_ms);
    assert(kui_ui::drawlist_has_text(dl, "Select…"));

    // 3. Focused trigger + Return opens popup WITHOUT toggling option 0 on the same frame!
    ui.set_focus(trig_id, true);
    kui_ui::press_key(ui, "Return");
    kui_ui::step_frame(ui, dl, 400.0, 420.0, render_ms);
    assert(ms.is_open() && ms.selected_count() == 0);

    // Down -> Down skips disabled "Layout" to "Color" (index 3); Return toggles it on!
    kui_ui::press_key(ui, "Down");
    kui_ui::step_frame(ui, dl, 400.0, 420.0, render_ms);
    kui_ui::press_key(ui, "Down");
    kui_ui::step_frame(ui, dl, 400.0, 420.0, render_ms);
    assert(ms.choices.active == 3);
    kui_ui::press_key(ui, "Return");
    kui_ui::step_frame(ui, dl, 400.0, 420.0, render_ms);
    assert(last_changed && ms.is_selected(items, "color"));

    // Escape closes & restores focus to trigger; reduced motion settles in 1 frame
    ui.reduced_motion = true;
    kui_ui::press_key(ui, "Escape");
    kui_ui::step_frame(ui, dl, 400.0, 420.0, render_ms);
    assert(!ms.is_open() && ui.is_focused(trig_id));
    kui_ui::step_frame(ui, dl, 400.0, 420.0, render_ms);
    assert(!ui.needs_redraw);

    // 4. Desktop + Mobile + Dark ZH demo checks
    var dui = kui_ui::Ui { .. };
    var ddl = kui_ui::DrawList { .. };
    kui::init(dui);
    fn render_ms_demo(u: kui_ui::Ui&) -> kui_ui::El {
        kui_ui::div(u).size_full().flex_col().items_center().justify_center().child(kui_multi_select::demo(u))
    }
    kui_ui::step_frame(dui, ddl, 760.0, 520.0, render_ms_demo);
    assert(kui_ui::drawlist_has_text(ddl, "Focus areas") && kui_ui::drawlist_has_text(ddl, "Motion"));
    kui_ui::step_frame(dui, ddl, 320.0, 568.0, render_ms_demo);
    assert(dui.bounds_of(kui_multi_select::anchor_id("focus-areas")).size.width <= 305.0);
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::sync_theme_to_ui(dui);
    dui.chinese = true;
    kui_ui::step_frame(dui, ddl, 760.0, 520.0, render_ms_demo);
    assert(kui_ui::drawlist_has_text(ddl, "评审重点") && kui_ui::drawlist_has_text(ddl, "动效"));

    kui::reset_theme();
    kui_ui::set_test_clock(false);
}
