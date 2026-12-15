// Comprehensive parity tests for KUI `parallel-attempts` (ParallelAttempts):
//   1. Direct 1:1 ports of both Rust unit / GPUI tests:
//      - `crowns_highest_scored_done_attempt_and_ignores_failed`
//      - `auto_crowns_winner_and_switches_on_pick`
//   2. Full Rust public API, fluent builders, getters/mutators, typed events (`Pick`, `Inspect`, `RaceRestarted`),
//      `format_took`, and dynamic arbitrary 2-attempt & 6-attempt sets (zero hardcoded `[4]` limits)
//   3. Exact Rust desktop geometry (`BAR_W = 196`, right col `98`, `max_w = 756`, card shadows),
//      header typography (`done_count` & `total_cost` `p.ink`, `"of N done"` `p.muted`),
//      monospace font (`FontFamily.Mono`) on diff filename AND diff code lines,
//      and hover `"Use this one"` (`"选用此方案"`) pill + `0.62 -> 1.0` hover un-dimming
//   4. Live race progression (`1.45s / 1.75s / 2.15s / 2.65s`, `2.85s` settle), sweeping bar sheen,
//      `pro_shimmer_text` per-glyph running step, `agent_avatar` working twinkle, `pro_rolling_value`,
//      `pro_check_draw`, `pro_swap_label`, `pro_view_transition` + `pro_fold` diff collapse,
//      and reduced motion (`ui.reduced_motion` + `kui::disabled_motion()`)
//   5. ARIA (`Role.RadioButton` inside `Role.Group` + roving `tab_index`) & full keyboard radio nav
//      (`Up`, `Down`, `Home`, `End`, `Return`, `Space`, `Escape`)
//   6. Responsive layout on desktop (`1280x760`) and mobile (`390x760`) with zero horizontal overflow
//   7. Loading skeletons, empty state + `"Run Best-of-4 demo"` CTA, Dark theme, EN/ZH localization
//      (via both `ui.chinese` and `kui::UiLanguage.Chinese`), & session-isolated `demo(ui)`.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.parallel_attempts;

fn pa_frame(
    pa: kui_parallel_attempts::ParallelAttempts&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = pa.render(ui);
    let root = kui_ui::div(ui).w_full().min_h(h).flex_col().child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn pa_demo_frame(
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = kui_parallel_attempts::demo(ui);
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

fn ui_find_text_node(ui: const kui_ui::Ui&, exact: const u8[:]) -> i32 {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let nd .= ui.nodes[idx];
        if nd.payload == kui_ui::NodePayloadKind.Text && nd.data_len > 0 {
            let txt = ui.node_str(nd.data_offset, nd.data_len);
            if txt == exact { return idx as i32; }
        }
        idx += 1;
    }
    -1
}

fn ui_find_text_containing(ui: const kui_ui::Ui&, needle: const u8[:]) -> i32 {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let nd .= ui.nodes[idx];
        if nd.payload == kui_ui::NodePayloadKind.Text && nd.data_len > 0 {
            let txt = ui.node_str(nd.data_offset, nd.data_len);
            if str_contains(txt, needle) { return idx as i32; }
        }
        idx += 1;
    }
    -1
}

// Concatenate all text nodes so per-glyph `pro_shimmer_text` runs can be inspected directly.
fn ui_concat_all_text(ui: const kui_ui::Ui&) -> u8[..4096] {
    var out: u8[..4096] = [];
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let nd .= ui.nodes[idx];
        if nd.payload == kui_ui::NodePayloadKind.Text && nd.data_len > 0 {
            let txt = ui.node_str(nd.data_offset, nd.data_len);
            let avail = 4096 - out.len;
            if avail > 0 {
                let take = min(txt.len, avail);
                out.append(txt[0..take]);
            }
        }
        idx += 1;
    }
    out
}

fn ui_count_progress_bars(ui: const kui_ui::Ui&) -> i64, f32, i64 {
    var count: i64 = 0;
    var first_w: f32 = 0.0;
    var max_verts: i64 = 0;
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let nd .= ui.nodes[idx];
        if nd.payload == kui_ui::NodePayloadKind.CustomTris
            && abs(nd.layout_bounds.size.height - 6.0) < 0.5
            && nd.layout_bounds.size.width >= 48.0
        {
            if count == 0 { first_w = nd.layout_bounds.size.width; }
            if nd.tri_count > max_verts { max_verts = nd.tri_count; }
            count += 1;
        }
        idx += 1;
    }
    return count, first_w, max_verts;
}

