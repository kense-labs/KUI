// Comprehensive parity tests for KUI `trace-waterfall` (TraceWaterfall):
//   1. Direct 1:1 port of Rust unit test `trace_summary_marks_slowest_call_and_embeds_folded_child_marks`
//   2. Custom dynamic trace trees (computed stats, slowest span, axis range, artwork inference, NOT hardcoded)
//   3. Inline bar-adjacent compact `SLOWEST` pill (`h(15)`, `text(9.5)`) & exact bar/axis alignment
//      across Cost & Tokens modes + full-row hover/selection span (indent + chevron inside row body)
//   4. Active running bar 18px horizontal `linear_gradient` tip glow, live `now` line + 5px top dot,
//      and folded parent bar embedding child mini-marks
//   5. Span inspector parity: `span.model` (`LLM call · claude-opus-4-6`), `pro_check_draw` in `Done`
//      badge (`h(18)`), `flex_wrap()` metrics strip, conditional empty I/O omission & narrow vertical stack
//   6. Formatting & chrome: `fmt_ms >= 60s` (`1m 05s`), `format_span_usd < 0.01` (`$0.0020`),
//      `pro_card_shadow(p.dark)`, `pro_pill_indicator`, `pro_rolling_value`, `pro_swap_label`
//   7. Full keyboard navigation (`Up`/`Down`/`Home`/`End`/`Left`/`Right`/`Return`/`Space`/`Escape`),
//      `Role.Region`, `aria_expanded`, `aria_label`, `focus_ring`, typed `TraceWaterfallEvent`
//   8. Motion & reduced motion (`kui::disabled_motion() || ui.reduced_motion`), live `now_ms` cycling
//      `10400..12200` (`% 1800`), hover dimming + bar swell (`+1.5px`), `pro_fold` on branches & inspector
//   9. `loading` skeleton & `empty` states
//  10. Responsive Desktop (`1280x760`), Mobile (`390x760` < 560 stack & 3x2 stats, < 360 `hide_detail`),
//      Light & Dark themes, EN & ZH localization, zero horizontal overflow
//  11. Demo session isolation (`previews[16]` + `begin_demo`).

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.trace_waterfall;

fn tw_frame(
    m: kui_trace_waterfall::TraceWaterfall&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
    pad_x: f32 = 0.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = m.render(ui);
    var root = kui_ui::div(ui).w_full().min_h(h).flex_col();
    if pad_x > 0.0 {
        root = root.px_pad(pad_x);
    }
    root = root.child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn tw_demo_frame(
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = kui_trace_waterfall::demo(ui);
    let root = kui_ui::div(ui).w_full().min_h(h).flex_col().child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn hover_at(ui: kui_ui::Ui&, x: f32, y: f32) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x, y: y, .. }, "");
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
    hover_at(ui, b.origin.x + b.size.width * 0.5, b.origin.y + b.size.height * 0.5);
}

fn press_key(ui: kui_ui::Ui&, key_name: const u8[:]) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyDown, .. }, key_name);
}

fn find_node_by_eid(ui: const kui_ui::Ui&, target: u64) -> i32 {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        if ui.nodes[idx].eid == target { return idx as i32; }
        idx += 1;
    }
    -1
}

fn str_contains(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    if hay.len < needle.len { return false; }
    var i: i64 = 0;
    while i <= hay.len - needle.len {
        var ok = true;
        var j: i64 = 0;
        while j < needle.len {
            if hay[i + j] != needle[j] {
                ok = false;
                break;
            }
            j += 1;
        }
        if ok { return true; }
        i += 1;
    }
    false
}

fn ui_has_text(ui: const kui_ui::Ui&, needle: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let nd .= ui.nodes[idx];
        if nd.payload == kui_ui::NodePayloadKind.Text && nd.data_len > 0 {
            let txt = ui.node_str(nd.data_offset, nd.data_len);
            if str_contains(txt, needle) { return true; }
        }
        idx += 1;
    }
    false
}

fn ui_has_exact_text(ui: const kui_ui::Ui&, exact: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let nd .= ui.nodes[idx];
        if nd.payload == kui_ui::NodePayloadKind.Text && nd.data_len > 0 {
            if ui.node_str(nd.data_offset, nd.data_len) == exact { return true; }
        }
        idx += 1;
    }
    false
}

fn find_text_node(ui: const kui_ui::Ui&, exact: const u8[:]) -> i32 {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let nd .= ui.nodes[idx];
        if nd.payload == kui_ui::NodePayloadKind.Text && nd.data_len > 0 {
            if ui.node_str(nd.data_offset, nd.data_len) == exact { return idx as i32; }
        }
        idx += 1;
    }
    -1
}

fn node_aria_str(ui: const kui_ui::Ui&, node_idx: i32) -> const u8[:] {
    if node_idx < 0 || node_idx >= (ui.nodes.len as i32) { return ""; }
    let nd .= ui.nodes[node_idx];
    if nd.aria_len <= 0 { return ""; }
    ui.node_str(nd.aria_offset, nd.aria_len)
}

fn find_row_bar_node(ui: const kui_ui::Ui&, row_eid: u64) -> i32 {
    let r_idx = find_node_by_eid(ui, row_eid);
    if r_idx < 0 { return -1; }
    var stack: i32[..256] = [];
    stack.push(r_idx);
    while stack.len > 0 {
        let cur = stack[stack.len - 1];
        stack.resize(stack.len - 1);
        let nd .= ui.nodes[cur];
        // Main span bar quad: absolute, rounded 3.5, border_1, height 10..16, NOT gradient tip.
        if nd.payload == kui_ui::NodePayloadKind.Container
            && nd.style.position == kui_ui::Position.Absolute
            && abs(nd.style.corners.top_left - 3.5) < 0.1
            && nd.style.border_widths.top >= 0.9
            && !nd.style.has_gradient
            && nd.layout_bounds.size.height >= 9.5
            && nd.layout_bounds.size.height <= 16.5
        {
            return cur;
        }
        var ch = nd.first_child;
        while ch >= 0 {
            if stack.len < 256 { stack.push(ch); }
            ch = ui.nodes[ch].next_sibling;
        }
    }
    -1
}

