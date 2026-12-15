// Phase 3 Primitives, ProChrome, AppShell, and Flagship Button Unit Tests.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;

fn test_icons_glyphs_brands_emojis_flags() {
    assert(kui::pro_icon_svg(kui::ProIcon.Search).len > 40);
    assert(kui::pro_icon_svg(kui::ProIcon.SidebarLeft).len > 40);
    assert(kui::glyph_svg(kui::Glyph.Check).len > 20);
    assert(kui::glyph_svg(kui::Glyph.Rocket).len > 20);
    assert(kui::brand_mark_svg(kui::BrandMark.Linear).len > 50);
    // Kense has a solid diagonal silhouette and blue tips above the stem.
    var ui = kui_ui::Ui {..};
    var dl = kui_ui::DrawList {..};
    kui::init(ui);
    ui.begin_frame(100.0,100.0);
    let mark = kui::brand_mark_el(ui,kui::BrandMark.Kense,100.0,kgpui::white());
    kui_ui::finish_frame(ui,dl,mark.idx);
    var tip = false;
    var stem = false;
    for v in dl.vertices {
        if v.b > 0.9 && v.r < 0.5 && v.y < 22.0 && v.x > 37.0 { tip = true; }
        if v.r > 0.9 && v.x < 18.0 && v.y > 80.0 { stem = true; }
    }
    assert(tip && stem);

    // 1,870 bilingual emoji entries loaded from embedded TSV
    assert(kui::emoji_count() >= 1800);
    let hits = kui::search_emojis("Grinning", -1, 10);
    assert(hits.len >= 1);
    let zh_hits = kui::search_emojis("笑脸", -1, 10);
    assert(zh_hits.len >= 1);

    // 49 embedded country flag SVGs
    assert(kui::phone_flag_svg("US").len > 50);
    assert(kui::phone_flag_svg("CN").len > 50);
    assert(kui::phone_flag_svg("JP").len > 50);
}

fn test_oklab_currency_and_calendar_math() {
    let m = kui::oklab_mix(kgpui::black(), kgpui::white(), 0.5);
    assert(m.l > 0.25 && m.l < 0.75);

    assert(kui::format_money(1234.5, "USD", "en-US") == "$1,234.50");
    assert(kui::format_money(5000.0, "JPY", "ja-JP") == "¥5,000");

    assert(kui::is_leap_year(2024));
    assert(!kui::is_leap_year(2026));
    assert(kui::days_in_month(2024, 2) == 29);
    assert(kui::days_in_month(2026, 2) == 28);
    let d = kui::CivilDate { year: 2026, month: 11, day: 5 };
    assert(kui::format_iso_date(d) == "2026-11-05");
}

fn test_plot_monotone_cubic_spline_and_render() {
    let vals: f32[4] = [0.0, 10.0, 10.0, 20.0];
    // Monotone cubic must never overshoot the plateau [10, 10]
    let mid = kui::smooth_at(vals, 0.5);
    assert(abs(mid - 10.0) < 0.01);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);
    let samples: kui::Sample[4] = [
        kui::sample_new("Mon", 12.0),
        kui::sample_new("Tue", 18.0),
        kui::sample_new("Wed", 14.0),
        kui::sample_new("Thu", 24.0),
    ];
    ui.begin_frame(720.0, 420.0, 1.0);
    let root = kui_ui::div(ui).size_full().flex_col().gap(8.0)
        .child(kui::render_plot(ui, "p-bar", kui::PlotKind.Bar, "Bar", samples))
        .child(kui::render_plot(ui, "p-line", kui::PlotKind.Line, "Line", samples))
        .child(kui::render_plot(ui, "p-donut", kui::PlotKind.Donut, "Donut", samples));
    kui_ui::finish_frame(ui, dl, root.idx);
    assert(dl.vertices.len > 100);
    assert(kui_ui::drawlist_has_text(dl, "Bar"));
}

