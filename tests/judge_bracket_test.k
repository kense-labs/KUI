// Comprehensive parity tests for KUI `judge-bracket` (JudgeBracket):
//   1. Direct 1:1 port of Rust GPUI unit test:
//      - `judge_bracket_advances_rounds_crowns_champion_and_picks_winner`
//   2. Full stateful API, fluent builders, and dynamic 2-seed / 4-seed / 8-seed brackets:
//      - `BracketContender`, `MatchVerdict`, `MatchKey`, `VerdictEntry`, `JudgeBracketEvent`
//      - `with_title`, `with_task`, `with_judge`, `with_contenders` (2/4/8), `with_verdicts`,
//        `with_decided_count`, `with_live`, `with_loading`, `with_empty`
//      - `champion()`, `select_match`, `step_tournament`, `reset`, `pick_winner`, `events`, `drain_events`
//      - Exact geometry: 40px slots, 100px round-0 stride (`bracket_h`: 84 / 184 / 384), `max_w(720)`, NO `max_h(484)` clipping
//   3. Connected-branch hover spotlight (`hovered_match`, `is_lineage`, sprung match opacities `0.34`,
//      arm visibility `0.28`, blue spotlight mix & pulse) & two-pass arm layering (Lost/Open first, Won/ChampPath on top)
//   4. Click-to-select (clicking already-selected match keeps it selected), footer controls (`Next match`,
//      `Pause`/`Auto`, `Use ...`), and full keyboard navigation (`Left`, `Right`, `Up`, `Down`, `Return`/`Space`, `Escape`)
//   5. Responsive layout: desktop (`1280x760` 3-column bracket + side-by-side answer cards) vs stacked mobile
//      (`390x760` vertical match stack + vertical answer cards, zero horizontal overflow across all states)
//   6. Animations (`pro_shimmer_text`, `pro_fold`, `pro_view_transition`, `pro_check_draw`, `pro_rolling_value`,
//      `pro_swap_label`), live auto-advance (`1.85s`/`4.2s`), reduced motion (`ui.reduced_motion` & `kui::disabled_motion()`),
//      and auto-expiring floating `.overlay()` `pro_timed_toast` (zero layout shift + hover pause + 2.6s expiry)
//   7. Loading skeletons, empty state + `"Load 8-seed bracket"` CTA, Dark theme, EN/ZH localization
//      (via both `ui.chinese` and `kui::UiLanguage.Chinese`), and session-isolated `demo(ui)` starting at `demo_decided = 0`.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.judge_bracket;

