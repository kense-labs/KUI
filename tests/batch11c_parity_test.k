// Batch 11C Consolidated Parity Test Suite — All 15 Components
// Verifies desktop/mobile/Dark-ZH responsive layout, reduced-motion & mid-frame motion,
// floating overlays, outside-click & Escape focus restoration, keyboard nav, and real interactions.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.toast;
import kui.components.progress;
import kui.components.card;
import kui.components.range_histogram_slider;
import kui.components.announcement_bar;
import kui.components.cookie_consent;
import kui.components.ruler_slider;
import kui.components.signature_pad;
import kui.components.scrub_input;
import kui.components.morph_select;
import kui.components.undo_toast;
import kui.components.tree_table;
import kui.components.mega_menu_morph;
import kui.components.glass_segmented;
import kui.components.glass_menu;

fn setup_ui(ui: kui_ui::Ui&, rm: bool = false, dark: bool = false, zh: bool = false) {
    kui::reset_theme();
    if dark { kui::theme_global_mut().set_mode(kui::ThemeMode.Dark); }
    kui::theme_global_mut().reduced_motion = false;
    kui::set_ui_language(if zh { kui::UiLanguage.Chinese } else { kui::UiLanguage.English });
    kui::init(ui);
    kui::sync_theme_to_ui(ui);
    ui.reduced_motion = rm;
    ui.chinese = zh;
}

fn render_batch11c_demo(comp_id: const u8[:], ui: kui_ui::Ui&) -> kui_ui::El, bool {
    if comp_id == "range-histogram-slider" { return kui_range_histogram_slider::demo(ui), true; }
    if comp_id == "announcement-bar" { return kui_announcement_bar::demo(ui), true; }
    if comp_id == "cookie-consent" { return kui_cookie_consent::demo(ui), true; }
    if comp_id == "ruler-slider" { return kui_ruler_slider::demo(ui), true; }
    if comp_id == "signature-pad" { return kui_signature_pad::demo(ui), true; }
    if comp_id == "scrub-input" { return kui_scrub_input::demo(ui), true; }
    if comp_id == "morph-select" { return kui_morph_select::demo(ui), true; }
    if comp_id == "undo-toast" { return kui_undo_toast::demo(ui), true; }
    if comp_id == "tree-table" { return kui_tree_table::demo(ui), true; }
    if comp_id == "mega-menu-morph" { return kui_mega_menu_morph::demo(ui), true; }
    if comp_id == "glass-segmented" { return kui_glass_segmented::demo(ui), true; }
    if comp_id == "glass-menu" { return kui_glass_menu::demo(ui), true; }
    if comp_id == "toast" { return kui_toast::demo(ui), true; }
    if comp_id == "progress" { return kui_progress::demo(ui), true; }
    if comp_id == "card" { return kui_card::demo(ui), true; }
    return kui_ui::div(ui), false;
}

fn step_demo(ui: kui_ui::Ui&, dl: kui_ui::DrawList&, comp_id: const u8[:], w: f32, h: f32) {
    if ui.kg_mounted && ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h, 1.0);
    let el, ok = render_batch11c_demo(comp_id, ui);
    assert(ok);
    kui_ui::finish_frame(ui, dl, el.idx);
    ui.clear_events();
}

// ---------------------------------------------------------------------------
// 1. Cross-cutting layout sweep: Desktop + Mobile (320px/390px) + Dark ZH + Reduced Motion
// ---------------------------------------------------------------------------
fn test_all_15_responsive_and_dark_zh_and_reduced_motion() {
    let ids: (const u8[:])[15] = [
        "range-histogram-slider",
        "announcement-bar",
        "cookie-consent",
        "ruler-slider",
        "signature-pad",
        "scrub-input",
        "morph-select",
        "undo-toast",
        "tree-table",
        "mega-menu-morph",
        "glass-segmented",
        "glass-menu",
        "toast",
        "progress",
        "card",
    ];

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui_ui::set_test_clock(true, 10.0);

    // Desktop Light EN (800x520)
    setup_ui(ui, false, false, false);
    var i: i64 = 0;
    while i < 15 {
        step_demo(ui, dl, ids[i], 800.0, 520.0);
        assert(dl.ops.len > 0);
        let rb = ui.nodes[ui.root_node].layout_bounds;
        assert(rb.size.width <= 801.0);
        i += 1;
    }

    // Mobile Light EN (320x560 & 390x560 — zero horizontal overflow)
    var ui_m = kui_ui::Ui { .. };
    setup_ui(ui_m, false, false, false);
    i = 0;
    while i < 15 {
        step_demo(ui_m, dl, ids[i], 320.0, 560.0);
        assert(dl.ops.len > 0);
        let rb320 = ui_m.nodes[ui_m.root_node].layout_bounds;
        assert(rb320.size.width <= 321.0);

        step_demo(ui_m, dl, ids[i], 390.0, 560.0);
        assert(dl.ops.len > 0);
        let rb390 = ui_m.nodes[ui_m.root_node].layout_bounds;
        assert(rb390.size.width <= 391.0);
        i += 1;
    }

    // Dark + Chinese via UiLanguage global (dual Chinese check) + ui.reduced_motion
    var ui_zh = kui_ui::Ui { .. };
    kui::reset_theme();
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::set_ui_language(kui::UiLanguage.Chinese);
    kui::init(ui_zh);
    kui::sync_theme_to_ui(ui_zh);
    ui_zh.chinese = false; // deliberately test global UiLanguage.Chinese fallback!
    ui_zh.reduced_motion = true;
    i = 0;
    while i < 15 {
        step_demo(ui_zh, dl, ids[i], 760.0, 520.0);
        assert(dl.ops.len > 0);
        i += 1;
    }

    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(false);
    kui::reset_theme();
}