fn hsla_near(a: kgpui::Hsla, b: kgpui::Hsla) -> bool {
    abs(a.h - b.h) < 0.02 && abs(a.s - b.s) < 0.02 && abs(a.l - b.l) < 0.02 && abs(a.a - b.a) < 0.02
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

// 1. Direct port of Rust unit test `crowns_highest_scored_done_attempt_and_ignores_failed`
fn test_rust_unit_crowns_highest_scored_done_attempt_and_ignores_failed() {
    var items: kui_parallel_attempts::ParallelAttempt[..6] = [];
    items.push(
        kui_parallel_attempts::new("a", "Model A", "Approach 1")
            .with_status(kui_parallel_attempts::AttemptStatus.Done)
            .with_score(84),
    );
    items.push(
        kui_parallel_attempts::new("b", "Model B", "Approach 2")
            .with_status(kui_parallel_attempts::AttemptStatus.Done)
            .with_score(95),
    );
    items.push(
        kui_parallel_attempts::new("c", "Model C", "Approach 3")
            .with_status(kui_parallel_attempts::AttemptStatus.Failed)
            .with_score(99),
    );
    let best_id, has_best = kui_parallel_attempts::find_best_attempt_id(items);
    assert(has_best);
    assert(best_id == "b");

    // Ties resolved by earlier order
    items.push(
        kui_parallel_attempts::new("d", "Model D", "Approach 4")
            .with_status(kui_parallel_attempts::AttemptStatus.Done)
            .with_score(95),
    );
    let tie_id, has_tie = kui_parallel_attempts::find_best_attempt_id(items);
    assert(has_tie);
    assert(tie_id == "b");

    // Running attempts with high score are ignored; Done with no explicit score defaults to 0
    var edge_items: kui_parallel_attempts::ParallelAttempt[..4] = [];
    edge_items.push(
        kui_parallel_attempts::new("r1", "Running", "Busy")
            .with_status(kui_parallel_attempts::AttemptStatus.Running)
            .with_score(100),
    );
    edge_items.push(
        kui_parallel_attempts::new("f1", "Failed", "Err")
            .with_status(kui_parallel_attempts::AttemptStatus.Failed)
            .with_score(100),
    );
    let _, none_found = kui_parallel_attempts::find_best_attempt_id(edge_items);
    assert(!none_found);

    edge_items.push(
        kui_parallel_attempts::new("d0", "Unscored Done", "Zero")
            .with_status(kui_parallel_attempts::AttemptStatus.Done),
    );
    let d0_id, has_d0 = kui_parallel_attempts::find_best_attempt_id(edge_items);
    assert(has_d0 && d0_id == "d0");
    // `with_status(Done)` auto-fills progress to 1.0 when progress was <= 0.0
    assert(abs(edge_items[2].progress - 1.0) < 0.001);
}

// 2. Direct port of Rust GPUI test `auto_crowns_winner_and_switches_on_pick`
fn test_rust_unit_auto_crowns_winner_and_switches_on_pick() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var pa = kui_parallel_attempts::new("test-pa");
    let b0, has_b0 = pa.best_attempt_id();
    let p0, has_p0 = pa.effective_picked_id();
    assert(has_b0 && b0 == "att-claude");
    assert(has_p0 && p0 == "att-claude");

    let pk0, has_pk0 = pa.picked_attempt();
    assert(has_pk0 && pk0.id == "att-claude" && pk0.score == 96);

    // Switching to another finished attempt updates effective winner while `best_attempt_id` stays Claude
    assert(pa.pick_attempt("att-openai"));
    let p1, has_p1 = pa.effective_picked_id();
    let b1, has_b1 = pa.best_attempt_id();
    assert(has_p1 && p1 == "att-openai");
    assert(has_b1 && b1 == "att-claude");

    // Clicking a failed attempt inspects its diff without crowning it winner
    assert(!pa.pick_attempt("att-deepseek"));
    let p2, has_p2 = pa.effective_picked_id();
    let insp, has_insp = pa.inspected_attempt();
    assert(has_p2 && p2 == "att-openai");
    assert(has_insp && insp.id == "att-deepseek");

    // Unknown id returns false and emits nothing
    assert(!pa.pick_attempt("att-nonexistent"));

    // Verify exact chronological events: Inspect(openai), Pick(openai), Inspect(deepseek)
    assert(pa.events().len == 3);
    let evs = pa.drain_events();
    assert(evs.len == 3);
    let ok0 = match evs[0] {
        Inspect ins => ins.attempt.id == "att-openai",
        _ => false,
    };
    let ok1 = match evs[1] {
        Pick pk => pk.attempt.id == "att-openai",
        _ => false,
    };
    let ok2 = match evs[2] {
        Inspect ins => ins.attempt.id == "att-deepseek",
        _ => false,
    };
    assert(ok0 && ok1 && ok2);
    assert(pa.events().len == 0);
}

// 3. Dynamic arbitrary 2-attempt and 6-attempt custom sets + all builders/mutators + diff fold collapse
fn test_dynamic_2_and_6_attempts_and_builders() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 10.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    // Verify `format_took` formatting edge cases
    assert(kui_parallel_attempts::format_took(420) == "420ms");
    assert(kui_parallel_attempts::format_took(21000) == "21s");
    assert(kui_parallel_attempts::format_took(65000) == "1m 05s");
    assert(kui_parallel_attempts::format_took(132000) == "2m 12s");

    // --- 2-attempt custom set ---
    let diff_a: (const u8[:])[2] = [
        "- return slow_hash(buf);",
        "+ return fast_xxhash(buf);",
    ];
    var two: kui_parallel_attempts::ParallelAttempt[..2] = [];
    two.push(
        kui_parallel_attempts::attempt_new("a1", "Alpha", "SIMD hash fast-path")
            .with_icon("claude")
            .with_status(kui_parallel_attempts::AttemptStatus.Done)
            .with_score(142) // clamps to 100
            .with_note("12/12 bench runs green")
            .with_took_ms(8400)
            .with_cost(0.08)
            .with_diff("src/hash.rs", diff_a),
    );
    two.push(
        kui_parallel_attempts::attempt_new("a2", "Beta", "Zero-copy slice parser")
            .with_icon("custom-agent-seed")
            .with_status(kui_parallel_attempts::AttemptStatus.Done)
            .with_score(91)
            .with_note("Clean diff, no diff lines attached")
            .with_took_ms(6200)
            .with_cost(0.05),
    );
    assert(two[0].score == 100);

    var pa2 = kui_parallel_attempts::new("pa-2")
        .with_title("Dual Eval")
        .with_title_zh("双路评测")
        .with_task("Optimize request hashing")
        .with_task_zh("优化请求哈希性能")
        .with_attempts(two)
        .with_picked("a2");

    assert(pa2.attempts().len == 2);
    let eff2, has_eff2 = pa2.effective_picked_id();
    assert(has_eff2 && eff2 == "a2");
    let best2, has_best2 = pa2.best_attempt_id();
    assert(has_best2 && best2 == "a1");

    pa_frame(pa2, ui, dl, 1280.0, 760.0);
    let b2 = kui_parallel_attempts::root_eid("pa-2");
    assert(ui_has_text(ui, "Dual Eval"));
    assert(ui_has_text(ui, "Optimize request hashing"));
    assert(ui_has_text(ui, "of 2 done"));
    assert(ui_has_text(ui, "$0.13"));
    assert(ui_has_text(ui, "100"));
    assert(ui_has_text(ui, "91"));
    // `a2` is picked & inspected and has NO diff lines -> diff inspector is closed
    assert(find_node_by_eid(ui, kui_parallel_attempts::diff_card_eid(b2)) < 0);

    // Pick `a1` -> diff inspector opens with `src/hash.rs`
    assert(pa2.pick_attempt("a1"));
    pa_frame(pa2, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_parallel_attempts::diff_card_eid(b2)) >= 0);
    assert(ui_has_text(ui, "src/hash.rs"));
    assert(ui_has_text(ui, "Active patch"));

    // Switch back to `a2` (no diff lines) in normal motion -> `pro_fold` smoothly collapses from `last_diff_attempt`
    ui.reduced_motion = false;
    assert(pa2.pick_attempt("a2"));
    kui_ui::set_test_clock(true, 10.05);
    pa_frame(pa2, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);
    kui_ui::set_test_clock(true, 10.45);
    pa_frame(pa2, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_parallel_attempts::diff_card_eid(b2)) < 0);

    // --- 6-attempt custom set via `set_attempts` (verifies dynamic 1..N, NO hardcoded `[4]`) ---
    ui.reduced_motion = true;
    var six: kui_parallel_attempts::ParallelAttempt[..6] = [];
    var idx: i64 = 0;
    while idx < 6 {
        var id_b: u8[..16] = [];
        format(id_b, "m-", idx + 1);
        var nm_b: u8[..24] = [];
        format(nm_b, "Solver ", idx + 1);
        var att = kui_parallel_attempts::new(id_b, nm_b, "Candidate strategy")
            .with_took_ms((idx + 1) * 3000)
            .with_cost(0.05);
        if idx == 4 {
            att = att
                .with_status(kui_parallel_attempts::AttemptStatus.Running)
                .with_progress(0.55)
                .with_step("Running tests 11/20");
        } else if idx == 5 {
            att = att
                .with_status(kui_parallel_attempts::AttemptStatus.Failed)
                .with_progress(0.40)
                .with_note("Timeout on case 8");
        } else {
            att = att
                .with_status(kui_parallel_attempts::AttemptStatus.Done)
                .with_score(75 + idx * 5)
                .with_note("Passed suite");
        }
        six.push(att);
        idx += 1;
    }

    var pa6 = kui_parallel_attempts::new("pa-6");
    pa6.set_attempts(six);
    assert(pa6.attempts().len == 6);
    let best6, has_best6 = pa6.best_attempt_id();
    assert(has_best6 && best6 == "m-4"); // score = 75 + 15 = 90

    pa_frame(pa6, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "Best of 6"));
    assert(ui_has_text(ui, "of 6 done"));
    assert(ui_has_text(ui, "Solver 6"));
    assert(ui_has_text(ui, "Running tests 11/20"));
    assert(ui_has_text(ui, "55%"));
    let bar_cnt6, bar_w6, _ = ui_count_progress_bars(ui);
    assert(bar_cnt6 == 6);
    assert(abs(bar_w6 - 196.0) < 0.5);
}

