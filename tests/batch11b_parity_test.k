// Batch 11B Parity Test Suite (12 components):
// sparkline, bar_chart, activity_heatmap, line_chart, donut_chart,
// rating, billing_toggle, toggle_group, radio_cards, money_input, countdown, elastic_slider.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.sparkline;
import kui.components.bar_chart;
import kui.components.activity_heatmap;
import kui.components.line_chart;
import kui.components.donut_chart;
import kui.components.rating;
import kui.components.billing_toggle;
import kui.components.toggle_group;
import kui.components.radio_cards;
import kui.components.money_input;
import kui.components.countdown;
import kui.components.elastic_slider;

fn render_batch11b_demo(id: const u8[:], ui: kui_ui::Ui&) -> kui_ui::El, bool {
    if id == "sparkline" { return kui_sparkline::demo(ui), true; }
    if id == "bar-chart" { return kui_bar_chart::demo(ui), true; }
    if id == "activity-heatmap" { return kui_activity_heatmap::demo(ui), true; }
    if id == "line-chart" { return kui_line_chart::demo(ui), true; }
    if id == "donut-chart" { return kui_donut_chart::demo(ui), true; }
    if id == "rating" { return kui_rating::demo(ui), true; }
    if id == "billing-toggle" { return kui_billing_toggle::demo(ui), true; }
    if id == "toggle-group" { return kui_toggle_group::demo(ui), true; }
    if id == "radio-cards" { return kui_radio_cards::demo(ui), true; }
    if id == "money-input" { return kui_money_input::demo(ui), true; }
    if id == "countdown" { return kui_countdown::demo(ui), true; }
    if id == "elastic-slider" { return kui_elastic_slider::demo(ui), true; }
    return kui_ui::div(ui), false;
}

fn render_once(ui: kui_ui::Ui&, dl: kui_ui::DrawList&, w: f32, h: f32, el: kui_ui::El) {
    kui_ui::finish_frame(ui, dl, el.idx);
    ui.clear_events();
    let _ = w;
    let _ = h;
}

fn find_node_by_eid(ui: const kui_ui::Ui&, eid: u64) -> i64 {
    var i: i64 = 0;
    while i < ui.nodes.len {
        if ui.nodes[i].eid == eid { return i; }
        i += 1;
    }
    -1
}

fn count_nodes_with_role(ui: const kui_ui::Ui&, role: kgpui::Role) -> i64 {
    var cnt: i64 = 0;
    var i: i64 = 0;
    while i < ui.nodes.len {
        if ui.nodes[i].style.has_explicit_role && ui.nodes[i].style.role == role {
            cnt += 1;
        }
        i += 1;
    }
    cnt
}

fn test_all_12_desktop_mobile_and_dark_zh() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 100.0);

    let ids: (const u8[:])[12] = [
        "sparkline", "bar-chart", "activity-heatmap", "line-chart", "donut-chart",
        "rating", "billing-toggle", "toggle-group", "radio-cards",
        "money-input", "countdown", "elastic-slider",
    ];

    // 1. Desktop Light EN (800x600)
    ui.chinese = false;
    ui.reduced_motion = false;
    kui::theme_global_mut().set_mode(kui::ThemeMode.Light);
    kui::sync_theme_to_ui(ui);
    var i: i64 = 0;
    while i < 12 {
        ui.begin_frame(800.0, 600.0, 1.0);
        let el, ok = render_batch11b_demo(ids[i], ui);
        assert(ok);
        kui_ui::finish_frame(ui, dl, el.idx);
        assert(dl.ops.len > 0);
        ui.clear_events();
        i += 1;
    }

    // 2. Mobile 320px and 390px (no horizontal overflow!)
    let widths: f32[2] = [320.0, 390.0];
    var wi: i64 = 0;
    while wi < 2 {
        let vw = widths[wi];
        i = 0;
        while i < 12 {
            ui.begin_frame(vw, 680.0, 1.0);
            let el, ok = render_batch11b_demo(ids[i], ui);
            assert(ok);
            kui_ui::finish_frame(ui, dl, el.idx);
            assert(dl.ops.len > 0);
            let root_w = ui.nodes[el.idx].layout_bounds.size.width;
            assert(root_w <= vw + 2.0);
            ui.clear_events();
            i += 1;
        }
        wi += 1;
    }

    // 3. Dark + Chinese + Reduced Motion (800x600)
    ui.chinese = true;
    ui.reduced_motion = true;
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::theme_global_mut().set_accent(kui::accent_blue());
    kui::sync_theme_to_ui(ui);
    i = 0;
    while i < 12 {
        ui.begin_frame(800.0, 600.0, 1.0);
        let el, ok = render_batch11b_demo(ids[i], ui);
        assert(ok);
        kui_ui::finish_frame(ui, dl, el.idx);
        assert(dl.ops.len > 0);
        ui.clear_events();
        i += 1;
    }

    kui_ui::set_test_clock(false, 0.0);
    kui::reset_theme();
}