fn jb_frame(
    jb: kui_judge_bracket::JudgeBracket&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = jb.render(ui);
    let root = kui_ui::div(ui).w_full().min_h(h).flex_col().child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn jb_demo_frame(
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = kui_judge_bracket::demo(ui);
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

fn ui_count_canvas_verts_for(ui: const kui_ui::Ui&, target: u64) -> i64 {
    let ni = find_node_by_eid(ui, target);
    if ni < 0 { return 0; }
    let nd .= ui.nodes[ni];
    if nd.payload == kui_ui::NodePayloadKind.CustomTris { return nd.tri_count; }
    0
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

// 1. Direct port of Rust `judge_bracket_advances_rounds_crowns_champion_and_picks_winner`
fn test_rust_unit_judge_bracket_advances_rounds_crowns_champion_and_picks_winner() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);
    kui::set_ui_language(kui::UiLanguage.English);

    var jb = kui_judge_bracket::new("test-judge-bracket");
    assert(jb.demo_decided == 0);
    assert(jb.live);
    let _, has_c0 = jb.champion();
    assert(!has_c0);

    // Advance through all 7 matches (4 QF + 2 SF + 1 Final)
    var step_i: i64 = 0;
    while step_i < 7 {
        jb.step_tournament();
        step_i += 1;
    }
    assert(jb.demo_decided == 7);
    let champ, has_champ = jb.champion();
    assert(has_champ);
    assert(champ.id == "idempotency");
    assert(champ.name == "Idempotency key");

    jb.select_match(kui_judge_bracket::match_key(1, 1));
    assert(jb.has_selected_match);
    assert(jb.selected_match.round == 1 && jb.selected_match.index == 1);

    jb.pick_winner(champ);
    assert(jb.has_toast);
    assert(jb.toast_msg == "Selected winner: Idempotency key");

    jb.reset();
    assert(jb.demo_decided == 0);
    assert(!jb.has_selected_match);
    let _, has_c1 = jb.champion();
    assert(!has_c1);

    // Verify all 10 typed events in exact chronological order
    let evs = jb.drain_events();
    assert(evs.len == 10);
    var si: i64 = 0;
    while si < 7 {
        let ok_s = match evs[si] {
            StepAdvanced sa => sa.decided_count == si + 1,
            _ => false,
        };
        assert(ok_s);
        si += 1;
    }
    let ok_sel = match evs[7] {
        MatchSelected ms => ms.key.round == 1 && ms.key.index == 1,
        _ => false,
    };
    let ok_pick = match evs[8] {
        WinnerPicked wp => wp.contender.id == "idempotency",
        _ => false,
    };
    let ok_rst = match evs[9] {
        Reset => true,
        _ => false,
    };
    assert(ok_sel && ok_pick && ok_rst);
    assert(jb.events().len == 0);

    // Stepping past 7 wraps cleanly back to 0
    var w_i: i64 = 0;
    while w_i < 8 {
        jb.step_tournament();
        w_i += 1;
    }
    assert(jb.demo_decided == 0);
}

// 2. Dynamic 2-seed, 4-seed, and 8-seed brackets, fluent builders, and exact geometry
fn test_dynamic_2_4_8_seed_brackets_and_exact_geometry() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 10.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    // --- 2-seed bracket (1 round: Final, bracket_h = 84) ---
    var seeds2: kui_judge_bracket::BracketContender[..2] = [];
    seeds2.push(kui_judge_bracket::new("c-alpha", "Alpha patch", "claude", "Sonnet · +6 −2", "return alpha();"));
    seeds2.push(kui_judge_bracket::new("c-beta", "Beta patch", "gpt", "GPT-5 · +14 −5", "return beta();"));
    var verdicts2: kui_judge_bracket::VerdictEntry[..2] = [];
    verdicts2.push(kui_judge_bracket::verdict_entry(
        kui_judge_bracket::new(0, 0),
        kui_judge_bracket::new("c-alpha", [9.2, 7.4], "Alpha patch is cleaner and passes all unit checks."),
    ));

    var jb2 = kui_judge_bracket::new("jb-2seed")
        .with_title("Code Eval")
        .with_task("Pick the faster cache invalidation strategy")
        .with_judge("Gemini 3 Pro")
        .with_contenders(seeds2)
        .with_verdicts(verdicts2);

    assert(jb2.effective_seed_count() == 2);
    assert(jb2.total_rounds() == 1);
    assert(!jb2.live);
    let ch2, has_ch2 = jb2.champion();
    assert(has_ch2 && ch2.id == "c-alpha");

    jb_frame(jb2, ui, dl, 1280.0, 760.0);
    let b2 = kui_judge_bracket::root_eid("jb-2seed");
    assert(ui_has_text(ui, "Code Eval"));
    assert(ui_has_text(ui, "Pick the faster cache invalidation strategy"));
    assert(ui_has_text(ui, "Final"));
    assert(!ui_has_text(ui, "Quarterfinal"));
    assert(!ui_has_text(ui, "Semifinal"));
    assert(ui_has_text(ui, "1/1"));
    assert(ui_has_text(ui, "Judged by Gemini 3 Pro"));
    assert(ui_has_text(ui, "Alpha patch is cleaner and passes all unit checks."));
    assert(ui_has_text(ui, "Use champion: Alpha patch"));
    // Controlled `with_verdicts` hides built-in walkthrough buttons (`Next match`, `Auto`/`Pause`)
    assert(!ui_has_text(ui, "Next match"));
    let canvas2 = ui.bounds_of(kui_judge_bracket::bracket_canvas_eid(b2));
    assert(abs(canvas2.size.height - 84.0) < 1.0);
    assert(abs(canvas2.size.width - 224.0) < 1.0);

    // --- 4-seed bracket (2 rounds: Semifinal -> Final, bracket_h = 184) ---
    var seeds4: kui_judge_bracket::BracketContender[..4] = [];
    seeds4.push(kui_judge_bracket::contender_new("s1", "Seed One", "claude", "meta 1", "code 1"));
    seeds4.push(kui_judge_bracket::contender_new("s2", "Seed Two", "gpt", "meta 2", "code 2"));
    seeds4.push(kui_judge_bracket::contender_new("s3", "Seed Three", "gemini", "meta 3", "code 3"));
    seeds4.push(kui_judge_bracket::contender_new("s4", "Seed Four", "mistral", "meta 4", "code 4"));
    var verdicts4: kui_judge_bracket::VerdictEntry[..4] = [];
    verdicts4.push(kui_judge_bracket::verdict_entry(
        kui_judge_bracket::match_key(0, 0),
        kui_judge_bracket::verdict_new("s1", [9.1, 6.5], "Seed One wins SF1."),
    ));
    verdicts4.push(kui_judge_bracket::verdict_entry(
        kui_judge_bracket::match_key(0, 1),
        kui_judge_bracket::verdict_new("s4", [7.0, 8.6], "Seed Four wins SF2."),
    ));

    var jb4 = kui_judge_bracket::new("jb-4seed")
        .with_judge("Opus Eval")
        .with_contenders(seeds4)
        .with_verdicts(verdicts4, true, kui_judge_bracket::match_key(1, 0));

    assert(jb4.effective_seed_count() == 4);
    assert(jb4.total_rounds() == 2);
    let _, has_ch4 = jb4.champion();
    assert(!has_ch4);

    jb_frame(jb4, ui, dl, 1280.0, 760.0);
    let b4 = kui_judge_bracket::root_eid("jb-4seed");
    assert(ui_has_text(ui, "Semifinal"));
    assert(ui_has_text(ui, "Final"));
    assert(!ui_has_text(ui, "Quarterfinal"));
    assert(ui_has_text(ui, "2/3"));
    assert(ui_has_text(ui, "Judging"));
    assert(ui_has_text(ui, "Opus Eval is comparing…"));
    let canvas4 = ui.bounds_of(kui_judge_bracket::bracket_canvas_eid(b4));
    assert(abs(canvas4.size.height - 184.0) < 1.0);
    assert(abs(canvas4.size.width - 492.0) < 1.0);

    // --- 8-seed bracket (3 rounds, bracket_h = 384, exact slot & stride geometry, no max_h(484) clip) ---
    var jb8 = kui_judge_bracket::new("jb-8seed")
        .with_decided_count(5)
        .with_live(false);
    assert(jb8.effective_seed_count() == 8);
    assert(jb8.total_rounds() == 3);

    jb_frame(jb8, ui, dl, 1280.0, 760.0);
    let b8 = kui_judge_bracket::root_eid("jb-8seed");
    let root_b = ui.bounds_of(b8);
    let canvas8 = ui.bounds_of(kui_judge_bracket::bracket_canvas_eid(b8));
    let panel8 = ui.bounds_of(kui_judge_bracket::panel_eid(b8));
    assert(root_b.size.width <= 720.5);
    assert(abs(canvas8.size.height - 384.0) < 1.0);
    // Root height MUST NOT be capped at 484px — panel sits fully visible below the 384px bracket!
    assert(root_b.size.height > 540.0);
    assert(panel8.origin.y >= canvas8.origin.y + canvas8.size.height);
    assert(panel8.size.height > 120.0);

    // Verify exact round match box heights: R0 = 84px (40+4+40), R1 = 140px, R2 = 240px, R0 stride = 100px
    let m00 = ui.bounds_of(kui_judge_bracket::mbtn_eid(b8, 0, 0));
    let m01 = ui.bounds_of(kui_judge_bracket::mbtn_eid(b8, 0, 1));
    let m10 = ui.bounds_of(kui_judge_bracket::mbtn_eid(b8, 1, 0));
    let m20 = ui.bounds_of(kui_judge_bracket::mbtn_eid(b8, 2, 0));
    assert(abs(m00.size.height - 84.0) < 1.0);
    assert(abs((m01.origin.y - m00.origin.y) - 100.0) < 1.0);
    assert(abs(m10.size.height - 140.0) < 1.0);
    assert(abs(m20.size.height - 240.0) < 1.0);
    assert(ui_has_text(ui, "5/7"));

    // Non-power-of-two contender counts round down cleanly to 2 or 4 seeds (exact Rust `effective_seed_count`)
    var seeds3: kui_judge_bracket::BracketContender[..3] = [];
    seeds3.push(seeds4[0]);
    seeds3.push(seeds4[1]);
    seeds3.push(seeds4[2]);
    let jb3 = kui_judge_bracket::new("jb-3seed").with_contenders(seeds3);
    assert(jb3.effective_seed_count() == 2 && jb3.total_rounds() == 1);
    var seeds5: kui_judge_bracket::BracketContender[..5] = [];
    seeds5.push(seeds4[0]);
    seeds5.push(seeds4[1]);
    seeds5.push(seeds4[2]);
    seeds5.push(seeds4[3]);
    seeds5.push(seeds2[0]);
    let jb5 = kui_judge_bracket::new("jb-5seed").with_contenders(seeds5);
    assert(jb5.effective_seed_count() == 4 && jb5.total_rounds() == 2);
}