// 4. Exact geometry (`BAR_W=196`, right col `98`, card shadow), header ink/muted colors,
//    monospace diff filename & code lines, and hover `"Use this one"` pill + un-dimming
fn test_geometry_hover_pill_undimming_and_monospace_diff() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 20.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var pa = kui_parallel_attempts::new("pa-geo");
    let base = kui_parallel_attempts::root_eid("pa-geo");
    let p = kui::pro_palette();

    pa_frame(pa, ui, dl, 1280.0, 760.0);

    // Exact panel width <= 756, BAR_W == 196, 4 progress bars, zero overflow
    let root_b = ui.bounds_of(base);
    assert(root_b.size.width > 740.0 && root_b.size.width <= 756.5);
    let bar_cnt, bar_w, _ = ui_count_progress_bars(ui);
    assert(bar_cnt == 4);
    assert(abs(bar_w - 196.0) < 0.5);
    assert_no_horizontal_overflow(ui, 1280.0);

    // Card shadow on every row and on diff inspector card
    let r0_idx = find_node_by_eid(ui, kui_parallel_attempts::row_eid(base, "att-claude"));
    let r1_idx = find_node_by_eid(ui, kui_parallel_attempts::row_eid(base, "att-openai"));
    let r2_idx = find_node_by_eid(ui, kui_parallel_attempts::row_eid(base, "att-gemini"));
    let r3_idx = find_node_by_eid(ui, kui_parallel_attempts::row_eid(base, "att-deepseek"));
    let diff_idx = find_node_by_eid(ui, kui_parallel_attempts::diff_card_eid(base));
    assert(r0_idx >= 0 && r1_idx >= 0 && r2_idx >= 0 && r3_idx >= 0 && diff_idx >= 0);
    assert(ui.nodes[r0_idx].style.has_shadow);
    assert(ui.nodes[r1_idx].style.has_shadow);
    assert(ui.nodes[diff_idx].style.has_shadow);

    // Header colors: done_count ("4") and total_cost ("$0.70") are `p.ink`; "of 4 done" is `p.muted`
    let done_n_idx = ui_find_text_node(ui, "4");
    let done_suf_idx = ui_find_text_node(ui, "of 4 done");
    let cost_idx = ui_find_text_node(ui, "$0.70");
    assert(done_n_idx >= 0 && done_suf_idx >= 0 && cost_idx >= 0);
    assert(hsla_near(ui.nodes[done_n_idx].style.text_color, p.ink));
    assert(hsla_near(ui.nodes[cost_idx].style.text_color, p.ink));
    assert(hsla_near(ui.nodes[done_suf_idx].style.text_color, p.muted));

    // Monospace font on diff filename AND diff code lines (and proportional on headings/model names)
    let file_n_idx = ui_find_text_node(ui, "tests/checkout_webhook.rs");
    let code_n_idx = ui_find_text_containing(ui, "retry_with_jitter");
    let model_n_idx = ui_find_text_node(ui, "Claude Opus 4.6");
    assert(file_n_idx >= 0 && code_n_idx >= 0 && model_n_idx >= 0);
    assert(ui.nodes[file_n_idx].style.font_family == kui_ui::FontFamily.Mono);
    assert(ui.nodes[code_n_idx].style.font_family == kui_ui::FontFamily.Mono);
    assert(ui.nodes[model_n_idx].style.font_family != kui_ui::FontFamily.Mono);

    // Check right column width == 98px on desktop
    var found_right_98 = false;
    var ni: i64 = 0;
    while ni < ui.nodes.len {
        let nd .= ui.nodes[ni];
        if abs(nd.layout_bounds.size.width - 98.0) < 0.5 && nd.layout_bounds.size.height >= 28.0 {
            found_right_98 = true;
            break;
        }
        ni += 1;
    }
    assert(found_right_98);

    // Initial resting state: picked row (`att-claude`) opacity == 1.0, non-picked rows dimmed to 0.62,
    // NO `"Use this one"` pill shown, `"Using"` & `"Active patch"` visible, diff counts `+3` and `-1`,
    // and `.take(4)` displays only first 4 diff lines while counting all 6 lines!
    assert(abs(ui.nodes[r0_idx].style.opacity - 1.0) < 0.02);
    assert(abs(ui.nodes[r1_idx].style.opacity - 0.62) < 0.02);
    assert(abs(ui.nodes[r2_idx].style.opacity - 0.62) < 0.02);
    assert(abs(ui.nodes[r3_idx].style.opacity - 0.62) < 0.02);
    assert(ui_has_text(ui, "Using"));
    assert(ui_has_text(ui, "Active patch"));
    assert(ui_has_text(ui, "+3"));
    assert(ui_has_text(ui, "-1"));
    assert(ui_has_text(ui, "IdempotencyKey::from_order"));
    assert(ui_has_text(ui, "charge_idempotent"));
    assert(!ui_has_text(ui, "ledger.settled_count")); // line 6 omitted by `.take(4)`
    assert(!ui_has_text(ui, "Use this one"));

    // Hover non-picked `Done` row (`att-openai`) -> `"Use this one"` pill appears AND opacity un-dims to 1.0!
    hover_eid(ui, kui_parallel_attempts::row_eid(base, "att-openai"));
    pa_frame(pa, ui, dl, 1280.0, 760.0);
    let r1_hov = find_node_by_eid(ui, kui_parallel_attempts::row_eid(base, "att-openai"));
    let r2_still = find_node_by_eid(ui, kui_parallel_attempts::row_eid(base, "att-gemini"));
    assert(ui_has_text(ui, "Use this one"));
    assert(abs(ui.nodes[r1_hov].style.opacity - 1.0) < 0.02);
    assert(abs(ui.nodes[r2_still].style.opacity - 0.62) < 0.02);

    // Hover `Failed` row (`att-deepseek`) -> un-dims to 1.0, NO `"Use this one"` pill!
    hover_eid(ui, kui_parallel_attempts::row_eid(base, "att-deepseek"));
    pa_frame(pa, ui, dl, 1280.0, 760.0);
    let r3_hov = find_node_by_eid(ui, kui_parallel_attempts::row_eid(base, "att-deepseek"));
    assert(!ui_has_text(ui, "Use this one"));
    assert(abs(ui.nodes[r3_hov].style.opacity - 1.0) < 0.02);
    assert(ui_has_text(ui, "14s · $0.09"));

    // Hover already-picked row (`att-claude`) -> NO `"Use this one"` pill, keeps `"Using"`
    hover_eid(ui, kui_parallel_attempts::row_eid(base, "att-claude"));
    pa_frame(pa, ui, dl, 1280.0, 760.0);
    assert(!ui_has_text(ui, "Use this one"));
    assert(ui_has_text(ui, "Using"));

    // Click `att-openai` -> picks it, switches diff to `— GPT-5`, keeps `"Active patch"`
    click_eid(ui, kui_parallel_attempts::row_eid(base, "att-openai"));
    pa_frame(pa, ui, dl, 1280.0, 760.0);
    let pk_after, has_pk_after = pa.effective_picked_id();
    assert(has_pk_after && pk_after == "att-openai");
    assert(ui_has_text(ui, "— GPT-5"));
    assert(ui_has_text(ui, "Active patch"));

    // Click `att-deepseek` (Failed) -> inspects `src/checkout/handler.rs` (`+2`, `-1`, mono) WITHOUT `"Active patch"`
    click_eid(ui, kui_parallel_attempts::row_eid(base, "att-deepseek"));
    pa_frame(pa, ui, dl, 1280.0, 760.0);
    let pk_still, has_pk_still = pa.effective_picked_id();
    assert(has_pk_still && pk_still == "att-openai");
    assert(ui_has_text(ui, "src/checkout/handler.rs"));
    let ds_file_idx = ui_find_text_node(ui, "src/checkout/handler.rs");
    assert(ds_file_idx >= 0 && ui.nodes[ds_file_idx].style.font_family == kui_ui::FontFamily.Mono);
    assert(ui_has_text(ui, "+2"));
    assert(ui_has_text(ui, "-1"));
    assert(!ui_has_text(ui, "Active patch"));
}

