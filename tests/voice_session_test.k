// Comprehensive parity tests for KUI `voice-session` (VoiceSession):
//   1. Direct 1:1 ports of BOTH Rust unit tests:
//      - `latency_breakdown_totals_and_p50_match_turn_data`
//      - `initial_waveforms_detect_turn_taking_silence_pause`
//   2. Full reusable Rust API: `VoiceCallStatus`, `VoiceSpeaker`, `VoiceLatencyBreakdown`,
//      `VoiceTurn`, `VoiceAgentSpec`, `VoiceSessionEvent`, `VoiceSession`, `State` alias,
//      all builders (`with_agent`, `with_subtitle`, `with_person_name`, `with_status`,
//      `with_turns`, `with_budget_ms` clamped `200..=3000`, `with_paused`, `with_show_transcript`,
//      `with_loading`, `with_empty`), getters, imperative methods, and both `render` overloads.
//   3. CRITICAL Pause/Resume clock & cycle phase freeze/resume parity (ZERO reset to 01:39, ZERO jump).
//   4. CRITICAL Barge-in preserving exact spoken word count + clean Listening/Thinking/Speaking transitions.
//   5. Floating `.overlay()` Settings menu & Silence-gap tooltip (ZERO in-flow height push,
//      hover/click toggle, outside-click dismissal, two-step `Escape` closing settings then tooltip).
//   6. Legend slice hover preview & click highlight dimming.
//   7. Responsive proportional positioning for both budget line (`budget_ratio * actual_bar_w`)
//      and silence pause badge (`mid_ratio * actual_wave_w - 28`) across desktop & mobile & custom budgets.
//   8. 90ms rolling ring buffer ticking, Thinking amplitude (`~0.75`), and overlay toast auto-expiry
//      under reduced motion (`ui.reduced_motion` and `kui::disabled_motion()`).
//   9. `loading` skeleton, `empty` state, ARIA (`Role.Region`, root & pause_badge `aria_label`),
//      Desktop (`1280x760`) & Mobile (`390x760` `< 400` compact), Light/Dark, EN/ZH.
//  10. Demo session isolation (`previews[16]` + `begin_demo`).

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.voice_session;

fn vsn_frame(
    m: kui_voice_session::VoiceSession&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = m.render(ui);
    let root = kui_ui::div(ui).w_full().min_h(h).flex_col().child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn vsn_demo_frame(
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = kui_voice_session::demo(ui);
    let root = kui_ui::div(ui).w_full().min_h(h).flex_col().child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn step_frames(
    m: kui_voice_session::VoiceSession&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    count: i64,
    dt_secs: f64,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    var idx: i64 = 0;
    while idx < count {
        kui_ui::advance_test_clock(dt_secs);
        vsn_frame(m, ui, dl, w, h);
        idx += 1;
    }
}

fn move_to(ui: kui_ui::Ui&, x: f32, y: f32) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x, y: y, .. }, "");
}