fn count_row_folded_marks(ui: const kui_ui::Ui&, row_eid: u64) -> i64 {
    let r_idx = find_node_by_eid(ui, row_eid);
    if r_idx < 0 { return 0; }
    var cnt: i64 = 0;
    var stack: i32[..256] = [];
    stack.push(r_idx);
    while stack.len > 0 {
        let cur = stack[stack.len - 1];
        stack.resize(stack.len - 1);
        let nd .= ui.nodes[cur];
        if nd.payload == kui_ui::NodePayloadKind.Container
            && nd.style.position == kui_ui::Position.Absolute
            && abs(nd.style.corners.top_left - 1.5) < 0.1
            && nd.layout_bounds.size.height >= 3.5
            && nd.layout_bounds.size.height <= 5.5
        {
            cnt += 1;
        }
        var ch = nd.first_child;
        while ch >= 0 {
            if stack.len < 256 { stack.push(ch); }
            ch = ui.nodes[ch].next_sibling;
        }
    }
    cnt
}

fn count_row_gradient_tips(ui: const kui_ui::Ui&, row_eid: u64) -> i64 {
    let r_idx = find_node_by_eid(ui, row_eid);
    if r_idx < 0 { return 0; }
    var cnt: i64 = 0;
    var stack: i32[..256] = [];
    stack.push(r_idx);
    while stack.len > 0 {
        let cur = stack[stack.len - 1];
        stack.resize(stack.len - 1);
        let nd .= ui.nodes[cur];
        if nd.payload == kui_ui::NodePayloadKind.Container
            && nd.style.position == kui_ui::Position.Absolute
            && nd.style.has_gradient
            && abs(nd.style.bg_gradient_angle) < 0.01
            && nd.layout_bounds.size.width > 0.0
            && nd.layout_bounds.size.width <= 18.2
        {
            cnt += 1;
        }
        var ch = nd.first_child;
        while ch >= 0 {
            if stack.len < 256 { stack.push(ch); }
            ch = ui.nodes[ch].next_sibling;
        }
    }
    cnt
}

fn assert_no_horizontal_overflow(ui: const kui_ui::Ui&, viewport_w: f32) {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let nd .= ui.nodes[idx];
        if nd.layout_bounds.size.width > 0.0 && nd.layout_bounds.size.height > 0.0 {
            let right_edge = nd.layout_bounds.origin.x + nd.layout_bounds.size.width;
            assert(nd.layout_bounds.origin.x >= -3.0);
            assert(right_edge <= viewport_w + 3.0);
        }
        idx += 1;
    }
}

// 1. Direct 1:1 port of Rust unit test `trace_summary_marks_slowest_call_and_embeds_folded_child_marks`
fn test_rust_unit_trace_summary_marks_slowest_call_and_embeds_folded_child_marks() {
    let fast = kui_trace_waterfall::trace_span_new("fast", "Fast LLM", kui_trace_waterfall::TraceSpanKind.Llm, 200)
        .with_end_ms(1400)
        .with_tokens(1000, 200)
        .with_cost(0.012);

    let slow = kui_trace_waterfall::trace_span_new("slow", "Deep synthesis", kui_trace_waterfall::TraceSpanKind.Llm, 1600)
        .with_end_ms(6200)
        .with_tokens(4000, 900)
        .with_cost(0.075);

    let err = kui_trace_waterfall::trace_span_new("err", "webhook", kui_trace_waterfall::TraceSpanKind.Tool, 6250)
        .with_end_ms(6750)
        .with_error("504 timeout");

    let sub = kui_trace_waterfall::trace_span_new("sub", "Sub-agent", kui_trace_waterfall::TraceSpanKind.SubAgent, 1500)
        .with_end_ms(6800)
        .with_children([slow, err]);

    let root = kui_trace_waterfall::trace_span_new("run", "Orchestrator", kui_trace_waterfall::TraceSpanKind.Agent, 0)
        .with_status(kui_trace_waterfall::TraceSpanStatus.Running)
        .with_children([fast, sub]);

    let folded: (const u8[:])[1] = ["sub"];
    let summary = kui_trace_waterfall::compute_trace_summary(root, 7500, 10000, true, folded);

    assert(summary.llm_calls == 2);
    assert(summary.tool_calls == 1);
    assert(summary.error_count == 1);
    assert(summary.has_slowest);
    assert(summary.slowest_id == "slow");
    assert(summary.total_tokens == 6100);
    assert(abs(summary.total_cost - 0.087) < 0.0001);
    assert(summary.total_duration_ms == 7500);
    assert(summary.axis_range_ms == 12000);
    // Sub-agent row is folded, hiding its 2 children and retaining 2 folded mini-marks.
    assert(summary.rows[2].folded);
    assert(summary.rows[2].folded_marks.len == 2);
    assert(summary.rows[2].folded_marks[0].kind == kui_trace_waterfall::TraceSpanKind.Llm);
    assert(!summary.rows[2].folded_marks[0].failed);
    assert(summary.rows[2].folded_marks[1].kind == kui_trace_waterfall::TraceSpanKind.Tool);
    assert(summary.rows[2].folded_marks[1].failed);
    assert(!summary.rows[3].visible);
    assert(!summary.rows[4].visible);
}

