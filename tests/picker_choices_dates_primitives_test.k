// Comprehensive 1:1 parity tests for upgraded KUI selection & date primitives:
//   - registry/primitives/picker.k (Picker in Select & Combobox modes)
//   - registry/primitives/form_choices.k (FormChoices RadioList, Segmented, Chips, MultiList + backwards-compatible helpers)
//   - registry/primitives/form_dates.k (CivilDate, DateSpan, DateControl Calendar, DatePicker, DateRangePicker)

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;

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

fn find_sem_by_eid(eid: u64) -> i64 {
    let target = eid as i64;
    var i: i64 = 0;
    while i < kui_ui::kg_semantics.nodes.len {
        if kui_ui::kg_semantics.nodes[i].id == target { return i; }
        i += 1;
    }
    -1
}

fn test_picker_select_navigation_typeahead_disabled_flip_and_no_same_frame_commit() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 1.0);

    // 20 options (exceeding legacy 16-item cap!) with disabled items at index 0 and 2.
    let options: kui::PickerOption[20] = [
        kui::picker_option("alpha", "Alpha").with_disabled(true),
        kui::picker_option("beta", "Beta"),
        kui::picker_option("gamma", "Gamma").with_disabled(true),
        kui::picker_option("delta", "Delta"),
        kui::picker_option("epsilon", "Epsilon"),
        kui::picker_option("zeta", "Zeta"),
        kui::picker_option("eta", "Eta"),
        kui::picker_option("theta", "Theta"),
        kui::picker_option("iota", "Iota"),
        kui::picker_option("kappa", "Kappa"),
        kui::picker_option("lambda", "Lambda"),
        kui::picker_option("mu", "Mu"),
        kui::picker_option("nu", "Nu"),
        kui::picker_option("xi", "Xi"),
        kui::picker_option("omicron", "Omicron"),
        kui::picker_option("pi", "Pi"),
        kui::picker_option("rho", "Rho"),
        kui::picker_option("sigma", "Sigma"),
        kui::picker_option("tau", "Tau"),
        kui::picker_option("omega", "Omega"),
    ];

    var pk = kui::picker_new("greek-select", "Greek letter", false)
        .with_description("Pick one letter.");
    var last_ev = kui::PickerEvent {};
    var top_pad: f32 = 24.0;

    let trig_id = kui::picker_trigger_id("greek-select");
    let popup_id = kui::picker_popup_id("greek-select");

    fn render_sel(u: kui_ui::Ui&) -> kui_ui::El {
        let el, ev = pk.picker_render(u, options);
        last_ev = ev;
        kui_ui::div(u).size_full().flex_col().items_start().pl(24.0).pt(top_pad)
            .child(kui_ui::div(u).w(280.0).child(el))
    }

    // 1. Initial closed state: selected_idx == -1, ARIA value & description present
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_sel);
    assert(!pk.is_open() && pk.selected_idx == -1);
    let _, has_v0 = pk.value(options);
    assert(!has_v0);
    let sem_t = find_sem_by_eid(trig_id);
    assert(sem_t >= 0);
    let sn = kui_ui::kg_semantics.nodes[sem_t];
    assert(kui_ui::kg_semantics.bytes[sn.value..sn.end] == "Select an option");
    assert(kui_ui::kg_semantics.bytes[sn.end..sn.help_end] == "Pick one letter.");

    // 2. Focus trigger + Return: opens WITHOUT committing on the same frame!
    ui.set_focus(trig_id, true);
    kui_ui::press_key(ui, "Return");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_sel);
    assert(pk.is_open());
    assert(!last_ev.changed && pk.selected_idx == -1);
    // Skips disabled index 0 -> highlights index 1 ("Beta")
    assert(pk.active_row == 1);
    let p = kui::paint_get();
    let tn = find_node_by_eid(ui, trig_id);
    assert(tn >= 0 && kui_ui::hsla_eq(ui.nodes[tn].style.border_color, p.focus));

    // All 20 options are mounted (no 16-cap!), option rows have tab_index == -1 & aria_active_descendant on active
    assert(kui_ui::count_nodes_by_role(ui, kgpui::Role.ListBoxOption) == 20);
    let o1_n = find_node_by_eid(ui, kui::picker_option_id("greek-select", 1));
    assert(o1_n >= 0 && ui.nodes[o1_n].style.tab_index == -1 && ui.nodes[o1_n].style.aria_active_descendant);
    let o0_n = find_node_by_eid(ui, kui::picker_option_id("greek-select", 0));
    assert(o0_n >= 0 && abs(ui.nodes[o0_n].style.opacity - 0.45) < 0.01 && ui.nodes[o0_n].style.cursor == kgpui::CursorStyle.Arrow);

    // 3. Down skips disabled index 2 ("Gamma") -> lands on index 3 ("Delta")
    kui_ui::press_key(ui, "Down");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_sel);
    assert(pk.active_row == 3);

    // End -> lands on last enabled option 19 ("Omega"); Home -> lands on first enabled option 1 ("Beta")
    kui_ui::press_key(ui, "End");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_sel);
    assert(pk.active_row == 19);
    kui_ui::press_key(ui, "Home");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_sel);
    assert(pk.active_row == 1);

    // 4. Type-ahead while open: 'r' -> highlights index 16 ("Rho")
    kui_ui::press_key(ui, "r");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_sel);
    assert(pk.active_row == 16);

    // Return commits "rho" and closes popup, restoring focus to trigger
    kui_ui::press_key(ui, "Return");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_sel);
    assert(!pk.is_open() && last_ev.changed && last_ev.has_value && last_ev.value_idx == 16);
    let v_str, v_ok = pk.value(options);
    assert(v_ok && v_str == "rho");
    assert(ui.is_focused(trig_id));

    // 5. Type-ahead while closed: 't' -> chooses index 7 ("Theta") directly (skipping disabled "Gamma" if 'g' pressed!)
    kui_ui::advance_test_clock(0.30);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_sel);
    kui_ui::press_key(ui, "g"); // "Gamma" is disabled -> must NOT select!
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_sel);
    assert(!last_ev.changed && pk.selected_idx == 16);
    kui_ui::press_key(ui, "t"); // "Tau" (index 18, searching forward from 16!)
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_sel);
    assert(last_ev.changed && pk.selected_idx == 18);

    // 6. Reopen and click already-selected option 18 ("Tau") -> closes WITHOUT changed: true
    assert(kui_ui::click_eid(ui, trig_id));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_sel);
    kui_ui::advance_test_clock(0.30);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_sel);
    assert(pk.is_open());
    // Scroll to reveal option 18, or click option 1 ("Beta") vs already-selected
    pk.set_value(options, "beta", true, true);
    assert(pk.selected_idx == 1);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_sel);
    assert(kui_ui::click_eid(ui, kui::picker_option_id("greek-select", 1)));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_sel);
    assert(!pk.is_open() && !last_ev.changed && pk.selected_idx == 1);

    // 7. Outside click dismisses popup; Escape dismisses popup
    kui_ui::advance_test_clock(0.30);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_sel);
    assert(kui_ui::click_eid(ui, trig_id));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_sel);
    kui_ui::advance_test_clock(0.30);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_sel);
    assert(pk.is_open());
    click_at(ui, 650.0, 380.0);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_sel);
    assert(!pk.is_open());

    // 8. Near bottom of viewport -> popup auto-flips ABOVE
    kui_ui::advance_test_clock(0.30);
    top_pad = 330.0;
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_sel);
    assert(kui_ui::click_eid(ui, trig_id));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_sel);
    kui_ui::advance_test_clock(0.35);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_sel);
    assert(pk.is_open() && pk.last_above);
    let tb = ui.bounds_of(trig_id);
    let pb = ui.bounds_of(popup_id);
    assert(pb.bottom() <= tb.origin.y - 5.0 && pb.origin.y >= 9.5);

    // 9. Disabled fades ONLY field at 0.5, not label
    kui_ui::press_key(ui, "Escape");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_sel);
    assert(!pk.is_open());
    pk = pk.with_disabled(true);
    kui_ui::advance_test_clock(0.30);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_sel);
    let d_tn = find_node_by_eid(ui, trig_id);
    let d_ln = find_node_by_eid(ui, kui::picker_label_id("greek-select"));
    assert(d_tn >= 0 && abs(ui.nodes[d_tn].style.opacity - 0.5) < 0.01);
    assert(d_ln >= 0 && abs(ui.nodes[d_ln].style.opacity - 1.0) < 0.01);

    kui_ui::set_test_clock(false, 0.0);
}

