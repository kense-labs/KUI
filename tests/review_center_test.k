// Comprehensive parity tests for KUI `review-center` (ReviewCenter):
//   1. Direct port of Rust `default_items_sort_high_risk_and_oldest_first`
//   2. Direct port of Rust `collect_flags_extracts_diff_field_and_step_uncertainties` + editable_seed / body_plain_text
//   3. Default desktop (1280x760) visual/layout/copy/styling parity (`High risk`, `1/2 flagged`,
//      2nd source `queue/worker.ts`, amber-only `28m`, SLA 0.75 threshold, monospace diff/tools/expr,
//      `w(296)` + `h(564)` + scroll, `pro_card_shadow`, `shadow_sm` Agent's Note, `shadow_xs` selected row, `Role.Region`)
//   4. Real `kui::Editor` inline editing per item (`merge-511`, `redline-72`, `refund-4821`), typing,
//      multiline Return, real `primitives/clipboard.k` copy/paste, blocked single-key shortcuts while typing,
//      `Escape` cancel, and `Cmd+Return` save & approve
//   5. Multi-level undo stack (3+ consecutive decisions, Undo chip summary/reason/icon, LIFO undo all,
//      clearing edited overrides on undo)
//   6. Full keyboard shortcuts (`A`, `E`, `R`, `1..4`, `S`, `J`/`K`/`Up`/`Down`, `F`, `Z`/`Cmd+Z`, `Escape`)
//      plus mid-queue selection retention & clearing `skipped` on approve/reject
//   7. Interactive flagged span & plan step hover/click (mouse-enter preview + click toggle off without fighting hover)
//      + `active_flag` syncing across filter/nav/skip/decide/undo
//   8. Animations & reduced motion (`StampGhost` 360ms, `pro_fold`, `pro_phase` Undo, overlay `pro_timed_toast`,
//      `ui.reduced_motion` + `kui::disabled_motion()`)
//   9. Builders (`with_title`, `with_items`, `with_order` Risk/Oldest/Given, `with_sla_mins`, `with_low_confidence`,
//      `with_default_filter`, `with_reasons`, `with_loading`, `with_empty`), All Caught Up, Dark mode & EN/ZH
//  10. Responsive mobile (390x760: `stacked < 640`, `compact < 440`) + session-isolated `demo(ui)` & `render_review_center`

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.review_center;