// 3. Connected-branch hover spotlight (`hovered_match`, `is_lineage`, sprung opacities) & 2-pass arm layering
fn test_connected_branch_hover_spotlight_and_two_pass_arms() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui::theme_global_mut().reduced_motion = false;
    kui_ui::set_test_clock(true, 50.0);
    defer kui_ui::set_test_clock(false);
    defer { kui::theme_global_mut().reduced_motion = false; }

    // Direct verification of `is_lineage` binary-tree predicate
    assert(kui_judge_bracket::is_lineage(kui_judge_bracket::match_key(0, 0), kui_judge_bracket::match_key(1, 0)));
    assert(kui_judge_bracket::is_lineage(kui_judge_bracket::match_key(0, 1), kui_judge_bracket::match_key(1, 0)));
    assert(!kui_judge_bracket::is_lineage(kui_judge_bracket::match_key(0, 2), kui_judge_bracket::match_key(1, 0)));
    assert(!kui_judge_bracket::is_lineage(kui_judge_bracket::match_key(0, 3), kui_judge_bracket::match_key(1, 0)));
    assert(kui_judge_bracket::is_lineage(kui_judge_bracket::match_key(1, 0), kui_judge_bracket::match_key(2, 0)));
    assert(!kui_judge_bracket::is_lineage(kui_judge_bracket::match_key(1, 1), kui_judge_bracket::match_key(1, 0)));

    var jb = kui_judge_bracket::new("jb-spot")
        .with_decided_count(7)
        .with_live(false);
    let base = kui_judge_bracket::root_eid("jb-spot");

    // Frame 1: no hover -> all matches at opacity 1.0, arms canvas has rounded connector + pulse verts
    jb_frame(jb, ui, dl, 1280.0, 760.0);
    let arm_verts_champ = ui_count_canvas_verts_for(ui, kui_judge_bracket::bracket_arms_eid(base));
    assert(arm_verts_champ > 100);
    let n_02_rest = find_node_by_eid(ui, kui_judge_bracket::mbtn_eid(base, 0, 2));
    assert(n_02_rest >= 0 && abs(ui.nodes[n_02_rest].style.opacity - 1.0) < 0.01);

    // Verify 2-pass arm layering in `build_arms_list` (6 pairs = 12 arms: ChampPath + Won + Lost)
    let matches_now = kui_judge_bracket::build_matches(jb);
    let centers_now = kui_judge_bracket::compute_slot_centers(8, 3);
    let champ_now, has_ch = jb.champion();
    assert(has_ch);
    let empty_cids: kui_judge_bracket::ContenderIdBuf[..2] = [];
    let arms_rest = kui_judge_bracket::build_arms_list(
        ui, base, 8, 3, matches_now, centers_now, 221.33, 28.0,
        true, champ_now.id, false, kui_judge_bracket::MatchKey {}, empty_cids,
    );
    assert(arms_rest.len == 12);
    // QF0 upper (`idempotency`) is ChampPath; QF0 lower (`retry-guard`) is Lost
    assert(arms_rest[0].state == kui_judge_bracket::ArmState.ChampPath);
    assert(arms_rest[1].state == kui_judge_bracket::ArmState.Lost);
    // QF1 upper (`row-lock`) is Won; QF1 lower (`no-retries`) is Lost
    assert(arms_rest[2].state == kui_judge_bracket::ArmState.Won);
    assert(arms_rest[3].state == kui_judge_bracket::ArmState.Lost);
    // SF0 upper (`idempotency`) is ChampPath; SF0 lower (`row-lock`) is Lost
    assert(arms_rest[8].state == kui_judge_bracket::ArmState.ChampPath);
    assert(arms_rest[9].state == kui_judge_bracket::ArmState.Lost);

    // Direct 2-pass arm layering check: even though `arms[0]` is `ChampPath` (blue), Pass 1 paints ALL Lost/Open
    // arms first (`rail_col` gray) and Pass 2 paints Won & ChampPath arms cleanly on top afterward!
    let arm_ni = find_node_by_eid(ui, kui_judge_bracket::bracket_arms_eid(base));
    assert(arm_ni >= 0);
    let arm_nd .= ui.nodes[arm_ni];
    assert(arm_nd.tri_count > 100);
    let first_v = ui.custom_verts[arm_nd.tri_start];
    assert(first_v.r > 0.80 && abs(first_v.r - first_v.b) < 0.05);
    var first_blue_rel: i64 = -1;
    var vi: i64 = 0;
    while vi < arm_nd.tri_count {
        let vtx = ui.custom_verts[arm_nd.tri_start + vi];
        if vtx.b > vtx.r + 0.40 {
            first_blue_rel = vi;
            break;
        }
        vi += 1;
    }
    // ChampPath blue vertices MUST appear strictly after Pass 1's Lost dashed arms!
    assert(first_blue_rel > 20);

    // Hover Semifinal 1 `(1, 0)` (contains `idempotency` & `row-lock`)
    hover_eid(ui, kui_judge_bracket::mbtn_eid(base, 1, 0));
    jb_frame(jb, ui, dl, 1280.0, 760.0);
    assert(jb.has_hovered_match && jb.hovered_match.round == 1 && jb.hovered_match.index == 0);
    assert(ui.needs_redraw);

    // Advance spring past 0.30s so match opacities & arm visibility settle
    kui_ui::advance_test_clock(0.35);
    jb_frame(jb, ui, dl, 1280.0, 760.0);

    // Lineage matches `(0,0)`, `(0,1)`, `(1,0)`, `(2,0)` stay lit (`1.0`); unrelated `(0,2)`, `(0,3)`, `(1,1)` dim to `0.34`!
    let n_00 = find_node_by_eid(ui, kui_judge_bracket::mbtn_eid(base, 0, 0));
    let n_01 = find_node_by_eid(ui, kui_judge_bracket::mbtn_eid(base, 0, 1));
    let n_10 = find_node_by_eid(ui, kui_judge_bracket::mbtn_eid(base, 1, 0));
    let n_20 = find_node_by_eid(ui, kui_judge_bracket::mbtn_eid(base, 2, 0));
    let n_02 = find_node_by_eid(ui, kui_judge_bracket::mbtn_eid(base, 0, 2));
    let n_03 = find_node_by_eid(ui, kui_judge_bracket::mbtn_eid(base, 0, 3));
    let n_11 = find_node_by_eid(ui, kui_judge_bracket::mbtn_eid(base, 1, 1));
    assert(ui.nodes[n_00].style.opacity > 0.95);
    assert(ui.nodes[n_01].style.opacity > 0.95);
    assert(ui.nodes[n_10].style.opacity > 0.95);
    assert(ui.nodes[n_20].style.opacity > 0.95);
    assert(abs(ui.nodes[n_02].style.opacity - 0.34) < 0.05);
    assert(abs(ui.nodes[n_03].style.opacity - 0.34) < 0.05);
    assert(abs(ui.nodes[n_11].style.opacity - 0.34) < 0.05);

    // Verify arm spotlight springs: arm 0 (`idempotency` QF0->SF0) & arm 2 (`row-lock` QF1->SF0) have `vis_a ~ 1.0, spt_a ~ 1.0`,
    // while unrelated arm 4 (QF2->SF1) dims to `vis_a ~ 0.28, spt_a ~ 0.0`!
    let spt_cids = kui_judge_bracket::collect_spotlight_cids(matches_now, true, kui_judge_bracket::match_key(1, 0));
    let arms_hov = kui_judge_bracket::build_arms_list(
        ui, base, 8, 3, matches_now, centers_now, 221.33, 28.0,
        true, champ_now.id, true, kui_judge_bracket::match_key(1, 0), spt_cids,
    );
    assert(arms_hov[0].vis_a > 0.95 && arms_hov[0].spt_a > 0.90);
    assert(arms_hov[2].vis_a > 0.95 && arms_hov[2].spt_a > 0.90);
    assert(abs(arms_hov[4].vis_a - 0.28) < 0.05 && arms_hov[4].spt_a < 0.05);

    // Move away -> spotlight clears and dimmed matches spring back to `1.0`
    move_away(ui);
    jb_frame(jb, ui, dl, 1280.0, 760.0);
    assert(!jb.has_hovered_match);
    kui_ui::advance_test_clock(0.35);
    jb_frame(jb, ui, dl, 1280.0, 760.0);
    let n_02_back = find_node_by_eid(ui, kui_judge_bracket::mbtn_eid(base, 0, 2));
    assert(ui.nodes[n_02_back].style.opacity > 0.95);
}