fn test_picker_combobox_search_chinese_clear_escape_and_blur() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 10.0);

    let options: kui::PickerOption[18] = [
        kui::picker_option("locked", "Locked Owner").with_disabled(true),
        kui::picker_option("emma", "Emma Collins").with_keywords("design lead 艾玛"),
        kui::picker_option("marcus", "Marcus Johnson").with_keywords("rust systems 马库斯"),
        kui::picker_option("ava", "Ava Mitchell").with_keywords("python ml"),
        kui::picker_option("li", "李明").with_keywords("liming backend"),
        kui::picker_option("o5", "Option 5"),
        kui::picker_option("o6", "Option 6"),
        kui::picker_option("o7", "Option 7"),
        kui::picker_option("o8", "Option 8"),
        kui::picker_option("o9", "Option 9"),
        kui::picker_option("o10", "Option 10"),
        kui::picker_option("o11", "Option 11"),
        kui::picker_option("o12", "Option 12"),
        kui::picker_option("o13", "Option 13"),
        kui::picker_option("o14", "Option 14"),
        kui::picker_option("o15", "Option 15"),
        kui::picker_option("o16", "Option 16"),
        kui::picker_option("o17", "Option 17").with_disabled(true),
    ];

    var pk = kui::picker_new("owner-cb", "Owner", true);
    var last_ev = kui::PickerEvent {};

    let label_id = kui::picker_label_id("owner-cb");
    let ed_id = kui::picker_editor_id("owner-cb");
    let clear_id = kui::picker_clear_id("owner-cb");

    fn render_cb(u: kui_ui::Ui&) -> kui_ui::El {
        let el, ev = pk.picker_render(u, options);
        last_ev = ev;
        kui_ui::div(u).size_full().flex_col().items_start().p(24.0)
            .child(kui_ui::div(u).w(320.0).child(el))
    }

    // 1. Click label -> opens dropdown, active_row starts at -1, editor focused, all 18 options rendered
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    assert(kui_ui::click_eid(ui, label_id));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    assert(pk.is_open() && pk.active_row == -1 && ui.is_focused(ed_id));
    assert(kui_ui::count_nodes_by_role(ui, kgpui::Role.ListBoxOption) == 18);
    kui_ui::advance_test_clock(0.30);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);

    // 2. First Down highlights first enabled option (skips disabled 0 -> lands on 1); End skips disabled 17 -> lands on 16
    kui_ui::press_key(ui, "Down");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    assert(pk.active_row == 1);
    kui_ui::press_key(ui, "End");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    assert(pk.active_row == 16);
    kui_ui::press_key(ui, "Home");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    assert(pk.active_row == 1);

    // 3. Keyword search (case-insensitive "PYTH" -> matches "Ava Mitchell")
    kui_ui::type_text(ui, "PYTH");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    assert(pk.active_row == -1);
    assert(kui_ui::count_nodes_by_role(ui, kgpui::Role.ListBoxOption) == 1);
    assert(kui_ui::drawlist_has_text(dl, "Ava Mitchell"));

    // Select via Down + Return -> commits index 3 ("ava")
    kui_ui::press_key(ui, "Down");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    assert(pk.active_row == 3);
    kui_ui::press_key(ui, "Return");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    assert(!pk.is_open() && last_ev.changed && pk.selected_idx == 3);
    assert(ui.is_focused(ed_id));

    // 4. Reopen -> placeholder shows "Ava Mitchell"; type garbage -> "No matches found" (Role.Status)
    kui_ui::advance_test_clock(0.30);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    assert(kui_ui::click_eid(ui, ed_id));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    kui_ui::advance_test_clock(0.30);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    assert(pk.is_open() && kui_ui::drawlist_has_text(dl, "Ava Mitchell"));
    kui_ui::type_text(ui, "zzzzzz");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    assert(kui_ui::count_nodes_by_role(ui, kgpui::Role.ListBoxOption) == 0);
    assert(kui_ui::count_nodes_by_role(ui, kgpui::Role.Status) == 1);
    assert(kui_ui::drawlist_has_text(dl, "No matches found"));

    // Escape restores previous value ("ava") & keeps focus on editor
    kui_ui::press_key(ui, "Escape");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    assert(!pk.is_open() && pk.selected_idx == 3 && pk.editor.text_value().len == 0 && ui.is_focused(ed_id));

    // 5. Chinese search & bilingual empty state + Clear button (22x22)
    ui.chinese = true;
    kui_ui::advance_test_clock(0.30);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    let clr_b = ui.bounds_of(clear_id);
    assert(abs(clr_b.size.width - 22.0) < 0.5 && abs(clr_b.size.height - 22.0) < 0.5);
    assert(kui_ui::find_node_by_aria_label(ui, "清除选择") >= 0);

    // Click Clear -> emits changed: true, has_value: false, reopens dropdown
    assert(kui_ui::click_eid(ui, clear_id));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    assert(last_ev.changed && !last_ev.has_value && pk.selected_idx == -1 && pk.is_open());
    kui_ui::advance_test_clock(0.30);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);

    // Chinese empty state
    kui_ui::type_text(ui, "没有此人");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    assert(kui_ui::drawlist_has_text(dl, "没有匹配项"));

    // Clear query via Clear button (visible when query present!) then search Chinese substring "李明" -> matches index 4
    assert(kui_ui::click_eid(ui, clear_id));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    assert(!last_ev.changed && pk.editor.text_value().len == 0);
    kui_ui::type_text(ui, "李明");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    assert(kui_ui::count_nodes_by_role(ui, kgpui::Role.ListBoxOption) == 1);
    assert(kui_ui::drawlist_has_text(dl, "李明"));
    assert(kui_ui::click_eid(ui, kui::picker_option_id("owner-cb", 4)));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    assert(!pk.is_open() && last_ev.changed && pk.selected_idx == 4);

    // Reopen + click already-selected option 4 -> closes WITHOUT changed: true
    kui_ui::advance_test_clock(0.30);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    assert(kui_ui::click_eid(ui, ed_id));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    kui_ui::advance_test_clock(0.30);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    assert(kui_ui::click_eid(ui, kui::picker_option_id("owner-cb", 4)));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    assert(!pk.is_open() && !last_ev.changed && pk.selected_idx == 4);

    // Outside click, Tab, and Blur all close popup
    kui_ui::advance_test_clock(0.30);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    assert(kui_ui::click_eid(ui, ed_id));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    kui_ui::advance_test_clock(0.30);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    assert(pk.is_open());
    click_at(ui, 650.0, 380.0);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    assert(!pk.is_open());

    kui_ui::advance_test_clock(0.30);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    assert(kui_ui::click_eid(ui, ed_id));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    assert(pk.is_open());
    kui_ui::press_key(ui, "Tab");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    assert(!pk.is_open());

    kui_ui::advance_test_clock(0.30);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    assert(kui_ui::click_eid(ui, ed_id));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    assert(pk.is_open());
    ui.clear_focus();
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    assert(!pk.is_open());

    // Verify 0.12s close fade unmounts past 0.002 cutoff
    kui_ui::advance_test_clock(0.50);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_cb);
    assert(find_node_by_eid(ui, kui::picker_popup_id("owner-cb")) < 0);

    kui_ui::set_test_clock(false, 0.0);
}