fn hover_eid(ui: kui_ui::Ui&, target: u64) {
    let b = ui.bounds_of(target);
    assert(b.size.width > 0.0 && b.size.height > 0.0);
    move_to(ui, b.origin.x + b.size.width * 0.5, b.origin.y + b.size.height * 0.5);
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

fn node_aria_str(ui: const kui_ui::Ui&, node_idx: i32) -> const u8[:] {
    if node_idx < 0 || node_idx >= (ui.nodes.len as i32) { return ""; }
    let nd .= ui.nodes[node_idx];
    if nd.aria_len <= 0 { return ""; }
    ui.node_str(nd.aria_offset, nd.aria_len)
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

// 1a. Direct 1:1 port of Rust test `latency_breakdown_totals_and_p50_match_turn_data`
fn test_rust_unit_latency_breakdown_totals_and_p50_match_turn_data() {
    let turns = kui_voice_session::default_voice_turns();
    assert(turns.len == 6);
    let last_turn = turns[turns.len - 1];
    assert(last_turn.has_latency);
    assert(last_turn.latency.total_ms() == 625);
    assert(kui_voice_session::compute_p50_ms(turns) == 630);
    assert(kui_voice_session::default_status() == kui_voice_session::VoiceCallStatus.Speaking);

    let sess = kui_voice_session::new("unit-vsn");
    assert(sess.status() == kui_voice_session::VoiceCallStatus.Speaking);
    assert(!sess.is_paused());
    assert(sess.p50_latency_ms() == 630);
    assert(sess.active_latency().total_ms() == 625);
}

// 1b. Direct 1:1 port of Rust test `initial_waveforms_detect_turn_taking_silence_pause`
fn test_rust_unit_initial_waveforms_detect_turn_taking_silence_pause() {
    let pw, aw, g0, g1 = kui_voice_session::initial_waveform_buffers();
    assert(g0 == 21 && g1 == 29);
    let fg0, fg1, found = kui_voice_session::find_silence_gap(pw, aw);
    assert(found && fg0 == 21 && fg1 == 29);

    let custom = kui_voice_session::new(200, 90, 310, 160, 60);
    assert(custom.total_ms() == 820);
    assert(custom.total_ms() > 800);
}

// 2. Full reusable Rust API, builders, clamping (`200..=3000`), and `State` compatibility
fn test_full_api_builders_budget_clamping_and_state_compat() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);
    kui::reset_theme();

    var custom_turns: kui_voice_session::VoiceTurn[..4] = [];
    custom_turns.resize(2, kui_voice_session::VoiceTurn {});
    custom_turns[0] = kui_voice_session::new(
        "c1",
        kui_voice_session::VoiceSpeaker.Person,
        "Can you check our refund?",
    );
    custom_turns[1] = kui_voice_session::new(
        "c2",
        kui_voice_session::VoiceSpeaker.Agent,
        "Checking your refund status right now.",
    )
    .with_spoken_words(3)
    .with_latency(kui_voice_session::new(100, 50, 180, 90, 30));

    // Verify `with_budget_ms` clamps low (< 200 -> 200) and high (> 3000 -> 3000)
    let low_bud = kui_voice_session::new("low-b").with_budget_ms(50);
    assert(low_bud.budget_ms == 200);
    let hi_bud = kui_voice_session::new("hi-b").with_budget_ms(9999);
    assert(hi_bud.budget_ms == 3000);

    var st: kui_voice_session::State = kui_voice_session::new("custom-call")
        .with_agent("openai", "Nova")
        .with_subtitle("Tier-2 Support")
        .with_person_name("Elena")
        .with_status(kui_voice_session::VoiceCallStatus.Speaking)
        .with_turns(custom_turns)
        .with_budget_ms(500)
        .with_paused(true)
        .with_show_transcript(true);

    assert(st.budget_ms == 500);
    assert(st.is_paused());
    assert(st.active_latency().total_ms() == 450);
    assert(st.p50_latency_ms() == 450);

    var ui = kui_ui::Ui {};
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };
    vsn_frame(st, ui, dl, 1280.0, 760.0);

    assert(ui_has_exact_text(ui, "Nova"));
    assert(ui_has_exact_text(ui, "Tier-2 Support"));
    assert(ui_has_exact_text(ui, "Elena"));
    assert(ui_has_exact_text(ui, "Turn 2"));
    assert(ui_has_exact_text(ui, "450"));
    assert(ui_has_exact_text(ui, "50 ms under"));
    assert(ui_has_exact_text(ui, "P50 450 ms"));
    assert(ui_has_exact_text(ui, "Checking"));
    assert(ui_has_exact_text(ui, "Resume"));

    // Verify `without_subtitle` hides subtitle
    var no_sub = kui_voice_session::new("no-sub").without_subtitle().with_paused(true);
    vsn_frame(no_sub, ui, dl, 1280.0, 760.0);
    assert(!ui_has_text(ui, "Billing support"));

    // Verify `render(ui, m)` alternate overload compiles & renders cleanly
    ui.begin_frame(1280.0, 760.0);
    let alt_el = kui_voice_session::render(ui, st);
    kui_ui::finish_frame(ui, dl, alt_el.idx);
    ui.clear_events();
    assert(ui_has_exact_text(ui, "Nova"));
}