fn rc_frame(
    rc: kui_review_center::ReviewCenter&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = rc.render(ui);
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
    let el = kui_review_center::demo(ui);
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

fn press_key(ui: kui_ui::Ui&, key_name: const u8[:], meta: bool = false, ctrl: bool = false, alt: bool = false) {
    ui.push_event_key(
        kui_ui::UiEvent {
            kind: kui_ui::UiEventKind.KeyDown,
            meta: meta,
            ctrl: ctrl,
            alt: alt,
            ..
        },
        key_name,
    );
}

fn type_ascii(ui: kui_ui::Ui&, text: const u8[:]) {
    var idx: i64 = 0;
    while idx < text.len {
        ui.push_event_key(
            kui_ui::UiEvent {
                kind: kui_ui::UiEventKind.TextInput,
                codepoint: text[idx],
                ..
            },
            "",
        );
        idx += 1;
    }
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

fn contains_str(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    if needle.len > hay.len { return false; }
    var pos: i64 = 0;
    while pos + needle.len <= hay.len {
        if hay[pos..(pos + needle.len)] == needle { return true; }
        pos += 1;
    }
    false
}

// 1. Direct port of Rust unit test `default_items_sort_high_risk_and_oldest_first`
fn test_default_items_sort_high_risk_and_oldest_first() {
    let items = kui_review_center::default_review_items();
    assert(items.len == 8);

    var high_ids: u8[..128] = [];
    var unsure_count: i64 = 0;
    var idx: i64 = 0;
    while idx < items.len {
        if items[idx].risk == kui_review_center::ReviewRisk.High {
            if high_ids.len > 0 { high_ids.push(','); }
            high_ids.append(items[idx].id);
        }
        let flags = kui_review_center::collect_flags(items[idx]);
        if items[idx].confidence < 0.70 || flags.len > 0 {
            unsure_count += 1;
        }
        idx += 1;
    }
    assert(high_ids == "merge-511,redline-72");
    assert(unsure_count == 5);
    assert(kui_review_center::filter_key(kui_review_center::ReviewFilter.All) == "all");
    assert(kui_review_center::filter_key(kui_review_center::ReviewFilter.HighRisk) == "high");
    assert(kui_review_center::filter_key(kui_review_center::ReviewFilter.Unsure) == "unsure");
    assert(kui_review_center::default_order() == kui_review_center::ReviewOrder.Risk);
}

// 2. Direct port of Rust unit test `collect_flags_extracts_diff_field_and_step_uncertainties`
fn test_collect_flags_extracts_diff_field_and_step_uncertainties() {
    let items = kui_review_center::default_review_items();

    // Item 0 (`merge-511`): 2 diff flags
    let merge_flags = kui_review_center::collect_flags(items[0]);
    assert(merge_flags.len == 2);
    assert(merge_flags[0].text == "maxAttempts = 10");
    assert(merge_flags[0].has_source && merge_flags[0].source == "queue/worker.ts");
    assert(merge_flags[1].text == "2_000 * 2 ** attempt");
    assert(merge_flags[1].has_source && merge_flags[1].source == "config/limits.ts");

    // Item 1 (`redline-72`): 1 field flag + 1 body flag = 2 flags
    let legal_flags = kui_review_center::collect_flags(items[1]);
    assert(legal_flags.len == 2);
    assert(legal_flags[0].text == "24 months of fees paid");
    assert(legal_flags[1].text == "twenty-four (24) months of fees");

    // Item 2 (`split-customers`): 1 diff flag
    let mig_flags = kui_review_center::collect_flags(items[2]);
    assert(mig_flags.len == 1);
    assert(mig_flags[0].text == "nullif(split_part(name, ' ', 2), '')");

    // Item 3 (`rotate-stripe`): 1 plan step flag
    let plan_flags = kui_review_center::collect_flags(items[3]);
    assert(plan_flags.len == 1);
    assert(contains_str(plan_flags[0].note, "15m"));
    assert(plan_flags[0].has_source && plan_flags[0].source == "stripe.keys.expire");

    // Item 4 (`refund-4821`): 1 field flag + 1 body flag = 2 flags
    let refund_flags = kui_review_center::collect_flags(items[4]);
    assert(refund_flags.len == 2);
    assert(refund_flags[0].text == "$184.00");
    assert(refund_flags[1].text == "$184.00 refund including express shipping");

    // Items 5, 6, 7: 0 flags
    assert(kui_review_center::collect_flags(items[5]).len == 0);
    assert(kui_review_center::collect_flags(items[6]).len == 0);
    assert(kui_review_center::collect_flags(items[7]).len == 0);

    // Verify `body_plain_text` and `editable_seed` across all item kinds
    let seed0 = kui_review_center::editable_seed(items[0]);
    assert(contains_str(seed0, "export async function deliverWebhook"));
    assert(contains_str(seed0, "maxAttempts = 10"));
    assert(!contains_str(seed0, "maxAttempts = 3")); // Del lines excluded!

    let seed1 = kui_review_center::editable_seed(items[1]);
    assert(seed1 == kui_review_center::body_plain_text(items[1]));
    assert(contains_str(seed1, "twenty-four (24) months of fees"));

    let seed3 = kui_review_center::editable_seed(items[3]);
    assert(seed3 == "Quarterly credential rotation scheduled by security policy.");

    let seed4 = kui_review_center::editable_seed(items[4]);
    assert(contains_str(seed4, "Hi Maya"));
    assert(contains_str(seed4, "$184.00 refund including express shipping"));

    let seed5 = kui_review_center::editable_seed(items[5]);
    assert(seed5 == "Queue: Support Inbox\nMatched threads: 14 tickets");
}

// 3. Default desktop (1280x760) visual/layout/copy/styling parity
fn test_desktop_visual_layout_copy_and_sla_parity() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);

    var rc = kui_review_center::new("review-center");
    assert(rc.id() == "review-center");
    assert(rc.filter() == kui_review_center::ReviewFilter.All);
    assert(rc.reviewed_count() == 24);
    assert(rc.waiting_count() == 8);
    assert(rc.selected_id() == "merge-511");
    assert(rc.active_flag_index() == 0);

    // Two frames so bounds & pro_pill_indicator settle
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    rc_frame(rc, ui, dl, 1280.0, 760.0);

    let base = kui_review_center::center_base_eid("review-center");
    let root_idx = find_node_by_eid(ui, base);
    assert(root_idx >= 0);
    assert(ui.nodes[root_idx].style.role == kgpui::Role.Region);
    assert(ui.node_str(ui.nodes[root_idx].aria_offset, ui.nodes[root_idx].aria_len) == "Review center");
    assert(ui.nodes[root_idx].style.has_shadow);

    // Desktop left queue w(296) & h(564) beside right stage, both with overflow_y_scroll
    let lq_b = ui.bounds_of(kui_review_center::left_queue_eid(base));
    let rm_b = ui.bounds_of(kui_review_center::right_main_eid(base));
    assert(abs(lq_b.size.width - 296.0) < 1.5);
    assert(abs(lq_b.size.height - 564.0) < 1.5);
    assert(rm_b.origin.x >= lq_b.origin.x + 295.0);
    assert(abs(rm_b.size.height - 564.0) < 1.5);
    let qscroll_idx = find_node_by_eid(ui, kui_review_center::queue_scroll_eid(base));
    let sscroll_idx = find_node_by_eid(ui, kui_review_center::stage_scroll_eid(base));
    assert(qscroll_idx >= 0 && ui.nodes[qscroll_idx].style.overflow_y == kui_ui::Overflow.Scroll);
    assert(sscroll_idx >= 0 && ui.nodes[sscroll_idx].style.overflow_y == kui_ui::Overflow.Scroll);

    // Selected queue row has shadow_xs, Agent's Note has shadow_sm
    let sel_row_idx = find_node_by_eid(ui, kui_review_center::qrow_eid(base, "merge-511"));
    assert(sel_row_idx >= 0 && ui.nodes[sel_row_idx].style.has_shadow);
    let note_idx = find_node_by_eid(ui, kui_review_center::note_fold_eid(base, "merge-511"));
    assert(note_idx >= 0 && ui.nodes[note_idx].style.has_shadow);

    // Exact copy parity: "High risk" (NOT "High"), "1/2 flagged", 2nd source "queue/worker.ts", separate "oldest" + "28m"
    assert(has_text_exact(dl, "Review center"));
    assert(has_text_exact(dl, "24"));
    assert(has_text_exact(dl, "of 32 reviewed"));
    assert(has_text_exact(dl, "oldest"));
    assert(has_text_exact(dl, "28m"));
    assert(has_text_exact(dl, "All"));
    assert(has_text_exact(dl, "High risk"));
    assert(has_text_exact(dl, "Unsure"));
    assert(has_text_exact(dl, "PR #511"));
    assert(has_text_exact(dl, "queue/worker.ts"));
    assert(has_text_exact(dl, "src/queue/"));
    assert(has_text_exact(dl, "worker.ts"));
    assert(has_text_exact(dl, "+14"));
    assert(has_text_exact(dl, "-3"));
    assert(has_text_exact(dl, "1/2 flagged"));
    assert(has_text_exact(dl, "AGENT'S NOTE"));
    assert(has_text_exact(dl, "1/8"));

    // Color check: ONLY "28m" is amber, while "oldest" is muted (NOT amber!)
    let p = kui::pro_palette();
    let oldest_cmd = find_text_cmd_exact(dl, "oldest");
    let wait28_cmd = find_text_cmd_exact(dl, "28m");
    assert(oldest_cmd >= 0 && wait28_cmd >= 0);
    assert(abs(dl.texts[oldest_cmd].color.h - p.muted.h) < 0.02 && abs(dl.texts[oldest_cmd].color.a - p.muted.a) < 0.05);
    assert(abs(dl.texts[wait28_cmd].color.h - p.amber_ink.h) < 0.02);

    // Monospace font on diff code lines and flagged expressions
    let expr_cmd = find_text_cmd_exact(dl, "maxAttempts = 10");
    assert(expr_cmd >= 0 && dl.texts[expr_cmd].family == kui_ui::FontFamily.Mono);

    // SLA amber threshold check: 22m (< 0.75 * 30 = 22.5) stays p.text; 23m (>= 0.75 * 30) turns p.amber_ink; 30m turns p.red_ink
    var sla_items: kui_review_center::ReviewItem[..3] = [];
    sla_items.resize(1, kui_review_center::ReviewItem {});
    sla_items[0] = kui_review_center::item_new("sla-22", "Wait 22m").with_waiting_mins(22);
    var rc22 = kui_review_center::new("rc-sla-22").with_items(sla_items).with_sla_mins(30);
    rc_frame(rc22, ui, dl, 1280.0, 760.0);
    let c22 = find_text_cmd_exact(dl, "22m");
    assert(c22 >= 0 && abs(dl.texts[c22].color.s - p.text.s) < 0.05);

    sla_items[0] = kui_review_center::item_new("sla-23", "Wait 23m").with_waiting_mins(23);
    var rc23 = kui_review_center::new("rc-sla-23").with_items(sla_items).with_sla_mins(30);
    rc_frame(rc23, ui, dl, 1280.0, 760.0);
    let c23 = find_text_cmd_exact(dl, "23m");
    assert(c23 >= 0 && abs(dl.texts[c23].color.h - p.amber_ink.h) < 0.02);

    sla_items[0] = kui_review_center::item_new("sla-30", "Wait 30m").with_waiting_mins(30);
    var rc30 = kui_review_center::new("rc-sla-30").with_items(sla_items).with_sla_mins(30);
    rc_frame(rc30, ui, dl, 1280.0, 760.0);
    let c30 = find_text_cmd_exact(dl, "30m");
    assert(c30 >= 0 && abs(dl.texts[c30].color.h - p.red_ink.h) < 0.02);

    // Body prose flags highlighted in amber on items 1 (`redline-72`) & 4 (`refund-4821`), mono tool pills on item 3 (`rotate-stripe`)
    rc.select_item("redline-72");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    let body_flag_cmd = find_text_cmd_exact(dl, "twenty-four (24) months of fees");
    assert(body_flag_cmd >= 0 && abs(dl.texts[body_flag_cmd].color.h - p.amber_ink.h) < 0.02);
    assert(has_text_exact(dl, "1/2 flagged"));

    rc.select_item("rotate-stripe");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    let tool_cmd = find_text_cmd_exact(dl, "stripe.keys.expire");
    assert(tool_cmd >= 0 && dl.texts[tool_cmd].family == kui_ui::FontFamily.Mono);

    rc.select_item("refund-4821");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    let ref_flag_cmd = find_text_cmd_exact(dl, "$184.00 refund including express shipping");
    assert(ref_flag_cmd >= 0 && abs(dl.texts[ref_flag_cmd].color.h - p.amber_ink.h) < 0.02);
    assert(has_text_exact(dl, "1/2 flagged"));
}

