// Comprehensive parity tests for KUI `cost-waterfall` (CostWaterfall):
//   1. Direct ports of Rust unit tests:
//      - `sub_agent_sums_children_and_credits_step_waterfall_back`
//      - `failed_child_propagates_failed_run_status`
//   2. Formatters (`format_usd` including `$0.9999 -> $1.00` & non-finite `"–"`,
//      `format_tokens` including `M`, `format_duration_ms` including `Xm XXs`) & axis ceilings
//   3. Multi-level arbitrary nesting, parent own cost/tokens + duration fallback,
//      independent per-parent ID-keyed collapsing, separate chevron vs row clicks, & jump-to-top
//   4. Negative credit diagonal stripe hatch, `Failed` row UI + error callout drawer,
//      omission of empty Input/Output cards, `status_override`, & provider/tool icon inference
//   5. Desktop (`1280x760`), mid (`640x760`, `hide_in_out`), and mobile (`390x760`, `is_stack`)
//      responsive layouts, `COST -> TOKENS` column swap rule, embeddable card, & zero overflow
//   6. Full keyboard tree navigation (`Up`, `Down`, `Left`, `Right`, `Home`, `End`, `Return`, `Space`, `Escape`)
//      and ARIA semantics (`Group`, `Status`, `ListBoxOption`, `aria_expanded`, roving `tab_index`, focus rings)
//   7. Animations (running sheen + right-tip glow gradient, hover spotlight dimming + bar lift,
//      per-row springs, `pro_pill_indicator`, `pro_fold`, `pro_rolling_value`, `pro_check_draw`, `pro_swap_label`)
//      and `reduced_motion` (`ui.reduced_motion` & `kui::disabled_motion()`)
//   8. Loading skeletons, empty state (`ProIcon.Coins`, `"Waiting for the first step…"`), Dark theme,
//      EN/ZH localization (`ui.chinese` & `UiLanguage.Chinese`), `max_height` scroll, and `demo(ui)` slot isolation.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.cost_waterfall;