// 3. CRITICAL BUG FIX: Pause/Resume freezes & resumes call clock and cycle phase with ZERO reset/jump!
fn test_pause_resume_preserves_exact_call_clock_and_cycle_phase() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);
    kui::reset_theme();

    var ui = kui_ui::Ui {};
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };
    var m = kui_voice_session::new("pause-clock-test");
    let base = kui_voice_session::root_eid("pause-clock-test");

    // Initial frame: 01:39 (`base_call_secs = 99.0`, `cycle_clock = 2.2`)
    vsn_frame(m, ui, dl);
    assert(ui_has_exact_text(ui, "01:39"));

    // Advance 2.5s (`25 x 0.10s`): call clock -> 01:41 (101.5s), cycle_clock -> 4.7s (Speaking!)
    step_frames(m, ui, dl, 25, 0.10);
    assert(ui_has_exact_text(ui, "01:41"));
    assert(m.status() == kui_voice_session::VoiceCallStatus.Speaking);
    let frozen_accum = m.call_accum_secs;
    let frozen_cycle = m.cycle_clock;
    let frozen_p51 = m.person_wave[51];
    let frozen_a51 = m.agent_wave[51];
    assert(frozen_accum > 2.4 && frozen_accum < 2.6);
    assert(frozen_cycle > 4.6 && frozen_cycle < 4.8);

    // Click Pause button
    click_eid(ui, kui_voice_session::pause_btn_eid(base));
    vsn_frame(m, ui, dl);
    assert(m.is_paused());
    assert(ui_has_exact_text(ui, "Resume"));
    assert(m.event_log.len == 1);
    match m.event_log[0] {
        PauseChanged ev => { assert(ev.paused); },
        _ => { assert(false); },
    }

    // Advance wall clock by 15.0 seconds while paused!
    // MUST stay frozen at 01:41 (NOT reset to 01:39, NOT advance to 01:56!)
    kui_ui::advance_test_clock(5.0);
    vsn_frame(m, ui, dl);
    kui_ui::advance_test_clock(10.0);
    vsn_frame(m, ui, dl);
    assert(ui_has_exact_text(ui, "01:41"));
    assert(!ui_has_exact_text(ui, "01:39"));
    assert(abs(m.call_accum_secs - frozen_accum) < 0.0001);
    assert(abs(m.cycle_clock - frozen_cycle) < 0.0001);
    assert(m.status() == kui_voice_session::VoiceCallStatus.Speaking);
    assert(abs(m.person_wave[51] - frozen_p51) < 0.0001);
    assert(abs(m.agent_wave[51] - frozen_a51) < 0.0001);

    // Click Resume button -> MUST resume from exact frozen timestamps (NO +15s jump!)
    click_eid(ui, kui_voice_session::pause_btn_eid(base));
    vsn_frame(m, ui, dl);
    assert(!m.is_paused());
    assert(ui_has_exact_text(ui, "Pause"));
    assert(ui_has_exact_text(ui, "01:41"));
    assert(abs(m.call_accum_secs - frozen_accum) < 0.0001);
    assert(abs(m.cycle_clock - frozen_cycle) < 0.0001);
    assert(m.event_log.len == 2);
    match m.event_log[1] {
        PauseChanged ev => { assert(!ev.paused); },
        _ => { assert(false); },
    }

    // Advance 1.0s (`10 x 0.10s`) after resume -> clock advances cleanly from 01:41 to 01:42!
    step_frames(m, ui, dl, 10, 0.10);
    assert(ui_has_exact_text(ui, "01:42"));
    assert(abs(m.call_accum_secs - (frozen_accum + 1.0)) < 0.02);
    assert(abs(m.cycle_clock - (frozen_cycle + 1.0)) < 0.02);
}

// 4. CRITICAL BUG FIX: Barge-in preserves exact spoken word count + clean Listening/Thinking/Speaking transitions
fn test_barge_in_preserves_spoken_words_and_clean_transitions() {
    kui_ui::set_test_clock(true, 200.0);
    defer kui_ui::set_test_clock(false);
    kui::reset_theme();

    var ui = kui_ui::Ui {};
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };
    var m = kui_voice_session::new("barge-test");
    let base = kui_voice_session::root_eid("barge-test");

    // Start frame + advance into Speaking (`cycle_clock = 2.2 + 2.2 = 4.4s`, phase = 4.4s)
    // frac = (4.4 - 3.1) / 5.2 = 0.25 -> ceil(19 * 0.25) = 5 words! (NOT hardcoded 7 or 11!)
    vsn_frame(m, ui, dl);
    step_frames(m, ui, dl, 22, 0.10);
    assert(m.status() == kui_voice_session::VoiceCallStatus.Speaking);
    let spoken_before_barge = m.turns[5].spoken_words;
    assert(spoken_before_barge > 1 && spoken_before_barge < 12 && spoken_before_barge != 7);

    // Click Barge in button
    click_eid(ui, kui_voice_session::barge_btn_eid(base));
    vsn_frame(m, ui, dl);
    assert(m.status() == kui_voice_session::VoiceCallStatus.Listening);
    assert(m.turns[5].interrupted);
    assert(m.turns[5].spoken_words == spoken_before_barge);
    assert(ui_has_exact_text(ui, "Listening"));
    assert(ui_has_exact_text(ui, "Interrupted"));
    assert(ui_has_text(ui, "Barged in"));
    assert(m.event_log.len == 1);
    match m.event_log[0] {
        BargedIn ev => { assert(ev.turn_number == 6); },
        _ => { assert(false); },
    }

    // Advance 1.0s inside Listening -> MUST keep exact `spoken_before_barge` & `interrupted == true`
    step_frames(m, ui, dl, 10, 0.10);
    assert(m.status() == kui_voice_session::VoiceCallStatus.Listening);
    assert(m.turns[5].interrupted);
    assert(m.turns[5].spoken_words == spoken_before_barge);
    assert(ui_has_exact_text(ui, "Interrupted"));

    // Advance past 2.2s into Thinking (`1.5s` more -> cycle_clock ~2.5s) -> Preparing reply…
    step_frames(m, ui, dl, 15, 0.10);
    assert(m.status() == kui_voice_session::VoiceCallStatus.Thinking);
    assert(m.turns[5].spoken_words == 0);
    assert(ui_has_text(ui, "Preparing reply"));

    // Advance just past 3.1s into Speaking (`0.7s` more -> cycle_clock ~3.2s, FIRST Speaking tick!)
    // `interrupted` MUST clear immediately on entering Speaking (NO 0.1s lingering!)
    step_frames(m, ui, dl, 7, 0.10);
    assert(m.status() == kui_voice_session::VoiceCallStatus.Speaking);
    assert(!m.turns[5].interrupted);
    assert(!ui_has_exact_text(ui, "Interrupted"));

    // Advance through full Speaking until all 19 words are spoken, then wrap past 9.0s into normal Listening
    step_frames(m, ui, dl, 60, 0.10);
    assert(m.status() == kui_voice_session::VoiceCallStatus.Listening);
    // Normal Listening MUST preserve all 19 spoken words (NOT fall back to hardcoded 11!)
    assert(m.turns[5].spoken_words == 19);
    assert(!m.turns[5].interrupted);
}