fn test_button_variants_sizes_and_inert_states() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);

    var clicks: i64 = 0;
    var disabled_clicks: i64 = 0;
    var loading_clicks: i64 = 0;

    fn render_btns(u: kui_ui::Ui&) -> kui_ui::El {
        let b1, c1 = kui::button("save").primary().label("Save").render(u);
        if c1 { clicks += 1; }
        let b2, c2 = kui::button("del").danger().with_size(kui::Size.Sm).label("Delete").disabled(true).render(u);
        if c2 { disabled_clicks += 1; }
        let b3, c3 = kui::button("busy").secondary().with_size(kui::Size.Lg).label("Sync").loading(true).render(u);
        if c3 { loading_clicks += 1; }
        kui_ui::div(u).size_full().flex_row().items_start().gap(8.0).p(16.0).child(b1).child(b2).child(b3)
    }

    // Frame 1: measure layout heights (Sm=36, Md=44, Lg=50)
    kui_ui::step_frame(ui, dl, 720.0, 200.0, render_btns);
    assert(abs(ui.bounds_of(kui_ui::eid_hash("save")).size.height - 44.0) < 0.5);
    assert(abs(ui.bounds_of(kui_ui::eid_hash("del")).size.height - 36.0) < 0.5);
    assert(abs(ui.bounds_of(kui_ui::eid_hash("busy")).size.height - 50.0) < 0.5);
    // Rust Visual keeps the accessible name while the spinner replaces lettering.
    assert(!kui_ui::drawlist_has_text(dl, "Sync") && dl.vertices.len > 20);
    let busy = kui_ui::find_node_by_aria_label(ui, "Sync");
    assert(busy >= 0 && ui.nodes[busy].style.busy);

    // Click primary -> fires!
    assert(kui_ui::click_id(ui, "save"));
    kui_ui::step_frame(ui, dl, 720.0, 200.0, render_btns);
    assert(clicks == 1);

    // Click disabled -> stays inert!
    kui_ui::click_id(ui, "del");
    kui_ui::step_frame(ui, dl, 720.0, 200.0, render_btns);
    assert(disabled_clicks == 0);

    // Click loading -> stays inert!
    kui_ui::click_id(ui, "busy");
    kui_ui::step_frame(ui, dl, 720.0, 200.0, render_btns);
    assert(loading_clicks == 0);
}

fn test_editor_typing_and_backspace() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);
    var ed = kui::editor_new("name-input", kui::InputMode.Single, "Project name");

    ui.begin_frame(400.0, 100.0, 1.0);
    let e0, _ = ed.render_editor(ui);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();

    // Focus and type "KUI!" then backspace once -> "KUI"
    ui.set_focus(ed.id, false);
    kui_ui::type_text(ui, "KUI!");
    kui_ui::press_key(ui, "Backspace");
    ui.begin_frame(400.0, 100.0, 1.0);
    let e1, ev = ed.render_editor(ui);
    kui_ui::finish_frame(ui, dl, e1.idx);
    assert(ev == kui::EditEvent.Changed);
    assert(ed.text_value() == "KUI");
}

fn find_sem_idx(id: u64) -> i64 {
    let target = id as i64;
    for i in 0..kui_ui::kg_semantics.nodes.len {
        if kui_ui::kg_semantics.nodes[i].id == target { return i; }
    }
    -1
}