// 2. Custom dynamic trace tree (NOT hardcoded 11 spans / $0.175 / 19.2k / i == 5)
fn test_custom_dynamic_trace_tree_stats_and_slowest() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui {};
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };

    let step_a = kui_trace_waterfall::span_new("a", "Fetch schema", kui_trace_waterfall::TraceSpanKind.Tool, 100)
        .with_end_ms(500)
        .with_detail("postgres")
        .with_tokens(200, 150)
        .with_cost(0.0015);

    let step_b = kui_trace_waterfall::span_new("b", "Plan SQL query", kui_trace_waterfall::TraceSpanKind.Llm, 550)
        .with_end_ms(6050)
        .with_model("claude-opus-4-6")
        .with_tokens(8000, 2400)
        .with_cost(0.245)
        .with_input("Generate migration SQL");

    let step_c = kui_trace_waterfall::span_new("c", "Run verifier", kui_trace_waterfall::TraceSpanKind.Tool, 6100)
        .with_end_ms(7400)
        .with_tokens(100, 50)
        .with_cost(0.0020)
        .with_io("CHECK ALL", "0 warnings");

    let custom_root = kui_trace_waterfall::span_new("custom_root", "Migration Agent", kui_trace_waterfall::TraceSpanKind.Agent, 0)
        .with_status(kui_trace_waterfall::TraceSpanStatus.Done)
        .with_input("Migrate billing tables safely")
        .with_children([step_a, step_b, step_c]);

    var tw: kui_trace_waterfall::State = kui_trace_waterfall::new("custom-tw")
        .with_title("SQL Trace")
        .with_root(custom_root)
        .with_now_ms(7400)
        .with_min_range_ms(8000)
        .with_mark_slowest(true);

    tw_frame(tw, ui, dl, 1280.0, 760.0);
    tw_frame(tw, ui, dl, 1280.0, 760.0);

    // Dynamically computed stats (NOT hardcoded default $0.175 / 19.2k / 3 / 5 / 1)
    assert(ui_has_exact_text(ui, "SQL Trace"));
    assert(ui_has_text(ui, "Migrate billing tables safely"));
    assert(ui_has_exact_text(ui, "7.4s"));
    assert(ui_has_exact_text(ui, "$0.249"));
    assert(ui_has_exact_text(ui, "10.9k"));
    assert(ui_has_exact_text(ui, "1")); // 1 LLM call
    assert(ui_has_exact_text(ui, "2")); // 2 Tool calls
    assert(ui_has_exact_text(ui, "0")); // 0 Errors
    assert(ui_has_exact_text(ui, "Done")); // Run status Done (with pro_check_draw!)
    assert(ui_has_exact_text(ui, "SLOWEST"));
    assert(!ui_has_text(ui, "Orchestrator"));

    // Verify `with_mark_slowest(false)` hides SLOWEST pill
    var tw_no_slow = tw.with_mark_slowest(false);
    tw_frame(tw_no_slow, ui, dl, 1280.0, 760.0);
    assert(!ui_has_exact_text(ui, "SLOWEST"));

    // Verify backwards-compatible `render(ui, m)` overload compiles and works
    ui.begin_frame(1280.0, 760.0);
    let el = kui_trace_waterfall::render(ui, tw_no_slow);
    let wrap = kui_ui::div(ui).w_full().min_h(760.0).flex_col().child(el);
    kui_ui::finish_frame(ui, dl, wrap.idx);
    assert(ui_has_exact_text(ui, "SQL Trace"));
}

// 3. Inline bar-adjacent SLOWEST pill & EXACT bar/axis horizontal alignment across Cost and Tokens modes
fn test_inline_slowest_pill_and_exact_bar_axis_alignment() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui {};
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };

    var tw = kui_trace_waterfall::new("align-tw").with_now_ms(10600);
    let base = kui_trace_waterfall::root_eid("align-tw");

    // 2 frames to settle measured_width & measured_track_w
    tw_frame(tw, ui, dl, 1280.0, 760.0);
    tw_frame(tw, ui, dl, 1280.0, 760.0);

    // Axis ticks for min_range_ms=12000 -> nice_time_axis_ms=15000 -> 0s, 3s, 6s, 9s, 12s
    assert(ui_has_exact_text(ui, "0s"));
    assert(ui_has_exact_text(ui, "3s"));
    assert(ui_has_exact_text(ui, "6s"));
    assert(ui_has_exact_text(ui, "9s"));
    assert(ui_has_exact_text(ui, "12s"));

    // Verify full-row hover/selection body spans entire inner width (indent + chevron INSIDE row_btn)
    let card_b = ui.bounds_of(base);
    let draft_row_eid = kui_trace_waterfall::trow_eid(base, "draft_copy");
    let copy_row_eid = kui_trace_waterfall::trow_eid(base, "copy_agent");
    let copy_chev_eid = kui_trace_waterfall::tchev_eid(base, "copy_agent");
    let draft_row_b = ui.bounds_of(draft_row_eid);
    let copy_row_b = ui.bounds_of(copy_row_eid);
    let copy_chev_b = ui.bounds_of(copy_chev_eid);
    assert(abs(draft_row_b.size.width - (card_b.size.width - 2.0)) < 1.5);
    assert(abs(copy_row_b.size.width - (card_b.size.width - 2.0)) < 1.5);
    // Chevron sits INSIDE copy_row_b horizontally
    assert(copy_chev_b.origin.x >= copy_row_b.origin.x);
    assert(copy_chev_b.origin.x + copy_chev_b.size.width <= copy_row_b.origin.x + copy_row_b.size.width);

    // Verify SLOWEST pill is compact (`h(15)`, `text(9.5)`) and lives INSIDE the timeline track!
    let tick_b = ui.bounds_of(kui_trace_waterfall::tick_layer_eid(base));
    assert(tick_b.size.width > 400.0);
    let slow_txt_idx = find_text_node(ui, "SLOWEST");
    assert(slow_txt_idx >= 0);
    let slow_txt = ui.nodes[slow_txt_idx];
    assert(abs(slow_txt.style.text_size - 9.5) < 0.1);
    let slow_pill = ui.nodes[slow_txt.parent];
    assert(abs(slow_pill.layout_bounds.size.height - 15.0) < 0.5);
    // Pill sits inside the timeline track right beside the bar (x >= tick_b.origin.x)
    assert(slow_pill.layout_bounds.origin.x >= tick_b.origin.x);

    // Verify exact mathematical alignment of `draft_copy` (5250..9550 on 15000ms axis) and `plan` (250..2950)
    let draft_bar_idx_cost = find_row_bar_node(ui, draft_row_eid);
    let plan_bar_idx_cost = find_row_bar_node(ui, kui_trace_waterfall::trow_eid(base, "plan"));
    assert(draft_bar_idx_cost >= 0 && plan_bar_idx_cost >= 0);
    let draft_bar_cost = ui.nodes[draft_bar_idx_cost].layout_bounds;
    let plan_bar_cost = ui.nodes[plan_bar_idx_cost].layout_bounds;

    let exp_draft_x = tick_b.origin.x + (5250.0 / 15000.0) * tick_b.size.width;
    let exp_draft_w = (4300.0 / 15000.0) * tick_b.size.width;
    assert(abs(draft_bar_cost.origin.x - exp_draft_x) < 2.0);
    assert(abs(draft_bar_cost.size.width - exp_draft_w) < 2.0);

    let exp_plan_x = tick_b.origin.x + (250.0 / 15000.0) * tick_b.size.width;
    let exp_plan_w = (2700.0 / 15000.0) * tick_b.size.width;
    assert(abs(plan_bar_cost.origin.x - exp_plan_x) < 2.0);
    assert(abs(plan_bar_cost.size.width - exp_plan_w) < 2.0);

    // Verify `pro_pill_indicator` sits over Cost button before switch, and moves to Tokens button after click
    let sw_idx_cost = find_node_by_eid(ui, kui_trace_waterfall::mode_switch_eid(base));
    let cost_b = ui.bounds_of(kui_trace_waterfall::mode_cost_eid(base));
    let tok_b = ui.bounds_of(kui_trace_waterfall::mode_tokens_eid(base));
    let pill_cost_b = ui.nodes[ui.nodes[sw_idx_cost].first_child].layout_bounds;
    assert(abs(pill_cost_b.origin.x - cost_b.origin.x) < 1.5);
    assert(abs(pill_cost_b.size.width - cost_b.size.width) < 1.5);

    // Switch to Tokens mode by clicking `Tokens` button
    click_eid(ui, kui_trace_waterfall::mode_tokens_eid(base));
    tw_frame(tw, ui, dl, 1280.0, 760.0);
    assert(tw.tokens_mode);
    assert(ui_has_text(ui, "7.5k tok")); // draft_copy 5600+1940 = 7540 -> 7.5k tok
    let sw_idx_tok = find_node_by_eid(ui, kui_trace_waterfall::mode_switch_eid(base));
    let pill_tok_b = ui.nodes[ui.nodes[sw_idx_tok].first_child].layout_bounds;
    assert(abs(pill_tok_b.origin.x - tok_b.origin.x) < 1.5);
    assert(abs(pill_tok_b.size.width - tok_b.size.width) < 1.5);

    // Bar position & width MUST remain 100% IDENTICAL between Cost and Tokens modes!
    let draft_bar_idx_tok = find_row_bar_node(ui, draft_row_eid);
    let plan_bar_idx_tok = find_row_bar_node(ui, kui_trace_waterfall::trow_eid(base, "plan"));
    assert(draft_bar_idx_tok >= 0 && plan_bar_idx_tok >= 0);
    let draft_bar_tok = ui.nodes[draft_bar_idx_tok].layout_bounds;
    let plan_bar_tok = ui.nodes[plan_bar_idx_tok].layout_bounds;
    assert(abs(draft_bar_tok.origin.x - draft_bar_cost.origin.x) < 0.5);
    assert(abs(draft_bar_tok.size.width - draft_bar_cost.size.width) < 0.5);
    assert(abs(plan_bar_tok.origin.x - plan_bar_cost.origin.x) < 0.5);
    assert(abs(plan_bar_tok.size.width - plan_bar_cost.size.width) < 0.5);

    // Also verify `Checkout verifier` inferred Stripe artwork (NOT openai)
    let sum = kui_trace_waterfall::compute_summary(tw, true, 0.0);
    assert(sum.rows[6].id == "billing_agent");
    assert(sum.rows[6].artwork_key == "stripe");
}

