// Comprehensive parity tests for KUI `response-stream` (ResponseStream):
//   1. Direct port of Rust `parse_stream_segments_splits_words_paragraphs_and_code_fences` + edge cases
//   2. Direct port of Rust `default_chips_pair_steer_and_next_queued_entries`
//   3. Default story visual parity (`interactive_controls == false`, `chips.len == 0`, prompt bubble
//      `rounded_br(4)` + `shadow_xs`, answer card `max_w(540)` + `pro_card_shadow`, `Role.Region`)
//   4. Inline caret placement immediately after the last streamed word (NOT far right edge) + mono code fence
//   5. Streaming cursor advance under normal AND reduced motion + tail-word arrival fade (`newest_alpha`)
//   6. Real `Escape` key stop (focus-scoped + `with_esc_to_stop(false)`), Continue, Fail, Retry, Dismiss,
//      Stream again, Regenerate, & complete `ResponseStreamEvent` stream
//   7. Interactive controls bar (`pro_pill_indicator`), multiple dynamic `ResponseBend` dividers,
//      dynamic chips (`> 3` `"+ N more"` collapse, `Next` vs `Queued`), & chip removal
//   8. Real `primitives/clipboard.k` copy, 1.8s `pro_check_draw` expiry (including under reduced motion),
//      rolling duration/tokens (`6.4s · 182 tokens`), & floating `.overlay()` `pro_timed_toast`
//   9. `with_loading`, `with_empty`, custom builders, dark mode, & EN/ZH bilingual rendering
//  10. Responsive desktop (1280x760) vs mobile (390x760 & narrow < 380) + session-isolated `demo(ui)`

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.response_stream;