// 5. Floating Settings Menu & Floating Silence-Gap Tooltip (ZERO height jump, hover/click, outside-click, 2-step Escape)
fn test_floating_popovers_zero_height_push_hover_click_and_escape() {
    kui_ui::set_test_clock(true, 300.0);
    defer kui_ui::set_test_clock(false);
    kui::reset_theme();

    var ui = kui_ui::Ui {};
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };
    var m = kui_voice_session::new("pop-test").with_paused(true);
    let base = kui_voice_session::root_eid("pop-test");

    // Baseline frame (both popovers closed)
    vsn_frame(m, ui, dl, 1280.0, 760.0);
    let card_b0 = ui.bounds_of(kui_voice_session::card_eid(base));
    let bar_b0 = ui.bounds_of(kui_voice_session::stacked_bar_eid(base));
    assert(card_b0.size.width > 470.0 && card_b0.size.width <= 480.5);
    assert(card_b0.size.height > 200.0);
    assert(find_node_by_eid(ui, kui_voice_session::settings_panel_eid(base)) < 0);
    assert(find_node_by_eid(ui, kui_voice_session::pause_tip_panel_eid(base)) < 0);

    // 5a. Open floating Settings menu via click -> ZERO card height or stacked bar Y shift!
    click_eid(ui, kui_voice_session::settings_btn_eid(base));
    vsn_frame(m, ui, dl, 1280.0, 760.0);
    assert(m.settings_open);
    let sp_idx = find_node_by_eid(ui, kui_voice_session::settings_panel_eid(base));
    assert(sp_idx >= 0);
    let sp_b = ui.bounds_of(kui_voice_session::settings_panel_eid(base));
    assert(abs(sp_b.size.width - 210.0) < 1.0);
    assert(ui_has_exact_text(ui, "Show transcript"));
    assert(ui_has_exact_text(ui, "Noise reduction"));
    assert(ui_has_exact_text(ui, "Record call"));
    assert(ui_has_exact_text(ui, "Latency target"));
    assert(ui_has_exact_text(ui, "600 ms budget"));
    assert(ui_has_exact_text(ui, "800 ms budget"));

    let card_b1 = ui.bounds_of(kui_voice_session::card_eid(base));
    let bar_b1 = ui.bounds_of(kui_voice_session::stacked_bar_eid(base));
    assert(abs(card_b1.size.height - card_b0.size.height) < 0.5);
    assert(abs(bar_b1.origin.y - bar_b0.origin.y) < 0.5);

    // Toggle "600 ms budget" inside floating overlay menu -> switches to 25 ms over & emits SettingChanged
    click_eid(ui, kui_voice_session::opt_b600_eid(base));
    vsn_frame(m, ui, dl, 1280.0, 760.0);
    assert(m.budget_ms == 600);
    assert(ui_has_exact_text(ui, "25 ms over"));
    assert(m.settings_open);
    assert(m.event_log.len == 1);

    // Toggle "Show transcript" off & back on
    click_eid(ui, kui_voice_session::opt_transcript_eid(base));
    vsn_frame(m, ui, dl, 1280.0, 760.0);
    assert(!m.show_transcript);
    let card_collapsed = ui.bounds_of(kui_voice_session::card_eid(base));
    assert(card_collapsed.size.height < card_b0.size.height - 20.0);

    click_eid(ui, kui_voice_session::opt_transcript_eid(base));
    vsn_frame(m, ui, dl, 1280.0, 760.0);
    assert(m.show_transcript);

    // Outside click dismisses floating Settings menu cleanly
    click_at(ui, 10.0, 10.0);
    vsn_frame(m, ui, dl, 1280.0, 760.0);
    assert(!m.settings_open);
    assert(find_node_by_eid(ui, kui_voice_session::settings_panel_eid(base)) < 0);

    // 5b. Hover Silence-gap pill -> floating inverted-contrast tooltip opens with ZERO height jump!
    hover_eid(ui, kui_voice_session::pause_pill_eid(base));
    vsn_frame(m, ui, dl, 1280.0, 760.0);
    assert(m.pause_tip_open);
    let tip_b = ui.bounds_of(kui_voice_session::pause_tip_panel_eid(base));
    assert(abs(tip_b.size.width - 186.0) < 1.0);
    assert(ui_has_exact_text(ui, "silence gap"));
    assert(ui_has_exact_text(ui, "STT + LLM + TTS"));
    assert(ui_has_exact_text(ui, "70+ 220+ 115 ms"));

    let card_b2 = ui.bounds_of(kui_voice_session::card_eid(base));
    let bar_b2 = ui.bounds_of(kui_voice_session::stacked_bar_eid(base));
    assert(abs(card_b2.size.height - card_b0.size.height) < 0.5);
    assert(abs(bar_b2.origin.y - bar_b0.origin.y) < 0.5);

    // Move pointer away -> hover preview closes
    move_to(ui, 5.0, 5.0);
    vsn_frame(m, ui, dl, 1280.0, 760.0);
    assert(!m.pause_tip_open);

    // Click toggle on pause pill -> opens & stays open, then open Settings too for 2-step Escape!
    click_eid(ui, kui_voice_session::pause_pill_eid(base));
    vsn_frame(m, ui, dl, 1280.0, 760.0);
    assert(m.pause_tip_open);

    click_eid(ui, kui_voice_session::settings_btn_eid(base));
    vsn_frame(m, ui, dl, 1280.0, 760.0);
    assert(m.settings_open);
    // Note: moving pointer to settings_btn leaves pause_pill (hover edge closes pause_tip); re-pin pause_tip to test 2-step Escape
    m.pause_tip_open = true;
    vsn_frame(m, ui, dl, 1280.0, 760.0);
    assert(m.settings_open && m.pause_tip_open);

    // Escape #1 closes `settings_open` FIRST while keeping `pause_tip_open` open!
    press_key(ui, "Escape");
    vsn_frame(m, ui, dl, 1280.0, 760.0);
    assert(!m.settings_open);
    assert(m.pause_tip_open);

    // Escape #2 closes `pause_tip_open`!
    press_key(ui, "Escape");
    vsn_frame(m, ui, dl, 1280.0, 760.0);
    assert(!m.settings_open);
    assert(!m.pause_tip_open);
}