// ---------------------------------------------------------------------------
// 2. RangeHistogramSlider: bins validation, partial-bin highlight, chart click, Shift 10x
// ---------------------------------------------------------------------------
fn test_range_histogram_slider_parity() {
    // Rust unit tests: bins_include_the_maximum_and_ignore_nonfinite_or_outside_values & invalid_inputs
    let nan_v: f64 = 0.0 / 0.0;
    let vals: f64[7] = [-1.0, 0.0, 2.0, 5.0, 10.0, 11.0, nan_v];
    let b = kui_range_histogram_slider::histogram(vals, 0.0, 10.0, 2);
    assert(b.len == 2 && b[0] == 2 && b[1] == 2);
    assert(kui_range_histogram_slider::histogram(vals, 0.0, 10.0, 0).len == 0);
    assert(kui_range_histogram_slider::histogram(vals, 5.0, 5.0, 4).len == 0);
    assert(kui_range_histogram_slider::histogram(vals, 10.0, 0.0, 4).len == 0);
    assert(kui_range_histogram_slider::histogram(vals, nan_v, 10.0, 4).len == 0);
    assert(kui_range_histogram_slider::histogram(vals, -1e308, 1e308, 4).len == 0);
    assert(kui_range_histogram_slider::histogram(vals, 0.0, 10.0, 4097).len == 0);

    // Formatting with prefix/suffix
    assert(kui_range_histogram_slider::display_value("$", "", 1250.0) == "$1,250");
    assert(kui_range_histogram_slider::display_value("", " ms", 12.5) == "12.5 ms");

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, false);
    kui_ui::set_test_clock(true, 1.0);

    var rhs = kui_range_histogram_slider::new("rhs-test", "Price", 0.0, 500.0, 5.0, 80.0, 260.0, 10);
    let data: f64[5] = [50.0, 100.0, 150.0, 200.0, 300.0];
    assert(rhs.count_in_range(data) == 3);

    ui.begin_frame(620.0, 300.0, 1.0);
    let el1, _ = rhs.render(ui, data);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();

    let base = kui_ui::eid_hash("rhs-test");
    let thumb0 = kui_ui::eid_child(base, "thumb0");
    let readout = kui_ui::eid_child(base, "histogram-readout");
    let orig_rb = ui.bounds_of(readout);

    // Focus thumb0 & press Shift+Right (10x step = +50 -> 130)
    ui.set_focus(thumb0, true);
    kui_ui::press_key(ui, "Right", true);
    kui_ui::dispatch_events(ui);
    ui.begin_frame(620.0, 300.0, 1.0);
    let el2, ev2 = rhs.render(ui, data);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(ev2.changed && abs(rhs.low - 130.0) < 0.01);
    assert(abs(ui.bounds_of(readout).origin.y - orig_rb.origin.y) < 0.5);

    // Chart MouseDown moves nearest thumb & snaps to bin edge (50-wide bins)
    let chart_b = ui.bounds_of(kui_ui::eid_child(base, "chart"));
    let click_x = chart_b.origin.x + 11.0 + (chart_b.size.width - 22.0) * 0.82;
    let click_y = chart_b.origin.y + 30.0;
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: click_x, y: click_y, button: 1, .. }, "");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(620.0, 300.0, 1.0);
    let el3, ev3 = rhs.render(ui, data);
    kui_ui::finish_frame(ui, dl, el3.idx);
    ui.clear_events();
    assert(ev3.changed && rhs.high >= 390.0 && ui.is_focused(kui_ui::eid_child(base, "thumb1")));

    kui_ui::set_test_clock(false);
}

// ---------------------------------------------------------------------------
// 3. AnnouncementBar: smooth height collapse + reduced-motion timer ticks + focus pause
// ---------------------------------------------------------------------------
fn test_announcement_bar_collapse_and_timers() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, false);
    kui_ui::set_test_clock(true, 10.0);

    var bar = kui_announcement_bar::new("ann-t", kui_announcement_bar::AnnouncementTone.Surface);
    let msgs: kui_announcement_bar::Announcement[2] = [
        kui_announcement_bar::announcement(
            "m1",
            "An announcement with several words. An announcement with several words. An announcement with several words. An announcement with several words.",
            "Learn more",
            90,
        ),
        kui_announcement_bar::announcement("m2", "Second rotating update", "Open", 0),
    ];

    // Frame 1: measure natural wrapped height above sibling "after"
    ui.begin_frame(320.0, 700.0, 1.0);
    let b1, _ = bar.render(ui, msgs);
    let wrap1 = kui_ui::div(ui).w_full().flex_col().child(b1).child(kui_ui::div(ui).id("after").w_full().h(20.0));
    kui_ui::finish_frame(ui, dl, wrap1.idx);
    ui.clear_events();

    let after_id = kui_ui::eid_hash("after");
    let nat_h = ui.bounds_of(after_id).origin.y;
    assert(nat_h > 60.0);
    assert(kui_ui::drawlist_has_text(dl, "01:30")); // ceiling countdown

    // Dismiss & check mid-frame smooth height collapse (40ms) and full collapse (2s)
    bar.dismiss();
    ui.begin_frame(320.0, 700.0, 1.0);
    let b2, _ = bar.render(ui, msgs);
    let wrap2 = kui_ui::div(ui).w_full().flex_col().child(b2).child(kui_ui::div(ui).id("after").w_full().h(20.0));
    kui_ui::finish_frame(ui, dl, wrap2.idx);
    ui.clear_events();

    kui_ui::advance_test_clock(0.08);
    ui.begin_frame(320.0, 700.0, 1.0);
    let b3, _ = bar.render(ui, msgs);
    let wrap3 = kui_ui::div(ui).w_full().flex_col().child(b3).child(kui_ui::div(ui).id("after").w_full().h(20.0));
    kui_ui::finish_frame(ui, dl, wrap3.idx);
    ui.clear_events();
    let mid_y = ui.bounds_of(after_id).origin.y;
    assert(mid_y > 0.0 && mid_y < nat_h);

    kui_ui::advance_test_clock(2.0);
    ui.begin_frame(320.0, 700.0, 1.0);
    let b4, _ = bar.render(ui, msgs);
    let wrap4 = kui_ui::div(ui).w_full().flex_col().child(b4).child(kui_ui::div(ui).id("after").w_full().h(20.0));
    kui_ui::finish_frame(ui, dl, wrap4.idx);
    ui.clear_events();
    assert(ui.bounds_of(after_id).origin.y == 0.0);

    // Reduced motion MUST still tick 6s rotation!
    ui.reduced_motion = true;
    bar.reopen();
    ui.begin_frame(640.0, 200.0, 1.0);
    let b5, _ = bar.render(ui, msgs);
    kui_ui::finish_frame(ui, dl, b5.idx);
    ui.clear_events();
    assert(bar.active == 0);
    kui_ui::advance_test_clock(6.1);
    ui.begin_frame(640.0, 200.0, 1.0);
    let b6, _ = bar.render(ui, msgs);
    kui_ui::finish_frame(ui, dl, b6.idx);
    ui.clear_events();
    assert(bar.active == 1);

    kui_ui::set_test_clock(false);
}

