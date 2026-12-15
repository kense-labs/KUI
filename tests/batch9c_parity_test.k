// Batch 9C Parity Test Suite — 12 Core Inputs & Pickers + emoji_catalog.k skin tones & ranked search.
// Covers desktop + mobile (288px) + Dark ZH layouts, ui.reduced_motion, and real interactions.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.number_field;
import kui.components.tag_input;
import kui.components.radio_group;
import kui.components.segmented_control;
import kui.components.slider;
import kui.components.chip_group;
import kui.components.mention_input;
import kui.components.emoji_picker;
import kui.components.color_picker;
import kui.components.shortcut_recorder;
import kui.components.calendar;
import kui.components.date_picker;

fn find_node_by_eid(ui: const kui_ui::Ui&, eid: u64) -> i32 {
    var i: i64 = 0;
    while i < ui.nodes.len {
        if ui.nodes[i].eid == eid { return i as i32; }
        i += 1;
    }
    -1
}

fn has_overlay_node(ui: const kui_ui::Ui&) -> bool {
    var i: i64 = 0;
    while i < ui.nodes.len {
        if ui.nodes[i].style.overlay_layer { return true; }
        i += 1;
    }
    false
}

fn mouse_down_eid(ui: kui_ui::Ui&, eid: u64) -> bool {
    let b = ui.bounds_of(eid);
    if b.size.width <= 0.0 && b.size.height <= 0.0 { return false; }
    let c = kui_ui::center(b);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: c.x, y: c.y, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: c.x, y: c.y, button: 1, clicks: 1, .. }, "");
    true
}

fn mouse_up_eid(ui: kui_ui::Ui&, eid: u64) -> bool {
    let b = ui.bounds_of(eid);
    if b.size.width <= 0.0 && b.size.height <= 0.0 { return false; }
    let c = kui_ui::center(b);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: c.x, y: c.y, button: 1, clicks: 1, .. }, "");
    true
}

fn click_eid_shift(ui: kui_ui::Ui&, eid: u64, shift: bool) -> bool {
    let b = ui.bounds_of(eid);
    if b.size.width <= 0.0 && b.size.height <= 0.0 { return false; }
    let c = kui_ui::center(b);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: c.x, y: c.y, shift: shift, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: c.x, y: c.y, button: 1, clicks: 1, shift: shift, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: c.x, y: c.y, button: 1, clicks: 1, shift: shift, .. }, "");
    true
}

fn press_key_mods(ui: kui_ui::Ui&, key: const u8[:], ctrl: bool, alt: bool, shift: bool, meta: bool) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyDown, ctrl: ctrl, alt: alt, shift: shift, meta: meta, .. }, key);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyUp, ctrl: ctrl, alt: alt, shift: shift, meta: meta, .. }, key);
}

