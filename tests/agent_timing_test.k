// Comprehensive parity tests for KUI `agent-timing` (AgentTiming):
//   1. Direct port of Rust `waveform_steps_from_baseline_to_thinking_and_tool_levels`
//      + continuous touching-segment high hold, idle gaps, and open segments
//   2. Direct port of Rust `agent_timing_inspects_segments_and_replays` + `drain_events`
//   3. Full builders, dynamic capacity (>8 participants, >16 & >32 segments with no `& 31` mask bug),
//      palette colors (`p.ink`, 6-color agent cycle, `color_hex`), `timing_avatar_seed`, rounded `format_secs_axis`
//   4. Custom data (no hardcoded indices), conditional `"Waiting on you"` badge, dynamic X-axis ticks,
//      visible-only handoff count (singular/plural), fallback title, exact Rust handoff copy, no legend bar
//   5. Hover & click inspection on segments and full vertical handoff strips, floating popover card,
//      row-hover spotlight dimming (`0.34`), and `Slide::snappy` time-scrubber crosshair + pill
//   6. Full native keyboard navigation (`Left`/`Right`/`Up`/`Down`/`Home`/`End`/`Return`/`Space`/`Escape`) & ARIA
//   7. Live progression (`+0.65 s/s`), replay (`5.0 s/s` to `dur`), tick collision hiding (`|frac - now_frac| < 0.065`),
//      RAF gating (0 idle RAF when paused), and `reduced_motion` (`ui.reduced_motion` & `disabled_motion()`)
//   8. Loading (4 skeleton rows), Empty state (`ProIcon.Activity`, `"Nothing happened yet"`),
//      Bilingual EN/ZH (`ui.chinese` & `kui::set_ui_language`), Dark mode, vertical gradient fill check
//   9. Desktop (`1280x760`) & Mobile (`390x760`) responsive layout (ZERO overflow) & `demo()` session isolation

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.agent_timing;

fn timing_frame(
    tm: kui_agent_timing::AgentTiming&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = tm.render(ui);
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
    let el = kui_agent_timing::demo(ui);
    let root = kui_ui::div(ui).size_full().child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn click_at(ui: kui_ui::Ui&, x: f32, y: f32) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x, y: y, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: x, y: y, button: 1, clicks: 1, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: x, y: y, button: 1, clicks: 1, .. }, "");
}

fn hover_at(ui: kui_ui::Ui&, x: f32, y: f32) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x, y: y, .. }, "");
}

fn press_key(ui: kui_ui::Ui&, key_name: const u8[:]) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyDown, .. }, key_name);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyUp, .. }, key_name);
}

fn find_node_by_eid(ui: const kui_ui::Ui&, target: u64) -> i32 {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        if ui.nodes[idx].eid == target { return idx as i32; }
        idx += 1;
    }
    -1
}

fn count_drawlist_text(dl: const kui_ui::DrawList&, exact: const u8[:]) -> i64 {
    var cnt: i64 = 0;
    var idx: i64 = 0;
    while idx < dl.texts.len {
        let s = dl.text_slice(dl.texts[idx]);
        if kui_agent_timing::bytes_eq(s, exact) {
            cnt += 1;
        }
        idx += 1;
    }
    cnt
}

// 1. Direct port of Rust `waveform_steps_from_baseline_to_thinking_and_tool_levels`
fn test_waveform_steps_from_baseline_to_thinking_and_tool_levels() {
    var segs: kui_agent_timing::TimingSegment[..4] = [];
    segs.push(kui_agent_timing::segment("lead", kui_agent_timing::TimingState.Thinking, 2.0).with_end(6.0));
    segs.push(kui_agent_timing::segment("lead", kui_agent_timing::TimingState.Tool, 6.0).with_end(10.0));

    let pts = kui_agent_timing::build_row_waveform_points(segs, 14.0, 20.0, 400.0, 0.0);
    assert(pts.len > 10);
    // Starts and ends on baseline (`52.0`)
    assert(abs(pts[0].y - kui_agent_timing::BASELINE_Y) < 0.1);
    assert(abs(pts[pts.len - 1].y - kui_agent_timing::BASELINE_Y) < 0.1);

    // Reaches `Tool` high level (`52.0 - 36.0 = 16.0`)
    var min_y: f32 = 9999.0;
    var idx: i64 = 0;
    while idx < pts.len {
        if pts[idx].y < min_y { min_y = pts[idx].y; }
        idx += 1;
    }
    assert(abs(min_y - (kui_agent_timing::BASELINE_Y - kui_agent_timing::LEVEL_TOOL)) < 0.5);
    assert(kui_agent_timing::LEVEL_TOOL > kui_agent_timing::LEVEL_WAITING);
    assert(kui_agent_timing::LEVEL_WAITING > kui_agent_timing::LEVEL_THINKING);

    // Touching segments (`end = 6.0` -> `start = 6.0`, `x = 120.0`): stays high (never drops back to baseline 52.0!)
    var pi: i64 = 0;
    while pi < pts.len {
        if pts[pi].x >= 50.0 && pts[pi].x <= 190.0 {
            assert(pts[pi].y < kui_agent_timing::BASELINE_Y - 10.0);
        }
        pi += 1;
    }

    // Open segment right at `now` holds high level all the way to `end_x`
    var open_segs: kui_agent_timing::TimingSegment[..2] = [];
    open_segs.push(kui_agent_timing::segment("coder", kui_agent_timing::TimingState.Tool, 5.0));
    let open_pts = kui_agent_timing::build_row_waveform_points(open_segs, 10.0, 20.0, 400.0, 64.0);
    assert(open_pts.len > 4);
    assert(abs(open_pts[0].y - (64.0 + kui_agent_timing::BASELINE_Y)) < 0.1);
    assert(abs(open_pts[open_pts.len - 1].x - 200.0) < 0.5);
    assert(abs(open_pts[open_pts.len - 1].y - (64.0 + kui_agent_timing::BASELINE_Y - kui_agent_timing::LEVEL_TOOL)) < 0.5);
}

