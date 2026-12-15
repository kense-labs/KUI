// Batch 14B Consolidated Parity Test Suite — All 13 Growth, Nav & Glass Components
// Verifies desktop/mobile/Dark-ZH responsive layout, dual reduced-motion & mid-frame motion,
// keyboard navigation, clipboard copy, timers, drag/flick gestures, and real interactions.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.referral_card;
import kui.components.trial_banner;
import kui.components.live_visitors;
import kui.components.social_proof_toast;
import kui.components.share_sheet;
import kui.components.morph_nav;
import kui.components.dock;
import kui.components.liquid_tab_bar;
import kui.components.orbit_menu;
import kui.components.glass_card;
import kui.components.glass_tabbar;
import kui.components.action_morph;
import kui.components.wallet_stack;

fn setup_ui(ui: kui_ui::Ui&, rm: bool = false, dark: bool = false, zh: bool = false) {
    kui::reset_theme();
    if dark { kui::theme_global_mut().set_mode(kui::ThemeMode.Dark); }
    kui::theme_global_mut().reduced_motion = false;
    kui::set_ui_language(if zh { kui::UiLanguage.Chinese } else { kui::UiLanguage.English });
    kui::init(ui);
    kui::sync_theme_to_ui(ui);
    ui.reduced_motion = rm;
    ui.chinese = zh;
}

fn render_batch14b_demo(comp_id: const u8[:], ui: kui_ui::Ui&) -> kui_ui::El, bool {
    if comp_id == "referral-card" { return kui_referral_card::demo(ui), true; }
    if comp_id == "trial-banner" { return kui_trial_banner::demo(ui), true; }
    if comp_id == "live-visitors" { return kui_live_visitors::demo(ui), true; }
    if comp_id == "social-proof-toast" { return kui_social_proof_toast::demo(ui), true; }
    if comp_id == "share-sheet" { return kui_share_sheet::demo(ui), true; }
    if comp_id == "morph-nav" { return kui_morph_nav::demo(ui), true; }
    if comp_id == "dock" { return kui_dock::demo(ui), true; }
    if comp_id == "liquid-tab-bar" { return kui_liquid_tab_bar::demo(ui), true; }
    if comp_id == "orbit-menu" { return kui_orbit_menu::demo(ui), true; }
    if comp_id == "glass-card" { return kui_glass_card::demo(ui), true; }
    if comp_id == "glass-tabbar" { return kui_glass_tabbar::demo(ui), true; }
    if comp_id == "action-morph" { return kui_action_morph::demo(ui), true; }
    if comp_id == "wallet-stack" { return kui_wallet_stack::demo(ui), true; }
    return kui_ui::div(ui), false;
}

fn step_demo(ui: kui_ui::Ui&, dl: kui_ui::DrawList&, comp_id: const u8[:], w: f32, h: f32) {
    if ui.kg_mounted && ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h, 1.0);
    let el, ok = render_batch14b_demo(comp_id, ui);
    assert(ok);
    kui_ui::finish_frame(ui, dl, el.idx);
    ui.clear_events();
}

fn click_eid_pt(ui: kui_ui::Ui&, id: u64) {
    let b = ui.bounds_of(id);
    assert(b.size.width > 0.0 && b.size.height > 0.0);
    let cx = b.origin.x + b.size.width * 0.5;
    let cy = b.origin.y + b.size.height * 0.5;
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: cx, y: cy, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: cx, y: cy, button: 1, clicks: 1, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: cx, y: cy, button: 1, clicks: 1, .. }, "");
}

fn push_key_mod(ui: kui_ui::Ui&, key: const u8[:], shift: bool = false, ctrl: bool = false, alt: bool = false, meta: bool = false) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyDown, shift: shift, ctrl: ctrl, alt: alt, meta: meta, .. }, key);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyUp, shift: shift, ctrl: ctrl, alt: alt, meta: meta, .. }, key);
}