fn test_sparkline_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 10.0);

    // 30-day & 90-day demo samples have numbered Day labels (not bare "Day")
    let s30, _ = kui_sparkline::build_demo_samples(ui, 1);
    assert(s30.len == 30);
    assert(s30[0].label == "Day 1");
    assert(s30[29].label == "Day 30");
    let s90, _ = kui_sparkline::build_demo_samples(ui, 2);
    assert(s90.len == 90);
    assert(s90[89].label == "Day 90");

    // Mid-frame entrance animation (0.84s) vs reduced motion
    var sp = kui_sparkline::new("sp-test", "Active users").with_delta(7.2);
    ui.reduced_motion = false;
    ui.begin_frame(600.0, 300.0, 1.0);
    let el1 = sp.render(ui, s30);
    kui_ui::finish_frame(ui, dl, el1.idx);
    assert(ui.needs_redraw);
    assert(kui_ui::drawlist_has_text(dl, "Day 1"));
    assert(kui_ui::drawlist_has_text(dl, "Day 30"));
    assert(kui_ui::drawlist_has_text(dl, "+7.2%"));
    ui.clear_events();

    // Advance mid-frame (0.30s) and verify still animating
    kui_ui::advance_test_clock(0.30);
    ui.begin_frame(600.0, 300.0, 1.0);
    let el_mid = sp.render(ui, s30);
    kui_ui::finish_frame(ui, dl, el_mid.idx);
    assert(ui.needs_redraw);
    ui.clear_events();

    // Reduced motion settles immediately
    ui.reduced_motion = true;
    ui.begin_frame(600.0, 300.0, 1.0);
    let el_rm = sp.render(ui, s30);
    kui_ui::finish_frame(ui, dl, el_rm.idx);
    assert(!ui.needs_redraw);
    ui.clear_events();

    // Keyboard navigation on Role.Figure plot-area: Right, End, Home, Escape
    let plot_eid = kui_ui::eid_child(kui_ui::eid_hash("sp-test"), "plot-area");
    let pn = find_node_by_eid(ui, plot_eid);
    assert(pn >= 0 && ui.nodes[pn].style.role == kgpui::Role.Figure);

    ui.set_focus(plot_eid, true);
    kui_ui::press_key(ui, "Right");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(600.0, 300.0, 1.0);
    let el_k1 = sp.render(ui, s30);
    kui_ui::finish_frame(ui, dl, el_k1.idx);
    assert(kui_sparkline::inspected_index(sp, ui) == 1);
    assert(kui_ui::drawlist_has_text(dl, "Day 2"));
    ui.clear_events();

    kui_ui::press_key(ui, "End");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(600.0, 300.0, 1.0);
    let el_k2 = sp.render(ui, s30);
    kui_ui::finish_frame(ui, dl, el_k2.idx);
    assert(kui_sparkline::inspected_index(sp, ui) == 29);
    ui.clear_events();

    kui_ui::press_key(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(600.0, 300.0, 1.0);
    let el_k3 = sp.render(ui, s30);
    kui_ui::finish_frame(ui, dl, el_k3.idx);
    assert(kui_sparkline::inspected_index(sp, ui) == -1);
    ui.clear_events();

    // Empty-safe and single-sample dot
    let empty_s: kui::Sample[0] = [];
    ui.begin_frame(600.0, 300.0, 1.0);
    let el_empty = sp.render(ui, empty_s);
    kui_ui::finish_frame(ui, dl, el_empty.idx);
    assert(kui_ui::drawlist_has_text(dl, "No data"));
    ui.clear_events();

    let one_s: kui::Sample[1] = [kui::sample_new("Only", 42.0)];
    ui.begin_frame(600.0, 300.0, 1.0);
    let el_one = sp.render(ui, one_s);
    kui_ui::finish_frame(ui, dl, el_one.idx);
    assert(dl.vertices.len >= 6);
    ui.clear_events();

    kui_ui::set_test_clock(false, 0.0);
    kui::reset_theme();
}

fn test_bar_chart_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 20.0);

    // Generic Sample[:] render has "Daily average" KPI and NO hardcoded "min/day"
    let samples: kui::Sample[4] = [
        kui::sample_new("Mon", 30.0),
        kui::sample_new("Tue", 60.0),
        kui::sample_new("Wed", 90.0),
        kui::sample_new("Thu", 60.0),
    ];
    let bc = kui_bar_chart::new("bc-test", "Sessions");
    ui.reduced_motion = false;
    ui.begin_frame(600.0, 400.0, 1.0);
    let el1 = bc.render(ui, samples);
    kui_ui::finish_frame(ui, dl, el1.idx);
    assert(kui_ui::drawlist_has_text(dl, "Daily average"));
    assert(!kui_ui::drawlist_has_text(dl, "min/day"));
    assert(kui_ui::drawlist_has_text(dl, "60"));
    assert(ui.needs_redraw); // staggered bar entrance animating
    ui.clear_events();

    // Reduced motion stops animation
    ui.reduced_motion = true;
    ui.begin_frame(600.0, 400.0, 1.0);
    let el_rm = bc.render(ui, samples);
    kui_ui::finish_frame(ui, dl, el_rm.idx);
    assert(!ui.needs_redraw);
    ui.clear_events();

    // Keyboard navigation on plot-area
    let plot_eid = kui_ui::eid_child(kui_ui::eid_hash("bc-test"), "plot-area");
    ui.set_focus(plot_eid, true);
    kui_ui::press_key(ui, "Right");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(600.0, 400.0, 1.0);
    let el_k1 = bc.render(ui, samples);
    kui_ui::finish_frame(ui, dl, el_k1.idx);
    assert(kui_bar_chart::inspected_index(bc, ui) == 1);
    assert(kui_ui::drawlist_has_text(dl, "Tue   60"));
    ui.clear_events();

    // Demo RangeBar Week -> Month switch
    ui.begin_frame(600.0, 400.0, 1.0);
    let d1 = kui_bar_chart::demo(ui);
    kui_ui::finish_frame(ui, dl, d1.idx);
    ui.clear_events();
    let month_btn = kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash("bar-chart-demo"), "rng"), 1);
    assert(kui_ui::click_eid(ui, month_btn));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(600.0, 400.0, 1.0);
    let d2 = kui_bar_chart::demo(ui);
    kui_ui::finish_frame(ui, dl, d2.idx);
    assert(kui_ui::drawlist_has_text(dl, "Aug 23"));
    ui.clear_events();

    kui_ui::set_test_clock(false, 0.0);
    kui::reset_theme();
}