fn test_engine_aria_and_dashed_borders() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);

    let cb_mix_id = kui_ui::eid_hash("cb-mix");
    let cb_on_id = kui_ui::eid_hash("cb-on");
    let cb_off_id = kui_ui::eid_hash("cb-off");
    let cb_tog_mix_id = kui_ui::eid_hash("cb-tog-mix");
    let slider_id = kui_ui::eid_hash("vol-slider");
    let clamp_slider_id = kui_ui::eid_hash("clamp-slider");
    let lb_id = kui_ui::eid_hash("aria-lb");
    let opt1_id = kui_ui::eid_hash("aria-opt-1");
    let opt2_id = kui_ui::eid_hash("aria-opt-2");
    let dash_id = kui_ui::eid_hash("dash-box");

    ui.set_focus(lb_id, true);
    ui.begin_frame(600.0, 400.0, 1.0);
    let root = kui_ui::div(ui).size_full().flex_col().gap(8.0).p(8.0)
        .child(kui_ui::div(ui).id("cb-mix").w(24.0).h(24.0).role(kgpui::Role.CheckBox).checked_mixed().aria_label("Select all"))
        .child(kui_ui::div(ui).id("cb-on").w(24.0).h(24.0).role(kgpui::Role.CheckBox).aria_toggled(kgpui::Toggled.True).aria_label("On"))
        .child(kui_ui::div(ui).id("cb-off").w(24.0).h(24.0).role(kgpui::Role.CheckBox).aria_toggled(kgpui::Toggled.False).aria_label("Off"))
        .child(kui_ui::div(ui).id("cb-tog-mix").w(24.0).h(24.0).role(kgpui::Role.CheckBox).aria_toggled(kgpui::Toggled.Mixed).aria_label("Mixed"))
        .child(
            kui_ui::div(ui).id("vol-slider").w(200.0).h(24.0)
                .role(kgpui::Role.Slider)
                .aria_label("Volume")
                .aria_min_numeric_value(0.0)
                .aria_max_numeric_value(100.0)
                .aria_numeric_value_step(5.0)
                .aria_numeric_value(40.0)
                .aria_value("40%")
                .aria_description("Output level")
        )
        .child(
            // Inverted bounds, out-of-range value, and non-positive step must sanitize safely.
            kui_ui::div(ui).id("clamp-slider").w(100.0).h(20.0)
                .role(kgpui::Role.Slider)
                .aria_min_numeric_value(50.0)
                .aria_max_numeric_value(10.0)
                .aria_numeric_value_step(-2.0)
                .aria_numeric_value(99.0)
        )
        .child(
            kui_ui::div(ui).id("aria-lb").w(180.0).h(60.0).role(kgpui::Role.ListBox).tab_index(0).flex_col()
                .child(kui_ui::div(ui).id("aria-opt-1").w(180.0).h(24.0).role(kgpui::Role.ListBoxOption).aria_label("First"))
                .child(kui_ui::div(ui).id("aria-opt-2").w(180.0).h(24.0).role(kgpui::Role.ListBoxOption).aria_label("Second").aria_active_descendant())
        )
        .child(
            kui_ui::div(ui).id("dash-box").w(120.0).h(50.0).rounded(8.0)
                .bg(kgpui::white()).border_2().border_color(kgpui::black()).border_dashed()
        )
        .child(
            kui_ui::div(ui).id("dash-top").w(100.0).h(16.0)
                .border_t_1().border_color(kgpui::black()).border_dashed()
        );
    kui_ui::finish_frame(ui, dl, root.idx);

    // Check official kgpui::Semantics tri-state checked values
    let si_mix = find_sem_idx(cb_mix_id);
    let si_on = find_sem_idx(cb_on_id);
    let si_off = find_sem_idx(cb_off_id);
    let si_tmix = find_sem_idx(cb_tog_mix_id);
    assert(si_mix >= 0 && kui_ui::kg_semantics.nodes[si_mix].checked == 2);
    assert(si_on >= 0 && kui_ui::kg_semantics.nodes[si_on].checked == 1);
    assert(si_off >= 0 && kui_ui::kg_semantics.nodes[si_off].checked == 0);
    assert(si_tmix >= 0 && kui_ui::kg_semantics.nodes[si_tmix].checked == 2);

    // Check numeric ARIA metadata, aria_value, and aria_description
    let si_sl = find_sem_idx(slider_id);
    assert(si_sl >= 0);
    let sn = kui_ui::kg_semantics.nodes[si_sl];
    assert(sn.aria.has_number && abs(sn.aria.number - 40.0) < 0.001);
    assert(sn.aria.has_min && abs(sn.aria.minimum - 0.0) < 0.001);
    assert(sn.aria.has_max && abs(sn.aria.maximum - 100.0) < 0.001);
    assert(sn.aria.has_step && abs(sn.aria.step - 5.0) < 0.001);
    assert(kui_ui::kg_semantics.bytes[sn.value..sn.end] == "40%");
    assert(kui_ui::kg_semantics.bytes[sn.end..sn.help_end] == "Output level");

    // Check sanitized bounds/value on clamp-slider
    let si_cs = find_sem_idx(clamp_slider_id);
    assert(si_cs >= 0);
    let csn = kui_ui::kg_semantics.nodes[si_cs];
    assert(abs(csn.aria.minimum - 10.0) < 0.001 && abs(csn.aria.maximum - 50.0) < 0.001);
    assert(abs(csn.aria.number - 50.0) < 0.001 && !csn.aria.has_step);

    // Check aria_active_descendant drives official reported_focus()
    let si_o1 = find_sem_idx(opt1_id);
    let si_o2 = find_sem_idx(opt2_id);
    assert(si_o1 >= 0 && !kui_ui::kg_semantics.nodes[si_o1].aria.active_descendant);
    assert(si_o2 >= 0 && kui_ui::kg_semantics.nodes[si_o2].aria.active_descendant);
    assert(kui_ui::kg_semantics.reported_focus() == (opt2_id as i64));

    // Check dashed border emitted both into kgpui::Elements and DrawList vector TriRanges
    let dash_ni = kui_ui::find_node_by_id(ui, "dash-box");
    assert(dash_ni >= 0 && ui.nodes[dash_ni].style.border_dashed);
    let dash_ti = ui.nodes[dash_ni].tree_idx;
    assert(dash_ti >= 0 && kui_ui::kg_elements.records[dash_ti].element.stroke == kgpui::BorderStyle.Dashed);
    assert(dl.tri_ranges.len >= 2 && dl.vertices.len > 30);
    let _ = dash_id;
}