fn test_form_choices_radio_segmented_148px_and_chips() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 20.0);

    // 1. RadioList: starts empty, snaps cleanly to index 2 (no -1 jump!), 60px rows, description footer, skips disabled
    let radio_opts: kui::FormOption[4] = [
        kui::form_option("focused", "Focused").with_detail("One reviewer"),
        kui::form_option("locked", "Locked").with_disabled(true),
        kui::form_option("open", "Open").with_detail("Everyone comments"),
        kui::form_option("async", "Async"),
    ];
    var radio = kui::form_choices_new("fc-radio", "Review mode", kui::ChoiceArrangement.RadioList);
    let _ = radio.with_description("Choose review cadence.");
    var radio_changed = false;

    fn render_radio(u: kui_ui::Ui&) -> kui_ui::El {
        let el, ch = radio.form_choices_render(u, radio_opts);
        radio_changed = ch;
        kui_ui::div(u).size_full().flex_col().items_start().p(16.0).child(el)
    }

    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_radio);
    assert(radio.selected_indices().len == 0);
    assert(kui_ui::drawlist_has_text(dl, "Choose review cadence."));
    assert(abs(ui.bounds_of(kui::form_choices_base_id("fc-radio")).size.width - 380.0) < 0.5);
    assert(abs(ui.bounds_of(kui::form_choices_option_id("fc-radio", 0)).size.height - 60.0) < 0.5);

    // Click index 2 from empty state -> offset snaps directly to 2.0 (does NOT slide from 0 or -1!)
    assert(kui_ui::click_eid(ui, kui::form_choices_option_id("fc-radio", 2)));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_radio);
    assert(radio_changed);
    let r_pos, _ = radio.offset.value(false);
    assert(abs(r_pos - 2.0) < 0.01);

    // Disabled option 1 is inert and has opacity 0.45 + Arrow cursor
    let dis_n = find_node_by_eid(ui, kui::form_choices_option_id("fc-radio", 1));
    assert(dis_n >= 0 && abs(ui.nodes[dis_n].style.opacity - 0.45) < 0.01 && ui.nodes[dis_n].style.cursor == kgpui::CursorStyle.Arrow);
    // Arrow Up from index 2 skips disabled index 1 -> selects index 0!
    ui.set_focus(kui::form_choices_option_id("fc-radio", 2), true);
    kui_ui::press_key(ui, "Up");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_radio);
    let r_sel = radio.selected_indices();
    assert(radio_changed && r_sel.len == 1 && r_sel[0] == 0);

    // 2. Segmented fits inside 148px container AND reaches 222px in wide container, uses Role.Button items
    let seg_opts: kui::FormOption[2] = [
        kui::form_option("mac", "macOS"),
        kui::form_option("win", "Windows"),
    ];
    var seg = kui::form_choices_new("fc-seg", "Platform", kui::ChoiceArrangement.Segmented);
    seg.set_selected_keys(seg_opts, ["mac"]);
    var parent_w: f32 = 148.0;
    var seg_legacy_sel: i64 = -1;

    fn render_seg(u: kui_ui::Ui&) -> kui_ui::El {
        let el, _ = seg.form_choices_render(u, seg_opts);
        let leg, _ = kui::render_segmented_control(u, "legacy-seg", seg_opts, seg_legacy_sel);
        kui_ui::div(u).size_full().flex_col().items_start().p(16.0).gap(12.0)
            .child(kui_ui::div(u).w(parent_w).flex_col().child(el))
            .child(kui_ui::div(u).w(parent_w).flex_col().child(leg))
    }

    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_seg);
    assert(abs(ui.bounds_of(kui::form_choices_base_id("fc-seg")).size.width - 148.0) < 0.5);
    assert(abs(ui.bounds_of(kui_ui::eid_hash("legacy-seg")).size.width - 148.0) < 0.5);
    // Verify Role.Button on FormChoices Segmented items and NO label above segments
    let seg0_n = find_node_by_eid(ui, kui::form_choices_option_id("fc-seg", 0));
    assert(seg0_n >= 0 && ui.nodes[seg0_n].style.role == kgpui::Role.Button);
    assert(!kui_ui::drawlist_has_text(dl, "Platform"));

    // Legacy single_choice from -1 snaps cleanly on first click (no jump from -1)
    assert(kui_ui::click_eid(ui, kui_ui::eid_index(kui_ui::eid_hash("legacy-seg"), 1)));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_seg);
    assert(seg_legacy_sel == 1);
    let leg_pos, _ = ui.state_of(kui_ui::eid_hash("legacy-seg")).primary_slide.value(false);
    assert(abs(leg_pos - 1.0) < 0.01);

    // Wide parent -> caps at 222px
    parent_w = 500.0;
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_seg);
    assert(abs(ui.bounds_of(kui::form_choices_base_id("fc-seg")).size.width - 222.0) < 0.5);
    assert(abs(ui.bounds_of(kui_ui::eid_hash("legacy-seg")).size.width - 222.0) < 0.5);

    // 3. Chips: NO label above chips, arrow nav, single-mode no-deselect, "+N more" / "Show less" 32px button
    let chip_opts: kui::FormOption[8] = [
        kui::form_option("c0", "Type"),
        kui::form_option("c1", "Color"),
        kui::form_option("c2", "Motion"),
        kui::form_option("c3", "Layout"),
        kui::form_option("c4", "Icons"),
        kui::form_option("c5", "Tokens"),
        kui::form_option("c6", "Voice"),
        kui::form_option("c7", "Charts"),
    ];
    var chips = kui::form_choices_new("fc-chips", "Hidden Topics Label", kui::ChoiceArrangement.Chips);
    let _ = chips.with_visible_limit(6).with_description("Filter topics");
    chips.set_selected_keys(chip_opts, ["c2"]);
    var chips_changed = false;

    fn render_chips(u: kui_ui::Ui&) -> kui_ui::El {
        let el, ch = chips.form_choices_render(u, chip_opts);
        chips_changed = ch;
        kui_ui::div(u).size_full().flex_col().items_start().p(16.0).child(el)
    }

    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_chips);
    // Label must NOT render above chips!
    assert(!kui_ui::drawlist_has_text(dl, "Hidden Topics Label"));
    assert(kui_ui::drawlist_has_text(dl, "+2 more"));
    assert(kui_ui::drawlist_has_text(dl, "Filter topics"));
    let more_id = kui::form_choices_more_id("fc-chips");
    assert(abs(ui.bounds_of(more_id).size.height - 32.0) < 0.5);
    assert(find_node_by_eid(ui, kui::form_choices_option_id("fc-chips", 6)) < 0);

    // Multi-mode arrow key moves focus without changing selection
    ui.set_focus(kui::form_choices_option_id("fc-chips", 0), true);
    kui_ui::press_key(ui, "Right");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_chips);
    assert(ui.is_focused(kui::form_choices_option_id("fc-chips", 1)) && !chips_changed);

    // Click "+2 more" -> expands to show Voice & Charts, label switches to "Show less"
    assert(kui_ui::click_eid(ui, more_id));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_chips);
    assert(chips.expanded && kui_ui::drawlist_has_text(dl, "Show less"));
    assert(find_node_by_eid(ui, kui::form_choices_option_id("fc-chips", 7)) >= 0);

    // Single mode: clicking already-selected chip keeps it selected (never deselects to empty!)
    let _ = chips.set_multiple(false);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_chips);
    assert(kui_ui::click_eid(ui, kui::form_choices_option_id("fc-chips", 2)));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_chips);
    let cs = chips.selected_indices();
    assert(!chips_changed && cs.len == 1 && cs[0] == 2);

    // Dynamic > 64 options (proves NO 63-bit bitmask cap!)
    var big_opts: kui::FormOption[>..] = [];
    var bi: i64 = 0;
    while bi < 70 {
        big_opts.push(kui::form_option(if bi == 68 { "k68" } else { "k" }, "Item"));
        bi += 1;
    }
    var big = kui::form_choices_new("fc-big", "Big", kui::ChoiceArrangement.Chips);
    big.set_selected_keys(big_opts, ["k68"]);
    let big_sel = big.selected_indices();
    assert(big_sel.len == 1 && big_sel[0] == 68);

    kui_ui::set_test_clock(false, 0.0);
}