fn test_activity_heatmap_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 30.0);

    // Demo renders 12 months, Less/More legend, entrance wave animation, and NO hardcoded "contributions in"
    ui.reduced_motion = false;
    ui.begin_frame(640.0, 400.0, 1.0);
    let d1 = kui_activity_heatmap::demo(ui);
    kui_ui::finish_frame(ui, dl, d1.idx);
    assert(ui.needs_redraw);
    assert(kui_ui::drawlist_has_text(dl, "Jan"));
    assert(kui_ui::drawlist_has_text(dl, "Dec"));
    assert(kui_ui::drawlist_has_text(dl, "Less"));
    assert(kui_ui::drawlist_has_text(dl, "More"));
    assert(!kui_ui::drawlist_has_text(dl, "contributions in"));
    assert(kui_ui::drawlist_has_text(dl, "2025-01-01"));
    assert(kui_ui::drawlist_has_text(dl, "2025-12-31"));
    ui.clear_events();

    // Reduced motion settles
    ui.reduced_motion = true;
    ui.begin_frame(640.0, 400.0, 1.0);
    let d_rm = kui_activity_heatmap::demo(ui);
    kui_ui::finish_frame(ui, dl, d_rm.idx);
    assert(!ui.needs_redraw);
    ui.clear_events();

    // Keyboard inspection: Right = +7 days, Down = +1 day, Escape clears back to Less/More
    let plot_eid = kui_ui::eid_child(kui_ui::eid_hash("activity-heatmap-demo"), "plot-area");
    ui.set_focus(plot_eid, true);
    kui_ui::press_key(ui, "Right");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 400.0, 1.0);
    let d_k1 = kui_activity_heatmap::demo(ui);
    kui_ui::finish_frame(ui, dl, d_k1.idx);
    assert(kui_ui::drawlist_has_text(dl, "2025-01-08"));
    assert(!kui_ui::drawlist_has_text(dl, "Less"));
    ui.clear_events();

    kui_ui::press_key(ui, "Down");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 400.0, 1.0);
    let d_k2 = kui_activity_heatmap::demo(ui);
    kui_ui::finish_frame(ui, dl, d_k2.idx);
    assert(kui_ui::drawlist_has_text(dl, "2025-01-09"));
    ui.clear_events();

    kui_ui::press_key(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 400.0, 1.0);
    let d_k3 = kui_activity_heatmap::demo(ui);
    kui_ui::finish_frame(ui, dl, d_k3.idx);
    assert(kui_ui::drawlist_has_text(dl, "Less"));
    ui.clear_events();

    kui_ui::set_test_clock(false, 0.0);
    kui::reset_theme();
}

fn test_line_chart_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 40.0);

    // Custom caller samples preserve custom labels (no hardcoded Sep 21, 2026!)
    let samples: kui::Sample[3] = [
        kui::with_compare(kui::sample_new("Q1", 100.0), 80.0),
        kui::with_compare(kui::sample_new("Q2", 150.0), 120.0),
        kui::with_compare(kui::sample_new("Q3", 200.0), 300.0),
    ];
    var lc = kui_line_chart::new("lc-custom", "Revenue").with_comparison_note("vs last year");
    let empty_r: (const u8[:])[0] = [];

    ui.reduced_motion = true;
    ui.begin_frame(640.0, 400.0, 1.0);
    let el1, _ = kui_line_chart::render_samples(lc, ui, samples, empty_r, 0);
    kui_ui::finish_frame(ui, dl, el1.idx);
    assert(kui_ui::drawlist_has_text(dl, "Total"));
    assert(kui_ui::drawlist_has_text(dl, "This period"));
    assert(kui_ui::drawlist_has_text(dl, "Previous period"));
    assert(kui_ui::drawlist_has_text(dl, "Q1"));
    assert(kui_ui::drawlist_has_text(dl, "Q3"));
    assert(!kui_ui::drawlist_has_text(dl, "Sep 21"));
    assert(kui_ui::drawlist_has_text(dl, "300")); // axis_max includes comparison 300
    ui.clear_events();

    // Clicking chart-comparison toggles comparison OFF and rescales Y-axis max to 200
    let cmp_btn = kui_ui::eid_child(kui_ui::eid_hash("lc-custom"), "chart-comparison");
    assert(kui_ui::click_eid(ui, cmp_btn));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 400.0, 1.0);
    let el2, _ = kui_line_chart::render_samples(lc, ui, samples, empty_r, 0);
    kui_ui::finish_frame(ui, dl, el2.idx);
    assert(!lc.show_comparison);
    assert(kui_ui::drawlist_has_text(dl, "200"));
    assert(!kui_ui::drawlist_has_text(dl, "300"));
    ui.clear_events();

    // Keyboard inspection on plot-area
    let plot_eid = kui_ui::eid_child(kui_ui::eid_hash("lc-custom"), "plot-area");
    ui.set_focus(plot_eid, true);
    kui_ui::press_key(ui, "Right");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 400.0, 1.0);
    let el3, _ = kui_line_chart::render_samples(lc, ui, samples, empty_r, 0);
    kui_ui::finish_frame(ui, dl, el3.idx);
    assert(kui_line_chart::inspected_index(lc, ui) == 1);
    assert(kui_ui::drawlist_has_text(dl, "Q2   150"));
    ui.clear_events();

    kui_ui::set_test_clock(false, 0.0);
    kui::reset_theme();
}

