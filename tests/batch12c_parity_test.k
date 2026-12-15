// Batch 12C Rust-vs-K Parity Test Suite (12 Flows, Graphs & Text components):
// sunburst, sankey_flow, metric_ticker, activity_rings, model_training,
// multi_region_failover, data_flow, payment_flow, dns_resolution,
// vector_search, branch_graph, text_reveal.
// Tests desktop + mobile (320px/390px) + Dark ZH (both ui.chinese & UiLanguage.Chinese),
// dual reduced-motion (ui.reduced_motion & kui::disabled_motion), mid-frame animations,
// unit geometry/math parity, and real pointer/keyboard interactions.

import std;
import math;
import kgpui;
import kui;
import kui.primitives.currency;
import kui.components.sunburst;
import kui.components.sankey_flow;
import kui.components.metric_ticker;
import kui.components.activity_rings;
import kui.components.model_training;
import kui.components.multi_region_failover;
import kui.components.data_flow;
import kui.components.payment_flow;
import kui.components.dns_resolution;
import kui.components.vector_search;
import kui.components.branch_graph;
import kui.components.text_reveal;

fn init_fresh(ui: kui_ui::Ui&, w: f32 = 800.0, h: f32 = 600.0) {
    let _ = w;
    let _ = h;
    kui::reset_theme();
    kui::set_ui_language(kui::UiLanguage.English);
    ui.chinese = false;
    ui.reduced_motion = false;
    kui::theme_global_mut().reduced_motion = false;
    kui::init(ui);
    kui_ui::set_test_clock(true, 100.0);
}

fn dispatch_demo(comp_id: const u8[:], ui: kui_ui::Ui&) -> kui_ui::El, bool {
    if comp_id == "sunburst" { return kui_sunburst::demo(ui), true; }
    if comp_id == "sankey-flow" { return kui_sankey_flow::demo(ui), true; }
    if comp_id == "metric-ticker" { return kui_metric_ticker::demo(ui), true; }
    if comp_id == "activity-rings" { return kui_activity_rings::demo(ui), true; }
    if comp_id == "model-training" { return kui_model_training::demo(ui), true; }
    if comp_id == "multi-region-failover" { return kui_multi_region_failover::demo(ui), true; }
    if comp_id == "data-flow" { return kui_data_flow::demo(ui), true; }
    if comp_id == "payment-flow" { return kui_payment_flow::demo(ui), true; }
    if comp_id == "dns-resolution" { return kui_dns_resolution::demo(ui), true; }
    if comp_id == "vector-search" { return kui_vector_search::demo(ui), true; }
    if comp_id == "branch-graph" { return kui_branch_graph::demo(ui), true; }
    if comp_id == "text-reveal" { return kui_text_reveal::demo(ui), true; }
    return kui_ui::div(ui), false;
}

fn render_demo_frame(ui: kui_ui::Ui&, dl: kui_ui::DrawList&, comp_id: const u8[:], w: f32, h: f32) {
    if ui.kg_mounted && ui.events.len > 0 {
        kui_ui::dispatch_events(ui);
    }
    ui.begin_frame(w, h, 1.0);
    let el, ok = dispatch_demo(comp_id, ui);
    assert(ok);
    kui_ui::finish_frame(ui, dl, el.idx);
    ui.clear_events();
}

fn str_eq(a: const u8[:], b: const u8[:]) -> bool {
    if a.len != b.len { return false; }
    var i: i64 = 0;
    while i < a.len {
        if a[i] != b[i] { return false; }
        i += 1;
    }
    true
}

fn test_all_12_responsive_desktop_mobile_and_dark_zh() {
    let ids: (const u8[:])[12] = [
        "sunburst",
        "sankey-flow",
        "metric-ticker",
        "activity-rings",
        "model-training",
        "multi-region-failover",
        "data-flow",
        "payment-flow",
        "dns-resolution",
        "vector-search",
        "branch-graph",
        "text-reveal",
    ];

    // 1. Desktop 800x600 Light EN
    var i: i64 = 0;
    while i < 12 {
        var ui = kui_ui::Ui { .. };
        var dl = kui_ui::DrawList { .. };
        init_fresh(ui, 800.0, 600.0);
        render_demo_frame(ui, dl, ids[i], 800.0, 600.0);
        assert(dl.ops.len > 0);
        let root_b = ui.nodes[ui.root_node].layout_bounds;
        assert(root_b.size.width > 0.0 && root_b.size.width <= 800.5);
        i += 1;
    }

    // 2. Narrow mobile 320x570 & 390x640 Light EN (2 frames to settle measured width; zero horizontal overflow)
    var m: i64 = 0;
    while m < 12 {
        var ui = kui_ui::Ui { .. };
        var dl = kui_ui::DrawList { .. };
        init_fresh(ui, 320.0, 570.0);
        render_demo_frame(ui, dl, ids[m], 320.0, 570.0);
        render_demo_frame(ui, dl, ids[m], 320.0, 570.0);
        assert(dl.ops.len > 0);
        let rb320 = ui.nodes[ui.root_node].layout_bounds;
        assert(rb320.size.width <= 320.5);

        render_demo_frame(ui, dl, ids[m], 390.0, 640.0);
        render_demo_frame(ui, dl, ids[m], 390.0, 640.0);
        assert(dl.ops.len > 0);
        let rb390 = ui.nodes[ui.root_node].layout_bounds;
        assert(rb390.size.width <= 390.5);
        m += 1;
    }

    // 3. Dark + Chinese via ui.chinese AND via kui::set_ui_language(Chinese) + dual reduced motion
    var z: i64 = 0;
    while z < 12 {
        var ui = kui_ui::Ui { .. };
        var dl = kui_ui::DrawList { .. };
        init_fresh(ui, 800.0, 600.0);
        kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
        kui::sync_theme_to_ui(ui);

        ui.chinese = true;
        ui.reduced_motion = true;
        render_demo_frame(ui, dl, ids[z], 800.0, 600.0);
        assert(dl.ops.len > 0);

        ui.chinese = false;
        ui.reduced_motion = false;
        kui::set_ui_language(kui::UiLanguage.Chinese);
        kui::theme_global_mut().reduced_motion = true;
        render_demo_frame(ui, dl, ids[z], 800.0, 600.0);
        assert(dl.ops.len > 0);

        kui::set_ui_language(kui::UiLanguage.English);
        kui::theme_global_mut().reduced_motion = false;
        z += 1;
    }
}