// 4. Active bar 18px horizontal linear_gradient tip glow, live `now` dot, and folded child mini-marks
fn test_bar_gradient_glow_now_dot_and_folded_marks() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui {};
    ui.reduced_motion = false; // enable live glow & sweep
    var dl = kui_ui::DrawList { .. };

    var tw = kui_trace_waterfall::new("bar-fx-tw")
        .with_collapsed_id("copy_agent")
        .with_now_ms(10800);
    let base = kui_trace_waterfall::root_eid("bar-fx-tw");

    tw_frame(tw, ui, dl, 1280.0, 760.0);
    tw_frame(tw, ui, dl, 1280.0, 760.0);

    // Running spans (`run`, `billing_agent`, `validate`) render 18px horizontal linear_gradient tip glow
    assert(count_row_gradient_tips(ui, kui_trace_waterfall::trow_eid(base, "run")) == 1);
    assert(count_row_gradient_tips(ui, kui_trace_waterfall::trow_eid(base, "validate")) == 1);
    // Finished span (`plan`) has NO running tip glow
    assert(count_row_gradient_tips(ui, kui_trace_waterfall::trow_eid(base, "plan")) == 0);

    // Verify DrawList emitted horizontal gradient quads (`has_gradient == true`)
    var grad_quads: i64 = 0;
    var qi: i64 = 0;
    while qi < dl.quads.len {
        if dl.quads[qi].has_gradient && abs(dl.quads[qi].gradient_angle) < 0.01 {
            grad_quads += 1;
        }
        qi += 1;
    }
    assert(grad_quads >= 3);

    // Verify live `now` cursor line has a 5px top circle dot with card border inside tick_overlay
    let tick_idx = find_node_by_eid(ui, kui_trace_waterfall::tick_layer_eid(base));
    assert(tick_idx >= 0);
    var found_now_dot = false;
    var ch = ui.nodes[tick_idx].first_child;
    while ch >= 0 {
        let nd .= ui.nodes[ch];
        if abs(nd.layout_bounds.size.width - 5.0) < 0.2
            && abs(nd.layout_bounds.size.height - 5.0) < 0.2
            && nd.style.border_widths.top >= 0.9
            && nd.style.corners.top_left > 100.0
        {
            found_now_dot = true;
            break;
        }
        ch = ui.nodes[ch].next_sibling;
    }
    assert(found_now_dot);

    // Folded `copy_agent` embeds 3 child mini-marks and shows `+3` pill, hiding `web_search`
    assert(ui_has_exact_text(ui, "+3"));
    assert(!ui_has_exact_text(ui, "web_search"));
    assert(count_row_folded_marks(ui, kui_trace_waterfall::trow_eid(base, "copy_agent")) == 3);
}

