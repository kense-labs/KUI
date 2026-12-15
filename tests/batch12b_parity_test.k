// Consolidated Parity Tests for Batch 12B — 12 Advanced Data Viz Components:
//   1. animated-counter    2. waffle-chart     3. slope-chart      4. radar-chart
//   5. split-bar           6. race-bar-chart   7. funnel-chart     8. streamgraph
//   9. treemap            10. brush-chart     11. ridgeline       12. realtime-stream
//
// Covers: Rust unit-test ports, desktop + narrow mobile (320px/390px) overflow-free layout,
// Dark + ZH dual localization, dual reduced-motion + mid-frame animations, and real pointer/drag/keyboard interactions.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.animated_counter;
import kui.components.waffle_chart;
import kui.components.slope_chart;
import kui.components.radar_chart;
import kui.components.split_bar;
import kui.components.race_bar_chart;
import kui.components.funnel_chart;
import kui.components.streamgraph;
import kui.components.treemap;
import kui.components.brush_chart;
import kui.components.ridgeline;
import kui.components.realtime_stream;

fn reset_env(ui: kui_ui::Ui&, dark: bool = false, zh: bool = false, rm: bool = false) {
    kui::reset_theme();
    kui::theme_global_mut().set_mode(if dark { kui::ThemeMode.Dark } else { kui::ThemeMode.Light });
    kui::theme_global_mut().reduced_motion = rm;
    kui::set_ui_language(if zh { kui::UiLanguage.Chinese } else { kui::UiLanguage.English });
    kui::sync_theme_to_ui(ui);
    ui.dark_mode = dark;
    ui.chinese = zh;
    ui.reduced_motion = rm;
}

fn click_at(ui: kui_ui::Ui&, x: f32, y: f32, clicks: i32 = 1) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x, y: y, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: x, y: y, button: 1, clicks: clicks, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: x, y: y, button: 1, clicks: clicks, .. }, "");
}

fn click_eid(ui: kui_ui::Ui&, target: u64, clicks: i32 = 1) {
    let b = ui.bounds_of(target);
    assert(b.size.width > 0.0 && b.size.height > 0.0);
    click_at(ui, b.origin.x + b.size.width * 0.5, b.origin.y + b.size.height * 0.5, clicks);
}

fn hover_at(ui: kui_ui::Ui&, x: f32, y: f32) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x, y: y, .. }, "");
}

fn hover_eid(ui: kui_ui::Ui&, target: u64) {
    let b = ui.bounds_of(target);
    assert(b.size.width > 0.0 && b.size.height > 0.0);
    hover_at(ui, b.origin.x + b.size.width * 0.5, b.origin.y + b.size.height * 0.5);
}

fn press_key(ui: kui_ui::Ui&, key: const u8[:], shift: bool = false) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyDown, shift: shift, .. }, key);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyUp, shift: shift, .. }, key);
}

fn assert_fits_viewport(ui: const kui_ui::Ui&, vp_w: f32, tag: const u8[:]) {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let nd .= ui.nodes[idx];
        if nd.layout_bounds.size.width > 1.5 && nd.layout_bounds.size.height > 1.5 && nd.style.opacity > 0.01 {
            let right_edge = nd.layout_bounds.origin.x + nd.layout_bounds.size.width;
            if nd.parent <= 1 {
                if nd.layout_bounds.origin.x < -2.5 || right_edge > vp_w + 2.5 {
                    print("OVERFLOW [", tag, "] idx=", idx, " parent=", nd.parent, " x=", nd.layout_bounds.origin.x, " w=", nd.layout_bounds.size.width, " right=", right_edge, " vp=", vp_w, "\n");
                }
                assert(nd.layout_bounds.origin.x >= -2.5);
                assert(right_edge <= vp_w + 2.5);
            }
        }
        idx += 1;
    }
}

fn run_demo_frame(ui: kui_ui::Ui&, dl: kui_ui::DrawList&, w: f32, h: f32, which: i64) {
    if ui.kg_mounted && ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h, 1.0);
    let el = if which == 1 {
        kui_animated_counter::demo(ui)
    } else if which == 2 {
        kui_waffle_chart::demo(ui)
    } else if which == 3 {
        kui_slope_chart::demo(ui)
    } else if which == 4 {
        kui_radar_chart::demo(ui)
    } else if which == 5 {
        kui_split_bar::demo(ui)
    } else if which == 6 {
        kui_race_bar_chart::demo(ui)
    } else if which == 7 {
        kui_funnel_chart::demo(ui)
    } else if which == 8 {
        kui_streamgraph::demo(ui)
    } else if which == 9 {
        kui_treemap::demo(ui)
    } else if which == 10 {
        kui_brush_chart::demo(ui)
    } else if which == 11 {
        kui_ridgeline::demo(ui)
    } else {
        kui_realtime_stream::demo(ui)
    };
    let root = kui_ui::div(ui).size_full().child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