// 4. Real `kui::Editor` inline editing per item + `primitives/clipboard.k` + `Cmd+Return` + `Escape`
fn test_real_inline_editor_per_item_and_clipboard() {
    kui_ui::set_test_clock(true, 200.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);

    var rc = kui_review_center::new("rc-edit");
    let base = kui_review_center::center_base_eid("rc-edit");

    // Select non-code legal item (`redline-72`) and open inline editor via `E`
    rc.select_item("redline-72");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    ui.set_focus(base, true);
    press_key(ui, "e");
    rc_frame(rc, ui, dl, 1280.0, 760.0);

    assert(rc.is_editing());
    assert(ui.is_focused(kui_review_center::inline_editor_eid(base)));
    assert(contains_str(rc.editor.value, "twenty-four (24) months of fees"));
    assert(!contains_str(rc.editor.value, "maxAttempts")); // NOT static hardcoded JS!

    // Pressing `Escape` cancels editing and returns focus to root
    press_key(ui, "Escape");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(!rc.is_editing());
    assert(ui.is_focused(base));
    assert(rc.selected_id() == "redline-72");

    // Now select `refund-4821` (Support refund item), click Edit button, edit via real Editor + clipboard!
    rc.select_item("refund-4821");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    click_eid(ui, kui_review_center::act_edit_eid(base));
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.is_editing());
    assert(contains_str(rc.editor.value, "Hi Maya"));

    // Select all (`Cmd+A`), copy (`Cmd+C`) via `primitives/clipboard.k`, replace with custom revised reply
    press_key(ui, "a", true);
    press_key(ui, "c", true);
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(contains_str(kui::clipboard_read(ui), "Hi Maya"));

    // Typing letters including 'a', 's', 'r', 'z' MUST type into editor and NOT trigger single-key shortcuts!
    type_ascii(ui, "Hi Maya, refunding $164.00 subtotal.");
    press_key(ui, "Return");
    type_ascii(ui, "As approved.");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.is_editing());
    assert(rc.waiting_count() == 8); // Not approved/rejected/skipped by typing 'a'/'s'/'r'!
    assert(rc.editor.value == "Hi Maya, refunding $164.00 subtotal.\nAs approved.");

    // Test real clipboard paste (`Cmd+V`) after seeding clipboard
    let _ = kui::clipboard_write(ui, " Thanks!");
    press_key(ui, "v", true);
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.editor.value == "Hi Maya, refunding $164.00 subtotal.\nAs approved. Thanks!");

    // Save & approve via `Cmd+Return`
    rc.clear_events();
    press_key(ui, "Return", true);
    rc_frame(rc, ui, dl, 1280.0, 760.0);

    assert(!rc.is_editing());
    assert(ui.is_focused(base));
    assert(rc.is_decided("refund-4821"));
    assert(rc.reviewed_count() == 25);
    assert(rc.waiting_count() == 7);
    let ov, has_ov = rc.edited_text_for("refund-4821");
    assert(has_ov && ov == "Hi Maya, refunding $164.00 subtotal.\nAs approved. Thanks!");

    // Verify Decided event carried the real edited_text
    var saw_decided = false;
    let evs = rc.events();
    var ei: i64 = 0;
    while ei < evs.len {
        match evs[ei] {
            Decided d => {
                if d.id == "refund-4821" {
                    assert(d.result.decision == kui_review_center::ReviewDecisionKind.Approved);
                    assert(d.result.has_edited_text && d.result.edited_text == "Hi Maya, refunding $164.00 subtotal.\nAs approved. Thanks!");
                    saw_decided = true;
                }
            },
            _ => {},
        }
        ei += 1;
    }
    assert(saw_decided);
}