// ---------------------------------------------------------------------------
// 1. Cross-cutting sweep: Desktop + Mobile (320px/390px) + Dark ZH (dual) + Reduced Motion (dual)
// ---------------------------------------------------------------------------
fn test_all_13_responsive_dark_zh_and_reduced_motion() {
    let ids: (const u8[:])[13] = [
        "referral-card",
        "trial-banner",
        "live-visitors",
        "social-proof-toast",
        "share-sheet",
        "morph-nav",
        "dock",
        "liquid-tab-bar",
        "orbit-menu",
        "glass-card",
        "glass-tabbar",
        "action-morph",
        "wallet-stack",
    ];

    var dl = kui_ui::DrawList { .. };
    kui_ui::set_test_clock(true, 100.0);

    // Desktop Light EN (800x640)
    var ui = kui_ui::Ui { .. };
    setup_ui(ui, false, false, false);
    var i: i64 = 0;
    while i < 13 {
        ui.preview_slot = (i & 7) as i32;
        step_demo(ui, dl, ids[i], 800.0, 640.0);
        assert(dl.ops.len > 0);
        let rb = ui.nodes[ui.root_node].layout_bounds;
        assert(rb.size.width <= 801.0);
        i += 1;
    }

    // Mobile Light EN (320x640 & 390x640 — zero horizontal overflow)
    var ui_m = kui_ui::Ui { .. };
    setup_ui(ui_m, false, false, false);
    i = 0;
    while i < 13 {
        ui_m.preview_slot = (i & 7) as i32;
        step_demo(ui_m, dl, ids[i], 320.0, 640.0);
        assert(dl.ops.len > 0);
        let rb320 = ui_m.nodes[ui_m.root_node].layout_bounds;
        assert(rb320.size.width <= 321.0);

        step_demo(ui_m, dl, ids[i], 390.0, 640.0);
        assert(dl.ops.len > 0);
        let rb390 = ui_m.nodes[ui_m.root_node].layout_bounds;
        assert(rb390.size.width <= 391.0);
        i += 1;
    }

    // Dark + Chinese (both ui.chinese AND global UiLanguage.Chinese)
    var ui_zh = kui_ui::Ui { .. };
    setup_ui(ui_zh, false, true, true);
    i = 0;
    while i < 13 {
        ui_zh.preview_slot = (i & 7) as i32;
        step_demo(ui_zh, dl, ids[i], 800.0, 640.0);
        assert(dl.ops.len > 0);
        i += 1;
    }

    // Global UiLanguage.Chinese alone (ui.chinese == false)
    setup_ui(ui_zh, false, true, false);
    kui::set_ui_language(kui::UiLanguage.Chinese);
    i = 0;
    while i < 13 {
        ui_zh.preview_slot = (i & 7) as i32;
        step_demo(ui_zh, dl, ids[i], 800.0, 640.0);
        assert(dl.ops.len > 0);
        i += 1;
    }

    // Reduced motion via ui.reduced_motion + via global theme.reduced_motion + mid-frame stepping
    var ui_rm = kui_ui::Ui { .. };
    setup_ui(ui_rm, true, false, false);
    i = 0;
    while i < 13 {
        ui_rm.preview_slot = (i & 7) as i32;
        step_demo(ui_rm, dl, ids[i], 800.0, 640.0);
        kui_ui::advance_test_clock(0.08);
        step_demo(ui_rm, dl, ids[i], 800.0, 640.0);
        assert(dl.ops.len > 0);
        i += 1;
    }

    setup_ui(ui_rm, false, false, false);
    kui::theme_global_mut().reduced_motion = true;
    i = 0;
    while i < 13 {
        ui_rm.preview_slot = (i & 7) as i32;
        step_demo(ui_rm, dl, ids[i], 800.0, 640.0);
        assert(dl.ops.len > 0);
        i += 1;
    }
    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 2. referral-card: clipboard, RFC3986 share URL, multi-email dedup/limit/retry, milestone
// ---------------------------------------------------------------------------
fn test_referral_card_parity() {
    kui_ui::set_test_clock(true, 10.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, false);

    // RFC3986 share URL encoding with UTF-8 + reserved chars
    let share_u = kui_referral_card::referral_share_url(
        kui_referral_card::ReferralShareChannel.X,
        "https://example.com/r/kense20",
        "Hello & 朋友",
    );
    assert(find(share_u, "Hello%20%26%20%E6%9C%8B%E5%8F%8B") >= 0);
    assert(find(share_u, "https%3A%2F%2Fexample.com%2Fr%2Fkense20") >= 0);

    var opt = kui_referral_card::default_options();
    opt.simulate = false;
    opt.max_invites = 2;
    opt.milestone.goal = 2;
    kui_referral_card::set_u8_128(opt.link, "https://northwind.app/r/emma20");

    var init_refs: kui_referral_card::Referral[1] = [
        kui_referral_card::referral_new("r1", "ada@example.com", kui_referral_card::ReferralStage.Earned, "2026-10-12"),
    ];
    var card = kui_referral_card::new_card(opt, init_refs);
    card.manual_invite = true;

    // Frame 1 at 320px mobile width — verify list bounded height and zero overflow
    ui.begin_frame(320.0, 720.0, 1.0);
    let el0 = kui_referral_card::render(card, ui);
    kui_ui::finish_frame(ui, dl, el0.idx);
    ui.clear_events();
    let list_b = ui.bounds_of(kui_ui::eid_hash("referral-list"));
    assert(list_b.size.height <= 183.0);

    // Real clipboard copy click
    let _ = kui::clipboard_write(ui, "");
    click_eid_pt(ui, kui_ui::eid_hash("referral-copy"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 720.0, 1.0);
    let el1 = kui_referral_card::render(card, ui);
    kui_ui::finish_frame(ui, dl, el1.idx);
    ui.clear_events();
    assert(card.copy == kui_referral_card::CopyState.Copied);
    assert(card.copy_count == 1);
    assert(kui::clipboard_read(ui) == "https://northwind.app/r/emma20");

    // Multi-email commit, case-insensitive dedup, max_invites=2 error + remainder
    kui::set_text(card.editor, "a@example.com, A@EXAMPLE.COM; b@example.com, c@example.com");
    ui.set_focus(card.editor.id, true);
    push_key_mod(ui, "Tab");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 720.0, 1.0);
    let el2 = kui_referral_card::render(card, ui);
    kui_ui::finish_frame(ui, dl, el2.idx);
    ui.clear_events();
    assert(card.chips.len == 2);
    assert(card.has_draft_error);
    assert(card.editor.value == "c@example.com");

    // Clear remainder, begin_send, fail preserves chips, cancel_invite, retry succeeds
    kui::set_text(card.editor, "");
    assert(kui_referral_card::begin_send(card, 11.0));
    assert(card.pending_send);
    kui_referral_card::finish_invite(card, false, "Rate limited", 11.5, false, false);
    assert(!card.pending_send);
    assert(card.chips.len == 2);
    assert(card.has_draft_error);

    assert(kui_referral_card::begin_send(card, 12.0));
    kui_referral_card::cancel_invite(card);
    assert(!card.pending_send && card.invite_cancelled);
    assert(card.chips.len == 2);

    assert(kui_referral_card::begin_send(card, 13.0));
    kui_referral_card::finish_invite(card, true, "", 13.5, false, false);
    assert(card.chips.len == 0);
    assert(card.data.len == 3);

    // Controlled progress milestone fires exactly once
    var next_refs: kui_referral_card::Referral[2] = [
        kui_referral_card::referral_new("r1", "ada@example.com", kui_referral_card::ReferralStage.Earned, "2026-10-12"),
        kui_referral_card::referral_new("r2", "a@example.com", kui_referral_card::ReferralStage.Earned, "2026-10-15"),
    ];
    kui_referral_card::set_referrals(card, next_refs, false);
    assert(card.milestone_fires == 1);
    kui_referral_card::set_referrals(card, next_refs, false);
    assert(card.milestone_fires == 1);
    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 3. trial-banner: CivilDate reminders, payment retry, keyboard snooze, narrow/card widths
// ---------------------------------------------------------------------------
fn test_trial_banner_parity() {
    kui_ui::set_test_clock(true, 20.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, false);

    // Exact CivilDate reminder filtering
    let t9 = kui_trial_banner::Timing {
        reference: kui::CivilDate { year: 2026, month: 10, day: 27 },
        end: kui::CivilDate { year: 2026, month: 11, day: 5 },
        has_end: true,
        left: 9,
        total: 14,
        warn_at: 3,
    };
    let rem9 = kui_trial_banner::compute_reminders(t9);
    assert(rem9.len == 3);

    let t2 = kui_trial_banner::Timing {
        reference: kui::CivilDate { year: 2026, month: 11, day: 3 },
        end: kui::CivilDate { year: 2026, month: 11, day: 5 },
        has_end: true,
        left: 2,
        total: 14,
        warn_at: 3,
    };
    let rem2 = kui_trial_banner::compute_reminders(t2);
    assert(rem2.len == 1);

    let t_exp = kui_trial_banner::Timing {
        reference: kui::CivilDate { year: 2026, month: 11, day: 7 },
        end: kui::CivilDate { year: 2026, month: 11, day: 5 },
        has_end: true,
        left: -2,
        total: 14,
        warn_at: 3,
    };
    assert(kui_trial_banner::timing_ratio(t_exp) == 0.0);
    assert(kui_trial_banner::timing_status(t_exp) == kui_trial_banner::Status.Expired);

    // Payment deduplication + error retry
    var banner = kui_trial_banner::new_banner("tb-test");
    banner.manual_payment = true;
    ui.begin_frame(710.0, 520.0, 1.0);
    let e0 = kui_trial_banner::render(banner, ui);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();

    assert(kui_trial_banner::submit_payment(banner, 20.0));
    assert(!kui_trial_banner::submit_payment(banner, 20.1));
    assert(banner.payment_calls == 1);
    kui_trial_banner::complete_payment(banner, false, "Card declined", false);
    assert(banner.has_error && !banner.upgraded);
    assert(kui_trial_banner::submit_payment(banner, 21.0));
    kui_trial_banner::complete_payment(banner, true, "", false);
    assert(banner.upgraded && banner.last_event.kind == kui_trial_banner::TrialEventKind.Upgraded);

    // Keyboard snooze menu navigation
    var b2 = kui_trial_banner::new_banner("tb-snooze");
    ui.begin_frame(710.0, 520.0, 1.0);
    let es0 = kui_trial_banner::render(b2, ui);
    kui_ui::finish_frame(ui, dl, es0.idx);
    ui.clear_events();

    click_eid_pt(ui, kui_ui::eid_hash("trial-snooze"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(710.0, 520.0, 1.0);
    let es1 = kui_trial_banner::render(b2, ui);
    kui_ui::finish_frame(ui, dl, es1.idx);
    ui.clear_events();
    assert(b2.menu);

    push_key_mod(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(710.0, 520.0, 1.0);
    let es2 = kui_trial_banner::render(b2, ui);
    kui_ui::finish_frame(ui, dl, es2.idx);
    ui.clear_events();
    assert(!b2.menu);

    // Card variant respects <= 340px width
    kui_trial_banner::set_variant(b2, kui_trial_banner::TrialVariant.Card);
    ui.begin_frame(710.0, 520.0, 1.0);
    let ec = kui_trial_banner::render(b2, ui);
    kui_ui::finish_frame(ui, dl, ec.idx);
    ui.clear_events();
    let cb = ui.bounds_of(kui_ui::eid_hash("trial-card"));
    assert(cb.size.width > 300.0 && cb.size.width <= 341.0);
    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 4. live-visitors: buffered snapshot on pause/reconnect, reduced-motion timer ticks, responsive
// ---------------------------------------------------------------------------
fn test_live_visitors_parity() {
    kui_ui::set_test_clock(true, 30.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, true, false, false); // reduced_motion = true

    var lv = kui_live_visitors::new_visitors("lv-test");
    assert(lv.displaying_sample);

    // Reduced motion MUST still tick simulation!
    ui.begin_frame(640.0, 620.0, 1.0);
    let e0 = kui_live_visitors::render(lv, ui);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();
    let step0 = lv.step;
    kui_ui::advance_test_clock(3.0);
    ui.begin_frame(640.0, 620.0, 1.0);
    let e1 = kui_live_visitors::render(lv, ui);
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    assert(lv.step > step0);

    // Pause + Reconnecting buffer pending host snapshot until BOTH Live AND unpaused
    kui_live_visitors::set_paused(lv, true, 33.0, true);
    kui_live_visitors::set_connection(lv, kui_live_visitors::LiveConnection.Reconnecting, 33.0, true);
    var host_snap = kui_live_visitors::LiveVisitorsSnapshot { count: 412 };
    host_snap.pages.push(kui_live_visitors::make_page("/enterprise", 95));
    kui_live_visitors::set_snapshot(lv, host_snap, 33.0, true);
    assert(lv.has_pending);
    assert(lv.displaying_sample);

    // Live alone while still paused must keep snapshot buffered
    kui_live_visitors::set_connection(lv, kui_live_visitors::LiveConnection.Live, 34.0, true);
    assert(lv.has_pending);
    assert(lv.snapshot.count != 412);

    // Unpause commits pending snapshot & clears sample mode
    kui_live_visitors::set_paused(lv, false, 35.0, true);
    assert(!lv.has_pending);
    assert(!lv.displaying_sample);
    assert(lv.snapshot.count == 412);

    // Compact 320px render without overflow
    ui.begin_frame(320.0, 700.0, 1.0);
    let em = kui_live_visitors::render(lv, ui);
    kui_ui::finish_frame(ui, dl, em.idx);
    ui.clear_events();
    let cb = ui.bounds_of(kui_ui::eid_hash("lv-test"));
    assert(cb.size.width <= 321.0);
    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 5. social-proof-toast: remaining_secs pause/visibility, Escape+4th slot, TopRight gutters, RM timer
// ---------------------------------------------------------------------------
fn test_social_proof_toast_parity() {
    kui_ui::set_test_clock(true, 40.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, true, false, false); // reduced_motion = true

    var opt = kui_social_proof_toast::SocialProofOptions {
        max_visible: 3,
        prefill: 0,
        limit: 4,
        interval: 4.0,
        initial_delay: 0.8,
        position: kui_social_proof_toast::SocialProofPosition.TopRight,
        ..
    };
    kui_social_proof_toast::set_u8_48(opt.id, "sp-test");

    var evs: kui_social_proof_toast::SocialProofEvent[4] = [
        kui_social_proof_toast::make_ev("e1", "Maya Lin", "林玛雅", "upgraded to Pro", "升级专业版", "San Francisco", "旧金山", 12, true, false, 0, 0),
        kui_social_proof_toast::make_ev("e2", "Devon Brooks", "布鲁克斯", "started a trial", "开启试用", "London", "伦敦", 28, true, false, 0, 0),
        kui_social_proof_toast::make_ev("e3", "Sora Sato", "佐藤空", "joined Team", "加入团队版", "Tokyo", "东京", 44, false, false, 0, 0),
        kui_social_proof_toast::make_ev("e4", "Liam Park", "朴利亚姆", "upgraded to Pro", "升级专业版", "Seoul", "首尔", 60, true, false, 0, 0),
    ];

    var st = kui_social_proof_toast::new_toast(opt, evs, 40.0);
    ui.begin_frame(900.0, 600.0, 1.0);
    let e0 = kui_ui::div(ui).w_full().h_full().relative().child(kui_social_proof_toast::render(st, ui));
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();
    assert(st.slots.len == 0);

    // Pause after 0.5s preserves ~0.3s remaining across long pause
    kui_ui::advance_test_clock(0.5);
    kui_social_proof_toast::set_paused(st, true, 40.5);
    assert(st.remaining_secs > 0.25 && st.remaining_secs < 0.35);

    kui_ui::advance_test_clock(5.0);
    ui.begin_frame(900.0, 600.0, 1.0);
    let e1 = kui_ui::div(ui).w_full().h_full().relative().child(kui_social_proof_toast::render(st, ui));
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    assert(st.slots.len == 0);

    // Resume + 0.35s fires first toast EVEN under reduced motion!
    kui_social_proof_toast::set_paused(st, false, 45.5);
    kui_ui::advance_test_clock(0.35);
    ui.begin_frame(900.0, 600.0, 1.0);
    let e2 = kui_ui::div(ui).w_full().h_full().relative().child(kui_social_proof_toast::render(st, ui));
    kui_ui::finish_frame(ui, dl, e2.idx);
    ui.clear_events();
    assert(st.slots.len == 1);

    // Verify TopRight pinned geometry at 900px (w=360, right=876) & 320px (w=288, left=16)
    let stack_b900 = ui.bounds_of(kui_ui::eid_hash("sp-test"));
    assert(abs(stack_b900.size.width - 360.0) < 1.5);
    assert(abs((stack_b900.origin.x + stack_b900.size.width) - 876.0) < 2.0);

    ui.begin_frame(320.0, 600.0, 1.0);
    let em = kui_ui::div(ui).w_full().h_full().relative().child(kui_social_proof_toast::render(st, ui));
    kui_ui::finish_frame(ui, dl, em.idx);
    ui.clear_events();
    let stack_b320 = ui.bounds_of(kui_ui::eid_hash("sp-test"));
    assert(abs(stack_b320.size.width - 288.0) < 1.5);
    assert(abs(stack_b320.origin.x - 16.0) < 2.0);

    // Advance through 3 more intervals -> 4 slots buffered, Escape dismisses top & reveals hidden 4th
    kui_ui::advance_test_clock(4.1);
    ui.begin_frame(900.0, 600.0, 1.0); let r1 = kui_ui::div(ui).w_full().h_full().relative().child(kui_social_proof_toast::render(st, ui)); kui_ui::finish_frame(ui, dl, r1.idx); ui.clear_events();
    kui_ui::advance_test_clock(4.1);
    ui.begin_frame(900.0, 600.0, 1.0); let r2 = kui_ui::div(ui).w_full().h_full().relative().child(kui_social_proof_toast::render(st, ui)); kui_ui::finish_frame(ui, dl, r2.idx); ui.clear_events();
    kui_ui::advance_test_clock(4.1);
    ui.begin_frame(900.0, 600.0, 1.0);
    let e4 = kui_ui::div(ui).w_full().h_full().relative().child(kui_social_proof_toast::render(st, ui));
    kui_ui::finish_frame(ui, dl, e4.idx);
    ui.clear_events();
    assert(st.slots.len == 4);
    assert(st.shown == 4);

    // Focus top dismiss button and press Escape -> dismisses top, leaves 3 visible!
    ui.set_focus(kui_ui::eid_hash(str("proof-dismiss-", st.slots[0].serial)), true);
    push_key_mod(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(900.0, 600.0, 1.0);
    let e5 = kui_ui::div(ui).w_full().h_full().relative().child(kui_social_proof_toast::render(st, ui));
    kui_ui::finish_frame(ui, dl, e5.idx);
    ui.clear_events();
    assert(st.dismissed_count == 1);
    assert(st.slots.len == 3);
    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 6. share-sheet: real clipboard, native key nav, send fail/retry, phone grabber drag
// ---------------------------------------------------------------------------
fn test_share_sheet_parity() {
    kui_ui::set_test_clock(true, 50.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, true, false, false);

    var st = kui_share_sheet::ShareSheet {
        id: "ss-test",
        title: "Q4 Launch Plan",
        link: "https://northwind.app/docs/q4-launch",
        label: "Share",
        manual_send: true,
        initialized: true,
        ..
    };
    let people: kui_share_sheet::SharePerson[2] = [
        kui_share_sheet::share_person_accent("p1", "Maya Lin", 0x58e7a4, 0xf666a5),
        kui_share_sheet::share_person_accent("p2", "Devon Brooks", 0xadf45e, 0x7569d6),
    ];
    let access: kui_share_sheet::ShareSheetAccess[2] = [
        kui_share_sheet::share_access("view", "Anyone with link can view", "Read-only", kui::Glyph.Globe),
        kui_share_sheet::share_access("edit", "Anyone with link can edit", "Can edit", kui::Glyph.Edit),
    ];
    let channels: kui_share_sheet::ShareChannel[1] = [
        kui_share_sheet::share_channel("email", "Email", kui::Glyph.Send, "Opened"),
    ];

    let base = kui_ui::eid_hash("ss-test");
    let trig_eid = kui_ui::eid_child(base, "share-trigger");
    let copy_eid = kui_ui::eid_child(base, "share-copy");
    let acc_eid = kui_ui::eid_child(base, "share-access-trigger");

    // Render closed trigger & click to open
    ui.begin_frame(800.0, 620.0, 1.0);
    let e0 = kui_share_sheet::render_share_sheet(st, ui, people, access, channels, 720.0, 520.0);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();
    assert(st.surface == 0);

    click_eid_pt(ui, trig_eid);
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 620.0, 1.0);
    let e1 = kui_share_sheet::render_share_sheet(st, ui, people, access, channels, 720.0, 520.0);
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    assert(st.surface == 1);

    // Real clipboard copy records last_copied_access
    let _ = kui::clipboard_write(ui, "");
    click_eid_pt(ui, copy_eid);
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 620.0, 1.0);
    let e2 = kui_share_sheet::render_share_sheet(st, ui, people, access, channels, 720.0, 520.0);
    kui_ui::finish_frame(ui, dl, e2.idx);
    ui.clear_events();
    assert(kui::clipboard_read(ui) == "https://northwind.app/docs/q4-launch");
    assert(st.last_copied_access == "view");

    // Native keyboard nav on access picker: click open -> Down -> Return selects "edit" & resets copy_feedback
    click_eid_pt(ui, acc_eid);
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 620.0, 1.0);
    let e3 = kui_share_sheet::render_share_sheet(st, ui, people, access, channels, 720.0, 520.0);
    kui_ui::finish_frame(ui, dl, e3.idx);
    ui.clear_events();
    assert(st.access_open);

    push_key_mod(ui, "Down");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 620.0, 1.0);
    let e4a = kui_share_sheet::render_share_sheet(st, ui, people, access, channels, 720.0, 520.0);
    kui_ui::finish_frame(ui, dl, e4a.idx);
    ui.clear_events();
    push_key_mod(ui, "Return");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 620.0, 1.0);
    let e4 = kui_share_sheet::render_share_sheet(st, ui, people, access, channels, 720.0, 520.0);
    kui_ui::finish_frame(ui, dl, e4.idx);
    ui.clear_events();
    assert(!st.access_open);
    assert(st.access_index == 1);
    assert(st.copy_feedback == 0);

    // Select recipient, send fails (preserves selection), retry succeeds -> Sent face
    click_eid_pt(ui, kui_ui::eid_index(kui_ui::eid_child(base, "share-person"), 0));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 620.0, 1.0);
    let e5 = kui_share_sheet::render_share_sheet(st, ui, people, access, channels, 720.0, 520.0);
    kui_ui::finish_frame(ui, dl, e5.idx);
    ui.clear_events();
    assert(st.selected_len == 1);

    click_eid_pt(ui, kui_ui::eid_child(base, "share-send"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 620.0, 1.0);
    let e6 = kui_share_sheet::render_share_sheet(st, ui, people, access, channels, 720.0, 520.0);
    kui_ui::finish_frame(ui, dl, e6.idx);
    ui.clear_events();
    assert(st.sending && st.send_requests == 1);

    kui_share_sheet::complete_send(st, false, "Network error", 51.0, ui);
    assert(!st.sending && st.has_send_error && st.selected_len == 1 && st.surface == 1);

    click_eid_pt(ui, kui_ui::eid_child(base, "share-send"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 620.0, 1.0);
    let e7 = kui_share_sheet::render_share_sheet(st, ui, people, access, channels, 720.0, 520.0);
    kui_ui::finish_frame(ui, dl, e7.idx);
    ui.clear_events();
    kui_share_sheet::complete_send(st, true, "", 52.0, ui);
    assert(st.surface == 2 && st.sent_count == 1);

    // Phone bottom-sheet grabber drag (<72 stays open, >=72 closes & restores trigger focus)
    st.surface = 1;
    ui.begin_frame(320.0, 700.0, 1.0);
    let ep0 = kui_share_sheet::render_share_sheet(st, ui, people, access, channels, 320.0, 640.0);
    kui_ui::finish_frame(ui, dl, ep0.idx);
    ui.clear_events();
    let grab_b = ui.bounds_of(kui_ui::eid_child(base, "share-grabber"));
    assert(grab_b.size.width > 0.0);
    let gx = grab_b.origin.x + grab_b.size.width * 0.5;
    let gy = grab_b.origin.y + grab_b.size.height * 0.5;

    // Short drag (+40px) stays open
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: gx, y: gy, button: 1, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: gx, y: gy + 40.0, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: gx, y: gy + 40.0, button: 1, .. }, "");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(320.0, 700.0, 1.0);
    let ep1 = kui_share_sheet::render_share_sheet(st, ui, people, access, channels, 320.0, 640.0);
    kui_ui::finish_frame(ui, dl, ep1.idx);
    ui.clear_events();
    assert(st.surface == 1);

    // Deep drag (+90px >= 72px) closes & restores trigger focus
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: gx, y: gy, button: 1, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: gx, y: gy + 90.0, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: gx, y: gy + 90.0, button: 1, .. }, "");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(320.0, 700.0, 1.0);
    let ep2 = kui_share_sheet::render_share_sheet(st, ui, people, access, channels, 320.0, 640.0);
    kui_ui::finish_frame(ui, dl, ep2.idx);
    ui.clear_events();
    assert(st.surface == 0);
    assert(ui.focused_eid == trig_eid);
    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 7. morph-nav: reusable render, hover intent (60ms/180ms), keyboard, combobox search, mobile menu
// ---------------------------------------------------------------------------
fn test_morph_nav_parity() {
    kui_ui::set_test_clock(true, 60.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, false);

    var nav = kui_morph_nav::build_demo_nav(ui);
    let base = kui_ui::eid_hash(nav.id);
    let trig0 = kui_ui::eid_child(base, "trig-0");
    let search_btn = kui_ui::eid_child(base, "search-btn");

    ui.begin_frame(960.0, 640.0, 1.0);
    let e0 = kui_morph_nav::render(nav, ui);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();
    assert(nav.panel_kind == kui_morph_nav::PanelKind.None);

    // Mouse hover intent: <60ms stays closed, >=60ms opens; leave <180ms stays open, >=180ms closes
    let tb0 = ui.bounds_of(trig0);
    let tx = tb0.origin.x + tb0.size.width * 0.5;
    let ty = tb0.origin.y + tb0.size.height * 0.5;
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: tx, y: ty, .. }, "");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(960.0, 640.0, 1.0);
    let eh0 = kui_morph_nav::render(nav, ui);
    kui_ui::finish_frame(ui, dl, eh0.idx);
    ui.clear_events();
    assert(nav.panel_kind == kui_morph_nav::PanelKind.None);

    kui_ui::advance_test_clock(0.055);
    ui.begin_frame(960.0, 640.0, 1.0);
    let eh1 = kui_morph_nav::render(nav, ui);
    kui_ui::finish_frame(ui, dl, eh1.idx);
    ui.clear_events();
    assert(nav.panel_kind == kui_morph_nav::PanelKind.None);

    kui_ui::advance_test_clock(0.015);
    ui.begin_frame(960.0, 640.0, 1.0);
    let eh2 = kui_morph_nav::render(nav, ui);
    kui_ui::finish_frame(ui, dl, eh2.idx);
    ui.clear_events();
    assert(nav.panel_kind == kui_morph_nav::PanelKind.Section && nav.panel_sec == 0);

    // Leave hover intent (180ms)
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: 5.0, y: 600.0, .. }, "");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(960.0, 640.0, 1.0);
    let elv0 = kui_morph_nav::render(nav, ui);
    kui_ui::finish_frame(ui, dl, elv0.idx);
    ui.clear_events();
    assert(nav.panel_kind == kui_morph_nav::PanelKind.Section);

    kui_ui::advance_test_clock(0.15);
    ui.begin_frame(960.0, 640.0, 1.0);
    let elv1 = kui_morph_nav::render(nav, ui);
    kui_ui::finish_frame(ui, dl, elv1.idx);
    ui.clear_events();
    assert(nav.panel_kind == kui_morph_nav::PanelKind.Section);

    kui_ui::advance_test_clock(0.05);
    ui.begin_frame(960.0, 640.0, 1.0);
    let elv2 = kui_morph_nav::render(nav, ui);
    kui_ui::finish_frame(ui, dl, elv2.idx);
    ui.clear_events();
    assert(nav.panel_kind == kui_morph_nav::PanelKind.None);

    // Keyboard: focus trigger 0 -> Down opens -> Escape closes
    ui.set_focus(trig0, true);
    push_key_mod(ui, "Down");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(960.0, 640.0, 1.0);
    let ek0 = kui_morph_nav::render(nav, ui);
    kui_ui::finish_frame(ui, dl, ek0.idx);
    ui.clear_events();
    assert(nav.panel_kind == kui_morph_nav::PanelKind.Section);

    push_key_mod(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(960.0, 640.0, 1.0);
    let ek1 = kui_morph_nav::render(nav, ui);
    kui_ui::finish_frame(ui, dl, ek1.idx);
    ui.clear_events();
    assert(nav.panel_kind == kui_morph_nav::PanelKind.None);

    // Search combobox: open search, type keyword "AUDIT" (uppercase keyword match) -> finds result & Return navigates
    click_eid_pt(ui, search_btn);
    kui_ui::dispatch_events(ui);
    ui.begin_frame(960.0, 640.0, 1.0);
    let es0 = kui_morph_nav::render(nav, ui);
    kui_ui::finish_frame(ui, dl, es0.idx);
    ui.clear_events();
    assert(nav.panel_kind == kui_morph_nav::PanelKind.Search);

    kui::set_text(nav.search_editor, "AUDIT");
    ui.set_focus(nav.search_editor.id, true);
    push_key_mod(ui, "Return");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(960.0, 640.0, 1.0);
    let es1 = kui_morph_nav::render(nav, ui);
    kui_ui::finish_frame(ui, dl, es1.idx);
    ui.clear_events();
    assert(nav.nav_count >= 1);
    assert(nav.panel_kind == kui_morph_nav::PanelKind.None);

    // Mobile Menu at 390x600 opens cleanly without overflow
    ui.begin_frame(390.0, 600.0, 1.0);
    let em0 = kui_morph_nav::render(nav, ui);
    kui_ui::finish_frame(ui, dl, em0.idx);
    ui.clear_events();
    click_eid_pt(ui, kui_ui::eid_child(base, "mobile-menu"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(390.0, 600.0, 1.0);
    let em1 = kui_morph_nav::render(nav, ui);
    kui_ui::finish_frame(ui, dl, em1.idx);
    ui.clear_events();
    assert(nav.panel_kind == kui_morph_nav::PanelKind.Menu);
    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 8. dock: reusable/controlled, keyboard tray & Alt+Right reorder, horizontal vs vertical drag
// ---------------------------------------------------------------------------
fn test_dock_parity() {
    kui_ui::set_test_clock(true, 70.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, true, false, false);

    var dock = kui_dock::dock_new("dock-test", "Tools", "move");
    dock.items = kui_dock::default_board_items(ui, 2, 0);
    let base = kui_ui::eid_hash("dock-test");

    ui.begin_frame(640.0, 420.0, 1.0);
    let e0, _ = kui_dock::render_dock(dock, ui);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();

    // Keyboard: focus slot 0 ("move"), Right -> slot 1 ("hand"), Right -> slot 2 ("shapes"), Up -> open tray
    ui.set_focus(kui_ui::eid_child(base, "slot-move"), true);
    push_key_mod(ui, "Right");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 420.0, 1.0); let ea, _ = kui_dock::render_dock(dock, ui); kui_ui::finish_frame(ui, dl, ea.idx); ui.clear_events();
    push_key_mod(ui, "Right");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 420.0, 1.0); let eb, _ = kui_dock::render_dock(dock, ui); kui_ui::finish_frame(ui, dl, eb.idx); ui.clear_events();
    assert(dock.roving == 2);

    push_key_mod(ui, "Up");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 420.0, 1.0); let ec, _ = kui_dock::render_dock(dock, ui); kui_ui::finish_frame(ui, dl, ec.idx); ui.clear_events();
    assert(dock.open_slot == 2);

    // Right inside tray -> ellipse, Return selects "ellipse" & closes tray
    push_key_mod(ui, "Right");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 420.0, 1.0); let ed, _ = kui_dock::render_dock(dock, ui); kui_ui::finish_frame(ui, dl, ed.idx); ui.clear_events();
    push_key_mod(ui, "Return");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 420.0, 1.0); let ee, _ = kui_dock::render_dock(dock, ui); kui_ui::finish_frame(ui, dl, ee.idx); ui.clear_events();
    assert(dock.value == "ellipse");
    assert(dock.open_slot == -1);

    // Alt+Right keyboard reorder moves slot 0 ("move") right to index 1
    ui.set_focus(kui_ui::eid_child(base, "slot-move"), true);
    dock.roving = 0;
    push_key_mod(ui, "Right", false, false, true, false);
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 420.0, 1.0); let ef, _ = kui_dock::render_dock(dock, ui); kui_ui::finish_frame(ui, dl, ef.idx); ui.clear_events();
    assert(dock.items[1].id == "move");
    assert(dock.reordered_count == 1);

    // Controlled mode rejects direct value mutation until host calls set_value
    dock.controlled = true;
    let prev_val = dock.value;
    let prev_sc = dock.selected_count;
    click_eid_pt(ui, kui_ui::eid_child(base, "slot-text"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 420.0, 1.0); let eg, _ = kui_dock::render_dock(dock, ui); kui_ui::finish_frame(ui, dl, eg.idx); ui.clear_events();
    assert(dock.selected_count == prev_sc + 1);
    assert(dock.last_selected.id == "text");
    assert(dock.value == prev_val);
    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 9. liquid-tab-bar: exact 48px/4px/190px geometry, keyboard wrap + focus, drag/flick, >=100 badge
// ---------------------------------------------------------------------------
fn test_liquid_tab_bar_parity() {
    kui_ui::set_test_clock(true, 80.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, true, false, false);

    var bar = kui_liquid_tab_bar::LiquidTabBar { id_str: "ltb-test", labels: kui_liquid_tab_bar::LiquidTabLabels.None };
    kui_liquid_tab_bar::set_value(bar, "home");
    let tabs: kui_liquid_tab_bar::LiquidTabItem[4] = [
        kui_liquid_tab_bar::liquid_tab_item("home", "Home", kui_liquid_tab_bar::LiquidTabIcon.Home),
        kui_liquid_tab_bar::liquid_tab_item("saved", "Saved", kui_liquid_tab_bar::LiquidTabIcon.Bookmark),
        kui_liquid_tab_bar::liquid_tab_item("inbox", "Inbox", kui_liquid_tab_bar::LiquidTabIcon.Inbox, 128, "128 unread"),
        kui_liquid_tab_bar::liquid_tab_item("profile", "Profile", kui_liquid_tab_bar::LiquidTabIcon.Profile),
    ];
    assert(kui_liquid_tab_bar::count_digits(128) == 3);

    ui.begin_frame(640.0, 420.0, 1.0);
    let b0, _ = kui_liquid_tab_bar::render_bar(bar, ui, tabs);
    let e0 = kui_ui::div(ui).w_full().h_full().flex_col().items_start().child(b0);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();

    let outer_b = ui.bounds_of(kui_ui::eid_hash("ltb-test"));
    let home_b = ui.bounds_of(kui_liquid_tab_bar::liquid_tab_id(bar, "home"));
    assert(abs(outer_b.size.height - 48.0) < 0.5);
    assert(abs(home_b.origin.x - outer_b.origin.x - 4.0) < 0.5);

    // Keyboard wrap + focus transfer (Left from home wraps to profile)
    ui.set_focus(kui_liquid_tab_bar::liquid_tab_id(bar, "home"), true);
    push_key_mod(ui, "Left");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 420.0, 1.0);
    let b1, _ = kui_liquid_tab_bar::render_bar(bar, ui, tabs);
    let e1 = kui_ui::div(ui).w_full().h_full().flex_col().items_start().child(b1);
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    assert(bar.value == "profile");
    assert(ui.focused_eid == kui_liquid_tab_bar::liquid_tab_id(bar, "profile"));

    // Home key returns to index 0
    push_key_mod(ui, "Home");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 420.0, 1.0);
    let b2, _ = kui_liquid_tab_bar::render_bar(bar, ui, tabs);
    let e2 = kui_ui::div(ui).w_full().h_full().flex_col().items_start().child(b2);
    kui_ui::finish_frame(ui, dl, e2.idx);
    ui.clear_events();
    assert(bar.value == "home");

    // Controlled horizontal flick commits once without mutating bar.value
    bar.controlled = true;
    let c0 = bar.change_count;
    let saved_b = ui.bounds_of(kui_liquid_tab_bar::liquid_tab_id(bar, "saved"));
    let hx = home_b.origin.x + home_b.size.width * 0.5;
    let hy = home_b.origin.y + home_b.size.height * 0.5;
    let sx = saved_b.origin.x + saved_b.size.width * 0.5;
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: hx, y: hy, button: 1, .. }, "");
    kui_ui::advance_test_clock(0.02);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: sx, y: hy, .. }, "");
    kui_ui::advance_test_clock(0.02);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: sx, y: hy, button: 1, .. }, "");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 420.0, 1.0);
    let b3, _ = kui_liquid_tab_bar::render_bar(bar, ui, tabs);
    let e3 = kui_ui::div(ui).w_full().h_full().flex_col().items_start().child(b3);
    kui_ui::finish_frame(ui, dl, e3.idx);
    ui.clear_events();
    assert(bar.change_count == c0 + 1);
    assert(bar.value == "home");
    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 10. orbit-menu: pick dead-zone & rotated arc, tap vs drag-release, snapshotted done_text + 1.4s RM timer, keyboard