fn wf_frame(
    wf: kui_cost_waterfall::CostWaterfall&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = wf.render(ui);
    let root = kui_ui::div(ui).size_full().child(el);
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
    let el = kui_cost_waterfall::demo(ui);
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

fn press_key(ui: kui_ui::Ui&, key_name: const u8[:]) {
    ui.push_event_key(
        kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyDown, .. },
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

fn assert_no_horizontal_overflow(ui: const kui_ui::Ui&, viewport_w: f32) {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let nd .= ui.nodes[idx];
        if nd.layout_bounds.size.width > 0.0 && nd.layout_bounds.size.height > 0.0 {
            let right_edge = nd.layout_bounds.origin.x + nd.layout_bounds.size.width;
            assert(nd.layout_bounds.origin.x >= -8.0);
            assert(right_edge <= viewport_w + 2.5);
        }
        idx += 1;
    }
}

fn has_gradient_quad(dl: const kui_ui::DrawList&) -> bool {
    var idx: i64 = 0;
    while idx < dl.quads.len {
        if dl.quads[idx].has_gradient { return true; }
        idx += 1;
    }
    false
}

// 1. Direct port of Rust `sub_agent_sums_children_and_credits_step_waterfall_back`
fn test_rust_unit_sub_agent_sums_children_and_credits_step_waterfall_back() {
    var kids: kui_cost_waterfall::CostStep[..2] = [];
    kids.push(
        kui_cost_waterfall::step_new("c1", "Search", kui_cost_waterfall::CostStepKind.Tool)
            .with_tokens(400, 600)
            .with_cost(0.015)
            .with_duration_ms(700),
    );
    kids.push(
        kui_cost_waterfall::step_new("c2", "Cache credit", kui_cost_waterfall::CostStepKind.Tool)
            .with_tokens(0, 0)
            .with_cost(-0.005)
            .with_duration_ms(300),
    );

    var steps: kui_cost_waterfall::CostStep[..2] = [];
    steps.push(
        kui_cost_waterfall::step_new("plan", "Plan", kui_cost_waterfall::CostStepKind.Llm)
            .with_tokens(2000, 500)
            .with_cost(0.030)
            .with_duration_ms(1200),
    );
    steps.push(
        kui_cost_waterfall::step_new("sub", "Worker", kui_cost_waterfall::CostStepKind.Agent)
            .with_children(kids),
    );

    let summary = kui_cost_waterfall::compute_waterfall(steps);
    assert(abs(summary.total_cost - 0.040) < 0.000001);
    assert(summary.total_in == 2400);
    assert(summary.total_out == 1100);
    assert(summary.has_top_cost && summary.top_cost_id == "plan");
    // Sub-agent aggregates its two children (`0.015 - 0.005 = 0.010`) and falls back to `sum_dur` (`700 + 300 = 1000`).
    assert(abs(summary.rows[1].cost - 0.010) < 0.000001);
    assert(summary.rows[1].duration_ms == 1000);
    assert(summary.rows[1].child_count == 2);
    // Negative credit `c2` steps `cost_start` back from `0.045` to `0.040` and marks `is_credit = true`.
    assert(summary.rows[3].is_credit);
    assert(abs(summary.rows[3].cost_start - 0.040) < 0.000001);
    assert(abs(summary.rows[3].cost_delta - 0.005) < 0.000001);

    let folded_ids: (const u8[:])[1] = ["sub"];
    let collapsed_summary = kui_cost_waterfall::compute_waterfall_ids(steps, folded_ids);
    assert(collapsed_summary.rows[1].folded);
    assert(!collapsed_summary.rows[2].visible);
    assert(!collapsed_summary.rows[3].visible);
    assert(kui_cost_waterfall::format_usd(0.044) == "$0.044");
    assert(kui_cost_waterfall::format_tokens(28400) == "28.4k");

    // Verify parent sub-agent's own cost & tokens are included alongside children!
    var own_kids: kui_cost_waterfall::CostStep[..1] = [];
    own_kids.push(
        kui_cost_waterfall::step_new("k1", "Child tool", kui_cost_waterfall::CostStepKind.Tool)
            .with_tokens(200, 100)
            .with_cost(0.010)
            .with_duration_ms(400),
    );
    var own_steps: kui_cost_waterfall::CostStep[..1] = [];
    own_steps.push(
        kui_cost_waterfall::step_new("parent-own", "Orchestrator", kui_cost_waterfall::CostStepKind.Agent)
            .with_tokens(1000, 500)
            .with_cost(0.025)
            .with_children(own_kids),
    );
    let own_sum = kui_cost_waterfall::compute_waterfall(own_steps);
    assert(abs(own_sum.total_cost - 0.035) < 0.000001);
    assert(own_sum.total_in == 1200);
    assert(own_sum.total_out == 600);
    assert(abs(own_sum.rows[0].cost - 0.035) < 0.000001);
    assert(own_sum.rows[0].duration_ms == 400);
    assert(abs(own_sum.rows[1].cost_start - 0.025) < 0.000001);
}

// 2. Direct port of Rust `failed_child_propagates_failed_run_status` (+ deep collapsed grandchild)
fn test_rust_unit_failed_child_propagates_failed_run_status() {
    var steps: kui_cost_waterfall::CostStep[..1] = [];
    steps.push(
        kui_cost_waterfall::step_new("a", "Step A", kui_cost_waterfall::CostStepKind.Tool)
            .with_error("HTTP 429 rate limited"),
    );
    let summary = kui_cost_waterfall::compute_waterfall(steps);
    assert(summary.run_status == kui_cost_waterfall::CostStepStatus.Failed);
    assert(summary.rows[0].status == kui_cost_waterfall::CostStepStatus.Failed);
    assert(summary.rows[0].has_error && summary.rows[0].error == "HTTP 429 rate limited");

    // Deeply nested failed grandchild under a folded parent still marks run Failed!
    var deep_kids: kui_cost_waterfall::CostStep[..1] = [];
    deep_kids.push(
        kui_cost_waterfall::step_new("grandchild", "Retry API", kui_cost_waterfall::CostStepKind.Tool)
            .with_error("Upstream 503"),
    );
    var mid_kids: kui_cost_waterfall::CostStep[..1] = [];
    mid_kids.push(
        kui_cost_waterfall::step_new("mid", "Sub-worker", kui_cost_waterfall::CostStepKind.Agent)
            .with_children(deep_kids),
    );
    var deep_steps: kui_cost_waterfall::CostStep[..1] = [];
    deep_steps.push(
        kui_cost_waterfall::step_new("root", "Root agent", kui_cost_waterfall::CostStepKind.Agent)
            .with_children(mid_kids),
    );
    let folded: (const u8[:])[1] = ["root"];
    let deep_sum = kui_cost_waterfall::compute_waterfall_ids(deep_steps, folded);
    assert(deep_sum.run_status == kui_cost_waterfall::CostStepStatus.Failed);
    assert(deep_sum.rows.len == 3);
    assert(deep_sum.rows[0].level == 0 && deep_sum.rows[1].level == 1 && deep_sum.rows[2].level == 2);
}

// 3. Exact formatters (`M`, `Xm XXs`, `$0.9999 -> $1.00`, finite guard) & nice ceilings
fn test_formatters_and_ceilings() {
    // format_tokens (including >= 1_000_000 -> M)
    assert(kui_cost_waterfall::format_tokens(0) == "0");
    assert(kui_cost_waterfall::format_tokens(-10) == "0");
    assert(kui_cost_waterfall::format_tokens(420) == "420");
    assert(kui_cost_waterfall::format_tokens(999) == "999");
    assert(kui_cost_waterfall::format_tokens(1000) == "1k");
    assert(kui_cost_waterfall::format_tokens(28400) == "28.4k");
    assert(kui_cost_waterfall::format_tokens(99960) == "100k");
    assert(kui_cost_waterfall::format_tokens(250000) == "250k");
    assert(kui_cost_waterfall::format_tokens(1000000) == "1.00M");
    assert(kui_cost_waterfall::format_tokens(1250000) == "1.25M");
    assert(kui_cost_waterfall::format_tokens(2345678) == "2.35M");

    // format_duration_ms (including >= 60_000 -> Xm XXs)
    assert(kui_cost_waterfall::format_duration_ms(0) == "–");
    assert(kui_cost_waterfall::format_duration_ms(-5) == "–");
    assert(kui_cost_waterfall::format_duration_ms(450) == "450ms");
    assert(kui_cost_waterfall::format_duration_ms(1280) == "1.3s");
    assert(kui_cost_waterfall::format_duration_ms(59949) == "59.9s");
    assert(kui_cost_waterfall::format_duration_ms(60000) == "1m 00s");
    assert(kui_cost_waterfall::format_duration_ms(65000) == "1m 05s");
    assert(kui_cost_waterfall::format_duration_ms(135400) == "2m 15s");

    // format_usd (finite guard & exact rounding: 0.9999 -> $1.00, NEVER $0.0!)
    assert(kui_cost_waterfall::format_usd(0.0) == "$0");
    assert(kui_cost_waterfall::format_usd(-0.0) == "$0");
    assert(kui_cost_waterfall::format_usd(0.0042) == "$0.0042");
    assert(kui_cost_waterfall::format_usd(0.044) == "$0.044");
    assert(kui_cost_waterfall::format_usd(0.040) == "$0.04");
    assert(kui_cost_waterfall::format_usd(0.500) == "$0.5");
    assert(kui_cost_waterfall::format_usd(0.9994) == "$0.999");
    assert(kui_cost_waterfall::format_usd(0.9999) == "$1.00");
    assert(kui_cost_waterfall::format_usd(1.0) == "$1.00");
    assert(kui_cost_waterfall::format_usd(12.345) == "$12.35");
    assert(kui_cost_waterfall::format_usd(-0.005) == "-$0.0050");
    assert(kui_cost_waterfall::format_usd(-0.044) == "-$0.044");
    let zero_f: f64 = 0.0;
    let nan_v: f64 = zero_f / zero_f;
    let inf_v: f64 = 1.0 / zero_f;
    assert(kui_cost_waterfall::format_usd(nan_v) == "–");
    assert(kui_cost_waterfall::format_usd(inf_v) == "–");
    assert(kui_cost_waterfall::format_usd(-inf_v) == "–");

    // Ceilings
    assert(abs(kui_cost_waterfall::nice_cost_ceiling(0.0) - 0.08) < 0.0001);
    assert(abs(kui_cost_waterfall::nice_cost_ceiling(0.166) - 0.20) < 0.0001);
    assert(abs(kui_cost_waterfall::nice_token_ceiling(32580.0) - 40000.0) < 0.1);
}

// 4. Multi-level nesting, independent parent collapsing, chevron/row isolation, & jump-to-top
fn test_multilevel_nesting_independent_collapse_and_jump_to_top() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 10.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    let leaf_a = kui_cost_waterfall::step_new("leaf-a", "Deep synthesis", kui_cost_waterfall::CostStepKind.Llm)
        .with_model("Claude Opus 4.6")
        .with_tokens(9000, 3000)
        .with_cost(0.095)
        .with_duration_ms(3200)
        .with_io("Deep prompt", "Deep result");
    var mid_kids: kui_cost_waterfall::CostStep[..1] = [];
    mid_kids.push(leaf_a);
    let mid_a = kui_cost_waterfall::step_new("mid-a", "Sub-analyst", kui_cost_waterfall::CostStepKind.Agent)
        .with_model("Gemini 2.5 Flash")
        .with_children(mid_kids);
    var root_a_kids: kui_cost_waterfall::CostStep[..1] = [];
    root_a_kids.push(mid_a);
    let root_a = kui_cost_waterfall::step_new("root-a", "Alpha branch", kui_cost_waterfall::CostStepKind.Agent)
        .with_io("Alpha task", "Alpha output")
        .with_children(root_a_kids);

    let leaf_b = kui_cost_waterfall::step_new("leaf-b", "Beta query", kui_cost_waterfall::CostStepKind.Tool)
        .with_tokens(500, 400)
        .with_cost(0.012)
        .with_duration_ms(600);
    var root_b_kids: kui_cost_waterfall::CostStep[..1] = [];
    root_b_kids.push(leaf_b);
    let root_b = kui_cost_waterfall::step_new("root-b", "Beta branch", kui_cost_waterfall::CostStepKind.Agent)
        .with_children(root_b_kids);

    var steps: kui_cost_waterfall::CostStep[..2] = [];
    steps.push(root_a);
    steps.push(root_b);

    var wf = kui_cost_waterfall::new("multi-wf")
        .with_title("Custom pipeline")
        .with_task("Nested agents run")
        .with_steps(steps)
        .with_open_id("leaf-a");

    let base = kui_cost_waterfall::root_eid("multi-wf");
    wf_frame(wf, ui, dl, 1280.0, 760.0);

    // All 5 rows visible initially (levels 0, 1, 2, 0, 1) and `leaf-a` drawer open!
    assert(find_node_by_eid(ui, kui_cost_waterfall::row_eid(base, "root-a")) >= 0);
    assert(find_node_by_eid(ui, kui_cost_waterfall::row_eid(base, "mid-a")) >= 0);
    assert(find_node_by_eid(ui, kui_cost_waterfall::row_eid(base, "leaf-a")) >= 0);
    assert(find_node_by_eid(ui, kui_cost_waterfall::row_eid(base, "root-b")) >= 0);
    assert(find_node_by_eid(ui, kui_cost_waterfall::row_eid(base, "leaf-b")) >= 0);
    assert(kui_ui::drawlist_has_text(dl, "Deep prompt"));
    assert(kui_ui::drawlist_has_text(dl, "Deep result"));

    // Click chevron on `mid-a` -> collapses ONLY `mid-a` (closing open child `leaf-a`!),
    // does NOT open `mid-a` drawer (zero double-trigger!), and leaves `root-b -> leaf-b` expanded!
    let _ = wf.drain_events();
    click_eid(ui, kui_cost_waterfall::chev_eid(base, "mid-a"));
    wf_frame(wf, ui, dl, 1280.0, 760.0);

    assert(!wf.has_open);
    assert(wf.collapsed.len == 1 && wf.collapsed[0] == "mid-a");
    assert(find_node_by_eid(ui, kui_cost_waterfall::row_eid(base, "mid-a")) >= 0);
    assert(find_node_by_eid(ui, kui_cost_waterfall::row_eid(base, "leaf-a")) < 0);
    assert(find_node_by_eid(ui, kui_cost_waterfall::row_eid(base, "leaf-b")) >= 0);

    let evs1 = wf.drain_events();
    assert(evs1.len == 2);
    let got_open_none = match evs1[0] { OpenChanged oc => !oc.has_open, _ => false };
    let got_coll_mid = match evs1[1] { CollapsedChanged cc => cc.collapsed.len == 1 && cc.collapsed[0] == "mid-a", _ => false };
    assert(got_open_none && got_coll_mid);

    // Click chevron on `root-a` too -> both `mid-a` and `root-a` in `collapsed` (sorted!), `root-b` STILL expanded!
    click_eid(ui, kui_cost_waterfall::chev_eid(base, "root-a"));
    wf_frame(wf, ui, dl, 1280.0, 760.0);
    assert(!wf.has_open);
    assert(wf.collapsed.len == 2 && wf.collapsed[0] == "mid-a" && wf.collapsed[1] == "root-a");
    assert(find_node_by_eid(ui, kui_cost_waterfall::row_eid(base, "mid-a")) < 0);
    assert(find_node_by_eid(ui, kui_cost_waterfall::row_eid(base, "leaf-b")) >= 0);

    // Click Top button (`Deep synthesis`) -> unfolds BOTH `root-a` and `mid-a` and opens `leaf-a`!
    let _ = wf.drain_events();
    click_eid(ui, kui_cost_waterfall::most_expensive_btn_eid(base));
    wf_frame(wf, ui, dl, 1280.0, 760.0);

    assert(wf.collapsed.len == 0);
    assert(wf.has_open && wf.open_id == "leaf-a");
    assert(find_node_by_eid(ui, kui_cost_waterfall::row_eid(base, "leaf-a")) >= 0);
    assert(kui_ui::drawlist_has_text(dl, "Deep prompt"));

    let evs2 = wf.drain_events();
    assert(evs2.len == 2);
    let got_unfold = match evs2[0] { CollapsedChanged cc => cc.collapsed.len == 0, _ => false };
    let got_open_leaf = match evs2[1] { OpenChanged oc => oc.has_open && oc.open_id == "leaf-a", _ => false };
    assert(got_unfold && got_open_leaf);
}