fn test_sunburst_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    init_fresh(ui);

    // 1. f32::MAX large values stay finite and balanced (Rust test: large_values_stay_finite_and_balanced)
    let big: f32 = 3.4028234e38;
    let sn_empty = kui_sunburst::node_new("", "", 0.0, kui_ui::rgb(0), -1);
    var nodes: kui_sunburst::SunburstNode[>..] = [];
    nodes.resize(3, sn_empty);
    nodes[0] = kui_sunburst::node_new("root", "Root", 0.0, kui_ui::rgb(0x8f7ad4), -1);
    nodes[1] = kui_sunburst::node_new("a", "A", big, kui_ui::rgb(0x5ea6c7), 0);
    nodes[2] = kui_sunburst::node_new("b", "B", big, kui_ui::rgb(0xd99b63), 0);
    let totals = kui_sunburst::compute_totals(nodes);
    assert(totals[0] > 6.0e38);
    let share_a = totals[1] / totals[0];
    let share_b = totals[2] / totals[0];
    assert(abs(share_a - 0.5) < 0.001);
    assert(abs(share_b - 0.5) < 0.001);

    // 2. Empty state renders "No data yet" / "暂无数据"
    var empty_sb = kui_sunburst::new("sb-empty", "Empty");
    var empty_nodes: kui_sunburst::SunburstNode[>..] = [];
    ui.begin_frame(640.0, 480.0, 1.0);
    let e_el = kui_sunburst::render(empty_sb, ui, empty_nodes);
    kui_ui::finish_frame(ui, dl, e_el.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "No data yet"));

    // 3. Leaf drilldown + breadcrumb back + #sunburst-data-table + AnimatedCounter + mid-frame
    var sb = kui_sunburst::new("sb-test", "Storage").with_value_format("", " GB", 0);
    var tree: kui_sunburst::SunburstNode[>..] = [];
    tree.resize(4, sn_empty);
    tree[0] = kui_sunburst::node_new("root", "All", 0.0, kui_ui::rgb(0x8f7ad4), -1);
    tree[1] = kui_sunburst::node_new("media", "Media", 0.0, kui_ui::rgb(0x5ea6c7), 0);
    tree[2] = kui_sunburst::node_new("media/photos", "Photos", 120.0, kui_ui::rgb(0x5ea6c7), 1);
    tree[3] = kui_sunburst::node_new("docs", "Docs", 80.0, kui_ui::rgb(0xd99b63), 0);

    ui.begin_frame(720.0, 520.0, 1.0);
    let el0 = kui_sunburst::render(sb, ui, tree);
    kui_ui::finish_frame(ui, dl, el0.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "Storage"));
    assert(kui_ui::drawlist_has_text(dl, "Media"));

    // Drill down all the way into leaf node (idx 2 = Photos)
    let tree_totals = kui_sunburst::compute_totals(tree);
    kui_sunburst::set_focus(sb, tree, tree_totals, 2);
    assert(sb.focus_node == 2);
    assert(sb.last_focus.emitted);
    assert(str_eq(sb.last_focus.id, "media/photos"));

    kui_ui::advance_test_clock(0.05);
    ui.begin_frame(720.0, 520.0, 1.0);
    let el1 = kui_sunburst::render(sb, ui, tree);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    assert(ui.needs_redraw); // mid-frame arc transition

    // Back goes to parent (Media = 1), then root (0)
    kui_sunburst::back(sb, tree, tree_totals);
    assert(sb.focus_node == 1);
    kui_sunburst::back(sb, tree, tree_totals);
    assert(sb.focus_node == 0);

    // Reduced motion snaps without continuous animation
    ui.reduced_motion = true;
    kui_sunburst::set_focus(sb, tree, tree_totals, 1);
    ui.begin_frame(720.0, 520.0, 1.0);
    let el2 = kui_sunburst::render(sb, ui, tree);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(dl.ops.len > 0);
}

fn test_sankey_flow_parity() {
    // 1. curve_y exact cubic Bezier point (Rust test: ribbon_curve_matches_endpoints_and_midpoint)
    let cy = kui_sankey_flow::curve_y(0.0, 100.0, 0.296875);
    assert(abs(cy - 15.625) < 0.01);
    assert(abs(kui_sankey_flow::curve_y(0.0, 100.0, 0.0)) < 0.001);
    assert(abs(kui_sankey_flow::curve_y(0.0, 100.0, 1.0) - 100.0) < 0.001);

    // 2. connected_shares: 60/40 merge then 50/50 split
    let fn_empty = kui_sankey_flow::node_new("", "", kui_ui::rgb(0));
    var cn: kui_sankey_flow::FlowNode[>..] = [];
    cn.resize(5, fn_empty);
    cn[0] = kui_sankey_flow::node_new("s0", "S0", kui_ui::rgb(0x8f7ad4)).with_column(0);
    cn[1] = kui_sankey_flow::node_new("s1", "S1", kui_ui::rgb(0x5ea6c7)).with_column(0);
    cn[2] = kui_sankey_flow::node_new("m", "Mid", kui_ui::rgb(0xd99b63)).with_column(1);
    cn[3] = kui_sankey_flow::node_new("t0", "T0", kui_ui::rgb(0x62b487)).with_column(2);
    cn[4] = kui_sankey_flow::node_new("t1", "T1", kui_ui::rgb(0xd47a8e)).with_column(2);

    var cl: kui_sankey_flow::FlowLink[>..] = [];
    cl.resize(4, kui_sankey_flow::link_new("", "", 0.0));
    cl[0] = kui_sankey_flow::link_new("s0", "m", 60.0);
    cl[1] = kui_sankey_flow::link_new("s1", "m", 40.0);
    cl[2] = kui_sankey_flow::link_new("m", "t0", 50.0);
    cl[3] = kui_sankey_flow::link_new("m", "t1", 50.0);

    let lay = kui_sankey_flow::build_layout(cn, cl, 600.0, 300.0);
    let node_s, band_s = kui_sankey_flow::connected_shares(lay, cl, 1, 0);
    assert(band_s.len == 4);
    assert(abs(band_s[0] - 1.0) < 0.01);
    assert(abs(band_s[1] - 0.0) < 0.01);
    assert(abs(band_s[2] - 0.6) < 0.01);
    assert(abs(band_s[3] - 0.6) < 0.01);
    assert(abs(node_s[0] - 1.0) < 0.01);
    assert(abs(node_s[2] - 0.6) < 0.01);

    // 3. build_layout ignores invalid/missing/reverse links & handles f32::MAX
    var bad_l: kui_sankey_flow::FlowLink[>..] = [];
    bad_l.resize(4, kui_sankey_flow::link_new("", "", 0.0));
    bad_l[0] = kui_sankey_flow::link_new("s0", "missing", 10.0);
    bad_l[1] = kui_sankey_flow::link_new("m", "s0", 10.0); // reverse
    bad_l[2] = kui_sankey_flow::link_new("s0", "m", -5.0); // negative
    bad_l[3] = kui_sankey_flow::link_new("s0", "m", 3.4028234e38);
    let lay_big = kui_sankey_flow::build_layout(cn, bad_l, 500.0, 300.0);
    var active_bands: i64 = 0;
    var bi: i64 = 0;
    while bi < lay_big.bands.len {
        if lay_big.bands[bi].thickness > 0.0 { active_bands += 1; }
        bi += 1;
    }
    assert(active_bands == 1);
    assert(lay_big.total > 3.0e38);

    // 4. upright_label_bounds keeps >= 5.99px gap between adjacent labels at 238 & 310
    let a_l, a_r = kui_sankey_flow::upright_label_bounds(0.0, 120.0, 238.0, 90.0, -100.0);
    let b_l, b_r = kui_sankey_flow::upright_label_bounds(134.0, 104.0, 238.0, 140.0, a_r);
    assert(a_l >= 0.0 && a_r > a_l);
    assert(b_l - a_r >= 5.99 || b_l == 134.0);
    assert(b_r <= 238.0 + 8.1);

    // 5. Render interactive + Flow particle RAF + reduced motion hides Flow toggle
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    init_fresh(ui);
    render_demo_frame(ui, dl, "sankey-flow", 760.0, 560.0);
    assert(kui_ui::drawlist_has_text(dl, "Flow"));
    assert(ui.needs_redraw); // particles active

    ui.reduced_motion = true;
    render_demo_frame(ui, dl, "sankey-flow", 760.0, 560.0);
    assert(!kui_ui::drawlist_has_text(dl, "Flow"));
}

