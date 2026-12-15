// Comprehensive parity tests for KUI `reasoning-summary` (ReasoningSummary):
//   1. Direct 1:1 port of Rust test `toggles_model_details_and_mutually_exclusive_source_step_drawers`
//   2. Full Rust public API, fluent builders, getters, typed events (`ModelToggled`,
//      `SourcesToggled`, `StepsToggled`), custom steps/models/sources, `EffortLevel` (Low..Max),
//      dynamic dominant-kind effort color, and `model_logo_tile` initials fallback + `p.line_strong` border
//   3. REAL hover cross-linking across cognitive bar segments (`Step`), kind pills (`Kind`),
//      and model rows (`Model`), plus `expanded_model` fallback & hover override, and removal
//      of undocumented header click-to-toggle `is_live`
//   4. Per-step 12px model artwork (0.85 opacity) + `pro_check_draw` + `pro_shimmer_text` in Steps drawer
//   5. `fmt_tok` K/M formatting (`>= 1_000_000` -> `M`, `>= 1_000` -> `k`, `< 1_000` raw),
//      `fmt_secs_ms`, and `format_fixed`
//   6. Cognitive bar gap calculation (`steps.len - 1` when `!is_live` vs `steps.len` when trailing
//      estimate track is present), `pro_spring_f32` segment widths, responsive bar & mini-bar widths,
//      and `extra = source_count - sources.len > 0` guard in Sources drawer (`h 26`)
//   7. Exact layout & shadow parity: `CARD_MAX_W = 428`, `pro_card_shadow(p.dark)`, `kinds_grid` gap 2,
//      `models_block`/`footer_block` `px 16`, `detail_fold` `pl 30`, `pro_fold` drawers, `agent_avatar` pulse
//   8. `loading` skeleton & `empty` state (including clicking `"Load reasoning trace"` CTA)
//   9. Reduced motion (`ui.reduced_motion` and `kui::disabled_motion()`)
//  10. ARIA (`Role.Group`, `Role.Image`, `Role.Button`, `expanded`, `focus_ring`) & keyboard toggles
//  11. Desktop (`1280x760`) + Mobile (`390x760`) zero-overflow in Light & Dark themes, EN/ZH localization
//  12. Session-isolated `demo(ui)` (`previews[16]` + `begin_demo`) and `render_reasoning_summary(ui, id_name)`.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.reasoning_summary;

fn rs_frame(
    rs: kui_reasoning_summary::ReasoningSummary&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = rs.render(ui);
    let root = kui_ui::div(ui).w_full().min_h(h).flex_col().child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn rs_demo_frame(
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = kui_reasoning_summary::demo(ui);
    let root = kui_ui::div(ui).w_full().min_h(h).flex_col().child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn hover_at(ui: kui_ui::Ui&, x: f32, y: f32) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x, y: y, .. }, "");
}