// 2. Direct port of Rust `agent_timing_inspects_segments_and_replays` + `drain_events`
fn test_agent_timing_inspects_segments_and_replays() {
    kui_ui::set_test_clock(true, 10.0);
    defer kui_ui::set_test_clock(false);

    var tm = kui_agent_timing::new("test-timing");
    assert(tm.participants.len == 6);
    assert(tm.segments.len == 13);
    assert(tm.handoffs.len == 6);
    assert(abs(tm.duration_secs - 40.0) < 0.01);
    assert(abs(tm.base_now_secs - 35.6) < 0.01);
    assert(tm.live);
    assert(!tm.replay_mode);

    tm.set_inspected(kui_agent_timing::inspect_segment(2));
    assert(kui_agent_timing::inspection_eq(tm.inspected, kui_agent_timing::inspect_segment(2)));

    // Setting same target again is a no-op (no duplicate event)
    tm.set_inspected(kui_agent_timing::inspect_segment(2));
    let evs1 = tm.drain_events();
    assert(evs1.len == 1);
    assert(tm.events().len == 0);
    let ok_insp = match evs1[0] {
        Inspect ins => kui_agent_timing::inspection_eq(ins.target, kui_agent_timing::inspect_segment(2)),
        _ => false,
    };
    assert(ok_insp);

    tm.replay();
    assert(tm.replay_mode);
    assert(kui_agent_timing::inspection_eq(tm.inspected, kui_agent_timing::inspect_none()));
    let evs2 = tm.drain_events();
    assert(evs2.len == 1);
    let ok_rep = match evs2[0] {
        ReplayStarted => true,
        _ => false,
    };
    assert(ok_rep);
}