// ---------------------------------------------------------------------------
fn test_orbit_menu_parity() {
    kui_ui::set_test_clock(true, 90.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, true, false, false); // reduced_motion = true

    // pick_orbit_action dead zone (<34px) & rotated arc (direction = 90)
    assert(kui_orbit_menu::pick_orbit_action(10.0, 10.0, 4, 104.0, 90.0, 150.0) == -1);
    assert(kui_orbit_menu::pick_orbit_action(0.0, 95.0, 3, 104.0, 90.0, 120.0) == 1);
    assert(kui_orbit_menu::pick_orbit_action(0.0, -95.0, 3, 104.0, 90.0, 120.0) == -1);

    var menu = kui_orbit_menu::OrbitMenu { id_str: "om-test", label: "Actions" };
    let actions: kui_orbit_menu::OrbitAction[3] = [
        kui_orbit_menu::orbit_action("save", "Save", kui_orbit_menu::OrbitIcon.Download, "Saved"),
        kui_orbit_menu::orbit_action("fav", "Favorite", kui_orbit_menu::OrbitIcon.Heart, "Favorited"),
        kui_orbit_menu::orbit_action("del", "Delete", kui_orbit_menu::OrbitIcon.Trash, "Deleted", kui_orbit_menu::OrbitTone.Danger),
    ];
    let base = kui_ui::eid_hash("om-test");
    let trig_eid = kui_ui::eid_child(base, "orbit-trigger");

    ui.begin_frame(640.0, 540.0, 1.0);
    let e0, _ = kui_orbit_menu::render_orbit(menu, ui, actions);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();
    assert(!menu.open);

    // Short tap (< 0.34s) pins open
    let tb = ui.bounds_of(trig_eid);
    let tx = tb.origin.x + tb.size.width * 0.5;
    let ty = tb.origin.y + tb.size.height * 0.5;
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: tx, y: ty, button: 1, .. }, "");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 540.0, 1.0); let et0, _ = kui_orbit_menu::render_orbit(menu, ui, actions); kui_ui::finish_frame(ui, dl, et0.idx); ui.clear_events();
    kui_ui::advance_test_clock(0.10);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: tx, y: ty, button: 1, .. }, "");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 540.0, 1.0); let et1, _ = kui_orbit_menu::render_orbit(menu, ui, actions); kui_ui::finish_frame(ui, dl, et1.idx); ui.clear_events();
    assert(menu.open);

    // Escape closes & restores focus to trigger
    push_key_mod(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 540.0, 1.0); let et2, _ = kui_orbit_menu::render_orbit(menu, ui, actions); kui_ui::finish_frame(ui, dl, et2.idx); ui.clear_events();
    assert(!menu.open);
    assert(ui.focused_eid == trig_eid);

    // Keyboard Up opens & focuses last action; Return invokes and snapshots done_text ("Deleted")
    push_key_mod(ui, "Up");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 540.0, 1.0); let ek0, _ = kui_orbit_menu::render_orbit(menu, ui, actions); kui_ui::finish_frame(ui, dl, ek0.idx); ui.clear_events();
    assert(menu.open && menu.roving == 2);

    push_key_mod(ui, "Return");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 540.0, 1.0);
    let ek1, fired = kui_orbit_menu::render_orbit(menu, ui, actions);
    kui_ui::finish_frame(ui, dl, ek1.idx);
    ui.clear_events();
    assert(fired == 2);
    assert(menu.done_active);
    assert(menu.done_text == "Deleted");

    // 1.4s done timer expires EVEN under reduced motion!
    kui_ui::advance_test_clock(1.5);
    ui.begin_frame(640.0, 540.0, 1.0);
    let ek2, _ = kui_orbit_menu::render_orbit(menu, ui, actions);
    kui_ui::finish_frame(ui, dl, ek2.idx);
    ui.clear_events();
    assert(!menu.done_active);
    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 11. glass-card: 4:5 aspect ratio (280->350), photo click opens, panel click keeps open, Escape restores focus