fn test_form_choices_multilist_8px_chips_placeholder_and_no_same_frame_toggle() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 30.0);

    let opts: kui::FormOption[5] = [
        kui::form_option("type", "Typography"),
        kui::form_option("locked", "Locked Area").with_disabled(true),
        kui::form_option("motion", "Motion"),
        kui::form_option("layout", "Layout"),
        kui::form_option("color", "Color"),
    ];

    var ml = kui::form_choices_new("fc-multi", "Focus areas", kui::ChoiceArrangement.MultiList);
    let _ = ml.with_description("Select focus areas.");
    var ml_changed = false;

    let trig_id = kui::form_choices_trigger_id("fc-multi");
    let clear_id = kui::form_choices_clear_id("fc-multi");
    let search_id = kui::form_choices_search_id("fc-multi");

    fn render_ml(u: kui_ui::Ui&) -> kui_ui::El {
        let el, ch = ml.form_choices_render(u, opts);
        ml_changed = ch;
        kui_ui::div(u).size_full().flex_col().items_start().p(20.0).child(el)
    }

    // 1. Initial empty state shows "Select…" placeholder
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_ml);
    assert(!ml.open && ml.selected_indices().len == 0);
    assert(kui_ui::drawlist_has_text(dl, "Select…"));

    // 2. Focus trigger + Return: opens popup WITHOUT toggling any option on the same frame!
    ui.set_focus(trig_id, true);
    kui_ui::press_key(ui, "Return");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_ml);
    assert(ml.open && !ml_changed && ml.selected_indices().len == 0);
    assert(ui.is_focused(search_id));
    assert(ml.active == 0);

    // 3. Down skips disabled index 1 -> lands on index 2 ("Motion"); Return toggles index 2!
    kui_ui::press_key(ui, "Down");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_ml);
    assert(ml.active == 2);
    kui_ui::press_key(ui, "Return");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_ml);
    assert(ml_changed && ml.selected_indices().len == 1 && ml.selected_indices()[0] == 2);

    // Settle chip animation -> verify 24px chip with EXACT surface_radius() = 8.0 corners!
    kui_ui::advance_test_clock(0.60);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_ml);
    let chip2_id = kui::form_choices_chip_id("fc-multi", 2);
    let chip2_n = find_node_by_eid(ui, chip2_id);
    assert(chip2_n >= 0);
    assert(abs(ui.bounds_of(chip2_id).size.height - 24.0) < 0.5);
    assert(abs(ui.nodes[chip2_n].style.corners.top_left - 8.0) < 0.01);
    assert(ui.nodes[chip2_n].style.font_weight == kui_ui::FontWeight.Regular);

    // 4. Filter text resets active to first visible enabled option ("Color" = index 4)
    kui_ui::type_text(ui, "col");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_ml);
    assert(ml.active == 4);
    assert(kui_ui::count_nodes_by_role(ui, kgpui::Role.ListBoxOption) == 1);

    // 5. Escape closes popup and restores focus to trigger
    kui_ui::press_key(ui, "Escape");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_ml);
    assert(!ml.open && ui.is_focused(trig_id));

    // 6. Click Clear (22x22): clears selections, placeholder fades in at absolute left=0 without shifting exiting chip!
    kui_ui::advance_test_clock(0.30);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_ml);
    let cb = ui.bounds_of(clear_id);
    assert(abs(cb.size.width - 22.0) < 0.5 && abs(cb.size.height - 22.0) < 0.5);
    let chip_x_before = ui.bounds_of(chip2_id).origin.x;
    assert(kui_ui::click_eid(ui, clear_id));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_ml);
    assert(ml_changed && ml.selected_indices().len == 0);
    // Mid-exit at +0.08s: exiting chip is still at the exact same x origin (placeholder didn't push it!)
    kui_ui::advance_test_clock(0.08);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_ml);
    let chip_x_mid = ui.bounds_of(chip2_id).origin.x;
    assert(abs(chip_x_mid - chip_x_before) < 0.5);

    kui_ui::set_test_clock(false, 0.0);
}