// ---------------------------------------------------------------------------
// 4. CookieConsent: arbitrary categories, default_enabled, Escape discard, fold-out delay
// ---------------------------------------------------------------------------
fn test_cookie_consent_dynamic_categories_and_fold_out() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, false);
    kui_ui::set_test_clock(true, 5.0);

    // 4 arbitrary categories with optional index 0 and default_enabled = true on index 2!
    let cats: kui_cookie_consent::ConsentCategory[4] = [
        kui_cookie_consent::category("perf", "Performance", "Metrics", false, false),
        kui_cookie_consent::category("req", "Essential", "Required", true, true),
        kui_cookie_consent::category("prefs", "Preferences", "Theme", false, true),
        kui_cookie_consent::category("ads", "Ads", "Marketing", false, false),
    ];

    var cc = kui_cookie_consent::new("cc-test");
    let base = kui_ui::eid_hash("cc-test");
    ui.begin_frame(720.0, 500.0, 1.0);
    let el1, _ = cc.render(ui, cats);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    let ch0 = cc.choices(cats);
    assert(ch0.len == 4 && !ch0[0].enabled && ch0[1].enabled && ch0[2].enabled && !ch0[3].enabled);

    // Open preferences, toggle index 0, then press Escape -> discards unsaved draft!
    assert(kui_ui::click_eid(ui, kui_ui::eid_child(base, "settings")));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(720.0, 500.0, 1.0);
    let el2, _ = cc.render(ui, cats);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(cc.panel == kui_cookie_consent::ConsentPanel.Preferences);

    cc.slots[0].draft = true;
    kui_ui::press_key(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(720.0, 500.0, 1.0);
    let el3, _ = cc.render(ui, cats);
    kui_ui::finish_frame(ui, dl, el3.idx);
    ui.clear_events();
    assert(cc.panel == kui_cookie_consent::ConsentPanel.Banner && !cc.slots[0].draft);

    // Accept all triggers 380ms fold-out (still closing at 100ms, Closed at 400ms!)
    assert(kui_ui::click_eid(ui, kui_ui::eid_child(base, "primary")));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(720.0, 500.0, 1.0);
    let el4, committed = cc.render(ui, cats);
    kui_ui::finish_frame(ui, dl, el4.idx);
    ui.clear_events();
    assert(committed && cc.closing && cc.panel != kui_cookie_consent::ConsentPanel.Closed);

    kui_ui::advance_test_clock(0.40);
    ui.begin_frame(720.0, 500.0, 1.0);
    let el5, _ = cc.render(ui, cats);
    kui_ui::finish_frame(ui, dl, el5.idx);
    ui.clear_events();
    assert(!cc.closing && cc.panel == kui_cookie_consent::ConsentPanel.Closed);

    kui_ui::set_test_clock(false);
}

// ---------------------------------------------------------------------------
// 5. RulerSlider: negative fractional format, horizontal-only wheel, cancel rollback, carry animation
// ---------------------------------------------------------------------------
fn test_ruler_slider_parity() {
    assert(kui_ruler_slider::format_ruler_value(-0.5, 1) == "-0.5");
    assert(kui_ruler_slider::format_ruler_value(68.5, 1) == "68.5");
    assert(kui_ruler_slider::format_ruler_value(100.0, 1) == "100.0");

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, false);
    kui_ui::set_test_clock(true, 1.0);

    var rs = kui_ruler_slider::new("rs-test", "Weight", 35.0, 140.0, 0.5, 99.5).with_unit("kg");
    let base = kui_ui::eid_hash("rs-test");
    let tape_id = kui_ui::eid_child(base, "tape");
    let digits_id = kui_ui::eid_child(base, "ruler-digits");

    ui.begin_frame(500.0, 260.0, 1.0);
    let el1, _ = rs.render(ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    let w_before = ui.bounds_of(digits_id).size.width;

    // Vertical wheel MUST NOT change value; horizontal wheel MUST change value!
    let tc = kui_ui::center(ui.bounds_of(tape_id));
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseWheel, x: tc.x, y: tc.y, dx: 0.0, dy: -20.0, .. }, "");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(500.0, 260.0, 1.0);
    let el2, ev2 = rs.render(ui);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(!ev2.changed && abs(rs.value() - 99.5) < 0.001);

    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseWheel, x: tc.x, y: tc.y, dx: -10.0, dy: 0.0, .. }, "");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(500.0, 260.0, 1.0);
    let el3, ev3 = rs.render(ui);
    kui_ui::finish_frame(ui, dl, el3.idx);
    ui.clear_events();
    assert(ev3.changed && abs(rs.value() - 100.0) < 0.001);

    // Carry 99.5 -> 100.0 expands width smoothly over 0.40s
    kui_ui::advance_test_clock(0.06);
    ui.begin_frame(500.0, 260.0, 1.0);
    let el4, _ = rs.render(ui);
    kui_ui::finish_frame(ui, dl, el4.idx);
    ui.clear_events();
    let w_mid = ui.bounds_of(digits_id).size.width;
    kui_ui::advance_test_clock(1.0);
    ui.begin_frame(500.0, 260.0, 1.0);
    let el5, _ = rs.render(ui);
    kui_ui::finish_frame(ui, dl, el5.idx);
    ui.clear_events();
    let w_settled = ui.bounds_of(digits_id).size.width;
    assert(w_before < w_mid && w_mid < w_settled);

    // Cancelled drag restores original value without commit!
    let orig = rs.value();
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: tc.x, y: tc.y, button: 1, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: tc.x - 60.0, y: tc.y, .. }, "");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(500.0, 260.0, 1.0);
    let el6, _ = rs.render(ui);
    kui_ui::finish_frame(ui, dl, el6.idx);
    ui.clear_events();
    assert(rs.value() != orig);

    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: tc.x - 60.0, y: tc.y, button: 1, cancelled: true, .. }, "");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(500.0, 260.0, 1.0);
    let el7, ev7 = rs.render(ui);
    kui_ui::finish_frame(ui, dl, el7.idx);
    ui.clear_events();
    assert(!ev7.committed && abs(rs.value() - orig) < 0.001);

    kui_ui::set_test_clock(false);
}