// 5. Live race progression (`1.45s / 1.75s / 2.15s / 2.65s`, `2.85s` settle), shimmer, sheen,
//    `agent_avatar` twinkle, and reduced motion (`ui.reduced_motion` & `kui::disabled_motion()`)
fn test_live_race_animations_and_reduced_motion() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui::theme_global_mut().reduced_motion = false;
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);
    defer { kui::theme_global_mut().reduced_motion = false; }
    ui.reduced_motion = false;

    var pa = kui_parallel_attempts::new("pa-race");
    let base = kui_parallel_attempts::root_eid("pa-race");

    // Idle settled baseline frame
    pa_frame(pa, ui, dl, 1280.0, 760.0);
    let _, _, idle_bar_verts = ui_count_progress_bars(ui);
    assert(idle_bar_verts > 0);

    // Click Re-run button -> emits `RaceRestarted`, begins live race from 0%
    click_eid(ui, kui_parallel_attempts::replay_race_eid(base));
    kui_ui::set_test_clock(true, 100.0);
    pa_frame(pa, ui, dl, 1280.0, 760.0);
    assert(pa.race_active);
    assert(ui.needs_redraw);
    let evs = pa.drain_events();
    assert(evs.len == 1);
    let got_restart = match evs[0] {
        RaceRestarted => true,
        _ => false,
    };
    assert(got_restart);

    // At +0.80s: all 4 attempts are Running; `pro_shimmer_text` splits "Running tests" per-glyph;
    // progress bar canvas paints sweeping sheen (more vertices than idle 2-rect bar!)
    kui_ui::set_test_clock(true, 100.80);
    pa_frame(pa, ui, dl, 1280.0, 760.0);
    assert(pa.race_active);
    assert(ui.needs_redraw);
    let atts08 = pa.attempts();
    assert(atts08[0].status == kui_parallel_attempts::AttemptStatus.Running);
    assert(atts08[1].status == kui_parallel_attempts::AttemptStatus.Running);
    assert(atts08[2].status == kui_parallel_attempts::AttemptStatus.Running);
    assert(atts08[3].status == kui_parallel_attempts::AttemptStatus.Running);
    // Shimmer splits text into per-glyph spans (NOT one contiguous "Running tests" text node)
    assert(!ui_has_text(ui, "Running tests"));
    let all_txt = ui_concat_all_text(ui);
    assert(str_contains(all_txt, "Runningtests"));
    let _, _, run_bar_verts = ui_count_progress_bars(ui);
    assert(run_bar_verts > idle_bar_verts);

    // At +1.55s: DeepSeek (1.45s) has failed, others still Running
    kui_ui::set_test_clock(true, 101.55);
    pa_frame(pa, ui, dl, 1280.0, 760.0);
    let atts155 = pa.attempts();
    assert(atts155[3].status == kui_parallel_attempts::AttemptStatus.Failed);
    assert(atts155[1].status == kui_parallel_attempts::AttemptStatus.Running);
    assert(atts155[0].status == kui_parallel_attempts::AttemptStatus.Running);
    assert(atts155[2].status == kui_parallel_attempts::AttemptStatus.Running);

    // At +1.90s: GPT-5 (1.75s) finishes first -> temporarily crowned Best & picked (89)
    kui_ui::set_test_clock(true, 101.90);
    pa_frame(pa, ui, dl, 1280.0, 760.0);
    let atts190 = pa.attempts();
    assert(atts190[1].status == kui_parallel_attempts::AttemptStatus.Done);
    assert(atts190[0].status == kui_parallel_attempts::AttemptStatus.Running);
    let mid_best, has_mid_best = pa.best_attempt_id();
    assert(has_mid_best && mid_best == "att-openai");

    // At +2.30s: Claude (2.15s) finishes -> overtakes GPT-5 as Best (96 > 89); Gemini (2.65s) still Running
    kui_ui::set_test_clock(true, 102.30);
    pa_frame(pa, ui, dl, 1280.0, 760.0);
    let atts230 = pa.attempts();
    assert(atts230[0].status == kui_parallel_attempts::AttemptStatus.Done);
    assert(atts230[2].status == kui_parallel_attempts::AttemptStatus.Running);
    let lead_best, has_lead_best = pa.best_attempt_id();
    assert(has_lead_best && lead_best == "att-claude");

    // At +2.90s (>= 2.85s): race settles completely on `final_targets`
    kui_ui::set_test_clock(true, 102.90);
    pa_frame(pa, ui, dl, 1280.0, 760.0);
    assert(!pa.race_active);
    let atts290 = pa.attempts();
    assert(atts290[0].status == kui_parallel_attempts::AttemptStatus.Done);
    assert(atts290[1].status == kui_parallel_attempts::AttemptStatus.Done);
    assert(atts290[2].status == kui_parallel_attempts::AttemptStatus.Done);
    assert(atts290[3].status == kui_parallel_attempts::AttemptStatus.Failed);

    // Reduced motion via `ui.reduced_motion = true`: `with_live_race(true)` settles immediately without RAF
    ui.reduced_motion = true;
    kui_ui::set_test_clock(true, 200.0);
    var pa_rm = kui_parallel_attempts::new("pa-rm1").with_live_race(true);
    pa_frame(pa_rm, ui, dl, 1280.0, 760.0);
    assert(!pa_rm.race_active);
    assert(!ui.needs_redraw);

    // Reduced motion via `kui::disabled_motion()` (`theme_global().reduced_motion = true`):
    // also settles immediately & renders contiguous step text
    ui.reduced_motion = false;
    kui::theme_global_mut().reduced_motion = true;
    var running_only: kui_parallel_attempts::ParallelAttempt[..1] = [];
    running_only.push(
        kui_parallel_attempts::new("run-1", "Custom Agent", "Direct synthesis")
            .with_icon("nebula-worker")
            .with_status(kui_parallel_attempts::AttemptStatus.Running)
            .with_progress(0.42)
            .with_step("Running tests 9/20"),
    );
    var pa_dm = kui_parallel_attempts::new("pa-rm2").with_attempts(running_only);
    pa_frame(pa_dm, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);
    assert(ui_has_text(ui, "Running tests 9/20"));

    // With motion enabled on a running custom agent -> `agent_avatar` twinkle + shimmer requests RAF
    kui::theme_global_mut().reduced_motion = false;
    pa_frame(pa_dm, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);

    // Smooth hover spring (`0.62 -> intermediate -> 1.0`) & `pro_view_transition` in normal motion
    ui.reduced_motion = false;
    kui_ui::set_test_clock(true, 300.0);
    var pa_anim = kui_parallel_attempts::new("pa-anim");
    let ab = kui_parallel_attempts::root_eid("pa-anim");
    pa_frame(pa_anim, ui, dl, 1280.0, 760.0);
    // Hover GPT-5 at t=300.0, advance +0.06s -> opacity is midway between 0.62 and 1.0 and requests RAF
    hover_eid(ui, kui_parallel_attempts::row_eid(ab, "att-openai"));
    kui_ui::set_test_clock(true, 300.0);
    pa_frame(pa_anim, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);
    kui_ui::set_test_clock(true, 300.06);
    pa_frame(pa_anim, ui, dl, 1280.0, 760.0);
    let mid_r1 = find_node_by_eid(ui, kui_parallel_attempts::row_eid(ab, "att-openai"));
    assert(ui.nodes[mid_r1].style.opacity > 0.63 && ui.nodes[mid_r1].style.opacity < 0.99);
    kui_ui::set_test_clock(true, 300.35);
    pa_frame(pa_anim, ui, dl, 1280.0, 760.0);
    let end_r1 = find_node_by_eid(ui, kui_parallel_attempts::row_eid(ab, "att-openai"));
    assert(abs(ui.nodes[end_r1].style.opacity - 1.0) < 0.02);

    // Click Gemini -> triggers `pro_view_transition` + `pro_rolling_value` (+3/-1 -> +1/-0)
    click_eid(ui, kui_parallel_attempts::row_eid(ab, "att-gemini"));
    kui_ui::set_test_clock(true, 301.0);
    pa_frame(pa_anim, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);
    kui_ui::set_test_clock(true, 301.40);
    pa_frame(pa_anim, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "+1"));
    assert(ui_has_text(ui, "-0"));

    // 6-attempt live race verifies modulo-4 durations across all 6 slots
    kui_ui::set_test_clock(true, 400.0);
    var six_race: kui_parallel_attempts::ParallelAttempt[..6] = [];
    var s_idx: i64 = 0;
    while s_idx < 6 {
        var sid: u8[..16] = [];
        format(sid, "r-", s_idx);
        var snm: u8[..24] = [];
        format(snm, "Runner ", s_idx);
        six_race.push(
            kui_parallel_attempts::new(sid, snm, "Strategy")
                .with_status(kui_parallel_attempts::AttemptStatus.Done)
                .with_score(80 + s_idx * 2)
                .with_cost(0.10),
        );
        s_idx += 1;
    }
    var pa_six_race = kui_parallel_attempts::new("pa-six-race")
        .with_attempts(six_race)
        .with_live_race(true);
    // At +1.85s: idx 1 (1.75s), idx 3 (1.45s), idx 5 (1.75s) finished; idx 0 (2.15s), idx 2 (2.65s), idx 4 (2.15s) running
    kui_ui::set_test_clock(true, 401.85);
    pa_frame(pa_six_race, ui, dl, 1280.0, 760.0);
    let sr = pa_six_race.attempts();
    assert(sr[0].status == kui_parallel_attempts::AttemptStatus.Running);
    assert(sr[1].status == kui_parallel_attempts::AttemptStatus.Done);
    assert(sr[2].status == kui_parallel_attempts::AttemptStatus.Running);
    assert(sr[3].status == kui_parallel_attempts::AttemptStatus.Done);
    assert(sr[4].status == kui_parallel_attempts::AttemptStatus.Running);
    assert(sr[5].status == kui_parallel_attempts::AttemptStatus.Done);
}