// 5. Multi-level undo stack (> 2 consecutive decisions + undo all + edited state restored/cleared)
fn test_multi_level_undo_stack_and_undo_chip() {
    kui_ui::set_test_clock(true, 300.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);

    var rc = kui_review_center::new("rc-undo");
    let base = kui_review_center::center_base_eid("rc-undo");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    ui.set_focus(base, true);

    // Decision 1: Edit & Save item 0 (`merge-511`)
    press_key(ui, "e");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    press_key(ui, "a", true);
    type_ascii(ui, "const maxAttempts = 5;");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    click_eid(ui, kui_review_center::save_approve_btn_eid(base));
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.decided_count() == 1 && rc.reviewed_count() == 25);
    let ov0, has_ov0 = rc.edited_text_for("merge-511");
    assert(has_ov0 && ov0 == "const maxAttempts = 5;");

    // Decision 2: Reject item 1 (`redline-72`) with reason "Not allowed" (key `R` then `3`)
    ui.set_focus(base, true);
    press_key(ui, "r");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.is_reject_picker_open());
    assert(has_text_exact(dl, "Reason:"));
    press_key(ui, "3");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(!rc.is_reject_picker_open());
    assert(rc.decided_count() == 2 && rc.reviewed_count() == 26);

    // Undo chip displays last-decided title + reason ("Redline §7.2 Limitation of liability (Not allowed)")
    kui_ui::advance_test_clock(0.40);
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(has_text_substr(dl, "Redline §7.2 Limitation of liability (Not allowed)"));
    assert(has_text_exact(dl, "Undo"));

    // Decision 3: Approve item 2 (`split-customers`) via `A`
    press_key(ui, "a");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.decided_count() == 3 && rc.reviewed_count() == 27);
    assert(rc.waiting_count() == 5);

    // Undo #1 via `Z` -> restores `split-customers`
    rc.clear_events();
    press_key(ui, "z");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.decided_count() == 2 && rc.reviewed_count() == 26);
    assert(rc.selected_id() == "split-customers");
    assert(!rc.is_decided("split-customers"));

    // Undo #2 via `Cmd+Z` -> restores `redline-72`
    press_key(ui, "z", true);
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.decided_count() == 1 && rc.reviewed_count() == 25);
    assert(rc.selected_id() == "redline-72");
    assert(!rc.is_decided("redline-72"));

    // Undo #3 via clicking Undo button -> restores `merge-511` AND clears its edited override!
    kui_ui::advance_test_clock(0.30);
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    click_eid(ui, kui_review_center::undo_last_btn_eid(base));
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.decided_count() == 0 && rc.reviewed_count() == 24);
    assert(rc.selected_id() == "merge-511");
    assert(!rc.is_decided("merge-511"));
    let _, still_edited = rc.edited_text_for("merge-511");
    assert(!still_edited);

    // Verify Undone events emitted for all 3
    var undone_cnt: i64 = 0;
    let evs = rc.events();
    var ei: i64 = 0;
    while ei < evs.len {
        match evs[ei] {
            Undone u => {
                assert(u.id.len > 0);
                undone_cnt += 1;
            },
            _ => {},
        }
        ei += 1;
    }
    assert(undone_cnt == 3);
}