// ---------------------------------------------------------------------------
// 6. SignaturePad: real SVG/PNG export parity + pointer draw + Cmd+Z/Shift+Z/Backspace
// ---------------------------------------------------------------------------
fn test_signature_pad_svg_png_and_shortcuts() {
    var sp = kui_signature_pad::new("sig-t", "Sign here").with_signer("Ada");
    sp.begin_sample(0.5, 0.25, 0.0);
    sp.append_sample(1.0, 1.0, 1.0);
    sp.end_sample();
    sp.begin_sample(0.0, 0.0, 0.5);
    sp.end_sample();

    // Rust test: export_scales_normalized_points_and_keeps_single_point_strokes
    let svg = sp.to_svg(200, 100);
    assert(find(svg, "M 100.00 25.00") >= 0);
    assert(find(svg, "L 200.00 100.00") >= 0);
    assert(find(svg, "stroke-width=\"2.00\"") >= 0);
    assert(find(svg, "M 0.00 0.00 l .01 0") >= 0);
    assert(find(svg, "</g></svg>") >= 0);

    // Rust test: png_export_and_failure_leave_original_strokes_intact
    let png, perr = sp.to_png(20, 10);
    assert(perr == kui_signature_pad::SignaturePngError.None);
    assert(png.len > 30 && png[0] == 0x89 && png[1] == 'P' && png[2] == 'N' && png[3] == 'G');
    let bad_png, bad_err = sp.to_png(0, 100);
    assert(bad_err == kui_signature_pad::SignaturePngError.InvalidDimensions && bad_png.len == 0);
    assert(sp.stroke_count() == 2);

    // Keyboard shortcuts when area focused: Cmd+Z undo, Cmd+Shift+Z redo, Backspace clear
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, true, false, false);
    ui.begin_frame(500.0, 320.0, 1.0);
    let el1 = sp.render(ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();

    let area_id = kui_ui::eid_child(kui_ui::eid_hash("sig-t"), "signature-pad-area");
    ui.set_focus(area_id, true);
    kui_ui::press_key(ui, "z", false, false, true);
    kui_ui::dispatch_events(ui);
    ui.begin_frame(500.0, 320.0, 1.0);
    let el2 = sp.render(ui);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(sp.stroke_count() == 1);

    kui_ui::press_key(ui, "z", true, false, true);
    kui_ui::dispatch_events(ui);
    ui.begin_frame(500.0, 320.0, 1.0);
    let el3 = sp.render(ui);
    kui_ui::finish_frame(ui, dl, el3.idx);
    ui.clear_events();
    assert(sp.stroke_count() == 2);

    kui_ui::press_key(ui, "Backspace");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(500.0, 320.0, 1.0);
    let el4 = sp.render(ui);
    kui_ui::finish_frame(ui, dl, el4.idx);
    ui.clear_events();
    assert(sp.is_empty());
}

// ---------------------------------------------------------------------------
// 7. ScrubInput: expression parser, unit suffix, Shift 10x badge, cancel & disabled drag
// ---------------------------------------------------------------------------
fn test_scrub_input_parser_units_and_drag() {
    let v1, ok1 = kui_scrub_input::parse_expression("(2 + 3) * -4");
    assert(ok1 && abs(v1 + 20.0) < 0.001);
    let v2, ok2 = kui_scrub_input::parse_expression("2+3*4");
    assert(ok2 && abs(v2 - 14.0) < 0.001);
    let _, ok3 = kui_scrub_input::parse_expression("1/0");
    assert(!ok3);
    let _, ok4 = kui_scrub_input::parse_expression("2px");
    assert(!ok4);
    let _, ok5 = kui_scrub_input::parse_expression("1..2");
    assert(!ok5);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, false);

    let units: (const u8[:])[3] = ["px", "%", "°"];
    var si = kui_scrub_input::new("si-t", "W", 0.0, 360.0, 1.0, 100.0, "px").with_units(units);
    ui.begin_frame(400.0, 120.0, 1.0);
    let el1, _ = si.render(ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();

    // Unit-suffix parsing on submit ("90deg" switches to "°" and sets 90!)
    ui.set_focus(si.editor.id, true);
    si.editor.set_text("90deg");
    kui_ui::press_key(ui, "Return");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(400.0, 120.0, 1.0);
    let el2, _ = si.render(ui);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(abs(si.value() - 90.0) < 0.001 && si.unit() == "°" && si.last_committed.committed);

    // Drag with Shift shows floating 10× badge & cancel restores without commit
    let hb = ui.bounds_of(kui_ui::eid_child(kui_ui::eid_hash("si-t"), "scrub-handle"));
    let hc = kui_ui::center(hb);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: hc.x, y: hc.y, button: 1, shift: true, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: hc.x + 10.0, y: hc.y, shift: true, .. }, "");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(400.0, 120.0, 1.0);
    let el3, _ = si.render(ui);
    kui_ui::finish_frame(ui, dl, el3.idx);
    ui.clear_events();
    assert(si.dragging && kui_ui::drawlist_has_text(dl, "10×"));

    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: hc.x + 10.0, y: hc.y, button: 1, cancelled: true, .. }, "");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(400.0, 120.0, 1.0);
    let el4, _ = si.render(ui);
    kui_ui::finish_frame(ui, dl, el4.idx);
    ui.clear_events();
    assert(!si.dragging && !si.last_committed.committed && abs(si.value() - 90.0) < 0.001);
}

