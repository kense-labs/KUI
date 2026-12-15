// Comprehensive parity tests for KUI `approval-card` (ApprovalCard):
//   1. Direct port of Rust `format_mm_ss_renders_tabular_clock`
//   2. Direct port of Rust `approval_card_approve_deny_and_reset_transitions`
//   3. Full builders, optional prompt/description/risk/icon/expires_in, & `drain_events`
//   4. Real accumulating countdown timer: hover & focus pause (`Paused · mm:ss` / `Expires in mm:ss`),
//      auto-expiry to `Denied(Timeout)` (`Expired` + `Denied`), clean `reset()` to `0.0`, & `⌘↵` chip
//   5. Real inline `kui::Editor` + `kui::input_line` subject editing (`Edit`/`Done`, typing,
//      `Return` commit, `Escape` cancel, & `Approve` while editing)
//   6. Dynamic recipients (`0`, `2` with `extra=0`, `6` with `extra=12`) — ZERO hardcoded names
//   7. Both `ActionsPlacement.Tray` and `ActionsPlacement.Card`, `pro_fold` morph, & Undo reset
//   8. Focus-scoped keyboard (`Return`, `Escape`, `Space`), checkbox activation, & ARIA roles
//   9. Responsive layout at `1280x760`, `390x760` (`<400px` hides shortcuts & `flex_1()`),
//      & `320x760` (`<340px` short risk label & zero overflow)
//  10. Loading skeleton, empty state, reduced motion, dark mode, EN + ZH (`ui.chinese` & `UiLanguage`),
//      toast banner, `demo(ui)` slot isolation, & `render(ui, card)` compatibility overload.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.approval_card;