// 6. Keyboard shortcuts (`J`/`K`/`Up`/`Down`/`F`/`S`/`R`/`1..4`/`A`/`Esc`), mid-queue retention, skip clearing
fn test_keyboard_shortcuts_mid_queue_retention_and_skip_clearing() {
    kui_ui::set_test_clock(true, 400.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);

    var rc = kui_review_center::new("rc-keys");
    let base = kui_review_center::center_base_eid("rc-keys");
    rc_frame(rc, ui, dl, 1280.0, 760.0);

    // Unfocused keys must NOT fire!
    press_key(ui, "a");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.waiting_count() == 8);

    // Focus root region
    ui.set_focus(base, true);

    // `F` cycles flags on `merge-511` (2 flags): 0 -> 1 -> -1 (closed) -> 0
    assert(rc.active_flag_index() == 0);
    press_key(ui, "f");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.active_flag_index() == 1);
    assert(has_text_exact(dl, "2/2 flagged"));
    assert(has_text_exact(dl, "config/limits.ts"));

    press_key(ui, "f");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.active_flag_index() == -1);
    assert(has_text_exact(dl, "2 flagged"));

    press_key(ui, "f");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.active_flag_index() == 0);

    // `Escape` closes Agent's Note when reject picker is closed
    press_key(ui, "Escape");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.active_flag_index() == -1);

    // `J` / `Down` / `K` / `Up` navigate queue AND sync active flag
    press_key(ui, "j");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.selected_id() == "redline-72");
    assert(rc.active_flag_index() == 0); // Synced!

    press_key(ui, "Down");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.selected_id() == "split-customers");

    press_key(ui, "Down");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.selected_id() == "rotate-stripe"); // Position 3 (mid-queue!)

    // `S` skips `rotate-stripe`, marks it skipped, triggers overlay toast, advances to `refund-4821`
    press_key(ui, "s");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.is_skipped("rotate-stripe"));
    assert(rc.selected_id() == "refund-4821");
    assert(has_text_exact(dl, "Skipped"));
    kui_ui::advance_test_clock(0.15);
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(has_text_exact(dl, "Skipped for later review"));

    // Navigate back (`K` / `Up`) to `rotate-stripe` and approve it mid-queue (`A`):
    // 1. Must clear `skipped` flag on `rotate-stripe`
    // 2. Must stay at `cur_pos` (`refund-4821`), NOT jump back to `vis[0]` (`merge-511`)!
    press_key(ui, "k");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.selected_id() == "rotate-stripe");

    press_key(ui, "a");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.is_decided("rotate-stripe"));
    assert(!rc.is_skipped("rotate-stripe")); // Cleared on approve!
    assert(rc.selected_id() == "refund-4821"); // Retained mid-queue position!

    // Jump to last visible item (`post-release`, 0 flags -> active_flag_index == -1), reject it:
    // Selection should step back to previous item (`bump-stripe`), NOT jump to `vis[0]`!
    rc.select_item("post-release");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.active_flag_index() == -1);
    press_key(ui, "r");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    press_key(ui, "Escape"); // Escape closes reject picker first
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(!rc.is_reject_picker_open());

    press_key(ui, "r");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    press_key(ui, "2"); // "Tone"
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.is_decided("post-release"));
    assert(rc.selected_id() == "bump-stripe");
}