// 3. Formatters, palette colors, avatar seeds, dynamic capacity (>8 parts, >32 segs), no `& 31` bug
fn test_formatters_palette_seeds_and_large_capacity() {
    kui::reset_theme();
    let p = kui::pro_palette();

    // Rounded mm:ss formatting (matches Rust `round()`)
    assert(kui_agent_timing::bytes_eq(kui_agent_timing::format_secs_axis(0.0), "0:00"));
    assert(kui_agent_timing::bytes_eq(kui_agent_timing::format_secs_axis(-3.5), "0:00"));
    assert(kui_agent_timing::bytes_eq(kui_agent_timing::format_secs_axis(10.4), "0:10"));
    assert(kui_agent_timing::bytes_eq(kui_agent_timing::format_secs_axis(10.6), "0:11"));
    assert(kui_agent_timing::bytes_eq(kui_agent_timing::format_secs_axis(35.6), "0:36"));
    assert(kui_agent_timing::bytes_eq(kui_agent_timing::format_secs_axis(65.2), "1:05"));
    assert(kui_agent_timing::bytes_eq(kui_agent_timing::format_sec_mmss(120.0), "2:00"));

    // Per-participant colors (`Person=p.ink`, agents cycle 6 palette colors, `color_hex` overrides)
    let pt_you = kui_agent_timing::person("you", "You");
    let pt_a0 = kui_agent_timing::agent("lead", "Lead");
    let pt_a1 = kui_agent_timing::agent("coder", "Coder");
    let pt_a2 = kui_agent_timing::agent("tester", "Tester");
    let pt_a3 = kui_agent_timing::agent("reviewer", "Reviewer");
    let pt_a4 = kui_agent_timing::agent("docs", "Docs");
    let pt_a5 = kui_agent_timing::agent("ops", "Ops");
    let pt_hex = kui_agent_timing::agent("custom", "Custom").with_color_hex(0x2288ee);

    assert(kui_ui::hsla_eq(kui_agent_timing::participant_palette_color(0, pt_you, p), p.ink));
    assert(kui_ui::hsla_eq(kui_agent_timing::participant_palette_color(0, pt_a0, p), p.blue));
    assert(kui_ui::hsla_eq(kui_agent_timing::participant_palette_color(1, pt_a1, p), p.purple));
    assert(kui_ui::hsla_eq(kui_agent_timing::participant_palette_color(2, pt_a2, p), p.teal));
    assert(kui_ui::hsla_eq(kui_agent_timing::participant_palette_color(3, pt_a3, p), p.green));
    assert(kui_ui::hsla_eq(kui_agent_timing::participant_palette_color(4, pt_a4, p), p.pink));
    assert(kui_ui::hsla_eq(kui_agent_timing::participant_palette_color(5, pt_a5, p), p.orange));
    assert(kui_ui::hsla_eq(kui_agent_timing::participant_palette_color(0, pt_hex, p), kui_ui::rgb(0x2288ee)));

    // Avatar seeds matching Rust `timing_avatar_seed`
    assert(kui_agent_timing::bytes_eq(kui_agent_timing::timing_avatar_seed(pt_a0), "claude"));
    assert(kui_agent_timing::bytes_eq(kui_agent_timing::timing_avatar_seed(pt_a4), "claude"));
    assert(kui_agent_timing::bytes_eq(kui_agent_timing::timing_avatar_seed(pt_a3), "gemini"));
    assert(kui_agent_timing::bytes_eq(kui_agent_timing::timing_avatar_seed(pt_a5), "gemini"));
    assert(kui_agent_timing::bytes_eq(kui_agent_timing::timing_avatar_seed(pt_a1), "gpt"));
    let pt_ds = kui_agent_timing::agent("ds", "DeepSeek");
    let pt_ms = kui_agent_timing::agent("ms", "Mistral");
    let pt_qw = kui_agent_timing::agent("qw", "Qwen");
    assert(kui_agent_timing::bytes_eq(kui_agent_timing::timing_avatar_seed(pt_ds), "deepseek"));
    assert(kui_agent_timing::bytes_eq(kui_agent_timing::timing_avatar_seed(pt_ms), "mistral"));
    assert(kui_agent_timing::bytes_eq(kui_agent_timing::timing_avatar_seed(pt_qw), "qwen"));

    // Large capacity test: 10 participants (>8) and 40 segments (>16 and >32, proving zero `& 31` truncation!)
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);
    kui_ui::set_test_clock(true, 50.0);
    defer kui_ui::set_test_clock(false);

    var many_parts: kui_agent_timing::TimingParticipant[..12] = [];
    var pi: i64 = 0;
    while pi < 10 {
        many_parts.push(kui_agent_timing::agent(str("ag", pi), str("Agent ", pi)));
        pi += 1;
    }
    var many_segs: kui_agent_timing::TimingSegment[..44] = [];
    var si: i64 = 0;
    while si < 40 {
        let start_s: f32 = si * 2.0;
        many_segs.push(
            kui_agent_timing::segment(str("ag", si % 10), kui_agent_timing::TimingState.Tool, start_s)
                .with_end(start_s + 1.5)
                .with_label(str("tool_step_", si)),
        );
        si += 1;
    }

    var big_tm = kui_agent_timing::new("big-timing")
        .with_title("Large multi-agent trace")
        .with_participants(many_parts)
        .with_segments(many_segs)
        .with_handoffs([])
        .with_duration(100.0)
        .with_now(95.0)
        .with_live(false);

    assert(big_tm.participants.len == 10);
    assert(big_tm.segments.len == 40);

    // Inspect segment #37 (>= 32!) -> must NOT wrap to index 5 via `& 31`!
    big_tm.set_inspected(kui_agent_timing::inspect_segment(37));
    timing_frame(big_tm, ui, dl, 1280.0, 900.0);
    assert(kui_agent_timing::inspection_eq(big_tm.inspected, kui_agent_timing::inspect_segment(37)));
    assert(kui_ui::drawlist_has_text(dl, "tool_step_37"));
    assert(kui_ui::drawlist_has_text(dl, "Agent 7"));
}