fn test_donut_chart_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 50.0);

    let samples: kui::Sample[2] = [
        kui::sample_new("Alpha", 60.0),
        kui::sample_new("Beta", 40.0),
    ];
    var dc = kui_donut_chart::new("dc-test", "Share");
    let empty_r: (const u8[:])[0] = [];

    ui.reduced_motion = true;
    ui.begin_frame(600.0, 500.0, 1.0);
    let el1, _ = kui_donut_chart::render_donut(dc, ui, samples, empty_r, 0);
    kui_ui::finish_frame(ui, dl, el1.idx);
    assert(kui_ui::drawlist_has_text(dl, "Total"));
    assert(!kui_ui::drawlist_has_text(dl, "Total visits"));
    assert(kui_ui::drawlist_has_text(dl, "60%"));
    assert(kui_ui::drawlist_has_text(dl, "40%"));
    ui.clear_events();

    // Hide Alpha -> Beta becomes 100%, Alpha shows 0% (NOT "—")
    let leg0 = kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash("dc-test"), "leg"), 0);
    let leg1 = kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash("dc-test"), "leg"), 1);
    assert(kui_ui::click_eid(ui, leg0));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(600.0, 500.0, 1.0);
    let el2, _ = kui_donut_chart::render_donut(dc, ui, samples, empty_r, 0);
    kui_ui::finish_frame(ui, dl, el2.idx);
    assert((dc.hidden_mask & 1) != 0);
    assert(kui_ui::drawlist_has_text(dl, "0%"));
    assert(kui_ui::drawlist_has_text(dl, "100%"));
    ui.clear_events();

    // Clicking last remaining visible segment (Beta) must be IGNORED (Alpha stays hidden!)
    assert(kui_ui::click_eid(ui, leg1));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(600.0, 500.0, 1.0);
    let el3, _ = kui_donut_chart::render_donut(dc, ui, samples, empty_r, 0);
    kui_ui::finish_frame(ui, dl, el3.idx);
    assert((dc.hidden_mask & 1) != 0);
    assert((dc.hidden_mask & 2) == 0);
    ui.clear_events();

    // Keyboard navigation on plot-area
    let plot_eid = kui_ui::eid_child(kui_ui::eid_hash("dc-test"), "plot-area");
    ui.set_focus(plot_eid, true);
    kui_ui::press_key(ui, "End");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(600.0, 500.0, 1.0);
    let el4, _ = kui_donut_chart::render_donut(dc, ui, samples, empty_r, 0);
    kui_ui::finish_frame(ui, dl, el4.idx);
    assert(kui_donut_chart::inspected_index(dc, ui) == 1);
    ui.clear_events();

    kui_ui::set_test_clock(false, 0.0);
    kui::reset_theme();
}

fn test_rating_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 60.0);

    // 1. Half-steps: independent focus stops, numeric readout, Home/Left/End/Return/Delete
    var rt = kui_rating::new("rt-half", "Score", 5, 2.5).with_half(true);
    assert(abs(rt.value() - 2.5) < 0.001);
    assert(kui_rating::radio_index(rt, 2.5) == 4);
    assert(kui_rating::text_for(rt, ui, 3.0) == "3 out of 5");

    ui.reduced_motion = true;
    ui.begin_frame(500.0, 200.0, 1.0);
    let el1, _ = rt.render(ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    assert(count_nodes_with_role(ui, kgpui::Role.RadioButton) == 10);
    ui.clear_events();

    let base = kui_ui::eid_hash("rt-half");
    let r4 = kui_ui::eid_index(base, 4);
    ui.set_focus(r4, true);
    kui_ui::press_key(ui, "Home");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(500.0, 200.0, 1.0);
    let el2, ch2 = rt.render(ui);
    kui_ui::finish_frame(ui, dl, el2.idx);
    assert(ch2 && abs(rt.value() - 0.5) < 0.001);
    ui.clear_events();

    // Return on focused stop selects WITHOUT toggle-clearing
    kui_ui::press_key(ui, "Return");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(500.0, 200.0, 1.0);
    let el3, _ = rt.render(ui);
    kui_ui::finish_frame(ui, dl, el3.idx);
    assert(abs(rt.value() - 0.5) < 0.001);
    ui.clear_events();

    kui_ui::press_key(ui, "Left");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(500.0, 200.0, 1.0);
    let el4, _ = rt.render(ui);
    kui_ui::finish_frame(ui, dl, el4.idx);
    assert(abs(rt.value() - 0.0) < 0.001);
    ui.clear_events();

    kui_ui::press_key(ui, "End");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(500.0, 200.0, 1.0);
    let el5, _ = rt.render(ui);
    kui_ui::finish_frame(ui, dl, el5.idx);
    assert(abs(rt.value() - 5.0) < 0.001);
    ui.clear_events();

    kui_ui::press_key(ui, "Delete");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(500.0, 200.0, 1.0);
    let el6, _ = rt.render(ui);
    kui_ui::finish_frame(ui, dl, el6.idx);
    assert(abs(rt.value() - 0.0) < 0.001);
    ui.clear_events();

    // 2. Controlled mode preserves host value while emitting intent
    var rtc = kui_rating::new("rt-ctrl", "Quality", 5, 2.0).with_controlled(true).with_name("quality");
    ui.begin_frame(500.0, 200.0, 1.0);
    let elc1, _ = rtc.render(ui);
    kui_ui::finish_frame(ui, dl, elc1.idx);
    ui.clear_events();
    let star4_id = kui_ui::eid_index(kui_ui::eid_hash("rt-ctrl"), 3);
    assert(kui_ui::click_eid(ui, star4_id));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(500.0, 200.0, 1.0);
    let elc2, chc = rtc.render(ui);
    kui_ui::finish_frame(ui, dl, elc2.idx);
    assert(chc && rtc.has_emitted && abs(rtc.last_emitted - 4.0) < 0.001);
    let fname, fval = rtc.form_value();
    assert(fname == "quality" && abs(fval - 2.0) < 0.001);
    rtc.set_value(4.0);
    assert(abs(rtc.value() - 4.0) < 0.001);
    ui.clear_events();

    // 3. Read-only mode: Role.Image and ZERO Role.RadioButton children
    var rtro = kui_rating::new("rt-ro", "Score", 5, 4.0).with_read_only(true);
    ui.begin_frame(500.0, 200.0, 1.0);
    let elro, _ = rtro.render(ui);
    kui_ui::finish_frame(ui, dl, elro.idx);
    assert(count_nodes_with_role(ui, kgpui::Role.Image) == 1);
    assert(count_nodes_with_role(ui, kgpui::Role.RadioButton) == 0);
    ui.clear_events();

    // 4. Demo 240ms debounce + real multiline Editor typing & send
    ui.begin_frame(500.0, 480.0, 1.0);
    let dm1 = kui_rating::demo(ui);
    kui_ui::finish_frame(ui, dl, dm1.idx);
    ui.clear_events();
    let dstar2 = kui_ui::eid_index(kui_ui::eid_hash("handoff-rating"), 1);
    assert(kui_ui::click_eid(ui, dstar2));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(500.0, 480.0, 1.0);
    let dm2 = kui_rating::demo(ui);
    kui_ui::finish_frame(ui, dl, dm2.idx);
    assert(!kui_ui::drawlist_has_text(dl, "Send note")); // debounced for 240ms!
    ui.clear_events();
    kui_ui::advance_test_clock(0.25);
    ui.begin_frame(500.0, 480.0, 1.0);
    let dm3 = kui_rating::demo(ui);
    kui_ui::finish_frame(ui, dl, dm3.idx);
    assert(kui_ui::drawlist_has_text(dl, "Send note"));
    ui.clear_events();

    kui_ui::set_test_clock(false, 0.0);
    kui::reset_theme();
}