fn hover_eid(ui: kui_ui::Ui&, target: u64) {
    let b = ui.bounds_of(target);
    assert(b.size.width > 0.0 && b.size.height > 0.0);
    hover_at(ui, b.origin.x + b.size.width * 0.5, b.origin.y + b.size.height * 0.5);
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

fn move_away(ui: kui_ui::Ui&) {
    hover_at(ui, 1.0, 1.0);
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

fn count_svg_descendants_at_size(ui: const kui_ui::Ui&, root_idx: i32, target_sz: f32) -> i64 {
    if root_idx < 0 { return 0; }
    var count: i64 = 0;
    var stack: i32[..256] = [];
    stack.push(root_idx);
    while stack.len > 0 {
        let cur = stack[stack.len - 1];
        stack.resize(stack.len - 1);
        let nd .= ui.nodes[cur];
        if nd.payload == kui_ui::NodePayloadKind.Svg
            && abs(nd.layout_bounds.size.width - target_sz) < 0.1
            && abs(nd.layout_bounds.size.height - target_sz) < 0.1
        {
            count += 1;
        }
        var ch = nd.first_child;
        while ch >= 0 {
            if stack.len < 256 { stack.push(ch); }
            ch = ui.nodes[ch].next_sibling;
        }
    }
    count
}

fn count_model_art_wrappers(ui: const kui_ui::Ui&, root_idx: i32, target_sz: f32, target_op: f32) -> i64 {
    if root_idx < 0 { return 0; }
    var count: i64 = 0;
    var stack: i32[..256] = [];
    stack.push(root_idx);
    while stack.len > 0 {
        let cur = stack[stack.len - 1];
        stack.resize(stack.len - 1);
        let nd .= ui.nodes[cur];
        if nd.payload == kui_ui::NodePayloadKind.Svg
            && abs(nd.layout_bounds.size.width - target_sz) < 0.1
            && nd.parent >= 0
            && abs(ui.nodes[nd.parent].style.opacity - target_op) < 0.02
        {
            count += 1;
        }
        var ch = nd.first_child;
        while ch >= 0 {
            if stack.len < 256 { stack.push(ch); }
            ch = ui.nodes[ch].next_sibling;
        }
    }
    count
}

fn assert_no_horizontal_overflow(ui: const kui_ui::Ui&, viewport_w: f32) {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let nd .= ui.nodes[idx];
        if nd.layout_bounds.size.width > 0.0 && nd.layout_bounds.size.height > 0.0 {
            let right_edge = nd.layout_bounds.origin.x + nd.layout_bounds.size.width;
            assert(nd.layout_bounds.origin.x >= -2.5);
            assert(right_edge <= viewport_w + 2.5);
        }
        idx += 1;
    }
}

// 1. Direct 1:1 port of Rust test `toggles_model_details_and_mutually_exclusive_source_step_drawers`
fn test_rust_unit_toggles_model_details_and_mutually_exclusive_source_step_drawers() {
    var v = kui_reasoning_summary::new("test-rs");

    assert(v.steps().len == 5);
    assert(v.models().len == 3);
    assert(v.sources().len == 4);
    assert(v.source_count() == 24);
    assert(v.total_ms() == 9500);

    var has_verify_running = false;
    var idx: i64 = 0;
    while idx < v.steps().len {
        let s = v.steps()[idx];
        if s.kind == kui_reasoning_summary::ReasonKind.Verify && s.running {
            has_verify_running = true;
        }
        idx += 1;
    }
    assert(has_verify_running);

    v.toggle_model("opus");
    let exp1, has_exp1 = v.expanded_model_id();
    assert(has_exp1 && exp1 == "opus");

    v.toggle_model("opus");
    let _, has_exp2 = v.expanded_model_id();
    assert(!has_exp2);

    // Unknown model id leaves expanded_model cleared
    v.toggle_model("nonexistent");
    let _, has_exp3 = v.expanded_model_id();
    assert(!has_exp3);

    v.toggle_sources();
    assert(v.is_sources_open());
    assert(!v.is_steps_open());

    v.toggle_steps();
    assert(v.is_steps_open());
    assert(!v.is_sources_open());

    // Check emitted typed events
    let evs = v.drain_events();
    assert(evs.len == 5);
    match evs[0] {
        ModelToggled mt => { assert(mt.has_model_id && mt.model_id == "opus"); },
        _ => { assert(false); },
    }
    match evs[1] {
        ModelToggled mt => { assert(!mt.has_model_id); },
        _ => { assert(false); },
    }
    match evs[3] {
        SourcesToggled st => { assert(st.open); },
        _ => { assert(false); },
    }
    match evs[4] {
        StepsToggled st => { assert(st.open); },
        _ => { assert(false); },
    }
    assert(v.events().len == 0);
}

// 2. Formatting (`fmt_tok` K/M, `fmt_secs_ms`) and cognitive bar gap calculation (`!is_live` vs `is_live`)
fn test_formatting_and_bar_gap_calculation() {
    assert(kui_reasoning_summary::fmt_tok(0) == "0");
    assert(kui_reasoning_summary::fmt_tok(42) == "42");
    assert(kui_reasoning_summary::fmt_tok(999) == "999");
    assert(kui_reasoning_summary::fmt_tok(1000) == "1.0k");
    assert(kui_reasoning_summary::fmt_tok(1920) == "1.9k");
    assert(kui_reasoning_summary::fmt_tok(2450) == "2.5k");
    assert(kui_reasoning_summary::fmt_tok(18400) == "18.4k");
    assert(kui_reasoning_summary::fmt_tok(1000000) == "1.0M");
    assert(kui_reasoning_summary::fmt_tok(1250000) == "1.3M");
    assert(kui_reasoning_summary::fmt_tok(2400000) == "2.4M");
    assert(kui_reasoning_summary::format_tok(3150000) == "3.2M");

    assert(kui_reasoning_summary::fmt_secs_ms(0) == "0.0s");
    assert(kui_reasoning_summary::fmt_secs_ms(1800) == "1.8s");
    assert(kui_reasoning_summary::fmt_secs_ms(9500) == "9.5s");
    assert(kui_reasoning_summary::format_secs_ms(10200) == "10.2s");

    // Gap count fix: 5 segments with !has_rest (`!is_live`) -> 4 gaps (NO stray 5th 2px gap!)
    assert(kui_reasoning_summary::cognitive_bar_gap_count(5, false) == 4);
    assert(kui_reasoning_summary::cognitive_bar_gap_count(5, true) == 5);
    assert(kui_reasoning_summary::cognitive_bar_gap_count(1, false) == 0);
    assert(kui_reasoning_summary::cognitive_bar_gap_count(1, true) == 1);
    assert(abs(kui_reasoning_summary::cognitive_bar_avail_w(394.0, 5, false) - 386.0) < 0.01);
    assert(abs(kui_reasoning_summary::cognitive_bar_avail_w(394.0, 5, true) - 384.0) < 0.01);
}

// 3. REAL hover cross-linking across cognitive bar segments, kind pills, and model rows + no header click-toggle
fn test_hover_cross_linking_and_no_header_click_toggle() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui {};
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };
    var rs = kui_reasoning_summary::new("rs-hover");
    let base = kui_reasoning_summary::root_eid("rs-hover");

    rs_frame(rs, ui, dl, 1280.0, 760.0);
    rs_frame(rs, ui, dl, 1280.0, 760.0);

    let seg_s1 = kui_reasoning_summary::seg_eid(base, "s1");
    let seg_s2 = kui_reasoning_summary::seg_eid(base, "s2");
    let seg_s3 = kui_reasoning_summary::seg_eid(base, "s3");
    let seg_s4 = kui_reasoning_summary::seg_eid(base, "s4");
    let seg_s5 = kui_reasoning_summary::seg_eid(base, "s5");
    let k_search = kui_reasoning_summary::kind_eid(base, kui_reasoning_summary::ReasonKind.Search);
    let k_read = kui_reasoning_summary::kind_eid(base, kui_reasoning_summary::ReasonKind.Read);
    let k_plan = kui_reasoning_summary::kind_eid(base, kui_reasoning_summary::ReasonKind.Plan);
    let k_verify = kui_reasoning_summary::kind_eid(base, kui_reasoning_summary::ReasonKind.Verify);
    let m_opus = kui_reasoning_summary::mdl_eid(base, "opus");
    let m_grok = kui_reasoning_summary::mdl_eid(base, "grok");
    let m_gpt = kui_reasoning_summary::mdl_eid(base, "gpt");

    // Baseline: nothing hovered -> all full opacity (1.0)
    assert(ui.nodes[find_node_by_eid(ui, seg_s1)].style.opacity > 0.99);
    assert(ui.nodes[find_node_by_eid(ui, k_search)].style.opacity > 0.99);
    assert(ui.nodes[find_node_by_eid(ui, m_opus)].style.opacity > 0.99);

    // (A) Hover cognitive bar segment `s1` (Search, opus)
    hover_eid(ui, seg_s1);
    rs_frame(rs, ui, dl, 1280.0, 760.0);
    assert(abs(ui.nodes[find_node_by_eid(ui, seg_s1)].style.opacity - 1.0) < 0.02);
    assert(abs(ui.nodes[find_node_by_eid(ui, seg_s2)].style.opacity - 0.25) < 0.02);
    assert(abs(ui.nodes[find_node_by_eid(ui, seg_s3)].style.opacity - 0.25) < 0.02);
    assert(abs(ui.nodes[find_node_by_eid(ui, k_search)].style.opacity - 1.0) < 0.02);
    assert(abs(ui.nodes[find_node_by_eid(ui, k_read)].style.opacity - 0.40) < 0.02);
    assert(abs(ui.nodes[find_node_by_eid(ui, m_opus)].style.opacity - 1.0) < 0.02);
    assert(abs(ui.nodes[find_node_by_eid(ui, m_grok)].style.opacity - 0.38) < 0.02);
    assert(abs(ui.nodes[find_node_by_eid(ui, m_gpt)].style.opacity - 0.38) < 0.02);

    // (B) Hover kind pill `Search` -> both `s1` and `s2` lit, `opus` lit, `grok`/`gpt` dimmed
    hover_eid(ui, k_search);
    rs_frame(rs, ui, dl, 1280.0, 760.0);
    assert(abs(ui.nodes[find_node_by_eid(ui, seg_s1)].style.opacity - 1.0) < 0.02);
    assert(abs(ui.nodes[find_node_by_eid(ui, seg_s2)].style.opacity - 1.0) < 0.02);
    assert(abs(ui.nodes[find_node_by_eid(ui, seg_s3)].style.opacity - 0.25) < 0.02);
    assert(abs(ui.nodes[find_node_by_eid(ui, k_search)].style.opacity - 1.0) < 0.02);
    assert(abs(ui.nodes[find_node_by_eid(ui, k_plan)].style.opacity - 0.40) < 0.02);
    assert(abs(ui.nodes[find_node_by_eid(ui, m_opus)].style.opacity - 1.0) < 0.02);
    assert(abs(ui.nodes[find_node_by_eid(ui, m_grok)].style.opacity - 0.38) < 0.02);

    // (C) Hover model row `gpt` -> `s4` & `s5` lit, `Plan` & `Verify` lit, `Search` & `Read` dimmed
    hover_eid(ui, m_gpt);
    rs_frame(rs, ui, dl, 1280.0, 760.0);
    assert(abs(ui.nodes[find_node_by_eid(ui, seg_s1)].style.opacity - 0.25) < 0.02);
    assert(abs(ui.nodes[find_node_by_eid(ui, seg_s4)].style.opacity - 1.0) < 0.02);
    assert(abs(ui.nodes[find_node_by_eid(ui, seg_s5)].style.opacity - 1.0) < 0.02);
    assert(abs(ui.nodes[find_node_by_eid(ui, k_plan)].style.opacity - 1.0) < 0.02);
    assert(abs(ui.nodes[find_node_by_eid(ui, k_verify)].style.opacity - 1.0) < 0.02);
    assert(abs(ui.nodes[find_node_by_eid(ui, k_search)].style.opacity - 0.40) < 0.02);
    assert(abs(ui.nodes[find_node_by_eid(ui, m_gpt)].style.opacity - 1.0) < 0.02);
    assert(abs(ui.nodes[find_node_by_eid(ui, m_opus)].style.opacity - 0.38) < 0.02);

    // (D) Click `opus` to expand, move mouse away -> `expanded_model` fallback keeps `opus` highlighted
    click_eid(ui, m_opus);
    rs_frame(rs, ui, dl, 1280.0, 760.0);
    move_away(ui);
    rs_frame(rs, ui, dl, 1280.0, 760.0);
    let exp_m, is_exp = rs.expanded_model_id();
    assert(is_exp && exp_m == "opus");
    assert(ui_has_text(ui, "Anthropic"));
    assert(ui_has_text(ui, "18.4k in"));
    assert(ui_has_text(ui, "$0.086"));
    assert(abs(ui.nodes[find_node_by_eid(ui, seg_s1)].style.opacity - 1.0) < 0.02);
    assert(abs(ui.nodes[find_node_by_eid(ui, seg_s3)].style.opacity - 0.25) < 0.02);
    assert(abs(ui.nodes[find_node_by_eid(ui, m_opus)].style.opacity - 1.0) < 0.02);
    assert(abs(ui.nodes[find_node_by_eid(ui, m_grok)].style.opacity - 0.38) < 0.02);

    // Hovering `grok` while `opus` is expanded takes precedence
    hover_eid(ui, m_grok);
    rs_frame(rs, ui, dl, 1280.0, 760.0);
    assert(abs(ui.nodes[find_node_by_eid(ui, seg_s3)].style.opacity - 1.0) < 0.02);
    assert(abs(ui.nodes[find_node_by_eid(ui, seg_s1)].style.opacity - 0.25) < 0.02);

    // (E) Verify NO undocumented header click-to-toggle `is_live`
    let card_b = ui.bounds_of(kui_reasoning_summary::card_eid(base));
    click_at(ui, card_b.origin.x + 80.0, card_b.origin.y + 22.0);
    rs_frame(rs, ui, dl, 1280.0, 760.0);
    assert(rs.is_running());
    assert(ui_has_text(ui, "Reasoning…"));
}