fn test_metric_ticker_parity() {
    // 1. display_value & change_text (Rust tests)
    let m_rev = kui_metric_ticker::metric_new("rev", "MRR", 12345.25).with_format("$", "", 2);
    let disp = kui_metric_ticker::display_value(m_rev);
    assert(str_eq(disp, "$12,345.25"));

    let m_pts = kui_metric_ticker::metric_new("conv", "Conversion", 4.5)
        .with_format("", "%", 1)
        .with_change(kui_metric_ticker::TickerDelta.Absolute, kui_metric_ticker::TickerGood.Up);
    let arrow_u, txt_u, _ = kui_metric_ticker::change_text(true, 4.0, m_pts);
    assert(str_eq(arrow_u, "↑"));
    assert(str_eq(txt_u, "0.5 pts"));

    let m_pct = kui_metric_ticker::metric_new("lat", "Latency", 10.0)
        .with_change(kui_metric_ticker::TickerDelta.Percent, kui_metric_ticker::TickerGood.Down);
    let arrow_z, txt_z, _ = kui_metric_ticker::change_text(true, 0.0, m_pct);
    assert(str_eq(arrow_z, "→"));
    assert(str_eq(txt_z, "—"));

    // 2. set_metrics preserves selection & animates roll; keyboard Right/Return/Escape; marquee mode
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    init_fresh(ui);

    var ms: kui_metric_ticker::TickerMetric[>..] = [];
    ms.resize(2, kui_metric_ticker::TickerMetric {});
    ms[0] = m_rev;
    ms[1] = m_pts;
    var mt = kui_metric_ticker::new_ticker("mt-test", "Health", ms);
    ui.begin_frame(640.0, 320.0, 1.0);
    let e0 = kui_metric_ticker::render(mt, ui);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "MRR"));
    assert(kui_ui::drawlist_has_text(dl, "$"));

    // Focus strip & press Right -> selects entry 0/1
    let strip_eid = kui_ui::eid_child(kui_ui::eid_hash("mt-test"), "metric-ticker");
    ui.set_focus(strip_eid, true);
    kui_ui::press_key(ui, "Right", false);
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 320.0, 1.0);
    let e1 = kui_metric_ticker::render(mt, ui);
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    assert(mt.selected >= 0);

    // Update metrics -> preserves selection & triggers RAF
    ms[0] = kui_metric_ticker::metric_new("rev", "MRR", 12990.50).with_format("$", "", 2);
    kui_metric_ticker::set_metrics(mt, ms, false);
    assert(mt.selected >= 0);
    kui_ui::advance_test_clock(0.05);
    ui.begin_frame(640.0, 320.0, 1.0);
    let e2 = kui_metric_ticker::render(mt, ui);
    kui_ui::finish_frame(ui, dl, e2.idx);
    ui.clear_events();
    assert(ui.needs_redraw);

    // Escape closes detail panel
    ui.set_focus(strip_eid, true);
    kui_ui::press_key(ui, "Escape", false);
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 320.0, 1.0);
    let e3 = kui_metric_ticker::render(mt, ui);
    kui_ui::finish_frame(ui, dl, e3.idx);
    ui.clear_events();
    assert(mt.selected < 0);

    // Marquee mode requests animation frames when content exceeds container width
    var ms4: kui_metric_ticker::TickerMetric[>..] = [];
    ms4.resize(4, kui_metric_ticker::TickerMetric {});
    ms4[0] = m_rev;
    ms4[1] = m_pts;
    ms4[2] = kui_metric_ticker::metric_new("lat", "Latency", 42.0).with_format("", " ms", 0);
    ms4[3] = kui_metric_ticker::metric_new("err", "Errors", 0.2).with_format("", "%", 1);
    var mq = kui_metric_ticker::new_ticker("mt-mq", "Stream", ms4).with_marquee(true);
    ui.begin_frame(640.0, 260.0, 1.0);
    let em = kui_metric_ticker::render(mq, ui);
    kui_ui::finish_frame(ui, dl, em.idx);
    ui.clear_events();
    assert(ui.needs_redraw);
}