fn test_date_civil_boundaries_spans_and_formatting() {
    // Exact Rust form_dates::tests::civil_boundaries
    let leap, ok_leap = kui::civil_new(2024, 2, 29);
    assert(ok_leap);
    let plus12 = kui::add_months(leap, 12);
    let exp_2025, ok_2025 = kui::civil_new(2025, 2, 28);
    assert(ok_2025 && kui::date_eq(plus12, exp_2025));

    let _, ok_2100 = kui::civil_new(2100, 2, 29);
    assert(!ok_2100);

    let epoch, ok_ep = kui::civil_new(1970, 1, 1);
    assert(ok_ep && kui::weekday_sun0(epoch) == 4);

    let span7 = kui::date_span_new(leap, kui::add_days(leap, -6));
    assert(kui::date_span_days(span7) == 7);
    assert(kui::date_eq(span7.start, kui::CivilDate { year: 2024, month: 2, day: 23 }));
    assert(kui::date_eq(span7.end, leap));

    // Invalid date checks
    let _, bad_m = kui::civil_new(2026, 13, 1);
    let _, bad_d = kui::civil_new(2026, 4, 31);
    let _, bad_y = kui::civil_new(0, 1, 1);
    assert(!bad_m && !bad_d && !bad_y);

    // Bilingual formatting
    let d1 = kui::CivilDate { year: 2026, month: 10, day: 14 };
    let d2 = kui::CivilDate { year: 2026, month: 10, day: 20 };
    let d3 = kui::CivilDate { year: 2026, month: 11, day: 2 };
    let d4 = kui::CivilDate { year: 2027, month: 1, day: 5 };
    assert(kui::civil_format(d1, false) == "Oct 14, 2026");
    assert(kui::civil_format(d1, true) == "2026年10月14日");
    assert(kui::date_span_label(kui::date_span_new(d1, d2), false) == "Oct 14 – 20, 2026");
    assert(kui::date_span_label(kui::date_span_new(d1, d3), false) == "Oct 14 – Nov 2, 2026");
    assert(kui::date_span_label(kui::date_span_new(d1, d4), false) == "Oct 14, 2026 – Jan 5, 2027");
    assert(kui::date_span_label(kui::date_span_new(d1, d2), true) == "2026年10月14日 – 20日");
}