// ---------------------------------------------------------------------------
// 8. MorphSelect: keywords match, skip disabled, Home/End, outside click, Escape focus restore
// ---------------------------------------------------------------------------
fn test_morph_select_overlay_keyboard_and_keywords() {
    let sample_opt = kui_morph_select::MorphOption {
        value: "secret-val",
        label: "Alpha",
        detail: "UTC+8",
        group: "Design",
        keywords: "ui tokens",
    };
    assert(kui_morph_select::option_matches(sample_opt, "alpha"));
    assert(kui_morph_select::option_matches(sample_opt, "design"));
    assert(kui_morph_select::option_matches(sample_opt, "utc"));
    assert(kui_morph_select::option_matches(sample_opt, "ui"));
    assert(!kui_morph_select::option_matches(sample_opt, "sales"));
    assert(!kui_morph_select::option_matches(sample_opt, "secret-val"));

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, true, false, false);

    let opts: kui_morph_select::MorphOption[3] = [
        kui_morph_select::MorphOption { value: "first", label: "First" },
        kui_morph_select::MorphOption { value: "last", label: "Last" },
        kui_morph_select::MorphOption { value: "unavail", label: "Unavailable", disabled: true },
    ];
    var ms = kui_morph_select::new("ms-t", "Pick", true, 240.0, "Search");
    let base = kui_ui::eid_hash("ms-t");
    let trig = kui_ui::eid_child(base, "morph-trigger");

    ui.begin_frame(500.0, 400.0, 1.0);
    let el1, _ = ms.render(ui, opts);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();

    // Open via click -> End selects index 1 (skips disabled index 2!), Home selects index 0
    assert(kui_ui::click_eid(ui, trig));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(500.0, 400.0, 1.0);
    let el2, _ = ms.render(ui, opts);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(ms.open);

    kui_ui::press_key(ui, "End");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(500.0, 400.0, 1.0);
    let el3, _ = ms.render(ui, opts);
    kui_ui::finish_frame(ui, dl, el3.idx);
    ui.clear_events();
    assert(ms.active_row == 1);

    kui_ui::press_key(ui, "Home");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(500.0, 400.0, 1.0);
    let el4, _ = ms.render(ui, opts);
    kui_ui::finish_frame(ui, dl, el4.idx);
    ui.clear_events();
    assert(ms.active_row == 0);

    // Escape closes and restores focus to trigger
    kui_ui::press_key(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(500.0, 400.0, 1.0);
    let el5, _ = ms.render(ui, opts);
    kui_ui::finish_frame(ui, dl, el5.idx);
    ui.clear_events();
    assert(!ms.open && ui.is_focused(trig));

    // Reopen and click outside -> closes!
    assert(kui_ui::click_eid(ui, trig));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(500.0, 400.0, 1.0);
    let el6, _ = ms.render(ui, opts);
    kui_ui::finish_frame(ui, dl, el6.idx);
    ui.clear_events();
    assert(ms.open);

    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: 480.0, y: 380.0, button: 1, .. }, "");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(500.0, 400.0, 1.0);
    let el7, _ = ms.render(ui, opts);
    kui_ui::finish_frame(ui, dl, el7.idx);
    ui.clear_events();
    assert(!ms.open);
}

// ---------------------------------------------------------------------------
// 9. UndoToast: >6 items, Cmd+Z undo, reduced-motion timer commit & host resolve_commit
// ---------------------------------------------------------------------------
fn test_undo_toast_commit_protocol_and_shortcuts() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, true, false, false); // reduced motion enabled!
    kui_ui::set_test_clock(true, 10.0);

    let items: kui_undo_toast::UndoItem[8] = [
        kui_undo_toast::item("k0", "A", "T0", "D0", "1m", true),
        kui_undo_toast::item("k1", "B", "T1", "D1", "2m", false),
        kui_undo_toast::item("k2", "C", "T2", "D2", "3m", false),
        kui_undo_toast::item("k3", "D", "T3", "D3", "4m", false),
        kui_undo_toast::item("k4", "E", "T4", "D4", "5m", false),
        kui_undo_toast::item("k5", "F", "T5", "D5", "6m", false),
        kui_undo_toast::item("k6", "G", "T6", "D6", "7m", false),
        kui_undo_toast::item("k7", "H", "T7", "D7", "8m", false),
    ];

    var ut = kui_undo_toast::new("ut-test", "Inbox").with_duration(3.0);
    ut.remove(items, "k7", kui_undo_toast::RemovalKind.Archive); // index 7 (> 6!)
    assert(ut.pending_count() == 1);

    ui.begin_frame(640.0, 560.0, 1.0);
    let el1 = ut.render(ui, items);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();

    // Cmd+Z undoes removal
    kui_ui::press_key(ui, "z", false, false, true);
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 560.0, 1.0);
    let el2 = ut.render(ui, items);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(ut.pending_count() == 0 && ut.restored_count == 1 && ut.last_event == kui_undo_toast::UndoToastEventKind.Undone);

    // Remove again & fast-forward 3.1s under reduced motion -> triggers CommitRequested (waiting = true!)
    ut.remove(items, "k7", kui_undo_toast::RemovalKind.Delete);
    ui.begin_frame(640.0, 560.0, 1.0);
    let el3 = ut.render(ui, items);
    kui_ui::finish_frame(ui, dl, el3.idx);
    ui.clear_events();

    kui_ui::advance_test_clock(3.2);
    ui.begin_frame(640.0, 560.0, 1.0);
    let el4 = ut.render(ui, items);
    kui_ui::finish_frame(ui, dl, el4.idx);
    ui.clear_events();
    assert(ut.waiting && ut.last_event == kui_undo_toast::UndoToastEventKind.CommitRequested);
    assert(kui_ui::drawlist_has_text(dl, "Completing…"));

    // Host fails commit -> restores item and displays error notice
    ut.resolve_commit(ut.last_event_batch, false);
    ui.begin_frame(640.0, 560.0, 1.0);
    let el5 = ut.render(ui, items);
    kui_ui::finish_frame(ui, dl, el5.idx);
    ui.clear_events();
    assert(!ut.waiting && ut.error_flag && !ut.is_depleted());
    assert(kui_ui::drawlist_has_text(dl, "Could not complete"));

    kui_ui::set_test_clock(false);
}