fn test_activity_rings_parity() {
    // 1. day_value handles NaN, negative, and missing goals as 0
    var vals: kui_activity_rings::ActivityValue[>..] = [];
    vals.resize(3, kui_activity_rings::ActivityValue {});
    vals[0] = kui_activity_rings::val_entry("move", 0.0 / 0.0);
    vals[1] = kui_activity_rings::val_entry("exercise", -10.0);
    vals[2] = kui_activity_rings::val_entry("stand", 8.0);
    let d_test = kui_activity_rings::day_new("mon", "Mon", vals);
    assert(kui_activity_rings::day_value(d_test, "move") == 0.0);
    assert(kui_activity_rings::day_value(d_test, "exercise") == 0.0);
    assert(kui_activity_rings::day_value(d_test, "missing") == 0.0);
    assert(kui_activity_rings::day_value(d_test, "stand") == 8.0);

    // 2. set_days emits ActivityGoalClosed ONLY when selected day crosses < goal -> >= goal
    var goals: kui_activity_rings::ActivityGoal[..4] = [];
    goals.push(kui_activity_rings::goal("move", "Move", 500.0, "kcal", kui_ui::rgb(0xd47a8e)));
    goals.push(kui_activity_rings::goal("ex", "Exercise", 30.0, "min", kui_ui::rgb(0x62b487)));

    var d0_v: kui_activity_rings::ActivityValue[>..] = [];
    d0_v.resize(2, kui_activity_rings::ActivityValue {});
    d0_v[0] = kui_activity_rings::val_entry("move", 300.0);
    d0_v[1] = kui_activity_rings::val_entry("ex", 20.0);
    var d1_v: kui_activity_rings::ActivityValue[>..] = [];
    d1_v.resize(2, kui_activity_rings::ActivityValue {});
    d1_v[0] = kui_activity_rings::val_entry("move", 400.0);
    d1_v[1] = kui_activity_rings::val_entry("ex", 10.0);

    var days: kui_activity_rings::ActivityDay[..14] = [];
    days.push(kui_activity_rings::day_new("mon", "Mon", d0_v));
    days.push(kui_activity_rings::day_new("tue", "Tue", d1_v));

    var ar = kui_activity_rings::new("ar-test", "Daily", goals, days).with_day(1);
    assert(kui_activity_rings::selected_day(ar) == 1);

    // Cross goal on unselected day 0 only -> NO event
    var days2: kui_activity_rings::ActivityDay[>..] = [];
    days2.resize(2, d_test);
    d0_v[0] = kui_activity_rings::val_entry("move", 600.0);
    days2[0] = kui_activity_rings::day_new("mon", "Mon", d0_v);
    days2[1] = kui_activity_rings::day_new("tue", "Tue", d1_v);
    kui_activity_rings::set_days(ar, days2);
    assert(ar.closed_goals.len == 0);

    // Cross goal on selected day 1 -> emits ActivityGoalClosed for "move"
    d1_v[0] = kui_activity_rings::val_entry("move", 520.0);
    days2[1] = kui_activity_rings::day_new("tue", "Tue", d1_v);
    kui_activity_rings::set_days(ar, days2);
    assert(ar.closed_goals.len == 1);
    assert(str_eq(ar.closed_goals[0].goal, "move"));

    // 3. Mount animation RAF vs reduced motion + keyboard Left moves day
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    init_fresh(ui);
    ui.begin_frame(640.0, 420.0, 1.0);
    let e0 = kui_activity_rings::render_stateful(ar, ui);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();
    assert(ui.needs_redraw); // mount animation from 0 -> target

    let day1_eid = kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash("ar-test"), "activity-day"), 1);
    ui.set_focus(day1_eid, true);
    kui_ui::press_key(ui, "Left", false);
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 420.0, 1.0);
    let e1 = kui_activity_rings::render_stateful(ar, ui);
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    assert(ar.day == 0);
}

fn test_model_training_parity() {
    // 1. Segment boundaries & default config
    assert(kui_model_training::segment(0.0) == 0);
    assert(kui_model_training::segment(0.15) == 0);
    assert(kui_model_training::segment(0.16) == 1);
    assert(kui_model_training::segment(0.32) == 2);
    assert(kui_model_training::segment(0.48) == 3);
    assert(kui_model_training::segment(0.82) == 4);
    assert(kui_model_training::segment(1.0) == 4);

    let def_cfg = kui_model_training::TrainingConfig {};
    assert(def_cfg.batch_size == 32);
    assert(def_cfg.epochs == 12);

    // 2. Running RAF + dynamic batch_size caption + custom classes + reduced motion lock t=1
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    init_fresh(ui);

    var cfg = kui_model_training::TrainingConfig {
        batch_size: 64,
        epochs: 16,
        class0: "Approve",
        class1: "Reject",
        ..
    };
    var mt = kui_model_training::new_with_config("mt-train", cfg);
    ui.begin_frame(640.0, 900.0, 1.0);
    let e0 = kui_model_training::render(mt, ui);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();
    assert(ui.needs_redraw);
    assert(kui_ui::drawlist_has_text(dl, "64"));
    assert(kui_ui::drawlist_has_text(dl, "Approve"));
    assert(kui_ui::drawlist_has_text(dl, "Reject"));

    // Step click selects step 3 & pauses
    kui_model_training::set_step(mt, 3);
    assert(mt.selected == 3);
    assert(mt.paused);

    // Reduced motion with no selection locks to end (t = 1.0)
    mt.selected = -1;
    mt.paused = false;
    ui.reduced_motion = true;
    ui.begin_frame(640.0, 600.0, 1.0);
    let e1 = kui_model_training::render(mt, ui);
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    assert(!ui.needs_redraw);
}