// 4. Custom data, conditional "Waiting on you" badge, dynamic X-axis ticks, visible handoff count, no legend bar
fn test_custom_data_conditional_waiting_dynamic_ticks_and_rust_copy() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 10.0);
    defer kui_ui::set_test_clock(false);

    // Default diagram: no legend bar, no "Timeline" label, no text "Replay" chip, shows "Waiting on you"
    var def_tm = kui_agent_timing::new("def-copy").with_live(false);
    timing_frame(def_tm, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Fix the cart total"));
    assert(kui_ui::drawlist_has_text(dl, "Waiting on you"));
    assert(kui_ui::drawlist_has_text(dl, "6"));
    assert(kui_ui::drawlist_has_text(dl, "hand-offs"));
    assert(!kui_ui::drawlist_has_text(dl, "Timeline"));
    assert(!kui_ui::drawlist_has_text(dl, "Click any wave"));
    assert(!kui_ui::drawlist_has_text(dl, "Replay"));

    // Custom diagram with NO waiting segment, custom duration 120s, and 2 handoffs (only 1 <= now_s=45s)
    var parts: kui_agent_timing::TimingParticipant[..4] = [];
    parts.push(kui_agent_timing::person("op", "Alex"));
    parts.push(kui_agent_timing::agent("bot", "Planner"));

    var segs: kui_agent_timing::TimingSegment[..4] = [];
    segs.push(
        kui_agent_timing::segment("bot", kui_agent_timing::TimingState.Tool, 5.0)
            .with_end(35.0)
            .with_label("run_query"),
    );

    var hos: kui_agent_timing::TimingHandoff[..4] = [];
    hos.push(kui_agent_timing::handoff("op", "bot", 4.0).with_label("Start query"));
    hos.push(kui_agent_timing::handoff("bot", "op", 90.0).with_label("Future handoff"));

    var custom_tm = kui_agent_timing::new("custom-timing")
        .with_title("")
        .with_participants(parts)
        .with_segments(segs)
        .with_handoffs(hos)
        .with_duration(120.0)
        .with_now(45.0)
        .with_live(false);

    timing_frame(custom_tm, ui, dl, 1280.0, 760.0);
    // Fallback title when empty
    assert(kui_ui::drawlist_has_text(dl, "Agent timing"));
    // Person avatar uses custom name initials ("A" for Alex, NOT hardcoded "Y" for "You"!)
    assert(kui_ui::drawlist_has_text(dl, "Alex"));
    assert(kui_ui::drawlist_has_text(dl, "A"));
    // NO "Waiting on you" badge because no segment is in Waiting state!
    assert(!kui_ui::drawlist_has_text(dl, "Waiting on you"));
    // Header handoff count shows ONLY visible handoffs <= 45.0s (`1 hand-off`, singular!)
    assert(kui_ui::drawlist_has_text(dl, "1"));
    assert(kui_ui::drawlist_has_text(dl, "hand-off"));
    assert(!kui_ui::drawlist_has_text(dl, "hand-offs"));
    // Dynamic X-axis ticks derived from `duration_secs = 120.0`: `0:00`, `0:30`, `1:00`, `1:30`, `2:00`
    assert(kui_ui::drawlist_has_text(dl, "0:00"));
    assert(kui_ui::drawlist_has_text(dl, "0:30"));
    assert(kui_ui::drawlist_has_text(dl, "1:00"));
    assert(kui_ui::drawlist_has_text(dl, "1:30"));
    assert(kui_ui::drawlist_has_text(dl, "2:00"));
    // Segment width_f = 30/120 = 0.25 >= 0.17 and finished -> inline label rendered
    assert(kui_ui::drawlist_has_text(dl, "run_query"));
}