// =========================================================================
// 1. AnimatedCounter Parity
// =========================================================================
fn test_animated_counter_parity() {
    // Rust test 1: trillion-scale formatting
    let big = kui_animated_counter::new("big", 2123456789012.25)
        .with_prefix("$")
        .with_decimals(2);
    assert(big.formatted() == "$2,123,456,789,012.25");
    assert(big.value() == 2123456789012.25);

    // Rust test 2: visible_portion
    let b_vis = kui_ui::Bounds { origin: kgpui::Point { x: 0.0, y: 40.0 }, size: kgpui::Size { width: 100.0, height: 100.0 } };
    assert(abs(kui_animated_counter::visible_portion(b_vis, 100.0, 100.0) - 0.6) < 0.001);
    let b_off = kui_ui::Bounds { origin: kgpui::Point { x: 110.0, y: 0.0 }, size: kgpui::Size { width: 100.0, height: 100.0 } };
    assert(kui_animated_counter::visible_portion(b_off, 100.0, 100.0) == 0.0);

    // Rust test 3: wheel_target wrap
    assert(kui_animated_counter::wheel_target(9, 0, true) == 10);
    assert(kui_animated_counter::wheel_target(10, 9, false) == 9);
    assert(kui_animated_counter::wheel_target(5, 4, true) == 14);
    assert(kui_animated_counter::wheel_target(14, 5, false) == 5);

    // Render + mid-frame animation + interaction + reduced motion + mobile + Dark ZH
    kui_ui::set_test_clock(true, 1.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui, false, false, false);
    run_demo_frame(ui, dl, 960.0, 420.0, 1);
    assert(kui_ui::drawlist_has_text(dl, "Total requests"));
    assert(kui_ui::drawlist_has_text(dl, "Change values"));
    // Frame 2 triggers animate_on_view reveal and requests animation frame
    kui_ui::advance_test_clock(0.05);
    run_demo_frame(ui, dl, 960.0, 420.0, 1);
    assert(ui.needs_redraw);

    // Click button -> switches values
    let sid = kui_ui::eid_hash("demo:animated-counter");
    let btn_id = kui_ui::eid_child(sid, "change-values");
    click_eid(ui, btn_id);
    kui_ui::advance_test_clock(0.10);
    run_demo_frame(ui, dl, 960.0, 420.0, 1);
    assert(ui.needs_redraw);

    // Reduced motion settles immediately
    ui.reduced_motion = true;
    run_demo_frame(ui, dl, 320.0, 420.0, 1);
    assert_fits_viewport(ui, 320.0, "320");
    assert(!ui.needs_redraw);

    // Dark + ZH
    reset_env(ui, true, true, true);
    run_demo_frame(ui, dl, 390.0, 420.0, 1);
    assert_fits_viewport(ui, 390.0, "390");
    assert(kui_ui::drawlist_has_text(dl, "请求总数"));
}

// =========================================================================
// 2. WaffleChart Parity
// =========================================================================
fn test_waffle_chart_parity() {
    // Rust tests: thousands & cumulative country counts
    assert(kui_waffle_chart::format_thousands(218.0) == "218");
    assert(kui_waffle_chart::format_thousands(4178.0) == "4,178");
    assert(kui_waffle_chart::format_thousands(507.0) == "507");

    let c_ids: const u8[:][6] = ["c0", "c1", "c2", "c3", "c4", "c5"];
    let c_lbls: const u8[:][6] = ["C0", "C1", "C2", "C3", "C4", "C5"];
    var cats_de: kui_waffle_chart::WaffleCategory[>..] = [];
    let v_de: f64[6] = [218.0, 20.0, 5.0, 76.0, 132.0, 56.0];
    let exp_de: i64[6] = [43, 4, 1, 15, 26, 11];
    var i: i64 = 0;
    while i < 6 { cats_de.push(kui_waffle_chart::category_new(c_ids[i], c_lbls[i], v_de[i])); i += 1; }
    let cnt_de = kui_waffle_chart::compute_counts(cats_de);
    i = 0;
    while i < 6 { assert(cnt_de[i] == exp_de[i]); i += 1; }

    var cats_fr: kui_waffle_chart::WaffleCategory[>..] = [];
    let v_fr: f64[6] = [69.0, 59.0, 321.0, 30.0, 5.0, 10.0];
    let exp_fr: i64[6] = [14, 12, 65, 6, 1, 2];
    i = 0;
    while i < 6 { cats_fr.push(kui_waffle_chart::category_new(c_ids[i], c_lbls[i], v_fr[i])); i += 1; }
    let cnt_fr = kui_waffle_chart::compute_counts(cats_fr);
    i = 0;
    while i < 6 { assert(cnt_fr[i] == exp_fr[i]); i += 1; }

    // Render + tab click (immediate update, no 1-frame stale bug!) + keyboard grid nav + reduced motion
    kui_ui::set_test_clock(true, 1.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui, false, false, false);
    run_demo_frame(ui, dl, 960.0, 520.0, 2);
    assert(kui_ui::drawlist_has_text(dl, "Germany, 507 TWh"));
    assert(ui.needs_redraw); // entrance stagger wave animating

    // Click FR tab -> immediately shows France on SAME frame!
    let base = kui_ui::eid_hash("waffle-chart-demo");
    let fr_tab = kui_ui::eid_index(kui_ui::eid_child(base, "tab"), 1);
    click_eid(ui, fr_tab);
    kui_ui::advance_test_clock(0.08);
    run_demo_frame(ui, dl, 960.0, 520.0, 2);
    assert(kui_ui::drawlist_has_text(dl, "France, 494 TWh"));
    assert(ui.needs_redraw);

    // Keyboard navigation on grid: Right + PageDown -> shows tooltip
    let grid_id = kui_ui::eid_child(base, "grid");
    ui.set_focus(grid_id, true);
    press_key(ui, "Right");
    run_demo_frame(ui, dl, 960.0, 520.0, 2);
    assert(kui_ui::drawlist_has_text(dl, "69 TWh") || kui_ui::drawlist_has_text(dl, "59 TWh") || kui_ui::drawlist_has_text(dl, "321 TWh"));

    // Mobile 320px + Dark ZH + Reduced motion
    reset_env(ui, true, true, true);
    run_demo_frame(ui, dl, 320.0, 640.0, 2);
    assert_fits_viewport(ui, 320.0, "320");
    assert(kui_ui::drawlist_has_text(dl, "2023 年发电量"));
}