fn test_number_field_validation_decimal_no_double_step_blur_and_motion() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 10.0);

    // Constructor validation: swaps min > max, fixes step <= 0, 1e8 decimal formatting
    var swapped = kui_number_field::new("nf-swap", "Amount", 0.25, 5.0, -5.0, 0.25);
    assert(swapped.min_val == -5.0 && swapped.max_val == 5.0);
    assert(abs(swapped.value() - 0.25) < 0.0001);
    assert(kui_number_field::format_num_buf(0.25) == "0.25");
    assert(kui_number_field::format_num_buf(0.05) == "0.05");
    assert(kui_number_field::format_num_buf(-0.5) == "-0.5");

    var bad_step = kui_number_field::new("nf-bad", "Count", 3.0, 0.0, 10.0, 0.0);
    assert(bad_step.step == 1.0);

    // Interactive NumberField with step 0.25
    var nf = kui_number_field::new("nf-main", "Scale", 1.0, 0.0, 2.0, 0.25).with_suffix("x");
    let base = kui_ui::eid_hash("nf-main");
    let inc_id = kui_ui::eid_child(base, "step-2");
    let dec_id = kui_ui::eid_child(base, "step-0");

    fn render_nf(u: kui_ui::Ui&) -> kui_ui::El {
        let el, _ = nf.render(u);
        kui_ui::div(u).size_full().flex_col().items_start().p(16.0).child(el)
    }

    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_nf);
    assert(kui_ui::drawlist_has_text(dl, "1"));

    // Hold stepper: MouseDown steps ONCE (+0.25 -> 1.25), hold 0.45s steps ONCE more (-> 1.5),
    // MouseUp release must NOT double-step!
    assert(mouse_down_eid(ui, inc_id));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_nf);
    assert(abs(nf.value() - 1.25) < 0.0001);

    kui_ui::advance_test_clock(0.45);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_nf);
    assert(abs(nf.value() - 1.5) < 0.0001);

    assert(mouse_up_eid(ui, inc_id));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_nf);
    assert(abs(nf.value() - 1.5) < 0.0001);

    // Keyboard activation on decrement stepper works once (-> 1.25)
    ui.set_focus(dec_id, true);
    kui_ui::press_key(ui, "Return");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_nf);
    assert(abs(nf.value() - 1.25) < 0.0001);

    // Typing unsnapped value + blur commits & snaps to step grid (0.6 -> 0.5)
    ui.set_focus(nf.edit.id, true);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_nf);
    nf.edit.set_text("0.6");
    ui.clear_focus();
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_nf);
    assert(abs(nf.value() - 0.5) < 0.0001);
    assert(nf.edit.text_value() == "0.5");

    // Cancel (Escape) reverts without committing
    ui.set_focus(nf.edit.id, true);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_nf);
    nf.edit.set_text("1.75");
    kui_ui::press_key(ui, "Escape");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_nf);
    assert(abs(nf.value() - 0.5) < 0.0001);
    assert(nf.edit.text_value() == "0.5");

    // ui.reduced_motion settles RollingValue immediately
    ui.reduced_motion = true;
    ui.set_focus(nf.edit.id, true);
    kui_ui::press_key(ui, "Up");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_nf);
    assert(abs(nf.value() - 0.75) < 0.0001);
    assert(!ui.needs_redraw);

    // Demo renders desktop + mobile + Dark ZH without overflow
    kui_ui::step_frame(ui, dl, 288.0, 420.0, kui_number_field::demo);
    assert(kui_ui::drawlist_has_text(dl, "Seats"));
    ui.dark_mode = true;
    ui.chinese = true;
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui_ui::step_frame(ui, dl, 288.0, 420.0, kui_number_field::demo);
    assert(kui_ui::drawlist_has_text(dl, "席位"));
    kui_ui::set_test_clock(false);
    kui::reset_theme();
}

fn test_tag_input_two_step_backspace_utf8_error_persist_and_flip() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 1.0);

    var ti = kui_tag_input::new("tags-test", "Tags");
    let seed: (const u8[:])[2] = ["release", "web"];
    ti = ti.with_tags(seed);
    var last_ev = kui_tag_input::TagsChanged {};

    fn render_ti(u: kui_ui::Ui&) -> kui_ui::El {
        let el, ev = ti.render(u);
        last_ev = ev;
        kui_ui::div(u).size_full().flex_col().items_start().p(16.0).child(el)
    }

    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_ti);
    assert(ti.tags().len == 2 && ti.tag_at(0) == "release" && ti.tag_at(1) == "web");

    // Duplicate tag sets error; removing a tag preserves error until next add()!
    ui.set_focus(ti.draft.id, true);
    kui_ui::type_text(ui, "RELEASE");
    kui_ui::press_key(ui, "Return");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_ti);
    assert(ti.error.len > 0 && ti.tags().len == 2);

    // Clear draft, two-press Backspace in empty draft removes last tag while preserving error
    ti.draft.set_text("");
    kui_ui::press_key(ui, "Backspace");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_ti);
    assert(ti.armed && ti.tags().len == 2);

    kui_ui::press_key(ui, "Backspace");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_ti);
    assert(!ti.armed && ti.tags().len == 1 && last_ev.changed);
    assert(ti.error.len > 0); // error preserved until next add()

    // Adding a fresh UTF-8 tag clears error; long Chinese tag clips cleanly on UTF-8 boundary
    kui_ui::type_text(ui, "移动端，");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_ti);
    assert(ti.tags().len == 2 && ti.error.len == 0 && ti.tag_at(1) == "移动端");

    ti.push_tag_raw("一二三四五六七八九十一二三四五六七八九十一二三四五六七八九十", false);
    let clipped = ti.tag_at(2);
    assert(clipped.len <= 64 && (clipped.len % 3) == 0); // valid UTF-8 boundary (3 bytes per CJK char)

    // Reduced motion settles FLIP/presence immediately
    ui.reduced_motion = true;
    kui_ui::step_frame(ui, dl, 288.0, 420.0, render_ti);
    assert(!ui.needs_redraw);

    // Demo Dark ZH
    ui.chinese = true;
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui_ui::step_frame(ui, dl, 288.0, 420.0, kui_tag_input::demo);
    assert(kui_ui::drawlist_has_text(dl, "项目标签"));
    kui_ui::set_test_clock(false);
    kui::reset_theme();
}