// 6. ARIA (`Role.RadioButton` inside `Role.Group` + roving `tab_index`) & Keyboard Navigation
fn test_aria_roving_tabindex_and_keyboard_navigation() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 30.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var pa = kui_parallel_attempts::new("pa-kb");
    let base = kui_parallel_attempts::root_eid("pa-kb");
    let grp_eid = kui_parallel_attempts::radiogroup_eid(base);
    let r0_eid = kui_parallel_attempts::row_eid(base, "att-claude");
    let r1_eid = kui_parallel_attempts::row_eid(base, "att-openai");
    let r2_eid = kui_parallel_attempts::row_eid(base, "att-gemini");
    let r3_eid = kui_parallel_attempts::row_eid(base, "att-deepseek");

    pa_frame(pa, ui, dl, 1280.0, 760.0);

    // Verify ARIA roles & roving `tab_index` (row 0 = 0, others = -1)
    let gi = find_node_by_eid(ui, grp_eid);
    let n0 = find_node_by_eid(ui, r0_eid);
    let n1 = find_node_by_eid(ui, r1_eid);
    let n2 = find_node_by_eid(ui, r2_eid);
    let n3 = find_node_by_eid(ui, r3_eid);
    assert(gi >= 0 && n0 >= 0 && n1 >= 0 && n2 >= 0 && n3 >= 0);
    assert(ui.nodes[gi].style.role == kgpui::Role.Group);
    assert(ui.nodes[n0].style.role == kgpui::Role.RadioButton);
    assert(ui.nodes[n1].style.role == kgpui::Role.RadioButton);
    assert(ui.nodes[n2].style.role == kgpui::Role.RadioButton);
    assert(ui.nodes[n3].style.role == kgpui::Role.RadioButton);
    assert(ui.nodes[n0].style.tab_index == 0);
    assert(ui.nodes[n1].style.tab_index == -1);
    assert(ui.nodes[n2].style.tab_index == -1);
    assert(ui.nodes[n3].style.tab_index == -1);
    assert(ui.nodes[n0].style.checked);
    assert(!ui.nodes[n1].style.checked);

    // Focus row 0, press Down -> roving focus & `tab_index(0)` moves to row 1 (`att-openai`), previews diff
    ui.set_focus(r0_eid, true);
    press_key(ui, "Down");
    pa_frame(pa, ui, dl, 1280.0, 760.0);
    assert(ui.is_focused(r1_eid));
    let n0_d = find_node_by_eid(ui, r0_eid);
    let n1_d = find_node_by_eid(ui, r1_eid);
    assert(ui.nodes[n0_d].style.tab_index == -1);
    assert(ui.nodes[n1_d].style.tab_index == 0);
    let insp_d, has_insp_d = pa.inspected_attempt();
    let pk_d, has_pk_d = pa.effective_picked_id();
    assert(has_insp_d && insp_d.id == "att-openai");
    assert(has_pk_d && pk_d == "att-claude"); // Arrow preview didn't override winner yet

    // Press Return -> activates & picks `att-openai`, emits `Pick` event (exactly once, no double-fire!)
    let _ = pa.drain_events();
    press_key(ui, "Return");
    pa_frame(pa, ui, dl, 1280.0, 760.0);
    let pk_ret, has_pk_ret = pa.effective_picked_id();
    assert(has_pk_ret && pk_ret == "att-openai");
    let ret_evs = pa.drain_events();
    assert(ret_evs.len == 2); // Inspect + Pick

    // Press Down -> row 2 (`att-gemini`), press Space -> picks `att-gemini`
    press_key(ui, "Down");
    pa_frame(pa, ui, dl, 1280.0, 760.0);
    assert(ui.is_focused(r2_eid));
    press_key(ui, "Space");
    pa_frame(pa, ui, dl, 1280.0, 760.0);
    let pk_sp, has_pk_sp = pa.effective_picked_id();
    assert(has_pk_sp && pk_sp == "att-gemini");

    // Press Up -> back to row 1 (`att-openai`)
    press_key(ui, "Up");
    pa_frame(pa, ui, dl, 1280.0, 760.0);
    assert(ui.is_focused(r1_eid));
    let insp_u, has_insp_u = pa.inspected_attempt();
    assert(has_insp_u && insp_u.id == "att-openai");

    // Press End -> row 3 (`att-deepseek`, Failed), press Return -> inspects without replacing `att-gemini` winner
    press_key(ui, "End");
    pa_frame(pa, ui, dl, 1280.0, 760.0);
    assert(ui.is_focused(r3_eid));
    press_key(ui, "Return");
    pa_frame(pa, ui, dl, 1280.0, 760.0);
    let pk_f, has_pk_f = pa.effective_picked_id();
    let insp_f, has_insp_f = pa.inspected_attempt();
    assert(has_pk_f && pk_f == "att-gemini");
    assert(has_insp_f && insp_f.id == "att-deepseek");

    // Press Escape -> clears explicit inspection back to picked winner (`att-gemini`) and clears focus
    press_key(ui, "Escape");
    pa_frame(pa, ui, dl, 1280.0, 760.0);
    let insp_esc, has_insp_esc = pa.inspected_attempt();
    assert(has_insp_esc && insp_esc.id == "att-gemini");
    assert(ui.focused_eid == 0);

    // Home jumps to row 0, Up from row 0 wraps to last row (row 3), Down from row 3 wraps to row 0
    ui.set_focus(r2_eid, true);
    press_key(ui, "Home");
    pa_frame(pa, ui, dl, 1280.0, 760.0);
    assert(ui.is_focused(r0_eid));
    press_key(ui, "Up");
    pa_frame(pa, ui, dl, 1280.0, 760.0);
    assert(ui.is_focused(r3_eid));
    press_key(ui, "Down");
    pa_frame(pa, ui, dl, 1280.0, 760.0);
    assert(ui.is_focused(r0_eid));

    // Focusing Re-run button and pressing Return triggers `RaceRestarted`, NOT row pick
    let _ = pa.drain_events();
    ui.set_focus(kui_parallel_attempts::replay_race_eid(base), true);
    press_key(ui, "Return");
    pa_frame(pa, ui, dl, 1280.0, 760.0);
    let replay_evs = pa.drain_events();
    assert(replay_evs.len == 1);
    let replay_ok = match replay_evs[0] {
        RaceRestarted => true,
        _ => false,
    };
    assert(replay_ok);
}