fn stream_frame(
    rs: kui_response_stream::ResponseStream&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
    stage_pad_x: f32 = 0.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = rs.render(ui);
    var root = kui_ui::div(ui).size_full();
    if stage_pad_x > 0.0 {
        root = root.px_pad(stage_pad_x);
    }
    root = root.child(el);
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
    let el = kui_response_stream::demo(ui);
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

fn press_key(ui: kui_ui::Ui&, key_name: const u8[:]) {
    ui.push_event_key(
        kui_ui::UiEvent {
            kind: kui_ui::UiEventKind.KeyDown,
            ..
        },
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

fn find_text_cmd_exact(dl: const kui_ui::DrawList&, needle: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < dl.texts.len {
        let s = kui_ui::text_slice(dl, dl.texts[idx]);
        if s == needle { return idx; }
        idx += 1;
    }
    -1
}

fn has_text_exact(dl: const kui_ui::DrawList&, needle: const u8[:]) -> bool {
    find_text_cmd_exact(dl, needle) >= 0
}

fn has_text_substr(dl: const kui_ui::DrawList&, needle: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < dl.texts.len {
        let s = kui_ui::text_slice(dl, dl.texts[idx]);
        if needle.len <= s.len {
            var pos: i64 = 0;
            while pos + needle.len <= s.len {
                if s[pos..(pos + needle.len)] == needle { return true; }
                pos += 1;
            }
        }
        idx += 1;
    }
    false
}

// 1. Direct port of Rust unit test `parse_stream_segments_splits_words_paragraphs_and_code_fences`
fn test_parse_stream_segments_splits_words_paragraphs_and_code_fences() {
    let segs = kui_response_stream::parse_stream_segments(kui_response_stream::default_stream_text());
    assert(segs.len > 45);
    assert(segs.len == 65);

    var found_ts_fence = false;
    var found_para_break = false;
    var word_count: i64 = 0;
    var idx: i64 = 0;
    while idx < segs.len {
        match segs[idx].kind {
            Word => { word_count += 1; },
            ParagraphBreak => { found_para_break = true; },
            CodeFence => {
                if segs[idx].has_lang && segs[idx].lang == "ts" {
                    found_ts_fence = true;
                    assert(segs[idx].text == "const enabled = flags.check(\"billing_v2\", { orgId, cohort: \"canary_10\" });");
                }
            },
        }
        idx += 1;
    }
    assert(found_ts_fence);
    assert(found_para_break);
    assert(word_count == 63);
    assert(segs[0].text == "Roll");
    assert(segs[33].kind == kui_response_stream::StreamSegmentKind.CodeFence);
    assert(segs[34].text == "Second,");
    assert(segs[49].kind == kui_response_stream::StreamSegmentKind.ParagraphBreak);
    assert(segs[50].text == "Third,");

    // Edge cases: CRLF, multiple blank lines, fence without lang, unclosed trailing fence
    let custom = "Alpha  beta\r\n\r\n\r\nGamma\r\n```\nline1\nline2\n```\n```sh\necho ok";
    let csegs = kui_response_stream::parse_stream_segments(custom);
    assert(csegs.len == 6); // Alpha, beta, ParagraphBreak, Gamma, CodeFence(no lang), CodeFence(sh)
    assert(csegs[0].text == "Alpha");
    assert(csegs[1].text == "beta");
    assert(csegs[2].kind == kui_response_stream::StreamSegmentKind.ParagraphBreak);
    assert(csegs[3].text == "Gamma");
    assert(csegs[4].kind == kui_response_stream::StreamSegmentKind.CodeFence);
    assert(!csegs[4].has_lang);
    assert(csegs[4].text == "line1\nline2");
    assert(csegs[5].kind == kui_response_stream::StreamSegmentKind.CodeFence);
    assert(csegs[5].has_lang && csegs[5].lang == "sh");
    assert(csegs[5].text == "echo ok");
}

// 2. Direct port of Rust unit test `default_chips_pair_steer_and_next_queued_entries`
fn test_default_chips_pair_steer_and_next_queued_entries() {
    let chips = kui_response_stream::default_steer_chips();
    assert(chips.len == 2);
    assert(chips[0].id == "c1");
    assert(chips[0].kind == kui_response_stream::ResponseChipKind.Steer);
    assert(chips[1].id == "c2");
    assert(chips[1].kind == kui_response_stream::ResponseChipKind.Queued);
    assert(kui_response_stream::default_status() == kui_response_stream::ResponseStreamStatus.Streaming);
}

// 3. Default story visual parity (matches b9_response_stream_rust_desk.png)
fn test_default_story_visual_parity() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);

    var rs = kui_response_stream::new("response-stream");
    assert(rs.id() == "response-stream");
    assert(rs.status() == kui_response_stream::ResponseStreamStatus.Streaming);
    assert(rs.word_cursor() == 31);
    assert(rs.segment_count() == 65);
    assert(rs.chips().len == 0);
    assert(rs.bends().len == 0);
    assert(!rs.interactive_controls);
    assert(rs.meta().tokens == 182);
    assert(rs.meta().duration_ms == 6400);
    assert(rs.agent().id == "claude-atlas");
    assert(rs.agent().name == "Atlas");

    stream_frame(rs, ui, dl, 1280.0, 760.0);
    let base = kui_response_stream::stream_base_eid("response-stream");

    // Region ARIA + label
    let root_idx = find_node_by_eid(ui, base);
    assert(root_idx >= 0);
    assert(ui.nodes[root_idx].style.role == kgpui::Role.Region);
    assert(ui.node_str(ui.nodes[root_idx].aria_offset, ui.nodes[root_idx].aria_len) == "Atlas answer");

    // Controls bar & steer chips are OFF by default (matches Rust default story)
    assert(!has_text_exact(dl, "Inject steer"));
    assert(!has_text_exact(dl, "Steer"));
    assert(!has_text_exact(dl, "Next"));

    // Prompt bubble: right-aligned, rounded_br(4.0), rounded_tl(12.0), shadow_xs
    assert(has_text_exact(dl, "How should we roll out the new billing page?"));
    let pb_idx = find_node_by_eid(ui, kui_response_stream::prompt_bubble_eid(base));
    assert(pb_idx >= 0);
    assert(abs(ui.nodes[pb_idx].style.corners.top_left - 12.0) < 0.01);
    assert(abs(ui.nodes[pb_idx].style.corners.bottom_right - 4.0) < 0.01);
    assert(ui.nodes[pb_idx].style.has_shadow);

    // Answer card: max_w(540), pro_card_shadow, header Atlas + Writing, Stop + Esc
    let card_b = ui.bounds_of(kui_response_stream::card_eid(base));
    assert(card_b.size.width > 500.0 && card_b.size.width <= 540.5);
    let card_idx = find_node_by_eid(ui, kui_response_stream::card_eid(base));
    assert(card_idx >= 0 && ui.nodes[card_idx].style.has_shadow);
    assert(has_text_exact(dl, "Atlas"));
    assert(has_text_exact(dl, "Writing"));
    assert(has_text_exact(dl, "Stop"));
    assert(has_text_exact(dl, "Esc"));
    let stop_b = ui.bounds_of(kui_response_stream::stop_btn_eid(base));
    assert(stop_b.size.width > 65.0 && stop_b.size.width < 140.0);
    assert(abs(stop_b.size.height - 28.0) <= 1.0);
    assert(dl.shadows.len >= 3); // prompt shadow_xs + card pro_card_shadow + Stop shadow_xs
}

// 4. Inline caret immediately after last streamed word + monospace code fence
fn test_inline_caret_placement_and_mono_code_fence() {
    kui_ui::set_test_clock(true, 200.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);

    var rs = kui_response_stream::new("caret-test");
    // Advance clock to reach word_cursor == 36 ("Second, ramp |") just like b9_response_stream_rust_desk.png
    stream_frame(rs, ui, dl, 1280.0, 760.0);
    var step_i: i64 = 0;
    while step_i < 6 {
        kui_ui::advance_test_clock(0.10);
        stream_frame(rs, ui, dl, 1280.0, 760.0);
        step_i += 1;
    }
    assert(rs.word_cursor() == 36);
    assert(rs.status() == kui_response_stream::ResponseStreamStatus.Streaming);

    // Verify monospace font on fenced TypeScript code block
    let code_ti = find_text_cmd_exact(dl, "const enabled = flags.check(\"billing_v2\", { orgId, cohort: \"canary_10\" });");
    assert(code_ti >= 0);
    assert(dl.texts[code_ti].family == kui_ui::FontFamily.Mono);
    assert(has_text_exact(dl, "ts"));

    // Verify "Second," and "ramp" rendered, and inline caret sits immediately after "ramp"
    let second_ti = find_text_cmd_exact(dl, "Second,");
    let ramp_ti = find_text_cmd_exact(dl, "ramp");
    assert(second_ti >= 0 && ramp_ti >= 0);

    let base = kui_response_stream::stream_base_eid("caret-test");
    let caret_b = ui.bounds_of(kui_response_stream::caret_eid(base));
    let card_b = ui.bounds_of(kui_response_stream::card_eid(base));
    assert(caret_b.size.width > 1.5 && caret_b.size.width < 3.0);
    assert(caret_b.size.height > 14.0 && caret_b.size.height < 16.0);

    let ramp_x = dl.texts[ramp_ti].x;
    let ramp_y = dl.texts[ramp_ti].y;
    let ramp_lh = dl.texts[ramp_ti].line_height;
    let caret_cy = caret_b.origin.y + caret_b.size.height * 0.5;
    let ramp_cy = ramp_y + ramp_lh * 0.5;

    // Caret must sit right after "ramp" (NOT pushed to card right edge!)
    assert(caret_b.origin.x > ramp_x + 20.0);
    assert(caret_b.origin.x < ramp_x + 65.0);
    assert(caret_b.origin.x < card_b.origin.x + card_b.size.width * 0.5);
    assert(abs(caret_cy - ramp_cy) <= 4.0);

    // First paragraph must wrap across multiple lines
    let first_ti = find_text_cmd_exact(dl, "Roll");
    let pay_ti = find_text_cmd_exact(dl, "payment.");
    assert(first_ti >= 0 && pay_ti >= 0);
    assert(dl.texts[pay_ti].y > dl.texts[first_ti].y + 15.0);
}

// 5. Streaming advances under normal AND reduced motion + tail-word arrival fade
fn test_streaming_advances_under_normal_and_reduced_motion() {
    kui_ui::set_test_clock(true, 300.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);

    // A) Normal motion: tail word fades in immediately after advance (`newest_alpha < 1.0`)
    ui.reduced_motion = false;
    kui::theme_global_mut().reduced_motion = false;
    var rs_norm = kui_response_stream::new("norm-stream");
    stream_frame(rs_norm, ui, dl, 1280.0, 760.0);
    // Two 0.08s ticks -> 0.16 * 8.5 = 1.36 -> cursor advances by 1 at exact `now` (`newest_age == 0`)
    kui_ui::advance_test_clock(0.08);
    stream_frame(rs_norm, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.08);
    stream_frame(rs_norm, ui, dl, 1280.0, 760.0);
    assert(rs_norm.word_cursor() == 32);
    let tail_ti = find_text_cmd_exact(dl, "first");
    let early_ti = find_text_cmd_exact(dl, "Roll");
    assert(tail_ti >= 0 && early_ti >= 0);
    assert(dl.texts[tail_ti].color.a < dl.texts[early_ti].color.a * 0.75);

    // B) Reduced motion (`ui.reduced_motion = true` & `theme.reduced_motion = true`):
    //    Stream MUST NOT freeze; still advances all the way to Done!
    ui.reduced_motion = true;
    kui::theme_global_mut().reduced_motion = true;
    defer { kui::theme_global_mut().reduced_motion = false; }

    var rs_rm = kui_response_stream::new("rm-stream");
    stream_frame(rs_rm, ui, dl, 1280.0, 760.0);
    let start_c = rs_rm.word_cursor();
    var ticks: i64 = 0;
    while ticks < 50 && rs_rm.status() == kui_response_stream::ResponseStreamStatus.Streaming {
        kui_ui::advance_test_clock(0.10);
        stream_frame(rs_rm, ui, dl, 1280.0, 760.0);
        ticks += 1;
    }
    assert(rs_rm.word_cursor() > start_c);
    assert(rs_rm.word_cursor() == 65);
    assert(rs_rm.status() == kui_response_stream::ResponseStreamStatus.Done);
    // Tail opacity stays full (un-dimmed) under reduced motion
    let end_ti = find_text_cmd_exact(dl, "charges.");
    let start_ti = find_text_cmd_exact(dl, "Roll");
    assert(end_ti >= 0 && start_ti >= 0);
    assert(abs(dl.texts[end_ti].color.a - dl.texts[start_ti].color.a) < 0.01);
}

// 6. Real `Escape` stop, Continue, Fail, Retry, Dismiss, Stream again, Regenerate & Events
fn test_escape_stop_continue_fail_retry_dismiss_regenerate_lifecycle() {
    kui_ui::set_test_clock(true, 400.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;

    // A) `with_esc_to_stop(false)` ignores Escape
    var no_esc = kui_response_stream::new("no-esc").with_esc_to_stop(false);
    let no_esc_base = kui_response_stream::stream_base_eid("no-esc");
    stream_frame(no_esc, ui, dl, 1280.0, 760.0);
    ui.set_focus(no_esc_base, true);
    press_key(ui, "Escape");
    stream_frame(no_esc, ui, dl, 1280.0, 760.0);
    assert(no_esc.status() == kui_response_stream::ResponseStreamStatus.Streaming);

    // B) Default `esc_to_stop == true`: Escape stops immediately when focused!
    var rs = kui_response_stream::new("lifecycle-stream");
    let base = kui_response_stream::stream_base_eid("lifecycle-stream");
    stream_frame(rs, ui, dl, 1280.0, 760.0);

    // Unfocused Escape does NOT stop this stream
    ui.clear_focus();
    press_key(ui, "Escape");
    stream_frame(rs, ui, dl, 1280.0, 760.0);
    assert(rs.status() == kui_response_stream::ResponseStreamStatus.Streaming);

    // Focus region & press Escape -> stops at exact word_cursor
    ui.set_focus(base, true);
    let cursor_before_stop = rs.word_cursor();
    press_key(ui, "Escape");
    stream_frame(rs, ui, dl, 1280.0, 760.0);
    assert(rs.status() == kui_response_stream::ResponseStreamStatus.Stopped);
    assert(rs.word_cursor() == cursor_before_stop);
    assert(has_text_exact(dl, "Stopped"));
    assert(has_text_substr(dl, "Stopped at "));
    assert(has_text_exact(dl, "Continue"));
    assert(has_text_exact(dl, "Dismiss"));

    // Click Continue -> resumes from exact cursor
    click_eid(ui, kui_response_stream::continue_btn_eid(base));
    stream_frame(rs, ui, dl, 1280.0, 760.0);
    assert(rs.status() == kui_response_stream::ResponseStreamStatus.Streaming);
    assert(rs.word_cursor() == cursor_before_stop);

    // Advance a few words, then Fail -> preserves exact cursor, shows red cut line + error
    kui_ui::advance_test_clock(0.10);
    stream_frame(rs, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.10);
    stream_frame(rs, ui, dl, 1280.0, 760.0);
    let cursor_at_fail = rs.word_cursor();
    assert(cursor_at_fail > cursor_before_stop);

    rs.fail_stream();
    stream_frame(rs, ui, dl, 1280.0, 760.0);
    assert(rs.status() == kui_response_stream::ResponseStreamStatus.Failed);
    assert(rs.word_cursor() == cursor_at_fail);
    assert(has_text_exact(dl, "Failed"));
    assert(has_text_substr(dl, "Interrupted at "));
    assert(has_text_exact(dl, "Upstream model stream dropped (HTTP 502) — partial output preserved."));
    assert(has_text_exact(dl, "Retry"));

    // Click Retry -> resumes from exact failure cursor
    click_eid(ui, kui_response_stream::retry_btn_eid(base));
    stream_frame(rs, ui, dl, 1280.0, 760.0);
    assert(rs.status() == kui_response_stream::ResponseStreamStatus.Streaming);
    assert(rs.word_cursor() == cursor_at_fail);

    // Click Stop button -> Stopped, then Click Dismiss -> Dismissed view
    click_eid(ui, kui_response_stream::stop_btn_eid(base));
    stream_frame(rs, ui, dl, 1280.0, 760.0);
    assert(rs.status() == kui_response_stream::ResponseStreamStatus.Stopped);

    click_eid(ui, kui_response_stream::dismiss_stop_eid(base));
    stream_frame(rs, ui, dl, 1280.0, 760.0);
    assert(rs.is_dismissed());
    assert(has_text_exact(dl, "Partial response dismissed."));
    assert(has_text_exact(dl, "Stream again"));

    // Click "Stream again" -> Regenerated from cursor 2
    click_eid(ui, kui_response_stream::restore_dismissed_eid(base));
    stream_frame(rs, ui, dl, 1280.0, 760.0);
    assert(!rs.is_dismissed());
    assert(rs.status() == kui_response_stream::ResponseStreamStatus.Streaming);
    assert(rs.word_cursor() == 2);

    // Verify complete typed event sequence
    let evs = rs.drain_events();
    assert(evs.len == 7);
    assert(match evs[0] { Stopped s => s.word_index == cursor_before_stop, _ => false });
    assert(match evs[1] { Continued c => c.word_index == cursor_before_stop, _ => false });
    assert(match evs[2] { Failed f => f.word_index == cursor_at_fail, _ => false });
    assert(match evs[3] { Retried r => r.word_index == cursor_at_fail, _ => false });
    assert(match evs[4] { Stopped s => s.word_index == cursor_at_fail, _ => false });
    assert(match evs[5] { Dismissed => true, _ => false });
    assert(match evs[6] { Regenerated => true, _ => false });
    assert(rs.events().len == 0);
}

// 7. Interactive controls bar, multiple dynamic bends, > 3 chips collapse & chip removal
fn test_multiple_steer_bends_chips_collapse_and_removal() {
    kui_ui::set_test_clock(true, 500.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;

    var init_chips: kui_response_stream::ResponseSteerChip[..3] = [];
    init_chips.resize(3, kui_response_stream::ResponseSteerChip {});
    init_chips[0] = kui_response_stream::new("c1", "Keep rollout behind flag billing_v2", kui_response_stream::ResponseChipKind.Steer);
    init_chips[1] = kui_response_stream::new("c2", "Draft the customer migration email next", kui_response_stream::ResponseChipKind.Queued);
    init_chips[2] = kui_response_stream::new("c3", "Notify enterprise CSMs after canary", kui_response_stream::ResponseChipKind.Queued);

    var rs = kui_response_stream::new("steer-stream")
        .with_controls(true)
        .with_chips(init_chips);
    let base = kui_response_stream::stream_base_eid("steer-stream");

    stream_frame(rs, ui, dl, 1280.0, 760.0);
    // Controls bar visible with 4 status tabs + Inject steer
    assert(has_text_exact(dl, "Streaming"));
    assert(has_text_exact(dl, "Stopped"));
    assert(has_text_exact(dl, "Failed"));
    assert(has_text_exact(dl, "Done"));
    assert(has_text_exact(dl, "Inject steer"));
    // First queued chip shows "Next", second queued chip shows "Queued"
    assert(has_text_exact(dl, "Steer"));
    assert(has_text_exact(dl, "Next"));
    assert(has_text_exact(dl, "Queued"));
    assert(!has_text_substr(dl, " more"));

    // Inject 2 steers at DIFFERENT word positions -> 5 total chips & 2 distinct bends!
    let pos1 = rs.word_cursor();
    click_eid(ui, kui_response_stream::add_steer_btn_eid(base));
    stream_frame(rs, ui, dl, 1280.0, 760.0);
    assert(rs.chips().len == 4);
    assert(rs.bends().len == 1);
    assert(rs.bends()[0].word_index == pos1);
    // > 3 chips collapses with "+ 1 more"
    assert(has_text_exact(dl, "+ 1 more"));

    // Advance stream by several words and inject 2nd steer
    var k: i64 = 0;
    while k < 4 {
        kui_ui::advance_test_clock(0.10);
        stream_frame(rs, ui, dl, 1280.0, 760.0);
        k += 1;
    }
    let pos2 = rs.word_cursor();
    assert(pos2 > pos1);
    click_eid(ui, kui_response_stream::add_steer_btn_eid(base));
    stream_frame(rs, ui, dl, 1280.0, 760.0);
    assert(rs.chips().len == 5);
    assert(rs.bends().len == 2);
    assert(rs.bends()[0].word_index == pos1);
    assert(rs.bends()[1].word_index == pos2);
    assert(rs.bends()[0].text == "Include 5% canary error-budget threshold");
    assert(rs.bends()[1].text == "Keep rollback command to a single CLI line");
    assert(has_text_exact(dl, "+ 2 more"));

    // Click "+ 2 more" -> expands all 5 chips
    click_eid(ui, kui_response_stream::expand_chips_eid(base));
    stream_frame(rs, ui, dl, 1280.0, 760.0);
    assert(!has_text_substr(dl, " more"));
    assert(has_text_exact(dl, "Include 5% canary error-budget threshold"));
    assert(has_text_exact(dl, "Keep rollback command to a single CLI line"));

    // Click Done tab -> reveals BOTH inline bend dividers in the completed body!
    click_eid(ui, kui_response_stream::status_tab_eid(base, kui_response_stream::ResponseStreamStatus.Done));
    stream_frame(rs, ui, dl, 1280.0, 760.0);
    assert(rs.status() == kui_response_stream::ResponseStreamStatus.Done);
    assert(rs.word_cursor() == 65);

    // Click close button on chip "c2" -> removes only "c2" and emits ChipRemoved
    click_eid(ui, kui_response_stream::rm_chip_eid(base, "c2"));
    stream_frame(rs, ui, dl, 1280.0, 760.0);
    assert(rs.chips().len == 4);
    assert(!has_text_exact(dl, "Draft the customer migration email next"));
    // Remaining queued chip "c3" promotes from "Queued" to "Next"!
    assert(has_text_exact(dl, "Next"));
    assert(!has_text_exact(dl, "Queued"));
    let evs = rs.drain_events();
    assert(evs.len == 1);
    assert(match evs[0] { ChipRemoved cr => cr.id == "c2", _ => false });

    // Verify explicit `with_bends` renders multiple bends at distinct vertical rows in body
    var bends_pair: kui_response_stream::ResponseBend[..2] = [];
    bends_pair.resize(2, kui_response_stream::ResponseBend {});
    bends_pair[0] = kui_response_stream::new(5, "First steer bend");
    bends_pair[1] = kui_response_stream::new(40, "Second steer bend");
    var bend_only = kui_response_stream::new("bend-only")
        .with_status(kui_response_stream::ResponseStreamStatus.Done)
        .with_bends(bends_pair);
    var dl_b = kui_ui::DrawList { .. };
    stream_frame(bend_only, ui, dl_b, 1280.0, 760.0);
    let b1_ti = find_text_cmd_exact(dl_b, "First steer bend");
    let b2_ti = find_text_cmd_exact(dl_b, "Second steer bend");
    assert(b1_ti >= 0 && b2_ti >= 0);
    assert(dl_b.texts[b2_ti].y > dl_b.texts[b1_ti].y + 40.0);
}

// 8. Real clipboard copy, 1.8s check expiry (even under rm), rolling meta, & overlay toast
fn test_real_clipboard_copy_1800ms_expiry_and_overlay_toast() {
    kui_ui::set_test_clock(true, 600.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;

    var rs = kui_response_stream::new("copy-stream")
        .with_status(kui_response_stream::ResponseStreamStatus.Done)
        .with_meta(182, 6400);
    let base = kui_response_stream::stream_base_eid("copy-stream");

    stream_frame(rs, ui, dl, 1280.0, 760.0);
    let card_b_before = ui.bounds_of(kui_response_stream::card_eid(base));
    assert(has_text_exact(dl, "6.4s"));
    assert(has_text_exact(dl, "182"));
    assert(has_text_exact(dl, "tokens"));
    assert(!has_text_exact(dl, "Copied answer to clipboard"));

    // Click Copy button -> writes real clipboard via primitives/clipboard.k!
    click_eid(ui, kui_response_stream::copy_btn_eid(base));
    stream_frame(rs, ui, dl, 1280.0, 760.0);

    assert(ui.clipboard_pending);
    assert(kui::clipboard_read(ui) == kui_response_stream::default_stream_text());
    assert(has_text_exact(dl, "Copied answer to clipboard"));
    assert(find_node_by_eid(ui, kui_response_stream::copy_chk_el_eid(base)) >= 0);
    let cp_idx1 = find_node_by_eid(ui, kui_response_stream::copy_btn_eid(base));
    assert(cp_idx1 >= 0 && ui.nodes[cp_idx1].style.checked);

    // Overlay toast must NOT shift card position or height!
    let card_b_after = ui.bounds_of(kui_response_stream::card_eid(base));
    assert(abs(card_b_after.origin.y - card_b_before.origin.y) < 0.5);
    assert(abs(card_b_after.size.height - card_b_before.size.height) < 0.5);

    // Check Copied event
    let evs = rs.drain_events();
    assert(evs.len == 1);
    assert(match evs[0] { Copied cp => cp.text == kui_response_stream::default_stream_text(), _ => false });

    // At +1.0s: copy check still active (< 1.8s)
    kui_ui::advance_test_clock(1.0);
    stream_frame(rs, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_response_stream::copy_chk_el_eid(base)) >= 0);
    assert(has_text_exact(dl, "Copied answer to clipboard"));

    // At +1.85s (even under reduced_motion!): copy receipt expires while toast still lives until 2.6s
    kui_ui::advance_test_clock(0.85);
    stream_frame(rs, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_response_stream::copy_chk_el_eid(base)) < 0);
    let cp_idx2 = find_node_by_eid(ui, kui_response_stream::copy_btn_eid(base));
    assert(cp_idx2 >= 0 && !ui.nodes[cp_idx2].style.checked);
    assert(has_text_exact(dl, "Copied answer to clipboard"));

    // At +2.70s: overlay toast auto-dismisses cleanly
    kui_ui::advance_test_clock(0.85);
    stream_frame(rs, ui, dl, 1280.0, 760.0);
    assert(!has_text_exact(dl, "Copied answer to clipboard"));

    // Click Regenerate icon button -> restarts streaming at cursor 2
    click_eid(ui, kui_response_stream::regen_btn_eid(base));
    stream_frame(rs, ui, dl, 1280.0, 760.0);
    assert(rs.status() == kui_response_stream::ResponseStreamStatus.Streaming);
    assert(rs.word_cursor() == 2);
}

// 9. Loading skeleton, empty state, custom builders, dark mode, & EN/ZH bilingual
fn test_loading_empty_custom_builders_dark_and_zh() {
    kui_ui::set_test_clock(true, 700.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;

    // Loading state
    var load_rs = kui_response_stream::new("load-rs").with_loading(true);
    let load_base = kui_response_stream::stream_base_eid("load-rs");
    stream_frame(load_rs, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_response_stream::loading_eid(load_base)) >= 0);
    assert(!has_text_exact(dl, "Atlas"));

    // Empty state EN & ZH
    var empty_rs = kui_response_stream::new("empty-rs").with_empty(true);
    let empty_base = kui_response_stream::stream_base_eid("empty-rs");
    stream_frame(empty_rs, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_response_stream::empty_eid(empty_base)) >= 0);
    assert(has_text_exact(dl, "No response streaming"));

    ui.chinese = true;
    stream_frame(empty_rs, ui, dl, 1280.0, 760.0);
    assert(has_text_exact(dl, "暂无流式回答"));
    ui.chinese = false;

    // Custom builders + multi-line code fence + without_prompt + Dark mode + UiLanguage.Chinese
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::sync_theme_to_ui(ui);
    kui::set_ui_language(kui::UiLanguage.Chinese);
    defer {
        kui::set_ui_language(kui::UiLanguage.English);
        kui::reset_theme();
    }

    var custom = kui_response_stream::new("custom-rs")
        .with_agent("ops-agent", "Nova")
        .without_prompt()
        .with_text("Deploy steps:\n\n```bash\nkubectl apply -f deploy.yaml\nkubectl rollout status deploy/web\n```\n\nDone.")
        .with_status(kui_response_stream::ResponseStreamStatus.Done)
        .with_meta(94, 2300);
    stream_frame(custom, ui, dl, 1280.0, 760.0);
    assert(has_text_exact(dl, "Nova"));
    assert(!has_text_exact(dl, "How should we roll out the new billing page?"));
    assert(has_text_exact(dl, "bash"));
    assert(has_text_exact(dl, "kubectl apply -f deploy.yaml"));
    assert(has_text_exact(dl, "kubectl rollout status deploy/web"));
    assert(has_text_exact(dl, "2.3s"));
    assert(has_text_exact(dl, "94"));
    assert(has_text_exact(dl, "Tokens"));

    // Chinese streaming state label
    var zh_stream = kui_response_stream::new("zh-stream");
    stream_frame(zh_stream, ui, dl, 1280.0, 760.0);
    assert(has_text_exact(dl, "正在输出"));
    assert(has_text_exact(dl, "停止"));

    // Empty raw text edge case transitions cleanly to Done without panicking
    var blank_rs = kui_response_stream::new("blank-rs").with_text("");
    assert(blank_rs.segment_count() == 0);
    assert(blank_rs.word_cursor() == 0);
    stream_frame(blank_rs, ui, dl, 1280.0, 760.0);
    assert(blank_rs.status() == kui_response_stream::ResponseStreamStatus.Done);
}

// 10. Desktop (1280x760) vs Mobile (390x760 & narrow < 380) + Demo session isolation
fn test_responsive_and_demo_session_isolation() {
    kui_ui::set_test_clock(true, 800.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;

    // Desktop 1280x760 -> indent_px == 24.0
    var rs = kui_response_stream::new("resp-stream");
    let base = kui_response_stream::stream_base_eid("resp-stream");
    stream_frame(rs, ui, dl, 1280.0, 760.0);
    stream_frame(rs, ui, dl, 1280.0, 760.0);
    let body_idx_d = find_node_by_eid(ui, kui_response_stream::body_col_eid(base));
    assert(body_idx_d >= 0);
    assert(abs(ui.nodes[body_idx_d].style.padding.left - 24.0) < 0.01);

    // Mobile 390x760 inside AffectProStage (16px horizontal padding -> 358px < 380px -> narrow!)
    stream_frame(rs, ui, dl, 390.0, 760.0, 16.0);
    stream_frame(rs, ui, dl, 390.0, 760.0, 16.0);
    let body_idx_m = find_node_by_eid(ui, kui_response_stream::body_col_eid(base));
    assert(body_idx_m >= 0);
    assert(abs(ui.nodes[body_idx_m].style.padding.left - 0.0) < 0.01);
    let card_b_m = ui.bounds_of(kui_response_stream::card_eid(base));
    assert(card_b_m.size.width <= 358.5);
    let pb_b_m = ui.bounds_of(kui_response_stream::prompt_bubble_eid(base));
    assert(pb_b_m.size.width <= 358.0 * 0.84 + 1.0);

    // Direct mobile 390x760 without stage padding also renders cleanly with zero overflow
    stream_frame(rs, ui, dl, 390.0, 760.0, 0.0);
    stream_frame(rs, ui, dl, 390.0, 760.0, 0.0);
    let card_b_390 = ui.bounds_of(kui_response_stream::card_eid(base));
    assert(card_b_390.size.width <= 390.5);

    // Session-isolated demo(ui) across preview_slot 0 and 1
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
    assert(has_text_exact(dl0, "Writing"));
    assert(has_text_exact(dl1, "Writing"));

    // Stop slot 0 via Stop button click -> slot 1 stays Streaming!
    let base0 = kui_response_stream::stream_base_eid("response-stream");
    click_eid(ui0, kui_response_stream::stop_btn_eid(base0));
    demo_frame(ui0, dl0, 1280.0, 760.0);
    demo_frame(ui1, dl1, 1280.0, 760.0);
    assert(has_text_exact(dl0, "Stopped"));
    assert(has_text_exact(dl1, "Writing"));

    // Legacy `render_response_stream(ui, id)` compatibility entrypoint works cleanly
    var ui_leg = kui_ui::Ui { .. };
    var dl_leg = kui_ui::DrawList { .. };
    kui::init(ui_leg);
    ui_leg.preview_slot = 2;
    ui_leg.begin_frame(1280.0, 760.0);
    let leg_el = kui_response_stream::render_response_stream(ui_leg, "legacy-rs");
    let leg_root = kui_ui::div(ui_leg).size_full().child(leg_el);
    kui_ui::finish_frame(ui_leg, dl_leg, leg_root.idx);
    assert(has_text_exact(dl_leg, "Atlas"));
    assert(has_text_exact(dl_leg, "Stop"));
}

fn main() {
    test_parse_stream_segments_splits_words_paragraphs_and_code_fences();
    test_default_chips_pair_steer_and_next_queued_entries();
    test_default_story_visual_parity();
    test_inline_caret_placement_and_mono_code_fence();
    test_streaming_advances_under_normal_and_reduced_motion();
    test_escape_stop_continue_fail_retry_dismiss_regenerate_lifecycle();
    test_multiple_steer_bends_chips_collapse_and_removal();
    test_real_clipboard_copy_1800ms_expiry_and_overlay_toast();
    test_loading_empty_custom_builders_dark_and_zh();
    test_responsive_and_demo_session_isolation();
    print("response_stream_test: ALL 10 TESTS PASSED\n");
}