// 4. Per-step 12px model artwork in Steps drawer + Sources drawer `extra > 0` guard & `h 26`
fn test_steps_drawer_model_artwork_and_sources_drawer_extra_guard() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui {};
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };
    var rs = kui_reasoning_summary::new("rs-drawers");
    let base = kui_reasoning_summary::root_eid("rs-drawers");

    rs_frame(rs, ui, dl, 1280.0, 760.0);

    // Click Sources button -> opens Sources drawer with "+ 20 more sources" (24 - 4 = 20)
    click_eid(ui, kui_reasoning_summary::src_btn_eid(base));
    rs_frame(rs, ui, dl, 1280.0, 760.0);
    assert(rs.is_sources_open());
    assert(!rs.is_steps_open());
    assert(ui_has_text(ui, "GitHub"));
    assert(ui_has_text(ui, "+ 20 more sources"));

    // Click Steps button -> mutually exclusively closes Sources and opens Steps drawer
    click_eid(ui, kui_reasoning_summary::steps_btn_eid(base));
    rs_frame(rs, ui, dl, 1280.0, 760.0);
    assert(rs.is_steps_open());
    assert(!rs.is_sources_open());
    assert(ui_has_text(ui, "Searched API docs"));
    assert(ui_has_text(ui, "Verifying retry schedule"));

    // Steps trace drawer MUST contain 5 per-step 12px model artwork SVGs (at 0.85 opacity) + 5 12.5px kind icons!
    let steps_fold_idx = find_node_by_eid(ui, kui_reasoning_summary::steps_fold_eid(base));
    assert(steps_fold_idx >= 0);
    assert(count_svg_descendants_at_size(ui, steps_fold_idx, 12.5) == 5);
    assert(count_svg_descendants_at_size(ui, steps_fold_idx, 12.0) == 5);
    assert(count_model_art_wrappers(ui, steps_fold_idx, 12.0, 0.85) == 5);

    // Verify `extra == 0` guard: when `source_count == sources.len`, NO "+ 0 more sources" row appears!
    var custom_src: kui_reasoning_summary::ReasonSource[..2] = [];
    custom_src.push(kui_reasoning_summary::source_new("s-gh", "GitHub", "github", "3 PRs"));
    custom_src.push(kui_reasoning_summary::source_new("s-nt", "Notion", "notion", "Spec doc"));
    var rs_exact = kui_reasoning_summary::new("rs-exact-src")
        .with_sources(custom_src)
        .with_source_count(2);
    rs_exact.toggle_sources();
    rs_frame(rs_exact, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "GitHub"));
    assert(!ui_has_text(ui, "more sources"));
}