// 5. Span inspector parity: span.model, pro_check_draw in Done badge, conditional empty I/O omission & narrow stack
fn test_inspector_model_check_draw_and_conditional_io() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui {};
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };

    let llm_no_output = kui_trace_waterfall::span_new("gen", "Stream reply", kui_trace_waterfall::TraceSpanKind.Llm, 200)
        .with_status(kui_trace_waterfall::TraceSpanStatus.Running)
        .with_model("claude-opus-4-6")
        .with_tokens(1400, 300)
        .with_cost(0.018)
        .with_input("Summarize quarterly ARR changes.");

    let done_llm = kui_trace_waterfall::span_new("done_llm", "Classify intent", kui_trace_waterfall::TraceSpanKind.Llm, 50)
        .with_end_ms(190)
        .with_model("claude-opus-4-6")
        .with_tokens(300, 80)
        .with_cost(0.0020)
        .with_io("Route ticket #42", "billing_priority");

    let fail_tool = kui_trace_waterfall::span_new("fail_t", "stripe.refund", kui_trace_waterfall::TraceSpanKind.Tool, 220)
        .with_end_ms(950)
        .with_cost(0.0010)
        .with_io("{ \"charge\": \"ch_1\" }", "HTTP 504")
        .with_error("Gateway timeout after 730ms");

    let root = kui_trace_waterfall::span_new("r", "Support router", kui_trace_waterfall::TraceSpanKind.Agent, 0)
        .with_status(kui_trace_waterfall::TraceSpanStatus.Running)
        .with_input("Handle refund escalation")
        .with_children([done_llm, llm_no_output, fail_tool]);

    // Open `gen` (Running LLM with input ONLY, empty output!)
    var tw = kui_trace_waterfall::new("insp-tw")
        .with_root(root)
        .with_now_ms(2400)
        .with_open_id("gen");
    let base = kui_trace_waterfall::root_eid("insp-tw");

    tw_frame(tw, ui, dl, 1280.0, 760.0);
    tw_frame(tw, ui, dl, 1280.0, 760.0);

    // Inspector includes `span.model` ("LLM call · claude-opus-4-6 · ...")
    assert(ui_has_text(ui, "LLM call · claude-opus-4-6 ·"));
    // Shows PROMPT, MUST NOT render empty RESPONSE column!
    assert(ui_has_exact_text(ui, "PROMPT"));
    assert(!ui_has_exact_text(ui, "RESPONSE"));

    // Open `done_llm` (Done LLM with both PROMPT and RESPONSE + pro_check_draw in h(18) Done badge)
    click_eid(ui, kui_trace_waterfall::trow_eid(base, "done_llm"));
    tw_frame(tw, ui, dl, 1280.0, 760.0);
    assert(tw.open_span_id() == "done_llm");
    assert(ui_has_text(ui, "LLM call · claude-opus-4-6 ·"));
    assert(ui_has_exact_text(ui, "PROMPT"));
    assert(ui_has_exact_text(ui, "RESPONSE"));
    assert(ui_has_exact_text(ui, "Done"));
    assert(ui_has_text(ui, "$0.0020"));

    // Verify `pro_check_draw` rendered inside the Done badge (`h(18)`)
    let done_txt_idx = find_text_node(ui, "Done");
    assert(done_txt_idx >= 0);
    let badge_node = ui.nodes[ui.nodes[done_txt_idx].parent];
    assert(abs(badge_node.layout_bounds.size.height - 18.0) < 0.5);
    assert(badge_node.child_count == 2); // pro_check_draw + label!

    // Verify I/O columns sit side-by-side on desktop (y equal, x differs)
    let p_idx = find_text_node(ui, "PROMPT");
    let r_idx = find_text_node(ui, "RESPONSE");
    assert(p_idx >= 0 && r_idx >= 0);
    assert(abs(ui.nodes[p_idx].layout_bounds.origin.y - ui.nodes[r_idx].layout_bounds.origin.y) < 2.0);
    assert(ui.nodes[r_idx].layout_bounds.origin.x > ui.nodes[p_idx].layout_bounds.origin.x + 20.0);

    // Verify I/O columns stack VERTICALLY on narrow mobile width (390px < 560)
    tw_frame(tw, ui, dl, 390.0, 760.0);
    tw_frame(tw, ui, dl, 390.0, 760.0);
    let p_mob = find_text_node(ui, "PROMPT");
    let r_mob = find_text_node(ui, "RESPONSE");
    assert(p_mob >= 0 && r_mob >= 0);
    assert(ui.nodes[r_mob].layout_bounds.origin.y > ui.nodes[p_mob].layout_bounds.origin.y + 10.0);

    // Open failed span and verify error banner & close button
    click_eid(ui, kui_trace_waterfall::trow_eid(base, "fail_t"));
    tw_frame(tw, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "Gateway timeout after 730ms"));
    assert(ui_has_exact_text(ui, "INPUT"));
    assert(ui_has_exact_text(ui, "OUTPUT"));

    click_eid(ui, kui_trace_waterfall::insp_close_eid(base, "fail_t"));
    tw_frame(tw, ui, dl, 1280.0, 760.0);
    assert(!tw.has_open);
    assert(!ui_has_text(ui, "Gateway timeout after 730ms"));
}

// 6. Formatting edge cases (`fmt_ms >= 60s`, `format_span_usd < 0.01`, `format_span_tokens`) & shadow
fn test_formatting_and_chrome_parity() {
    assert(kui_trace_waterfall::fmt_ms(450) == "450ms");
    assert(kui_trace_waterfall::fmt_ms(2700) == "2.7s");
    assert(kui_trace_waterfall::fmt_ms(60000) == "1m 00s");
    assert(kui_trace_waterfall::fmt_ms(65000) == "1m 05s");
    assert(kui_trace_waterfall::fmt_ms(125400) == "2m 05s");

    assert(kui_trace_waterfall::format_span_usd(0.0) == "$0");
    assert(kui_trace_waterfall::format_span_usd(0.002) == "$0.0020");
    assert(kui_trace_waterfall::format_span_usd(0.009) == "$0.0090");
    assert(kui_trace_waterfall::fmt_usd_mc(20) == "$0.0020");
    assert(kui_trace_waterfall::format_span_usd(0.052) == "$0.052");
    assert(kui_trace_waterfall::format_span_usd(0.175) == "$0.175");
    assert(kui_trace_waterfall::format_span_usd(0.50) == "$0.5");
    assert(kui_trace_waterfall::format_span_usd(1.25) == "$1.25");

    assert(kui_trace_waterfall::format_span_tokens(820) == "820");
    assert(kui_trace_waterfall::format_span_tokens(1000) == "1k");
    assert(kui_trace_waterfall::format_span_tokens(19240) == "19.2k");
    assert(kui_trace_waterfall::format_span_tokens(125600) == "126k");

    // Verify `pro_card_shadow(p.dark)` applied in BOTH light and dark themes
    var ui = kui_ui::Ui {};
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };
    var tw = kui_trace_waterfall::new("shadow-tw").with_now_ms(10500);
    let base = kui_trace_waterfall::root_eid("shadow-tw");

    kui::theme_global_mut().mode = kui::ThemeMode.Light;
    kui::sync_theme_to_ui(ui);
    tw_frame(tw, ui, dl, 1280.0, 760.0);
    let light_root = ui.nodes[find_node_by_eid(ui, base)];
    assert(light_root.style.has_shadow);
    assert(light_root.style.role == kgpui::Role.Region);

    kui::theme_global_mut().mode = kui::ThemeMode.Dark;
    kui::sync_theme_to_ui(ui);
    tw_frame(tw, ui, dl, 1280.0, 760.0);
    let dark_root = ui.nodes[find_node_by_eid(ui, base)];
    assert(dark_root.style.has_shadow);
    assert(dark_root.style.shadow.opacity > light_root.style.shadow.opacity);

    kui::theme_global_mut().mode = kui::ThemeMode.Light;
    kui::sync_theme_to_ui(ui);
}