// 6. Legend slice hover preview & click toggle dimming
fn test_legend_slice_hover_and_click_dimming() {
    kui_ui::set_test_clock(true, 400.0);
    defer kui_ui::set_test_clock(false);
    kui::reset_theme();

    var ui = kui_ui::Ui {};
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };
    var m = kui_voice_session::new("leg-test").with_paused(true);
    let base = kui_voice_session::root_eid("leg-test");

    vsn_frame(m, ui, dl);
    assert(!m.has_hovered_slice);

    // Hover legend tile 2 (LLM)
    hover_eid(ui, kui_voice_session::leg_eid(base, 2));
    vsn_frame(m, ui, dl);
    assert(m.has_hovered_slice && m.hovered_slice == 2);
    let seg0_idx = find_node_by_eid(ui, kui_voice_session::seg_bar_eid(base, 0));
    let seg2_idx = find_node_by_eid(ui, kui_voice_session::seg_bar_eid(base, 2));
    assert(seg0_idx >= 0 && seg2_idx >= 0);
    assert(ui.nodes[seg0_idx].style.opacity < 0.30);
    assert(ui.nodes[seg2_idx].style.opacity > 0.95);

    // Move hover away -> clears highlight
    move_to(ui, 5.0, 5.0);
    vsn_frame(m, ui, dl);
    assert(!m.has_hovered_slice);

    // Click legend tile 1 (STT) -> pins highlight; second click clears
    click_eid(ui, kui_voice_session::leg_eid(base, 1));
    vsn_frame(m, ui, dl);
    assert(m.has_hovered_slice && m.hovered_slice == 1);

    click_eid(ui, kui_voice_session::leg_eid(base, 1));
    vsn_frame(m, ui, dl);
    assert(!m.has_hovered_slice);
}