// 7. Interactive hover & click on flagged spans and plan steps + filter sync
fn test_flagged_spans_and_plan_step_hover_click_and_filter_sync() {
    kui_ui::set_test_clock(true, 500.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);

    var rc = kui_review_center::new("rc-hover");
    let base = kui_review_center::center_base_eid("rc-hover");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.active_flag_index() == 0);

    // Hover 2nd flagged span (`2_000 * 2 ** attempt`) -> activates flag 1
    hover_eid(ui, kui_review_center::flag_span_eid(base, 1));
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.active_flag_index() == 1);
    assert(has_text_exact(dl, "2/2 flagged"));

    // Click 2nd flagged span while still hovered -> toggles Agent's Note OFF and STAYS off!
    click_eid(ui, kui_review_center::flag_span_eid(base, 1));
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.active_flag_index() == -1);
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.active_flag_index() == -1); // Did NOT fight click toggle!

    // Click again -> toggles flag 1 back ON
    click_eid(ui, kui_review_center::flag_span_eid(base, 1));
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.active_flag_index() == 1);

    // Select `rotate-stripe` and test plan step #3 (index 2) hover & click toggle
    rc.select_item("rotate-stripe");
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.active_flag_index() == 0);
    click_eid(ui, kui_review_center::plan_step_eid(base, 2));
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.active_flag_index() == -1);
    click_eid(ui, kui_review_center::plan_step_eid(base, 2));
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.active_flag_index() == 0);

    // Filter tab click (`High risk`): `rotate-stripe` is Medium -> auto-selects `merge-511` & syncs flag to 0
    click_eid(ui, kui_review_center::flt_tab_eid(base, kui_review_center::ReviewFilter.HighRisk));
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(rc.filter() == kui_review_center::ReviewFilter.HighRisk);
    assert(rc.selected_id() == "merge-511");
    assert(rc.active_flag_index() == 0);
}