fn test_choices_radio_segmented_and_chip_group_resource_list() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;

    // 1. RadioGroup with stable host keys, disabled item, and description footer
    let ropts: kui::FormOption[3] = [
        kui::FormOption { value: "k_a", label: "Alpha", description: "First mode" },
        kui::FormOption { value: "k_b", label: "Beta", description: "Unavailable", disabled: true },
        kui::FormOption { value: "k_c", label: "Gamma", description: "Third mode" },
    ];
    let rinit: (const u8[:])[1] = ["k_a"];
    var rg = kui_radio_group::new("rg-parity", "Mode");
    let _ = rg.with_description("Choose review mode.");
    let _ = rg.with_selected(ropts, rinit);

    fn render_rg(u: kui_ui::Ui&) -> kui_ui::El {
        let el, _ = kui_radio_group::render_options(rg, u, ropts);
        kui_ui::div(u).size_full().flex_col().items_start().p(12.0).child(el)
    }

    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_rg);
    assert(rg.selected_key(ropts) == "k_a");
    assert(kui_ui::drawlist_has_text(dl, "Choose review mode."));
    let r0 = kui::form_choices_option_id("rg-parity", 0);
    ui.set_focus(r0, true);
    kui_ui::press_key(ui, "Down");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_rg);
    // Skips disabled k_b -> lands on k_c!
    assert(rg.selected_key(ropts) == "k_c");

    // 2. SegmentedControl fits inside narrow 148px slot cleanly (not viewport-coupled!)
    let sopts: kui::FormOption[2] = [
        kui::FormOption { value: "mac", label: "Mac" },
        kui::FormOption { value: "win", label: "Windows" },
    ];
    let sinit: (const u8[:])[1] = ["mac"];
    var sc = kui_segmented_control::new("sc-slot", "Platform");
    let _ = sc.with_selected(sopts, sinit);
    fn render_sc(u: kui_ui::Ui&) -> kui_ui::El {
        let el, _ = kui_segmented_control::render_options(sc, u, sopts);
        kui_ui::div(u).size_full().flex_col().items_start().p(12.0)
            .child(kui_ui::div(u).w(148.0).child(el))
    }
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_sc);
    let sc_b = ui.bounds_of(kui_ui::eid_hash("sc-slot"));
    assert(abs(sc_b.size.width - 148.0) < 0.5);

    // 3. ChipGroup: new() starts EMPTY; demo renders 7-item bilingual resource list + empty state
    var empty_cg = kui_chip_group::new("cg-empty", "Topics");
    assert(empty_cg.selected().len == 0 && empty_cg.selected_mask == 0);

    kui_ui::step_frame(ui, dl, 720.0, 620.0, kui_chip_group::demo);
    // Initial selection is "motion" -> matches motion resources, NOT "No matching resources"
    assert(kui_ui::drawlist_has_text(dl, "Spring curves and reduced motion"));
    assert(!kui_ui::drawlist_has_text(dl, "No matching resources"));

    // Click "+5 more" to reveal all chips, switch to One topic, click "Icons" (index 10) -> empty state!
    let more_id = kui::form_choices_more_id("topics");
    let one_id = kui_ui::eid_child(kui_ui::eid_hash("demo:chip-group"), "one-topic");
    assert(kui_ui::click_eid(ui, more_id));
    kui_ui::step_frame(ui, dl, 720.0, 620.0, kui_chip_group::demo);
    assert(kui_ui::drawlist_has_text(dl, "Icons"));

    assert(kui_ui::click_eid(ui, one_id));
    kui_ui::step_frame(ui, dl, 720.0, 620.0, kui_chip_group::demo);
    let icons_id = kui::form_choices_option_id("topics", 10);
    assert(kui_ui::click_eid(ui, icons_id));
    kui_ui::step_frame(ui, dl, 720.0, 620.0, kui_chip_group::demo);
    assert(kui_ui::drawlist_has_text(dl, "No matching resources"));

    // Dark ZH check on mobile 288px
    ui.chinese = true;
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui_ui::step_frame(ui, dl, 288.0, 620.0, kui_chip_group::demo);
    assert(kui_ui::drawlist_has_text(dl, "没有匹配的资源"));
    kui::reset_theme();
}