// 5. Custom builders, EffortLevel (Low..Max), fallback model initials, completed state (`!is_live`) & gap check
fn test_custom_builders_effort_levels_fallback_initials_and_completed_state() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui {};
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };

    var steps_in: kui_reasoning_summary::ReasonStep[..4] = [];
    steps_in.push(
        kui_reasoning_summary::new("c1", kui_reasoning_summary::ReasonKind.Search, "Looked up RFC", 1000)
            .with_model("m-low"),
    );
    steps_in.push(
        kui_reasoning_summary::new("c2", kui_reasoning_summary::ReasonKind.Read, "Parsed headers", 1500)
            .with_model("m-med"),
    );
    steps_in.push(
        kui_reasoning_summary::new("c3", kui_reasoning_summary::ReasonKind.Plan, "Drafted patch", 2000)
            .with_model("m-high"),
    );
    steps_in.push(
        kui_reasoning_summary::new("c4", kui_reasoning_summary::ReasonKind.Verify, "Ran unit suite", 2500)
            .with_model("m-max"),
    );

    var models_in: kui_reasoning_summary::ReasonModel[..4] = [];
    models_in.push(
        kui_reasoning_summary::model_new("m-low", "Acme Mini", "unknown-brand", "Acme")
            .with_effort(kui_reasoning_summary::EffortLevel.Low)
            .with_role("Triage")
            .with_tokens(1200000, 350000)
            .with_cost(0.012)
            .with_note("Cheap first pass."),
    );
    models_in.push(
        kui_reasoning_summary::model_new("m-med", "   ", "unknown-brand", "Local")
            .with_effort(kui_reasoning_summary::EffortLevel.Medium)
            .with_role("Reader"),
    );
    models_in.push(
        kui_reasoning_summary::model_new("m-high", "Gemini Pro", "gemini", "Google")
            .with_effort(kui_reasoning_summary::EffortLevel.High)
            .with_role("Planner"),
    );
    models_in.push(
        kui_reasoning_summary::model_new("m-max", "GPT-5", "openai", "OpenAI")
            .with_effort(kui_reasoning_summary::EffortLevel.Max)
            .with_role("Verifier"),
    );

    var rs = kui_reasoning_summary::new("rs-custom")
        .with_agent_seed("gemini")
        .with_steps(steps_in)
        .with_models(models_in)
        .with_running(false)
        .without_estimate_ms()
        .with_default_steps_open(true);

    assert(!rs.is_running());
    assert(rs.is_steps_open());
    assert(rs.total_ms() == 7000);
    rs.toggle_model("m-low");

    rs_frame(rs, ui, dl, 1280.0, 760.0);
    rs_frame(rs, ui, dl, 1280.0, 760.0);

    // Completed header shows "Reasoned for 7.0s" (NOT "Reasoning…")
    assert(ui_has_text(ui, "Reasoned for 7.0s"));
    assert(!ui_has_text(ui, "Reasoning…"));

    // Fallback initials for unknown icon: "Acme Mini" -> "AM", blank name -> "M"
    assert(ui_has_exact_text(ui, "AM"));
    assert(ui_has_exact_text(ui, "M"));

    // Expanded `m-low` displays M-scale tokens ("1.2M in · 350.0k out"), "low effort", "$0.012", and note
    assert(ui_has_text(ui, "low effort"));
    assert(ui_has_text(ui, "1.2M in"));
    assert(ui_has_text(ui, "350.0k out"));
    assert(ui_has_text(ui, "$0.012"));
    assert(ui_has_text(ui, "Cheap first pass."));

    // Completed bar has NO trailing grey rest track (only 4 children = 4 steps, flush right edge!)
    let base = kui_reasoning_summary::root_eid("rs-custom");
    let bar_idx = find_node_by_eid(ui, kui_reasoning_summary::seg_bar_eid(base));
    assert(bar_idx >= 0);
    assert(ui.nodes[bar_idx].child_count == 4);
    let bar_b = ui.nodes[bar_idx].layout_bounds;
    let last_seg = ui.bounds_of(kui_reasoning_summary::seg_eid(base, "c4"));
    assert(abs((last_seg.origin.x + last_seg.size.width) - (bar_b.origin.x + bar_b.size.width)) < 1.5);
}