// 8. Animations (`StampGhost` 360ms, `pro_fold`, `pro_phase` Undo, `pro_timed_toast`) & reduced motion
fn test_animations_stamp_ghost_fold_toast_and_reduced_motion() {
    kui_ui::set_test_clock(true, 600.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);

    var rc = kui_review_center::new("rc-anim");
    let base = kui_review_center::center_base_eid("rc-anim");
    rc_frame(rc, ui, dl, 1280.0, 760.0);

    // Reject item 0 with reason "Wrong info" -> StampGhost visible at +0.10s, gone at +0.40s
    rc.reject_current("Wrong info");
    kui_ui::advance_test_clock(0.10);
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_review_center::stamp_ghost_eid(base)) >= 0);
    assert(has_text_exact(dl, "REJECTED"));
    assert(has_text_exact(dl, "· Wrong info"));
    assert(ui.needs_redraw);

    kui_ui::advance_test_clock(0.30); // total 0.40s >= 0.36s
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_review_center::stamp_ghost_eid(base)) < 0);

    // Approve item 1 -> StampGhost shows "APPROVED"
    rc.approve_current();
    kui_ui::advance_test_clock(0.08);
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_review_center::stamp_ghost_eid(base)) >= 0);
    assert(has_text_exact(dl, "APPROVED"));

    // Skip toast auto-dismisses after 2.60s AND works cleanly under reduced motion!
    ui.reduced_motion = true;
    rc.skip_current();
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(has_text_exact(dl, "Skipped for later review"));
    // Under reduced motion, StampGhost is immediately suppressed
    rc.approve_current();
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_review_center::stamp_ghost_eid(base)) < 0);

    // Advance 2.7s -> toast expires even under ui.reduced_motion == true
    kui_ui::advance_test_clock(2.70);
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    assert(!has_text_exact(dl, "Skipped for later review"));

    // Verify `pro_fold` collapses Agent's Note immediately when closed under reduced motion
    rc.select_item("merge-511");
    rc.undo_last();
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    rc.cycle_flag(); // 0 -> 1 or closed
    rc.cycle_flag(); // ensure closed
    rc_frame(rc, ui, dl, 1280.0, 760.0);
    if rc.active_flag_index() >= 0 {
        rc.cycle_flag();
        rc_frame(rc, ui, dl, 1280.0, 760.0);
    }
    assert(rc.active_flag_index() == -1);
    assert(!has_text_exact(dl, "AGENT'S NOTE"));
}

// 9. Builders (`with_order`, `with_loading`, `with_empty`, `with_title`, `with_reasons`), All Caught Up, Dark & ZH
fn test_builders_order_loading_empty_caught_up_dark_and_zh() {
    kui_ui::set_test_clock(true, 700.0);
    defer kui_ui::set_test_clock(false);
    defer kui::set_ui_language(kui::UiLanguage.English);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);

    // Order test: Risk vs Oldest vs Given
    var custom: kui_review_center::ReviewItem[..3] = [];
    custom.resize(3, kui_review_center::ReviewItem {});
    custom[0] = kui_review_center::item_new("low-old", "Low old").with_risk(kui_review_center::ReviewRisk.Low).with_waiting_mins(40);
    custom[1] = kui_review_center::item_new("high-new", "High new").with_risk(kui_review_center::ReviewRisk.High).with_waiting_mins(5);
    custom[2] = kui_review_center::item_new("med-mid", "Med mid").with_risk(kui_review_center::ReviewRisk.Medium).with_waiting_mins(20);

    let rc_risk = kui_review_center::new("o-risk").with_items(custom).with_order(kui_review_center::ReviewOrder.Risk);
    let vr = rc_risk.visible_indices();
    assert(vr.len == 3 && vr[0] == 1 && vr[1] == 2 && vr[2] == 0);

    let rc_old = kui_review_center::new("o-old").with_items(custom).with_order(kui_review_center::ReviewOrder.Oldest);
    let vo = rc_old.visible_indices();
    assert(vo.len == 3 && vo[0] == 0 && vo[1] == 2 && vo[2] == 1);

    let rc_giv = kui_review_center::new("o-giv").with_items(custom).with_order(kui_review_center::ReviewOrder.Given);
    let vg = rc_giv.visible_indices();
    assert(vg.len == 3 && vg[0] == 0 && vg[1] == 1 && vg[2] == 2);

    // Loading state
    var rc_load = kui_review_center::new("rc-load").with_loading(true);
    rc_frame(rc_load, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_review_center::loading_eid(kui_review_center::center_base_eid("rc-load"))) >= 0);

    // Empty state
    var rc_emp = kui_review_center::new("rc-emp").with_empty(true);
    rc_frame(rc_emp, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_review_center::empty_eid(kui_review_center::center_base_eid("rc-emp"))) >= 0);
    assert(has_text_exact(dl, "No items awaiting review"));

    // Custom title, custom reasons, default filter HighRisk -> approve both -> "All caught up"
    let reasons: (const u8[:])[2] = ["Policy", "Duplicate"];
    var rc_hi = kui_review_center::new("rc-hi")
        .with_title("Security approvals")
        .with_default_filter(kui_review_center::ReviewFilter.HighRisk)
        .with_reasons(reasons);
    rc_frame(rc_hi, ui, dl, 1280.0, 760.0);
    assert(has_text_exact(dl, "Security approvals"));
    assert(rc_hi.visible_indices().len == 2);
    rc_hi.approve_current();
    rc_hi.approve_current();
    kui_ui::advance_test_clock(0.40);
    rc_frame(rc_hi, ui, dl, 1280.0, 760.0);
    assert(has_text_exact(dl, "All caught up"));
    assert(has_text_exact(dl, "Queue clear"));

    // Dark mode + Chinese localization
    kui::set_mode(kui::theme_global_mut(), kui::ThemeMode.Dark);
    kui::sync_theme_to_ui(ui);
    kui::set_ui_language(kui::UiLanguage.Chinese);
    var rc_zh = kui_review_center::new("rc-zh");
    rc_frame(rc_zh, ui, dl, 1280.0, 760.0);
    assert(has_text_exact(dl, "审查工作台"));
    assert(has_text_exact(dl, "全部"));
    assert(has_text_exact(dl, "高风险"));
    assert(has_text_exact(dl, "存疑"));
    assert(has_text_exact(dl, "智能体存疑说明"));
    assert(has_text_exact(dl, "批准"));
    assert(has_text_exact(dl, "编辑"));
    assert(has_text_exact(dl, "驳回"));
    assert(has_text_exact(dl, "跳过"));
}