// 4. Click semantics (stays selected), footer buttons, and keyboard navigation (`Left`/`Right`/`Up`/`Down`/`Escape`/`Return`)
fn test_click_selection_footer_buttons_and_keyboard_navigation() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var jb = kui_judge_bracket::new("jb-kbd").with_decided_count(4).with_live(true);
    let base = kui_judge_bracket::root_eid("jb-kbd");
    jb_frame(jb, ui, dl, 1280.0, 760.0);

    // Click Quarterfinal 2 `(0, 1)` -> selects `(0, 1)`
    click_eid(ui, kui_judge_bracket::mbtn_eid(base, 0, 1));
    jb_frame(jb, ui, dl, 1280.0, 760.0);
    assert(jb.has_selected_match && jb.selected_match.round == 0 && jb.selected_match.index == 1);
    assert(ui_has_text(ui, "Quarterfinal 2"));

    // Clicking the SAME selected match `(0, 1)` again MUST keep it selected (matching Rust, NOT toggle off!)
    click_eid(ui, kui_judge_bracket::mbtn_eid(base, 0, 1));
    jb_frame(jb, ui, dl, 1280.0, 760.0);
    assert(jb.has_selected_match && jb.selected_match.round == 0 && jb.selected_match.index == 1);

    // Keyboard Down -> `(0, 2)`
    press_key(ui, "Down");
    jb_frame(jb, ui, dl, 1280.0, 760.0);
    assert(jb.selected_match.round == 0 && jb.selected_match.index == 2);
    assert(ui_has_text(ui, "Quarterfinal 3"));

    // Keyboard Up -> `(0, 1)`
    press_key(ui, "Up");
    jb_frame(jb, ui, dl, 1280.0, 760.0);
    assert(jb.selected_match.round == 0 && jb.selected_match.index == 1);

    // Keyboard Right -> `(1, 0)` (`1 / 2 == 0`)
    press_key(ui, "Right");
    jb_frame(jb, ui, dl, 1280.0, 760.0);
    assert(jb.selected_match.round == 1 && jb.selected_match.index == 0);
    assert(ui_has_text(ui, "Semifinal 1"));

    // Keyboard Right -> `(2, 0)` (Final)
    press_key(ui, "Right");
    jb_frame(jb, ui, dl, 1280.0, 760.0);
    assert(jb.selected_match.round == 2 && jb.selected_match.index == 0);
    assert(ui_has_text(ui, "Waiting for earlier round"));

    // Keyboard Left -> `(1, 0)`, then Down -> `(1, 1)`, then Left -> `(0, 2)` (`1 * 2 == 2`)
    press_key(ui, "Left");
    jb_frame(jb, ui, dl, 1280.0, 760.0);
    assert(jb.selected_match.round == 1 && jb.selected_match.index == 0);
    press_key(ui, "Down");
    jb_frame(jb, ui, dl, 1280.0, 760.0);
    assert(jb.selected_match.round == 1 && jb.selected_match.index == 1);
    press_key(ui, "Left");
    jb_frame(jb, ui, dl, 1280.0, 760.0);
    assert(jb.selected_match.round == 0 && jb.selected_match.index == 2);

    // Keyboard Escape -> clears `has_selected_match` back to live judging (`Semifinal 1`)
    press_key(ui, "Escape");
    jb_frame(jb, ui, dl, 1280.0, 760.0);
    assert(!jb.has_selected_match);
    assert(ui_has_text(ui, "Semifinal 1"));

    // Keyboard Space on root -> locks onto active judging `(1, 0)`
    ui.set_focus(base, true);
    press_key(ui, "Space");
    jb_frame(jb, ui, dl, 1280.0, 760.0);
    assert(jb.has_selected_match && jb.selected_match.round == 1 && jb.selected_match.index == 0);

    // Footer `Next match` button -> pauses `live`, clears manual selection, advances `demo_decided` 4 -> 5
    click_eid(ui, kui_judge_bracket::step_btn_eid(base));
    jb_frame(jb, ui, dl, 1280.0, 760.0);
    assert(!jb.live);
    assert(!jb.has_selected_match);
    assert(jb.demo_decided == 5);
    assert(ui_has_text(ui, "Auto"));

    // Footer `Auto` / `Pause` button toggles `live` back on
    click_eid(ui, kui_judge_bracket::live_btn_eid(base));
    jb_frame(jb, ui, dl, 1280.0, 760.0);
    assert(jb.live);
    assert(ui_has_text(ui, "Pause"));
}