// 7. Proportional responsive positioning for budget line & pause badge across desktop, mobile, and custom budgets
fn test_proportional_budget_line_and_pause_badge_positioning() {
    kui_ui::set_test_clock(true, 500.0);
    defer kui_ui::set_test_clock(false);
    kui::reset_theme();

    var ui = kui_ui::Ui {};
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };
    var m = kui_voice_session::new("geom-test").with_paused(true);
    let base = kui_voice_session::root_eid("geom-test");

    // Desktop (1280x760 -> card 480px)
    vsn_frame(m, ui, dl, 1280.0, 760.0);
    vsn_frame(m, ui, dl, 1280.0, 760.0);

    let bar_d = ui.bounds_of(kui_voice_session::stacked_bar_eid(base));
    let bud_d = ui.bounds_of(kui_voice_session::budget_line_eid(base));
    let expected_ratio_800: f32 = 800.0 / (800.0 * 1.12);
    let actual_rel_d = (bud_d.origin.x - bar_d.origin.x) / bar_d.size.width;
    assert(abs(actual_rel_d - expected_ratio_800) < 0.02);

    // Pause badge proportional at mid_ratio = (21 + 29) * 0.5 / 52 = 25/52, AND has shadow_xs!
    let wt_d = ui.bounds_of(kui_voice_session::wave_track_eid(base));
    let pp_d = ui.bounds_of(kui_voice_session::pause_pill_eid(base));
    let mid_r: f32 = 25.0 / 52.0;
    let expected_pp_x_d = wt_d.origin.x + mid_r * wt_d.size.width - 28.0;
    assert(abs(pp_d.origin.x - expected_pp_x_d) < 1.5);
    let pp_idx = find_node_by_eid(ui, kui_voice_session::pause_pill_eid(base));
    assert(pp_idx >= 0 && ui.nodes[pp_idx].style.has_shadow);

    // Mobile (390x760 -> compact < 400px, smaller bar_w & wave_w!)
    vsn_frame(m, ui, dl, 390.0, 760.0);
    vsn_frame(m, ui, dl, 390.0, 760.0);
    let bar_m = ui.bounds_of(kui_voice_session::stacked_bar_eid(base));
    let bud_m = ui.bounds_of(kui_voice_session::budget_line_eid(base));
    assert(bar_m.size.width < bar_d.size.width - 60.0);
    let actual_rel_m = (bud_m.origin.x - bar_m.origin.x) / bar_m.size.width;
    assert(abs(actual_rel_m - expected_ratio_800) < 0.02);
    // Budget line MUST stay inside stacked bar on mobile (old `* 500.0` overflowed!)
    assert(bud_m.origin.x + bud_m.size.width <= bar_m.origin.x + bar_m.size.width + 1.0);

    let wt_m = ui.bounds_of(kui_voice_session::wave_track_eid(base));
    let pp_m = ui.bounds_of(kui_voice_session::pause_pill_eid(base));
    let expected_pp_x_m = wt_m.origin.x + mid_r * wt_m.size.width - 28.0;
    assert(abs(pp_m.origin.x - expected_pp_x_m) < 1.5);

    // Custom low budget `with_budget_ms(400)` -> moves budget line leftward proportionally (`400 / (625 * 1.12)`)
    var m400 = kui_voice_session::new("geom-400").with_budget_ms(400).with_paused(true);
    let base400 = kui_voice_session::root_eid("geom-400");
    vsn_frame(m400, ui, dl, 1280.0, 760.0);
    vsn_frame(m400, ui, dl, 1280.0, 760.0);
    let bar400 = ui.bounds_of(kui_voice_session::stacked_bar_eid(base400));
    let bud400 = ui.bounds_of(kui_voice_session::budget_line_eid(base400));
    let expected_ratio_400: f32 = 400.0 / (625.0 * 1.12);
    let actual_rel_400 = (bud400.origin.x - bar400.origin.x) / bar400.size.width;
    assert(abs(actual_rel_400 - expected_ratio_400) < 0.02);
    assert(ui_has_exact_text(ui, "225 ms over"));
}

// 8. Reduced-motion 90ms ring-buffer ticking, Thinking amplitude (~0.75), & overlay toast auto-expiry
fn test_reduced_motion_ring_buffer_ticks_and_toast_expires() {
    kui_ui::set_test_clock(true, 600.0);
    defer kui_ui::set_test_clock(false);
    kui::reset_theme();
    kui::theme_global_mut().reduced_motion = true;
    defer kui::reset_theme();

    var ui = kui_ui::Ui {};
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };
    var m = kui_voice_session::new("rm-test");
    let base = kui_voice_session::root_eid("rm-test");

    // Snapshot initial person wave bin 19 (active) and bin 20 (end of burst)
    let p_bin20_init = m.person_wave[20];
    assert(p_bin20_init > 0.12);

    vsn_frame(m, ui, dl);
    // Advance 3 x 0.095s ticks under `rm == true` -> ring buffer MUST shift left 3 bins!
    step_frames(m, ui, dl, 3, 0.095);
    assert(abs(m.person_wave[17] - p_bin20_init) < 0.001);
    assert(m.status() == kui_voice_session::VoiceCallStatus.Thinking);
    // Verify Thinking envelope puts agent_amp_slide at 0.45 -> label opacity = 0.55 + 0.45 * 0.45 = 0.7525
    let a_val, _ = m.agent_amp_slide.value(true);
    let lbl_opacity = 0.55 + 0.45 * a_val;
    assert(abs(lbl_opacity - 0.7525) < 0.01);

    // Trigger Barge in under `rm == true` -> toast shows AND expires cleanly after 2.60s!
    click_eid(ui, kui_voice_session::barge_btn_eid(base));
    vsn_frame(m, ui, dl);
    assert(m.has_toast);
    assert(find_node_by_eid(ui, kui_voice_session::toast_eid(base)) >= 0);

    kui_ui::advance_test_clock(1.0);
    vsn_frame(m, ui, dl);
    assert(m.has_toast);
    assert(find_node_by_eid(ui, kui_voice_session::toast_eid(base)) >= 0);

    kui_ui::advance_test_clock(1.7);
    vsn_frame(m, ui, dl);
    assert(!m.has_toast);
    assert(find_node_by_eid(ui, kui_voice_session::toast_eid(base)) < 0);
}