// 5. Hover & click inspection on segments & full vertical handoff strips, row hover dimming, and scrubber
fn test_hover_click_handoff_strip_row_dimming_and_scrubber() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 20.0);
    defer kui_ui::set_test_clock(false);

    var tm = kui_agent_timing::new("interact-timing").with_live(false);
    let base = kui_ui::eid_hash("interact-timing");
    timing_frame(tm, ui, dl, 1280.0, 760.0);
    timing_frame(tm, ui, dl, 1280.0, 760.0);

    // 5a. Hover segment #2 (`lead` Tool `search_code`, 3.8..10.0) -> inspects & shows floating popover!
    let seg2_b = ui.bounds_of(kui_agent_timing::seg_eid(base, 2));
    assert(seg2_b.size.width > 10.0 && seg2_b.size.height > 20.0);
    hover_at(ui, seg2_b.origin.x + seg2_b.size.width * 0.5, seg2_b.origin.y + seg2_b.size.height * 0.5);
    timing_frame(tm, ui, dl, 1280.0, 760.0);
    assert(kui_agent_timing::inspection_eq(tm.inspected, kui_agent_timing::inspect_segment(2)));
    assert(find_node_by_eid(ui, kui_agent_timing::tip_card_eid(base)) >= 0);
    assert(kui_ui::drawlist_has_text(dl, "search_code"));
    assert(kui_ui::drawlist_has_text(dl, "Tool call"));
    assert(kui_ui::drawlist_has_text(dl, "0:04 – 0:10 · 6.2s"));

    // Scrubber crosshair & pill appear after advancing spring, and moving 2px inside seg2
    // while popover overlaps seg2 MUST keep seg2 inspected without flickering!
    kui_ui::advance_test_clock(0.25);
    hover_at(ui, seg2_b.origin.x + seg2_b.size.width * 0.5 + 2.0, seg2_b.origin.y + seg2_b.size.height * 0.5);
    timing_frame(tm, ui, dl, 1280.0, 760.0);
    assert(kui_agent_timing::inspection_eq(tm.inspected, kui_agent_timing::inspect_segment(2)));
    assert(tm.has_scrubber);
    assert(find_node_by_eid(ui, kui_agent_timing::scrub_pill_eid(base)) >= 0);

    // Leave segment -> hover leave clears inspection!
    hover_at(ui, 4.0, 4.0);
    timing_frame(tm, ui, dl, 1280.0, 760.0);
    assert(kui_agent_timing::inspection_eq(tm.inspected, kui_agent_timing::inspect_none()));
    assert(!tm.has_scrubber);

    // 5b. Click segment #4 (`coder` Tool `edit_file`) -> pins inspection; clicking again toggles off!
    let seg4_b = ui.bounds_of(kui_agent_timing::seg_eid(base, 4));
    click_at(ui, seg4_b.origin.x + seg4_b.size.width * 0.5, seg4_b.origin.y + seg4_b.size.height * 0.5);
    timing_frame(tm, ui, dl, 1280.0, 760.0);
    assert(kui_agent_timing::inspection_eq(tm.inspected, kui_agent_timing::inspect_segment(4)));
    assert(kui_ui::drawlist_has_text(dl, "edit_file"));

    click_at(ui, seg4_b.origin.x + seg4_b.size.width * 0.5, seg4_b.origin.y + seg4_b.size.height * 0.5);
    timing_frame(tm, ui, dl, 1280.0, 760.0);
    assert(kui_agent_timing::inspection_eq(tm.inspected, kui_agent_timing::inspect_none()));

    // 5c. Full vertical handoff strip hitbox: handoff #4 (`coder` row 2 -> `reviewer` row 4 at 28.6s)
    // Verify width = 10px and height spans full vertical distance (`2 * ROW_H + 8 = 136px`),
    // and clicking the MIDPOINT (row 3!) inspects handoff #4 with exact Rust copy!
    let ho4_b = ui.bounds_of(kui_agent_timing::ho_eid(base, 4));
    assert(abs(ho4_b.size.width - 10.0) < 0.5);
    assert(ho4_b.size.height >= 128.0);
    click_at(ui, ho4_b.origin.x + 5.0, ho4_b.origin.y + ho4_b.size.height * 0.5);
    timing_frame(tm, ui, dl, 1280.0, 760.0);
    assert(kui_agent_timing::inspection_eq(tm.inspected, kui_agent_timing::inspect_handoff(4)));
    assert(kui_ui::drawlist_has_text(dl, "Coder → Reviewer"));
    assert(kui_ui::drawlist_has_text(dl, "Hand-off"));
    assert(kui_ui::drawlist_has_text(dl, "Review updated guard"));
    assert(kui_ui::drawlist_has_text(dl, "Sent at 0:29"));

    // Clear handoff inspection
    tm.set_inspected(kui_agent_timing::inspect_none());
    hover_at(ui, 4.0, 4.0);
    kui_ui::advance_test_clock(0.30);
    timing_frame(tm, ui, dl, 1280.0, 760.0);

    // 5d. Hover participant row `coder` in left gutter -> dims unrelated rows (`you`, `lead`) to 0.34!
    let coder_row_b = ui.bounds_of(kui_agent_timing::who_eid(base, "coder"));
    hover_at(ui, coder_row_b.origin.x + 20.0, coder_row_b.origin.y + 20.0);
    timing_frame(tm, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.35);
    timing_frame(tm, ui, dl, 1280.0, 760.0);
    assert(tm.has_hovered_who && kui_agent_timing::bytes_eq(tm.hovered_who, "coder"));

    let n_coder = find_node_by_eid(ui, kui_agent_timing::who_eid(base, "coder"));
    let n_you = find_node_by_eid(ui, kui_agent_timing::who_eid(base, "you"));
    assert(n_coder >= 0 && n_you >= 0);
    assert(ui.nodes[n_coder].style.opacity > 0.95);
    assert(abs(ui.nodes[n_you].style.opacity - 0.34) < 0.05);
}