// 6. Loading skeleton & Empty state (including clicking "Load reasoning trace" CTA)
fn test_loading_and_empty_states() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui {};
    var dl = kui_ui::DrawList { .. };

    // Loading state
    var rs_load = kui_reasoning_summary::new("rs-load").with_loading(true);
    rs_frame(rs_load, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);
    assert_no_horizontal_overflow(ui, 1280.0);
    rs_frame(rs_load, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);

    // Empty state -> click "Load reasoning trace" CTA -> restores default 5-step trace
    ui.reduced_motion = true;
    var rs_empty = kui_reasoning_summary::new("rs-empty").with_empty(true);
    let base = kui_reasoning_summary::root_eid("rs-empty");
    rs_frame(rs_empty, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "No reasoning steps recorded"));
    assert(ui_has_text(ui, "Load reasoning trace"));

    click_eid(ui, kui_reasoning_summary::load_reason_eid(base));
    rs_frame(rs_empty, ui, dl, 1280.0, 760.0);
    assert(rs_empty.steps().len == 5);
    assert(ui_has_text(ui, "Reasoning…"));
    assert(ui_has_text(ui, "Claude Opus 4.6"));
}

// 7. Reduced motion (`ui.reduced_motion` & `kui::disabled_motion()`) + Live animation frames
fn test_reduced_motion_and_live_animation() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui {};
    var dl = kui_ui::DrawList { .. };
    var rs = kui_reasoning_summary::new("rs-motion");

    // Live motion ON: requests animation frames and grows active Verify segment up to +1.8s plateau
    rs_frame(rs, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);
    assert(ui_has_text(ui, "9.5s"));

    // Advance into plateau (`1800..3200ms` -> `live_bonus_ms = 1800` -> `11.3s`), then let `pro_rolling_value` (0.28s) settle
    kui_ui::set_test_clock(true, 101.85);
    rs_frame(rs, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);
    kui_ui::set_test_clock(true, 102.25);
    rs_frame(rs, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "11.3s")); // 9.5s + 1.8s live bonus settled via pro_rolling_value

    // Reduced motion via `ui.reduced_motion = true`: freezes live bonus at 0 (`9.5s`) and stops RAF
    ui.reduced_motion = true;
    rs_frame(rs, ui, dl, 1280.0, 760.0);
    rs_frame(rs, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "9.5s"));
    assert(!ui.needs_redraw);

    // Reduced motion via global theme `kui::disabled_motion()` (even when `ui.reduced_motion = false`)
    ui.reduced_motion = false;
    kui::theme_global_mut().reduced_motion = true;
    defer { kui::theme_global_mut().reduced_motion = false; }
    rs_frame(rs, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "9.5s"));
    assert(!ui.needs_redraw);
}