// ---------------------------------------------------------------------------
fn test_glass_card_parity() {
    kui_ui::set_test_clock(true, 110.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, true, false, false);

    var gc = kui_glass_card::new("gc-test");
    gc.width = 280.0;
    gc.title = "Maya Lin";
    gc.subtitle = "Product Designer";
    gc.image_alt = "Portrait";

    let base = kui_ui::eid_hash("gc-test");
    let frame_eid = kui_ui::eid_child(base, "glass-frame");
    let photo_eid = kui_ui::eid_child(base, "glass-card-photo");
    let panel_eid = kui_ui::eid_child(base, "glass-card-panel");
    let header_eid = kui_ui::eid_child(base, "glass-card-header");

    ui.begin_frame(640.0, 520.0, 1.0);
    let body0 = kui_ui::div(ui).h(60.0).child(kui_ui::text_el(ui, "Bio body"));
    let e0 = kui_ui::div(ui).w_full().h_full().flex_col().items_start().child(kui_glass_card::render_with_body(gc, ui, body0, true, 60.0));
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();

    let cb = ui.bounds_of(frame_eid);
    assert(abs(cb.size.width - 280.0) < 0.5);
    assert(abs(cb.size.height - 350.0) < 0.5);
    assert(!gc.is_open());

    // Clicking photo opens the card (near top of photo, outside panel)
    let pb = ui.bounds_of(photo_eid);
    let top_x = pb.origin.x + pb.size.width * 0.5;
    let top_y = pb.origin.y + 30.0;
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: top_x, y: top_y, button: 1, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: top_x, y: top_y, button: 1, .. }, "");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 520.0, 1.0);
    let body1 = kui_ui::div(ui).h(60.0).child(kui_ui::text_el(ui, "Bio body"));
    let e1 = kui_ui::div(ui).w_full().h_full().flex_col().items_start().child(kui_glass_card::render_with_body(gc, ui, body1, true, 60.0));
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    assert(gc.is_open());

    // Clicking inside body panel must NOT collapse the card
    let pan_b = ui.bounds_of(panel_eid);
    let pan_x = pan_b.origin.x + pan_b.size.width * 0.5;
    let pan_y = pan_b.origin.y + pan_b.size.height - 15.0;
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: pan_x, y: pan_y, button: 1, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: pan_x, y: pan_y, button: 1, .. }, "");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 520.0, 1.0);
    let body2 = kui_ui::div(ui).h(60.0).child(kui_ui::text_el(ui, "Bio body"));
    let e2 = kui_ui::div(ui).w_full().h_full().flex_col().items_start().child(kui_glass_card::render_with_body(gc, ui, body2, true, 60.0));
    kui_ui::finish_frame(ui, dl, e2.idx);
    ui.clear_events();
    assert(gc.is_open());

    // Native Escape closes and restores focus to header
    ui.set_focus(header_eid, true);
    push_key_mod(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 520.0, 1.0);
    let body3 = kui_ui::div(ui).h(60.0).child(kui_ui::text_el(ui, "Bio body"));
    let e3 = kui_ui::div(ui).w_full().h_full().flex_col().items_start().child(kui_glass_card::render_with_body(gc, ui, body3, true, 60.0));
    kui_ui::finish_frame(ui, dl, e3.idx);
    ui.clear_events();
    assert(!gc.is_open());
    assert(ui.focused_eid == header_eid);
    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 12. glass-tabbar: wrap through Search, scroll collapse, click keeps compact vs Return re-expands, vertical drag