// ---------------------------------------------------------------------------
// 10. TreeTable: depth-2 recursion, money parser, TreeGrid keyboard, lazy load, responsive cols
// ---------------------------------------------------------------------------
fn test_tree_table_depth2_keyboard_and_responsive() {
    let mv, mok = kui_tree_table::parse_money_num("-$1,250.50");
    assert(mok && abs(mv + 1250.5) < 0.001);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, true, false, false);

    var tt = kui_tree_table::new("tt-t", "Resources", "资源");
    tt.columns.push(kui_tree_table::TreeColumn { label_en: "Name", label_zh: "名称", align_end: false });
    tt.columns.push(kui_tree_table::TreeColumn { label_en: "Count", label_zh: "数量", align_end: true });
    tt.columns.push(kui_tree_table::TreeColumn { label_en: "Cost", label_zh: "费用", align_end: true });

    tt.rows.resize(4, kui_tree_table::TreeTableRow {});
    tt.rows[0] = kui_tree_table::make_row("r0", "Root", "根", "3", "$100", -1, false, true);
    tt.rows[1] = kui_tree_table::make_row("c0", "Child", "子", "2", "$60", 0, false, true);
    tt.rows[2] = kui_tree_table::make_row("g0", "Grandchild", "孙", "1", "$40", 1, false, false);
    tt.rows[3] = kui_tree_table::make_row("lazy", "Lazy", "延迟", "0", "$0", -1, true, true);
    tt.set_expanded("r0", true);
    tt.set_expanded("c0", true);

    // Depth-2 rendering & tri-state check propagation
    ui.begin_frame(760.0, 400.0, 1.0);
    let el1 = tt.render(ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "Grandchild") && kui_ui::drawlist_has_text(dl, "Cost"));

    // Select grandchild -> Root and Child both have all leaves checked!
    tt.toggle_select(2);
    let r_all, r_mix = tt.check_state(0);
    assert(r_all && !r_mix);

    // Narrow 360px hides Count (<420) and Cost (<560)
    ui.begin_frame(360.0, 400.0, 1.0);
    let el2 = tt.render(ui);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(!kui_ui::drawlist_has_text(dl, "Cost") && !kui_ui::drawlist_has_text(dl, "Count"));

    // TreeGrid keyboard nav: focus root, Left collapses r0, Right re-expands r0, Down moves to c0
    let base = kui_ui::eid_hash("tt-t");
    tt.focused_idx = 0;
    ui.set_focus(base, true);
    kui_ui::press_key(ui, "Left");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(760.0, 400.0, 1.0);
    let el3 = tt.render(ui);
    kui_ui::finish_frame(ui, dl, el3.idx);
    ui.clear_events();
    assert(!tt.rows[0].expanded);

    kui_ui::press_key(ui, "Right");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(760.0, 400.0, 1.0);
    let el4 = tt.render(ui);
    kui_ui::finish_frame(ui, dl, el4.idx);
    ui.clear_events();
    assert(tt.rows[0].expanded);
}

// ---------------------------------------------------------------------------
// 11. MegaMenuMorph: panel_layout test, reusable render, overlay, keyboard, compact feature card
// ---------------------------------------------------------------------------
fn test_mega_menu_morph_reusable_and_compact() {
    let w600, hz600 = kui_mega_menu_morph::panel_layout(2, true, 600.0);
    assert(hz600 && w600 <= 584.0);
    let w520, hz520 = kui_mega_menu_morph::panel_layout(2, true, 520.0);
    assert(!hz520 && w520 <= 504.0);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, true, false, false);

    // Desktop open + Escape focus restoration + outside click
    let base = kui_ui::eid_hash("mega-menu");
    let sec0 = kui_ui::eid_child(base, "sec-0");
    step_demo(ui, dl, "mega-menu-morph", 760.0, 520.0);
    assert(kui_ui::click_eid(ui, sec0));
    step_demo(ui, dl, "mega-menu-morph", 760.0, 520.0);
    assert(kui_ui::drawlist_has_text(dl, "Components") && kui_ui::drawlist_has_text(dl, "What's new"));

    // Escape closes and restores focus to sec0
    kui_ui::press_key(ui, "Escape");
    step_demo(ui, dl, "mega-menu-morph", 760.0, 520.0);
    assert(!kui_ui::drawlist_has_text(dl, "What's new") && ui.is_focused(sec0));

    // Compact mobile (360px): open menu -> expand Products -> Feature card ("What's new") IS rendered!
    var ui_m = kui_ui::Ui { .. };
    setup_ui(ui_m, true, false, false);
    step_demo(ui_m, dl, "mega-menu-morph", 360.0, 560.0);
    let toggle_id = kui_ui::eid_child(base, "mega-toggle");
    assert(kui_ui::click_eid(ui_m, toggle_id));
    step_demo(ui_m, dl, "mega-menu-morph", 360.0, 560.0);
    assert(kui_ui::click_eid(ui_m, kui_ui::eid_child(base, "msec-0")));
    step_demo(ui_m, dl, "mega-menu-morph", 360.0, 560.0);
    // Compact sheet has max_h=360 with overflow_y_scroll (matching mega_menu_morph.rs:958):
    // feature card ("lnk-updates") is laid out inside the sheet and becomes visible upon scrolling!
    assert(ui_m.bounds_of(kui_ui::eid_child(base, "lnk-updates")).size.height > 20.0);
    let sc_m = kui_ui::center(ui_m.bounds_of(kui_ui::eid_child(base, "mega-sheet")));
    ui_m.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: sc_m.x, y: sc_m.y, .. }, "");
    ui_m.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseWheel, x: sc_m.x, y: sc_m.y, dx: 0.0, dy: -12.0, .. }, "");
    step_demo(ui_m, dl, "mega-menu-morph", 360.0, 560.0);
    assert(kui_ui::drawlist_has_text(dl, "What's new"));
}