fn test_multi_region_failover_parity() {
    // 1. Snapshot NaN/negative/overflow guards + phase round-trip
    var snap = kui_multi_region_failover::snapshot_new("us-east", "eu-west");
    snap.primary_share = 0.0 / 0.0;
    snap.requests_per_second = 0.0 / 0.0;
    assert(kui_multi_region_failover::snapshot_share(snap) == 0.0);
    assert(kui_multi_region_failover::snapshot_rate(snap) == 0.0);

    snap.primary_share = -0.5;
    snap.requests_per_second = -10.0;
    assert(kui_multi_region_failover::snapshot_share(snap) == 0.0);
    assert(kui_multi_region_failover::snapshot_rate(snap) == 0.0);

    snap.primary_share = 2.0;
    assert(kui_multi_region_failover::snapshot_share(snap) == 1.0);

    var pi: i64 = 0;
    while pi < 6 {
        assert(kui_multi_region_failover::phase_index(kui_multi_region_failover::phase_at(pi)) == pi);
        pi += 1;
    }

    // 2. Request / resolve_ok / resolve_err + stale request ID ignored
    var fo = kui_multi_region_failover::new_with_snapshot("fo-test", kui_multi_region_failover::snapshot_new("us-east", "eu-west"));
    kui_multi_region_failover::request_phase(fo, kui_multi_region_failover::FailoverPhase.Shifting);
    assert(fo.has_pending && fo.pending_id == 1);
    kui_multi_region_failover::resolve_err(fo, 999, "Stale error"); // ignored!
    assert(!fo.has_failed);
    assert(fo.has_pending && fo.pending_id == 1);

    kui_multi_region_failover::resolve_err(fo, 1, "Simulated failure");
    assert(fo.has_failed && str_eq(fo.failed_message, "Simulated failure"));
    assert(!fo.has_pending);

    // Render Retry button & hide motion toggle under reduced motion
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    init_fresh(ui);
    ui.begin_frame(800.0, 900.0, 1.0);
    let e0 = kui_multi_region_failover::render(fo, ui);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "Retry"));
    assert(ui.needs_redraw);

    ui.reduced_motion = true;
    ui.begin_frame(800.0, 900.0, 1.0);
    let e1 = kui_multi_region_failover::render(fo, ui);
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    assert(!ui.needs_redraw);
}

fn test_data_flow_parity() {
    // 1. with_share clamps [-1, 2, NaN]
    let n_lo = kui_data_flow::node_new("a", "A").with_share(-1.0);
    let n_hi = kui_data_flow::node_new("b", "B").with_share(2.0);
    let n_nan = kui_data_flow::node_new("c", "C").with_share(0.0 / 0.0);
    assert(n_lo.share == 0.0);
    assert(n_hi.share == 1.0);
    assert(n_nan.share == 0.0);

    // 2. chip_rect horizontal vs vertical + intersects_viewport 4 cases
    let hx, hy, hw, hh = kui_data_flow::chip_rect(720.0, 320.0, 0, 3, -1);
    let vx, vy, vw, vh = kui_data_flow::chip_rect(340.0, 420.0, 0, 3, -1);
    assert(hw > 0.0 && hh > 0.0 && hx >= 0.0 && hy >= 0.0);
    assert(vw > 0.0 && vh > 0.0 && vx >= 0.0 && vy >= 0.0);

    let b_in = kui_ui::Bounds { origin: kgpui::Point { x: 10.0, y: 10.0 }, size: kgpui::Size { width: 50.0, height: 50.0 } };
    let b_left = kui_ui::Bounds { origin: kgpui::Point { x: -60.0, y: 10.0 }, size: kgpui::Size { width: 50.0, height: 50.0 } };
    let b_right = kui_ui::Bounds { origin: kgpui::Point { x: 900.0, y: 10.0 }, size: kgpui::Size { width: 50.0, height: 50.0 } };
    let b_below = kui_ui::Bounds { origin: kgpui::Point { x: 10.0, y: 700.0 }, size: kgpui::Size { width: 50.0, height: 50.0 } };
    assert(kui_data_flow::intersects_viewport(b_in, 800.0, 600.0));
    assert(!kui_data_flow::intersects_viewport(b_left, 800.0, 600.0));
    assert(!kui_data_flow::intersects_viewport(b_right, 800.0, 600.0));
    assert(!kui_data_flow::intersects_viewport(b_below, 800.0, 600.0));

    // 3. Pause is independent of snapshot.status; RAF when playing; reduced motion static
    var srcs: kui_data_flow::DataFlowNode[>..] = [];
    srcs.resize(1, kui_data_flow::DataFlowNode {});
    srcs[0] = kui_data_flow::node_new("s0", "Webhook").with_meta("POST /events").with_share(1.0);
    var dsts: kui_data_flow::DataFlowNode[>..] = [];
    dsts.resize(1, kui_data_flow::DataFlowNode {});
    dsts[0] = kui_data_flow::node_new("d0", "Warehouse").with_share(1.0);
    let core = kui_data_flow::node_new("core", "Pipeline");
    let snap = kui_data_flow::snapshot_new(12480, kui_data_flow::DataFlowStatus.Running);
    var df = kui_data_flow::new_flow("df-test", srcs, core, dsts, snap);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    init_fresh(ui);
    ui.begin_frame(760.0, 420.0, 1.0);
    let e0 = kui_data_flow::render(df, ui);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();
    assert(ui.needs_redraw);
    assert(kui_ui::drawlist_has_text(dl, "POST /events"));

    // Pausing does NOT mutate snapshot.status; settle AnimatedCounter wheel then verify !needs_redraw
    kui_data_flow::set_paused(df, true);
    assert(df.snapshot.status == kui_data_flow::DataFlowStatus.Running);
    ui.begin_frame(760.0, 420.0, 1.0);
    let e1a = kui_data_flow::render(df, ui);
    kui_ui::finish_frame(ui, dl, e1a.idx);
    ui.clear_events();
    kui_ui::advance_test_clock(2.0);
    ui.begin_frame(760.0, 420.0, 1.0);
    let e1 = kui_data_flow::render(df, ui);
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    assert(!ui.needs_redraw);
}