// 7. Full keyboard navigation (`Up`/`Down`/`Home`/`End`/`Left`/`Right`/`Return`/`Space`/`Escape`) & ARIA
fn test_keyboard_navigation_events_and_aria() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui {};
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };

    var tw = kui_trace_waterfall::new("kb-tw").with_now_ms(10500);
    let base = kui_trace_waterfall::root_eid("kb-tw");

    tw_frame(tw, ui, dl, 1280.0, 760.0);
    tw_frame(tw, ui, dl, 1280.0, 760.0);

    // Check root ARIA Region & row ARIA label/focus_ring
    let r_node_idx = find_node_by_eid(ui, base);
    assert(r_node_idx >= 0);
    assert(ui.nodes[r_node_idx].style.role == kgpui::Role.Region);
    assert(node_aria_str(ui, r_node_idx) == "Trace");

    let plan_row_idx = find_node_by_eid(ui, kui_trace_waterfall::trow_eid(base, "plan"));
    assert(plan_row_idx >= 0);
    assert(ui.nodes[plan_row_idx].style.has_focus_ring);
    assert(str_contains(node_aria_str(ui, plan_row_idx), "Plan launch sequence"));
    assert(str_contains(node_aria_str(ui, plan_row_idx), "LLM call"));

    // Focus first row (`run`, vis_idx 0)
    ui.set_focus(kui_trace_waterfall::trow_eid(base, "run"), true);

    // `Down` -> moves to row 1 (`plan`), `Down` -> row 2 (`copy_agent`)
    press_key(ui, "Down");
    tw_frame(tw, ui, dl, 1280.0, 760.0);
    assert(tw.focused_row == 1);

    press_key(ui, "Down");
    tw_frame(tw, ui, dl, 1280.0, 760.0);
    assert(tw.focused_row == 2); // `copy_agent` (has children, unfolded)

    // `Left` on expanded `copy_agent` folds its branch!
    press_key(ui, "Left");
    tw_frame(tw, ui, dl, 1280.0, 760.0);
    assert(tw.is_collapsed("copy_agent"));
    assert(!ui_has_exact_text(ui, "web_search"));
    let evs1 = tw.take_events();
    assert(evs1.len == 1);

    // `Right` on folded `copy_agent` unfolds its branch!
    press_key(ui, "Right");
    tw_frame(tw, ui, dl, 1280.0, 760.0);
    assert(!tw.is_collapsed("copy_agent"));
    assert(ui_has_exact_text(ui, "web_search"));

    // `Right` on expanded `copy_agent` steps into its first child (row 3 `search`)!
    press_key(ui, "Right");
    tw_frame(tw, ui, dl, 1280.0, 760.0);
    assert(tw.focused_row == 3);

    // `Left` on leaf `search` jumps focus back up to parent `copy_agent` (row 2)!
    press_key(ui, "Left");
    tw_frame(tw, ui, dl, 1280.0, 760.0);
    assert(tw.focused_row == 2);

    // `End` jumps to last visible row (row 10 `validate`), `Home` returns to row 0 (`run`)
    press_key(ui, "End");
    tw_frame(tw, ui, dl, 1280.0, 760.0);
    assert(tw.focused_row == 10);

    press_key(ui, "Home");
    tw_frame(tw, ui, dl, 1280.0, 760.0);
    assert(tw.focused_row == 0);

    // `Down` -> row 1 (`plan`), `Return` opens inspector (`aria_expanded == true`)
    press_key(ui, "Down");
    tw_frame(tw, ui, dl, 1280.0, 760.0);
    assert(tw.focused_row == 1);

    press_key(ui, "Return");
    tw_frame(tw, ui, dl, 1280.0, 760.0);
    assert(tw.has_open && tw.open_span_id() == "plan");
    let open_plan_idx = find_node_by_eid(ui, kui_trace_waterfall::trow_eid(base, "plan"));
    assert(ui.nodes[open_plan_idx].style.expanded);

    // `Escape` closes inspector!
    press_key(ui, "Escape");
    tw_frame(tw, ui, dl, 1280.0, 760.0);
    assert(!tw.has_open);
    let closed_plan_idx = find_node_by_eid(ui, kui_trace_waterfall::trow_eid(base, "plan"));
    assert(!ui.nodes[closed_plan_idx].style.expanded);

    // `Up` returns to row 0 (`run`), `Space` opens root inspector (input only, no SUMMARY!)
    press_key(ui, "Up");
    tw_frame(tw, ui, dl, 1280.0, 760.0);
    assert(tw.focused_row == 0);

    press_key(ui, "Space");
    tw_frame(tw, ui, dl, 1280.0, 760.0);
    assert(tw.has_open && tw.open_span_id() == "run");
    assert(ui_has_exact_text(ui, "TASK"));
    assert(!ui_has_exact_text(ui, "SUMMARY"));
}