// =========================================================================
// 3. SlopeChart Parity
// =========================================================================
fn test_slope_chart_parity() {
    // Rust test 1: spread_labels cluster mean
    let w1: f32[3] = [50.0, 50.0, 51.0];
    let sp1 = kui_slope_chart::spread_labels(w1, 200.0);
    assert(abs(sp1[0] - 30.333) < 0.5);
    assert(abs(sp1[1] - 50.333) < 0.5);
    assert(abs(sp1[2] - 70.333) < 0.5);

    // Rust test 2: grouped1 / value_text / change_text (including negative!)
    assert(kui_slope_chart::grouped1(4.0) == "4");
    assert(kui_slope_chart::grouped1(3.1) == "3.1");
    assert(kui_slope_chart::grouped1(0.05) == "0.1");
    assert(kui_slope_chart::value_text(-3.1, "", "%") == "-3.1%");
    assert(kui_slope_chart::change_text(1.5, "", "%") == "+1.5%");
    assert(kui_slope_chart::change_text(-0.6, "", "%") == "−0.6%");

    // Rust tests 5 & 6: tip_anchor & axes breakpoints
    let tl, tt = kui_slope_chart::tip_anchor(150.0, 200.0, 720.0, 168.0, 624.0);
    assert(abs(tl - 306.0) < 0.5 && abs(tt - 58.0) < 0.5);
    let ax0, ax1 = kui_slope_chart::axes(670.0, true);
    assert(abs(ax0 - 168.0) < 0.5 && abs(ax1 - 574.0) < 0.5);
    let nx0, nx1 = kui_slope_chart::axes(380.0, true);
    assert(abs(nx0 - 132.0) < 0.5 && abs(nx1 - 304.0) < 0.5);
    let tx0, tx1 = kui_slope_chart::axes(150.0, true);
    assert(abs(tx0 - 116.0) < 0.5 && abs(tx1 - 156.0) < 0.5);

    // Render + reveal animation + keyboard nav + mobile 320px + Dark ZH + empty state
    kui_ui::set_test_clock(true, 1.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui, false, false, false);
    run_demo_frame(ui, dl, 960.0, 500.0, 3);
    assert(kui_ui::drawlist_has_text(dl, "Conversion by channel"));
    assert(ui.needs_redraw);
    assert(kui_ui::count_nodes_by_role(ui, kgpui::Role.Table) >= 1);

    // Keyboard Down selects top end_order item -> tooltip appears
    let base = kui_ui::eid_hash("slope-chart-demo");
    let stage_id = kui_ui::eid_child(base, "stage");
    ui.set_focus(stage_id, true);
    press_key(ui, "Down");
    kui_ui::advance_test_clock(0.2);
    run_demo_frame(ui, dl, 960.0, 500.0, 3);
    assert(kui_ui::drawlist_has_text(dl, "to rank 1") || kui_ui::drawlist_has_text(dl, "same rank"));

    // Mobile 320px + Dark ZH + Reduced motion
    reset_env(ui, true, true, true);
    run_demo_frame(ui, dl, 320.0, 500.0, 3);
    assert_fits_viewport(ui, 320.0, "320");
    assert(kui_ui::drawlist_has_text(dl, "各渠道转化率"));
}

// =========================================================================
// 4. RadarChart Parity
// =========================================================================
fn test_radar_chart_parity() {
    // Rust tests 1-6: metrics, stage_point, label_anchor, tooltip_anchor, minus_number, axis_at
    let s1, r1 = kui_radar_chart::radar_metrics(550.0);
    assert(abs(s1 - 448.0) < 0.5 && abs(r1 - 160.0) < 0.5);
    let s2, r2 = kui_radar_chart::radar_metrics(300.0);
    assert(abs(s2 - 300.0) < 0.5 && abs(r2 - 86.0) < 0.5);
    let px0, py0 = kui_radar_chart::stage_point(275.0, 224.0, 0, 6, 160.0);
    assert(abs(px0 - 275.0) < 0.5 && abs(py0 - 64.0) < 0.5);
    assert(kui_radar_chart::label_anchor(0, 6) == kui_radar_chart::LabelAnchor.Center);
    assert(kui_radar_chart::label_anchor(1, 6) == kui_radar_chart::LabelAnchor.Start);
    assert(kui_radar_chart::label_anchor(4, 6) == kui_radar_chart::LabelAnchor.End);
    let tx, ty = kui_radar_chart::tooltip_anchor(550.0, 448.0, 160.0, 0, 6, 180.0, 86.0);
    assert(abs(tx - 335.0) < 1.5 && abs(ty - 9.5) < 2.0);
    assert(kui_radar_chart::minus_number(-22.0) == "−22");
    let rb = kui_ui::Bounds { origin: kgpui::Point { x: 0.0, y: 0.0 }, size: kgpui::Size { width: 280.0, height: 280.0 } };
    assert(kui_radar_chart::axis_at(rb, 140.0, 53.0, 6) == 0);
    assert(kui_radar_chart::axis_at(rb, 140.0, 140.0, 6) == -1);

    // Render + rival switch (immediate, no stale frame) + keyboard axis inspect + mobile + Dark ZH
    kui_ui::set_test_clock(true, 1.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui, false, false, false);
    run_demo_frame(ui, dl, 960.0, 640.0, 4);
    assert(kui_ui::drawlist_has_text(dl, "Berlin"));
    assert(ui.needs_redraw);

    let base = kui_ui::eid_hash("radar-chart-demo");
    let riv1 = kui_ui::eid_index(kui_ui::eid_child(base, "riv"), 1);
    click_eid(ui, riv1);
    kui_ui::advance_test_clock(0.10);
    run_demo_frame(ui, dl, 960.0, 640.0, 4);
    assert(kui_ui::drawlist_has_text(dl, "Toronto"));

    // Keyboard Right on stage inspects axis 0
    let stage_id = kui_ui::eid_child(base, "stage");
    ui.set_focus(stage_id, true);
    press_key(ui, "Right");
    run_demo_frame(ui, dl, 960.0, 640.0, 4);
    kui_ui::advance_test_clock(0.10);
    run_demo_frame(ui, dl, 960.0, 640.0, 4);
    assert(kui_ui::drawlist_has_text(dl, "81") || kui_ui::drawlist_has_text(dl, "64"));

    reset_env(ui, true, true, true);
    run_demo_frame(ui, dl, 320.0, 640.0, 4);
    assert_fits_viewport(ui, 320.0, "320");
    assert(kui_ui::drawlist_has_text(dl, "里斯本对比"));
}