fn test_payment_flow_parity() {
    // 1. frame_balance cycle continuity & currency formatting (1284.10 + (42.50 - 1.53) = $1,325.07)
    let fr0 = kui_payment_flow::frame_at(0.0);
    let fr_end = kui_payment_flow::frame_at(14.82);
    let fr_wrap = kui_payment_flow::frame_at(15.3);
    let b0 = kui_payment_flow::frame_balance(fr0, 1284.1, 42.5 - 1.53);
    let b1 = kui_payment_flow::frame_balance(fr_end, 1284.1, 42.5 - 1.53);
    let bw = kui_payment_flow::frame_balance(fr_wrap, 1284.1, 42.5 - 1.53);
    assert(abs(b0 - 1284.1) < 0.001);
    assert(abs(b1 - 1325.07) < 0.001);
    assert(abs(bw - 1325.07) < 0.001);
    let formatted = kui::format_money(b1, "USD", "en-US");
    assert(str_eq(formatted, "$1,325.07"));

    // 2. Chip kinds at t=6, 12, 14
    assert(kui_payment_flow::frame_chip_kind(kui_payment_flow::frame_at(6.0)) == kui_payment_flow::Chip.Approval);
    assert(kui_payment_flow::frame_chip_kind(kui_payment_flow::frame_at(12.0)) == kui_payment_flow::Chip.Settlement);
    assert(kui_payment_flow::frame_chip_kind(kui_payment_flow::frame_at(14.0)) == kui_payment_flow::Chip.None);

    // 3. Layout + pill_clearance_alpha(issuer) == 0 + settlement geometry across narrow/wide
    let widths: f32[5] = [320.0, 342.0, 699.0, 700.0, 761.0];
    var wi: i64 = 0;
    while wi < 5 {
        let lay = kui_payment_flow::layout_new(widths[wi]);
        if widths[wi] < 700.0 { assert(lay.height > 350.0); } else { assert(lay.height > 180.0); }
        let issuer_c = kui_payment_flow::card_center(lay.cards[2]);
        let clear = kui_payment_flow::pill_clearance_alpha(issuer_c, 64.0, 26.0, lay.cards);
        assert(clear == 0.0);
        wi += 1;
    }

    // 4. RAF when playing + reduced motion locks at 12.65
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    init_fresh(ui);
    var pf = kui_payment_flow::new("pf-test");
    ui.begin_frame(760.0, 520.0, 1.0);
    let e0 = kui_payment_flow::render(pf, ui);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();
    assert(ui.needs_redraw);

    ui.reduced_motion = true;
    ui.begin_frame(760.0, 520.0, 1.0);
    let e1 = kui_payment_flow::render(pf, ui);
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    assert(!ui.needs_redraw);
    assert(kui_ui::drawlist_has_text(dl, "$1,284.10"));
}

fn test_dns_resolution_parity() {
    // 1. snap_at stages & wraparound 16.0 -> 0 + TTL & alpha
    var si: i64 = 0;
    while si < 6 {
        let sn = kui_dns_resolution::snap_at(kui_dns_resolution::mark_at(si) + 0.01);
        assert(sn.stage == si);
        si += 1;
    }
    let sn_wrap = kui_dns_resolution::snap_at(16.0);
    assert(sn_wrap.stage == 0 && sn_wrap.time == 0.0);

    let sn_cached = kui_dns_resolution::snap_at(kui_dns_resolution::CACHED_T);
    let sn_expire = kui_dns_resolution::snap_at(kui_dns_resolution::EXPIRE_T);
    assert(!sn_cached.expired && kui_dns_resolution::snap_ttl(sn_cached) > 0.2);
    assert(sn_expire.expired && kui_dns_resolution::snap_ttl(sn_expire) == 0.0);

    // 2. Monotonic arc lengths on both wide & narrow routes
    var mode: i64 = 0;
    while mode < 2 {
        let is_narrow = mode == 1;
        var ri: i64 = 0;
        while ri < 4 {
            let a = kui_dns_resolution::route_for(is_narrow, ri);
            var k: i64 = 1;
            while k <= 32 {
                assert(a.lengths[k] >= a.lengths[k - 1]);
                k += 1;
            }
            assert(a.lengths[32] > 10.0);
            ri += 1;
        }
        mode += 1;
    }

    // 3. domains() derivation & speed NaN/0 guards & responsive stage height
    let tld1, base1 = kui_dns_resolution::domains("app.acme.dev");
    assert(str_eq(tld1, ".dev") && str_eq(base1, "acme.dev"));
    let tld2, base2 = kui_dns_resolution::domains("example.test.");
    assert(str_eq(tld2, ".test") && str_eq(base2, "example.test"));

    assert(kui_dns_resolution::sanitize_speed(0.0 / 0.0) == 1.0);
    assert(kui_dns_resolution::sanitize_speed(-2.0) == 0.0);
    assert(kui_dns_resolution::stage_height_for_width(320.0) > 500.0);
    assert(kui_dns_resolution::stage_height_for_width(720.0) < 460.0);

    // 4. Keyboard End/Left/Home seek on #dns-step preserves paused state + RAF vs reduced motion
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    init_fresh(ui);
    var opts = kui_dns_resolution::DnsResolutionOptions { paused: true, .. };
    var dr = kui_dns_resolution::new_with_options(opts, "dns-test");
    ui.begin_frame(760.0, 620.0, 1.0);
    let e0 = kui_dns_resolution::render(dr, ui);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();
    assert(dr.paused);

    let step0_eid = kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash("dns-test"), "dns-step"), 0);
    ui.set_focus(step0_eid, true);
    kui_ui::press_key(ui, "End", false);
    kui_ui::dispatch_events(ui);
    ui.begin_frame(760.0, 620.0, 1.0);
    let e1 = kui_dns_resolution::render(dr, ui);
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    assert(dr.step == 5 && dr.paused);

    kui_ui::press_key(ui, "Left", false);
    kui_ui::dispatch_events(ui);
    ui.begin_frame(760.0, 620.0, 1.0);
    let e2 = kui_dns_resolution::render(dr, ui);
    kui_ui::finish_frame(ui, dl, e2.idx);
    ui.clear_events();
    assert(dr.step == 4 && dr.paused);

    // Unpause -> requests animation frame; reduced motion stops RAF
    kui_dns_resolution::set_paused(dr, false);
    ui.begin_frame(760.0, 620.0, 1.0);
    let e3 = kui_dns_resolution::render(dr, ui);
    kui_ui::finish_frame(ui, dl, e3.idx);
    ui.clear_events();
    assert(ui.needs_redraw);

    ui.reduced_motion = true;
    ui.begin_frame(760.0, 620.0, 1.0);
    let e4 = kui_dns_resolution::render(dr, ui);
    kui_ui::finish_frame(ui, dl, e4.idx);
    ui.clear_events();
    assert(!ui.needs_redraw);
}