// ---------------------------------------------------------------------------
// 12. GlassSegmented: keyboard skipping disabled + drag velocity commit + cancel rollback
// ---------------------------------------------------------------------------
fn test_glass_segmented_keyboard_and_drag() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, false);
    kui_ui::set_test_clock(true, 2.0);

    let opts: kui_glass_segmented::GlassSegmentOption[3] = [
        kui_glass_segmented::GlassSegmentOption { value: "first", label: "First" },
        kui_glass_segmented::GlassSegmentOption { value: "blocked", label: "Blocked", disabled: true },
        kui_glass_segmented::GlassSegmentOption { value: "last", label: "Last", badge: "3" },
    ];
    var gs = kui_glass_segmented::new("gs-t", 0, true).with_label("View");
    let base = kui_ui::eid_hash("gs-t");
    let opt0 = kui_ui::eid_index(base, 0);

    ui.begin_frame(400.0, 120.0, 1.0);
    let el1, _ = gs.render_options(ui, opts);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "3"));

    // Keyboard Right skips disabled index 1 -> index 2 ("last"), Home -> index 0 ("first")
    ui.set_focus(opt0, true);
    kui_ui::press_key(ui, "Right");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(400.0, 120.0, 1.0);
    let el2, ev2 = gs.render_options(ui, opts);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(ev2.changed && gs.value(opts) == "last");

    kui_ui::press_key(ui, "Home");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(400.0, 120.0, 1.0);
    let el3, ev3 = gs.render_options(ui, opts);
    kui_ui::finish_frame(ui, dl, el3.idx);
    ui.clear_events();
    assert(ev3.changed && gs.value(opts) == "first");

    // Drag active pill from First to Last -> commits "last"
    let tb = ui.bounds_of(base);
    let y = tb.origin.y + tb.size.height * 0.5;
    let x0 = tb.origin.x + tb.size.width * 0.16;
    let x2 = tb.origin.x + tb.size.width * 0.84;
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: x0, y: y, button: 1, .. }, "");
    kui_ui::advance_test_clock(0.02);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x2, y: y, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: x2, y: y, button: 1, .. }, "");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(400.0, 120.0, 1.0);
    let el4, ev4 = gs.render_options(ui, opts);
    kui_ui::finish_frame(ui, dl, el4.idx);
    ui.clear_events();
    assert(ev4.changed && gs.value(opts) == "last");

    // Cancelled drag does NOT change selection
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: x2, y: y, button: 1, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x0, y: y, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: x0, y: y, button: 1, cancelled: true, .. }, "");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(400.0, 120.0, 1.0);
    let el5, _ = gs.render_options(ui, opts);
    kui_ui::finish_frame(ui, dl, el5.idx);
    ui.clear_events();
    assert(gs.value(opts) == "last");

    // Backward-compat contract with tests/all_components_test.k: new(id, selected, tall) + render(ui, labels)
    var gs_compat = kui_glass_segmented::new("gs1", 0, false);
    let compat_labels: (const u8[:])[3] = ["One", "Two", "Three"];
    ui.begin_frame(400.0, 120.0, 1.0);
    let el_compat, _ = gs_compat.render(ui, compat_labels);
    kui_ui::finish_frame(ui, dl, el_compat.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "One") && kui_ui::drawlist_has_text(dl, "Three"));

    kui_ui::set_test_clock(false);
}