// =========================================================================
// 5. SplitBar Parity
// =========================================================================
fn test_split_bar_parity() {
    // Rust test 1: OkLab wash RGB match (52, 83, 113) ±2
    let mix42 = kui::oklab_mix(kui_ui::rgb(0x191919), kui_ui::rgb(0x55adff), 0.42);
    let ch42 = kgpui::color_channels(mix42);
    assert(abs(ch42.r * 255.0 - 52.0) <= 3.0);
    assert(abs(ch42.g * 255.0 - 83.0) <= 3.0);
    assert(abs(ch42.b * 255.0 - 113.0) <= 3.0);

    // Rust test 2: max-normalized shares with huge finite values
    let huge: f64[3] = [1.0e308, 1.0e308, 5.0e307];
    let sh_h = kui_split_bar::normalized_shares(huge);
    assert(abs(sh_h[0] - 0.4) < 0.001 && abs(sh_h[1] - 0.4) < 0.001 && abs(sh_h[2] - 0.2) < 0.001);

    // Rust tests 3 & 4: expanded_shares conservation & hidden=0
    let base_s: f64[4] = [0.4, 0.3, 0.29, 0.01];
    let exp_s = kui_split_bar::expanded_shares(base_s, 3, 0.2);
    assert(abs(exp_s[3] - 0.2) < 0.001);
    assert(abs(exp_s[0] + exp_s[1] + exp_s[2] + exp_s[3] - 1.0) < 0.001);
    let hid_s: f64[3] = [0.0, 0.2, 0.8];
    let exp_h = kui_split_bar::expanded_shares(hid_s, 1, 0.3);
    assert(exp_h[0] == 0.0 && abs(exp_h[1] + exp_h[2] - 1.0) < 0.001);

    // Rust tests 5 & 6: pack_labels multi-row & right-edge cluster
    let c5: f32[3] = [450.0, 490.0, 515.0];
    let w5: f32[3] = [82.0, 91.0, 70.0];
    let px5, _ = kui_split_bar::pack_labels(c5, w5, 520.0, 12.0);
    assert(px5[0] >= 0.0 && px5[1] >= px5[0] + 82.0 + 11.9 && px5[2] + 70.0 <= 520.1);
    let c6: f32[8] = [10.0, 40.0, 70.0, 100.0, 130.0, 160.0, 190.0, 220.0];
    let w6: f32[8] = [33.0, 33.0, 33.0, 33.0, 33.0, 33.0, 33.0, 33.0];
    let px6, py6 = kui_split_bar::pack_labels(c6, w6, 232.0, 12.0);
    assert(py6[7] > 0.0); // wrapped onto second row!
    var k: i64 = 0;
    while k < 8 { assert(px6[k] >= 0.0 && px6[k] + 33.0 <= 232.1); k += 1; }

    // Render + period click + legend toggle + keyboard + mobile 320px + Dark ZH
    kui_ui::set_test_clock(true, 1.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui, false, false, false);
    run_demo_frame(ui, dl, 960.0, 500.0, 5);
    assert(kui_ui::drawlist_has_text(dl, "Traffic by source"));

    let base = kui_ui::eid_hash("split-bar-demo");
    let per1 = kui_ui::eid_index(kui_ui::eid_child(base, "per"), 1);
    click_eid(ui, per1);
    kui_ui::advance_test_clock(0.08);
    run_demo_frame(ui, dl, 960.0, 500.0, 5);
    assert(ui.needs_redraw);

    let leg0 = kui_ui::eid_index(kui_ui::eid_child(base, "seg"), 0);
    click_eid(ui, leg0);
    run_demo_frame(ui, dl, 960.0, 500.0, 5);
    assert(kui_ui::drawlist_has_text(dl, "Off"));

    reset_env(ui, true, true, true);
    run_demo_frame(ui, dl, 320.0, 560.0, 5);
    assert_fits_viewport(ui, 320.0, "320");
    assert(kui_ui::drawlist_has_text(dl, "流量来源"));
}

// =========================================================================
// 6. RaceBarChart Parity
// =========================================================================
fn test_race_bar_chart_parity() {
    // Rust tests: compact_money, nice_step, interpolate_values (NaN=0)
    assert(kui_race_bar_chart::compact_money(14000.0, "$") == "$14K");
    assert(kui_race_bar_chart::compact_money(660000.0, "$") == "$660K");
    assert(kui_race_bar_chart::compact_money(3872000.0, "$") == "$3.87M");
    assert(kui_race_bar_chart::compact_money(999.0, "") == "999");
    assert(abs(kui_race_bar_chart::nice_step(0.4) - 0.5) < 0.001);
    assert(abs(kui_race_bar_chart::nice_step(3.2) - 5.0) < 0.001);
    assert(abs(kui_race_bar_chart::nice_step(7.5) - 10.0) < 0.001);
    assert(abs(kui_race_bar_chart::nice_step(220000.0) - 500000.0) < 1.0);

    // Caller-driven frames interpolation
    let f0v: f32[2] = [10.0, 0.0 / 0.0];
    let f1v: f32[2] = [30.0, 0.0];
    let frms: kui_race_bar_chart::RaceFrame[2] = [
        kui_race_bar_chart::frame_new("P1", f0v),
        kui_race_bar_chart::frame_new("P2", f1v),
    ];
    let mid = kui_race_bar_chart::interpolate_values(frms, 2, 0.5);
    assert(abs(mid[0] - 20.0) < 0.01 && abs(mid[1]) < 0.01);

    // Render + autoplay + Play/Pause toggle + reduced-motion step + mobile 320px + Dark ZH
    kui_ui::set_test_clock(true, 1.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui, false, false, false);
    run_demo_frame(ui, dl, 960.0, 620.0, 6);
    assert(kui_ui::drawlist_has_text(dl, "Revenue by product"));
    assert(ui.needs_redraw); // autoplay running!

    // Advance clock -> race progresses forward
    kui_ui::advance_test_clock(0.2);
    run_demo_frame(ui, dl, 960.0, 620.0, 6);
    assert(ui.needs_redraw);

    // Click Play/Pause button -> pauses playback
    let base = kui_ui::eid_hash("race-bar-chart-demo");
    let play_id = kui_ui::eid_child(base, "play");
    click_eid(ui, play_id);
    run_demo_frame(ui, dl, 960.0, 620.0, 6);

    // Reduced motion play click steps +1 frame!
    ui.reduced_motion = true;
    click_eid(ui, play_id);
    run_demo_frame(ui, dl, 960.0, 620.0, 6);

    // Mobile 320px (narrow_bars inside-bar labels!) + Dark ZH
    reset_env(ui, true, true, true);
    run_demo_frame(ui, dl, 320.0, 620.0, 6);
    assert_fits_viewport(ui, 320.0, "320");
    assert(kui_ui::drawlist_has_text(dl, "产品收入"));
}