fn test_billing_toggle_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 70.0);

    var bt = kui_billing_toggle::new("bt-p", kui_billing_toggle::BillingPeriod.Monthly, "Save 20%")
        .with_label("Billing")
        .with_active_savings("Saving 20%");
    ui.reduced_motion = false;
    ui.begin_frame(480.0, 140.0, 1.0);
    let el1, _ = bt.render(ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    assert(kui_ui::drawlist_has_text(dl, "Billing"));
    assert(kui_ui::drawlist_has_text(dl, "Save 20%"));
    ui.clear_events();

    // Keyboard Right switches to Annual + morphs active badge + triggers 0.34s slide
    let m_id = kui_ui::eid_child(kui_ui::eid_hash("bt-p"), "monthly");
    let a_id = kui_ui::eid_child(kui_ui::eid_hash("bt-p"), "annual");
    ui.set_focus(m_id, true);
    kui_ui::press_key(ui, "Right");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(480.0, 140.0, 1.0);
    let el2, ch2 = bt.render(ui);
    kui_ui::finish_frame(ui, dl, el2.idx);
    assert(ch2 && bt.period() == kui_billing_toggle::BillingPeriod.Annual);
    assert(ui.is_focused(a_id));
    assert(ui.needs_redraw);
    ui.clear_events();

    // Mid-morph (0.12s): entering active badge "Saving 20%" is visibly rendered while glide still animates
    kui_ui::advance_test_clock(0.12);
    ui.begin_frame(480.0, 140.0, 1.0);
    let el2b, _ = bt.render(ui);
    kui_ui::finish_frame(ui, dl, el2b.idx);
    assert(kui_ui::drawlist_has_text(dl, "Saving 20%"));
    assert(ui.needs_redraw);
    ui.clear_events();

    // Reduced motion settles immediately (no animation loop; badge immediately snaps to "Save 20%")
    ui.reduced_motion = true;
    kui_ui::press_key(ui, "Left");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(480.0, 140.0, 1.0);
    let el3, ch3 = bt.render(ui);
    kui_ui::finish_frame(ui, dl, el3.idx);
    assert(ch3 && bt.period() == kui_billing_toggle::BillingPeriod.Monthly);
    assert(kui_ui::drawlist_has_text(dl, "Save 20%"));
    ui.clear_events();
    ui.begin_frame(480.0, 140.0, 1.0);
    let el3b, _ = bt.render(ui);
    kui_ui::finish_frame(ui, dl, el3b.idx);
    assert(!ui.needs_redraw);
    ui.clear_events();

    kui_ui::set_test_clock(false, 0.0);
    kui::reset_theme();
}