// 7. Responsive layout on desktop (`1280x760`) & mobile (`390x760`) with zero horizontal overflow
fn test_responsive_desktop_and_mobile_layout() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 40.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var pa = kui_parallel_attempts::new("pa-resp");
    let base = kui_parallel_attempts::root_eid("pa-resp");

    // Desktop 1280x760: BAR_W == 196
    pa_frame(pa, ui, dl, 1280.0, 760.0);
    assert_no_horizontal_overflow(ui, 1280.0);
    let _, desk_bar_w, _ = ui_count_progress_bars(ui);
    assert(abs(desk_bar_w - 196.0) < 0.5);

    // Mobile 390x760: settles with zero horizontal overflow across settled, hover, running, loading, empty
    pa_frame(pa, ui, dl, 390.0, 760.0);
    pa_frame(pa, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);
    let mob_root = ui.bounds_of(base);
    assert(mob_root.size.width <= 390.5);
    let mob_cnt, mob_bar_w, _ = ui_count_progress_bars(ui);
    assert(mob_cnt == 4);
    assert(mob_bar_w >= 120.0 && mob_bar_w <= 366.0);

    // Hover on mobile -> `"Use this one"` pill still fits with zero overflow
    hover_eid(ui, kui_parallel_attempts::row_eid(base, "att-openai"));
    pa_frame(pa, ui, dl, 390.0, 760.0);
    assert(ui_has_text(ui, "Use this one"));
    assert_no_horizontal_overflow(ui, 390.0);

    // Live running on mobile -> zero overflow
    ui.reduced_motion = false;
    pa.start_race();
    kui_ui::set_test_clock(true, 40.6);
    pa_frame(pa, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);
    ui.reduced_motion = true;

    // Loading & empty states on mobile -> zero overflow
    var pa_load = kui_parallel_attempts::new("pa-mob-load").with_loading(true);
    pa_frame(pa_load, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);

    var pa_emp = kui_parallel_attempts::new("pa-mob-emp").with_empty(true);
    pa_frame(pa_emp, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);
}