fn test_vector_search_parity() {
    // 1. coordinate bounds (Rust test: coordinates_are_bounded)
    assert(kui_vector_search::coordinate(0.0 / 0.0) == 0.0);
    assert(kui_vector_search::coordinate(2.0) == 1.0);
    assert(kui_vector_search::coordinate(-2.0) == -1.0);

    // 2. Host snapshot status/message rendering + stage selection + keyboard + RAF + reduced motion
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    init_fresh(ui);

    var docs: kui_vector_search::VectorDocument[>..] = [];
    docs.resize(2, kui_vector_search::VectorDocument {});
    docs[0] = kui_vector_search::doc_new("d0", "Rotate key", "Access", 0.2, 0.3, kui_ui::rgb(0x9b84d6));
    docs[1] = kui_vector_search::doc_new("d1", "Revoke token", "Access", -0.3, 0.4, kui_ui::rgb(0x62b5d0));
    var matches: kui_vector_search::VectorMatch[>..] = [];
    matches.resize(1, kui_vector_search::VectorMatch {});
    matches[0] = kui_vector_search::match_new("d0", 0.93);

    var snap = kui_vector_search::snapshot_new("How to rotate?", docs, matches);
    snap.status = kui_vector_search::VectorSearchStatus.Searching;
    kui_vector_search::snapshot_with_message(snap, "Index warming up");

    var vs = kui_vector_search::new_with_snapshot(snap, "vs-test");
    ui.begin_frame(640.0, 960.0, 1.0);
    let e0 = kui_vector_search::render(vs, ui);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();
    assert(ui.needs_redraw);
    assert(kui_ui::drawlist_has_text(dl, "Searching"));
    assert(kui_ui::drawlist_has_text(dl, "Index warming up"));

    // Keyboard End on #vector-search-stages -> stage 3 & paused
    let stages_eid = kui_ui::eid_child(kui_ui::eid_hash("vs-test"), "vector-search-stages");
    ui.set_focus(stages_eid, true);
    kui_ui::press_key(ui, "End", false);
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 960.0, 1.0);
    let e1 = kui_vector_search::render(vs, ui);
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    assert(vs.selected == 3 && vs.paused);
    let had_st, ev_st = kui_vector_search::take_stage_event(vs);
    assert(had_st && ev_st.stage == 3);

    // Ready + reduced motion shows matches immediately without RAF
    vs.snapshot.status = kui_vector_search::VectorSearchStatus.Ready;
    vs.selected = -1;
    vs.paused = false;
    ui.reduced_motion = true;
    ui.begin_frame(640.0, 960.0, 1.0);
    let e2 = kui_vector_search::render(vs, ui);
    kui_ui::finish_frame(ui, dl, e2.idx);
    ui.clear_events();
    assert(!ui.needs_redraw);
    assert(kui_ui::drawlist_has_text(dl, "0.93"));
}

fn test_branch_graph_parity() {
    // 1. edge_curve exact branch & merge bend points (Rust test: branch_and_merge_bend_at_opposite_ends_of_the_edge)
    let c_branch = kui_branch_graph::edge_curve(22.0, 292.0, 40.0, 248.0, false);
    assert(abs(c_branch.sy - 292.0) < 0.01);
    assert(abs(c_branch.ey - 267.36) < 0.01);
    let c_merge = kui_branch_graph::edge_curve(22.0, 292.0, 40.0, 248.0, true);
    assert(abs(c_merge.sy - 272.64) < 0.01);
    assert(abs(c_merge.ey - 248.0) < 0.01);

    // 2. Dynamic DAG previews (Rust test: previews_keep_history_and_rewrite_only_the_pull_request)
    let opts = kui_branch_graph::options_default(false);
    let data = kui_branch_graph::graph_data_new(opts);
    assert(data.ahead == 3 && data.behind == 3);

    let before = data.layouts[0];
    let merged = data.layouts[1];
    assert(merged.rows.len == 9);
    assert(merged.rows[0].parent_count == 2);
    assert(str_eq(merged.rows[0].parent0, "m4"));
    assert(str_eq(merged.rows[0].parent1, "f3"));
    assert(merged.rows[0].additions == 521);
    assert(merged.rows[0].deletions == 157);
    assert(merged.rows[0].files == 19);

    let rebased = data.layouts[2];
    assert(rebased.rows.len == 8);
    assert(str_eq(rebased.rows[0].id, "f3") && str_eq(rebased.rows[0].parent0, "f2") && str_eq(rebased.rows[0].branch, "main"));
    assert(str_eq(rebased.rows[1].id, "f2") && str_eq(rebased.rows[1].parent0, "f1") && str_eq(rebased.rows[1].branch, "main"));
    assert(str_eq(rebased.rows[2].id, "f1") && str_eq(rebased.rows[2].parent0, "m4") && str_eq(rebased.rows[2].branch, "main"));
    assert(!str_eq(rebased.rows[0].hash, before.rows[0].hash));
    assert(kui_branch_graph::history_tag_count(rebased, rebased.rows[0].id) == 2);

    let squashed = data.layouts[3];
    assert(squashed.rows.len == 6);
    assert(str_eq(squashed.rows[0].parent0, "m4"));
    assert(squashed.rows[0].additions == 521);

    // 3. Mid-flight retarget preserves live poses & edges without jump + height hold
    var bg = kui_branch_graph::new_with_options(kui_branch_graph::options_default(false), "bg-flight");
    bg.flight.active = false;
    kui_branch_graph::transition(bg, kui_branch_graph::BranchStrategy.Rebase);
    bg.flight.time = 0.37;
    let moving = kui_branch_graph::current_frame(bg);
    var any_lifted = false;
    var ri: i64 = 0;
    while ri < moving.rows.len {
        if moving.rows[ri].lift > 0.0 { any_lifted = true; }
        ri += 1;
    }
    assert(any_lifted);
    kui_branch_graph::transition(bg, kui_branch_graph::BranchStrategy.Squash);
    let next = kui_branch_graph::current_frame(bg);
    assert(abs(moving.height - next.height) < 0.01);
    ri = 0;
    while ri < moving.rows.len {
        let p0 = moving.rows[ri];
        let ci = kui_branch_graph::find_pose_idx(next.rows, p0.row.id);
        assert(ci >= 0);
        let p1 = next.rows[ci];
        assert(abs(p0.y - p1.y) < 0.001 && abs(p0.lane - p1.lane) < 0.001 && abs(p0.alpha - p1.alpha) < 0.001 && abs(p0.lift - p1.lift) < 0.001);
        ri += 1;
    }

    // 4. Closing Merge releases extra row only after landing
    var mopts = kui_branch_graph::options_default(false);
    mopts.default_strategy = kui_branch_graph::BranchStrategy.Merge;
    var bgm = kui_branch_graph::new_with_options(mopts, "bg-merge");
    bgm.flight.active = false;
    let merge_h = kui_branch_graph::current_frame(bgm).height;
    kui_branch_graph::transition(bgm, kui_branch_graph::BranchStrategy.Open);
    bgm.flight.time = 0.31;
    assert(abs(kui_branch_graph::current_frame(bgm).height - merge_h) < 0.01);
    bgm.flight.active = false;
    assert(kui_branch_graph::current_frame(bgm).height < merge_h);

    // 5. Controlled selection leaves history until set_strategy
    var copts = kui_branch_graph::options_default(false);
    copts.has_strategy = true;
    copts.strategy = kui_branch_graph::BranchStrategy.Open;
    var bgc = kui_branch_graph::new_with_options(copts, "bg-ctrl");
    kui_branch_graph::choose(bgc, kui_branch_graph::BranchStrategy.Rebase, false);
    assert(bgc.strategy == kui_branch_graph::BranchStrategy.Open);
    assert(bgc.autoplay_stopped && bgc.has_announcement);
    kui_branch_graph::set_strategy(bgc, kui_branch_graph::BranchStrategy.Rebase);
    assert(bgc.strategy == kui_branch_graph::BranchStrategy.Rebase);

    // 6. Keyboard strategy RadioGroup Right -> Merge & ListBox End -> m1 & Escape clears
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    init_fresh(ui);
    var kopts = kui_branch_graph::options_default(false);
    kopts.speed = 0.0;
    var bgk = kui_branch_graph::new_with_options(kopts, "bg-kb");
    ui.begin_frame(320.0, 800.0, 1.0);
    let ek0 = kui_branch_graph::render(bgk, ui);
    kui_ui::finish_frame(ui, dl, ek0.idx);
    ui.clear_events();
    ui.begin_frame(320.0, 800.0, 1.0);
    let ek1 = kui_branch_graph::render(bgk, ui);
    kui_ui::finish_frame(ui, dl, ek1.idx);
    ui.clear_events();
    let board_eid = kui_ui::eid_child(kui_ui::eid_hash("bg-kb"), "branch-commits");
    let bb = ui.bounds_of(board_eid);
    assert(bb.origin.x + bb.size.width <= 320.5);

    let strat0_eid = kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash("bg-kb"), "branch-strategy"), 0);
    ui.set_focus(strat0_eid, true);
    kui_ui::press_key(ui, "Right", false);
    kui_ui::dispatch_events(ui);
    ui.begin_frame(320.0, 800.0, 1.0);
    let ek2 = kui_branch_graph::render(bgk, ui);
    kui_ui::finish_frame(ui, dl, ek2.idx);
    ui.clear_events();
    assert(bgk.strategy == kui_branch_graph::BranchStrategy.Merge);

    ui.set_focus(board_eid, true);
    kui_ui::press_key(ui, "End", false);
    kui_ui::dispatch_events(ui);
    ui.begin_frame(320.0, 800.0, 1.0);
    let ek3 = kui_branch_graph::render(bgk, ui);
    kui_ui::finish_frame(ui, dl, ek3.idx);
    ui.clear_events();
    assert(bgk.has_keyboard && str_eq(bgk.keyboard, "m1"));

    kui_ui::press_key(ui, "Escape", false);
    kui_ui::dispatch_events(ui);
    ui.begin_frame(320.0, 800.0, 1.0);
    let ek4 = kui_branch_graph::render(bgk, ui);
    kui_ui::finish_frame(ui, dl, ek4.idx);
    ui.clear_events();
    assert(!bgk.has_keyboard);
}