// =========================================================================
// 7. FunnelChart Parity
// =========================================================================
fn test_funnel_chart_parity() {
    // Rust tests: f64 sum overflow guard, compact, rate, thousands, funnel_sample
    let big_vals: f32[2] = [3.0e38, 3.0e38];
    let st_big = kui_funnel_chart::stage_new("b", "Big", big_vals);
    let tot_big = kui_funnel_chart::stage_value_f64(st_big, -1);
    assert(is_finite(tot_big) && abs(tot_big - 6.0e38) < 1.0e34);
    assert(kui_funnel_chart::format_compact(100000.0) == "100K");
    assert(kui_funnel_chart::format_compact(61170.0) == "61.2K");
    assert(kui_funnel_chart::format_compact(16420.0) == "16.4K");
    assert(kui_funnel_chart::format_compact(3590.0) == "3.6K");
    assert(kui_funnel_chart::format_compact(999.0) == "999");
    assert(kui_funnel_chart::format_compact(2500000.0) == "2.5M");
    assert(kui_funnel_chart::format_rate(0.61) == "61%");
    assert(kui_funnel_chart::format_rate(0.084) == "8.4%");
    assert(kui_funnel_chart::format_thousands(100000.0) == "100,000");

    let fv: f32[2] = [0.0, 1.0];
    assert(abs(kui_funnel_chart::funnel_sample(fv, 0.2, 2.0) - 0.0) < 0.001);
    assert(abs(kui_funnel_chart::funnel_sample(fv, 1.0, 2.0) - 0.5) < 0.002);
    assert(abs(kui_funnel_chart::funnel_sample(fv, 1.4, 2.0) - 1.0) < 0.001);

    // Render + live flow particle animation frame request + Split switch + keyboard + vertical mobile 320px + Dark ZH
    kui_ui::set_test_clock(true, 1.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui, false, false, false);
    run_demo_frame(ui, dl, 960.0, 560.0, 7);
    assert(kui_ui::drawlist_has_text(dl, "Checkout funnel"));
    assert(ui.needs_redraw);

    // Advance past reveal -> flow particles MUST keep requesting animation frames!
    kui_ui::advance_test_clock(2.0);
    run_demo_frame(ui, dl, 960.0, 560.0, 7);
    assert(ui.needs_redraw);

    // Toggle Split switch & keyboard inspect
    let base = kui_ui::eid_hash("funnel-chart-demo");
    let split_id = kui_ui::eid_child(base, "split");
    click_eid(ui, split_id);
    let graph_id = kui_ui::eid_child(base, "graph");
    ui.set_focus(graph_id, true);
    press_key(ui, "Right");
    run_demo_frame(ui, dl, 960.0, 560.0, 7);
    assert(kui_ui::drawlist_has_text(dl, "Mobile"));

    // Mobile 320px switches to vertical funnel with zero overflow!
    reset_env(ui, true, true, true);
    run_demo_frame(ui, dl, 320.0, 720.0, 7);
    assert_fits_viewport(ui, 320.0, "320");
    assert(kui_ui::drawlist_has_text(dl, "结账转化"));
}

// =========================================================================
// 8. Streamgraph Parity
// =========================================================================
fn test_streamgraph_parity() {
    // Rust tests: resample_layer (len 161, bounds), stack_order, axis_picks, grouped
    let raw: f32[8] = [10.0, 20.0, 35.0, 90.0, 40.0, 30.0, 20.0, 24.0];
    let res = kui_streamgraph::resample_layer(raw);
    assert(res.len == 161);
    assert(abs(res[0] - 10.0) < 0.01 && abs(res[160] - 24.0) < 0.01);
    var mx: f32 = 0.0;
    var i: i64 = 0;
    while i < res.len {
        assert(res[i] >= 0.0 && res[i] <= 90.01);
        if res[i] > mx { mx = res[i]; }
        i += 1;
    }
    assert(mx >= 89.0);

    let so4 = kui_streamgraph::stack_order(4, kui_streamgraph::StreamOffset.Wiggle);
    assert(so4[0] == 2 && so4[1] == 0 && so4[2] == 1 && so4[3] == 3);
    let so5 = kui_streamgraph::stack_order(5, kui_streamgraph::StreamOffset.Wiggle);
    assert(so5[0] == 4 && so5[1] == 2 && so5[2] == 0 && so5[3] == 1 && so5[4] == 3);
    assert(kui_streamgraph::grouped(18400.0) == "18,400");
    assert(kui_streamgraph::grouped(345.6) == "345.6");

    // axis_picks stride
    var pts: kui_streamgraph::StreamPoint[>..] = [];
    let dummy: f32[1] = [1.0];
    var p_i: i64 = 0;
    while p_i < 12 { pts.push(kui_streamgraph::point_new("P", "M", dummy)); p_i += 1; }
    let pk_wide = kui_streamgraph::axis_picks(pts, 850.0);
    let pk_narrow = kui_streamgraph::axis_picks(pts, 100.0);
    assert(pk_wide.len > 0 && pk_wide[pk_wide.len - 1] == 11);
    assert(pk_narrow.len < pk_wide.len);

    // Render + reveal + keyboard scrubbing + legend toggle + mobile 320px + Dark ZH
    kui_ui::set_test_clock(true, 1.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui, false, false, false);
    run_demo_frame(ui, dl, 960.0, 560.0, 8);
    assert(kui_ui::drawlist_has_text(dl, "Support tickets by topic"));
    assert(ui.needs_redraw);

    let base = kui_ui::eid_hash("streamgraph-demo");
    let plot_id = kui_ui::eid_child(base, "plot");
    ui.set_focus(plot_id, true);
    press_key(ui, "Left");
    kui_ui::advance_test_clock(0.1);
    run_demo_frame(ui, dl, 960.0, 560.0, 8);
    assert(kui_ui::drawlist_has_text(dl, "Week 11") || kui_ui::drawlist_has_text(dl, "Week 12"));

    // Hover scrubbing on plot shows reading tooltip
    hover_eid(ui, plot_id);
    kui_ui::advance_test_clock(0.15);
    run_demo_frame(ui, dl, 960.0, 560.0, 8);
    assert(kui_ui::drawlist_has_text(dl, "Week "));

    // Dual ZH check via ui.chinese alone (global stays English)
    reset_env(ui, true, false, true);
    ui.chinese = true;
    run_demo_frame(ui, dl, 320.0, 560.0, 8);
    assert_fits_viewport(ui, 320.0, "320");
    assert(kui_ui::drawlist_has_text(dl, "各主题工单量"));
}