// 8. Loading skeletons, Empty state + `"Run Best-of-4 demo"` CTA, Dark theme, EN/ZH, & session-isolated `demo(ui)`
fn test_loading_empty_dark_bilingual_and_demo_isolation() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 50.0);
    defer kui_ui::set_test_clock(false);
    defer kui::set_ui_language(kui::UiLanguage.English);
    defer kui::reset_theme();

    // --- Loading skeletons ---
    ui.reduced_motion = false;
    var pa_load = kui_parallel_attempts::new("pa-load").with_loading(true);
    pa_frame(pa_load, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);
    assert(!ui_has_text(ui, "Best of 4"));

    ui.reduced_motion = true;
    pa_frame(pa_load, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);

    // --- Empty state (`with_empty(true)` & empty attempts) + `"Run Best-of-4 demo"` CTA ---
    var no_items: kui_parallel_attempts::ParallelAttempt[..1] = [];
    var pa_empty = kui_parallel_attempts::new("pa-empty").with_attempts(no_items);
    let eb = kui_parallel_attempts::root_eid("pa-empty");
    pa_frame(pa_empty, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "No parallel attempts running"));
    assert(ui_has_text(ui, "Run Best-of-4 demo"));

    // Click CTA in normal motion -> populates Best-of-4 attempts and starts race
    ui.reduced_motion = false;
    click_eid(ui, kui_parallel_attempts::load_demo_eid(eb));
    kui_ui::set_test_clock(true, 50.2);
    pa_frame(pa_empty, ui, dl, 1280.0, 760.0);
    assert(!pa_empty.empty);
    assert(pa_empty.attempts().len == 4);
    assert(pa_empty.race_active);
    let cta_evs = pa_empty.drain_events();
    assert(cta_evs.len == 1);
    let cta_restarted = match cta_evs[0] {
        RaceRestarted => true,
        _ => false,
    };
    assert(cta_restarted);

    // Empty state with `with_empty(true)` preserves existing custom attempts when CTA is clicked,
    // and fallback texts (`Running…`, `Completed cleanly`, `Attempt failed`, `src/checkout.rs`) work cleanly
    var custom_fb: kui_parallel_attempts::ParallelAttempt[..3] = [];
    custom_fb.push(
        kui_parallel_attempts::new("fb-done", "DoneBot", "Minimal")
            .with_status(kui_parallel_attempts::AttemptStatus.Done)
            .with_score(90)
            .with_diff_line("+ ok();"),
    );
    custom_fb.push(
        kui_parallel_attempts::new("fb-run", "RunBot", "Working")
            .with_status(kui_parallel_attempts::AttemptStatus.Running)
            .with_progress(0.5),
    );
    custom_fb.push(
        kui_parallel_attempts::new("fb-fail", "FailBot", "Broken")
            .with_status(kui_parallel_attempts::AttemptStatus.Failed)
            .with_progress(0.3),
    );
    var pa_fb = kui_parallel_attempts::new("pa-fb")
        .with_attempts(custom_fb)
        .with_picked("fb-fail") // Failed pick falls back to best Done (`fb-done`)
        .with_empty(true);
    let fb_base = kui_parallel_attempts::root_eid("pa-fb");
    ui.reduced_motion = true;
    pa_frame(pa_fb, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "No parallel attempts running"));
    click_eid(ui, kui_parallel_attempts::load_demo_eid(fb_base));
    pa_frame(pa_fb, ui, dl, 1280.0, 760.0);
    assert(pa_fb.attempts().len == 3);
    let fb_pk, has_fb_pk = pa_fb.effective_picked_id();
    assert(has_fb_pk && fb_pk == "fb-done");
    assert(ui_has_text(ui, "Completed cleanly"));
    assert(ui_has_text(ui, "Running…"));
    assert(ui_has_text(ui, "Attempt failed"));
    assert(ui_has_text(ui, "src/checkout.rs")); // fallback diff_file when omitted

    // --- Dark theme ---
    ui.reduced_motion = true;
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::sync_theme_to_ui(ui);
    ui.reduced_motion = true;
    var pa_dark = kui_parallel_attempts::new("pa-dark");
    pa_frame(pa_dark, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "Best of 4"));
    assert(ui_has_text(ui, "Active patch"));
    assert_no_horizontal_overflow(ui, 1280.0);
    kui::reset_theme();
    kui::sync_theme_to_ui(ui);
    ui.reduced_motion = true;

    // --- Chinese localization via `kui::set_ui_language(Chinese)` ---
    kui::set_ui_language(kui::UiLanguage.Chinese);
    ui.chinese = false;
    var pa_zh = kui_parallel_attempts::new("pa-zh");
    let zb = kui_parallel_attempts::root_eid("pa-zh");
    pa_frame(pa_zh, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "4 路择优"));
    assert(ui_has_text(ui, "修复结账页偶发失败测试"));
    assert(ui_has_text(ui, "/ 4 已完成"));
    assert(ui_has_text(ui, "重跑"));
    assert(ui_has_text(ui, "最佳"));
    assert(ui_has_text(ui, "已采用"));
    assert(ui_has_text(ui, "失败"));
    assert(ui_has_text(ui, "当前采用补丁"));
    assert(ui_has_text(ui, "20/20 压测全绿 · 零重复扣款"));

    // Hover non-picked Done row in Chinese -> `"选用此方案"` hover pill!
    hover_eid(ui, kui_parallel_attempts::row_eid(zb, "att-openai"));
    pa_frame(pa_zh, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "选用此方案"));

    // Empty state in Chinese via `ui.chinese = true` (with global language back to English)
    kui::set_ui_language(kui::UiLanguage.English);
    ui.chinese = true;
    var pa_zh_empty = kui_parallel_attempts::new("pa-zh-emp").with_empty(true);
    pa_frame(pa_zh_empty, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "暂无并行尝试"));
    assert(ui_has_text(ui, "启动 4 路竞速示例"));
    ui.chinese = false;

    // --- Session-isolated `demo(ui)` across preview slots 0 and 1 ---
    var ui0 = kui_ui::Ui { .. };
    var ui1 = kui_ui::Ui { .. };
    var dl0 = kui_ui::DrawList { .. };
    var dl1 = kui_ui::DrawList { .. };
    kui::init(ui0);
    kui::init(ui1);
    ui0.reduced_motion = true;
    ui1.reduced_motion = true;
    ui0.preview_slot = 0;
    ui1.preview_slot = 1;

    pa_demo_frame(ui0, dl0, 1280.0, 760.0);
    pa_demo_frame(ui1, dl1, 1280.0, 760.0);
    assert(ui_has_text(ui0, "— Claude Opus 4.6"));
    assert(ui_has_text(ui1, "— Claude Opus 4.6"));

    // Click GPT-5 in slot 0 -> slot 0 switches to GPT-5, slot 1 remains isolated on Claude Opus 4.6!
    let slot0_base = kui_parallel_attempts::root_eid("parallel-attempts");
    click_eid(ui0, kui_parallel_attempts::row_eid(slot0_base, "att-openai"));
    pa_demo_frame(ui0, dl0, 1280.0, 760.0);
    pa_demo_frame(ui1, dl1, 1280.0, 760.0);
    assert(ui_has_text(ui0, "— GPT-5"));
    assert(ui_has_text(ui1, "— Claude Opus 4.6"));
}

fn main() {
    test_rust_unit_crowns_highest_scored_done_attempt_and_ignores_failed();
    test_rust_unit_auto_crowns_winner_and_switches_on_pick();
    test_dynamic_2_and_6_attempts_and_builders();
    test_geometry_hover_pill_undimming_and_monospace_diff();
    test_live_race_animations_and_reduced_motion();
    test_aria_roving_tabindex_and_keyboard_navigation();
    test_responsive_desktop_and_mobile_layout();
    test_loading_empty_dark_bilingual_and_demo_isolation();
    print("parallel_attempts_test: all 8 suites passed");
}