// 6. Native keyboard navigation (`Left`/`Right`/`Up`/`Down`/`Home`/`End`/`Return`/`Space`/`Escape`) & ARIA
fn test_keyboard_navigation_and_aria() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 10.0);
    defer kui_ui::set_test_clock(false);

    var tm = kui_agent_timing::new("kbd-timing").with_live(false);
    let base = kui_ui::eid_hash("kbd-timing");
    timing_frame(tm, ui, dl, 1280.0, 760.0);

    // Check ARIA roles & tab indices
    let plot_idx = find_node_by_eid(ui, kui_agent_timing::plot_eid(base));
    assert(plot_idx >= 0);
    assert(ui.nodes[plot_idx].style.has_explicit_role);
    assert(ui.nodes[plot_idx].style.role == kgpui::Role.Group);
    assert(ui.nodes[plot_idx].style.tab_index == 0);

    let rep_idx = find_node_by_eid(ui, kui_agent_timing::replay_btn_eid("kbd-timing"));
    assert(rep_idx >= 0);
    assert(ui.nodes[rep_idx].style.role == kgpui::Role.Button);
    assert(ui.nodes[rep_idx].style.tab_index == 0);
    let rep_b = ui.bounds_of(kui_agent_timing::replay_btn_eid("kbd-timing"));
    assert(abs(rep_b.size.width - 22.0) < 0.5 && abs(rep_b.size.height - 22.0) < 0.5);

    // Focus plot group
    ui.set_focus(kui_agent_timing::plot_eid(base), true);
    let _ = tm.drain_events();

    // Right -> segment 0
    press_key(ui, "Right");
    timing_frame(tm, ui, dl, 1280.0, 760.0);
    assert(kui_agent_timing::inspection_eq(tm.inspected, kui_agent_timing::inspect_segment(0)));

    // Down -> segment 1
    press_key(ui, "Down");
    timing_frame(tm, ui, dl, 1280.0, 760.0);
    assert(kui_agent_timing::inspection_eq(tm.inspected, kui_agent_timing::inspect_segment(1)));

    // End -> last visible segment (12)
    press_key(ui, "End");
    timing_frame(tm, ui, dl, 1280.0, 760.0);
    assert(kui_agent_timing::inspection_eq(tm.inspected, kui_agent_timing::inspect_segment(12)));

    // Left -> segment 11
    press_key(ui, "Left");
    timing_frame(tm, ui, dl, 1280.0, 760.0);
    assert(kui_agent_timing::inspection_eq(tm.inspected, kui_agent_timing::inspect_segment(11)));

    // Up -> segment 10
    press_key(ui, "Up");
    timing_frame(tm, ui, dl, 1280.0, 760.0);
    assert(kui_agent_timing::inspection_eq(tm.inspected, kui_agent_timing::inspect_segment(10)));

    // Home -> segment 0
    press_key(ui, "Home");
    timing_frame(tm, ui, dl, 1280.0, 760.0);
    assert(kui_agent_timing::inspection_eq(tm.inspected, kui_agent_timing::inspect_segment(0)));

    // Escape -> clears inspection
    press_key(ui, "Escape");
    timing_frame(tm, ui, dl, 1280.0, 760.0);
    assert(kui_agent_timing::inspection_eq(tm.inspected, kui_agent_timing::inspect_none()));

    // Return -> opens first visible segment (0); Space -> toggles off!
    press_key(ui, "Return");
    timing_frame(tm, ui, dl, 1280.0, 760.0);
    assert(kui_agent_timing::inspection_eq(tm.inspected, kui_agent_timing::inspect_segment(0)));

    press_key(ui, "Space");
    timing_frame(tm, ui, dl, 1280.0, 760.0);
    assert(kui_agent_timing::inspection_eq(tm.inspected, kui_agent_timing::inspect_none()));

    let evs = tm.drain_events();
    assert(evs.len == 9);
}