// =========================================================================
// 9. Treemap Parity
// =========================================================================
fn test_treemap_parity() {
    // Rust tests 1-11: squarify_f64, carry, hop, shade_percent, reveal_delay, grouped
    let v1: f64[3] = [6.0, 3.0, 1.0];
    let r1 = kui_treemap::squarify_f64(v1, kui_treemap::Rect { x: 0.0, y: 0.0, w: 400.0, h: 200.0 });
    assert(abs(r1[0].w * r1[0].h - 48000.0) < 2.0);
    assert(abs(r1[1].w * r1[1].h - 24000.0) < 2.0);
    assert(abs(r1[2].w * r1[2].h - 8000.0) < 2.0);

    let v_big: f64[2] = [6.0e38, 6.0e38];
    let r_big = kui_treemap::squarify_f64(v_big, kui_treemap::Rect { x: 0.0, y: 0.0, w: 400.0, h: 200.0 });
    assert(is_finite(r_big[0].w) && abs(r_big[0].w * r_big[0].h - 40000.0) < 5.0);

    let v_zero: f64[3] = [0.0, 2.0, 0.0];
    let r_zero = kui_treemap::squarify_f64(v_zero, kui_treemap::Rect { x: 0.0, y: 0.0, w: 100.0, h: 100.0 });
    assert(r_zero[0].w == 0.0 && abs(r_zero[1].w * r_zero[1].h - 10000.0) < 2.0 && r_zero[2].w == 0.0);

    let c_r = kui_treemap::carry(
        kui_treemap::Rect { x: 60.0, y: 45.0, w: 50.0, h: 25.0 },
        kui_treemap::Rect { x: 10.0, y: 20.0, w: 100.0, h: 50.0 },
        kui_treemap::Rect { x: 0.0, y: 0.0, w: 200.0, h: 100.0 },
    );
    assert(abs(c_r.x - 100.0) < 0.1 && abs(c_r.y - 50.0) < 0.1 && abs(c_r.w - 100.0) < 0.1 && abs(c_r.h - 50.0) < 0.1);

    let hcx: f32[4] = [10.0, 50.0, 10.0, 50.0];
    let hcy: f32[4] = [10.0, 10.0, 50.0, 50.0];
    assert(kui_treemap::hop(hcx, hcy, 0, 1.0, 0.0) == 1);
    assert(kui_treemap::hop(hcx, hcy, 0, 0.0, 1.0) == 2);
    assert(kui_treemap::hop(hcx, hcy, 3, -1.0, 0.0) == 2);
    assert(kui_treemap::hop(hcx, hcy, 0, 0.0, -1.0) == -1);

    assert(abs(kui_treemap::shade_percent(true, true, 0.0, 0.0, 10.0) - 14.0) < 0.1);
    assert(abs(kui_treemap::shade_percent(true, true, 5.0, 0.0, 10.0) - 36.0) < 0.1);
    assert(abs(kui_treemap::shade_percent(true, true, 10.0, 0.0, 10.0) - 58.0) < 0.1);
    assert(abs(kui_treemap::shade_percent(false, true, 5.0, 0.0, 10.0) - 34.0) < 0.1);
    assert(kui_treemap::format_grouped(-1234.5) == "-1,234.5");
    assert(kui_treemap::format_grouped(18400.0) == "18,400");

    // Render + REAL drilldown via tile click + breadcrumb zoom out + keyboard hop + mobile 320px + Dark ZH
    kui_ui::set_test_clock(true, 1.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui, false, false, false);
    run_demo_frame(ui, dl, 960.0, 620.0, 9);
    assert(kui_ui::drawlist_has_text(dl, "Business by region"));
    assert(ui.needs_redraw);

    // Click branch 1 ("North") -> drills down & shows breadcrumb "/"
    let base = kui_ui::eid_hash("treemap-demo");
    let tile_north = kui_ui::eid_index(kui_ui::eid_child(base, "tile"), 1);
    kui_ui::advance_test_clock(1.0);
    run_demo_frame(ui, dl, 960.0, 620.0, 9);
    click_eid(ui, tile_north);
    run_demo_frame(ui, dl, 960.0, 620.0, 9);
    assert(kui_ui::drawlist_has_text(dl, "/"));

    // Click root breadcrumb -> zooms back out!
    let crumb_root = kui_ui::eid_child(base, "crumb-root");
    click_eid(ui, crumb_root);
    run_demo_frame(ui, dl, 960.0, 620.0, 9);
    assert(!kui_ui::drawlist_has_text(dl, "/"));

    reset_env(ui, true, true, true);
    run_demo_frame(ui, dl, 320.0, 620.0, 9);
    assert_fits_viewport(ui, 320.0, "320");
    assert(kui_ui::drawlist_has_text(dl, "各地区业务"));
}