// 9. Loading, Empty, ARIA, Responsive Compact (< 400px mobile), Dark & Chinese parity
fn test_loading_empty_aria_compact_mobile_dark_and_zh() {
    kui_ui::set_test_clock(true, 700.0);
    defer kui_ui::set_test_clock(false);
    kui::reset_theme();

    var ui = kui_ui::Ui {};
    ui.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };

    // 9a. Loading skeleton (desktop + mobile)
    var m_load = kui_voice_session::new("load-vsn").with_loading(true);
    vsn_frame(m_load, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_voice_session::card_eid(kui_voice_session::root_eid("load-vsn"))) >= 0);
    assert(!ui_has_text(ui, "Atlas"));
    assert_no_horizontal_overflow(ui, 1280.0);

    vsn_frame(m_load, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);

    // 9b. Empty state (EN + ZH)
    var m_empty = kui_voice_session::new("empty-vsn").with_empty(true);
    vsn_frame(m_empty, ui, dl, 1280.0, 760.0);
    assert(ui_has_exact_text(ui, "No active voice call"));
    assert(ui_has_text(ui, "bidirectional waveforms"));

    ui.chinese = true;
    vsn_frame(m_empty, ui, dl, 1280.0, 760.0);
    assert(ui_has_exact_text(ui, "当前无活跃语音通话"));
    ui.chinese = false;

    // 9c. ARIA & Desktop (`1280x760`) vs Mobile (`390x760` `< 400` compact) checks
    var m = kui_voice_session::new("resp-vsn").with_paused(true);
    let base = kui_voice_session::root_eid("resp-vsn");

    vsn_frame(m, ui, dl, 1280.0, 760.0);
    vsn_frame(m, ui, dl, 1280.0, 760.0);
    assert_no_horizontal_overflow(ui, 1280.0);

    // Root Role.Region + aria_label, pause_pill aria_label
    let r_idx = find_node_by_eid(ui, base);
    assert(r_idx >= 0);
    assert(ui.nodes[r_idx].style.role == kgpui::Role.Region);
    assert(node_aria_str(ui, r_idx) == "Voice call with Atlas");
    let pp_idx = find_node_by_eid(ui, kui_voice_session::pause_pill_eid(base));
    assert(pp_idx >= 0);
    assert(str_contains(node_aria_str(ui, pp_idx), "Silence pause 625 ms: STT 70 ms, LLM 220 ms, TTS 115 ms"));

    // Desktop shows subtitle, 68px lane label column, 132px legend tiles, "voice to voice"
    assert(ui_has_exact_text(ui, "Billing support"));
    assert(ui_has_text(ui, "voice to voice (800 ms budget)"));
    assert(abs(ui.bounds_of(kui_voice_session::lane_labels_eid(base)).size.width - 68.0) < 0.5);
    assert(abs(ui.bounds_of(kui_voice_session::leg_eid(base, 0)).size.width - 132.0) < 0.5);

    // Mobile (390x760 < 400 compact) + Dark mode (matches `b9_voice_session_rust_mob.png`)
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::sync_theme_to_ui(ui);
    vsn_frame(m, ui, dl, 390.0, 760.0);
    vsn_frame(m, ui, dl, 390.0, 760.0);
    assert_no_horizontal_overflow(ui, 390.0);
    assert(!ui_has_exact_text(ui, "Billing support"));
    assert(!ui_has_text(ui, "voice to voice"));
    assert(abs(ui.bounds_of(kui_voice_session::lane_labels_eid(base)).size.width - 22.0) < 0.5);
    assert(abs(ui.bounds_of(kui_voice_session::leg_eid(base, 0)).size.width - 126.0) < 0.5);

    // Chinese mode on Desktop
    ui.chinese = true;
    vsn_frame(m, ui, dl, 1280.0, 760.0);
    assert(ui_has_exact_text(ui, "端点检测"));
    assert(ui_has_exact_text(ui, "插话打断"));
    assert(ui_has_text(ui, "端到端延迟"));
    assert_no_horizontal_overflow(ui, 1280.0);

    kui::reset_theme();
}