// 5. Responsive layout: desktop (`1280x760`) vs stacked mobile (`390x760`, zero horizontal overflow)
fn test_responsive_desktop_and_stacked_mobile() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var jb = kui_judge_bracket::new("jb-resp").with_decided_count(7).with_live(false);
    let base = kui_judge_bracket::root_eid("jb-resp");

    // Desktop `1280x760`: columns layout (`mbtn` present, `mstack` absent), side-by-side answer cards
    jb_frame(jb, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_judge_bracket::bracket_canvas_eid(base)) >= 0);
    assert(find_node_by_eid(ui, kui_judge_bracket::mbtn_eid(base, 0, 0)) >= 0);
    assert(find_node_by_eid(ui, kui_judge_bracket::mstack_eid(base, 0, 0)) < 0);
    assert_no_horizontal_overflow(ui, 1280.0);
    let ans_u_desk = ui.bounds_of(kui_judge_bracket::ans_card_eid(base, true));
    let ans_l_desk = ui.bounds_of(kui_judge_bracket::ans_card_eid(base, false));
    // Side-by-side: lower card is to the RIGHT of upper card on the same row
    assert(ans_l_desk.origin.x > ans_u_desk.origin.x + 100.0);
    assert(abs(ans_l_desk.origin.y - ans_u_desk.origin.y) < 4.0);

    // Narrow Mobile `390x760`: stacked layout (`mstack` present, `bracket_canvas` absent), vertical answer cards, ZERO overflow
    jb_frame(jb, ui, dl, 390.0, 760.0);
    jb_frame(jb, ui, dl, 390.0, 760.0);
    assert(find_node_by_eid(ui, kui_judge_bracket::bracket_canvas_eid(base)) < 0);
    assert(find_node_by_eid(ui, kui_judge_bracket::mstack_eid(base, 0, 0)) >= 0);
    assert(find_node_by_eid(ui, kui_judge_bracket::mstack_eid(base, 2, 0)) >= 0);
    assert_no_horizontal_overflow(ui, 390.0);
    let ans_u_mob = ui.bounds_of(kui_judge_bracket::ans_card_eid(base, true));
    let ans_l_mob = ui.bounds_of(kui_judge_bracket::ans_card_eid(base, false));
    // Stacked: lower card is BELOW upper card at the same x column
    assert(ans_l_mob.origin.y > ans_u_mob.origin.y + 40.0);
    assert(abs(ans_l_mob.origin.x - ans_u_mob.origin.x) < 4.0);

    // Clicking a stacked match button selects it cleanly
    click_eid(ui, kui_judge_bracket::mstack_eid(base, 0, 2));
    jb_frame(jb, ui, dl, 390.0, 760.0);
    assert(jb.has_selected_match && jb.selected_match.round == 0 && jb.selected_match.index == 2);
    assert_no_horizontal_overflow(ui, 390.0);

    // Picking winner on stacked 390px mobile triggers floating toast with zero horizontal overflow
    jb_frame(jb, ui, dl, 390.0, 1600.0);
    click_eid(ui, kui_judge_bracket::pick_btn_eid(base));
    jb_frame(jb, ui, dl, 390.0, 1600.0);
    assert(ui_has_text(ui, "Selected winner: State machine"));
    assert_no_horizontal_overflow(ui, 390.0);
}