// ---------------------------------------------------------------------------
fn test_glass_tabbar_parity() {
    kui_ui::set_test_clock(true, 120.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, true, false, false);

    var bar = kui_glass_tabbar::GlassTabBar { id_str: "gtb-test", collapse_on_scroll: true };
    kui_glass_tabbar::set_value(bar, "home");
    let items: kui_glass_tabbar::GlassTabBarItem[4] = [
        kui_glass_tabbar::glass_tab_item("home", "Home", kui_glass_tabbar::GlassTabIcon.Home),
        kui_glass_tabbar::glass_tab_item("explore", "Explore", kui_glass_tabbar::GlassTabIcon.Explore),
        kui_glass_tabbar::glass_tab_item("saved", "Saved", kui_glass_tabbar::GlassTabIcon.Saved, "3"),
        kui_glass_tabbar::glass_tab_item("profile", "Profile", kui_glass_tabbar::GlassTabIcon.Profile),
    ];
    let action_item = kui_glass_tabbar::glass_tab_item("search", "Search", kui_glass_tabbar::GlassTabIcon.Search);
    let base = kui_ui::eid_hash("gtb-test");

    ui.begin_frame(420.0, 320.0, 1.0);
    let e0, _ = kui_glass_tabbar::render_bar(bar, ui, items, action_item, true, 396.0);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();

    // Left from Home wraps to Search action bubble and transfers focus
    ui.set_focus(kui_ui::eid_child(base, "tab-home"), true);
    push_key_mod(ui, "Left");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(420.0, 320.0, 1.0);
    let e1, _ = kui_glass_tabbar::render_bar(bar, ui, items, action_item, true, 396.0);
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    assert(bar.value == "search");
    assert(ui.focused_eid == kui_ui::eid_child(base, "tab-search"));

    // Right wraps back to Home
    push_key_mod(ui, "Right");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(420.0, 320.0, 1.0);
    let e2, _ = kui_glass_tabbar::render_bar(bar, ui, items, action_item, true, 396.0);
    kui_ui::finish_frame(ui, dl, e2.idx);
    ui.clear_events();
    assert(bar.value == "home");

    // Scroll down collapses to compact (48px)
    kui_glass_tabbar::observe_scroll_offset(bar, 60.0);
    assert(kui_glass_tabbar::is_compact(bar));
    ui.begin_frame(420.0, 320.0, 1.0);
    let e3, _ = kui_glass_tabbar::render_bar(bar, ui, items, action_item, true, 396.0);
    kui_ui::finish_frame(ui, dl, e3.idx);
    ui.clear_events();
    let hb_compact = ui.bounds_of(kui_ui::eid_child(base, "tab-home"));
    assert(abs(hb_compact.size.height - 48.0) < 1.0);

    // Clicking in compact keeps compact; pressing Return re-expands!
    click_eid_pt(ui, kui_ui::eid_child(base, "tab-home"));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(420.0, 320.0, 1.0);
    let e4, _ = kui_glass_tabbar::render_bar(bar, ui, items, action_item, true, 396.0);
    kui_ui::finish_frame(ui, dl, e4.idx);
    ui.clear_events();
    assert(kui_glass_tabbar::is_compact(bar));

    ui.set_focus(kui_ui::eid_child(base, "tab-home"), true);
    push_key_mod(ui, "Return");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(420.0, 320.0, 1.0);
    let e5, _ = kui_glass_tabbar::render_bar(bar, ui, items, action_item, true, 396.0);
    kui_ui::finish_frame(ui, dl, e5.idx);
    ui.clear_events();
    assert(!kui_glass_tabbar::is_compact(bar));

    // Narrow 288px render + vertical drag pans scroll_y & collapses
    bar.scroll_y = 0.0;
    kui_glass_tabbar::observe_scroll_offset(bar, 0.0);
    ui.begin_frame(288.0, 320.0, 1.0);
    let bn0, _ = kui_glass_tabbar::render_bar(bar, ui, items, action_item, true, 288.0);
    let en0 = kui_ui::div(ui).w_full().h_full().flex_col().items_start().child(bn0);
    kui_ui::finish_frame(ui, dl, en0.idx);
    ui.clear_events();
    let hb_n = ui.bounds_of(kui_ui::eid_child(base, "tab-home"));
    let nx = hb_n.origin.x + hb_n.size.width * 0.5;
    let ny = hb_n.origin.y + hb_n.size.height * 0.5;
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: nx, y: ny, button: 1, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: nx - 2.0, y: ny - 60.0, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: nx - 2.0, y: ny - 60.0, button: 1, .. }, "");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(288.0, 320.0, 1.0);
    let bn1, _ = kui_glass_tabbar::render_bar(bar, ui, items, action_item, true, 288.0);
    let en1 = kui_ui::div(ui).w_full().h_full().flex_col().items_start().child(bn1);
    kui_ui::finish_frame(ui, dl, en1.idx);
    ui.clear_events();
    assert(bar.scroll_y > 0.0 && kui_glass_tabbar::is_compact(bar));
    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 13. action-morph: draft isolation, trim/fail/ticket lifecycle, multiline Ctrl+Enter, 1.6s RM reset, max_width=256