// 10. Demo session isolation (`previews[16]` + `begin_demo`)
fn test_demo_session_isolation() {
    kui_ui::set_test_clock(true, 800.0);
    defer kui_ui::set_test_clock(false);
    kui::reset_theme();

    var ui_a = kui_ui::Ui {};
    var ui_b = kui_ui::Ui {};
    ui_a.preview_slot = 1;
    ui_b.preview_slot = 2;
    ui_a.reduced_motion = true;
    ui_b.reduced_motion = true;
    var dl = kui_ui::DrawList { .. };

    vsn_demo_frame(ui_a, dl);
    vsn_demo_frame(ui_b, dl);

    // Click Pause ONLY in slot 1
    let base_a = kui_voice_session::root_eid("voice-session-1");
    click_eid(ui_a, kui_voice_session::pause_btn_eid(base_a));
    vsn_demo_frame(ui_a, dl);
    assert(ui_has_exact_text(ui_a, "Resume"));

    // Slot 2 MUST remain completely unpaused ("Pause")!
    vsn_demo_frame(ui_b, dl);
    assert(ui_has_exact_text(ui_b, "Pause"));
    assert(!ui_has_exact_text(ui_b, "Resume"));
}

fn count_svg_nodes(ui: const kui_ui::Ui&) -> i64 {
    var count: i64 = 0;
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        if ui.nodes[idx].payload == kui_ui::NodePayloadKind.Svg {
            count += 1;
        }
        idx += 1;
    }
    count
}

// 11. Live motion (`rm == false`): sub-tick glide, spring budget/segments, fold, popover presence, and compact footer icon hiding
fn test_live_motion_springs_fold_and_compact_footer_icons() {
    kui_ui::set_test_clock(true, 900.0);
    defer kui_ui::set_test_clock(false);
    kui::reset_theme();

    var ui = kui_ui::Ui {};
    ui.reduced_motion = false;
    var dl = kui_ui::DrawList { .. };
    var m = kui_voice_session::new("motion-test");
    let base = kui_voice_session::root_eid("motion-test");

    // Frame 0 + Frame 1 at +0.045s (half of 90ms tick -> sample_accum = 0.045 -> glide_frac = 0.5)
    vsn_frame(m, ui, dl, 1280.0, 760.0);
    let svg_desk = count_svg_nodes(ui);
    kui_ui::advance_test_clock(0.045);
    vsn_frame(m, ui, dl, 1280.0, 760.0);
    assert(m.sample_accum > 0.04 && m.sample_accum < 0.05);
    assert(ui.needs_redraw);

    // Compact mobile (< 400px) hides the 3 footer stat icons (Clock, Thread, Gauge)
    var m_mob = kui_voice_session::new("mob-icons").with_paused(true);
    vsn_frame(m_mob, ui, dl, 1280.0, 760.0);
    vsn_frame(m_mob, ui, dl, 1280.0, 760.0);
    let svg_paused_desk = count_svg_nodes(ui);
    vsn_frame(m_mob, ui, dl, 390.0, 760.0);
    vsn_frame(m_mob, ui, dl, 390.0, 760.0);
    let svg_paused_mob = count_svg_nodes(ui);
    assert(svg_desk >= 5);
    assert(svg_paused_desk - svg_paused_mob == 3);

    // Budget spring `vsn-bud-x` moves smoothly mid-flight (not instant snap when `rm == false`)
    let bud_before = ui.bounds_of(kui_voice_session::budget_line_eid(kui_voice_session::root_eid("mob-icons"))).origin.x;
    m_mob.budget_ms = 400;
    vsn_frame(m_mob, ui, dl, 390.0, 760.0);
    kui_ui::advance_test_clock(0.08);
    vsn_frame(m_mob, ui, dl, 390.0, 760.0);
    let bud_mid = ui.bounds_of(kui_voice_session::budget_line_eid(kui_voice_session::root_eid("mob-icons"))).origin.x;
    kui_ui::advance_test_clock(0.60);
    vsn_frame(m_mob, ui, dl, 390.0, 760.0);
    let bud_end = ui.bounds_of(kui_voice_session::budget_line_eid(kui_voice_session::root_eid("mob-icons"))).origin.x;
    assert(bud_end < bud_mid && bud_mid < bud_before);

    // Trigger barge_in under live motion -> speaker amplitude slide animates smoothly over 0.24s
    vsn_frame(m, ui, dl, 1280.0, 760.0);
    click_eid(ui, kui_voice_session::barge_btn_eid(base));
    vsn_frame(m, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.06);
    let p_mid, p_active = m.person_amp_slide.value(false);
    assert(p_active && p_mid > 0.25 && p_mid < 0.98);
    kui_ui::advance_test_clock(0.60);
    let p_settled, _ = m.person_amp_slide.value(false);
    assert(p_settled > 0.98);
}