fn test_date_control_calendar_bounds_keyboard_and_mobile_288px_alignment() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 40.0);

    let today = kui::CivilDate { year: 2026, month: 10, day: 10 };
    let lo = kui::CivilDate { year: 2026, month: 10, day: 15 };
    let hi = kui::CivilDate { year: 2026, month: 11, day: 5 };

    // Inverted bounds (hi, lo) must auto-swap to [lo, hi] and clamp active & view!
    var cal = kui::date_control_new("cal-test", "Schedule", today, false, false)
        .with_bounds(true, hi, true, lo);
    assert(kui::date_eq(cal.min_date, lo) && kui::date_eq(cal.max_date, hi));
    assert(kui::date_eq(cal.active, lo) && kui::date_eq(cal.view, lo));

    var last_ev = kui::DateEvent {};
    let grid_id = kui::date_control_grid_id("cal-test");
    let prev_id = kui::date_control_prev_id("cal-test");
    let next_id = kui::date_control_next_id("cal-test");
    let today_id = kui::date_control_today_id("cal-test");

    fn render_cal(u: kui_ui::Ui&) -> kui_ui::El {
        let el, ev = cal.date_control_render(u);
        last_ev = ev;
        kui_ui::div(u).size_full().flex_col().items_center().pt(8.0).child(el)
    }

    // 1. Desktop render: Prev is disabled (at min month Oct 2026), Next is enabled
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_cal);
    let prev_n = find_node_by_eid(ui, prev_id);
    assert(prev_n >= 0 && ui.nodes[prev_n].style.disabled && abs(ui.nodes[prev_n].style.opacity - 0.36) < 0.01);

    // Clicking Today when today (Oct 10) < min (Oct 15) must NOT commit out-of-bounds date!
    assert(kui_ui::click_eid(ui, today_id));
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_cal);
    assert(!last_ev.changed && !cal.has_value);

    // Clicking Next advances to Nov 2026 and clamps active to max_date (Nov 5)!
    assert(kui_ui::click_eid(ui, next_id));
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_cal);
    assert(cal.view.month == 11 && kui::date_eq(cal.active, hi));
    let next_n = find_node_by_eid(ui, next_id);
    assert(next_n >= 0 && ui.nodes[next_n].style.disabled);

    // Keyboard navigation: Left moves to Nov 4, Return commits Nov 4
    kui_ui::advance_test_clock(0.60);
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_cal);
    ui.set_focus(grid_id, true);
    kui_ui::press_key(ui, "Left");
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_cal);
    assert(kui::date_eq(cal.active, kui::CivilDate { year: 2026, month: 11, day: 4 }));
    kui_ui::press_key(ui, "Return");
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_cal);
    assert(last_ev.changed && cal.has_value && kui::date_eq(cal.value.start, kui::CivilDate { year: 2026, month: 11, day: 4 }));

    // 2. 288px mobile viewport: header stacks cleanly, weekday headers align seamlessly with day cells (< 0.25px)
    kui_ui::advance_test_clock(0.60);
    kui_ui::step_frame(ui, dl, 288.0, 480.0, render_cal);
    // Nov 1, 2026 is Sunday (weekday 0) -> Nov 1..7 map directly to weekday columns 0..6!
    var col_i: i32 = 0;
    while col_i < 7 {
        let wd_b = ui.bounds_of(kui::date_control_weekday_id("cal-test", false, col_i));
        let day_b = ui.bounds_of(kui::date_control_day_id("cal-test", kui::CivilDate { year: 2026, month: 11, day: col_i + 1 }));
        assert(abs(wd_b.origin.x - day_b.origin.x) < 0.25);
        assert(abs(wd_b.size.width - day_b.size.width) < 0.25);
        assert(day_b.right() <= 288.0);
        col_i += 1;
    }

    kui_ui::set_test_clock(false, 0.0);
}