// ---------------------------------------------------------------------------
fn test_action_morph_parity() {
    kui_ui::set_test_clock(true, 130.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, true, false, false); // reduced_motion = true

    var tc = kui_action_morph::ActionMorphComposer { multiline: false, default_choice: 0 };
    kui_action_morph::s48(tc.title, "New task");
    kui_action_morph::s64(tc.placeholder, "Task title");
    kui_action_morph::s32(tc.submit_label, "Add task");
    kui_action_morph::s48(tc.success_label, "Task added");
    kui_action_morph::s64(tc.empty_hint, "A title is required");
    kui_action_morph::s32(tc.choices_label, "Due");
    tc.choices.push(kui_action_morph::make_choice("today", "Today"));
    tc.choices.push(kui_action_morph::make_choice("later", "Later"));

    var nc = kui_action_morph::ActionMorphComposer { multiline: true, default_choice: 0 };
    kui_action_morph::s48(nc.title, "New note");
    kui_action_morph::s64(nc.placeholder, "Write note");
    kui_action_morph::s32(nc.submit_label, "Save note");
    kui_action_morph::s48(nc.success_label, "Note saved");
    kui_action_morph::s64(nc.empty_hint, "Note required");

    var acts: kui_action_morph::ActionMorphAction[2] = [kui_action_morph::ActionMorphAction {}, kui_action_morph::ActionMorphAction {}];
    kui_action_morph::s32(acts[0].id, "task"); kui_action_morph::s48(acts[0].label, "Task"); kui_action_morph::s8(acts[0].shortcut, "T"); acts[0].composer = tc;
    kui_action_morph::s32(acts[1].id, "note"); kui_action_morph::s48(acts[1].label, "Note"); kui_action_morph::s8(acts[1].shortcut, "N"); acts[1].composer = nc;

    var am = kui_action_morph::new_action_morph("am-test", acts);
    am.deferred_submit = true;
    kui_action_morph::set_max_width(am, 256.0);

    // Open menu -> open Task composer
    kui_action_morph::set_face(am, kui_action_morph::Face.Compose, true);
    am.compose_idx = 0;

    // Empty submit fails validation
    assert(!kui_action_morph::submit_active_compose(am, 130.0, ui));
    assert(am.problem == "A title is required");

    // Trimmed submit while untrimmed draft & choice preserved on failure
    kui::set_text(am.slots[0].editor, "  Keep this draft  ");
    am.slots[0].choice_idx = 1;
    assert(kui_action_morph::submit_active_compose(am, 130.0, ui));
    assert(!kui_action_morph::submit_active_compose(am, 130.1, ui)); // double submit ignored
    assert(am.submit_count == 1);
    assert(am.last_submit.text == "Keep this draft");
    assert(am.last_submit.choice == "later");
    let t1 = am.pending_ticket;

    assert(kui_action_morph::complete(am, t1, false, "Try again", 130.2, ui));
    assert(!kui_action_morph::is_saving(am));
    assert(am.slots[0].editor.value == "  Keep this draft  ");
    assert(am.slots[0].choice_idx == 1);

    // Per-action draft isolation: switch to Note, verify empty, switch back to Task
    am.compose_idx = 1;
    assert(am.slots[1].editor.value.len == 0);
    // Multiline Return inserts newline without submitting; Ctrl+Return submits
    kui::set_text(am.slots[1].editor, "First line");
    ui.begin_frame(640.0, 480.0, 1.0);
    let e0 = kui_action_morph::render(am, ui);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();
    let surf_b = ui.bounds_of(kui_ui::eid_child(kui_ui::eid_hash("am-test"), "action-morph-surface"));
    assert(abs(surf_b.size.width - 256.0) < 1.0);

    ui.set_focus(am.slots[1].editor.id, true);
    push_key_mod(ui, "Return");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 480.0, 1.0);
    let e1 = kui_action_morph::render(am, ui);
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    assert(!kui_action_morph::is_saving(am));
    assert(find(am.slots[1].editor.value, "\n") >= 0);

    push_key_mod(ui, "Return", false, true, false, false);
    kui_ui::dispatch_events(ui);
    ui.begin_frame(640.0, 480.0, 1.0);
    let e2 = kui_action_morph::render(am, ui);
    kui_ui::finish_frame(ui, dl, e2.idx);
    ui.clear_events();
    assert(kui_action_morph::is_saving(am));
    let t2 = am.pending_ticket;

    // Stale ticket rejected; active ticket accepted once; duplicate rejected
    assert(!kui_action_morph::complete(am, t1, true, "", 131.0, ui));
    assert(kui_action_morph::complete(am, t2, true, "", 131.0, ui));
    assert(!kui_action_morph::complete(am, t2, true, "", 131.0, ui));
    assert(am.face == kui_action_morph::Face.Rest);
    assert(am.success == "Note saved");
    // Task slot still preserved its draft independently!
    assert(am.slots[0].editor.value == "  Keep this draft  ");

    // 1.6s success confirmation clears EVEN under reduced motion
    kui_ui::advance_test_clock(1.5); // 131.5 < 132.6
    ui.begin_frame(640.0, 480.0, 1.0);
    let e3 = kui_action_morph::render(am, ui);
    kui_ui::finish_frame(ui, dl, e3.idx);
    ui.clear_events();
    assert(am.success.len > 0);

    kui_ui::advance_test_clock(1.2); // 132.7 > 132.6
    ui.begin_frame(640.0, 480.0, 1.0);
    let e4 = kui_action_morph::render(am, ui);
    kui_ui::finish_frame(ui, dl, e4.idx);
    ui.clear_events();
    assert(am.success.len == 0);
    kui_ui::set_test_clock(false, 0.0);
}