fn card_frame(
    card: kui_approval_card::ApprovalCard&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = card.render(ui);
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
    let el = kui_approval_card::demo(ui);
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

fn press_key(ui: kui_ui::Ui&, key_name: const u8[:], meta: bool = false, ctrl: bool = false) {
    ui.push_event_key(
        kui_ui::UiEvent {
            kind: kui_ui::UiEventKind.KeyDown,
            meta: meta,
            ctrl: ctrl,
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

// 1. Direct port of Rust `format_mm_ss_renders_tabular_clock`
fn test_format_mm_ss_renders_tabular_clock() {
    assert(kui_approval_card::format_mm_ss(0) == "0:00");
    assert(kui_approval_card::format_mm_ss(9) == "0:09");
    assert(kui_approval_card::format_mm_ss(45) == "0:45");
    assert(kui_approval_card::format_mm_ss(60) == "1:00");
    assert(kui_approval_card::format_mm_ss(125) == "2:05");
    assert(kui_approval_card::format_mm_ss(-5) == "0:00");
}

// 2. Direct port of Rust `approval_card_approve_deny_and_reset_transitions`
fn test_approval_card_approve_deny_and_reset_transitions() {
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var dets: kui_approval_card::ApprovalDetail[..2] = [];
    dets.push(kui_approval_card::detail_new("Target", "Customers (42)"));

    var card = kui_approval_card::new("test-approval-card")
        .with_risk(kui_approval_card::ApprovalRisk.High)
        .with_details(dets)
        .with_actions_placement(kui_approval_card::ApprovalActionsPlacement.Tray)
        .with_expires_in(30);

    assert(card.id() == "test-approval-card");
    assert(card.status() == kui_approval_card::ApprovalStatus.Pending);
    let rem0, has_rem0 = card.remaining_seconds();
    assert(has_rem0 && rem0 == 30);
    assert(!card.is_always_allowed());

    card.toggle_always();
    assert(card.is_always_allowed());
    card.approve();
    assert(card.status() == kui_approval_card::ApprovalStatus.Approved);

    let evs1 = card.drain_events();
    assert(evs1.len == 2);
    let ev0_ok = match evs1[0] { AlwaysAllowChanged aa => aa.always, _ => false };
    let ev1_ok = match evs1[1] { Approved ap => ap.always && !ap.has_edited_subject, _ => false };
    assert(ev0_ok && ev1_ok);
    assert(card.events().len == 0);

    // Calling approve/deny again while already resolved is a no-op
    card.approve();
    card.deny(kui_approval_card::ApprovalDenyReason.User);
    assert(card.status() == kui_approval_card::ApprovalStatus.Approved);
    assert(card.events().len == 0);

    // Reset back to Pending cleanly
    card.reset();
    assert(card.status() == kui_approval_card::ApprovalStatus.Pending);
    assert(card.accumulated_secs == 0.0);
    let rem1, has_rem1 = card.remaining_seconds();
    assert(has_rem1 && rem1 == 30);

    // Deny with User reason
    card.deny(kui_approval_card::ApprovalDenyReason.User);
    assert(card.status() == kui_approval_card::ApprovalStatus.Denied);
    let dr, has_dr = card.deny_reason();
    assert(has_dr && dr == kui_approval_card::ApprovalDenyReason.User);

    let evs2 = card.drain_events();
    assert(evs2.len == 2);
    let rst_ok = match evs2[0] { Reset => true, _ => false };
    let den_ok = match evs2[1] { Denied dn => dn.reason == kui_approval_card::ApprovalDenyReason.User, _ => false };
    assert(rst_ok && den_ok);
}

// 3. Real countdown timer: delta accumulation, hover/focus pause, auto-expire to Denied(Timeout), reset, & ⌘↵ chip
fn test_countdown_accumulation_pause_timeout_and_cmd_chip() {
    kui_ui::set_test_clock(true, 200.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);

    // Allow-always OFF so timer label ("Expires in mm:ss" / "Paused · mm:ss") is visible!
    var card = kui_approval_card::new("countdown-card")
        .with_allow_always(false)
        .with_expires_in(10);
    let base = kui_approval_card::card_base_eid("countdown-card");

    // Frame 1 at t=200.0: initializes last_tick_secs, remaining 10s, requests RAF
    card_frame(card, ui, dl);
    let r0, h0 = card.remaining_seconds();
    assert(h0 && r0 == 10);
    assert(ui.needs_redraw);
    assert(kui_ui::drawlist_has_text(dl, "Expires in 0:10"));

    // Advance 3.0s while unhovered & unfocused -> 7s remaining
    kui_ui::advance_test_clock(3.0);
    card_frame(card, ui, dl);
    let r1, _ = card.remaining_seconds();
    assert(r1 == 7);
    assert(kui_ui::drawlist_has_text(dl, "Expires in 0:07"));
    assert(ui.needs_redraw);

    // Hover the inner card -> countdown PAUSES ("Paused · 0:07") and does NOT accumulate across 6.0s!
    hover_eid(ui, kui_approval_card::inner_card_eid(base));
    card_frame(card, ui, dl);
    assert(card.card_hovered);
    assert(kui_ui::drawlist_has_text(dl, "Paused · 0:07"));

    kui_ui::advance_test_clock(6.0);
    card_frame(card, ui, dl);
    let r_hov, _ = card.remaining_seconds();
    assert(r_hov == 7);
    assert(card.status() == kui_approval_card::ApprovalStatus.Pending);

    // Move mouse away, then focus the card via keyboard -> STILL PAUSED while focused!
    move_mouse_away(ui);
    ui.set_focus(base, true);
    card_frame(card, ui, dl);
    assert(!card.card_hovered);
    assert(kui_ui::drawlist_has_text(dl, "Paused · 0:07"));

    kui_ui::advance_test_clock(5.0);
    card_frame(card, ui, dl);
    let r_foc, _ = card.remaining_seconds();
    assert(r_foc == 7);
    assert(card.status() == kui_approval_card::ApprovalStatus.Pending);

    // Clear focus -> countdown resumes cleanly from 7s!
    ui.clear_focus();
    card_frame(card, ui, dl);
    assert(kui_ui::drawlist_has_text(dl, "Expires in 0:07"));

    // Advance 7.2s -> reaches 0.0 -> auto-expires to Denied { Timeout } emitting Expired then Denied!
    kui_ui::advance_test_clock(7.2);
    card_frame(card, ui, dl);
    assert(card.status() == kui_approval_card::ApprovalStatus.Denied);
    let dr, has_dr = card.deny_reason();
    assert(has_dr && dr == kui_approval_card::ApprovalDenyReason.Timeout);
    assert(ui.needs_redraw); // pro_fold morphing pending -> resolved

    let evs = card.drain_events();
    assert(evs.len == 2);
    let exp_ok = match evs[0] { Expired => true, _ => false };
    let to_ok = match evs[1] { Denied dn => dn.reason == kui_approval_card::ApprovalDenyReason.Timeout, _ => false };
    assert(exp_ok && to_ok);

    // Advance past pro_fold (0.5s) -> resolved row fully visible with "Expired", click Undo -> resets cleanly to 0.0!
    kui_ui::advance_test_clock(0.5);
    card_frame(card, ui, dl);
    assert(kui_ui::drawlist_has_text(dl, "Expired"));
    click_eid(ui, kui_approval_card::reset_btn_eid(base));
    card_frame(card, ui, dl);
    assert(card.status() == kui_approval_card::ApprovalStatus.Pending);
    assert(card.accumulated_secs == 0.0);
    let r_rst, _ = card.remaining_seconds();
    assert(r_rst == 10);

    // Card with `without_expires_in()` renders `⌘↵` chip on Approve button & settles to 0 idle RAF!
    var no_exp = kui_approval_card::new("no-exp-card").without_expires_in();
    let _, has_no_exp = no_exp.remaining_seconds();
    assert(!has_no_exp);
    card_frame(no_exp, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "⌘↵"));
    assert(kui_ui::drawlist_has_text(dl, "Esc"));
    kui_ui::advance_test_clock(1.0);
    card_frame(no_exp, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);
}

// 4. Real inline `kui::Editor` + `kui::input_line` subject editing (Edit/Done, typing, Return, Escape, Approve-while-editing)
fn test_real_inline_editor_subject_editing() {
    kui_ui::set_test_clock(true, 300.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;

    var card = kui_approval_card::new("edit-card")
        .with_editable(true)
        .without_expires_in();
    let base = kui_approval_card::card_base_eid("edit-card");
    let ed_eid = kui_approval_card::subject_editor_eid(base);

    // Initial render shows "Edit" button and original subject
    card_frame(card, ui, dl);
    assert(kui_ui::drawlist_has_text(dl, "Edit"));
    assert(kui_ui::drawlist_has_text(dl, "What's new in October"));
    assert(!card.is_editing());

    // Click "Edit" -> opens real inline Editor, focuses it, swaps label to "Done", emits EditToggled(true)
    click_eid(ui, kui_approval_card::edit_btn_eid(base));
    card_frame(card, ui, dl);
    assert(card.is_editing());
    assert(ui.is_focused(ed_eid));
    assert(find_node_by_eid(ui, ed_eid) >= 0);
    assert(kui_ui::drawlist_has_text(dl, "Done"));
    let evs_open = card.drain_events();
    assert(evs_open.len == 1);
    let open_ok = match evs_open[0] { EditToggled et => et.editing, _ => false };
    assert(open_ok);

    // Select all (Cmd+A), type new text, then press Escape -> cancels WITHOUT changing details[0] or edited_subject!
    press_key(ui, "a", true, false);
    type_ascii(ui, "Cancelled draft");
    card_frame(card, ui, dl);
    assert(card.subject_editor.value == "Cancelled draft");
    assert(kui_ui::drawlist_has_text(dl, "Cancelled draft"));

    press_key(ui, "Escape");
    card_frame(card, ui, dl);
    assert(!card.is_editing());
    assert(card.status() == kui_approval_card::ApprovalStatus.Pending); // Escape cancelled edit, NOT denied card!
    assert(ui.is_focused(base));
    let _, has_ed0 = card.edited_subject();
    assert(!has_ed0);
    assert(card.details[0].value == "What's new in October");
    let evs_cancel = card.drain_events();
    assert(evs_cancel.len == 1);
    let cancel_ok = match evs_cancel[0] { EditToggled et => !et.editing, _ => false };
    assert(cancel_ok);

    // Click Edit again -> editor starts fresh with original subject; overwrite & press Return to commit!
    click_eid(ui, kui_approval_card::edit_btn_eid(base));
    card_frame(card, ui, dl);
    assert(card.is_editing());
    assert(card.subject_editor.value == "What's new in October");

    press_key(ui, "a", true, false);
    type_ascii(ui, "  Q4 Launch Notes! ");
    press_key(ui, "Backspace");
    press_key(ui, "Return");
    card_frame(card, ui, dl);
    assert(!card.is_editing());
    assert(card.status() == kui_approval_card::ApprovalStatus.Pending); // Return committed edit, NOT approved card!
    assert(ui.is_focused(base));
    let sub1, has_sub1 = card.edited_subject();
    assert(has_sub1 && sub1 == "Q4 Launch Notes!");
    assert(card.details[0].value == "Q4 Launch Notes!");
    assert(kui_ui::drawlist_has_text(dl, "Q4 Launch Notes!"));
    let _ = card.drain_events();

    // Open Edit, clear to whitespace-only, press Return -> preserves previous subject!
    click_eid(ui, kui_approval_card::edit_btn_eid(base));
    card_frame(card, ui, dl);
    press_key(ui, "a", true, false);
    type_ascii(ui, "   ");
    press_key(ui, "Return");
    card_frame(card, ui, dl);
    assert(!card.is_editing());
    assert(card.details[0].value == "Q4 Launch Notes!");
    let _ = card.drain_events();

    // Open Edit, overwrite, click "Done" button -> commits subject & returns focus to card!
    click_eid(ui, kui_approval_card::edit_btn_eid(base));
    card_frame(card, ui, dl);
    press_key(ui, "a", true, false);
    type_ascii(ui, "Q4 Release");
    card_frame(card, ui, dl);
    click_eid(ui, kui_approval_card::edit_btn_eid(base));
    card_frame(card, ui, dl);
    assert(!card.is_editing());
    assert(card.details[0].value == "Q4 Release");
    let _ = card.drain_events();

    // Open Edit, append " v2", and click Approve directly while editing -> commits "Q4 Release v2" in Approved event!
    click_eid(ui, kui_approval_card::edit_btn_eid(base));
    card_frame(card, ui, dl);
    type_ascii(ui, " v2");
    card_frame(card, ui, dl);
    assert(card.subject_editor.value == "Q4 Release v2");
    let _ = card.drain_events();

    click_eid(ui, kui_approval_card::approve_btn_eid(base));
    card_frame(card, ui, dl);
    assert(card.status() == kui_approval_card::ApprovalStatus.Approved);
    assert(!card.is_editing());
    assert(card.details[0].value == "Q4 Release v2");
    let evs_app = card.drain_events();
    assert(evs_app.len == 1);
    let app_sub_ok = match evs_app[0] {
        Approved ap => ap.has_edited_subject && ap.edited_subject == "Q4 Release v2",
        _ => false,
    };
    assert(app_sub_ok);
}

// 5. Dynamic recipients (0, 2 with extra=0, 6 with extra=12) — ZERO hardcoded "Mia, Jonas, Sara, Alex"!
fn test_dynamic_recipients_and_optional_sections() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;

    // Case A: 0 recipients & no details & no prompt & no description & no risk & custom tray label + custom icon
    var empty_rec = kui_approval_card::new("rec-zero")
        .without_prompt()
        .without_description()
        .without_risk()
        .without_recipients()
        .without_details()
        .with_label("Step 4 · gmail.send")
        .with_title("Purge stale cache")
        .with_icon(kui::ProIcon.Shield)
        .without_expires_in();

    card_frame(empty_rec, ui, dl);
    assert(kui_ui::drawlist_has_text(dl, "Step 4 · gmail.send"));
    assert(kui_ui::drawlist_has_text(dl, "Purge stale cache"));
    assert(!kui_ui::drawlist_has_text(dl, "Mia"));
    assert(!kui_ui::drawlist_has_text(dl, "+0 more"));
    assert(!kui_ui::drawlist_has_text(dl, "Medium risk"));
    assert(!kui_ui::drawlist_has_text(dl, "I drafted"));

    // Case B: 2 custom recipients, extra = 0 -> renders "Ada, Linus", NO "+0 more", NO "Mia"
    let two_names: (const u8[:])[2] = ["Ada", "Linus"];
    var two_rec = kui_approval_card::new("rec-two")
        .with_recipients(two_names, 0)
        .without_expires_in();

    card_frame(two_rec, ui, dl);
    assert(kui_ui::drawlist_has_text(dl, "Ada, Linus"));
    assert(!kui_ui::drawlist_has_text(dl, "Mia"));
    assert(!kui_ui::drawlist_has_text(dl, "+0 more"));
    assert(!kui_ui::drawlist_has_text(dl, "more"));

    // Case C: 6 custom recipients, extra = 12 -> renders first 4 "Zoe, Kai, Noa, Eli" + "+12 more" (and "+12 人" in ZH)
    let six_names: (const u8[:])[6] = ["Zoe", "Kai", "Noa", "Eli", "Sam", "Rue"];
    var six_rec = kui_approval_card::new("rec-six")
        .with_recipients(six_names, 12)
        .without_expires_in();

    card_frame(six_rec, ui, dl);
    assert(kui_ui::drawlist_has_text(dl, "Zoe, Kai, Noa, Eli"));
    assert(kui_ui::drawlist_has_text(dl, "+12 more"));
    assert(!kui_ui::drawlist_has_text(dl, "Sam"));
    assert(!kui_ui::drawlist_has_text(dl, "Mia"));

    // Chinese "+12 人" via UiLanguage.Chinese (NOT raw ui.chinese!)
    kui::set_ui_language(kui::UiLanguage.Chinese);
    defer kui::set_ui_language(kui::UiLanguage.English);
    card_frame(six_rec, ui, dl);
    assert(kui_ui::drawlist_has_text(dl, "+12 人"));
}

// 6. Both Tray and Card placements, pro_fold morph, & Undo reset
fn test_tray_and_card_placements_and_fold_morph() {
    kui_ui::set_test_clock(true, 400.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);

    // Card placement (footer embedded inside inner card, no outer sunken tray padding)
    var c_card = kui_approval_card::new("place-card")
        .with_actions_placement(kui_approval_card::ApprovalActionsPlacement.Card)
        .without_expires_in();
    let base_c = kui_approval_card::card_base_eid("place-card");

    card_frame(c_card, ui, dl);
    let inner_b = ui.bounds_of(kui_approval_card::inner_card_eid(base_c));
    let ok_b = ui.bounds_of(kui_approval_card::approve_btn_eid(base_c));
    // In Card placement, Approve button sits INSIDE inner_card bounds!
    assert(ok_b.origin.y >= inner_b.origin.y && ok_b.origin.y + ok_b.size.height <= inner_b.origin.y + inner_b.size.height + 1.0);

    // Tray placement: Approve button sits BELOW inner_card bounds inside sunken tray!
    var t_card = kui_approval_card::new("place-tray")
        .with_actions_placement(kui_approval_card::ApprovalActionsPlacement.Tray)
        .without_expires_in();
    let base_t = kui_approval_card::card_base_eid("place-tray");

    card_frame(t_card, ui, dl);
    let inner_bt = ui.bounds_of(kui_approval_card::inner_card_eid(base_t));
    let ok_bt = ui.bounds_of(kui_approval_card::approve_btn_eid(base_t));
    assert(ok_bt.origin.y >= inner_bt.origin.y + inner_bt.size.height - 1.0);

    // Mount Card placement, then click Approve -> pro_fold animates pending -> resolved!
    card_frame(c_card, ui, dl);
    click_eid(ui, kui_approval_card::approve_btn_eid(base_c));
    card_frame(c_card, ui, dl);
    assert(c_card.status() == kui_approval_card::ApprovalStatus.Approved);
    assert(ui.needs_redraw); // pro_fold + resolved_clock + toast animating

    // Advance mid-fold (0.08s): both pending and resolved morph smoothly & toast banner slides in!
    kui_ui::advance_test_clock(0.08);
    card_frame(c_card, ui, dl);
    assert(ui.needs_redraw);
    assert(kui_ui::drawlist_has_text(dl, "Approved campaign email")); // Toast banner visible!

    // Advance past fold + resolved_clock + toast expiry (3.0s): settles cleanly to compact resolved row & 0 idle RAF!
    kui_ui::advance_test_clock(3.0);
    card_frame(c_card, ui, dl);
    let shell_res = ui.bounds_of(kui_approval_card::outer_shell_eid(base_c));
    assert(shell_res.size.height > 40.0 && shell_res.size.height < 90.0);
    assert(kui_ui::drawlist_has_text(dl, "Approved"));
    assert(kui_ui::drawlist_has_text(dl, "Undo"));
    assert(!kui_ui::drawlist_has_text(dl, "Approved campaign email")); // Toast expired cleanly!
    assert(!ui.needs_redraw);
}

// 7. Focus-scoped keyboard handling (`Return`, `Escape`, `Space`) & ARIA roles
fn test_focus_scoped_keyboard_and_aria() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;

    var card = kui_approval_card::new("kbd-card").without_expires_in();
    let base = kui_approval_card::card_base_eid("kbd-card");
    let chk_eid = kui_approval_card::always_chk_eid(base);
    let deny_eid = kui_approval_card::deny_btn_eid(base);
    let ok_eid = kui_approval_card::approve_btn_eid(base);

    card_frame(card, ui, dl);

    // Verify ARIA roles & tab_index
    let root_idx = find_node_by_eid(ui, base);
    let chk_idx = find_node_by_eid(ui, chk_eid);
    let deny_idx = find_node_by_eid(ui, deny_eid);
    let ok_idx = find_node_by_eid(ui, ok_eid);
    assert(root_idx >= 0 && ui.nodes[root_idx].style.role == kgpui::Role.Group);
    assert(ui.nodes[root_idx].style.tab_index == 0);
    assert(chk_idx >= 0 && ui.nodes[chk_idx].style.role == kgpui::Role.CheckBox);
    assert(deny_idx >= 0 && ui.nodes[deny_idx].style.role == kgpui::Role.Button);
    assert(ok_idx >= 0 && ui.nodes[ok_idx].style.role == kgpui::Role.Button);

    // Unfocused Return & Escape MUST NOT trigger approve or deny!
    ui.clear_focus();
    press_key(ui, "Return");
    card_frame(card, ui, dl);
    assert(card.status() == kui_approval_card::ApprovalStatus.Pending);

    press_key(ui, "Escape");
    card_frame(card, ui, dl);
    assert(card.status() == kui_approval_card::ApprovalStatus.Pending);

    // Checkbox Space toggles always_checked WITHOUT approving card
    ui.set_focus(chk_eid, true);
    press_key(ui, "Space");
    card_frame(card, ui, dl);
    assert(card.is_always_allowed());
    assert(card.status() == kui_approval_card::ApprovalStatus.Pending);

    // Checkbox Return toggles always_checked back to false WITHOUT approving card
    press_key(ui, "Return");
    card_frame(card, ui, dl);
    assert(!card.is_always_allowed());
    assert(card.status() == kui_approval_card::ApprovalStatus.Pending);

    // Explicit `⌘↵` while checkbox is focused approves card WITHOUT toggling checkbox!
    press_key(ui, "Return", true, false);
    card_frame(card, ui, dl);
    assert(card.status() == kui_approval_card::ApprovalStatus.Approved);
    assert(!card.is_always_allowed());

    // Reset, then focused root card Return approves!
    card.reset();
    card_frame(card, ui, dl);
    ui.set_focus(base, true);
    press_key(ui, "Return");
    card_frame(card, ui, dl);
    assert(card.status() == kui_approval_card::ApprovalStatus.Approved);

    // Reset, then focused root card Escape denies!
    card.reset();
    card_frame(card, ui, dl);
    ui.set_focus(base, true);
    press_key(ui, "Escape");
    card_frame(card, ui, dl);
    assert(card.status() == kui_approval_card::ApprovalStatus.Denied);
    let dr, has_dr = card.deny_reason();
    assert(has_dr && dr == kui_approval_card::ApprovalDenyReason.User);
}

// 8. Responsive layout (`1280x760`, `390x760`, `320x760`) & no forced page background / h_full
fn test_responsive_desktop_mobile_and_ultra_narrow() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    ui.reduced_motion = true;

    var card = kui_approval_card::new("resp-card").without_expires_in();
    let base = kui_approval_card::card_base_eid("resp-card");

    // Desktop 1280x760: root does NOT fill viewport height and has transparent background; shows Esc + ⌘↵ + "Medium risk"
    card_frame(card, ui, dl, 1280.0, 760.0);
    let root_idx = find_node_by_eid(ui, base);
    assert(root_idx >= 0);
    assert(ui.nodes[root_idx].style.bg.is_transparent());
    let root_b = ui.bounds_of(base);
    assert(root_b.size.height < 500.0); // Not forced h_full()!
    let shell_1280 = ui.bounds_of(kui_approval_card::outer_shell_eid(base));
    assert(shell_1280.size.width <= 420.5 && shell_1280.size.width >= 418.0);
    assert(kui_ui::drawlist_has_text(dl, "Esc"));
    assert(kui_ui::drawlist_has_text(dl, "⌘↵"));
    assert(kui_ui::drawlist_has_text(dl, "Medium risk"));

    // Mobile 390x760 (<400px): hides Esc & ⌘↵ shortcuts, Deny & Approve flex_1() cleanly within 390px!
    card_frame(card, ui, dl, 390.0, 760.0);
    card_frame(card, ui, dl, 390.0, 760.0);
    let shell_390 = ui.bounds_of(kui_approval_card::outer_shell_eid(base));
    let deny_390 = ui.bounds_of(kui_approval_card::deny_btn_eid(base));
    let ok_390 = ui.bounds_of(kui_approval_card::approve_btn_eid(base));
    assert(shell_390.origin.x >= -0.5 && shell_390.origin.x + shell_390.size.width <= 390.5);
    assert(deny_390.size.width > 120.0 && ok_390.size.width > 120.0); // flex_1() equal-share expansion
    assert(ok_390.origin.x + ok_390.size.width <= 390.5);
    assert(!kui_ui::drawlist_has_text(dl, "Esc"));
    assert(!kui_ui::drawlist_has_text(dl, "⌘↵"));
    assert(kui_ui::drawlist_has_text(dl, "Medium risk"));

    // Ultra-narrow 320x760 (<340px): short risk label ("Medium"), zero horizontal overflow!
    card_frame(card, ui, dl, 320.0, 760.0);
    card_frame(card, ui, dl, 320.0, 760.0);
    let shell_320 = ui.bounds_of(kui_approval_card::outer_shell_eid(base));
    let ok_320 = ui.bounds_of(kui_approval_card::approve_btn_eid(base));
    assert(shell_320.origin.x >= -0.5 && shell_320.origin.x + shell_320.size.width <= 320.5);
    assert(ok_320.origin.x + ok_320.size.width <= 320.5);
    assert(kui_ui::drawlist_has_text(dl, "Medium"));
    assert(!kui_ui::drawlist_has_text(dl, "Medium risk"));
    assert(!kui_ui::drawlist_has_text(dl, "Esc"));

    // with_shortcuts(false) hides Esc & ⌘↵ even at 1280px; Low & High risk labels render accurately!
    var low_card = kui_approval_card::new("low-risk-card")
        .with_risk(kui_approval_card::ApprovalRisk.Low)
        .with_shortcuts(false)
        .without_expires_in();
    card_frame(low_card, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Low risk"));
    assert(!kui_ui::drawlist_has_text(dl, "Esc"));
    assert(!kui_ui::drawlist_has_text(dl, "⌘↵"));

    var high_card = kui_approval_card::new("high-risk-card")
        .with_risk(kui_approval_card::ApprovalRisk.High)
        .without_expires_in();
    card_frame(high_card, ui, dl, 320.0, 760.0);
    card_frame(high_card, ui, dl, 320.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "High"));
    assert(!kui_ui::drawlist_has_text(dl, "High risk"));
}

// 9. Loading skeleton, empty state, dark mode, EN/ZH localization, demo(ui) slot isolation & legacy render overload
fn test_loading_empty_localization_dark_and_demo_isolation() {
    kui_ui::set_test_clock(true, 500.0);
    defer kui_ui::set_test_clock(false);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);

    // Loading state
    var card = kui_approval_card::new("state-card").with_loading(true);
    let base = kui_approval_card::card_base_eid("state-card");
    assert(card.is_loading());
    card_frame(card, ui, dl);
    assert(find_node_by_eid(ui, kui_approval_card::loading_eid(base)) >= 0);
    assert(ui.needs_redraw); // Shimmer animating when reduced_motion is false

    ui.reduced_motion = true;
    card_frame(card, ui, dl);
    assert(!ui.needs_redraw); // 0 idle RAF under reduced_motion!

    // Empty state (EN + ZH)
    card.set_loading(false);
    card.set_empty(true);
    assert(card.is_empty());
    card_frame(card, ui, dl);
    assert(find_node_by_eid(ui, kui_approval_card::empty_eid(base)) >= 0);
    assert(kui_ui::drawlist_has_text(dl, "No pending approvals"));

    // Switch to Dark mode + Chinese via UiLanguage.Chinese
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::sync_theme_to_ui(ui);
    kui::set_ui_language(kui::UiLanguage.Chinese);
    defer {
        kui::set_ui_language(kui::UiLanguage.English);
        kui::reset_theme();
    }
    card_frame(card, ui, dl);
    assert(kui_ui::drawlist_has_text(dl, "暂无待审批动作"));

    // Active card in Chinese + Dark mode (default prompt, title, description, details, buttons, timer)
    card.set_empty(false);
    card.allow_always = false;
    card_frame(card, ui, dl);
    assert(kui_ui::drawlist_has_text(dl, "我已经起草好十月产品通讯，现在可以发送吗？"));
    assert(kui_ui::drawlist_has_text(dl, "发送营销活动邮件"));
    assert(kui_ui::drawlist_has_text(dl, "十月产品更新 · 订阅通讯"));
    assert(kui_ui::drawlist_has_text(dl, "中风险"));
    assert(kui_ui::drawlist_has_text(dl, "主题"));
    assert(kui_ui::drawlist_has_text(dl, "十月功能更新速览"));
    assert(kui_ui::drawlist_has_text(dl, "拒绝"));
    assert(kui_ui::drawlist_has_text(dl, "批准"));
    assert(kui_ui::drawlist_has_text(dl, "0:45 后过期"));

    // Hover in Chinese -> "已暂停 · 0:45"
    hover_eid(ui, kui_approval_card::inner_card_eid(base));
    card_frame(card, ui, dl);
    assert(kui_ui::drawlist_has_text(dl, "已暂停 · 0:45"));

    // Direct `ui.chinese = true` (with UiLanguage.English) + `kui::disabled_motion()` snaps fold immediately!
    kui::set_ui_language(kui::UiLanguage.English);
    kui::theme_global_mut().reduced_motion = true;
    kui::sync_theme_to_ui(ui);
    ui.chinese = true;
    defer { ui.chinese = false; }
    card.always_checked = true;
    card.approve(true);
    card_frame(card, ui, dl);
    assert(kui_ui::drawlist_has_text(dl, "已批准 · 始终允许"));
    assert(kui_ui::drawlist_has_text(dl, "已批准并设为始终允许"));

    // Legacy `render(ui, card)` argument-order overload
    ui.chinese = false;
    ui.begin_frame(1280.0, 760.0);
    let legacy_el = kui_approval_card::render(ui, card);
    let legacy_root = kui_ui::div(ui).size_full().child(legacy_el);
    kui_ui::finish_frame(ui, dl, legacy_root.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "Approved · Always"));

    // Demo preview-slot isolation: slot 0 approval does not leak into slot 1
    ui.preview_slot = 0;
    demo_frame(ui, dl, 1280.0, 760.0);
    let slot0_base = kui_approval_card::card_base_eid("approval-card");
    click_eid(ui, kui_approval_card::approve_btn_eid(slot0_base));
    demo_frame(ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Approved"));

    ui.preview_slot = 1;
    demo_frame(ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Approve"));
    assert(kui_ui::drawlist_has_text(dl, "Deny"));
}

fn main() {
    test_format_mm_ss_renders_tabular_clock();
    test_approval_card_approve_deny_and_reset_transitions();
    test_countdown_accumulation_pause_timeout_and_cmd_chip();
    test_real_inline_editor_subject_editing();
    test_dynamic_recipients_and_optional_sections();
    test_tray_and_card_placements_and_fold_morph();
    test_focus_scoped_keyboard_and_aria();
    test_responsive_desktop_mobile_and_ultra_narrow();
    test_loading_empty_localization_dark_and_demo_isolation();
    print("approval_card_test: PASS\n");
}