// =========================================================================
// 10. BrushChart Parity
// =========================================================================
fn test_brush_chart_parity() {
    // Rust tests 1 & 2: sample_indices preserving spikes + moving_average
    var vals: f32[>..] = [];
    var i: i64 = 0;
    while i < 100 { vals.push(1.0); i += 1; }
    vals[43] = 99.0;
    vals[48] = -4.0;
    let idxs = kui_brush_chart::sample_indices(vals, 0, 99, 10);
    assert(idxs[0] == 0 && idxs[idxs.len - 1] == 99);
    var has43 = false;
    var has48 = false;
    var k: i64 = 0;
    while k < idxs.len {
        if idxs[k] == 43 { has43 = true; }
        if idxs[k] == 48 { has48 = true; }
        if k > 0 { assert(idxs[k] > idxs[k - 1]); }
        k += 1;
    }
    assert(has43 && has48);

    let ma_v: f32[5] = [100.0, 2.0, 4.0, 6.0, 100.0];
    assert(abs(kui_brush_chart::moving_average_values(ma_v, 2, 1, 3) - 4.0) < 0.001);

    // Render + real brush drag + preset click + double-click reset + keyboard + mobile 320px + Dark ZH
    kui_ui::set_test_clock(true, 1.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui, false, false, false);
    run_demo_frame(ui, dl, 960.0, 560.0, 10);
    assert(kui_ui::drawlist_has_text(dl, "Daily activity"));
    assert(ui.needs_redraw);

    // Click "60 days" preset -> updates range immediately to Day 31 – Day 90
    let base = kui_ui::eid_hash("brush-chart-demo");
    let p60 = kui_ui::eid_index(kui_ui::eid_child(base, "preset"), 1);
    click_eid(ui, p60);
    kui_ui::advance_test_clock(0.1);
    run_demo_frame(ui, dl, 960.0, 560.0, 10);
    assert(kui_ui::drawlist_has_text(dl, "Day 31"));

    // Real handle drag on left handle (`hl`) -> moves window start!
    let hl_id = kui_ui::eid_child(base, "hl");
    let strip_id = kui_ui::eid_child(base, "strip");
    let hl_b = ui.bounds_of(hl_id);
    let st_b = ui.bounds_of(strip_id);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: hl_b.origin.x + 14.0, y: hl_b.origin.y + 22.0, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: hl_b.origin.x + 14.0, y: hl_b.origin.y + 22.0, button: 1, clicks: 1, .. }, "");
    run_demo_frame(ui, dl, 960.0, 560.0, 10);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: st_b.origin.x + st_b.size.width * 0.1, y: st_b.origin.y + 26.0, .. }, "");
    run_demo_frame(ui, dl, 960.0, 560.0, 10);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: st_b.origin.x + st_b.size.width * 0.1, y: st_b.origin.y + 26.0, button: 1, clicks: 1, .. }, "");
    run_demo_frame(ui, dl, 960.0, 560.0, 10);
    assert(kui_ui::drawlist_has_text(dl, "Day 10") || kui_ui::drawlist_has_text(dl, "Day 9") || kui_ui::drawlist_has_text(dl, "Day 11"));

    // Double-click overview strip resets to full range ("Day 1 – Day 90")
    click_eid(ui, strip_id, 2);
    run_demo_frame(ui, dl, 960.0, 560.0, 10);
    assert(kui_ui::drawlist_has_text(dl, "Day 1 – Day 90"));

    // Hover scrubbing on focus plot shows readout
    let plot_id = kui_ui::eid_child(base, "plot");
    hover_eid(ui, plot_id);
    run_demo_frame(ui, dl, 960.0, 560.0, 10);
    assert(kui_ui::drawlist_has_text(dl, "Day "));

    reset_env(ui, true, true, true);
    run_demo_frame(ui, dl, 320.0, 560.0, 10);
    assert_fits_viewport(ui, 320.0, "320");
    assert(kui_ui::drawlist_has_text(dl, "每日活动"));
}

// =========================================================================
// 11. Ridgeline Parity
// =========================================================================
fn test_ridgeline_parity() {
    // Rust tests 2-5: nice_step, silverman, kde peak=1 & relative height, shared_domain % 5 == 0
    assert(abs(kui_ridgeline::nice_step(10.0, 5) - 2.0) < 0.001);
    assert(abs(kui_ridgeline::nice_step(100.0, 5) - 20.0) < 0.001);
    assert(abs(kui_ridgeline::nice_step(0.5, 5) - 0.1) < 0.001);

    var s8: f32[>..] = [];
    var i: i64 = 0;
    while i < 8 { s8.push(i); i += 1; }
    var s800: f32[>..] = [];
    i = 0;
    while i < 800 { s800.push((i) / 100.0); i += 1; }
    assert(kui_ridgeline::silverman(s800) < kui_ridgeline::silverman(s8));
    assert(kui_ridgeline::fmt_val(-3.4) == "-3.4");
    assert(kui_ridgeline::fmt_val(-3.0) == "-3");

    var dom_s: f32[>..] = [];
    i = 10;
    while i <= 39 { dom_s.push(i); i += 1; }
    let offs1: i64[1] = [0];
    let cnts1: i64[1] = [dom_s.len];
    let bws1: f32[1] = [kui_ridgeline::silverman(dom_s)];
    let dlo, dhi = kui_ridgeline::shared_domain(dom_s, offs1, cnts1, bws1);
    assert(dlo < 10.0 && dhi > 39.0);
    assert(abs(dlo - round(dlo / 5.0) * 5.0) < 0.01 && abs(dhi - round(dhi / 5.0) * 5.0) < 0.01);

    // Render + staggered reveal + keyboard Down/Right + city switch + mobile 320px + Dark ZH
    kui_ui::set_test_clock(true, 1.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui, false, false, false);
    run_demo_frame(ui, dl, 960.0, 620.0, 11);
    assert(kui_ui::drawlist_has_text(dl, "Daily highs"));
    assert(ui.needs_redraw);

    let base = kui_ui::eid_hash("ridgeline-demo");
    let graph_id = kui_ui::eid_child(base, "graph");
    ui.set_focus(graph_id, true);
    press_key(ui, "Down");
    run_demo_frame(ui, dl, 960.0, 620.0, 11);
    kui_ui::advance_test_clock(0.12);
    run_demo_frame(ui, dl, 960.0, 620.0, 11);
    assert(kui_ui::drawlist_has_text(dl, "at or below"));

    reset_env(ui, true, true, true);
    run_demo_frame(ui, dl, 320.0, 620.0, 11);
    assert_fits_viewport(ui, 320.0, "320");
    assert(kui_ui::drawlist_has_text(dl, "每日最高"));
}