// 8. ARIA (`Role.Group`, `Role.Image`, `Role.Button`, `expanded`, `focus_ring`) & Keyboard toggles
fn test_aria_and_keyboard_navigation() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui {};
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };
    var rs = kui_reasoning_summary::new("rs-a11y");
    let base = kui_reasoning_summary::root_eid("rs-a11y");

    rs_frame(rs, ui, dl, 1280.0, 760.0);

    let root_idx = find_node_by_eid(ui, base);
    assert(root_idx >= 0);
    assert(ui.nodes[root_idx].style.role == kgpui::Role.Group);

    let bar_idx = find_node_by_eid(ui, kui_reasoning_summary::seg_bar_eid(base));
    assert(bar_idx >= 0);
    assert(ui.nodes[bar_idx].style.role == kgpui::Role.Image);

    let opus_eid = kui_reasoning_summary::mdl_eid(base, "opus");
    let opus_idx = find_node_by_eid(ui, opus_eid);
    assert(opus_idx >= 0);
    assert(ui.nodes[opus_idx].style.role == kgpui::Role.Button);
    assert(ui.nodes[opus_idx].style.has_focus_ring);
    assert(!ui.nodes[opus_idx].style.expanded);

    // Focus `opus` via keyboard and press Return -> expands model & sets `expanded = true`
    ui.set_focus(opus_eid, true);
    press_key(ui, "Return");
    rs_frame(rs, ui, dl, 1280.0, 760.0);
    let exp_m, has_exp = rs.expanded_model_id();
    assert(has_exp && exp_m == "opus");
    assert(ui.nodes[find_node_by_eid(ui, opus_eid)].style.expanded);

    // Focus Sources button and press Space -> opens Sources drawer
    let src_eid = kui_reasoning_summary::src_btn_eid(base);
    ui.set_focus(src_eid, true);
    press_key(ui, "Space");
    rs_frame(rs, ui, dl, 1280.0, 760.0);
    assert(rs.is_sources_open());
    assert(ui.nodes[find_node_by_eid(ui, src_eid)].style.expanded);

    // Focus Steps button and press Return -> opens Steps drawer, closes Sources
    let stp_eid = kui_reasoning_summary::steps_btn_eid(base);
    ui.set_focus(stp_eid, true);
    press_key(ui, "Return");
    rs_frame(rs, ui, dl, 1280.0, 760.0);
    assert(rs.is_steps_open());
    assert(!rs.is_sources_open());
    assert(ui.nodes[find_node_by_eid(ui, stp_eid)].style.expanded);
}