// 8. Motion, live `now_ms` cycling (`10400..12200`), hover dimming + bar swell, `pro_fold`, & reduced motion
fn test_motion_hover_dimming_fold_and_reduced_motion() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui {};
    ui.reduced_motion = false;
    var dl = kui_ui::DrawList { .. };

    var tw = kui_trace_waterfall::new("motion-tw");
    let base = kui_trace_waterfall::root_eid("motion-tw");

    // Frame at t=100.0 -> elapsed=0 -> now_ms = 10400
    tw_frame(tw, ui, dl, 1280.0, 760.0);
    assert(kui_trace_waterfall::effective_now_ms(tw, 0.0, false) == 10400);
    // At elapsed = 3.5s -> 3.5 * 420 = 1470 (< 1800) -> 11870 (proves range extends past old 12000 cap!)
    let mid_ms = kui_trace_waterfall::effective_now_ms(tw, 3.5, false);
    assert(mid_ms == 11870);
    // At elapsed = 4.0s -> 4.0 * 420 = 1680 -> 12080 (in 12000..12200!)
    let hi_ms = kui_trace_waterfall::effective_now_ms(tw, 4.0, false);
    assert(hi_ms == 12080 && hi_ms < 12200);
    // Under reduced motion, stays steady at base_now_ms (10400)
    assert(kui_trace_waterfall::effective_now_ms(tw, 4.0, true) == 10400);

    // Settle layout
    tw_frame(tw, ui, dl, 1280.0, 760.0);

    // Measure `draft_copy` bar height at rest (14.0px) vs hovered (swells toward 15.5px = +1.5px)
    let draft_eid = kui_trace_waterfall::trow_eid(base, "draft_copy");
    let plan_eid = kui_trace_waterfall::trow_eid(base, "plan");
    let rest_h = ui.nodes[find_row_bar_node(ui, draft_eid)].layout_bounds.size.height;
    let plan_rest_alpha = ui.nodes[find_row_bar_node(ui, plan_eid)].style.border_color.a;
    assert(abs(rest_h - 14.0) < 0.2);

    // Hover `draft_copy` and advance clock 0.35s for `0.20s` hover spring to settle
    hover_eid(ui, draft_eid);
    tw_frame(tw, ui, dl, 1280.0, 760.0);
    kui_ui::set_test_clock(true, 100.35);
    hover_eid(ui, draft_eid);
    tw_frame(tw, ui, dl, 1280.0, 760.0);

    let hov_h = ui.nodes[find_row_bar_node(ui, draft_eid)].layout_bounds.size.height;
    let plan_dim_alpha = ui.nodes[find_row_bar_node(ui, plan_eid)].style.border_color.a;
    assert(hov_h > rest_h + 1.0); // swelled by +1.5px!
    assert(plan_dim_alpha < plan_rest_alpha * 0.85); // non-hovered row dimmed by `row_dim` (~0.72)!

    // Click chevron on `copy_agent` under normal motion -> mid-fold `pro_fold` keeps children clipped during 0.24s exit
    click_eid(ui, kui_trace_waterfall::tchev_eid(base, "copy_agent"));
    tw_frame(tw, ui, dl, 1280.0, 760.0);
    kui_ui::set_test_clock(true, 100.43); // 0.08s into 0.24s fold
    tw_frame(tw, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);
    // Advance past 0.24s -> branch fully folded and unmounted
    kui_ui::set_test_clock(true, 100.90);
    tw_frame(tw, ui, dl, 1280.0, 760.0);
    assert(!ui_has_exact_text(ui, "web_search"));

    // Verify `kui::disabled_motion()` (global theme reduced_motion) ALSO forces reduced motion
    kui::theme_global_mut().reduced_motion = true;
    defer { kui::theme_global_mut().reduced_motion = false; };
    click_eid(ui, kui_trace_waterfall::tchev_eid(base, "copy_agent"));
    tw_frame(tw, ui, dl, 1280.0, 760.0);
    assert(ui_has_exact_text(ui, "web_search"));
}

// 9. Loading skeleton & empty states (desktop & mobile, zero horizontal overflow)
fn test_loading_and_empty_states() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui {};
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };

    // Loading state
    var tw_load = kui_trace_waterfall::new("load-tw").with_loading(true);
    tw_frame(tw_load, ui, dl, 1280.0, 760.0);
    assert(!ui_has_text(ui, "Orchestrator"));
    assert_no_horizontal_overflow(ui, 1280.0);
    // Loading state on narrow mobile
    tw_frame(tw_load, ui, dl, 390.0, 760.0, 16.0);
    tw_frame(tw_load, ui, dl, 390.0, 760.0, 16.0);
    assert_no_horizontal_overflow(ui, 390.0);

    // Empty state (EN & ZH)
    var tw_empty = kui_trace_waterfall::new("empty-tw").with_empty(true);
    tw_frame(tw_empty, ui, dl, 1280.0, 760.0);
    assert(ui_has_exact_text(ui, "No trace spans recorded"));
    assert(ui_has_exact_text(ui, "Trace"));
    assert_no_horizontal_overflow(ui, 1280.0);

    ui.chinese = true;
    tw_frame(tw_empty, ui, dl, 390.0, 760.0, 16.0);
    assert(ui_has_exact_text(ui, "暂无执行调用跨度"));
    assert(ui_has_exact_text(ui, "调用链路追踪"));
    assert_no_horizontal_overflow(ui, 390.0);
}

