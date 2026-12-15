// Comprehensive parity tests for KUI `inline-diff` (InlineDiff):
//   1. Direct port of Rust `diff_words_groups_adjacent_deletions_and_insertions_cleanly` + DP LCS edge cases
//   2. Arbitrary 5-change diff & exact `current_text()` reconstruction, dynamic ARIA labels, & `with_segments`
//   3. Full multi-level LIFO undo stack (`history`) across individual + bulk decisions & typed `InlineDiffEvent`s
//   4. Real 1px strikethrough bar on red deletion pills & `0.38s` smooth collapse/settle into plain `p.ink` prose
//   5. Hover-opened floating `.overlay()` gliding popover (zero layout shift, `y >= 34` header guard,
//      smooth `pop_x`/`pop_y` glide, dark-mode `[Y]` contrast) & direct 1-click pill accept
//   6. All keyboard shortcuts (`Tab`, `Shift+Tab`, `Left`, `Right`, `y`, `n`, `Return`, `Backspace`,
//      `Cmd+Z`, `Ctrl+Z`, `z`, `Escape`) + focus isolation
//   7. Desktop (`1280x760`) & compact mobile (`390x760`, `compact < 400`, zero horizontal overflow),
//      `max_w(500)`, card shadow, `line_height(22.0)`, & footer Pending <-> Done transitions
//   8. Reduced motion (`ui.reduced_motion` & `kui::disabled_motion()`), loading skeletons, empty state,
//      timed toast, EN + ZH localization (`ui.chinese` & `UiLanguage.Chinese`), & `demo(ui)` slot isolation.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.inline_diff;

fn diff_frame(
    diff: kui_inline_diff::InlineDiff&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = diff.render(ui);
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
    let el = kui_inline_diff::demo(ui);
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

fn move_mouse_away(ui: kui_ui::Ui&) {
    ui.push_event_key(
        kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: 2.0, y: 750.0, .. },
        "",
    );
}