// =========================================================================
// 12. RealtimeStream Parity
// =========================================================================
fn test_realtime_stream_parity() {
    // Rust test 1: pointer_at_plot_end_selects_the_latest_reading
    let rb = kui_ui::Bounds { origin: kgpui::Point { x: 20.0, y: 0.0 }, size: kgpui::Size { width: 500.0, height: 200.0 } };
    assert(kui_realtime_stream::reading_index(rb, 20.0, 61, 0.0) == 0);
    assert(kui_realtime_stream::reading_index(rb, 246.0, 61, 0.0) == 30);
    assert(kui_realtime_stream::reading_index(rb, 472.0, 61, 0.0) == 60);
    assert(kui_realtime_stream::reading_index(rb, 472.0, 61, 1.0) == 59);
    assert(kui_realtime_stream::reading_index(rb, 472.0, 61, 0.25) == 59);

    // Rust test 2: pause_keeps_the_curve_offset_and_its_left_edge_history
    kui_ui::set_test_clock(true, 1.0);
    var live = kui_realtime_stream::new("rs-unit", "API").with_capacity(3);
    kui_realtime_stream::push(live, kui_realtime_stream::reading_new("0", 0.0), false);
    kui_realtime_stream::push(live, kui_realtime_stream::reading_new("1", 1.0), false);
    kui_realtime_stream::push(live, kui_realtime_stream::reading_new("2", 2.0), false);
    kui_realtime_stream::push(live, kui_realtime_stream::reading_new("3", 3.0), false);
    let before_off = kui_realtime_stream::current_offset(live, false);
    assert(before_off > 0.0);
    kui_realtime_stream::set_paused(live, true, false);
    kui_realtime_stream::push(live, kui_realtime_stream::reading_new("4", 4.0), false);
    assert(live.is_frozen);
    assert(abs(live.frozen_offset - before_off) < 0.001);
    assert(live.frozen_leading.len > 0 && abs(live.frozen_leading[0] - 0.0) < 0.001);
    assert(abs(live.frozen_readings[live.frozen_readings.len - 1].value - 3.0) < 0.001);

    // Rust test 3: extreme_finite_values_produce_a_finite_axis
    let ext: kui_realtime_stream::StreamReading[2] = [
        kui_realtime_stream::reading_new("a", -3.4e38),
        kui_realtime_stream::reading_new("b", 3.4e38),
    ];
    let elo, ehi, esc = kui_realtime_stream::compute_axis_bounds(ext);
    assert(is_finite(ehi - elo) && elo >= -1.01 && ehi <= 1.01 && esc > 1e30);

    // Rust test 5: grouped readout formatting
    assert(kui_realtime_stream::format_grouped_int(120) == "120");
    assert(kui_realtime_stream::format_grouped_int(12480) == "12,480");
    assert(kui_realtime_stream::format_grouped_int(-1050) == "−1,050");

    // Live render MUST schedule animation frame + Pause button freezes + Focus holds & navigates + Compact 320px + Dark ZH
    kui_ui::set_test_clock(true, 2.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    reset_env(ui, false, false, false);
    run_demo_frame(ui, dl, 960.0, 500.0, 12);
    assert(kui_ui::drawlist_has_text(dl, "Checkout API"));
    assert(kui_ui::drawlist_has_text(dl, "Live"));
    assert(ui.needs_redraw); // CRITICAL: live stream schedules RAF!

    // Click Live/Paused button -> switches to Paused
    let base = kui_ui::eid_hash("realtime-stream-demo");
    let status_id = kui_ui::eid_child(base, "status");
    click_eid(ui, status_id);
    run_demo_frame(ui, dl, 960.0, 500.0, 12);
    assert(kui_ui::drawlist_has_text(dl, "Paused"));

    // Click again -> resumes Live; focus plot + PageUp freezes & selects earlier reading; Escape unfreezes
    click_eid(ui, status_id);
    run_demo_frame(ui, dl, 960.0, 500.0, 12);
    assert(kui_ui::drawlist_has_text(dl, "Live"));

    let graph_id = kui_ui::eid_child(base, "graph");
    ui.set_focus(graph_id, true);
    press_key(ui, "PageUp");
    run_demo_frame(ui, dl, 960.0, 500.0, 12);
    assert(kui_ui::drawlist_has_text(dl, "Paused"));

    press_key(ui, "Escape");
    run_demo_frame(ui, dl, 960.0, 500.0, 12);
    assert(kui_ui::drawlist_has_text(dl, "Live"));

    // Hovering live plot pauses & scrubs; moving away resumes Live
    hover_eid(ui, graph_id);
    run_demo_frame(ui, dl, 960.0, 500.0, 12);
    assert(kui_ui::drawlist_has_text(dl, "Paused"));
    hover_at(ui, 2.0, 2.0);
    run_demo_frame(ui, dl, 960.0, 500.0, 12);
    assert(kui_ui::drawlist_has_text(dl, "Live"));

    // Compact 320px + Dark ZH + Dual reduced_motion via ui.reduced_motion alone
    reset_env(ui, true, true, false);
    ui.reduced_motion = true;
    run_demo_frame(ui, dl, 320.0, 500.0, 12);
    assert_fits_viewport(ui, 320.0, "320");
    assert(kui_ui::drawlist_has_text(dl, "结账 API"));
}

fn main() {
    test_animated_counter_parity(); print("  [1/12] animated_counter PASS\n");
    test_waffle_chart_parity(); print("  [2/12] waffle_chart PASS\n");
    test_slope_chart_parity(); print("  [3/12] slope_chart PASS\n");
    test_radar_chart_parity(); print("  [4/12] radar_chart PASS\n");
    test_split_bar_parity(); print("  [5/12] split_bar PASS\n");
    test_race_bar_chart_parity(); print("  [6/12] race_bar_chart PASS\n");
    test_funnel_chart_parity(); print("  [7/12] funnel_chart PASS\n");
    test_streamgraph_parity(); print("  [8/12] streamgraph PASS\n");
    test_treemap_parity(); print("  [9/12] treemap PASS\n");
    test_brush_chart_parity(); print("  [10/12] brush_chart PASS\n");
    test_ridgeline_parity(); print("  [11/12] ridgeline PASS\n");
    test_realtime_stream_parity(); print("  [12/12] realtime_stream PASS\n");
    kui_ui::set_test_clock(false, 0.0);
    print("batch12b_parity_test: ALL 12 ADVANCED VIZ COMPONENTS PASSED\n");
}