fn test_toggle_group_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 80.0);

    // 1. Single mode skips disabled on keyboard Right and selects immediately
    let opts_s: kui_toggle_group::ToggleOption[3] = [
        kui_toggle_group::option_new("a", "First"),
        kui_toggle_group::option_new("b", "Disabled").with_opt_disabled(true),
        kui_toggle_group::option_new("c", "Last"),
    ];
    var tgs = kui_toggle_group::new("tgs-1", "Choice", kui_toggle_group::ToggleMode.Single, 1);
    ui.reduced_motion = true;
    ui.begin_frame(480.0, 120.0, 1.0);
    let el1, _ = tgs.render(ui, opts_s);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();

    let aid = kui_ui::eid_child(kui_ui::eid_hash("tgs-1"), "a");
    let cid = kui_ui::eid_child(kui_ui::eid_hash("tgs-1"), "c");
    ui.set_focus(aid, true);
    kui_ui::press_key(ui, "Right");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(480.0, 120.0, 1.0);
    let el2, ch2 = tgs.render(ui, opts_s);
    kui_ui::finish_frame(ui, dl, el2.idx);
    assert(ch2 && tgs.selected_mask == 4 && ui.is_focused(cid));
    ui.clear_events();

    // 2. Multiple mode: Right moves focus ONLY without toggling; Space toggles
    let opts_m: kui_toggle_group::ToggleOption[3] = [
        kui_toggle_group::option_new("b", "Bold"),
        kui_toggle_group::option_new("i", "Italic"),
        kui_toggle_group::option_new("u", "Underline"),
    ];
    var tgm = kui_toggle_group::new("tgm-1", "Format", kui_toggle_group::ToggleMode.Multiple, 1);
    ui.begin_frame(480.0, 120.0, 1.0);
    let elm1, _ = tgm.render(ui, opts_m);
    kui_ui::finish_frame(ui, dl, elm1.idx);
    ui.clear_events();

    let bid = kui_ui::eid_child(kui_ui::eid_hash("tgm-1"), "b");
    let iid = kui_ui::eid_child(kui_ui::eid_hash("tgm-1"), "i");
    ui.set_focus(bid, true);
    kui_ui::press_key(ui, "Right");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(480.0, 120.0, 1.0);
    let elm2, chm2 = tgm.render(ui, opts_m);
    kui_ui::finish_frame(ui, dl, elm2.idx);
    assert(!chm2 && tgm.selected_mask == 1 && ui.is_focused(iid));
    ui.clear_events();

    kui_ui::press_key(ui, "Space");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(480.0, 120.0, 1.0);
    let elm3, chm3 = tgm.render(ui, opts_m);
    kui_ui::finish_frame(ui, dl, elm3.idx);
    assert(chm3 && tgm.selected_mask == 3); // both Bold + Italic active (joined!)
    ui.clear_events();

    kui_ui::set_test_clock(false, 0.0);
    kui::reset_theme();
}

fn test_radio_cards_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 90.0);

    let items: kui_radio_cards::RadioCardOption[3] = [
        kui_radio_cards::option_new("first", "First").with_icon(kui::Glyph.Check),
        kui_radio_cards::option_new("off", "Unavailable").with_opt_disabled(true),
        kui_radio_cards::option_new("last", "Last"),
    ];

    // 1. Odd grid items keep single-column width at 440px, single column at 320px
    var rc = kui_radio_cards::new("rc-grid", "Plan", kui_radio_cards::RadioCardLayout.Grid, 0)
        .with_required(true)
        .with_name("plan");
    ui.reduced_motion = true;
    ui.rtl = false;

    ui.begin_frame(440.0, 500.0, 1.0);
    let el1, _ = rc.render(ui, items);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    // Frame 2 with measured container width
    ui.begin_frame(440.0, 500.0, 1.0);
    let el2, _ = rc.render(ui, items);
    kui_ui::finish_frame(ui, dl, el2.idx);
    let base = kui_ui::eid_hash("rc-grid");
    let b_first = ui.bounds_of(kui_ui::eid_child(base, "first"));
    let b_off = ui.bounds_of(kui_ui::eid_child(base, "off"));
    let b_last = ui.bounds_of(kui_ui::eid_child(base, "last"));
    assert(abs(b_first.size.width - b_last.size.width) < 1.0);
    assert(b_last.origin.y > b_first.origin.y);
    assert(b_first.origin.x < b_off.origin.x);
    ui.clear_events();

    // 2. RTL mirrors columns while keeping source order & reverses horizontal arrows only
    ui.rtl = true;
    ui.begin_frame(440.0, 500.0, 1.0);
    let el_rtl, _ = rc.render(ui, items);
    kui_ui::finish_frame(ui, dl, el_rtl.idx);
    let r_first = ui.bounds_of(kui_ui::eid_child(base, "first"));
    let r_off = ui.bounds_of(kui_ui::eid_child(base, "off"));
    assert(r_first.origin.x > r_off.origin.x);
    assert(abs(r_first.origin.y - b_first.origin.y) < 1.0);
    ui.clear_events();

    // Under RTL, Right steps backward (0 -> 2 skipping disabled 1)
    ui.set_focus(kui_ui::eid_child(base, "first"), true);
    kui_ui::press_key(ui, "Right");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(440.0, 500.0, 1.0);
    let el_rk, chk = rc.render(ui, items);
    kui_ui::finish_frame(ui, dl, el_rk.idx);
    let sk, sok = rc.selected_key(items);
    assert(chk && sok && sk == "last");
    ui.clear_events();

    // 3. Narrow 320px becomes 1 column
    ui.rtl = false;
    ui.begin_frame(320.0, 600.0, 1.0);
    let el_n1, _ = rc.render(ui, items);
    kui_ui::finish_frame(ui, dl, el_n1.idx);
    ui.clear_events();
    ui.begin_frame(320.0, 600.0, 1.0);
    let el_n2, _ = rc.render(ui, items);
    kui_ui::finish_frame(ui, dl, el_n2.idx);
    let n_first = ui.bounds_of(kui_ui::eid_child(base, "first"));
    let n_off = ui.bounds_of(kui_ui::eid_child(base, "off"));
    assert(abs(n_first.origin.x - n_off.origin.x) < 1.0);
    assert(n_off.origin.y > n_first.origin.y);
    ui.clear_events();

    // 4. Required + clear_selected + set_selected_key
    assert(rc.is_valid());
    rc.clear_selected();
    assert(!rc.is_valid());
    assert(!rc.set_selected_key(items, "unknown"));
    assert(rc.set_selected_key(items, "first"));
    assert(rc.is_valid());

    kui_ui::set_test_clock(false, 0.0);
    kui::reset_theme();
}