// 10. Responsive Desktop (1280x760), Mobile (390x760 < 560 stack & 3x2 stats, < 360 hide_detail), EN & ZH
fn test_responsive_desktop_mobile_and_localization() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui {};
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };

    var tw = kui_trace_waterfall::new("resp-tw").with_now_ms(10700);

    // Desktop 1280x760 (with 44px AffectProStage padding)
    tw_frame(tw, ui, dl, 1280.0, 760.0, 44.0);
    tw_frame(tw, ui, dl, 1280.0, 760.0, 44.0);
    assert(ui_has_exact_text(ui, "SPAN"));
    assert(ui_has_exact_text(ui, "DURATION"));
    assert(ui_has_exact_text(ui, "ERRORS"));
    assert(ui_has_text(ui, "Claude Opus 4.6"));
    // All 6 stats on a single row (same Y)
    let dur_desk = ui.nodes[find_text_node(ui, "DURATION")].layout_bounds;
    let err_desk = ui.nodes[find_text_node(ui, "ERRORS")].layout_bounds;
    assert(abs(dur_desk.origin.y - err_desk.origin.y) < 2.0);
    assert_no_horizontal_overflow(ui, 1280.0);

    // Mobile 390x760 with 16px side padding -> card width = 358px (< 560 is_stack AND < 360 hide_detail!)
    tw_frame(tw, ui, dl, 390.0, 760.0, 16.0);
    tw_frame(tw, ui, dl, 390.0, 760.0, 16.0);
    // Mobile stack hides `"SPAN"` header and hides inline detail (`Claude Opus 4.6`) when < 360px!
    assert(!ui_has_exact_text(ui, "SPAN"));
    assert(!ui_has_exact_text(ui, "Claude Opus 4.6"));
    // 3x2 stats wrap: row 1 (`DURATION`, `COST`, `TOKENS`) above row 2 (`LLM CALLS`, `TOOL CALLS`, `ERRORS`)
    let dur_mob = ui.nodes[find_text_node(ui, "DURATION")].layout_bounds;
    let tok_mob = ui.nodes[find_text_node(ui, "TOKENS")].layout_bounds;
    let llm_mob = ui.nodes[find_text_node(ui, "LLM CALLS")].layout_bounds;
    let err_mob = ui.nodes[find_text_node(ui, "ERRORS")].layout_bounds;
    assert(abs(dur_mob.origin.y - tok_mob.origin.y) < 2.0);
    assert(abs(llm_mob.origin.y - err_mob.origin.y) < 2.0);
    assert(llm_mob.origin.y > dur_mob.origin.y + 20.0);
    assert(ui_has_exact_text(ui, "SLOWEST"));
    assert_no_horizontal_overflow(ui, 390.0);

    // Mid-narrow 370px (360 <= width < 560: is_stack && !hide_detail) shows detail with zero overflow!
    tw_frame(tw, ui, dl, 370.0, 760.0, 0.0);
    tw_frame(tw, ui, dl, 370.0, 760.0, 0.0);
    assert(!ui_has_exact_text(ui, "SPAN"));
    assert(ui_has_text(ui, "Claude Opus 4.6"));
    assert_no_horizontal_overflow(ui, 370.0);

    // Folding a branch while its child inspector is open auto-closes inspector & emits both events!
    tw.clear_events();
    tw_frame(tw, ui, dl, 1280.0, 760.0, 44.0);
    let base_r = kui_trace_waterfall::root_eid("resp-tw");
    click_eid(ui, kui_trace_waterfall::trow_eid(base_r, "draft_copy"));
    tw_frame(tw, ui, dl, 1280.0, 760.0, 44.0);
    assert(tw.open_span_id() == "draft_copy");
    tw.clear_events();
    click_eid(ui, kui_trace_waterfall::tchev_eid(base_r, "copy_agent"));
    tw_frame(tw, ui, dl, 1280.0, 760.0, 44.0);
    assert(!tw.has_open);
    assert(tw.is_collapsed("copy_agent"));
    let fold_evs = tw.take_events();
    assert(fold_evs.len == 2); // OpenChanged(false) + CollapsedChanged(["copy_agent"])

    // Chinese localization on default trace
    ui.chinese = true;
    tw_frame(tw, ui, dl, 1280.0, 760.0, 44.0);
    assert(ui_has_exact_text(ui, "调用链路追踪"));
    assert(ui_has_exact_text(ui, "主控编排器"));
    assert(ui_has_exact_text(ui, "调用阶段"));
    assert(ui_has_exact_text(ui, "费用"));
    assert(ui_has_exact_text(ui, "实时"));
    assert_no_horizontal_overflow(ui, 1280.0);

    // Unfold `copy_agent` under ZH and confirm `"最慢"` appears
    click_eid(ui, kui_trace_waterfall::tchev_eid(base_r, "copy_agent"));
    tw_frame(tw, ui, dl, 1280.0, 760.0, 44.0);
    assert(ui_has_exact_text(ui, "最慢"));
    assert_no_horizontal_overflow(ui, 1280.0);
}

// 11. Demo session isolation (`previews[16]` + `begin_demo`)
fn test_demo_session_isolation() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var ui_a = kui_ui::Ui {};
    ui_a.reduced_motion = true;
    ui_a.preview_slot = 1;
    var dl_a = kui_ui::DrawList { .. };

    var ui_b = kui_ui::Ui {};
    ui_b.reduced_motion = true;
    ui_b.preview_slot = 2;
    var dl_b = kui_ui::DrawList { .. };

    tw_demo_frame(ui_a, dl_a, 1280.0, 760.0);
    tw_demo_frame(ui_b, dl_b, 1280.0, 760.0);

    // Mutate session A (switch to Tokens mode & fold `copy_agent`)
    let base_a = kui_trace_waterfall::root_eid("trace-waterfall-1");
    click_eid(ui_a, kui_trace_waterfall::mode_tokens_eid(base_a));
    tw_demo_frame(ui_a, dl_a, 1280.0, 760.0);
    click_eid(ui_a, kui_trace_waterfall::tchev_eid(base_a, "copy_agent"));
    tw_demo_frame(ui_a, dl_a, 1280.0, 760.0);
    assert(ui_has_text(ui_a, "tok"));
    assert(!ui_has_exact_text(ui_a, "web_search"));

    // Session B remains completely isolated (Cost mode & `web_search` still expanded!)
    tw_demo_frame(ui_b, dl_b, 1280.0, 760.0);
    assert(!ui_has_text(ui_b, "tok"));
    assert(ui_has_exact_text(ui_b, "web_search"));
    assert(ui_has_text(ui_b, "$0.175"));
}

fn main() {
    test_rust_unit_trace_summary_marks_slowest_call_and_embeds_folded_child_marks();
    test_custom_dynamic_trace_tree_stats_and_slowest();
    test_inline_slowest_pill_and_exact_bar_axis_alignment();
    test_bar_gradient_glow_now_dot_and_folded_marks();
    test_inspector_model_check_draw_and_conditional_io();
    test_formatting_and_chrome_parity();
    test_keyboard_navigation_events_and_aria();
    test_motion_hover_dimming_fold_and_reduced_motion();
    test_loading_and_empty_states();
    test_responsive_desktop_mobile_and_localization();
    test_demo_session_isolation();
    print("trace_waterfall_test: ALL 11 TESTS PASSED\n");
}