fn test_slider_detents_negative_fraction_shift_aria_and_mobile() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 1.0);

    // Negative fraction keeps '-' sign!
    assert(kui_slider::format_slider_val("", "", -0.5) == "-0.5");
    assert(kui_slider::format_slider_val("$", "", -0.25) == "-$0.25");

    let raw_detents: f64[5] = [-10.0, 25.0, 25.2, 50.0, 150.0];
    var sl = kui_slider::new("sl-test", "Gain", 0.0, 100.0, 1.0, kui_slider::SlideValue { low: 50.0 })
        .with_suffix("%")
        .with_detents(raw_detents);
    // Out-of-range -10 and 150 filtered out, 25.2 snapped to 25 and deduplicated -> [25.0, 50.0]
    assert(sl.detents.len == 2 && sl.detents[0] == 25.0 && sl.detents[1] == 50.0);

    let base = kui_ui::eid_hash("sl-test");
    let thumb0_id = kui_ui::eid_child(base, "thumb0");

    fn render_sl(u: kui_ui::Ui&) -> kui_ui::El {
        let el, _ = sl.render(u);
        kui_ui::div(u).size_full().flex_col().items_start().p(16.0).child(el)
    }

    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_sl);
    // Check numeric ARIA attributes on thumb
    let tn = find_node_by_eid(ui, thumb0_id);
    assert(tn >= 0);
    assert(ui.nodes[tn].style.has_aria_numeric && abs(ui.nodes[tn].style.aria_numeric - 50.0) < 0.01);
    assert(ui.nodes[tn].style.has_aria_min && ui.nodes[tn].style.aria_min == 0.0);
    assert(ui.nodes[tn].style.has_aria_max && ui.nodes[tn].style.aria_max == 100.0);
    assert(ui.nodes[tn].style.has_aria_step && ui.nodes[tn].style.aria_step == 1.0);

    // Normal Right steps +1; Shift+Right steps +10!
    ui.set_focus(thumb0_id, true);
    kui_ui::press_key(ui, "Right");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_sl);
    assert(abs(sl.value().low - 51.0) < 0.01);

    kui_ui::press_key(ui, "Right", true);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_sl);
    assert(abs(sl.value().low - 61.0) < 0.01);

    // set_low works and clamps
    assert(sl.set_low(12.0) && abs(sl.value().low - 12.0) < 0.01);

    // Demo on narrow 288px viewport must NOT overflow
    ui.reduced_motion = true;
    kui_ui::step_frame(ui, dl, 288.0, 420.0, kui_slider::demo);
    let bud_b = ui.bounds_of(kui_ui::eid_hash("kui-slider-budget"));
    assert(bud_b.size.width <= 288.0);
    ui.chinese = true;
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui_ui::step_frame(ui, dl, 288.0, 420.0, kui_slider::demo);
    assert(kui_ui::drawlist_has_text(dl, "预算"));
    kui_ui::set_test_clock(false);
    kui::reset_theme();
}

fn test_mention_input_overlay_enter_shift_enter_cursor_reconcile_and_cjk() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 1.0);

    let items: kui_mention_input::Mention[2] = [
        kui_mention_input::Mention { id: "emma", label: "Emma Collins", trigger: '@', detail_en: "Designer", detail_zh: "设计师" },
        kui_mention_input::Mention { id: "launch", label: "launch", trigger: '#', detail_en: "Release", detail_zh: "发布" },
    ];
    var mi = kui_mention_input::new("Update", items).with_details(true);
    var last_ev = kui_mention_input::MentionEvent.None;

    fn render_mi(u: kui_ui::Ui&) -> kui_ui::El {
        let el, ev = mi.render(u);
        last_ev = ev;
        kui_ui::div(u).size_full().flex_col().items_start().p(16.0).child(el)
    }

    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_mi);
    let base_h = ui.bounds_of(kui_ui::eid_hash("mention-input")).size.height;

    // CJK trigger boundary '（@' opens floating .overlay() popup WITHOUT changing in-flow root height!
    ui.set_focus(mi.editor.id, true);
    kui_ui::type_text(ui, "（@em");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_mi);
    assert(mi.span_active && mi.matches.len == 1);
    assert(has_overlay_node(ui));
    assert(abs(ui.bounds_of(kui_ui::eid_hash("mention-input")).size.height - base_h) < 1.0);

    // Return picks Emma Collins
    kui_ui::press_key(ui, "Return");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_mi);
    assert(last_ev == kui_mention_input::MentionEvent.Picked);
    let v1 = mi.value();
    assert(v1.mention_count == 1 && v1.mentions[0].id == "emma");

    // Edit Unicode text BEFORE token -> token offsets shift and stay intact!
    let orig_start = mi.tokens[0].start;
    mi.editor.cursor = 0;
    kui_ui::type_text(ui, "你好 ");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_mi);
    assert(mi.tokens.len == 1 && mi.tokens[0].start == orig_start + 7); // "你好 " = 7 UTF-8 bytes

    // Shift+Enter inserts newline (does NOT post!)
    mi.editor.cursor = mi.editor.value.len;
    kui_ui::press_key(ui, "Return", true);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_mi);
    assert(last_ev != kui_mention_input::MentionEvent.Submitted);
    assert(find(mi.editor.text_value(), "\n") >= 0);

    // Atomic token Backspace deletes the ENTIRE @Emma Collins token in 1 press!
    mi.editor.cursor = mi.tokens[0].end;
    kui_ui::press_key(ui, "Backspace");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_mi);
    assert(mi.tokens.len == 0 && find(mi.editor.text_value(), "Emma") < 0);

    // Plain Enter posts!
    kui_ui::press_key(ui, "Return");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_mi);
    assert(last_ev == kui_mention_input::MentionEvent.Submitted && mi.posted.len == 1);

    // Demo mobile + Dark ZH + reduced motion
    ui.reduced_motion = true;
    ui.chinese = true;
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui_ui::step_frame(ui, dl, 288.0, 420.0, kui_mention_input::demo);
    assert(kui_ui::drawlist_has_text(dl, "回车发布"));
    kui_ui::set_test_clock(false);
    kui::reset_theme();
}