// 5. Negative credit hatch, Failed row + error callout drawer, omitted empty IO, status override, & icons
fn test_credits_hatch_failed_callout_omitted_io_and_icons() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 20.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var steps: kui_cost_waterfall::CostStep[..4] = [];
    steps.push(
        kui_cost_waterfall::step_new("bill", "stripe_charge", kui_cost_waterfall::CostStepKind.Tool)
            .with_icon("stripe")
            .with_tokens(1200, 300)
            .with_cost(0.050)
            .with_duration_ms(900)
            .with_input("{\"amount\": 5000}"),
    );
    steps.push(
        kui_cost_waterfall::step_new("cred", "Batch cache credit", kui_cost_waterfall::CostStepKind.Tool)
            .with_tokens(0, 0)
            .with_cost(-0.015)
            .with_duration_ms(120),
    );
    steps.push(
        kui_cost_waterfall::step_new("fail-step", "query_warehouse", kui_cost_waterfall::CostStepKind.Tool)
            .with_tokens(800, 0)
            .with_cost(0.010)
            .with_duration_ms(1500)
            .with_error("HTTP 429 rate limited by warehouse"),
    );
    steps.push(
        kui_cost_waterfall::step_new("notify", "slack_send_mail", kui_cost_waterfall::CostStepKind.Tool)
            .with_tokens(300, 100)
            .with_cost(0.004)
            .with_duration_ms(400),
    );

    var wf = kui_cost_waterfall::new("err-wf").with_steps(steps);
    let base = kui_cost_waterfall::root_eid("err-wf");
    wf_frame(wf, ui, dl, 1280.0, 760.0);

    // Status pill MUST reflect `Failed` (NEVER hardcoded `"Live"`!)
    assert(kui_ui::drawlist_has_text(dl, "Failed"));
    assert(!kui_ui::drawlist_has_text(dl, "Live"));
    // Credit hatch canvas triangles emitted in DrawList
    assert(dl.tri_ranges.len > 0);
    assert(dl.vertices.len > 0);

    // Click `fail-step` -> opens error callout box and omits empty INPUT / OUTPUT cards!
    click_eid(ui, kui_cost_waterfall::row_eid(base, "fail-step"));
    wf_frame(wf, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "HTTP 429 rate limited by warehouse"));
    assert(!kui_ui::drawlist_has_text(dl, "INPUT"));
    assert(!kui_ui::drawlist_has_text(dl, "OUTPUT"));

    // Click `bill` -> has ONLY `input`, so `INPUT` renders and `OUTPUT` is omitted!
    click_eid(ui, kui_cost_waterfall::row_eid(base, "bill"));
    wf_frame(wf, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "INPUT"));
    assert(kui_ui::drawlist_has_text(dl, "{\"amount\": 5000}"));
    assert(!kui_ui::drawlist_has_text(dl, "OUTPUT"));

    // Status override to `Done` overrides derived `Failed` pill!
    wf = wf.with_status(kui_cost_waterfall::CostStepStatus.Done);
    wf_frame(wf, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Done"));
    assert(!kui_ui::drawlist_has_text(dl, "Failed"));

    // Verify tool icon inference covers all 7 ProIcons
    assert(kui_cost_waterfall::infer_tool_pro_icon("query_warehouse") == kui::ProIcon.Database);
    assert(kui_cost_waterfall::infer_tool_pro_icon("web_search") == kui::ProIcon.Search);
    assert(kui_cost_waterfall::infer_tool_pro_icon("fetch_page") == kui::ProIcon.Globe);
    assert(kui_cost_waterfall::infer_tool_pro_icon("verify_citations") == kui::ProIcon.Check);
    assert(kui_cost_waterfall::infer_tool_pro_icon("read_doc") == kui::ProIcon.PageDoc);
    assert(kui_cost_waterfall::infer_tool_pro_icon("send_mail") == kui::ProIcon.Mail);
    assert(kui_cost_waterfall::infer_tool_pro_icon("exec_shell") == kui::ProIcon.Terminal);

    // Verify provider key inference (explicit icon, model, and name fallbacks)
    let n_icon = kui_cost_waterfall::CostStepNode { has_icon: true, icon: kui_cost_waterfall::buf32("anthropic"), .. };
    assert(kui_cost_waterfall::infer_provider_key(n_icon) == "anthropic");
    let n_o3 = kui_cost_waterfall::CostStepNode { has_model: true, model: kui_cost_waterfall::buf48("o3-mini"), .. };
    assert(kui_cost_waterfall::infer_provider_key(n_o3) == "openai");
    let n_grok = kui_cost_waterfall::CostStepNode { has_model: true, model: kui_cost_waterfall::buf48("Grok 3"), .. };
    assert(kui_cost_waterfall::infer_provider_key(n_grok) == "xai");
    let n_gh = kui_cost_waterfall::CostStepNode { name: kui_cost_waterfall::buf80("github_pr_list"), .. };
    assert(kui_cost_waterfall::infer_provider_key(n_gh) == "github");
    let n_notion = kui_cost_waterfall::CostStepNode { name: kui_cost_waterfall::buf80("notion_search"), .. };
    assert(kui_cost_waterfall::infer_provider_key(n_notion) == "notion");
}