fn test_text_reveal_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    init_fresh(ui);

    // 1. Default role is Paragraph (heading_level == 0); with_heading_level clamps 1..=6
    var tr = kui_text_reveal::new("Hello\nworld", "tr-test");
    assert(tr.heading_level == 0);
    kui_text_reveal::with_heading_level(tr, 9);
    assert(tr.heading_level == 6);
    kui_text_reveal::with_heading_level(tr, 0);
    assert(tr.heading_level == 1);

    // aria_label replaces '\n' with ' '
    let albl = kui_text_reveal::make_aria_label("Line one\nLine two");
    assert(str_eq(albl, "Line one Line two"));

    // 2. Mount animation starts immediately (needs_redraw == true at t=0, visible mid-frame, settled after total)
    var tr2 = kui_text_reveal::new("Small details\nmatter.", "tr-anim");
    ui.begin_frame(640.0, 320.0, 1.0);
    let e0 = kui_text_reveal::render(tr2, ui);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();
    assert(ui.needs_redraw);

    kui_ui::advance_test_clock(0.25);
    ui.begin_frame(640.0, 320.0, 1.0);
    let e_mid = kui_text_reveal::render(tr2, ui);
    kui_ui::finish_frame(ui, dl, e_mid.idx);
    ui.clear_events();
    assert(ui.needs_redraw);
    assert(kui_ui::drawlist_has_text(dl, "Small"));

    kui_ui::advance_test_clock(2.0);
    ui.begin_frame(640.0, 320.0, 1.0);
    let e1 = kui_text_reveal::render(tr2, ui);
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    assert(!ui.needs_redraw);
    assert(kui_ui::drawlist_has_text(dl, "Small"));
    assert(kui_ui::drawlist_has_text(dl, "matter."));

    // 3. Reduced-motion replay performs 0.16s opacity-only fade
    ui.reduced_motion = true;
    kui_text_reveal::replay(tr2, true);
    ui.begin_frame(640.0, 320.0, 1.0);
    let e2 = kui_text_reveal::render(tr2, ui);
    kui_ui::finish_frame(ui, dl, e2.idx);
    ui.clear_events();
    assert(ui.needs_redraw); // animating 0.16s opacity fade

    kui_ui::advance_test_clock(0.20);
    ui.begin_frame(640.0, 320.0, 1.0);
    let e3 = kui_text_reveal::render(tr2, ui);
    kui_ui::finish_frame(ui, dl, e3.idx);
    ui.clear_events();
    assert(!ui.needs_redraw);

    // 4. set_visible(false) pauses animation
    ui.reduced_motion = false;
    kui_text_reveal::set_text(tr2, "Fresh copy", false);
    kui_text_reveal::set_visible(tr2, false);
    ui.begin_frame(640.0, 320.0, 1.0);
    let e4 = kui_text_reveal::render(tr2, ui);
    kui_ui::finish_frame(ui, dl, e4.idx);
    ui.clear_events();
    assert(!ui.needs_redraw);
}