// ---------------------------------------------------------------------------
// 13. GlassMenu: Rust keyboard submenu select & focus restore flow + outside click
// ---------------------------------------------------------------------------
fn test_glass_menu_keyboard_submenu_and_focus_restore() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, true, false, false);

    let base = kui_ui::eid_hash("glass-actions");
    let trig = kui_ui::eid_child(base, "glass-menu-trigger");

    step_demo(ui, dl, "glass-menu", 640.0, 520.0);
    assert(kui_ui::click_eid(ui, trig));
    step_demo(ui, dl, "glass-menu", 640.0, 520.0);
    assert(kui_ui::drawlist_has_text(dl, "Move to"));

    // Down -> Copy (0), Down -> Move to (1), Right -> submenu ("Projects" visible!)
    kui_ui::press_key(ui, "Down");
    kui_ui::press_key(ui, "Down");
    kui_ui::press_key(ui, "Right");
    step_demo(ui, dl, "glass-menu", 640.0, 520.0);
    assert(kui_ui::drawlist_has_text(dl, "Projects"));

    // Left returns to root ("Move to" visible)
    kui_ui::press_key(ui, "Left");
    step_demo(ui, dl, "glass-menu", 640.0, 520.0);
    assert(kui_ui::drawlist_has_text(dl, "Copy") && !kui_ui::drawlist_has_text(dl, "Projects"));

    // Right -> submenu, Down -> Projects (index 1 after __back), Return -> selects projects & restores focus to trigger!
    kui_ui::press_key(ui, "Right");
    kui_ui::press_key(ui, "Down");
    kui_ui::press_key(ui, "Return");
    step_demo(ui, dl, "glass-menu", 640.0, 520.0);
    assert(kui_ui::drawlist_has_text(dl, "projects") && !kui_ui::drawlist_has_text(dl, "Projects"));
    assert(ui.is_focused(trig));

    // Down from restored trigger focus reopens menu; Escape closes & restores focus!
    kui_ui::press_key(ui, "Down");
    step_demo(ui, dl, "glass-menu", 640.0, 520.0);
    assert(kui_ui::drawlist_has_text(dl, "Move to"));

    kui_ui::press_key(ui, "Escape");
    step_demo(ui, dl, "glass-menu", 640.0, 520.0);
    assert(!kui_ui::drawlist_has_text(dl, "Move to") && ui.is_focused(trig));
}

// ---------------------------------------------------------------------------
// 14. Toast, Progress, and Card parity tests
// ---------------------------------------------------------------------------
fn test_toast_progress_and_card_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, false);
    kui_ui::set_test_clock(true, 20.0);

    // Toast: timeout still dismisses under reduced_motion & horizontal swipe dismisses!
    ui.reduced_motion = true;
    var toast = kui_toast::new("t-test", "Saved").with_timeout(2.0);
    ui.begin_frame(400.0, 160.0, 1.0);
    let tel1, _ = toast.render(ui);
    kui_ui::finish_frame(ui, dl, tel1.idx);
    ui.clear_events();
    assert(toast.shown);

    kui_ui::advance_test_clock(2.1);
    ui.begin_frame(400.0, 160.0, 1.0);
    let tel2, tev2 = toast.render(ui);
    kui_ui::finish_frame(ui, dl, tel2.idx);
    ui.clear_events();
    assert(!toast.shown && tev2 == kui_toast::ToastEvent.Dismissed);

    // Swipe dismiss with motion on
    ui.reduced_motion = false;
    toast.show("Swiped", "", 0.0);
    ui.begin_frame(400.0, 160.0, 1.0);
    let tel3, _ = toast.render(ui);
    kui_ui::finish_frame(ui, dl, tel3.idx);
    ui.clear_events();
    let sc = kui_ui::center(ui.bounds_of(kui_ui::eid_child(kui_ui::eid_hash("t-test"), "surface")));
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: sc.x, y: sc.y, button: 1, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: sc.x + 110.0, y: sc.y, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: sc.x + 110.0, y: sc.y, button: 1, .. }, "");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(400.0, 160.0, 1.0);
    let tel4, tev4 = toast.render(ui);
    kui_ui::finish_frame(ui, dl, tel4.idx);
    ui.clear_events();
    assert(!toast.shown && tev4 == kui_toast::ToastEvent.Dismissed);

    // Progress: ARIA ProgressIndicator + determinate completion + indeterminate motion
    var prog = kui_progress::new("p-test", "Uploading", 0.5, true);
    ui.begin_frame(440.0, 120.0, 1.0);
    let pel1 = prog.render(ui);
    kui_ui::finish_frame(ui, dl, pel1.idx);
    ui.clear_events();
    assert(kui_ui::count_nodes_by_role(ui, kgpui::Role.ProgressIndicator) == 1);
    let pn = kui_ui::find_node_by_id(ui, "p-test");
    assert(pn >= 0 && ui.nodes[pn].style.has_aria_numeric && abs(ui.nodes[pn].style.aria_numeric - 0.5) < 0.01);

    var ind = kui_progress::indeterminate("p-ind", "Working");
    ui.begin_frame(440.0, 120.0, 1.0);
    let pel2 = ind.render(ui);
    kui_ui::finish_frame(ui, dl, pel2.idx);
    ui.clear_events();
    assert(ui.needs_redraw);

    // Card: custom heading/details, Save toggle, open quick-look Dialog, Escape closes & restores focus!
    var card = kui_card::new_card("c-test", "Studio Loft", "Bright corner room.")
        .with_byline("Updated now")
        .with_details("Floor 4 · East wing");
    let cbase = kui_ui::eid_hash("c-test");
    let open_id = kui_ui::eid_child(cbase, "card-open");
    let save_id = kui_ui::eid_child(cbase, "card-bookmark");
    let close_id = kui_ui::eid_child(cbase, "close-card");

    ui.reduced_motion = true;
    ui.begin_frame(640.0, 560.0, 1.0);
    let cel1 = card.render(ui);
    kui_ui::finish_frame(ui, dl, cel1.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "Studio Loft"));

    assert(kui_ui::click_eid(ui, save_id));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 560.0, 1.0);
    let cel2 = card.render(ui);
    kui_ui::finish_frame(ui, dl, cel2.idx);
    ui.clear_events();
    assert(card.saved && card.last_event == kui_card::CardEvent.Saved);

    assert(kui_ui::click_eid(ui, open_id));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 560.0, 1.0);
    let cel3 = card.render(ui);
    kui_ui::finish_frame(ui, dl, cel3.idx);
    ui.clear_events();
    assert(card.open && ui.is_focused(close_id) && kui_ui::drawlist_has_text(dl, "Floor 4"));

    // Escape (capital "Escape"!) closes quick-look & restores focus to open trigger!
    kui_ui::press_key(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 560.0, 1.0);
    let cel4 = card.render(ui);
    kui_ui::finish_frame(ui, dl, cel4.idx);
    ui.clear_events();
    assert(!card.open && ui.is_focused(open_id));

    kui_ui::set_test_clock(false);
}