// 6. Auto-advance (`1.85s` / `4.2s`), reduced motion bug fix, `pro_fold`, & auto-expiring floating toast
fn test_auto_advance_reduced_motion_and_floating_toast_expiry() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui::theme_global_mut().reduced_motion = false;
    kui_ui::set_test_clock(true, 200.0);
    defer kui_ui::set_test_clock(false);
    defer { kui::theme_global_mut().reduced_motion = false; }

    var jb = kui_judge_bracket::new("jb-anim");
    let base = kui_judge_bracket::root_eid("jb-anim");
    assert(jb.demo_decided == 0 && jb.live);

    // Frame at t = 200.0 -> judging QF1, requests RAF
    jb_frame(jb, ui, dl, 1280.0, 760.0);
    assert(jb.demo_decided == 0);
    assert(ui.needs_redraw);

    // At +1.0s (< 1.85s) -> still at 0
    kui_ui::advance_test_clock(1.0);
    jb_frame(jb, ui, dl, 1280.0, 760.0);
    assert(jb.demo_decided == 0);

    // At +1.90s (>= 1.85s) -> auto-advances to 1!
    kui_ui::advance_test_clock(0.90);
    jb_frame(jb, ui, dl, 1280.0, 760.0);
    assert(jb.demo_decided == 1);

    // At champion (`demo_decided = 7`): holds for `4.2s` before wrapping back to 0!
    jb.demo_decided = 7;
    jb.step_started = kui_ui::now_secs();
    jb_frame(jb, ui, dl, 1280.0, 760.0);
    assert(jb.demo_decided == 7);
    kui_ui::advance_test_clock(3.0);
    jb_frame(jb, ui, dl, 1280.0, 760.0);
    assert(jb.demo_decided == 7);
    kui_ui::advance_test_clock(1.3);
    jb_frame(jb, ui, dl, 1280.0, 760.0);
    assert(jb.demo_decided == 0);

    // --- Floating auto-expiring toast (zero layout shift + hover pause + 2.6s expiry) ---
    jb.live = false;
    jb.demo_decided = 7;
    jb_frame(jb, ui, dl, 1280.0, 960.0);
    let h_before = ui.bounds_of(base).size.height;

    click_eid(ui, kui_judge_bracket::pick_btn_eid(base));
    jb_frame(jb, ui, dl, 1280.0, 960.0);
    let h_with_toast = ui.bounds_of(base).size.height;
    assert(ui_has_text(ui, "Selected winner: Idempotency key"));
    // Floating `.overlay()` toast MUST NOT shift root height!
    assert(abs(h_with_toast - h_before) < 1.0);

    // Hovering toast pauses expiry even past 3.0s
    hover_eid(ui, kui_judge_bracket::toast_eid(base));
    jb_frame(jb, ui, dl, 1280.0, 960.0);
    kui_ui::advance_test_clock(3.0);
    jb_frame(jb, ui, dl, 1280.0, 960.0);
    assert(ui_has_text(ui, "Selected winner: Idempotency key"));

    // Move away and advance 2.7s -> toast expires completely!
    move_away(ui);
    jb_frame(jb, ui, dl, 1280.0, 960.0);
    kui_ui::advance_test_clock(2.7);
    jb_frame(jb, ui, dl, 1280.0, 960.0);
    assert(!ui_has_text(ui, "Selected winner: Idempotency key"));
    assert(!jb.has_toast);

    // --- `pro_fold` verdict reason & `pro_view_transition` panel switch ---
    jb.demo_decided = 1;
    jb.select_match(kui_judge_bracket::match_key(0, 0));
    jb_frame(jb, ui, dl, 1280.0, 960.0);
    kui_ui::advance_test_clock(0.30);
    jb_frame(jb, ui, dl, 1280.0, 960.0);
    assert(find_node_by_eid(ui, kui_judge_bracket::verdict_fold_eid(base)) >= 0);
    assert(ui_has_text(ui, "Enforces single-charge semantics"));

    // Switching to undecided `(2, 0)` triggers `pro_view_transition` + `pro_fold` closing transition while retaining cached reason
    jb.select_match(kui_judge_bracket::match_key(2, 0));
    kui_ui::advance_test_clock(0.05);
    jb_frame(jb, ui, dl, 1280.0, 960.0);
    assert(ui.needs_redraw);
    assert(find_node_by_eid(ui, kui_judge_bracket::verdict_fold_eid(base)) >= 0);
    // After 0.60s, critically-damped fold spring settles below 0.002 and disappears cleanly
    kui_ui::advance_test_clock(0.60);
    jb_frame(jb, ui, dl, 1280.0, 960.0);
    assert(find_node_by_eid(ui, kui_judge_bracket::verdict_fold_eid(base)) < 0);

    // --- Reduced motion (`ui.reduced_motion = true` AND `kui::disabled_motion()`) ---
    // Verify reduced-motion bug fix: judging slot renders static `p.ink` text (NO `sin(now_t * 5.0)` color pulse, NO RAF!)
    var jb_rm = kui_judge_bracket::new("jb-rm").with_decided_count(0).with_live(true);
    let p_now = kui::pro_palette();
    ui.reduced_motion = true;
    jb_frame(jb_rm, ui, dl, 1280.0, 760.0);
    jb_frame(jb_rm, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);
    // Static full text node (not split into animated shimmer glyphs) with exact `p.ink` color
    let slot_txt_idx = ui_find_text_node(ui, "Idempotency key");
    assert(slot_txt_idx >= 0);
    let c0 = ui.nodes[slot_txt_idx].style.text_color;
    assert(abs(c0.l - p_now.ink.l) < 0.02 && abs(c0.a - p_now.ink.a) < 0.02);
    assert(ui_has_text(ui, "Claude Opus 4.6 is comparing…"));

    // Advance clock by 5.0s under reduced motion: color stays identical, demo_decided does NOT auto-advance!
    kui_ui::advance_test_clock(5.0);
    jb_frame(jb_rm, ui, dl, 1280.0, 760.0);
    assert(jb_rm.demo_decided == 0);
    assert(!ui.needs_redraw);
    let slot_txt_idx2 = ui_find_text_node(ui, "Idempotency key");
    assert(slot_txt_idx2 >= 0);
    let c1 = ui.nodes[slot_txt_idx2].style.text_color;
    assert(abs(c1.h - c0.h) < 0.001 && abs(c1.s - c0.s) < 0.001 && abs(c1.l - c0.l) < 0.001);

    // Global `kui::disabled_motion()` (`theme_global_mut().reduced_motion = true`) also stops motion & RAF!
    ui.reduced_motion = false;
    kui::theme_global_mut().reduced_motion = true;
    var jb_dm = kui_judge_bracket::new("jb-dm").with_decided_count(0).with_live(true);
    jb_frame(jb_dm, ui, dl, 1280.0, 760.0);
    jb_frame(jb_dm, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);
    kui_ui::advance_test_clock(5.0);
    jb_frame(jb_dm, ui, dl, 1280.0, 760.0);
    assert(jb_dm.demo_decided == 0);
    assert(!ui.needs_redraw);
}