fn test_emoji_catalog_skin_tones_ranked_search_and_symbol_picker() {
    // 1. Catalog column 6 skin tones + case-insensitive 4-tier ranked search (ASCII + Chinese)
    let wave_hits = kui::search_emojis("WAVE", -1, 10);
    assert(wave_hits.len >= 1 && wave_hits[0].glyph == "👋");
    assert(kui::emoji_with_tone(wave_hits[0], 0) == "👋");
    assert(kui::emoji_with_tone(wave_hits[0], 1) == "👋🏻");
    assert(kui::emoji_with_tone(wave_hits[0], 5) == "👋🏿");

    let rocket_hits = kui::search_emojis("  rOcKeT ", -1, 5);
    assert(rocket_hits.len >= 1 && rocket_hits[0].glyph == "🚀");
    let zh_hits = kui::search_emojis("火箭", -1, 5);
    assert(zh_hits.len >= 1 && zh_hits[0].glyph == "🚀");
    let all_cat = kui::search_emojis("", -1, 0);
    assert(all_cat.len >= 1800);

    // 2. Reusable SymbolPicker starts CLOSED, floats above trigger, applies skin tone, respects Shift, Escape priority
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;

    var sp = kui_emoji_picker::standard("ep-unit");
    assert(!sp.open);
    var last_pick = kui_emoji_picker::SymbolPicked {};

    fn render_sp(u: kui_ui::Ui&) -> kui_ui::El {
        let el, ev = sp.render(u);
        last_pick = ev;
        kui_ui::div(u).size_full().flex_col().items_start().pt(360.0).pl(20.0).child(el)
    }

    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_sp);
    assert(!sp.open);

    // Click trigger -> opens floating overlay popup above trigger
    assert(kui_ui::click_eid(ui, kui_emoji_picker::picker_trigger_id("ep-unit")));
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_sp);
    assert(sp.open && has_overlay_node(ui));

    // Select skin tone 1 (Light)
    assert(kui_ui::click_eid(ui, kui_emoji_picker::picker_tone_btn_id("ep-unit")));
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_sp);
    assert(sp.tone_open);
    assert(kui_ui::click_eid(ui, kui_emoji_picker::picker_tone_opt_id("ep-unit", 1)));
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_sp);
    assert(!sp.tone_open && sp.prefs.tone == 1);

    // Search "wave" (case-insensitive) -> cell 0 is 👋🏻!
    ui.set_focus(sp.search_ed.id, true);
    kui_ui::type_text(ui, "wave");
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_sp);
    assert(sp.search_ed.text_value() == "wave");
    assert(kui_ui::drawlist_has_text(dl, "👋🏻"));

    // Shift+click keeps picker open and emits toned emoji!
    assert(click_eid_shift(ui, kui_emoji_picker::picker_cell_id("ep-unit", 0), true));
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_sp);
    assert(last_pick.picked && last_pick.keep_open && last_pick.text == "👋🏻" && sp.open);
    assert(sp.prefs.recents.len == 1);

    // Escape clears search query FIRST while keeping picker open!
    kui_ui::press_key(ui, "Escape");
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_sp);
    assert(sp.open && sp.search_ed.text_value().len == 0);
    assert(kui_ui::drawlist_has_text(dl, "Recently used"));

    // Normal click closes picker!
    assert(click_eid_shift(ui, kui_emoji_picker::picker_cell_id("ep-unit", 0), false));
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_sp);
    assert(last_pick.picked && !last_pick.keep_open && !sp.open);

    // Demo on mobile 288px + Dark ZH (starts closed, no overflow!)
    ui.chinese = true;
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui_ui::step_frame(ui, dl, 288.0, 480.0, kui_emoji_picker::demo);
    assert(kui_ui::drawlist_has_text(dl, "按住 Shift 可连续选择"));
    assert(!has_overlay_node(ui));
    kui::reset_theme();
}