// 6. Responsive desktop (`1280x760`), mid (`640x760`), & mobile (`390x760`) + column swap rule
fn test_responsive_desktop_mid_mobile_and_column_swap() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 30.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var wf = kui_cost_waterfall::new("resp-wf");
    let base = kui_cost_waterfall::root_eid("resp-wf");

    // A) Desktop 1280x760 (`!hide_in_out`, `!is_stack`)
    wf_frame(wf, ui, dl, 1280.0, 760.0);
    assert_no_horizontal_overflow(ui, 1280.0);
    // Embeddable card fills width (not clamped to 740..980 or padded backdrop!)
    let card_b = ui.bounds_of(base);
    assert(abs(card_b.size.width - 1280.0) < 2.0);
    // Row height is 32px!
    let plan_b = ui.bounds_of(kui_cost_waterfall::row_eid(base, "plan"));
    assert(abs(plan_b.size.height - 32.0) < 1.0);
    assert(kui_ui::drawlist_has_text(dl, "IN"));
    assert(kui_ui::drawlist_has_text(dl, "OUT"));
    assert(kui_ui::drawlist_has_text(dl, "COST"));
    assert(kui_ui::drawlist_has_text(dl, "TIME"));
    assert(kui_ui::drawlist_has_text(dl, "MOST EXPENSIVE"));
    assert(kui_ui::drawlist_has_text(dl, "24.5k in · 8.1k out"));

    // Switch to Tokens on desktop -> `IN`/`OUT` still visible, so column header MUST stay `COST` (NOT `TOKENS`)!
    click_eid(ui, kui_cost_waterfall::mode_tokens_eid(base));
    wf_frame(wf, ui, dl, 1280.0, 760.0);
    assert(wf.mode == kui_cost_waterfall::CostMeasureMode.Tokens);
    assert(kui_ui::drawlist_has_text(dl, "IN"));
    assert(kui_ui::drawlist_has_text(dl, "OUT"));
    assert(kui_ui::drawlist_has_text(dl, "COST"));
    assert(kui_ui::drawlist_has_text(dl, "MOST TOKENS"));
    assert(kui_ui::drawlist_has_text(dl, "40k"));
    let mev = wf.drain_events();
    assert(mev.len == 1);
    let is_tok_ev = match mev[0] { ModeChanged mc => mc.mode == kui_cost_waterfall::CostMeasureMode.Tokens, _ => false };
    assert(is_tok_ev);

    // B) Mid 640x760 (`hide_in_out = true` since < 720, `is_stack = false` since >= 520)
    wf_frame(wf, ui, dl, 640.0, 760.0);
    assert_no_horizontal_overflow(ui, 640.0);
    // In Tokens mode with `hide_in_out == true`, `IN`/`OUT` hidden and `COST` swaps to `TOKENS`!
    assert(!kui_ui::drawlist_has_text(dl, "IN"));
    assert(!kui_ui::drawlist_has_text(dl, "OUT"));
    assert(kui_ui::drawlist_has_text(dl, "TOKENS"));
    assert(kui_ui::drawlist_has_text(dl, "5.1k")); // plan total tokens (4120 + 960 = 5080 -> 5.1k)

    // Switch back to Cost on mid 640px -> column shows `COST` and `$0.044`
    click_eid(ui, kui_cost_waterfall::mode_cost_eid(base));
    wf_frame(wf, ui, dl, 640.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "COST"));
    assert(kui_ui::drawlist_has_text(dl, "$0.044"));

    // C) Mobile 390x760 (`is_stack = true` since < 520) -> zero horizontal overflow even with drawer open!
    wf = wf.with_open_id("plan");
    wf_frame(wf, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);
    assert(!kui_ui::drawlist_has_text(dl, "STEP"));
    assert(!kui_ui::drawlist_has_text(dl, "24.5k in · 8.1k out"));
    assert(kui_ui::drawlist_has_text(dl, "Plan the report"));
    assert(kui_ui::drawlist_has_text(dl, "PROMPT"));
    assert(kui_ui::drawlist_has_text(dl, "RESPONSE"));
    let stack_b = ui.bounds_of(base);
    assert(stack_b.size.width <= 390.5);
}