fn test_date_control_picker_close_after_delay_clear_and_reduced_motion() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 50.0);

    let today = kui::CivilDate { year: 2026, month: 10, day: 14 };
    var dp = kui::date_control_new("dp-test", "Launch date", today, true, false)
        .with_description("Pick launch day.");
    var last_ev = kui::DateEvent {};

    let trig_id = kui::date_control_trigger_id("dp-test");
    let clear_id = kui::date_control_clear_id("dp-test");
    let pick_d = kui::CivilDate { year: 2026, month: 10, day: 20 };
    let pick_d2 = kui::CivilDate { year: 2026, month: 10, day: 22 };

    fn render_dp(u: kui_ui::Ui&) -> kui_ui::El {
        let el, ev = dp.date_control_render(u);
        last_ev = ev;
        kui_ui::div(u).size_full().flex_col().items_start().p(20.0).child(el)
    }

    // 1. Open DatePicker popover
    kui_ui::step_frame(ui, dl, 720.0, 520.0, render_dp);
    assert(!dp.open && kui_ui::drawlist_has_text(dl, "Select date"));
    assert(kui_ui::click_eid(ui, trig_id));
    kui_ui::step_frame(ui, dl, 720.0, 520.0, render_dp);
    kui_ui::advance_test_clock(0.30);
    kui_ui::step_frame(ui, dl, 720.0, 520.0, render_dp);
    assert(dp.open && kui_ui::drawlist_has_text(dl, "Choose a day"));

    // 2. Pick Oct 20 with motion enabled -> emits changed immediately, stays open for 0.30s close_after delay!
    assert(kui_ui::click_eid(ui, kui::date_control_day_id("dp-test", pick_d)));
    kui_ui::step_frame(ui, dl, 720.0, 520.0, render_dp);
    assert(last_ev.changed && dp.has_value && kui::date_eq(dp.value.start, pick_d));
    assert(dp.open && dp.has_close_after);

    kui_ui::advance_test_clock(0.15);
    kui_ui::step_frame(ui, dl, 720.0, 520.0, render_dp);
    assert(dp.open);

    // Advance past 0.30s -> auto-closes & restores focus to trigger!
    kui_ui::advance_test_clock(0.20);
    kui_ui::step_frame(ui, dl, 720.0, 520.0, render_dp);
    assert(!dp.open && ui.is_focused(trig_id));

    // 3. Clear button (25px height) clears value & emits cleared: true
    kui_ui::advance_test_clock(0.30);
    kui_ui::step_frame(ui, dl, 720.0, 520.0, render_dp);
    assert(kui_ui::click_eid(ui, trig_id));
    kui_ui::step_frame(ui, dl, 720.0, 520.0, render_dp);
    kui_ui::advance_test_clock(0.30);
    kui_ui::step_frame(ui, dl, 720.0, 520.0, render_dp);
    assert(abs(ui.bounds_of(clear_id).size.height - 25.0) < 0.5);
    assert(kui_ui::drawlist_has_text(dl, "Selected Oct 20, 2026"));
    assert(kui_ui::click_eid(ui, clear_id));
    kui_ui::step_frame(ui, dl, 720.0, 520.0, render_dp);
    assert(!dp.open && !dp.has_value && last_ev.changed && last_ev.cleared);

    // 4. Reduced motion skips 0.30s delay -> closes immediately on pick!
    ui.reduced_motion = true;
    kui_ui::step_frame(ui, dl, 720.0, 520.0, render_dp);
    assert(kui_ui::click_eid(ui, trig_id));
    kui_ui::step_frame(ui, dl, 720.0, 520.0, render_dp);
    assert(dp.open);
    assert(kui_ui::click_eid(ui, kui::date_control_day_id("dp-test", pick_d2)));
    kui_ui::step_frame(ui, dl, 720.0, 520.0, render_dp);
    assert(!dp.open && !dp.has_close_after && last_ev.changed && kui::date_eq(dp.value.start, pick_d2));
    assert(ui.is_focused(trig_id));

    kui_ui::set_test_clock(false, 0.0);
}