fn test_money_input_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 120.0);

    // 1. Full i64 range & precision 0..=18 round-trip (exact Rust money_input.rs:677)
    let precs: i64[4] = [0, 2, 3, 18];
    let vals: i64[7] = [
        kui_money_input::MONEY_I64_MIN, -101, -1, 0, 1, 101, kui_money_input::MONEY_I64_MAX,
    ];
    var pi: i64 = 0;
    while pi < 4 {
        var vi: i64 = 0;
        while vi < 7 {
            let fmt = kui_money_input::decimal_grouped(vals[vi], precs[pi]);
            let parsed, ok = kui_money_input::parse_minor(fmt, precs[pi]);
            assert(ok && parsed == vals[vi]);
            vi += 1;
        }
        pi += 1;
    }
    let p1, ok1 = kui_money_input::parse_minor("12.345", 3);
    assert(ok1 && p1 == 12345);
    let p2, ok2 = kui_money_input::parse_minor("12.3", 3);
    assert(ok2 && p2 == 12300);
    let _, ok3 = kui_money_input::parse_minor("12.3", 0);
    assert(!ok3);

    // 2. Rescale & saturation (exact Rust money_input.rs:749-756)
    assert(kui_money_input::rescale_minor(12345, 2, 2) == 12345);
    assert(kui_money_input::rescale_minor(12345, 2, 3) == 123450);
    assert(kui_money_input::rescale_minor(-12345, 2, 3) == -123450);
    assert(kui_money_input::rescale_minor(12345, 3, 2) == 1234);
    assert(kui_money_input::rescale_minor(kui_money_input::MONEY_I64_MAX, 18, 18) == kui_money_input::MONEY_I64_MAX);
    assert(kui_money_input::rescale_minor(kui_money_input::MONEY_I64_MAX, 0, 18) == kui_money_input::MONEY_I64_MAX);
    assert(kui_money_input::rescale_minor(kui_money_input::MONEY_I64_MIN, 0, 18) == kui_money_input::MONEY_I64_MIN);

    // 3. Reversed range normalized & IME composition guard
    var mi_rev = kui_money_input::new("mi-rev", "Amount", 5, 10, 0);
    assert(mi_rev.minor_units() == 5);
    mi_rev.composing = true;
    assert(!mi_rev.try_set_value(8));
    assert(!mi_rev.set_precision(0));
    assert(mi_rev.minor_units() == 5);

    // 4. Stepping past limit refuses + warning flash clears after 1.4s even under reduced motion
    var mi = kui_money_input::new("mi-lim", "Amount", 9900, 0, 10000);
    ui.reduced_motion = true;
    let ch1 = mi.nudge(500, 120.0, true);
    assert(ch1 && mi.minor_units() == 10000);
    assert(mi.refused_at == 120.0);
    ui.begin_frame(440.0, 260.0, 1.0);
    let el1, _ = mi.render(ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    assert(ui.needs_redraw); // still flashing until 1.4s elapsed
    ui.clear_events();

    kui_ui::advance_test_clock(1.5);
    ui.begin_frame(440.0, 260.0, 1.0);
    let el2, _ = mi.render(ui);
    kui_ui::finish_frame(ui, dl, el2.idx);
    assert(!ui.needs_redraw); // cleared after 1.4s!
    ui.clear_events();

    let ch2 = mi.nudge(-500, 121.5, true);
    assert(ch2 && mi.minor_units() == 9500);

    // 5. Commit on Blur & menu dismissal on Escape
    ui.set_focus(mi.editor.id, true);
    ui.begin_frame(440.0, 260.0, 1.0);
    let el_f1, _ = mi.render(ui);
    kui_ui::finish_frame(ui, dl, el_f1.idx);
    ui.clear_events();
    mi.editor.set_text("75.50");
    ui.clear_focus();
    ui.begin_frame(440.0, 260.0, 1.0);
    let el_blur, ch_blur = mi.render(ui);
    kui_ui::finish_frame(ui, dl, el_blur.idx);
    assert(ch_blur && mi.minor_units() == 7550);
    ui.clear_events();

    mi.menu_open = true;
    kui_ui::press_key(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(440.0, 260.0, 1.0);
    let el_esc, _ = mi.render(ui);
    kui_ui::finish_frame(ui, dl, el_esc.idx);
    assert(!mi.menu_open);
    ui.clear_events();

    kui_ui::set_test_clock(false, 0.0);
    kui::reset_theme();
}

fn test_countdown_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 200.0);

    // Exact Rust test: hidden_countdown_only_wakes_at_deadline_and_finishes_once
    let cd = kui_countdown::new("cd-hidden", "Launch", 10.0);
    ui.reduced_motion = true;
    ui.begin_frame(500.0, 200.0, 1.0);
    let el0, f0 = cd.render(ui);
    kui_ui::finish_frame(ui, dl, el0.idx);
    assert(!f0);
    let node_i = find_node_by_eid(ui, kui_ui::eid_hash("cd-hidden"));
    assert(node_i >= 0 && ui.nodes[node_i].style.role == kgpui::Role.Timer);
    ui.clear_events();

    kui_countdown::set_visible(cd, ui, false);
    let ep_before = kui_countdown::tick_epoch(cd, ui);
    kui_ui::advance_test_clock(4.0);
    let f_mid = kui_countdown::poll_clock(cd, ui);
    assert(!f_mid);
    assert(kui_countdown::tick_epoch(cd, ui) == ep_before);
    assert(kui_countdown::finish_count(cd, ui) == 0);

    kui_ui::advance_test_clock(7.0);
    ui.begin_frame(500.0, 200.0, 1.0);
    let el_done, f_done = cd.render(ui);
    kui_ui::finish_frame(ui, dl, el_done.idx);
    assert(f_done && kui_countdown::finish_count(cd, ui) == 1);
    ui.clear_events();

    // Second render does NOT re-fire finished!
    kui_countdown::set_visible(cd, ui, true);
    ui.begin_frame(500.0, 200.0, 1.0);
    let el_after, f_after = cd.render(ui);
    kui_ui::finish_frame(ui, dl, el_after.idx);
    assert(!f_after && kui_countdown::finish_count(cd, ui) == 1);
    assert(kui_ui::drawlist_has_text(dl, "Live now"));
    ui.clear_events();

    // Compact variant also has Role.Timer
    let cdc = kui_countdown::new("cd-compact", "Sale", 45.0)
        .with_variant(kui_countdown::CountdownVariant.Compact);
    ui.begin_frame(400.0, 120.0, 1.0);
    let elc, _ = cdc.render(ui);
    kui_ui::finish_frame(ui, dl, elc.idx);
    let cn = find_node_by_eid(ui, kui_ui::eid_hash("cd-compact"));
    assert(cn >= 0 && ui.nodes[cn].style.role == kgpui::Role.Timer);
    ui.clear_events();

    kui_ui::set_test_clock(false, 0.0);
    kui::reset_theme();
}