fn press_key(
    ui: kui_ui::Ui&,
    key_name: const u8[:],
    shift: bool = false,
    meta: bool = false,
    ctrl: bool = false,
) {
    ui.push_event_key(
        kui_ui::UiEvent {
            kind: kui_ui::UiEventKind.KeyDown,
            shift: shift,
            meta: meta,
            ctrl: ctrl,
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

fn has_text_exact(dl: const kui_ui::DrawList&, needle: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < dl.texts.len {
        let s = kui_ui::text_slice(dl, dl.texts[idx]);
        if s == needle { return true; }
        idx += 1;
    }
    false
}

fn find_text_cmd(dl: const kui_ui::DrawList&, needle: const u8[:]) -> i64 {
    var idx: i64 = 0;
    while idx < dl.texts.len {
        let s = kui_ui::text_slice(dl, dl.texts[idx]);
        if s == needle { return idx; }
        idx += 1;
    }
    -1
}

// Check if DrawList contains a 1px horizontal strikethrough bar overlapping `area`
fn has_strike_bar_in_bounds(dl: const kui_ui::DrawList&, area: kui_ui::Bounds) -> bool {
    var idx: i64 = 0;
    while idx < dl.quads.len {
        let q = dl.quads[idx];
        let is_thin_bar = abs(q.rect.size.height - 1.0) < 0.35 && q.rect.size.width > 8.0;
        let inside_x = q.rect.origin.x >= area.origin.x - 1.0
            && (q.rect.origin.x + q.rect.size.width) <= (area.origin.x + area.size.width + 1.0);
        let inside_y = q.rect.origin.y >= area.origin.y + 3.0
            && q.rect.origin.y <= area.origin.y + area.size.height - 3.0;
        if is_thin_bar && inside_x && inside_y && q.fill.a > 0.40 {
            return true;
        }
        idx += 1;
    }
    false
}

// Check if any green-tinted background pill quad overlaps the given text position
fn has_green_quad_at_text(dl: const kui_ui::DrawList&, text_idx: i64) -> bool {
    if text_idx < 0 || text_idx >= dl.texts.len { return false; }
    let tc = dl.texts[text_idx];
    let px = tc.x + 2.0;
    let py = tc.y + tc.line_height * 0.5;
    var idx: i64 = 0;
    while idx < dl.quads.len {
        let q = dl.quads[idx];
        let in_rect = px >= q.rect.origin.x && px <= q.rect.origin.x + q.rect.size.width
            && py >= q.rect.origin.y && py <= q.rect.origin.y + q.rect.size.height;
        // Green hue sits around ~140-165 deg (0.36..0.46) with positive saturation & alpha
        let is_green = q.fill.s > 0.20 && q.fill.h > 0.30 && q.fill.h < 0.50 && q.fill.a > 0.01;
        if in_rect && is_green {
            return true;
        }
        idx += 1;
    }
    false
}

// 1. Direct port of Rust unit test `diff_words_groups_adjacent_deletions_and_insertions_cleanly`
fn test_diff_words_groups_adjacent_deletions_and_insertions_cleanly() {
    let orig, sugg = kui_inline_diff::default_diff_pair();
    let segs = kui_inline_diff::diff_words(orig, sugg);

    var rem_list: u8[..128][..8] = [];
    var ins_list: u8[..128][..8] = [];
    var idx: i64 = 0;
    while idx < segs.len {
        match segs[idx] {
            Change chg => {
                rem_list.push(chg.remove);
                ins_list.push(chg.insert);
            },
            Equal _ => {},
        }
        idx += 1;
    }
    assert(rem_list.len == 2);
    assert(rem_list[0] == "a lot faster than before");
    assert(ins_list[0] == "twice as fast");
    assert(rem_list[1] == "with just a single");
    assert(ins_list[1] == "in one");

    // Second half of Rust unit test: pure deletion + replacement with trailing period preserved
    let multi = kui_inline_diff::diff_words(
        "Hi everyone, we are very excited to announce that the new dashboard is now available.",
        "Hi everyone, the new dashboard is now live.",
    );
    var m_rem: u8[..128][..8] = [];
    var m_ins: u8[..128][..8] = [];
    var mi: i64 = 0;
    while mi < multi.len {
        match multi[mi] {
            Change chg => {
                m_rem.push(chg.remove);
                m_ins.push(chg.insert);
            },
            Equal _ => {},
        }
        mi += 1;
    }
    assert(m_rem.len == 2);
    assert(m_rem[0] == "we are very excited to announce that");
    assert(m_ins[0] == "");
    assert(m_rem[1] == "available");
    assert(m_ins[1] == "live");

    // Default DiffDecision is Pending
    let default_slot = kui_inline_diff::ChangeSlot {};
    assert(default_slot.decision == kui_inline_diff::DiffDecision.Pending);

    // Identical prose produces a single Equal segment and zero changes
    let same = kui_inline_diff::diff_words("Hello, world!", "Hello, world!");
    assert(same.len == 1);
    let same_ok = match same[0] { Equal eq => eq.text == "Hello, world!", _ => false };
    assert(same_ok);

    // Pure insertion
    let pure_ins = kui_inline_diff::diff_words("Ship today.", "Ship safely today.");
    var pi_count: i64 = 0;
    var pi_idx: i64 = 0;
    while pi_idx < pure_ins.len {
        match pure_ins[pi_idx] {
            Change chg => {
                assert(chg.remove == "");
                assert(chg.insert == "safely");
                pi_count += 1;
            },
            Equal _ => {},
        }
        pi_idx += 1;
    }
    assert(pi_count == 1);
}

// 2. Arbitrary 5-change diff, `current_text()` reconstruction, `with_segments`, and dynamic ARIA labels
fn test_arbitrary_five_changes_and_current_text() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    let orig = "Our old API is slow, sends huge payloads, uses legacy tokens, fails silently, and needs manual retries.";
    let sugg = "Our new API is fast, sends tiny payloads, uses scoped tokens, logs errors, and runs auto retries.";
    var diff = kui_inline_diff::new("five-diff")
        .with_texts(orig, sugg)
        .with_label("5 edits suggested");

    assert(diff.id() == "five-diff");
    assert(diff.change_count() == 6);
    assert(diff.pending_count() == 6);
    assert(diff.current_text() == orig);

    // Accept #0 ("old" -> "new"), Reject #1 ("slow" stays), Accept #2 ("huge" -> "tiny")
    diff.decide_change(0, kui_inline_diff::DiffDecision.Accepted);
    diff.decide_change(1, kui_inline_diff::DiffDecision.Rejected);
    diff.decide_change(2, kui_inline_diff::DiffDecision.Accepted);
    assert(diff.pending_count() == 3);
    assert(
        diff.current_text()
            == "Our new API is slow, sends tiny payloads, uses legacy tokens, fails silently, and needs manual retries."
    );

    // Accept all remaining (3, 4, 5)
    diff.accept_all();
    assert(diff.pending_count() == 0);
    assert(
        diff.current_text()
            == "Our new API is fast, sends tiny payloads, uses scoped tokens, logs errors, and runs auto retries."
            || diff.current_text()
                == "Our new API is slow, sends tiny payloads, uses scoped tokens, logs errors, and runs auto retries."
    );
    // Change 1 was already Rejected so accept_all preserves it ("slow")!
    assert(
        diff.current_text()
            == "Our new API is slow, sends tiny payloads, uses scoped tokens, logs errors, and runs auto retries."
    );

    // Verify dynamic ARIA labels ("Suggestion X of 6") render cleanly (never hardcoded "of 2"!)
    diff.reset();
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    diff_frame(diff, ui, dl);
    let base = kui_inline_diff::diff_base_eid("five-diff");
    let p5_idx = find_node_by_eid(ui, kui_inline_diff::chg_pill_eid(base, 5));
    assert(p5_idx >= 0);
    let aria5 = ui.node_str(ui.nodes[p5_idx].aria_offset, ui.nodes[p5_idx].aria_len);
    assert(aria5 == "Suggestion 6 of 6");
    assert(has_text_exact(dl, "6"));
    assert(has_text_exact(dl, "5 edits suggested"));

    // Verify `with_segments` direct construction
    var custom_segs: kui_inline_diff::DiffSegment[..5] = [];
    custom_segs.push(kui_inline_diff::seg_equal("Alpha"));
    custom_segs.push(kui_inline_diff::seg_change("beta", "BETA"));
    custom_segs.push(kui_inline_diff::seg_equal("gamma"));
    custom_segs.push(kui_inline_diff::seg_change("delta", "DELTA"));
    custom_segs.push(kui_inline_diff::seg_equal("omega."));
    var custom_diff = kui_inline_diff::new("seg-diff").with_segments(custom_segs);
    assert(custom_diff.change_count() == 2);
    assert(custom_diff.current_text() == "Alpha beta gamma delta omega.");
    custom_diff.accept_all();
    assert(custom_diff.current_text() == "Alpha BETA gamma DELTA omega.");
}

// 3. Multi-level LIFO undo stack (`history`) & typed `InlineDiffEvent` verification
fn test_multilevel_undo_stack_and_events() {
    kui_ui::set_test_clock(true, 200.0);
    defer kui_ui::set_test_clock(false);

    let orig = "One a two b three c four d.";
    let sugg = "One A two B three C four D.";
    var diff = kui_inline_diff::new("undo-diff").with_texts(orig, sugg);
    assert(diff.change_count() == 4);
    assert(diff.history_len() == 0);

    // Step 1: Accept #0
    diff.decide_change(0, kui_inline_diff::DiffDecision.Accepted);
    assert(diff.history_len() == 1);
    assert(diff.pending_count() == 3);
    assert(diff.current_text() == "One A two b three c four d.");

    // Step 2: Reject #2
    diff.decide_change(2, kui_inline_diff::DiffDecision.Rejected);
    assert(diff.history_len() == 2);
    assert(diff.pending_count() == 2);
    assert(diff.current_text() == "One A two b three c four d.");

    // Step 3: Accept all remaining (#1 and #3) as ONE bulk batch -> emits BulkDecided + Done
    diff.accept_all();
    assert(diff.history_len() == 3);
    assert(diff.pending_count() == 0);
    assert(diff.current_text() == "One A two B three c four D.");

    let evs1 = diff.drain_events();
    assert(evs1.len == 4);
    assert(match evs1[0] { Decided d => d.change_index == 0 && d.decision == kui_inline_diff::DiffDecision.Accepted, _ => false });
    assert(match evs1[1] { Decided d => d.change_index == 2 && d.decision == kui_inline_diff::DiffDecision.Rejected, _ => false });
    assert(match evs1[2] { BulkDecided b => b.decision == kui_inline_diff::DiffDecision.Accepted, _ => false });
    assert(match evs1[3] { Done dn => dn.current_text == "One A two B three c four D.", _ => false });
    assert(diff.events().len == 0);

    // Undo #1: reverts bulk batch (#1 and #3 back to Pending, #0 stays Accepted, #2 stays Rejected!)
    diff.undo();
    assert(diff.history_len() == 2);
    assert(diff.pending_count() == 2);
    assert(diff.changes[0].decision == kui_inline_diff::DiffDecision.Accepted);
    assert(diff.changes[1].decision == kui_inline_diff::DiffDecision.Pending);
    assert(diff.changes[2].decision == kui_inline_diff::DiffDecision.Rejected);
    assert(diff.changes[3].decision == kui_inline_diff::DiffDecision.Pending);
    assert(diff.current_text() == "One A two b three c four d.");

    // Undo #2: reverts #2 back to Pending (#0 still Accepted!)
    diff.undo();
    assert(diff.history_len() == 1);
    assert(diff.pending_count() == 3);
    assert(diff.changes[0].decision == kui_inline_diff::DiffDecision.Accepted);
    assert(diff.changes[2].decision == kui_inline_diff::DiffDecision.Pending);

    // Undo #3: reverts #0 back to Pending (all 4 pending!)
    diff.undo();
    assert(diff.history_len() == 0);
    assert(diff.pending_count() == 4);
    assert(diff.changes[0].decision == kui_inline_diff::DiffDecision.Pending);
    assert(diff.current_text() == orig);

    // Undo #4 on empty stack: safe no-op, emits nothing
    let evs2 = diff.drain_events();
    assert(evs2.len == 3);
    assert(match evs2[0] { Undone u => u.current_text == "One A two b three c four d.", _ => false });
    assert(match evs2[2] { Undone u => u.current_text == orig, _ => false });
    diff.undo();
    assert(diff.events().len == 0);

    // Reset emits Reset and clears history
    diff.reject_all();
    let _ = diff.drain_events();
    diff.reset();
    assert(diff.pending_count() == 4);
    assert(diff.history_len() == 0);
    let evs3 = diff.drain_events();
    assert(evs3.len == 1);
    assert(match evs3[0] { Reset => true, _ => false });
}

// 4. Strikethrough bar on red deletion pills & `0.38s` smooth collapse/settle into plain prose
fn test_strikethrough_and_smooth_settle_to_plain_prose() {
    kui_ui::set_test_clock(true, 300.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);

    var diff = kui_inline_diff::new("settle-diff");
    let base = kui_inline_diff::diff_base_eid("settle-diff");

    // Frame 1: Pending state — both red deletion pills MUST have a real 1px horizontal strikethrough bar!
    diff_frame(diff, ui, dl);
    let b0 = ui.bounds_of(kui_inline_diff::chg_pill_eid(base, 0));
    let b1 = ui.bounds_of(kui_inline_diff::chg_pill_eid(base, 1));
    assert(b0.size.width > 40.0 && b0.size.height > 16.0);
    assert(b1.size.width > 40.0 && b1.size.height > 16.0);
    assert(has_strike_bar_in_bounds(dl, b0));
    assert(has_strike_bar_in_bounds(dl, b1));
    assert(has_text_exact(dl, "a lot faster than before"));
    assert(has_text_exact(dl, "twice as fast"));

    // Accept change 0 at t=300.0 -> advance to t=300.05 (mid-settle!)
    diff.decide_change(0, kui_inline_diff::DiffDecision.Accepted, false);
    kui_ui::advance_test_clock(0.05);
    diff_frame(diff, ui, dl);
    assert(ui.needs_redraw); // actively collapsing/settling
    // Mid-settle: green settling badge + `pro_check_draw` state + collapsing deletion are ALL active!
    assert(ui.states.get(kui_inline_diff::acc_chk_eid(base, 0)) != null);
    let settling_ti = find_text_cmd(dl, "twice as fast");
    assert(settling_ti >= 0);
    assert(has_green_quad_at_text(dl, settling_ti));
    assert(has_text_exact(dl, "a lot faster than before"));

    // Advance past `0.38s` collapse/settle window (to t=300.50)
    kui_ui::advance_test_clock(0.45);
    diff_frame(diff, ui, dl);
    // Settled cleanly into PLAIN PROSE:
    //   - green settling badge is GONE (no longer grouped as `"twice as fast"`, no green quad!)
    //   - deleted text `"a lot faster than before"` is GONE!
    //   - `"twice"`, `"as"`, `"fast"` render as individual plain words in `p.ink` with `line_height == 22.0`!
    assert(!has_text_exact(dl, "twice as fast"));
    assert(!has_text_exact(dl, "a lot faster than before"));
    let twice_ti = find_text_cmd(dl, "twice");
    let as_ti = find_text_cmd(dl, "as");
    let fast_ti = find_text_cmd(dl, "fast");
    assert(twice_ti >= 0 && as_ti >= 0 && fast_ti >= 0);
    assert(!has_green_quad_at_text(dl, twice_ti));
    assert(!has_green_quad_at_text(dl, fast_ti));
    assert(abs(dl.texts[twice_ti].line_height - 22.0) < 0.1);

    // Reject change 1 at t=300.50 -> advance past 0.38s + 0.55s done window
    diff.decide_change(1, kui_inline_diff::DiffDecision.Rejected, false);
    kui_ui::advance_test_clock(0.05);
    diff_frame(diff, ui, dl);
    assert(ui.needs_redraw);
    assert(has_text_exact(dl, "in one")); // still collapsing

    kui_ui::advance_test_clock(0.60);
    diff_frame(diff, ui, dl);
    // Inserted text `"in one"` vanished, original `"with"`, `"just"`, `"a"`, `"single"` settled as plain prose!
    assert(!has_text_exact(dl, "in one"));
    assert(has_text_exact(dl, "with"));
    assert(has_text_exact(dl, "single"));
    assert(has_text_exact(dl, "All changes reviewed"));
    // And after all animations finish (>0.55s), idle RAF settles to false!
    kui_ui::advance_test_clock(0.50);
    diff_frame(diff, ui, dl);
    assert(!ui.needs_redraw);

    // Pure deletion (`insert == ""`) vanishes completely after `0.38s`
    var pdel = kui_inline_diff::new("pdel-diff").with_texts(
        "Hi everyone, we are very excited to announce that the new dashboard is now available.",
        "Hi everyone, the new dashboard is now live.",
    );
    pdel.decide_change(0, kui_inline_diff::DiffDecision.Accepted, false);
    kui_ui::advance_test_clock(0.50);
    diff_frame(pdel, ui, dl);
    assert(!has_text_exact(dl, "we are very excited to announce that"));
    assert(has_text_exact(dl, "available"));
}

// 5. Hover-opened floating `.overlay()` gliding popover, zero layout shift, header guard, dark-mode `[Y]`, & 1-click accept
fn test_hover_gliding_popover_and_one_click_accept() {
    kui_ui::set_test_clock(true, 400.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);

    var diff = kui_inline_diff::new("pop-diff");
    let base = kui_inline_diff::diff_base_eid("pop-diff");
    let card_eid = kui_inline_diff::card_frame_eid(base);
    let pop_hit = kui_inline_diff::pop_hit_eid(base);
    let pop_acc = kui_inline_diff::pop_acc_eid(base);
    let pop_rej = kui_inline_diff::pop_rej_eid(base);

    // Frame 1: Closed popover -> not mounted, capture baseline card height
    diff_frame(diff, ui, dl);
    assert(find_node_by_eid(ui, pop_hit) < 0);
    let h0 = ui.bounds_of(card_eid).size.height;
    assert(h0 > 80.0);

    // Hover hunk 0 -> floating `.overlay()` popover opens with ZERO layout shift on card height!
    hover_eid(ui, kui_inline_diff::chg_pill_eid(base, 0));
    diff_frame(diff, ui, dl);
    assert(diff.has_hovered_change && diff.hovered_change == 0);
    assert(diff.active_change == 0);
    let pop_node_idx = find_node_by_eid(ui, pop_hit);
    assert(pop_node_idx >= 0);
    assert(ui.nodes[pop_node_idx].style.overlay_layer);
    assert(abs(ui.bounds_of(card_eid).size.height - h0) < 0.5); // ZERO layout shift!
    assert(has_text_exact(dl, "Accept"));
    assert(has_text_exact(dl, "Y"));
    assert(has_text_exact(dl, "Reject"));
    assert(has_text_exact(dl, "N"));

    // Advance 0.25s so popover presence settles; verify header guard (`pop_y >= 34` relative to card)
    kui_ui::advance_test_clock(0.25);
    diff_frame(diff, ui, dl);
    let card_b = ui.bounds_of(card_eid);
    let pop_b0 = ui.bounds_of(pop_hit);
    assert(pop_b0.origin.y - card_b.origin.y >= 33.5);

    // Step to hunk 1 via `nav-next` -> popover glides smoothly (`pop_x`/`pop_y` spring over `0.20s`)
    click_eid(ui, kui_inline_diff::nav_next_eid(base));
    kui_ui::advance_test_clock(0.04);
    diff_frame(diff, ui, dl);
    assert(diff.active_change == 1);
    assert(ui.needs_redraw); // gliding spring active
    kui_ui::advance_test_clock(0.30);
    diff_frame(diff, ui, dl);
    let pop_b1 = ui.bounds_of(pop_hit);
    assert(abs(pop_b1.origin.x - pop_b0.origin.x) > 1.0 || abs(pop_b1.origin.y - pop_b0.origin.y) > 1.0);
    assert(pop_b1.origin.y - card_b.origin.y >= 33.5);

    // Move mouse onto popover Reject button -> `popover_hovered == true` keeps popover open, click Reject -> rejects hunk 1!
    move_mouse_away(ui);
    diff_frame(diff, ui, dl);
    hover_eid(ui, pop_rej);
    diff_frame(diff, ui, dl);
    assert(diff.popover_hovered);
    assert(find_node_by_eid(ui, pop_hit) >= 0);

    click_eid(ui, pop_rej);
    diff_frame(diff, ui, dl);
    assert(diff.changes[1].decision == kui_inline_diff::DiffDecision.Rejected);
    assert(diff.pending_count() == 1);

    // Direct 1-click on pending hunk 0 accepts it IMMEDIATELY in ONE click (no 2-click requirement!)
    move_mouse_away(ui);
    diff_frame(diff, ui, dl);
    click_eid(ui, kui_inline_diff::chg_pill_eid(base, 0));
    diff_frame(diff, ui, dl);
    assert(diff.changes[0].decision == kui_inline_diff::DiffDecision.Accepted);
    assert(diff.pending_count() == 0);

    // Direct hover-to-hover glide across two well-separated hunks (no overlap between popover and second hunk)
    var glide_diff = kui_inline_diff::new("glide-diff").with_texts(
        "The alpha service handles incoming traffic across every production region today. Additional background workers process scheduled exports and verify every single webhook payload before delivery. Finally, the beta report prints nightly metrics.",
        "The primary service handles incoming traffic across every production region today. Additional background workers process scheduled exports and verify every single webhook payload before delivery. Finally, the summary report prints nightly metrics.",
    );
    let g_base = kui_inline_diff::diff_base_eid("glide-diff");
    let g_pop = kui_inline_diff::pop_hit_eid(g_base);
    diff_frame(glide_diff, ui, dl);
    hover_eid(ui, kui_inline_diff::chg_pill_eid(g_base, 0));
    diff_frame(glide_diff, ui, dl);
    kui_ui::advance_test_clock(0.25);
    diff_frame(glide_diff, ui, dl);
    let gp0 = ui.bounds_of(g_pop);
    assert(glide_diff.active_change == 0);

    hover_eid(ui, kui_inline_diff::chg_pill_eid(g_base, 1));
    kui_ui::advance_test_clock(0.04);
    diff_frame(glide_diff, ui, dl);
    assert(glide_diff.has_hovered_change && glide_diff.active_change == 1);
    assert(ui.needs_redraw);
    kui_ui::advance_test_clock(0.30);
    diff_frame(glide_diff, ui, dl);
    let gp1 = ui.bounds_of(g_pop);
    let g_h0 = ui.bounds_of(kui_inline_diff::chg_pill_eid(g_base, 0));
    let g_h1 = ui.bounds_of(kui_inline_diff::chg_pill_eid(g_base, 1));
    // Hunk 0 (line 1) places popover BELOW hunk (`above_y < 34`), Hunk 1 (line 4+) places popover ABOVE hunk!
    assert(gp0.origin.y > g_h0.origin.y);
    assert(gp1.origin.y < g_h1.origin.y);
    assert(abs(gp1.origin.x - gp0.origin.x) > 1.0 || abs(gp1.origin.y - gp0.origin.y) > 4.0);

    // Moving mouse away starts smooth 0.15s exit fade, then unmounts popover cleanly
    move_mouse_away(ui);
    diff_frame(glide_diff, ui, dl);
    assert(!glide_diff.has_hovered_change && !glide_diff.popover_hovered);
    kui_ui::advance_test_clock(0.25);
    diff_frame(glide_diff, ui, dl);
    assert(find_node_by_eid(ui, g_pop) < 0);

    // Verify `y >= 34` header guard on a line-1 hunk right under the caption!
    var line1 = kui_inline_diff::new("line1-diff").with_texts(
        "Old opening phrase for the report.",
        "New opening phrase for the report.",
    );
    let l1_base = kui_inline_diff::diff_base_eid("line1-diff");
    ui.reduced_motion = true;
    diff_frame(line1, ui, dl);
    hover_eid(ui, kui_inline_diff::chg_pill_eid(l1_base, 0));
    diff_frame(line1, ui, dl);
    let l1_card = ui.bounds_of(kui_inline_diff::card_frame_eid(l1_base));
    let l1_pop = ui.bounds_of(kui_inline_diff::pop_hit_eid(l1_base));
    assert(l1_pop.origin.y - l1_card.origin.y >= 34.0);

    // Verify dark-mode Accept `[Y]` keycap badge uses dark `0.16` (NOT white `0.20`) over primary button!
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::sync_theme_to_ui(ui);
    diff_frame(line1, ui, dl);
    let y_ti = find_text_cmd(dl, "Y");
    assert(y_ti >= 0);
    let y_tc = dl.texts[y_ti];
    var found_dark_kbd_bg = false;
    var qi: i64 = 0;
    while qi < dl.quads.len {
        let q = dl.quads[qi];
        let is_kbd_box = abs(q.rect.size.height - 15.0) < 1.0 && q.rect.size.width >= 14.0 && q.rect.size.width <= 22.0;
        let near_y = y_tc.x >= q.rect.origin.x - 2.0 && y_tc.x <= q.rect.origin.x + q.rect.size.width + 2.0
            && y_tc.y >= q.rect.origin.y - 4.0 && y_tc.y <= q.rect.origin.y + q.rect.size.height + 4.0;
        if is_kbd_box && near_y && q.fill.l < 0.1 && abs(q.fill.a - 0.16) < 0.03 {
            found_dark_kbd_bg = true;
            break;
        }
        qi += 1;
    }
    assert(found_dark_kbd_bg);
    kui::reset_theme();
    kui::sync_theme_to_ui(ui);
    let _ = pop_acc;
}

// 6. All keyboard shortcuts (`Tab`, `Shift+Tab`, `Left`, `Right`, `y`, `n`, `Return`, `Backspace`, `Cmd/Ctrl+Z`, `z`, `Escape`) + focus isolation
fn test_all_keyboard_shortcuts_and_focus_isolation() {
    kui_ui::set_test_clock(true, 500.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;

    var diff = kui_inline_diff::new("kbd-diff").with_texts(
        "Alpha a Beta b Gamma c Delta d.",
        "Alpha A Beta B Gamma C Delta D.",
    );
    let base = kui_inline_diff::diff_base_eid("kbd-diff");
    diff_frame(diff, ui, dl);

    // Focus isolation: when an unrelated element is focused, keys do NOT mutate `diff`
    ui.set_focus(kui_ui::eid_hash("unrelated-widget"), true);
    press_key(ui, "y");
    press_key(ui, "n");
    press_key(ui, "Right");
    press_key(ui, "Return");
    press_key(ui, "Backspace");
    diff_frame(diff, ui, dl);
    assert(diff.pending_count() == 4);
    assert(!diff.has_active_change);

    // Focus the InlineDiff region
    ui.set_focus(base, true);
    diff_frame(diff, ui, dl);

    // `Tab` -> active 0; `Tab` -> active 1; `Shift+Tab` -> active 0; `Left` -> wraps to 3; `Right` -> wraps to 0
    press_key(ui, "Tab");
    diff_frame(diff, ui, dl);
    assert(diff.keyboard_focused && diff.active_change == 0);
    assert(find_node_by_eid(ui, kui_inline_diff::pop_hit_eid(base)) >= 0);

    press_key(ui, "Tab");
    diff_frame(diff, ui, dl);
    assert(diff.active_change == 1);

    press_key(ui, "Tab", true); // Shift+Tab
    diff_frame(diff, ui, dl);
    assert(diff.active_change == 0);

    press_key(ui, "Left");
    diff_frame(diff, ui, dl);
    assert(diff.active_change == 3);

    press_key(ui, "Right");
    diff_frame(diff, ui, dl);
    assert(diff.active_change == 0);

    // `y` -> accepts active 0 and auto-advances highlight to 1!
    press_key(ui, "y");
    diff_frame(diff, ui, dl);
    assert(diff.changes[0].decision == kui_inline_diff::DiffDecision.Accepted);
    assert(diff.active_change == 1);

    // `n` -> rejects active 1 and auto-advances highlight to 2!
    press_key(ui, "n");
    diff_frame(diff, ui, dl);
    assert(diff.changes[1].decision == kui_inline_diff::DiffDecision.Rejected);
    assert(diff.active_change == 2);

    // `Return` -> accepts active 2 and auto-advances highlight to 3!
    press_key(ui, "Return");
    diff_frame(diff, ui, dl);
    assert(diff.changes[2].decision == kui_inline_diff::DiffDecision.Accepted);
    assert(diff.active_change == 3);

    // `Backspace` -> rejects active 3 -> all 4 resolved!
    press_key(ui, "Backspace");
    diff_frame(diff, ui, dl);
    assert(diff.changes[3].decision == kui_inline_diff::DiffDecision.Rejected);
    assert(diff.pending_count() == 0);

    // `Cmd+Z` -> undoes #3!
    press_key(ui, "z", false, true, false);
    diff_frame(diff, ui, dl);
    assert(diff.changes[3].decision == kui_inline_diff::DiffDecision.Pending);
    assert(diff.pending_count() == 1);

    // `Ctrl+Z` -> undoes #2!
    press_key(ui, "z", false, false, true);
    diff_frame(diff, ui, dl);
    assert(diff.changes[2].decision == kui_inline_diff::DiffDecision.Pending);
    assert(diff.pending_count() == 2);

    // Plain `z` -> undoes #1!
    press_key(ui, "z");
    diff_frame(diff, ui, dl);
    assert(diff.changes[1].decision == kui_inline_diff::DiffDecision.Pending);
    assert(diff.pending_count() == 3);

    // Highlight #1 via `Right`, then `Escape` -> dismisses highlight & closes popover!
    press_key(ui, "Right");
    diff_frame(diff, ui, dl);
    assert(diff.keyboard_focused && diff.has_active_change);
    assert(find_node_by_eid(ui, kui_inline_diff::pop_hit_eid(base)) >= 0);

    press_key(ui, "Escape");
    diff_frame(diff, ui, dl);
    assert(!diff.keyboard_focused && !diff.has_active_change);
    assert(find_node_by_eid(ui, kui_inline_diff::pop_hit_eid(base)) < 0);

    // With no active highlight, `Return` accepts first pending (#1), `Backspace` rejects next pending (#2)
    press_key(ui, "Return");
    diff_frame(diff, ui, dl);
    assert(diff.changes[1].decision == kui_inline_diff::DiffDecision.Accepted);
    press_key(ui, "Backspace");
    diff_frame(diff, ui, dl);
    assert(diff.changes[2].decision == kui_inline_diff::DiffDecision.Rejected);
}

// 7. Desktop (`1280x760`) & compact mobile (`390x760`) responsive layout, `max_w(500)`, shadow, & footer controls
fn test_desktop_and_compact_mobile_layout() {
    kui_ui::set_test_clock(true, 600.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;

    var diff = kui_inline_diff::new("resp-diff");
    let base = kui_inline_diff::diff_base_eid("resp-diff");

    // Desktop 1280x760: max_w(500), shadow rendered, `"suggestions"` & nav chevrons visible
    diff_frame(diff, ui, dl, 1280.0, 760.0);
    let card_desk = ui.bounds_of(kui_inline_diff::card_frame_eid(base));
    assert(card_desk.size.width > 400.0 && card_desk.size.width <= 500.5);
    assert(dl.shadows.len > 0);
    assert(has_text_exact(dl, "suggestions"));
    assert(find_node_by_eid(ui, kui_inline_diff::nav_prev_eid(base)) >= 0);
    assert(find_node_by_eid(ui, kui_inline_diff::nav_next_eid(base)) >= 0);

    // Click nav-next & nav-prev buttons
    click_eid(ui, kui_inline_diff::nav_next_eid(base));
    diff_frame(diff, ui, dl, 1280.0, 760.0);
    assert(diff.active_change == 0 && diff.keyboard_focused);
    click_eid(ui, kui_inline_diff::nav_prev_eid(base));
    diff_frame(diff, ui, dl, 1280.0, 760.0);
    assert(diff.active_change == 1 && diff.keyboard_focused);

    // Compact mobile 390x760 (`width < 400.0`): hides `"suggestions"` & chevrons, ZERO overflow!
    diff.reset();
    diff_frame(diff, ui, dl, 390.0, 760.0);
    diff_frame(diff, ui, dl, 390.0, 760.0); // settle measured width
    let card_mob = ui.bounds_of(kui_inline_diff::card_frame_eid(base));
    assert(card_mob.size.width <= 390.5);
    assert(card_mob.origin.x >= -0.5 && card_mob.origin.x + card_mob.size.width <= 390.5);
    assert(!has_text_exact(dl, "suggestions"));
    assert(find_node_by_eid(ui, kui_inline_diff::nav_prev_eid(base)) < 0);
    assert(find_node_by_eid(ui, kui_inline_diff::nav_next_eid(base)) < 0);
    assert(has_text_exact(dl, "Reject all"));
    assert(has_text_exact(dl, "Accept all"));

    let acc_all_b = ui.bounds_of(kui_inline_diff::btn_acc_all_eid(base));
    let rej_all_b = ui.bounds_of(kui_inline_diff::btn_rej_all_eid(base));
    assert(acc_all_b.origin.x + acc_all_b.size.width <= 390.5);
    assert(rej_all_b.origin.x + rej_all_b.size.width <= 390.5);

    // Click Accept all on mobile -> Done footer fits cleanly with Undo + Reset and zero overflow!
    click_eid(ui, kui_inline_diff::btn_acc_all_eid(base));
    diff_frame(diff, ui, dl, 390.0, 760.0);
    assert(has_text_exact(dl, "All changes reviewed"));
    let undo_b = ui.bounds_of(kui_inline_diff::done_undo_eid(base));
    let reset_b = ui.bounds_of(kui_inline_diff::done_reset_eid(base));
    assert(undo_b.origin.x + undo_b.size.width <= 390.5);
    assert(reset_b.origin.x + reset_b.size.width <= 390.5);

    // Click Done Undo -> restores both pending changes; click inline Undo icon after single change!
    click_eid(ui, kui_inline_diff::done_undo_eid(base));
    diff_frame(diff, ui, dl, 390.0, 760.0);
    assert(diff.pending_count() == 2);

    click_eid(ui, kui_inline_diff::chg_pill_eid(base, 0));
    diff_frame(diff, ui, dl, 1280.0, 760.0);
    assert(diff.pending_count() == 1);
    assert(has_text_exact(dl, "suggestion")); // singular!
    assert(find_node_by_eid(ui, kui_inline_diff::inline_undo_eid(base)) >= 0);

    click_eid(ui, kui_inline_diff::inline_undo_eid(base));
    diff_frame(diff, ui, dl, 1280.0, 760.0);
    assert(diff.pending_count() == 2);
}

// 8. Reduced motion, loading skeletons, empty state, custom/cleared label, toast, EN/ZH, & `demo(ui)` slot isolation
fn test_reduced_motion_loading_empty_i18n_and_demo_slots() {
    kui_ui::set_test_clock(true, 700.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);

    // Reduced motion via global `kui::theme_global_mut().reduced_motion = true`: instant settle, 0 RAF
    kui::theme_global_mut().reduced_motion = true;
    var rm_diff = kui_inline_diff::new("rm-diff");
    rm_diff.accept_all(true);
    diff_frame(rm_diff, ui, dl);
    assert(ui.states.get(kui_inline_diff::acc_chk_eid(kui_inline_diff::diff_base_eid("rm-diff"), 0)) == null);
    assert(!has_text_exact(dl, "twice as fast"));
    assert(has_text_exact(dl, "twice"));
    assert(!has_text_exact(dl, "a lot faster than before"));
    assert(!ui.needs_redraw);
    kui::theme_global_mut().reduced_motion = false;

    // Loading state: desktop & mobile (390px) render skeletons without overflow and request RAF when !rm
    var load_diff = kui_inline_diff::new("load-diff").with_loading(true);
    let load_base = kui_inline_diff::diff_base_eid("load-diff");
    diff_frame(load_diff, ui, dl, 390.0, 760.0);
    assert(find_node_by_eid(ui, kui_inline_diff::loading_eid(load_base)) >= 0);
    assert(ui.bounds_of(kui_inline_diff::loading_eid(load_base)).size.width <= 390.5);
    assert(ui.needs_redraw);

    // Loading with reduced motion stops RAF
    ui.reduced_motion = true;
    diff_frame(load_diff, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);

    // Empty state: EN & ZH
    var empty_diff = kui_inline_diff::new("empty-diff").with_empty(true);
    diff_frame(empty_diff, ui, dl);
    assert(has_text_exact(dl, "No prose edits to review"));

    ui.chinese = true;
    diff_frame(empty_diff, ui, dl);
    assert(has_text_exact(dl, "暂无待审阅的文本润色"));
    ui.chinese = false;

    // Bilingual via `kui::set_ui_language(kui::UiLanguage.Chinese)` + default label localization
    kui::set_ui_language(kui::UiLanguage.Chinese);
    var zh_diff = kui_inline_diff::new("zh-diff");
    let zh_base = kui_inline_diff::diff_base_eid("zh-diff");
    diff_frame(zh_diff, ui, dl);
    assert(has_text_exact(dl, "AI 改写建议 · 更精简"));
    assert(has_text_exact(dl, "处修改建议"));
    assert(has_text_exact(dl, "全部拒绝"));
    assert(has_text_exact(dl, "全部接受"));
    hover_eid(ui, kui_inline_diff::chg_pill_eid(zh_base, 0));
    diff_frame(zh_diff, ui, dl);
    assert(has_text_exact(dl, "接受"));
    assert(has_text_exact(dl, "拒绝"));
    zh_diff.accept_all(true);
    diff_frame(zh_diff, ui, dl);
    assert(has_text_exact(dl, "全部修改已审阅完成"));
    assert(has_text_exact(dl, "撤销"));
    assert(has_text_exact(dl, "重置"));
    kui::set_ui_language(kui::UiLanguage.English);

    // Cleared label (`without_label` / `with_label("")`) + timed toast (`pro_timed_toast`) + compatibility `render(ui, diff)`
    var nolbl = kui_inline_diff::new("nolbl-diff").without_label();
    nolbl.show_toast("Draft updated");
    ui.begin_frame(1280.0, 760.0);
    let el_compat = kui_inline_diff::render(ui, nolbl);
    let root_compat = kui_ui::div(ui).size_full().child(el_compat);
    kui_ui::finish_frame(ui, dl, root_compat.idx);
    assert(!has_text_exact(dl, "Suggested by AI · Make it shorter"));
    assert(has_text_exact(dl, "Draft updated"));

    // After toast duration (> 2.60s), toast auto-dismisses
    kui_ui::advance_test_clock(3.0);
    diff_frame(nolbl, ui, dl);
    assert(!has_text_exact(dl, "Draft updated"));

    // Session-isolated `demo(ui)` across `preview_slot` 0 and `preview_slot` 1
    var ui0 = kui_ui::Ui { .. };
    var ui1 = kui_ui::Ui { .. };
    kui::init(ui0);
    kui::init(ui1);
    ui0.preview_slot = 0;
    ui1.preview_slot = 1;
    ui0.reduced_motion = true;
    ui1.reduced_motion = true;

    demo_frame(ui0, dl);
    demo_frame(ui1, dl);
    // Accept all in slot 0 -> slot 1 remains completely untouched with 2 pending suggestions!
    let base0 = kui_inline_diff::diff_base_eid("inline-diff");
    click_eid(ui0, kui_inline_diff::btn_acc_all_eid(base0));
    demo_frame(ui0, dl);
    assert(has_text_exact(dl, "All changes reviewed"));

    demo_frame(ui1, dl);
    assert(has_text_exact(dl, "suggestions"));
    assert(!has_text_exact(dl, "All changes reviewed"));
}

fn main() {
    test_diff_words_groups_adjacent_deletions_and_insertions_cleanly();
    test_arbitrary_five_changes_and_current_text();
    test_multilevel_undo_stack_and_events();
    test_strikethrough_and_smooth_settle_to_plain_prose();
    test_hover_gliding_popover_and_one_click_accept();
    test_all_keyboard_shortcuts_and_focus_isolation();
    test_desktop_and_compact_mobile_layout();
    test_reduced_motion_loading_empty_i18n_and_demo_slots();
    print("inline_diff_test: PASS\n");
}