fn test_color_picker_reusable_closed_gradients_shift_hex_blur_and_unlimited_swatches() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;

    let presets: u32[2] = [0x17171a, 0x2f6bff];
    var cp = kui_color_picker::new("cp-unit", "Brand", kui_color_picker::ColorValue { rgb: 0x2f6bff })
        .with_swatches(presets);
    assert(!cp.open);
    assert(cp.value().rgb == 0x2f6bff);

    let base = kui_ui::eid_hash("cp-unit");
    let trig_id = kui_ui::eid_child(base, "trigger");
    let sv_id = kui_ui::eid_child(base, "sv");
    let hue_id = kui_ui::eid_child(base, "hue");
    let save_id = kui_ui::eid_child(base, "save");

    fn render_cp(u: kui_ui::Ui&) -> kui_ui::El {
        let el, _ = cp.render(u);
        kui_ui::div(u).size_full().flex_col().items_start().p(16.0).child(el)
    }

    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_cp);
    assert(!cp.open);

    // Click trigger opens popover with smooth gradient quads (not blocky tris!)
    assert(kui_ui::click_eid(ui, trig_id));
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_cp);
    assert(cp.open);
    var grad_quads: i64 = 0;
    var qi: i64 = 0;
    while qi < dl.quads.len {
        if dl.quads[qi].has_gradient { grad_quads += 1; }
        qi += 1;
    }
    assert(grad_quads >= 8); // 2 SV gradients + 6 Hue gradient stops!

    // Keyboard step on Hue: normal 0.01 vs Shift 0.10
    let h0 = cp.h;
    ui.set_focus(hue_id, true);
    kui_ui::press_key(ui, "Right", false);
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_cp);
    assert(abs((cp.h - h0) - 0.01) < 0.002);

    kui_ui::press_key(ui, "Right", true);
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_cp);
    assert(abs((cp.h - h0) - 0.11) < 0.002);

    // Keyboard step on SV: Shift+Left -0.10
    let s0 = cp.s;
    ui.set_focus(sv_id, true);
    kui_ui::press_key(ui, "Left", true);
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_cp);
    assert(abs((s0 - cp.s) - 0.10) < 0.002);

    // Inline HEX editor commits on Blur and reverts invalid hex on Blur
    ui.set_focus(cp.hex_ed.id, true);
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_cp);
    cp.hex_ed.set_text("#11AA55");
    ui.clear_focus();
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_cp);
    assert(cp.value().rgb == 0x11aa55);

    ui.set_focus(cp.hex_ed.id, true);
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_cp);
    cp.hex_ed.set_text("NOTHEX");
    ui.clear_focus();
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_cp);
    assert(cp.value().rgb == 0x11aa55 && cp.hex_ed.text_value() == "#11AA55");

    // Unlimited saved swatches (> 4 new saved swatches!)
    let extra: u32[6] = [0x112233, 0x223344, 0x334455, 0x445566, 0x556677, 0x667788];
    var ei: i64 = 0;
    while ei < 6 {
        cp.set_value(kui_color_picker::ColorValue { rgb: extra[ei] });
        kui_ui::step_frame(ui, dl, 720.0, 480.0, render_cp);
        assert(kui_ui::click_eid(ui, save_id));
        kui_ui::step_frame(ui, dl, 720.0, 480.0, render_cp);
        ei += 1;
    }
    assert(cp.swatches.len == 8);

    // Escape closes and refocuses trigger
    kui_ui::press_key(ui, "Escape");
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_cp);
    assert(!cp.open && ui.is_focused(trig_id));

    // Demo Dark ZH on mobile 288px
    ui.chinese = true;
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui_ui::step_frame(ui, dl, 288.0, 420.0, kui_color_picker::demo);
    assert(kui_ui::drawlist_has_text(dl, "强调色"));
    kui::reset_theme();
}