// 7. Full keyboard tree navigation & ARIA semantics
fn test_keyboard_tree_navigation_and_aria() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 40.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var wf = kui_cost_waterfall::new("kb-wf");
    let base = kui_cost_waterfall::root_eid("kb-wf");
    wf_frame(wf, ui, dl, 1280.0, 760.0);

    // Check ARIA roles & focus rings
    let root_ni = find_node_by_eid(ui, base);
    assert(root_ni >= 0 && ui.nodes[root_ni].style.role == kgpui::Role.Group);
    let sw_ni = find_node_by_eid(ui, kui_cost_waterfall::mode_switch_eid(base));
    assert(sw_ni >= 0 && ui.nodes[sw_ni].style.role == kgpui::Role.Group);
    let st_ni = find_node_by_eid(ui, kui_cost_waterfall::status_pill_eid(base));
    assert(st_ni >= 0 && ui.nodes[st_ni].style.role == kgpui::Role.Status);
    let plan_ni = find_node_by_eid(ui, kui_cost_waterfall::row_eid(base, "plan"));
    assert(plan_ni >= 0);
    assert(ui.nodes[plan_ni].style.role == kgpui::Role.ListBoxOption);
    assert(ui.nodes[plan_ni].style.tab_index == 0);
    assert(ui.nodes[plan_ni].style.has_focus_ring);
    let res_ni = find_node_by_eid(ui, kui_cost_waterfall::row_eid(base, "research"));
    assert(res_ni >= 0 && ui.nodes[res_ni].style.tab_index == -1);
    let chev_ni = find_node_by_eid(ui, kui_cost_waterfall::chev_eid(base, "research"));
    assert(chev_ni >= 0 && ui.nodes[chev_ni].style.expanded);

    // Focus `plan` (vis 0) and navigate the whole tree by keyboard!
    ui.set_focus(kui_cost_waterfall::row_eid(base, "plan"), true);

    // Down -> `research` (vis 1)
    press_key(ui, "Down");
    wf_frame(wf, ui, dl, 1280.0, 760.0);
    assert(wf.focused_row == 1);
    assert(ui.is_focused(kui_cost_waterfall::row_eid(base, "research")));

    // Left on expanded parent `research` -> collapses `research`!
    press_key(ui, "Left");
    wf_frame(wf, ui, dl, 1280.0, 760.0);
    assert(wf.collapsed.len == 1 && wf.collapsed[0] == "research");
    assert(find_node_by_eid(ui, kui_cost_waterfall::row_eid(base, "s1")) < 0);

    // Right on collapsed parent `research` -> expands `research`!
    press_key(ui, "Right");
    wf_frame(wf, ui, dl, 1280.0, 760.0);
    assert(wf.collapsed.len == 0);
    assert(find_node_by_eid(ui, kui_cost_waterfall::row_eid(base, "s1")) >= 0);

    // Right on expanded parent `research` -> moves focus to first child `s1` (vis 2)!
    press_key(ui, "Right");
    wf_frame(wf, ui, dl, 1280.0, 760.0);
    assert(wf.focused_row == 2);
    assert(ui.is_focused(kui_cost_waterfall::row_eid(base, "s1")));

    // Left on child `s1` -> jumps focus back to parent `research` (vis 1)!
    press_key(ui, "Left");
    wf_frame(wf, ui, dl, 1280.0, 760.0);
    assert(wf.focused_row == 1);
    assert(ui.is_focused(kui_cost_waterfall::row_eid(base, "research")));

    // End -> last visible row `draft` (vis 6)
    press_key(ui, "End");
    wf_frame(wf, ui, dl, 1280.0, 760.0);
    assert(wf.focused_row == 6);
    assert(ui.is_focused(kui_cost_waterfall::row_eid(base, "draft")));

    // Home -> first row `plan` (vis 0)
    press_key(ui, "Home");
    wf_frame(wf, ui, dl, 1280.0, 760.0);
    assert(wf.focused_row == 0);
    assert(ui.is_focused(kui_cost_waterfall::row_eid(base, "plan")));

    // Return -> opens `plan` drawer (without double-toggle!)
    press_key(ui, "Return");
    wf_frame(wf, ui, dl, 1280.0, 760.0);
    assert(wf.has_open && wf.open_id == "plan");
    let plan_open_ni = find_node_by_eid(ui, kui_cost_waterfall::row_eid(base, "plan"));
    assert(plan_open_ni >= 0 && ui.nodes[plan_open_ni].style.expanded);

    // Escape -> closes drawer
    press_key(ui, "Escape");
    wf_frame(wf, ui, dl, 1280.0, 760.0);
    assert(!wf.has_open);

    // Space -> reopens `plan` drawer
    press_key(ui, "Space");
    wf_frame(wf, ui, dl, 1280.0, 760.0);
    assert(wf.has_open && wf.open_id == "plan");
}