// 7. Loading skeletons, empty state + `"Load 8-seed bracket"`, Dark theme, EN/ZH, & session-isolated `demo(ui)`
fn test_loading_empty_dark_locale_and_demo_isolation() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui::theme_global_mut().reduced_motion = false;
    kui_ui::set_test_clock(true, 300.0);
    defer kui_ui::set_test_clock(false);
    defer kui::set_ui_language(kui::UiLanguage.English);
    defer kui::reset_theme();

    // Loading state on desktop & mobile `390x760`
    var jb_load = kui_judge_bracket::new("jb-load").with_loading(true);
    jb_frame(jb_load, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);
    assert(!ui_has_text(ui, "Quarterfinal"));
    assert_no_horizontal_overflow(ui, 1280.0);

    jb_frame(jb_load, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);

    ui.reduced_motion = true;
    jb_frame(jb_load, ui, dl, 1280.0, 760.0);
    jb_frame(jb_load, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);

    // Empty state via `< 2` contenders AND via `with_empty(true)` + `"Load 8-seed bracket"` CTA
    var one_seed: kui_judge_bracket::BracketContender[..1] = [];
    one_seed.push(kui_judge_bracket::contender_new("only", "Solo", "claude", "m", "o"));
    var jb_empty = kui_judge_bracket::new("jb-empty").with_contenders(one_seed).with_empty(true);
    let eb = kui_judge_bracket::root_eid("jb-empty");
    jb_frame(jb_empty, ui, dl, 1280.0, 760.0);
    assert(ui_has_text(ui, "Need at least two contenders"));
    assert(ui_has_text(ui, "Load 8-seed bracket"));
    assert_no_horizontal_overflow(ui, 1280.0);

    jb_frame(jb_empty, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);

    // Click `"Load 8-seed bracket"` CTA -> restores 8 default contenders, clears `empty`, resets to `0`, emits `Reset`
    click_eid(ui, kui_judge_bracket::restore_jb_eid(eb));
    jb_frame(jb_empty, ui, dl, 1280.0, 760.0);
    assert(!jb_empty.empty);
    assert(jb_empty.effective_seed_count() == 8);
    assert(jb_empty.demo_decided == 0);
    assert(ui_has_text(ui, "Quarterfinal"));
    assert(ui_has_text(ui, "0/7"));
    let rev = jb_empty.drain_events();
    assert(rev.len == 1);
    let ok_ev_rst = match rev[0] { Reset => true, _ => false };
    assert(ok_ev_rst);

    // Chinese localization via global `UiLanguage.Chinese` (with `ui.chinese == false`!) + Dark theme
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    ui.dark_mode = true;
    ui.chinese = false;
    kui::set_ui_language(kui::UiLanguage.Chinese);
    jb_empty.demo_decided = 7;
    jb_frame(jb_empty, ui, dl, 1280.0, 960.0);
    assert(ui_has_text(ui, "评审对决"));
    assert(ui_has_text(ui, "修复：支付重试导致客户被重复扣款"));
    assert(ui_has_text(ui, "幂等键校验"));
    assert(ui_has_text(ui, "四分之一决赛"));
    assert(ui_has_text(ui, "半决赛"));
    assert(ui_has_text(ui, "决赛"));
    assert(ui_has_text(ui, "下一场评审"));
    assert(ui_has_text(ui, "选用冠军方案： 幂等键校验"));
    assert_no_horizontal_overflow(ui, 1280.0);

    // Pick winner in ZH -> localized toast `"已选用方案：幂等键校验"`
    click_eid(ui, kui_judge_bracket::pick_btn_eid(eb));
    jb_frame(jb_empty, ui, dl, 1280.0, 960.0);
    assert(ui_has_text(ui, "已选用方案：幂等键校验"));

    // Chinese localization via `ui.chinese = true` (with `UiLanguage.English`) on mobile `390x760`
    kui::set_ui_language(kui::UiLanguage.English);
    ui.chinese = true;
    var jb_zh_empty = kui_judge_bracket::new("jb-zh-empty").with_empty(true);
    jb_frame(jb_zh_empty, ui, dl, 390.0, 760.0);
    assert(ui_has_text(ui, "至少需要两个候选结果"));
    assert(ui_has_text(ui, "加载 8 强对决示例"));
    assert_no_horizontal_overflow(ui, 390.0);

    // Session-isolated `demo(ui)` starts at `demo_decided = 0` (`"0/7"`, NOT `5`!) & isolates slots 0 and 1
    ui.chinese = false;
    kui::theme_global_mut().set_mode(kui::ThemeMode.Light);
    ui.dark_mode = false;
    var ui_a = kui_ui::Ui { .. };
    var ui_b = kui_ui::Ui { .. };
    kui::init(ui_a);
    kui::init(ui_b);
    ui_a.reduced_motion = true;
    ui_b.reduced_motion = true;
    ui_a.preview_slot = 0;
    ui_b.preview_slot = 1;

    jb_demo_frame(ui_a, dl, 1280.0, 760.0);
    jb_demo_frame(ui_b, dl, 1280.0, 760.0);
    // Default demo MUST start at 0 decided matches (`0/7`), matching Rust `JudgeBracket::new`!
    assert(ui_has_text(ui_a, "0/7"));
    assert(ui_has_text(ui_b, "0/7"));
    assert(!ui_has_text(ui_a, "5/7"));

    // Click `Next match` in slot 0 -> slot 0 advances to `1/7`, slot 1 stays at `0/7`!
    let step0 = kui_judge_bracket::step_btn_eid(kui_judge_bracket::root_eid("judge-bracket"));
    click_eid(ui_a, step0);
    jb_demo_frame(ui_a, dl, 1280.0, 760.0);
    jb_demo_frame(ui_b, dl, 1280.0, 760.0);
    assert(ui_has_text(ui_a, "1/7"));
    assert(ui_has_text(ui_b, "0/7"));
}

fn main() {
    test_rust_unit_judge_bracket_advances_rounds_crowns_champion_and_picks_winner();
    test_dynamic_2_4_8_seed_brackets_and_exact_geometry();
    test_connected_branch_hover_spotlight_and_two_pass_arms();
    test_click_selection_footer_buttons_and_keyboard_navigation();
    test_responsive_desktop_and_stacked_mobile();
    test_auto_advance_reduced_motion_and_floating_toast_expiry();
    test_loading_empty_dark_locale_and_demo_isolation();
    print("judge_bracket_test: all 7 suites passed");
}