// 7. Live progression (+0.65 s/s), replay (5.0 s/s), tick collision hiding, RAF & reduced-motion
fn test_live_replay_tick_collision_raf_and_reduced_motion() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    // 7a. Live progression at +0.65 s/s
    var tm = kui_agent_timing::new("live-timing").with_now(20.0).with_duration(40.0).with_live(true);
    timing_frame(tm, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);
    assert(abs(tm.current_now_secs(false) - 20.0) < 0.01);

    // Tick collision hiding: at `now_s = 20.0` (`now_frac = 0.50`), static tick `"0:20"` is hidden
    // (only the header clock and blue `now` pill render `"0:20"`, count == 2, NOT 3!)
    assert(count_drawlist_text(dl, "0:20") == 2);
    assert(count_drawlist_text(dl, "0:10") == 1);
    assert(count_drawlist_text(dl, "0:30") == 1);

    // Advance 4.0s -> `20.0 + 4.0 * 0.65 = 22.6s`
    kui_ui::advance_test_clock(4.0);
    assert(abs(tm.current_now_secs(false) - 22.6) < 0.02);

    // 7b. Click Replay icon button -> starts replay at 0:00 and sweeps at 5.0 s/s to dur (40.0s)
    let rep_b = ui.bounds_of(kui_agent_timing::replay_btn_eid("live-timing"));
    click_at(ui, rep_b.origin.x + 11.0, rep_b.origin.y + 11.0);
    timing_frame(tm, ui, dl, 1280.0, 760.0);
    assert(tm.replay_mode);
    assert(abs(tm.current_now_secs(false) - 0.0) < 0.01);
    assert(ui.needs_redraw);

    // After 2.0s of replay -> `now_s = 10.0s` (2 handoffs visible: at 2.0 and 10.0)
    kui_ui::advance_test_clock(2.0);
    timing_frame(tm, ui, dl, 1280.0, 760.0);
    assert(abs(tm.current_now_secs(false) - 10.0) < 0.05);
    assert(kui_agent_timing::count_visible_handoffs(tm.handoffs, 10.0) == 2);

    // After +6.0s more (total 8.0s) -> reaches dur (40.0s), exits replay_mode and locks base_now_secs = 40.0!
    kui_ui::advance_test_clock(6.0);
    timing_frame(tm, ui, dl, 1280.0, 760.0);
    assert(!tm.replay_mode);
    assert(abs(tm.base_now_secs - 40.0) < 0.01);

    // 7c. Reduced motion freezes `current_now_secs` and requests 0 RAF
    ui.reduced_motion = true;
    var rm_tm = kui_agent_timing::new("rm-timing").with_now(15.0).with_live(true);
    kui_ui::advance_test_clock(10.0);
    assert(abs(rm_tm.current_now_secs(true) - 15.0) < 0.01);
    timing_frame(rm_tm, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);

    // Also test global `disabled_motion()` via theme
    ui.reduced_motion = false;
    kui::theme_global_mut().reduced_motion = true;
    timing_frame(rm_tm, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);
    kui::reset_theme();

    // 7d. Paused (`live = false`) after settling -> 0 idle RAF!
    var paused_tm = kui_agent_timing::new("paused-timing").with_live(false);
    timing_frame(paused_tm, ui, dl, 1280.0, 760.0);
    timing_frame(paused_tm, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);
}

// 8. Loading (4 skeleton rows), Empty state, Bilingual EN/ZH, Dark mode, & gradient vertices
fn test_loading_empty_bilingual_and_gradient_fill() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 10.0);
    defer kui_ui::set_test_clock(false);

    // 8a. Loading state (4 skeleton rows + RAF)
    var load_tm = kui_agent_timing::new("load-timing").with_loading(true);
    let load_base = kui_ui::eid_hash("load-timing");
    timing_frame(load_tm, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_agent_timing::loading_eid(load_base)) >= 0);
    assert(find_node_by_eid(ui, kui_agent_timing::plot_eid(load_base)) < 0);
    assert(ui.needs_redraw);

    // 8b. Empty state (EN)
    var emp_tm = kui_agent_timing::new("emp-timing").with_empty(true).with_live(false);
    let emp_base = kui_ui::eid_hash("emp-timing");
    timing_frame(emp_tm, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_agent_timing::empty_eid(emp_base)) >= 0);
    assert(kui_ui::drawlist_has_text(dl, "Nothing happened yet"));
    assert(kui_ui::drawlist_has_text(dl, "Participant signal lines"));

    // 8c. Chinese localization via `kui::set_ui_language(UiLanguage.Chinese)` + Dark mode
    kui::set_ui_language(kui::UiLanguage.Chinese);
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::sync_theme_to_ui(ui);
    timing_frame(emp_tm, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "尚无时序信号"));

    var zh_tm = kui_agent_timing::new("zh-timing").with_live(false);
    zh_tm.set_inspected(kui_agent_timing::inspect_segment(8)); // Waiting segment (`lead`, open)
    timing_frame(zh_tm, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "修复购物车总价计算"));
    assert(kui_ui::drawlist_has_text(dl, "等待您确认"));
    assert(kui_ui::drawlist_has_text(dl, "次交接"));
    assert(kui_ui::drawlist_has_text(dl, "您"));
    assert(kui_ui::drawlist_has_text(dl, "主控"));
    assert(kui_ui::drawlist_has_text(dl, "请批准热修复 PR #419"));
    assert(kui_ui::drawlist_has_text(dl, "此刻"));
    assert(kui_ui::drawlist_has_text(dl, "进行中"));

    // Verify canvas vertices include true vertical gradient fills (vertices with ~0.20 top alpha & ~0.02 bottom alpha)
    var found_grad_top = false;
    var found_grad_bot = false;
    var vi: i64 = 0;
    while vi < dl.vertices.len {
        let a = dl.vertices[vi].a;
        if a > 0.16 && a < 0.24 { found_grad_top = true; }
        if a > 0.01 && a < 0.04 { found_grad_bot = true; }
        vi += 1;
    }
    assert(found_grad_top && found_grad_bot);

    kui::set_ui_language(kui::UiLanguage.English);
    kui::reset_theme();
}