fn test_date_control_range_picker_desktop_compact_presets_hover_and_apply() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;

    let today = kui::CivilDate { year: 2026, month: 10, day: 20 };
    var rng = kui::date_control_new("rng-test", "Reporting window", today, true, true)
        .with_value(kui::date_span_new(kui::CivilDate { year: 2026, month: 10, day: 14 }, today));
    var last_ev = kui::DateEvent {};

    let trig_id = kui::date_control_trigger_id("rng-test");
    let cancel_id = kui::date_control_cancel_id("rng-test");
    let apply_id = kui::date_control_apply_id("rng-test");

    fn render_rng(u: kui_ui::Ui&) -> kui_ui::El {
        let el, ev = rng.date_control_render(u);
        last_ev = ev;
        kui_ui::div(u).size_full().flex_col().items_start().p(16.0).child(el)
    }

    // 1. Desktop >= 728px: dual-month 712px panel + 8 presets
    kui_ui::step_frame(ui, dl, 800.0, 560.0, render_rng);
    assert(kui_ui::drawlist_has_text(dl, "7 days selected"));
    assert(kui_ui::click_eid(ui, trig_id));
    kui_ui::step_frame(ui, dl, 800.0, 560.0, render_rng);
    assert(rng.open);
    assert(find_node_by_eid(ui, kui::date_control_head_id("rng-test", false)) >= 0);
    assert(find_node_by_eid(ui, kui::date_control_head_id("rng-test", true)) >= 0);
    assert(find_node_by_eid(ui, kui::date_control_preset_id("rng-test", 7)) >= 0);
    assert(abs(ui.bounds_of(rng.reveal.panel_id).size.width - 712.0) < 2.0);

    // 2. Click "Last 30 days" preset (index 3) -> updates draft, Cancel discards it!
    assert(kui_ui::click_eid(ui, kui::date_control_preset_id("rng-test", 3)));
    kui_ui::step_frame(ui, dl, 800.0, 560.0, render_rng);
    assert(rng.has_draft && kui::date_span_days(rng.draft) == 30 && !last_ev.changed);
    assert(kui_ui::click_eid(ui, cancel_id));
    kui_ui::step_frame(ui, dl, 800.0, 560.0, render_rng);
    assert(!rng.open && !last_ev.changed && kui::date_span_days(rng.value) == 7);
    assert(ui.is_focused(trig_id));

    // 3. Reopen, pick start Oct 10 -> hover Oct 15 previews 6-day draft -> click Oct 15 + Apply commits!
    assert(kui_ui::click_eid(ui, trig_id));
    kui_ui::step_frame(ui, dl, 800.0, 560.0, render_rng);
    let d10 = kui::CivilDate { year: 2026, month: 10, day: 10 };
    let d15 = kui::CivilDate { year: 2026, month: 10, day: 15 };
    assert(kui_ui::click_eid(ui, kui::date_control_day_id("rng-test", d10)));
    kui_ui::step_frame(ui, dl, 800.0, 560.0, render_rng);
    assert(rng.has_anchor && kui::date_eq(rng.anchor, d10));

    assert(kui_ui::hover_eid(ui, kui::date_control_day_id("rng-test", d15)));
    kui_ui::step_frame(ui, dl, 800.0, 560.0, render_rng);
    assert(rng.has_draft && kui::date_span_days(rng.draft) == 6);

    assert(kui_ui::click_eid(ui, kui::date_control_day_id("rng-test", d15)));
    kui_ui::step_frame(ui, dl, 800.0, 560.0, render_rng);
    assert(!rng.has_anchor && kui::date_span_days(rng.draft) == 6);

    assert(kui_ui::click_eid(ui, apply_id));
    kui_ui::step_frame(ui, dl, 800.0, 560.0, render_rng);
    assert(!rng.open && last_ev.changed && kui::date_span_days(rng.value) == 6);
    assert(kui_ui::drawlist_has_text(dl, "6 days selected"));

    // 4. Compact mobile viewport (< 728px, e.g. 340px): single-month only (no second month head)
    kui_ui::step_frame(ui, dl, 340.0, 560.0, render_rng);
    assert(kui_ui::click_eid(ui, trig_id));
    kui_ui::step_frame(ui, dl, 340.0, 560.0, render_rng);
    assert(rng.open);
    assert(find_node_by_eid(ui, kui::date_control_head_id("rng-test", false)) >= 0);
    assert(find_node_by_eid(ui, kui::date_control_head_id("rng-test", true)) < 0);
    assert(ui.bounds_of(rng.reveal.panel_id).size.width <= 325.0);
}