fn test_shortcut_recorder_mod_return_held_preview_blur_cancel_and_preview_slots() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;

    let conflicts: kui_shortcut_recorder::ShortcutBinding[1] = [
        kui_shortcut_recorder::binding_new("Create issue", "Alt+N"),
    ];
    var rec = kui_shortcut_recorder::new("rec-unit", "Command menu", "Mod+K")
        .with_conflicts(conflicts);
    let base = kui_ui::eid_hash("rec-unit");
    let rec_id = kui_ui::eid_child(base, "record");

    fn render_rec(u: kui_ui::Ui&) -> kui_ui::El {
        let el, _ = rec.render(u);
        kui_ui::div(u).size_full().flex_col().items_start().p(16.0).child(el)
    }

    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_rec);
    let v0, hv0 = rec.value();
    assert(hv0 && v0 == "Mod+K");

    // Click to start recording -> Mod+Return captured cleanly (P1 modifier guard!)
    assert(kui_ui::click_eid(ui, rec_id));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_rec);
    assert(rec.is_recording());

    // Live held-modifier preview shows ⌘ while Meta is held down!
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyDown, meta: true, .. }, "Meta");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_rec);
    assert(rec.is_recording() && rec.held_meta);
    assert(!kui_ui::drawlist_has_text(dl, "Press keys"));

    // Now press Meta+Return -> commits Cmd+RETURN cleanly!
    press_key_mods(ui, "Return", false, false, false, true);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_rec);
    assert(!rec.is_recording());
    let v1, hv1 = rec.value();
    assert(hv1 && kui_shortcut_recorder::platform_matches(rec.platform, v1, "Mod+Return"));

    // Record conflict Alt+N -> enters pending candidate -> Escape cancels candidate!
    assert(kui_ui::click_eid(ui, rec_id));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_rec);
    press_key_mods(ui, "n", false, true, false, false);
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_rec);
    assert(rec.has_candidate && !rec.is_recording());
    ui.set_focus(rec_id, true);
    kui_ui::press_key(ui, "Escape");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_rec);
    assert(!rec.has_candidate);

    // Focused Backspace clears shortcut when not recording!
    ui.set_focus(rec_id, true);
    kui_ui::press_key(ui, "Backspace");
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_rec);
    let _, hv2 = rec.value();
    assert(!hv2);

    // Blur cancels recording cleanly (never gets stuck!)
    assert(kui_ui::click_eid(ui, rec_id));
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_rec);
    assert(rec.is_recording());
    ui.clear_focus();
    kui_ui::step_frame(ui, dl, 720.0, 420.0, render_rec);
    assert(!rec.is_recording());

    // Demo: preview_slot isolation + SegmentedControl platform switcher + test-shortcut click focuses without toggling!
    ui.preview_slot = 3;
    kui_ui::step_frame(ui, dl, 720.0, 560.0, kui_shortcut_recorder::demo);
    assert(kui_ui::drawlist_has_text(dl, "Shortcuts"));
    let plat_b = ui.bounds_of(kui_ui::eid_hash("sc-platform"));
    assert(abs(plat_b.size.width - 148.0) < 0.5);

    let test_id = kui_ui::eid_hash("test-shortcut");
    assert(kui_ui::click_eid(ui, test_id));
    kui_ui::step_frame(ui, dl, 720.0, 560.0, kui_shortcut_recorder::demo);
    assert(!kui_ui::drawlist_has_text(dl, "Command menu opened"));
    press_key_mods(ui, "k", false, false, false, true);
    kui_ui::step_frame(ui, dl, 720.0, 560.0, kui_shortcut_recorder::demo);
    assert(kui_ui::drawlist_has_text(dl, "Command menu opened"));

    // Separate preview_slot 4 stays isolated (not opened!)
    var ui2 = kui_ui::Ui { .. };
    kui::init(ui2);
    ui2.preview_slot = 4;
    ui2.chinese = true;
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui_ui::step_frame(ui2, dl, 288.0, 620.0, kui_shortcut_recorder::demo);
    assert(kui_ui::drawlist_has_text(dl, "快捷键"));
    assert(!kui_ui::drawlist_has_text(dl, "命令菜单已打开"));
    kui::reset_theme();
}