// 9. Desktop (`1280x760`) & Mobile (`390x760`) responsive layout (NO overflow) + `demo()` isolation
fn test_responsive_desktop_mobile_and_demo_isolation() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 10.0);
    defer kui_ui::set_test_clock(false);

    var tm = kui_agent_timing::new("resp-timing").with_live(false);
    let base = kui_ui::eid_hash("resp-timing");
    tm.set_inspected(kui_agent_timing::inspect_segment(2));

    // Desktop 1280x760: max_w = 780, responsive plot width > 560 (NOT hardcoded 560!)
    timing_frame(tm, ui, dl, 1280.0, 760.0);
    timing_frame(tm, ui, dl, 1280.0, 760.0);
    let d_card = ui.bounds_of(kui_agent_timing::card_eid(base));
    let d_plot = ui.bounds_of(kui_agent_timing::plot_eid(base));
    assert(d_card.size.width <= 780.5 && d_card.size.width >= 760.0);
    assert(d_plot.size.width > 590.0); // ~616px (NOT hardcoded 560!)
    assert(d_plot.origin.x + d_plot.size.width <= d_card.origin.x + d_card.size.width + 0.5);

    // Mobile 390x760: card & plot & popover MUST fit inside 390px with ZERO overflow!
    timing_frame(tm, ui, dl, 390.0, 760.0);
    timing_frame(tm, ui, dl, 390.0, 760.0);
    let m_card = ui.bounds_of(kui_agent_timing::card_eid(base));
    let m_plot = ui.bounds_of(kui_agent_timing::plot_eid(base));
    let m_tip = ui.bounds_of(kui_agent_timing::tip_card_eid(base));
    assert(m_card.size.width <= 390.5);
    assert(m_plot.size.width > 120.0 && m_plot.size.width < 300.0);
    assert(m_plot.origin.x + m_plot.size.width <= m_card.origin.x + m_card.size.width + 0.5);
    assert(m_tip.size.width > 0.0);
    assert(m_tip.origin.x >= 0.0 && m_tip.origin.x + m_tip.size.width <= 390.5);

    // Loading state on mobile 390x760 also stays within 390px
    var m_load = kui_agent_timing::new("m-load").with_loading(true);
    timing_frame(m_load, ui, dl, 390.0, 760.0);
    let m_lb = ui.bounds_of(kui_agent_timing::loading_eid(kui_ui::eid_hash("m-load")));
    assert(m_lb.size.width <= 390.5);

    // Session isolation across two `demo(ui)` preview slots
    var ui_a = kui_ui::Ui { .. };
    var ui_b = kui_ui::Ui { .. };
    var dl_a = kui_ui::DrawList { .. };
    var dl_b = kui_ui::DrawList { .. };
    kui::init(ui_a);
    kui::init(ui_b);
    ui_a.preview_slot = 0;
    ui_b.preview_slot = 1;

    demo_frame(ui_a, dl_a, 1280.0, 760.0);
    demo_frame(ui_b, dl_b, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl_a, "Fix the cart total"));
    assert(kui_ui::drawlist_has_text(dl_b, "Fix the cart total"));

    // Trigger replay in slot 0 -> slot 0 replays at 0:00 while slot 1 stays unaffected!
    let rep_a = ui_a.bounds_of(kui_agent_timing::replay_btn_eid("agent-timing"));
    click_at(ui_a, rep_a.origin.x + 11.0, rep_a.origin.y + 11.0);
    demo_frame(ui_a, dl_a, 1280.0, 760.0);
    demo_frame(ui_b, dl_b, 1280.0, 760.0);
    assert(kui_agent_timing::previews[0].replay_mode);
    assert(!kui_agent_timing::previews[1].replay_mode);
}