// 8. Animations (running sheen/tip glow, hover spotlight, mode spring) & reduced motion
fn test_animations_hover_spotlight_and_reduced_motion() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui::theme_global_mut().reduced_motion = false;
    kui_ui::set_test_clock(true, 50.0);
    defer kui_ui::set_test_clock(false);
    defer kui::reset_theme();

    var wf = kui_cost_waterfall::new("anim-wf");
    let base = kui_cost_waterfall::root_eid("anim-wf");

    // Motion enabled: running `draft` step requests RAF and paints right-tip glow linear gradient!
    ui.reduced_motion = false;
    wf_frame(wf, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);
    assert(has_gradient_quad(dl));

    // Hover `plan` row -> sets `hovered_id` & drives `any_hov` / `row_hov` springs
    kui_ui::set_test_clock(true, 50.15);
    hover_eid(ui, kui_cost_waterfall::row_eid(base, "plan"));
    wf_frame(wf, ui, dl, 1280.0, 760.0);
    assert(wf.has_hovered && wf.hovered_id == "plan");

    // Advance clock to settle hover spring & verify hover spotlight lifts hovered bar (+1.5px -> 15.5px)
    // while dimming other rows (`row_dim < 0.80`)
    kui_ui::set_test_clock(true, 50.5);
    wf_frame(wf, ui, dl, 1280.0, 760.0);
    let any_h = kui::pro_spring_f32(ui, kui_cost_waterfall::any_hov_eid(base), 1.0, 0.20, false);
    assert(any_h > 0.8);
    var found_lifted_bar = false;
    var qi: i64 = 0;
    while qi < dl.quads.len {
        let qh = dl.quads[qi].rect.size.height;
        if qh > 15.0 && qh < 16.0 { found_lifted_bar = true; }
        qi += 1;
    }
    assert(found_lifted_bar);

    // Verify `pro_fold` animates smoothly mid-flight when opening a row with motion enabled
    click_eid(ui, kui_cost_waterfall::row_eid(base, "plan"));
    kui_ui::set_test_clock(true, 50.55);
    wf_frame(wf, ui, dl, 1280.0, 760.0);
    assert(wf.has_open && wf.open_id == "plan");
    assert(ui.needs_redraw);
    kui_ui::set_test_clock(true, 50.65);
    wf_frame(wf, ui, dl, 1280.0, 760.0);
    let mid_fold_b = ui.bounds_of(kui_cost_waterfall::detail_fold_eid(base, "plan"));
    assert(mid_fold_b.size.height > 0.0);

    // Reduced motion via `ui.reduced_motion = true`: suppresses sheen/gradient and continuous RAF!
    ui.reduced_motion = true;
    kui_ui::set_test_clock(true, 51.0);
    wf_frame(wf, ui, dl, 1280.0, 760.0);
    wf_frame(wf, ui, dl, 1280.0, 760.0);
    assert(!has_gradient_quad(dl));
    assert(!ui.needs_redraw);

    // Reduced motion via `kui::disabled_motion()` (`theme_global_mut().reduced_motion = true`) even when `ui.reduced_motion == false`!
    ui.reduced_motion = false;
    kui::theme_global_mut().reduced_motion = true;
    wf_frame(wf, ui, dl, 1280.0, 760.0);
    assert(!has_gradient_quad(dl));
    assert(!ui.needs_redraw);
}