// 10. Responsive mobile (390x760: stacked < 640, compact < 440) + session-isolated demo(ui)
fn test_responsive_mobile_and_demo_session_isolation() {
    kui_ui::set_test_clock(true, 800.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);

    var rc = kui_review_center::new("rc-mob");
    let base = kui_review_center::center_base_eid("rc-mob");
    rc_frame(rc, ui, dl, 390.0, 760.0);
    rc_frame(rc, ui, dl, 390.0, 760.0);

    // Stacked (< 640): left queue sits ABOVE right stage (full width, max_h 184 on scroll list)
    let lq_b = ui.bounds_of(kui_review_center::left_queue_eid(base));
    let rm_b = ui.bounds_of(kui_review_center::right_main_eid(base));
    assert(lq_b.size.width > 350.0);
    assert(rm_b.origin.y >= lq_b.origin.y + lq_b.size.height - 2.0);
    let qscroll_idx = find_node_by_eid(ui, kui_review_center::queue_scroll_eid(base));
    assert(qscroll_idx >= 0 && abs(ui.nodes[qscroll_idx].style.max_height - 184.0) < 1.0);

    // Compact (< 440): verify action button geometry on 390x760 and compact action bar (no keycaps/pager) on 390x1100
    let app_b = ui.bounds_of(kui_review_center::act_approve_eid(base));
    assert(app_b.size.width > 60.0 && abs(app_b.size.height - 30.0) < 1.5);
    assert(app_b.origin.y > rm_b.origin.y);

    rc_frame(rc, ui, dl, 390.0, 1100.0);
    assert(!has_text_exact(dl, "1/8"));
    assert(!has_text_exact(dl, "A"));
    assert(!has_text_exact(dl, "E"));
    assert(!has_text_exact(dl, "R"));
    assert(!has_text_exact(dl, "S"));
    assert(has_text_exact(dl, "Approve"));
    assert(has_text_exact(dl, "Edit"));
    assert(has_text_exact(dl, "Reject"));
    assert(has_text_exact(dl, "Skip"));

    // Session-isolated demo(ui) across two preview slots + backwards-compatible render_review_center
    var ui0 = kui_ui::Ui { .. };
    var ui1 = kui_ui::Ui { .. };
    ui0.preview_slot = 0;
    ui1.preview_slot = 1;
    kui::init(ui0);
    kui::init(ui1);

    demo_frame(ui0, dl, 1280.0, 760.0);
    assert(has_text_exact(dl, "24"));
    let d0_base = kui_review_center::center_base_eid("review-center");
    click_eid(ui0, kui_review_center::act_approve_eid(d0_base));
    demo_frame(ui0, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(0.40);
    demo_frame(ui0, dl, 1280.0, 760.0);
    assert(has_text_exact(dl, "25"));

    // Slot 1 starts clean at 24 reviewed, unaffected by slot 0!
    demo_frame(ui1, dl, 1280.0, 760.0);
    assert(has_text_exact(dl, "24"));

    // Legacy compat wrapper `render_review_center`
    var ui2 = kui_ui::Ui { .. };
    ui2.preview_slot = 2;
    kui::init(ui2);
    ui2.begin_frame(1280.0, 760.0);
    let compat_el = kui_review_center::render_review_center(ui2, "compat-rc");
    let compat_root = kui_ui::div(ui2).size_full().child(compat_el);
    kui_ui::finish_frame(ui2, dl, compat_root.idx);
    assert(has_text_exact(dl, "Review center"));
}

fn main() {
    test_default_items_sort_high_risk_and_oldest_first();
    test_collect_flags_extracts_diff_field_and_step_uncertainties();
    test_desktop_visual_layout_copy_and_sla_parity();
    test_real_inline_editor_per_item_and_clipboard();
    test_multi_level_undo_stack_and_undo_chip();
    test_keyboard_shortcuts_mid_queue_retention_and_skip_clearing();
    test_flagged_spans_and_plan_step_hover_click_and_filter_sync();
    test_animations_stamp_ghost_fold_toast_and_reduced_motion();
    test_builders_order_loading_empty_caught_up_dark_and_zh();
    test_responsive_mobile_and_demo_session_isolation();
}