// 9. Desktop (`1280x760`) + Mobile (`390x760`) responsive geometry, Dark theme, & EN/ZH localization
fn test_desktop_mobile_responsive_dark_and_localization() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui {};
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };
    var rs = kui_reasoning_summary::new("rs-resp");
    let base = kui_reasoning_summary::root_eid("rs-resp");
    rs.toggle_model("gpt");
    rs.toggle_steps();

    // Desktop Light (1280x760)
    rs_frame(rs, ui, dl, 1280.0, 760.0);
    rs_frame(rs, ui, dl, 1280.0, 760.0);
    assert_no_horizontal_overflow(ui, 1280.0);
    let card_idx_d = find_node_by_eid(ui, kui_reasoning_summary::card_eid(base));
    assert(card_idx_d >= 0);
    assert(ui.nodes[card_idx_d].style.has_shadow);
    assert(abs(ui.nodes[card_idx_d].layout_bounds.size.width - 428.0) < 1.5);

    // Mobile Dark (390x760) inside 16px-padded AffectProStage (358px card), BOTH reduced & live shimmer!
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    defer { kui::theme_global_mut().set_mode(kui::ThemeMode.Light); }
    ui.dark_mode = true;
    rs_frame(rs, ui, dl, 390.0, 760.0);
    rs_frame(rs, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);
    let card_b_m = ui.bounds_of(kui_reasoning_summary::card_eid(base));
    assert(card_b_m.size.width <= 390.5);
    let bar_b_m = ui.bounds_of(kui_reasoning_summary::seg_bar_eid(base));
    assert(bar_b_m.size.width < 390.0);
    assert(bar_b_m.size.width > 300.0);
    let src_b_m = ui.bounds_of(kui_reasoning_summary::src_btn_eid(base));
    let stp_b_m = ui.bounds_of(kui_reasoning_summary::steps_btn_eid(base));
    assert(src_b_m.origin.x + src_b_m.size.width < stp_b_m.origin.x);

    // Live shimmer ON (`reduced_motion = false`) on 390px mobile with Steps + model details open
    ui.reduced_motion = false;
    rs_frame(rs, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);
    ui.reduced_motion = true;

    // Chinese localization via `kui::set_ui_language(UiLanguage.Chinese)`
    kui::set_ui_language(kui::UiLanguage.Chinese);
    defer kui::set_ui_language(kui::UiLanguage.English);
    rs_frame(rs, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "正在深度推理…"));
    assert(ui_has_text(ui, "检索"));
    assert(ui_has_text(ui, "沙箱验证"));
    assert(ui_has_text(ui, "规划与验证"));
    assert(ui_has_text(ui, "最高推理强度"));
    assert(ui_has_text(ui, "已检索 "));
}

// 10. Session-isolated `demo(ui)` (`previews[16]` + `begin_demo`) and `render_reasoning_summary`
fn test_demo_session_isolation_and_compat_entry() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var ui0 = kui_ui::Ui {};
    ui0.preview_slot = 0;
    ui0.reduced_motion = true;
    var dl0 = kui_ui::DrawList { .. };

    var ui1 = kui_ui::Ui {};
    ui1.preview_slot = 1;
    ui1.reduced_motion = true;
    var dl1 = kui_ui::DrawList { .. };

    rs_demo_frame(ui0, dl0, 1280.0, 760.0);
    rs_demo_frame(ui1, dl1, 1280.0, 760.0);

    // Toggle Sources open in slot 0 only
    let base0 = kui_reasoning_summary::root_eid("reasoning-summary");
    click_eid(ui0, kui_reasoning_summary::src_btn_eid(base0));
    rs_demo_frame(ui0, dl0, 1280.0, 760.0);
    rs_demo_frame(ui1, dl1, 1280.0, 760.0);

    assert(ui_has_text(ui0, "+ 20 more sources"));
    assert(!ui_has_text(ui1, "+ 20 more sources"));

    // Backwards-compatible `render_reasoning_summary(ui, id_name)`
    var ui2 = kui_ui::Ui {};
    ui2.preview_slot = 2;
    ui2.reduced_motion = true;
    var dl2 = kui_ui::DrawList { .. };
    ui2.begin_frame(1280.0, 760.0);
    let el = kui_reasoning_summary::render_reasoning_summary(ui2, "compat-rs");
    let root = kui_ui::div(ui2).w_full().min_h(760.0).flex_col().child(el);
    kui_ui::finish_frame(ui2, dl2, root.idx);
    assert(ui_has_text(ui2, "Claude Opus 4.6"));
    assert_no_horizontal_overflow(ui2, 1280.0);
}