fn test_engine_pointer_vs_keyboard_click_modifiers_and_mouse_outside() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);

    let id_a = kui_ui::eid_hash("act-a");
    let id_b = kui_ui::eid_hash("act-b");
    var last_ptr = false;
    var last_kbd = false;
    var last_any = false;

    fn render_pair(u: kui_ui::Ui&) -> kui_ui::El {
        last_any = u.was_clicked(id_a);
        last_ptr = u.was_clicked_pointer(id_a);
        last_kbd = u.was_clicked_keyboard(id_a);
        kui_ui::div(u).size_full().flex_row().items_start().gap(16.0).p(16.0)
            .child(kui_ui::div(u).id("act-a").w(100.0).h(40.0).role(kgpui::Role.Button).tab_index(0).text("A"))
            .child(kui_ui::div(u).id("act-b").w(100.0).h(40.0).role(kgpui::Role.Button).tab_index(0).text("B"))
    }

    // Frame 1: initial layout
    kui_ui::step_frame(ui, dl, 400.0, 200.0, render_pair);
    assert(!last_any && !last_ptr && !last_kbd);

    // Pointer click -> was_clicked_pointer == true, was_clicked_keyboard == false
    assert(kui_ui::click_id(ui, "act-a"));
    kui_ui::step_frame(ui, dl, 400.0, 200.0, render_pair);
    assert(last_any && last_ptr && !last_kbd);

    // Keyboard Return -> was_clicked_keyboard == true, was_clicked_pointer == false
    ui.set_focus(id_a, true);
    kui_ui::press_key(ui, "Return");
    kui_ui::step_frame(ui, dl, 400.0, 200.0, render_pair);
    assert(last_any && !last_ptr && last_kbd);

    // Keyboard Enter -> was_clicked_keyboard == true
    ui.set_focus(id_a, true);
    kui_ui::press_key(ui, "Enter");
    kui_ui::step_frame(ui, dl, 400.0, 200.0, render_pair);
    assert(last_any && !last_ptr && last_kbd);

    // Keyboard Space -> was_clicked_keyboard == true
    ui.set_focus(id_a, true);
    kui_ui::press_key(ui, "Space");
    kui_ui::step_frame(ui, dl, 400.0, 200.0, render_pair);
    assert(last_any && !last_ptr && last_kbd);

    // Modified Return/Space (Cmd+Return, Ctrl+Space, Alt+Return) must NOT trigger clicked_eid!
    ui.set_focus(id_a, true);
    kui_ui::press_key(ui, "Return", false, false, true);
    kui_ui::step_frame(ui, dl, 400.0, 200.0, render_pair);
    assert(!last_any && !last_ptr && !last_kbd);

    ui.set_focus(id_a, true);
    kui_ui::press_key(ui, "Space", false, true, false);
    kui_ui::step_frame(ui, dl, 400.0, 200.0, render_pair);
    assert(!last_any && !last_ptr && !last_kbd);

    ui.set_focus(id_a, true);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyDown, alt: true, .. }, "Return");
    kui_ui::step_frame(ui, dl, 400.0, 200.0, render_pair);
    assert(!last_any && !last_ptr && !last_kbd);

    // Test mouse_down_in, mouse_down_outside, mouse_down_outside2
    let ba = ui.bounds_of(id_a);
    let bb = ui.bounds_of(id_b);
    let ca = kui_ui::center(ba);
    let cb = kui_ui::center(bb);

    ui.clear_events();
    assert(!ui.mouse_down_in(ba) && !ui.mouse_down_outside(ba) && !ui.mouse_down_outside2(ba, bb));

    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: ca.x, y: ca.y, button: 1, .. }, "");
    assert(ui.mouse_down_in(ba));
    assert(!ui.mouse_down_outside(ba));
    assert(!ui.mouse_down_outside2(ba, bb));

    ui.clear_events();
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: cb.x, y: cb.y, button: 1, .. }, "");
    assert(!ui.mouse_down_in(ba));
    assert(ui.mouse_down_outside(ba));
    assert(!ui.mouse_down_outside2(ba, bb));

    ui.clear_events();
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: 380.0, y: 180.0, button: 1, .. }, "");
    assert(!ui.mouse_down_in(ba));
    assert(ui.mouse_down_outside(ba));
    assert(ui.mouse_down_outside2(ba, bb));
}