// 9. Loading skeletons, empty state, max_height scroll, dark theme, EN/ZH, & `demo(ui)` isolation
fn test_loading_empty_dark_locale_and_demo_isolation() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 60.0);
    defer kui_ui::set_test_clock(false);
    defer kui::set_ui_language(kui::UiLanguage.English);
    defer kui::reset_theme();

    // Loading state (motion enabled -> requests RAF; no row nodes; zero overflow on mobile!)
    var wf_load = kui_cost_waterfall::new("load-wf").with_loading(true);
    let load_base = kui_cost_waterfall::root_eid("load-wf");
    wf_frame(wf_load, ui, dl, 390.0, 760.0);
    assert(ui.needs_redraw);
    assert(find_node_by_eid(ui, kui_cost_waterfall::row_eid(load_base, "plan")) < 0);
    assert_no_horizontal_overflow(ui, 390.0);

    // Empty state (`with_empty(true)`): shows `Waiting for the first step…`, axis ceiling `$0.08`, and Top fallback `"–"` (NOT `"$0"`!)
    ui.reduced_motion = true;
    var wf_empty = kui_cost_waterfall::new("empty-wf").with_empty(true);
    wf_frame(wf_empty, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Waiting for the first step…"));
    assert(kui_ui::drawlist_has_text(dl, "$0"));
    assert(kui_ui::drawlist_has_text(dl, "$0.08"));
    assert(kui_ui::drawlist_has_text(dl, "–"));
    assert(find_node_by_eid(ui, kui_cost_waterfall::most_expensive_btn_eid(kui_cost_waterfall::root_eid("empty-wf"))) < 0);

    // Loading state under reduced motion does NOT continuously request RAF
    var wf_load_rm = kui_cost_waterfall::new("load-rm-wf").with_loading(true);
    wf_frame(wf_load_rm, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);

    // `max_height` scroll container & Dark theme
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    ui.dark_mode = true;
    var wf_dark = kui_cost_waterfall::new("dark-wf").with_max_height(180.0);
    let dark_base = kui_cost_waterfall::root_eid("dark-wf");
    wf_frame(wf_dark, ui, dl, 1280.0, 760.0);
    let scroll_ni = find_node_by_eid(ui, kui_cost_waterfall::rows_scroll_eid(dark_base));
    assert(scroll_ni >= 0);
    assert(ui.nodes[scroll_ni].style.overflow_y == kui_ui::Overflow.Scroll);
    let dark_card_ni = find_node_by_eid(ui, dark_base);
    assert(dark_card_ni >= 0 && !ui.nodes[dark_card_ni].style.has_shadow);

    // Chinese via `kui::set_ui_language(UiLanguage.Chinese)` (even with `ui.chinese == false`!)
    kui::reset_theme();
    ui.dark_mode = false;
    ui.chinese = false;
    kui::set_ui_language(kui::UiLanguage.Chinese);
    var wf_zh = kui_cost_waterfall::new("zh-wf");
    wf_frame(wf_zh, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "运行成本"));
    assert(kui_ui::drawlist_has_text(dl, "费用"));
    assert(kui_ui::drawlist_has_text(dl, "Token"));
    assert(kui_ui::drawlist_has_text(dl, "实时"));
    assert(kui_ui::drawlist_has_text(dl, "总费用"));
    assert(kui_ui::drawlist_has_text(dl, "最高花费步骤"));
    assert(kui_ui::drawlist_has_text(dl, "价格检索子智能体"));

    // Chinese via `ui.chinese = true` (even with `UiLanguage.English`!)
    kui::set_ui_language(kui::UiLanguage.English);
    ui.chinese = true;
    var wf_zh_empty = kui_cost_waterfall::new("zh-empty").with_empty(true);
    wf_frame(wf_zh_empty, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "等待首个步骤开始…"));

    // Session-isolated `demo(ui)` across preview slots 0 and 1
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

    demo_frame(ui0, dl0, 1280.0, 760.0);
    demo_frame(ui1, dl1, 1280.0, 760.0);

    let b0 = kui_cost_waterfall::root_eid("cost-waterfall");
    click_eid(ui0, kui_cost_waterfall::mode_tokens_eid(b0));
    demo_frame(ui0, dl0, 1280.0, 760.0);
    demo_frame(ui1, dl1, 1280.0, 760.0);

    assert(kui_ui::drawlist_has_text(dl0, "MOST TOKENS"));
    assert(kui_ui::drawlist_has_text(dl1, "MOST EXPENSIVE"));
}

fn main() {
    test_rust_unit_sub_agent_sums_children_and_credits_step_waterfall_back();
    test_rust_unit_failed_child_propagates_failed_run_status();
    test_formatters_and_ceilings();
    test_multilevel_nesting_independent_collapse_and_jump_to_top();
    test_credits_hatch_failed_callout_omitted_io_and_icons();
    test_responsive_desktop_mid_mobile_and_column_swap();
    test_keyboard_tree_navigation_and_aria();
    test_animations_hover_spotlight_and_reduced_motion();
    test_loading_empty_dark_locale_and_demo_isolation();
}