fn test_calendar_and_date_picker_bounds_floating_close_delay_and_narrow() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 5.0);

    // 1. Calendar: auto-swaps lo > hi bounds, narrow < 260px header stacking, keyboard nav
    let d_today = kui::CivilDate { year: 2026, month: 10, day: 14 };
    let d_min = kui::CivilDate { year: 2026, month: 10, day: 10 };
    let d_max = kui::CivilDate { year: 2026, month: 10, day: 20 };
    var cal = kui_calendar::new("cal-unit", "Schedule", d_today)
        .with_bounds(true, d_max, true, d_min) // reversed intentionally -> auto-swaps!
        .with_date(kui::CivilDate { year: 2026, month: 10, day: 15 })
        .with_description("Select an October date.");
    assert(kui::date_eq(cal.min_date, d_min) && kui::date_eq(cal.max_date, d_max));

    fn render_cal(u: kui_ui::Ui&) -> kui_ui::El {
        let el, _ = cal.render(u);
        kui_ui::div(u).size_full().flex_col().items_start().p(8.0).child(el)
    }

    // Narrow 260px viewport renders cleanly with zero overflow!
    kui_ui::step_frame(ui, dl, 260.0, 420.0, render_cal);
    assert(ui.bounds_of(kui_ui::eid_hash("cal-unit")).size.width <= 260.0);
    assert(kui_ui::drawlist_has_text(dl, "October 2026"));
    assert(kui_ui::drawlist_has_text(dl, "Today"));

    // 2. DatePicker: max_date enforced, Today respects min_date, floating FormReveal popup, 0.30s close delay!
    let dp_min = kui::CivilDate { year: 2026, month: 10, day: 16 };
    let dp_max = kui::CivilDate { year: 2026, month: 10, day: 22 };
    var dp = kui_date_picker::new("dp-unit", "Handoff", d_today)
        .with_bounds(true, dp_min, true, dp_max)
        .with_date(kui::CivilDate { year: 2026, month: 10, day: 17 })
        .with_description("Pick handoff date.");
    var last_dp_ev = kui::DateEvent {};

    fn render_dp(u: kui_ui::Ui&) -> kui_ui::El {
        let el, ev = dp.render_event(u);
        last_dp_ev = ev;
        kui_ui::div(u).size_full().flex_col().items_start().p(16.0).child(el)
    }

    kui_ui::step_frame(ui, dl, 720.0, 520.0, render_dp);
    assert(!dp.open);
    assert(kui_ui::drawlist_has_text(dl, "Pick handoff date."));
    let closed_h = ui.bounds_of(kui_ui::eid_hash("dp-unit")).size.height;

    // Open via trigger -> floating .overlay() popup (root height unchanged!)
    assert(kui_ui::click_eid(ui, kui::date_control_trigger_id("dp-unit")));
    kui_ui::step_frame(ui, dl, 720.0, 520.0, render_dp);
    assert(dp.open && has_overlay_node(ui));
    assert(abs(ui.bounds_of(kui_ui::eid_hash("dp-unit")).size.height - closed_h) < 1.0);

    // Click Today (Oct 14 < min Oct 16) -> MUST be ignored!
    assert(kui_ui::click_eid(ui, kui::date_control_today_id("dp-unit")));
    kui_ui::step_frame(ui, dl, 720.0, 520.0, render_dp);
    assert(kui::date_eq(dp.selected, kui::CivilDate { year: 2026, month: 10, day: 17 }));

    // Pick Oct 19 -> stays open for 0.30s close delay when motion enabled, then closes!
    let oct19 = kui::CivilDate { year: 2026, month: 10, day: 19 };
    assert(kui_ui::click_eid(ui, kui::date_control_day_id("dp-unit", oct19)));
    kui_ui::step_frame(ui, dl, 720.0, 520.0, render_dp);
    assert(last_dp_ev.changed && kui::date_eq(dp.selected, oct19));
    assert(dp.open); // still open during 0.30s delay!

    kui_ui::advance_test_clock(0.32);
    kui_ui::step_frame(ui, dl, 720.0, 520.0, render_dp);
    assert(!dp.open); // auto-closed after 0.30s!

    // Under ui.reduced_motion = true, picking closes IMMEDIATELY and Clear emits cleared = true
    ui.reduced_motion = true;
    assert(kui_ui::click_eid(ui, kui::date_control_trigger_id("dp-unit")));
    kui_ui::step_frame(ui, dl, 720.0, 520.0, render_dp);
    assert(dp.open);
    let oct20 = kui::CivilDate { year: 2026, month: 10, day: 20 };
    assert(kui_ui::click_eid(ui, kui::date_control_day_id("dp-unit", oct20)));
    kui_ui::step_frame(ui, dl, 720.0, 520.0, render_dp);
    assert(!dp.open && kui::date_eq(dp.selected, oct20));

    assert(kui_ui::click_eid(ui, kui::date_control_trigger_id("dp-unit")));
    kui_ui::step_frame(ui, dl, 720.0, 520.0, render_dp);
    assert(kui_ui::click_eid(ui, kui::date_control_clear_id("dp-unit")));
    kui_ui::step_frame(ui, dl, 720.0, 520.0, render_dp);
    assert(last_dp_ev.cleared && !dp.has_value && !dp.open);

    // Demo Dark ZH on mobile 288px
    ui.chinese = true;
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui_ui::step_frame(ui, dl, 288.0, 520.0, kui_calendar::demo);
    assert(kui_ui::drawlist_has_text(dl, "今天"));
    kui_ui::step_frame(ui, dl, 288.0, 520.0, kui_date_picker::demo);
    assert(kui_ui::drawlist_has_text(dl, "发布日期"));
    kui_ui::set_test_clock(false);
    kui::reset_theme();
}