fn test_elastic_slider_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 300.0);

    // 1. Exact Rust detent test: detents_snap_only_near_valid_normalized_stops
    var sl = kui_elastic_slider::new("es-det", "Value", 0.0, 100.0, 1.0, 0.0, "%");
    let no_marks: kui_elastic_slider::ElasticMark[0] = [];
    assert(abs(kui_elastic_slider::apply_detent(sl, 53.0, 200.0, no_marks) - 53.0) < 0.001);
    let raw_dets: f64[4] = [50.4, 0.0 / 0.0, -1.0, 200.0];
    sl.set_detents(raw_dets);
    assert(sl.detents.len == 1 && abs(sl.detents[0] - 50.0) < 0.001);
    assert(abs(kui_elastic_slider::apply_detent(sl, 53.0, 200.0, no_marks) - 50.0) < 0.001);
    assert(abs(kui_elastic_slider::apply_detent(sl, 56.0, 200.0, no_marks) - 56.0) < 0.001);
    assert(abs(kui_elastic_slider::apply_detent(sl, 101.0, 200.0, no_marks) - 101.0) < 0.001);

    // 2. Elastic stretch disabled under reduced motion, enabled under normal motion
    let stretch_on = kui_elastic_slider::elastic_stretch_frac(sl, 120.0, 200.0, false);
    let stretch_rm = kui_elastic_slider::elastic_stretch_frac(sl, 120.0, 200.0, true);
    assert(stretch_on > 1.005);
    assert(abs(stretch_rm - 1.0) < 0.0001);

    // 3. Keyboard Shift 10x step & ARIA numeric slider attributes
    ui.reduced_motion = true;
    ui.begin_frame(480.0, 200.0, 1.0);
    let el1, _ = sl.render(ui, no_marks);
    kui_ui::finish_frame(ui, dl, el1.idx);
    let thumb_id = kui_ui::eid_child(kui_ui::eid_hash("es-det"), "thumb");
    let tn = find_node_by_eid(ui, thumb_id);
    assert(tn >= 0 && ui.nodes[tn].style.role == kgpui::Role.Slider);
    assert(ui.nodes[tn].style.has_aria_numeric && ui.nodes[tn].style.has_aria_max);
    ui.clear_events();

    ui.set_focus(thumb_id, true);
    kui_ui::press_key(ui, "Right", true); // Shift+Right -> +10
    kui_ui::dispatch_events(ui);
    ui.begin_frame(480.0, 200.0, 1.0);
    let el2, ev2 = sl.render(ui, no_marks);
    kui_ui::finish_frame(ui, dl, el2.idx);
    assert(ev2.changed && abs(sl.value() - 10.0) < 0.001);
    ui.clear_events();

    kui_ui::press_key(ui, "Right", false); // Plain Right -> +1
    kui_ui::dispatch_events(ui);
    ui.begin_frame(480.0, 200.0, 1.0);
    let el3, ev3 = sl.render(ui, no_marks);
    kui_ui::finish_frame(ui, dl, el3.idx);
    assert(ev3.changed && abs(sl.value() - 11.0) < 0.001);
    ui.clear_events();

    // 4. Non-uniform marks positioned proportionally (NOT justify_between!)
    var slm = kui_elastic_slider::new("es-marks", "Speed", 0.0, 100.0, 1.0, 10.0, "%");
    let non_uni: kui_elastic_slider::ElasticMark[3] = [
        kui_elastic_slider::ElasticMark { value: 0.0, label: "0%" },
        kui_elastic_slider::ElasticMark { value: 20.0, label: "20%" },
        kui_elastic_slider::ElasticMark { value: 100.0, label: "100%" },
    ];
    ui.begin_frame(480.0, 200.0, 1.0);
    let elm1, _ = slm.render(ui, non_uni);
    kui_ui::finish_frame(ui, dl, elm1.idx);
    ui.clear_events();
    ui.begin_frame(480.0, 200.0, 1.0);
    let elm2, _ = slm.render(ui, non_uni);
    kui_ui::finish_frame(ui, dl, elm2.idx);
    let mb0 = ui.bounds_of(kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash("es-marks"), "mark"), 0));
    let mb1 = ui.bounds_of(kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash("es-marks"), "mark"), 1));
    let mb2 = ui.bounds_of(kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash("es-marks"), "mark"), 2));
    // Mark 1 (20%) must be much closer to Mark 0 (0%) than to Mark 2 (100%)
    assert((mb1.origin.x - mb0.origin.x) < (mb2.origin.x - mb1.origin.x) * 0.45);
    ui.clear_events();

    kui_ui::set_test_clock(false, 0.0);
    kui::reset_theme();
}