// ---------------------------------------------------------------------------
// 14. wallet-stack: separate texture caches, multi-currency format, card_pose, keyboard, drag, touch RM w=256
// ---------------------------------------------------------------------------
fn test_wallet_stack_parity() {
    kui_ui::set_test_clock(true, 140.0);
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    setup_ui(ui, false, false, false);

    // 1. Black texture cache never populates Light texture cache
    kui_wallet_stack::reset_texture_caches();
    kui_wallet_stack::ensure_texture(kui_wallet_stack::CardTexture.Black);
    assert(kui_wallet_stack::has_texture_cached(kui_wallet_stack::CardTexture.Black));
    assert(!kui_wallet_stack::has_texture_cached(kui_wallet_stack::CardTexture.Light));

    // 2. Multi-currency & locale formatting
    assert(kui_wallet_stack::format_amount(3248.60, "USD", "en-US") == "$3,248.60");
    assert(kui_wallet_stack::format_amount(1500.0, "JPY", "ja-JP") == "¥1,500");
    assert(kui_wallet_stack::format_amount(123456.78, "INR", "hi-IN") == "₹1,23,456.78");
    let eur_de = kui_wallet_stack::format_amount(1234.56, "EUR", "de-DE");
    assert(find(eur_de, "1.234,56") == 0 && find(eur_de, "€") > 0);
    let bhd = kui_wallet_stack::format_amount(12.345, "BHD", "en-US");
    assert(find(bhd, "BHD") == 0 && find(bhd, "12.345") > 0);

    // 3. Exact card_pose geometry
    let ch: f32 = 186.68;
    let stg: f32 = ch + 220.0;
    let p0 = kui_wallet_stack::card_pose(0, 0.0, 0.0, 0.0, ch, stg, 3);
    let p1 = kui_wallet_stack::card_pose(1, 0.0, 0.0, 0.0, ch, stg, 3);
    assert(abs(p0.top - ch * 0.60) < 0.05);
    assert(abs(p1.top - (p0.top - ch * 0.074)) < 0.05);
    let p_open = kui_wallet_stack::card_pose(0, 0.0, 1.0, 0.0, ch, stg, 3);
    assert(abs(p_open.top - 12.0) < 0.05 && abs(p_open.scale - 0.88) < 0.001);

    // 4. Keyboard opens, cycles, and Escape returns focus with 1 event per selection
    var cards: kui_wallet_stack::WalletStackCard[3] = [
        kui_wallet_stack::card_with_variant(kui_wallet_stack::make_card("one", "Alpha", "Debit", "1111", "Alex", 100.0, "Avail"), kui_wallet_stack::WalletVariant.Metal),
        kui_wallet_stack::card_with_variant(kui_wallet_stack::make_card("two", "Beta", "Credit", "2222", "Alex", 200.0, "Spent"), kui_wallet_stack::WalletVariant.Black),
        kui_wallet_stack::card_with_variant(kui_wallet_stack::make_card("three", "Gamma", "Pass", "3333", "Alex", 50.0, "Pass"), kui_wallet_stack::WalletVariant.Glass),
    ];
    var ws = kui_wallet_stack::new_with_cards("ws-test", cards);

    ui.begin_frame(800.0, 620.0, 1.0);
    let e0 = kui_wallet_stack::render(ws, ui);
    kui_ui::finish_frame(ui, dl, e0.idx);
    ui.clear_events();
    let closed_b = ui.bounds_of(kui_wallet_stack::card_eid(ws, 0));

    ui.set_focus(kui_wallet_stack::card_eid(ws, 0), true);
    push_key_mod(ui, "Return");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 620.0, 1.0);
    let e1a = kui_wallet_stack::render(ws, ui);
    kui_ui::finish_frame(ui, dl, e1a.idx);
    ui.clear_events();
    kui_ui::advance_test_clock(0.75);
    ui.begin_frame(800.0, 620.0, 1.0);
    let e1 = kui_wallet_stack::render(ws, ui);
    kui_ui::finish_frame(ui, dl, e1.idx);
    ui.clear_events();
    let open_b = ui.bounds_of(kui_wallet_stack::card_eid(ws, 0));
    assert(open_b.origin.y < closed_b.origin.y && open_b.size.width < closed_b.size.width);

    push_key_mod(ui, "Right");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 620.0, 1.0);
    let e2a = kui_wallet_stack::render(ws, ui);
    kui_ui::finish_frame(ui, dl, e2a.idx);
    ui.clear_events();
    kui_ui::advance_test_clock(0.75);
    ui.begin_frame(800.0, 620.0, 1.0);
    let e2 = kui_wallet_stack::render(ws, ui);
    kui_ui::finish_frame(ui, dl, e2.idx);
    ui.clear_events();

    push_key_mod(ui, "Escape");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 620.0, 1.0);
    let e3a = kui_wallet_stack::render(ws, ui);
    kui_ui::finish_frame(ui, dl, e3a.idx);
    ui.clear_events();
    kui_ui::advance_test_clock(0.75);
    ui.begin_frame(800.0, 620.0, 1.0);
    let e3 = kui_wallet_stack::render(ws, ui);
    kui_ui::finish_frame(ui, dl, e3.idx);
    ui.clear_events();
    assert(kui_wallet_stack::front_card_id(ws) == "two");
    assert(kui_wallet_stack::selected_card_id(ws) == "");
    assert(ui.focused_eid == kui_wallet_stack::card_eid(ws, 1));
    assert(ws.history_count == 3);
    assert(ws.history[0].has_card && ws.history[0].card_id == "one");
    assert(ws.history[1].has_card && ws.history[1].card_id == "two");
    assert(!ws.history[2].has_card);

    // 5. Mouse drag down tracks pointer and moves at most 1 card, and drag down when open closes
    var ws2 = kui_wallet_stack::new_with_cards("ws-drag", cards);
    ui.begin_frame(800.0, 620.0, 1.0);
    let ed0 = kui_wallet_stack::render(ws2, ui);
    kui_ui::finish_frame(ui, dl, ed0.idx);
    ui.clear_events();
    let start_b = ui.bounds_of(kui_wallet_stack::card_eid(ws2, 0));
    let dx0 = start_b.origin.x + start_b.size.width * 0.5;
    let dy0 = start_b.origin.y + start_b.size.height * 0.5;

    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: dx0, y: dy0, button: 1, .. }, "");
    kui_ui::advance_test_clock(0.018);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: dx0, y: dy0 + 85.0, .. }, "");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 620.0, 1.0);
    let ed1 = kui_wallet_stack::render(ws2, ui);
    kui_ui::finish_frame(ui, dl, ed1.idx);
    ui.clear_events();
    let mid_b = ui.bounds_of(kui_wallet_stack::card_eid(ws2, 0));
    assert(mid_b.origin.y > start_b.origin.y + 20.0);

    kui_ui::advance_test_clock(0.018);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: dx0, y: dy0 + 320.0, button: 1, .. }, "");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 620.0, 1.0);
    let ed2a = kui_wallet_stack::render(ws2, ui);
    kui_ui::finish_frame(ui, dl, ed2a.idx);
    ui.clear_events();
    kui_ui::advance_test_clock(0.75);
    ui.begin_frame(800.0, 620.0, 1.0);
    let ed2 = kui_wallet_stack::render(ws2, ui);
    kui_ui::finish_frame(ui, dl, ed2.idx);
    ui.clear_events();
    assert(ws2.front == 1 && !ws2.opened);

    // Click card 1 to open, then drag down +140px to close
    click_eid_pt(ui, kui_wallet_stack::card_eid(ws2, 1));
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 620.0, 1.0);
    let ed3a = kui_wallet_stack::render(ws2, ui);
    kui_ui::finish_frame(ui, dl, ed3a.idx);
    ui.clear_events();
    kui_ui::advance_test_clock(0.75);
    ui.begin_frame(800.0, 620.0, 1.0);
    let ed3 = kui_wallet_stack::render(ws2, ui);
    kui_ui::finish_frame(ui, dl, ed3.idx);
    ui.clear_events();
    assert(kui_wallet_stack::selected_card_id(ws2) == "two");

    let ob1 = ui.bounds_of(kui_wallet_stack::card_eid(ws2, 1));
    let ox = ob1.origin.x + ob1.size.width * 0.5;
    let oy = ob1.origin.y + ob1.size.height * 0.5;
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: ox, y: oy, button: 1, .. }, "");
    kui_ui::advance_test_clock(0.016);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: ox, y: oy + 140.0, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: ox, y: oy + 140.0, button: 1, .. }, "");
    kui_ui::dispatch_events(ui);
    ui.begin_frame(800.0, 620.0, 1.0);
    let ed4a = kui_wallet_stack::render(ws2, ui);
    kui_ui::finish_frame(ui, dl, ed4a.idx);
    ui.clear_events();
    kui_ui::advance_test_clock(0.75);
    ui.begin_frame(800.0, 620.0, 1.0);
    let ed4 = kui_wallet_stack::render(ws2, ui);
    kui_ui::finish_frame(ui, dl, ed4.idx);
    ui.clear_events();
    assert(kui_wallet_stack::selected_card_id(ws2) == "");

    // 6. Direct touch in reduced motion with w=256: cancel leaves closed, tap opens immediately
    setup_ui(ui, true, false, false);
    var ws3 = kui_wallet_stack::new_with_cards("ws-touch", cards);
    kui_wallet_stack::with_width(ws3, 256.0);
    ui.begin_frame(800.0, 620.0, 1.0);
    let et0 = kui_wallet_stack::render(ws3, ui);
    kui_ui::finish_frame(ui, dl, et0.idx);
    ui.clear_events();
    let tb0 = ui.bounds_of(kui_wallet_stack::card_eid(ws3, 0));
    assert(abs(tb0.size.width - 256.0) < 1.0);

    let tx = tb0.origin.x + tb0.size.width * 0.5;
    let ty = tb0.origin.y + tb0.size.height * 0.5;
    kui_wallet_stack::begin_touch(ws3, tx, ty, ui);
    kui_wallet_stack::end_touch(ws3, tx, ty, true, ui);
    assert(kui_wallet_stack::selected_card_id(ws3) == "");

    kui_wallet_stack::begin_touch(ws3, tx, ty, ui);
    kui_wallet_stack::end_touch(ws3, tx, ty, false, ui);
    assert(kui_wallet_stack::selected_card_id(ws3) == "one");
    let ov, _ = ws3.open_slide.value(true);
    assert(abs(ov - 1.0) < 0.001);
    kui_ui::set_test_clock(false, 0.0);
}