fn test_editor_combobox_blur_enter_set_if_changed_and_centered_line() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);

    // 1. InputMode.Combobox: Up/Down navigation, Enter/Return submit, Escape cancel, Role.ComboBox
    var cb = kui::editor_new("cb-ed", kui::InputMode.Combobox, "Pick option");
    assert(cb.edit_input(ui) == kui::EditEvent.None); // unfocused initially -> not Blurred

    ui.set_focus(cb.id, true);
    assert(cb.edit_input(ui) == kui::EditEvent.None);
    assert(cb.was_focused);

    kui_ui::press_key(ui, "Down");
    assert(cb.edit_input(ui) == kui::EditEvent.NavigateDown);
    ui.clear_events();

    kui_ui::press_key(ui, "Up");
    assert(cb.edit_input(ui) == kui::EditEvent.NavigateUp);
    ui.clear_events();

    kui_ui::press_key(ui, "Enter");
    assert(cb.edit_input(ui) == kui::EditEvent.Submitted);
    ui.clear_events();

    kui_ui::press_key(ui, "Escape");
    assert(cb.edit_input(ui) == kui::EditEvent.Cancelled);
    ui.clear_events();

    // 2. Focus loss triggers EditEvent.Blurred once
    ui.clear_focus();
    assert(cb.edit_input(ui) == kui::EditEvent.Blurred);
    assert(!cb.was_focused);
    assert(cb.edit_input(ui) == kui::EditEvent.None);

    // 3. set_text_if_changed preserves cursor and select_all when text is unchanged
    cb.set_text("hello");
    cb.cursor = 2;
    cb.select_all = true;
    cb.set_text_if_changed("hello");
    assert(cb.cursor == 2 && cb.select_all);
    cb.set_text_if_changed("world!");
    assert(cb.text_value() == "world!" && cb.cursor == 6 && !cb.select_all);

    // 4. LongEditor blur + Enter + long_set_text_if_changed
    var led = kui::long_editor_new("long-ed", kui::InputMode.Single, "Notes");
    assert(led.long_edit_input(ui) == kui::EditEvent.None);
    ui.set_focus(led.id, true);
    kui_ui::press_key(ui, "Enter");
    assert(led.long_edit_input(ui) == kui::EditEvent.Submitted);
    ui.clear_events();
    ui.clear_focus();
    assert(led.long_edit_input(ui) == kui::EditEvent.Blurred);
    assert(led.long_edit_input(ui) == kui::EditEvent.None);

    led.long_set_text("abc");
    led.cursor = 1;
    led.select_all = true;
    led.long_set_text_if_changed("abc");
    assert(led.cursor == 1 && led.select_all);
    led.long_set_text_if_changed("abcd");
    assert(led.long_text_value() == "abcd" && led.cursor == 4 && !led.select_all);

    // 5. input_line centered mode & Role.ComboBox
    var num_ed = kui::editor_new("num-ed", kui::InputMode.Single, "0");
    num_ed.set_text("42");
    var left_ed = kui::editor_new("left-ed", kui::InputMode.Single, "0");
    left_ed.set_text("42");
    let ink = kgpui::black();
    let muted = kgpui::hsla(0.0, 0.0, 0.5, 1.0);
    let sel = kgpui::hsla(0.6, 0.8, 0.5, 0.2);

    for _ in 0..2 {
        ui.begin_frame(300.0, 120.0, 1.0);
        let root = kui_ui::div(ui).w(200.0).h(120.0).flex_col().gap(4.0)
            .child(kui_ui::div(ui).w(200.0).h(32.0).flex_row().child(kui::input_line_centered(ui, num_ed, "0", 14.0, 32.0, ink, muted, sel)))
            .child(kui_ui::div(ui).w(200.0).h(32.0).flex_row().child(kui::input_line(ui, left_ed, "0", 14.0, 32.0, ink, muted, sel)))
            .child(kui_ui::div(ui).w(200.0).h(32.0).flex_row().child(kui::input_line(ui, cb, "Pick", 14.0, 32.0, ink, muted, sel)));
        kui_ui::finish_frame(ui, dl, root.idx);
        ui.clear_events();
    }

    let cb_ni = kui_ui::find_node_by_id(ui, "cb-ed");
    assert(cb_ni >= 0 && ui.nodes[cb_ni].style.role == kgpui::Role.ComboBox);

    let num_ni = kui_ui::find_node_by_id(ui, "num-ed");
    let left_ni = kui_ui::find_node_by_id(ui, "left-ed");
    assert(num_ni >= 0 && left_ni >= 0);
    let num_txt_idx = ui.nodes[num_ni].first_child;
    let left_txt_idx = ui.nodes[left_ni].first_child;
    assert(num_txt_idx >= 0 && left_txt_idx >= 0);
    // Centered "42" inside 200px must start significantly right of left-aligned "42" (~90px vs ~0px)
    assert(ui.nodes[num_txt_idx].layout_bounds.origin.x > ui.nodes[left_txt_idx].layout_bounds.origin.x + 50.0);
}