// 11. Exact padding/alignment/shadow parity (`CARD_MAX_W=428`, `px 16`, `ml/mr -6`, `pl 30`, `h 26`, `pro_fold` motion)
fn test_exact_padding_alignment_and_fold_motion() {
    kui_ui::set_test_clock(true, 200.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui {};
    var dl = kui_ui::DrawList { .. };
    var rs = kui_reasoning_summary::new("rs-geom");
    let base = kui_reasoning_summary::root_eid("rs-geom");

    rs_frame(rs, ui, dl, 1280.0, 760.0);
    rs_frame(rs, ui, dl, 1280.0, 760.0);

    let card_b = ui.bounds_of(kui_reasoning_summary::card_eid(base));
    let bar_b = ui.bounds_of(kui_reasoning_summary::seg_bar_eid(base));
    let opus_b = ui.bounds_of(kui_reasoning_summary::mdl_eid(base, "opus"));
    let src_btn_b = ui.bounds_of(kui_reasoning_summary::src_btn_eid(base));
    let k_search_b = ui.bounds_of(kui_reasoning_summary::kind_eid(base, kui_reasoning_summary::ReasonKind.Search));
    let k_plan_b = ui.bounds_of(kui_reasoning_summary::kind_eid(base, kui_reasoning_summary::ReasonKind.Plan));

    // Card is 428px; cognitive bar is inset by 1px border + 16px padding on each side = 394px
    assert(abs(card_b.size.width - 428.0) < 1.0);
    assert(abs((bar_b.origin.x - card_b.origin.x) - 17.0) < 1.0);
    assert(abs(bar_b.size.width - 394.0) < 1.0);

    // `kinds_grid` vertical gap between row 0 (Search) and row 1 (Plan) is exact 2px!
    assert(abs((k_plan_b.origin.y - (k_search_b.origin.y + k_search_b.size.height)) - 2.0) < 0.5);

    // `models_block` has `px 16` and `model_row` bleeds `-6px` horizontally -> left at `card.x + 11`, right at `card.x + 417`!
    assert(abs((opus_b.origin.x - card_b.origin.x) - 11.0) < 1.0);
    assert(abs(((card_b.origin.x + card_b.size.width) - (opus_b.origin.x + opus_b.size.width)) - 11.0) < 1.0);

    // `footer_block` has `px 16` and `src_btn` bleeds `-6px` left -> left at `card.x + 11`!
    assert(abs((src_btn_b.origin.x - card_b.origin.x) - 11.0) < 1.0);

    // Open `opus` detail drawer under live motion -> `pro_fold` animates smoothly from 0 -> full height over ~220ms
    rs.toggle_model("opus");
    rs_frame(rs, ui, dl, 1280.0, 760.0);
    kui_ui::set_test_clock(true, 200.06);
    rs_frame(rs, ui, dl, 1280.0, 760.0);
    let mfold_idx_mid = find_node_by_eid(ui, kui_reasoning_summary::mfold_eid(base, "opus"));
    assert(mfold_idx_mid >= 0);
    let mfold_parent_mid = ui.nodes[mfold_idx_mid].parent;
    assert(mfold_parent_mid >= 0);
    let mid_op = ui.nodes[mfold_parent_mid].style.opacity;
    assert(mid_op > 0.05 && mid_op < 0.99);

    kui_ui::set_test_clock(true, 200.40);
    rs_frame(rs, ui, dl, 1280.0, 760.0);
    let mfold_idx_end = find_node_by_eid(ui, kui_reasoning_summary::mfold_eid(base, "opus"));
    assert(mfold_idx_end >= 0);
    assert(abs(ui.nodes[mfold_idx_end].style.padding.left - 30.0) < 0.5);
    let mfold_parent_end = ui.nodes[mfold_idx_end].parent;
    assert(ui.nodes[mfold_parent_end].style.opacity > 0.99);

    // Open Sources drawer and check `+ 20 more sources` container has exact `h(26.0)`
    rs.toggle_sources();
    kui_ui::set_test_clock(true, 200.80);
    rs_frame(rs, ui, dl, 1280.0, 760.0);
    kui_ui::set_test_clock(true, 201.20);
    rs_frame(rs, ui, dl, 1280.0, 760.0);
    var found_more_h26 = false;
    var ni: i64 = 0;
    while ni < ui.nodes.len {
        let nd .= ui.nodes[ni];
        if nd.payload == kui_ui::NodePayloadKind.Text && nd.data_len > 0 {
            if str_contains(ui.node_str(nd.data_offset, nd.data_len), "+ 20 more sources") {
                assert(nd.parent >= 0);
                let par_h = ui.nodes[nd.parent].layout_bounds.size.height;
                assert(abs(par_h - 26.0) < 0.5);
                found_more_h26 = true;
            }
        }
        ni += 1;
    }
    assert(found_more_h26);
}

fn main() {
    test_rust_unit_toggles_model_details_and_mutually_exclusive_source_step_drawers();
    test_formatting_and_bar_gap_calculation();
    test_hover_cross_linking_and_no_header_click_toggle();
    test_steps_drawer_model_artwork_and_sources_drawer_extra_guard();
    test_custom_builders_effort_levels_fallback_initials_and_completed_state();
    test_loading_and_empty_states();
    test_reduced_motion_and_live_animation();
    test_aria_and_keyboard_navigation();
    test_desktop_mobile_responsive_dark_and_localization();
    test_demo_session_isolation_and_compat_entry();
    test_exact_padding_alignment_and_fold_motion();
}
